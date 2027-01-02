extends Node
## Runtime combat checks only. Isolate user data before launching this headless scene.
## Fixture movement isolates individual trigger boundaries; floor navigation is tested separately.

const TARGET := "res://scenes/ExpeditionLevel02_3D.tscn"
const CONFIG := "res://data/level_plans/expedition_02/gameplay/floor_%02d_gameplay.json"

var _scene: TowerDescent3D
var _controller
var _floor_no := 0
var _rooms := {}
var _checks := 0
var _errors: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_errors.append("%dF %s" % [_floor_no, label])
		print("EXP02_LOWER FAIL ", _errors.back())


func _run() -> void:
	_check(DisplayServer.get_name() == "headless", "requires headless mode")
	await _floor_test(2, false)
	await _floor_test(1, false)
	await _floor_test(1, true)
	await _floor_test(2, false, true)
	await _floor_test(1, false, true)
	print("EXP02_LOWER_DONE checks=%d failures=%d %s" % [_checks, _errors.size(), str(_errors)])
	get_tree().quit(0 if _errors.is_empty() else 1)


func _floor_test(number: int, reverse: bool, focus_test := false) -> void:
	_floor_no = number
	print("EXP02_LOWER begin floor=%d reverse=%s" % [number, reverse])
	var cfg := JSON.parse_string(FileAccess.get_file_as_string(CONFIG % number)) as Dictionary
	var events := cfg.get("events", []) as Array
	_check(int(cfg.get("floor_number", 0)) == number and not events.is_empty(), "floor data")
	if events.is_empty():
		return
	_scene = load(TARGET).instantiate() as TowerDescent3D
	_scene.test_mode = true
	_scene._expedition_display_floor_number = number
	get_tree().root.add_child(_scene)
	get_tree().current_scene = _scene
	for i in range(32):
		await get_tree().process_frame
	_check(not _scene._expedition_bootstrap_failed, "bootstrap")
	_check(_scene.get_expedition02_floor3_gameplay() == null, "no outpatient controller")
	_controller = _scene.get_expedition02_lower_gameplay()
	_check(is_instance_valid(_controller), "lower controller installed")
	if is_instance_valid(_controller):
		_scene.set_physics_process(false)
		_scene.player.set_physics_process(false)
		_scene.player.set_process(false)
		_scene.player.is_invincible = true
		_controller.set_physics_process(false)
		_rooms.clear()
		for room in _scene._rooms:
			var record := _scene._find_record(room.room_id)
			_rooms[str(record.get("floor_plan_key", ""))] = room
		if focus_test:
			_verify_focus(events)
		else:
			await _exercise(events, reverse)
	_scene.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not is_instance_valid(_controller), "controller released with scene")


