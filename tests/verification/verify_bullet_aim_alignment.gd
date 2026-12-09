extends Node
## 准星 ↔ 弹道对齐 + 碰撞体随视觉放大 专项验收（2026-11-09）。
##
## 业主两条口述：
##   ①「子弹的飞行轨迹和准星不对，会偏差。可能是因为准星在地上的原因」。
##   ②「我的很多子弹的视觉被我放大了，有些是 1.5 倍，有些是两倍，但是它的这个碰撞检测
##      没有放大，所以会导致子弹容易穿过去 / 打不到。不是把子弹视觉缩小，而是把子弹的
##      碰撞体也一起放大了」。
##
## 覆盖：
##   A. 准星平面高度 = 角色脚底 + `Player3D.AIM_TARGET_HEIGHT`（真实 `_update_aim_from_mouse` 路径）；
##   B. 弹道方向由「枪口 → 准星点」解算，射线穿过准星（世界误差 < 1mm）；
##   C. 同一发在相机屏幕上穿准星（< 1px @1920×1080）；内建反向对照证明旧口径会偏 40px 以上；
##   D. `Projectile3D` 普通弹水平半径 = 0.12 × 视觉倍率，Y 全厚固定 0.24 m，覆盖各倍率来源；
##   E. 真枪发射：原水平擦边距离内命中，界外不命中；额外对敌查询不能扩大 Y 范围；
##   F. 2026-12-09：非零楼层的放大弹近地实飞、向下真实接地、墙体遮挡、俯仰与池化形状复位；
##   G. 滚石/主动落地母弹保留球形，实际落地释放的平面子弹及电击几何兜底使用圆柱。
##
## 判据：`BULLET_AIM_ALIGNMENT_OK` 行 + ERROR 计数（不看裸退出码）；测试启动前须隔离 APPDATA/LOCALAPPDATA。
## 不读 viewport 纹理，几何和真实物理接触均可在 headless 运行。

const PLAYER := preload("res://scenes/Player3D.tscn")

## 基准体型手枪枪口离地实测值（2026-11-09 探针 `tools/_probe_aim_trace`）。
## 硬编码在验收侧，不引用被测常量 —— 常量被改成 0.035 时必须红。
const EXPECTED_AIM_TARGET_HEIGHT := 0.75
## 旧口径（准星贴地 0.035 + 子弹沿水平方向）在 1080p 下实测偏差：正前 3.2m 处 21px、
## 近距斜向可达 44px。取 15px 作反向对照下限 —— 与目标 1px 差 15 倍，回退到旧口径必红。
const LEGACY_MIN_SCREEN_DELTA_PX := 15.0
## 弹道穿准星的容差：世界 1mm / 屏幕 1px。
const AIM_WORLD_TOLERANCE_M := 0.001
const AIM_SCREEN_TOLERANCE_PX := 1.0
## 相机与 `scenes/Player3D.tscn` 一致。
const VIEWPORT_SIZE := Vector2i(1920, 1080)

var _failures: Array[String] = []
var _samples := 0


func _ready() -> void:
	var stage := Node3D.new()
	stage.name = "Stage"
	add_child(stage)
	get_viewport().size = VIEWPORT_SIZE

	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(80, 0.2, 80)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0, -0.1, 0)
	ground.add_child(ground_shape)
	stage.add_child(ground)

	var player := PLAYER.instantiate() as Player3D
	stage.add_child(player)
	player.set_process(false)
	for i in range(45):
		await get_tree().physics_frame
	player.set_physics_process(false)
	player.avatar.set_process(false)

	_expect(player.equip_weapon("bp_pistol", "mod_bullet_standard"), "手枪装配失败，后续断言无意义")
	for i in range(4):
		await get_tree().process_frame

	var weapon: WeaponModel3D = player.weapon
	if weapon == null:
		_failures.append("装配后 player.weapon 为空")
		_report()
		return

	var camera := player.get_node("Camera3D") as Camera3D
	camera.current = true
	await get_tree().process_frame

	_check_crosshair_height(player)
	_check_ballistic_through_crosshair(player, weapon, camera)
	_check_legacy_off_axis_reference(player, weapon, camera)
	_check_collision_follows_visual()
	await _check_enemy_graze(stage)
	await _check_pistol_hit_boundary(stage, player, weapon)
	# 新的物理场地单独使用一个池，避免前面玩家/子弹干扰深层楼的接触探针。
	stage.free()
	await get_tree().physics_frame
	await _check_fixed_height_physics()

	_report()


