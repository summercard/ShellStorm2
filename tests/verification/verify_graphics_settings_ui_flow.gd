extends Node
## 高档画质、太阳间接漫反射、ESC画面设置、抗锯齿档位与0键性能面板验收。

const PAUSE_SCENE: PackedScene = preload("res://assets/art/ui/pause_3d/ui_pause_overlay_screen.tscn")
const SETTINGS_SCRIPT := preload("res://src/core/GraphicsSettingsManager.gd")


func _ready() -> void:
	var failures: Array[String] = []
	var original := GraphicsSettingsManager.get_settings_snapshot()
	_verify_antialiasing_config(failures)
	_verify_environment_switches(failures)
	_verify_indirect_diffuse_quality_modes(failures)
	_verify_antialiasing_modes(failures)
	_verify_shadow_quality_modes(failures)
	await _verify_pause_and_performance_ui(failures)
	for key in original.keys():
		GraphicsSettingsManager.set_value(str(key), original[key], false)
	_finish(failures)


func _verify_antialiasing_config(failures: Array[String]) -> void:
	# Exercise the real settings reader on a detached owner; no disk writes or
	# mutations to the Autoload's registered environments.
	var manager := SETTINGS_SCRIPT.new()
	var config := ConfigFile.new()
	var expected := "off" if OS.has_feature("mobile") else "msaa_2x"
	manager._apply_loaded_settings(config)
	if manager.get_value("anti_aliasing") != expected:
		failures.append("缺少画质配置时没有使用本平台的非时域默认档")
	config.set_value("graphics", "anti_aliasing", "taa")
	config.set_value("graphics", "bloom", false)
	config.set_value("graphics", "shadow_quality", "medium")
	manager._apply_loaded_settings(config)
	if manager.get_value("anti_aliasing") != expected:
		failures.append("旧 TAA 配置没有回落到本平台的非时域默认档")
	if manager.get_value("bloom") != false or manager.get_value("shadow_quality") != "medium":
		failures.append("迁移旧 TAA 时改动了其他画质选择")
	for mode in ["off", "fxaa", "msaa_2x", "msaa_4x", "msaa_8x"]:
		config.set_value("graphics", "anti_aliasing", mode)
		manager._apply_loaded_settings(config)
		if manager.get_value("anti_aliasing") != mode:
			failures.append("旧画质配置没有保留非 TAA 档位：%s" % mode)
	config.set_value("graphics", "anti_aliasing", "taa")
	config.set_value("graphics", "aa_policy_revision", 1)
	manager._apply_loaded_settings(config)
	if manager.get_value("anti_aliasing") != "taa":
		failures.append("新版配置中主动选择的 TAA 没有保留")
	var reloaded := SETTINGS_SCRIPT.new()
	var saved_config := manager._build_settings_config()
	reloaded._apply_loaded_settings(saved_config)
	if saved_config.get_value("graphics", "aa_policy_revision", 0) != 1 or reloaded.get_value("anti_aliasing") != "taa":
		failures.append("画质配置写入后无法区分玩家主动选择的 TAA 与旧默认值")
	reloaded.free()
	config.set_value("graphics", "aa_policy_revision", "invalid")
	manager._apply_loaded_settings(config)
	if manager.get_value("anti_aliasing") != expected:
		failures.append("非法策略标记没有按旧配置处理")
	config.set_value("graphics", "anti_aliasing", "invalid")
	manager._apply_loaded_settings(config)
	if manager.get_value("anti_aliasing") != expected:
		failures.append("非法抗锯齿枚举没有回落到本平台默认档")
	manager.free()


func _verify_environment_switches(failures: Array[String]) -> void:
	var environment := Environment.new()
	for key in ["bloom", "ssao", "ssil", "ssr", "volumetric_fog", "distance_fog", "color_grading"]:
		GraphicsSettingsManager.set_value(key, false, false)
	GraphicsSettingsManager.apply_to_environment(environment)
	var property_map := {
		"bloom": "glow_enabled",
		"ssao": "ssao_enabled",
		"ssil": "ssil_enabled",
		"ssr": "ssr_enabled",
		"volumetric_fog": "volumetric_fog_enabled",
		"distance_fog": "fog_enabled",
		"color_grading": "adjustment_enabled",
	}
	for key in property_map.keys():
		if bool(environment.get(property_map[key])):
			failures.append("%s关闭后Environment仍保持启用" % key)
		GraphicsSettingsManager.set_value(str(key), true, false)
		GraphicsSettingsManager.apply_to_environment(environment)
		if not bool(environment.get(property_map[key])):
			failures.append("%s开启后Environment没有生效" % key)


