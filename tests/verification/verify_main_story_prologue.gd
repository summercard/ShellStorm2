extends Node
## 正式主线开场：真实塔楼、导演和状态所有者；用移动输入走到 P2 北窗、实际下梯触发 P3。
## P4、轰鸣与 P5 使用触发区取样；无头不解码、不签镜头或人工整线，97F 另有专项。

const IDS := [MainStoryPrologue3D.INTRO_ID, MainStoryPrologue3D.CALL_ID,
	MainStoryPrologue3D.TALK_ID, MainStoryPrologue3D.FAREWELL_ID, MainStoryPrologue3D.TRAP_ID]
const RETIRED := ["nar_tower_opening_01_wake", "nar_tower_opening_02_zombies",
	"nar_tower_opening_02_lobby", "nar_tower_opening_02_1_find_owner",
	"nar_tower_opening_02_5_stairwell_blackout", "nar_tower_opening_03_base_dark", "nar_main_031_green_briefing"]
const BOOMS := ["nar_tower_opening_02_3_aftershock", "nar_tower_opening_02_2_outside_boom"]
const TOWER := preload("res://scenes/TowerDescent3D.tscn")
var _tower: TowerDescent3D
var _prologue: MainStoryPrologue3D
var _base: DungeonRoom3D
var _starts: Array[String] = []
var _reasons := {}
var _checks := 0
var _failures := 0


