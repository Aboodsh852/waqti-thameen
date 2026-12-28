// All the books of the library, in eight parts, read by ranges from the bucket: every passage with its printed volume and page and its chapter.
// Made on the laptop (tools/library). Nothing here calls a model. The whole of it must fit beside the fatwas in the 128 MB of one worker.
import { key, stem, words } from './shelf.mjs';
const BLOCK = 96, PART = 64e6, WINDOW = 1 << 19, FAR = 1e8, ROOM = 22e6;
/** a block of the text: a byte for a common letter, 255 before the bytes of a rare one */
async function unpack(b, letters) {
  const x = new Uint8Array(await new Response(new Blob([b]).stream().pipeThrough(new DecompressionStream('deflate-raw'))).arrayBuffer()), o = new Uint16Array(x.length); let n = 0;
  for (let i = 0; i < x.length; i++) { const c = x[i]; if (c < 128) o[n++] = c; else if (c < 255) o[n++] = letters[c - 128]; else { const l = x[++i]; for (const ch of new TextDecoder().decode(x.subarray(i + 1, i + 1 + l)).split('')) o[n++] = ch.charCodeAt(0); i += l; } }
  return new TextDecoder('utf-16le').decode(o.subarray(0, n));
}
let scratch = null; const table = () => scratch ||= { s: new Float32Array(WINDOW), m: new Uint8Array(WINDOW), rows: new Uint32Array(32768) };
const COUNT = Uint8Array.from({ length: 64 }, (_, x) => { let c = 0; for (; x; x &= x - 1) c++; return c; });

/** A passage may begin in the middle of a sentence, and «… does not break the fast» may lose its «not». Its beginning is brought from the
 * passage before it; where that is out of reach (null) the torn sentence is dropped. */
