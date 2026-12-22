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
##   F. 玩家圆形子弹视觉放大 30% 且核心/光刃直接用弹色（不混白、不额外提亮）；
##      命运卡附魔的玩家子弹沿用同弹种普通子弹样式（无属性标记、属性混色、附魔飞行
##      附件或独立灯），附魔行为与命中仍保留；敌弹保持原尺寸、白热核心、旧配色与
##      附魔样式不变，池化复借双向复位。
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
## 敌弹与旧版通用倍率（独立硬编码）。玩家圆形弹在下方各自的期望里已乘 1.30。
const EXPECTED_ICON_SCALE := 0.3675
## 玩家圆形子弹视觉放大 30% 后的期望倍率（2026-12-22：0.3675×1.3 / 0.462×1.3 / 0.1010625×1.3）。
## 期望值各自字面量写死，不引用被测常量；碰撞半径仍由独立常量校验。
const EXPECTED_PLAYER_ICON_SCALE := 0.47775
const EXPECTED_PISTOL_SCALE := 0.13138125
const EXPECTED_RIFLE_SCALE := 0.6006
## 玩家圆形子弹核心/光刃必须直接使用每次配置的弹色，不含白热混色或额外提亮。
const EXPECTED_STANDARD_PLAYER_COLOR := Color(0.76, 0.86, 0.92)
const EXPECTED_DEFAULT_PLAYER_COLOR := Color(0.45, 0.88, 1.0)
## 敌弹附魔仍按原属性混色（火），用于对照「怪物子弹不改」。
const EXPECTED_ENCHANT_FIRE_COLOR := Color(1.0, 22.0 / 100.0, 6.0 / 100.0)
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
	await _check_player_round_style(player, stage)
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
	_check_billboard_snapshot(defaults.get_orientation_snapshot(), "enemy default", 2.0, EXPECTED_ICON_SCALE, false)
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
		projectile.get_orientation_snapshot(), "敌方子弹（通用弹体）", 2.0, EXPECTED_ICON_SCALE, false
	)
	projectile.queue_free()

	# 未入树先 configure（加载/对象池预热路径）：两条 Prefab 路由入树 `_ready` 后都须保留 flat_color
	# 与放大倍率，不得被 `_ready` 的重新配置丢掉。直接实例化视觉根，在 add_child 前 configure。
	var shared_visual := preload("res://assets/art/vfx/combat_3d/vfx_bullet_visual_root_top3d.tscn").instantiate() as VfxBulletVisual3D
	var preset_context := {
		"billboard": true, "billboard_round": true, "billboard_icon_scale": 0.47775,
		"flat_color": true,
	}
	shared_visual.configure(EXPECTED_STANDARD_PLAYER_COLOR, 1.0, preset_context)
	stage.add_child(shared_visual)
	var shared_visual_snap := shared_visual.get_presentation_snapshot()
	_samples += 1
	_expect(bool(shared_visual_snap.get("icon_flat_color", false)), "通用 Prefab 入树后丢失玩家 flat_color")
	_expect(absf(float(shared_visual_snap.get("icon_size_scale", 0.0)) - 0.47775) < 0.0001, "通用 Prefab 入树后丢失玩家放大倍率")
	shared_visual.free()

	var standard_visual := preload("res://assets/art/vfx/combat_3d/vfx_bullet_standard_root_top3d.tscn").instantiate() as VfxBulletBody3D
	standard_visual.configure(EXPECTED_STANDARD_PLAYER_COLOR, 1.0, preset_context)
	stage.add_child(standard_visual)
	var standard_visual_snap := standard_visual.get_presentation_snapshot()
	_samples += 1
	_expect(bool(standard_visual_snap.get("icon_flat_color", false)), "标准弹 Prefab 入树后丢失玩家 flat_color")
	_expect(absf(float(standard_visual_snap.get("icon_size_scale", 0.0)) - 0.47775) < 0.0001, "标准弹 Prefab 入树后丢失玩家放大倍率")
	standard_visual.free()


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
			projectile.get_orientation_snapshot(), "敌方子弹（%s）" % visual_id, 1.0, EXPECTED_ICON_SCALE, false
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
	_check_billboard_snapshot(
		friendly.get_orientation_snapshot(), "player default", 1.0,
		EXPECTED_PLAYER_ICON_SCALE, true, EXPECTED_DEFAULT_PLAYER_COLOR
	)
	friendly.queue_free()


