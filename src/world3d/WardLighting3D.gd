extends RefCounted
## Presentation only. The room owns streaming and the tower owns the sun override.

const CYAN := Color("80cedd")


static func install_room(art: Node3D, size: Vector2, height: float) -> void:
	var roof := MeshInstance3D.new()
	roof.name = "WardCeiling"
	var slab := BoxMesh.new()
	slab.size = Vector3(size.x, 0.12, size.y)
	roof.mesh = slab
	roof.position.y = height + 0.06
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	art.add_child(roof)

	var doors: Array[Node3D] = []
	var fixtures: Array[Node3D] = []
	for child in art.get_children():
		if child.name.begins_with("Kit_04_"):
			doors.append(child)
		elif child.name.begins_with("Kit_21_"):
			fixtures.append(child)
		elif child is OmniLight3D:
			child.light_energy = 0.0
	var chosen: Node3D
	# Narrow transit segments stay dark. Match in wall-local space to reject corners.
	if minf(size.x, size.y) > 10.0:
		for door in doors:
			for fixture in fixtures:
				var offset := door.transform.affine_inverse() * fixture.position
				if absf(offset.z) < 0.5 and absf(offset.x) <= 5.1:
					chosen = fixture
					break
			if chosen != null:
				break
	for fixture in fixtures:
		var lamp := art.get_node_or_null("Pool_" + str(fixture.name).get_slice("_", 2)) as OmniLight3D
		var lit := fixture == chosen and lamp != null
		var visual := fixture.get_node("Visual") as MeshInstance3D
		for surface in visual.mesh.get_surface_count():
			var bulb := visual.get_active_material(surface) as StandardMaterial3D
			if bulb == null or not bulb.emission_enabled:
				continue
			var local := bulb.duplicate() as StandardMaterial3D
			local.emission_enabled = lit
			local.emission_energy_multiplier = 0.32 if lit else 0.0
			local.albedo_color = Color("ae655b") if lit else Color("303c41")
			visual.set_surface_override_material(surface, local)
		if lit:
			lamp.position.y = 2.0
			lamp.light_color = Color("ff1508")
			lamp.light_energy = 1.25
			lamp.light_specular = 0.12
			lamp.omni_range = 3.5
			lamp.omni_attenuation = 1.15


static func install_focus(player: Node3D) -> Node3D:
	var rig := Node3D.new()
	rig.name = "WardIndoorLight"
	player.add_child(rig)
	rig.top_level = true
	rig.global_position = player.global_position
	var key := SpotLight3D.new()
	rig.add_child(key)
	key.position = Vector3(4, 6, -3)
	key.look_at(rig.global_position + Vector3(0, 0, -0.55))
	key.light_color = CYAN
	key.light_energy = 3.45
	key.spot_range = 14.0
	key.spot_angle = 33.0
	key.spot_attenuation = 0.84
	key.spot_angle_attenuation = 1.6
	key.light_specular = 0.22
	key.shadow_enabled = true
	key.light_size = 0.45
	var fill := OmniLight3D.new()
	rig.add_child(fill)
	fill.position = Vector3(-4, 3, -5)
	fill.light_color = Color("93b3de")
	fill.light_energy = 0.85
	fill.omni_range = 7.0
	# Broad, shadowless indoor bounce replaces the preview's weak directional fill.
	var bounce := OmniLight3D.new()
	rig.add_child(bounce)
	bounce.position = Vector3(0, 7, 1)
	bounce.light_color = CYAN
	bounce.light_energy = 0.24
	bounce.omni_range = 19.0
	bounce.omni_attenuation = 0.65
	bounce.light_specular = 0.08
	var torch := player.get_node_or_null("PlayerFlashlight3D")
	if torch != null:
		var neutral := Color("c6d6de")
		torch.set_beam_color(neutral)
		torch.set_spill_color(neutral)
		torch.set_front_fill_color(neutral)
		torch.set_beam_energy(1.12)
		torch.set_spill_energy(0.42)
		torch.set_front_fill_energy(1.35)
	return rig
