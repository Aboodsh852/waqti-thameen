"""The sand that moves: the falling thread, the grains that hop and roll where it lands, and the skin that slides
into the funnel above. Every grain obeys gravity; forty pictures make one seamless turn of 1.33 s.
python flow.py <folder>  ->  fall.webp, land.webp, slide.webp"""
import os, sys
import numpy as np
from PIL import Image
import shape as S

N, FPS, PX = 40, 30, 430            # pictures, pictures a second, pixels to one unit of the model
T = N / FPS
G = 6.2
rng = np.random.default_rng(21)
PAL = np.array([(.30, .15, .035), (.56, .32, .085), (.78, .50, .16), (.92, .64, .25), (1., .78, .40), (1, .92, .68)])


def tint(n, dark=.08): return PAL[rng.choice(6, n, p=[dark, .20, .30, .26, .12, .12 - dark + .0])] if abs(dark - .08) > 1 else PAL[rng.choice(6, n, p=[.08, .20, .30, .24, .12, .06])]


def paint(W, H, x, y, a, c, sigma=.62):
    """lays soft dots (place, cover, colour) on an empty sheet"""
    A, C = np.zeros(W * H), np.zeros((W * H, 3)); ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    for dx in (-2, -1, 0, 1, 2):
        for dy in (-2, -1, 0, 1, 2):
            px, py = ix + dx, iy + dy; ok = (px >= 0) & (px < W) & (py >= 0) & (py < H)
            w = (a * np.exp(-((px + .5 - x) ** 2 + (py + .5 - y) ** 2) / (2 * sigma ** 2)))[ok]; k = (py * W + px)[ok]
            A += np.bincount(k, w, W * H)
            for q in range(3): C[:, q] += np.bincount(k, w * c[ok, q], W * H)
    al = 1 - np.exp(-A); col = C / np.maximum(A, 1e-6)[:, None]
    enc = lambda v: np.clip(np.where(v <= .0031308, v * 12.92, 1.055 * np.clip(v, 1e-9, None) ** (1 / 2.4) - .055), 0, 1)
    return np.round(np.concatenate([enc(col), al[:, None]], 1) * 255).astype(np.uint8).reshape(H, W, 4)


