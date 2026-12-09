extends Node

## 正式 Dungeon3D test_mode fixture；不冒充人工从基地进关的完整流程。
const DUNGEON := preload("res://scenes/Dungeon3D.tscn")
const PANEL := preload("res://scenes/WeaponAssemblyTreePanel.tscn")
const TRANSITION := preload("res://src/ui/weapon_build/WeaponHologramTransition.gd")
const TALENT_TILE := preload("res://src/ui/weapon_build/WeaponTalentTile.gd")
var _dungeon: Dungeon3D
var _player: Player3D
var _checks: Array[Dictionary] = []
var _failures: Array[String] = []
var _evidence: Dictionary = {}
var _output := ""
var _render := false
var _stage := "启动"
const MOTION_INTERVAL := 0.09
var _record_motion_requested := false
var _recording := false
var _motion_pending := false
var _motion_elapsed := 0.0
var _motion_frames := 0
var _motion_output := ""
var _motion_started_msec := 0
var _motion_duration := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("WEAPON_HOLOGRAM_VERIFY_ISOLATED") != "1":
		push_error("必须先隔离 APPDATA/custom_user_dir，再启动专项")
		get_tree().quit(2)
		return
	_output = OS.get_environment("SHELLSTORM_VERIFICATION_OUTPUT")
	var project_dir := ProjectSettings.globalize_path("res://").replace("\\", "/").simplify_path().trim_suffix("/").to_lower()
	var output_dir := ProjectSettings.globalize_path(_output).replace("\\", "/").simplify_path().trim_suffix("/").to_lower()
	if not _output.is_absolute_path() or output_dir == project_dir or output_dir.begins_with(project_dir + "/"):
		push_error("证据目录必须显式指定且在工程外")
		get_tree().quit(2)
		return
	_render = DisplayServer.get_name() != "headless"
	_record_motion_requested = OS.get_cmdline_user_args().has("--record-motion")
	if _record_motion_requested:
		_check(_render, "连续帧采集禁止headless")
	_check(not _output.is_empty() and not ProjectSettings.globalize_path("user://").begins_with(ProjectSettings.globalize_path("res://")), "证据与用户档隔离")
	_checkpoint()
	var host_started := Time.get_ticks_msec()
	_dungeon = DUNGEON.instantiate() as Dungeon3D
	_dungeon.test_mode = true
	_dungeon.run_seed_override = 20261116
	add_child(_dungeon)
	if not await _wait(func() -> bool: return _dungeon.is_node_ready() and is_instance_valid(_dungeon.player) and _dungeon.player.is_node_ready() and _dungeon.player.get_weapon_tree() != null, "正式宿主异步ready与武器树就绪", 30.0):
		_finish()
		return
	# 先让宿主 deferred 初始化及首帧渲染完成，不把冷启动阻塞计入 K 动画。
	await get_tree().process_frame
	if _render:
		await RenderingServer.frame_post_draw
	await get_tree().process_frame
	_evidence["host_cold_start_seconds"] = (Time.get_ticks_msec() - host_started) / 1000.0
	_player = _dungeon.player
	FateCardGameBridge.set_player(_player)
	var extraction_before := BaseManager.get_extraction_points()
	_check(get_viewport().get_camera_3d() != null, "正式游戏背景相机存在")
	# test_mode 的起始房间偏暗；只给真实玩家背景添加显式验收地板与灯，不画替代UI。
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "VerificationFixtureFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(26, 26)
	floor_mesh.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.22, 0.29, 0.34)
	material.roughness = 0.9
	floor_mesh.material_override = material
	_dungeon.add_child(floor_mesh)
	floor_mesh.global_position = _player.global_position + Vector3(0, -0.03, 0)
	var light := DirectionalLight3D.new()
	light.name = "VerificationFixtureLight"
	light.rotation_degrees = Vector3(-55, -25, 0)
	light.light_energy = 1.3
	_dungeon.add_child(light)
	_evidence["background_fixture"] = "正式Dungeon3D、Player3D、游戏相机；专项额外地板与照明"
	if not OS.get_cmdline_user_args().has("--fifth-card-only"):
		_check_effect_brief_catalog()
		await _check_hud_corners()
		await _check_board_and_k()
		await _check_purchases()
		await _check_compatibility_panels()
	await _check_pistol_fifth_card()
	_check(BaseManager.get_extraction_points() == extraction_before, "局外抽取点全程不变")
	_finish()

func _check(ok: bool, label: String) -> void:
	_checks.append({"stage": _stage, "label": label, "passed": ok})
	if not ok:
		_failures.append(_stage + " / " + label)
		print("FAIL: ", _failures[-1])
	_checkpoint()

func _set_stage(value: String) -> void:
	_stage = value
	print("QA_STAGE ", value)
	_checkpoint()

