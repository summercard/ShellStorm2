extends Node
## 实测：从 98F 爸爸办公室北破口能否走到 97F，97F 落地后有什么。
##
## 为什么需要这个探针：97F 是**手作 annex**（`env_tower_f97_cable_annex_root_top3d.tscn`，
## 挂在 `Blocks/Stairs/OfficeNorthPassage/Floor97`），不依赖塔楼的程序化 plan。
## 所以 `generate_through_floor_for_test(97)` 返回 false **不等于**「97F 去不了」——
## 那个函数生成的是塔楼房间表，不是「人能不能走过去」。
##
## 本探针只读不建：查几何、碰撞、房间记录、怪物、楼层 stage。

const RUN_SEED := 990199
const LANDING_PROBE_Y := -35.9


func _ready() -> void:
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := scene.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = RUN_SEED
	add_child(tower)
	await _settle(12)

	# 井道在 `_ready()` 里先被关掉，等 98F 的 floor stage 建好、
	# `_bind_office_north_route()` 校验位置通过后才打开。所以必须先跑 98F 装配，
	# 否则读到的永远是「关闭」——那是待绑定状态，不是结论。
	print("=== 0. 先装配 98F")
	var built := bool(tower.call("generate_through_floor_for_test", 98))
	await _settle(16)
	print("floor98_built=%s" % built)

	print("=== A. 北向井道节点")
	var route := tower.get_node_or_null("Blocks/Stairs/OfficeNorthPassage") as OfficeNorthRoute3D
	print("route_exists=%s active=%s visible=%s" % [
		route != null, route.visible if route != null else false,
		route.is_visible_in_tree() if route != null else false,
	])
	# 位置校验：`_bind_office_north_route` 里差 >1cm 就会把井道关掉，这里直接算一遍。
	if route != null:
		var office := tower.call("_find_record", "floor_01_exit") as Dictionary
		if not office.is_empty():
			var layout := Block00MasterOfficeLayout3D.north_passage_layout(
				office.get("position", Vector3.ZERO) as Vector3)
			var anchor := layout.get("stair_origin", Vector2.ZERO) as Vector2
			var expect := Vector3(anchor.x, route.global_position.y, anchor.y)
			print("route_pos=%s expect=%s delta=%.4f" % [
				str(route.global_position), str(expect),
				route.global_position.distance_to(expect),
			])
	var f97 := tower.get_node_or_null("Blocks/Stairs/OfficeNorthPassage/Floor97") as Node3D
	print("floor97_node=%s global=%s visible=%s" % [
		f97 != null,
		str(f97.global_position) if f97 != null else "-",
		f97.is_visible_in_tree() if f97 != null else false,
	])

	print("=== B. 97F 四个区域与尺寸")
	if f97 != null:
		if f97.has_node("Footprints"):
			var marks := f97.get_node("Footprints") as Node3D
			for value in marks.get_children():
				var mark := value as Marker3D
				if mark == null:
					continue
				var size: Variant = mark.get_meta("size_xz_m", null)
				print("  zone=%s local=%s global=%s size=%s" % [
					mark.name, str(mark.position), str(mark.global_position),
					str(size) if size != null else "?",
				])
		# 四个 zone 下的网格数量与包围盒楼层，用来确认「房间真的有地板和墙」
		for zone_name in ["Vestibule", "Corridor", "OfficeWest", "OfficeEast"]:
			var zone := f97.get_node_or_null(zone_name) as Node3D
			if zone == null:
				print("  %s MISSING" % zone_name)
				continue
			var meshes := 0
			var solids := 0
			for value in zone.find_children("*", "MeshInstance3D", true, false):
				meshes += 1
			for value in zone.find_children("*", "StaticBody3D", true, false):
				solids += 1
			print("  %s meshes=%d static_bodies=%d" % [zone_name, meshes, solids])

	print("=== C. 97F 是否有塔楼房间记录 / 楼层 stage")
	var room_floor := tower.get("_room_floor_index") as Dictionary
	var floors_at_3: Array[String] = []
	for key in room_floor.keys():
		if int(room_floor[key]) == 3:
			floors_at_3.append(str(key))
	print("rooms_on_floor_index_3=%s" % str(floors_at_3))
	var stages := tower.get("_floor_stages") as Dictionary
	print("floor_stage_3_exists=%s stages=%s" % [stages.has(3), str(stages.keys())])

	print("=== D. 97F 范围内现有怪物")
	var monsters := 0
	var names: Array[String] = []
	if f97 != null:
		for value in f97.find_children("*", "Node3D", true, false):
			var node := value as Node3D
			if node.get_class() == "Node3D" and node.has_method("is_alive"):
				monsters += 1
				names.append(str(node.name))
	print("monsters_in_f97=%d names=%s" % [monsters, str(names.slice(0, 10))])

	print("=== E. 玩家从落点能否站立（碰撞查）")
	var space := get_viewport().world_3d.direct_space_state if get_viewport().world_3d != null else null
	if space != null and f97 != null:
		var probe := f97.global_position + Vector3(5.0, 1.2, -22.5)
		var params := PhysicsRayQueryParameters3D.create(probe, probe + Vector3(0, -6, 0))
		var hit := space.intersect_ray(params)
		print("corridor_floor_probe from=%s hit=%s" % [
			str(probe), str(hit.get("position", "none")) if not hit.is_empty() else "NO_FLOOR",
		])

	tower.free()
	await get_tree().process_frame
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame
