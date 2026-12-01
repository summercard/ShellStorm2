extends Node
## 2026-10-04：远景楼只按用户手工布局。禁止旧环带或程序城市叠加。
## 比较已保存编辑源与正式运行场景；不写回、不自动补楼、不约束手工环距。

const SOURCE_PATH := "res://scenes/open_world_layout_edit/open_world_chunk_layout_edit.tscn"
const WEST_CHUNK := "open_world_chunk_square_100x101"
const WEST_CHUNK_OLD_ORIGIN := Vector3(-110.0, -40.0, 0.0)
const WEST_CHUNK_SHIFT := Vector3(-30.0, 0.0, 0.0)
const CITY_CHUNKS_PATH := "Blocks/Rooftop/CrossTowerRoute/LandscapeFoundation/AuthoredCityChunks"
var _failures: Array[String] = []

func _world_transform(node: Node3D) -> Transform3D:
	var result := node.transform
	var parent := node.get_parent()
	while parent != null:
		if parent is Node3D:
			result = (parent as Node3D).transform * result
		parent = parent.get_parent()
	return result

func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)

func _ready() -> void:
	var source_hash := FileAccess.get_sha256(SOURCE_PATH)
	var source := (load(SOURCE_PATH) as PackedScene).instantiate()
	var tower := (load("res://scenes/TowerDescent3D.tscn") as PackedScene).instantiate()
	if not tower.has_method("generate_through_floor_for_test"):
		push_error("正式场景脚本未加载，无法运行景观探针")
		source.free()
		tower.free()
		get_tree().quit(2)
		return
	tower.set("test_mode", true)
	tower.set("run_seed_override", 990095)
	add_child(tower)
	var west_only := "--west-chunk-only" in OS.get_cmdline_user_args()
	if west_only:
		_expect(bool(tower.call("generate_through_floor_for_test", 98)), "未能装配 98F 办公室楼梯")
	for frame in range(120):
		await get_tree().process_frame
		if frame == 11 or frame == 119:
			_verify(tower, source, frame + 1, west_only)
	_expect(source_hash == FileAccess.get_sha256(SOURCE_PATH), "检查期间编辑源发生变化，请停止编辑后重测")
	source.free()
	tower.queue_free()
	await get_tree().process_frame
	if _failures.is_empty():
		if west_only:
			print("PROBE_WEST_CHUNK_OK 目标楼群逐栋与编辑源一致，已向世界 -X 移 30m 并让开楼梯井")
		else:
			print("PROBE_CITY_LAYOUT_OK 手工布局逐件一致；旧环带和程序城市均未生成")
	else:
		for message in _failures:
			print("PROBE_CITY_LAYOUT_FAIL: ", message)
	get_tree().quit(0 if _failures.is_empty() else 1)

func _verify(tower: Node, source: Node, frame: int, west_only: bool) -> void:
	var atmosphere := tower.get_node_or_null("TowerAtmosphere3D")
	_expect(atmosphere != null, "缺少环境控制器")
	if atmosphere != null:
		_expect(not bool(atmosphere.get("legacy_city_silhouette_enabled")), "正式入口启用了旧城市")
		var legacy_layout: Array = atmosphere.call("get_city_layout")
		_expect(legacy_layout.is_empty(), "旧城市摆位表应为空")
	_expect(tower.find_children("RooftopCityBelow", "Node3D", true, false).is_empty(), "旧环带节点被生成")
	var chunks := tower.get_node_or_null(CITY_CHUNKS_PATH)
	_expect(chunks != null, "缺少正式手工布局节点")
	if chunks == null:
		return
	_expect(chunks.get_parent().get_node_or_null("ProceduralCity500") == null, "不允许程序城市叠加")
	if west_only:
		_verify_west_chunk(tower, source, chunks, frame)
		return
	var count := 0
	var buildings := 0
	var meshes := 0
	for child in source.get_children():
		if not child is Node3D or not child.has_meta("chunk_id"):
			continue
		count += 1
		var actual := chunks.get_node_or_null(NodePath(str(child.name))) as Node3D
		_expect(actual != null, "缺少区块 " + str(child.name))
		if actual == null:
			continue
		_expect(child.scene_file_path == actual.scene_file_path, "区块资源不同 " + str(child.name))
		_expect(_world_transform(child).is_equal_approx(actual.global_transform), "区块世界变换不同 " + str(child.name))
		_expect(child.visible == actual.visible, "区块可见性覆盖不同 " + str(child.name))
		for building in child.get_node("buildings").get_children():
			buildings += 1
			var actual_building := actual.get_node_or_null(child.get_path_to(building)) as Node3D
			_expect(actual_building != null, "缺少楼栋 " + str(building.name))
			if actual_building != null:
				_expect(_world_transform(building).is_equal_approx(actual_building.global_transform), "楼栋世界变换不同 " + str(building.name))
		for mesh in child.find_children("*", "MeshInstance3D", true, false):
			meshes += 1
			var actual_mesh := actual.get_node_or_null(child.get_path_to(mesh)) as Node3D
			_expect(actual_mesh != null, "缺少网格 " + str(mesh.name))
			if actual_mesh != null:
				_expect(_world_transform(mesh).is_equal_approx(actual_mesh.global_transform), "网格世界变换不同 " + str(mesh.name))
	_expect(count == chunks.get_child_count(), "存在未授权区块或区块缺失")
	print("CITY_LAYOUT frame=%d chunks=%d buildings=%d meshes=%d failures=%d legacy_city=absent" % [frame, count, buildings, meshes, _failures.size()])

