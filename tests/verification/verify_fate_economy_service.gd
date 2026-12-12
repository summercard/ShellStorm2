extends Node

const SERVICE := preload("res://src/game/FateEconomyService.gd")
const BOXES := preload("res://src/map/SpawnBoxCatalog.gd")
const FATE_PICKUP := preload("res://src/world3d/FateCardDropPickup3D.gd")
const EXPEDITION := preload("res://scenes/ExpeditionLevel01_3D.tscn")
const SEED := 515151
var failures: Array[String] = []
var checks := 0


func _accept_purchase(dungeon: TowerDescent3D) -> void:
	var confirm := dungeon.get("_fate_confirm") as Control
	if is_instance_valid(confirm):
		for button in confirm.find_children("*", "Button", true, false):
			if button.text == confirm.get("accept_text"):
				button.pressed.emit()
				break
		if dungeon.get("_fate_confirm") == confirm:
			_expect(false, "购买确认按钮未响应")
			confirm.cancel()
			return
	for panel in FateCardGameBridge.get_children():
		if panel is Window and panel.visible and not panel.is_queued_for_deletion() and panel.has_method("open_choices"):
			for button in panel.find_children("*", "Button", true, false):
				if not button.disabled and button.get_meta("fate_source", null) != null:
					button.pressed.emit()
					return
			panel.cancel()


func _ready() -> void:
	_check_pure_economy()
	if not "--pure-only" in OS.get_cmdline_user_args():
		await _check_formal_expedition()
	for failure in failures:
		push_error(failure)
	print("FATE_ECONOMY_SERVICE_%s checks=%d failures=%d" % ["OK" if failures.is_empty() else "FAILED", checks, failures.size()])
	await get_tree().process_frame
	get_tree().quit(0 if failures.is_empty() else 1)


func _check_pure_economy() -> void:
	var rules := {
		"per_tier": {"elite": {"base": 50, "per_floor": 20}, "boss": {"base": 200, "per_floor": 20}},
		"per_kind": {
			"melee_chaser": {"base": 4, "per_floor": 1},
			"ranged_caster": {"base": 7, "per_floor": 1},
			"melee_chaser_strong": {"base": 4, "per_floor": 1},
			"ranged_caster_strong": {"base": 7, "per_floor": 1},
			"fat_zombie03_strong": {"base": 20, "per_floor": 4},
		}, "default": {"base": 4, "per_floor": 1},
	}
	# 测试同样走正式实例解析，不另注入一套清单事实源。
	var boxes := {"box_center_elite": {"spawns": [{"type": "boss", "count": 999}]}}
	var placements := [
		{"box": "box_center_elite", "count_multiplier": 2, "count_bonus": 1, "spawn_overrides": [{"type": "melee_chaser", "count": 2}, {"type": "elite", "count": 1}]},
		{"box": "box_boss_arena", "spawn_overrides": [{"type": "ranged_caster", "count": {"min": 1, "max": 3}}, {"type": "boss", "count": 1}]},
		{"box": "box_boss_arena", "spawn_overrides": [{"type": "boss", "count": 99}]},
	]
	var stages := {"stages": [{"boxes": [0, 0]}, {"boxes": [1]}]}
	var rooms := [{"spawn_placements": placements, "encounter": stages}, {"encounter": {"stages": [{"monsters": [{"type": "strong_random", "count": 3}]}]}}]
	var service = SERVICE.new()
	service.configure_from_runtime(rooms, boxes, rules, 1, 10)
	var income: Dictionary = service.get_snapshot()["reference_income"]
	# 两次盒0：2×(5只小怪×5+1精英×70)=190；盒1=228/236/244；随机强化3只=15/32/72。
	_expect(income == {"min": 433, "expected": 458, "max": 506}, "混合编成手算433/458/506不匹配：%s" % income)
	_expect(service._selected_box_indexes(stages, 3) == [0, 0, 1], "重复调用盒被去重")
	_expect(service._selected_box_indexes({"stages": [{"boxes": []}]}, 3).is_empty(), "显式空波次错误回退所有盒")
	var normalized = SERVICE.new()
	var raw = SERVICE.new()
	normalized.configure_from_runtime([{"spawn_placements": [{"box": "box_wall_arc"}]}], {}, rules, 1, 1)
	raw.configure_from_runtime([{"spawn_placements": [{"box": "box_wall_arc", "spawn_overrides": [{"type": "ranged_caster", "count": {"min": 1, "max": 2}}]}]}], {}, rules, 1, 1)
	_expect(raw.get_snapshot()["reference_income"] == normalized.get_snapshot()["reference_income"], "raw与normalized区间不一致")
	# 星币七只截断不抬价：封顶后必须等于 min(原报价, 100)，旧 bug 是把低报价抬到 100。
	var raw_bounds: Dictionary = service.price_bounds_for_rarity(0)
	var capped_bounds: Dictionary = service.price_bounds_for_card(0, "fate_sun_bounty")
	_expect(int(capped_bounds["quote"]) == mini(int(raw_bounds["quote"]), 100), "星币七报价未按min(原报价,100)截断（或被抬到100）：原%d 封顶后%d" % [raw_bounds["quote"], capped_bounds["quote"]])
	for offer in range(20):
		for rarity in range(5):
			# 报价按门序号取基准房收益，上下界必须与该门一致，否则冻结价会越界。
			var bounds: Dictionary = service.price_bounds_for_rarity(rarity, offer)
			var span := maxi(1, int((int(bounds["max"]) - int(bounds["min"])) / 10.0) + 1)
			var original_quote := int(bounds["min"]) + absi(hash("%d|%d|%d|%s" % [SEED, offer, rarity, "fate_sun_bounty"])) % span * 10
			_expect(service.frozen_quote_for_card(rarity, offer, "fate_sun_bounty", SEED) == mini(original_quote, 100), "星币七未按min(原报价,100)截断")
	_check_boundaries(service)
	var zero = SERVICE.new()
	zero.configure_from_runtime([], {}, rules, 1, 10)
	zero.record_actual_kill_income(10000)
	_expect(zero.max_unlocked_rarity() == 0, "零参考收益解锁贵卡")
	print("FATE_HANDCALC min=%d expected=%d max=%d" % [income["min"], income["expected"], income["max"]])


