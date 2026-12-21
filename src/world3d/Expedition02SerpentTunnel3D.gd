extends Node3D
## Hospital service tunnel in the serpent's moving frame. The driver owns damage.
const KIT := "res://assets/art/environments/tower_zones/expedition/runtime/expedition_02/ward/components/"
const TILE := preload(KIT + "01.tscn")
const WALL := preload(KIT + "02.tscn")
const COLUMN := preload(KIT + "23.tscn")
const Arena = preload("res://src/world3d/Expedition02SerpentArena3D.gd")
const LIMIT := 0.65
const PITCH := 5.0
const BAYS := 14
const PIER := 6.30
const WALL_X := 6.40
# The camera is 20.7 m above the floor. Continue the 12 m wall kit above it.
const STOREY := 12.0
const HEIGHT := 2.0 * STOREY
const STONE := Color("556367")
const TINT := Color("799998")
var _arena: Arena
var _bays: Array[Node3D] = []
var _impact := Node3D.new()
var _intact: Node3D
var _wreck := Node3D.new()
var _beam := Node3D.new()
var _cap := Node3D.new()
var _fragments: Array[MeshInstance3D] = []
var _sparks: Array[MeshInstance3D] = []
var _smoke: Array[MeshInstance3D] = []
var _time := 0.0
var _impact_side := 1
var _alignment := 0.0
var _broken_bay: Node3D
var breaches := 0

func setup(arena: Arena) -> void:
	_arena = arena
	position = Vector3(14,-6,0)
	for i in BAYS:
		var bay := Node3D.new()
		bay.name = "Bay_%02d" % i
		bay.position.z = i * PITCH - 10.0
		add_child(bay)
		_bays.append(bay)
		_build_bay(bay,i)
	_build_impact()

func _part(scene: PackedScene, root: Node3D, at: Vector3, yaw := 0.0) -> Node3D:
	var part := scene.instantiate() as Node3D
	root.add_child(part)
	part.position = at
	part.rotation.y = yaw
	return part

func _build_bay(bay: Node3D, index: int) -> void:
	for x in [-5,0,5]:
		_part(TILE,bay,Vector3(x,0,0))
	for side: int in [-1,1]:
		var lane := index + (2 if side>0 else 0)
		var section := Node3D.new()
		section.name = "West" if side < 0 else "East"
		bay.add_child(section)
		section.position.x = side*PIER
		# Break the selected span as a unit. No upward-facing cap or roof
		# markers inside the camera frustum, even with the strongest impulse.
		for level in 2:
			var wall := _part(WALL, section, Vector3(side*(WALL_X-PIER),level*STOREY,0),-side*PI/2)
			wall.name = "Wall%d" % level
		_water_main(section,side,index%2==0)
		if index%2 != 0:
			_service_light(section,side,index)
			continue
		var pier := _part(COLUMN,section,Vector3.ZERO)
		pier.name = "Pier"
		_arena.cement(pier)
		pier.scale = Vector3(2.8/1.5,HEIGHT/3.0,2.8/1.5)
		# Recessed concrete face behind the missing span; exposed pipes and
		# reinforcement stay in the breach as it travels past the camera.
		_arena.box(bay,Vector3(side*9.85,HEIGHT*.5,0),Vector3(.52,HEIGHT,PITCH),Color("172128"))
		for j in 3:
			_arena.box(bay,Vector3(side*9.36,HEIGHT*.5,(j-1)*.57),Vector3(.29,HEIGHT,.31),Color("753e36") if j==1 else STONE)
		# Put markings on the vertical face instead of on the column tops.
		for y in [3.45,9.40]:
			_arena.box(section,Vector3(0,y,1.42),Vector3(2.6,.32,.055),Color("254447"))
			_arena.box(section,Vector3(-side*1.416,y,0),Vector3(.054,.32,2.84),Color("254447"))
		if lane%3 == 0:
			for size in [Vector3(.045,.31,1.22),Vector3(.045,1.22,.31)]:
				_arena.box(section,Vector3(-side*1.435,5.2,0),size,Color("9b4838"))

# Horizontal feeds with a riser at the inner elbow. Keep the central
# firing lane clear as each bay passes beneath the camera.
func _service_light(section: Node3D, side: int, index: int) -> void:
	var key := (index%4 == 1) == (side < 0)
	var shade := Color("b1eeff") if key else Color("ffe1ac")
	var at := Vector3(-side*.64,6.1,0)
	_arena.box(section,at,Vector3(.45,.38,2.4),STONE)
	_arena.box(section,at+Vector3(-side*.24,0,0),Vector3(.06,.22,2.18),shade,true)
	var lamp := SpotLight3D.new()
	section.add_child(lamp)
	lamp.position = at + Vector3(-side*.42,0,0)
	lamp.rotation = Vector3(-.72,side*PI/2,0)
	lamp.spot_range = 14.5
	lamp.spot_angle = 54
	lamp.spot_attenuation = .85
	lamp.light_color = shade
	lamp.light_energy = 11.0 if key else 4.0
	lamp.shadow_enabled = key
	lamp.shadow_bias = .035
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 22
	lamp.distance_fade_shadow = 22
	lamp.distance_fade_length = 6

func _water_main(section: Node3D, side: int, supported: bool) -> void:
	var feed := Node3D.new()
	feed.name = "WaterMain"
	section.add_child(feed)
	feed.position = Vector3(0,6.7,1.61)
	feed.rotation.y = PI if side < 0 else 0.0
	var enamel := Color("548d90")
	if supported:
		_pipe(feed,Vector3(-.5,0,0),3.55,.19,enamel)
		_pipe(feed,Vector3(-2.15,1.22,0),2.75,.19,enamel,true)
		_pipe(feed,Vector3(-2.15,2.09,0),.14,.24,Color("b7b49f"),true)
	var high := Node3D.new()
	section.add_child(high)
	high.name = "UpperMain"
	high.position = Vector3(-side*1.75,12.35,0)
	high.rotation.y = PI/2
	_pipe(high,Vector3.ZERO,PITCH,.165,Color("859798"))
	_pipe(high,Vector3.ZERO,.22,.216,Color("aa795c"))
	if supported:
		_arena.box(section,Vector3(-side*1.6,12.11,0),Vector3(.83,.11,.18),STONE)
	# Each section owns exactly one pitch of the horizontal trunk.
	var trunk := Node3D.new()
	feed.add_child(trunk)
	trunk.position = Vector3(-2.15,2.46,-1.61*side)
	trunk.rotation.y = PI/2
	_pipe(trunk,Vector3.ZERO,PITCH,.205,enamel)
	_pipe(trunk,Vector3(-1.61*side,0,0),.48,.265,Color("b7b49f"))
	_pipe(trunk,Vector3(.65,0,0),.13,.245,Color("9c886e"))
	if supported:
		for x in [-1.59,.65]:
			_pipe(feed,Vector3(x,0,0),.17,.25,Color("b7b49f"))

func _pipe(root: Node3D, at: Vector3, length: float, radius: float, color: Color, vertical := false) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.radial_segments = 12
	tube.height = length
	var part := MeshInstance3D.new()
	part.mesh = tube
	part.material_override = _arena.mat(color)
	root.add_child(part)
	part.position = at
	if not vertical:
		part.rotation.z = PI/2

# A chipped wedge of masonry, deliberately asymmetric so fragments tumble
# with a different silhouette from the rectangular structural elements.
func _chunk(index: int) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.left_to_right = .14 + (index%6)*.13
	var size := .23 + (index%7)*.122
	mesh.size = Vector3(size*1.45,size*.87,size*.72)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = _arena.mat([Color("abb5b1"),STONE,TINT,Color("494d48")][index%4])
	_wreck.add_child(part)
	return part

func _build_impact() -> void:
	_impact.name = "WallBreach"
	add_child(_impact)
	_impact.add_child(_wreck)
	_wreck.add_child(_beam)
	_wreck.add_child(_cap)
	# Preserve the ripped-off pier crown and its broken concrete core.
	var broken := _part(COLUMN,_cap,Vector3(0,-.91,0))
	_arena.cement(broken)
	var stump := _part(COLUMN,_wreck,Vector3.ZERO)
	stump.name = "FracturedBase"
	stump.scale = Vector3(2.8/1.5,.46,2.8/1.5)
	_arena.cement(stump)
	for i in 7:
		var shard := _chunk(i+2)
		shard.position = Vector3(sin(i*2.4)*.94,1.42,cos(i*2.4)*.91)
		shard.rotation = Vector3(i*.43,i*.75,i*.23)
		var bar := _arena.box(_wreck,shard.position+Vector3.UP*.49,Vector3(.092,1.64,.092),Color("925a40"))
		bar.rotation.z = sin(i*2.4)*.39
	broken.scale = Vector3(2.8/1.5,.61,2.8/1.5)
	_arena.box(_cap,Vector3(0,.98,0),Vector3(2.99,.22,3.00),STONE)
	for i in 5:
		var rod := _arena.box(_cap,Vector3((i-2)*.43,-1.4,.72),Vector3(.078,1.69,.073),Color("79463a"))
		rod.rotation.z = (i-2)*.16
	_impact.hide()
	# One broken lintel pivots away from the playable strip. Expose snapped rebar.
	_arena.box(_beam,Vector3(-2.22,0,0),Vector3(4.65,.68,1.73),STONE)
	_arena.box(_beam,Vector3(-2.22,.36,.36),Vector3(4.52,.09,.28),TINT)
	for i in 4:
		_arena.box(_beam,Vector3(-4.9,.11,i*.37-.61),Vector3(1.42,.067,.071),Color("824631"))
	for i in 31:
		_fragments.append(_chunk(i))
	for i in 16:
		_sparks.append(_arena.box(_wreck,Vector3.ZERO,Vector3(.044,.044,.58),Color("ffe193"),true))
	# Soft radial opacity leaves gaps between plumes for the fractured wall.
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("b2a998aa"),Color("92897946"),Color("615e5600")])
	gradient.offsets = PackedFloat32Array([0,.36,1])
	var falloff := GradientTexture2D.new()
	falloff.gradient = gradient
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(.5,.5)
	falloff.fill_to = Vector2(.5,0)
	var mist := StandardMaterial3D.new()
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mist.roughness = 1.0
	mist.metallic_specular = 0.0
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mist.billboard_keep_scale = true
	mist.albedo_texture = falloff
	var puff := QuadMesh.new()
	puff.material = mist
	for i in 11:
		var dust := MeshInstance3D.new()
		dust.mesh = puff
		dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wreck.add_child(dust)
		_smoke.append(dust)

