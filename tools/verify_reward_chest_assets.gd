extends Node
## 只验宝箱 Prefab 与动画导入，不进入奖励、Tween 或拟态 AI 链路。

const ASSET_DIR := "res://assets/art/items_weapons/props/reward_chests/"
const BASE_DIMENSIONS := Vector3(1.45, 1.18, 1.40)
const MATERIAL_ROLES := RewardChestVisual3D.MATERIAL_ROLES
const CLIP_FRAMES := {
	"land": 24, "open": 58, "mimic_transform": 84, "mimic_idle": 108, "mimic_walk": 60,
	"mimic_shoot_lr": 72, "mimic_pounce": 33, "mimic_swallow": 18, "mimic_chew": 48,
	"mimic_spit": 31, "mimic_recover": 21, "mimic_hit": 26, "mimic_death": 75,
}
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
	_check(root.get_meta("asset_version", "") == "v005" and root.get_meta("package_metadata", "") == "v005", tier + " 包版本不是 v005")
	_check(root.get_meta("skeleton_id", "") == "SKEL-MIMIC-CHEST-001" and root.get_meta("animation_driver", "") == "Skeleton3D + Skin + bone Actions", tier + " 骨骼动画元数据不符")
	_check(root.get_meta("front_axis", "") == "+Z" and root.get_meta("up_axis", "") == "+Y", tier + " 坐标轴约定不符")
	_check(root.get_meta("animation_contract", []) == CLIP_FRAMES.keys() and root.get_meta("material_roles", []) == MATERIAL_ROLES,
		tier + " 材质或动画元数据与约定不符")
	_check(root.scale.is_equal_approx(Vector3.ONE) and root.get_meta("root_scale_contract", Vector3.ZERO) == Vector3.ONE,
		tier + " 包装根缩放不为 1")
	var dimensions := BASE_DIMENSIONS * geometry_scale
	var declared: Vector3 = root.get_meta("dimensions_m", Vector3.ZERO)
	_check(declared.is_equal_approx(dimensions) and root.get_meta("source_geometry_dimensions_m", Vector3.ZERO) == BASE_DIMENSIONS
		and is_equal_approx(float(root.get_meta("geometry_scale", 0.0)), geometry_scale), tier + " 声明包络或几何倍率不符")
	var model := root.get_node_or_null("ImportedModel") as Node3D
	_check(model != null and model.scene_file_path == ASSET_DIR + "components/" + stem + "_visual_top3d.glb", tier + " 未引用稳定 GLB 路径")
	var lid := root.socket_node(&"LidPivot")
	_check(root.visual_root != null and lid != null and root.glow != null, tier + " 缺少视觉根、铰链骨或奖励灯")
	var bounds := AABB()
	if model != null and lid != null and root.glow != null:
		_check(model.scale.is_equal_approx(Vector3.ONE), tier + " 导入节点缩放不为 1")
		_check(model.is_ancestor_of(lid) and model.is_ancestor_of(root.glow), tier + " 铰链或奖励灯不在视觉子树中")
		_check((model.global_transform.affine_inverse() * root.socket_world_position(lid)).z < 0.0, tier + " 后铰链不在 -Z")
		_check(absf(root.lid_open_degrees()) < 1.0 and not root.glow.visible, tier + " 默认不是闭盖、奖励灯隐藏姿态")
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


