extends MeshInstance3D
## Oblique skin calibrated for the 60 degree gameplay camera. All local motion is driven by weighted Skeleton3D
## bones. Gameplay, targeting, hit volumes and rig sockets stay on Enemy3D.
const DATA := "res://tests/cyber_hare/data/"
const Shadow = preload("res://tests/cyber_hare/pixel_shadow.gd")
const PITCH := PI / 3.0
const NX := 12
const NY := 16
const JOINTS := [&"Core",&"Head",&"FootL",&"FootR",&"ArmL",&"ArmR"]
static var catalog: Dictionary
static var ink: ImageTexture
static var relief: ImageTexture
static var lit: Shader
static var meshes := {}

var sprite_id := ""
var body_width := 0.0
var body_height := 0.0
var flip := false
var rear := false
var showing_rear := false
var ground_share := 0.0
var motion := 0.0
var attack := 0.0
var hurt := 0.0
var power := 1.0
var warning := 0.0
var fall := 0.0
var shadow: Shadow
var bones := Skeleton3D.new()
var paint := ShaderMaterial.new()
var t := 0.0
var gait := 0.0
var mirrored := false
var flying := false
var soft := false

static func load_bank() -> void:
	if ink:
		return
	catalog = JSON.parse_string(FileAccess.get_file_as_string(DATA+"monsters.json"))
	ink = ImageTexture.create_from_image(Image.load_from_file(DATA+"monsters.png"))
	relief = ImageTexture.create_from_image(Image.load_from_file(DATA+"monsters_normal.png"))
	lit = Shader.new()
	lit.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform sampler2D ink: source_color,filter_nearest,repeat_disable;
