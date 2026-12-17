"""Expedition 02 · 破旧医院 3F 门诊层 · S2 v005 (Blender 5.2 factory startup, art only).
Invoke: blender --background --factory-startup --disable-autoexec --python-exit-code 25 \
  --python scripts/blender/exp02_s2/build_v005.py -- <job_dir> <out.blend>
v005 = full redo driven by the three-view sheets:
  06 reception desk -> RECTANGULAR glass-enclosed triage booth (from user reference image 2)
  07..11 re-proportioned and re-detailed from their Nano Banana 3 turnarounds
Single texture: source/albedo.png (regenerated 36-swatch sheet, composed by compose_atlas_v005.py).
"""
import sys, json
from pathlib import Path
from math import radians, cos, sin, pi
import bpy
from mathutils import Vector as V, Euler, Matrix

args = sys.argv[sys.argv.index('--') + 1:]
JOB = Path(args[0]).resolve()
DEST = Path(args[1]).resolve()
if DEST.exists():
    raise RuntimeError('destination exists: ' + str(DEST))

atlas = json.loads((JOB / 'windows.json').read_text(encoding='utf-8'))
H, T, GRID = 12.9, 0.30, 5.0
DOOR_W, DOOR_CLEAR, LINTEL = 2.2, 2.5, 2.8
FLOOR_T = 0.30
ATLAS_PX = 2048.0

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

MAT = D.materials.new('02 / Atlas (albedo)')
MAT.use_nodes = True
nt = MAT.node_tree
bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
timg = nt.nodes.new('ShaderNodeTexImage'); timg.image = tex; timg.extension = 'EXTEND'; timg.interpolation = 'Linear'
uvn = nt.nodes.new('ShaderNodeUVMap'); uvn.uv_map = 'AtlasUV'
nt.links.new(uvn.outputs['UV'], timg.inputs['Vector'])
nt.links.new(timg.outputs['Color'], bsdf.inputs['Base Color'])
bsdf.inputs['Roughness'].default_value = 0.72
bsdf.inputs['Metallic'].default_value = 0.0

GLASS = D.materials.new('02 / Glass (albedo, alpha)')
GLASS.use_nodes = True
g = GLASS.node_tree
gb = next(n for n in g.nodes if n.type == 'BSDF_PRINCIPLED')
gt = g.nodes.new('ShaderNodeTexImage'); gt.image = tex; gt.extension = 'EXTEND'
gu = g.nodes.new('ShaderNodeUVMap'); gu.uv_map = 'AtlasUV'
g.links.new(gu.outputs['UV'], gt.inputs['Vector'])
g.links.new(gt.outputs['Color'], gb.inputs['Base Color'])
mult = g.nodes.new('ShaderNodeMath'); mult.operation = 'MULTIPLY'; mult.inputs[1].default_value = 0.34
g.links.new(gt.outputs['Alpha'], mult.inputs[0])
g.links.new(mult.outputs['Value'], gb.inputs['Alpha'])
gb.inputs['Roughness'].default_value = 0.12
try:
    GLASS.surface_render_method = 'BLENDED'
    GLASS.use_transparent_shadow = True
except Exception:
    pass

def uv_from_texel(px, py):
    """top-left pixel origin -> Blender (u, v) with bottom-left origin; pixel centres."""
    return (px / ATLAS_PX, 1.0 - py / ATLAS_PX)

ALIAS = {
    'plinth': 'dark', 'laminate': 'reed', 'shelf_back': 'cab_metal', 'shelf_frame': 'steel',
    'shelf_board': 'steel_brushed', 'amber_bottle': 'pipe_rust', 'cap_white': 'white_panel',
    'carton': 'white_panel', 'carton_blue': 'gurney', 'tin': 'steel_brushed', 'tin_blue': 'tile_blue',
    'carton_open': 'dark', 'carton_brown': 'reed', 'radio': 'gunmetal', 'counter_body': 'reed',
    'drawer_front': 'cabinet', 'door_front': 'cabinet', 'upper_cab': 'white_panel',
    'upper_back': 'cab_metal', 'upper_body': 'white_panel', 'upper_door': 'cabinet',
    'steel_frame': 'steel', 'curtain_teal': 'curtain', 'brass_hinge': 'amber',
    'screen_frame': 'steel_brushed',
    'bed_frame': 'iv_stand', 'bed_panel': 'white_panel', 'bed_sheet': 'mattress', 'blanket_teal': 'blue_panel',
}

def face_uv(key, s, t, var=0, sub=None):
    """s in [0,1] left->right, t in [0,1] bottom->top of the face; sub=(s0,s1,t0,t1) in swatch space."""
    key = ALIAS.get(key, key)
    x, y, w, h = atlas[key]['area']
    s0, s1, t0, t1 = sub if sub else (0.0, 1.0, 0.0, 1.0)
    ss = s0 + (s1 - s0) * s
    tt = t0 + (t1 - t0) * t
    if var & 1:
        ss = s0 + s1 - ss
    if var & 2:
        tt = t0 + t1 - tt
    px = x + (w - 1) * ss
    py_img = y + (h - 1) * (1.0 - tt)
    return uv_from_texel(px, py_img)

class Piece:
    def __init__(self, name):
        self.name = name
        self.v, self.f, self.uvk, self.uvs, self.sty = [], [], [], [], []
        self.uvt = []  # explicit per-loop (u, v) lists or None for auto

    def _quad(self, pts, key, style='Atlas', var=0, sub=None, tiles=None, auto=True):
        base = len(self.v); self.v.extend(pts)
        nx, ny = tiles if tiles else (1, 1)
        bl, br, tr, tl = [V(p) for p in pts]
        if auto:
            for i in range(nx):
                for j in range(ny):
                    u0, u1 = i / nx, (i + 1) / nx
                    v0, v1 = j / ny, (j + 1) / ny
                    def P(u, v):
                        return (bl * (1 - u) + br * u) * (1 - v) + (tl * (1 - u) + tr * u) * v
                    self.f.append((base, base, base, base))  # placeholder replaced below
                    self.f[-1] = None
                    # grid quads need their own vertices: append 4 verts
                    b2 = len(self.v)
                    self.v.extend([tuple(P(u0, v0)), tuple(P(u1, v0)), tuple(P(u1, v1)), tuple(P(u0, v1))])
                    self.f[-1] = (b2, b2 + 1, b2 + 2, b2 + 3)
                    self.uvk.append(key); self.sty.append(style); self.uvt.append(None)
                    self.uvs.append([face_uv(key, u0, v0, var, sub), face_uv(key, u1, v0, var, sub),
                                     face_uv(key, u1, v1, var, sub), face_uv(key, u0, v1, var, sub)])

    def box(self, c, size, key, style='Atlas', faces=None, rot=None, tiles=None, skip=(), var=0):
        cx, cy, cz = c; a, b, d = size[0] / 2, size[1] / 2, size[2] / 2
        loc = [(-a, -b, -d), (a, -b, -d), (a, b, -d), (-a, b, -d), (-a, -b, d), (a, -b, d), (a, b, d), (-a, b, d)]
        if rot:
            e = Euler(tuple(radians(x) for x in rot)).to_matrix()
            loc = [tuple(e @ V(p)) for p in loc]
        loc = [(p[0] + cx, p[1] + cy, p[2] + cz) for p in loc]
        fs = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        for i, f in enumerate(fs):
            if i in skip:
                continue
            spec = (faces or {}).get(i, None)
            if spec is None:
                k, st, tl, vr = key, style, None, var
            elif isinstance(spec, str):
                k, st, tl, vr = spec, style, None, var
            else:
                k = spec[0]; vr = spec[1] if len(spec) > 1 and spec[1] is not None else var
                tl = spec[2] if len(spec) > 2 else None
                st = spec[3] if len(spec) > 3 else style
            quads = [[loc[j] for j in f]] if not tl else None
            if quads:
                self._quad(quads[0], k, st, vr, None, None)
                self.uvs[-1] = [face_uv(k, 0, 0, vr), face_uv(k, 1, 0, vr), face_uv(k, 1, 1, vr), face_uv(k, 0, 1, vr)]
                # _quad appended 4 verts itself; original box vertex block unused -> harmless
            else:
                self._quad([loc[j] for j in f], k, st, vr, None, tl)

    def cyl(self, c, r, h, key, style='Atlas', n=12, r2=None, rot=None, caps=True, cap_key=None, cap_style=None, smooth=False):
        cx, cy, cz = c; r2 = r if r2 is None else r2
        vs = []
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
            self.f.append((base + 2 * i, base + 2 * j, base + 2 * j + 1, base + 2 * i + 1))
            self.uvk.append(key); self.sty.append(style); self.uvt.append(None)
            u0, u1 = i / n, (i + 1) / n
            self.uvs.append([face_uv(key, u0, 0, 0, (0.1, 0.9, 0.0, 0.5)), face_uv(key, u1, 0, 0, (0.1, 0.9, 0.0, 0.5)),
                             face_uv(key, u1, 1, 0, (0.1, 0.9, 0.5, 1.0)), face_uv(key, u0, 1, 0, (0.1, 0.9, 0.5, 1.0))])
        if caps:
            ck = cap_key or key; cs = cap_style or style
            for rng in (range(1, n), range(n - 1, -1, -1)):
                self.f.append(tuple(base + 2 * i for i in rng)); self.uvk.append(ck); self.sty.append(cs); self.uvt.append(None)
                self.uvs.append([face_uv(ck, 0.5 + 0.45 * cos(2 * pi * i / n), 0.5 + 0.45 * sin(2 * pi * i / n)) for i in rng])

    def frame_ring(self, x0, x1, y0, y1, z0, z1, w, key, style='Atlas'):
        """four slim beams forming a horizontal ring (no top/bottom)"""
        zc = (z0 + z1) / 2; hh = z1 - z0
        self.box(((x0 + x1) / 2, y0 + w / 2, zc), (x1 - x0, w, hh), key, style)
        self.box(((x0 + x1) / 2, y1 - w / 2, zc), (x1 - x0, w, hh), key, style)
        self.box((x0 + w / 2, (y0 + y1) / 2, zc), (w, y1 - y0 - 2 * w, hh), key, style)
        self.box((x1 - w / 2, (y0 + y1) / 2, zc), (w, y1 - y0 - 2 * w, hh), key, style)


