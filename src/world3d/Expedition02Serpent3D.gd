extends Node3D
## Standalone combat trial. All state is local, never passed to the hospital run.
const Arena = preload("res://src/world3d/Expedition02SerpentArena3D.gd")
const Hit = preload("res://src/world3d/Expedition02SerpentHit3D.gd")
const SkinView = preload("res://src/world3d/Expedition02SerpentSkin3D.gd")
const Ride = preload("res://src/world3d/Expedition02SerpentRide3D.gd")
const RIDE_BOOM := Vector3(0,17.8,16.0)
const MAX_HEALTH := 12600
const EXPOSED_MULTIPLIER := 6
enum Act { READY, CHASE, FLEE, HIDDEN, FALL, GARAGE, ENDING, WON, LOST }

@onready var player: Player3D = $Player3D
var dust := preload("res://src/world3d/Expedition02SerpentDust3D.gd").new()
var arena := Arena.new()
var skin := SkinView.new()
var bodies: Array[Hit] = []
var points := PackedVector3Array()
var trail := PackedVector3Array()
var act := Act.READY
var age := 0.0
var clock := 0.0
var health := MAX_HEALTH
var switch_z := 46.0
var dark := 0
var timer := 0.0
var gate := false
var open := false
var hit_window := -1.0
var route: Array[Vector3] = []
var head := Vector3(23,1.35,69)
var last_node := Vector3(23,1.35,92)
var nurse := Vector3.ZERO
var jump_from := Vector3.ZERO
var locked := Vector3.ZERO
var landing: MeshInstance3D
var pounce := -1.0
var anchor := Vector3.ZERO
var idle := 0.0
var nurse_stun := 0.0
var pools: Array[Dictionary] = []
var hurt_delay := 0.0
var bite := 0.0
var ride: Ride
var drop_center: Vector3
var fall_origin: Vector3
var fall_pose: PackedVector3Array
var finish_from: Vector3
var jaw := 0.0
var notice := ""
var notify_time := 0.0
var hud := CanvasLayer.new()
var info := Label.new()
var objective := Label.new()
var radar := Control.new()
var health_bar := ProgressBar.new()
var stats := {"shots":0,"jumps":0,"caught":0,"armor":0,"weak":0,"garage":0,"meals":0,"strong":0,"weak_spit":0,"crashes":0,"debris":0,"dodged":0,"nurse_hits":0,"knockoffs":0,"interrupts":0,"pools":0,"escapes":0}
var resume_hp := 0
var resume_player := 0
var leaving := false

func _ready() -> void:
	add_child(arena)
	add_child(dust)
	dust.setup(arena.ward,arena.garage)
	add_child(skin)
	for i in range(-1,67):
		var body := Hit.new()
		add_child(body)
		body.setup(i, 0.72 if i < 0 else 2.4)
		body.struck.connect(_on_hit)
		bodies.append(body)
	landing = arena.ring(Vector3.ZERO,1.35,Arena.PLUM)
	landing.hide()
	player.camera_feedback.world_pose_managed = true
	player.set_combat_enabled(true)
	player.collision_mask |= 4
	if not player.equip_weapon("bp_rifle","mod_bullet_standard"):
		push_error("Serpent trial rifle unavailable")
		return
	player.weapon.shot_fired.connect(_on_shot)
	player.weapon.set_reserve_ammo(540)
	UiCursorMode.bind_world(player.aim_cursor,_cursor)
	_hud()
	_seed(head,Vector3.BACK)
	arena.illuminate(switch_z,dark,false)
	_present()

func _cursor() -> UiCursorMode.Presentation:
	return UiCursorMode.Presentation.AIM if not player.aim_locked and player.current_hp > 0 else UiCursorMode.Presentation.HIDDEN

func _enter(next: Act) -> void:
	act = next
	age = 0
	notify_time = 0
	if act in [Act.HIDDEN, Act.FALL, Act.ENDING, Act.LOST]:
		for pool in pools:
			pool.node.queue_free()
		pools.clear()
		landing.hide()
		pounce = -1
		idle = 0
		bite = 0
		open = false
		anchor = player.position
	if act in [Act.FALL,Act.ENDING,Act.LOST]:
		player.set_input_locked(true)
		player.velocity = Vector3.ZERO
	if act == Act.FALL:
		fall_origin = player.position
		fall_pose = points.duplicate()
		player.set_physics_process(false)
	if act == Act.ENDING:
		finish_from = nurse
		if is_instance_valid(ride):
			ride.hide()
			ride.queue_free()
		arena.garage.show()
		fall_pose = points.duplicate()
		fall_origin = player.position
		player.set_physics_process(false)
	if act == Act.WON:
		arena.exit.material_override = arena.mat(Arena.MINT,true)
		player.set_physics_process(true)
		player.set_input_locked(false)
		player.set_combat_enabled(false)
		skin.hide()

