extends Node
## 准星 / 敌方子弹「面向相机公告板」专项验收（2026-11-09）。
##
## 主人两条口述：
##   ①「准星重新设计，设计成准星的图标，一直面对摄像机的公告板」。
##   ②「敌方子弹也一样」。
##
## 覆盖：
##   A. 准星场景契约：`AimCursor` 只有一个 `Icon` 面片（旧 Torus/点已移除），
##      材质是本项目的 SDF shader，而不是 `BaseMaterial3D` 的 billboard（只绕 Y 轴会压扁）。
##   B. 准星朝向：基向量 = 相机基（余弦 1.0），摇杆与鼠标两条路径一致。
##   C. 准星尺寸：恒定屏幕占比 —— 两个差距很大的瞄准距离下，屏幕像素数必须一样。
##   D. 默认的敌弹、八弹种、电弧弹和玩家弹：均检查面片、朝向、短轴和原球形判定。
##   E. 椭圆长轴对准实际屏幕轨迹，覆盖转向、复借、透视离轴和直冲镜头回圆。
##
## 判据：`CROSSHAIR_BILLBOARD_OK` 行 + ERROR 计数（不看裸退出码）。
## 默认可无头运行；仅在设置 SHELLSTORM_BULLET_CAPTURE 时另取真渲染样片。

const PLAYER := preload("res://scenes/Player3D.tscn")
const CROSSHAIR_SHADER_PATH := "res://assets/art/ui/crosshair/crosshair_icon.gdshader"
const ENEMY_ICON_SHADER_PATH := "res://assets/art/vfx/combat_3d/enemy_bullet_icon.gdshader"

## 准星屏幕占比的期望值（硬编码，不引用被测常量 —— 否则常量改坏时断言永远绿）。
## 6.2% 是**面片**占屏高的比例；图标墨迹只铺到 0.355 UV，可见直径约为它的 71%。
const EXPECTED_SCREEN_RATIO := 0.062
const SCREEN_RATIO_TOLERANCE := 0.012
## 朝向余弦门槛：1.0 = 面片平行于近平面。
const ALIGN_TOLERANCE := 0.002
## 普通弹基准水平半径（独立于面片倍率，Y 厚度固定）。
const HIT_RADIUS_M := 0.12
## 相对上版：默认 70%，步枪 80%（不叠乘）；独立期望值。
const EXPECTED_ICON_SCALE := 0.3675
const EXPECTED_PISTOL_SCALE := 0.40425  # 面片额外倍率不动；实际短径随弹体档位放大 30%。
const EXPECTED_RIFLE_SCALE := 0.462
## 玩家子弹的面片长短轴比（2026-12-04 主人：「帮我改成圆形的试试」⇒ 恒 1.0）。
## 旧口径是 3.0（沿屏幕弹道拉成梭形），改圆形后长轴与短轴相等，**且不再随视角漂移**。
const EXPECTED_PLAYER_ASPECT := 1.0
## 敌方子弹仍是老形态：沿屏幕弹道最多拉长 3 倍。留这条是为了证明「拉伸代码还在、
## 只是玩家不走」—— 否则删掉拉伸实现也能让玩家那几条断言变绿。
const EXPECTED_ENEMY_ASPECT := 3.0

var _failures: Array[String] = []
var _samples := 0
var _ellipse_probe_completed := false


func _ready() -> void:
	get_viewport().size = Vector2i(1920, 1080)
	var stage := Node3D.new()
	stage.name = "Stage"
	add_child(stage)

	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(90, 0.2, 90)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0, -0.1, 0)
	ground.add_child(ground_shape)
	stage.add_child(ground)

	var player := PLAYER.instantiate() as Player3D
	stage.add_child(player)
	player.set_process(false)
	for i in range(40):
		await get_tree().physics_frame
	player.set_physics_process(false)
	player.avatar.set_process(false)
	player.equip_weapon("bp_pistol", "mod_bullet_standard")
	var camera := player.get_node("Camera3D") as Camera3D
	camera.current = true
	await get_tree().process_frame

	_check_crosshair_scene(player)
	await _check_crosshair_facing(player, camera)
	_check_crosshair_screen_ratio(player, camera)
	await _check_enemy_bullet_billboard(player, stage)
	await _check_bullet_routes(player, stage)
	await _check_flight_shape(stage)
	var capture := OS.get_environment("SHELLSTORM_BULLET_CAPTURE")
	if not capture.is_empty():
		await _capture_flight_ellipse(stage, capture)
	_report()


