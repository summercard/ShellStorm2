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
var _saw_entry := false
var _peak_live := -1
var _reload_starts := 0
var _yaw_samples: Array[float] = []


func _ready() -> void:
	seed(20261221)
	add_child(_pool)
	await get_tree().physics_frame
	_check_prefabs()
	_check_saved_pistol()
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
	_player.weapon.projectile_spawned.connect(_record_angle)
	_player.weapon.reload_started.connect(func(_duration: float) -> void: _reload_starts += 1)
	_player.combat_enabled = true
	# 无头走按键，独立渲染窗口走同一输入函数的按住信号，避免窗口失焦清掉鼠标按键。
	if DisplayServer.get_name() == "headless":
		Input.action_press("shoot")
	else:
		_player._mobile_input_available = true
		_player._on_mobile_shoot_pressed()
	_tick = 0
	while _tick < 315:
		if _out.is_empty():
			await get_tree().physics_frame
		else:
			await RenderingServer.frame_post_draw
			var err := get_viewport().get_texture().get_image().save_png(_out.path_join("shot_%03d.png" % _tick))
			_check(err == OK, "写出渲染帧失败")
	_check(_shots.size() == 30 and _reload_starts == 1 and _player.weapon.current_ammo == 30, "4 秒连射的发数、打空换弹或自动装满不符：%s / 换弹 %d / 余弹 %d" % [_shots, _reload_starts, _player.weapon.current_ammo])
	_check(not _player.weapon.is_reloading(), "4 秒结束时 0.8 s 换弹尚未完成")
	for i in _shots.size():
		_check(_shots[i] == i * 8, "射击间隔不是 8 个 60 Hz 物理步（2/15 s）：%s" % [_shots])
	_check(absf(float(_shots[-1] - _shots[0]) / 60.0 - 29.0 * 2.0 / 15.0) < 0.0001, "30 发连射的总时长不符")
	_check(_saw_entry, "实射没有入弹反馈")
	_check(_saw_impact and _enemy.current_hp < _enemy.max_hp, "标准弹实射没有触发手枪命中")
	_check(_yaw_samples.size() == 30, "标准弹数量不符")
	if _yaw_samples.size() == 30:
		_check(is_zero_approx(_yaw_samples[0]), "首发偏离准星")
		_check(absf(_yaw_samples[1]) <= 0.01501 and absf(_yaw_samples[2]) <= 0.02251, "连射初段散布过大")
		_check(_yaw_samples.min() < -0.005 and _yaw_samples.max() > 0.005, "连射没有双侧偏移")
		_check(maxf(-_yaw_samples.min(), _yaw_samples.max()) > 0.015, "持续连射未打开散布")
	_check(_player.weapon._pistol_burst_index == 0, "停火后没有恢复首发准度")
	if DisplayServer.get_name() != "headless":
		_check(_peak_live >= 3 and _peak_live <= 9, "烟迹数量超出单粒预算")
	_check(VfxPool.active_count(SMOKE) == 0 and VfxPool.active_count(HIT) == 0, "停火后未完全散去")
	_check(VfxPool.active_count(VfxPool3D.FX01_MUZZLE_FLASH) == 0, "停火后枪口仍亮")
	for msg in _failures:
		push_error(msg)
	print("PISTOL_BURST_%s: shots=%s, peak_trails=%d, hits=%s, yaw_rad=%s" % ["OK" if _failures.is_empty() else "FAIL", _shots, _peak_live, _saw_impact, _yaw_samples])
	get_tree().quit(0 if _failures.is_empty() else 1)


func _record_angle(shot: Projectile3D) -> void:
	_shots.append(_tick)
	_check(is_equal_approx(shot.speed, 22.5), "实际发射速度不为 22.5 m/s")
	var yaw := Vector3.FORWARD.signed_angle_to(shot.direction, Vector3.UP)
	_check(absf(yaw) <= 0.03001 and is_zero_approx(shot.direction.y), "弹道超出轻微水平偏转范围")
	_yaw_samples.append(yaw)


