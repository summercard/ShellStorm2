extends Node
## 多触发区（`encounter.trigger` 写成数组）专项验证（只读，不写存档）。
##
## 为什么要这条能力：room_03 / room_04 是双入口房，两个方向各需一处位置不同的
## 触发区（room_04 两处相距 28 m，U 形两臂各一段）。单值 schema 只能退化成
## 「盖住整条臂」= 进房即触发，那是改设计而不是实现设计。
##
## 覆盖六件独立的事，任一件红都说明这条改动不能上线：
##   A. 兼容：老的单值 trigger 仍放行，且判定结果不变。
##   B. 正面：数组放行；每区各带 `origin_port_id` 也放行。
##   C. 反面：某区 box 缺入口、入口端口不存在、`origin_port_id` 写在
##      `door_entries` 上 —— 必须报错，不能静默退化。
##   D. **退化守卫**：`trigger` 写成数组后 `_room_has_encounter_trigger()` 仍为真。
##      直接 `as Dictionary` 读数组会静默得空字典 ⇒ 房间永不接敌且不报错，
##      这是本次改动最危险的失败形态，必须有一条会失败的断言盯着。
##   E. 运行时命中：逐区取点，命中区必须返回**正确的 index 与 origin_port_id**。
##   F. 真数据：远征01 整层过真校验器，room_03/04 的两区都在。
##
## 跑法（场景方式，`--script` 不加载 autoload）：
##   godot --headless --path "<项目根>" res://scripts/verify_encounter_trigger_multi.tscn

const LEVEL_ID := "expedition_01"
const VALIDATOR := preload("res://src/map/LevelPlanValidator.gd")
const GENERATOR := preload("res://src/map/FloorPlanGenerator.gd")
const SPEC := preload("res://src/map/EncounterTriggerSpec.gd")

var failures: Array[String] = []


func _ready() -> void:
	print("=== encounter.trigger 多触发区专项验证 ===")
	_test_spec_normalize()
	_test_validator_accepts()
	_test_validator_rejects()
	_test_runtime_hit()
	_test_rotation()
	_test_real_floor()
	_finish()


## ---------------------------------------------------------------- A 归一化

func _test_spec_normalize() -> void:
	if SPEC.normalize(null).size() != 0:
		_fail("normalize(null) 应为空")
	if SPEC.normalize({}).size() != 0:
		_fail("normalize({}) 应为空")
	if SPEC.normalize({"shape": "circle"}).size() != 1:
		_fail("normalize(单个对象) 应为 1 项")
	if SPEC.normalize([{"shape": "circle"}, {}]).size() != 1:
		_fail("normalize(数组) 应剔除空对象，只留 1 项")
	# 单值 / 数组判定口径必须一致，否则「有没有触发区」两处会分叉
	if not SPEC.is_empty([]):
		_fail("空数组应判为空")
	if SPEC.is_empty({"shape": "circle"}):
		_fail("单个对象不应被判为空")
	if SPEC.is_empty([{"shape": "circle"}]):
		_fail("单元素数组不应被判为空")
	print("归一化：4 条断言通过")


## ---------------------------------------------------------------- B 正面

func _test_validator_accepts() -> void:
	# 老的单值写法不能因为这次改动失效
	var single := _base_encounter({"shape": "box", "center_m": [0.0, 8.0], "size_m": [12.0, 9.0]})
	single["remote_spawn_policy"] = "opposite_entry"
	single["spawn_origin_port_id"] = "A"
	_expect_empty(VALIDATOR._validate_triggered_encounter(single, "probe_room", _room_dict()),
		"单值 box 应放行")

	# 双区，每区各带入口：room_03 / room_04 的实际写法
	var pair := _base_encounter([
		{"shape": "box", "center_m": [-7.5, -2.5], "size_m": [5.0, 15.0], "origin_port_id": "A"},
		{"shape": "box", "center_m": [7.5, -2.5], "size_m": [5.0, 15.0], "origin_port_id": "B"},
	])
	pair["remote_spawn_policy"] = "opposite_entry"
	_expect_empty(VALIDATOR._validate_triggered_encounter(pair, "probe_room", _room_dict()),
		"双区 box + 各带 origin 应放行")

	# 双区但入口统一写在 encounter 级：也应放行（回退口径）
	var shared := _base_encounter([
		{"shape": "box", "center_m": [-7.5, -2.5], "size_m": [5.0, 15.0]},
		{"shape": "box", "center_m": [7.5, -2.5], "size_m": [5.0, 15.0]},
	])
	shared["remote_spawn_policy"] = "opposite_entry"
	shared["spawn_origin_port_id"] = "A"
	_expect_empty(VALIDATOR._validate_triggered_encounter(shared, "probe_room", _room_dict()),
		"双区 + encounter 级 origin 应放行")