func _verify_indirect_diffuse_quality_modes(failures: Array[String]) -> void:
	var environment := Environment.new()
	var expected := {
		"low": {"cascades": 2, "max_distance": 90.0},
		"medium": {"cascades": 3, "max_distance": 140.0},
		"high": {"cascades": 4, "max_distance": 204.8},
	}
	var cell_sizes: Dictionary = {}
	for mode in GraphicsSettingsManager.INDIRECT_DIFFUSE_QUALITY_MODES:
		GraphicsSettingsManager.set_value("indirect_diffuse_quality", mode, false)
		GraphicsSettingsManager.apply_to_environment(environment)
		if GraphicsSettingsManager.get_indirect_diffuse_quality() != mode:
			failures.append("太阳间接漫反射档位没有保存：%s" % mode)
		if not bool(environment.get("sdfgi_enabled")):
			failures.append("太阳间接漫反射在%s档被关闭" % mode)
		if not bool(environment.get("sdfgi_read_sky_light")):
			failures.append("太阳间接漫反射在%s档没有读取天空光" % mode)
		if int(environment.get("sdfgi_cascades")) != int(expected[mode]["cascades"]):
			failures.append("太阳间接漫反射%s档级联数量不正确" % mode)
		cell_sizes[mode] = float(environment.get("sdfgi_min_cell_size"))
		if not is_equal_approx(
			float(environment.get("sdfgi_max_distance")),
			float(expected[mode]["max_distance"])
		):
			failures.append("太阳间接漫反射%s档覆盖距离不正确" % mode)
	if not (
		float(cell_sizes["low"]) > float(cell_sizes["medium"])
		and float(cell_sizes["medium"]) > float(cell_sizes["high"])
	):
		failures.append("太阳间接漫反射体素精度没有按低→中→高逐级提升")
	if GraphicsSettingsManager.set_value("sdfgi", false, false):
		failures.append("旧版SDFGI关闭入口仍然可用")
	if not GraphicsSettingsManager.is_enabled("sdfgi"):
		failures.append("SDFGI兼容查询没有保持开启")


func _verify_antialiasing_modes(failures: Array[String]) -> void:
	var viewport := get_tree().root
	var expected_msaa := {
		"msaa_2x": Viewport.MSAA_2X,
		"msaa_4x": Viewport.MSAA_4X,
		"msaa_8x": Viewport.MSAA_8X,
	}
	# Start from TAA to catch a stale history flag left on when switching away.
	for mode in ["taa", "msaa_2x", "msaa_4x", "msaa_8x", "fxaa", "off"]:
		GraphicsSettingsManager.set_value("anti_aliasing", mode, false)
		if viewport.msaa_3d != expected_msaa.get(mode, Viewport.MSAA_DISABLED):
			failures.append("%s 档的 MSAA 设置不正确" % mode)
		if viewport.screen_space_aa != (Viewport.SCREEN_SPACE_AA_FXAA if mode == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED):
			failures.append("%s 档的屏幕空间 AA 设置不正确" % mode)
		if viewport.use_taa != (mode == "taa"):
			failures.append("%s 档的时域 AA 设置不正确" % mode)


func _verify_shadow_quality_modes(failures: Array[String]) -> void:
	var expected_sizes := {"low": 1024, "medium": 2048, "high": 4096}
	for mode in GraphicsSettingsManager.SHADOW_QUALITY_MODES:
		GraphicsSettingsManager.set_value("shadow_quality", mode, false)
		if GraphicsSettingsManager.get_shadow_quality() != mode:
			failures.append("动态阴影档位没有保存：%s" % mode)
		if GraphicsSettingsManager.get_shadow_atlas_size() != int(expected_sizes[mode]):
			failures.append("动态阴影图集尺寸不正确：%s" % mode)
		if not GraphicsSettingsManager.is_enabled("shadows"):
			failures.append("动态阴影在%s档被关闭，破坏玩法约束" % mode)
	if GraphicsSettingsManager.set_value("shadows", false, false):
		failures.append("旧版动态阴影关闭入口仍然可用")


