extends Node3D
## The garage scrolls past the snake. Hazards use (lateral, spine distance)
## so a change of heading carries the telegraph and its damage area together.
const Tunnel = preload("res://src/world3d/Expedition02SerpentTunnel3D.gd")
const Arena = preload("res://src/world3d/Expedition02SerpentArena3D.gd")
# At the breach the compressed body unfurls. The rider stays on its central ridge.
const GIRTH := 1.48
const SIDE_EDGE := 2.39 * GIRTH
const DECK := -3.31
const LIMIT := 1.79
const ROOT_Z := 10.0
const AMBER := Color("ffbf35")
const CYAN := Color("5df6ff")
const VENOM := Color("bbff45")
const HOT := Color("ff4073")
enum Mode { RUN, DRAW, SWALLOW, FIRE, DROP, HANG, CLIMB }
var mode := Mode.RUN
var elapsed := 0.0
var clock := 0.0
var distance := 0.0
var speed := 14.0
var hits := 0
var charges := 0
var side := 1
var knock_side := 1
var climb_side := -1
var crawler := Vector2(-1, 4)
var edge := Vector2.ZERO
var player_lane := Vector2(0,14)
var nurse := Vector3.ZERO
var roll := 0.0
var feeding := -1.0
var charged := 0.0
var jaw := 0.0
var shake := Vector3.ZERO
var shake_roll := 0.0
var buck := 0.0
var vertebrae := PackedVector3Array()
var tunnel := Tunnel.new()
var arena: Arena
var reticle: MeshInstance3D
var target: MeshInstance3D
var player_ring: MeshInstance3D
var pellets: Array[Dictionary] = []
var impacts: Array[Dictionary] = []
var progress: Array[MeshInstance3D] = []
var stats: Dictionary
var flash := 0.0
var pressure := 0.0
var scatter := 1.2
var salvos := 0
var support := StaticBody3D.new()

signal hurt(amount: int)
signal slam

func setup(room: Arena, counters: Dictionary) -> void:
	arena = room
	stats = counters
	add_child(tunnel)
	tunnel.setup(arena)
	# A low flat support keeps the real Player3D movement, roll and gun physics
	# intact. Horizontal constraint is resolved on the live backbone each tick.
	var shape := BoxShape3D.new()
	shape.size = Vector3(18,0.2,26)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	support.add_child(collider)
	support.position = Vector3(14,DECK-0.1,21)
	add_child(support)
	reticle = _ring(0.98,VENOM)
	target = _ring(1.24,AMBER)
	player_ring = _ring(0.53,CYAN)
	for i in 5:
		progress.append(arena.box(self,Vector3.ZERO,Vector3(0.32,0.09,0.13),CYAN,true))
	_spine(0.0)
	nurse = surface(crawler,0.69)

func _ring(radius: float, color: Color) -> MeshInstance3D:
	var ring := arena.ring(Vector3.ZERO,radius,color)
	ring.reparent(self,false)
	return ring

func _spine(delta: float) -> void:
	var fury := 1.0 if mode == Mode.SWALLOW else 0.0
	var goal := lerpf(13.5 + pressure*3.4,21.0,fury)
	speed = move_toward(speed,goal,delta*14.0)
	distance += speed * delta
	vertebrae.resize(67)
	for i in 67:
		var wave := distance*0.137 - i*0.29
		# The 7.07 m body fits between piers 9.8 m apart until the head lunges.
		var sway := (1.16 + 0.06*pressure)*sin(wave) + 0.14*sin(wave*1.54)
		var impact := maxf(0, buck - i*0.065)
		sway = clampf(sway+sin(impact*9.0)*impact*.68,-1.36,1.36)
		if mode == Mode.SWALLOW:
			var lead := smoothstep(0.0,0.65,elapsed)
			sway = lerpf(sway,2.95*side,lead*maxf(0,1.0-i*0.22))
		elif buck > 0:
			sway = lerpf(sway,2.95*side,smoothstep(0.25,1.0,buck)*maxf(0,1.0-i*0.22))
		var lift := (0.14*sin(wave*1.8)+0.62*impact) * maxf(0.0,1.0-i/6.0)
		vertebrae[i] = Vector3(14+sway,-4.65+lift,ROOT_Z+i)

func _center(z: float) -> Vector3:
	var near := clampi(floori(z),0,21)
	return vertebrae[near].lerp(vertebrae[near+1],clampf(z-near,0,1))

func surface(lane: Vector2, height := 0.0) -> Vector3:
	return _center(lane.y)+Vector3(lane.x,1.34+height,0)

func can_shoot() -> bool:
	return mode in [Mode.RUN,Mode.DRAW,Mode.FIRE]

func strike() -> bool:
	if not can_shoot():
		return false
	flash = 0.105
	hits += 1
	stats.nurse_hits += 1
	if hits < 5:
		return false
	knock_side = 1 if crawler.x > 0 else -1
	edge = crawler
	climb_side = -knock_side
	stats.knockoffs += 1
	if mode == Mode.DRAW:
		stats.interrupts += 1
	_change(Mode.DROP)
	return true

