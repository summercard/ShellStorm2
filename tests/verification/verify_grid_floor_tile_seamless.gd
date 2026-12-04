extends Node
## 5m 网格地砖「整格铺满」验收（无渲染）。
##
## ## 为什么需要这条断言
## 地砖按 5m 网格整格对接（房间授权布局、入口安全房 3×3、训练场 10×10）。
## v004 及以前的底板是 4.94m（四周各留 3cm），铺 5m 网格时每两块之间会留一条
## **6cm 透光直缝**：每块砖各自只画一条蓝色自发光拼缝，于是缝口出现「亮线—暗带—亮线」
## 的成对双线，暗带下面是下层空洞 —— 即 2026-12-02 报的「地板拼起来有缝」。
##
## v005 把底板直接扩到 5.00m（砖面装饰/压边/自发光拼缝/UV/Z 逐值不动），
## **只有一套几何**，不再有「网格变体 / 壳体变体」双路径。历史变体
## `floor_tile_flush` 已退役，仅留档。
##
## 这条契约跨「注册表 JSON / GDScript 常量 / GLB 顶点」三处，且失败时**不报错、不崩**、
## 只是画面多一条缝，光靠注释几个月后会失守，所以在这里盯死：
##   1. 注册表 C01/C02 解析到的 prefab 必须是母版，且路径不含已退役变体；
##   2. GDScript 常量里不许再出现变体路径（防止接线回退）；
##   3. 该 prefab 的可视包围盒 XZ 必须恰好 5.00m；
##   4. 两个 prefab 并排（步进 5.00m、各按 snap 落位）后净缝必须为 0；
##   5. 落位偏移仍须等于结构厚度（改砖不许带偏移位）。
##
## 用法：godot --headless --path . res://tests/verification/verify_grid_floor_tile_seamless.tscn

const CATALOG_PATH := "res://assets/art/environments/tower_zones/shared/runtime/shell_component_catalog.json"
const MASTER_DIR := "res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m"
const GRID_UNIT_M := 5.0
const EPS := 0.001
## 已退役的变体目录名。它的几何已被并进母版，任何活引用都说明接线回退了。
const RETIRED_VARIANT_DIR := "floor_tile_flush"
## 接线的两处 GDScript 真源（静态文本检查）。
const CONSUMER_SCRIPTS := [
	"res://src/world3d/DungeonRoom3D.gd",
	"res://src/training3d/TrainingRangeEnvironment3D.gd",
]
## 远征01 静态布局：主路一套 + 逐房（密室复用）一套。
const LAYOUT_DIR_MAIN := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/"
const LAYOUT_DIR_ROOMS := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/"

const RUNTIME_CASES := [
	{"component_id": "ENV-SHARED-GENERIC-FLOOR-TILE-R01-C01", "slug": "floor_tile_r01_c01", "thickness": 0.056},
	{"component_id": "ENV-SHARED-GENERIC-FLOOR-TILE-R01-C02", "slug": "floor_tile_r01_c02", "thickness": 0.081},
]


func _ready() -> void:
	var failures: Array[String] = []
	var catalog := _load_catalog(failures)
	var resolved: Array[Dictionary] = []

	for case in RUNTIME_CASES:
		var entry := _resolved_entry(catalog, str(case["component_id"]))
		if entry.is_empty():
			failures.append("%s 在注册表里查不到" % str(case["component_id"]))
			continue
		var prefab_path := str(entry.get("prefab_path", ""))
		print("--- %s -> %s" % [str(case["component_id"]), prefab_path])
		if prefab_path.contains(RETIRED_VARIANT_DIR):
			failures.append("%s 仍解析到已退役的 %s 变体；几何已并进母版 %s" % [
				str(case["component_id"]), RETIRED_VARIANT_DIR, MASTER_DIR
			])
		var data := await _measure(prefab_path, failures)
		if data.is_empty():
			continue
		resolved.append(data)
		print("    可视包围盒 size=%s 底 y=%.4f" % [str(data["size"]), float(data["base_y"])])
		if (
			absf(float(data["size"].x) - GRID_UNIT_M) > EPS
			or absf(float(data["size"].z) - GRID_UNIT_M) > EPS
		):
			failures.append("%s 可视包围盒 XZ = %.4f x %.4f，期望 %.2f（底板未铺满整格 → 会留 6cm 缝）" % [
				str(case["slug"]), float(data["size"].x), float(data["size"].z), GRID_UNIT_M
			])
		if absf(float(data["base_y"])) > EPS:
			failures.append("%s 底面 Y = %.4f，期望 0.0（底面中心原点）" % [
				str(case["slug"]), float(data["base_y"])
			])
		if absf(float(data["snap"]) + float(case["thickness"])) > EPS:
			failures.append("%s 落位偏移 %.4f 与结构厚度 %.3f 不一致" % [
				str(case["slug"]), float(data["snap"]), float(case["thickness"])
			])

	# 相邻拼装：c01 在 x=-2.5、c02 在 x=+2.5，各按 snap 落到行走面。
	if resolved.size() == 2:
		var a: Dictionary = resolved[0]
		var b: Dictionary = resolved[1]
		var a_right := float(a["x1"]) - GRID_UNIT_M * 0.5
		var b_left := float(b["x0"]) + GRID_UNIT_M * 0.5
		var gap := b_left - a_right
		print("--- 相邻拼装净缝 = %.4f m（c01 右 %.4f / c02 左 %.4f）" % [gap, a_right, b_left])
		if absf(gap) > EPS:
			failures.append("相邻两砖之间仍有 %.4f m 净缝（应为 0）" % gap)

	# 接线不许回退到已退役变体（只认 `res://…` 活引用，注释里提变体名不算）。
	for script_path in CONSUMER_SCRIPTS:
		var text := FileAccess.get_file_as_string(script_path)
		if text.is_empty():
			failures.append("读不到接线脚本：%s" % script_path)
			continue
		var offenders := 0
		for line in text.split("\n"):
			var trimmed := line.strip_edges()
			if not (trimmed.contains("res://") and trimmed.contains(RETIRED_VARIANT_DIR)):
				continue
			offenders += 1
			failures.append("%s 里仍有指向已退役变体的资源引用：%s" % [script_path, trimmed])
		print("--- %s 的 %s 活引用 = %d" % [script_path.get_file(), RETIRED_VARIANT_DIR, offenders])

	# 静态布局里不许烘焙 prefab 元数据快照：快照把版本与尺寸写在父场景里、压过 prefab，
	# 改了母版却不生效（2026-12-02 踩过：12 份布局共 2501 行快照把 4.94/v004 写死）。
	_check_no_baked_snapshots(failures)

	print("")
	if failures.is_empty():
		print("GRID_FLOOR_TILE_SEAMLESS_OK: 母版铺满 5m、相邻净缝 0、接线无变体分支、布局无烘焙快照")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


