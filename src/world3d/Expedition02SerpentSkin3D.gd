extends Node3D
## 断灯回廊战斗白盒。脊线和护士落点由战斗控制器提供，骨骼只驱动显示。
## 蛇体沿 +Z 绑定，头向 -Z，33 m 横截面把可伤后身与前甲分开。

const SPINE := 67
const JAW := SPINE
const RIDER := SPINE + 1
const LIMBS := RIDER + 1
const NECK := LIMBS + 4
const MARROW := NECK + 1
const TENDON := MARROW + 1
const Pixel = preload("res://src/pixel/enemies/monster.gd")
const CORNERS := [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
var _geometry := []
static var _shader: Shader
const SURFACE := """
shader_type spatial;
render_mode skip_vertex_transform,cull_disabled;
uniform sampler2D ink : source_color,filter_nearest,repeat_disable;
uniform sampler2D relief : filter_nearest,repeat_disable;
uniform float exposure = 0.;
uniform float wound = -10.;
uniform float feeding = 0.;
varying vec3 flags;
void vertex(){
    flags = COLOR.rgb;
    VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX,1.)).xyz;
    VERTEX.xy += UV2;
    VERTEX.z += flags.b * 2.15;
    NORMAL = vec3(0.,0.,1.);
}
void fragment(){
    vec4 tex = texture(ink,UV);
    if (tex.a<.5) discard;
    vec3 rgb=tex.rgb;
    vec3 n=texture(relief,UV).rgb*2.-1.;
    NORMAL=normalize(n);
    float segment = round(flags.g*66.);
    float weak = exposure*step(33.,segment);
    float hit = feeding*(1.-smoothstep(.1,2.5,abs(segment-wound)));
    ALBEDO=mix(mix(rgb,vec3(1.,.51,.028),.58*weak),vec3(1.,.12,.015),clamp(.61*hit,0.,.9));
    SPECULAR=.11;
    ROUGHNESS=.84;
}
void light(){
    // Local light reaches the depicted volume from either side of a fixed card.
    // Preserve sun shading, distance falloff, cone cutoff and shadow attenuation.
    float ndl = dot(NORMAL,LIGHT);
    float diffuse = LIGHT_IS_DIRECTIONAL ? max(0.,ndl) : max(ndl,.12+.40*abs(ndl));
    vec3 l=LIGHT_COLOR*ATTENUATION*diffuse/PI;
    DIFFUSE_LIGHT+=(vec3(.94)-DIFFUSE_LIGHT)*(1.-exp(-l));
}
"""

const NECK_ROOT := Vector3(0, 0.11, -0.30)
const CLOSED := Vector3.ONE * 0.001

var nurse_only := false
var _rig := Skeleton3D.new()
var _nurse: MeshInstance3D
var _rider: Pixel
var _serpent := MeshInstance3D.new()
var _scales := ShaderMaterial.new()
var _rider_heading := Vector3.FORWARD
var _last_nurse := Vector3.ZERO


func _ready() -> void:
	_rig.name = "Skeleton3D"
	add_child(_rig)
	for i in SPINE:
		_bone("Vertebra%02d" % i, Vector3.BACK * i)
	_bone("Jaw", Vector3.ZERO, 0)
	_bone("Nurse", Vector3.ZERO)
	for i in 4:
		var side := 1.0 if i % 2 else -1.0
		var reach := 1.0 if i < 2 else -1.0
		_bone("Claw%d" % i, Vector3(side * 0.24, 0, reach * 0.26), RIDER)
	_bone("Neck", NECK_ROOT, RIDER)
	if not nurse_only:
		_bone("Marrow", Vector3.ZERO, RIDER)
		_bone("Tendon", Vector3.ZERO, RIDER)
	var skin := _rig.create_skin_from_rest_transforms()
	if not nurse_only:
		_rig.set_bone_pose_scale(MARROW, CLOSED)
		_rig.set_bone_pose_scale(TENDON, CLOSED)
	Pixel.load_bank()
	if not _shader:
		_shader = Shader.new()
		_shader.code = SURFACE
	_serpent.name = "PixelSerpent"
	_serpent.skin = skin
	_serpent.skeleton = NodePath("..")
	_rig.add_child(_serpent)
	if not nurse_only:
		_snake()
		_scales = _serpent.material_override
	# The fight still owns RIDER and all 67 spine bones. Only replace the
	# nurse skin, retaining the original card height and camera-space depth.
	var rect: Array = Pixel.catalog["serpent_rider"].rect
	var height := 3.16*float(rect[3])/float(rect[2])
	_rider = Pixel.new()
	add_child(_rider)
	_rider.bind_sprite("serpent_rider",height,false)
	if _rider.rig:
		_nurse = _rider
		process_priority = _rider.process_priority-1
	else:
		_rider.queue_free()
		_rider = null
		set_process(false)
		_nurse = MeshInstance3D.new()
		_nurse.skin = skin
		_nurse.skeleton = NodePath("..")
		_rig.add_child(_nurse)
		_begin()
		_card(_rig, RIDER, "serpent_rider", 3.16, .52, .99)
		_finish(_nurse)
	_nurse.name = "PixelRider"
	_geometry.clear()
	_serpent.visible = false
	_nurse.visible = false


func _process(_delta: float) -> void:
	if not _rider or not _rider.is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera:
		var anchor := _rig.to_global(_rig.get_bone_global_pose(RIDER).origin)
		var basis_view := camera.global_basis.orthonormalized()
		_rider.global_position = anchor+basis_view.z*2.1285-basis_view.y*(_rider.body_height*.5+.012)
		_rider.heading = global_basis*_rider_heading

func _bone(bone_name: String, offset: Vector3, parent := -1) -> void:
	var i := _rig.add_bone(bone_name)
	if parent >= 0:
		_rig.set_bone_parent(i, parent)
	_rig.set_bone_rest(i, Transform3D(Basis.IDENTITY, offset))
	_rig.reset_bone_pose(i)


func _begin() -> void:
	_geometry = []
	_geometry.resize(Mesh.ARRAY_MAX)
	_geometry[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	_geometry[Mesh.ARRAY_COLOR] = PackedColorArray()
	_geometry[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	_geometry[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	_geometry[Mesh.ARRAY_BONES] = PackedInt32Array()
	_geometry[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array()
	_geometry[Mesh.ARRAY_INDEX] = PackedInt32Array()

func _card(rig: Skeleton3D, bone: int, key: String, width: float, kind: float, depth: float,
		distance := 0.0) -> void:
	var bounds: Array = Pixel.catalog[key].rect
	var rect := Rect2(bounds[0],bounds[1],bounds[2],bounds[3])
	var size := Vector2(width, width*rect.size.y/rect.size.x)
	rect.position /= Pixel.ink.get_size()
	rect.size /= Pixel.ink.get_size()
	var anchor := rig.get_bone_global_rest(bone).origin
	var start: int = _geometry[Mesh.ARRAY_VERTEX].size()
	for uv: Vector2 in CORNERS:
		_geometry[Mesh.ARRAY_VERTEX].append(anchor)
		_geometry[Mesh.ARRAY_COLOR].append(Color(kind,distance/66.,depth))
		_geometry[Mesh.ARRAY_TEX_UV].append(rect.position+uv*rect.size)
		_geometry[Mesh.ARRAY_TEX_UV2].append((uv-Vector2(.5,.5))*size*Vector2(1,-1))
		_geometry[Mesh.ARRAY_BONES].append_array([bone,0,0,0])
		_geometry[Mesh.ARRAY_WEIGHTS].append_array([1.,0.,0.,0.])
	for index in [0,1,2,0,2,3]:
		_geometry[Mesh.ARRAY_INDEX].append(start+index)

func _finish(piece: MeshInstance3D) -> void:
	piece.mesh = ArrayMesh.new()
	piece.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_geometry)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.layers = GameDesignConfig.RENDER_LAYER_WORLD
	piece.extra_cull_margin = 4.0
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("ink",Pixel.ink)
	mat.set_shader_parameter("relief",Pixel.relief)
	piece.material_override = mat


func _snake() -> void:
	_begin()
	for i in range(66,0,-1):
		if i<55 and i%2==0:
			continue
		var t := clampf((i-54.)/12.,0.,1.)
		var diameter := lerpf(3.5,4.65,smoothstep(1.,6.,i))*(1.-.89*pow(t,1.42))
		_card(_rig,i,"serpent_tail" if i>=55 else "serpent_scale",diameter,.75,.04,i)
	_card(_rig,0,"serpent_head",5.38,.8,.95)
	_finish(_serpent)

func pose(points: PackedVector3Array, rear_open: bool, broken: bool, nurse: Vector3,
		nurse_visible: bool, jaw: float, clock: float, girth := 1.0) -> void:
	# 受击脱落或转场可发生在取食过程的任意时刻。
	if not nurse_only:
		_rig.set_bone_pose_scale(MARROW, CLOSED)
		_rig.set_bone_pose_scale(TENDON, CLOSED)
		_rig.reset_bone_pose(NECK)
	_serpent.visible = points.size() == SPINE
	_nurse.visible = nurse_visible
	if not _serpent.visible:
		_nurse.visible = false
		return
	var bounds := AABB(points[0], Vector3.ZERO)
	for i in SPINE:
		var axis := points[maxi(0, i - 1)] - points[mini(i + 1, SPINE - 1)]
		if axis.length_squared() > 0.0001:
			var up := Vector3.RIGHT if absf(axis.normalized().y) > 0.99 else Vector3.UP
			_rig.set_bone_pose_rotation(i, Basis.looking_at(axis, up).get_rotation_quaternion())
		# Only widen the cross-section. Spine spacing, rider and deck height stay fixed.
		_rig.set_bone_pose_scale(i, Vector3(girth, 1.0, 1.0 + (girth - 1.0) * 0.45 if i == 0 else 1.0))
		_rig.set_bone_pose_position(i, points[i])
		bounds = bounds.expand(points[i])
	_serpent.custom_aabb = bounds.grow(3.5 * girth)
	_rig.set_bone_pose_rotation(JAW, Quaternion(Vector3.RIGHT, -0.67 * clampf(jaw, 0, 1)))
	_scales.set_shader_parameter("exposure", 0.89 + 0.11*sin(clock*12.0) if rear_open else 0.0)
	_scales.set_shader_parameter("feeding",0.0)
	if not nurse_visible:
		return
	pose_nurse(nurse,clock,broken)

func pose_nurse(nurse: Vector3, clock: float, broken: bool, roll := 0.0) -> void:
	_nurse.visible = true
	if _rider:
		_rider.motion = .22 if broken else .9
		_rider.rig.sync_action("idle",0.,0.,0.,0.,0.)
	else:
		_nurse.custom_aabb = AABB(nurse - Vector3.ONE * 3, Vector3.ONE * 6)
	var delta := (nurse - _last_nurse).slide(Vector3.UP)
	if delta.length_squared() > 0.0002:
		_rider_heading = delta.normalized()
	_last_nurse = nurse
	_rig.set_bone_pose_position(RIDER, nurse)
	_rig.set_bone_pose_rotation(RIDER, (Basis.looking_at(_rider_heading) * Basis(Vector3.FORWARD,roll)).get_rotation_quaternion())
	for i in 4:
		var sweep := sin(clock * (2.5 if broken else 11.0) + PI * (i % 2))
		_rig.set_bone_pose_rotation(LIMBS + i, Quaternion(Vector3.UP, sweep * (0.08 if broken else 0.34)))


## 每帧由战斗层在 pose 后提供取食进度。没有自主计时，不会在击落后继续吞咽。
func ride_pose(facing: Vector3, extract: float, charged: float, roll: float, clock: float) -> void:
	if nurse_only or not _nurse.visible:
		return
	var flat := facing.slide(Vector3.UP)
	if flat.length_squared() > 0.0001:
		_rider_heading = flat.normalized()
	var frame := Basis.looking_at(_rider_heading) * Basis(Vector3.FORWARD, roll)
	var jab := smoothstep(0.09, 0.22, extract)
	var pull := smoothstep(0.38, 0.68, extract)
	var bite := smoothstep(0.70, 0.91, extract)
	var settle := smoothstep(0.86, 1.0, extract)
	var brace := jab - pull
	var lift := pull - settle
	var grip := smoothstep(0.0, 0.19, extract) - settle
	var pulse := (0.5 + 0.5 * sin(clock * 21.0)) * charged
	if _rider:
		_rider.rig.windup = grip*.42 + pulse*.4
		_rider.rig.strike = brace + bite - settle
	var height := -0.19 * brace + 0.26 * lift + 0.09 * pulse
	_rig.set_bone_pose_position(RIDER, _last_nurse + frame.y * height)
	_rig.set_bone_pose_rotation(RIDER, frame.get_rotation_quaternion())
	var pitch := -0.59 * brace + 0.55 * lift - 0.16 * pulse
	_rig.set_bone_pose_rotation(NECK, Quaternion(Vector3.RIGHT, pitch))
	var socket := Vector3(0, -0.68 - height, -1.58)
	var core := socket.lerp(Vector3(0, 0.65, -1.69), pull)
	core = core.lerp(Vector3(0, 0.39, -0.82), bite)
	for i in 4:
		var side := 1.0 if i % 2 else -1.0
		var stride := sin(clock * 13.0 + PI * (i % 2)) * (0.35 + 0.2 * absf(sin(roll)))
		var claw := Quaternion(Vector3.UP, stride)
		if i >= 2 and grip > 0.0:
			# 前爪围向同一颗髓核，后爪留在背上支撑。
			var root := _rig.get_bone_rest(LIMBS + i).origin
			var wrist := Vector3(side * 1.38, -0.58, -1.21) - root
			var target := core + Vector3(side * 0.34, -0.05, 0) - root
			claw = claw.slerp(Quaternion(wrist.normalized(), target.normalized()), grip)
		elif grip > 0.0:
			claw = claw.slerp(Quaternion(Vector3.UP, side * 0.18), grip)
		_rig.set_bone_pose_rotation(LIMBS + i, claw)
	var size := smoothstep(0.25, 0.53, extract) * (1.0 - bite)
	if size > 0.0:
		_rig.set_bone_pose_position(MARROW, core)
		_rig.set_bone_pose_scale(MARROW, Vector3.ONE * maxf(0.001, size))
	var tether := core - socket
	if tether.length_squared() > 0.002 and extract < 0.68:
		_rig.set_bone_pose_position(TENDON, socket + tether * 0.5)
		_rig.set_bone_pose_rotation(TENDON, Quaternion(Vector3.UP, tether.normalized()))
		_rig.set_bone_pose_scale(TENDON, Vector3(1, tether.length(), 1))
	_scales.set_shader_parameter("feeding",pull-bite)
	_scales.set_shader_parameter("wound",_last_nurse.z-8.55)