## A. 场景契约：旧 Torus + 圆点必须被移除，不能「加一个图标但不删旧的」。
func _check_crosshair_scene(player: Player3D) -> void:
	var cursor := player.get_node_or_null("AimCursor") as Node3D
	_expect(cursor != null, "Player3D 缺少 AimCursor 节点")
	if cursor == null:
		return
	_samples += 1
	var names: Array[String] = []
	for child in cursor.get_children():
		names.append(String(child.name))
	_expect(
		names == ["Icon"],
		"准星应只有 Icon 一个子节点（旧 Ring/Dot 未删？），实测 %s" % str(names)
	)
	var icon := cursor.get_node_or_null("Icon") as MeshInstance3D
	_expect(icon != null, "准星缺少 Icon 面片")
	if icon == null:
		return
	_samples += 1
	_expect(icon.mesh is QuadMesh, "准星图标必须是 QuadMesh 面片，实测 %s" % (
		icon.mesh.get_class() if icon.mesh != null else "null"
	))
	var material := icon.material_override as ShaderMaterial
	_expect(material != null, "准星图标必须用 ShaderMaterial（SDF 抗锯齿），实测 %s" % (
		icon.material_override.get_class() if icon.material_override != null else "null"
	))
	if material == null:
		return
	_samples += 1
	_expect(
		material.shader != null and material.shader.resource_path == CROSSHAIR_SHADER_PATH,
		"准星图标应引用 %s，实测 %s" % [
			CROSSHAIR_SHADER_PATH,
			material.shader.resource_path if material.shader != null else "null",
		]
	)
	# 反面：材质不能是 StandardMaterial3D 的 billboard —— 那条路径只绕 Y 轴。
	_expect(
		not (icon.material_override is StandardMaterial3D),
		"准星不得回退到 StandardMaterial3D.billboard（只绕 Y 轴，俯视会压扁成椭圆）"
	)


## B. 朝向：摇杆路径与鼠标路径都必须把基向量设成相机基。
func _check_crosshair_facing(player: Player3D, camera: Camera3D) -> void:
	var cursor := player.get_node("AimCursor") as Node3D
	player._mobile_input_available = true
	player._mobile_face_active = true
	player._mobile_face_direction = Vector2(0.0, -1.0)
	player.call("_update_aim_from_mouse")
	await get_tree().process_frame
	_samples += 1
	var stick_align := cursor.global_transform.basis.z.normalized().dot(
		camera.global_transform.basis.z.normalized()
	)
	_expect(
		stick_align > 1.0 - ALIGN_TOLERANCE,
		"摇杆路径准星未正对相机（法线与光轴余弦 %.4f，期望 1.0）" % stick_align
	)

	# 鼠标路径：直接摆一个点再校朝向，绕开 headless 下没有真实指针的限制。
	_samples += 1
	player._mobile_face_active = false
	player.call("_place_aim_cursor", player.global_position + Vector3(1.5, 0.75, -4.0))
	await get_tree().process_frame
	var mouse_align := cursor.global_transform.basis.z.normalized().dot(
		camera.global_transform.basis.z.normalized()
	)
	_expect(
		mouse_align > 1.0 - ALIGN_TOLERANCE,
		"鼠标路径准星未正对相机（余弦 %.4f，期望 1.0）" % mouse_align
	)

	# 反面：如果朝向被写成「绕 Y 轴转」，俯视下俯仰分量会丢，余弦会掉到 0.7 量级。
	_expect(
		absf(cursor.global_transform.basis.z.normalized().y - camera.global_transform.basis.z.normalized().y) < 0.001,
		"准星基向量丢了俯仰分量（Y-billboard 的典型症状）"
	)