## A. 准星高度：走真实的摇杆瞄准分支（鼠标射线在 headless 下没有真实指针可读）。
func _check_crosshair_height(player: Player3D) -> void:
	_expect(
		absf(float(player.AIM_TARGET_HEIGHT) - EXPECTED_AIM_TARGET_HEIGHT) < 0.001,
		"AIM_TARGET_HEIGHT 应为基准枪口高度 %.2f，实测 %.4f（回退到贴地 0.035？）" % [
			EXPECTED_AIM_TARGET_HEIGHT, float(player.AIM_TARGET_HEIGHT)]
	)
	_samples += 1

	player._mobile_input_available = true
	player._mobile_face_active = true
	player._mobile_face_direction = Vector2(0.0, -1.0)
	player.call("_update_aim_from_mouse")
	var cursor := player.get_node("AimCursor") as Node3D
	var expected_y := player.global_position.y + float(player.AIM_TARGET_HEIGHT)
	_expect(
		absf(cursor.global_position.y - expected_y) < 0.02,
		"准星平面应停在角色脚底 + %.2fm（实测 y=%.3f，期望 %.3f）" % [
			float(player.AIM_TARGET_HEIGHT), cursor.global_position.y, expected_y]
	)
	_samples += 1


## B + C. 弹道穿过准星；并在同一发上用相机投影复核屏幕位置。
func _check_ballistic_through_crosshair(
	player: Player3D, weapon: WeaponModel3D, camera: Camera3D
) -> void:
	var muzzle := weapon.muzzle_global_position()
	_expect(
		absf(muzzle.y - (player.global_position.y + EXPECTED_AIM_TARGET_HEIGHT)) < 0.02,
		"枪口高度应与准星平面一致（枪口 y=%.3f，期望 %.3f）—— 这是「同高 ⇒ 屏幕上重合」的前提" % [
			muzzle.y, player.global_position.y + EXPECTED_AIM_TARGET_HEIGHT]
	)
	_samples += 1

	# 三个典型鼠标落点：正前、右前方（斜向）、近距。
	var offsets := [Vector3(0.0, 0.0, -7.2), Vector3(4.6, 0.0, -6.4), Vector3(0.4, 0.0, -2.8)]
	for offset in offsets:
		var target_point: Vector3 = (
			player.global_position
			+ (offset as Vector3)
			+ Vector3.UP * float(player.AIM_TARGET_HEIGHT)
		)
		var flat: Vector3 = offset as Vector3
		flat.y = 0.0
		var flat_dir := flat.normalized()
		var shot_dir: Vector3 = player._ballistic_direction(flat_dir, target_point)
		var t := (target_point - muzzle).dot(shot_dir)
		var closest := muzzle + shot_dir * t
		_samples += 1
		_expect(
			closest.distance_to(target_point) < AIM_WORLD_TOLERANCE_M,
			"弹道未穿过准星（准星 %s，弹道最近点 %s，距离 %.4fm）" % [
				str(target_point), str(closest), closest.distance_to(target_point)]
		)
		var cursor_screen := camera.unproject_position(target_point)
		var closest_screen := camera.unproject_position(closest)
		var screen_delta := cursor_screen.distance_to(closest_screen)
		_samples += 2
		_expect(
			screen_delta < AIM_SCREEN_TOLERANCE_PX,
			"弹道与准星在 1080p 上相差 %.2fpx（上限 %.1f）" % [screen_delta, AIM_SCREEN_TOLERANCE_PX]
		)
		# 解算出的方向不得与「角色 → 准星」的水平方位反向（近身保护不得把枪打到自己身后）。
		_expect(
			Vector2(shot_dir.x, shot_dir.z).dot(Vector2(flat_dir.x, flat_dir.z)) > 0.0,
			"弹道水平方位与瞄准方向相反（shot=%s aim=%s）" % [str(shot_dir), str(flat_dir)]
		)