func _verify_west_chunk(tower: Node, source: Node, chunks: Node, frame: int) -> void:
	var authored := source.get_node_or_null(WEST_CHUNK) as Node3D
	var actual := chunks.get_node_or_null(WEST_CHUNK) as Node3D
	_expect(authored != null and actual != null, "编辑源或正式场景缺少目标西侧楼群")
	if authored == null or actual == null:
		return
	var delta := actual.global_position - WEST_CHUNK_OLD_ORIGIN
	_expect(delta.is_equal_approx(WEST_CHUNK_SHIFT), "目标楼群世界位移不是 (-30, 0, 0)：%s" % delta)
	_expect(authored.scene_file_path == actual.scene_file_path, "目标楼群模板不一致")
	_expect(_world_transform(authored).is_equal_approx(actual.global_transform), "目标楼群编辑与正式变换不一致")
	_expect(authored.visible == actual.visible and actual.visible, "目标楼群未保持可见")
	var meshes := actual.find_children("*", "MeshInstance3D", true, false)
	_expect(meshes.size() == 24, "目标区块应仍含 24 栋楼")
	if meshes.is_empty():
		return
	var bounds := AABB()
	for i in range(meshes.size()):
		var mesh := meshes[i] as MeshInstance3D
		var source_mesh := authored.get_node_or_null(actual.get_path_to(mesh)) as MeshInstance3D
		_expect(source_mesh != null and _world_transform(source_mesh).is_equal_approx(mesh.global_transform),
			"目标楼栋编辑与正式变换不一致：%s" % mesh.name)
		var box := mesh.global_transform * mesh.get_aabb()
		bounds = box if i == 0 else bounds.merge(box)
	_expect(actual.find_children("*", "CollisionObject3D", true, false).is_empty(), "目标楼群应保持纯视觉用途")
	var floor_index := Block00MasterOfficeLayout3D.FLOOR_INDEX
	var stage := tower._floor_stages.get(floor_index) as Node3D
	var well_visual := tower.get_node_or_null("Blocks/Stairs/OfficeNorthPassage/ImportedStairwellRooftop12M") if stage != null else null
	var layout: Dictionary = tower.call("_office_north_passage_layout", floor_index)
	_expect(well_visual != null and layout.has("well"), "缺少 98F 正式楼梯井")
	if well_visual == null or not layout.has("well"):
		return
	var well: Rect2 = layout["well"]
	var well_lo := stage.to_global(Vector3(well.position.x, 0.0, well.position.y))
	var well_hi := stage.to_global(Vector3(well.end.x, 0.0, well.end.y))
	var well_xz := Rect2(Vector2(well_lo.x, well_lo.z), Vector2(well_hi.x - well_lo.x, well_hi.z - well_lo.z))
	var old_bounds := AABB(bounds.position - WEST_CHUNK_SHIFT, bounds.size)
	var new_xz := Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
	var old_xz := Rect2(new_xz.position - Vector2(WEST_CHUNK_SHIFT.x, WEST_CHUNK_SHIFT.z), new_xz.size)
	var clearance := well_xz.position.x - new_xz.end.x
	_expect(clearance > 0.0, "目标楼群东缘未在楼梯井西缘之外")
	print("WEST_CHUNK frame=%d buildings=%d old=%s new=%s delta=%s well_xz=%s old_xz_overlap=%s new_xz_overlap=%s clearance_x=%.3f" % [
		frame, meshes.size(), old_bounds, bounds, delta, well_xz, old_xz.intersects(well_xz),
		new_xz.intersects(well_xz), clearance])
