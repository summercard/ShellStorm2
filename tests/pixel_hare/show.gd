extends Node3D
const Hare = preload("res://tests/pixel_hare/hare.gd")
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
	if mode in ["studio","quick","ab"]:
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
	cam.position = Vector3(0,3,4)
	cam.look_at(Vector3(0,.72,0))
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
	hero.mat.set_shader_parameter("fill",.26)
	for i in 7:
		await get_tree().process_frame
	if mode=="studio":
		for i in 240:
			hero.face = posmod(1+int(i/24),8) if i<192 else 1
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
	hero.sample = true
	hero.face = 1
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
		cam.global_position = aim+Vector3(sin(angle)*.71,.7,cos(angle)*.71)*dist
		cam.look_at(aim)
		cam.current = true
		hero.face = [1,0,7,6,7][mini(int(t*5),4)]
		if base:
			hero.face = 6 if t<.45 else (7 if t<.73 else 1)
			player.set_test_move_direction(Vector3.LEFT if (i>=9 and i<35) else (Vector3.RIGHT if i>=67 and i<89 else Vector3.ZERO))
			hero.run = clampf(player.velocity.length()*.34,0,1)
		player.aim_direction = Vector3(sin(hero.face*PI/4),0,cos(hero.face*PI/4))
		player.aim_yaw = atan2(-player.aim_direction.x,-player.aim_direction.z)
		await _save()
	print("HARE_FIELD_END ",player.global_position," active=",get_viewport().get_camera_3d().name)