func warn(side: int, speed: float, head: Vector3) -> void:
	_impact_side = side
	_time = 0
	# Pick a real column ahead. Blend the sub-bay alignment into the charge
	# so the serpent meets the selected pier even at a different approach speed.
	var desired := head.z - (LIMIT*21.0 - pow(21.0-speed,2)/28.0)
	var nearest := INF
	for bay in _bays:
		if not bay.has_node("West/Pier"):
			continue
		if absf(bay.position.z-desired)<nearest:
			nearest = absf(bay.position.z-desired)
			_broken_bay = bay
	_alignment = desired-_broken_bay.position.z
	_intact = _broken_bay.get_node("West" if side<0 else "East") as Node3D
	_impact.position = Vector3(side*PIER,0,_broken_bay.position.z)
	_impact.show()
	_wreck.hide()
	_beam.position = Vector3(side*3.05,7.42,0)
	_beam.rotation = Vector3(0,0 if side>0 else PI,0)

func crash(side: int, head: Vector3) -> void:
	assert(_impact.visible and side == _impact_side)
	assert(absf(_broken_bay.position.z-head.z) < .65)
	_time = 0
	_intact.hide()
	breaches += 1
	_wreck.show()
	_break_apart(0.0)

func advance(delta: float, speed: float) -> void:
	var travel := speed*delta
	if _impact.visible and not _wreck.visible:
		travel += _alignment * (smoothstep(0,LIMIT,_time+delta)-smoothstep(0,LIMIT,_time))
	for bay in _bays:
		bay.position.z += travel
		if bay.position.z > 55.0:
			bay.position.z -= BAYS*PITCH
			if bay == _broken_bay:
				_intact.show()
			bay.reset_physics_interpolation()
	if not _impact.visible:
		return
	_time += delta
	_impact.position.z = _broken_bay.position.z
	if _wreck.visible:
		_break_apart(_time)
		if _impact.position.z > 43:
			_impact.hide()


func _break_apart(t: float) -> void:
	var side := float(_impact_side)
	var arc := smoothstep(.025,.74,t)
	_cap.position = Vector3(side*(2.58*arc-.06),7.32+sin(PI*arc)*.5-5.64*arc,1.5*arc)
	_cap.rotation = Vector3(.49*arc,.82*side*arc,-side*1.12*arc)
	_beam.rotation.z = 1.19*smoothstep(.045,.51,t)-.13*sin(PI*smoothstep(.51,.74,t))
	_beam.position.y = 7.42-3.04*smoothstep(.12,.58,t)
	for i in _fragments.size():
		var piece := _fragments[i]
		var flight := minf(t,.74+(i%5)*.084)
		var y := 1.1 + (i%6)*.74 + (i%5+1.6)*flight - 12.0*flight*flight
		var lateral := -.80 + flight*(1+(i%7)*.71) if i%4 else -.42-1.9*flight
		piece.position = Vector3(side*lateral,maxf(.19,y),sin(i*2.42)*(flight*2.8+1.49))
		piece.rotation = Vector3(2*i+flight*4,flight*(5+i%6),i+flight*7)
	for i in _sparks.size():
		var spark := _sparks[i]
		spark.visible = t < .28 + .045*(i%4)
		var velocity := Vector3(side*(2+i%6),i%5+2,sin(i*1.7)*10)
		spark.position = Vector3(0,2.3,0)+velocity*t+Vector3.DOWN*11*t*t
		spark.rotation.y = atan2(velocity.x,velocity.z)
	for i in _smoke.size():
		var dust := _smoke[i]
		dust.position = Vector3(side*(-.91+i%3*.62+t),2.4+sin(i)*1.3+t*.85,(i-5)*.48)
		dust.scale = Vector3.ONE*(1.0+4.6*smoothstep(0,.68,t))
		dust.transparency = smoothstep(.12,1.21,t)
		dust.visible = t < 1.24
