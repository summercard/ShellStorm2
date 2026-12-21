extends Node3D
## Real renderer only. Launch with isolated APPDATA, --fixed-fps 60 --disable-vsync.
## Separate capture from wall-clock measurement. This arena deliberately holds targets still.
const ENEMY := preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const GUN := preload("res://assets/art/weapons/weapon_3d/wpn_gun_kit_root_top3d_v001.tscn")
const CASES := ["sweep", "heavy", "barrage", "boss"]
const FRAMES := 216
var camera := Camera3D.new()
var pool := ProjectilePool3D.new()
var lights: Array[Light3D] = []
var injector := MonsterInjector.new()
var out := OS.get_environment("COMBAT_QA")
var capture := "--capture" in OS.get_cmdline_user_args()
var kills := 0
var shots := 0
var actors: Array[Enemy3D] = []

func _ready() -> void:
	if out.is_empty() or DisplayServer.get_name() == "headless" or not OS.get_user_data_dir().replace("\\","/").begins_with(out + "/"):
		push_error("Set COMBAT_QA, APPDATA and use a real renderer")
		get_tree().quit(2)
		return
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method(), " ", get_viewport().size, " ", OS.get_user_data_dir())
	get_tree().node_added.connect(func(n: Node):
		if n is Light3D: lights.append(n))
	get_tree().node_removed.connect(func(n: Node):
		if n is Light3D: lights.erase(n))
	add_child(pool)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	var ground := StaticBody3D.new()
	add_child(ground)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 0.2, 80)
	shape.shape = box
	shape.position.y = -0.1
	ground.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80,80)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11,0.16,0.2)
	floor_mesh.material_override = mat
	ground.add_child(floor_mesh)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52,-30,0)
	light.shadow_enabled = true
	light.light_energy = 1.65
	add_child(light)
	if "--layers" in OS.get_cmdline_user_args():
		await _show_layers()
		return
	var results := []
	for rep in (1 if capture else 6):
		for scenario in CASES:
			var sample: Dictionary = await _trial(scenario)
			print("TRIAL ",rep," ",scenario," ",sample.shots," shots ",sample.kills," kills ",sample.peak)
			if rep > 0:
				results.append(sample)
	var file := FileAccess.open(out + "/frames.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(results))
	file.close()
	get_tree().quit()

func _spawn(kind: String, at: Vector3, hp: int) -> Enemy3D:
	var enemy := ENEMY.instantiate() as Enemy3D
	add_child(enemy)
	var config := injector.generate_box_enemy(kind,1,0,{"boss_content_id":"boss_monitor002","floor_number":0}) if kind == "boss" else injector.generate_explicit_enemy(kind,1,0)
	if _stage == 5:
		# Existing 1 s warning variant, separate from the instant blast A/B.
		config["death_explosion"] = {"enabled":true, "damage":180, "radius_m":5.0, "warning_sec":1.0}
	enemy.configure_from_enemy_data(config)
	enemy.position = at
	if kind != "boss":
		enemy.rotation.y = PI
	enemy.set_physics_process(false)
	enemy.ensure_body_presentation()
	enemy.current_hp = hp
	enemy.max_hp = hp
	enemy.killed.connect(func(_body, _data): kills += 1)
	actors.append(enemy)
	return enemy

func _trial(scenario: String) -> Dictionary:
	seed(20261219)
	injector.set_seed(20261219)
	camera.position = Vector3(0,15,11)
	camera.look_at(Vector3(0,0.7,0))
	camera.size = 11
	var gun := GUN.instantiate() as WeaponModel3D
	add_child(gun)
	var tree := BlueprintRegistry.build_weapon_tree("bp_rifle", "mod_bullet_standard")
	gun.configure_from_tree(tree)
	gun.position = Vector3(0,0.60,4)
	gun.visible = scenario != "boss"
	var boss: Enemy3D
	match scenario:
		"sweep":
			for i in 7:
				_spawn("melee_chaser",Vector3((i-3)*2.0,0,-2),gun.damage*2)
		"heavy":
			_spawn("fat_zombie03",Vector3(0,0,-1),gun.damage*10)
		"barrage":
			camera.size = 16
			for i in 9:
				_spawn("exploder",Vector3((i-4)*2.3,0,-1),gun.damage)
		"boss":
			camera.position = Vector3(6,10,-14)
			camera.look_at(Vector3(0,1,-1))
			camera.size = 12
			boss = _spawn("boss",Vector3.ZERO,18000)
			boss.monitor_combat.activation_completed = true
			boss._boss_skill_bag.assign(["monitor_spin_slam"])
			boss._boss_skill_index = 0
	for i in 25:
		await get_tree().process_frame
	shots = 0
	kills = 0
	var frames := PackedInt32Array()
	var peak := [0,0,0]
	var last := Time.get_ticks_usec()
	for tick in FRAMES:
		if scenario == "boss":
			if tick == 0:
				boss.ai_state = "telegraph"
				boss.monitor_combat.begin()
			boss.monitor_combat.tick(1.0/60.0)
			boss.avatar.sync_boss_presentation(boss.monitor_combat.presentation_context())
		else:
			if scenario == "barrage" and tick % 12 == 0:
				for i in 32:
					var dir := Vector3.FORWARD.rotated(Vector3.UP,TAU*i/32.0+tick*0.018)
					pool.acquire({"direction":dir,"speed":9.0,"hostile":true,"damage":1,"color":Color(1,0.24,0.1)},Vector3(0,1,-1)+dir)
			for enemy in actors:
				if is_instance_valid(enemy) and enemy.current_hp > 0:
					var aim := enemy.position - gun.position
					aim.y = 0
					gun.look_at(gun.position+aim)
					if gun._fire_now(aim.normalized(),null,1.0):
						shots += 1
					break
		await RenderingServer.frame_post_draw
		var effects := 0
		for bucket in VfxPool._active.values():
			effects += bucket.size()
		var lit := 0
		for source in lights:
			if source.light_energy > 0.0 and source.is_visible_in_tree():
				lit += 1
		peak = [maxi(peak[0],pool._live.size()),maxi(peak[1],lit),maxi(peak[2],effects)]
		if capture and tick in [20,38,62,81,96,110,126,128,135,150,187]:
			get_viewport().get_texture().get_image().save_png(out+"/%s_%03d.png"%[scenario,tick])
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append(now-last)
		last = now
	var sample := {"scenario":scenario,"us":frames,"peak":peak,"shots":shots,"kills":kills}
	for enemy in actors:
		if is_instance_valid(enemy): enemy.queue_free()
	actors.clear()
	for projectile in pool._live.duplicate():
		projectile._retire()
	gun.queue_free()
	tree.queue_free()
	VfxPool.clear_active()
	for i in 5:
		await get_tree().process_frame
	return sample


# QA only. Mask visible layers after the same contacts, without changing the shot
# sequence, physics or damage callbacks. Never connect this during a timed run.
var _stage := 0

func _show_layers() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var heading := Label.new()
	heading.position = Vector2(42, 32)
	heading.add_theme_font_size_override("font_size", 26)
	heading.modulate = Color("ffcd79")
	layer.add_child(heading)
	var detail := Label.new()
	detail.position = Vector2(42, 71)
	detail.add_theme_font_size_override("font_size", 17)
	detail.modulate = Color("d2e5ed")
	layer.add_child(detail)
	var titles := [
		["基础射击", "固定步枪与目标，暂时隐藏附加反馈"],
		["确认命中", "加上受击亮边、骨骼回弹与伤害数字"],
		["命中与击杀", "加上接触火星、飞溅和贴地断弧"],
		["连杀节奏", "加上枪口、弹壳、弹后短光与音效"],
		["重击与落地", "胖子僵尸  ·  预爆版，观察前掌落地与爆点"],
		["弹幕压力", "炸弹果  ·  优先保留敌弹轮廓"],
		["预警与收招", "显示器首领  ·  旋身砸地"]
	]
	var stages := ["sweep","sweep","sweep","sweep","heavy","barrage","boss"]
	var muted := AudioServer.is_bus_mute(0)
	RenderingServer.frame_pre_draw.connect(_mask_feedback)
	var passed := true
	for i in stages.size():
		_stage = i + 1
		AudioServer.set_bus_mute(0, muted or _stage < 4)
		heading.text = "%02d    %s" % [_stage, titles[i][0]]
		detail.text = titles[i][1]
		var result: Dictionary = await _trial(stages[i])
		print("LAYER ",_stage," ",result.shots," shots ",result.kills," kills ",result.peak)
		if _stage <= 4 and (result.shots != 20 or result.kills != 7):
			passed = false
	RenderingServer.frame_pre_draw.disconnect(_mask_feedback)
	AudioServer.set_bus_mute(0, muted)
	get_tree().quit(0 if passed else 1)


func _mask_feedback() -> void:
	if _stage >= 4:
		return
	for projectile: Projectile3D in pool._live:
		projectile.set_light_budget(false)
	if _stage == 1:
		for enemy in actors:
			if is_instance_valid(enemy):
				enemy.avatar._damage_flash.clear()
				if is_instance_valid(enemy.avatar._impact_pose):
					enemy.avatar._impact_pose.reset()
	for id in VfxPool._active:
		if _stage >= 2 and id == VfxPool3D.FX02_DAMAGE_NUMBER:
			continue
		if _stage >= 3 and id in [VfxPool3D.FX01_METAL_SPARK_HIT, VfxPool3D.FX01_ZOMBIE_GOO_DEATH]:
			continue
		for fx: VfxEffectBase3D in VfxPool._active[id]:
			fx.hide()
