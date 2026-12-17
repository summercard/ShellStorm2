"""Expedition 02 · 破旧医院 3F 门诊层 · S2 带色整房（Blender 5.2, factory startup, art only）.
Invoke:
  blender --background --factory-startup --disable-autoexec --python-exit-code 25 \
    --python scripts/blender/exp02_s2/build.py -- <job_dir> <out.blend>
Reads <job>/windows.json + <job>/source/albedo.png; writes one editable .blend with:
  scene '01 · 3F 门诊 · 整房'  — 25×25m 通用房（5×5 地砖、12.9m 墙、门墙、L 角、活动门扇、全部陈设）
  scene '02 · 全部组件 | 01–18' — 每件独立可编辑组件按编号排列
  scene '03 · 门组试拼'        — 门墙 + 两扇活动门扇开闭对照
"""
import sys, json, math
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
H = 12.9          # new common wall height
T = 0.30          # wall thickness
GRID = 5.0
DOOR_W, DOOR_CLEAR, LINTEL_BOTTOM = 2.2, 2.5, 2.8
FLOOR_T = 0.30

ctx = bpy.context
D = bpy.data
for o in list(D.objects):
    D.objects.remove(o, do_unlink=True)
for c in list(D.collections):
    D.collections.remove(c)
for m in list(D.materials):
    D.materials.remove(m)
ctx.preferences.filepaths.save_version = 0

room = ctx.scene
room.name = '01 · 3F 门诊 · 整房'
room.unit_settings.system = 'METRIC'
room.unit_settings.scale_length = 1.0
room.render.engine = 'CYCLES'
room.cycles.samples = 24
room.cycles.use_denoising = True
room.render.resolution_x, room.render.resolution_y = 1280, 960
room.render.image_settings.file_format = 'PNG'
room.view_settings.view_transform = 'AgX'

tex = D.images.load(str(JOB / 'source/albedo.png'), check_existing=False)
tex.colorspace_settings.name = 'sRGB'
tex.name = 'albedo.png'
tex.pack()
tex.filepath_raw = '//albedo.png'

mats = {}
def surface(style):
    if style in mats:
        return mats[style]
    rough, metal, emis = {'Satin': (0.6, 0.0, 0.0), 'Metal': (0.38, 0.75, 0.0), 'Soft': (0.82, 0.0, 0.0),
                          'Enamel': (0.25, 0.1, 0.0), 'Glow': (0.4, 0.0, 2.2), 'Blob': (0.5, 0.0, 0.0)}[style]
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

STYLE = {}
def uv_rect(key):
    x, y, w, h = atlas[key]['area']
    return x / 2048.0, y / 2048.0, (x + w) / 2048.0, (y + h) / 2048.0