## F. 所有玩家圆形子弹走同一套外观：图标视觉 ×1.30、核心/光刃直接用本次解析弹色；
## 同一颜色与弹种发给敌人时仍是原尺寸、原白热核心，互不串色/串尺寸。
func _check_player_round_style(player: Player3D, stage: Node3D) -> void:
	var player_specs := {
		"mod_bullet_standard": EXPECTED_STANDARD_PLAYER_COLOR,
		"mod_bullet_sticky": Color(0.32, 0.92, 0.62),
		"mod_bullet_bounce": Color(0.30, 0.70, 1.0),
		"mod_bullet_piercing": Color(1.0, 0.78, 0.22),
		"mod_bullet_explosive": Color(1.0, 0.28, 0.08),
		"mod_bullet_homing": Color(0.50, 1.0, 0.42),
		"mod_bullet_blackhole": Color(0.68, 0.25, 0.95),
		"mod_bullet_balloon": Color(0.98, 0.35, 0.72),
		VfxPool3D.FX01_BULLET_ELECTRIC: Color(0.55, 0.85, 1.0),
	}
	for visual_id in player_specs.keys():
		var tint: Color = player_specs[visual_id]
		var friendly := Projectile3D.new()
		stage.add_child(friendly)
		friendly.activate({
			"direction": Vector3(0, 0, -1), "speed": 12.0, "damage": 5, "hostile": false,
			"target_group": "enemy_3d", "projectile_collision_mask": 5,
			"visual_id": visual_id, "color": tint, "shooter": player,
		}, Vector3(-3.0, 0.75, -3.0))
		await get_tree().process_frame
		var friendly_snap := friendly.get_orientation_snapshot()
		_check_player_icon_style(friendly_snap, "玩家圆弹 %s" % visual_id, tint)
		_check_billboard_snapshot(
			friendly_snap, "玩家圆弹 %s" % visual_id, 1.0,
			EXPECTED_PLAYER_ICON_SCALE, true, tint
		)
		# 同一个弹种与颜色交给敌方时：不得被玩家样式带大或去白。
		var hostile := Projectile3D.new()
		stage.add_child(hostile)
		hostile.activate({
			"direction": Vector3(0, 0, -1), "speed": 12.0, "damage": 5, "hostile": true,
			"target_group": "player_3d", "projectile_collision_mask": 1,
			"visual_id": visual_id, "color": tint, "shooter": player, "billboard": true,
		}, Vector3(3.0, 0.75, -3.0))
		await get_tree().process_frame
		var hostile_snap := hostile.get_orientation_snapshot()
		_check_billboard_snapshot(
			hostile_snap, "敌方圆弹 %s" % visual_id, 1.0,
			EXPECTED_ICON_SCALE, false, tint
		)
		friendly.queue_free()
		hostile.queue_free()

	# 标准弹附魔：玩家附魔子弹沿用普通标准弹样式，不再使用属性混色/属性标记/附魔附件。
	var enchanted := Projectile3D.new()
	stage.add_child(enchanted)
	enchanted.activate({
		"direction": Vector3(0, 0, -1), "speed": 12.0, "damage": 5, "hostile": false,
		"target_group": "enemy_3d", "projectile_collision_mask": 5,
		"visual_id": "mod_bullet_standard", "color": EXPECTED_STANDARD_PLAYER_COLOR,
		"gun_bullet_geometry": {"pistol": true, "scale": 2.34, "billboard_icon_scale": 0.40425},
		"behavior": {"fate_elements": {"fire": {}}}, "shooter": player,
	}, Vector3(-1.0, 0.75, -4.0))
	await get_tree().process_frame
	var enchanted_snap := enchanted.get_orientation_snapshot()
	_check_billboard_snapshot(
		enchanted_snap, "玩家附魔标准弹（普通外观）", 2.34, EXPECTED_PISTOL_SCALE,
		true, EXPECTED_STANDARD_PLAYER_COLOR
	)
	_expect(bool(enchanted_snap.get("icon_pistol_spindle", false)), "玩家附魔标准弹应沿用普通标准手枪的梭形")
	_expect(String(enchanted_snap.get("icon_mark", "缺失")) == "", "玩家附魔标准弹不得再带属性图标标记")
	var enchanted_state := enchanted.get_enchantment_snapshot()
	_expect(bool(enchanted_state.get("plain_bullet_visual", false)), "玩家附魔标准弹应标记为普通子弹外观")
	_expect(enchanted_state.get("attributes", []) == ["fire"], "普通外观不得丢失生效中的附魔属性")
	_expect(enchanted_state.attachments.is_empty() and enchanted_state.total_amount == 0 and not enchanted_state.emitting, "玩家附魔子弹不显示飞行附魔附件/粒子")
	_expect(enchanted_state.active_light_count == 0 and enchanted_state.enchantment_light.is_empty(), "玩家附魔子弹不创建独立附魔灯")
	_expect(not bool(enchanted_state.tint_core) and not bool(enchanted_state.body_tint_applied), "玩家附魔标准弹不得再按属性染芯")
	_expect(enchanted_state.resolved_visual_color.is_equal_approx(EXPECTED_STANDARD_PLAYER_COLOR), "玩家附魔标准弹应使用普通标准弹色")
	var enchanted_body: Dictionary = enchanted_state.body_presentation
	_expect(not bool(enchanted_body.get("suppress_body_light", true)) and bool(enchanted_body.get("light_visible", false)) and float(enchanted_body.get("light_energy", 0.0)) > 0.0, "玩家附魔普通外观恢复主体灯")
	_expect(not bool(enchanted_body.get("enchantment_body_tint", true)), "玩家附魔普通外观不得染主体壳芯")
	enchanted.queue_free()

	# 对照组：同一附魔配置发给怪物仍保留原附魔样式（属性混色、属性标记、独立灯）。
	var hostile_enchanted := Projectile3D.new()
	stage.add_child(hostile_enchanted)
	hostile_enchanted.activate({
		"direction": Vector3(0, 0, -1), "speed": 12.0, "damage": 5, "hostile": true,
		"target_group": "player_3d", "projectile_collision_mask": 1,
		"visual_id": "mod_bullet_standard", "color": EXPECTED_STANDARD_PLAYER_COLOR,
		"behavior": {"fate_elements": {"fire": {}}}, "shooter": player, "billboard": true,
	}, Vector3(1.0, 0.75, -4.0))
	await get_tree().process_frame
	var hostile_enchant_snap := hostile_enchanted.get_orientation_snapshot()
	_check_billboard_snapshot(
		hostile_enchant_snap, "敌方圆附魔标准弹", 1.0, EXPECTED_ICON_SCALE,
		false, EXPECTED_ENCHANT_FIRE_COLOR
	)
	# 原行为：图标标记只给玩家（`if not hostile`），敌弹附魔本来就没有图标标记。
	_expect(String(hostile_enchant_snap.get("icon_mark", "缺失")) == "", "敌弹附魔保持原有无图标标记")
	var hostile_state := hostile_enchanted.get_enchantment_snapshot()
	_expect(not bool(hostile_state.get("plain_bullet_visual", true)), "玩家普通外观开关不得影响敌弹")
	_expect(not hostile_state.attachments.is_empty() and hostile_state.active_light_count == 1, "敌弹附魔飞行附件与独立灯保持原样")
	hostile_enchanted.queue_free()


