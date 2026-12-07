extends Node

var failures: Array[String] = []

func _ready() -> void:
	var tower = load("res://scenes/TowerDescent3D.tscn").instantiate()
	tower.test_mode = true
	tower.run_seed_override = 990099
	add_child(tower)
	await get_tree().process_frame
	await get_tree().physics_frame
	var facility = tower.get("_room_by_id").get("facility")
	if "--preview" in OS.get_cmdline_user_args():
		await screenshot(tower,facility)
		tower.queue_free()
		await get_tree().process_frame
		get_tree().quit()
		return
	var player = load("res://scenes/Player3D.tscn").instantiate()
	player.start_with_weapon = false
	add_child(player)
	player.global_position = facility.global_position + Vector3(-13.8, .1, -6.4)
	for frame in range(30): await get_tree().physics_frame
	# The old x=-4.0 waypoint leaves only 0.15 m to the cabinet face. Keep it
	# as a blocking sentinel, not as a required walkable goal for the capsule.
	var cabinet := facility.find_child("45_MEDICAL模块收纳箱_资产包", true, false) as Node3D
	var query := PhysicsRayQueryParameters3D.create(
		facility.to_global(Vector3(-4.0, 6.60, -13.8)),
		facility.to_global(Vector3(-3.65, 6.60, -13.8)), 1)
	var hit: Dictionary = facility.get_world_3d().direct_space_state.intersect_ray(query)
	var blocker := hit.get("collider") as Node
	if cabinet == null or blocker == null or not cabinet.is_ancestor_of(blocker):
		failures.append("Loft cabinet no longer blocks its own occupied footprint: %s" % hit)
	var landing := Vector3(-13.8, 3.045, -13.8)
	var upper_flight := Vector3(-6.5, 6.09, -13.8)
	var upper_exit := Vector3(-4.35, 6.09, -13.8)
	for point in [landing, upper_flight, upper_exit]:
		await travel(player, facility.to_global(point))
	player.set_test_move_direction(Vector3.ZERO)
	await screenshot(tower,facility)
	for point in [upper_flight, landing, Vector3(-13.8, 0.05, -5.55)]:
		await travel(player, facility.to_global(point))
	if not player.is_on_floor():
		failures.append("The real player must be grounded at the exit of the lower flight")
	check_materials(facility)
	player.queue_free()
	tower.queue_free()
	await get_tree().process_frame
	if failures.is_empty():
		print("BASE99_STAIR_WALKABLE_V021_OK: real Player3D ascends and descends both flights in formal base; emissive uses multiply")
	else:
		for message in failures: push_error(message)
	get_tree().quit(0 if failures.is_empty() else 1)

func travel(player, target: Vector3) -> void:
	for frame in range(420):
		var delta: Vector3 = target-player.global_position
		var height_error := absf(delta.y)
		delta.y = 0.0
		if delta.length() < .15 and height_error <= .30:
			player.set_test_move_direction(Vector3.ZERO)
			await get_tree().physics_frame
			return
		player.set_test_move_direction(delta.normalized())
		await get_tree().physics_frame
	failures.append("Cannot reach %s; stopped at %s" % [target, player.global_position])
	for index in player.get_slide_collision_count():
		var hit=player.get_slide_collision(index)
		print("STUCK_COLLIDER ",hit.get_collider().get_path()," point=",hit.get_position()," normal=",hit.get_normal())
	player.set_test_move_direction(Vector3.ZERO)

func check_materials(node: Node) -> void:
	if node is MeshInstance3D and node.mesh:
		for index in node.mesh.get_surface_count():
			var material = node.mesh.surface_get_material(index)
			if material is BaseMaterial3D and material.emission_enabled and material.emission_texture:
				if material.emission_texture.resource_path.ends_with("设施低亮多巴胺色盘_10x10_512.png") and material.emission_operator != BaseMaterial3D.EMISSION_OP_MULTIPLY:
					failures.append("Palette emission adds white: "+node.name)
	for child in node.get_children(): check_materials(child)

func screenshot(tower,facility) -> void:
	if DisplayServer.get_name() == "headless": return
	for layer in tower.find_children("*","CanvasLayer",true,false): layer.visible=false
	var fill=DirectionalLight3D.new()
	fill.light_energy=1.8
	fill.rotation_degrees=Vector3(-60,-25,0)
	add_child(fill)
	var camera=Camera3D.new()
	add_child(camera)
	camera.global_position=facility.global_position+Vector3(-6,16,-3)
	camera.look_at(facility.global_position+Vector3(-10,3,-11))
	camera.current=true
	for frame in range(12): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://outputs/verification/base99_stair_repair/godot_stair.png")
	camera.queue_free()
	fill.queue_free()
