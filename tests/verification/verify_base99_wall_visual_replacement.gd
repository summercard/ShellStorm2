extends Node
## 基地99/100层Blender模块：验证99F普通墙圈及阁楼北窗、100层中庭、
## 可编辑楼板/楼梯、可行走坡面，以及原有门功能没有被表现替换破坏。

const WALL_SCENE: PackedScene = preload(
	"res://assets/art/environments/base_facility_3d/runtime/env_base99_wall_plain_5x12/env_base99_wall_plain_5x12_root_top3d.tscn"
)
const BASE_SHARED_PALETTE: Texture2D = preload(
	"res://assets/art/shared/palette/设施低亮多巴胺色盘_10x10_512.png"
)
const BASE_FIXTURE_GLOW := preload("res://src/world3d/BaseFixtureGlow3D.gd")
const BASE_PERIMETER_WALL_ASSET_IDS := [
	"ENV-BASE99-WALL-PLAIN-5X12",
	"ENV-BASE99-WALL-DOOR-5X12",
	"ENV-BASE99-WALL-WINDOW-5X12",
	"ENV-TOWER-CORNER-L-5M",
]


func _ready() -> void:
	var failures: Array[String] = []
	_validate_standalone_wall(failures)
	await _validate_facility_shell(failures)
	if failures.is_empty():
		print("BASE99_MODULAR_ASSET_INTEGRATION_PASS")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	print("BASE99_MODULAR_ASSET_INTEGRATION_FAIL: %s" % " | ".join(failures))
	get_tree().quit(1)


func _validate_standalone_wall(failures: Array[String]) -> void:
	var wall := WALL_SCENE.instantiate()
	add_child(wall)
	var meshes := wall.find_children("*", "MeshInstance3D", true, false)
	if meshes.size() != 1:
		failures.append("普通墙PackedScene不是单一整合视觉网格")
	else:
		var mesh_instance := meshes[0] as MeshInstance3D
		var bounds := mesh_instance.global_transform * mesh_instance.mesh.get_aabb()
		if not bounds.size.is_equal_approx(Vector3(5.0, 11.9, 0.36)):
			failures.append("普通墙视觉包围盒不是5×11.9×0.36m: %s" % bounds.size)
		if not is_equal_approx(bounds.position.y, 0.0):
			failures.append("普通墙底部原点没有落在y=0: %s" % bounds.position.y)
		if mesh_instance.mesh.get_surface_count() != 2:
			failures.append("普通墙没有保留两种PaletteUV材质表面")
	if not wall.find_children("*", "CollisionObject3D", true, false).is_empty():
		failures.append("普通墙视觉PackedScene意外携带玩法碰撞")
	if not bool(wall.get_meta("visual_only", false)):
		failures.append("普通墙PackedScene缺少visual_only契约")
	wall.queue_free()


