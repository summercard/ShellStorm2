class_name VfxVaultBurst3D
extends "res://src/vfx/VfxEffectBase3D.gd"
## One short pressure flash, cooling fire and fading soot. No gameplay radius.
@onready var flash: MeshInstance3D = $Flash
@onready var embers: GPUParticles3D = $Embers
@onready var pulse: OmniLight3D = $Pulse
var _lit := false


func _on_activate(_point: Vector3, _color: Color, size: float, context: Dictionary) -> void:
	lifetime = 0.86 if size > 1.0 else 0.59
	flash.scale = Vector3.ONE * size
	flash.set_instance_shader_parameter(&"variation", float(context.get("variation", 0.0)))
	embers.amount_ratio = 1.0 if size > 1.0 else 0.46
	var preview := bool(context.get("prewarm", false))
	_lit = not preview and not context.get("skip_light", false)
	if not preview:
		embers.restart()
	embers.emitting = not preview
	pulse.omni_range = size * 3.2
	_on_tick(0.0, lifetime)


func _on_tick(elapsed: float, total: float) -> void:
	flash.set_instance_shader_parameter(&"burn", clampf(elapsed / total, 0.0, 1.0))
	pulse.light_energy = maxf(0.0, 1.0 - elapsed / 0.18) * 4.0 * effect_size if _lit else 0.0
	pulse.visible = pulse.light_energy > 0.0


func _on_lifetime_expired() -> void:
	embers.emitting = false
	pulse.light_energy = 0.0
	pulse.visible = false
