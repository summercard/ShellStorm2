extends Node3D
## Expedition 02 S1 hospital whitebox walkthrough. Standalone review only: this
## scene never registers with the expedition runtime or writes save data.

const GEOMETRY_PATH := "res://data/level_plans/expedition_02/validation/scene_geometry.json"
const FLOOR3_GAMEPLAY_PATH := "res://data/level_plans/expedition_02/gameplay/floor_03_gameplay.json"
const FLOOR3_PLAN_PATH := "res://data/level_plans/expedition_02/floors/floor_03.json"
const SIMPLE_MONSTER_SCRIPT := preload("res://src/world3d/Expedition02SimpleMonster3D.gd")
const MOVE_SPEED_MPS := 5.7 * 0.85 - 0.5
const DASH_SPEED_MPS := 16.5 * 0.85
const DASH_DURATION_S := 0.204
const DASH_COOLDOWN_S := 2.2
const PLAYER_RADIUS_M := 0.272
const PLAYER_HEIGHT_M := 1.2
const PLAYER_CENTER_Y_M := 0.6
const AIM_TARGET_HEIGHT_M := 0.75
const PISTOL_RANGE_M := 15.0
const PISTOL_FIRE_RATE := 4.6
const PISTOL_MAGAZINE_SIZE := 20
const PISTOL_RELOAD_TIME_S := 1.4
const PIT_RESET_Y_M := -9.5
const CAMERA_LOCAL_OFFSET := Vector3(0.0, 10.262659, 4.914455)
const CAMERA_FOV_DEG := 65.0
const CATEGORY_COLORS := {
	"large": Color(0.13, 0.27, 0.49, 1.0),
	"medium": Color(0.10, 0.38, 0.25, 1.0),
	"small": Color(0.53, 0.32, 0.08, 1.0),
}

var _geometry: Dictionary = {}
var _floors: Array = []
var _floor_index := 0
var _gameplay: Dictionary = {}
var _floor3_centers: Dictionary = {}
var _marker_records: Array = []
var _player: CharacterBody3D
var _camera: Camera3D
var _level_root: Node3D
var _shot_root: Node3D
var _marker_root: Node3D
var _pointer: MeshInstance3D
var _status_label: Label
var _floor_label: Label
var _spawn_point := Vector3.ZERO
var _aim_point := Vector3.ZERO
var _ammo := PISTOL_MAGAZINE_SIZE
var _shot_cooldown_s := 0.0
var _reload_remaining_s := 0.0
var _dash_remaining_s := 0.0
var _dash_cooldown_remaining_s := 0.0
var _dash_direction := Vector3.FORWARD
var _shot_count := 0
var _last_hit_kind := ""
var _last_hit_distance_m := 0.0
var _last_hit_position := Vector3.ZERO


func _ready() -> void:
	if not _load_source_data():
		return
	_build_review_ui()
	_switch_floor(0)
	set_process_unhandled_input(true)
	set_physics_process(true)


func _load_source_data() -> bool:
	var geometry_abs := ProjectSettings.globalize_path(GEOMETRY_PATH)
	var geometry_text := FileAccess.get_file_as_string(geometry_abs)
	var geometry_value: Variant = JSON.parse_string(geometry_text)
	if not (geometry_value is Dictionary):
		push_error("Expedition02S1Whitebox: invalid geometry source " + GEOMETRY_PATH)
		return false
	_geometry = geometry_value as Dictionary
	var raw_floor_values: Variant = _geometry.get("floors", [])
	if not (raw_floor_values is Array) or (raw_floor_values as Array).size() < 1:
		push_error("Expedition02S1Whitebox: geometry source has no floors")
		return false
	_floors = raw_floor_values as Array
	var gameplay_abs := ProjectSettings.globalize_path(FLOOR3_GAMEPLAY_PATH)
	var gameplay_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(gameplay_abs))
	if gameplay_value is Dictionary:
		_gameplay = gameplay_value as Dictionary
	var plan_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(FLOOR3_PLAN_PATH)))
	if plan_value is Dictionary:
		for room_value in (plan_value as Dictionary).get("rooms", []) as Array:
			var room := room_value as Dictionary
			_floor3_centers[str(room.get("key", ""))] = room.get("center_m", [0.0, 0.0]) as Array
	return true


func _build_review_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ReviewOverlay"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 16.0)
	panel.custom_minimum_size = Vector2(670.0, 0.0)
	panel.add_theme_stylebox_override("panel", _flat_box(Color(0.035, 0.045, 0.06, 0.90), Color(0.44, 0.55, 0.62, 0.7), 1))
	layer.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 11)
	margin.add_theme_constant_override("margin_bottom", 11)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	margin.add_child(column)
	_floor_label = Label.new()
	_floor_label.add_theme_font_size_override("font_size", 23)
	_floor_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	column.add_child(_floor_label)
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.90))
	column.add_child(_status_label)
	var hint := Label.new()
	hint.text = "WASD 移动  |  鼠标瞄准 / 左键射击  |  R 换弹  |  Shift 冲刺  |  1 / 2 / 3 或 [ ] 切层  |  Esc 退出走查"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.67, 0.76, 0.80))
	column.add_child(hint)
	var legend := Label.new()
	legend.text = "色块：蓝 大件 2  |  绿 中件 2  |  橙 小件占位 2  （每房 6 件）\n3F 怪物简模：病号服=病人僵尸  |  紫裙红十字白帽=怪物护士（天花板倒挂为爬行过场）  |  橙环=转诊厅踩点  |  红环=红圈  |  紫虚线=护士爬行路线"
	legend.add_theme_font_size_override("font_size", 13)
	legend.add_theme_color_override("font_color", Color(0.67, 0.76, 0.80))
	column.add_child(legend)
	_refresh_hud()