func _verify_pause_and_performance_ui(failures: Array[String]) -> void:
	var pause := PAUSE_SCENE.instantiate() as PauseMenu3D
	add_child(pause)
	await get_tree().process_frame
	pause.set_paused(true)
	if pause.has_node("Center/Panel/Margin/GraphicsPage") or pause.has_node("Center/Panel/Margin/ControlsPage"):
		failures.append("首次暂停不应预建画面或操作设置页")
	pause.graphics_button.pressed.emit()
	var graphics_page := pause.get_node_or_null("Center/Panel/Margin/GraphicsPage") as Control
	if graphics_page == null:
		failures.append("点击画面设置后没有创建画面设置页")
		pause.set_paused(false)
		pause.queue_free()
		await get_tree().process_frame
		return
	if pause.has_node("Center/Panel/Margin/ControlsPage"):
		failures.append("打开画面设置不应创建操作设置页")
	var main_page := pause.get_node("Center/Panel/Margin/MainPage") as Control
	var aa_option := pause.get_node("Center/Panel/Margin/GraphicsPage/AASection/AAOption") as OptionButton
	var shadow_option := pause.get_node("Center/Panel/Margin/GraphicsPage/Scroll/Grid/Shadows/ShadowOption") as OptionButton
	var indirect_option := pause.get_node("Center/Panel/Margin/GraphicsPage/Scroll/Grid/IndirectDiffuse/QualityOption") as OptionButton
	var grid := pause.get_node("Center/Panel/Margin/GraphicsPage/Scroll/Grid") as GridContainer
	if aa_option.item_count != 6:
		failures.append("抗锯齿界面没有提供6档调节")
	else:
		var aa_hint := graphics_page.get_node("AASection/AAHint") as Label
		var default_label := "关闭" if OS.has_feature("mobile") else "MSAA 2×"
		if not aa_hint.text.contains(default_label) or not aa_option.get_item_text(5).contains("拖影"):
			failures.append("设置页没有正确标注默认抗锯齿和 TAA 的移动拖影风险")
	if grid.get_child_count() != 10:
		failures.append("画面设置没有提供完整的10项效果控制")
	for child in grid.get_children():
		if child.name not in ["Shadows", "IndirectDiffuse"] and not child is CheckButton:
			failures.append("画面效果项不是可开关按钮：%s" % child.name)
	if shadow_option.item_count != 3:
		failures.append("动态阴影没有提供向下两级的三级调节")
	if indirect_option.item_count != 3:
		failures.append("太阳间接漫反射没有提供高中低三级调节")
	if not aa_option.has_focus():
		failures.append("画面设置打开后焦点未落在抗锯齿选项")
	if not graphics_page.visible or main_page.visible:
		failures.append("ESC暂停菜单不能进入画面设置页")
	if not pause.try_consume_pause_input() or graphics_page.visible:
		failures.append("画面设置页按ESC不能返回暂停主页")
	pause.graphics_button.pressed.emit()
	if graphics_page != pause.graphics_page or not graphics_page.visible or aa_option.item_count != 6:
		failures.append("再次进入画面设置应复用同一页及选项")
	pause.back_button.pressed.emit()
	if not main_page.visible or graphics_page.visible:
		failures.append("画面设置返回按钮未回到暂停主页")
	var overlay := pause.get_node("PerformanceOverlay") as PerformanceOverlay
	var event := InputEventKey.new()
	event.keycode = KEY_0
	event.pressed = true
	overlay.call("_unhandled_input", event)
	if not overlay.visible:
		failures.append("0键不能打开性能面板")
	else:
		if not Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).intersects(overlay.get_global_rect()):
			failures.append("0键性能面板已开启但位于屏幕可视区域之外")
		var metrics := overlay.get_node("Metrics") as Label
		if "FPS" not in metrics.text or "Draw Call" not in metrics.text or "渲染器" not in metrics.text:
			failures.append("性能面板缺少FPS、Draw Call或渲染器指标")
	overlay.call("_unhandled_input", event)
	if overlay.visible:
		failures.append("再次按0不能关闭性能面板")
	pause.set_paused(false)
	pause.queue_free()
	await get_tree().process_frame


func _finish(failures: Array[String]) -> void:
	if failures.is_empty():
		print("GRAPHICS_SETTINGS_UI_OK: sunlight indirect diffuse stays enabled at 3 quality levels, 7 switches, locked 3-tier gameplay shadows, 6 AA modes, ESC graphics page and 0 performance overlay pass")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)
