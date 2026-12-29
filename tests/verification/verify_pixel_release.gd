extends Node3D
## Production integration check, no test rendering hooks. Use isolated APPDATA.
const Weapons := preload("res://src/pixel/pixel_weapons.gd")
var player: Player3D
var camera: Camera3D
var out := OS.get_environment("HARE_OUT")
var valid := true

func _ready() -> void:
	var sandbox := OS.get_environment("SS2_GAMEPLAY_VIDEO_ISOLATION").replace("\\","/")
	if sandbox.is_empty() or not OS.get_user_data_dir().replace("\\","/").begins_with(sandbox+"/"):
		get_tree().quit(2)
		return
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		valid = false
		push_error("PIXEL_CHECK "+label)

func _run() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("233247")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("c8e3ff")
	world.environment.ambient_light_energy = .65
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55,-20,0)
	light.light_energy = 1.4
	add_child(light)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.scale = Vector3(5,1,5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("475368")
	ground.material_override = mat
	add_child(ground)
	player = preload("res://scenes/Player3D.tscn").instantiate()
	add_child(player)
	player.set_combat_enabled(true)
	player.set_physics_process(false)
	player.set_process(false)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.15
	add_child(camera)
	camera.position = Vector3(0,4.0,2.0)
	camera.look_at(Vector3(0,.52,0))
	camera.make_current()
	await get_tree().process_frame
	var pixel := player.avatar.pixel
	_check(pixel.rig.size()==16,"directions")
	_check(player.avatar.find_child("BunnyRig",true,false)==null,"legacy mesh")
	for n in [2,4,8]:
		var result := player.equip_backpack_item({"type":"equipment","subtype":"backpack","id":"equipment_backpack_"+str(n),"extra_slots":n,"name":"Pack"})
		_check(result.success and player._backpack_model is Sprite3D, "backpack %s"%n)
		_check(player.get_backpack_equipment_snapshot().extra_slots==n,"capacity")
		await get_tree().process_frame
	player.unequip_backpack_item()
	_check(not player.get_backpack_equipment_snapshot().equipped,"remove")
	var guns: Array = ["bp_pistol","bp_sprinkler","bp_starter_rifle","bp_shotgun","bp_rifle","bp_machinegun","bp_sniper","bp_launcher","bp_charge","bp_baseball_bat","bp_greatblade","bp_waraxe"]
	for gun in guns:
		_check(player.equip_weapon(gun, player.default_bullet_id), "equip "+gun)
		for face in 16:
			var theta := float(face)*PI/8
			player.aim_direction = Vector3(sin(theta),0,cos(theta))
			player.aim_yaw = atan2(-sin(theta),-cos(theta))
			pixel._process(.016)
			_check(pixel.gun_id==gun and pixel.face==face and Weapons.has(gun), "held %s / %d / %s"%[gun,face,pixel.gun_id])
			_check(pixel.muzzle.global_position.distance_to(pixel.grip_socket.global_position)>.06,"muzzle "+gun)
			if face in [2,4,8] and DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(out.path_join(gun+"_"+str(face)+".png"))
		print("GUN ",gun," count=16")
		await get_tree().process_frame
	for slot in PlayerAvatar3D.CUSTOMIZATION_OPTIONS:
		for variant in PlayerAvatar3D.CUSTOMIZATION_OPTIONS[slot]:
			player.avatar.set_customization({slot:variant})
			_check(player.avatar.get_customization()[slot]==variant,"wardrobe "+variant)
	for id in CharacterExpressionCatalog.get_ids():
		player.expression_system.request_expression(id)
		_check(pixel.expression==id,"expression "+id)
	print("PIXEL_RELEASE ok=",valid," guns=",guns.size()," directions=16 packs=3")
	get_tree().quit(0 if valid else 1)