func _flat_box(fill: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(4)
	return box


func _review_material(fill: Color, roughness: float = 0.82) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = fill
	result.roughness = roughness
	return result


func _add_box(parent: Node, label: String, center_m: Array, size_m: Array, yaw_plan_deg: float, material: Material, collision: bool, layer_name: String, segment_boxes: Array = []) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = Vector3(float(center_m[0]), float(center_m[2]), float(center_m[1]))
	body.rotation.y = -deg_to_rad(yaw_plan_deg)
	body.collision_layer = 2 if layer_name == "furniture" else 1
	parent.add_child(body)
	var dimensions := Vector3(float(size_m[0]), float(size_m[2]), float(size_m[1]))
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = "Visual"
	instance.mesh = mesh
	body.add_child(instance)
	if collision:
		if segment_boxes.is_empty():
			var shape := BoxShape3D.new()
			shape.size = dimensions
			var collider := CollisionShape3D.new()
			collider.name = "Collider"
			collider.shape = shape
			body.add_child(collider)
		else:
			var index := 0
			for value in segment_boxes:
				if not value is Dictionary:
					continue
				var entry := value as Dictionary
				var seg_center := entry.get("center_m", []) as Array
				var seg_size := entry.get("size_m", []) as Array
				if seg_center.size() < 3 or seg_size.size() < 3:
					continue
				var seg_shape := BoxShape3D.new()
				seg_shape.size = Vector3(float(seg_size[0]), float(seg_size[2]), float(seg_size[1]))
				var seg_collider := CollisionShape3D.new()
				seg_collider.name = "Collider" if index == 0 else "ColliderSegment_%d" % (index + 1)
				seg_collider.position = Vector3(
					float(seg_center[0]),
					float(seg_center[2]) - float(center_m[2]),
					float(seg_center[1])
				)
				seg_collider.shape = seg_shape
				body.add_child(seg_collider)
				index += 1
			if index == 0:
				var fallback := BoxShape3D.new()
				fallback.size = dimensions
				var collider := CollisionShape3D.new()
				collider.name = "Collider"
				collider.shape = fallback
				body.add_child(collider)
	body.set_meta("s1_layer", layer_name)
	body.set_meta("s1_plan_center", [float(center_m[0]), float(center_m[1]), float(center_m[2])])


func _add_furniture_inset(parent: Node, room_key: String, item: Dictionary) -> void:
	# A thin top-face strip makes the proxy silhouette readable from the game camera.
	var prototype_id := str(item.get("prototype_id", ""))
	var dimensions: Array = item.get("size_m", [1.0, 1.0, 1.0])
	var yaw := float(item.get("yaw_deg_plan", 0.0))
	var origin: Array = item.get("world_origin_m", [0.0, 0.0])
	var stripe_length := maxf(0.16, float(dimensions[0]) - (0.16 if prototype_id.begins_with("L") else 0.10))
	var stripe := MeshInstance3D.new()
	stripe.name = "Inset_" + room_key + "_" + str(item.get("instance_id", "item"))
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(stripe_length, 0.024, 0.045)
	stripe_mesh.material = _review_material(Color(0.88, 0.93, 0.95, 1.0), 0.9)
	stripe.mesh = stripe_mesh
	stripe.position = Vector3(float(origin[0]), float(dimensions[2]) + 0.020, float(origin[1]))
	stripe.rotation.y = -deg_to_rad(yaw)
	if prototype_id in ["M09_chairs", "M10_screen", "M11_bed"]:
		stripe.scale.z = 0.72
	parent.add_child(stripe)


func _clear_level() -> void:
	if _level_root != null:
		remove_child(_level_root)
		_level_root.queue_free()
	if _shot_root != null:
		remove_child(_shot_root)
		_shot_root.queue_free()
	if _marker_root != null:
		remove_child(_marker_root)
		_marker_root.queue_free()
	_level_root = Node3D.new()
	_level_root.name = "WalkthroughGeometry"
	add_child(_level_root)
	_shot_root = Node3D.new()
	_shot_root.name = "ShotVisuals"
	add_child(_shot_root)
	_marker_root = Node3D.new()
	_marker_root.name = "AimMarker"
	add_child(_marker_root)
	_marker_records.clear()
	set_meta("s3_monster_markers", 0)
	set_meta("s3_zombie_markers", 0)
	set_meta("s3_nurse_markers", 0)
	set_meta("s3_trigger_markers", 0)
	var pointer_mesh := SphereMesh.new()
	pointer_mesh.radius = 0.065
	pointer_mesh.height = 0.13
	pointer_mesh.radial_segments = 10
	pointer_mesh.rings = 4
	var pointer_material := StandardMaterial3D.new()
	pointer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pointer_material.albedo_color = Color(1.0, 0.79, 0.24, 0.95)
	pointer_material.no_depth_test = true
	pointer_mesh.material = pointer_material
	_pointer = MeshInstance3D.new()
	_pointer.name = "AimPointer"
	_pointer.mesh = pointer_mesh
	_marker_root.add_child(_pointer)


func _spawn_player() -> void:
	if _player != null:
		remove_child(_player)
		_player.queue_free()
	_player = CharacterBody3D.new()
	_player.name = "WhiteboxWalker"
	_player.collision_layer = 2
	_player.collision_mask = 3
	_player.floor_max_angle = deg_to_rad(30.0)
	_player.floor_snap_length = 0.12
	_player.safe_margin = 0.02
	_player.add_to_group("s1_walkthrough_player")
	add_child(_player)
	var shape_node := CollisionShape3D.new()
	shape_node.name = "PlayerShape"
	var capsule := CapsuleShape3D.new()
	capsule.radius = PLAYER_RADIUS_M
	capsule.height = PLAYER_HEIGHT_M
	shape_node.shape = capsule
	shape_node.position.y = PLAYER_CENTER_Y_M
	_player.add_child(shape_node)
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = PLAYER_RADIUS_M
	body_mesh.height = PLAYER_HEIGHT_M
	body_mesh.radial_segments = 14
	body_mesh.rings = 5
	body_mesh.material = _review_material(Color(0.84, 0.91, 0.98), 0.62)
	var body_visual := MeshInstance3D.new()
	body_visual.name = "WalkerVisual"
	body_visual.mesh = body_mesh
	body_visual.position.y = PLAYER_CENTER_Y_M
	_player.add_child(body_visual)
	var facing_mesh := BoxMesh.new()
	facing_mesh.size = Vector3(0.09, 0.07, 0.34)
	facing_mesh.material = _review_material(Color(1.0, 0.68, 0.18), 0.7)
	var facing_visual := MeshInstance3D.new()
	facing_visual.name = "FacingDirection"
	facing_visual.mesh = facing_mesh
	facing_visual.position = Vector3(0.0, 0.78, -PLAYER_RADIUS_M - 0.11)
	_player.add_child(facing_visual)
	_player.position = _spawn_point
	_player.velocity = Vector3.ZERO
	_camera = Camera3D.new()
	_camera.name = "ReviewCamera"
	_camera.fov = CAMERA_FOV_DEG
	_camera.near = 0.08
	_camera.far = 190.0
	_camera.add_to_group("s1_walkthrough_camera")
	_player.add_child(_camera)
	_camera.top_level = true
	_update_review_camera()
	var light := SpotLight3D.new()
	light.name = "FollowLight"
	light.light_color = Color(0.86, 0.92, 1.0)
	light.light_energy = 0.65
	light.spot_range = 24.0
	light.spot_angle = 52.0
	light.shadow_enabled = false
	_player.add_child(light)
	light.position = Vector3(0.0, 9.5, 3.6)
	light.look_at_from_position(light.position, Vector3(0.0, 0.0, -0.75), Vector3.UP)


func _switch_floor(floor_index: int) -> void:
	if _floors.is_empty():
		return
	_floor_index = posmod(floor_index, _floors.size())
	_clear_level()
	var floor_data: Dictionary = _floors[_floor_index] as Dictionary
	var world_environment := Environment.new()
	world_environment.background_mode = Environment.BG_COLOR
	world_environment.background_color = Color(0.025, 0.035, 0.05)
	world_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_environment.ambient_light_color = Color(0.76, 0.83, 0.90)
	world_environment.ambient_light_energy = 0.58
	world_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var environment_node := WorldEnvironment.new()
	environment_node.environment = world_environment
	_level_root.add_child(environment_node)
	var sun := DirectionalLight3D.new()
	sun.name = "ReviewSun"
	sun.rotation_degrees = Vector3(-74.0, -28.0, 0.0)
	sun.light_color = Color(0.92, 0.95, 1.0)
	sun.light_energy = 0.48
	sun.shadow_enabled = false
	_level_root.add_child(sun)
	var materials := {
		"floor": _review_material(Color(0.35, 0.39, 0.43), 0.93),
		"pit_floor": _review_material(Color(0.095, 0.115, 0.145), 0.94),
		"wall": _review_material(Color(0.61, 0.65, 0.69), 0.91),
		"frame": _review_material(Color(0.67, 0.32, 0.12), 0.83),
		"lintel": _review_material(Color(0.72, 0.76, 0.79), 0.88),
		"pit_wall": _review_material(Color(0.24, 0.29, 0.35), 0.90),
		"rail": _review_material(Color(0.96, 0.48, 0.10), 0.76),
	}
	var room_roots: Dictionary = {}
	var boxes: Array = floor_data.get("boxes", []) as Array
	for index in boxes.size():
		var box: Dictionary = boxes[index] as Dictionary
		var kind := str(box.get("kind", ""))
		var room_key := str(box.get("room_key", "structure"))
		if not room_roots.has(room_key):
			var room_root := Node3D.new()
			room_root.name = "Room_" + room_key
			room_root.set_meta("s1_floor_index", _floor_index)
			room_root.set_meta("s1_room_key", room_key)
			_level_root.add_child(room_root)
			room_roots[room_key] = room_root
		var target_parent: Node3D = room_roots[room_key] as Node3D
		var box_material: Material = materials["wall"]
		var use_collision := false
		var collision_layer := "structure"
		if kind == "floor" or kind == "pit_floor":
			box_material = materials[kind]
			use_collision = true
			collision_layer = kind
		elif kind in ["wall", "frame", "lintel", "rail", "pit_wall"]:
			box_material = materials[kind]
			use_collision = true
			collision_layer = kind
		elif kind == "furniture":
			box_material = _review_material(CATEGORY_COLORS.get(str(box.get("category", "small")), CATEGORY_COLORS["small"]), 0.73)
			use_collision = true
			collision_layer = "furniture"
		else:
			continue
		var object_name := "Box_%04d_%s" % [index, kind]
		var segment_boxes: Array = []
		if kind == "furniture" and box.get("collision_boxes", null) is Array:
			segment_boxes = box.get("collision_boxes", []) as Array
		_add_box(target_parent, object_name, box.get("center_m", [0.0, 0.0, 0.0]) as Array, box.get("size_m", [1.0, 1.0, 1.0]) as Array, float(box.get("yaw_deg", 0.0)), box_material, use_collision, collision_layer, segment_boxes)
		if kind == "furniture":
			var furniture_body := target_parent.get_node(object_name) as StaticBody3D
			furniture_body.set_meta("s1_prototype_id", str(box.get("prototype_id", "")))
			furniture_body.set_meta("s1_category", str(box.get("category", "")))
			_add_furniture_inset(target_parent, room_key, box)
	var entry_center := _entry_room_center()
	_spawn_point = Vector3(float(entry_center[0]), 0.025, float(entry_center[1]))
	_aim_point = _spawn_point + Vector3(4.0, AIM_TARGET_HEIGHT_M, 0.0)
	_ammo = PISTOL_MAGAZINE_SIZE
	_shot_cooldown_s = 0.0
	_reload_remaining_s = 0.0
	_dash_remaining_s = 0.0
	_dash_cooldown_remaining_s = 0.0
	_shot_count = 0
	_last_hit_kind = ""
	_last_hit_distance_m = 0.0
	if int(floor_data.get("floor_number", 0)) == 3:
		_build_gameplay_markers(floor_data)
	_spawn_player()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_hud()


## 3F 迷宫版：把玩法数据里的怪物布置与触发位置静态摆进审阅场景（仅审阅用，无 AI / 无战斗）。
func _build_gameplay_markers(floor_data: Dictionary) -> void:
	if _gameplay.is_empty():
		return
	var centers: Dictionary = _floor3_centers
	var monster_root := Node3D.new()
	monster_root.name = "MonsterPlacement"
	_level_root.add_child(monster_root)
	var trigger_root := Node3D.new()
	trigger_root.name = "TriggerPlacement"
	_level_root.add_child(trigger_root)
	var zombie_count := 0
	var nurse_count := 0
	var trigger_count := 0
	var monsters_total := 0
	# 病人僵尸批次：first_wave / flashlight rush / red_groups / corridor_packs / dead_end_packs / corner_ambush waves / miniboss minions
	monsters_total = _place_pack(monster_root, centers, _gameplay.get("first_wave", {}) as Dictionary, "M_FirstWave", -1.0)
	var flashlight: Dictionary = _gameplay.get("flashlight_door", {}) as Dictionary
	var rush_pack: Dictionary = (flashlight.get("rush", {}) as Dictionary).duplicate(true)
	rush_pack["room_key"] = str(flashlight.get("to_room_key", "room_02"))
	monsters_total += _place_pack(monster_root, centers, rush_pack, "M_FlashlightRush", -1.0)
	for g in _gameplay.get("red_groups", []) as Array:
		var group := g as Dictionary
		var room_key := str(group.get("room_key", ""))
		var cc: Array = group.get("center_local_m", [0.0, 0.0]) as Array
		monsters_total += _place_line(monster_root, centers, room_key, cc, group.get("axis_local_m", [1.0, 0.0]) as Array, float(group.get("spread_m", 1.25)), int(group.get("count", 0)), "M_Red_" + str(group.get("id", "")))
		_add_trigger_ring(trigger_root, centers, room_key, cc, float(group.get("radius_m", 5.0)), Color(0.92, 0.14, 0.12, 0.9), "Trigger_Red_" + str(group.get("id", "")))
		trigger_count += 1
	for g in _gameplay.get("corridor_packs", []) as Array:
		var pack := g as Dictionary
		monsters_total += _place_pack(monster_root, centers, pack, "M_Corr_" + str(pack.get("room_key", "")), -1.0)
	for g in _gameplay.get("dead_end_packs", []) as Array:
		var pack := g as Dictionary
		monsters_total += _place_pack(monster_root, centers, pack, "M_DeadEnd_" + str(pack.get("room_key", "")), -1.0)
	var ambush: Dictionary = _gameplay.get("corner_ambush", {}) as Dictionary
	if not ambush.is_empty():
		var amb_room := str(ambush.get("room_key", "corner_hall"))
		var tc: Array = ambush.get("trigger_local_m", [0.0, 0.0]) as Array
		_add_trigger_ring(trigger_root, centers, amb_room, tc, float(ambush.get("trigger_radius_m", 2.5)), Color(0.96, 0.45, 0.10, 0.92), "Trigger_CornerAmbush")
		trigger_count += 1
		for wave in ambush.get("waves", []) as Array:
			for sp in (wave as Dictionary).get("spawns", []) as Array:
				var spawn := sp as Dictionary
				var kind := str(spawn.get("kind", "melee_chaser"))
				var placed := _place_pack(monster_root, centers, spawn, "M_Corner_%s_%s" % [str((wave as Dictionary).get("id", "")), kind], -1.0)
				monsters_total += placed
	var miniboss: Dictionary = _gameplay.get("miniboss", {}) as Dictionary
	var minions_pack: Dictionary = (miniboss.get("minions", {}) as Dictionary).duplicate(true)
	minions_pack["room_key"] = str(miniboss.get("room_key", "room_04"))
	monsters_total += _place_pack(monster_root, centers, minions_pack, "M_BossMinions", -1.0)
	if not miniboss.is_empty():
		var boss_room := str(miniboss.get("room_key", "room_04"))
		var bp: Array = miniboss.get("position_local_m", [0.0, -8.0]) as Array
		var boss_pos: Variant = _local_to_world(centers, boss_room, bp)
		if boss_pos != null:
			var boss_marker := _make_boss_marker()
			boss_marker.position = boss_pos
			monster_root.add_child(boss_marker)
			monsters_total += 1
	# 怪物护士爬行演出 N1–N6：路线 + 路径上的天花板倒挂护士
	for value in _gameplay.get("crawl_events", []) as Array:
		var ev := value as Dictionary
		var ev_id := str(ev.get("id", ""))
		var from_key := str(ev.get("from_room_key", ev.get("room_key", "")))
		var to_key := str(ev.get("to_room_key", ev.get("room_key", "")))
		var from_pos: Variant = _local_to_world(centers, from_key, ev.get("from_local_m", [0.0, 0.0]) as Array)
		var to_pos: Variant = _local_to_world(centers, to_key, ev.get("to_local_m", [0.0, 0.0]) as Array)
		if from_pos == null or to_pos == null:
			continue
		var from_vec: Vector3 = from_pos as Vector3
		var to_vec: Vector3 = to_pos as Vector3
		var mid: Vector3 = (from_vec + to_vec) * 0.5
		var crawl_holder := Node3D.new()
		crawl_holder.name = "CrawlNurse_" + ev_id
		crawl_holder.position = mid + Vector3.UP * 5.6
		crawl_holder.rotation.y = atan2(-(to_vec.x - from_vec.x), -(to_vec.z - from_vec.z))
		var nurse: Node3D = SIMPLE_MONSTER_SCRIPT.build_monster_nurse(true)
		nurse.scale = Vector3.ONE * 1.3
		crawl_holder.add_child(nurse)
		monster_root.add_child(crawl_holder)
		nurse_count += 1
		var lane := MeshInstance3D.new()
		lane.name = "CrawlLane_" + ev_id
		var lane_mesh := BoxMesh.new()
		lane_mesh.size = Vector3(0.18, 0.06, from_vec.distance_to(to_vec))
		lane.mesh = lane_mesh
		lane.material_override = _marker_material("crawl_lane", Color(0.62, 0.28, 0.86, 0.75))
		lane.position = mid + Vector3.UP * 6.0
		lane.rotation.y = atan2(to_vec.x - from_vec.x, to_vec.z - from_vec.z)
		lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trigger_root.add_child(lane)
		trigger_count += 1
	# 手电感应门触发区（room_01 门前 7.5 m 半径·朝门锥）；只做审阅示意
	_add_flashlight_hint(trigger_root, centers)
	trigger_count += 1
	# 统计：完整遍历子树（爬行护士在 CrawlNurse_<id> 容器下，模型仍叫 SimpleMonsterNurse）
	var nurse_total := _count_named(monster_root, "SimpleMonsterNurse")
	var zombie_total := _count_named(monster_root, "SimplePatientZombie")
	var boss_total := 1 if _has_boss_marker(monster_root) else 0
	set_meta("s3_monster_markers", zombie_total + nurse_total + boss_total)
	set_meta("s3_zombie_markers", zombie_total)
	set_meta("s3_nurse_markers", nurse_total)
	set_meta("s3_trigger_markers", trigger_count)
	_marker_records = [{"zombies": zombie_total, "nurses": nurse_total, "triggers": trigger_count, "monsters_total": monsters_total}]


func _has_boss_marker(root: Node3D) -> bool:
	return root.get_node_or_null("MiniBossMarker") != null


func _count_named(root: Node, name_prefix: String) -> int:
	var count := 0
	for node in root.find_children("*", "Node3D", true, false):
		if str(node.name).begins_with(name_prefix):
			count += 1
	return count


func _local_to_world(centers: Dictionary, room_key: String, local: Array) -> Variant:
	if not centers.has(room_key):
		return null
	var center: Array = centers[room_key] as Array
	return Vector3(float(center[0]) + float(local[0]), 0.0, float(center[1]) + float(local[1]))


func _place_line(parent: Node3D, centers: Dictionary, room_key: String, origin: Array, axis: Array, spread: float, count: int, label: String) -> int:
	if count <= 0:
		return 0
	var ax := Vector2(float(axis[0]), float(axis[1]))
	if ax.length_squared() < 1e-6:
		ax = Vector2(1.0, 0.0)
	ax = ax.normalized()
	var row := float(count - 1) * 0.5
	for i in count:
		var local := [float(origin[0]) + ax.x * (float(i) - row) * spread, float(origin[1]) + ax.y * (float(i) - row) * spread]
		var pos: Variant = _local_to_world(centers, room_key, local)
		if pos == null:
			continue
		_place_monster(parent, pos as Vector3, label, "zombie", i)
	return count


func _place_pack(parent: Node3D, centers: Dictionary, pack: Dictionary, label: String, _unused: float) -> int:
	var room_key := str(pack.get("room_key", ""))
	if room_key.is_empty():
		return 0
	var kind := str(pack.get("kind", "melee_chaser"))
	var is_nurse := kind == "ranged_caster"
	return _place_kind_line(parent, centers, room_key, pack.get("origin_local_m", [0.0, 0.0]) as Array, pack.get("axis_local_m", [1.0, 0.0]) as Array, float(pack.get("spread_m", 1.6)), int(pack.get("count", 0)), "nurse" if is_nurse else "zombie", label)


func _place_kind_line(parent: Node3D, centers: Dictionary, room_key: String, origin: Array, axis: Array, spread: float, count: int, simple_kind: String, label: String) -> int:
	if count <= 0:
		return 0
	var ax := Vector2(float(axis[0]), float(axis[1]))
	if ax.length_squared() < 1e-6:
		ax = Vector2(1.0, 0.0)
	ax = ax.normalized()
	var row := float(count - 1) * 0.5
	for i in count:
		var local := [float(origin[0]) + ax.x * (float(i) - row) * spread, float(origin[1]) + ax.y * (float(i) - row) * spread]
		var pos: Variant = _local_to_world(centers, room_key, local)
		if pos == null:
			continue
		_place_monster(parent, pos as Vector3, label, simple_kind, i)
	return count


func _place_monster(parent: Node3D, pos: Vector3, label: String, simple_kind: String, index: int) -> void:
	var model: Node3D
	if simple_kind == "nurse":
		model = SIMPLE_MONSTER_SCRIPT.build_monster_nurse(false)
		model.scale = Vector3.ONE * 1.5
	else:
		model = SIMPLE_MONSTER_SCRIPT.build_patient_zombie()
		model.scale = Vector3.ONE * 1.36
	model.name = "%s_%s_%02d" % [SIMPLE_MONSTER_SCRIPT.ZOMBIE_NODE_NAME if simple_kind == "zombie" else SIMPLE_MONSTER_SCRIPT.NURSE_NODE_NAME, label, index]
	var holder := Node3D.new()
	holder.name = "Holder_%s_%02d" % [label, index]
	holder.position = Vector3(pos.x, 0.02, pos.z)
	holder.rotation.y = fposmod(float(index) * 0.7 + float(label.hash() % 7) * 0.45, TAU)
	parent.add_child(holder)
	holder.add_child(model)


func _marker_material(key: String, color: Color) -> StandardMaterial3D:
	var owned := get_meta("_marker_materials", {}) as Dictionary
	if owned.has(key):
		return owned[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	owned[key] = mat
	set_meta("_marker_materials", owned)
	return mat


func _add_trigger_ring(parent: Node3D, centers: Dictionary, room_key: String, local: Array, radius: float, color: Color, label: String) -> void:
	var pos: Variant = _local_to_world(centers, room_key, local)
	if pos == null:
		return
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.15, radius - 0.18)
	mesh.outer_radius = radius
	mesh.rings = 48
	mesh.ring_segments = 6
	var ring := MeshInstance3D.new()
	ring.name = label
	ring.mesh = mesh
	ring.material_override = _marker_material(label, color)
	ring.position = (pos as Vector3) + Vector3.UP * 0.07
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)