## C. 恒定屏幕占比：近距离与远距离的屏幕像素数必须相同（±容差）。
func _check_crosshair_screen_ratio(player: Player3D, camera: Camera3D) -> void:
	var near_pos := player.global_position + Vector3(0.0, 0.75, -2.0)
	var far_pos := player.global_position + Vector3(0.0, 0.75, -16.0)
	var near_px := _cursor_screen_px(player, camera, near_pos)
	var far_px := _cursor_screen_px(player, camera, far_pos)
	_samples += 2
	_expect(
		near_px > 1.0 and far_px > 1.0,
		"准星屏幕像素测不到（near=%.2f far=%.2f）" % [near_px, far_px]
	)
	_expect(
		absf(near_px - far_px) / maxf(near_px, far_px) < 0.05,
		"准星未做恒定屏幕尺寸补偿：近 %.1fpx / 远 %.1fpx" % [near_px, far_px]
	)
	var viewport_height := float(get_viewport().get_visible_rect().size.y)
	var expected_px := viewport_height * EXPECTED_SCREEN_RATIO
	var ratio := near_px / viewport_height
	_expect(
		absf(ratio - EXPECTED_SCREEN_RATIO) < SCREEN_RATIO_TOLERANCE,
		"准星屏幕占比应为 %.3f（%.1fpx），实测 %.3f（%.1fpx）" % [
			EXPECTED_SCREEN_RATIO, expected_px, ratio, near_px
		]
	)


## 把准星摆到 `pos`，返回它在屏幕上占的像素边长。
func _cursor_screen_px(player: Player3D, camera: Camera3D, pos: Vector3) -> float:
	player.call("_place_aim_cursor", pos)
	var cursor := player.get_node("AimCursor") as Node3D
	var half := cursor.scale.x * 0.5
	var right := cursor.global_transform.basis.x.normalized() * half
	var p0 := camera.unproject_position(cursor.global_position - right)
	var p1 := camera.unproject_position(cursor.global_position + right)
	return p0.distance_to(p1)


## D. 敌方子弹 billboard（通用弹体路由 —— 绝大多数敌人走这条）。
func _check_enemy_bullet_billboard(player: Player3D, stage: Node3D) -> void:
	var defaults := Projectile3D.new()
	stage.add_child(defaults)
	defaults.activate({
		"direction": Vector3(0, 0, -1), "speed": 12.0, "damage": 5, "hostile": true,
		"target_group": "player_3d", "projectile_collision_mask": 1,
		"visual_scale": 2.0, "shooter": player,
	}, Vector3(0.0, 0.75, -3.0))
	await get_tree().process_frame
	_check_billboard_snapshot(defaults.get_orientation_snapshot(), "enemy default", 2.0)
	defaults.queue_free()

	# 显式传值的旧调用仍可用；默认路径在上面单独验。
	var projectile := Projectile3D.new()
	stage.add_child(projectile)
	projectile.activate({
		"direction": Vector3(0, 0, -1), "speed": 12.0, "damage": 5, "hostile": true,
		"target_group": "player_3d", "projectile_collision_mask": 1,
		"visual_scale": 2.0, "shooter": player, "billboard": true,
	}, Vector3(2.0, 0.75, -3.0))
	# 朝向在 `_process` 里逐帧校 —— 必须等一帧，否则读到的是「还没摆正」的默认基。
	await get_tree().process_frame
	_check_billboard_snapshot(
		projectile.get_orientation_snapshot(), "敌方子弹（通用弹体）", 2.0
	)
	projectile.queue_free()


## 两条路由都要过同一套判据：关卡点名 `visual_id` 时走八弹种 `VfxBulletBody3D`。
func _check_bullet_routes(player: Player3D, stage: Node3D) -> void:
	for visual_id in ["mod_bullet_standard", "mod_bullet_sticky", "mod_bullet_bounce", "mod_bullet_piercing", "mod_bullet_explosive", "mod_bullet_homing", "mod_bullet_blackhole", "mod_bullet_balloon", VfxPool3D.FX01_BULLET_ELECTRIC]:
		var projectile := Projectile3D.new()
		stage.add_child(projectile)
		projectile.activate({
			"direction": Vector3(0, 0, -1), "speed": 12.0, "damage": 5, "hostile": true,
			"target_group": "player_3d", "projectile_collision_mask": 1,
		"visual_id": visual_id, "shooter": player, "billboard": true,
	}, Vector3(-2.0, 0.75, -3.0))
		await get_tree().process_frame
		await get_tree().process_frame
		_check_billboard_snapshot(
			projectile.get_orientation_snapshot(), "敌方子弹（%s）" % visual_id, 1.0
		)
		projectile.queue_free()

	# 玩家默认子弹与敌弹共用面片，沿用 2026-11-19 的正式路径。
	await get_tree().process_frame
	var friendly := Projectile3D.new()
	stage.add_child(friendly)
	friendly.activate({
		"direction": Vector3(0, 0, -1), "speed": 15.0, "damage": 25, "hostile": false,
		"target_group": "enemy_3d", "projectile_collision_mask": 5, "shooter": player,
	}, Vector3(0.0, 0.75, -4.0))
	await get_tree().process_frame
	_check_billboard_snapshot(friendly.get_orientation_snapshot(), "player default", 1.0)
	friendly.queue_free()


