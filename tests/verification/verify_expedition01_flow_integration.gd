extends Node
## 生产场景无头逻辑集成验证；不代表视听或新人体验实测。

const SCENE = preload("res://scenes/ExpeditionLevel01_3D.tscn")
const ENCOUNTER_TRIGGER_SPEC := preload("res://src/map/EncounterTriggerSpec.gd")
var tower: TowerDescent3D
var failures: Array[String] = []
var checks := 0

class DeliveryProbe extends Dungeon3D:
	var delivered: Array = []
	var budget := 1
	func _deliver_ground_rewards(_room: DungeonRoom3D, grants: Array, _origin: Vector3, _context: String, _spread: bool = true, _delay: float = 0.0, _presentation: Dictionary = {}) -> Dictionary:
		if budget <= 0:
			return {"granted": [], "rejected": grants}
		budget -= 1
		delivered.append_array(grants.duplicate(true))
		return {"granted": grants, "rejected": []}
	func _queue_runtime_autosave(_reason: String) -> void:
		pass

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)

func _ready() -> void:
	var appdata := OS.get_environment("APPDATA").replace("\\", "/").to_lower()
	var localappdata := OS.get_environment("LOCALAPPDATA").replace("\\", "/").to_lower()
	check(appdata != localappdata and appdata.get_base_dir() == localappdata.get_base_dir(), "必须独立隔离 APPDATA/LOCALAPPDATA")
	check(appdata.ends_with("/appdata") and localappdata.ends_with("/localappdata") and (appdata.contains("/flow_integration/") or appdata.contains("/shellstorm-verification.")), "必须使用专项或标准套件隔离目录")
	if not failures.is_empty():
		finish()
		return
	BaseManager.data = BaseData.new()
	BaseManager.save_path = "user://flow_integration_profile_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	BaseManager.force_save_failure_for_test = false
	verify_partial_delivery()
	if "--partial-delivery-only" in OS.get_cmdline_user_args():
		finish()
		return
	tower = SCENE.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = 77001199
	print("FLOW_INTEGRATION_BOOT_BEGIN")
	add_child(tower)
	print("FLOW_INTEGRATION_BOOT_ATTACHED rooms=%d" % tower._room_by_id.size())
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline and not tower._expedition_bootstrap_failed:
		if tower._room_by_id.has("room_10") and tower._main_story_gameplay_started and not tower._expedition_loading_active:
			break
		await get_tree().process_frame
	var runtime_ready := tower._room_by_id.has("room_10") and tower._main_story_gameplay_started and not tower._expedition_bootstrap_failed
	check(runtime_ready, "正式13房初始化未就绪：rooms=%d gameplay=%s" % [tower._room_by_id.size(), tower._main_story_gameplay_started])
	if not runtime_ready:
		finish()
		return
	print("FLOW_INTEGRATION_RUNTIME_READY")
	tower.set_process(false)
	check(tower._clear_drop_plans.size() == 13, "新局没有冻结13房计划")
	for room_id in ["room_04", "room_06", "room_09", "room_10"]:
		var room := tower._room_by_id[room_id] as DungeonRoom3D
		var config := tower._build_room_encounter_config(room)
		check(config["duration_sec"] == 40.0 and config["completion"] == "clear" and config.get("deadline_behavior") == "close_dispatch_and_clear" and config.get("repeat_last_stage") == true, "%s 未接40秒循环clear" % room_id)
		check(config["preparation_sec"] == 0.0 and config["freeze_player_sec"] == 1.0 and config["stages"][0]["at_sec"] == 2.0, "%s 首批必须第2秒且无准备、独立冻结1秒" % room_id)
		check(config["max_alive"] == room.encounter["max_alive"], "%s 容量未透传" % room_id)
		if room_id == "room_09":
			check(not tower._event_requires_resolution_for_clear(room), "09 频道管理者事件错误成为清房门禁")
		check(config["intermission_sec"] == room.encounter["intermission_sec"], "%s 间歇未透传" % room_id)
		check(config["min_player_distance_m"] == 6.0, "%s 安全距离未透传" % room_id)
	var room03 := tower._room_by_id["room_03"] as DungeonRoom3D
	var compiled := tower._build_room_encounter_config(room03)
	for key in {"duration_sec": 40.0, "completion": "clear", "stage_advance": "clear", "preparation_sec": 0.0, "freeze_player_sec": 1.0, "intermission_sec": 0.0, "deadline_behavior": "close_dispatch_and_clear", "repeat_last_stage": true}:
		check(compiled.get(key) == room03.encounter.get(key), "03真实配置透传丢失：%s" % key)
	check(compiled["duration_sec"] == 40.0 and compiled["stages"][0]["at_sec"] == 2.0 and compiled["preparation_sec"] == 0.0 and compiled["freeze_player_sec"] == 1.0, "03必须fixed40、首批2秒且无准备、独立冻结1秒")
	check(compiled["deadline_behavior"] == "close_dispatch_and_clear" and compiled["repeat_last_stage"] == true and compiled["intermission_sec"] == 0.0, "03截止/循环/零间歇配置错误")
	var second_fat_distance := 0.0
	for spec: Dictionary in compiled["stages"][1]["monsters"]:
		if spec.get("type") == "fat_zombie03":
			second_fat_distance = float(spec.get("min_player_distance_m", 0.0))
	check(second_fat_distance == 8.0, "03第二批胖子8m字段丢失")
	if "--event-handler-only" in OS.get_cmdline_user_args():
		await verify_event_handler_orders()
		finish()
		return
	if "--room09-clear-only" in OS.get_cmdline_user_args():
		# 保留门扇的 Tween；遭遇计时仍由本用例手动推进。
		await verify_countdown_room("room_09", COUNTDOWN_EXPECT["room_09"])
		if failures.is_empty():
			await verify_room09_legacy_seal_and_exit()
		finish()
		return
	# 仅冻结自动处理；仍使用真实场景、Host、实体、存档、门与清房奖励链。
	tower.process_mode = Node.PROCESS_MODE_DISABLED
	await enter(room03)
	tower.force_open_edge_for_test("room_02", room03.room_id)
	var entry_leaf := room03.get_door_node_towards("room_02")
	check(entry_leaf != null and entry_leaf.is_open, "03封门前真实入口门必须已开")
	check(enemies(room03).is_empty() and not room03.cleared and not tower._room_is_sealed(room03.room_id), "03踩入口前不应刷怪/清房/封门")
	_move_player_to_encounter_trigger(room03, "A")
	var trigger_hit := tower._encounter_trigger_hit(room03, tower.player.global_position)
	check(bool(trigger_hit.get("hit", false)) and str(trigger_hit.get("origin_port_id", "")) == "A", "03真实入口A几何未命中")
	tower._tick_room_encounter_triggers(0.0)
	var id := str(tower._room_encounter_active.get(room03.room_id, ""))
	check(not id.is_empty() and tower._room_is_sealed(room03.room_id), "03入口触发未启动或封门")
	if id.is_empty():
		finish()
		return
	for target in room03.door_targets.values():
		var leaf := room03.get_door_node_towards(str(target))
		check(leaf != null and not leaf.is_open, "03封门未实际关闭门扇：%s" % str(target))
	tower._encounter_event_director.tick(0.0)
	check(enemies(room03).is_empty() and tower.get_encounter_event_snapshot(id).get("alert_phase") == "trigger_freeze" and float(tower.get_encounter_event_snapshot(id).get("alert_remaining_sec", -1.0)) == 0.0, "03起点应无怪且处于触发冻结相位")
	# 触发即封门并进入1秒独立冻结：冻结期间不推进battle时钟、不派发，结束后才发声警报。
	tower._encounter_event_director.tick(1.0)
	check(is_equal_approx(float(tower.get_encounter_event_snapshot(id).get("elapsed", -1.0)), 0.0), "03冻结期推进了battle时钟")
	tower._encounter_event_director.tick(1.99)
	check(enemies(room03).is_empty(), "03真实首批在1.99秒提前生成")
	var before_first := disk_round_trip(tower.build_runtime_save_snapshot())
	check(before_first["world_state"]["room_encounter_flow"]["active"].get(room03.room_id) == id, "03首批前active未保存")
	check(tower._restore_runtime_world_save_snapshot(before_first), "03首批前正式恢复失败")
	check(enemies(room03).is_empty() and is_equal_approx(float(tower.get_encounter_event_snapshot(id).get("elapsed", -1.0)), 1.99), "03首批前恢复重刷或重置时钟")
	tower._encounter_event_director.tick(0.01)
	check(enemies(room03).size() == 15, "03第2秒真实首批必须15只")
	var total := 0
	var peak := 0
	var persistent_ids := {}
	var kills_before := tower._kills
	# 40秒窗口按「清批推进」模拟。本轮 cap 为 30，末模板分两批。
	# 36 只模板按 30、6 发出，完整重复一次。
	for wave in 7:
		var batch := enemies(room03)
		var expected: int = [15, 21, 27, 30, 6, 30, 6][wave]
		check(batch.size() == expected, "03真实第%d批应%d只，实际%d" % [wave + 1, expected, batch.size()])
		check(batch.size() <= 30, "03真实第%d批超过存活上限30：%d" % [wave + 1, batch.size()])
		total += batch.size()
		peak = maxi(peak, batch.size())
		for actor: Enemy3D in batch:
			check(not persistent_ids.has(actor.get_persistent_id()), "03末批循环重用真实实体身份")
			persistent_ids[actor.get_persistent_id()] = true
		if wave == 1:
			var fat_count := 0
			for actor: Enemy3D in batch:
				if actor.enemy_kind == "fat_zombie03":
					fat_count += 1
					check(Vector2(actor.global_position.x - tower.player.global_position.x, actor.global_position.z - tower.player.global_position.z).length() >= second_fat_distance, "03第二批胖子真实落点不足8m")
			check(fat_count == 1, "03第二批必须真实生成1只胖子")
		if wave in [1, 3]:
			var elapsed := float(tower.get_encounter_event_snapshot(id).get("elapsed", -1.0))
			var spawned := int(tower.get_encounter_event_snapshot(id).get("spawned", -1))
			var identities: Array = []
			for actor: Enemy3D in batch:
				identities.append(actor.get_persistent_id())
			identities.sort()
			var saved := disk_round_trip(tower.build_runtime_save_snapshot())
			check(tower._restore_runtime_world_save_snapshot(saved), "03在场/重复末批正式恢复失败")
			tower._encounter_event_director.tick(0.0)
			var restored_ids: Array = []
			for actor: Enemy3D in enemies(room03):
				restored_ids.append(actor.get_persistent_id())
			restored_ids.sort()
			check(restored_ids == identities and int(tower.get_encounter_event_snapshot(id).get("spawned", -1)) == spawned, "03恢复在场批次重发/换身份")
			check(is_equal_approx(float(tower.get_encounter_event_snapshot(id).get("elapsed", -1.0)), elapsed) and tower._room_encounter_active.get(room03.room_id) == id and tower._room_is_sealed(room03.room_id), "03恢复丢时钟/active/封门")
		print("FLOW_INTEGRATION_ROOM03_BATCH wave=%d live=%d total=%d" % [wave + 1, enemies(room03).size(), total])
		if wave == 6:
			break
		# clear_live只释放节点、不通知生产；此处每实体走一次正式击杀，不能再手动notify。
		var killed := enemies(room03)
		var kill_count := tower._kills
		for actor: Enemy3D in killed:
			tower._on_enemy_killed(actor, actor.get_enemy_data())
			actor.free()
		check(tower._kills == kill_count + killed.size() and enemies(room03).is_empty(), "03真实清批重复/漏记击杀")
		check(not room03.cleared and tower._room_is_sealed(room03.room_id), "03截止前清空不得清房解封")
		tower._encounter_event_director.tick(6.0)
	var kept_alive := enemies(room03).size()
	# 7 批 = 15 / 21 / 27 / 30+6（末模板首次）/ 30+6（末模板循环）；最后一批留在场上交给截止。
	check(total == 135 and peak == 30 and kept_alive == 6, "03七批累计/峰值/截止前残怪应为135/30/6：%d/%d/%d" % [total, peak, kept_alive])
	var pre_deadline := tower.get_encounter_event_snapshot(id)
	tower._encounter_event_director.tick(39.99 - float(pre_deadline.get("elapsed", 0.0)))
	check(not bool(tower.get_encounter_event_snapshot(id).get("dispatch_closed", true)), "03截止前不应关派发")
	tower._encounter_event_director.tick(0.01)
	var expired := tower.get_encounter_event_snapshot(id)
	check(expired.get("elapsed") == 40.0 and expired.get("dispatch_closed") == true and expired.get("alert_phase") == "cleanup", "03真实40秒未关闭派发进入cleanup")
	check(expired.get("status") == "active" and enemies(room03).size() == kept_alive and not room03.cleared and tower._room_is_sealed(room03.room_id), "03截止残怪未清不得完成/解封/删除实体")
	var cleanup := disk_round_trip(tower.build_runtime_save_snapshot())
	check(tower._restore_runtime_world_save_snapshot(cleanup), "03真实cleanup恢复失败")
	tower._encounter_event_director.tick(10.0)
	check(enemies(room03).size() == kept_alive and tower.get_encounter_event_snapshot(id).get("spawned") == total and tower.get_encounter_event_snapshot(id).get("status") == "active", "03截止恢复后重发或提前完成")
	# 漏记回归（业主报告的形态：打完倒计时怪不出箱、门还锁着）：
	# 把增量账人为抬高 2，模拟自爆连杀/休眠卸载漏销，场上并没有对应实体。
	# 收口必须按真实节点重算，否则房间永远停在「还剩 2 个敌对信号」。
	tower._alive_by_room[room03.room_id] = kept_alive + 2
	tower._encounter_event_director.tick(0.1)
	check(tower.get_encounter_event_snapshot(id).get("status") == "active", "03幽灵计数不得提前收口事件")
	for actor: Enemy3D in enemies(room03):
		tower._on_enemy_killed(actor, actor.get_enemy_data())
		actor.free()
	check(tower._kills == kills_before + total, "03总击杀数必须等于实际实体数且不重复")
	print("FLOW_INTEGRATION_ROOM03_SETTLE alive_by_room=%d reserved=%d nodes=%d cleared=%s sealed=%s active=%s status=%s has_actor=%s" % [int(tower._alive_by_room.get(room03.room_id, -1)), tower._reserved_spawn_count(room03.room_id), (tower._enemy_nodes_by_room.get(room03.room_id, []) as Array).size(), room03.cleared, tower._room_is_sealed(room03.room_id), str(tower._room_encounter_active.get(room03.room_id, "")), str(tower.get_encounter_event_snapshot(id).get("status", "")), tower._has_room_clear_actor(room03.room_id)])
	check(tower.get_encounter_event_snapshot(id).get("status") == "completed" and room03.cleared and not tower._room_is_sealed(room03.room_id), "03截止残怪清零后必须completed、真实清房并解封")
	check(int(tower._alive_by_room.get(room03.room_id, -1)) == 0 and enemies(room03).is_empty(), "03清房实体/存活账未归零")
	check(int(tower.get_encounter_event_snapshot(id).get("dropped", -1)) == 0, "03全部已实到批次不得被截止作废")
	await get_tree().process_frame
	await get_tree().process_frame
	# 2026-12-02：普通箱改由**进房**点位结算，清房不再落箱（业主口径）。
	# 本用例验的是「清房结算账 + 箱子唯一实例 + 读档恢复」，**不验出箱概率** ——
	# 概率分支由 `verify_expedition03_clear_drop_rooms` 的 B 段覆盖。
	# 因此这里把该房计划强制成 `spot_chest`，再走一次正式进房入口补齐。
	_force_spot_chest_for(room03)
	tower._ensure_room_spot_chest(room03)
	check(room03.find_chest_by_id("drop_room_03") != null, "03点位箱未落地")
	var chest := room03.find_chest_by_id("drop_room_03")
	var chest_count := 0
	for candidate in get_tree().get_nodes_in_group("treasure_chest_3d"):
		if room03.is_ancestor_of(candidate) and not candidate.is_queued_for_deletion():
			chest_count += 1
	check(chest != null and chest_count == 1 and room03.get_persistent_detail_state("treasure_chests").size() == 1, "03清房必须真实实例化唯一奖励宝箱：%d" % chest_count)
	check(tower._clear_drop_settled.has(room03.room_id), "03清房奖励未结算")
	var settled := disk_round_trip(tower.build_runtime_save_snapshot())
	check(tower._restore_runtime_world_save_snapshot(settled), "03清房及箱子正式恢复失败")
	tower._encounter_event_director.tick(40.0)
	for _retry in 3:
		tower._ensure_room_spot_chest(room03)
	await get_tree().process_frame
	var restored_chest_count := 0
	for candidate in get_tree().get_nodes_in_group("treasure_chest_3d"):
		if room03.is_ancestor_of(candidate) and not candidate.is_queued_for_deletion():
			restored_chest_count += 1
	check(restored_chest_count == 1 and room03.find_chest_by_id("drop_room_03") != null and room03.get_persistent_detail_state("treasure_chests").size() == 1, "03恢复重复结算导致双箱或丢箱：%d" % restored_chest_count)
	check(room03.cleared and not tower._room_is_sealed(room03.room_id) and enemies(room03).is_empty(), "03终态恢复重封门/重刷")
	# Director恢复只保留active实例；完成事实归房间进度与fired账，不要求旧终态统计实例重建。
	check(tower.get_encounter_event_snapshot(id).is_empty() and not tower._room_encounter_active.has(room03.room_id) and tower._room_encounters_fired.has(room03.room_id), "03完成账恢复丢失或复活终态实例")
	print("FLOW_INTEGRATION_ROOM03_TIMED_DONE spawned=%d peak=%d kills=%d cleared=%s sealed=%s chest_count=%d restored_chest_count=%d failures=%d" % [total, peak, tower._kills - kills_before, room03.cleared, tower._room_is_sealed(room03.room_id), chest_count, restored_chest_count, failures.size()])
	if "--room03-timed-only" in OS.get_cmdline_user_args():
		finish()
		return
	await verify_countdown_rooms()
	if "--countdown-rooms-only" in OS.get_cmdline_user_args():
		finish()
		return
	await verify_event_handler_orders()
	await verify_box_queue()
	await verify_rewards()
	verify_production_run_identity()
	await verify_legacy_reward_migration()
	finish()


## 五个倒计时房里的另外四间（03 已在上面逐条详验）。
## 覆盖同一条链：真实门位触发 → 独立冻结 → 首批 → 清批推进（含 cap 节流余量）→
## 截止关派发并保留残怪 → 残怪清零收口；另验点位箱的唯一实例和读档恢复。
## 09 只需清完实体/休眠残怪即可解封，频道管理者交互为可选内容。
const COUNTDOWN_EXPECT := {
	"room_04": {"cap": 18, "stages": [18, 18, 27, 18]},
	"room_06": {"cap": 33, "stages": [30, 33, 48, 45]},
	"room_09": {"cap": 39, "stages": [45, 57, 72, 81]},
	"room_10": {"cap": 39, "stages": [39, 45, 54, 45]},
}

func verify_countdown_rooms() -> void:
	for room_id in COUNTDOWN_EXPECT.keys():
		await verify_countdown_room(str(room_id), COUNTDOWN_EXPECT[room_id])


func verify_countdown_room(room_id: String, expect: Dictionary) -> void:
	var room := tower._room_by_id.get(room_id) as DungeonRoom3D
	check(room != null, "%s 房间缺失" % room_id)
	if room == null:
		return
	var cap := int(expect["cap"])
	var stages: Array = expect["stages"]
	check(int(room.encounter.get("max_alive", -1)) == cap, "%s cap 漂移，期望 %d 实际 %d" % [room_id, cap, int(room.encounter.get("max_alive", -1))])
	var declared: Array = []
	for stage_value in room.encounter.get("stages", []) as Array:
		var stage_total := 0
		for monster_value in (stage_value as Dictionary).get("monsters", []) as Array:
			stage_total += int((monster_value as Dictionary).get("count", 0))
		declared.append(stage_total)
	check(declared == stages, "%s 模板漂移：%s ≠ %s" % [room_id, str(declared), str(stages)])
	# 从干净状态开跑：上一次用例可能已经动过本房。
	clear_live(room)
	tower._resolved_event_rooms.erase(room.room_id)
	tower._room_encounter_active.erase(room.room_id)
	tower._room_encounters_fired.erase(room.room_id)
	tower._room_enemy_damage_multipliers.erase(room.room_id)
	tower._event_combat_rooms.erase(room.room_id)
	room.cleared = false
	tower.set_room_seal(room.room_id, false)
	await enter(room)
	# `enter()` 会恢复房间快照；进房后再清除上一个用例的 cleared/sealed。
	room.cleared = false
	tower.set_room_seal(room.room_id, false)
	var port := room.get_connection_port_by_id("A")
	var port_target := str(port.get("target", ""))
	if not port_target.is_empty():
		tower.force_open_edge_for_test(port_target, room.room_id)
	check(enemies(room).is_empty() and not room.cleared and not tower._room_is_sealed(room.room_id), "%s 踩入口前不应刷怪/清房/封门" % room_id)
	_move_player_to_encounter_trigger(room, "A")
	tower._tick_room_encounter_triggers(0.0)
	var id := str(tower._room_encounter_active.get(room.room_id, ""))
	check(not id.is_empty() and tower._room_is_sealed(room.room_id), "%s 入口触发未启动或未封门" % room_id)
	if id.is_empty():
		return
	for target in room.door_targets.values():
		var leaf := room.get_door_node_towards(str(target))
		check(leaf != null and not leaf.is_open, "%s 封门未实际关闭门扇：%s" % [room_id, str(target)])
	# 独立冻结 1 秒：不推进 battle 时钟、不派发。
	tower._encounter_event_director.tick(1.0)
	check(is_equal_approx(float(tower.get_encounter_event_snapshot(id).get("elapsed", -1.0)), 0.0), "%s 冻结期推进了 battle 时钟" % room_id)
	tower._encounter_event_director.tick(1.99)
	check(enemies(room).is_empty(), "%s 首批在 1.99 秒提前生成" % room_id)
	tower._encounter_event_director.tick(0.01)
	var first_batch := enemies(room).size()
	var first_expected := mini(int(stages[0]), cap)
	check(first_batch == first_expected, "%s 首批应 %d 只，实际 %d" % [room_id, first_expected, first_batch])
	# 清三批：完整一批 → 下一批；超 cap 的模板会先派 cap、清空后补余量（设计口径，不是掉怪）。
	var batches: Array[int] = []
	for _wave in 3:
		var batch := enemies(room)
		if batch.is_empty():
			tower._encounter_event_director.tick(0.02)
			batch = enemies(room)
		if batch.is_empty():
			break
		batches.append(batch.size())
		check(batch.size() <= cap, "%s 单批超过 cap %d：%d" % [room_id, cap, batch.size()])
		for actor: Enemy3D in batch:
			tower._on_enemy_killed(actor, actor.get_enemy_data())
			actor.free()
		check(not room.cleared and tower._room_is_sealed(room.room_id), "%s 截止前清空不得清房解封" % room_id)
		tower._encounter_event_director.tick(2.0)
	var survivors := enemies(room).size()
	check(survivors > 0, "%s 截止前应有残怪留在场上" % room_id)
	var elapsed_before := float(tower.get_encounter_event_snapshot(id).get("elapsed", 0.0))
	tower._encounter_event_director.tick(39.99 - elapsed_before)
	check(not bool(tower.get_encounter_event_snapshot(id).get("dispatch_closed", true)), "%s 截止前不应关派发" % room_id)
	tower._encounter_event_director.tick(0.01)
	var expired := tower.get_encounter_event_snapshot(id)
	check(expired.get("elapsed") == 40.0 and expired.get("dispatch_closed") == true and expired.get("alert_phase") == "cleanup", "%s 40 秒未关派发进入 cleanup" % room_id)
	check(expired.get("status") == "active" and enemies(room).size() == survivors and not room.cleared and tower._room_is_sealed(room.room_id), "%s 截止残怪未清不得完成/解封/删实体" % room_id)
	var spawned_at_deadline := int(expired.get("spawned", -1))
	for actor: Enemy3D in enemies(room):
		tower._on_enemy_killed(actor, actor.get_enemy_data())
		actor.free()
	check(tower.get_encounter_event_snapshot(id).get("status") == "completed", "%s 残怪清零后事件未 completed" % room_id)
	check(int(tower._alive_by_room.get(room.room_id, -1)) == 0 and enemies(room).is_empty(), "%s 清房实体/存活账未归零" % room_id)
	if room_id == "room_09":
		var channel_manager := room.get_node_or_null("ChannelManagerEncounter") as ChannelManagerEncounter
		check(channel_manager != null and not bool(channel_manager.get_snapshot().get("started", false)), "09 清怪后应保留从未交谈的频道管理者")
		check(not tower._resolved_event_rooms.has(room_id), "09 没有交谈或支付，不能记作 NPC 已结算")
		check(room.cleared and not tower._room_is_sealed(room_id), "09 不交互频道管理者，清怪也须立即清房解封")
	await get_tree().process_frame
	await get_tree().process_frame
	check(room.cleared and not tower._room_is_sealed(room.room_id), "%s 收口后未清房或仍封门" % room_id)
	# 2026-12-02：普通箱改由**进房**点位结算，清房不再落箱。本段验「唯一实例 + 读档不丢」，
	# 先把计划强制成点位箱再走正式入口；出箱概率由 verify_expedition03_clear_drop_rooms 覆盖。
	_force_spot_chest_for(room)
	tower._ensure_room_spot_chest(room)
	check(room.find_chest_by_id("drop_%s" % room_id) != null, "%s 点位箱未落地" % room_id)
	var chest_count := 0
	for candidate in get_tree().get_nodes_in_group("treasure_chest_3d"):
		if room.is_ancestor_of(candidate) and not candidate.is_queued_for_deletion():
			chest_count += 1
	check(chest_count == 1, "%s 宝箱数应为 1，实际 %d" % [room_id, chest_count])
	check(tower._clear_drop_settled.has(room.room_id), "%s 清房奖励未结算" % room_id)
	var settled := disk_round_trip(tower.build_runtime_save_snapshot())
	check(tower._restore_runtime_world_save_snapshot(settled), "%s 清房及箱子恢复失败" % room_id)
	await get_tree().process_frame
	check(room.cleared and not tower._room_is_sealed(room.room_id) and enemies(room).is_empty(), "%s 恢复后重封门/重刷" % room_id)
	var restored_chests := 0
	for candidate in get_tree().get_nodes_in_group("treasure_chest_3d"):
		if room.is_ancestor_of(candidate) and not candidate.is_queued_for_deletion():
			restored_chests += 1
	check(restored_chests == 1 and room.find_chest_by_id("drop_%s" % room_id) != null, "%s 恢复后丢箱或双箱：%d" % [room_id, restored_chests])
	print("FLOW_INTEGRATION_COUNTDOWN room=%s stages=%s cap=%d batches=%s survivors=%d spawned=%d cleared=%s chest=%d" % [room_id, str(stages), cap, str(batches), survivors, spawned_at_deadline, room.cleared, restored_chests])


