extends Node
## 正式塔楼与导演：通过 Input action 走过床前、下梯、到东门，不移动玩家坐标伪造正例。
## 检验作者灯能量/恢复、P1 转场、P2/P3 同一灯下站位；轰鸣和 P5 仍取样触发区。

const IDS := [MainStoryPrologue3D.INTRO_ID, MainStoryPrologue3D.CALL_ID,
	MainStoryPrologue3D.TALK_ID, MainStoryPrologue3D.FAREWELL_ID, MainStoryPrologue3D.TRAP_ID]
const RETIRED := ["nar_tower_opening_01_wake", "nar_tower_opening_02_zombies",
	"nar_tower_opening_02_lobby", "nar_tower_opening_02_1_find_owner",
	"nar_tower_opening_02_5_stairwell_blackout", "nar_tower_opening_03_base_dark", "nar_main_031_green_briefing"]
const BOOMS := ["nar_tower_opening_02_3_aftershock", "nar_tower_opening_02_2_outside_boom"]
const EAST_DOOR_ID := MainStoryPrologue3D.EAST_DOOR_ID
const TOWER := preload("res://scenes/TowerDescent3D.tscn")
const OPENING_LAMP_NAMES := ["二楼电脑", "二楼床头灯", "二楼台灯", "西北紫色轮廓灯", "东南暖色轮廓灯"]
const MOVE_ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]
var _authored_lamps: Dictionary = {}
var _capture_dir := ""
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
	_capture_dir = OS.get_environment("SS2_PROLOGUE_CAPTURE_DIR").replace("\\", "/").simplify_path()
	if not _capture_dir.is_empty():
		var app := OS.get_environment("APPDATA").replace("\\", "/").simplify_path().trim_suffix("/")
		if DisplayServer.get_name() == "headless" or _capture_dir.to_lower() != app.get_base_dir().path_join("shots").to_lower() or DirAccess.make_dir_recursive_absolute(_capture_dir) != OK:
			printerr("PROLOGUE_REFUSED: 截图必须由真实渲染器写到本次隔离探针的 shots 目录。")
			get_tree().quit(2)
			return
	_verify_data()
	NarrativeDirector.narrative_started.connect(func(id: String) -> void: _starts.append(id))

	NarrativeDirector.narrative_finished.connect(func(id: String, reason: String) -> void: _reasons[id] = reason)
	_check(bool(BaseManager.reset_game_save().get("success", false)), "正式复位清空隔离档案")
	_tower = TOWER.instantiate() as TowerDescent3D
	_tower.run_seed_override = 990199
	_snapshot_authored_lamps()
	add_child(_tower)
	await _verify_live()
	_set_move(Vector3.ZERO)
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
	var call_script := NarrativeScript3D.load_from_id(IDS[1])
	_check(call_script.trigger.get("point_anchor") == "prologue_bed_front" and call_script.trigger.get("point_size_xz") == Vector2(5.3, 5.5) and not call_script.trigger.has("radius"), "P2 按截图床前矩形，不回退到北窗圆点")
	for invalid: Variant in [[1.9, 5.0], [5.0], ["5", 5.0], [-2.0, 5.0]]:
		_check(not _rectangle_script(invalid).is_valid(), "无效矩形拒绝：%s" % str(invalid))
	_check(_rectangle_script([5.3, 5.5]).is_valid(), "合法矩形编译")
	_check(not _rectangle_script([5.3, 5.5], true).is_valid(), "矩形与圆半径互斥")


func _rectangle_script(size: Variant, also_radius := false) -> NarrativeScript3D:
	var trigger := {"kind": "point", "point": [0, 0, 0], "point_size_xz": size}
	if also_radius:
		trigger["radius"] = 2.0
	return NarrativeScript3D.from_dictionary({"narrative_id": "test_prologue_rectangle", "schema_version": 1,
		"trigger": trigger, "cues": [{"at": 0.1, "do": "flow.end"}]})


## 入树前从塔楼实例的作者层取原灯参数；后续必须还是这五个实体，不能用新补光替代。
func _snapshot_authored_lamps() -> void:
	var light_root := _tower.get_node("Blocks/Base/Art/基地美术灯光_可编辑")
	for node in light_root.get_children():
		var lamp := node as OmniLight3D
		if lamp == null:
			continue
		_authored_lamps[str(lamp.name)] = {"node": lamp, "energy": lamp.light_energy,
			"color": lamp.light_color, "range": lamp.omni_range, "attenuation": lamp.omni_attenuation,
			"shadow": lamp.shadow_enabled, "visible": lamp.visible}
	for lamp_name: String in OPENING_LAMP_NAMES:
		_check(_authored_lamps.has(lamp_name) and float((_authored_lamps.get(lamp_name, {}) as Dictionary).get("energy", 0.0)) > 0.0,
			"塔楼实例真实作者灯：" + lamp_name)


func _verify_live() -> void:
	await _until(func() -> bool: return NarrativeDirector.active_id() == IDS[0], 3.0)
	_base = _tower.get_main_story_room("facility") as DungeonRoom3D
	_prologue = _tower.get_node_or_null("MainStoryChapter3D/MainStoryPrologue3D") as MainStoryPrologue3D
	_check(_base != null and _prologue != null and NarrativeDirector.active_id() == IDS[0], "复位后正式塔楼自动触发 P1")
	if _base == null or _prologue == null or NarrativeDirector.active_id() != IDS[0]:
		return
	var player := _tower.player
	var art := _base.get_node("Art")
	var green := art.find_child("BaseNpc99F", true, false) as NpcCharacter3D
	var chapter := _tower.get_main_story_controller()
	var light_switch := _base.get_narrative_light_switch("east")
	var light_intent := light_switch.is_light_on()
	await _until(func() -> bool: return NarrativeDirector.active_time() >= 0.3, 1.0)
	var chair := _prologue.get("_chair") as PushableSeat3D
	_check(chair != null and chair.rider == player and player.global_position.is_equal_approx(chair.get_seat_position())
		and player.input_locked and player.get_equipped_weapon_item_for_slot(0).is_empty(), "P1 真落座、锁控、无开局赠枪")
	_check(not bool(_tower.call("is_opening_movie_active")), "P1 不另挂旧入口影片层")
	var hud := _tower.get_node_or_null("HUD") as CanvasLayer
	_check(hud != null and not hud.visible, "P1 面罩近景不显示玩法 HUD，节点仍在")
	_check(bool(_lighting(art).get("opening_lighting", false)), "P1 持有开场灯光覆盖")
	_check_lamps(art, ["二楼电脑"], "P1 只有正式电脑灯照明")
	_check(not light_switch.toggle_light() and light_switch.is_light_on() == light_intent, "覆盖不修改常规墙灯意图")
	_check(not chapter.can_start_prologue(IDS[1]) and not chapter.can_start_prologue(IDS[2]) and not chapter.can_start_prologue(IDS[3]), "P1 尚未完成不能提前开始 P2/P3/P4")
	var headless := DisplayServer.get_name() == "headless"
	if headless:
		_check(_prologue.get("_mask_movie_player") == null, "无头不建视频播放器")
	var movie := _prologue.get("_mask_movie_player") as VideoStreamPlayer
	if not headless:
		await _at(IDS[0], 1.5, 2.0)
		await _capture("01_fullscreen")
	await _at(IDS[0], 17.78, 23.0)
	_check(_dim_alpha() > 0.15 and _dim_alpha() < 0.85, "CG 切镜前连续渐黑")
	await _capture("02_cg_dim")
	await _at(IDS[0], 18.10, 1.0)
	_check(_dim_alpha() >= 0.99, "全黑帧覆盖 CG 到实际面罩的切镜")
	if not headless:
		var layer := _prologue.get("_mask_movie_layer") as CanvasLayer
		_check(is_instance_valid(movie) and movie == _prologue.get("_mask_movie_player") and layer != null and not layer.visible,
			"黑幕下切换到同一影片的曲面载体")
	await _capture("03_cg_cut_black")
	_trace_mask_frame("cut")
	await _at(IDS[0], 18.30, 1.0)
	_trace_mask_frame("fade_start")
	await _capture("03a_fade_start")
	await _at(IDS[0], 18.42, 1.0)
	_check(_dim_alpha() > 0.08 and _dim_alpha() < 0.85, "面罩切入后渐亮")
	_trace_mask_frame("fade_mid")
	await _capture("04_face_reveal")
	await _at(IDS[0], 18.75, 1.0)
	_trace_mask_frame("fade_end")
	await _capture("04a_face_clear")
	await _at(IDS[0], 19.35, 2.0)
	_trace_mask_frame("pullback")
	_check(_dim_alpha() <= 0.01, "渐亮后不遮挡面罩近景")
	if not headless:
		var reflection := _prologue.get("_mask_shell_material") as ShaderMaterial
		_check(is_instance_valid(movie) and movie == _prologue.get("_mask_movie_player") and reflection != null and float(reflection.get_shader_parameter("movie_weight")) > 0.99,
			"仅一台播放器继续向真实曲面输出影片")
	await _capture("05_mask_movie")
	await _at(IDS[0], 25.45, 8.0)
	_check_lamps(art, ["二楼电脑"], "转椅时仍只亮真实电脑灯")
	await _capture("06_opening_workstation")
	await _at(IDS[0], 26.48, 1.2)
	_check(player.input_locked and not player.is_seated_on_chair() and player.is_on_floor(), "先真实下椅站稳，此时尚未提前解锁")
	if not await _completed(IDS[0], 3.0):
		return
	_check(not player.input_locked and not player.is_seated_on_chair() and player.is_on_floor(), "P1 正常归还输入")
	_check(hud != null and hud.visible and not is_instance_valid(_prologue.get("_veil")), "P1 归还 HUD 并释放黑幕")
	_check(BaseManager.is_tutorial_completed(), "P1 收口后才消费正式新档资格")
	var p1_dots := player.interaction_controller
	_check(p1_dots != null and not bool(p1_dots.call("are_dots_suppressed")),
		"P1 收口即恢复交互白点（进入 P2 就该有）")
	var bed: Variant = _prologue.resolve_anchor("prologue_bed_front")
	var stairs: Variant = _prologue.resolve_anchor("prologue_stair_landing")
	var stand: Variant = _prologue.resolve_anchor("prologue_green_stand")
	var meet: Variant = _prologue.resolve_anchor("prologue_green_meet")
	var gate: Variant = _prologue.resolve_anchor("prologue_east_gate")
	_check(bed is Vector3 and stairs is Vector3 and stand is Vector3 and meet is Vector3 and gate is Vector3, "五处剧情位置均解析正式锚点或门节点")
	if not (bed is Vector3 and stairs is Vector3 and stand is Vector3 and meet is Vector3 and gate is Vector3):
		return
	_check(_base.to_local(bed as Vector3).distance_to(Vector3(3.15, 6.02, -8.15)) < 0.05, "床前白框中心和楼层对应截图")
	var after_seat := player.global_position
	# 负向取样只验证真实导演几何判定；正向路线从 P1 离座点连续走，不跳到触发框。
	for negative: Vector3 in [Vector3(3.15, 0.08, -8.15), Vector3(3.2, 6.02, -13.8), Vector3(6.25, 6.02, -8.15)]:
		_move(_base.to_global(negative))
		NarrativeDirector.evaluate_point_for_test()
		_check(not NarrativeDirector.is_playing(), "矩形外或楼下同轴不误触发：%s" % negative)
	_move(after_seat)
	await get_tree().physics_frame
	if not await _walk_to(_base.to_global(Vector3(10.45, 6.0, -7.7)), "从椅边正常走到主通道"):
		return
	if not await _walk_to(_base.to_global(Vector3(3.2, 6.0, -7.7)), "正常走向楼梯，经过床前白框即触发 P2", IDS[1]):
		return
	var call_position := _base.to_local(player.global_position)
	_check(absf(call_position.x - 3.15) <= 2.65 and absf(call_position.z + 8.15) <= 2.75 and absf(call_position.y - 6.02) <= 0.35,
		"P2 实际起播脚点命中标注矩形：%s" % call_position)
	await _at(IDS[1], 0.25, 1.2)
	_check_lamps(art, OPENING_LAMP_NAMES.slice(0, 3), "P2 第一拍电脑+床头+台灯，紫灯/东南灯尚未亮")
	_check(not chapter.can_start_prologue(IDS[2]) and not chapter.can_start_prologue(IDS[3]), "P2 未完成不启动后两段")
	_check_stair_emitters(art, false, true, "P2 刚开始")
	await _capture("07_bed_front")
	await _at(IDS[1], 5.25, 6.0)
	var call_slide := _begin_slide_trace(player.camera)
	await _sample_slide_until(IDS[1], 6.90, call_slide, 3.0)
	_check_lamps(art, OPENING_LAMP_NAMES.slice(0, 4), "P2 绿苔应答时亮指定紫灯而非其它灯")
	_check_stair_emitters(art, false, true, "绿苔应答中")
	_check_slide_target(_prologue.resolve_anchor("prologue_green_view"), "P2 同高度绿苔取景")
	_check(_green_at(stand as Vector3, green), "P2 绿苔实际站在紫灯下")
	var pink := _authored_lamps.get("西北紫色轮廓灯", {}).get("node") as OmniLight3D
	_check(pink != null and green != null and _planar_to(pink.global_position, green.global_position) < 1.0, "绿苔位于紫灯本体水平投影1m内")
	await _capture("08_green_under_purple")
	await _sample_slide_until(IDS[1], 9.12, call_slide, 3.0)
	_check_lamps(art, OPENING_LAMP_NAMES.slice(0, 4), "P2 最后一拍也不提前点亮远征情报台")
	_check_stair_emitters(art, true, true, "绿苔说完后两跑亮起")
	# 2026-12-10 r5：删掉 8.0s 那次「再往左移向楼梯」的平移。楼梯只靠灯与踏步自发光提示，
	# 镜头必须一直停在绿苔取景，直到 9.4s 直接回玩家。
	_check_slide_target(_prologue.resolve_anchor("prologue_green_view"), "P2 楼梯灯亮起时镜头仍在绿苔")
	await _capture("08a_stair_emitters")
	if "--abort-at-p2" in OS.get_cmdline_user_args():
		await _verify_slide_abort(IDS[1], call_slide)
		_check_lamps(art, ["二楼电脑"], "P2 中止恢复到已完成 P1 的作者灯状态")
		_check_stair_emitters(art, false, true, "P2 中止后楼梯恢复未点亮阶段")
		return
	await _sample_slide_until(IDS[1], 10.78, call_slide, 3.0)
	_check_slide_trace(call_slide, "P2 绿苔及返回", true)
	if not await _completed(IDS[1], 4.0):
		return
	_check(not player.input_locked and _green_at(stand as Vector3, green), "P2 完成才归还输入，绿苔不移动去旧迎宾点")
	for local: Vector3 in [Vector3(3.2, 6.0, -7.7), Vector3(3.2, 6.0, -10.0), Vector3(-3.9, 6.0, -10.0), Vector3(-4.35, 6.0, -13.8),
			Vector3(-6.5, 6.09, -13.8), Vector3(-13.8, 3.045, -13.8)]:
		if not await _walk_to(_base.to_global(local), "西北 L 梯实际线路 %s" % local):
			return
	if not await _walk_to(_base.to_global(Vector3(-13.8, 0.05, -5.55)), "真实下梯进入 P3 出口框", IDS[2]):
		return
	var stair_position := _base.to_local(player.global_position)
	_check(absf(stair_position.x + 13.1) <= 1.8 and absf(stair_position.z + 5.65) <= 1.2 and absf(stair_position.y - 0.05) <= 0.35,
		"P3 实际从一楼出口触发：%s" % stair_position)
	var start := player.global_position
	var gun_id: String = ""
	var gun_origin := Vector3.INF
	var gun_pickup: GroundLootPickup3D = null
	var gameplay_attributes := player.camera.attributes
	var meet_observed := false
	var captured_talk := false
	var restored_on_line := false
	var captured_normal_lights := false
	var captured_gun := false
	var observed_follow := false
	var captured_final_leg := false
	var pickup_slide: Dictionary = {}
	var walk_samples := 0
	var min_forward_dot := 1.0
	var min_aim_dot := 1.0
	var elapsed := 0.0
	while NarrativeDirector.active_id() == IDS[2] and elapsed < 70.0:
		var time := NarrativeDirector.active_time()
		if not meet_observed and time >= 0.35:
			meet_observed = _planar_to(player.global_position, meet as Vector3) < 0.4 and _planar_to(player.global_position, start) > 1.0 and _green_at(stand as Vector3, green)
			if meet_observed:
				_check_lamps(art, OPENING_LAMP_NAMES.slice(0, 4), "P3 会面仍在 P2 同一灯光状态")
		if not captured_talk and time >= 7.6:
			captured_talk = true
			await _capture("09_green_same_spot_talk")
		if not restored_on_line and time >= 20.85:
			restored_on_line = true
			_check(time < 23.95 and not bool(_lighting(art).get("opening_lighting", true)) \
				and light_switch.is_light_on() == light_intent and player.input_locked \
				and player.get_equipped_weapon_item_for_slot(0).is_empty() and _green_at(stand as Vector3, green),
				"P3 一把枪台词出现时即恢复照明，枪未拾、绿苔和输入仍由剧情持有")
			_check_restored_lamps(light_intent)
		if restored_on_line and not captured_gun and time >= 21.65 and time < 23.3 and not captured_normal_lights:
			captured_normal_lights = true
			await _capture("09a_normal_lights_on_gun_line")
		if gun_id.is_empty():
			for candidate in get_tree().get_nodes_in_group("ground_loot_3d"):
				if candidate is GroundLootPickup3D and _base.is_ancestor_of(candidate) and bool(candidate.item_data.get("narrative_auto_equip", false)):
					gun_id = str(candidate.item_data.get("weapon_instance_id", ""))
					gun_origin = candidate.global_position
					gun_pickup = candidate as GroundLootPickup3D
		if time < 24.15 and time >= 23.3:
			pickup_slide = _begin_slide_trace(player.camera)
		if time >= 24.15 and time < 28.0 and not pickup_slide.is_empty():
			_sample_slide(pickup_slide)
		if not captured_gun and time >= 25.8:
			captured_gun = true
			_check_ground_pickup_frame(gun_pickup)
			_check(player.camera.attributes == gameplay_attributes, "P3 保持原玩法景深，不切近景属性")
			await _capture("10_ground_pickup")
			if "--abort-at-p3" in OS.get_cmdline_user_args():
				await _verify_slide_abort(IDS[2], pickup_slide)
				var vision_after_abort := player.find_child("PlayerVision3D", false, false) as PlayerVision3D
				_check(is_instance_valid(vision_after_abort) and int(vision_after_abort.get("_narrative_pickup_reveal_id")) == 0,
					"P3 中止归还真实地面道具的临时展示")
				_check(is_instance_valid(gun_pickup) and str(gun_pickup.item_data.get("weapon_instance_id", "")) == gun_id
					and player.get_equipped_weapon_item_for_slot(0).is_empty(), "P3 中止保留未拾取的原实例，不补发或提前装备")
				_check_stair_emitters(art, true, true, "P3 中止保留已完成 P2 的两跑照明")
				return
		if time >= 28.0 and float(player.get("_narrative_walk_remaining")) > 0.0:
			var planar_velocity := player.velocity.slide(Vector3.UP)
			if planar_velocity.length() > 0.5:
				walk_samples += 1
				min_forward_dot = minf(min_forward_dot, (-player.avatar.visual_root.global_basis.z).slide(Vector3.UP).normalized().dot(planar_velocity.normalized()))
				min_aim_dot = minf(min_aim_dot, (Basis(Vector3.UP, player.aim_yaw) * Vector3.FORWARD).dot(planar_velocity.normalized()))
		if not observed_follow and captured_gun and time >= 28.0 and _planar_to(player.global_position, meet as Vector3) > 0.8:
			observed_follow = true
			_check(not NarrativeDirector.is_camera_override_active() and player.camera.attributes == gameplay_attributes
				and player.input_locked, "P3 拾取实走期间已归还跟随相机及原景深，仍由导演锁输入")
			await _capture("10a_walk_follow")
		if not captured_final_leg and time >= 28.15 and player.velocity.slide(Vector3.UP).length() > 0.5 and _planar_to(player.global_position, _prologue.resolve_anchor("prologue_gun_turn")) > 1.0:
			captured_final_leg = true
			await _capture("10b_walk_towards_pickup")
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	_check(restored_on_line, "P3 已观察到台词拍的灯光交接")
	_check(captured_gun and observed_follow and captured_final_leg, "P3 已观察到真实道具展示、回镜和最后一段正面步行")
	_check_slide_trace(pickup_slide, "P3 道具展示及返回", false)
	print("PICKUP_WALK samples=%d min_forward_dot=%.4f min_aim_dot=%.4f" % [walk_samples, min_forward_dot, min_aim_dot])
	_check(walk_samples > 20 and min_forward_dot >= cos(deg_to_rad(20.0)) and min_aim_dot >= cos(deg_to_rad(20.0)), "P3 实际身体前轴、瞄准方向与物理步行一致，不横移")
	_check(meet_observed, "P3 主角实走到 P2 紫灯下的同一个绿苔前")
	if not await _completed(IDS[2], 2.0):
		print("P3_TRACE pos=", _base.to_local(player.global_position), " log=", NarrativeDirector.dispatch_log())
		return
	_check(not gun_id.is_empty() and player.get_equipped_weapon_instance_id_for_slot(0) == gun_id
		and _planar_to(player.global_position, gun_origin) < 1.5, "P3 拾取地面真实实例并装备同一把枪")
	var starter := player.get_equipped_weapon_instance_for_slot(0)
	_check(starter != null and starter.drop_grade == WeaponDropGrade.GRADE_BLUE and starter.fate_upgrades.is_empty()
		and starter.get_fate_talent() == WeaponTalentTree.fresh() and not player.has_pending_weapon_talent()
		and player.weapon.bullet_id == "mod_bullet_standard" and player.weapon.projectile_count == 1,
		"P3 正式剧情发枪固定基础品质、标准单发、零卡零天赋且不要求先选形态")
	await get_tree().process_frame
	_check(not bool(_lighting(art).get("opening_lighting", true)) and light_switch.is_light_on() == light_intent and light_switch.is_interaction_dot_visible(),
		"P3 完成恢复原设施灯与墙面开关")
	_check_restored_lamps(light_intent)
	_check_stair_emitters(art, light_intent and BaseManager.is_base_power_on(), false, "P3 归还常规楼梯材质")
	_check(green != null and not green.is_scripted_appearance(), "P3 完成释放绿苔正常巡逻")
	var vision := player.find_child("PlayerVision3D", false, false) as PlayerVision3D
	_check(vision != null and int(vision.get("_narrative_pickup_reveal_id")) == 0
		and player.camera.attributes == gameplay_attributes and not NarrativeDirector.is_camera_override_active(),
		"P3 收口不遗留单件剧情展示、景深或相机占用")
	await _capture("11_normal_base_after_pickup")
	var east := _base.get_door_node("east")
	var gate_local := _base.to_local(gate as Vector3)
	var gate_script := NarrativeScript3D.load_from_id(IDS[3])
	_check(east != null and gate_local.distance_to(_base.to_local(east.global_position) + Vector3(-1.35, 0.05 - _base.to_local(east.global_position).y, 0.0)) < 0.05
		and gate_script.trigger.get("point_size_xz") == Vector2(2.0, 2.5), "P4 使用实际门前收紧矩形")
	var before_gate := player.global_position
	for negative: Vector3 in [gate_local + Vector3(-2.5, 0.0, 0.0), gate_local + Vector3(0.0, 6.0, 0.0), gate_local + Vector3(0.0, 0.0, 2.0)]:
		_move(_base.to_global(negative))
		NarrativeDirector.evaluate_point_for_test()
		_check(not NarrativeDirector.is_playing(), "P4 门前矩形外不提前触发：%s" % negative)
	_move(before_gate)
	await get_tree().physics_frame
	for local: Vector3 in [Vector3(3.2, 0.05, 0.4), Vector3(9.6, 0.05, 0.4)]:
		if not await _walk_to(_base.to_global(local), "持枪实际沿中央通道去东门 %s" % local):
			return
	_check(not NarrativeDirector.is_playing(), "P4 仍在中央通道时未触发")
	if not await _walk_to(gate as Vector3, "实际走向东门触发 P4", IDS[3]):
		return
	var gate_delta := _base.to_local(player.global_position) - gate_local
	_check(absf(gate_delta.x) <= 1.0 and absf(gate_delta.z) <= 1.25 and absf(gate_delta.y) <= 0.6, "P4 实际起播位于新门前红框：%s" % _base.to_local(player.global_position))
	await _at(IDS[3], 0.8, 2.0)
	await _capture("12_east_gate_farewell")
	if not await _completed(IDS[3], 12.0):
		return
	_check(bool(BaseManager.get_main_story_snapshot().get("accepted", false)) and not BaseManager.has_narrative_completed(RETIRED[-1]),
		"P4 使用原任务接纳事务，不补播或伪造 3.1")
	# r5 P4.1：在门前按 E → 门灯亮 → 门以 1.0s 抬升 → 开完才归还输入。
	var east_door := east as RoomDoor3D
	_check(is_instance_valid(east_door) and not east_door.is_open and chapter.can_stage_east_door(),
		"P4.1 前置：东门关着且满足起播条件")
	if is_instance_valid(east_door) and chapter.can_stage_east_door():
		var edge := "facility|floor_01_entry"
		var connector := (_tower.get("_corridor_by_edge") as Dictionary).get(edge) as Node3D
		var arrivals: Dictionary = _tower.get("_vertical_arrival_open")
		_check(is_instance_valid(connector) and not connector.visible, "东门首次打开之前连接器未激活")
		var candidate := _tower.get_interaction_candidate(player)
		_check(candidate.get("door") == east_door and _tower.perform_interaction(player, candidate),
			"P4.1 经正式交互候选和执行器起播")
		await _until(func() -> bool: return NarrativeDirector.active_id() == EAST_DOOR_ID, 1.2)
		# `play()` 只是把段落设为 active，0.0 的 lock cue 要等导演下一次 tick 才派发，
		# 所以这里让两帧过去再断言"已在门前锁住"，否则查的是派发前的瞬时状态。
		await get_tree().process_frame
		await get_tree().process_frame
		_check(NarrativeDirector.active_id() == EAST_DOOR_ID and player.input_locked, "P4.1 起播后锁住玩家在门前等待")
		var motion_started := -1.0
		var motion_ended := -1.0
		var waited := 0.0
		while NarrativeDirector.active_id() == EAST_DOOR_ID and waited < 8.0:
			if motion_started < 0.0 and east_door.is_in_motion():
				motion_started = waited
				_check(is_instance_valid(connector) and connector.is_visible_in_tree() \
					and bool((_tower.get("_open_edges") as Dictionary).get(edge, false)) \
					and not bool(arrivals.get(edge, false)), "抬门首拍连接器已经显示，98F 对端尚未放行")
				await get_tree().physics_frame
				await get_tree().physics_frame
				if is_instance_valid(connector):
					var walls := connector.find_children("StairApproachWall_Upper_*", "Node3D", true, false)
					var floors := connector.find_children("StairApproachFloor_Upper_*", "Node3D", true, false)
					var live_colliders := 0
					for wall: Node3D in walls:
						for shape: CollisionShape3D in wall.find_children("*", "CollisionShape3D", true, false):
							live_colliders += int(not shape.disabled)
					_check(not walls.is_empty() and not floors.is_empty() and live_colliders > 0,
						"首次外出时走廊墙、地板及实际墙碰撞已就绪")
			elif motion_started >= 0.0 and motion_ended < 0.0 and not east_door.is_in_motion():
				motion_ended = waited
			await get_tree().process_frame
			waited += get_process_delta_time()
		_check(motion_started >= 0.0 and motion_ended > motion_started and motion_ended - motion_started >= 0.75,
			"P4.1 门动作时长按 1.0s 执行（实测 %.2fs）" % (motion_ended - motion_started))
		_check(NarrativeDirector.active_id() != EAST_DOOR_ID and east_door.is_open and not player.input_locked,
			"P4.1 门开完才收口并归还输入")
		_check(BaseManager.has_narrative_completed(EAST_DOOR_ID), "P4.1 完整收口才写完成历史")
		# 白点仍处于抑制状态：P5 收口才加回来。
		var dots_controller := player.interaction_controller
		_check(dots_controller != null and not bool(dots_controller.call("are_dots_suppressed")),
			"P4.1 结束时白点保持恢复状态（抑制只在 P1 内）")
	if "--base-only" in OS.get_cmdline_user_args():
		_check(_starts == IDS.slice(0, 4) + [EAST_DOOR_ID], "仅按顺序触发 P1—P4.1")
		return
	if not await _walk_to(_base.to_global(Vector3(19.0, 0.08, -2.5)), "99F 东门第一次从内向外实际通过"):
		return
	await _capture("12a_east_door_first_exit")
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
		_check(NarrativeDirector.active_id() == BOOMS[1] and not NarrativeDirector.is_player_input_locked(), "楼梯第二声轰且不锁控")
		await _completed(BOOMS[1], 5.0)
	var lobby := _tower.get_main_story_room("floor_01_entry") as DungeonRoom3D
	_check(lobby != null and _tower.activate_arrival_between_for_test("facility", "floor_01_entry"), "正式楼梯抵达事务打开 98F 门厅")
	if lobby == null:
		return
	_move(lobby.to_global(Vector3(lobby.get_dimensions().x * 0.5 - 1.6, 0.08, 0.0)))
	await _until(func() -> bool: return NarrativeDirector.active_id() == IDS[4], 6.0)
	_check(NarrativeDirector.active_id() == IDS[4] and _prologue.has_lobby_cast(), "P5 从真实房间归属触发取得四位演员")
	if not await _completed(IDS[4], 12.0):
		printerr("P5_TRACE id=%s t=%.3f room=%s trace=%s" % [NarrativeDirector.active_id(), NarrativeDirector.active_time(), _tower.get_current_room_id(), NarrativeDirector.dispatch_log()])
		return
	_check(_prologue.get_last_ambush_outcome() == "stepped" and not player.input_locked and not NarrativeDirector.is_camera_override_active(),
		"P5 实体迈步后恢复玩法（%s）" % _prologue.get_last_ambush_outcome())
	_check(_starts == [IDS[0], IDS[1], IDS[2], IDS[3], EAST_DOOR_ID, BOOMS[0], BOOMS[1], IDS[4]], "只触发现行顺序：%s" % str(_starts))


