extends Node3D
## The trigger runs in physics ticks. For captures use --fixed-fps 60 and SHELLSTORM_PISTOL_FRAMES.
const PLAYER := preload("res://scenes/Player3D.tscn")
const ENEMY := preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const SMOKE := VfxPool3D.FX01_PISTOL_SMOKE
const HIT := VfxPool3D.FX01_METAL_SPARK_HIT
var _pool := ProjectilePool3D.new()
var _player: Player3D
var _enemy: Enemy3D
var _out := OS.get_environment("SHELLSTORM_PISTOL_FRAMES")
var _failures: Array[String] = []
var _tick := -1
var _shots: Array[int] = []
var _saw_impact := false
var _peak_live := -1


func _ready() -> void:
	seed(20261221)
	add_child(_pool)
	await get_tree().physics_frame
	_check_prefabs()
	_check_flight()
	_setup_range()
	for i in 12:
		await get_tree().physics_frame
	# Player initialization samples the mouse once. Pin aim only after that deferred setup.
	_player.aim_direction = Vector3.FORWARD
	_player.aim_yaw = 0.0
	_player.avatar.visual_root.rotation.y = 0.0
	_player.get_node("AimCursor").hide()
	for i in 8:
		await get_tree().physics_frame
	_tick = 0
	while _tick < 85:
		if _out.is_empty():
			await get_tree().physics_frame
		else:
			await RenderingServer.frame_post_draw
			var err := get_viewport().get_texture().get_image().save_png(_out.path_join("shot_%03d.png" % _tick))
			_check(err == OK, "写出渲染帧失败")
	_check(_shots.size() == 20 and _player.weapon.current_ammo == 12, "1 秒连射的发数或弹匣消耗不符：%s" % [_shots])
	for i in _shots.size():
		_check(_shots[i] == i * 3, "射击间隔不是 50 ms：%s" % [_shots])
	_check(_saw_impact and _enemy.current_hp < _enemy.max_hp, "标准弹实射没有触发手枪命中")
	if DisplayServer.get_name() != "headless":
		_check(_peak_live > 6 and _peak_live < 140, "烟尘批次为空或超出预算")
	_check(VfxPool.active_count(SMOKE) == 0 and VfxPool.active_count(HIT) == 0, "停火后未完全散去")
	_check(VfxPool.active_count(VfxPool3D.FX01_MUZZLE_FLASH) == 0, "停火后枪口仍亮")
	for msg in _failures:
		push_error(msg)
	print("PISTOL_BURST_%s: shots=%s, peak_wisps=%d, hits=%s" % ["OK" if _failures.is_empty() else "FAIL", _shots, _peak_live, _saw_impact])
	get_tree().quit(0 if _failures.is_empty() else 1)


func _physics_process(delta: float) -> void:
	if _tick < 0:
		return
	_player._tick_action_overlays(delta)
	if _tick == 21:
		var actual := -_player.weapon.get_muzzle_socket().global_basis.z.normalized()
		_check(actual.dot(Vector3.FORWARD) > 0.99, "实射枪口偏离目标")
	if _tick < 60 and _player.weapon.try_fire(Vector3.FORWARD, _player):
		_shots.append(_tick)
	for effect in VfxPool._active[HIT]:
		if effect.get_node("PistolBurst").visible:
			_saw_impact = true
	for effect in VfxPool._active[SMOKE]:
		var batch := effect.get_node("Clouds") as MultiMeshInstance3D
		# visible_instance_count is the high-water mark of the ring, not the number still alive.
		if DisplayServer.get_name() != "headless":
			var live := 0
			var clock := float(batch.get_instance_shader_parameter(&"clock"))
			for index in batch.multimesh.visible_instance_count:
				if clock - batch.multimesh.get_instance_custom_data(index).r < 1.0:
					live += 1
			_peak_live = maxi(_peak_live, live)
	_tick += 1