## ---------------------------------------------------------------- C 反面

func _test_validator_rejects() -> void:
	# 1) 某区 box 既没区级入口、encounter 级也没写 ⇒ 反半区域为空，必须拦
	var no_origin := _base_encounter([
		{"shape": "box", "center_m": [-7.5, -2.5], "size_m": [5.0, 15.0], "origin_port_id": "A"},
		{"shape": "box", "center_m": [7.5, -2.5], "size_m": [5.0, 15.0]},
	])
	no_origin["remote_spawn_policy"] = "opposite_entry"
	_expect_has(VALIDATOR._validate_triggered_encounter(no_origin, "probe_room", _room_dict()),
		"encounter_box_opposite_entry_requires_origin", "第二个区缺入口应报错")

	# 2) 区级入口写了不存在的端口名
	var bad_port := _base_encounter([
		{"shape": "box", "center_m": [-7.5, -2.5], "size_m": [5.0, 15.0], "origin_port_id": "Z"},
	])
	bad_port["remote_spawn_policy"] = "opposite_entry"
	_expect_has(VALIDATOR._validate_triggered_encounter(bad_port, "probe_room", _room_dict()),
		"encounter_trigger_origin_port_missing", "区级入口端口不存在应报错")

	# 3) door_entries 上写 origin_port_id：入口由命中的门决定，写了是"配了不生效"
	var door_origin := _base_encounter({
		"shape": "door_entries", "port_ids": ["A"], "inset_m": 2.0, "depth_m": 3.0,
		"origin_port_id": "A",
	})
	_expect_has(VALIDATOR._validate_triggered_encounter(door_origin, "probe_room", _room_dict()),
		"encounter_trigger_origin_port_on_door_entries", "door_entries 上写 origin 应报错")

	# 4) 空数组 = 没有触发区：不能当成"合法但空"放过去
	var blank := _base_encounter([])
	_expect_has(VALIDATOR._validate_triggered_encounter(blank, "probe_room", _room_dict()),
		"encounter_trigger_missing", "空数组应报缺触发区")

	# 5) 数组里混进非字典元素
	var polluted := _base_encounter([{"shape": "box", "center_m": [0.0, 0.0], "size_m": [5.0, 5.0],
		"origin_port_id": "A"}, "oops"])
	polluted["remote_spawn_policy"] = "opposite_entry"
	# 非字典被剔除后只剩 1 个合法区 ⇒ 仍应放行，但不能因脏元素崩掉
	var polluted_errors := VALIDATOR._validate_triggered_encounter(polluted, "probe_room", _room_dict())
	_expect_empty(polluted_errors, "数组里的非字典元素应被忽略而不是崩溃")


## ---------------------------------------------------------------- D/E 运行时