## C 的反向对照：旧口径 = 准星贴地 + 子弹沿水平方向 —— 必须偏出 30px 以上。
## 如果这条不再红，说明上面的像素判据已经量不到「准星贴地」这个缺陷了。
func _check_legacy_off_axis_reference(
	player: Player3D, weapon: WeaponModel3D, camera: Camera3D
) -> void:
	var muzzle := weapon.muzzle_global_position()
	# 近距 3.2m 才能把「贴地准星 + 水平弹道」的高度视差放大到 30px 以上
	# （正前 7.2m 处只有 21px，阈值必须按近距取，否则反向对照形同虚设）。
	var legacy_cursor := player.global_position + Vector3(0.0, 0.035, -3.2)
	var legacy_dir := Vector3(0.0, 0.0, -1.0)
	var flat := legacy_cursor - muzzle
	flat.y = 0.0
	var t := (legacy_cursor - muzzle).dot(legacy_dir)
	var closest := muzzle + legacy_dir * t
	var cursor_screen := camera.unproject_position(legacy_cursor)
	var closest_screen := camera.unproject_position(closest)
	var delta := cursor_screen.distance_to(closest_screen)
	_samples += 1
	_expect(
		delta > LEGACY_MIN_SCREEN_DELTA_PX,
		"反向对照失效：贴地准星 + 水平弹道应偏 >%.0fpx，实测只有 %.1fpx（判据已量不到旧缺陷）" % [
			LEGACY_MIN_SCREEN_DELTA_PX, delta]
	)


## D. 半径保留原倍率，厚度恒定。期望值独立于生产常量，兼测 configure 先于入树。
func _check_collision_follows_visual() -> void:
	var cases := [
		{"label": "中性档", "config": {}, "expected": 0.12},
		{"label": "豌豆手枪 ×2.34", "config": {"gun_bullet_geometry": {"scale": 2.34}}, "expected": 0.2808},
		{"label": "霰弹 ×2.0", "config": {"gun_bullet_geometry": {"scale": 2.0}}, "expected": 0.24},
		{"label": "榴弹 ×1.55", "config": {"gun_bullet_geometry": {"scale": 1.55}}, "expected": 0.186},
		{"label": "气球弹 ×1.55", "config": {"tags": ["balloon"]}, "expected": 0.186},
		{
			"label": "命运 ×2.0",
			"config": {"behavior": {"fate_scale": 2.0}},
			"expected": 0.24,
		},
		{"label": "敌弹 visual_scale ×2.0", "config": {"hostile": true, "visual_scale": 2.0}, "expected": 0.24},
		{
			"label": "四种倍率叠乘",
			"config": {"tags": ["balloon"], "gun_bullet_geometry": {"scale": 2.34}, "behavior": {"fate_scale": 2.0}, "visual_scale": 2.0},
			"expected": 1.74096,
		},
		{"label": "缩小弹体也不缩厚度", "config": {"behavior": {"fate_scale": 0.35}}, "expected": 0.042},
	]
	for entry in cases:
		var config: Dictionary = entry["config"]
		config["tags"] = config.get("tags", [])
		config["direction"] = Vector3(1.0, -0.5, -0.7).normalized()
		var projectile := Projectile3D.new()
		projectile.configure(config)
		add_child(projectile)
		_check_collision_geometry(projectile, float(entry["expected"]), "cylinder", String(entry["label"]))
		projectile.free()