func _verify_focus(events: Array) -> void:
	var light := _scene.player.get_node("PlayerFlashlight3D") as PlayerFlashlight3D
	var lobby := _rooms.entry as DungeonRoom3D
	var eligible := 0
	for event in events:
		if not event.has("center"):
			continue
		var id := str(event.id)
		var room := _rooms[event.room_key] as DungeonRoom3D
		var dims := room.get_dimensions()
		var center := Vector3(event.center[0], 0.25, event.center[1])
		var axis := Vector3.RIGHT if dims.x >= dims.y else Vector3.BACK
		if center.dot(axis) < 0.0:
			axis = -axis
		var approach := room.to_global(center - axis * 5.0)
		_scene.player.global_position = approach
		_scene.force_enter_room_for_test(room.room_id)
		_scene.player.aim_direction = axis
		light.set_charge_ratio(1.0)
		light.set_light_enabled(true)
		if minf(dims.x, dims.y) > 5.01:
			_controller.tick_for_test(1.1)
			_check(not _controller.get_snapshot().bypassed.has(id), "%s side room not bypassed" % id)
			continue
		eligible += 1
		if _floor_no == 2 and eligible == 1:
			var shadow := _controller.get_node("NurseShadow") as Node3D
			_controller.tick_for_test(0.32)
			var start := shadow.global_position
			_check(shadow.visible and shadow.find_children("*", "CollisionObject3D").is_empty(),
				"first ring casts a noncombat silhouette")
			_controller.tick_for_test(0.56)
			_check((shadow.global_position - start).dot(axis) > 0.1, "steady aim drives the silhouette back")
			light.set_light_enabled(false)
			_controller.tick_for_test(0.05)
			_check(not _controller.get_snapshot().bypassed.has(id), "shadow motion alone cannot disarm a ring")
		elif _floor_no == 2:
			_check(not _controller.get_node("NurseShadow").visible, "subsequent rings do not replay the cue")
		light.set_light_enabled(false)
		_controller.tick_for_test(1.1)
		light.set_light_enabled(true)
		light.set_charge_ratio(0.0)
		_controller.tick_for_test(1.1)
		light.set_charge_ratio(1.0)
		light.set_light_enabled(true)
		_check(not _controller.get_snapshot().bypassed.has(id), "%s disabled or flat torch" % id)
		if maxf(dims.x, dims.y) > 17.0:
			_scene.player.global_position = room.to_global(center - axis * 8.0)
			_controller.tick_for_test(1.1)
			_check(not _controller.get_snapshot().bypassed.has(id), "%s beyond 7.5 m" % id)
			_scene.player.global_position = approach
		_controller.tick_for_test(0.6)
		_check(is_equal_approx(float(_controller.get_snapshot().focus_progress.get(id, 0)), 0.6), "%s visible focus" % id)
		_scene.player.aim_direction = axis.rotated(Vector3.UP, deg_to_rad(15))
		_controller.tick_for_test(0.45)
		_check(not _controller.get_snapshot().focus_progress.has(id), "%s focus lost on turn" % id)
		_scene.player.aim_direction = axis
		_controller.tick_for_test(0.7)
		_scene.player.global_position = lobby.global_position
		_scene.force_enter_room_for_test(lobby.room_id)
		_controller.tick_for_test(0.05)
		_check(not _controller.get_snapshot().focus_progress.has(id), "%s lost outside lane" % id)
		_scene.player.global_position = approach
		_scene.force_enter_room_for_test(room.room_id)
		if id in ["crossfire", "sweep"]:
			var neighbor := _rooms["ne" if id == "crossfire" else "m1"] as DungeonRoom3D
			var port := neighbor.get_connection_port_towards(room.room_id)
			var mouth := Vector3(port.position_m[0], 0.25, port.position_m[1])
			_scene.player.global_position = neighbor.to_global(mouth - Vector3(port.outward[0], 0, port.outward[1]) * 2.0)
			_scene.force_enter_room_for_test(neighbor.room_id)
			_scene.player.aim_direction = (room.to_global(center) - _scene.player.global_position).normalized()
		_controller.tick_for_test(0.95)
		_check(not _controller.get_snapshot().bypassed.has(id), "%s requires full second" % id)
		_controller.tick_for_test(0.05)
		var snap: Dictionary = _controller.get_snapshot()
		_check(snap.bypassed.has(id) and snap.feedback.has(id) and snap.visible_rings.has(id), "%s confirmed" % id)
		_scene.player.global_position = room.to_global(center)
		_scene.force_enter_room_for_test(room.room_id)
		_controller.tick_for_test(1.0)
		snap = _controller.get_snapshot()
		_check(not snap.feedback.has(id) and not snap.visible_rings.has(id), "%s confirmation ends" % id)
		_check(not snap.spawned.has(id) and not snap.cleared.has(id) and _living(room, id).is_empty(), "%s no kills or spawn" % id)
		_scene.player.global_position = lobby.global_position
		_scene.force_enter_room_for_test(lobby.room_id)
		_controller.tick_for_test(0.05)
		_scene.player.global_position = room.to_global(center)
		_scene.force_enter_room_for_test(room.room_id)
		_controller.tick_for_test(0.05)
		_check(not _controller.get_snapshot().spawned.has(id), "%s stays dormant on return" % id)
	_check(eligible > 0 and _controller.get_snapshot().bypassed.size() == eligible, "all eligible circles bypassed")
	print("EXP02_LOWER focus floor=%d bypasses=%d" % [_floor_no, eligible])


func _tick() -> void:
	for i in range(4):
		_controller.tick_for_test(0.05)
		await get_tree().physics_frame


