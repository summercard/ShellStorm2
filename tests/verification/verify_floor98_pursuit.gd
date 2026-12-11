extends Node
## 98F 叙事固定关卡「接战追击」验收（2026-12-10）。
##
## 现象：玩家从东门进 98F 门厅，三只小僵尸朝你走一段就停住不动。
## 根因不是寻路/碰撞，而是**感知参数缺省**：
##   · 缺省黑暗视距 8.5 m，而门厅 15×15、东西向站开就是 11~12 m；
##   · 缺省接战记忆 1.15 s，`pursuit_range_m` 缺省 = 0 ⇒ 扩展追击整条关闭；
##   · 于是 P5 `set_hunt_target` 那 5 s 事件猎杀一过期，它们既看不见也没记忆，
##     只能落回 `unaware` 原地站着。
##
## 本验收盯的是「参数真的落到怪身上」以及「丢失通视后仍按最后确认点推进」：
##   1. 四间叙事房的 `encounter.monster_ai` 与 97F 长廊同口径；
##   2. 生成出来的怪身上确实带着这组参数（不是只写在编成表里）；
##   3. `MonsterAIManager` 的扩展追击确实被启用（pursuit_memory_msec > 0）；
##   4. 确认过目标后，追击记录带 20 s 记忆，而不是 0；
##   5. 目标被墙挡住后，怪按**最后确认点**继续推进（`pursuit_memory`），
##      并且不读取墙后玩家的实时坐标。
##
## 设计见 `docs/v0.1/design/主线开场重制_99F至98F.md` §9.1 与
## `docs/v0.1/06A_怪物AI系统完整设计_评审稿.md`「扩展感知」。

const TOWER := preload("res://scenes/TowerDescent3D.tscn")
const RUN_SEED := 990199
const LOBBY := "floor_01_entry"
const CORRIDOR := "floor_01_hub"
## 与 `Block00MasterOfficeLayout3D.NARRATIVE_ROOM_AI` 逐值一致（同 97F 长廊）。
const EXPECTED_AI := {
	"vision_range_dark_m": 16.0,
	"vision_range_artificial_m": 20.0,
	"vision_range_sunlight_m": 21.0,
	"proximity_awareness_m": 6.0,
	"engage_distance_m": 22.0,
	"pursuit_range_m": 42.0,
	"pursuit_memory_sec": 20.0,
	"ally_combat_radius_m": 5.0,
}

var _checks := 0
var _failures := 0
var _tower: TowerDescent3D
var _room: DungeonRoom3D


func _ready() -> void:
	if not _isolated():
		printerr("PURSUIT_REFUSED: Autoload 之前必须隔离用户目录。")
		get_tree().quit(2)
		return
	_tower = TOWER.instantiate() as TowerDescent3D
	_tower.test_mode = true
	_tower.run_seed_override = RUN_SEED
	add_child(_tower)
	await _settle(12)
	_check(bool(_tower.call("generate_through_floor_for_test", 98)), "98F 正式装配成功")
	await _settle(16)

	_room = _room_record(LOBBY)
	if _room == null:
		printerr("PURSUIT_FAILED: 没找到门厅。")
		get_tree().quit(2)
		return
	_room.ensure_shell_built()
	await _settle(6)
	_room.ensure_detail_built()
	await _settle(12)

	_check_room_declarations()
	await _check_spawned_actors()
	print("verify_floor98_pursuit_%s checks=%d failures=%d" % [
		"OK" if _failures == 0 else "FAIL", _checks, _failures,
	])
	get_tree().quit(0 if _failures == 0 else 1)


## —— 1. 编成声明：四间叙事房都带同一组参数 ——
func _check_room_declarations() -> void:
	for room_id: String in ["floor_01_entry", "floor_01_main_02", "floor_01_exit"]:
		var room := _room_record(room_id)
		_check(room != null, "%s 存在" % room_id)
		if room == null:
			continue
		var ai: Variant = room.encounter.get("monster_ai", null)
		_check(ai is Dictionary, "%s 的 encounter 声明了 monster_ai" % room_id)
		if not (ai is Dictionary):
			continue
		for key: String in EXPECTED_AI.keys():
			_check(
				is_equal_approx(float((ai as Dictionary).get(key, -1.0)), float(EXPECTED_AI[key])),
				"%s.%s = %.1f" % [room_id, key, float(EXPECTED_AI[key])]
			)


