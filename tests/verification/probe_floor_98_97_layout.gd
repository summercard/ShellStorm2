extends Node
## 导出 98F / 97F 的运行时房间几何与手摆编成，供设计岗画示意页。
##
## 为什么必须实测：98F 的四个作者房由 Block00 覆盖（含 planar_z_shift 反解），
## 97F 的房间拓扑是 FloorPlanGenerator 按种子现算的。两者都没有可以手抄的坐标源，
## 从代码或 JSON 反推只会得到「看起来对、实际差 5m」的图。
##
## 输出：C:/tmp/ss2_floor_98_97_layout.json

const OUTPUT_PATH := "C:/tmp/ss2_floor_98_97_layout.json"
const RUN_SEED := 990199


func _ready() -> void:
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := scene.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = RUN_SEED
	add_child(tower)
	await _settle()
	var report := {
		"seed": RUN_SEED,
		"floors": {},
	}
	for value in [98, 97]:
		var floor_number := int(value)
		var ok := bool(tower.call("generate_through_floor_for_test", floor_number))
		await _settle()
		var floor_index := 100 - floor_number
		report["floors"][str(floor_number)] = _dump_floor(tower, floor_index, floor_number, ok)
	_write(report)
	tower.free()
	await get_tree().process_frame
	get_tree().quit(0)


func _dump_floor(tower: TowerDescent3D, floor_index: int, floor_number: int, generated: bool) -> Dictionary:
	var block := tower.call("_room_block_for_floor", floor_index) as Node3D
	var rooms: Array = []
	if block != null:
		for value in block.get_children():
			var room := value as DungeonRoom3D
			if room == null:
				continue
			var dimensions := room.call("get_dimensions") as Vector2
			var center := room.global_position
			var doors: Array = []
			for door_value in room.find_children("*", "RoomDoor3D", true, false):
				var door := door_value as RoomDoor3D
				doors.append({
					"to": door.target_room_id if "target_room_id" in door else "",
					"world": [snappedf(door.global_position.x, 0.01), snappedf(door.global_position.z, 0.01)],
				})
			rooms.append({
				"room_id": room.room_id,
				"authored": room.authored_layout_room_id,
				"peaceful": room.authored_layout_peaceful,
				"room_type": room.room_type,
				"world_center": [snappedf(center.x, 0.01), snappedf(center.z, 0.01)],
				"size": [snappedf(dimensions.x, 0.01), snappedf(dimensions.y, 0.01)],
				"doors": doors,
			})
	var plans: Dictionary = tower.get("_floor_plan_snapshots") if tower.get("_floor_plan_snapshots") != null else {}
	var plan: Dictionary = plans.get(floor_index, {}) if plans.has(floor_index) else {}
	var plan_rooms: Array = []
	for value in plan.get("rooms", []) as Array:
		var spec := value as Dictionary
		var record := {
			"key": str(spec.get("key", "")),
			"id": str(spec.get("id", "")),
			"role": str(spec.get("role", "")),
			"dimensions": _vec2(spec.get("dimensions", Vector2.ZERO)),
			"position": _vec2(spec.get("position", Vector2.ZERO)),
		}
		if spec.has("spawn_placements"):
			record["spawn_placements"] = spec["spawn_placements"]
		plan_rooms.append(record)
	return {
		"floor_number": floor_number,
		"floor_index": floor_index,
		"generated": generated,
		"layout_id": str(plan.get("layout_id", "")),
		"main_path_keys": plan.get("main_path_keys", []),
		"entry_side": str(plan.get("entry_side", "")),
		"exit_side": str(plan.get("exit_side", "")),
		"floor97_encounter_applied": plan.get("floor97_encounter_applied", []),
		"plan_rooms": plan_rooms,
		"runtime_rooms": rooms,
	}


func _vec2(value: Variant) -> Array:
	if value is Vector2:
		var v := value as Vector2
		return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]
	return value


func _settle() -> void:
	for i in 10:
		await get_tree().process_frame
		await get_tree().physics_frame
	await get_tree().create_timer(0.3).timeout


func _write(report: Dictionary) -> void:
	var file := FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  ", true))
		file.close()
	print("WROTE=%s" % OUTPUT_PATH)