func _test_runtime_hit() -> void:
	var dungeon := Dungeon3D.new()
	var room := DungeonRoom3D.new()
	# 必须进树：`to_local()` 依赖 global_transform，节点不在树里会退化成 identity，
	# 那样"平移/旋转后仍正确"会假通过（box 专项已踩过这个坑）。
	add_child(room)
	room.custom_dimensions = Vector2(30.0, 40.0)
	room.position = Vector3.ZERO
	room.encounter = {
		"trigger": [
			{"shape": "box", "center_m": [-7.5, -2.5], "size_m": [5.0, 15.0], "origin_port_id": "A"},
			{"shape": "box", "center_m": [7.5, -2.5], "size_m": [5.0, 15.0], "origin_port_id": "B"},
		],
	}

	# 退化守卫：数组形态必须仍被认成"有触发区"
	if not dungeon._room_has_encounter_trigger(room):
		_fail("退化：数组形态的 trigger 被判成「无触发区」（房间将永不接敌且不报错）")

	var cases := [
		{"p": Vector3(-7.5, 0.0, -2.5), "hit": true, "idx": 0, "origin": "A", "why": "西区心"},
		{"p": Vector3(-9.5, 0.0, 4.5), "hit": true, "idx": 0, "origin": "A", "why": "西区近角"},
		{"p": Vector3(7.5, 0.0, -2.5), "hit": true, "idx": 1, "origin": "B", "why": "东区心"},
		{"p": Vector3(9.5, 0.0, 4.5), "hit": true, "idx": 1, "origin": "B", "why": "东区近角"},
		{"p": Vector3(0.0, 0.0, -2.5), "hit": false, "idx": -1, "origin": "", "why": "两区之间的空档（正中间）"},
		{"p": Vector3(-7.5, 0.0, -12.0), "hit": false, "idx": -1, "origin": "", "why": "西区北侧越界 2 m"},
		{"p": Vector3(7.5, 0.0, 12.0), "hit": false, "idx": -1, "origin": "", "why": "东区南侧越界 2 m"},
	]
	for item in cases:
		var hit := dungeon._encounter_trigger_hit(room, item["p"] as Vector3)
		if bool(hit.get("hit", false)) != bool(item["hit"]):
			_fail("命中判定错：%s 期望 %s 实得 %s（%s）" % [
				str(item["p"]), str(item["hit"]), str(hit.get("hit")), str(item["why"])])
			continue
		if not bool(item["hit"]):
			continue
		if int(hit.get("index", -1)) != int(item["idx"]):
			_fail("命中区号错：%s 期望 #%d 实得 #%d（%s）" % [
				str(item["p"]), int(item["idx"]), int(hit.get("index", -1)), str(item["why"])])
		if str(hit.get("origin_port_id", "")) != str(item["origin"]):
			_fail("命中区入口错：%s 期望 %s 实得 %s（%s）" % [
				str(item["p"]), str(item["origin"]), str(hit.get("origin_port_id", "")), str(item["why"])])

	# 入口口径三级优先：命中门 > 区级入口 > encounter 级
	if dungeon._encounter_entry_port_id(room, "B", "A") != "B":
		_fail("入口口径：命中的门必须优先于区级 origin")
	if dungeon._encounter_entry_port_id(room, "", "A") != "A":
		_fail("入口口径：区级 origin 必须优先于 encounter 级")
	room.encounter["spawn_origin_port_id"] = "B"
	if dungeon._encounter_entry_port_id(room, "", "") != "B":
		_fail("入口口径：未给区级 origin 时必须回落到 encounter 级")

	# 单区老数据的行为不能被改（回归）
	room.encounter = {"trigger": {"shape": "box", "center_m": [0.0, 0.0], "size_m": [6.0, 6.0]}}
	var legacy := dungeon._encounter_trigger_hit(room, Vector3(0.0, 0.0, 0.0))
	if not bool(legacy.get("hit", false)) or int(legacy.get("index", -1)) != 0:
		_fail("回归：单值 trigger 的命中区号应为 0")
	print("运行时：%d 个取点 + 4 条入口口径断言通过" % cases.size())
	dungeon.free()
	room.free()



## ---------------------------------------------------------------- G 旋转

