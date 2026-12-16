# Face basis: +U along a horizontal tangent and +V up (or +Y on a top face).
# Mapping by semantic patch, never by the longest two bounding dimensions.
# Each island samples a same-grain strip. Long thin boards preserve grain direction.
# z is base. A stitched bevel changes section, never the bearing height.
# Core never changes centre or thickness. Shallow door pockets leave the travel zone clear.
# The centre cut spans 2.8 m on ordinary doors. The lintel stays fixed.
# Core arms end EXACTLY at +5, do not equally shift two centred walls. Independent mitre post.
# Mitre the inside mouldings against the post; core and sockets stay exact.
# Twin meeting stiles share one engraved design. Thin leaves centre at the actual track offsets.

"""Manor 03 • procedural editable meshes; all authored coordinates in metres.
Solids have explicit foot/centre conventions. Every face retains a semantic panel index.
"""
import math, os, sys, json, hashlib, collections
from math import sin, cos, pi, atan2, radians, sqrt
from pathlib import Path
import bpy
from mathutils import Vector as V, Matrix, Euler
args = sys.argv[sys.argv.index('--') + 1:]
JOB = Path(args[0]).resolve()
DEST = Path(args[1]).resolve()
read = lambda p: json.loads(p.read_text('utf8'))
write = lambda p, d: p.write_text(json.dumps(d, ensure_ascii=False, indent=1), encoding='utf8')
P = read(JOB / 'plan.json')
W = read(JOB / 'windows.json')
KEYS = list(W)
SPEC = {int(i['no']): i for i in P['components']}
H = P['common_wall']
CUT = P['wall_cut']
MID = H * (1 - 573 / 1536)
assert DEST.parent.is_dir() and DEST.suffix == '.blend'
if DEST.exists():
    raise RuntimeError('Use an empty destination')
ctx = bpy.context
D = bpy.data
room = ctx.scene
for o in list(D.objects):
    D.objects.remove(o, do_unlink=True)
for c in list(D.collections):
    D.collections.remove(c)
for m in list(D.materials):
    D.materials.remove(m)
ctx.preferences.filepaths.save_version = 0
tex = D.images.load(str(JOB / 'source/albedo.png'), check_existing=False)
tex.colorspace_settings.name = 'sRGB'
tex.name = 'albedo.png'
tex.pack()
tex.filepath_raw = '//albedo.png'
assert tex.packed_file
mats = {}

def surface(style):
    if style in mats:
        return mats[style]
    rough, metal, power = {'Satin': (0.52, 0, 0), 'Metal': (0.34, 0.68, 0), 'Soft': (0.8, 0, 0), 'Enamel': (0.23, 0.12, 0), 'Warm': (0.45, 0.0, 2.5), 'Ember': (0.3, 0, 3.05), 'Cold': (0.44, 0.0, 0.43)}[style]
    m = D.materials.new('03  /  ' + style)
    m.use_nodes = True
    nt = m.node_tree
    n = nt.nodes
    b = next((k for k in n if k.type == 'BSDF_PRINCIPLED'))
    b.location = (0, 120)
    t = n.new('ShaderNodeTexImage')
    t.location = (-335, 130)
    t.image = tex
    t.extension = 'EXTEND'
    t.interpolation = 'Linear'
    u = n.new('ShaderNodeUVMap')
    u.uv_map = 'AtlasUV'
    u.location = (-570, 130)
    nt.links.new(u.outputs['UV'], t.inputs['Vector'])
    nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if power:
        nt.links.new(t.outputs['Color'], b.inputs['Emission Color'])
        b.inputs['Emission Strength'].default_value = power
    for i in n:
        i.select = False
    t.select = True
    n.active = t
    m['atlas_source'] = 'Nano Banana 3 | albedo.png'
    mats[style] = m
    return m
STYLE = {k: 'Soft' for k in ['rug', 'tuft', 'velvet', 'ivory', 'plant', 'lily', 'paper', 'lower', 'mid', 'upper']}
STYLE.update(gold='Metal', iron='Metal', china='Enamel', stone='Enamel', blue='Cold', flame='Ember', amber='Warm')

def project(v, n):
    h = V((-n.y, n.x, 0)).normalized() if abs(n.z) < 0.987 else V((1, 0, 0))
    t = n.cross(h).normalized()
    h = t.cross(n).normalized()
    a = [(q.dot(h), q.dot(t)) for q in v]
    l = min((x for x, y in a))
    b = min((y for x, y in a))
    w = max((x for x, y in a)) - l
    d = max((y for x, y in a)) - b
    assert min(w, d) > 1e-07, (v, n)
    return [((x - l) / w, (y - b) / d) for x, y in a]

