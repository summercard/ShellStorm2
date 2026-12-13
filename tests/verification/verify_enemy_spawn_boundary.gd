extends Node3D
## 真实分裂/召唤旁路、读取旧越界位置、旋转与凹口；进程启动前须隔离用户目录。
const LEVEL := preload("res://scenes/ExpeditionLevel03_3D.tscn")
var failures: Array[String] = []
var checks := 0

class CollisionProbeRoom extends DungeonRoom3D:
	var scans := 0

	func _collect_spawn_blockers() -> void:
		scans += 1
		super()


class BoxCompilerProbe extends Dungeon3D:
	var enable_on_elite: CollisionShape3D
	var elite_calls := 0

	func _make_box_enemy(kind: String, _floor: int, _level: int, _room: DungeonRoom3D, _encounter: String = "") -> Dictionary:
		if kind == "elite" and is_instance_valid(enable_on_elite):
			elite_calls += 1
			enable_on_elite.disabled = false
		return {"enemy_type": kind}


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--authored-box-direct-only" in args:
		await _verify_authored_box_direct()
	elif "--preplaced-budget-only" in args:
		await _verify_preplaced_budget()
	else:
		_verify_index_changes()
		_verify_same_call_geometry_batch()
		if "--batch-only" not in args:
			await _geometry()
			await _runtime()
	for failure in failures:
		push_error(failure)
	print("ENEMY_SPAWN_BOUNDARY_%s checks=%d failures=%d" % ["OK" if failures.is_empty() else "FAILED", checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)

func _make_batch_room(angle: float) -> CollisionProbeRoom:
	var room := CollisionProbeRoom.new()
	room.configure({"room_id": "box_batch", "room_type": "COMBAT", "seed": 701,
		"custom_dimensions": Vector2(24, 24)})
	room.rotation_degrees.y = angle
	room.position = Vector3(36, 8, -21)
	var scope := Node3D.new()
	add_child(scope)
	scope.add_child(room)
	# Lightweight fixture: only directly attached collision members, no content spawners.
	room._detail_built = true
	room._spawn_reach_probe_frame = -1
	return room


func _add_batch_blocker(room: DungeonRoom3D, center: Vector3, size: Vector3) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.position = center
	var collision := CollisionShape3D.new()
	var geometry := BoxShape3D.new()
	geometry.size = size
	collision.shape = geometry
	body.add_child(collision)
	room.add_child(body)
	return collision


func _verify_grid_navigation_mesh() -> void:
	for dimensions: Vector2 in [Vector2(2, 3), Vector2(21, 18), Vector2(18.5, 19)]:
		var blockers := [AABB(Vector3(-4, 0, -1), Vector3(3, 2, 2))]
		var polygons := preload("res://src/world3d/RoomFurnishingNavigation.gd").rebuild(dimensions, blockers, [])
		var reference := DungeonRoom3D.new()
		var actual := DungeonRoom3D.new()
		reference.set_meta("furnishing_navigation_polygons", polygons)
		actual.set_meta("furnishing_navigation_polygons", polygons)
		var expected := reference.prepare_authored_navigation_mesh()
		actual._prepare_rebuilt_grid_mesh(dimensions, polygons)
		check((actual._prepared_navigation_mesh != null) == (dimensions == dimensions.floor()), "grid eligibility %s" % dimensions)
		var mesh := actual.prepare_authored_navigation_mesh()
		check(mesh.get_vertices() == expected.get_vertices(), "grid vertex order %s" % dimensions)
		check(mesh.get_polygon_count() == expected.get_polygon_count(), "grid polygon count %s" % dimensions)
		for index in mini(mesh.get_polygon_count(), expected.get_polygon_count()):
			if mesh.get_polygon(index) != expected.get_polygon(index):
				check(false, "grid face order %s at %d" % [dimensions, index])
				break
		var copy := polygons.duplicate(true)
		actual.set_meta("furnishing_navigation_polygons", copy)
		actual._prepare_rebuilt_grid_mesh(dimensions, copy)
		check(actual.prepare_authored_navigation_mesh() == mesh, "grid regenerated resource reuse")
		reference.free()
		actual.free()


func _verify_live_blocker_bounds() -> void:
	var room := _make_batch_room(0.0)
	room.position = Vector3.ZERO
	var half := room.get_dimensions() * 0.5
	var footprint := Rect2(-half, half * 2.0).grow(room._spawn_clearance())
	var pivot := Node3D.new()
	room.get_parent().add_child(pivot)
	var box := _add_batch_blocker(room, Vector3.ZERO, Vector3.ONE)
	var body := box.get_parent() as StaticBody3D
	body.reparent(pivot, false)
	for angle in [0.0, 35.0]:
		body.rotation_degrees.y = angle
		for edge in [footprint.position.x - 0.5, footprint.end.x + 0.5, 0.0]:
			for offset in [-0.001, 0.0, 0.001]:
				pivot.position.x = edge + offset
				var bounds := (room.global_transform.affine_inverse() * box.global_transform) * AABB(-Vector3.ONE * 0.5, Vector3.ONE)
				var overlap := footprint.intersects(Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z)))
				room._collect_spawn_blockers()
				check((room._spawn_blockers.size() == 1 and room._spawn_blockers[0] == bounds) if overlap else room._spawn_blockers.is_empty(), "跨边筛选必须与原相交判定一致")
	body.collision_layer = 0
	room._collect_spawn_blockers()
	check(room._spawn_blockers.is_empty(), "关闭碰撞层后应移出阻挡集")
	body.collision_layer = 1
	box.disabled = true
	room._collect_spawn_blockers()
	check(room._spawn_blockers.is_empty(), "停用形状不参与阻挡")
	body.free()
	room._collect_spawn_blockers()
	check(room._spawn_blockers.is_empty(), "销毁后不得残留阻挡")
	room.get_parent().free()