class Piece:
    """Editable mesh builder. All faces sample one atlas cell (AtlasUV layer)."""
    def __init__(self, name):
        self.name = name
        self.v, self.f, self.uvk, self.uvs, self.sty = [], [], [], [], []

    def box(self, c, size, key, style='Satin', faces=None, rot=None, uv_override=None):
        cx, cy, cz = c; a, b, d = size[0] / 2, size[1] / 2, size[2] / 2
        loc = [(-a, -b, -d), (a, -b, -d), (a, b, -d), (-a, b, -d), (-a, -b, d), (a, -b, d), (a, b, d), (-a, b, d)]
        if rot:
            e = Euler(tuple(radians(x) for x in rot)).to_matrix()
            loc = [tuple(e @ V(p)) for p in loc]
        loc = [(p[0] + cx, p[1] + cy, p[2] + cz) for p in loc]
        fs = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        base = len(self.v)
        self.v.extend(loc)
        for i, f in enumerate(fs):
            k = (faces or {}).get(i, key)
            st = (faces or {}).get(('style', i), style)
            self.f.append(tuple(base + j for j in f))
            self.uvk.append(k)
            self.sty.append(st)
            self.uvs.append(uv_override or [(0, 0), (1, 0), (1, 1), (0, 1)])

    def mesh(self, collection, label=None, origin=(0, 0, 0)):
        me = D.meshes.new(self.name)
        me.from_pydata(self.v, [], self.f)
        me.update()
        layer = me.uv_layers.new(name='AtlasUV')
        for poly, k, quad in zip(me.polygons, self.uvk, self.uvs):
            u0, v0, u1, v1 = uv_rect(k)
            # loops in same order as face tuple
            for li, (u, v) in zip(poly.loop_indices, quad):
                layer.data[li].uv = (u0 + (u1 - u0) * u, 1.0 - (v0 + (v1 - v0) * v))
            st = self.sty[me.polygons.index(poly) if hasattr(me.polygons, 'index') else 0]
        # materials per style (append slots)
        styles = []
        for st in self.sty:
            if st not in styles:
                styles.append(st)
        for st in styles:
            me.materials.append(surface(st))
        for poly, st in zip(me.polygons, self.sty):
            poly.material_index = styles.index(st)
        ob = D.objects.new(label or self.name, me)
        collection.objects.link(ob)
        ob.location = origin
        return ob

def new_collection(scene, name, parent=None):
    c = D.collections.new(name)
    (parent or scene.collection).children.link(c)
    return c

# ------------------------------------------------------------------ components
COMP = {}

def make_floor():
    p = Piece('C01 floor_5m')
    p.box((0, 0, -FLOOR_T / 2), (GRID, GRID, FLOOR_T), 'floor', 'Satin',
          faces={0: 'floor', 1: 'floor', 2: 'rib', 3: 'rib', 4: 'rib', 5: 'rib'})
    return p

def make_wall_standard():
    p = Piece('C02 wall_standard_5m')
    # three stacked segments (lower 4.81 / middle 4.84 / upper 3.25) with wall_L / wall_M / wall_U on both faces
    h1, h2, h3 = H * 573 / 1536, H * (1149 - 573) / 1536, H * (1536 - 1149) / 1536
    z = 0.0
    for hh, k in ((h1, 'wall_L'), (h2, 'wall_M'), (h3, 'wall_U')):
        p.box((0, 0, z + hh / 2), (GRID, T, hh), k, 'Satin', faces={0: 'rib', 1: 'rib', 2: k, 3: k, 4: 'rib', 5: 'rib'})
        z += hh
    return p