func _tell(s: String, duration := 1.0) -> void:
	notice = s
	notify_time = duration

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or leaving:
		return
	var code: int = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	if code == KEY_ESCAPE or (act == Act.WON and code == KEY_E):
		get_viewport().set_input_as_handled()
		leaving = true
		call_deferred("_return_to_base")
	elif code == KEY_ENTER and act in [Act.LOST,Act.WON]:
		leaving = true
		call_deferred("_restart")
	elif code == KEY_SPACE and act in [Act.FALL,Act.ENDING]:
		age = 3.6 if act == Act.FALL else 6.0
	elif code in [KEY_Q,KEY_E] and act == Act.CHASE:
		get_viewport().set_input_as_handled()
		_switch(-1 if code == KEY_Q else 1)

func _return_to_base() -> void:
	var ticket := GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_ABORT_RETURN_99F, GameEntryFlow.SPAWN_BASE_99F)
	if get_tree().change_scene_to_file(GameDesignConfig.MAIN_SCENE) != OK:
		GameEntryFlow.cancel_request(ticket)
		leaving = false
		_tell("返回失败，请按 Esc 重试")

func _restart() -> void:
	var fresh := load(scene_file_path).instantiate() as Node3D
	if act == Act.LOST and resume_hp > 0:
		fresh.set("resume_hp",resume_hp)
		fresh.set("resume_player",resume_player)
	get_tree().change_scene_to_node(fresh)

func _physics_process(delta: float) -> void:
	if leaving:
		return
	clock += delta
	age += delta
	hurt_delay -= delta
	notify_time -= delta
	if player.current_hp <= 0 and act != Act.LOST:
		_enter(Act.LOST)
	match act:
		Act.READY:
			if resume_hp > 0:
				health = resume_hp
				player.current_hp = resume_player
				arena.collapse(Vector3.ZERO,3.6)
				_land()
			elif Input.get_vector("move_left","move_right","move_up","move_down").length() > 0.1 or Input.is_action_pressed("shoot"):
				_begin()
		Act.CHASE:
			_chase(delta)
		Act.FLEE:
			_follow(9.0*delta)
			if route.is_empty():
				_enter(Act.HIDDEN)
				stats.escapes += 1
				gate = false
				switch_z = 69-switch_z
				dark = 0
				arena.illuminate(switch_z,0,false)
		Act.HIDDEN:
			if age >= 4:
				_begin()
		Act.FALL:
			_fall()
		Act.GARAGE:
			_garage(delta)
		Act.ENDING:
			_ending()
		Act.WON:
			if player.position.distance_to(Vector3(14,-6,-2)) < 2.4:
				leaving = true
				call_deferred("_return_to_base")
	if act in [Act.CHASE,Act.FLEE]:
		_poison(delta)
		_nurse(delta)
	_present()

func _seed(at: Vector3, behind: Vector3) -> void:
	head = at
	trail.clear()
	for i in 67:
		# Queue the long tail around the end bend, inside the side passage.
		trail.append(head + Vector3.LEFT*mini(i,23) - behind*maxi(0,i-23))
	points = trail.slice(0,67)
	nurse = points[5]+Vector3.UP*1.8

func _move(to: Vector3) -> void:
	head = to
	if head.distance_to(trail[0]) > 0.12:
		trail.insert(0,head)
		if trail.size()>640:
			trail.resize(640)
	var start := head
	var idx := 0
	var length := 0.0
	for i in 67:
		while idx < trail.size() and length + start.distance_to(trail[idx]) < i:
			length += start.distance_to(trail[idx])
			start = trail[idx]
			idx += 1
		points[i] = start.move_toward(trail[idx],i-length) if idx < trail.size() else start