def sheet(frames, cols, path, q=82):
    h, w = frames[0].shape[:2]; rows = -(-len(frames) // cols); o = np.zeros((rows * h, cols * w, 4), np.uint8)
    for i, f in enumerate(frames): o[(i // cols) * h:(i // cols + 1) * h, (i % cols) * w:(i % cols + 1) * w] = f
    Image.fromarray(o, 'RGBA').save(path, quality=q, method=6); print(os.path.basename(path), o.shape[1], 'x', o.shape[0], 'one', w, 'x', h, os.path.getsize(path) // 1024, 'KB')


def fall():
    W, H = 44, 410; z0, v0 = .055, .42; rate = 5200; n = int(rate * T); born = rng.random(n) * T
    r0 = .0098 * np.sqrt(rng.random(n)); th = rng.random(n) * 2 * np.pi; stray = rng.random(n) < .05
    vx = r0 * np.cos(th) * -.10 + rng.normal(0, np.where(stray, .034, .0058), n); x0 = r0 * np.cos(th); depth = r0 * np.sin(th)
    vz = v0 * rng.normal(1, .06, n); col = tint(n); size = rng.uniform(.8, 1.25, n); out = []
    for k in range(N):
        t = (k / FPS - born) % T; end = (-v0 + np.sqrt(v0 * v0 + 2 * G * .94)) / G; live = t < end
        K = 15; e = np.linspace(0, .52 / FPS, K); tt = t[live, None] + e; z = vz[live, None] * tt + .5 * G * tt ** 2; x = x0[live, None] + vx[live, None] * tt
        L = (vz[live] + G * t[live]) * .52 / FPS; cover = .0040 / (.0040 + L * .62) * 2.5 * size[live]
        sh = 1.06 - .34 * np.clip(x0[live] / .0098, -1, 1) - .10 * np.clip(depth[live] / .0098, -1, 1)
        c = col[live] * sh[:, None]
        out.append(paint(W, H, (W / 2 + x * PX).ravel(), (z * PX).ravel(), np.repeat(cover / K * 3.2, K), np.repeat(c, K, 0), .60))
    return out


def land():
    W, H, top = 300, 170, 56; e = np.radians(13.5); n = 620; born = rng.random(n) * T; az = rng.uniform(np.pi, 2 * np.pi, n) + rng.normal(0, .25, n)
    u = rng.gamma(3., .085, n) + .05; up = rng.gamma(2.4, .13, n); col = tint(n); size = rng.uniform(.8, 1.5, n); life = T * rng.uniform(.62, .98, n); stick = rng.random(n) < .35; out = []
    hill = lambda s: -(np.sqrt(s * s + .03 ** 2) - .03) * S.TAN
    # the flight: until it meets the hill again
    ts = np.linspace(0, .5, 400); air = up[:, None] * ts - .5 * G * ts ** 2 - hill(u[:, None] * ts); air[:, :3] = 1; hit = ts[np.argmax(air < 0, 1)]
    for k in range(N):
        t = (k / FPS - born) % T; live = t < life; fly = t < hit
        roll = np.clip(t - hit, 0, None); tau = np.where(stick, .05, .42); s = u * np.minimum(t, hit) + (u * .9 + .10) * tau * (1 - np.exp(-roll / tau))
        z = np.where(fly, up * t - .5 * G * t ** 2, hill(s) + .0035 + .010 * np.abs(np.sin(roll * 26 + born * 9)) * np.exp(-roll * 5))
        x, y = s * np.cos(az), s * np.sin(az); live &= fly | (y < .012)
        fade = np.clip((life - t) / .30, 0, 1) * np.clip(t / .02, 0, 1)
        X, Y = W / 2 + x * PX, top - (z * np.cos(e) + y * np.sin(e)) * PX
        on = live & ~fly
        sx, sy, sa, sc = X[on] + .8, Y[on] + .9, .38 * fade[on], np.tile((.16, .09, .03), (on.sum(), 1))
        out.append(paint(W, H, np.r_[sx, X[live]], np.r_[sy, Y[live]], np.r_[sa, 1.5 * fade[live] * size[live]], np.r_[sc, np.clip(col[live] * 1.05, 0, 1)], .60))
    return out


def slide():
    U = 150; W, H = 2 * U + 8, 58; e = np.radians(9.2); n = 1900; born = rng.random(n); rho0 = np.sqrt(rng.uniform(.03, .99, n)); az = rng.uniform(.02, np.pi - .02, n); col = tint(n); size = rng.uniform(.6, 1.2, n); out = []
    far = (S.TAN * np.cos(e) + np.sin(e)) * U
    for k in range(N):
        p = (k / N + born) % 1; rho = np.sqrt(np.clip(rho0 ** 2 - .085 * p, .0004, None)); x = rho * np.cos(az); y = rho * np.sin(az); v = rho * S.TAN * np.cos(e) + y * np.sin(e)
        near = S.TAN * np.cos(e) - np.sin(e) * np.sqrt(np.clip(1 - x * x, 0, 1))      # what the sand in front still lets us see
        a = np.sin(np.pi * p) * np.clip((v - near) / .03, 0, 1) * np.clip((1 - rho) / .04, 0, 1) * size
        lit = .62 + .50 * np.clip(1 - rho, 0, 1) * 0 + .34 * rho
        out.append(paint(W, H, W / 2 + x * U, far + 3 - v * U, a * .60, col * lit[:, None], .60))
    return out


if __name__ == '__main__':
    d = sys.argv[1]; os.makedirs(d, exist_ok=True)
    sheet(fall(), 40, os.path.join(d, 'fall.webp')); sheet(land(), 8, os.path.join(d, 'land.webp'), 66); sheet(slide(), 5, os.path.join(d, 'slide.webp'), 52)