## 单发敌方子弹的 billboard 判据。
func _check_billboard_snapshot(snap: Dictionary, label: String, scale: float) -> void:
	_samples += 5
	_expect(bool(snap.get("billboard", false)), "%s：未开启 billboard" % label)
	_expect(bool(snap.get("icon_visible", false)), "%s：图标不可见" % label)
	_expect(
		not bool(snap.get("body_visible", true)),
		"%s：3D 弹体仍可见（会与图标叠着画）" % label
	)
	var align := float(snap.get("icon_camera_alignment", -1.0))
	_expect(
		align > 1.0 - ALIGN_TOLERANCE,
		"%s：图标未正对相机（法线与光轴余弦 %.4f）" % [label, align]
	)
	# 默认图标核心短径 = 水平判定直径 × 本轮通用面片倍率。
	# 倍率这里**硬编码**，不引用被测常量 —— 常量被改坏时断言必须能变红。
	var expected_core := HIT_RADIUS_M * 2.0 * scale * EXPECTED_ICON_SCALE
	var core := float(snap.get("icon_core_diameter", -1.0))
	var radius := float(snap.get("collision_radius", -1.0))
	var reported_scale := float(snap.get("icon_size_scale", -1.0))
	_samples += 3
	_expect(
		absf(core - expected_core) < 0.01,
		"%s：图标核心直径应为 %.3f（水平判定 %.3f × 倍率 %.2f），实测 %.3f" % [
			label, expected_core, radius * 2.0, EXPECTED_ICON_SCALE, core
		]
	)
	_expect(
		absf(reported_scale - EXPECTED_ICON_SCALE) < 0.001,
		"%s：快照的 icon_size_scale 应为 %.2f，实测 %.3f" % [
			label, EXPECTED_ICON_SCALE, reported_scale
		]
	)
	# 面片的附加倍率只改变图标；水平判定和固定 Y 厚度均不随面片倍率变化。
	_expect(snap.get("collision_shape", "") == "cylinder" and is_equal_approx(float(snap.get("collision_height", -1.0)), 0.24), label + "：普通弹必须保持固定厚度圆柱")
	_expect(
		absf(radius - HIT_RADIUS_M * scale) < 0.005,
		"%s：水平判定半径被图标倍率带偏了（应为 %.3f，实测 %.3f）—— 视觉收缩不得改判定" % [
			label, HIT_RADIUS_M * scale, radius
		]
	)


