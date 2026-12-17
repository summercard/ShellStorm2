"""Expedition 02 · 破旧医院 3F 门诊层 · S2 v003（Blender 5.2 factory startup, art only）.
Invoke: blender --background --factory-startup --disable-autoexec --python-exit-code 25 \
  --python scripts/blender/exp02_s2/build_v003.py -- <job_dir> <out.blend>
One editable .blend, three scenes:
  '01 · 3F 门诊 · 整房'      — 25×25 common room, 4 full-height walls, correct door leaves, 6 hero props (large/mid/small) from the 3F concept
  '02 · 全部组件 | 01–11'    — every component individually editable, laid out in a grid
  '03 · 门组试拼'            — door wall + closed / open leaves side by side
"""
import sys, json
from pathlib import Path
from math import radians, cos, sin, pi
import bpy
from mathutils import Vector as V, Euler

args = sys.argv[sys.argv.index('--') + 1:]
JOB = Path(args[0]).resolve()
DEST = Path(args[1]).resolve()
if DEST.exists():
    raise RuntimeError('destination exists: ' + str(DEST))

atlas = json.loads((JOB / 'windows.json').read_text(encoding='utf-8'))
H, T, GRID = 12.9, 0.30, 5.0
DOOR_W, DOOR_CLEAR, LINTEL = 2.2, 2.5, 2.8
FLOOR_T = 0.30

D = bpy.data
ctx = bpy.context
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

mats = {}
def surface(style):
    if style in mats:
        return mats[style]
    rough, metal, emis = {'Satin': (0.62, 0.0, 0.0), 'Metal': (0.36, 0.72, 0.0), 'Soft': (0.85, 0.0, 0.0),
                          'Enamel': (0.24, 0.1, 0.0), 'Glow': (0.4, 0.0, 2.4), 'Panel': (0.35, 0.0, 0.0)}[style]
    m = D.materials.new('02 / ' + style)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = tex; t.extension = 'EXTEND'; t.interpolation = 'Linear'
    u = nt.nodes.new('ShaderNodeUVMap'); u.uv_map = 'AtlasUV'
    nt.links.new(u.outputs['UV'], t.inputs['Vector'])
    nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if emis:
        nt.links.new(t.outputs['Color'], b.inputs['Emission Color'])
        b.inputs['Emission Strength'].default_value = emis
    mats[style] = m
    return m

def uv_rect(key):
    x, y, w, h = atlas[key]['area']
    return x / 2048.0, y / 2048.0, (x + w) / 2048.0, (y + h) / 2048.0

class Piece:
    def __init__(self, name):
        self.name = name
        self.v, self.f, self.uvk, self.uvs, self.sty = [], [], [], [], []

    def box(self, c, size, key, style='Satin', faces=None, rot=None, uvq=None):
        cx, cy, cz = c; a, b, d = size[0] / 2, size[1] / 2, size[2] / 2
        loc = [(-a, -b, -d), (a, -b, -d), (a, b, -d), (-a, b, -d), (-a, -b, d), (a, -b, d), (a, b, d), (-a, b, d)]
        if rot:
            e = Euler(tuple(radians(x) for x in rot)).to_matrix()
            loc = [tuple(e @ V(p)) for p in loc]
        loc = [(p[0] + cx, p[1] + cy, p[2] + cz) for p in loc]
        fs = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        base = len(self.v); self.v.extend(loc)
        for i, f in enumerate(fs):
            k = (faces or {}).get(i, key)
            st = (faces or {}).get(('style', i), style)
            self.f.append(tuple(base + j for j in f)); self.uvk.append(k); self.sty.append(st)
            self.uvs.append((uvq or {}).get(i, [(0, 0), (1, 0), (1, 1), (0, 1)]))

    def cyl(self, c, r, h, key, style='Metal', n=16, r2=None, rot=None, caps=True):
        cx, cy, cz = c; r2 = r if r2 is None else r2
        vs, fs, ks = [], [], []
        for i in range(n):
            a = 2 * pi * i / n
            vs.append((r * cos(a), r * sin(a), -h / 2)); vs.append((r2 * cos(a), r2 * sin(a), h / 2))
        e = Euler(tuple(radians(x) for x in rot)).to_matrix() if rot else None
        if e:
            vs = [tuple(e @ V(p)) for p in vs]
        vs = [(p[0] + cx, p[1] + cy, p[2] + cz) for p in vs]
        base = len(self.v); self.v.extend(vs)
        for i in range(n):
            j = (i + 1) % n
            self.f.append((base + 2 * i, base + 2 * j, base + 2 * j + 1, base + 2 * i + 1)); self.uvk.append(key); self.sty.append(style)
            self.uvs.append([(0, 0), (1, 0), (1, 1), (0, 1)])
        if caps:
            self.f.append(tuple(base + 2 * i for i in range(n))); self.uvk.append(key); self.sty.append(style); self.uvs.append([(0, 0)] * n)
            self.f.append(tuple(base + 2 * i + 1 for i in reversed(range(n)))); self.uvk.append(key); self.sty.append(style); self.uvs.append([(0, 0)] * n)

