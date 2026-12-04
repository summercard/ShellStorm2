extends Node
## 远征关卡01 · room_01 刷怪编成验证（只读，不写存档）。
##
## 为什么单独一个探针：这次改动只动了 `floors/floor_00.json` 里 room_01 的
## `spawn_placements`（3 个盒位下移/左移、新增 1 个 3 只盒）。风险点有两个，
## 必须在**真数据 + 真校验器**上确认，不能靠读 JSON 目测：
##   ① `LevelPlanValidator` 对 `spawn_placements` / 索引越界 / 覆盖字段有硬校验，
##      新增第 5 个盒后 `encounter.stages[].boxes` 必须同步含下标 4；
##   ② 盒子容量 —— 3×3 m 的 `box_corner_ambush` 在 `SPAWN_CLEARANCE_M=1.15`
##      下能排几只，决定了「×3」会不会被裁成 2 只（容量不足时运行时会补
##      `Vector3.INF`，整波被判无落点）。
##
## 跑法（**场景方式**，`--script` 模式不加载 autoload）：
##   godot --headless --path "<项目根>" res://scripts/verify_exp01_room01_spawn.tscn

const LEVEL_ID := "expedition_01"
const LOADER := preload("res://src/map/LevelPlanLoader.gd")
const GENERATOR := preload("res://src/map/FloorPlanGenerator.gd")
const VALIDATOR := preload("res://src/map/LevelPlanValidator.gd")

var failures: Array[String] = []


func _ready() -> void:
	print("=== expedition_01 · room_01 刷怪编成验证 ===")

	var floor := LOADER.normalize_floor(LEVEL_ID, 0)
	if floor.is_empty():
		_fail("floor_00.json 归一化为空")
		_finish()
		return
	for schema_error in floor.get("errors", []):
		_fail("schema: %s" % str(schema_error))

	var room: Dictionary = {}
	for value in floor.get("rooms", []) as Array:
		if str((value as Dictionary).get("key", "")) == "room_01":
			room = value as Dictionary
			break
	if room.is_empty():
		_fail("找不到 room_01")
		_finish()
		return

	var placements: Array = room.get("spawn_placements", [])
	print("room_01 spawn_placements: %d 个" % placements.size())
	if placements.size() != 5:
		_fail("盒位数应为 5（原 4 + 新增 1），实际 %d" % placements.size())

	var total := 0
	for i in placements.size():
		var pl := placements[i] as Dictionary
		var center: Array = pl.get("center_m", [])
		var override: Array = pl.get("spawn_overrides", [])
		var count := 0
		var kind := "?"
		if not override.is_empty():
			var e := override[0] as Dictionary
			count = int(e.get("count", 0))
			kind = str(e.get("type", "?"))
		else:
			# 未覆盖 ⇒ 走盒子资产（box_corner_ambush：近战×2）
			count = 2
			kind = "box_corner_ambush"
		total += count
		print("  #%d  center=(%6.2f,%6.2f)  size=%s  %s ×%d  %s" % [
			i, float(center[0]), float(center[1]),
			str(pl.get("size_m", "默认")), kind, count,
			"覆盖" if not override.is_empty() else "盒内清单",
		])
	print("room_01 宣称总量: %d 只" % total)
	if total != 11:
		_fail("宣称总量应为 11（4 个×2 + 1 个×3），实际 %d" % total)

	# 新增的第 5 个盒必须被调用层点到，否则摆了不出怪
	var stages: Array = (room.get("encounter", {}) as Dictionary).get("stages", [])
	var pointed: Array = []
	for stage_value in stages:
		for idx in ((stage_value as Dictionary).get("boxes", []) as Array):
			pointed.append(int(idx))
	print("encounter.stages[].boxes = %s" % str(pointed))
	for i in placements.size():
		if not pointed.has(i):
			_fail("盒 #%d 未被 encounter.stages 调用（摆了不出怪）" % i)

	# 用真校验器跑一遍整层（把 floor_00 作为该层设计源喂进去）
	var generated := GENERATOR.generate_from_level_plan(LEVEL_ID, 0, 20261204, 0)
	if generated.is_empty():
		_fail("generate_from_level_plan 返回空")
		_finish()
		return
	print("plan: valid=%s fallback=%s rooms=%d" % [
		str(generated.get("valid", false)), str(generated.get("used_fallback", false)),
		(generated.get("rooms", []) as Array).size()])
	for error_value in generated.get("validation_errors", []) as Array:
		_fail("validator: %s" % str(error_value))

	# 容量口径（按引擎真实的采样规则算，不用拍脑袋的面积估算）：
	# `DungeonRoom3D.static_box_candidates` 用 1 m 步长在盒内撒点，列/行数 =
	# floor(半宽 / 1.0)；相邻点间距 = 2 m。`preplaced_points_in_box` 要求两两间距
	# ≥ max(0.9*2+0.1, box.min_spacing_m) = 1.7 m。
	# 2 m ≥ 1.7 ⇒ 相邻格点可共存；3×3 盒半宽 1.5 ⇒ 列数 1 ⇒ 3×3=9 个格点，
	# 四角互距 2.0/2.83 也 ≥ 1.7 ⇒ 容量 ≥ 4 只。
	const SAMPLE_STEP := 1.0
	const BODY_SPACING := 1.7
	for i in placements.size():
		var pl := placements[i] as Dictionary
		var size: Array = pl.get("size_m", [3.0, 3.0])
		var half := Vector2(float(size[0]), float(size[1])) * 0.5
		var cols := int(floor(half.x / SAMPLE_STEP))
		var rows := int(floor(half.y / SAMPLE_STEP))
		var lattice := (cols * 2 + 1) * (rows * 2 + 1)
		var need := 2
		var override: Array = pl.get("spawn_overrides", [])
		if not override.is_empty():
			need = int((override[0] as Dictionary).get("count", 2))
		if cols < 1 or rows < 1:
			_fail("盒 #%d 面 %.1f×%.1f m 在半宽上取不到 1 m 格点，容量不可保证" % [
				i, float(size[0]), float(size[1])])
		elif lattice < need:
			_fail("盒 #%d 格点 %d 个 < 需要 %d 只" % [i, lattice, need])
	print("盒容量自检通过（格点间距 %.1f m ≥ 净距 %.1f m）" % [
		SAMPLE_STEP * 2.0, BODY_SPACING])

	_finish()


func _fail(message: String) -> void:
	failures.append(message)
	printerr("FAIL  %s" % message)


func _finish() -> void:
	print("")
	if failures.is_empty():
		print("EXP01_ROOM01_SPAWN_PASS")
		get_tree().quit(0)
	else:
		print("EXP01_ROOM01_SPAWN_FAIL %d 项" % failures.size())
		get_tree().quit(1)