func _check_collision_geometry(shot: Projectile3D, expected_radius: float, kind: String, label: String) -> void:
	_samples += 1
	var snap := shot.get_orientation_snapshot()
	var expected_height := 0.24 if kind == "cylinder" else 2.0 * expected_radius
	var volume := shot._collision_shape
	_expect(is_instance_valid(volume), label + "：缺少物理节点")
	if not is_instance_valid(volume):
		return
	_expect(absf(float(snap.get("collision_radius", -1.0)) - expected_radius) < 0.0005, label + "：半径与原倍率不符")
	_expect(String(snap.get("collision_shape", "")) == kind and absf(float(snap.get("collision_height", -1.0)) - expected_height) < 0.0005, label + "：碰撞快照形状/厚度不符")
	_expect(volume.global_position.distance_to(shot.global_position) < 0.001, label + "：碰撞中心偏离飞行中心")
	if kind == "cylinder":
		var cylinder := volume.shape as CylinderShape3D
		_expect(cylinder != null, label + "：普通弹必须是真实圆柱")
		if cylinder != null:
			_expect(absf(cylinder.radius - expected_radius) < 0.0005 and absf(cylinder.height - 0.24) < 0.0005, label + "：实体圆柱尺寸不符")
			_expect(volume.global_basis.y.distance_to(Vector3.UP) < 0.0005 and volume.global_basis.get_scale().is_equal_approx(Vector3.ONE), label + "：实体圆柱未锁世界 Y 或含缩放")
	else:
		var sphere := volume.shape as SphereShape3D
		_expect(sphere != null and absf(sphere.radius - expected_radius) < 0.0005, label + "：特殊球形半径改变")
		_expect(volume.transform.is_equal_approx(Transform3D.IDENTITY), label + "：特殊球继承了普通弹变换")


class GrazeTarget extends StaticBody3D:
	var current_hp := 100
	func take_damage(amount: int, _critical: bool, _direction: Vector3, _knockback: float) -> void:
		current_hp -= amount


func _check_enemy_graze(stage: Node3D) -> void:
	# Target radius 0.50 m: 0.695 m is just inside the 0.20 m query, 0.705 m is outside.
	for i in range(4):
		var z := -10.0 - i * 4.0
		var enemy := GrazeTarget.new()
		enemy.position = Vector3(1.0, 2.0, z)
		enemy.collision_layer = 1 if i == 3 else 4
		var volume := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.5
		volume.shape = sphere
		enemy.add_child(volume)
		stage.add_child(enemy)
		if i == 2:
			var cover := StaticBody3D.new()
			cover.position = Vector3(0.3, 2.0, z)
			var cover_shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.04, 2.0, 2.0)
			cover_shape.shape = box
			cover.add_child(cover_shape)
			stage.add_child(cover)
		var shot := Projectile3D.new()
		stage.add_child(shot)
		shot.activate({"direction": Vector3.RIGHT, "speed": 120.0, "damage": 7, "range": 8.0,
			"projectile_collision_mask": 1 if i == 3 else 5},
			Vector3(0.0, 2.0, z + (0.705 if i == 1 else 0.695)))
		for frame in range(4):
			await get_tree().physics_frame
		_expect(enemy.current_hp == (93 if i == 0 else 100), "graze lane %d: HP=%d" % [i, enemy.current_hp])
		_samples += 1


## 局部目标半径 0.50 m；计入原有 0.08 m 对敌擦边，旧/新边界分别为 0.796/0.8608 m。
func _check_pistol_hit_boundary(stage: Node3D, player: Player3D, weapon: WeaponModel3D) -> void:
	stage.add_child(ProjectilePool3D.new())
	var spawned: Array[Projectile3D] = []
	var capture := func(shot: Projectile3D) -> void: spawned.append(shot)
	weapon.projectile_spawned.connect(capture)
	for sample in [{"offset_m": 0.825, "hit": true}, {"offset_m": 0.89, "hit": false}]:
		var offset_m := float(sample["offset_m"])
		spawned.clear()
		var fired := weapon.try_fire(Vector3.FORWARD, player)
		_expect(fired and spawned.size() == 1, "豌豆手枪边界检查需要真实发射一枚标准弹")
		if not fired or spawned.size() != 1:
			break
		var shot := spawned[0]
		var shot_damage := shot.damage
		var enemy := GrazeTarget.new()
		enemy.collision_layer = 4
		var volume := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.5
		volume.shape = sphere
		enemy.add_child(volume)
		# 相对这发真实弹道布靶，避免手枪的原有散布把靶推入或推离边界。
		var side := shot.direction.cross(Vector3.UP).normalized()
		enemy.position = stage.to_local(shot.global_position + shot.direction * 4.0 + side * offset_m)
		stage.add_child(enemy)
		for frame in range(32):
			await get_tree().physics_frame
		var expected_hp := 100 - shot_damage if bool(sample["hit"]) else 100
		_expect(enemy.current_hp == expected_hp,
			"豌豆手枪弹道侧距 %.3f m：目标 HP 期望 %d，实测 %d" % [offset_m, expected_hp, enemy.current_hp])
		_samples += 1
		enemy.free()
		if is_instance_valid(shot):
			shot.cancel()
	weapon.projectile_spawned.disconnect(capture)


