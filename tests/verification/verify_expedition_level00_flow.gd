extends Node

const MAP := preload("res://scenes/ExpeditionLevel00_3D.tscn")
const GENERATOR := preload("res://src/map/FloorPlanGenerator.gd")
const FATE_POLICY := preload("res://src/weapons/FateOfferPolicy.gd")
const LEVEL := "expedition_00"
const BASE := "expedition_01"
const SEED := 77001199
const FIXED_LAYOUT_SEED := 77032875
const FIXED_LAYOUT_ID := "f00_11b43cd596040012"
const CRT_BONE_COUNTS := {"crt_lasher": 32, "crt_shooter": 32, "crt_orb": 23, "interferer_a": 73, "interferer_b": 73, "interferer_c": 73}
const STATS := {
	"crt_lasher": Vector2i(129, 23), "crt_shooter": Vector2i(195, 39), "crt_orb": Vector2i(257, 46),
	"interferer_a": Vector2i(83, 10), "interferer_b": Vector2i(83, 10), "interferer_c": Vector2i(83, 10),
	"exploder": Vector2i(164, 39),
}
var failures := 0
var checks := 0

func check(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		printerr("EXPEDITION00_FAIL ", message)

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var expected_user_dir := OS.get_environment("SS_EXP00_EXPECT_USER_DIR").replace("\\", "/").simplify_path()
	if not expected_user_dir.is_empty():
		var actual_user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path()
		var actual_save := ProjectSettings.globalize_path(BaseManager.save_path).replace("\\", "/").simplify_path()
		if actual_user_dir.nocasecmp_to(expected_user_dir) != 0 or not actual_save.to_lower().begins_with(actual_user_dir.to_lower() + "/"):
			printerr("EXPEDITION00_FAIL isolation mismatch: ", actual_user_dir, " / ", actual_save)
			get_tree().quit(1)
			return
		print("EXPEDITION00_ISOLATION ", actual_user_dir, " / ", actual_save)
	if "--crt-resource-preload-only" in OS.get_cmdline_user_args():
		if expected_user_dir.is_empty():
			printerr("EXPEDITION00_FAIL resource probe requires isolated user data")
			get_tree().quit(2)
			return
		await _verify_crt_resource_preload()
		print("EXPEDITION00_CRT_PRELOAD checks=", checks, " failed=", failures)
		get_tree().quit(0 if failures == 0 else 1)
		return
	check(GameDesignConfig.default_expedition_level_id() == BASE, "01 remains default")
	check(BaseManager.is_expedition_level_unlocked(LEVEL), "00 is independently unlocked")
	check(GameDesignConfig.select_expedition_level(LEVEL) and GameDesignConfig.consume_pending_expedition_level_id() == LEVEL, "00 routes from the expedition catalog")
	check(GameDesignConfig.expedition_level_scene(LEVEL) == MAP.resource_path, "catalog points to the exact 00 scene")
	check(not FATE_POLICY.policy(BASE).is_empty() and FATE_POLICY.policy(LEVEL) == FATE_POLICY.policy(BASE), "same fate rewards policy")
	for seed_value: int in [SEED, FIXED_LAYOUT_SEED, 2026, 514, 10001, 11]:
		_verify_plan(seed_value)
	print("EXPEDITION00_PLAN seed_samples=6 checks=", checks, " failed=", failures)
	var tower := MAP.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.force_main_story_for_test = true
	check(tower.run_seed_override == FIXED_LAYOUT_SEED, "official 00 scene pins the new run seed")
	add_child(tower)
	await get_tree().physics_frame
	check(tower.get_runtime_map_id() == LEVEL and tower.get_expedition_level_id() == LEVEL, "00 uses its own checkpoint and data IDs")
	check(not tower._snapshot_matches_runtime_map({"runtime_map_id": BASE}) and tower._snapshot_matches_runtime_map({"runtime_map_id": LEVEL}), "00 rejects 01 checkpoint")
	check(tower._main_story_run_profile() == "boss_test", "00 retains both Boss encounters without formal story progression")
	check(tower._room_by_id.size() == 13, "actual scene has 13 rooms")
	check(tower.run_seed == FIXED_LAYOUT_SEED, "real fresh run uses its scene seed without a test override")
	if tower._room_by_id.size() == 13:
		_verify_fixed_layout(tower)
	var event_source := tower._room_by_id.get("room_09") as DungeonRoom3D
	if event_source != null:
		check(not tower._event_requires_resolution_for_clear(event_source), "00 event interaction is optional")
		var base_event := GENERATOR.generate_from_level_plan(BASE, 0, SEED).get("rooms", []) as Array
		for row: Dictionary in base_event:
			if row.get("id") == "room_09":
				check(not bool((row.get("encounter", {}) as Dictionary).get("requires_event_resolution", true)), "01 room_09 event resolution must be optional")
	if tower._room_by_id.size() == 13:
		var base := load("res://scenes/ExpeditionLevel01_3D.tscn").instantiate() as TowerDescent3D
		check(not base.room_ceiling_light_only and not base.require_entry_reachable_spawns and base.run_seed_override < 0, "01 keeps its original room and seed policies")
		base.free()
		var entry := tower._room_by_id["start"] as DungeonRoom3D
		entry.ensure_detail_built()
		_verify_room_lighting(entry, true)
		check(entry.set_room_light_on(false), "entry switch accepts an explicit off state")
		tower._capture_room_runtime_state(entry.room_id)
		check(tower._segment_runtime_state[entry.room_id].get("room_light_on") == false, "safety room saves player-selected off")
		entry._unload_runtime_detail()
		tower._restore_room_runtime_state(entry.room_id)
		entry.ensure_detail_built()
		check(not entry.is_room_light_on(), "saved off overrides the safety room default after rebuild")
		entry.apply_runtime_detail_state({"room_light_on": true})
		check(entry.is_room_light_on(), "explicit restore turns the safety room ceiling back on")
		await _verify_rooms(tower)
		await _verify_finale(tower)
	print("EXPEDITION00_FLOW_", "OK" if failures == 0 else "FAILED", " checks=", checks, " failed=", failures)
	get_tree().quit(0 if failures == 0 else 1)

## Only the real resource planner and thread loader run; no game world is built.
class ResourceWarmHost extends Dungeon3D:
	func _ready() -> void:
		pass

	func _exit_tree() -> void:
		pass


func _verify_crt_resource_preload() -> void:
	# Preserve the base scene's @onready paths without running the room assembler.
	var scene := MAP.instantiate()
	scene.set_script(ResourceWarmHost)
	var host := scene as ResourceWarmHost
	host.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(host)
	var plan := GENERATOR.generate_from_level_plan(LEVEL, 0, FIXED_LAYOUT_SEED, 180)
	check(bool(plan.get("valid", false)), "resource probe starts from the actual level plan")
	var rooms: Array[DungeonRoom3D] = []
	for row: Dictionary in plan.get("rooms", []):
		var room := DungeonRoom3D.new()
		room.room_type = str(row.get("type", ""))
		room.spawn_placements = row.get("spawn_placements", [])
		room.encounter = row.get("encounter", {})
		rooms.append(room)
	# Independent expected paths: six bodies and exactly two dedicated, deduplicated break Prefabs.
	const EXPECTED := {
		"enemies/normal_enemy_3d/crt_lasher/components/enm_crt_lasher_wake.glb": ["crt_lasher"],
		"enemies/normal_enemy_3d/crt_shooter/components/enm_crt_shooter_wake.glb": ["crt_shooter"],
		"vfx/combat_3d/vfx_crt_lasher_break_root_top3d.tscn": ["crt_lasher", "crt_shooter"],
		"enemies/normal_enemy_3d/crt_orb/components/enm_crt_orb_wake.glb": ["crt_orb"],
		"vfx/combat_3d/vfx_crt_orb_break_root_top3d.tscn": ["crt_orb"],
		"enemies/normal_enemy_3d/interferer/components/enm_interferer_a_wake.glb": ["interferer_a"],
		"enemies/normal_enemy_3d/interferer/components/enm_interferer_b_wake.glb": ["interferer_b"],
		"enemies/normal_enemy_3d/interferer/components/enm_interferer_c_wake.glb": ["interferer_c"],
	}
	var recruit_room := DungeonRoom3D.new()
	recruit_room.room_type = "COMBAT"
	for room in rooms:
		if not room.spawn_placements.is_empty():
			var source: Dictionary = room.spawn_placements[0]
			var only_recruiter := source.duplicate(true)
			only_recruiter["spawn_overrides"] = [{"type": "interferer_b", "count": 1}]
			recruit_room.spawn_placements = [only_recruiter]
			break
	var recruit_paths := host._box_enemy_resource_plan([recruit_room])
	var common_break := "res://assets/art/vfx/combat_3d/vfx_crt_lasher_break_root_top3d.tscn"
	check(recruit_paths.size() == 4 and recruit_paths.get(common_break, []) == ["crt_lasher", "crt_shooter"],
		"a recruiter-only box also warms both possible recruits and their shared break")
	recruit_room.authored_layout_peaceful = true
	check(host._box_enemy_resource_plan([recruit_room]).is_empty(), "a peaceful room does not warm unused CRT actors")
	recruit_room.free()
	var before_enemies := get_tree().get_node_count_in_group("enemy_3d")
	var report := await host._warm_box_enemy_resources(rooms)
	var by_path := {}
	var entries: Array = report.get("entries", [])
	for entry: Dictionary in entries:
		by_path[entry["path"]] = entry
	check(bool(report.get("completed", false)) and entries.size() == by_path.size(), "resource report completed without duplicate paths")
	check(by_path.size() == EXPECTED.size(), "eight CRT paths: six bodies, one shared break Prefab, one Orb break Prefab")
	for suffix: String in EXPECTED:
		var path := "res://assets/art/" + suffix
		var item: Dictionary = by_path.get(path, {})
		var kinds: Array = item.get("kinds", []).duplicate()
		kinds.sort()
		check(kinds == EXPECTED[suffix] and item.get("state", "") in ["loaded", "reused"], "exact route and kinds loaded: " + path)
		var held := ResourceLoader.get_cached_ref(path) as PackedScene
		check(held != null and host._loading_scene_resources.has(held), "level holds the same cached PackedScene: " + path)
	var first_draw: Dictionary = await EnemyWarmup.warm_crt_first_draw(self, Vector2i(480, 270), report, host._loading_scene_resources)
	check(bool(first_draw.get("applicable", false)), "the actual room plan has CRT visuals to pre-draw")
	if DisplayServer.get_name() == "headless":
		check(not first_draw["completed"] and first_draw["reason"] == "headless_no_render" and first_draw["rendered_frames"] == 0,
			"headless preload never claims a successful draw")
	else:
		check(first_draw["completed"] and first_draw["bodies"] == 6 and first_draw["break_variants"] == 3
			and first_draw["round_icon"] and first_draw["support_markers"] and first_draw["rendered_frames"] == 17,
			"actual renderer draws all six bodies and three break looks plus the round and support markers")
		check(first_draw["retained_materials"] > 0, "the loader keeps the warmed materials alive after freeing the viewport")
		var bad_entries: Array[Dictionary] = [{"path": "res://assets/art/" + EXPECTED.keys()[0], "kinds": ["crt_lasher"], "state": "failed"}]
		var size_before := host._loading_scene_resources.size()
		var failed := await EnemyWarmup.warm_crt_first_draw(self, Vector2i(480, 270), {"entries": bad_entries}, host._loading_scene_resources)
		check(not failed["completed"] and failed["bodies"] == 0 and failed["rendered_frames"] == 0
			and host._loading_scene_resources.size() == size_before, "a failed preload is not replaced by an unreported first draw")
	check(not has_node("CrtFirstDrawViewport"), "the private sample viewport is freed before player handoff")
	check(get_tree().get_node_count_in_group("enemy_3d") == before_enemies and host._spawned_rooms.is_empty(), "preload did not spawn any actor or update the spawn ledger")
	print("EXPEDITION00_CRT_RESOURCE_REPORT ", report)
	print("EXPEDITION00_CRT_FIRST_DRAW ", first_draw)
	for room in rooms:
		room.free()
	host.free()


func _verify_plan(seed_value: int) -> void:
	var original := GENERATOR.generate_from_level_plan(BASE, 0, seed_value, 180)
	var clone := GENERATOR.generate_from_level_plan(LEVEL, 0, seed_value, 180)
	check(bool(original.get("valid", false)) and bool(clone.get("valid", false)), "valid generated plans seed=%d: %s / %s" % [seed_value, original.get("validation_errors"), clone.get("validation_errors")])
	check(clone.get("layout_id") != original.get("layout_id") and clone.get("expedition_global_rotation_deg") == 180, "layout identity is independent and orientation is north")
	var rows := clone.get("rooms", []) as Array
	var source_rows := original.get("rooms", []) as Array
	check(rows.size() == 13 and source_rows.size() == 13 and clone.get("main_path_keys") == original.get("main_path_keys"), "13-room topology with identical main path")
	if rows.size() != source_rows.size():
		return
	for i in rows.size():
		var a := (source_rows[i] as Dictionary).duplicate(true)
		var b := (rows[i] as Dictionary).duplicate(true)
		var id := str(b.get("id", ""))
		if id.begins_with("room_"):
			check(not (b.get("spawn_placements", []) as Array).is_empty(), "00 has authored CRT groups in %s" % id)
			check(not (b.get("encounter", {}) as Dictionary).is_empty(), "00 has a direct/preplaced encounter in %s" % id)
			for key in ["spawn_placements", "encounter"]:
				a.erase(key)
				b.erase(key)
		check(a == b, "same room geometry/content (outside spawn plan): seed=%d %s" % [seed_value, id])
		check(TowerDescent3D.expedition_static_layout_path(LEVEL, id) == TowerDescent3D.expedition_static_layout_path(BASE, id), "same art route: %s" % id)
	check(not (source_rows[1].get("spawn_placements", []) as Array).is_empty(), "01 retains ordinary monsters")

func _verify_fixed_layout(tower: TowerDescent3D) -> void:
	var plan := tower._floor_plan_snapshots.get(0, {}) as Dictionary
	check(bool(plan.get("valid", false)) and not bool(plan.get("used_fallback", true)) and plan.get("layout_id") == FIXED_LAYOUT_ID, "official scene assembles the selected layout fingerprint")
	var route: Array[String] = ["start"]
	for i in range(1, 11):
		route.append("room_%02d" % i)
	route.append_array(["boss", "extraction"])
	for i in range(route.size() - 1):
		var a := tower._room_by_id[route[i]] as DungeonRoom3D
		var b := tower._room_by_id[route[i + 1]] as DungeonRoom3D
		var out_port := a.get_connection_port_towards(b.room_id)
		var in_port := b.get_connection_port_towards(a.room_id)
		check(not out_port.is_empty() and not in_port.is_empty(), "reciprocal runtime doors: %s → %s" % [a.room_id, b.room_id])
		if out_port.is_empty() or in_port.is_empty():
			continue
		check(_port_world(a, out_port).distance_to(_port_world(b, in_port)) < 0.02, "wall-to-wall threshold: %s → %s" % [a.room_id, b.room_id])
		check(b.global_position.z <= a.global_position.z + 0.01, "room centers never turn back south: %s → %s" % [a.room_id, b.room_id])
	var entry := tower._room_by_id["start"] as DungeonRoom3D
	var bridge := tower._room_by_id["room_05"] as DungeonRoom3D
	var before_boss := tower._room_by_id["room_10"] as DungeonRoom3D
	var boss := tower._room_by_id["boss"] as DungeonRoom3D
	var extraction := tower._room_by_id["extraction"] as DungeonRoom3D
	check(entry.get_connection_port_towards("room_01").get("side") == "north", "safe room starts northward")
	check(bridge.get_dimensions() == Vector2(30.0, 60.0) and bridge.get_connection_port_towards("room_04").get("side") == "south" and bridge.get_connection_port_towards("room_06").get("side") == "north", "05 bridge is 30×60 with the south entrance and north exit")
	var boss_entry := boss.get_connection_port_towards("room_10")
	check(before_boss.get_connection_port_towards("boss").get("side") == "north" and boss_entry.get("side") == "south" and is_equal_approx(float(boss_entry.get("height_m", 0.0)), 12.0), "10 north door aligns with high south door of the boss")
	check(is_zero_approx(float(tower._plan_spec(plan, "boss").get("rotation_deg", -1.0))) and boss.global_position.z < before_boss.global_position.z and extraction.global_position.z < boss.global_position.z, "boss has the native upright orientation and the finale sits north")
	print("EXPEDITION00_FIXED seed=", tower.run_seed, " layout=", plan.get("layout_id"), " entry=", entry.global_position,
		" bridge_in=", _port_world(bridge, bridge.get_connection_port_towards("room_04")),
		" bridge_out=", _port_world(bridge, bridge.get_connection_port_towards("room_06")), " boss=", boss.global_position)


func _port_world(room: DungeonRoom3D, port: Dictionary) -> Vector3:
	var point: Array = port.get("position_m", [0.0, 0.0])
	return room.to_global(Vector3(float(point[0]), float(port.get("height_m", 0.0)), float(point[1])))


func _uses_formal_crt_body(enemy: Enemy3D) -> bool:
	var kind := enemy.enemy_kind
	var avatar := enemy.avatar
	var body := avatar.get("_crt_visual") as Node3D if is_instance_valid(avatar) else null
	var folder := "interferer" if kind.begins_with("interferer_") else kind
	var expected_scene := "res://assets/art/enemies/normal_enemy_3d/%s/components/enm_%s_wake.glb" % [folder, kind]
	if body == null or body.scene_file_path != expected_scene or not body.is_visible_in_tree() or avatar.get_crt_clip() != &"crt_idle":
		return false
	var rigs := body.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1 or (rigs[0] as Skeleton3D).get_bone_count() != CRT_BONE_COUNTS[kind]:
		return false
	var meshes := body.find_children("*", "MeshInstance3D", true, false)
	for mesh: MeshInstance3D in meshes:
		if mesh.skin == null or mesh.skin.get_bind_count() == 0 or mesh.get_node_or_null(mesh.skeleton) != rigs[0]:
			return false
	return not meshes.is_empty()


func _verify_rooms(tower: TowerDescent3D) -> void:
	var crt_seen := {}
	for i in range(1, 11):
		var id := "room_%02d" % i
		var room := tower._room_by_id.get(id) as DungeonRoom3D
		check(room != null, "room exists: %s" % id)
		if room == null:
			continue
		var previous_id := "start" if i == 1 else "room_%02d" % (i - 1)
		var next_id := "boss" if i == 10 else "room_%02d" % (i + 1)
		var port := room.get_connection_port_towards(previous_id)
		check(not port.is_empty(), "main-path entrance exists: %s" % id)
		if port.is_empty():
			continue
		var pos: Array = port["position_m"]
		var outward: Array = port["outward"]
		# Spawn distance is tested from the actual doorway, not by teleporting onto a spawn box.
		var entrance := room.to_global(Vector3(float(pos[0]) - float(outward[0]) * 0.35,
			float(port.get("height_m", 0.0)) + 0.12, float(pos[1]) - float(outward[1]) * 0.35))
		tower.player.global_position = entrance
		tower.player.velocity = Vector3.ZERO
		tower._on_room_entered(room)
		_verify_room_lighting(room)
		check(room.require_entry_reachable_spawn and room._spawn_reach_active and not room._spawn_reach_cells.is_empty(), "connected spawn filter enabled and rooted: %s" % id)
		var workstations: Array[AABB] = []
		if i == 3:
			for node in room._authored_static_layout_root().find_children("work_cluster*", "Node3D", true, false):
				var size: Vector3 = node.get_meta("bounds_size_m", Vector3.ZERO)
				if size != Vector3.ZERO:
					workstations.append((node as Node3D).global_transform * AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size))
			check(not workstations.is_empty(), "03 has the real office workstations")
		var spawned := (tower._enemy_nodes_by_room.get(id, []) as Array).duplicate()
		var count_range := _authored_count(room)
		check(not tower._room_spawn_blocked.has(id) and spawned.size() >= count_range.x and spawned.size() <= count_range.y,
			"%s direct spawn count %d expected %s" % [id, spawned.size(), str(count_range)])
		check(not room.cleared and tower._room_has_pending_combat(room) and not tower.try_open_room_door(next_id), "live enemies gate exit: %s" % id)
		# 2026-12-02：普通箱改由**进房**三处点位掷一次（33%），清房不再产箱。
		# 旧断言「清房前不许有箱」是旧语义，会在这里假红；改断「进房最多 1 只」。
		var entry_chest_count := _chest_count_in(room)
		var entry_chest_present := (room.get_persistent_detail_state("treasure_chests") as Dictionary).has("drop_%s" % id)
		check(entry_chest_count <= 1, "entry chest at most one: %s = %d" % [id, entry_chest_count])
		var interferers_by_group := {}
		var bomb_count := 0
		for enemy: Enemy3D in spawned:
			var kind := enemy.enemy_kind
			check(STATS.has(kind), "%s authored kind: %s" % [id, kind])
			check(room._safe_spawn_geometry_valid(enemy.global_position), "enemy is on supported reachable floor: %s" % id)
			if i == 3:
				check(not workstations.any(func(bounds: AABB) -> bool:
						return bounds.grow(0.34).has_point(enemy.global_position)), "03 enemy is outside authored desk volumes")
			var stats: Vector2i = STATS.get(kind, Vector2i.ZERO)
			check(Vector2i(enemy.max_hp, enemy.contact_damage) == stats, "%s actual HP/DMG: %s %d/%d" % [id, kind, enemy.max_hp, enemy.contact_damage])
			check(Vector2(enemy.global_position.x, enemy.global_position.z).distance_to(Vector2(entrance.x, entrance.z)) >= 5.99, "spawn is at least 6m from doorway: %s" % id)
			if kind == "exploder":
				bomb_count += 1
			else:
				var state := str(enemy.get_state_snapshot().get("crt_power_phase", ""))
				check(state == "active" and enemy.ai_state in ["idle", "patrol"], "%s initial %s: %s/%s" % [id, kind, state, enemy.ai_state])
			if CRT_BONE_COUNTS.has(kind):
				crt_seen[kind] = true
				check(_uses_formal_crt_body(enemy), "%s actual room spawn of %s uses its stable skinned body" % [id, kind])
			if kind == "crt_orb":
				check(is_equal_approx(enemy.get_world_body_radius(), 1.1088)
					and is_equal_approx(enemy.get_world_body_height(), 1.7094)
					and is_equal_approx(enemy.attack_range, 3.12), "%s actual Orb spawn uses the enlarged collider and melee range" % id)
				var footprint := PhysicsShapeQueryParameters3D.new()
				footprint.shape = enemy.collision_shape.shape
				# Stay above floor trim on the authored walkable surface; keep the real cylinder's scale.
				footprint.transform = enemy.collision_shape.global_transform.translated(Vector3.UP * DungeonRoom3D.SPAWN_GROUND_TOP_MAX_M)
				footprint.collision_mask = 1
				check(enemy.get_world_3d().direct_space_state.intersect_shape(footprint, 1).is_empty(),
					"%s enlarged Orb has static-geometry clearance at its real spawn" % id)
			if kind.begins_with("interferer_"):
				var group := enemy.get_persistent_id().get_slice(":", 1)
				interferers_by_group[group] = int(interferers_by_group.get(group, 0)) + 1
		check(interferers_by_group.size() == (room.spawn_placements.size() if i >= 4 else 0)
			and not interferers_by_group.values().any(func(n: int) -> bool: return n != 1), "one interferer per group from room 04: %s" % id)
		check(bomb_count == int({2: 2, 5: 2, 8: 3}.get(i, 0)), "authored bomb count: %s = %d" % [id, bomb_count])
		if i == 9:
			check(is_instance_valid(tower._channel_manager_encounter), "room 09 keeps its optional NPC")
		if tower._room_spawn_blocked.has(id) or spawned.is_empty():
			continue
		# Kill through the real damage/death path, including any delayed death accounting.
		for enemy: Enemy3D in spawned:
			if is_instance_valid(enemy):
				enemy.take_damage(enemy.max_hp * 10)
		var time_left := 240
		while not room.cleared and time_left > 0:
			time_left -= 1
			await get_tree().physics_frame
		check(room.cleared and not tower._room_has_pending_combat(room), "real kills settle room: %s" % id)
		await get_tree().process_frame # Clear rewards are queued with call_deferred.
		# 清房**不许**新增或移除箱子：箱子的生杀只归进房那一次掷骰。
		var chest_ledger := room.get_persistent_detail_state("treasure_chests") as Dictionary
		check(
			_chest_count_in(room) == entry_chest_count
			and chest_ledger.has("drop_%s" % id) == entry_chest_present,
			"clearing must not add or drop a chest: %s" % id
		)
		check(tower.try_open_room_door(next_id), "clear unlocks next door: %s" % id)
		print("EXPEDITION00_ROOM ", id, " spawned=", spawned.size(), " cleared=", room.cleared, " bombs=", bomb_count)
	check(crt_seen.size() == CRT_BONE_COUNTS.size(), "actual Expedition 00 rooms exercise all six formal CRT content IDs: %s" % str(crt_seen.keys()))
	await get_tree().process_frame
	check(is_instance_valid(tower._secret_branch), "secret branch remains in the scene")
	if is_instance_valid(tower._secret_branch):
		var branch_rooms: Dictionary = tower._secret_branch._branch_rooms
		check(not branch_rooms.is_empty(), "real secret rooms are present for lighting checks")
		for record: Dictionary in branch_rooms.values():
			var branch_room := record["room"] as DungeonRoom3D
			branch_room.ensure_detail_built()
			_verify_room_lighting(branch_room)
	var probe := DungeonRoom3D.new()
	probe.room_id = "secret_0_0"
	tower._on_secret_branch_room_entered(probe, true)
	check(tower._current_room_id == probe.room_id and not tower._spawned_rooms.has(probe.room_id), "secret branch handles entry but skips combat")
	tower._secret_branch_room_ids.erase(probe.room_id)
	probe.free()

func _verify_room_lighting(room: DungeonRoom3D, starts_on := false) -> void:
	var id := room.room_id
	var ceiling := room._central_light
	var switches := room._all_room_light_switches()
	check(room.room_ceiling_light_only and is_instance_valid(ceiling) and not switches.is_empty(), "single-ceiling policy has a fixture and switch: %s" % id)
	if not is_instance_valid(ceiling) or switches.is_empty():
		return
	check(room.is_room_light_on() == starts_on and ceiling.is_light_enabled() == starts_on, "ceiling default %s: %s" % [starts_on, id])
	var art := room._authored_static_layout_root()
	if art != null and art.get_node_or_null("RoomCeilingLight") is WastelandLight3D:
		check(ceiling == art.get_node("RoomCeilingLight"), "original upper fixture is the bound light: %s" % id)
	if art != null and art.has_meta("shared_layout_source"):
		check(art.is_ancestor_of(ceiling) and ceiling.get_parent().get_parent() == art
			and str(ceiling.get_parent().get_meta("room_id", "")) == str(art.get_meta("authored_layout_room_id", "")),
			"switch uses the borrowed room's top fixture, not a generated duplicate: %s" % id)
	if id == "start":
		var fill := art.get_node_or_null("中央冷色主灯") as Light3D if art != null else null
		check(fill != null and is_equal_approx(fill.light_energy, 5.137) and fill.visible, "safety room keeps authored native fill")
	if id == "room_02":
		var additional := art.get_node_or_null("RoomCeilingLight/RoomCeilingLight") as WastelandLight3D if art != null else null
		check(additional != null and not additional.is_light_enabled(), "02's same-named nested fixture keeps authored off state")
	var fixture_states := {}
	for lamp in room._collect_wasteland_lights(room):
		if lamp != ceiling:
			fixture_states[lamp] = lamp.is_light_enabled()
	var native_states := {}
	for lamp: Light3D in room._supplemental_room_lights:
		native_states[lamp] = [lamp.light_energy, lamp.visible, lamp.shadow_enabled]
	for wall_switch in switches:
		check(wall_switch.get_snapshot().get("controlled_light_count") == 1, "one lamp per switch: %s" % id)
		for expected in [not starts_on, starts_on]:
			check(wall_switch.toggle_light() and ceiling.is_light_enabled() == expected and room.is_room_light_on() == expected, "wall switch flips only the ceiling: %s" % id)
			for lamp: WastelandLight3D in fixture_states:
				check(lamp.is_light_enabled() == fixture_states[lamp], "independent fixture unchanged: %s/%s" % [id, lamp.name])
			for lamp: Light3D in native_states:
				check([lamp.light_energy, lamp.visible, lamp.shadow_enabled] == native_states[lamp], "authored native lamp unchanged: %s/%s" % [id, lamp.name])
		check(room.is_room_light_on() == starts_on, "default restored after switch test: %s" % id)
	print("EXPEDITION00_LIGHT ", id, " default_on=", starts_on, " switches=", switches.size(),
		" independent_fixtures=", fixture_states.size(), " independent_native_lights=", native_states.size())


