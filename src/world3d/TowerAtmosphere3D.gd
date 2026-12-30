class_name TowerAtmosphere3D
extends Node3D
## v0.1 全塔统一自然光控制器。太阳与环境参数不随楼层变化；
## 室内明暗由楼板、墙、门的真实阴影以及局部灯具决定。
## 光照只负责表现，不参与 PlayerVision3D 的目标显隐判定。

const TimeDomain = preload("res://src/core/WorldTimeDomain.gd")

const SUN_ENERGY := 3.0
const SUN_COLOR := Color(1.0, 0.84, 0.62)
const BACKGROUND_COLOR := Color(0.58, 0.62, 0.64)
const AMBIENT_COLOR := Color(0.45, 0.52, 0.60)
const AMBIENT_ENERGY := 0.01
const FOG_LIGHT_COLOR := Color(0.40, 0.48, 0.55)
const FOG_DENSITY := 0.030
const SEALED_FOG_ENERGY := 0.26
const VOLUMETRIC_FOG_DENSITY := 0.009
## 99F 基地壳体内降低空气浑浊度；壳体外继续使用上面的全塔参数。
const BASE_INTERIOR_FOG_DENSITY := 0.012
const BASE_INTERIOR_VOLUMETRIC_FOG_DENSITY := 0.0035
## 指数收敛的时间常数。约 1.65 秒达到目标差值的 95%，穿过三扇基地门时不会跳变。
const BASE_FOG_TRANSITION_RESPONSE_S := 0.55
const SKY_BOUNCE_ENERGY_BY_QUALITY := {
	"low": 0.54,
	"medium": 0.72,
	"high": 0.92,
}
const SKY_BOUNCE_RANGE_BY_QUALITY := {
	"low": 36.0,
	"medium": 44.0,
	"high": 52.0,
}

## 2026-10-04：远景楼以用户手工TSCN布局为唯一摆位依据。
## 历史环带生成器只留作显式开发对照，默认禁用；缺少手工楼也不自动补楼。
@export var legacy_city_silhouette_enabled := false

## 历史远景城市（塔楼脚下那圈楼体剪影；以下参数不再约束手工布局）。
##
## 2026-09-22：壳体从 250×250 收缩成 100×80（见 `TowerFloorStage3D.TOWER_SHELL_*`）后，
## 原来按「半径 145 / 203」摆的两圈一下子被甩到墙外 95~105m，从天台看已经远到融进雾里。
## 现在改成**贴着壳体轮廓的矩形环带**：环线 = 塔楼外轮廓每条边外扩 gap，最近的环
## （gap = 15m）贴墙，向外每 20m 一环；每环沿周长按 20m 均分，奇数环整体错开半格；
## 顶面「近高远低」逐环下沉，同环内再上下交错 —— 四条约束都在下面这几个常量里。
const CITY_NEAREST_GAP_M := 15.0
const CITY_RING_SPACING_M := 20.0
const CITY_SLOT_SPACING_M := 20.0
const CITY_RING_COUNT := 3
## 最高一圈的顶面 Y。-20 = 楼顶（Y=0）下方 20m，保证任何楼体都不与可玩屋面穿插。
const CITY_TOP_BASE_Y := -20.0
## 每往外一环，顶面整体再下沉；同环内相邻两栋再按 ±STAGGER 上下交错。
const CITY_TOP_RING_STEP_M := 18.0
const CITY_TOP_STAGGER_M := 12.0
const CITY_HEIGHT_MIN_M := 45.0
const CITY_HEIGHT_MAX_M := 150.0
const CITY_FOOTPRINT_MIN_M := 10.0
const CITY_FOOTPRINT_MAX_M := 18.0
const CITY_SEED := 990095

