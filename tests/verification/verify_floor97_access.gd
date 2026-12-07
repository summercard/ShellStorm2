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


func _ready() -> void:
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	_tower = scene.instantiate() as TowerDescent3D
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
		_verify_resume_from_annex(east, lobby, depths)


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


func _enter_and_check(room: DungeonRoom3D, expected: Dictionary) -> void:
	# 只搬测试角色，不伪造房间信号或登记状态；运行塔楼的真实位置归属链。
	var actor := _tower.get("player") as Player3D
	actor.global_position = room.global_position + Vector3.UP * 0.1
	actor.velocity = Vector3.ZERO
	_tower.call("_refresh_physical_location_authority", true)
	await _settle(2)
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
