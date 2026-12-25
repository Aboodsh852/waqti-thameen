// The map of chapters: every heading of the Shamela books, under the headings above it, and the page where it stands.
// It holds no text of the books. Two files made by tools/map/build.mjs are read by ranges, so a question costs a few small reads.
//   map/words  "WMAP1", buckets, blocks of [stem|shelf -> chapters]      map/heads  blocks of 64 chapters
import { gist } from './text.mjs';
export const BUCKETS = 65536, BLOCK = 64, HEADER = 16;
export const stems = s => [...new Set(gist(s || '').split(' ').filter(x => x.length > 1 && !/^(في|من|علي|الي|عن|او|ان|باب|كتاب|فصل)$/.test(x)))];
export const spot = key => { let h = 2166136261; for (let i = 0; i < key.length; i++) { h ^= key.charCodeAt(i); h = Math.imul(h, 16777619); } return (h >>> 0) % BUCKETS; };
const dec = new TextDecoder();
export function varint(buf, at) { let v = 0, m = 1, b; do { b = buf[at.i++]; v += (b & 127) * m; m *= 128; } while (b & 128); return v; }

export function atlas(read) {
  let start = null;
  const table = () => start ||= (async () => {
    const h = await read('words', 0, HEADER), v = new DataView(h.buffer, h.byteOffset);
    if (dec.decode(h.subarray(0, 5)) !== 'WMAP1') throw new Error('map: format');
    const blocks = v.getUint32(8, true), docs = v.getUint32(12, true), t = await read('words', HEADER, (BUCKETS + 1) * 4 + blocks * 4), d = new DataView(t.buffer, t.byteOffset);
    return { docs, words: i => d.getUint32(i * 4, true), heads: i => d.getUint32((BUCKETS + 1 + i) * 4, true) };
  })().catch(e => { start = null; throw e; });
  async function postings(stem, cat) {
    const t = await table(), key = stem + '|' + cat, b = spot(key), from = t.words(b), to = t.words(b + 1);
    if (to <= from) return null;
    const buf = await read('words', from, to - from), at = { i: 0 };
    while (at.i < buf.length) {
      const n = varint(buf, at), name = dec.decode(buf.subarray(at.i, at.i += n)), count = varint(buf, at), size = varint(buf, at);
      if (name !== key) { at.i += size; continue; }
      const ids = new Uint32Array(count), w = new Uint8Array(count); let id = 0;
      for (let k = 0; k < count; k++) { id += varint(buf, at); ids[k] = id; w[k] = buf[at.i++]; }
      return { ids, w };
    }
    return null;
  }
  async function head(ids) {
    const t = await table(), out = new Map();
    await Promise.all([...new Set(ids.map(i => Math.floor(i / BLOCK)))].map(async k => {
      const from = t.heads(k), to = t.heads(k + 1); let i = k * BLOCK;
      for (const l of dec.decode(await read('heads', from, to - from)).split('\n')) { if (l) { const [b, p, text, up] = l.split('\t'); out.set(i, { b: +b, p: +p, text, up }); } i++; }
    }));
    return out;
  }
  // the chapters of one shelf nearest to the matter, one from each book, the fullest match first
  let names = null;
  const shelf = () => names ||= read('books', 0, 0).then(b => new Map(dec.decode(b).split('\n').map(l => l.split('\t')).map(([b, title, author]) => [+b, { title, author }]))).catch(e => { names = null; throw e; });
  return async function find(matter, cat, max = 5) {
    const want = stems(matter).slice(0, 5); if (!want.length) return [];
    const { docs } = await table(), lists = await Promise.all(want.map(s => postings(s, cat))), sum = new Map(), hits = new Map();
    lists.forEach(l => { if (!l) return; const idf = Math.log(1 + docs / 40 / l.ids.length + 1); l.ids.forEach((id, k) => { sum.set(id, (sum.get(id) || 0) + l.w[k] / 255 * idf); hits.set(id, (hits.get(id) || 0) + 1); }); });
    const need = want.length > 3 ? want.length - 1 : want.length, top = [...sum].filter(([id]) => hits.get(id) >= need).map(([id, v]) => [id, v * (hits.get(id) / want.length) ** 2]).sort((a, b) => b[1] - a[1]).slice(0, max * 6);
    const [h, name] = await Promise.all([head(top.map(([id]) => id)), shelf()]), seen = new Set(), out = [];
    for (const [id, score] of top) { const d = h.get(id); if (!d || seen.has(d.b)) continue; seen.add(d.b); out.push({ ...d, ...name.get(d.b), score, cat }); if (out.length >= max) break; }
    return out;
  };
}
// from Cloudflare's store, kept warm in the isolate
const kept = new Map();
export const fromStore = (store, prefix = 'map/') => atlas(async (file, offset, length) => {
  const id = file + offset + ':' + length, old = kept.get(id); if (old) return old;
  const o = await store.get(prefix + file, length ? { range: { offset, length } } : undefined); if (!o) throw new Error('map: missing');
  const v = new Uint8Array(await o.arrayBuffer()); if (kept.size > 400) kept.delete(kept.keys().next().value); if (length < 600000) kept.set(id, v); return v;
});
