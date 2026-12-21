extends Node3D
## Independent trial geometry. Same XZ coordinates as the switch logic and route map.
const ISOLATION_ART := preload("res://scenes/Expedition02SerpentIsolation3D.tscn")
const GARAGE_ART := preload("res://scenes/Expedition02SerpentGarage3D.tscn")
const MINT := Color("77ffe2")
const GOLD := Color("ffc35c")
const RED := Color("ff6247")
const PLUM := Color("e980ff")
const LIME := Color("c6f642")
var ward := Node3D.new()
var garage := Node3D.new()
var west_bank: Node3D
var east_bank: Node3D
var mats: Dictionary = {}
var shades: Array[MeshInstance3D] = []

var sensors: Array[MeshInstance3D] = []
var sign_a: Label3D
var sign_b: Label3D
var crash: Array[MeshInstance3D] = []
var stripe: MeshInstance3D
var exit: MeshInstance3D

func mat(color: Color, lit := false) -> StandardMaterial3D:
	var key := color.to_html() + str(lit)
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.83
	if lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats[key] = m
	return m

func box(root: Node3D, p: Vector3, size: Vector3, color: Color, lit := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat(color, lit)
	root.add_child(part)
	part.position = p
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part

func ring(at: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var m := TorusMesh.new()
	m.outer_radius = radius
	m.inner_radius = maxf(0.01, radius - 0.12)
	m.ring_segments = 6
	m.rings = 40
	part.mesh = m
	part.material_override = mat(color, true)
	add_child(part)
	part.position = at
	return part

func caption(root: Node3D, p: Vector3, s: String, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = s
	label.modulate = color
	label.pixel_size = 0.014
	label.font_size = 48
	label.outline_size = 9
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(label)
	label.position = p
	return label

## 两层共用的地面和墙柱碰撞，独立于视觉网格。
func _solid(root: Node3D, p: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	body.position = p
	root.add_child(body)


func enclosure(root: Node3D, w: float, h: float) -> void:
	_solid(root, Vector3(23,-0.16,34.5), Vector3(w,0.32,h))
	for side in [-1,1]:
		_solid(root, Vector3(23,6,34.5+side*(h/2+0.25)), Vector3(w+1,12,0.5))
		_solid(root, Vector3(23+side*(w/2+0.25),6,34.5), Vector3(0.5,12,h))


var _environment := Environment.new()

func _ready() -> void:
	var sky := WorldEnvironment.new()
	var env := _environment
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("07191f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c6dde2")
	env.ambient_light_energy = 0.24
	sky.environment = env
	add_child(sky)
	ward.name = "Isolation"
	garage.name = "Garage"
	add_child(ward)
	add_child(garage)
	garage.position.y = -6
	garage.hide()
	var ward_art := ISOLATION_ART.instantiate() as Node3D
	ward.add_child(ward_art)
	west_bank = ward_art.get_node("WestLights") as Node3D
	east_bank = ward_art.get_node("EastLights") as Node3D
	garage.add_child(GARAGE_ART.instantiate())
	# Retain authored rigs for later relighting. Neither rig renders during this pass.
	for bank in [west_bank,east_bank,garage.get_node("WardArt/Lighting")]:
		bank.hide()
	for lamp in garage.find_children("*","Light3D",true,false):
		lamp.hide()
	enclosure(ward,51,74)
	for side in [-1,1]:
		shades.append(box(ward,Vector3(23+side*14,0.012,34.5),Vector3(23,0.008,74),Color("05091ab9"),true))
	for x in [11.5,34.5]:
		for z in [11.5,34.5,57.5]:
			var center := Vector3(x,6,z)
			_solid(ward,center,Vector3(18,12,18))
	for z in [23,46]:
		var s := caption(ward,Vector3(23,0.3,z),"",GOLD)
		if z==46:
			sign_a=s
		else:
			sign_b=s
		for x in [0,46]:
			sensors.append(box(ward,Vector3(x,0.025,z),Vector3(4.85,0.035,0.24),GOLD,true))
	stripe = box(ward,Vector3(23,0.024,23),Vector3(50,0.02,4.45),Color("ffc66336"),true)
	for i in 24:
		var block := box(self,Vector3.ZERO,Vector3(1.2+i%4,0.38,1.7),Color("687778"))
		block.hide()
		crash.append(block)
	_build_basement_collision()
	exit = box(garage,Vector3(14,0.07,-2.3),Vector3(7,0.1,0.84),RED,true)
	caption(garage,Vector3(14,2.6,-2.6),"B2   /   EXIT",MINT)

## 反噬在东西向横廊内完成。玩家落地后沿南北向主廊直达原出口。
## 墙段、立柱直接读取场景布置，避免手调位置后留下隐形碰撞。
# Keep the hospital kit unchanged outside the lower tunnel.
var _cement: StandardMaterial3D

func cement(pier: Node3D) -> void:
	if not _cement:
		_cement = StandardMaterial3D.new()
		var aggregate := FastNoiseLite.new()
		aggregate.frequency = .092
		var surface := NoiseTexture2D.new()
		surface.width = 256
		surface.height = 256
		surface.noise = aggregate
		surface.seamless = true
		surface.color_ramp = Gradient.new()
		surface.color_ramp.colors = PackedColorArray([Color("a7a69c"),Color("f4f1de")])
		_cement.albedo_texture = surface
		_cement.roughness = .97
		_cement.uv1_triplanar = true
		_cement.uv1_scale = Vector3(.68,2.5,.68)
	for part in pier.find_children("*","MeshInstance3D",true,false):
		part.material_override = _cement

func _build_basement_collision() -> void:
	var art := garage.get_node("WardArt")
	_solid(garage,Vector3(14,-0.16,21),Vector3(95,0.32,15))
	for direction in [-1,1]:
		_solid(garage,Vector3(14,-0.16,21+17.5*direction),Vector3(15,0.32,20))
	for child in art.get_node("Perimeter").get_children():
		var wall := child as Node3D
		var length := float(wall.get_meta("length_m"))
		var size := Vector3(length,3.58,0.54) if absf(wall.basis.x.x)>0.5 else Vector3(0.54,3.58,length)
		_solid(garage,wall.position+Vector3.UP*1.79,size)
	for child in art.get_node("Piers").get_children():
		var pier := child as Node3D
		cement(pier)
		# The 12 m visual continues above the action. Like the perimeter, keep
		# the exit collision below the chase floor while both sets are loaded.
		var size := Vector3(1.5*pier.scale.x,3.75,1.5*pier.scale.z)
		_solid(garage,pier.position+Vector3.UP*size.y*0.5,size)


func illuminate(switch_z: float, dark: int, exposed: bool) -> void:
	for shade in shades:
		shade.visible = (shade.position.x-23)*dark > 0
	for m in sensors:
		m.visible = dark != 0 and m.position.z != switch_z and (m.position.x-23)*dark < 0
	sign_a.visible = dark == 0 and switch_z == 46
	sign_b.visible = dark == 0 and switch_z == 23
	sign_a.text = "Q  西    ◇    东  E"
	sign_b.text = sign_a.text
	stripe.position.z = 69 - switch_z
	stripe.visible = exposed

func collapse(center: Vector3, t: float) -> void:
	if t < 1.6:
		for i in crash.size():
			var block := crash[i]
			block.visible = i < t*15
			block.position = center + Vector3(sin(i*2.3)*i*0.4,0.04,cos(i*2.3)*i*0.4)
			block.rotation.y = i*2.3
			block.scale = Vector3(1.5,0.1,0.1)
			block.material_override = mat(RED,true)
		return
	if is_instance_valid(ward) and not ward.is_queued_for_deletion():
		ward.queue_free()
	for i in crash.size():
		var block := crash[i]
		block.visible = t < 3.4
		block.position = center + Vector3(sin(i*2.3)*(3+i*0.35),-1-(t-1.6)*(3+i%4),cos(i*2.3)*(3+i*0.35))
		block.rotation.x = t*(i%5)
		block.scale = Vector3.ONE
		block.material_override = mat(Color("748487"))
