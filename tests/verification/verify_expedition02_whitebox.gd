extends Node
## Expedition 02 S1 formal-runtime verification.
## Requires isolated APPDATA/LOCALAPPDATA before Autoload; never run as core.
## Checks the three floor shells on the real runtime scene, then walks the
## production stair handoff 3F -> 2F -> 1F through ExpeditionLoadingScreen.

const TARGET := "res://scenes/ExpeditionLevel02_3D.tscn"
const POTION_ID := "item_health_potion"

var _failures: Array[String] = []
var _checks := 0


func _ready() -> void:
	await get_tree().process_frame
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("EXP02_WHITEBOX PASS ", label)
	else:
		_failures.append(label)
		print("EXP02_WHITEBOX FAIL ", label)


func _settle(frames := 4) -> void:
	for _i in range(frames):
		await get_tree().physics_frame


func _run() -> void:
	if BaseManager != null and BaseManager.has_method("clear_active_run_checkpoint"):
		BaseManager.clear_active_run_checkpoint("verify_expedition02_whitebox")
	await _probe_floor(3)
	await _probe_floor(2)
	await _probe_floor(1)
	await _probe_transitions()
	print("EXP02_WHITEBOX_DONE checks=%d failures=%d %s" % [_checks, _failures.size(), str(_failures)])
	get_tree().quit(0 if _failures.is_empty() else 1)


func _probe_floor(floor_number: int) -> void:
	var scene := load(TARGET).instantiate() as TowerDescent3D
	scene.test_mode = true
	scene.gameplay_controllers_enabled = false
	scene._expedition_display_floor_number = floor_number
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	for _i in range(32):
		await get_tree().process_frame
	await _settle(4)
	_check(is_instance_valid(scene) and not scene._expedition_bootstrap_failed, "F%d bootstrap" % floor_number)
	await _probe_camera_wall_lift(scene, floor_number)
	var rows := _floor_rows(floor_number)
	var expected_rooms := 35 if floor_number == 3 else rows.size()
	var expected_total := 266 if floor_number == 3 else _expected_furniture(rows)
	_check(scene._rooms.size() == expected_rooms, "F%d room count %d" % [floor_number, scene._rooms.size()])
	_check(_furniture_total(scene) == expected_total, "F%d %d furniture placements" % [floor_number, expected_total])
	# The stair room hands off during the streaming pass in production;
	# the dedicated transition probe below covers that handoff.
	scene._expedition_display_floor_transitioning = true
	var streamed_bodies := 0
	for room_value in scene._rooms:
		var room := room_value as DungeonRoom3D
		scene.player.global_position = room.global_position + Vector3(0.0, 0.25, 0.0)
		scene.player.velocity = Vector3.ZERO
		await _settle(8)
		var art := room.get_node_or_null("WardArt") as Node3D
		var roof := room.get_node_or_null("WardArt/WardCeiling") as MeshInstance3D
		_check(roof != null and roof.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			and is_zero_approx(scene.key_light.light_energy), "F%d %s sealed, no sunlight" % [floor_number, room.room_id])
		var lit := 0
		if art != null:
			for node in art.get_children():
				if node is OmniLight3D and node.light_energy > 0.0:
					lit += 1
		_check(lit <= 1, "F%d %s no wall light chains" % [floor_number, room.room_id])
		var matched: bool = art != null and art.get_meta("size_m", Vector2.ZERO) == room.get_dimensions()
		for item in room.whitebox_furnishings:
			var instance := art.get_node_or_null(str(item["instance_id"])) as Node3D if art != null else null
			var pos := item["local_origin_m"] as Array
			matched = matched and instance != null and instance.position.is_equal_approx(Vector3(float(pos[0]), float(item["base_z_m"]), float(pos[1])))
			matched = matched and is_zero_approx(angle_difference(instance.rotation.y, deg_to_rad(float(item["rotation_y_deg_godot"]))))
		_check(matched, "F%d %s art footprint and furniture transforms match" % [floor_number, room.room_id])
		var bodies := _furniture_bodies(room)
		streamed_bodies += bodies
		var dims := room.get_dimensions()
		var expected_bodies := 0 if floor_number != 3 and is_equal_approx(minf(dims.x, dims.y), 5.0) else room.whitebox_furnishings.size()
		_check(scene._current_room_id == room.room_id and room.get_stream_state() == DungeonRoom3D.STREAM_ACTIVE and bodies == expected_bodies, "F%d %s streams with %d furniture bodies" % [floor_number, room.room_id, expected_bodies])
		_check(_furniture_clear_of_forbidden_zones(room), "F%d %s furniture stays out of corners/doorways" % [floor_number, room.room_id])
	_check(streamed_bodies == expected_total, "F%d streamed furniture collision total %d" % [floor_number, streamed_bodies])
	if floor_number == 3:
		await _probe_entry_door(scene)
		await _probe_north_door_camera(scene, rows)
	await _probe_connections(scene, rows)
	scene._expedition_display_floor_transitioning = false
	_check(scene._enemy_nodes_by_room.is_empty() or scene._enemy_nodes_by_room.values().all(func(v: Array) -> bool: return v.is_empty()), "F%d no enemies" % floor_number)
	var flashlight := scene.player.get_node_or_null("PlayerFlashlight3D")
	_check(flashlight != null and flashlight.has_method("set_light_enabled"), "F%d flashlight available" % floor_number)
	if floor_number == 1:
		var extraction := _room_by_key(scene, "extraction")
		scene.player.global_position = extraction.global_position + Vector3(0.0, 0.25, 0.0)
		await _settle(8)
		var beacon := scene._extraction
		_check(beacon != null and beacon.is_inside_tree() and not bool(beacon.defense_encounter_enabled), "F1 extraction present with defense disabled")
	scene.set_process(false)
	scene.set_physics_process(false)
	get_tree().current_scene = self
	scene.queue_free()
	for _i in range(3):
		await get_tree().process_frame


