"""Independent frames for the lunar and original initiative-inspired clocks.
Both keep the original blown-glass profile, camera and volume samples."""
import numpy as np
import math


def fit(case, back, front, M, lathe, mesh, soften, enamel, metal, fast):
    tau = 2 * math.pi
    moon = case == 4
    trim = M['inlay']
    base = M['metal']
    deep = M['band']
    pearl = enamel("stone", (.24, .95, .95), (.012, .23, .38)) if moon else enamel("fir", (.008, .16, .14), (.004, .042, .045))
    edge = metal("blue steel", (.26, .39, .57), .21) if moon else metal("brushed brass", (.81, .51, .197), .29)
    seg = 84 if fast else 160
    sweep = 12 if fast else 24

    def body(name, section, mat, side, flutes=0):
        def bend(v):
            t = np.arctan2(v[..., 1], v[..., 0])
            v[..., :2] *= 1 + .036 * np.cos(flutes * t)[..., None]
            return v
        pts = soften(section, 3 if fast else 6)
        pts[:, 1] *= side
        (front if side > 0 else back).append(lathe(name, pts, mat, seg=seg if not flutes else seg * 2,
                                                  bend=bend if flutes else None))

    def rail(group, center, r, mat, label):
        p = np.array(center)
        n = len(p)
        d = np.gradient(p, axis=0)
        d /= np.linalg.norm(d, axis=1)[:, None]
        a = np.cross(d, [0, 1., 0])
        a /= np.linalg.norm(a, axis=1)[:, None]
        b = np.cross(a, d)
        ang = np.arange(sweep) * tau / sweep
        u = np.cos(ang)[None, :, None] * a[:, None] + np.sin(ang)[None, :, None] * b[:, None]
        v = p[:, None] + u * np.broadcast_to(r, (n,))[:, None, None]
        i = np.arange(n - 1)[:, None] * sweep
        j = np.arange(sweep)[None]
        k = (j + 1) % sweep
        f = np.stack([i + j, i + k, i + k + sweep, i + j + sweep], -1)
        group.append(mesh(label, v.reshape(-1, 3), f.reshape(-1, 4), mat, fix=False))

    def bead(x, y, z, rx, ry, rz, mat, group=front):
        a = np.linspace(-tau/4, tau/4, 14 if fast else 26)
        pts = np.c_[rx * np.cos(a), rz * np.sin(a)]
        obj = lathe("gem", pts, mat, seg=24 if fast else 48)
        obj.scale.y = ry/rx
        obj.location = (x, y, z)
        group.append(obj)

    for side in (-1, 1):
        body('cup', [(0, .991), (.35, .99, .01), (.407, .952, .01), (.468, .923, .026),
             (.491, .941, .01), (.497, .977, .01), (.446, 1.025, .01), (.42, 1.047), (0, 1.047)], base, side)
        if moon:
            body('keel', [(0, 1.024), (.424, 1.012), (.615, 1.033, .028), (.67, 1.073, .029),
                 (.656, 1.101, .023), (.49, 1.149, .02), (.385, 1.19, .01), (0, 1.19)], edge, side)
            body('sky', [(0, 1.111), (.536, 1.126), (.576, 1.161, .02), (.55, 1.208, .02),
                 (.4, 1.28, .04), (0, 1.295)], deep, side)
            body('plinth', [(0, 1.245), (.45, 1.25, .01), (.516, 1.29, .024), (.507, 1.315, .013),
                 (.465, 1.33, .02), (0, 1.33)], base, side)
            for r, z in [(.655, 1.059), (.574, 1.157), (.52, 1.226), (.356, 1.331)]:
                body('fillet', [(r-.029,z-.013),(r+.008,z-.009,.005),(r+.009,z+.01,.01),(r-.023,z+.012)], trim, side)
            bead(0,0,side*1.32,.166,.166,.06,pearl,front if side > 0 else back)
        else:
            body('seat', [(0,1.01),(.61,1.01),(.69,1.049,.03),(.695,1.093,.018),(.64,1.107,.01),(0,1.107)], edge, side)
            body('enamel', [(0,1.078),(.65,1.078),(.682,1.12,.029),(.66,1.213,.021),
                 (.605,1.235,.018),(0,1.24)], deep, side)
            body('clasp',[(0,1.196),(.641,1.196),(.738,1.24,.037),(.707,1.272,.024),
                 (.53,1.277,.018),(.428,1.264,.025),(0,1.263)],base,side)
            body('rim',[(.555,1.268),(.609,1.269),(.627,1.28,.01),(.583,1.285,.012),(.56,1.269)],trim,side)
            body('face',[(0,1.262),(.423,1.262),(.415,1.276,.011),(0,1.282)],deep,side)
            for r,z in [(.683,1.113),(.663,1.202)]:
                body('edge',[(r-.04,z-.008),(r+.004,z-.008,.005),(r+.004,z+.007,.005),(r-.03,z+.007)],trim,side)

    t = np.linspace(-1, 1, 90 if fast else 170)
    for sign in (-1,1):
        if moon:
            # Suspended elliptic gimbals meet at the two equatorial jewels.
            for j in range(3):
                rad = (.854, .772, .711)[j]
                end = (.45, .39, .295)[j]
                x = sign * (end + (rad - end) * (1 - t*t)**.76)
                y = .086 * np.sin(math.pi*t) * (-1 if j==2 else 1)
                z = 1.155*t
                rail(front,np.c_[x,y,z], (.021,.047,.013)[j], (trim,base,trim)[j], 'orbit')
            bead(.778*sign,0,0,.116,.091,.162,trim)
            bead(.778*sign,-.052,0,.098,.076,.135,edge)
            bead(.778*sign,-.095,0,.079,.064,.102,pearl)
            for h in [-.7,-.46,-.23,.23,.46,.7]:
                bead(sign*(.45+.404*(1-h*h)**.76),.086*math.sin(math.pi*h),1.155*h,.037,.036,.037,trim)
        else:
            # A pair of fine bowed uprights echo the two brush strokes of the emblem.
            x = sign*(.666 - .226*np.exp(-((t/.325)**2)) - .061*t**8)
            y = .026*np.cos(t*math.pi)
            z = 1.061*t
            rail(front,np.c_[x,y,z],.029+.016*t**6,base,'bow')
            rail(front,np.c_[x,y-.022,z],.012,deep,'inlay')
            for h in (-.976,.976):
                bead(.616*sign,-.016,h,.057,.055,.081,edge)
    front.append(lathe('collar',soften([(.04,-.061),(.075,-.06,.009),(.082,-.04,.01),
        (.064,-.018,.007),(.064,.018,.007),(.082,.04,.01),(.075,.06,.009),(.04,.061)]),trim,seg=90))
    if moon: bead(0,-.064,0,.038,.026,.037,pearl)