def uvpos(k, u, v):
    if W[k]['ccw_deg'] == 90:
        u, v = (1 - v, u)
    x, y, w, h = W[k]['area']
    return ((x + 0.5 + (w - 1) * u) / 2048, 1 - (y + 0.5 + (h - 1) * (1 - v)) / 2048)

def trs(p=(0, 0, 0), rot=(0, 0, 0)):
    return Matrix.Translation(p) @ Euler(tuple((radians(x) for x in rot))).to_matrix().to_4x4()

class Piece:

    def __init__(self, num, part='A'):
        self.no = num
        self.part = part
        self.v = []
        self.f = []
        self.keys = []
        self.uv = []
        self.smooth = []
        self.trans = Matrix.Identity(4)
        self.reg = []
        self.roles = []

    def add(self, vs, fs, k, T=None, sm=(), uv=None):
        base = len(self.v)
        T = self.trans if T is None else self.trans @ T
        self.v.extend([tuple(T @ V(q)) for q in vs])
        self.reg.append((base, len(self.v)))
        for i, face in enumerate(fs):
            a = [V(vs[j]) for j in face]
            n = (a[1] - a[0]).cross(a[2] - a[0]).normalized()
            assert n.length > 0.5, (self.no, k, face, a)
            key = k if isinstance(k, str) else k[i]
            r = uv.get(i) if uv else None
            if r is None:
                r = project(a, n)
                span = max(((p - q).length for p in a for q in a))
                if key in ('wood', 'rib', 'gold', 'iron', 'cord', 'stone', 'plant', 'china', 'paper', 'ivory', 'flame', 'amber', 'slate', 'rubber', 'velvet', 'blue'):
                    axis = (a[1] - a[0]).normalized()
                    long = max(((x - a[0]).dot(axis) for x in a)) - min(((x - a[0]).dot(axis) for x in a))
                    wide = max(((x - a[0]).dot(n.cross(axis)) for x in a)) - min(((x - a[0]).dot(n.cross(axis)) for x in a))
                    if len(a) == 4 and abs(axis.dot((a[3] - a[0]).normalized())) < 0.0001 and (abs(long - (a[1] - a[0]).length) < 1e-05):
                        r = [(0, 0), (1, 0), (1, 1), (0, 1)]
                        if long > wide and key in ('wood', 'rib', 'cord'):
                            r = [(1 - y, x) for x, y in r]
                            long, wide = (wide, long)
                        su = max(0.048, min(0.965, long / 0.91))
                        sv = max(0.055, min(0.965, wide / 1.24))
                    else:
                        su = sv = max(0.135, min(0.92, span / 0.85))
                    fx = (0.17 + (i * 17 + base * 13) % 31 / 48) * (1 - su)
                    fy = (0.09 + (i * 7 + base * 3) % 23 / 31) * (1 - sv)
                    r = [(fx + u * su, fy + v * sv) for u, v in r]
            assert len(r) == len(a) and all((-0.0001 <= u <= 1.0001 and -0.0001 <= v <= 1.0001 for u, v in r)), (key, r)
            self.f.append(tuple((base + j for j in face)))
            self.keys.append(key)
            self.uv.extend([uvpos(key, u, v) for u, v in r])
            self.smooth.append(i in sm)

    def solid(self, p, size, k='wood', rot=(0, 0, 0), face=None, uv=None):
        a, b, c = (e / 2 for e in size)
        assert min(a, b, c) > 1e-05, (size, k)
        v = [(-a, -b, -c), (a, -b, -c), (a, b, -c), (-a, b, -c), (-a, -b, c), (a, -b, c), (a, b, c), (-a, b, c)]
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        ks = [(face or {}).get(i, k) for i in range(6)]
        self.add(v, f, ks, trs(p, rot), uv=uv)

    def block(self, x, y, z, w, d, h, k='wood', **kwargs):
        self.solid((x, y, z + h / 2), (w, d, h), k, **kwargs)

    def rings(self, rings, k, transform=None, caps=True, smooth=False, skin=None):
        n = len(rings[0])
        nn = n * (len(rings) - 1)
        faces = []
        keys = []
        uvs = {}
        verts = sum(rings, [])
        for j in range(len(rings) - 1):
            for i in range(n):
                a = n * j + i
                b = n * j + (i + 1) % n
                faces.append((a, b, b + n, a + n))
                keys.append(k if isinstance(k, str) else k[j])
                if skin is not None:
                    uvs[len(faces) - 1] = [(i / n, j / (len(rings) - 1)), ((i + 1) / n, j / (len(rings) - 1)), ((i + 1) / n, (j + 1) / (len(rings) - 1)), (i / n, (j + 1) / (len(rings) - 1))]
        if caps:
            faces.extend([tuple(reversed(range(n))), tuple(range(nn, nn + n))])
            keys.extend([keys[0], keys[-1]])
        self.add(verts, faces, keys, transform, range(nn) if smooth else (), uvs)

    def turn(self, x, y, z, profile, k, n=12, ratio=1, rot=(0, 0, 0), smooth=True):
        rings = [[(r * cos(2 * pi * i / n), ratio * r * sin(2 * pi * i / n), h) for i in range(n)] for h, r in profile]
        self.rings(rings, k, trs((x, y, z), rot), smooth=smooth)

    def rod(self, a, b, r, k='gold', n=8, r2=None):
        d = V(b) - V(a)
        q = d.normalized().to_track_quat('Z', 'Y').to_matrix().to_4x4()
        T = Matrix.Translation(a) @ q
        self.rings([[(s * cos(2 * pi * i / n), s * sin(2 * pi * i / n), h) for i in range(n)] for h, s in ((0, r), (d.length, r2 or r))], k, T, smooth=True)

    def round(self, x, y, z, w, d, h, k='wood', radius=0.05, edge=0.012, rot=(0, 0, 0), steps=2, smooth=False, top=None):
        r = min(radius, w * 0.45, d * 0.45)
        e = min(edge, r * 0.78, h * 0.42)
        a = w / 2
        b = d / 2
        off = [(0, e), (e, 0), (h - e, 0), (h, e)] if e > 0.0001 else [(0, 0), (h, 0)]
        rings = []
        for height, shrink in off:
            row = []
            for j, (u, v) in enumerate([(a - r, b - r), (-a + r, b - r), (-a + r, -b + r), (a - r, -b + r)]):
                for i in range(steps + 1):
                    t = (j + i / steps) * pi * 0.5
                    row.append((u + (r - shrink) * cos(t), v + (r - shrink) * sin(t), height - h * 0.5))
            rings.append(row)
        self.rings(rings, k, trs((x, y, z + h / 2), rot), smooth=smooth)
        if top:
            self.keys[-1] = top

    def ball(self, x, y, z, s, k, n=10, rot=(0, 0, 0)):
        a, b, c = s
        self.turn(x, y, z, [(-c, 0.21 * a), (-0.7 * c, 0.72 * a), (0, a), (0.7 * c, 0.72 * a), (c, 0.21 * a)], k, n, b / a, rot)

    def create(self):
        num = self.no
        nm = f"{num:02} · {SPEC[num]['zh']} · {self.part}"
        data = D.meshes.new(nm)
        data.from_pydata(self.v, [], self.f)
        data.update(calc_edges=True)
        assert not data.validate(verbose=False), nm
        uv = data.uv_layers.new(name='AtlasUV')
        uv.data.foreach_set('uv', [a for pt in self.uv for a in pt])
        uv.active_render = True
        styles = list(dict.fromkeys((STYLE.get(k, 'Satin') for k in self.keys)))
        for m in styles:
            data.materials.append(surface(m))
        data.polygons.foreach_set('material_index', [styles.index(STYLE.get(k, 'Satin')) for k in self.keys])
        data.polygons.foreach_set('use_smooth', self.smooth)
        attr = data.attributes.new('UV_Panel', 'INT', 'FACE')
        attr.data.foreach_set('value', [KEYS.index(k) for k in self.keys])
        data['panel_order'] = '|'.join(KEYS)
        data['part_ranges'] = json.dumps(self.reg, separators=(',', ':'))
        data['asset_id'] = SPEC[num]['id']
        data['component'] = num
        data['part'] = self.part
        data.update()
        data.calc_loop_triangles()
        return data

