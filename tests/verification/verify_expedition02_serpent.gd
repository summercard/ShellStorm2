extends Node

const Fight = preload("res://src/world3d/Expedition02Serpent3D.gd")
const TARGET = preload("res://scenes/Expedition02Serpent3D.tscn")
var fight: Fight
var ride_preview := false
var stage := 0
var saw_return := false
var saw_crash := false
var saw_breach := false
var saw_shake := false
var travel_shake := 0.0
var impact_shake := 0.0
var peak_camera_height := 0.0
var saw_draw := false
var travel := 0.0
var tick := 0
var last_act := -1
var images := {}
var clip_frame := 0
var record_interval := 3
var measured := false
var saw_dark := false
var saw_lower := false
var frames_path := OS.get_environment("SERPENT_CLIP")

func _record() -> void:
	clip_frame += 1
	var frame := clip_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(frames_path.path_join("%05d.jpg" % frame),0.90)

var side := -1
var stay := false
var check_garage_retry := false

func _ready() -> void:
	check_garage_retry = "--garage-retry" in OS.get_cmdline_user_args()
	stay = "--still" in OS.get_cmdline_user_args()
	fight = TARGET.instantiate()
	record_interval = 1 if "--full-rate" in OS.get_cmdline_user_args() else 3
	ride_preview = "--ride-preview" in OS.get_cmdline_user_args()
	if ride_preview:
		# Exercise the real retry path without replaying the switch maze for every camera pass.
		fight.resume_hp = 6800
		fight.resume_player = 100
	add_child(fight)
	if not _art_ok():
		print("SERPENT FAIL missing stage kit, unexpected collider or light")
		get_tree().quit(1)
		return
	if DisplayServer.get_name() != "headless":
		measured = true
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if "--east" in OS.get_cmdline_user_args():
		side = 1

func _art_ok() -> bool:
	var upper := fight.arena.ward
	var lower := fight.arena.garage
	var a := upper.get_node_or_null("WardArt")
	var b := lower.get_node_or_null("WardArt")
	if a == null or b == null or lower.visible:
		return false
	if upper.find_children("*", "StaticBody3D", true, false).size() != 11 or lower.find_children("*", "StaticBody3D", true, false).size() != 35:
		return false
	if a.find_children("*", "CollisionObject3D", true, false).size() + b.find_children("*", "CollisionObject3D", true, false).size() > 0:
		return false
	for root in [a, b]:
		if root.find_children("Tile_*", "Node3D", true, false).is_empty() or root.find_children("Bay_*", "Node3D", true, false).is_empty():
			return false
	if not b.find_children("Ambulance_*", "Node3D", true, false).is_empty():
		return false
	if b.find_children("Column_*", "Node3D", true, false).size() != 20 or b.find_children("Bay_*", "Node3D", true, false).size() != 60:
		return false
	if b.find_children("Tile_*", "Node3D", true, false).size() != 81 or b.find_children("*", "OmniLight3D", true, false).size() != 15:
		return false
	# 主廊从角色落点到北出口，横廊从蛇尾到离场位置。
	var walk := AABB(Vector3(13,0.05,-2.5),Vector3(2,1.8,30))
	var lunge := AABB(Vector3(-13,0.05,16.1),Vector3(72,2.6,9.8))
	for node in lower.find_children("*", "StaticBody3D", true, false):
		var body := node as StaticBody3D
		var shape := (body.get_child(0) as CollisionShape3D).shape as BoxShape3D
		var obstacle := AABB(body.position-shape.size*0.5,shape.size)
		if walk.intersects(obstacle) or lunge.intersects(obstacle):
			return false
	if fight.arena.exit.position.distance_to(Vector3(14,0.07,-2.3))>0.01:
		return false
	for bank in [fight.arena.west_bank, fight.arena.east_bank]:
		if bank.is_visible_in_tree() or bank.find_children("*", "OmniLight3D", true, false).is_empty():
			return false
	print("SERPENT ART PASS 2 kits / 11+35 static bodies / hospital cross-passage / 20 piers")
	return true


func _move(action := "") -> void:
	for key in ["move_up","move_down","move_right","move_left"]:
		if key==action:
			Input.action_press(key)
		else:
			Input.action_release(key)

func _capture(tag: String) -> void:
	if images.has(tag) or DisplayServer.get_name()=="headless" or OS.get_environment("SERPENT_SHOTS").is_empty():
		return
	images[tag] = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(OS.get_environment("SERPENT_SHOTS").path_join(tag+".png"))

