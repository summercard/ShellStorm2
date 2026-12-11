extends Node
## 验收探针：区块00「主人的办公室」在塔楼 98F 的**运行时装配**。
##
## 区块00 是「拿现有 5m 通用组件直接把整层拼出来」，不走数据驱动生成器：
## Blender 摆位源（block_00_master_office_layout_v002.layout.json）→ 运行时壳体。
## 本探针在 headless 下真跑一次 98F 的 FloorBundle，只读运行时节点树与元数据，
## 逐项断言**装配结果**，而不是设计意图或摆位源自述：
##
##   A. 98F plan 被区块00 接管（authored_layout / 四房 / planar_z_shift / exit_side=west）
##   B. 四间房都走授权壳体路径（DungeonRoom3D._build_authored_layout_shell）
##   C. 组件计数 == 摆位源逐房计数；总量 11 L 件 / 27 墙（含提升门墙）/ 49 地砖
##   D. 门厅东门世界坐标 (35,−24,2.5) —— 99→98 楼梯下端必须落在这里
##   E. 共墙 lane 守恒：全场无两块墙件 / 两个 L 件 / 两块地砖落在同一世界位置
##   F. 地砖内嵌静态碰撞全关（承重归 TowerFloorStage3D）
##   G. 委托门（墙归邻房的那一侧）面板已隐藏、门节点与交互仍在
##   H. 楼层台座按四房**真实足迹**挖洞（不是 15×15 方格）
##   I. 办公室西墙的下行口 —— **按 98F 之下有没有层分流**：
##      · 有下层（DEEPEST_PLANNED_FLOOR < 98）：竖直边 side=west 且 seed gate 指向 97F；
##      · 98F 即塔底（== 98）：断言**一条下行竖边都没有**、无层种子门、`_floor_room_ids`
##        不含 97F，而 98↔99 上行竖边仍在（哨兵）。见 EXPECTED_ROOM_DOORS_AT_DEEPEST。
##   J. **授权编成与普通门**：四房门不要求清房/钥匙/命运卡，沿用基地滑升门；
##      进房只生成各自手摆敌群，无随机追加，连接走廊没有敌群。
##   K. **新游戏开场**（2026-12-07 r2）：强制开场分支落 99F 阁楼，P1 在正式椅上接管玩家；
##      反向对照：不强制开场时仍落 100F 天台，基地或战局旧档不重播 P1。
##   L. **门一律普通门**（2026-09-21 主人要求）：四房水平门 + 98↔99 楼梯间门都挂
##      99F 基地那套普通交通门组件（E 开 / 走远自动关 / 不带任何条件）；楼梯间门
##      原「98F 大循环首门」封印整体停用，即使封印标志被强行置成「已封印」，
##      从 98F 侧仍能开门放行、不弹撤退二次确认
##   N. **房间灯**（业主 2026-12-10）：第三间（走廊）保留顶灯且持续打开、无墙面开关；
##      第四间（门厅）顶灯与墙面开关整体去掉（节点数为 0，不是「有灯不亮」）
##
## 期望值来源：摆位源逐房计数、几何常量（GRID_UNIT_M=5、层高 12、门厅锚点）
## 与 RoomDoorLane 的门槽推导 —— 装配结果一律不硬编码。
## 打印 BLOCK00_ASSEMBLY_OK 表示全过；任一失败打印 BLOCK00_ASSEMBLY_FAILED。
##
## 反向对照（改坏会变红）：
##   · 把 DungeonRoom3D._build_shell 里 authored 分支注释掉 → B/C/E 全红；
##   · 把 _stair_lobby_visual_holes 的 authored 分支删掉 → H 红（退回 15×15 方格）；
##   · 把 Block00MasterOfficeLayout3D 的 exit_side 改回 "east" → A/I 红
##     （C 段门向也会红：不管哪种分支，办公室的门向表里都没有 "east" 以外的门，
##       西向那扇只由下行竖边追加）；
##   · 把 TowerDescent3D.DEEPEST_PLANNED_FLOOR 改回 85 → `_has_lower_floor` 翻真，
##     C 段自动回到「四房各两门」、I 段回到「竖边 side=west 且指 97F」——
##     即这条常量是**双向**受检的，两个方向都有断言盯着。
##   · 把 PEACEFUL_ZONE 改成 false → J 的门策略和门扇断言变红；漏掉手摆盒或混入
##     随机敌群 → J 的局部编成断言变红。
##   · 丢失 98F 办公室与下行井道交界的原有楼板支承 → H 的承重射线变红；
##     把新档移回 98F 或遗漏 P1 起点接线 → K 变红。

const FLOOR_INDEX := 2
const FLOOR_NUMBER := 98
const NEXT_FLOOR_INDEX := 3
const SEED := 990098
const TOL := 0.05

const BLOCK00_LAYOUT_ASSET_ID := "ENV-BATTLE-BLOCK00-ART-LAYOUT-3D"
const BLOCK00_LAYOUT_VERSION := "v002"
## 摆位源组件 ID → 运行时使用的组件包（与 DungeonRoom3D 的映射表同源）。
## 2026-12-10 起 98F 区块00 改铺走廊三变体地砖（业主指定），原来的战局通用棋盘砖
## C01/C02 不再出现在本层 —— 两个都登记，是为了让「映射被改回去」时哨兵照样能抓到样本，
## 而不是空跑。
const FLOOR_TILE_COMPONENT_IDS: Array[String] = [
	"ENV-BATTLE-COMMON-FLOOR-TILE-R01-C01",
	"ENV-BATTLE-COMMON-FLOOR-TILE-R01-C02",
	"ENV-EXPEDITION-L01-CORRIDOR-FLOOR_TILE_5M_A",
	"ENV-EXPEDITION-L01-CORRIDOR-FLOOR_TILE_5M_B",
	"ENV-EXPEDITION-L01-CORRIDOR-FLOOR_TILE_5M_C",
]
## 98F 区块00 实际应使用的套件前缀（业主 2026-12-10 指定）。
const CORRIDOR_FLOOR_TILE_PREFIX := "ENV-EXPEDITION-L01-CORRIDOR-FLOOR_TILE_5M"

## 门厅 = 原 98F 入口安全房（15×15 @ planar(27.5, 2.5)），区块00 必须逐值命中。
const EXPECTED_ENTRY_PLANAR := Vector2(27.5, 2.5)
const EXPECTED_ENTRY_DIMS := Vector2(15.0, 15.0)
## 99→98 楼梯下端落点 = 门厅东墙中心（由入口房锚点推出，不是抄来的数字）。
const EXPECTED_ENTRY_EAST_DOOR_WORLD := Vector3(35.0, -24.0, 2.5)
## 平面 z 平移量 = 摆位源块内原点 → 塔楼 98F 平面的那 5m 落差。
const EXPECTED_PLANAR_Z_SHIFT := 5.0

const EXPECTED_TOTAL_CORNER_L := 10
## 2026-10-09 用户批准拆除第三/第四间共墙门槽（−1 墙）。
## 2026-12-02 业主再批：拆掉该开口**以南**那面墙（= 门厅西南 L 件的北向臂，−1 L 件），
## 同一格用一件普通实墙补回门厅南墙（+1 墙）⇒ 墙 26→27、L 件 11→10。
const EXPECTED_TOTAL_WALLS := 27
const EXPECTED_TOTAL_TILES := 49
const EXPECTED_ROOM_COUNT := 4

## M 段：南向开口（2026-12-02 业主指定）。
## 世界坐标口径：门厅 planar(27.5, 2.5)、15×15 ⇒ 足迹 x[20,35] z[−5,10]；
## 走廊（hub）planar(17.5, 5.0)、5×20 ⇒ 足迹 x[15,20] z[−5,15]。
## 共墙平面 x=20 上，门厅这一侧的墙段：
##   · z∈[−5,0]  门厅西北 L 件臂（保留）
##   · z∈[0,5]   原第三/四房拆门开口（2026-10-09 已拆）
##   · z∈[5,10]  门厅西南 L 件臂（**本次拆掉**）
## ⇒ 开口从 5m 变成 z∈[0,10] 的 10m。
const SOUTH_OPENING_WALL_PLANE_X := 20.0
## 射线只取这两格：z=9.5 附近躺着「倒伏书架」`bookcase_fallen_015`（门厅设施，
## 世界 (24, 8.45) 一带），它会把射线挡下 —— 那是家具，不是墙。
## 墙层面的全范围结论由下面的**墙件扫描**（z∈(0,10) 全段）负责，射线只做连通性抽样。
const SOUTH_OPENING_OPEN_Z: Array[float] = [1.0, 5.0, 7.0]
## 补墙位置：门厅南墙 x∈[20,25] 的第一格（世界 z=10 平面，房间局部 z=+7.5）。
## Godot 节点名不允许 `.`，装载时会被清洗成 `_` —— 断言按清洗后的名字找（见 _node_name_of）。
const SOUTH_OPENING_PATCH_NODE := "WALL_south_ym5_p22.5"
const SOUTH_OPENING_PATCH_WORLD := Vector3(22.5, -24.0, 10.0)
## 门厅南墙在 x∈[25,35] 的那件（既有，不能被误拆）。
const SOUTH_OPENING_NEIGHBOR_WALL := "WALL_south_ym5_p27.5"
const SOUTH_OPENING_NEIGHBOR_WORLD := Vector3(27.5, -24.0, 10.0)

## 和平区门扇 = 99F 基地滑升门（RoomDoor3D 把门扇包的 metadata/asset_id 记为 visual_asset_id）。
const BASE99_DOOR_LIFT_ASSET_ID := "ENV-BASE99-DOOR-LIFT-22X25"
## 对照：寻常战斗房/安全房用的塔楼 A 套门扇 —— 出现它即说明和平区分支没生效。
const TOWER_DOOR_LEAF_ASSET_ID := "ENV-TOWER-DOOR-LEAF-5M"

## 摆位源房间 → 运行时房间 id（沿用原 98F 规划同名键，存档 room_progress 不受换拓扑影响）。
const ROOM_ID_BY_AUTHORED := {
	"lobby": "floor_01_entry",
	"corridor": "floor_01_hub",
	"meeting_room": "floor_01_main_02",
	"master_office": "floor_01_exit",
}
## 各房应有门向：东西贯通链（门厅→走廊→会议室→办公室）+ 门厅东上行 + 办公室西下行。
const EXPECTED_ROOM_DOORS := {
	"floor_01_entry": ["east", "west"],
	"floor_01_hub": ["east", "west"],
	"floor_01_main_02": ["east", "west"],
	"floor_01_exit": ["east", "west"],
}
## 共墙 lane 归属模型（摆位源 placement_model「同一 lane 全局只出一个实例」）下，
## 「墙归邻房、本房不重复建门墙」的门侧 —— 这是契约，不是推导结果：
##   lobby.west(x=20)  归 corridor.east
##   meeting_room.east(x=15) 归 corridor.west
##   master_office.east(x=−25) 归 meeting_room.west
const EXPECTED_DELEGATED_DOOR_SIDES := {
	"floor_01_entry": ["west"],
	"floor_01_hub": ["east"],
	"floor_01_main_02": ["east"],
	"floor_01_exit": ["east"],
}

## ⚠️ 砍层模式（TowerDescent3D.DEEPEST_PLANNED_FLOOR == 98，98F 即最深层）下的门向。
##
## 办公室（floor_01_exit）的西向门**不是**摆位源给的装饰门，它**就是**下行口：
## `TowerDescent3D._append_next_arrival_shell()` 末尾那句
## `_declare_and_register_edge(exit, lower_entry, "vertical", side…)`
## 会把 side（plan 的 exit_side = "west"）追加进该房 record 的 doors。
## 所以「97F 不存在」⇒ 那句不执行 ⇒ 西向门与门墙一并消失，办公室只剩东向那扇。
## 这不是退化，是**预期结果**：此模式下 98F 是塔底，不该再有下行口。
##
## 反向对照：把 DEEPEST_PLANNED_FLOOR 调回 85 ⇒ `_has_lower_floor = true`，
## 本表不被使用，自动回到 EXPECTED_ROOM_DOORS 的口径（四房各两门 + I 段竖边）。
const EXPECTED_ROOM_DOORS_AT_DEEPEST := {
	"floor_01_entry": ["east", "west"],
	"floor_01_hub": ["east", "west"],
	"floor_01_main_02": ["east", "west"],
	"floor_01_exit": ["east"],
}

# 只验区块00四房；办公室北侧通道自己的五只不算进原连接走廊或办公室。
const EXPECTED_FIXED_ROSTERS := {
	"floor_01_entry": {"melee_chaser": 3, "crt_lasher": 1},
	"floor_01_hub": {},
	"floor_01_main_02": {"crt_lasher": 3, "melee_chaser": 4},
	"floor_01_exit": {"melee_chaser": 3},
}
const NEW_GAME_OPENING_ROOM_ID := "facility"
const ROOFTOP_SPAWN_WORLD := Vector3(-17.5, 0.05, 2.5)
const ROOFTOP_SPAWN_TOL := 0.5

## L 段：普通门（2026-09-21 主人要求）
## 98↔99 楼梯间门 = 门厅东门 ↔ 99F 基地东门（竖直边）。
const STAIR_DOOR_OWNER_ROOM := "floor_01_entry"
const STAIR_DOOR_TARGET_ROOM := "facility"
## 99F 基地门那套普通交通门组件写在门上的标记名（SimpleTransitDoor3D.configure）。
const TRANSIT_COMPONENT_META := "simple_base_transit_v1"
## 站在门前多远按 E（组件 INTERACTION_DISTANCE_M = 3.4，这里取门内 1.6m）。
const PLAIN_DOOR_STAND_DISTANCE_M := 1.6
## 走远自动关：组件 AUTO_CLOSE_DISTANCE_M = 2.85 + AUTO_CLOSE_DELAY_S = 0.40
## + 门板 0.72s 行程，取 2.4s 留足余量。
const PLAIN_DOOR_FAR_AWAY_M := 9.0
const PLAIN_DOOR_AUTO_CLOSE_WAIT_S := 2.4

var _failures: Array[String] = []
var _checks := 0
var _walk_camera_samples := 0
var _walk_camera_crossings: Array[String] = []
const OFFICE_ROUTE_PATH := "Blocks/Stairs/OfficeNorthPassage"
const F97_OFFICE_DOOR_WALLS := {
	&"west_office": "Corridor/Structure/WallWest2",
	&"east_office": "Corridor/Structure/WallEast5",
}

## 「98F 之下还有没有层」—— 由运行时 `_floor_room_ids` 实测得出，不读常量：
## TowerDescent3D.DEEPEST_PLANNED_FLOOR 被砍到 98 时，97F 不再进 `_floor_room_ids`。
## C 段门向与 I 段下行边都以此分流（见 EXPECTED_ROOM_DOORS_AT_DEEPEST）。
var _has_lower_floor := false


func _ready() -> void:
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	if scene == null:
		_finish("TowerDescent3D.tscn 加载失败")
		return
	var tower := scene.instantiate() as TowerDescent3D
	if tower == null:
		_finish("场景根节点不是 TowerDescent3D")
		return
	tower.test_mode = true
	var args := OS.get_cmdline_user_args()
	tower.run_seed_override = 3287193630 if "--deep-shaft-only" in args else (4054884730 if "--stair-camera-pose-only" in args else SEED)
	add_child(tower)
	await _settle()

	var committed := tower.generate_through_floor_for_test(FLOOR_NUMBER)
	await _settle()
	_check(committed, "generate_through_floor_for_test(%d) 返回 false" % FLOOR_NUMBER)

	if "--f97-cable-route-only" in OS.get_cmdline_user_args():
		await _check_f97_cable_route(tower)
		_finish("")
		return
	if "--deep-shaft-only" in OS.get_cmdline_user_args():
		await _check_deep_shaft(tower)
		_finish("")
		return
	if "--stair-camera-pose-only" in OS.get_cmdline_user_args():
		await _check_stair_final_poses(tower)
		_finish("")
		return
	if "--stair-followup-only" in OS.get_cmdline_user_args():
		await _check_stair_followup(tower)
		var cloud_capture_dir := OS.get_environment("SS2_OFFICE_CLOUD_CAPTURE_DIR")
		if not cloud_capture_dir.is_empty():
			await _capture_office_cloud_keepout(tower, cloud_capture_dir)
		_finish("")
		return
	if "--office-passage-only" in OS.get_cmdline_user_args():
		await _check_north_passage(tower)
		var capture_dir := OS.get_environment("SS2_OFFICE_ENCLOSURE_CAPTURE_DIR")
		if not capture_dir.is_empty():
			await _capture_office_stair_enclosure(tower, capture_dir)
		_finish("")
		return

	# 探针前置哨兵：拿不到塔楼内部字典说明环境变了，后面的断言全无意义。
	var snapshots := tower.get("_floor_plan_snapshots") as Dictionary
	var records_by_id := tower.get("_records") as Array
	var room_by_id := tower.get("_room_by_id") as Dictionary
	var floor_rooms := tower.get("_floor_room_ids") as Dictionary
	_check(snapshots != null, "取不到 _floor_plan_snapshots")
	_check(room_by_id != null and not room_by_id.is_empty(), "取不到 _room_by_id（0 个房间）")
	_check(records_by_id != null and not records_by_id.is_empty(), "取不到 _records（0 条记录）")
	if snapshots == null or room_by_id == null or records_by_id == null:
		_finish("塔楼内部状态不可读")
		return

	# 砍层分流：97F 在不在 `_floor_room_ids` 里，决定 C 段门向与 I 段下行边怎么断言。
	_has_lower_floor = floor_rooms.has(NEXT_FLOOR_INDEX)

	var rooms := _collect_block00_rooms(room_by_id, floor_rooms)
	_check(
		rooms.size() == EXPECTED_ROOM_COUNT,
		"98F 房间数应为 %d，实得 %d（%s）"
		% [EXPECTED_ROOM_COUNT, rooms.size(), str(rooms.keys())]
	)

	_check_plan(snapshots)
	_check_shells(rooms)
	_check_anchor_door(rooms)
	_check_lane_conservation(rooms)
	_check_floor_tile_collision(rooms)
	_check_south_opening(tower, rooms)
	_check_room_lighting(rooms)
	_check_stage_holes(tower, rooms)
	_check_north_passage(tower)
	_check_descent_side(tower)
	await _check_fixed_encounters_and_doors(rooms, snapshots, tower)
	await _check_plain_doors(tower)
	await _check_new_game_opening(tower)

	_finish("")


func _finish(error_head: String) -> void:
	print("\n########## BLOCK00 98F 装配验收 ##########")
	print("-- 断言数 = %d，失败数 = %d" % [_checks, _failures.size()])
	if not error_head.is_empty():
		print("-- 前置错误: %s" % error_head)
	for message in _failures:
		print("-- FAIL: %s" % message)
	if _failures.is_empty() and error_head.is_empty():
		print("BLOCK00_ASSEMBLY_OK checks=%d" % _checks)
		get_tree().quit(0)
		return
	print("BLOCK00_ASSEMBLY_FAILED failures=%d" % (_failures.size() + (0 if error_head.is_empty() else 1)))
	get_tree().quit(1)


func _settle() -> void:
	for i in 6:
		await get_tree().process_frame
		await get_tree().physics_frame
	await get_tree().create_timer(0.35).timeout


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		return true
	_failures.append(message)
	print("  [FAIL] %s" % message)
	return false


func _check_float(actual: float, expected: float, message: String) -> bool:
	return _check(
		absf(actual - expected) <= TOL,
		"%s (actual=%s expected=%s)" % [message, str(actual), str(expected)]
	)


func _check_vec3(actual: Vector3, expected: Vector3, message: String) -> bool:
	return _check(
		actual.distance_to(expected) <= TOL,
		"%s (actual=%s expected=%s)" % [message, str(actual), str(expected)]
	)


