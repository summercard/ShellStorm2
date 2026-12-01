extends Node
## 只验宝箱 Prefab 与动画导入，不进入奖励、Tween 或拟态 AI 链路。

const ASSET_DIR := "res://assets/art/items_weapons/props/reward_chests/"
const BASE_DIMENSIONS := Vector3(1.45, 1.18, 1.40)
const MATERIAL_ROLES := RewardChestVisual3D.MATERIAL_ROLES
const ANIMATION_CONTRACT := [
	"land", "open", "mimic_transform", "mimic_idle", "mimic_walk", "mimic_shoot_lr", "mimic_pounce",
	"mimic_swallow", "mimic_chew", "mimic_spit", "mimic_recover", "mimic_hit", "mimic_death",
]
const POSE_EPS := 0.003

var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _ready() -> void:
	var normal_bounds := _verify_variant("normal", 1.0)
	var advanced_bounds := _verify_variant("advanced", 1.2)
	_check((advanced_bounds.position - normal_bounds.position * 1.2).length() < 0.015
		and (advanced_bounds.size - normal_bounds.size * 1.2).length() < 0.015,
		"高级箱实际闭合包络不是普通箱等比 ×1.2")
	_verify_legacy_palette()
	_finish()


func _verify_variant(tier: String, geometry_scale: float) -> AABB:
	var stem := "prp_reward_chest_" + tier
	var packed := load(ASSET_DIR + "runtime/" + stem + "_root_top3d.tscn") as PackedScene
	_check(packed != null, tier + " Prefab 无法加载")
	if packed == null:
		return AABB()
	var root := packed.instantiate() as RewardChestVisual3D
	var peer := packed.instantiate() as RewardChestVisual3D
	_check(root != null and peer != null, tier + " 根节点不是 RewardChestVisual3D")
	if root == null or peer == null:
		return AABB()
	add_child(root)
	add_child(peer)
	_check(root.get_meta("asset_id", "") == "PRP-3D-REWARD-CHEST-" + tier.to_upper(), tier + " AssetID 不匹配")
	_check(root.get_meta("asset_version", "") == "v004" and root.get_meta("package_metadata", "") == "v004", tier + " 包版本不是 v004")
	_check(root.get_meta("front_axis", "") == "+Z" and root.get_meta("up_axis", "") == "+Y", tier + " 坐标轴约定不符")
	_check(root.get_meta("animation_contract", []) == ANIMATION_CONTRACT and root.get_meta("material_roles", []) == MATERIAL_ROLES,
		tier + " 材质或动画元数据与约定不符")
	_check(root.scale.is_equal_approx(Vector3.ONE) and root.get_meta("root_scale_contract", Vector3.ZERO) == Vector3.ONE,
		tier + " 包装根缩放不为 1")
	var dimensions := BASE_DIMENSIONS * geometry_scale
	var declared: Vector3 = root.get_meta("dimensions_m", Vector3.ZERO)
	_check(declared.is_equal_approx(dimensions) and root.get_meta("source_geometry_dimensions_m", Vector3.ZERO) == BASE_DIMENSIONS
		and is_equal_approx(float(root.get_meta("geometry_scale", 0.0)), geometry_scale), tier + " 声明包络或几何倍率不符")
	var model := root.get_node_or_null("ImportedModel") as Node3D
	_check(model != null and model.scene_file_path == ASSET_DIR + "components/" + stem + "_visual_top3d.glb", tier + " 未引用稳定 GLB 路径")
	_check(root.visual_root != null and root.lid_pivot != null and root.glow != null,
		tier + " 缺少 ChestVisual / LidPivot / ChestGlow 句柄")
	var bounds := AABB()
	if model != null and root.visual_root != null and root.lid_pivot != null and root.glow != null:
		_check(model.scale.is_equal_approx(Vector3.ONE) and root.visual_root.scale.is_equal_approx(Vector3.ONE), tier + " 导入节点或 Tween 视觉根缩放不为 1")
		_check(root.visual_root.is_ancestor_of(root.lid_pivot) and root.visual_root.is_ancestor_of(root.glow), tier + " 盖子或奖励灯不在 ChestVisual 子树中")
		_check((root.visual_root.global_transform.affine_inverse() * root.lid_pivot.global_position).z < 0.0,
			tier + " 后铰链不在 -Z，箱体正向疑似错误")
		_check(absf(root.lid_pivot.rotation_degrees.x) < 1.0 and not root.glow.visible, tier + " 默认不是闭盖、奖励灯隐藏姿态")
		bounds = _closed_bounds(root)
		# 旋转子件的局部 AABB 合并后会略大于设计包络；同几何的高级箱另做精确倍率检查。
		var deviation := (bounds.size - dimensions).abs()
		_check(maxf(deviation.x, maxf(deviation.y, deviation.z)) < 0.08 * geometry_scale,
			tier + " 实际闭合包络偏离设计：" + str(bounds))
		_verify_materials(tier, root, peer)
		_verify_animations(tier, root, model)
	print("REWARD_CHEST_ASSET %s id=%s dimensions=%s bounds=%s root_scale=%s" % [tier, root.get_meta("asset_id", ""), declared, bounds, root.scale])
	root.queue_free()
	peer.queue_free()
	return bounds


