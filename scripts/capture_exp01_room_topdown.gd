extends SceneTree
## 远征01 房间顶视图截图探针（一次性交付物，不进游戏运行路径）。
##
## 用途：给「刷怪图鉴」网页提供**真美术**的俯视底图，替代手绘示意方块。
## 做法：逐个加载 `room_instances/expedition_01/f00_<room>_static_layout.tscn`，
##       摆一台**正交**相机在正上方朝下、按房间 AABB 自动定尺寸，抓帧存 PNG。
##
## 关键约束（都是踩过的坑）：
##   · 必须**隐藏顶板/屋顶/吊顶**，否则俯视只看得到板面。
##   · 必须自建 `WorldEnvironment` + 正上方平行光：房间 tscn 不含环境，纯黑。
##   · 正交相机朝下不能用 `look_at`（up 与视线共线会退化），直接写 rotation。
##   · 不能 `--headless`：dummy 渲染驱动截不到画面，必须开真窗口。
##   · **授权帧 ≠ 运行时帧**：`metadata/authored_template_rotation_deg` 声明了 tscn
##     自身是以哪个朝向烘焙的（room_01 是 270°）。不把几何转回 floor_00 的坐标系，
##     俯视图的长宽就和 `size_m` 对不上（45×40 的房会渲成 40×45），
##     标注就必然错位。故实例化后按 `room_rotation_deg - authored_rotation_deg` 摆正。
##
## 用法（工程根目录，必须真窗口）：
##   Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1600x1600 \
##       --script scripts/capture_exp01_room_topdown.gd

const OUT_DIR := "res://outputs/exp01_topdown"
const ROOM_ROOT := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/"

## 房 id → [场景文件, floor_00 里的 template_rotation_deg]
const ROOMS := {
	"entry": ["f00_start_static_layout.tscn", 0.0, 15.0, 15.0],
	"room_01": ["f00_room_01_static_layout.tscn", 0.0, 45.0, 40.0],
	"room_02": ["f00_room_02_static_layout.tscn", 0.0, 40.0, 30.0],
	"room_03": ["f00_room_03_static_layout.tscn", 0.0, 30.0, 40.0],
	"room_04": ["f00_room_04_static_layout.tscn", 0.0, 45.0, 40.0],
	"room_05": ["f00_room_05_static_layout.tscn", 0.0, 30.0, 60.0],
	"room_06": ["f00_room_06_static_layout.tscn", 90.0, 40.0, 30.0],
	"room_07": ["f00_room_07_static_layout.tscn", 0.0, 25.0, 25.0],
	"room_08": ["f00_room_08_static_layout.tscn", 90.0, 45.0, 40.0],
	"room_09": ["f00_room_09_static_layout.tscn", 0.0, 30.0, 40.0],
	"room_10": ["f00_room_10_static_layout.tscn", 90.0, 40.0, 30.0],
	"boss": ["f00_boss_room_02_static_layout.tscn", 0.0, 80.0, 100.0],
	"extraction": ["f00_extraction_static_layout.tscn", 0.0, 25.0, 25.0],
}

const SETTLE_FRAMES := 10
## 正交尺寸 = 房间长边 × 该倍率。留一点墙外空白，便于看出边界。
## 正交边长 = 房间长边 + 该边距（米，单侧）。
## 为什么用固定米数而不是倍率：门外的箭头、标签、圆点要落在画框内，
## 否则烘焙阶段裁剪只能被 1400×1400 的原图边界卡住，标注被切半。
const MARGIN_M := 15.0
const CAM_HEIGHT := 320.0

var _order: Array = []
var _cursor := -1
var _stage_frames := 0
var _waiting_capture := false
var _holder: Node3D
var _cam: Camera3D
var _report: Array = []
var _pending_room := ""
var _pending_node: Node3D
var _pending_span := 0.0
var _pending_center := Vector2.ZERO
var _pending_size := Vector2.ZERO


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_order = ROOMS.keys()
	_holder = Node3D.new()
	_holder.name = "CaptureHolder"
	root.add_child(_holder)
	_build_world()
	_advance()


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.010)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.91, 0.98)
	env.ambient_light_energy = 1.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	var world := WorldEnvironment.new()
	world.name = "CaptureWorld"
	world.environment = env
	root.add_child(world)

	# 正上方平行光、关阴影：俯拍要的是均匀照亮，投影只会把地面压黑。
	var sun := DirectionalLight3D.new()
	sun.name = "CaptureSun"
	sun.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.shadow_enabled = false
	root.add_child(sun)

	# 补一盏斜射光，让家具侧面有明暗差，避免顶视一片平。
	var fill := DirectionalLight3D.new()
	fill.name = "CaptureFill"
	fill.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
	fill.light_energy = 0.55
	fill.light_color = Color(0.72, 0.82, 1.0)
	fill.shadow_enabled = false
	root.add_child(fill)

	_cam = Camera3D.new()
	_cam.name = "TopDown"
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.current = true
	root.add_child(_cam)