uniform sampler2D relief: filter_nearest,repeat_disable;
uniform float hurt = 0.0;
uniform float warning = 0.0;
uniform float power = 1.0;
uniform float flip = 1.0;
void fragment(){
	vec4 tex=texture(ink,UV);
	if(tex.a<.5) discard;
	vec3 rgb=mix(vec3(.09,.12,.16)*dot(tex.rgb,vec3(.23,.65,.12)),tex.rgb,power);
	ALBEDO=mix(mix(rgb,vec3(.99,.41,.04),.58*warning),vec3(1.,.24,.09),.80*hurt);
	ROUGHNESS=.87;
	SPECULAR=.12;
	vec3 n=texture(relief,UV).rgb;
	n.x=.5+(n.x-.5)*flip;
	NORMAL_MAP=n;
	NORMAL_MAP_DEPTH=.85;
}
void light(){
	vec3 c=LIGHT_COLOR*ATTENUATION*max(0.,dot(NORMAL,LIGHT))/PI;
	DIFFUSE_LIGHT+=(vec3(.88)-DIFFUSE_LIGHT)*(1.-exp(-c*1.3));
}"""

static func flies(id: String) -> bool:
	return id in ["egt_hollowpoint", "egt_gripmaster", "egt_gun_fairy", "egt_grenat", "egt_king_bullat", "egt_bullat", "egt_gunsinger"] or id.contains("bookllet")

func bind_sprite(id: String, height: float, with_shadow := true) -> void:
	load_bank()
	assert(catalog.has(id),id)
	sprite_id = id
	ground_share = float(catalog[id].get("ground_share", 0.0))
	var rect: Array = catalog[id].rect
	body_height = height
	body_width = height * rect[2]/rect[3]
	flying = flies(id)
	soft = id.contains("blob") or id.contains("bulon") or id.begins_with("exploder")
	if not bones.get_parent():
		process_priority = 94
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		layers = 2
		bones.name = "PixelSkeleton"
		add_child(bones)
		var binds := Skin.new()
		for j in JOINTS.size():
			bones.add_bone(JOINTS[j])
			bones.set_bone_rest(j, Transform3D.IDENTITY)
			if j:
				bones.set_bone_parent(j,0)
			binds.add_bind(j,Transform3D.IDENTITY)
		skeleton = get_path_to(bones)
		skin = binds
		paint.shader = lit
		paint.set_shader_parameter("ink",ink)
		paint.set_shader_parameter("relief",relief)
		material_override = paint
		t = float(get_instance_id()%123)*.073
		gait = t
	mirrored = flip
	showing_rear = rear
	mesh = _surface()
	extra_cull_margin = height*.55
	if is_instance_valid(shadow):
		shadow.queue_free()
		shadow = null
	if with_shadow:
		shadow = Shadow.new()
		add_child(shadow)
		shadow.setup(self,ink,body_width*.97,body_height,ground_share/sin(PITCH)*body_height)
	_process(0.)

func _surface() -> ArrayMesh:
	var key := [sprite_id,body_height,flip,rear]
	if meshes.has(key):
		return meshes[key]
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var normal := PackedVector3Array()
	var tangent := PackedFloat32Array()
	var bi := PackedInt32Array()
	var bw := PackedFloat32Array()
	var entry: Dictionary = catalog[sprite_id]
	var r: Array = entry.get("rear",entry.rect) if rear else entry.rect
	# Both views share a single ground footprint. Split the painted height
	# into projected rise and depth, then undo projection at the paint angle.
	var rise := body_height
	var depth := 0.0
	if ground_share>0.0:
		rise = body_height*(1.0-ground_share)/cos(PITCH)
		depth = body_height*ground_share/sin(PITCH)
	var axis := Vector3(0,depth,rise).normalized()
	for j in NY+1:
		var y := float(j)/NY
		for i in NX+1:
			var x := float(i)/NX
			v.append(Vector3((x-.5)*body_width,.012+y*rise,(.5-y)*depth))
			uv.append(Vector2(r[0]+(1.-x if flip else x)*r[2],r[1]+(1.-y)*r[3])/ink.get_size())
			normal.append(axis)
			tangent.append_array([1.,0.,0.,1.])
			var foot := 1.-smoothstep(.10,.34,y)
			var arm := smoothstep(.16,.38,absf(x-.5))*smoothstep(.16,.32,y)*(1.-smoothstep(.47,.70,y))
			var head := smoothstep(.49,.70,y)*(1.-arm)
			arm *= 1.-foot
			bi.append_array([0,1,2 if x<.5 else 3,4 if x<.5 else 5])
			bw.append_array([maxf(0.,1.-head-foot-arm),head,foot,arm])
			if i<NX and j<NY:
				var k := j*(NX+1)+i
				idx.append_array([k,k+NX+1,k+1,k+1,k+NX+1,k+NX+2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=v
	a[Mesh.ARRAY_NORMAL]=normal
	a[Mesh.ARRAY_TANGENT]=tangent
	a[Mesh.ARRAY_TEX_UV]=uv
	a[Mesh.ARRAY_BONES]=bi
	a[Mesh.ARRAY_WEIGHTS]=bw
	a[Mesh.ARRAY_INDEX]=idx
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	meshes[key] = surface
	return surface

func _process(delta: float) -> void:
	if not is_visible_in_tree() or sprite_id.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		if ground_share>0.0:
			var right := cam.global_basis.x.slide(Vector3.UP).normalized()
			if not right.is_zero_approx():
				global_basis = Basis(right, Vector3.UP, right.cross(Vector3.UP))
		else:
			global_basis = cam.global_basis.orthonormalized()
	if mirrored!=flip or showing_rear!=rear:
		showing_rear=rear
		mirrored = flip
		mesh = _surface()
	paint.set_shader_parameter("flip",-1. if flip else 1.)
	paint.set_shader_parameter("hurt",hurt)
	paint.set_shader_parameter("power",power)
	paint.set_shader_parameter("warning",warning)
	t += delta
	gait += delta*(8.0+5.5*motion)
	var sign_x := -1. if flip else 1.
	var stride := sin(gait)*motion*power
	var breath := sin(t*4.6)*power
	var bounce := absf(stride)*(.085 if soft else .038)
	if flying:
		bounce = .036*(sin(t*5.3)+1.)
	var kick := sign_x*(attack*.082-hurt*.046)
	var shake := sin(55.*t)*warning*.018
	var h := body_height
	var squish := .046*attack + .07*hurt - .024*breath
	if soft:
		squish += .11*stride
	bones.set_bone_pose_scale(0,Vector3(1.+squish*.5, maxf(.08,1.-squish-fall*.9),1.))
	bones.set_bone_pose_position(0,Vector3(kick+shake,bounce*.5,0.)*h)
	bones.set_bone_pose_position(1,Vector3(kick*.46+stride*.024,bounce*.55,0.)*h)
	for side in 2:
		var phase := stride*(1. if side else -1.)
		bones.set_bone_pose_position(2+side,Vector3(.077*phase, .076*maxf(0.,phase)-bounce*.5 if not flying else 0.,0.)*h)
		bones.set_bone_pose_position(4+side,Vector3(-.055*phase+kick*.75,.044*phase+attack*.06,0.)*h)
	hurt = move_toward(hurt,0.,delta*6.5)
