extends Node
## 导出 97F（手作 annex）的真实区域几何，供示意页使用。
##
## 为什么不能用生成器：97F 是**手作**的（`env_tower_f97_cable_annex_root_top3d.tscn`，
## 挂在 `Blocks/Stairs/OfficeNorthPassage/Floor97`），四个区域写在场景里：
##   Vestibule / Corridor / OfficeWest / OfficeEast。
## 塔楼的 `FloorPlanGenerator` 根本不该参与这一层 —— 上一轮按生成器随机拓扑
## （16 房、绕圈、4 条支路）做的布怪与示意图全是错的。
##
## 输出：C:/tmp/ss2_floor97_annex.json

const OUTPUT_PATH := "C:/tmp/ss2_floor97_annex.json"
const RUN_SEED := 990199
const ZONE_ORDER := ["Vestibule", "Corridor", "OfficeWest", "OfficeEast"]


func _ready() -> void:
	var report := {"seed": RUN_SEED, "zones": [], "doors": [], "route": {}}
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := scene.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = RUN_SEED
	add_child(tower)
	await _settle(12)
	# 井道要等 98F stage 建好才开，先跑装配。
	tower.call("generate_through_floor_for_test", 98)
	await _settle(16)

	var route := tower.get_node_or_null("Blocks/Stairs/OfficeNorthPassage") as OfficeNorthRoute3D
	var f97 := tower.get_node_or_null("Blocks/Stairs/OfficeNorthPassage/Floor97") as Node3D
	if route == null or f97 == null:
		print("ERROR=floor97_annex_missing")
		get_tree().quit(1)
		return

	report["route"] = {
		"active": route.visible,
		"global": [route.global_position.x, route.global_position.y, route.global_position.z],
		"floor97_global": [f97.global_position.x, f97.global_position.y, f97.global_position.z],
	}
	var marks := f97.get_node_or_null("Footprints") as Node3D
	for zone_name in ZONE_ORDER:
		var zone := f97.get_node_or_null(zone_name) as Node3D
		if zone == null:
			continue
		var mark := marks.get_node_or_null(zone_name) as Marker3D if marks != null else null
		if mark == null:
			continue
		var size := mark.get_meta("size_xz_m", Vector2.ZERO) as Vector2
		var meshes := 0
		var solids := 0
		for value in zone.find_children("*", "MeshInstance3D", true, false):
			meshes += 1
		for value in zone.find_children("*", "StaticBody3D", true, false):
			solids += 1
		report["zones"].append({
			"name": zone_name,
			"local_center": [mark.position.x, mark.position.z],
			"world_center": [mark.global_position.x, mark.global_position.z],
			"size": [size.x, size.y],
			"floor_y": mark.global_position.y,
			"meshes": meshes,
			"static_bodies": solids,
		})
	# DoorSockets：门位与朝向，用于在图上画连通关系。
	var sockets := f97.get_node_or_null("DoorSockets") as Node3D
	if sockets != null:
		for value in sockets.get_children():
			var socket := value as Node3D
			if socket == null:
				continue
			report["doors"].append({
				"name": str(socket.name),
				"world": [socket.global_position.x, socket.global_position.z],
				"yaw_deg": rad_to_deg(socket.global_rotation.y),
			})

	var file := FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  ", true))
		file.close()
		print("WROTE=%s zones=%d doors=%d" % [OUTPUT_PATH, report["zones"].size(), report["doors"].size()])
	tower.free()
	await get_tree().process_frame
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame
