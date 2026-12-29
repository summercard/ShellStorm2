extends MeshInstance3D
## Test-only pixel renderer. Each cropped art mesh has independent deformation
## keys in source pixels. One material / one draw for color and normals.
const DATA := "res://tests/cyber_hare/data/"
const TILE := 160.0
const SCALE := 1.23 / 110.0
const PITCH_SIN := 0.866025404
const PITCH_COS := 0.5
const RISE := 0.90
const DEPTH := (1.0 - RISE*PITCH_COS) / PITCH_SIN
const CORNERS := [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
var shadow := preload("res://tests/cyber_hare/pixel_shadow.gd").new()
var player: Player3D
var rig: Array
var poses: Dictionary = {}
var clips := {}
var atlas_size: Vector2
var mat := ShaderMaterial.new()
var face := 1
var stride := 0.0
var clock := 0.0
var run := 0.0
var fire_time := 1.0
var reload_pose := 0.0
var saved_visible := true
var sample := false
var hold := false
var previous := []
var cap: MeshInstance3D
var muzzle_light: OmniLight3D
var right_hand := Node3D.new()
var grip_socket := Marker3D.new()
var weapon_grip := Node3D.new()
var gun_body := Node3D.new()
var muzzle := Marker3D.new()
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
	assert(poses.size()==16)
	for desc in rig:
		for i in desc.parts.size():
			if desc.parts[i][0]=="Pistol":
				desc.pistol_row = i
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
uniform sampler2D ink : source_color, filter_nearest, repeat_disable;
uniform sampler2D relief : filter_nearest, repeat_disable;
uniform float strength = 1.0;
uniform float pain = 0.0;
// Project every layer on the same plane. Only the depth test needs an
// ordering offset. Perspective and near-plane shifts must not split edges.
void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.));
	clip.z += UV2.x * .00000044 * clip.w;
	POSITION = clip;
}
void fragment() {
	vec4 tex = texture(ink,UV);
	if (tex.a < 0.5) {discard;}
	ALBEDO = mix(tex.rgb,vec3(1.,.22,.08),.74*pain);
	ROUGHNESS = 0.81;
	SPECULAR = 0.18;
	NORMAL_MAP = texture(relief,UV).rgb;
	NORMAL_MAP_DEPTH = strength;
}
// Preserve the visor and gloves under overlapping warm lights and daylight.
void light(){
 vec3 incident = LIGHT_COLOR * ATTENUATION * max(0.,dot(NORMAL,LIGHT)) / PI;
 DIFFUSE_LIGHT += (vec3(.98)-DIFFUSE_LIGHT)*(1.-exp(-incident*1.25));
}"""
	mat.shader = shader
	for entry in [["ink","color.png"],["relief","normal.png"]]:
		var img := Image.load_from_file(DATA+entry[1])
		atlas_size = Vector2(img.get_size())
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
	_setup_grip()
	_flash_mesh()
	_process(0)
	add_child(shadow)
	shadow.setup(self,mat.get_shader_parameter("ink"),.74,1.23,.59)

func _exit_tree() -> void:
	if is_instance_valid(player) and is_instance_valid(player.avatar):
		player.avatar.visible = saved_visible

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
	fire_time = 0.0
	flash = .092
	# Keep the original ballistic socket. Only this player's visual flash follows
	# the sixteen-way art mesh. The pool replaces the binding at each activation.
	if player and player.weapon:
		var original := player.weapon.get_muzzle_socket()
		for effect in VfxPool._active.get(VfxPool3D.FX01_MUZZLE_FLASH,[]):
			if original and effect._follow==original:
				effect._bind_follow({"follow":flash_socket})
				effect.global_position = flash_socket.global_position
				effect.effect_size *= .56
				effect.lifetime = minf(.15,effect.lifetime)
				flash = 0.0

# Read the linear Cubism motion3 curves produced with these sixteen models.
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

# Separate delay and return curves keep the tips moving after the gun settles.
func _ear_flex(id: String) -> float:
	var base := lerpf(_curve("idle",id,clock),_curve("run",id,stride),run)
	var pulse := _curve("fire",id,fire_time)
	return base * (1.0-absf(pulse)) + pulse

# The trigger socket has no visible grip. The receiver and flash
# use these same node transforms, including while reloading or firing.
func _setup_grip() -> void:
	right_hand.name = "RightBallHand"
	grip_socket.name = "GripSocket"
	weapon_grip.name = "WeaponGrip"
	gun_body.name = "GunBody"
	muzzle.name = "Muzzle"
	add_child(right_hand)
	right_hand.add_child(grip_socket)
	grip_socket.add_child(weapon_grip)
	weapon_grip.add_child(gun_body)
	gun_body.add_child(muzzle)
	right_hand.basis = Basis(Vector3.RIGHT,Vector3(0,RISE,-DEPTH),Vector3(0,DEPTH,RISE).normalized())
	grip_socket.position = _local_px(_anchor(rig[0].grip) - _anchor(rig[0].hand))

func _local_px(diff: Vector2) -> Vector3:
	return Vector3(diff.x,-diff.y,0)*SCALE

func _anchor(pair: Array) -> Vector2:
	return Vector2(pair[0]+.5,pair[1]+.5)

func _shift(layer: Dictionary, weights: Dictionary, corner: int) -> Vector2:
	var delta_px := Vector2.ZERO
	for param in weights:
		if weights[param] != 0.0:
			var pair: Array = layer[param][corner]
			delta_px += Vector2(pair[0],pair[1])*float(weights[param])
	return delta_px

func _bind_grip(desc: Dictionary, keys: Dictionary, weights: Dictionary, reload_shift: Vector2) -> void:
	var hand := _anchor(desc.hand)
	var mount := _anchor(desc.grip)
	var body := _anchor(desc.receiver)
	# Translate only the hand. The child weapon inherits every translation.
	var delta_px := _shift(keys.PawGrip,weights,0) + reload_shift
	right_hand.position = _project(hand+delta_px.round(),desc.ground)
	# Extract only the linear part of the two-dimensional Cubism fire key.
	# Its translation has already been inherited from the hand.
	var fire: Array = keys.Pistol.fire
	var box: Array = desc.parts[desc.pistol_row]
	var a := Vector2(fire[0][0],fire[0][1])
	var dx := (Vector2(fire[1][0],fire[1][1])-a)*float(weights.fire)/float(box[3]-box[1])
	var dy := (Vector2(fire[3][0],fire[3][1])-a)*float(weights.fire)/float(box[4]-box[2])
	weapon_grip.basis = Basis(Vector3(1+dx.x,-dx.y,0),Vector3(-dy.x,1+dy.y,0),Vector3.BACK)
	gun_body.position = _local_px(body-mount)
	muzzle.position = _local_px(_anchor(desc.muzzle)-body)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var right := cam.global_basis.x.slide(Vector3.UP).normalized()
		if not right.is_zero_approx():
			global_basis = Basis(right, Vector3.UP, right.cross(Vector3.UP))
		cap.global_basis = cam.global_basis.orthonormalized()
	if player and not sample:
		var v := player.aim_direction.slide(Vector3.UP)
		if v.length_squared() > .0001:
			face = posmod(roundi(atan2(v.dot(global_basis.x),v.dot(global_basis.z))*8.0/PI),16)
		run = clampf(Vector2(player.velocity.x,player.velocity.z).length()*.36,0,1)
		reload_pose = sin(PI*player.get_reload_progress()) if player.is_reloading() else 0.0
		if hp > player.current_hp:
			hurt = 1.0
		hp = player.current_hp
	if not hold:
		clock += delta
		stride += delta*run
	var breath := (1.0-run)*_curve("idle","ParamBreath",clock)
	var step := _curve("run","ParamStep",stride)*run
	var bob := _curve("run","ParamBob",stride)*run
	var blink := 1.0-_curve("idle","ParamEyeLOpen",clock)
	var fire := _curve("fire","ParamFire",fire_time)
	var ear_r := _ear_flex("ParamEarR")
	var ear_l := _ear_flex("ParamEarL")
	if hold:
		breath = 0
		blink = 0
		step = 0
		bob = 0
		ear_r = 0
		ear_l = 0
	var state := [face,snappedf(breath,.1),snappedf(step,.05),snappedf(fire,.025),
		snappedf(blink,.1),snappedf(bob,.05),snappedf(ear_r,.05),snappedf(ear_l,.05),snappedf(reload_pose,.1),grip_socket.transform]
	if previous != state:
		previous = state
		_pose(state[1],state[2],state[3],state[4],state[5],state[6],state[7])
	flash_socket.position = cap.position
	if player and player.weapon and player.weapon.get_muzzle_socket():
		flash_socket.global_basis = player.weapon.get_muzzle_socket().global_basis.orthonormalized()
	cap.visible = flash>0.0
	mat.set_shader_parameter("pain",hurt)
	fire_time = minf(fire_time+delta,clips["fire"].Meta.Duration)
	flash = maxf(flash-delta,0)
	hurt = maxf(hurt-delta*6,0)

# A single sloping surface for all layers. At the paint angle each point
# projects to (x - 80, pivot - y) and the contact centre stays on the player.
func _project(pt: Vector2, pivot: float) -> Vector3:
	var rise := (152.0 - pt.y)*SCALE*RISE + .012
	var depth := (rise*PITCH_COS + (pt.y-pivot)*SCALE) / PITCH_SIN
	return Vector3((pt.x-TILE*.5)*SCALE,rise,depth)

func _pose(breath: float,step: float,recoil: float,blink: float,bob: float,ear_r: float,ear_l: float) -> void:
	var desc: Dictionary = rig[face]
	var keys: Dictionary = poses.get(desc.label,{})
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uv := PackedVector2Array()
	var order := PackedVector2Array()
	var axis := Vector3(0,DEPTH,RISE).normalized()
	var indices := PackedInt32Array()
	var vec := Vector2(sin(face*PI/8),cos(face*PI/8)*PITCH_SIN)
	var weights := {"breath":breath,"step_pos":maxf(0,step),"step_neg":maxf(0,-step),
		"fire":recoil,"blink":blink,"lift":maxf(0,bob),"land":maxf(0,-bob),
		"ear_r":ear_r,"ear_l":ear_l}
	_bind_grip(desc,keys,weights,Vector2(-vec.x*5,5)*reload_pose)
	var grip_xf := right_hand.transform*grip_socket.transform*weapon_grip.transform
	var body_xf := grip_xf*gun_body.transform
	cap.position = body_xf*muzzle.position + Vector3(0,.022,.013)
	for row in desc.parts.size():
		var info: Array = desc.parts[row]
		var part: String = info[0]
		var rect := Rect2(info[1],info[2],info[3]-info[1],info[4]-info[2])
		var start := verts.size()
		var layer: Dictionary = keys[part]
		var attached := true
		var parent_xf := Transform3D.IDENTITY
		var anchor := Vector2.ZERO
		match part:
			"PawGrip":
				parent_xf = right_hand.transform
				anchor = _anchor(desc.hand)
			"Pistol":
				parent_xf = body_xf
				anchor = _anchor(desc.receiver)
			_:
				attached = false
		for k in 4:
			var pt: Vector2 = rect.position + rect.size*CORNERS[k]
			if attached:
				verts.append(parent_xf*_local_px(pt-anchor))
			else:
				verts.append(_project(pt+_shift(layer,weights,k).round(),desc.ground))
			order.append(Vector2(row,0))
			normals.append(axis)
			tangents.append_array([1.,0.,0.,1.])
			uv.append((pt+Vector2(face,row)*TILE)/atlas_size)
		for j in [0,1,2,0,2,3]:
			indices.append(start+j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = order
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
