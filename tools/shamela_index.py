"""Build the bundled Shamela index (titles, authors, sections only; no book text).
Usage: python tools/shamela_index.py <folder holding category pages 1..40> <output.tsv>"""
import html, io, re, sys, pathlib
src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
AR = str.maketrans('٠١٢٣٤٥٦٧٨٩', '0123456789')
item = re.compile(r'<li class="book_item">(.*?)</li>', re.S)
seen, rows = set(), []
for c in range(1, 41):
    page = io.open(src / str(c), encoding='utf8').read()
    said = int(re.search(r'عدد الكتب: (\d+)', page).group(1))
    got = 0
    for m in item.finditer(page):
        b = m.group(1)
        code, title = re.search(r'/book/(\d+)" class="book_title">(.*?)</a>', b, re.S).groups()
        a = re.search(r'/author/(\d+)" class="book-author">(.*?)</a>', b, re.S)
        des = re.search(r'<p class="des">(.*?)</p>', b, re.S)
        des = html.unescape(re.sub(r'<br ?/?>', '\n', des.group(1))).translate(AR) if des else ''
        line = next((x for x in des.split('\n') if x.startswith('المؤلف')), '')
        death = re.search(r'(?:ت|المتوفى|المتوفي|توفي)[^\d]{0,12}(\d{1,4}) ?ه', line) or re.search(r'\d{1,4}\s*[-–]\s*(\d{2,4})\s*ه', line)
        death = int(death.group(1)) if death else 0
        if death > 1450: death = 0
        pages = re.search(r'عدد الصفحات: ?(\d+)', des)
        parts = re.search(r'عدد (?:الأجزاء|المجلدات): ?(\d+)', des)
        clean = lambda s: re.sub(r'\s+', ' ', html.unescape(re.sub('<.*?>', '', s))).strip()
        got += 1
        if code in seen: continue
        seen.add(code)
        rows.append([code, clean(title), clean(a.group(2)) if a else '', str(c), str(death),
                     pages.group(1) if pages else '0', parts.group(1) if parts else '1'])
    assert got == said, (c, got, said)
out.write_text('\n'.join('\t'.join(r) for r in rows) + '\n', encoding='utf8', newline='\n')
print(len(rows), 'books;', sum(r[4] != '0' for r in rows), 'with death year;', sum(r[5] != '0' for r in rows), 'with pages;', sum(int(r[6]) > 1 for r in rows), 'multi-volume; max parts', max(int(r[6]) for r in rows))