func _closed_bounds(root: RewardChestVisual3D) -> AABB:
	var bounds := AABB()
	var to_root := root.global_transform.affine_inverse()
	for node in root.visual_root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh != null and mesh.is_visible_in_tree():
			var box := (to_root * mesh.global_transform) * mesh.get_aabb()
			bounds = bounds.merge(box) if bounds.has_volume() else box
	return bounds


func _verify_materials(tier: String, root: RewardChestVisual3D, peer: RewardChestVisual3D) -> void:
	var surfaces: Array[Dictionary] = []
	var materials: Dictionary = {}
	for node in root.visual_root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var peer_mesh := peer.get_node_or_null(root.get_path_to(mesh)) as MeshInstance3D
		if mesh.mesh == null:
			continue
		_check(peer_mesh != null and mesh.mesh == peer_mesh.mesh, tier + " 同一 Prefab 的实例未共享 Mesh：" + str(mesh.name))
		if peer_mesh == null:
			continue
		for index in range(mesh.mesh.get_surface_count()):
			var source := mesh.mesh.surface_get_material(index) as StandardMaterial3D
			var local := mesh.get_surface_override_material(index) as StandardMaterial3D
			var other := peer_mesh.get_surface_override_material(index) as StandardMaterial3D
			if source == null or local == null or other == null:
				_check(false, tier + " 缺少导入材质或实例覆写：" + str(mesh.name))
				continue
			var role := String(source.resource_name)
			_check(role in MATERIAL_ROLES, tier + " 未识别 flat RGB 材质角色：" + role)
			_check(local != source and other != source and local != other, tier + " 材质未按实例隔离：" + role)
			_check(local.albedo_texture == null and local.albedo_color.is_equal_approx(source.albedo_color), tier + " 默认 RGB 被覆盖：" + role)
			if materials.has(role):
				_check(materials[role] == local, tier + " 同角色表面未共用实例覆写：" + role)
			materials[role] = local
			surfaces.append({"role": role, "local": local, "source": source, "peer": other,
				"albedo": source.albedo_color, "emission": source.emission, "emission_enabled": source.emission_enabled})
	for role in MATERIAL_ROLES:
		_check(materials.has(role), tier + " 缺少材质角色：" + role)
	var shell := materials.get(RewardChestVisual3D.SHELL) as StandardMaterial3D
	var emitter := materials.get(RewardChestVisual3D.EMITTER) as StandardMaterial3D
	var reward := materials.get(RewardChestVisual3D.OPEN_GLOW) as StandardMaterial3D
	if shell == null or emitter == null or reward == null:
		return
	_check(root.body_material == shell and root.trim_material == emitter and root.glow_material == reward
		and root.glow.get_active_material(0) == reward and emitter != reward, tier + " 宿主材质句柄或奖励灯隔离不符")
	var armor := materials.get(RewardChestVisual3D.ARMOR) as StandardMaterial3D
	if armor != null:
		var armor_color := armor.albedo_color
		var emitter_color := emitter.albedo_color
		_check((armor_color.b > armor_color.r and emitter_color.b > emitter_color.r) if tier == "normal"
			else (armor_color.r > armor_color.b and emitter_color.r > emitter_color.g and emitter_color.g > emitter_color.b), tier + " 普通蓝或高级红金默认配色不符")
	var body_tint := Color(0.72, 0.74, 0.76)
	var trim_tint := body_tint.darkened(0.28)
	var accent := Color(0.97, 0.54, 0.16)
	var emitter_emission := emitter.emission
	root.set_quality_accent(accent)
	_check(emitter.emission.is_equal_approx(emitter_emission) and reward.emission.is_equal_approx(accent.lightened(0.25)), tier + " 品质光污染箱体发光件或未设置奖励灯")
	root.apply_flat_tint(body_tint, trim_tint)
	root.refresh_handles()
	_check(root.body_material == shell and root.glow_material == reward, tier + " refresh_handles 替换了宿主已持有的材质")
	for entry in surfaces:
		var local := entry["local"] as StandardMaterial3D
		var source := entry["source"] as StandardMaterial3D
		var other := entry["peer"] as StandardMaterial3D
		var expected: Color = entry["albedo"]
		match entry["role"]:
			RewardChestVisual3D.SHELL: expected = body_tint
			RewardChestVisual3D.ARMOR, RewardChestVisual3D.EMITTER: expected = trim_tint
			RewardChestVisual3D.OPEN_GLOW: expected = body_tint.lightened(0.35)
		_check(local.albedo_texture == null and local.albedo_color.is_equal_approx(expected), tier + " 救援平涂未命中全部表面：" + str(entry["role"]))
		_check(source.albedo_color.is_equal_approx(entry["albedo"]) and other.albedo_color.is_equal_approx(entry["albedo"])
			and source.emission.is_equal_approx(entry["emission"]) and other.emission.is_equal_approx(entry["emission"])
			and source.emission_enabled == entry["emission_enabled"] and other.emission_enabled == entry["emission_enabled"],
			tier + " 救援平涂污染源材质或另一实例：" + str(entry["role"]))
	_check(not emitter.emission_enabled and reward.emission_enabled and reward.emission.is_equal_approx(body_tint.lightened(0.35)), tier + " 救援箱外灯未关闭或奖励灯不是独立冷白")
	root.set_opened_visual_state(accent, 5.0)
	_check(root.glow.visible and not peer.glow.visible and not emitter.emission_enabled and is_equal_approx(reward.emission_energy_multiplier, 5.0), tier + " 开箱发光影响了外灯或另一箱")
	root.glow.hide()