func _change(next: Mode) -> void:
	mode = next
	elapsed = 0.0
	salvos = 0

func _crawler_tick(dt: float) -> void:
	elapsed += dt
	roll = 0.0
	feeding = -1.0
	charged = 0.0
	var lift := 0.69
	match mode:
		Mode.RUN:
			var step := smoothstep(0,2.45,elapsed)
			crawler.y = lerpf(3.9,7.0,step)
			crawler.x = climb_side * (1.13*cos(step*TAU) + 0.12)
			if salvos == 0 and elapsed >= 0.72 or salvos == 1 and elapsed >= 1.65:
				_spit(false)
			if elapsed >= 2.45:
				_change(Mode.DRAW)
		Mode.DRAW:
			feeding = clampf(elapsed/2.0,0,1)
			lift -= sin(feeding*PI)*0.24
			if elapsed>=2.0:
				stats.meals += 1
				charges += 1
				_change(Mode.SWALLOW)
				side = -1 if charges%2 == 0 else 1
				tunnel.warn(side,speed,vertebrae[0])
				feeding = -1
				charged = 1.0
		Mode.SWALLOW:
			charged = 1.0
			if elapsed >= 0.65:
				_change(Mode.FIRE)
				buck = 1.0
				speed = 9.0
				stats.crashes += 1
				tunnel.crash(side,vertebrae[0])
				_shed(-side*0.84,player_lane.y,1.1,0.84)
				_shed(side*0.9,clampf(player_lane.y+2.6,9,17),0.89,1.43)
				scatter = 3.0
				slam.emit()
		Mode.FIRE:
			charged = 1.0-smoothstep(2.45,3.0,elapsed)
			if salvos < 4 and elapsed >= 0.36+salvos*0.54:
				_spit(true)
			crawler.y = lerpf(7.0,3.9,smoothstep(1.3,3.0,elapsed))
			if elapsed >= 3:
				hits = 0
				_change(Mode.RUN)
		Mode.DROP:
			var t := minf(1,elapsed/0.68)
			crawler = edge + Vector2(((SIDE_EDGE+1.16)*knock_side-edge.x)*t,2.0*t)
			lift += 1.35*sin(PI*t)-3.36*t*t
			roll = knock_side*t*2.6
			if t>=1:
				_change(Mode.HANG)
		Mode.HANG:
			if elapsed >= 1.64:
				_change(Mode.CLIMB)
		Mode.CLIMB:
			var t := smoothstep(0,1.18,elapsed)
			crawler = Vector2(climb_side*(lerpf(SIDE_EDGE+0.65,1.25,t*t)),6.5-2.6*t)
			lift -= 2.74*(1.0-t)
			roll = climb_side*1.64*(1.0-t)
			if elapsed>=1.18:
				hits = 0
				_change(Mode.RUN)
	nurse = surface(crawler,lift)

func _spit(strong: bool) -> void:
	# Weak shots converge on the player's old position. Charged rows deliberately
	# leave a 1.5 m opening on alternating flanks.
	var count := 4 if strong else 3
	var travel := maxf(4.0,player_lane.y-crawler.y)
	var gap := 1 if (salvos+charges)%2 == 0 else -1
	for i in count:
		var x := (float(i)-1)*1.31+player_lane.x
		if strong:
			x = (-1.98+i*0.73)*gap
		var origin := crawler+Vector2(0,0.52)
		var vel := Vector2(x-origin.x,travel)
		vel *= (7.7 if strong else 5.2)/travel
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.23 if strong else 0.14
		sphere.height = sphere.radius*2
		sphere.radial_segments = 10
		sphere.rings = 5
		orb.mesh = sphere
		orb.material_override = arena.mat(HOT if strong else VENOM,true)
		add_child(orb)
		var tail := arena.box(orb,Vector3(0,0,-0.31),Vector3(0.10,0.1,0.57),Color("ff6e9e99") if strong else Color("aaff6377"),true)
		tail.scale.z = 1.4 if strong else 0.68
		pellets.append({"p":origin, "v":vel, "strong":strong, "node":orb})
	salvos += 1
	stats["strong" if strong else "weak_spit"] += 1

func _shed(x: float,z: float,r: float,delay: float) -> void:
	var spot := Vector2(x,z)
	var warning := _ring(r,AMBER)
	var rock := arena.box(self,Vector3.ZERO,Vector3(0.85,0.54,0.86)*r,Color("bdb29b"))
	arena.box(rock,Vector3(0,0.24,0),Vector3(0.88,0.08,0.13),AMBER,true)
	impacts.append({"spot":spot,"warning":warning,"rock":rock,"time":delay,"r":r})
	stats.debris += 1