func _green_at(point: Vector3, npc: NpcCharacter3D) -> bool:
	return is_instance_valid(npc) and npc.is_scripted_appearance() and npc.global_position.distance_to(point) < 0.15


func _lighting(art: Node) -> Dictionary:
	return art.call("get_presentation_snapshot")


func _begin_slide_trace(camera: Camera3D) -> Dictionary:
	return {"start": camera.global_transform, "last": camera.global_transform, "fov": camera.fov,
		"attributes": camera.attributes, "samples": 0, "max_height_error": 0.0,
		"max_basis_error": 0.0, "max_fov_error": 0.0, "max_travel": 0.0, "attributes_unchanged": true}


func _sample_slide(trace: Dictionary) -> void:
	if trace.is_empty() or not NarrativeDirector.is_camera_override_active():
		return
	var camera := _tower.player.camera
	var start: Transform3D = trace["start"]
	var pose := camera.global_transform
	trace["last"] = pose
	trace["samples"] = int(trace["samples"]) + 1
	trace["max_height_error"] = maxf(float(trace["max_height_error"]), absf(pose.origin.y - start.origin.y))
	trace["max_basis_error"] = maxf(float(trace["max_basis_error"]), pose.basis.get_rotation_quaternion().angle_to(start.basis.get_rotation_quaternion()))
	trace["max_fov_error"] = maxf(float(trace["max_fov_error"]), absf(camera.fov - float(trace["fov"])))
	trace["max_travel"] = maxf(float(trace["max_travel"]), _planar_to(pose.origin, start.origin))
	trace["attributes_unchanged"] = bool(trace["attributes_unchanged"]) and camera.attributes == trace["attributes"]