func _physics_process(delta: float) -> void:
	if _tick < 0:
		return
	_player._tick_action_overlays(delta)
	if _tick == 21:
		var actual := -_player.weapon.get_muzzle_socket().global_basis.z.normalized()
		_check(actual.dot(Vector3.FORWARD) > 0.99, "实射枪口偏离目标")
	if _tick < 240:
		_player.aim_cursor.global_position = _player.weapon.muzzle_global_position() + Vector3.FORWARD * 6.0
		_player._update_combat_input()
	elif _tick == 240:
		if DisplayServer.get_name() == "headless":
			Input.action_release("shoot")
		else:
			_player._on_mobile_shoot_released()
	for effect in VfxPool._active[HIT]:
		var spray := effect.get_node("ZombieSpray") as MeshInstance3D
		_check(not effect.get_node("PistolBurst").visible and not effect.get_node("Cube0").visible and not effect.get_node("Streak0").visible, "僵尸实射出现正面火花")
		var entry := effect.get_node("ZombieEntry") as MeshInstance3D
		if entry.visible:
			_saw_entry = true
			_check(spray.visible and entry.global_position.z > _enemy.global_position.z and entry.global_basis.x.normalized().dot(Vector3.BACK) > 0.99, "入弹点或血滴朝向不符")
		if spray.visible:
			_check(spray.global_position.z < _enemy.global_position.z and spray.global_basis.x.normalized().dot(Vector3.FORWARD) > 0.99, "实射未从僵尸背侧喷出")
			_saw_impact = true
	for effect in VfxPool._active[VfxPool3D.FX01_MUZZLE_FLASH]:
		_check(is_equal_approx(effect.lifetime, 0.3), "提速后实际枪口闪寿命被截短：%.3f" % effect.lifetime)
	for effect in VfxPool._active[SMOKE]:
		var batch := effect.get_node("Clouds") as MultiMeshInstance3D
		_check(batch.multimesh.visible_instance_count <= _shots.size(), "一发子弹生成了多个烟团")
		# visible_instance_count is the high-water mark of the ring, not the number still alive.
		if DisplayServer.get_name() != "headless":
			var live := 0
			var clock := float(batch.get_instance_shader_parameter(&"clock"))
			for index in batch.multimesh.visible_instance_count:
				if clock - batch.multimesh.get_instance_custom_data(index).r < 1.0:
					live += 1
			_peak_live = maxi(_peak_live, live)
	_tick += 1


func _check_saved_pistol() -> void:
	var original := BlueprintRegistry.build_weapon_tree("bp_pistol", "mod_bullet_standard")
	var saved := WeaponInstance.new()
	saved.capture_runtime_tree(original)
	original.free()
	saved.current_ammo = 7
	var base: Dictionary = saved.assembly_snapshot["base_stats"]
	# 旧快照由外部口径写定：已知默认组合带默认的 32 发、192 备弹才一起迁移。
	base["magazine_size"] = 32
	base["reserve_ammo"] = 192
	saved.reserve_ammo = 192
	for old in [Vector2(20, 60), Vector2(10, 30), Vector2(4.6, 15), Vector2(5, 15), Vector2(7, 42)]:
		base["fire_rate"] = old.x
		base["bullet_speed"] = old.y / 23.0
		var restored := saved.build_runtime_tree()
		var stats := restored.get_computed_stats()
		var expected: Vector2 = old if old.x == 7.0 else Vector2(7.5, 22.5)
		_check(Vector2(float(stats.fire_rate), float(stats.bullet_speed) * 23.0).is_equal_approx(expected), "旧枪默认值未更新或误改手调参数")
		if old.x != 7.0:
			_check(restored.magazine_size == 30 and restored.reserve_ammo_max == 180 and restored.reserve_ammo == 180, "默认组合的弹匣或备弹未迁移到 30/180")
		if old.x == 7.0:
			_check(restored.magazine_size == 32 and restored.reserve_ammo_max == 192, "手调射速/弹速不应误改旧弹匣容量或备弹")
		_check(restored.current_ammo == 7 and int(stats.bullet_damage) == 8, "旧枪剩余弹量或标准弹挂载变化")
		restored.free()
	# 32 发打剩 31 发可无伤迁移到 30，绝不溢出；上一版 32 发满匣则保留满弹，不自动白送弹药。
	base["fire_rate"] = 5.0
	base["bullet_speed"] = 15.0 / 23.0
	saved.current_ammo = 32
	var full_restored := saved.build_runtime_tree()
	_check(full_restored.current_ammo == 30 and full_restored.magazine_size == 30, "旧 32 发满匣迁移后不是满 30")
	full_restored.free()
	saved.current_ammo = 31
	base["reserve_ammo"] = 192
	saved.reserve_ammo = 192
	var over_restored := saved.build_runtime_tree()
	_check(over_restored.current_ammo == 30 and over_restored.magazine_size == 30, "旧 31 发剩余量迁移后溢出或误改")
	over_restored.free()
	saved.current_ammo = 7
	# 真正手调的弹匣/备弹原样保留（即使射速/弹速恰是已发布默认值）。
	base["magazine_size"] = 33
	base["reserve_ammo"] = 198
	saved.reserve_ammo = 198
	var custom_restored := saved.build_runtime_tree()
	_check(custom_restored.magazine_size == 33 and custom_restored.reserve_ammo_max == 198 and custom_restored.reserve_ammo == 198, "手调弹匣/备弹被默认迁移覆盖")
	custom_restored.free()
	base["magazine_size"] = 32
	base["reserve_ammo"] = 192
	saved.reserve_ammo = 192
	# 手调配件仍叠加在 30 发基座上，不重建整枪。
	var custom_loadout := WeaponInstance.new()
	var custom_tree := BlueprintRegistry.build_weapon_tree("bp_pistol", "mod_bullet_standard")
	custom_loadout.capture_runtime_tree(custom_tree)
	custom_tree.free()
	custom_loadout.assembly_snapshot["base_stats"]["fire_rate"] = 5.0
	custom_loadout.assembly_snapshot["base_stats"]["bullet_speed"] = 15.0 / 23.0
	custom_loadout.assembly_snapshot["base_stats"]["magazine_size"] = 32
	custom_loadout.assembly_snapshot["base_stats"]["reserve_ammo"] = 192
	var attachment_root := WeaponInstance._deserialize_node(custom_loadout.assembly_snapshot)
	var big_mag := BlueprintRegistry.create_assembly_node("attach_big_mag")
	_check(big_mag != null and attachment_root != null and attachment_root.mount(AssemblyNode.SlotType.MAGAZINE, big_mag), "测试无法挂载肉质弹匣配件")
	if big_mag != null and big_mag.parent_node == null:
		big_mag.free()
	if attachment_root != null:
		custom_loadout.assembly_snapshot = WeaponInstance._serialize_node(attachment_root)
		WeaponInstance._free_assembly_subtree(attachment_root)
	var equipped := custom_loadout.build_runtime_tree()
	_check(equipped.magazine_size == 30 + 15 and equipped.get_root().slots.get(AssemblyNode.SlotType.MAGAZINE) != null, "迁移后大弹匣配件的 +15 发或挂载丢失")
	equipped.free()


func _check_prefabs() -> void:
	var versions := {VfxPool3D.FX01_MUZZLE_FLASH: "v004", HIT: "v006", SMOKE: "v002"}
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
	var config := {"direction": Vector3.RIGHT, "speed": 22.5, "range": 15.0, "hostile": false,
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
	_check(not smoke.has_follow_target() and batch.visible_instance_count == 1, "前 0.25 m 只能有一枚拉伸粒子")
	_check(clouds.global_position.is_equal_approx(start), "烟迹根节点未锚在发射位置")
	_check_trail(clouds, 0, start, start + Vector3.RIGHT * 0.375)
	for i in 115:
		if shot._active:
			shot._physics_process(1.0 / 60.0)
	var end := start + 15.0 * Vector3.RIGHT
	_check(not shot._active and shot.global_position.is_equal_approx(end), "末米未完成扫掠")
	_check(batch.visible_instance_count == 1, "完整弹道应只占一枚粒子")
	_check_trail(clouds, 0, start, start + Vector3.RIGHT * 6.0)
	var reused := _pool.acquire({"direction": Vector3.BACK, "hostile": true, "visual_id": "mod_bullet_standard"}, Vector3.ONE)
	reused._physics_process(1.0 / 60.0)
	_check(shot == reused and batch.visible_instance_count == 1, "敌弹复借时错误留烟")
	reused.cancel()
	var next_start := start + Vector3.BACK
	var next := _pool.acquire(config, next_start)
	next._physics_process(1.0 / 60.0)
	_check(shot == next and batch.visible_instance_count == 2, "复借未分配独立的烟迹")
	next.cancel()
	smoke._process(0.36)
	_check(smoke.visible and clouds.global_position.is_equal_approx(start), "烟迹跟随子弹或过早消失")
	_check_trail(clouds, 0, start, start + Vector3.RIGHT * 6.0)
	_check_trail(clouds, 1, next_start, next_start + Vector3.RIGHT * 0.375)
	smoke._process(0.32)
	_check(not smoke.visible and batch.visible_instance_count == 0, "烟迹超时或未清空")
	var trail := VfxPool.leave_pistol_smoke(start, start + Vector3.FORWARD * 0.2, 22.5, -1)
	_check(trail >= 0 and smoke.visible and batch.visible_instance_count == 1, "复借没有清空旧烟迹")
	_check_trail(clouds, 0, start, start + Vector3.FORWARD * 0.2)
	VfxPool.clear_active()
	_check(not smoke.visible and batch.visible_instance_count == 0, "清场仍有烟尘")


func _check_trail(clouds: MultiMeshInstance3D, index: int, start: Vector3, end: Vector3) -> void:
	# Dummy renderer has no MultiMesh buffer readback. Both real renderers check the endpoints.
	if DisplayServer.get_name() == "headless":
		return
	var world := clouds.global_transform * clouds.multimesh.get_instance_transform(index)
	_check((world.origin - world.basis.x * 0.5).distance_to(start) < 0.001, "烟迹起点随弹移动")
	_check((world.origin + world.basis.x * 0.5).distance_to(end) < 0.001, "烟迹终点不是实际弹位")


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