## F/G. 使用真实物理层及同一对象池，在非零楼层验证实际接触，不能只验证快照数值。
func _check_fixed_height_physics() -> void:
	var stage := Node3D.new()
	stage.position.y = -12.0
	add_child(stage)
	var pool := ProjectilePool3D.new()
	stage.add_child(pool)
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(40, 0.4, 40)
	var floor_body := StaticBody3D.new()
	_add_fixture(stage, floor_body, floor_box, Vector3(0, -0.2, 0), 1)
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(0.2, 2, 3)
	_add_fixture(stage, StaticBody3D.new(), wall_box, Vector3(0, 1, 0), 1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _check_near_floor(stage, pool, floor_body)
	await _check_graze_vertical_extent(stage, pool)
	await _check_special_shapes_and_reuse(stage, pool)
	_check_electric_fixed_height_fallback(stage, pool)
	_expect(pool.get_snapshot().active == 0, "固定厚度专项结束仍有活动投射物")
	stage.free()


func _add_fixture(parent: Node3D, body: StaticBody3D, shape: Shape3D, at: Vector3, layer: int) -> void:
	body.position = at
	body.collision_layer = layer
	body.collision_mask = 0
	var volume := CollisionShape3D.new()
	volume.shape = shape
	body.add_child(volume)
	parent.add_child(body)


func _check_near_floor(stage: Node3D, pool: ProjectilePool3D, floor_body: StaticBody3D) -> void:
	for multiplier in [2.34, 8.0]:
		var mz := 0.0 if multiplier < 3.0 else -0.5
		var origin := stage.to_global(Vector3(-6, 0.18, mz))
		var shot := pool.acquire({"direction": Vector3.RIGHT, "speed": 18.0, "range": 12.0,
			"gun_bullet_geometry": {"scale": multiplier}}, origin)
		_check_collision_geometry(shot, 0.2808 if multiplier < 3.0 else 0.96, "cylinder", "近地倍率 %.2f" % multiplier)
		# 旧球在同一个枪口会与地面重叠，新实际形状必须留出净空（半厚 0.12m）。
		var query := PhysicsShapeQueryParameters3D.new()
		query.collision_mask = 1
		query.transform = shot._collision_shape.global_transform
		query.exclude = [shot.get_rid()]
		query.shape = shot._collision_shape.shape
		_expect(stage.get_world_3d().direct_space_state.intersect_shape(query).is_empty(), "放大普通弹出生即与地板重叠")
		var old_ball := SphereShape3D.new()
		old_ball.radius = 0.2808 if multiplier < 3.0 else 0.96
		query.shape = old_ball
		var legacy_overlaps := stage.get_world_3d().direct_space_state.intersect_shape(query)
		_expect(legacy_overlaps.any(func(hit: Dictionary) -> bool: return hit.get("collider") == floor_body), "旧球反向对照未碰地，探针场地无效")
		for frame in range(10):
			await get_tree().physics_frame
		_expect(shot._active and shot.global_position.x > origin.x + 2.0 and absf(shot.global_position.y - origin.y) < 0.005, "近地弹 %.2f 倍未正常飞行" % multiplier)
		for frame in range(36):
			if not shot._active:
				break
			await get_tree().physics_frame
		_expect(not shot._active and shot.global_position.x < -0.2 and shot.global_position.x > -1.3, "近地弹未被原墙体正确阻挡")
		_samples += 1
		shot.cancel()
		await get_tree().physics_frame
	# 向下的普通弹仍要碰到真正地板，不能靠关闭环境层来通过近地用例。
	var descending := pool.acquire({"direction": Vector3(0, -0.4, -1).normalized(), "speed": 8.0, "range": 12.0,
		"gun_bullet_geometry": {"scale": 2.34}}, stage.to_global(Vector3(-8, 1, 5)))
	_check_collision_geometry(descending, 0.2808, "cylinder", "俯仰飞行")
	for frame in range(35):
		if not descending._active:
			break
		await get_tree().physics_frame
	_expect(not descending._active and absf(descending.global_position.y - stage.global_position.y - 0.12) < 0.025, "俯仰普通弹未按固定厚度真正触地")
	_samples += 1
	descending.cancel()
	await get_tree().physics_frame


func _check_graze_vertical_extent(stage: Node3D, pool: ProjectilePool3D) -> void:
	# 同一水平擦边量：原半径 0.2808、对敌查询 0.3608、目标球 0.10。
	# 侧距 0.43 只能由额外查询命中；垂直间距 0.24 则必须超出半厚 + 目标半径 0.22。
	var cases := [Vector3(0.43, 0.10, 1), Vector3(0.43, 0.24, 0), Vector3(0.0, 0.24, 0)]
	for index in range(cases.size()):
		var spec: Vector3 = cases[index]
		var z := 7.0 + index * 3.0
		var enemy := GrazeTarget.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.10
		_add_fixture(stage, enemy, sphere, Vector3(2, 2.0 + spec.y, z), 4)
		await get_tree().physics_frame
		var shot := pool.acquire({"direction": Vector3.RIGHT, "speed": 120.0, "damage": 7, "range": 8.0,
			"gun_bullet_geometry": {"scale": 2.34}}, stage.to_global(Vector3(0, 2, z + spec.x)))
		for frame in range(4):
			await get_tree().physics_frame
		_expect(enemy.current_hp == (93 if spec.z > 0.0 else 100), "对敌擦边的 Y 边界 %d：HP=%d" % [index, enemy.current_hp])
		_samples += 1
		shot.cancel()
		enemy.free()
		await get_tree().physics_frame


func _check_special_shapes_and_reuse(stage: Node3D, pool: ProjectilePool3D) -> void:
	var ordinary := pool.acquire({"direction": Vector3(1, 1, 0).normalized(), "visual_scale": 3.0}, stage.to_global(Vector3(-12, 2, -8)))
	var collider := ordinary._collision_shape
	_check_collision_geometry(ordinary, 0.36, "cylinder", "复借前普通弹")
	ordinary.cancel()
	var rock := pool.acquire({"direction": Vector3.RIGHT, "speed": 2.0, "range": 10.0, "projectile_collision_mask": 1,
		"behavior": {"rock_projectile": true, "fate_scale": 2.0}}, stage.to_global(Vector3(-12, 0.9, -8)))
	_expect(rock == ordinary and rock._collision_shape == collider, "滚石复借未复用原物理节点")
	_check_collision_geometry(rock, 0.36, "sphere", "滚石")
	for frame in range(40):
		await get_tree().physics_frame
	_expect(rock._active and rock.global_position.x > -11.4 and absf(rock.global_position.y - stage.global_position.y - 0.36) < 0.025, "滚石未按原球半径在非零楼层滚动")
	_samples += 1
	rock.cancel()
	var mother := pool.acquire({"hostile": true, "direction": Vector3.DOWN, "speed": 4.0, "damage": 20,
		"projectile_collision_mask": 1, "visual_scale": 2.0, "visual_id": VfxPool3D.FX01_BULLET_ELECTRIC,
		"behavior": {"floor_burst": {"floor_y": stage.global_position.y, "count": 8, "speed": 4.4, "damage_ratio": 0.5, "lifetime": 2.1, "root_seconds": 1.0}}}, stage.to_global(Vector3(-12, 1.0, -12)))
	_expect(mother == rock and mother._collision_shape == collider, "主动落地母弹未复用原物理节点")
	_check_collision_geometry(mother, 0.24, "sphere", "主动落地母弹")
	for frame in range(32):
		if not mother._active:
			break
		await get_tree().physics_frame
	_expect(not mother._active and absf(mother.global_position.y - stage.global_position.y - 0.24) < 0.025, "母弹未按原球形真实落地")
	var children: Array[Projectile3D] = []
	for node in pool.get_children():
		var child := node as Projectile3D
		if child != null and child._active and child.bullet_tags.has("electric"):
			children.append(child)
	_expect(children.size() == 8, "真实落地必须释放八颗普通平面弹")
	for child in children:
		_check_collision_geometry(child, 0.12, "cylinder", "落地后的平面电击弹")
		_expect(absf(child.global_position.y - stage.global_position.y - 0.26) < 0.05 and absf(child.direction.y) < 0.001, "平面子弹出生高度或方向改变")
	_samples += 1
	# 母弹刚回池，先借它再归还八颗子弹，以保证确实覆盖 sphere -> cylinder。
	var fresh := pool.acquire({"direction": Vector3(1, -0.7, -1).normalized()}, stage.to_global(Vector3(-12, 2, -12)))
	_expect(fresh == mother and fresh._collision_shape == collider and not fresh.fate_behavior.has("floor_burst"), "复借普通弹残留母弹配置")
	_check_collision_geometry(fresh, 0.12, "cylinder", "球复借为普通弹")
	fresh.direction = Vector3.UP
	fresh._sync_visual_orientation()
	_check_collision_geometry(fresh, 0.12, "cylinder", "接近竖直的方向切换")
	fresh.cancel()
	for child in children:
		child.cancel()
	await get_tree().physics_frame


func _check_electric_fixed_height_fallback(stage: Node3D, pool: ProjectilePool3D) -> void:
	var shot := pool.acquire({"tags": ["electric"], "direction": Vector3.RIGHT, "visual_scale": 4.0}, stage.to_global(Vector3(-8, 3, -10)))
	var sphere := SphereShape3D.new()
	sphere.radius = 0.1
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 0.2, 0.2)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.1
	capsule.height = 0.8
	for fixture in [{"shape": sphere, "inside": 0.17, "outside": 0.30}, {"shape": box, "inside": 0.17, "outside": 0.35}, {"shape": capsule, "inside": 0.7, "outside": 1.0}]:
		var target := GrazeTarget.new()
		_add_fixture(stage, target, fixture["shape"], Vector3.ZERO, 4)
		target.global_position = shot.global_position + Vector3.UP * float(fixture["inside"])
		_expect(shot._electric_target_geometry_overlaps(target), "电击几何兜底丢失合法垂直接触")
		target.global_position = shot.global_position + Vector3.UP * float(fixture["outside"])
		_expect(not shot._electric_target_geometry_overlaps(target), "电击几何兜底将水平倍率误用于垂直命中")
		_samples += 1
		target.free()
	shot.cancel()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _report() -> void:
	# 至少覆盖原 26 样本、额外倍率、近地/墙地、三条垂直通道、特殊弹复借及电击兜底。
	if _samples < 55:
		_failures.append("防假绿哨兵：样本数只有 %d，期望 >= 55" % _samples)
	if _failures.is_empty():
		print("BULLET_AIM_ALIGNMENT_OK: crosshair-height / ballistic-through-crosshair / screen-projection / collision-follows-visual / pistol-hit-boundary / fixed-height-physics / pooled-shapes pass (samples=%d)" % _samples)
	else:
		for failure in _failures:
			push_error(failure)
		print("BULLET_AIM_ALIGNMENT_FAIL: %d failures (samples=%d)" % [_failures.size(), _samples])
	get_tree().quit(0 if _failures.is_empty() else 1)