func _add_flashlight_hint(parent: Node3D, centers: Dictionary) -> void:
	# room_01 → room_02 的 10 m 手电感应门：在 room_01 侧门前画提示门框（黄）+ 7.5 m 触发半径圆环。
	if not centers.has("room_01"):
		return
	var center: Array = centers["room_01"] as Array
	var door_pos := Vector3(float(center[0]) + 2.5, 0.0, float(center[1]) - 20.0)
	_add_trigger_ring(parent, centers, "room_01", [2.5, -20.0 + 7.5], 7.5, Color(0.95, 0.72, 0.16, 0.8), "Trigger_FlashlightArea")
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(10.0, 0.12, 0.4)
	var bar := MeshInstance3D.new()
	bar.name = "FlashlightDoorHint"
	bar.mesh = bar_mesh
	bar.material_override = _marker_material("flashlight_door", Color(0.95, 0.72, 0.16, 0.95))
	bar.position = door_pos + Vector3.UP * 2.6
	parent.add_child(bar)


func _make_boss_marker() -> Node3D:
	var root := Node3D.new()
	root.name = "MiniBossMarker"
	var mesh := SphereMesh.new()
	mesh.radius = 0.9
	mesh.height = 1.8
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.material_override = _marker_material("boss_marker", Color(0.55, 0.08, 0.10))
	body.position = Vector3(0.0, 1.5, 0.0)
	root.add_child(body)
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.7, 0.6, 0.7)
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = _marker_material("boss_marker_dark", Color(0.18, 0.05, 0.06))
	head.position = Vector3(0.0, 2.75, 0.0)
	root.add_child(head)
	return root


