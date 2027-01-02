extends Node3D
## Disposable physics for one ReactiveProp3D. No damage rules or room state.
signal contact(role: String, collider: Node, point: Vector3, motion: Vector3)

class Piece extends RigidBody3D:
	var role: String
	var previous := Vector3.ZERO
	var spin := Vector3.ZERO
	var last_support := -1.0
	var touches: Array[Dictionary] = []

	func _integrate_forces(world: PhysicsDirectBodyState3D) -> void:
		touches.clear()
		for index in world.get_contact_count():
			var target := world.get_contact_collider_object(index) as Node
			if target == null:
				continue
			var point := world.get_contact_local_position(index)
			var velocity := previous + spin.cross(point - world.transform.origin)
			touches.append({"body": target, "point": point, "motion": velocity})
		previous = world.linear_velocity
		spin = world.angular_velocity


var settled := false
var _age := 0.0
var _pieces: Dictionary = {}
var _joints: Array[Joint3D] = []
var _quiet := 0.0
var _supported := false
var _support_time := 0.0
var _rest_poses: Dictionary = {}


func release(parts: Array[Dictionary], base: StaticBody3D, hit: Vector3, direction: Vector3,
		rng: RandomNumberGenerator, saved: Dictionary) -> void:
	settled = saved.get("settled", false)
	_age = saved.get("age", 0.0)
	var parent := base as PhysicsBody3D
	var tip := 0.0
	for index in parts.size():
		var part := parts[index]
		var visual := MeshInstance3D.new()
		visual.mesh = part.mesh
		visual.name = "Mesh"
		if part.role == "base":
			visual.position = part.center
			add_child(visual)
			continue
		var key := str(index)
		if not saved.is_empty() and not saved.poses.has(key):
			visual.free() # consumed cargo, never spawn again
			continue
		var body := Piece.new()
		body.role = part.role
		body.name = "%s_%02d" % [body.role, index]
		body.add_child(visual)
		body.position = part.center
		body.continuous_cd = true
		body.collision_layer = 0
		body.collision_mask = 5 if body.role in ["cargo", "upper_arm", "forearm", "claw"] else 1
		body.max_contacts_reported = 8
		body.angular_damp = 0.54
		if body.role == "shard":
			# Heavier tray end and a rough folded lip prevent long
			# edge-balanced rocking after the first ground strike.
			body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
			body.center_of_mass = Vector3.DOWN * part.size.y * 0.13
			body.physics_material_override = PhysicsMaterial.new()
			body.physics_material_override.rough = true
		var shape := CollisionShape3D.new()
		# Enclosures and trays rest on broad flat faces. Use convex hulls
		# only for the irregular articulated links.
		if body.role in ["claw", "upper_arm", "forearm"]:
			shape.shape = visual.mesh.create_convex_shape(true, true)
		else:
			var box := BoxShape3D.new()
			box.size = part.size
			shape.shape = box
		body.add_child(shape)
		add_child(body)
		_pieces[key] = body
		if body.role == "frame":
			tip = _choose_side(base, direction, rng)
		if saved.is_empty():
			_launch(body, part, hit, direction, tip, rng)
		else:
			_restore(body, saved.poses[key])
		body.previous = body.linear_velocity
		body.spin = body.angular_velocity
		if body.role in ["upper_arm", "forearm", "claw"]:
			body.mass = {"upper_arm": 6.0, "forearm": 4.0, "claw": 3.0}[body.role]
			if not settled:
				# A free shoulder allows a lateral swing. Elbow and wrist use
				# the real Z axles. Rebuild anchors in the current link pose.
				var joint: Joint3D = PinJoint3D.new() if parent == base else HingeJoint3D.new()
				add_child(joint)
				joint.global_transform = Transform3D(body.global_basis.orthonormalized(),
					body.to_global(part.pivot - part.center))
				joint.node_a = joint.get_path_to(parent)
				joint.node_b = joint.get_path_to(body)
				_joints.append(joint)
			parent = body
	if settled:
		_freeze()


func _choose_side(base: StaticBody3D, direction: Vector3, rng: RandomNumberGenerator) -> float:
	var forward := global_basis.z.normalized()
	var sign_z := 1.0 if direction.dot(forward) + rng.randf_range(-0.55, 0.55) >= 0 else -1.0
	var best_clearance := -1.0
	var best := sign_z
	for side: float in [sign_z, -sign_z]:
		var free := 3.3
		for x: float in [-1.5, 0.0, 1.5]:
			var start := to_global(Vector3(x, 0.85, 0))
			var ray := PhysicsRayQueryParameters3D.create(start, start + forward * side * 3.3, 1, [base.get_rid()])
			var result := get_world_3d().direct_space_state.intersect_ray(ray)
			if not result.is_empty():
				free = minf(free, start.distance_to(result.position))
		if free > best_clearance:
			best_clearance = free
			best = side
	return best


