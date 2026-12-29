extends Node3D
const Hare = preload("res://tests/cyber_hare/hare.gd")
var out := OS.get_environment("HARE_OUT")
var mode := OS.get_environment("HARE_MODE")
var cam: Camera3D
var hero: Hare
var key: OmniLight3D
var rim: OmniLight3D
var tower: TowerDescent3D
var total := 0

func _ready() -> void:
	var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	if not OS.get_user_data_dir().replace("\\","/").simplify_path().begins_with(app+"/") or not app.contains("HareProof") or DisplayServer.get_name()=="headless" or not out.is_absolute_path():
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().scaling_3d_scale = 1
	call_deferred("_run")

func _run() -> void:
	if mode in ["studio","quick","ab","shadow","dusk"]:
		await _studio()
	else:
		await _field()
	print("HARE_END ",mode," count=",total)
	get_tree().quit(0 if total>0 else 2)

func _light(color: Color, energy: float, pos: Vector3) -> OmniLight3D:
	var n := OmniLight3D.new()
	n.light_color = color
	n.light_energy = energy
	n.omni_range = 5
	add_child(n)
	n.position = pos
	return n

func _save() -> void:
	await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	if total==0:
		print("HARE_CAPTURE ",frame.get_size()," mode=",mode," pose_count=",hero.poses.size())
	if frame.save_jpg(out.path_join("%04d.jpg"%total),.98) != OK:
		get_tree().quit(4)
	total += 1

func _studio() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("111c30")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("bbdafa")
	world.environment.ambient_light_energy = .32
	add_child(world)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.95
	add_child(cam)
	cam.position = Vector3(0,.60+4.*Hare.PITCH_SIN,4.*Hare.PITCH_COS)
	cam.look_at(Vector3(0,.60,0))
	cam.current = true
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(35,35)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """
shader_type spatial;
render_mode unshaded;
varying vec2 p;
void vertex(){p = VERTEX.xz;}
void fragment(){
 float r=length(p);
 vec2 f=abs(fract(p*2.+.5)-.5);
 float g=1.-smoothstep(.001,.005,min(f.x,f.y));
 vec3 c=mix(vec3(.046,.085,.132),vec3(.005,.009,.019),smoothstep(.1,3.8,r));
 c+=vec3(.013,.02,.025)*g;
 if (r<.83)c+=vec3(.014,.025,.036);
 if (abs(r-.83)<.006 || (abs(r-.89)<.012 && cos(atan(p.y,p.x)*8.)>.95)) c=vec3(.12,.38,.43);
 c*=.36+.64*smoothstep(.15,.51,length(p*vec2(1.,1.52)));
 ALBEDO=c;
}"""
	floor_mesh.material_override = m
	add_child(floor_mesh)
	key = _light(Color("ffe6cc"),3.1,Vector3(-1.1,1.55,1.25))
	rim = _light(Color("79cfff"),2.4,Vector3(1.15,.89,.38))
	hero = Hare.new()
	add_child(hero)
	hero.sample = true
	hero.shadow.forced_light = key
	for i in 7:
		await get_tree().process_frame
	if mode=="dusk":
		hero.face = 3
		hero.hold = true
		hero.position.x = -.74
		cam.size = 2.08
		var enemy := preload("res://tests/cyber_hare/monster.gd").new()
		add_child(enemy)
		enemy.position.x = .76
		enemy.flip = true
		var h := preload("res://tests/cyber_hare/cast.gd").visual_height("melee_chaser",.91)
		enemy.bind_sprite("melee_chaser",h)
		enemy.shadow.forced_light = key
		enemy.set_process(false)
		key.omni_range = 6.0
		rim.light_energy = 0.
		world.environment.ambient_light_color = Color("b9cfff")
		# Same set and exposure, first remove direct light then all ambient.
		for i in 180:
			var u := 1.-smoothstep(26.,60.,i)+smoothstep(125.,161.,i)
			var ambient := .065*(1.-smoothstep(80.,94.,i)+smoothstep(111.,124.,i))
			world.environment.ambient_light_energy=ambient
			key.light_energy = u*6.6
			key.position = Vector3(-.88 if i<95 else 1.05,1.72,1.62)
			key.light_color = Color("ffdcc0") if i<95 else Color("b9e0ff")
			if i in [4,68,100,166]:
				print("INK_LIGHT ",i," key=",key.light_energy," ambient=",ambient," zombie=",h)
			await _save()
	elif mode=="shadow":
		hero.face = 3
		key.light_energy = 4.4
		rim.light_energy = .36
		for i in 150:
			var u := smoothstep(10.,133.,i)
			key.position = Vector3(lerpf(-1.65,1.65,u),1.40,.95)
			key.light_color = Color("ff9a57").lerp(Color("62cbff"),u)
			if i in [114,125,136]:
				hero._fire()
			await _save()
	elif mode=="studio":
		for i in 240:
			hero.face = int(i/12) if i<192 else 2
			hero.run = 1 if i>=24 and i<192 else 0
			if i in [201,209,217]:
				hero._fire()
			hero.reload_pose = sin(PI*(i-220)/20.0) if i>=220 else 0.0
			await _save()
	else:
		hero.hold = true
		hero.face = 1
		rim.light_energy = .48
		key.light_energy = 2.65
		for i in (4 if mode=="quick" else 180):
			var j := (i%90) if mode=="ab" else (0 if i<2 else 89)
			var t := smoothstep(0,89,j)
			key.position = Vector3(lerpf(-1.52,1.52,t),1.12,.96)
			key.light_color = Color("ff9651").lerp(Color("54ceff"),t)
			hero.mat.set_shader_parameter("strength",float(i%2) if mode=="quick" else float(i>=90))
			await _save()