func _entry_room_center() -> Array:
	var floor_data: Dictionary = _floors[_floor_index] as Dictionary
	var boxes: Array = floor_data.get("boxes", []) as Array
	for box_value in boxes:
		var box: Dictionary = box_value as Dictionary
		if str(box.get("room_key", "")) == "entry" and str(box.get("kind", "")) == "floor":
			var center: Array = box.get("center_m", [0.0, 0.0, 0.0]) as Array
			return [float(center[0]), float(center[1])]
	return [0.0, 0.0]


func _refresh_hud() -> void:
	if _status_label == null or _floors.is_empty():
		return
	var floor_data: Dictionary = _floors[_floor_index] as Dictionary
	_floor_label.text = "%s %s  ·  每房 大 2 / 中 2 / 小 2" % [str(floor_data.get("tag", "")), str(floor_data.get("name", ""))]
	var reload_text := "换弹中 %.2fs" % _reload_remaining_s if _reload_remaining_s > 0.0 else "就绪"
	var dash_text := "冲刺就绪" if _dash_cooldown_remaining_s <= 0.0 else "冲刺 %.2fs" % _dash_cooldown_remaining_s
	var hit_summary := "未开火"
	if _last_hit_kind == "fell_in_pit":
		hit_summary = "跌入桥坑，已回入口"
	elif not _last_hit_kind.is_empty():
		hit_summary = "%s  %.2f m" % [_last_hit_kind, _last_hit_distance_m]
	_status_label.text = "S1 独立走查 · 手枪代表基线 15m / 20发  %d / %d  ·  %s  ·  %s\n最近弹道：%s  射击 %d 次" % [
		_ammo, PISTOL_MAGAZINE_SIZE, reload_text, dash_text,
		hit_summary, _shot_count,
	]