func _follow(distance: float) -> void:
	if route.is_empty():
		return
	_move(head.move_toward(route[0],distance))
	if head.is_equal_approx(route[0]):
		route.pop_front()

func _begin() -> void:
	_enter(Act.CHASE)
	gate = false
	dark = 0
	open = false
	hit_window = -1
	anchor = player.position
	var south := switch_z == 46
	var direction := Vector3.BACK if south else Vector3.FORWARD
	_seed(Vector3(23,1.35,69 if south else 0),direction)
	last_node = head
	route.assign([Vector3(23,1.35,switch_z)])
	for i in 3:
		_pool(Vector3(22.25+(i%2)*0.5,0.08,switch_z+(3.1+2.15*i)*direction.z),i*0.32,0.8)

func _switch(side: int) -> void:
	if dark != 0 or player.position.distance_to(Vector3(23,0,switch_z)) > 3.35:
		return
	dark = side
	timer = 24.0
	arena.illuminate(switch_z,dark,false)
	var end_z := 0 if switch_z==46 else 69
	var x := 23+side*23
	# Finish the current grid edge before redirecting to avoid crossing a wall.
	if not route.is_empty():
		if route[0].x != x and route[0].z != switch_z:
			route.append(Vector3(route[0].x,1.35,switch_z))
	route.append(Vector3(x,1.35,switch_z))
	route.append(Vector3(x,1.35,end_z))
	route.append(Vector3(x-side*15,1.35,end_z))

func _chase(delta: float) -> void:
	if dark == 0 and route.is_empty():
		var best := INF
		var target := head
		for direction in [Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD]:
			var option: Vector3 = head + direction*23
			if option.x<0 or option.x>46 or option.z<0 or option.z>69 or option.is_equal_approx(last_node):
				continue
			var distance := option.distance_squared_to(player.position)
			if distance < best:
				best = distance
				target = option
		last_node = head
		route.append(target)
	if age > 1.4:
		_follow((4.5 if dark == 0 else 6.8)*delta)
	if dark != 0:
		timer -= delta
		var light := Vector3(23-23*dark,0,69-switch_z)
		if absf(player.position.x-light.x)<2.51 and absf(player.position.z-light.z)<2.4:
			gate = true
		if not open and gate and route.is_empty():
			open = true
			arena.illuminate(switch_z,dark,true)
		if hit_window >= 0:
			hit_window -= delta
			if hit_window <= 0:
				_escape()
		elif timer <= 0:
			_escape()
	if head.distance_to(player.position+Vector3.UP*1.35)<3.15:
		bite += delta
		jaw = minf(1,bite*2)
		if bite > 0.52:
			_hurt(14)
			bite = 0
	else:
		jaw = 0
		bite = 0

func _escape() -> void:
	open = false
	_enter(Act.FLEE)
	var shaft := route.back() as Vector3 if not route.is_empty() else head
	route.append(shaft+Vector3(0,0,6 if switch_z==23 else -6))
	route.append(route.back()+Vector3.DOWN*25)

func _on_shot(_count: int) -> void:
	stats.shots += 1
	if act == Act.CHASE:
		_jump()

func _jump() -> void:
	if pounce>=0 or nurse_stun>0:
		return
	stats.jumps += 1
	pounce = 0
	jump_from = nurse
	locked = player.position
	landing.position = locked + Vector3.UP*0.09
	landing.show()

func _nurse(delta: float) -> void:
	var mount := points[5]+Vector3.UP*1.8
	nurse_stun -= delta
	if pounce<0:
		nurse = mount
		if player.position.distance_to(anchor)>1:
			anchor = player.position
			idle = 0
		idle += delta
		if idle>=1.2 and act==Act.CHASE:
			_jump()
		return
	var before := pounce
	pounce += delta
	var ratio := clampf(pounce/0.85,0,1) if pounce<1.15 else clampf((2.4-pounce)/1.25,0,1)
	var origin := jump_from if pounce<1.15 else mount
	# Travel across the nearest wall rim, then drop onto the marked spot.
	var rim := Vector3(11.5 if locked.x<23 else 34.5,12.38,clampf(roundf((locked.z-11.5)/23)*23+11.5,11.5,57.5))
	rim.x += clampf(locked.x-rim.x,-9.0,9.0)
	rim.z += clampf(locked.z-rim.z,-9.0,9.0)
	if ratio < 0.68:
		nurse = origin.lerp(rim,ratio/0.68)
	else:
		nurse = rim.lerp(locked+Vector3.UP*0.72,(ratio-0.68)/0.32)
	if before < 0.85 and pounce >= 0.85:
		landing.hide()
		if player.position.distance_to(locked) <= 1.63:
			stats.caught += 1
			_hurt(12)
	if pounce>=2.4:
		pounce = -1
		idle = 0
		anchor = player.position