## 98F 的四间区块00 房间（按运行时房间 id）。只认「授权壳体」标记，防止
## 生成器房表被误当成区块00 而假绿。
func _collect_block00_rooms(room_by_id: Dictionary, floor_rooms: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for room_id_value in floor_rooms.get(FLOOR_INDEX, []):
		var room_id := str(room_id_value)
		var room := room_by_id.get(room_id) as DungeonRoom3D
		if room == null:
			continue
		if not room.authored_layout_shell:
			continue
		result[room_id] = room
	return result


func _check_plan(snapshots: Dictionary) -> void:
	print("\n---- A. 98F plan 被区块00 接管 ----")
	var plan := snapshots.get(FLOOR_INDEX, {}) as Dictionary
	if not _check(not plan.is_empty(), "98F 无 plan snapshot"):
		return
	_check(
		bool(plan.get("authored_layout", false)),
		"98F plan 未被区块00 接管（authored_layout != true）"
	)
	_check(
		str(plan.get("authored_layout_asset_id", "")) == BLOCK00_LAYOUT_ASSET_ID,
		"plan authored_layout_asset_id=%s 期望 %s"
		% [str(plan.get("authored_layout_asset_id", "")), BLOCK00_LAYOUT_ASSET_ID]
	)
	_check(
		str(plan.get("authored_layout_version", "")) == BLOCK00_LAYOUT_VERSION,
		"plan authored_layout_version=%s 期望 %s"
		% [str(plan.get("authored_layout_version", "")), BLOCK00_LAYOUT_VERSION]
	)
	_check_float(
		float(plan.get("authored_layout_planar_z_shift_m", -999.0)),
		EXPECTED_PLANAR_Z_SHIFT,
		"平面 z 平移量（摆位源块内原点 → 98F 平面）"
	)
	_check(
		str(plan.get("exit_side", "")) == "west",
		"98F exit_side=%s 期望 west（下行走办公室西墙）" % str(plan.get("exit_side", ""))
	)
	# 房间 id 必须沿用原 98F 同名键，否则存档 room_progress / 到达门事务会错位。
	var specs := plan.get("rooms", []) as Array
	_check(specs.size() == EXPECTED_ROOM_COUNT, "plan 房间数=%d 期望 %d" % [specs.size(), EXPECTED_ROOM_COUNT])
	var ids: Array[String] = []
	for value in specs:
		ids.append(str((value as Dictionary).get("id", "")))
	for room_id in ROOM_ID_BY_AUTHORED.values():
		_check(str(room_id) in ids, "plan 缺房间 id=%s（存档键必须沿用）" % str(room_id))
	var entry_spec := _spec_by_key(specs, "entry")
	_check(
		(entry_spec.get("position", Vector2.ZERO) as Vector2).is_equal_approx(EXPECTED_ENTRY_PLANAR),
		"门厅落位=%s 期望 %s（99→98 楼梯下端锚点不可动）"
		% [str(entry_spec.get("position", Vector2.ZERO)), str(EXPECTED_ENTRY_PLANAR)]
	)
	_check(
		(entry_spec.get("dimensions", Vector2.ZERO) as Vector2).is_equal_approx(EXPECTED_ENTRY_DIMS),
		"门厅尺寸=%s 期望 %s" % [str(entry_spec.get("dimensions", Vector2.ZERO)), str(EXPECTED_ENTRY_DIMS)]
	)


func _spec_by_key(specs: Array, key: String) -> Dictionary:
	for value in specs:
		var spec := value as Dictionary
		if str(spec.get("key", "")) == key:
			return spec
	return {}


func _check_shells(rooms: Dictionary) -> void:
	print("\n---- B/C. 授权壳体 + 组件计数 ----")
	var manifest := Block00MasterOfficeLayout3D.load_manifest()
	if not _check(not manifest.is_empty(), "区块00 摆位源加载失败"):
		return
	var manifest_errors := Block00MasterOfficeLayout3D.validate_manifest(manifest)
	_check(manifest_errors.is_empty(), "摆位源自检失败: %s" % str(manifest_errors))
	var expected := _expected_roles_by_room(manifest)

	var total_corner := 0
	var total_solid := 0
	var total_door_wall := 0
	var total_tile := 0
	var total_doors := 0
	var total_delegated := 0
	for authored_id_value in ROOM_ID_BY_AUTHORED.keys():
		var authored_id := str(authored_id_value)
		var room_id := str(ROOM_ID_BY_AUTHORED[authored_id])
		var room := rooms.get(room_id) as DungeonRoom3D
		if not _check(room != null, "缺房间 %s（%s）" % [room_id, authored_id]):
			continue
		# B. 走的是授权壳体路径，且资产身份对上。
		_check(room.authored_layout_shell, "%s 未走授权壳体（authored_layout_shell=false）" % room_id)
		_check(
			bool(room.get_meta("authored_layout_shell", false)),
			"%s 缺 authored_layout_shell 元数据（壳体可能没建）" % room_id
		)
		_check(
			str(room.get_meta("authored_layout_asset_id", "")) == BLOCK00_LAYOUT_ASSET_ID,
			"%s 资产 ID=%s 期望 %s"
			% [room_id, str(room.get_meta("authored_layout_asset_id", "")), BLOCK00_LAYOUT_ASSET_ID]
		)
		_check(
			str(room.authored_layout_room_id) == authored_id,
			"%s authored_room_id=%s 期望 %s" % [room_id, str(room.authored_layout_room_id), authored_id]
		)
		_check(
			(room.get_meta("authored_layout_unresolved_instances", []) as Array).is_empty(),
			"%s 有组件无法解析：%s" % [room_id, str(room.get_meta("authored_layout_unresolved_instances", []))]
		)

		# C. 运行时计数 vs 摆位源计数。
		var want := expected.get(authored_id, {}) as Dictionary
		var want_corner := int(want.get("corner_l", 0))
		var want_wall := int(want.get("solid_wall", 0)) + int(want.get("door_wall", 0))
		var want_tile := int(want.get("floor_tile", 0))
		var got_corner := int(room.get_meta("authored_layout_corner_count", -1))
		var got_solid := int(room.get_meta("authored_layout_solid_wall_count", -1))
		var got_door_wall := int(room.get_meta("authored_layout_door_wall_count", -1))
		var got_tile := int(room.get_meta("authored_layout_floor_tile_count", -1))
		_check(
			got_corner == want_corner,
			"%s L 角件=%d 期望 %d" % [room_id, got_corner, want_corner]
		)
		_check(
			got_tile == want_tile,
			"%s 地砖=%d 期望 %d" % [room_id, got_tile, want_tile]
		)
		# 门墙会「提升」：摆位源里坐在门槽上的实墙运行时会换成门墙，
		# 所以只有「墙件总量」是稳定口径。
		_check(
			got_solid + got_door_wall == want_wall,
			"%s 墙件总量=%d 期望 %d（solid=%d door_wall=%d）"
			% [room_id, got_solid + got_door_wall, want_wall, got_solid, got_door_wall]
		)
		_check(
			got_door_wall >= int(want.get("door_wall", 0)),
			"%s 门墙=%d 少于摆位源声明的 %d" % [room_id, got_door_wall, int(want.get("door_wall", 0))]
		)

		# 门向 + 委托门集合（共墙 lane 归属）。
		var doors := room.doors.duplicate()
		doors.sort()
		var want_doors := (
			EXPECTED_ROOM_DOORS_AT_DEEPEST if not _has_lower_floor else EXPECTED_ROOM_DOORS
		).get(room_id, []) as Array
		want_doors = want_doors.duplicate()
		want_doors.sort()
		_check(
			doors == want_doors,
			"%s 门向=%s 期望 %s（%s）"
			% [
				room_id,
				str(doors),
				str(want_doors),
				"98F 为最深层，无下行口" if not _has_lower_floor else "98F 之下还有层，含下行口"
			]
		)
		var delegated := (room.get_meta("authored_layout_delegated_door_sides", []) as Array).duplicate()
		delegated.sort()
		var want_delegated := (EXPECTED_DELEGATED_DOOR_SIDES.get(room_id, []) as Array).duplicate()
		want_delegated.sort()
		_check(
			delegated == want_delegated,
			"%s 委托门侧=%s 期望 %s（共墙 lane 归属）" % [room_id, str(delegated), str(want_delegated)]
		)
		total_doors += doors.size()
		total_delegated += delegated.size()

		total_corner += got_corner
		total_solid += got_solid
		total_door_wall += got_door_wall
		total_tile += got_tile

	_check(total_tile > 0 and total_corner > 0, "哨兵：组件样本数为 0（计数断言全是空跑）")
	_check(
		total_corner == EXPECTED_TOTAL_CORNER_L,
		"全场 L 角件=%d 期望 %d（共墙角件必须复用，不得重复）"
		% [total_corner, EXPECTED_TOTAL_CORNER_L]
	)
	_check(
		total_solid + total_door_wall == EXPECTED_TOTAL_WALLS,
		"全场墙件=%d 期望 %d" % [total_solid + total_door_wall, EXPECTED_TOTAL_WALLS]
	)
	_check(
		total_tile == EXPECTED_TOTAL_TILES,
		"全场地砖=%d 期望 %d" % [total_tile, EXPECTED_TOTAL_TILES]
	)
	# 每扇**未委派**的门都必须有一条门墙承接门洞（几何与门槽校验都查不出的隐形契约）。
	_check(
		total_door_wall == total_doors - total_delegated,
		"门墙数=%d 应等于「全场门数 %d − 委托门数 %d」"
		% [total_door_wall, total_doors, total_delegated]
	)


func _expected_roles_by_room(manifest: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for value in manifest.get("instances", []):
		var instance := value as Dictionary
		if str(instance.get("instance_id", "")) == "DOORWALL_east_xp20_p2.5":
			continue
		# 2026-12-02 南向开口：被拆的 L 件不进期望，补的实墙进期望。
		# 期望值仍从「摆位源声明 − 业主批准拆除 + 业主批准补墙」推出，不写死分房数字。
		var room_id := str(instance.get("room_id", ""))
		if str(instance.get("instance_id", "")) in Block00MasterOfficeLayout3D.dropped_corner_ids(room_id):
			continue
		var role := str(instance.get("slot_role", ""))
		if role == "door_leaf_preview":
			continue
		if not result.has(room_id):
			result[room_id] = {}
		var bucket := result[room_id] as Dictionary
		bucket[role] = int(bucket.get(role, 0)) + 1
	for room_id_value in result.keys():
		if str(room_id_value) == Block00MasterOfficeLayout3D.SOUTH_OPENING_ROOM_ID:
			var bucket := result[room_id_value] as Dictionary
			bucket["solid_wall"] = int(bucket.get("solid_wall", 0)) + 1
	return result


func _check_anchor_door(rooms: Dictionary) -> void:
	print("\n---- D. 门厅东门 = 99→98 楼梯下端落点 ----")
	var entry := rooms.get("floor_01_entry") as DungeonRoom3D
	if not _check(entry != null, "缺门厅 floor_01_entry"):
		return
	# 东门目标应在场（99F 基地），否则门节点不会生成。
	var east_target := str(entry.door_targets.get("east", ""))
	_check(not east_target.is_empty(), "门厅东门没有目标房间 id")
	var east_door := entry.get_door_node("east")
	if _check(east_door != null, "门厅缺东门节点"):
		_check_vec3(
			east_door.global_position,
			EXPECTED_ENTRY_EAST_DOOR_WORLD,
			"门厅东门世界坐标（楼梯下端落点）"
		)
	var east_meta := entry.get_meta("room_door_world_east", Vector3.INF) as Vector3
	_check_vec3(east_meta, EXPECTED_ENTRY_EAST_DOOR_WORLD, "门厅 room_door_world_east 元数据")
	_check_float(
		float(entry.get_meta("tower_wall_door_offset_east", 99.0)),
		0.0,
		"门厅东墙门槽偏移（15m 墙只有一个合法槽 = 0）"
	)


func _check_lane_conservation(rooms: Dictionary) -> void:
	print("\n---- E. 共墙 lane 守恒（同一位置不得出两件）----")
	var wall_keys: Dictionary = {}
	var corner_keys: Dictionary = {}
	var tile_keys: Dictionary = {}
	var wall_samples := 0
	var corner_samples := 0
	var tile_samples := 0
	for room_id_value in rooms.keys():
		var room_id := str(room_id_value)
		var room := rooms[room_id] as DungeonRoom3D
		for value in room.find_children("*", "Node3D", true, false):
			var node := value as Node3D
			if node == null:
				continue
			if node.has_meta("tower_wall_direction"):
				wall_samples += 1
				_accumulate_lane_key(
					wall_keys, room_id, node, "墙件 dir=%s" % str(node.get_meta("tower_wall_direction"))
				)
			elif node.has_meta("tower_wall_corner"):
				corner_samples += 1
				_accumulate_lane_key(
					corner_keys, room_id, node, "L 角件 %s" % str(node.get_meta("tower_wall_corner"))
				)
			elif node.has_meta("walk_plane_snap_y"):
				tile_samples += 1
				_accumulate_lane_key(tile_keys, room_id, node, "地砖")
	_check(wall_samples > 0, "哨兵：全场 0 件墙样本（lane 守恒断言空跑）")
	_check(corner_samples > 0, "哨兵：全场 0 件 L 角样本")
	_check(tile_samples > 0, "哨兵：全场 0 块地砖样本")
	print("   样本数 wall=%d corner=%d tile=%d" % [wall_samples, corner_samples, tile_samples])


## 一件组件在某个世界位置只允许出现一次。共墙双墙 / 双角件 / 双地砖都会在这里现形。
func _accumulate_lane_key(
	keys: Dictionary, room_id: String, node: Node3D, label: String
) -> void:
	var world := node.global_position
	var key := "%s|%.2f|%.2f" % [label, world.x, world.z]
	if keys.has(key):
		_check(
			false,
			"lane 冲突：%s 在 %s 与 %s 各出一件（共墙应只归声明它的房间，同房也不得重复实例）"
			% [key, str(keys[key]), room_id]
		)
		return
	keys[key] = room_id


## 摆位源 instance_id → Godot 节点名。Godot 会把 `.` 清洗成 `_`（`WALL_south_ym5_p22.5`
## 装载后是 `WALL_south_ym5_p22_5`），断言与日志都按清洗后的名字走，避免「名字差一个点」
## 被当成「墙没建」。
func _node_name_of(source_name: String) -> String:
	return source_name.replace(".", "_")


## ---- M. 南向开口（2026-12-02 业主指定：拆掉第三/第四间之间「开口以南」那面墙）----
##
## 这道墙不是独立墙件，而是门厅西南 L 件 `CORNER_LOBBY_SW` 的北向臂。
## 只丢角件会在门厅南墙 x∈[20,25] 留洞（那是同一 L 件的另一条臂），
## 所以「丢角件 + 补南墙」必须成对。本段同时盯三件事：
##   ① 角件确实不在了、补墙确实在南墙第一位、邻格南墙没被误拆；
##   ② 物理射线上 x=20 平面 z∈[0,10] 全空（10m 开口）；
##   ③ 反向哨兵：z∈[−5,0]（西北 L 件臂）必须打得中 —— 证明 ② 不是因为 mask 错而假绿。
func _check_south_opening(tower: Node, rooms: Dictionary) -> void:
	print("\n---- M. 南向开口（走廊↔门厅 z∈[0,10] 打通）----")
	var lobby := rooms.get("floor_01_entry") as DungeonRoom3D
	if not _check(lobby != null, "缺门厅 floor_01_entry，无法核对南向开口"):
		return
	var art_root := lobby.get_node_or_null("AuthoredLayoutArtRoot") as Node3D
	if not _check(art_root != null, "门厅缺 AuthoredLayoutArtRoot"):
		return
	# 诊断：门厅外壳到底挂在哪儿、叫什么名字（只在 M 段失败时看得见，成本仅一次遍历）。
	if OS.has_environment("SS2_DUMP_LOBBY_TREE"):
		print("   [dump] lobby children:")
		for child in lobby.get_children():
			var child_3d := child as Node3D
			print("      - %-34s type=%-22s world=%s" % [
				str(child.name), child.get_class(),
				str(child_3d.global_position) if child_3d != null else "-",
			])
			for sub in child.get_children():
				var sub_3d := sub as Node3D
				print("          · %-30s world=%s dir=%s corner=%s" % [
					str(sub.name), str(sub_3d.global_position) if sub_3d != null else "-",
					str(sub.get_meta("tower_wall_direction", "")),
					str(sub.get_meta("tower_wall_corner", "")),
				])
	_check(
		art_root.get_node_or_null(
			_node_name_of(Block00MasterOfficeLayout3D.SOUTH_OPENING_DROPPED_CORNER)
		) == null,
		"门厅仍存在 L 角件 %s（南向臂没拆）" % Block00MasterOfficeLayout3D.SOUTH_OPENING_DROPPED_CORNER
	)
	var patch := art_root.get_node_or_null(_node_name_of(SOUTH_OPENING_PATCH_NODE)) as Node3D
	if _check(patch != null, "门厅南墙补件 %s 不存在" % SOUTH_OPENING_PATCH_NODE):
		var patch_world := patch.global_position
		_check(
			absf(patch_world.x - SOUTH_OPENING_PATCH_WORLD.x) <= 0.25
			and absf(patch_world.z - SOUTH_OPENING_PATCH_WORLD.z) <= 0.25,
			"补的南墙世界位置=%s 期望 %s" % [str(patch_world), str(SOUTH_OPENING_PATCH_WORLD)]
		)
		_check(
			str(patch.get_meta("tower_wall_direction", "")) == "south",
			"补的南墙方向=%s 期望 south" % str(patch.get_meta("tower_wall_direction", ""))
		)
	var neighbor := art_root.get_node_or_null(_node_name_of(SOUTH_OPENING_NEIGHBOR_WALL)) as Node3D
	if _check(neighbor != null, "邻格南墙 %s 被误拆" % SOUTH_OPENING_NEIGHBOR_WALL):
		var neighbor_world := neighbor.global_position
		_check(
			absf(neighbor_world.x - SOUTH_OPENING_NEIGHBOR_WORLD.x) <= 0.25
			and absf(neighbor_world.z - SOUTH_OPENING_NEIGHBOR_WORLD.z) <= 0.25,
			"邻格南墙位置=%s 期望 %s" % [str(neighbor_world), str(SOUTH_OPENING_NEIGHBOR_WORLD)]
		)

	var space: PhysicsDirectSpaceState3D = tower.get_world_3d().direct_space_state
	# 探针高度 1.4m：高于门厅地面家具（倒伏书架/碎块 ≤0.8m），低于 2.8m 墙顶。
	# 终点 x=18.5 停在走廊内部 —— 不能取 15.0，那是走廊西墙自己的平面，
	# 射线终点落在墙体内会命中「走廊西墙」，把结论伪造成「开口没打通」。
	var probe_y := -22.6
	var probe_from_x := 25.0
	var probe_to_x := 18.5
	# ② 共墙平面 x=20 上 z∈[0,10] 必须全空（门厅↔走廊连通）。
	for z in SOUTH_OPENING_OPEN_Z:
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(probe_from_x, probe_y, z), Vector3(probe_to_x, probe_y, z), 1
		)
		var hit := space.intersect_ray(query)
		var blocker := ""
		if hit.has("collider") and hit["collider"] is Node:
			var chain: Array[String] = []
			var walker := hit["collider"] as Node
			while walker != null and chain.size() < 4:
				chain.append(str(walker.name))
				walker = walker.get_parent()
			blocker = " <- ".join(chain)
		_check(hit.is_empty(), "x=20 平面 z=%.1f 仍被挡住（%s）—— 南向墙没拆干净" % [z, blocker])
	# ②′ 墙件扫描：x=20 平面上 z∈(0,10) 不允许再有任何墙件（含被误留的 L 件臂）。
	# 判据按 meta `tower_wall_direction`（只有墙件带它），家具/设施不带 ⇒ 不会被误判。
	var stray_walls: Array[String] = []
	for room_id_value in ["floor_01_entry", "floor_01_hub"]:
		var room := rooms.get(room_id_value) as DungeonRoom3D
		if room == null:
			continue
		for value in room.find_children("*", "Node3D", true, false):
			var node := value as Node3D
			if node == null or not node.has_meta("tower_wall_direction"):
				continue
			var world := node.global_position
			if absf(world.x - SOUTH_OPENING_WALL_PLANE_X) > 0.6:
				continue
			if world.z <= 0.1 or world.z >= 9.9:
				continue
			stray_walls.append("%s@%s(%.1f,%.1f)" % [str(node.name), room_id_value, world.x, world.z])
	_check(
		stray_walls.is_empty(),
		"x=20 平面 z∈(0,10) 仍有墙件：%s（南向墙没拆干净）" % str(stray_walls)
	)
	# ③ 反向哨兵：西北 L 件臂（z∈[−5,0]）必须挡得住。
	var guard := PhysicsRayQueryParameters3D.create(
		Vector3(probe_from_x, probe_y, -2.5), Vector3(probe_to_x, probe_y, -2.5), 1
	)
	_check(
		not space.intersect_ray(guard).is_empty(),
		"反向哨兵失败：x=20 平面 z=−2.5 本应有门厅西北 L 件臂，射线却没命中（断言失去判别力）"
	)
	# 南墙 z=10 在 x∈[20,25] 必须仍挡得住（补墙生效）。
	var south_guard := PhysicsRayQueryParameters3D.create(
		Vector3(22.5, probe_y, 8.5), Vector3(22.5, probe_y, 11.5), 1
	)
	_check(
		not space.intersect_ray(south_guard).is_empty(),
		"门厅南墙 x∈[20,25] 有洞（补的实墙没生效），玩家会从西南角漏出去"
	)


## N. 房间灯（业主 2026-12-10）：
##   第三间（走廊 `floor_01_hub`）**保留顶灯且持续打开**，且没有墙面开关；
##   第四间（门厅 `floor_01_entry`）**顶灯与墙面开关整体去掉** —— 是「连灯都没有」，
##   不是「有灯不亮」，所以断言 `WastelandLight3D` 节点数为 0，不看 `is_light_enabled()`。
##
## 反向对照（改坏会变红）：
##   · 把 `Block00MasterOfficeLayout3D.ROOM_LIGHT_REMOVED_IDS` 里的 "lobby" 删掉
##     → 门厅那两条红（顶灯与开关都会照旧建出来）；
##   · 把 `DungeonRoom3D._build_content()` 的 `authored_room_light_removed` 分支删掉
##     → 同上（字段透传了但没人消费）；
##   · 把 corridor 常亮分支删掉 → 「持续打开」那条红（灯会在 detail 建好后停在关闭态）；
##   · 把 `TowerDescent3D` / `Dungeon3D` 的 `authored_room_light_removed` 透传删掉
##     → 门厅回归「有灯 + 有开关」，也是红。
func _check_room_lighting(rooms: Dictionary) -> void:
	print("\n---- N. 房间灯：第三间常亮 / 第四间无灯无开关 ----")
	var corridor := rooms.get("floor_01_hub") as DungeonRoom3D
	var lobby := rooms.get("floor_01_entry") as DungeonRoom3D
	if not _check(corridor != null and lobby != null, "缺走廊/门厅，无法核对房间灯"):
		return
	corridor.ensure_detail_built()
	var corridor_lights := corridor.find_children("*", "WastelandLight3D", true, false)
	_check(
		not corridor_lights.is_empty(),
		"第三间（走廊）没有房间灯了 —— 业主要求保留它，并持续打开"
	)
	var corridor_lit := not corridor_lights.is_empty()
	for value in corridor_lights:
		var light := value as WastelandLight3D
		corridor_lit = corridor_lit and light != null and light.is_light_enabled()
	_check(corridor_lit, "第三间（走廊）的房间灯没有保持常亮")
	_check(
		corridor.find_children("*", "RoomLightSwitch3D", true, false).is_empty(),
		"第三间（走廊）重新出现了墙面灯开关（该处 2026-10-10 已按业主批准拆除）"
	)
	lobby.ensure_detail_built()
	_check(
		lobby.find_children("*", "WastelandLight3D", true, false).is_empty(),
		"第四间（门厅）仍挂着房间灯 —— 业主要求「灯去掉」，不是关灯"
	)
	_check(
		lobby.find_children("*", "RoomLightSwitch3D", true, false).is_empty(),
		"第四间（门厅）仍挂着墙面灯开关 —— 业主要求「包括灯光开关也去掉」"
	)


func _check_floor_tile_collision(rooms: Dictionary) -> void:
	print("\n---- F. 地砖内嵌静态碰撞全关（承重归 TowerFloorStage3D）----")
	var tiles := 0
	var bodies := 0
	var live_bodies: Array[String] = []
	var live_shapes: Array[String] = []
	for room_id_value in rooms.keys():
		var room_id := str(room_id_value)
		var room := rooms[room_id] as DungeonRoom3D
		for value in room.find_children("*", "Node3D", true, false):
			var tile := value as Node3D
			if tile == null or not tile.has_meta("walk_plane_snap_y"):
				continue
			var component_id := str(tile.get_meta("authored_component_id", ""))
			if component_id not in FLOOR_TILE_COMPONENT_IDS:
				continue
			tiles += 1
			for body_value in tile.find_children("*", "StaticBody3D", true, false):
				var body := body_value as StaticBody3D
				if body == null:
					continue
				bodies += 1
				if body.collision_layer != 0:
					live_bodies.append("%s/%s layer=%d" % [room_id, str(body.name), body.collision_layer])
				for shape_value in body.find_children("*", "CollisionShape3D", true, false):
					var shape := shape_value as CollisionShape3D
					if shape != null and not shape.disabled:
						live_shapes.append("%s/%s" % [room_id, str(shape.name)])
	_check(tiles > 0, "哨兵：0 块地砖样本（碰撞去重断言空跑）")
	_check(live_bodies.is_empty(), "地砖内嵌静态碰撞未关：%s" % str(live_bodies))
	_check(live_shapes.is_empty(), "地砖内嵌碰撞形状未禁用：%s" % str(live_shapes))
	print("   样本数 tile=%d 内嵌 StaticBody=%d" % [tiles, bodies])
	_check_floor_tile_set(rooms)


## 98F 区块00 的地砖套件归属（业主 2026-12-10：「98 层地板不要用这套，改成走廊的那一套」）。
##
## 为什么单独钉这一条：套件由 `DungeonRoom3D._runtime_floor_tile_component_id()` 的
## `authored_layout_asset_id` 分支决定，改错了画面只是"换了一种地砖"，**不报错、不崩**，
## 装配门禁其余 280 项照样全绿。上面 F 段的碰撞断言对两套砖同样成立，也抓不到。
func _check_floor_tile_set(rooms: Dictionary) -> void:
	var by_room := {}
	for room_id_value in rooms.keys():
		var room_id := str(room_id_value)
		var room := rooms[room_id] as DungeonRoom3D
		for value in room.find_children("*", "Node3D", true, false):
			var tile := value as Node3D
			if tile == null or not tile.has_meta("walk_plane_snap_y"):
				continue
			var component_id := str(tile.get_meta("authored_component_id", ""))
			if component_id.is_empty():
				continue
			if not by_room.has(room_id):
				by_room[room_id] = {}
			var counts: Dictionary = by_room[room_id]
			counts[component_id] = int(counts.get(component_id, 0)) + 1
	var forbidden: Array[String] = []
	var seen := 0
	for room_id in by_room.keys():
		for component_id in (by_room[room_id] as Dictionary).keys():
			seen += 1
			if not str(component_id).begins_with(CORRIDOR_FLOOR_TILE_PREFIX):
				forbidden.append("%s/%s" % [room_id, component_id])
	_check(
		seen > 0, "哨兵：0 种地砖组件（套件归属断言空跑）"
	)
	_check(
		forbidden.is_empty(),
		"98F 区块00 必须全部用走廊套件 %s*，但仍混入：%s" % [
			CORRIDOR_FLOOR_TILE_PREFIX, str(forbidden)
		]
	)
	# 三变体都要出现：只出现 A/B 说明 parity 退化成了 % 2。
	var variants := {}
	for room_id in by_room.keys():
		for component_id in (by_room[room_id] as Dictionary).keys():
			variants[str(component_id)] = true
	for suffix in ["_A", "_B", "_C"]:
		_check(
			variants.has(CORRIDOR_FLOOR_TILE_PREFIX + suffix),
			"走廊套件缺变体 %s（parity 轮换退化成 2 分频？）" % suffix
		)
	print("   地砖套件：%d 种 %s" % [variants.size(), str(variants.keys())])


func _check_stage_holes(tower: TowerDescent3D, rooms: Dictionary) -> void:
	print("\n---- H. 楼层台座按四房真实足迹挖洞 ----")
	var stages := tower.get("_floor_stages") as Dictionary
	var stage := stages.get(FLOOR_INDEX) as Node3D
	if not _check(stage != null, "98F 无 floor stage"):
		return
	_check(
		int(stage.get_meta("floor_number", -1)) == FLOOR_NUMBER,
		"stage floor_number=%s 期望 %d" % [str(stage.get_meta("floor_number", -1)), FLOOR_NUMBER]
	)
	var holes := stage.get("additional_visual_holes") as Array
	if not _check(holes != null, "stage 取不到 additional_visual_holes"):
		return
	# 期望 = 四房真实足迹（位置/尺寸取自 plan，与拼装用的同一个房间表）。
	var snapshots := tower.get("_floor_plan_snapshots") as Dictionary
	var plan := snapshots.get(FLOOR_INDEX, {}) as Dictionary
	var expected_holes: Array[Rect2] = []
	for value in plan.get("rooms", []):
		var spec := value as Dictionary
		if not bool(spec.get("authored_layout_shell", false)):
			continue
		var position := spec.get("position", Vector2.ZERO) as Vector2
		var dimensions := spec.get("dimensions", Vector2.ZERO) as Vector2
		expected_holes.append(Rect2(position - dimensions * 0.5, dimensions))
	_check(
		holes.size() == expected_holes.size(),
		"台座挖洞数=%d 期望 %d（授权房按真实足迹挖，不叠加 15×15 方格）"
		% [holes.size(), expected_holes.size()]
	)
	for expected_rect in expected_holes:
		var matched := false
		for hole_value in holes:
			var hole := hole_value as Rect2
			if (
				absf(hole.position.x - expected_rect.position.x) <= TOL
				and absf(hole.position.y - expected_rect.position.y) <= TOL
				and absf(hole.size.x - expected_rect.size.x) <= TOL
				and absf(hole.size.y - expected_rect.size.y) <= TOL
			):
				matched = true
				break
		_check(matched, "台座缺 %s 的挖洞" % str(expected_rect))
	# 保留原 K 段对办公室中央的物理承重保障，不把它随旧出生点一起删掉。
	var office := rooms.get("floor_01_exit") as DungeonRoom3D
	var support := stage.get_node_or_null("FloorSupport") as StaticBody3D
	if _check(office != null and support != null, "缺办公室或 98F 承重体"):
		var old_spawn_floor := office.global_position
		var query := PhysicsRayQueryParameters3D.create(old_spawn_floor + Vector3.UP * 0.12, old_spawn_floor - Vector3.UP * 0.18, 1)
		var hit := office.get_world_3d().direct_space_state.intersect_ray(query)
		_check(hit.get("collider") == support and absf((hit.get("position", Vector3.INF) as Vector3).y - old_spawn_floor.y) <= TOL,
			"办公室原落脚区必须仍由 98F 同层承重，不能被下行井道挖穿：%s" % str(hit))


func _check_north_passage(tower: Node) -> void:
	print("\n---- H′. 98F办公室北侧走廊连续通行 ----")
	var stages := tower.get("_floor_stages") as Dictionary
	var stage := stages.get(FLOOR_INDEX) as Node3D
	if not _check(stage != null, "98F 无 floor stage，无法验收北侧走廊"):
		return
	var passage := tower.get_node_or_null(OFFICE_ROUTE_PATH) as OfficeNorthRoute3D
	if not _check(passage != null and passage.is_visible_in_tree(), "98F 缺 OfficeNorthPassage 正式场景"):
		return
	var layout := tower.call("_office_north_passage_layout", FLOOR_INDEX) as Dictionary
	if not _check(not layout.is_empty(), "98F 北侧走廊布局为空"):
		return
	var east := layout.get("east", Vector2.INF) as Vector2
	var passage_end := layout.get("passage_end", Vector2.INF) as Vector2
	_check(
		is_finite(east.x) and is_finite(passage_end.x),
		"98F 北侧走廊端点不是有限坐标"
	)
	var space: PhysicsDirectSpaceState3D = tower.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	var blocked: Array[String] = []
	var sample_count := 0
	var x := east.x
	# 先验收办公室裂口到走廊西端，再继续验收到楼梯上平台中心，避免只测到“看得见走廊”而漏掉楼梯口端墙。
	while x >= passage_end.x - 12.0:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(
			Basis.IDENTITY,
			Vector3(x, stage.global_position.y + 1.0, east.y)
		)
		query.collision_mask = 1
		query.collide_with_bodies = true
		query.collide_with_areas = false
		for hit in space.intersect_shape(query, 32):
			var collider := hit.get("collider") as Node
			if collider == null:
				continue
			blocked.append("x=%.2f:%s@%s" % [x, str(collider.name), str((collider as Node3D).global_position if collider is Node3D else Vector3.INF)])
		sample_count += 1
		x -= 0.5
	# 再从办公室内部沿北向穿过裂口取样；只测走廊中线会漏掉裂口本身。
	var z := east.y + 3.5
	while z >= east.y - 0.5:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(
			Basis.IDENTITY,
			Vector3(east.x, stage.global_position.y + 1.0, z)
		)
		query.collision_mask = 1
		query.collide_with_bodies = true
		query.collide_with_areas = false
		for hit in space.intersect_shape(query, 32):
			var collider := hit.get("collider") as Node
			if collider == null:
				continue
			blocked.append("z=%.2f:%s@%s" % [z, str(collider.name), str((collider as Node3D).global_position if collider is Node3D else Vector3.INF)])
		sample_count += 1
		z -= 0.25
	_check(sample_count >= 70, "北侧走廊/裂口通行采样点不足（%d）" % sample_count)
	_check(blocked.is_empty(), "北侧走廊到楼梯上口被玩家胶囊挡住：%s" % str(blocked.slice(0, 12)))
	print("   通行采样=%d，阻挡数=%d（胶囊 r=0.35m，含裂口与楼梯上口）" % [sample_count, blocked.size()])

	var floor_y := stage.global_position.y
	var seam_missing: Array[Vector2] = []
	for ix in range(-6, 7):
		for iz in range(-5, 6):
			var sample := Vector2(passage_end.x + ix * 0.2, passage_end.y + iz * 0.5)
			var from := Vector3(sample.x, floor_y + 0.12, sample.y)
			var hit := _office_passage_ray(space, from, from - Vector3.UP * 0.30, 1)
			if hit == null:
				seam_missing.append(sample)
	_check(seam_missing.is_empty(), "截图所示井口接缝缺承重（143点）：%s" % str(seam_missing.slice(0, 12)))

	var east_wall_samples := 0
	for offset in [-2.5, -1.25, 0.0, 1.25, 2.5]:
		var from := Vector3(east.x, floor_y + 1.09, east.y + float(offset))
		var hit := _office_passage_ray(space, from, from + Vector3.RIGHT * 3.0, 1)
		if hit != null and hit.name == "OfficeNorthEastCapBody":
			east_wall_samples += 1
	_check(east_wall_samples == 5, "东端实体封墙命中 %d/5" % east_wall_samples)
	_check(passage.has_node("OfficeNorthEastCap"), "东端封墙没有正式可见墙件")

	var camera_mask := TowerDescent3D.OFFICE_SOUTH_WALL_CAMERA_LAYER
	var player := tower.get("player") as Player3D
	_check(player != null and (player.collision_mask & camera_mask) == 0,
		"南墙相机盒不能进入正式角色的碰撞掩码")
	var entry_from := Vector3(east.x, floor_y + 1.09, east.y)
	var entry_camera := _office_passage_ray(space, entry_from, entry_from + Vector3.BACK * 3.5, camera_mask)
	_check(entry_camera != null and entry_camera.name == "OfficeNorthBreachSouthCameraWall"
		and bool(entry_camera.get_meta("camera_lower_wall", false)), "朝南的相机射线未命中裂口南墙代理")

	var well := layout["well"] as Rect2
	for height in [floor_y + 1.09, floor_y - 4.91]:
		var south_from := Vector3(well.get_center().x, float(height), well.end.y - 1.0)
		var south_camera := _office_passage_ray(space, south_from, south_from + Vector3.BACK * 2.0, camera_mask)
		_check(south_camera != null and south_camera.name == "OfficeNorthStairSouthCameraWall"
			and bool(south_camera.get_meta("camera_lower_wall", false)), "楼梯间南墙相机射线未命中：y=%.2f" % float(height))
	var south_outside := Vector3(well.get_center().x, floor_y + 1.09, well.end.y + 0.6)
	var south_wall := _office_passage_ray(space, south_outside, south_outside + Vector3.FORWARD * 1.4, 1)
	_check(south_wall != null and str(south_wall.name).begins_with("OfficeNorthWellSouth_"), "楼梯井南缘缺少实体围护")

	var stair_anchor := layout.get("stair_origin", passage_end) as Vector2
	var lower_from := Vector3(stair_anchor.x - 0.60, floor_y - TowerGeometry3D.FLOOR_HEIGHT_M + 1.09, stair_anchor.y)
	var lower_cap := _office_passage_ray(space, lower_from, lower_from + Vector3.RIGHT * 1.4, 1)
	_check(lower_cap == passage.get_door(OfficeNorthRoute3D.LANDING_DOOR) and lower_cap != null,
		"楼梯下平台原封墙改为交通门，关闭态必须实体阻挡")
	for wall_z in [east.y + 4.0, well.get_center().y, well.end.y - 1.0]:
		var from := Vector3(stair_anchor.x + 0.6, floor_y + 1.09, float(wall_z))
		var rim := _office_passage_ray(space, from, from + Vector3.LEFT * 1.4, 1)
		_check(rim != null and str(rim.name).begins_with("OfficeNorthWellEast_"),
			"井口东侧可误入：z=%.2f" % float(wall_z))

	_check_office_stair_enclosure(passage, space, well, layout["passage"] as Rect2, floor_y)
	# 实走放在专项入口，不干扰主装配回归对首次进房的断言。
	if "--office-passage-only" in OS.get_cmdline_user_args() and OS.get_environment("SS2_OFFICE_ENCLOSURE_CAPTURE_DIR").is_empty():
		await _walk_office_north_passage(tower, east, stair_anchor, floor_y)


func _check_office_stair_enclosure(
	passage: Node3D, space: PhysicsDirectSpaceState3D, well: Rect2, run: Rect2, floor_y: float
) -> void:
	var roof_misses: Array[Vector3] = []
	for component in [["OfficeNorthStairRoof", well], ["OfficeNorthPassageRoof", run]]:
		var roof_name := str(component[0])
		var rect := component[1] as Rect2
		var mesh := passage.get_node_or_null(NodePath(roof_name)) as MeshInstance3D
		_check(mesh != null and mesh.is_visible_in_tree()
			and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			and (mesh.layers & GameDesignConfig.SHADOW_MASK_WORLD_ONLY) != 0,
			"%s 必须投影且不遮住俯视镜头" % roof_name)
		for ix in range(5):
			for iz in range(5):
				var point := rect.position + rect.size * Vector2(ix / 4.0, iz / 4.0)
				# 从顶盖上方向下测，避免边缘点的墙碰撞先于顶盖被命中。
				var from := Vector3(point.x, floor_y + 11.98, point.y)
				var accepted: Array[String] = ["OfficeNorthStairRoofBody", "OfficeNorthPassageRoofBody"]
				if not _office_enclosure_hits(space, from, from + Vector3.DOWN * 0.22, accepted):
					roof_misses.append(from)
	_check(roof_misses.is_empty(), "封顶高度带有漏口：%s" % str(roof_misses.slice(0, 12)))

	var lower_y := floor_y - TowerGeometry3D.FLOOR_HEIGHT_M + TowerGeometry3D.STAIR_LOWER_LANDING_RAISE_M
	# The first transition retains its landing but must not have a slab in the clear slot.
	for x: float in [-11.501, -7.5, -3.501, -0.025]:
		var point := passage.to_global(Vector3(x, -12.0, 0.5))
		var support := _office_passage_ray(space, point + Vector3.UP * 0.2, point - Vector3.UP * 0.25, 1)
		_check(support != null and passage.is_ancestor_of(support), "97F 前端平台缺承重：x=%s" % x)
	var middle := passage.to_global(Vector3(-7.5, -12.0, 10.0))
	_check(_office_passage_ray(space, middle + Vector3.UP, middle - Vector3.UP, 1) == null,
		"97F 中央井槽仍有隐形楼板")

	var wall_misses: Array[Vector3] = []
	for height in [lower_y + 0.05, lower_y + 1.09, floor_y - 0.31]:
		for i in range(60):
			var z := well.position.y + (i + 0.5) * well.size.y / 60.0
			for direction in [Vector3.LEFT, Vector3.RIGHT]:
				var x := well.position.x if direction == Vector3.LEFT else well.end.x
				var edge := Vector3(x, height, z)
				var wall_names: Array[String] = ["EnclosureWall", "LandingDoorWall", "Door_East", "OfficeNorthWellEast_", "OfficeNorthWellWestSeamBody"]
				if not _office_enclosure_hits(space, edge - direction * 0.50, edge + direction * 0.42, wall_names):
					wall_misses.append(edge)
		for i in range(30):
			var x := well.position.x + (i + 0.5) * well.size.x / 30.0
			for direction in [Vector3.FORWARD, Vector3.BACK]:
				var z := well.position.y if direction == Vector3.FORWARD else well.end.y
				var edge := Vector3(x, height, z)
				var hit := _office_passage_ray(space, edge - direction * 0.72, edge + direction * 0.42, 1)
				if hit == null or not ("EnclosureWall" in str(hit.name) or "OfficeNorthWellSouth_" in str(hit.name)):
					wall_misses.append(edge)
	_check(wall_misses.is_empty(), "井底围墙脚/顶或拼缝不连续：%s" % str(wall_misses.slice(0, 12)))
	print("   OFFICE_ENCLOSURE roof=%d/50 walls=%d/540" % [
		50 - roof_misses.size(), 540 - wall_misses.size()])


# The cap overlaps the wall top. Reject unrelated coincident colliders rather than
# mistaking the first one returned by the physics server for a missing cap.
func _office_enclosure_hits(
	space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, names: Array[String]
) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.hit_from_inside = true
	var excluded: Array[RID] = []
	for i in range(8):
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return false
		var body := hit.get("collider") as Node
		if body != null:
			for prefix in names:
				if str(body.name).begins_with(prefix):
					return true
		excluded.append(hit["rid"] as RID)
	return false


func _office_passage_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int) -> Node:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask)).get("collider") as Node


