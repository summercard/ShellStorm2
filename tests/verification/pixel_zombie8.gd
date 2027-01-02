extends "res://tests/verification/pixel_enemies.gd"
## --fixed-fps 30 at 1280x720, fresh HARE_OUT with isolated APPDATA.
var title := Label.new()
var count := Label.new()
var heading := Label.new()
var kills := 0

func _text(parent: CanvasLayer, label: Label, at: Vector2, size: int, tint: String) -> void:
	label.position = at
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color", Color(tint))
	parent.add_child(label)

func _run() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	_text(ui,title,Vector2(48,42),32,"ecf4fe")
	_text(ui,count,Vector2(48,92),18,"75e7cf")
	_text(ui,heading,Vector2(1042,52),23,"ffcb77")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_energy = .49
	env.environment.ambient_light_color = Color("c2d2ef")
	add_child(env)
	key.light_energy = 4.3
	key.rotation_degrees = Vector3(-55,35,0)
	# Startup calls the normal gravity/movement code. Give the stage a solid floor.
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(30.,.4,30.)
	ground.add_child(shape)
	ground.position.y = -.2
	add_child(ground)
	var e := _spawn("melee_chaser")
	e.rotation.y = PI
	for tick in 7:
		await get_tree().process_frame
	var model := e.avatar._pixel
	assert(model.rig!=null)
	var h := model.body_height
	cam.size = h*2.04
	cam.position = Vector3(0,18,10)+cam.global_basis.y*(h*.42-.31)
	var labels := ["正面","右前","右侧","右后","背面","左后","左侧","左前"]
	# Replay selected state transitions on the production avatar. The independent
	# pixel_zombie_combat scene lets the AI choose and resolve these transitions.
	cam.size = h*2.32
	cam.position += cam.global_basis.y*h*.12
	title.text = "发现玩家   /   转身与抬头"
	count.text = "01     ALERT    •    ROAR"
	heading.text = "0.5×   慢放"
	e.rotation.y = PI+PI*.5
	e.velocity = Vector3.ZERO
	e.transition_to("idle")
	for i in 12: await _capture()
	e.transition_to("alert")
	var started := e._begin_monster_startup(Vector3.BACK)
	assert(started)
	var peak := 0.
	for i in 25:
		e._state_time = i/30.
		if e.ai_state == "alert":
			e._tick_alert_state(Vector3.BACK,1./30.,.5)
		await _capture()
		peak = maxf(peak,model.rig.notice)
	assert(absf(e.position.y)<.1)
	assert(peak>.7 and e.ai_state=="chase")
	print("ZOMBIE8_NOTICE peak=",peak," end=",total)
	cam.size = h*2.04
	cam.position -= cam.global_basis.y*h*.12
	title.text = "攻击   /   蓄力与挥击"
	count.text = "02     WINDUP    •    STRIKE    •    RECOVERY"
	for angle in [0., PI*.25, PI*.5]:
		e.rotation.y = PI+float(angle)
		for i in 7: await _capture()
		e.transition_to("telegraph")
		var tell := e._telegraph_duration()
		for i in ceili(tell*30.):
			e._state_time = i/30.
			await _capture()
		e.transition_to("attack")
		await _capture()
		e.transition_to("recovery")
		for i in ceili(e._recovery_duration()*30.):
			e._state_time = i/30.
			await _capture()
			if i == 0: assert(model.rig.strike > .95)
		e.transition_to("chase")
		for i in 4: await _capture()
	print("ZOMBIE8_STRIKE end=",total)
	cam.size = h*2.34
	cam.position += cam.global_basis.y*h*.12
	title.text = "受击   /   回弹与连续命中"
	count.text = "03     HIT    •    RECOIL    •    FOLLOW-THROUGH"
	e.rotation.y = PI+PI*.25
	var before := e.current_hp
	for i in 70:
		if i in [8,26,47,51]:
			var push := Vector3.RIGHT if i in [8,47] else Vector3.LEFT
			e.take_damage(1,false,push,.85 if i==26 else 0.,false)
		await _capture()
	assert(e.current_hp==before-4 and model.rig.hit_age>=model.rig.HIT_SECONDS)
	print("ZOMBIE8_HIT end=",total)
	cam.size = h*2.04
	cam.position -= cam.global_basis.y*h*.12
	heading.text = ""
	title.text = "小僵尸   /   八向行走"
	count.text = "04     SHELLSTORM  2     •     8 VIEWS"
	var seen := {}
	var joints := {}
	for i in 192:
		var view := floori(i/24.)
		e.rotation.y = PI+view*PI/4.
		e.velocity = -e.global_basis.z*2.3
		heading.text = "%02d / 08    %s" % [view+1,labels[view]]
		await get_tree().process_frame
		await _capture()
		assert(model.rig.face==view and model.shadow.mesh==model.mesh)
		seen[model.rig.face]=true
		for j in 6:
			var sc := model.bones.get_bone_pose_scale(j)
			assert(sc==Vector3.ONE if j!=0 else absf(sc.y-1.)<.02001)
			if model.bones.get_bone_pose_position(j).length()>.001:
				joints[j]=true
	assert(seen.size()==8 and joints.size()==6)
	print("ZOMBIE8 views=",seen.size()," joints=",joints.size())
	title.text = "六件拆分   /   重新拼装"
	count.text = "05     HEAD    +    BODY    +    HANDS    +    FEET"
	heading.text = "06   PARTS"
	e.rotation.y = PI
	e.velocity = Vector3.ZERO
	for tick in 3: await get_tree().process_frame
	model.set_process(false)
	model.heading=Vector3.BACK
	model._process(0.)
	var rest := []
	for j in 6:
		rest.append(model.bones.get_bone_pose_position(j))
	for i in 108:
		var separation := smoothstep(5.,31.,i)*(1.-smoothstep(71.,99.,i))
		var offsets := [Vector2(0,-.07),Vector2(0,.17),Vector2(-.22,-.25),
			Vector2(.22,-.25),Vector2(-.49,.02),Vector2(.49,.02)]
		for j in 6:
			var v: Vector2 = offsets[j]
			model.bones.set_bone_pose_position(j,Vector3(v.x,v.y,.25)*h*separation+rest[j])
		await _capture()
	model.set_process(true)
	e.killed.connect(func(_enemy: Enemy3D,_loot: Dictionary): kills+=1)
	e.rotation.y=PI+PI/4.
	heading.text = "0.5×   慢放"
	title.text="死亡   /   部件散落"
	count.text="06     IMPACT    •    LANDING"
	for i in 12:
		e.velocity=Vector3.RIGHT*1.72
		await _capture()
	var view_at_death := model.rig.face
	cam.size = h*2.34
	cam.position -= cam.global_basis.y*h*.12
	e.take_damage(e.current_hp,false,Vector3.RIGHT)
	assert(kills==1)
	var piece := get_node_or_null("PixelZombieDebris") as Pixel
	assert(is_instance_valid(piece) and piece.rig.face==view_at_death and piece.mesh==model.mesh)
	for i in 41:
		await _capture()
		if i==14:
			assert(is_instance_valid(piece) and piece.bones.get_bone_pose_position(1).length()>.10)
	assert(not is_instance_valid(piece) and kills==1)
	print("ZOMBIE8_DEATH kills=",kills," released=true frames=",total)
	get_tree().quit(0)