func _check_boundaries(service: RefCounted) -> void:
	var thresholds: Array = service.get_snapshot()["rarity_unlock_thresholds"]
	for rarity in range(1, 5):
		var threshold := int(thresholds[rarity])
		service.import_snapshot({"schema_version": 2, "actual_kill_income": threshold - 1, "actual_kill_events": 0})
		_expect(service.max_unlocked_rarity() == rarity - 1, "稀有度%d边界下提前解锁" % rarity)
		service.record_actual_kill_income(1)
		_expect(service.max_unlocked_rarity() == rarity, "稀有度%d边界未解锁" % rarity)
	service.import_snapshot({"schema_version": 2, "actual_kill_income": 0, "actual_kill_events": 0})
	_expect(service.max_unlocked_rarity() == 0, "零实际收入提前解锁")


## 2026-11-20 定价口径：售价只按稀有度取固定值，与门次、该门参考收益、钱包都无关。
##
## 历史价表 `door_price_table` 仍然生成（供核对与旧记录解读），但**它不再是报价**：
## 这里逐门核对它是「历史快照」而不是「现行价」，并钉死五档数字与顺序。
func _check_fixed_price_contract(formal: Dictionary) -> void:
	var expected: Array = Dungeon3D.FATE_PRICE_BY_RARITY
	_expect(expected == [30, 60, 110, 180, 270], "固定售价五档被改动：%s" % str(expected))
	_expect(str(formal.get("pricing_mode", "")) == "fixed_by_rarity", "经济快照未声明现行定价口径为固定价")
	var table: Array = formal["door_price_table"]
	_expect(table.size() == int(formal["door_count"]), "历史价表没有覆盖全部构筑门")
	for row: Dictionary in table:
		var door := int(row["door"])
		var segment_income := int(row["segment_income"])
		var base := int(row["base"])
		print("FATE_HISTORICAL_PRICE_TABLE door=%d segment=%d base=%d legacy_prices=%s" % [
			door, segment_income, base, JSON.stringify(row["prices"]),
		])
	print("FATE_FIXED_PRICE expected=%s mode=%s" % [str(expected), str(formal.get("pricing_mode", ""))])