func _check_player_icon_style(snap: Dictionary, label: String, expected_color: Color) -> void:
	var flat := bool(snap.get("icon_flat_color", false))
	var color: Color = snap.get("icon_bullet_color", Color.WHITE) as Color
	_expect(flat, label + "：未启用无白芯的弹色平涂模式")
	_expect(color.is_equal_approx(expected_color), label + "：图标弹色与本次子弹颜色不一致")
	_expect(not color.is_equal_approx(Color.WHITE), label + "：弹色不应是纯白")
	# 白热核心的固定期望：玩家模式不能借 glow/core_boost 把弹色推成白色。
	var shader: Shader = load(ENEMY_ICON_SHADER_PATH) as Shader
	if shader != null:
		_samples += 1
		_expect(shader.code.contains("uniform bool flat_color = false"), label + "：shader 缺少默认关闭的 flat_color 模式")
		_expect(shader.code.contains("flat_color ? bullet_color.rgb : mix(bullet_color.rgb, core_color.rgb, core_whiteness)"), label + "：玩家平涂核心未直接使用弹色")
		_expect(shader.code.contains("ALBEDO = flat_color ? rgb : rgb * (glow + a_core * core_boost);"), label + "：玩家平涂仍会叠加白热亮度")


## 单发子弹的 billboard 判据。`icon_scale` 为硬编码期望倍率；`flat_color` 区分玩家平涂弹色
## 与敌弹的白热核心；有传 `expected_color` 时还要逐发核对写入的弹色。
func _check_billboard_snapshot(
	snap: Dictionary, label: String, scale: float, icon_scale: float, flat_color: bool,
	expected_color: Variant = null
) -> void:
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
	var expected_core := HIT_RADIUS_M * 2.0 * scale * icon_scale
	var core := float(snap.get("icon_core_diameter", -1.0))
	var radius := float(snap.get("collision_radius", -1.0))
	var reported_scale := float(snap.get("icon_size_scale", -1.0))
	_samples += 4
	_expect(
		absf(core - expected_core) < 0.01,
		"%s：图标核心直径应为 %.3f（水平判定 %.3f × 倍率 %.5f），实测 %.3f" % [
			label, expected_core, radius * 2.0, icon_scale, core
		]
	)
	_expect(
		absf(reported_scale - icon_scale) < 0.0001,
		"%s：快照的 icon_size_scale 应为 %.5f，实测 %.5f" % [
			label, icon_scale, reported_scale
		]
	)
	_expect(
		bool(snap.get("icon_flat_color", not flat_color)) == flat_color,
		"%s：图标弹色模式不符（期望 flat=%s），实测 %s" % [
			label, str(flat_color), str(snap.get("icon_flat_color", "缺失"))
		]
	)
	if expected_color != null:
		var actual_color: Color = snap.get("icon_bullet_color", Color.WHITE) as Color
		_expect(
			actual_color.is_equal_approx(expected_color as Color),
			"%s：图标弹色应为 %s，实测 %s" % [
				label, str(expected_color), str(actual_color)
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
	_check_player_icon_style(shot.get_orientation_snapshot(), "步枪", EXPECTED_STANDARD_PLAYER_COLOR)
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
	_check_family_size(reused, 0.12, EXPECTED_PLAYER_ICON_SCALE, "复借恢复通用尺寸")
	_check_player_icon_style(reused.get_orientation_snapshot(), "复借通用弹", EXPECTED_STANDARD_PLAYER_COLOR)
	reused.call("_retire")

	var pistol := _fire_family(stage, "bp_pistol", basis.x)
	_expect(pistol.size() == 1, "豌豆手枪应生成一发弹")
	for round_shot in pistol:
		round_shot.global_position = off_axis
		await get_tree().process_frame
		await get_tree().process_frame
		_check_actual_quad(round_shot, camera, 3.0, "豌豆手枪")
		_check_family_size(round_shot, 0.2808, EXPECTED_PISTOL_SCALE, "豌豆手枪")
		_check_player_icon_style(round_shot.get_orientation_snapshot(), "豌豆手枪", EXPECTED_STANDARD_PLAYER_COLOR)
		_expect(is_equal_approx(round_shot.range_m, 15.0) and is_equal_approx(round_shot.speed, 22.5),
			"豌豆手枪应保持 15 米射程、22.5 米每秒弹速")
		round_shot.cancel()

	# 附魔标准手枪：普通外观下仍是与无附魔完全一致的梭形、短径与弹色，属性仅留作功能。
	var enchanted_fire := {"fate_elements": {"fire": {}}}
	var enchanted_pistol := _fire_family(stage, "bp_pistol", basis.x, enchanted_fire)
	_expect(enchanted_pistol.size() == 1, "附魔豌豆手枪应生成一发弹")
	for round_shot in enchanted_pistol:
		round_shot.global_position = off_axis
		await get_tree().process_frame
		await get_tree().process_frame
		_check_actual_quad(round_shot, camera, 3.0, "附魔豌豆手枪")
		_check_family_size(round_shot, 0.2808, EXPECTED_PISTOL_SCALE, "附魔豌豆手枪")
		var enchanted_shot_snap := round_shot.get_orientation_snapshot()
		_check_player_icon_style(enchanted_shot_snap, "附魔豌豆手枪", EXPECTED_STANDARD_PLAYER_COLOR)
		_expect(bool(enchanted_shot_snap.get("icon_pistol_spindle", false)) and String(enchanted_shot_snap.get("icon_mark", "缺失")) == "", "附魔豌豆手枪应为无标记的普通梭形")
		var enchanted_shot_state := round_shot.get_enchantment_snapshot()
		_expect(enchanted_shot_state.get("attributes", []) == ["fire"], "附魔豌豆手枪保留火属性功能")
		_expect(enchanted_shot_state.attachments.is_empty() and enchanted_shot_state.active_light_count == 0, "附魔豌豆手枪不显示飞行附魔附件或独立灯")
		_expect(enchanted_shot_state.body_presentation.light_visible and float(enchanted_shot_state.body_presentation.light_energy) > 0.0, "附魔豌豆手枪主体灯照常点亮")
		_expect(not bool(enchanted_shot_state.tint_core) and enchanted_shot_state.resolved_visual_color.is_equal_approx(EXPECTED_STANDARD_PLAYER_COLOR), "附魔豌豆手枪不再染属性色")
		_expect(is_equal_approx(round_shot.range_m, 15.0) and is_equal_approx(round_shot.speed, 22.5), "附魔外观不改手枪射程与弹速")
		round_shot.cancel()

	# 附魔步枪：保持玩家普通圆弹（无梭形、无属性标记），尺寸/弹色与无附魔一致。
	var enchanted_rifle := _fire_family(stage, "bp_rifle", basis.x, enchanted_fire)
	_expect(enchanted_rifle.size() == 1, "附魔步枪应生成一发弹")
	for round_shot in enchanted_rifle:
		round_shot.global_position = off_axis
		await get_tree().process_frame
		await get_tree().process_frame
		_check_actual_quad(round_shot, camera, EXPECTED_PLAYER_ASPECT, "附魔步枪仍为普通圆弹")
		_check_family_size(round_shot, 0.24, EXPECTED_RIFLE_SCALE, "附魔步枪")
		var enchanted_rifle_snap := round_shot.get_orientation_snapshot()
		_check_player_icon_style(enchanted_rifle_snap, "附魔步枪", EXPECTED_STANDARD_PLAYER_COLOR)
		_expect(not bool(enchanted_rifle_snap.get("icon_pistol_spindle", true)) and String(enchanted_rifle_snap.get("icon_mark", "缺失")) == "", "附魔步枪应为无标记的普通圆弹")
		var enchanted_rifle_state := round_shot.get_enchantment_snapshot()
		_expect(enchanted_rifle_state.get("attributes", []) == ["fire"] and enchanted_rifle_state.attachments.is_empty() and enchanted_rifle_state.active_light_count == 0, "附魔步枪保留属性但关闭附魔飞行附件/灯")
		_expect(not bool(enchanted_rifle_state.tint_core) and enchanted_rifle_state.resolved_visual_color.is_equal_approx(EXPECTED_STANDARD_PLAYER_COLOR), "附魔步枪不染属性色")
		round_shot.call("_retire")

	var starter := _fire_family(stage, "bp_starter_rifle", basis.x)
	_expect(starter.size() == 1, "初始步枪应生成一发弹")
	var pellets := _fire_family(stage, "bp_shotgun", basis.x)
	_expect(pellets.size() == 5, "霰弹枪应生成五枚弹丸")
	await get_tree().process_frame
	await get_tree().process_frame
	for round_shot in starter:
		_check_actual_quad(round_shot, camera, EXPECTED_PLAYER_ASPECT, "初始步枪")
		_check_family_size(round_shot, 0.24, EXPECTED_RIFLE_SCALE, "初始步枪")
		_check_player_icon_style(round_shot.get_orientation_snapshot(), "初始步枪", EXPECTED_STANDARD_PLAYER_COLOR)
		round_shot.call("_retire")
	for pellet in pellets:
		_check_actual_quad(pellet, camera, EXPECTED_PLAYER_ASPECT, "横飞的霰弹仍是圆形")
		_check_family_size(pellet, 0.24, EXPECTED_PLAYER_ICON_SCALE, "霰弹")
		_check_player_icon_style(pellet.get_orientation_snapshot(), "霰弹", EXPECTED_STANDARD_PLAYER_COLOR)
		pellet.call("_retire")
	var ordinary := pool.acquire({"visual_id": "mod_bullet_standard", "direction": basis.x,
		"projectile_collision_mask": 0}, off_axis)
	ordinary.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(pellets.has(ordinary), "通用子弹应实际借到刚回收的霰弹节点")
	_check_actual_quad(ordinary, camera, EXPECTED_PLAYER_ASPECT, "复借后仍不恢复拉伸")
	_check_family_size(ordinary, 0.12, EXPECTED_PLAYER_ICON_SCALE, "通用子弹")
	_check_player_icon_style(ordinary.get_orientation_snapshot(), "通用子弹", EXPECTED_STANDARD_PLAYER_COLOR)
	ordinary.call("_retire")

	# 反面 + 池化复位：同节点改成敌弹后必须去掉玩家放大和平涂，保持原拉伸与白热模式。
	var hostile := pool.acquire({
		"visual_id": "mod_bullet_standard", "direction": basis.x,
		"projectile_collision_mask": 0, "hostile": true,
		"target_group": "player_3d", "billboard": true,
		"color": EXPECTED_STANDARD_PLAYER_COLOR,
	}, off_axis)
	hostile.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check_actual_quad(hostile, camera, EXPECTED_ENEMY_ASPECT, "敌弹横飞仍拉成梭形")
	_check_family_size(hostile, 0.12, EXPECTED_ICON_SCALE, "敌弹复借恢复原尺寸")
	_check_enemy_icon_style(hostile.get_orientation_snapshot(), "敌弹复借保持白热核心", EXPECTED_STANDARD_PLAYER_COLOR)
	hostile.call("_retire")

	# 反向复借：再从敌弹切回玩家弹，尺寸与平涂弹色必须回来。
	var player_again := pool.acquire({
		"visual_id": "mod_bullet_standard", "direction": basis.x,
		"projectile_collision_mask": 0, "hostile": false,
		"target_group": "enemy_3d", "color": EXPECTED_STANDARD_PLAYER_COLOR,
	}, off_axis)
	player_again.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check_actual_quad(player_again, camera, EXPECTED_PLAYER_ASPECT, "玩家弹复借恢复圆形")
	_check_family_size(player_again, 0.12, EXPECTED_PLAYER_ICON_SCALE, "玩家弹复借恢复放大尺寸")
	_check_player_icon_style(player_again.get_orientation_snapshot(), "玩家弹复借恢复平涂弹色", EXPECTED_STANDARD_PLAYER_COLOR)
	player_again.call("_retire")

	# 池化复借专项：附魔普通外观 → 无附魔普通弹 → 敌弹，样式、附件与灯均不残留。
	var pooled_enchant := pool.acquire({
		"visual_id": "mod_bullet_standard", "direction": basis.x,
		"projectile_collision_mask": 0, "hostile": false,
		"target_group": "enemy_3d", "color": EXPECTED_STANDARD_PLAYER_COLOR,
		"behavior": enchanted_fire,
		"gun_bullet_geometry": {"pistol": true, "scale": 2.34, "billboard_icon_scale": 0.40425},
	}, off_axis)
	pooled_enchant.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_check_actual_quad(pooled_enchant, camera, 3.0, "复借附魔豌豆手枪")
	_check_family_size(pooled_enchant, 0.2808, EXPECTED_PISTOL_SCALE, "复借附魔豌豆手枪")
	var pooled_snap := pooled_enchant.get_orientation_snapshot()
	_check_player_icon_style(pooled_snap, "复借附魔豌豆手枪", EXPECTED_STANDARD_PLAYER_COLOR)
	_expect(bool(pooled_snap.get("icon_pistol_spindle", false)) and String(pooled_snap.get("icon_mark", "缺失")) == "", "复借附魔手枪保持普通梭形且无标记")
	var pooled_state := pooled_enchant.get_enchantment_snapshot()
	_expect(bool(pooled_state.get("plain_bullet_visual", false)) and pooled_state.get("attributes", []) == ["fire"] and pooled_state.attachments.is_empty() and pooled_state.active_light_count == 0, "复借附魔手枪不残留附魔附件或灯")
	pooled_enchant.call("_retire")
	var after_enchant_plain := pool.acquire({
		"visual_id": "mod_bullet_standard", "direction": basis.x,
		"projectile_collision_mask": 0, "hostile": false,
		"target_group": "enemy_3d", "color": EXPECTED_STANDARD_PLAYER_COLOR,
		"gun_bullet_geometry": {"pistol": true, "scale": 2.34, "billboard_icon_scale": 0.40425},
	}, off_axis)
	after_enchant_plain.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	var after_plain_snap := after_enchant_plain.get_orientation_snapshot()
	_check_player_icon_style(after_plain_snap, "附魔后复借无附魔弹", EXPECTED_STANDARD_PLAYER_COLOR)
	_expect(bool(after_plain_snap.get("icon_pistol_spindle", false)) and String(after_plain_snap.get("icon_mark", "缺失")) == "", "附魔后复借无附魔弹不得残留属性标记")
	var after_plain_state := after_enchant_plain.get_enchantment_snapshot()
	_expect(not bool(after_plain_state.get("plain_bullet_visual", true)) and after_plain_state.get("attributes", []).is_empty() and after_plain_state.active_light_count == 0, "附魔后复借无附魔弹属性状态清空")
	_expect(not bool(after_plain_state.tint_core) and after_plain_state.resolved_visual_color.is_equal_approx(EXPECTED_STANDARD_PLAYER_COLOR), "附魔后复借无附魔弹恢复标准弹色")
	after_enchant_plain.call("_retire")
	_ellipse_probe_completed = true
	pool.free()
	camera.free()


func _fire_family(stage: Node3D, gun_id: String, direction: Vector3, behavior: Dictionary = {}) -> Array[Projectile3D]:
	var weapon := WeaponModel3D.new()
	stage.add_child(weapon)
	var tree := BlueprintRegistry.build_weapon_tree(gun_id, "mod_bullet_standard")
	weapon.configure_from_tree(tree)
	if not behavior.is_empty():
		weapon.set("_projectile_behavior", behavior)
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
	var quad := shot.find_child("Icon", true, false) as MeshInstance3D
	_expect(quad != null and absf(quad.scale.y - radius * 2.0 * scale / 0.60) < 0.0001, label + "：实际面片边长未按核心短径换算")


func _check_enemy_icon_style(snap: Dictionary, label: String, expected_color: Color) -> void:
	var color: Color = snap.get("icon_bullet_color", Color.WHITE) as Color
	_expect(not bool(snap.get("icon_flat_color", true)), label + "：敌弹不应启用玩家无白芯平涂")
	_expect(color.is_equal_approx(expected_color), label + "：敌弹图标弹色被改写")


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
	var sample_centers: Array[Vector2] = []
	for index in guns.size():
		var rounds := _fire_family(camera, guns[index], basis.x)
		if rounds.is_empty():
			return
		var sample := rounds[rounds.size() >> 1]
		sample.global_position = camera.position + basis * Vector3((index - 1) * 1.45, 0.0, -4.0)
		sample_centers.append(camera.unproject_position(sample.global_position))
		for shot in rounds:
			if shot != sample:
				shot.call("_retire")
	# 附魔标准手枪也必须渲染成普通弹色与普通梭形，而不是属性色图标。
	var enchanted_rounds := _fire_family(camera, "bp_pistol", basis.x, {"fate_elements": {"fire": {}}})
	if enchanted_rounds.is_empty():
		return
	var enchanted_sample := enchanted_rounds[0]
	enchanted_sample.global_position = camera.position + basis * Vector3(2.9, 0.0, -4.0)
	sample_centers.append(camera.unproject_position(enchanted_sample.global_position))
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(output)
	_expect(error == OK, "面片样片写盘失败：%d" % error)
	# 实际渲染取芯：玩家弹中心像素必须等于本次弹色，而不是白热混合（旧值≈230/241/249）。
	# 只在设置证据目录时运行，正常无头门禁仍只验不读像素的结构契约。
	var visible_rect := get_viewport().get_visible_rect().size
	for center in sample_centers:
		var mapped := Vector2(center.x / visible_rect.x * float(image.get_width()), center.y / visible_rect.y * float(image.get_height()))
		var px := Vector2i(roundi(mapped.x), roundi(mapped.y))
		if px.x < 0 or px.y < 0 or px.x >= image.get_width() or px.y >= image.get_height():
			_expect(false, "面片样片中心超出截图：%s" % str(px))
			continue
		var sampled := image.get_pixel(px.x, px.y)
		_samples += 1
		_expect(
			absf(sampled.r - EXPECTED_STANDARD_PLAYER_COLOR.r) < 0.04
			and absf(sampled.g - EXPECTED_STANDARD_PLAYER_COLOR.g) < 0.04
			and absf(sampled.b - EXPECTED_STANDARD_PLAYER_COLOR.b) < 0.04,
			"实际渲染子弹中心应为弹色 %s，实测 %s（px=%s）" % [
				str(EXPECTED_STANDARD_PLAYER_COLOR), str(sampled), str(px)
			]
		)
	print("BULLET_ELLIPSE_CAPTURE status=%d size=%s" % [error, image.get_size()])


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _report() -> void:
	if not _ellipse_probe_completed:
		_failures.append("椭圆面片专项中途退出，结果无效")
	if _samples < 300:
		_failures.append("防假绿哨兵：样本数只有 %d，期望 >= 300" % _samples)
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