func _verify_animations(tier: String, visual: RewardChestVisual3D, model: Node3D) -> void:
	var rig := visual.skeleton
	var player := visual.animation_player
	_check(player != null and rig != null and model != null, tier + " 缺少正式骨架或播放器")
	if player == null or rig == null or model == null:
		return
	var root_bone := rig.find_bone(&"Root")
	var rock := rig.find_bone(&"ChestVisual")
	var left := rig.find_bone(&"Foot_L")
	var right := rig.find_bone(&"Foot_R")
	var lid := rig.find_bone(&"LidPivot")
	var barrel_l := rig.find_bone(&"BarrelRotor_L")
	var barrel_r := rig.find_bone(&"BarrelRotor_R")
	_check(rig.get_bone_count() == 23 and root_bone >= 0 and rock >= 0 and lid >= 0
		and left >= 0 and right >= 0 and barrel_l >= 0 and barrel_r >= 0, tier + " 骨架契约不符")
	if root_bone < 0 or rock < 0 or lid < 0 or left < 0 or right < 0 or barrel_l < 0 or barrel_r < 0:
		return
	var clip_names := Array(player.get_animation_list())
	clip_names.sort()
	var expected := CLIP_FRAMES.keys()
	expected.sort()
	_check(clip_names == expected and player.autoplay.is_empty(), tier + " 剪辑集合不符或启用了自动播放")
	var track_root := player.get_node(player.root_node)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	_check(meshes.size() == 2, tier + " 本体和内灯应为两份蒙皮网格")
	var samples: Array[Dictionary] = []
	var triangles := 0
	for node in meshes:
		var mesh := node as MeshInstance3D
		_check(_valid_skin(mesh, rig), tier + " 网格未绑定到正式 Skeleton3D：" + String(mesh.name))
		if not _valid_skin(mesh, rig):
			continue
		var measured := _collect_skin(mesh, rig, samples)
		_check(measured > 0, tier + " 无效顶点权重、bind 或三角拓扑：" + String(mesh.name))
		triangles += measured
	_check(triangles == 51988 and not samples.is_empty(), tier + " 权重检查或三角面数失败")
	# Negative controls target the same predicates protecting the real import.
	var dummy_mesh := MeshInstance3D.new()
	_check(not _valid_skin(dummy_mesh, rig), "缺失 Skin 的反例未被拒绝")
	dummy_mesh.free()
	var dummy_clip := Animation.new()
	var bad_track := dummy_clip.add_track(Animation.TYPE_POSITION_3D)
	dummy_clip.track_set_path(bad_track, track_root.get_path_to(rig))
	_check(not _bone_track(dummy_clip, bad_track, track_root, rig), "本体节点轨道的反例未被拒绝")
	var rest_pose := _pose(rig)
	var endpoints := {}
	for clip: String in CLIP_FRAMES:
		var label := tier + "/" + clip
		if not player.has_animation(clip):
			continue
		var anim := player.get_animation(clip)
		_check(absf(anim.length - float(CLIP_FRAMES[clip]) / 60.0) < 0.001 and anim.get_track_count() > 0, label + " 剪辑时长或轨道错误")
		var loop := Animation.LOOP_LINEAR if clip in ["mimic_idle", "mimic_walk", "mimic_chew"] else Animation.LOOP_NONE
		_check(anim.loop_mode == loop, label + " Godot 导入循环标记错误")
		for track in anim.get_track_count():
			_check(_bone_track(anim, track, track_root, rig), label + " 本体动作用了非骨骼轨道：" + str(anim.track_get_path(track)))
		visual.play_clip(clip)
		var first := _pose(rig)
		var first_skin := _skin_positions(rig, samples)
		var max_motion := 0.0
		var peak_y := first[rock].origin.y
		for step in range(1, 13):
			visual.seek_clip(clip, minf(anim.length * float(step) / 12.0, anim.length - 0.00001))
			var pose := _pose(rig)
			var points := _skin_positions(rig, samples)
			for i in points.size():
				max_motion = maxf(max_motion, points[i].distance_to(first_skin[i]))
			peak_y = maxf(peak_y, pose[rock].origin.y)
			_check(pose[root_bone].is_equal_approx(rest_pose[root_bone]) and visual.transform.is_equal_approx(Transform3D.IDENTITY)
				and model.transform.is_equal_approx(Transform3D.IDENTITY), label + " 驱动了静止 Root 或场景根")
		_check(max_motion > 0.002, label + " 剪辑没带动实际 Skin 顶点")
		var last := _pose(rig)
		endpoints[clip] = [first, last]
		match clip:
			"land":
				_check(first[rock].origin.y - last[rock].origin.y > 0.10 and _poses_match(last, rest_pose), label + " 未落回闭箱")
			"open":
				_check(_poses_match(first, rest_pose) and absf(visual.lid_open_degrees() + 104.0) < 0.5, label + " 开盖首末姿不符")
				visual.seek_clip(clip, 0.730)
				_check(visual.lid_open_degrees() <= -119.0, label + " 弹盖缺失过冲")
			"mimic_transform":
				_check(_poses_match(first, rest_pose) and visual.lid_open_degrees() < -36.0, label + " 未从闭箱露齿")
				for hold in [[28,34], [54,61], [70,76]]:
					visual.seek_clip(clip, (float(hold[0]) - 1.0) / 60.0)
					var start := _pose(rig)
					visual.seek_clip(clip, (float(hold[1]) - 1.0) / 60.0)
					_check(_poses_match(start, _pose(rig)), label + " 机械锁止不静止：" + str(hold))
			"mimic_idle", "mimic_walk", "mimic_chew":
				_check(_poses_match(first, last), label + " 循环首尾不连续")
				if clip == "mimic_walk":
					visual.seek_clip(clip, anim.length * 0.25)
					var lift_a := rig.get_bone_global_pose(left).origin.y - rig.get_bone_global_pose(right).origin.y
					visual.seek_clip(clip, anim.length * 0.75)
					var lift_b := rig.get_bone_global_pose(left).origin.y - rig.get_bone_global_pose(right).origin.y
					_check(lift_a * lift_b < -0.012, label + " 没有左右交替抬脚")
			"mimic_pounce":
				_check(peak_y - first[rock].origin.y > 0.08 and last[rock].origin.z - first[rock].origin.z > 0.10, label + " 扑出朝向或高度不符")
			"mimic_shoot_lr":
				visual.seek_clip(clip, anim.length * 0.35)
				var l_angle := _bone_angle(first[barrel_l], rig.get_bone_global_pose(barrel_l))
				var r_early := _bone_angle(first[barrel_r], rig.get_bone_global_pose(barrel_r))
				visual.seek_clip(clip, anim.length * 0.85)
				_check(l_angle > 0.20 and r_early < 0.15 and _bone_angle(first[barrel_r], rig.get_bone_global_pose(barrel_r)) > 0.20, label + " 左右炮管动作失序")
			"mimic_death":
				_check(first[lid].origin.distance_to(last[lid].origin) > 0.12, label + " 箱盖未散开")
				_verify_death_support(label, rig, samples)
	var chain := ["mimic_transform", "mimic_pounce", "mimic_swallow", "mimic_chew", "mimic_spit", "mimic_recover", "mimic_idle"]
	for i in range(1, chain.size()):
		if endpoints.has(chain[i - 1]) and endpoints.has(chain[i]):
			_check(_poses_match(endpoints[chain[i - 1]][1], endpoints[chain[i]][0]), "%s %s → %s 骨姿跳变" % [tier, chain[i - 1], chain[i]])


