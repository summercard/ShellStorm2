extends SceneTree
## 远征01 组件图集重建 · 游戏内渲染验证
## 加载指定房间的正式静态场景，架透视相机拍一张实景图。

const ROOM_ROOT := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/"

var _out := ""
var _camera: Camera3D
var _room: Node3D
var _frames := 0
var _target := "room_02"


func _initialize() -> void:
	_out = OS.get_environment("SS_KIT_CAPTURE_DIR").replace("\\", "/").simplify_path()
	if _out.is_empty() or not DirAccess.dir_exists_absolute(_out):
		printerr("KIT_CAPTURE_ERROR: SS_KIT_CAPTURE_DIR required")
		quit(1)
		return
	var t := OS.get_environment("SS_KIT_ROOM")
	if not t.is_empty():
		_target = t

	var scene_path := ROOM_ROOT + "f00_%s_static_layout.tscn" % _target
	if not ResourceLoader.exists(scene_path):
		printerr("KIT_CAPTURE_ERROR: no scene ", scene_path)
		quit(1)
		return
	var packed: PackedScene = load(scene_path)
	_room = packed.instantiate() as Node3D
	root.add_child(_room)

	# 静态场景本身不带灯光（房间顶灯 light_enabled=false）→ 补一组摄影棚光
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.042, 0.055)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.36, 0.46)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	for spec in [
		[Vector3(1, 1.4, 1), 1.0, Color(1.0, 0.96, 0.90)],
		[Vector3(-1, 0.8, 0.6), 0.45, Color(0.72, 0.86, 1.0)],
		[Vector3(0.2, 0.5, -1), 0.35, Color(0.80, 0.90, 1.0)],
	]:
		var dl := DirectionalLight3D.new()
		dl.light_color = spec[2]
		dl.light_energy = spec[1]
		dl.shadow_enabled = spec[1] >= 1.0
		root.add_child(dl)
		var d: Vector3 = (spec[0] as Vector3).normalized()
		dl.global_position = -d * 40.0
		dl.look_at(Vector3.ZERO, Vector3.UP)

	_camera = Camera3D.new()
	_camera.fov = 42.0
	root.add_child(_camera)
	_camera.current = true
	print("KIT_CAPTURE_READY room=", _target)


func _process(_dt: float) -> bool:
	_frames += 1
	if _frames == 6:
		_frame_camera()
	if _frames < 26:
		return false
	var img := root.get_viewport().get_texture().get_image()
	var p := _out + "/kit_capture_%s.png" % _target
	img.save_png(p)
	print("KIT_CAPTURE_SAVED ", p)
	return true


func _all_meshes() -> Array:
	var out: Array = []
	var stack: Array[Node] = [_room]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			out.append(n)
		for ch in n.get_children():
			stack.append(ch)
	return out


func _hide_matching(needle: String) -> int:
	var n := 0
	for m in _all_meshes():
		if m.name.to_lower().contains(needle.to_lower()):
			m.visible = false
			n += 1
	return n


func _frame_camera() -> void:
	# 取房间包围盒
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	var stack: Array[Node] = [_room]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var ab: AABB = mi.mesh.get_aabb()
			for ix in [ab.position.x, ab.position.x + ab.size.x]:
				for iy in [ab.position.y, ab.position.y + ab.size.y]:
					for iz in [ab.position.z, ab.position.z + ab.size.z]:
						var w: Vector3 = mi.global_transform * Vector3(ix, iy, iz)
						mn = mn.min(w)
						mx = mx.max(w)
		for ch in n.get_children():
			stack.append(ch)
	if mn.x > 1e8:
		mn = Vector3(-15, 0, -15)
		mx = Vector3(15, 12, 15)
	var ctr := (mn + mx) * 0.5
	var size := mx - mn
	# 相机放到房间内部上方，斜向下看（房间有墙，外部视角会被墙挡）
	# 盒子中心的地面高度（房间地板 y≈0），从地面往上拍，避开顶棚
	var floor_y: float = mn.y
	var span: float = max(size.x, size.z)
	_camera.global_position = Vector3(ctr.x + span * 0.42, floor_y + span * 0.55, ctr.z + span * 0.42)
	_camera.look_at(Vector3(ctr.x, floor_y + 1.2, ctr.z), Vector3.UP)
	_camera.fov = 58.0
	_camera.far = 400.0
	var env2 := get_root().get_viewport().world_3d.environment
	if env2 != null:
		env2.ambient_light_energy = 0.9
	# 调试：SS_KIT_HIDE=名字片段 可隐藏指定节点
	var hide_needle := OS.get_environment("SS_KIT_HIDE")
	if not hide_needle.is_empty():
		var hidden := _hide_matching(hide_needle)
		print("KIT_CAPTURE_HIDE ", hide_needle, " -> ", hidden)
	# 顶棚/墙会挡视线：直接隐藏非组件节点里的天花板类
	for n in _all_meshes():
		var nm2: String = n.name.to_lower()
		if nm2.contains("ceiling") or nm2.contains("顶棚") or nm2.contains("deck"):
			n.visible = false
	print("KIT_CAPTURE_FRAME ctr=", ctr, " size=", size, " campos=", _camera.global_position)
