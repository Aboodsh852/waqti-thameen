"""The hourglass as numbers: its glass, where its sand lies at every moment, and the eye that looks at it.
Used by the renderer (hourglass.py), by the moving sand (flow.py) and for the table the app reads."""
import numpy as np

# outer outline of one bulb: height from the neck, radius
OUT = [(0, .034), (.05, .040), (.11, .072), (.19, .150), (.29, .272), (.41, .392), (.54, .474), (.68, .507), (.82, .488), (.93, .428), (1, .352)]
WALL = .0115                              # the glass is this thick
TAN = float(np.tan(np.radians(31.5)))     # dry sand cannot stand steeper than this
LEVEL = .735                              # where the sand stands before the first grain falls
FLOOR = -.985
LEVELS = 49                               # pictures from full to empty
WINDOW = (170, 600, 156, 1030)            # where the bulbs stand in a picture 769 x 1240

# ---- the eye
DIST, ELEV, VIEW, ASPECT, AIM = 13.0, float(np.radians(11)), 3.12, .62, -.070
CAM = np.array([0, -DIST * np.cos(ELEV), DIST * np.sin(ELEV) + AIM])
FWD = np.array([0, np.cos(ELEV), -np.sin(ELEV)])
UP = np.array([0, np.sin(ELEV), np.cos(ELEV)])


def project(p):
    """a point of the model -> its place in the picture, 0..1 from the left and from the top; and the scale there"""
    d = np.asarray(p, float) - CAM
    k = DIST / (d @ FWD) / VIEW
    return np.stack([.5 + d[..., 0] * k / ASPECT, .5 - (d @ UP) * k, k], -1)


def _curve(n=6000):
    """one unbroken bend through the points: reflections would show the least kink"""
    x, y = np.array(OUT, float).T; h = np.diff(x); n_ = len(x); A = np.zeros((n_, n_)); r = np.zeros(n_)
    A[0, :2] = 2 * h[0], h[0]; r[0] = 6 * ((y[1] - y[0]) / h[0] - 0.)          # the neck is level with its mirror
    A[-1, -1] = 1
    for i in range(1, n_ - 1): A[i, i - 1:i + 2] = h[i - 1], 2 * (h[i - 1] + h[i]), h[i]; r[i] = 6 * ((y[i + 1] - y[i]) / h[i] - (y[i] - y[i - 1]) / h[i - 1])
    m = np.linalg.solve(A, r); z = np.linspace(0, 1, n); i = np.clip(np.searchsorted(x, z, 'right') - 1, 0, n_ - 2); a, b = x[i + 1] - z, z - x[i]
    return np.stack([z, (m[i] * a ** 3 + m[i + 1] * b ** 3) / (6 * h[i]) + (y[i] / h[i] - m[i] * h[i] / 6) * a + (y[i + 1] / h[i] - m[i + 1] * h[i] / 6) * b], 1)


_C = _curve()
_T = np.gradient(_C, axis=0); _T /= np.linalg.norm(_T, axis=1)[:, None]
_I = np.stack([_C[:, 0] + _T[:, 1] * WALL, _C[:, 1] - _T[:, 0] * WALL], 1)      # moved inwards along its own normal
_I = _I[np.argsort(_I[:, 0])]


def outer(z): return np.interp(np.abs(z), _C[:, 0], _C[:, 1])
def inner(z): return np.interp(np.abs(z), _I[:, 0], _I[:, 1])


# ---- where the sand lies. What the upper bulb loses is exactly what the lower one gains.
_z = (np.arange(900) + .5) / 900
_r = (np.arange(360) + .5) / 360 * .52
_Z, _R = np.meshgrid(_z, _r, indexing='ij')
_IN = _R < inner(_Z) - .001
_W = 2 * np.pi * _R * (_z[1] - _z[0]) * (_r[1] - _r[0]) * _IN


def funnel(rho, h0, level=LEVEL):
    """the surface above: level at first, then a funnel that opens from the middle and sinks"""
    k = .011
    return -k * np.logaddexp(-level / k, -(h0 + (np.sqrt(rho ** 2 + .016 ** 2) - .016) * TAN) / k)