func _check_stair_followup(tower: TowerDescent3D) -> void:
	var rooms := tower.get("_room_by_id") as Dictionary
	var lobby := rooms.get("floor_01_entry") as DungeonRoom3D
	if _check(lobby != null, "第四房门厅未装配"):
		lobby.ensure_detail_built()
		var snapshot := lobby.get_room_snapshot()
		_check(bool(snapshot["detail_built"]) and not bool(snapshot["fixed_lobby_clutter_enabled"]), "第四房详情已装配，固定五件关停")
		_check(int(snapshot["breakable_clutter_count"]) == 0 and lobby.get_clutter_warmup_paths().is_empty(), "第四房无易碎实例及预热引用")
		_check(lobby.has_node("AuthoredFacilities/constructivist_mural_014"), "第四房原有陈设保留")
		var reference := DungeonRoom3D.new()
		reference.configure({"room_type": "STAIR_LOBBY"})
		_check(reference.get_clutter_warmup_paths().size() == 5, "未声明关闭的安全房仍保留五件")
		reference.free()

	var stage := (tower.get("_floor_stages") as Dictionary).get(FLOOR_INDEX) as Node3D
	var passage := tower.get_node_or_null(OFFICE_ROUTE_PATH) as Node3D
	var clouds := tower.get_node_or_null("OutdoorClouds") as VfxCloudSea3D
	if _check(passage != null and clouds != null, "未装配楼梯支路或室外云海"):
		var regions := clouds.get_fallback_bounds()
		var layout := tower.call("_office_north_passage_layout", FLOOR_INDEX) as Dictionary
		var well := layout["well"] as Rect2
		var run := layout["passage"] as Rect2
		var protected := 0
		for footprint in [well, run]:
			var corner := footprint.position as Vector2
			var bounds := AABB(Vector3(corner.x, stage.global_position.y - (12.0 if footprint == well else 0.30), corner.y),
				Vector3(footprint.size.x, 23.58 if footprint == well else 11.88, footprint.size.y))
			if regions.any(func(box: AABB) -> bool: return box.size.y < 30.0 and box.encloses(bounds)):
				protected += 1
		_check(protected == 2, "云海局部避让必须覆盖整个井体及走廊")
		var volumes := clouds.get_cloud_volumes()
		var uploads := 0
		for volume in volumes:
			var material := (volume["node"] as MeshInstance3D).material_override as ShaderMaterial
			var packed := material.get_shader_parameter("fallback_regions") as PackedVector4Array
			if int(material.get_shader_parameter("fallback_count")) == regions.size() and packed.size() >= 4 \
				and Vector3(packed[0].x, packed[0].y, packed[0].z).is_equal_approx(regions[0].position) \
				and Vector3(packed[3].x, packed[3].y, packed[3].z).is_equal_approx(regions[1].end):
				uploads += 1
		_check(uploads == volumes.size() and uploads > 0, "云海与飘云材质均收到两段局部避让")
		_check(int(clouds.get_presentation_snapshot()["sea_count"]) == 1, "室外云海仍开启")
		_check_stair_camera_surfaces(tower, passage)

	var stair_b := tower.get_node_or_null("Blocks/Stairs/Stair_B") as Node3D
	if _check(stair_b != null, "99F↔98F正式楼梯缺失"):
		var rooms_base := rooms.get("facility") as DungeonRoom3D
		if not _check(rooms_base != null, "99F基地缺失"):
			return
		tower.player.global_position = rooms_base.global_position + Vector3.UP * 0.05
		tower.force_enter_room_for_test("facility")
		# 上端授权路线、下端提交到达，是两个不同的门状态。
		tower.force_open_edge_for_test("facility", "floor_01_entry")
		_check(tower.activate_arrival_between_for_test("facility", "floor_01_entry"), "99F→98F正常到达门可开启")
		await _settle()
		_check(stair_b.is_visible_in_tree(), "Stair_B 未随正式交通边激活")
		_check_stair_camera_surfaces(tower, stair_b)