func _probe_camera_wall_lift(scene: TowerDescent3D, floor_number: int) -> void:
	_check(scene.is_south_wall_camera_enabled(), "F%d expedition_02 defaults to south-wall camera lift on" % floor_number)
	var tagged := 0
	var untagged_level_wall := 0
	for value in scene._rooms:
		var room := value as DungeonRoom3D
		for node in room.find_children("*", "StaticBody3D", true, false):
			var body := node as StaticBody3D
			var wall_side := str(body.get_meta("whitebox_wall_side", ""))
			if wall_side.is_empty():
				continue
			var expects := wall_side.begins_with("north") or wall_side.begins_with("south")
			if bool(body.get_meta("camera_lower_wall", false)) == expects:
				tagged += 1
			elif not expects:
				untagged_level_wall += 1
	_check(tagged > 0 and untagged_level_wall == 0, "F%d whitebox north/south wall, transom and header carry camera_lower_wall" % floor_number)
	var start := _room_by_key(scene, "entry")
	if start == null:
		_check(false, "F%d entry room for camera probe" % floor_number)
		return
	scene._expedition_display_floor_transitioning = true
	scene.force_enter_room_for_test(start.room_id)
	var room := start
	var half_depth := room.get_dimensions().y * 0.5
	scene.player.velocity = Vector3.ZERO
	scene.player.set_physics_process(false)
	await _settle(4)
	var original_yaw := scene.player.global_rotation.y
	for probe_yaw in [0.0, PI]:
		var wall_z := half_depth - 1.1 if is_zero_approx(probe_yaw) else -half_depth + 1.1
		scene.player.global_position = room.global_position + Vector3(-2.5, 0.35, wall_z)
		scene.player.global_rotation.y = probe_yaw
		var distance := float(scene.call("_find_lower_camera_wall_distance"))
		_check(distance >= 0.0 and distance < 1.5, "F%d lower-wall probe hits the tagged horizontal wall at yaw %.1f (distance %.2f)" % [floor_number, probe_yaw, distance])
		for _i in range(75):
			scene.call("_update_camera_lower_wall_lift", 1.0 / 60.0, true)
		_check(bool(scene.get("_camera_lower_wall_detected")) and float(scene.get("_camera_lift_current_m")) > 0.25, "F%d camera lifts and retracts beside the south-wall proxy at yaw %.1f (lift %.2f)" % [floor_number, probe_yaw, float(scene.get("_camera_lift_current_m"))])
		scene.call("_apply_indoor_camera_pose")
		_check(scene.player.camera.global_position.y > 10.45, "F%d raised camera stays above the character at yaw %.1f" % [floor_number, probe_yaw])
	scene.set_debug_south_wall_camera_enabled(false)
	_check(not scene.is_south_wall_camera_enabled(), "F%d expedition_02 session override can disable the lift" % floor_number)
	scene.set_debug_south_wall_camera_enabled(true)
	_check(scene.is_south_wall_camera_enabled(), "F%d expedition_02 session override can re-enable the lift" % floor_number)
	scene.player.global_rotation.y = original_yaw
	scene.player.set_physics_process(true)
	scene.call("_update_camera_lower_wall_lift", 1.0, true)