func _verify_animations(tier: String, root: RewardChestVisual3D, model: Node3D) -> void:
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check(player != null, tier + " GLB 未导入 AnimationPlayer")
	if player == null:
		return
	_check(not player.is_playing() and player.autoplay.is_empty(), tier + " 导入动画自动播放，会抢宿主 Tween")
	var track_root := player.get_node_or_null(player.root_node)
	_check(track_root != null, tier + " AnimationPlayer 根路径无效")
	if track_root == null:
		return
	var nodes := root.visual_root.find_children("*", "Node3D", true, false)
	nodes.push_front(root.visual_root)
	var rest := _pose(nodes)
	var endpoints: Dictionary = {}
	for clip: String in ANIMATION_CONTRACT:
		var label := tier + "/" + clip
		_check(player.has_animation(clip), label + " 缺少导入动作")
		if not player.has_animation(clip):
			continue
		var anim := player.get_animation(clip)
		var first_key := INF
		var last_key := -INF
		for index in range(anim.get_track_count()):
			var path := anim.track_get_path(index)
			_check(track_root.get_node_or_null(NodePath(path.get_concatenated_names())) != null, label + " 轨道节点不存在：" + str(path))
			var count := anim.track_get_key_count(index)
			if count > 0:
				first_key = minf(first_key, anim.track_get_key_time(index, 0))
				last_key = maxf(last_key, anim.track_get_key_time(index, count - 1))
		_check(anim.length > 0.0 and absf(first_key) <= 0.04 and absf(last_key - anim.length) <= 0.04, label + " 缺少有效时长或首尾关键帧")
		if clip == "mimic_transform":
			_check(absf(anim.length - 1.4) <= 0.035 and is_equal_approx(float(root.get_meta("mimic_transform_seconds", 0.0)), 1.4), label + " 变形时长不是约 1.4 秒")
		player.play(clip, 0.0)
		player.seek(0.0, true)
		var first := _pose(nodes)
		var first_y := root.visual_root.position.y
		var first_z := root.visual_root.position.z
		var first_lid := root.lid_pivot.rotation_degrees.x
		var moved := false
		var peak_y := first_y
		for step in range(1, 13):
			# 循环片段避开精确末时刻回卷到首帧，仍采样末姿态。
			var sample_time := minf(anim.length * float(step) / 12.0, anim.length - 0.0001)
			player.seek(sample_time, true)
			moved = moved or not _poses_match(first, _pose(nodes))
			peak_y = maxf(peak_y, root.visual_root.position.y)
		_check(moved, label + " 首尾及中间采样未见姿态变化")
		var last := _pose(nodes)
		var last_lid := root.lid_pivot.rotation_degrees.x
		match clip:
			"land":
				_check(first_y - root.visual_root.position.y > 0.10 and _poses_match(last, rest), label + " 未落回闭箱静止姿态")
			"open":
				_check(_poses_match(first, rest) and last_lid < -80.0, label + " 首帧非闭盖或末帧未开盖")
			"mimic_transform":
				_check(_poses_match(first, rest) and last_lid < -15.0, label + " 未从闭箱变成拟态张口姿势")
			"mimic_idle", "mimic_walk":
				_check(_poses_match(first, last), label + " 循环首尾姿态不连续")
				_check(first_lid < -36.0 and last_lid < -36.0, label + " 展开姿态盖子遮住牙排")
				if clip == "mimic_walk":
					var left := model.find_child("Foot_L", true, false) as Node3D
					var right := model.find_child("Foot_R", true, false) as Node3D
					_check(left != null and right != null, label + " 缺左右脚")
					if left != null and right != null:
						player.seek(anim.length * 0.25, true)
						var lift_a := left.position.y - right.position.y
						player.seek(anim.length * 0.75, true)
						var lift_b := left.position.y - right.position.y
						_check(lift_a * lift_b < -0.012 and root.visual_root.position.is_equal_approx(first[0].origin), label + " 没有交替抬脚或走路带根位移")
			"mimic_pounce":
				_check(peak_y - first_y > 0.08 and root.visual_root.position.z - first_z > 0.10, label + " 未向 +Z 扑出并抬离地面")
			"mimic_shoot_lr":
				_verify_shoot_order(label, player, model, anim.length)
			"mimic_death":
				var lid_index := nodes.find(root.lid_pivot)
				_check(first[lid_index].origin.distance_to(last[lid_index].origin) > 0.12, label + " 盖子未脱离")
		endpoints[clip] = Vector2(first_lid, last_lid)
		player.stop(true)
		for i in range(nodes.size()):
			(nodes[i] as Node3D).transform = rest[i]
	var chain := ["mimic_transform", "mimic_pounce", "mimic_swallow", "mimic_chew", "mimic_spit", "mimic_recover", "mimic_idle"]
	for i in range(1, chain.size()):
		if endpoints.has(chain[i - 1]) and endpoints.has(chain[i]):
			var previous: Vector2 = endpoints[chain[i - 1]]
			var following: Vector2 = endpoints[chain[i]]
			_check(absf(previous.y - following.x) < 3.0, "%s %s → %s 盖子首尾姿态跳变" % [tier, chain[i - 1], chain[i]])


