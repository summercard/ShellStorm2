extends Node
## 矩形触发盒（`trigger.shape="box"`）专项验证（只读，不写存档）。
##
## 覆盖三件独立的事，任一件红都说明这条能力不能上线：
##   A. 校验器正面：合法 box 放行，且 box + opposite_entry + origin 放行。
##   B. 校验器反面：混用别的形状的键、边长越界、盒出界、opposite_entry 缺 origin
##      —— 必须**报错**而不是静默退化成默认圆（那是"配了没生效"的伪装）。
##   C. 运行时判定真身：直接调 `Dungeon3D._room_encounter_trigger_contains()`，
##      在盒内 / 盒外 / 边界外各取点。复刻判定写探针等于没测。
##   D. 入口口径真身：`Dungeon3D._encounter_entry_port_id()` —— box 模式下
##      `opposite_entry` 靠它把 spawn_origin_port_id 顶成入口；删了会静默不出怪。
##
## 跑法（场景方式，`--script` 不加载 autoload）：
##   godot --headless --path "<项目根>" res://scripts/verify_encounter_trigger_box.tscn

const VALIDATOR := preload("res://src/map/LevelPlanValidator.gd")

var failures: Array[String] = []


func _ready() -> void:
	print("=== encounter.trigger shape=box 专项验证 ===")
	_test_validator_accepts()
	_test_validator_rejects()
	_test_runtime_contains()
	_test_entry_port()
	_finish()


## ---------------------------------------------------------------- A 正面

func _test_validator_accepts() -> void:
	var enc := _base_encounter({"shape": "box", "center_m": [0.0, 8.0], "size_m": [12.0, 9.0]})
	var errors := VALIDATOR._validate_triggered_encounter(enc, "probe_room", _room_dict())
	_expect_empty(errors, "合法 box 应放行")

	# box + opposite_entry：必须允许，但要求显式写 spawn_origin_port_id
	var remote := _base_encounter({"shape": "box", "center_m": [0.0, 8.0], "size_m": [12.0, 9.0]})
	remote["remote_spawn_policy"] = "opposite_entry"
	remote["spawn_origin_port_id"] = "A"
	errors = VALIDATOR._validate_triggered_encounter(remote, "probe_room", _room_dict())
	_expect_empty(errors, "box + opposite_entry + origin 应放行")

	# 盒贴在房角内、刚好压边：允许（判据是"不越界"，不是"留余量"）
	var edge := _base_encounter({"shape": "box", "center_m": [17.0, 15.0], "size_m": [10.0, 10.0]})
	errors = VALIDATOR._validate_triggered_encounter(edge, "probe_room", _room_dict())
	_expect_empty(errors, "盒刚好压到墙内沿应放行")


## ---------------------------------------------------------------- B 反面