def rect(u=0, v=0, s=1, t=1):
    return [(u, v), (s, v), (s, t), (u, t)]

def frame(g, x, y, z, w, h, th, depth, key='gold'):
    for sign in [-1, 1]:
        g.block(x + sign * (w - th) / 2, y, z, th, depth, h, key)
        g.block(x, y, z + (h - th) * (1 + sign) * 0.5, w - 2 * th, depth, th, key)

def profile_leg(g, x, y, z, h, r=0.056, mat='rib', n=8):
    g.turn(x, y, z, [(0, r * 0.81), (0.1 * h, r * 0.92), (0.16 * h, r * 0.65), (0.7 * h, r), (0.79 * h, r * 1.34), (0.92 * h, r * 0.96), (h, r * 1.2)], ['gold', mat, mat, mat, 'gold', mat], n)

def feet(g, w, d, h, r=0.056, z=0):
    for i in (-1, 1):
        for j in (-1, 1):
            profile_leg(g, i * w / 2, j * d / 2, z, h, r)

def floor(g, no):
    key = ['oak', 'slate', 'check'][no - 1]
    g.block(0, 0, 0, 5, 5, 0.1, 'rib' if no == 1 else 'iron', face={1: key}, uv={1: rect()})

def wall(g, l, r, *, base=0, top=H, entry=0, arch=0, caps=True, corner=False, window=False, axis='flat'):
    z0, z1 = (base, top)

    def core(x1, x2, low, high, key, zlo, zhi):
        a = max(low, z0)
        b = min(high, z1)
        if b - a < 1e-05:
            return
        u = (x1 + 2.5) / 5
        u1 = (x2 + 2.5) / 5
        t = (a - zlo) / (zhi - zlo)
        t1 = (b - zlo) / (zhi - zlo)
        g.block((x1 + x2) / 2, 0, a, x2 - x1, 0.3, b - a, 'rib', face={2: key, 4: key}, uv={2: rect(u, t, u1, t1), 4: rect(1 - u1, t, 1 - u, t1)})
    for low, high, k in [(0, CUT, 'lower'), (CUT, MID, 'mid'), (MID, H, 'upper')]:
        if entry and low < arch:
            core(l, -entry / 2, low, arch, k, low, high)
            core(entry / 2, r, low, arch, k, low, high)
            core(l, r, arch, high, k, low, high)
        else:
            core(l, r, low, high, k, low, high)
    if z0 < CUT:
        for v in (-1, 1):
            for a, b in [(l, -entry / 2), (entry / 2, r)] if entry else [(l, r)]:
                width = b - a
                cx = (a + b) / 2
                if not entry:
                    g.block(cx, v * 0.168, 0, width, 0.036, 0.78, 'rib')
                    g.block(cx, v * 0.2, 0, width, 0.028, 0.145, 'wood')
                    g.block(cx, v * 0.198, 0.76, width, 0.04, 0.085, 'wood')
                    g.block(cx, v * 0.2, 0.845, width, 0.024, 0.022, 'gold')
                    nb = 4
                    for i in range(nb):
                        x = a + (i + 0.5) * width / nb
                        g.block(x, v * 0.19, 0.215, width / nb - 0.14, 0.017, 0.477, 'wood')
                        g.block(x, v * 0.2, 0.248, width / nb - 0.214, 0.014, 0.4, 'rib')
            for level, depth, th, mat in [(CUT - 0.16, 0.041, 0.128, 'rib'), (CUT - 0.193, 0.026, 0.033, 'gold'), (CUT - 0.032, 0.067, 0.032, 'wood')]:
                g.block((l + r) / 2, v * (0.15 + depth / 2), level, r - l, depth, th, mat)
            if not entry:
                for x in (l + 0.14, r - 0.14):
                    g.block(x, v * 0.181, 0.867, 0.18, 0.07, CUT - 0.867 - 0.193, 'rib')
                    g.block(x, v * 0.224, 0.92, 0.075, 0.019, 2.068, 'wood')
                    for z in [0.86, 2.947]:
                        g.block(x, v * 0.231, z, 0.212, 0.038, 0.055, 'gold')
            if entry:
                g.block(0, v * 0.188, arch, entry + 0.23, 0.076, 0.146, 'wood')
                g.block(0, v * 0.234, arch + 0.043, entry + 0.26, 0.02, 0.033, 'gold')
                for x in (-1, 1):
                    g.block(x * (entry / 2 + 0.078), v * 0.152, 0, 0.136, 0.004, arch, 'rib')
                    g.block(x * (entry / 2 + 0.022), v * 0.155, 0, 0.022, 0.002, arch, 'gold')
                if entry > 2.5:
                    for s in [-1, 1]:
                        g.rod((s * 1.48, v * 0.271, 2.67), (0, v * 0.271, 3.532), 0.069, 'gold', 8)
                        g.rod((s * 1.46, v * 0.267, 2.65), (0, v * 0.267, 3.358), 0.041, 'gold', 8)
                    g.turn(0, v * 0.259, 3.35, [(-0.11, 0.256), (0.0, 0.32), (0.056, 0.284)], 'gold', 16, 1, (90, 0, 0))
                    g.turn(0, v * 0.316, 3.35, [(0, 0.216), (0.037, 0.17)], 'iron', 12, 1, (-v * 90, 0, 0))
                    g.ball(0, v * 0.372, 3.35, (0.096, 0.041, 0.133), 'flame', 8)
            if window:
                g.block(0, v * 0.178, 0.879, 2.66, 0.056, 2.08, 'blue')
                frame(g, 0, v * 0.246, 0.857, 2.76, 2.15, 0.1, 0.095, 'rib')
                for x in (-0.622, 0, 0.622):
                    g.block(x, v * 0.229, 0.946, 0.041, 0.047, 1.984, 'gold')
                for z in [1.64, 2.39]:
                    g.block(0, v * 0.255, z, 2.56, 0.02, 0.034, 'gold')
    if z1 > CUT:
        for v in (-1, 1):
            for z, k, d, h in [(CUT, 'rib', 0.068, 0.11), (CUT + 0.11, 'gold', 0.091, 0.04), (MID - 0.11, 'wood', 0.052, 0.16), (MID + 0.05, 'gold', 0.038, 0.036), (H - 0.38, 'wood', 0.065, 0.26), (H - 0.12, 'gold', 0.09, 0.035), (H - 0.085, 'rib', 0.13, 0.085)]:
                g.block((l + r) / 2, v * (0.15 + d * 0.5), z, r - l, d, h, k)
            for x in [l + 0.12, r - 0.12]:
                for a, b in [(CUT + 0.15, MID - 0.11), (MID + 0.086, H - 0.38)]:
                    g.block(x, v * 0.193, a, 0.18, 0.086, b - a, 'rib')
            for a, b in [(CUT + 0.48, MID - 0.46), (MID + 0.46, H - 0.72)]:
                frame(g, (l + r) / 2, v * 0.163, a, r - l - 0.97, b - a, 0.038, 0.026, 'wood')

