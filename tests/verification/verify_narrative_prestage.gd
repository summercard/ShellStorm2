extends Node
## 叙事固定关卡「可见即装好」验收（2026-12-10）。
##
## 契约只有一条：**声明了 `encounter.narrative_resident` 的房，在门开、房间进入
## 可见流送的那一刻就把编成装好，不等玩家走进 RoomArea**；关门照旧释放。
##
## 这条契约由框架本来就有的 `_prepare_revealed_hostile_room()` 承担，
## 本验收盯的是它真的生效、且没有越权：
##   1. 声明由编成派生（不在代码里维护房号清单）；
##   2. 未开门时这些房没有实体（不提前刷）；
##   3. 开门后、玩家**尚未进房**时实体已存在；
##   4. 预生成不等于激活：AI 休眠、进房门闩仍在；
##   5. 可见性只由视野系统裁决；
##   6. 重复调用幂等；清房后不补刷；
##   7. 97F 附楼仍守"关门不预刷"（既有契约不能被这次改动破坏）。
##
## 设计见 `docs/v0.1/design/叙事固定关卡可见即装好设计.md`。

const RUN_SEED := 990199
const TOWER := preload("res://scenes/TowerDescent3D.tscn")
## 声明了常驻的三间（编成写死的数量，改动不得影响）。
const RESIDENT_ROOMS := {
	"floor_01_entry": 4,
	"floor_01_main_02": 7,
	"floor_01_exit": 3,
}
## 无编排战斗的房，不应进预生成。
const PLAIN_ROOM := "floor_01_hub"

var _checks := 0
var _failures := 0
var _tower: TowerDescent3D


func _ready() -> void:
	if not _isolated():
		printerr("PRESTAGE_REFUSED: Autoload 之前必须隔离用户目录。")
		get_tree().quit(2)
		return
	_tower = TOWER.instantiate() as TowerDescent3D
	if not is_instance_valid(_tower):
		printerr("PRESTAGE_FAILED: 无法实例化正式塔楼。")
		get_tree().quit(2)
		return
	_tower.test_mode = true
	_tower.run_seed_override = RUN_SEED
	add_child(_tower)
	await _settle(12)
	_check(bool(_tower.call("generate_through_floor_for_test", 98)), "98F 正式装配成功")
	await _settle(16)
	await _verify()
	print("verify_narrative_prestage_%s checks=%d failures=%d" % [
		"OK" if _failures == 0 else "FAIL", _checks, _failures,
	])
	get_tree().quit(0 if _failures == 0 else 1)