func _valid_skin(mesh: MeshInstance3D, rig: Skeleton3D) -> bool:
	return mesh.mesh != null and mesh.skin != null and mesh.skin.get_bind_count() == rig.get_bone_count() \
		and mesh.get_node_or_null(mesh.skeleton) == rig


func _bone_track(anim: Animation, track: int, target_root: Node, rig: Skeleton3D) -> bool:
	var path := anim.track_get_path(track)
	return anim.track_get_type(track) in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D] \
		and path.get_subname_count() == 1 and (path.get_name_count() == 0 and target_root == rig
			or target_root.get_node_or_null(NodePath(path.get_concatenated_names())) == rig) \
		and rig.find_bone(path.get_subname(0)) >= 0 and anim.track_get_key_count(track) > 0


func _collect_skin(mesh: MeshInstance3D, rig: Skeleton3D, samples: Array[Dictionary]) -> int:
	var skin := mesh.skin
	var bone_by_bind := PackedInt32Array()
	for bind in skin.get_bind_count():
		var bone_name := skin.get_bind_name(bind)
		var bone := rig.find_bone(bone_name) if not bone_name.is_empty() else skin.get_bind_bone(bind)
		if bone < 0 or bone >= rig.get_bone_count():
			return 0
		bone_by_bind.append(bone)
	var point_by_bone := {}
	var faces := 0
	for surface in mesh.mesh.get_surface_count():
		var arrays := mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if weights.size() != 4 * vertices.size() or bones.size() != weights.size() or indices.size() % 3 != 0:
			return 0
		@warning_ignore("integer_division")
		faces += indices.size() / 3
		for i in vertices.size():
			var joint := -1
			for influence in range(i * 4, i * 4 + 4):
				if is_zero_approx(weights[influence]):
					continue
				if joint != -1 or not is_equal_approx(weights[influence], 1.0):
					return 0
				joint = bones[influence]
			if joint < 0 or joint >= bone_by_bind.size():
				return 0
			var bone := bone_by_bind[joint]
			var point := skin.get_bind_pose(joint) * vertices[i]
			# Keep a bounded, spatially distributed sample for every bind. All weights were checked above.
			if not point_by_bone.has(bone):
				point_by_bone[bone] = [point, point, point, point, point, point]
			var extrema: Array = point_by_bone[bone]
			for axis in 3:
				if point[axis] < extrema[2 * axis][axis]:
					extrema[2 * axis] = point
				if point[axis] > extrema[2 * axis + 1][axis]:
					extrema[2 * axis + 1] = point
	for bone: int in point_by_bone:
		for local: Vector3 in point_by_bone[bone]:
			samples.append({"bone": bone, "point": local})
	return faces


