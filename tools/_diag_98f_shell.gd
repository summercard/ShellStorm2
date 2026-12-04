extends Node
## 98F（区块00 四房）壳体诊断图 —— 把运行时真正会实例化的墙/L 件/地砖摆出来看。
##
## 只读 `data/layouts/block_00_master_office_layout.json` + 组件注册表，
## 不复用整关：整关加载要读几百个开放世界 glb，出图要几分钟。
##
## 必须真实渲染：`godot --path . --scene res://tools/_diag_98f_shell.tscn`

const OUT_DIR := "res://outputs/_diag_98f_wall"
const CATALOG := "res://assets/art/environments/tower_zones/shared/runtime/shell_component_catalog.json"
const FLOOR_Y := -24.0
## 与探针实测一致的四房 planar 中心（x, z）。
const ROOM_CENTERS := {
	"lobby": Vector2(27.5, 2.5),
	"corridor": Vector2(17.5, 5.0),
	"meeting_room": Vector2(-5.0, 2.5),
	"master_office": Vector2(-32.5, 5.0),
}
const ROOM_LABELS := {
	"lobby": "1 lobby 门厅 15x15",
	"corridor": "2 corridor 走廊 5x20",
	"meeting_room": "3 meeting 会议室 40x15",
	"master_office": "4 office 办公室 15x20",
}

var _catalog: Dictionary = {}


## 变体：`current` = 运行时真实口径（含 2026-12-02 南向墙拆除）；
## `legacy` = 摆位源逐字落地（拆除前）—— 只用于出「改前/改后」对照图。
var _variant := "current"

## 只拍门厅 + 走廊这一段，机位按「业主截图同构」摆：
## 站在门厅里、以 30° 俯角朝共墙方向看，绿框圈的那面墙正好落在画面中左。
## ⚠️ 相机必须在**房内**：门厅 x∈[20,35]，机位 = `eye − forward·2 + forward_opposite·dist·cos(pitch)`。
## 朝西拍时相机落在 eye 东侧，dist 一大就钻进东墙（实测 7m ⇒ 相机 x=35.6，整帧纯黑）。
## 所以 dist/pitch 组合必须让它留出 ≥1m 余量，这里取 3.4m / 42°。
## 站位取房间**中央偏前**、机位后拉到中段（仍在房内），才能同时看见左右两段墙与开口。
## 门厅 x∈[20,35] z∈[−5,10]：朝西看时相机在 eye 以东，eye x=24、dist 8@35° ⇒ cam x≈30.5。
const SHOTS := [
	{"label": "H1_lobby_z75_face_west", "eye": Vector2(24.0, 7.5), "yaw": -90.0, "dist": 8.0, "pitch": 34.0},
	{"label": "H2_lobby_z25_face_west", "eye": Vector2(24.0, 2.5), "yaw": -90.0, "dist": 8.0, "pitch": 34.0},
	{"label": "H3_lobby_z0_face_west", "eye": Vector2(24.0, 0.0), "yaw": -90.0, "dist": 8.0, "pitch": 34.0},
	{"label": "H4_lobby_z75_face_south", "eye": Vector2(28.0, 4.5), "yaw": 180.0, "dist": 7.0, "pitch": 36.0},
]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	if OS.get_environment("SS2_SHELL_VARIANT") == "legacy":
		_variant = "legacy"
	_catalog = _load_catalog()
	_build()
	await _shoot_at("A_top_ortho_%s" % _variant, Vector3(0.0, FLOOR_Y + 70.0, 5.0), 100.0, Vector3(0.0, FLOOR_Y + 1.0, 4.0), true)
	# 只拍「走廊↔门厅」这一段：正交俯视裁到 x∈[15,35]、z∈[-5,15]。
	await _shoot_at("D_ortho_corridor_lobby_%s" % _variant, Vector3(24.0, FLOOR_Y + 40.0, 4.0), 26.0, Vector3(24.0, FLOOR_Y, 4.0), true)
	for shot in SHOTS:
		await _shoot_third_person(shot)
	# 墙体平面图：把所有非地砖件换成无光照自发光材质，俯视正交 —— 一眼能数出墙段与开口。
	_paint_walls_emissive()
	_add_compass()
	await _shoot_at("G_wall_plan_%s" % _variant, Vector3(24.0, FLOOR_Y + 40.0, 4.0), 26.0, Vector3(24.0, FLOOR_Y, 4.0), true)
	print("DIAG_98F_DONE variant=%s" % _variant)
	get_tree().quit(0)


