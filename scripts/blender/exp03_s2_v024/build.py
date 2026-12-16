# A 3x3 room from the existing 15-m template. S and E use the saved door slots, not the illustrative unused N port.
# One scene with actual per-component objects, not hidden originals at (0,0,0).
# A useful saved opening angle even with overlays, thumbnail loading and render previews switched off.

"""Blender, factory startup, source only. Invoke with -- <job> <new master.blend>."""
import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from interiors import *

def setup(sc, name, size):
    sc.name = name
    sc.unit_settings.system = 'METRIC'
    sc.unit_settings.scale_length = 1.0
    sc.unit_settings.length_unit = 'METERS'
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 32
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 5
    sc.cycles.diffuse_bounces = 2
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGB'
    sc.render.film_transparent = False
    sc.render.use_file_extension = True
    world = D.worlds.new('Maison · ' + name[:2])
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get('Background')
    bg.inputs[0].default_value = (0.037, 0.026, 0.042, 1)
    bg.inputs[1].default_value = 0.52
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Medium High Contrast'
    sc.view_settings.exposure = 0.03
    sc['level_id'] = 'expedition_03'
    sc['stage'] = 'S2 | v024 | art only'
    sc['review'] = '带色源审阅 · 无运行逻辑 · 未导出'
    sc['runtime_integrated'] = False
    sc['atlas_revision'] = read(JOB / 'review.json')['maps']['albedo']['layout_sha256']
    sc['asset_family'] = 'exp03_h129_study'
    sc['vertical_datum'] = 'walk plane Z=0, floor base=-0.10, lower/upper cut=3.250195, crown=12.9'
    sc['source_door'] = 'SOUTH+EAST (author room sample); east EXIT stays shut'
    sc['reviewable'] = 'This is an art study. Door tracks use actual endpoint locations with flush meeting stiles.'
    return sc
setup(room, '01 · 公馆整房 | 空间审阅', (1900, 1696))
gallery = setup(D.scenes.new('kit'), '02 · 全部组件 | 01–42', (1920, 1650))
rail = setup(D.scenes.new('rail'), '03 · 门组试拼 | 1关 32开', (1860, 1360))

def group(parent, name):
    c = D.collections.new(name)
    parent.children.link(c)
    return c

def obj(c, n, d):
    o = D.objects.new(n, d)
    c.objects.link(o)
    return o

def camera(sc, c, n, pos, target, span, active=True, persp=False):
    d = D.cameras.new(n)
    d.type = 'PERSP' if persp else 'ORTHO'
    d.ortho_scale = span
    d.lens = span if persp else 48
    d.clip_start = 0.05
    d.clip_end = 350
    o = obj(c, n, d)
    o.location = pos
    o.rotation_euler = (V(target) - V(pos)).to_track_quat('-Z', 'Y').to_euler()
    d.passepartout_alpha = 1
    if active:
        sc.camera = o
    return o

def light(c, n, xyz, energy, col, r, aim=None):
    d = D.lights.new(n, 'AREA' if aim else 'POINT')
    d.energy = energy
    d.color = col
    o = obj(c, n, d)
    o.location = xyz
    if aim:
        d.shape = 'DISK'
        d.size = r
        o.rotation_euler = (V(aim) - V(xyz)).to_track_quat('-Z', 'Y').to_euler()
    else:
        d.shadow_soft_size = r
    return o

def keylight(c, amount=1):
    light(c, 'Top | 柔光', (-1.2, -0.2, 8.5), 1470 * amount, (1, 0.736, 0.545), 8, (0, 1, 0))
    light(c, 'Fill | 冷侧光', (6.8, 4.5, 8.1), 1050 * amount, (0.56, 0.68, 1), 6, (0, 0, 0))
    light(c, 'Edge | 夜窗', (-7.4, 7.31, 3.38), 303 * amount, (0.34, 0.49, 1), 2.48, (-3.4, 1.53, 0.06))
    light(c, 'Front | 门边反光', (0, -11.4, 5), 375 * amount, (0.88, 0.65, 0.66), 6, (0, -7, 1.0))
