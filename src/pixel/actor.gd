extends MeshInstance3D
## Shared sixteen-way player/NPC art meshes. World-space light, shadow and camera-relative facing.
const Weapons := preload("res://src/pixel/pixel_weapons.gd")
const DATA := "res://assets/art/pixel/"
const TILE := 160.0
const SCALE := 1.23 / 110.0
const PITCH_SIN := 0.866025404
const PITCH_COS := 0.5
const RISE := 0.90
const DEPTH := (1.0 - RISE*PITCH_COS) / PITCH_SIN
const CORNERS := [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
var shadow := preload("res://src/pixel/pixel_shadow.gd").new()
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
var actor: Node3D
var gun_id := ""
var weapon_size := Vector2.ONE
var swing := 0.0
var pose := ""
var facing_override := Vector3.ZERO
var tint := {}
var ears := true
var hat := "bunny_ears"
var glasses := "electronic_mask"
var cinematic_screen_power := 1.0:
	set(value):
		cinematic_screen_power = value
		mat.set_shader_parameter("mask_power",value)
var glass_reflection_strength := .32:
	set(value):
		glass_reflection_strength = value
		mat.set_shader_parameter("mask_glass",value)
var expression := "neutral"
var lean := 0.0
var compression := 1.0
var preview := false
var show_shadow := true
var hold := false
var previous := []
var right_hand := Node3D.new()
var grip_socket := Marker3D.new()
var weapon_grip := Node3D.new()
var gun_body := Node3D.new()
var muzzle := Marker3D.new()
var flash_socket := Marker3D.new()
static var _shader: Shader
var hp := 0
var hurt := 0.0

func _ready() -> void:
	player = actor as Player3D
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
	if not _shader:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
uniform sampler2D ink : source_color, filter_nearest, repeat_disable;
uniform sampler2D relief : filter_nearest, repeat_disable;
uniform float strength = 1.0;
uniform sampler2D gun : source_color, filter_nearest, repeat_disable;
uniform sampler2D gun_relief : filter_nearest, repeat_disable;
uniform int hat_id = 0;
uniform int glasses_id = 0;
uniform float mask_power = 1.;
uniform float mask_glass = .32;
uniform float movie_weight = 0.;
uniform sampler2D movie_frame: source_color, filter_nearest, repeat_disable;
uniform int mood = 0;
uniform float pain = 0.0;
// Project every layer on the same plane. Only the depth test needs an
// ordering offset. Perspective and near-plane shifts must not split edges.
void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.));
	clip.z += UV2.x * .00000044 * clip.w;
	POSITION = clip;
}
void fragment() {
	bool weapon = abs(UV2.y-1.)<.1;
	vec4 tex = weapon ? texture(gun,UV) : texture(ink,UV);
	tex.rgb *= COLOR.rgb;
	if (UV2.y > 1.5 && UV2.y < 2.5) {
		vec2 local = mod(floor(UV*vec2(textureSize(ink,0))),160.) - vec2(80.,50.);
		if (local.y>22. && tex.r<.12 && tex.b<.30) {
			vec2 screen = clamp((local-vec2(-22.,24.))/vec2(44.,23.),vec2(0.),vec2(1.));
			tex.rgb *= .84+.5*mask_glass;
			if (movie_weight>0.) tex.rgb=mix(tex.rgb,texture(movie_frame,screen).rgb,movie_weight);
		}
		if (hat_id>=2 && local.y < 16. - abs(local.x)*.08) {
			vec3 fabric = hat_id==2 ? vec3(.08,.33,.28) : (hat_id==3 ? vec3(1.,.53,.04) : vec3(.21,.25,.43));
			tex.rgb *= fabric * (local.y>12.? .50 : 1.);
			if (hat_id==3 && abs(local.x)<3.) tex.rgb *= 1.6;
		}
		if (glasses_id>=2 && tex.r<.13 && tex.b<.24 && local.y>22.) {
			if (glasses_id==4) tex.rgb+=vec3(.01,.16,.2);
			if (glasses_id==3 && abs(local.x)>3.) tex.rgb+=vec3(.08,.04,.23);
			if (glasses_id==2 && local.x>0.) tex.rgb+=vec3(.13,.1,.01);
		}
	} else if (UV2.y>2.5 && mood!=0) {
		tex.rgb=COLOR.rgb;
	}
	if (tex.a < 0.5) {discard;}
	if (UV2.y>2.5) tex.rgb*=mask_power * (1.-movie_weight);
	ALBEDO = mix(tex.rgb,vec3(1.,.22,.08),.74*pain);
	ROUGHNESS = 0.81;
	SPECULAR = 0.18;
	NORMAL_MAP = weapon ? texture(gun_relief,UV).rgb : texture(relief,UV).rgb;
	NORMAL_MAP_DEPTH = strength;
}
// Preserve the visor and gloves under overlapping warm lights and daylight.
void light(){
 vec3 incident = LIGHT_COLOR * ATTENUATION * max(0.,dot(NORMAL,LIGHT)) / PI;
 DIFFUSE_LIGHT += (vec3(.98)-DIFFUSE_LIGHT)*(1.-exp(-incident*1.25));
}"""
	mat.shader = _shader
	var ink := preload("res://assets/art/pixel/color.png")
	atlas_size = Vector2(ink.get_size())
	mat.set_shader_parameter("ink", ink)
	mat.set_shader_parameter("relief", preload("res://assets/art/pixel/normal.png"))
	mat.set_shader_parameter("gun", Weapons.color())
	mat.set_shader_parameter("gun_relief", Weapons.normal())
	weapon_size = Vector2(Weapons.color().get_size())
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = 2
	process_priority = 95
	mesh = ArrayMesh.new()
	_setup_grip()
	flash_socket.name = "Flash"
	add_child(flash_socket)
	if player:
		hp = player.current_hp
	_process(0)
	if show_shadow:
		add_child(shadow)
		shadow.setup(self, mat.get_shader_parameter("ink"), .74, 1.23, .59)
		shadow.set_weapon_texture(Weapons.color())
	else:
		shadow.free()

func set_expression(id: String) -> void:
	expression = id
	var entry := CharacterExpressionCatalog.get_definition(id)
	tint["Eyes"] = Color.WHITE if id == "neutral" else entry.get("color",Color.WHITE)
	previous.clear()

func fire(_count := 1) -> void:
	fire_time = 0.0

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
	grip_socket.position = _local_px(mount-hand)
	gun_body.rotation.z = swing

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var right := cam.global_basis.x.slide(Vector3.UP).normalized()
		if not right.is_zero_approx():
			var yaw := atan2(-right.z,right.x) - get_parent_node_3d().global_rotation.y
			var size := 1.0 if not player else 1.0 / Player3D.DEFAULT_BASE_SIZE_MULTIPLIER
			basis = Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,lean)*Basis.from_scale(Vector3(1,compression,1)*size)
	if actor and not preview:
		var v := facing_override if not facing_override.is_zero_approx() else -actor.global_basis.z
		if player and pose.is_empty():
			v = player.aim_direction.slide(Vector3.UP)
		if v.length_squared() > .0001:
			face = posmod(roundi(atan2(v.dot(global_basis.x),v.dot(global_basis.z))*8.0/PI),16)
	if player:
		run = clampf(Vector2(player.velocity.x,player.velocity.z).length()*.36,0,1) if pose.is_empty() else 0.0
		reload_pose = sin(PI*player.get_reload_progress()) if player.is_reloading() else 0.0
		if hp > player.current_hp:
			hurt = 1.0
		hp = player.current_hp
		var current := player.weapon
		gun_id = current.gun_id if current and not player.weapon_holstered and current.visible and player.current_hp > 0 and pose.is_empty() else ""
		swing = 0.0
		if player.melee_combat:
			var action := player.melee_combat.get_snapshot()
			if action.get("active",false):
				var t := float(action.get("phase_progress",0.0))
				var angle := 0.0
				match str(action.get("phase","")):
					"windup","charge": angle = t
					"active","strike": angle = lerpf(1.0,-1.0,t)
					"recovery","recover": angle = t-1.0
					_: angle = sin(t*PI)*1.3
				swing = snappedf(angle * (1.0 if face<8 else -1.0),.05)
	if not hold:
		clock += delta
		stride += delta*run
	var breath := (1.0-run)*_curve("idle","ParamBreath",clock)
	var step := _curve("run","ParamStep",stride)*run
	var bob := _curve("run","ParamBob",stride)*run
	var blink := 1.0-_curve("idle","ParamEyeLOpen",clock)
	var fire := _curve("fire","ParamFire",fire_time)
	var ear_r := _ear_flex("ParamEarR")
	if expression in ["happy","angry","sad","love"]:
		blink = maxf(blink,.84)
	var ear_l := _ear_flex("ParamEarL")
	if hold:
		breath = 0
		blink = 0
		step = 0
		bob = 0
		ear_r = 0
		ear_l = 0
	var state := [face,snappedf(breath,.1),snappedf(step,.05),snappedf(fire,.025),
		snappedf(blink,.1),snappedf(bob,.05),snappedf(ear_r,.05),snappedf(ear_l,.05),snappedf(reload_pose,.1),gun_id,swing,pose]
	if previous != state:
		previous = state
		mat.set_shader_parameter("hat_id", ["bunny_ears","none","field_cap","hard_hat","sealed_hood"].find(hat))
		mat.set_shader_parameter("glasses_id", ["electronic_mask","none","mono_lens","dual_goggles","wide_visor"].find(glasses))
		mat.set_shader_parameter("mood",int(expression!="neutral"))
		_pose(state[1],state[2],state[3],state[4],state[5],state[6],state[7])

	if player and player.weapon and player.weapon.get_muzzle_socket():
		flash_socket.global_basis = player.weapon.get_muzzle_socket().global_basis.orthonormalized()
	mat.set_shader_parameter("pain",hurt)
	fire_time = minf(fire_time+delta,clips["fire"].Meta.Duration)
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
	var colors := PackedColorArray()
	var axis := Vector3(0,DEPTH,RISE).normalized()
	var indices := PackedInt32Array()
	var vec := Vector2(sin(face*PI/8),cos(face*PI/8)*PITCH_SIN)
	var weights := {"breath":breath,"step_pos":maxf(0,step),"step_neg":maxf(0,-step),
		"fire":recoil,"blink":blink,"lift":maxf(0,bob),"land":maxf(0,-bob),
		"ear_r":ear_r,"ear_l":ear_l}
	_bind_grip(desc,keys,weights,Vector2(-vec.x*5,5)*reload_pose)
	var grip_xf := right_hand.transform*grip_socket.transform*weapon_grip.transform
	var body_xf: Transform3D
	var frame: Dictionary = Weapons.frame(gun_id,face) if Weapons.has(gun_id) else {}
	# Place the trigger against the top of the floating hand. Keep the
	# receiver and muzzle on the same transform for long and short weapons.
	if not frame.is_empty() and gun_id not in ["bp_baseball_bat","bp_waraxe","bp_greatblade"]:
		gun_body.position = _local_px(Vector2(0,-7))
	else:
		gun_body.position = Vector3.ZERO
	body_xf = grip_xf*gun_body.transform
	muzzle.position = _local_px(frame.get("muzzle",Vector2.ZERO))
	flash_socket.position = body_xf*muzzle.position + Vector3(0,.022,.013)
	for row in desc.parts.size():
		var info: Array = desc.parts[row]
		var part: String = info[0]
		var rect := Rect2(info[1],info[2],info[3]-info[1],info[4]-info[2])
		if part=="Eyes" and glasses=="none":
			continue
		if part.begins_with("Ear") and not ears:
			continue
		if part=="Pistol":
			if frame.is_empty():
				continue
			rect = frame.rect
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
				anchor = rect.position - Vector2(frame.origin)
			_:
				attached = false
		for k in 4:
			var pt: Vector2 = rect.position + rect.size*CORNERS[k]
			if attached:
				verts.append(parent_xf*_local_px(pt-anchor))
			else:
				verts.append(_project(pt+_shift(layer,weights,k).round(),desc.ground))
			order.append(Vector2(row,{"Pistol":1,"Head":2,"Eyes":3}.get(part,0)))
			colors.append(tint.get(part,Color.WHITE))
			normals.append(axis)
			tangents.append_array([1.,0.,0.,1.])
			uv.append(pt/weapon_size if part=="Pistol" else (pt+Vector2(face,row)*TILE)/atlas_size)
		for j in [0,1,2,0,2,3]:
			indices.append(start+j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = order
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
