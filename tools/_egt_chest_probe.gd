extends Node
## 远征03非拟态双档开箱：正式候选 → 宝箱 signal → 房间 → Dungeon3D。
## 新箱不掉命运卡；旧凭据的主动交互另由 verify_fate_pickup_runtime 验证。
## 启动前隔离用户数据。入口 res://tools/_egt_chest_probe.tscn。

const SCENE: PackedScene = preload("res://scenes/ExpeditionLevel03_3D.tscn")
const SEED_VALUE := 77003244
const FATE_BRIDGE_PATH := "/root/FateCardGameBridge"

var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _ready() -> void:
	var tower := SCENE.instantiate() as TowerDescent3D
	if tower == null:
		_check(false, "场景不是 TowerDescent3D")
		_finish()
		return
	tower.test_mode = true
	tower.run_seed_override = SEED_VALUE
	add_child(tower)
	for _frame in 12:
		await get_tree().process_frame

	var chest_rooms: Array[DungeonRoom3D] = []
	for candidate: DungeonRoom3D in tower._rooms:
		if not candidate.chest_placements.is_empty():
			chest_rooms.append(candidate)
	_check(not chest_rooms.is_empty(), "远征03没有宝箱房")
	var advanced_room: DungeonRoom3D
	var advanced_id := ""
	for room in chest_rooms:
		await _enter_room(tower, room)
		var chests := room.get_treasure_chests()
		_check(chests.size() == room.chest_placements.size(), "%s 实例化数量与声明不符" % room.room_id)
		_check(room.spawn_placements.is_empty(), "%s 宝箱房意外摆了刷怪盒" % room.room_id)
		for chest in chests:
			if chest.chest_tier == "advanced":
				advanced_room = room
				advanced_id = chest.chest_id
	_check(advanced_room != null, "远征03没有可验收的高级宝箱")
	_check(not tower._room_key_economy_enabled() and tower._get_total_room_keys() == 0, "远征03仍启用钥匙经济")
	if advanced_room != null:
		await _enter_room(tower, advanced_room)
		await _verify_open(tower, advanced_room, advanced_room.find_chest_by_id(advanced_id))

	# 固定奖励房使用高级档；普通档来自战斗房已有的点位刷箱计划。
	var normal_checked := false
	for room: DungeonRoom3D in tower._rooms:
		var plan: Dictionary = tower._clear_drop_plans.get(room.room_id, {})
		if str(plan.get("kind", "")) != "spot_chest":
			continue
		var config: Dictionary = plan.get("chest", {})
		if str(config.get("chest_tier", "")) != "normal":
			continue
		await _enter_room(tower, room)
		var normal := room.find_chest_by_id(str(config.get("id", "")))
		if normal == null or normal.chest_tier != "normal":
			continue
		await _verify_open(tower, room, normal)
		normal_checked = true
		break
	_check(normal_checked, "指定种子没有从正式点位生成普通宝箱，未覆盖双档")

	# 无钥匙经济的报价不应出现只发钥匙的卡。
	var offer_id := int(tower._fate_door_offer_id)
	var banned := 0
	for index in 40:
		tower._fate_door_offer_id = offer_id + index
		for offered in tower._gate_expedition_fate_offer():
			if tower._card_grants_room_key(offered):
				banned += 1
	tower._fate_door_offer_id = offer_id
	_check(banned == 0, "本关 40 轮报价中仍有 %d 次钥匙卡" % banned)
	tower.queue_free()
	await get_tree().process_frame
	_finish()