lo = group(room.collection, '01  ·  结构 / 地板与下墙')
hi = group(room.collection, '02  ·  上墙 / 全高见场景04')
hi.hide_viewport = False
hi.hide_render = False
room.view_layers[0].layer_collection.children[hi.name].exclude = True
fol = {s: group(room.collection, f'{i + 3:02}  ·  ' + s) for i, s in enumerate(['北壁与炉台', '会客区', '四柱床套间', '书房与行李', '东北盥洗间', '双滑门 / 东侧常闭', '相机与灯光'])}
lights = fol['相机与灯光']
GR = group(gallery.collection, '图册 · 正交相机与照明')
track = group(rail.collection, '试拼场 · 普通门 / Boss 门')
tl = group(rail.collection, '试拼场 · 灯光与相机')
assets = {}
parts = {}
inst = []
count = collections.Counter()
for i, m in SPEC.items():
    parts[i] = ['Low', 'High'] if 4 <= i <= 8 else ['Left', 'Right'] if i in [9, 10] else ['A']
    assets[i] = {p: make(i, p) for p in parts[i]}
    total = sum((len(d.loop_triangles) for d in assets[i].values()))
    assert total <= m['max_source_tris'], (i, total)

def place(n, x, y, z=0, yaw=0, *, section=None, where='room', prefix=None, opened=False, animate=False):
    cfg = SPEC[n]
    count[where, n] += 1
    index = count[where, n]
    prefix = prefix or {'room': 'R', 'kit': 'K', 'rail': 'T'}[where]
    code = f"{prefix}{n:02}.{index:02} {cfg['zh']}"
    target = section if section is not None else lo
    root = obj(target, code, None)
    root.empty_display_type = 'PLAIN_AXES'
    root.empty_display_size = 0.077
    root.location = (x, y, z)
    root.rotation_euler.z = radians(yaw)
    root['no'] = n
    root['slug'] = cfg['slug']
    root['asset_id'] = cfg['id']
    root['status'] = 'review-only / no live replacement'
    root['version'] = 'v024'
    root['role'] = where
    root['family'] = cfg['family']
    root['collision_owner'] = cfg['collision']
    root['source_origin'] = 'Z-up, front -Y, +X/+Y L at corner'
    root['door_state'] = 'open' if opened else 'closed'
    root['room_version'] = 'r8'
    root['source_only'] = True
    for part, d in assets[n].items():
        c = hi if where == 'room' and part == 'High' else target
        body = obj(c, code + ' · ' + part, d)
        body.parent = root
        body['part'] = part
        body['no'] = n
        body['asset_id'] = cfg['id']
        body['geometry'] = 'linked editable local mesh'
        if n in (9, 10):
            width = 2.2 if n == 9 else 3
            s = -1 if part == 'Left' else 1

            def pose(f, park=None):
                body.location = (s * (width / 4 + width * 0.525 * f), -0.23 * (f if park is None else park) - (0.008 if s == 1 else 0), 0)
            if animate:
                for a, frac, park in [(1, 0, 0), (7, 0, 0), (15, 0, 1), (32, 1, 1), (56, 1, 1), (72, 0, 1), (80, 0, 0)]:
                    pose(frac, park)
                    body.keyframe_insert(data_path='location', frame=a, group='开闭位置')
            else:
                pose(1 if opened else 0)
    if where == 'room':
        inst.append(dict(n=n, key=code, xyz=[x, y, z], yaw=yaw, group=target.name, opened=opened))
    return root
for x in [-5, 0, 5]:
    for y in [-5, 0, 5]:
        place(3 if x == y == 5 else 1, x, y, -0.1)
for x, y, ang in [(-7.5, -7.5, 0), (7.5, -7.5, 90), (7.5, 7.5, 180), (-7.5, 7.5, 270)]:
    place(7, x, y, 0, ang)
place(4, 0, 7.5)
place(4, -7.5, 0, 0, 90)
place(5, 0, -7.5, 0, 180)
place(5, 7.5, 0, 0, -90)
do = fol['双滑门 / 东侧常闭']
place(9, 0, -7.5, 0, 180, section=do, opened=True)
east = place(9, 7.5, 0, 0, -90, section=do)
east['usage'] = 'EXIT · closed, interaction owned by game'

def zone(name):

    def add(n, x, y, z=0, yaw=0):
        return place(n, x, y, z, yaw, section=fol[name])
    return add
p = zone('北壁与炉台')
xf = -0.65
p(11, xf, 6.802)
p(25, xf, 7.201, 1.929)
for s in (-1, 1):
    p(26, xf + s * 2.144, 7.232, 1.175)
    p(27, xf + s * 1.3, 6.693, 1.88)
    p(22, xf + s * 2.123, 5.367)
    light(lights, 'Candle · 烛光', (xf + s * 1.3, 6.58, 2.55), 36, (1, 0.412, 0.112), 0.17)
