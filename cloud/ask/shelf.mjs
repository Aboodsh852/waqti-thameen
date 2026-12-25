// The library's own index, read by ranges from the bucket: a list of places for every word, and the passages in small packed blocks.
// Built on the laptop (tools/library). Nothing here calls a model.
const MARK = /[\u064b-\u065f\u0670\u0640\u0610-\u061a\u06d6-\u06ed]/g, SUF = ['هما', 'ها', 'هم', 'هن', 'ات', 'ان', 'ين', 'ون', 'يه', 'نا', 'وا', 'ه', 'ي', 'ا'];
export const plain = s => s.replace(MARK, '').replace(/[أإآٱ]/g, 'ا').replace(/ة/g, 'ه').replace(/[ىئ]/g, 'ي').replace(/ؤ/g, 'و');
/** one plain rule for the words of the books and of the question; the same as Stem.java */
export function stem(w) {
  if (w.length > 3 && (w[0] === 'و' || w[0] === 'ف') && (w.startsWith('ال', 1) || w.startsWith('بال', 1) || w.startsWith('لل', 1) || w.startsWith('كال', 1))) w = w.slice(1);
  if (w.length > 5 && (w.startsWith('بال') || w.startsWith('كال') || w.startsWith('فال'))) w = w.slice(3);
  else if (w.length > 4 && (w.startsWith('ال') || w.startsWith('لل'))) w = w.slice(2);
  for (let r = 0; r < 2; r++) for (const s of SUF) if (w.length - s.length >= 3 && w.endsWith(s)) { w = w.slice(0, -s.length); break; }
  return w;
}
export const words = t => (plain(t).match(/[\u0621-\u064a]+/g) || []).filter(w => w.length > 1 && w.length < 16).map(stem);
/** a word's key: 32 bits of FNV-1a over its letters */
export const key = s => { let h = 0x811c9dc5; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 0x01000193); } return h >>> 0; };
const gunzip = async b => new Response(new Blob([b]).stream().pipeThrough(new DecompressionStream('gzip'))).text();