func _floor_rows(number: int) -> Dictionary:
	var path := "res://data/level_plans/expedition_02/floors/floor_%02d.json" % number
	var plan := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
	var rows := {}
	for row in plan.rooms:
		rows[row.key] = row
	return rows


func _expected_furniture(rows: Dictionary) -> int:
	var total := 0
	for row in rows.values():
		if minf(row.size_m[0], row.size_m[1]) > 5.0:
			total += 8 if row.role == "branch" else 6
	return total


func _probe_north_door_camera(scene: TowerDescent3D, rows: Dictionary) -> void:
	scene.player.set_physics_process(false)
	for key in rows:
		var room := _room_by_key(scene, key)
		for port in rows[key].connection_ports:
			if port.outward[1] != -1 or port.door_kind == "open_passage":
				continue
			var other := _room_by_key(scene, port.target)
			var at := room.to_global(Vector3(port.position_m[0], 0.1, port.position_m[1]))
			scene.player.global_position = at + Vector3.BACK * 2.0
			scene.force_enter_room_for_test(room.room_id)
			await _settle(8)
			# A long hall may have multiple doors on one side. Resolve this exact leaf.
			var door := room.get_door_node_towards(other.room_id)
			if door == null:
				door = other.get_door_node_towards(room.room_id)
			_check(door != null, "%s -> %s north leaf" % [key, port.target])
			if door == null:
				continue
			door.set_open(true, true)
			var reverse := other.get_door_node_towards(room.room_id)
			if reverse != null and reverse != door:
				reverse.set_open(true, true)
			await _settle(4)
			var edge := float(port.door_width_m) * 0.5 - 0.55
			for x in [-edge, 0.0, edge]:
				scene.player.global_position = at + Vector3(x, 0, -0.1)
				scene._camera_trailing_current_m = scene._camera_profile_trailing_current_m
				scene._camera_lift_current_m = 0.0
				scene._update_camera_lower_wall_lift(1.0 / 60.0, true)
				scene._apply_indoor_camera_pose()
				_check(scene._camera_trailing_current_m <= 0.2 and scene._camera_lift_current_m > 0.25,
					"%s -> %s north door x=%.2f retracts on first probe" % [key, port.target, x])
				_check(scene.player.camera.global_position.z < at.z - 0.3,
					"%s -> %s lens clears lintel x=%.2f" % [key, port.target, x])
	scene.player.set_physics_process(true)


func _probe_connections(scene: TowerDescent3D, rows: Dictionary) -> void:
	var checked := {}
	var open_count := 0
	var side_count := 0
	for key in rows:
		var room := _room_by_key(scene, key)
		if room == null:
			_check(false, "missing %s" % key)
			continue
		for port in rows[key].connection_ports:
			var other := _room_by_key(scene, port.target)
			if other == null:
				_check(false, "missing target %s" % port.target)
				continue
			if scene._expedition_display_floor_number == 3 and port.door_kind != "open_passage":
				continue
			var edge := scene._edge_key(room.room_id, other.room_id)
			if checked.has(edge):
				continue
			checked[edge] = true
			var runtime := room.get_connection_port_towards(other.room_id)
			var back := other.get_connection_port_towards(room.room_id)
			_check(not runtime.is_empty() and not back.is_empty(), "%s reciprocal ports" % edge)
			var at := room.to_global(Vector3(port.position_m[0], 0.1, port.position_m[1]))
			var normal := Vector3(port.outward[0], 0, port.outward[1])
			scene.player.velocity = Vector3.ZERO
			scene.player.global_position = at - normal * 1.5
			scene.force_enter_room_for_test(room.room_id)
			await _settle(4)
			var door := room.get_door_node_towards(other.room_id)
			var opposite := other.get_door_node_towards(room.room_id)
			if port.door_kind == "open_passage":
				open_count += 1
				_check(door == null and opposite == null, "%s no door leaf on either side" % edge)
				for endpoint in [runtime, back]:
					_check(endpoint.get("door_kind", "") == "open_passage" and is_equal_approx(float(endpoint.get("door_width_m", 0)), 5.0), "%s 5m open port" % edge)
				var clear := true
				for offset in [-1.9, 0.0, 1.9]:
					var origin := at - normal * 1.15 + normal.cross(Vector3.UP) * float(offset)
					var pose := scene.player.global_transform
					pose.origin = origin
					if scene.player.test_move(pose, normal * 2.3):
						clear = false
					# Lintels and half-height crossbars block rays well above the player.
					for y in [2.6, 5.0, 10.5]:
						var start := origin + Vector3.UP * float(y)
						var ray := PhysicsRayQueryParameters3D.create(start, start + normal * 2.3, 1, [scene.player.get_rid()])
						if not scene.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
							clear = false
				_check(clear, "%s full-height unobstructed passage" % edge)
				# Move the real player capsule through the seam; ordinary room detection must pick it up.
				scene.player.set_physics_process(false)
				scene.player.move_and_collide(normal * 3.0)
				await _settle(5)
				_check(scene._current_room_id == other.room_id and (scene.player.global_position - at).dot(normal) > 1.0, "%s crosses without interaction, room changes" % edge)
				scene.player.set_physics_process(true)
			else:
				side_count += 1
				_check(door != null and opposite == door and not door.is_open, "%s side room door starts closed" % edge)
				if door == null:
					continue
				var candidate := scene.get_interaction_candidate(scene.player)
				var accepted := str(candidate.get("target_room_id", "")) == other.room_id and scene.perform_interaction(scene.player, candidate)
				await _settle(35)
				_check(accepted and door.is_open, "%s shared side door opens via interaction" % edge)
	if scene._expedition_display_floor_number == 3:
		_check(open_count == 18, "3F all 18 lane joins are open")
	else:
		_check(open_count > 0 and side_count > 0, "tested both corridors and side rooms")
	print("EXP02_WHITEBOX_CONNECTIONS floor=%d open=%d side=%d" % [scene._expedition_display_floor_number, open_count, side_count])


func _probe_entry_door(scene: TowerDescent3D) -> void:
	var start := _room_by_key(scene, "entry")
	if start == null:
		_check(false, "entry room available for door test")
		return
	scene.player.global_position = start.global_position + Vector3(0.0, 0.25, 0.0)
	scene._on_room_entered(start)
	await _settle(8)
	var child_id := ""
	for sid in start.door_targets.keys():
		var candidate := str(start.door_targets[sid])
		if not candidate.is_empty() and candidate != "facility":
			child_id = candidate
			break
	if child_id.is_empty():
		return
	var door := start.get_door_node_towards(child_id)
	_check(door != null and door.target_room_id == child_id and door.has_method("set_open"), "entry->%s formal door exists" % child_id)
	if door == null:
		return
	var port := start.get_connection_port_towards(child_id)
	scene.player.global_position = _door_stance(scene, door, str(port.get("side", "")))
	scene.player.velocity = Vector3.ZERO
	await _settle(3)
	var candidate := scene.get_interaction_candidate(scene.player)
	var accepted := str(candidate.get("target_room_id", "")) == child_id and str(candidate.get("door") as Variant) != "" and scene.perform_interaction(scene.player, candidate)
	_check(accepted, "entry->%s interaction accepted" % child_id)
	if accepted:
		await _settle(35)
		_check(door.is_open, "entry->%s door actually opens" % child_id)
	# Shared door is one instance visible from both sides.
	var child := scene._room_by_id.get(child_id) as DungeonRoom3D
	if child == null:
		return
	scene.player.global_position = child.global_position + Vector3(0.0, 0.25, 0.0)
	scene._on_room_entered(child)
	await _settle(8)
	var back_door := child.get_door_node_towards(start.room_id)
	_check(back_door != null and back_door == door, "shared door is one instance from both rooms")
	if back_door == null:
		return
	scene._open_edges.erase(scene._edge_key(start.room_id, child_id))
	door.set_open(false, true)
	await _settle(3)
	var child_port := child.get_connection_port_towards(start.room_id)
	scene.player.global_position = _door_stance(scene, back_door, str(child_port.get("side", "")))
	scene.player.velocity = Vector3.ZERO
	await _settle(3)
	var child_candidate := scene.get_interaction_candidate(scene.player)
	var child_accepted := str(child_candidate.get("target_room_id", "")) == start.room_id and scene.perform_interaction(scene.player, child_candidate)
	_check(child_accepted, "shared door interactive from child side")
	if child_accepted:
		await _settle(35)
		_check(back_door.is_open, "shared door opens from child side")


func _probe_transitions() -> void:
	var tree := get_tree()
	var first := load(TARGET).instantiate() as TowerDescent3D
	first.test_mode = false
	first.gameplay_controllers_enabled = false
	first.run_seed_override = 77020217
	if BaseManager != null and BaseManager.has_method("clear_active_run_checkpoint"):
		BaseManager.clear_active_run_checkpoint("verify_expedition02_transition")
	tree.root.add_child(first)
	tree.current_scene = first
	await _settle(90)
	_check(is_instance_valid(first) and not first._expedition_bootstrap_failed, "transition bootstrap 3F")
	_check(first._expedition_display_floor_number == 3 and first._rooms.size() == 35 and _furniture_total(first) == 266, "transition start is 3F 35 rooms / 266 furniture")
	if not is_instance_valid(first) or first._expedition_display_floor_number != 3:
		return
	first.player.current_hp = 42
	var backpack := first.get_inventory_module()
	var potion := BaseShopService.ensure_item_instance({"id": POTION_ID, "item_id": POTION_ID})
	if backpack != null:
		backpack.add_item(potion, 3)
	var flashlight := first.player.get_node_or_null("PlayerFlashlight3D")
	var charge_before := float(flashlight.get_charge_ratio()) if flashlight != null and flashlight.has_method("get_charge_ratio") else -1.0
	_check(backpack != null and backpack.get_item_count(POTION_ID) == 3, "transition fixture gives 3 potions")
	var stair := _room_by_key(first, "exit_stair")
	_check(stair != null, "3F exit_stair exists")
	if stair == null:
		return
	var old_id := first.get_instance_id()
	first.player.global_position = stair.global_position + Vector3(0.0, 0.25, 0.0)
	first.player.velocity = Vector3.ZERO
	first._on_room_entered(stair)
	await _settle(4)
	var second := await _wait_for_target(tree, old_id, 60000)
	_check(second != null, "3F->2F passes through production loading to ExpeditionLevel02_3D")
	if second == null:
		return
	_check(second._expedition_display_floor_number == 2 and second._rooms.size() == _floor_rows(2).size() and _furniture_total(second) == _expected_furniture(_floor_rows(2)), "2F transition restores the complete corridor plan")
	_check(second._current_room_id == "start" and not second._expedition_bootstrap_failed, "2F bootstraps at entry")
	_check(second.player.current_hp == 42, "HP carried 3F->2F")
	var bp2 := second.get_inventory_module()
	_check(bp2 != null and bp2.get_item_count(POTION_ID) == 3, "backpack carried 3F->2F")
	var fl2 := second.player.get_node_or_null("PlayerFlashlight3D")
	_check(fl2 != null and absf(float(fl2.get_charge_ratio()) - charge_before) < 0.02, "flashlight charge carried 3F->2F")
	_check(not _has_old_floor_rooms(second, "f03_") and not _has_old_floor_edges(second, "f03_"), "old 3F rooms and edges cleaned at 2F")
	_check(not tree.paused and GameDesignConfig.pending_expedition_level_id.is_empty() and GameEntryFlow.peek_pending_entry().is_empty() and not second._expedition_display_floor_transitioning, "no pause/pending/transit leak at 2F")
	var stair2 := _room_by_key(second, "exit_stair")
	_check(stair2 != null, "2F exit_stair exists")
	if stair2 == null:
		return
	second.player.current_hp = 37
	var id_2f := second.get_instance_id()
	second.player.global_position = stair2.global_position + Vector3(0.0, 0.25, 0.0)
	second.player.velocity = Vector3.ZERO
	second._on_room_entered(stair2)
	await _settle(4)
	var third := await _wait_for_target(tree, id_2f, 60000)
	_check(third != null, "2F->1F passes through production loading to ExpeditionLevel02_3D")
	if third == null:
		return
	_check(third._expedition_display_floor_number == 1 and third._rooms.size() == _floor_rows(1).size() and _furniture_total(third) == _expected_furniture(_floor_rows(1)), "1F transition restores the complete corridor plan")
	_check(third._current_room_id == "start" and not third._expedition_bootstrap_failed, "1F bootstraps at entry")
	_check(third.player.current_hp == 37, "HP carried 2F->1F")
	var bp3 := third.get_inventory_module()
	_check(bp3 != null and bp3.get_item_count(POTION_ID) == 3, "backpack carried 2F->1F")
	_check(not _has_old_floor_rooms(third, "f02_") and not _has_old_floor_edges(third, "f02_"), "old 2F rooms and edges cleaned at 1F")
	_check(third._extraction != null and not bool(third._extraction.defense_encounter_enabled), "1F extraction present with defense disabled")
	_check(not tree.paused and GameDesignConfig.pending_expedition_level_id.is_empty() and GameEntryFlow.peek_pending_entry().is_empty(), "no pause/pending leak at 1F")
	third.queue_free()
	await get_tree().process_frame