## 触发区必须与房一起刚体旋转。
##
## 漏转有两种表现，都不能靠肉眼看出来：
##   · 尺寸交换型（90°/270°）：盒整块超出房间，靠越界校验才拦得住；
##   · 纯翻转型（180°）：尺寸不变、越界校验完全拦不住，触发区**静默落在相反那半边**。
## 后者才是真正的坑，所以这里对 180° 单独断言「旋转后中心必须翻号」。
func _test_rotation() -> void:
	var gen := GENERATOR

	# 180°：中心两个分量都翻号，尺寸不变
	var enc180 := {
		"trigger": [{"shape": "box", "center_m": [-12.5, -10.0], "size_m": [10.0, 10.0],
			"origin_port_id": "A"}],
	}
	var r180 := gen._rotated_encounter_trigger(enc180, 180.0)
	var z180: Dictionary = (r180["trigger"] as Array)[0]
	if not is_equal_approx(float(z180["center_m"][0]), 12.5) \
			or not is_equal_approx(float(z180["center_m"][1]), 10.0):
		_fail("180° 旋转后盒心应翻号，实得 %s" % str(z180["center_m"]))
	if not is_equal_approx(float(z180["size_m"][0]), 10.0):
		_fail("180° 不应交换 size_m 分量，实得 %s" % str(z180["size_m"]))

	# 90°：尺寸交换，中心按 (x,z) -> (z,-x)
	var enc90 := {
		"trigger": [{"shape": "box", "center_m": [-12.75, 4.5], "size_m": [6.0, 19.0],
			"origin_port_id": "A"}],
	}
	var r90 := gen._rotated_encounter_trigger(enc90, 90.0)
	var z90: Dictionary = (r90["trigger"] as Array)[0]
	if not is_equal_approx(float(z90["center_m"][0]), 4.5) \
			or not is_equal_approx(float(z90["center_m"][1]), 12.75):
		_fail("90° 旋转后盒心应为 (z,-x)=(4.5,12.75)，实得 %s" % str(z90["center_m"]))
	if not is_equal_approx(float(z90["size_m"][0]), 19.0) \
			or not is_equal_approx(float(z90["size_m"][1]), 6.0):
		_fail("90° 应交换 size_m 分量，实得 %s" % str(z90["size_m"]))

	# door_entries 不参与旋转（入口由命中的门现算）
	var door := {"trigger": {"shape": "door_entries", "port_ids": ["A"], "inset_m": 2.0,
		"depth_m": 3.0}}
	var rdoor := gen._rotated_encounter_trigger(door, 90.0)
	if not (rdoor["trigger"] as Dictionary).has("port_ids"):
		_fail("door_entries 触发区被旋转逻辑弄丢了 port_ids")

	# band 的 axis 在 90° 下要换轴
	var band := {"trigger": {"shape": "band", "axis": "x", "thickness_m": 6.0}}
	var rband := gen._rotated_encounter_trigger(band, 90.0)
	if str((rband["trigger"] as Dictionary).get("axis", "")) != "z":
		_fail("90° 后 band.axis 应从 x 变 z，实得 %s" % str((rband["trigger"] as Dictionary).get("axis", "")))

	# 单对象形态不能被悄悄改成数组（会改变数据作者的写法预期）
	if not (rdoor["trigger"] is Dictionary):
		_fail("单对象 trigger 旋转后应仍是对象，不是数组")

	# 0° 必须原样返回（不复制、不改）
	var zero := {"trigger": {"shape": "circle", "radius_m": 6.0}}
	if gen._rotated_encounter_trigger(zero, 0.0) != zero:
		_fail("0° 旋转不应改动 encounter")

	print("旋转：6 条断言通过")


## ---------------------------------------------------------------- F 真数据