func _on_hit(index: int, amount: int) -> void:
	if index<0:
		if act==Act.GARAGE and ride.can_shoot():
			if ride.strike():
				_tell("击落！  集火金圈蛇头 ×2",0.75)
			return
		if act==Act.CHASE and pounce>=0:
			pounce = 1.2
			landing.hide()
			nurse_stun = 2.2
		return
	if act==Act.CHASE:
		if not open or index<33:
			stats.armor += 1
			_tell("鳞甲闭合  /  沿亮侧绕到另一条横廊",0.65)
			return
		amount *= EXPOSED_MULTIPLIER
		stats.weak += 1
		if hit_window<0:
			hit_window = 0.85
	elif act==Act.GARAGE:
		stats.garage += 1
		if ride.mode in [Ride.Mode.DROP,Ride.Mode.HANG,Ride.Mode.CLIMB]:
			amount *= 2
	else:
		return
	health = maxi(0,health-amount)
	if act==Act.CHASE:
		_tell("−%d   /   %s" % [amount,"后段命中" if index>=33 else "破甲"],0.35)
	if act==Act.CHASE and health<=MAX_HEALTH*0.55:
		_enter(Act.FALL)
	elif act==Act.GARAGE and health<=0:
		_enter(Act.ENDING)

func _hurt(amount: int) -> void:
	if hurt_delay<=0 and act in [Act.CHASE,Act.GARAGE,Act.FLEE]:
		player.take_damage(amount)
		hurt_delay = 0.8

func _pool(at: Vector3, delay: float, radius: float) -> void:
	var marker := arena.ring(at,radius,Arena.LIME)
	var drop := arena.box(marker,Vector3.ZERO,Vector3(0.36,0.36,0.36),Arena.LIME,true)
	pools.append({"node":marker,"time":-delay,"origin":head,"radius":radius,"drop":drop})
	stats.pools += 1

func _poison(delta: float) -> void:
	for pool in pools.duplicate():
		pool.time += delta
		var node: MeshInstance3D = pool.node
		var t: float = pool.time
		node.visible = t>=0
		if t<0:
			continue
		if t<1.1:
			pool.drop.global_position = (pool.origin as Vector3).lerp(node.position,t/1.1)+Vector3.UP*sin(PI*t/1.1)*3
		elif t>=4.3:
			node.queue_free()
			pools.erase(pool)
		else:
			if pool.drop.visible:
				pool.drop.hide()
				var disc := CylinderMesh.new()
				disc.top_radius = pool.radius
				disc.bottom_radius = pool.radius
				disc.height = 0.035
				node.mesh = disc
				node.material_override = arena.mat(Color("b2e525bc"),true)
			if player.position.distance_to(node.position)<pool.radius+0.27:
				_hurt(6)

func _prepare_ride() -> void:
	if is_instance_valid(ride):
		return
	ride = Ride.new()
	add_child(ride)
	ride.setup(arena,stats)
	for bay in ride.tunnel._bays:
		dust.dress_bay(bay)

func _fall() -> void:
	if age < 1.6:
		arena.collapse(fall_origin,age)
		for i in 67:
			points[i] = fall_pose[i] + Vector3.UP * (3.8*sin(PI*clampf((age-.8)/.8,0,1))*maxf(0,1-i/7.0))
	else:
		# Rebase the drop at the moving tunnel, regardless of the last shot's
		# position upstairs. Gameplay and marker timers only start on landing.
		_prepare_ride()
		var depth := clampf((age-1.6)/1.2,0,1)
		var foot := ride.surface(ride.player_lane,0.03)
		drop_center = Vector3(foot.x,fall_origin.y,foot.z)
		arena.collapse(drop_center,age)
		player.position = drop_center.lerp(foot,depth*depth)+Vector3.UP*sin(PI*depth)*2.8
		points = ride.vertebrae
		head = points[0]
	nurse = points[5]+Vector3.UP*1.8
	if age>=2.8:
		_land()

