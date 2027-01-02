extends Node
## 逐房验证正式 flow 数据、实际选点，以及入场至清房的波次推进。
const LEVEL := "expedition_03"
const WAVES := {
	"room_01": [5, 7], "n02": [7, 8], "n03": [6, 9], "n04": [4, 8],
	"n05": [6, 6], "n06": [8, 9, 7], "n07": [7, 8], "n08": [9, 9, 9],
	"hub_01": [9, 12], "hub_02": [8, 10, 12],
}
var failures := 0


func _check(ok: bool, context: String) -> void:
	if not ok:
		failures += 1
		print("FORMATION_FAIL ", context)


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_verify_reserves()
	var flows := {}
	var seen := {}
	var seeds := {}
	var nodes := 0
	var source := LevelPlanLoader.load_flows(LEVEL)
	for seed_value in range(77003201, 77003225):
		var plan := FloorPlanGenerator.generate_from_level_plan(LEVEL, 0, seed_value, 0)
		_check(plan.get("valid", false), str(plan.get("validation_errors", [])))
		var flow := EgtFlowAssembler.pick_flow(source, seed_value ^ absi(LEVEL.hash()))
		flows[flow.flow_id] = true
		var expected := {}
		for node: Dictionary in flow.nodes:
			if node.kind in ["NORMAL", "HUB"]:
				expected["room_01" if node.node_id == "n01" else node.node_id] = true
		for room: Dictionary in plan.rooms:
			var id := str(room.id)
			if not expected.erase(id):
				_check(id == "boss" or room.spawn_placements.is_empty(), "unexpected combat in " + id)
				continue
			nodes += 1
			seen[id] = true
			if id == "n08" and not seeds.has("n08"):
				seeds["n08"] = seed_value
			if id == "hub_02" and not seeds.has("hub_02"):
				seeds["hub_02"] = seed_value
			var totals := _declared_counts(room, id)
			_check(totals == WAVES[id], "%d %s %s" % [seed_value, id, totals])
		_check(expected.is_empty(), "missing combat nodes " + str(expected))
	_check(flows.size() == 6 and seen.size() == WAVES.size(), "incomplete coverage")
	print("FORMATION_PLANS seeds=24 flows=", flows.size(), " rooms=", nodes, " samples=", seeds)
	if failures == 0 and not OS.get_cmdline_user_args().has("--plans-only"):
		await _verify_scene(seeds.n08, "n08")
		await _verify_scene(seeds.hub_02, "n02")
	print("FORMATION_END failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)


func _declared_counts(room: Dictionary, id: String) -> Array:
	var totals := []
	for stage: Dictionary in room.get("encounter", {}).get("stages", []):
		var count := 0
		for index in stage.boxes:
			var p: Dictionary = room.spawn_placements[index]
			_check(not p.has("count_multiplier"), "uniform multiplier in " + id)
			for spec: Dictionary in SpawnBoxCatalog.resolve_placement_box(p).spawns:
				count += int(spec.count_min)
				_check(spec.count_min == spec.count_max, "unstable group size in " + id)
		totals.append(count)
	return totals


func _verify_reserves() -> void:
	var roster := FloorPlanGenerator._spawn_roster_for(LEVEL)
	for key: String in roster.anchors_m:
		var kind := key.get_slice(":", 0)
		var room := {"template_id": key.get_slice(":", 1)}
		FloorPlanGenerator._apply_flow_roster(room, "reserve", kind, roster)
		var totals := _declared_counts(room, key)
		_check(totals == ([11, 13] if kind == "HUB" else [6, 6]), "fallback " + key)


func _verify_scene(seed_value: int, fight: String) -> void:
	var tower := load("res://scenes/ExpeditionLevel03_3D.tscn").instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = seed_value
	add_child(tower)
	await get_tree().physics_frame
	var checked := 0
	for id in WAVES:
		var room := tower._room_by_id.get(id) as DungeonRoom3D
		if room == null:
			continue
		room.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
		room.ensure_shell_built()
		room.ensure_detail_built()
		var totals := []
		for wave: Array in tower._spawn_box_waves(room, 1, 0):
			var points: Array[Vector3] = []
			for spec: Dictionary in wave:
				var pos: Vector3 = spec.spawn_position
				_check(pos.is_finite() and room._spawn_obstacle_free(room.to_local(pos)), "%s obstacle %s" % [id, pos])
				for prior in points:
					_check(prior.distance_to(pos) >= 1.699, "%s overlap %s / %s" % [id, room.to_local(pos), room.to_local(prior)])
				points.append(pos)
			totals.append(points.size())
		_check(totals == WAVES[id], "%s actual %s" % [id, totals])
		checked += 1
	print("FORMATION_SCENE seed=", seed_value, " rooms=", checked)
	await _verify_clear(tower, fight)
	tower.queue_free()
	await get_tree().process_frame


func _verify_clear(tower: TowerDescent3D, id: String) -> void:
	for config in tower._map_fate_triggers._triggers:
		config.enabled = false
	var room := tower._room_by_id[id] as DungeonRoom3D
	tower.player.global_position = room.global_position + Vector3(0, 0.5, 2)
	tower.player.set_physics_process(false)
	tower._on_room_entered(room)
	var totals := []
	var deadline := Time.get_ticks_msec() + 20000
	while not room.cleared and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var live: Array[Enemy3D] = []
		for enemy in tower._enemy_nodes_by_room.get(id, []):
			if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.current_hp > 0 and tower._counts_for_room_clear(enemy.enemy_data):
				enemy.set_physics_process(false)
				live.append(enemy)
		if live.is_empty() or tower._pending_delayed_spawn_count(id) or tower._reserved_spawn_count(id):
			continue
		_check(tower._room_is_sealed(id), "door open during " + id)
		totals.append(live.size())
		for enemy in live:
			enemy.take_damage(1000000)
	_check(totals == WAVES[id], "%s actual actors %s" % [id, totals])
	_check(room.cleared and not tower._room_is_sealed(id), "failed to clear " + id)
	_check(tower._alive_by_room.get(id, -1) == 0, "incorrect survivors in " + id)
	print("FORMATION_CLEARED id=", id, " waves=", totals, " cleared=", room.cleared)
