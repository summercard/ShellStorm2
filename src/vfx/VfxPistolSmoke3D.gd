extends VfxEffectBase3D
## One draw for all shots. Store each center once, in the fixed batch's space.
## 20 shots/s × 15 m ÷ 0.36 m × 0.16 s ≈ 134 live wisps; overwrite oldest on overflow.
const SPACING_M := 0.36
const HOLD_SECONDS := 0.16
@onready var _clouds: MultiMeshInstance3D = $Clouds
var _cursor := 0


func _ready() -> void:
	# Allocate only after the scene-local MultiMesh is duplicated (also works on dummy renderer).
	_clouds.multimesh.instance_count = 256
	_clouds.multimesh.visible_instance_count = 0


func _on_activate(_origin: Vector3, _color: Color, _size: float, _context: Dictionary) -> void:
	_cursor = 0
	lifetime = HOLD_SECONDS
	_clouds.multimesh.visible_instance_count = 0
	_clouds.set_instance_shader_parameter(&"clock", 0.0)


func deposit(start: Vector3, end: Vector3, spacing_left: float) -> float:
	var distance := start.distance_to(end)
	if distance <= 0.00001:
		return spacing_left
	var forward := (end - start) / distance
	var batch := _clouds.multimesh
	while spacing_left < distance:
		var center := _clouds.to_local(start + forward * spacing_left)
		var slot := _cursor % batch.instance_count
		var seed_value := fmod(_cursor * 0.618034, 1.0)
		batch.set_instance_transform(slot, Transform3D(Basis.IDENTITY, center))
		# Deterministic visual variation; don't consume the game's spread/crit RNG.
		batch.set_instance_custom_data(slot, Color(_elapsed / HOLD_SECONDS, seed_value, fmod(_cursor * 0.3287, 1.0), 0.0))
		_cursor += 1
		spacing_left += SPACING_M
	batch.visible_instance_count = mini(_cursor, batch.instance_count)
	lifetime = _elapsed + HOLD_SECONDS
	return spacing_left - distance


func _on_tick(elapsed: float, _total: float) -> void:
	_clouds.set_instance_shader_parameter(&"clock", elapsed / HOLD_SECONDS)


func _on_lifetime_expired() -> void:
	_clouds.multimesh.visible_instance_count = 0
