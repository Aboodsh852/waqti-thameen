// The library beside its readers. A read from the bucket takes a tenth of a second and only six may run at once, while a question needs some two hundred.
// So each of the eight parts of the library has a reader of its own (a Durable Object) that keeps its part on its own disk, and they all search together.
// The desk, another such object, answers the question beside them. Each fills its disk by itself from the bucket; until then it reads from the bucket.
import { DurableObject } from 'cloudflare:workers';
import { bucket } from './shelf.mjs';
import { Stacks } from './stacks.mjs';
const CHUNK = 65536, STEP = 128, NEAR = { locationHint: 'eeur' }; // the bucket lives in Eastern Europe

/** files kept in rows of 64 KB on the object's own disk */
export class Local {
  constructor(ctx, B) { this.sql = ctx.storage.sql; this.ctx = ctx; this.far = bucket(B); this.bucket = B; this.sql.exec('CREATE TABLE IF NOT EXISTS files(name TEXT PRIMARY KEY, id INTEGER, size INTEGER, etag TEXT, have INTEGER); CREATE TABLE IF NOT EXISTS rows(id INTEGER, n INTEGER, b BLOB, PRIMARY KEY(id, n)) WITHOUT ROWID;'); this.known = new Map([...this.sql.exec('SELECT name, id, size, have FROM files')].filter(f => f.have >= f.size).map(f => [f.name, f])); }
  cut(f, from, length) { const o = new Uint8Array(length), a = Math.floor(from / CHUNK), z = Math.floor((from + length - 1) / CHUNK); for (const r of this.sql.exec('SELECT n, b FROM rows WHERE id = ? AND n BETWEEN ? AND ?', f.id, a, z)) { const at = r.n * CHUNK, b = new Uint8Array(r.b), s = Math.max(0, from - at), e = Math.min(b.length, from + length - at); if (e > s) o.set(b.subarray(s, e), at + s - from); } return o.buffer; }
  async get(name) { const f = this.known.get(name); return f ? this.cut(f, 0, f.size) : this.far.get(name); }
  async range(name, from, length) { const f = this.known.get(name); return f && from + length <= f.size ? this.cut(f, from, length) : this.far.range(name, from, length); }
  /** brings a little more of what is missing; true when nothing is left. A file that changed in the bucket is brought again */
  async fill(names, budget = 48) {
    let id = [...this.sql.exec("SELECT COALESCE(MAX(id), 0) AS m FROM files WHERE name <> 'me'")][0].m; for (const name of names) {
      let f = [...this.sql.exec('SELECT * FROM files WHERE name = ?', name)][0]; if (!f) { const h = await this.bucket.head(name); if (!h) continue; f = { name, id: ++id, size: h.size, etag: h.etag, have: 0 }; this.sql.exec('INSERT INTO files VALUES(?, ?, ?, ?, 0)', name, f.id, f.size, f.etag); }
      while (f.have < f.size) { if (budget-- <= 0) return false; const length = Math.min(CHUNK * STEP, f.size - f.have), x = new Uint8Array(await this.far.range(name, f.have, length)); this.ctx.storage.transactionSync(() => { for (let p = 0; p < x.length; p += CHUNK) this.sql.exec('INSERT OR REPLACE INTO rows VALUES(?, ?, ?)', f.id, (f.have + p) / CHUNK, x.slice(p, p + CHUNK).buffer); this.sql.exec('UPDATE files SET have = ? WHERE id = ?', f.have + x.length, f.id); }); f.have += x.length; } this.known.set(name, f);
    } return true;
  }
  /** drops the files that are no longer the bucket's */
  async fresh(names) { let gone = false; for (const f of [...this.sql.exec("SELECT name, id, etag FROM files WHERE name <> 'me'")]) { const h = names.includes(f.name) ? await this.bucket.head(f.name) : null; if (h && h.etag === f.etag) continue; this.sql.exec('DELETE FROM rows WHERE id = ?', f.id); this.sql.exec('DELETE FROM files WHERE id = ?', f.id); this.known.delete(f.name); gone = true; } return gone; }
}
/** what both kinds of object share: a disk that fills itself, step by step, by alarms */
class Kept extends DurableObject {
  constructor(ctx, env) { super(ctx, env); this.disk = new Local(ctx, env.LIBRARY); this.me = this.disk.sql.exec('SELECT id FROM files WHERE name = ?', 'me').toArray()[0]?.id ?? null; }
  /** which one of them it is, told by whoever calls it; the first call sets it to work on its disk */
  who(k) { if (this.me !== null) return this.me; this.me = k; this.disk.sql.exec("INSERT OR REPLACE INTO files VALUES('me', ?, 0, '', 0)", k); this.ctx.waitUntil(this.ctx.storage.setAlarm(Date.now() + 200)); return k; }
  async alarm() { if (this.me === null) return; if (await this.disk.fill(await this.names())) { await this.ctx.storage.put('whole', Date.now()); this.forget(); } else await this.ctx.storage.setAlarm(Date.now() + 20); }
  /** after a new edition of the library: what changed is brought again */
  async renew(k) { this.who(k); const gone = await this.disk.fresh(await this.names()); this.disk.sql.exec("INSERT OR REPLACE INTO files VALUES('me', ?, 0, '', 0)", this.me); await this.ctx.storage.delete('whole'); await this.ctx.storage.setAlarm(Date.now() + 100); this.forget(); return gone; }
  async state(k) { this.who(k); const f = [...this.disk.sql.exec("SELECT COUNT(*) AS n, SUM(have) AS have, SUM(size) AS size FROM files WHERE name <> 'me'")][0]; return { ...f, whole: !!(await this.ctx.storage.get('whole')), disk: this.ctx.storage.sql.databaseSize }; }
}