func _verify_index_changes() -> void:
	const Index := preload("res://src/world3d/RuntimeCollisionIndex.gd")
	var root := Node3D.new()
	add_child(root)
	var left := StaticBody3D.new()
	var right := StaticBody3D.new()
	root.add_child(left)
	root.add_child(right)
	var first := CollisionShape3D.new()
	var second := CollisionShape3D.new()
	left.add_child(first)
	right.add_child(second)
	check(Index.get_sources(root) == [first, second], "索引初始顺序错误")
	check(Index.get_sources(left) == [first], "子树成员错误")
	root.move_child(right, 0)
	check(Index.get_sources(root) == [second, first], "仅移动父节点也应重排")
	first.reparent(right)
	var third := CollisionShape3D.new()
	left.add_child(third)
	right.move_child(first, 0)
	check(Index.get_sources(root) == [first, second, third], "同时换父级和插入后必须与树序一致")
	check(Index.get_sources(left) == [third], "换父级后不可残留旧来源")
	right.remove_child(first)
	right.add_child(first)
	second.free()
	check(Index.get_sources(root) == [first, third], "反复进出树后不可重复或残留已释放来源")
	root.free()


func _verify_same_call_geometry_batch() -> void:
	_verify_live_blocker_bounds()
	_verify_grid_navigation_mesh()
	var compiler := BoxCompilerProbe.new()
	compiler.run_seed = 41021
	for angle in [0.0, 90.0]:
		var room := _make_batch_room(angle)
		var reference := _make_batch_room(angle)
		_add_batch_blocker(room, Vector3(0, 1, 0), Vector3(2, 2, 4))
		_add_batch_blocker(reference, Vector3(0, 1, 0), Vector3(2, 2, 4))
		room.spawn_placements = [
			{"box": "box_wall_arc", "center_m": [-6, 0]},
			{"box": "box_wall_arc", "center_m": [6, 0], "rotation_deg": 45, "delay_sec": 0.25},
			{"box": "box_room_spread", "center_m": [5, 6], "size_m": [6, 5]},
		]
		room.encounter = {"stages": [{"boxes": [0, 1]}, {"boxes": [2]}]}
		var observed := compiler._spawn_box_waves(room, 1, 0)
		var rng := RandomNumberGenerator.new()
		rng.seed = compiler.run_seed ^ reference.room_id.hash() ^ 0x424f5831
		var expected: Array = []
		for stage: Dictionary in room.encounter["stages"]:
			var entries: Array[Dictionary] = []
			for index: int in stage["boxes"]:
				# Standalone calls still read live geometry; do not pass the reuse marker.
				compiler._collect_box_stage_entries(reference, room.spawn_placements, index, 1, 0, rng, entries)
			expected.append(entries)
		check(expected.size() == 2 and not expected[0].is_empty() and not expected[1].is_empty(), "复用对照不能是空编成")
		check(observed == expected, "批内复用改变盒顺序、稳定 ID、落点或延迟（角度 %s）" % angle)
		check(room.scans == 1 and reference.scans == 3, "同批应只采集一次，独立三盒仍逐次采集：%d/%d" % [room.scans, reference.scans])
		check(room._spawn_reach_evaluated and room._spawn_reach_active and room._spawn_candidates == reference._spawn_candidates,
			"首次可达性闸门未正确生效，或重排了候选池")
		var same_tick := Engine.get_physics_frames()
		var cover := _add_batch_blocker(room, Vector3(0, 1, 0), Vector3(30, 2, 30))
		check(compiler._spawn_box_waves(room, 1, 0).is_empty() and room.scans == 2,
			"第二次编排沿用了上一批阻挡物，或重复采集")
		cover.disabled = true
		check(compiler._spawn_box_waves(room, 1, 0) == observed and room.scans == 3 and Engine.get_physics_frames() == same_tick,
			"同物理帧禁用阻挡后仍使用旧几何，或编排意外让帧")
		room.get_parent().free()
		reference.get_parent().free()

	var identity_room := _make_batch_room(0.0)
	var cover := _add_batch_blocker(identity_room, Vector3(0, 1, 0), Vector3(30, 2, 30))
	cover.disabled = true
	identity_room.spawn_placements = [
		{"box": "box_center_elite", "center_m": [-6, 0], "size_m": [6, 5]},
		{"box": "box_wall_arc", "center_m": [6, 0]},
	]
	var before := compiler._spawn_box_waves(identity_room, 1, 0)
	check(before.size() == 1 and before[0].any(func(entry: Dictionary) -> bool: return entry.persistent_id.begins_with("box_batch:box_1:")),
		"身份回调对照未覆盖第二盒")
	compiler.enable_on_elite = cover
	identity_room.scans = 0
	var after := compiler._spawn_box_waves(identity_room, 1, 0)
	check(compiler.elite_calls == 1 and not cover.disabled, "身份工厂的几何改变未发生")
	check(after.size() == 1 and not after[0].is_empty() and after[0].all(func(entry: Dictionary) -> bool: return entry.persistent_id.begins_with("box_batch:box_0:")),
		"身份回调之后的盒没有使用当下碰撞")
	check(identity_room.scans == 2, "身份工厂改变碰撞后，下一普通盒必须重新采集")
	identity_room.get_parent().free()
	compiler.free()


