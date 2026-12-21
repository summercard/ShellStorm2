extends Node
## 全局画面设置与持久化。所有正式 WorldEnvironment 注册后共享同一套玩家设置。

signal settings_changed(settings: Dictionary)
signal debug_postfx_changed(settings: Dictionary)

const SceneColorGrading = preload("res://src/postfx/SceneColorGrading.gd")
const COLOR_SCOPE_META := &"presentation_color_grading_scope"
const COLOR_PROFILE_META := &"presentation_color_grading_profile"
const COLOR_GRADING_FIELDS := {
	"debug_postfx_adjustment_enabled": "enabled",
	"debug_postfx_adjustment_brightness": "brightness",
	"debug_postfx_adjustment_contrast": "contrast",
	"debug_postfx_adjustment_saturation": "saturation",
	"hue_shift": "hue_shift",
}

const SAVE_PATH := "user://graphics_settings.cfg"
const SECTION := "graphics"
const AA_POLICY_REVISION := 1
const AA_POLICY_REVISION_KEY := "aa_policy_revision"
const DEFAULT_SETTINGS := {
	# World-space transparent UI has no reliable motion vectors for TAA. The
	# desktop preset uses spatial AA so moving text keeps its current-frame shape.
	"anti_aliasing": "msaa_2x",
	"bloom": true,
	"ssao": true,
	"ssil": true,
	"ssr": true,
	"indirect_diffuse_quality": "high",
	"volumetric_fog": true,
	"distance_fog": true,
	"shadow_quality": "high",
	"color_grading": true,
	"scene_particles": true,
}
const AA_MODES := ["off", "fxaa", "msaa_2x", "msaa_4x", "msaa_8x", "taa"]
const SHADOW_QUALITY_MODES := ["low", "medium", "high"]
const INDIRECT_DIFFUSE_QUALITY_MODES := ["low", "medium", "high"]
const INDIRECT_DIFFUSE_PROFILES := {
	"low": {
		"cascades": 2,
		"max_distance": 90.0,
		"bounce_feedback": 0.24,
		"energy": 0.72,
	},
	"medium": {
		"cascades": 3,
		"max_distance": 140.0,
		"bounce_feedback": 0.36,
		"energy": 0.82,
	},
	"high": {
		# Godot原始高档基线：4级联、204.8米、自动得出0.2米最小体素。
		"cascades": 4,
		"max_distance": 204.8,
		"bounce_feedback": 0.46,
		"energy": 0.88,
	},
}
const SHADOW_ATLAS_SIZES := {
	"low": 1024,
	"medium": 2048,
	"high": 4096,
}
const SHADOW_FILTER_QUALITIES := {
	"low": RenderingServer.SHADOW_QUALITY_HARD,
	"medium": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
	# 保留改造前项目默认的 Soft Low（2），最高档画面与开销不变。
	"high": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
}

var _settings: Dictionary = DEFAULT_SETTINGS.duplicate(true)
var _environments: Array[WeakRef] = []
var _default_color_grading := SceneColorGrading.new()
var _scene_color_debug: Dictionary = {}

## Session-only camera settings for the P debug menu.
var _debug_tower_wall_camera_enabled := true
var _debug_expedition_wall_camera_enabled := false
var _debug_expedition_wall_camera_overrides: Dictionary = {}

# 调试后处理覆盖：仅供 FlashlightColorTweaker 等临时调试工具写入，
# 不进入 DEFAULT_SETTINGS / 持久化 cfg，不影响玩家画质档位。键名以
# "debug_postfx_" 前缀避免和正式键冲突；空字典表示"未启用任何覆盖"。
const DEBUG_POSTFX_KEYS := [
	"debug_postfx_anisotropy_strength",
	"debug_postfx_anisotropy_expansion",
	"debug_postfx_adjustment_enabled",
	"debug_postfx_adjustment_hue",
	"debug_postfx_adjustment_brightness",
	"debug_postfx_adjustment_contrast",
	"debug_postfx_adjustment_saturation",
	"debug_postfx_grain_enabled",
	"debug_postfx_grain_strength",
	"debug_postfx_grain_size",
	# 电视干扰：复用 Environment 现有 glow_* + tonemap_* 字段组合近似 CRT。
	"debug_postfx_tv_distortion_enabled",
	"debug_postfx_tv_glow_anisotropy",
	"debug_postfx_tv_glow_strength",
	"debug_postfx_tv_glow_hdr_threshold",
	"debug_postfx_tv_glow_hdr_scale",
	# 99F 基地室内雾：调试面板第三页写入，TowerAtmosphere3D 消费。
	"debug_base_interior_fog_density",
	"debug_base_interior_volumetric_fog_density",
]
var _debug_postfx: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	call_deferred("_apply_all")


