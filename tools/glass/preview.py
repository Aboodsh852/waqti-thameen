"""Puts the pictures together exactly as the app does (Glass.kt), to look at them without a phone.
python preview.py <pictures> <flow> <out.png> level [level ...]"""
import functools, os, sys
import numpy as np
from PIL import Image
import shape as S

H, W = 1240, 769
P, F = (sys.argv + ['.render', '.render'])[1:3]
op = functools.lru_cache(90)(lambda d, n: Image.open(os.path.join(d, n + '.webp')).convert('RGBA')); state = functools.lru_cache(99)(S.state)
Y = lambda z: .5 - np.cos(S.ELEV) * (z - S.AIM) * S.DIST / ((S.DIST - np.sin(S.ELEV) * (z - S.AIM)) * S.VIEW)
U = lambda z: S.DIST / ((S.DIST - np.sin(S.ELEV) * (z - S.AIM)) * S.VIEW)


def put(base, im, box):
    x0, y0, x1, y1 = [int(round(v)) for v in box]
    if x1 > x0 and y1 > y0: base.alpha_composite(im.resize((x1 - x0, y1 - y0), Image.LANCZOS), (x0, y0))


def glass(k, kind=0, tick=0, flowing=True):
    f = float(S.MOMENTS[k]); st = state(f); o = Image.new('RGBA', (W, H)); o.alpha_composite(op(P, f'm{kind}_back')); o.alpha_composite(op(P, f'b{k:02d}'), (170, 156))
    if flowing and f < .9985:
        z0, pk = -.055, st['peak']; u = U(-.5) * H; c = W / 2; i = tick % 40
        s = op(F, 'fall').crop((i * 44, 0, i * 44 + 44, int((z0 - pk) * 430))); w = 44 / 430 * u; put(o, s, (c - w / 2, Y(z0) * H, c + w / 2, Y(pk) * H + u * .006))
        l = op(F, 'land').crop((i % 8 * 300, i // 8 * 170, i % 8 * 300 + 300, i // 8 * 170 + 170)); w, h = 300 / 430 * u, 170 / 430 * u; put(o, l, (c - w / 2, Y(pk) * H - h * 56 / 170, c + w / 2, Y(pk) * H + h * 114 / 170))
        r = max(0, min(st['ru'], (S.LEVEL - st['h0']) / S.TAN))
        if r > .05: m = r * U(st['h0']) * H / 150; yc = Y(st['h0']) * H; sl = op(F, 'slide').crop((i % 5 * 308, i // 5 * 58, i % 5 * 308 + 308, i // 5 * 58 + 58)); put(o, sl, (c - 154 * m, yc - 117.7 * m, c + 154 * m, yc - 59.7 * m))
    o.alpha_composite(op(P, f'm{kind}_front')); return o


def backdrop(w, h):
    y, x = np.mgrid[0:h, 0:w]; d = np.hypot((x - w / 2) / w, (y - h * .45) / h)
    return Image.fromarray(np.clip(np.array([16, 104, 113]) * (1.12 - .70 * d[..., None]), 0, 255).astype(np.uint8)).convert('RGBA')


if __name__ == '__main__':
    ks = [int(v) for v in sys.argv[4:]]; o = backdrop(W * len(ks), H)
    for n, k in enumerate(ks): o.alpha_composite(glass(k, tick=n * 7), (W * n, 0))
    o.convert('RGB').save(sys.argv[3])