func _exercise(events: Array, reverse: bool) -> void:
	var snap: Dictionary = _controller.get_snapshot()
	_check(bool(snap.installed) and int(snap.floor_number) == _floor_no, "correct floor controller")
	_check(snap.spawned.is_empty(), "no spawn in stair lobby")
	var groups := {}
	var order := events.duplicate()
	var ids := {}
	for event in events:
		var group := str(event.get("seal_group", ""))
		_check(not ids.has(event.id), "%s unique event" % event.id)
		ids[event.id] = true
		if not group.is_empty():
			if not groups.has(group):
				groups[group] = []
			groups[group].append(event.id)
	_check(groups.size() == (1 if _floor_no == 1 else 0), "only 1F theatre requires clearing")
	if reverse:
		# 两条折返廊任选先后；踩过第一条不应屏蔽另一条的独立事件。
		order.reverse()
		# 倒走房间顺序，房内仍按前置关系验收。
		for event in events:
			if not event.requires.is_empty():
				order.erase(event)
				order.insert(order.find(_controller._events[event.requires[0]]) + 1, event)
	var current_key := ""
	var total := 0
	for event in order:
		var room := _rooms.get(event.room_key) as DungeonRoom3D
		_check(room != null, "%s mapped room" % event.id)
		if room == null:
			continue
		if current_key != event.room_key:
			current_key = event.room_key
			(_scene.player.get_node("PlayerFlashlight3D") as PlayerFlashlight3D).set_light_enabled(false)
			_scene.player.global_position = room.to_global(_approach(room, events, current_key))
			_scene.player.velocity = Vector3.ZERO
			_scene.force_enter_room_for_test(room.room_id)
			await _tick()
		await _check_event(room, event, groups)
		for pack in event.packs:
			total += pack.points.size()
	snap = _controller.get_snapshot()
	_check(snap.spawned.size() == ids.size() and snap.cleared.size() == ids.size(), "all batches complete")
	_check(snap.failed.is_empty() and snap.sealed.is_empty(), "no failed batches or residual seals")
	_check(snap.visible_rings.is_empty(), "trigger rings consumed")
	_check(total == (66 if _floor_no == 2 else 87), "authored patient and nurse totals")
	print("EXP02_LOWER floor=%d reverse=%s events=%d enemies=%d" % [_floor_no, reverse, ids.size(), total])


func _approach(room: DungeonRoom3D, events: Array, room_key: String) -> Vector3:
	# Pick an entry just inside a real port, outside every trigger in the room.
	for port in room.connection_ports:
		var pos := Vector2(float(port.position_m[0]), float(port.position_m[1]))
		var normal := Vector2(float(port.outward[0]), float(port.outward[1]))
		pos -= normal * 1.2
		var outside := true
		for other in events:
			if other.room_key == room_key and other.has("center"):
				if pos.distance_to(Vector2(other.center[0], other.center[1])) <= float(other.radius) + 0.25:
					outside = false
		if outside:
			return Vector3(pos.x, 0.25, pos.y)
	_check(false, "%s no safe approach" % room_key)
	return Vector3.ZERO


func _living(room: DungeonRoom3D, id: String) -> Array[Enemy3D]:
	var result: Array[Enemy3D] = []
	var prefix := "exp02_f%02d_%s:" % [_floor_no, id]
	for enemy in _scene.get_room_encounter_enemies(room.room_id):
		if enemy.get_persistent_id().begins_with(prefix):
			result.append(enemy)
	return result


func _check_pursuit(room: DungeonRoom3D, id: String, enemies: Array[Enemy3D]) -> void:
	var other := _rooms["up" if _floor_no == 2 else "ve"] as DungeonRoom3D
	_check(not room.get_connection_port_towards(other.room_id).is_empty(), "%s joins its branch" % id)
	_check(room.get_door_node_towards(other.room_id) == null, "%s has no intermediate door" % id)
	var origin := _scene.player.global_position
	_scene.player.global_position = other.to_global(Vector3(0, 0.25, -4))
	_scene.force_enter_room_for_test(other.room_id)
	await _tick()
	var snap: Dictionary = _controller.get_snapshot()
	_check(snap.pursuit_rooms.has(room.room_id), "%s retained in adjacent corridor" % id)
	for enemy in enemies:
		_check(is_instance_valid(enemy) and enemy.is_runtime_ai_active(), "%s active across seam" % id)
	_scene.player.global_position = origin
	_scene.force_enter_room_for_test(room.room_id)
	await _tick()
	_check(_living(room, id).size() == enemies.size(), "%s live return does not duplicate" % id)