func aim_plane_point(screen_position: Vector2) -> Vector3:
	if _camera == null:
		return _aim_point
	var ray_origin := _camera.project_ray_origin(screen_position)
	var ray_direction := _camera.project_ray_normal(screen_position)
	var plane_origin := _player.global_position + Vector3(0.0, AIM_TARGET_HEIGHT_M, 0.0)
	var intersection: Variant = Plane(Vector3.UP, plane_origin).intersects_ray(ray_origin, ray_direction)
	if intersection == null:
		return _aim_point
	return intersection as Vector3


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _camera != null:
		_aim_point = aim_plane_point(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _player != null:
		_aim_point = aim_plane_point(event.position)
		attempt_fire()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1:
				_switch_floor(0)
			KEY_2:
				_switch_floor(1)
			KEY_3:
				_switch_floor(2)
			KEY_BRACKETLEFT:
				_switch_floor(_floor_index - 1)
			KEY_BRACKETRIGHT:
				_switch_floor(_floor_index + 1)
			KEY_ESCAPE:
				get_tree().quit()
			KEY_R:
				start_reload()


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	if _player.position.y < PIT_RESET_Y_M:
		_return_to_spawn()
		return
	_shot_cooldown_s = maxf(0.0, _shot_cooldown_s - delta)
	_dash_cooldown_remaining_s = maxf(0.0, _dash_cooldown_remaining_s - delta)
	if _reload_remaining_s > 0.0:
		_reload_remaining_s = maxf(0.0, _reload_remaining_s - delta)
		if _reload_remaining_s <= 0.0:
			_ammo = PISTOL_MAGAZINE_SIZE
			_refresh_hud()
	var input_vector := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var planar_input := Vector3(input_vector.x, 0.0, input_vector.y)
	if planar_input.length_squared() > 1.0:
		planar_input = planar_input.normalized()
	if _dash_remaining_s > 0.0:
		_dash_remaining_s -= delta
		_player.velocity.x = _dash_direction.x * DASH_SPEED_MPS
		_player.velocity.z = _dash_direction.z * DASH_SPEED_MPS
	elif Input.is_action_just_pressed("dash") and _dash_cooldown_remaining_s <= 0.0:
		_dash_direction = planar_input.normalized() if planar_input.length_squared() > 0.01 else _player.global_transform.basis.z * -1.0
		_dash_remaining_s = DASH_DURATION_S
		_dash_cooldown_remaining_s = DASH_COOLDOWN_S
	else:
		_player.velocity.x = planar_input.x * MOVE_SPEED_MPS
		_player.velocity.z = planar_input.z * MOVE_SPEED_MPS
	_player.velocity.y = maxf(_player.velocity.y - 24.0 * delta, -32.0)
	_player.move_and_slide()
	var flat_aim := _aim_point - _player.global_position
	flat_aim.y = 0.0
	if flat_aim.length_squared() > 0.0001:
		var look_direction := flat_aim.normalized()
		_player.rotation.y = atan2(-look_direction.x, -look_direction.z)
	_update_review_camera()
	if _pointer != null:
		_pointer.position = Vector3(_aim_point.x, _player.global_position.y + AIM_TARGET_HEIGHT_M, _aim_point.z)
	_refresh_hud()


func _update_review_camera() -> void:
	if _player == null or _camera == null:
		return
	var focus := _player.global_position + Vector3(0.0, 0.45, -0.75)
	var desired := _player.global_position + CAMERA_LOCAL_OFFSET
	var space_state := get_viewport().find_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(focus, desired, 1)
	query.collide_with_areas = false
	query.exclude = [_player.get_rid()]
	var hit := space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_position: Vector3 = hit.get("position", desired) as Vector3
		var inward := focus - hit_position
		desired = hit_position + inward.normalized() * 0.22
	_camera.global_position = desired
	_camera.look_at(focus, Vector3.UP)


func _return_to_spawn() -> void:
	_player.global_position = _spawn_point
	_player.velocity = Vector3.ZERO
	_aim_point = _spawn_point + Vector3(4.0, AIM_TARGET_HEIGHT_M, 0.0)
	_last_hit_kind = "fell_in_pit"
	_last_hit_distance_m = 0.0


func start_reload() -> void:
	if _reload_remaining_s > 0.0 or _ammo >= PISTOL_MAGAZINE_SIZE:
		return
	_reload_remaining_s = PISTOL_RELOAD_TIME_S
	_refresh_hud()


func attempt_fire() -> bool:
	if _player == null or _shot_cooldown_s > 0.0 or _reload_remaining_s > 0.0 or _ammo <= 0:
		return false
	_shot_cooldown_s = 1.0 / PISTOL_FIRE_RATE
	_ammo -= 1
	_shot_count += 1
	var origin := _player.global_position + Vector3(0.0, AIM_TARGET_HEIGHT_M, 0.0)
	var flat_direction := Vector3(_aim_point.x - origin.x, 0.0, _aim_point.z - origin.z)
	if flat_direction.length_squared() < 0.0001:
		flat_direction = Vector3(-sin(_player.rotation.y), 0.0, -cos(_player.rotation.y))
	flat_direction = flat_direction.normalized()
	var space_state := get_viewport().find_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + flat_direction * PISTOL_RANGE_M, 3)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [_player.get_rid()]
	var hit := space_state.intersect_ray(query)
	var end_point := origin + flat_direction * PISTOL_RANGE_M
	_last_hit_kind = "range_end"
	_last_hit_distance_m = PISTOL_RANGE_M
	_last_hit_position = end_point
	if not hit.is_empty():
		end_point = hit.get("position", end_point) as Vector3
		_last_hit_position = end_point
		_last_hit_distance_m = origin.distance_to(end_point)
		var collider := hit.get("collider") as Object
		if collider is StaticBody3D:
			_last_hit_kind = str((collider as StaticBody3D).get_meta("s1_layer", "structure"))
		else:
			_last_hit_kind = "unknown"
	_draw_shot_trace(origin, end_point, _last_hit_kind == "range_end")
	_refresh_hud()
	return true


