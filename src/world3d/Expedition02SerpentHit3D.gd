extends StaticBody3D
## One collider per metre. Layer 4 blocks bullets; player also opts into this layer.
signal struck(section: int, damage: int)

var index: int

func setup(section: int, radius: float) -> void:
	index = section
	collision_layer = 4
	collision_mask = 0
	var hit := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = 2.9 if index >= 0 else 1.55
	hit.shape = cylinder
	add_child(hit)
	add_to_group("enemy_3d")
	add_to_group("damageable_3d")

func take_damage(amount: int, critical := false, _direction := Vector3.ZERO,
		_knockback := 0.0, _interrupt := true) -> void:
	if collision_layer != 0:
		struck.emit(index, roundi(amount * 1.5) if critical else amount)

func is_dead() -> bool:
	return collision_layer == 0

func notify_attacked_by(_attacker: Node3D) -> void:
	pass

func apply_slow(_factor: float, _duration: float) -> void:
	pass