func _sample_slide_until(id: String, time: float, trace: Dictionary, seconds: float) -> void:
	var elapsed := 0.0
	while NarrativeDirector.active_id() == id and elapsed < seconds:
		_sample_slide(trace)
		if NarrativeDirector.active_time() >= time:
			break
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	_check(NarrativeDirector.active_id() == id and NarrativeDirector.active_time() >= time, "%s 平移采样至 %.2fs" % [id, time])


func _verify_slide_abort(id: String, trace: Dictionary) -> void:
	var player := _tower.player
	_check(not trace.is_empty() and NarrativeDirector.active_id() == id
		and NarrativeDirector.is_camera_override_active() and player.input_locked,
		"中止样本已进入正式平移及输入接管：" + id)
	if trace.is_empty():
		return
	var start: Transform3D = trace["start"]
	# Keep this isolated probe from immediately retriggering the same point.
	# Abort itself still goes through the production director's release path.
	NarrativeDirector.disarm(id)
	NarrativeDirector.abort("slide_qa")
	_check(not NarrativeDirector.is_camera_override_active()
		and player.camera.global_position.distance_to(start.origin) <= 0.35
		and player.camera.global_basis.get_rotation_quaternion().angle_to(start.basis.get_rotation_quaternion()) <= 0.015
		and absf(player.camera.fov - float(trace["fov"])) <= 0.01
		and player.camera.attributes == trace["attributes"], "中止立即归还原玩法相机、景别及景深：" + id)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not NarrativeDirector.is_playing() and not player.input_locked
		and not NarrativeDirector.is_player_input_locked()
		and not NarrativeDirector.is_actor_facing_overridden()
		and float(player.get("_narrative_walk_remaining")) <= 0.0,
		"中止不遗留输入、朝向或自动步行占用：" + id)
	_check(not BaseManager.has_narrative_completed(id) and _reasons.get(id, "") == "abort:slide_qa",
		"中止不伪造剧情完成历史：" + id)
	print("LEVEL_SLIDE_ABORT ", id, " reason=", _reasons.get(id, ""))


