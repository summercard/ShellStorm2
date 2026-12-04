extends Node
## 真实Forward+截图：高档画面设置页与0键性能面板。

const OUTPUT_DIR := "res://outputs/verification"
const PAUSE_MAIN_PATH := OUTPUT_DIR + "/pause_menu_profile_reset.png"
const RESET_CONFIRM_PATH := OUTPUT_DIR + "/pause_menu_profile_reset_confirm.png"
const SETTINGS_PATH := OUTPUT_DIR + "/graphics_settings_high_end.png"
const PERFORMANCE_PATH := OUTPUT_DIR + "/performance_overlay_key0.png"
const RANGE_SCENE: PackedScene = preload("res://scenes/TrainingRange3D.tscn")
const TERMINAL_PATH := "res://assets/art/environments/base_facility_3d/runtime/env_base99_remaining_facilities/hologram_terminal_platform/hologram_terminal_platform_root_top3d.tscn"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if "--world-ui-motion" in OS.get_cmdline_user_args():
		await _verify_world_ui_motion()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var failures: Array[String] = []
	var range := RANGE_SCENE.instantiate() as TrainingRange3D
	range.test_mode = true
	add_child(range)
	await _settle()
	var pause := range.get_node("HUD/PauseOverlay") as PauseMenu3D
	pause.set_paused(true)
	await _settle()
	_capture(PAUSE_MAIN_PATH, "带存档复位的ESC暂停主页截图失败", failures)
	pause.call("_request_game_save_reset")
	await _settle()
	_capture(RESET_CONFIRM_PATH, "存档复位二次确认截图失败", failures)
	(pause.get_node("ResetGameSaveDialog") as ConfirmationDialog).hide()
	pause.call("_show_graphics_page")
	await _settle()
	_capture(SETTINGS_PATH, "高档画面设置页截图失败", failures)
	pause.set_paused(false)
	var overlay := pause.get_node("PerformanceOverlay") as PerformanceOverlay
	var event := InputEventKey.new()
	event.keycode = KEY_0
	event.pressed = true
	overlay.call("_unhandled_input", event)
	await _settle()
	_capture(PERFORMANCE_PATH, "0键性能面板截图失败", failures)
	if failures.is_empty():
		print("GRAPHICS_SETTINGS_VISUAL_OK: high-end settings and key-0 performance previews saved")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


