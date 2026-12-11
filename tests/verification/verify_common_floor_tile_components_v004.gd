extends Node
## 战局区块通用组件库 09 地板组件（floor_tile_5m）契约验收（无渲染）。
## 文件名沿用 v004 批次号。
##
## ## v007（2026-12-10）改了本门禁的四组期望值
## v007 把两块地砖从「20 个输出网格的细节几何 + 共享色盘」换成
## 「单块薄盒 + 外链 PBR 贴图」，是业主指定的**形态推翻**，不是资产劣化。
## 因此下面四组期望值随之改写，理由逐条写在对应位置：
##   · `visual_thickness` 0.056/0.056 → 全厚 0.056/0.081（薄盒视觉=碰撞，见 _check_geometry）
##   · `triangles` 2188/2248 → 12（细节进贴图，见 _check_visual）
##   · 共享色盘断言只对独立装饰件保留（地砖改走 PBR 贴图，见 _count_triangles）
##   · `supersedes` v005 → v006（版本链实际值）
## 仍然有效的断言一律不动：元数据、原点/朝向、包围盒 XZ、自报尺寸与实测一致、
## 碰撞盒尺寸与中心、旧包装复用母版 GLB、独立检修装饰无碰撞。
##
## 本门禁**不**验 PBR 贴图通道与外链（那是 `verify_floor_tile_pbr_material` 的职责），
## 只验「承重、摆位、包装复用」这条老契约在换形态后依然成立。

const PALETTE_PATH := "res://assets/art/shared/palette/设施低亮多巴胺色盘_10x10_512.png"
const EPS := 0.0015
const VERSION := "v007"
const RUNTIME_DIR := "res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m"
const LEGACY_DIR := "res://assets/art/environments/tower_zones/expedition/runtime/common_components/floor_tile_flush"
const DECOR_PATH := "res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_service_decor/floor_service_decor_root_top3d.tscn"

const CASES := [
	{
		"slug": "floor_tile_r01_c01",
		"asset_id": "ENV-BATTLE-COMMON-FLOOR-TILE-R01-C01",
		"footprint": 5.0,
		"thickness": 0.056,
		# v007：薄盒视觉厚度等于结构厚度（v006 及以前是 0.056，装饰层另计）。
		"visual_thickness": 0.056,
		"legacy_slug": "floor_tile_flush_c01",
		"triangles": 12,
	},
	{
		"slug": "floor_tile_r01_c02",
		"asset_id": "ENV-BATTLE-COMMON-FLOOR-TILE-R01-C02",
		"footprint": 5.0,
		"thickness": 0.081,
		# v007：v006 的格栅被拆出后视觉只到 0.056（顶面比走面低 25mm），
		# 薄盒补足到全厚，砖顶面正好落在行走面 Y=0。
		"visual_thickness": 0.081,
		"legacy_slug": "floor_tile_flush_c02",
		"triangles": 12,
	},
]

## 本组件沿用 L 型转角 v005 包装的写法，顺带确认该包装仍可解析。
const REFERENCE_L_CORNER := "res://assets/art/environments/base_facility_3d/runtime/env_base99_corner_l_5m/env_base99_corner_l_5m_root_top3d.tscn"

## 运行时塔楼楼板口径（TowerFloorStage3D 常量）。v005 起底板铺满整格，
## 缝隙口径为 0（v004 及以前是 4.94m 底板 + 0.06m 缝）。
const RUNTIME_GRID_UNIT := 5.0
const RUNTIME_FLOOR_THICKNESS := 0.30
const EXPECTED_TILE_GAP := 0.0


func _ready() -> void:
	var failures: Array[String] = []
	print("=== battle common floor tile component contract (%s) ===" % VERSION)
	if load(REFERENCE_L_CORNER) == null:
		failures.append("L 型转角 v005 包装无法解析，地板组件继承的包装写法已失效")
	if not _near(RUNTIME_GRID_UNIT - 5.0, EXPECTED_TILE_GAP):
		failures.append("地砖留缝口径漂移：期望 %.3fm" % EXPECTED_TILE_GAP)
	for case in CASES:
		await _check_case(case, failures)
	_check_decor(failures)
	if failures.is_empty():
		print("COMMON_FLOOR_TILE_COMPONENTS_V004_OK: 地砖承重不变、旧包装复用新版视觉、独立装饰无阻挡")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