func _check_deep_shaft(tower: TowerDescent3D) -> void:
	var route := tower.get_node_or_null(OFFICE_ROUTE_PATH) as OfficeNorthRoute3D
	if not _check(route != null and route.is_visible_in_tree(), "98–97F 支路未激活"):
		return
	var host := route.get_node_or_null("DeepShaft") as Node3D
	var snapshot := route.deep_shaft_snapshot()
	if not _check(host != null and snapshot["built"] and snapshot["levels"] == 30, "缺少 30 个双跑梯段"):
		return
	_check(not (tower.get("_generated_floor_indices") as Array).has(3), "梯井不应生成 97F 整层")
	var space := tower.get_world_3d().direct_space_state
	var drop := TowerGeometry3D.FLOOR_HEIGHT_M
	var models := 0
	var floor_mesh_count := 0
	var visual_blocks: Array[String] = []
	var fracture_errors: Array[String] = []
	var open_meshes: Dictionary = {}
	for level in range(30):
		var model := route.get_node_or_null("ImportedStairwellRooftop12M" if level == 0 else "DeepShaft/ImportedStairwellRooftop12M_L%02d" % level) as Node3D
		if model == null or not model.is_visible_in_tree() or absf(model.position.y + drop * level) > 0.001:
			continue
		models += 1
		for value in model.find_children("*", "MeshInstance3D", true, false):
			var visual := value as MeshInstance3D
			if visual.name not in [&"FloorAndFlight_Walkable", &"StairwellArt_VisualOnly"]:
				continue
			floor_mesh_count += 1
			var cache_key := visual.mesh.get_instance_id()
			if not open_meshes.has(cache_key):
				var local := route.global_transform.affine_inverse() * visual.global_transform
				local.origin.y += drop * level
				open_meshes[cache_key] = [
					_shaft_mesh_blocks_slot(visual.mesh, local),
					_shaft_mesh_blocks_slot(visual.mesh, local, Vector3(-11.501, -2.5, 11.0), Vector3(-11.501, -3.7, 11.0)),
					_shaft_mesh_blocks_slot(visual.mesh, local, Vector3(-3.5, 1.08, 2.95), Vector3(-3.5, 1.08, 3.65)),
				]
			if bool(open_meshes[cache_key][0]) != (level == 29):
				visual_blocks.append("%d/%s" % [level, visual.name])
			if visual.name == &"FloorAndFlight_Walkable" and bool(open_meshes[cache_key][1]) != (level != 1):
				fracture_errors.append("梯跑/%d" % level)
			if visual.name == &"StairwellArt_VisualOnly" and bool(open_meshes[cache_key][2]) != (level == 0):
				fracture_errors.append("横栏/%d" % level)
	_check(models == 30 and floor_mesh_count == 60 and visual_blocks.is_empty(),
		"视觉井槽应在 97F 至倒数第二层通透，只有井底留板：%s" % str(visual_blocks))
	_check(fracture_errors.is_empty(), "只有 97F→96F 断梯；仅副本下跑接入口无可视横栏：%s" % str(fracture_errors))
	var rail_misses: Array[int] = []
	for level in range(1, 30):
		var y := -drop * level + 0.65
		for x in [-9.35, -7.50, -6.16]:
			# The stair side rail overlaps the corner by design; look for this rail behind it as well.
			if not _office_enclosure_hits(space, route.to_global(Vector3(x, y, 2.9)),
					route.to_global(Vector3(x, y, 3.65)), ["LandingCenterRail_L%02d" % level]):
				rail_misses.append(level)
	_check(rail_misses.is_empty(), "副本楼板临空栏杆不挡人：%s" % str(rail_misses))
	var base := tower.get_node_or_null("Blocks/Rooftop/CrossTowerRoute/LandscapeFoundation/Tower1FoundationBox") as MeshInstance3D
	_check(base != null and not base.visible and base.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"主塔外景底座必须暂时隐藏且无碰撞")
	# One ray through the full depth: even a hidden physics plate on any intermediate floor fails.
	var bottom_y := float(snapshot["bottom_offset_y"])
	var slot_start := route.to_global(Vector3(-7.5, -1.0, 10.0))
	var slot_end := route.to_global(Vector3(-7.5, bottom_y - 0.4, 10.0))
	var plate_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(slot_start, slot_end, 1))
	var terminal := host.get_node_or_null("TerminalFloorBody")
	_check(terminal != null and plate_hit.get("collider") == terminal
		and absf((plate_hit.get("position", Vector3.INF) as Vector3).y - (route.global_position.y + bottom_y)) < 0.015,
		"中央竖井首个承重命中应在真正井底，实际：%s" % str(plate_hit))
	var capture_dir := OS.get_environment("SS2_DEEP_SHAFT_CAPTURE_DIR")
	if not capture_dir.is_empty():
		await _capture_open_shaft(tower, route, capture_dir)
	if "--deep-shaft-capture-only" in OS.get_cmdline_user_args():
		_check(not capture_dir.is_empty(), "未提供梯井截图输出目录")
		return
	var player := tower.player
	var upper_x := -TowerGeometry3D.STAIR_UPPER_LANE_OFFSET_M
	var lower_x := -TowerGeometry3D.STAIR_LOWER_LANE_OFFSET_M
	var turn_z := TowerGeometry3D.STAIR_TURN_CENTER_M
	# Both physical layers must match the new void; neighboring sections remain intact.
	for level in [0, 1, 2, 29]:
		var y := -drop * float(level)
		var from := route.to_global(Vector3(upper_x, y - 2.3, 11.0))
		var to := route.to_global(Vector3(upper_x, y - 4.0, 11.0))
		for mask in [1, TowerDescent3D.STAIR_UNDERSIDE_CAMERA_LAYER]:
			_check((_office_passage_ray(space, from, to, mask) == null) == (level == 1),
				"断梯不应保留隐形承重或镜头板，且相邻梯段须保留：层 %d mask %d" % [level, mask])
	player.global_position = route.to_global(Vector3(upper_x, 0.08, 0.5))
	player.velocity = Vector3.ZERO
	await _settle()
	var recovery_count := int(player.get("_fall_recovery_count"))
	for point: Vector3 in [Vector3(upper_x, -drop * 0.5, turn_z), Vector3(lower_x, -drop * 0.5, turn_z),
			Vector3(lower_x, -drop, 0.5), Vector3(upper_x, -drop, 0.5), Vector3(upper_x, -drop - 0.9, 5.5)]:
		if not await _walk_office_passage_to(player, route.to_global(point)):
			return
	await _push_into_broken_stair_stop(player, route, host.get_node_or_null("BrokenStairStopUpper"), Vector3.BACK, 6.0, 7.2)
	# The far lip is not reachable from 97F; place the test actor there to inspect it independently.
	player.global_position = route.to_global(Vector3(upper_x, -drop - 4.95, 16.0))
	player.velocity = Vector3.ZERO
	await _settle()
	await _push_into_broken_stair_stop(player, route, host.get_node_or_null("BrokenStairStopLower"), Vector3.FORWARD, 14.7, 16.0)
	_check(int(player.get("_fall_recovery_count")) == recovery_count, "两端撞上空阻挡时不能触发坠落回收")
	print("DEEP_SHAFT_BREAK_VERIFIED 97F_to_96F")


func _push_into_broken_stair_stop(player: Player3D, route: Node3D, stop: Node, direction: Vector3,
		min_z: float, max_z: float) -> void:
	var collided := false
	player.set_test_move_direction(route.global_basis * direction)
	for i in 120:
		await get_tree().physics_frame
		for j in player.get_slide_collision_count():
			if stop != null and player.get_slide_collision(j).get_collider() == stop:
				collided = true
	player.set_test_move_direction(Vector3.ZERO)
	var at := route.to_local(player.global_position)
	_check(collided and at.z > min_z and at.z < max_z and player.is_on_floor(),
		"断口须挡住正式玩家并保留脚下承重：停在 %s，命中=%s" % [at, collided])


func _capture_open_shaft(tower: TowerDescent3D, route: OfficeNorthRoute3D, capture_dir: String) -> void:
	if not _check(DisplayServer.get_name() != "headless" and DirAccess.dir_exists_absolute(capture_dir),
		"梯井画面验收需要真实渲染窗口和已存在的输出目录"):
		return
	for value in tower.find_children("*", "CanvasLayer", true, false):
		(value as CanvasLayer).hide()
	var camera := Camera3D.new()
	camera.fov = 67.0
	camera.far = 400.0
	add_child(camera)
	var fill := OmniLight3D.new()
	fill.omni_range = 34.0
	fill.light_energy = 2.5
	camera.add_child(fill)
	get_tree().paused = true
	camera.make_current()
	for level in [1, 2]:
		var y := -TowerGeometry3D.FLOOR_HEIGHT_M * float(level)
		camera.global_position = route.to_global(Vector3(-7.5, y + 6.5, 10.7))
		camera.look_at(route.to_global(Vector3(-7.5, y - 14.0, 10.0)))
		await get_tree().process_frame
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		var image := get_viewport().get_texture().get_image()
		var filename := "shaft_%dF.png" % (98 - level)
		_check(not image.is_empty() and image.save_png(capture_dir.path_join(filename)) == OK,
			"未能保存实际井道画面：%s" % filename)
	camera.global_position = route.to_global(Vector3(-7.9, -9.8, 4.0))
	camera.look_at(route.to_global(Vector3(-11.3, -17.1, 13.6)))
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var broken_view := get_viewport().get_texture().get_image()
	_check(not broken_view.is_empty() and broken_view.save_png(capture_dir.path_join("shaft_break_97F_96F.png")) == OK,
		"未能保存 97F→96F 断梯近景")
	get_tree().paused = false
	camera.queue_free()


func _shaft_mesh_blocks_slot(mesh: Mesh, local: Transform3D,
		from := Vector3(-7.5, -11.7, 10.0), to := Vector3(-7.5, -12.28, 10.0)) -> bool:
	# Inspect indexed triangles, not the mesh bounds.
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			var a := local * points[indices[i]]
			var b := local * points[indices[i + 1]]
			var c := local * points[indices[i + 2]]
			if Geometry3D.segment_intersects_triangle(from, to, a, b, c) != null:
				return true
	return false


func _check_stair_final_poses(tower: TowerDescent3D) -> void:
	var player := tower.player
	var rooms := tower.get("_room_by_id") as Dictionary
	var facility := rooms["facility"] as DungeonRoom3D
	player.global_position = facility.global_position + Vector3.UP * 0.05
	tower.force_enter_room_for_test("facility")
	tower.force_open_edge_for_test("facility", "floor_01_entry")
	await _settle()
	var layer := TowerDescent3D.STAIR_UNDERSIDE_CAMERA_LAYER
	var space := tower.get_world_3d().direct_space_state
	for root_path in ["Blocks/Stairs/Stair_B", OFFICE_ROUTE_PATH]:
		var connector := tower.get_node_or_null(root_path) as Node3D
		if not _check(connector != null and connector.is_visible_in_tree(), "最终机位：连接器未激活 " + root_path):
			continue
		_check_stair_descent_camera(tower, connector)
		for piece in ["UpperFlightCameraSlab", "LowerFlightCameraSlab", "UpperLandingCameraSlab"]:
			var slab := connector.get_node(piece) as StaticBody3D
			var shape := slab.get_child(0) as CollisionShape3D
			var box := shape.shape as BoxShape3D
			if (root_path == "Blocks/Stairs/Stair_B" and piece == "UpperFlightCameraSlab") \
					or (root_path == OFFICE_ROUTE_PATH and piece == "LowerFlightCameraSlab"):
				_check_stair_camera_proxy_drop(tower, connector, slab, shape, box)
			for z_fraction: float in [-0.36, 0.0, 0.36]:
				var target := shape.to_global(Vector3(0.0, 0.0, box.size.z * z_fraction))
				# 旧探针在板边外，真正机位在叠加鼠标和调试位移后进入板的投影。
				var side := shape.global_basis.x * (box.size.x * 0.5 + 0.50)
				player.global_position = target + side - Vector3.UP * 3.0
				player.rotation = Vector3.ZERO
				player.camera_feedback.look_offset = -side.normalized() * 0.35 + Vector3.UP * 0.3
				player.set("_debug_camera_pan_offset", -side + side.normalized() * 0.35)
				tower.set("_camera_trailing_current_m", 0.0)
				tower.set("_camera_lift_current_m", 0.0)
				tower.set("_camera_stair_slab_drop_current_m", 0.0)
				tower.call("_update_camera_stair_slab_drop", 1.0 / 60.0, true)
				tower.call("_apply_indoor_camera_pose")
				var camera := player.camera.global_position
				var local := shape.to_local(camera)
				_check(local.y <= -box.size.y * 0.5 - 0.36 or absf(local.x) > box.size.x * 0.5 + 0.40,
					"%s %s 板边叠加偏移后仍穿板：%s" % [connector.name, piece, local])
			if piece == "UpperLandingCameraSlab":
				continue
			# 同一条梯板上实际走行的一侧：镜头向上坡偏移也不能当成头顶楼板。
			player.reset_debug_camera_adjustments()
			for i in range(1, 10):
				var local := Vector3(0.0, box.size.y * 0.5 + 0.025, (i / 10.0 - 0.5) * box.size.z)
				player.global_position = shape.to_global(local)
				player.camera_feedback.look_offset = shape.global_basis.z.slide(Vector3.UP).normalized() * 1.35
				tower.set("_camera_trailing_current_m", 0.0)
				tower.set("_camera_stair_slab_drop_current_m", 0.0)
				tower.call("_update_camera_stair_slab_drop", 1.0 / 60.0, true)
				tower.call("_apply_indoor_camera_pose")
				var path_hit := _office_passage_ray(space, player.global_position + Vector3.UP * 0.75, player.camera.global_position, layer)
				_check(path_hit != slab and player.camera.global_position.y > player.global_position.y + 1.0,
					"%s %s 踩同跑第 %d 点时被自己脚下的板误拦" % [connector.name, piece, i])
	player.reset_debug_camera_adjustments()
	player.camera_feedback.look_offset = Vector3.ZERO


