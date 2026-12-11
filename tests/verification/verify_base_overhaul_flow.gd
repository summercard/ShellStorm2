extends Node
## 5米基地结构、物理楼层权威、时间/能源、换装与脱困的组合回归。

const TimeDomain = preload("res://src/core/WorldTimeDomain.gd")
const EnergyService = preload("res://src/base/BaseEnergyService.gd")
const FacilityCatalog = preload("res://src/base/BaseFacilityCatalog.gd")
const AvatarCatalog = preload("res://src/player3d/customization/AvatarCustomizationCatalog.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var failures: Array[String] = []
	_verify_time_energy_and_persistence(failures)
	await _verify_structural_prefabs(failures)
	await _verify_tower_location_and_ui(failures)
	_finish(failures)


func _verify_time_energy_and_persistence(failures: Array[String]) -> void:
	var start := TimeDomain.get_snapshot(0.0)
	_expect(str(start.get("display_text", "")) == "2075-01-01  09:00", "世界时间起点错误", failures)
	var next_day := TimeDomain.get_snapshot(TimeDomain.elapsed_from_real_seconds(1200.0))
	_expect(str(next_day.get("display_text", "")) == "2075-01-02  09:00", "20现实分钟没有推进一个游戏日", failures)
	var noon := TimeDomain.get_solar_snapshot(12.0)
	_expect(is_equal_approx(float(noon.get("energy", 0.0)), 1.0), "太阳峰值亮度不是1", failures)
	var dusk_17 := TimeDomain.get_solar_snapshot(17.0)
	var dusk_18 := TimeDomain.get_solar_snapshot(18.0)
	_expect(float(dusk_17.get("energy", 0.0)) >= 0.60, "17:00太阳能量过低，黄昏表现接近全黑", failures)
	_expect(float(dusk_18.get("energy", 0.0)) > 0.40, "18:00前太阳被提前关闭", failures)
	_expect(
		(dusk_17.get("sun_color", Color.WHITE) as Color)
		!= (noon.get("sun_color", Color.WHITE) as Color),
		"太阳颜色没有从正午白光过渡到黄昏暖光",
		failures
	)
	_expect(
		(dusk_17.get("rotation_degrees", Vector3.ZERO) as Vector3)
		!= (dusk_18.get("rotation_degrees", Vector3.ZERO) as Vector3),
		"太阳角度没有随时间推进",
		failures
	)

	var data := BaseData.new()
	data.base_energy_current = 50.0
	data.base_energy_last_synced_game_seconds = 0.0
	var restored := EnergyService.sync_to_game_time(data, 3600.0)
	_expect(is_equal_approx(restored, 4.0) and is_equal_approx(data.base_energy_current, 54.0), "基地能源未按游戏小时恢复", failures)
	data.avatar_customization = {"body": "suit_cobalt", "hat": "hard_hat"}
	var round_trip := BaseData.from_dict(data._to_dict())
	_expect(str(round_trip.avatar_customization.get("body", "")) == "suit_cobalt", "换装没有进入BaseData存档", failures)
	_expect(FacilityCatalog.has_facility("base_recovery") and FacilityCatalog.has_facility("avatar_wardrobe"), "恢复舱或衣柜未进入设施目录", failures)
	_expect(AvatarCatalog.validate_catalog().is_empty(), "换装分类没有做到每类至少3款", failures)


func _verify_structural_prefabs(failures: Array[String]) -> void:
	var specs := [
		["res://assets/art/environments/base_facility_3d/runtime/env_base99_mezzanine_20x10_z5/env_base99_mezzanine_20x10_z5_root_top3d.tscn", "ENV-BASE99-MEZZANINE-20X10-Z5", 5.0, 3],
		["res://assets/art/environments/base_facility_3d/runtime/env_base99_stair_l_z5/env_base99_stair_l_z5_root_top3d.tscn", "ENV-BASE99-STAIR-L-Z5", 5.0, 6],
		["res://assets/art/environments/base_facility_3d/runtime/env_base99_stair_exterior_h4/env_base99_stair_exterior_h4_root_top3d.tscn", "ENV-BASE99-STAIR-EXTERIOR-H4", 4.0, 2],
	]
	for spec in specs:
		var packed := load(str(spec[0])) as PackedScene
		var module := packed.instantiate() as Node3D
		add_child(module)
		await get_tree().process_frame
		_expect(str(module.get_meta("asset_id", "")) == str(spec[1]), "结构资产ID错误：%s" % spec[1], failures)
		var target_height: Variant = (
			module.get("target_walkable_height_m")
			if _has_property(module, "target_walkable_height_m")
			else null
		)
		_expect(
			target_height is float
			and is_equal_approx(float(target_height), float(spec[2])),
			"结构目标高度错误或缺少契约属性：%s" % spec[1],
			failures
		)
		var guard_count := 0
		var walkable_count := 0
		for body in module.find_children("*", "StaticBody3D", true, false):
			if bool(body.get_meta("base99_guard_collision", false)):
				guard_count += 1
			if bool(body.get_meta("base99_walkable_collision", false)):
				walkable_count += 1
		_expect(guard_count >= int(spec[3]), "栏杆连续阻挡不足：%s" % spec[1], failures)
		_expect(walkable_count >= 1, "缺少简化连续行走面：%s" % spec[1], failures)
		if str(spec[1]) == "ENV-BASE99-STAIR-L-Z5":
			var unified_body := module.get_node_or_null("WalkableCollision/LStairUnifiedWalkable") as StaticBody3D
			var unified_shapes: Array[Node] = []
			if unified_body != null:
				unified_shapes = unified_body.find_children("*", "CollisionShape3D", true, false)
			var visual_vertex_count := 0
			for mesh_value in module.find_children("*", "MeshInstance3D", true, false):
				var mesh_instance := mesh_value as MeshInstance3D
				if mesh_instance == null or mesh_instance.mesh == null:
					continue
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					var arrays := mesh_instance.mesh.surface_get_arrays(surface_index)
					visual_vertex_count += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			_expect(walkable_count == 1, "L型楼梯行走面不是单一StaticBody", failures)
			_expect(unified_shapes.size() == 3, "L型楼梯单一行走体不是斜坡＋平台＋斜坡三个形状", failures)
			_expect(
				unified_body != null
				and str(unified_body.get_meta("collision_model", "")) == "single_body_ramp_landing_ramp",
				"L型楼梯缺少统一碰撞契约",
				failures
			)
			_expect(visual_vertex_count >= 500, "L型楼梯视觉主体或踏步缺失", failures)
		if str(spec[1]) == "ENV-BASE99-STAIR-EXTERIOR-H4":
			var ramp_shape := module.get_node_or_null("WalkableCollision/ExteriorStairRamp/ExteriorStairRampShape") as CollisionShape3D
			var ramp_box := ramp_shape.shape as BoxShape3D if ramp_shape != null else null
			_expect(ramp_box != null and ramp_box.size.z > 9.0, "H4外梯碰撞没有覆盖8.515米完整视觉包络", failures)
		module.queue_free()
		await get_tree().process_frame


func _verify_tower_location_and_ui(failures: Array[String]) -> void:
	var packed := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := packed.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = 20750101
	add_child(tower)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	var atmosphere := tower.get("_atmosphere") as Node
	if atmosphere != null:
		atmosphere.call("_on_world_time_advanced", 0.0, TimeDomain.get_snapshot(8.0 * 3600.0))
		var runtime_sun_17_rotation := tower.key_light.rotation_degrees
		var runtime_sun_17_energy := tower.key_light.light_energy
		var runtime_sun_17_color := tower.key_light.light_color
		atmosphere.call("_on_world_time_advanced", 3600.0, TimeDomain.get_snapshot(9.0 * 3600.0))
		_expect(
			not tower.key_light.rotation_degrees.is_equal_approx(runtime_sun_17_rotation),
			"塔楼DirectionalLight3D角度没有接收世界时间更新",
			failures
		)
		_expect(runtime_sun_17_energy >= 0.60, "塔楼17:00实际太阳灯仍接近熄灭", failures)
		_expect(
			not tower.key_light.light_color.is_equal_approx(runtime_sun_17_color),
			"塔楼DirectionalLight3D颜色没有接收世界时间更新",
			failures
		)
		if GameTimeManager != null:
			atmosphere.call("_on_world_time_advanced", 0.0, GameTimeManager.get_time_snapshot())
	_expect(tower.get_facility_count() == 8, "99层美术布局不是8个设施", failures)
	var full_scale_facilities := [
		"mission_operations", "weapon_workshop", "vault", "fate_collection", "base_vending",
	]
	var found_full_scale: Array[String] = []
	for facility_value in tower.get("_facility_nodes") as Array:
		var base_facility := facility_value as BaseFacility3D
		if base_facility == null or base_facility.facility_id not in full_scale_facilities:
			continue
		found_full_scale.append(base_facility.facility_id)
		var size_contract := base_facility.get_size_contract_snapshot()
		_expect(is_equal_approx(base_facility.base_size_multiplier, 1.0), "%s仍叠加旧0.7设施倍率" % base_facility.facility_id, failures)
		_expect((size_contract.get("root_scale", Vector3.ZERO) as Vector3).is_equal_approx(Vector3.ONE), "%s美术根缩放没有恢复为1" % base_facility.facility_id, failures)
	_expect(found_full_scale.size() == full_scale_facilities.size(), "五件正式设施没有全部进入1倍尺寸验收", failures)
	_expect(tower.get_node_or_null("HUD/ReferenceCombatHUD/WorldDateTimeHUD") != null, "雷达下方缺少日期时间HUD", failures)
	var facility := (tower.get("_room_by_id") as Dictionary).get("facility") as DungeonRoom3D
	_expect(facility != null, "99层基地房间缺失", failures)
	if facility != null:
		tower.player.global_position = facility.global_position + Vector3(0.0, 5.05, 0.0)
		tower.call("_refresh_physical_location_authority", true)
		var upper := tower.get_physical_location_snapshot()
		_expect(int(upper.get("floor_number", 0)) == 99, "基地阁楼内侧没有按基地壳体判定为99层", failures)
		_expect(str(upper.get("room_id", "")) == "facility", "基地阁楼内侧楼层正确但房间仍停在100F start", failures)
		_expect(tower.minimap.get_floor_label() == "99F", "基地阁楼内侧雷达楼层没有同步为99F", failures)
		# 99F 基地的小地图只许画 99F。98F 入口（`floor_01_entry`）在基地初始化时
		# 就进了 `_records`，类型是 STAIR_LOBBY、vertical_level=-2、y=-24；
		# 旧判据「12m 垂直通道容差 + vertical_level != 0」把它当成本层通道，
		# 连带整层 98F 地形画进 99F 基地小地图（2026-12-10 业主截图）。
		var minimap_floor_ids: Array = tower.minimap.get_current_floor_room_ids()
		_expect(
			not minimap_floor_ids.has("floor_01_entry"),
			"99F 基地小地图混入了 98F 房间：%s" % str(minimap_floor_ids),
			failures
		)
		_expect(tower.room_label.text.begins_with("99层基地"), "基地阁楼内侧房间标签没有同步为99层基地", failures)
		_expect(bool(upper.get("inside_base_safe_volume", false)) and not bool(upper.get("on_facility_ground_level", true)), "上层基地安全区或设施隔层规则错误", failures)
		_expect(tower.can_return_player_to_base_center(), "基地上层脱困按钮不可用", failures)
		# 复现历史缺陷：楼层索引已缓存为99F，但房间/雷达仍错误停在100F。
		# 即便楼层没有再次变化，落到基地地面后也必须重新解析为facility。
		tower.set("_authoritative_floor_index", 1)
		tower.set("_current_room_id", "start")
		tower.minimap.set_current_room("start")
		tower.player.global_position = facility.global_position + Vector3(0.0, 0.05, 0.0)
		tower.call("_refresh_physical_location_authority")
		var same_floor_recovered := tower.get_physical_location_snapshot()
		_expect(
			str(same_floor_recovered.get("room_id", "")) == "facility"
			and tower.minimap.get_floor_label() == "99F",
			"同层位置权威提前返回，基地地面仍沿用100F房间/雷达状态",
			failures
		)
		var rooftop_door := tower.find_child("BaseRooftopTransitDoor", true, false) as RoomDoor3D
		_expect(rooftop_door != null, "阁楼通往天台的现有Godot门组件缺失", failures)
		if rooftop_door != null:
			tower.player.global_position = rooftop_door.to_global(Vector3(0.0, 0.05, 1.5))
			tower.player.velocity = Vector3.ZERO
			_expect(bool(tower.call("_try_open_base_rooftop_transit_door")), "阁楼天台门不能通过既有门链路开启", failures)
			await get_tree().physics_frame
			var opening_snapshot := rooftop_door.get_snapshot()
			_expect(
				rooftop_door.is_open
				and bool(opening_snapshot.get("transitioning", false))
				and bool(opening_snapshot.get("blocks_passage", false)),
				"阁楼天台门没有以携带阻挡的升降动画开始开启",
				failures
			)
			await get_tree().create_timer(0.78).timeout
			await get_tree().physics_frame
			var snapshot := rooftop_door.get_snapshot()
			_expect(
				not bool(snapshot.get("transitioning", true))
				and not bool(snapshot.get("blocks_passage", true)),
				"阁楼天台门完成动画后碰撞没有放行",
				failures
			)
			var doorway_from := facility.to_global(Vector3(14.0, 10.1, -7.5))
			var doorway_to := facility.to_global(Vector3(16.0, 10.1, -7.5))
			var doorway_query := PhysicsRayQueryParameters3D.create(doorway_from, doorway_to, 1)
			doorway_query.exclude = [tower.player.get_rid()]
			var doorway_hit := tower.get_world_3d().direct_space_state.intersect_ray(doorway_query)
			_expect(doorway_hit.is_empty(), "阁楼天台门打开后仍有透明阻挡：%s" % str(doorway_hit.get("collider", null)), failures)
			tower.player.set_input_locked(false)
			tower.player.set_test_move_direction(Vector3.RIGHT)
			for _frame in range(120):
				await get_tree().physics_frame
			tower.player.set_test_move_direction(Vector3.ZERO)
			_expect(
				tower.player.global_position.x > rooftop_door.global_position.x + 0.65,
				"角色胶囊无法穿过已开启的阁楼天台门：%s" % tower.player.global_position,
				failures
			)
		# 穿门验收已把角色送到100层天台；基地脱困按钮只允许在基地安全体积
		# 内使用，因此先回到阁楼内侧再验证既有脱困链路。
		tower.player.global_position = facility.global_position + Vector3(0.0, 5.05, 0.0)
		tower.call("_refresh_physical_location_authority", true)
		var returned := tower.return_player_to_base_center_from_pause()
		_expect(bool(returned.get("success", false)), "基地脱困没有回到默认出生点", failures)
		var lower := tower.get_physical_location_snapshot()
		_expect(int(lower.get("floor_number", 0)) == 99 and str(lower.get("room_id", "")) == "facility", "落回基地后楼层/房间没有同步为99层", failures)

	var entry_scene := load("res://scenes/ui/MainEntryScreen3D.tscn") as PackedScene
	var entry := entry_scene.instantiate() as MainEntryScreen3D
	entry.auto_present_when_player_found = false
	entry.prepare_gameplay_hud(tower.get_node("HUD") as CanvasLayer)
	tower.add_child(entry)
	await get_tree().process_frame
	_expect(entry.present(tower.player), "主页面没有以纯视觉代理方案接管", failures)
	var entry_snapshot := entry.get_entry_snapshot()
	_expect(bool(entry_snapshot.get("seamless_scene_change", false)) and bool(entry_snapshot.get("uses_visual_snapshot", false)), "主页面不是视觉快照代理方案", failures)
	_expect(bool(entry_snapshot.get("dedicated_camera", false)), "主页面没有建立独立展示摄像机", failures)
	_expect(bool(entry_snapshot.get("dedicated_attributes", false)), "主页面展示摄像机没有独立attributes", failures)
	_expect(bool(entry_snapshot.get("gameplay_hud_hidden", false)), "主页面显示时玩法HUD没有隐藏", failures)
	_expect(bool(entry_snapshot.get("presentation_lights_only", false)), "主页面灯光没有限定为展示层专用", failures)
	# 四盏独立展示灯：检查FaceFill能量与单一展示层，不断言原玩家层或聚光灯。
	var entry_rig := entry.get("_rig") as Node3D if _has_property(entry, "_rig") else null
	var face_fill: OmniLight3D = null
	if entry_rig != null:
		face_fill = entry_rig.find_child("FaceFill", true, false) as OmniLight3D
	_expect(face_fill != null, "主页面缺少独立FaceFill展示灯", failures)
	if face_fill != null:
		_expect(is_equal_approx(face_fill.light_energy, 1.3), "主页面FaceFill展示灯能量不是1.3", failures)
		_expect(face_fill.light_cull_mask == (1 << 18), "主页面FaceFill没有限定为独立展示层", failures)
	var entry_light_count := 0
	if entry_rig != null:
		for entry_light_value in entry_rig.find_children("*", "Light3D", true, false):
			var entry_light := entry_light_value as Light3D
			entry_light_count += 1
			_expect(entry_light.light_cull_mask == (1 << 18), "主页面存在非展示层灯光", failures)
			_expect(entry_light is OmniLight3D, "主页面展示灯不应使用聚光灯", failures)
	_expect(entry_light_count == 4, "主页面展示灯不是四盏独立展示灯", failures)
	_expect(bool(entry_snapshot.get("camera_on_avatar_front", false)), "主页面摄像机没有位于角色正面", failures)
	_expect(bool(entry_snapshot.get("presentation_facing_south", false)), "主页面角色没有固定面向南方", failures)
	_expect(bool(entry_snapshot.get("camera_on_south_side", false)), "主页面摄像机没有固定在角色南侧", failures)
	var entry_mouse_yaw := tower.player.aim_yaw + 0.65
	tower.player.aim_yaw = entry_mouse_yaw
	entry.call("_process", 0.0)
	_expect(
		not bool(entry.get_entry_snapshot().get("avatar_follows_mouse", true))
		and bool(entry.get_entry_snapshot().get("presentation_facing_south", false)),
		"主页面没有锁定角色南向展示朝向",
		failures
	)
	_expect(is_equal_approx(tower.player.aim_yaw, entry_mouse_yaw), "主页面错误地修改了真实玩家yaw", failures)
	entry.start_game()
	var transition_snapshot := entry.get_entry_snapshot()
	_expect(bool(transition_snapshot.get("transitioning", false)), "点击开始后开场过渡没有启动", failures)
	entry.skip_to_gameplay()
	await get_tree().process_frame
	var gameplay_snapshot := entry.get_entry_snapshot()
	_expect((tower.get_node("HUD") as CanvasLayer).visible, "开始游戏后玩法HUD没有恢复", failures)
	var remaining_entry_rig: Variant = entry.get("_rig") if _has_property(entry, "_rig") else null
	_expect(remaining_entry_rig == null, "过渡结束后展示rig没有释放", failures)
	entry.queue_free()

	var wardrobe_scene := load("res://scenes/ui/WardrobeMenu3D.tscn") as PackedScene
	var wardrobe := wardrobe_scene.instantiate() as WardrobeMenu3D
	wardrobe.set_player(tower.player)
	tower.add_child(wardrobe)
	await get_tree().process_frame
	var wardrobe_snapshot := wardrobe.get_wardrobe_snapshot()
	_expect(not (tower.get_node("HUD") as CanvasLayer).visible, "衣柜开启时塔内主HUD没有隐藏", failures)
	_expect(bool(wardrobe_snapshot.get("gameplay_hud_hidden", false)), "衣柜没有记录主HUD隐藏状态", failures)
	_expect(bool(wardrobe_snapshot.get("square_item_cells", false)), "衣柜物品框不是方形契约", failures)
	_expect((wardrobe_snapshot.get("slot_order", []) as Array).size() == 6, "衣柜不是6个部件分类", failures)
	_expect(bool(wardrobe_snapshot.get("category_buttons_on_left", false)), "衣柜分类按钮没有整合到左栏", failures)
	_expect(not bool(wardrobe_snapshot.get("duplicate_right_categories", true)), "衣柜右栏仍有重复分类按钮", failures)
	_expect(bool(wardrobe_snapshot.get("uses_3d_variant_icons", false)), "衣柜配件没有使用3D预览", failures)
	_expect(float(wardrobe_snapshot.get("right_panel_width", 999.0)) <= 400.0, "衣柜右栏没有缩窄", failures)
	_expect(bool(wardrobe_snapshot.get("preview_fill_active", false)), "衣柜预览没有启用角色补光", failures)
	_expect(bool(wardrobe_snapshot.get("preview_fill_visible", false)), "衣柜预览补光节点不可见", failures)
	_expect(float(wardrobe_snapshot.get("preview_fill_energy", 0.0)) >= 6.5, "衣柜预览补光强度不足", failures)
	_expect(float(wardrobe_snapshot.get("preview_fill_distance_to_target", 0.0)) <= 3.0, "衣柜补光离角色过远", failures)
	_expect(float(wardrobe_snapshot.get("preview_fill_aim_alignment", 0.0)) >= 0.999, "衣柜补光没有对准角色", failures)
	_expect(bool(wardrobe_snapshot.get("preview_fill_player_only", false)), "衣柜补光没有隔离为玩家专用层", failures)
	_expect(not bool(wardrobe_snapshot.get("preview_fill_shadow_enabled", true)), "衣柜补光不应产生展示外阴影", failures)
	_expect(bool(wardrobe_snapshot.get("preview_face_fill_active", false)), "衣柜缺少面部补光", failures)
	_expect(bool(wardrobe_snapshot.get("preview_face_fill_visible", false)), "衣柜面部补光不可见", failures)
	_expect(float(wardrobe_snapshot.get("preview_face_fill_energy", 0.0)) >= 1.5, "衣柜面部补光强度不足", failures)
	_expect(bool(wardrobe_snapshot.get("preview_face_fill_player_only", false)), "衣柜面部补光没有隔离到角色层", failures)
	_expect(bool(wardrobe_snapshot.get("presentation_facing_south", false)), "衣柜角色没有固定面向南方", failures)
	wardrobe.request_close()
	_expect((tower.get_node("HUD") as CanvasLayer).visible, "关闭衣柜后塔内主HUD没有恢复", failures)
	_expect(not bool(wardrobe.get_wardrobe_snapshot().get("preview_fill_active", true)), "关闭衣柜后角色补光没有移除", failures)
	tower.queue_free()
	await get_tree().process_frame


func _expect(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)


func _has_property(target: Object, property_name: String) -> bool:
	for property in target.get_property_list():
		if str(property.get("name", "")) == property_name:
			return true
	return false


func _finish(failures: Array[String]) -> void:
	if failures.is_empty():
		print("BASE_OVERHAUL_FLOW_OK: height5 structures, guards, physical floors, time, energy, recovery, wardrobe, seamless entry and unstuck contracts pass")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error("BASE_OVERHAUL_FLOW_FAIL: %s" % failure)
	get_tree().quit(1)
