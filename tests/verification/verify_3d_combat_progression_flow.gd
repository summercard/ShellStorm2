extends Node

const DUNGEON_SCENE: PackedScene = preload("res://scenes/Dungeon3D.tscn")


func _ready() -> void:
	var failures: Array[String] = []
	var dungeon := DUNGEON_SCENE.instantiate() as Dungeon3D
	dungeon.test_mode = true
	dungeon.run_seed_override = 280731
	add_child(dungeon)
	await get_tree().process_frame
	await get_tree().physics_frame
	await _verify_room_light_and_keyless_progression(dungeon, failures)
	await _verify_ground_loot_scatter(dungeon, failures)
	await _verify_chest_loot_arc(dungeon, failures)
	dungeon.queue_free()
	await get_tree().process_frame
	if failures.is_empty():
		print("3D_COMBAT_PROGRESSION_FLOW_OK: balanced central light, no room key on clear/re-entry, and legal ground/chest loot scatter and pickup feedback pass")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


func _verify_room_light_and_keyless_progression(dungeon: Dungeon3D, failures: Array[String]) -> void:
	var rooms_by_id := dungeon.get("_room_by_id") as Dictionary
	var target := _find_eligible_room(dungeon, rooms_by_id, true)
	if target == null:
		failures.append("Generated dungeon has no room for keyless progression acceptance")
		return
	target.ensure_detail_built()
	await get_tree().process_frame
	var central_light := target.get("_central_light") as WastelandLight3D
	var expected_multiplier := 2.20 if target.size_class in ["large", "arena", "floor"] else 1.85
	if central_light == null or not is_equal_approx(central_light.energy, target.theme.fixture_energy * expected_multiplier):
		failures.append("Room central light does not use the reduced non-overexposed energy")

	dungeon.set("_current_room_id", target.room_id)
	dungeon.call("_update_room_streaming", target.room_id)
	var dimensions := target.get_dimensions()
	dungeon.player.global_position = target.to_global(Vector3(dimensions.x * 0.5 - 2.6, 0, dimensions.y * 0.22))
	var old_key := {"id": "item_room_key", "type": "key"}
	if dungeon._create_ground_pickup(old_key) != null:
		failures.append("A retired room key could still instantiate a ground pickup")
	dungeon._mark_room_cleared(target, true)
	await get_tree().process_frame
	if not _keys_in_room(target).is_empty() or dungeon._get_total_room_keys() != 0:
		failures.append("Clearing a room still produced a key")

	var recovery_room := _find_other_eligible_room(dungeon, rooms_by_id, target.room_id)
	if recovery_room == null:
		failures.append("Generated dungeon has no second room for cleared-room re-entry")
	else:
		recovery_room.cleared = true
		var spawned_rooms := dungeon.get("_spawned_rooms") as Dictionary
		spawned_rooms[recovery_room.room_id] = true
		dungeon.set("_current_room_id", recovery_room.room_id)
		dungeon.call("_on_room_entered", recovery_room)
		await get_tree().process_frame
		if not _keys_in_room(recovery_room).is_empty() or dungeon._get_total_room_keys() != 0:
			failures.append("Re-entering a cleared room spawned a retired key")

	var loot := GroundLootPickup3D.new()
	loot.configure(ItemRegistry.get_instance().get_item("item_health_potion"), Color(0.38, 0.88, 0.72))
	dungeon.add_child(loot)
	await get_tree().process_frame
	var loot_size_snapshot := loot.get_model_snapshot()
	if not is_equal_approx(float(loot_size_snapshot.get("pickup_distance_m", 0.0)), 2.0):
		failures.append("Ground loot pickup distance did not use the new 2.0m default")
	if not bool(loot_size_snapshot.get("pickup_distance_dynamic", false)):
		failures.append("Ground loot pickup distance is not marked as dynamically adjustable")
	loot.set_pickup_distance_m(2.25)
	if not is_equal_approx(loot.get_pickup_distance_m(), 2.25):
		failures.append("Ground loot pickup distance runtime adjustment did not take effect")
	loot.set_pickup_distance_m(2.0)
	# 2026-12-02 业主口径：「玩家拾取金币的距离是 15 米半径」。
	# 期望值硬编码：引用 CURRENCY_PICKUP_DISTANCE_M 会让「常量被改成 2」时断言跟着变绿。
	var coin := GroundLootPickup3D.new()
	coin.configure({"id": "__currency__", "is_currency": true, "count": 12}, Color(1.0, 0.82, 0.24))
	dungeon.add_child(coin)
	await get_tree().process_frame
	if not is_equal_approx(coin.get_pickup_distance_m(), 15.0):
		failures.append("金币拾取半径不是 15 米：%.2f" % coin.get_pickup_distance_m())
	var coin_shape := coin.get("_pickup_collision_shape") as CollisionShape3D
	var coin_sphere := coin_shape.shape as SphereShape3D if coin_shape != null else null
	if coin_sphere == null or not is_equal_approx(coin_sphere.radius, 15.0):
		failures.append("金币拾取球的物理半径没跟着改成 15 米")
	# 反向对照：非货币必须仍是 2 米，否则「整层物资自己飞过来」会被当成本次改动通过。
	if not is_equal_approx(loot.get_pickup_distance_m(), 2.0):
		failures.append("非货币地面物被顺带改成了 %.2f 米" % loot.get_pickup_distance_m())
	coin.queue_free()
	var expected_item_scale := (
		GroundLootPickup3D.LEGACY_ITEM_VISUAL_SCALE
		* GroundLootPickup3D.CURRENT_BASE_SIZE_MULTIPLIER
	)
	if not (loot_size_snapshot.get("visual_scale", Vector3.ZERO) as Vector3).is_equal_approx(Vector3.ONE * expected_item_scale):
		failures.append("Ground item did not migrate from the legacy visual scale to the current 70% baseline")
	# 名牌契约：是否挂名牌由 GroundLootPickup3D.should_show_name_label_for() 现算
	# （业主 2026-10-10「不要显示字」⇒ 当前所有掉落都不挂）。
	# 挂上时须正对镜头 + 不吃深度遮挡 + 有文本；不挂时须确实没有 Label3D 节点。
	if GroundLootPickup3D.should_show_name_label_for(loot.item_data):
		if not bool(loot_size_snapshot.get("label_camera_billboard", false)):
			failures.append("Ground loot label is not billboarded toward the camera")
		if not bool(loot_size_snapshot.get("label_no_depth_test", false)):
			failures.append("Ground loot label still takes depth occlusion from furniture and walls")
		if (loot_size_snapshot.get("label_text", "") as String).is_empty():
			failures.append("Ground loot label lost its item name text")
	elif bool(loot_size_snapshot.get("label_shown", false)):
		failures.append("Ground loot name label should be hidden by policy but is still attached")
	var weapon_loot := GroundLootPickup3D.new()
	weapon_loot.configure({
		"id": "weapon_pistol",
		"name": "Test Pistol",
		"type": "weapon",
		"assembly_id": "bp_pistol",
	})
	dungeon.add_child(weapon_loot)
	await get_tree().process_frame
	var weapon_loot_snapshot := weapon_loot.get_model_snapshot()
	var expected_weapon_scale := (
		GroundLootPickup3D.LEGACY_WEAPON_VISUAL_SCALE
		* GroundLootPickup3D.CURRENT_BASE_SIZE_MULTIPLIER
	)
	if not (weapon_loot_snapshot.get("visual_scale", Vector3.ZERO) as Vector3).is_equal_approx(Vector3.ONE * expected_weapon_scale):
		failures.append("Dropped weapon did not migrate from the legacy visual scale to the current 70% baseline")
	weapon_loot.queue_free()
	# 新掉落必须在二次落地前锁住拾取；落完两次后才开放。
	var animated_loot := GroundLootPickup3D.new()
	animated_loot.configure(ItemRegistry.get_instance().get_item("item_health_potion"), Color(0.38, 0.88, 0.72))
	dungeon.add_child(animated_loot)
	await get_tree().process_frame
	animated_loot.begin_spawn_animation()
	await get_tree().create_timer(0.12).timeout
	var airborne_snapshot := animated_loot.get_model_snapshot()
	if not bool(airborne_snapshot.get("spawn_animating", false)) or bool(airborne_snapshot.get("pickup_unlocked", true)):
		failures.append("Ground loot becomes pickable before the two-bounce landing animation finishes")
	if animated_loot.is_pickup_available():
		failures.append("Ground loot reports pickup availability while the launch animation is still running")
	var airborne_y := float((airborne_snapshot.get("visual_world_position", Vector3.ZERO) as Vector3).y)
	if airborne_y <= animated_loot.global_position.y + 0.46:
		failures.append("Ground loot launch animation does not visibly rise above the landing height")
	await get_tree().create_timer(0.92).timeout
	await get_tree().process_frame
	var settled_snapshot := animated_loot.get_model_snapshot()
	if bool(settled_snapshot.get("spawn_animating", true)) or not bool(settled_snapshot.get("pickup_unlocked", false)):
		failures.append("Ground loot does not unlock pickup after the second bounce")
	animated_loot.queue_free()
	loot.accept_pickup(dungeon.player)
	var loot_after_accept := loot.get_model_snapshot()
	if not bool(loot_after_accept.get("collecting", false)):
		failures.append("Ground loot pickup did not enter the player-collection animation")
	var loot_snapshot := loot.get_model_snapshot()
	if not bool(loot_snapshot.get("accepted", false)) or loot.is_queued_for_deletion():
		failures.append("Ground loot disappears immediately instead of playing pickup feedback")
	await get_tree().create_timer(0.42).timeout
	await get_tree().process_frame
	if is_instance_valid(loot):
		failures.append("Ground-loot pickup feedback does not recycle after its declared duration")

	var runtime := dungeon.get_runtime_snapshot()
	if int(runtime.get("spawned_key_room_count", -1)) != 0 or int(runtime.get("unclaimed_key_count", -1)) != 0:
		failures.append("Legacy runtime counters must report zero spawned and unclaimed room keys")


