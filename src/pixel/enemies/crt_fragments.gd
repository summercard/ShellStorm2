extends RefCounted
## One rigid skinned surface for the seven pre-authored shell/glass pairs.
## The source and its shadow swap together on the tenth frame of powered death.
const COLOR := "res://assets/art/pixel/ensemble/crt_break.png"
const NORMAL := "res://assets/art/pixel/ensemble/crt_break_n.png"
const PIECES := 14
const START := [Vector2(0.,-19.), Vector2(-24.,-5.), Vector2(23.,-3.),
	Vector2(-17.,16.), Vector2(19.,17.), Vector2(-2.,29.), Vector2(0.,3.)]
static var _meshes := {}
var _unit: float
var _center: Vector3

func attach(target: MeshInstance3D, bones: Skeleton3D, material: ShaderMaterial,
		unit: float, center: Vector3) -> bool:
	if not ResourceLoader.exists(COLOR) or not ResourceLoader.exists(NORMAL):
		return false
	var color := load(COLOR) as Texture2D
	var relief := load(NORMAL) as Texture2D
	if not color or not relief or color.get_size()!=Vector2(448,128) or color.get_size()!=relief.get_size():
		return false
	_unit = unit
	_center = center
	if not _meshes.has(unit):
		_meshes[unit] = _surface()
	var skin := Skin.new()
	for id in PIECES:
		if id>=bones.get_bone_count():
			bones.add_bone("Debris%d"%id)
			bones.set_bone_rest(id,Transform3D.IDENTITY)
		skin.add_bind(id,Transform3D.IDENTITY)
	target.skin = skin
	target.mesh = _meshes[unit]
	target.extra_cull_margin = _unit*148.
	material.set_shader_parameter("ink", color)
	material.set_shader_parameter("relief", relief)
	material.set_shader_parameter("signal_low",Vector3.ONE)
	material.set_shader_parameter("signal_high",Vector3.ONE)
	return true

func _surface() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var channel := PackedVector2Array()
	var indices := PackedInt32Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var joints := PackedInt32Array()
	var weights := PackedFloat32Array()
	for id in PIECES:
		var start := vertices.size()
		for corner in [Vector2.DOWN,Vector2.ONE,Vector2.ZERO,Vector2.RIGHT]:
			vertices.append(Vector3(corner.x-.5,.5-corner.y,0.)*64.*_unit)
			uv.append((Vector2(id%7,floori(id/7.))+corner)/Vector2(7.,2.))
			channel.append(Vector2.ZERO)
			normals.append(Vector3.BACK)
			tangents.append_array([1.,0.,0.,1.])
			joints.append_array([id,0,0,0])
			weights.append_array([1.,0.,0.,0.])
		for i in [0,2,1,1,2,3]:
			indices.append(start+i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = channel
	arrays[Mesh.ARRAY_BONES] = joints
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result

func sample(bones: Skeleton3D, age: float) -> void:
	for id in PIECES:
		var channel := id%7
		var glass := id>=7
		var side := -1. if id%2==0 else 1.
		var spin := side*(4.2+.62*channel)
		var landing := (channel*.898+(0.43 if glass else 0.))
		var radius := 71. if glass else 46.
		var end := Vector2(radius*sin(landing),-32.+radius*.48*cos(landing))
		var start: Vector2 = START[channel]
		var time := age/(.44+float((id*5)%7)*.052)
		var progress := clampf(time,0.,1.)
		var hop := clampf((time-1.)/.41,0.,1.)
		var slide := progress*.91+hop*.09
		var pos := start.lerp(end,slide)
		pos.y += (118.+channel*13.)*progress*(1.-progress)+26.*hop*(1.-hop)
		pos.y = maxf(pos.y,-_center.y/_unit+(15. if glass else 21.))
		bones.set_bone_pose_position(id,_center+Vector3(pos.x,pos.y,0.)*_unit+Vector3.BACK*id*.0015)
		bones.set_bone_pose_rotation(id,Quaternion(Vector3.BACK,spin*slide))
