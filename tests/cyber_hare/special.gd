extends Node
## Only the expedition 02 serpent and its rider use this overlay. Platform rigs stay native.
const Serpent = preload("res://src/world3d/Expedition02SerpentSkin3D.gd")
const DATA := "res://tests/cyber_hare/data/monsters"
const CORNERS := [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
var units: Dictionary = {}
var scope: Node
var _atlas: Dictionary
var _ink: ImageTexture
var _relief: ImageTexture
var _shader: Shader
var _geometry := []

const SURFACE := """
shader_type spatial;
render_mode skip_vertex_transform,cull_disabled;
uniform sampler2D ink : source_color,filter_nearest,repeat_disable;
uniform sampler2D relief : filter_nearest,repeat_disable;
uniform float heading = 1.;
uniform float exposure = 0.;
uniform float bite = 0.;
uniform float wound = -10.;
uniform float feeding = 0.;
uniform float girth = 1.;
varying vec3 flags;
void vertex(){
    flags = COLOR.rgb;
    vec2 offset = UV2 * vec2(heading,1.);
    if (flags.r > .7) {
        offset.x *= girth;
        if (flags.b > .8) offset.y *= 1. + .08*bite;
    }
    VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX,1.)).xyz;
    VERTEX.xy += offset;
    VERTEX.z += flags.b * 2.15;
    NORMAL = vec3(0.,0.,1.);
}
void fragment(){
    vec4 tex = texture(ink,UV);
    if (tex.a<.5) discard;
    vec3 rgb=tex.rgb;
    vec3 n=texture(relief,UV).rgb*2.-1.;
    n.x*=heading;
    NORMAL=normalize(n);
    float segment = round(flags.g*66.);
    float weak = exposure*step(33.,segment);
    float hit = feeding*(1.-smoothstep(.1,2.5,abs(segment-wound)));
    ALBEDO=mix(mix(rgb,vec3(1.,.51,.028),.58*weak),vec3(1.,.12,.015),clamp(.61*hit,0.,.9));
    SPECULAR=.11;
    ROUGHNESS=.84;
}
void light(){
    vec3 l=LIGHT_COLOR*ATTENUATION*max(0.,dot(NORMAL,LIGHT))/PI;
    DIFFUSE_LIGHT+=(vec3(.94)-DIFFUSE_LIGHT)*(1.-exp(-l));
}
"""

func _ready() -> void:
	process_priority = 97
	get_tree().node_added.connect(_observe)
	if not scope:
		scope = get_parent()
	for node in scope.find_children("*","Node3D",true,false):
		_observe(node)

func _observe(n: Node) -> void:
	if n is Serpent:
		_mount.call_deferred(weakref(n))

func _mount(ref: WeakRef) -> void:
	var n := ref.get_ref() as Serpent
	if not is_instance_valid(n) or not n.is_inside_tree() or units.has(n) or not scope.is_ancestor_of(n):
		return
	if not _ink:
		_atlas = JSON.parse_string(FileAccess.get_file_as_string(DATA+".json"))
		_ink = ImageTexture.create_from_image(Image.load_from_file(DATA+".png"))
		_relief = ImageTexture.create_from_image(Image.load_from_file(DATA+"_normal.png"))
		_shader = Shader.new()
		_shader.code = SURFACE
	var body := {"replaced":[],"parts":[]}
	units[n] = body
	print('INK_SPECIAL ',n.name,' ',n.global_position)
	n.tree_exiting.connect(_restore.bind(n),CONNECT_ONE_SHOT)
	_hide_layer(body, n._nurse)
	if not n.nurse_only:
		_hide_layer(body, n._serpent)
		_snake(n, body)
	_begin()
	_card(n._rig, Serpent.RIDER, "serpent_rider", 3.16, .52, .99)
	_finish(body, n._rig, "PixelRider")

func _hide_layer(body: Dictionary, node: MeshInstance3D) -> void:
	body.replaced.append([node,node.layers])
	node.layers = 0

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
	var bounds: Array = _atlas[key].rect
	var rect := Rect2(bounds[0],bounds[1],bounds[2],bounds[3])
	var size := Vector2(width, width*rect.size.y/rect.size.x)
	rect.position /= _ink.get_size()
	rect.size /= _ink.get_size()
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

func _finish(body: Dictionary, rig: Skeleton3D, title: String) -> void:
	var piece := MeshInstance3D.new()
	piece.name = title
	piece.mesh = ArrayMesh.new()
	piece.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_geometry)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.skin = rig.create_skin_from_rest_transforms()
	piece.skeleton = NodePath("..")
	piece.layers = 2
	piece.extra_cull_margin = 4.0
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("ink",_ink)
	mat.set_shader_parameter("relief",_relief)
	piece.material_override = mat
	rig.add_child(piece)
	body.parts.append(piece)

func _snake(n: Serpent, body: Dictionary) -> void:
	_begin()
	for i in range(66,0,-1):
		if i<55 and i%2==0:
			continue
		var t := clampf((i-54.)/12.,0.,1.)
		var diameter := lerpf(3.5,4.65,smoothstep(1.,6.,i))*(1.-.89*pow(t,1.42))
		_card(n._rig,i,"serpent_tail" if i>=55 else "serpent_scale",diameter,.75,.04,i)
	_card(n._rig,0,"serpent_head",5.38,.8,.95)
	_finish(body,n._rig,"PixelSerpent")

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var right := camera.global_basis.x
	for n: Serpent in units:
		var body: Dictionary = units[n]
		var rider: MeshInstance3D = body.parts.back()
		rider.visible = n._nurse.visible
		rider.custom_aabb = n._nurse.custom_aabb
		rider.material_override.set_shader_parameter("heading",-1.0 if n._rider_heading.dot(right)<0 else 1.0)
		if not n.nurse_only:
			var serpent: MeshInstance3D = body.parts.front()
			serpent.visible = n._serpent.visible
			serpent.custom_aabb = n._serpent.custom_aabb
			var mat: ShaderMaterial = serpent.material_override
			var facing: Vector3 = -n._rig.get_bone_global_pose(0).basis.z
			mat.set_shader_parameter("heading",-1.0 if facing.dot(right)<0 else 1.0)
			mat.set_shader_parameter("girth",n._rig.get_bone_pose_scale(0).x)
			mat.set_shader_parameter("bite",absf(n._rig.get_bone_pose_rotation(Serpent.JAW).x)*3.)
			for key in ["exposed","wound_z","feeding"]:
				var value: Variant = n._scales.get_shader_parameter(key)
				mat.set_shader_parameter({"exposed":"exposure","wound_z":"wound"}.get(key,key),value)

func _restore(n: Node3D) -> void:
	if not units.has(n):
		return
	for entry in units[n].replaced:
		if is_instance_valid(entry[0]):
			entry[0].layers = entry[1]
	for part in units[n].parts:
		if is_instance_valid(part):
			part.queue_free()
	units.erase(n)

func _exit_tree() -> void:
	for n in units.keys():
		_restore(n)