func verify_room09_legacy_seal_and_exit() -> void:
	var room := tower._room_by_id["room_09"] as DungeonRoom3D
	# 模拟旧版卡关快照：遭遇已完成、没有残怪，但原 NPC 门禁未解除封锁。
	var snapshot := tower.build_runtime_save_snapshot()
	var world: Dictionary = snapshot["world_state"]
	world["room_progress"][room.room_id]["cleared"] = false
	world["segment_runtime_state"][room.room_id]["cleared"] = false
	world["room_encounter_flow"]["sealed"][room.room_id] = "encounter"
	var restored := tower._restore_runtime_world_save_snapshot(disk_round_trip(snapshot))
	check(restored, "09 旧版封门快照恢复失败")
	if not restored:
		return
	await enter(room)
	check(room.cleared and not tower._room_is_sealed(room.room_id), "09 旧档重进后须补清房解封")
	check(enemies(room).is_empty() and not tower._resolved_event_rooms.has(room.room_id), "09 旧档解封不得重刷或伪造 NPC 结算")
	var exit := room.get_door_node_towards("room_10")
	check(exit != null and not exit.is_open, "09 解封不能替玩家自动开启通往 10 号房的门板")
	if exit == null:
		return
	var inside := room.global_position - exit.global_position
	inside.y = 0.0
	tower.player.global_position = exit.global_position + inside.normalized() + Vector3.UP * 0.5
	var candidate := tower.get_interaction_candidate(tower.player)
	var accepted := str(candidate.get("target_room_id", "")) == "room_10" and tower.perform_interaction(tower.player, candidate)
	check(accepted, "09 未做 NPC 事件时也应能交互去路门")
	if not accepted:
		return
	var edge := tower._edge_key(room.room_id, "room_10")
	var deadline := Time.get_ticks_msec() + 5000
	while not bool(tower._open_edges.get(edge, false)) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	check(exit.is_open and not exit.is_in_motion() and bool(tower._open_edges.get(edge, false)), "09 → 10 门扇未完成开启事务")
	print("FLOW_INTEGRATION_ROOM09_EXIT cleared=%s sealed=%s npc_resolved=%s edge_open=%s" % [room.cleared, tower._room_is_sealed(room.room_id), tower._resolved_event_rooms.has(room.room_id), tower._open_edges.get(edge, false)])


