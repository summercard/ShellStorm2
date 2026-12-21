extends RefCounted
## 远征02 3F 关卡怪物简模（低面数、方块化占位表现）。
## 两类：病人僵尸（普通怪，地面近战）、怪物护士（特殊怪，天花板/高墙爬行）。
## 仅用 Godot 基础网格拼装；不注册 AssetID、不写账本、不改变 Enemy3D 的 AI/碰撞/伤害/掉落。
## 既供白盒审阅场景静态摆放，也供 3F 玩法控制器在正式敌人上叠加表现（隐藏原 FormalNormal，不替换玩法对象）。

const ZOMBIE_NODE_NAME := "SimplePatientZombie"
const NURSE_NODE_NAME := "SimpleMonsterNurse"
const META_SIMPLE_KIND := "simple_monster_kind"

static var _materials: Dictionary = {}


static func _material(key: String, color: Color, emission: Color = Color(0, 0, 0, 1), emission_energy: float = 0.0, roughness: float = 0.82) -> StandardMaterial3D:
	var cached: Variant = _materials.get(key)
	if cached is StandardMaterial3D:
		return cached as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = 0.0
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_materials[key] = mat
	return mat


static func _add_mesh(parent: Node3D, node_name: String, mesh: PrimitiveMesh, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_mesh(parent, node_name, mesh, pos, mat, rot)


static func _sphere(parent: Node3D, node_name: String, radius: float, pos: Vector3, mat: Material, scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var mi := _add_mesh(parent, node_name, mesh, pos, mat)
	mi.scale = scale
	return mi


static func _cylinder(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return _add_mesh(parent, node_name, mesh, pos, mat, rot)


static func _segment(parent: Node3D, node_name: String, from: Vector3, to: Vector3, thickness: float, mat: Material) -> MeshInstance3D:
	var dir := to - from
	var length := maxf(0.01, dir.length())
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, length, thickness)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = (from + to) * 0.5
	mi.quaternion = Quaternion(Vector3.UP, dir.normalized())
	parent.add_child(mi)
	return mi


## 病人僵尸：约 1.78 m 高，面向 -Z。医院病号服 + 前伸双臂 + 发红双眼。
static func build_patient_zombie() -> Node3D:
	var root := Node3D.new()
	root.name = ZOMBIE_NODE_NAME
	var gown := _material("zombie_gown", Color(0.46, 0.56, 0.58))
	var gown_dark := _material("zombie_gown_dark", Color(0.34, 0.43, 0.45))
	var skin := _material("zombie_skin", Color(0.64, 0.70, 0.58))
	var hair := _material("zombie_hair", Color(0.16, 0.17, 0.19))
	var blood := _material("zombie_blood", Color(0.42, 0.08, 0.10))
	var eye := _material("zombie_eye", Color(0.95, 0.16, 0.12), Color(1.0, 0.12, 0.08, 1.0), 2.4, 0.4)
	var leg_mat := _material("zombie_trouser", Color(0.26, 0.30, 0.34))
	var shoe := _material("zombie_shoe", Color(0.12, 0.12, 0.13))
	# 双腿 + 双脚
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		_box(root, "Leg" + tag, Vector3(0.20, 0.72, 0.22), Vector3(side * 0.14, 0.41, 0.0), leg_mat)
		_box(root, "Foot" + tag, Vector3(0.22, 0.10, 0.34), Vector3(side * 0.14, 0.05, -0.06), shoe)
		# 前伸双臂（僵尸姿势）
		_box(root, "Arm" + tag, Vector3(0.14, 0.60, 0.14), Vector3(side * 0.33, 1.12, -0.20), skin, Vector3(deg_to_rad(-68.0), 0.0, deg_to_rad(side * -8.0)))
		_sphere(root, "Hand" + tag, 0.085, Vector3(side * 0.35, 1.04, -0.46), skin)
	# 躯干 + 病号服下摆 + 血迹
	_box(root, "Torso", Vector3(0.52, 0.62, 0.30), Vector3(0.0, 1.05, 0.0), gown)
	_box(root, "GownSkirt", Vector3(0.56, 0.26, 0.34), Vector3(0.0, 0.70, 0.0), gown_dark)
	_box(root, "GownStain", Vector3(0.22, 0.30, 0.02), Vector3(0.11, 1.10, -0.156), blood)
	_box(root, "Neck", Vector3(0.14, 0.10, 0.14), Vector3(0.0, 1.42, 0.0), skin)
	# 头 + 头发 + 发光红眼
	_box(root, "Head", Vector3(0.30, 0.32, 0.30), Vector3(0.0, 1.60, 0.0), skin)
	_box(root, "Hair", Vector3(0.32, 0.10, 0.32), Vector3(0.0, 1.75, 0.01), hair)
	_box(root, "HairBack", Vector3(0.32, 0.22, 0.06), Vector3(0.0, 1.63, 0.15), hair)
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		_sphere(root, "Eye" + tag, 0.035, Vector3(side * 0.068, 1.62, -0.152), eye)
	_box(root, "Mouth", Vector3(0.14, 0.04, 0.02), Vector3(0.0, 1.50, -0.152), blood)
	# 腕带
	_box(root, "Wristband", Vector3(0.15, 0.035, 0.15), Vector3(0.35, 1.10, -0.38), _material("zombie_band", Color(0.92, 0.84, 0.36)), Vector3(deg_to_rad(-68.0), 0.0, deg_to_rad(8.0)))
	return root


## 怪物护士：天花板/高墙爬行的四足特殊怪，约 1.35 m 高、约 2.0 m 长，面向 -Z。
## 默认是“地面触手”朝向（原点在地面）；用于天花板时调用 set_ceiling_hang(true) 倒挂，原点变为贴顶面。
static func build_monster_nurse(ceiling := false) -> Node3D:
	var root := Node3D.new()
	root.name = NURSE_NODE_NAME
	var dress := _material("nurse_dress", Color(0.25, 0.10, 0.31))
	var dress_dark := _material("nurse_dress_dark", Color(0.15, 0.06, 0.19))
	var apron := _material("nurse_apron", Color(0.82, 0.78, 0.74))
	var skin := _material("nurse_skin", Color(0.76, 0.75, 0.72))
	var hair := _material("nurse_hair", Color(0.09, 0.08, 0.11))
	var cap := _material("nurse_cap", Color(0.94, 0.93, 0.90))
	var cross := _material("nurse_cross", Color(0.72, 0.08, 0.12), Color(0.8, 0.08, 0.1, 1.0), 0.6, 0.5)
	var eye := _material("nurse_eye", Color(0.98, 0.30, 0.82), Color(1.0, 0.20, 0.78, 1.0), 2.6, 0.4)
	var limb := _material("nurse_limb", Color(0.34, 0.25, 0.37))
	# 躯干（沿 -Z 伸展的爬行身）
	_box(root, "Torso", Vector3(0.44, 0.36, 1.05), Vector3(0.0, 0.95, 0.10), dress)
	_box(root, "Apron", Vector3(0.46, 0.05, 0.62), Vector3(0.0, 1.15, 0.05), apron)
	_box(root, "Hip", Vector3(0.40, 0.32, 0.34), Vector3(0.0, 0.92, 0.62), dress_dark)
	# 头 + 头发 + 护士帽
	_box(root, "Neck", Vector3(0.14, 0.14, 0.20), Vector3(0.0, 1.02, -0.48), skin)
	_box(root, "Head", Vector3(0.30, 0.30, 0.30), Vector3(0.0, 1.08, -0.66), skin)
	_box(root, "Hair", Vector3(0.32, 0.26, 0.16), Vector3(0.0, 1.10, -0.50), hair)
	_box(root, "NurseCap", Vector3(0.36, 0.10, 0.32), Vector3(0.0, 1.28, -0.66), cap)
	_box(root, "CapCrossV", Vector3(0.055, 0.02, 0.16), Vector3(0.0, 1.335, -0.66), cross)
	_box(root, "CapCrossH", Vector3(0.16, 0.02, 0.055), Vector3(0.0, 1.335, -0.66), cross)
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		_sphere(root, "Eye" + tag, 0.04, Vector3(side * 0.07, 1.10, -0.815), eye)
	# 四条爬行肢体：前臂两条 + 后腿两条，每侧两段折线撑到“地面”（倒挂时贴顶）
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		var shoulder := Vector3(side * 0.24, 1.00, -0.36)
		var elbow := Vector3(side * 0.56, 0.72, -0.74)
		var hand := Vector3(side * 0.62, 0.05, -0.96)
		_segment(root, "ArmUpper" + tag, shoulder, elbow, 0.115, limb)
		_segment(root, "ArmLower" + tag, elbow, hand, 0.10, dress_dark)
		_sphere(root, "Hand" + tag, 0.09, hand, skin)
		var hip := Vector3(side * 0.20, 0.92, 0.58)
		var knee := Vector3(side * 0.58, 0.68, 0.86)
		var foot := Vector3(side * 0.66, 0.05, 1.02)
		_segment(root, "LegUpper" + tag, hip, knee, 0.125, dress_dark)
		_segment(root, "LegLower" + tag, knee, foot, 0.105, limb)
		_sphere(root, "Foot" + tag, 0.09, foot, dress_dark)
	if ceiling:
		set_ceiling_hang(root, true)
	return root


## 白盒护士的局部爬行姿态。调用方拥有移动、挂墙方向和相位，不驱动头部转向。
## 使用原长的两节肢体求关节位置，脚掌支撑时贴面，摆动时离面抬起。
static func pose_crawl(model: Node3D, phase: float, amount: float = 1.0) -> void:
	if not is_instance_valid(model) or not model.has_node("ArmUpperL"):
		return
	var weight := clampf(amount, 0.0, 1.0)
	var rise := 0.035 * weight * sin(2.0 * phase)
	var sway := 0.026 * weight * sin(phase)
	var body := Vector3(sway, rise, 0.0)
	var pelvis := Vector3(-sway, 0.65 * rise, 0.0)
	(model.get_node("Torso") as Node3D).position = Vector3(0, 0.95, 0.10) + body
	(model.get_node("Apron") as Node3D).position = Vector3(0, 1.15, 0.05) + body
	(model.get_node("Hip") as Node3D).position = Vector3(0, 0.92, 0.62) + pelvis
	for index in 4:
		var arm := index < 2
		var side := -1.0 if index % 2 == 0 else 1.0
		var tag := "L" if side < 0.0 else "R"
		var limb := "Arm" if arm else "Leg"
		var upper := model.get_node(limb + "Upper" + tag) as Node3D
		var lower := model.get_node(limb + "Lower" + tag) as Node3D
		var tip := model.get_node(("Hand" if arm else "Foot") + tag) as Node3D
		var root := Vector3(side * 0.24, 1.00, -0.36) if arm else Vector3(side * 0.20, 0.92, 0.58)
		var bend := Vector3(side * 0.56, 0.72, -0.74) if arm else Vector3(side * 0.58, 0.68, 0.86)
		var end := Vector3(side * 0.62, 0.05, -0.96) if arm else Vector3(side * 0.66, 0.05, 1.02)
		if weight > 0.0:
			var a := root.distance_to(bend)
			var b := bend.distance_to(end)
			var beat := side if arm else -side
			var lift := maxf(0.0, beat * sin(phase))
			root += body if arm else pelvis
			end += Vector3(0.0, lift * lift * 0.19, beat * cos(phase) * 0.17) * weight
			var axis := (end - root).normalized()
			var reach := minf(a + b - 0.0001, root.distance_to(end))
			end = root + axis * reach
			var along := (a * a - b * b + reach * reach) / (2.0 * reach)
			var across := sqrt(maxf(0.0, a * a - along * along))
			bend = root + axis * along + (bend - root).slide(axis).normalized() * across
		upper.position = (root + bend) * 0.5
		upper.quaternion = Quaternion(Vector3.UP, (bend - root).normalized())
		lower.position = (bend + end) * 0.5
		lower.quaternion = Quaternion(Vector3.UP, (end - bend).normalized())
		tip.position = end


## 天花板倒挂：绕 Z 轴翻 180°，模型原点（原本的地面接触面）变为贴顶面，身体悬在下方。
static func set_ceiling_hang(node: Node3D, enabled: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	var yaw := node.rotation.y
	if enabled:
		node.rotation = Vector3(0.0, yaw, PI)
	else:
		node.rotation = Vector3(0.0, yaw, 0.0)


## 把简模挂到正式 Enemy3D 上：隐藏原 FormalNormal/程序化外壳（Avatar 节点），保留玩法对象、碰撞、血条、AI 与掉落。
## simple_kind: "zombie" | "nurse"。返回挂上的简模节点（失败返回 null）。
static func attach_to_enemy(enemy: Node3D, simple_kind: String, model_scale := 1.0) -> Node3D:
	if enemy == null or not is_instance_valid(enemy):
		return null
	if simple_kind != "zombie" and simple_kind != "nurse":
		return null
	var existing := enemy.get_node_or_null(ZOMBIE_NODE_NAME) as Node3D
	if existing == null:
		existing = enemy.get_node_or_null(NURSE_NODE_NAME) as Node3D
	if existing != null:
		return existing
	var avatar_node: Variant = enemy.get("avatar")
	if avatar_node is Node3D:
		var avatar := avatar_node as Node3D
		avatar.visible = false
		avatar.set_process(false)
	var model: Node3D = build_patient_zombie() if simple_kind == "zombie" else build_monster_nurse(false)
	model.scale = Vector3.ONE * model_scale
	enemy.add_child(model)
	enemy.set_meta(META_SIMPLE_KIND, simple_kind)
	return model


static func simple_kind_for_enemy_kind(enemy_kind: String) -> String:
	if enemy_kind == "ranged_caster":
		return "nurse"
	if enemy_kind == "melee_chaser":
		return "zombie"
	return ""