func _field() -> void:
	var base := mode.begins_with("base")
	var path := "res://scenes/TowerDescent3D.tscn" if base else "res://scenes/ExpeditionLevel%s_3D.tscn"%mode
	if not base:
		if not GameDesignConfig.select_expedition_level("99" if mode=="99" else "expedition_"+mode):
			print("HARE_LEVEL_REJECTED ",mode)
			return
	tower = load(path).instantiate()
	tower.test_mode = true
	add_child(preload("res://tests/cyber_hare/cast.gd").new())
	tower.run_seed_override = 990099
	add_child(tower)
	for i in 1800:
		await get_tree().process_frame
		if tower.player and (base or (tower._main_story_gameplay_started and not tower._expedition_loading_active)):
			break
	if not tower.player:
		return
	var player := tower.player
	var before := player.global_position
	print("HARE_LEVEL ",mode," room=",tower._current_room_id," start=",before," rooms=",tower._room_by_id.keys())
	if base:
		GameTimeManager.set_elapsed_game_seconds((float(mode.substr(4))-9.0)*3600.0,false)
	player.set_aim_locked(true)
	player.set_test_move_direction(Vector3.ZERO)
	for layer in tower.find_children("*","CanvasLayer",true,false):
		layer.visible = false
	if player.has_node("AimCursor"):
		player.get_node("AimCursor").hide()
	hero = Hare.new()
	player.add_child(hero)
	cam = Camera3D.new()
	add_child(cam)
	cam.fov = 32
	cam.current = true
	if player.camera:
		cam.attributes = player.camera.attributes
	for i in 18:
		await get_tree().process_frame
	var count := 105 if OS.get_environment("HARE_SHORT")!="1" else 2
	for i in count:
		var t := float(i)/count
		var angle := .22*sin(t*PI-.8)
		var aim := player.global_position+Vector3(0,.73,0)
		var dist := lerpf(5.85,3.92,smoothstep(0,1,t))
		cam.global_position = aim+Vector3(sin(angle)*Hare.PITCH_COS,Hare.PITCH_SIN,cos(angle)*Hare.PITCH_COS)*dist
		cam.look_at(aim)
		cam.current = true
		var expected := roundi(t*16.0)%16
		if base:
			expected = 12 if t<.45 else (14 if t<.73 else 2)
			player.set_test_move_direction(Vector3.LEFT if (i>=9 and i<35) else (Vector3.RIGHT if i>=67 and i<89 else Vector3.ZERO))
		var world_yaw := angle+expected*PI/8.0
		player.aim_direction = Vector3(sin(world_yaw),0,cos(world_yaw))
		player.aim_yaw = atan2(-player.aim_direction.x,-player.aim_direction.z)
		await get_tree().process_frame
		await _save()
		if hero.face != expected:
			push_error("Hare aim mismatch at frame %s expected %s got %s" % [i,expected,hero.face])
			return
	print("HARE_FIELD_END ",player.global_position," active=",get_viewport().get_camera_3d().name)
