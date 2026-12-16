"""The masters (scripts/render.sh -> .render/) -> what the app carries: android/app/src/main/assets/glass/
python tools/glass/pack.py"""
import glob, os
from PIL import Image
import flow

SRC, DST = '.render', 'android/app/src/main/assets/glass'
os.makedirs(DST, exist_ok=True); n = size = 0
for f in sorted(glob.glob(SRC + '/*.webp')):
    name = os.path.basename(f); im = Image.open(f).convert('RGBA'); q = 80 if name[0] in 'bt' else 88
    im.save(os.path.join(DST, name), quality=q, method=6, alpha_quality=70 if name[0] in 'bt' else 85); n += 1; size += os.path.getsize(os.path.join(DST, name))
flow.sheet(flow.fall(), 40, DST + '/fall.webp'); flow.sheet(flow.land(), 8, DST + '/land.webp', 66); flow.sheet(flow.slide(), 5, DST + '/slide.webp', 52)
print(n, 'pictures', round(size / 1e6, 2), 'MB')