func _check_slide_trace(trace: Dictionary, label: String, still_returned: bool) -> void:
	if trace.is_empty():
		_check(false, label + " 未取得平移前基准")
		return
	var start: Transform3D = trace["start"]
	var last: Transform3D = trace["last"]
	var distance := start.origin.distance_to(last.origin)
	print("LEVEL_SLIDE %s samples=%d dy=%.5f basis=%.5f fov=%.4f travel=%.3f return=%.3f" % [label, int(trace["samples"]), float(trace["max_height_error"]), float(trace["max_basis_error"]), float(trace["max_fov_error"]), float(trace["max_travel"]), distance])
	_check(int(trace["samples"]) >= 12 and float(trace["max_height_error"]) <= 0.06 and float(trace["max_basis_error"]) <= 0.015
		and float(trace["max_fov_error"]) <= 0.01 and bool(trace["attributes_unchanged"]) and float(trace["max_travel"]) > 4.0 and distance <= 0.35,
		label + " 实际平移不降低世界高度、不旋转、不变焦且回原位")
	if still_returned:
		_check(_tower.player.camera.global_position.distance_to(start.origin) <= 0.35, label + " 交还前已回玩家")


func _check_slide_target(target: Variant, label: String) -> void:
	if not (target is Vector3):
		_check(false, label + " 缺实际目标")
		return
	var camera := _tower.player.camera
	var point := target as Vector3
	var uv := camera.unproject_position(point) / camera.get_viewport().get_visible_rect().size
	print("LEVEL_SLIDE_TARGET %s camera=%s uv=%s" % [label, _base.to_local(camera.global_position), uv])
	_check(NarrativeDirector.is_camera_override_active() and not camera.is_position_behind(point) and uv.distance_to(Vector2(0.5, 0.5)) < 0.12, label)


