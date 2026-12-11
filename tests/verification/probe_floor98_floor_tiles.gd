extends Node
## 探针：dump 98F 每间房实际铺的地板（AssetID / prefab / Y），用于「98F 换走廊地砖」前后对照。
##
## 为什么要实测：98F 的房间来自 FloorPlanGenerator 现算，地板实例由
## RoomShellLayoutBuilder3D 按 5m 棋盘生成，再经 DungeonRoom3D 落位 —— 中间有两层
## remap（C01/C02 互相替换、Y 由 snap 元数据决定），从 JSON 或代码反推只会得到
## 「看起来对、实际差一层」的结论。
##
## 用法：
##     godot --headless --path . res://tests/verification/probe_floor98_floor_tiles.tscn

const OUTPUT_PATH := "I:/工作项目/shellstrom2/ShellStorm2-work/probes/floor98_floor_tiles.json"
const RUN_SEED := 990199


func _ready() -> void:
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	if scene == null:
		print("PROBE_FAIL 场景加载失败")
		get_tree().quit(2)
		return
	var tower := scene.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = RUN_SEED
	add_child(tower)
	await _settle()
	var ok := bool(tower.call("generate_through_floor_for_test", 98))
	await _settle()
	var floor_index := 100 - 98
	var block := tower.call("_room_block_for_floor", floor_index) as Node3D
	var report := {"generated": ok, "rooms": []}
	if block != null:
		for value in block.get_children():
			var room := value as DungeonRoom3D
			if room == null:
				continue
			report["rooms"].append(_dump_room(room))
	_write(report)
	_print_summary(report)
	tower.free()
	await get_tree().process_frame
	get_tree().quit(0)


func _dump_room(room: DungeonRoom3D) -> Dictionary:
	var tiles: Array = []
	var kinds := {}
	for value in room.find_children("*", "Node3D", true, false):
		var node := value as Node3D
		var prefab := str(node.scene_file_path)
		if prefab.is_empty():
			continue
		var slug := prefab.get_file().get_basename()
		# 只看地板件（含 floor_tile / floor_base），排除墙与陈设
		if not (slug.contains("floor_tile") or slug.contains("floor_base")):
			continue
		var asset_id := str(node.get_meta("asset_id", ""))
		var key := "%s|%s" % [asset_id, slug]
		if not kinds.has(key):
			kinds[key] = {
				"asset_id": asset_id,
				"prefab": prefab,
				"count": 0,
				"y_values": {},
			}
		var entry: Dictionary = kinds[key]
		entry["count"] = int(entry["count"]) + 1
		var y := snappedf(node.global_position.y, 0.0001)
		var ykey := "%.4f" % y
		entry["y_values"][ykey] = int(entry["y_values"].get(ykey, 0)) + 1
		tiles.append({
			"name": str(node.name),
			"asset_id": asset_id,
			"y": y,
			"aabb": _world_aabb(node),
		})
	var summary: Array = []
	for key in kinds.keys():
		summary.append(kinds[key])
	return {
		"room_id": str(room.room_id),
		"room_type": str(room.room_type),
		"size": str(room.call("get_dimensions")),
		"tile_total": tiles.size(),
		"by_asset": summary,
	}


## 一件实例子树的世界 AABB（用来确认砖顶面是否落在走面 Y=0）。
func _world_aabb(node: Node3D) -> Dictionary:
	var box := AABB()
	var first := true
	for value in node.find_children("*", "MeshInstance3D", true, false):
		var mi := value as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var world: AABB = mi.global_transform * mi.mesh.get_aabb()
		box = world if first else box.merge(world)
		first = false
	if first:
		return {}
	return {
		"pos": [snappedf(box.position.x, 0.0001), snappedf(box.position.y, 0.0001), snappedf(box.position.z, 0.0001)],
		"size": [snappedf(box.size.x, 0.0001), snappedf(box.size.y, 0.0001), snappedf(box.size.z, 0.0001)],
		"top_y": snappedf(box.position.y + box.size.y, 0.0001),
	}


func _print_summary(report: Dictionary) -> void:
	print("=== 98F 地板探针  generated=", report.get("generated"))
	var totals := {}
	for room_value in report["rooms"]:
		var room: Dictionary = room_value
		var parts: Array[String] = []
		for entry_value in room["by_asset"]:
			var entry: Dictionary = entry_value
			var aid := str(entry["asset_id"])
			totals[aid] = int(totals.get(aid, 0)) + int(entry["count"])
			var ys: Array[String] = []
			for k in entry["y_values"].keys():
				ys.append("%s×%d" % [k, int(entry["y_values"][k])])
			parts.append("%s ×%d y[%s]" % [aid.get_slice("-", 2), int(entry["count"]), ", ".join(ys)])
		print("  %-14s %-12s tiles=%-3d %s" % [
			room["room_id"], room["size"], int(room["tile_total"]), " ; ".join(parts)
		])
	print("--- 全层汇总")
	for aid in totals.keys():
		print("  %-52s %d" % [aid, int(totals[aid])])


func _write(report: Dictionary) -> void:
	var dir := OUTPUT_PATH.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if f == null:
		print("PROBE_FAIL 写不了 ", OUTPUT_PATH)
		return
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("PROBE_WRITTEN ", OUTPUT_PATH)


func _settle() -> void:
	for i in range(6):
		await get_tree().process_frame
