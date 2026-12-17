"""A short film of the glass as the app shows it: at rest, turned, pouring, then time passing quickly.
python tools/glass/film.py <pictures> <flow> <out.mp4>      needs ffmpeg"""
import subprocess, sys
import numpy as np
from PIL import Image
import preview as V
import shape as S

W, H, TALL = 900, 1080, 850; FPS = 30
y, x = np.mgrid[0:H, 0:W].astype(np.float32); d = np.hypot((x - W / 2) / W, (y - H * .46) / H); a = np.arctan2(y - H * .46, x - W / 2)
sweep = .5 + .5 * np.cos(2 * (a - .55)); BACK = Image.fromarray(np.clip(np.array([11, 92, 101]) * (1.18 - .80 * d)[..., None] + np.array([52, 128, 134]) * (sweep ** 3 * np.clip(.75 - d, 0, 1) * .55)[..., None], 0, 255).astype(np.uint8)).convert('RGBA')
ease = lambda t: float(np.clip(t, 0, 1)) ** 2 * (3 - 2 * float(np.clip(t, 0, 1)))
w = round(TALL * .62); cache = {}


def still(k, tick, flow=True, tail=1.):
    g = V.glass(k, tick=tick, flowing=flow); return g.resize((w, TALL), Image.LANCZOS)


def put(im, size): f = BACK.copy(); f.alpha_composite(im, ((W - im.width) // 2, (H - im.height) // 2)); return f.convert('RGB')


def turn(deg):
    k = min(max(round(deg / 6), 1), 29); s = round(TALL * 3.36 / 3.12)
    if k not in cache: cache[k] = V.op(V.P, f't0_{k:02d}').resize((s, s), Image.LANCZOS)
    im = cache[k].rotate(-(deg - 6 * k), Image.BICUBIC); c = Image.new('RGBA', (max(W, s), max(H, s))); c.alpha_composite(im, ((c.width - s) // 2, (c.height - s) // 2)); return c.crop(((c.width - W) // 2, (c.height - H) // 2, (c.width + W) // 2, (c.height + H) // 2))


p = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-', '-c:v', 'libx264', '-crf', '18', '-preset', 'fast', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', sys.argv[3]], stdin=subprocess.PIPE)
n = 0
def show(im): global n; p.stdin.write(im.tobytes()); n += 1
rest = put(still(48, 0, False), 0)
for _ in range(24): show(rest)
for i in range(1, 42):
    g = 180 * ease(i / 42); show(put(still(48, 0, False), 0) if g < 2 else put(still(0, 0, False), 0) if g > 178 else put(turn(g), 0))
for i in range(45): show(put(still(min(i // 12, 3), i), 0))
for i in range(150): show(put(still(round(3 + 40 * ease(i / 150)), 45 + i), 0))
p.stdin.close(); p.wait(); print(n, 'frames')
