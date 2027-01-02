extends Node3D
## Headless structural and input-driven verification of the standalone S1 hospital
## walkthrough. It opens the real review scene; it never uses save-backed runtime.

const SCENE_PATH := "res://scenes/Expedition02S1Walkthrough.tscn"
const GEOMETRY_PATH := "res://data/level_plans/expedition_02/validation/scene_geometry.json"
const FURNISHING_PATH := "res://data/level_plans/expedition_02/furnishing_placement.json"
const PLANS := [
	"res://data/level_plans/expedition_02/floors/floor_03.json",
	"res://data/level_plans/expedition_02/floors/floor_02.json",
	"res://data/level_plans/expedition_02/floors/floor_01.json",
]
const EXPECTED_COUNTS := [
	{"floor": 35, "frame": 24, "furniture": 266, "lintel": 24, "wall": 98},
	{"floor": 19, "frame": 3, "furniture": 36, "lintel": 3, "wall": 64},
	{"floor": 17, "frame": 3, "furniture": 36, "lintel": 3, "wall": 52},
]
const EXPECTED_ROOM_COUNTS := [35, 19, 17]
const MOVE_ACTIONS := ["move_left", "move_right", "move_up", "move_down"]

var _failures: Array[String] = []
var _checks := 0
var _door_crossings := 0
var _scene: Node


func _ready() -> void:
	await get_tree().process_frame
	await _verify()
	_report()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _read_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(ProjectSettings.globalize_path(path))
	var value: Variant = JSON.parse_string(text)
	if value is Dictionary:
		return value as Dictionary
	return {}


