extends Node3D
## World-space powder. No PhysicsBody or gameplay RNG.
var wakes: Array[CPUParticles3D] = []
var ash: CPUParticles3D
var previous := Vector3.ZERO
var rng := RandomNumberGenerator.new()

func setup(ward: Node3D, lower: Node3D) -> void:
	rng.seed = 98217
	for i in 12:
		wakes.append(_emitter(false))
	ash = _emitter(true)
	ash.name = "CeilingDust"
	for axis in 2:
		for line in range(3 if axis==0 else 4):
			var spots: Array[Vector3] = []
			for j in range(23 if axis==0 else 15):
				var along := j*3.0+rng.randf_range(-1,1)
				var across := line*23.0 + rng.randf_range(1.5,2.12)*(-1 if j%2 else 1)
				spots.append(Vector3(across,0,along) if axis==0 else Vector3(along,0,across))
			_rubble(ward,spots)
	var floor_spots: Array[Vector3] = []
	for i in 27:
		floor_spots.append(Vector3(14+rng.randf_range(2,4.25)*(-1 if i%2 else 1),0,i*1.55))
	_rubble(lower,floor_spots)

func dress_bay(bay: Node3D) -> void:
	_rubble(bay,[Vector3(-4,0,rng.randf_range(-1,1)),Vector3(4,0,rng.randf_range(-1,1))])

func _rubble(root: Node3D, spots: Array[Vector3]) -> void:
	var rubble := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	var chip := PrismMesh.new()
	chip.left_to_right = .31
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = .96
	chip.material = material
	batch.mesh = chip
	batch.instance_count = spots.size()*11
	for i in batch.instance_count:
		var b := Basis(Vector3.UP,rng.randf()*TAU)
		var size := rng.randf_range(.08,.48) if i%11<3 else rng.randf_range(.03,.16)
		var at := spots[floori(i/11.0)] + Vector3(rng.randf_range(-.53,.53),.043+size*.18,rng.randf_range(-.69,.69))
		batch.set_instance_transform(i,Transform3D(b.scaled_local(Vector3(size,size*.36,size*.77)),at))
		batch.set_instance_color(i,Color("b5aea0") if i%3 else Color("535459"))
	rubble.multimesh = batch
	rubble.name = "LooseConcrete"
	root.add_child(rubble)

func _emitter(falling: bool) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.emitting = false
	emitter.local_coords = false
	emitter.amount = 340 if falling else 14
	emitter.lifetime = 3.3 if falling else 1.1
	emitter.direction = Vector3.DOWN if falling else Vector3.UP
	emitter.spread = 14 if falling else 65
	emitter.initial_velocity_min = 1.4 if falling else .46
	emitter.initial_velocity_max = 2.4 if falling else 1.2
	emitter.gravity = Vector3(.15,-.55 if falling else -.22,.12)
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = Vector3(7,.8,7) if falling else Vector3(.25,.06,.43)
	emitter.scale_amount_min = .019 if falling else .75
	emitter.scale_amount_max = .061 if falling else 2.85
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.TRANSPARENT,Color(1,1,1,.63 if falling else .245),Color.TRANSPARENT])
	ramp.offsets = PackedFloat32Array([0,.19,1])
	emitter.color_ramp = ramp
	var tex := GradientTexture2D.new()
	tex.gradient = Gradient.new()
	tex.gradient.colors = PackedColorArray([Color("c6bfb3"),Color("978d7e00")])
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(.5,.5)
	tex.fill_to = Vector2(1,.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	var quad := QuadMesh.new()
	quad.material = mat
	emitter.mesh = quad
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	return emitter

func track(points: PackedVector3Array, foot: Vector3, visible_snake: bool, riding: bool) -> void:
	ash.position = foot + Vector3(0,6.1,-4 if riding else 0)
	ash.emitting = true
	var moving := visible_snake and (riding or previous.distance_squared_to(points[0])>.00001)
	previous = points[0]
	for i in wakes.size():
		var n := 1 + floori(i*.5)*(3 if riding else 5)
		var lateral := (points[n+1]-points[n-1]).cross(Vector3.UP).normalized()
		var emitter := wakes[i]
		emitter.position = points[n]+Vector3.DOWN*.98 + lateral*(1 if i%2 else -1)*(3.44 if riding else 2.850)
		emitter.emitting = moving and (riding or emitter.position.distance_to(foot)<15)
