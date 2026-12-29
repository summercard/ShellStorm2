extends Node3D
## Isolated rig showcase, 90 frames each at 30 fps. No run/save data required.
const View = preload("res://tests/cyber_hare/special.gd")
const SkinView = preload("res://src/world3d/Expedition02SerpentSkin3D.gd")
const STEM := "res://assets/art/enemies/bosses/enm_boss_platform_sentinel/runtime/"
const Claw = preload(STEM+"articulated_grapple/articulated_grapple_root_top3d.tscn")
const Rack = preload(STEM+"perimeter_sentry/perimeter_sentry_root_top3d.tscn")
var cam := Camera3D.new()
var out := OS.get_environment("HARE_OUT").replace("\\","/")
var probe := OS.get_environment("HARE_SHORT")=="1"
var skin := SkinView.new()
var claw := Claw.instantiate() as PlatformSentinelUnit3D
var gun := Rack.instantiate() as PlatformSentinelUnit3D
var view := View.new()
var ground := ShaderMaterial.new()

func _ready() -> void:
	var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	if not OS.get_user_data_dir().replace("\\","/").simplify_path().begins_with(app+"/") or not app.contains("HareProof") or not out.is_absolute_path():
		get_tree().quit(2)
		return
	get_viewport().scaling_3d_scale = 1.0
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("_capture")

func _stage() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("0e192b")
	add_child(world)
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.current = true
	var lighting := DirectionalLight3D.new()
	add_child(lighting)
	lighting.rotation_degrees = Vector3(-42,-28,0)
	lighting.light_energy = 4.6
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(200,200)
	add_child(floor_mesh)
	var material := ground
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded;
varying vec2 p;
uniform vec3 contact[36];
void vertex(){ p = VERTEX.xz; }
void fragment(){
    vec2 q = abs(fract(p*.5+.5)-.5);
    vec2 w = fwidth(p)*.43;
    vec2 lines = 1.-smoothstep(vec2(0.),w,q);
    vec3 base = mix(vec3(.038,.078,.119),vec3(.004,.008,.018),smoothstep(2.,24.,length(p)));
    base += vec3(.011,.023,.035)*max(lines.x,lines.y);
    float shade = 0.;
    for(int i=0;i<36;i++){
        vec3 pos=contact[i];
        if(pos.z > 0.) shade=max(shade,1.-smoothstep(.1,pos.z,length(p-pos.xy)));
    }
    ALBEDO = base*(1.-.87*shade);
}"""
	floor_mesh.material_override = material
	floor_mesh.position.y = -.1

func _camera(focus: Vector3, zoom: float, direction: Vector3) -> void:
	cam.size = zoom
	cam.position = focus+direction
	cam.look_at(focus)

func _platform_layers() -> Dictionary:
	var snapshot := {}
	for unit: PlatformSentinelUnit3D in [claw, gun]:
		var meshes := unit.get_node("Visual").find_children("*","MeshInstance3D",true,false)
		if meshes.is_empty():
			return {}
		for part: MeshInstance3D in meshes:
			snapshot[part] = part.layers
	return snapshot

func _capture() -> void:
	_stage()
	# One rig predates the overlay, one enters through node_added.
	var baseline := _platform_layers()
	if baseline.is_empty():
		push_error("No native platform meshes found")
		get_tree().quit(3)
		return
	add_child(claw)
	add_child(view)
	add_child(gun)
	add_child(skin)
	var serpent_layers := skin._serpent.layers
	var rider_layers := skin._nurse.layers
	skin.hide()
	claw.position = Vector3(-5.,-1.9,0.)
	claw.rotation.y = -1.9
	gun.position = Vector3(8.65,-.3,0.)
	gun.play("idle_sentry",0.)
	for j in 4:
		await get_tree().process_frame
	if view.units.size()!=1 or not view.units.has(skin) or view.units[skin].parts.size()!=2:
		push_error("Only the serpent and its rider should be replaced")
		get_tree().quit(3)
		return
	print("SPECIAL_MOUNT ", view.units.size(), " n_bones=",skin._rig.get_bone_count()," frame=",get_viewport().size)
	for i in range(180):
		if probe and i not in [0,23,35,75,90,133,179]:
			continue
		if i<90:
			_mechanism(i)
		else:
			_slither(i-90)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if _platform_layers()!=baseline or view.units.size()!=1 or not view.units.has(skin):
			push_error("Platform meshes changed at frame %d" % i)
			get_tree().quit(5)
			return
		var frame := get_viewport().get_texture().get_image()
		if frame.save_jpg(out.path_join("%04d.jpg"%i),.985)!=OK:
			get_tree().quit(4)
			return
	if skin._serpent.layers!=0 or skin._nurse.layers!=0:
		get_tree().quit(5)
		return
	view.queue_free()
	await get_tree().process_frame
	if _platform_layers()!=baseline or skin._serpent.layers!=serpent_layers or skin._nurse.layers!=rider_layers:
		get_tree().quit(6)
		return
	print("SPECIAL_END ", 7 if probe else 180, " restored=true native_platform_meshes=", baseline.size())
	get_tree().quit()

func _mechanism(i: int) -> void:
	_camera(Vector3(0,6.7,0),19.5,Vector3(0,33,23))
	claw.play("attack_grapple_slam",0.,minf(80.,float(i))/30.)
	claw.set_slam_warning(float(i)/30.,1.)
	claw.hit_body.sync_pose()
	if i==0:
		gun.aim_sentry(Vector3(-5.,1.,-1.))
	gun.set_recoil(Vector3.LEFT,exp(-float(i%12)*.45))
	var dots := PackedVector3Array()
	dots.resize(36)
	dots[0]=Vector3(-5.,0.,2.85)
	dots[1]=Vector3(7.,-.4,3.8)
	var palm := claw.palm_position()
	dots[2]=Vector3(palm.x,palm.z,3.4)
	ground.set_shader_parameter("contact",dots)
	if i in [0,23,35,75]:
		print("POSE ",i," ",claw.palm_position()," ",gun.socket("muzzle_exit").global_position)
		for bone in ["shoulder","elbow","wrist","palm"]:
			print(bone," ",claw.rig.to_global(claw.rig.get_bone_global_pose(claw.rig.find_bone(bone)).origin))

func _slither(i: int) -> void:
	claw.hide()
	gun.hide()
	skin.show()
	var t := i/89.
	var clock := i/30.
	_camera(Vector3(0,1.2,.9),24.4-1.3*t,Vector3(0,31,25))
	var points := PackedVector3Array()
	for j in 67:
		var angle := .04+float(j)/11.8+clock*.24
		var radius := 12.2-.055*j+.5*sin(2.*angle+clock)
		points.append(Vector3(1.08*radius*cos(angle),1.44+.22*sin(j*.38+clock*4.),radius*sin(angle)*.9))
	var dots := PackedVector3Array()
	dots.resize(36)
	for j in range(0,66,2):
		dots[j/2]=Vector3(points[j].x,points[j].z,3.37*(1.-.86*smoothstep(54.,66.,j)))
	ground.set_shader_parameter("contact",dots)
	var rider := points[7]+Vector3.UP*(2.9+.19*sin(clock*5.))
	skin.pose(points,i>44,false,rider,true,.5+.5*sin(clock*5.),clock)