func _test_real_floor() -> void:
	var generated := GENERATOR.generate_from_level_plan(LEVEL_ID, 0, 20261204, 0)
	if generated.is_empty():
		_fail("generate_from_level_plan 返回空")
		return
	for error_value in generated.get("validation_errors", []) as Array:
		_fail("validator: %s" % str(error_value))
	print("plan: valid=%s fallback=%s rooms=%d" % [
		str(generated.get("valid", false)), str(generated.get("used_fallback", false)),
		(generated.get("rooms", []) as Array).size()])

	for key in ["room_03", "room_04", "room_06", "room_09"]:
		var room: Dictionary = {}
		for value in generated.get("rooms", []) as Array:
			if str((value as Dictionary).get("key", "")) == key:
				room = value as Dictionary
				break
		if room.is_empty():
			_fail("找不到 %s" % key)
			continue
		var entries := SPEC.normalize((room.get("encounter", {}) as Dictionary).get("trigger", null))
		print("  %s trigger 区数 = %d" % [key, entries.size()])
		if entries.size() != 2:
			_fail("%s 应为 2 个触发区，实际 %d" % [key, entries.size()])
		for i in entries.size():
			var e: Dictionary = entries[i]
			if str(e.get("shape", "")) != "box":
				_fail("%s[%d] 形状应为 box，实际 %s" % [key, i, str(e.get("shape", ""))])
			if SPEC.origin_port_id(e).is_empty():
				_fail("%s[%d] 缺 origin_port_id（反半区会空）" % [key, i])

	# room_05：桥心 8 个盒必须**左右交错**（业主批注「中间刷新交错开」）。
	# 判据按实际数据算，不数注释：沿线相邻两盒的 x 必须异号。
	var r5: Dictionary = {}
	for value in generated.get("rooms", []) as Array:
		if str((value as Dictionary).get("key", "")) == "room_05":
			r5 = value as Dictionary
			break
	if r5.is_empty():
		_fail("找不到 room_05")
		return
	var line: Array = []
	for value in r5.get("spawn_placements", []) as Array:
		var pl := value as Dictionary
		var c: Array = pl.get("center_m", [])
		if c.size() < 2:
			continue
		# 桥心盒：4×4 覆盖 + 在竖轴中段（|z| < 20）
		if not pl.has("size_m") or absf(float(c[1])) >= 20.0:
			continue
		line.append(Vector2(float(c[0]), float(c[1])))
	line.sort_custom(func(a, b): return a.y < b.y)
	print("  room_05 桥心盒 %d 个：%s" % [line.size(), str(line)])
	if line.size() != 8:
		_fail("room_05 桥心盒应为 8 个，实际 %d" % line.size())
	var side_px := 0
	for i in range(1, line.size()):
		var prev_sign := signf((line[i - 1] as Vector2).x)
		var cur_sign := signf((line[i] as Vector2).x)
		if prev_sign == 0.0 or cur_sign == 0.0:
			_fail("room_05 桥心第 %d 个盒正落在中线上（未交错）" % i)
		elif is_equal_approx(prev_sign, cur_sign):
			side_px += 1
			_fail("room_05 桥心相邻两盒同侧（%s → %s），未交错" % [
				str(line[i - 1]), str(line[i])])
	if side_px == 0 and line.size() == 8:
		print("  桥心交错：8 盒左右交替，无同侧相邻")

	# room_05 靠门四盒：必须离门 ≥ 一格（5 m）以上，不能贴门
	var door_boxes := 0
	for value in r5.get("spawn_placements", []) as Array:
		var pl := value as Dictionary
		var c: Array = pl.get("center_m", [])
		if c.size() < 2 or pl.has("size_m"):
			continue
		if absf(float(c[1])) < 12.0:
			continue
		door_boxes += 1
		if absf(float(c[1])) < 15.0:
			_fail("room_05 靠门盒 z=%.1f 仍贴门（应 ≥15，即离门一格以上）" % float(c[1]))
	print("  靠门盒 %d 个，均已内缩" % door_boxes)


## ---------------------------------------------------------------- 工具

func _base_encounter(trigger: Variant) -> Dictionary:
	return {
		"trigger": trigger,
		"duration_sec": 40.0,
		"start_delay_sec": 2.0,
		"stage_advance": "clear",
		"stages": [{"monsters": [{"type": "melee_chaser", "count": 3}]}],
	}


func _room_dict() -> Dictionary:
	return {
		"geometry_authoritative": true,
		"size": Vector2(30.0, 40.0),
		"size_m": [30.0, 40.0],
		"connection_ports": [
			{"port_id": "A", "position_m": [-15.0, -2.5], "outward": [-1.0, 0.0]},
			{"port_id": "B", "position_m": [15.0, -2.5], "outward": [1.0, 0.0]},
		],
	}


func _expect_empty(errors: Array, why: String) -> void:
	if errors.is_empty():
		return
	_fail("%s，却被拒：%s" % [why, str(errors)])


func _expect_has(errors: Array, code: String, why: String) -> void:
	for value in errors:
		if str(value).begins_with(code):
			return
	_fail("%s，但没有出现 %s（实得 %s）" % [why, code, str(errors)])


func _fail(message: String) -> void:
	failures.append(message)
	printerr("FAIL  %s" % message)


func _finish() -> void:
	print("")
	if failures.is_empty():
		print("ENCOUNTER_TRIGGER_MULTI_PASS")
		get_tree().quit(0)
	else:
		print("ENCOUNTER_TRIGGER_MULTI_FAIL %d 项" % failures.size())
		get_tree().quit(1)