func _verify_authored_box_direct() -> void:
	const VALIDATOR := preload("res://src/map/LevelPlanValidator.gd")
	var policy := {"spawn_mode": "preplaced", "authored_box_direct": true}
	check(VALIDATOR._validate_encounter({"encounter": policy}, "direct", 1).is_empty(), "valid untimed direct capability")
	for patch: Dictionary in [{"trigger": {"shape": "circle"}}, {"duration_sec": 20.0}, {"hud_countdown": true}, {"min_player_distance_m": 6.0}, {"spawn_mode": ""}, {"authored_box_direct": "true"}, {"staged_ambush": true}]:
		var invalid := policy.duplicate()
		invalid.merge(patch, true)
		check(not VALIDATOR._validate_encounter({"encounter": invalid}, "invalid", 1).is_empty(), "incompatible direct policy must reject: %s" % str(patch))
	var host := preload("res://scenes/Dungeon3D.tscn").instantiate() as Dungeon3D
	host.test_mode = true
	host.run_seed_override = 701
	add_child(host)
	host.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	var room := _make_batch_room(90.0)
	var id := room.room_id
	host._room_by_id[id] = room
	host._current_room_id = id
	room._stream_state = DungeonRoom3D.STREAM_ACTIVE
	room.encounter = policy
	_add_batch_blocker(room, Vector3(0, 1, 0), Vector3(20, 2, 20))
	room.spawn_placements = [{"box": "box_corner_ambush", "center_m": [2.5, -2.5], "rotation_deg": 90, "size_m": [4.0, 3.0],
		"spawn_overrides": [{"type": "melee_chaser", "count": 13, "delay_sec": 0.0}]}]
	host.player.global_position = room.to_global(Vector3(2.5, 0, -2.5))
	var waves := host._spawn_box_waves(room, 1, 0)
	check(waves.size() == 1 and waves[0].size() == 13 and room.scans == 0, "direct box declaration compiles without scanning even inside a blocked fixture")
	if waves.size() == 1 and waves[0].size() == 13:
		var original: Array[Dictionary] = []
		original.assign(waves[0])
		check(waves == host._spawn_box_waves(room, 1, 0), "direct box positions and identities are deterministic")
		for i in original.size():
			var config := original[i]
			var p := room.to_local(config["spawn_position"] as Vector3)
			check(absf(p.x - 2.5) < 1.5 and absf(p.z + 2.5) < 2.0 and is_zero_approx(p.y) and config["persistent_id"] == "%s:box_0:unit_%d" % [id, i], "rotated direct position stays inside its own box")
		var short_wave := original.slice(0, 2)
		check(host._spawn_enemy_batch(room, short_wave, false) == 2 and room.scans == 0, "small direct wave commits synchronously without checking blocking geometry")
		host._hibernate_room_entities(id)
		host._segment_runtime_state.erase(id)
		host._alive_by_room.erase(id)
		await get_tree().process_frame
		var scan_baseline := room.scans
		var reserved := host._reserve_preplaced_wave(room, original, false)
		check(reserved, "direct wave reserves whole roster without geometry")
		if reserved:
			await get_tree().process_frame
			host._tick_preplaced_spawn_budget()
			check(host.get_room_encounter_enemies(id).size() == 3 and host._reserved_spawn_count(id) == 10, "direct wave honors the per-frame budget")
			host._hibernate_room_entities(id)
			await get_tree().process_frame
			host._segment_runtime_state = JSON.parse_string(JSON.stringify(host._segment_runtime_state)) as Dictionary
			host._restore_room_runtime_state(id)
			var requests: Array = host._reserved_room_spawns.get(id, [])
			check(requests.size() == 1 and requests[0].get("authored_box_direct", false), "JSON round trip preserves direct reservation policy")
			for _i in range(5):
				await get_tree().process_frame
				host._tick_preplaced_spawn_budget()
			var live := host.get_room_encounter_enemies(id)
			var ids := {}
			for enemy in live:
				ids[enemy.get_persistent_id()] = enemy.global_position
			check(live.size() == 13 and ids.size() == 13 and host._reserved_spawn_count(id) == 0 and host._alive_by_room.get(id, 0) == 13 and not room.cleared, "direct save finishes without duplicating IDs or unlocking early")
			check(scan_baseline == room.scans, "direct batches never scan the artificial blocker")
			for config in original:
				check((ids.get(config["persistent_id"], Vector3.INF) as Vector3).is_equal_approx(config["spawn_position"]), "resume delivers the original frozen position exactly")
	host.queue_free()
	room.get_parent().queue_free()
	await get_tree().process_frame


func _verify_preplaced_budget() -> void:
	const TOTAL := 13
	var host := preload("res://scenes/Dungeon3D.tscn").instantiate() as Dungeon3D
	host.test_mode = true
	host.run_seed_override = 701
	add_child(host)
	host.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	var room := _make_batch_room(90.0)
	var id := room.room_id
	host._room_by_id[id] = room
	host._current_room_id = id
	room._stream_state = DungeonRoom3D.STREAM_ACTIVE
	room.encounter = {"spawn_mode": "preplaced", "exact_roster": true}
	host.player.global_position = room.to_global(Vector3(10, 0, 10))
	var configs: Array[Dictionary] = []
	for index in TOTAL:
		var point := room.to_global(Vector3(-8.0 + float(index % 4) * 4.0, 0, -8.0 + float(index / 4) * 4.0))
		configs.append({"enemy_type": "melee_chaser", "floor": 1, "hp": 30, "damage": 1,
			"spawn_position": point, "spawn_preplaced_box": index, "spawn_safe_candidates": [point],
			"spawn_min_player_distance_m": 2.0, "spawn_box_min_spacing_m": 2.0, "spawn_delay_sec": 0.0})
	check(host._can_budget_preplaced_wave(room, configs), "Large ordinary roster did not qualify")
	check(not host._can_budget_preplaced_wave(room, configs.slice(1)), "Small roster should stay synchronous")
	room.encounter["activate_on_entry"] = true
	check(not host._can_budget_preplaced_wave(room, configs), "Authored activation must stay synchronous")
	room.encounter.erase("activate_on_entry")
	if not host._commit_room_waves(room, [configs]):
		check(false, "Could not reserve the full roster")
	else:
		check(host._reserved_spawn_count(id) == TOTAL and host.get_room_encounter_enemies(id).is_empty(), "The full wave must be reserved before any spawn")
		host._flush_reserved_room_spawns(id)
		host._mark_room_cleared(room, false)
		check(not room.cleared and host.get_room_encounter_enemies(id).is_empty(), "Deferred flush or clear bypassed the budget")
		await get_tree().process_frame
		host._tick_preplaced_spawn_budget()
		host._tick_preplaced_spawn_budget()
		check(host.get_room_encounter_enemies(id).size() == 3 and host._reserved_spawn_count(id) == 10 and host._alive_by_room[id] == TOTAL, "One frame must commit exactly three and preserve the ledger")
		var before_restore: Array[int] = []
		for enemy in host.get_room_encounter_enemies(id):
			before_restore.append(enemy.get_instance_id())
		host._hibernate_room_entities(id)
		room._stream_state = DungeonRoom3D.STREAM_DATA_ONLY
		await get_tree().process_frame
		host._tick_preplaced_spawn_budget()
		check(not host._preplaced_staged_actors.has(id) and host.get_room_encounter_enemies(id).is_empty() and host._reserved_spawn_count(id) == 10, "Unloading must release staged nodes and keep only the reservation")
		host._segment_runtime_state = JSON.parse_string(JSON.stringify(host._segment_runtime_state)) as Dictionary
		room._stream_state = DungeonRoom3D.STREAM_ACTIVE
		host._restore_room_runtime_state(id)
		var live := host.get_room_encounter_enemies(id)
		check(live.size() == 3 and live.all(func(actor: Enemy3D) -> bool: return actor.get_instance_id() not in before_restore), "Restore must reconstruct the three live actors")
		check(host._reserved_spawn_count(id) == 10 and host._alive_by_room[id] == TOTAL, "JSON round trip lost the rest of the wave")
		for _frame in 5:
			await get_tree().process_frame
			var prev := host.get_room_encounter_enemies(id).size()
			host._tick_preplaced_spawn_budget()
			var count := host.get_room_encounter_enemies(id).size()
			check(count - prev <= 3 and count + host._reserved_spawn_count(id) == TOTAL and not room.cleared, "Post-load budget or room ledger drifted")
		var ids := {}
		for enemy in host.get_room_encounter_enemies(id):
			ids[enemy.get_persistent_id()] = enemy.global_position
		check(ids.size() == TOTAL and host._reserved_spawn_count(id) == 0, "Restored roster must finish without duplicate IDs")
		for index in TOTAL:
			var key := "%s:wave_1:%d" % [id, index]
			check(ids.has(key) and (ids.get(key, Vector3.INF) as Vector3).is_equal_approx(configs[index]["spawn_position"]), "Stable spawn ID/position changed for %s" % key)
	host.queue_free()
	room.get_parent().queue_free()
	await get_tree().process_frame


func _geometry() -> void:
	for degrees in [0, 90, 180, 270]:
		var room := DungeonRoom3D.new()
		var tiles: Array = []
		for x in [-5, 0, 5]:
			for z in [-5, 0, 5]:
				if x >= 0 and z >= 0:
					continue
				tiles.append({"slot_role":"floor_tile", "position":Vector3(x,0,z)})
		room.configure({"room_id":"boundary_l", "custom_dimensions":Vector2(15,15), "authored_layout_shell":true, "authored_layout_instances":tiles})
		room.position = Vector3(37, 8, -29)
		room.rotation_degrees.y = degrees
		add_child(room)
		room.process_mode = Node.PROCESS_MODE_DISABLED
		var valid := room.to_global(Vector3(-5, -3, -5))
		check(room.resolve_enemy_spawn_position(valid) == valid, "合法多标高原位被改动 rotation=%d" % degrees)
		for local in [Vector3(9,0.05,0),Vector3(-9,0.05,0),Vector3(0,0.05,9),Vector3(0,0.05,-9),Vector3(4,0.05,4)]:
			var point := room.resolve_enemy_spawn_position(room.to_global(local))
			check(point.is_finite(), "边界/凹口未找到合法替代点 rotation=%d" % degrees)
			if point.is_finite():
				var result := room.to_local(point)
				check(room.call("_spawn_floor_contains", result, 1.15), "替代点仍在房外/凹口 rotation=%d" % degrees)
				check(is_equal_approx(result.y, local.y), "边界修复改变原有高度")
		check(not room.resolve_enemy_spawn_position(Vector3.INF).is_finite(), "非有限点被伪造成合法点")
		room.queue_free()
		await get_tree().process_frame
	var tiny := DungeonRoom3D.new()
	tiny.configure({"room_id":"no_capacity", "custom_dimensions":Vector2(1,1)})
	add_child(tiny)
	check(not tiny.resolve_enemy_spawn_position(Vector3(5,0,5)).is_finite(), "没有合法空间时错误回退房外/房心")
	tiny.queue_free()
	await get_tree().process_frame