func _land() -> void:
	_enter(Act.GARAGE)
	_prepare_ride()
	# The front hit cylinder follows the head, never the nurse or the scenery.
	for body in bodies:
		if body.index == 0:
			var hit := body.get_child(0) as CollisionShape3D
			(hit.shape as CylinderShape3D).radius = Ride.SIDE_EDGE
	ride.hurt.connect(_hurt)
	ride.slam.connect(_slam)
	points = ride.vertebrae
	head = points[0]
	nurse = ride.nurse
	player.position = ride.surface(ride.player_lane,0.03)
	player.collision_mask &= ~4
	player.velocity = Vector3.ZERO
	player.set_input_locked(false)
	player.set_physics_process(true)
	resume_hp = health
	resume_player = player.current_hp
	jaw = 0
	if health<=0:
		_enter(Act.ENDING)

func _slam() -> void:
	# Buckling hurts the serpent but a crash cannot finish the fight for you.
	health = maxi(1,health-240)

func _garage(delta: float) -> void:
	if age<0.85 and drop_center!=Vector3.ZERO:
		arena.collapse(drop_center,2.8+age)
	ride.step(delta,player,float(health)/maxi(resume_hp,1))
	points = ride.vertebrae
	head = points[0]
	nurse = ride.nurse
	jaw = ride.jaw

func _ending() -> void:
	var center := Vector3(14,-4.65,21)
	var position_t := smoothstep(0.0,0.6,age)
	var launch := smoothstep(0.35,1.2,age)
	var lunge := smoothstep(2.4,3.38,age)
	var leave := smoothstep(3.6,6,age)
	player.position = fall_origin.lerp(Vector3(14,-5.96,27),position_t)
	for i in 67:
		var target := center + Vector3(-4-i + 9*lunge + 83*leave,0,1.3*sin(i*0.45+age*3))
		target.y += 2.2*sin(PI*launch)*maxf(0,1-i*0.08)
		points[i] = fall_pose[i].lerp(target,position_t)
	var prey := center + Vector3(2+5*smoothstep(1.2,2.7,age),-0.67,0)
	nurse = finish_from.lerp(prey,launch) + Vector3.UP*sin(PI*launch)*4
	nurse = nurse.lerp(points[0],smoothstep(3,3.39,age))
	jaw = smoothstep(2.4,2.9,age) - smoothstep(3.26,3.56,age)
	if age >= 6:
		_enter(Act.WON)

func _present() -> void:
	var riding := act == Act.GARAGE or (act == Act.LOST and resume_hp > 0)
	var width := Ride.GIRTH if riding or act == Act.ENDING else 1.0
	var focus := player.position
	var boom := Vector3(0,11.3,0)
	player.camera.fov = 54.0 if is_instance_valid(arena.ward) else 43.0
	if act==Act.FALL:
		var descent := smoothstep(1.6,2.8,age)
		width = lerpf(1.0,Ride.GIRTH,descent)
		focus = focus.lerp(Vector3(14,-3.1,18.6),descent)
		boom = boom.lerp(RIDE_BOOM,descent)
	elif riding:
		# Keep both ends of the playable ridge in view, even while backing up.
		focus = Vector3(14+(focus.x-14)*0.26,-3.1,18.6+(focus.z-24)*0.31)
		if act==Act.GARAGE:
			focus += ride.shake
		boom = RIDE_BOOM
	elif act==Act.ENDING:
		focus = player.position.lerp(Vector3(14,-5,21),0.59)
		boom = Vector3(0,10.25,4.7)
		player.camera.fov = 52.0
	elif act in [Act.READY,Act.CHASE]:
		focus += (head-focus).limit_length(8)*0.017
	player.camera.position = boom+focus-player.position
	player.camera.rotation = Vector3(-atan2(boom.y,boom.z),0,0)
	if act==Act.GARAGE:
		player.camera.rotate_object_local(Vector3.BACK,ride.shake_roll)
	if player.weapon != null and player.weapon.get_reserve_ammo_count() < 30:
		player.weapon.set_reserve_ammo(540)
	var visible_snake := act not in [Act.HIDDEN,Act.WON]
	skin.visible = visible_snake
	dust.track(points,player.position,visible_snake,riding)
	if visible_snake:
		var show_nurse := act!=Act.ENDING or age<3.34
		if riding:
			show_nurse = ride.mode != Ride.Mode.HANG
		skin.pose(points,open,act in [Act.GARAGE,Act.ENDING],nurse,show_nurse,jaw,clock,width)
	if riding:
		if ride.mode != Ride.Mode.HANG:
			skin.ride_pose(nurse.direction_to(player.position).slide(Vector3.UP).normalized(),ride.feeding,ride.charged,ride.roll,clock)
	for body in bodies:
		var i := body.index
		body.position = nurse if i<0 else points[i]
		var active := (act==Act.CHASE and pounce>=0 and pounce<1.15) if i<0 else act in [Act.READY,Act.CHASE,Act.GARAGE,Act.FLEE]
		if act==Act.GARAGE:
			active = i == 0 or (i < 0 and ride.can_shoot())
			if i==0:
				body.position += Vector3.UP*1.5
		body.collision_layer = 4 if active else 0
	if player.weapon==null:
		return
	info.text = "17   /   断灯回廊         %d  /  %d       ·       HP   %d       ·       %s" % [health,MAX_HEALTH,player.current_hp,"换弹中" if player.is_reloading() else "弹药   %02d" % player.weapon.current_ammo]
	health_bar.value = health
	objective.position.y = 62 if riding else 73
	objective.text = notice if notify_time > 0 else _goal()
	radar.visible = act in [Act.READY,Act.CHASE,Act.FLEE,Act.HIDDEN]
	radar.queue_redraw()