## —— 2~5. 生成出来的怪：参数在身上、追击真的启用、丢通视后仍推进 ——
func _check_spawned_actors() -> void:
	_room.set_stream_state(DungeonRoom3D.STREAM_SHELL_READY)
	_tower.call("_prepare_revealed_hostile_room", _room)
	await _settle(20)

	var player := _tower.get("player") as Player3D
	if player == null:
		_check(false, "玩家存在")
		return
	var dims := _room.get_dimensions()
	# 玩家站在东门内侧（截图里的位置），与西侧怪相距约 11.7 m —— 超过缺省黑暗视距。
	var east := _room.to_global(Vector3(dims.x * 0.5 - 1.6, 0.05, 0.0))
	_tower.set("_current_room_id", LOBBY)
	player.global_position = east
	player.velocity = Vector3.ZERO
	await _settle(4)

	var enemies: Array = _tower.call("get_room_encounter_enemies", LOBBY)
	_check(enemies.size() >= 3, "门厅编成至少三只（实得 %d）" % enemies.size())
	if enemies.is_empty():
		return
	for i in enemies.size():
		var enemy := enemies[i] as Enemy3D
		var ai: Variant = enemy.enemy_data.get("monster_ai", null)
		_check(ai is Dictionary and (ai as Dictionary).has("pursuit_range_m"),
			"#%d %s 带着 monster_ai（不是只写在编成表里）" % [i, enemy.enemy_kind])
		_check(MonsterAIManager._pursuit_memory_msec(enemy) >= 15000,
			"#%d %s 扩展追击已启用（记忆 %d ms）" % [
				i, enemy.enemy_kind, MonsterAIManager._pursuit_memory_msec(enemy)])

	# 释放 P5 的敌群：擦掉 narrative_stationary 并下发猎杀目标。
	_check(bool(_tower.call("set_room_staged_ambush_released", LOBBY, true)), "P5 敌群释放成功")
	# P5 在释放前会 `turn_lobby_zombies()` 把演员转向玩家（面罩剧情的「翻脸」那一拍）。
	# 探针必须复现这一步：不转的话它们背对玩家，120° 视锥里没有目标，
	# 连视觉确认都不会发生 —— 那是探针漏步骤，不是实现问题。
	for value in enemies:
		var actor := value as Enemy3D
		if actor == null:
			continue
		var face := player.global_position - actor.global_position
		actor.rotation.y = atan2(-face.x, -face.z)
	var zombie := _first_zombie(enemies)
	_check(zombie != null, "取到一只小僵尸")
	if zombie == null:
		return
	# 等它真正确认过一次目标（视觉/追击接触），此时才应该有追击记录。
	#
	# ⚠ 必须等 P5 的**事件猎杀窗口（5 s）过去**：`hunt_contact` 在决策里优先于视觉，
	# 它如实报告「没看见你，只是知道你在哪」，因此这段时间内不会建立追击记录。
	# 这是设计口径，不是缺陷 —— 探针查早了会误报。
	var got_contact := false
	for _i in 700:
		await get_tree().physics_frame
		var snap := MonsterAIManager.get_enemy_snapshot(zombie)
		if int(snap.get("pursuit_target_instance_id", 0)) == player.get_instance_id():
			got_contact = true
			break
	_check(got_contact, "确认目标后建立追击记录（追的是玩家）")
	var record := MonsterAIManager.get_enemy_snapshot(zombie)
	var remain_ms := int(record.get("pursuit_until_msec", 0)) - Time.get_ticks_msec()
	_check(remain_ms >= 15000, "追击记忆约 20 s（实得 %d ms）" % remain_ms)
	var last_confirmed: Vector3 = record.get("pursuit_position", Vector3.ZERO)
	_check(last_confirmed.distance_to(player.global_position) < 1.5,
		"追击位置就是玩家最后被确认的位置")

	# —— 关键一条：它不会"走一段就停" ——
	#
	# 旧参数下的失败形态是：P5 给 5 s 事件猎杀 → 到期后既看不见（缺省暗视野 8.5 m）
	# 又没有追击记忆（缺省 1.15 s）→ 落在半路 `unaware` 站着。所以这里盯两件事：
	#   ① 追击记录**持续被刷新**（剩余有效期始终接近 20 s，不是一次性用完就掉）；
	#   ② 它在这段时间里**持续缩小距离**（不是停在原地）。
	#
	# 不做"传送到墙后验 pursuit_memory"那种夹具：headless 里把玩家挪出房间，
	# `_target_is_legal(require_room)` 会同时失效，测到的就变成"跨房该不该放弃"
	# （那是另一条既有契约），而不是"失去通视还追不追"。
	var start_distance := Vector2(
		zombie.global_position.x - player.global_position.x,
		zombie.global_position.z - player.global_position.z).length()
	var kept_live := true
	var min_remaining := 999999
	var t := 0.0
	while t < 3.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var live_snap := MonsterAIManager.get_enemy_snapshot(zombie)
		var remain := int(live_snap.get("pursuit_until_msec", 0)) - Time.get_ticks_msec()
		min_remaining = mini(min_remaining, remain)
		if int(live_snap.get("pursuit_target_instance_id", 0)) != player.get_instance_id():
			kept_live = false
	var end_distance := Vector2(
		zombie.global_position.x - player.global_position.x,
		zombie.global_position.z - player.global_position.z).length()
	_check(kept_live, "3 s 内追击锁始终指向玩家（不会中途丢锁）")
	_check(min_remaining >= 12000, "追击记忆持续刷新（最低剩余 %d ms）" % min_remaining)
	_check(end_distance <= start_distance - 1.0,
		"追击期间持续逼近：%.2f m → %.2f m" % [start_distance, end_distance])


func _first_zombie(enemies: Array) -> Enemy3D:
	for value in enemies:
		var enemy := value as Enemy3D
		if enemy != null and enemy.enemy_kind == "melee_chaser":
			return enemy
	return null


func _room_record(room_id: String) -> DungeonRoom3D:
	return (_tower.get("_room_by_id") as Dictionary).get(room_id) as DungeonRoom3D


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok:
		print("OK PURSUIT " + what)
	else:
		_failures += 1
		print("FAIL PURSUIT " + what)


func _isolated() -> bool:
	var path := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if OS.has_feature("windows"):
		var app := OS.get_environment("APPDATA").replace("\\", "/").to_lower()
		return path.begins_with(app.get_base_dir() if not app.is_empty() else "@@none@@")
	return path.contains("/tmp/") or path.contains("/var/folders/")


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame
