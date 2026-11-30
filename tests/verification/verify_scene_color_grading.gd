extends Node
## 正式场景与 P 键调色集成。启动前需隔离 APPDATA/LOCALAPPDATA。

const TOWER := "res://scenes/TowerDescent3D.tscn"
const EXPEDITION_01 := "res://scenes/ExpeditionLevel01_3D.tscn"
const EXPEDITION_03 := "res://scenes/ExpeditionLevel03_3D.tscn"
const DEFAULT_GRADE := Vector3(1.01, 1.07, 1.04)
const REQUESTED_GRADE := Vector3(0.91, 1.23, 1.06)
const PERSIST_PATH := "user://postfx_tuning.json"
const BRIGHTNESS_KEY := "debug_postfx_adjustment_brightness"
const CAPTURE_ENV := "SHELLSTORM_COLOR_CAPTURE_DIR"
const PANEL_PATH := "FlashlightTweakerLayer/FlashlightColorTweaker"

var _failures: Array[String] = []
var _checks := 0


func _ready() -> void:
	var user_dir := OS.get_user_data_dir().replace("\\", "/")
	if not "/scene_color_grading/" in user_dir or FileAccess.file_exists(PERSIST_PATH):
		push_error("Scene color verification requires an unused, isolated user directory.")
		get_tree().quit(1)
		return
	var file := FileAccess.open(PERSIST_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write the legacy color fixture.")
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify({BRIGHTNESS_KEY: 1.37, "hue_shift": 0.27}))
	file.close()
	GraphicsSettingsManager.set_value("color_grading", true, false)

	if "--expedition-03-only" in OS.get_cmdline_user_args():
		var expedition := await _load_world(EXPEDITION_03)
		if expedition != null:
			await _check_expedition_03(expedition)
			await _unload_world(expedition)
		_finish()
		return

	GameEntryFlow.request_gameplay_entry("scene_color_verification", GameEntryFlow.SPAWN_BASE_99F)
	var tower := await _load_world(TOWER)
	if tower == null:
		_finish()
		return
	var environment := tower.world_environment.environment
	_check(tower.is_player_inside_facility(), "99F arrival is inside the facility")
	_check_grade(environment, REQUESTED_GRADE, "99F arrival")
	_check_panel(tower, REQUESTED_GRADE, "99F")
	await _capture("base_99f")
	var base_position := tower.player.global_position
	tower.player.global_position = base_position + Vector3(40.0, 0.0, 0.0)
	await get_tree().physics_frame
	await get_tree().process_frame
	_check_grade(environment, DEFAULT_GRADE, "outside 99F facility")
	tower.player.global_position = base_position
	await get_tree().physics_frame
	await get_tree().process_frame
	_check_grade(environment, REQUESTED_GRADE, "return to 99F facility")
	await _unload_world(tower)

	tower = await _load_world(EXPEDITION_01)
	if tower == null:
		_finish()
		return
	environment = tower.world_environment.environment
	var expedition_profile := tower.color_grading_profile
	_check_grade(environment, REQUESTED_GRADE, "expedition 01")
	var panel := _check_panel(tower, REQUESTED_GRADE, "expedition 01")
	await _capture("expedition_01")
	if not OS.get_environment(CAPTURE_ENV).is_empty():
		GraphicsSettingsManager.set_environment_color_grading(environment, EXPEDITION_01, null)
		await _capture("expedition_01_default_comparison")
		GraphicsSettingsManager.set_environment_color_grading(environment, EXPEDITION_01, tower.color_grading_profile)
	panel._postfx_brightness_slider.value = 0.84
	panel._postfx_hue_slider.value = 0.15
	await get_tree().process_frame
	await get_tree().process_frame
	_check(is_equal_approx(environment.adjustment_brightness, 0.84), "the P panel updates expedition 01")
	_check(is_equal_approx(PostfxOverlay.get_hue_shift(), 0.15), "the P panel hue follows expedition 01")
	var material := (PostfxOverlay.get_node("PostfxOverlayLayer/PostfxColorRect") as ColorRect).material as ShaderMaterial
	_check(is_equal_approx(float(material.get_shader_parameter("hue_shift")), 0.15), "the hue reaches the shader")
	GraphicsSettingsManager.set_value("color_grading", false, false)
	_check(not environment.adjustment_enabled and is_zero_approx(PostfxOverlay.get_hue_shift()), "global switch gates brightness and hue")
	GraphicsSettingsManager.set_value("color_grading", true, false)
	_check(environment.adjustment_enabled and is_equal_approx(environment.adjustment_brightness, 0.84), "global switch restores the current grade")
	await _unload_world(tower)

	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(PERSIST_PATH))
	_check(saved is Dictionary and is_equal_approx(float(saved.get(BRIGHTNESS_KEY, 0.0)), 1.37), "legacy values retained for compatibility")
	var scoped: Dictionary = saved.get("color_grading_by_scene", {}).get(EXPEDITION_01, {}) if saved is Dictionary else {}
	_check(is_equal_approx(float(scoped.get(BRIGHTNESS_KEY, 0.0)), 0.84), "expedition 01 override written on exit")
	GraphicsSettingsManager.apply_scene_color_debug(EXPEDITION_01, {})

	tower = await _load_world(EXPEDITION_03)
	if tower == null:
		_finish()
		return
	await _check_expedition_03(tower)

	# 用新 Environment 重放已经验证过的 01 范围，避免重新构建整关房间。
	var restored_environment := Environment.new()
	tower.world_environment.environment = restored_environment
	GraphicsSettingsManager.set_environment_color_grading(restored_environment, EXPEDITION_01, expedition_profile)
	GraphicsSettingsManager.register_environment(restored_environment)
	_check(is_equal_approx(restored_environment.adjustment_brightness, 0.84) and is_equal_approx(PostfxOverlay.get_hue_shift(), 0.15), "expedition 01 recovers its own saved override")
	panel = tower.player.get_node(PANEL_PATH) as FlashlightColorTweaker
	panel._on_clear_postfx_pressed()
	_check_grade(restored_environment, REQUESTED_GRADE, "expedition 01 after clearing")
	await _unload_world(tower)
	_finish()


