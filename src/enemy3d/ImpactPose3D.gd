extends SkeletonModifier3D
## Applied after the imported clip. Skeleton3D restores the sampled pose after skinning.
## Only mounted on normal rigs. Boss/elite hit volumes must never read this overlay.
var _hip := -1
var _spine := -1
var _head := -1
var _direction := Vector3.ZERO
var _time := 0.0
var _span := 0.0
var _weight := 0
var _fall := 0.0

func _ready() -> void:
	var rig := get_skeleton()
	_hip = _joint(rig, "Hip", "Hips")
	_spine = _joint(rig, "Spine02", "Spine2")
	_head = _joint(rig, "Head", "Head")

# The police rig is imported with Mixamo prefixes.
func _joint(rig: Skeleton3D, key: String, suffix: String) -> int:
	var exact := rig.find_bone(key)
	if exact >= 0:
		return exact
	for i in rig.get_bone_count():
		if rig.get_bone_name(i).ends_with(suffix):
			return i
	return -1

func reset() -> void:
	active = false
	_time = 0.0
	_span = 0.0
	_fall = 0.0

func impulse(direction: Vector3, weight: int) -> void:
	# A burst can upgrade a light recoil, but cannot hold the pose at frame zero.
	if _time < _span * 0.6 and weight <= _weight:
		return
	_direction = direction.normalized()
	_weight = weight
	_time = 0.0
	_span = [0.135, 0.19, 0.32][weight]
	_fall = 0.0
	active = true

func advance(delta: float) -> void:
	_time += delta
	if _time >= _span and _fall == 0.0:
		active = false

func collapse(forward: Vector3, progress: float) -> void:
	_direction = forward.normalized()
	_span = 0.0
	# First contact at 82%, one damped rebound before the existing blast.
	_fall = smoothstep(0.38, 0.82, progress)
	_fall -= 0.085 * sin(PI * clampf((progress - 0.82) / 0.15, 0.0, 1.0))
	active = _fall > 0.0

func _process_modification() -> void:
	var rig := get_skeleton()
	var axis := rig.global_basis.orthonormalized().inverse() * Vector3.UP.cross(_direction)
	if axis.length_squared() < 0.0001:
		return
	axis = axis.normalized()
	if _fall > 0.0 and _hip >= 0:
		var hip := rig.get_bone_global_pose(_hip)
		# The heavy rig starts on all fours. Pitch into the palms, then
		# compress in world up about the measured front contact of its skin.
		var tilt := 0.4 * _fall
		var settle := 1.0 - 0.44 * _fall
		var basis_world := rig.global_basis.orthonormalized()
		var squash := Basis.from_scale(Vector3(1.0, settle, 1.0))
		hip.basis = basis_world.transposed() * squash * basis_world * Basis(axis, tilt) * hip.basis
		var lift := (0.856 * sin(tilt) + 0.599 * cos(tilt)) * settle - 0.599
		var gain := rig.global_basis.y.length() / (3.936738 * 0.70)
		hip.origin += rig.global_basis.inverse() * (_direction * (0.48 * _fall) + Vector3.UP * lift) * gain
		rig.set_bone_global_pose(_hip, hip)
	elif _span > 0.0:
		var t := clampf(_time / _span, 0.0, 1.0)
		var peak: float = [0.115, 0.075, 0.245][_weight]
		var kick := peak * sin(t * TAU) * (1.0 - t) * 1.48
		if _spine >= 0:
			# Brief take-up at the chest, with a smaller return past rest.
			# Keep the planted hips and the gameplay body's transform untouched.
			var spine := rig.get_bone_global_pose(_spine)
			spine.origin += rig.global_basis.inverse() * (_direction * 0.48 - Vector3.UP * 0.31) * kick
			spine.basis = Basis(axis, kick) * spine.basis
			rig.set_bone_global_pose(_spine, spine)
		_bend(rig, _head, axis, kick * 0.45)

func _bend(rig: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0:
		return
	var pose := rig.get_bone_global_pose(bone)
	pose.basis = Basis(axis, angle) * pose.basis
	rig.set_bone_global_pose(bone, pose)