func _verify_open(tower: TowerDescent3D, room: DungeonRoom3D, chest: TreasureChest3D) -> void:
	_check(is_instance_valid(chest), "进房后找不到要验收的宝箱")
	if not is_instance_valid(chest):
		return
	# 只验正常奖励；拟态由 _egt_mimic_chest_probe 单独验收。
	chest.mimic = false
	chest._player_in_range = true
	var id := chest.chest_id
	var before_pickups := _room_loot(room)
	var before := before_pickups.size()
	var cards_before := _fate_card_count()
	var observed: Array[float] = []
	chest.burst.connect(func(box: TreasureChest3D) -> void: observed.append(box._open_animation_elapsed))
	var candidate := chest.get_interaction_candidate(tower.player)
	_check(not candidate.is_empty() and chest.perform_interaction(tower.player, candidate), id + " 真实开箱交互被拒绝")
	_check(chest.is_opened() and chest.get_open_phase() == TreasureChest3D.OpenPhase.SHAKING,
		id + " 未先认领就播开箱，或丢了前置过渡")
	_check(tower._get_total_room_keys() == 0 and _count_room_loot(room) == before and not tower._door_fate_active,
		id + " 按下 E 的同帧提前掉落、弹窗或修改钥匙")
	var delay := chest.get_open_burst_delay()
	_check(is_equal_approx(delay, 0.59), id + " 爆点不再是 0.59 秒")
	await get_tree().create_timer(maxf(0.0, delay - 0.06), false).timeout
	_check(_count_room_loot(room) == before and observed.is_empty(), id + " 物资或爆点提前")
	_check(chest.get_open_phase() in [TreasureChest3D.OpenPhase.SHAKING, TreasureChest3D.OpenPhase.CHARGING],
		id + " 爆点前未处于抖动或蓄力")

	# 逐帧观察短冲击，不用单个墙钟采样猜一条仅 0.14 秒的效果。
	var max_shake := 0.0
	var wait_seconds := 0.22
	while chest._open_animation_elapsed < delay + 0.10 and wait_seconds > 0.0:
		await get_tree().process_frame
		wait_seconds -= get_process_delta_time()
		if tower.player.camera_feedback != null:
			max_shake = maxf(max_shake, tower.player.camera_feedback._shake_amplitude)
	var rewards: Array[GroundLootPickup3D] = []
	for pickup in _room_loot(room):
		if not before_pickups.has(pickup):
			rewards.append(pickup)
	var gained := rewards.size()
	_check(observed.size() == 1 and observed[0] >= 0.59 and observed[0] <= 0.64,
		id + " 爆点未在骨骼开箱的正确节拍触发")
	_check(gained >= 2, id + " 爆点后未发多物奖励")
	for pickup in rewards:
		var flight := pickup.get_model_snapshot()
		_check(flight.get("spawn_mode") == "chest_arc" and not bool(flight.get("pickup_unlocked")),
			id + " 掉落未走箱口抛物线，或飞行中已可拾取")
	if chest.chest_tier == "advanced":
		_check(gained > chest.drop_count, id + " 高级箱没有超过旧 drop_count 的奖励量")
	_check(max_shake > 0.0, id + " 爆点没有短镜头冲击")

	await get_tree().create_timer(0.45, false).timeout
	_check(chest.is_open_animation_done() and absf(chest._visual_model.lid_open_degrees() + 104.0) < 0.5,
		id + " 开箱未到骨骼末姿态")
	_check(not tower._door_fate_active and _fate_card_count() == cards_before, id + " 开箱发卡或自动弹报价")
	_check(room.find_children("*", "", true, false).all(func(node: Node) -> bool:
		return not node is FateCardDropPickup3D or node.is_queued_for_deletion()), id + " 新箱生成了命运卡凭据")
	var after := _count_room_loot(room)
	_check(chest.get_interaction_candidate(tower.player).is_empty() and not chest.perform_interaction(tower.player, candidate),
		id + " 已开箱仍可认领")
	await get_tree().process_frame
	_check(_count_room_loot(room) == after, id + " 重复触发又发了一份奖励")
	# 开箱剪辑早于奖励飞行结束，不能把「已生成」当成「已落地」。
	var landing_timeout := GroundLootPickup3D.CHEST_SPAWN_DURATION_S
	var landed := 0
	while landing_timeout > 0.0:
		landed = 0
		for pickup in rewards:
			if is_instance_valid(pickup) and not bool(pickup.get_model_snapshot().get("spawn_animating", true)):
				landed += 1
		if landed == gained:
			break
		await get_tree().process_frame
		landing_timeout -= get_process_delta_time()
	_check(landed == gained and not room.get_pending_chest_grants().has(id), id + " 奖励未全部走完落地或未清账")
	print("  %s %s 掉落 +%d 落地 %d 爆点=%s 镜头振幅=%.4f" % [id, chest.chest_tier, gained, landed, observed, max_shake])


func _finish() -> void:
	if failures.is_empty():
		print("EGT_CHEST_PROBE_OK 真实交互 / 爆点 / 镜头冲击 / 多物落地 / 新箱不发卡 / 幂等")
		get_tree().quit(0)
		return
	print("EGT_CHEST_PROBE_FAIL count=%d" % failures.size())
	for message in failures:
		print("  - %s" % message)
	get_tree().quit(1)


func _enter_room(tower: TowerDescent3D, room: DungeonRoom3D) -> void:
	tower.player.global_position = room.global_position + Vector3.UP * 0.5
	tower.force_enter_room_for_test(room.room_id)
	for _frame in 4:
		await get_tree().process_frame


func _count_room_loot(room: DungeonRoom3D) -> int:
	return _room_loot(room).size()


func _room_loot(room: DungeonRoom3D) -> Array[GroundLootPickup3D]:
	var pickups: Array[GroundLootPickup3D] = []
	for node in room.find_children("*", "", true, false):
		if node is GroundLootPickup3D and not node.is_queued_for_deletion():
			pickups.append(node as GroundLootPickup3D)
	return pickups


func _fate_card_count() -> int:
	var bridge := get_node_or_null(FATE_BRIDGE_PATH)
	if bridge == null:
		return 0
	var cards: Variant = bridge.call("get_cards")
	return (cards as Array).size() if cards is Array else 0