## —— 地面掉落的散布与名牌朝向（业主 2026-09-29）——
## 两条诉求各自对应一组判据：
## ① 「太集中」：6 件应覆盖接近 2m × 2m 的方形范围，且点之间不能重叠；
## ② 「别掉进阻挡里」：真实生成的 6 件必须全部落在房间足迹内、且落点净空为真。
## 反向对照：把 `_loot_scatter_offset` 的方形映射换回旧圆形螺旋 ⇒ ① 的方形边界/覆盖判据应红；
## 把 `_resolve_loot_spawn_position` 换回直接 `_find_supported_spawn_position` ⇒ ② 仍有概率绿，
## 所以 ② 只作为「不回归」的护栏，不是本次改动的独立证据。
func _verify_ground_loot_scatter(dungeon: Dungeon3D, failures: Array[String]) -> void:
	var rooms_by_id := dungeon.get("_room_by_id") as Dictionary
	var room := _find_eligible_room(dungeon, rooms_by_id, true)
	if room == null:
		failures.append("Generated dungeon has no eligible room for ground-loot scatter acceptance")
		return
	var item_count := 6
	var scatter_radius := float(dungeon.call("_loot_scatter_max_radius", room, item_count))
	if scatter_radius < Dungeon3D.LOOT_SCATTER_MIN_RADIUS_M:
		failures.append("Loot scatter outer radius collapsed below the single-item floor (%.3f)" % scatter_radius)

	var min_pair_distance := INF
	var max_abs_x := 0.0
	var max_abs_z := 0.0
	for index in range(item_count):
		var offset := dungeon.call("_loot_scatter_offset", index, item_count, scatter_radius) as Vector3
		max_abs_x = maxf(max_abs_x, absf(offset.x))
		max_abs_z = maxf(max_abs_z, absf(offset.z))
		if absf(offset.x) > scatter_radius + 0.001 or absf(offset.z) > scatter_radius + 0.001:
			failures.append("Loot scatter entry %d exceeds the %.2fm x %.2fm square boundary at (%.3f, %.3f)" % [index, scatter_radius * 2.0, scatter_radius * 2.0, offset.x, offset.z])
		for other_index in range(index):
			var other := dungeon.call("_loot_scatter_offset", other_index, item_count, scatter_radius) as Vector3
			min_pair_distance = minf(min_pair_distance, (offset - other).length())
	if scatter_radius < 0.95 or max_abs_x < 0.85 or max_abs_z < 0.65:
		failures.append("Loot scatter does not use the expanded 2m x 2m area (half_extent=%.3f, max_abs=(%.3f, %.3f))" % [scatter_radius, max_abs_x, max_abs_z])
	if min_pair_distance < 0.5:
		failures.append("Loot scatter entries stack on each other (closest pair=%.3f m)" % min_pair_distance)

	# 真实落地：房间中心放 6 件，要求散开、不出房间足迹、且每件落点净空。
	room.cleared = true
	var dimensions := room.get_dimensions()
	var origin := room.to_global(Vector3(0.0, 0.08, 0.0))
	var batch: Array[Dictionary] = []
	for index in range(item_count):
		var item := (ItemRegistry.get_instance().get_item("item_health_potion") as Dictionary).duplicate(true)
		item["count"] = 1
		batch.append(item)
	var spawned := int(dungeon.call("_spawn_loot_items", room, batch, origin))
	await get_tree().process_frame
	if spawned != item_count:
		failures.append("Ground loot batch spawn returned %d/%d" % [spawned, item_count])
	var landings: Array[Vector3] = []
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if (
			value is GroundLootPickup3D
			and room.is_ancestor_of(value)
			and not (value as GroundLootPickup3D).is_queued_for_deletion()
		):
			landings.append((value as GroundLootPickup3D).global_position)
	if landings.size() != item_count:
		failures.append("Ground loot batch did not leave %d world pickups (got %d)" % [item_count, landings.size()])
	var landing_max_abs_x := 0.0
	var landing_max_abs_z := 0.0
	for landing in landings:
		var local := room.to_local(landing)
		if absf(local.x) > dimensions.x * 0.5 - 0.5 or absf(local.z) > dimensions.y * 0.5 - 0.5:
			failures.append("Ground loot landed outside the room footprint at (%.2f, %.2f)" % [local.x, local.z])
		if not bool(dungeon.call("_is_loot_landing_clear", landing)):
			failures.append("Ground loot landed inside a blocker at (%.2f, %.2f)" % [local.x, local.z])
		landing_max_abs_x = maxf(landing_max_abs_x, absf(local.x))
		landing_max_abs_z = maxf(landing_max_abs_z, absf(local.z))
	if landing_max_abs_x > 1.001 or landing_max_abs_z > 1.001:
		failures.append("Ground loot batch exceeded the 2m x 2m scatter area (max_abs=(%.3f, %.3f))" % [landing_max_abs_x, landing_max_abs_z])
	if landing_max_abs_x < 0.85 or landing_max_abs_z < 0.65:
		failures.append("Ground loot batch did not visibly use the expanded scatter area (max_abs=(%.3f, %.3f))" % [landing_max_abs_x, landing_max_abs_z])