## 第三人称机位：站位 = 玩家脚点，相机在身后按俯角抬起、看向前方。
func _shoot_third_person(shot: Dictionary) -> void:
	var eye := shot["eye"] as Vector2
	var yaw := deg_to_rad(float(shot["yaw"]))
	var dist := float(shot["dist"])
	var pitch := deg_to_rad(float(shot["pitch"]))
	var foot := Vector3(eye.x, FLOOR_Y + 0.12, eye.y)
	var forward := Vector3(sin(yaw), 0.0, -cos(yaw))
	var target := foot + forward * 3.5
	var cam_pos := target - forward * dist * cos(pitch) + Vector3(0.0, dist * sin(pitch), 0.0)
	await _shoot_at("%s_%s" % [str(shot["label"]), _variant], cam_pos, 0.0, target, false)


## 摆位源逐字落地（**不**应用 2026-12-02 南向墙拆除），只给对照图用。
## 存在的唯一理由是出「改前」那张图；生产路径永远是
## `Block00MasterOfficeLayout3D.room_shell_instances()`。
func _legacy_instances(manifest: Dictionary, room_id: String, center: Vector2) -> Array:
	var result: Array = []
	var room: Dictionary = {}
	for value in manifest.get("rooms", []):
		if str((value as Dictionary).get("room_id", "")) == room_id:
			room = value as Dictionary
			break
	if room.is_empty():
		return result
	var bx := room["bounds_x_m"] as Array
	var by := room["bounds_y_m"] as Array
	var cbx := (float(bx[0]) + float(bx[1])) * 0.5
	var cby := (float(by[0]) + float(by[1])) * 0.5
	for value in manifest.get("instances", []):
		var instance := value as Dictionary
		if str(instance.get("room_id", "")) != room_id:
			continue
		var role := str(instance.get("slot_role", ""))
		if role == "door_leaf_preview":
			continue
		var position_m := instance["position_m"] as Array
		result.append({
			"name": str(instance.get("instance_id", "")),
			"component_id": str(instance.get("component_id", "")),
			"slot_role": role,
			"corner_id": str(instance.get("corner_id", "")),
			"position": Vector3(
				float(position_m[0]) - cbx, 0.0, -(float(position_m[1]) - cby)
			),
			"rotation_y_deg": float(instance.get("rotation_z_deg", 0.0)),
		})
	return result


## 平面图方向标注（屏幕「上」= 北 −Z，「右」= 东 +X）。
func _add_compass() -> void:
	var items := {
		"N (-Z)": Vector3(24.0, 0.5, -2.0),
		"S (+Z)": Vector3(24.0, 0.5, 10.0),
		"W (-X)": Vector3(16.0, 0.5, 4.0),
		"E (+X)": Vector3(32.0, 0.5, 4.0),
	}
	for text in items.keys():
		var label := Label3D.new()
		label.text = str(text)
		label.font_size = 120
		label.pixel_size = 0.012
		label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		label.modulate = Color(1.0, 0.55, 0.45)
		label.position = (items[text] as Vector3) + Vector3(0.0, FLOOR_Y, 0.0)
		add_child(label)


## 把墙件/角件换成无光照亮材质、地砖调暗，便于俯视图数墙段。
func _paint_walls_emissive() -> void:
	var wall_mat := StandardMaterial3D.new()
	wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall_mat.albedo_color = Color(0.98, 0.92, 0.45)
	var corner_mat := StandardMaterial3D.new()
	corner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	corner_mat.albedo_color = Color(0.35, 0.95, 0.75)
	var tile_mat := StandardMaterial3D.new()
	tile_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tile_mat.albedo_color = Color(0.16, 0.20, 0.26)
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		var chain: Array[String] = []
		var walker: Node = mesh_instance
		while walker != null and chain.size() < 5:
			chain.append(str(walker.name))
			walker = walker.get_parent()
		var label := " ".join(chain)
		if label.contains("CORNER_") or label.contains("CornerL"):
			mesh_instance.material_override = corner_mat
		elif label.begins_with("WALL_") or label.contains("WALL_") or label.contains("DOORWALL"):
			mesh_instance.material_override = wall_mat
		elif label.contains("FLOOR_"):
			mesh_instance.material_override = tile_mat


