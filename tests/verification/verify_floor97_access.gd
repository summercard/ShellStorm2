extends Node
## 97F 可达性验收（会失败的断言，防「误判为不可达」重演）。
##
## 2026-12-07 记：上一轮把「97F 没有塔楼 plan」误读成「97F 打不到」，
## 由此产出了错误的布怪与示意图（按生成器 16 房随机拓扑）。事实是：
## 98F 爸爸办公室北墙裂口 → 西向走廊 → 井道 → 下落 11.9 m → 97F 手作附楼。
## 井道与 97F 几何全部在场景里（`Blocks/Stairs/OfficeNorthPassage[/Floor97]`），
## 与 `DEEPEST_PLANNED_FLOOR` 无关 —— 那个常量只决定**塔楼程序化房间**生不生成。
##
## 本验收盯四件事，任何一条不成立就说明这条路被改断了：
##   1. 井道在 98F 装配后必须 `active`（未激活 = 玩家走不过去）。
##   2. 井道位置必须与 `north_passage_layout()` 推出的接口点对齐（差 >1cm 会被自动关掉）。
##   3. 97F 附楼落点存在、可见、层高对得上（世界 y ≈ −36）。
##   4. 四个区域尺寸与场景声明一致，且走廊地面有碰撞（能站人）。

const RUN_SEED := 990199
const FLOOR_HEIGHT := 12.0
## 场景里写死的四个区域（`Footprints/*` 的 `size_xz_m`）。
const EXPECTED_ZONES := {
	"Vestibule": Vector2(10, 5),
	"Corridor": Vector2(5, 40),
	"OfficeWest": Vector2(15, 15),
	"OfficeEast": Vector2(15, 15),
}

