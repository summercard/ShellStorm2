extends Node

const MAIN := preload("res://scenes/TowerDescent3D.tscn")
const TARGET_99 := "res://scenes/ExpeditionLevel99_3D.tscn"
const TARGET_00 := "res://scenes/ExpeditionLevel00_3D.tscn"
const TARGET_02 := "res://scenes/ExpeditionLevel02_3D.tscn"
const TARGET_03 := "res://scenes/ExpeditionLevel03_3D.tscn"
var failures := 0
var pad := "--pad" in OS.get_cmdline_user_args()
var test_00 := "--expedition-00" in OS.get_cmdline_user_args()
var test_02 := "--expedition-02" in OS.get_cmdline_user_args()
var test_03 := "--expedition-03" in OS.get_cmdline_user_args()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("ESC_TEST ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _run() -> void:
	if not OS.has_feature("editor") or (DisplayServer.get_name() == "headless" and "--allow-headless" not in OS.get_cmdline_user_args()):
		check(false, "requires editor engine; use a real window for visual checks")
		get_tree().quit(1)
		return
	var tree := get_tree()
	# Keep the runner outside current_scene so it can observe the real replacement.
	var tower := MAIN.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = 77001199
	GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_SCENE_REENTRY, GameEntryFlow.SPAWN_BASE_99F)
	if test_03:
		# 隔离档内强制保留「未安装稀土钥匙」基线，验证编辑器测试入口不需要主线进度。
		BaseManager.data.main_story = {}
		BaseManager.data.expedition_unlocked_levels.erase("expedition_03")
		BaseManager._debug_unlock_overrides_loaded = true
		BaseManager._debug_unlock_overrides.erase("expedition_03")
		check(GameDesignConfig.expedition_unlock_policy("expedition_03") == "main_story" and not BaseManager.is_expedition_level_unlocked("expedition_03"), "expedition_03 stays locked by formal main-story permission")
	tree.root.add_child(tower)
	tree.current_scene = tower
	await tree.process_frame
	var menu := tower.get_node("HUD/PauseOverlay") as PauseMenu3D
	# Move out and back within one frame so the real traversal controller does not start a stair transition.
	var base_spawn := tower.player.global_position
	tower.player.global_position = Vector3(-17.5, 0.10, 2.5)
	check(not tower.can_launch_expedition_test_from_pause(), "rooftop is not the safe base floor")
	tower.player.global_position = base_spawn
	await _tap(KEY_ESCAPE, JOY_BUTTON_START, true)
	check(menu.is_pause_open() and tree.paused, "Esc/Start opens real pause")
	check(menu.scene_testing_button.is_visible_in_tree(), "scene testing entry is visible on pause main page")
	check(not menu.expedition_00_button.is_visible_in_tree() and not menu.expedition_02_button.is_visible_in_tree() and not menu.expedition_03_button.is_visible_in_tree() and not menu.expedition_99_button.is_visible_in_tree(), "expedition tests are not exposed on the main pause page")
	check(menu.resume_button.has_focus(), "resume owns default focus")
	check(menu.graphics_button.is_visible_in_tree() and menu.controls_button.is_visible_in_tree() and menu.reset_game_save_button.is_visible_in_tree(), "other pause actions remain")
	# Continue is the bottom action, so navigate up through the visible rows.
	for i in range(6):
		if menu.scene_testing_button.has_focus():
			break
		await _tap(KEY_UP, JOY_BUTTON_DPAD_UP, false)
	check(menu.scene_testing_button.has_focus(), "directional input reaches scene testing button")
	if not menu.scene_testing_button.has_focus():
		get_tree().quit(1)
		return
	await _tap(KEY_ENTER, JOY_BUTTON_A, true)
	check(menu.scene_testing_page.visible and not menu.main_page.visible, "scene testing opens a child page")
	var viewport_rect := get_viewport().get_visible_rect()
	for row: Button in [menu.training_range_button, menu.expedition_99_button, menu.expedition_00_button, menu.expedition_02_button, menu.expedition_03_button, menu.scene_testing_back_button]:
		check(row.is_visible_in_tree() and viewport_rect.encloses(row.get_global_rect()), "scene test row is visible and fits viewport: %s" % row.name)
	check(menu.training_range_button.has_focus(), "scene testing defaults to training range")
	var target_button: Button
	var target_scene: String
	var target_id: String
	if test_00:
		target_button = menu.expedition_00_button
		target_scene = TARGET_00
		target_id = "expedition_00"
	elif test_02:
		target_button = menu.expedition_02_button
		target_scene = TARGET_02
		target_id = "expedition_02"
	elif test_03:
		target_button = menu.expedition_03_button
		target_scene = TARGET_03
		target_id = "expedition_03"
	else:
		target_button = menu.expedition_99_button
		target_scene = TARGET_99
		target_id = "99"
	for i in range(6):
		if target_button.has_focus():
			break
		await _tap(KEY_DOWN, JOY_BUTTON_DPAD_DOWN, false)
	check(target_button.has_focus(), "directional input reaches expedition %s test button" % target_id)
	if not target_button.has_focus():
		get_tree().quit(1)
		return
	var screenshot := OS.get_environment("SS_ESC99_SCREENSHOT")
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(screenshot)
	Global.acquire_pause("verify_other_owner")
	await _tap(KEY_ENTER, JOY_BUTTON_A, true)
	check(tree.current_scene == tower and Global.has_pause_reason("manual") and Global.has_pause_reason("verify_other_owner") and GameDesignConfig.pending_expedition_level_id.is_empty(), "other pause owner blocks departure without clearing locks")
	check(target_button.has_focus() and "不能出发" in target_button.text, "blocked departure leaves feedback on the selected row")
	Global.release_pause("verify_other_owner")
	await _tap(KEY_ENTER, JOY_BUTTON_A, true)
	var saw_loading := false
	var deadline := Time.get_ticks_msec() + 120000
	var arrived := false
	while Time.get_ticks_msec() < deadline:
		var scene := tree.current_scene
		if scene != null and scene.scene_file_path == target_scene and not IrisTransition.is_loading_active() and not IrisTransition.is_covered():
			arrived = true
			break
		saw_loading = saw_loading or IrisTransition.is_loading_active()
		await tree.process_frame
	check(saw_loading and arrived, "input traverses production loader and arrives in %s" % target_id)
	check(arrived and not tree.paused and not Global.has_pause_reason("manual") and GameDesignConfig.pending_expedition_level_id.is_empty(), "no pause or pending selection leaks into the expedition")
	if arrived:
		if test_02:
			var hospital := tree.current_scene as TowerDescent3D
			check(hospital != null and hospital._expedition_display_floor_number == 3, "expedition_02 starts on 3F")
			check(hospital != null and hospital._rooms.size() == 8, "expedition_02 3F loads all 8 rooms")
			var furnished_rooms := 0
			if hospital != null:
				for room_value in hospital._rooms:
					var room := room_value as DungeonRoom3D
					if room != null and room.whitebox_furnishings.size() == 6:
						furnished_rooms += 1
			check(furnished_rooms == 8, "expedition_02 3F exposes 6 whitebox furnishings per room")
			check(hospital != null and not bool(hospital._expedition_bootstrap_failed), "expedition_02 3F bootstrap succeeds")
		var arrival_shot := OS.get_environment("SS_EXPEDITION_ARRIVAL_SCREENSHOT")
		if not arrival_shot.is_empty() and DisplayServer.get_name() != "headless":
			await _arrival_visible_settle()
			await RenderingServer.frame_post_draw
			check(get_viewport().get_texture().get_image().save_png(arrival_shot) == OK, "save actual expedition arrival frame")
		var arrived_menu := tree.current_scene.get_node("HUD/PauseOverlay") as PauseMenu3D
		await _tap(KEY_ESCAPE, JOY_BUTTON_START, true)
		check(not arrived_menu.expedition_99_button.visible and not arrived_menu.expedition_00_button.visible and not arrived_menu.expedition_02_button.visible and not arrived_menu.expedition_03_button.visible, "expedition never exposes any test shortcut")
		if arrived_menu.is_pause_open():
			await _tap(KEY_ESCAPE, JOY_BUTTON_START, true)
	print("ESC_TEST_RESULT ", target_id, " ", "pad" if pad else "keyboard", " failures=", failures)
	tree.quit(0 if failures == 0 else 1)

func _arrival_visible_settle() -> void:
	for _i in range(360):
		await get_tree().process_frame
		var iris_radius := float(IrisTransition.get("_radius"))
		if DisplayServer.get_name() != "headless" and not IrisTransition.is_loading_active() and not IrisTransition.is_covered() and iris_radius >= IrisTransition.HOLE_MAX - 0.02:
			var scene := get_tree().current_scene
			if scene != null and not bool(scene.get("_expedition_display_floor_transitioning")):
				for _settle in range(8):
					await get_tree().process_frame
				return
	await get_tree().process_frame

func _tap(key: Key, button: JoyButton, physical: bool) -> void:
	for pressed: bool in [true, false]:
		if pad:
			var ev := InputEventJoypadButton.new()
			ev.device = 0
			ev.button_index = button
			ev.pressed = pressed
			ev.pressure = 1.0 if pressed else 0.0
			Input.parse_input_event(ev)
		else:
			var ev := InputEventKey.new()
			if physical:
				ev.physical_keycode = key
			else:
				ev.keycode = key
			ev.pressed = pressed
			Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await get_tree().process_frame
	await get_tree().process_frame
