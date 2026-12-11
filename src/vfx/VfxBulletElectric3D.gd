class_name VfxBulletElectric3D
extends VfxEffectBase3D

const VISUAL_SIZE_MULTIPLIER := 2.0
const PROJECTILE_LIGHT_ENERGY := 0.85
const BODY_LIGHT_ENERGY := 1.05
const PROJECTILE_LIGHT_RANGE := 2.6
const BODY_LIGHT_RANGE := 3.0
## 灯能量闪烁的更新频率（Hz）。原实现每帧写 `light_energy`，Forward+ 下会把光源
## instance 每帧标脏重传；弹幕里多盏电击弹时是纯浪费。20 Hz 对 28 rad/s 的电气抖动
## 已足够（周期约 0.22 s，20 Hz 采样 4.5 点/周期），肉眼看不出差别。
const LIGHT_PULSE_HZ := 20.0

@onready var _arcs: Array[Node3D] = [$Arc0, $Arc1, $Arc2]
@onready var _light: OmniLight3D = $ElectricLight
var _projectile := false
var _suppress_body_light := false
var _has_configuration := false
## 是否拿到全局灯预算名额（`ProjectilePool3D` 每帧按相机距离分配）。
var _light_budget_active := true
## 节流后的闪烁系数与上次写入时间戳（秒，取自 `_on_tick` 的 elapsed）。
var _light_pulse_value := 1.0
var _light_pulse_stamp := -1.0


## 这一发声明的基准灯能量（不含闪烁、不含预算）。
func _light_energy_base() -> float:
	return PROJECTILE_LIGHT_ENERGY if _projectile else BODY_LIGHT_ENERGY


## 实际允许点亮的条件：未被附魔接管 ∧ 拿到预算名额。
func _light_is_lit() -> bool:
	return not _suppress_body_light and _light_budget_active


## 由 `ProjectilePool3D` 每帧调用：是否让这一发真正开灯。
func set_light_budget(active: bool) -> void:
	if _light_budget_active == active:
		return
	_light_budget_active = active
	_ensure_light()
	if not _light_is_lit():
		_light.visible = false
		_light.light_energy = 0.0
	else:
		_light.visible = true


func _ready() -> void:
	if _has_configuration:
		_apply_light_state()


func _ensure_light() -> void:
	if _light == null:
		_light = get_node("ElectricLight") as OmniLight3D


func _apply_light_state() -> void:
	_ensure_light()
	if _light == null:
		return
	_light.visible = _light_is_lit()
	_light.light_energy = _light_energy_base() * _light_pulse_value if _light_is_lit() else 0.0


func _on_configure(context: Dictionary) -> void:
	_projectile = bool(context.get("projectile", false))
	_suppress_body_light = _projectile and bool(context.get("suppress_body_light", false))
	_has_configuration = true
	_apply_light_state()
	# A projectile owns its visual lifetime. The player's root timer owns the body effect.
	lifetime = 60.0 if _projectile else maxf(0.05, float(context.get("duration", 1.0))) + 0.10

func _on_activate(_position: Vector3, _color: Color, _size: float, _context: Dictionary) -> void:
	_light_pulse_stamp = -1.0
	_light_pulse_value = 1.0
	_on_tick(0.0, lifetime)

func _on_tick(elapsed: float, _total: float) -> void:
	var size := effect_size * VISUAL_SIZE_MULTIPLIER
	_light.position = Vector3.ZERO if _projectile else Vector3.UP * 0.73 * effect_size
	_light.omni_range = (PROJECTILE_LIGHT_RANGE if _projectile else BODY_LIGHT_RANGE) * effect_size
	# 闪烁按 20 Hz 采样（原为每帧写 energy）：见 `LIGHT_PULSE_HZ` 注释。
	# `elapsed` 在复借时归零，用 `< stamp` 判定重置，避免新一发沿用上一发的时间轴。
	if _light_pulse_stamp < 0.0 or elapsed < _light_pulse_stamp or elapsed - _light_pulse_stamp >= 1.0 / LIGHT_PULSE_HZ:
		_light_pulse_stamp = elapsed
		_light_pulse_value = 0.90 + 0.10 * sin(elapsed * 28.0)
	var lit := _light_is_lit()
	_light.visible = lit
	_light.light_energy = _light_energy_base() * _light_pulse_value if lit else 0.0
	for index in _arcs.size():
		var arc := _arcs[index]
		var pulse := 0.88 + 0.12 * sin(elapsed * 36.0 + index * 2.1)
		arc.visible = index == 0 or sin(elapsed * 25.0 + index * 2.0) > -0.45
		if _projectile:
			arc.position = Vector3.ZERO
			arc.rotation = Vector3(0.0, 0.0, elapsed * 12.0 + index * 1.8)
			arc.scale = Vector3.ONE * size * pulse
		else:
			var angle := elapsed * 7.0 + TAU * float(index) / 3.0
			arc.position = Vector3(sin(angle) * 0.43 * size, 0.73 * effect_size, cos(angle) * 0.43 * size)
			arc.rotation = Vector3(1.22 + 0.13 * sin(angle * 2.0), angle, 0.15)
			arc.scale = Vector3(2.4, 2.4, 2.9) * size * pulse

func deactivate() -> void:
	# Keep this child allocated for the next projectile-pool checkout.
	_active = false
	_on_lifetime_expired()
	hide()
	set_process(false)

func _on_lifetime_expired() -> void:
	_ensure_light()
	_suppress_body_light = false
	_light_budget_active = true
	_light_pulse_stamp = -1.0
	_light_pulse_value = 1.0
	_light.light_energy = 0.0
	_light.visible = false

## `light_energy` / `light_visible` 报**声明层**（不含预算），真实写入引擎的值见
## `light_energy_rendered` / `light_rendered_visible`。
func get_presentation_snapshot() -> Dictionary:
	_ensure_light()
	return {
		"asset_id": get_meta("asset_id", ""),
		"asset_version": get_meta("asset_version", "v001"),
		"light_name": String(_light.name),
		"light_tint": _light.light_color,
		"light_energy": 0.0 if _suppress_body_light else _light_energy_base(),
		"light_energy_rendered": _light.light_energy,
		"light_range": _light.omni_range,
		"light_visible": not _suppress_body_light,
		"light_rendered_visible": _light.visible,
		"light_budget_active": _light_budget_active,
		"light_shadows": _light.shadow_enabled,
		"suppress_body_light": _suppress_body_light,
	}


func activate(world_position: Vector3, color: Color, size: float, context: Dictionary = {}) -> void:
	set_process(true)
	super.activate(world_position, color, size, context)