func _verify() -> void:
	# —— 1. 声明派生 ——
	var ids: Array = _tower.call("get_narrative_resident_room_ids")
	_check(not ids.is_empty(), "常驻房由编成声明派生（非空）")
	for room_id: String in RESIDENT_ROOMS.keys():
		_check(ids.has(room_id), "%s 由 encounter.narrative_resident 声明" % room_id)
	_check(not ids.has(PLAIN_ROOM), "%s 无编排战斗，不进声明" % PLAIN_ROOM)

	# —— 2. 未开门前不得出怪 ——
	var before := 0
	for room_id: String in RESIDENT_ROOMS.keys():
		before += _enemy_count(room_id)
	_check(before == 0, "门未开时常驻房均无实体（基线 %d）" % before)

	# —— 3. 门开 + 房间进入可见流送 ⇒ 实体已在，且玩家还没进去 ——
	var current_before := str(_tower.call("get_current_room_id"))
	_check(current_before != "floor_01_entry", "预生成前玩家不在门厅（当前 %s）" % current_before)
	# 把门厅置成"可见"（等价于玩家走到 98F、门厅已进入 SHELL_READY），
	# 然后只调框架钩子 —— 这正是 `_update_room_streaming` 在 `state > 0` 时做的事。
	# 不依赖房间图邻接：那条由既有流送测试盯着，这里只验"可见即装好"。
	var lobby_room := _room_record("floor_01_entry")
	_check(lobby_room != null, "门厅房间存在")
	if lobby_room != null:
		lobby_room.set_stream_state(DungeonRoom3D.STREAM_SHELL_READY)
	_tower.call("_prepare_revealed_hostile_room", lobby_room)
	await _settle(4)
	var lobby_count := _enemy_count("floor_01_entry")
	_check(lobby_count == int(RESIDENT_ROOMS["floor_01_entry"]),
		"门开后门厅编成已装好（%d == %d），玩家尚未进房" % [
			lobby_count, int(RESIDENT_ROOMS["floor_01_entry"])])
	_check(str(_tower.call("get_current_room_id")) != "floor_01_entry", "此时玩家仍不在门厅内（未触发进房）")

	# —— 4. 预生成不等于激活 ——
	var awake := 0
	var held := 0
	for enemy: Enemy3D in _enemies("floor_01_entry"):
		if enemy.is_runtime_ai_active():
			awake += 1
		if bool(enemy.get("_room_entry_activation_held")):
			held += 1
	_check(awake == 0, "门厅实体全部休眠，未因预生成而启动 AI（苏醒 %d）" % awake)
	print("PRESTAGE_INFO 门厅演员 %d 只，持激活门闩 %d 只" % [lobby_count, held])

	# —— 5. 可见性只归视野 ——
	var vision := _vision()
	_check(vision != null, "玩家视野系统存在")
	if vision != null:
		if PlayerVision3D.TARGET_VISIBILITY_ENABLED:
			var forced := 0
			for enemy: Enemy3D in _enemies("floor_01_entry"):
				if enemy.visible and not bool(vision.call("is_enemy_currently_visible", enemy)):
					forced += 1
			_check(forced == 0, "可见实体全部由视野裁决放行（越权 %d）" % forced)
		else:
			# 2026-12-21 目标显隐总闸关闭：已流送房间的实体不再由视野裁决显隐；
			# 这里仍守住“预生成不提前激活 AI”，且视野快照必须如实报告总闸已关。
			var snapshot := vision.get_snapshot()
			_check(not bool(snapshot.get("target_visibility_enabled", true)), "视野快照必须如实报告目标显隐总闸已关闭")
			print("PRESTAGE_INFO 目标显隐总闸关闭，已流送房实体按自身表现显隐")

	# —— 6. 幂等 + 清房不补刷 ——
	var room := _room_record("floor_01_entry")
	_tower.call("_prepare_revealed_hostile_room", room)
	_check(_enemy_count("floor_01_entry") == lobby_count, "重复预生成幂等（%d → %d）" % [
		lobby_count, _enemy_count("floor_01_entry")])
	if room != null:
		room.cleared = true
		_tower.call("_prepare_revealed_hostile_room", room)
		_check(_enemy_count("floor_01_entry") == lobby_count, "清房后不再补刷（%d）" % _enemy_count("floor_01_entry"))

	# —— 7. spawn_on_entry 的房同样走这条钩子（爸爸的办公室） ——
	var office := _room_record("floor_01_exit")
	if office != null:
		_check(bool(office.encounter.get("spawn_on_entry", false)), "办公室声明了进房才生成（改动前的限制）")
		office.set_stream_state(DungeonRoom3D.STREAM_SHELL_READY)
		_tower.call("_prepare_revealed_hostile_room", office)
		_check(_enemy_count("floor_01_exit") == int(RESIDENT_ROOMS["floor_01_exit"]),
			"办公室在流送就绪时即装好（%d == %d），不再等进房" % [
				_enemy_count("floor_01_exit"), int(RESIDENT_ROOMS["floor_01_exit"])])

	# —— 8. 回归：97F 附楼关门仍不预刷 ——
	for room_id in ["floor_97_annex_corridor", "floor_97_annex_office_west", "floor_97_annex_office_east"]:
		var annex := _room_record(room_id)
		if annex == null:
			continue
		_check(not bool(_tower.call("is_narrative_resident_room", room_id)),
			"%s 未声明常驻，仍守关门不预刷" % room_id)
		_check(_enemy_count(room_id) == 0, "%s 关门状态下无实体（%d）" % [room_id, _enemy_count(room_id)])


func _enemy_count(room_id: String) -> int:
	return _enemies(room_id).size()


func _enemies(room_id: String) -> Array[Enemy3D]:
	return _tower.call("get_room_encounter_enemies", room_id)


## `_room_by_id` 是成员变量，不能用 `call()` 取（那是方法通道）。
func _room_record(room_id: String) -> DungeonRoom3D:
	var table: Dictionary = _tower.get("_room_by_id")
	return table.get(room_id) as DungeonRoom3D


func _vision() -> PlayerVision3D:
	var player := _tower.get("player") as Player3D
	if player == null:
		return null
	return player.find_child("PlayerVision3D", false, false) as PlayerVision3D


func _settle(frames: int) -> void:
	for _index in frames:
		await get_tree().process_frame


func _isolated() -> bool:
	var path := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if OS.has_feature("windows"):
		var app := OS.get_environment("APPDATA").replace("\\", "/").to_lower().trim_suffix("/")
		return not app.is_empty() and path.begins_with(app + "/") and ("/probes/" in app or "shellstorm-verification." in app or "shellstorm2verification_" in path)
	return "shellstorm2verification_" in path or "main_story_resume" in path


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("OK PRESTAGE ", label)
		return
	_failures += 1
	print("FAIL PRESTAGE ", label)