func _verify() -> void:
	var packed_scene := load(SCENE_PATH) as PackedScene
	_check(packed_scene != null, "S1 walkthrough scene loads")
	if packed_scene == null:
		return
	_scene = packed_scene.instantiate()
	add_child(_scene)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var geometry := _read_json(GEOMETRY_PATH)
	_check(is_equal_approx(float(geometry.get("wall_height_m", 0.0)), 12.0), "geometry wall height is 12.0m")
	_check(str(geometry.get("level_id", "")) == "expedition_02", "geometry level is expedition_02")
	var geometry_floors: Array = geometry.get("floors", []) as Array
	_check(geometry_floors.size() == 3, "three independent review floors")
	if geometry_floors.size() != 3:
		return
	var placement := _read_json(FURNISHING_PATH)
	var placement_floors: Array = placement.get("floors", []) as Array
	var total_furniture := 0
	var floor3_snapshot: Dictionary = {}
	for floor_index in 3:
		_scene.call("select_floor_for_test", floor_index)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var snapshot: Dictionary = _scene.call("get_walkthrough_snapshot") as Dictionary
		if floor_index == 0:
			floor3_snapshot = snapshot
		var raw: Dictionary = geometry_floors[floor_index] as Dictionary
		var expected: Dictionary = EXPECTED_COUNTS[floor_index] as Dictionary
		var actual_counts := _count_geometry_kinds(raw)
		for kind in expected:
			_check(int(actual_counts.get(kind, -1)) == int(expected[kind]), "floor %d %s source count" % [floor_index, kind])
		_check(int(snapshot.get("colliders", -1)) == (raw.get("boxes", []) as Array).size(), "floor %d every box has collider" % floor_index)
		_check(bool(snapshot.get("character_body", false)), "floor %d has CharacterBody3D walker" % floor_index)
		_check(is_equal_approx(float(snapshot.get("wall_height_m", 0.0)), 12.0), "floor %d wall height 12.0m" % floor_index)
		_check(is_equal_approx(float(snapshot.get("player_radius_m", 0.0)), 0.272), "floor %d player radius follows baseline" % floor_index)
		_check(is_equal_approx(float(snapshot.get("projectile_range_m", 0.0)), 15.0), "floor %d pistol range baseline" % floor_index)
		var furniture_counts: Dictionary = snapshot.get("furniture_counts", {}) as Dictionary
		_check(int(furniture_counts.get("large", 0)) == int(expected["furniture"]) - (140 if floor_index == 0 else 20), "floor %d large furniture count" % floor_index)
		_check(int(furniture_counts.get("medium", 0)) == (70 if floor_index == 0 else 10), "floor %d medium furniture count" % floor_index)
		_check(int(furniture_counts.get("small", 0)) == (70 if floor_index == 0 else 10), "floor %d small furniture count" % floor_index)
		total_furniture += int(snapshot.get("furniture_total", 0))
		var placement_rooms: Array = (placement_floors[floor_index] as Dictionary).get("rooms", []) as Array
		var expected_room_count: int = EXPECTED_ROOM_COUNTS[floor_index]
		_check(placement_rooms.size() == expected_room_count, "floor %d placement covers every room" % floor_index)
		var empty_lanes := {}
		if floor_index > 0:
			for spec in _read_json(PLANS[floor_index]).rooms:
				if spec.role == "main":
					_check(is_equal_approx(minf(spec.size_m[0], spec.size_m[1]), 5.0), "%s five metre lane" % spec.key)
					empty_lanes[spec.key] = true
		for room_value in placement_rooms:
			var room := room_value as Dictionary
			var instances: Array = room.get("instances", []) as Array
			if empty_lanes.has(room.room_key):
				_check(instances.is_empty() and _room_bodies(floor_index, room.room_key).is_empty(), "%s unobstructed lane" % room.room_key)
				continue
			var covers := 0
			var per_category := {"large": 0, "medium": 0, "small": 0}
			for instance_value in instances:
				var item := instance_value as Dictionary
				var category := str(item.get("category", ""))
				if item.get("structural_cover", false):
					covers += 1
					_check(float(item.size_m[0]) >= 4.0 and category == "large", "long structural cover %s" % item.instance_id)
				per_category[category] = int(per_category.get(category, 0)) + 1
			_check(instances.size() == 6 + covers and int(per_category["large"]) == 2 + covers and int(per_category["medium"]) == 2 and int(per_category["small"]) == 2, "floor %d %s has 2 large + 2 medium + 2 small plus cover" % [floor_index, str(room.get("room_key", ""))])
			_check(_room_bodies(floor_index, str(room.get("room_key", ""))).size() == instances.size(), "floor %d %s instantiates all furniture proxies" % [floor_index, str(room.get("room_key", ""))])
		_check(int(snapshot.get("ammo", 0)) == 20, "floor %d starts with a full magazine" % floor_index)
		_check(_player_grounded(0.08), "floor %d spawn is grounded" % floor_index)
		_check(_review_camera_in_same_room(), "floor %d camera follows player" % floor_index)
		await _verify_floor_doors(floor_index)
	_check(total_furniture == 338, "all 338 furniture proxies instantiated across 3 floors")
	_check(int(floor3_snapshot.get("zombie_markers", 0)) == 285, "3F walkthrough places 285 patient-zombie simple models")
	_check(int(floor3_snapshot.get("nurse_markers", 0)) == 21, "3F walkthrough places 21 monster-nurse simple models (15 combat + 6 crawl)")
	_check(int(floor3_snapshot.get("monster_markers", 0)) == 285 + 21 + 1, "3F walkthrough monster markers include one miniboss placeholder marker")
	_check(int(floor3_snapshot.get("trigger_markers", 0)) >= 10, "3F walkthrough places trigger markers (2 red rings + corner ambush + flashlight area + 6 crawl lanes)")
	await _verify_shooting_and_movement()


func _count_geometry_kinds(raw: Dictionary) -> Dictionary:
	var result := {}
	for box_value in raw.get("boxes", []) as Array:
		var box := box_value as Dictionary
		var kind := str(box.get("kind", ""))
		result[kind] = int(result.get(kind, 0)) + 1
	return result


func _room_bodies(floor_index: int, room_key: String) -> Array[StaticBody3D]:
	var bodies: Array[StaticBody3D] = []
	var root := _scene.get_node_or_null("WalkthroughGeometry/Room_" + room_key)
	if root == null:
		return bodies
	for child in root.get_children():
		if child is StaticBody3D and str((child as StaticBody3D).get_meta("s1_layer", "")) == "furniture":
			bodies.append(child as StaticBody3D)
	return bodies


func _player_grounded(tolerance: float) -> bool:
	var player := get_tree().get_first_node_in_group("s1_walkthrough_player") as CharacterBody3D
	return player != null and player.is_on_floor() and absf(player.global_position.y) <= tolerance


func _review_camera_in_same_room() -> bool:
	var camera := get_tree().get_first_node_in_group("s1_walkthrough_camera") as Camera3D
	if camera == null:
		return false
	return camera.global_position.y > 4.0 and camera.global_position.y < 13.0


func _release_move_actions() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)