func _verify_chest_loot_arc(dungeon: Dungeon3D, failures: Array[String]) -> void:
	var rooms_by_id := dungeon.get("_room_by_id") as Dictionary
	var room := _find_eligible_room(dungeon, rooms_by_id, true)
	if room == null:
		failures.append("Generated dungeon has no eligible room for chest arc acceptance")
		return
	dungeon.set("_current_room_id", room.room_id)
	dungeon.call("_update_room_streaming", room.room_id)
	room.ensure_detail_built()
	await get_tree().process_frame
	# 清掉前一段通用散布留下的实体，避免把普通掉落混入本专项的环带统计。
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if value is GroundLootPickup3D and room.is_ancestor_of(value):
			(value as GroundLootPickup3D).queue_free()
	await get_tree().process_frame
	room.cleared = true
	var origin := room.to_global(Vector3.ZERO)
	var burst_origin := origin + Vector3.UP * 0.4
	var item_count := 5
	var items: Array[Dictionary] = []
	for index in range(item_count):
		var item := (ItemRegistry.get_instance().get_item("item_health_potion") as Dictionary).duplicate(true)
		item["count"] = 1
		items.append(item)
	var spawned := int(dungeon.call(
		"_spawn_loot_items",
		room,
		items,
		burst_origin,
		0.0,
		true,
		0.0,
		{"mode": "chest_arc", "origin": burst_origin, "chest_id": "verify_chest_arc"}
	))
	if spawned != item_count:
		failures.append("Chest arc spawn returned %d/%d legal positions" % [spawned, item_count])
		return
	await get_tree().process_frame
	var pickups: Array[GroundLootPickup3D] = []
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if value is GroundLootPickup3D and room.is_ancestor_of(value) and not (value as GroundLootPickup3D).is_queued_for_deletion():
			pickups.append(value as GroundLootPickup3D)
	if pickups.size() < item_count:
		failures.append("Chest arc did not leave %d ground pickups (got %d)" % [item_count, pickups.size()])
		return
	var min_pair_distance := INF
	var min_origin_distance := INF
	for index in range(pickups.size()):
		var pickup := pickups[index]
		var offset := pickup.global_position - origin
		offset.y = 0.0
		min_origin_distance = minf(min_origin_distance, offset.length())
		if offset.length() < Dungeon3D.CHEST_SCATTER_INNER_RADIUS_M:
			failures.append("Chest arc landed inside chest exclusion radius (%.3f m)" % offset.length())
		if not bool(dungeon.call("_is_loot_landing_clear", pickup.global_position)):
			failures.append("Chest arc landed inside a static blocker")
		for other_index in range(index):
			var other_offset := pickup.global_position - pickups[other_index].global_position
			other_offset.y = 0.0
			min_pair_distance = minf(min_pair_distance, other_offset.length())
	if min_pair_distance < Dungeon3D.CHEST_SCATTER_MIN_PAIR_DISTANCE_M:
		failures.append("Chest arc pickups are too close (%.3f m)" % min_pair_distance)
	if min_origin_distance < Dungeon3D.CHEST_SCATTER_INNER_RADIUS_M:
		failures.append("Chest arc did not stay outside the chest center")
	var animated := pickups[0]
	var launch_snapshot := animated.get_model_snapshot()
	if launch_snapshot.get("spawn_mode", "") != "chest_arc" or not bool(launch_snapshot.get("spawn_animating", false)):
		failures.append("Chest arc pickup did not enter the dedicated spawn mode")
	var launch_position := launch_snapshot.get("visual_world_position", Vector3.ZERO) as Vector3
	if launch_position.distance_to(burst_origin) > 0.35:
		failures.append("Chest arc visual did not start from the chest burst origin (distance=%.3f)" % launch_position.distance_to(burst_origin))
	await get_tree().create_timer(GroundLootPickup3D.CHEST_SPAWN_DURATION_S * 0.48).timeout
	await get_tree().process_frame
	var apex_snapshot := animated.get_model_snapshot()
	var apex_position := apex_snapshot.get("visual_world_position", Vector3.ZERO) as Vector3
	if apex_position.y < animated.global_position.y + 1.9:
		failures.append("Chest arc apex is below the requested 2m minimum")
	if apex_position.distance_to(origin) < 0.8:
		failures.append("Chest arc has no visible horizontal travel")
	await get_tree().create_timer(GroundLootPickup3D.CHEST_SPAWN_DURATION_S * 0.60).timeout
	await get_tree().process_frame
	var settled_snapshot := animated.get_model_snapshot()
	if str(settled_snapshot.get("spawn_mode", "")) != "default" or bool(settled_snapshot.get("spawn_animating", true)) or not bool(settled_snapshot.get("pickup_unlocked", false)):
		failures.append("Chest arc did not settle and unlock after its 1-2 second flight")
	for pickup in pickups:
		if is_instance_valid(pickup):
			pickup.queue_free()
	await get_tree().process_frame


func _find_eligible_room(dungeon: Dungeon3D, rooms_by_id: Dictionary, prefer_large: bool) -> DungeonRoom3D:
	for record in dungeon.get_generation_snapshot().get("records", []):
		if str(record.get("type", "")) in ["START", "EXTRACTION"]:
			continue
		if prefer_large and str(record.get("size", "")) not in ["large", "arena"]:
			continue
		return rooms_by_id.get(str(record.get("id", ""))) as DungeonRoom3D
	if prefer_large:
		return _find_eligible_room(dungeon, rooms_by_id, false)
	return null


func _find_other_eligible_room(dungeon: Dungeon3D, rooms_by_id: Dictionary, excluded_id: String) -> DungeonRoom3D:
	for record in dungeon.get_generation_snapshot().get("records", []):
		var room_id := str(record.get("id", ""))
		if room_id == excluded_id or str(record.get("type", "")) in ["START", "EXTRACTION"]:
			continue
		return rooms_by_id.get(room_id) as DungeonRoom3D
	return null


func _keys_in_room(room: DungeonRoom3D) -> Array[Node]:
	var result: Array[Node] = []
	for child in room.get_children():
		if child is RoomKeyPickup3D:
			result.append(child)
	return result
