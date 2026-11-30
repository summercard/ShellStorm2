@tool
class_name RoomDoorStatus3D
extends Node3D
## Fixed, double-sided signal mounted above the moving door panel.

enum SignalState { NORMAL, READY, LOCKED }

const PALETTE_CELLS := {
	SignalState.NORMAL: Vector3(0.85, 0.35, 0.0), # R4C9 · gold
	SignalState.READY: Vector3(0.65, 0.45, 0.0), # R5C7 · green
	SignalState.LOCKED: Vector3(0.55, 0.15, 0.0), # R2C6 · red
}

@export var signal_material: ShaderMaterial
@export var halo_material: ShaderMaterial

var state := SignalState.NORMAL
var _waiting := false
var _cue_level := 0.0
var _scan_center := -2.0
var _cue_tween: Tween


func _ready() -> void:
	var lenses := $Fixture/Lenses as MeshInstance3D
	lenses.material_override = signal_material


func fit_opening(width_m: float, height_m: float) -> void:
	position.y = height_m + 0.14
	$Frame.scale.x = width_m / 2.2


func show_state(
	next_state: SignalState, discoverable: bool, waiting: bool, travel_progress := -1.0
) -> void:
	if state != next_state:
		state = next_state
		var cell: Vector3 = PALETTE_CELLS[state]
		_set_signal_parameter("palette_uv", Vector2(cell.x, cell.y))
	var scan_center := lerpf(-0.91, 0.91, travel_progress) if travel_progress >= 0.0 else -2.0
	if not is_equal_approx(_scan_center, scan_center):
		_scan_center = scan_center
		_set_signal_parameter("scan_center", scan_center)
	if waiting != _waiting:
		_waiting = waiting
		_animate_confirmation(waiting)
	var light := $DiscoveryLight as OmniLight3D
	var energy := 0.85 if waiting else 0.38
	if light.visible != discoverable:
		light.visible = discoverable
	if light.light_energy != energy:
		light.light_energy = energy


func _animate_confirmation(waiting: bool) -> void:
	if _cue_tween != null and _cue_tween.is_valid():
		_cue_tween.kill()
	_cue_tween = create_tween().set_trans(Tween.TRANS_SINE)
	if waiting:
		_cue_tween.tween_method(_set_cue_level, _cue_level, 0.47, 0.075)
		_cue_tween.tween_method(_set_cue_level, 0.47, 0.14, 0.105)
	else:
		_cue_tween.tween_method(_set_cue_level, _cue_level, 0.0, 0.10)


func _set_cue_level(level: float) -> void:
	_cue_level = level
	_set_signal_parameter("cue_level", level)


func _set_signal_parameter(parameter: StringName, value: Variant) -> void:
	signal_material.set_shader_parameter(parameter, value)
	halo_material.set_shader_parameter(parameter, value)


## Armored leaves are shared with other levels. Recolor their palette surfaces on this instance.
func apply_panel_palette(leaf: Node3D) -> void:
	var palette := signal_material.get_shader_parameter("shared_palette") as Texture2D
	var materials := {}
	for instance: MeshInstance3D in leaf.find_children("*", "MeshInstance3D", true, false):
		if instance.mesh == null:
			continue
		for surface in range(instance.mesh.get_surface_count()):
			var original := instance.get_active_material(surface) as BaseMaterial3D
			if original == null or original.albedo_texture != palette:
				continue
			var painted := materials.get(original) as BaseMaterial3D
			if painted == null:
				painted = original.duplicate() as BaseMaterial3D
				painted.uv1_scale = Vector3.ZERO
				painted.uv1_offset = Vector3(
					0.95, 0.75 if str(original.resource_name).begins_with("02_") else 0.55, 0.0
				)
				painted.emission_enabled = false
				materials[original] = painted
			instance.set_surface_override_material(surface, painted)
