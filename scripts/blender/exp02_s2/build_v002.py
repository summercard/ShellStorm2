"""Expedition 02 · 破旧医院 3F 门诊层 · S2 v002（Blender 5.2 factory startup, art only）.
Invoke: blender --background --factory-startup --disable-autoexec --python-exit-code 25 \
  --python scripts/blender/exp02_s2/build_v002.py -- <job_dir> <out.blend>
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

# ---------------------------------------------------------------- components 01–11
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
    """Sliding door leaf. Local origin = hinge edge (x=0) at bottom centre; leaf spans +X 2.2 m, Y thickness 0.18."""
    p = Piece('door_leaf')
    p.box((DOOR_W / 2, 0, 2.492 / 2), (DOOR_W, 0.18, 2.492), 'door_face', 'Enamel',
          faces={0: 'door_face', 1: 'door_face', 2: 'rib', 3: 'rib', 4: 'rib', 5: 'rib'})
    return p

def c06_reception():
    """Curved reception desk, 4.2 m long x 1.0 m deep, 1.1 m high. L-shaped sweep with rounded back counter + glass screen."""
    p = Piece('reception_desk')
    # main curved counter: 5 segments along a gentle arc in XY (front faces -Y)
    segs = [(-1.6, 0.0, 8), (-0.8, 0.12, 4), (0.0, 0.16, 0), (0.8, 0.12, -4), (1.6, 0.0, -8)]
    for x, y, rz in segs:
        p.box((x, y - 0.15, 0.55), (0.9, 0.62, 1.1), 'reed', 'Satin', rot=(0, 0, rz), faces={1: 'counter_top', 2: 'reed', 3: 'reed', 4: 'reed', 5: 'reed'})
    # worktop overhang
    for x, y, rz in segs:
        p.box((x, y - 0.15, 1.13), (0.92, 0.68, 0.06), 'reed', 'Satin', rot=(0, 0, rz))
    # low back counter + return wing on the right
    p.box((-1.05, 0.55, 0.92), (2.6, 0.5, 0.06), 'counter_top', 'Satin')
    p.box((-1.05, 0.55, 0.45), (2.4, 0.42, 0.9), 'reed', 'Satin')
    p.box((1.75, 0.35, 0.55), (0.7, 0.9, 1.1), 'reed', 'Satin', faces={1: 'counter_top'})
    # glass partition screen behind desk
    p.box((0.1, 0.32, 1.38), (2.6, 0.05, 0.5), 'glass_dirty', 'Panel')
    for x in (-1.15, 0.1, 1.35):
        p.box((x, 0.32, 1.38), (0.05, 0.07, 0.5), 'steel_brushed', 'Metal')
    # monitor + keyboard on top
    p.box((0.55, -0.15, 1.30), (0.46, 0.05, 0.32), 'screen', 'Panel', rot=(8, 0, 0), faces={0: 'screen', 1: 'screen', 4: 'screen', 5: 'screen'})
    p.box((0.55, -0.12, 1.18), (0.1, 0.1, 0.08), 'dark', 'Satin')
    p.box((0.55, -0.35, 1.175), (0.42, 0.16, 0.02), 'dark', 'Satin')
    return p

def c07_bench():
    """3-seat waiting bench, 1.95 m wide, blue vinyl cushions, steel legs + armrests + back."""
    p = Piece('waiting_bench')
    for i in range(3):
        x = -0.62 + i * 0.62
        p.box((x, 0.0, 0.46), (0.56, 0.52, 0.09), 'bench', 'Soft')
        p.box((x, 0.24, 0.78), (0.56, 0.08, 0.46), 'bench', 'Soft', rot=(-6, 0, 0))
    for x in (-0.95, 0.0, 0.95):
        p.box((x, 0.02, 0.22), (0.06, 0.48, 0.44), 'steel_brushed', 'Metal')
        p.box((x, 0.1, 0.66), (0.05, 0.42, 0.05), 'steel_brushed', 'Metal')
    p.box((0, 0.0, 0.03), (1.86, 0.07, 0.05), 'dark', 'Satin')
    return p

def c08_gurney():
    """Hospital bed / gurney 2.0 x 0.75 m, mattress 0.62 high, head & foot rails, 4 casters."""
    p = Piece('gurney')
    p.box((0, 0, 0.58), (1.86, 0.6, 0.04), 'steel_brushed', 'Metal')
    p.box((0, 0, 0.68), (1.8, 0.56, 0.14), 'mattress', 'Soft')
    p.box((-0.65, 0, 0.80), (0.45, 0.5, 0.1), 'mattress', 'Soft', rot=(0, 10, 0))
    # side rails
    for y in (-0.33, 0.33):
        p.box((0.1, y, 0.86), (1.3, 0.03, 0.03), 'iv_stand', 'Metal')
        for x in (-0.5, 0.1, 0.7):
            p.box((x, y, 0.74), (0.03, 0.03, 0.24), 'iv_stand', 'Metal')
    # head/foot boards
    for x in (-1.0, 1.0):
        p.box((x, 0, 0.8), (0.05, 0.62, 0.4), 'steel_brushed', 'Metal')
    for x in (-0.82, 0.82):
        for y in (-0.27, 0.27):
            p.box((x, y, 0.22), (0.05, 0.05, 0.42), 'iv_stand', 'Metal')
            p.cyl((x + 0.06, y, 0.07), 0.06, 0.05, 'tire_rubber', 'Satin', n=12, rot=(90, 0, 0))
        p.box((x, 0, 0.3), (0.04, 0.56, 0.04), 'iv_stand', 'Metal')
    return p

def c09_medicine_shelf():
    """Tall medicine shelf wall unit 1.6 w x 0.45 d x 2.1 h: frame, 5 shelves, rows of small boxes/bottles."""
    p = Piece('medicine_shelf')
    W, Dp, Hh = 1.6, 0.45, 2.1
    p.box((0, Dp / 2, Hh / 2), (W, 0.03, Hh), 'cab_metal', 'Satin', faces={1: 'cab_metal', 4: 'cab_metal', 5: 'cab_metal', 2: 'cab_metal', 3: 'cab_metal'})
    for x in (-W / 2, W / 2):
        p.box((x, 0, Hh / 2), (0.04, Dp, Hh), 'cab_metal', 'Satin')
    for i in range(6):
        z = 0.08 + i * 0.39
        p.box((0, 0, z), (W - 0.06, Dp, 0.03), 'pill_bottles', 'Satin', faces={0: 'pill_bottles', 1: 'pill_bottles'})
        if i == 5:
            break
        # boxes/bottles row
        n = 6
        for k in range(n):
            x = -W / 2 + 0.16 + k * (W - 0.32) / (n - 1)
            if k % 3 == 1:
                p.cyl((x, -0.04, z + 0.14), 0.05, 0.2, 'blue_panel', 'Enamel', n=10)
            else:
                p.box((x, -0.02, z + 0.12), (0.15, 0.16, 0.2), 'white_panel', 'Satin', faces={0: 'pill_bottles', 1: 'pill_bottles', 2: 'pill_bottles', 3: 'pill_bottles'})
    return p

def c10_lamp():
    """Suspended twin-tube ceiling lamp 1.5 m long on two rods; bottom glow strip."""
    p = Piece('ceiling_lamp')
    p.box((0, 0, 0.0), (1.5, 0.22, 0.09), 'white_panel', 'Enamel')
    p.box((0, 0, -0.055), (1.42, 0.14, 0.03), 'warm_lamp', 'Glow')
    for x in (-0.55, 0.55):
        p.box((x, 0, 0.5), (0.02, 0.02, 0.95), 'steel_brushed', 'Metal')
    return p

def c11_emergency_light():
    """Red emergency indicator panel 0.5 x 0.12 x 0.3 with glowing lens."""
    p = Piece('emergency_light')
    p.box((0, 0, 0), (0.5, 0.12, 0.3), 'red_lamp', 'Enamel', faces={1: 'red_lamp'})
    p.box((0, -0.07, 0), (0.34, 0.03, 0.14), 'amber_lamp_ok', 'Glow')
    return p

BUILDERS = [c01_floor, c02_wall, c03_wall_door, c04_corner, c05_door_leaf, c06_reception,
            c07_bench, c08_gurney, c09_medicine_shelf, c10_lamp, c11_emergency_light]
META = [
 ('01', 'floor_5m', 'ENV-EXP02-HOSP-FLOOR-5M', '5m 地砖 5×5×0.30', 'floor', 'S'),
 ('02', 'wall_standard_5m', 'ENV-EXP02-HOSP-WALL-5M', '通用直墙 5×0.30×12.9', 'wall', 'S'),
 ('03', 'wall_door_5m', 'ENV-EXP02-HOSP-WALL-DOOR-5M', '门墙 5×0.30×12.9 门洞 2.2×2.5', 'wall', 'S'),
 ('04', 'corner_post', 'ENV-EXP02-HOSP-CORNER-5M', 'L 转角柱 0.3×0.3×12.9', 'wall', 'S'),
 ('05', 'door_leaf', 'ENV-EXP02-HOSP-DOOR-LEAF', '活动门扇 2.2×0.18×2.492（原点铰链边）', 'door', 'S'),
 ('06', 'reception_desk', 'ENV-EXP02-HOSP-RECEPTION', '弧形导诊台 4.2×1.0×1.4（带玻璃隔屏/显示器）', 'decor', 'L'),
 ('07', 'waiting_bench', 'ENV-EXP02-HOSP-BENCH', '三人候诊长椅 1.95×0.55×1.0', 'decor', 'M'),
 ('08', 'hospital_bed', 'ENV-EXP02-HOSP-BED', '病床/推床 2.0×0.75×0.95', 'decor', 'M'),
 ('09', 'medicine_shelf', 'ENV-EXP02-HOSP-SHELF', '药品架 1.6×0.45×2.1', 'decor', 'L'),
 ('10', 'ceiling_lamp', 'ENV-EXP02-HOSP-LAMP', '吊装双管日光灯 1.5 m', 'lighting', 'S'),
 ('11', 'emergency_light', 'ENV-EXP02-HOSP-EMERGENCY', '红色应急指示灯 0.5×0.3', 'lighting', 'S'),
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
room.render.engine = 'CYCLES'; room.cycles.samples = 32; room.cycles.use_denoising = True
room.render.resolution_x, room.render.resolution_y = 1400, 1050
room.render.image_settings.file_format = 'PNG'
room.view_settings.view_transform = 'AgX'; room.view_settings.look = 'AgX - Medium High Contrast'
c_struct = col(room, '01 · 结构（地砖 / 四壁 / 门）')
c_furn = col(room, '02 · 陈设（L 大件 / M 中件 / S 小件）')
c_light = col(room, '03 · 灯光与相机')

for ix in range(5):
    for iy in range(5):
        place(c_struct, '01', (ix * 5 - 10, iy * 5 - 10, 0))
W = 12.5 + T / 2  # wall centerline outside the 25x25 inner floor: inner faces at +-12.5
for i in range(5):
    v = -10 + i * 5
    place(c_struct, '02', (v, W, 0), 0)                         # north (inner face at y=+12.5)
    place(c_struct, '02', (v, -W, 0), 180)                      # south
    place(c_struct, '02', (-W, v, 0), 90)                       # west
    place(c_struct, '02', (W, v, 0), -90)                       # east
for sx in (-1, 1):
    for sy in (-1, 1):
        place(c_struct, '04', (sx * (W - T / 2), sy * (W - T / 2), 0), 0)

# south door: replace the centre south wall tile with a door wall
for ob in list(c_struct.objects):
    if ob.get('no') == '02' and abs(ob.location.x) < 0.01 and ob.location.y < 0:
        c_struct.objects.unlink(ob); D.objects.remove(ob, do_unlink=True)
place(c_struct, '03', (0, -W, 0), 180)
# (four full-height walls stay in scene 01; the review camera is steep enough to look inside)
# building interior walls: one partition behind the reception (north) to give depth, with opening at centre
# two sliding leaves on the south door: closed leaf parked outside-right, open leaf slid to the left
l_closed = place(c_struct, '05', (-1.1, -W - 0.12, 0.0), 180, name='门扇 A · 闭合（贴门外侧）')
l_closed['door_state'] = 'closed'
l_open = place(c_struct, '05', (-1.1 - 1.9, -W - 0.30, 0.0), 180, name='门扇 B · 推开 1.9 m')
l_open['door_state'] = 'open'

# --- props (L / M / S)
# L: curved reception desk against the north wall, facing into the hall
place(c_furn, '06', (0.0, 10.6, 0.0), 0)
# L: medicine shelf wall unit, west wall near reception
place(c_furn, '09', (-11.9, 5.2, 0.0), 90)
# M: waiting benches: two rows of three on the west half facing the desk
for row, y in enumerate((5.6, 2.2)):
    for k in range(3):
        place(c_furn, '07', (-7.4 + k * 2.05, y, 0.0), 0)
# M: two hospital beds in the east half (gurney row)
place(c_furn, '08', (8.2, 5.0, 0.0), 90)
place(c_furn, '08', (10.6, 5.0, 0.0), 90)
# S: ceiling lamps (4 rows) hanging at 5.0 m
for lx, ly in ((-5, 6), (5, 6), (-5, -5), (5, -5)):
    place(c_light, '10', (lx, ly, 5.0), 0)
# S: emergency lights on walls
place(c_light, '11', (-W + T / 2 + 0.02, -6.0, 3.0), 0) if False else None
emerg1 = place(c_furn, '11', (-12.49, -6.0, 3.0), 90)
emerg2 = place(c_furn, '11', (0.0, 12.49, 3.0), 180, name='11 红色应急灯 · 北墙')
# S: a couple of benches as single seats at east wall
place(c_furn, '07', (11.2, -6.5, 0.0), 90)
place(c_furn, '07', (9.1, -6.5, 0.0), 90)

# lights
add_light(c_light, 'Key · 顶光', 'AREA', (0, 0, 12.0), 2600, (0.84, 0.93, 1.0), 11, (0, 0, 0))
add_light(c_light, 'Fill · 西南冷补', 'AREA', (-8, -9, 8), 1000, (0.6, 0.8, 0.86), 6, (0, 0, 1.2))
add_light(c_light, 'Door · 门外走廊光', 'POINT', (0, -17.0, 2.8), 500, (0.72, 0.88, 0.94), 0.6)
for lx, ly in ((-5, 6), (5, 6), (-5, -5), (5, -5)):
    add_light(c_light, 'Tube', 'POINT', (lx, ly, 4.9), 160, (0.82, 0.96, 0.9), 0.35)
add_light(c_light, 'Emerg · 红光', 'POINT', (-11.8, -6.0, 3.0), 90, (1.0, 0.22, 0.16), 0.25)
world = D.worlds.new('Hospital'); world.use_nodes = True
bg = world.node_tree.nodes.get('Background')
bg.inputs[0].default_value = (0.02, 0.03, 0.035, 1); bg.inputs[1].default_value = 0.3
room.world = world
# cut-away review camera: south & east walls are shown half-cut ONLY via camera clipping? No — keep all four walls,
# camera looks in over the south-east corner with wall tops visible (walls remain complete in the file).
camera(c_light, 'Cam · 整房俯瞰', (10, -14, 66), (0, -0.5, 0.0), 35.0, room)

# ================================================================= scene 02: kit
kit = D.scenes.new('02 · 全部组件 | 01–11')
kit.render.engine = 'CYCLES'; kit.cycles.samples = 24
kit.render.resolution_x, kit.render.resolution_y = 1500, 1100
kit.render.image_settings.file_format = 'PNG'
kc = col(kit, '组件库 · 逐件可编辑')
positions = {'01': (-7.5, 0, 0), '02': (-5.5, 0, 0), '03': (-5.5, 2.2, 0), '04': (-2.2, 2.2, 0), '05': (-2.2, 0, 0),
             '06': (0.6, 2.2, 0), '09': (0.6, -2.2, 0), '07': (3.6, 2.6, 0), '08': (3.4, -0.6, 0), '10': (6.2, 2.4, 4.6), '11': (6.2, 0.6, 2.6)}
for meta in META:
    place(kc, meta[0], positions[meta[0]], 0, name=f'{meta[0]} · {meta[3]}')
kt_c = col(kit, '图册 · 相机与灯光')
add_light(kt_c, 'KitKey', 'AREA', (0, -8, 16), 3000, (0.92, 0.96, 1.0), 16, (0, 0, 1.0))
add_light(kt_c, 'KitFill', 'AREA', (10, 6, 9), 1200, (0.75, 0.86, 1.0), 9, (0, 0, 1.0))
kit.world = world
# fit kit camera to all kit meshes
xs = []; ys = []; zs = []
for o in kc.objects:
    if o.type == 'MESH':
        for c in o.bound_box:
            w = V(c) + o.location; xs.append(w.x); ys.append(w.y); zs.append(w.z)
cxs, cys, czs = (min(xs)+max(xs))/2, (min(ys)+max(ys))/2, (min(zs)+max(zs))/2
span = max(max(xs)-min(xs), max(ys)-min(ys)) * 1.45
camera(kt_c, 'KitCam', (cxs + 6, cys - 16, czs + 14), (cxs, cys, czs), span, kit)

# ================================================================= scene 03: door group
rail = D.scenes.new('03 · 门组试拼')
rail.render.engine = 'CYCLES'; rail.cycles.samples = 24
rail.render.resolution_x, rail.render.resolution_y = 1300, 950
rail.render.image_settings.file_format = 'PNG'
rc = col(rail, '门组 · 墙 + 闭合扇 / 开启扇')
# three door walls side by side: closed, open, and a second open at 60° swing for reference
for i, x in enumerate((-5.5, 0.0, 5.5)):
    place(rc, '03', (x, 0, 0), 0, name=f'门墙 {i + 1}')
    if i == 0:
        d = place(rc, '05', (x - 1.1, 0, 0), 0, name='门扇 · 闭合'); d['door_state'] = 'closed'
    elif i == 1:
        d = place(rc, '05', (x - 1.1 - 1.7, 0, 0), 0, name='门扇 · 平推开 1.7 m'); d['door_state'] = 'open'
    else:
        d = place(rc, '05', (x - 1.1, -0.12, 0), 0, name='门扇 · 向外旋开 70°', linked=False)
        # hinge at local origin (-1.1, +0.12) ; rotate around hinge: place at hinge then rotate
        d.location = (x - 1.1, 0.12, 0)
        d.data = d.data.copy()
        d.data.transform(__import__('mathutils').Matrix.Translation((1.1, 0, 0)))
        d.rotation_euler = (0, 0, radians(-70))
        d['door_state'] = 'open 70deg'
rt_c = col(rail, '灯光与相机')
add_light(rt_c, 'RailKey', 'AREA', (0, -8, 9), 1800, (0.92, 0.96, 1.0), 10, (0, 0, 2.0))
rail.world = world
camera(rt_c, 'RailCam', (0, -20, 12), (0, 0, 2.2), 19.0, rail)

for sc in (room, kit, rail):
    sc['level_id'] = 'expedition_02'
    sc['stage'] = 'S2 | hospital_3f_s2_v002 | art only'
    sc['review'] = '带色整房审阅 · 无运行逻辑 · 未导出'
    sc['runtime_integrated'] = False
room['asset_family'] = 'exp02_hospital_h129_study'
room['component_count'] = len(META)
room['wall_height_m'] = H
ctx.window.scene = room
DEST.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(DEST), compress=True)
print('SAVED', DEST, 'objects', len(D.objects), 'tris', sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in D.objects if o.type == 'MESH'))