func _near(a: float, b: float) -> bool:
	return absf(a - b) <= EPS


func _check_case(case: Dictionary, failures: Array[String]) -> void:
	var slug := str(case["slug"])
	print("--- %s ---" % slug)
	var scene_path := "%s/%s_root_top3d.tscn" % [RUNTIME_DIR, slug]
	var packed := load(scene_path) as PackedScene
	if packed == null:
		failures.append("%s 包装场景加载失败：%s" % [slug, scene_path])
		return
	var inst := packed.instantiate() as Node3D
	add_child(inst)
	await get_tree().process_frame
	_check_metadata(inst, case, failures)
	_check_geometry(inst, case, failures)
	_check_visual(inst, case, failures)
	_check_collision(inst, case, failures)
	var legacy_path := "%s/%s_root_top3d.tscn" % [LEGACY_DIR, case["legacy_slug"]]
	var legacy_scene := load(legacy_path) as PackedScene
	if legacy_scene == null:
		failures.append("%s 兼容包装加载失败" % legacy_path)
	else:
		var legacy := legacy_scene.instantiate() as Node3D
		var legacy_model := legacy.get_node_or_null("ImportedModel")
		var master_model := inst.get_node_or_null("ImportedModel")
		if legacy_model == null or master_model == null or legacy_model.scene_file_path.is_empty() or legacy_model.scene_file_path != master_model.scene_file_path:
			failures.append("%s 旧包装没有复用母版 GLB" % slug)
		var legacy_case := case.duplicate()
		legacy_case["footprint"] = 4.94
		_check_collision(legacy, legacy_case, failures)
		if not _near(float(legacy.get_meta("snap_to_walk_plane_offset_m", 0.0)), -float(case["thickness"])):
			failures.append("%s 旧包装落位偏移被改变" % slug)
		legacy.free()
	inst.queue_free()


func _check_metadata(inst: Node3D, case: Dictionary, failures: Array[String]) -> void:
	var slug := str(case["slug"])
	_expect_meta(inst, slug, "asset_id", str(case["asset_id"]), failures)
	_expect_meta(inst, slug, "asset_version", VERSION, failures)
	_expect_meta(inst, slug, "origin_contract", "bottom_center", failures)
	_expect_meta(inst, slug, "forward_axis", "-Z", failures)
	_expect_meta(inst, slug, "collision_owner", "self", failures)
	_expect_meta(inst, slug, "collision_policy", "embedded_box_bottom_center", failures)
	# v007：版本链实际值是 v006（v006 → v007）。
	_expect_meta(inst, slug, "supersedes", "v006", failures)
	# 地板把「整层拼装口径」放在 runtime_floor_composition，绝不能占用基线键 runtime_instantiation。
	_expect_meta(inst, slug, "runtime_instantiation", "per_instance_prefab", failures)
	_expect_meta(inst, slug, "runtime_floor_composition", "multi_mesh_ab_chessboard", failures)
	if not inst.has_meta("carries_room_art_from"):
		failures.append("%s 缺少 metadata/carries_room_art_from" % slug)
	elif not str(inst.get_meta("carries_room_art_from")).contains("entry_safe_room/v006"):
		failures.append("%s carries_room_art_from = %s，期望指向 entry_safe_room/v006" % [
			slug, inst.get_meta("carries_room_art_from")
		])
	if not inst.has_meta("snap_to_walk_plane_offset_m"):
		failures.append("%s 缺少 metadata/snap_to_walk_plane_offset_m，接入方无从得知落位偏移" % slug)
	elif not _near(
		float(inst.get_meta("snap_to_walk_plane_offset_m")),
		-float(case["thickness"])
	):
		failures.append("%s 落位偏移 %.4f 与结构厚度不一致" % [slug, float(inst.get_meta("snap_to_walk_plane_offset_m"))])