func _advance() -> void:
	_cursor += 1
	for child in _holder.get_children():
		child.queue_free()
	_waiting_capture = false
	if _cursor >= _order.size():
		_write_report()
		quit(0)
		return
	var room_id := str(_order[_cursor])
	var spec: Array = ROOMS[room_id]
	var path := ROOM_ROOT + str(spec[0])
	if not ResourceLoader.exists(path):
		_report.append({"room": room_id, "ok": false, "reason": "missing_scene"})
		_advance()
		return
	var scene := load(path) as PackedScene
	if scene == null:
		_report.append({"room": room_id, "ok": false, "reason": "load_failed"})
		_advance()
		return
	var room := scene.instantiate() as Node3D
	if room == null:
		_report.append({"room": room_id, "ok": false, "reason": "instantiate_failed"})
		_advance()
		return
	room.name = "Room_" + room_id
	# 转到 floor_00 的坐标系（授权帧可能带 90° 整数倍旋转）。
	var authored := _meta_float(room, "authored_template_rotation_deg", 0.0)
	var delta := fposmod(float(spec[1]) - authored, 360.0)
	if not is_zero_approx(delta):
		room.rotation_degrees.y = delta
	_holder.add_child(room)
	_strip_ceilings(room)
	_stage_frames = 0
	_pending_room = room_id
	_pending_node = room


func _meta_float(node: Node, key: String, fallback: float) -> float:
	if not node.has_meta(key):
		return fallback
	var v: Variant = node.get_meta(key)
	if v is float or v is int:
		return float(v)
	return fallback


## 顶板/屋顶/吊顶一律隐藏 —— 否则正交俯视只能看到板面。
func _strip_ceilings(node: Node) -> void:
	var n := node.name.to_lower()
	if n.contains("ceiling") or n.contains("roof") or n.contains("顶"):
		if node is Node3D:
			(node as Node3D).visible = false
		return
	for child in node.get_children():
		_strip_ceilings(child)


func _process(_delta: float) -> bool:
	if _cursor < 0 or _cursor >= _order.size():
		return false
	_stage_frames += 1
	if _waiting_capture:
		# 抓帧必须等渲染完成：两帧后再取，否则拿到的是上一张房间的画面。
		if _stage_frames < 4:
			return false
		_capture()
		return false
	if _stage_frames < SETTLE_FRAMES:
		return false
	_frame_camera()
	return false


func _frame_camera() -> void:
	var room := _pending_node
	if room == null or not is_instance_valid(room):
		_advance()
		return
	var aabb := _footprint_aabb_local(room)
	if aabb.size == Vector3.ZERO:
		# 深井 Boss 房没有平铺地板砖，退回整棵美术的局部 AABB（取景仍按 size_m）。
		aabb = _local_aabb(room)
	if aabb.size == Vector3.ZERO:
		_report.append({"room": _pending_room, "ok": false, "reason": "empty_aabb"})
		_advance()
		return
	# 取景以 **设计源 size_m** 为准，不以美术 AABB 为准。
	# 美术里门外还有返桥、基座、挂件，AABB 会被撑到 1.5~1.8 倍，
	# 房间在画面里被压小、标注按 size_m 换算就必然错位。
	# 用 size_m 取景 ⇒ 画面里 1 m = 像素恒定，网页标注可以纯按米换算。
	var spec: Array = ROOMS[_pending_room]
	var design_w := float(spec[2])
	var design_h := float(spec[3])
	# 房心 = 地板足迹的**局部**中心。实例原点不一定是房心（部分房型原点落在角上），
	# 直接按原点摆相机会让房间偏出画面，标注也跟着偏。
	var origin := room.global_transform.origin
	var local_center := aabb.get_center()
	_cam.position = Vector3(origin.x + local_center.x, origin.y + aabb.position.y + CAM_HEIGHT, origin.z + local_center.z)
	# -90° X：视线朝下，屏幕上方 = 世界 -Z，屏幕右方 = 世界 +X。
	# 于是 u = x，v = +z（z 越大越靠下），与 floor_00 的 x/z 平面一一对应。
	_cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var span := maxf(design_w, design_h) + MARGIN_M * 2.0
	_cam.size = span
	_cam.near = 1.0
	_cam.far = CAM_HEIGHT * 2.0
	_pending_span = span
	_pending_center = Vector2(local_center.x, local_center.z)   # 局部米：标注按 米 - 房心 换算
	_pending_size = Vector2(design_w, design_h)
	_waiting_capture = true
	_stage_frames = 0