def make_wall_door():
    p = Piece('C03 wall_door_5m')
    # left/right piers 1.4 wide, opening 2.2 wide x 2.5 high from z=0; lintel from 2.5 up to 12.9 with frame band at 2.5..2.8
    pier = (GRID - DOOR_W) / 2
    for s in (-1, 1):
        x = s * (DOOR_W / 2 + pier / 2)
        p.box((x, 0, LINTEL_BOTTOM / 2), (pier, T, LINTEL_BOTTOM), 'wall_L', 'Satin', faces={2: 'wall_L', 3: 'wall_L', 0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
        p.box((x, 0, (LINTEL_BOTTOM + H) / 2), (pier, T, H - LINTEL_BOTTOM), 'wall_M', 'Satin', faces={2: 'wall_M', 3: 'wall_M', 0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
    p.box((0, 0, (DOOR_CLEAR + LINTEL_BOTTOM) / 2), (DOOR_W, T, LINTEL_BOTTOM - DOOR_CLEAR), 'rib', 'Satin')
    p.box((0, 0, (LINTEL_BOTTOM + H) / 2), (DOOR_W, T, H - LINTEL_BOTTOM), 'wall_U', 'Satin', faces={2: 'wall_U', 3: 'wall_U', 0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
    return p

def make_corner():
    p = Piece('C04 corner_L_5m')
    # square corner post 0.3 x 0.3 full height; corner root at (0,0), arms +X and +Y each 5m are handled by adjacent walls
    p.box((T / 2, T / 2, H / 2), (T, T, H), 'rib', 'Satin')
    return p

def make_door_leaf():
    p = Piece('C05 door_leaf')
    p.box((0, 0, 2.492 / 2), (DOOR_W, 0.18, 2.492), 'door_face', 'Enamel',
          faces={0: 'door_face', 1: 'door_face', 2: 'rib', 3: 'rib', 4: 'rib', 5: 'rib'})
    return p

def make_reception():
    p = Piece('C06 reception_desk')
    p.box((0, 0, 0.45), (2.6, 0.7, 0.9), 'reed', 'Satin', faces={1: 'counter_top', 2: 'reed', 3: 'reed', 4: 'reed', 5: 'reed'})
    p.box((0, -0.3, 1.0), (2.7, 0.12, 0.06), 'reed', 'Satin')
    p.box((-0.8, 0.45, 0.28), (0.45, 0.45, 0.56), 'reed', 'Satin')  # back shelf
    p.box((0.6, 0.05, 1.12), (0.42, 0.34, 0.28), 'screen', 'Blob', faces={2: 'screen', 3: 'screen'})  # monitor
    p.box((0.6, 0.05, 0.97), (0.12, 0.1, 0.12), 'dark', 'Satin')
    return p

def make_bench():
    p = Piece('C07 waiting_bench')
    p.box((0, 0, 0.46), (1.9, 0.55, 0.08), 'bench', 'Soft')
    p.box((0, 0.24, 0.75), (1.9, 0.07, 0.46), 'bench', 'Soft')
    for x in (-0.88, 0, 0.88):
        p.box((x, 0.02, 0.22), (0.06, 0.5, 0.44), 'steel_brushed', 'Metal')
    p.box((0, 0.02, 0.02), (1.8, 0.08, 0.04), 'dark', 'Satin')
    return p

def make_gurney():
    p = Piece('C08 gurney')
    p.box((0, 0, 0.62), (1.95, 0.72, 0.12), 'gurney', 'Soft')
    p.box((0, 0.3, 0.76), (1.9, 0.1, 0.16), 'gurney', 'Soft')
    for x in (-0.85, 0.85):
        for y in (-0.28, 0.28):
            p.box((x, y, 0.24), (0.05, 0.05, 0.48), 'iv_stand', 'Metal')
        p.box((x, 0, 0.11), (0.05, 0.56, 0.04), 'iv_stand', 'Metal')
        p.box((x, -0.36, 0.11), (0.08, 0.06, 0.06), 'tire_rubber', 'Satin')
        p.box((x, 0.36, 0.11), (0.08, 0.06, 0.06), 'tire_rubber', 'Satin')
    p.box((0.98, 0, 0.9), (0.04, 0.6, 0.04), 'iv_stand', 'Metal')
    return p

def make_cart():
    p = Piece('C09 medical_cart')
    p.box((0, 0, 0.42), (0.72, 0.46, 0.62), 'cart', 'Enamel')
    p.box((0, 0, 0.76), (0.76, 0.5, 0.05), 'steel_brushed', 'Metal')
    p.box((0, -0.25, 0.9), (0.7, 0.04, 0.04), 'iv_stand', 'Metal')
    for x in (-0.3, 0.3):
        for y in (-0.18, 0.18):
            p.box((x, y, 0.06), (0.09, 0.09, 0.12), 'tire_rubber', 'Satin')
    return p

def make_cabinet():
    p = Piece('C10 medicine_cabinet')
    p.box((0, 0, 0.95), (1.2, 0.45, 1.9), 'cab_metal', 'Enamel', faces={1: 'counter_top', 2: 'cab_metal', 3: 'cab_metal', 4: 'cabinet', 5: 'cabinet'})
    p.box((0, -0.235, 1.45), (1.0, 0.03, 0.06), 'steel_brushed', 'Metal')
    return p

def make_locker():
    p = Piece('C11 locker')
    p.box((0, 0, 0.9), (0.9, 0.5, 1.8), 'locker', 'Satin', faces={1: 'dark', 2: 'locker_side', 3: 'locker_side', 4: 'locker', 5: 'locker'})
    return p

def make_sign():
    p = Piece('C12 wall_sign')
    p.box((0, 0, 0), (1.2, 0.06, 0.8), 'sign_board', 'Satin', faces={0: 'sign_board', 1: 'sign_board'})
    return p

def make_iv():
    p = Piece('C13 iv_stand')
    for a in (0, 120, 240):
        p.box((0.16 * cos(radians(a)), 0.16 * sin(radians(a)), 0.04), (0.3, 0.04, 0.04), 'iv_stand', 'Metal', rot=(0, 0, a))
    p.box((0, 0, 0.95), (0.035, 0.035, 1.75), 'iv_stand', 'Metal')
    p.box((0, 0, 1.83), (0.36, 0.03, 0.03), 'iv_stand', 'Metal')
    return p

def make_lamp():
    p = Piece('C14 ceiling_lamp')
    p.box((0, 0, 0.04), (1.3, 0.16, 0.08), 'white_panel', 'Enamel')
    p.box((0, 0, 0.0), (1.2, 0.1, 0.03), 'warm_lamp', 'Glow')
    return p

def make_panel():
    p = Piece('C15 power_box')
    p.box((0, 0, 0), (0.5, 0.14, 0.7), 'cabinet', 'Enamel', faces={1: 'cabinet'})
    p.box((0.12, -0.08, 0.1), (0.07, 0.02, 0.07), 'red_lamp', 'Glow')
    return p

def make_shelf():
    p = Piece('C16 shelf')
    p.box((0, 0, 0.9), (1.0, 0.4, 1.8), 'pill_bottles', 'Satin', faces={2: 'cab_metal', 3: 'cab_metal', 4: 'cab_metal', 5: 'cab_metal'})
    return p

def make_curtain():
    p = Piece('C17 privacy_curtain')
    p.box((0, 0, 1.4), (1.4, 0.04, 2.0), 'curtain', 'Soft')
    p.box((0, 0, 2.44), (1.6, 0.03, 0.03), 'steel_brushed', 'Metal')
    return p

def make_bin():
    p = Piece('C18 waste_bin')
    p.box((0, 0, 0.25), (0.36, 0.36, 0.5), 'blue_panel', 'Enamel', faces={1: 'dark'})
    return p

BUILDERS = [make_floor, make_wall_standard, make_wall_door, make_corner, make_door_leaf, make_reception,
            make_bench, make_gurney, make_cart, make_cabinet, make_locker, make_sign, make_iv, make_lamp,
            make_panel, make_shelf, make_curtain, make_bin]
META = [
 ('01', 'floor_5m', 'ENV-EXP02-HOSP-FLOOR-5M', '5m 地砖 5×5×0.30', 'floor'),
 ('02', 'wall_standard_5m', 'ENV-EXP02-HOSP-WALL-5M', '通用直墙 5×0.30×12.9', 'wall'),
 ('03', 'wall_door_5m', 'ENV-EXP02-HOSP-WALL-DOOR-5M', '门墙 5×0.30×12.9 门洞 2.2×2.5', 'wall'),
 ('04', 'corner_l_5m', 'ENV-EXP02-HOSP-CORNER-L-5M', 'L 转角柱 0.3×0.3×12.9', 'wall'),
 ('05', 'door_leaf', 'ENV-EXP02-HOSP-DOOR-LEAF', '活动门扇 2.2×0.18×2.492', 'door'),
 ('06', 'reception_desk', 'ENV-EXP02-HOSP-RECEPTION', '导诊台', 'decor'),
 ('07', 'waiting_bench', 'ENV-EXP02-HOSP-BENCH', '候诊长椅', 'decor'),
 ('08', 'gurney', 'ENV-EXP02-HOSP-GURNEY', '推床', 'decor'),
 ('09', 'medical_cart', 'ENV-EXP02-HOSP-CART', '医疗推车', 'decor'),
 ('10', 'medicine_cabinet', 'ENV-EXP02-HOSP-CABINET', '药柜', 'decor'),
 ('11', 'locker', 'ENV-EXP02-HOSP-LOCKER', '更衣柜', 'decor'),
 ('12', 'wall_sign', 'ENV-EXP02-HOSP-SIGN', '科室牌/导诊牌', 'decor'),
 ('13', 'iv_stand', 'ENV-EXP02-HOSP-IV', '输液架', 'decor'),
 ('14', 'ceiling_lamp', 'ENV-EXP02-HOSP-LAMP', '日光灯管', 'lighting'),
 ('15', 'power_box', 'ENV-EXP02-HOSP-PANEL', '配电箱', 'decor'),
 ('16', 'shelf', 'ENV-EXP02-HOSP-SHELF', '药品架', 'decor'),
 ('17', 'privacy_curtain', 'ENV-EXP02-HOSP-CURTAIN', '隔帘', 'decor'),
 ('18', 'waste_bin', 'ENV-EXP02-HOSP-BIN', '垃圾桶', 'decor'),
]

# --- build component kit mesh data (each as its own Mesh datablock)
KIT = {}
for fn, (no, slug, aid, zh, fam) in zip(BUILDERS, META):
    piece = fn()
    me = D.meshes.new(f'{no} {slug}')
    me.from_pydata(piece.v, [], piece.f)
    me.update()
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
    KIT[no] = (me, META[int(no) - 1])

def place(coll, no, loc, rot_z_deg=0.0, name=None, linked=True):
    me, meta = KIT[no]
    ob = D.objects.new(name or f'{no} {meta[3]}', me if linked else me.copy())
    coll.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (0, 0, radians(rot_z_deg))
    ob['no'] = no
    ob['slug'] = meta[1]
    ob['asset_id'] = meta[2]
    ob['zh'] = meta[3]
    ob['family'] = meta[4]
    ob['stage'] = 'S2 review only'
    ob['runtime_integrated'] = False
    return ob

# ------------------------------------------------------------------ scene 01: room 25 x 25 (5x5 tiles)
c_struct = new_collection(room, '01 · 结构 / 地砖·直墙·门墙·门扇')
c_furn = new_collection(room, '02 · 陈设（导诊 / 候诊 / 诊疗）')
c_light = new_collection(room, '03 · 灯光与相机')

for ix in range(5):
    for iy in range(5):
        place(c_struct, '01', (ix * 5 - 10, iy * 5 - 10, 0))
# walls: perimeter at x/y = ±12.5 (wall centerline), thickness 0.3
W = 12.5
for i in range(5):
    x = -10 + i * 5
    # north wall (y = +W), wall face faces -Y (room is toward -Y from north wall? room spans +-12.5)
    place(c_struct, '02', (x, W, 0), 0)              # north
    if i == 2:
        place(c_struct, '03', (x, -W, 0), 0)         # south door wall (center slot)
    else:
        place(c_struct, '02', (x, -W, 0), 180)       # south
    place(c_struct, '02', (-W, -10 + i * 5, 0), 90)   # west
    place(c_struct, '02', (W, -10 + i * 5, 0), -90)   # east
for sx in (-1, 1):
    for sy in (-1, 1):
        place(c_struct, '04', (sx * W + (T / 2 if sx < 0 else -T / 2) - sx * T / 2 + sx * T / 2, sy * W, 0), 0)
# door leaf south center, opened outward 75 deg (hinge at left jamb x=-1.1, y=-12.5)
door = place(c_struct, '05', (-1.1, -W, 0), 0)
door.data = door.data.copy() if False else door.data
door.rotation_euler = (0, 0, radians(75))
door.location = (-1.1 - 1.1 * cos(radians(75)), -W - 1.1 * sin(radians(75)), 0)
door['door_state'] = 'open 75deg'

# furniture along walls
place(c_furn, '06', (0, 10.6, 0), 180)            # reception against north wall facing room
place(c_furn, '12', (0, W - 0.05, 2.4), 180)       # sign on north wall above reception
place(c_furn, '07', (-8.4, 8.4, 0), 180)
place(c_furn, '07', (-6.3, 8.4, 0), 180)
place(c_furn, '07', (7.4, 8.4, 0), 180)
place(c_furn, '07', (9.5, 8.4, 0), 180)
place(c_furn, '08', (8.8, -2.5, 0), 90)
place(c_furn, '13', (7.6, -2.5, 0), 0)
place(c_furn, '17', (5.2, -7.6, 0), 90)
place(c_furn, '17', (9.9, -7.6, 0), 90)
place(c_furn, '09', (-8.8, -6.4, 0), 90)
place(c_furn, '10', (-11.6, 3.0, 0), 90)
place(c_furn, '16', (-11.6, 1.4, 0), 90)
place(c_furn, '11', (11.6, 5.2, 0), -90)
place(c_furn, '15', (11.6, 9.4, 0), -90)
place(c_furn, '18', (4.2, -11.6, 0), 0)
place(c_furn, '18', (10.3, 10.8, 0), 0)
for lx, ly in ((-5, 5), (5, 5), (-5, -5), (5, -5)):
    place(c_light, '14', (lx, ly, 5.2), 0)

def add_light(coll, name, kind, loc, energy, color, size=1.0, target=None):
    d = D.lights.new(name, kind)
    d.energy = energy; d.color = color
    if kind == 'AREA':
        d.size = size
    else:
        d.shadow_soft_size = size
    o = D.objects.new(name, d)
    coll.objects.link(o)
    o.location = loc
    if target:
        o.rotation_euler = (V(target) - V(loc)).to_track_quat('-Z', 'Y').to_euler()
    return o

add_light(c_light, 'Key · 顶光', 'AREA', (0, 0, 11.5), 2200, (0.86, 0.93, 1.0), 10, (0, 0, 0))
add_light(c_light, 'Fill · 冷补光', 'AREA', (-6, -8, 8), 900, (0.62, 0.8, 0.86), 7, (0, 0, 1.5))
add_light(c_light, 'Door · 门外走廊光', 'POINT', (0, -15.5, 2.6), 380, (0.7, 0.86, 0.92), 0.6)
for lx, ly in ((-5, 5), (5, 5), (-5, -5), (5, -5)):
    add_light(c_light, 'Tube', 'POINT', (lx, ly, 5.05), 90, (0.82, 0.95, 0.9), 0.3)

# review camera: cut-away view — south & east walls are hidden from the camera layer only in scene 01
# (walls remain in the blend; the S2 review looks into the room). Camera sits above the open corner.
cam_d = D.cameras.new('Cam · 整房轴测')
cam_d.type = 'ORTHO'; cam_d.ortho_scale = 33.0
cam = D.objects.new('Cam · 整房轴测', cam_d)
c_light.objects.link(cam)
cam.location = (20, -24, 30)
cam.rotation_euler = (V((0, 0.5, 1.0)) - V(cam.location)).to_track_quat('-Z', 'Y').to_euler()
room.camera = cam
# cut-away: move south/east wall objects to a '剖切' collection excluded from the room view layer
c_cut = new_collection(room, '04 · 外壳剖切（仅审阅隐藏，不删除）')
for ob in list(c_struct.objects):
    if ob.name.startswith('02') or ob.name.startswith('03') or ob.name.startswith('04'):
        p = ob.location
        if p.y <= -11.0 or p.x >= 11.0:
            if not (ob.name.startswith('05')):
                c_struct.objects.unlink(ob); c_cut.objects.link(ob)
c_cut.hide_render = True
world = D.worlds.new('Hospital'); room.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get('Background')
bg.inputs[0].default_value = (0.02, 0.03, 0.035, 1)
bg.inputs[1].default_value = 0.35

# ------------------------------------------------------------------ scene 02: component kit
kit = D.scenes.new('02 · 全部组件 | 01–18')
kit.render.engine = 'CYCLES'; kit.cycles.samples = 16
kit.render.resolution_x, kit.render.resolution_y = 1400, 1000
kc = new_collection(kit, '组件库 · 逐件可编辑')
for idx, (fn, meta) in enumerate(zip(BUILDERS, META)):
    col = idx // 6; row = idx % 6
    place(kc, meta[0], (col * 4.2, -row * 4.2, 0), 0, name=f"{meta[0]} · {meta[3]}")
kt = D.objects.new('KitCam', (lambda d: (setattr(d, 'type', 'ORTHO'), setattr(d, 'ortho_scale', 27.0), d)[2])(D.cameras.new('KitCam')))
kc.objects.link(kt)
kt.location = (22, -24, 22)
kt.rotation_euler = (V((4.2, -10.5, 1.0)) - V(kt.location)).to_track_quat('-Z', 'Y').to_euler()
kit.camera = kt
kit.world = world
kl = D.lights.new('KitKey', 'AREA'); kl.energy = 2600; kl.size = 14; kl.color = (0.9, 0.95, 1.0)
klo = D.objects.new('KitKey', kl); kc.objects.link(klo); klo.location = (8, -12, 16)
klo.rotation_euler = (V((4.2, -10.5, 0.5)) - V(klo.location)).to_track_quat('-Z', 'Y').to_euler()

# ------------------------------------------------------------------ scene 03: door test
rail = D.scenes.new('03 · 门组试拼')
rail.render.engine = 'CYCLES'; rail.cycles.samples = 16
rail.render.resolution_x, rail.render.resolution_y = 1200, 900
rc = new_collection(rail, '门组 · 墙 + 两扇开闭')
place(rc, '03', (0, 0, 0), 0)
d1 = place(rc, '05', (-1.1, 0, 0), 0, name='门扇 A · 关闭', linked=False)
d2 = place(rc, '05', (-1.1 + 2.2 * 0.7, 0.6, 0), 0, name='门扇 B · 开启 70°', linked=False)
d2.rotation_euler = (0, 0, radians(70))
rt = D.objects.new('RailCam', (lambda d: (setattr(d, 'type', 'ORTHO'), setattr(d, 'ortho_scale', 9.0), d)[2])(D.cameras.new('RailCam')))
rc.objects.link(rt)
rt.location = (6, -12, 7)
rt.rotation_euler = (V((0, 0, 2.0)) - V(rt.location)).to_track_quat('-Z', 'Y').to_euler()
rail.camera = rt
rail.world = world
rl = D.lights.new('RailKey', 'AREA'); rl.energy = 1400; rl.size = 8; rl.color = (0.9, 0.95, 1.0)
rlo = D.objects.new('RailKey', rl); rc.objects.link(rlo); rlo.location = (3, -7, 8)
rlo.rotation_euler = (V((0, 0, 2.0)) - V(rlo.location)).to_track_quat('-Z', 'Y').to_euler()

room['level_id'] = 'expedition_02'
room['stage'] = 'S2 | hospital_3f_s2_v001 | art only'
room['review'] = '带色整房审阅 · 无运行逻辑 · 未导出'
room['runtime_integrated'] = False
room['asset_family'] = 'exp02_hospital_h129_study'
room['component_count'] = len(META)
ctx.window.scene = room
DEST.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(DEST), compress=True)
print('SAVED', DEST, 'objects', len(D.objects), 'tris', sum(len(o.data.polygons) for o in D.objects if o.type == 'MESH'))