var _checks := 0
var _failures := 0
var _tower: TowerDescent3D
var _capture_dir := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var xp_diagnostic := args.has("--xp-diagnostic")
	var capture := args.has("--capture-route-visibility")
	if xp_diagnostic or capture:
		var isolated_root := OS.get_environment("SS2_ROUTE_VIS_QA_ROOT").replace("\\", "/").simplify_path().to_lower().trim_suffix("/")
		var user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
		if isolated_root.is_empty() or not user_dir.begins_with(isolated_root + "/") or (capture and DisplayServer.get_name() == "headless"):
			printerr("F97_QA_REFUSED: isolated user directory (and real renderer for capture) required")
			get_tree().quit(2)
			return
	if xp_diagnostic:
		# Exercise the normal post-intro persistence lifecycle, not a manually
		# manufactured experience ledger. This is an isolated profile fixture.
		if not BaseManager.mark_tutorial_completed() or not BaseManager.commit_narrative_completion(TowerDescent3D.MAIN_STORY_SCRIPT.INTRO_ID, "flow.end"):
			printerr("F97_XP_FIXTURE_REFUSED: could not initialize isolated profile")
			get_tree().quit(2)
			return
	if capture:
		_capture_dir = OS.get_user_data_dir().path_join("route_visibility_shots")
		if DirAccess.make_dir_recursive_absolute(_capture_dir) != OK:
			printerr("F97_CAPTURE_REFUSED: cannot create isolated output directory")
			get_tree().quit(2)
			return
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	_tower = scene.instantiate() as TowerDescent3D if scene != null else null
	if not is_instance_valid(_tower):
		printerr("F97_FIXTURE_FAILED: production tower cannot be instantiated")
		get_tree().quit(2)
		return
	_tower.test_mode = true
	_tower.run_seed_override = RUN_SEED
	add_child(_tower)
	await _settle(12)

	# 井道在 `_ready()` 里先关，等 98F stage 建好并校验位置后才开。
	_check(bool(_tower.call("generate_through_floor_for_test", 98)), "98F 装配成功")
	await _settle(16)

	var route := _tower.get_node_or_null("Blocks/Stairs/OfficeNorthPassage") as OfficeNorthRoute3D
	_check(route != null, "北向井道节点存在")
	var f97 := _tower.get_node_or_null("Blocks/Stairs/OfficeNorthPassage/Floor97") as Node3D
	_check(f97 != null, "97F 附楼挂载在井道下")
	if route == null or f97 == null:
		_finish()
		return

	# 1. 激活
	_check(route.visible, "井道已激活（active）")
	_check(f97.is_visible_in_tree(), "97F 附楼在场景树中可见")

	# 2. 接口点对齐
	var office := _tower.call("_find_record", "floor_01_exit") as Dictionary
	_check(not office.is_empty(), "找到爸爸办公室（floor_01_exit）记录")
	if not office.is_empty():
		var layout := Block00MasterOfficeLayout3D.north_passage_layout(
			office.get("position", Vector3.ZERO) as Vector3)
		var anchor := layout.get("stair_origin", Vector2.ZERO) as Vector2
		var interface_point := Vector3(anchor.x, route.global_position.y, anchor.y)
		var delta := route.global_position.distance_to(interface_point)
		_check(delta <= 0.01, "井道与 98F 破口接口点对齐（偏差 %.4f m ≤ 0.01）" % delta)

	# 3. 层高
	var expected_y := -FLOOR_HEIGHT * 3.0
	_check(
		absf(f97.global_position.y - expected_y) <= 0.2,
		"97F 落点层高对得上（实际 %.2f，期望 %.2f ± 0.2）" % [f97.global_position.y, expected_y],
	)

	# 4. 四区域尺寸 + 走廊可站立
	var marks := f97.get_node_or_null("Footprints") as Node3D
	_check(marks != null, "97F 有 Footprints 标记")
	for zone_name in EXPECTED_ZONES.keys():
		var zone := f97.get_node_or_null(str(zone_name)) as Node3D
		_check(zone != null, "区域 %s 存在" % zone_name)
		if zone == null:
			continue
		var mark := marks.get_node_or_null(str(zone_name)) as Marker3D if marks != null else null
		_check(mark != null, "区域 %s 有足迹标记" % zone_name)
		if mark == null:
			continue
		var size := mark.get_meta("size_xz_m", Vector2.ZERO) as Vector2
		var expected: Vector2 = EXPECTED_ZONES[zone_name]
		_check(
			size.is_equal_approx(expected),
			"区域 %s 尺寸 %s 与场景声明一致" % [zone_name, str(expected)],
		)

	var space := get_viewport().world_3d.direct_space_state if get_viewport().world_3d != null else null
	_check(space != null, "能取到物理空间")
	if space != null:
		var corridor := f97.get_node_or_null("Corridor") as Node3D
		if corridor != null:
			var probe := corridor.global_position + Vector3(0.0, 1.2, 0.0)
			var query := PhysicsRayQueryParameters3D.create(probe, probe + Vector3(0, -8, 0))
			var hit := space.intersect_ray(query)
			_check(not hit.is_empty(), "走廊地面有碰撞（可以站人）")
			if not hit.is_empty():
				_check(
					absf((hit["position"] as Vector3).y - f97.global_position.y) <= 0.5,
					"走廊地面高度与 97F 落点同层（差 %.3f m）" % absf((hit["position"] as Vector3).y - f97.global_position.y),
				)

	# The fixture must survive repeated boundary crossings without changing production damage rules.
	_tower.player.hold_post_settlement_invulnerability()
	await _verify_encounters(route, f97)
	_finish()