func _wait_for_target(tree: SceneTree, old_id: int, timeout_ms: int) -> TowerDescent3D:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		var current := tree.current_scene
		if current != null and current.scene_file_path == TARGET and current.get_instance_id() != old_id:
			if not IrisTransition.is_loading_active() and not IrisTransition.is_covered():
				var tower := current as TowerDescent3D
				if tower != null and tower.player != null and is_instance_valid(tower.player) and not bool(tower.get_meta("loading_bootstrap_pending", false)):
					await _settle(10)
					return tower
		await tree.process_frame
	return null


func _door_stance(scene: TowerDescent3D, door: RoomDoor3D, side: String) -> Vector3:
	var inward := {"north": Vector3(0, 0, 1), "south": Vector3(0, 0, -1), "east": Vector3(-1, 0, 0), "west": Vector3(1, 0, 0)}.get(side, Vector3.ZERO) as Vector3
	return door.global_position + inward * 1.6 + Vector3(0, 0.08, 0)


func _room_by_key(scene: TowerDescent3D, key: String) -> DungeonRoom3D:
	for room_value in scene._rooms:
		var room := room_value as DungeonRoom3D
		var record := scene._find_record(room.room_id)
		if str(record.get("floor_plan_key", record.get("key", ""))) == key:
			return room
	return null


func _furniture_bodies(room: DungeonRoom3D) -> int:
	var count := 0
	for node in room.find_children("*", "StaticBody3D", true, false):
		if bool(node.get_meta("whitebox_furnishing", false)):
			count += 1
	return count


func _furniture_total(scene: TowerDescent3D) -> int:
	var total := 0
	for room_value in scene._rooms:
		total += (room_value as DungeonRoom3D).whitebox_furnishings.size()
	return total