func _check_event(room: DungeonRoom3D, event: Dictionary, groups: Dictionary) -> void:
	var id := str(event.id)
	var item := str(event.get("reward_item_id", ""))
	var inventory := _scene.get_inventory_module()
	var before: int = inventory.get_item_count(item) if not item.is_empty() else 0
	var group := str(event.get("seal_group", ""))
	var snap: Dictionary = _controller.get_snapshot()
	if event.has("center"):
		_check(not snap.spawned.has(id) and _living(room, id).is_empty(), "%s inactive outside ring" % id)
		_check(snap.visible_rings.has(id), "%s ring visible" % id)
		var center := Vector3(event.center[0], 0.25, event.center[1])
		var dims := room.get_dimensions()
		if minf(dims.x, dims.y) <= 5.01:
			var axis := Vector3.RIGHT if dims.x >= dims.y else Vector3.BACK
			var local := room.to_local(_scene.player.global_position)
			if (center - local).dot(axis) < 0:
				axis = -axis
			_scene.player.global_position = room.to_global(center - axis * 4.0)
			_scene.player.aim_direction = axis
			var torch := _scene.player.get_node("PlayerFlashlight3D") as PlayerFlashlight3D
			torch.set_charge_ratio(1.0)
			torch.set_light_enabled(true)
			_controller.tick_for_test(0.9)
			_check(_controller.get_snapshot().focus_progress.has(id), "%s aimed before entry" % id)
		_scene.player.global_position = room.to_global(center)
		await _tick()
		snap = _controller.get_snapshot()
		_check(not snap.visible_rings.has(id), "%s ring consumed" % id)
	_check(snap.spawned.has(id), "%s started" % id)
	var enemies := _living(room, id)
	for next in _controller._events.values():
		if id in next.requires:
			_check(not snap.spawned.has(next.id) and _living(room, next.id).is_empty(), "%s holds reinforcements until clear" % id)
	if id == "last":
		var shadow := _controller.get_node("NurseShadow") as Node3D
		_check(shadow.visible and enemies.size() == 5, "one projected shadow with five initial combatants")
		for actor in enemies:
			if actor != shadow.get("_nurse"):
				continue
			var distance := shadow.global_position.distance_to(actor.global_position)
			_controller.tick_for_test(0.45)
			_check(shadow.global_position.distance_to(actor.global_position) < distance,
				"projection returns to the living nurse")
			_controller.tick_for_test(0.5)
			_check(not shadow.visible and actor.is_runtime_ai_active(), "projection ends while nurse keeps fighting")
			break
	var expected := {"nurse": 0, "zombie": 0}
	var actual := {"nurse": 0, "zombie": 0}
	for pack in event.packs:
		expected[pack.kind] += pack.points.size()
	var dimensions := room.get_dimensions()
	var lane := minf(dimensions.x, dimensions.y) <= 5.01
	if lane:
		_check(group.is_empty() and not _scene._room_is_sealed(room.room_id), "%s open lane" % id)
	for enemy in enemies:
		_check(enemy.is_runtime_ai_active(), "%s awake" % id)
		_check(enemy.global_position.distance_to(_scene.player.global_position) > 1.8, "%s stand-off" % id)
		var nurse := enemy.enemy_kind == "ranged_caster"
		actual["nurse" if nurse else "zombie"] += 1
		var model := "SimpleMonsterNurse" if nurse else "SimplePatientZombie"
		_check(enemy.has_node(model), "%s %s attached" % [id, model])
	_check(not enemies.is_empty() and expected == actual, "%s composition %s vs %s" % [id, actual, expected])
	if id in ["intake", "triage"]:
		await _check_pursuit(room, id, enemies)
	if not group.is_empty():
		_check(str(event.room_key) == "theatre", "only optional theatre can seal")
		_check(snap.sealed.has(group) and _scene._room_is_sealed(room.room_id), "%s seals room" % id)
	for enemy in enemies:
		enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
	await _tick()
	snap = _controller.get_snapshot()
	_check(snap.cleared.has(id) and _living(room, id).is_empty(), "%s kill and clear" % id)
	if not group.is_empty():
		var pending := false
		for other_id in groups[group]:
			if not snap.cleared.has(other_id):
				pending = true
		_check(snap.sealed.has(group) == pending and _scene._room_is_sealed(room.room_id) == pending,
			"%s keeps seal until entire group clears" % id)
	_scene.force_enter_room_for_test(room.room_id)
	await _tick()
	_check(_living(room, id).is_empty(), "%s no respawn on re-entry" % id)
	if not item.is_empty():
		_check(inventory.get_item_count(item) == before + 1, "%s one reward on clear" % id)