func _draw_shot_trace(origin: Vector3, end_point: Vector3, reaches_limit: bool) -> void:
	for child in _shot_root.get_children():
		_shot_root.remove_child(child)
		child.queue_free()
	var difference := end_point - origin
	var length := difference.length()
	if length < 0.02:
		return
	var direction := difference / length
	var trace_material := StandardMaterial3D.new()
	trace_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trace_material.albedo_color = Color(1.0, 0.83, 0.38, 0.96) if reaches_limit else Color(0.92, 0.98, 1.0, 0.95)
	trace_material.no_depth_test = true
	var trace_mesh := BoxMesh.new()
	trace_mesh.size = Vector3(0.028, 0.028, length)
	trace_mesh.material = trace_material
	var trace := MeshInstance3D.new()
	trace.name = "Trace"
	trace.mesh = trace_mesh
	trace.position = origin + difference * 0.5
	trace.rotation.y = atan2(-direction.x, -direction.z)
	_shot_root.add_child(trace)
	var marker_material := StandardMaterial3D.new()
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.albedo_color = Color(1.0, 0.33, 0.22, 0.95) if not reaches_limit else Color(1.0, 0.72, 0.22, 0.95)
	marker_material.no_depth_test = true
	var marker := MeshInstance3D.new()
	marker.name = "Impact"
	var marker_mesh := SphereMesh.new()
	marker_mesh.radius = 0.095
	marker_mesh.height = 0.19
	marker_mesh.radial_segments = 10
	marker_mesh.rings = 4
	marker_mesh.material = marker_material
	marker.mesh = marker_mesh
	marker.position = end_point
	_shot_root.add_child(marker)