func _load_world(path: String) -> TowerDescent3D:
	var scene := load(path) as PackedScene
	if scene == null:
		_check(false, "could not load " + path)
		return null
	var tower := scene.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = 77001199
	add_child(tower)
	var deadline := Time.get_ticks_msec() + 45000
	while not tower._main_story_gameplay_started and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not tower._main_story_gameplay_started:
		_check(false, "world did not become ready " + path)
		return null
	await get_tree().process_frame
	print("SCENE_COLOR_WORLD_READY ", path)
	return tower


func _unload_world(tower: TowerDescent3D) -> void:
	tower.queue_free()
	await get_tree().process_frame


func _check_expedition_03(tower: TowerDescent3D) -> void:
	_check_grade(tower.world_environment.environment, DEFAULT_GRADE, "expedition 03")
	_check_panel(tower, DEFAULT_GRADE, "expedition 03")
	await _capture("expedition_03")


func _check_grade(environment: Environment, expected: Vector3, label: String) -> void:
	var actual := Vector3(environment.adjustment_brightness, environment.adjustment_contrast, environment.adjustment_saturation)
	_check(environment.adjustment_enabled and actual.is_equal_approx(expected), "%s grade %s" % [label, actual])
	_check(is_zero_approx(PostfxOverlay.get_hue_shift()), "%s hue" % label)


func _check_panel(tower: TowerDescent3D, expected: Vector3, label: String) -> FlashlightColorTweaker:
	var panel := tower.player.get_node(PANEL_PATH) as FlashlightColorTweaker
	panel._sync_postfx_from_manager()
	var actual := Vector3(panel._postfx_brightness_slider.value, panel._postfx_contrast_slider.value, panel._postfx_saturation_slider.value)
	_check(actual.is_equal_approx(expected) and panel._postfx_adjustment_toggle.button_pressed, "%s panel %s" % [label, actual])
	return panel


func _capture(name: String) -> void:
	var directory := OS.get_environment(CAPTURE_ENV)
	if directory.is_empty():
		return
	for i in range(8):
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image != null and not image.is_empty() and image.save_png(directory.path_join(name + ".png")) == OK, name + " rendered capture")


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if not passed:
		_failures.append(label)


func _finish() -> void:
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("SCENE_COLOR_GRADING_OK checks=%d" % _checks)
	get_tree().quit(0 if _failures.is_empty() else 1)