func _validate_facility_shell(failures: Array[String]) -> void:
	var packed := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := packed.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = 990095
	add_child(tower)
	await get_tree().process_frame
	await get_tree().physics_frame
	var facility := (tower.get("_room_by_id") as Dictionary).get("facility") as DungeonRoom3D
	if facility == null:
		failures.append("未生成99层基地房间")
	else:
		var snapshot := facility.get_room_snapshot()
		if int(snapshot.get("base99_floor_plain_instance_count", 0)) != 0:
			failures.append("基地旧普通地板MultiMesh仍在运行时生成")
		if int(snapshot.get("base99_floor_rivet_instance_count", 0)) != 0:
			failures.append("基地旧铆钉地板MultiMesh仍在运行时生成")
		if int(snapshot.get("base99_wall_plain_instance_count", 0)) != 13:
			failures.append("99层外圈应仅用一段窗墙替换原14段普通墙中的一段")
		_validate_base99_loft_window(facility, snapshot, failures)
		if int(snapshot.get("base99_wall_door_module_count", 0)) != 2:
			failures.append("基地带门墙不是2个独立模块")
		if int(snapshot.get("base100_upper_shell_count", 0)) != 1:
			failures.append("基地缺少独立可编辑的100层上层围护与封顶Prefab")
		if int(snapshot.get("base100_wall_plain_instance_count", 0)) != 2:
			failures.append("100层上层围护残留的99层普通墙不是北面2块")
		# 2026-09-20：东西南三面 17 块墙与 24m 封顶 36 格换成天台参考组件库 v002。
		# 换墙后 base99 plain 只剩北面 2 块（上面那条），必须靠下面四条断言确认新件真到位。
		if int(snapshot.get("base100_rooftop_room_wall_count", 0)) != 17:
			failures.append("100层东西南三面天台v002房间标准墙不是17块")
		if int(snapshot.get("base100_rooftop_roof_corner_count", 0)) != 4:
			failures.append("24米封顶天台v002角板不是4块")
		if int(snapshot.get("base100_rooftop_roof_edge_count", 0)) != 16:
			failures.append("24米封顶天台v002边缘板不是16块")
		if int(snapshot.get("base100_rooftop_roof_full_count", 0)) != 16:
			failures.append("24米封顶天台v002完整板不是16块")
		if int(snapshot.get("base100_wall_window_instance_count", 0)) != 4:
			failures.append("100层北墙窗墙不是中间4块")
		if int(snapshot.get("base100_wall_door_instance_count", 0)) != 1:
			failures.append("100层东墙侧向门墙不是1块")
		if int(snapshot.get("base100_roof_tile_count", 0)) != 36:
			failures.append("24米封顶不是6×6共36块5米模块")
		if int(snapshot.get("base100_structure_collision_count", 0)) != 1:
			failures.append("100层上层围护没有独立连续结构碰撞")
		if int(snapshot.get("base99_door_lift_count", 0)) != 3:
			failures.append("基地两扇原有门与阁楼天台门没有全部使用正式滑升门视觉")
		var rooftop_door := facility.find_child("BaseRooftopTransitDoor", true, false) as RoomDoor3D
		if rooftop_door == null or str(rooftop_door.get_meta("door_role", "")) != "base_rooftop_transit":
			failures.append("100层东侧门洞没有组合既有Godot天台门")
		var expected_doors := {facility.get_door_node("west"): "room_edge",
			facility.get_door_node("east"): "room_edge", rooftop_door: "rooftop_transit"}
		var base_bindings := 0
		for binding: Dictionary in tower.call("_get_configured_base_door_bindings"):
			if binding.get("owner_room_id") != "facility":
				continue
			base_bindings += 1
			var door := binding.get("door") as RoomDoor3D
			if door == null or binding.get("mode") != expected_doors.get(door):
				failures.append("基地门交互绑定错误：%s" % str(binding))
			else:
				expected_doors.erase(door)
		if base_bindings != 3 or not expected_doors.is_empty():
			failures.append("基地西门、东门与天台门须分别注册到同一交互分发器")
		if int(snapshot.get("base99_mezzanine_count", 0)) != 0:
			failures.append("基地仍保留旧二层阁楼结构实例")
		if int(snapshot.get("base99_stair_l_count", 0)) != 1:
			failures.append("基地原有西北L型楼梯被改变")
		if int(snapshot.get("base99_stair_exterior_count", 0)) != 0:
			failures.append("基地仍保留旧二楼外门小楼梯")
		if int(snapshot.get("base99_camera_stair_slab_count", 0)) != 0:
			failures.append("基地仍保留旧阁楼或楼梯摄像机净空阻挡")
		if int(snapshot.get("tower_door_wall_module_count", 0)) != 2:
			failures.append("两个带门墙的模块数量被改变")
		# 4个DungeonRoom功能碰撞根 + 4个布置层Blender视觉根。
		if int(snapshot.get("tower_corner_module_count", 0)) != 8:
			failures.append("四个L型墙角的视觉/功能双层数量被改变")
		if (snapshot.get("door_snapshots", []) as Array).size() != 2:
			failures.append("基地两个门的运行时快照数量被改变")
		_validate_base_scene_shadow_policy(facility, failures)
		_validate_base_perimeter_wall_palette(facility, failures)
		_validate_base100_upper_shell(facility, failures)
		_validate_legacy_structures_removed(facility, failures)
		_validate_base_atrium(tower, failures)
		await _validate_base99_door_contract(facility, failures)
	tower.queue_free()
	await get_tree().process_frame


func _validate_base99_loft_window(facility: DungeonRoom3D, snapshot: Dictionary, failures: Array[String]) -> void:
	var window := facility.get_node_or_null("Base99PrologueLoftWindowWall") as Node3D
	if int(snapshot.get("base99_wall_window_instance_count", 0)) != 1 or window == null:
		failures.append("99层应仅有一段阁楼窗墙")
		return
	if not window.position.is_equal_approx(Vector3(2.5, 0.0, -15.0)) \
			or window.get_meta("tower_wall_direction", "") != "north" \
			or window.get_meta("asset_id", "") != "ENV-BASE99-WALL-WINDOW-5X12":
		failures.append("99层阁楼窗未命中北墙的正式5m槽位")
	if not bool(window.get_meta("visual_only", false)) or not window.find_children("*", "CollisionObject3D", true, false).is_empty():
		failures.append("阁楼窗应仅是视觉件，不得自带碰撞")
	var stand := facility.find_child("99FPrologueLoftWindow", true, false) as Marker3D
	var space := facility.get_world_3d().direct_space_state
	if stand == null or not facility.to_local(stand.global_position).is_equal_approx(Vector3(3.2, 6.02, -13.8)):
		failures.append("P2 触发点必须落在窗前阁楼板上，不得贴进墙体")
	else:
		var point := stand.global_position
		var floor_ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.12, point - Vector3.UP * 0.25, 1)
		var floor_hit := space.intersect_ray(floor_ray)
		if floor_hit.is_empty() or (floor_hit.normal as Vector3).dot(Vector3.UP) < 0.95:
			failures.append("P2 窗前锚点没有可站立的同层楼板")
	var wall := facility.get_node_or_null("TowerWallCollision_North_Run") as StaticBody3D
	for x: float in [0.3, 2.5, 4.7]:
		var inner := facility.to_global(Vector3(x, 7.0, -14.4))
		var outer := facility.to_global(Vector3(x, 7.0, -15.6))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(inner, outer, 1))
		if wall == null or hit.get("collider") != wall or (hit.get("normal", Vector3.ZERO) as Vector3).dot(Vector3.BACK) < 0.99:
			failures.append("99层开窗视觉不得移除原连续北墙（x=%.1f）：%s" % [x, hit])


func _validate_base_scene_shadow_policy(root: Node, failures: Array[String]) -> void:
	# Art 根还挂了角色、交互标记和运行时特效；不能将整棵树均当作投影模型。
	var structure := root.get_node_or_null("Art/基地结构组件_可移动旋转")
	if structure != null:
		for mesh: MeshInstance3D in structure.find_children("*", "MeshInstance3D", true, false):
			if mesh is InteractionDot3D:
				continue
			if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				failures.append("基地结构模型没有产生投影: %s" % mesh.name)
	for facility_value in root.find_children("*", "BaseFacility3D", true, false):
		var facility_component := facility_value as BaseFacility3D
		for mesh_value in facility_component.find_children("*", "MeshInstance3D", true, false):
			var mesh := mesh_value as MeshInstance3D
			if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				failures.append("基地设施组件模型没有产生投影: %s/%s" % [facility_component.name, mesh.name])
	var art := root.get_node_or_null("Art")
	if art == null:
		failures.append("无法验收基地灯具外壳的禁投影规则")
		return
	for profile: Dictionary in BASE_FIXTURE_GLOW.FIXTURE_PROFILES:
		var fixture := art.find_child(str(profile.name), true, false)
		var meshes := fixture.find_children("*", "MeshInstance3D", true, false) if fixture != null else []
		if fixture is MeshInstance3D:
			meshes.append(fixture)
		if meshes.is_empty():
			failures.append("灯具外壳投影检查缺少样本：%s" % profile.name)
		for mesh: MeshInstance3D in meshes:
			if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				failures.append("灯具外壳不得在主灯下制造暗斑：%s/%s" % [profile.name, mesh.name])