/** store: { get(name) → ArrayBuffer, range(name, from, length) → ArrayBuffer } */
export class Shelf {
  constructor(store, at, { block = 24, part = 0 } = {}) { this.store = store; this.at = at; this.block = block; this.part = part; }
  open() { return this.opening ||= this.load().catch(e => { this.opening = null; throw e; }); }
  async load() {
    const [d, k, b] = await Promise.all(['dict.bin', 'blocks.bin', 'meta.json'].map(f => this.store.get(this.at + f)));
    const a = new Uint32Array(d), n = a.length / 4; this.keys = a.subarray(0, n); this.off = a.subarray(n, 2 * n); this.len = a.subarray(2 * n, 3 * n); this.df = a.subarray(3 * n);
    const l = new Uint32Array(k); this.start = new Float64Array(l.length + 1); for (let i = 0; i < l.length; i++) this.start[i + 1] = this.start[i] + l[i];
    this.meta = JSON.parse(new TextDecoder().decode(b)); this.n = this.meta.n; this.lists = new Map(); if (this.meta.lens) { const l = new Uint8Array(await this.store.get(this.at + 'lens.bin')); this.tl = l.subarray(0, this.n); this.ql = l.subarray(this.n); }
    return this;
  }
  find(w, known = false) { const k = known ? w : key(w); let a = 0, z = this.keys.length - 1; while (a <= z) { const m = (a + z) >> 1; if (this.keys[m] === k) return m; if (this.keys[m] < k) a = m + 1; else z = m - 1; } return -1; }
  /** the places of a word of the question, trying it bare when a letter is joined to it */
  slot(w) {
    let i = this.find(w); let x = w; for (let r = 0; r < 2 && x.length > 3 && 'وفبلك'.includes(x[0]); r++) { x = stem(x.slice(1)); if (x.length < 3) break; const j = this.find(x); if (j >= 0 && (i < 0 || this.df[j] > 1.5 * this.df[i])) i = j; } return i;
  }
  /** big files are kept in parts of `part` bytes */
  async bytes(name, from, length) {
    if (!this.part) return new Uint8Array(await this.store.range(this.at + name, from, length));
    const p = Math.floor(from / this.part), a = from - p * this.part; if (a + length <= this.part) return new Uint8Array(await this.store.range(`${this.at}${name}.${p}`, a, length));
    const [x, y] = await Promise.all([this.store.range(`${this.at}${name}.${p}`, a, this.part - a), this.store.range(`${this.at}${name}.${p + 1}`, 0, length - (this.part - a))]); const o = new Uint8Array(length); o.set(new Uint8Array(x)); o.set(new Uint8Array(y), this.part - a); return o;
  }
  async list(i) {
    const old = this.lists.get(i); if (old) return old;
    const p = this.bytes('post.bin', this.off[i], this.len[i]); this.lists.set(i, p); p.catch(() => this.lists.delete(i));
    let sum = 0; for (const j of this.lists.keys()) sum += this.len[j]; for (const j of [...this.lists.keys()]) { if (sum < 14e6) break; if (j !== i) { sum -= this.len[j]; this.lists.delete(j); } }
    return p;
  }
  /** the signs of meaning, or nothing where they are not kept */
  signs() { return this.meaning ||= this.store.get(this.at + 'sig.bin').then(b => new Uint32Array(b)).catch(() => { this.meaning = null; return null; }); }
  /** passages by their numbers: [{ d, page, text }] */
  async read(ids) {
    const want = new Map(); for (const d of ids) { const b = Math.floor(d / this.block); if (!want.has(b)) want.set(b, []); want.get(b).push(d); } const out = new Map();
    await Promise.all([...want].map(async ([b, L]) => { try { const t = (await gunzip(await this.bytes('text.bin', this.start[b], this.start[b + 1] - this.start[b]))).split('\n'); for (const d of L) { const l = t[d - b * this.block]; if (l !== undefined) out.set(d, l); } } catch { /* one block out of reach: the others still answer */ } }));
    return ids.map(d => ({ d, line: out.get(d) })).filter(x => x.line !== undefined);
  }
}
let scratch = null; const room = n => { if (!scratch || scratch.s.length < n) scratch = { s: new Float32Array(n), m: new Uint8Array(n) }; return scratch; };
/** walks a list of places: each(doc, tf) */
export function walk(b, each) { let p = 0, d = -1; const n = b.length; while (p < n) { let v = 0, s = 0, c; do { c = b[p++]; v += (c & 127) * 2 ** s; s += 7; } while (c > 127); d += Math.floor(v / 2) + 1; each(d, v % 2 ? b[p++] : 1); } }
/** ways: [[[word, …] of one concept, …], …]; spans: [[name, from, to], …]. The best of every span, way after way, joined by rank. */
export async function look(shelf, ways, spans, { keep = 24, k1 = .8, weight = [1.25, .7, 1] } = {}) {
  await shelf.open(); const N = shelf.n, best = new Map(spans.map(s => [s[0], new Map()]));
  const plans = ways.map(w => w.map(c => [...new Set(c.flatMap(words).map(x => shelf.slot(x)).filter(i => i >= 0))]).filter(c => c.length).slice(0, 5)).filter(w => w.length);
  await Promise.all([...new Set(plans.flat(2))].map(i => shelf.list(i)));
  for (const [wi, w] of plans.entries()) {
    const L = await Promise.all(w.map(c => Promise.all(c.map(i => shelf.list(i))))); const { s, m } = room(N); s.fill(0, 0, N); m.fill(0, 0, N);
    w.forEach((c, ci) => c.forEach((i, li) => { const idf = Math.log(1 + (N - shelf.df[i] + .5) / (shelf.df[i] + .5)), bit = 1 << ci; walk(L[ci][li], (d, tf) => { const v = idf * tf * (k1 + 1) / (tf + k1); if (m[d] & bit) s[d] += .25 * v; else { s[d] += v; m[d] |= bit; } }); }));
    const count = Uint8Array.from({ length: 32 }, (_, x) => { let c = 0; for (; x; x &= x - 1) c++; return c; }), full = w.length, least = full <= 2 ? full : full - 1;
    for (const [name, a, z] of spans) {
      const top = []; let low = 0; for (let d = a; d < z; d++) { const c = count[m[d]]; if (c < least) continue; const v = s[d] * (c === full ? 1 : .55); if (v > low) { top.push([d, v]); if (top.length >= keep * 6) { top.sort((x, y) => y[1] - x[1]); top.length = keep; low = top[keep - 1][1]; } } }
      top.sort((x, y) => y[1] - x[1]); const to = best.get(name); top.slice(0, keep).forEach(([d, v], r) => to.set(d, (to.get(d) || 0) + (weight[wi] ?? .6) / (6 + r) + v / 900));
    }
  }
  return new Map([...best].map(([k, v]) => [k, [...v].sort((x, y) => y[1] - x[1]).slice(0, keep)]));
}
const ones = x => { x -= (x >>> 1) & 0x55555555; x = (x & 0x33333333) + ((x >>> 2) & 0x33333333); return Math.imul((x + (x >>> 4)) & 0x0f0f0f0f, 0x01010101) >>> 24; };
/** how far every fatwa is in meaning: each has 1,024 signs, compared with the signs of the question. each(doc, signs that differ) */
export function far(signs, v, each) { const N = signs.length / 32, Q = new Uint32Array(32); for (let i = 0; i < 1024; i++) if (v[i] > 0) Q[i >> 5] |= 1 << (i & 31); for (let d = 0, p = 0; d < N; d++) { let h = 0; for (let k = 0; k < 32; k++) h += ones(signs[p++] ^ Q[k]); each(d, h); } }
/** the bucket as a store */
export const bucket = B => { const need = async (name, o) => { for (let k = 0; ; k++) try { const r = await B.get(name, o); if (!r) throw new Error('library ' + name); return await r.arrayBuffer(); } catch (e) { if (k > 1) throw e; await new Promise(y => setTimeout(y, 150 * (k + 1))); } }; return { get: n => need(n), range: (n, offset, length) => need(n, { range: { offset, length } }) }; };