func _capture() -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_report.append({"room": _pending_room, "ok": false, "reason": "empty_image"})
		_advance()
		return
	var out := ProjectSettings.globalize_path(OUT_DIR) + "/" + _pending_room + ".png"
	var err := image.save_png(out)
	_report.append({
		"room": _pending_room,
		"ok": err == OK,
		"file": out,
		"px": [image.get_width(), image.get_height()],
		"world_center_m": [_pending_center.x, _pending_center.y],
		"world_size_m": [_pending_size.x, _pending_size.y],
		"ortho_span_m": _pending_span,
	})
	if err == OK:
		print("[TOPDOWN] %s span=%.1fm aabb=%.1fx%.1fm" % [
			_pending_room, _pending_span, _pending_size.x, _pending_size.y,
		])
	_advance()


## 局部队迹：地板砖并集，但换算到**房间实例的局部坐标**。
func _footprint_aabb_local(node: Node3D) -> AABB:
	var inv := node.global_transform.affine_inverse()
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is VisualInstance3D and (cur as VisualInstance3D).visible:
			var lname := cur.name.to_lower()
			if lname.contains("floor") or lname.contains("ground"):
				var vi := cur as VisualInstance3D
				var box := (inv * vi.global_transform) * vi.get_aabb()
				if first:
					acc = box
					first = false
				else:
					acc = acc.merge(box)
		for child in cur.get_children():
			stack.append(child)
	return acc if not first else AABB()


func _local_aabb(node: Node3D) -> AABB:
	var inv := node.global_transform.affine_inverse()
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is VisualInstance3D and (cur as VisualInstance3D).visible:
			var vi := cur as VisualInstance3D
			var box := (inv * vi.global_transform) * vi.get_aabb()
			if first:
				acc = box
				first = false
			else:
				acc = acc.merge(box)
		for child in cur.get_children():
			stack.append(child)
	return acc if not first else AABB()


## 房间足迹 = **地板砖**的并集。
##
## 为什么不用整棵场景的 AABB：门洞外的返桥、柱基、贴墙挂件会把包围盒撑大
## （实测 room_01 从 45×40 撑到 81×81），相机跟着放大 ⇒ 房间在画面里被压小，
## 而标注是按 `size_m` 换算的 ⇒ 一定错位。地板砖恰好铺满房间投影，最准。
func _footprint_aabb(node: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is VisualInstance3D and (cur as VisualInstance3D).visible:
			var lname := cur.name.to_lower()
			if lname.contains("floor") or lname.contains("ground"):
				var vi := cur as VisualInstance3D
				var box := vi.global_transform * vi.get_aabb()
				if first:
					acc = box
					first = false
				else:
					acc = acc.merge(box)
		for child in cur.get_children():
			stack.append(child)
	# 找不到地板命名（部分手作房用别的叫法）时退回整棵 AABB，宁可小一点也不要空。
	return acc if not first else _world_aabb(node)


func _world_aabb(node: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is VisualInstance3D and (cur as VisualInstance3D).visible:
			var vi := cur as VisualInstance3D
			var box := vi.global_transform * vi.get_aabb()
			if first:
				acc = box
				first = false
			else:
				acc = acc.merge(box)
		for child in cur.get_children():
			stack.append(child)
	return acc if not first else AABB()


func _write_report() -> void:
	var out := ProjectSettings.globalize_path(OUT_DIR) + "/_report.json"
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_report, "  "))
		f.close()
	var ok := 0
	for row in _report:
		if bool((row as Dictionary).get("ok", false)):
			ok += 1
	print("EXP01_TOPDOWN_DONE %d/%d" % [ok, _order.size()])