func _spawn_expedition(snapshot: Dictionary = {}) -> TowerDescent3D:
	var dungeon := EXPEDITION.instantiate() as TowerDescent3D
	dungeon.test_mode = true
	dungeon.run_seed_override = SEED
	if not snapshot.is_empty():
		dungeon.set("_runtime_restore_snapshot", snapshot)
	add_child(dungeon)
	for frame in range(8):
		await get_tree().process_frame
	dungeon.player.set_physics_process(false)
	dungeon.player.set_process(false)
	return dungeon


func _check_formal_expedition() -> void:
	var dungeon: TowerDescent3D = await _spawn_expedition()
	var economy: RefCounted = dungeon.get("_fate_economy")
	var formal: Dictionary = economy.get_snapshot()
	var income: Dictionary = formal["reference_income"]
	_expect(dungeon.get_runtime_map_id() == "expedition_01" and bool(formal["configured"]), "正式远征未配置经济")
	_expect(int(income["min"]) > 0 and int(income["min"]) <= int(income["expected"]) and int(income["expected"]) <= int(income["max"]), "正式Y边界非法")
	_expect(int(formal["floor"]) == dungeon.visual_theme.difficulty_rank, "参考floor与运行怪物/奖励floor不一致")
	_expect(int(formal["door_count"]) == 10, "构筑门分母不是10个内容房")
	print("FATE_FORMAL_Y seed=%d floor=%d doors=%d min=%d expected=%d max=%d" % [SEED, formal["floor"], formal["door_count"], income["min"], income["expected"], income["max"]])
	for row: Dictionary in formal["price_bounds"]:
		print("FATE_FORMAL_PRICE rarity=%d min=%d centre=%d max=%d threshold=%d" % [row["rarity"], row["min"], row["quote"], row["max"], formal["rarity_unlock_thresholds"][int(row["rarity"])]])
	_check_fixed_price_contract(formal)
	_check_boundaries(economy)
	var stages := {"stages": [{"boxes": [0, 0]}, {"boxes": [1]}]}
	var production: Array = dungeon.call("_resolve_encounter_stages", stages, 3)
	var flattened: Array = []
	for stage: Array in production:
		flattened.append_array(stage)
	_expect(economy._selected_box_indexes(stages, 3) == flattened, "经济重复盒语义与生产不一致")
	var main_rng: RandomNumberGenerator = dungeon.get("_rng")
	var rng_before := main_rng.state
	# 01新局仅正位；历史逆位快照兼容由verify_fate_level01_pool覆盖。
	var sample_offer_id := 0
	var signatures: Dictionary = {}
	var reversed_count := 0
	for offer_id in range(40):
		dungeon.set("_fate_door_offer_id", offer_id)
		var cards: Array[FateCard] = dungeon.call("_gate_expedition_fate_offer")
		_expect(cards.size() == 3, "21张全池每门应出三张，不得被稀有度门槛收窄")
		var ids: Array[String] = []
		for card in cards:
			_expect(card.get_stable_card_id() not in ids, "正式池三卡重复")
			ids.append(card.get_stable_card_id())
			if card.is_reversed():
				reversed_count += 1
		signatures["|".join(ids)] = true
	_expect(reversed_count == 0, "01不得生成逆位")
	_expect(signatures.size() > 1, "前期随机抽牌退化为固定排列")
	_expect(main_rng.state == rng_before, "抽牌污染主随机流")
	print("FATE_FORMAL_RANDOM offers=40 identity_sets=%d reversed=%d slots=80" % [signatures.size(), reversed_count])
	dungeon.set("_fate_door_offer_id", sample_offer_id)
	var zero_pickup := await _spawn_fate_pickup(dungeon, "fate:economy:zero")
	_expect(not zero_pickup.get_interaction_candidate(dungeon.player).is_empty(), "专用命运卡掉落物未提供主动交互候选")
	_expect(zero_pickup.perform_interaction(dungeon.player, zero_pickup.get_interaction_candidate(dungeon.player)), "专用命运卡掉落物主动交互未打开报价")
	var zero_offer: Dictionary = dungeon.call("_export_door_fate_snapshot")
	dungeon.call("_close_door_fate_overlay")
	zero_pickup.queue_free()
	_expect(dungeon.try_open_room_door("room_01"), "正式入口门未开启")
	dungeon.force_enter_room_for_test("room_01")
	dungeon.player.global_position = ((dungeon.get("_room_by_id") as Dictionary)["room_01"] as DungeonRoom3D).global_position + Vector3.UP * 0.1
	for frame in range(3):
		await get_tree().process_frame
	var room: DungeonRoom3D = (dungeon.get("_room_by_id") as Dictionary).get("room_01")
	var enemies: Array = (dungeon.get("_enemy_nodes_by_room") as Dictionary).get("room_01", []).duplicate()
	_expect(not enemies.is_empty(), "正式room_01没有真实敌人")
	var reward_coordinator: RefCounted = dungeon.get("_reward_coordinator")
	var expected_actual := 0
	var kills_before := int(dungeon.get("_kills"))
	for enemy: Enemy3D in enemies:
		if not is_instance_valid(enemy) or enemy.ai_state == "dead":
			continue
		var data := enemy.get_enemy_data()
		_expect(int(data.get("floor", 1)) == int(formal["floor"]), "真实怪物floor未对齐")
		var report: Dictionary = reward_coordinator.resolve_kill(room.reward_plan, data, "%s:%s" % [room.room_id, enemy.get_persistent_id()])
		for grant: Dictionary in report["grants"]:
			if str(grant.get("kind", "")) == "currency":
				expected_actual += int(grant.get("amount", 0))
		enemy.take_damage(1000000)
	_expect(economy.actual_kill_income() == expected_actual and expected_actual > 0, "真实死亡信号→_on_enemy_killed未记录grants金币")
	_expect(int(dungeon.get("_kills")) > kills_before and int(economy.get_snapshot()["actual_kill_events"]) > 0, "实际击杀记账没有事件")
	print("FATE_FORMAL_KILL actual=%d resolved_grants=%d kills=%d" % [economy.actual_kill_income(), expected_actual, int(dungeon.get("_kills")) - kills_before])
	# room_01的混编盒含1秒延迟怪，必须等实到后继续走同一死亡信号链，不能伪造cleared。
	await get_tree().create_timer(1.5).timeout
	var delayed: Array = (dungeon.get("_enemy_nodes_by_room") as Dictionary).get("room_01", []).duplicate()
	for enemy: Enemy3D in delayed:
		if not is_instance_valid(enemy) or enemy.ai_state == "dead":
			continue
		var report: Dictionary = reward_coordinator.resolve_kill(room.reward_plan, enemy.get_enemy_data(), "%s:%s" % [room.room_id, enemy.get_persistent_id()])
		for grant: Dictionary in report["grants"]:
			if str(grant.get("kind", "")) == "currency":
				expected_actual += int(grant.get("amount", 0))
		enemy.take_damage(1000000)
	_expect(economy.actual_kill_income() == expected_actual, "延迟怪击杀收入未记入")
	print("FATE_FORMAL_KILL_TOTAL actual=%d resolved_grants=%d cleared=%s alive=%d" % [economy.actual_kill_income(), expected_actual, room.cleared, int((dungeon.get("_alive_by_room") as Dictionary).get("room_01", -1))])
	await get_tree().create_timer(1.2).timeout
	await _collect_room_currency(dungeon, room)
	_expect(GameManager.currency > 0, "真实击杀金币球未拾取到钱包")
	dungeon.player.global_position = room.global_position + Vector3.UP * 0.1
	dungeon.force_enter_room_for_test(room.room_id)
	dungeon.set("_room_key_count", 10)
	# 清房自动报价与开门是两个事件，先验证并关闭来自本房的清房报价。
	var expected_offer_id := sample_offer_id + 1
	if dungeon._door_fate_active:
		expected_offer_id += 1
		_expect(dungeon._fate_door_offer_id == expected_offer_id, "清房报价序号只增加一次")
		_expect(dungeon._fate_offer_pickup_id == "room_clear:" + room.room_id, "报价必须来自当前清房")
		dungeon._close_door_fate_overlay()
		for frame in 60:
			if not dungeon._fate_overlay_closing:
				break
			await get_tree().process_frame
	_expect(dungeon.try_open_room_door("room_02"), "真实清房后第二门未开启")
	await get_tree().process_frame
	# 远征01开门不直接弹卡，专用掉落物仍可独立触发报价。
	# 先反向验证开门不弹卡，再通过合法 `item_fate_card_drop` / `fate_pickup_id` 主动交互进入报价。
	_expect(not bool(dungeon.get("_door_fate_active")), "开门仍弹出了命运卡")
	var earned_pickup := await _spawn_fate_pickup(dungeon, "fate:economy:room_02")
	var earned_candidate := earned_pickup.get_interaction_candidate(dungeon.player)
	_expect(not earned_candidate.is_empty(), "房间清理后的命运卡掉落物没有主动交互候选")
	_expect(earned_pickup.perform_interaction(dungeon.player, earned_candidate), "命运卡专用掉落物主动交互未显示报价")
	await get_tree().process_frame
	_expect(bool(dungeon.get("_door_fate_active")), "主动交互后未显示报价")
	var earned_offer: Dictionary = dungeon.call("_export_door_fate_snapshot")
	_expect(earned_offer["offer_id"] == expected_offer_id + 1, "门序号未顺序推进")
	print("FATE_FORMAL_OFFER phase=early actual=%d wallet=%d cards=%s" % [economy.actual_kill_income(), GameManager.currency, JSON.stringify(earned_offer["cards"])])
	var quotes: Dictionary = dungeon.get("_fate_door_quote").duplicate(true)
	GameManager.add_currency(500)
	dungeon.call("_refresh_door_fate_prices")
	_expect((dungeon.get("_fate_door_quote") as Dictionary) == quotes, "钱包增加后冻结价变化")
	var current_choices: Array = dungeon.get("_door_fate_choices")
	for reverse_index in range(current_choices.size() - 1, -1, -1):
		var card: FateCard = current_choices[reverse_index]
		_expect(int(dungeon.call("_fate_price", card)) == int(quotes[card.get_stable_card_id()]), "查询顺序改变报价")
	var selected := -1
	var choices: Array = dungeon.get("_door_fate_choices")
	for index in range(choices.size()):
		var card := choices[index] as FateCard
		if FateCardGameBridge.requires_source_selection(card):
			continue
		var before := GameManager.currency
		var price: int = dungeon.call("_fate_price", card)
		call_deferred("_accept_purchase", dungeon)
		await dungeon.call("_purchase_fate_card", index)
		if (dungeon.get("_door_fate_purchased") as Array)[index]:
			_expect(before - GameManager.currency == price, "正式购卡扣费不等于冻结价")
			selected = index
			print("FATE_FORMAL_PURCHASE index=%d id=%s price=%d before=%d after=%d" % [index, card.get_stable_card_id(), price, before, GameManager.currency])
			break
		_expect(before == GameManager.currency, "应用失败未原额退款")
	_expect(selected >= 0, "正式报价没有一张完成真实购买")
	_expect((dungeon.get("_fate_door_quote") as Dictionary) == quotes, "扣款后其它报价变化")
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(dungeon.build_runtime_save_snapshot()))
	var door_before: Dictionary = (snapshot["fate_run_state"] as Dictionary)["door"]
	var reversed_saved := false
	for card_row: Dictionary in door_before["cards"]:
		if str(card_row["orientation"]) == "REVERSED":
			reversed_saved = true
	_expect(not reversed_saved, "01新局快照不得出现逆位")
	dungeon.queue_free()
	for frame in range(3):
		await get_tree().process_frame
	dungeon = await _spawn_expedition(snapshot)
	dungeon.call("_restore_runtime_save_snapshot", snapshot)
	# UI重建前也要按已购数据拒绝，不能依赖按钮metadata。
	if selected >= 0:
		_expect(str(dungeon.call("_fate_card_block_reason", selected)) == "purchased", "恢复UI前已购卡可重买")
	for frame in range(8):
		await get_tree().process_frame
	var door_after: Dictionary = JSON.parse_string(JSON.stringify(dungeon.call("_export_door_fate_snapshot")))
	_expect(bool(dungeon.get("_door_fate_active")) and dungeon.get_node_or_null("HUD/DoorFateOverlay3D") != null, "销毁重建后active报价未恢复")
	_expect(door_before == door_after, "候选/正逆/roll/报价/已购/门序号恢复不同：before=%s after=%s" % [door_before, door_after])
	_expect((dungeon.get("_fate_economy") as RefCounted).actual_kill_income() == expected_actual, "实际击杀收入恢复不一致")
	if selected >= 0:
		var before := GameManager.currency
		await dungeon.call("_purchase_fate_card", selected)
		_expect(GameManager.currency == before, "恢复后重复购买再次扣费")
	print("FATE_FORMAL_RESUME same=%s offer_id=%d purchased_index=%d" % [door_before == door_after, int(door_after.get("offer_id", 0)), selected])
	var resumed_choices: Array = dungeon.get("_door_fate_choices")
	# 新经济：单门三张价格 ≈ 2.5~3 间房的收益，"存够钱"必须按本门冻结报价真给够，
	# 不能再沿用旧的 500 金币（旧价 20/30/20 时代够用，新价下两张都买不起）。
	var outstanding := 0
	for index in range(resumed_choices.size()):
		if (dungeon.get("_door_fate_purchased") as Array)[index]:
			continue
		outstanding += int(dungeon.call("_fate_price", resumed_choices[index]))
	if GameManager.currency < outstanding:
		GameManager.add_currency(outstanding - GameManager.currency + 10)
	for index in range(resumed_choices.size()):
		if (dungeon.get("_door_fate_purchased") as Array)[index]:
			continue
		var before := GameManager.currency
		var price: int = dungeon.call("_fate_price", resumed_choices[index])
		call_deferred("_accept_purchase", dungeon)
		await dungeon.call("_purchase_fate_card", index)
		_expect((dungeon.get("_door_fate_purchased") as Array)[index], "存钱后未能购买本门剩余卡")
		_expect(before - GameManager.currency == price, "同门全买扣费不守恒")
	_expect((dungeon.get("_door_fate_purchased") as Array).count(true) == resumed_choices.size(), "后续购买被强制限张数")
	print("FATE_FORMAL_ALL_BOUGHT count=%d wallet=%d" % [resumed_choices.size(), GameManager.currency])
	dungeon.call("_close_door_fate_overlay")
	if is_instance_valid(earned_pickup):
		earned_pickup.queue_free()
	var closed_offer_id := int(dungeon.get("_fate_door_offer_id"))
	var closed: Dictionary = dungeon.build_runtime_save_snapshot()
	_expect(int(closed["fate_run_state"]["door"]["offer_id"]) == closed_offer_id, "关闭报价后丢失门序号")
	# 下面两段只注入测试赏金到真实奖励grants通道，明确不冒充整关自然游玩收入。
	await _quote_phase_with_reward_fixture(dungeon, "middle", int(income["expected"]) / 2)
	await _quote_phase_with_reward_fixture(dungeon, "late", int(ceil(float(income["expected"]) * 0.85)))
	var repeat: Dictionary = zero_offer
	dungeon.queue_free()
	for frame in range(3):
		await get_tree().process_frame
	dungeon = await _spawn_expedition()
	dungeon.set("_fate_door_offer_id", sample_offer_id)
	var repeat_pickup := await _spawn_fate_pickup(dungeon, "fate:economy:zero")
	_expect(repeat_pickup.perform_interaction(dungeon.player, repeat_pickup.get_interaction_candidate(dungeon.player)), "同种子重启的专用掉落物主动交互失败")
	_expect((dungeon.call("_export_door_fate_snapshot") as Dictionary) == repeat, "同种子重启第一次候选/正逆/报价不同")
	dungeon.call("_close_door_fate_overlay")
	repeat_pickup.queue_free()
	dungeon.queue_free()
	for frame in range(3):
		await get_tree().process_frame
	print("FATE_FORMAL_PATH_COMPLETED")


