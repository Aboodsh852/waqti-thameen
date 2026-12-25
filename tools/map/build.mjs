// Builds the map of chapters from an installed Shamela desktop library. Reads only.
//   java -cp "lib/*;." Dump <shamela>/database/store <out>        headings -> titles.tsv
//   node tools/map/build.mjs <shamela>/database <out>             titles.tsv -> words, heads
import fs from 'node:fs'; import path from 'node:path'; import { DatabaseSync } from 'node:sqlite';
import { BLOCK, BUCKETS, HEADER, spot, stems } from '../../cloud/ask/map.mjs';
const [, , root, out] = process.argv, t0 = Date.now(), CAP = 30000;
const master = new DatabaseSync(path.join(root, 'master.db'), { readOnly: true }), shelf = new Map(master.prepare('select book_id i,book_category c from book where hidden=0').all().map(b => [b.i, b.c]));
const by = new Map();
for (const l of fs.readFileSync(path.join(out, 'titles.tsv'), 'utf8').split('\n')) { const [b, id, p, text] = l.split('\t'); if (!text || !shelf.has(+b) || +p < 1) continue; if (!by.has(+b)) by.set(+b, []); by.get(+b).push([+id, +p, text]); }
const file = new Map(); for (const d of fs.readdirSync(path.join(root, 'book'))) for (const f of fs.readdirSync(path.join(root, 'book', d))) if (f.endsWith('.db')) file.set(+f.slice(0, -3), path.join(root, 'book', d, f));
const post = new Map(), heads = [], offs = [0]; let n = 0, block = [], size = 0, lost = 0;
const flush = () => { const b = Buffer.from(block.join('\n')); heads.push(b); size += b.length; offs.push(size); block = []; };
const memo = new Map(), stem = s => { let v = memo.get(s); if (!v) { v = stems(s); if (memo.size > 200000) memo.clear(); memo.set(s, v); } return v; };
for (const [b, list] of [...by].sort((x, y) => x[0] - y[0])) {
  const up = new Map(); try { const d = new DatabaseSync(file.get(b), { readOnly: true }); for (const x of d.prepare('select id,parent from title').all()) up.set(x.id, x.parent); d.close(); } catch { lost++; }
  const name = new Map(list.map(r => [r[0], r[2]])), cat = shelf.get(b);
  for (const [id, p, text] of list) {
    const over = []; let k = up.get(id), g = 0; while (k && g++ < 4) { over.unshift((name.get(k) || '').slice(0, 60)); k = up.get(k); }
    const own = stem(text.slice(0, 160)); if (!own.length || /^[\s\d٠-٩().\[\]-]*(فهرس|فهارس|المصادر|المراجع|محتويات)/.test(text)) continue;
    const above = [...new Set(over.flatMap(stem))].filter(x => !own.includes(x)), len = Math.sqrt(own.length);
    const put = (s, w) => { const key = s + '|' + cat; let l = post.get(key); if (!l) post.set(key, l = []); l.push(n, Math.max(1, Math.round(255 * w))); };
    for (const s of own) put(s, 1 / len); for (const s of above) put(s, .35 / len);
    block.push([b, p, text.slice(0, 120), over.join(' › ')].join('\t').replace(/\n/g, ' ')); if (block.length === BLOCK) flush(); n++;
  }
}
if (block.length) flush();
const num = (v, o) => { while (v > 127) { o.push(v % 128 + 128); v = Math.floor(v / 128); } o.push(v); }, buckets = Array.from({ length: BUCKETS }, () => []);
for (const [key, flat] of post) {
  let pairs = []; for (let i = 0; i < flat.length; i += 2) pairs.push([flat[i], flat[i + 1]]);
  if (pairs.length > CAP) pairs = pairs.sort((a, b) => b[1] - a[1]).slice(0, CAP).sort((a, b) => a[0] - b[0]);
  const body = []; let last = 0; for (const [id, w] of pairs) { num(id - last, body); body.push(w); last = id; }
  const k = Buffer.from(key), h = []; num(k.length, h); const c = []; num(pairs.length, c); num(body.length, c); buckets[spot(key)].push(Buffer.concat([Buffer.from(h), k, Buffer.from(c), Buffer.from(body)]));
}
const base = HEADER + (BUCKETS + 1) * 4 + offs.length * 4, table = Buffer.alloc(base); table.write('WMAP1'); table.writeUInt32LE(offs.length, 8); table.writeUInt32LE(n, 12);
let at = base; const w = fs.openSync(path.join(out, 'words'), 'w'); fs.writeSync(w, table);
buckets.forEach((b, i) => { table.writeUInt32LE(at, HEADER + i * 4); for (const x of b) { fs.writeSync(w, x); at += x.length; } }); table.writeUInt32LE(at, HEADER + BUCKETS * 4);
offs.forEach((o, i) => table.writeUInt32LE(o, HEADER + (BUCKETS + 1 + i) * 4)); fs.writeSync(w, table, 0, base, 0); fs.closeSync(w); fs.writeFileSync(path.join(out, 'heads'), Buffer.concat(heads));
const line = s => (s || '').replace(/[\t\n]/g, ' ').trim();
fs.writeFileSync(path.join(out, 'books'), master.prepare('select b.book_id i,b.book_name n,a.author_name a from book b left join author a on a.author_id=b.main_author where b.hidden=0').all().filter(b => by.has(b.i)).map(b => [b.i, line(b.n), line(b.a)].join('\t')).join('\n'));
console.log(`books ${by.size} (without a tree ${lost})  chapters ${n}  keys ${post.size}  words ${(at / 1e6).toFixed(1)} MB  heads ${(size / 1e6).toFixed(1)} MB  ${((Date.now() - t0) / 1000).toFixed(0)}s`);