# ---------------------------------------------------------------- components 01-05 (structure)
def c01_floor():
    p = Piece('floor')
    p.box((0, 0, -FLOOR_T / 2), (GRID, GRID, FLOOR_T), 'floor', faces={2: 'rib', 3: 'rib', 4: 'rib', 5: 'rib'})
    return p

def c02_wall():
    p = Piece('wall_standard')
    h1, h2, h3 = H * 573 / 1536, H * (1149 - 573) / 1536, H * (1536 - 1149) / 1536
    z = 0.0
    for hh, k in ((h1, 'wall_L'), (h2, 'wall_M'), (h3, 'wall_U')):
        p.box((0, 0, z + hh / 2), (GRID, T, hh), k, faces={0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
        z += hh
    return p

def c03_wall_door():
    p = Piece('wall_door')
    pier = (GRID - DOOR_W) / 2
    for s in (-1, 1):
        x = s * (DOOR_W / 2 + pier / 2)
        p.box((x, 0, LINTEL / 2), (pier, T, LINTEL), 'wall_L', faces={0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
        p.box((x, 0, (LINTEL + H) / 2), (pier, T, H - LINTEL), 'wall_M', faces={0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
    p.box((0, 0, (DOOR_CLEAR + LINTEL) / 2), (DOOR_W, T, LINTEL - DOOR_CLEAR), 'rib')
    p.box((0, 0, (LINTEL + H) / 2), (DOOR_W, T, H - LINTEL), 'wall_U', faces={0: 'rib', 1: 'rib', 4: 'rib', 5: 'rib'})
    return p

def c04_corner():
    p = Piece('corner')
    p.box((T / 2, T / 2, H / 2), (T, T, H), 'rib')
    return p

def c05_door_leaf():
    p = Piece('door_leaf')
    p.box((DOOR_W / 2, 0, 2.492 / 2), (DOOR_W, 0.18, 2.492), 'door', faces={2: 'door_face', 3: 'door_face', 4: 'rib', 5: 'rib', 1: 'rib', 0: 'rib'})
    return p


# ---------------------------------------------------------------- 06 · rectangular glass reception booth
def p06_reception():
    """Rectangular (square-cornered) glass-enclosed hospital reception / triage booth.
    Front (public side) faces -Y. Origin = floor centre of footprint. W 2.62 x D 1.72 x H 2.30 m."""
    p = Piece('reception_booth')
    X0, X1 = -1.31, 1.31
    Y0, Y1 = -0.86, 0.86
    ZP = 0.12                 # plinth top
    ZB = 1.03                 # body top / underside of top slab
    ZT = 1.09                 # top slab top
    # ---- plinth (dark glazed tile): ring with an open centre at the back for the chair
    p.box(((X0 + X1) / 2, Y0 + 0.06, ZP / 2), (X1 - X0, 0.12, ZP), 'plinth', tiles={2: (4, 1), 0: None} if False else None)
    p.box((X0 + 0.06, 0, ZP / 2), (0.12, Y1 - Y0, ZP), 'plinth')
    p.box((X1 - 0.06, 0, ZP / 2), (0.12, Y1 - Y0, ZP), 'plinth')
    p.box((-0.80, Y1 - 0.06, ZP / 2), (1.02, 0.12, ZP), 'plinth')
    p.box((0.83, Y1 - 0.06, ZP / 2), (0.96, 0.12, ZP), 'plinth')
    # ---- front lower wall under the service hatch (right 3/4): laminate, recessed shadow line under sill
    p.box((0.40, Y0 + 0.09, (ZP + 0.80) / 2), (1.44, 0.18, 0.80 - ZP), 'laminate', faces={2: ('laminate', 0, (2, 1)), 0: 'plinth'})
    # ---- left tall counter tower (solid block, public front + right flank visible)
    p.box((-0.805, 0.0, (ZP + ZB) / 2), (1.01, Y1 - Y0, ZB - ZP), 'laminate',
          faces={2: ('laminate', 0, (2, 1)), 3: ('laminate', 0, (2, 1)), 4: ('laminate', 1, (2, 1)), 5: ('laminate', 0, (2, 1)), 0: 'plinth'})
    # vertical seam trim on tower front (two panels)
    p.box((-0.805, Y0 - 0.006, (ZP + ZB) / 2), (0.012, 0.012, ZB - ZP - 0.04), 'dark')
    # ---- right pier (narrow) carrying the right end of the top slab
    p.box((1.205, 0.0, (ZP + ZB) / 2), (0.21, Y1 - Y0, ZB - ZP), 'laminate', faces={2: ('laminate', 1, (1, 2)), 3: ('laminate', 0, (1, 2))})
    # ---- back cabinets (inside faces visible from the staff side) with knee opening in the middle
    p.box((-0.805, 0.705, (ZP + ZB) / 2), (1.01, 0.31, ZB - ZP), 'laminate', faces={5: ('laminate', 1, (2, 1)), 2: ('cab_metal', 0, None)})
    p.box((0.835, 0.705, (ZP + ZB) / 2), (0.95, 0.31, ZB - ZP), 'laminate', faces={5: ('laminate', 0, (1, 1)), 2: ('cab_metal', 0, None)})
    # staff-side open shelves & drawers on the back cabinets (dark openings + shelf boards)
    for sx0, sx1 in ((-1.20, -0.41), (0.60, 1.19)):
        p.box(((sx0 + sx1) / 2, 0.545, 0.83), (sx1 - sx0, 0.02, 0.16), 'cabinet', faces={2: 'cabinet'})          # drawer fronts
        p.box(((sx0 + sx1) / 2, 0.552, 0.70), (sx1 - sx0 - 0.06, 0.03, 0.16), 'dark')                            # open cubby shadow
    p.box((0.905, 0.55, 0.30), (0.56, 0.02, 0.16), 'dark')
    for zz in (0.38, 0.60):
        p.box((-0.805, 0.567, zz), (0.80, 0.03, 0.03), 'laminate', var=1)
        p.box((0.905, 0.567, zz), (0.56, 0.03, 0.03), 'laminate', var=0)
    p.box((0.905, 0.567, 0.75), (0.56, 0.03, 0.03), 'laminate', var=1)
    # ---- top slab (pale dirty laminate, U-shaped: open above the booth interior)
    p.box(((X0 + X1) / 2, Y0 + 0.09, (ZB + ZT) / 2), (X1 - X0, 0.18, ZT - ZB), 'counter_top', faces={1: ('counter_top', 0, (2, 1)), 2: ('counter_top', 0, (2, 1))})
    p.box(((X0 + X1) / 2, Y1 - 0.09, (ZB + ZT) / 2), (X1 - X0, 0.18, ZT - ZB), 'counter_top', faces={1: ('counter_top', 0, (2, 1))})
    p.box((X0 + 0.09, 0.0, (ZB + ZT) / 2), (0.18, Y1 - Y0 - 0.36, ZT - ZB), 'counter_top', faces={1: ('counter_top', 1, (1, 1))})
    p.box((X1 - 0.09, 0.0, (ZB + ZT) / 2), (0.18, Y1 - Y0 - 0.36, ZT - ZB), 'counter_top', faces={1: ('counter_top', 0, (1, 1))})
    # ---- service hatch at the front right: lower sill slab, two low cheeks, everything else open
    p.box((0.40, -0.865, 0.825), (1.54, 0.25, 0.11), 'counter_top', faces={1: ('counter_top', 0, (2, 1))})          # lower sill (protrudes forward)
    p.box((-0.115, -0.80, 0.945), (0.33, 0.10, 0.13), 'white_panel', faces={2: 'white_panel'})                        # left cheek panel
    p.box((0.835, -0.80, 0.945), (0.33, 0.10, 0.13), 'white_panel', faces={2: 'white_panel', 4: 'white_panel'})       # right cheek panel
    p.box((0.40, -0.865, 0.905), (1.54, 0.025, 0.025), 'laminate', var=1)                                              # sill nosing strip
    # ---- interior floor insert (tile) so the open booth reads as a room inside
    p.box((0.40, 0.07, 0.016), (1.36, 1.44, 0.03), 'tile_blue', faces={1: ('floor', 0, (1, 1))})
    # ---- glass guard: dark gunmetal steel, square section, square corners, sits on the top slab
    GX0, GX1, GY0, GY1 = -1.20, 1.20, -0.70, 0.80
    ZFB = 1.40                # bottom rail underside
    ZGB0, ZGB1 = ZFB, 2.30
    FW = 0.065                # frame member width
    # corner posts (full height from the slab top)
    for px_ in (GX0, GX1 - FW):
        for py_ in (GY0, GY1 - FW):
            p.box((px_ + FW / 2, py_ + FW / 2, (ZT + ZGB1) / 2), (FW, FW, ZGB1 - ZT), 'gunmetal', faces={0: 'dark'})
            p.box((px_ + FW / 2, py_ + FW / 2, ZT + 0.012), (FW + 0.025, FW + 0.025, 0.024), 'dark')  # post shoe plate
    # intermediate posts: front one at x = -0.32 (wider double post), back one at x = +0.27
    for xc, wide, side in ((-0.32, 0.105, 'front'), (0.27, 0.075, 'back')):
        py_ = GY0 if side == 'front' else GY1 - FW
        p.box((xc, py_ + FW / 2, (ZT + ZGB1) / 2), (wide, FW, ZGB1 - ZT), 'gunmetal', faces={0: 'dark'})
        p.box((xc, py_ + FW / 2, ZT + 0.012), (wide + 0.02, FW + 0.02, 0.024), 'dark')
    # top rail ring and bottom rail ring (the bottom rail floats 0.31 m above the slab -> open slot)
    p.frame_ring(GX0, GX1, GY0, GY1, ZGB1 - FW, ZGB1, FW, 'gunmetal')
    p.frame_ring(GX0, GX1, GY0, GY1, ZFB, ZFB + FW, FW, 'gunmetal')
    # inner bead lines on rails (dark groove) for readable frame profile
    p.box(((GX0 + GX1) / 2, GY0 + FW / 2, ZGB1 - FW - 0.008), (GX1 - GX0 - 2 * FW, FW * 0.5, 0.014), 'dark')
    p.box(((GX0 + GX1) / 2, GY0 + FW / 2, ZFB + FW + 0.008), (GX1 - GX0 - 2 * FW, FW * 0.5, 0.014), 'dark')
    # panes: dirty cracked glass (alpha). front split at x=-0.32, back split at x=+0.27, sides single
    ZG0, ZG1 = ZFB + FW, ZGB1 - FW
    def pane_y(xa, xb, yc, thick=0.012):
        p.box(((xa + xb) / 2, yc, (ZG0 + ZG1) / 2), (xb - xa, thick, ZG1 - ZG0), 'glass_dirty', style='Glass',
              faces={2: ('glass_dirty', 0, (2, 1), 'Glass'), 3: ('glass_dirty', 0, (2, 1), 'Glass'), 0: ('glass_dirty', 0, None, 'Glass'), 1: ('glass_dirty', 0, None, 'Glass')})
    def pane_x(ya, yb, xc, thick=0.012):
        p.box((xc, (ya + yb) / 2, (ZG0 + ZG1) / 2), (thick, yb - ya, ZG1 - ZG0), 'glass_dirty', style='Glass',
              faces={3: ('glass_dirty', 0, (2, 1), 'Glass'), 5: ('glass_dirty', 1, (2, 1), 'Glass'), 0: ('glass_dirty', 0, None, 'Glass'), 1: ('glass_dirty', 0, None, 'Glass')})
    pane_y(GX0 + FW, -0.32 - 0.0525, GY0 + FW / 2)
    pane_y(-0.32 + 0.0525, GX1 - FW, GY0 + FW / 2)
    pane_y(GX0 + FW, 0.27 - 0.0375, GY1 - FW / 2)
    pane_y(0.27 + 0.0375, GX1 - FW, GY1 - FW / 2)
    pane_x(GY0 + FW, GY1 - FW, GX0 + FW / 2)
    pane_x(GY0 + FW, GY1 - FW, GX1 - FW / 2)
    # ---- worn dark slate office chair inside the booth (seat seen from front through hatch, back from staff side)
    CX, CY = 0.06, 0.14
    p.box((CX, CY, 0.115), (0.52, 0.10, 0.05), 'gunmetal', rot=(0, 0, 0))                      # 5-star base hub bar
    for ang in (0, 72, 144, 216, 288):
        a = radians(ang)
        p.box((CX + 0.155 * cos(a), CY + 0.155 * sin(a), 0.10), (0.31, 0.055, 0.04), 'gunmetal', rot=(0, 0, ang))
        p.cyl((CX + 0.30 * cos(a), CY + 0.30 * sin(a), 0.045), 0.032, 0.05, 'dark', style='Atlas', n=8, rot=(0, 90, 0))
    p.cyl((CX, CY, 0.30), 0.036, 0.36, 'steel_brushed', n=12)                                   # gas lift column
    p.box((CX, CY, 0.455), (0.50, 0.48, 0.15), 'gunmetal', rot=(0, 0, 0), faces={1: 'gunmetal'})  # seat shell
    p.box((CX, CY - 0.01, 0.532), (0.47, 0.46, 0.035), 'bench', faces={1: ('bench', 0, (1, 1))})  # seat cushion (blue-gray vinyl)
    for sx in (-1, 1):
        p.box((CX + sx * 0.295, CY + 0.03, 0.62), (0.035, 0.035, 0.20), 'gunmetal')              # armrest posts
        p.box((CX + sx * 0.295, CY + 0.03, 0.725), (0.06, 0.26, 0.04), 'gunmetal')               # armrest pads
    p.box((CX, CY + 0.245, 0.66), (0.05, 0.05, 0.42), 'gunmetal', rot=(-8, 0, 0))              # back spine bracket
    p.box((CX, CY + 0.275, 0.90), (0.47, 0.075, 0.50), 'gunmetal', rot=(-8, 0, 0), faces={4: 'gunmetal', 1: 'gunmetal'})
    p.box((CX, CY + 0.292, 1.115), (0.30, 0.07, 0.065), 'gunmetal', rot=(-8, 0, 0))             # headrest cushion top (reads above sill)
    return p


# ---------------------------------------------------------------- 07 · double-bay medicine shelf (from 07 three-view)
def p07_medicine_shelf():
    p = Piece('medicine_shelf')
    W, Dp, Hh = 1.90, 0.42, 2.10
    BACK = Dp / 2
    # riveted sheet back panel (three plates) + top cap
    for i, (z0, z1) in enumerate(((0.10, 0.74), (0.74, 1.40), (1.40, 2.03))):
        p.box((0, BACK - 0.012, (z0 + z1) / 2), (W - 0.10, 0.022, z1 - z0 - 0.008), 'shelf_back', faces={4: ('shelf_back', 0, (1, 1)), 0: ('shelf_back', 0, (1, 1))})
    # tubular square-section steel frame (painted pale gray-green, worn): front posts, back posts, top/bottom rails
    for sx in (-1, 1):
        x = sx * (W / 2 - 0.035)
        p.box((x, -BACK + 0.035, Hh / 2 - 0.03), (0.065, 0.065, Hh - 0.08), 'shelf_frame')
        p.box((x, BACK - 0.035, Hh / 2 - 0.03), (0.065, 0.065, Hh - 0.08), 'shelf_frame')
        p.box((x, 0, 0.055), (0.075, Dp, 0.045), 'shelf_frame')                                 # foot channel
        p.box((x, 0, Hh - 0.04), (0.07, Dp, 0.06), 'shelf_frame')
        p.cyl((x, -BACK + 0.035, 0.026), 0.035, 0.05, 'dark', n=8, rot=(0, 90, 0))                  # levelling feet
        p.cyl((x, BACK - 0.035, 0.026), 0.035, 0.05, 'dark', n=8, rot=(0, 90, 0))
    for y in (-BACK + 0.035, BACK - 0.035):
        p.box((0, y, Hh - 0.014), (W - 0.03, 0.07, 0.06), 'shelf_frame', var=(0 if y > 0 else 1))
        p.box((0, y, 0.085), (W - 0.10, 0.05, 0.055), 'shelf_frame', var=1)
        # rivet studs along top rail
        for rx in (-0.82, -0.15, 0.36, 0.82):
            p.cyl((rx, y - 0.036 if y < 0 else y + 0.036, Hh - 0.014), 0.016, 0.016, 'dark', n=6, rot=(90, 0, 0))
    # centre divider (front post wider) + bay split: left bay narrower
    DIV = -0.22
    p.box((DIV, -BACK + 0.036, 1.03), (0.07, 0.07, 1.94), 'shelf_frame', var=1)
    # open shelves: 5 levels, left + right bay
    for zi, z in enumerate((0.12, 0.54, 0.96, 1.38, 1.80)):
        for xa, xb in ((-W / 2 + 0.06, DIV - 0.04), (DIV + 0.04, W / 2 - 0.06)):
            p.box(((xa + xb) / 2, 0.0, z), (xb - xa, Dp - 0.07, 0.035), 'shelf_board', faces={1: ('shelf_board', 0, (1, 1)), 2: ('shelf_board', zi & 1, (1, 1))})
            # front lip
            p.box(((xa + xb) / 2, -BACK + 0.045, z - 0.005), (xb - xa, 0.014, 0.045), 'shelf_frame', var=zi & 1)
    # stock: amber pill bottles with pale caps, white cartons, tin canisters (rows per the front view)
    def bottle(x, y, z, h=0.21, r=0.045, body='amber_bottle', cap='cap_white'):
        p.cyl((x, y, z + h / 2), r, h, body, n=8)
        p.cyl((x, y, z + h + 0.018), r * 0.72, 0.036, cap, n=8)
    def carton(x, y, z, w, h, d=0.16, key='carton', var=0):
        p.box((x, y, z + h / 2), (w, d, h), key, var=var, faces={4: (key, var), 5: (key, var + 1), 2: (key, var + 1), 3: (key, var), 1: (key, var + 1)})
    def canister(x, y, z, r=0.07, h=0.24, key='tin'):
        p.cyl((x, y, z + h / 2), r, h, key, n=10)
        p.cyl((x, y, z + h + 0.008), r * 0.95, 0.02, 'steel_brushed', n=10)
    LV = (0.1375, 0.5575, 0.9775, 1.3975, 1.8175)
    # --- left bay (narrower): x from -0.89 to -0.26
    LX = (-0.80, -0.665, -0.545, -0.43, -0.325)
    # level 0 (bottom): cans + bottles
    canister(LX[0], 0.0, LV[0], 0.075, 0.24, 'tin_blue'); bottle(LX[1], 0.0, LV[0], 0.21, 0.048, 'tin_blue', 'amber_bottle')
    bottle(LX[2], 0.0, LV[0], 0.20, 0.045); bottle(LX[3] + 0.06, 0.02, LV[0], 0.20, 0.045, 'amber_bottle', 'cap_white')
    # level 1: bottles amber + carton
    for x, h in ((LX[0], 0.20), (LX[1], 0.22), (LX[2] + 0.02, 0.25)): bottle(x, 0.0, LV[1], h, 0.046)
    carton(LX[3] + 0.03, 0.0, LV[1], 0.15, 0.12, 0.14, 'carton_blue'); carton(LX[4] - 0.01, 0.02, LV[1], 0.10, 0.17, 0.14, 'tin')
    # level 2: bottles + tin
    for x, h, k in ((LX[0], 0.21, 'amber_bottle'), (LX[1], 0.20, 'amber_bottle'), (LX[2], 0.24, 'tin_blue')): bottle(x, 0.0, LV[2], h, 0.047, k)
    carton(LX[3] + 0.02, 0.02, LV[2], 0.13, 0.14, 0.14, 'carton'); carton(LX[4] - 0.02, -0.01, LV[2], 0.13, 0.07, 0.16, 'carton_blue')
    # level 3: canister + carton + amber bottles
    canister(LX[0], 0.0, LV[3], 0.07, 0.22, 'tin'); bottle(LX[1], 0.0, LV[3], 0.24, 0.048, 'tin_blue', 'steel_brushed')
    bottle(LX[2], 0.0, LV[3], 0.20, 0.045); bottle(LX[3], 0.0, LV[3], 0.20, 0.045); carton(LX[4] - 0.01, 0.0, LV[3], 0.14, 0.13, 0.15, 'carton')
    # level 4 (top shelf): box + bottles + carton
    carton(LX[0], 0.0, LV[4], 0.16, 0.16, 0.15, 'carton', 1); carton(LX[1] + 0.01, 0.0, LV[4], 0.11, 0.07, 0.15, 'carton_blue')
    bottle(LX[2], 0.0, LV[4], 0.22, 0.048); bottle(LX[3], 0.0, LV[4], 0.20, 0.047); canister(LX[4] - 0.01, 0.0, LV[4], 0.055, 0.19, 'tin_blue')
    # --- right bay (wider): x from -0.18 to 0.89
    RX = (-0.09, 0.07, 0.24, 0.40, 0.56, 0.72, 0.83)
    # level 0: carton + bottles
    carton(RX[0], 0.0, LV[0], 0.15, 0.21, 0.16, 'carton'); bottle(RX[1] + 0.01, 0.0, LV[0], 0.22, 0.047)
    canister(RX[2] + 0.02, 0.0, LV[0], 0.075, 0.23, 'tin')
    for x in (RX[4], RX[5]): bottle(x, 0, LV[0], 0.23, 0.047)
    # level 1: carton + tins + rolling bottles
    carton(RX[0], 0.0, LV[1], 0.19, 0.15, 0.15, 'carton_blue')
    for x, h in ((RX[1] + 0.01, 0.24), (RX[2] + 0.02, 0.22), (RX[3] + 0.01, 0.23)): bottle(x, 0, LV[1], h, 0.048, 'amber_bottle')
    canister(RX[5], 0.0, LV[1], 0.06, 0.18, 'tin'); canister(RX[6], 0.0, LV[1], 0.055, 0.2, 'tin_blue')
    # level 2: bottles + canister
    bottle(RX[0], 0, LV[2], 0.21, 0.047); bottle(RX[1], 0, LV[2], 0.23, 0.048, 'amber_bottle'); bottle(RX[2], 0, LV[2], 0.22, 0.047)
    canister(RX[3], 0, LV[2], 0.065, 0.22, 'tin_blue'); canister(RX[5], 0, LV[2], 0.07, 0.23, 'tin'); canister(RX[6], 0, LV[2], 0.065, 0.2, 'tin_blue')
    # level 3: boxes + bottles
    carton(RX[0], 0, LV[3], 0.16, 0.13, 0.15, 'carton'); carton(RX[1] + 0.02, 0, LV[3], 0.14, 0.07, 0.15, 'carton_blue')
    for x, h in ((RX[2] + 0.01, 0.23), (RX[3], 0.21), (RX[5], 0.22), (RX[6] - 0.01, 0.22)): bottle(x, 0, LV[3], h, 0.047, 'amber_bottle', 'cap_white')
    canister(RX[4] + 0.03, 0, LV[3], 0.05, 0.19, 'tin')
    # level 4: scattered thin cartons + canister
    for i, (x, w, h) in enumerate(((RX[0] - 0.02, 0.16, 0.045), (RX[0] - 0.03, 0.19, 0.04), (RX[0] - 0.01, 0.14, 0.04))):
        carton(x, -0.02 * i, LV[4] + i * 0.042, w, h, 0.15, 'carton_blue', i & 1)
    canister(RX[2], 0, LV[4], 0.06, 0.2, 'tin'); bottle(RX[3], 0, LV[4], 0.2, 0.047); bottle(RX[4], 0, LV[4], 0.19, 0.047); canister(RX[5] + 0.02, 0, LV[4], 0.065, 0.21, 'tin')
    # two pill bottles standing on the shelf top, upper-left (as drawn)
    bottle(-0.52, 0.0, Hh + 0.016, 0.20, 0.052); bottle(-0.34, 0.0, Hh + 0.016, 0.185, 0.050)
    return p


# ---------------------------------------------------------------- 08 · dispensary counter + wall cabinet (from 02 three-view)
def p08_dispensary_counter():
    """Base cabinet 2.60 w x 0.66 d x 0.92 h, worktop at 0.92-0.97, wall-hung 2-door cabinet above (bottom 1.55).
    Front faces -Y. Origin = floor centre of base footprint."""
    p = Piece('dispensary_counter')
    W, Dp = 2.60, 0.64
    ZT = 0.92
    # recessed dark plinth
    p.box((0, 0.01, 0.06), (W - 0.10, Dp - 0.10, 0.12), 'plinth')
    # carcass
    p.box((0, 0, 0.12 + (ZT - 0.12) / 2), (W, Dp, ZT - 0.12), 'counter_body', faces={4: ('laminate', 1, (1, 1)), 5: ('laminate', 0, (1, 1)), 2: ('laminate', 0, (2, 1)), 0: 'plinth'})
    # worktop with nosing
    p.box((0, -0.02, ZT + 0.028), (W + 0.04, Dp + 0.08, 0.056), 'counter_top', faces={1: ('counter_top', 0, (2, 1)), 2: ('counter_top', 0, (2, 1)), 0: ('counter_top', 1)})
    # front layout: 2 doors (left pair) + 2 drawers over 2 doors (right pair)  -> 4 columns
    cols = [(-0.97, 0.56), (-0.385, 0.56), (0.20, 0.58), (0.81, 0.60)]   # (centre x, width)
    fy = -Dp / 2 - 0.012
    # drawers row (right two columns) on top, doors below
    for cx, w in cols[2:]:
        p.box((cx, fy, ZT - 0.115), (w - 0.035, 0.03, 0.17), 'drawer_front')
        p.box((cx, fy - 0.022, ZT - 0.115), (w * 0.42, 0.022, 0.03), 'steel_brushed')
    for i, (cx, w) in enumerate(cols):
        h = ZT - 0.22 - 0.13
        zc = 0.13 + h / 2
        p.box((cx, fy, zc), (w - 0.035, 0.03, h), 'door_front', var=i & 1,
              faces={2: ('door_front', i & 1, (1, 1)), 4: ('door_front', i & 1, None)})
        # handle near the meeting edge of each door pair
        hx = cx + (w * 0.32 if i in (0, 2) else -w * 0.32)
        p.box((hx, fy - 0.04, ZT - 0.42), (0.028, 0.028, 0.13), 'steel_brushed')
        p.box((hx, fy - 0.02, ZT - 0.42), (0.028, 0.02, 0.03), 'dark')
    # rightmost door hanging ajar (swung outward ~28 deg about its left hinge)
    w = cols[3][1] - 0.035; h = ZT - 0.35
    hinge = V((cols[3][0] - w / 2, fy - 0.015, 0.13 + h / 2))
    ang = radians(28)
    cx = hinge.x + (w / 2) * cos(ang); cy = hinge.y - (w / 2) * sin(ang)
    p.box((cx, cy, hinge.z * 1.0), (w, 0.03, h), 'door_front', var=1, rot=(0, 0, 28), faces={2: ('door_front', 1, (1, 1))})
    # dark interior behind the ajar door
    p.box((cols[3][0], fy + 0.004, 0.13 + h / 2), (w - 0.02, 0.012, h - 0.02), 'dark')
    # ---- things on the worktop (as laid out in the top view: radio left, carton, canister, box, 
    #      plus small flat packets; from the back view they read reversed)
    Z = ZT + 0.06
    # radio (old portable) left
    p.box((-0.98, 0.02, Z + 0.125), (0.42, 0.22, 0.25), 'radio', rot=(0, 0, 6), faces={0: 'radio', 1: 'radio', 2: 'radio', 3: 'radio', 4: 'radio', 5: 'radio'})
    p.box((-0.98, 0.02, Z + 0.275), (0.30, 0.03, 0.035), 'dark', rot=(0, 0, 6))         # carrying handle
    p.box((-0.98, 0.02, Z + 0.255), (0.36, 0.05, 0.02), 'gunmetal', rot=(0, 0, 6))
    p.cyl((-0.905 + 6 * 0.01, -0.08, Z + 0.12), 0.055, 0.02, 'dark', n=12, rot=(90, 0, 6))  # speaker dial
    p.box((-1.08, -0.088, Z + 0.15), (0.14, 0.01, 0.07), 'screen', rot=(0, 0, 6))        # tuning window
    # big white carton (open flaps) centre-left, slightly rotated
    p.box((-0.52, 0.03, Z + 0.125), (0.34, 0.28, 0.25), 'white_panel', rot=(0, 0, -14), faces={1: 'carton_open', 4: 'white_panel', 5: 'white_panel'})
    p.box((-0.52, 0.03, Z + 0.252), (0.26, 0.20, 0.012), 'dark', rot=(0, 0, -14))
    p.box((-0.52 - 0.165, 0.03, Z + 0.30), (0.03, 0.27, 0.10), 'white_panel', rot=(0, -35, -14))
    p.box((-0.52 + 0.10, 0.13, Z + 0.292), (0.24, 0.03, 0.085), 'white_panel', rot=(28, 0, -14))
    p.box((-0.52, 0.03, Z + 0.285), (0.08, 0.28, 0.02), 'white_panel', rot=(0, 0, -14))
    # red-lidded tin canister
    p.cyl((-0.06, -0.04, Z + 0.105), 0.085, 0.21, 'tin', n=14)
    p.cyl((-0.06, -0.04, Z + 0.222), 0.095, 0.035, 'red_lamp', n=14)
    # small brown carton right of canister
    p.box((0.24, -0.02, Z + 0.06), (0.21, 0.17, 0.12), 'carton', rot=(0, 0, -22), faces={1: 'carton_brown', 4: 'carton_brown', 5: 'white_panel'})
    # second white carton further right (open)
    p.box((0.66, 0.05, Z + 0.11), (0.33, 0.26, 0.22), 'white_panel', rot=(0, 0, -8), faces={1: 'carton_open', 4: 'white_panel'})
    p.box((0.66, 0.05, Z + 0.222), (0.24, 0.18, 0.012), 'dark', rot=(0, 0, -8))
    # a couple of small flat packets lying on the worktop near left front
    p.box((-1.20, -0.22, Z + 0.008), (0.16, 0.10, 0.016), 'white_panel')
    p.box((-1.02, -0.235, Z + 0.008), (0.13, 0.09, 0.016), 'carton_blue', rot=(0, 0, 12))
    # ---- wall-hung upper cabinet (pale cream metal, two doors, opens right->left feel), bottom at 1.55
    UW, UD, UH = 1.46, 0.30, 0.66
    UZ = 1.55 + UH / 2
    uy = Dp / 2 - UD / 2 - 0.01
    p.box((0.12, uy, UZ), (UW, UD, UH), 'upper_cab', faces={2: ('upper_back', 0, (1, 1)), 4: ('upper_cab', 0), 5: ('upper_cab', 1), 2 + 0: ('upper_back', 0, (1, 1))})
    p.box((0.12, uy - UD / 2 - 0.006, UZ), (UW - 0.05, 0.02, UH - 0.05), 'upper_body')
    for i, dx in enumerate((-UW / 4 + 0.012, UW / 4 - 0.012)):
        p.box((0.12 + dx, uy - UD / 2 - 0.02, UZ), (UW / 2 - 0.035, 0.022, UH - 0.065), 'upper_door', var=i,
              faces={2: ('upper_door', i, (1, 1)), 4: ('upper_door', i, None)})
    for hx in (-0.055 + 0.12, 0.055 + 0.12):
        p.box((hx, uy - UD / 2 - 0.042, UZ - 0.13), (0.022, 0.024, 0.10), 'steel_brushed')
    # cabinet is hung on two long steel brackets dropping below it onto the wall
    for bx in (-0.42, 0.66):
        p.box((bx, uy + UD / 2 - 0.01, 1.37), (0.07, 0.028, 0.42), 'steel_brushed', faces={0: 'dark', 2: 'steel_brushed', 3: 'steel_brushed'})
        p.cyl((bx, uy + UD / 2 - 0.03, 1.20), 0.014, 0.02, 'dark', n=6, rot=(90, 0, 0))
    return p


# ---------------------------------------------------------------- 09 · four-link waiting chair row (from 03 three-view)
def p09_waiting_chair_row():
    """Row of 4 linked waiting chairs. 2.24 w x 0.60 d x 0.90 h. Front faces -Y.
    Each chair: rounded blue vinyl shell seat + tall rounded back shell with worn patches, steel pedestal & arms.
    Shared steel cross-beam, two end frames with round steel legs and foot pads."""
    p = Piece('waiting_chair_row')
    N, PITCH = 4, 0.54
    x0 = -(N - 1) * PITCH / 2
    # shared steel cross-beam at the back under the seats
    p.box((0, 0.075, 0.275), (N * PITCH + 0.11, 0.05, 0.085), 'gunmetal', faces={2: ('gunmetal', 0, (1, 1)), 4: 'dark'})
    p.box((0, 0.075, 0.32), (N * PITCH + 0.11, 0.055, 0.018), 'steel_brushed')
    # end frames: inverted-U steel tube legs at both ends
    for sx in (-1, 1):
        x = sx * (N * PITCH / 2 + 0.035)
        p.box((x, 0.075, 0.29), (0.05, 0.05, 0.50), 'steel_frame', rot=(-4, 0, 0))           # rear leg down to floor
        p.box((x, -0.155, 0.225), (0.05, 0.05, 0.43), 'steel_frame', rot=(18, 0, 0))          # front leg splayed forward
        p.box((x, 0.075, 0.535), (0.055, 0.40, 0.05), 'steel_frame', rot=(-6, 0, 0))           # side arm rail (top)
        p.box((x, -0.135, 0.445), (0.055, 0.055, 0.22), 'steel_frame')                        # arm front post
        p.box((x, 0.152, 0.020), (0.09, 0.11, 0.035), 'tire_rubber')                          # rear foot pad (under leg foot)
        p.box((x, -0.205, 0.020), (0.09, 0.11, 0.035), 'tire_rubber')                         # front foot pad (under leg foot)
    # armrests between seats (thin steel loop arms) + seat support pedestals
    for i in range(N + 1):
        xa = x0 + (i - 0.5) * PITCH
        if 0 < i < N:
            p.box((xa, 0.055, 0.53), (0.04, 0.36, 0.045), 'steel_frame', rot=(-4, 0, 0))
            p.box((xa, -0.12, 0.43), (0.04, 0.04, 0.20), 'steel_frame')
    for i in range(N):
        cx = x0 + i * PITCH
        # pedestal (steel) under seat, rises from the beam
        p.box((cx, 0.075, 0.36), (0.07, 0.07, 0.16), 'gunmetal', rot=(-6, 0, 0))
        # seat shell (rounded box: main pad + thin rim), slight backward tilt
        p.box((cx, -0.065, 0.425), (0.445, 0.44, 0.085), 'bench', rot=(-5, 0, 0), faces={1: ('bench', 0, (1, 1))})
        p.box((cx, -0.075, 0.375), (0.40, 0.40, 0.035), 'gunmetal', rot=(-5, 0, 0))
        p.box((cx, -0.075, 0.405), (0.455, 0.45, 0.035), 'steel_frame', rot=(-5, 0, 0))        # shell rim
        # backrest: tall rounded blue vinyl pad on a steel back shell, raked back 9 deg
        p.box((cx, 0.235, 0.735), (0.46, 0.085, 0.46), 'bench', rot=(-9, 0, 0), faces={2: ('bench', 0, (1, 1)), 4: ('bench', 1, (1, 1)), 1: 'gunmetal'})
        p.box((cx, 0.285, 0.735), (0.45, 0.03, 0.44), 'gunmetal', rot=(-9, 0, 0))               # steel back shell
        for dx in (-0.16, 0.16):
            p.box((cx + dx, 0.265, 0.50), (0.035, 0.035, 0.22), 'gunmetal', rot=(-9, 0, 0))     # back supports
        p.box((cx, 0.205, 0.50), (0.40, 0.04, 0.04), 'gunmetal')
    return p


# ---------------------------------------------------------------- 10 · three-panel folding privacy screen (from 04 three-view)
def p10_folding_screen():
    """Three equal hinged panels (each 0.62 m wide, 1.80 m tall), zig-zag plan. Pale worn tubular steel frame,
    teal pleated cloth curtain with gathered top, brass hinges, double casters at each foot. Front faces -Y."""
    p = Piece('folding_screen')
    PW, PH = 0.60, 1.80
    ANG = 24.0
    # build chain in plan: hinge points computed from alternating angles
    hinges = [V((0.0, 0.0, 0.0))]
    dirs = []
    for i in range(3):
        a = radians((ANG if i % 2 == 0 else -ANG) * 1.0)
        # panels open in a shallow zig-zag around the X axis: panel 1 angled +, panel 2 -, panel 3 +
        a = radians((-ANG, ANG, -ANG)[i])
        dirs.append(a)
        d = V((PW * cos(a), PW * sin(a), 0.0))
        hinges.append(hinges[-1] + d)
    span_x = hinges[-1].x
    off = V((-span_x / 2, 0.0, 0.0))
    hinges = [h + off for h in hinges]
    R = 0.016                        # tube radius
    for i, a in enumerate(dirs):
        h0, h1 = hinges[i], hinges[i + 1]
        deg = a * 180 / pi
        mid = (h0 + h1) / 2
        # rounded frame: two uprights + arched top rail + bottom rail (short posts + casters)
        for h in (h0 + V((0.018 * cos(a), 0.018 * sin(a), 0)), h1 - V((0.018 * cos(a), 0.018 * sin(a), 0))):
            p.cyl((h.x, h.y, 0.08 + 0.88), R, 1.76, 'screen_frame', n=8)
        # top rail with arch: straight bar + two rounded shoulders
        p.cyl((mid.x, mid.y, 1.80 - R), R, PW - 0.10, 'screen_frame', n=8, rot=(0, 90, deg))
        for h in (h0 + V((0.055 * cos(a), 0.055 * sin(a), 0)), h1 - V((0.055 * cos(a), 0.055 * sin(a), 0))):
            p.cyl((h.x, h.y, 1.80 - 0.05), R * 1.05, 0.12, 'screen_frame', n=8, rot=(0, 90, deg))
        p.cyl((mid.x, mid.y, 0.115), R * 0.85, PW - 0.06, 'screen_frame', n=8, rot=(0, 90, deg))   # lower rail
        # foot bar: each upright turns into a T/U foot running across the panel depth (local Y), casters at both ends
        for h in (h0 + V((0.018 * cos(a), 0.018 * sin(a), 0)), h1 - V((0.018 * cos(a), 0.018 * sin(a), 0))):
            p.cyl((h.x, h.y, 0.052), R, 0.46, 'screen_frame', n=8, rot=(90, 0, deg))                  # foot bar along depth
            for s in (-1, 1):
                fx = h.x - s * 0.19 * sin(a); fy = h.y + s * 0.19 * cos(a)
                p.box((fx, fy, 0.082), (0.044, 0.05, 0.035), 'steel_brushed', rot=(0, 0, deg))        # caster fork plate
                p.cyl((fx, fy, 0.036), 0.036, 0.024, 'steel_brushed', n=10, rot=(0, 90, deg))           # wheel hub / caster
        # cloth curtain: gathered top, 5 vertical pleat ribs across the panel
        for k in range(5):
            u = (k + 0.5) / 5.0
            c = h0 * (1 - u) + h1 * u
            wob = (1 if k % 2 == 0 else -1) * 0.010
            p.box((c.x - wob * sin(a), c.y + wob * cos(a), 0.945), (PW / 5 - 0.012, 0.045, 1.56), 'curtain_teal', rot=(0, 0, deg), var=k & 1,
                  faces={2: ('curtain_teal', k & 1, (1, 1)), 3: ('curtain_teal', k & 1, (1, 1)), 4: ('curtain_teal', k & 1, (1, 1)), 5: ('curtain_teal', k & 1, (1, 1))})
        # gathered header band (bunched cloth) under top rail
        p.box((mid.x, mid.y, 1.745), (PW - 0.05, 0.065, 0.075), 'curtain_teal', rot=(0, 0, deg), faces={2: ('curtain_teal', 1, (1, 1))})
        # brass hinges on both inter-panel edges (2 per joint) — drawn on panel left/right edges
        for hx, hy in ((h0.x + 0.045 * cos(a), h0.y + 0.045 * sin(a)), (h1.x - 0.045 * cos(a), h1.y - 0.045 * sin(a))):
            for hz in (0.55, 1.28):
                p.box((hx, hy, hz), (0.038, 0.032, 0.085), 'brass_hinge', rot=(0, 0, deg))
    return p


# ---------------------------------------------------------------- 11 · hospital bed (from 05 three-view)
def p11_hospital_bed():
    """Painted tubular steel bed with rounded head/foot boards, chrome swing-down side rails,
    4 casters. 2.05 long (X, head at -X) x 0.94 wide x 1.04 high (headboard). Front = long side -Y."""
    p = Piece('hospital_bed')
    L, Wd = 1.98, 0.88
    TUBE = 0.038
    # ---- head board (x=-L/2): tall inverted-U arch + panel; foot board shorter arch, both with casters
    for sx, htop, ptop in ((-1, 1.04, 0.98), (1, 0.90, 0.82)):
        x = sx * (L / 2 + 0.012)
        # legs as two vertical tubes + arch top (three segments) + lower cross rail
        for sy in (-1, 1):
            p.cyl((x, sy * (Wd / 2 - TUBE / 2 - 0.01), (0.06 + htop - 0.11) / 2 + 0.03), TUBE / 2, htop - 0.16, 'bed_frame', n=10)
        # arch top: horizontal + quarter-ish rounded shoulders (short angled tubes)
        p.cyl((x, 0, htop - 0.02), TUBE / 2, Wd - 0.20, 'bed_frame', n=10, rot=(90, 0, 0))
        for sy in (-1, 1):
            p.cyl((x, sy * (Wd / 2 - 0.085), htop - 0.045), TUBE / 2, 0.16, 'bed_frame', n=10, rot=(sy * 42, 90, 0))
            p.cyl((x, sy * (Wd / 2 - 0.13), htop - 0.11), TUBE / 2, 0.13, 'bed_frame', n=10, rot=(sy * 78, 0, 0))
        p.cyl((x, 0, 0.50 if sx < 0 else 0.52), TUBE / 2 * 0.9, Wd - 0.12, 'bed_frame', n=10, rot=(90, 0, 0))   # lower rail
        p.cyl((x, 0, 0.31 if sx < 0 else 0.34), TUBE / 2 * 0.9, Wd - 0.10, 'bed_frame', n=10, rot=(90, 0, 0))
        # rounded-end infill panel (cream painted, chipped), inside the arch
        p.box((x - sx * 0.004, 0, (ptop + 0.56) / 2 + 0.0), (0.024, Wd - 0.20, ptop - 0.56), 'bed_panel',
              faces={2: ('bed_panel', 0, (1, 1)), 3: ('bed_panel', 0, (1, 1)), 4: ('bed_panel', 1, (1, 1)), 5: ('bed_panel', 1, (1, 1)), 0: 'bed_panel', 1: 'bed_panel'})
        # casters at the 2 legs
        for sy in (-1, 1):
            cy = sy * (Wd / 2 - TUBE / 2 - 0.01)
            p.box((x, cy, 0.075), (0.06, 0.055, 0.035), 'steel_brushed')
            p.cyl((x, cy, 0.052), 0.052, 0.05, 'tire_rubber', n=12, rot=(0, 90, 0))
            p.cyl((x, cy, 0.052), 0.026, 0.056, 'steel_brushed', n=8, rot=(0, 90, 0))
        # head/foot diagonal braces and bed-hook lugs
        p.box((x - sx * 0.03, 0, 0.42), (0.035, 0.035, 0.035), 'dark') if False else None
    # ---- side rails of the frame (long tubes) between end boards
    for sy in (-1, 1):
        p.box((0, sy * (Wd / 2 - 0.045), 0.475), (L - 0.08, 0.035, 0.07), 'bed_frame', faces={2: ('bed_frame', 0, (1, 1)), 3: ('bed_frame', 0, (1, 1))})
        p.box((0, sy * (Wd / 2 - 0.045), 0.38), (L - 0.16, 0.032, 0.035), 'bed_frame', faces={2: ('bed_frame', 1, (1, 1)), 3: ('bed_frame', 1, (1, 1))})
    for sx in (-0.62, 0.56):
        p.box((sx, 0, 0.42), (0.045, Wd - 0.08, 0.045), 'bed_frame')
    # ---- mattress + sheet + pillow + blanket with turned-back white sheet band
    ZM = 0.545
    p.box((0, 0, ZM + 0.085), (1.86, 0.80, 0.17), 'mattress', faces={1: ('mattress', 0, (1, 1)), 2: ('mattress', 0, (1, 1)), 4: ('mattress', 0, (1, 1))})
    # fitted sheet wrap edge
    p.box((0, 0, ZM + 0.04), (1.875, 0.815, 0.06), 'bed_sheet', faces={1: ('bed_sheet', 0, (1, 1))})
    # pillow near the head (cream, plump: two stacked slightly offset slabs)
    p.box((-0.66, 0, ZM + 0.215), (0.46, 0.58, 0.075), 'bed_sheet', rot=(0, -5, 0), faces={1: ('bed_sheet', 1, (1, 1)), 2: ('bed_sheet', 1, (1, 1))})
    p.box((-0.66, 0.0, ZM + 0.26), (0.38, 0.50, 0.045), 'bed_sheet', rot=(0, -5, 0), faces={1: ('bed_sheet', 1, (1, 1))})
    # white top sheet sheet across middle (folded back), hangs slightly over the near side
    p.box((0.0, 0.0, ZM + 0.185), (1.90, 0.83, 0.03), 'bed_sheet', faces={1: ('bed_sheet', 0, (1, 1)), 2: ('bed_sheet', 0, (1, 1))})
    # teal-blue blanket over the right 55% with a soft hem and the turned-back sheet band at its left edge
    p.box((0.44, 0.0, ZM + 0.195), (0.98, 0.86, 0.06), 'blanket_teal', rot=(0, 0, -1),
          faces={1: ('blanket_teal', 0, (1, 1)), 2: ('blanket_teal', 1, (1, 1)), 4: ('blanket_teal', 0, (1, 1))})
    p.box((-0.07, 0.01, ZM + 0.205), (0.17, 0.855, 0.055), 'bed_sheet', rot=(0, 0, 4),
          faces={1: ('bed_sheet', 0, (1, 1)), 2: ('bed_sheet', 0, (1, 1)), 4: ('bed_sheet', 0, (1, 1))})
    p.box((-0.17, 0.025, ZM + 0.196), (0.08, 0.84, 0.05), 'blanket_teal', rot=(0, 0, 7), faces={1: ('blanket_teal', 0, (1, 1))})
    # blanket hem roll at the foot side
    p.box((0.915, 0.0, ZM + 0.185), (0.075, 0.87, 0.07), 'blanket_teal', faces={2: ('blanket_teal', 1, (1, 1))})
    # hanging drape at the near side (soft flap down the side of the mattress)
    p.box((0.50, -0.418, ZM + 0.08), (0.86, 0.03, 0.22), 'blanket_teal', rot=(6, 0, 0))
    # ---- chrome swing-down side rails (both long sides), round tube loops with brackets
    for sy in (-1, 1):
        y = sy * (Wd / 2 + 0.035)
        zr = ZM + 0.30
        # top bar (rounded rectangle loop): 2 horizontal tubes + 2 end curve stubs
        p.cyl((-0.16, y, zr + 0.13), 0.021, 1.00, 'steel_brushed', n=10, rot=(0, 90, 0))
        p.cyl((-0.16, y, zr - 0.02), 0.021, 0.88, 'steel_brushed', n=10, rot=(0, 90, 0))
        for bx in (-0.62, 0.30):
            p.cyl((bx + 0.04, y, zr + 0.065), 0.021, 0.16, 'steel_brushed', n=10, rot=(-28, 0, 0))
        # vertical support legs from the rail down to the bed frame with clamps
        for bx in (-0.50, 0.24):
            p.cyl((bx, y - sy * 0.005, (zr - 0.04 + 0.47) / 2 + 0.02), 0.021, zr - 0.40, 'steel_brushed', n=10)
            p.box((bx, sy * (Wd / 2 - 0.02), 0.485), (0.075, 0.055, 0.085), 'bed_frame')
            p.box((bx, y - sy * 0.01, zr - 0.06), (0.085, 0.035, 0.045), 'bed_frame')
        # little pivot latches
        for bx in (-0.62, 0.30):
            p.box((bx, y - sy * 0.002, zr + 0.02), (0.045, 0.03, 0.055), 'bed_panel')
    # head & foot ID plate lugs, underframe diagonal stays
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box((sx * (L / 2 - 0.03), sy * (Wd / 2 - 0.045), 0.42), (0.05, 0.05, 0.05), 'bed_frame')
    return p


BUILDERS = [c01_floor, c02_wall, c03_wall_door, c04_corner, c05_door_leaf, p06_reception,
            p07_medicine_shelf, p08_dispensary_counter, p09_waiting_chair_row, p10_folding_screen, p11_hospital_bed]
META = [
 ('01', 'floor_5m', 'ENV-EXP02-HOSP-FLOOR-5M', '5m 地砖 5×5×0.30', 'floor', 'S'),
 ('02', 'wall_standard_5m', 'ENV-EXP02-HOSP-WALL-5M', '通用直墙 5×0.30×12.9', 'wall', 'S'),
 ('03', 'wall_door_5m', 'ENV-EXP02-HOSP-WALL-DOOR-5M', '门墙 5×0.30×12.9 门洞 2.2×2.5', 'wall', 'S'),
 ('04', 'corner_post', 'ENV-EXP02-HOSP-CORNER-5M', 'L 转角柱 0.3×0.3×12.9', 'wall', 'S'),
 ('05', 'door_leaf', 'ENV-EXP02-HOSP-DOOR-LEAF', '活动门扇 2.2×0.18×2.492（原点铰链边）', 'door', 'S'),
 ('06', 'reception_booth', 'ENV-EXP02-HOSP-RECEPTION', '直角玻璃围合式导诊/收费前台 2.62×1.72×2.30（递物口/四框玻璃围栏/办公椅）', 'decor', 'L'),
 ('07', 'medicine_shelf', 'ENV-EXP02-HOSP-SHELF', '双格开放药品架 1.90×0.42×2.10（钢框铆钉背板/五层瓶盒罐/顶瓶）', 'decor', 'L'),
 ('08', 'dispensary_counter', 'ENV-EXP02-HOSP-DISPENSE', '配药台 2.60×0.64×0.92 + 吊柜 1.46×0.30×0.66（四列门抽/半开门/收音机纸箱红盖罐/壁挂支架）', 'decor', 'L'),
 ('09', 'waiting_chair_row', 'ENV-EXP02-HOSP-CHAIRS', '四连候诊椅 2.24×0.60×0.90（蓝皮圆角壳面/共享钢梁/钢踏板/脚垫）', 'decor', 'M'),
 ('10', 'folding_screen', 'ENV-EXP02-HOSP-SCREEN', '三折医用屏风 1.63×0.58×1.82（钢管圆角框/青绿褶皱帘/合页/脚轮）', 'decor', 'M'),
 ('11', 'hospital_bed', 'ENV-EXP02-HOSP-BED', '病床 2.05×0.96×1.04（圆角钢管床架/床头尾板/双侧镀铬护栏/枕/白被单/蓝毯/脚轮）', 'decor', 'M'),
]

KIT = {}
for fn, meta in zip(BUILDERS, META):
    piece = fn()
    me = D.meshes.new(f'{meta[0]} {meta[1]}')
    # drop unused placeholder vertices: rebuild compactly from faces
    used = {}
    verts = []; faces = []
    for f in piece.f:
        nf = []
        for vi in f:
            if vi not in used:
                used[vi] = len(verts); verts.append(piece.v[vi])
            nf.append(used[vi])
        faces.append(tuple(nf))
    me.from_pydata(verts, [], faces); me.update()
    layer = me.uv_layers.new(name='AtlasUV')
    for poly, quad, st in zip(me.polygons, piece.uvs, piece.sty):
        for li, (u, v) in zip(poly.loop_indices, quad):
            layer.data[li].uv = (u, v)
        poly.material_index = 1 if st == 'Glass' else 0
    me.materials.append(MAT); me.materials.append(GLASS)
    try:
        me.shade_smooth() if False else None
    except Exception:
        pass
    KIT[meta[0]] = (me, meta)

def place(coll, no, loc, rot_z_deg=0.0, name=None, linked=True):
    me, meta = KIT[no]
    ob = D.objects.new(name or f'{no} {meta[3]}', me if linked else me.copy())
    coll.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (0, 0, radians(rot_z_deg))
    ob['no'] = no; ob['slug'] = meta[1]; ob['asset_id'] = meta[2]; ob['zh'] = meta[3]; ob['family'] = meta[4]
    ob['tier'] = meta[5]; ob['stage'] = 'S2 review only v005'; ob['runtime_integrated'] = False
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

def camera(coll, name, loc, target, span, scene, ortho=True, lens=35.0):
    d = D.cameras.new(name); d.type = 'ORTHO' if ortho else 'PERSP'
    if ortho:
        d.ortho_scale = span
    else:
        d.lens = lens
    o = D.objects.new(name, d); coll.objects.link(o); o.location = loc
    o.rotation_euler = (V(target) - V(loc)).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = o
    return o

# ================================================================= scene 01: room
room = ctx.scene
room.name = '01 · 3F 门诊 · 整房'
room.unit_settings.system = 'METRIC'; room.unit_settings.scale_length = 1.0
room.render.engine = 'CYCLES'; room.cycles.samples = 48; room.cycles.use_denoising = True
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

# --- 6 hero props (v005 layout)
place(c_furn, '06', (1.6, 11.25, 0.0), 0)                # rectangular glass reception booth, north wall centre, staff enters from behind
place(c_furn, '08', (-8.2, 11.72, 0.0), 0)               # dispensary base + wall-hung cabinet, north wall left, facing room
place(c_furn, '07', (-12.05, 5.0, 0.0), 90)              # medicine shelf against west wall
place(c_furn, '09', (-7.3, 5.6, 0.0), 180)               # waiting row 1 (facing the desk)
place(c_furn, '09', (-7.3, 2.0, 0.0), 180)               # waiting row 2
place(c_furn, '10', (7.2, 1.6, 0.0), 70)                 # folding screen east side
place(c_furn, '11', (9.0, 7.6, 0.0), 90)                 # bed 1 (head at -Y)
place(c_furn, '11', (9.0, 4.2, 0.0), 90)                 # bed 2

add_light(c_light, 'Key · 顶光', 'AREA', (0, 0, 12.0), 2600, (0.84, 0.93, 1.0), 11, (0, 0, 0))
add_light(c_light, 'Fill · 西南冷补', 'AREA', (-8, -9, 8), 1000, (0.6, 0.8, 0.86), 6, (0, 0, 1.2))
add_light(c_light, 'Fill · 东北补光', 'AREA', (8, 8, 8), 700, (0.78, 0.88, 0.96), 6, (0, 5, 1.0))
add_light(c_light, 'Door · 门外走廊光', 'POINT', (0, -17.0, 2.8), 500, (0.72, 0.88, 0.94), 0.6)
for lx, ly in ((-5, 6), (5, 6), (-5, -5), (5, -5)):
    add_light(c_light, 'Tube', 'POINT', (lx, ly, 5.0), 170, (0.82, 0.96, 0.9), 0.35)
world = D.worlds.new('Hospital'); world.use_nodes = True
bg = world.node_tree.nodes.get('Background')
bg.inputs[0].default_value = (0.02, 0.03, 0.035, 1); bg.inputs[1].default_value = 0.35
room.world = world
camera(c_light, 'Cam · 整房俯瞰', (10, -14, 66), (0, -0.5, 0.0), 35.0, room)
cam_recep = camera(c_light, 'Cam · 06 直角前台 近景', (1.6, 4.2, 2.9), (1.6, 11.2, 1.25), 3.9, room, ortho=False, lens=30.0)
room.camera = next(ob for ob in c_light.objects if ob.name == 'Cam · 整房俯瞰')

# ================================================================= scene 02: kit
kit = D.scenes.new('02 · 全部组件 | 01–11')
kit.render.engine = 'CYCLES'; kit.cycles.samples = 40
kit.render.resolution_x, kit.render.resolution_y = 1700, 1050
kit.render.image_settings.file_format = 'PNG'
kit.view_settings.view_transform = 'AgX'; kit.view_settings.look = 'AgX - Medium High Contrast'
kc = col(kit, '组件库 · 逐件可编辑')
positions = {'01': (-9.4, 1.0, 0.0), '02': (-6.3, 1.0, 0.0), '03': (-3.7, 1.6, 0.0), '04': (-3.7, 0.2, 0.0), '05': (-6.3, 2.3, 0.0),
             '06': (-0.4, 3.0, 0.0), '08': (0.6, -2.4, 0.0), '07': (4.8, 3.2, 0.0), '09': (4.6, 1.2, 0.0), '10': (8.6, 3.0, 0.0), '11': (9.4, -1.6, 0.0)}
for meta in META:
    place(kc, meta[0], positions[meta[0]], 0, name=f'{meta[0]} · {meta[3]}')
kt_c = col(kit, '图册 · 相机与灯光')
add_light(kt_c, 'KitKey', 'AREA', (0, -12, 15), 4200, (0.94, 0.97, 1.0), 16, (0, 0, 1.0))
add_light(kt_c, 'KitFill', 'AREA', (10, 8, 9), 1800, (0.8, 0.88, 1.0), 9, (0, 0, 1.0))
add_light(kt_c, 'KitKey2', 'AREA', (-10, 6, 8), 1400, (1.0, 0.95, 0.9), 8, (0, 2, 1.0))
kit.world = world
xs = []; ys = []; zs = []
for o in kc.objects:
    if o.type == 'MESH':
        for c in o.bound_box:
            w = V(c) + o.location; xs.append(w.x); ys.append(w.y); zs.append(w.z)
cxs, cys, czs = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, (min(zs) + max(zs)) / 2
span = max(max(xs) - min(xs), (max(ys) - min(ys)) * 1.55) * 1.06
camera(kt_c, 'KitCam', (cxs + 1.5, cys - 20, czs + 12.5), (cxs, cys, czs + 0.1), span, kit)

# ================================================================= scene 03: door group
rail = D.scenes.new('03 · 门组试拼')
rail.render.engine = 'CYCLES'; rail.cycles.samples = 24
rail.render.resolution_x, rail.render.resolution_y = 1300, 950
rail.render.image_settings.file_format = 'PNG'
rail.view_settings.view_transform = 'AgX'; rail.view_settings.look = 'AgX - Medium High Contrast'
rc = col(rail, '门组 · 墙 + 闭合扇 / 开启扇')
for i, x in enumerate((-5.5, 0.0, 5.5)):
    place(rc, '03', (x, 0, 0), 0, name=f'门墙 {i + 1}')
    if i == 0:
        d = place(rc, '05', (x - 1.1, -0.12, 0), 0, name='门扇 · 闭合'); d['door_state'] = 'closed'
    elif i == 1:
        d = place(rc, '05', (x - 1.1 - 1.7, -0.12, 0), 0, name='门扇 · 平推开 1.7 m'); d['door_state'] = 'open'
    else:
        d = place(rc, '05', (x - 1.1, -0.12, 0), 0, name='门扇 · 向外旋开 70°', linked=False)
        d.data = d.data.copy()
        d.data.transform(Matrix.Translation((1.1, 0, 0)))
        d.rotation_euler = (0, 0, radians(-70))
        d['door_state'] = 'open 70deg'
rt_c = col(rail, '灯光与相机')
add_light(rt_c, 'RailKey', 'AREA', (0, -8, 9), 2200, (0.92, 0.96, 1.0), 10, (0, 0, 2.0))
rail.world = world
camera(rt_c, 'RailCam', (0, -20, 12), (0, 0, 2.2), 19.0, rail)

for sc in (room, kit, rail):
    sc['level_id'] = 'expedition_02'
    sc['stage'] = 'S2 | hospital_3f_s2_v005 | art only'
    sc['review'] = '带色整房审阅 · 无运行逻辑 · 未导出'
    sc['runtime_integrated'] = False
room['asset_family'] = 'exp02_hospital_h129_study'
room['component_count'] = len(META)
room['wall_height_m'] = H
ctx.window.scene = room
DEST.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(DEST), compress=True)
print('SAVED', DEST, 'objects', len(D.objects), 'tris', sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in D.objects if o.type == 'MESH'))