func _check_prefabs() -> void:
	var versions := {VfxPool3D.FX01_MUZZLE_FLASH: "v003", HIT: "v003", SMOKE: "v001"}
	for id: String in versions:
		var effect := VfxPool3D.create_unpooled(id)
		_check(effect != null, "%s 未注册" % id)
		if effect == null:
			continue
		_check(effect.get_meta(&"asset_id", "") == id and effect.get_meta(&"asset_version", "") == versions[id], "%s 编号或版本不符" % id)
		_check(effect.find_children("*", "CollisionObject3D", true, false).is_empty()
			and effect.find_children("*", "CollisionShape3D", true, false).is_empty(), "%s 特效不应带碰撞" % id)
		effect.free()


func _check_flight() -> void:
	var start := Vector3(7, -1175, -3)
	var config := {"direction": Vector3.RIGHT, "speed": 60.0, "range": 15.0, "hostile": false,
		"visual_id": "mod_bullet_standard", "gun_bullet_geometry": {"pistol": true}}
	var shot := _pool.acquire(config, start)
	shot._physics_process(1.0 / 60.0)
	if VfxPool.active_count(SMOKE) != 1:
		_failures.append("首段没有生成单一烟尘批次")
		shot.cancel()
		return
	var smoke := VfxPool._active[SMOKE].back() as VfxEffectBase3D
	var clouds := smoke.get_node("Clouds") as MultiMeshInstance3D
	var batch := clouds.multimesh
	_check(not smoke.has_follow_target() and batch.visible_instance_count == 3, "首米应在 0、0.36、0.72 m 原地留烟")
	var saved := clouds.global_position
	_check(saved.is_equal_approx(start), "烟尘批次未锚在首段世界坐标")
	# The dummy backend doesn't store multimesh buffers. Check actual instance data in both renderers.
	if DisplayServer.get_name() != "headless":
		_check(clouds.to_global(batch.get_instance_transform(1).origin).distance_to(start + 0.36 * Vector3.RIGHT) < 0.001, "烟尘世界坐标不符")
	for i in 14:
		shot._physics_process(1.0 / 60.0)
	_check(not shot._active and is_equal_approx(shot.global_position.distance_to(start), 15.0), "末米未完成扫掠")
	_check(batch.visible_instance_count == 42, "沿程取样不连续")
	var reused := _pool.acquire({"direction":Vector3.BACK, "hostile":true, "visual_id":"mod_bullet_standard"}, Vector3.ONE)
	reused._physics_process(1.0 / 60.0)
	_check(shot == reused and batch.visible_instance_count == 42, "敌弹复借时错误留烟")
	reused.cancel()
	smoke._process(0.09)
	_check(smoke.visible and clouds.global_position.is_equal_approx(saved), "烟尘跟随子弹或过早消失")
	if DisplayServer.get_name() != "headless":
		_check(clouds.to_global(batch.get_instance_transform(1).origin).distance_to(start + 0.36 * Vector3.RIGHT) < 0.001, "复借后第一段烟尘偏移")
	smoke._process(0.08)
	_check(not smoke.visible and batch.visible_instance_count == 0, "烟尘超时或未清空")
	var left := VfxPool.leave_pistol_smoke(start, start + Vector3.FORWARD * 0.2, 0.0)
	_check(is_equal_approx(left, 0.16) and smoke.visible and batch.visible_instance_count == 1, "复借没有清空旧的烟团")
	VfxPool.clear_active()
	_check(not smoke.visible and batch.visible_instance_count == 0, "清场仍有烟尘")


func _setup_range() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.21, 0.24, 0.27)
	ground.material_override = mat
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.4
	add_child(sun)
	_player = PLAYER.instantiate()
	_player.position = Vector3(0, 0, 3.45)
	add_child(_player)
	_player.set_physics_process(false)
	_check(_player.equip_weapon("bp_pistol", "mod_bullet_standard"), "未能装配手枪")
	_enemy = ENEMY.instantiate()
	add_child(_enemy)
	_enemy.configure_from_enemy_data(MonsterInjector.new().generate_explicit_enemy("melee_chaser", 1, 0))
	_enemy.position = Vector3(0, 0, -3.1)
	_enemy.rotation.y = PI
	_enemy.set_physics_process(false)
	_enemy.ensure_body_presentation()
	_enemy.max_hp = 2000
	_enemy.current_hp = 2000
	var camera := Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.7
	camera.position = Vector3(10, 15, 9)
	camera.look_at(Vector3(0, 0.65, 0))
	camera.current = true


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)