func _spawn_fate_pickup(dungeon: TowerDescent3D, pickup_id: String) -> FateCardDropPickup3D:
	var room := (dungeon.get("_room_by_id") as Dictionary).get(str(dungeon.get("_current_room_id"))) as DungeonRoom3D
	var pickup := FATE_PICKUP.new() as FateCardDropPickup3D
	pickup.interaction_handler = Callable(dungeon, "_on_fate_pickup_interacted")
	pickup.configure({
		"type": "fate_pickup",
		"id": "item_fate_card_drop",
		"name": "命运卡",
		"fate_pickup_id": pickup_id,
		"fate_source": "verification",
		"source_room_id": room.room_id,
		"source_chest_id": "verification_chest",
	}, Color(0.72, 0.34, 1.0))
	room.add_child(pickup)
	pickup.global_position = dungeon.player.global_position
	return pickup


func _collect_room_currency(dungeon: TowerDescent3D, room: DungeonRoom3D) -> void:
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if not value is GroundLootPickup3D or not room.is_ancestor_of(value):
			continue
		var pickup := value as GroundLootPickup3D
		if not bool(pickup.item_data.get("is_currency", false)):
			continue
		dungeon.player.global_position = pickup.global_position
		dungeon.call("_on_ground_loot_requested", pickup, pickup.item_data)
	await get_tree().process_frame


func _quote_phase_with_reward_fixture(dungeon: TowerDescent3D, phase: String, target_income: int) -> void:
	var economy: RefCounted = dungeon.get("_fate_economy")
	var room: DungeonRoom3D = (dungeon.get("_room_by_id") as Dictionary)["room_01"]
	var injector: RefCounted = dungeon.get("_monster_injector")
	var config: Dictionary = injector.generate_box_enemy("melee_chaser", dungeon.visual_theme.difficulty_rank, 0)
	config["elite_bounty_currency"] = maxi(0, target_income - economy.actual_kill_income())
	config["persistent_id"] = "economy_reward_fixture_%s" % phase
	var configs: Array[Dictionary] = [config]
	var spawned: int = dungeon.call("_spawn_enemy_batch", room, configs, true, false, [room.global_position + Vector3.UP * 0.1])
	_expect(spawned == 1, "测试赏金敌人未由正式批次生成")
	for enemy: Enemy3D in (dungeon.get("_enemy_nodes_by_room") as Dictionary).get(room.room_id, []):
		if enemy.get_persistent_id() == config["persistent_id"]:
			enemy.take_damage(1000000)
			break
	await get_tree().process_frame
	_expect(economy.actual_kill_income() >= target_income, "测试赏金未通过真实击杀grants记入actual")
	var fate_pickup := await _spawn_fate_pickup(dungeon, "fate:economy:fixture:%s" % phase)
	var candidate := fate_pickup.get_interaction_candidate(dungeon.player)
	_expect(fate_pickup.perform_interaction(dungeon.player, candidate), "%s阶段命运卡专用掉落物主动交互失败" % phase)
	var state: Dictionary = dungeon.call("_export_door_fate_snapshot")
	print("FATE_FORMAL_OFFER phase=%s source=pickup_fixture actual=%d max_rarity=%d cards=%s" % [phase, economy.actual_kill_income(), economy.max_unlocked_rarity(), JSON.stringify(state["cards"])])
	var high_seen := false
	var saved_id := int(dungeon.get("_fate_door_offer_id"))
	for probe_id in range(saved_id, saved_id + 40):
		dungeon.set("_fate_door_offer_id", probe_id)
		var probe_cards: Array[FateCard] = dungeon.call("_gate_expedition_fate_offer")
		for card in probe_cards:
			if int(card.card_rarity) >= 3:
				high_seen = true
	dungeon.set("_fate_door_offer_id", saved_id)
	_expect(high_seen, "全池随机抽牌连续40门未见传奇卡，抽池未真正打开")
	print("FATE_FORMAL_HIGH_POOL phase=%s high_rarity_seen=%s samples=40" % [phase, high_seen])
	# 正式入口的每一张候选都必须恰好等于其稀有度的固定售价：不看该门收益、不看钱包。
	var fixed_prices: Array = Dungeon3D.FATE_PRICE_BY_RARITY
	for card: FateCard in dungeon.get("_door_fate_choices"):
		var price: int = dungeon.call("_fate_price", card)
		var expected := int(fixed_prices[clampi(int(card.card_rarity), 0, fixed_prices.size() - 1)])
		var bounds: Dictionary = dungeon.call("_fate_price_bounds", card)
		_expect(price == expected, "正式%s阶段报价不等于固定售价：%s rarity=%d price=%d expected=%d" % [phase, card.get_stable_card_id(), int(card.card_rarity), price, expected])
		_expect(int(bounds["min"]) == price and int(bounds["max"]) == price, "正式%s阶段区间与固定价不一致：min=%d quote=%d max=%d" % [phase, int(bounds["min"]), int(bounds["quote"]), int(bounds["max"])])
	dungeon.call("_close_door_fate_overlay")


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
