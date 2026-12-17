"""The initiative's mark, redrawn as clean shapes from its 320-pixel logo (brand.jpg).
python tools/mark.py  ->  res/drawable/ic_mark.xml (inside the app), ic_mark_icon.xml (launcher), ic_mark_mono.xml, and mark.svg beside this file
Coordinates are those of the logo cropped to 80,60..240,260 and enlarged eight times."""
import math, os

TEAL, MIST, GOLD, AMBER, PAGE, HALO = '#17808C', '#55A9AF', '#D9BC4E', '#F0A81E', '#FFE3A0', '#F8D48A'


def spline(pts, n=14):
    """through every point; a point is (x, y, width)"""
    at = lambda i: pts[min(max(i, 0), len(pts) - 1)]; out = []
    for i in range(len(pts) - 1):
        a, b, c, d = at(i - 1), at(i), at(i + 1), at(i + 2)
        for k in range(n):
            u = k / n
            out.append(tuple(.5 * (2 * q + (r - p) * u + (2 * p - 5 * q + 4 * r - s) * u * u + (3 * q - p - 3 * r + s) * u ** 3) for p, q, r, s in zip(a, b, c, d)))
    return out + [pts[-1]]


def pen(pts):
    """a stroke of a reed pen: its width changes as it goes"""
    c = spline(pts); L, R = [], []
    for i, (x, y, w) in enumerate(c):
        p, q = c[max(i - 1, 0)], c[min(i + 1, len(c) - 1)]; dx, dy = q[0] - p[0], q[1] - p[1]; m = math.hypot(dx, dy) or 1
        L.append((x - dy / m * w / 2, y + dx / m * w / 2)); R.append((x + dy / m * w / 2, y - dx / m * w / 2))
    return 'M' + 'L'.join(f'{x:.1f},{y:.1f}' for x, y in L + R[::-1]) + 'Z'


def ray(hx, hy, tx, ty, r=9.5):
    a = math.atan2(ty - hy, tx - hx); p = lambda t: (hx + r * math.cos(t), hy + r * math.sin(t)); (x0, y0), (x1, y1) = p(a + 1.75), p(a - 1.75)
    return f'M{tx},{ty}L{x0:.1f},{y0:.1f}A{r},{r} 0 1 1 {x1:.1f},{y1:.1f}Z'


def arc(cx, cy, r, a0, a1, w=7):
    f = lambda a: (cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a)))
    return pen([(*f(a0 + (a1 - a0) * i / 10), w) for i in range(11)])


halo = [arc(601, 396, 241, 130, 211), arc(601, 396, 197, 127, 207), arc(601, 396, 241, -46, 37), arc(601, 396, 197, -40, 33)]
rays = [ray(*v) for v in [(338, 314, 274, 289), (322, 454, 258, 463), (378, 583, 322, 630), (828, 239, 882, 197), (884, 378, 952, 372), (868, 512, 935, 537)]]
sand = ['M415,182C438,158 470,155 512,174C565,198 628,203 672,162C690,145 700,134 711,121C718,165 714,206 690,242C660,287 606,312 601,362C605,420 614,490 621,560C634,640 700,690 772,702C690,703 592,720 510,742C572,690 609,632 609,560C607,490 596,425 588,364C577,318 520,290 480,262C444,238 416,212 415,182Z']
glass = [
    pen([(401, 94, 3), (387, 130, 11), (383, 175, 17), (396, 232, 18), (440, 287, 16), (515, 330, 12), (563, 365, 13), (577, 403, 14), (562, 452, 11), (512, 520, 10), (463, 586, 13), (444, 645, 14), (455, 700, 10), (495, 752, 3)]),
    pen([(716, 50, 3), (744, 95, 10), (757, 150, 17), (746, 220, 19), (702, 283, 17), (648, 335, 13), (626, 378, 12), (640, 428, 8), (694, 476, 9), (762, 520, 12), (806, 572, 15), (821, 628, 14), (804, 702, 3)]),
    'M401,95C455,64 620,44 713,46C700,64 500,92 401,95Z', 'M495,760C525,738 700,714 803,711C770,732 600,762 495,760Z']
pages = ['M222,806C300,838 400,813 470,821C562,834 612,892 626,946C540,892 350,866 130,873Z', 'M1041,806C963,838 863,813 793,821C701,834 651,892 637,946C723,892 913,866 1133,873Z']
cover = ['M80,911L113,889C300,891 490,925 628,966C480,933 290,909 80,911Z', 'M1183,911L1150,889C963,891 773,925 635,966C783,933 973,909 1183,911Z']
spine = ['M230,926C400,933 545,960 631,987C717,960 862,933 1033,926C880,944 725,980 631,1012C537,980 382,944 230,926Z']
LAYERS = [(halo, HALO), (rays, AMBER), (sand, GOLD), (glass, TEAL), (pages, PAGE), (cover, MIST), (spine, TEAL)]
BOX = (60, 30, 1203, 1028)


SAND = '<aapt:attr name="android:fillColor"><gradient android:type="linear" android:startX="600" android:startY="120" android:endX="620" android:endY="742"><item android:offset="0" android:color="#C9A63C"/><item android:offset=".3" android:color="#E2C75E"/><item android:offset=".7" android:color="#E6CE68"/><item android:offset="1" android:color="#CFAB3E"/></gradient></aapt:attr>'


def vector(size, view, shift, scale, flat=None, tone=None):
    paint = lambda c, d: f'<path android:pathData="{d}">{SAND}</path>' if c == GOLD and not flat else f'<path android:fillColor="{flat or (tone or {}).get(c, c)}" android:pathData="{d}"/>'
    body = ''.join(paint(c, d) for l, c in LAYERS for d in l)
    return f'<vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt" android:width="{size[0]}dp" android:height="{size[1]}dp" android:viewportWidth="{view[0]}" android:viewportHeight="{view[1]}">\n    <group android:scaleX="{scale}" android:scaleY="{scale}" android:translateX="{shift[0]:.2f}" android:translateY="{shift[1]:.2f}">{body}</group>\n</vector>\n'


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__)); res = os.path.join(here, '..', 'android/app/src/main/res/drawable')
    w, h = BOX[2] - BOX[0], BOX[3] - BOX[1]
    out = lambda n, t: open(os.path.join(res, n), 'w', encoding='utf-8', newline='\n').write(t)
    out('ic_mark.xml', vector((120, round(120 * h / w)), (w, h), (-BOX[0], -BOX[1]), 1))
    # the launcher shows the middle 72 of 108 units, round or square: the mark must live inside a circle of 66
    k = 60 / w; place = (54 - (BOX[0] + w / 2) * k, 53.2 - (BOX[1] + h / 2) * k)
    out('ic_mark_icon.xml', vector((108, 108), (108, 108), place, round(k, 6))); out('ic_mark_mono.xml', vector((108, 108), (108, 108), place, round(k, 6), '#000000'))
    # on turquoise the reed pen writes in white
    out('ic_mark_light.xml', vector((108, 108), (108, 108), place, round(k, 6), tone={TEAL: '#FFFFFF', MIST: '#BFE3E5', HALO: '#E9C970', PAGE: '#F7E2A6', AMBER: '#F3C552'}))
    open(os.path.join(here, 'mark.svg'), 'w', encoding='utf-8').write('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1280 1060">' + ''.join(f'<path fill="{c}" d="{d}"/>' for l, c in LAYERS for d in l) + '</svg>')