func get_settings_snapshot() -> Dictionary:
	return _settings.duplicate(true)


func get_value(key: String, fallback: Variant = null) -> Variant:
	return _settings.get(key, fallback)


func is_enabled(key: String) -> bool:
	# 动态阴影承载太阳、手电和房间灯的玩法信息，不存在关闭档。
	# SDFGI 旧调用同样保持兼容：新三级档均开启太阳/天空间接漫反射。
	if key == "shadows" or key == "sdfgi":
		return true
	return bool(_settings.get(key, false))


func get_shadow_quality() -> String:
	return str(_settings.get("shadow_quality", "high"))


func get_indirect_diffuse_quality() -> String:
	return str(_settings.get("indirect_diffuse_quality", "high"))


func get_shadow_atlas_size() -> int:
	return int(SHADOW_ATLAS_SIZES.get(get_shadow_quality(), 4096))


func set_value(key: String, value: Variant, save := true) -> bool:
	if not DEFAULT_SETTINGS.has(key):
		return false
	var sanitized: Variant = _sanitize_value(key, value)
	if _settings.get(key) == sanitized:
		return true
	_settings[key] = sanitized
	_apply_all()
	if save:
		_save_settings()
	settings_changed.emit(get_settings_snapshot())
	return true


func get_default_anti_aliasing() -> String:
	# The mobile target does not use TAA. Do not introduce MSAA cost there by default.
	return "off" if OS.has_feature("mobile") else str(DEFAULT_SETTINGS["anti_aliasing"])


func apply_high_quality_defaults() -> void:
	_reset_settings_to_defaults()
	_apply_all()
	_save_settings()
	settings_changed.emit(get_settings_snapshot())


func register_environment(environment: Environment) -> void:
	if environment == null:
		return
	_prune_environments()
	for reference in _environments:
		if reference.get_ref() == environment:
			_apply_environment(environment)
			return
	_environments.append(weakref(environment))
	_apply_environment(environment)


func apply_to_environment(environment: Environment) -> void:
	_apply_environment(environment)


func set_environment_color_grading(
	environment: Environment, scope: String, profile: SceneColorGrading
) -> void:
	var target_profile := profile if profile != null else _default_color_grading
	if get_color_grading_scope(environment) == scope and _get_color_profile(environment) == target_profile:
		return
	environment.set_meta(COLOR_SCOPE_META, scope)
	environment.set_meta(COLOR_PROFILE_META, profile)
	_apply_color_grading(environment)


func get_color_grading_scope(environment: Environment) -> String:
	return str(environment.get_meta(COLOR_SCOPE_META, "")) if environment != null else ""


func get_color_grading_snapshot(environment: Environment) -> Dictionary:
	var scope := get_color_grading_scope(environment)
	var profile := _get_color_profile(environment)
	var overrides: Dictionary = _debug_postfx if scope.is_empty() else _scene_color_debug.get(scope, {})
	var color: Dictionary = {}
	for key in COLOR_GRADING_FIELDS:
		color[key] = overrides.get(key, profile.get(COLOR_GRADING_FIELDS[key]))
	return color


func get_scene_hue_shift(environment: Environment, legacy_hue: float) -> float:
	var scope := get_color_grading_scope(environment)
	if scope.is_empty():
		return legacy_hue
	if not is_enabled("color_grading"):
		return 0.0
	var overrides: Dictionary = _scene_color_debug.get(scope, {})
	var profile := _get_color_profile(environment)
	if not bool(overrides.get("debug_postfx_adjustment_enabled", profile.enabled)):
		return 0.0
	return float(overrides.get("hue_shift", profile.hue_shift))


