extends Node3D
## 远征03 房间宝箱点位的**房间边界**（2026-12-02 从「清房掉落」改造）。
##
## 历史：2026-11-09 业主报障通道房地上摆着一只宝箱，根因是清房掉落把无怪房
## 也算成内容房。当时靠 `authored_layout_peaceful` 挡住。
## 现在箱子改由「进房掷三处点位」产生（`_ensure_room_spot_chest`），同一条边界必须继续守住。
##
## 这条用例守三件事，缺一条都会退化成「全绿但玩家仍看到箱子」：
##   A 无怪房（走廊 / 商店 / 前厅）：跑一遍点位入口，名下**一只箱子都不许有**；
##   B 战斗房：掷骰为 `spot_chest` 必须有箱、为 `none` 必须没有（防止整条链被静默关掉）；
##   C 固定 `chest_placements` 房只建声明数量，不被点位再加一只。
##
## 判据用 `authored_layout_peaceful`（无怪房的唯一事实所有者），**不用房型名**：
## 走廊运行时 `room_type` 是空串、商店是 `MERCHANT`、前厅是 `UPGRADE` ——
## 按房型排除必漏，这正是本次故障的形态。

const LEVEL := preload("res://scenes/ExpeditionLevel03_3D.tscn")
const SEED := 77003244
## 宝箱房恒 2 间（设计 §8）：两间 `REWARD` 各 1 只高级箱。少于 2 说明用例扫错了层。
const EXPECTED_REWARD_ROOMS := 2

var _checks := 0
var _failures := 0
var _tower: TowerDescent3D


class EntrySnapshotProbe extends Node:
	var tower: TowerDescent3D
	var captures: Array[Dictionary] = []

	func build_runtime_save_snapshot() -> Dictionary:
		var snapshot := tower.build_runtime_save_snapshot()
		captures.append({"room": snapshot.get("current_room_id"), "frame": Engine.get_process_frames()})
		return snapshot