/** one eighth of the library */
export class Part extends Kept {
  forget() { this.B = null; }
  /** the files of this part: the bucket is asked once */
  async names() { const k = this.me, L = []; let cursor; do { const r = await this.env.LIBRARY.list({ prefix: `k/${k}/`, cursor }); L.push(...r.objects.map(o => o.key)); cursor = r.truncated ? r.cursor : null; } while (cursor); return ['k/head.json', ...L.filter(n => /\/(words|packs)\.bin$|\/(post|pack)\.bin\.\d+$/.test(n)).sort()]; }
  async open(k) { this.who(k); this.B ||= new Stacks(this.disk, 'k/', { part: k, room: 12e6 }); await this.B.open(); return this.B; }
  /** counts: how many each shelf (or each chosen book) may give */
  async look(k, ways, counts, { only = null, ...o } = {}) { const B = await this.open(k); return [...await B.look(ways, s => counts[s] || 0, { ...o, only: only && new Set(only) })]; }
  async read(k, places) { return (await this.open(k)).read(places); }
  async raw(k, at, n) { return (await this.open(k)).raw(at, n); }
  async counts(k, list) { return (await this.open(k)).counts(list); }
}

/** the whole library as the desk sees it: it knows the names of the books, and asks the eight for the rest */
export class Far extends Stacks {
  constructor(store, ns, at = 'k/') { super(store, at, { part: -1 }); this.ns = ns; this.stubs = []; }
  stub(k) { return this.stubs[k] ||= this.ns.get(this.ns.idFromName('p' + k), NEAR); }
  /** a reader that fell asleep in the middle is asked once more */
  async call(k, what, ...a) { for (let t = 0; ; t++) try { return await this.stub(k)[what](k, ...a); } catch (e) { this.stubs[k] = null; if (t > 1) throw e; await new Promise(y => setTimeout(y, 120 * (t + 1))); } }
  async look(ways, keep, { only = null, ...o } = {}) {
    await this.open(); const out = new Map(), jobs = this.parts.map((P, k) => { const mine = only && P.books.filter(x => only.has(x[0])).map(x => x[0]); if (only && !mine.length) return []; const counts = Object.fromEntries((o.one ? ['all'] : only ? mine : P.shelves.map(s => s[0])).map(s => [s, keep(s)])); return this.call(k, 'look', ways, counts, { ...o, ...(only && { only: mine }) }); });
    for (const L of await Promise.all(jobs)) for (const [s, x] of L) out.set(s, [...(out.get(s) || []), ...x]); for (const [s, L] of out) out.set(s, L.sort((x, y) => y[1] - x[1]).slice(0, keep(s))); return out;
  }
  async read(places) { const by = new Map(); for (const p of places) { const k = this.partOf(p); if (!by.has(k)) by.set(k, []); by.get(k).push(p); } const got = new Map(); await Promise.all([...by].map(async ([k, L]) => { for (const x of await this.call(k, 'read', L)) got.set(x.at, x); })); return places.map(p => got.get(p)).filter(Boolean); }
  async raw(at, n = 1) { await this.open(); return this.call(this.partOf(at), 'raw', at, n); }
  async counts(list) { await this.open(); const all = await Promise.all(this.parts.map((_, k) => this.call(k, 'counts', list))); return list.map((_, i) => all.reduce((n, c) => n + c[i], 0)); }
}
/** the small books and the fatwas, which the desk keeps by itself */
export const SMALL = ['k/head.json', ...['dict.bin', 'blocks.bin', 'meta.json', 'lens.bin', 'post.bin', 'sig.bin', 'text.bin'].map(f => 'f/' + f), ...['keys.bin', 'text.bin', 'blocks.bin', 'meta.json', 'quran.bin', 'aya.bin', 'aya.idx', ...['had', 'sun', 'men'].flatMap(n => ['bin', 'idx', 'key', 'json'].map(e => n + '.' + e))].map(f => 'w/' + f), ...['dict.bin', 'blocks.bin', 'meta.json', 'lens.bin', 'post.bin', 'sig.bin', 'text.bin'].map(f => 'f2/' + f)];
/** the one who answers: he keeps the small books and the fatwas on his own disk, and asks the eight for the rest */
export class Clerk extends Kept {
  /** a new release may need files that the disk does not know yet: it is set to work again */
  async missing() { if (!(await this.ctx.storage.get('whole'))) return; if ((await this.names()).some(n => !this.disk.known.has(n))) { await this.ctx.storage.delete('whole'); await this.ctx.storage.setAlarm(Date.now() + 100); } }
  forget() { this.at = null; }
  async names() {
    const list=SMALL.slice();
    if(this.env.HEAD_INDEX==='1')list.push('h40/dict.bin','h40/post.bin');
    if(this.env.VOICE_INDEX==='1')list.push('v40/dict.bin','v40/post.bin','v40/aliases.json');
    return list;
  }
  /** the same surroundings, with the library at hand */
  near() { this.who(0); this.grown ||= this.ctx.waitUntil(this.missing()) || true; return this.at ||= { ...this.env, SHELVES: this.disk, STACKS: new Far(this.disk, this.env.PART) }; }
}
/** the names of the chapters of one eighth of the library, by their meaning: 1,024 signs for each. They are gone over one by one, in some hundredths of a second */
const ones = x => { x -= (x >>> 1) & 0x55555555; x = (x & 0x33333333) + ((x >>> 2) & 0x33333333); return Math.imul((x + (x >>> 4)) & 0x0f0f0f0f, 0x01010101) >>> 24; };
export class Heads extends Clerk {
  forget() { this.S = null; } async names() { return [`h/${this.me}.sig`, `h/${this.me}.at`]; }
  async open(k) { this.who(k); if (this.S) return; const [s, a] = await Promise.all([`h/${k}.sig`, `h/${k}.at`].map(n => this.disk.get(n))), A = new Uint32Array(a), n = A[0]; this.S = new Uint32Array(s); this.A = A.subarray(1, n + 2); this.P = A.subarray(n + 2); }
  /** Q: the signs of two or three wordings. The nearest names: [[signs that differ, place], …] */
  async find(k, Q, top = 14, far = 340) { await this.open(k); const S = this.S, n = S.length / 32, m = Q.length, out = []; let low = far * m; for (let d = 0, p = 0; d < n; d++, p += 32) { let h = 0; for (let j = 0; j < 8; j++) h += ones(S[p + j] ^ Q[0][j]); if (h > 98) continue; /* a quarter of the signs is enough to leave most of them */ h = 0; for (const q of Q) for (let j = 0; j < 32; j++) h += ones(S[p + j] ^ q[j]); if (h < low) { out.push([h / m, d]); if (out.length > top * 8) { out.sort((x, y) => x[0] - y[0]); out.length = top; low = out.at(-1)[0] * m; } } } out.sort((x, y) => x[0] - y[0]); return out.slice(0, top).flatMap(([h, d]) => [...this.P.subarray(this.A[d], Math.min(this.A[d + 1], this.A[d] + 2))].map(x => [Math.round(h), k * 1e8 + x])); }
}
const signOf = v => { const o = new Uint32Array(32); for (let i = 0; i < 1024; i++) if (v[i] > 0) o[i >> 5] |= 1 << (i & 31); return o; };
/** the chapters of all the books whose names are nearest in meaning to some texts: [[signs that differ, place], …] */
export const chaptersOf = env => async (vecs, top = 14) => { const Q = vecs.map(signOf); return (await Promise.all(Array.from({ length: 8 }, (_, k) => env.HEADS.get(env.HEADS.idFromName('h' + k), NEAR).find(k, Q, top).catch(() => [])))).flat().sort((x, y) => x[0] - y[0]); };
export const NEARBY = NEAR;