func _runtime() -> void:
	var tower := LEVEL.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = 42
	add_child(tower)
	for frame in 15:
		await get_tree().process_frame
	var room: DungeonRoom3D
	for value in tower._rooms:
		if value is DungeonRoom3D and not value.spawn_placements.is_empty():
			room = value
			break
	check(room != null, "真实关卡无敌对房，禁止空覆盖")
	if room == null:
		return
	room.ensure_shell_built()
	room.ensure_detail_built()
	room.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
	for frame in 3:
		await get_tree().physics_frame
	var config: Dictionary = tower._monster_injector.generate_split_child("egt_blobulon",1,1)
	var configs: Array[Dictionary] = [config]
	var safe := room.spawn_point_for_index(0)
	check(safe.is_finite(), "真实房无合法初始落点")
	if not safe.is_finite():
		return
	tower.call("_spawn_enemy_batch",room,configs,true,false,[safe])
	var source: Enemy3D = tower._enemy_nodes_by_room[room.room_id].back()
	source.set_physics_process(false)
	var half := room.get_dimensions()*0.5
	var anchor := room.to_global(Vector3(half.x+5,-3,0))
	var anchor_config := {"narrative_spawned":true,"narrative_placement":"world_anchor"}
	check(tower.call("_resolve_spawn_position",room,anchor_config,0,[anchor]) == anchor, "世界锚点剧情被压回房间平面")
	# 先放合法实例，再模拟走到墙边；修复不能靠挪动初始母体蒙绿。
	source.global_position = room.to_global(Vector3(0,0.05,half.y-1))
	check(room.contains_world_position(source.global_position), "反向对照母体必须在房内")
	var count_before: int = tower._enemy_nodes_by_room[room.room_id].size()
	tower.call("_on_split_requested",source,"egt_blobuloid",2)
	tower.call("_flush_reserved_room_spawns",room.room_id)
	check(tower._enemy_nodes_by_room[room.room_id].size() == count_before+2, "边界修复丢了分裂子怪")
	_verify_children(tower, room, source, "split")
	# 召唤走另一条预约入口，仍必须被唯一实例化出口拦下越界偏移。
	source.global_position = room.to_global(Vector3(half.x-1,0.05,0))
	count_before = tower._enemy_nodes_by_room[room.room_id].size()
	tower.call("_on_summon_requested",source,1)
	tower.call("_flush_reserved_room_spawns",room.room_id)
	check(tower._enemy_nodes_by_room[room.room_id].size() == count_before+1, "边界修复丢了召唤怪")
	_verify_children(tower,room,source,"summon")
	check(tower._reserved_spawn_count(room.room_id) == 0, "预约实到后存活账未清")
	# 旧快照越界：只修位置，持久ID、血量、攻击冷却不能被重置。
	var hp := source.current_hp
	var persistent := source.get_persistent_id()
	source.set("_attack_timer",0.73)
	source.global_position = room.to_global(Vector3(half.x+2,0.05,0))
	check(tower.call("_repair_restored_enemy_room_position",source,room), "旧越界位置没有修复")
	check(room.contains_world_position(source.global_position), "旧快照修后仍越界")
	check(source.current_hp == hp and source.get_persistent_id() == persistent and is_equal_approx(float(source.get("_attack_timer")),0.73), "位置修复重置了战斗状态")
	tower.queue_free()
	await get_tree().process_frame

func _verify_children(tower: TowerDescent3D, room: DungeonRoom3D, source: Enemy3D, label: String) -> void:
	for value in tower._enemy_nodes_by_room[room.room_id]:
		var enemy := value as Enemy3D
		enemy.set_physics_process(false)
		if enemy == source:
			continue
		check(room.contains_world_position(enemy.global_position), "%s子怪出生在房外：%s" % [label,room.to_local(enemy.global_position)])