func _check_stair_emitters(art: Node, enabled: bool, opening: bool, label: String) -> void:
	var stair := art.find_child("V021西北贴墙L型楼梯", true, false)
	if not is_instance_valid(stair):
		_check(false, label + " 缺正式 L 梯")
		return
	var original_energies := art.get("_emission_energy_by_material") as Dictionary
	var count := 0
	var lit := 0
	var ok := true
	for visual: MeshInstance3D in stair.find_children("*", "MeshInstance3D", true, false):
		if visual.mesh == null:
			continue
		var node_name := str(visual.name)
		var step_emitter := node_name.begins_with("L梯V017缓坡_") and ("_导光_" in node_name or "_橙色踏步灯_" in node_name)
		for surface in visual.mesh.get_surface_count():
			var material := visual.get_active_material(surface) as BaseMaterial3D
			if material == null or not material.emission_enabled:
				continue
			if step_emitter:
				count += 1
				var energy := float(original_energies.get(material.get_instance_id(), -1.0))
				var actual := material.emission_energy_multiplier
				lit += int(actual > 0.001)
				ok = ok and energy > 0.0 and is_equal_approx(actual, energy if enabled else 0.0)
			elif opening:
				ok = ok and material.emission_energy_multiplier <= 0.001
	print("STAIR_EMISSION %s surfaces=%d lit=%d" % [label, count, lit])
	_check(count == 64 and lit == (64 if enabled else 0) and ok, label + " 仅原两跑踏步自发光按既定能量切换")


