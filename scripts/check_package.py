"""Inspect the built APK and its shared assets without starting Gradle or an emulator."""
import hashlib
import json
import pathlib
import sys
import ssl
import urllib.error
import urllib.request
import zipfile
from xml.etree import ElementTree as ET

root = pathlib.Path(__file__).resolve().parents[1]
src = root / "android/app/src/main"
apk = pathlib.Path(sys.argv[1])
def digest(stream):
    h = hashlib.sha256()
    for part in iter(lambda: stream.read(65536), b""):
        h.update(part)
    return h.hexdigest()

with apk.open("rb") as stream:
    print("SHA-256", digest(stream))

with zipfile.ZipFile(apk) as package:
    names = set(package.namelist())
    assert {"classes.dex", "AndroidManifest.xml", "resources.arsc", "assets/books.json"} <= names
    assert not any(x.endswith((".jks", ".pem", ".keystore", ".env", ".p12")) for x in names)
    books = json.loads(package.read("assets/books.json"))
    assert books == json.loads((src / "assets/books.json").read_text(encoding="utf-8"))
    assert len({b["id"] for b in books}) == len(books)
    assert all(b["title"] and b["author"] for b in books)
    assert all(all(p.strip() for p in b.get("pages", [])) for b in books)
    offline = [b for b in books if b.get("pages")]
    assert len(offline) >= 3
    print(len(books), "records,", len(offline), "offline texts,", sum(len(b["pages"]) for b in offline), "pages")
    project = (root / "ios/Waqti.xcodeproj/project.pbxproj").read_text(encoding="utf8")
    for name in ["brand.jpg", "hero.png", "jackets.png"]:
        entry = next(x for x in names if x.endswith("/" + name))
        with package.open(entry) as included, (src / "res/drawable-nodpi" / name).open("rb") as source:
            same = digest(included) == digest(source)
        assert name in project
        if name == "brand.jpg":
            assert same, "logo does not match channel asset"
        print(name, "identical" if same else "repacked by Android")
    assert ET.parse(src/"AndroidManifest.xml").find("application").get("{http://schemas.android.com/apk/res/android}icon") == "@drawable/brand"
    print("No signing key files in package. Shared catalog and original launcher icon present.")
if "--online" in sys.argv:
    try:
        import certifi
        tls = ssl.create_default_context(cafile=certifi.where())
    except ImportError:
        tls = ssl.create_default_context()
    endpoint = "https://waqti-thameen-api.abdallahshaqoor8.workers.dev/v1/"
    for path in ("android/app/src/main/java/app/waqti/thameen/Library.kt", "ios/Store.swift"):
        assert endpoint in (root / path).read_text(encoding="utf8")
    def get(route):
        req = urllib.request.Request(endpoint+route, headers={"User-Agent": "WaqtiThameen/0.1 (+https://github.com/Aboodsh852)"})
        return urllib.request.urlopen(req,timeout=12,context=tls)
    with get("selection") as res:
        selection = json.load(res)
        assert selection["parts"] > 0 and selection["id"].startswith("club-")
        print("Active selection:", selection["id"], selection["period"], selection["parts"])
    try:
        get("shelf")
    except urllib.error.HTTPError as exc:
        assert exc.code == 401
        print("Private shelf requires login.")
    else:
        raise AssertionError("Unauthenticated access unexpectedly succeeded")
