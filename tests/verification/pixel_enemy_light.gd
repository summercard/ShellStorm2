extends Node3D
## Render the live player beam on the same frozen enemy from four sides.
## The unlit background, locked pose and distance beyond spill prevent false positives.
var out := OS.get_environment("HARE_OUT")
var player: Player3D
var cam := Camera3D.new()
var lamp: PlayerFlashlight3D
var good := true

func _ready() -> void:
	var root := OS.get_environment("SS2_GAMEPLAY_VIDEO_ISOLATION").replace("\\","/")
	if root.is_empty() or not OS.get_user_data_dir().replace("\\","/").begins_with(root+"/") or DisplayServer.get_name()=="headless" or not out.is_absolute_path():
		get_tree().quit(2)
		return
	call_deferred("_run")

func _sample(label: String) -> float:
	lamp.force_sync()
	for i in 4:
		await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	frame.save_png(out.path_join(label+".png"))
	var total := 0.0
	for y in range(int(frame.get_height()*.25),int(frame.get_height()*.75),2):
		for x in range(int(frame.get_width()*.35),int(frame.get_width()*.65),2):
			total += frame.get_pixel(x,y).get_luminance()
	return total

func _run() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("111827")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("9cbddc")
	world.environment.ambient_light_energy = .11
	add_child(world)
	player = preload("res://scenes/Player3D.tscn").instantiate()
	player.start_with_weapon = false
	add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	lamp = player.get_node("PlayerFlashlight3D")
	lamp.set_physics_process(false)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.6
	add_child(cam)
	cam.position = Vector3(0,6,3.2)
	cam.look_at(Vector3(0,.65,0))
	cam.make_current()
	await _check_skin("melee_chaser","")
	var path := "res://assets/art/pixel/ensemble/index.json"
	if FileAccess.file_exists(path):
		var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for kind in ["ranged_caster","crt_shooter","egt_hollowpoint"]:
			if index.has(kind):
				await _check_skin(kind,kind+"_")
	print("PIXEL_BEAM ",good)
	get_tree().quit(0 if good else 1)

func _check_skin(kind: String, prefix: String) -> void:
	var enemy := preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d.tscn").instantiate() as Enemy3D
	enemy.stage_configure_after_ready()
	add_child(enemy)
	enemy.configure_from_enemy_data({"enemy_type":kind,"crt_start_powered":true,"body_presentation_required":true},null,true)
	enemy.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(enemy.avatar._pixel.rig!=null)
	enemy.avatar._pixel.set_process(false)
	for side in 4:
		player.position = Vector3.BACK.rotated(Vector3.UP,side*PI*.5)*6.0
		player.aim_direction = -player.position.normalized()
		lamp.set_light_enabled(false)
		var dim := await _sample(prefix+"off%d"%side)
		lamp.set_light_enabled(true)
		var lit := await _sample(prefix+"on%d"%side)
		player.aim_direction *= -1.0
		var away := await _sample(prefix+"away%d"%side)
		print("BEAM ",kind," ",side," off=",dim," on=",lit," away=",away)
		good = good and lit > dim*1.08 and absf(away-dim)<dim*.02
	enemy.queue_free()
	await get_tree().process_frame