func _verify_encounters(route: OfficeNorthRoute3D, f97: Node3D) -> void:
	var room_floor: Dictionary = _tower.get("_room_floor_index")
	var rooms: Dictionary = _tower.get("_room_by_id")
	_check(TowerDescent3D.DEEPEST_PLANNED_FLOOR == 98, "塔楼程序化下限仍为 98F")
	_check(route.get_route_doors().size() == 4, "附楼只使用现成的四个交通门插槽")
	var depths := {OfficeNorthRoute3D.APPROACH_ROOM_ID: 2, Floor97Encounter3D.VESTIBULE_ID: 3,
		Floor97Encounter3D.CORRIDOR_ID: 3, Floor97Encounter3D.WEST_ID: 3, Floor97Encounter3D.EAST_ID: 3}
	for id: String in depths:
		var room := rooms.get(id) as DungeonRoom3D
		_check(room != null and room.external_geometry and int(room_floor.get(id, -1)) == depths[id], id + " 有且仅有逻辑房间登记")
	var lobby := rooms.get("floor_01_entry") as DungeonRoom3D
	_check(lobby != null, "98F 门厅保留原房间 ID floor_01_entry")
	if lobby != null:
		await _verify_lobby(lobby)
	var rosters := {"floor_01_hub": {}, "floor_01_main_02": {"crt_lasher": 3, "melee_chaser": 4},
		"floor_01_exit": {"melee_chaser": 3}, OfficeNorthRoute3D.APPROACH_ROOM_ID: {"melee_chaser": 5},
		Floor97Encounter3D.VESTIBULE_ID: {}, Floor97Encounter3D.CORRIDOR_ID: {"melee_chaser": 18, "crt_shooter": 2},
		Floor97Encounter3D.WEST_ID: {"fat_zombie03": 2, "melee_chaser_strong": 1}, Floor97Encounter3D.EAST_ID: {"exploder": 12}}
	for id: String in rosters:
		var room := rooms.get(id) as DungeonRoom3D
		_check(room != null, id + " 固定编成房间存在")
		if room == null:
			continue
		if id == "floor_01_exit":
			_check(_tower.get_room_encounter_enemies(id).is_empty(), "从东侧进办公室前，裂口三只不抢跑")
			await _enter_and_check(room, rosters[id])
			await _verify_office_breach(room)
		elif id == Floor97Encounter3D.VESTIBULE_ID:
			await _verify_corridor_visibility(room, rooms[Floor97Encounter3D.CORRIDOR_ID] as DungeonRoom3D)
			await _enter_and_check(room, rosters[id])
		elif id in [Floor97Encounter3D.WEST_ID, Floor97Encounter3D.EAST_ID]:
			await _verify_annex_door(route, rooms[Floor97Encounter3D.CORRIDOR_ID] as DungeonRoom3D, room, rosters[id])
		else:
			await _enter_and_check(room, rosters[id])
		if room.external_geometry:
			_check(room.get_node_or_null("RoomTrigger") != null and room.find_children("*", "RoomDoor3D", true, false).is_empty(), id + " 没有第二套门")
	var east := rooms.get(Floor97Encounter3D.EAST_ID) as DungeonRoom3D
	var entry := rooms.get(Floor97Encounter3D.VESTIBULE_ID) as DungeonRoom3D
	if east != null and entry != null:
		var chest := east.find_chest_by_id(Floor97Encounter3D.CHEST_ID)
		_check(chest != null and east.get_treasure_chests().size() == 1 and chest.chest_tier == "normal" and not chest.mimic, "东办公室仅一只普通箱")
		if chest != null:
			chest.commit_opened()
			await _enter_and_check(entry, {})
			await _enter_and_check(east, rosters[Floor97Encounter3D.EAST_ID])
			chest = east.find_chest_by_id(Floor97Encounter3D.CHEST_ID)
			_check(chest != null and chest.is_opened() and east.get_treasure_chests().size() == 1, "卸载、重进后恢复已打开的原箱，不重复生成")
	var center := f97.get_node("Footprints/OfficeEast") as Marker3D
	_check(east != null and east.global_position.is_equal_approx(center.global_position), "东办公室以实际足迹为坐标源")
	if east != null and lobby != null:
		await _verify_resume_from_annex(east, lobby, depths)