def wing(g, n):
    opts = {'base': CUT, 'top': H} if g.part == 'High' else {'base': 0, 'top': CUT}
    if n != 7:
        wall(g, -2.5, 2.5, entry={5: 2.2, 8: 3}.get(n, 0), arch=2.5 if n == 8 else 2.8, window=n == 6, **opts)
        return
    high = g.part == 'High'
    lo, hi = (opts['base'], opts['top'])
    g.block(0, 0, lo, 0.3, 0.3, hi - lo, 'rib')
    for side in (0, 1):
        start = len(g.v)
        g.trans = trs((2.5, 0, 0)) if not side else trs((0, 2.5, 0), (0, 0, 90))
        wall(g, -2.35, 2.5, corner=True, axis=side, **opts)
        for ix in range(start, len(g.v)):
            x, y, z = g.v[ix]
            a, b = (x, y) if not side else (y, x)
            if 0.14999 <= a < 0.55 and b > 0.15001:
                a = b + (a - 0.15) * (0.55 - b) / 0.4
                g.v[ix] = (a, b, z) if not side else (b, a, z)
    g.trans = Matrix.Identity(4)

def leaf(g, n):
    s = -1 if g.part == 'Left' else 1
    boss = n == 10
    w = 1.5 if boss else 1.1
    h = 2.5 if boss else 2.8
    k = 'iron' if boss else 'rib'
    d = 0.068
    g.block(0, 0, 0, w, d, h, k, face={2: 'door', 4: 'door'}, uv={2: rect(0.5 if s == 1 else 0, 0, 1 if s == 1 else 0.5, 1), 4: rect(0.5 if s == -1 else 0, 0, 1 if s == -1 else 0.5, 1)})
    for a in [-1, 1]:
        frame(g, 0, a * 0.038, 0, w, h, 0.041, 0.008, k)
        frame(g, 0, a * 0.039, 0.113, w - 0.18, h - 0.226, 0.018, 0.01, 'gold')
        g.block(0, a * 0.037, 0.08, w - 0.12, 0.008, 0.021, 'gold')
        g.block(0, a * 0.037, h - 0.101, w - 0.12, 0.008, 0.021, 'gold')
        if boss:
            for i in (-1, 1):
                for j in (-1, 1):
                    g.rod((i * 0.42, a * 0.043, h * 0.5), (0, a * 0.043, h * 0.5 + j * 0.9), 0.013, 'gold', 6)
            g.turn(0, a * 0.042, h * 0.5, [(0, 0.23), (0.014, 0.215)], 'gold', 12, 1, (-a * 90, 0, 0))
        x = -s * (w * 0.5 - 0.153)
        g.block(x, a * 0.043, 1.016, 0.065, 0.018, 0.28, 'gold')
        g.block(x, a * 0.055, 1.1, 0.033, 0.012, 0.144, 'iron')