func _validate_base_perimeter_wall_palette(root: Node, failures: Array[String]) -> void:
	var counts := {}
	for asset_id in BASE_PERIMETER_WALL_ASSET_IDS:
		counts[asset_id] = 0
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		for child in node.get_children():
			pending.append(child)
		var asset_id := str(node.get_meta("asset_id", ""))
		if asset_id not in BASE_PERIMETER_WALL_ASSET_IDS:
			continue
		counts[asset_id] = int(counts[asset_id]) + 1
		var visuals := node.find_children("*", "MeshInstance3D", true, false)
		if node is MultiMeshInstance3D:
			visuals.append(node)
		for visual: GeometryInstance3D in visuals:
			var mesh: Mesh
			if visual is MultiMeshInstance3D:
				var batch := visual as MultiMeshInstance3D
				mesh = batch.multimesh.mesh if batch.multimesh != null else null
			else:
				mesh = (visual as MeshInstance3D).mesh
			if mesh == null or visual.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				failures.append("基地外围墙缺网格或投影: %s/%s" % [asset_id, visual.name])
			if mesh == null:
				continue
			for surface_index in mesh.get_surface_count():
				var material := (visual.material_override if visual.material_override != null else mesh.surface_get_material(surface_index)) as BaseMaterial3D
				if visual is MeshInstance3D:
					material = (visual as MeshInstance3D).get_active_material(surface_index) as BaseMaterial3D
				if material == null or material.albedo_texture != BASE_SHARED_PALETTE:
					failures.append("基地外围墙丢失共享色盘: %s/%s" % [asset_id, visual.name])
				elif material.texture_filter != BaseMaterial3D.TEXTURE_FILTER_NEAREST:
					failures.append("基地外围墙色盘不是最近邻采样: %s/%s" % [asset_id, visual.name])
	for asset_id in BASE_PERIMETER_WALL_ASSET_IDS:
		if int(counts[asset_id]) == 0:
			failures.append("色盘验收未找到基地外围墙资产: %s" % asset_id)


func _validate_base100_upper_shell(facility: DungeonRoom3D, failures: Array[String]) -> void:
	var shell := facility.get_node_or_null(
		"Art/基地结构组件_可移动旋转/100层上层围护与24米封顶"
	) as Node3D
	if shell == null:
		failures.append("可编辑布局tscn缺少100层上层围护与24米封顶")
		return
	var wall_group := shell.get_node_or_null("100层围护墙_可移动旋转")
	var roof_group := shell.get_node_or_null("24米封顶_6x6地砖")
	if wall_group == null or wall_group.get_child_count() != 24:
		failures.append("100层围护墙不是24块独立可编辑模块")
	if roof_group == null or roof_group.get_child_count() != 36:
		failures.append("封顶不是36块独立可编辑地板模块")
	if wall_group != null:
		var north_windows := 0
		for child in wall_group.get_children():
			if str(child.name).begins_with("北墙_") and str(child.name).contains("窗墙"):
				north_windows += 1
				if not is_equal_approx((child as Node3D).position.z, -15.0):
					failures.append("100层窗墙没有位于北侧z=-15")
		if north_windows != 4:
			failures.append("100层北侧窗墙节点数量不是4")
	var collision_body := shell.get_node_or_null("UpperShellStructureCollision") as StaticBody3D
	if collision_body == null:
		failures.append("100层围护/屋顶结构碰撞体缺失")
	else:
		var shapes := collision_body.find_children("*", "CollisionShape3D", true, false)
		if shapes.size() != 9:
			failures.append("100层围护/屋顶结构碰撞片数量不是9: %d" % shapes.size())
		var roof_collision_count := 0
		for shape_value in shapes:
			var shape := shape_value as CollisionShape3D
			if str(shape.get_meta("base100_structure_role", "")) == "roof":
				roof_collision_count += 1
		if roof_collision_count != 1:
			failures.append("24米封顶没有唯一屋顶碰撞")
	for side in ["North", "South"]:
		var camera_proxy := shell.get_node_or_null(
			"UpperShellCameraLowerWall_%s" % side
		) as StaticBody3D
		if camera_proxy == null \
			or not bool(camera_proxy.get_meta("camera_lower_wall", false)) \
			or camera_proxy.collision_layer != GameDesignConfig.COLLISION_LAYER_CAMERA_ONLY:
			failures.append("100层%s围墙缺少仅镜头抬升碰撞代理" % side)
	for mesh_value in shell.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_value as MeshInstance3D
		if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			failures.append("100层围护或封顶没有产生投影: %s" % mesh.name)


