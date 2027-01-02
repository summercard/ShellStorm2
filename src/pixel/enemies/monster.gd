extends MeshInstance3D
## Flat screen-parallel pixel cards. Resolved skins can use independent rigid layers.
## Physics, targeting and movement stay on Enemy3D.
const DATA := "res://assets/art/pixel/"
const Shadow = preload("res://src/pixel/pixel_shadow.gd")
const Zombie = preload("res://src/pixel/enemies/zombie8.gd")
const RigBank = preload("res://src/pixel/enemies/rig_bank.gd")
var rig: Zombie
var mechanism: RigBank.Mechanism
var heading := Vector3.BACK
var detached := false
const JOINTS := [&"Core",&"Head",&"FootL",&"FootR",&"ArmL",&"ArmR"]
static var catalog: Dictionary
static var ink: Texture2D
static var relief: Texture2D
static var lit: Shader
static var meshes := {}

var sprite_id := ""
var body_width := 0.0
var body_height := 0.0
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
var flying := false

static func load_bank() -> void:
	if ink:
		return
	catalog = JSON.parse_string(FileAccess.get_file_as_string(DATA+"monsters.json"))
	ink = load(DATA+"monsters.png") as Texture2D
	relief = load(DATA+"monsters_normal.png") as Texture2D
	lit = Shader.new()
	lit.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform sampler2D ink: source_color,filter_nearest,repeat_disable;