## 本房当前在册的宝箱数量（含手摆箱）。2026-12-02 起箱子只由进房点位制产生，
## 清房前后数量必须一致。
##
## ⛔ 不要用 `get_nodes_in_group("treasure_chest_3d")` 统计：箱子节点是进房当帧新建的，
## `_ready` 还没跑，group 里查不到 —— 那一刻会数成 0，清房后数成 1，制造假红。
## 房间自己的账（`treasure_chests`）才是权威。
func _chest_count_in(room: DungeonRoom3D) -> int:
	return (room.get_persistent_detail_state("treasure_chests") as Dictionary).size()


func _authored_count(room: DungeonRoom3D) -> Vector2i:
	var result := Vector2i.ZERO
	for placement: Dictionary in room.spawn_placements:
		for entry: Dictionary in placement.get("spawn_overrides", []):
			var count: Variant = entry["count"]
			if count is Dictionary:
				result += Vector2i(int(count["min"]), int(count["max"]))
			else:
				result += Vector2i.ONE * int(count)
	return result


func _verify_finale(tower: TowerDescent3D) -> void:
	# This headless test jumps directly to the mechanical handoff. Do not start a
	# dialogue timeline whose actor is intentionally removed by the test.
	var chapter := tower.get_main_story_controller()
	if chapter != null:
		chapter.set_process(false)
	var room := tower.get_main_story_room("boss") as DungeonRoom3D
	check(room != null, "Boss room is available")
	if room == null:
		return
	room.ensure_shell_built()
	room.ensure_detail_built()
	_verify_room_lighting(room)
	var fight := tower._bind_platform_sentinel(room)
	check(fight != null, "Boss room retains the real platform controller")
	if fight == null:
		return
	check(not room.cleared and bool(tower._door_policy_for_edge("boss", "extraction").get("requires_clear")), "Boss still gates extraction")
	tower.player.global_position = fight.to_global(Vector3(0.0, 12.08, 64.0))
	tower.player.velocity = Vector3.ZERO
	tower._on_room_entered(room)
	await get_tree().physics_frame
	var monitor := tower.get_main_story_boss() as Enemy3D
	check(monitor != null and monitor.max_hp == 8000 and monitor.current_hp == 8000, "Monitor spawns at 8000 HP")
	check(bool(room.boss_reinforcement_plan.get("enabled", false)), "Boss retains reinforcements")
	check(fight.arm_health() == [2200, 2200, 2200, 2200], "all four arms keep their full HP")
	if monitor != null:
		check(tower.try_handoff_boss_death(monitor) and fight.stage == PlatformSentinelEncounter3D.Stage.TAKEOVER and not room.cleared, "Monitor death hands off to takeover instead of clearing the room")
		monitor.queue_free()
	# Exercise the same platform runtime state machine, but skip timed dialogue in headless QA.
	fight._deploy()
	fight._arm_combat()
	for arm in fight._arm_targets:
		arm.take_damage(PlatformSentinelEncounter3D.ARM_HP)
	check(fight.stage == PlatformSentinelEncounter3D.Stage.COLLAPSE and not room.cleared, "four arms down begins collapse; does not clear early")
	fight._clock = fight._collapse_finish()
	fight._tick_collapse()
	tower.player.global_position = fight.to_global(Vector3(0, 0.08, 0.9))
	check(fight.perform_interaction(tower.player, {"interaction_id": "platform_core_shutdown"}), "platform shutdown interaction remains usable")
	fight._tick_core(0.61)
	fight._tick_core(0.81)
	await get_tree().process_frame
	check(room.cleared and tower.is_room_boss_defeated("boss"), "final phase commits room victory")
	check(tower.try_open_room_door("extraction"), "Boss victory unlocks the real extraction door")
	var recorded := room.get_persistent_detail_state("treasure_chests").get("drop_boss", {}) as Dictionary
	var recorded_config := recorded.get("config", {}) as Dictionary
	var reward_delivered: bool = bool(recorded.get("spawned", false)) and str(recorded_config.get("chest_tier", "")) == "advanced"
	check(reward_delivered, "original advanced Boss reward is recorded at victory")
	var chest := room.find_chest_by_id("drop_boss")
	# The real door request and room streaming can replace the physical node while
	# the reward remains delivered. Wait only for a recorded reward's instance.
	for _frame in range(30):
		if not reward_delivered or chest != null:
			break
		await get_tree().physics_frame
		chest = room.find_chest_by_id("drop_boss")
	check(chest != null and chest.chest_tier == "advanced", "original advanced Boss reward remains a live chest")
	var beacon := tower._extraction as ExtractionBeacon3D
	check(beacon != null and not beacon.defense_encounter_enabled, "standard extraction is present without an ambush")
	if beacon != null:
		var extraction_room := beacon.get_parent() as DungeonRoom3D
		tower.player.global_position = beacon.global_position + Vector3.UP * 0.12
		tower.player.velocity = Vector3.ZERO
		tower._on_room_entered(extraction_room)
		_verify_room_lighting(extraction_room)
		await get_tree().physics_frame
		check(beacon.force_start_for_test() and tower._extraction_encounter_instance_id.is_empty(), "real extraction start has no encounter queue")
		beacon.abort_extraction()