func verify_event_handler_orders() -> void:
	var room := tower._room_by_id["room_09"] as DungeonRoom3D
	var outcomes := ["CURSE", "BLESSING", "TRADE", "GAMBLE", "REVEAL", "SUMMON"]
	# 本用例人工挂旧终端，覆盖通用事件处理器的六种历史结果，不当作频道管理者交互验收。
	# 首批前或战斗中结算都不得改写编排或提前解封；09 不做任何交互的路径由倒计时用例覆盖。
	var baseline_batches: Array = []
	for event_first in [false, true]:
		for outcome in outcomes.size():
			var id: String = await prepare_countdown_room(room)
			check(not id.is_empty(), "09 踩点遭遇启动失败：%s event_first=%s" % [outcomes[outcome], event_first])
			if id.is_empty():
				continue
			var event_seed := _seed_for_outcome(outcome)
			if event_first:
				interact_event(room, event_seed)
				if outcome == 0:
					check(is_equal_approx(float(tower._room_enemy_damage_multipliers.get(room.room_id, 1.0)), 1.15), "CURSE 未保留后续波次 15% 伤害效果")
				check(not room.cleared and tower._room_has_pending_combat(room), "可选事件交互不应绕过未完成战斗：%s" % outcomes[outcome])
				check(tower._room_is_sealed(room.room_id), "战斗未完成时可选事件交互错误解封：%s" % outcomes[outcome])
			var batches := run_countdown_batches(room, 2)
			if baseline_batches.is_empty():
				baseline_batches = batches.duplicate()
			check(batches == baseline_batches, "六结果改变派发编排：%s %s ≠ %s" % [outcomes[outcome], str(batches), str(baseline_batches)])
			if not event_first:
				check(not room.cleared and tower._room_is_sealed(room.room_id), "战斗未完成时错误放行：%s cleared=%s sealed=%s resolved=%s alive=%d status=%s" % [outcomes[outcome], str(room.cleared), str(tower._room_is_sealed(room.room_id)), str(tower._resolved_event_rooms.has(room.room_id)), enemies(room).size(), str(tower.get_encounter_event_snapshot(id).get("status", ""))])
				interact_event(room, event_seed)
			check(finish_countdown_room(room, id), "09 残怪清零后未 completed：%s event_first=%s" % [outcomes[outcome], event_first])
			check(room.cleared and not tower._room_is_sealed(room.room_id), "清怪后未收口：%s event_first=%s" % [outcomes[outcome], event_first])
			check(enemies(room).is_empty(), "可选事件交互重刷已完成遭遇：%s" % outcomes[outcome])
			var spawned := int(tower.get_encounter_event_snapshot(id).get("spawned", 0))
			if event_first:
				interact_event(room, event_seed)
				check(int(tower.get_encounter_event_snapshot(id).get("spawned", 0)) == spawned and room.cleared, "重复交互重刷或撤销清房：%s" % outcomes[outcome])
			print("FLOW_INTEGRATION_EVENT_HANDLER result=%s event_first=%s batches=%s" % [outcomes[outcome], event_first, str(batches)])
			await get_tree().process_frame


