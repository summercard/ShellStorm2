extends "res://tests/verification/pixel_enemies.gd"
## Invoke with the same isolated profile as pixel_enemies. motion.json is a
## deterministic 24 Hz sample of the in-game rig, in atlas pixel coordinates.
const Mechanism = preload("res://src/pixel/enemies/crt8.gd")
const CRT = preload("res://src/enemy3d/CrtEnemyRules.gd")
const FPS := 24
var samples := 0
var kills := 0

func _run() -> void:
	# A stale imported page can have correct dimensions while old pieces land
	# under new UVs. Fail before capturing if a development import is behind.
	for name_stem in ["p09","p09_n","p10","p10_n","crt_break","crt_break_n"]:
		var path := Pixel.DATA+"ensemble/"+str(name_stem)+".png"
		var stamp := ConfigFile.new()
		if Engine.is_editor_hint() or OS.has_feature("editor"):
			assert(stamp.load(path+".import")==OK)
			var cache_path := str(stamp.get_value("remap","path")).get_basename()+".md5"
			assert(FileAccess.get_file_as_string(cache_path).contains(FileAccess.get_md5(path)),path+" needs import")
	var book := {}
	for id: String in Mechanism.IDS:
		var actor := _spawn(id)
		actor.set_process(false)
		var avatar := actor.avatar
		avatar._process(0.)
		avatar.set_process(false)
		var sprite := avatar._pixel
		sprite.set_process(false)
		assert(sprite.mechanism and sprite.rig.data.mechanism==id,id)
		assert(is_equal_approx(sprite.body_height,actor.get_world_body_height()*1.20),str([id,sprite.body_height,actor.get_world_body_height()]))
		var duration := {"off":.5,"boot":CRT.BOOT_SECONDS,"idle":2.5,"alert":.50,
			"move":4. if id=="crt_orb" else 1.,"attack":actor._telegraph_duration()+actor._recovery_duration(),
			"hurt":.5,"death":1.50,"death_unpowered":.95}
		if id=="interferer_a":
			duration.attack = actor._telegraph_duration()+CRT.RING_DURATION
			duration.death = .95
		if id=="crt_orb":
			duration.death = 43./FPS
		var actions := {}
		for action: String in duration:
			var views := []
			for view in 8:
				var frames := _sample(actor,id,action,view,duration[action])
				assert(not frames.is_empty())
				if action=="off":
					assert(frames.front()==frames.back())
				else:
					var moves := false
					for frame: Array in frames:
						if frame.slice(4,10)!=frames.front().slice(4,10):
							moves = true
							break
					assert(moves,id+" no motion in "+action)
				if id=="crt_lasher" and action=="attack":
					assert(sprite.rig.mask & 16)
					var contact := roundi(actor._telegraph_duration()*FPS)
					assert(absf(frames[contact][8][2]-frames[contact-2][8][2])>.9)
				if id=="crt_orb" and action=="move":
					assert(absf(absf(frames[FPS][4][2])-PI*.5)<.01)
				views.append(frames)
			actions[action] = {"duration":duration[action],"views":views}
		book[id] = actions
		print("PIXEL_CRT_CLIPS ",id," height=",sprite.body_height," views=8 clips=",actions.size())
		actor.queue_free()
		await get_tree().process_frame
	var log_file := FileAccess.open(out.path_join("motion.json"),FileAccess.WRITE)
	assert(log_file)
	log_file.store_string(JSON.stringify(book))
	log_file.close()
	await _proof()
	await _live()
	print("PIXEL_CRT_OK views=32 actions=36 samples=",samples," live_kills=",kills)
	get_tree().quit(0)

func _sample(actor: Enemy3D, id: String, action: String, view: int, duration: float, preview := false) -> Array:
	var avatar := actor.avatar
	var sprite := avatar._pixel
	sprite.bind_sprite(id,sprite.body_height,preview)
	sprite.heading = Vector3(sin(view*PI/4.),0.,cos(view*PI/4.))
	sprite.t = 0.
	sprite.gait = 0.
	sprite._process(0.)
	assert(sprite.rig.face==view)
	assert(sprite.global_basis.is_equal_approx(cam.global_basis.orthonormalized()))
	var rig := sprite.mechanism
	if preview:
		sprite.shadow.forced_light = key
	var frames := []
	var tell := actor._telegraph_duration()
	var rest := actor._recovery_duration()
	var count := ceili(duration*FPS-.00001)
	for tick in count:
		var age := float(tick)/FPS
		var delta := 0. if tick==0 else 1./FPS
		match action:
			"off","boot":
				avatar.sample_crt_visual(action,age)
			"idle":
				avatar.sync_presentation("idle",age,0.,tell,rest)
			"alert":
				rig.sync_action("alert",age,tell,rest,.15,.50)
			"move":
				var speed := TAU*1.25*actor.global_basis.x.length()/duration if id=="crt_orb" else actor.get_effective_move_speed()
				avatar.sync_presentation("chase",age,speed,tell,rest,speed,delta)
				sprite.gait = TAU*age-delta*(8.+5.5*sprite.motion)
			"attack":
				if age < tell:
					avatar.sync_presentation("telegraph",age,0.,tell,rest)
					sprite.warning = .47+.37*sin(age*15.)
				else:
					avatar.sync_presentation("recovery",age-tell,0.,tell,rest)
					sprite.warning = 0.
					if id=="crt_shooter" and age-delta<tell:
						avatar.pixel_shot()
					if id=="interferer_a":
						rig.ring_clock = age-tell
			"hurt":
				if tick==0:
					rig.impact(Vector3.RIGHT,sprite.global_basis,.68)
					sprite.flash_hit()
			"death","death_unpowered":
				if tick==0:
					avatar.sample_crt_visual("active" if action=="death" else "off",0.)
					sprite._process(0.)
					avatar.begin_crt_death(action=="death")
					if not preview:
						assert(is_equal_approx(avatar._crt_retire_seconds,duration))
				assert(not avatar.sample_crt_death(age))
		sprite._process(delta)
		if action.begins_with("death"):
			var split := id=="crt_orb" and action=="death" and tick>=10
			assert((rig.fragments!=null)==split)
		frames.append(_bake(sprite))
		if not preview:
			samples += 1
	return frames