func _test_validator_rejects() -> void:
	# 1) 混用 circle / band / door_entries 的专用键
	for bad_key in ["offset_m", "radius_m", "axis", "thickness_m"]:
		var enc := _base_encounter({"shape": "box", "center_m": [0.0, 0.0], "size_m": [10.0, 10.0]})
		(enc["trigger"] as Dictionary)[bad_key] = [0.0, 0.0] if bad_key == "offset_m" else 6.0
		var errors := VALIDATOR._validate_triggered_encounter(enc, "probe_room", _room_dict())
		_expect_has(errors, "encounter_trigger_foreign_key_on_box", "box 上写 %s 应报错" % bad_key)

	# 2) 边长越界（下界 1、上界 60）
	for bad_size in [[0.5, 8.0], [8.0, 61.0]]:
		var enc := _base_encounter({"shape": "box", "center_m": [0.0, 0.0], "size_m": bad_size})
		var errors := VALIDATOR._validate_triggered_encounter(enc, "probe_room", _room_dict())
		_expect_has(errors, "encounter_trigger_box_size_invalid", "边长 %s 应报错" % str(bad_size))

	# 3) 尺寸不是两个数
	for bad_size in [[8.0], [8.0, 8.0, 8.0]]:
		var enc := _base_encounter({"shape": "box", "center_m": [0.0, 0.0], "size_m": bad_size})
		var errors := VALIDATOR._validate_triggered_encounter(enc, "probe_room", _room_dict())
		_expect_has(errors, "encounter_trigger_box_size_invalid", "边长元数 %d 应报错" % (bad_size as Array).size())

	# 4) 缺 center_m
	var no_center := _base_encounter({"shape": "box", "size_m": [10.0, 10.0]})
	_expect_has(VALIDATOR._validate_triggered_encounter(no_center, "probe_room", _room_dict()),
		"encounter_trigger_box_center_invalid", "缺 center_m 应报错")

	# 5) 盒出界（房 45×40，中心 20/20 + 半宽 6 ⇒ x 到 26 > 22.5）
	var outside := _base_encounter({"shape": "box", "center_m": [20.0, 0.0], "size_m": [12.0, 12.0]})
	_expect_has(VALIDATOR._validate_triggered_encounter(outside, "probe_room", _room_dict()),
		"encounter_trigger_box_outside_room", "盒出界应报错")

	# 6) opposite_entry 缺 origin：运行时域会空 ⇒ 必须静态拦住
	var no_origin := _base_encounter({"shape": "box", "center_m": [0.0, 0.0], "size_m": [10.0, 10.0]})
	no_origin["remote_spawn_policy"] = "opposite_entry"
	_expect_has(VALIDATOR._validate_triggered_encounter(no_origin, "probe_room", _room_dict()),
		"encounter_box_opposite_entry_requires_origin", "box + opposite_entry 缺 origin 应报错")

	# 7) circle 仍不准用 opposite_entry（放宽只给了 box）
	var circle_remote := _base_encounter({"shape": "circle", "radius_m": 6.0})
	circle_remote["remote_spawn_policy"] = "opposite_entry"
	circle_remote["spawn_origin_port_id"] = "A"
	_expect_has(VALIDATOR._validate_triggered_encounter(circle_remote, "probe_room", _room_dict()),
		"encounter_opposite_entry_requires_door_or_box", "circle + opposite_entry 应仍报错")

	# 8) 反向：盒专用键写到别的形状上必须报错，否则「写了 center_m 却没生效」
	var circle_with_box := _base_encounter({"shape": "circle", "radius_m": 6.0, "center_m": [0.0, 0.0]})
	_expect_has(VALIDATOR._validate_triggered_encounter(circle_with_box, "probe_room", _room_dict()),
		"encounter_trigger_box_key_on_circle", "circle 上写 center_m 应报错")
	var band_with_box := _base_encounter({"shape": "band", "axis": "x", "thickness_m": 6.0, "size_m": [8.0, 8.0]})
	_expect_has(VALIDATOR._validate_triggered_encounter(band_with_box, "probe_room", _room_dict()),
		"encounter_trigger_box_key_on_band", "band 上写 size_m 应报错")
	var door_with_box := _base_encounter({
		"shape": "door_entries", "port_ids": ["A"], "inset_m": 2.0, "depth_m": 3.0,
		"center_m": [0.0, 0.0],
	})
	_expect_has(VALIDATOR._validate_triggered_encounter(door_with_box, "probe_room", _room_dict()),
		"encounter_trigger_foreign_key_on_door_entries", "door_entries 上写 center_m 应报错")


## ---------------------------------------------------------------- C 运行时判定

