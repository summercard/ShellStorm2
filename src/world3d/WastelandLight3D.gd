class_name WastelandLight3D
extends Node3D
const STREAM_LIGHT_GROUP := &"wasteland_stream_lights"
## 可复用废土灯具：支持室外路灯与室内中央顶灯两种装配。

const FORWARD_PLUS_ENERGY_MULTIPLIER := 3.0
## 灯罩自发光基线能量。`_update_lens_state()` 只在 0 与本值之间推，**不翻 `emission_enabled`**
## （那是 shader 变体开关，每翻一次 +100ms，见该函数注释）。
const LENS_EMISSION_ENERGY := 0.72

@export var light_color := Color(0.34, 0.75, 1.0)
@export_range(0.2, 48.0, 0.1) var energy := 4.6
@export_range(2.0, 64.0, 0.5) var light_range := 12.0
@export var failing := true
@export var flicker_seed := 1
@export var cast_shadow := false
@export_flags_3d_render var light_cull_mask := GameDesignConfig.LIGHT_MASK_WORLD_AND_PLAYER
@export_enum("street", "ceiling") var fixture_style := "street"
@export var light_enabled := true

var _light: OmniLight3D
var _lens_material: StandardMaterial3D
var _pool_material: StandardMaterial3D
var _elapsed := 0.0
var _built := false
var _runtime_active := true
var _runtime_emission_allowed := true
var _runtime_flicker := true
var _runtime_shadow_allowed := true
var _quality_shadow_allowed := true
var _presentation_suppressed := false


## 把灯的显示临时压暗，不改开关持有的 light_enabled。
func set_presentation_suppressed(suppressed: bool) -> void:
	if _presentation_suppressed == suppressed:
		return
	_presentation_suppressed = suppressed
	if _built:
		_apply_configuration()
		_refresh_process_state()
		_notify_illumination_sensors()


func _is_emitting() -> bool:
	return _runtime_active and _runtime_emission_allowed and light_enabled and not _presentation_suppressed


func configure(
	color: Color,
	p_energy: float,
	p_range: float,
	seed: int,
	shadow := false,
	is_failing := true,
	p_fixture_style := "street"
) -> void:
	light_color = color
	energy = p_energy
	light_range = p_range
	flicker_seed = seed
	cast_shadow = shadow
	failing = is_failing
	fixture_style = p_fixture_style if p_fixture_style in ["street", "ceiling"] else "street"
	if _built:
		_apply_configuration()
		_refresh_process_state()


func _enter_tree() -> void:
	if not is_in_group(STREAM_LIGHT_GROUP):
		add_to_group(STREAM_LIGHT_GROUP)


func _ready() -> void:
	_build_fixture()
	_apply_configuration()
	_built = true
	_refresh_process_state()
	if RuntimePerformanceManager != null:
		RuntimePerformanceManager.register_light(self)


func _process(delta: float) -> void:
	if not _runtime_active or not _runtime_flicker or not failing:
		if _light != null:
			_light.light_energy = _get_render_energy() if _is_emitting() else 0.0
		_refresh_process_state()
		return
	_elapsed += delta
	if _light == null:
		return
	if not _is_emitting():
		# Compatibility后端把动态Light3D设为不可见后，重新显示时可能只恢复
		# 属性而没有重新进入实际光照集群。房间仍在运行时保留渲染实例，
		# 只把能量归零；房间流送停用时才真正隐藏整个灯具。
		_light.visible = _runtime_active
		_light.light_energy = 0.0
		return
	var slow_wave := sin(_elapsed * (1.15 + float(flicker_seed % 5) * 0.08) + float(flicker_seed)) * 0.07
	var micro_wave := sin(_elapsed * 7.3 + float(flicker_seed) * 1.71) * 0.025
	var factor := 1.0 + slow_wave + micro_wave
	var cycle := fmod(_elapsed + float(flicker_seed) * 0.73, 7.6 + float(flicker_seed % 4) * 0.9)
	if cycle > 7.15 and cycle < 7.42:
		factor = 0.10
	_light.light_energy = _get_render_energy() * factor
	if _pool_material != null:
		_pool_material.albedo_color.a = 0.12 + clampf(factor, 0.0, 1.2) * 0.07


func set_runtime_active(active: bool, allow_shadow := false, allow_flicker := true, allow_emission := true) -> void:
	_runtime_active = active
	_runtime_emission_allowed = allow_emission
	_runtime_flicker = allow_flicker
	_runtime_shadow_allowed = allow_shadow
	_refresh_process_state()
	visible = active
	if _light != null:
		_light.visible = active
		_light.light_energy = _get_render_energy() if _is_emitting() else 0.0
		_light.shadow_enabled = (
			_is_emitting() and allow_shadow and _quality_shadow_allowed and cast_shadow
		)
	_update_lens_state()
	_notify_illumination_sensors()


func set_light_enabled(enabled: bool) -> void:
	light_enabled = enabled
	_refresh_process_state()
	if _light != null:
		# 用户开关不移除渲染实例，保证关后重开仍会真实照亮地板。
		_light.visible = _runtime_active
		_light.light_energy = _get_render_energy() if _is_emitting() else 0.0
		_light.shadow_enabled = (
			_is_emitting()
			and _runtime_shadow_allowed
			and _quality_shadow_allowed
			and cast_shadow
		)
	_update_lens_state()
	_notify_illumination_sensors()


func is_light_enabled() -> bool:
	return light_enabled


func get_expected_render_energy() -> float:
	return _get_render_energy()


func get_snapshot() -> Dictionary:
	return {
		"color": light_color,
		"energy": energy,
		"range": light_range,
		"failing": failing,
		"has_fixture": get_node_or_null("Fixture") != null,
		"has_light_pool": get_node_or_null("LightPool") != null,
		"fixture_style": fixture_style,
		"light_enabled": light_enabled,
		"illumination_active": _is_emitting(),
		"runtime_active": _runtime_active,
		"runtime_flicker": _runtime_flicker,
		"brightness_modulating": is_processing() and failing,
		"runtime_shadow_allowed": _runtime_shadow_allowed,
		"quality_shadow_allowed": _quality_shadow_allowed,
		"shadow_capable": cast_shadow,
		"shadow_enabled": _light != null and _light.shadow_enabled,
		"current_energy": _light.light_energy if _light != null else 0.0,
		"expected_render_energy": _get_render_energy(),
		"light_cull_mask": light_cull_mask,
		"shadow_caster_mask": _light.shadow_caster_mask if _light != null else 0,
		"is_3d": true,
	}


func apply_performance_quality(profile: String) -> void:
	# 当前房主灯投影是玩法信息；档位只改变阴影图集精度，不移除投影。
	_quality_shadow_allowed = true
	if _light != null:
		_light.shadow_enabled = (
			_is_emitting()
			and _runtime_shadow_allowed
			and _quality_shadow_allowed
			and cast_shadow
		)
		_light.shadow_blur = 1.0 if profile == "high" else 0.75 if profile == "balanced" else 0.5


func _refresh_process_state() -> void:
	# failing=false 表示生产环境中的稳定灯，不允许进入任何慢波/微波调制。
	# 这样初始开灯与墙面开关重开都严格回到资产配置能量，而不是不同相位。
	set_process(_is_emitting() and _runtime_flicker and failing)


func _build_fixture() -> void:
	var metal := _material(Color(0.07, 0.085, 0.09), 0.72, 0.42)
	_lens_material = _material(light_color, 0.08, 0.24, true)
	_light = OmniLight3D.new()
	_light.name = "LampLight"
	if fixture_style == "ceiling":
		_add_box("CeilingMount", Vector3(0, 2.72, 0), Vector3(1.35, 0.12, 0.72), metal)
		_add_box("Fixture", Vector3(0, 2.61, 0), Vector3(1.08, 0.20, 0.54), metal)
		_add_box("Lens", Vector3(0, 2.49, 0), Vector3(0.88, 0.045, 0.40), _lens_material)
		_light.position = Vector3(0, 2.34, 0)
	else:
		_add_box("Pole", Vector3(0, 1.25, 0), Vector3(0.13, 2.5, 0.13), metal)
		_add_box("Arm", Vector3(0.30, 2.40, 0), Vector3(0.72, 0.10, 0.10), metal)
		_add_box("Fixture", Vector3(0.62, 2.31, 0), Vector3(0.52, 0.20, 0.34), metal)
		_add_box("Lens", Vector3(0.62, 2.18, 0), Vector3(0.40, 0.045, 0.25), _lens_material)
		_light.position = Vector3(0.62, 2.12, 0)
		_build_light_pool()
	add_child(_light)
	_light.add_to_group(EnemyIllumination3D.LOCAL_LIGHT_GROUP)
	_light.set_meta("gameplay_light_kind", "omni")
	if GameplaySpatialRegistry3D != null:
		GameplaySpatialRegistry3D.register_node(
			_light,
			GameplaySpatialRegistry3D.KIND_LOCAL_LIGHT,
			_find_room_id()
		)
	_light.tree_exiting.connect(_unregister_gameplay_light.bind(_light))


func _build_light_pool() -> void:
	var pool_mesh := CylinderMesh.new()
	pool_mesh.top_radius = 2.7
	pool_mesh.bottom_radius = 3.2
	pool_mesh.height = 0.018
	pool_mesh.radial_segments = 32
	_pool_material = _material(Color(light_color.r, light_color.g, light_color.b, 0.18), 0.0, 1.0, true, true)
	_pool_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mesh.material = _pool_material
	var pool := MeshInstance3D.new()
	pool.name = "LightPool"
	pool.position = Vector3(0.62, 0.025, 0)
	pool.mesh = pool_mesh
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool)


func _apply_configuration() -> void:
	if _light != null:
		_light.light_color = light_color
		_light.visible = _runtime_active
		_light.light_energy = _get_render_energy() if _is_emitting() else 0.0
		_light.omni_range = light_range
		_light.shadow_enabled = (
			_is_emitting()
			and _runtime_shadow_allowed
			and _quality_shadow_allowed
			and cast_shadow
		)
		_light.light_cull_mask = light_cull_mask
		_light.shadow_caster_mask = light_cull_mask
	if _lens_material != null:
		_lens_material.albedo_color = light_color
		_lens_material.emission = light_color
	if _pool_material != null:
		_pool_material.albedo_color = Color(light_color.r, light_color.g, light_color.b, 0.18)
		_pool_material.emission = light_color.darkened(0.22)
	_update_lens_state()


func _get_render_energy() -> float:
	# Compatibility与Forward+的点光衰减观感不同。现有内容表保留设计能量，
	# 渲染层只在Forward+做统一曝光补偿，避免逐房复制两套数值。
	return energy * (
		FORWARD_PLUS_ENERGY_MULTIPLIER
		if RenderingServer.get_current_rendering_method() == "forward_plus"
		else 1.0
	)


func _update_lens_state() -> void:
	if _lens_material == null:
		return
	# 灯罩的「灭」只能用**能量归零**表达，不能翻 `emission_enabled`。
	# 这个属性在 Godot 里是 shader define（USE_EMISSION），不是 uniform：
	# 每翻一次要重建 GPU 管线，实测 **+100ms/次**（RTX 3060 / Forward+，
	# 见 `tools/_material_variant_cost_probe.gd`）。而本函数在**每次房间流送状态切换**
	# 时会被逐灯调用（`DungeonRoom3D._set_room_light_runtime_state`）——
	# 走一间有 8 盏灯的房间就是 8 次翻转。
	# 能量 0 与「自发光关闭」的出图逐像素等价，所以视觉零变化。
	_lens_material.emission_energy_multiplier = LENS_EMISSION_ENERGY if _is_emitting() else 0.0
	_lens_material.albedo_color = light_color if _is_emitting() else Color(0.10, 0.12, 0.12)


func _notify_illumination_sensors() -> void:
	if is_inside_tree():
		EnemyIllumination3D.notify_light_changed(get_tree())


func _find_room_id() -> String:
	var cursor: Node = self
	while cursor != null:
		if cursor is DungeonRoom3D:
			return (cursor as DungeonRoom3D).room_id
		cursor = cursor.get_parent()
	return ""


func _unregister_gameplay_light(light: Light3D) -> void:
	if GameplaySpatialRegistry3D != null:
		GameplaySpatialRegistry3D.unregister_node(light)


func _add_box(node_name: String, position: Vector3, size: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.position = position
	instance.mesh = mesh
	add_child(instance)
	return instance


func _material(color: Color, metallic: float, roughness: float, emission := false, unshaded := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emission:
		material.emission_enabled = true
		material.emission = Color(color.r, color.g, color.b, 1.0)
		# 灯罩只负责可读性，不再用高发光值把附近地砖推成过曝色块。
		material.emission_energy_multiplier = LENS_EMISSION_ENERGY
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