func _hazards(dt: float) -> void:
	for i in range(pellets.size()-1,-1,-1):
		var shot := pellets[i]
		shot.p += shot.v * dt
		shot.node.position = surface(shot.p,0.58)
		var pos: Vector2 = shot.p
		var hit := pos.distance_to(player_lane)<(0.55 if shot.strong else 0.43)
		if hit or pos.y>19.2 or absf(pos.x)>4.6:
			if hit:
				hurt.emit(13 if shot.strong else 4)
			shot.node.queue_free()
			pellets.remove_at(i)
	for i in range(impacts.size()-1,-1,-1):
		var item := impacts[i]
		item.time -= dt
		var until: float = item.time
		item.warning.position = surface(item.spot,0.19)
		item.warning.scale = Vector3.ONE*(1.0+0.05*sin(until*25))
		# Fall in from the side without crossing the camera near plane.
		var drop := clampf(until / 0.82, 0.0, 1.0)
		item.rock.visible = until <= 0.82
		item.rock.position = surface(item.spot,0.22+5.8*drop*drop) + Vector3(signf(item.spot.x)*drop*3.0,0,-drop*2.0)
		item.rock.rotation = Vector3(4*until,3*until,0)
		if until<=0:
			if player_lane.distance_to(item.spot)<=item.r:
				hurt.emit(10)
			else:
				stats.dodged += 1
			item.rock.queue_free()
			item.warning.queue_free()
			impacts.remove_at(i)

# Evaluate relative to the unshaken camera every tick. Travel drives the
# low rumble, elapsed time drives impact decay, and neither moves a hitbox.
func _update_camera_shake() -> void:
	var strength := (.72 + .55*smoothstep(11.0,21.0,speed)) * (1.0-buck)
	var beat := TAU * distance / Tunnel.PITCH
	var heave := sin(beat) + .42*sin(beat*2.37+.5)
	var sway := sin(beat*.68+.8) + .39*sin(beat*2.8)
	var rumble := Vector3(.046*sway,.064*heave,.029*sin(beat*1.84))*strength
	var since := (1.0-buck)/1.85
	var kick := side*cos(42.0*since)*buck*buck
	var aftershock := smoothstep(.29,.35,since)*smoothstep(0,.16,buck)
	var drop := sin((since-.31)*43.0)*aftershock
	var slam_offset := Vector3(.57*kick,.31*sin(52.0*since)*buck+.26*drop,-.22*buck*cos(31.0*since))
	var landing := 1.0-smoothstep(.0,.42,clock)
	shake = rumble + slam_offset + Vector3.UP*.29*landing*sin(41.0*clock)
	shake_roll = deg_to_rad(.14*sway*strength+.94*kick+.24*side*drop)


func step(dt: float,player: Player3D,ratio: float) -> void:
	clock += dt
	buck = maxf(0,buck-dt*1.85)
	pressure = 1.0-clampf(ratio,0,1)
	flash -= dt
	# Read real movement against last tick's spine before advancing the surface.
	var z := clampf(player.position.z-ROOT_Z,9.0,17.25)
	player_lane = Vector2(clampf(player.position.x-_center(z).x,-LIMIT,LIMIT),z)
	_spine(dt)
	var foot := surface(player_lane)
	player.position = Vector3(foot.x,DECK+0.003,foot.z)
	tunnel.advance(dt,speed)
	_crawler_tick(dt)
	jaw = maxf(buck,0.22+0.12*sin(clock*6))
	_update_camera_shake()
	scatter -= dt
	if scatter <= 0 and mode != Mode.SWALLOW and mode != Mode.FIRE:
		_shed(player_lane.x,player_lane.y,0.93,0.94)
		scatter = 3.1-pressure*0.86
	_hazards(dt)
	reticle.visible = can_shoot()
	reticle.position = nurse + Vector3.DOWN*0.42
	reticle.material_override = arena.mat(Color.WHITE if flash>0 else (AMBER if mode==Mode.DRAW else HOT if charged>0 else VENOM),true)
	player_ring.position = player.position + Vector3.UP*0.19
	target.position = vertebrae[0] + Vector3.UP*1.76
	for i in progress.size():
		var pip := progress[i]
		pip.visible = reticle.visible
		pip.position = nurse + Vector3(0.39*(i-2),1.46,0)
		pip.material_override = arena.mat(Color("422047") if i<hits else CYAN,true)

func prompt() -> String:
	match mode:
		Mode.DRAW: return "取食中  %.1f 秒   /   再中 %d 发击落护士" % [maxf(0,2.0-elapsed),5-hits]
		Mode.SWALLOW: return "抓稳！  即将撞%s柱" % ("右" if side>0 else "左")
		Mode.FIRE: return "强化齐射  /  穿过粉色弹幕缺口，避开黄圈"
		Mode.DROP,Mode.HANG: return "护士坠落   /   集火蛇头 ×2"
		Mode.CLIMB: return "护士从%s侧爬回   /   集火蛇头 ×2" % ("右" if climb_side>0 else "左")
	return "射击护士阻止取食   /   蛇背走位躲黄圈   ·   R 换弹"