## E. 面片形状：玩家恒圆形，敌弹仍沿屏幕弹道拉伸。
##
## 2026-12-04 主人：「帮我改成圆形的试试」⇒ 玩家子弹 `PLAYER_BULLET_ICON_ROUND = true`，
## 面片长短轴比恒 1.0，**不再随视角漂移**。这里同时留着敌弹那一条（`EXPECTED_ENEMY_ASPECT`）：
## 如果哪天有人把拉伸实现整个删掉，敌弹这条会红 —— 圆形是「玩家不走拉伸」，不是「没有拉伸」。
func _check_flight_shape(stage: Node3D) -> void:
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(0, 12, 0)
	camera.rotation_degrees.x = -42.0
	camera.make_current()
	var basis := camera.global_basis
	var off_axis := camera.global_position + basis * Vector3(3, 1, -8)
	var center := camera.global_position - basis.z * 8.0
	var pool := ProjectilePool3D.new()
	stage.add_child(pool)
	var rifle := _fire_family(stage, "bp_rifle", basis.x)
	_expect(rifle.size() == 1, "步枪应生成一发弹")
	if rifle.size() != 1:
		return
	var shot := rifle[0]
	shot.global_position = off_axis
	await get_tree().process_frame
	await get_tree().process_frame
	_check_actual_quad(shot, camera, EXPECTED_PLAYER_ASPECT, "步枪横飞仍圆形")
	_check_family_size(shot, 0.24, EXPECTED_RIFLE_SCALE, "步枪")
	_expect(is_equal_approx(shot.range_m, 40.0) and is_equal_approx(shot.speed, 23.0), "面片改动不应影响飞行参数")
	_expect(is_equal_approx(float(shot.get_orientation_snapshot()["collision_radius"]), 0.24), "步枪水平判定应仍为 0.24 m")
	# 换到纵向（朝相机纵深）也必须还是圆的 —— 旧口径这里会从 3 倍梭形缩回圆形，
	# 现在两帧之间形状不变，这才是"圆形"的可验证含义。
	shot.direction = basis.z
	shot.call("_sync_visual_orientation")
	await get_tree().process_frame
	await get_tree().process_frame
	_check_actual_quad(shot, camera, EXPECTED_PLAYER_ASPECT, "透视离轴转向仍圆形")
	var old_quad := shot.find_child("Icon", true, false)
	shot.call("_retire")
	var reused := pool.acquire({"visual_id": "mod_bullet_standard", "direction": basis.z,
		"projectile_collision_mask": 0}, center)
	reused.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(shot == reused and old_quad == reused.find_child("Icon", true, false), "复借应复用原投射物和面片")
	_check_actual_quad(reused, camera, EXPECTED_PLAYER_ASPECT, "近光轴复借回圆")
	_check_family_size(reused, 0.12, EXPECTED_ICON_SCALE, "复借恢复通用尺寸")
	reused.call("_retire")

	var pistol := _fire_family(stage, "bp_pistol", basis.x)
	_expect(pistol.size() == 1, "豌豆手枪应生成一发弹")
	for round_shot in pistol:
		round_shot.global_position = off_axis
		await get_tree().process_frame
		await get_tree().process_frame
		_check_actual_quad(round_shot, camera, EXPECTED_PLAYER_ASPECT, "豌豆手枪")
		_check_family_size(round_shot, 0.2808, EXPECTED_PISTOL_SCALE, "豌豆手枪")
		_expect(is_equal_approx(round_shot.range_m, 15.0) and is_equal_approx(round_shot.speed, 15.0),
			"豌豆手枪放大弹体不应影响射程和弹速")
		round_shot.cancel()

	var starter := _fire_family(stage, "bp_starter_rifle", basis.x)
	_expect(starter.size() == 1, "初始步枪应生成一发弹")
	var pellets := _fire_family(stage, "bp_shotgun", basis.x)
	_expect(pellets.size() == 5, "霰弹枪应生成五枚弹丸")
	await get_tree().process_frame
	await get_tree().process_frame
	for round_shot in starter:
		_check_actual_quad(round_shot, camera, EXPECTED_PLAYER_ASPECT, "初始步枪")
		_check_family_size(round_shot, 0.24, EXPECTED_RIFLE_SCALE, "初始步枪")
		round_shot.call("_retire")
	for pellet in pellets:
		_check_actual_quad(pellet, camera, EXPECTED_PLAYER_ASPECT, "横飞的霰弹仍是圆形")
		_check_family_size(pellet, 0.24, EXPECTED_ICON_SCALE, "霰弹")
		pellet.call("_retire")
	var ordinary := pool.acquire({"visual_id": "mod_bullet_standard", "direction": basis.x,
		"projectile_collision_mask": 0}, off_axis)
	ordinary.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(pellets.has(ordinary), "通用子弹应实际借到刚回收的霰弹节点")
	_check_actual_quad(ordinary, camera, EXPECTED_PLAYER_ASPECT, "复借后仍不恢复拉伸")
	_check_family_size(ordinary, 0.12, EXPECTED_ICON_SCALE, "通用子弹")
	ordinary.call("_retire")

	# 反面：敌弹的拉伸实现必须还在。显式 `billboard: true`（敌弹默认走 3D 弹体），
	# 横飞朝向镜下应当拉成 3 倍长条。
	var hostile := pool.acquire({
		"visual_id": "mod_bullet_standard", "direction": basis.x,
		"projectile_collision_mask": 0, "hostile": true,
		"target_group": "player_3d", "billboard": true,
	}, off_axis)
	hostile.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check_actual_quad(hostile, camera, EXPECTED_ENEMY_ASPECT, "敌弹横飞仍拉成梭形")
	hostile.call("_retire")
	_ellipse_probe_completed = true
	pool.free()
	camera.free()