func _verify_resume_from_annex(east: DungeonRoom3D, lobby: DungeonRoom3D, depths: Dictionary) -> void:
	# 真正从 97F 位置组装快照并走续档入口，仅在内存中往返，不写盘。
	var actor := _tower.get("player") as Player3D
	_check(_tower.get_current_room_id() == east.room_id and east.contains_world_position(actor.global_position), "续档样本来自 97F 东办公室")
	var snapshot := _tower.build_runtime_save_snapshot()
	var progress := (snapshot.get("world_state", {}) as Dictionary).get("room_progress", {}) as Dictionary
	for id: String in depths:
		_check(progress.has(id) and bool((progress.get(id, {}) as Dictionary).get("visited", false)), id + " 以独立房间 ID 写入存档进度")
	_check(snapshot.get("current_room_id", "") == lobby.room_id and snapshot.get("current_floor_index", -1) == 2,
		"97F 快照仍以 98F 门厅为续档入口")
	_tower.call("_restore_runtime_save_snapshot", snapshot)
	_tower.call("_refresh_physical_location_authority", true)
	_check(_tower.get_current_room_id() == lobby.room_id and lobby.contains_world_position(actor.global_position)
		and _tower.get_physical_location_snapshot().get("floor_number", -1) == 98, "从 97F 快照续档实际回到 98F 门厅")
	var saved_rooms := (snapshot["world_state"] as Dictionary).get("segment_runtime_state", {}) as Dictionary
	var rooms := _tower.get("_room_by_id") as Dictionary
	var corridor := rooms[Floor97Encounter3D.CORRIDOR_ID] as DungeonRoom3D
	var before_turn := corridor.to_global(Vector3(0.0, 0.1, corridor.get_dimensions().y * 0.5 + 1.0))
	await _move_player(before_turn)
	_check(_saved_enemy_health(saved_rooms, corridor.room_id) == _enemy_health(corridor.room_id), "97F 续档后尚未进长廊即恢复相同存活 ID 与 HP")
	_check(_saved_enemy_health(saved_rooms, east.room_id).size() > 0, "续档样本含东办公室存活信息")
	_check(_tower.get_room_encounter_enemies(east.room_id).is_empty(), "续档不提前加载隔着关闭门的东办公室")
	await _move_player(east.global_position + Vector3.UP * 0.1)
	_check(_saved_enemy_health(saved_rooms, east.room_id) == _enemy_health(east.room_id), "97F 东办公室续档不重复生成")
	var chest := east.find_chest_by_id(Floor97Encounter3D.CHEST_ID)
	_check(chest != null and chest.is_opened(), "97F 续档后固定箱仍已打开")


func _verify_lobby(room: DungeonRoom3D) -> void:
	await _enter_and_check(room, {"melee_chaser": 3, "crt_lasher": 1})
	var crt: Enemy3D
	var actors := _tower.get_room_encounter_enemies(room.room_id)
	room._prepare_safe_spawn_selection()
	for enemy in actors:
		var local := room.to_local(enemy.global_position)
		local.y = 0.0
		_check(room._spawn_obstacle_free(local), "P5 演员满足原有实体净空")
		_check(bool(enemy.enemy_data.get("narrative_stationary", false)), "P5 演员初始保持静止")
		if enemy.enemy_kind == "crt_lasher":
			crt = enemy
		else:
			_check((-enemy.global_basis.z).normalized().dot(Vector3.LEFT) > 0.99, "P5 小僵尸背对东门")
			_check(local.x < -room.get_dimensions().x * 0.32 and local.z >= -4.1 and local.z <= 2.0,
				"P5 小僵尸靠近西侧真实连通口，未卡在门槛上")
	_check(crt != null, "P5 壁画电视实际生成")
	if crt != null:
		_check(str(crt.export_runtime_state().get("crt_power", {}).get("phase", "")) == "off", "P5 电视初始断电")
		_check(_tower.wake_staged_ambush_crt(room.room_id), "P5 可显式启动原 CRT 开机相位")
		_check(str(crt.export_runtime_state().get("crt_power", {}).get("phase", "")) == "boot", "P5 TV 已进入 boot 相位")
	_check(_tower.set_room_staged_ambush_released(room.room_id, true), "P5 可以解除原地状态")
	for enemy in actors:
		_check(not bool(enemy.enemy_data.get("narrative_stationary", false)), "P5 解除状态由原敌人快照持有")