func _ready() -> void:
	RuntimePerformanceManager.set_verification_frame_budget_override(60)
	await _run()
	print("EXP03_CLEAR_DROP checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("EXP03_CLEAR_DROP_OK")
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	_tower = LEVEL.instantiate() as TowerDescent3D
	_tower.set("test_mode", true)
	_tower.set("run_seed_override", SEED)
	add_child(_tower)
	await _settle(20)
	_tower.set_process(false)
	if "--entry-only" in OS.get_cmdline_user_args():
		await _verify_entry_idempotency()
		_tower.call("_unregister_runtime_persistence", false)
		_tower.queue_free()
		await _settle(2)
		return

	var service: RefCounted = _tower.get("_clear_drop_service") as RefCounted
	if service == null or not bool(service.call("is_configured")):
		_fail("房间点位服务未配置（clear_drops 段没生效，本用例无法验证）")
		return

	var rooms := _tower.get("_room_by_id") as Dictionary
	_check(not rooms.is_empty(), "关卡没有房间表")

	var peaceful_checked := 0
	var declared_rooms: Array[String] = []
	var combat_checked := 0
	for room_key in rooms.keys():
		var room := rooms[room_key] as DungeonRoom3D
		if room == null or not is_instance_valid(room):
			continue
		# 先逼出细节树：宝箱由 `_build_detail()` 建，不建就永远「场上没有箱子」——
		# 那是假绿（本工程在挂载门禁上踩过同形状的坑）。
		room.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
		room.ensure_detail_built()

	for room_key in rooms.keys():
		var room := rooms[room_key] as DungeonRoom3D
		if room == null or not is_instance_valid(room):
			continue
		# —— 设计期声明了宝箱的房（REWARD）：箱子必须真的建出来 ——
		if not room.chest_placements.is_empty():
			declared_rooms.append(room.room_id)
			var declared_built := room.get_treasure_chests().size()
			_check(
				declared_built == room.chest_placements.size(),
				"%s 声明 %d 只宝箱，实际建出 %d 只"
				% [room.room_id, room.chest_placements.size(), declared_built]
			)
			continue

		# —— A 无怪房：跑一遍点位入口，不许掉箱 ——
		if room.authored_layout_peaceful:
			peaceful_checked += 1
			room.cleared = true
			_tower.set("_current_room_id", room.room_id)
			_tower.call("_ensure_room_spot_chest", room)
			await _settle(2)
			var spawned := room.find_chest_by_id("drop_%s" % room.room_id)
			_check(
				spawned == null,
				"无怪房 %s（room_type=%s）被点位刷箱塞了宝箱" % [room.room_id, room.room_type]
			)
			_check(
				room.get_treasure_chests().is_empty(),
				"无怪房 %s 场上仍有 %d 只宝箱" % [room.room_id, room.get_treasure_chests().size()]
			)
			continue

		# —— B 战斗房：必须严格跟随掷骰结果（两种都验，防止一半被静默关掉）——
		if combat_checked >= 3:
			continue
		if room.room_type == "BOSS":
			continue
		combat_checked += 1
		room.cleared = true
		_tower.set("_current_room_id", room.room_id)
		_tower.call("_ensure_room_spot_chest", room)
		await _settle(2)
		var expected: Dictionary = service.call(
			"roll_room_drop", room.room_id, "content", _tower.run_seed
		)
		var chest := room.find_chest_by_id("drop_%s" % room.room_id)
		var kind := str(expected.get("kind", ""))
		if kind == "spot_chest":
			_check(chest != null, "战斗房 %s 掷骰为点位箱，场上却没有" % room.room_id)
			var spot_index := int(expected.get("spot_index", -1))
			_check(
				spot_index >= 0 and spot_index < int(expected.get("spot_count", 3)),
				"战斗房 %s 点位索引越界：%d" % [room.room_id, spot_index]
			)
		else:
			_check(kind == "none", "战斗房 %s 出现未知 kind：%s" % [room.room_id, kind])
			_check(chest == null, "战斗房 %s 掷骰不是点位箱，场上却建了一只" % room.room_id)

	_check(peaceful_checked > 0, "没有扫到任何无怪房（用例空转，判据可能写错）")
	_check(combat_checked > 0, "没有扫到任何战斗房（B 段空转）")
	_check(
		declared_rooms.size() == EXPECTED_REWARD_ROOMS,
		"宝箱房数量应为 %d，实际 %d：%s"
		% [EXPECTED_REWARD_ROOMS, declared_rooms.size(), str(declared_rooms)]
	)
	await _verify_clear_fate_delay()



## 清房命运卡必须**停 1 秒**再弹（业主 2026-12-02）。
##
## 这条钉的是 `_mark_room_cleared()` → `_queue_clear_fate_offer(..., 1.0)` 这条接线：
## 只测队列自身会漏掉「清房链根本没入队」这种半接状态，所以这里走真实清房入口。
##
## 时间点取 0.5 s 与 0.9 s 两个采样：任何一个时刻就弹，说明延迟被吃掉；
## 两个时刻都没弹、且队列里还留着这间房，1 秒契约才成立。
## 不再往下 tick 到 1.0 s —— 那一步会真的开全屏购买页，本用例不需要它。
func _verify_clear_fate_delay() -> void:
	var pending: Array = _tower.get("_pending_clear_fate_offers") as Array
	var delays: Dictionary = _tower.get("_clear_fate_offer_delays") as Dictionary
	pending.clear()
	delays.clear()
	var rooms := _tower.get("_room_by_id") as Dictionary
	var plans := _tower.get("_clear_drop_plans") as Dictionary
	var room: DungeonRoom3D
	for value in rooms.values():
		var candidate := value as DungeonRoom3D
		# 判据与上面的 B 段一致：非和平、非 Boss、无手摆箱。**不看 `room_type`** ——
		# flow 关卡战斗房的运行时类型可能是空串（走廊语义），按类型筛会一个都挑不到。
		if candidate.authored_layout_peaceful or candidate.room_type == "BOSS":
			continue
		if not candidate.chest_placements.is_empty() or candidate.room_id == "start":
			continue
		if not plans.has(candidate.room_id):
			continue
		room = candidate
		break
	if not _check(room != null, "有可用于清房命运卡延迟判定的战斗房"):
		return
	_tower.set("_current_room_id", room.room_id)
	room.cleared = false
	# 2026-12-02 业主口径：「统一成怪物清理后弹出命运卡购买界面」——
	# `_mark_room_cleared()` 现在要求本房**真出过算清房的怪**才排队。
	# 这里必须先把这本账写成 true，否则测的是「空房也该弹卡」这个已被否掉的行为。
	var engaged: Dictionary = _tower.get("_room_combat_engaged") as Dictionary
	engaged[room.room_id] = true
	_tower.call("_mark_room_cleared", room, true)
	_check(
		pending.has(room.room_id) and not bool(_tower.get("_door_fate_active")),
		"清房当帧不应弹命运卡（应先入队等 1 秒）"
	)
	# 期望值**硬编码**（业主口径就是 1 秒）。引用 `CLEAR_FATE_OFFER_DELAY_S` 会让
	# 「常量被改成 0」时断言跟着变绿 —— 本工程在伤害飘字上踩过这个坑，这里不重犯。
	_check(
		is_equal_approx(float(delays.get(room.room_id, 0.0)), 1.0),
		"清房命运卡排队时长不是 1 秒，实际 %s" % str(delays.get(room.room_id, -1.0))
	)
	_tower.call("_tick_pending_clear_fate_offer", 0.5)
	_check(
		pending.has(room.room_id) and not bool(_tower.get("_door_fate_active")),
		"0.5 秒时命运卡就弹了（延迟被吃掉）"
	)
	_tower.call("_tick_pending_clear_fate_offer", 0.4)
	_check(
		pending.has(room.room_id) and not bool(_tower.get("_door_fate_active")),
		"0.9 秒时命运卡就弹了（延迟被吃掉）"
	)
	pending.clear()
	delays.clear()
	# 反向对照：**没出过怪**的房清房后不得入队。
	# 缺这一条时，「空房/无编排战斗房进房即放行」会照样弹卡 —— 那正是本次要修的观感问题。
	var combat_free: DungeonRoom3D
	for value in rooms.values():
		var candidate := value as DungeonRoom3D
		if candidate.room_id == room.room_id or not plans.has(candidate.room_id):
			continue
		if candidate.authored_layout_peaceful or candidate.room_type == "BOSS":
			continue
		combat_free = candidate
		break
	if _check(combat_free != null, "有第二间房可用于无战斗反向对照"):
		engaged.erase(combat_free.room_id)
		_tower.set("_current_room_id", combat_free.room_id)
		combat_free.cleared = false
		_tower.call("_mark_room_cleared", combat_free, true)
		_check(
			not pending.has(combat_free.room_id),
			"没出过算清房的怪的房清房后仍排了命运卡（应只在怪物清理后弹）"
		)
		pending.clear()
		delays.clear()

func _verify_entry_idempotency() -> void:
	# 外层必须先隔离 Autoload；这里的 false 样本真实调用过房快照入口。
	if OS.get_environment("SHELLSTORM_ENTRY_ISOLATED") != "1" or not "room_entry_idempotency" in OS.get_environment("APPDATA"):
		_fail("正式过房样本未在启动前隔离")
		return
	_tower.set_physics_process(false)
	_tower.player.set_physics_process(false)
	var rooms := _tower.get("_room_by_id") as Dictionary
	var target: DungeonRoom3D
	for value in rooms.values():
		var candidate := value as DungeonRoom3D
		if candidate.room_id != "start" and candidate.authored_layout_peaceful and candidate.chest_placements.is_empty():
			target = candidate
			break
	if not _check(target != null, "有可用于真实 Area 回调的和平房"):
		return
	target.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
	await _settle(2)
	var events: Array[Dictionary] = []
	_tower.room_entered.connect(func(room): events.append({"room": room.room_id, "node": room.get_instance_id(), "frame": Engine.get_process_frames()}))
	var probe := EntrySnapshotProbe.new()
	probe.tower = _tower
	add_child(probe)
	BaseManager.register_runtime_checkpoint_provider(probe)
	_tower.test_mode = false
	_tower.set("_runtime_persistence_active", true)
	var bodies: Array[int] = []
	var notices: Array[int] = []
	target.player_entered.connect(func(_room): notices.append(Engine.get_process_frames()))
	var area := target.get_node("RoomTrigger") as Area3D
	var area_callback := func(body):
		if body == _tower.player:
			bodies.append(Engine.get_process_frames())
			if "--entry-natural" in OS.get_cmdline_user_args():
				_tower.call("_refresh_physical_location_authority")
			else:
				_tower.force_enter_room_for_test(target.room_id)
	area.body_entered.connect(area_callback)
	_tower.player.global_position = target.global_position + Vector3(0.0, 0.05, 0.0)
	await _settle(5)
	print("ENTRY_REAL_TRACE bodies=%s notices=%s events=%s captures=%s test_mode=%s" % [bodies, notices, events, probe.captures, _tower.test_mode])
	var baseline := "--entry-baseline" in OS.get_cmdline_user_args()
	var expected := 2 if baseline else 1
	_check(bodies.size() == 1 and notices.size() == 1, "真实 Area 进入与延迟通知各一次")
	_check(events.size() == expected and probe.captures.size() == expected, "双入口事件/快照次数符合预期 %d" % expected)
	if events.size() == 2:
		_check(events[0].frame == events[1].frame, "基线确为同 process frame 两次完整通知，不是继承叠计")
	area.body_entered.disconnect(area_callback)
	if not baseline:
		await _verify_entry_boundaries(target, events, probe)
	BaseManager.unregister_runtime_checkpoint_provider(probe, false)
	BaseManager.call("_finish_room_writes", true)
	_tower.test_mode = true
	_tower.set("_runtime_persistence_active", false)
	probe.queue_free()


func _verify_entry_boundaries(target: DungeonRoom3D, events: Array[Dictionary], probe: EntrySnapshotProbe) -> void:
	# 真实 Area 样本已单独取证；以下受控显式调用不混入流送重新启用 Area 的通知。
	for value in (_tower.get("_room_by_id") as Dictionary).values():
		var room := value as DungeonRoom3D
		room.player_entered.disconnect(_tower._on_room_entered)
	await _settle(2)
	events.clear()
	probe.captures.clear()
	var start := (_tower.get("_room_by_id") as Dictionary).get("start") as DungeonRoom3D
	# 真实楼梯锁判据：拒绝不能认领，解锁后同帧重试必须成功。
	var connector := Node3D.new()
	connector.set_meta("from_room_id", "start")
	connector.set_meta("to_room_id", target.room_id)
	_tower.add_child(connector)
	var edge := "entry_guard_probe"
	(_tower.get("_corridor_by_edge") as Dictionary)[edge] = connector
	(_tower.get("_open_edges") as Dictionary)[edge] = true
	(_tower.get("_vertical_arrival_open") as Dictionary)[edge] = false
	_tower.set("_current_room_id", "start")
	_tower.call("_on_room_entered", target)
	_check(events.is_empty() and probe.captures.is_empty(), "锁楼梯拒绝没有事件或检查点")
	(_tower.get("_vertical_arrival_open") as Dictionary)[edge] = true
	_tower.call("_on_room_entered", target)
	_tower.call("_on_room_entered", target)
	(_tower.get("_corridor_by_edge") as Dictionary).erase(edge)
	(_tower.get("_open_edges") as Dictionary).erase(edge)
	(_tower.get("_vertical_arrival_open") as Dictionary).erase(edge)
	connector.queue_free()
	_check(events.size() == 1 and probe.captures.size() == 1, "同帧同对象只发一次事件和检查点")
	_tower.call("_on_room_entered", start)
	_tower.call("_on_room_entered", target)
	_check(events.size() == 3 and probe.captures.size() == 3, "同帧 A→B→A 三次合法入房")
	var replacement := DungeonRoom3D.new()
	replacement.room_id = target.room_id
	replacement.room_type = target.room_type
	replacement.size_class = target.size_class
	replacement.authored_layout_peaceful = true
	# 不建第二套几何；基类入口仍必须认同 ID 的新对象。
	_tower.get_node("GeneratedRooms").add_child(replacement)
	_tower.call("_on_room_entered", replacement)
	_check(events.size() == 4 and probe.captures.size() == 4, "同 ID 新 room node 不被吞")
	_tower.call("_on_room_entered", target)
	var previous_frame := Engine.get_process_frames()
	while Engine.get_process_frames() == previous_frame:
		await get_tree().process_frame
	var before := events.size()
	_tower.call("_on_room_entered", target)
	_check(events.size() == before + 1, "下一帧同房显式重试仍进入完整修复链")
	replacement.queue_free()
	await _verify_reward_repair()


func _verify_reward_repair() -> void:
	var plans := _tower.get("_clear_drop_plans") as Dictionary
	var rooms := _tower.get("_room_by_id") as Dictionary
	var room: DungeonRoom3D
	for value in rooms.values():
		var candidate := value as DungeonRoom3D
		var plan := plans.get(candidate.room_id, {}) as Dictionary
		if not candidate.authored_layout_peaceful and candidate.room_type != "BOSS" and candidate.chest_placements.is_empty() and str(plan.get("kind", "")) == "spot_chest":
			room = candidate
			break
	if not _check(room != null, "有正式点位宝箱计划用于同房修复"):
		return
	room.cleared = true
	(_tower.get("_spawned_rooms") as Dictionary)[room.room_id] = true
	var plan := (plans[room.room_id] as Dictionary).duplicate(true)
	plans.erase(room.room_id)
	_tower.call("_on_room_entered", room)
	var count := room.get_treasure_chests().size()
	plans[room.room_id] = plan
	_tower.call("_on_room_entered", room)
	_check(room.get_treasure_chests().size() == count, "同帧重复通知不二次交付奖励")
	var frame := Engine.get_process_frames()
	while Engine.get_process_frames() == frame:
		await get_tree().process_frame
	_tower.call("_on_room_entered", room)
	_check(room.get_treasure_chests().size() == count + 1, "下一帧显式同房重试补齐缺失点位箱")
	var delivery := (_tower.get("_clear_drop_delivery") as Dictionary).duplicate(true)
	_tower.call("_on_room_entered", room)
	await _settle(2)
	_tower.call("_on_room_entered", room)
	_check(room.get_treasure_chests().size() == count + 1 and delivery == _tower.get("_clear_drop_delivery"), "同帧及跨帧修复不重复掉箱/掉落账")


func _settle(frames := 3) -> void:
	for _frame in range(frames):
		await get_tree().process_frame
		await get_tree().physics_frame


func _check(ok: bool, message: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("EXP03_CLEAR_DROP_FAIL " + message)
	return ok


func _fail(message: String) -> void:
	_checks += 1
	_failures += 1
	printerr("EXP03_CLEAR_DROP_FAIL " + message)
