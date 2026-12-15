"""Low-bandwidth, sequential checks against the two publisher URL templates."""
import pathlib
import ssl
import urllib.request
import time

try:
    import certifi
    context = ssl.create_default_context(cafile=certifi.where())
except ImportError:
    context = ssl.create_default_context()

file = pathlib.Path(__file__).resolve().parents[1] / "android/app/src/main/assets/catalog.tsv"
sample = set("nyu_aco001634 princeton_aco004469 h82686040 auc_aco000590 h74269403 aub_aco000388 columbia_aco000001 h17181958 h79413682 h47090584 cornell_aco000701 uaena_aco000087".split())
with file.open(encoding="utf8") as rows:
    assert sample.issubset({row.split('\t',1)[0] for row in rows})
fail = 0
for key in sorted(sample):
    if key.startswith("h"):
        source = f"https://downloads.hindawi.org/books/{key[1:]}.pdf"
    else:
        source = f"https://mc.dlib.nyu.edu/files/books/{key}/{key}_lo.pdf"
    try:
        request = urllib.request.Request(source, headers={"Range":"bytes=0-30","User-Agent":"WaqtiThameen/0.2 (+https://github.com/Aboodsh852)"})
        with urllib.request.urlopen(request, timeout=15, context=context) as r:
            if r.read(5)!=b'%PDF-':
                raise ValueError("Unexpected file header")
            print(key, r.status, "PDF")
    except (OSError, ValueError) as exc:
        print(key,str(exc)[:100])
        fail+=1
    time.sleep(.4)
raise SystemExit(1 if fail else 0)