func apply_scene_color_debug(scope: String, values: Dictionary) -> void:
	if scope.is_empty():
		return
	if values.is_empty():
		_scene_color_debug.erase(scope)
	else:
		var overrides: Dictionary = _scene_color_debug.get(scope, {})
		for key in values:
			if not COLOR_GRADING_FIELDS.has(key):
				continue
			var value: Variant = values[key]
			if key == "debug_postfx_adjustment_enabled":
				if value is bool:
					overrides[key] = value
			elif (value is float or value is int) and is_finite(float(value)):
				overrides[key] = clampf(float(value), 0.0, 1.0 if key == "hue_shift" else 2.0)
		if not overrides.is_empty():
			_scene_color_debug[scope] = overrides
	for reference in _environments:
		var environment := reference.get_ref() as Environment
		if get_color_grading_scope(environment) == scope:
			_apply_color_grading(environment)


func get_scene_color_debug_snapshot() -> Dictionary:
	return _scene_color_debug.duplicate(true)


func _get_color_profile(environment: Environment) -> SceneColorGrading:
	if environment != null and environment.has_meta(COLOR_PROFILE_META):
		return environment.get_meta(COLOR_PROFILE_META) as SceneColorGrading
	return _default_color_grading


func _apply_color_grading(environment: Environment) -> void:
	var color := get_color_grading_snapshot(environment)
	var enabled := bool(color["debug_postfx_adjustment_enabled"])
	if not get_color_grading_scope(environment).is_empty() or not _debug_postfx.has("debug_postfx_adjustment_enabled"):
		enabled = enabled and is_enabled("color_grading")
	environment.adjustment_enabled = enabled
	environment.adjustment_brightness = float(color["debug_postfx_adjustment_brightness"])
	environment.adjustment_contrast = float(color["debug_postfx_adjustment_contrast"])
	environment.adjustment_saturation = float(color["debug_postfx_adjustment_saturation"])


func is_debug_south_wall_camera_enabled(in_expedition: bool, level_id: String = "") -> bool:
	if not in_expedition:
		return _debug_tower_wall_camera_enabled
	if level_id == "expedition_02":
		return bool(_debug_expedition_wall_camera_overrides.get(level_id, true))
	return _debug_expedition_wall_camera_enabled


func set_debug_south_wall_camera_enabled(in_expedition: bool, enabled: bool, level_id: String = "") -> void:
	if in_expedition:
		if level_id == "expedition_02":
			_debug_expedition_wall_camera_overrides[level_id] = enabled
		else:
			_debug_expedition_wall_camera_enabled = enabled
	else:
		_debug_tower_wall_camera_enabled = enabled


func get_renderer_summary() -> String:
	var method := RenderingServer.get_current_rendering_method()
	var device := RenderingServer.get_current_rendering_driver_name()
	return "%s / %s" % [method, device]


# ---------- 调试后处理覆盖 ----------
# 由 FlashlightColorTweaker 等临时调试面板写入，实时应用到所有已注册
# Environment。返回值代表是否真有字段更新（便于面板刷新 value_changed
# 的回环检测）。

func set_debug_postfx(key: String, value: Variant, apply_now := true) -> bool:
	if key not in DEBUG_POSTFX_KEYS:
		return false
	if _debug_postfx.get(key, null) == value:
		return true
	_debug_postfx[key] = value
	if apply_now:
		_apply_all()
	debug_postfx_changed.emit(get_debug_postfx_snapshot())
	return true


func clear_debug_postfx(apply_now := true) -> void:
	if _debug_postfx.is_empty():
		return
	_debug_postfx.clear()
	if apply_now:
		_apply_all()
	debug_postfx_changed.emit({})


func get_debug_postfx_snapshot() -> Dictionary:
	return _debug_postfx.duplicate()


func is_debug_postfx_active() -> bool:
	return not _debug_postfx.is_empty()


# 写入整组调试参数。空值 / 非法键会被忽略；空字典等效于清空。
func apply_debug_postfx(values: Dictionary, apply_now := true) -> bool:
	var any := false
	for key in values.keys():
		if key in DEBUG_POSTFX_KEYS:
			_debug_postfx[key] = values[key]
			any = true
	if not any and values.is_empty():
		_debug_postfx.clear()
		if apply_now:
			_apply_all()
		debug_postfx_changed.emit({})
		return true
	if apply_now:
		_apply_all()
	if any:
		debug_postfx_changed.emit(get_debug_postfx_snapshot())
	return any


func _reset_settings_to_defaults() -> void:
	_settings = DEFAULT_SETTINGS.duplicate(true)
	_settings["anti_aliasing"] = get_default_anti_aliasing()


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		_reset_settings_to_defaults()
		return
	_apply_loaded_settings(config)


func _apply_loaded_settings(config: ConfigFile) -> void:
	_reset_settings_to_defaults()
	for key in DEFAULT_SETTINGS.keys():
		if config.has_section_key(SECTION, key):
			_settings[key] = _sanitize_value(key, config.get_value(SECTION, key))
	# Older files stored the inherited TAA default and an explicit TAA choice
	# identically. Only legacy TAA falls back; other settings are left as loaded.
	var aa_policy_revision: Variant = config.get_value(SECTION, AA_POLICY_REVISION_KEY, 0)
	if _settings["anti_aliasing"] == "taa" and (
		not aa_policy_revision is int or int(aa_policy_revision) < AA_POLICY_REVISION
	):
		_settings["anti_aliasing"] = get_default_anti_aliasing()
	# 旧版 shadows=false 不再迁移为关闭；玩法阴影统一进入当前高档基线。
	if not config.has_section_key(SECTION, "shadow_quality"):
		_settings["shadow_quality"] = "high"
	# 旧版只有SDFGI开关：开启迁移为完整高档，关闭迁移为仍保留漫反射的低档。
	if not config.has_section_key(SECTION, "indirect_diffuse_quality"):
		_settings["indirect_diffuse_quality"] = (
			"high" if bool(config.get_value(SECTION, "sdfgi", true)) else "low"
		)


func _save_settings() -> void:
	_build_settings_config().save(SAVE_PATH)


func _build_settings_config() -> ConfigFile:
	var config := ConfigFile.new()
	for key in DEFAULT_SETTINGS.keys():
		config.set_value(SECTION, key, _settings[key])
	config.set_value(SECTION, AA_POLICY_REVISION_KEY, AA_POLICY_REVISION)
	return config


func _sanitize_value(key: String, value: Variant) -> Variant:
	if key == "anti_aliasing":
		var mode := str(value)
		return mode if mode in AA_MODES else get_default_anti_aliasing()
	if key == "shadow_quality":
		var mode := str(value)
		return mode if mode in SHADOW_QUALITY_MODES else DEFAULT_SETTINGS[key]
	if key == "indirect_diffuse_quality":
		var mode := str(value)
		return mode if mode in INDIRECT_DIFFUSE_QUALITY_MODES else DEFAULT_SETTINGS[key]
	return bool(value)


func _apply_all() -> void:
	_apply_viewport_antialiasing()
	_apply_shadow_quality()
	_prune_environments()
	for reference in _environments:
		var environment := reference.get_ref() as Environment
		if environment != null:
			_apply_environment(environment)
	if RuntimePerformanceManager != null:
		RuntimePerformanceManager.refresh_registered_quality()


func _apply_viewport_antialiasing() -> void:
	var viewport := get_tree().root
	if viewport == null:
		return
	var mode := str(_settings["anti_aliasing"])
	var msaa := Viewport.MSAA_DISABLED
	match mode:
		"msaa_2x":
			msaa = Viewport.MSAA_2X
		"msaa_4x":
			msaa = Viewport.MSAA_4X
		"msaa_8x":
			msaa = Viewport.MSAA_8X
	viewport.msaa_3d = msaa
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if mode == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.use_taa = mode == "taa"
	viewport.scaling_3d_scale = 1.0


func _apply_shadow_quality() -> void:
	var viewport := get_tree().root
	if viewport == null:
		return
	var mode := get_shadow_quality()
	var atlas_size := int(SHADOW_ATLAS_SIZES.get(mode, 4096))
	var filter_quality := int(
		SHADOW_FILTER_QUALITIES.get(mode, RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	)
	var directional_16_bits := bool(ProjectSettings.get_setting(
		"rendering/lights_and_shadows/directional_shadow/16_bits", true
	))
	var positional_16_bits := bool(ProjectSettings.get_setting(
		"rendering/lights_and_shadows/positional_shadow/atlas_16_bits", true
	))
	RenderingServer.directional_shadow_atlas_set_size(atlas_size, directional_16_bits)
	RenderingServer.viewport_set_positional_shadow_atlas_size(
		viewport.get_viewport_rid(), atlas_size, positional_16_bits
	)
	RenderingServer.directional_soft_shadow_filter_set_quality(filter_quality)
	RenderingServer.positional_soft_shadow_filter_set_quality(filter_quality)


func _apply_environment(environment: Environment) -> void:
	# 高档默认以“清晰、层次、克制”为目标：辉光不吞字，AO不压死暗部，
	# 体积雾只建立纵深，不覆盖顶视角战斗轮廓。
	_set_property(environment, "glow_enabled", is_enabled("bloom"))
	_set_property(environment, "glow_intensity", float(environment.get_meta("presentation_glow_intensity", 0.72)))
	_set_property(environment, "glow_strength", 0.92)
	_set_property(environment, "glow_bloom", 0.08)
	_set_property(environment, "glow_hdr_threshold", float(environment.get_meta("presentation_glow_hdr_threshold", 1.08)))
	_set_property(environment, "glow_hdr_scale", 1.65)
	_set_property(environment, "glow_normalized", true)

	_set_property(environment, "ssao_enabled", is_enabled("ssao"))
	_set_property(environment, "ssao_radius", 1.25)
	_set_property(environment, "ssao_intensity", 1.65)
	_set_property(environment, "ssao_power", 1.28)
	_set_property(environment, "ssao_detail", 0.72)
	_set_property(environment, "ssao_horizon", 0.06)

	_set_property(environment, "ssil_enabled", is_enabled("ssil"))
	_set_property(environment, "ssil_radius", 3.2)
	_set_property(environment, "ssil_intensity", 0.92)
	_set_property(environment, "ssil_sharpness", 0.88)
	_set_property(environment, "ssil_normal_rejection", 1.0)

	_set_property(environment, "ssr_enabled", is_enabled("ssr"))
	_set_property(environment, "ssr_max_steps", 96)
	_set_property(environment, "ssr_fade_in", 0.18)
	_set_property(environment, "ssr_fade_out", 2.4)
	_set_property(environment, "ssr_depth_tolerance", 0.16)

	# 三档都保持太阳与天空的动态漫反射；档位只收缩体素覆盖和精度，
	# 不再提供会使场景突然失去反弹光的关闭入口。
	var indirect_profile: Dictionary = INDIRECT_DIFFUSE_PROFILES.get(
		get_indirect_diffuse_quality(), INDIRECT_DIFFUSE_PROFILES["high"]
	)
	_set_property(environment, "sdfgi_enabled", true)
	_set_property(environment, "sdfgi_use_occlusion", true)
	_set_property(environment, "sdfgi_read_sky_light", true)
	_set_property(environment, "sdfgi_cascades", int(indirect_profile["cascades"]))
	# max_distance会按级联数量自动重算min_cell_size，不能把两者作为独立值连写。
	_set_property(environment, "sdfgi_max_distance", float(indirect_profile["max_distance"]))
	_set_property(environment, "sdfgi_bounce_feedback", float(indirect_profile["bounce_feedback"]))
	_set_property(environment, "sdfgi_energy", float(indirect_profile["energy"]))
	_set_property(environment, "sdfgi_normal_bias", 1.1)
	_set_property(environment, "sdfgi_probe_bias", 1.1)

	_set_property(environment, "volumetric_fog_enabled", is_enabled("volumetric_fog"))
	_set_property(environment, "volumetric_fog_density", float(environment.get_meta("presentation_volumetric_fog_density", 0.018)))
	_set_property(environment, "volumetric_fog_albedo", Color(0.72, 0.80, 0.86))
	_set_property(environment, "volumetric_fog_emission", Color(0.015, 0.022, 0.030))
	_set_property(environment, "volumetric_fog_emission_energy", 0.22)
	_set_property(environment, "volumetric_fog_length", 56.0)
	_set_property(environment, "volumetric_fog_detail_spread", 1.6)
	_set_property(environment, "volumetric_fog_ambient_inject", 0.58)
	_set_property(environment, "volumetric_fog_temporal_reprojection_enabled", true)
	_set_property(environment, "volumetric_fog_temporal_reprojection_amount", 0.90)

	_set_property(environment, "fog_enabled", is_enabled("distance_fog"))
	_apply_color_grading(environment)
	_set_property(environment, "tonemap_mode", Environment.TONE_MAPPER_FILMIC)
	_set_property(environment, "tonemap_exposure", 1.12)
	_set_property(environment, "tonemap_white", 1.18)

	_apply_debug_postfx_overrides(environment)


func _apply_debug_postfx_overrides(environment: Environment) -> void:
	# 仅写入 _debug_postfx 中明确存在过的键；空白表示玩家画质档未变。
	if _debug_postfx.is_empty():
		return
	if _debug_postfx.has("debug_postfx_anisotropy_strength"):
		_set_property(
			environment,
			"glow_anisotropy_strength",
			float(_debug_postfx["debug_postfx_anisotropy_strength"])
		)
	if _debug_postfx.has("debug_postfx_anisotropy_expansion"):
		_set_property(
			environment,
			"glow_anisotropy_expansion",
			float(_debug_postfx["debug_postfx_anisotropy_expansion"])
		)
	if _debug_postfx.has("debug_postfx_adjustment_hue"):
		# Godot 4.6 Environment 没有 adjustment_hue 属性；色相偏移改走
		# PostfxOverlay autoload + 全屏 shader uniform。键位保留仅为向后兼容。
		pass

	# 噪点：Godot 4.6 Environment 没有 grain_* 属性；实际效果走 PostfxOverlay
	# autoload + 全屏 shader uniform。键位保留仅为向后兼容。
	if _debug_postfx.has("debug_postfx_grain_enabled"):
		pass
	if _debug_postfx.has("debug_postfx_grain_strength"):
		pass
	if _debug_postfx.has("debug_postfx_grain_size"):
		pass

	# 电视干扰：复用 glow_* 字段近似 CRT 漏光 + 横向渐变。
	# 仅当 tv_distortion_enabled=true 时面板写入的 4 个键才落 Environment；
	# 关闭时清空 -> 玩家画质档 _apply_environment() 末尾写死的默认基线恢复。
	if bool(_debug_postfx.get("debug_postfx_tv_distortion_enabled", false)):
		if _debug_postfx.has("debug_postfx_tv_glow_anisotropy"):
			_set_property(
				environment,
				"glow_anisotropy_strength",
				float(_debug_postfx["debug_postfx_tv_glow_anisotropy"])
			)
		if _debug_postfx.has("debug_postfx_tv_glow_strength"):
			_set_property(
				environment,
				"glow_strength",
				float(_debug_postfx["debug_postfx_tv_glow_strength"])
			)
		if _debug_postfx.has("debug_postfx_tv_glow_hdr_threshold"):
			_set_property(
				environment,
				"glow_hdr_threshold",
				float(_debug_postfx["debug_postfx_tv_glow_hdr_threshold"])
			)
		if _debug_postfx.has("debug_postfx_tv_glow_hdr_scale"):
			_set_property(
				environment,
				"glow_hdr_scale",
				float(_debug_postfx["debug_postfx_tv_glow_hdr_scale"])
			)


func _set_property(object: Object, property_name: String, value: Variant) -> void:
	for property in object.get_property_list():
		if str(property.get("name", "")) == property_name:
			object.set(property_name, value)
			return


func _prune_environments() -> void:
	for index in range(_environments.size() - 1, -1, -1):
		if _environments[index].get_ref() == null:
			_environments.remove_at(index)
