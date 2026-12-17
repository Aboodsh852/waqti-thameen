"""Develops what the camera measured: film-like tone, and a transparency that keeps every highlight.
python finish.py <folder> [exposure] [view]      name.npy -> name.webp (the master; pack.py makes the app's lighter copies)"""
import glob, sys, os
import numpy as np
from PIL import Image, ImageFilter

M1 = np.array([[.59719, .35458, .04823], [.07600, .90834, .01566], [.02840, .13383, .83777]])
M2 = np.array([[1.60475, -.53108, -.07367], [-.10208, 1.10813, -.00605], [-.00327, -.07276, 1.07602]])
enc = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.clip(x, 1e-9, None) ** (1 / 2.4) - .055)
dec = lambda x: np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4)


def film(x):
    """scene light -> print (0..1, still linear): deep shadows, highlights that burn out to white and not to yellow"""
    v = np.clip(x, 0, None) @ M1.T
    return np.clip(((v * (v + .0245786) - .000090537) / (v * (.983729 * v + .4329510) + .238081)) @ M2.T, 0, 1)


# the turquoise the app puts behind it, as scene light and as it prints
_b = np.array([.066, .205, .238])
BG = enc(film(_b[None]))[0]


def calm(a, guide, r=3, eps=2e-4):
    """the cover of clear glass is measured grain by grain; this evens it out and keeps every edge (guided filter)"""
    def box(x):
        x = np.pad(x, r + 1, mode='edge').cumsum(0).cumsum(1); k = 2 * r + 1
        return ((x[k:, k:] - x[:-k, k:] - x[k:, :-k] + x[:-k, :-k]) / k ** 2)[:a.shape[0], :a.shape[1]]
    mg, ma = box(guide), box(a); s = (box(guide * a) - mg * ma) / (box(guide * guide) - mg * mg + eps); t = ma - s * mg
    return np.clip(box(s) * guide + box(t), 0, 1)


def develop(px, exposure=1.):
    """premultiplied light with its cover -> straight 8-bit RGBA that looks, over the turquoise, exactly as photographed"""
    c, a = px[..., :3].astype(np.float64) * exposure, np.clip(px[..., 3:4].astype(np.float64), 0, 1)
    g = calm(a[..., 0], enc(np.clip(c.mean(-1), 0, 1)))[..., None]; a = np.where((a > .985) | (a < .002), a, g)
    seen = enc(film(c + (1 - a) * _b))
    need = np.where(seen > BG, (seen - BG) / (1 - BG), (BG - seen) / BG).max(-1, keepdims=True)
    alpha = np.clip(np.maximum(need, a), 0, 1); alpha[alpha < .004] = 0
    col = np.clip((seen - (1 - alpha) * BG) / np.maximum(alpha, 1e-4), 0, 1)
    return np.round(np.concatenate([col, alpha], -1) * 255).astype(np.uint8)


def light(im):
    """clear glass needs no detail in its cover: even it, and the file is half the size"""
    p = np.asarray(im).astype(np.float32).copy(); a = p[..., 3]; b = np.asarray(Image.fromarray(a.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.1))).astype(np.float32)
    k = np.clip(1 - np.abs(a - b) / 7, 0, 1) * ((a < 200) & (a > 0)); a = a * (1 - k) + b * k; p[..., 3] = np.where(a < 3, 0, np.where(a > 251, 255, a))
    return Image.fromarray(p.round().astype(np.uint8), 'RGBA')


def backdrop(w, h):
    y, x = np.mgrid[0:h, 0:w]; d = np.hypot((x - w / 2) / w, (y - h * .45) / h)
    return Image.fromarray(np.clip(np.array([24, 122, 130]) * (1 - .62 * d[..., None]), 0, 255).astype(np.uint8)).convert('RGBA')


if __name__ == '__main__':
    ex = float(sys.argv[2]) if len(sys.argv) > 2 else 1.
    for f in sorted(glob.glob(os.path.join(sys.argv[1], '*.npy'))):
        im = light(Image.fromarray(develop(np.load(f), ex), 'RGBA')); im.save(f[:-4] + '.webp', quality=95, method=6)
        if len(sys.argv) > 3: bg = backdrop(*im.size); bg.alpha_composite(im); bg.convert('RGB').save(f[:-4] + '.view.png')
        print(f, im.size, os.path.getsize(f[:-4] + '.webp') // 1024, 'KB')