func _fire_family(stage: Node3D, gun_id: String, direction: Vector3) -> Array[Projectile3D]:
	var weapon := WeaponModel3D.new()
	stage.add_child(weapon)
	var tree := BlueprintRegistry.build_weapon_tree(gun_id, "mod_bullet_standard")
	weapon.configure_from_tree(tree)
	weapon.position = Vector3(0, 6, -10)
	var rounds: Array[Projectile3D] = []
	weapon.projectile_spawned.connect(func(shot: Projectile3D) -> void:
		shot.set_physics_process(false)
		rounds.append(shot)
	)
	_expect(weapon.try_fire(direction, weapon), gun_id + "：装配后的枪未开火")
	weapon.free()
	tree.free()
	return rounds


func _check_family_size(shot: Projectile3D, radius: float, scale: float, label: String) -> void:
	var snap := shot.get_orientation_snapshot()
	_expect(is_equal_approx(float(snap["collision_radius"]), radius), label + "：碰撞半径不符")
	_expect(snap.get("collision_shape", "") == "cylinder" and is_equal_approx(float(snap.get("collision_height", -1.0)), 0.24), label + "：枪身档位不得放大碰撞厚度")
	_expect(is_equal_approx(float(snap["icon_size_scale"]), scale), label + "：未使用正确的面片倍率")
	_expect(is_equal_approx(float(snap["icon_core_diameter"]), radius * 2.0 * scale), label + "：面片短径不符")


func _check_actual_quad(shot: Projectile3D, camera: Camera3D, aspect: float, label: String) -> void:
	_samples += 1
	var quad := shot.find_child("Icon", true, false) as MeshInstance3D
	_expect(quad != null and quad.is_visible_in_tree(), label + "：无可见面片")
	if quad == null:
		return
	var basis := quad.global_basis
	_expect(absf(basis.x.length() / basis.y.length() - aspect) < 0.001, label + "：实际 Quad 长短轴比例不符")
	if aspect > 1.0:
		var center_px := camera.unproject_position(quad.global_position)
		var motion_px := camera.unproject_position(quad.global_position + shot.direction * 0.1) - center_px
		var long_px := camera.unproject_position(quad.global_position + basis.x) - center_px
		_expect(motion_px.normalized().dot(long_px.normalized()) > 0.999, label + "：长轴未对准屏幕弹道")


func _capture_flight_ellipse(stage: Node3D, output: String) -> void:
	if DisplayServer.get_name() == "headless":
		_expect(false, "样片必须用真实渲染器")
		return
	stage.hide()
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 100, 0)
	camera.rotation_degrees.x = -35.0
	camera.make_current()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("151c2b")
	camera.environment = environment
	# Use the same pooled activation as gameplay; keep the pool outside the hidden stage.
	add_child(ProjectilePool3D.new())
	var basis := camera.global_basis
	# Same distance, standard ammo: pistol / rifle / shotgun (one pellet).
	var guns := ["bp_pistol", "bp_rifle", "bp_shotgun"]
	for index in guns.size():
		var rounds := _fire_family(camera, guns[index], basis.x)
		if rounds.is_empty():
			return
		var sample := rounds[rounds.size() >> 1]
		sample.global_position = camera.position + basis * Vector3((index - 1) * 1.45, 0.0, -4.0)
		for shot in rounds:
			if shot != sample:
				shot.call("_retire")
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(output)
	_expect(error == OK, "面片样片写盘失败：%d" % error)
	print("BULLET_ELLIPSE_CAPTURE status=%d size=%s" % [error, image.get_size()])


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _report() -> void:
	if not _ellipse_probe_completed:
		_failures.append("椭圆面片专项中途退出，结果无效")
	if _samples < 28:
		_failures.append("防假绿哨兵：样本数只有 %d，期望 >= 28" % _samples)
	if not ResourceLoader.exists(CROSSHAIR_SHADER_PATH):
		_failures.append("准星 shader 不存在：%s" % CROSSHAIR_SHADER_PATH)
	if not ResourceLoader.exists(ENEMY_ICON_SHADER_PATH):
		_failures.append("敌方子弹 shader 不存在：%s" % ENEMY_ICON_SHADER_PATH)
	if _failures.is_empty():
		print("CROSSHAIR_BILLBOARD_OK: crosshair-icon / camera-facing / screen-ratio / enemy-bullet-icon / player-bullet-icon pass (samples=%d)" % _samples)
	else:
		for failure in _failures:
			push_error(failure)
		print("CROSSHAIR_BILLBOARD_FAIL: %d failures (samples=%d)" % [_failures.size(), _samples])
	get_tree().quit(0 if _failures.is_empty() else 1)
