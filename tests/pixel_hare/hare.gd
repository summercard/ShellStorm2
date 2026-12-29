extends MeshInstance3D
## Test-only pixel renderer. Each cropped art mesh has independent deformation
## keys in source pixels. One material / one draw for color and normals.
const DATA := "res://tests/pixel_hare/data/"
const SCALE := 1.23 / 79.0
const CORNERS := [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
var player: Player3D
var rig: Array
var poses: Dictionary = {}
var clips := {}
var mat := ShaderMaterial.new()
var face := 1
var stride := 0.0
var clock := 0.0
var run := 0.0
var kick := 0.0
var reload_pose := 0.0
var saved_visible := true
var sample := false
var hold := false
var previous := []
var cap: MeshInstance3D
var muzzle_light: OmniLight3D
var flash_socket := Marker3D.new()
var flash := 0.0
var hp := 0
var hurt := 0.0

func _ready() -> void:
	player = get_parent() as Player3D
	rig = JSON.parse_string(FileAccess.get_file_as_string(DATA+"rig.json"))
	if FileAccess.file_exists(DATA+"poses.json"):
		poses = JSON.parse_string(FileAccess.get_file_as_string(DATA+"poses.json"))
	for anim in ["idle","run","fire"]:
		clips[anim] = JSON.parse_string(FileAccess.get_file_as_string(DATA+anim+".motion3.json"))
	assert(poses.size()==8)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, diffuse_lambert, specular_schlick_ggx;
uniform sampler2D ink : source_color, filter_nearest, repeat_disable;
uniform sampler2D relief : filter_nearest, repeat_disable;
uniform float strength = 1.0;
uniform float pain = 0.0;
uniform float fill = 0.28;
void fragment() {
	vec4 tex = texture(ink,UV);
	if (tex.a < 0.5) {discard;}
	ALBEDO = tex.rgb;
	ROUGHNESS = 0.81;
	SPECULAR = 0.18;
	NORMAL_MAP = texture(relief,UV).rgb;
	NORMAL_MAP_DEPTH = strength;
	EMISSION = tex.rgb * fill + vec3(0.96,0.15,0.06) * pain;
}
// Preserve the ink and blush under overlapping warm lights and daylight.
void light(){
 vec3 incident = LIGHT_COLOR * ATTENUATION * max(0.,dot(NORMAL,LIGHT)) / PI;
 DIFFUSE_LIGHT += (vec3(.98)-DIFFUSE_LIGHT)*(1.-exp(-incident*1.25));
}"""
	mat.shader = shader
	for entry in [["ink","color.png"],["relief","normal.png"]]:
		var img := Image.load_from_file(DATA+entry[1])
		mat.set_shader_parameter(entry[0],ImageTexture.create_from_image(img))
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = 2
	process_priority = 95
	mesh = ArrayMesh.new()
	if player:
		saved_visible = player.avatar.visible
		player.avatar.hide()
		hp = player.current_hp
		if player.weapon:
			player.weapon.shot_fired.connect(_fire)
		_shadow()
	_flash_mesh()
	_process(0)

func _exit_tree() -> void:
	if is_instance_valid(player) and is_instance_valid(player.avatar):
		player.avatar.visible = saved_visible

func _shadow() -> void:
	var blob := MeshInstance3D.new()
	blob.mesh = PlaneMesh.new()
	blob.mesh.size = Vector2(.95,.61)
	blob.position.y = .025
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shade := ShaderMaterial.new()
	shade.shader = Shader.new()
	shade.shader.code = """shader_type spatial;
render_mode unshaded,depth_draw_never;
void fragment(){ ALBEDO=vec3(.003,.006,.015); ALPHA=.68*(1.-smoothstep(.18,.49,distance(UV,vec2(.5)))); }"""
	blob.material_override = shade
	player.add_child(blob)
	tree_exiting.connect(blob.queue_free)

func _flash_mesh() -> void:
	add_child(flash_socket)
	cap = MeshInstance3D.new()
	cap.mesh = QuadMesh.new()
	cap.mesh.size = Vector2(.34,.32)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode unshaded,cull_disabled;
void fragment(){
 vec2 p = abs(floor(UV*19.)-9.);
 float r = length(p);
 if (r>8. || (p.x+p.y>5. && min(p.x,p.y)>0. && (p.x!=p.y || r>6.))) discard;
 ALBEDO = r<3. ? vec3(4.,3.7,1.9) : vec3(3.,.95,.08);
}"""
	cap.material_override = m
	add_child(cap)
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color("ffab61")
	muzzle_light.omni_range = 1.55
	muzzle_light.light_energy = 1.1
	cap.add_child(muzzle_light)
	muzzle_light.position.z = .27
	cap.hide()

func _fire(_count := 1) -> void:
	kick = 1.0
	flash = .092
	# Keep the original ballistic socket. Only this player's visual flash follows
	# the eight-way art mesh. The pool replaces the binding at each activation.
	if player and player.weapon:
		var original := player.weapon.get_muzzle_socket()
		for effect in VfxPool._active.get(VfxPool3D.FX01_MUZZLE_FLASH,[]):
			if original and effect._follow==original:
				effect._bind_follow({"follow":flash_socket})
				effect.global_position = flash_socket.global_position
				effect.effect_size *= .56
				effect.lifetime = minf(.15,effect.lifetime)
				flash = 0.0

# Read the linear Cubism motion3 curves produced with these eight models.
func _curve(anim: String, param: String, t: float) -> float:
	var clip: Dictionary = clips[anim]
	if clip.Meta.Loop:
		t = fposmod(t,clip.Meta.Duration)
	for c in clip.Curves:
		if c.Id != param:
			continue
		var seg: Array = c.Segments
		for j in range(2,seg.size(),3):
			assert(seg[j]==0)
			if t<=seg[j+1]:
				return lerpf(seg[j-1],seg[j+2],inverse_lerp(seg[j-2],seg[j+1],t))
		return seg[-1]
	return 0

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_basis = cam.global_basis.orthonormalized()
	if player and not sample:
		var v := player.aim_direction
		face = posmod(roundi(atan2(v.dot(global_basis.x),-v.dot(global_basis.y)/maxf(.25,absf(global_basis.y.z)))*4.0/PI),8)
		run = clampf(Vector2(player.velocity.x,player.velocity.z).length()*.36,0,1)
		reload_pose = sin(PI*player.get_reload_progress()) if player.is_reloading() else 0.0
		if hp > player.current_hp:
			hurt = 1.0
		hp = player.current_hp
	if not hold:
		clock += delta
		stride += delta*run
	var breath := lerpf(_curve("idle","ParamBreath",clock),_curve("run","ParamBreath",stride),run)
	var step := _curve("run","ParamStep",stride)*run
	var blink := 1.0-_curve("idle","ParamEyeLOpen",clock)
	var fire := _curve("fire","ParamFire",.033+.167*(1.0-kick))
	if hold:
		breath = 0
		blink = 0
		step = 0
	var state := [face,snappedf(breath,.1),snappedf(step,.05),snappedf(fire,.1),snappedf(blink,.2),snappedf(reload_pose,.1),snappedf(run,.2)]
	if previous != state:
		previous = state
		_pose(state[1],state[2],state[3],state[4])
	flash_socket.position = cap.position
	if player and player.weapon and player.weapon.get_muzzle_socket():
		flash_socket.global_basis = player.weapon.get_muzzle_socket().global_basis.orthonormalized()
	cap.visible = flash>0.0
	mat.set_shader_parameter("pain",hurt)
	kick = maxf(kick-delta/.167,0)
	flash = maxf(flash-delta,0)
	hurt = maxf(hurt-delta*6,0)

func _pose(breath: float,step: float,recoil: float,blink: float) -> void:
	var desc: Dictionary = rig[face]
	var keys: Dictionary = poses.get(desc.label,{})
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var vec := Vector2(sin(face*PI/4),cos(face*PI/4))
	var bounce := -roundf(absf(step)*2.0)
	var weights := {"breath":breath,"step_pos":maxf(0,step),"step_neg":maxf(0,-step),"fire":recoil,"blink":blink}
	for row in desc.parts.size():
		var info: Array = desc.parts[row]
		var part: String = info[0]
		var rect := Rect2(info[1],info[2],info[3]-info[1],info[4]-info[2])
		var start := verts.size()
		var layer: Dictionary = keys.get(part,{})
		var offset := Vector2.ZERO
		if not part.begins_with("Boot"):
			offset.y += bounce
		if part=="Pistol" or part.begins_with("Paw"):
			offset += Vector2(-vec.x*5,5)*reload_pose
		assert(not layer.is_empty())
		for k in 4:
			var pt: Vector2 = rect.position + rect.size*CORNERS[k]
			var shift := offset
			for param in weights:
				if layer.has(param) and weights[param]>0.0:
					var pair: Array = layer[param][k]
					shift += Vector2(pair[0],pair[1])*float(weights[param])
			var pos := pt+shift.round()
			verts.append(Vector3((pos.x-48)*SCALE,(85-pos.y)*SCALE,row*.0011))
			normals.append(Vector3.BACK)
			tangents.append_array([1.,0.,0.,1.])
			uv.append((pt+Vector2(face,row)*96)/Vector2(768,1728))
		for j in [0,1,2,0,2,3]:
			indices.append(start+j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var tip := Vector2(desc.muzzle[0],desc.muzzle[1])+vec*((0 if player else 6)-3*recoil)
	cap.position = Vector3((tip.x-48)*SCALE,(85-tip.y-bounce+breath)*SCALE,.026)