func _verify_office_breach(room: DungeonRoom3D) -> void:
	var rooms := _tower.get("_room_by_id") as Dictionary
	var approach := rooms[OfficeNorthRoute3D.APPROACH_ROOM_ID] as DungeonRoom3D
	var approach_ids := _instance_ids(approach.room_id)
	_check(approach_ids.size() == 5 and approach.get_stream_state() == DungeonRoom3D.STREAM_SHELL_READY, "98F 尚未出裂口，通道五只真实实体已准备")
	_check(not approach.visited and _active_count(approach.room_id) == 0, "98F 邻房准备不提前到访或自然启动通道敌群")
	var actors := _tower.get_room_encounter_enemies(room.room_id)
	if actors.size() != 3:
		return
	var crossed := {}
	for _frame in 390:
		await get_tree().physics_frame
		for enemy in actors:
			if is_instance_valid(enemy) and room.to_local(enemy.global_position).z >= Block00MasterOfficeLayout3D.OFFICE_NORTH_WALL_Z_M + 0.65:
				crossed[enemy.get_instance_id()] = true
		if crossed.size() == 3:
			break
	_check(crossed.size() == 3, "办公室 3 只伏兵都实体走过裂口（实际 %d；%s）" % [crossed.size(), actors.map(func(e: Enemy3D) -> String: return str(room.to_local(e.global_position)) + ':' + e.ai_state)])
	var office_ids := _instance_ids(room.room_id)
	var wall_z := Block00MasterOfficeLayout3D.OFFICE_NORTH_WALL_Z_M
	var inside := room.to_global(Vector3(0, 0.1, wall_z + 1.3))
	var outside := room.to_global(Vector3(0, 0.1, wall_z - 1.3))
	await _move_player(inside)
	_check(_tower.get_current_room_id() == room.room_id, "98F 裂缝内测试位置归办公室")
	_check(_verify_visible_targets(room.room_id) > 0, "98F 裂口内仍可见原办公室敌人")
	await _move_player(outside)
	_check(_tower.get_current_room_id() == approach.room_id, "98F 跨裂口真实切入外部通道")
	_check(_instance_ids(room.room_id) == office_ids and office_ids.size() == 3 and room.get_stream_state() == DungeonRoom3D.STREAM_SHELL_READY, "98F 裂口外保留同一批办公室实体，不卸载或重造")
	_check(_instance_ids(approach.room_id) == approach_ids and _active_count(approach.room_id) == 5, "98F 跨口后激活同一批通道实体")
	_check(_active_count(room.room_id) == 0, "98F 邻房保留不等于自然继续运行 AI")
	_check(_verify_visible_targets(room.room_id) > 0, "98F 站在裂口外仍可看见有真实视线的办公室怪物")
	await _capture_route_view("98_outside_breach", room.room_id)
	await _move_player(inside)
	_check(_instance_ids(room.room_id) == office_ids and _instance_ids(approach.room_id) == approach_ids, "98F 折返不改变两边真实实例身份")
	_check(_active_count(room.room_id) == 3 and _active_count(approach.room_id) == 0, "98F 折返只切换原 AI 激活状态")


