extends SceneTree
## 远征00/01正式怪物刷新图的取景工具。只读正式房间PackedScene与目标关卡L2作者数据。
## 由 embed_exp01_atlas_images.py --capture 启动，真渲染，Autoload前隔离存档。
## SS_SPAWN_ATLAS_CAPTURE_DIR 必须指定工程外暂存目录；不保存任何场景变换。

const FLOOR_FORMAT := "res://art_source/design/whitebox/tower_zones/%s/v001/data/floors/floor_00.json"
# 00 按正式装配契约复用01美术；两关Boss底图均取深井结构，不启动动态二阶段。
const ROOM_ROOT := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/"
const SCENE_NAMES := {"entry": "start", "boss": "boss_room_02"}
const MARGIN_M := 15.0
const CAM_HEIGHT := 320.0
const SETTLE_FRAMES := 10
const PORT_TOLERANCE_M := 0.35

var _out_dir := ""
var _level_id := "expedition_01"
var _rooms: Array = []
var _cursor := -1
var _frames := 0
var _framed := false
var _holder: Node3D
var _camera: Camera3D
var _room: Node3D
var _report: Array = []
var _current: Dictionary = {}
var _reactive_vault: Dictionary = {}
var _room_script: Script


func _initialize() -> void:
	_out_dir = OS.get_environment("SS_SPAWN_ATLAS_CAPTURE_DIR").replace("\\", "/").simplify_path()
	var project_root := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
	if _out_dir.is_empty() or not _out_dir.is_absolute_path() or _out_dir.to_lower() == project_root.to_lower() or _out_dir.to_lower().begins_with(project_root.to_lower() + "/"):
		printerr("SPAWN_ATLAS_CAPTURE_ERROR: supply an external staging directory")
		quit(1)
		return
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(_out_dir):
		printerr("SPAWN_ATLAS_CAPTURE_ERROR: real renderer and existing staging directory required")
		quit(1)
		return
	var requested_level := OS.get_environment("SS_SPAWN_ATLAS_LEVEL_ID")
	if not requested_level.is_empty():
		_level_id = requested_level
	if _level_id not in ["expedition_00", "expedition_01"]:
		printerr("SPAWN_ATLAS_CAPTURE_ERROR: unregistered level")
		quit(1)
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FLOOR_FORMAT % _level_id))
	if not data is Dictionary or data.get("level_id") != _level_id or data.get("floor_index") != 0 or not data.get("rooms") is Array or data["rooms"].is_empty():
		printerr("SPAWN_ATLAS_CAPTURE_ERROR: invalid target L2 room list")
		quit(1)
		return
	_rooms = data["rooms"]
	var plan_path := (FLOOR_FORMAT % _level_id).get_base_dir().get_base_dir().path_join("level_plan.json")
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(plan_path))
	_reactive_vault = plan.get("furnishing", {}).get("reactive_vault", {})
	_holder = Node3D.new()
	_holder.name = "AtlasCaptureHolder"
	root.add_child(_holder)
	_build_world()
	_advance.call_deferred()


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
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.shadow_enabled = false
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
	fill.light_energy = 0.55
	fill.light_color = Color(0.72, 0.82, 1.0)
	fill.shadow_enabled = false
	root.add_child(fill)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	root.add_child(_camera)
	_camera.current = true


func _advance() -> void:
	if is_instance_valid(_room):
		_holder.remove_child(_room)
		_room.queue_free()
	_room = null
	_holder.rotation = Vector3.ZERO
	_cursor += 1
	_frames = 0
	_framed = false
	if _cursor >= _rooms.size():
		_finish()
		return
	var row: Dictionary = _rooms[_cursor]
	var key := str(row["key"])
	# Load in the same order as the game. Starting from a lamp prefab first
	# makes Godot resolve the room's own lamp preload recursively.
	if _room_script == null:
		_room_script = load("res://src/world3d/DungeonRoom3D.gd")
	var path := ROOM_ROOT + "f00_%s_static_layout.tscn" % str(SCENE_NAMES.get(key, key))
	_current = {"room": key, "scene": path, "ok": false}
	var scene := load(path) as PackedScene
	if scene == null:
		_fail_room("missing_scene")
		return
	_room = scene.instantiate() as Node3D
	if _room == null:
		_fail_room("invalid_scene_root")
		return
	if key in _reactive_vault.get("rooms", []) and row.get("type", "") != "BOSS":
		# Resolve gameplay dependencies only after Autoload initialization.
		load("res://src/world3d/ReactiveVaultProp3D.gd").bind_layout(_room, _reactive_vault)
	_holder.add_child(_room)
	_strip_ceilings(_room)


func _strip_ceilings(node: Node) -> void:
	# A low, sealed equipment bay is part of the visible room, not the overhead roof.
	if node.get_meta("room08_enclosure_cover", false):
		return
	var n := str(node.name).to_lower()
	if n.contains("ceiling") or n.contains("roof") or n.contains("顶"):
		if node is Node3D:
			(node as Node3D).visible = false
		return
	for child in node.get_children():
		_strip_ceilings(child)


func _process(_delta: float) -> bool:
	if _cursor < 0 or _cursor >= _rooms.size() or not is_instance_valid(_room):
		return false
	_frames += 1
	if not _framed and _frames >= SETTLE_FRAMES:
		_frame_camera()
	elif _framed and _frames >= SETTLE_FRAMES:
		_capture()
	return false


func _vec2(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))


func _rotated(v: Vector2, steps: int) -> Vector2:
	var result := v
	for _step in range(steps):
		result = Vector2(result.y, -result.x)
	return result