func _bake(sprite: Pixel) -> Array:
	var rig := sprite.mechanism
	var out_frame := []
	for k in ["power","dissolve","hurt","warning"]:
		out_frame.append(snappedf(float(sprite.paint.get_shader_parameter(k)),.001))
	for joint in 6:
		var pose := sprite.bones.get_bone_pose(joint)
		assert(pose.is_finite() and pose.basis.get_scale().is_equal_approx(Vector3.ONE))
		var offset := (pose*rig.pivots[joint]-rig.pivots[joint])/rig.unit
		out_frame.append([roundi(offset.x),roundi(-offset.y),snappedf(-atan2(pose.basis.x.y,pose.basis.x.x),.0001)])
	var signals := []
	for gain in rig.signal_strength:
		signals.append(snappedf(gain,.001))
	out_frame.append(signals)
	if rig.fragments:
		assert(sprite.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()==14*4)
		var fragments := []
		for id in 14:
			var pose := sprite.bones.get_bone_pose(id)
			var pos := (pose.origin-rig.point(0.,0.))/rig.unit
			fragments.append([roundi(pos.x),roundi(-pos.y),snappedf(-atan2(pose.basis.x.y,pose.basis.x.x),.0001)])
		out_frame.append(fragments)
	return out_frame

# Real AI power gate, projectile callback, actual damage, death and retirement.
func _live() -> void:
	cam.size = 8.4
	var actors: Array[Enemy3D] = []
	for powered in [false,true]:
		for id: String in Mechanism.IDS:
			var actor := _spawn(id)
			actor.set_process(false)
			actor.global_position = Vector3((actors.size()%4-1.5)*3.,0.,-2. if powered else 2.)
			actor.rotation.y = PI
			actor.avatar._process(0.)
			var sprite := actor.avatar._pixel
			actor._crt_power_phase = "off"
			actor._sync_crt_power_presentation()
			sprite._process(0.)
			assert(sprite.power==0.)
			if powered:
				assert(actor.request_crt_wake())
				actor._tick_crt_power(.68)
				assert(sprite.power>0. and sprite.power<1.)
				actor._tick_crt_power(1.)
				assert(sprite.power==1. and actor._crt_power_phase=="active")
				if id=="crt_shooter":
					assert(actor._fire_crt_shooter_round(Vector3.RIGHT))
					assert(sprite.rig.shot==1.)
				var hp := actor.current_hp
				actor.take_damage(1,false,Vector3.RIGHT,.5,false)
				assert(actor.current_hp==hp-1 and sprite.rig.hit_age==0.)
			actor.killed.connect(func(_victim: Enemy3D,_loot: Dictionary): kills+=1)
			actor.take_damage(actor.current_hp,false,Vector3.RIGHT)
			assert(actor.ai_state=="dead" and actor.collision_layer==0)
			assert(sprite.mechanism._powered_death==powered)
			actor.set_process(true)
			actors.append(actor)
	for frame in 62:
		if frame in [1,7,15,20,26,36,45,53]:
			await _capture()
		else:
			await get_tree().process_frame
	assert(kills==8)
	for actor in actors:
		assert(not is_instance_valid(actor))

func _proof() -> void:
	# Nine controlled in-engine frames at true display heights, independent
	# of catalogue JS. The live pass below then uses real damage and retirement.
	var actors: Array[Enemy3D] = []
	cam.size = 6.45
	cam.position = Vector3(0.,19.32,10.)
	cam.look_at(Vector3(0.,2.,0.))
	for id: String in Mechanism.IDS:
		var actor := _spawn(id)
		actor.global_position = Vector3((actors.size()-1.5)*2.85,0.,0.)
		actor.rotation.y = PI
		actor.set_process(false)
		actor.avatar.set_process(false)
		actor.avatar._process(0.)
		actor.avatar._pixel.set_process(false)
		actors.append(actor)
	for pose in [["off",0.,0],["boot",.69,0],["idle",.15,0],["alert",.26,1],["move",.29,2],
			["attack",0.,1],["hurt",.12,0],["death_unpowered",.59,0],["death",.68,0]]:
		for actor in actors:
			var seconds: float = actor._telegraph_duration() if pose[0]=="attack" else pose[1]
			_sample(actor,actor.enemy_kind,pose[0],pose[2],seconds+1./FPS,true)
		await get_tree().process_frame
		await _capture()
	for actor in actors:
		actor.queue_free()
	await get_tree().process_frame