func _load_catalog() -> Dictionary:
	var text := FileAccess.get_file_as_string(CATALOG)
	var parsed: Variant = JSON.parse_string(text)
	var result: Dictionary = {}
	if not (parsed is Dictionary):
		push_error("catalog 解析失败")
		return result
	for value in (parsed as Dictionary).get("components", []):
		var entry := value as Dictionary
		result[str(entry.get("component_id", ""))] = str(entry.get("prefab_path", ""))
		for alias in (entry.get("aliases", []) as Array):
			result[str(alias)] = str(entry.get("prefab_path", ""))
	return result


func _build() -> void:
	var manifest := Block00MasterOfficeLayout3D.load_manifest()
	if manifest.is_empty():
		push_error("摆位源加载失败")
		return
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.08, 0.10, 0.13)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.68, 0.78)
	e.ambient_light_energy = 1.5
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	sun.light_energy = 1.6
	add_child(sun)

	for room_key in ROOM_CENTERS.keys():
		var room_id := str(room_key)
		var center := ROOM_CENTERS[room_id] as Vector2
		var world_center := Vector3(center.x, FLOOR_Y, center.y)
		var instances: Array = (
			_legacy_instances(manifest, room_id, center)
			if _variant == "legacy"
			else Block00MasterOfficeLayout3D.room_shell_instances(manifest, room_id, center)
		)
		print("\n### %s  center=%s  实例=%d" % [room_id, str(center), instances.size()])
		for value in instances:
			var instance := value as Dictionary
			# 2026-10-09 业主批准拆掉的门墙：翻译层仍列出，运行时由
			# `DungeonRoom3D._build_authored_layout_shell()` 按名字跳过。
			# 诊断图要与游戏一致，这里同样跳过（否则本图会多出一面实际不存在的墙）。
			if str(instance.get("name", "")) == "DOORWALL_east_xp20_p2.5":
				continue
			var prefab_path := str(_catalog.get(str(instance["component_id"]), ""))
			if prefab_path.is_empty():
				push_error("注册表缺 %s" % str(instance["component_id"]))
				continue
			var packed := load(prefab_path) as PackedScene
			if packed == null:
				push_error("prefab 加载失败 %s" % prefab_path)
				continue
			var node := packed.instantiate() as Node3D
			var local := instance["position"] as Vector3
			node.position = world_center + local
			node.rotation.y = deg_to_rad(float(instance["rotation_y_deg"]))
			add_child(node)
			print("   %-28s role=%-12s world=(%.1f, %.1f)  rot=%6.1f" % [
				str(instance["name"]), str(instance["slot_role"]),
				node.position.x, node.position.z, float(instance["rotation_y_deg"]),
			])
		var label := Label3D.new()
		label.text = str(ROOM_LABELS[room_id])
		label.font_size = 96
		label.pixel_size = 0.02
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		label.modulate = Color(1.0, 0.92, 0.5)
		label.position = Vector3(center.x, FLOOR_Y + 0.6, center.y - 6.0)
		add_child(label)


func _shoot(label: String, camera_position: Vector3, size_m: float, ortho: bool) -> void:
	await _shoot_at(label, camera_position, size_m, Vector3(0.0, FLOOR_Y + 1.0, 4.0), ortho)


func _shoot_at(
	label: String, camera_position: Vector3, size_m: float, look_at_m: Vector3, ortho: bool
) -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL if ortho else Camera3D.PROJECTION_PERSPECTIVE
	cam.size = size_m
	cam.fov = 52.0
	cam.near = 0.1
	cam.far = 400.0
	add_child(cam)
	cam.current = true
	cam.position = camera_position
	if ortho:
		# 俯视正交不能用 look_at(…, UP)：视线与 UP 平行是退化姿态，Godot 会挑任意
		# up 方向，出图整体转 90°（曾把门的朝向认错）。直接给欧拉角：
		# rot −90° 绕 X ⇒ 视线朝 −Y，屏幕「上」= −Z（北）、屏幕「右」= +X（东）。
		cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	else:
		cam.look_at(look_at_m, Vector3.UP)
	await _settle(8)
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, label]
	print("SHOT %s -> err=%d  cam=%s" % [path, image.save_png(path), str(cam.position)])
	await _settle(4)
	cam.queue_free()


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