// A colon ends nothing: «it was said:» and «if it is objected:» belong to what comes after them, or an objection would pass for the ruling.
const STOP = /[.؟!\n][\s"»)\]﴾]*$/;
export function whole(text, prev) {
  if (prev === '' || prev && STOP.test(prev)) return { text }; if (prev === null) { const m = /[.؟!؛\n]\s*/.exec(text); return { text: m && m.index < text.length * .6 ? text.slice(m.index + m[0].length) : text, torn: !(m && m.index < text.length * .6) }; }
  prev = prev.trimEnd(); let a = -1; for (const m of prev.matchAll(/[.؟!؛\n]\s*/g)) if (m.index + m[0].length < prev.length) a = m.index + m[0].length; const tail = prev.slice(Math.max(a, 0)).trim(); return tail.length <= 420 ? { text: tail + ' ' + text } : { text: tail.slice(tail.indexOf(' ', tail.length - 400) + 1) + ' ' + text, torn: true };
}

export class Stacks {
  /** part: only this eighth of the library is opened (-1: none of them, only the names); room: how many bytes of lists are held */
  constructor(store, at = 'k/', { part = null, room = ROOM } = {}) { this.store = store; this.at = at; this.part = part; this.room = room; this.lists = new Map(); this.held = 0; }
  open() { return this.opening ||= this.load().catch(e => { this.opening = null; throw e; }); }
  async load() {
    const raw = new TextDecoder().decode(await this.store.get(this.at + 'head.json')); this.edition = key(raw); const h = JSON.parse(raw); this.names = h.names; this.shelves = h.shelves; this.count = h.parts.reduce((n, p) => n + p.books.length, 0); this.pages = h.pages; this.letters = Uint16Array.from(h.letters, c => c.charCodeAt(0));
    this.parts = await Promise.all(h.parts.map(async (p, k) => {
      if (!p.n || this.part !== null && this.part !== k) return { ...p, k };
      const [w, l] = await Promise.all(['words.bin', 'packs.bin'].map(f => this.store.get(`${this.at}${k}/${f}`))), a = new Uint32Array(w), n = a.length / 2, lens = new Uint32Array(l);
      // where a list or a block begins: kept for every 64th, the rest is added up
      const o = { ...p, k, keys: a.subarray(0, n), lay: a.subarray(n), lens, from: new Float64Array((n >> 6) + 1), start: new Float64Array((lens.length >> 6) + 1) };
      let x = 0; for (let i = 0; i < n; i++) { if (!(i & 63)) o.from[i >> 6] = x; x += o.lay[i] & 0xffffff; } x = 0; for (let i = 0; i < lens.length; i++) { if (!(i & 63)) o.start[i >> 6] = x; x += lens[i]; }
      return o;
    })); return this;
  }
  find(P, w) { const k = key(w); let a = 0, z = P.keys.length - 1; while (a <= z) { const m = (a + z) >> 1; if (P.keys[m] === k) return m; if (P.keys[m] < k) a = m + 1; else z = m - 1; } return -1; }
  df(P, i) { return Math.exp((P.lay[i] >>> 24) / 16); }
  /** the places of a word of the question, trying it bare when a letter is joined to it */
  slot(P, w) { let i = this.find(P, w), x = w; for (let r = 0; r < 2 && x.length > 3 && 'وفبلك'.includes(x[0]); r++) { x = stem(x.slice(1)); if (x.length < 3) break; const j = this.find(P, x); if (j >= 0 && (i < 0 || this.df(P, j) > 1.5 * this.df(P, i))) i = j; } return i; }
  async bytes(P, name, from, length) {
    const file = `${this.at}${P.k}/${name}.`, p = Math.floor(from / PART), a = from - p * PART; if (a + length <= PART) return new Uint8Array(await this.store.range(file + p, a, length));
    const [x, y] = await Promise.all([this.store.range(file + p, a, PART - a), this.store.range(file + (p + 1), 0, length - (PART - a))]), o = new Uint8Array(length); o.set(new Uint8Array(x)); o.set(new Uint8Array(y), PART - a); return o;
  }
  list(P, i) {
    const id = P.k * FAR + i, old = this.lists.get(id); if (old) { this.lists.delete(id); this.lists.set(id, old); return old.b; }
    let at = P.from[i >> 6]; for (let j = i & ~63; j < i; j++) at += P.lay[j] & 0xffffff; const n = P.lay[i] & 0xffffff, b = this.bytes(P, 'post.bin', at, n);
    this.lists.set(id, { b, n }); this.held += n; b.catch(() => { if (this.lists.delete(id)) this.held -= n; });
    for (const [j, x] of this.lists) { if (this.held < this.room) break; if (j !== id) { this.lists.delete(j); this.held -= x.n; } } return b;
  }
  /** ways: [[[word, …] of one concept, …], …]; keep(shelf) → how many. The best passages of every shelf of every part: Map shelf → [[place, worth]].
   * only: a set of books; then every book of it is a shelf by itself, under its own number. one: they are a single shelf, 'all', and the strongest
   * passage leads wherever it stands, by its worth and not by its rank in its own book */
  async look(ways, keep, { k1 = .8, weight = [1.2, .9, .9, .8, .7], only = null, one: single = false } = {}) {
    await this.open(); const out = new Map(), W = ways.map(w => w.map(c => [...new Set(c.flatMap(words))]).filter(c => c.length).slice(0, 5)).filter(w => w.length);
    const one = async P => {
      const spans = !P.keys ? [] : only ? P.books.flatMap(([b, , from], i) => only.has(b) && keep(single ? 'all' : b) > 0 ? [[single ? 'all' : b, from, i + 1 < P.books.length ? P.books[i + 1][2] : P.n]] : []) : P.shelves.filter(([s]) => keep(s) > 0); if (!spans.length) return; const plans = W.map(w => w.map(c => [...new Set(c.map(x => this.slot(P, x)).filter(i => i >= 0))].slice(0, 6)).filter(c => c.length)), best = new Map(spans.map(([s]) => [s, new Map()])), N = P.n;
      for (const [wi, w] of plans.entries()) {
        if (!w.length || w.length < W[wi].length - 1) continue; // most of the matter is not in these books at all
        const got = await Promise.all(w.map((c, ci) => Promise.all(c.map(async i => { try { return { b: await this.list(P, i), p: 0, d: -1, tf: 0, bit: 1 << ci, idf: Math.log(1 + (N - this.df(P, i) + .5) / (this.df(P, i) + .5)) }; } catch { return null; } })))), L = got.flat().filter(Boolean);
        const next = x => { const b = x.b; if (x.p >= b.length) { x.d = Infinity; return; } // Delta = at most twice the number of rows in a part; all values fit in 28 bits.
          let c=b[x.p++],v=c&127,shift=7;
          while(c>127){c=b[x.p++];v|=(c&127)<<shift;shift+=7}
          x.d+=(v>>>1)+1;x.tf=v&1?b[x.p++]:1; };
        for (const x of L) next(x); const full = w.length, least = full <= 2 ? full : full - 1, tops = new Map(spans.map(([s]) => [s, { t: [], low: 0 }]));
        // nothing is awaited from here on, so the tables are never shared by two questions
        const { s, m, rows } = table(); for (let base = 0; base < N; base += WINDOW) {
          const end = Math.min(N, base + WINDOW); if (!spans.some(([, a, z]) => a < end && z > base)) { for (const x of L) while (x.d < end) next(x); continue; } m.fill(0);
          let count=0;
          for(const x of L){
            const {idf,bit}=x;
            while(x.d<end){
              const d=x.d-base,mask=m[d],v=idf*x.tf*(k1+1)/(x.tf+k1);
              if(mask&bit)s[d]+=.25*v;
              else {
                s[d]=mask?s[d]+v:v;
                m[d]=mask|bit;
                if(COUNT[mask]+1===least){
                  if(count<rows.length)rows[count]=d;
                  count++;
                }
              }
              next(x);
            }
          }
          // Traverse only addresses that reached the minimum. For dense queries
          // switch to the flat scan. In both cases equal scores keep source order.
          if(!count)continue;
          const sparse=count<=rows.length;
          if(sparse)rows.subarray(0,count).sort();
          for (const [name,a,z] of spans){
            const T=tops.get(name),n=keep(name),lo=Math.max(a-base,0),hi=Math.min(z,end)-base;
            if(lo>=hi)continue;
            let i=lo;
            if(sparse){
              i=0;let r=count;
              while(i<r){const mid=(i+r)>>>1;if(rows[mid]<lo)i=mid+1;else r=mid}
            }
            for(const size=sparse?count:hi;i<size;i++){
              const d=sparse?rows[i]:i;
              if(d>=hi)break;
              const c=COUNT[m[d]];if(c<least)continue;
              const v=s[d]*(c===full?1:.55);
              if(v>T.low){
                T.t.push([base+d,v]);
                if(T.t.length>=n*6){T.t.sort((x,y)=>y[1]-x[1]);T.t.length=n;T.low=T.t[n-1][1]}
              }
            }
          }
        }
        const most = got.reduce((n, c) => n + Math.max(0, ...c.filter(Boolean).map(x => x.idf)), 0) || 1;
        for (const name of new Set(spans.map(x => x[0]))) { const to = best.get(name); tops.get(name).t.sort((x, y) => y[1] - x[1]).slice(0, keep(name)).forEach(([d, v], r) => to.set(d, (to.get(d) || 0) + (single ? (weight[wi] ?? .6) * v / most : (weight[wi] ?? .6) / (6 + r) + v / 900))); }
      }
      for (const [s, to] of best) if (to.size) out.set(s, [...(out.get(s) || []), ...[...to].map(([d, v]) => [P.k * FAR + d, v])]);
    };
    for (let i = 0; i < this.parts.length; i += 2) await Promise.all(this.parts.slice(i, i + 2).map(one)); // two parts at a time: the lists of all eight do not fit together
    for (const [s, L] of out) out.set(s, L.sort((x, y) => y[1] - x[1]).slice(0, keep(s))); return out;
  }
  /** in how many passages each of some words stands */
  /** Candidate pages shared by the rarest unexpanded terms. A page number
   * is only a pointer; the caller must read it and verify the full wording. */
  async commonPages(terms, limit=64) {
    await this.open();
    const keys=[...new Set(terms.flatMap(words).filter(w=>w.length>=3))];
    if(keys.length<3)return [];
    const ids=[];
    for(const P of this.parts){
      if(!P.keys)continue;
      const slots=keys.map(w=>this.find(P,w)).filter(i=>i>=0)
        .sort((a,b)=>this.df(P,a)-this.df(P,b)).slice(0,5);
      if(slots.length<3||this.df(P,slots[0])>50000)continue;
      let active;
      for(const i of slots){
        if(active && (active.length===0 || active.length<=3))break;
        const buf=await this.list(P,i),next=[];
        let at=-1,cursor=0;
        for(let p=0;p<buf.length;){
          let c=buf[p++],value=c&127,shift=7;
          while(c>127){c=buf[p++];value|=(c&127)<<shift;shift+=7}
          if(value&1)p++;
          at+=(value>>>1)+1;
          if(active){
            while(cursor<active.length && active[cursor]<at)cursor++;
            if(cursor===active.length)break;
            if(active[cursor]!==at)continue;
          }
          next.push(at);
        }
        active=next;
      }
      for(const d of (active||[]).slice(0,Math.ceil(limit/this.parts.length)))ids.push(P.k*FAR+d);
    }
    return ids.slice(0,limit);
  }
  async counts(list) { await this.open(); return list.map(w => this.parts.reduce((n, P) => { if (!P.keys) return n; const i = this.slot(P, words(w)[0] || w); return n + (i < 0 ? 0 : this.df(P, i)); }, 0)); }
  partOf(at) { return Math.floor(at / FAR); }
  /** the title, the author and the year he died */
  about(b) { const n = this.names[b] || []; return { title: n[0] || '', author: n[1] || '', died: n[2] || 0 }; }
  /** the book a place is in */
  book(at) { const P = this.parts[Math.floor(at / FAR)], d = at % FAR, K = P.books; let a = 0, z = K.length - 1; while (a < z) { const m = (a + z + 1) >> 1; if (K[m][2] <= d) a = m; else z = m - 1; } return { b: K[a][0], s: K[a][1], from: K[a][2], to: a + 1 < K.length ? K[a + 1][2] : P.n }; }
  /** the passages that follow one another from a place known beforehand, just as they stand */
  async raw(at, n = 1) {
    const P = this.parts[Math.floor(at / FAR)], me = this.book(at), out = [], d0 = at % FAR, d1 = Math.min(d0 + n, me.to); const blocks = []; for (let b = Math.floor(d0 / BLOCK); b <= Math.floor((d1 - 1) / BLOCK); b++) blocks.push(b);
    const T = await Promise.all(blocks.map(async b => { let from = P.start[b >> 6]; for (let j = b & ~63; j < b; j++) from += P.lens[j]; return (await unpack(await this.bytes(P, 'pack.bin', from, P.lens[b]), this.letters)).split('\n'); })); for (let d = d0; d < d1; d++) { const c = (T[Math.floor(d / BLOCK) - blocks[0]][d % BLOCK] || '').split('\t'); if (c.length > 4) out.push({ at: P.k * FAR + d, b: me.b, s: me.s, p: +c[0], vol: c[1], page: c[2], head: c[3], text: c.slice(4).join(' ').replace(/\u0001/g, '\n') }); } return out;
  }
  /** where a book begins, and how many passages it has */
  span(b) { for (const P of this.parts) { const i = P.books.findIndex(x => x[0] === +b); if (i >= 0) return { at: P.k * FAR + P.books[i][2], n: (i + 1 < P.books.length ? P.books[i + 1][2] : P.n) - P.books[i][2] }; } return null; }
  /** passages by their places, each begun at the beginning of a sentence, with what follows it in the same chapter: { at, b, s, p, vol, page, head, text, torn, after } */
  async read(places) {
    const want = new Map(); for (const x of places) { const id = Math.floor(x / FAR) * FAR + Math.floor(x % FAR / BLOCK); if (!want.has(id)) want.set(id, []); want.get(id).push(x); } const out = new Map();
    await Promise.all([...want].map(async ([id, L]) => { const P = this.parts[Math.floor(id / FAR)], b = id % FAR; let from = P.start[b >> 6]; for (let j = b & ~63; j < b; j++) from += P.lens[j];
      try { const t = (await unpack(await this.bytes(P, 'pack.bin', from, P.lens[b]), this.letters)).split('\n'); for (const x of L) { const d = x % FAR, i = d - b * BLOCK, me = this.book(x), cut = l => { const c = (l || '').split('\t'); return c.length < 5 ? null : { p: +c[0], vol: c[1], page: c[2], head: c[3], text: c.slice(4).join(' ').replace(/\u0001/g, '\n') }; }, o = cut(t[i]); if (!o) continue; const near = j => { const g = d + j; if (g < me.from || g >= me.to) return null; const y = cut(t[i + j]); return y && y.head === o.head ? y : null; }; const prev = d > me.from && i > 0 ? near(-1)?.text ?? '' : null; out.set(x, { at: x, b: me.b, s: me.s, ...o, ...whole(o.text, d === me.from ? '' : prev), after: near(1) }); } } catch { /* one block out of reach: the others still answer */ } }));
    return places.map(x => out.get(x)).filter(Boolean);
  }
}
