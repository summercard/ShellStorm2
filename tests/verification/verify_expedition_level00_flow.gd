extends Node

const MAP := preload("res://scenes/ExpeditionLevel00_3D.tscn")
const GENERATOR := preload("res://src/map/FloorPlanGenerator.gd")
const FATE_POLICY := preload("res://src/weapons/FateOfferPolicy.gd")
const LEVEL := "expedition_00"
const BASE := "expedition_01"
const SEED := 77001199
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
	check(GameDesignConfig.default_expedition_level_id() == BASE, "01 remains default")
	check(BaseManager.is_expedition_level_unlocked(LEVEL), "00 is independently unlocked")
	check(GameDesignConfig.select_expedition_level(LEVEL) and GameDesignConfig.consume_pending_expedition_level_id() == LEVEL, "00 routes from the expedition catalog")
	check(GameDesignConfig.expedition_level_scene(LEVEL) == MAP.resource_path, "catalog points to the exact 00 scene")
	check(not FATE_POLICY.policy(BASE).is_empty() and FATE_POLICY.policy(LEVEL) == FATE_POLICY.policy(BASE), "same fate rewards policy")
	for seed_value: int in [SEED, 2026, 514, 10001, 11]:
		_verify_plan(seed_value)
	print("EXPEDITION00_PLAN seed_samples=5 checks=", checks, " failed=", failures)
	var tower := MAP.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.force_main_story_for_test = true
	tower.run_seed_override = SEED
	add_child(tower)
	await get_tree().physics_frame
	check(tower.get_runtime_map_id() == LEVEL and tower.get_expedition_level_id() == LEVEL, "00 uses its own checkpoint and data IDs")
	check(not tower._snapshot_matches_runtime_map({"runtime_map_id": BASE}) and tower._snapshot_matches_runtime_map({"runtime_map_id": LEVEL}), "00 rejects 01 checkpoint")
	check(tower._main_story_run_profile() == "boss_test", "00 retains both Boss encounters without formal story progression")
	check(tower._room_by_id.size() == 13, "actual scene has 13 rooms")
	if tower._room_by_id.size() == 13:
		await _verify_rooms(tower)
		await _verify_finale(tower)
	print("EXPEDITION00_FLOW_", "OK" if failures == 0 else "FAILED", " checks=", checks, " failed=", failures)
	get_tree().quit(0 if failures == 0 else 1)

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
		if id != "boss":
			check((b.get("spawn_placements", []) as Array).is_empty() and (b.get("encounter", {}) as Dictionary).is_empty(), "00 has no scripted spawns in %s" % id)
			for key in ["spawn_placements", "encounter"]:
				a.erase(key)
				b.erase(key)
		check(a == b, "same room geometry/content (outside spawn plan): seed=%d %s" % [seed_value, id])
		check(TowerDescent3D.expedition_static_layout_path(LEVEL, id) == TowerDescent3D.expedition_static_layout_path(BASE, id), "same art route: %s" % id)
	check(not (source_rows[1].get("spawn_placements", []) as Array).is_empty(), "01 retains ordinary monsters")

func _verify_rooms(tower: TowerDescent3D) -> void:
	for i in range(1, 11):
		var id := "room_%02d" % i
		var room := tower._room_by_id.get(id) as DungeonRoom3D
		check(room != null, "room exists: %s" % id)
		if room == null:
			continue
		tower.player.global_position = room.global_position + Vector3.UP * 0.1
		tower.player.velocity = Vector3.ZERO
		tower._on_room_entered(room)
		await get_tree().process_frame
		check(room.cleared and not tower._room_has_pending_combat(room) and int(tower._alive_by_room.get(id, 0)) == 0, "empty room advances without a fight: %s" % id)
		var chest := room.find_chest_by_id("drop_%s" % id)
		check(chest != null and not chest.mimic, "original clear chest remains but is not a mimic: %s" % id)
		print("EXPEDITION00_ROOM ", id, " cleared=", room.cleared, " enemies=", tower._alive_by_room.get(id, 0))
		if i == 9:
			check(is_instance_valid(tower._channel_manager_encounter), "room 09 keeps its optional NPC")
	check(is_instance_valid(tower._secret_branch), "secret branch remains in the scene")
	var probe := DungeonRoom3D.new()
	probe.room_id = "secret_0_0"
	tower._on_secret_branch_room_entered(probe, true)
	check(tower._current_room_id == probe.room_id and not tower._spawned_rooms.has(probe.room_id), "secret branch handles entry but skips combat")
	tower._secret_branch_room_ids.erase(probe.room_id)
	probe.free()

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
	var chest := room.find_chest_by_id("drop_boss")
	check(chest != null and chest.chest_tier == "advanced", "original advanced Boss reward remains")
	var beacon := tower._extraction as ExtractionBeacon3D
	check(beacon != null and not beacon.defense_encounter_enabled, "standard extraction is present without an ambush")
	if beacon != null:
		var extraction_room := beacon.get_parent() as DungeonRoom3D
		tower.player.global_position = beacon.global_position + Vector3.UP * 0.12
		tower.player.velocity = Vector3.ZERO
		tower._on_room_entered(extraction_room)
		await get_tree().physics_frame
		check(beacon.force_start_for_test() and tower._extraction_encounter_instance_id.is_empty(), "real extraction start has no encounter queue")
		beacon.abort_extraction()