# Reuse the actual 99F prompt, speech bubble and player reticle on a still background.
# Move horizontally on consecutive rendered frames, then hold the exact final pose.
# The immediate/settled difference isolates frame history, not layout or an AA style change.
func _verify_world_ui_motion() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != &"forward_plus":
		push_error("World UI motion requires a real Forward+ renderer")
		get_tree().quit(1)
		return
	var failures: Array[String] = []
	var player := (load("res://scenes/Player3D.tscn") as PackedScene).instantiate() as Player3D
	add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.avatar.hide()
	(player.get_node("PlayerFlashlight3D") as Node3D).hide()
	var camera := player.camera
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 2.8, 9.0))
	camera.attributes = null
	camera.make_current()
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("334052")

	# Give the real view a stable depth/color surface for reprojection. No fog, bloom or
	# dynamic lights in this fixture, so a history error cannot be mistaken for either.
	var backdrop := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(40.0, 20.0)
	backdrop.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("334052")
	backdrop.material_override = material
	backdrop.position = Vector3(0.0, 2.8, -8.0)
	add_child(backdrop)

	var facility := (load(TERMINAL_PATH) as PackedScene).instantiate() as BaseFacility3D
	# The probe drives focus itself; a physics exit must not hide later AA samples.
	facility.monitoring = false
	add_child(facility)
	(facility.get_node("ImportedModel") as Node3D).hide()
	facility._on_body_entered(player)
	facility.set_interaction_focus({}, true)
	var actor := Node3D.new()
	add_child(actor)
	var bark := CharacterBark3D.attach_to(actor, 0.0)
	var bubble := bark.get_bubble()
	bubble.typewriter_enabled = false
	bark.say_text("灯亮了。", 120.0)

	# Let the real Autoload apply the session's config before testing its effective AA.
	await _wait_draws(1)
	var saved_mode := str(GraphicsSettingsManager.get_value("anti_aliasing"))
	var compare := "--compare-taa" in OS.get_cmdline_user_args()
	var output := OS.get_environment("SHELLSTORM_WORLD_UI_CAPTURE_DIR")
	if not output.is_empty() and DirAccess.make_dir_recursive_absolute(output) != OK:
		failures.append("无权创建动态残影截图目录")
	var modes: Array[String] = [saved_mode]
	if compare:
		modes = ["taa", "fxaa", "msaa_2x", "msaa_4x"]
	for mode in modes:
		GraphicsSettingsManager.set_value("anti_aliasing", mode, false)
		_pose_motion_ui(player, facility.prompt_label, actor, -100.0)
		await _wait_draws(32)
		var background := _motion_image()
		_pose_motion_ui(player, facility.prompt_label, actor, -0.48)
		await _wait_draws(32)
		for index in range(1, 9):
			_pose_motion_ui(player, facility.prompt_label, actor, -0.48 + float(index) * 0.12)
			await _wait_draws(1)
		var moving := _motion_image()
		await _wait_draws(32)
		var settled := _motion_image()
		if background == null or moving == null or settled == null or background.is_empty() or moving.is_empty() or settled.is_empty():
			failures.append("没有取得真实渲染帧：%s" % mode)
			continue
		# Projection uses canvas coordinates; convert to captured pixels for different window sizes.
		var scale_px := Vector2(settled.get_size()) / get_viewport().get_visible_rect().size
		var centers := [facility.prompt_label.global_position, bubble.global_position, player.aim_cursor.global_position]
		for index in centers.size():
			var center := Vector2i(camera.unproject_position(centers[index]) * scale_px)
			var bounds := Rect2i(center - Vector2i(146, 25), Vector2i(252, 50))
			var settled_ink := _count_changed_pixels(settled, background, bounds)
			var moving_ink := _count_changed_pixels(moving, background, bounds)
			var history := _count_changed_pixels(moving, settled, bounds)
			var target: String = ["prompt", "bubble", "reticle"][index]
			print("WORLD_UI_MOTION aa=%s target=%s moving_ink=%d settled_ink=%d changed=%d" % [
				mode, target, moving_ink, settled_ink, history,
			])
			if mini(moving_ink, settled_ink) < 40:
				failures.append("未画出可量的测试对象：%s / %s" % [mode, target])
			if (not compare or mode != "taa") and history > 4:
				failures.append("移动帧与同位置静止帧差异过大：%s / %s / %d px" % [mode, target, history])
		if not output.is_empty():
			for sample in [[moving, "moving"], [settled, "settled"]]:
				if (sample[0] as Image).save_png(output.path_join("%s_%s.png" % [mode, sample[1]])) != OK:
					failures.append("无法保存残影对照截图：%s" % mode)
	GraphicsSettingsManager.set_value("anti_aliasing", saved_mode, false)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("WORLD_UI_MOTION_OK default=%s comparison=%s" % [saved_mode, compare])
	get_tree().quit(0 if failures.is_empty() else 1)


func _pose_motion_ui(player: Player3D, prompt: Label3D, actor: Node3D, x: float) -> void:
	prompt.global_position = Vector3(x, 4.5, 0.0)
	actor.position = Vector3(x, 2.8, 0.0)
	player._place_aim_cursor(Vector3(x, 0.75, 0.0))


func _wait_draws(count: int) -> void:
	for _frame in count:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw


func _motion_image() -> Image:
	return get_viewport().get_texture().get_image()


# Count pixels with at least one RGB channel differing by more than 6/255.
func _count_changed_pixels(a: Image, b: Image, rect: Rect2i) -> int:
	rect = rect.intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	var changed := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			var delta := maxf(absf(p.r - q.r), maxf(absf(p.g - q.g), absf(p.b - q.b)))
			changed += int(delta > 6.0 / 255.0)
	return changed


func _settle() -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	await get_tree().create_timer(0.20, true, false, true).timeout


func _capture(path: String, failure: String, failures: Array[String]) -> void:
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		failures.append(failure)