func _verify_shoot_order(label: String, player: AnimationPlayer, model: Node3D, length: float) -> void:
	var left := model.find_child("BarrelRotor_L", true, false) as Node3D
	var right := model.find_child("BarrelRotor_R", true, false) as Node3D
	_check(left != null and right != null, label + " 缺少左右炮管节点")
	if left == null or right == null:
		return
	player.seek(0.0, true)
	var left_start := left.quaternion
	var right_start := right.quaternion
	player.seek(length * 0.35, true)
	var left_early := left.quaternion.angle_to(left_start)
	var right_early := right.quaternion.angle_to(right_start)
	player.seek(length * 0.85, true)
	_check(left_early > 0.20 and right_early < 0.15 and right.quaternion.angle_to(right_start) > 0.20,
		label + " 左右炮管未在同一 clip 内依次启动")


func _pose(nodes: Array[Node]) -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	for node in nodes:
		transforms.append((node as Node3D).transform)
	return transforms


func _poses_match(a: Array[Transform3D], b: Array[Transform3D]) -> bool:
	for i in range(a.size()):
		var left := a[i]
		var right := b[i]
		if (left.origin.distance_to(right.origin) > POSE_EPS
			or left.basis.x.distance_to(right.basis.x) > POSE_EPS
			or left.basis.y.distance_to(right.basis.y) > POSE_EPS
			or left.basis.z.distance_to(right.basis.z) > POSE_EPS):
			return false
	return true