func _validate_base99_camera_collisions(root: Node, failures: Array[String]) -> void:
	var roles: Dictionary = {}
	for body_value in root.find_children("*", "StaticBody3D", true, false):
		var body := body_value as StaticBody3D
		if body == null or not bool(body.get_meta("camera_stair_slab", false)):
			continue
		roles[str(body.get_meta("camera_stair_slab_role", ""))] = true
		var shapes := body.find_children("*", "CollisionShape3D", true, false)
		if shapes.is_empty() or (shapes[0] as CollisionShape3D).disabled:
			failures.append("摄像机净空碰撞未启用: %s" % body.name)
	for required_role in ["mezzanine", "l_stair_unified", "exterior_stair"]:
		if not roles.has(required_role):
			failures.append("缺少摄像机净空角色: %s" % required_role)


func _validate_legacy_structures_removed(facility: DungeonRoom3D, failures: Array[String]) -> void:
	var layout := facility.get_node_or_null("Art/基地结构组件_可移动旋转") as Node3D
	if layout == null:
		failures.append("基地结构组件没有进入可编辑美术布局tscn")
		return
	var required_v021 := [
		"V021东墙阁楼主体结构",
		"99层至100层双段伸缩直梯",
		"V021西北贴墙L型楼梯",
		"V021阁楼下方铁皮封闭体",
	]
	if layout.get_child_count() != 9 or layout.get_node_or_null("100层上层围护与24米封顶") == null:
		failures.append("正式布局没有接入完整V021结构资产")
	for node_name in required_v021:
		if layout.get_node_or_null(node_name) == null:
			failures.append("可编辑布局缺少V021结构资产: %s" % node_name)
	var floor_visuals := facility.get_node_or_null("Art/BlenderV021完整地板表现_仅视觉")
	if floor_visuals == null or floor_visuals.get_node_or_null("二层楼中楼地板面层_仅视觉") == null:
		failures.append("接入阁楼结构时误删了Blender V020新增二楼地板表现")


func _validate_walkable_ramp_angles(root: Node, failures: Array[String]) -> void:
	var ramp_count := 0
	for shape_value in root.find_children("*RampShape", "CollisionShape3D", true, false):
		var collision := shape_value as CollisionShape3D
		if collision == null or not collision.shape is BoxShape3D:
			continue
		ramp_count += 1
		var surface_up := collision.basis.y.normalized()
		var angle := acos(clampf(surface_up.dot(Vector3.UP), -1.0, 1.0))
		if angle >= deg_to_rad(44.0):
			failures.append("楼梯坡面超过角色44度可行走上限: %s %.2f度" % [collision.name, rad_to_deg(angle)])
	if ramp_count != 3:
		failures.append("基地两套楼梯应有3段简化可行走坡面，当前%d段" % ramp_count)