func _walk_to(target: Vector3, max_frames: int = 150) -> bool:
	var player := get_tree().get_first_node_in_group("s1_walkthrough_player") as CharacterBody3D
	if player == null:
		return false
	var start := player.global_position
	for _i in max_frames:
		var offset := target - player.global_position
		offset.y = 0.0
		if offset.length() <= 0.18:
			_release_move_actions()
			return true
		var direction := offset.normalized()
		if direction.x > 0.35:
			Input.action_press("move_right")
			Input.action_release("move_left")
		elif direction.x < -0.35:
			Input.action_press("move_left")
			Input.action_release("move_right")
		else:
			Input.action_release("move_left")
			Input.action_release("move_right")
		if direction.z > 0.35:
			Input.action_press("move_down")
			Input.action_release("move_up")
		elif direction.z < -0.35:
			Input.action_press("move_up")
			Input.action_release("move_down")
		else:
			Input.action_release("move_up")
			Input.action_release("move_down")
		await get_tree().physics_frame
	_release_move_actions()
	return player.global_position.distance_to(start) > 0.25 and (target - player.global_position).length() <= 0.5


func _verify_floor_doors(floor_index: int) -> void:
	var floor_plan := _read_json(PLANS[floor_index])
	var rooms: Array = floor_plan.get("rooms", []) as Array
	var seen_links: Dictionary = {}
	for room_value in rooms:
		var room := room_value as Dictionary
		var center: Array = room.get("center_m", [0.0, 0.0]) as Array
		for port_value in room.get("connection_ports", []) as Array:
			var port := port_value as Dictionary
			var target_key := str(port.get("target", ""))
			var link_key := str(room.get("key", "")) + ">" + target_key
			var reverse_key := target_key + ">" + str(room.get("key", ""))
			if seen_links.has(link_key) or seen_links.has(reverse_key):
				continue
			seen_links[link_key] = true
			var local_position: Array = port.get("position_m", [0.0, 0.0]) as Array
			var outward: Array = port.get("outward", [0.0, 1.0]) as Array
			var anchor := Vector3(float(center[0]) + float(local_position[0]), 0.025, float(center[1]) + float(local_position[1]))
			var normal := Vector3(float(outward[0]), 0.0, float(outward[1]))
			var start := anchor - normal * 1.15
			var end := anchor + normal * 1.15
			_scene.call("teleport_player_for_test", start)
			await get_tree().physics_frame
			var reached := await _walk_to(end, 140)
			_check(reached, "floor %d door %s -> %s crosses without collision" % [floor_index, str(room.get("key", "")), target_key])
			if reached:
				_door_crossings += 1