func _verify_corridor_visibility(vestibule: DungeonRoom3D, corridor: DungeonRoom3D) -> void:
	var half_length := corridor.get_dimensions().y * 0.5
	var before := corridor.to_global(Vector3(0, 0.1, half_length + 1.0))
	var after := corridor.to_global(Vector3(0, 0.1, half_length - 0.65))
	await _move_player(before)
	_check(_tower.get_current_room_id() == vestibule.room_id, "97F 首次站在拐角前仍归接驳厅")
	var ids := _instance_ids(corridor.room_id)
	_check(ids.size() == 20 and corridor.get_stream_state() == DungeonRoom3D.STREAM_SHELL_READY, "97F 拐角前已存在长廊全部 20 只原编成")
	_check(not corridor.visited and _active_count(corridor.room_id) == 0, "97F 提前准备不冒充进房或自然唤醒 AI")
	_check(_verify_visible_targets(corridor.room_id) > 0, "97F 未入长廊即可看见开口后无遮挡敌人")
	var prepared := _tower.get_room_encounter_enemies(corridor.room_id)
	if not prepared.is_empty():
		var actor := prepared[0]
		_check(not actor.activate_from_player_proximity(_tower.player, 38.0), "97F 邻房不因近距提前激活")
		_check(not actor.activate_from_stimulus(_tower.player.global_position, "interaction"), "97F 邻房不因自然声音刺激提前激活")
		actor.call("_on_illumination_state_changed", EnemyIllumination3D.STATE_DARKNESS, EnemyIllumination3D.STATE_ARTIFICIAL_LIGHT, {})
		_check(not actor.is_runtime_ai_active(), "97F 邻房不因受光刺激提前激活")
	await _capture_route_view("97_before_turn", corridor.room_id)
	var snapshot := _tower.build_runtime_save_snapshot()
	var world: Dictionary = snapshot["world_state"]
	var progress: Dictionary = world.get("room_progress", {}).get(corridor.room_id, {})
	_check(bool(progress.get("spawned", false)) and not bool(progress.get("visited", true)), "97F 未访问的预置编成写入原存档账")
	_check(_saved_enemy_health(world.get("segment_runtime_state", {}), corridor.room_id) == _enemy_health(corridor.room_id), "97F 未进房敌人的稳定 ID 与 HP 已写入快照")
	_check(not (snapshot["edge_states"] as Dictionary).has(RoomGraphRuntime.edge_key(vestibule.room_id, corridor.room_id)), "97F 开放拐角不污染普通门存档")
	# A solid return wall must still hide targets, even though their room is loaded.
	await _move_player(before + Vector3.LEFT * 5.0)
	var vision := _tower.player.get_node("PlayerVision3D") as PlayerVision3D
	_check(not vision.is_position_visible(after + Vector3.LEFT * 5.0), "97F 拐角旁的真实实墙仍遮挡视野")
	_verify_visible_targets(corridor.room_id)
	await _move_player(after)
	_check(_tower.get_current_room_id() == corridor.room_id, "97F 穿过转角才正式进入长廊")
	_check(_instance_ids(corridor.room_id) == ids and ids.size() == 20 and _active_count(corridor.room_id) == 20, "97F 进入长廊激活原 20 只，不重复刷")
	var item := ItemRegistry.get_instance().get_item("item_health_potion")
	var loot_point := corridor.to_global(Vector3(0, 0.1, -half_length + 4.0))
	_check(int(_tower.call("_spawn_loot_items", corridor, [item], loot_point, 0.0, false)) == 1, "97F 准备一件原地面掉落用于流送回归")
	await _move_player(before)
	_check(_instance_ids(corridor.room_id) == ids and _active_count(corridor.room_id) == 0, "97F 退回拐角仍保留同一批怪")
	_check(_verify_visible_targets(corridor.room_id) > 0, "97F 退回接驳厅后无遮挡怪仍可见")
	var saved_health := _enemy_health(corridor.room_id)
	var old_loot := _loot_count(corridor)
	_check(old_loot == 1, "97F 从长廊退回开放邻房保留原掉落")
	var rooms := _tower.get("_room_by_id") as Dictionary
	var approach := rooms[OfficeNorthRoute3D.APPROACH_ROOM_ID] as DungeonRoom3D
	var office_state := (_tower.get("_segment_runtime_state") as Dictionary).get("floor_01_exit", {}) as Dictionary
	var prior_light: Variant = office_state.get("room_light_on")
	await _move_player(approach.global_position + Vector3.UP * 0.1)
	_check(_tower.get_room_encounter_enemies(corridor.room_id).is_empty() and corridor.get_stream_state() == DungeonRoom3D.STREAM_DATA_ONLY, "97F 离开本层开放邻接范围仍能正常休眠")
	_check(corridor.find_children("*", "NavigationRegion3D", true, false).is_empty(), "97F 休眠后不遗留导航实例")
	var captured: Dictionary = _tower.get_segment_runtime_snapshot().get("rooms", {})
	_check(prior_light is bool and (captured.get("floor_01_exit", {}) as Dictionary).get("room_light_on") == prior_light, "98F 恢复为邻房时仍保留原灯开关存档事实")
	await _move_player(before)
	_check(_enemy_health(corridor.room_id) == saved_health, "97F 从远处回到拐角即恢复原存活 ID 与 HP")
	_check(_loot_count(corridor) == old_loot, "97F 休眠房先恢复为邻房时不丢失原掉落")
	var restored_ids := _instance_ids(corridor.room_id)
	await _move_player(after)
	_check(_instance_ids(corridor.room_id) == restored_ids and _loot_count(corridor) == old_loot, "97F 邻房升为当前房不重复回灌实体/掉落")
	await _settle(3)
	var regions := corridor.find_children("*", "NavigationRegion3D", true, false)
	_check(regions.size() == 1 and regions[0].get_parent() == corridor.get_node_or_null("RuntimeDetail"), "97F 重建细节后只有一个归原 RuntimeDetail 持有的导航实例")
	await _move_player(before)


