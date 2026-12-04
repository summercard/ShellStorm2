extends Node
## 一次性探针：远征00 / 01 局内地砖实际装配的版本与块数。
##
## v005 起地砖只有一套几何（底板 5.00m），不再有变体分支。本探针确认：
## ① 局内所有地砖节点的 asset_version 都是 v005；② 装配块数没因换件而变少。
##
## 用法：godot --headless --path . res://tools/_probe_exp_floor_variant.tscn

const LEVELS := [
	{"path": "res://scenes/ExpeditionLevel01_3D.tscn", "label": "exp01"},
	{"path": "res://scenes/ExpeditionLevel00_3D.tscn", "label": "exp00"},
]


func _ready() -> void:
	for spec in LEVELS:
		await _probe(str(spec["path"]), str(spec["label"]))
	print("PROBE_FLOOR_VARIANT_DONE")
	get_tree().quit(0)


func _probe(scene_path: String, label: String) -> void:
	print("=== %s ===" % label)
	var tower := (load(scene_path) as PackedScene).instantiate() as TowerDescent3D
	tower.test_mode = true
	add_child(tower)
	var waited := 0.0
	while waited < 60.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
		if not (tower.get("_records") as Array).is_empty():
			break
	for _i in range(6):
		await get_tree().process_frame

	var by_version := {}
	var by_footprint := {}
	for node in tower.find_children("*", "", true, false):
		var tile := node as Node3D
		if tile == null or not tile.has_meta("authored_component_id"):
			continue
		var comp := str(tile.get_meta("authored_component_id"))
		if not comp.contains("FLOOR-TILE"):
			continue
		var version := str(tile.get_meta("asset_version", "<未声明>"))
		by_version[version] = int(by_version.get(version, 0)) + 1
		if version != "v005":
			var parent_name := str((tile.get_parent() as Node).name) if tile.get_parent() != null else "?"
			print("    [旧版] %s | comp=%s | parent=%s | scene=%s" % [tile.name, comp, parent_name, str(tile.scene_file_path)])
		var foot := str(tile.get_meta("footprint_m", "<未声明>"))
		by_footprint[foot] = int(by_footprint.get(foot, 0)) + 1
	print("  地砖版本分布: %s" % str(by_version))
	print("  footprint 分布: %s" % str(by_footprint))
	var rooms_with_tiles := 0
	for node in tower.find_children("*", "", true, false):
		if node is DungeonRoom3D:
			var room := node as DungeonRoom3D
			if int(room.get_meta("authored_layout_floor_tile_count", 0)) > 0:
				rooms_with_tiles += 1
	print("  有授权地砖的房间数: %d" % rooms_with_tiles)
	remove_child(tower)
	tower.queue_free()
	await get_tree().process_frame
