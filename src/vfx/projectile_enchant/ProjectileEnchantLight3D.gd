extends Node3D
## 宿主持有的独立灯对象；只管理本实例，不进入特效池。
##
## 2026-12-10：纳入 `ProjectilePool3D` 的子弹灯预算。此前这盏灯**完全不受预算管**
## （`set_enabled` 只认附魔属性，不认全局名额）⇒ 同屏附魔弹一多，光斑数就能超过预算上限，
## 而它们那一发的**主体灯名额又在空转占位**（主体灯已被 `suppress_body_light` 熄掉）。
## 现在两个维度分开：`_enabled`（附魔属性是否该亮，语义不变）与
## `_budget_active`（是否拿到全局名额），实际点亮 = 两者皆真。

## 附魔灯的灯能量真源。既有验收硬编码 1.15，改动需同步 `verify_projectile_enchant_visuals`。
const LIGHT_ENERGY := 1.15

@export var preset_key := ""
var _light: OmniLight3D
var _preset_color := Color.WHITE
var _active := true
## 附魔属性层：这一盏是否被选中（首属性才亮）。
var _enabled := true
## 性能层：这一发是否拿到全局灯预算名额。默认 true，单发场景不受影响。
var _budget_active := true


func _ready() -> void:
	_ensure_light()


func _ensure_light() -> void:
	if _light == null:
		_light = get_node("EnchantmentLight") as OmniLight3D
		# 保留宿主的位置和旋转继承，只去掉粒子尺寸及生长带来的世界缩放。
		_light.set_disable_scale(true)
		_preset_color = _light.light_color


func set_enabled(enabled: bool, color: Color) -> void:
	_ensure_light()
	_active = enabled
	_enabled = enabled
	_light.light_color = color
	_apply_state()


## 由 `ProjectilePool3D` 经宿主下发：是否让这一发真正开灯。只影响渲染，不改变附魔属性。
func set_budget_active(active: bool) -> void:
	_ensure_light()
	_budget_active = active
	_apply_state()


## 实际点亮 = 附魔属性选中 ∧ 拿到预算名额。节点可见性只跟附魔属性走，
## 这样预算裁剪不会让附件本身消失（粒子/壳体的可见性另有其开关）。
func _apply_state() -> void:
	var lit := _enabled and _budget_active
	visible = _enabled
	_light.visible = lit
	_light.light_energy = LIGHT_ENERGY if lit else 0.0


func reset() -> void:
	_ensure_light()
	set_enabled(false, _preset_color)
	_budget_active = true
	transform = Transform3D.IDENTITY


func get_light_snapshot() -> Dictionary:
	_ensure_light()
	var attachment := get_parent()
	return {
		"preset_key": preset_key,
		"scene_path": scene_file_path,
		"asset_id": String(get_meta("asset_id", "")),
		"asset_version": String(get_meta("asset_version", "")),
		"lifecycle_owner": String(get_meta("lifecycle_owner", "")),
		"color": _light.light_color, "preset_color": _preset_color,
		# `energy` 是**声明层**（附魔属性选中即 1.15，与预算解耦）；真实写入值见 `energy_rendered`。
		"energy": LIGHT_ENERGY if _enabled else 0.0,
		"energy_rendered": _light.light_energy,
		"budget_active": _budget_active,
		"range": _light.omni_range,
		"visible": visible and _light.visible,
		"visible_in_tree": _light.is_visible_in_tree() if is_inside_tree() else false,
		"active": _active, "instance_id": get_instance_id(),
		"parent_attachment": String(attachment.name) if attachment != null else "",
		"parent_attachment_instance_id": attachment.get_instance_id() if attachment != null else 0,
		"shadow_enabled": _light.shadow_enabled,
		"light_cull_mask": _light.light_cull_mask,
		"shadow_caster_mask": _light.shadow_caster_mask,
		"distance_fade_enabled": _light.distance_fade_enabled,
		"distance_fade_begin": _light.distance_fade_begin,
		"distance_fade_length": _light.distance_fade_length,
		"scale_disabled": _light.is_scale_disabled(),
		"local_transform": transform,
		"world_transform": _light.global_transform if is_inside_tree() else _light.transform,
	}
