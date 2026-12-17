"""Fill a missing year of death from the same author's other books, then pack the server's small index.
Usage: python tools/years.py"""
import collections, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
src = root / 'android/app/src/main/assets/shamela.tsv'
rows = [l.split('\t') for l in src.read_text(encoding='utf-8').splitlines() if l.strip()]
known = collections.defaultdict(collections.Counter)
for r in rows:
    if int(r[4] or 0) > 0: known[r[2].strip()][int(r[4])] += 1
filled = 0
for r in rows:
    if int(r[4] or 0) <= 0 and known.get(r[2].strip()):
        r[4] = str(known[r[2].strip()].most_common(1)[0][0]); filled += 1
src.write_text('\n'.join('\t'.join(r) for r in rows) + '\n', encoding='utf-8', newline='\n')
D = '0123456789abcdefghijklmnopqrstuvwxyz'
def b36(n):
    s = ''
    while True:
        s = D[n % 36] + s; n //= 36
        if not n: return s
prev, parts = 0, []
for i, c, y in sorted((int(r[0]), int(r[3] or 0), max(0, int(r[4] or 0))) for r in rows):
    parts.append(b36(i - prev) + ',' + b36(c) + (',' + b36(y) if y else '')); prev = i
(root / 'cloud/ask/books.mjs').write_text(
    "// book id (as the gap from the one before), shelf, year of the author's death; base 36. Made by tools/years.py.\nconst RAW = '" + ';'.join(parts) + "';\n"
    "export const BOOKS = new Map();\nlet at = 0;\nfor (const x of RAW.split(';')) { const [g, c, y] = x.split(','); at += parseInt(g, 36); BOOKS.set(at, { cat: parseInt(c, 36), died: y ? parseInt(y, 36) : 0 }); }\n", encoding='utf-8', newline='\n')
print('filled', filled, 'still unknown', sum(int(r[4] or 0) <= 0 for r in rows), 'of', len(rows))