func _wait(predicate: Callable, label: String, seconds := 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		if bool(predicate.call()):
			return true
		await get_tree().process_frame
	_check(false, "等待超时：" + label)
	return false

func _panel_idle(panel: Control) -> bool:
	return not panel.has_meta(TRANSITION.TWEEN_KEY)

func _board_snapshot(board: Control) -> Dictionary:
	return board.call("get_presentation_snapshot") as Dictionary

func _check_root_connection(board: Control, label: String) -> void:
	var snapshot := _board_snapshot(board)
	var connection: Dictionary = snapshot.get("root_connection", {})
	var points: PackedVector2Array = connection.get("points", PackedVector2Array())
	_check(points.size() == 4, label + "根连线四点契约")
	if points.size() != 4:
		return
	var inverse := board.get_global_transform_with_canvas().affine_inverse()
	var preview := board.get("_preview") as Control
	var projected := preview.get_node_or_null("ProjectedTexture") as Control
	if projected == null:
		projected = preview
	var center := inverse * projected.get_global_transform_with_canvas() * (projected.size * 0.5)
	var scroll := board.get("_scroll") as ScrollContainer
	var viewport_start := inverse * scroll.get_global_transform_with_canvas() * Vector2.ZERO
	var viewport_end := inverse * scroll.get_global_transform_with_canvas() * scroll.size
	var card_rect := board.call("get_slot_global_rect", 1) as Rect2
	var card_entry := inverse * Vector2(card_rect.position.x, card_rect.get_center().y)
	var visible_entry := Rect2(viewport_start, viewport_end - viewport_start).has_point(card_entry)
	var expected_entry := card_entry if visible_entry else Vector2(viewport_start.x, clampf(card_entry.y, viewport_start.y, viewport_end.y))
	var finite := true
	for point: Vector2 in points:
		finite = finite and point.is_finite()
	_check(finite, label + "根连线无NaN/Inf")
	var divider_x := clampf(board.size.x * 0.235, 180.0, 268.0) + 12.0
	var expected_midline := Vector2(divider_x, expected_entry.y)
	_check(points[0].distance_to(expected_midline) < 0.1 and absf(points[0].x - viewport_start.x) > 12.0 and points[0].distance_to(center) > 30.0, label + "根起点接在实际绘制的分隔线，不是视口边或枪身中心")
	_check(points[1].x > points[0].x and is_equal_approx(points[1].y, points[0].y), label + "根第一段向右水平")
	_check(points[3].distance_to(expected_entry) < 0.1 and bool(connection.get("clipped", false)) == not visible_entry, label + "终点为首卡实际左中或滚出后的viewport边")
	_check(bool(connection.get("active", false)) == bool((snapshot.cards as Array)[0].occupied), label + "根线仅已刻印active")
	_check((snapshot.flow_segments as Array).size() == int(snapshot.slot_count), label + "getflowsegments保持原槽数")
	_evidence["root_" + label] = connection

func _check_root_layouts(board: Control) -> void:
	var old_compact := bool(board.get("_compact"))
	var old_scale := board.scale
	var scroll := board.get("_scroll") as ScrollContainer
	var old_scroll := scroll.scroll_horizontal
	for compact in [false, true]:
		for factor in [1.0, 0.68]:
			board.call("set_compact", compact)
			board.scale = Vector2.ONE * factor
			scroll.scroll_horizontal = 0
			await get_tree().process_frame
			_check_root_connection(board, "compact%s_scale%s" % [compact, factor])
			board.call("ensure_slot_visible", 12)
			await get_tree().process_frame
			_check_root_connection(board, "scroll_compact%s_scale%s" % [compact, factor])
	board.scale = old_scale
	board.call("set_compact", old_compact)
	scroll.scroll_horizontal = old_scroll
	await get_tree().process_frame

func _check_hex_socket_palette(board: Control, label: String) -> void:
	var empty_count := 0
	for socket: Control in board.get("_sockets") as Array:
		var occupied := bool(socket.get("occupied"))
		empty_count += int(not occupied)
		var hexagon := _socket_hex_snapshot(socket)
		_check(hexagon.get("vertices", PackedVector2Array()).size() == 6, label + "六边形图腾")
		_check(bool(hexagon.get("locked", false)) == not occupied and hexagon.get("ink") == (Color("ff6159") if occupied else Color("a5a5a5")), label + "已购红色、未点亮灰色")
	_check(empty_count > 0, label + "仍展示未点亮格")


func _socket_hex_snapshot(socket: Node) -> Dictionary:
	var totem := socket.find_child("FateSocketTotem", true, false) as Control
	return totem.call("get_icon_snapshot") as Dictionary if totem != null else {}


func _hud_rects() -> Dictionary:
	var result := {}
	for node_name: String in ["PlayerStatusBlock", "DungeonMinimap3D", "HudDashCooldownRing", "CurrentWeaponPanel", "QuickItemHUD_0", "QuickItemHUD_1", "RunLootReadout"]:
		var node := _dungeon.find_child(node_name, true, false) as Control
		result[node_name] = node.get_global_rect()
	return result

func _hud_settled(obscured: bool, coin_obscured: bool) -> bool:
	return is_equal_approx(float(_dungeon.get("_hud_corner_progress")), float(obscured)) and is_equal_approx(float(_dungeon.get("_hud_coin_progress")), float(coin_obscured))

func _check_hud_offscreen(balance_exempt: bool, label: String) -> void:
	var viewport := get_viewport().get_visible_rect()
	var rects := _hud_rects()
	for key: String in rects:
		var visible := viewport.intersects(rects[key])
		_check(visible == (balance_exempt and key == "RunLootReadout"), "%s %s" % [label, key])

func _check_hud_corners() -> void:
	_set_stage("HUD四角与背包模态")
	var inventory := _dungeon.get("_inventory_ui") as Control
	var rest := _hud_rects()
	inventory.call("set_inventory_panel_open", true)
	await _wait(func() -> bool: return _hud_settled(true, true), "背包打开时HUD退到四角")
	_check_hud_offscreen(false, "背包不豁免余额")
	for i in range(3):
		inventory.call("set_inventory_panel_open", false)
		await get_tree().process_frame
		inventory.call("set_inventory_panel_open", true)
		await get_tree().process_frame
	inventory.call("set_inventory_panel_open", false)
	await _wait(func() -> bool: return _hud_settled(false, false), "背包快关后HUD归位")
	_check(_hud_rects() == rest, "背包快开关后四角精确复位")
	var reduced: Variant = ProjectSettings.get_setting("accessibility/reduce_motion", false)
	ProjectSettings.set_setting("accessibility/reduce_motion", true)
	inventory.call("set_inventory_panel_open", true)
	_check(_hud_settled(true, true), "减少动效：背包打开立即退场")
	inventory.call("set_inventory_panel_open", false)
	_check(_hud_settled(false, false) and _hud_rects() == rest, "减少动效：背包关闭立即无漂移归位")
	ProjectSettings.set_setting("accessibility/reduce_motion", reduced)
	_evidence["hud_rest_rects"] = rest
	await _capture("hud_restored")

func _preview_id(board: Control) -> String:
	return str(_board_snapshot(board).get("weapon_instance_id", ""))

func _slide_idle(presentation: Control) -> bool:
	return int(presentation.get("_slide").get("requested_slot")) < 0

func _press_arrow(presentation: Control, next: bool) -> void:
	var button := presentation.find_child("PreviewNextWeapon" if next else "PreviewPreviousWeapon", true, false) as Button
	_check(button != null and not button.disabled, "正式翻页箭头可用")
	if button != null:
		button.pressed.emit()

func _check_preview_slide(presentation: Control, moving_page: Control, board: Control, label: String) -> void:
	var origin := moving_page.position
	var active := _player.get_active_weapon_slot()
	var current := _player.get_equipped_weapon_item_for_slot(active)
	var alternate := _player.get_equipped_weapon_item_for_slot(1 - active)
	var primary_id := _player.get_equipped_weapon_instance_id()
	var secondary_id := _player.get_equipped_weapon_instance_id_for_slot(1 - active)
	_press_arrow(presentation, true)
	if await _wait(func() -> bool: return moving_page.position.x < origin.x - 4.0 and _preview_id(board) == primary_id, label + "旧页向左退场且暂不换枪"):
		_check(is_equal_approx(moving_page.position.y, origin.y), label + "退场只移动水平方向")
		await _capture(label + "_outgoing")
	if await _wait(func() -> bool: return moving_page.position.x > origin.x + 4.0 and _preview_id(board) == secondary_id, label + "新页从右侧进场"):
		await _capture(label + "_incoming")
	await _wait(func() -> bool: return _slide_idle(presentation), label + "进场结束")
	_check(moving_page.position.is_equal_approx(origin) and _preview_id(board) == secondary_id, label + "新页归位")
	# 模拟视口改变和方向反转；旧 tween 不得留下离屏终点。
	_press_arrow(presentation, false)
	await get_tree().process_frame
	var window := get_window()
	var initial := window.size
	window.size = initial + Vector2i(100, 0)
	await get_tree().process_frame
	for i in range(4):
		_press_arrow(presentation, i % 2 == 0)
		await get_tree().process_frame
	window.size = initial
	await _wait(func() -> bool: return _slide_idle(presentation), label + "快切与resize后结束")
	_check(moving_page.is_visible_in_tree() and moving_page.position.is_equal_approx(origin) and _preview_id(board) == primary_id, label + "快切后在原点显示当前枪")
	_check(_player.get_active_weapon_slot() == active and _player.get_equipped_weapon_item_for_slot(active) == current and _player.get_equipped_weapon_item_for_slot(1 - active) == alternate, label + "只读预览不切枪或改写任一实例")
	var previous: Variant = ProjectSettings.get_setting("accessibility/reduce_motion", false)
	ProjectSettings.set_setting("accessibility/reduce_motion", true)
	_press_arrow(presentation, true)
	_check(_slide_idle(presentation) and moving_page.position.is_equal_approx(origin) and _preview_id(board) == secondary_id, label + "减少动效即时换页，无水平位移")
	_press_arrow(presentation, false)
	ProjectSettings.set_setting("accessibility/reduce_motion", previous)

func _check_board_and_k() -> void:
	_set_stage("正式K页与通用步枪8/10/12巢")
	var rifle := WeaponInstance.from_item(ItemRegistry.get_instance().get_item("weapon_rifle"))
	_check(rifle != null and rifle.fate_slot_capacity == 8, "8/10/12滚动夹具明确使用非pistol通用步枪")
	_check(bool(_player.equip_weapon_item(rifle.to_item_dictionary()).get("success", false)), "通用步枪夹具正式装备")
	var instance := _player.get_equipped_weapon_instance()
	_check(instance != null, "真实武器实例存在")
	if instance == null:
		return
	instance.fate_slot_capacity = 12
	instance.fate_upgrades.clear()
	var tree := _player.get_weapon_tree()
	var root := tree.get_root()
	var attachment := BlueprintRegistry.create_assembly_node("attach_big_mag")
	_check(attachment != null and tree.mount(root, AssemblyNode.SlotType.MAGAZINE, attachment), "真实可换配件装配")
	for card: FateCard in [FateCardPresets.overclock(), FateCardPresets.armor_pierce(), FateCardPresets.chain_lightning(), FateCardPresets.gun_on_gun()]:
		if card.get_stable_card_id() == FateCardPresets.armor_pierce().get_stable_card_id():
			card.set_orientation(FateCard.Orientation.REVERSED)
		# 每次正式提交都会重建运行树，不得复用上次提交前的 root。
		var source: AssemblyNode = _player.get_weapon_tree().get_root() if FateCardGameBridge.requires_source_selection(card) else null
		var result := FateCardGameBridge.apply_card(card, source)
		_check(bool(result.get("success", false)), "领域应用四种不同卡：" + card.get_stable_card_id())
	var alternate := WeaponInstance.from_item(ItemRegistry.get_instance().get_item("weapon_shotgun"))
	var alternate_slot := 1 - _player.get_active_weapon_slot()
	_check(alternate != null and bool(_player.equip_weapon_item_to_slot(alternate.to_item_dictionary(), alternate_slot).get("success", false)), "副槽真实装备仅作只读浏览夹具")
	var hud_rest := _hud_rects()
	var key := InputEventKey.new()
	key.keycode = KEY_K
	key.physical_keycode = KEY_K
	key.pressed = true
	var k_cold_started := Time.get_ticks_msec()
	_start_motion()
	_dungeon.call("_unhandled_input", key)
	var panel := _dungeon.get("_weapon_panel") as WeaponAssemblyTreePanel
	_check(panel != null and panel.scene_file_path == PANEL.resource_path, "K入口实例化正式PackedScene")
	if panel == null:
		return
	_check(_player.input_locked, "K展开即时锁住玩家")
	var anchor := panel.pivot_offset
	var expected := TRANSITION._project_anchor(panel, _player)
	_check(anchor.distance_to(expected) < 1.0, "K动画锚点来自真实武器投影")
	var board := panel.get_build_board()
	_check(panel.is_node_ready() and board.is_node_ready() and board.is_inside_tree() and board.get("_weapon_tree") == _player.get_weapon_tree(), "K计时前正式board已ready并绑定当前树")
	# 首次可见的 SubViewport/卡面会冷渲染；只分离这一帧，不等待动画完成、不手动推进Tween。
	await get_tree().process_frame
	if _render:
		await RenderingServer.frame_post_draw
	await get_tree().process_frame
	var k_timing: Dictionary = {"cold_entry_seconds": (Time.get_ticks_msec() - k_cold_started) / 1000.0,
		"animation_timeout_seconds": 8.0, "paused": get_tree().paused, "panel_process_mode": panel.process_mode,
		"idle_after_first_frame": _panel_idle(panel)}
	_evidence["k_timing"] = k_timing
	_checkpoint()
	var animation_started := Time.get_ticks_msec()
	var animation_finished := await _wait(func() -> bool: return _panel_idle(panel), "K展开动画完成")
	k_timing["animation_wait_seconds"] = (Time.get_ticks_msec() - animation_started) / 1000.0
	k_timing["completed"] = animation_finished
	if not animation_finished:
		var tween: Tween = panel.get_meta(TRANSITION.TWEEN_KEY) if panel.has_meta(TRANSITION.TWEEN_KEY) else null
		k_timing["tween_valid"] = tween != null and tween.is_valid()
		k_timing["tween_running"] = tween != null and tween.is_running()
		k_timing["tween_elapsed"] = tween.get_total_elapsed_time() if tween != null and tween.is_valid() else -1.0
	_checkpoint()
	_check(board.scene_file_path == "res://assets/art/ui/weapon_build/weapon_build_board.tscn", "正式共享board场景")
	var before := _player.get_equipped_weapon_item().duplicate(true)
	for capacity in [8, 10, 12]:
		_player.get_equipped_weapon_instance().fate_slot_capacity = capacity
		panel.refresh_from_owner()
		var snapshot := _board_snapshot(board)
		_check(int(snapshot.slot_count) == capacity and (snapshot.cards as Array).size() == capacity, "%d巢数量" % capacity)
		for entry: Dictionary in snapshot.cards:
			_check(bool(entry.shows_back) == (not bool(entry.occupied)), "%d巢卡面/空卡背：%d" % [capacity, int(entry.slot_index)])
		for segment: Dictionary in snapshot.flow_segments:
			_check(bool(segment.active) == (int(segment.to_slot) <= int(snapshot.used)), "flow只激活已刻印链路：%d/%d" % [capacity, int(segment.to_slot)])
	_player.get_equipped_weapon_instance().fate_slot_capacity = 12
	panel.refresh_from_owner()
	var snapshot := _board_snapshot(board)
	_check(int(snapshot.used) == 4, "四张不同卡已刻槽")
	_check(int(snapshot.branch_count) > 0, "真实挂枪分支可见")
	var preview := snapshot.preview as Dictionary
	_check(int(preview.get("mesh_count", 0)) > 0 and bool(preview.get("uses_world_model_factory", false)), "真实3D原枪模型工厂")
	var sockets := board.get("_sockets") as Array
	_check(_socket_hex_snapshot(sockets[1]).get("mark") == "▽", "逆位刻印使用反向图腾")
	_check(bool(_socket_hex_snapshot(sockets[11]).get("locked", false)), "第12空巢呈灰色")
	_check_hex_socket_palette(board, "K页")
	_check_socket_captions(board, "K页")
	var global_back_host := Control.new()
	add_child(global_back_host)
	var global_back := FateCardView.build_back_layer(global_back_host)
	_check(global_back != null and global_back.material == null and global_back.modulate == Color.WHITE, "全局翻牌卡背不受空巢暗色影响")
	global_back_host.queue_free()
	await _check_root_layouts(board)
	_check_root_connection(board, "k_build")
	await _capture("k_build")
	board.call("ensure_slot_visible", 12)
	await _wait(func() -> bool:
		var scroll := board.get("_scroll") as ScrollContainer
		return scroll.get_global_rect().encloses(board.call("get_slot_global_rect", 12) as Rect2), "滚动第12槽进入裁剪区")
	_check(int(_board_snapshot(board).scroll_horizontal) > 0, "第12槽确实发生横向滚动")
	await _capture("k_slot12")
	board.call("refresh_from_owner")
	_check(before == _player.get_equipped_weapon_item(), "只读刷新与滚动不改变领域快照")
	var center := panel.get_global_rect().get_center()
	_check(center.distance_to(get_viewport().get_visible_rect().get_center()) < 2.0, "K页动画后居中")
	panel.hide_panel()
	_check(panel.visible and _player.input_locked, "K关闭动画结束前保持可见与输入锁")
	panel.show_panel()
	panel.hide_panel()
	panel.show_panel()
	await _wait(func() -> bool: return _panel_idle(panel), "快速开闭最终展开")
	_check(panel.visible and panel.scale.is_equal_approx(Vector2.ONE) and panel.get_global_rect().get_center().distance_to(center) < 1.0, "快速开闭无缩放累积及布局漂移")
	await _wait(func() -> bool: return _hud_settled(true, true), "K页四角退场")
	_check_hud_offscreen(false, "K页不豁免余额")
	_dungeon.call("_start_player_status_shake")
	_dungeon.call("_tick_player_status_shake", 0.03)
	var shaken := _hud_rects()
	_dungeon.call("_end_player_status_shake")
	_check(shaken["PlayerStatusBlock"].position.distance_to(_hud_rects()["PlayerStatusBlock"].position) > 0.1, "受击震动仍叠加到已退场的状态块")
	_check_hud_offscreen(false, "震动结束不归还模态位移")
	await _check_preview_slide(panel, panel, board, "k_preview")
	var original := _player.get_equipped_weapon_item().duplicate(true)
	var candidate := WeaponInstance.from_item(ItemRegistry.get_instance().get_item("weapon_pistol"))
	var other := candidate.to_item_dictionary() if candidate != null else {}
	var switched := _player.equip_weapon_item(other)
	_evidence["weapon_switch_result"] = switched
	_check(bool(switched.get("success", false)), "真实切换武器")
	await _wait(func() -> bool: return str(_board_snapshot(board).get("weapon_instance_id", "")) == _player.get_equipped_weapon_instance_id(), "切枪自动重绑")
	_check(int(_board_snapshot(board).used) == 0, "新枪不继承旧枪刻槽")
	_check_root_connection(board, "空枪inactive")
	_check(bool(_player.equip_weapon_item(original).get("success", false)), "恢复原武器")
	await _wait(func() -> bool: return int(_board_snapshot(board).used) == 4, "原枪重绑恢复四槽")
	_evidence["k_board"] = _board_snapshot(board)
	_press_arrow(panel, true)
	await get_tree().process_frame
	panel.hide_panel()
	await _wait(func() -> bool: return not panel.visible, "K关闭完整动画")
	_check(not _player.input_locked, "K完全关闭后释放输入")
	await _wait(func() -> bool: return _hud_settled(false, false), "K页关闭后HUD归位")
	_check(_hud_rects() == hud_rest and _slide_idle(panel), "K页翻页中退出后四角精确复位、无悬挂翻页")

func _check_effect_brief_catalog() -> void:
	var expected := {
		"fate_scale_node": ["放大增伤", "缩小提速"], "fate_overclock": ["高速连射", "慢射重击"],
		"fate_armor_pierce": ["滚石弹", "碎石击退"], "fate_bullet_carry_gun": ["携枪前射", "携枪后射"],
		"fate_gun_on_gun": ["副枪跟射", "背挂跟射"], "fate_attachment_parasite": ["命中触发", "换弹触发"],
		"fate_living_bullet": ["追踪近敌", "追踪远敌"], "fate_turret_on_land": ["落地炮台", "移动炮台"],
		"fate_home_on_land": ["返航伤敌", "回程增伤"], "fate_bullet_return": ["命中折返", "返枪补弹"],
		"fate_chain_lightning": ["连锁闪电", "五连闪电"], "fate_bounce_bullet": ["墙壁弹跳", "反弹增伤"],
		"fate_barrage_copy": ["双波弹幕", "前后弹幕"], "fate_fuse_fire": ["火焰灼烧", "长效灼烧"],
		"fate_fuse_frost": ["命中冻结", "命中减速"], "fate_fuse_poison": ["叠毒伤害", "延时毒爆"],
		"fate_out_of_control": ["随机乱射", "锥形乱射"], "fate_gluttony": ["命中成长", "未中蓄势"],
		"fate_explode_reload": ["换弹爆炸", "换弹聚怪"], "fate_every_seventh": ["七发爆破", "换弹强首发"],
		"fate_crit_kill": ["击杀必暴", "暴杀增伤"], "fate_huge_scale": ["巨化增伤", "缩体疾速"]}
	var count := 0
	for card: FateCard in FateCardPresets.playable_presets():
		if card.scope != FateCard.Scope.WEAPON:
			continue
		var id := card.get_stable_card_id()
		_check(expected.has(id), "武器卡摘要独立映射覆盖：" + id)
		for reversed in [false, true]:
			var text := GameText.fate_effect_brief(id, reversed)
			_check(text.length() >= 1 and text.length() <= 5, "武器正逆摘要1至5字：%s/%s" % [id, reversed])
			_check(expected.has(id) and text == str(expected.get(id, ["", ""])[1 if reversed else 0]), "摘要准确映射：%s/%s" % [id, reversed])
			count += 1
	_check(count == 44, "22武器正逆共44摘要非零全覆盖")

func _check_scope_badge(face: TextureRect, badge: Control, label: String) -> void:
	_check(badge != null and badge.get_script().resource_path == "res://src/ui/weapon_build/FateScopeGlyph.gd" and badge.get_child_count() == 0, label + "scope纯向量无文字纹理子节点")
	if badge == null or face == null:
		return
	var actual := FateCardView.contained_texture_rect((face.get_parent() as Control).size, face.texture)
	_check(badge.position.distance_to(actual.position + Vector2(2, 2)) < 0.1 and is_zero_approx(badge.rotation), label + "scope位于实际卡面左上且不随逆位旋转")

func _check_socket_captions(board: Control, label: String) -> void:
	for socket: Control in board.get("_sockets") as Array:
		var brief := socket.find_child("EffectBrief", true, false) as Label
		var occupied := bool(socket.get("occupied"))
		_check(brief != null and brief.visible == occupied and (occupied or brief.text.is_empty()), label + "仅已装显示摘要，空巢/在途无label")
		if not occupied or brief == null:
			continue
		var record: Dictionary = socket.get("record")
		_check(brief.text == GameText.fate_effect_brief(str(record.get("stable_card_id", "")), str(record.get("orientation", "UPRIGHT")) == "REVERSED"), label + "已装摘要与记录方位一致")
		var glyph := socket.call("get_art_global_rect") as Rect2
		_check(brief.get_global_rect().position.y >= glyph.end.y and brief.position.y + brief.size.y <= socket.size.y + 0.1, label + "footer位于图腾下且不溢出")
		var branch := socket.get("_branch") as Label
		_check(branch.text.is_empty() or branch.position.y >= brief.position.y + brief.size.y, label + "footer不与挂枪来源重叠")


func _check_candidate_captions() -> void:
	var buttons: Array = _dungeon.get("_fate_choice_buttons")
	var choices: Array = _dungeon.get("_door_fate_choices")
	for index in mini(buttons.size(), choices.size()):
		var button := buttons[index] as Button
		var caption := button.get_meta("tarot_caption_label") as Label
		var id := str(button.get_meta("tarot_stable_card_id"))
		var card := choices[index] as FateCard
		_check(caption != null and caption.get_theme_font_size("font_size") == 18 and caption.text == FateCardView.caption_text(card, "", false), "候选功能18字号且不附加weaponname：" + id)
		_check_scope_badge(button.get_meta("tarot_face_node") as TextureRect, button.find_child("FateScopeBadge", true, false) as Control, "候选")

func _currency(target: int) -> void:
	var delta := target - GameManager.currency
	if delta > 0:
		GameManager.add_currency(delta)
	elif delta < 0:
		GameManager.spend_currency(-delta)

func _offers_ready() -> bool:
	var buttons := _dungeon.get("_fate_choice_buttons") as Array
	if buttons.size() != 3:
		return false
	var presentation := _dungeon.get("_fate_presentation") as Control
	if presentation == null or bool(presentation.get("_moving")):
		return false
	for button: Button in buttons:
		if not bool(button.get_meta("tarot_face_ready", false)):
			return false
	return true

func _open_offer(cards: Array[FateCard]) -> void:
	_dungeon.call("_close_door_fate_overlay")
	_check(_dungeon.show_reference_fate_overlay_for_test(), "正式购卡宿主打开")
	# 只替换fixture的候选输入，UI、报价、确认、提交均由正式宿主执行。
	var choices := _dungeon.get("_door_fate_choices") as Array
	choices.assign(cards)
	var quotes: Dictionary = {}
	for card in cards:
		quotes[card.get_stable_card_id()] = int(Dungeon3D.FATE_PRICE_BY_RARITY[int(card.card_rarity)])
	_dungeon.set("_fate_door_quote", quotes)
	_dungeon.call("_build_door_fate_overlay")
	await _wait(_offers_ready, "board入场/下移/三卡翻面完成")

func _press(index: int) -> void:
	var buttons := _dungeon.get("_fate_choice_buttons") as Array
	(buttons[index] as Button).pressed.emit()

func _confirm_ready() -> bool:
	return is_instance_valid(_dungeon.get("_fate_confirm"))

func _answer(accepted: bool) -> void:
	var confirm := _dungeon.get("_fate_confirm") as Control
	if confirm == null:
		_check(false, "确认控件存在")
		return
	for node: Node in confirm.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == ("是" if accepted else "否"):
			button.pressed.emit()
			return
	_check(false, "真实确认按钮存在")

func _not_busy() -> bool:
	return not bool(_dungeon.get("_fate_purchase_busy")) and not bool(_dungeon.get("_fate_feedback_locked"))

func _check_purchases() -> void:
	_set_stage("三卡稳定态与默认否确认")
	_currency(9999)
	var hud_rest := _hud_rects()
	await _open_offer([FateCardPresets.overclock(), FateCardPresets.fate_extra_loot(), FateCardPresets.fate_bless_dead()])
	var board := _dungeon.get("_fate_board") as Control
	var overlay := _dungeon.get("_fate_overlay") as Control
	_check(board.get_script().resource_path == "res://src/ui/weapon_build/WeaponBuildBoard.gd", "上三卡与下board正式共享实现")
	_check((_dungeon.get("_fate_presentation") as Node).get("row").get_child_count() == 3, "上方恰好三张正式候选")
	_check(int(_board_snapshot(board).used) == 4, "购卡board同源显示原枪四槽")
	_check_hex_socket_palette(board, "购卡构建板")
	var loot := _dungeon.find_child("RunLootReadout", true, false) as Label
	_check(loot != null and loot.is_visible_in_tree() and loot.get_theme_font_size("font_size") >= 30, "唯一金币读数放大可见")
	_check(overlay.find_child("FateCurrencyBalance", true, false) == null, "无第二金币余额")
	var exit_button := overlay.find_child("FateExitButton", true, false) as Button
	_check(exit_button != null and exit_button.size.x >= 180 and exit_button.size.y >= 40, "底部大退出按钮")
	_check_candidate_captions()
	_check_socket_captions(board, "购卡页")
	_check_root_connection(board, "purchase_stable")
	await _capture("purchase_stable")
	await _wait(func() -> bool: return _hud_settled(true, false), "购卡HUD退场但唯一余额保留")
	_check_hud_offscreen(true, "购卡仅豁免RunLootReadout")
	var presentation := _dungeon.get("_fate_presentation") as Control
	var row := presentation.get("row") as Control
	var row_rect := row.get_global_rect()
	var offers: Dictionary = _dungeon.call("_export_door_fate_snapshot")
	await _check_preview_slide(presentation, board, board, "purchase_preview")
	_check(row.is_visible_in_tree() and row.get_global_rect().is_equal_approx(row_rect) and _offers_ready(), "浏览不移动、隐藏或冻结上方候选")
	_check(offers == _dungeon.call("_export_door_fate_snapshot"), "浏览不改候选、方位、报价与已购状态")
	_press_arrow(presentation, true)
	await _wait(func() -> bool: return _slide_idle(presentation), "购卡停在另一把枪")
	var money := GameManager.currency
	var item := _player.get_equipped_weapon_item().duplicate(true)
	_press(0)
	if not await _wait(_confirm_ready, "武器不可逆确认出现"):
		return
	var focus := get_viewport().gui_get_focus_owner() as Button
	_check(focus != null and focus.text == "否", "确认默认焦点否")
	_check(GameManager.currency == money and _player.get_equipped_weapon_item() == item, "确认前不扣款不刻槽")
	_check(_slide_idle(presentation) and _preview_id(board) == _player.get_equipped_weapon_instance_id() and board.position.is_equal_approx(presentation.call("_board_destination")), "从副枪开始星卡购买，确认前即归回真正目标与布局")
	await _capture("confirmation")
	_answer(false)
	await _wait(_not_busy, "否取消事务完成")
	_check(GameManager.currency == money and _player.get_equipped_weapon_item() == item, "否取消保持领域和金币")
	_set_stage("成功提交一次与飞卡")
	_press_arrow(presentation, false)
	await get_tree().process_frame
	_press(0)
	if not await _wait(_confirm_ready, "再次确认"):
		return
	_answer(true)
	await _wait(func() -> bool: return int(_board_snapshot(board).get("pending_slot", -1)) > 0, "成功飞卡pending阶段")
	_check(bool(_dungeon.get("_fate_purchase_busy")), "提交期间保持忙锁")
	var arrow := presentation.find_child("PreviewNextWeapon", true, false) as Button
	_check(arrow.disabled and _slide_idle(presentation) and _preview_id(board) == _player.get_equipped_weapon_instance_id(), "飞卡期间不允许切预览，pending属于真实目标")
	_check_socket_captions(board, "在途")
	var deducted := GameManager.currency
	var used := _player.get_equipped_weapon_instance().fate_upgrades.size()
	_dungeon.call("_on_door_fate_selected", 0)
	_dungeon.call("_cancel_door_fate_selection")
	_check(GameManager.currency == deducted and _player.get_equipped_weapon_instance().fate_upgrades.size() == used and bool(_dungeon.get("_door_fate_active")) and not bool(_dungeon.get("_fate_overlay_closing")), "提交中拒绝重复购买和退出")
	var flight := board.get("_flight_surface") as Control
	await _wait(func() -> bool: return flight.get_child_count() > 0 or (board.get("_effects") as Control).get_child_count() > 0, "实际飞卡或脉冲节点")
	_capture_install_impact(board)
	await _capture("install_motion")
	await _wait(_not_busy, "完整飞卡与脉冲结束")
	_check(money - GameManager.currency == int(_dungeon.call("_fate_price", FateCardPresets.overclock())), "成功仅扣一次准确报价")
	_check(_player.get_equipped_weapon_instance().fate_upgrades.size() == 5 and int(_board_snapshot(board).used) == 5, "成功仅新增一个永久槽且board落巢")
	_dungeon.call("_on_door_fate_selected", 0)
	_check(GameManager.currency == deducted, "已购卡重复提交不扣钱")
	await _capture("assembled")
	_stop_motion()
	_evidence["assembled_board"] = _board_snapshot(board)
	_set_stage("世界角色卡不占枪槽")
	for index in [1, 2]:
		_press(index)
		await _wait(_not_busy, "世界/角色反馈完整结束")
		_check(_player.get_equipped_weapon_instance().fate_upgrades.size() == 5, "作用域卡不占枪槽：%d" % index)
		_check(bool((_dungeon.get("_door_fate_purchased") as Array)[index]), "作用域卡正式提交：%d" % index)
	_set_stage("同offer持久化候选冻结")
	var saved: Dictionary = _dungeon.call("_export_door_fate_snapshot")
	var json_saved: Dictionary = JSON.parse_string(JSON.stringify(saved))
	_dungeon.call("_close_door_fate_overlay")
	_check(bool(_dungeon.call("_import_door_fate_snapshot", json_saved)), "同offer JSON读档成功")
	_dungeon.call("_restore_pending_door_fate_overlay")
	await _wait(_offers_ready, "读档表现稳定")
	var restored: Dictionary = _dungeon.call("_export_door_fate_snapshot")
	_evidence["offer_before_reload"] = saved
	_evidence["offer_after_reload"] = restored
	var same_offer := int(saved.offer_id) == int(restored.offer_id) and (saved.cards as Array).size() == (restored.cards as Array).size()
	for index in mini((saved.cards as Array).size(), (restored.cards as Array).size()):
		var old: Dictionary = saved.cards[index]
		var current: Dictionary = restored.cards[index]
		for field in ["stable_card_id", "orientation", "purchased"]:
			same_offer = same_offer and old[field] == current[field]
		same_offer = same_offer and is_equal_approx(float(old.orientation_roll), float(current.orientation_roll)) and int(old.price) == int(current.price)
	for id: String in saved.quotes:
		same_offer = same_offer and restored.quotes.has(id) and int(saved.quotes[id]) == int(restored.quotes.get(id, -1))
	_check(same_offer, "读档候选方位报价已购位及offer_id不变")
	_set_stage("金币不足与满槽拒绝")
	_currency(0)
	await _open_offer([FateCardPresets.overclock(), FateCardPresets.fate_extra_loot(), FateCardPresets.fate_bless_dead()])
	_dungeon.call("_on_door_fate_selected", 0)
	_check(GameManager.currency == 0 and not _confirm_ready() and str(_dungeon.call("_fate_card_block_reason", 0)) == "insufficient", "金币不足不扣款不进入确认")
	_currency(9999)
	var instance := _player.get_equipped_weapon_instance()
	var capacity := instance.fate_slot_capacity
	instance.fate_slot_capacity = instance.fate_upgrades.size()
	_dungeon.call("_refresh_door_fate_prices")
	money = GameManager.currency
	_dungeon.call("_on_door_fate_selected", 0)
	_check(GameManager.currency == money and str(_dungeon.call("_fate_card_block_reason", 0)) == "slot_full", "满槽拒绝且零扣款")
	instance.fate_slot_capacity = capacity
	_set_stage("来源取消退款")
	await _open_offer([FateCardPresets.gun_on_gun(), FateCardPresets.fate_extra_loot(), FateCardPresets.fate_bless_dead()])
	money = GameManager.currency
	item = _player.get_equipped_weapon_item().duplicate(true)
	_press(0)
	if await _wait(_confirm_ready, "组合卡确认"):
		_answer(true)
		if await _wait(func() -> bool: return FateCardGameBridge.get_node_or_null("FateSourceSelectionPanel") != null, "真实来源选择窗口"):
			_check(GameManager.currency < money, "来源等待阶段真实预扣款")
			var source := FateCardGameBridge.get_node("FateSourceSelectionPanel")
			source.call("cancel")
			await _wait(_not_busy, "来源取消完整退款")
			_check(GameManager.currency == money and item == _player.get_equipped_weapon_item(), "来源取消全额退款且不刻槽")
			_check(not bool((_dungeon.get("_door_fate_purchased") as Array)[0]), "来源取消不标记已购")
	_set_stage("购卡完整退场")
	presentation = _dungeon.get("_fate_presentation") as Control
	_press_arrow(presentation, true)
	await get_tree().process_frame
	_dungeon.call("_cancel_door_fate_selection")
	_check(_player.input_locked, "购卡退场动画结束前输入仍锁")
	await _wait(func() -> bool: return not bool(_dungeon.get("_door_fate_active")) and _dungeon.get("_fate_overlay") == null, "购卡退场与节点清理")
	_check(not _player.input_locked, "购卡退场结束解锁")
	await _wait(func() -> bool: return _hud_settled(false, false), "购卡关闭后HUD归位")
	_check(_hud_rects() == hud_rest, "购卡多次重开并在翻页中退出，HUD四角精确复位")

func _check_pistol_fifth_card() -> void:
	_set_stage("豌豆原卡来源与第五张正式分歧")
	_player.weapon_talents_enabled = true
	var slot := _player.get_active_weapon_slot()
	var registry := ItemRegistry.get_instance()
	if not bool(_player.equip_weapon_item_to_slot(registry.get_item("weapon_pistol"), slot).get("success", false)):
		_check(false, "正式装备全新豌豆手枪")
		return
	_check(bool(_player.equip_weapon_item_to_slot(registry.get_item("weapon_rifle"), 1 - slot).get("success", false)), "准备真实来源副枪")
	var instance := _player.get_equipped_weapon_instance()
	for _index in range(4):
		_check(bool(FateCardGameBridge.apply_card_instance(FateCardPresets.bounce_bullet()).get("success", false)), "四张原卡在初始形态可装配")
	_check(not _player.has_pending_weapon_talent() and int(instance.get_fate_talent().card_count) == 4, "第四张后仍不弹形态")
	var mount := FateCardPresets.get_by_card_id("fate_gun_on_gun")
	mount.set_orientation(FateCard.Orientation.REVERSED, 0.75)
	_currency(9999)
	await _open_offer([mount, FateCardPresets.bounce_bullet(), FateCardPresets.fate_extra_loot()])
	var money := GameManager.currency
	var before := instance.to_item_dictionary()
	_press(0)
	if not await _wait(_confirm_ready, "豌豆保留原不可逆确认"):
		return
	_answer(true)
	var source_ready := func() -> bool: return FateCardGameBridge.get_node_or_null("FateSourceSelectionPanel") != null
	if not await _wait(source_ready, "豌豆挂枪按原卡打开来源选择"):
		return
	FateCardGameBridge.get_node("FateSourceSelectionPanel").call("cancel")
	if not await _wait(_not_busy, "豌豆取消来源后交易结束"):
		return
	_check(money == GameManager.currency and before == instance.to_item_dictionary() and not _player.has_pending_weapon_talent(),
		"取消退款、不入槽、不提前解锁")
	_press(0)
	if not await _wait(_confirm_ready, "豌豆可以重试真实购买"):
		return
	_answer(true)
	if not await _wait(source_ready, "豌豆重开来源选择"):
		return
	var physical_source: Button
	for value: Node in FateCardGameBridge.get_node("FateSourceSelectionPanel").find_children("*", "Button", true, false):
		var assembly := value.get_meta("fate_source", null) as AssemblyNode if value.has_meta("fate_source") else null
		if assembly != null and assembly.node_name == "GunBody_Rifle":
			physical_source = value as Button
			break
	_check(is_instance_valid(physical_source), "来源窗显示真实副槽步枪")
	if not is_instance_valid(physical_source):
		FateCardGameBridge.get_node("FateSourceSelectionPanel").call("cancel")
		return
	_move_pointer(Vector2(4, 4))
	physical_source.pressed.emit()
	if not await _wait(func() -> bool: return bool(_dungeon.get("_weapon_talent_pause")), "正式购卡在第五槽成功后自动打开 K 形态三岔"):
		return
	var branches := _player.get_weapon_tree().root.get_all_descendants()
	_check(branches.any(func(n: AssemblyNode) -> bool: return "Fate.SecondaryGun" in n.tags), "原挂枪效果确实生成运行装配节点")
	_check(GameManager.currency == money - int(_dungeon.call("_fate_fixed_price", mount)) and instance.fate_upgrades.size() == 5
		and instance.fate_upgrades.back().orientation == "REVERSED" and int(instance.get_fate_talent().card_count) == 5,
		"第五卡原价实扣一次，保留方位并记进度")
	_check(str(_dungeon.call("_fate_card_block_reason", 1)) == "slot_full" and str(_dungeon.call("_fate_card_block_reason", 2)).is_empty(),
		"待选择只暂停本枪继续装配，不禁用世界卡")
	var panel := _dungeon.get("_weapon_panel") as WeaponAssemblyTreePanel
	_check(is_instance_valid(panel) and get_tree().paused, "第五卡成功装配后暂停等待形态选择")
	if is_instance_valid(panel) and await _wait(func() -> bool: return _panel_idle(panel), "强制 K 页入场结束"):
		_dungeon.call("_cancel_door_fate_selection")
		_check(bool(_dungeon.get("_door_fate_active")) and not bool(_dungeon.get("_fate_overlay_closing")), "必选期间不能从下面退出购卡")
		await _check_talent_form_inputs(panel, instance)
	_dungeon.call("_close_door_fate_overlay")


func _check_talent_form_inputs(panel: WeaponAssemblyTreePanel, instance: WeaponInstance) -> void:
	var preview := panel.find_child("TalentHoverPreview", true, false) as Control
	var track := panel.find_child("TalentTrackViewport", true, false) as Control
	var graph := panel.get_node_or_null("WeaponTalentGraph") as Control
	if preview == null or track == null or graph == null:
		_check(false, "正式 K 页轨道与说明层存在")
		return
	var original_track_rect := _ui_rect(track)
	_check(is_equal_approx(track.position.x + track.size.x, graph.size.x - 6.0), "完整横向轨道不再为说明预留右栏")
	var picked_before := instance.to_item_dictionary()
	var money := GameManager.currency
	var options: Array[Button] = []
	_check(WeaponTalentTree.choices(instance.get_fate_talent()) == WeaponTalentTree.FORM_IDS, "散弹化、聚焦射击、单体僚机同时合法")
	for id: String in WeaponTalentTree.FORM_IDS:
		var button := track.find_child(id, true, false) as Button
		if button == null:
			_check(false, "缺少形态按钮 " + id)
			return
		options.append(button)
		var caption := button.get_node_or_null("ChoiceCaption") as Label
		_check(button.is_visible_in_tree() and not button.disabled and _ui_rect(track).encloses(_ui_rect(button))
			and _talent_tile_state(button) == TALENT_TILE.State.CHOICE, id + " 完整可见、可点、尚未学会")
		_check(caption != null and caption.is_visible_in_tree() and caption.text == WeaponTalentTree.form_info(id).name,
			id + " 不悬停时也显示完整形态名称")
	_check(not preview.visible, "默认键盘焦点不会在鼠标移入前弹出散弹说明")
	await _capture("fifth_card_three_choices")
	for button: Button in options:
		var id := str(button.name)
		var title := preview.get("_title") as Label
		_move_pointer(_ui_rect(button).get_center())
		var hovered := func() -> bool:
			return get_viewport().gui_get_hovered_control() == button and preview.visible and title.text == WeaponTalentTree.form_info(id).name
		if not await _wait(hovered, "鼠标悬停 " + id, 2.0):
			continue
		await get_tree().create_timer(0.21).timeout
		var covered: Array[String] = []
		for option: Button in options:
			if _ui_rect(preview).intersects(_ui_rect(option)):
				covered.append(str(option.name))
		var relative := (_ui_rect(preview).position - _ui_rect(graph).position) / _ui_rect(graph).size
		_check(relative.x >= 0.40 and relative.x <= 0.48 and relative.y >= 0.0 and relative.y < 0.08
			and _ui_rect(graph).encloses(_ui_rect(preview)) and covered.is_empty(),
			"%s 说明在红框相对位置且不覆盖形态按钮（位置 %s，覆盖 %s）" % [id, relative, covered])
		_check(_ui_rect(track) == original_track_rect, id + " 悬停不挪动轨道或按钮")
		_check(preview.mouse_filter == Control.MOUSE_FILTER_IGNORE and get_viewport().gui_get_hovered_control() == button,
			id + " 说明展示中，形态按钮仍接收鼠标")
		await _capture("fifth_card_hover_" + id)
	_check(instance.to_item_dictionary() == picked_before and GameManager.currency == money, "三次悬停不学形态、不扣币")
	for button: Button in options:
		var id := str(button.name)
		var at := _ui_rect(button).get_center()
		_move_pointer(at)
		await get_tree().process_frame
		_click_pointer(at)
		if not await _wait(func() -> bool: return panel.get_node_or_null("WeaponTalentConfirmation") != null,
			"点击 %s 后先出确认框" % id, 2.0):
			_check(instance.to_item_dictionary() == picked_before, id + " 未确认不写入形态")
			return
		var confirm := panel.get_node("WeaponTalentConfirmation") as Control
		var yes: Button
		var no: Button
		for action: Button in confirm.find_children("*", "Button", true, false):
			if action.text == "确认":
				yes = action
			elif action.text == "取消":
				no = action
		_check(yes != null and no != null and no.has_focus() and WeaponTalentTree.form_info(id).name in str(confirm.get("message"))
			and instance.weapon_instance_id == str(confirm.get("weapon_instance_id")), id + " 确认框显示正确形态和枪械，默认取消")
		_check(instance.to_item_dictionary() == picked_before and GameManager.currency == money and not preview.visible
			and options.all(func(choice: Button) -> bool: return _talent_tile_state(choice) == TALENT_TILE.State.CHOICE),
			id + " 确认前原枪、金币和三条分歧均未改变")
		if yes == null or no == null:
			return
		await get_tree().process_frame
		if id == "W":
			await _capture("fifth_card_confirmation")
			var accept_at := _ui_rect(yes).get_center()
			_move_pointer(accept_at)
			_click_pointer(accept_at)
			_check(_talent_tile_state(track.find_child("W", true, false)) == TALENT_TILE.State.LEARNED
				and _talent_tile_state(track.find_child("F", true, false)) == TALENT_TILE.State.LOCKED
				and _talent_tile_state(track.find_child("S", true, false)) == TALENT_TILE.State.LOCKED, "确认只点亮本次选中的单体僚机")
			await _wait(func() -> bool: return not get_tree().paused and not panel.visible, "确认后回到原购卡界面")
			_check(str(instance.get_fate_talent().form) == id and int(instance.get_fate_talent().card_count) == 5
				and GameManager.currency == money and str(_dungeon.call("_fate_card_block_reason", 1)).is_empty(), "第六槽恢复可装配，确认不额外扣币或计卡")
		else:
			if id == "S":
				var cancel_at := _ui_rect(no).get_center()
				_move_pointer(cancel_at)
				_click_pointer(cancel_at)
			else:
				var escape := InputEventKey.new()
				escape.physical_keycode = KEY_ESCAPE
				escape.pressed = true
				get_viewport().push_input(escape, true)
				escape.pressed = false
				get_viewport().push_input(escape, true)
			if not await _wait(func() -> bool: return panel.get_node_or_null("WeaponTalentConfirmation") == null, "取消 %s 后返回三选一" % id, 2.0):
				return
			_check(get_tree().paused and panel.visible and instance.to_item_dictionary() == picked_before and GameManager.currency == money
				and options.all(func(choice: Button) -> bool: return _talent_tile_state(choice) == TALENT_TILE.State.CHOICE),
				id + " 取消后保持待选且不影响已购第五张")


func _talent_tile_state(button: Node) -> int:
	return int(button.get_child(0).get("state")) if is_instance_valid(button) and button.get_child_count() > 0 else -1


func _ui_rect(control: Control) -> Rect2:
	var transform := control.get_global_transform_with_canvas()
	return Rect2(transform.origin, transform * control.size - transform.origin)


func _move_pointer(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)


func _click_pointer(at: Vector2) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.position = at
		click.global_position = at
		click.pressed = pressed
		get_viewport().push_input(click, true)


func _profile_diff(before: Variant, after: Variant, path := "") -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	if before is Dictionary and after is Dictionary:
		var keys: Array = before.keys()
		for key: Variant in after:
			if not keys.has(key):
				keys.append(key)
		for key: Variant in keys:
			var field := path + "/" + str(key)
			if not before.has(key) or not after.has(key):
				changes.append({"field": field, "before": before.get(key), "after": after.get(key)})
			else:
				changes.append_array(_profile_diff(before[key], after[key], field))
	elif before is Array and after is Array:
		if before.size() != after.size():
			changes.append({"field": path + "/size", "before": before.size(), "after": after.size()})
		for index in mini(before.size(), after.size()):
			changes.append_array(_profile_diff(before[index], after[index], path + "/" + str(index)))
	elif before != after:
		changes.append({"field": path, "before": before, "after": after})
	return changes

func _save_activity() -> Dictionary:
	var timer := BaseManager.get("_runtime_checkpoint_timer") as Timer
	return {"runtime_provider": is_instance_valid(BaseManager.call("_get_runtime_checkpoint_provider")),
		"runtime_dirty": BaseManager.get("_runtime_checkpoint_dirty"),
		"runtime_reason": BaseManager.get("_pending_runtime_reason"),
		"timer_running": timer != null and not timer.is_stopped(),
		"background_writer": BaseManager.get("_room_writer") != null,
		"pending_payload": not (BaseManager.get("_pending_room_payload") as Dictionary).is_empty(),
		"clock_running": GameTimeManager.clock_running,
		"world_time": GameTimeManager.get_elapsed_game_seconds(),
		"last_save_reason": BaseManager.get_profile_snapshot().get("last_save_reason", "")}

func _compatibility_checkpoint(label: String, profile: Dictionary, disk: Variant) -> void:
	var changes := _profile_diff(profile, BaseManager.get_profile_snapshot())
	var disk_now: Variant = JSON.parse_string(FileAccess.get_file_as_string(BaseManager.save_path)) if FileAccess.file_exists(BaseManager.save_path) else null
	var entry := {"phase": label, "profile_changes": changes, "disk_changes": _profile_diff(disk, disk_now), "save_activity": _save_activity()}
	(_evidence["compatibility_phases"] as Array).append(entry)
	print("QA_PROFILE_DEBUG ", JSON.stringify(entry))
	_checkpoint()

func _check_compatibility_panels() -> void:
	_set_stage("兼容占卜与训练面板smoke")
	_evidence["compatibility_phases"] = []
	var before_freeze := BaseManager.get_profile_snapshot()
	var disk_before_freeze: Variant = JSON.parse_string(FileAccess.get_file_as_string(BaseManager.save_path)) if FileAccess.file_exists(BaseManager.save_path) else null
	_compatibility_checkpoint("无面板：购卡退场后保存活动", before_freeze, disk_before_freeze)
	await get_tree().process_frame
	await get_tree().process_frame
	_compatibility_checkpoint("无面板：逐帧时钟与延迟事务差异", before_freeze, disk_before_freeze)
	var old_host_mode := _dungeon.process_mode
	var clock_running := GameTimeManager.clock_running
	# 只冻结上个购卡fixture的后台玩法与权威时钟；不禁用保存服务或面板回调。
	_dungeon.process_mode = Node.PROCESS_MODE_DISABLED
	GameTimeManager.set_clock_running(false)
	await get_tree().process_frame
	await get_tree().process_frame
	var provider := BaseManager.call("_get_runtime_checkpoint_provider") as Node
	if provider != null:
		_check(BaseManager.flush_runtime_checkpoint("verification_compatibility_barrier"), "兼容基线收齐运行时保存barrier")
	_check(GameTimeManager.flush_to_profile("verification_compatibility_clock_barrier"), "兼容基线收齐时钟与后台写barrier")
	_check(bool(BaseManager.call("_finish_room_writes", true)), "兼容基线后台writer已join")
	_compatibility_checkpoint("无面板：冻结旧事务并收齐barrier", before_freeze, disk_before_freeze)
	var profile := BaseManager.get_profile_snapshot().duplicate(true)
	var save_path := BaseManager.save_path
	var save_existed := FileAccess.file_exists(save_path)
	var save_digest := FileAccess.get_sha256(save_path) if save_existed else ""
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path)) if save_existed else null
	await get_tree().process_frame
	await get_tree().process_frame
	var activity := _save_activity()
	_check(not bool(activity.runtime_dirty) and not bool(activity.timer_running) and not bool(activity.background_writer) and not bool(activity.pending_payload), "兼容基线无在途保存事务")
	_check(BaseManager.get_profile_snapshot() == profile and FileAccess.file_exists(save_path) == save_existed and (not save_existed or FileAccess.get_sha256(save_path) == save_digest), "兼容基线无面板时全字段与档摘要稳定")
	_compatibility_checkpoint("无面板：最终基线稳定性", profile, disk)
	var money := GameManager.currency
	var item := _player.get_equipped_weapon_item().duplicate(true)
	var bridge_player: Node = FateCardGameBridge.get("_player")
	var setting := "accessibility/reduce_motion"
	var had_setting := ProjectSettings.has_setting(setting)
	var previous_motion: Variant = ProjectSettings.get_setting(setting) if had_setting else null
	for reduced in [false, true]:
		ProjectSettings.set_setting(setting, reduced)
		var menu := (load("res://scenes/DivinationMenu.tscn") as PackedScene).instantiate() as DivinationMenu
		var menu_id := menu.get_instance_id()
		menu.set_player(_player)
		add_child(menu)
		var board := menu.get("_board") as Control
		_check(not (menu.get("_upper") as Control).visible, "占卜入场前隐藏候选：%s" % reduced)
		_check(not bool((menu.card_options_container.get_child(0).get_meta("tarot_button") as Button).get_meta("tarot_face_ready", false)), "占卜不抢先翻卡")
		await _wait(func() -> bool:
			var current := instance_from_id(menu_id) as DivinationMenu
			if current == null or bool(current.get("_opening")):
				return false
			for column: Node in current.card_options_container.get_children():
				if not bool((column.get_meta("tarot_button") as Button).get_meta("tarot_face_ready", false)):
					return false
			return true, "占卜投影下移后翻卡完成")
		var snapshot := _board_snapshot(board)
		_check(str(snapshot.get("weapon_instance_id", "")) == _player.get_equipped_weapon_instance_id() and int(snapshot.used) == _player.get_equipped_weapon_instance().fate_upgrades.size(), "占卜board绑定真实枪与槽")
		_check(board.position.is_equal_approx(Vector2.ZERO) and not board.get_parent() is Container, "占卜归位且不受Container重排")
		_check(menu.pending_card == null and GameManager.currency == money and _player.get_equipped_weapon_item() == item, "占卜仅展示不预选不付钱不刻槽")
		menu.call("_close")
		menu.call("_close")
		_check(is_instance_valid(menu) and not menu.is_queued_for_deletion(), "占卜等待关闭动画且防重入")
		await _wait(func() -> bool: return instance_from_id(menu_id) == null, "占卜完整关闭")
		_compatibility_checkpoint("占卜完整关闭：%s" % reduced, profile, disk)
		var paused_before := get_tree().paused
		var input_before := _player.input_locked
		# 第二轮叠加独立暂停原因，确认面板只释放自己的暂停。
		if reduced:
			Global.acquire_pause("verification_compatibility_hold")
		var bench := (load("res://src/training3d/TrainingFateBenchPanel.gd") as Script).new() as TrainingFateBenchPanel
		var bench_id := bench.get_instance_id()
		bench.set_player(_player)
		var closed_states: Array[bool] = []
		bench.closed.connect(func() -> void:
			var current := instance_from_id(bench_id) as TrainingFateBenchPanel
			closed_states.append(current != null and not bool(current.get("_opening")) and not (current.get("_board") as Control).visible))
		add_child(bench)
		var grid := bench.get("_grid") as GridContainer
		var expected := FateCardPresets.playable_presets().map(func(card: FateCard) -> String: return card.card_name)
		var displayed := grid.get_children().map(func(column: Node) -> String: return (column.get_child(1) as Label).text)
		_check(displayed == expected and not displayed.has(FateCardPresets.get_by_card_id("fate_sun_key").card_name), "训练按顺序展示全部正式卡并排除已退役牌")
		_check(not grid.visible and get_tree().paused and _player.input_locked, "训练入场隐藏全量列表并保持暂停输入锁")
		await _wait(func() -> bool:
			var current := instance_from_id(bench_id)
			return current != null and not bool(current.get("_opening")), "训练投影下移完成")
		board = bench.get("_board") as Control
		snapshot = _board_snapshot(board)
		_check(grid.visible and board.position.is_equal_approx(Vector2.ZERO) and not board.get_parent() is Container, "训练归位后显示全量卡池")
		_check(str(snapshot.get("weapon_instance_id", "")) == _player.get_equipped_weapon_instance_id() and int(snapshot.used) == _player.get_equipped_weapon_instance().fate_upgrades.size(), "训练board同源真实枪槽")
		bench.call("_on_card_pressed", FateCardPresets.overclock())
		if await _wait(func() -> bool:
			var current := instance_from_id(bench_id)
			return current != null and is_instance_valid(current.get("_confirm")), "训练原有武器确认"):
			var confirm := bench.get("_confirm") as Control
			var focus := get_viewport().gui_get_focus_owner() as Button
			_check(focus != null and focus.text == "否", "训练确认默认否")
			if focus != null and focus.text == "否":
				focus.pressed.emit()
			else:
				confirm.call("cancel")
			await _wait(func() -> bool:
				var current := instance_from_id(bench_id)
				return current != null and not bool(current.get("_busy")), "训练确认否完成")
			bench.call("_on_card_pressed", FateCardPresets.overclock())
			bench.call("_close")
			await _wait(func() -> bool:
				var current := instance_from_id(bench_id)
				return current != null and not bool(current.get("_busy")), "训练关闭优先取消确认")
			_check(not bool(bench.get("_closing")) and not is_instance_valid(bench.get("_confirm")), "训练取消确认不关闭上层面板")
		_check(GameManager.currency == money and _player.get_equipped_weapon_item() == item, "训练确认否不扣钱不改枪")
		bench.set("_busy", true)
		bench.call("_close")
		_check(not bool(bench.get("_closing")), "训练busy拒绝关闭")
		bench.set("_busy", false)
		bench.call("_close")
		bench.call("_close")
		_check(closed_states.is_empty() and get_tree().paused and _player.input_locked, "训练关闭动画结束前不发closed不解锁")
		await _wait(func() -> bool: return instance_from_id(bench_id) == null, "训练完整关闭")
		_compatibility_checkpoint("训练完整关闭：%s" % reduced, profile, disk)
		await get_tree().process_frame
		_check(closed_states == [true] and not Global.has_pause_reason("training_fate_bench"), "训练关闭一次且释放自身暂停")
		if reduced:
			_check(get_tree().paused and Global.has_pause_reason("verification_compatibility_hold"), "训练关闭保留其它暂停锁")
			Global.release_pause("verification_compatibility_hold")
		_check(get_tree().paused == paused_before and _player.input_locked == input_before, "训练关闭后暂停与宿主输入状态回归")
	ProjectSettings.set_setting(setting, previous_motion if had_setting else null)
	# 覆盖正式保存防抖窗口，不能让面板新排队的写入逃过摘要断言。
	await get_tree().create_timer(BaseManager.RUNTIME_SAVE_DEBOUNCE_SECONDS + 0.1).timeout
	_check(bool(BaseManager.call("_finish_room_writes", true)), "兼容smoke结束收齐新writer且不丢失事务")
	_compatibility_checkpoint("面板结束：防抖窗口与后台写完成", profile, disk)
	_check(FateCardGameBridge.get("_player") == bridge_player and bridge_player == _player, "兼容smoke保持当前玩家bridge")
	_check(BaseManager.get_profile_snapshot() == profile, "兼容展示与确认否不改BaseData")
	_check(FileAccess.file_exists(save_path) == save_existed and (not save_existed or FileAccess.get_sha256(save_path) == save_digest), "兼容smoke不创建或写入用户档")
	activity = _save_activity()
	_check(not bool(activity.runtime_dirty) and not bool(activity.timer_running) and not bool(activity.background_writer) and not bool(activity.pending_payload), "兼容smoke不遗留延迟保存事务")
	_dungeon.process_mode = old_host_mode
	GameTimeManager.set_clock_running(clock_running)