func _check_lamps(art: Node, expected: Array, label: String) -> void:
	var actual: Array[String] = []
	for lamp: OmniLight3D in art.find_children("*", "OmniLight3D", true, false):
		if lamp.is_visible_in_tree() and lamp.light_energy > 0.001:
			actual.append(str(lamp.name))
	var wanted := expected.duplicate()
	wanted.sort()
	actual.sort()
	_check(actual == wanted, "%s：真实正在照明的节点=%s" % [label, str(actual)])
	for lamp_name: String in expected:
		var original: Dictionary = _authored_lamps.get(lamp_name, {})
		var lamp := original.get("node") as OmniLight3D
		_check(is_instance_valid(lamp) and art.is_ancestor_of(lamp) and lamp.is_visible_in_tree() and is_equal_approx(lamp.light_energy, float(original.get("energy", -1.0))),
			"实际灯实例与作者能量不变：%s" % lamp_name)
	for light: WastelandLight3D in _base.find_children("*", "WastelandLight3D", true, false):
		_check(float(light.get_snapshot().get("current_energy", 0.0)) <= 0.001, "开场主顶灯不额外照明")


func _check_restored_lamps(switch_on: bool) -> void:
	for lamp_name: String in _authored_lamps:
		var original: Dictionary = _authored_lamps[lamp_name]
		var lamp := original.get("node") as OmniLight3D
		var expected := switch_on and BaseManager.is_base_power_on() and bool(original.get("visible", false))
		_check(is_instance_valid(lamp) and lamp.visible == expected and is_equal_approx(lamp.light_energy, float(original.energy))
			and lamp.light_color.is_equal_approx(original.color) and is_equal_approx(lamp.omni_range, float(original.range))
			and is_equal_approx(lamp.omni_attenuation, float(original.attenuation)) and lamp.shadow_enabled == bool(original.shadow),
			"恢复作者灯原能量、颜色、范围、阴影和常规开关：" + lamp_name)


