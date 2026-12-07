extends Node3D
## Cosmetic channels sampled by the Blender-authored AnimationLibrary.
## Each instance owns its material; this adapter has no gameplay/state authority.

## 面罩玻璃罩反光层。独立于表情材质：表情切换与开场影片都会整份替换
## `ExpressionPixels.material_override`，写进材质里的反光会跟着消失；
## 罩层是盖在屏幕前面的第二个网格，只吃法线与视角，所以始终在。
const GLASS_SHADER: Shader = preload("res://assets/shaders/mask_glass_reflection.gdshader")
const GLASS_NODE_NAME := "MaskGlassReflection"

## 反光强度。0 = 纯发光屏，1 = 重玻璃。默认值见设计页 §2.4。
var glass_reflection_strength := 0.32:
	set(value):
		glass_reflection_strength = clampf(value, 0.0, 1.0)
		if _glass_material != null:
			_glass_material.set_shader_parameter("strength", glass_reflection_strength)

var blink_amount := 0.0:
	set(value):
		blink_amount = clampf(value, 0.0, 1.0)
		var pixels := get_node_or_null("Visual/ExpressionPixels") as MeshInstance3D
		if pixels != null:
			pixels.set_blend_shape_value(0, blink_amount if _blink_enabled else 0.0)

var pixel_brightness := 1.0:
	set(value):
		pixel_brightness = clampf(value, 0.0, 1.0)
		if _pixel_material != null:
			_pixel_material.emission_energy_multiplier = _full_emission * pixel_brightness * cinematic_screen_power

## 独立于动画库的叙事电源；熄屏时也隐藏有颜色的像素几何。
var cinematic_screen_power := 1.0:
	set(value):
		cinematic_screen_power = clampf(value, 0.0, 1.0)
		var pixels := get_node_or_null("Visual/ExpressionPixels") as MeshInstance3D
		if pixels != null:
			pixels.visible = cinematic_screen_power > 0.001
		if _glass != null:
			_glass.visible = cinematic_screen_power > 0.001
		pixel_brightness = pixel_brightness

var _pixel_material: StandardMaterial3D
var _full_emission := 1.0
var _blink_enabled := true
var current_expression := "neutral"
var _system: Node
var _mesh_cache: Dictionary = {}
var _glass: MeshInstance3D = null
var _glass_material: ShaderMaterial = null
var _glass_clock := 0.0

func _ready() -> void:
	var pixels := get_node("Visual/ExpressionPixels") as MeshInstance3D
	_pixel_material = pixels.get_active_material(0).duplicate() as StandardMaterial3D
	_full_emission = _pixel_material.emission_energy_multiplier
	pixels.material_override = _pixel_material
	blink_amount = blink_amount
	pixel_brightness = pixel_brightness
	_sync_glass_overlay()

func _process(delta: float) -> void:
	if _glass == null or _glass_material == null:
		return
	# 反光只影响观感，节点不可见时不必推进时钟。
	if not _glass.is_visible_in_tree():
		return
	_glass_clock += delta
	_glass_material.set_shader_parameter("clock", _glass_clock)

## 建/同步反光罩。表情切换会换网格，罩层必须跟着换同一份 mesh。
func _sync_glass_overlay() -> void:
	var pixels := get_node_or_null("Visual/ExpressionPixels") as MeshInstance3D
	if pixels == null:
		return
	if _glass == null or not is_instance_valid(_glass):
		var parent := pixels.get_parent()
		if parent == null:
			return
		_glass = MeshInstance3D.new()
		_glass.name = GLASS_NODE_NAME
		_glass_material = ShaderMaterial.new()
		_glass_material.shader = GLASS_SHADER
		_glass_material.set_shader_parameter("strength", glass_reflection_strength)
		_glass.material_override = _glass_material
		_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 外扩只有 1.5 mm，留一点余量免得被视锥剔除。
		_glass.extra_cull_margin = 0.05
		parent.add_child(_glass)
		# 罩层必须是最后渲染的兄弟节点，否则会被之后加入的表现层压住。
		parent.move_child(_glass, parent.get_child_count() - 1)
	_glass.mesh = pixels.mesh
	_glass.transform = pixels.transform
	_glass.skeleton = pixels.skeleton
	_glass.skin = pixels.skin
	_glass.layers = pixels.layers
	_glass.visible = pixels.visible


func bind_expression_system(system: Node) -> void:
	if is_instance_valid(_system) and _system.is_connected("expression_changed", apply_expression):
		_system.disconnect("expression_changed", apply_expression)
	_system = system
	_system.connect("expression_changed", apply_expression)
	apply_expression(str(_system.call("get_snapshot")["expression_id"]))

func apply_expression(expression_id: String) -> bool:
	var definition := CharacterExpressionCatalog.get_definition(expression_id)
	if definition.is_empty():
		return false
	if not _mesh_cache.has(expression_id):
		var visual := (definition["scene"] as PackedScene).instantiate()
		var meshes := visual.find_children("*", "MeshInstance3D", true, false)
		if meshes.size() != 1:
			visual.free()
			return false
		_mesh_cache[expression_id] = (meshes[0] as MeshInstance3D).mesh
		visual.free()
	var mesh := _mesh_cache[expression_id] as Mesh
	var material := mesh.surface_get_material(0) as StandardMaterial3D
	if material == null or mesh.get_blend_shape_count() != 1:
		return false
	var pixels := get_node("Visual/ExpressionPixels") as MeshInstance3D
	pixels.mesh = mesh
	_pixel_material = material.duplicate() as StandardMaterial3D
	_full_emission = _pixel_material.emission_energy_multiplier
	pixels.material_override = _pixel_material
	_blink_enabled = bool(definition["blink_enabled"])
	current_expression = expression_id
	blink_amount = blink_amount
	pixel_brightness = pixel_brightness
	_sync_glass_overlay()
	return true