func _fire(target: Vector3) -> void:
	var p := fight.player
	var dir := p.position.direction_to(Vector3(target.x,p.position.y,target.z))
	p.aim_direction = dir
	p.aim_yaw = atan2(-dir.x,-dir.z)
	p.weapon.try_fire(dir,p)
	if p.weapon.current_ammo==0 and not p.is_reloading():
		p.request_reload()

func _physics_process(_delta: float) -> void:
	tick += 1
	var f := fight
	var p := f.player
	var at := p.position
	if measured and tick >= 20 and tick % 30 == 0:
		var vp := get_viewport()
		print("SERPENT VIEW ", JSON.stringify({
			"tick":tick, "act":f.act, "clip":clip_frame, "foot":[at.x, at.z],
			"primitives":vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
			"draws":vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()),
			"cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
		}))
	if f.act == Fight.Act.CHASE and f.dark != 0:
		saw_dark = not f.arena.west_bank.is_visible_in_tree() and not f.arena.east_bank.is_visible_in_tree() and f.arena.shades[0].visible == (f.dark == -1) and f.arena.shades[1].visible == (f.dark == 1)
		if not saw_dark:
			print("SERPENT FAIL light bank drift")
			get_tree().quit(1)
			return
	if f.act == Fight.Act.GARAGE:
		saw_lower = f.ride.is_visible_in_tree() and not f.arena.garage.is_visible_in_tree() and not is_instance_valid(f.arena.ward)
	if tick < 20:
		return
	if not frames_path.is_empty() and tick%record_interval==0 and DisplayServer.get_name()!="headless":
		if f.act in [Fight.Act.FALL,Fight.Act.GARAGE,Fight.Act.ENDING]:
			_record()
	if tick%180==0 or f.act!=last_act:
		print("SERPENT ",tick," stage=",stage," act=",f.act," hp=",p.current_hp," pos=",at," snake=",f.head," boss=",f.health," open=",f.open," fire=",f.stats)
		last_act=f.act
	if stay or (check_garage_retry and f.act in [Fight.Act.GARAGE,Fight.Act.LOST]):
		_move("move_up" if tick<33 else "")
		if f.act == Fight.Act.LOST:
			print("SERPENT STILL jumps=",f.stats.jumps," caught=",f.stats.caught," shots=",f.stats.shots)
			if stay and (f.stats.caught==0 or f.stats.shots!=0):
				get_tree().quit(1)
				return
			# Keep this harness alive while SceneTree swaps the trial.
			fight.reparent(get_tree().root)
			get_tree().current_scene = fight
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.pressed = true
			Input.parse_input_event(key)
			set_physics_process(false)
			_check_retry()
		elif (stay and tick>2000) or tick>18000:
			get_tree().quit(1)
		return
	if tick>18000 or f.act==Fight.Act.LOST:
		print("SERPENT FAIL ",f.stats)
		get_tree().quit(1)
		return
	var right := "move_right" if side<0 else "move_left"
	var left := "move_left" if side<0 else "move_right"
	var along := (23-at.x)*side
	match f.act:
		Fight.Act.READY:
			_move("move_up")
		Fight.Act.CHASE:
			var next := "move_up" if f.switch_z==46 else "move_down"
			if stage==0:
				if f.age>1.6: _capture("approach")
				_move(next)
				if absf(at.z-f.switch_z)<0.38:
					var event := InputEventKey.new()
					event.keycode = KEY_Q if side<0 else KEY_E
					event.pressed = true
					Input.parse_input_event(event)
					stage=1
					_move(right)
			elif stage==1:
				_move(right)
				if along>5 and f.stats.shots==0:
					_fire(f.head)
				if f.pounce>0.2:
					_capture("pounce")
				if along>22.55:
					stage=2
			elif stage==2:
				_move(next)
				if absf(at.z-(69-f.switch_z))<0.33:
					stage=3
			elif stage==3:
				_move(left)
				if along< -5.4:
					stage=4
			elif stage==4:
				_capture("weak")
				_move(right)
				_fire(Vector3(23+side*23,0,69-f.switch_z))
				if along>13:
					stage=3
		Fight.Act.FLEE,Fight.Act.HIDDEN:
			stage=0
			if absf(at.x-23)>0.26:
				_move(left if along>0 else right)
			else:
				_move()
			if not p.is_reloading():
				p.request_reload()
		Fight.Act.FALL:
			_move()
			if f.age>1.95:
				_capture("fall")
		Fight.Act.GARAGE:
			var ride := f.ride
			if ride.tunnel.breaches != f.stats.crashes or ride.tunnel._bays.size() != 14:
				print("SERPENT FAIL wall destruction drift")
				get_tree().quit(1)
				return
			var lens_height := p.camera.global_position.y - ride.tunnel.global_position.y
			peak_camera_height = maxf(peak_camera_height,lens_height)
			if lens_height >= Fight.Ride.Tunnel.HEIGHT or absf(ride.shake_roll)>deg_to_rad(1.5):
				print("SERPENT FAIL camera outside tunnel or excessive roll")
				get_tree().quit(1)
				return
			if f.age>.55 and ride.buck==0.0:
				travel_shake = maxf(travel_shake,ride.shake.length())
			if ride.buck>.65:
				impact_shake = maxf(impact_shake,ride.shake.length())
				saw_shake = saw_shake or ride.shake.length()>.2
				saw_breach = saw_breach or (ride.tunnel._wreck.get_node("FracturedBase").is_visible_in_tree() and not ride.tunnel._intact.is_visible_in_tree())
			if f.age>0.1:
				if absf(at.y-Fight.Ride.DECK)>0.12 or absf(ride.player_lane.x)>1.8 or ride.distance<=travel:
					print("SERPENT FAIL detached or stopped ",at,ride.player_lane)
					get_tree().quit(1)
					return
				travel = ride.distance
			if ride_preview and f.age > 8.0:
				print("SERPENT PREVIEW END ", f.stats)
				get_tree().quit(0 if saw_crash and saw_shake and saw_breach and _motion_ok() and f.stats.strong >= 4 else 1)
				return
			var direction := sin(f.age*3.4)
			_move("move_left" if direction<0 else "move_right")
			if f.age>0.5:
				_capture("ride")
			if ride.feeding>0.57:
				saw_draw = true
				_capture("draw")
			if ride.buck>0.13 and ride.buck<0.25:
				_capture("ruin")
			if ride.mode==Fight.Ride.Mode.FIRE and ride.elapsed>.5:
				_capture("breach")
			if ride.buck>0.45 and ride.buck<0.83:
				saw_crash = true
				_capture("crash")
			if ride.mode==Fight.Ride.Mode.FIRE and ride.salvos>=2:
				_capture("burst")
			if ride.mode==Fight.Ride.Mode.CLIMB and ride.elapsed>0.68:
				saw_return = true
				_capture("climb")
			if ride.mode==Fight.Ride.Mode.DROP and ride.elapsed>0.3:
				_capture("drop")
			# Allow one full meal, then knock it off during the next extraction.
			if f.stats.strong<4 or (f.stats.interrupts==0 and ride.mode!=Fight.Ride.Mode.DRAW):
				if not p.is_reloading():
					p.request_reload()
			elif ride.mode==Fight.Ride.Mode.DRAW:
				_fire(f.nurse)
			else:
				_fire(f.head)
		Fight.Act.ENDING:
			_move()
			if f.age>1.7:
				_capture("throw")
			if f.age>3.05:
				_capture("bite")
		Fight.Act.WON:
			var ok: bool = saw_dark and saw_lower and saw_draw and saw_crash and saw_shake and saw_breach and _motion_ok() and saw_return and f.stats.interrupts>0 and f.stats.strong>=4 and f.stats.weak_spit>=2 and f.stats.dodged>0 and f.stats.escapes>0 and f.stats.weak>0 and f.stats.jumps>0 and f.stats.garage>0 and f.stats.meals==f.stats.crashes and f.pools.is_empty() and not f.skin.visible
			print("SERPENT ", "PASS" if ok else "FAIL", " frames=",tick," player=",p.current_hp," ",f.stats)
			get_tree().quit(0 if ok else 1)

func _motion_ok() -> bool:
	print("SERPENT MOTION travel=",travel_shake," impact=",impact_shake," max_camera_y=",peak_camera_height)
	return travel_shake>.025 and travel_shake<.2 and impact_shake>3*travel_shake and peak_camera_height>20

func _check_retry() -> void:
	for i in 30:
		await get_tree().process_frame
		var fresh := get_tree().current_scene as Fight
		if is_instance_valid(fresh) and fresh != fight and fresh.act == (Fight.Act.GARAGE if check_garage_retry else Fight.Act.READY):
			print("SERPENT RETRY PASS hp=",fresh.player.current_hp)
			get_tree().quit(0)
			return
	print("SERPENT RETRY FAIL")
	get_tree().quit(1)