func _furniture_clear_of_forbidden_zones(room: DungeonRoom3D) -> bool:
	var dims := room.get_dimensions()
	var sx := float(dims.x)
	var sy := float(dims.y)
	var half_t := 0.15
	for item_value in room.whitebox_furnishings:
		var item := item_value as Dictionary
		var size_values := item.get("size_m", [1.0, 1.0, 1.0]) as Array
		var w := float(size_values[0])
		var d := float(size_values[1])
		var local := item.get("local_origin_m", [0.0, 0.0]) as Array
		var cx := float(local[0])
		var cy := float(local[1])
		var yaw := deg_to_rad(float(item.get("yaw_deg_plan", 0.0)))
		var ca := cos(yaw)
		var sa := sin(yaw)
		var corners: Array[Vector2] = []
		for offset: Vector2 in [Vector2(-w * 0.5, -d * 0.5), Vector2(w * 0.5, -d * 0.5), Vector2(w * 0.5, d * 0.5), Vector2(-w * 0.5, d * 0.5)]:
			corners.append(Vector2(cx + offset.x * ca - offset.y * sa, cy + offset.x * sa + offset.y * ca))
		var min_x := corners[0].x
		var max_x := corners[0].x
		var min_y := corners[0].y
		var max_y := corners[0].y
		for corner in corners:
			min_x = minf(min_x, corner.x)
			max_x = maxf(max_x, corner.x)
			min_y = minf(min_y, corner.y)
			max_y = maxf(max_y, corner.y)
		# Rotation-aware ground footprint (conservative AABB for OBB tests).
		var footprint := Rect2(min_x, min_y, max_x - min_x, max_y - min_y)
		var outer := Rect2(-sx * 0.5 + half_t + 0.001, -sy * 0.5 + half_t + 0.001, sx - 2.0 * (half_t + 0.001), sy - 2.0 * (half_t + 0.001))
		if min_x < outer.position.x or max_x > outer.end.x or min_y < outer.position.y or max_y > outer.end.y:
			print("  ZONE_FAIL outer ", room.room_id, " ", item.get("instance_id", ""), " ", footprint, " vs ", outer)
			return false
		# Corner keep-out 1.8x1.8m.
		var corner_rects: Array[Rect2] = [
			Rect2(-sx * 0.5 + half_t, -sy * 0.5 + half_t, 1.8, 1.8),
			Rect2(sx * 0.5 - half_t - 1.8, -sy * 0.5 + half_t, 1.8, 1.8),
			Rect2(-sx * 0.5 + half_t, sy * 0.5 - half_t - 1.8, 1.8, 1.8),
			Rect2(sx * 0.5 - half_t - 1.8, sy * 0.5 - half_t - 1.8, 1.8, 1.8),
		]
		for rect in corner_rects:
			if footprint.intersects(rect, false):
				print("  ZONE_FAIL corner ", room.room_id, " ", item.get("instance_id", ""), " ", footprint, " vs ", rect)
				return false
		# Door clearance: 2.2m clear width + 1.1m buffers, 3.2m inward depth.
		for port_value in room.connection_ports:
			var port := port_value as Dictionary
			if float(port.get("door_width_m", 0.0)) <= 0.0:
				continue
			var p := port.get("position_m", [0.0, 0.0]) as Array
			var outward := port.get("outward", [0.0, 0.0]) as Array
			var door_x := float(p[0])
			var door_y := float(p[1])
			var door_rect := Rect2()
			if absf(float(outward[0])) > 0.5:
				var inward_x := 1.0 if float(outward[0]) < 0.0 else -1.0
				door_rect = Rect2(minf(door_x, door_x + inward_x * 3.2), door_y - (2.2 * 0.5 + 1.1), 3.2, 2.2 + 2.2)
			else:
				var inward_y := 1.0 if float(outward[1]) < 0.0 else -1.0
				door_rect = Rect2(door_x - (2.2 * 0.5 + 1.1), minf(door_y, door_y + inward_y * 3.2), 2.2 + 2.2, 3.2)
			if footprint.intersects(door_rect, false):
				print("  ZONE_FAIL door ", room.room_id, " ", item.get("instance_id", ""), " ", footprint, " vs ", door_rect, " port=", port)
				return false
	return true


func _has_old_floor_rooms(scene: TowerDescent3D, floor_prefix: String) -> bool:
	for room_value in scene._rooms:
		if str((room_value as DungeonRoom3D).room_id).begins_with(floor_prefix):
			return true
	return false


func _has_old_floor_edges(scene: TowerDescent3D, floor_prefix: String) -> bool:
	for edge_key in scene._open_edges.keys():
		if str(edge_key).contains(floor_prefix):
			return true
	return false