## 对应正式TSCN自身的端口标记。入口安全屋的历史Marker不能代表实体门墙，
## 单独取真实门墙槽位；Boss与撤离的历史场景端口名用明确别名转换。
func _art_ports(key: String) -> Array:
	var result: Array = []
	if key == "entry":
		for child in _room.get_children():
			if child is Node3D and str(child.name).begins_with("SafeRoomWall_") and str(child.name).ends_with("_Door"):
				var world_pos := (child as Node3D).global_position
				var p := Vector2(world_pos.x, world_pos.z)
				var normal := Vector2(signf(p.x), 0.0) if absf(p.x) > absf(p.y) else Vector2(0.0, signf(p.y))
				result.append({"id": "", "p": p, "out": normal})
		return result
	var container := _room.get_node_or_null("ConnectionPorts")
	if container == null:
		return result
	for child in container.get_children():
		if not child is Marker3D or not child.has_meta("port_id"):
			continue
		var marker := child as Marker3D
		var id := str(marker.get_meta("port_id", ""))
		if key == "boss":
			id = str({"entrance": "P1", "east": "P2", "west": "P3"}.get(id, id))
		elif key == "extraction" and id == "A":
			id = "P1"
		var pos := marker.global_position
		# 部分旧Marker的可视朝向与声明外法线相反，显式外法线优先。
		var normal := marker.global_transform.basis.z
		var declared: Variant = marker.get_meta("outward", null) if marker.has_meta("outward") else null
		if declared is Vector2:
			var planar := declared as Vector2
			normal = (container as Node3D).global_transform.basis * Vector3(planar.x, 0.0, planar.y)
		elif key == "boss":
			# 深井场景使用稳定的入口/东西端口语义，而不是普通门的Marker朝向。
			var planar: Vector2 = {"P1": Vector2(0.0, 1.0), "P2": Vector2(1.0, 0.0), "P3": Vector2(-1.0, 0.0)}[id]
			normal = (container as Node3D).global_transform.basis * Vector3(planar.x, 0.0, planar.y)
		result.append({"id": id, "p": Vector2(pos.x, pos.z), "out": Vector2(normal.x, normal.z).normalized()})
	return result


## 求唯一的90度整数倍刚体转角。先按实际端口位置/法线配准，再拍照；
## 对称房间不能凭AABB猜朝向，图与数据必须使用同一作者坐标帧。
func _alignment(row: Dictionary) -> Dictionary:
	var key := str(row["key"])
	var expected: Array = row.get("connection_ports", [])
	var actual := _art_ports(key)
	if expected.is_empty() or actual.size() != expected.size():
		return {}
	var candidates: Array = []
	for steps in range(4):
		var used: Array = []
		var max_error := 0.0
		for port: Dictionary in expected:
			for i in range(actual.size()):
				if i in used:
					continue
				var art: Dictionary = actual[i]
				if key != "entry" and art["id"] != str(port["port_id"]):
					continue
				var error := _rotated(art["p"], steps).distance_to(_vec2(port["position_m"]))
				var normal := _rotated(art["out"], steps)
				if error <= PORT_TOLERANCE_M and normal.dot(_vec2(port["outward"]).normalized()) > 0.99:
					used.append(i)
					max_error = maxf(max_error, error)
					break
		if used.size() == expected.size():
			candidates.append({"yaw_deg": steps * 90, "max_port_error_m": max_error, "ports_matched": used.size(), "method": "door_slots" if key == "entry" else "port_markers"})
	return candidates[0] if candidates.size() == 1 else {}


func _frame_camera() -> void:
	var row: Dictionary = _rooms[_cursor]
	var alignment := _alignment(row)
	if alignment.is_empty():
		_fail_room("ambiguous_or_missing_port_alignment")
		return
	# 用父节点转动，不覆盖TSCN根变换（根本身可能已经烘有旋转）。
	_holder.rotation_degrees.y = float(alignment["yaw_deg"])
	var size: Array = row["size_m"]
	var span := maxf(float(size[0]), float(size[1])) + MARGIN_M * 2.0
	# 作者帧原点就是设计房心；不把含返桥的视觉包围盒中心当作者原点。
	_camera.position = Vector3(0.0, CAM_HEIGHT, 0.0)
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_camera.size = span
	_camera.near = 1.0
	_camera.far = CAM_HEIGHT * 2.0
	_current["world_center_m"] = [0.0, 0.0]
	_current["world_size_m"] = size
	_current["ortho_span_m"] = span
	_current["alignment"] = alignment
	_framed = true
	_frames = 0


func _capture() -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail_room("empty_image")
		return
	var name := str(_current["room"]) + "_topdown.png"
	var err := image.save_png(_out_dir.path_join(name))
	if err != OK:
		_fail_room("image_write_failed")
		return
	_current["file"] = name
	_current["px"] = [image.get_width(), image.get_height()]
	_current["ok"] = true
	_report.append(_current.duplicate(true))
	print("[TOPDOWN] %s yaw=%s span=%.1f" % [_current["room"], _current["alignment"]["yaw_deg"], _current["ortho_span_m"]])
	_advance()


func _fail_room(reason: String) -> void:
	_current["reason"] = reason
	_report.append(_current.duplicate(true))
	printerr("SPAWN_ATLAS_CAPTURE_ERROR: %s %s" % [_current.get("room", "?"), reason])
	_advance()


func _finish() -> void:
	var f := FileAccess.open(_out_dir.path_join("capture_report.json"), FileAccess.WRITE)
	if f == null:
		quit(1)
		return
	f.store_string(JSON.stringify(_report, "  "))
	f.close()
	var ok := 0
	for row: Dictionary in _report:
		if bool(row["ok"]):
			ok += 1
	print("EXP%s_TOPDOWN_DONE %d/%d" % [_level_id.right(2), ok, _rooms.size()])
	quit(0 if ok == _rooms.size() else 1)