func _check_stair_descent_camera(tower: TowerDescent3D, connector: Node3D) -> void:
	var player := tower.player
	var space := tower.get_world_3d().direct_space_state
	var support := connector.get_node("StairUnifiedSupport") as StaticBody3D
	var stair_b := connector.name == &"Stair_B"
	var outward := Vector3.RIGHT if stair_b else Vector3.LEFT
	var forward := Vector3(outward.z, 0.0, -outward.x)
	var runs: Array[Vector3] = []
	if stair_b:
		var points: Array = connector.get_meta("path_points")
		runs.assign([points[2], points[3], points[6], points[7]])
	else:
		var upper := connector.global_position + outward * TowerGeometry3D.STAIR_UPPER_LANE_OFFSET_M
		var lower := connector.global_position + outward * TowerGeometry3D.STAIR_LOWER_LANE_OFFSET_M
		var a := forward * TowerGeometry3D.STAIR_RUN_START_M
		var b := forward * TowerGeometry3D.STAIR_RUN_END_M
		runs.assign([upper + a, upper + b + Vector3.DOWN * 6.0,
			lower + b + Vector3.DOWN * 6.0, lower + a + Vector3.DOWN * 12.0])
	player.reset_debug_camera_adjustments()
	player.rotation = Vector3.ZERO
	for lane in [0, 2]:
		var excessive_drop := 0
		var short_poses := 0
		var unsafe_poses := 0
		var worst_drop := 0.0
		var worst_height := INF
		var hits := 0
		for lateral: float in [-2.1, 0.0, 2.1]:
			for offset: float in [-1.65, 0.0, 1.65]:
				tower.set("_camera_stair_slab_drop_current_m", 0.0)
				tower.set("_camera_stair_final_drop_m", 0.0)
				tower.set("_camera_stair_final_travel", 1.0)
				for step in range(2, 29):
					var p := runs[lane].lerp(runs[lane + 1], step / 30.0) + outward * lateral
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
						p + Vector3.UP * 0.8, p - Vector3.UP * 0.8, support.collision_layer, [player.get_rid()]))
					if hit.get("collider") != support:
						continue
					hits += 1
					player.global_position = (hit["position"] as Vector3) + Vector3.UP * 0.02
					player.camera_feedback.look_offset = Vector3.BACK * offset
					tower.set("_camera_trailing_current_m", TowerDescent3D.CAMERA_DEFAULT_TRAILING_M)
					tower.set("_camera_lift_current_m", 0.0)
					tower.call("_update_camera_stair_slab_drop", 1.0 / 60.0, true)
					tower.call("_apply_indoor_camera_pose", 1.0 / 60.0)
					var height := player.camera.global_position.y - player.global_position.y
					var drop := float(tower.get("_camera_stair_slab_drop_target_m"))
					worst_drop = maxf(worst_drop, drop)
					worst_height = minf(worst_height, height)
					if drop > 0.01:
						excessive_drop += 1
					if height < TowerDescent3D.CAMERA_HEIGHT_M * 0.9:
						short_poses += 1
					var obstruction := _office_passage_ray(space, player.global_position + Vector3.UP * 0.75,
						player.camera.global_position, TowerDescent3D.STAIR_UNDERSIDE_CAMERA_LAYER)
					if obstruction != null and obstruction.get_parent() == connector:
						unsafe_poses += 1
		print("STAIR_DESCENT %s lane=%d samples=%d probe_frames=%d short_frames=%d crossings=%d worst_drop=%.3f min_height=%.3f" % [
			connector.name, lane, hits, excessive_drop, short_poses, unsafe_poses, worst_drop, worst_height])
		_check(hits == 243 and excessive_drop == 0 and short_poses == 0 and unsafe_poses == 0,
			"%s 梯面路线 %d 镜头应保留正常高度且不横切楼板" % [connector.name, lane])
	player.camera_feedback.look_offset = Vector3.ZERO
	tower.set("_camera_stair_slab_drop_current_m", 0.0)
	tower.set("_camera_stair_final_drop_m", 0.0)
	tower.set("_camera_stair_final_travel", 1.0)


func _check_stair_camera_proxy_drop(tower: TowerDescent3D, connector: Node3D,
		slab: StaticBody3D, shape: CollisionShape3D, box: BoxShape3D) -> void:
	var player := tower.player
	var space := tower.get_world_3d().direct_space_state
	var support := connector.get_node("StairUnifiedSupport") as StaticBody3D
	var layer := TowerDescent3D.STAIR_UNDERSIDE_CAMERA_LAYER
	var previous := player.global_position
	var label := "%s %s" % [connector.name, slab.name]
	for fraction: float in [-0.35, 0.0, 0.35]:
		var top := shape.to_global(Vector3(0.0, box.size.y * 0.5, box.size.z * fraction))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			top + Vector3.UP, top - Vector3.UP, support.collision_layer, [player.get_rid()]))
		if not _check(hit.get("collider") == support, "%s %.2f 找不到正式承重面" % [label, fraction]):
			continue
		var feet: Vector3 = hit["position"]
		# 支路的承重坡和相机代理斜率不同，验相机代理的原始坐标，不要求处处等距。
		var gap := feet.y - top.y
		var offset_ok := absf(gap - 0.30) < 0.015
		if connector.name == &"OfficeNorthPassage":
			var expected_y := connector.global_position.y - 9.139326 - 0.30
			offset_ok = absf(slab.global_position.y - expected_y) < 0.001 and gap > 0.25
		_check(offset_ok, "%s %.2f 避让板位置错误，承重净空 %.3fm" % [label, fraction, gap])
		player.global_position = feet + Vector3.UP * 0.02
		_check(bool(tower.call("_is_player_on_or_above_camera_stair_slab", slab))
			and _office_passage_ray(space, player.global_position, player.global_position + Vector3.UP * 3.0, layer) != slab,
			"%s %.2f 实际承重面上的角色误触发" % [label, fraction])
		_check(_office_passage_ray(space, top - Vector3.UP * 0.60, top + Vector3.UP * 0.05, layer) == slab,
			"%s %.2f 板下漏接镜头射线" % [label, fraction])
	player.global_position = previous


func _check_stair_camera_surfaces(tower: TowerDescent3D, connector: Node3D) -> void:
	var layer := TowerDescent3D.STAIR_UNDERSIDE_CAMERA_LAYER
	var player := tower.player
	var space := tower.get_world_3d().direct_space_state
	var previous := player.global_position
	var prior_trailing: float = tower.get("_camera_trailing_current_m")
	tower.set("_camera_trailing_current_m", 0.0)
	var found := {"upper": 0, "lower": 0, "landing": 0, "approach": 0}
	var floor_modules := 0
	for tile in connector.get_children():
		if str(tile.name) == "OfficeNorthEntryFloor" or (str(tile.name).begins_with("StairApproachFloor_") and not tile is StaticBody3D):
			floor_modules += 1
	for node in connector.get_children():
		var slab := node as StaticBody3D
		if slab == null or slab.collision_layer != layer:
			continue
		var role := str(slab.get_meta("camera_stair_slab_role", ""))
		_check(found.has(role) and (slab.collision_layer & player.collision_mask) == 0,
			"%s %s 不进入玩家碰撞层" % [connector.name, slab.name])
		if not found.has(role):
			continue
		found[role] += 1
		var shape := slab.get_child(0) as CollisionShape3D
		var box := shape.shape as BoxShape3D
		for z in [-0.45, 0.0, 0.45]:
			var middle := shape.to_global(Vector3(0.0, 0.0, float(z) * box.size.z))
			_check(_office_passage_ray(space, middle - Vector3.UP, middle + Vector3.UP, layer) == slab,
				"%s %s 底面射线漏接" % [connector.name, slab.name])
		# 真正调用玩家镜头的净空查询；代理不是只挂了标签。
		var target := slab.global_position
		player.global_position = target - Vector3.UP * 3.0 - player.camera_feedback.look_offset.slide(Vector3.UP)
		var limit := float(tower.call("_find_stair_slab_camera_clearance_height", 10.0))
		_check(limit >= 1.25 and limit < 3.0, "%s %s 未压低正式相机：%.3f" % [connector.name, slab.name, limit])
		# 上方反向对照取盒体自己的顶面。不能复用带鼠标偏移的下方 X/Z，
		# 否则在斜坡上会把上一站的鼠标位置当成玩家脚底高度。
		player.global_position = shape.to_global(Vector3(0.0, box.size.y * 0.5 + 0.02, 0.0))
		_check(bool(tower.call("_is_player_on_or_above_camera_stair_slab", slab)),
			"%s %s 站在顶面应跳过" % [connector.name, slab.name])
	var upper := connector.get_node_or_null("UpperFlightCameraSlab") as Node3D
	var lower := connector.get_node_or_null("LowerFlightCameraSlab") as Node3D
	if upper != null and lower != null:
		var gap := (upper.global_position + lower.global_position) * 0.5
		_check(_office_passage_ray(space, gap - Vector3.UP * 3.0, gap + Vector3.UP * 4.0, layer) == null,
			"%s 中间空槽不能误挡镜头" % connector.name)
	_check(found["upper"] == 1 and found["lower"] == 1 and found["landing"] == 2
		and found["approach"] == floor_modules and floor_modules > 0,
		"%s 两跑、平台或走廊基线漏件：%s / %d" % [connector.name, found, floor_modules])
	print("STAIR_CAMERA_SURFACES %s %s" % [connector.name, found])
	player.global_position = previous
	tower.set("_camera_trailing_current_m", prior_trailing)


func _capture_office_cloud_keepout(tower: TowerDescent3D, capture_dir: String) -> void:
	if not _check(DisplayServer.get_name() != "headless" and DirAccess.dir_exists_absolute(capture_dir), "云海对照需要真实渲染窗口和已有目录"):
		return
	var clouds := tower.get_node("OutdoorClouds") as VfxCloudSea3D
	var stage := (tower.get("_floor_stages") as Dictionary)[FLOOR_INDEX] as Node3D
	var layout := tower.call("_office_north_passage_layout", FLOOR_INDEX) as Dictionary
	var stair := layout["stair_origin"] as Vector2
	var focus := Vector3(stair.x - 7.5, stage.global_position.y, stair.y + 0.6)
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = focus + Vector3(0.0, 9.0, 1.3)
	camera.look_at(focus)
	camera.make_current()
	for value in tower.find_children("*", "CanvasLayer", true, false):
		(value as CanvasLayer).hide()
	get_tree().paused = true
	var passage := tower.get_node(OFFICE_ROUTE_PATH)
	var pieces: Array[AABB] = passage.get_meta("outdoor_cloud_keepouts")
	var empty: Array[AABB] = []
	var viewport := get_viewport()
	RenderingServer.viewport_set_update_mode(viewport.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	var captures: Array[Image] = []
	for state in ["on", "off", "clouds_hidden"]:
		clouds.register_runtime_keepouts("office_north", pieces if state == "on" else empty)
		clouds.visible = state != "clouds_hidden"
		await get_tree().process_frame
		for frame in range(3):
			RenderingServer.force_draw(false)
		var image := viewport.get_texture().get_image()
		if not _check(image != null and not image.is_empty(), "云海对照未读到渲染图"):
			break
		captures.append(image)
		_check(image.save_png(capture_dir.path_join("stair_cloud_%s.png" % state)) == OK, "云海对照截图写出失败：" + state)
	clouds.register_runtime_keepouts("office_north", pieces)
	clouds.show()
	get_tree().paused = false
	if captures.size() == 3:
		var with_mask := _cloud_capture_difference(captures[0], captures[2])
		var without_mask := _cloud_capture_difference(captures[1], captures[2])
		print("OFFICE_CLOUD_RENDER mean_diff_on=%.6f mean_diff_off=%.6f" % [with_mask, without_mask])
		_check(without_mask > 0.005 and with_mask < without_mask * 0.5, "局部避让未明显降低室内云海影响")


func _cloud_capture_difference(a: Image, b: Image) -> float:
	var center := a.get_size() / 2
	var total := 0.0
	for dy in range(-60, 61, 4):
		for dx in range(-60, 61, 4):
			var x := center.x + dx
			var y := center.y + dy
			var from := a.get_pixel(x, y)
			var to := b.get_pixel(x, y)
			total += (absf(from.r - to.r) + absf(from.g - to.g) + absf(from.b - to.b)) / 3.0
	return total / 961.0


func _capture_office_stair_enclosure(tower: TowerDescent3D, capture_dir: String) -> void:
	if not _check(DisplayServer.get_name() != "headless" and DirAccess.dir_exists_absolute(capture_dir), "围护画面复核需要真实渲染窗口与现有输出目录"):
		return
	var stages := tower.get("_floor_stages") as Dictionary
	var stage := stages.get(FLOOR_INDEX) as Node3D
	var layout := tower.call("_office_north_passage_layout", FLOOR_INDEX) as Dictionary
	if not _check(stage != null and not layout.is_empty(), "画面复核缺少 98F 布局"):
		return
	var roof := tower.get_node_or_null(OFFICE_ROUTE_PATH + "/OfficeNorthStairRoof") as MeshInstance3D
	var sun := tower.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if not _check(roof != null and sun != null, "画面复核缺少顶盖或太阳"):
		return
	var stair := layout["stair_origin"] as Vector2
	var focus := Vector3(stair.x - 7.5, stage.global_position.y, stair.y + 0.6)
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = focus + Vector3(0.0, 9.0, 1.3)
	camera.look_at(focus)
	camera.make_current()
	for value in tower.find_children("*", "CanvasLayer", true, false):
		(value as CanvasLayer).hide()
	# Freeze the clock and hold one downward sun direction for an A/B render. Only
	# the roof mesh changes between the two images; the gameplay collider stays in place.
	get_tree().paused = true
	sun.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	var luma: Array[float] = []
	var viewport := get_viewport()
	RenderingServer.viewport_set_update_mode(viewport.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	for state in [false, true]:
		roof.visible = state
		await get_tree().process_frame
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		var image := viewport.get_texture().get_image()
		if not _check(image != null and not image.is_empty(), "未读到真实渲染图像"):
			break
		var filename := "stair_roof_on.png" if state else "stair_roof_off.png"
		_check(image.save_png(capture_dir.path_join(filename)) == OK, "无法写出 %s" % filename)
		var p := image.get_size() / 2
		var total := 0.0
		for dy in range(-24, 25, 4):
			for dx in range(-24, 25, 4):
				total += image.get_pixel(p.x + dx, p.y + dy).get_luminance()
		luma.append(total / 169.0)
	roof.show()
	get_tree().paused = false
	if luma.size() == 2:
		print("OFFICE_STAIR_RENDER luma_roof_off=%.4f luma_roof_on=%.4f" % luma)
		_check(luma[0] - luma[1] > 0.015, "开启顶盖后，上平台未在同机位太阳下变暗")


func _check_f97_cable_route(tower: TowerDescent3D) -> void:
	var route := tower.get_node_or_null(OFFICE_ROUTE_PATH) as OfficeNorthRoute3D
	if not _check(route != null and route.is_visible_in_tree() and route.scene_file_path.ends_with(".tscn"),
		"98–97F必须使用可编辑的正式PackedScene"):
		return
	var floor97 := route.get_node("Floor97") as Node3D
	var corridor := floor97.get_node("Footprints/Corridor") as Node3D
	_check(is_equal_approx(floor97.global_position.y, -35.9), "97F接驳与左转段必须和楼梯井底同高")
	var doors := route.get_route_doors()
	_check(doors.size() == 4, "应恰有入口、左右两个侧门和端门")
	_check(_has_local_f97_status_lenses(floor97, doors), "97F墙件和门扇必须只在本实例遮掉黄色灯片")
	for side in ["West", "East"]:
		var office := floor97.get_node("Office" + side) as Node3D
		var footprint := floor97.get_node("Footprints/Office" + side) as Node3D
		_check(office.get_meta("template_id") == "safe_15x15" and footprint.get_meta("size_xz_m") == Vector2(15, 15),
			"两侧均为15×15安全房模板单室 " + side)
		_check(floor97.get_node("Dressing/" + side + "OfficeCables").get_child_count() >= 8, "办公室需有足量电缆 " + side)
	var clouds := tower.get_node("OutdoorClouds") as VfxCloudSea3D
	var exclusions := clouds.get_fallback_bounds()
	var space := tower.get_world_3d().direct_space_state
	_check_f97_grid(route, floor97, space)
	_check_f97_office_door_fit(route, floor97, space)
	_check_f97_cable_terminals(floor97)
	_check_f97_lighting_and_foundation(tower, route, floor97)
	_check_f97_wall_damage_variants(floor97, space)
	var checked_points := 0
	for p in floor97.get_node("Footprints").get_children():
		var marker := p as Node3D
		var size := marker.get_meta("size_xz_m") as Vector2
		var sample_counts := Vector2i(ceili(size.x), ceili(size.y))
		var missing := 0
		for i in range(sample_counts.x):
			for j in range(sample_counts.y):
				var local := Vector3((float(i + 0.5) / sample_counts.x - 0.5) * size.x,
					0.0, (float(j + 0.5) / sample_counts.y - 0.5) * size.y)
				var point := marker.to_global(local)
				var hit := _office_passage_ray(space, point + Vector3.UP * 0.07, point - Vector3.UP * 0.23, 1)
				if hit == null or not floor97.is_ancestor_of(hit):
					missing += 1
				checked_points += 1
		_check(missing == 0, "%s承重缺口=%d" % [marker.name, missing])
		var below := marker.global_position - Vector3.UP * 0.6
		var slab := _office_passage_ray(space, below, below + Vector3.UP, TowerDescent3D.STAIR_UNDERSIDE_CAMERA_LAYER)
		_check(slab != null and (tower.player.collision_mask & (slab as StaticBody3D).collision_layer) == 0,
			"%s必须有独立镜头楼板" % marker.name)
		_check(exclusions.any(func(box: AABB) -> bool:
			return box.has_point(marker.global_position + Vector3.UP * 2.0)), "%s云雾避让实际上传" % marker.name)
	var red := floor97.get_node("DoorSockets/Terminus/TerminusRed") as OmniLight3D
	var terminus := route.get_door(OfficeNorthRoute3D.TERMINUS_DOOR)
	_check(terminus != null and not terminus.openable and not terminus.is_open, "北端门有实体但未开放" )
	if terminus != null:
		var local_lamp := terminus.to_local(red.global_position)
		var ref_lamp := red.get_meta("reference_door_local_offset") as Vector3
		_check(local_lamp.distance_to(ref_lamp) < 0.001 and red.light_color.r > 0.95 and red.light_color.g < 0.20,
			"端门灯应复制基地门相对位置并转红")
		_check(local_lamp.z < -1.0 and local_lamp.y > 2.0, "红灯必须落在端门走廊侧")
	var curve_count := 0
	var clamps := 0
	var total := 0.0
	var first_stations := {}
	var truncated := 0
	var density: Array[int] = [0, 0, 0, 0]
	for node in floor97.find_children("*", "Path3D", true, false):
		var path := node as Path3D
		if path.curve == null or path.curve.point_count < 2 or not path.has_node("CablePresentation/JacketAndTracer"):
			truncated += 1
			continue
		if not is_equal_approx(float(path.get("diameter_m")), 0.30):
			truncated += 1
		curve_count += 1
		total += path.curve.get_baked_length()
		if str(path.name).begins_with("Trunk_"):
			var start_z := floor97.to_local(path.to_global(path.curve.get_point_position(0))).z
			var d := corridor.position.z + float((corridor.get_meta("size_xz_m") as Vector2).y) * 0.5 - start_z
			if d < 5.0:
				truncated += 1
			for band in range(density.size()):
				if d < 10.0 * (band + 1):
					density[band] += 1
		var stations: Array[float] = []
		for piece in path.get_node("CablePresentation").get_children():
			if piece.has_meta("station_m"):
				stations.append(float(piece.get_meta("station_m")))
		stations.sort()
		if stations.is_empty():
			truncated += 1
		else:
			first_stations[snappedf(stations[0], 0.05)] = true
		for i in range(1, stations.size()):
			if not is_equal_approx(stations[i] - stations[i - 1], 5.0):
				truncated += 1
		clamps += stations.size()
	_check(curve_count >= 30 and clamps >= 80 and truncated == 0 and first_stations.size() >= 4,
		"曲线、0.30m截面和错位5m卡扣未全部验收: %d/%d (%d)" % [curve_count, clamps, truncated])
	_check(density[0] < density[1] and density[1] < density[2] and density[2] < density[3],
		"走廊主缆未随纵深增加: %s" % str(density))
	_check(floor97.get_node("Dressing/Sparks").get_child_count() == 6, "局部电弧挂点缺失")
	print("F97_SURFACES samples=%d cables=%d clamps=%d length_m=%.1f density=%s" % [checked_points, curve_count, clamps, total, str(density)])
	var capture_dir := OS.get_environment("SS2_F97_CAPTURE_DIR")
	if not capture_dir.is_empty():
		await _capture_f97_route(tower, floor97, capture_dir)
		return
	# This is the geometry/door/camera regression, not a combat-balance test.
	# Start with a cleared-route fixture, so the fixed enemy roster cannot kill
	# the actor during the long walk. The original roster/streaming checks in
	# verify_floor97_access use untouched battle state.
	if not _prepare_cleared_traffic_fixture(tower):
		return
	var layout := tower.call("_office_north_passage_layout", FLOOR_INDEX) as Dictionary
	await _walk_office_north_passage(tower, layout["east"], layout["stair_origin"], route.global_position.y)


func _prepare_cleared_traffic_fixture(tower: TowerDescent3D) -> bool:
	if not _check(tower.test_mode, "清场通行 fixture 只用于 test_mode"):
		return false
	var ids: Array[String] = ["floor_01_entry", "floor_01_hub", "floor_01_main_02", "floor_01_exit",
		OfficeNorthRoute3D.APPROACH_ROOM_ID, Floor97Encounter3D.VESTIBULE_ID,
		Floor97Encounter3D.CORRIDOR_ID, Floor97Encounter3D.WEST_ID, Floor97Encounter3D.EAST_ID]
	for id in ids:
		var room := tower._room_by_id.get(id) as DungeonRoom3D
		if not _check(is_instance_valid(room), "清场通行使用已装配的正式房间：" + id):
			return false
		# Populate the real completed-room state before entering any of these
		# rooms; do not replace geometry, collision, transport or player motion.
		if not tower.get_room_encounter_enemies(id).is_empty():
			tower._hibernate_room_entities(id)
		tower._spawned_rooms[id] = true
		room.cleared = true
		tower._alive_by_room[id] = 0
		tower._room_wave_queues[id] = []
		tower._room_wave_numbers[id] = 1
		tower._room_wave_totals[id] = 1
		tower._capture_room_runtime_state(id)
		_check(tower.get_room_encounter_enemies(id).is_empty(), "清场通行样本不保留活动敌群：" + id)
	print("F97_TRAFFIC_FIXTURE cleared_rooms=", ids.size(), " (geometry/doors only; combat verified separately)")
	return true


func _f97_footprint(floor97: Node3D, marker: Node3D) -> Rect2:
	var p := floor97.to_local(marker.global_position)
	var size := marker.get_meta("size_xz_m") as Vector2
	return Rect2(Vector2(p.x, p.z) - size * 0.5, size)


func _check_f97_grid(route: OfficeNorthRoute3D, floor97: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var grid := TowerGeometry3D.GRID_UNIT_M
	var grid_origin := Vector2(0, -grid * 0.5)
	var regions := {
		"Vestibule": Rect2(0, -2.5, 10, 5), "Corridor": Rect2(5, -42.5, 5, 40),
		"OfficeWest": Rect2(-10, -22.5, 15, 15), "OfficeEast": Rect2(10, -37.5, 15, 15),
	}
	_check(floor97.global_basis.is_equal_approx(Basis.IDENTITY)
		and floor97.get_meta("grid_origin_xz_m", Vector2.ZERO) == grid_origin, "97F必须用楼梯平台边界作为5m格线基准")
	var master := floor97.global_transform.affine_inverse()
	var occupied := {}
	var wall_count := 0
	for region: String in regions:
		var marker := floor97.get_node("Footprints/" + region) as Node3D
		var expected: Rect2 = regions[region]
		_check(_f97_footprint(floor97, marker).is_equal_approx(expected), "房间／走廊边线未贴合5m格线: " + region)
		var structure := floor97.get_node(region + "/Structure") as Node3D
		var support := structure.get_node("Support/Shape") as CollisionShape3D
		var support_box := support.shape as BoxShape3D
		var floor_box := master * support.global_transform * AABB(-support_box.size * 0.5, support_box.size)
		_check(Rect2(Vector2(floor_box.position.x, floor_box.position.z), Vector2(floor_box.size.x, floor_box.size.z)).is_equal_approx(expected)
			and support.global_basis.is_equal_approx(Basis.IDENTITY) and not support.disabled
			and absf(floor_box.end.y) < 0.001, "可走承重与地砖足迹不一致: " + region)
		var tiles := structure.get_node("Floors")
		_check(tiles.get_child_count() == roundi(expected.get_area() / (grid * grid)), "地砖必须整格覆盖: " + region)
		for tile: Node3D in tiles.get_children():
			var mesh := TowerGeometry3D.resolve_visual_node(tile) as MeshInstance3D
			if not _check(mesh != null and mesh.mesh != null, "找不到5m地砖实际网格: " + str(tile.name)):
				continue
			var box := master * mesh.global_transform * mesh.mesh.get_aabb()
			var lower := Vector2(box.position.x, box.position.z)
			var footprint := Rect2(lower, Vector2(box.size.x, box.size.z))
			var index := (lower - grid_origin) / grid
			var cell := Vector2i(index.round())
			_check(tile.global_basis.is_equal_approx(Basis.IDENTITY) and footprint.size.is_equal_approx(Vector2(grid, grid))
				and expected.grow(0.001).encloses(footprint) and index.distance_to(Vector2(cell)) < 0.001
				and absf(box.end.y - 0.004) < 0.002 and not occupied.has(cell), "地砖尺寸、格线、标高或占格错误: %s/%s" % [region, tile.name])
			occupied[cell] = region
		for child in structure.get_children():
			if not String(child.get_meta("asset_id", "")).begins_with("ENV-TOWER-WALL-"):
				continue
			var wall := child as Node3D
			var wall_xform := master * wall.global_transform
			var width := TowerGeometry3D.resolve_visual_bounds(wall).size.x
			var endpoint := wall_xform * Vector3(-grid * 0.5, 0, 0)
			var end_xz := Vector2(endpoint.x, endpoint.z)
			if wall.name == &"LandingDoorWall":
				end_xz.x += 0.15 # Axis is recessed half the wall thickness into the original stair bay.
			var edge_index := (end_xz - grid_origin) / grid
			_check(wall.global_basis.get_scale().is_equal_approx(Vector3.ONE) and absf(width - grid) < 0.002
				and edge_index.distance_to(edge_index.round()) < 0.001 and absf(endpoint.y) < 0.001,
				"墙段不在整格边线上或改变了模型比例: %s/%s" % [region, wall.name])
			wall_count += 1
	_check(occupied.size() == 28 and wall_count == 40, "分区须有28块整地砖和40段唯一5m墙槽")
	var slots := {"Landing": "Vestibule/Structure/LandingDoorWall", "Terminus": "Corridor/Structure/TerminusWall"}
	for key: String in slots:
		var socket := floor97.get_node("DoorSockets/" + key) as Marker3D
		var wall := floor97.get_node(slots[key]) as Node3D
		var door := route.get_door(StringName(socket.get_meta("route_door_id")))
		_check(door != null and door.global_position.distance_to(socket.global_position) < 0.001
			and wall.global_position.distance_to(socket.global_position) < 0.001
			and absf(wall.global_basis.z.dot(socket.global_basis.z)) > 0.999,
			"门扇、门洞、5m门墙槽没有对齐: " + key)
	var join_samples := [Vector3(-0.025, 0, 0), Vector3(0.025, 0, 0), Vector3(4.975, 0, 0), Vector3(5.025, 0, 0),
		Vector3(7.5, 0, -2.475), Vector3(7.5, 0, -2.525), Vector3(4.975, 0, -15), Vector3(5.025, 0, -15),
		Vector3(9.975, 0, -30), Vector3(10.025, 0, -30)]
	for local: Vector3 in join_samples:
		var point := floor97.to_global(local)
		var support := _office_passage_ray(space, point + Vector3.UP * 0.05, point - Vector3.UP * 0.20, 1)
		_check(support != null and (route.is_ancestor_of(support) and not (support is RoomDoor3D)), "拼接缝缺承重: %s" % local)
	print("F97_GRID tiles=%d walls=%d seams=%d" % [occupied.size(), wall_count, join_samples.size()])


func _check_f97_office_door_fit(route: OfficeNorthRoute3D, floor97: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var fitted := 0
	for key: StringName in F97_OFFICE_DOOR_WALLS:
		var wall := floor97.get_node(F97_OFFICE_DOOR_WALLS[key]) as Node3D
		var socket := wall.get_node_or_null("DoorSocket") as Marker3D
		var door := route.get_door(key)
		if not _check(socket != null and door != null and door.get_parent() == socket, "侧门必须直接由各自门墙装配: %s" % key):
			continue
		var preview := socket.get_node("PreviewLeaf") as Node3D
		var leaf := door.get_node("DoorPanel/ImportedDoorVisual") as Node3D
		var collider := door.get_node("DoorCollision") as CollisionShape3D
		var leaf_in_wall := wall.global_transform.affine_inverse() * leaf.global_transform
		var expected_box := TowerGeometry3D.resolve_visual_bounds(preview)
		var leaf_box := leaf_in_wall * TowerGeometry3D.resolve_visual_bounds(leaf)
		var half_width := TowerGeometry3D.DOOR_CLEAR_WIDTH_M * 0.5
		var height := TowerGeometry3D.DOOR_CLEAR_HEIGHT_M
		var panel_fits := socket.transform.is_equal_approx(Transform3D.IDENTITY) and not preview.visible \
			and leaf_in_wall.is_equal_approx(preview.transform) and leaf_box.is_equal_approx(expected_box) \
			and absf(leaf_box.position.x + half_width) < 0.001 and absf(leaf_box.end.x - half_width) < 0.001 \
			and absf(leaf_box.end.y - height) < 0.001 and leaf_box.position.y >= 0.0 \
			and absf(leaf_box.get_center().z) < 0.001 and leaf_box.size.z < 0.30
		_check(panel_fits, "关闭门扇的实际网格未与门洞同心、同向或同标高: %s" % key)
		var shape := collider.shape as BoxShape3D
		_check(not door.is_open and not collider.disabled and shape != null
			and collider.global_basis.is_equal_approx(wall.global_basis)
			and wall.to_local(collider.global_position).is_equal_approx(Vector3(0, height * 0.5, 0))
			and absf(shape.size.x - half_width * 2.0) < 0.001 and absf(shape.size.y - height) < 0.001,
			"关门碰撞没有覆盖同一门洞: %s" % key)
		for x in [-half_width + 0.04, 0.0, half_width - 0.04]:
			var front := wall.to_global(Vector3(x, 1.05, 0.65))
			var back := wall.to_global(Vector3(x, 1.05, -0.65))
			_check(_office_passage_ray(space, front, back, 1) == door and _office_passage_ray(space, back, front, 1) == door,
				"关门时双侧射线必须同时命中门扇: %s/%s" % [key, x])
		if panel_fits:
			fitted += 1
	print("F97_OFFICE_DOOR_FIT aligned=%d" % fitted)


func _check_f97_cable_terminals(floor97: Node3D) -> void:
	var enclosure: Array[AABB] = []
	for group in ["Corridor", "OfficeWest", "OfficeEast"]:
		for node in floor97.get_node(group + "/Structure").find_children("Shape", "CollisionShape3D", true, false):
			var shape := node as CollisionShape3D
			var body := shape.get_parent() as StaticBody3D
			var box := shape.shape as BoxShape3D
			if body != null and body.collision_layer == 1 and box != null:
				enclosure.append((shape.global_transform * AABB(-box.size * 0.5, box.size)).grow(-0.006))
	var door_spaces: Array[Transform3D] = []
	for wall_path: String in F97_OFFICE_DOOR_WALLS.values():
		door_spaces.append((floor97.get_node(wall_path) as Node3D).global_transform.affine_inverse())
	var recess_count := 0
	var doorway_conflicts: Array[String] = []
	for node in floor97.find_children("*", "Path3D", true, false):
		var cable := node as Path3D
		var jacket := cable.get_node_or_null("CablePresentation/JacketAndTracer") as MeshInstance3D
		if not _check(jacket != null and jacket.mesh != null and cable.curve != null, "缺电缆实网格: %s" % cable.name):
			continue
		var mesh_arrays := jacket.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = mesh_arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = mesh_arrays[Mesh.ARRAY_NORMAL]
		var length := cable.curve.get_baked_length()
		var radius := float(cable.get("diameter_m")) * 0.5
		for first in [true, false]:
			var end_at := 0.0 if first else length
			var center := cable.curve.sample_baked(end_at, true)
			var outward := (center - cable.curve.sample_baked(0.07 if first else length - 0.07, true)).normalized()
			var cap_points: Array[Vector3] = []
			for i in vertices.size():
				var offset := vertices[i] - center
				if offset.length_squared() <= (radius + 0.001) ** 2 and absf(offset.dot(outward)) < 0.001 \
						and normals[i].dot(outward) > 0.999:
					cap_points.append(jacket.to_global(vertices[i]))
			var covered := false
			if cap_points.size() >= 11:
				for box in enclosure:
					if box.has_point(jacket.to_global(center)) and cap_points.all(func(point: Vector3) -> bool: return box.has_point(point)):
						covered = true
						break
			if _check(covered, "电缆端面的实际圆缘未完全收进墙或楼板: %s/%s 顶点=%d" % [cable.name, "start" if first else "end", cap_points.size()]):
				recess_count += 1
		for door_space in door_spaces:
			var to_door := door_space * jacket.global_transform
			for vertex in vertices:
				var point := to_door * vertex
				if absf(point.x) < TowerGeometry3D.DOOR_CLEAR_WIDTH_M * 0.5 - 0.02 and absf(point.z) < 0.85 \
						and point.y > 0.008 and point.y < TowerGeometry3D.DOOR_CLEAR_HEIGHT_M:
					doorway_conflicts.append(str(cable.name))
					break
	_check(recess_count == 74 and doorway_conflicts.is_empty(), "37条电缆的74个端面均需遮蔽，且门洞不能被电缆压住: %s" % str(doorway_conflicts))
	print("F97_CABLE_ENDS recessed=%d doorway_conflicts=%d" % [recess_count, doorway_conflicts.size()])


func _check_f97_lighting_and_foundation(tower: TowerDescent3D, route: OfficeNorthRoute3D, floor97: Node3D) -> void:
	var red := floor97.get_node("DoorSockets/Terminus/TerminusRed") as OmniLight3D
	var lights := floor97.find_children("*", "Light3D", true, false)
	_check(lights.size() == 3 and red.is_visible_in_tree() and red.light_energy > 0.0, "97F仅允许端门红灯及两盏室内固定灯")
	var corridor := _f97_footprint(floor97, floor97.get_node("Footprints/Corridor") as Node3D)
	for lamp: Light3D in lights:
		if lamp == red:
			continue
		var office := str(lamp.get_parent().name)
		var p := floor97.to_local(lamp.global_position)
		var distance := absf(p.x - (corridor.position.x if office == "OfficeWest" else corridor.end.x))
		_check(lamp is OmniLight3D and lamp.name == &"RoomLight" and office in ["OfficeWest", "OfficeEast"]
			and (lamp as OmniLight3D).omni_range < distance, "办公室灯不得把补光打进主廊: " + office)
	for pos in [Vector3(-1, 0, 0), Vector3(2.5, 0, 0), Vector3(7.5, 0, -10), Vector3(7.5, 0, -40),
		Vector3(-2.5, 0, -15), Vector3(17.5, 0, -30), Vector3(0, 12, 0)]:
		route.refresh_local_dressing(floor97.to_global(pos))
		_check(lights.all(func(light: Light3D) -> bool: return light.is_visible_in_tree()), "97F灯不应随玩家位置开关: %s" % pos)
	route.refresh_local_dressing(tower.player.global_position)
	var base := tower.get_node_or_null("Blocks/Rooftop/CrossTowerRoute/LandscapeFoundation/Tower1FoundationBox") as MeshInstance3D
	if not _check(base != null and base.mesh != null, "主塔外部底座未加载"):
		return
	var box := base.global_transform * base.mesh.get_aabb()
	var floor_bottom := floor97.global_position.y - TowerGeometry3D.FLOOR_THICKNESS_M
	_check(base.global_basis.is_equal_approx(Basis.IDENTITY) and box.size.is_equal_approx(Vector3(104, 55.7, 84))
		and Vector2(base.global_position.x, base.global_position.z).is_equal_approx(Vector2(0, 5)), "底座只能沿Y平移，不能缩放、改网格或横移")
	_check(absf(floor_bottom - box.end.y - 0.10) < 0.002 and absf(box.end.y - float(base.get_meta("top_y"))) < 0.002
		and absf(box.position.y - float(base.get_meta("bottom_y"))) < 0.002
		and base.find_children("*", "CollisionObject3D", true, false).is_empty(), "底座顶面须在97F楼板底下0.10m且保持纯视觉")
	print("F97_LIGHT_AND_BASE corridor_lights=%d foundation_top=%.2f floor_bottom=%.2f" % [lights.size() - 2, box.end.y, floor_bottom])


func _check_f97_wall_damage_variants(floor97: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var corridor := floor97.get_node("Corridor/Structure")
	var expected := {
		"WallWest1": "peeled", "WallEast2": "peeled", "WallWest3": "peeled", "WallEast3": "peeled",
		"WallWest4": "breached", "WallEast4": "breached", "WallWest5": "breached",
		"WallWest6": "ruptured", "WallEast6": "ruptured", "WallWest7": "ruptured", "WallEast7": "ruptured",
	}
	var sample := {"peeled": Vector2(1.13, 1.61), "breached": Vector2(0.22, 2.16), "ruptured": Vector2(-0.20, 2.66)}
	var slots := 0
	for part in corridor.get_children():
		if part.get_meta("variant_axis", "") == "damage_state":
			slots += 1
	_check(slots == expected.size() and not floor97.has_node("Dressing/Armor"), "必须原位换用11段破损整墙，不保留叠加装甲片")
	for wall_name: String in ["WallWest0", "WallEast0", "WallEast1"]:
		_check(corridor.get_node(wall_name).get_meta("asset_id") == "ENV-TOWER-WALL-SOLID-5M", "保留通用完好墙: " + wall_name)
	for door_wall: String in ["WallWest2", "WallEast5", "TerminusWall"]:
		_check(corridor.get_node(door_wall).get_meta("asset_id") == "ENV-TOWER-WALL-DOOR-5M", "破损变体不能占用门墙槽: " + door_wall)
	var blocked := 0
	for wall_name: String in expected:
		var wall := corridor.get_node_or_null(wall_name) as Node3D
		var state: String = expected[wall_name]
		if not _check(wall != null, "缺少整墙槽: " + wall_name):
			continue
		var body := corridor.get_node_or_null(wall_name + "Body") as StaticBody3D
		var shape_node := body.get_node_or_null("Shape") as CollisionShape3D if body != null else null
		var shape := shape_node.shape as BoxShape3D if shape_node != null else null
		var west := wall_name.begins_with("WallWest")
		var origin := Vector3(5.0 if west else 10.0, 0.0, -TowerGeometry3D.GRID_UNIT_M * (1 + wall_name.right(1).to_int()))
		var inward := Vector3.RIGHT if west else Vector3.LEFT
		_check(wall.get_meta("asset_id") == "ENV-TOWER-WALL-DAMAGE-%s-5M" % state.to_upper()
			and wall.get_meta("variant_parent_id") == "ENV-TOWER-WALL-SOLID-5M"
			and wall.get_meta("variant_value") == state and wall.position.is_equal_approx(origin)
			and wall.scale.is_equal_approx(Vector3.ONE) and wall.basis.z.is_equal_approx(inward)
			and wall.find_children("*", "CollisionObject3D", true, false).is_empty(), "整墙变体的源、朝向或接口变动: " + wall_name)
		if not _check(shape != null and shape.size.is_equal_approx(Vector3(5, 12, 0.30)) and not shape_node.disabled
			and body.position.is_equal_approx(origin + Vector3.UP * 6.0) and body.basis.is_equal_approx(wall.basis), "原墙阻挡体必须保持: " + wall_name):
			continue
		var center: Vector2 = sample[state]
		var point := wall.to_global(Vector3(center.x, center.y, 0.0))
		var normal := wall.global_basis.z
		if _office_passage_ray(space, point + normal * 0.65, point - normal * 0.65, 1) == body:
			blocked += 1
	_check(blocked == expected.size(), "墙面凹口仍需由原墙代理阻挡：%d/%d" % [blocked, expected.size()])
	print("F97_WALL_DAMAGE slots=%d solid_proxies=%d overlays=%d" % [slots, blocked, int(floor97.has_node("Dressing/Armor"))])


func _has_local_f97_status_lenses(floor97: Node3D, doors: Array[RoomDoor3D]) -> bool:
	var lens := floor97.get("status_lens_material") as ShaderMaterial
	if lens == null or lens.shader == null or doors.size() != 4:
		return false
	var corridor := floor97.get_node("Corridor/Structure")
	for part in corridor.get_children():
		if String(part.get_meta("asset_id", "")) in ["ENV-TOWER-WALL-SOLID-5M", "ENV-TOWER-WALL-DOOR-5M"]:
			if not _has_f97_lens_override(part, lens):
				return false
	if not _has_f97_lens_override(corridor.get_node("TerminusWall"), lens):
		return false
	for door in doors:
		var visual := door.get_node_or_null("DoorPanel/ImportedDoorVisual")
		if visual == null or not _has_f97_lens_override(visual, lens):
			return false
	return true


func _has_f97_lens_override(root: Node, lens: ShaderMaterial) -> bool:
	var matched := false
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var visual := node as MeshInstance3D
		if visual.mesh == null:
			continue
		for surface in visual.mesh.get_surface_count():
			var source := visual.mesh.surface_get_material(surface) as BaseMaterial3D
			var active := visual.get_active_material(surface)
			if source != null and source.resource_name == &"04_柔和自发光_UI灯光":
				if not source.emission_enabled or active != lens:
					return false
				matched = true
			elif active == lens:
				return false
	return matched


func _capture_f97_route(tower: TowerDescent3D, floor97: Node3D, output: String) -> void:
	if not _check(DisplayServer.get_name() != "headless" and DirAccess.dir_exists_absolute(output), "实渲地址无效"):
		return
	var camera := Camera3D.new()
	camera.far = 145.0
	add_child(camera)
	camera.make_current()
	for value in tower.find_children("*", "CanvasLayer", true, false):
		(value as CanvasLayer).hide()
	var flashlight := tower.player.get_node_or_null("PlayerFlashlight3D")
	if flashlight != null:
		flashlight.call("set_light_enabled", false)
	var viewport := get_viewport()
	RenderingServer.viewport_set_update_mode(viewport.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	var shots := [
		["f97_corridor.png", Vector3(7.5, 5.1, -10), Vector3(7.5, 1.6, -24)],
		["f97_terminus.png", Vector3(7.5, 5.8, -35), Vector3(7.5, 1.7, -42.3)],
		["f97_west_office.png", Vector3(0.7, 7.5, -10.5), Vector3(-4.8, 1.3, -17.3)],
		["f97_east_office.png", Vector3(16.1, 7.6, -24.6), Vector3(19.8, 1.35, -32)],
	]
	if "--f97-door-cable-views" in OS.get_cmdline_user_args():
		shots.append_array([
			["f97_west_door_closed.png", Vector3(9.05, 2.40, -13.95), Vector3(5, 1.40, -15), true],
			["f97_east_door_closed.png", Vector3(5.95, 2.40, -28.95), Vector3(10, 1.40, -30), true],
			["f97_terminus_cable_inlets.png", Vector3(7.5, 4.60, -38.4), Vector3(7.5, 3.80, -42.40)],
		])
	if "--f97-wall-damage-views" in OS.get_cmdline_user_args():
		shots.append_array([
			["f97_wall_peeled.png", Vector3(8.1, 3.20, -7.80), Vector3(5.45, 1.72, -10.9)],
			["f97_wall_breached.png", Vector3(8.2, 3.65, -21.65), Vector3(5.45, 2.03, -25.1)],
			["f97_wall_ruptured.png", Vector3(8.55, 4.05, -31.75), Vector3(5.45, 2.47, -34.7)],
		])
	for shot in shots:
		var point := floor97.to_global(shot[2] as Vector3)
		var use_flashlight: bool = shot.size() > 3 and bool(shot[3])
		camera.global_position = floor97.to_global(shot[1] as Vector3)
		var actor_position := camera.global_position if use_flashlight else point + Vector3.BACK * 1.1
		actor_position.y = floor97.global_position.y + 0.06
		tower.player.global_position = actor_position
		tower.player.velocity = Vector3.ZERO
		tower.player.set_aim_locked(use_flashlight)
		if flashlight != null:
			tower.player.aim_direction = (point - actor_position).slide(Vector3.UP).normalized()
			flashlight.call("set_light_enabled", use_flashlight)
		camera.look_at(point)
		camera.fov = 65.0
		for i in range(7):
			await get_tree().process_frame
		if use_flashlight and flashlight != null:
			flashlight.call("force_sync")
		for i in range(3):
			RenderingServer.force_draw(false)
		var image := viewport.get_texture().get_image()
		if _check(image != null and not image.is_empty(), "未取得97F实渲帧"):
			_check(image.save_png(output.path_join(str(shot[0]))) == OK, "无法写出97F实渲帧")
	tower.player.set_aim_locked(false)


func _walk_f97_cable_annex(tower: TowerDescent3D, route: OfficeNorthRoute3D) -> bool:
	var floor97 := route.get_node("Floor97") as Node3D
	var player := tower.player
	for step in [
		[Vector3(-0.9, 0, 0.5), &"landing"], [Vector3(2.5, 0, 0), &""],
		[Vector3(7.5, 0, 0), &""], [Vector3(7.5, 0, -15), &"west_office"],
		[Vector3(-2.2, 0, -15), &""], [Vector3(2.5, 0, -15), &"west_office"],
		[Vector3(7.5, 0, -15), &""], [Vector3(7.5, 0, -30), &"east_office"],
		[Vector3(16.5, 0, -30), &""], [Vector3(12.5, 0, -30), &"east_office"],
		[Vector3(7.5, 0, -30), &""], [Vector3(7.5, 0, -40), &"terminus"],
		[Vector3(7.5, 0, 0), &""], [Vector3(2.45, 0, 0), &"landing"],
		[Vector3(-3.5, 0, 0.5), &""],
	]:
		# Split long runs so an ordinary walking speed can finish each sampling leg.
		var target := floor97.to_global(step[0] as Vector3)
		while player.global_position.distance_to(target) > 9.0:
			var substep := player.global_position.move_toward(target, 8.0)
			substep.y = target.y
			if not await _walk_office_passage_to(player, substep):
				return false
		if not await _walk_office_passage_to(player, target):
			return false
		var key := step[1] as StringName
		if key.is_empty():
			continue
		await get_tree().process_frame
		var door := route.get_door(key)
		var candidate := tower.get_interaction_candidate(player)
		var is_terminus := key == OfficeNorthRoute3D.TERMINUS_DOOR
		var mode := "office_97_expedition" if is_terminus else "office_97_transit"
		if not _check(candidate.get("door") == door and candidate.get("mode") == mode,
			"正式交互候选未命中97F门：%s → %s" % [key, candidate.get("mode")]):
			return false
		if is_terminus:
			_check(candidate.get("target_room_id") == "expedition_00", "端门候选指向正式远征00")
			var scene_before := get_tree().current_scene
			var entry_before := GameEntryFlow.peek_pending_entry()
			var selection_before := GameDesignConfig.pending_expedition_level_id
			_check(not tower.perform_interaction(player, candidate), "test_mode 不提交真实出发")
			await get_tree().process_frame
			_check(get_tree().current_scene == scene_before and GameEntryFlow.peek_pending_entry() == entry_before
				and GameDesignConfig.pending_expedition_level_id == selection_before and not tower._floor97_departing,
				"test_mode 不切场景、不留入口意图或出发锁")
			_check(not door.is_open and not door.is_in_motion() and bool(door.get_snapshot().get("blocks_passage", false)),
				"端门保持实体阻挡")
			_check(not (tower.get("_generated_floor_indices") as Array).has(3), "支路不得提交97F连续爬塔FloorBundle")
			_check(int(tower.call("_physical_floor_index")) == 3, "端门前确实在97层")
			_check(int(tower.call("_runtime_current_floor_index")) == 2 and tower.call("_runtime_current_room_id_for_save") == "floor_01_entry",
				"97F支路必须使用98F入口安全房续档，不注入新存档字段")
			continue
		if not _check(tower.perform_interaction(player, candidate), "97F普通门未处理E交互 %s" % key):
			return false
		await get_tree().create_timer(0.82).timeout
		if not _check(door.is_open, "97F普通门权限或门扇动画错误 %s" % key):
			return false
	print("F97_TRAFFIC_WALK_OK: E开入口和两侧办公室，端门候选指向00但不出发，原路返回")
	return true


func _walk_office_north_passage(tower: Node, east: Vector2, stair: Vector2, floor_y: float) -> void:
	var player := tower.get("player") as Player3D
	if not _check(player != null, "缺正式角色，不能实走支路"):
		return
	var inside := Vector3(east.x, floor_y, east.y + 3.7)
	tower.call("force_enter_room_for_test", NEW_GAME_OPENING_ROOM_ID)
	player.global_position = inside + Vector3.UP * 0.05
	player.velocity = Vector3.ZERO
	await _settle()
	var geom := TowerGeometry3D
	var upper_x := stair.x - geom.STAIR_UPPER_LANE_OFFSET_M
	var lower_x := stair.x - geom.STAIR_LOWER_LANE_OFFSET_M
	var turn_z := stair.y + geom.STAIR_TURN_CENTER_M
	var drop := geom.FLOOR_HEIGHT_M
	var waypoints: Array[Vector3] = [
		Vector3(east.x, floor_y, east.y),
		Vector3(stair.x + 0.7, floor_y, east.y),
		Vector3(stair.x - 0.7, floor_y, east.y),
		Vector3(upper_x, floor_y, stair.y + 0.5),
		Vector3(upper_x, floor_y - drop * 0.5, turn_z),
		Vector3(lower_x, floor_y - drop * 0.5, turn_z),
		Vector3(lower_x, floor_y - drop, stair.y + 0.5),
	]
	for i in range(waypoints.size()):
		if not await _walk_office_passage_to(player, waypoints[i]):
			return
		if i == 0:
			# 用正式后墙查询验收：玩家刚穿过裂口、面向北，镜头应读到身后的南墙。
			player.rotation.y = 0.0
			var distance := float(tower.call("_find_lower_camera_wall_distance"))
			_check(distance >= 2.5 and distance <= 3.5,
				"正式相机未读到入口南墙：距离=%.2fm" % distance)
	if "--f97-cable-route-only" in OS.get_cmdline_user_args():
		if not await _walk_f97_cable_annex(tower as TowerDescent3D, tower.get_node(OFFICE_ROUTE_PATH) as OfficeNorthRoute3D):
			return
	for i in range(waypoints.size() - 2, -1, -1):
		if not await _walk_office_passage_to(player, waypoints[i]):
			return
	if await _walk_office_passage_to(player, inside):
		print("   OFFICE_NORTH_PASSAGE_WALK_OK：正式玩家穿裂口、过接缝、走完双跑并原路返回")
		print("STAIR_CAMERA_WALK samples=%d crossings=%d" % [_walk_camera_samples, _walk_camera_crossings.size()])
		_check(_walk_camera_samples > 100 and _walk_camera_crossings.is_empty(),
			"实走时相机穿过梯板：%s" % str(_walk_camera_crossings.slice(0, 8)))


func _walk_office_passage_to(player: Player3D, target: Vector3) -> bool:
	var start := player.global_position
	var path := (target - start).slide(Vector3.UP)
	for frame in range(540):
		var delta := (target - player.global_position).slide(Vector3.UP)
		if delta.length() < 0.15:
			player.set_test_move_direction(Vector3.ZERO)
			return _check(absf(target.y - player.global_position.y) <= 0.35,
				"路线高度异常：目标=%s 实际=%s" % [target, player.global_position])
		player.set_test_move_direction(delta.normalized())
		await get_tree().physics_frame
		var camera := player.camera.get_camera_transform().origin
		var focus := player.global_position + Vector3.UP * 0.75
		var crossing := _office_passage_ray(player.get_world_3d().direct_space_state,
			focus, camera, TowerDescent3D.STAIR_UNDERSIDE_CAMERA_LAYER)
		_walk_camera_samples += 1
		if crossing != null:
			_walk_camera_crossings.append("%s: %s → %s" % [crossing.name, focus, camera])
		var progress := clampf((player.global_position - start).dot(path) / maxf(path.length_squared(), 0.001), 0.0, 1.0)
		var expected_min_y := lerpf(start.y, target.y, progress) - 1.5
		if player.global_position.y < expected_min_y:
			break
	player.set_test_move_direction(Vector3.ZERO)
	var collider := ""
	if player.get_slide_collision_count() > 0:
		var body := player.get_slide_collision(0).get_collider() as Node
		collider = str(body.get_path()) if body != null else ""
	return _check(false, "正式玩家走不到 %s，停在 %s，碰撞=%s，HP=%d/%d，state=%s，input_locked=%s，speed=%.3f" % [
		target, player.global_position, collider, player.current_hp, player.max_hp,
		player.get_state_machine_state(), str(player.input_locked), player.get_move_speed(),
	])


func _check_descent_side(tower: Node) -> void:
	print("\n---- I. 下行走办公室西墙 ----")
	var declared := tower.get("_declared_edges") as Array
	var exit_id := str(ROOM_ID_BY_AUTHORED["master_office"])
	# 哨兵：边表为空时下面的「找不到」断言会空跑通过。
	if not _check(not declared.is_empty(), "哨兵：_declared_edges 为空，本节断言全空跑"):
		return

	if not _has_lower_floor:
		_check_deepest_floor_descent(tower, declared, exit_id)
		return

	var found := false
	for value in declared:
		var declaration := value as Dictionary
		if str(declaration.get("kind", "")) != "vertical":
			continue
		var a := str(declaration.get("a", ""))
		var b := str(declaration.get("b", ""))
		if a != exit_id and b != exit_id:
			continue
		found = true
		_check(
			str(declaration.get("side", "")) == "west",
			"98F 下行竖直边 side=%s 期望 west（办公室西墙）" % str(declaration.get("side", ""))
		)
		_check(a == exit_id, "竖直边 a 端=%s 期望 %s（上层出口房）" % [a, exit_id])
		var lower_id := b
		var gate := tower.get("_floor_seed_gate_edges") as Dictionary
		var gate_found := false
		for gate_key in gate.keys():
			if str(gate_key).contains(lower_id) or str(gate_key).contains(exit_id):
				gate_found = true
				_check(
					int(gate[gate_key]) == NEXT_FLOOR_INDEX,
					"seed gate 指层=%d 期望 %d" % [int(gate[gate_key]), NEXT_FLOOR_INDEX]
				)
		_check(gate_found, "下行竖直边没有登记 seed gate")
		var floor_rooms := tower.get("_floor_room_ids") as Dictionary
		_check(
			lower_id in (floor_rooms.get(NEXT_FLOOR_INDEX, []) as Array),
			"下层（floor_index=%d）没有到达房 %s" % [NEXT_FLOOR_INDEX, lower_id]
		)
	_check(found, "未找到 98F 出口房 %s 的竖直下行边" % exit_id)


## I′. 砍层模式：98F 即塔底，**必须完全没有**从办公室出去的下行口。
##
## 断言方向与上一支相反 —— 上一支查「下行边在且指向 97F」，本支查「下行边一条都没有」，
## 两者都是正向断言，不存在「因为找不到所以放过」。若哪天 DEEPEST_PLANNED_FLOOR
## 被改回 85 而本支仍在跑，这里会立刻红（那时 _has_lower_floor 已为 true，不会进本支）。
func _check_deepest_floor_descent(tower: Node, declared: Array, exit_id: String) -> void:
	var vertical_total := 0
	var from_exit: Array[String] = []
	var from_stair_total := 0
	for value in declared:
		var declaration := value as Dictionary
		if str(declaration.get("kind", "")) != "vertical":
			continue
		vertical_total += 1
		var a := str(declaration.get("a", ""))
		var b := str(declaration.get("b", ""))
		if a == exit_id or b == exit_id:
			from_exit.append("%s→%s(side=%s)" % [a, b, str(declaration.get("side", ""))])
		# 反向对照哨兵：98↔99 楼梯间那条**上行**竖边必须还在，否则「竖边数为 0」
		# 这种断言连塔楼没建起来都能通过。
		if a == STAIR_DOOR_TARGET_ROOM or b == STAIR_DOOR_TARGET_ROOM:
			from_stair_total += 1

	_check(
		from_stair_total >= 1,
		"哨兵：98↔99 楼梯间竖边不见了（竖边总数 %d），本节断言无意义" % vertical_total
	)
	_check(
		from_exit.is_empty(),
		"98F 已是最深层，办公室 %s 仍有下行竖边：%s" % [exit_id, str(from_exit)]
	)
	var gate := tower.get("_floor_seed_gate_edges") as Dictionary
	var gate_hits: Array[String] = []
	for gate_key in gate.keys():
		if str(gate_key).contains(exit_id):
			gate_hits.append(str(gate_key))
	_check(gate_hits.is_empty(), "最深层仍登记了层种子门：%s" % str(gate_hits))
	var floor_rooms := tower.get("_floor_room_ids") as Dictionary
	_check(
		not floor_rooms.has(NEXT_FLOOR_INDEX),
		"_floor_room_ids 竟含 floor_index=%d（%s），砍层没生效"
		% [NEXT_FLOOR_INDEX, str(floor_rooms.get(NEXT_FLOOR_INDEX, []))]
	)
	# 平面口径不变：plan 仍声明 exit_side=west（摆位源的几何口径），只是没有下层可接。
	var snapshots := tower.get("_floor_plan_snapshots") as Dictionary
	var plan := snapshots.get(FLOOR_INDEX, {}) as Dictionary
	_check(
		str(plan.get("exit_side", "")) == "west",
		"最深层 plan exit_side=%s 期望仍为 west（摆位源口径不随砍层改）"
		% str(plan.get("exit_side", ""))
	)


## J. 保留和平区普通门规则；实体必须只由逐房手摆编成生成。
func _check_fixed_encounters_and_doors(rooms: Dictionary, snapshots: Dictionary, tower: TowerDescent3D) -> void:
	print("\n---- J. 固定编成 / 普通门 / 基地门扇 ----")
	var plan := snapshots.get(FLOOR_INDEX, {}) as Dictionary
	_check(
		bool(plan.get("authored_layout_peaceful", false)),
		"98F plan 未声明和平区（authored_layout_peaceful != true）"
	)
	var door_samples := 0
	var checked_rooms := 0
	for room_id_value in rooms.keys():
		var room_id := str(room_id_value)
		var room := rooms[room_id] as DungeonRoom3D
		checked_rooms += 1
		var snapshot := room.get_room_snapshot()
		_check(
			bool(snapshot.get("authored_layout_peaceful", false)),
			"房间 %s 未标和平区" % room_id
		)
		_check(
			not bool(snapshot.get("search_facilities_enabled", true)),
			"房间 %s 仍允许生成搜索设施" % room_id
		)
		var door_snapshots := snapshot.get("door_snapshots", []) as Array
		_check(not door_snapshots.is_empty(), "房间 %s 没有任何门（门策略断言空跑）" % room_id)
		for value in door_snapshots:
			var door := value as Dictionary
			var direction := str(door.get("direction", ""))
			door_samples += 1
			_check(
				not bool(door.get("requires_clear", true)),
				"%s.%s 门仍要求清房（requires_clear=true）" % [room_id, direction]
			)
			_check(
				not bool(door.get("requires_key", true)),
				"%s.%s 门仍要求钥匙（requires_key=true）" % [room_id, direction]
			)
			_check(
				not bool(door.get("triggers_fate", true)),
				"%s.%s 门仍会弹命运卡（triggers_fate=true）" % [room_id, direction]
			)
			var leaf_id := str(door.get("visual_asset_id", ""))
			_check(
				leaf_id == BASE99_DOOR_LIFT_ASSET_ID,
				"%s.%s 门扇=%s 期望基地滑升门 %s（塔楼 A 套=%s 即分支没生效）"
				% [room_id, direction, leaf_id, BASE99_DOOR_LIFT_ASSET_ID, TOWER_DOOR_LEAF_ASSET_ID]
			)
	_check(
		checked_rooms == EXPECTED_ROOM_COUNT,
		"和平区房间样本=%d 期望 %d" % [checked_rooms, EXPECTED_ROOM_COUNT]
	)
	_check(door_samples > 0, "哨兵：门样本数为 0（门策略断言全是空跑）")

	var spawned_rooms := tower.get("_spawned_rooms") as Dictionary
	var wave_queues := tower.get("_room_wave_queues") as Dictionary
	var blocked_rooms := tower.get("_room_spawn_blocked") as Dictionary
	for room_id: String in EXPECTED_FIXED_ROSTERS:
		_check(not spawned_rooms.has(room_id) and tower.get_room_encounter_enemies(room_id).is_empty(),
			"98F 仅装配时不能提前触发本房编成：%s" % room_id)
	for room_id: String in EXPECTED_FIXED_ROSTERS:
		var room := rooms.get(room_id) as DungeonRoom3D
		if not _check(room != null, "无固定编成采样房：%s" % room_id):
			continue
		# 走物理位置裁决，不伪造首访标记；只有实体留在本房才不会被流送回收。
		tower.player.global_position = room.global_position + Vector3.UP * 0.10
		tower.player.velocity = Vector3.ZERO
		tower.call("_refresh_physical_location_authority", true)
		await _settle()
		_check(tower.get_current_room_id() == room_id and spawned_rooms.has(room_id),
			"玩家位置未实际触发房间首访：%s" % room_id)
		var roster := {}
		for enemy: Enemy3D in tower.get_room_encounter_enemies(room_id):
			roster[enemy.enemy_kind] = int(roster.get(enemy.enemy_kind, 0)) + 1
		_check(roster == EXPECTED_FIXED_ROSTERS[room_id], "%s 实体编成 %s ≠ %s" % [room_id, roster, EXPECTED_FIXED_ROSTERS[room_id]])
		_check(not blocked_rooms.has(room_id) and (wave_queues.get(room_id, []) as Array).is_empty(),
			"固定房不得刷怪失败或排入追加波次：%s" % room_id)
		if room_id == "floor_01_hub":
			_check(room.cleared, "无布怪的旧连接走廊未直接放行")
		var searchable_count := 0
		for prop_value in get_tree().get_nodes_in_group("room_prop_3d"):
			if not room.is_ancestor_of(prop_value):
				continue
			if prop_value.is_in_group("searchable_prop_3d"):
				searchable_count += 1
		_check(searchable_count == 0, "和平区房间 %s 搜索设施=%d 期望 0" % [room_id, searchable_count])
		if room_id == "floor_01_entry":
			var clutter_snapshot := room.get_room_snapshot()
			_check(
				not bool(clutter_snapshot.get("fixed_lobby_clutter_enabled", true)),
				"98层第四房固定五件可破坏物件开关仍为 true"
			)
			_check(
				int(clutter_snapshot.get("breakable_clutter_count", -1)) == 0,
				"98层第四房仍有可破坏物件：%s" % str(clutter_snapshot.get("breakable_clutter_count", -1))
			)
		var room_key_count := 0
		for key_value in get_tree().get_nodes_in_group("room_key_pickup_3d"):
			if room.is_ancestor_of(key_value) and not key_value.is_queued_for_deletion():
				room_key_count += 1
		_check(room_key_count == 0, "和平区房间 %s 房间钥匙=%d 期望 0" % [room_id, room_key_count])
		print("  [证据] %s 实体编成=%s" % [room_id, roster])


## L. 区块00 的门一律普通门（2026-09-21 主人要求）。
##
## 「普通门」的口径 = 99F 基地两边那两扇门：挂**同一个** `SimpleTransitDoor3D`
## 组件（E 开、走远自动关），不看任何条件。98↔99 楼梯间门（`floor_01_entry` 东门
## ↔ 99F 基地东门）此前还带一套「98F 大循环首门」封印 —— 进 98F 后门在身后关闭、
## 从里面反向开门弹撤退二次确认。主人要求它也能自由开关，所以整套封印停用
## （`TowerDescent3D.INITIAL_LOOP_GATE_SEAL_ENABLED = false`）。
##
## 判据全是**运行时行为**，不读设计自述：
##   · 四房 6 扇水平门 + 楼梯间门都真的挂了普通交通门组件（meta 名逐值对上），
##     且门策略一律不看清房/钥匙/命运卡；
##   · **即使把封印标志强行置成「已封印」**，从 98F 侧开楼梯间门仍然成功、不弹
##     撤退弹窗、门板真的升起放行 —— 这条同时兜住「边开了门板不动、人过不去」
##     那个既有故障形态；
##   · 走远之后门真的自动关回去（组件 `_process` 在跑，不是只挂了个空组件）。
##
## 反向对照：
##   · `INITIAL_LOOP_GATE_SEAL_ENABLED` 置回 true → 第二组红；
##   · `_peaceful_plain_door_entries()` 从装配列表删掉 → 第一组红。
func _check_plain_doors(tower: Node) -> void:
	print("\n---- L. 区块00 门 = 普通门（E 开 / 走远自动关 / 楼梯间门不带条件）----")
	var room_by_id := tower.get("_room_by_id") as Dictionary
	var edge_kind := tower.get("_edge_kind_by_key") as Dictionary
	if not _check(
		room_by_id != null and edge_kind != null,
		"取不到 _room_by_id / _edge_kind_by_key（普通门断言无法成立）"
	):
		return

	# —— 1) 组件挂载 + 门策略：逐个门节点核 ——
	var plain_samples := 0
	var stair_door: RoomDoor3D = null
	var stair_owner: DungeonRoom3D = null
	for room_id_value in ROOM_ID_BY_AUTHORED.values():
		var room_id := str(room_id_value)
		var room := room_by_id.get(room_id) as DungeonRoom3D
		if not _check(room != null, "缺房间 %s（普通门断言无法成立）" % room_id):
			continue
		for side_value in room.door_targets.keys():
			var side := str(side_value)
			var target_id := str(room.door_targets[side_value])
			var edge := str(tower.call("_edge_key", room_id, target_id))
			var vertical := str(edge_kind.get(edge, "horizontal")) == "vertical"
			var is_stair_door := (
				room_id == STAIR_DOOR_OWNER_ROOM and target_id == STAIR_DOOR_TARGET_ROOM
			)
			var door := room.get_door_node(side)
			if Block00MasterOfficeLayout3D.is_removed_door_pair(room_id, target_id):
				_check(door == null, "第三/第四房已拆门，不能再生成门扇")
				continue
			if not _check(door != null, "%s.%s 门为 null" % [room_id, side]):
				continue
			var snapshot := door.get_snapshot()
			_check(
				not bool(snapshot.get("requires_clear", true)),
				"%s.%s 门仍要求清房（requires_clear=true）" % [room_id, side]
			)
			_check(
				not bool(snapshot.get("requires_key", true)),
				"%s.%s 门仍要求钥匙（requires_key=true）" % [room_id, side]
			)
			_check(
				not bool(snapshot.get("triggers_fate", true)),
				"%s.%s 门仍会弹命运卡（triggers_fate=true）" % [room_id, side]
			)
			if vertical and not is_stair_door:
				# 98↔97 下行门是 FloorBundle 的原子提交门槛，不在本次「这个区域的门」
				# = 普通门 的范围内（它沿用楼梯到达/返回绑定）。
				continue
			plain_samples += 1
			_check(
				str(door.get_meta("transit_component", "")) == TRANSIT_COMPONENT_META,
				"%s.%s 没挂 99F 基地那套普通交通门组件（transit_component=%s）"
				% [room_id, side, str(door.get_meta("transit_component", "<无>"))]
			)
			_check(
				door.get_node_or_null("SimpleTransitDoor3D") != null,
				"%s.%s 门节点下没有 SimpleTransitDoor3D 子节点" % [room_id, side]
			)
			if is_stair_door:
				stair_door = door
				stair_owner = room
	_check(
		plain_samples == 5,
		"哨兵：普通门样本=%d 期望 5（两条水平门边的4个端点 + 98↔99 楼梯间门；第三第四间无门）" % plain_samples
	)
	if not _check(
		stair_door != null and stair_owner != null,
		"没找到 98↔99 楼梯间门（%s ↔ %s）" % [STAIR_DOOR_OWNER_ROOM, STAIR_DOOR_TARGET_ROOM]
	):
		return

	# —— 2) 从 98F 侧开楼梯间门：封印标志被强行置成「已封印」也必须放行 ——
	# 正常流程里封印已整体停用（INITIAL_LOOP_GATE_SEAL_ENABLED=false），所以直接
	# 把运行时标志置 true 就是最坏情形：改动前这一下会弹撤退确认、门板纹丝不动。
	tower.call("force_enter_room_for_test", STAIR_DOOR_OWNER_ROOM)
	await _settle()
	tower.set("_initial_loop_gate_sealed", true)
	stair_door.set_open(false, true)
	await _settle()
	await _stand_near_door(tower, stair_owner, stair_door)
	var candidate := tower.get_interaction_candidate(tower.player) as Dictionary
	_check(
		not candidate.is_empty() and candidate.get("door") != null,
		"玩家站在楼梯间门前但拿不到门交互候选（E 交互链断了）"
	)
	var opened := (
		bool(tower.perform_interaction(tower.player, candidate)) if not candidate.is_empty() else false
	)
	await _settle()
	await get_tree().create_timer(1.0).timeout
	_check(opened, "从 98F 侧开楼梯间门失败（perform_interaction=false）")
	_check(
		tower.get("_initial_loop_retreat_overlay") == null,
		"从 98F 侧开楼梯间门弹出了撤退二次确认（封印没停用）"
	)
	_check(stair_door.is_open, "楼梯间门 is_open=false（边开了但门板没动）")
	_check(
		not bool(stair_door.get_snapshot().get("blocks_passage", true)),
		"楼梯间门仍 blocks_passage=true（门开着但碰撞没放行，人过不去）"
	)

	# —— 3) 走远自动关：与 99F 基地门同口径 ——
	var inward := stair_owner.global_position - stair_door.global_position
	inward.y = 0.0
	if inward.length() < 0.01:
		inward = Vector3.LEFT
	tower.player.global_position = (
		stair_door.global_position + inward.normalized() * PLAIN_DOOR_FAR_AWAY_M
	)
	tower.player.global_position.y = stair_owner.global_position.y + 0.05
	tower.player.velocity = Vector3.ZERO
	tower.call("_refresh_physical_location_authority", true)
	await _settle()
	await get_tree().create_timer(PLAIN_DOOR_AUTO_CLOSE_WAIT_S).timeout
	_check(
		not stair_door.is_open,
		"走远 %.1fm 并等 %.1fs 后楼梯间门没有自动关闭（组件 _process 没在跑）"
		% [PLAIN_DOOR_FAR_AWAY_M, PLAIN_DOOR_AUTO_CLOSE_WAIT_S]
	)
	_check(
		bool(stair_door.get_snapshot().get("blocks_passage", false)),
		"楼梯间门自动关闭后没有恢复阻挡"
	)
	tower.set("_initial_loop_gate_sealed", false)


## 把玩家摆到门前 1.6m（房内一侧）、贴本层楼面，并刷新物理位置归属。
## 与 `test_mode` 下的既有做法一致：只写玩家位置会读到未流送的旧归属。
func _stand_near_door(tower: Node, room: DungeonRoom3D, door: RoomDoor3D) -> void:
	if tower == null or room == null or door == null:
		return
	tower.player.global_position = room.global_position + Vector3(0.0, 0.05, 0.0)
	tower.player.velocity = Vector3.ZERO
	tower.call("_refresh_physical_location_authority", true)
	await _settle()
	var inward := room.global_position - door.global_position
	inward.y = 0.0
	if inward.length() < 0.01:
		inward = Vector3.LEFT
	tower.player.global_position = (
		door.global_position + inward.normalized() * PLAIN_DOOR_STAND_DISTANCE_M
	)
	tower.player.global_position.y = room.global_position.y + 0.05
	tower.player.velocity = Vector3.ZERO
	tower.call("_refresh_physical_location_authority", true)
	await _settle()


## K. 99F 阁楼起点、有真实乘员的椅子、异常结束后可站稳；98F 仍由到达门提交。
## 不等 P1 正常结束，避免本装配探针写剧情历史；正常完成由主线专项验证。
func _check_new_game_opening(previous: Node) -> void:
	print("\n---- K. 新游戏从 99F 阁楼工位开场 ----")
	# 先清掉主塔楼再开新的：两套玩家/房间注册会互相污染，时序也没法独立算。
	if previous != null and is_instance_valid(previous):
		remove_child(previous)
		previous.queue_free()
		await _settle()

	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	if not _check(scene != null, "开场塔楼场景加载失败"):
		return

	# —— 正向：强制走开场分支 ——
	var opening := scene.instantiate() as TowerDescent3D
	opening.test_mode = true
	opening.run_seed_override = SEED
	opening.force_new_game_opening_for_test = true
	opening.force_main_story_for_test = true
	add_child(opening)
	await _settle()

	var actor := opening.player
	var room := opening.get_main_story_room(NEW_GAME_OPENING_ROOM_ID) as DungeonRoom3D
	var p1 := MainStoryPrologue3D.INTRO_ID
	_check(opening.is_new_game_opening_run() and opening.get_current_room_id() == NEW_GAME_OPENING_ROOM_ID,
		"强制开场必须从 99F facility 开始，实际 %s" % opening.get_current_room_id())
	_check(FLOOR_INDEX not in (opening.get_tower_snapshot().get("generated_floor_indices", []) as Array),
		"P1 出生时不得提前提交 98F 正式楼层")
	if _check(actor != null and room != null, "开场塔楼缺 99F 基地或主角"):
		_check(opening.get_physical_location_snapshot().get("floor_number", -1) == 99 and opening.is_player_inside_facility(),
			"开场必须在 99F 基地实体归属体积内")
		var chair := room.find_child(MainStoryPrologue3D.CHAIR_NODE_NAME, true, false) as PushableSeat3D
		var exit := room.find_child(MainStoryPrologue3D.EXIT_NODE_NAME, true, false) as Marker3D
		_check(NarrativeDirector.active_id() == p1 and actor.input_locked and actor.get_equipped_weapon_item_for_slot(0).is_empty(),
			"新开场应由 P1 接管操作，开场无赠枪")
		if _check(chair != null and exit != null, "99F 阁楼缺正式座椅或安全出口"):
			_check(chair.rider == actor and actor.global_position.distance_to(chair.get_seat_position()) <= TOL,
				"P1 必须坐进正式椅，而不是留在默认楼层落点")
			_check(absf(room.to_local(exit.global_position).y - 6.02) < 0.15, "开场离座点不在 99F 阁楼地面")
			var hud := opening.get_node_or_null("HUD") as CanvasLayer
			_check(hud != null and not hud.visible, "P1 黑玻璃影片期间不得露出玩法 HUD")
			# 正常玩法会重新武装中止的 P1；探针暂停入口请求，单验中止后的归还。
			opening.set("_main_story_gameplay_started", false)
			if NarrativeDirector.active_id() == p1:
				NarrativeDirector.abort("block00_opening_probe_releases_seat")
			await _settle()
			var first_standing := actor.global_position
			_check(not actor.input_locked and chair.rider == null and actor.is_on_floor()
				and first_standing.distance_to(exit.global_position) < 0.12 and hud != null and hud.visible,
				"中止 P1 应恢复输入、HUD，并在正式阁楼离座点站稳")
			for _frame in range(60):
				await get_tree().physics_frame
			_check_vec3(actor.global_position, first_standing, "P1 离座后 60 帧不坠落")
	if NarrativeDirector.active_id() == p1:
		NarrativeDirector.abort("block00_opening_probe_cleanup")

	remove_child(opening)
	opening.queue_free()
	await _settle()

	# —— 反向对照：同一 test_mode，不强制分支 ⇒ 必须仍落天台 ——
	var rooftop := scene.instantiate() as TowerDescent3D
	rooftop.test_mode = true
	rooftop.run_seed_override = SEED
	add_child(rooftop)
	await _settle()
	_check(
		rooftop.get_current_room_id() == "start" and not rooftop.is_new_game_opening_run() and NarrativeDirector.active_id() != p1,
		"test_mode 反向对照：应仍落天台并不播 P1，实际 %s" % rooftop.get_current_room_id()
	)
	var rooftop_player := rooftop.player
	if _check(rooftop_player != null, "反向对照塔楼没有 player"):
		_check(
			rooftop_player.global_position.distance_to(ROOFTOP_SPAWN_WORLD) <= ROOFTOP_SPAWN_TOL,
			"test_mode 反向对照：未落天台出生点 actual=%s expected=%s"
			% [str(rooftop_player.global_position), str(ROOFTOP_SPAWN_WORLD)]
		)

	# —— K2. 真机落点判据：天台下线不得被当成「新游戏开场」（2026-09-23 bug）——
	# 这段必须在 rooftop 还在树上时跑（后面就 remove_child 了），且必须在**关掉 test_mode**
	# 之后跑 —— 两个判据函数在 test_mode 下各有早退，开着测等于没测。
	await _check_logout_entry_gate(rooftop)

	remove_child(rooftop)
	rooftop.queue_free()
	await _settle()


## 运行时快照夹具。`supports_runtime_snapshot()` 只认 valid + schema，其余字段按分支需要给。
## 只写内存、不落盘：本用例运行在隔离的 user:// 下，且写盘成功与否与本段断言无关。
func _runtime_snapshot_fixture(scope: String, room_id: String, floor_index: int) -> Dictionary:
	return {
		"valid": true,
		"schema": "runtime_player_state_v2",
		"checkpoint_id": "runtime_player_state_v2",
		"layout_id": "runtime_player_state_v2",
		"scope": scope,
		"current_room_id": room_id,
		"current_floor_index": floor_index,
		"runtime_map_id": "",
		"run_seed": SEED,
		"saved_at_unix": 0,
		"player_position": [],
	}


## 覆盖 2026-09-23 的真机缺陷：`_should_open_new_game_in_master_office()` 曾直接复用
## `_should_start_on_rooftop_for_entry()`，而后者在「上次在 100F 天台」时为真 ⇒ 每一次
## 「在天台边缘下线」都被当成全新存档：落 98F 办公室 + `clear_all_equipped_weapons()` 收走枪。
##
## 断言面（每条都会在改坏时变红）：
##   ① 上次在 100F 天台 + 教程已完成 ⇒ **不走开场** 且 **不回天台**（= 回 99F 基地）；
##   ② 上次在 99F 基地 + 教程已完成 ⇒ 同样回 99F 基地、不走开场；
##   ③ 上次在塔内（scope=combat）⇒ 不走开场（续局恢复接走）；
##   ④ 全新存档（教程未完成 + 无快照）⇒ 选 99F 阁楼 P1，而不是直接回基地或天台；
##   ⑤ 教程未完成但已有快照（已经开过场）⇒ 不再重演开场、不再收一次武器。
func _check_logout_entry_gate(tower: TowerDescent3D) -> void:
	print("\n---- K2. 非战局下线落点判据（天台下线 bug） ----")
	var saved_test_mode: bool = tower.test_mode
	var saved_snapshot: Dictionary = BaseManager.data.active_run_snapshot
	var saved_tutorial: bool = BaseManager.data.tutorial_completed
	tower.test_mode = false

	# ① 上次在 100F 天台下线，教程已完成
	BaseManager.data.tutorial_completed = true
	BaseManager.data.active_run_snapshot = _runtime_snapshot_fixture("base", "start", 0)
	_check(
		not bool(tower.call("_should_open_new_game_in_master_office")),
		"天台旧档不得进入会清空开局武装的 99F 阁楼流程"
	)
	_check(
		not bool(tower.call("_should_start_on_rooftop_for_entry")),
		"教程完成后在 100F 天台下线，上线没有回 99F 基地（仍按「上次在天台就回天台」分流）"
	)

	# ② 上次在 99F 基地下线，教程已完成
	BaseManager.data.active_run_snapshot = _runtime_snapshot_fixture("base", "facility", 1)
	_check(
		not bool(tower.call("_should_start_on_rooftop_for_entry")),
		"99F 基地下线没有回 99F 基地固定出生点"
	)
	_check(
		not bool(tower.call("_should_open_new_game_in_master_office")),
		"99F 基地上线被判成「新游戏开场」"
	)

	# ③ 上次在塔内（可续局行动）
	BaseManager.data.active_run_snapshot = _runtime_snapshot_fixture("combat", "floor_01_main_02", 2)
	_check(
		not bool(tower.call("_should_open_new_game_in_master_office")),
		"塔内续局被判成「新游戏开场」"
	)

	# ④ 全新存档：教程未完成 + 无运行时快照 ⇒ 选 99F 阁楼 P1。
	BaseManager.data.tutorial_completed = false
	BaseManager.data.active_run_snapshot = {}
	_check(
		bool(tower.call("_should_open_new_game_in_master_office")),
		"全新存档没有选择 99F 阁楼开场分支"
	)

	# ⑤ 教程未完成但已经开过场（有快照）⇒ 不得重演开场
	BaseManager.data.active_run_snapshot = _runtime_snapshot_fixture("combat", "floor_01_main_02", 2)
	_check(
		not bool(tower.call("_should_open_new_game_in_master_office")),
		"教程未完成但已开过场，仍会重演开场并再收一次武器"
	)

	# 还原内存投影：后面的用例与收尾都依赖 BaseManager 的原状。
	BaseManager.data.tutorial_completed = saved_tutorial
	BaseManager.data.active_run_snapshot = saved_snapshot
	tower.test_mode = saved_test_mode