## 扫远征01 的静态布局：地砖实例上只许出现实例自有属性，
## 出现 `metadata/footprint_m` / `metadata/asset_version` 这类 prefab 事实即视为快照回潮。
func _check_no_baked_snapshots(failures: Array[String]) -> void:
	# expedition_01 本身也是 room_instances 的子目录，去重后再扫（否则同一份文件被数两遍）。
	var dirs: Array[String] = [LAYOUT_DIR_MAIN]
	for sub in DirAccess.get_directories_at(LAYOUT_DIR_ROOMS):
		var path := LAYOUT_DIR_ROOMS + sub + "/"
		if path != LAYOUT_DIR_MAIN and not dirs.has(path):
			dirs.append(path)
	var snapshot_keys := ["metadata/footprint_m", "metadata/asset_version", "metadata/bounds_size_m"]
	var checked := 0
	var offenders := 0
	for dir_path in dirs:
		for file_name in DirAccess.get_files_at(dir_path):
			if not file_name.ends_with(".tscn"):
				continue
			checked += 1
			var lines := FileAccess.get_file_as_string(dir_path + file_name).split("\n")
			var current_is_tile := false
			for line in lines:
				var trimmed := line.strip_edges()
				if trimmed.begins_with("[node "):
					current_is_tile = false
					continue
				if trimmed.begins_with("metadata/authored_component_id"):
					current_is_tile = trimmed.contains("FLOOR-TILE")
					continue
				if not current_is_tile:
					continue
				for key in snapshot_keys:
					if trimmed.begins_with(key):
						offenders += 1
						failures.append("%s 的地砖实例烘焙了 prefab 快照 %s（应删掉、让实例继承 prefab）" % [
							dir_path + file_name, trimmed
						])
						break
	print("--- 静态布局 %d 份，烘焙快照命中 %d" % [checked, offenders])


func _load_catalog(failures: Array[String]) -> Dictionary:
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		failures.append("注册表打不开：%s" % CATALOG_PATH)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		failures.append("注册表不是合法 JSON：%s" % CATALOG_PATH)
		return {}
	return parsed as Dictionary


## 主键或 alias 都能解析，与 DungeonRoom3D._load_shell_component_catalog() 同口径。
func _resolved_entry(catalog: Dictionary, component_id: String) -> Dictionary:
	for value in catalog.get("components", []):
		var entry := value as Dictionary
		if str(entry.get("component_id", "")) == component_id:
			return entry
		for alias in entry.get("aliases", []):
			if str(alias) == component_id:
				return entry
	return {}


## 量一件 prefab 的可视包围盒（只累加 MeshInstance3D，不吃碰撞体）。
func _measure(prefab_path: String, failures: Array[String]) -> Dictionary:
	if not ResourceLoader.exists(prefab_path):
		failures.append("prefab 不存在：%s" % prefab_path)
		return {}
	var packed := load(prefab_path) as PackedScene
	if packed == null:
		failures.append("prefab 无法加载：%s" % prefab_path)
		return {}
	var inst := packed.instantiate() as Node3D
	add_child(inst)
	await get_tree().process_frame
	var bounds := _visual_bounds(inst)
	if bounds.size == Vector3.ZERO:
		failures.append("prefab 没有可视网格：%s" % prefab_path)
		inst.queue_free()
		return {}
	var result := {
		"path": prefab_path,
		"size": bounds.size,
		"base_y": bounds.position.y,
		"x0": bounds.position.x,
		"x1": bounds.end.x,
		"snap": float(inst.get_meta("snap_to_walk_plane_offset_m", 0.0)),
	}
	inst.queue_free()
	return result


func _visual_bounds(root: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for value in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := value as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var chain := Transform3D.IDENTITY
		var cursor: Node = mesh_instance
		while cursor != null and cursor != root:
			var as_node3d := cursor as Node3D
			if as_node3d != null:
				chain = as_node3d.transform * chain
			cursor = cursor.get_parent()
		var box: AABB = chain * mesh_instance.mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds
