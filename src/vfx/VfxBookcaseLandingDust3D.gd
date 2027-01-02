class_name VfxBookcaseLandingDust3D
extends "res://src/vfx/VfxEffectBase3D.gd"
## Three authored puffs, one short burst. No collision, light, or secondary particles.
var _materials: Array[StandardMaterial3D] = []
var _origins: Array = []
var _landing := false
var _smoke := false
const WISP := preload("res://assets/art/vfx/combat_3d/landing_wisp.gdshader")
static var _wisp: ShaderMaterial

func _ready() -> void:
	for index in 3:
		var puff := get_node("Puff%d" % index) as MeshInstance3D
		var material := puff.get_active_material(0).duplicate() as StandardMaterial3D
		puff.material_override = material
		_materials.append(material)

func _on_activate(_pos: Vector3, _color: Color, _size: float, context: Dictionary) -> void:
	_landing = context.get("combat_landing", false)
	_smoke = context.get("rising_smoke", false)
	lifetime = 1.15 if _smoke else (0.32 if _landing else 0.7)
	_origins = context.get("puff_offsets",[Vector3(-0.8,0,0),Vector3(0.8,0,0),Vector3(0,0,0.8)])
	rotation = Vector3.ZERO
	global_basis = Basis.IDENTITY
	if _landing:
		var forward: Vector3 = context.get("forward", Vector3.BACK)
		rotation.y = atan2(forward.x, forward.z)
		if _wisp == null:
			_wisp = ShaderMaterial.new()
			_wisp.shader = WISP
			_wisp.render_priority = -2
	for index in 3:
		var puff := get_node("Puff%d" % index) as MeshInstance3D
		puff.material_override = _wisp if _landing else _materials[index]
		_materials[index].albedo_color = _color if _smoke else Color(0.55, 0.47, 0.36, 0)
		puff.rotation.y = [-PI * 0.5, PI * 0.5, 0.0][index] if _landing else 0.0
	_on_tick(0,lifetime)

func _on_tick(elapsed: float, total: float) -> void:
	var progress := clampf(elapsed / total,0,1)
	for index in 3:
		var puff := get_node("Puff%d" % index) as MeshInstance3D
		var spread := (index-1)*0.5
		if _smoke:
			var lift := progress * (1.35 + index * 0.24)
			puff.position = (_origins[index] as Vector3) + Vector3(spread * progress * 0.48, lift, progress * 0.18)
			puff.scale = Vector3(1.0, 1.16, 0.93) * (0.22 + sqrt(progress) * 0.91) * effect_size
			_materials[index].albedo_color.a = smoothstep(0.0, 0.12, progress) * pow(1.0 - progress, 1.4) * 0.73
			continue
		if _landing:
			var ray: Vector3 = _origins[index]
			var spread_t := ease(progress, 0.34)
			puff.position = (ray * (0.64 + 1.38 * spread_t) + Vector3.UP * (0.08 + progress * 0.22)) * effect_size
			puff.scale = Vector3(1.65, 0.12, 0.92) * (0.67 + spread_t * 0.63) * effect_size
			puff.set_instance_shader_parameter(&"travel", progress)
			continue
		puff.position = (_origins[index] as Vector3) + Vector3(spread*progress*0.25,0.18+progress*0.45,0)*effect_size
		puff.scale = Vector3(1,0.65,0.9)*(0.3+progress*0.65)*effect_size
		_materials[index].albedo_color.a = sin(clampf(progress*3.0,0,1)*PI*0.5)*(1-progress)*0.45

func _on_lifetime_expired() -> void:
	for material in _materials:material.albedo_color.a = 0.0
