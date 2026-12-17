"""The launcher icon from the same photographs.  python tools/glass/icon.py <pictures> <flow>"""
import sys
import numpy as np
from PIL import Image, ImageFilter
import preview as V

SIDE = 432; OUT = 'android/app/src/main/res/drawable-nodpi/'
y, x = np.mgrid[0:SIDE * 2, 0:SIDE * 2] / (SIDE * 2.); d = np.hypot(x - .5, y - .46); a = np.arctan2(y - .46, x - .5)
# turquoise enamel: light that turns about the middle, and the engraving so fine that it is felt more than seen
sweep = .5 + .5 * np.cos(2 * (a - .62)); base = np.array([11, 92, 101]) * (1.24 - .95 * d)[..., None] + np.array([64, 150, 154]) * (sweep ** 3 * np.clip(.62 - d, 0, 1) * .62)[..., None]
r = np.log(np.maximum(d, .02)); web = sum(np.exp(-((np.abs(((s * a / np.pi * 15 + r * 8.2) % 1) - .5) - .5) / .035) ** 2) for s in (1, -1)); base += (web * np.clip((d - .20) / .2, 0, 1) * 9)[..., None] * np.array([1, .95, .75])
Image.fromarray(np.clip(base, 0, 255).astype(np.uint8)).resize((SIDE, SIDE), Image.LANCZOS).save(OUT + 'icon_back.webp', quality=90, method=6)
g = V.glass(24, tick=9); b = g.getbbox(); g = g.crop(b); h = 240; w = round(g.width * h / g.height); g = g.resize((w, h), Image.LANCZOS).filter(ImageFilter.UnsharpMask(.7, 60, 1))
o = Image.new('RGBA', (SIDE, SIDE)); sh = Image.new('RGBA', (SIDE, SIDE)); k = Image.new('L', (w + 10, 30)); from PIL import ImageDraw
ImageDraw.Draw(k).ellipse((4, 4, w + 6, 26), fill=170); dark = Image.new('RGBA', k.size, (0, 18, 22, 255)); dark.putalpha(k); sh.alpha_composite(dark, ((SIDE - w) // 2 - 5, (SIDE + h) // 2 - 20)); o.alpha_composite(sh.filter(ImageFilter.GaussianBlur(6))); o.alpha_composite(g, ((SIDE - w) // 2, (SIDE - h) // 2))
o.save(OUT + 'icon_fore.webp', quality=92, method=6); c = Image.open(OUT + 'icon_back.webp').convert('RGBA'); c.alpha_composite(o); c.convert('RGB').save('.render/icon.view.png') if len(sys.argv) > 3 else None
