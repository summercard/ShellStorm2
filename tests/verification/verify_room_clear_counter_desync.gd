extends Node
## 验收：存活账与实体事实不一致时，击杀链必须仍按**实体事实**清房。
##
## 背景（2026-12-02 业主报）：远征00 `room_05` 打完所有怪，房间仍显示「残余敌对信号」，
## 必须去按一次门（`_try_open_room_door()` → `_repair_hostile_room_progress()` 按节点重算）
## 才忽然清房、才弹命运卡。
##
## 根因：`_resolve_room_enemy_departure()` 原先**只信** `_alive_by_room` 这个计数器。
## 它有三类写者（刷怪、预约、读档回灌），只要任何一处少减一次，计数就永远回不到 0，
## 而实体早就清空了 —— 玩家侧表现为「怪没了但房间不清」。
##
## 本用例故意把计数打高（模拟任意来源的漏减），再走真实击杀链，断言：
##   ① 实体清空后房间必须清房（不看计数）；
##   ② 清房后命运卡报价必须入队（业主口径：怪物清理后才弹）；
##   ③ 计数被重算回 0（不能留着虚高值继续污染后续判定）。

const MAP := preload("res://scenes/ExpeditionLevel00_3D.tscn")
const ROOM := "room_05"
const GHOST_COUNT := 3

var failures := 0
var checks := 0


func _check(result: bool, message: String) -> bool:
	checks += 1
	if not result:
		failures += 1
		printerr("ROOM_CLEAR_DESYNC_FAIL ", message)
	return result


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(OS.get_environment("APPDATA") != OS.get_environment("LOCALAPPDATA"), "未隔离用户目录，可能污染正式存档")
	var tower := MAP.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.force_main_story_for_test = true
	add_child(tower)
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline:
		if tower._room_by_id.has(ROOM) and tower._main_story_gameplay_started and not tower._expedition_loading_active:
			break
		await get_tree().process_frame
	var room := tower._room_by_id.get(ROOM) as DungeonRoom3D
	if not _check(room != null, "%s 不在运行时的房间里" % ROOM):
		_finish(tower)
		return
	room.ensure_shell_built()
	room.ensure_detail_built()
	await get_tree().physics_frame
	tower.player.global_position = room.global_position + Vector3(0.0, 0.6, 0.0)
	tower.force_enter_room_for_test(ROOM)
	# 在途预约计入存活账。等待真实落地后再注入计数偏差，避免慢帧下把预约当成幽灵。
	var landing_deadline := Time.get_ticks_msec() + 15000
	while tower._reserved_spawn_count(room.room_id) > 0 and Time.get_ticks_msec() < landing_deadline:
		await get_tree().physics_frame
	if not _check(tower._reserved_spawn_count(room.room_id) == 0, "在途预约未落地"):
		_finish(tower)
		return
	var spawned := (tower._enemy_nodes_by_room.get(room.room_id, []) as Array).size()
	if not _check(spawned > 0, "%s 进房没有刷出敌群（用例空转）" % ROOM):
		_finish(tower)
		return
	# 制造「计数虚高」：比实体多 GHOST_COUNT 只。这正是漏减一次后的形态。
	tower._alive_by_room[room.room_id] = int(tower._alive_by_room.get(room.room_id, 0)) + GHOST_COUNT
	_check(
		int(tower._alive_by_room[room.room_id]) == spawned + GHOST_COUNT,
		"前置条件不成立：虚高计数没写进去"
	)
	# 走真实击杀链：take_damage → 死亡预警/CTR 复活 → killed.emit → 清房记账。
	for round_index in 6:
		var live: Array = []
		for value in tower._enemy_nodes_by_room.get(room.room_id, []):
			var enemy := value as Enemy3D
			if enemy != null and is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.ai_state != "dead":
				live.append(enemy)
		if live.is_empty():
			break
		for enemy: Enemy3D in live:
			if is_instance_valid(enemy) and enemy.ai_state != "dead":
				enemy.take_damage(999999)
		await get_tree().create_timer(3.0).timeout
	_check(
		not bool(tower.call("_has_room_clear_actor", room.room_id)),
		"击杀循环结束后仍有存活实体（用例前置失败）"
	)
	_check(room.cleared, "实体已清空但房间没清房（计数虚高把清房堵住了 —— 业主报的 bug）")
	_check(
		int(tower._alive_by_room.get(room.room_id, -1)) == 0,
		"清房后存活账没有被重算回 0，仍是 %s" % str(tower._alive_by_room.get(room.room_id, -1))
	)
	var pending: Array = tower.get("_pending_clear_fate_offers") as Array
	_check(
		pending.has(room.room_id) or bool(tower._fate_pickup_claimed.has("room_clear:%s" % room.room_id)),
		"清房后命运卡既没入队也没开过（怪物清理完必须弹购买页）"
	)
	_finish(tower)


func _finish(tower: TowerDescent3D) -> void:
	if is_instance_valid(tower):
		tower.queue_free()
	if failures == 0:
		print("ROOM_CLEAR_DESYNC_OK checks=%d" % checks)
		get_tree().quit(0)
		return
	print("ROOM_CLEAR_DESYNC_FAILED checks=%d failures=%d" % [checks, failures])
	get_tree().quit(1)
