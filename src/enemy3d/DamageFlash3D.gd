extends RefCounted
## Per-target flash shared by the platform weak points and enemy avatars.

const DURATION := 0.12
const PARAMETER := &"hit_flash"
const OVERLAY_SHADER := preload("res://src/enemy3d/damage_flash_overlay.gdshader")

static var _overlay: ShaderMaterial
var remaining := 0.0
var _uses_overlay := false
# A mesh can be freed before the flash ends. Resolve IDs at the point of use.
var _mesh_overlays: Dictionary[int, Material] = {}


func start(meshes: Array[Node], use_overlay := false) -> void:
	if remaining <= 0.0:
		_uses_overlay = use_overlay
		if use_overlay and _overlay == null:
			_overlay = ShaderMaterial.new()
			_overlay.shader = OVERLAY_SHADER
		for candidate: Variant in meshes:
			if not is_instance_valid(candidate) or not candidate is MeshInstance3D:
				continue
			var mesh := candidate as MeshInstance3D
			var mesh_id := mesh.get_instance_id()
			if _mesh_overlays.has(mesh_id):
				continue
			_mesh_overlays[mesh_id] = mesh.material_overlay if use_overlay else null
			if use_overlay:
				mesh.material_overlay = _overlay
	remaining = DURATION
	_apply(1.0)


func tick(delta: float) -> void:
	if remaining <= 0.0:
		return
	remaining = maxf(0.0, remaining - delta)
	if remaining == 0.0:
		clear()
	else:
		_apply(remaining / DURATION)


func clear() -> void:
	remaining = 0.0
	for mesh_id in _mesh_overlays:
		var mesh := instance_from_id(mesh_id) as MeshInstance3D
		if mesh == null:
			continue
		mesh.set_instance_shader_parameter(PARAMETER, 0.0)
		if _uses_overlay and mesh.material_overlay == _overlay:
			mesh.material_overlay = _mesh_overlays[mesh_id]
	_mesh_overlays.clear()
	_uses_overlay = false


func _apply(strength: float) -> void:
	for mesh_id in _mesh_overlays:
		var mesh := instance_from_id(mesh_id) as MeshInstance3D
		if mesh != null:
			mesh.set_instance_shader_parameter(PARAMETER, strength)