func _test_runtime_contains() -> void:
	var dungeon := Dungeon3D.new()
	var room := DungeonRoom3D.new()
	# 必须进树：`to_local()` 依赖 global_transform，节点不在树里会 push_error 并
	# 退化成 identity —— 那样"平移/旋转后仍正确"这条会假通过（实测踩过）。
	add_child(room)
	room.custom_dimensions = Vector2(40.0, 30.0)
	room.position = Vector3.ZERO
	room.encounter = {
		"trigger": {"shape": "box", "center_m": [0.0, 8.0], "size_m": [12.0, 9.0]},
	}
	var cases := [
		{"p": Vector3(0.0, 0.0, 8.0), "want": true, "why": "盒心"},
		{"p": Vector3(5.9, 0.0, 8.0), "want": true, "why": "x 方向差 0.1 m 到边（内）"},
		{"p": Vector3(0.0, 0.0, 12.4), "want": true, "why": "z 方向差 0.1 m 到边（内）"},
		{"p": Vector3(6.1, 0.0, 8.0), "want": false, "why": "x 越界 0.1 m"},
		{"p": Vector3(0.0, 0.0, 12.6), "want": false, "why": "z 越界 0.1 m"},
		{"p": Vector3(0.0, 0.0, -8.0), "want": false, "why": "房心另一侧（盒在 z=+8）"},
	]
	for item in cases:
		var got := dungeon._room_encounter_trigger_contains(room, item["p"] as Vector3)
		if got != bool(item["want"]):
			_fail("box 判定错：%s 期望 %s 实得 %s（%s）" % [
				str(item["p"]), str(item["want"]), str(got), str(item["why"])])

	# 房间整体平移 + 旋转后仍然正确（证明走的是局部坐标，不是世界坐标）
	dungeon.free()
	room.free()
	var moved := DungeonRoom3D.new()
	add_child(moved)
	moved.custom_dimensions = Vector2(40.0, 30.0)
	moved.position = Vector3(120.0, 0.0, -60.0)
	moved.rotation.y = PI * 0.5
	moved.encounter = {
		"trigger": {"shape": "box", "center_m": [0.0, 8.0], "size_m": [12.0, 9.0]},
	}
	var host := Dungeon3D.new()
	var local_hit := Vector3(0.0, 0.0, 8.0)
	var world_hit := moved.to_global(local_hit)
	if not host._room_encounter_trigger_contains(moved, world_hit):
		_fail("盒判定未按房间局部坐标：平移+旋转后盒心命不中")
	var outside_local := Vector3(0.0, 0.0, 8.0 + 6.0)
	if host._room_encounter_trigger_contains(moved, moved.to_global(outside_local)):
		_fail("盒判定未按房间局部坐标：旋转后仍把盒外点算作命中")
	host.free()
	moved.free()
	print("运行时判定：%d 个取点全部符合" % cases.size())


## ---------------------------------------------------------------- D 入口口径

func _test_entry_port() -> void:
	var dungeon := Dungeon3D.new()
	var room := DungeonRoom3D.new()
	room.encounter = {"spawn_origin_port_id": "A"}
	if dungeon._encounter_entry_port_id(room, "B") != "B":
		_fail("入口口径：已命中门应优先于 spawn_origin_port_id")
	if dungeon._encounter_entry_port_id(room, "") != "A":
		_fail("入口口径：box 未命中门时必须回落到 spawn_origin_port_id")
	room.encounter = {}
	if dungeon._encounter_entry_port_id(room, "") != "":
		_fail("入口口径：未声明 origin 时应为空串，不能瞎编")
	print("入口口径：3 条断言通过")
	dungeon.free()
	room.free()


## ---------------------------------------------------------------- 工具

func _base_encounter(trigger: Dictionary) -> Dictionary:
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
		"size": Vector2(45.0, 40.0),
		"size_m": [45.0, 40.0],
		"connection_ports": [
			{"port_id": "A", "position_m": [-22.5, -12.5], "outward": [-1.0, 0.0]},
			{"port_id": "B", "position_m": [15.0, 20.0], "outward": [0.0, 1.0]},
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
		print("ENCOUNTER_TRIGGER_BOX_PASS")
		get_tree().quit(0)
	else:
		print("ENCOUNTER_TRIGGER_BOX_FAIL %d 项" % failures.size())
		get_tree().quit(1)