func _verify_shooting_and_movement() -> void:
	_scene.call("select_floor_for_test", 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := get_tree().get_first_node_in_group("s1_walkthrough_player") as CharacterBody3D
	_check(player != null, "3F walker acquired for input tests")
	if player == null:
		return
	var start := player.global_position
	var target := start + Vector3(2.8, 0.0, 0.0)
	_check(await _walk_to(target, 90), "WASD-equivalent input moves the CharacterBody3D")
	_check(player.global_position.x > start.x + 2.0, "movement covers expected planar distance")
	_scene.call("select_floor_for_test", 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player = get_tree().get_first_node_in_group("s1_walkthrough_player") as CharacterBody3D
	_scene.call("teleport_player_for_test", Vector3(143.7, 0.025, 110.0))
	await get_tree().physics_frame
	_scene.call("set_aim_plane_for_test", Vector3(143.7, 0.0, 125.0))
	_scene.call("clear_shot_cooldown_for_test")
	_check(bool(_scene.call("attempt_fire")), "left-click fire path accepts a shot")
	await get_tree().physics_frame
	var wall_shot: Dictionary = _scene.call("get_walkthrough_snapshot") as Dictionary
	_check(str(wall_shot.get("last_hit_kind", "")) == "furniture", "pistol ray is stopped by the room's large furniture collision")
	_check(float(wall_shot.get("last_hit_distance_m", 0.0)) < 15.0, "furniture blocks the ray before the 15m pistol range")
	_check(int(wall_shot.get("shots", 0)) == 1 and int(wall_shot.get("ammo", 0)) == 19, "firing consumes one round")
	_check(not bool(_scene.call("attempt_fire")), "4.6/s fire cooldown rejects immediate second shot")
	_scene.call("start_reload")
	_check(bool((_scene.call("get_walkthrough_snapshot") as Dictionary).get("reloading", false)), "R reload path starts a 1.4s reload")
	for _i in 100:
		await get_tree().physics_frame
	var reloaded: Dictionary = _scene.call("get_walkthrough_snapshot") as Dictionary
	_check(int(reloaded.get("ammo", 0)) == 20 and not bool(reloaded.get("reloading", false)), "reload restores the 20-round magazine")
	# The 9 m counter now grows west from the east wall. Its inner tip is at x=135.65.
	_scene.call("teleport_player_for_test", Vector3(140.0, 0.025, 100.0))
	await get_tree().physics_frame
	_scene.call("set_aim_plane_for_test", Vector3(140.0, 0.0, 90.0))
	_scene.call("clear_shot_cooldown_for_test")
	_scene.call("attempt_fire")
	var counter_shot: Dictionary = _scene.call("get_walkthrough_snapshot")
	_check(counter_shot.last_hit_kind == "furniture" and counter_shot.last_hit_distance_m < 3.0, "3F counter blocks direct fire at the east edge")
	_check(not await _walk_to(Vector3(140.0, 0.025, 96.0), 75) and player.global_position.z >= 97.5, "3F counter stops direct movement")
	_check(await _walk_to(Vector3(134.0, 0.025, 98.5), 150), "3F can turn around the counter")
	_check(await _walk_to(Vector3(134.0, 0.025, 92.0), 150), "3F can flank along the inner side")
	_scene.call("teleport_player_for_test", Vector3(143.0, 0.025, 102.5))
	await get_tree().physics_frame
	_check(await _walk_to(Vector3(130.0, 0.025, 100.0), 270), "3F direct entry lane to centre is clear")
	_scene.call("select_floor_for_test", 1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player = get_tree().get_first_node_in_group("s1_walkthrough_player") as CharacterBody3D
	_check(player != null, "2F walker acquired after floor switch")
	if player == null:
		return
	_scene.call("teleport_player_for_test", Vector3(50.0, 0.025, 62.5))
	await get_tree().physics_frame
	_scene.call("set_aim_plane_for_test", Vector3(70.0, 0.0, 62.5))
	_scene.call("clear_shot_cooldown_for_test")
	_scene.call("attempt_fire")
	var long_shot: Dictionary = _scene.call("get_walkthrough_snapshot")
	_check(str(long_shot.get("last_hit_kind", "")) == "range_end", "15m ray along west lane")
	_check(is_equal_approx(float(long_shot.get("last_hit_distance_m", 0)), 15.0), "range remains 15m")
	_scene.call("set_aim_plane_for_test", Vector3(50.0, 0.0, 78.0))
	_scene.call("clear_shot_cooldown_for_test")
	_scene.call("attempt_fire")
	var shot: Dictionary = _scene.call("get_walkthrough_snapshot")
	_check(shot.get("last_hit_kind") == "wall", "solid lane wall blocks transverse shot")
	_check(absf(float(shot.get("last_hit_distance_m", 0))-2.5) < 0.4, "5 m lane wall is 2.5 m from centre")

	for n in [2, 1]:
		var config := _read_json("res://data/level_plans/expedition_02/gameplay/floor_%02d_gameplay.json" % n)
		_check(config.routes.size() >= 2, "%dF alternate paths" % n)
		for label in config.routes:
			_scene.call("select_floor_for_test", 3 - n)
			await get_tree().physics_frame
			await get_tree().physics_frame
			var route: Dictionary = config.routes[label]
			var points: Array = route.points
			var reached := true
			for pair in points:
				if not await _walk_to(Vector3(pair[0], 0.025, pair[1]), 1000):
					print("Blocked at ", pair)
					reached = false
					break
			_check(reached, "%dF %s continuous walk %.1f m" % [n, label, route.length_m])


func _report() -> void:
	_release_move_actions()
	print("EXPEDITION02_S1_WALKTHROUGH_CHECKED checks=%d door_crossings=%d" % [_checks, _door_crossings])
	if _failures.is_empty():
		print("EXPEDITION02_S1_WALKTHROUGH_OK checks=%d door_crossings=%d" % [_checks, _door_crossings])
		get_tree().quit(0)
		return
	for failure in _failures:
		printerr("EXPEDITION02_S1_WALKTHROUGH_FAIL: %s" % failure)
	print("EXPEDITION02_S1_WALKTHROUGH_FAILED failures=%d" % _failures.size())
	get_tree().quit(1)