func _skin_positions(rig: Skeleton3D, samples: Array[Dictionary]) -> PackedVector3Array:
	var result := PackedVector3Array()
	for sample in samples:
		result.append(rig.get_bone_global_pose(sample["bone"]) * (sample["point"] as Vector3))
	return result


func _verify_death_support(label: String, rig: Skeleton3D, samples: Array[Dictionary]) -> void:
	var names := ["BodyServo", "LidPivot", "LockLatch", "Shoulder_L", "Shoulder_R", "Leg_L", "Leg_R", "Foot_L", "Foot_R", "Carapace_L", "Carapace_R"]
	var floor_y := INF
	for p in _skin_positions(rig, samples):
		floor_y = minf(floor_y, p.y)
	_check(floor_y >= -0.005 and floor_y < 0.02, label + " 死亡末帧未贴地")
	for bone_name in names:
		_check(rig.find_bone(bone_name) >= 0, label + " 缺散架骨 " + bone_name)


func _pose(rig: Skeleton3D) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for index in rig.get_bone_count():
		result.append(rig.get_bone_global_pose(index))
	return result


func _bone_angle(a: Transform3D, b: Transform3D) -> float:
	return a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())


func _poses_match(a: Array[Transform3D], b: Array[Transform3D]) -> bool:
	for i in a.size():
		if a[i].origin.distance_to(b[i].origin) > POSE_EPS or _bone_angle(a[i], b[i]) > POSE_EPS \
			or a[i].basis.get_scale().distance_to(b[i].basis.get_scale()) > POSE_EPS:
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
		print("REWARD_CHEST_ASSET_PROBE_OK v005 稳定路径、尺寸、Skeleton3D+Skin、逐实例换色及全部骨骼剪辑通过")
		get_tree().quit(0)
		return
	print("REWARD_CHEST_ASSET_PROBE_FAIL count=%d" % failures.size())
	for message in failures:
		print("  - %s" % message)
	get_tree().quit(1)