var _environment: Environment
var _sun: DirectionalLight3D
var _city_root: Node3D
var _city_placements: Array[Dictionary] = []
var _rooftop_sky_bounce: OmniLight3D
var _current_floor_number := 100
var _time_source: Node
var _last_time_snapshot: Dictionary = {}
var _base_interior_fog_blend := 0.0
var _distance_fog_quality_multiplier := 1.0
var _base_interior_fog_density := BASE_INTERIOR_FOG_DENSITY
var _base_interior_volumetric_fog_density := BASE_INTERIOR_VOLUMETRIC_FOG_DENSITY
var _expedition_dark_distant_enabled := false
## 关卡级常驻雾值（`TowerDescent3D.atmosphere_*_override` export 注入）。-1 = 未声明，
## 本关沿用全塔数值。**与下面的 `_authored_*` 是两件事，不许共用变量**：
##   `_level_*`  = 本关的「普通区域」基准，进/出任何房间都不变，整关常驻；
##   `_authored_*` = 单间房型自带雾档（Boss 房那类），只在该房生效、离开即撤。
## 历史缺陷：两者曾共用一个变量，于是空档房间的每帧 `set_room_fog_profile({})`
## 会把关卡级值一起复位掉 —— 那条 export 通道存在但从没生效过。
var _level_distance_fog_override := -1.0
var _level_volumetric_fog_override := -1.0
var _authored_distance_fog_override := -1.0
var _authored_volumetric_fog_override := -1.0
## 调试面板「当前场景雾气」的临时覆盖（-1 = 未启用）。最终优先级最高，
## 且只活在本场景节点上 —— 离开场景/退出游戏节点销毁即自动复原，
## 不写存档、不写 cfg，与 `_authored_*`（房型自带值）互不干涉。
var _debug_distance_fog_override := -1.0
var _debug_volumetric_fog_override := -1.0
var _room_fog_profile_key := ""
var _room_fog_tween: Tween
var _room_fog_color := FOG_LIGHT_COLOR
var _scene_lighting_override: Dictionary = {}

## Floor themes are applied last so time and room fog events cannot overwrite
## an authored interior look. Empty means the legacy tower lighting.
func set_scene_lighting_override(theme: Dictionary) -> void:
	_scene_lighting_override = theme.duplicate(true)
	_apply_scene_lighting_override()


func _apply_scene_lighting_override() -> void:
	if _scene_lighting_override.is_empty():
		return
	var theme := _scene_lighting_override
	if _sun != null:
		_sun.light_color = _theme_color(theme.get("sun_color"), Color(0.70, 0.82, 0.92))
		_sun.light_energy = float(theme.get("sun_energy", 0.16))
	if _environment != null:
		_environment.background_mode = Environment.BG_COLOR
		_environment.background_color = _theme_color(theme.get("background_color"), Color(0.012, 0.016, 0.022))
		_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_environment.ambient_light_color = _theme_color(theme.get("ambient_color"), Color(0.18, 0.22, 0.26))
		_environment.ambient_light_energy = float(theme.get("ambient_energy", 0.085))
		_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		_environment.tonemap_exposure = float(theme.get("tonemap_exposure", 1.16))
		_environment.fog_enabled = true
		_environment.fog_light_color = _theme_color(theme.get("fog_color"), Color(0.11, 0.14, 0.17))
		_environment.fog_light_energy = float(theme.get("fog_light_energy", 0.13))
		_environment.fog_density = float(theme.get("fog_density", 0.018))
		_environment.set_meta("presentation_volumetric_fog_density", float(theme.get("volumetric_fog_density", 0.0)))
		_environment.volumetric_fog_enabled = false


func _theme_color(value: Variant, fallback: Color) -> Color:
	if value is Color:
		return value as Color
	if value is Array and (value as Array).size() >= 3:
		return Color(float((value as Array)[0]), float((value as Array)[1]), float((value as Array)[2]), 1.0)
	return fallback

## Empty profile restores ordinary scene fog; room parameters remain editable in TSCN.
func set_room_fog_profile(profile: Dictionary, immediate := false) -> void:
	var key := str(profile)
	if key == _room_fog_profile_key:
		return
	_room_fog_profile_key = key
	if _environment == null:
		return
	if _room_fog_tween != null and _room_fog_tween.is_valid():
		_room_fog_tween.kill()
	var ordinary := _ordinary_fog_density()
	var normal_distance := float(ordinary["distance"])
	var normal_volume := float(ordinary["volumetric"])
	var distance_target := float(profile.get("distance_density", normal_distance))
	var volume_target := float(profile.get("volumetric_density", normal_volume))
	var color_target: Color = profile.get("fog_color", FOG_LIGHT_COLOR)
	_room_fog_color = color_target
	_authored_distance_fog_override = _environment.fog_density / maxf(_distance_fog_quality_multiplier, 0.001)
	_authored_volumetric_fog_override = float(_environment.get_meta("presentation_volumetric_fog_density", normal_volume))
	if immediate:
		_authored_distance_fog_override = distance_target
		_authored_volumetric_fog_override = volume_target
		_environment.fog_light_color = color_target
		_apply_base_fog_density()
		if profile.is_empty():
			_authored_distance_fog_override = -1.0
			_authored_volumetric_fog_override = -1.0
		return
	var duration := maxf(0.1, float(profile.get("transition_seconds", 2.0)))
	_room_fog_tween = create_tween().set_parallel(true)
	_room_fog_tween.tween_property(self, "_authored_distance_fog_override", distance_target, duration)
	_room_fog_tween.tween_property(self, "_authored_volumetric_fog_override", volume_target, duration)
	_room_fog_tween.tween_property(_environment, "fog_light_color", color_target, duration)
	_room_fog_tween.tween_method(func(_value: float): _apply_base_fog_density(), 0.0, 1.0, duration)
	if profile.is_empty():
		_room_fog_tween.chain().tween_callback(func():
			_authored_distance_fog_override = -1.0
			_authored_volumetric_fog_override = -1.0
			_apply_base_fog_density())