func get_walkthrough_snapshot() -> Dictionary:
	var floor_data: Dictionary = _floors[_floor_index] as Dictionary if not _floors.is_empty() else {}
	var counts := {"large": 0, "medium": 0, "small": 0}
	var colliders := 0
	if _level_root != null:
		for child in _level_root.get_children():
			for object in child.get_children():
				if object is StaticBody3D and object.has_node("Collider"):
					colliders += 1
				if object is StaticBody3D and str(object.get_meta("s1_layer", "")) == "furniture":
					var category := str(object.get_meta("s1_category", ""))
					if counts.has(category):
						counts[category] = int(counts[category]) + 1
	return {
		"stage": "S1_whitebox_walkthrough",
		"level_id": str(_geometry.get("level_id", "")),
		"floor_index": _floor_index,
		"floor_tag": str(floor_data.get("tag", "")),
		"floor_name": str(floor_data.get("name", "")),
		"wall_height_m": float(_geometry.get("wall_height_m", 0.0)),
		"colliders": colliders,
		"furniture_counts": counts,
		"furniture_total": int(counts["large"]) + int(counts["medium"]) + int(counts["small"]),
		"player_position": _player.global_position if _player != null else Vector3.ZERO,
		"character_body": _player is CharacterBody3D,
		"player_radius_m": PLAYER_RADIUS_M,
		"player_height_m": PLAYER_HEIGHT_M,
		"projectile_range_m": PISTOL_RANGE_M,
		"aim_target_height_m": AIM_TARGET_HEIGHT_M,
		"ammo": _ammo,
		"magazine_size": PISTOL_MAGAZINE_SIZE,
		"reloading": _reload_remaining_s > 0.0,
		"shots": _shot_count,
		"last_hit_kind": _last_hit_kind,
		"last_hit_distance_m": _last_hit_distance_m,
		"last_hit_position": _last_hit_position,
		"camera_position": _camera.global_position if _camera != null else Vector3.ZERO,
		"camera_fov_deg": CAMERA_FOV_DEG,
		"monster_markers": int(get_meta("s3_monster_markers", 0)),
		"zombie_markers": int(get_meta("s3_zombie_markers", 0)),
		"nurse_markers": int(get_meta("s3_nurse_markers", 0)),
		"trigger_markers": int(get_meta("s3_trigger_markers", 0)),
		"marker_records": _marker_records.duplicate(true),
	}


func select_floor_for_test(floor_index: int) -> void:
	_switch_floor(floor_index)


func teleport_player_for_test(new_position: Vector3) -> void:
	if _player == null:
		return
	_player.global_position = new_position
	_player.velocity = Vector3.ZERO
	_aim_point = new_position + Vector3(4.0, AIM_TARGET_HEIGHT_M, 0.0)


func set_aim_plane_for_test(world_point: Vector3) -> void:
	_aim_point = Vector3(world_point.x, _player.global_position.y + AIM_TARGET_HEIGHT_M, world_point.z)


func clear_shot_cooldown_for_test() -> void:
	_shot_cooldown_s = 0.0