func _verify_legacy_palette() -> void:
	var root := RewardChestVisual3D.new()
	var model := Node3D.new()
	model.name = "ImportedModel"
	root.add_child(model)
	for entry in [["ChestBody", "02_legacy_body"], ["ChestTrim", "01_legacy_trim"], ["ChestGlow", "04_legacy_glow"]]:
		var mesh := MeshInstance3D.new()
		mesh.name = entry[0]
		var box := BoxMesh.new()
		var material := StandardMaterial3D.new()
		material.resource_name = entry[1]
		box.material = material
		mesh.mesh = box
		model.add_child(mesh)
	add_child(root)
	_check(root.body_material != null and root.trim_material != null and root.glow_material != null, "v001 回滚材质句柄缺失")
	if root.body_material != null and root.trim_material != null and root.glow_material != null:
		_check(root.body_material.albedo_texture == RewardChestVisual3D.PALETTE and root.trim_material.albedo_texture == RewardChestVisual3D.PALETTE, "v001 回滚未绑定设施色盘")
		root.apply_flat_tint(Color.LIGHT_GRAY, Color.GRAY)
		_check(root.body_material.albedo_texture == null and root.body_material.albedo_color.is_equal_approx(Color.LIGHT_GRAY)
			and root.trim_material.albedo_color.is_equal_approx(Color.GRAY), "v001 回滚材质不能继续使用平涂接口")
	root.queue_free()


func _finish() -> void:
	if failures.is_empty():
		print("REWARD_CHEST_ASSET_PROBE_OK v004 路径、尺寸、逐实例换色、v001 回滚材质及全部动画姿态通过")
		get_tree().quit(0)
		return
	print("REWARD_CHEST_ASSET_PROBE_FAIL count=%d" % failures.size())
	for message in failures:
		print("  - %s" % message)
	get_tree().quit(1)
