extends Node

const GENERATOR := preload("res://src/map/FloorPlanGenerator.gd")
const CONTENT_ROOM := "room_01"
const SAMPLE_COUNT := 40
var failures := 0
var checks := 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var expected_poses := {}
	for level_id: String in ["expedition_00", "expedition_01"]:
		var tower := TowerDescent3D.new()
		tower.expedition_mode = true
		tower.expedition_run_id = level_id
		var first_room_poses := {}
		var later_room_poses := {}
		var legacy_checkpoint_seed := -1
		for i in range(SAMPLE_COUNT):
			var seed_value := 77001199 + i * 7919
			var plan := GENERATOR.generate_from_level_plan(level_id, 0, seed_value, 180)
			var room := tower._plan_spec(plan, CONTENT_ROOM)
			var context := "%s seed=%d" % [level_id, seed_value]
			_check(bool(plan.get("valid", false)) and not bool(plan.get("used_fallback", true)), "generated valid full layout: " + context)
			_check(bool(plan.get("entry_port_locks_applied", false)) and _port_id(room, "entry") == "A" and _port_id(room, "room_02") == "B", "A enters from safe room, B exits towards room 02: " + context)
			_check(_port_id(tower._plan_spec(plan, "entry"), CONTENT_ROOM) == "B", "safe room keeps its own forward door: " + context)
			var first_pose := _pose(room)
			first_room_poses[first_pose] = true
			var later_pose := _pose(tower._plan_spec(plan, "room_02"))
			later_room_poses[later_pose] = true
			if expected_poses.has(i):
				_check(expected_poses[i] == [first_pose, later_pose], "same-seed 00/01 still match: " + context)
			else:
				expected_poses[i] = [first_pose, later_pose]
			if legacy_checkpoint_seed < 0:
				var legacy := GENERATOR.generate_from_level_plan(level_id, 0, seed_value, 180, false)
				if bool(legacy.get("valid", false)) and _port_id(tower._plan_spec(legacy, CONTENT_ROOM), "entry") == "B":
					legacy_checkpoint_seed = seed_value
					_verify_checkpoint(tower, plan, legacy, seed_value, 180)
		_check(first_room_poses.size() == 1, "%s first room world pose stays fixed" % level_id)
		_check(later_room_poses.size() > 1, "%s room 02 still varies with the seed" % level_id)
		_check(legacy_checkpoint_seed >= 0, "%s sample covers a genuinely swapped legacy entrance" % level_id)
		if legacy_checkpoint_seed >= 0:
			var legacy_zero := GENERATOR.generate_from_level_plan(level_id, 0, legacy_checkpoint_seed, 0, false)
			var current_zero := GENERATOR.generate_from_level_plan(level_id, 0, legacy_checkpoint_seed, 0)
			_verify_checkpoint(tower, current_zero, legacy_zero, legacy_checkpoint_seed, 0)
		print("FIXED_OPENING_VARIANTS level=%s first_room=%d later_room=%d legacy_seed=%d" % [level_id, first_room_poses.size(), later_room_poses.size(), legacy_checkpoint_seed])
		tower.free()
	print("EXPEDITION_FIXED_OPENING_", "OK" if failures == 0 else "FAILED", " checks=", checks, " failed=", failures)
	get_tree().quit(0 if failures == 0 else 1)


func _verify_checkpoint(tower: TowerDescent3D, current: Dictionary, legacy: Dictionary, seed_value: int, rotation: int) -> void:
	tower.run_seed = seed_value
	var id := tower.get_expedition_level_id()
	var current_id := str(current.get("layout_id", ""))
	var legacy_id := str(legacy.get("layout_id", ""))
	_check(not current_id.is_empty() and not legacy_id.is_empty() and current_id != legacy_id, "old and locked layouts have distinct fingerprints")
	var snapshot := {"world_state": {"floor_layout_ids": {"0": legacy_id}}}
	if rotation != 0:
		snapshot.world_state["expedition_global_rotation_deg"] = rotation
	tower._runtime_restore_snapshot = snapshot
	tower._regenerate_floor_plans_for_current_seed()
	var resumed := tower._floor_plan_snapshots.get(0, {}) as Dictionary
	_check(resumed.get("layout_id") == legacy_id and _port_id(tower._plan_spec(resumed, CONTENT_ROOM), "entry") == "B" and tower._expedition_checkpoint_layout_matches(snapshot), "%s resume selects exact legacy geometry at %d degrees" % [id, rotation])
	snapshot.world_state.floor_layout_ids["0"] = current_id
	tower._regenerate_floor_plans_for_current_seed()
	_check((tower._floor_plan_snapshots.get(0, {}) as Dictionary).get("layout_id") == current_id and tower._expedition_checkpoint_layout_matches(snapshot), "%s resume retains exact new geometry" % id)
	snapshot.world_state.floor_layout_ids["0"] = "not_a_saved_layout"
	tower._regenerate_floor_plans_for_current_seed()
	_check((tower._floor_plan_snapshots.get(0, {}) as Dictionary).get("layout_id") == current_id and not tower._expedition_checkpoint_layout_matches(snapshot), "%s unknown fingerprint must not select legacy geometry or restore world coordinates" % id)
	tower._runtime_restore_snapshot = {}


func _port_id(room: Dictionary, target: String) -> String:
	for port: Dictionary in room.get("connection_ports", []):
		if str(port.get("target", "")) == target:
			return str(port.get("port_id", ""))
	return ""


func _pose(room: Dictionary) -> String:
	return str([room.get("position"), room.get("rotation_deg")])


func _check(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		printerr("FIXED_OPENING_FAIL ", message)