func _goal() -> String:
	match act:
		Act.READY: return "WASD 移动开战    /    跑向北侧黄标    ·    Q 或 E 断灯    ·    Esc 离开"
		Act.CHASE:
			if pounce>=0 and pounce<0.85: return "护士扑击   /   跑出紫圈"
			if dark==0: return "中央黄标处断灯    Q 关西灯   ·   E 关东灯    /    从另一侧绕行"
			if open: return "边退边打金色后半身    /    %.1f 秒" % timer
			if gate: return "横灯已就绪   /   继续沿横廊靠近蛇身"
			return "沿%s面亮廊穿过金线   /   %.1f 秒" % ["东" if dark<0 else "西",timer]
		Act.FLEE: return "它逃了    /    R 换弹，赶往下一处开关"
		Act.HIDDEN: return "留意暗廊    /   %.1f" % (4-age)
		Act.FALL: return "楼板断裂    /    空格跳过"
		Act.GARAGE: return ride.prompt()
		Act.ENDING: return "反噬    /    空格跳过"
		Act.WON: return "击退成功    /    E 返回基地    ·    回车再战"
		Act.LOST: return "倒下了    /    回车重试%s    ·    Esc 返回基地" % ("蛇背" if resume_hp>0 else "回廊")
	return ""

func _hud() -> void:
	add_child(hud)
	for lab in [info,objective]:
		hud.add_child(lab)
		lab.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		lab.position.y = 18 if lab==info else 73
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.add_theme_font_size_override("font_size",20)
		lab.add_theme_constant_override("outline_size",6)
		lab.modulate = Arena.GOLD if lab==objective else Color.WHITE
	hud.add_child(health_bar)
	health_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	health_bar.position = Vector2(-235,51)
	health_bar.size = Vector2(470,9)
	health_bar.show_percentage = false
	health_bar.max_value = MAX_HEALTH
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(radar)
	radar.position = Vector2(30,46)
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar.draw.connect(_draw_map)

func _dot(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)*2.22

func _draw_map() -> void:
	radar.draw_rect(Rect2(-12,-12,126,178),Color("071719ce"))
	for x in [11.5,34.5]:
		for z in [11.5,34.5,57.5]:
			radar.draw_rect(Rect2(_dot(Vector3(x,0,z))-Vector2.ONE*20,Vector2.ONE*40),Color("61757a"))
	if act not in [Act.HIDDEN,Act.FLEE]:
		for i in 67:
			radar.draw_circle(_dot(points[i]),6,Arena.GOLD if open and i>=33 else Arena.RED)
	var target := Vector3(23,0,switch_z) if dark==0 else Vector3(23-dark*23,0,69-switch_z)
	if not gate:
		radar.draw_circle(_dot(target),7,Arena.GOLD,false,2)
	radar.draw_circle(_dot(player.position),4,Arena.MINT)