p(42, -5.246, 7.35, 0.9)
p(12, -5.246, 6.958, 0.129)
light(lights, 'Hearth · 炉火', (xf, 6.379, 0.654), 83, (1, 0.172, 0.019), 0.221)
light(lights, 'Hearth · 余晖', (xf, 5.995, 1.294), 51, (1, 0.297, 0.078), 0.427)
p = zone('会客区')
cx = -0.52
cy = 2.193
p(23, cx, 1.72)
z = 0.029
for s in (-1, 1):
    p(13, cx + s * 1.62, cy, z, -s * 90)
p(29, cx, cy, z, 90)
p(34, cx + 0.038, cy - 0.495, z + 0.577, 12)
p(35, cx - 0.01, cy + 0.42, z + 0.577)
p(28, -1.482, -0.514, z, 164)
p(24, 0, -5.58)
p = zone('四柱床套间')
p(40, -5.205, 1.63)
p(14, -5.831, 1.63, z, 90)
p(17, -6.906, -3.969, 0, 90)
p(25, -7.201, 1.16, 1.546, 90)
for y in [0.101, 3.159]:
    p(30, -6.678, y, z, 90)
    p(21, -6.683, y, z + 0.61)
    light(lights, 'Bed · 床前灯', (-6.465, y, 1.326), 51, (1, 0.497, 0.191), 0.244)
p = zone('书房与行李')
p(40, 4.889, -3.717)
p(31, 4.769, -3.723, z, 90)
p(32, 5.763, -3.831, z, -76)
p(21, 4.765, -3.031, z + 0.847)
p(33, 4.77, -3.65, z + 0.847, 99)
p(34, 4.765, -4.322, z + 0.847, 81)
light(lights, 'Desk · 书案', (4.663, -2.864, 1.68), 55, (1, 0.492, 0.149), 0.194)
p(16, 5.668, 2.098, 0, 0)
p(36, 6.578, -6.702)
p(41, 3.798, -6.504, 0, 0)
p(41, -4.511, -6.414, 0, -9)
p(25, 7.201, -4.397, 1.44, -90)
p = zone('东北盥洗间')
p(38, 2.5, 4.845, 0, 90)
p(39, 5, 2.5)
p(18, 5.615, 6.268, 0, -32)
p(19, 6.914, 4.07, 0, -90)
p(37, 3.253, 6.791)
light(lights, 'Wash · 瓷面反光', (4.663, 5.776, 3.611), 122, (0.57, 0.716, 1), 1.39)
for x, y, angle, h in [(-3.09, -7.35, 180, 1.963), (3.09, -7.35, 180, 1.963), (-7.35, -1.759, 90, 1.924), (7.35, -2.938, -90, 1.954), (4.224, 7.35, 0, 1.928), (7.35, 5.438, -90, 1.941)]:
    p = zone('东北盥洗间' if y > 4 else '书房与行李')
    p(20, x, y, h, angle)
    light(lights, 'Sconce · 壁灯', (x + 0.564 * sin(radians(angle)), y - 0.564 * cos(radians(angle)), h + 0.519), 58, (1, 0.428, 0.13), 0.233)
keylight(lights)
hero = camera(room, lights, 'A  /  整房 · 默认视角', (0, -15.77, 32.3), (0, 0.07, 1.39), 18.97)
camera(room, lights, 'B  /  炉台细节', (1.196, -2.512, 3.519), (-0.695, 6.8, 1.787), 46, False, True)
camera(room, lights, 'C  /  顶视', (0, 0, 29), (0, 0, 0), 18.9, False)
camera(room, lights, 'D  /  入口斜视', (9.71, -16.47, 23.69), (0, 0, 1.114), 23.4, False)
camera(room, lights, 'E  /  软装与窗', (2.511, -5.462, 7.555), (-3.648, 3.497, 0.776), 39, False, True)
for n in SPEC:
    ix = (n - 1) % 7
    iy = (n - 1) // 7
    col = group(gallery.collection, f"{n:02}   {SPEC[n]['zh']}   /   {SPEC[n]['slug']}")
    x = (ix - 3) * 8.25
    y = 19.0 - iy * 8.2
    if n == 7:
        x -= 2.5
        y -= 2.5
    place(n, x, y, 0, section=col, where='kit')
camera(gallery, GR, 'Library · 42', (2, -24, 89), (0, -0.74, 2), 65.5)
light(GR, 'Library key', (-13, -10, 29), 28500, (1, 0.92, 0.85), 24, (0, 0, 0))
light(GR, 'Library fill', (21, 5, 18), 16900, (0.75, 0.81, 1), 20, (0, 2, 0))
for x, w, d in [(-4.33, 5, 9), (4.33, 8, 10)]:
    place(w, x, 0, section=track, where='rail')
    place(d, x, 0, section=track, where='rail', animate=True)
