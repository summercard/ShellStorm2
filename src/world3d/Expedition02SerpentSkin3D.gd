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
const SIDES := 40
const SCALE_SHADER := preload("res://assets/shaders/expedition02_serpent_skin.gdshader")
const NECK_ROOT := Vector3(0, 0.11, -0.30)
const CLOSED := Vector3.ONE * 0.001

var nurse_only := false
var _rig := Skeleton3D.new()
var _nurse := MeshInstance3D.new()
var _serpent := MeshInstance3D.new()
var _scales := ShaderMaterial.new()
var _features := StandardMaterial3D.new()
var _cloth := StandardMaterial3D.new()
var _sphere: Array
var _box: Array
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
	var ball := SphereMesh.new()
	ball.radial_segments = 10
	ball.rings = 5
	_sphere = ball.get_mesh_arrays()
	_box = BoxMesh.new().get_mesh_arrays()
	_serpent.name = "Serpent"
	_nurse.name = "Nurse"
	for part in [_serpent, _nurse]:
		part.skin = skin
		part.mesh = ArrayMesh.new()
		part.skeleton = NodePath("..")
		_rig.add_child(part)
	_cloth.emission_enabled = true
	var lights := StandardMaterial3D.new()
	for mat in [_features, _cloth, lights]:
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.64
	lights.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if not nurse_only:
		_scales.shader = SCALE_SHADER
		var hide := _surface(_scales)
		var features := _surface(_features)
		var eyes := _surface(lights)
		_body(hide)
		_head(features, eyes)
		for section in [hide, features, eyes]:
			section.commit(_serpent.mesh)
	var costume := _surface(_cloth)
	var highlights := _surface(lights)
	_attendant(costume, highlights)
	costume.commit(_nurse.mesh)
	highlights.commit(_nurse.mesh)
	_sphere.clear()
	_box.clear()
	_serpent.visible = false
	_nurse.visible = false


func _bone(bone_name: String, offset: Vector3, parent := -1) -> void:
	var i := _rig.add_bone(bone_name)
	if parent >= 0:
		_rig.set_bone_parent(i, parent)
	_rig.set_bone_rest(i, Transform3D(Basis.IDENTITY, offset))
	_rig.reset_bone_pose(i)


func _surface(mat: Material) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	return st


## 颌骨和五官用刚性权重，躯干在相邻脊椎间插值。
func _weight(st: SurfaceTool, bone: int, frac := 0.0) -> void:
	st.set_bones(PackedInt32Array([bone, bone + 1 if frac > 0 else bone, 0, 0]))
	st.set_weights(PackedFloat32Array([1.0 - frac, frac, 0.0, 0.0]))


func _piece(st: SurfaceTool, bone: int, center: Vector3, size: Vector3, tint: Color,
		rotation := Vector3.ZERO, box := false) -> void:
	var shape := _box if box else _sphere
	var vertices: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = shape[Mesh.ARRAY_INDEX]
	var orient := Basis.from_euler(rotation)
	var first := int(st.get_meta("offset", 0))
	st.set_meta("offset", first + vertices.size())
	_weight(st, bone)
	st.set_color(tint)
	for i in vertices.size():
		st.set_normal(orient * (normals[i] / size).normalized())
		st.add_vertex(center + orient * (vertices[i] * size))
	for i in indices:
		st.add_index(first + i)


## Skull, neck, trunk and tail share vertices. Each ring is a sample of a
## longitudinal profile, never a separate plate. Duplicate only the belly UV seam.
func _body(st: SurfaceTool) -> void:
	# z, half width, half height, vertical centre. Blunt snout, broad temples,
	# constricted neck, a long load-bearing dorsal surface, then a tapered tail.
	var rings: Array[Vector4] = [
		Vector4(-2.70,.04,.05,.17), Vector4(-2.63,.53,.20,.20),
		Vector4(-2.43,.91,.39,.28), Vector4(-2.03,1.25,.51,.35),
		Vector4(-1.54,1.54,.62,.43), Vector4(-1.03,1.88,.76,.49),
		Vector4(-.48,2.21,.90,.48), Vector4(.12,2.34,1.08,.38),
		Vector4(.62,2.18,1.13,.24), Vector4(1.18,1.87,1.11,.13),
		Vector4(1.84,1.69,1.09,.07), Vector4(2.42,1.73,1.15,.03)]
	for j in range(8,199):
		var z := j/3.0
		var muscle := smoothstep(2.1,5.5,z)
		var taper := 1.0 - 0.998*pow(clampf((z-54.0)/12.0,0,1),1.42)
		rings.append(Vector4(z,(1.71+.68*muscle)*taper,(1.15+.16*muscle)*taper,0.0))
	for j in rings.size():
		var profile := rings[j]
		var z := profile.x
		var delta := rings[mini(j+1,rings.size()-1)] - rings[maxi(j-1,0)]
		var bone_z := maxf(z,0.0)
		_weight(st, floori(bone_z), fmod(bone_z,1.0))
		for i in SIDES + 1:
			var u := float(i)/SIDES
			var angle := (u-.5)*TAU+PI*.5
			var x := cos(angle)
			var y := sin(angle)
			var slope := Vector3(delta.y*x,delta.z*y+delta.w,delta.x)
			var tangent := Vector3(-profile.y*y,profile.z*x,0)
			st.set_normal(tangent.cross(slope).normalized())
			st.set_uv(Vector2(u,z))
			st.add_vertex(Vector3(x*profile.y,y*profile.z+profile.w,z))
			if j>0 and i>0:
				var k := j*(SIDES+1)+i
				var above := k-SIDES-1
				for idx in [k-1,k,above,above,above-1,k-1]:
					st.add_index(idx)