func _check_geometry(inst: Node3D, case: Dictionary, failures: Array[String]) -> void:
	var slug := str(case["slug"])
	var bounds := _local_bounds(inst)
	if bounds.size == Vector3.ZERO:
		failures.append("%s 没有可用的可视网格" % slug)
		return
	var size := bounds.size
	var footprint := float(case["footprint"])
	if not _near(size.x, footprint) or not _near(size.z, footprint):
		failures.append("%s XZ = %.4f x %.4f，期望 %.2f" % [slug, size.x, size.z, footprint])
	# 可视顶面 = 结构厚度 + 装饰层，必须等于实测值（并美术后这一项比 v003 更高）。
	if not _near(size.y, float(case["visual_thickness"])):
		failures.append("%s 可视厚度 = %.4f，期望 %.4f（结构 %.3f + 装饰）" % [
			slug, size.y, float(case["visual_thickness"]), float(case["thickness"])
		])
	if absf(bounds.position.y) > EPS:
		failures.append("%s 底面 Y = %.4f，期望 0.0（底面中心原点）" % [slug, bounds.position.y])
	if absf(bounds.position.x + bounds.end.x) > EPS or absf(bounds.position.z + bounds.end.z) > EPS:
		failures.append("%s XZ 未相对原点居中：x[%.4f,%.4f] z[%.4f,%.4f]" % [
			slug, bounds.position.x, bounds.end.x, bounds.position.z, bounds.end.z
		])
	# 场景自报尺寸必须与实测一致。
	if not inst.has_meta("visual_bounds_size_m"):
		failures.append("%s 缺少 metadata/visual_bounds_size_m" % slug)
	else:
		var declared: Vector3 = inst.get_meta("visual_bounds_size_m")
		if not _near(declared.x, size.x) or not _near(declared.y, size.y) or not _near(declared.z, size.z):
			failures.append("%s 自报 visual_bounds_size_m = %v，实测 %v，二者不符" % [slug, declared, size])


func _check_visual(inst: Node3D, case: Dictionary, failures: Array[String]) -> void:
	var slug := str(case["slug"])
	# v007：细节几何（压边 / 拼缝 / 标识 / 磨损 / 格栅）全部改由 PBR 贴图承担，
	# 可视几何只剩单块薄盒。这里断言「只允许一个可视网格」——
	# v006 及以前有 20 个输出网格，任何一件回来都说明格栅/装饰被重新塞进了母版
	# （它们该住在 floor_service_decor 里，那会造成双重细节与双重三角面）。
	var mesh_count := 0
	for value in inst.find_children("*", "MeshInstance3D", true, false):
		if (value as MeshInstance3D).mesh != null:
			mesh_count += 1
	if mesh_count != 1:
		failures.append("%s 可视网格数为 %d，v007 应为单块薄盒（1 个）" % [slug, mesh_count])
	# 地砖改走 PBR 贴图，不再要求共享色盘（require_palette = false）。
	var triangles := _count_triangles(
		inst.find_children("*", "MeshInstance3D", true, false), slug, failures, false
	)
	if triangles != int(case["triangles"]):
		failures.append("%s 清理后的网格三角面为 %d，期望 %d（细节已进贴图）" % [
			slug, triangles, int(case["triangles"])
		])


## `require_palette`：v007 起地砖材质换成外链 PBR 贴图，不再绑共享色盘；
## 独立检修装饰件仍走色盘，所以这条断言改成按调用方决定，而不是整体删除。
func _count_triangles(
	meshes: Array[Node], label: String, failures: Array[String], require_palette := true
) -> int:
	var triangles := 0
	for value in meshes:
		var mesh := (value as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			failures.append("%s 缺少导入的 ArrayMesh" % label)
			continue
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s) as BaseMaterial3D
			if m == null or m.albedo_texture == null:
				failures.append("%s 第 %d 面无 albedo 贴图" % [label, s])
			elif require_palette and (
				m.albedo_texture.resource_path != PALETTE_PATH
				or m.texture_filter != BaseMaterial3D.TEXTURE_FILTER_NEAREST
				or m.texture_repeat
			):
				failures.append("%s 第 %d 面材质未绑定最近邻公共色盘" % [label, s])
			var count := mesh.surface_get_array_index_len(s)
			if count == 0:
				count = mesh.surface_get_array_len(s)
			triangles += int(count / 3.0)
	return triangles