rail.frame_start = 1
rail.frame_end = 80
rail.frame_set(1)
rail.timeline_markers.new('关闭 / CLOSED', frame=1)
rail.timeline_markers.new('净空 / OPEN', frame=32)
rail.timeline_markers.new('复位 / RETURN', frame=80)
camera(rail, tl, '普通门与 Boss 门', (0, -18, 2.6), (0, 0, 2.6), 15.3)
for nm, pos, fr in [('普通门 | 正面', (-4.33, -9, 1.6), False), ('仪式门 | 正面', (4.33, -9, 1.6), False)]:
    camera(rail, tl, nm, pos, (pos[0], 0, pos[2]), 6.26, fr)
light(tl, 'Track key', (0, -6, 6.23), 1680, (1, 0.774, 0.59), 6, (0, 0, 1))
light(tl, 'Track fill', (0, 5, 6), 1390, (0.75, 0.834, 1), 7, (0, 0, 1))
full = setup(D.scenes.new('whole'), '04 · 结构全高 | 12.90 m', (1750, 1650))
for c in room.collection.children:
    if c != lights:
        full.collection.children.link(c)
fl = group(full.collection, '全高 · 检查相机')
camera(full, fl, '完整墙高', (17, -30, 36), (0, 0, 6.41), 29.8)
light(fl, 'Softbox · 立面', (-8, -17, 19), 4780, (1, 0.79, 0.63), 11, (0, 0, 5))
light(fl, 'Fill · 顶光', (12, 7, 20), 3880, (0.76, 0.82, 1), 10, (0, 0, 1))
light(fl, 'Fill · 室内', (0, 0, 10), 1240, (1, 0.88, 0.69), 5, (0, 0, 0))
light(fl, '右侧轮廓', (17, -6, 12), 2320, (0.88, 0.92, 1), 8, (0, 0, 6))
for sc in [room, gallery, rail, full]:
    sc.render.filepath = '//' + sc.name[:2] + '_preview.png'
    sc.frame_set(1)
    sc.view_layers[0].update()
    sc.render.image_settings.color_depth = '8'
ctx.window.scene = room
for screen in D.screens:
    for ar in screen.areas:
        if ar.type == 'VIEW_3D':
            sp = ar.spaces.active
            sp.clip_end = 1100
            sp.overlay.show_overlays = False
            sp.shading.type = 'SOLID'
            sp.shading.light = 'STUDIO'
            sp.shading.color_type = 'TEXTURE'
            sp.shading.show_cavity = True
            sp.shading.cavity_type = 'BOTH'
            sp.shading.show_object_outline = False
            sp.shading.show_shadows = True
            sp.shading.curvature_ridge_factor = 1.21
            sp.shading.studio_light = 'paint.sl'
            rv = sp.region_3d
            rv.view_distance = 16.0
            rv.view_location = (0, 0, 1.1)
            rv.view_rotation = hero.rotation_euler.to_quaternion()
            rv.view_perspective = 'ORTHO'
            sp.lens = 50
            rv.view_perspective = 'CAMERA'
            rv.view_camera_zoom = 4
            sp.camera = hero
            sp.use_local_camera = False
        if ar.type == 'OUTLINER':
            ar.spaces.active.show_restrict_column_viewport = True
            ar.spaces.active.show_restrict_column_render = True
for ob in ctx.selected_objects:
    ob.select_set(False)
ctx.view_layer.objects.active = None
D.texts.new('00_从这里开始.txt').write('无限公馆 / S2 v024\n右上角场景下拉选择 01 整房、02 全部组件、03 门组试拼。\n01 默认剖看：选择场景 04 查看完整 12.90 m 墙；小键盘 0 看构图，F12 渲染预置灯光。\n02 每件在自己的集合。选中网格 Tab 编辑；同名网格与整房共享，无需外部模型库。\n03 时间轴：1 关 / 32 开 / 80 关。仅验证门组；入口房东侧 EXIT 保持关闭。\n只用于 Blender 评审，当前关卡与存档未换。\n')
D.texts.new('01_组件索引.json').write(json.dumps(P, ensure_ascii=False, indent=1))
D.texts.new('02_分区.json').write(json.dumps(W, ensure_ascii=False, indent=1))
D.texts.new('03_摆位.json').write(json.dumps(inst, ensure_ascii=False, indent=1))
ctx.view_layer.update()
print('AUTHOR', len(assets), len(inst), len(D.objects), sum((len(d.loop_triangles) for m in assets.values() for d in m.values())), ctx.window.scene.name)
bpy.ops.wm.save_as_mainfile(filepath=str(DEST), check_existing=True, compress=True, relative_remap=False)