func _verify_annex_door(route: OfficeNorthRoute3D, corridor: DungeonRoom3D, room: DungeonRoom3D, expected: Dictionary) -> void:
	var key: StringName = &"west_office" if room.room_id == Floor97Encounter3D.WEST_ID else &"east_office"
	var door := route.get_door(key)
	_check(is_instance_valid(door), str(key) + " 原交通门存在")
	if not is_instance_valid(door):
		return
	var toward_corridor := door.global_basis.z
	toward_corridor.y = 0.0
	toward_corridor = toward_corridor.normalized()
	if toward_corridor.dot(corridor.global_position - door.global_position) < 0.0:
		toward_corridor = -toward_corridor
	var near := door.global_position + toward_corridor * 1.3
	near.y = corridor.global_position.y + 0.1
	var inside := door.global_position - toward_corridor * 1.3
	inside.y = room.global_position.y + 0.1
	var label := str(key)
	await _move_player(near)
	var vision := _tower.player.get_node("PlayerVision3D") as PlayerVision3D
	_check(_tower.get_current_room_id() == corridor.room_id and not door.is_open, label + " 从主廊接近关闭的原门")
	_check(room.get_stream_state() == DungeonRoom3D.STREAM_DATA_ONLY and _instance_ids(room.room_id).is_empty(), label + " 关闭的门不预刷房内敌人")
	_check(not vision.is_position_visible(inside), label + " 关门时原门板仍遮挡真实视线")
	if not _interact_door(door):
		_check(false, label + " 正式 E 交互未打开门")
		return
	var ids := _instance_ids(room.room_id)
	var count := 0
	for amount in expected.values():
		count += int(amount)
	_check(ids.size() == count and room.get_stream_state() == DungeonRoom3D.STREAM_SHELL_READY, label + " 开门即准备完整敌群")
	_check(not room.visited and _active_count(room.room_id) == 0, label + " 开门不冒充进房或自然开战")
	await _wait_for_door(door, true)
	_check(door.is_open and not door.is_in_motion() and vision.is_position_visible(inside), label + " 门板开完后真实净空放行")
	await _move_player(inside)
	_check(_tower.get_current_room_id() == room.room_id and _instance_ids(room.room_id) == ids and _active_count(room.room_id) == count, label + " 穿门激活同一批实体")
	await _move_player(near)
	_check(_instance_ids(room.room_id) == ids and _active_count(room.room_id) == 0, label + " 门仍开时折返不卸载")
	var health := _enemy_health(room.room_id)
	await _move_player(corridor.global_position + Vector3.UP * 0.1)
	await _wait_for_door(door, false)
	_check(not door.is_open and not door.is_in_motion(), label + " 原离开自动关门功能保留")
	_check(room.get_stream_state() == DungeonRoom3D.STREAM_DATA_ONLY and _instance_ids(room.room_id).is_empty(), label + " 关合后不再保留不可见邻房实体")
	await _move_player(near)
	_check(not vision.is_position_visible(inside), label + " 自动关门后仍有实体遮挡")
	if not _interact_door(door):
		_check(false, label + " 关合后再次 E 开门失败")
		return
	_check(_enemy_health(room.room_id) == health and health.size() == count, label + " 重开门从快照恢复原 ID 与 HP")
	await _wait_for_door(door, true)
	await _enter_and_check(room, expected)


func _interact_door(door: RoomDoor3D) -> bool:
	var candidate := _tower.get_interaction_candidate(_tower.player)
	return candidate.get("door") == door and _tower.perform_interaction(_tower.player, candidate)


func _wait_for_door(door: RoomDoor3D, opened: bool) -> void:
	# SimpleTransitDoor3D closes after its original distance/delay and animation.
	for _frame in 150:
		if door.is_open == opened and not door.is_in_motion():
			break
		await get_tree().physics_frame
	await _settle(2)


func _move_player(point: Vector3) -> void:
	# Only position the fixture. The production physical room-authority path still runs.
	var actor := _tower.player
	actor.global_position = point
	actor.velocity = Vector3.ZERO
	_tower.call("_refresh_physical_location_authority", true)
	await _settle(2)
	(actor.get_node("PlayerVision3D") as PlayerVision3D).force_refresh()


func _instance_ids(id: String) -> Array[int]:
	var result: Array[int] = []
	for enemy in _tower.get_room_encounter_enemies(id):
		result.append(enemy.get_instance_id())
	result.sort()
	return result


func _active_count(id: String) -> int:
	var count := 0
	for enemy in _tower.get_room_encounter_enemies(id):
		if enemy.is_runtime_ai_active():
			count += 1
	return count


func _enemy_health(id: String) -> Dictionary:
	var result := {}
	for enemy in _tower.get_room_encounter_enemies(id):
		result[enemy.get_persistent_id()] = enemy.current_hp
	return result