func _process(delta: float) -> void:
	if not _recording:
		return
	_motion_elapsed += delta
	if _motion_elapsed >= MOTION_INTERVAL and not _motion_pending:
		_motion_elapsed = fmod(_motion_elapsed, MOTION_INTERVAL)
		_motion_pending = true
		_capture_motion_frame()

func _start_motion() -> void:
	if not _record_motion_requested or not _render:
		return
	_motion_output = _output.path_join("motion")
	var error := DirAccess.make_dir_recursive_absolute(_motion_output)
	_check(error == OK, "工程外连续帧目录可用")
	if error != OK:
		return
	_motion_started_msec = Time.get_ticks_msec()
	_motion_elapsed = MOTION_INTERVAL
	_recording = true
	_evidence["motion_window"] = "初次K按键前至首次成功飞卡落巢完成；不含来源选择等待"
	_checkpoint()

func _capture_motion_frame() -> void:
	await RenderingServer.frame_post_draw
	if not _recording:
		_motion_pending = false
		return
	var image := get_viewport().get_texture().get_image()
	var path := _motion_output.path_join("frame_%05d.png" % _motion_frames)
	if image == null or image.is_empty():
		_check(false, "连续帧真实viewport回读非空")
		_stop_motion()
	elif image.save_png(path) != OK:
		_check(false, "连续帧保存：" + path)
		_stop_motion()
	else:
		_motion_frames += 1
	_motion_pending = false

func _stop_motion() -> void:
	if _recording:
		_motion_duration = (Time.get_ticks_msec() - _motion_started_msec) / 1000.0
		_recording = false
		print("MOTION_FRAMES ", _motion_frames, " OUTPUT ", _motion_output)
		_checkpoint()

func _motion_info() -> Dictionary:
	return {"requested": _record_motion_requested, "recording": _recording, "output": _motion_output,
		"video_frames": _motion_frames, "interval_seconds": MOTION_INTERVAL, "nominal_fps": 1.0 / MOTION_INTERVAL,
		"duration_seconds": (Time.get_ticks_msec() - _motion_started_msec) / 1000.0 if _recording else _motion_duration,
		"frame_pattern": "frame_%05d.png", "encoded_video": false}

func _capture_install_impact(board: Control) -> void:
	# 并行观察真实Effects，不在原QA链路插入额外等待或推进正式动画。
	var effects := board.get("_effects") as Control
	var deadline := Time.get_ticks_msec() + 8000
	while is_instance_valid(effects) and effects.get_child_count() == 0 and not _not_busy() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not is_instance_valid(effects) or effects.get_child_count() == 0:
		_check(false, "补充截图检测到真实落巢Effects")
		return
	var impact := effects.get_child(0) as CanvasItem
	await get_tree().create_timer(0.08).timeout
	_check(is_instance_valid(impact) and impact.is_visible_in_tree(), "峰值截图时真实落巢特效仍可见")
	if is_instance_valid(impact) and impact.is_visible_in_tree():
		var anchor: Vector2 = impact.get("_weapon_anchor")
		var preview := board.get("_preview") as Control
		var projected := preview.get_node_or_null("ProjectedTexture") as Control
		if projected == null:
			projected = preview
		var expected := (impact as Control).get_global_transform_with_canvas().affine_inverse() * projected.get_global_transform_with_canvas() * (projected.size * 0.5)
		_check(anchor.is_finite() and anchor.distance_to(expected) < 0.1, "真实横向落巢反馈从枪preview中心发出")
		_evidence["impact_anchors"] = {"weapon": anchor, "socket": impact.get("_origin"), "progress": impact.get("_progress")}
		_check_root_connection(board, "install_impact")
		await _capture("install_impact")

func _capture(label: String) -> void:
	if not _render or _output.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := _output.path_join(label + ".png")
	_check(image != null and not image.is_empty(), "真实viewport截图非空：" + label)
	if image != null and not image.is_empty():
		_check(image.save_png(path) == OK, "截图保存：" + label)
		print("CAPTURE ", path)

func _checkpoint(completed := false) -> void:
	if _output.is_empty():
		return
	var file := FileAccess.open(_output.path_join("weapon_hologram_result.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"completed": completed, "passed": completed and _failures.is_empty(), "fixture": "正式Dungeon3D test_mode + 正式K页PackedScene；非人工全流程", "stage": _stage, "checks": _checks, "failures": _failures, "evidence": _evidence, "rendered": _render, "output": _output, "motion": _motion_info(), "user_dir": ProjectSettings.globalize_path("user://"), "uncovered": ["人工基地进关全流程", "视频编码（由主代理ffmpeg打包）", "所有卡牌穷举"]}, "\t"))

func _finish() -> void:
	_stop_motion()
	_checkpoint(true)
	print("WEAPON_HOLOGRAM_UI_RESULT ", JSON.stringify({"passed": _failures.is_empty(), "checks": _checks.size(), "failures": _failures, "completed": true, "fixture": true, "rendered": _render, "output": _output, "motion": _motion_info()}))
	get_tree().quit(0 if _failures.is_empty() else 1)