func _validate_base_atrium(tower: TowerDescent3D, failures: Array[String]) -> void:
	var stages := tower.get_tower_snapshot().get("floor_stages", []) as Array
	for stage_value in stages:
		var stage := stage_value as Dictionary
		if int(stage.get("floor_index", -1)) != 0:
			continue
		if (
			stage.get("floor_kind") != "rooftop"
			or stage.get("grid_dimensions") != Vector2i(20, 16)
			or stage.get("floor_world_rect") != Rect2(-50, -35, 100, 80)
			or not bool(stage.get("base_99_100_atrium_enabled", false))
			or stage.get("base_99_100_atrium_world_rect") != Rect2(-15, -10, 30, 30)
			or int(stage.get("base_99_100_atrium_tile_count", 0)) != 36
			or stage.get("stair_hole_sides") != ["west"]
			or int(stage.get("tile_count", 0)) != 266
		):
			failures.append("100F 20×16 统一壳体应去掉36格中庭和18格西井口，剩266格")
		var runtime_stages := tower.get("_floor_stages") as Dictionary
		var floor_node := runtime_stages.get(0) as Node3D
		var support := floor_node.get_node_or_null("FloorSupport") as StaticBody3D if floor_node != null else null
		if support == null:
			failures.append("100F 缺失独立楼板承重体")
			return
		var points := {Vector2(0, 5): false, Vector2(-37.5, 15): false, Vector2(22.5, 22.5): true}
		for point: Vector2 in points:
			var origin := floor_node.to_global(Vector3(point.x, 0.20, point.y))
			var query := PhysicsRayQueryParameters3D.create(origin, origin - Vector3.UP * 0.40, 1)
			var hit := floor_node.get_world_3d().direct_space_state.intersect_ray(query)
			if (hit.get("collider") == support) != bool(points[point]):
				failures.append("100F 中庭/西井口或邻接楼板的承重错误: %s" % point)
		return
	failures.append("没有找到100层floor_index=0楼板")


func _walk_player_to(player: Player3D, target: Vector3) -> bool:
	var previous_planar_distance := INF
	var stalled_frames := 0
	for _frame in range(360):
		var offset := target - player.global_position
		var planar := Vector3(offset.x, 0.0, offset.z)
		if planar.length() <= 0.48 and absf(offset.y) <= 0.75:
			player.set_test_move_direction(Vector3.ZERO)
			await get_tree().physics_frame
			return true
		player.set_test_move_direction(planar.normalized())
		await get_tree().physics_frame
		var next_distance := Vector3(target.x - player.global_position.x, 0.0, target.z - player.global_position.z).length()
		if next_distance < previous_planar_distance - 0.006:
			stalled_frames = 0
		else:
			stalled_frames += 1
		previous_planar_distance = next_distance
		if stalled_frames >= 80:
			player.set_test_move_direction(Vector3.ZERO)
			return false
	player.set_test_move_direction(Vector3.ZERO)
	return false


func _validate_exterior_stair_climb(tower: TowerDescent3D, facility: DungeonRoom3D, failures: Array[String]) -> void:
	tower.player.velocity = Vector3.ZERO
	tower.player.global_position = facility.to_global(Vector3(6.64, 5.08, -7.5))
	await get_tree().physics_frame
	if not await _walk_player_to(tower.player, facility.to_global(Vector3(14.85, 12.02, -7.5))):
		failures.append("角色无法从5米楼板沿上行楼梯走向12米门槛: %s" % tower.player.global_position)
	tower.player.set_test_move_direction(Vector3.ZERO)


func _validate_base99_door_contract(
	facility: DungeonRoom3D,
	failures: Array[String]
) -> void:
	var doors := facility.find_children("Door_*", "RoomDoor3D", true, false)
	if doors.size() != 2:
		failures.append("基地滑升门实例不是2个")
		return
	for door_value in doors:
		var door := door_value as RoomDoor3D
		var panel := door.get_node_or_null("DoorPanel") as Node3D
		door.set_open(true, true)
		await get_tree().physics_frame
		var opened := door.get_snapshot()
		if (
			not bool(opened.get("is_open", false))
			or bool(opened.get("blocks_passage", true))
			or panel == null
			or panel.position.y < 4.0
		):
			failures.append("替换门模型后，原滑升动画或通行碰撞失效: %s" % opened)
		door.set_open(false, true)
		await get_tree().physics_frame
		var closed := door.get_snapshot()
		if (
			bool(closed.get("is_open", true))
			or not bool(closed.get("blocks_passage", false))
			or panel == null
			or not is_equal_approx(panel.position.y, 1.25)
		):
			failures.append("替换门模型后，原关门阻挡或位置失效: %s" % closed)