## 关卡级常驻雾值：本关「普通区域」的两套基准（距离雾 / 体积雾）。
##
## 这是**关卡装配层**（`TowerDescent3D.atmosphere_fog_density_override`）的正式注入点，
## 与「单间房型自带雾档」（`set_room_fog_profile`）分工明确：
## 前者整关常驻、进出任何房间都不变；后者只在该房生效、离开即撤。
## 负值 = 本关未声明，落入全塔数值（含 99F 基地室内插值）。
func set_fog_profile_override(density: float, volumetric_density: float) -> void:
	_level_distance_fog_override = density
	_level_volumetric_fog_override = volumetric_density
	_apply_base_fog_density()


## 本关「普通区域」此刻的两套雾值：全塔基准（或基地室内插值）叠加关卡级常驻覆盖。
## 基地室内混合只在主塔有意义 —— 远征关卡没有 `facility` 房间、
## `_base_interior_fog_blend` 恒为 0，这里等价于纯关卡值。
func _ordinary_fog_density() -> Dictionary:
	var distance := lerpf(FOG_DENSITY, _base_interior_fog_density, _base_interior_fog_blend)
	var volumetric := lerpf(
		VOLUMETRIC_FOG_DENSITY, _base_interior_volumetric_fog_density, _base_interior_fog_blend
	)
	if _level_distance_fog_override >= 0.0:
		distance = _level_distance_fog_override
	if _level_volumetric_fog_override >= 0.0:
		volumetric = _level_volumetric_fog_override
	return {"distance": distance, "volumetric": volumetric}


## 调试面板「当前场景雾气」：临时覆盖距离雾 / 体积雾两套值。
## 只改本场景运行期的 Environment，不做任何持久化；节点随场景销毁即复原。
func set_debug_scene_fog_override(distance_density: float, volumetric_density: float) -> void:
	_debug_distance_fog_override = maxf(distance_density, 0.0)
	_debug_volumetric_fog_override = maxf(volumetric_density, 0.0)
	_apply_base_fog_density()


func clear_debug_scene_fog_override() -> void:
	if not has_debug_scene_fog_override():
		return
	_debug_distance_fog_override = -1.0
	_debug_volumetric_fog_override = -1.0
	_apply_base_fog_density()


func has_debug_scene_fog_override() -> bool:
	return _debug_distance_fog_override >= 0.0 or _debug_volumetric_fog_override >= 0.0


## 读取本场景 Environment 上「此刻实际生效」的两套雾值（面板打开时回填滑条）。
func get_scene_fog_snapshot() -> Dictionary:
	return {
		"distance": _environment.fog_density if _environment != null else 0.0,
		"volumetric": (
			float(_environment.get("volumetric_fog_density")) if _environment != null else 0.0
		),
	}

## 仅在没有全局 GameTimeManager 的孤立验收场景里使用。
@export_range(0.0, 24.0, 0.1) var time_of_day := 17.0
@export_range(0.0, 360.0, 0.1) var time_scale := 0.0

## 是否允许本场景用 MusicManager 播全局背景音乐。
## 远征关卡（单层独立行动）由 `TowerDescent3D._install_atmosphere()` 置 false：
## 那一关 floor_index 恒为 0，楼层口径会把它当成「楼顶」而误播 rooftop_relax；
## 置 false 后整关不播任何背景音乐，并把上一场景（基地/塔楼）残留的曲目停掉。
## 它拦的是**本场景的全部 MusicManager 播放**，含 Boss 房的 push_and_play()。
@export var background_music_enabled := true

## 屋顶（`floor_number >= 100`，即 100F 天台）是否播放 `rooftop_relax`。
## 2026-10-14 主人指定：天台先不要 BGM。这里是**开关而非删除**——曲目条目、
## A/B 两版 OGG 资产与触发调用都原地保留，把本项置 true 即立刻恢复。
@export var rooftop_music_enabled := false


func configure(environment: Environment, sun: DirectionalLight3D) -> void:
	_environment = environment
	if _environment != null:
		_environment.set_meta("presentation_volumetric_fog_density", VOLUMETRIC_FOG_DENSITY)
		_environment.set_meta("presentation_glow_intensity", 0.86)
		_environment.set_meta("presentation_glow_hdr_threshold", 0.90)
	_sun = sun
	if GraphicsSettingsManager != null and _environment != null:
		GraphicsSettingsManager.register_environment(_environment)
		_sync_base_fog_debug_overrides(GraphicsSettingsManager.get_debug_postfx_snapshot())
		if not GraphicsSettingsManager.debug_postfx_changed.is_connected(_sync_base_fog_debug_overrides):
			GraphicsSettingsManager.debug_postfx_changed.connect(_sync_base_fog_debug_overrides)
	if _sun != null:
		_sun.add_to_group(EnemyIllumination3D.SUN_GROUP)
		_sun.set_meta("gameplay_light_kind", "sun")
		if GameplaySpatialRegistry3D != null:
			GameplaySpatialRegistry3D.register_node(_sun, GameplaySpatialRegistry3D.KIND_SUN)
		if not _sun.tree_exiting.is_connected(_unregister_sun):
			_sun.tree_exiting.connect(_unregister_sun)
	# configure() 在 TowerDescent3D.add_child() 之前调用；绝对 /root 查询必须
	# 等节点进入场景树后由 _ready() 执行，避免正式启动时产生树外访问错误。
	_apply_fixed_lighting()


func _ready() -> void:
	_build_city_silhouette()
	_build_rooftop_sky_bounce()
	set_floor_number(100)
	if RuntimePerformanceManager != null:
		RuntimePerformanceManager.register_atmosphere(self)
	add_to_group("time_system")
	_bind_global_time_source()
	if (
		GraphicsSettingsManager != null
		and not GraphicsSettingsManager.settings_changed.is_connected(_on_graphics_settings_changed)
	):
		GraphicsSettingsManager.settings_changed.connect(_on_graphics_settings_changed)
	set_process(_time_source == null and time_scale > 0.0)


func set_floor_number(floor_number: int) -> void:
	_current_floor_number = floor_number
	var rooftop := floor_number >= 100
	if _city_root != null:
		_city_root.visible = rooftop
	if _rooftop_sky_bounce != null:
		# v0.1：补光属于全塔固定环境的一部分，不能随玩家所在楼层闪断。
		_rooftop_sky_bounce.visible = true
	_apply_fixed_lighting()
	_update_music_for_floor(floor_number, rooftop)


func _update_music_for_floor(floor_number: int, rooftop: bool) -> void:
	var mgr := get_node_or_null("/root/MusicManager")
	if mgr == null:
		return
	if not background_music_enabled:
		# 远征关卡：整关不播背景音乐。这里同时承担「清掉上一场景残留曲目」——
		# MusicManager 是 autoload，跨场景不重置，从基地/塔楼进来时 base_passion /
		# rooftop_relax 还挂着。stop() 自身幂等（当前无曲目时直接返回），
		# 每次 set_floor_number 都走到这里也不会反复起 tween。
		mgr.stop()
		return
	if rooftop:
		# 2026-10-14 主人指定：天台暂不播 BGM。这里没删任何东西——`rooftop_relax`
		# 的 MusicCatalog 条目、A/B 两版 OGG 资产、这条 play() 调用都还在，只是被
		# `rooftop_music_enabled` 挡住；置 true 即恢复。
		# 关闭时必须显式 stop()：MusicManager 是 autoload，从基地/塔楼上来时
		# base_passion / descent_suspense 还挂着，不 stop 就会带着响声上天台。
		if rooftop_music_enabled:
			mgr.play("rooftop_relax")
		else:
			mgr.stop()
		return
	if floor_number == 99:
		# 99F 的 base_passion 由阁楼收音机自己的 AudioStreamPlayer3D 持有。
		# 不让 MusicManager 播放全局版本，避免与收音机重叠；其他楼层逻辑保持不变。
		mgr.stop()
		return
	# Boss 房判定：95/90/85 层或任意 floor % 5 == 0（与 plan.boss_floor 一致）
	if floor_number > 0 and floor_number % 5 == 0:
		mgr.push_and_play("boss_intense")
		return
	mgr.play("descent_suspense")


func _apply_fixed_lighting() -> void:
	if _sun != null:
		_sun.light_color = SUN_COLOR
		_sun.shadow_enabled = true
		_sun.light_cull_mask = GameDesignConfig.LIGHT_MASK_WORLD_AND_PLAYER
		_sun.shadow_caster_mask = GameDesignConfig.SHADOW_MASK_WORLD_AND_PLAYER
	if _environment != null:
		_environment.fog_enabled = GraphicsSettingsManager == null or GraphicsSettingsManager.is_enabled("distance_fog")
		_environment.fog_light_color = _room_fog_color
		_apply_base_fog_density()
	_apply_time_of_day()
	_apply_expedition_dark_distant()
	_apply_scene_lighting_override()
	set_process(_time_source == null and time_scale > 0.0)


## 远征专属：远景是封闭建筑外的纯黑，不使用全塔的灰蓝背景或屋顶无影补光。
## 方向光仍保留给近景真实遮挡；因此不会把近景材质和房间局部灯一起压黑。
##
## **注意（2026-11-04 实测）**：抬高本函数的 `ambient_light_energy` 对远征03 画面
## 没有任何作用 —— 在 0 / 0.8 / 5 / 20 四档下，画面中位亮度与 90 分位逐档不变，
## 且把 ambient 设成纯红 20 也不会让画面变红。03 的「关灯不全黑」因此**不走这里**，
## 改由 `Expedition03IndoorLightEnvelope` 的常亮室内弱光承担（OmniLight 通道实测有效）。
## 不要把室内补光重新塞回 ambient，那条路在本工程里是死的。
func set_expedition_dark_distant(enabled: bool) -> void:
	_expedition_dark_distant_enabled = enabled
	_apply_expedition_dark_distant()
	_apply_scene_lighting_override()


func _apply_expedition_dark_distant() -> void:
	if not _expedition_dark_distant_enabled:
		return
	if _environment != null:
		_environment.background_mode = Environment.BG_COLOR
		_environment.background_color = Color.BLACK
		_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_environment.ambient_light_color = Color.BLACK
		_environment.ambient_light_energy = 0.0
		_environment.fog_light_color = Color.BLACK
		_environment.fog_light_energy = 0.0
		_environment.fog_enabled = true
	if _rooftop_sky_bounce != null:
		_rooftop_sky_bounce.visible = false
		_rooftop_sky_bounce.light_energy = 0.0


func _apply_time_of_day() -> void:
	if _sun == null:
		return
	var solar := TimeDomain.get_solar_snapshot(time_of_day)
	if not _last_time_snapshot.is_empty():
		solar = (_last_time_snapshot.get("solar", solar) as Dictionary).duplicate(true)
	_apply_solar_snapshot(solar)


func _compute_sun_pitch(hour: float) -> float:
	return (TimeDomain.get_solar_snapshot(hour).get("rotation_degrees", Vector3.ZERO) as Vector3).x


func _compute_sun_energy(hour: float) -> float:
	return float(TimeDomain.get_solar_snapshot(hour).get("energy", 0.0))


func get_clock_string() -> String:
	if not _last_time_snapshot.is_empty():
		return str(_last_time_snapshot.get("clock_text", "17:00"))
	var hour := int(floor(time_of_day)) % 24
	var minute := int(floor(fmod(time_of_day, 1.0) * 60.0))
	return "%02d:%02d" % [hour, minute]


func _process(delta: float) -> void:
	if _time_source != null or time_scale <= 0.0:
		return
	# 孤立预览兼容：time_scale 表示一个游戏小时使用的真实秒数。
	time_of_day = fposmod(time_of_day + delta / maxf(0.001, time_scale), 24.0)
	_apply_time_of_day()


func bind_time_source(source: Node) -> bool:
	if source == null or not source.has_signal("time_advanced"):
		return false
	if _time_source == source:
		return true
	_time_source = source
	if not _time_source.time_advanced.is_connected(_on_world_time_advanced):
		_time_source.time_advanced.connect(_on_world_time_advanced)
	if _time_source.has_signal("solar_state_changed") and not _time_source.is_connected("solar_state_changed", _on_solar_state_changed):
		_time_source.connect("solar_state_changed", _on_solar_state_changed)
	if _time_source.has_method("get_time_snapshot"):
		_last_time_snapshot = _time_source.call("get_time_snapshot") as Dictionary
		time_of_day = float(_last_time_snapshot.get("hour_float", time_of_day))
	set_process(false)
	_apply_time_of_day()
	return true


func _bind_global_time_source() -> void:
	var source := get_node_or_null("/root/GameTimeManager")
	if source != null:
		bind_time_source(source)


func _on_world_time_advanced(_delta_game_seconds: float, snapshot: Dictionary) -> void:
	_last_time_snapshot = snapshot.duplicate(true)
	time_of_day = float(snapshot.get("hour_float", time_of_day))
	_apply_time_of_day()


func _on_solar_state_changed(solar: Dictionary) -> void:
	# 读档、恢复舱推进时间和测试跳时也必须立即同步；这些不发time_advanced。
	if _time_source != null and _time_source.has_method("get_time_snapshot"):
		_last_time_snapshot = _time_source.call("get_time_snapshot") as Dictionary
		time_of_day = float(_last_time_snapshot.get("hour_float", time_of_day))
	_apply_solar_snapshot(solar)


func _on_graphics_settings_changed(_settings: Dictionary) -> void:
	_apply_fixed_lighting()


func _apply_solar_snapshot(solar: Dictionary) -> void:
	if _sun != null:
		_sun.rotation_degrees = solar.get("rotation_degrees", Vector3(-60.0, 32.0, 0.0)) as Vector3
		_sun.light_energy = float(solar.get("energy", 0.0))
		_sun.light_color = solar.get("sun_color", SUN_COLOR) as Color
	if _environment != null:
		_environment.background_color = solar.get("background_color", BACKGROUND_COLOR) as Color
		_environment.ambient_light_color = solar.get("ambient_color", AMBIENT_COLOR) as Color
		# The sealed interior keeps atmospheric depth, without daylight on
		# surfaces or a bright exterior fog layer behind unlit actors.
		if _sun != null and _sun.sky_mode == DirectionalLight3D.SKY_MODE_SKY_ONLY:
			_environment.ambient_light_energy = 0.0
			_environment.fog_light_energy = SEALED_FOG_ENERGY
		else:
			_environment.ambient_light_energy = float(solar.get("ambient_energy", AMBIENT_ENERGY))
	if _rooftop_sky_bounce != null:
		var indirect_quality := (
			GraphicsSettingsManager.get_indirect_diffuse_quality()
			if GraphicsSettingsManager != null
			else "high"
		)
		var peak_energy := float(SKY_BOUNCE_ENERGY_BY_QUALITY.get(indirect_quality, 0.92))
		_rooftop_sky_bounce.omni_range = float(
			SKY_BOUNCE_RANGE_BY_QUALITY.get(indirect_quality, 52.0)
		)
		_rooftop_sky_bounce.light_energy = lerpf(
			0.06, peak_energy, float(solar.get("daylight_factor", 0.0))
		)
	_apply_expedition_dark_distant()
	_apply_scene_lighting_override()


func get_snapshot() -> Dictionary:
	return {
		"floor_number": _current_floor_number,
		"rooftop_daylight": _current_floor_number >= 100,
		"city_visible": _city_root != null and _city_root.visible,
		"lighting_mode": "global_fixed_environment",
		"floor_dependent_lighting": false,
		"lighting_visibility_follows_player": false,
		"simulated_window_lighting": false,
		"rooftop_sky_bounce": (
			_rooftop_sky_bounce != null and _rooftop_sky_bounce.visible
		),
		"indirect_diffuse_quality": (
			GraphicsSettingsManager.get_indirect_diffuse_quality()
			if GraphicsSettingsManager != null
			else "high"
		),
		"rooftop_sky_bounce_range": (
			_rooftop_sky_bounce.omni_range if _rooftop_sky_bounce != null else 0.0
		),
		"sun_energy": _sun.light_energy if _sun != null else 0.0,
		"sun_peak_energy": SUN_ENERGY,
		"time_source": "GameTimeManager" if _time_source != null else "isolated_preview",
		"time": _last_time_snapshot.duplicate(true),
		"sun_color": _sun.light_color if _sun != null else Color.BLACK,
		"sun_shadow_enabled": _sun != null and _sun.shadow_enabled,
		"ambient_energy": _environment.ambient_light_energy if _environment != null else 0.0,
		"ambient_color": (
			_environment.ambient_light_color if _environment != null else Color.BLACK
		),
		"fog_density": _environment.fog_density if _environment != null else 0.0,
		"volumetric_fog_density": (
			float(_environment.get("volumetric_fog_density")) if _environment != null else 0.0
		),
		"base_interior_fog_blend": _base_interior_fog_blend,
		"base_interior_fog_density": _base_interior_fog_density,
		"base_interior_volumetric_fog_density": _base_interior_volumetric_fog_density,
		"base_fog_transition_response_s": BASE_FOG_TRANSITION_RESPONSE_S,
	}


## 由 TowerDescent3D 用基地 30×30m 壳体判定驱动。immediate 仅用于出生/传送落位，
## 正常走过底层西门、底层东门或上层东门时均使用帧率无关的指数平滑。
func update_base_interior_fog(inside: bool, delta: float, immediate := false) -> void:
	var target := 1.0 if inside else 0.0
	if immediate:
		_base_interior_fog_blend = target
	else:
		var response := maxf(BASE_FOG_TRANSITION_RESPONSE_S, 0.001)
		var weight := 1.0 - exp(-maxf(delta, 0.0) / response)
		_base_interior_fog_blend = lerpf(_base_interior_fog_blend, target, weight)
		if absf(_base_interior_fog_blend - target) < 0.0001:
			_base_interior_fog_blend = target
	_apply_base_fog_density()


func _apply_base_fog_density() -> void:
	if _environment == null:
		return
	# 优先级（低 → 高）：
	#   全塔基准 / 99F 基地室内插值
	#   → 关卡级常驻覆盖（本关普通区域）
	#   → 单间房型雾档（只在该房期间）
	#   → 调试面板临时覆盖（不落盘、随场景销毁复原）
	var ordinary := _ordinary_fog_density()
	var distance_density := float(ordinary["distance"]) * _distance_fog_quality_multiplier
	var volumetric_density := float(ordinary["volumetric"])
	if _authored_volumetric_fog_override >= 0.0:
		volumetric_density = _authored_volumetric_fog_override
	_environment.fog_density = (
		_authored_distance_fog_override * _distance_fog_quality_multiplier
		if _authored_distance_fog_override >= 0.0 else distance_density
	)
	# 调试覆盖最后落地、且不乘画质倍率：面板滑条显示值必须逐字等于画面值。
	if _debug_distance_fog_override >= 0.0:
		_environment.fog_density = _debug_distance_fog_override
	if _debug_volumetric_fog_override >= 0.0:
		volumetric_density = _debug_volumetric_fog_override
	# GraphicsSettingsManager 会从该 meta 重放体积雾值；同步更新可避免切画质时闪回室外浓度。
	_environment.set_meta("presentation_volumetric_fog_density", volumetric_density)
	_environment.set("volumetric_fog_density", volumetric_density)
	_apply_scene_lighting_override()


func _sync_base_fog_debug_overrides(values: Dictionary) -> void:
	_base_interior_fog_density = clampf(
		float(values.get("debug_base_interior_fog_density", BASE_INTERIOR_FOG_DENSITY)),
		0.0,
		0.05
	)
	_base_interior_volumetric_fog_density = clampf(
		float(values.get(
			"debug_base_interior_volumetric_fog_density",
			BASE_INTERIOR_VOLUMETRIC_FOG_DENSITY
		)),
		0.0,
		0.05
	)
	_apply_base_fog_density()


func apply_performance_quality(profile: String) -> void:
	if _environment != null:
		_environment.fog_enabled = (
			profile != "low"
			and (GraphicsSettingsManager == null or GraphicsSettingsManager.is_enabled("distance_fog"))
		)
		_distance_fog_quality_multiplier = 1.0 if profile == "high" else 0.72
		_apply_base_fog_density()
	if _sun != null:
		_sun.shadow_enabled = true
		_sun.directional_shadow_max_distance = 120.0 if profile == "high" else 72.0 if profile == "balanced" else 42.0


func _unregister_sun() -> void:
	if GameplaySpatialRegistry3D != null and _sun != null:
		GameplaySpatialRegistry3D.unregister_node(_sun)


func _build_city_silhouette() -> void:
	if not legacy_city_silhouette_enabled:
		return
	_city_root = Node3D.new()
	_city_root.name = "RooftopCityBelow"
	add_child(_city_root)
	var building_mesh := BoxMesh.new()
	building_mesh.size = Vector3(1.0, 1.0, 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.025, 0.040, 0.052)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.metallic = 0.36
	material.roughness = 0.82
	material.emission_enabled = true
	material.emission = Color(0.04, 0.12, 0.17)
	material.emission_energy_multiplier = 0.22
	building_mesh.material = material
	_city_placements = build_city_layout()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = building_mesh
	multimesh.instance_count = _city_placements.size()
	for index in range(_city_placements.size()):
		var transform: Transform3D = _city_placements[index]["transform"]
		multimesh.set_instance_transform(index, transform)
	var city := MultiMeshInstance3D.new()
	city.name = "CityBuildingSilhouettes"
	city.multimesh = multimesh
	city.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.visibility_range_end = 520.0
	_city_root.add_child(city)


## 远景城市的确定性摆位（纯计算，不依赖场景树 / MultiMesh）。
##
## ⚠️ headless 下 `MultiMesh.get_instance_transform()` 恒返回零向量，所以摆位契约
## 必须读这份表（`get_city_layout()`），不能从 MultiMesh 反查。
func build_city_layout() -> Array[Dictionary]:
	var rect := TowerFloorStage3D.TOWER_SHELL_WORLD_RECT
	var center := rect.get_center()
	var half := rect.size * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = CITY_SEED
	var placements: Array[Dictionary] = []
	for ring in range(CITY_RING_COUNT):
		var gap := CITY_NEAREST_GAP_M + float(ring) * CITY_RING_SPACING_M
		var band := half + Vector2(gap, gap)
		var perimeter := 4.0 * (band.x + band.y)
		var count := maxi(4, int(round(perimeter / CITY_SLOT_SPACING_M)))
		var slot := perimeter / float(count)
		# 奇数环整体错开半格 —— 相邻两环的楼不落在同一条法线上，俯视才是交错而不是同心线。
		var phase := 0.0 if ring % 2 == 0 else slot * 0.5
		for index in range(count):
			var width := rng.randf_range(CITY_FOOTPRINT_MIN_M, CITY_FOOTPRINT_MAX_M)
			var depth := rng.randf_range(CITY_FOOTPRINT_MIN_M, CITY_FOOTPRINT_MAX_M)
			var height := rng.randf_range(CITY_HEIGHT_MIN_M, CITY_HEIGHT_MAX_M)
			# 顶面：越远的环整体越低（近高远低，俯视才有纵深），同环内再按奇偶上下交错。
			# ⚠️ 交错只许**往下**错（高的一档就是该环基高），否则最高顶面会爬到
			# CITY_TOP_BASE_Y 之上、与可玩屋面穿插。
			var top_y := (
				CITY_TOP_BASE_Y
				- float(ring) * CITY_TOP_RING_STEP_M
				- (0.0 if (index + ring) % 2 == 0 else CITY_TOP_STAGGER_M * 2.0)
			)
			var edge := _city_band_point(band, phase + float(index) * slot)
			var on_line: Vector2 = edge["point"]
			var normal: Vector2 = edge["normal"]
			# 进深沿环法线 ⇒ 楼体内表面正好落在环线上（到塔楼外墙 = gap）。
			var outward := on_line + normal * (depth * 0.5)
			var position := Vector3(
				center.x + outward.x, top_y - height * 0.5, center.y + outward.y
			)
			# 楼体局部 +Z（进深轴）朝外，与外墙件的朝向口径一致。
			var basis := Basis(Vector3.UP, atan2(normal.x, normal.y)).scaled(
				Vector3(width, height, depth)
			)
			placements.append({
				"ring": ring,
				"index": index,
				"size": Vector3(width, height, depth),
				"top_y": top_y,
				"inner_gap_m": gap,
				"transform": Transform3D(basis, position),
			})
	return placements


## 沿矩形周长走 `distance` 米，返回环线上的点（相对矩形中心）与向外的单位法线。
func _city_band_point(band: Vector2, distance: float) -> Dictionary:
	var perimeter := 4.0 * (band.x + band.y)
	var walked := fposmod(distance, perimeter)
	# 北边：z = -band.y，x 由西向东
	var run := band.x * 2.0
	if walked < run:
		return {"point": Vector2(-band.x + walked, -band.y), "normal": Vector2(0.0, -1.0)}
	walked -= run
	# 东边：x = +band.x，z 由北向南
	run = band.y * 2.0
	if walked < run:
		return {"point": Vector2(band.x, -band.y + walked), "normal": Vector2(1.0, 0.0)}
	walked -= run
	# 南边：z = +band.y，x 由东向西
	run = band.x * 2.0
	if walked < run:
		return {"point": Vector2(band.x - walked, band.y), "normal": Vector2(0.0, 1.0)}
	walked -= run
	# 西边：x = -band.x，z 由南向北
	return {"point": Vector2(-band.x, band.y - walked), "normal": Vector2(-1.0, 0.0)}


## 远景城市摆位只读访问器（headless 可读，见 build_city_layout 的说明）。
func get_city_layout() -> Array[Dictionary]:
	return _city_placements.duplicate(true)


func _build_rooftop_sky_bounce() -> void:
	# A fully enclosed scene opts out of outdoor surface lighting on its sun.
	# This unshadowed rooftop fill would pass through the roof even with the sun occluded.
	if _sun != null and _sun.sky_mode == DirectionalLight3D.SKY_MODE_SKY_ONLY:
		return
	# Compatibility 渲染器没有实时天空 GI；太阳背面的特殊楼梯墙会因此
	# 压成纯黑。单个局部光放在特殊墙顶以上，只模拟楼顶开阔
	# 天空的漫反射；太阳、环境参数和室内灯体系保持不变，楼板与墙仍
	# 会阻止它泄漏到室内。Forward+也保留这盏局部补偿，确保三档切换
	# 在屋顶立即可见；完整场景反弹仍由SDFGI负责。
	_rooftop_sky_bounce = OmniLight3D.new()
	_rooftop_sky_bounce.name = "RooftopSkyBounce"
	_rooftop_sky_bounce.position = Vector3(-34.0, 16.0, 0.0)
	_rooftop_sky_bounce.light_color = Color(0.42, 0.66, 0.82)
	_rooftop_sky_bounce.light_energy = 0.92
	_rooftop_sky_bounce.omni_range = 52.0
	_rooftop_sky_bounce.omni_attenuation = 1.35
	_rooftop_sky_bounce.shadow_enabled = false
	add_child(_rooftop_sky_bounce)