def heap(rho, peak):
    """the surface below: a hill whose top is worn round by the falling thread"""
    e = .030
    return peak - (np.sqrt(rho ** 2 + e * e) - e) * TAN


def _vol_up(h0): return float((_W * (_Z < funnel(_R, h0))).sum())
def _vol_low(peak): return float((_W * (-_Z < heap(_R, peak)) * (-_Z > FLOOR)).sum())


FULL = _vol_up(LEVEL + .02)


def _solve(fn, want, lo, hi):
    for _ in range(40):
        m = (lo + hi) / 2
        if fn(m) < want: lo = m
        else: hi = m
    return (lo + hi) / 2


def state(f):
    """f: the share that has fallen. Returns the bottom of the funnel, the top of the heap, and where each meets the glass."""
    h0 = _solve(_vol_up, FULL * (1 - f), -.62, LEVEL + .02) if f < 1 else -.7
    peak = _solve(_vol_low, FULL * f, FLOOR, -.05) if f > 0 else FLOOR
    z = np.linspace(0, .995, 4000)
    ok = z[z <= funnel(inner(z), h0)]; zu = float(ok[-1]) if f < 1 and len(ok) else 0.
    z = np.linspace(FLOOR, -.02, 4000)
    ok = z[z <= heap(inner(z), peak)]; zl = float(ok[-1]) if f > 0 and len(ok) else FLOOR
    return dict(h0=float(h0), peak=float(peak), zu=zu, ru=float(inner(zu)), zl=zl, rl=float(inner(zl)))


_u = np.linspace(0, 1, LEVELS)
MOMENTS = _u - np.sin(2 * np.pi * _u) / (2 * np.pi) * .86

# ---- the turning. The glass goes round; the sand does not go with it. It slides when its slope passes what dry sand
# can bear, stays that much behind the level, and lies down again when the turning ends.
_th = (np.arange(48) + .5) / 48 * np.pi                       # half the bulb is enough, the other half is its mirror
_zz = -(np.arange(150) + .5) / 150
_rr = (np.arange(64) + .5) / 64 * .52
_ZZ, _RR, _TH = np.meshgrid(_zz, _rr, _th, indexing='ij')
_IN3 = _RR < inner(_ZZ) - .001
_X3, _W3 = (_RR * np.cos(_TH))[_IN3], (_RR * _IN3)[_IN3]; _Z3, _R3 = _ZZ[_IN3], _RR[_IN3]
_FULL3 = float((_W3 * (_Z3 < heap(_R3, state(1.)['peak']))).sum())
PEAK = state(1.)['peak']
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


class Turn:
    """deg: how far the glass has gone round (0: sand below, 180: the same sand above). below(p) < 0 inside the sand, in the glass's own frame."""
    def __init__(self, deg):
        lag = 33. * smooth(0, 33, deg) * (1 - smooth(112, 176, deg))
        a = np.radians(lag - deg); self.n = np.array([np.sin(a), 0, np.cos(a)]); self.w = float(smooth(4, 46, deg)); self.c = 0.
        lo, hi = -1.6, 1.6
        for _ in range(34):
            self.c = (lo + hi) / 2
            if float((_W3 * (self._f(_X3, _R3, _Z3) < 0)).sum()) < _FULL3: lo = self.c
            else: hi = self.c
    def _f(self, x, r, z):
        # a worn hill at first, a sliding slope afterwards
        hill = (z - heap(r, PEAK)) * .853 - (self.c * (1 - self.w) * .0)
        return (1 - self.w) * hill + self.w * (x * self.n[0] + z * self.n[2] - self.c)
    def below(self, p): return self._f(p[..., 0], np.hypot(p[..., 0], p[..., 1]), p[..., 2])


if __name__ == '__main__':
    for f in (0, .02, .1, .25, .5, .75, .9, .98, 1): print(f, {k: round(v, 3) for k, v in state(f).items()})
    for n, p in dict(top=(0, 0, 1.335), topfront=(0, -.84, 1.28), topback=(0, .84, 1.3), basefront=(0, -.842, -1.285), foot=(0, -.79, -1.335), left=(-.842, 0, -1.28)).items(): print(n, np.round(project(p), 4))