func _head(st: SurfaceTool, eyes: SurfaceTool) -> void:
	# Lower jaw rotates around the hinge below the temples. A thin dark palate
	# and recessed slit eyes keep the silhouette legible at a steep angle.
	_piece(st,JAW,Vector3(0,-.43,-1.02),Vector3(2.42,.56,3.19),Color("797662"))
	_piece(st,JAW,Vector3(0,-.20,-1.14),Vector3(2.29,.26,2.93),Color("421725"))
	_piece(st,0,Vector3(0,-.09,-1.24),Vector3(2.47,.21,2.77),Color("28131e"))
	for flank in [-1.0,1.0]:
		var x: float = flank
		var tilt := Vector3(-.16,.50*x,-.33*x)
		_piece(st,0,Vector3(1.28*x,.917,-1.18),Vector3(.62,.25,.91),Color("151e20"),tilt)
		_piece(st,0,Vector3(1.13*x,1.07,-1.12),Vector3(.42,.22,1.23),Color("666956"),tilt)
		_piece(eyes,0,Vector3(1.34*x,1.023,-1.26),Vector3(.31,.19,.48),Color("ef982c"),tilt)
		_piece(eyes,0,Vector3(1.35*x,1.101,-1.27),Vector3(.068,.086,.36),Color("170b08"),tilt)
		_piece(st,0,Vector3(.55*x,.604,-2.315),Vector3(.16,.095,.26),Color("141613"),tilt)
		_piece(st,0,Vector3(.83*x,-.34,-2.07),Vector3(.18,.94,.21),Color("dad2b2"),Vector3(.28,0,-.13*x))
		for h in 4:
			_piece(st,0,Vector3(x*(1.02+h*.16),.112,-2.10+h*.266),Vector3(.108,.134,.133),Color("231920"))


func _attendant(st: SurfaceTool, lights: SurfaceTool) -> void:
	_piece(st, RIDER, Vector3.ZERO, Vector3(1.1, 0.88, 1.75), Color("441c67"))
	_piece(st, NECK, Vector3(0, 0.23, -0.53), Vector3(0.97, 1.02, 1.02), Color("241430"))
	_piece(lights, NECK, Vector3(0, 0.76, -0.35), Vector3(1.06, 0.33, 0.72), Color("ffeefe"), Vector3.ZERO, true)
	_piece(lights, NECK, Vector3(0, 0.93, -0.35), Vector3(0.6, 0.04, 0.18), Color("dd153b"), Vector3.ZERO, true)
	_piece(lights, NECK, Vector3(0, 0.93, -0.35), Vector3(0.18, 0.05, 0.57), Color("dd153b"), Vector3.ZERO, true)
	for x in [-0.21, 0.21]:
		_piece(lights, NECK, Vector3(x, 0.45, -0.94), Vector3(0.27, 0.23, 0.22), Color("ff54de"))
	if not nurse_only:
		# 同一张蒙皮内，髓核由两爪拔出，髓丝留在鳞间直到绷断。
		_piece(lights, MARROW, Vector3.ZERO, Vector3(0.70, 0.66, 0.72), Color("c7ff41"))
		_piece(lights, MARROW, Vector3(0, 0.21, 0.03), Vector3(0.48, 0.39, 0.47), Color("ffffcb"))
		_piece(lights, TENDON, Vector3.ZERO, Vector3(0.15, 1.0, 0.15), Color("f2e44d"))
	for i in 4:
		var x := 1.0 if i % 2 else -1.0
		var z := 1.0 if i < 2 else -1.0
		var elbow := Vector3(x * 1.02, 0.36, z * 0.61)
		var hand := Vector3(x * 1.38, -0.58, z * 1.21)
		var anchor := _rig.get_bone_rest(LIMBS + i).origin
		for a in [anchor, hand]:
			var axis: Vector3 = elbow - a
			_piece(st, LIMBS + i, (elbow + a) * 0.5, Vector3(0.23, axis.length() + 0.15, 0.23),
				Color("bf7ae9"), Basis(Quaternion(Vector3.UP, axis.normalized())).get_euler(), true)
		_piece(st, LIMBS + i, elbow, Vector3.ONE * 0.32, Color("fde3fe"))
		_piece(st, LIMBS + i, hand, Vector3(0.24, 0.27, 0.57), Color("fccafb"))


func pose(points: PackedVector3Array, rear_open: bool, broken: bool, nurse: Vector3,
		nurse_visible: bool, jaw: float, clock: float, girth := 1.0) -> void:
	# 受击脱落或转场可发生在取食过程的任意时刻。
	if not nurse_only:
		_rig.set_bone_pose_scale(MARROW, CLOSED)
		_rig.set_bone_pose_scale(TENDON, CLOSED)
		_rig.reset_bone_pose(NECK)
		_cloth.emission = Color.BLACK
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
	_scales.set_shader_parameter("exposed", 0.89 + 0.11*sin(clock*12.0) if rear_open else 0.0)
	_scales.set_shader_parameter("feeding",0.0)
	if not nurse_visible:
		return
	pose_nurse(nurse,clock,broken)

func pose_nurse(nurse: Vector3, clock: float, broken: bool, roll := 0.0) -> void:
	_nurse.visible = true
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
	_scales.set_shader_parameter("wound_z",_last_nurse.z-8.55)
	_cloth.emission = Color("c1ff39") * (0.57 * (bite - settle) + 0.36 * charged + 0.44 * pulse)