uniform sampler2D relief: filter_nearest,repeat_disable;
uniform float dissolve = 0.0;
uniform float hurt = 0.0;
uniform float warning = 0.0;
uniform float power = 1.0;
uniform vec3 signal_low = vec3(1.);
uniform vec3 signal_high = vec3(1.);
void fragment(){
	vec4 tex=texture(ink,UV);
	if(tex.a<.5) discard;
	if (dissolve>0.0 && fract(dot(floor(UV*vec2(textureSize(ink,0))),vec2(.625,.375)))<dissolve) discard;
	vec3 rgb=mix(vec3(.09,.12,.16)*dot(tex.rgb,vec3(.23,.65,.12)),tex.rgb,power);
	int joint = clamp(int(UV2.x+.5),0,5);
	float gain = joint<3 ? signal_low[joint] : signal_high[joint-3];
	// Keep the case readable under the light, but quench the saturated
	// phosphor and bright highlights on a switched-off screen unit.
	vec3 panel = rgb*gain;
	if (gain<.22) {
		float value = dot(tex.rgb,vec3(.23,.65,.12));
		vec3 dark = vec3(.013,.018,.025)*smoothstep(.0,.036,value);
		panel = mix(dark*smoothstep(.0,.08,gain),panel,smoothstep(.08,.22,gain));
	}
	ALBEDO=mix(mix(panel,vec3(.99,.41,.04),.58*warning),vec3(1.,.24,.09),.80*hurt);
	ROUGHNESS=.87;
	SPECULAR=.12;
	NORMAL_MAP=texture(relief,UV).rgb;
	NORMAL_MAP_DEPTH=.85;
}
void light(){
    // Local light reaches the depicted volume from either side of a fixed card.
    // Preserve sun shading, distance falloff, cone cutoff and shadow attenuation.
    float ndl = dot(NORMAL,LIGHT);
    float diffuse = LIGHT_IS_DIRECTIONAL ? max(0.,ndl) : max(ndl,.12+.40*abs(ndl));
	vec3 c=LIGHT_COLOR*ATTENUATION*diffuse/PI;
	DIFFUSE_LIGHT+=(vec3(.88)-DIFFUSE_LIGHT)*(1.-exp(-c*1.3));
}"""

static func flies(id: String) -> bool:
	return id in ["egt_hollowpoint", "egt_gripmaster", "egt_gun_fairy", "egt_grenat", "egt_king_bullat", "egt_bullat", "egt_gunsinger"] or id.contains("bookllet")

func bind_sprite(id: String, height: float, with_shadow := true) -> void:
	load_bank()
	assert(catalog.has(id),id)
	sprite_id = id
	_hit_spec.clear()
	rig = RigBank.create(id,height)
	mechanism = rig as RigBank.Mechanism
	paint.set_shader_parameter("signal_low",Vector3.ONE)
	paint.set_shader_parameter("signal_high",Vector3.ONE)
	action_id = "idle"
	motion = 0.
	attack = 0.
	hurt = 0.
	power = 1.
	fall = 0.
	warning = 0.
	heading = Vector3.BACK
	var rect: Array = catalog[id].rect
	body_height = height
	body_width = height * rect[2]/rect[3]
	flying = flies(id)
	if not bones.get_parent():
		process_priority = 94
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		layers = GameDesignConfig.RENDER_LAYER_WORLD
		bones.name = "PixelSkeleton"
		add_child(bones)
		var binds := Skin.new()
		for j in JOINTS.size():
			bones.add_bone(JOINTS[j])
			bones.set_bone_rest(j, Transform3D.IDENTITY)
			binds.add_bind(j,Transform3D.IDENTITY)
		skeleton = get_path_to(bones)
		skin = binds
		paint.shader = lit
		material_override = paint
		t = float(get_instance_id()%123)*.073
		gait = t
	for j in JOINTS.size():
		if j>0:
			bones.set_bone_parent(j,-1 if rig else 0)
		bones.reset_bone_pose(j)
	paint.set_shader_parameter("ink",rig.ink if rig else ink)
	paint.set_shader_parameter("relief",rig.normal if rig else relief)
	mesh = _surface()
	extra_cull_margin = height*.55
	if is_instance_valid(shadow):
		shadow.queue_free()
		shadow = null
	if with_shadow:
		shadow = Shadow.new()
		add_child(shadow)
		shadow.setup(self,rig.ink if rig else ink,body_width*.97,body_height)
	_process(0.)

func _surface() -> ArrayMesh:
	var key := [sprite_id,body_height,rig.face if rig else -1]
	if meshes.has(key):
		return meshes[key]
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var channel := PackedVector2Array()
	var indices := PackedInt32Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var joints := PackedInt32Array()
	var weights := PackedFloat32Array()
	var parts: Array = rig.data.faces[rig.face].parts if rig else [{"joint":0}]
	for layer in parts.size():
		var item: Dictionary = parts[layer]
		var joint := int(item.joint)
		var start := vertices.size()
		for corner in [Vector2.DOWN,Vector2.ONE,Vector2.ZERO,Vector2.RIGHT]:
			if rig:
				var bounds: Array = item.box
				var pt := Vector2(bounds[0],bounds[1])
				pt += Vector2(bounds[2]-bounds[0],bounds[3]-bounds[1])*corner
				vertices.append(rig.point(pt.x,pt.y)+Vector3.BACK*layer*.0015)
				uv.append((pt+Vector2(rig.face,rig.row_offset+joint)*float(rig.data.cell))/rig.ink.get_size())
			else:
				var r: Array = catalog[sprite_id].rect
				vertices.append(Vector3((corner.x-.5)*body_width,.012+(1.-corner.y)*body_height,0.))
				uv.append((Vector2(r[0],r[1])+corner*Vector2(r[2],r[3]))/ink.get_size())
			channel.append(Vector2(joint,0.) if mechanism else Vector2.ZERO)
			normals.append(Vector3.BACK)
			tangents.append_array([1.,0.,0.,1.])
			joints.append_array([joint,0,0,0])
			weights.append_array([1.,0.,0.,0.])
		for i in [0,2,1,1,2,3]:
			indices.append(start+i)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=vertices
	a[Mesh.ARRAY_NORMAL]=normals
	a[Mesh.ARRAY_TANGENT]=tangents
	a[Mesh.ARRAY_TEX_UV]=uv
	a[Mesh.ARRAY_TEX_UV2]=channel
	a[Mesh.ARRAY_BONES]=joints
	a[Mesh.ARRAY_WEIGHTS]=weights
	a[Mesh.ARRAY_INDEX]=indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	meshes[key] = surface
	return surface

func _choose(view: int) -> void:
	if rig.face == view:
		return
	rig.select(view)
	mesh = _surface()
	if shadow:
		shadow.mesh = mesh

func _process(delta: float) -> void:
	if not is_inside_tree() or sprite_id.is_empty():
		return
	if not is_visible_in_tree() and not detached:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_basis = cam.global_basis.orthonormalized()
	if detached:
		rig.scatter(bones,global_basis,delta)
		paint.set_shader_parameter("dissolve",smoothstep(.78,Zombie.LIFETIME,rig.elapsed))
		if rig.elapsed >= Zombie.LIFETIME:
			queue_free()
		return
	paint.set_shader_parameter("hurt",hurt)
	paint.set_shader_parameter("power",lerpf(.50,1.,power) if mechanism else power)
	paint.set_shader_parameter("warning",warning)
	paint.set_shader_parameter("dissolve",fall)
	t += delta
	gait += delta*(8.+5.5*motion)
	if rig:
		if not mechanism or mechanism._death_time<0.:
			_choose(rig.quantize(heading,global_basis))
		if mechanism:
			if mechanism.breaking_up(self,bones,paint):
				if shadow and shadow.mesh!=mesh:
					shadow.material_override.set_shader_parameter("ink",paint.get_shader_parameter("ink"))
					shadow.mesh = mesh
					shadow.skin = skin
			else:
				mechanism.animate(bones,t,gait,motion,delta)
			var gain := mechanism.signal_strength
			paint.set_shader_parameter("signal_low",Vector3(gain[0],gain[1],gain[2]))
			paint.set_shader_parameter("signal_high",Vector3(gain[3],gain[4],gain[5]))
		elif power>0.:
			rig.animate(bones,t,gait,motion,delta)
		else:
			bones.reset_bone_poses()
	else:
		# One rigid layer. Only translation and light response, including on hit.
		var bob := .036*(sin(t*5.3)+1.) if flying else absf(sin(gait))*motion*.023
		var recoil := attack*.042-hurt*.027+sin(55.*t)*warning*.014
		bones.set_bone_pose_position(0,Vector3(recoil,bob,0.)*body_height*power)
	hurt = move_toward(hurt,0.,delta*6.5)
	if not _mounts.is_empty():
		_refresh_mounts()

func scatter_death(hit: Vector3) -> void:
	if rig == null or detached or not is_visible_in_tree():
		return
	var scene := get_tree().current_scene
	if scene == null or scene.is_queued_for_deletion():
		return
	# Copy the current pose before immediate kill settlement releases the actor.
	var debris = get_script().new()
	debris.name = "PixelZombieDebris" if sprite_id=="melee_chaser" else "PixelMonsterDebris"
	scene.add_child(debris)
	debris.top_level = true
	debris.global_transform = global_transform
	debris.bind_sprite(sprite_id,body_height,false)
	debris._choose(rig.face)
	debris.rig.detach(bones,hit)
	debris.extra_cull_margin = body_height*1.65
	debris.detached = true
	debris.add_to_group("enemy_death_visual_3d")
	debris._process(0.)
	visible = false

# Authored variants use the same mesh and atlas as encounter spawns. Empty for direct binding.
@export var preset_id := ""
@export var preset_height := 1.6
var action_id := "idle"
var _mounts: Array[Node3D] = []

func _ready() -> void:
	if sprite_id.is_empty() and not preset_id.is_empty():
		bind_sprite(preset_id, preset_height)

func sync_context(context: Dictionary, _blend := true) -> void:
	action_id = str(context.get("action_id",context.get("state","idle")))
	if action_id == "hurt":
		hurt = 1.0

func flash_hit() -> void:
	hurt = 1.0

func get_screen_emitter_position() -> Vector3:
	var joint := 1 if rig and rig.mask&2 else 0
	return to_global(bones.get_bone_pose(joint)*Vector3(0,body_height*.7,0))

func get_weapon_mount_points() -> Array[Node3D]:
	if _mounts.is_empty():
		for side in [-1,1]:
			var mount := Marker3D.new()
			mount.name = "WeaponLeft" if side < 0 else "WeaponRight"
			add_child(mount)
			_mounts.append(mount)
		_refresh_mounts()
	return _mounts

func _refresh_mounts() -> void:
	for i in _mounts.size():
		var hand := Vector3((float(i)-.5)*body_width*.75,.43*body_height,0)
		var joint := 4+i if rig and rig.mask & (1<<(4+i)) else 0
		_mounts[i].position = bones.get_bone_pose(joint)*hand

func get_weapon_presentation_snapshot() -> Dictionary:
	return {"mount_count":_mounts.size(),"occupied":_mounts.filter(func(m: Node3D) -> bool: return m.get_child_count()>0).size()}

# Follow the same skinned silhouette for projectile impacts. Never feed billboard yaw
# back into the movement cylinder. Depth is bounded independently from sprite pitch.
func get_hit_volume_spec() -> Array:
	var result := []
	for slice in [[1,0.,.72,.68,.48],[0,0.,.30,.50,.42],[4,-.36,.41,.19,.30],[5,.36,.41,.19,.30]]:
		var joint := int(slice[0])
		result.append({"bone":JOINTS[joint],"joint":joint,
			"anchor":Vector3(float(slice[1])*body_width,float(slice[2])*body_height,0.),
			"size":Vector3(float(slice[3])*body_width,float(slice[4])*body_height,.38*body_width)})
	return result

var _hit_spec := []

func hit_volume_transforms() -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	if _hit_spec.is_empty():
		_hit_spec = get_hit_volume_spec()
	for piece: Dictionary in _hit_spec:
		var joint := int(piece.joint)
		if rig and not (rig.mask & (1<<joint)):
			joint = 0
		var pose := bones.get_bone_global_pose(joint)
		transforms.append(Transform3D(global_basis.orthonormalized(),to_global(pose * Vector3(piece.anchor))))
	return transforms