## 把一间踩点房重置到「未触发」状态，再用真实门位条带触发它。
## 返回 Director 实例 id（失败为空串）。调用方必须 await（内部要进房一帧）。
func prepare_countdown_room(room: DungeonRoom3D) -> String:
	clear_live(room)
	tower._resolved_event_rooms.erase(room.room_id)
	tower._event_combat_rooms.erase(room.room_id)
	tower._room_encounter_active.erase(room.room_id)
	tower._room_encounters_fired.erase(room.room_id)
	tower._room_enemy_damage_multipliers.erase(room.room_id)
	room.cleared = false
	tower.set_room_seal(room.room_id, false)
	await enter(room)
	# 同上：进房会恢复房间快照里的 cleared/sealed，必须在之后重置。
	room.cleared = false
	tower.set_room_seal(room.room_id, false)
	var port := room.get_connection_port_by_id("A")
	var port_target := str(port.get("target", ""))
	if not port_target.is_empty():
		tower.force_open_edge_for_test(port_target, room.room_id)
	_move_player_to_encounter_trigger(room, "A")
	tower._tick_room_encounter_triggers(0.0)
	var id := str(tower._room_encounter_active.get(room.room_id, ""))
	if id.is_empty():
		return ""
	# 走完 1 秒触发冻结，回到 battle 起点。
	tower._encounter_event_director.tick(1.0)
	return id


## 推进 count 批：首批等第 2 秒，之后每清一批推进下一批。返回每批真实只数。
func run_countdown_batches(room: DungeonRoom3D, count: int) -> Array:
	var sizes: Array = []
	tower._encounter_event_director.tick(1.99)
	tower._encounter_event_director.tick(0.01)
	for _index in count:
		var batch := enemies(room)
		if batch.is_empty():
			break
		sizes.append(batch.size())
		for actor: Enemy3D in batch:
			tower._on_enemy_killed(actor, actor.get_enemy_data())
			actor.free()
		tower._encounter_event_director.tick(2.0)
	return sizes


## 推到 40 秒截止 → 残怪留在场上 → 清零 → 返回是否 completed。
func finish_countdown_room(room: DungeonRoom3D, id: String) -> bool:
	var elapsed := float(tower.get_encounter_event_snapshot(id).get("elapsed", 0.0))
	tower._encounter_event_director.tick(maxf(0.0, 39.99 - elapsed))
	tower._encounter_event_director.tick(0.01)
	for actor: Enemy3D in enemies(room):
		tower._on_enemy_killed(actor, actor.get_enemy_data())
		actor.free()
	tower._encounter_event_director.tick(0.1)
	return str(tower.get_encounter_event_snapshot(id).get("status", "")) == "completed"


## 找到能让 `_rng.randi_range(0, 5)` 掷出指定结果的事件种子。
func _seed_for_outcome(outcome: int) -> int:
	var probe := RandomNumberGenerator.new()
	for candidate in 1000:
		probe.seed = candidate
		if probe.randi_range(0, 5) == outcome:
			return candidate
	return 0

func interact_event(room: DungeonRoom3D, event_seed: int) -> void:
	var station := room.ensure_required_service_station()
	check(station != null, "正式终端缺失")
	if station == null:
		return
	tower._rng.seed = event_seed
	station._player_in_range = true
	check(station.perform_interaction(tower.player, {}), "正式终端交互拒绝")
	check(tower._resolved_event_rooms.has(room.room_id), "正式handler未登记事件结算")


func interact_channel_manager_for_test(room: DungeonRoom3D) -> void:
	var encounter := tower.get_node_or_null("ChannelManagerEncounter")
	if encounter == null:
		encounter = room.get_node_or_null("ChannelManagerEncounter")
	check(encounter != null, "频道管理者实例缺失")
	if encounter == null:
		return
	# The channel manager's interaction is intentionally asynchronous and UI-bound.
	# This test invokes the same provider protocol, then drives DialogueUI like a player
	# pressing E/advance, and grants the already-earned run currency only in the fixture.
	GameManager.currency = 2000
	GameManager.currency_changed.emit(GameManager.currency)
	var actor := encounter.get_node_or_null("ChannelManagerNPC") as Node3D
	if actor != null:
		tower.player.global_position = actor.global_position + Vector3(0.0, 0.5, 2.0)
	var candidate := encounter.call("get_interaction_candidate", tower.player) as Dictionary
	check(not candidate.is_empty(), "频道管理者没有交互候选")
	if candidate.is_empty():
		return
	check(bool(encounter.call("perform_interaction", tower.player, candidate)), "频道管理者首次交互拒绝")
	var dialogue := get_node_or_null("/root/DialogueUI")
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline and not bool(encounter.call("has_dialogue_choices")):
		if dialogue != null and bool(dialogue.call("is_active")):
			dialogue.call("advance")
		await get_tree().process_frame
	check(bool(encounter.call("has_dialogue_choices")), "频道管理者未到达支付选项")
	if not bool(encounter.call("has_dialogue_choices")):
		return
	var pay_button := encounter.get("_pay_button") as Button
	check(pay_button != null, "频道管理者支付按钮缺失")
	if pay_button == null:
		return
	pay_button.pressed.emit()
	deadline = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline and not bool(encounter.call("get_snapshot").get("paid", false)):
		if dialogue != null and bool(dialogue.call("is_active")):
			dialogue.call("advance")
		await get_tree().process_frame
	check(bool(encounter.call("get_snapshot").get("paid", false)), "频道管理者支付后未完成事件")
	check(int(GameManager.currency) == 1000, "频道管理者支付未扣1000局内金币")
	check(tower._resolved_event_rooms.has(room.room_id), "频道管理者事件未登记结算")

func verify_partial_delivery() -> void:
	var host := DeliveryProbe.new()
	host.run_seed = 77001199
	host.visual_theme = DungeonTheme3D.new()
	var room := DungeonRoom3D.new()
	room.room_id = "flow_integration_delivery"
	add_child(room)
	var drop := {"kind": "none", "grants": [{"item_id": "item_battery_s", "count": 1}, {"item_id": "item_health_potion", "count": 1}], "additional_weapon": {"weapon_id": "weapon_rifle", "grade": "purple", "bullet_module_id": "mod_bullet_standard"}}
	host._apply_clear_drop(room, drop, "flow_integration_partial")
	check(host.delivered.size() == 1 and not host._clear_drop_settled.has(room.room_id), "部分失败提前结算或重复交付")
	var world := {}
	host._export_flow_integration_state(world)
	var restored := DeliveryProbe.new()
	restored.run_seed = host.run_seed
	restored.visual_theme = host.visual_theme
	restored._import_flow_integration_state(JSON.parse_string(JSON.stringify(world)))
	restored.budget = 10
	restored._apply_clear_drop(room, drop, "flow_integration_partial")
	check(restored.delivered.size() == 2 and restored._clear_drop_settled.has(room.room_id), "部分失败恢复未只补剩余物资")
	var first_weapon := restored.delivered.back() as Dictionary
	check(str(first_weapon["item"].get("drop_grade", "")) == "purple", "分账恢复追加枪不是紫品")
	restored._apply_clear_drop(room, drop, "flow_integration_partial")
	check(restored.delivered.size() == 2, "恢复后重复发枪")
	host.free()
	restored.free()
	room.free()

func _move_player_to_encounter_trigger(room: DungeonRoom3D, port_id: String) -> void:
	var triggers := ENCOUNTER_TRIGGER_SPEC.normalize(room.encounter.get("trigger", null))
	for entry: Dictionary in triggers:
		var shape := str(entry.get("shape", ""))
		if shape == "box" and str(entry.get("origin_port_id", "")) == port_id:
			var center: Array = entry.get("center_m", [0.0, 0.0]) as Array
			tower.player.global_position = room.to_global(Vector3(float(center[0]), 0.5, float(center[1])))
			return
		if shape == "door_entries":
			var port := room.get_connection_port_by_id(port_id)
			if port.is_empty():
				continue
			var point: Array = port.get("position_m", [0.0, 0.0]) as Array
			var outward: Array = port.get("outward", [0.0, 0.0]) as Array
			var inset := float(entry.get("inset_m", 0.0)) + float(entry.get("depth_m", 1.0)) * 0.5
			tower.player.global_position = room.to_global(Vector3(float(point[0]) - float(outward[0]) * inset, 0.5, float(point[1]) - float(outward[1]) * inset))
			return
	# Deliberate failure guard: a declared trigger must have a testable route.
	push_error("FLOW_INTEGRATION_TRIGGER_MOVE_FAILED room=%s port=%s" % [room.room_id, port_id])


func enter(room: DungeonRoom3D, port_id := "") -> void:
	tower.player.current_hp = tower.player.max_hp
	room.ensure_shell_built()
	room.ensure_detail_built()
	var pos := Vector2.ZERO
	if not port_id.is_empty():
		var port := room.get_connection_port_by_id(port_id)
		pos = room._placement_vec2(port.position_m) - room._placement_vec2(port.outward) * 3.5
	tower.player.global_position = room.to_global(Vector3(pos.x, 0.5, pos.y))
	tower.force_enter_room_for_test(room.room_id)
	await get_tree().physics_frame

func enemies(room: DungeonRoom3D) -> Array:
	var out: Array = []
	for enemy in tower._enemy_nodes_by_room.get(room.room_id, []):
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.ai_state != "dead":
			out.append(enemy)
	return out

func clear_live(room: DungeonRoom3D) -> void:
	for enemy in enemies(room):
		MonsterAIManager.unregister_enemy(enemy)
		enemy.free()
	tower._enemy_nodes_by_room[room.room_id] = []
	tower._alive_by_room[room.room_id] = tower._reserved_spawn_count(room.room_id)

func disk_round_trip(snapshot: Dictionary) -> Dictionary:
	var file := FileAccess.open("user://flow_integration_snapshot.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(snapshot))
	file.close()
	return JSON.parse_string(FileAccess.get_file_as_string("user://flow_integration_snapshot.json")) as Dictionary

func verify_box_queue() -> void:
	var room := tower._room_by_id["room_01"] as DungeonRoom3D
	await enter(room)
	clear_live(room)
	# 两次请求共用冻结配置，玩家占住全部授权盒候选时只能留队列。
	var frozen_waves := tower._spawn_box_waves(room, 1, 0)
	check(not frozen_waves.is_empty(), "普通盒没有正式冻结编成")
	if frozen_waves.is_empty():
		return
	var config := (frozen_waves[0][0] as Dictionary).duplicate(true)
	var authorized: Array = config.get("spawn_safe_candidates", [])
	check(not authorized.is_empty(), "正式盒编成未保留授权候选")
	var candidate := room.choose_safe_spawn_position(Vector3.INF, 0.0, [], authorized)
	check(bool(candidate.get("ok", false)), "盒测试没有合法候选")
	if not bool(candidate.get("ok", false)):
		return
	var point: Vector3 = candidate["position"]
	tower.player.global_position = point
	config["spawn_position"] = point
	config["spawn_delay_sec"] = 0.0
	config["spawn_safe_candidates"] = [point]
	config["spawn_min_player_distance_m"] = 6.0
	config["persistent_id"] = "flow_integration:box_wait"
	var configs: Array[Dictionary] = [config]
	check(tower._spawn_enemy_batch(room, configs, true) == 1, "临时无点没有预约")
	check(enemies(room).is_empty(), "临时无点仍刷脚下")
	var requests := tower._pending_delayed_spawns[room.room_id] as Array
	check(not requests.is_empty(), "临时无点丢失队列")
	if requests.is_empty():
		return
	var serial := int(requests.back()["serial"])
	tower._on_delayed_spawn_timeout(room.room_id, serial)
	check(not requests.is_empty() and enemies(room).is_empty(), "到点未复验距离")
	tower.player.global_position = point + Vector3(12, 0, 0)
	tower._on_delayed_spawn_timeout(room.room_id, serial)
	check(enemies(room).size() == 1, "让出空间后未补发")
	if enemies(room).size() == 1:
		check(enemies(room)[0].global_position.is_equal_approx(point), "盒内候选被吸附/回退")
		check(enemies(room)[0].get_persistent_id() == "flow_integration:box_wait", "延迟怪重掷身份")
	clear_live(room)


## 把该房的冻结计划强制成点位箱（本用例只验落地与幂等，不验出箱概率）。
## 概率分支由 `verify_expedition03_clear_drop_rooms` 覆盖；这里若拿到 `none` 计划，
## 幂等账会直接把后续调用短路，所以必须同时清掉已结算的交付账。
func _force_spot_chest_for(room: DungeonRoom3D) -> void:
	var plans: Dictionary = tower._clear_drop_plans
	var plan: Dictionary = (plans.get(room.room_id, {}) as Dictionary).duplicate(true)
	plan["kind"] = "spot_chest"
	plan["spot_index"] = 0
	var chest: Dictionary = (plan.get("chest", {}) as Dictionary).duplicate(true)
	if chest.is_empty():
		chest = {
			"id": "drop_%s" % room.room_id,
			"chest_tier": "normal",
			"quality": "common",
			"reward_pool_id": "loot_floor_1_2",
			"drop_count": 2,
			"source_room_id": room.room_id,
			"fate_card_chance": 0.0,
		}
	plan["chest"] = chest
	plans[room.room_id] = plan
	(tower._clear_drop_settled as Dictionary).erase(room.room_id)
	(tower._clear_drop_delivery as Dictionary).erase(room.room_id)

func verify_rewards() -> void:
	var room := tower._room_by_id["room_07"] as DungeonRoom3D
	# 2026-12-02：普通箱在**进房**结算。要验「落地与幂等」，必须在进房**之前**冻结点位箱计划 ——
	# 否则进房那次会按 33% 掷成 `none`，或者先结算一次、下面再手动补一次就变成双发
	# （实测 400 弹药 / 2 血包 / 2 把枪，正是这条顺序踩出来的）。
	_force_spot_chest_for(room)
	# 从 06 侧进房，避免传送到阵地中央占掉整片合法候选。
	await enter(room, "A")
	for frame in range(60):
		if not tower._has_budgeted_preplaced(room.room_id):
			break
		tower._tick_preplaced_spawn_budget()
		await get_tree().process_frame
	check(enemies(room).size() == 60, "07 从入口进房未到齐 60 只，实际 %d" % enemies(room).size())
	clear_live(room)
	room.cleared = true
	tower._ensure_room_spot_chest(room)
	check(tower._clear_drop_settled.has(room.room_id), "07追加奖励未完成")
	var ledger := tower._clear_drop_delivery.get(room.room_id, {}) as Dictionary
	for channel in ["chest", "grants", "additional_weapon", "item"]:
		check(bool(ledger.get("%s_done" % channel, false)), "07%s分账未完成" % channel)
	var pickups: Array = []
	for pickup in get_tree().get_nodes_in_group("ground_loot_3d"):
		if room.is_ancestor_of(pickup):
			pickups.append(pickup)
	var batteries := 0
	var potions := 0
	var guns := 0
	for pickup: GroundLootPickup3D in pickups:
		var item := pickup.item_data
		if str(item.get("id", "")) == "item_battery_s":
			batteries += int(item.get("count", 0))
		if str(item.get("id", "")) == "item_health_potion":
			potions += int(item.get("count", 0))
		if str(item.get("id", "")) == "weapon_rifle":
			guns += 1
			check(str(item.get("drop_grade", "")) == "purple", "07不是紫枪")
			check(str(item).contains("mod_bullet_standard"), "07不是标准弹")
	check(batteries == 1 and potions == 1 and guns == 1, "07小包/枪实际数量错误 %d/%d/%d" % [batteries, potions, guns])
	tower._ensure_room_spot_chest(room)
	var count := 0
	for pickup in get_tree().get_nodes_in_group("ground_loot_3d"):
		if room.is_ancestor_of(pickup):
			count += 1
	check(count == pickups.size(), "07重复结算双发")
	check(room.get_persistent_detail_state("treasure_chests").size() == 1, "07双箱")
	var reward_save := disk_round_trip(tower.build_runtime_save_snapshot())
	check(tower._restore_runtime_world_save_snapshot(reward_save), "07实际奖励读档失败")
	tower._ensure_room_spot_chest(room)
	var after_restore := 0
	for pickup in get_tree().get_nodes_in_group("ground_loot_3d"):
		if room.is_ancestor_of(pickup) and not pickup.is_queued_for_deletion():
			after_restore += 1
	check(after_restore == pickups.size() and room.get_persistent_detail_state("treasure_chests").size() == 1, "07读档后双箱/双枪/双小包")
	print("FLOW_INTEGRATION_ROOM07 batteries=%d potions=%d guns=%d pickups=%d" % [batteries, potions, guns, after_restore])
	check(tower._fate_economy.price_index_for_room("room_02") == 2, "02来源报价序号不正确")
	check(not tower._show_door_fate_choices("pickup", "flow_integration:unknown", {"source_room_id": "unknown"}), "未知来源没有拒绝offer")

func verify_production_run_identity() -> void:
	var room := tower._room_by_id["room_07"] as DungeonRoom3D
	var original_run := tower._run_id
	var original_delivery := tower._clear_drop_delivery.duplicate(true)
	var original_settled := tower._clear_drop_settled.duplicate(true)
	var inventory_before := tower._inventory.get_slots_snapshot().duplicate(true)
	var chest := TreasureChest3D.new()
	chest.configure({"id": "identity_production_chest", "chest_tier": "normal", "source_room_id": room.room_id, "guaranteed_items": [{"item_id": "weapon_rifle", "count": 1, "grade": "blue", "bullet_module_id": "mod_bullet_standard"}]})
	var drop := {"kind": "none", "additional_weapon": {"weapon_id": "weapon_rifle", "grade": "purple", "bullet_module_id": "mod_bullet_standard"}}
	var first_chest: Array = []
	var first_extra: Array = []
	var identities: Array = []
	for run_id in ["flow_identity_run_a", "flow_identity_run_b"]:
		tower._run_id = run_id
		var grants := tower._resolve_chest_grants(room, chest)
		check(grants == tower._resolve_chest_grants(room, chest), "生产箱同run重试奖励/身份改变")
		var chest_ids := weapon_identities(grants)
		check(chest_ids.size() == 1, "生产箱未生成保底枪")
		# 仅注入交付失败；解析仍走未覆盖的生产Dungeon._apply_clear_drop。
		var delivery_host := DeliveryProbe.new()
		delivery_host.run_seed = tower.run_seed
		delivery_host._run_id = tower._run_id
		delivery_host.visual_theme = tower.visual_theme
		delivery_host.budget = 0
		var detached := DungeonRoom3D.new()
		detached.room_id = "identity_production_extra"
		add_child(detached)
		delivery_host._apply_clear_drop(detached, drop, "identity_production_event")
		var ledger := delivery_host._clear_drop_delivery[detached.room_id] as Dictionary
		var pending := (ledger.get("additional_weapon_pending", []) as Array).duplicate(true)
		check(pending.size() == 1, "真实追加解析未保留pending")
		delivery_host._apply_clear_drop(detached, drop, "identity_production_event")
		check(ledger["additional_weapon_pending"] == pending, "追加枪同run失败重试重解析")
		var extra_ids := weapon_identities(pending)
		check(extra_ids.size() == 1, "真实追加解析未生成枪")
		identities.append([chest_ids, extra_ids])
		if run_id == "flow_identity_run_a":
			first_chest = grants.duplicate(true)
			first_extra = pending.duplicate(true)
		else:
			check(without_weapon_identity(first_chest) == without_weapon_identity(grants), "runID改变箱子随机流")
			check(without_weapon_identity(first_extra) == without_weapon_identity(pending), "runID改变追加枪随机流")
		# 即便宿主run身份变化，旧冻结pending也必须原样补发。
		delivery_host._run_id = "different_host_after_freeze"
		delivery_host._apply_clear_drop(detached, drop, "identity_production_event")
		check(ledger["additional_weapon_pending"] == pending, "旧追加pending因runID改变被重解析")
		delivery_host.free()
		detached.free()
	check(identities[0][0] != identities[1][0] and identities[0][1] != identities[1][1], "生产调用同seed跨run枪身份碰撞")
	var frozen_chest := TreasureChest3D.new()
	frozen_chest.configure({"id": "legacy_identity_explicit", "grants": first_chest})
	check(tower._resolve_chest_grants(room, frozen_chest) == first_chest, "旧明确grants被按新run解析")
	frozen_chest.free()
	var saved_pending := room.get_pending_chest_grants()
	room.set_pending_chest_grants("identity_old_pending", {"grants": first_chest, "status": "mimic_alive", "position": [0, 0, 0]})
	var snapshot := disk_round_trip(tower.build_runtime_save_snapshot())
	var restored := snapshot["world_state"]["segment_runtime_state"][room.room_id]["pending_chest_grants"]["identity_old_pending"]["grants"] as Array
	check(restored == JSON.parse_string(JSON.stringify(first_chest)), "正式保存旧箱pending被重新解析")
	check(weapon_identities(restored) == weapon_identities(first_chest), "正式保存旧箱pending换ID")
	room.apply_runtime_detail_state({"pending_chest_grants": saved_pending})
	var old_weapon := {}
	for grant: Dictionary in first_chest:
		var item := grant.get("item", {}) as Dictionary
		if str(item.get("type", "")) == "weapon":
			old_weapon = item
	check(tower._inventory.add_item(old_weapon, 1) == 1, "旧冻结枪入包失败")
	var inventory_frozen := disk_round_trip(tower.build_runtime_save_snapshot())["inventory_slots"] as Array
	var inventory_kept := false
	for slot_value in inventory_frozen:
		if slot_value is Dictionary:
			var item := (slot_value as Dictionary).get("item", {}) as Dictionary
			if str(item.get("weapon_instance_id", "")) == str(old_weapon.get("weapon_instance_id", "")):
				inventory_kept = true
	check(inventory_kept, "正式背包存档丢失旧枪身份")
	tower._inventory.restore_slots_snapshot(inventory_before)
	check(tower._inventory.get_slots_snapshot() == inventory_before, "身份接线改动既有背包")
	tower._run_id = original_run
	tower._clear_drop_delivery = original_delivery
	tower._clear_drop_settled = original_settled
	chest.free()
	print("FLOW_INTEGRATION_PRODUCTION_RUN_IDENTITY same_run_stable=true cross_run_distinct=true rng_unchanged=true frozen_unchanged=true")

func weapon_identities(grants: Array) -> Array:
	var ids: Array = []
	for grant: Dictionary in grants:
		var item := grant.get("item", {}) as Dictionary
		if str(item.get("type", "")) == "weapon":
			ids.append([item["weapon_instance_id"], item["created_transaction_id"]])
	return ids

func without_weapon_identity(grants: Array) -> Array:
	var result := grants.duplicate(true)
	for grant: Dictionary in result:
		var item := grant.get("item", {}) as Dictionary
		item.erase("weapon_instance_id")
		item.erase("created_transaction_id")
		var nested := item.get("weapon_instance", {}) as Dictionary
		nested.erase("weapon_instance_id")
		nested.erase("created_transaction_id")
	return result

func verify_legacy_reward_migration() -> void:
	var legacy := disk_round_trip(tower.build_runtime_save_snapshot())
	var world := legacy["world_state"] as Dictionary
	world.erase("clear_drop_plans")
	world.erase("clear_drop_config")
	world.erase("clear_drop_delivery")
	world.erase("clear_drop_settled")
	for room_id in world["segment_runtime_state"]:
		var saved_room := world["segment_runtime_state"][room_id] as Dictionary
		saved_room.erase("clear_drop_plan")
		for saved_chest: Dictionary in (saved_room.get("treasure_chests", {}) as Dictionary).values():
			var old_config := saved_chest.get("config", {}) as Dictionary
			old_config.erase("fate_card_chance")
			old_config.erase("fate_common_offer")
	for room_id in ["room_01", "room_02", "room_10", "boss"]:
		(world["segment_runtime_state"] as Dictionary).erase(room_id)
		world["room_progress"][room_id] = {"visited": false, "cleared": false}
	check(tower._restore_runtime_world_save_snapshot(legacy), "旧档迁移拒绝")
	var frozen := JSON.stringify(tower._clear_drop_plans)
	check(tower._clear_drop_plans.size() == 13, "旧档停发全部奖励")
	var guarantees := 0
	for room_id in tower._clear_drop_plans:
		var drop := tower._clear_drop_plans[room_id] as Dictionary
		check((drop.get("grants", []) as Array).is_empty() and (drop.get("additional_weapon", {}) as Dictionary).is_empty(), "旧档追加新小包或紫枪")
		var config := drop.get("chest", {}) as Dictionary
		check(not bool(config.get("fate_common_offer", false)), "旧档补新普通候选保底")
		if room_id != "boss":
			# 2026-12-02 起宝箱不再产命运卡：旧档迁移出来的箱子也必须写 0，
			# 缺键按 0 处理（`ChestRewardService.FATE_CHANCE = 0`），不能回到旧的 30%。
			check(float(config.get("fate_card_chance", 0.0)) == 0.0, "旧箱被恢复成会掉命运卡")
		for item: Dictionary in config.get("guaranteed_items", []):
			check(not item.has("bullet_module_id"), "旧首枪被强制标准弹")
			if str(item.get("item_id", "")).begins_with("weapon_"):
				guarantees += 1
	check(guarantees == 1, "历史首枪保底丢失")
	check(tower._restore_runtime_world_save_snapshot(legacy) and JSON.stringify(tower._clear_drop_plans) == frozen, "旧迁移重试重掷结果")
	var explicit_frozen := legacy.duplicate(true)
	explicit_frozen["world_state"]["segment_runtime_state"]["room_10"] = {"clear_drop_plan": {"kind": "chest", "chest": {"id": "drop_room_10", "chest_tier": "normal", "mimic": false, "quality": "epic"}, "grants": [], "additional_weapon": {}}}
	check(tower._restore_runtime_world_save_snapshot(explicit_frozen), "历史冻结计划恢复失败")
	check(tower._clear_drop_plans["room_10"]["chest"]["quality"] == "epic", "旧冻结箱被新配置覆盖")
	var settled := legacy.duplicate(true)
	settled["world_state"]["clear_drop_settled"] = {"room_10": true}
	check(tower._restore_runtime_world_save_snapshot(settled) and tower._clear_drop_settled.has("room_10"), "旧settled账被清掉")
	check(tower._restore_runtime_world_save_snapshot(legacy), "迁移矩阵恢复失败")
	var ordinary := tower._room_by_id["room_10"] as DungeonRoom3D
	# 迁移矩阵把已清房的账标成「已兑现」（旧档确实交付过）；要验「旧箱还能落地」，
	# 必须显式清掉这本账，否则 `_ensure_room_spot_chest()` 会按幂等直接短路。
	(tower._clear_drop_settled as Dictionary).erase(ordinary.room_id)
	(tower._clear_drop_delivery as Dictionary).erase(ordinary.room_id)
	await enter(ordinary)
	clear_live(ordinary)
	ordinary.cleared = true
	# 2026-12-02：`_ensure_room_clear_drop()` 已随「清房不再掉普通箱」退役。
	# 旧档冻结的 `kind == "chest"` 计划仍由进房点位入口走同一条 `_apply_clear_drop()` 交付，
	# 所以这里改走 `_ensure_room_spot_chest()` —— 它正是旧箱在现口径下的唯一交付入口。
	tower._ensure_room_spot_chest(ordinary)
	check(ordinary.find_chest_by_id("drop_room_10") != null, "旧未清普通房原箱缺失")
	var delivered := tower._clear_drop_delivery.get(ordinary.room_id, {}) as Dictionary
	check((delivered.get("grants_pending", []) as Array).is_empty() and (delivered.get("additional_weapon_pending", []) as Array).is_empty(), "旧普通房追加新奖励")
	var boss := tower._room_by_id["boss"] as DungeonRoom3D
	# 前面把 room_10 清掉后，flow 关卡会自动推开去 Boss 的门并**预刷** Boss 房；
	# 本用例要验的是「旧档恢复后进 Boss 房会重新生成正式 Boss」，不是那个预刷。
	# 不先清掉预刷状态，`_on_room_entered` 会走「已刷过 ⇒ 只修进度」分支，考的是错的东西。
	tower._spawned_rooms.erase(boss.room_id)
	tower._reserved_room_spawns.erase(boss.room_id)
	tower._room_wave_queues[boss.room_id] = []
	tower._room_wave_totals.erase(boss.room_id)
	clear_live(boss)
	await enter(boss)
	tower.force_main_story_for_test = true
	BaseManager.data.main_story = MainStoryProgress.default_state()
	var boss_actor: Enemy3D = null
	for actor: Enemy3D in enemies(boss):
		if actor.enemy_kind == "boss":
			boss_actor = actor
			break
	check(boss_actor != null, "旧档正式Boss实体未生成")
	if boss_actor == null:
		print("FLOW_INTEGRATION_BOSS_DIAG cleared=%s enemies=%d blocked=%s fired=%s alive=%s sealed=%s streamed=%s placements=%d encounter_keys=%s" % [
			boss.cleared, enemies(boss).size(), str(tower._room_spawn_blocked.has(boss.room_id)),
			str(tower._room_encounters_fired.has(boss.room_id)), str(tower._alive_by_room.get(boss.room_id, -1)),
			str(tower._room_is_sealed(boss.room_id)), str(boss.is_streamed()), boss.spawn_placements.size(),
			str(boss.encounter.keys()),
		])
	if boss_actor == null:
		return
	tower._on_enemy_killed(boss_actor, boss_actor.get_enemy_data())
	clear_live(boss)
	await get_tree().process_frame
	await get_tree().process_frame
	var chest := boss.find_chest_by_id("drop_boss")
	check(chest != null and chest.chest_tier == "advanced", "旧Boss阵亡不掉高级箱")
	if chest == null:
		return
	check(not chest.mimic, "旧首通Boss箱拟态吞钥匙")
	var story_before := BaseManager.get_main_story_snapshot()
	BaseManager.force_save_failure_for_test = true
	tower._on_chest_open_requested(boss, chest)
	check(not chest.is_opened() and BaseManager.get_main_story_snapshot() == story_before, "旧Boss领取失败未保留原箱/钥匙")
	BaseManager.force_save_failure_for_test = false
	chest._player_in_range = true
	check(chest.perform_interaction(tower.player, {}), "旧Boss真实开箱交互失败")
	check(chest.is_opened(), "旧Boss箱未提交已开")
	check(MainStoryProgress.key_state(BaseManager.get_main_story_snapshot(), MainStoryProgress.KEY_RARE_EARTH) == MainStoryProgress.STATE_ACQUIRED, "旧Boss主线钥匙链丢失")
	await get_tree().create_timer(chest.get_open_burst_delay() + 0.1, false).timeout
	var opened := disk_round_trip(tower.build_runtime_save_snapshot())
	(opened["world_state"] as Dictionary).erase("clear_drop_plans")
	check(tower._restore_runtime_world_save_snapshot(opened), "已开旧Boss箱恢复失败")
	tower._ensure_boss_chest_drop(boss.room_id)
	check(boss.find_chest_by_id("drop_boss") == chest and chest.is_opened() and boss.get_persistent_detail_state("treasure_chests").size() == 1, "旧已开Boss箱重刷")
	var revision := BaseManager.data.save_revision
	tower._on_chest_open_requested(boss, chest)
	check(BaseManager.data.save_revision == revision, "旧已领钥匙重复写盘发奖")
	check(tower._legacy_boss_reward_claimed(), "本局钥匙来源未识别为已领取")
	var key_record := BaseManager.data.main_story["keys"][MainStoryProgress.KEY_RARE_EARTH] as Dictionary
	key_record["acquired_source"]["runtime_run_id"] = "previous_run"
	check(not tower._legacy_boss_reward_claimed(), "前局已领钥匙错误取消本局Boss战利品")
	print("FLOW_INTEGRATION_LEGACY normal_chest=true opening_weapon=%d boss_key_acquired=true opened_no_respawn=true" % guarantees)

func finish() -> void:
	if is_instance_valid(tower):
		tower.queue_free()
	await get_tree().process_frame
	for failure in failures:
		push_error(failure)
	print("FLOW_INTEGRATION_%s checks=%d failures=%d" % ["OK" if failures.is_empty() else "FAIL", checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)