func _ready() -> void:
	if not _isolated():
		printerr("PROLOGUE_REFUSED: Autoload 之前必须隔离用户目录。")
		get_tree().quit(2)
		return
	_verify_data()
	NarrativeDirector.narrative_started.connect(func(id: String) -> void: _starts.append(id))
	NarrativeDirector.narrative_finished.connect(func(id: String, reason: String) -> void: _reasons[id] = reason)
	_check(bool(BaseManager.reset_game_save().get("success", false)), "正式复位清空隔离档案")
	_tower = TOWER.instantiate() as TowerDescent3D
	_tower.run_seed_override = 990199
	add_child(_tower)
	await _verify_live()
	if is_instance_valid(_tower):
		if NarrativeDirector.is_playing():
			NarrativeDirector.abort("prologue_test_ends")
		_tower.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	print("verify_main_story_prologue_%s checks=%d failures=%d" % ["OK" if _failures == 0 else "FAIL", _checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _isolated() -> bool:
	var path := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if OS.has_feature("windows"):
		var app := OS.get_environment("APPDATA").replace("\\", "/").to_lower().trim_suffix("/")
		return not app.is_empty() and path.begins_with(app + "/") and ("/probes/" in app or "shellstorm-verification." in app or "shellstorm2verification_" in path)
	return "shellstorm2verification_" in path or "main_story_resume" in path


func _verify_data() -> void:
	for id: String in IDS:
		var script := NarrativeScript3D.load_from_id(id)
		_check(script != null and script.is_valid() and not script.cues.is_empty(), id + " 正式剧本可用")
		if script != null:
			_check(str((script.presentation.get("dialogue", {}) as Dictionary).get("mode", "A")) == "A", id + " 使用现场对白")
	for id: String in RETIRED:
		var script := NarrativeScript3D.load_from_id(id)
		_check(script != null and script.is_valid() and NarrativeCatalog.is_retired(id)
			and str(script.trigger.get("kind", "")) == "manual" and not NarrativeDirector.is_armed(id), id + " 保留历史资产、退出正式触发")
	for id: String in BOOMS:
		var script := NarrativeScript3D.load_from_id(id)
		_check(script != null and script.is_valid() and NarrativeDirector.is_armed(id), id + " 仍登记真实触发点")
		if script != null:
			_check(script.cues.any(func(cue: Dictionary) -> bool: return cue.get("do") == "fx.sfx" and cue.get("name") == "boss_phase")
				and not script.cues.any(func(cue: Dictionary) -> bool: return cue.get("do") == "player.lock_input"), id + " 是轰鸣而不是旧上行锁控")


func _verify_live() -> void:
	await _until(func() -> bool: return NarrativeDirector.active_id() == IDS[0], 3.0)
	_base = _tower.get_main_story_room("facility") as DungeonRoom3D
	_prologue = _tower.get_node_or_null("MainStoryChapter3D/MainStoryPrologue3D") as MainStoryPrologue3D
	_check(_base != null and _prologue != null and NarrativeDirector.active_id() == IDS[0], "复位后正式塔楼自动触发 P1")
	if _base == null or _prologue == null or NarrativeDirector.active_id() != IDS[0]:
		return
	var player := _tower.player
	var art := _base.get_node("Art")
	var pink := art.find_child("西北紫色轮廓灯", true, false) as OmniLight3D
	var light_switch := _base.get_narrative_light_switch("east")
	var light_intent := light_switch.is_light_on()
	await _until(func() -> bool: return NarrativeDirector.active_time() >= 0.3, 1.0)
	var chair := _prologue.get("_chair") as PushableSeat3D
	_check(chair != null and chair.rider == player and player.global_position.is_equal_approx(chair.get_seat_position())
		and player.input_locked and player.get_equipped_weapon_item_for_slot(0).is_empty(), "P1 真落座、锁控、无开局赠枪")
	_check(not bool(_tower.call("is_opening_movie_active")), "P1 不另挂旧入口影片层")
	var hud := _tower.get_node_or_null("HUD") as CanvasLayer
	_check(hud != null and not hud.visible, "P1 面罩近景不显示玩法 HUD，节点仍在")
	_check(bool(_lighting(art).get("opening_lighting", false)) and _lit(art).keys() == ["workstation"] and pink != null and not pink.visible,
		"P1 只留工位，紫灯与其它通道未亮")
	_check(not light_switch.toggle_light() and light_switch.is_light_on() == light_intent, "覆盖不修改常规墙灯意图")
	if DisplayServer.get_name() == "headless":
		_check(_prologue.get("_mask_movie_player") == null, "无头不建视频播放器")
	if not await _completed(IDS[0], 34.0):
		return
	_check(not player.input_locked and not player.is_seated_on_chair() and player.is_on_floor(), "P1 真实离座并恢复玩法")
	_check(hud != null and hud.visible, "P1 完成后恢复玩法 HUD")
	_check(BaseManager.is_tutorial_completed(), "P1 收口后才消费正式新档资格")
	var window: Variant = _prologue.resolve_anchor("prologue_loft_window")
	var stairs: Variant = _prologue.resolve_anchor("prologue_stair_landing")
	_check(window is Vector3 and stairs is Vector3, "窗前与楼梯出口来自正式锚点")
	if not (window is Vector3 and stairs is Vector3):
		return
	var after_seat := player.global_position
	_move(Vector3(window.x, _base.global_position.y + 0.08, window.z))
	await _until(func() -> bool: return NarrativeDirector.active_id() == IDS[1], 0.45)
	_check(NarrativeDirector.active_id() != IDS[1], "楼下同轴不误触发窗前剧情")
	_move(after_seat)
	await _walk_to(_base.to_global(Vector3(10.45, 6.0, -7.7)), "离开椅边")
	await _walk_to(_base.to_global(Vector3(3.2, 6.0, -7.7)), "走过二楼通道")
	await _walk_to(window, "走到北窗并触发 P2", IDS[1])
	await _until(func() -> bool: return NarrativeDirector.active_id() == IDS[1] and NarrativeDirector.active_time() >= 7.7, 9.0)
	_check(NarrativeDirector.active_id() == IDS[1] and _lit(art).size() == 4 and pink.visible, "P2 真正进入窗前，四个灯位已按时间轴亮起")
	if not await _completed(IDS[1], 7.0):
		return
	for local: Vector3 in [Vector3(3.2, 6.0, -10.0), Vector3(-3.9, 6.0, -10.0), Vector3(-4.35, 6.0, -13.8),
			Vector3(-6.5, 6.09, -13.8), Vector3(-13.8, 3.045, -13.8)]:
		await _walk_to(_base.to_global(local), "西北 L 梯线路 %s" % local)
	await _walk_to(stairs, "真实下梯进入 P3", IDS[2])
	await _until(func() -> bool: return NarrativeDirector.active_id() == IDS[2], 1.3)
	_check(NarrativeDirector.active_id() == IDS[2] and _planar_to(player.global_position, stairs) < 1.6, "P3 从实际楼梯出口触发")
	var start := player.global_position
	var gun_id: String = ""
	var gun_origin := Vector3.INF
	var meet_observed := false
	var start_mark := _reasons.size()
	for frame in 4800:
		if _reasons.size() > start_mark or NarrativeDirector.active_id() != IDS[2]:
			break
		if not meet_observed and NarrativeDirector.active_time() >= 0.35:
			var meet: Variant = _prologue.resolve_anchor("prologue_green_meet")
			meet_observed = meet is Vector3 and _planar_to(player.global_position, meet) < 0.4 and _planar_to(player.global_position, start) > 1.0
		if gun_id.is_empty():
			for candidate in get_tree().get_nodes_in_group("ground_loot_3d"):
				if candidate is GroundLootPickup3D and _base.is_ancestor_of(candidate) and bool(candidate.item_data.get("narrative_auto_equip", false)):
					gun_id = str(candidate.item_data.get("weapon_instance_id", ""))
					gun_origin = candidate.global_position
		await get_tree().process_frame
	_check(meet_observed, "P3 主角实际走到绿苔前，不传送、不原地开口")
	_check(BaseManager.has_narrative_completed(IDS[2]), "P3 业务完成：" + str(_reasons.get(IDS[2], "未结束")))
	_check(not gun_id.is_empty() and player.get_equipped_weapon_instance_id_for_slot(0) == gun_id
		and _planar_to(player.global_position, gun_origin) < 1.5, "P3 拾取地面真实实例并装备同一把枪")
	await get_tree().process_frame
	_check(not bool(_lighting(art).get("opening_lighting", true)) and light_switch.is_light_on() == light_intent,
		"P3 恢复原设施灯与墙面开关")
	if not BaseManager.has_narrative_completed(IDS[2]):
		return
	_move(_base.to_global(Vector3(12.6, 0.05, 0.0)))
	if not await _completed(IDS[3], 9.0):
		return
	_check(bool(BaseManager.get_main_story_snapshot().get("accepted", false)) and not BaseManager.has_narrative_completed(RETIRED[-1]),
		"P4 使用原任务接纳事务，不补播或伪造 3.1")
	_check(_tower.generate_through_floor_for_test(98), "98F 正式装配")
	_move(_base.to_global(Vector3(34.0, 0.08, -2.5)))
	await _until(func() -> bool: return NarrativeDirector.active_id() == BOOMS[0], 1.3)
	_check(NarrativeDirector.active_id() == BOOMS[0] and not NarrativeDirector.is_player_input_locked(), "99F 走廊第一声轰且不锁控")
	await _completed(BOOMS[0], 4.2)
	var middle: Variant = _tower.narrative_anchor("stair_b_middle")
	_check(middle is Vector3, "第二声轰绑定实际楼梯平台")
	if middle is Vector3:
		_move(middle)
		await _until(func() -> bool: return NarrativeDirector.active_id() == BOOMS[1], 1.4)
		_check(NarrativeDirector.active_id() == BOOMS[1] and not NarrativeDirector.is_player_input_locked(),
			"楼梯第二声轰且不锁控（实际 %s，脚下 %s，目标 %s）" % [NarrativeDirector.active_id(), player.global_position, middle])
		await _completed(BOOMS[1], 5.0)
	var lobby := _tower.get_main_story_room("floor_01_entry") as DungeonRoom3D
	_check(lobby != null and _tower.activate_arrival_between_for_test("facility", "floor_01_entry"), "正式楼梯抵达事务打开 98F 门厅")
	if lobby == null:
		return
	_move(lobby.to_global(Vector3(lobby.get_dimensions().x * 0.5 - 1.6, 0.08, 0.0)))
	await _until(func() -> bool: return NarrativeDirector.active_id() == IDS[4], 6.0)
	_check(NarrativeDirector.active_id() == IDS[4] and _prologue.has_lobby_cast(), "P5 从实际房间归属触发并取得四位演员")
	if not await _completed(IDS[4], 12.0):
		printerr("P5_TRACE id=%s t=%.3f room=%s origin=%s elapsed=%.3f released=%s stepped=%s active=%s paused=%s hp=%.1f trace=%s" % [
			NarrativeDirector.active_id(), NarrativeDirector.active_time(), _tower.get_current_room_id(), _prologue.get("_ambush_origins"),
			_prologue.get("_ambush_elapsed"), _prologue.get("_ambush_released"), _prologue.get("_ambush_step"),
			_tower.get_main_story_controller().is_processing(), get_tree().paused, player.current_hp, NarrativeDirector.dispatch_log()])
		return
	_check(_prologue.get_last_ambush_outcome() == "stepped" and not player.input_locked and not NarrativeDirector.is_camera_override_active(),
		"至少一只在追击中走过 0.15 m，P5 才恢复玩法（%s）" % _prologue.get_last_ambush_outcome())
	_check(_starts == [IDS[0], IDS[1], IDS[2], IDS[3], BOOMS[0], BOOMS[1], IDS[4]], "只触发现行顺序：%s" % str(_starts))


func _lighting(art: Node) -> Dictionary:
	return art.call("get_presentation_snapshot")


func _lit(art: Node) -> Dictionary:
	return _lighting(art).get("opening_channels", {})


func _move(point: Vector3) -> void:
	_tower.player.global_position = point
	_tower.player.velocity = Vector3.ZERO
	_tower.call("_refresh_physical_location_authority", true)


func _walk_to(point: Vector3, label: String, expected_cue := "") -> void:
	var actor := _tower.player
	var arrived := false
	for _frame in 390:
		if (not expected_cue.is_empty() and NarrativeDirector.active_id() == expected_cue) or (_planar_to(actor.global_position, point) < 0.20 and absf(actor.global_position.y - point.y) < 0.34):
			arrived = true
			break
		if actor.input_locked:
			break
		var step := point - actor.global_position
		step.y = 0.0
		actor.set_test_move_direction(step.normalized())
		await get_tree().physics_frame
	actor.set_test_move_direction(Vector3.ZERO)
	_check(arrived, "%s（实际 %s / %s）" % [label, _base.to_local(actor.global_position), _base.to_local(point)])


func _planar_to(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _completed(id: String, seconds: float) -> bool:
	await _until(func() -> bool: return _reasons.has(id), seconds)
	var ok := BaseManager.has_narrative_completed(id)
	_check(ok and str(_reasons.get(id, "")) == "flow.end", "%s 正常完成（%s）" % [id, _reasons.get(id, "超时")])
	return ok


func _until(condition: Callable, seconds: float) -> void:
	var elapsed := 0.0
	while not condition.call() and elapsed < seconds:
		await get_tree().process_frame
		elapsed += get_process_delta_time()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("OK PROLOGUE " + label)
	else:
		_failures += 1
		printerr("FAIL PROLOGUE " + label)