func _saved_enemy_health(states: Dictionary, id: String) -> Dictionary:
	var result := {}
	for enemy: Dictionary in (states.get(id, {}) as Dictionary).get("enemies", []):
		result[str(enemy.get("persistent_id", ""))] = int(enemy.get("hp", 0))
	return result


func _loot_count(room: DungeonRoom3D) -> int:
	var count := 0
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if value is GroundLootPickup3D and room.is_ancestor_of(value) and not value.is_queued_for_deletion() and not value.is_pickup_accepted():
			count += 1
	return count


func _verify_visible_targets(id: String) -> int:
	var vision := _tower.player.get_node("PlayerVision3D") as PlayerVision3D
	vision.force_refresh()
	var count := 0
	for enemy in _tower.get_room_encounter_enemies(id):
		if PlayerVision3D.TARGET_VISIBILITY_ENABLED:
			var expected := vision.is_position_visible(vision._get_target_sample_position(enemy), vision._target_collision_rids(enemy))
			_check(enemy.is_visible_in_tree() == expected, "%s 的实体显隐遵守原距离/物理遮挡：%s" % [id, enemy.get_persistent_id()])
			if expected and enemy.is_visible_in_tree():
				count += 1
		else:
			# 2026-12-21 目标显隐总闸关闭：已流送房间实体保持可见，不再按墙或距离隐藏。
			_check(enemy.is_visible_in_tree(), "%s 的目标显隐总闸关闭后实体仍被隐藏：%s" % [id, enemy.get_persistent_id()])
			if enemy.is_visible_in_tree():
				count += 1
	print("F97_VISIBILITY target_room=", id, " current=", _tower.get_current_room_id(), " present=", _instance_ids(id).size(), " visible=", count)
	return count


func _capture_route_view(label: String, target_room_id: String) -> void:
	if _capture_dir.is_empty():
		return
	# Keep the production camera, visibility and authored light settings. Check
	# that the regular presentation queue actually supplies the visible models.
	await RenderingServer.frame_post_draw
	var camera := get_viewport().get_camera_3d()
	var drawn := 0
	for enemy in _tower.get_room_encounter_enemies(target_room_id):
		if enemy.is_visible_in_tree() and camera != null and camera.is_position_in_frustum(enemy.global_position + Vector3.UP * 0.6):
			_check(is_instance_valid(enemy.avatar) and enemy.avatar.is_body_attached(), "真实渲染：在屏幕内的原怪物模型已挂接 " + enemy.get_persistent_id())
			drawn += 1
	_check(drawn > 0, "真实渲染：" + label + " 至少一个邻房目标位于相机视锥内")
	var frame := get_viewport().get_texture().get_image()
	_check(frame.save_png(_capture_dir.path_join(label + ".png")) == OK, "真实渲染截图：" + label)


func _enter_and_check(room: DungeonRoom3D, expected: Dictionary) -> void:
	await _move_player(room.global_position + Vector3.UP * 0.1)
	_check(_tower.get_current_room_id() == room.room_id, room.room_id + " 实际进入触发")
	_check(not (_tower.get("_room_spawn_blocked") as Dictionary).has(room.room_id), room.room_id + " 无刷怪配置失败")
	var composition := {}
	for enemy: Enemy3D in _tower.get_room_encounter_enemies(room.room_id):
		composition[enemy.enemy_kind] = int(composition.get(enemy.enemy_kind, 0)) + 1
		if room.room_id == "floor_01_exit":
			_check(room.is_in_authored_spawn_extension(enemy.global_position)
				and not room.contains_world_position(enemy.global_position), "办公室怪出生在真实裂口外，仍归办公室编成")
		else:
			_check(room.contains_world_position(enemy.global_position), room.room_id + " 刷物在房间足迹内")
	_check(composition == expected, "%s 固定编成 %s / %s" % [room.room_id, composition, expected])


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("ok   %s" % label)
	else:
		_failures += 1
		printerr("FAIL %s" % label)


func _finish() -> void:
	print("--- 统计 %d 项检查，%d 项失败 ---" % [_checks, _failures])
	print("verify_floor97_access_%s checks=%d" % ["OK" if _failures == 0 else "FAILED", _checks])
	if _tower != null and is_instance_valid(_tower):
		_tower.free()
	get_tree().quit(0 if _failures == 0 else 1)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame
