"""Models the hourglass and photographs it by tracing light (Blender, Cycles). Runs on GitHub, never on the laptop.
blender -b -P hourglass.py -- --part all --kind 0 --fill .45 --height 720 --samples 96 --out out/name
part: all | back | front | bulb   (bulb: the glass and its sand, nothing else; it is the part that changes)
--turn 60: the whole glass on its way round, the sand sliding inside it
Writes out/name.npy: light as measured (linear, premultiplied); finish.py develops it."""
import argparse, math, os, sys
import bpy, bmesh
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shape as S

ap = argparse.ArgumentParser()
for k, t, d in [('part', str, 'all'), ('kind', int, 0), ('fill', float, .45), ('height', int, 720), ('samples', int, 96), ('out', str, 'out/x'), ('grain', float, .56), ('turn', float, -1), ('level', int, -1)]: ap.add_argument('--' + k, type=t, default=d)
ap.add_argument('--compact', action='store_true', help='Reduced mesh density for mobile turn frames')
A = ap.parse_args(sys.argv[sys.argv.index('--') + 1:])
rng = np.random.default_rng(7)
if A.level >= 0: A.fill = float(S.MOMENTS[A.level])

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
PI2 = 2 * math.pi


# ================================================================ geometry
def mesh(name, v, f, mat, fix=True):
    v = np.asarray(v, np.float32); f = np.asarray(f, np.int32)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(v)); me.vertices.foreach_set('co', v.ravel())
    k = f.shape[1]
    me.loops.add(f.size); me.loops.foreach_set('vertex_index', f.ravel())
    me.polygons.add(len(f)); me.polygons.foreach_set('loop_start', np.arange(0, f.size, k, dtype=np.int32))
    me.update(calc_edges=True)
    me.polygons.foreach_set('use_smooth', np.ones(len(f), bool))
    if fix:
        b = bmesh.new(); b.from_mesh(me)
        bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-6); bmesh.ops.recalc_face_normals(b, faces=b.faces)
        b.to_mesh(me); b.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me); scene.collection.objects.link(o)
    return o


def lathe_mesh(pts, seg=256, loop=False, bend=None):
    """turns an outline (radius, height) about the axis"""
    p = np.asarray(pts, float); n = len(p); a = np.arange(seg) / seg * PI2
    v = np.stack([p[:, 0][:, None] * np.cos(a), p[:, 0][:, None] * np.sin(a), np.repeat(p[:, 1][:, None], seg, 1)], -1)
    if bend is not None: v = bend(v)
    i = np.arange(n if loop else n - 1)[:, None] * seg; j = np.arange(seg)[None, :]; m = (j + 1) % seg
    k = (i + seg) % (n * seg)
    return v.reshape(-1, 3), np.stack([i + j, i + m, k + m, k + j], -1).reshape(-1, 4)


def lathe(name, pts, mat, **k):
    return mesh(name, *lathe_mesh(pts, **k), mat)


def soften(pts, steps=7):
    """an outline of corners (r, z, how round) -> an outline a craftsman could turn; flat faces stay flat"""
    P = [np.array(p[:2], float) for p in pts]; R = [(p[2] if len(p) > 2 else 0) for p in pts]
    out = [P[0]]
    for i in range(1, len(P) - 1):
        a, b, c = P[i - 1], P[i], P[i + 1]; la, lc = np.linalg.norm(a - b), np.linalg.norm(c - b); t = min(R[i], la * .48, lc * .48)
        if t < 1e-5: out += [b + (a - b) / la * min(.0012, la * .2), b, b + (c - b) / lc * min(.0012, lc * .2)]; continue
        p, q = b + (a - b) / la * t, b + (c - b) / lc * t
        out.append(p + (a - b) / la * min(.0015, (la - t) * .2))
        out += [(1 - u) ** 2 * p + 2 * u * (1 - u) * b + u * u * q for u in np.linspace(0, 1, steps)]
        out.append(q + (c - b) / lc * min(.0015, (lc - t) * .2))
    return np.array(out + [P[-1]])


def wave(seed, n=26, lo=1., hi=9.):
    """a gentle unevenness: many slow waves laid over one another"""
    g = np.random.default_rng(seed); d = g.normal(size=(n, 3)); d /= np.linalg.norm(d, axis=1)[:, None]; k = g.uniform(lo, hi, n); ph = g.uniform(0, PI2, n); w = 1 / k; w /= np.sqrt((w ** 2).sum() / 2)
    return lambda p: (np.sin(p @ (d * k[:, None]).T + ph) * w).sum(-1)


# ================================================================ matter
def node(nt, kind, **inputs):
    n = nt.nodes.new(kind)
    for k, v in inputs.items(): n.inputs[k.replace('_', ' ')].default_value = v
    return n


def stuff(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    return m, m.node_tree, m.node_tree.nodes['Principled BSDF']


def metal(name, color, rough=.13, worn=.10, scratch=.05):
    m, nt, b = stuff(name)
    b.inputs['Base Color'].default_value = (*color, 1); b.inputs['Metallic'].default_value = 1
    co = node(nt, 'ShaderNodeTexCoord')
    # a hand-polished surface is never evenly smooth
    n = node(nt, 'ShaderNodeTexNoise', Scale=5.5, Detail=7., Roughness=.62); nt.links.new(co.outputs['Object'], n.inputs['Vector'])
    r = node(nt, 'ShaderNodeMapRange'); r.inputs['From Min'].default_value = .30; r.inputs['From Max'].default_value = .72; r.inputs['To Min'].default_value = rough; r.inputs['To Max'].default_value = rough + worn
    nt.links.new(n.outputs['Fac'], r.inputs['Value']); nt.links.new(r.outputs['Result'], b.inputs['Roughness'])
    # the fine rings the lathe leaves
    sc = node(nt, 'ShaderNodeMapping'); sc.inputs['Scale'].default_value = (14, 14, 420); nt.links.new(co.outputs['Object'], sc.inputs['Vector'])
    f = node(nt, 'ShaderNodeTexNoise', Scale=1., Detail=3.); nt.links.new(sc.outputs['Vector'], f.inputs['Vector'])
    u = node(nt, 'ShaderNodeBump', Strength=scratch, Distance=.002); nt.links.new(f.outputs['Fac'], u.inputs['Height']); nt.links.new(u.outputs['Normal'], b.inputs['Normal'])
    return m


def enamel(name, color, deep):
    """glass powder fired on metal: a colour with depth under a wet gloss"""
    m, nt, b = stuff(name)
    co = node(nt, 'ShaderNodeTexCoord'); n = node(nt, 'ShaderNodeTexNoise', Scale=16., Detail=6., Roughness=.6); nt.links.new(co.outputs['Object'], n.inputs['Vector'])
    ramp = node(nt, 'ShaderNodeValToRGB'); ramp.color_ramp.elements[0].position = .32; ramp.color_ramp.elements[0].color = (*deep, 1); ramp.color_ramp.elements[1].position = .70; ramp.color_ramp.elements[1].color = (*color, 1)
    nt.links.new(n.outputs['Fac'], ramp.inputs['Fac']); nt.links.new(ramp.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = .38; b.inputs['Coat Weight'].default_value = 1; b.inputs['Coat Roughness'].default_value = .025; b.inputs['Coat IOR'].default_value = 1.55
    return m


def crystal():
    m = bpy.data.materials.new('glass'); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    g = node(nt, 'ShaderNodeBsdfGlass', Roughness=0., IOR=1.48); g.inputs['Color'].default_value = (.975, .995, .99, 1)
    fr = node(nt, 'ShaderNodeFresnel', IOR=1.48); gain = node(nt, 'ShaderNodeMath'); gain.operation = 'MULTIPLY'; gain.inputs[1].default_value = .95; nt.links.new(fr.outputs[0], gain.inputs[0])
    gl = node(nt, 'ShaderNodeBsdfGlossy', Roughness=.0); nt.links.new(gain.outputs[0], gl.inputs['Color']); sum_ = node(nt, 'ShaderNodeAddShader'); nt.links.new(g.outputs[0], sum_.inputs[0]); nt.links.new(gl.outputs[0], sum_.inputs[1])
    # light on its way to the sand goes straight through, which spares the picture its noise
    t = node(nt, 'ShaderNodeBsdfTransparent'); t.inputs['Color'].default_value = (.955, .975, .97, 1)
    lp = node(nt, 'ShaderNodeLightPath'); mx = node(nt, 'ShaderNodeMath'); mx.operation = 'MAXIMUM'
    nt.links.new(lp.outputs['Is Shadow Ray'], mx.inputs[0]); nt.links.new(lp.outputs['Is Diffuse Ray'], mx.inputs[1])
    s = node(nt, 'ShaderNodeMixShader'); nt.links.new(mx.outputs[0], s.inputs[0]); nt.links.new(sum_.outputs[0], s.inputs[1]); nt.links.new(t.outputs[0], s.inputs[2])
    o = node(nt, 'ShaderNodeOutputMaterial'); nt.links.new(s.outputs[0], o.inputs['Surface'])
    return m


def sand():
    """every grain has its own colour, its own tilt, and now and then a bright face"""
    m, nt, b = stuff('sand')
    co = node(nt, 'ShaderNodeTexCoord')
    v = node(nt, 'ShaderNodeTexVoronoi', Scale=128. / A.grain, Randomness=1.); nt.links.new(co.outputs['Object'], v.inputs['Vector'])
    sep = node(nt, 'ShaderNodeSeparateColor'); nt.links.new(v.outputs['Color'], sep.inputs['Color'])
    ramp = node(nt, 'ShaderNodeValToRGB'); e = ramp.color_ramp.elements; ramp.color_ramp.interpolation = 'LINEAR'
    stops = [(0, (.32, .130, .034)), (.06, (.55, .255, .070)), (.22, (.82, .430, .135)), (.50, (.95, .560, .210)), (.76, (1., .685, .320)), (.93, (1., .810, .500)), (1, (1., .94, .80))]
    e[0].position, e[0].color = stops[0][0], (*stops[0][1], 1); e[1].position, e[1].color = stops[-1][0], (*stops[-1][1], 1)
    for p, c in stops[1:-1]: x = e.new(p); x.color = (*c, 1)
    nt.links.new(sep.outputs['Red'], ramp.inputs['Fac'])
    # broad drifts of tone, as in a real dune
    n = node(nt, 'ShaderNodeTexNoise', Scale=4.2, Detail=4.); nt.links.new(co.outputs['Object'], n.inputs['Vector'])
    hsv = node(nt, 'ShaderNodeHueSaturation'); nt.links.new(ramp.outputs['Color'], hsv.inputs['Color'])
    mr = node(nt, 'ShaderNodeMapRange'); mr.inputs['From Min'].default_value = .3; mr.inputs['From Max'].default_value = .7; mr.inputs['To Min'].default_value = .86; mr.inputs['To Max'].default_value = 1.10
    nt.links.new(n.outputs['Fac'], mr.inputs['Value']); nt.links.new(mr.outputs['Result'], hsv.inputs['Value']); nt.links.new(hsv.outputs['Color'], b.inputs['Base Color'])
    g = node(nt, 'ShaderNodeMapRange'); g.inputs['From Min'].default_value = .955; g.inputs['From Max'].default_value = .985; g.inputs['To Min'].default_value = .82; g.inputs['To Max'].default_value = .16
    nt.links.new(sep.outputs['Green'], g.inputs['Value']); nt.links.new(g.outputs['Result'], b.inputs['Roughness'])
    u = node(nt, 'ShaderNodeBump', Strength=.85, Distance=.0050 * A.grain); u.invert = True
    nt.links.new(v.outputs['Distance'], u.inputs['Height']); nt.links.new(u.outputs['Normal'], b.inputs['Normal'])
    b.inputs['Subsurface Weight'].default_value = .12; b.inputs['Subsurface Radius'].default_value = (.020, .011, .005); b.inputs['Subsurface Scale'].default_value = 1.
    return m


GOLD, SILVER = (1., .655, .252), (.90, .895, .885)
KIND = [
    dict(metal=GOLD, inlay=GOLD, band=((.004, .115, .130), (.001, .050, .060))),        # turquoise
    dict(metal=GOLD, inlay=GOLD, band=((.74, .65, .47), (.56, .46, .30))),                # ivory
    dict(metal=SILVER, inlay=SILVER, band=((.003, .070, .085), (.001, .030, .040))),      # silver
    dict(metal=GOLD, inlay=(1., .72, .36), band=None),                                      # gold alone
    dict(metal=(.78, .86, 1.), inlay=(1., .78, .36), band=((.04, .20, .45), (.001, .032, .08))),
    dict(metal=(.92, .64, .265), inlay=(1., .807, .44), band=((.005, .122, .129), (.002, .047, .047))),
][A.kind]
M = dict(metal=metal('metal', KIND['metal']), satin=metal('satin', KIND['metal'], .30, .10, .10), inlay=metal('inlay', KIND['inlay'], .16, .08, 0.), band=enamel('band', *KIND['band']) if KIND['band'] else metal('band', (.93, .50, .145), .36, .12, .10), glass=crystal(), sand=sand())

# ================================================================ the frame
back, front, bulb = [], [], []
RING = [(0, -.992), (.34, -.992, .004), (.385, -.984, .006), (.402, -.962, .006), (.434, -.930, .010), (.462, -.914, .014), (.492, -.932, .016), (.499, -.966, .014), (.482, -1.000, .012), (.502, -1.022, .020), (.600, -1.034, .03)]
EDGE = [(.728, -1.052, .012), (.744, -1.036, .010), (.784, -1.036, .014), (.800, -1.063, .014), (.785, -1.091, .012), (.768, -1.093, .003), (.764, -1.101, .003), (.764, -1.215, .003), (.772, -1.223, .003), (.800, -1.223, .012), (.842, -1.246, .030), (.842, -1.288, .032), (.802, -1.306, .014), (.792, -1.318, .006), (.776, -1.334, .012), (.728, -1.334, .010), (.716, -1.322, .004), (0, -1.322)]


def star(radius, q=.765, turn=0.):
    a = np.arange(16) / 16 * PI2 + turn; r = np.where(np.arange(16) % 2 == 0, radius, radius * q)
    return np.stack([r * np.cos(a), r * np.sin(a)], 1)


def prism(name, outline, depth, mat, place):
    """a flat ornament with softened edges; place maps (x, y, height) to the model"""
    n = len(outline); c = outline.mean(0); rings = [(1., 0.), (1., depth * .25), (0., depth)]
    v = np.concatenate([np.c_[c + (outline - c) * s, np.full(n, h)] for s, h in rings]); f = []
    for k in range(len(rings) - 1):
        for i in range(n): j = (i + 1) % n; f.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    o = mesh(name, place(v), f, mat)
    o.data.polygons.foreach_set('use_smooth', np.zeros(len(o.data.polygons), bool)); return o


def plate(up, group):
    sg = -1. if up else 1.
    flip = lambda p: np.c_[p[:, 0], p[:, 1] * sg]
    group.append(lathe('plate', flip(soften(RING + EDGE)), M['metal'], seg=320))
    group.append(lathe('band', flip(soften([(.758, -1.1005), (.767, -1.1035, .004), (.7695, -1.158, .05), (.767, -1.2125, .004), (.758, -1.2155)])), M['band'], seg=320))
    group.append(lathe('face', flip(np.array([(0, -1.3235), (.40, -1.3235), (.7165, -1.3235)])), M['band'], seg=128))
    # the band: eight-pointed stars of gold let into the enamel, a small lozenge between every two
    N = 30
    for i in range(N * 2):
        a = (i + .5) / (N * 2) * PI2; big = i % 2 == 0
        ol = star(.0345, turn=math.pi / 16) if big else np.array([(.0125, 0), (0, .021), (-.0125, 0), (0, -.021)])
        ca, sa = math.cos(a), math.sin(a)
        place = lambda v, ca=ca, sa=sa: np.stack([(.7665 + v[:, 2]) * ca - v[:, 0] * sa, (.7668 + v[:, 2]) * sa + v[:, 0] * ca, sg * (-1.158 + v[:, 1])], 1)
        group.append(prism('star', ol, .0130, M['inlay'], place))
    for r0 in (.655, .470, .290): group.append(lathe('ring', flip(soften([(r0 - .011, -1.3225), (r0 - .009, -1.3285, .003), (r0 + .009, -1.3285, .003), (r0 + .011, -1.3225)])), M['inlay'], seg=256))
    group.append(lathe('boss', flip(soften([(0, -1.378), (.06, -1.374, .04), (.110, -1.352, .03), (.128, -1.336, .008), (.160, -1.333, .006), (.168, -1.3235)])), M['metal'], seg=128))


if A.kind >= 4:
    from cases import fit
    fit(A.kind, back, front, M, lathe, mesh, soften, enamel, metal, A.compact)
else:
    plate(False, back); plate(True, front)

    POST = [(0, 0), (.0525, 0, 0), (.0505, .020, .014), (.034, .034, .006), (.0405, .042, .005), (.0405, .056, .005), (.027, .066, .006), (.0262, .10, .02), (.0318, .40, .20), (.0262, .735, .02), (.0270, .770, .006), (.0405, .778, .005), (.0405, .793, .005), (.0300, .803, .006), (.0330, .822, .012), (.0570, .878, .034), (.0500, .932, .030), (.0285, .962, .012), (.0440, .972, .006), (.0500, .984, .007), (.0440, .997, .006), (.0590, 1.006, .008), (.0590, 1.060, .0)]
    half = soften(POST)
    whole = np.r_[np.c_[half[::-1, 0], -half[::-1, 1]], half[1:]]


    fine = np.array([p for a, b in zip(whole[:-1], whole[1:]) for p in np.linspace(a, b, max(2, int(np.linalg.norm(b - a) / .006) + 1))[:-1]] + [whole[-1]])
    for sx in (-1, 1):
        o = lathe('post', fine, M['metal'], seg=96); o.location = (.690 * sx, 0, 0); o.rotation_euler = (0, 0, .4 * sx); front.append(o)

    front.append(lathe('collar', soften([(.046, -.074), (.060, -.070, .006), (.0745, -.054, .012), (.066, -.041, .004), (.0605, -.034, .004), (.082, -.018, .012), (.082, .018, .012), (.0605, .034, .004), (.066, .041, .004), (.0745, .054, .012), (.060, .070, .006), (.046, .074)]), M['metal'], seg=128))

# ================================================================ the glass: blown by mouth, so never quite even
z = np.linspace(-1.0, 1.0, 215 if A.compact else 900)
outline = np.r_[np.c_[S.outer(z), z], np.c_[S.inner(z), z][::-1]]
hand = wave(3, lo=1.2, hi=6.5)


def blown(v):
    r = np.hypot(v[..., 0], v[..., 1]); k = 1 + .0013 * hand(v) * np.clip((np.abs(v[..., 2]) - .08) / .12, 0, 1)
    return np.stack([v[..., 0] * k, v[..., 1] * k, v[..., 2]], -1)


bulb.append(lathe('glass', outline, M['glass'], seg=96 if A.compact else 288, loop=True, bend=blown))

# ================================================================ the sand
GAP = .0016
st = S.state(A.fill); rough = wave(11, 40, 8, 46); rill = np.random.default_rng(5)


def body(name, wall, rim, top, seed):
    """wall: outline beside the glass, from the axis up to the rim; top: height over radius"""
    rr = np.linspace(rim, 0, 170); pts = np.r_[wall, np.c_[rr, np.zeros_like(rr)]]; first = len(wall)
    m = rill.integers(5, 34, 12); ph = rill.uniform(0, PI2, 12); w = 1 / np.sqrt(m)
    def bend(v):
        t = v[first:]; r = np.hypot(t[..., 0], t[..., 1]); a = np.arctan2(t[..., 1], t[..., 0]); s = np.clip(r / .30, 0, 1)
        t[..., 2] = top(r) + .0020 * rough(t + seed) * np.clip(r / .05, .25, 1) + .0011 * s * (np.cos(m * a[..., None] + ph) * w).sum(-1)
        return v
    v, f = lathe_mesh(pts, seg=320, bend=bend)
    bulb.append(mesh(name, v, f, M['sand']))
    # the topmost grains stand free, so the surface has an edge of grains and not of paint
    n = int(30000 * rim ** 2 / .22 / A.grain ** 2); r = rim * .992 * np.sqrt(rng.random(n)); a = rng.random(n) * PI2
    p = np.stack([r * np.cos(a), r * np.sin(a), np.zeros(n)], 1); s = np.clip(r / .30, 0, 1)
    p[:, 2] = top(r) + .0020 * rough(p + seed) * np.clip(r / .05, .25, 1) + .0011 * s * (np.cos(m * a[:, None] + ph) * w).sum(-1) + .0008
    grains(name + ' grains', p, .0033 * A.grain)


def grains(name, p, size):
    """small broken stones, no two turned alike"""
    t = (1 + 5 ** .5) / 2
    iv = np.array([(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)], float); iv /= np.linalg.norm(iv[0])
    fi = np.array([(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)])
    n = len(p); q = rng.normal(size=(n, 4)); q /= np.linalg.norm(q, axis=1)[:, None]; w, x, y, zz = q.T
    R = np.stack([1 - 2 * (y * y + zz * zz), 2 * (x * y - zz * w), 2 * (x * zz + y * w), 2 * (x * y + zz * w), 1 - 2 * (x * x + zz * zz), 2 * (y * zz - x * w), 2 * (x * zz - y * w), 2 * (y * zz + x * w), 1 - 2 * (x * x + y * y)], 1).reshape(n, 3, 3)
    sc = size * rng.uniform(.62, 1.25, (n, 1, 3)) * (1 + .0 * iv[None, :, :1])
    v = np.einsum('nij,nkj->nki', R, iv[None] * sc) + p[:, None]
    f = fi[None] + np.arange(n)[:, None, None] * 12
    bulb.append(mesh(name, v.reshape(-1, 3), f.reshape(-1, 3), M['sand'], fix=False))


def sliding(deg):
    """the sand while the glass goes round: where it touches the glass, and its sliding face"""
    T = S.Turn(deg); n = T.n; e1 = np.array([n[2], 0, -n[0]]); e2 = np.array([0, 1., 0]); ins = lambda p: (np.hypot(p[..., 0], p[..., 1]) < S.inner(p[..., 2]) - GAP) & (p[..., 2] > S.FLOOR) & (p[..., 2] < .004)
    # beside the glass: along every meridian, the stretch that the sand covers
    seg, nu = (104, 58) if A.compact else (360, 190); a = np.arange(seg) / seg * PI2; zs = np.linspace(S.FLOOR, .0, 1400); rs = S.inner(zs) - GAP
    P = np.stack([rs[None] * np.cos(a)[:, None], rs[None] * np.sin(a)[:, None], np.repeat(zs[None], seg, 0)], -1); g = T.below(P)
    lo, hi = np.empty(seg), np.empty(seg)
    for i in range(seg):
        k = np.flatnonzero(g[i] < 0)
        if len(k) == 0: lo[i] = hi[i] = zs[np.argmin(g[i])]; continue
        cross = lambda i0, i1: zs[i0] + (zs[i1] - zs[i0]) * g[i, i0] / (g[i, i0] - g[i, i1])
        lo[i] = zs[0] if k[0] == 0 else cross(k[0] - 1, k[0]); hi[i] = zs[-1] if k[-1] == len(zs) - 1 else cross(k[-1] + 1, k[-1])
    u = np.linspace(0, 1, nu); Z = lo[:, None] + (hi - lo)[:, None] * u; R = S.inner(Z) - GAP
    v = np.stack([R * np.cos(a)[:, None], R * np.sin(a)[:, None], Z], -1).reshape(-1, 3)
    i, j = np.meshgrid(np.arange(seg), np.arange(nu - 1), indexing='ij'); m = (i + 1) % seg
    f = [np.stack([i * nu + j, m * nu + j, m * nu + j + 1, i * nu + j + 1], -1).reshape(-1, 4)]
    bulb.append(mesh('slide wall', v, np.concatenate(f), M['sand']))
    # the floor of the bulb, when sand lies on it
    q = np.linspace(0, S.inner(S.FLOOR) - GAP, 60); pv, pf = lathe_mesh(np.c_[q, np.full(60, S.FLOOR)], seg=180); keep = T.below(pv) < 0; pf = pf[keep[pf].all(1)]
    if len(pf): bulb.append(mesh('slide floor', pv, pf, M['sand']))
    # the face: from a point inside it, outwards in every direction until it meets the glass
    def lift(q):
        lo_, hi_ = np.full(q.shape[:-1], -.9), np.full(q.shape[:-1], .9)
        for _ in range(26):
            mid = (lo_ + hi_) / 2; b_ = T.below(q + mid[..., None] * n) < 0; lo_ = np.where(b_, mid, lo_); hi_ = np.where(b_, hi_, mid)
        return q + lo_[..., None] * n
    axis = np.stack([np.zeros(400), np.zeros(400), np.linspace(-.97, -.01, 400)], 1); d = np.abs(T.below(axis)); c0 = axis[np.argmin(d)]
    if d.min() > .02: # the face does not cross the axis: start from the middle of what it does cross
        g2 = np.stack(np.meshgrid(np.linspace(-.5, .5, 121), np.linspace(-.97, -.01, 121), indexing='ij'), -1); p2 = np.stack([g2[..., 0], np.zeros((121, 121)), g2[..., 1]], -1); ok = ins(p2) & (np.abs(T.below(p2)) < .012); c0 = p2[ok].mean(0)
    al = np.arange(seg) / seg * PI2; D = np.cos(al)[:, None] * e1 + np.sin(al)[:, None] * e2; t = np.linspace(0, 1.1, 420)
    Q = lift(c0 + t[None, :, None] * D[:, None]); out_ = ~ins(Q); first = np.where(out_.any(1), out_.argmax(1), len(t) - 1); tm = t[np.maximum(first - 1, 1)]
    for _ in range(14):  # find the edge itself
        step = .0026 / 2 ** _; tm = np.where(ins(lift(c0 + (tm + step)[:, None] * D)), tm + step, tm)
    k = np.linspace(0, 1, 48 if A.compact else 150); Q = lift(c0 + (tm[:, None] * k)[..., None] * D[:, None]); bump = (.0026 * rough(Q * .8 + deg * .01) + .0016 * rough(Q * 2.1 + 3))[..., None] * n * np.clip((1 - k) / .06, 0, 1)[None, :, None]
    v = (Q + bump).reshape(-1, 3); nk = len(k); i, j = np.meshgrid(np.arange(seg), np.arange(nk - 1), indexing='ij'); m = (i + 1) % seg
    bulb.append(mesh('slide face', v, np.stack([i * nk + j, i * nk + j + 1, m * nk + j + 1, m * nk + j], -1).reshape(-1, 4), M['sand']))
    n_ = int((3200 if A.compact else 26000) * float((tm ** 2).mean()) / .22 / A.grain ** 2); ai = rng.random(n_) * seg; i0 = ai.astype(int) % seg; fr_ = (ai % 1)[:, None]; kk = np.sqrt(rng.random(n_)) * .992
    ta = tm[i0] * (1 - fr_[:, 0]) + tm[(i0 + 1) % seg] * fr_[:, 0]; dd = D[i0] * (1 - fr_) + D[(i0 + 1) % seg] * fr_; G = lift(c0 + (ta * kk)[:, None] * dd)
    G += (.0026 * rough(G * .8 + deg * .01) + .0016 * rough(G * 2.1 + 3) * 1.)[:, None] * n * np.clip((1 - kk) / .06, 0, 1)[:, None] + n * .0008
    grains('slide grains', G, .0033 * A.grain)
    # while it slides, the quickest grains leave the face and fly a little
    rush = float(S.smooth(14, 50, deg) * (1 - S.smooth(140, 172, deg)))
    if rush > .02:
        m_ = int(2600 * rush / A.grain); w = G[rng.integers(0, len(G), m_)] + n * (rng.exponential(.010, m_) * (.4 + rush))[:, None] + rng.normal(0, .004, (m_, 3)); w = w[ins(w)]
        grains('flying', w, .0030 * A.grain)


if A.compact and A.part in ('back', 'front'): pass
elif A.turn >= 0: sliding(A.turn)
elif A.fill < .998:
    zz = np.linspace(-.066, st['zu'], 420)
    body('upper', np.r_[[(0, -.066)], np.c_[S.inner(zz) - GAP, zz]], S.inner(st['zu']) - GAP, lambda r: S.funnel(r, st['h0']), 0.)
if not A.compact and A.turn < 0 and A.fill > .002:
    zz = np.linspace(S.FLOOR, st['zl'], 300); rim = S.inner(st['zl']) - GAP
    if st['zl'] <= S.FLOOR + .001:
        rr = np.linspace(0, .4, 2000); rim = float(rr[S.heap(rr, st['peak']) >= S.FLOOR][-1]); wall = np.array([(0, S.FLOOR), (rim, S.FLOOR)])
    else: wall = np.r_[[(0, S.FLOOR)], np.c_[S.inner(zz) - GAP, zz]]
    body('lower', wall, rim, lambda r: S.heap(r, st['peak']), 40.)
# a few grains that stayed on the glass where the sand used to stand
if not A.compact and A.turn < 0 and .01 < A.fill:
    n = 300; hi = min(S.LEVEL, .93); zz = st['zu'] + (hi - st['zu']) * rng.random(n) ** 2.6; a = rng.random(n) * PI2; r = S.inner(zz) - .0022
    grains('dust', np.stack([r * np.cos(a), r * np.sin(a), zz], 1), .0014)

# ================================================================ the studio
def card(name, at, size, color, power, soft=.25, look=(0, 0, 0), panes=None):
    """a lamp seen only as a reflection: bright in the middle, fading at its edges"""
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    uv = node(nt, 'ShaderNodeTexCoord'); sp = node(nt, 'ShaderNodeSeparateXYZ'); nt.links.new(uv.outputs['Generated'], sp.inputs[0])
    def edge(sock):
        a = node(nt, 'ShaderNodeMath'); a.operation = 'SUBTRACT'; a.inputs[1].default_value = .5; nt.links.new(sock, a.inputs[0])
        b = node(nt, 'ShaderNodeMath'); b.operation = 'ABSOLUTE'; nt.links.new(a.outputs[0], b.inputs[0])
        c = node(nt, 'ShaderNodeMapRange'); c.interpolation_type = 'SMOOTHSTEP'; c.inputs['From Min'].default_value = .5; c.inputs['From Max'].default_value = .5 - soft * .5; nt.links.new(b.outputs[0], c.inputs['Value']); return c.outputs['Result']
    k = node(nt, 'ShaderNodeMath'); k.operation = 'MULTIPLY'; nt.links.new(edge(sp.outputs['X']), k.inputs[0]); nt.links.new(edge(sp.outputs['Y']), k.inputs[1])
    q = node(nt, 'ShaderNodeMath'); q.operation = 'MULTIPLY'; q.inputs[1].default_value = power; nt.links.new(k.outputs[0], q.inputs[0])
    e = node(nt, 'ShaderNodeEmission'); e.inputs['Color'].default_value = (*color, 1); nt.links.new(q.outputs[0], e.inputs['Strength'])
    o = node(nt, 'ShaderNodeOutputMaterial'); nt.links.new(e.outputs[0], o.inputs['Surface'])
    w, h = size
    me = bpy.data.meshes.new(name); me.from_pydata([(-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0)], [], [(0, 1, 2, 3)]); me.materials.append(m)
    ob = bpy.data.objects.new(name, me); scene.collection.objects.link(ob); ob.location = at
    from mathutils import Vector
    ob.rotation_euler = (Vector(look) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    ob.visible_camera = ob.visible_transmission = ob.visible_shadow = ob.visible_diffuse = False
    return ob


def around(deg, dist, h=0.): a = math.radians(deg); return (math.sin(a) * dist, -math.cos(a) * dist, h)


def lamp(at, size, power, color):
    from mathutils import Vector
    l = bpy.data.lights.new('lamp', 'AREA'); l.shape = 'DISK'; l.size = size; l.energy = power; l.color = color
    o = bpy.data.objects.new('lamp', l); scene.collection.objects.link(o); o.location = at; o.rotation_euler = (-Vector(at)).to_track_quat('-Z', 'Y').to_euler(); o.visible_glossy = o.visible_transmission = False


WARM, COOL = (1., .955, .88), (.90, .97, 1.)
card('key', around(-57, 7, .6), (2.3, 7.5), WARM, 9.5, .55)
card('key edge', around(-31, 8, .4), (.26, 6.5), (1, 1, 1), 4.0, .5)
card('side', around(64, 7, .4), (1.1, 7.5), COOL, 7.5, .5)
card('front fill', around(8, 9, -1.2), (8, 6), (1., .86, .66), .62, .9)
card('rim left', around(-126, 7, .2), (1.9, 7.5), (.72, .95, 1.), 5.6, .6)
card('rim right', around(130, 7, .2), (2.4, 7.5), (1., .84, .58), 6.0, .6)
card('behind', (0, 9, 1.6), (10, 6), (1., .88, .68), .95, .9)
card('sky', (0, 1.5, 7.5), (9, 9), WARM, 3.2, .8)
card('floor', (0, 0, -5.), (12, 12), (.98, .74, .44), .50, .9)
lamp((-4.8, -5.6, 5.0), 2.6, 620, (1., .93, .80)); lamp((-3.6, -7.2, 2.05), 2.4, 760, (1., .92, .78)); lamp((5.8, -4.2, 1.7), 3.2, 260, (.86, .95, 1.)); lamp((2.8, 5.2, 3.0), 2.4, 520, (1., .84, .58)); lamp((-4.4, 4.2, 1.6), 2.2, 240, (1., .88, .66))

w = bpy.data.worlds.new('room'); scene.world = w; w.use_nodes = True; nt = w.node_tree
tc = node(nt, 'ShaderNodeTexCoord'); sp = node(nt, 'ShaderNodeSeparateXYZ'); nt.links.new(tc.outputs['Generated'], sp.inputs[0])
rp = node(nt, 'ShaderNodeValToRGB'); mr = node(nt, 'ShaderNodeMapRange'); mr.inputs['From Min'].default_value = -1; nt.links.new(sp.outputs['Z'], mr.inputs['Value']); nt.links.new(mr.outputs['Result'], rp.inputs['Fac'])
rp.color_ramp.elements[0].color = (.060, .044, .026, 1); rp.color_ramp.elements[1].color = (.090, .130, .135, 1); x = rp.color_ramp.elements.new(.5); x.color = (.030, .046, .048, 1)
nt.links.new(rp.outputs['Color'], nt.nodes['Background'].inputs['Color'])

# ================================================================ the camera, and what it may see
cam = bpy.data.cameras.new('eye'); cam.sensor_fit = 'VERTICAL'; cam.sensor_height = 24; SQUARE = 3.36; cam.lens = 24 * S.DIST / (SQUARE if A.turn >= 0 else S.VIEW)
eye = bpy.data.objects.new('eye', cam); scene.collection.objects.link(eye); scene.camera = eye
from mathutils import Matrix, Vector
R, U, F = Vector((1, 0, 0)), Vector(S.UP), Vector(S.FWD)
eye.matrix_world = Matrix.Translation(Vector(S.CAM)) @ Matrix((R, U, -F)).transposed().to_4x4()

seen = dict(all=(back, front, bulb), back=(back,), front=(front,), bulb=(bulb,))[A.part]
for group in (back, front, bulb):
    for o in group:
        if not any(group is g for g in seen): o.visible_camera = False
        # looking through the glass must not print the frame into the glass: the app has its own frame behind it
        # nor must the frame be mirrored in it: crystal shows its lamps and nothing else
        if A.part == 'bulb' and group is not bulb: o.visible_transmission = o.visible_glossy = False

for o in bulb:
    if not o.name.startswith('glass') and (A.part == 'bulb' or A.turn >= 0): o.visible_glossy = False

r = scene.render; r.engine = 'CYCLES'; r.film_transparent = True
r.resolution_y = A.height; r.resolution_x = A.height if A.turn >= 0 else int(round(A.height * S.ASPECT)); r.resolution_percentage = 100
if A.turn >= 0:
    hub = bpy.data.objects.new('hub', None); scene.collection.objects.link(hub); hub.rotation_euler = (0, math.radians(A.turn), 0)
    for o in back + front + bulb: o.parent = hub
if A.part == 'bulb':
    # the window of the bulbs, in the pixels of a picture 769 x 1240
    k = A.height / 1240; x0, x1, y0, y1 = [int(round(v * k)) for v in S.WINDOW]; W, H = r.resolution_x, r.resolution_y
    r.use_border = r.use_crop_to_border = True; r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = (x0 + .01) / W, (x1 + .01) / W, (H - y1 + .01) / H, (H - y0 + .01) / H
c = scene.cycles; c.device = 'CPU'; c.samples = A.samples; c.use_adaptive_sampling = True; c.adaptive_threshold = .025
c.max_bounces = 12; c.glossy_bounces = 4; c.transmission_bounces = 10; c.transparent_max_bounces = 24; c.diffuse_bounces = 3
c.caustics_reflective = c.caustics_refractive = False; c.sample_clamp_indirect = 6; c.film_transparent_glass = True; c.film_transparent_roughness = .1
c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'; c.denoising_input_passes = 'RGB_ALBEDO_NORMAL'; c.denoising_prefilter = 'ACCURATE'
if A.compact:
    r.threads_mode = 'FIXED'; r.threads = 5
    c.max_bounces = 8; c.diffuse_bounces = 1; c.glossy_bounces = 3
    c.denoising_prefilter = 'FAST'
scene.view_settings.view_transform = 'Standard'
r.image_settings.file_format = 'OPEN_EXR'; r.image_settings.color_mode = 'RGBA'; r.image_settings.color_depth = '32'
path = os.path.abspath(A.out); os.makedirs(os.path.dirname(path), exist_ok=True); r.filepath = path + '.exr'
bpy.ops.render.render(write_still=True)
im = bpy.data.images.load(path + '.exr'); W, H = im.size; px = np.empty(W * H * 4, np.float32); im.pixels.foreach_get(px)
np.save(path + '.npy', px.reshape(H, W, 4)[::-1].astype(np.float16)); os.remove(path + '.exr')
print('DONE', A.out, W, H)