func _check_decor(failures: Array[String]) -> void:
	var packed := load(DECOR_PATH) as PackedScene
	if packed == null:
		failures.append("独立地面检修装饰无法加载")
		return
	var decor := packed.instantiate() as Node3D
	var nodes := decor.find_children("*", "", true, false)
	nodes.append(decor)
	for node in nodes:
		if node is CollisionObject3D or node is CollisionShape3D or node is CollisionPolygon3D \
				or node is NavigationRegion3D or node is NavigationObstacle3D or node.get_script() != null:
			failures.append("独立地面检修装饰含碰撞、导航或脚本：%s" % node.name)
	_expect_meta(decor, "检修装饰", "collision_owner", "none", failures)
	var large := decor.find_child("GrateWithHatch", true, false) as MeshInstance3D
	var small := decor.find_child("SmallGrate", true, false) as MeshInstance3D
	if large == null or small == null:
		failures.append("独立装饰需要保留两种原始造型")
	else:
		if not large.visible or small.visible:
			failures.append("独立装饰默认只应显示大格栅＋方盖")
		for variant in [large, small]:
			var mesh_node := variant as MeshInstance3D
			if mesh_node.mesh == null:
				failures.append("检修装饰缺少网格：%s" % mesh_node.name)
				continue
			var box := _relative_transform(mesh_node, decor) * mesh_node.mesh.get_aabb()
			if not _near(box.position.y, 0.0) or not _near(box.get_center().x, 0.0) or not _near(box.get_center().z, 0.0):
				failures.append("%s 未以底面中心为原点" % mesh_node.name)
		var triangles := _count_triangles(decor.find_children("*", "MeshInstance3D", true, false), "检修装饰", failures)
		if triangles != 1200:
			failures.append("独立装饰需保留原 1200 个三角面，实得 %d" % triangles)
	decor.free()


func _check_collision(inst: Node3D, case: Dictionary, failures: Array[String]) -> void:
	var slug := str(case["slug"])
	var shape_node := _first_collision_shape(inst)
	if shape_node == null:
		failures.append("%s 内嵌碰撞缺失（collision_owner=self 要求自带碰撞）" % slug)
		return
	var box := shape_node.shape as BoxShape3D
	if box == null:
		failures.append("%s CollisionShape3D.shape 不是 BoxShape3D" % slug)
		return
	var footprint := float(case["footprint"])
	var thickness := float(case["thickness"])
	if (
		not _near(box.size.x, footprint)
		or not _near(box.size.z, footprint)
		or not _near(box.size.y, thickness)
	):
		failures.append("%s 碰撞盒 = %v，期望 %.2f x %.3f x %.2f（按结构，不随装饰变）" % [
			slug, box.size, footprint, thickness, footprint
		])
	var center := shape_node.transform.origin
	if not _near(center.y, thickness * 0.5):
		failures.append("%s 碰撞盒中心 Y = %.4f，期望 %.4f（与底面中心原点齐平）" % [slug, center.y, thickness * 0.5])


func _expect_meta(
	inst: Node3D,
	slug: String,
	key: String,
	expected: String,
	failures: Array[String]
) -> void:
	if not inst.has_meta(key):
		failures.append("%s 缺少 metadata/%s" % [slug, key])
	elif String(inst.get_meta(key)) != expected:
		failures.append("%s metadata/%s = %s，期望 %s" % [slug, key, inst.get_meta(key), expected])


func _local_bounds(root: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for mesh_value in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_value as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var local := _relative_transform(mesh_instance, root)
		var mesh_aabb := mesh_instance.mesh.get_aabb()
		var corners := PackedVector3Array()
		for index in 8:
			corners.append(local * mesh_aabb.get_endpoint(index))
		var box := AABB(corners[0], Vector3.ZERO)
		for point in corners:
			box = box.expand(point)
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds


func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D()
	var current: Node3D = node
	while current != null and current != ancestor:
		result = current.transform * result
		current = current.get_parent() as Node3D
	return result


func _first_collision_shape(node: Node) -> CollisionShape3D:
	if node is CollisionShape3D:
		return node as CollisionShape3D
	for child in node.get_children():
		var found := _first_collision_shape(child)
		if found != null:
			return found
	return null