func _launch(body: Piece, part: Dictionary, hit: Vector3, direction: Vector3, tip: float,
		rng: RandomNumberGenerator) -> void:
	var axes := global_basis.orthonormalized()
	var spread := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	var lever: Vector3 = part.center - hit
	var outward := (axes * Vector3(lever.x, 0.0, lever.z)).normalized()
	body.angular_velocity = spread.normalized() * rng.randf_range(4.0, 8.0)
	match body.role:
		"frame":
			body.mass = 14.0
			body.linear_velocity = axes.z * tip * rng.randf_range(2.3, 3.4)
			body.angular_velocity = axes.x * tip * rng.randf_range(1.75, 2.3) + Vector3.UP * (spread.z * 0.3 + hit.x * 0.12)
		"cargo":
			# Support is gone. Scatter out of the open faces, with speed
			# varying by shelf height, incident direction and lever arm.
			var exit_side := tip if spread.y >= -0.35 else -tip
			body.linear_velocity = axes.z * exit_side * rng.randf_range(1.7, 4.3) + axes.x * spread.x * 2.0
			body.linear_velocity += Vector3.UP * rng.randf_range(0.2, 1.45) + outward * 0.8 + direction * 0.45
		"upper_arm", "forearm", "claw":
			body.angular_velocity = axes.z * rng.randf_range(0.3, 1.45)
			body.linear_velocity = -axes.x * rng.randf_range(0.4, 1.9) + axes.z * spread.z * 1.7 + direction * 1.3
		_:
			body.linear_velocity = outward * rng.randf_range(1.25, 3.45) + direction * 0.85 + spread
			body.linear_velocity.y = rng.randf_range(7.6, 10.1)


func settle(delta: float) -> bool:
	if settled:
		return true
	_age += delta
	var still := true
	var resting := true
	var arm_support := false
	var all_supported := true
	for key in _pieces.keys():
		var body: Piece = _pieces[key]
		# A solver-confirmed contact at <1mm/s and <0.001rad/s is at rest.
		# Unsupported links and slowly rocking hulls need the quiet window.
		if not body.sleeping and (body.touches.is_empty() or body.linear_velocity.length_squared() > 0.000001 or body.angular_velocity.length_squared() > 0.000001):
			resting = false
		if not body.sleeping and (body.linear_velocity.length_squared() > 0.005 or body.angular_velocity.length_squared() > 0.01):
			still = false
		# A fall into the shaft has no invented floor hit or explosion.
		if body.position.y < -16.0:
			_pieces.erase(key)
			body.queue_free()
			continue
		for touch in body.touches:
			if not is_instance_valid(touch.body):
				continue
			# Sheet metal loses energy quickly once it hits a solid support.
			# Leave ascent, spin and free fall alone. Otherwise the narrow
			# bevels of the server trays can rock for several seconds.
			if touch.body is StaticBody3D and not touch.body is EnemyHitVolume3D and touch.point.y < body.global_position.y:
				body.last_support = _age
				if body.role in ["upper", "shard"] and body.linear_velocity.y <= 0.0:
					body.angular_damp = 3.2
					body.linear_damp = 2.4
				if body.role in ["claw", "forearm"]:
					arm_support = true
			if touch.body is CharacterBody3D or touch.body is EnemyHitVolume3D:
				# An actor must never become a permanent support for a frozen wreck.
				body.add_collision_exception_with(touch.body)
			if body.role == "cargo":
				_pieces.erase(key)
				body.queue_free()
			contact.emit(body.role, touch.body, touch.point, touch.motion)
			if body.role == "cargo":
				break
		body.touches.clear()
		if not body.sleeping and _age - body.last_support > 0.05:
			all_supported = false
	if not still:
		_quiet = 0.0
	else:
		_quiet += delta
	# The solver can report alternating velocities as a lid rocks on a seam.
	# Keep a rolling support check for every loose part. A joint chain needs
	# a supported distal link, since its shoulder is anchored to the base.
	var articulated := not _joints.is_empty()
	var braced := _at_rest(arm_support if articulated else all_supported, delta, articulated)
	if (resting or _quiet >= 0.28 or braced) and _age > 0.4:
		_freeze()
	return settled


func _at_rest(support: bool, delta: float, articulated: bool) -> bool:
	if articulated and support and not _supported:
		_supported = true
		for link: Piece in _pieces.values():
			link.angular_damp = 2.7
			link.linear_damp = 1.4
	if not support:
		_support_time = 0.0
		_rest_poses.clear()
		return false
	for key in _pieces:
		var link: Piece = _pieces[key]
		var previous: Transform3D = _rest_poses.get(key, link.transform)
		var displacement := previous.origin.distance_to(link.position)
		var turn := previous.basis.get_rotation_quaternion().angle_to(link.quaternion)
		if displacement > (0.025 if articulated else 0.012) or turn > (0.035 if articulated else 0.05):
			_support_time = 0.0
			_rest_poses.clear()
			return false
		_rest_poses[key] = previous
	_support_time += delta
	return _support_time > (0.48 if articulated else 0.60)


func _freeze() -> void:
	settled = true
	for joint in _joints:
		joint.queue_free()
	_joints.clear()
	for body: Piece in _pieces.values():
		body.freeze = true
		body.max_contacts_reported = 0
		body.collision_mask = 0
		# Retain ballistic silhouettes of the fallen rack/arm. No new
		# walking blockers extending into a doorway, no loose shard colliders.
		body.collision_layer = 4 if body.role in ["frame", "upper_arm", "forearm", "claw"] else 0


func snapshot() -> Dictionary:
	var poses := {}
	for key in _pieces:
		var body: Piece = _pieces[key]
		var q := body.quaternion
		var p := body.position
		var v := body.linear_velocity
		var w := body.angular_velocity
		poses[key] = [p.x, p.y, p.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z, w.x, w.y, w.z]
	return {"age": _age, "settled": settled, "poses": poses}


func _restore(body: Piece, values: Array) -> void:
	body.position = Vector3(values[0], values[1], values[2])
	body.quaternion = Quaternion(values[3], values[4], values[5], values[6]).normalized()
	body.linear_velocity = Vector3(values[7], values[8], values[9])
	body.angular_velocity = Vector3(values[10], values[11], values[12])
