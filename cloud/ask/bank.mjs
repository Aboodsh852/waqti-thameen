import { guard } from './ready.mjs';
// The memory. A general question that was answered once, and surely, is kept with the signs of its meaning; when it is asked again in other words its answer is
// opened for a sixth of the price. Three locks stand before it: both strong models must say that the two questions are one, with the same conditions, and the
// second must say that the kept text answers this reader. On trial 12 of 16 rewordings opened, and none of 24 look-alikes (2026-12-26).
// The question and its answer are kept for 150 days at most, without a name, an account or a device, as the page of privacy says.
const SAME = { same: { type: 'noul', instructions: 'هل السؤالان عن مسألة واحدة بشروطها المؤثرة نفسها، فيكون جواب أحدهما جوابا تاما للآخر؟' } };
const FITS = { full: { type: 'noul', instructions: 'هل يعرف القارئ من ألفاظ هذا النص وحده جواب كل ما سأل عنه في حاله هو؟' } };
const ones = x => { x -= (x >>> 1) & 0x55555555; x = (x & 0x33333333) + ((x >>> 2) & 0x33333333); return Math.imul((x + (x >>> 4)) & 0x0f0f0f0f, 0x01010101) >>> 24; };
export const sign = v => { const o = new Uint32Array(32); for (let i = 0; i < 1024; i++) if (v[i] > 0) o[i >> 5] |= 1 << (i & 31); return [...o]; };
const DAYS = 150, day = () => Math.floor(Date.now() / 86400000);
/** the kept answers on the disk of one desk; the signs lie in memory, 128 bytes for each */
export class Vault {
  constructor(sql, most = 60000) { this.sql = sql; this.most = most; sql.exec('CREATE TABLE IF NOT EXISTS bank(id TEXT PRIMARY KEY, made INTEGER, q TEXT, sig BLOB, ans TEXT, hits INTEGER DEFAULT 0)'); sql.exec('CREATE TABLE IF NOT EXISTS mark(k TEXT PRIMARY KEY, n INTEGER)'); this.load(); }
  load() { this.sql.exec('DELETE FROM bank WHERE made < ?', day() - DAYS); this.S = new Map([...this.sql.exec('SELECT id, sig FROM bank')].map(r => { const b = r.sig instanceof ArrayBuffer ? r.sig : r.sig.buffer.slice(r.sig.byteOffset, r.sig.byteOffset + r.sig.byteLength); return [r.id, new Uint32Array(b)]; })); this.today = day(); }
  put({ id, q, sig, ans }) { const s = new Uint32Array(sig); this.sql.exec('INSERT OR REPLACE INTO bank(id, made, q, sig, ans) VALUES(?, ?, ?, ?, ?)', id, day(), q, s.buffer, JSON.stringify(ans)); this.S.set(id, s); if (this.S.size > this.most) { this.sql.exec('DELETE FROM bank WHERE id IN (SELECT id FROM bank ORDER BY hits, made LIMIT ?)', Math.ceil(this.most / 10)); this.load(); } }
  drop(id) { this.sql.exec('DELETE FROM bank WHERE id = ?', id); this.S.delete(id); }
  /** far: how many of the 1,024 signs may differ before the models are not even asked */
  find({ sig, far = 330, most = 2 }) { if (this.today !== day()) this.load(); const s = new Uint32Array(sig), L = []; for (const [id, x] of this.S) { let h = 0; for (let k = 0; k < 32; k++) h += ones(x[k] ^ s[k]); if (h <= far) L.push([h, id]); } return L.sort((a, b) => a[0] - b[0]).slice(0, most).map(([h, id]) => { const r = [...this.sql.exec('SELECT q, ans FROM bank WHERE id = ?', id)][0]; return { h, id, q: r.q, ans: JSON.parse(r.ans) }; }); }
  used(id) { this.sql.exec('UPDATE bank SET hits = hits + 1 WHERE id = ?', id); }
  /** the number of the next question of the night */
  next() { const n = [...this.sql.exec("SELECT n FROM mark WHERE k = 'seed'")][0]?.n || 0; this.sql.exec("INSERT OR REPLACE INTO mark(k, n) VALUES('seed', ?)", n + 1); return { n }; }
  /** what comes over from another desk */
  serve(what, o) { return what === 'find' ? this.find(o) : what === 'put' ? (this.put(o), 1) : what === 'drop' ? (this.drop(o.id), 1) : what === 'used' ? (this.used(o.id), 1) : what === 'next' ? this.next() : { size: this.S.size }; }
}
/** the one desk that remembers, as the others see it */
export const bankOf = env => env.DESK && (async (what, o = {}) => (await env.DESK.get(env.DESK.idFromName('memory')).fetch('https://desk/memory/' + what, { method: 'POST', body: JSON.stringify(o) })).json());
/** the kept answer of the same question, or null */
export async function recall(bank, q, sig, clef, { same = .72, fits = .74, why = null } = {}) {
  for (const x of await bank('find', { sig })) {
    if (guard(x.ans)?.level !== 'sure') continue;
    const two = `السؤال الأول:\n${q.slice(0, 600)}\n\nالسؤال الثاني، وقد أجيب عنه:\n${x.q.slice(0, 600)}`, no = v => why?.push([x.h, x.q.slice(0, 60), v]);
    if ((await clef('clef-flash', two, SAME, 'same-flash')).same.noul < .35) { no('no'); continue; } const [a, b] = await Promise.all([clef('clef', two, SAME, 'same'), clef('clef-2', two, SAME, 'same2')]), v = (a.same.noul + b.same.noul) / 2; no(+v.toFixed(2)); if (a.same.noul < .5 || v < same) continue;
    const c = await clef('clef-2', `سؤال القارئ:\n${q.slice(0, 600)}\n\nالنص المعروض عليه:\n${(x.ans.lead || '').slice(0, 800)}`, FITS, 'fits'); no('fits ' + c.full.noul.toFixed(2)); if (c.full.noul < fits) continue; bank('used', { id: x.id }).catch(() => {}); return { ...guard(x.ans), of: x.id };
  } return null;
}
