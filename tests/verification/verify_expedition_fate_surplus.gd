extends Node3D
## 验收：远征「编成外增援」——手调编成不补怪，卡片价格与抽牌逻辑不变。
##
## 业主口径 2026-10-18：「可以加怪，但是不要影响卡片价格和本身逻辑」。
## 本门禁把两件事同时钉住：
##   ① 手调房按关卡设计验收，普通房单独检查 25% 增援；
##   ② 参考收益 / 逐门价表在开关前后**完全相同**（否则加怪会同步抬高卡价，等于白干）。
##
## 关键机制：增援在 `_commit_room_waves` 里并入第一波，**不写回关卡计划**，
## 所以 `FateEconomyService.configure_from_runtime` 看不见它。

const SCENE := preload("res://scenes/ExpeditionLevel01_3D.tscn")
const SEED_VALUE := 77100118
const POLICY = preload("res://data/level_plans/expedition_surplus.tres")

var failures: Array[String] = []
var checks := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("FAIL: ", label)


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	for item in [[0, 0], [1, 1], [6, 2], [8, 2], [100, 8]]:
		_check(POLICY.deficit("ordinary", "COMBAT", false, item[0]) == item[1], "比例边界 %s" % item[0])
	for kind in ["BOSS", "EXTRACTION", "SAFE_ROOM", "STAIR_LOBBY", "START"]:
		_check(POLICY.deficit("room_01", kind, false, 8) == 0, "非增援房型 " + kind)
	_check(POLICY.deficit("room_01", "COMBAT", true, 11) == 0, "手调房优先于固定总量")
	_check(POLICY.deficit("room_01", "COMBAT", false, 11) == 4, "普通首房补齐")
	_check(POLICY.deficit("room_02", "SCAVENGE", false, 10) == 2, "普通次房补齐")
	_check(POLICY.deficit("room_02", "SCAVENGE", false, 14) == 0, "超额不扣减")
	var off := await _probe_room(false)
	var on := await _probe_room(true)
	var on_again := await _probe_room(true)

	# ① 开关默认必须是开的（生产口径），这里用实例默认值验证。
	var probe := SCENE.instantiate() as TowerDescent3D
	_check(bool(probe.expedition_surplus_enabled), "增援默认未开启")
	probe.free()

	# ② 正式预置房按手调编成验收，不用旧的 15 / 12 补怪目标覆盖。
	for room_id in ["room_01", "room_02"]:
		var base: int = int(off["alive"].get(room_id, -1))
		var plus: int = int(on["alive"].get(room_id, -1))
		var allowed := [11] if room_id == "room_01" else [9, 10]
		_check(base in allowed and plus == base, "%s 手调编成异常 base=%d plus=%d" % [room_id, base, plus])

	# ③ Boss 房不加：前后完全一致
	var boss_base: int = int(off["alive"].get("boss", -1))
	var boss_plus: int = int(on["alive"].get("boss", -1))
	print("ROOM boss base=%d plus=%d" % [boss_base, boss_plus])
	_check(boss_base > 0 and boss_plus == boss_base, "Boss 房被加了增援（%d -> %d）" % [boss_base, boss_plus])

	# ④ 卡价与参考收益一字不变
	_check(
		JSON.stringify(off["segments"]) == JSON.stringify(on["segments"]),
		"增援改变了参考收益：%s vs %s" % [JSON.stringify(off["segments"]), JSON.stringify(on["segments"])]
	)
	_check(
		JSON.stringify(off["prices"]) == JSON.stringify(on["prices"]),
		"增援改变了逐门价表"
	)
	print("SEGMENTS_ON=", JSON.stringify(on["segments"]))
	print("PRICE_TABLE_ON=", JSON.stringify(on["prices"]))

	# ⑤ 可复现：同种子两次开启，敌人数与价表完全一致
	_check(
		JSON.stringify(on["alive"]) == JSON.stringify(on_again["alive"]),
		"同种子两次增援结果不同，随机流未隔离：%s vs %s" % [JSON.stringify(on["alive"]), JSON.stringify(on_again["alive"])]
	)
	_check(
		JSON.stringify(on["prices"]) == JSON.stringify(on_again["prices"]),
		"同种子两次价表不同"
	)

	print("EXPEDITION_FATE_SURPLUS_%s checks=%d failures=%d" % [
		"OK" if failures.is_empty() else "FAILED", checks, failures.size()
	])
	get_tree().quit(0 if failures.is_empty() else 1)


## 起一个远征实例，按开关跑 room_01 / room_02 / boss 的第一波，回收数据。
func _probe_room(enabled: bool) -> Dictionary:
	var dungeon := SCENE.instantiate() as TowerDescent3D
	dungeon.test_mode = true
	dungeon.run_seed_override = SEED_VALUE
	dungeon.expedition_surplus_enabled = enabled
	add_child(dungeon)
	for i in range(6):
		await get_tree().process_frame
	var ordinary := DungeonRoom3D.new()
	ordinary.room_type = "COMBAT"
	ordinary.room_id = "surplus_probe"
	ordinary.spawn_boxes_only = false
	_check(dungeon._expedition_surplus_deficit(ordinary, 8) == (2 if enabled else 0), "普通战斗房增援比例错误")
	ordinary.free()
	var economy: RefCounted = dungeon.get("_fate_economy")
	var snapshot: Dictionary = economy.get_snapshot()
	var alive: Dictionary = {}
	var types: Dictionary = {}
	var rooms: Dictionary = dungeon.get("_room_by_id")
	for room_id in ["room_01", "room_02", "boss"]:
		var room: DungeonRoom3D = rooms.get(room_id)
		if room == null:
			continue
		types[room_id] = str(room.room_type)
		if room_id == "boss":
			dungeon.player.global_position = room.global_position + Vector3.UP * 0.1
		else:
			var previous_id := "start" if room_id == "room_01" else "room_01"
			var door := room.get_door_node_towards(previous_id)
			var previous := rooms.get(previous_id) as DungeonRoom3D
			if door == null and previous != null:
				door = previous.get_door_node_towards(room.room_id)
			_check(door != null, "%s 缺少入口" % room_id)
			if door == null:
				continue
			dungeon.player.global_position = door.global_position.move_toward(room.global_position, 1.0)
		dungeon.force_enter_room_for_test(room_id)
		for i in range(4):
			await get_tree().process_frame
		alive[room_id] = int((dungeon.get("_alive_by_room") as Dictionary).get(room_id, -1))
	var result := {
		"alive": alive,
		"types": types,
		"segments": snapshot.get("segment_income_expected", []),
		"prices": snapshot.get("door_price_table", []),
	}
	dungeon.queue_free()
	for i in range(3):
		await get_tree().process_frame
	return result