func _trace_mask_frame(label: String) -> void:
	var anchor: Variant = _prologue.resolve_anchor("mask_screen")
	var camera := _tower.player.camera
	if not (anchor is Dictionary) or not is_instance_valid(camera):
		_check(false, "面罩实际取景锚点可用：" + label)
		return
	var frame := anchor as Dictionary
	var center: Vector3 = frame["position"]
	var basis: Basis = frame["basis"]
	var offset := basis.inverse() * (camera.global_position - center)
	var uv := camera.unproject_position(center) / camera.get_viewport().get_visible_rect().size
	var aim := (-camera.global_basis.z).dot((center - camera.global_position).normalized())
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, center, TowerDescent3D.CAMERA_WALL_COLLISION_MASK, [_tower.player.get_rid()])
	ray.hit_from_inside = true
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	print("MASK_FRAME %s t=%.3f alpha=%.3f camera_offset=%s center_uv=%s aim=%.4f hit=%s" % [label, NarrativeDirector.active_time(), _dim_alpha(), offset, uv, aim, str(hit.get("collider", "clear"))])
	_check(not camera.is_position_behind(center) and offset.z < -camera.near and aim > 0.98
		and uv.distance_to(Vector2(0.5, 0.5)) < 0.08 and hit.is_empty(), "黑幕下至渐亮后的机位始终正对真实面罩：" + label)


func _check_ground_pickup_frame(pickup: GroundLootPickup3D) -> void:
	if not is_instance_valid(pickup):
		_check(false, "P3 镜头展示时真实地面道具仍存在")
		return
	var visual := pickup.find_child("LootVisual", false, false) as Node3D
	var camera := _tower.player.camera
	if visual == null or camera == null:
		_check(false, "P3 实际地面模型与相机可用")
		return
	var snapshot := pickup.get_model_snapshot()
	var visible_meshes := 0
	for candidate: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if candidate.mesh != null and candidate.is_visible_in_tree():
			visible_meshes += 1
	var center := visual.global_position
	var viewport_size := camera.get_viewport().get_visible_rect().size
	var uv := camera.unproject_position(center) / viewport_size
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, center, TowerDescent3D.CAMERA_WALL_COLLISION_MASK, [_tower.player.get_rid()])
	ray.hit_from_inside = true
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	print("PICKUP_FRAME t=%.3f center=%s camera=%s uv=%s distance=%.3f hit=%s meshes=%d visible_meshes=%d settled=%s" % [NarrativeDirector.active_time(), _base.to_local(center), _base.to_local(camera.global_position), uv, camera.global_position.distance_to(center), str(hit.get("collider", "clear")), int(snapshot.get("mesh_count", 0)), visible_meshes, str(not bool(snapshot.get("spawn_animating", true)))])
	_check(NarrativeDirector.is_camera_override_active() and visual.is_visible_in_tree()
		and visible_meshes > 0 and not bool(snapshot.get("spawn_animating", true))
		and not camera.is_position_behind(center) and uv.distance_to(Vector2(0.5, 0.5)) <= 0.12
		and hit.is_empty(), "P3 地面道具落稳后位于无阻挡的实际镜头中央")
	_check(camera.global_position.distance_to(center) > 7.0, "P3 保留正常俯视取景距离，不再给道具特写")


func _dim_alpha() -> float:
	# 黑幕已收敛成 `ScreenVeil` 组件，探针读组件接口而不是它的子节点。
	return float(_prologue.call("screen_dim_alpha"))


func _at(id: String, time: float, seconds: float) -> void:
	await _until(func() -> bool: return NarrativeDirector.active_id() != id or NarrativeDirector.active_time() >= time, seconds)
	_check(NarrativeDirector.active_id() == id and NarrativeDirector.active_time() >= time, "%s 到达 %.2fs" % [id, time])


func _capture(label: String) -> void:
	if _capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image.save_png(_capture_dir.path_join(label + ".png")) == OK, "真实渲染记录：" + label)


func _move(point: Vector3) -> void:
	_tower.player.global_position = point
	_tower.player.velocity = Vector3.ZERO
	_tower.call("_refresh_physical_location_authority", true)


func _set_move(direction: Vector3) -> void:
	var strengths := [maxf(-direction.x, 0.0), maxf(direction.x, 0.0), maxf(-direction.z, 0.0), maxf(direction.z, 0.0)]
	for i in MOVE_ACTIONS.size():
		if strengths[i] > 0.001:
			Input.action_press(MOVE_ACTIONS[i], strengths[i])
		else:
			Input.action_release(MOVE_ACTIONS[i])


func _walk_to(point: Vector3, label: String, expected_cue := "") -> bool:
	var actor := _tower.player
	var arrived := false
	for _frame in 540:
		if not expected_cue.is_empty() and NarrativeDirector.active_id() == expected_cue:
			arrived = true
			break
		if actor.input_locked:
			break
		if _planar_to(actor.global_position, point) < 0.20 and absf(actor.global_position.y - point.y) < 0.34:
			_set_move(Vector3.ZERO)
			if expected_cue.is_empty():
				arrived = true
			else:
				await _until(func() -> bool: return NarrativeDirector.active_id() == expected_cue, 0.4)
				arrived = NarrativeDirector.active_id() == expected_cue
			break
		var step := point - actor.global_position
		step.y = 0.0
		_set_move(step.normalized())
		await get_tree().physics_frame
	_set_move(Vector3.ZERO)
	_check(arrived, "%s（实际 %s / %s）" % [label, _base.to_local(actor.global_position), _base.to_local(point)])
	if not arrived:
		for i in actor.get_slide_collision_count():
			var hit := actor.get_slide_collision(i)
			print("PROLOGUE_WALK_BLOCKER ", hit.get_collider(), " ", hit.get_position(), " ", hit.get_normal())
	return arrived


func _planar_to(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _completed(id: String, seconds: float) -> bool:
	await _until(func() -> bool: return _reasons.has(id), seconds)
	var ok := BaseManager.has_narrative_completed(id) and str(_reasons.get(id, "")) == "flow.end"
	_check(ok, "%s 正常完成（%s）" % [id, _reasons.get(id, "超时")])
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
