"""Expedition 02 · 破旧医院 3F 门诊层 · S2 v004（Blender 5.2 factory startup, art only）.
Invoke: blender --background --factory-startup --disable-autoexec --python-exit-code 25 \
  --python scripts/blender/exp02_s2/build_v004.py -- <job_dir> <out.blend>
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


# ---------------------------------------------------------------- components 01–05 (structure)
def c01_floor():
    p = Piece('floor')
    p.box((0, 0, -FLOOR_T / 2), (GRID, GRID, FLOOR_T), 'floor', 'Satin', faces={0: 'floor', 1: 'floor', 2: 'rib', 3: 'rib', 4: 'rib', 5: 'rib'})
    return p

def c02_wall():
    p = Piece('wall_standard')
    h1, h2, h3 = H * 573 / 1536, H * (1149 - 573) / 1536, H * (1536 - 1149) / 1536
    z = 0.0
    for hh, k in ((h1, 'wall_L'), (h2, 'wall_M'), (h3, 'wall_U')):
        p.box((0, 0, z + hh / 2), (GRID, T, hh), k, 'Satin', faces={0: 'rib', 1: 'rib', 2: k, 3: k, 4: 'rib', 5: 'rib'})
        z += hh
    return p

def c03_wall_door():
    p = Piece('wall_door')
    pier = (GRID - DOOR_W) / 2
    for s in (-1, 1):
        x = s * (DOOR_W / 2 + pier / 2)
        p.box((x, 0, LINTEL / 2), (pier, T, LINTEL), 'wall_L', 'Satin', faces={2: 'wall_L', 3: 'wall_L', 0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
        p.box((x, 0, (LINTEL + H) / 2), (pier, T, H - LINTEL), 'wall_M', 'Satin', faces={2: 'wall_M', 3: 'wall_M', 0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
    p.box((0, 0, (DOOR_CLEAR + LINTEL) / 2), (DOOR_W, T, LINTEL - DOOR_CLEAR), 'rib', 'Satin')
    p.box((0, 0, (LINTEL + H) / 2), (DOOR_W, T, H - LINTEL), 'wall_U', 'Satin', faces={2: 'wall_U', 3: 'wall_U', 0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
    return p

def c04_corner():
    p = Piece('corner')
    p.box((T / 2, T / 2, H / 2), (T, T, H), 'rib', 'Satin')
    return p

def c05_door_leaf():
    """Sliding door leaf; local origin = hinge/leading edge (x=0), spans +X 2.2 m."""
    p = Piece('door_leaf')
    p.box((DOOR_W / 2, 0, 2.492 / 2), (DOOR_W, 0.18, 2.492), 'door_face', 'Enamel',
          faces={0: 'door_face', 1: 'door_face', 2: 'rib', 3: 'rib', 4: 'rib', 5: 'rib'})
    return p

# ---------------------------------------------------------------- 6 hero props (from 3F concept, boxed by user + 1 anchor)
def p06_reception():
    """L · Curved reception desk 4.2 x 1.0 x 1.4 m: curved front counter, worktop, glass partition, monitor/keyboard, return wing."""
    p = Piece('reception_desk')
    segs = [(-1.6, 0.0, 8), (-0.8, 0.12, 4), (0.0, 0.16, 0), (0.8, 0.12, -4), (1.6, 0.0, -8)]
    for x, y, rz in segs:
        p.box((x, y - 0.15, 0.55), (0.9, 0.62, 1.1), 'reed', 'Satin', rot=(0, 0, rz), faces={1: 'counter_top', 2: 'reed', 3: 'reed', 4: 'reed', 5: 'reed'})
        p.box((x, y - 0.15, 1.13), (0.92, 0.68, 0.06), 'reed', 'Satin', rot=(0, 0, rz), faces={1: 'counter_top'})
    p.box((-1.05, 0.55, 0.92), (2.6, 0.5, 0.06), 'counter_top', 'Satin')
    p.box((-1.05, 0.55, 0.45), (2.4, 0.42, 0.9), 'reed', 'Satin')
    p.box((1.75, 0.35, 0.55), (0.7, 0.9, 1.1), 'reed', 'Satin', faces={1: 'counter_top'})
    p.box((0.1, 0.32, 1.38), (2.6, 0.05, 0.5), 'glass_dirty', 'Panel')
    for x in (-1.15, 0.1, 1.35):
        p.box((x, 0.32, 1.38), (0.05, 0.07, 0.5), 'steel_brushed', 'Metal')
    p.box((0.55, -0.15, 1.30), (0.46, 0.05, 0.32), 'screen', 'Panel', rot=(8, 0, 0), faces={0: 'screen', 1: 'screen', 4: 'screen', 5: 'screen'})
    p.box((0.55, -0.12, 1.18), (0.1, 0.1, 0.08), 'dark', 'Satin')
    p.box((0.55, -0.35, 1.175), (0.42, 0.16, 0.02), 'dark', 'Satin')
    return p

def p07_medicine_shelf():
    """L · Double-bay open medicine shelf 1.9 w x 0.45 d x 2.1 h: steel frame, 5 shelves each bay, rows of bottles & boxes, a few on top."""
    p = Piece('medicine_shelf')
    W, Dp, Hh = 1.9, 0.45, 2.1
    p.box((0, Dp / 2 - 0.015, Hh / 2), (W, 0.03, Hh), 'cab_metal', 'Satin', faces={2: 'cab_metal', 3: 'cab_metal', 4: 'cab_metal', 5: 'cab_metal'})
    for x in (-W / 2, 0.0, W / 2):
        p.box((x, 0, Hh / 2), (0.045, Dp, Hh if x else Hh - 0.0), 'steel_brushed', 'Metal')
    p.box((0, 0, Hh + 0.02), (W + 0.04, Dp + 0.02, 0.04), 'steel_brushed', 'Metal')  # cap
    levels = [0.12, 0.55, 0.98, 1.41, 1.84]
    for z in levels:
        for bay in (-1, 1):
            cx = bay * W / 4
            p.box((cx, 0, z), (W / 2 - 0.05, Dp, 0.03), 'pill_bottles', 'Satin', faces={0: 'pill_bottles', 1: 'pill_bottles'})
            if z > 1.8:
                continue
            for k in range(5):
                x = cx - (W / 4 - 0.15) + k * (W / 2 - 0.3) / 4
                kind = (k + int(z * 10) + bay) % 3
                if kind == 0:
                    p.cyl((x, -0.04, z + 0.15), 0.055, 0.22, 'blue_panel', 'Enamel', n=10)
                    p.cyl((x, -0.04, z + 0.28), 0.03, 0.05, 'white_panel', 'Satin', n=8)
                elif kind == 1:
                    p.box((x, -0.02, z + 0.12), (0.17, 0.16, 0.19), 'white_panel', 'Satin', faces={0: 'pill_bottles', 1: 'pill_bottles', 4: 'pill_bottles', 5: 'pill_bottles'})
                else:
                    p.box((x, -0.02, z + 0.09), (0.2, 0.18, 0.14), 'cab_metal', 'Enamel', faces={0: 'pill_bottles', 1: 'pill_bottles'})
    # two bottles standing on the shelf top
    for dx, kk in ((-0.58, 'cab_metal'), (-0.42, 'cab_metal')):
        p.cyl((dx, -0.02, Hh + 0.14), 0.065, 0.24, kk, 'Enamel', n=10)
        p.cyl((dx, -0.02, Hh + 0.28), 0.035, 0.05, 'white_panel', 'Satin', n=8)
    return p

def p08_dispensary_counter():
    """L · Dispensary counter 2.6 w x 0.65 d: base cabinets/drawers, worktop with radio, boxes, canister; upper wall cabinet with two doors.
    Local origin: floor centre of base, front faces -Y."""
    p = Piece('dispensary_counter')
    W, Dp = 2.6, 0.62
    # plinth + carcass
    p.box((0, 0, 0.06), (W - 0.06, Dp - 0.08, 0.12), 'dark', 'Satin')
    p.box((0, 0, 0.46), (W, Dp, 0.78), 'reed', 'Satin', faces={4: 'reed', 5: 'reed', 2: 'cab_metal', 3: 'cab_metal'})
    # doors & drawers on front face (-Y)
    fronts = [(-0.95, 0.0, 0.84, 0.62), (-0.3, 0.2, 0.62, 0.34), (-0.3, -0.22, 0.62, 0.34), (0.35, 0.0, 0.62, 0.84), (1.0, 0.0, 0.62, 0.84)]
    for cx, cz, fw, fh in fronts:
        p.box((cx, -Dp / 2 - 0.012, 0.46 + cz), (fw, 0.024, fh), 'cabinet', 'Enamel')
    # one door hanging open (lower right single door, opened outward ~70 deg on its left hinge)
    p.box((1.0 + 0.02, -Dp / 2 - 0.16, 0.46), (0.024, 0.42, 0.78), 'cabinet', 'Enamel', rot=(0, 0, -25))
    for cx in (-0.95, 0.35, 1.0):
        p.box((cx + 0.24, -Dp / 2 - 0.03, 0.86), (0.03, 0.03, 0.12), 'steel_brushed', 'Metal')
    # worktop
    p.box((0, -0.02, 0.88), (W + 0.06, Dp + 0.1, 0.05), 'counter_top', 'Satin', faces={1: 'counter_top', 4: 'counter_top', 5: 'counter_top'})
    # radio / device on top-left
    p.box((-0.82, 0.0, 1.1), (0.42, 0.22, 0.28), 'gunmetal', 'Satin', faces={0: 'screen', 4: 'screen', 5: 'screen'})
    p.cyl((-0.9, -0.112, 1.12), 0.06, 0.03, 'dark', 'Satin', n=12, rot=(90, 0, 0))
    p.box((-0.68, -0.114, 1.17), (0.1, 0.01, 0.08), 'screen', 'Panel')
    # boxes and canister
    p.box((-0.18, -0.02, 1.02), (0.34, 0.24, 0.22), 'white_panel', 'Satin', rot=(0, 0, 8), faces={0: 'pill_bottles', 1: 'pill_bottles', 4: 'pill_bottles', 5: 'pill_bottles'})
    p.cyl((0.25, 0.02, 1.03), 0.08, 0.24, 'cab_metal', 'Enamel', n=12)
    p.cyl((0.25, 0.02, 1.16), 0.085, 0.04, 'red_lamp', 'Enamel', n=12)
    p.box((0.78, 0.04, 1.03), (0.36, 0.26, 0.26), 'cab_metal', 'Enamel', rot=(0, 0, -6), faces={0: 'pill_bottles', 1: 'pill_bottles'})
    p.box((0.5, -0.18, 0.93), (0.22, 0.16, 0.03), 'white_panel', 'Satin')
    # upper wall cabinet: back panel + 2 doors above the worktop (y toward wall +Y)
    p.box((0.45, Dp / 2 - 0.02, 1.78), (1.5, 0.3, 0.64), 'reed', 'Satin', faces={4: 'cabinet', 5: 'cabinet', 2: 'cab_metal', 3: 'cab_metal'})
    p.box((0.45 - 0.36, Dp / 2 - 0.18, 1.78), (0.7, 0.02, 0.58), 'cabinet', 'Enamel')
    p.box((0.45 + 0.36, Dp / 2 - 0.18, 1.78), (0.7, 0.02, 0.58), 'cabinet', 'Enamel')
    p.box((0.45 - 0.04, Dp / 2 - 0.2, 1.78), (0.025, 0.03, 0.1), 'steel_brushed', 'Metal')
    p.box((0.45 + 0.04, Dp / 2 - 0.2, 1.78), (0.025, 0.03, 0.1), 'steel_brushed', 'Metal')
    for bx in (-0.15, 1.05):
        p.box((bx, Dp / 2 - 0.05, 1.36), (0.05, 0.04, 0.2), 'steel_brushed', 'Metal')   # wall brackets under upper cabinet
    return p

def p09_waiting_chair_row():
    """M · Row of 4 linked waiting chairs, steel beam + individual blue vinyl seat/back shells + armrests + legs. 2.2 w x 0.6 d x 0.9 h.
    Front faces -Y."""
    p = Piece('waiting_chair_row')
    n = 4; pitch = 0.55
    x0 = -(n - 1) * pitch / 2
    # side beams
    for y in (-0.14, 0.06):
        p.box((0, y, 0.30), (n * pitch + 0.04, 0.05, 0.07), 'dark', 'Satin')
    # legs
    for x in (-(n * pitch) / 2 + 0.04, (n * pitch) / 2 - 0.04):
        p.box((x, 0.0, 0.14), (0.05, 0.5, 0.28), 'steel_brushed', 'Metal')
        for y in (-0.2, 0.2):
            p.box((x, y, 0.015), (0.07, 0.09, 0.03), 'tire_rubber', 'Satin')
    # side frames: slim steel uprights + loop armrest top rail between seats (per three-view)
    for i in range(n + 1):
        x = x0 + (i - 0.5) * pitch
        p.box((x, 0.02, 0.60), (0.035, 0.42, 0.035), 'steel_brushed', 'Metal')      # arm top rail
        p.box((x, 0.2, 0.72), (0.035, 0.035, 0.25), 'steel_brushed', 'Metal')      # rear upright
        p.box((x, -0.18, 0.55), (0.035, 0.035, 0.16), 'steel_brushed', 'Metal')    # front short post
        p.box((x, 0.02, 0.36), (0.035, 0.44, 0.04), 'dark', 'Satin')               # seat support arm
    for i in range(n):
        x = x0 + i * pitch
        # seat pan (slightly sloped back) and backrest
        p.box((x, -0.04, 0.43), (pitch - 0.06, 0.46, 0.075), 'bench', 'Soft', rot=(-4, 0, 0))
        p.box((x, 0.2, 0.74), (pitch - 0.06, 0.075, 0.52), 'bench', 'Soft', rot=(-10, 0, 0))
        # shell rim under seat
        p.box((x, 0.0, 0.36), (pitch - 0.04, 0.42, 0.05), 'gunmetal', 'Satin')
    return p

def p10_folding_screen():
    """M · Three-panel folding privacy screen (zigzag), steel tube frame + teal pleated curtain, small casters.
    Each panel 0.62 w x 1.8 h; total spread ~1.75 w x 0.55 d."""
    p = Piece('folding_screen')
    ang = 18
    for i, sgn in enumerate((-1, 1, -1)):
        a = sgn * ang
        cx = (i - 1) * 0.62 * cos(radians(ang)) + 0.0
        cy = (i - 1) * 0.62 * sin(radians(ang)) * 1.0
        # frame: two vertical posts + top/bottom rails
        for dx in (-0.29, 0.29):
            px = cx + dx * cos(radians(a)); py = cy + dx * sin(radians(a))
            p.box((px, py, 0.92), (0.035, 0.035, 1.78), 'steel_brushed', 'Metal', rot=(0, 0, a))
            p.box((px, py, 0.05), (0.05, 0.05, 0.08), 'tire_rubber', 'Satin')
        for z in (0.06, 1.79):
            p.box((cx, cy, z), (0.6, 0.035, 0.035), 'steel_brushed', 'Metal', rot=(0, 0, a))
        # curtain fabric (3 vertical pleats as thin slabs slightly offset)
        for k in (-1, 0, 1):
            ox = k * 0.19; oz = 0.02 if k != 0 else -0.01
            px = cx + ox * cos(radians(a)); py = cy + ox * sin(radians(a)) - oz
            p.box((px, py, 0.93), (0.2, 0.025, 1.66), 'curtain', 'Soft', rot=(0, 0, a))
    return p

def p11_hospital_bed():
    """L/M · Hospital bed 2.05 x 0.92 x 1.0: frame, wheels, head/foot boards, side rails, mattress, pillow, teal blanket, folded sheet.
    Length along X; head at -X; front not directional."""
    p = Piece('hospital_bed')
    # base frame
    p.box((0, 0, 0.42), (1.95, 0.82, 0.08), 'steel_brushed', 'Metal')
    for x in (-0.86, 0.86):
        for y in (-0.36, 0.36):
            p.box((x, y, 0.24), (0.05, 0.05, 0.34), 'iv_stand', 'Metal')
            p.cyl((x, y, 0.06), 0.06, 0.05, 'tire_rubber', 'Satin', n=12, rot=(90, 0, 0))
    # headboard & footboard (rounded panels)
    p.box((-1.0, 0, 0.72), (0.06, 0.9, 0.62), 'reed', 'Satin', faces={2: 'reed', 3: 'reed', 4: 'cab_metal', 5: 'cab_metal'})
    p.box((1.0, 0, 0.66), (0.06, 0.9, 0.5), 'reed', 'Satin', faces={2: 'reed', 3: 'reed', 4: 'cab_metal', 5: 'cab_metal'})
    # mattress + sheet
    p.box((0, 0, 0.56), (1.86, 0.8, 0.16), 'mattress', 'Soft')
    # pillow near head
    p.box((-0.72, 0, 0.68), (0.42, 0.56, 0.1), 'mattress', 'Soft', rot=(0, -6, 0))
    # teal blanket over lower two thirds, slightly thicker, with fold
    p.box((0.32, 0, 0.66), (1.12, 0.84, 0.06), 'blue_panel', 'Soft')
    p.box((-0.24, 0.05, 0.675), (0.16, 0.82, 0.05), 'blue_panel', 'Soft', rot=(0, 0, 3))
    p.box((-0.24, 0.0, 0.705), (0.12, 0.8, 0.035), 'mattress', 'Soft')   # folded white sheet band over blanket edge
    p.box((0.9, 0, 0.665), (0.1, 0.84, 0.075), 'blue_panel', 'Soft')
    # side rails (both sides, 2 bars each)
    for y in (-0.45, 0.45):
        for x in (-0.45, 0.35):
            p.box((x, y, 0.74), (0.03, 0.03, 0.38), 'iv_stand', 'Metal')
        p.box((-0.05, y, 0.92), (1.05, 0.035, 0.035), 'iv_stand', 'Metal')
        p.box((-0.05, y, 0.76), (1.05, 0.03, 0.03), 'iv_stand', 'Metal')
    return p

BUILDERS = [c01_floor, c02_wall, c03_wall_door, c04_corner, c05_door_leaf, p06_reception,
            p07_medicine_shelf, p08_dispensary_counter, p09_waiting_chair_row, p10_folding_screen, p11_hospital_bed]
META = [
 ('01', 'floor_5m', 'ENV-EXP02-HOSP-FLOOR-5M', '5m 地砖 5×5×0.30', 'floor', 'S'),
 ('02', 'wall_standard_5m', 'ENV-EXP02-HOSP-WALL-5M', '通用直墙 5×0.30×12.9', 'wall', 'S'),
 ('03', 'wall_door_5m', 'ENV-EXP02-HOSP-WALL-DOOR-5M', '门墙 5×0.30×12.9 门洞 2.2×2.5', 'wall', 'S'),
 ('04', 'corner_post', 'ENV-EXP02-HOSP-CORNER-5M', 'L 转角柱 0.3×0.3×12.9', 'wall', 'S'),
 ('05', 'door_leaf', 'ENV-EXP02-HOSP-DOOR-LEAF', '活动门扇 2.2×0.18×2.492（原点铰链边）', 'door', 'S'),
 ('06', 'reception_desk', 'ENV-EXP02-HOSP-RECEPTION', '弧形导诊台 4.2×1.0×1.4（玻璃隔屏/显示器）', 'decor', 'L'),
 ('07', 'medicine_shelf', 'ENV-EXP02-HOSP-SHELF', '双格药品架 1.9×0.45×2.1（瓶/盒/罐）', 'decor', 'L'),
 ('08', 'dispensary_counter', 'ENV-EXP02-HOSP-DISPENSE', '配药台 2.6×0.65×1.1 + 吊柜（收音机/盒/罐/抽屉门）', 'decor', 'L'),
 ('09', 'waiting_chair_row', 'ENV-EXP02-HOSP-CHAIRS', '四人连排候诊椅 2.2×0.6×0.9（蓝皮垫/扶手/钢架）', 'decor', 'M'),
 ('10', 'folding_screen', 'ENV-EXP02-HOSP-SCREEN', '三折屏风 1.75×0.55×1.8（钢管框/青布帘）', 'decor', 'M'),
 ('11', 'hospital_bed', 'ENV-EXP02-HOSP-BED', '病床 2.05×0.92×1.0（床头尾板/护栏/枕头/蓝毯/脚轮）', 'decor', 'M'),
]

KIT = {}
for fn, meta in zip(BUILDERS, META):
    piece = fn()
    me = D.meshes.new(f'{meta[0]} {meta[1]}')
    me.from_pydata(piece.v, [], piece.f); me.update()
    layer = me.uv_layers.new(name='AtlasUV')
    styles = []
    for st in piece.sty:
        if st not in styles:
            styles.append(st)
    for st in styles:
        me.materials.append(surface(st))
    for poly, k, quad, st in zip(me.polygons, piece.uvk, piece.uvs, piece.sty):
        u0, v0, u1, v1 = uv_rect(k)
        for li, (u, v) in zip(poly.loop_indices, quad):
            layer.data[li].uv = (u0 + (u1 - u0) * u, 1.0 - (v0 + (v1 - v0) * v))
        poly.material_index = styles.index(st)
    KIT[meta[0]] = (me, meta)

def place(coll, no, loc, rot_z_deg=0.0, name=None, linked=True):
    me, meta = KIT[no]
    ob = D.objects.new(name or f'{no} {meta[3]}', me if linked else me.copy())
    coll.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (0, 0, radians(rot_z_deg))
    ob['no'] = no; ob['slug'] = meta[1]; ob['asset_id'] = meta[2]; ob['zh'] = meta[3]; ob['family'] = meta[4]
    ob['tier'] = meta[5]; ob['stage'] = 'S2 review only'; ob['runtime_integrated'] = False
    return ob

def col(scene, name):
    c = D.collections.new(name); scene.collection.children.link(c); return c

def add_light(coll, name, kind, loc, energy, color, size=1.0, target=None):
    d = D.lights.new(name, kind); d.energy = energy; d.color = color
    if kind == 'AREA':
        d.size = size
    else:
        d.shadow_soft_size = size
    o = D.objects.new(name, d); coll.objects.link(o); o.location = loc
    if target:
        o.rotation_euler = (V(target) - V(loc)).to_track_quat('-Z', 'Y').to_euler()
    return o

def camera(coll, name, loc, target, span, scene):
    d = D.cameras.new(name); d.type = 'ORTHO'; d.ortho_scale = span
    o = D.objects.new(name, d); coll.objects.link(o); o.location = loc
    o.rotation_euler = (V(target) - V(loc)).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = o
    return o

# ================================================================= scene 01: room
room = ctx.scene
room.name = '01 · 3F 门诊 · 整房'
room.unit_settings.system = 'METRIC'; room.unit_settings.scale_length = 1.0
room.render.engine = 'CYCLES'; room.cycles.samples = 40; room.cycles.use_denoising = True
room.render.resolution_x, room.render.resolution_y = 1400, 1050
room.render.image_settings.file_format = 'PNG'
room.view_settings.view_transform = 'AgX'; room.view_settings.look = 'AgX - Medium High Contrast'
c_struct = col(room, '01 · 结构（地砖 / 四壁 / 门）')
c_furn = col(room, '02 · 陈设（6 件主陈设：3 大 / 3 中）')
c_light = col(room, '03 · 灯光与相机')

for ix in range(5):
    for iy in range(5):
        place(c_struct, '01', (ix * 5 - 10, iy * 5 - 10, 0))
W = 12.5 + T / 2
for i in range(5):
    v = -10 + i * 5
    place(c_struct, '02', (v, W, 0), 0)
    place(c_struct, '02', (v, -W, 0), 180)
    place(c_struct, '02', (-W, v, 0), 90)
    place(c_struct, '02', (W, v, 0), -90)
for sx in (-1, 1):
    for sy in (-1, 1):
        place(c_struct, '04', (sx * (W - T / 2), sy * (W - T / 2), 0), 0)
for ob in list(c_struct.objects):
    if ob.get('no') == '02' and abs(ob.location.x) < 0.01 and ob.location.y < 0:
        c_struct.objects.unlink(ob); D.objects.remove(ob, do_unlink=True)
place(c_struct, '03', (0, -W, 0), 180)
l_closed = place(c_struct, '05', (-1.1, -W - 0.12, 0.0), 180, name='门扇 A · 闭合（贴门外侧）')
l_closed['door_state'] = 'closed'
l_open = place(c_struct, '05', (-1.1 - 1.9, -W - 0.30, 0.0), 180, name='门扇 B · 推开 1.9 m')
l_open['door_state'] = 'open'

# --- 6 hero props
place(c_furn, '06', (0.0, 10.6, 0.0), 0)                 # 弧形导诊台 north wall centre
place(c_furn, '08', (-7.6, 12.0, 0.0), 180)              # 配药台 north wall left, facing room
place(c_furn, '07', (-11.9, 5.0, 0.0), 90)               # 药品架 west wall
place(c_furn, '09', (-7.3, 5.6, 0.0), 180)               # 连排候诊椅 row 1 (facing desk)
place(c_furn, '09', (-7.3, 2.2, 0.0), 180)               # row 2
place(c_furn, '10', (7.6, 1.2, 0.0), 90)                 # 三折屏风 east side
place(c_furn, '11', (8.6, 7.6, 0.0), 90)                 # 病床 1
place(c_furn, '11', (8.6, 4.2, 0.0), 90)                 # 病床 2

add_light(c_light, 'Key · 顶光', 'AREA', (0, 0, 12.0), 2600, (0.84, 0.93, 1.0), 11, (0, 0, 0))
add_light(c_light, 'Fill · 西南冷补', 'AREA', (-8, -9, 8), 1000, (0.6, 0.8, 0.86), 6, (0, 0, 1.2))
add_light(c_light, 'Door · 门外走廊光', 'POINT', (0, -17.0, 2.8), 500, (0.72, 0.88, 0.94), 0.6)
for lx, ly in ((-5, 6), (5, 6), (-5, -5), (5, -5)):
    add_light(c_light, 'Tube', 'POINT', (lx, ly, 5.0), 170, (0.82, 0.96, 0.9), 0.35)
world = D.worlds.new('Hospital'); world.use_nodes = True
bg = world.node_tree.nodes.get('Background')
bg.inputs[0].default_value = (0.02, 0.03, 0.035, 1); bg.inputs[1].default_value = 0.3
room.world = world
camera(c_light, 'Cam · 整房俯瞰', (10, -14, 66), (0, -0.5, 0.0), 35.0, room)

# ================================================================= scene 02: kit
kit = D.scenes.new('02 · 全部组件 | 01–11')
kit.render.engine = 'CYCLES'; kit.cycles.samples = 32
kit.render.resolution_x, kit.render.resolution_y = 1500, 1100
kit.render.image_settings.file_format = 'PNG'
kit.view_settings.view_transform = 'AgX'; kit.view_settings.look = 'AgX - Medium High Contrast'
kc = col(kit, '组件库 · 逐件可编辑')
positions = {'01': (-8.6, 0.0, 0.0), '02': (-6.2, 0.0, 0.0), '03': (-6.2, 2.0, 0.0), '04': (-3.4, 2.0, 0.0), '05': (-3.4, 0.0, 0.0),
             '06': (0.0, 3.2, 0.0), '08': (0.0, -2.0, 0.0), '07': (4.4, 3.0, 0.0), '09': (4.4, -1.4, 0.0), '10': (8.0, 3.0, 0.0), '11': (8.2, -1.6, 0.0)}
for meta in META:
    place(kc, meta[0], positions[meta[0]], 0, name=f'{meta[0]} · {meta[3]}')
kt_c = col(kit, '图册 · 相机与灯光')
add_light(kt_c, 'KitKey', 'AREA', (0, -8, 16), 3200, (0.92, 0.96, 1.0), 16, (0, 0, 1.0))
add_light(kt_c, 'KitFill', 'AREA', (10, 6, 9), 1300, (0.75, 0.86, 1.0), 9, (0, 0, 1.0))
kit.world = world
xs = []; ys = []; zs = []
for o in kc.objects:
    if o.type == 'MESH':
        for c in o.bound_box:
            w = V(c) + o.location; xs.append(w.x); ys.append(w.y); zs.append(w.z)
cxs, cys, czs = (min(xs)+max(xs))/2, (min(ys)+max(ys))/2, (min(zs)+max(zs))/2
span = max(max(xs)-min(xs), max(ys)-min(ys)) * 1.35
camera(kt_c, 'KitCam', (cxs + 5, cys - 15, czs + 13), (cxs, cys, czs), span, kit)

# ================================================================= scene 03: door group
rail = D.scenes.new('03 · 门组试拼')
rail.render.engine = 'CYCLES'; rail.cycles.samples = 24
rail.render.resolution_x, rail.render.resolution_y = 1300, 950
rail.render.image_settings.file_format = 'PNG'
rail.view_settings.view_transform = 'AgX'; rail.view_settings.look = 'AgX - Medium High Contrast'
rc = col(rail, '门组 · 墙 + 闭合扇 / 开启扇')
from mathutils import Matrix
for i, x in enumerate((-5.5, 0.0, 5.5)):
    place(rc, '03', (x, 0, 0), 0, name=f'门墙 {i + 1}')
    if i == 0:
        d = place(rc, '05', (x - 1.1, 0, 0), 0, name='门扇 · 闭合'); d['door_state'] = 'closed'
    elif i == 1:
        d = place(rc, '05', (x - 1.1 - 1.7, 0, 0), 0, name='门扇 · 平推开 1.7 m'); d['door_state'] = 'open'
    else:
        d = place(rc, '05', (x - 1.1, 0.12, 0), 0, name='门扇 · 向外旋开 70°', linked=False)
        d.data = d.data.copy()
        d.data.transform(Matrix.Translation((1.1, 0, 0)))
        d.rotation_euler = (0, 0, radians(-70))
        d['door_state'] = 'open 70deg'
rt_c = col(rail, '灯光与相机')
add_light(rt_c, 'RailKey', 'AREA', (0, -8, 9), 1800, (0.92, 0.96, 1.0), 10, (0, 0, 2.0))
rail.world = world
camera(rt_c, 'RailCam', (0, -20, 12), (0, 0, 2.2), 19.0, rail)

for sc in (room, kit, rail):
    sc['level_id'] = 'expedition_02'
    sc['stage'] = 'S2 | hospital_3f_s2_v004 | art only'
    sc['review'] = '带色整房审阅 · 无运行逻辑 · 未导出'
    sc['runtime_integrated'] = False
room['asset_family'] = 'exp02_hospital_h129_study'
room['component_count'] = len(META)
room['wall_height_m'] = H
ctx.window.scene = room
DEST.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(DEST), compress=True)
print('SAVED', DEST, 'objects', len(D.objects), 'tris', sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in D.objects if o.type == 'MESH'))
