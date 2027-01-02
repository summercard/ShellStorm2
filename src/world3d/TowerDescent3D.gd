class_name TowerDescent3D
extends Dungeon3D
## v0.1 塔楼入口：楼顶、30m基地与98—95层探索区共用 Dungeon3D
## 战斗/命运/掉落管线；这里只定义垂直拓扑、电梯、五层流送、固定镜头
## 下方墙平滑抬升收拢、双端楼梯门、独立墙边电梯与全局固定环境光。

## 玩法**正式开始**：开场页动画播完（玩家点了开始 / 跳过之后），
## 或没有开场页时 = 本帧末。开场类剧情挂这一发，不能挂 `room_entered` ——
## `room_entered` 在 `_ready` 里就发了，那时开场页还没接管完相机与输入。
signal gameplay_started(room_id: String)
## 读取页黑幕完整打开后才发。远征入场仪式只订阅其中一套，避免在黑幕下偷跑。
signal expedition_entry_ceremony_scan_ready(room_id: String)
signal expedition_entry_ceremony_materialize_ready(room_id: String)

const FACILITY_SCENE: PackedScene = preload("res://assets/art/props/base_world_3d/prp_base_facility_root_top3d.tscn")
const BASE_FACILITY_ART_LAYOUT_SCENE: PackedScene = preload(
	"res://assets/art/environments/tower_zones/base/runtime/zone_base.tscn"
)
## 99F 常驻 NPC 的场景（内容与表现全在 `src/npc/`，见 20 号文档）。
## 只在正式 99F 基地装一个；远征关卡不装。
const BASE_NPC_SCENE: PackedScene = preload("res://scenes/BaseNpc3D.tscn")
## 战败归航救援演出的脚本（不是场景：全部由代码建，唯一的美术件是那只现成宝箱）。
const BASE_RESCUE_SCRIPT = preload("res://src/base3d/Base99Rescue3D.gd")
## 归航入账滚动的时长/曲线/浮字规格（唯一真源，别在 HUD 里复制常量）。
const CoinBankLabel = preload("res://src/ui/CoinBankLabel.gd")
const COIN_BANK_ROLL = preload("res://src/base/CoinBankRoll.gd")
const BASE_NPC_ID := "npc_base99_green"
## 布置层里的两个巡逻锚点。**代码不写死坐标** —— 美术挪锚点即换位置。
const BASE_NPC_ANCHOR_START := "99层基地NPC起点锚点"
const BASE_NPC_ANCHOR_END := "99层基地NPC巡逻终点锚点"
## 迎宾站位锚点：只有存在"该播的一次性节拍"时才会被使用（见 20 号文档 §13）。
## 位点取在归航点侧边 —— 玩家一落进基地就在视野里，又不挡主通道。
const BASE_NPC_ANCHOR_STANDBY := "99层基地NPC迎宾锚点"
const BASE99_DOOR_LIFT_PREFAB: PackedScene = preload(
	"res://assets/art/environments/base_facility_3d/runtime/env_base99_door_lift_2p2x2p5/env_base99_door_lift_2p2x2p5_root_top3d.tscn"
)
const MAIN_ENTRY_SCREEN_SCENE: PackedScene = preload(
	"res://scenes/ui/MainEntryScreen3D.tscn"
)
## 全新存档的开场影片覆盖层。与 `MAIN_ENTRY_SCREEN_SCENE` **互斥**：
## 同一个「冷启动/显式主页」入口只会装其中一个（见 `_install_main_entry_screen()`）。
const OPENING_MOVIE_SCREEN_SCENE: PackedScene = preload(
	"res://scenes/ui/OpeningMovieScreen3D.tscn"
)
const TOWER_GEOMETRY := preload("res://src/world3d/TowerGeometry3D.gd")
const FLOOR_PLAN_GENERATOR := preload("res://src/map/FloorPlanGenerator.gd")
const ROOM_DOOR_LANE := preload("res://src/map/RoomDoorLane.gd")
const FLOOR_STAGE_SCRIPT := preload("res://src/world3d/TowerFloorStage3D.gd")
const STAIR_LANDING_WALL_SLOT := preload("res://src/world3d/StairLandingWallSlot3D.gd")
const ATMOSPHERE_SCRIPT := preload("res://src/world3d/TowerAtmosphere3D.gd")
const DYNAMIC_ROOM_SCENE: PackedScene = preload("res://assets/art/environments/dungeon_3d/env_dungeon_runtime_kit_top3d.tscn")
const ROOM_DOOR_SCENE: PackedScene = preload("res://assets/art/props/dungeon_3d/prp_room_door_3d.tscn")
const SIMPLE_TRANSIT_DOOR_SCRIPT := preload("res://src/world3d/SimpleTransitDoor3D.gd")
const EXP02_LOWER_GAMEPLAY_SCRIPT := preload("res://src/world3d/Expedition02LowerGameplay3D.gd")
const EXP02_FLOOR3_GAMEPLAY_SCRIPT := preload("res://src/world3d/Expedition02Floor3Gameplay3D.gd")
const TOWER_WALL_SCENE: PackedScene = preload(
	"res://assets/art/environments/tower_descent_3d/components/env_tower_wall_solid_5m_top3d.glb"
)
## 走廊（水平接驳 + 楼梯接驳）的地板源。必须与楼层通用地砖同版：
## 旧 v001 是底面原点、单表面，自带材质 MAT_Rooftop（albedo 0.349/0.396/0.449、
## 无贴图），在暗场景里会呈现成一整条均匀的亮青蓝色地板 —— 与房间地砖（v002
## PaletteUV 双表面美术）完全不同，玩家一进层就能看到那条"蓝带"。
## v002 是 centered_slab（几何 Y = -0.15..+0.1505），顶面比摆放点高 0.1505m，
## 与 TowerFloorStage3D 的地砖顶面（标称层高 + 0.1505）一致，所以摆放偏移改为 0。
const TOWER_FLOOR_TILE_SCENE: PackedScene = preload(
	"res://assets/art/environments/tower_descent_3d/components/floor_tile_5m/env_tower_floor_tile_5m_top3d.glb"
)
const STAIR_GENERIC_SCENE: PackedScene = preload(
	"res://assets/art/environments/tower_descent_3d/runtime/env_tower_stairwell_generic_12m/env_tower_stairwell_generic_12m_root_top3d.tscn"
)
const STAIR_ROOFTOP_SCENE: PackedScene = preload(
	"res://assets/art/environments/tower_descent_3d/runtime/env_tower_stairwell_rooftop_12m/env_tower_stairwell_rooftop_12m_root_top3d.tscn"
)
## 折返平台护栏（ENV-TOWER-STAIRWELL-TURN-RAIL）。
##
## 2026-10-19 业主实机反馈「99-100 / 99-98 的楼梯间，这两边都没有栏杆，角色会走过去」。
## 两座楼梯间共用同一套 12m 楼梯间美术（v021 双装配根），三层楼板里**只有折返平台**
## （Blender 装配根局部 z=−6.00，Godot 相对视口 y=−6.00）一条护栏都没有：
##   · 外侧长边 → 到围护远墙之间是 6m 深采光井，平台侧全敞口（14.2m）；
##   · 内侧长边 → 两跑之间的井口 3.55m，两侧另有 0.92 / 0.80m 角部窄槽。
## 该组件几何**写在楼梯间装配根局部坐标系**，因此这里只做恒等挂载：
## 不出现任何偏移常量，A（yaw π）/ B（yaw 0）两个装配根自动各自就位。
## 验收：`verify_stairwell_turn_rail`（护栏射线必须命中、两跑口必须仍可通行、实例数 2）。
const STAIR_TURN_RAIL_SCENE: PackedScene = preload(
	"res://assets/art/environments/tower_descent_3d/runtime/env_tower_stairwell_turn_rail/env_tower_stairwell_turn_rail_root_top3d.tscn"
)
const STAIR_TURN_RAIL_ASSET_ID := "ENV-TOWER-STAIRWELL-TURN-RAIL"
const COMBAT_FLOOR_COUNT := 4
## 可玩最深层的**楼层号**（不是 floor_index）。收缩/恢复塔楼深度改这一个数字。
##
## 消费点全项目只有一个：`_regenerate_floor_plans_for_current_seed()` 里的
## `range(98, DEEPEST_PLANNED_FLOOR - 1, -1)`。被排除的层不生成 plan ⇒
## `_floor_room_ids` 没有它 ⇒ `_build_floor_stages()` 不建 stage；而
## `_commit_floor_bundle()` 里 `next_plan` 为空会整个跳过 `_append_next_arrival_shell()`，
## 于是 `exit → 下层` 那条 `"vertical"` 边**根本不声明** —— 下行门是**不存在**，不是锁着。
## 所以收缩深度不需要额外封门，改回数字即完全恢复。
##
## 2026-09-21 主人要求「把 97F 及以下的关卡先关闭」⇒ 本值由 85 收到 98（只留 98F）。
## 依据：白盒设计源 `battle_level01/legacy/v011/data/whitebox_battle_98_95_v011.json`
## 写死 `floorRange: "98F-95F"` / `designScope: "Blocks/Battle; Floor_98-Floor_95"`，
## 且 `v004/data/floors/` 只有 `floor_98.json` —— 94F~85F 从无设计源，是程序化空壳。
##
## ⚠️ 两条硬约束（改本值前必读）：
##   1. **撤离信标只长在 boss 层**（层号 %5 == 0 ⇒ 95/90/85F）的 boss 房上，见
##      `_commit_floor_bundle()` 的 `plan.boss_floor` 分支；普通层一个都没有。
##      若把终止层设到非 boss 层，塔内将没有任何撤离信标 —— 回基地只能靠
##      98↔99 楼梯间那扇普通门（`INITIAL_LOOP_GATE_SEAL_ENABLED = false`）。
##      **远征关卡豁免**：远征的 boss 房是「路上的一战」，不是塔楼的 boss 层 ⇒
##      `plan.boss_floor` 虽为 true 也不长 BOSS_KILL 信标，只有撤离房里的 STANDARD。
##   2. **存档**：`_restore_runtime_world_save_snapshot()` 按 `committed_floor_indices`
##      逐层比对 `floor_layout_ids`，旧档若已提交过被砍掉的层会整档恢复失败。
const DEEPEST_PLANNED_FLOOR := 98
const FLOOR_HEIGHT := TOWER_GEOMETRY.FLOOR_HEIGHT_M
## 非行动下线时的固定重生点。数值使用世界坐标，集中在这里供场景微调。
## ⚠️ 2026-09-23 修正后：**非战局内下线（100F 天台与 99F 基地都算）统一回 99F 基地**
## `FACILITY_LOGOUT_SPAWN`。`ROOFTOP_LOGOUT_SPAWN` 只剩「教程未完成的新手期出生」这一个
## 用途（见 `_should_start_on_rooftop_for_entry()`），不再承担"上次在天台就回天台"。
const ROOFTOP_LOGOUT_SPAWN := Vector3(-17.5, 0.05, 2.5)
const FACILITY_LOGOUT_SPAWN := Vector3(0.0, -FLOOR_HEIGHT + 0.05, 5.0)

## r5：新开场路线前方（98F 四房 + 97F 手作附楼）实际用到的怪种。
## 只用于表现层预热与缓存确认，不参与编成、不改刷新时机。
const NARRATIVE_FRONTIER_KINDS: Array[String] = ["melee_chaser", "crt_lasher"]

## —— 新游戏开场位置（2026-09-20 主人要求）——
## 全新存档的第一次进场不再落 100F 天台，而是直接落进 **98F 区块00 最里面的房间**：
## 摆位源房间 `master_office`（主人的办公室），运行时房间 id 沿用原 98F 规划键
## `floor_01_exit`。开场页（MainEntryScreen3D 的 33° 正面近景）因此以这间办公室为背景，
## 而不再以天台为背景。
##
## 判据 = **教程未完成（`BaseManager.should_start_on_rooftop()`）且本档没有运行时快照**：
##   · 只有「全新存档的第一次进场」走这里。2026-09-23 之前它复用「从天台开始」的判据，
##     于是「在天台边缘下线」也被当成新档（落办公室 + 收走身上的枪），已修正；
##   · 不是死亡返城 / 撤离返航 —— 那两个路径显式声明 `SPAWN_BASE_99F`，落 99F 基地；
##   · 不是远征单层关卡 —— 远征有自己的 15×15 入口安全房出生点。
##
## ⚠️ 98F 除入口房外的另外三间房在启动时**尚未实例化**（它们照常由到达门事务的
## `_commit_floor_bundle(2)` 补齐）。所以本分支必须**先把整层 bundle 提交掉**再落位，
## 顺序颠倒会拿到 null 房间并静默退回天台出生点。
const NEW_GAME_OPENING_ROOM_ID := "floor_01_exit"
const NEW_GAME_OPENING_AUTHORED_ROOM_ID := "master_office"
const NEW_GAME_OPENING_FLOOR_INDEX := 2
## 出生点相对房间原点的偏移。房间原点是规划中心、Y 即该层楼面，所以这里与
## `FACILITY_LOGOUT_SPAWN` / `_expedition_entry_spawn_offset()` 同口径取 +0.05。
##
## ⚠️ 落在**房间中心**（局部 0,0）是安全的，但它依赖一个前提：98F 台座必须为
## 授权房足迹保留承重面（`TowerFloorStage3D.support_keep_out_rects`）。
## 实测过反例：固定楼梯井洞口 x[−45,−30]×z[0,30] 会伸进办公室西半 10m×15m，
## 那时房中心脚下没有任何 FloorSupport，玩家从 −29.97 一路掉到 97F（−36.0）。
## 洞口按足迹削掉压在房内那一段之后，房中心才有楼板。
## 验收：`verify_new_game_opening`（落位 + 静止 + 承重覆盖）与
## `verify_block00_floor98_assembly` K 段（四房足迹承重覆盖）。
const NEW_GAME_OPENING_SPAWN_OFFSET := Vector3(0.0, 0.05, 0.0)

## —— 新游戏开场的武装口径（2026-09-22 主人要求；2026-09-23 改由剧情刷枪）——
## 玩家**开局身上没有枪**、**也没有保底备弹**（后者 2026-11-09 业主取消；原先由
## `GUARANTEED_LOADOUT_AMMO_ROUNDS = 300` 独立发放、与「有没有枪」无关）。地上那把枪
## **由剧情刷出来**：`nar_tower_opening_01_wake` 的 `scene.spawn_item`（`item_id` = 出厂枪），
## 站位就是下面这个偏移 —— 起身走过去捡起来，正好是自己该有的那把。代码侧只剩
## 「收回身上的枪」（`_clear_new_game_opening_loadout()`）。出厂枪已改为弹匣无限，
## 所以新档没有备弹也能打。
##
## 落点是**房间局部系**偏移（房间节点原点 = 房中心，见 `DungeonRoom3D` 的 ±dimensions/2 约定）。
## 2026-09-22 真机实测：办公室局部尺寸 (15, 20)、东门在局部 **(7.5, 0, -2.5)**，
## 所以本值 = 「离门 2.2m、出门方向（+x）的右手侧 1.8m」（朝 +x 时右手 = +z）。
## ⚠️ 本常量**不再被生产代码消费**，它现在的唯一作用是当**剧本两处偏移的等值基准**：
## 剧本里 `scene.spawn_item` 的 `point_offset` 与 `actor.face` 的 `to_point_offset`
## 必须都与它相等（「对着枪说」得朝它转）；真机验收有**等值断言**，改一处漏一处会变红。
const NEW_GAME_OPENING_DROP_OFFSET := Vector3(5.3, 0.05, -0.7)

## —— 98↔99 楼梯间门 = 普通门（2026-09-21 主人要求）——
## 「这个区域的门都按普通门办：可以自由开关、不用条件、参考 99F 基地两边的门。」
## 98F 门厅东门（`floor_01_entry` 东门 ↔ 99F 基地 `facility` 东门）从 98F 侧
## 必须能随时打开，所以停用原「98F 大循环首门」那套条件：
##   · 进 98F 后门在身后重新关闭（`_on_initial_loop_entry_physically_entered`）；
##   · 从 98F 侧反向开门 = 放弃大循环、弹撤退二次确认（`_show_initial_loop_retreat_warning`）。
## 原口径见 `docs/v0.1/05_技术施工_关卡生成与爬楼.md` §3.3.1 与
## `docs/v0.1/12_全游戏完成度清单.md` 的 P0「98F大循环首门封闭与撤退」。
##
## 置回 true 即整条恢复（三处消费点：`_try_open_room_door` 的封印早退、
## `_activate_stair_arrival` 的武装、`_on_initial_loop_entry_physically_entered` 的封门）。
## ⚠️ 与 `authored_layout_peaceful` 无关：和平区只管门策略/刷怪/门扇，不碰这条。
const INITIAL_LOOP_GATE_SEAL_ENABLED := false

## —— 99F 基地西侧楼梯门（→ 100F 天台）= 不可开启（2026-10-30 主人要求）——
## 「基地西边那个门，就是通往 100 层天台的那个门，做成不可开启的状态。
##   过去点击后显示无法开启，需要钥匙。」
##
## 位置口径：`_declare_edge("start", "facility", "vertical", "west", "west", "west")`
## —— 99F `facility` 的 west 门与 100F `start`（天台）的 west 门，是同一条垂直边
## 两端的门板，中间由 `Stair_A` 连接。
##
## 锁**两端**，不是只锁基地那侧：只锁一侧等于单向放行 —— 玩家从天台推门下来
## 照样能过，画面上的锁就只是装饰。门板两端同锁才叫「这条路封了」。
##
## 与既有门策略的区别：清房 / 房间钥匙 / 命运卡那套是「条件满足就能开」的
## **局内门槛**；这里要的是**绝对拒绝**。`requires_key` 仅用于文案与快照语义，
## 本局没有任何地方会发放这把钥匙 —— 以后要接钥匙，把 `_lock_..._door()`
## 里的 `set_openable(false)` 改成按持有状态推导即可，门牌与合作交互都不用动。
##
## ⚠️ 不碰 `_base_rooftop_transit_door`（东侧阁楼门，100F 东侧上层门墙的外梯接口）。
## 那是另一条上天台的路，本需求只封西侧楼梯，别顺手一起封。
const BASE99_ROOFTOP_STAIR_DOOR_LOCKED := true
const BASE99_ROOFTOP_STAIR_DOOR_LOCKED_REASON := "无法开启 · 需要钥匙"
## 锁定状态的门牌：常驻在门顶上方，是玩家唯一能读到的整句文案 ——
## `status_label` 所在面板自 10-17 起就整体隐藏，`DoorPrompt` 也已在
## 圆点接管后退役（`RoomDoor3D.set_prompt_visible` 是空实现），
## 圆点按键牌只显示「(e) 动词」，装不下「需要钥匙」这半句。
const BASE99_ROOFTOP_STAIR_DOOR_SIGN_LIFT_M := 1.55
const BASE99_ROOFTOP_STAIR_DOOR_SIGN_FONT_SIZE := 30

# The centered corridor GLB extends +0.1505m above its origin. This branch
# shares a flush walk plane with the office and the stair's upper landing.
const OFFICE_APPROACH_TILE_ORIGIN_Y := -0.1505
const STAIR_WIDTH := TOWER_GEOMETRY.PASSAGE_WIDTH_M
const STAIR_RUN := TOWER_GEOMETRY.RUN_LENGTH_M
const STAIR_LANE_SPACING := TOWER_GEOMETRY.LANE_CENTER_SPACING_M
const STAIR_GUARD_HEIGHT := TOWER_GEOMETRY.GUARD_HEIGHT_M
# Blender v021 两侧扶手中心距梯跑中心约2.15m；角色阻挡必须贴合可见扶手，
# 不能沿6m承重面外缘放到3.12m处，否则角色会先穿过约0.97m可见栏杆。
const STAIR_VISIBLE_GUARD_HALF_WIDTH_M := 2.15
# 栏杆阻挡覆盖整跑并在坡脚/坡顶各多出少量长度，与平台阻挡消除接缝。
const STAIR_GUARD_COLLISION_OVERLAP_M := 0.20
# 楼板边缘阻挡向梯跑扶手中心各搭接少量距离，封住转角缝而不封闭楼梯入口。
const STAIR_GUARD_CORNER_JOIN_OVERLAP_M := 0.15
# 默认镜头史（`;`拉近 / `'`拉远每按一次沿“相机→焦点”视线轴移动0.20m；
# P 键调试面板「镜头雾气 → 俯仰」每按一次绕焦点转动5°）：
#   v0.1 初始   = 玩家局部 (0, 8.0, 2.77)                        | 半径 8.330240
#   2026-09-13 = 上一版基础上按 `'` 拉远 15 次 → (0, 10.719009, 4.037671) | 半径 11.330240
#   2026-10-09 = 主人实操认为再按 `;` 拉近 4 次更合适 → (0, 9.993940, 3.699625) | 半径 10.530240
#   2026-10-15 = 主人按 `'` 拉远 4 次回到 09-13 机位，再在 P 面板按一次「压低」
#                → (0, 10.262659, 4.914455)                       | 半径 11.330240
# 前三步都只改“相机→焦点”向量的长度、不碰方向，所以默认俯视角始终 65.003882°、FOV 65°不变。
# 2026-10-15 是本组常量**首次改变俯视角**：绕固定焦点 (0, 0.45, -0.75) 压低 5°，
# 俯角由 65.003882° 变为 60.003882°；半径因“先拉远4次(+0.80m)、后绕焦点旋转(半径不变)”
# 而定格在 11.330240m。等效换算：offset = 11.330240 × (sin60.003882°, cos60.003882°)
# = (9.812659, 5.664455)，故高度 = 0.45 + 9.812659、后移 = 5.664455 − 0.75。
const CAMERA_HEIGHT_M := 10.262659
const CAMERA_DEFAULT_TRAILING_M := 4.914455
const CAMERA_LOOK_HEIGHT_M := 0.45
const CAMERA_LOOK_AHEAD_M := 0.75
const CAMERA_FOV_DEG := 65.0
# 2026-11-17：仅远征01固化旧默认按 `'` 五次（+1.00m）；2026-11-18 业主追加8次，
# 累计13次 = 2.60m。公共机位与临时调试量不变。
const CAMERA_EXPEDITION_01_DISTANCE_OFFSET_M := 2.6
const CAMERA_EXPEDITION_01_BOSS_ZOOM_STEPS := 22
# Apostrophe adds 0.20 m along the focus-to-camera ray, not along world Y.
const CAMERA_EXPEDITION_01_BOSS_DISTANCE_OFFSET_M := (
	CAMERA_EXPEDITION_01_BOSS_ZOOM_STEPS * Player3D.DEBUG_CAMERA_TRAILING_STEP_M
)
const CAMERA_EXPEDITION_01_BOSS_ZOOM_RESTORE_SECONDS := 4.0
const CAMERA_EXPEDITION_PROFILE_SMOOTH_RATE := 4.0
const CAMERA_LOWER_WALL_PROBE_HEIGHT_M := 1.09
# 探针从角色前侧开始并向镜头后方穿过角色。若从角色身后0.42m起射，
# 角色贴墙时起点会落入0.30m厚的墙体，射线便可能漏掉“从内部出发”的墙。
const CAMERA_LOWER_WALL_PROBE_START_M := -0.46
const CAMERA_LOWER_WALL_PROBE_LENGTH_M := 7.47
const CAMERA_LOWER_WALL_PROBE_LATERAL_OFFSETS_M := [-0.32, 0.0, 0.32]
const CAMERA_LOWER_WALL_LIFT_MAX_M := 0.30
const CAMERA_LOWER_WALL_LIFT_BLEND_DISTANCE_M := 1.37
const CAMERA_LOWER_WALL_LIFT_RISE_RATE := 8.0
const CAMERA_LOWER_WALL_LIFT_FALL_RATE := 4.5
const CAMERA_LOWER_WALL_MIN_TRAILING_M := 0.15
# 收镜必须在墙进入当前默认镜头通道时触发，不得沿用任何旧阈值；
# 公共常量跟随 CAMERA_DEFAULT_TRAILING_M 自动更新（4.914455m）；远征01经
# _camera_lower_wall_retract_trigger_m() 读取本关基础后移6.214302m，其它关不变。
# 「跟随」而非冻结旧绝对值 3.699625，是有几何依据的：探针量出的是墙到玩家的距离，
# 而相机在玩家后方 trailing 处，于是 distance − trailing = 相机到墙的距离。令阈值 =
# trailing，触发点恰好落在「相机一碰到墙」上；若冻结旧值，相机得先穿墙 1.21m 才收镜。
const CAMERA_LOWER_WALL_RETRACT_TRIGGER_M := CAMERA_DEFAULT_TRAILING_M
const CAMERA_LOWER_WALL_RETRACT_EXIT_MARGIN_M := 0.20
const CAMERA_WALL_LOOK_RELEASE_TRAILING_EPSILON_M := 0.05
const CAMERA_WALL_LOOK_RELEASE_LIFT_EPSILON_M := 0.01
const CAMERA_LOWER_WALL_RETRACT_RATE := 10.0
const CAMERA_LOWER_WALL_EXTEND_RATE := 4.5
const CAMERA_LOWER_WALL_MAX_RAY_HITS := 8
# Base pushable seats also enable layer 5 in the player's mask. Use a dedicated
# channel for the new passage proxies so they can span the breach without blocking it.
const OFFICE_SOUTH_WALL_CAMERA_LAYER := 1 << 5
const STAIR_UNDERSIDE_CAMERA_LAYER := 1 << 6
const CAMERA_WALL_COLLISION_MASK := (
	1 | GameDesignConfig.COLLISION_LAYER_CAMERA_ONLY | OFFICE_SOUTH_WALL_CAMERA_LAYER
	| STAIR_UNDERSIDE_CAMERA_LAYER
)
# 只查询明确标记的楼梯、接驳楼板及房型顶盖，不让普通地板误压镜头。
const CAMERA_STAIR_SLAB_PROBE_START_HEIGHT_M := 1.31
const CAMERA_STAIR_SLAB_CLEARANCE_M := 0.28
const CAMERA_STAIR_SLAB_MIN_HEIGHT_M := 1.25
const CAMERA_STAIR_SLAB_RECOVER_RATE := 5.0
const CAMERA_STAIR_SLAB_MAX_RAY_HITS := 8
const CAMERA_STAIR_SLAB_LATERAL_OFFSETS_M := [-0.24, 0.0, 0.24]
const CAMERA_STAIR_SLAB_TOP_SURFACE_TOLERANCE_M := 0.20
# Near plane (0.10m) + cosmetic shake (up to 0.19m) + 0.11m of edge margin.
const CAMERA_STAIR_FINAL_CLEARANCE_M := 0.40
const STAIR_ARRIVAL_INTERACTION_DISTANCE_M := 3.4
# 楼梯资产位于65m核心外侧：沿外法线预留20m、沿折返方向预留30m。
# 该占位参与整层布局规划，普通/随机房间不得进入；楼梯大厅自身作为接口例外。
const STAIR_PLAN_OUTWARD_DEPTH_M := 20.0
const STAIR_PLAN_TANGENT_LENGTH_M := 30.0
const CAMERA_OCCLUSION_RAY_OFFSETS := [
	Vector3.ZERO,
	Vector3(-0.48, 0.30, 0.0),
	Vector3(0.48, 0.30, 0.0),
	Vector3(0.0, 0.72, 0.0),
]
const CAMERA_OCCLUSION_MIN_BLOCKED_RAYS := 2
# 玩家移动时仍按物理帧刷新，保证贴墙镜头没有额外延迟；站立时降至30Hz，
# 只削减肉眼不可见的重复物理查询，镜头位置和平滑仍保持每物理帧更新。
const CAMERA_PROBE_MOVING_INTERVAL := 1.0 / 60.0
const CAMERA_PROBE_IDLE_INTERVAL := 1.0 / 30.0

var _active_facility_menu: CanvasLayer = null
var _facility_nodes: Array[BaseFacility3D] = []
var _facility_decor_nodes: Array[Node3D] = []
var _facility_art_layout: Node3D
var _base_rooftop_transit_door: RoomDoor3D
## 99F 常驻 NPC。与设施同父级（`Art`），房间流送/隐藏时一起走。
var _base_npc: NpcCharacter3D
## 战败归航救援演出（2026-11-08）。只在 99F 基地、且当次归航带着救援暂存时才装配；
## 生命周期归 TowerDescent3D，内容/时间轴归 `Base99Rescue3D`。
var _base_rescue: Base99Rescue3D
var _simple_transit_door_components: Array[Node] = []
var _descent_side_sequence: Array[String] = []
var _edge_side_by_key: Dictionary = {}
var _edge_door_sides_by_key: Dictionary = {}
var _stair_surface_snap_count := 0
var _stair_support_surface_count := 0
var _declared_edges: Array[Dictionary] = []
## 纯通洞边（flow 模式 `connections` 声明的边）：几何上是永远通着的洞，没有门扇。
##
## 单独记一份而不只是写 `_open_edges[edge] = true`，是因为 `_build_topology()` 会
## `_open_edges.clear()` 后整体重建 —— 直接写状态会被它冲掉（实测 26 条边全回到关闭）。
## 这份集合是**声明**，`_build_topology()` 重建时按它决定"缺省是否已开"。
var _open_passage_edges: Dictionary = {}
var _edge_kind_by_key: Dictionary = {}
var _room_floor_index: Dictionary = {}
var _floor_room_ids: Dictionary = {}
# Branch footprints participate in physical ownership, not ordinary FloorBundle or floor-stage construction.
var _office_route_room_ids: Dictionary = {}
var _floor_layout_templates: Dictionary = {}
var _floor_plan_snapshots: Dictionary = {}
# 只持有未提交的相邻层资源。实际房间和碰撞仍在原子开门提交时创建。
var _arrival_facility_resources: Array[Resource] = []
var _arrival_prefetch_plan: Dictionary = {}
var _arrival_layout_nodes: Dictionary = {}
var _arrival_gate_pending := false
var _arrival_gate_checkpoint: Dictionary = {}
var _arrival_prefetch_running := false
var _floor_seed_gate_edges: Dictionary = {}
var _floor_stages: Dictionary = {}
var _journey_hud_elapsed := 0.0
var _announced_floors: Dictionary = {}
var _arrival_title: Label
var _arrival_tween: Tween
var _arrival_tween_paused_for_lock := false

var _active_transition_edge := ""
var _transition_upper_floor := -1
var _transition_lower_floor := -1
var _transition_progress := 0.0
var _atmosphere: Node3D
var _ward_light_rig: Node3D
var _unlocked_elevator_floors: Dictionary = {99: true}
var _elevator_overlay: Control
var _elevator_facility: BaseFacility3D
var _elevator_facilities_by_floor: Dictionary = {}
var _elevator_access_room_by_floor: Dictionary = {}
## 状态块里的基地金币读数。2026-11-18 起是原「楼层/目标/按键」引导卡唯一留下的内容，
## 挂在 `_hud_stat_column`（血条 → 电芯 → 金币）末尾，由容器落位。
var _tower_base_currency_label: CoinBankLabel
var _coin_sweep_retry_after_ms := 0
var _world_time_label: Label
## 冷启动/显式主页这**一次**入口的覆盖层槽位，承载二者之一：
## `MainEntryScreen3D`（已有存档 → 主页菜单）或 `OpeningMovieScreen3D`
## （全新存档 → 开场影片）。类型是两者公共父类 `CanvasLayer`：塔楼只按
## `prepare_gameplay_hud / is_camera_override_active / transition_finished`
## 三个契约调用，不按具体类型分支。
var _main_entry_screen: CanvasLayer
var _entry_context: Dictionary = {}
var _authoritative_floor_index := -999
var _loaded_floor_indices: Array[int] = []
var _protected_floor_patch_center := Vector3.ZERO
var _floor_visibility_poll_count := 0
var _floor_visibility_apply_count := 0
var _generated_floor_indices: Array[int] = []
var _floor_plan_commit_reasons: Dictionary = {}
var _floor_layout_plan_conflicts: Array[String] = []
var _planned_floor_indices: Array[int] = []
var _boss_descent_gate_edges: Dictionary = {}
var _airlock_front_edges: Dictionary = {}
## 远征关卡入口门（安全屋→01 号房）：与塔楼 floor_seed_gate 同语义，固定免费通行。
var _expedition_entry_gate_edges: Dictionary = {}
## 本层是否为「flow 规则」关卡（远征03 那种 EGT 式骨架关卡）。
##
## flow 关卡**规则独立**，不继承远征01 的钥匙/命运卡门槛：
##   · 门不要房间钥匙（业主 2026-10-28：「不需要房间钥匙这个设定」）；
##   · 门不弹命运卡（那是远征01 的局内经济，本关没有那套预算）；
##   · 战斗房进房封门、清完自动开门（EGT 的房门语义）。
##
## 用成员态而不是每次查 `_floor_plan_snapshots`：`_door_policy_for_edge()` 是逐边
## 热路径，且建门时 plan 不一定已就位。
var _flow_rules_active := false
## r5：新档开场主场景第一帧之前的黑幕；随后移交给 `MainStoryPrologue3D`。
var _opening_veil: ScreenVeil = null
## r5：98F/97F 怪物表现层是否已预热过（一局只做一次）。
var _narrative_cast_prewarm_started := false
# 主塔开场首绘会早于存档恢复结束，不能借用恢复完成时即清空的加载临时数组。
# 只持有本次主塔已有计划的场景和首绘资源，随主塔实例释放。
var _narrative_frontier_resources: Array[Resource] = []
## 启动页是否还在覆盖「主场景首帧编译」（见 `hold_gameplay_for_startup_screen()`）。
## 期间不许发 `gameplay_started`：那会让 P1 在 logo 底下空播，玩家错过 CG 开头。
var _startup_gate_held := false
var _startup_world_ready := false
var _startup_prewarm_progress := 0.0

## 关卡计划声明的门策略（`door_policy` 段）。非空 ⇒ 本关**所有边**都按它开门。
##
## 与 `_flow_rules_active` 是两件事，别混：
##   · flow 规则是「骨架关卡内置的 EGT 口径」（写死在代码里，远征03 用）；
##   · 这一段是「关卡数据自己声明的口径」（远征01 2026-11-06 用它关掉钥匙与命运卡）。
## 计划声明优先于 flow 分支 —— 关卡数据永远比代码默认更该说话。
var _plan_door_policy: Dictionary = {}

## 玩家是否已经交给 flow 门的感应器（见 `_bind_flow_door_proximity`）。
## 只在「确实还有门没绑上」时为假，随后由 `_process` 兜底补一次。
var _flow_door_proximity_bound := false

## flow 关卡（远征03 起）的房门时序 —— 两段刻意留出的停顿。
##
## Gungeon 的手感不是「跨过门槛门就拍在脸上」：玩家先走两步，门才落下，
## 然后**短暂静默**一下敌人才出场。三件事各有各的理由：
##   · 落门延迟：门扇落下时碰撞是启用的，贴着门框关会把人夹住/弹出去；
##   · 门洞等待：玩家慢一点（或网速/掉帧）时，宁可晚关也不夹人；
##   · 关门→出怪的静默：给玩家一眼看清房间（Gungeon 靠这段时间做"落锁"的反馈）。
## 后者由 `encounter.start_delay_sec` 控制（默认 1.0s），本文件只负责前两段。
const FLOW_ROOM_SEAL_DELAY_S := 0.30
const FLOW_ROOM_SEAL_DOORWAY_WAIT_S := 0.90
## 门落之后的静默（秒）：Gungeon 里这段是"落锁"的反馈窗口，敌人在它之后才出场。
## 太短则门和怪挤在同一帧，太长会让玩家以为漏刷。
const FLOW_ROOM_SPAWN_PAUSE_S := 0.45
## 房间外黑幕的高度：墙顶 2.8m + 0.08m。低于墙顶会被墙挡住（等于没挖洞），
## 高出太多则从门洞看出去会看到"天花板压下来"。

## 程序化房间的墙厚（`DungeonRoom3D._build_wall()` 里的 `thickness := 0.28`）。
## 幕墙放在墙**外表面之外**，所以要用它算偏移；改墙厚时这里必须同步。
const FLOW_ROOM_WALL_THICKNESS_M := 0.28
## 程序化房间的墙高（`DungeonRoom3D._build_wall()` 里的 `height := 2.8`）。
## 幕墙**门洞的上沿就是这个高度**，理由见 `_build_flow_view_walls()`。
## 改墙高时这里必须同步。
const FLOW_ROOM_WALL_HEIGHT_M := 2.8
## 高墙房可独立指定幕墙门洞顶，不能让整个墙高变成透景开口。
func _room_view_curtain_opening_top_m(room: DungeonRoom3D) -> float:
	if room_view_curtain_door_top_m > 0.0:
		return room_view_curtain_door_top_m
	if room == null:
		return FLOW_ROOM_WALL_HEIGHT_M
	var declared := float(room.get_meta("room_wall_height_m", 0.0))
	return declared if declared > 0.0 else FLOW_ROOM_WALL_HEIGHT_M

## 幕墙与墙外表面之间留的空隙：贴太近会与墙面共面打架。
const FLOW_VIEW_WALL_GAP_M := 0.02
## 幕墙的竖直范围。下沿沉到地面以下（俯角压低时看得到地平面边缘），
## 上沿远高于相机（10.26m）—— 任何"向外看"的视线都必然穿过它。
##
## ⚠️ 别再往低压。2026-10-29 曾按"dir.y < 0 的视线在墙平面上必然 ≤ 相机高度"
## 把上沿降到 12m，道理没错，但当时同时把幕墙改成了"镜头出门就收起"，
## 结果是玩家进门那几帧能看到**外面的房间和墙外地面**（业主截图红框）——
## 黑色覆盖一旦有缝，观感就整个塌掉。上沿留足余量是这套遮挡的兜底。
const FLOW_VIEW_WALL_BOTTOM_M := -1.0
const FLOW_VIEW_WALL_TOP_M := 26.0
## 黑幕向外扩出的余量。相机约 10m 高、俯角 60° 时，越过墙顶的视线最多再走
## (10 − 2.8) / tan60° ≈ 4.2m 就落地；15m 足以覆盖任何屏幕边缘的余光。
const FLOW_VIEW_MASK_MARGIN_M := 15.0
## 幕墙**在门洞处**留口（业主 2026-10-30：「想办法把门的位置不要有黑幕」）。
##
## 余量 0.60m 是**算出来的**，不是试出来的。幕墙贴在墙外表面外
## `off = 0.14 + 0.02 = 0.16m`，即比墙中心面再远 `0.14 + 0.16 = 0.30m`。
## 从镜头看，门洞开口在幕墙平面上的投影是**以镜头为中心放大的**，放大率
## `(d + 0.30) / d`，d = 镜头到墙中心面的水平距离。镜头被夹取保证在房间内缩
## `FLOW_CAMERA_ROOM_INSET_M = 0.55m` 以内侧，最近可贴到 `d = 0.55`：
##   半宽 1.1m × (0.55 + 0.30) / 0.55 = 1.70m ⇒ 每侧要多让 0.60m。
## 取最坏情况（贴门洞）的 0.60m，投影区一定被洞盖住，门洞边缘不会留一条黑。
##
## 洞**偏大无害**：幕墙贴在墙垛外侧，穿过「洞内、但墙中心面落在门洞外」的视线
## 会先撞上墙垛（实体墙，不透明），根本看不到那块幕墙。所以「宁可大一点」。
## 洞**偏小就是一条黑边**：从门洞里看出去，边缘会被幕墙挡住 —— 这正是业主报的那块黑。
const FLOW_VIEW_DOOR_HOLE_BLEED_M := 0.60
## 正在等待落门的房间（room_id → 已等待秒数）。用成员而不是 Timer 节点：
## 房间可能在一帧内被流送换掉，协程里每帧都要重新判 `is_instance_valid`。
var _pending_flow_seals: Dictionary = {}
## 黑幕当前挖洞的房间。换房时重建（洞跟着玩家走）。
var _flow_view_mask_room_id := ""
## 当前这圈幕墙的根节点（`_clear_flow_view_nodes()` 会置空）。
## 存引用是为了换房重建时不必全树 `find_child`（幕墙**恒显**，不按镜头显隐）。
var _flow_view_wall_root: Node3D
var _legacy_flow_masks_cleared := false
var _flow_curtain_material: StandardMaterial3D
## 允许穿过「刷怪推迟」覆盖的一次性放行（见 `_spawn_room_enemies()`）。
var _flow_spawn_passthrough: Dictionary = {}
var _boss_descent_key_count := 0
var _level_elevator_edge := ""
var _last_bundle_room_count := 0
var _last_bundle_corridor_count := 0
var _airlock_warning_overlay: Control
var _pending_airlock_candidate: Dictionary = {}
var _active_airlock_room_id := ""
var _unloaded_segment_floor_indices: Array[int] = []
var _last_unloaded_room_count := 0
var _last_destroyed_world_loot_count := 0
var _player_occlusion_meshes: Array[GeometryInstance3D] = []
var _player_original_overlays: Dictionary = {}
var _player_occlusion_material: StandardMaterial3D
var _player_occluded := false
var _camera_blocked_ray_count := 0
var _camera_probe_accumulator := CAMERA_PROBE_IDLE_INTERVAL
var _camera_probe_refresh_count := 0
var _camera_probe_interval_s := CAMERA_PROBE_IDLE_INTERVAL
var _camera_lower_wall_detected := false
var _camera_door_plane_z := INF
var _camera_lower_wall_retract_active := false
var _camera_wall_look_direction := Vector3.ZERO
var _camera_lower_wall_distance_m := -1.0
var _camera_lift_target_m := 0.0
var _camera_lift_current_m := 0.0
var _camera_trailing_target_m := CAMERA_DEFAULT_TRAILING_M
var _camera_trailing_current_m := CAMERA_DEFAULT_TRAILING_M
var _camera_stair_slab_detected := false
var _camera_stair_slab_clearance_height_m := -1.0
var _camera_stair_slab_drop_target_m := 0.0
var _camera_stair_slab_drop_current_m := 0.0
var _camera_stair_final_drop_m := 0.0
var _camera_stair_final_travel := 1.0
var _stair_camera_guard_shapes: Array[CollisionShape3D] = []
var _camera_profile_active := false
var _camera_profile_height_target_m := CAMERA_HEIGHT_M
var _camera_profile_height_current_m := CAMERA_HEIGHT_M
var _camera_profile_trailing_target_m := CAMERA_DEFAULT_TRAILING_M
var _camera_profile_trailing_current_m := CAMERA_DEFAULT_TRAILING_M
var _camera_profile_yaw_target_deg := 0.0
var _camera_profile_yaw_current_deg := 0.0
var _camera_profile_look_height_target_m := CAMERA_LOOK_HEIGHT_M
var _camera_profile_look_height_current_m := CAMERA_LOOK_HEIGHT_M
var _camera_profile_look_ahead_target_m := CAMERA_LOOK_AHEAD_M
var _camera_profile_look_ahead_current_m := CAMERA_LOOK_AHEAD_M
var _camera_profile_transition_rate := CAMERA_EXPEDITION_PROFILE_SMOOTH_RATE
var _boss_camera_distance_m := 0.0
var _vertical_arrival_open: Dictionary = {}
var _corridor_floor_module_mesh: Mesh
var _corridor_wall_module_mesh: Mesh
var _initial_loop_gate_armed := false
var _initial_loop_gate_sealed := false
var _initial_loop_retreat_overlay: Control = null
var _expedition_exit_overlay: Control = null
var _loading_persistence_waiting := false

# 远征关卡01：独立单层关卡，复用 Dungeon3D 的战斗/命运/掉落/撤离管线，
# 但不含 100F 天台与 99F 基地，也不生成任何楼梯与电梯。
# 由关卡场景 `scenes/ExpeditionLevel01_3D.tscn` 覆盖下面两个导出项来开启；塔楼默认 false/空。
# ⚠️ 该场景**只继承公共关卡基座 `scenes/Dungeon3D.tscn`**，不再继承塔楼关卡场景
# `scenes/TowerDescent3D.tscn`——塔楼内容因此根本不参与加载，而不是靠运行时逐条排除。
# 本文件里所有 `is_expedition()` 分支仍是实测必需（同一份脚本服务两种关卡），
# 但它们已不再是「干净场景」的保证；保证在场景结构本身（见 verify_expedition_level01_flow）。
#
# 关卡构成（规划器见 FloorPlanGenerator.generate_expedition）：
#   入口安全屋 15×15（id=start） → 内容房 room_01…room_05（各 25×25，种子随机排布）
#   → 撤离房 extraction（25×25）。单层 floor_index = EXPEDITION_LAYER_INDEX。
const EXPEDITION_LAYER_INDEX := 0
## 默认远征关卡的设计源 id。真正的取值走 `get_expedition_level_id()`：
## 优先场景显式声明的 `expedition_plan_id`，其次运行标识 `expedition_run_id`，
## 都为空才回退到这里。三个值同源不是巧合 —— 关卡 id、存档标识、设计源目录名
## 在远征关卡里是同一个东西，拆成三份只会制造「改一处漏两处」。
const EXPEDITION_PLAN_KEY := "expedition_01"
## 塔楼关卡的设计源 ID（05.2 §8 S3 接缝用）。与 EXPEDITION_PLAN_KEY 同为
## LevelPlanLoader 的目录名，两套关卡表并存互不影响。
const BATTLE_LEVEL_ID := "battle_level01"

@export var expedition_mode: bool = false
## 运行时标识：进存档的隔离标识，也是续局路由的键。关卡场景必须显式声明。
@export var expedition_run_id: String = ""
## 设计源 id（`source/art/whitebox/tower_zones/<id>/`）。留空则跟随 expedition_run_id。
## 单独留一个出口是为了让「同一份设计源、两个不同 run_id」这种对照实验不必复制目录。
@export var expedition_plan_id: String = ""
## Expedition combat capabilities are independent: main-path combat may be active
## while optional secret-branch combat and extraction interception remain disabled.
@export var expedition_non_boss_combat_enabled := true
@export var expedition_secret_combat_enabled := true
@export var expedition_extraction_defense_enabled := true
## 幕墙是独立表现能力。场景可提供超出逻辑房框的围护包络（正式布局局部米）。
@export var room_view_curtain_enabled := false
## Optional authored 5 m floor surface outside rooms; support remains owned by the floor stage.
@export var expedition_apron_tile: PackedScene
## Negative retains the historical level-specific base distance (including the 01 reference).
@export var indoor_camera_base_pullback_m := -1.0
@export var room_view_curtain_wall_thickness_m := FLOW_ROOM_WALL_THICKNESS_M
## 相对门槛的幕墙开口上沿；0 保留原有按房高推导的规则。
@export var room_view_curtain_door_top_m := 0.0
@export var room_view_curtain_bounds: Dictionary[String, AABB] = {}
@export var atmosphere_fog_density_override := -1.0
@export var atmosphere_volumetric_fog_density_override := -1.0
@export var facility_color_grading_profile: SceneColorGrading
## 测试接缝：强制 98F 回落到生成器房表，跳过区块00 授权布局接管。
## 生成器的结构契约（5m 网格 / 走廊计数 / 门墙归属）由 verify_tower_grid_component_alignment
## 在「纯净生成器」下验收；98F 被区块00 接管后的装配另由 verify_block00_floor98_assembly 验收。
## 默认 false = 运行时行为完全不变。
@export var force_standard_floor_plan_for_test: bool = false
## 测试接缝：在 test_mode 下选择正式 99F 阁楼开场；同时开启 force_main_story_for_test
## 才会装配主线控制器（正式落点与椅子均由它解析）。默认 false 保留天台对照入口。
@export var force_new_game_opening_for_test: bool = false
## 测试接缝：在 test_mode 下仍执行独立副本成功撤离的「结算提交 + 所有权交接写盘」。
## 存在意义 —— 那两步在真机由 `if not test_mode:` 守护，headless 下拿不到交接快照，
## 也就无法断言返航落点真的能把携带物装回。写盘目标由验收换成临时路径，
## 场景切换仍被 `test_mode` 拦住。默认 false = 既有行为逐字不变。
@export var force_extraction_settlement_for_test: bool = false
@export_enum("base", "database", "disabled", "boss_test") var main_story_profile := "base"
@export var force_main_story_for_test := false

const MAIN_STORY_SCRIPT = preload("res://src/narrative/MainStoryChapter3D.gd")
## 97F 手摆敌群注入（主线开场 §9.2）。用 preload 而不是全局类名：
## 新脚本第一次进工程时全局类缓存尚未刷新，按类名引用会在冷启动直接解析失败。
## 主线四孔嵌件在 99F 美术布置层里的台面点（主门下方低矮设备柜台面，y=1.38）。
const MAIN_STORY_INSERT_LOCAL := Vector3(5.0, 1.38, -3.77)
const MAIN_STORY_EXTRACTION_KEY := "main_story_auto_extraction"
const MAIN_STORY_EXTRACTION_SECONDS := 8.0
const MAIN_STORY_SAFE_BEACON_SCENE := "res://assets/art/props/dungeon_3d/prp_extraction_safe_beacon_root_top3d.tscn"
const MAIN_STORY_SAFE_BEACON_ASSET_ID := "PRP-EXTRACTION-SAFE-BEACON-3D"
var _main_story_controller: MainStoryChapter3D
var _main_story_pedestal: Node3D
var _main_story_host_ready := false
var _main_story_gameplay_started := false
var _main_story_auto_extraction: Dictionary = {}
var _main_story_safe_beacon: ExtractionBeacon3D = null
var _main_story_safe_beacon_retry := 0.0
var _main_story_extraction_retry := 0.0
var _main_story_extraction_committing := false
var _main_story_return_to_base := false
var _main_story_extraction_label: Label


## 地图差异只在装配器这一处归一；其余远征绝不装主线控制器。
func _main_story_run_profile() -> String:
	if main_story_profile == "disabled" or (test_mode and not force_main_story_for_test):
		return "disabled"
	if is_expedition():
		if main_story_profile == "boss_test":
			return "boss_test"
		match get_expedition_level_id():
			"expedition_01": return "database"
			"99": return "boss_test"
		return "disabled"
	return "base" if main_story_profile == "base" else "disabled"


func _ensure_main_story_controller() -> void:
	if _main_story_run_profile() == "disabled" or is_instance_valid(_main_story_controller):
		return
	_main_story_controller = MAIN_STORY_SCRIPT.new() as MainStoryChapter3D
	_main_story_controller.name = "MainStoryChapter3D"
	_main_story_controller.tree_exiting.connect(_on_main_story_controller_exiting)
	_main_story_controller.set_process(false)
	add_child(_main_story_controller)
	_main_story_controller.set_process(false)


func _on_main_story_controller_exiting() -> void:
	if NarrativeDirector.is_playing() and NarrativeDirector.active_id() in [MAIN_STORY_SCRIPT.BRIEFING_ID, MAIN_STORY_SCRIPT.BOSS_ID, MAIN_STORY_SCRIPT.KEY_RETURN_CALL_ID, MAIN_STORY_SCRIPT.DEPOSIT_ID, PlatformSentinelEncounter3D.TAKEOVER]:
		NarrativeDirector.abort("main_story_host_unloaded")


func _setup_main_story_host() -> void:
	if not is_instance_valid(_main_story_controller):
		return
	var pedestal_path := "res://src/narrative/MainStoryPedestal3D.gd"
	# 四孔嵌件贴在主门下方低矮设备柜的台面上，所以挂在**美术布置层**下（跟着房间一起流送），
	# 不再挂到情报室设施上 —— 业主要求不改原台柜，只把独立嵌件摆上去。
	if _facility_art_layout != null and ResourceLoader.exists(pedestal_path):
		var pedestal_script := load(pedestal_path) as Script
		_main_story_pedestal = pedestal_script.new() as Node3D
		if _main_story_pedestal != null:
			_facility_art_layout.add_child(_main_story_pedestal)
			_main_story_pedestal.call("setup", self)
	_main_story_controller.setup(self, _main_story_run_profile() == "boss_test")
	# r5：把第一帧之前建好的开场黑幕交给剧情控制器（同一个 `ScreenVeil` 实例）。
	if is_instance_valid(_opening_veil) and _main_story_controller.has_method("adopt_opening_veil"):
		var handover := _opening_veil
		_opening_veil = null
		if not bool(_main_story_controller.call("adopt_opening_veil", handover)):
			# 剧情侧没接手（例如 boss_test 档）：幕归塔楼，直接撤掉，不能留黑屏。
			if is_instance_valid(handover):
				handover.queue_free()
	_main_story_controller.set_process(false)
	_main_story_host_ready = true


func _sync_main_story_processing() -> void:
	if not is_instance_valid(_main_story_controller):
		return
	_main_story_controller.set_process(
		_main_story_host_ready and _main_story_gameplay_started
		and not _expedition_loading_active and not _completed and not _is_player_dead()
		and not bool(get_meta("loading_bootstrap_pending", false))
	)


func get_main_story_controller() -> MainStoryChapter3D:
	return _main_story_controller if is_instance_valid(_main_story_controller) else null


func is_main_story_gameplay_started() -> bool:
	return _main_story_gameplay_started


func get_current_room_id() -> String:
	return _current_room_id


func get_main_story_room(id: String) -> Node3D:
	return _room_by_id.get(id) as Node3D


func get_main_story_facility(id: String) -> Node3D:
	for facility in _facility_nodes:
		if is_instance_valid(facility) and facility.facility_id == id:
			return facility
	return null


func get_main_story_pedestal() -> Node3D:
	return _main_story_pedestal if is_instance_valid(_main_story_pedestal) else null


## 四孔嵌件的承载面：主门下方低矮设备柜（`main_door_low_storage_cabinet`）的台面。
## 该柜在美术布置层里是恒等变换的资产包，台面碰撞盒 `SourceObjectBox_000`
## 中心 (5, 1.3, -3.77)、高 0.16，故台面 y=1.38 —— 所以这里给的是布置层局部坐标，
## 再由布置层的真实世界变换换算，运行时不写死世界坐标。
func get_main_story_insert_transform() -> Variant:
	if _facility_art_layout == null:
		return null
	var point := _facility_art_layout.to_global(MAIN_STORY_INSERT_LOCAL)
	return Transform3D(Basis.IDENTITY, point)


## 99F 地面高度。四孔嵌件在台面上，绿苔的站位要落回地面，不能跟着台面抬高。
func get_main_story_floor_y() -> float:
	var room := _room_by_id.get("facility") as DungeonRoom3D
	return room.global_position.y if room != null else 0.0


func get_main_story_boss() -> Node3D:
	if _main_story_run_profile() not in ["database", "boss_test"]:
		return null
	for value in _enemy_nodes_by_room.get("boss", []):
		if is_instance_valid(value) and value is Enemy3D:
			var enemy := value as Enemy3D
			if enemy.current_hp > 0 and enemy.ai_state != "dead" and str(enemy.enemy_data.get("boss_content_id", "")) == "boss_monitor002":
				return enemy
	if is_instance_valid(_active_boss) and _active_boss.current_hp > 0 and _active_boss.ai_state != "dead" and _active_boss.room_id == "boss" and str(_active_boss.enemy_data.get("boss_content_id", "")) == "boss_monitor002":
		return _active_boss
	return null


func resolve_main_story_anchor(id: String) -> Variant:
	if id == "player_front":
		var npc := find_npc(BASE_NPC_ID)
		var room := get_main_story_room("facility") as DungeonRoom3D
		if player == null or npc == null or room == null:
			return null
		var toward := npc.global_position - player.global_position
		toward.y = 0.0
		if toward.length_squared() < 0.001:
			toward = room.global_position - player.global_position
		var wanted := player.global_position + toward.normalized() * 1.25
		var safe := room.resolve_narrative_floor_positions([wanted], [player.global_position], 3.0)
		return safe[0] if not safe.is_empty() else null
	var facility := get_main_story_facility("mission_operations") as BaseFacility3D
	if facility == null:
		return null
	if is_instance_valid(_main_story_pedestal) and _main_story_pedestal.has_method("get_anchor"):
		var anchor: Variant = _main_story_pedestal.call("get_anchor", id)
		if anchor is Vector3:
			return anchor
	# 缺装饰资产时只使用真实设施碰撞中心与前侧，不猜模型子路径。
	var shape := facility._find_primary_body_shape()
	var center := shape.global_position if shape != null else facility.global_position
	if id in ["mission_operations", "operations"]:
		return center + Vector3.UP * 1.5
	if id == "key_slot_rare_earth":
		var room := get_main_story_room("facility")
		var front := room.global_position - center if room != null else -facility.global_basis.z
		front.y = 0.0
		var distance := 2.0
		if shape != null and shape.shape is BoxShape3D:
			var size := (shape.shape as BoxShape3D).size * shape.global_basis.get_scale().abs()
			distance += maxf(size.x, size.z) * 0.5
		var point := center + front.normalized() * distance
		point.y = facility.global_position.y + 0.05
		return point
	return null


func _configure_story_enemy(enemy: Enemy3D) -> void:
	if enemy.enemy_kind == "boss" and _platform_sentinel(_room_by_id.get(enemy.room_id) as DungeonRoom3D) != null:
		enemy.boss_defeat_handoff = try_handoff_boss_death
		if str(enemy.enemy_data.get("boss_content_id", "")) == "boss_monitor002" and is_instance_valid(enemy._overhead_health_root):
			enemy._overhead_health_root.hide()
	if _main_story_run_profile() not in ["database", "boss_test"] or get_main_story_controller() == null:
		return
	if str(enemy.enemy_data.get("boss_content_id", "")) != "boss_monitor002":
		return
	var activation := enemy.get_story_activation_snapshot()
	if (
		(_main_story_run_profile() == "database" and BaseManager.has_narrative_completed(MAIN_STORY_SCRIPT.BOSS_ID))
		or bool(activation.get("completed", false))
	):
		enemy.set_story_activation_hold(false)
		return
	if not bool(activation.get("started", false)) or not bool(_main_story_controller.get_snapshot().get("activation_requested", false)):
		if not bool(activation.get("held", false)):
			_main_story_controller.configure_enemy(enemy)


func _platform_sentinel(room: DungeonRoom3D) -> PlatformSentinelEncounter3D:
	if room == null or room.room_id != "boss" or not is_expedition():
		return null
	return room.get_node_or_null("AuthoredLayoutArtRoot/PlatformSentinelEncounter") as PlatformSentinelEncounter3D


func _bind_platform_sentinel(room: DungeonRoom3D) -> PlatformSentinelEncounter3D:
	var sentinel := _platform_sentinel(room)
	if sentinel == null or sentinel.has_meta("encounter_bound"):
		return sentinel
	sentinel.set_meta("encounter_bound", true)
	sentinel.health_changed.connect(_on_platform_health_changed.bind(room))
	sentinel.defeated.connect(_on_platform_defeated.bind(room))
	sentinel.checkpoint.connect(_on_platform_checkpoint)
	sentinel.tree_exiting.connect(func() -> void: set_scripted_input_hold(false, false, "platform_deploy"))
	var story := get_main_story_controller()
	var rematch := get_expedition_level_id() == "expedition_01" and (
		BaseManager.has_narrative_completed(PlatformSentinelEncounter3D.TAKEOVER) or not _main_story_key_pending()
	)
	sentinel.bind(player, NarrativeDirector if story != null else null, rematch)
	return sentinel


func _on_platform_checkpoint(reason: String) -> void:
	if reason == "platform_deploy" or reason == "platform_combat":
		set_scripted_input_hold(reason == "platform_deploy", false, "platform_deploy")
	if reason == "platform_victory" and _first_boss_victory_needs_commit():
		if _commit_first_boss_victory():
			return
	_queue_runtime_autosave(reason)


## 由最终停机/回桥完成后的真实房间事实驱动；第一阶段倒下、测试99和普通清房不授予。
func _first_boss_victory_needs_commit() -> bool:
	if test_mode or not is_expedition() or BaseManager.has_completed_first_boss():
		return false
	if not bool(GameDesignConfig.expedition_level(get_expedition_level_id()).get("unlocks_mission_operations_on_boss_victory", false)):
		return false
	var room := _room_by_id.get("boss") as DungeonRoom3D
	return is_instance_valid(room) and room.cleared and is_room_boss_defeated(room.room_id)


func _commit_first_boss_victory() -> bool:
	if not _first_boss_victory_needs_commit():
		return true
	if BaseManager.flush_runtime_checkpoint("first_boss_victory") and BaseManager.has_completed_first_boss():
		return true
	status_label.text = "首领胜利尚未保存 · 正在等待重试"
	return false


func try_handoff_boss_death(enemy: Enemy3D) -> bool:
	if str(enemy.enemy_data.get("boss_content_id", "")) != "boss_monitor002":
		return false
	var room := _room_by_id.get(enemy.room_id) as DungeonRoom3D
	var sentinel := _bind_platform_sentinel(room)
	if sentinel == null or sentinel.stage != PlatformSentinelEncounter3D.Stage.DORMANT:
		return false
	if not _claim_enemy_departure(enemy):
		return false
	_hide_boss_hud()
	for value in (_enemy_nodes_by_room.get(room.room_id, []) as Array).duplicate():
		var reinforcement := value as Enemy3D
		if is_instance_valid(reinforcement) and bool(reinforcement.enemy_data.get("boss_reinforcement_spawned", false)):
			if _claim_enemy_departure(reinforcement):
				reinforcement.queue_free()
	_reserved_room_spawns.erase(room.room_id)
	_alive_by_room[room.room_id] = 0
	sentinel.monitor_defeated(enemy)
	return true


func play_platform_takeover_cue(cue: String, params: Dictionary) -> bool:
	var sentinel := _platform_sentinel(get_main_story_room("boss") as DungeonRoom3D)
	return sentinel != null and sentinel.run_cue(cue, params)


func can_advance_platform_takeover() -> bool:
	var sentinel := _platform_sentinel(get_main_story_room("boss") as DungeonRoom3D)
	return sentinel == null or sentinel.can_advance_takeover()


func get_platform_takeover_anchor() -> Variant:
	var sentinel := _platform_sentinel(get_main_story_room("boss") as DungeonRoom3D)
	if sentinel == null:
		return null
	return {"position": sentinel.to_global(Vector3(0.0, 0.3, -6.0)), "basis": sentinel.global_basis}


func _on_platform_health_changed(current: int, maximum: int, phase: int, room: DungeonRoom3D) -> void:
	if room.room_id != _current_room_id:
		return
	var sentinel := _platform_sentinel(room)
	if sentinel == null or phase >= 2 or sentinel.stage == PlatformSentinelEncounter3D.Stage.WON:
		_hide_boss_hud()
		return
	var entering := _active_boss != null or _boss_panel == null or not _boss_panel.visible
	_active_boss = null
	_present_boss_hud("武装平台首领", current, maximum, true, entering)
	_boss_bar.hide()
	_boss_delayed_bar.hide()
	var stack := _boss_bar.get_parent() as Control
	stack.custom_minimum_size.y = _hud_int(18)
	var parts := stack.get_node_or_null("PlatformArmSegments") as HBoxContainer
	if parts == null:
		parts = HBoxContainer.new()
		parts.name = "PlatformArmSegments"
		parts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parts.add_theme_constant_override("separation", 7)
		stack.add_child(parts)
		parts.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in PlatformSentinelEncounter3D.SIDE_LABELS:
			var bar := ProgressBar.new()
			bar.custom_minimum_size.y = _hud_int(18)
			bar.max_value = PlatformSentinelEncounter3D.ARM_HP
			bar.show_percentage = false
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.add_theme_stylebox_override("fill", _boss_bar.get_theme_stylebox("fill"))
			bar.add_theme_stylebox_override("background", _boss_delayed_bar.get_theme_stylebox("background"))
			parts.add_child(bar)
			var label := Label.new()
			label.text = side
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_font_size_override("font_size", 11)
			bar.add_child(label)
	parts.visible = phase == 1
	var hp := sentinel.arm_health()
	for i in range(hp.size()):
		(parts.get_child(i) as ProgressBar).value = hp[i]


func _on_platform_defeated(room: DungeonRoom3D) -> void:
	_kills += 1
	last_killed_enemy_data = {"name": "武装平台首领", "enemy_type": "boss", "boss_content_id": "boss_exp01_platform_sentinel"}
	kill_recorded.emit()
	_mark_room_boss_defeated(room.room_id)
	_mark_room_cleared(room, true)


func _ensure_boss_chest_drop(room_id: String) -> void:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if not (get_expedition_level_id() == "99" and _platform_sentinel(room) != null):
		super(room_id)
		return
	if _clear_drop_settled.has(room_id):
		return
	# 99 does not enable 01's economy for any other room.
	var rewards := CLEAR_DROP_SERVICE_SCRIPT.new()
	var source := LEVEL_PLAN_LOADER.load_level_plan(SHARED_DATABASE_BOSS_LEVEL)
	var configured := rewards.configure(source.get("clear_drops", {}))
	if not bool(configured.get("ok", false)) or not rewards.is_configured():
		push_error("Shared database boss reward configuration is unavailable")
		return
	_apply_clear_drop(room, rewards.roll_room_drop(room_id, "boss", run_seed), "boss_drop:%s" % room_id)


func _clear_drop_offset(room: DungeonRoom3D) -> Vector2:
	var sentinel := _platform_sentinel(room)
	if sentinel != null and sentinel.stage == PlatformSentinelEncounter3D.Stage.WON:
		var center := room.to_local(sentinel.global_position)
		return Vector2(center.x, center.z)
	return super(room)


func _capture_room_runtime_state(room_id: String) -> void:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	# A shell-only room has no bound switch. Its false query is not a light state.
	var keep_saved_light := is_instance_valid(room) and not room._detail_built and (
		room_ceiling_light_only or _uses_expedition_initial_light_roll(room.room_type, room.authored_layout_peaceful)
		or _room_requires_entry_activation(room)
	)
	var saved_light: Variant = null
	if keep_saved_light:
		saved_light = (_segment_runtime_state.get(room_id, {}) as Dictionary).get("room_light_on")
	super(room_id)
	if keep_saved_light and _segment_runtime_state.has(room_id):
		var state := _segment_runtime_state[room_id] as Dictionary
		if saved_light == null:
			state.erase("room_light_on")
		else:
			state["room_light_on"] = saved_light
	var sentinel := _platform_sentinel(room)
	if sentinel != null and _segment_runtime_state.has(room_id):
		_segment_runtime_state[room_id]["platform_sentinel"] = sentinel.export_state()


func _restore_room_runtime_state(room_id: String) -> void:
	super(room_id)
	if not _segment_runtime_state.has(room_id):
		return
	var sentinel := _bind_platform_sentinel(_room_by_id.get(room_id) as DungeonRoom3D)
	if sentinel != null:
		var saved: Dictionary = _segment_runtime_state[room_id]
		sentinel.restore_state(saved.get("platform_sentinel", {}), bool(saved.get("boss_defeated", false)))


func _legacy_boss_reward_claimed() -> bool:
	var key := MainStoryProgress.key_for_level(get_expedition_level_id())
	var story := BaseManager.get_main_story_snapshot()
	if key.is_empty() or MainStoryProgress.key_state(story, key) == MainStoryProgress.STATE_NOT_ACQUIRED:
		return false
	var source := ((story.get("keys", {}) as Dictionary).get(key, {}) as Dictionary).get("acquired_source", {}) as Dictionary
	# 前局拿过主线钥匙，不代表本局普通Boss战利品也领过。
	return not _run_id.is_empty() and str(source.get("runtime_run_id", "")) == _run_id


func _main_story_key_pending() -> bool:
	return MainStoryProgress.key_state(BaseManager.get_main_story_snapshot(), MAIN_STORY_SCRIPT.KEY_RARE_EARTH) == MainStoryProgress.STATE_NOT_ACQUIRED


func _prepare_story_boss_chest_config(room: DungeonRoom3D, config: Dictionary) -> Dictionary:
	if _main_story_run_profile() == "database" and room.room_id == "boss" and str(config.get("id", "")) == "drop_boss" and str(config.get("chest_tier", "")) == "advanced" and _main_story_key_pending():
		config = config.duplicate(true)
		config["mimic"] = false
	return config


func _story_chest_claim(room: DungeonRoom3D, chest: TreasureChest3D) -> Dictionary:
	if _main_story_run_profile() != "database" or room.room_id != "boss" or chest.chest_id != "drop_boss" or chest.chest_tier != "advanced":
		return {"success": true, "applicable": false}
	if not is_room_boss_defeated(room.room_id):
		return {"success": false, "applicable": true, "reason": "首领尚未击败"}
	if not _main_story_key_pending():
		return {"success": true, "applicable": true, "duplicate": true}
	if str(room.get_meta("boss_content_id", "")) != "boss_monitor002":
		return {"success": false, "reason": "运行房间首领身份不匹配"}
	# validate_key_source 认设计源 ID；legacy_room_id 与真实运行房/箱作双向对应。
	var source_room: Dictionary = {}
	var floor := LEVEL_PLAN_LOADER.load_floor_plan(get_expedition_level_id(), 0)
	for value in floor.get("rooms", []):
		var row := value as Dictionary
		if str(row.get("legacy_room_id", row.get("room_id", ""))) == room.room_id and str(row.get("boss_content_id", "")) == "boss_monitor002":
			source_room = row
			break
	if source_room.is_empty():
		return {"success": false, "reason": "首领设计源映射缺失"}
	var source := {
		"level_id": get_expedition_level_id(), "boss_content_id": "boss_monitor002",
		"room_id": str(source_room.get("room_id", "")),
		"chest_id": "drop_%s" % str(source_room.get("room_id", "")),
		"chest_tier": chest.chest_tier, "run_id": get_expedition_run_id(),
		"runtime_room_id": room.room_id, "runtime_chest_id": chest.chest_id,
		"runtime_run_id": _run_id,
	}
	var checkpoint := build_runtime_save_snapshot()
	if checkpoint.is_empty():
		return {"success": false, "reason": "行动快照不可用"}
	var world := checkpoint.get("world_state", {}) as Dictionary
	var rooms := world.get("segment_runtime_state", {}) as Dictionary
	var preview := (rooms.get(room.room_id, {}) as Dictionary).duplicate(true)
	var chests := room.get_persistent_detail_state("treasure_chests")
	var entry := (chests.get(chest.chest_id, {}) as Dictionary).duplicate(true)
	entry["opened"] = true
	entry["mimic"] = false
	chests[chest.chest_id] = entry
	preview["treasure_chests"] = chests
	preview["pending_chest_grants"] = room.get_pending_chest_grants()
	preview["boss_defeated"] = true
	rooms[room.room_id] = preview
	world["segment_runtime_state"] = rooms
	checkpoint["world_state"] = world
	checkpoint[MAIN_STORY_EXTRACTION_KEY] = _new_main_story_extraction_state()
	var result := BaseManager.claim_main_story_key(MAIN_STORY_SCRIPT.KEY_RARE_EARTH, source, checkpoint)
	result["applicable"] = true
	if bool(result.get("success", false)) and not bool(result.get("duplicate", false)):
		result["after_commit"] = Callable(self, "_on_main_story_key_chest_committed").bind(chest.global_position)
	return result


func _on_main_story_key_chest_committed(origin: Vector3) -> void:
	_spawn_main_story_key_projection(origin)
	DialogueUI.show_message("已获得主线道具：稀土钥匙", DialogueUI.SPEAKER_SYSTEM, 4.0)
	if get_main_story_controller() != null:
		_restore_main_story_extraction(BaseManager.get_active_run_checkpoint())
		_main_story_controller.on_key_claimed()


func _spawn_main_story_key_projection(origin: Vector3) -> void:
	if not ResourceLoader.exists(MAIN_STORY_SCRIPT.KEY_SCENE_PATH):
		push_warning("[TowerDescent3D] 稀土钥匙表现资源尚未就绪；永久领取已保存")
		return
	var scene := load(MAIN_STORY_SCRIPT.KEY_SCENE_PATH) as PackedScene
	var projection := scene.instantiate() as Node3D
	if projection == null:
		return
	add_child(projection)
	projection.global_position = origin + Vector3.UP * 0.65
	var tween := projection.create_tween()
	tween.tween_property(projection, "position:y", projection.position.y + 1.25, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_interval(2.0)
	tween.tween_callback(projection.queue_free)


func _new_main_story_extraction_state() -> Dictionary:
	return {
		"schema": 2,
		"stage": "call_pending",
		"key_id": MAIN_STORY_SCRIPT.KEY_RARE_EARTH,
		"run_id": _run_id,
		"map_id": get_expedition_level_id(),
		"room_id": _current_room_id,
		"local_position": _local_story_extraction_position(),
	}


func _local_story_extraction_position() -> Array:
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null or player == null:
		return []
	var sentinel := _platform_sentinel(room)
	var requested := player.global_position
	if sentinel != null and sentinel.stage == PlatformSentinelEncounter3D.Stage.WON:
		requested = sentinel.to_global(Vector3(1.1, 0.10, -1.35))
	var point := room.to_local(requested)
	return [point.x, point.y, point.z]


func _main_story_extraction_state_matches(state: Dictionary) -> bool:
	return (
		int(state.get("schema", 1)) >= 2
		and str(state.get("key_id", "")) == MAIN_STORY_SCRIPT.KEY_RARE_EARTH
		and str(state.get("run_id", "")) == _run_id
		and str(state.get("map_id", "")) == get_expedition_level_id()
	)


func start_main_story_auto_extraction(_seconds: float = MAIN_STORY_EXTRACTION_SECONDS) -> void:
	# 兼容旧调用名：不再开始倒计时，只确保领取事务留下 call_pending。
	if _main_story_run_profile() != "database" or _completed or _is_player_dead() or not _main_story_auto_extraction.is_empty() or _main_story_key_pending():
		return
	var checkpoint := BaseManager.get_active_run_checkpoint()
	var existing := checkpoint.get(MAIN_STORY_EXTRACTION_KEY, {}) as Dictionary
	if str(checkpoint.get("run_id", "")) != _run_id or not _main_story_extraction_state_matches(existing):
		return
	_main_story_auto_extraction = existing.duplicate(true)
	_main_story_auto_extraction["stage"] = "call_pending"
	_queue_runtime_autosave("main_story_key_call_pending")


func _restore_main_story_extraction(snapshot: Dictionary) -> void:
	_main_story_auto_extraction = {}
	if _main_story_run_profile() != "database" or not _snapshot_matches_runtime_map(snapshot) or str(snapshot.get("scope", "")) != "combat" or str(snapshot.get("run_id", "")) != _run_id:
		return
	var raw_state: Variant = snapshot.get(MAIN_STORY_EXTRACTION_KEY, {})
	if not raw_state is Dictionary:
		return
	var state := (raw_state as Dictionary).duplicate(true)
	# schema1 active/remaining 旧档只迁移为待通讯，不再恢复 tick。
	if int(state.get("schema", 1)) < 2 and bool(state.get("active", false)):
		if str(state.get("key_id", "")) != MAIN_STORY_SCRIPT.KEY_RARE_EARTH:
			return
		state = {
			"schema": 2, "stage": "call_pending", "key_id": MAIN_STORY_SCRIPT.KEY_RARE_EARTH,
			"run_id": _run_id, "map_id": get_expedition_level_id(),
			"room_id": str(snapshot.get("current_room_id", _current_room_id)), "local_position": [],
		}
	if not _main_story_extraction_state_matches(state) or str(state.get("stage", "")) not in ["call_pending", "beacon_ready"]:
		return
	if MainStoryProgress.key_state(BaseManager.get_main_story_snapshot(), MAIN_STORY_SCRIPT.KEY_RARE_EARTH) != MainStoryProgress.STATE_ACQUIRED:
		return
	_main_story_auto_extraction = state
	_main_story_extraction_retry = 0.0
	if str(state.get("stage", "")) == "beacon_ready":
		call_deferred("_restore_main_story_safe_beacon")


func _abort_extraction_on_death() -> void:
	_cancel_main_story_extraction()
	if get_main_story_controller() != null and NarrativeDirector.is_playing() and NarrativeDirector.active_id() in [MAIN_STORY_SCRIPT.BRIEFING_ID, MAIN_STORY_SCRIPT.BOSS_ID, MAIN_STORY_SCRIPT.KEY_RETURN_CALL_ID, MAIN_STORY_SCRIPT.DEPOSIT_ID]:
		NarrativeDirector.abort("main_story_player_dead")
	super()


func _cancel_main_story_extraction() -> void:
	if _main_story_auto_extraction.is_empty() or str(_main_story_auto_extraction.get("stage", "")) == "cancelled":
		return
	_main_story_auto_extraction["stage"] = "cancelled"
	if is_instance_valid(_main_story_safe_beacon):
		_main_story_safe_beacon.abort_extraction()
		_main_story_safe_beacon.queue_free()
		_main_story_safe_beacon = null
	if extraction_panel != null:
		extraction_panel.hide()
	_queue_runtime_autosave("main_story_extraction_cancelled")


func _tick_main_story_auto_extraction(delta: float) -> void:
	# 方式B不再有8秒自动tick；仅ready阶段低频重建安全信标。
	if _completed or _is_player_dead():
		_cancel_main_story_extraction()
		return
	if str(_main_story_auto_extraction.get("stage", "")) != "beacon_ready" or is_instance_valid(_main_story_safe_beacon):
		return
	_main_story_safe_beacon_retry = maxf(0.0, _main_story_safe_beacon_retry - delta)
	if _main_story_safe_beacon_retry <= 0.0:
		_main_story_safe_beacon_retry = 2.0
		_restore_main_story_safe_beacon()


func get_main_story_extraction_state() -> Dictionary:
	return _main_story_auto_extraction.duplicate(true)


func commit_main_story_beacon_ready() -> Dictionary:
	if _main_story_run_profile() != "database" or _main_story_auto_extraction.is_empty():
		return {"success": false, "reason": "主线安全信标待办不存在"}
	if str(_main_story_auto_extraction.get("stage", "")) != "call_pending":
		return {"success": false, "reason": "主线安全信标阶段不可提交"}
	_main_story_auto_extraction["stage"] = "beacon_ready"
	var saved := BaseManager.set_active_run_checkpoint(build_runtime_save_snapshot(), "main_story_beacon_ready")
	if not saved:
		_main_story_auto_extraction["stage"] = "call_pending"
		return {"success": false, "reason": "安全信标待办保存失败"}
	call_deferred("_restore_main_story_safe_beacon")
	return {"success": true}


func _restore_main_story_safe_beacon() -> void:
	if str(_main_story_auto_extraction.get("stage", "")) != "beacon_ready":
		return
	if is_instance_valid(_main_story_safe_beacon):
		return
	for value in get_tree().get_nodes_in_group("extraction_beacon_3d"):
		if value is ExtractionBeacon3D and is_ancestor_of(value) and (value as ExtractionBeacon3D).beacon_type == "STORY_SAFE":
			_main_story_safe_beacon = value as ExtractionBeacon3D
			return
	if not ResourceLoader.exists(MAIN_STORY_SAFE_BEACON_SCENE):
		push_warning("[TowerDescent3D] 安全信标 wrapper 尚未就绪；保留 beacon_ready 待办")
		return
	var room := _room_by_id.get(str(_main_story_auto_extraction.get("room_id", _current_room_id))) as DungeonRoom3D
	if room == null:
		return
	var scene := load(MAIN_STORY_SAFE_BEACON_SCENE) as PackedScene
	if scene == null:
		push_warning("[TowerDescent3D] 安全信标 wrapper load 失败；保留待办")
		return
	var beacon := scene.instantiate() as ExtractionBeacon3D
	if beacon == null:
		push_warning("[TowerDescent3D] 安全信标 wrapper 实例化失败；保留待办")
		return
	beacon.configure(visual_theme.accent_color, MAIN_STORY_EXTRACTION_SECONDS, "STORY_SAFE", false)
	var raw := _main_story_auto_extraction.get("local_position", []) as Array
	var original_local_position := raw.duplicate(true)
	var requested := room.to_global(Vector3(float(raw[0]), float(raw[1]), float(raw[2]))) if raw.size() >= 3 else room.global_position
	var occupied: Array[Vector3] = []
	for value in get_tree().get_nodes_in_group("extraction_beacon_3d"):
		if value is ExtractionBeacon3D and value != beacon and room.is_ancestor_of(value):
			occupied.append((value as ExtractionBeacon3D).global_position)
	for value in get_tree().get_nodes_in_group("treasure_chest_3d"):
		if value is TreasureChest3D and room.is_ancestor_of(value):
			occupied.append((value as TreasureChest3D).global_position)
	var points: Array[Vector3] = room.resolve_narrative_floor_positions([requested], occupied, 8.0)
	if points.is_empty():
		# 首领箱可能落在入口高台/坡道上（局部高度不为 0），或箱体本身占住了唯一落点。
		# 依次退回首领战场锚点、房间中心：安全信标必须能在本房落地，不能永久停在待办里重试。
		# 注意 Boss 房中心可能是深井，不能只退中心，所以首领生成点优先。
		var fallbacks: Array[Vector3] = []
		if room.has_method("boss_spawn_position_world"):
			fallbacks.append(room.call("boss_spawn_position_world") as Vector3)
		fallbacks.append(room.to_global(Vector3.ZERO))
		for fallback in fallbacks:
			points = room.resolve_narrative_floor_positions([fallback], occupied, 12.0)
			if not points.is_empty():
				push_warning("[TowerDescent3D] 安全信标请求点不可放置，已退回房间内可站立地面")
				break
	if points.is_empty():
		_main_story_auto_extraction["local_position"] = original_local_position
		push_warning("[TowerDescent3D] 安全信标没有可用真实地面落点；保留 beacon_ready 待办")
		beacon.queue_free()
		return
	var local_point := room.to_local(points[0])
	beacon.position = local_point
	_main_story_auto_extraction["local_position"] = [local_point.x, local_point.y, local_point.z]
	var frozen_save := BaseManager.set_active_run_checkpoint(build_runtime_save_snapshot(), "main_story_beacon_position_frozen")
	if not frozen_save:
		_main_story_auto_extraction["local_position"] = original_local_position
		push_warning("[TowerDescent3D] 安全信标落点冻结保存失败；释放实例并保留 ready 待重试")
		beacon.queue_free()
		return
	beacon.set_meta("asset_id", MAIN_STORY_SAFE_BEACON_ASSET_ID)
	room.add_child(beacon)
	beacon.configure_story_safe_drop(0.6)
	beacon.set_locked(false)
	beacon.extraction_started.connect(_on_extraction_started.bind(beacon))
	beacon.extraction_progress.connect(_on_extraction_progress.bind(beacon))
	beacon.extraction_cancelled.connect(_on_extraction_cancelled.bind(beacon))
	beacon.extraction_completed.connect(_on_extraction_completed.bind(beacon))
	_main_story_safe_beacon = beacon


func _refresh_main_story_extraction_hud() -> void:
	# 方式B只显示安全信标实体提示，不再显示旧自动返航倒计时面板。
	if extraction_panel != null:
		extraction_panel.hide()

func is_expedition() -> bool:
	return expedition_mode

func get_expedition_run_id() -> String:
	return expedition_run_id


## 本关的设计源 id（LevelPlanLoader 的 level_id）。
func get_expedition_level_id() -> String:
	if not expedition_plan_id.is_empty():
		return expedition_plan_id
	if not expedition_run_id.is_empty():
		return expedition_run_id
	return EXPEDITION_PLAN_KEY


## 本关的玩家可见名。取自 GameDesignConfig 的关卡清单；未登记的 run_id 回退到默认关卡名。
func get_expedition_display_name() -> String:
	return GameDesignConfig.expedition_level_display_name(expedition_run_id)


## HUD 地图区域标签（小地图正上方）的远征口径：远征关卡既没有「高塔外层」，
## 也没有楼层号，改写为「<关卡名> · 单层」。塔楼仍走父类的「高塔外层 · <层>」。
func _hud_floor_label_text() -> String:
	if is_expedition():
		return "%s · 单层" % get_expedition_display_name()
	return super()


## 远征关卡的房间标签（HUD 顶栏）。远征是单层独立关卡，不存在 100F 天台与 99F 基地，
## 因此不能沿用塔楼的「<层>F · <区>」口径，改写为「<关卡名> · <房间定位>」。
func _expedition_room_label(room: DungeonRoom3D) -> String:
	var level_name := get_expedition_display_name()
	if room.room_id == "start":
		return "%s · 入口安全屋" % level_name
	if room.room_type == "EXTRACTION":
		return "%s · 撤离点" % level_name
	var order := room.room_id.trim_prefix("room_")
	if order != room.room_id and not order.is_empty():
		return "%s · %s号房 · %s" % [level_name, order, _room_display_name(room.room_type)]
	return "%s · 探索区 · %s" % [level_name, _room_display_name(room.room_type)]


## 续局路由：run_id → 场景路径。由 GameDesignConfig 的远征关卡清单派生 ——
## 新增关卡只登记清单即可，这里不再各写一份路径（漏一处就是「续局进错关」）。
func _runtime_map_scene_by_run_id() -> Dictionary:
	var result: Dictionary = {}
	for level_id in GameDesignConfig.expedition_level_ids():
		var run_id := GameDesignConfig.expedition_run_id(level_id)
		var scene := GameDesignConfig.expedition_level_scene(level_id)
		if not run_id.is_empty() and not scene.is_empty():
			result[run_id] = scene
	return result


# 运行时存档隔离 ID：远征关卡返回自身 expedition_run_id，塔楼/未设置时为空（兼容旧档）。
func get_runtime_map_id() -> String:
	return expedition_run_id

# 远征关卡是单层关卡：已规划层索引固定为 [EXPEDITION_LAYER_INDEX]。
func get_expedition_planned_floor_numbers() -> Array[int]:
	var layers: Array[int] = []
	for floor_index_value in _floor_plan_snapshots.keys():
		layers.append(int(floor_index_value))
	layers.sort()
	return layers

# 远征关卡唯一层索引。
func get_expedition_layer_index() -> int:
	return EXPEDITION_LAYER_INDEX

# 远征关卡的房间 ID 清单（入口 → 01…05 → 撤离房），供验收核对拓扑完整性。
func get_expedition_room_ids() -> Array[String]:
	var ids: Array[String] = []
	for value in _records_order_for_expedition():
		ids.append(str(value))
	return ids


func _records_order_for_expedition() -> Array:
	var plan := _floor_plan_snapshots.get(EXPEDITION_LAYER_INDEX, {}) as Dictionary
	var ids: Array = []
	for room_value in plan.get("rooms", []):
		ids.append(str((room_value as Dictionary).get("id", "")))
	return ids


# 首个安全房（15×15 入口大厅）的世界尺寸；用于验收安全房尺寸不变。
func get_first_safe_room_dimensions() -> Vector2:
	var entry_id := "start" if is_expedition() else "floor_01_entry"
	var entry_room := _room_by_id.get(entry_id) as DungeonRoom3D
	if entry_room != null and entry_room.has_method("get_dimensions"):
		return entry_room.get_dimensions()
	return Vector2.ZERO

# 远征关卡是否已装配可用的撤离信标（STANDARD，非锁定）。
func has_expedition_extraction() -> bool:
	return _conditional_extractions.has("STANDARD") and _extraction != null


## 冷启动/重进主场景时，根据行动检查点回到其所属的独立副本。
## 空 map id 属于旧塔楼，不需要转场；未知 map id 留在主场景，避免坏档循环跳转。
func get_runtime_resume_scene_path(snapshot: Dictionary) -> String:
	if not RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(snapshot):
		return ""
	if not _is_combat_runtime_snapshot(snapshot):
		return ""
	return str(_runtime_map_scene_by_run_id().get(str(snapshot.get("runtime_map_id", "")), ""))


var _expedition_entry_source := ExpeditionEntryContext.BASE
var _floor97_departing := false
var _returning_to_tower03 := false
var _expedition_entry_ceremony_prepared := false
var _expedition_entry_ceremony_notified := false
var _expedition_display_floor_number := -1
var _expedition_display_floor_transitioning := false
var gameplay_controllers_enabled := true
var _expedition02_floor3_gameplay
var _expedition02_lower_gameplay


func _ready() -> void:
	var office_route := _office_north_route()
	if office_route != null:
		office_route.set_route_active(false)
	# super 与楼层预热均可能生成 Boss；先提供控制器，但装配结束前不轮询剧情。
	_ensure_main_story_controller()
	process_physics_priority = 100
	_begin_expedition_loading_if_active()
	if is_expedition():
		# 远征退出/结算返回同一塔楼主场景，由入口来源选择基地或塔3天台。
		# 刻意在代码里钉死、不靠各关卡场景文件自己写：BaseWorld3D 是历史「兼容基地」，
		# 不是玩家出发的地方；新增关卡漏写一处就会把玩家退回那个旧场景。
		return_scene_path = GameDesignConfig.MAIN_SCENE
	_entry_context = GameEntryFlow.consume_main_scene_entry()
	var entry_checkpoint := BaseManager.get_active_run_checkpoint() if BaseManager != null else {}
	var entry_reason := str(_entry_context.get("reason", ""))
	# 全局池独立于战局场景。主动退出、战败和成功撤离都在返航落点收尾。
	if not is_expedition() and entry_reason in [
		GameEntryFlow.REASON_ABORT_RETURN_99F,
		GameEntryFlow.REASON_DEATH_RETURN_99F,
		GameEntryFlow.REASON_SUCCESSFUL_RETURN_99F,
	]:
		_clear_active_vfx_for_scene_exit()
	if is_expedition():
		_expedition_entry_source = ExpeditionEntryContext.normalize(str(entry_checkpoint.get(ExpeditionEntryContext.SOURCE_KEY, "")))
	else:
		_returning_to_tower03 = str(_entry_context.get("spawn_target", "")) == GameEntryFlow.SPAWN_TOWER03_ROOFTOP or (
			str(_entry_context.get("spawn_target", "")) != GameEntryFlow.SPAWN_BASE_99F
			and str(entry_checkpoint.get(ExpeditionEntryContext.RETURN_KEY, "")) == ExpeditionEntryContext.TOWER03
		)
	if not test_mode and not is_expedition() and BaseManager != null:
		var checkpoint := entry_checkpoint
		var explicit_base_return := (
			str(_entry_context.get("reason", "")) == GameEntryFlow.REASON_ABORT_RETURN_99F
			and str(_entry_context.get("spawn_target", "")) in [GameEntryFlow.SPAWN_BASE_99F, GameEntryFlow.SPAWN_TOWER03_ROOFTOP]
		)
		# 失败场景返回不结算旧行动；只交接检查点的玩家所有权，不能再次跳回坏关卡。
		if (
			explicit_base_return
			and BaseManager.get_pending_insurance_slots().is_empty()
			and _is_combat_runtime_snapshot(checkpoint)
			and not get_runtime_resume_scene_path(checkpoint).is_empty()
		):
			_runtime_departure_carry_snapshot = checkpoint
		var resume_scene_path := "" if explicit_base_return else get_runtime_resume_scene_path(checkpoint)
		if not resume_scene_path.is_empty():
			# 主场景本身不是该行动的运行时提供者；此处必须在 super() 前转场，
			# 防止它初始化后覆盖独立副本的检查点。
			# 续档目的地继承本次上线的开始页意图，不改变存档恢复与出生规则。
			var request_id := GameEntryFlow.request_runtime_restore_entry(_entry_context)
			call_deferred("_resume_expedition_runtime_scene", resume_scene_path, request_id)
			return
	var base_art := get_node_or_null("Blocks/Base/Art") as Node3D
	if base_art != null:
		if is_expedition():
			_remove_tower_base_art(base_art)
		else:
			base_art.visible = false
	# r5：新档开场的第一帧之前就得有黑幕。
	# 启动页切场景时旧场景立刻释放，而本场景 `_ready` 后面还有 `await`，
	# 等到剧情控制器 `setup()` 再建幕就晚了一帧 —— 那一帧露出来的正是
	# 「logo 之后闪一下场景再进 CG」。所以这里在第一个可能的 await 之前建好。
	if _should_open_new_game_in_master_office():
		_raise_opening_veil()
	if _expedition_loading_active:
		await get_tree().process_frame
	await super._ready()
	if _expedition_bootstrap_failed:
		_fail_expedition_bootstrap(
			_expedition_bootstrap_failure_reason
			if not _expedition_bootstrap_failure_reason.is_empty()
			else "远征规划无效，拒绝启动"
		)
		return
	_report_expedition_loading(0.75, "远征资源与规划已完成")
	# Only decide once, before entering the base can change tutorial/checkpoint state.
	var new_game_opening := _should_open_new_game_in_master_office()
	# 远征关卡没有 99F 到达门负责提交整层；进入场景时必须一次性提交唯一层，
	# 否则玩家虽然出生在安全房门口，前门后方却只有尚未实例化的目标房。
	if is_expedition():
		_ensure_expedition_block()
		var committed: bool
		if _expedition_loading_active:
			committed = await _commit_floor_bundle_for_loading(EXPEDITION_LAYER_INDEX, "expedition_bootstrap")
		else:
			committed = _commit_floor_bundle(EXPEDITION_LAYER_INDEX, "expedition_bootstrap")
		if not committed:
			_fail_expedition_bootstrap("远征楼层提交失败，拒绝启动")
			return
	_organize_existing_rooms_by_block()
	_ensure_floor_generated(
		EXPEDITION_LAYER_INDEX if is_expedition() else 0,
		"expedition_bootstrap" if is_expedition() else "rooftop_bootstrap"
	)
	if _expedition_loading_active:
		await _build_floor_stages_for_loading()
	else:
		_build_floor_stages()
	_report_expedition_loading(0.88, "远征房间与碰撞装配已完成")
	# 首帧即使用本关基础机位；后续墙/楼板探针与姿态合成读取同一组Y/Z。
	if not _uses_expedition_camera_profiles():
		_update_camera_profile(0.0)
		_camera_trailing_current_m = _camera_profile_trailing_current_m
		_camera_trailing_target_m = _camera_profile_trailing_current_m
	_apply_indoor_camera_pose()
	player.camera.fov = CAMERA_FOV_DEG
	_install_player_occlusion_silhouette()
	_install_facilities()
	_install_base_npc()
	_setup_main_story_host()
	_install_simple_transit_door_components()
	_install_elevator_facility()
	_install_tower_hud()
	_install_world_time_hud()
	_install_atmosphere()
	_install_hospital_whitebox_lighting()
	_ensure_expedition02_gameplay()
	# The authored cloud prefab owns all visual geometry and motion. It only receives world bounds.
	var outdoor_clouds := get_node_or_null("OutdoorClouds") as VfxCloudSea3D
	if outdoor_clouds != null:
		outdoor_clouds.configure(Color.WHITE, 1.0, {
			"world_root": self,
			"city_layout": _atmosphere.call("get_city_layout"),
			"main_tower_rect": TowerFloorStage3D.TOWER_SHELL_WORLD_RECT,
			"floor_99_y": -FLOOR_HEIGHT,
			"enabled": not is_expedition(),
		})
		# 开场提交和普通到达的顺序不同；用同一个已装配场景重新提供避让范围。
		_register_office_cloud_keepouts()
	# 自动化/编辑器验证固定从楼顶开始，避免读取或改写开发者的真实存档。
	var starts_on_rooftop := _should_start_on_rooftop_for_entry()
	if is_expedition():
		# 远征关卡玩家出生在入口 15×15 安全房内，不含天台/基地。
		var entry_room := _room_by_id.get("start") as DungeonRoom3D
		if entry_room != null:
			player.global_position = (
				entry_room.global_position + _expedition_entry_spawn_offset(entry_room)
			)
			player.velocity = Vector3.ZERO
			_current_room_id = ""
			_on_room_entered(entry_room)
			if not _expedition_loading_active:
				_refresh_flow_view_mask(true)
	else:
		if _returning_to_tower03:
			player.global_position = ExpeditionEntryContext.TOWER03_SPAWN
			player.velocity = Vector3.ZERO
			_current_room_id = "start"
			starts_on_rooftop = true
		elif new_game_opening and _place_player_at_new_game_opening():
			starts_on_rooftop = false
		elif new_game_opening:
			# 开场落位失败（美术层缺椅子/落脚点）：P1 永远不会起播，黑幕必须撤掉。
			_drop_opening_veil()
			starts_on_rooftop = false
		elif starts_on_rooftop:
			player.global_position = ROOFTOP_LOGOUT_SPAWN
		else:
			var facility_room := _room_by_id.get("facility") as DungeonRoom3D
			if facility_room != null:
				player.global_position = FACILITY_LOGOUT_SPAWN
				player.velocity = Vector3.ZERO
				_current_room_id = ""
				_on_room_entered(facility_room)
	if is_expedition():
		title_label.text = "弹壳风暴2 · %s" % get_expedition_display_name()
		seed_label.text = "关卡种子 %d" % run_seed
		status_label.text = "远征情报已同步。" + _expedition_entry_objective()
	else:
		title_label.text = "弹壳风暴2 · 向下爬楼行动"
		seed_label.text = "塔楼种子 %d" % run_seed
		if is_new_game_opening_run():
			status_label.text = "你在基地二楼醒来。东门外是楼梯，往下是 98F 办公区。"
		else:
			status_label.text = (
				"风还在吹。沿西侧楼梯下去，寻找塔内的落脚点。"
				if starts_on_rooftop
				else "欢迎归航。先恢复状态、整理装备，再开始下一次下潜。"
			)
	_update_floor_visibility_state()
	_refresh_physical_location_authority(true)
	_update_base_fog_transition(0.0, true)
	_refresh_tower_hud()
	_refresh_facility_runtime()
	_install_main_entry_screen()
	# 救援演出排在装配末尾：它会把玩家按回归航点并锁输入，必须等出生点/房间事务
	# 都已经落定，否则会被后面的 `_on_room_entered` 之类的复位顶掉。
	_install_base_rescue()
	_startup_world_ready = true
	_defer_gameplay_started()
	_announce_floor_arrival(_current_floor_number())
	var first_entry := _room_by_id.get("floor_01_entry") as DungeonRoom3D
	if first_entry != null and not first_entry.player_entered.is_connected(_on_initial_loop_entry_physically_entered):
		first_entry.player_entered.connect(_on_initial_loop_entry_physically_entered)
	if _expedition_loading_active:
		_freeze_expedition_loading_subtree(self)
		_lock_expedition_loading_player()
		# 分帧期间父类的 deferred 可能先到；完成装配后再执行持久化与就绪交接。
		set_meta("loading_bootstrap_pending", false)
		if _loading_persistence_waiting:
			_loading_persistence_waiting = false
			call_deferred("_activate_runtime_persistence")


func _complete_expedition_loading(failed: bool, status: String) -> void:
	if not _expedition_loading_active or _expedition_loading_completed:
		return
	# 装配收尾：边状态与门扇状态在这里统一落到"与几何一致"。
	#
	# 放在这里（而不是 `_prepare_floor_bundle` 声明时）是因为 `_open_edges` 会被
	# 后续的边注册整体重建，任何"顺手设一次"都会被冲掉 —— 实测 26 条边全部回到关闭。
	# 这里是装配流程最后一个必经点，`loading_scene_ready` 之前。
	if is_expedition():
		_apply_open_passage_edge_states(
			_floor_plan_snapshots.get(EXPEDITION_LAYER_INDEX, {}) as Dictionary
		)
		if _flow_rules_active:
			_open_all_flow_doors()
		# 已就位的共享门和完整房间包络才能给出最终幕墙。
		if not failed:
			_refresh_flow_view_mask(true)
		minimap.configure(_records, _open_edges)
	super(failed, status)


func release_loading_scene() -> void:
	super()
	# Loading 期间装配段跳过玩法控制器；读取页放行后再按真实层号安装。
	_ensure_expedition02_gameplay()


## 最近一次装配失败的真因（`_mark_expedition_bootstrap_failed` 写入）。
## 过去 `_ready` 里发现失败只报固定串「远征规划无效，拒绝启动」，真因只进输出面板 ——
## 实机截图看不出是缺资源、规划校验还是楼层提交，排查要回头翻日志。落一份给 UI 用。
var _expedition_bootstrap_failure_reason := ""


func _mark_expedition_bootstrap_failed(reason: String) -> void:
	if _expedition_bootstrap_failed:
		return
	_expedition_bootstrap_failed = true
	_expedition_bootstrap_failure_reason = reason
	push_warning("[TowerDescent3D] 远征启动失败: %s" % reason)


func _fail_expedition_bootstrap(reason: String) -> void:
	_expedition_bootstrap_failed = true
	if player != null and is_instance_valid(player):
		player.velocity = Vector3.ZERO
		player.set_input_locked(true)
		player.set_combat_enabled(false)
		player.process_mode = Node.PROCESS_MODE_DISABLED
	process_mode = Node.PROCESS_MODE_DISABLED
	if title_label != null:
		title_label.text = "弹壳风暴2 · 远征启动失败"
		_show_expedition_failure_label(title_label)
	if status_label != null:
		status_label.text = "远征启动失败：%s。请通过暂停界面退出当前场景。" % reason
		_show_expedition_failure_label(status_label)
	_complete_expedition_loading(true, "远征启动失败：%s" % reason)


func _show_expedition_failure_label(label: Label) -> void:
	# 常规 HUD 会隐藏外壳；失败态只恢复这条祖先链，不改变正常战局的显示策略。
	var ancestor: Node = label
	while ancestor != null and ancestor != self:
		if ancestor is CanvasItem:
			(ancestor as CanvasItem).show()
		ancestor = ancestor.get_parent()


func _on_loading_resource_failed(path: String) -> void:
	_mark_expedition_bootstrap_failed("地图装配资源不可用：%s" % path)


func _activate_runtime_persistence() -> void:
	if bool(get_meta("loading_bootstrap_pending", false)):
		_loading_persistence_waiting = true
		return
	if _expedition_bootstrap_failed:
		return
	if is_new_game_opening_run() and not test_mode and not BaseManager.has_narrative_completed(MAIN_STORY_SCRIPT.INTRO_ID):
		# Loading can finish before P1; the initial gameplay checkpoint must not consume the intro.
		_finish_loading_after_persistence("基地场景已就绪")
		return
	# 续局（塔楼 98F 以下）也是正式行动，备弹必须保持打剩多少就多少。
	var resuming_combat_run := not _runtime_restore_snapshot.is_empty()
	# 天台不补给：在死亡保险可能接管旧检查点前，先交接它已有的技能余量。
	if not test_mode and not resuming_combat_run and BaseManager != null:
		_restore_rooftop_special_skill(BaseManager.get_active_run_checkpoint())
	_restore_and_register_runtime_persistence()
	# 2026-12-03：回到 99F 主基地 = 唯一补满备弹的时机（逐把枪按 6 匣上限补）。
	# 远征关卡不补；续局不补；局内任何其它时刻也不补。
	if not is_expedition() and not resuming_combat_run:
		refill_all_weapon_reserves_at_base()
	# 续局主页可能停留很久；等实际交回控制权再开，不在主页消耗电量。
	if not is_instance_valid(_main_entry_screen):
		_apply_expedition_entry_flashlight()
	_finish_loading_after_persistence("远征地图已就绪" if is_expedition() else "基地场景已就绪")


func _restore_rooftop_special_skill(checkpoint: Dictionary) -> void:
	if not checkpoint.has("special_items") or not RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(checkpoint):
		return
	var remote_departure := is_expedition() and _expedition_entry_source in [ExpeditionEntryContext.TOWER03, ExpeditionEntryContext.FLOOR97] and _is_mission_operations_departure_carry_snapshot(checkpoint)
	var rooftop_return := not is_expedition() and _returning_to_tower03 and str(checkpoint.get(ExpeditionEntryContext.RETURN_KEY, "")) == ExpeditionEntryContext.TOWER03
	if remote_departure or rooftop_return:
		var state: Variant = checkpoint["special_items"]
		# The old r7 equipment format only belongs to a true r7 action resume.
		if state is Dictionary and str(state.get("schema", "")) == SpecialItemController3D.RUN_SCHEMA:
			player.get_special_item_controller().restore_state(state)


func _apply_expedition_entry_flashlight() -> void:
	if not is_expedition() or not is_instance_valid(player):
		return
	var flashlight := player.get_node_or_null("PlayerFlashlight3D") as PlayerFlashlight3D
	# 只请求开灯；零电不补、不发拒绝提示。
	if flashlight != null and not flashlight.is_depleted():
		flashlight.set_light_enabled(true)
		_update_battery_hud()


func _sync_player_input_lock() -> void:
	if _expedition_bootstrap_failed:
		if player != null and is_instance_valid(player):
			player.set_input_locked(true)
		return
	super()


func _resume_expedition_runtime_scene(scene_path: String, request_id: int) -> void:
	var error := get_tree().change_scene_to_file(scene_path)
	if error == OK:
		return
	if request_id > 0:
		GameEntryFlow.cancel_request(request_id)
	push_error("[TowerDescent3D] 独立副本续局场景切换失败: %s" % error_string(error))


func _block(block_name: String) -> Node3D:
	var block := get_node_or_null("Blocks/%s" % block_name) as Node3D
	if block != null:
		return block
	push_error("缺少关卡区块 Blocks/%s" % block_name)
	return $GeneratedRooms as Node3D


## 远征关卡区块由场景声明（`scenes/ExpeditionLevel01_3D.tscn` 在 Blocks 根下挂
## `Blocks/Expedition`，且不挂任何塔楼容器）。这里再做一次运行时兜底，
## 保证任何以 expedition_mode 开启的场景都能落进正式区块。
func _ensure_expedition_block() -> Node3D:
	var blocks := get_node_or_null("Blocks") as Node3D
	if blocks == null:
		push_error("[TowerDescent3D] 缺少 Blocks 根节点，远征关卡无法归属区块")
		return _block("Battle")
	var existing := blocks.get_node_or_null("Expedition") as Node3D
	if existing != null:
		return existing
	var created := Node3D.new()
	created.name = "Expedition"
	blocks.add_child(created)
	created.set_meta("block_id", "expedition")
	created.set_meta("display_name", get_expedition_display_name())
	created.set_meta("runtime_owner", "TowerDescent3D")
	return created


## 远征关卡是独立单层场景，只保留基础玩法逻辑与关卡本身：99F 基地美术
## （卷帘主门、补给机、工作台、工坊等约 1200 个节点）不属于本关卡。
## 仅置 visible=false 不会移除碰撞体，会在关卡地面上留下「看不见却撞得到」的
## 空气墙（实测：入口安全房北侧 6.3m、走廊中点 23.1m 均有隐形阻挡），
## 因此这里把整棵子树从场景树上摘除并释放。
##
## ⚠️ 2026-09-19 起远征场景已不继承塔楼场景，`Blocks/Base/Art` 根本不存在，
## 正常情况下 `_ready()` 的 `get_node_or_null` 即为 null、本函数不会被调用。
## 保留它纯粹是「万一又有人把基地美术挂回远征场景」的兜底——干净场景的第一道
## 保证是场景结构（见 `verify_expedition_level01_flow._verify_clean_scene`），不是这里。
func _remove_tower_base_art(base_art: Node3D) -> void:
	var art_parent := base_art.get_parent()
	if art_parent != null:
		art_parent.remove_child(base_art)
		# 区块上声明的 99F 美术资产在远征中已不存在，同步清空，避免台账/审计
		# 从远征场景里读出「有基地美术」的假信息。
		if str(art_parent.name) == "Base":
			art_parent.set_meta("asset_ids", [] as Array[String])
			art_parent.set_meta("source_blends", [] as Array[String])
	base_art.queue_free()


## 走廊必须落在关卡自己的区块里：塔楼用 Blocks/Battle，远征用 Blocks/Expedition。
func _connector_block() -> Node3D:
	return _block("Expedition") if is_expedition() else _block("Battle")


## 远征关卡的内容外框：7 个房间的实际包围盒外扩一格（5m）并对齐到 5m 网格，
## 使 _world_rect_to_grid 保持整数映射。返回空 Rect2 表示回退舞台默认网格。
func _expedition_content_world_rect() -> Rect2:
	var margin := TOWER_GEOMETRY.GRID_UNIT_M
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	var found := false
	for room_id_value in _floor_room_ids.get(EXPEDITION_LAYER_INDEX, []):
		var room := _room_by_id.get(str(room_id_value)) as DungeonRoom3D
		if room == null:
			continue
		var dimensions := room.get_dimensions()
		var center := room.position
		minimum.x = minf(minimum.x, center.x - dimensions.x * 0.5)
		minimum.y = minf(minimum.y, center.z - dimensions.y * 0.5)
		maximum.x = maxf(maximum.x, center.x + dimensions.x * 0.5)
		maximum.y = maxf(maximum.y, center.z + dimensions.y * 0.5)
		found = true
	if not found:
		return Rect2()
	minimum -= Vector2(margin, margin)
	maximum += Vector2(margin, margin)
	var snapped_min := Vector2(
		floorf(minimum.x / margin) * margin, floorf(minimum.y / margin) * margin
	)
	var snapped_max := Vector2(
		ceilf(maximum.x / margin) * margin, ceilf(maximum.y / margin) * margin
	)
	return Rect2(snapped_min, snapped_max - snapped_min)


func _room_block_for_floor(floor_index: int) -> Node3D:
	if is_expedition():
		return _block("Expedition")
	if floor_index == 0:
		return _block("Rooftop")
	if floor_index == 1:
		return _block("Base")
	return _block("Battle")


func _block_id_for_floor(floor_index: int) -> String:
	if is_expedition():
		return "expedition"
	if floor_index == 0:
		return "rooftop"
	if floor_index == 1:
		return "base"
	return "battle"


func _organize_existing_rooms_by_block() -> void:
	# Dungeon3D 的基础生成器在 super() 内先把首批房间放入兼容容器；
	# 塔楼/远征关卡在继续生成楼层前统一迁入区块树并锁定稳定短名。
	for room_id_value in _room_by_id.keys():
		var room_id := str(room_id_value)
		var room := _room_by_id.get(room_id) as DungeonRoom3D
		if room == null or room.external_geometry:
			continue
		var floor_index := int(_room_floor_index.get(room_id, 0))
		var target := _room_block_for_floor(floor_index)
		if room.get_parent() != target:
			room.reparent(target, true)
		room.name = room_id
		room.set_meta("floor_number", 100 - floor_index)
		room.set_meta("block_id", _block_id_for_floor(floor_index))


## 远征关卡出生点（房间局部偏移；房间原点 = 规划中心，Y = 该层楼面）。
##
## `expedition_01`（2026-10-13 业主指定）与 `expedition_03`（2026-11-03 业主指定）
## 都**落在房间正中**（四块地砖交汇处）。
## 旧口径是「朝前门方向偏 4 m」，玩家一睁眼就贴在通往 01 号房的门洞上（距门 3.5 m），
## 业主已明确改为正中。实测该点地面承重正常、无实体阻挡（0 命中）。
##
## 03 与 01 同口径的**另一半原因**：正中原本正好摆着那五件固定易碎陈设
## （`DungeonRoom3D.INTERACTIVE_CLUTTER_PLACEMENTS`，落点 |x| ≤ 1.8 / |z| ≤ 1.9），
## 现已随 `furnishing.fixed_lobby_clutter_enabled=false` 一并拿掉 ——
## 两件事占的是同一处空间，只改一件会让玩家落地时和罐子重叠。
##
## 其余远征关卡（现仅关02）沿用旧口径「朝前门方向偏 4 m」—— 这是**默认分支**，
## 新关卡不写代码即得到旧行为（业主未裁定其安全房构图，勿擅动）。
func _expedition_entry_spawn_offset(entry_room: DungeonRoom3D) -> Vector3:
	var front := ""
	for side_value in entry_room.door_targets.keys():
		if not str(entry_room.door_targets[side_value]).is_empty():
			front = str(side_value)
			break
	if _uses_database_layout() or get_expedition_level_id() == "expedition_03":
		return Vector3(0.0, 0.05, 0.0)
	# 其它远征关卡（现仅关02）沿用旧口径：朝前门方向偏 4 m。
	return {
		"north": Vector3(0.0, 0.05, -4.0),
		"south": Vector3(0.0, 0.05, 4.0),
		"east": Vector3(4.0, 0.05, 0.0),
		"west": Vector3(-4.0, 0.05, 0.0),
	}.get(front, Vector3(0.0, 0.05, 0.0)) as Vector3


## 安全房 v007 单一方位需要恰好两扇互相垂直的门（原生 {south,east} 的某个旋转）。
## 入口前门由规划给出，抵达侧封闭门必须取它的垂直侧，否则整房旋转会退回旧拼装外观。
func _perpendicular_side(side: String) -> String:
	return {"north": "east", "east": "south", "south": "west", "west": "north"}.get(side, "east")


func _accepts_pending_insurance_return_at_spawn() -> bool:
	# 死亡的正式返城场景就是99F塔楼基地；保险物应回到原金色保险格，
	# 而不是进入只有独立BaseMenu才能看见的撤离战利品面板。
	return true


func get_entry_context_snapshot() -> Dictionary:
	return _entry_context.duplicate(true)


func get_expedition_entry_source() -> String:
	return _expedition_entry_source


func _should_start_on_rooftop_for_entry() -> bool:
	if _returning_to_tower03:
		return true
	# 死亡结算已明确承诺返回99F，不得再被新手出生条件改送天台。
	if str(_entry_context.get("spawn_target", "")) == GameEntryFlow.SPAWN_BASE_99F:
		return false
	if not test_mode and BaseManager != null:
		var last_base_snapshot := BaseManager.get_active_run_checkpoint()
		if RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(last_base_snapshot):
			# 没有可续局行动时，基地快照只决定固定出生点，不恢复旧坐标。
			if str(last_base_snapshot.get("scope", "")) == "base":
				# 独立图与旧塔楼存档按 runtime_map_id 隔离，互不续对方的局。
				if not _snapshot_matches_runtime_map(last_base_snapshot):
					return test_mode or BaseManager.should_start_on_rooftop()
				# 非战局快照只恢复世界/携带物，玩家固定回 99F；教程是否完成
				# 不得把已经开过场的新档重新送去天台或 98F。
				return false
	return test_mode or BaseManager == null or BaseManager.should_start_on_rooftop()


## 新档或复位从 99F 阁楼开始；旧函数名保留供入口回归用例查询。
## 必须在进入任何房间前检查；落点、主页和剧情随后只读取已作出的入口决定。
func _should_open_new_game_in_master_office() -> bool:
	if _returning_to_tower03:
		return false
	if is_expedition():
		return false
	# 死亡返城 / 撤离返航显式声明落 99F 基地，绝不改送 98F。
	if str(_entry_context.get("spawn_target", "")) == GameEntryFlow.SPAWN_BASE_99F:
		return false
	# 验收钩子：把真机才走的分支搬到 headless 下（见 force_new_game_opening_for_test）。
	if force_new_game_opening_for_test:
		return true
	# test_mode 的既有契约 = 固定从天台开始；这里必须先挡掉，否则既有探针出生点全变。
	if test_mode:
		return false
	if BaseManager == null:
		return false
	if not BaseManager.should_start_on_rooftop():
		return false
	return not RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(
		BaseManager.get_active_run_checkpoint()
	)


## r5：主场景第一帧之前的开场黑幕。
##
## 只在新档开场分支创建；旧档、远征、测试、死亡返城都不建 —— 他们的第一帧
## 本来就该直接看到场景。所有权随后交给剧情控制器的 `adopt_opening_veil()`，
## 由 P1 时间轴淡出并释放。组件是 `ScreenVeil`（与剧情侧同一个类型），
## 不自己拼 CanvasLayer + ColorRect、也不靠节点名跨节点查找。
func _raise_opening_veil() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		return
	if is_instance_valid(_opening_veil):
		return
	_opening_veil = ScreenVeil.raise(self)


## 黑幕永远等不到 P1 时的兜底。玩家绝不能被留在全黑画面上。
func _drop_opening_veil() -> void:
	if not is_instance_valid(_opening_veil):
		return
	_opening_veil.queue_free()
	_opening_veil = null
	if is_instance_valid(_main_story_controller) and _main_story_controller.has_method("drop_opening_veil"):
		_main_story_controller.call("drop_opening_veil")


## The opening's encounter visuals use the same formal resource/first-draw pipeline as expedition.
func _narrative_frontier_resource_plan() -> Dictionary:
	var routes := {}
	for kind in NARRATIVE_FRONTIER_KINDS:
		_add_enemy_and_recruits_resource_routes(routes, {}, kind)
	return routes


func startup_prewarm_progress() -> float:
	return _startup_prewarm_progress


func prepare_startup_assets() -> void:
	if not is_new_game_opening_run() or test_mode or not is_instance_valid(_main_story_controller):
		_startup_prewarm_progress = 1.0
		return
	while is_startup_gameplay_held():
		var movie_progress := _main_story_controller.opening_movie_preload_progress()
		_startup_prewarm_progress = movie_progress * 0.25
		if movie_progress >= 1.0:
			break
		await get_tree().process_frame
	if not is_startup_gameplay_held():
		return
	var routes := _narrative_frontier_resource_plan()
	var entries: Array[Dictionary] = []
	for path: String in routes:
		var scene := await _load_narrative_frontier_resource(path)
		if not is_startup_gameplay_held():
			return
		entries.append({"path": path, "kinds": routes[path], "state": "loaded" if scene != null else "failed"})
		_startup_prewarm_progress = 0.25 + 0.35 * float(entries.size()) / float(routes.size())
	var view_size := Vector2i(320, 180)
	var normal := await EnemyWarmup.warm_normal_first_draw(self, view_size, EnemyWarmup.normal_first_draw_plan(routes), _narrative_frontier_resources)
	_startup_prewarm_progress = 0.80
	if not is_startup_gameplay_held():
		return
	var crt := await EnemyWarmup.warm_crt_first_draw(self, view_size, {"entries": entries}, _narrative_frontier_resources)
	for report: Dictionary in [normal, crt]:
		if report["applicable"] and not report["completed"]:
			push_warning("[TowerDescent3D] 开场怪物首绘未全部完成，保留首用路径：%s %s" % [report["reason"], report["failures"]])
	_narrative_cast_prewarm_started = true
	_startup_prewarm_progress = 1.0


func _load_narrative_frontier_resource(path: String) -> PackedScene:
	var scene := ResourceLoader.get_cached_ref(path) as PackedScene
	if scene == null:
		scene = await _load_bootstrap_resource(path, "PackedScene", false) as PackedScene
	if scene == null:
		push_warning("[TowerDescent3D] 开场预热资源未就绪：%s" % path)
	elif not _narrative_frontier_resources.has(scene):
		_narrative_frontier_resources.append(scene)
	return scene


## Compatibility for tower entries that bypass the cold-start page (no render work at the door).
func prewarm_narrative_frontier() -> void:
	if _narrative_cast_prewarm_started or test_mode or DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		return
	_narrative_cast_prewarm_started = true
	for path: String in _narrative_frontier_resource_plan():
		await _load_narrative_frontier_resource(path)


## 先放到正式阁楼落脚点；P1 的第一拍通过同一个控制器完成碰撞安全的落座。
func _place_player_at_new_game_opening() -> bool:
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if facility == null or not is_instance_valid(_main_story_controller):
		# 开场本身演不出来 ⇒ 黑幕不能再留着，否则玩家进场即全黑。
		_drop_opening_veil()
		return false
	set_meta("new_game_opening_run", true)
	var point: Variant = _new_game_opening_seat_point()
	if not (point is Vector3):
		# 美术层缺椅子/落脚点时 P1 不会起播，同样撤幕。
		_drop_opening_veil()
	player.global_position = point as Vector3 if point is Vector3 else FACILITY_LOGOUT_SPAWN
	player.velocity = Vector3.ZERO
	_current_room_id = ""
	_on_room_entered(facility)
	_clear_new_game_opening_loadout()
	_main_story_controller.preload_opening_movie()
	return true


func _new_game_opening_seat_point() -> Variant:
	return _main_story_controller.get_opening_spawn_point() if is_instance_valid(_main_story_controller) else null


## 新开场没有完成前不消费首次进场资格，也不提交会把下一次出生送回楼下的检查点。
func complete_new_game_opening() -> void:
	if test_mode or not is_new_game_opening_run() or not BaseManager.has_narrative_completed(MAIN_STORY_SCRIPT.INTRO_ID):
		return
	BaseManager.mark_tutorial_completed()
	if not _runtime_persistence_active:
		_activate_runtime_persistence()
	# Cold startup has already finished its visual warmup; do not start it during gameplay.


## 本次进场是否走了「全新档开场」分支。开场剧情（`nar_main_000_mask_wake`）只在
## 这里为真时才播 —— 旧档也会发 `gameplay_started`，挂在那上面会给老玩家重播开场。
func is_new_game_opening_run() -> bool:
	return bool(get_meta("new_game_opening_run", false))


## 开场表现层拿玩家引用的唯一入口（`MainStoryPrologue3D` 用）。
func get_narrative_player() -> Node3D:
	return player


## 开场表现层用的具名锚点。目前只有基地迎宾位，其余锚点由美术层自己的
## `玩法锚点_只移动不删除` 容器持有，见 `assets/art/environments/tower_zones/base/runtime/zone_base.tscn`。
func get_main_story_anchor(anchor_id: String) -> Variant:
	if _facility_art_layout == null:
		return null
	var anchor_root := _facility_art_layout.get_node_or_null("玩法锚点_只移动不删除") as Node3D
	if anchor_root == null:
		return null
	match anchor_id:
		"base_npc_standby":
			var standby := anchor_root.get_node_or_null(BASE_NPC_ANCHOR_STANDBY) as Node3D
			return standby.global_position if standby != null else null
		"base_npc_start":
			var start := anchor_root.get_node_or_null(BASE_NPC_ANCHOR_START) as Node3D
			return start.global_position if start != null else null
	return null


## 新游戏开场的武装口径（2026-09-23 起）：**只收回玩家身上的枪**。
##
## 地上的那把枪**不再由代码生成** —— 改由剧本 `nar_tower_opening_01_wake` 的
## `scene.spawn_item` 刷出来（业主：「开场场地的枪要做在剧情里头，刷一把枪出来，
## 剧情编辑器需要能控制这个」）。于是"刷什么枪、刷在哪、什么时候刷、要不要散布"
## 全在剧情里可控，代码只剩「开局身上没枪」这一条。
##
## 为什么仍是「收回」而不是改 `Player3D.start_with_weapon` 的默认值：
## 那条 export 同时服务天台出生 / 死亡返城 / 撤离返航等路径，那些路径仍然要白送枪；
## 而且 `Player3D._ready()`（子节点先于塔楼 `_ready()`）早就把枪装好了，
## 到了开场落位这一步只剩「收回来」这一条路。
##
## ⚠️ 隐形契约（有断言盯着）：剧本里 `scene.spawn_item` 的 `point_offset` 必须与
## `actor.face` 的 `to_point_offset` **同值**（= `NEW_GAME_OPENING_DROP_OFFSET`），
## 否则「对着枪说」会指偏；`verify_opening_script_runtime` 有等值断言，改一处漏一处会红。
func _clear_new_game_opening_loadout() -> void:
	if player == null or not player.has_method("clear_all_equipped_weapons"):
		push_warning("[TowerDescent3D] 开场收回武器失败：玩家没有 clear_all_equipped_weapons()")
		return
	var removed: Array = player.call("clear_all_equipped_weapons")
	if removed.is_empty():
		# 不静默：说明 `Player3D.start_with_weapon` 与开场口径已经脱节，应被验收抓到。
		push_warning("[TowerDescent3D] 开场玩家身上本来就没有枪。")


func _on_extraction_completed(beacon: ExtractionBeacon3D) -> void:
	# A failed permanent-victory write must leave the original extraction interaction retryable.
	if not _completed and not _is_player_dead() and not _commit_first_boss_victory():
		if is_instance_valid(beacon):
			beacon.reset_for_retry()
		_active_extraction_beacon = null
		_extraction_defense_active = false
		_extraction_encounter_instance_id = ""
		extraction_panel.hide()
		_sync_player_input_lock()
		return
	if beacon == _main_story_safe_beacon:
		_main_story_return_to_base = true
		_expedition_entry_source = ExpeditionEntryContext.BASE
		_main_story_extraction_committing = true
		super(beacon)
		_main_story_extraction_committing = false
		if not _completed:
			_main_story_return_to_base = false
			if is_instance_valid(beacon):
				beacon.reset_for_retry()
				_main_story_safe_beacon = beacon
			_main_story_auto_extraction["stage"] = "beacon_ready"
			_queue_runtime_autosave("main_story_beacon_settlement_retry")
		return
	super(beacon)


func _process(delta: float) -> void:
	# A scene change can remove this tree before its queued _process callback
	# runs for the current frame (expedition loading screen does this). Do not
	# touch tree services or freed room children after the host left the tree.
	if not is_inside_tree() or _expedition_bootstrap_failed:
		return
	super(delta)
	_update_hospital_whitebox_runtime(delta)
	_sync_main_story_processing()
	_tick_main_story_auto_extraction(delta)
	# flow 门感应器的兜底绑定：装配收尾 / 续局回灌分别走不同路径，
	# 任何一条没跑到都表现为「门怎么走都不开」。这里只做一次，代价是一个 bool。
	if _flow_rules_active and not _flow_door_proximity_bound:
		_bind_flow_door_proximity()
	_refresh_physical_location_authority()
	_update_facility_combat_lock()
	_journey_hud_elapsed += delta
	if _journey_hud_elapsed >= 0.2:
		_journey_hud_elapsed = fmod(_journey_hud_elapsed, 0.2)
		_refresh_tower_hud()


## 结束本局时把**正在播的**特效收口。
##
## 父类 `Dungeon3D._finish_run()` 在开头做同一件事，但 `TowerDescent3D` 的两条
## 「带物返航」成功路径都在父类之前就 `return` 了（远征成功撤离、塔楼撤离回 99F），
## 因此这两条路上一发都没清过。
##
## 为什么必须清：`VfxPool` 是全局 autoload，特效实例挂在它自己名下，**不随关卡场景
## 树一起销毁**。典型后果是远征里遭遇事件出怪借出的 `VFX-FAT-ENTRY-BREACH-3D`
## （3.65s 的破门团块：白烟 + 橙色火焰，尺寸按 1.0 缩放，粒子 scale 2.4~3.6m 级）
## 在返航落地后仍 `visible = true`，正好糊在 99F 归航点前方的镜头里 ——
## 表现上就是「刚回基地、绿苔还没说话，画面中央一大团白烟配橙圈」。
##
## 语义与父类逐字一致：`clear_active()` 只结束 active 实例，**保留 inactive 预热池**
## 给后续场景复用，所以不会把下一局的冷启动代价加回来。
func _clear_active_vfx_for_scene_exit() -> void:
	if VfxPool != null and VfxPool.has_method("clear_active"):
		VfxPool.clear_active()


func _finish_run(success: bool) -> void:
	# Do not replace an uncommitted first-victory checkpoint with a return checkpoint.
	if _completed:
		return
	if not _commit_first_boss_victory():
		if not success:
			_show_death_confirmation_dialog()
		return
	if not success:
		_cancel_main_story_extraction()
	# 独立图的死亡与「退出战局」走 Dungeon3D 的标准失败结算；但撤离信号塔的
	# 成功返航必须带物，不能交给父类的成功路径 —— 父类会把携带物复制进
	# extraction_loot 并重载场景，而那张待领取栏在 99F 没有任何入口，
	# 玩家会看到「身上全空、物品消失」（文档 09 §5.1 离场语义表）。
	if is_expedition():
		if not success:
			super(success)
			return
		# 成功返航不走父类，所以要自己补上父类 `_finish_run()` 开头那一发清理：
		# 战局里还在播的 VFX（典型是遭遇事件出怪时的 `VFX-FAT-ENTRY-BREACH-3D`，
		# 3.65s 的破门烟雾+火焰）由全局 autoload `VfxPool` 持有，**不随场景卸载消失**。
		# 不清就带回 99F：玩家刚落地、绿苔还没开口，画面正中就是一整团白烟。
		_clear_active_vfx_for_scene_exit()
		_finish_expedition_successful_extraction()
		return
	# 塔楼成功撤离是“带物返航99F”，不是重新加载塔楼。父类的成功路径会把
	# 战利品复制到待处理集合后重载本场景，导致玩家回100F且I键背包为空。
	if not success:
		super(success)
		return
	if _completed:
		return
	_completed = true
	_close_inventory_for_modal()
	_sync_player_input_lock()
	extraction_panel.visible = false
	_run_loot = _collect_extracted_items(true)
	var extracted_count := _death_settlement.process_extraction_settlement(
		_inventory, _insurance, _quick_inventory
	)
	if not test_mode:
		var transaction_id := _get_run_settlement_transaction_id(true)
		var commit := _commit_settlement_with_progression({
			"transaction_id": transaction_id,
			"success": true,
			"kills": _kills,
			"extraction_points": _run_value,
			# 塔楼成功返航保留同一运行时物品实例，不复制到待领取栏。
			"extraction_loot": [],
			"return_checkpoint": _build_successful_extraction_carry_snapshot(),
		}, "extraction")
		if _absorb_duplicate_settlement(commit):
			return
		if not bool(commit.get("success", false)):
			_completed = false
			status_label.text = "撤离结算保存失败 · 请重试撤离"
			push_error("[TowerDescent3D] Successful extraction settlement failed: %s" % commit)
			return
	var summary := {
		"success": true,
		"kills": _kills,
		"value": _run_value,
		"loot": _run_loot.duplicate(true),
		"seed": run_seed,
		"theme_id": gameplay_theme.theme_id,
		"settlement": {"retained": true, "extracted_count": extracted_count},
		"character_xp": _settled_character_xp,
		"inventory_capacity": _inventory.get_capacity(),
		"insurance_capacity": _insurance.get_max_slots(),
		"return_room_id": "start" if _expedition_entry_source == ExpeditionEntryContext.TOWER03 else "facility",
	}
	_hold_player_after_settlement()
	status_label.text = "撤离成功 · %d件物资完整保留 · 正在返航%s" % [_run_loot.size(), _expedition_return_label()]
	status_label.text += _character_settlement_suffix()
	run_completed.emit(true, summary)
	if not test_mode:
		await get_tree().create_timer(0.8).timeout
	_return_successful_extraction_to_facility()


## 独立副本「撤离信号塔」的成功返航：背包、主副枪、装备背包、快捷栏、保险格
## 全部保留，且不得复制进 extraction_loot（文档 09 §5.1 离场语义表第 4 行）。
## 独立副本不生成 99F 基地房，因此不能像塔楼那样做场景内复位；改为把玩家所有权
## 写成一条带标记的交接快照，由 return_scene_path（塔楼主场景）启动时
## 只恢复携带物、不恢复世界。带出物绝不能同时再复制到 extraction_loot。
func _finish_expedition_successful_extraction() -> void:
	if _completed:
		return
	_completed = true
	_close_inventory_for_modal()
	_sync_player_input_lock()
	extraction_panel.visible = false
	_run_loot = _collect_extracted_items(true)
	var extracted_count := _death_settlement.process_extraction_settlement(
		_inventory, _insurance, _quick_inventory
	)
	if not test_mode or force_extraction_settlement_for_test:
		var commit := _commit_settlement_with_progression({
			"transaction_id": _get_run_settlement_transaction_id(true),
			"expedition_level_id": get_expedition_level_id(),
			"success": true,
			"kills": _kills,
			"extraction_points": _run_value,
			"return_checkpoint": _build_successful_extraction_carry_snapshot(),
			"extraction_loot": [],
		}, "extraction")
		if _absorb_duplicate_settlement(commit):
			return
		if not bool(commit.get("success", false)):
			_completed = false
			status_label.text = "撤离结算保存失败 · 请重试撤离"
			if _main_story_return_to_base:
				_sync_player_input_lock()
			push_error("[TowerDescent3D] Expedition extraction settlement failed: %s" % commit)
			return
		_unregister_runtime_persistence(false)
	var summary := {
		"success": true,
		"kills": _kills,
		"value": _run_value,
		"loot": _run_loot.duplicate(true),
		"seed": run_seed,
		"theme_id": gameplay_theme.theme_id,
		"settlement": {"retained": true, "extracted_count": extracted_count},
		"character_xp": _settled_character_xp,
		"inventory_capacity": _inventory.get_capacity(),
		"insurance_capacity": _insurance.get_max_slots(),
		"return_room_id": "start" if _expedition_entry_source == ExpeditionEntryContext.TOWER03 else "facility",
	}
	_hold_player_after_settlement()
	status_label.text = "撤离成功 · %d件物资完整保留 · 正在返航%s" % [_run_loot.size(), _expedition_return_label()]
	status_label.text += _character_settlement_suffix()
	run_completed.emit(true, summary)
	if test_mode:
		return
	await get_tree().create_timer(0.8).timeout
	var entry_request_id: int = _request_return_entry_context(true)
	await _return_to_scene_after_settlement(entry_request_id)


## 远征返航统一经过读取页，保证死亡、成功撤离和主动退出都使用同一套交接。
func _return_to_scene_after_settlement(entry_request_id: int) -> void:
	if not is_expedition():
		super(entry_request_id)
		return
	if IrisTransition != null:
		IrisTransition.loading_destination_scene = return_scene_path
		IrisTransition.loading_destination_name = _expedition_return_label()
		if DisplayServer.get_name() != "headless":
			await IrisTransition.iris_close(IrisTransition.CLOSE_SECONDS)
	var change_error: Error = get_tree().change_scene_to_file(
		"res://scenes/ExpeditionLoadingScreen.tscn"
	)
	if change_error != OK:
		if entry_request_id > 0:
			GameEntryFlow.cancel_request(entry_request_id)
		push_error(
			"[TowerDescent3D] Expedition loading scene failed: %s" % error_string(change_error)
		)


## 把当前携带物写成非战局返航交接快照，房间/楼层按入口来源指定，
## runtime_map_id 必须清空 —— 否则主场景会把它当成可续局的独立副本行动，
## 把玩家再送回刚撤离的那张地图。world_state 与 edge_states 一并清空：
## 这次交接只认玩家所有权。
func _write_successful_extraction_carry_checkpoint() -> bool:
	if BaseManager == null:
		return false
	var snapshot := _build_successful_extraction_carry_snapshot()
	return not snapshot.is_empty() and BaseManager.set_active_run_checkpoint(snapshot, "expedition_success_return")


func _build_successful_extraction_carry_snapshot() -> Dictionary:
	var snapshot := _build_runtime_player_snapshot()
	if snapshot.is_empty():
		return {}
	# 返航清空整层世界。只提供原楼层的布局编号，沿用普通检查点的编号推导与规范化。
	var source_floor := int(snapshot["current_floor_index"])
	if source_floor in _generated_floor_indices:
		var layout_id := str((_floor_plan_snapshots.get(source_floor, {}) as Dictionary).get("layout_id", "bootstrap"))
		snapshot["world_state"] = {"floor_layout_ids": {str(source_floor): layout_id}}
	snapshot = RUN_PERSISTENCE_SERVICE.finalize_runtime_snapshot(snapshot)
	if is_expedition():
		snapshot[ExpeditionEntryContext.SOURCE_KEY] = _expedition_entry_source
	snapshot["scope"] = "base"
	snapshot["current_room_id"] = "start" if _expedition_entry_source == ExpeditionEntryContext.TOWER03 else "facility"
	snapshot["current_floor_index"] = 0 if _expedition_entry_source == ExpeditionEntryContext.TOWER03 else 1
	snapshot[ExpeditionEntryContext.RETURN_KEY] = _expedition_entry_source
	snapshot["runtime_map_id"] = ""
	snapshot["player_position"] = []
	snapshot["world_state"] = {}
	snapshot["edge_states"] = {}
	if _expedition_entry_source != ExpeditionEntryContext.TOWER03:
		snapshot.erase("special_items") # 99F refills; the remote rooftop does not.
	snapshot[SUCCESSFUL_EXTRACTION_CARRY_KEY] = true
	return snapshot


func _return_successful_extraction_to_facility() -> void:
	var retained_loot_count := _run_loot.size()
	_close_character_run()
	# 只复用世界复位部分；与98F撤退不同，这里绝不清背包、武器、背包装备、
	# 快捷栏或保险格，也不写入extraction_loot，避免同一实例同时存在两份。
	_reset_initial_loop_world_after_retreat()
	var facility_room := _room_by_id.get("facility") as DungeonRoom3D
	if facility_room != null and player != null:
		player.global_position = facility_room.global_position + Vector3(0.0, 0.05, 2.7)
		player.velocity = Vector3.ZERO
		# 系统返航不是穿越关闭的到达门；清除旧房间上下文，避免楼梯门防穿越
		# 校验把这次合法传送误判为从上一个房间越过锁门。
		_current_room_id = ""
		_on_room_entered(facility_room)
	_completed = false
	# 这里同时是「新一轮行动开始」：代际 +1 让返航窗口内阵亡、动画却在复位之后
	# 才结束的那次死亡失效（否则同一次行动先判撤离成功、再判阵亡结算）；
	# 并清掉上一轮遗留的死亡框与 _death_animation_ready，新一轮阵亡才能重新弹框。
	_run_generation += 1
	_reset_death_settlement_state()
	# 新一轮行动已经落到 99F 基地（安全房），解除结算后保护。
	if player != null and is_instance_valid(player):
		player.release_post_settlement_invulnerability()
	_pending_run_settlement_transaction_id = ""
	_extraction_defense_active = false
	_active_extraction_beacon = null
	_kills = 0
	_run_value = 0
	GameManager.currency = 0
	GameManager.currency_changed.emit(0)
	FateCardGameBridge.reset_run_state()
	reset_world_fate_state()
	_refresh_loot_label()
	_refresh_tower_hud()
	_sync_player_input_lock()
	if not test_mode and BaseManager != null:
		BaseManager.flush_runtime_checkpoint("successful_extraction_base_state")
	status_label.text = "已成功返航99F基地 · %d件战利品、装备与保险物全部保留" % retained_loot_count
	status_label.text += _character_settlement_suffix()


func _build_floor_stages() -> void:
	for floor_value in _floor_room_ids.keys():
		_rebuild_floor_stage(int(floor_value))


func _build_floor_stages_for_loading() -> void:
	for floor_value in _floor_room_ids.keys():
		var floor_index := int(floor_value)
		# 远征的楼层提交已按全部房间记录生成台座。换挂区块只保留世界变换，
		# 不改变楼面数据，避免对同一楼面再次建模、注册碰撞并跨帧释放旧台座。
		var built := _floor_stages.get(floor_index) as Node
		if (
			is_expedition() and floor_index == EXPEDITION_LAYER_INDEX
			and is_instance_valid(built) and built.is_inside_tree() and not built.is_queued_for_deletion()
			and bool(built.get_meta("loading_stage_ready", false))
		):
			continue
		_rebuild_floor_stage(floor_index, true)
		var stage: Node = _floor_stages.get(floor_index)
		while is_instance_valid(stage) and not bool(stage.get_meta("loading_stage_ready", false)):
			await get_tree().process_frame
		await get_tree().process_frame


func _rebuild_floor_stage(floor_index: int, loading_frame_budget := false) -> void:
	var hole_sides: Array[String] = []
	for declaration in _declared_edges:
		if str(declaration.get("kind", "")) != "vertical":
			continue
		if int(_room_floor_index.get(str(declaration["a"]), -1)) != floor_index:
			continue
		var side := str(declaration.get("side", "west"))
		if side not in hole_sides:
			hole_sides.append(side)
	# ⚠️ 2026-09-22 业主裁定：原「天台在女儿墙正下方补一圈外立面」的画法整圈删除 ——
	# 那圈立面与 99F 自己的外墙在统一壳体下四面共面（z-fighting 闪面），现在立面改由
	# 99F 自己提供（见 TowerFloorStage3D._uses_facade_outer_modules）。
	# 因此 configure() 不再有第 7 参「立面让位侧」，这里也不再收集 facade_gap_sides。
	var previous = _floor_stages.get(floor_index)
	if previous != null and is_instance_valid(previous):
		previous.queue_free()
	var kind := (
		"combat" if is_expedition()
		else "rooftop" if floor_index == 0
		else "facility" if floor_index == 1
		else "combat"
	)
	var stage = FLOOR_STAGE_SCRIPT.new()
	stage.set("loading_frame_budget_enabled", loading_frame_budget)
	if is_expedition() and expedition_apron_tile != null:
		stage.set("apron_tile", expedition_apron_tile)
	if not is_expedition() and floor_index == 1:
		stage.set("east_closed_elevator_z", TOWER_GEOMETRY.CORE_CENTER_XZ.y)
	stage.call(
		"configure",
		floor_index,
		kind,
		hole_sides,
		_stair_lobby_visual_holes(floor_index),
		# 远征单层关卡的 floor_index 也是 0，但绝不继承 100F 天台的窄轮廓，
		# 否则 x>40 / z<-35 的房间与走廊都落在承重楼面之外。
		is_expedition(),
		# 独立单层关卡按实际内容外框生成楼面与外墙，不套塔楼整块 250×250。
		_expedition_content_world_rect() if is_expedition() else Rect2()
	)
	# 承重保底：授权房间足迹压到固定楼梯井洞口上时，洞口必须先削掉压在房内的那一段
	# （见 TowerFloorStage3D.support_keep_out_rects）。必须在 add_child 之前写入 ——
	# stage 的 _build_support() 在它自己的 _ready() 里跑。
	stage.set("support_keep_out_rects", _authored_layout_keep_out_rects(floor_index))
	var support_holes := _component_owned_support_rects(floor_index)
	var office_passage := _office_north_passage_layout(floor_index)
	var exact_holes: Array[Rect2] = []
	if not office_passage.is_empty():
		stage.set("tower_shell_override", office_passage["shell_override"])
		exact_holes.append(office_passage["well"])
		exact_holes.append(office_passage["passage"])
	# 98F 破口以下的连续下行楼梯间：楼层楼板也要在井道足迹上开口，
	# 否则塔楼自己的楼板会把井道逐层封死。当前塔楼不生成这些层，
	# 这条分支是为加深下行深度准备的，必须与 98F 的洞口合并而不是覆盖。
	var deep_well := _deep_shaft_well_hole(floor_index)
	if deep_well.has_area():
		exact_holes.append(deep_well)
	exact_holes.append_array(_whitebox_floor_opening_rects(floor_index))
	if not exact_holes.is_empty():
		stage.set("exact_floor_holes", exact_holes)
	stage.set("authored_support_holes", support_holes)
	stage.set("offset_floor_patches", _offset_floor_patches(floor_index))
	var rooftop_route := get_node_or_null("Blocks/Rooftop/CrossTowerRoute")
	if floor_index == 0 and not is_expedition() and rooftop_route != null:
		stage.set("north_bridge_opening_x", float(rooftop_route.get_meta("north_bridge_opening_x", INF)))
	stage.position.y = -FLOOR_HEIGHT * float(floor_index)
	_room_block_for_floor(floor_index).add_child(stage)
	# PackedScene/运行时节点在 add_child() 时可能被分配内部名；挂载后再锁定短名。
	stage.name = (
		"Expedition" if is_expedition() else "Floor_%d" % (100 - floor_index)
	)
	_floor_stages[floor_index] = stage
	if floor_index == Block00MasterOfficeLayout3D.FLOOR_INDEX and not is_expedition():
		_bind_office_north_route(stage, office_passage)


func _office_north_passage_layout(floor_index: int) -> Dictionary:
	if is_expedition() or floor_index != Block00MasterOfficeLayout3D.FLOOR_INDEX:
		return {}
	var office := _find_record(NEW_GAME_OPENING_ROOM_ID)
	if str(office.get("authored_layout_asset_id", "")) != Block00MasterOfficeLayout3D.LAYOUT_ASSET_ID:
		return {}
	var layout := Block00MasterOfficeLayout3D.north_passage_layout(office.get("position", Vector3.ZERO) as Vector3)
	var shell := TowerFloorStage3D.TOWER_SHELL_WORLD_RECT
	var well := layout.get("well", Rect2()) as Rect2
	var grid := TOWER_GEOMETRY.GRID_UNIT_M
	var west_edge := minf(shell.position.x, floorf((well.position.x - grid) / grid) * grid)
	var north_edge := minf(shell.position.y, floorf((well.position.y - grid) / grid) * grid)
	layout["shell_override"] = Rect2(west_edge, north_edge, shell.end.x - west_edge, shell.end.y - north_edge)
	return layout


func _office_north_route() -> OfficeNorthRoute3D:
	return get_node_or_null("Blocks/Stairs/OfficeNorthPassage") as OfficeNorthRoute3D


## 98F 破口以下连续下行楼梯间所穿过的那批楼层：井道足迹要在每层楼板上开口。
## 足迹与 98F 破口共用同一份 layout，深度由 OfficeNorthRoute3D 的拼接层数决定。
func _deep_shaft_well_hole(floor_index: int) -> Rect2:
	if is_expedition():
		return Rect2()
	var base := Block00MasterOfficeLayout3D.FLOOR_INDEX
	if floor_index <= base or floor_index >= base + OfficeNorthRoute3D.DEEP_SHAFT_LEVEL_COUNT:
		return Rect2()
	var office := _find_record(NEW_GAME_OPENING_ROOM_ID)
	if str(office.get("authored_layout_asset_id", "")) != Block00MasterOfficeLayout3D.LAYOUT_ASSET_ID:
		return Rect2()
	var layout := Block00MasterOfficeLayout3D.north_passage_layout(office.get("position", Vector3.ZERO) as Vector3)
	return layout.get("well", Rect2()) as Rect2


func _bind_office_north_route(stage: Node3D, layout: Dictionary) -> void:
	var route := _office_north_route()
	if route == null:
		return
	# The 98F structural cutout is the only immutable fitting point. Room, door,
	# light and dressing transforms inside the PackedScene belong to the author.
	if not layout.is_empty():
		var anchor := layout["stair_origin"] as Vector2
		var interface_point := Vector3(anchor.x, stage.global_position.y, anchor.y)
		if route.global_position.distance_to(interface_point) > 0.01:
			route.set_route_active(false)
			_clear_office_route_rooms()
			_register_office_cloud_keepouts()
			push_error("[TowerDescent3D] 98–97F route fitting no longer matches the 98F stair cutout")
			return
		route.bind_traffic_doors(player)
		_install_office_upper_elevator(route)
		for value in route.find_children("*", "CollisionShape3D", true, false):
			var shape := value as CollisionShape3D
			if shape.shape is BoxShape3D and bool(shape.get_parent().get_meta("camera_stair_slab", false)) \
					and not _stair_camera_guard_shapes.has(shape):
				_stair_camera_guard_shapes.append(shape)
	route.set_route_active(not layout.is_empty())
	if layout.is_empty():
		_clear_office_route_rooms()
	else:
		_register_office_route_rooms(route, layout)
	_register_office_cloud_keepouts()


func _register_office_route_rooms(route: OfficeNorthRoute3D, layout: Dictionary) -> void:
	for spec in route.get_encounter_room_specs(layout):
		var room := register_external_geometry_room(spec)
		if room == null:
			push_error("[TowerDescent3D] Cannot register office passage room: %s" % str(spec.get("id", "")))
			continue
		var depth := int(spec["floor_index"])
		_office_route_room_ids[room.room_id] = depth
		_room_floor_index[room.room_id] = depth
		room.set_meta("floor_number", 100 - depth)
		room.set_meta("block_id", "stairs")
		if room.get_parent() != route:
			room.reparent(route, true)
	# No _floor_room_ids entry: that collection is the ordinary FloorBundle inventory.
	if not route.stream_connections_changed.is_connected(_on_office_route_stream_connections_changed):
		route.stream_connections_changed.connect(_on_office_route_stream_connections_changed)
	_room_graph_runtime.configure(_records, _room_neighbors, _open_edges, _get_additional_room_stream_connections())
	# 旧楼层独立重建时立即刷新。首次提交由 _finish_floor_bundle 在图和门态就绪后统一刷新。
	if Block00MasterOfficeLayout3D.FLOOR_INDEX in _generated_floor_indices:
		minimap.configure(_records, _open_edges)


func _get_additional_room_stream_connections() -> Array[Dictionary]:
	var route := _office_north_route()
	if not is_instance_valid(route) or _office_route_room_ids.is_empty():
		return []
	return route.get_stream_connections(NEW_GAME_OPENING_ROOM_ID)


func _on_office_route_stream_connections_changed() -> void:
	# Only the independent annex doors emit this signal. They do not change the
	# normal gameplay edges or create an arrival-gate transaction.
	if not _completed and _office_route_room_ids.has(_current_room_id):
		_update_room_streaming(_current_room_id)


func _clear_office_route_rooms() -> void:
	if _office_route_room_ids.is_empty():
		return
	for id: String in _office_route_room_ids:
		var room := _room_by_id.get(id) as DungeonRoom3D
		if is_instance_valid(room):
			_hibernate_room_entities(id)
			_rooms.erase(room)
			room.queue_free()
		_room_by_id.erase(id)
		_room_neighbors.erase(id)
		_room_floor_index.erase(id)
		_clear_room_runtime_caches(id)
	for index in range(_records.size() - 1, -1, -1):
		if _office_route_room_ids.has(str(_records[index].get("id", ""))):
			_records.remove_at(index)
	_office_route_room_ids.clear()
	_room_graph_runtime.configure(_records, _room_neighbors, _open_edges)
	minimap.configure(_records, _open_edges)


func _install_office_upper_elevator(route: OfficeNorthRoute3D) -> void:
	if route.has_node("ClosedElevator98F") or not bool(route.deep_shaft_snapshot().get("built", false)):
		return
	# After duplication so only the authored upper landing, never the 29 lower copies, changes.
	var model := route.get_node_or_null("ImportedStairwellRooftop12M") as Node3D
	if model == null:
		return
	var visual := STAIR_LANDING_WALL_SLOT.wall_mesh(model)
	var shape := model.get_node_or_null("EnclosureWall_VisualCollisionCollisionBody/EnclosureWall_VisualCollisionCollisionShape") as CollisionShape3D
	var dressing := model.find_child(str(STAIR_LANDING_WALL_SLOT.DRESSING_MESH), true, false) as MeshInstance3D
	var cut := STAIR_LANDING_WALL_SLOT.without_slot(model, visual)
	var cut_dressing := route.take_upper_dressing(model, dressing)
	var cut_shape := STAIR_LANDING_WALL_SLOT.trimmed_collision(model, shape)
	var panel := STAIR_LANDING_WALL_SLOT.create_panel() if cut != null and cut_dressing != null and cut_shape != null else null
	if panel == null:
		push_error("98F west elevator wall did not match the authored stair slot; retaining the original wall")
		return
	panel.name = "ClosedElevator98F"
	panel.position = model.transform * STAIR_LANDING_WALL_SLOT.SLOT_CENTER
	panel.rotation.y = -PI * 0.5
	visual.mesh = cut
	dressing.mesh = cut_dressing
	shape.shape = cut_shape
	route.add_child(panel)


func _register_office_cloud_keepouts() -> void:
	var route := _office_north_route()
	var clouds := get_node_or_null("OutdoorClouds") as VfxCloudSea3D
	if clouds == null or route == null:
		return
	var pieces := route.cloud_keepouts()
	route.set_meta("outdoor_cloud_keepouts", pieces)
	clouds.register_runtime_keepouts("office_north", pieces)


## 入口安全房自持正式地砖（3×3 格 = 15×15m），必须从整层通用地砖里挖掉，
## 否则两套砖面在 Y=0 共面闪烁。只挖可视砖：承重碰撞仍由 _build_support() 铺满，
## 该函数只吃 _hole_rects()，不受这里影响。
## 授权布局（区块00）的房间自持地砖覆盖的是**真实足迹**而非 15×15 安全房方格，
## 按 15×15 挖会在 15×20 的办公室里留下 2.5m 通用砖带与自持砖共面 —— 所以授权房间
## 一律按 custom_dimensions 精确挖，且不再叠加通用的 15×15 方格洞。
func _stair_lobby_visual_holes(floor_index: int) -> Array[Rect2]:
	var holes := _authored_layout_keep_out_rects(floor_index)
	holes.append_array(_component_owned_support_rects(floor_index))
	var size := TowerGeometry3D.COMBAT_STAIR_LOBBY_SIZE_M
	var half := size * 0.5
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var record := _find_record(str(room_id_value))
		if record.is_empty() or bool(record.get("authored_layout_shell", false)):
			continue
		# 程序化壳房间（flow 关卡）**自带地砖**，必须按真实足迹从通用砖里挖掉。
		#
		# 不挖的后果就是业主 2026-10-28 报的「靠墙边缘闪面厉害」：
		# 房间的 `Floor` 顶面与楼层通用地砖都在 Y=0，两套砖共面 z-fighting。
		# 判据不能只看 `type == "STAIR_LOBBY"` —— flow 的入口房 type 是 `SAFE_ROOM`，
		# 其余是 `COMMON_ROOM`，一个都命中不了（01/02 靠静态布局那条路绕开了这个坑）。
		if bool(record.get("procedural_shell", false)):
			var dims := record.get("custom_dimensions", Vector2.ZERO) as Vector2
			if dims.x > 0.0 and dims.y > 0.0:
				var rp := record.get("position", Vector3.ZERO) as Vector3
				holes.append(Rect2(
					rp.x - dims.x * 0.5, rp.z - dims.y * 0.5, dims.x, dims.y))
			continue
		if str(record.get("type", "")) != "STAIR_LOBBY":
			continue
		var room_position := record.get("position", Vector3.ZERO) as Vector3
		holes.append(Rect2(room_position.x - half, room_position.z - half, size, size))
	return holes


## 授权布局（区块00）房间的真实平面足迹。授权房间的自持地砖**内嵌碰撞是关掉的**
## （承重统一归 TowerFloorStage3D），所以这些足迹必须由楼层台座保留承重面。
## 一处两份用途、必须逐值一致：
##   ① 台座可视地砖挖洞（_stair_lobby_visual_holes）；
##   ② 台座承重保底（stage.support_keep_out_rects）—— 固定楼梯井洞口若压进足迹，
##      必须先削掉压在房内的那一段，否则房间会缺一块地板（见区块00 办公室实测）。
func _authored_layout_keep_out_rects(floor_index: int) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var record := _find_record(str(room_id_value))
		if record.is_empty() or not bool(record.get("authored_layout_shell", false)):
			continue
		var dimensions := record.get("custom_dimensions", Vector2.ZERO) as Vector2
		if dimensions.x <= 0.0 or dimensions.y <= 0.0:
			continue
		var room_position := record.get("position", Vector3.ZERO) as Vector3
		rects.append(Rect2(
			room_position.x - dimensions.x * 0.5,
			room_position.z - dimensions.y * 0.5,
			dimensions.x,
			dimensions.y
		))
	return rects


## Static scene metadata declares floor ownership; no level-specific geometry arrays.
var _support_metadata_scenes: Dictionary = {}


func _support_metadata_scene(path: String) -> PackedScene:
	if not _support_metadata_scenes.has(path):
		_support_metadata_scenes[path] = load(path) as PackedScene
	return _support_metadata_scenes[path] as PackedScene


func _component_owned_support_rects(floor_index: int) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var record := _find_record(str(room_id_value))
		var record_position := record.get("position", Vector3.ZERO) as Vector3
		if absf(record_position.y + FLOOR_HEIGHT * floor_index) > 0.001:
			var size := record.get("custom_dimensions", Vector2.ZERO) as Vector2
			rects.append(Rect2(Vector2(record_position.x, record_position.z) - size * 0.5, size))
			continue
		var path := str(record.get("static_layout_scene_path", ""))
		if path.is_empty() or not ResourceLoader.exists(path):
			continue
		var packed := _support_metadata_scene(path)
		if packed == null:
			continue
		var state := packed.get_state()
		var owns_support := false
		for property_index in state.get_node_property_count(0):
			if state.get_node_property_name(0, property_index) == &"metadata/component_owned_support":
				owns_support = bool(state.get_node_property_value(0, property_index))
		if not owns_support:
			continue
		var size := record.get("custom_dimensions", Vector2.ZERO) as Vector2
		var position := record.get("position", Vector3.ZERO) as Vector3
		rects.append(Rect2(Vector2(position.x, position.z) - size * 0.5, size))
	return rects


func _offset_floor_patches(floor_index: int) -> Array[Dictionary]:
	var patches: Array[Dictionary] = []
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var record := _find_record(str(room_id_value))
		var position := record.get("position", Vector3.ZERO) as Vector3
		var height := position.y + FLOOR_HEIGHT * floor_index
		if absf(height) < 0.001:
			continue
		var own_support := false
		var path := str(record.get("static_layout_scene_path", ""))
		if not path.is_empty() and ResourceLoader.exists(path):
			var state := _support_metadata_scene(path).get_state()
			for index in state.get_node_property_count(0):
				if state.get_node_property_name(0,index) == &"metadata/component_owned_support":
					own_support = bool(state.get_node_property_value(0,index))
		if own_support:
			continue
		var size := record.get("custom_dimensions", Vector2.ZERO) as Vector2
		patches.append({"rect":Rect2(Vector2(position.x,position.z)-size*0.5,size),"height_m":height})
	return patches


func _update_floor_visibility_state() -> void:
	if _floor_stages.is_empty() or player == null:
		return
	_floor_visibility_poll_count += 1
	var current_floor := int(_room_floor_index.get(
		_current_room_id,
		maxi(0, int(round(-player.global_position.y / FLOOR_HEIGHT)))
	))
	var active_connector: Node3D = null
	var active_edge := ""
	var connector_candidates: Array[Node3D] = (
		GameplaySpatialRegistry3D.query_radius(
			player.global_position, 24.0, [GameplaySpatialRegistry3D.KIND_CONNECTOR]
		)
		if GameplaySpatialRegistry3D != null
		else []
	)
	for connector in connector_candidates:
		if bool(connector.get_meta("is_vertical_connector", false)) and connector.visible and _is_player_on_connector(connector):
			active_connector = connector
			active_edge = str(connector.get_meta("edge_key", ""))
			break
	_active_transition_edge = active_edge
	_transition_upper_floor = -1
	_transition_lower_floor = -1
	_transition_progress = 0.0
	if active_connector != null:
		_transition_upper_floor = int(active_connector.get_meta("upper_floor_index", current_floor))
		_transition_lower_floor = int(active_connector.get_meta("lower_floor_index", current_floor + 1))
		var upper_y := -FLOOR_HEIGHT * float(_transition_upper_floor)
		_transition_progress = clampf((upper_y - player.global_position.y) / FLOOR_HEIGHT, 0.0, 1.0)

	var next_loaded_floor_indices: Array[int] = []
	if active_connector != null:
		for transition_floor in [_transition_upper_floor, _transition_lower_floor]:
			if _floor_stages.has(transition_floor) and transition_floor not in next_loaded_floor_indices:
				next_loaded_floor_indices.append(transition_floor)
	elif _floor_stages.has(current_floor):
		next_loaded_floor_indices.append(current_floor)
	next_loaded_floor_indices.sort()
	# 结构遮光体采用永久驻留契约：楼板与塔楼外圈墙不再随流送隐藏。
	# 旧50×50m局部补丁只保留兼容接口，正式运行时始终禁用。
	var floor_patch_center := (
		player.camera.global_position
		if player.camera != null and player.camera.is_inside_tree()
		else player.global_position
	)
	_protected_floor_patch_center = floor_patch_center
	for floor_index in _floor_stages.keys():
		var protected_stage = _floor_stages[floor_index]
		if protected_stage == null:
			continue
		var protected_stage_index := int(floor_index)
		var fully_loaded := protected_stage_index in next_loaded_floor_indices
		protected_stage.call("set_protected_floor_patch", floor_patch_center, false)
	# 楼梯过渡值仍可每帧更新，但只有加载集合真正改变时才重写所有楼层、
	# 66个房间和设施的 visible/process_mode。普通站立不再重复全表施工。
	if next_loaded_floor_indices == _loaded_floor_indices:
		return
	_loaded_floor_indices.assign(next_loaded_floor_indices)
	_floor_visibility_apply_count += 1

	for floor_index in _floor_stages.keys():
		var stage = _floor_stages[floor_index]
		if stage == null:
			continue
		var stage_index := int(floor_index)
		var loaded := stage_index in _loaded_floor_indices
		stage.process_mode = (
			Node.PROCESS_MODE_INHERIT if loaded else Node.PROCESS_MODE_DISABLED
		)
		# 楼板与塔楼外圈墙永久显示、持续投影；远层 stage 根只停用脚本继承。
		# FloorSupport/OuterBoundaryCollision 自身使用 PROCESS_MODE_ALWAYS，不能
		# 因父节点 Disabled 而退出物理空间，否则画面有阴影但太阳射线会穿透。
		stage.call("set_render_state", true, true)

	for room in _rooms:
		# The existing route controls its own geometry. RoomGraphRuntime owns the branch's gameplay details.
		if room.external_geometry:
			continue
		var room_floor := int(_room_floor_index.get(room.room_id, current_floor))
		var streamed := room.is_streamed()
		var loaded := room_floor in _loaded_floor_indices
		if not loaded:
			# 房间壳体（地面/墙/门框）永久显示；远层只停用处理和高成本细节。
			room.visible = true
			room.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		room.process_mode = (
			Node.PROCESS_MODE_INHERIT if streamed else Node.PROCESS_MODE_DISABLED
		)
		room.visible = true


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or player == null or not is_instance_valid(player):
		return
	_update_expedition_pit_recovery()
	_update_base_fog_transition(delta)
	player.camera_feedback.suspended = _has_camera_presentation_override()
	if _has_camera_presentation_override():
		player.camera_feedback.reset()
		_camera_lower_wall_retract_active = false
		_camera_wall_look_direction = Vector3.ZERO
		_camera_stair_final_drop_m = 0.0
		_camera_stair_final_travel = 1.0
		return
	var planar_velocity := Vector2(player.velocity.x, player.velocity.z)
	var player_is_moving := planar_velocity.length_squared() > 0.01
	_camera_probe_interval_s = (
		CAMERA_PROBE_MOVING_INTERVAL
		if player_is_moving
		else CAMERA_PROBE_IDLE_INTERVAL
	)
	_camera_probe_accumulator += delta
	_update_boss_camera_distance(delta)
	var refresh_camera_probes := (
		_camera_probe_accumulator + 0.0001 >= _camera_probe_interval_s
	)
	if refresh_camera_probes:
		_camera_probe_accumulator = fmod(
		_camera_probe_accumulator, _camera_probe_interval_s
		)
		_camera_probe_refresh_count += 1
	# 环境避障仍沿既定后方轴抬升收拢；光标前视由独立反馈层叠加。
	_update_camera_profile(delta)
	_update_camera_lower_wall_lift(delta, refresh_camera_probes)
	_update_camera_stair_slab_drop(delta, refresh_camera_probes)
	_apply_indoor_camera_pose(delta)
	# v0.1：墙体透明淡化会在摄像机碰撞时留下概率性消失状态。
	# 避障沿既定轴缩短距离，墙材质永不被运行时改写。
	_update_floor_visibility_state()
	if refresh_camera_probes:
		var route := _office_north_route()
		if route != null:
			route.refresh_local_dressing(player.global_position)
		_update_camera_occlusion_silhouette()


func _update_base_fog_transition(delta: float, immediate := false) -> void:
	if _atmosphere == null or not _atmosphere.has_method("update_base_interior_fog"):
		return
	var inside_facility := is_player_inside_facility()
	_atmosphere.call("update_base_interior_fog", inside_facility, delta, immediate)
	if facility_color_grading_profile != null and GraphicsSettingsManager != null:
		var scope := scene_file_path + "#facility" if inside_facility else scene_file_path
		var profile := facility_color_grading_profile if inside_facility else color_grading_profile
		GraphicsSettingsManager.set_environment_color_grading(world_environment.environment, scope, profile)
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	var profile := room.get_meta("fog_profile", {}) as Dictionary if room != null else {}
	_atmosphere.call("set_room_fog_profile", profile, immediate)


## 关卡装配专属基准，不写入Player3D调试状态；F12仍回到各关自己的默认机位。
func _camera_default_distance_offset_m() -> float:
	if indoor_camera_base_pullback_m >= 0.0:
		return indoor_camera_base_pullback_m
	if is_expedition() and (_uses_database_layout()
		or _platform_sentinel(_room_by_id.get(_current_room_id) as DungeonRoom3D) != null):
		return CAMERA_EXPEDITION_01_DISTANCE_OFFSET_M
	return 0.0


## 固定拉远先换算为本关基础Y/Z，再交给原避障；不能在避障之后再次把镜头推回墙/楼板。
func _camera_default_local_position() -> Vector3:
	var original := Vector3(0.0, CAMERA_HEIGHT_M, CAMERA_DEFAULT_TRAILING_M)
	var offset_m := _camera_default_distance_offset_m() + _boss_camera_distance_m
	if is_zero_approx(offset_m):
		return original
	var focal := Vector3(0.0, CAMERA_LOOK_HEIGHT_M, -CAMERA_LOOK_AHEAD_M)
	var relative := original - focal
	return focal + relative.normalized() * (relative.length() + offset_m)


func _camera_lower_wall_retract_trigger_m() -> float:
	if not is_zero_approx(_camera_default_distance_offset_m()):
		return _camera_default_local_position().z
	return CAMERA_LOWER_WALL_RETRACT_TRIGGER_M


func _update_boss_camera_distance(delta: float) -> void:
	var sentinel := _platform_sentinel(_room_by_id.get(_current_room_id) as DungeonRoom3D)
	if sentinel != null and sentinel.stage >= PlatformSentinelEncounter3D.Stage.COMBAT \
		and sentinel.stage < PlatformSentinelEncounter3D.Stage.WON:
		_boss_camera_distance_m = CAMERA_EXPEDITION_01_BOSS_DISTANCE_OFFSET_M
	else:
		_boss_camera_distance_m = move_toward(_boss_camera_distance_m, 0.0,
			CAMERA_EXPEDITION_01_BOSS_DISTANCE_OFFSET_M / CAMERA_EXPEDITION_01_BOSS_ZOOM_RESTORE_SECONDS * maxf(delta, 0.0))


func _uses_expedition_camera_profiles() -> bool:
	# 远征02 旅馆旧版的固定方向 profile 相机已随旧资产清理；新关未接入前恒为 false。
	return false


func _camera_profile_number(
	profile: Dictionary,
	key: String,
	fallback: float,
	minimum: float,
	maximum: float
) -> float:
	var raw: Variant = profile.get(key, fallback)
	if not (raw is int or raw is float):
		return fallback
	var value := float(raw)
	if not is_finite(value):
		return fallback
	return clampf(value, minimum, maximum)


func _update_camera_profile(delta: float) -> void:
	if not _uses_expedition_camera_profiles():
		_camera_profile_active = false
		var default_local := _camera_default_local_position()
		_camera_profile_height_target_m = default_local.y
		_camera_profile_height_current_m = default_local.y
		_camera_profile_trailing_target_m = default_local.z
		_camera_profile_trailing_current_m = default_local.z
		_camera_profile_yaw_target_deg = 0.0
		_camera_profile_look_height_target_m = CAMERA_LOOK_HEIGHT_M
		_camera_profile_look_ahead_target_m = CAMERA_LOOK_AHEAD_M
		return
	var profile: Dictionary = {}
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room != null:
		profile = room.camera_profile
	_camera_profile_active = not profile.is_empty()
	_camera_profile_height_target_m = _camera_profile_number(
		profile, "height_m", CAMERA_HEIGHT_M, 1.05, 30.0
	) if _camera_profile_active else CAMERA_HEIGHT_M
	_camera_profile_trailing_target_m = _camera_profile_number(
		profile, "trailing_m", CAMERA_DEFAULT_TRAILING_M, 0.20, 12.0
	) if _camera_profile_active else CAMERA_DEFAULT_TRAILING_M
	_camera_profile_yaw_target_deg = _camera_profile_number(
		profile, "world_yaw_deg", 0.0, -360.0, 360.0
	) if _camera_profile_active else 0.0
	_camera_profile_look_height_target_m = _camera_profile_number(
		profile, "look_height_m", CAMERA_LOOK_HEIGHT_M, 0.20, 3.0
	) if _camera_profile_active else CAMERA_LOOK_HEIGHT_M
	_camera_profile_look_ahead_target_m = _camera_profile_number(
		profile, "look_ahead_m", CAMERA_LOOK_AHEAD_M, 0.0, 6.0
	) if _camera_profile_active else CAMERA_LOOK_AHEAD_M
	var transition_seconds := _camera_profile_number(
		profile, "transition_seconds", 1.2, 0.05, 10.0
	) if _camera_profile_active else 0.25
	_camera_profile_transition_rate = maxf(CAMERA_EXPEDITION_PROFILE_SMOOTH_RATE, 5.0 / transition_seconds)
	var blend := 1.0 - exp(-_camera_profile_transition_rate * maxf(delta, 0.0))
	_camera_profile_height_current_m = lerpf(_camera_profile_height_current_m, _camera_profile_height_target_m, blend)
	_camera_profile_trailing_current_m = lerpf(_camera_profile_trailing_current_m, _camera_profile_trailing_target_m, blend)
	_camera_profile_yaw_current_deg = rad_to_deg(lerp_angle(
		deg_to_rad(_camera_profile_yaw_current_deg),
		deg_to_rad(_camera_profile_yaw_target_deg), blend
	))
	_camera_profile_look_height_current_m = lerpf(_camera_profile_look_height_current_m, _camera_profile_look_height_target_m, blend)
	_camera_profile_look_ahead_current_m = lerpf(_camera_profile_look_ahead_current_m, _camera_profile_look_ahead_target_m, blend)
	if absf(_camera_profile_height_current_m - _camera_profile_height_target_m) <= 0.001:
		_camera_profile_height_current_m = _camera_profile_height_target_m
	if absf(_camera_profile_trailing_current_m - _camera_profile_trailing_target_m) <= 0.001:
		_camera_profile_trailing_current_m = _camera_profile_trailing_target_m
	if absf(_camera_profile_yaw_current_deg - _camera_profile_yaw_target_deg) <= 0.01:
		_camera_profile_yaw_current_deg = _camera_profile_yaw_target_deg


func _camera_profile_trailing_direction() -> Vector3:
	if not _uses_expedition_camera_profiles() and player != null:
		var trailing := player.global_basis.z
		trailing.y = 0.0
		return trailing.normalized() if trailing.length_squared() > 0.0001 else Vector3.BACK
	var yaw := deg_to_rad(_camera_profile_yaw_current_deg)
	return Basis(Vector3.UP, yaw) * Vector3.BACK


func _camera_profile_right_direction() -> Vector3:
	var trailing := _camera_profile_trailing_direction()
	var right := Vector3.UP.cross(trailing)
	return right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT


func _camera_profile_planar_position() -> Vector3:
	if player == null:
		return Vector3.ZERO
	return player.global_position + _camera_profile_trailing_direction() * _camera_trailing_current_m + player.camera_feedback.look_offset


func _current_camera_profile_id() -> String:
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null:
		return ""
	return str(room.camera_profile.get("id", ""))


func _apply_indoor_camera_pose(delta := 0.0) -> void:
	if player == null or player.camera == null:
		return
	player.camera_feedback.world_pose_managed = true
	var feedback_offset: Vector3 = player.camera_feedback.look_offset
	if not _uses_expedition_camera_profiles():
		# 非远征02沿用玩家局部姿态；01的固定拉远已换算到基础profile的Y/Z，
		# 避障先消费该基准，最后仅叠加临时debug。02与公共默认常量不变。
		var seat_drop_m := player.get_seated_camera_drop_m()
		var focal_local := Vector3(
			0.0,
			CAMERA_LOOK_HEIGHT_M - seat_drop_m,
			-CAMERA_LOOK_AHEAD_M
		)
		var default_relative := Vector3(
			0.0,
			_camera_profile_height_current_m + _camera_lift_current_m
				- _camera_stair_slab_drop_current_m
			- CAMERA_LOOK_HEIGHT_M,
			_camera_trailing_current_m + CAMERA_LOOK_AHEAD_M
		)
		var default_magnitude := default_relative.length()
		if default_magnitude <= 0.0001:
			default_magnitude = 1.0
		var relative_length := maxf(
			default_magnitude + _read_debug_camera_trailing_offset_m(),
			0.20
		)
		var relative_local := (default_relative / default_magnitude) * relative_length
		var yaw_offset_rad := deg_to_rad(_read_debug_camera_yaw_offset_deg())
		if not is_zero_approx(yaw_offset_rad):
			relative_local = Basis(Vector3.UP, yaw_offset_rad) * relative_local
		player.camera.position = focal_local + relative_local
		var look_target := player.global_position + Vector3(
			0.0,
			CAMERA_LOOK_HEIGHT_M - seat_drop_m,
			-CAMERA_LOOK_AHEAD_M
		)
		var safe_feedback := _constrain_camera_feedback_offset(player.camera.global_position, feedback_offset)
		# A rearward cursor must not put the lens inside the lintel on the crossing frame.
		# Keep the look vector intact and let the player walk out of this short clamp.
		if _camera_lower_wall_retract_active and is_finite(_camera_door_plane_z):
			var side := signf(_camera_profile_trailing_direction().z)
			var depth := (_camera_door_plane_z - player.global_position.z) * side
			if depth >= 0.0:
				var lens_z := player.camera.global_position.z + safe_feedback.z
				safe_feedback.z -= side * maxf(0.0, (lens_z - _camera_door_plane_z) * side + 1.15)
		player.camera.global_position += safe_feedback
		look_target += safe_feedback
		player.camera.look_at(look_target, Vector3.UP)
		_apply_debug_camera_pose_adjustments(look_target)
		_clamp_flow_camera_into_room()
		_clamp_camera_below_room_ceiling()
		if not is_expedition():
			_guard_final_stair_camera_pose(delta)
		return

	# 远征02：profile 提供世界空间后方轴和高度，镜头不读取玩家 yaw。
	var seat_drop_m := player.get_seated_camera_drop_m()
	var look_height_m := _camera_profile_look_height_current_m - seat_drop_m
	var look_ahead_m := _camera_profile_look_ahead_current_m
	var camera_height_m := (
		_camera_profile_height_current_m
		+ _camera_lift_current_m
		- _camera_stair_slab_drop_current_m
	)
	var trailing_m := maxf(_camera_trailing_current_m, 0.20)
	var trailing_direction := _camera_profile_trailing_direction()
	var look_direction := -trailing_direction
	var look_target := (
		player.global_position
		+ Vector3.UP * look_height_m
		+ look_direction * look_ahead_m
	)
	var camera_position := (
		player.global_position
		+ Vector3.UP * camera_height_m
		+ trailing_direction * trailing_m
	)
	var safe_feedback := _constrain_camera_feedback_offset(camera_position, feedback_offset)
	look_target += safe_feedback
	camera_position += safe_feedback
	var debug_trailing_offset_m := _read_debug_camera_trailing_offset_m()
	if not is_zero_approx(debug_trailing_offset_m):
		camera_position = look_target + (camera_position - look_target).normalized() * maxf(
			(camera_position - look_target).length() + debug_trailing_offset_m,
			0.20
		)
	player.camera.global_position = camera_position
	player.camera.look_at(look_target, Vector3.UP)
	var desired := Transform3D(player.camera.global_basis, player.camera.global_position)
	var constrained := constrain_narrative_camera_pose(desired, player.global_position)
	player.camera.global_transform = constrained
	_apply_debug_camera_pose_adjustments(look_target)
	_clamp_camera_below_room_ceiling()


func _guard_final_stair_camera_pose(delta: float) -> void:
	var camera := player.camera
	var desired := camera.global_position
	var focus := player.global_position + Vector3.UP * 0.75
	var minimum_y := player.global_position.y + 0.25
	var safe_y := desired.y
	var padding := Vector3.ONE * CAMERA_STAIR_FINAL_CLEARANCE_M
	var nearby: Array[CollisionShape3D] = []
	var index := _stair_camera_guard_shapes.size() - 1
	while index >= 0:
		var shape := _stair_camera_guard_shapes[index]
		if not is_instance_valid(shape) or shape.is_queued_for_deletion():
			_stair_camera_guard_shapes.remove_at(index)
		elif not shape.disabled and shape.is_visible_in_tree():
			var box := shape.shape as BoxShape3D
			var half := box.size * 0.5 + padding
			var feet := shape.to_local(player.global_position)
			var eye := shape.to_local(desired)
			var bounds := AABB(-half, half * 2.0)
			var start := shape.to_local(focus)
			var low := shape.to_local(Vector3(desired.x, minimum_y, desired.z))
			# Keep the walking slope in the final segment test: avoiding a second
			# board can move an initially safe camera through the slope beneath it.
			if bounds.intersects(AABB(start, Vector3.ZERO).expand(eye).expand(low)):
				nearby.append(shape)
				var on_top := feet.y >= box.size.y * 0.5 - CAMERA_STAIR_SLAB_TOP_SURFACE_TOLERANCE_M
				var over_footprint := absf(feet.x) <= half.x and absf(feet.z) <= half.z
				var up_y := shape.global_basis.y.y
				if not (on_top and over_footprint) and start.y < box.size.y * 0.5 and up_y > 0.1 and eye.y > -half.y:
					var underneath := desired - Vector3.UP * ((eye.y + half.y + 0.015) / up_y)
					var local := shape.to_local(underneath)
					if underneath.y >= minimum_y and absf(local.x) <= half.x and absf(local.z) <= half.z:
						safe_y = minf(safe_y, underneath.y)
		index -= 1

	var recover := exp(-CAMERA_STAIR_SLAB_RECOVER_RATE * delta)
	var drop := maxf(desired.y - safe_y, _camera_stair_final_drop_m * recover if delta > 0.0 else 0.0)
	var lowered := desired
	lowered.y -= minf(drop, maxf(0.0, desired.y - minimum_y))
	# Vertical correction handles the underside. Also test the complete line from
	# the actor toward the corrected pose: a side edge can still slice through it.
	var travel := 1.0
	for shape in nearby:
		var box := shape.shape as BoxShape3D
		var half := box.size * 0.5 + padding
		var start := shape.to_local(focus)
		var end := shape.to_local(lowered)
		var bounds := AABB(-half, half * 2.0)
		if bounds.has_point(start):
			# The anchor may already touch the padded volume near a seam. Only
			# count a hit there if the line reaches the actual board, not the pad.
			bounds = AABB(-box.size * 0.5, box.size)
		var hit: Variant = bounds.intersects_segment(start, end)
		if hit is Vector3:
			var length := start.distance_to(end)
			if length > 0.001:
				travel = minf(travel, maxf(0.0, (start.distance_to(hit as Vector3) - 0.02) / length))
	if delta > 0.0:
		_camera_stair_final_drop_m = drop if drop > 0.001 else 0.0
		travel = minf(travel, 1.0 - (1.0 - _camera_stair_final_travel) * recover)
		_camera_stair_final_travel = travel if travel < 0.999 else 1.0
	var safe := focus.lerp(lowered, travel)
	if not safe.is_equal_approx(desired):
		camera.global_position = safe
		if safe.distance_squared_to(focus) > 0.01 and (safe - focus).slide(Vector3.UP).length_squared() > 0.0001:
			camera.look_at(focus, Vector3.UP)


func _camera_room_ceiling_limit(room: DungeonRoom3D) -> float:
	if room == null or not room.has_meta("room_ceiling_bottom_m"):
		return INF
	var room_bottom := float(room.get_meta("room_ceiling_bottom_m"))
	var roof_y := (room.get_authored_layout_world_transform() * (Vector3.UP * room_bottom)).y
	return roof_y - CAMERA_STAIR_SLAB_CLEARANCE_M


func _clamp_camera_below_room_ceiling() -> void:
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null:
		room = _secret_branch_room_ids.get(_current_room_id) as DungeonRoom3D
	var current := player.camera.global_position
	var maximum_y := _camera_room_ceiling_limit(room)
	if current.y > maximum_y:
		player.camera.global_position = Vector3(current.x, maximum_y, current.z)


## 入场专用。复用当前封顶房的玩法限位，不改普通叙事镜头的碰撞规则。
func constrain_expedition_entry_camera_position(desired: Vector3) -> Vector3:
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	var maximum_y := _camera_room_ceiling_limit(room)
	if maximum_y == INF:
		return desired
	if _uses_room_view_curtain():
		desired = _position_inside_flow_camera_room(desired, room)
	desired.y = minf(desired.y, maximum_y)
	return desired


func _constrain_camera_feedback_offset(origin: Vector3, offset: Vector3) -> Vector3:
	if offset.length_squared() < 0.000001:
		return Vector3.ZERO
	var sphere := SphereShape3D.new()
	sphere.radius = 0.18
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.motion = offset
	query.collision_mask = CAMERA_WALL_COLLISION_MASK
	query.collide_with_areas = false
	query.exclude = [player.get_rid()]
	var fractions := get_world_3d().direct_space_state.cast_motion(query)
	return offset * maxf(0.0, fractions[0] - 0.02 / offset.length()) if fractions[0] < 1.0 else offset


## 房间归属切换时立即更新边界，避免镜头停在旧房间的幕墙背面。
const FLOW_CAMERA_ROOM_INSET_M := 0.55


## 门墙可能把相机夹到原焦点前侧。保留已算好的朝向，只限制最终位置。
func _clamp_flow_camera_into_room() -> void:
	if not _uses_room_view_curtain() or player == null or player.camera == null:
		return
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		return
	var current := player.camera.global_position
	var clamped := _position_inside_flow_camera_room(current, room)
	if not clamped.is_equal_approx(current):
		player.camera.global_position = clamped


func _position_inside_flow_camera_room(point: Vector3, room: DungeonRoom3D) -> Vector3:
	var dims := room.get_dimensions()
	if dims.x <= 0.0 or dims.y <= 0.0:
		return point
	var footprint := _room_view_curtain_footprint(room, dims)
	var inset := Vector2.ONE * FLOW_CAMERA_ROOM_INSET_M
	var lower := (footprint.position + inset).min(footprint.get_center())
	var upper := (footprint.end - inset).max(footprint.get_center())
	return Vector3(clampf(point.x, lower.x, upper.x), point.y, clampf(point.z, lower.y, upper.y))


## 调试面板的镜头姿态偏移：俯仰圆轴（绕角色水平轴）+ 世界空间整体平移。
## 两条镜头分支走完各自的基准姿态后统一调用，因此远征02 与其余场景行为一致。
## 全部是运行期量：只写 camera 节点，不落盘、不改玩家朝向/移动。
func _apply_debug_camera_pose_adjustments(look_target: Vector3) -> void:
	if player == null or player.camera == null:
		return
	var pitch_deg := _read_debug_camera_pitch_offset_deg()
	var pan := _read_debug_camera_pan_offset()
	if is_zero_approx(pitch_deg) and pan.is_zero_approx():
		return
	var pivot := look_target
	var camera_position := player.camera.global_position
	if not is_zero_approx(pitch_deg):
		camera_position = _orbit_point_about_pivot(camera_position, pivot, pitch_deg)
	if not pan.is_zero_approx():
		camera_position += pan
		pivot += pan
	player.camera.global_position = camera_position
	player.camera.look_at(pivot, Vector3.UP)


## 以 pivot 为圆心、保持半径不变，把 point 绕「水平轴」转过 pitch_delta_deg。
## 正角 = 抬高（镜头变高、水平距离变近 = 更俯视），负角 = 压低（趋近平视）。
## 极角夹在 3°~88°，避免正上方/正水平的退化姿态导致 look_at 抖动。
func _orbit_point_about_pivot(point: Vector3, pivot: Vector3, pitch_delta_deg: float) -> Vector3:
	var offset := point - pivot
	var horizontal := Vector2(offset.x, offset.z)
	var horizontal_distance := horizontal.length()
	var radius := sqrt(offset.y * offset.y + horizontal_distance * horizontal_distance)
	if radius <= 0.0001 or horizontal_distance <= 0.0001:
		return point
	var polar := clampf(
		atan2(offset.y, horizontal_distance) + deg_to_rad(pitch_delta_deg),
		deg_to_rad(3.0),
		deg_to_rad(88.0)
	)
	var new_horizontal_distance := radius * cos(polar)
	var new_height := radius * sin(polar)
	var planar := horizontal.normalized()
	return pivot + Vector3(
		planar.x * new_horizontal_distance,
		new_height,
		planar.y * new_horizontal_distance
	)


func _read_debug_camera_pitch_offset_deg() -> float:
	if player == null or not player.has_method("get_debug_camera_pitch_offset_deg"):
		return 0.0
	return float(player.call("get_debug_camera_pitch_offset_deg"))


func _read_debug_camera_pan_offset() -> Vector3:
	if player == null or not player.has_method("get_debug_camera_pan_offset"):
		return Vector3.ZERO
	var value: Vector3 = player.call("get_debug_camera_pan_offset")
	return value


func _read_debug_camera_trailing_offset_m() -> float:
	if player == null or not player.has_method("get_debug_camera_trailing_offset_m"):
		return 0.0
	return float(player.call("get_debug_camera_trailing_offset_m"))


func _read_debug_camera_yaw_offset_deg() -> float:
	if player == null or not player.has_method("get_debug_camera_yaw_offset_deg"):
		return 0.0
	return float(player.call("get_debug_camera_yaw_offset_deg"))


func _has_camera_presentation_override() -> bool:
	# 剧情摄影机：与主菜单 / 设施菜单同坐標 —— 同样是一个「可查询的接管方」
	# （这里是查询短路，真源在 NarrativeDirector.is_camera_override_active()）。
	if (
		NarrativeDirector != null
		and NarrativeDirector.has_method("is_camera_override_active")
		and bool(NarrativeDirector.is_camera_override_active())
	):
		return true
	if (
		_main_entry_screen != null
		and is_instance_valid(_main_entry_screen)
		and _main_entry_screen.has_method("is_camera_override_active")
		and bool(_main_entry_screen.call("is_camera_override_active"))
	):
		return true
	return (
		_active_facility_menu != null
		and is_instance_valid(_active_facility_menu)
		and _active_facility_menu.has_method("is_camera_override_active")
		and bool(_active_facility_menu.call("is_camera_override_active"))
	)


## 剧情镜头使用正式场景碰撞。普通取景以脚点上方为扫球中心；
## 已给出精确视觉焦点的近景不再抬高，否则贴近面罩时会被上方几何推离目标。
func constrain_narrative_camera_pose(desired: Transform3D, focus: Vector3, precise_focus := false) -> Transform3D:
	var sphere := SphereShape3D.new()
	sphere.radius = .14 if precise_focus else .32
	var start := focus if precise_focus else focus + Vector3.UP * .9
	var motion := desired.origin - start
	if motion.length_squared() < .0001:
		return desired
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, start)
	query.motion = motion
	query.collision_mask = CAMERA_WALL_COLLISION_MASK
	query.collide_with_areas = false
	if player != null:
		query.exclude = [player.get_rid()]
	var fractions := get_world_3d().direct_space_state.cast_motion(query)
	if fractions[0] >= 1.0:
		return desired
	var fraction := maxf(0.0, fractions[0] - .06 / motion.length())
	var safe := desired
	safe.origin = start + motion * fraction
	if safe.origin.distance_squared_to(start) > .0001:
		safe = safe.looking_at(start, Vector3.UP)
	return safe


## 固定高度平移沿相机自身的水平移动段避障，不从楼下演员朝相机扫球。
## 后者会在跨阁楼的视线上命中楼板并将机位压低，造成穿帮。
func constrain_narrative_camera_slide(origin: Vector3, desired: Vector3) -> Vector3:
	var motion := (desired - origin).slide(Vector3.UP)
	if motion.length_squared() <= 0.000001:
		return origin
	var sphere := SphereShape3D.new()
	sphere.radius = 0.32
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.motion = motion
	query.collision_mask = CAMERA_WALL_COLLISION_MASK
	query.collide_with_areas = false
	if is_instance_valid(player):
		query.exclude = [player.get_rid()]
	var fractions := get_world_3d().direct_space_state.cast_motion(query)
	var fraction := 1.0 if fractions[0] >= 1.0 else maxf(0.0, fractions[0] - 0.06 / motion.length())
	return origin + motion * fraction


func is_south_wall_camera_enabled() -> bool:
	return GraphicsSettingsManager.is_debug_south_wall_camera_enabled(
		is_expedition(), get_expedition_level_id() if is_expedition() else ""
	)


func set_debug_south_wall_camera_enabled(enabled: bool) -> void:
	GraphicsSettingsManager.set_debug_south_wall_camera_enabled(
		is_expedition(), enabled, get_expedition_level_id() if is_expedition() else ""
	)


func _update_camera_lower_wall_lift(delta: float, refresh_probe: bool = true) -> void:
	# 停用时沿原速率回到当前场景的基准。
	if not is_south_wall_camera_enabled():
		_camera_lower_wall_detected = false
		_camera_lower_wall_distance_m = -1.0
		_camera_lower_wall_retract_active = false
		_camera_wall_look_direction = Vector3.ZERO
		player.camera_feedback.set_look_blocked_direction(Vector3.ZERO)
		_camera_lift_target_m = 0.0
		_camera_trailing_target_m = _camera_profile_trailing_current_m
		var lift_blend := 1.0 - exp(-CAMERA_LOWER_WALL_LIFT_FALL_RATE * maxf(delta, 0.0))
		_camera_lift_current_m = lerpf(_camera_lift_current_m, 0.0, lift_blend)
		if absf(_camera_lift_current_m) <= 0.001:
			_camera_lift_current_m = 0.0
		var trail_blend := 1.0 - exp(-CAMERA_LOWER_WALL_EXTEND_RATE * maxf(delta, 0.0))
		_camera_trailing_current_m = lerpf(
			_camera_trailing_current_m, _camera_profile_trailing_current_m, trail_blend
		)
		if (
			absf(_camera_trailing_current_m - _camera_profile_trailing_current_m) <= 0.001
		):
			_camera_trailing_current_m = _camera_profile_trailing_current_m
		return
	# 开门只改变通行碰撞，不得全局跳过后墙探针；否则角色站在开放的
	# 门附近时，同一小房间处于镜头后方的水平墙也会被错误忽略。
	if refresh_probe:
		_camera_lower_wall_distance_m = _find_lower_camera_wall_distance()
		_camera_lower_wall_detected = _camera_lower_wall_distance_m >= 0.0
	_camera_lift_target_m = 0.0
	_camera_trailing_target_m = _camera_profile_trailing_current_m
	if _camera_lower_wall_detected:
		var lift_ratio := clampf(
			(
				CAMERA_LOWER_WALL_PROBE_LENGTH_M
				- _camera_lower_wall_distance_m
			) / CAMERA_LOWER_WALL_LIFT_BLEND_DISTANCE_M,
			0.0,
			1.0
		)
		lift_ratio = smoothstep(0.0, 1.0, lift_ratio)
		_camera_lift_target_m = CAMERA_LOWER_WALL_LIFT_MAX_M * lift_ratio
	# 只退到墙内侧仍会让窄楼梯间的墙占满视锥。墙进入默认镜头通道后，
	# 沿固定后方轴收至角色正上方附近，保证整个视锥也回到墙内侧。
	# Enter at the original distance; exit farther away so tiny position/probe
	# fluctuations cannot alternate retract/extend and unlock south look each tick.
	var retract_threshold := _camera_lower_wall_retract_trigger_m()
	if _camera_lower_wall_retract_active:
		retract_threshold += CAMERA_LOWER_WALL_RETRACT_EXIT_MARGIN_M
	_camera_lower_wall_retract_active = (
		_camera_lower_wall_detected and _camera_lower_wall_distance_m < retract_threshold
	)
	if _camera_lower_wall_retract_active:
		_camera_trailing_target_m = CAMERA_LOWER_WALL_MIN_TRAILING_M
		_camera_wall_look_direction = _camera_profile_trailing_direction()
		if is_finite(_camera_door_plane_z) and _camera_lower_wall_distance_m <= 0.6:
			_camera_trailing_current_m = _camera_trailing_target_m
			_camera_lift_current_m = _camera_lift_target_m
	var response_rate := (
		CAMERA_LOWER_WALL_LIFT_RISE_RATE
		if _camera_lift_target_m > _camera_lift_current_m
		else CAMERA_LOWER_WALL_LIFT_FALL_RATE
	)
	var blend := 1.0 - exp(-response_rate * maxf(delta, 0.0))
	_camera_lift_current_m = lerpf(
		_camera_lift_current_m,
		_camera_lift_target_m,
		blend
	)
	if absf(_camera_lift_current_m - _camera_lift_target_m) <= 0.001:
		_camera_lift_current_m = _camera_lift_target_m
	var trailing_rate := (
		CAMERA_LOWER_WALL_RETRACT_RATE
		if _camera_trailing_target_m < _camera_trailing_current_m
		else CAMERA_LOWER_WALL_EXTEND_RATE
	)
	var trailing_blend := 1.0 - exp(-trailing_rate * maxf(delta, 0.0))
	_camera_trailing_current_m = lerpf(
		_camera_trailing_current_m,
		_camera_trailing_target_m,
		trailing_blend
	)
	if (
		absf(_camera_trailing_current_m - _camera_trailing_target_m)
		<= 0.001
	):
		_camera_trailing_current_m = _camera_trailing_target_m
	# Recovery is part of the wall-camera mode. Do not let the mouse immediately
	# run toward the wall while the base camera is still extending from overhead.
	if (
		not _camera_lower_wall_retract_active
		and absf(_camera_trailing_current_m - _camera_profile_trailing_current_m)
			<= CAMERA_WALL_LOOK_RELEASE_TRAILING_EPSILON_M
		and absf(_camera_lift_current_m - _camera_lift_target_m)
			<= CAMERA_WALL_LOOK_RELEASE_LIFT_EPSILON_M
	):
		_camera_wall_look_direction = Vector3.ZERO
	player.camera_feedback.set_look_blocked_direction(_camera_wall_look_direction)


func _find_lower_camera_wall_distance() -> float:
	_camera_door_plane_z = INF
	if player == null or not player.is_inside_tree():
		return -1.0
	var trailing := _camera_profile_trailing_direction()
	var lateral := _camera_profile_right_direction()
	var space_state := get_world_3d().direct_space_state
	var nearest_distance := INF
	for lateral_offset_value in CAMERA_LOWER_WALL_PROBE_LATERAL_OFFSETS_M:
		var lateral_offset := lateral * float(lateral_offset_value)
		var probe_origin := (
			player.global_position
			+ Vector3.UP * CAMERA_LOWER_WALL_PROBE_HEIGHT_M
			+ trailing * CAMERA_LOWER_WALL_PROBE_START_M
			+ lateral_offset
		)
		var probe_end := (
			player.global_position
			+ Vector3.UP * CAMERA_LOWER_WALL_PROBE_HEIGHT_M
			+ trailing * CAMERA_LOWER_WALL_PROBE_LENGTH_M
			+ lateral_offset
		)
		var ray_from := probe_origin
		var excluded: Array[RID] = []
		if player is CollisionObject3D:
			excluded.append((player as CollisionObject3D).get_rid())
		for _hit_index in range(CAMERA_LOWER_WALL_MAX_RAY_HITS):
			var query := PhysicsRayQueryParameters3D.create(
				ray_from,
				probe_end,
				CAMERA_WALL_COLLISION_MASK,
				excluded
			)
			query.collide_with_areas = false
			query.hit_from_inside = true
			var hit := space_state.intersect_ray(query)
			if hit.is_empty():
				break
			var collider := hit.get("collider") as Node
			var hit_position := hit.get("position", ray_from) as Vector3
			if _is_camera_lower_wall(collider):
				var planar_offset := hit_position - player.global_position
				planar_offset.y = 0.0
				if collider.get_meta("camera_snap_at_threshold", false) and planar_offset.dot(trailing) <= nearest_distance:
					_camera_door_plane_z = (collider as Node3D).global_position.z
				nearest_distance = minf(
					nearest_distance,
					maxf(0.0, planar_offset.dot(trailing))
				)
				break
			if collider is CollisionObject3D:
				excluded.append((collider as CollisionObject3D).get_rid())
			var remaining_direction := ray_from.direction_to(probe_end)
			if remaining_direction.is_zero_approx():
				break
			ray_from = hit_position + remaining_direction * 0.03
	return nearest_distance if is_finite(nearest_distance) else -1.0


func _update_camera_stair_slab_drop(
	delta: float,
	refresh_probe: bool = true
) -> void:
	if _flow_rules_active:
		# 同上：远征03 不做"楼板/天花板压镜头"。单层 flow 关卡本来也碰不到楼板，
		# 但把探针一并关掉可以省掉每帧的射线，且彻底切断这条自动改镜头的路径。
		_camera_stair_slab_detected = false
		_camera_stair_slab_drop_target_m = 0.0
		var slab_blend := 1.0 - exp(-CAMERA_STAIR_SLAB_RECOVER_RATE * maxf(delta, 0.0))
		_camera_stair_slab_drop_current_m = lerpf(
			_camera_stair_slab_drop_current_m, 0.0, slab_blend
		)
		if absf(_camera_stair_slab_drop_current_m) <= 0.001:
			_camera_stair_slab_drop_current_m = 0.0
		return
	var desired_height_m := _camera_profile_height_current_m + _camera_lift_current_m
	if refresh_probe:
		_camera_stair_slab_clearance_height_m = (
			_find_stair_slab_camera_clearance_height(desired_height_m)
		)
		_camera_stair_slab_detected = (
			_camera_stair_slab_clearance_height_m >= 0.0
		)
	_camera_stair_slab_drop_target_m = 0.0
	if _camera_stair_slab_detected:
		_camera_stair_slab_drop_target_m = maxf(
			0.0,
			desired_height_m - _camera_stair_slab_clearance_height_m
		)
	# 进入楼板时立即向下夹紧，绝不让一帧平滑插值把镜头留在碰撞内部；
	# 离开楼板后才缓慢恢复默认高度，避免楼梯出口处突然弹镜。
	if _camera_stair_slab_drop_target_m > _camera_stair_slab_drop_current_m:
		_camera_stair_slab_drop_current_m = _camera_stair_slab_drop_target_m
	else:
		var blend := 1.0 - exp(
			-CAMERA_STAIR_SLAB_RECOVER_RATE * maxf(delta, 0.0)
		)
		_camera_stair_slab_drop_current_m = lerpf(
			_camera_stair_slab_drop_current_m,
			_camera_stair_slab_drop_target_m,
			blend
		)
		if (
			absf(
				_camera_stair_slab_drop_current_m
				- _camera_stair_slab_drop_target_m
			) <= 0.001
		):
			_camera_stair_slab_drop_current_m = _camera_stair_slab_drop_target_m


func _find_stair_slab_camera_clearance_height(
	desired_height_m: float
) -> float:
	if player == null or not player.is_inside_tree():
		return -1.0
	var probe_start_y := (
		player.global_position.y + CAMERA_STAIR_SLAB_PROBE_START_HEIGHT_M
	)
	var probe_end_y := player.global_position.y + desired_height_m
	if probe_end_y <= probe_start_y + 0.01:
		return -1.0
	var camera_planar_position := _camera_profile_planar_position()
	var camera_right := _camera_profile_right_direction()
	var space_state := get_world_3d().direct_space_state
	var allowed_height_m := INF
	for offset_value in CAMERA_STAIR_SLAB_LATERAL_OFFSETS_M:
		var offset := camera_right * float(offset_value)
		var probe_start := Vector3(
			camera_planar_position.x + offset.x,
			probe_start_y,
			camera_planar_position.z + offset.z
		)
		var probe_end := Vector3(
			probe_start.x,
			probe_end_y,
			probe_start.z
		)
		var ray_from := probe_start
		var excluded: Array[RID] = []
		if player is CollisionObject3D:
			excluded.append((player as CollisionObject3D).get_rid())
		for _hit_index in range(CAMERA_STAIR_SLAB_MAX_RAY_HITS):
			var query := PhysicsRayQueryParameters3D.create(
				ray_from,
				probe_end,
				CAMERA_WALL_COLLISION_MASK,
				excluded
			)
			query.collide_with_areas = false
			query.hit_back_faces = true
			query.hit_from_inside = true
			var hit := space_state.intersect_ray(query)
			if hit.is_empty():
				break
			var collider := hit.get("collider") as Node
			var hit_position := hit.get("position", ray_from) as Vector3
			if _is_camera_overhead_slab(collider):
				# 玩家站在代理顶面时，身后的上坡梯面可能在角色上方形成
				# 假天花板。只有玩家确实位于楼梯代理下方时才垂直夹镜。
				if _is_player_on_or_above_camera_stair_slab(collider):
					if collider is CollisionObject3D:
						excluded.append((collider as CollisionObject3D).get_rid())
					var skipped_direction := ray_from.direction_to(probe_end)
					if skipped_direction.is_zero_approx():
						break
					ray_from = hit_position + skipped_direction * 0.03
					continue
				allowed_height_m = minf(
					allowed_height_m,
					clampf(
						hit_position.y
							- player.global_position.y
							- CAMERA_STAIR_SLAB_CLEARANCE_M,
						CAMERA_STAIR_SLAB_MIN_HEIGHT_M,
						desired_height_m
					)
				)
				break
			if collider is CollisionObject3D:
				excluded.append((collider as CollisionObject3D).get_rid())
			var remaining_direction := ray_from.direction_to(probe_end)
			if remaining_direction.is_zero_approx():
				break
			ray_from = hit_position + remaining_direction * 0.03
	return allowed_height_m if is_finite(allowed_height_m) else -1.0


func _is_camera_overhead_slab(collider: Node) -> bool:
	if collider == null:
		return false
	# 竖直夹镜的两种来源，共用同一套逻辑：
	#   ① `camera_stair_slab`  —— 楼梯的上下两跑斜楼板（原有）
	#   ② `camera_ceiling_occluder` —— 房间顶盖（远征关卡02 的 3m 矮层）
	# 顶盖不是楼梯件，不该借①的名字；两者都必须由**生成组件显式标记**，
	# 不得按节点名猜（历史教训：泛化名字会把护栏、走廊端面一起卷进来）。
	return (
		bool(collider.get_meta("camera_stair_slab", false))
		or bool(collider.get_meta("camera_ceiling_occluder", false))
	)


func _is_player_on_or_above_camera_stair_slab(collider: Node) -> bool:
	if player == null or collider == null:
		return false
	var collision: CollisionShape3D = null
	if collider is CollisionShape3D:
		collision = collider as CollisionShape3D
	else:
		for value in collider.find_children("*", "CollisionShape3D", true, false):
			collision = value as CollisionShape3D
			if collision != null:
				break
	if collision == null:
		return false
	var box := collision.shape as BoxShape3D
	if box == null:
		return false
	var player_local_y := collision.to_local(player.global_position).y
	return (
		player_local_y
		>= box.size.y * 0.5 - CAMERA_STAIR_SLAB_TOP_SURFACE_TOLERANCE_M
	)


func _is_camera_lower_wall(collider: Node) -> bool:
	if collider == null:
		return false
	# 不能再根据泛化名称把东西墙、楼梯护栏和走廊端面都当成后墙。
	# 生成组件必须显式标记；射线方向随玩家朝向变化，因此南北共享墙
	# 都可成为镜头后墙，东西墙则不参与抬高/收镜。
	return bool(collider.get_meta("camera_lower_wall", false))


func _install_player_occlusion_silhouette() -> void:
	if player == null or player.avatar == null:
		return
	_player_occlusion_material = _make_player_occlusion_material()
	for node in player.avatar.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		# A depth-tested muzzle beam must not inherit the through-wall character outline.
		if geometry == null or geometry.get_meta("skip_player_occlusion_silhouette", false):
			continue
		_player_occlusion_meshes.append(geometry)
		_player_original_overlays[geometry] = geometry.material_overlay


func _make_player_occlusion_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(0.10, 0.88, 1.0, 0.52)
	material.emission_enabled = true
	material.emission = Color(0.04, 0.72, 1.0)
	material.emission_energy_multiplier = 1.8
	material.no_depth_test = true
	material.render_priority = 120
	return material


func _warm_loading_occlusion_overlay(camera: Camera3D) -> Dictionary:
	var report := {"applicable": true, "completed": false, "reason": "not_started", "frames": 0,
		"restored": false, "same_material": false}
	if DisplayServer.get_name() == "headless":
		report["reason"] = "headless_no_render"
		return report
	if player == null or camera == null or _player_occlusion_material == null or _player_occlusion_meshes.is_empty():
		report["reason"] = "missing_visuals"
		return report
	var camera_transform := camera.transform
	var player_transform := player.transform
	var player_visible := player.visible
	var player_mode := player.process_mode
	var player_velocity := player.velocity
	var saved_nodes: Array = []
	var stack: Array[Node] = [player]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		saved_nodes.append([node, node.process_mode, node.transform if node is Node3D else null,
			node.visible if node is Node3D else null])
		node.process_mode = Node.PROCESS_MODE_DISABLED
	var saved_overlays: Array = []
	for geometry in _player_occlusion_meshes:
		if is_instance_valid(geometry):
			saved_overlays.append([geometry, geometry.material_overlay])
			geometry.material_overlay = _player_occlusion_material
	var material_rid := _player_occlusion_material.get_rid()
	player.visible = true
	camera.global_position = player.global_position + Vector3(0, 2, 4)
	camera.look_at(player.global_position + Vector3.UP * 0.8)
	var frames_before := Engine.get_frames_drawn()
	for _i in 3:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		report["frames"] += 1
	for entry: Array in saved_overlays:
		(entry[0] as GeometryInstance3D).material_overlay = entry[1]
	camera.transform = camera_transform
	player.transform = player_transform
	player.visible = player_visible
	player.velocity = player_velocity
	for entry: Array in saved_nodes:
		if entry[0] is Node3D:
			(entry[0] as Node3D).transform = entry[2]
			(entry[0] as Node3D).visible = entry[3]
		(entry[0] as Node).process_mode = entry[1]
	report["same_material"] = _player_occlusion_material.get_rid() == material_rid
	report["restored"] = camera.transform == camera_transform and player.transform == player_transform and player.visible == player_visible and player.process_mode == player_mode and player.velocity == player_velocity
	for entry: Array in saved_overlays:
		if (entry[0] as GeometryInstance3D).material_overlay != entry[1]:
			report["restored"] = false
	for entry: Array in saved_nodes:
		if (entry[0] as Node).process_mode != entry[1]:
			report["restored"] = false
		if entry[0] is Node3D and ((entry[0] as Node3D).transform != entry[2] or (entry[0] as Node3D).visible != entry[3]):
			report["restored"] = false
	report["frames_drawn_before"] = frames_before
	report["frames_drawn_after"] = Engine.get_frames_drawn()
	report["completed"] = report["frames"] == 3 and Engine.get_frames_drawn() > frames_before and report["same_material"] and report["restored"]
	report["reason"] = "" if report["completed"] else "draw_or_restore_not_confirmed"
	return report


func _update_camera_occlusion_silhouette() -> void:
	if player == null or player.camera == null or not player.camera.is_inside_tree():
		_set_player_occlusion_silhouette(false)
		return
	var space_state := get_world_3d().direct_space_state
	var camera_origin := player.camera.global_position
	_camera_blocked_ray_count = 0
	var excluded: Array[RID] = []
	if player is CollisionObject3D:
		excluded.append((player as CollisionObject3D).get_rid())
	for target_offset in CAMERA_OCCLUSION_RAY_OFFSETS:
		var ray_to: Vector3 = (
			player.global_position
			+ Vector3(0.0, 0.72, 0.0)
			+ (target_offset as Vector3)
		)
		var query := PhysicsRayQueryParameters3D.create(
			camera_origin,
			ray_to,
			1,
			excluded
		)
		query.collide_with_areas = false
		if not space_state.intersect_ray(query).is_empty():
			_camera_blocked_ray_count += 1
	_set_player_occlusion_silhouette(
		_camera_blocked_ray_count >= CAMERA_OCCLUSION_MIN_BLOCKED_RAYS
	)


func _set_player_occlusion_silhouette(enabled: bool) -> void:
	if _player_occluded == enabled:
		return
	_player_occluded = enabled
	for geometry in _player_occlusion_meshes:
		if not is_instance_valid(geometry):
			continue
		geometry.material_overlay = (
			_player_occlusion_material
			if enabled
			else _player_original_overlays.get(geometry) as Material
		)


func _build_records() -> void:
	_records.clear()
	_descent_side_sequence.clear()
	_edge_side_by_key.clear()
	_edge_door_sides_by_key.clear()
	_declared_edges.clear()
	_open_passage_edges.clear()
	_edge_kind_by_key.clear()
	_room_floor_index.clear()
	_floor_room_ids.clear()
	_floor_layout_templates.clear()
	_floor_plan_snapshots.clear()
	_floor_seed_gate_edges.clear()
	_vertical_arrival_open.clear()
	_generated_floor_indices.clear()
	_floor_plan_commit_reasons.clear()
	_floor_layout_plan_conflicts.clear()
	_planned_floor_indices.clear()
	_boss_descent_gate_edges.clear()
	_airlock_front_edges.clear()
	_expedition_entry_gate_edges.clear()
	_level_elevator_edge = ""

	if is_expedition():
		_build_expedition_records()
		return

	var core_center := Vector3(
		TOWER_GEOMETRY.CORE_CENTER_XZ.x,
		0.0,
		TOWER_GEOMETRY.CORE_CENTER_XZ.y
	)
	_append_tower_record(
		"start", "START", "rooftop", core_center, "", 0, "rooftop",
		Vector2.ZERO, ["north", "south", "east"]
	)
	_append_tower_record(
		"facility", "FACILITY", "floor",
		Vector3(0.0, -FLOOR_HEIGHT, 5.0),
		"start", 1, "facility", Vector2(30.0, 30.0)
	)
	_declare_edge("start", "facility", "vertical", "west", "west", "west")
	_descent_side_sequence.append("west")

	_regenerate_floor_plans_for_current_seed()
	# 初始只创建98层15×15入口安全屋。预置前门目标，保证壳体生成时门洞完整，
	# 但Hub节点和通道在到达门打开之前都不存在。
	var first_plan := _floor_plan_snapshots.get(2, {}) as Dictionary
	var first_entry := _plan_spec(first_plan, "entry")
	var first_hub := _plan_spec(first_plan, "hub")
	_append_plan_room_record(first_plan, first_entry, "facility")
	var entry_record := _find_record(str(first_entry.get("id", "")))
	var front_direction := _direction_between(
		entry_record.get("position", Vector3.ZERO) as Vector3,
		_plan_world_position(first_plan, first_hub)
	)
	(entry_record["doors"] as Array).append(front_direction)
	(entry_record["door_targets"] as Dictionary)[front_direction] = str(first_hub.get("id", ""))
	var first_vertical_edge := _edge_key("facility", str(first_entry.get("id", "")))
	_declare_edge("facility", str(first_entry.get("id", "")), "vertical", "east", "east", "east")
	_floor_seed_gate_edges[first_vertical_edge] = 2
	_descent_side_sequence.append("east")
	_validate_floor_layout_plans()


func _build_expedition_records() -> void:
	# 远征关卡不含 100F 天台、99F 基地与任何楼梯：入口安全房即起点，
	# 同一显示楼面使用固定物理索引 0；逐层替换整个物理楼层。
	if _expedition_display_floor_number < 0:
		_select_expedition_display_floor()
	# 复用 Dungeon3D 的 start 兼容位，避免重写上层房间索引逻辑。
	_regenerate_floor_plans_for_current_seed()
	var plan := _floor_plan_snapshots.get(EXPEDITION_LAYER_INDEX, {}) as Dictionary
	if plan.is_empty() or not bool(plan.get("valid", false)):
		_mark_expedition_bootstrap_failed(
			"远征单层规划为空或校验失败: %s" % str(plan.get("validation_errors", []))
		)
		return
	var entry_spec := _plan_spec(plan, "entry")
	# 主路首段可以是走廊；旧计划没有主路清单时保留原入口。
	var main_keys := plan.get("main_path_keys", []) as Array
	var first_main := _plan_spec(plan, str(main_keys[0]) if not main_keys.is_empty() else "room_01")
	# flow 关卡判定要早于任何门策略查询（`_door_policies_for_record` 在建房间时就会用到）。
	_flow_rules_active = str(plan.get("mode", "")) == "flow"
	# 普通门和清房掉落由关卡计划配置；旧 economy.room_keys_enabled 不再参与运行。
	_plan_door_policy = (plan.get("door_policy", {}) as Dictionary).duplicate(true)
	if not _plan_door_policy.is_empty():
		_plan_door_policy["requires_key"] = false
	configure_clear_drops(plan.get("clear_drops", {}) as Dictionary)
	var source_plan := LevelPlanLoader.load_level_plan(get_expedition_level_id())
	_flow_barks = (source_plan.get("flow_barks", []) as Array).duplicate(true)
	var story_key := MainStoryProgress.key_for_level(get_expedition_level_id())
	_flow_bark_first_run = not story_key.is_empty() and MainStoryProgress.key_state(BaseManager.get_main_story_snapshot(), story_key) == MainStoryProgress.STATE_NOT_ACQUIRED
	_clear_drop_plans.clear()
	if _runtime_restore_snapshot.is_empty():
		for spec: Dictionary in plan.get("rooms", []):
			var room_id := str(spec.get("id", ""))
			if not room_id.is_empty():
				spec["clear_drop_plan"] = _clear_drop_service.roll_room_drop(room_id, "boss" if str(spec.get("type", "")) == "BOSS" or str(spec.get("role", "")) == "boss" else "content", run_seed)
				_clear_drop_plans[room_id] = (spec["clear_drop_plan"] as Dictionary).duplicate(true)
	# 普通房间钥匙已整体退役；旧存档字段不恢复。
	_room_key_count = 0
	if (
		entry_spec.is_empty()
		or first_main.is_empty()
		or str(entry_spec.get("id", "")).is_empty()
		or str(first_main.get("id", "")).is_empty()
	):
		_mark_expedition_bootstrap_failed("远征规划缺少入口安全房或主路首段")
		return
	# 关卡级怪物规则（数值绝对覆盖 + AI 手感参数）：与 plan 同寿命，切关/重建时整段替换。
	# 未写本段的关卡得到空字典 ⇒ 数值与 AI 全部走原常量，行为逐字不变。
	set_monster_rules(plan.get("monster_rules", {}) as Dictionary)
	# 关卡级怪物掉落表与当前 plan 同寿命。奖励协调器持有编译结果，切关/重建时整表替换，
	# 不塞进 MonsterInjector 静态状态，避免同进程多场景与测试之间串味。
	if _reward_coordinator != null:
		# 关卡级货币分档：与掉落表同寿命。**必须在 configure_level_drop_table 之后**——
		# `set_monster_rules` 早于本处执行，那时协调器可能还没建。
		_reward_coordinator.configure_level_currency(
			(plan.get("monster_rules", {}) as Dictionary).get("currency", {}) as Dictionary
		)
		var drop_report := _reward_coordinator.configure_level_drop_table(
			str(plan.get("level_id", get_expedition_level_id())),
			plan.get("monster_drop_table", {}) as Dictionary
		)
		if not bool(drop_report.get("ok", false)):
			push_error("[TowerDescent3D] 关卡怪物掉落表编译失败: %s" % str(drop_report.get("errors", [])))
	# 经济服务必须在 plan 的全部真实编成可见后配置；它不会读取余额或未来收益。
	configure_expedition_fate_economy(plan)
	# 规划里的房间 ID 已经就是 start / room_01..05 / extraction；入口房直接落成 start。
	_append_plan_room_record(plan, entry_spec, "")
	var entry_record := _find_record(str(entry_spec.get("id", "")))
	if entry_record.is_empty():
		_mark_expedition_bootstrap_failed("远征关卡入口安全房记录缺失")
		return
	# v007 安全房是 15×15 单一双门布局，两扇门必须互相垂直。前门指向 01 号房，
	# 另加一扇“传送抵达侧”的封闭气闸门：它不挂地图边、不参与房间拓扑、
	# 也不伪造一条可走路线，只负责补齐安全房造型与“退出战局”交互位。
	var front_direction := _direction_between(
		entry_record.get("position", Vector3.ZERO) as Vector3,
		_plan_world_position(plan, first_main)
	)
	var arrival_direction := _perpendicular_side(front_direction)
	(entry_record["doors"] as Array).append(arrival_direction)
	(entry_record["door_targets"] as Dictionary)[arrival_direction] = ""
	(entry_record["doors"] as Array).append(front_direction)
	(entry_record["door_targets"] as Dictionary)[front_direction] = str(first_main.get("id", ""))
	# 这扇「封闭抵达门」在 flow 关卡上还缺**门扇**。
	#
	# 程序化壳体只按端口建门扇（`_has_authoritative_door_ports()`），而这扇门不属于
	# 任何拓扑边、只在上面两行写进了 `doors`/`door_targets` —— 于是
	# `_get_configured_base_door_bindings()` 取 `get_door_node(side)` 拿到 null，
	# 「[E] 退出战局」整条交互静默消失。远征01 因为门画在静态美术 TSCN 里，绕过了这个坑。
	# 补一条**无目标端口**让它走正常门扇构建路径。
	if _flow_rules_active or bool(entry_record.get("procedural_shell", false)):
		_append_closed_arrival_door_port(entry_record, arrival_direction)
	# 入口门是固定交通接口：不清房、不耗钥匙、不弹命运卡，保证开局动线不会被锁死。
	# 其余 01→…→撤离 的门全部继承默认门策略，正常触发清房/钥匙/命运卡。
	var entry_gate_edge := _edge_key(str(entry_spec.get("id", "")), str(first_main.get("id", "")))
	_expedition_entry_gate_edges[entry_gate_edge] = EXPEDITION_LAYER_INDEX
	# 四角补 L 型墙角：直接引用塔楼 A 套 prp_corner_l_5m —— 该件的正式美术就是
	# 「通用房通用墙组件」两份刚性拼成的 L（见 DungeonRoom3D.SAFE_ROOM_CORNER_IDS）。
	# 只在远征置真，塔楼 98F 入口安全房保持 12 段直墙口径不变。
	entry_record["safe_room_corner_l"] = true
	_validate_floor_layout_plans()
	# 传送支线（支线秘密房间设计）：远征不走 Dungeon3D 的 `_generate_layout`，
	# `_finish_layout_connections` 那条链在这里不执行 —— 因此必须在此显式触发。
	# 位点坐标只依赖房间记录（position + custom_dimensions），不需要房间实例已就绪，
	# 所以放在 bootstrap 末尾即可；`_create_secret_branches` 自身幂等。
	_create_secret_branches()


## 给入口安全房补一扇「封闭抵达门」的端口（无目标、不参与拓扑）。
##
## 只补端口、不补边：它不连通任何房间，`connections` 里也不会出现它。
## 端口存在的唯一目的是让程序化壳体把这扇门扇建出来（`_build_door_for_port`），
## 从而让 `_get_configured_base_door_bindings()` 拿到节点、挂上「[E] 退出战局」。
##
## 为什么不能只写 `doors`：`_build_door()` 在 `_has_authoritative_door_ports()` 为真时
## 只认端口，`doors` 里多出来的方向一个门扇都不会建 —— 这就是 flow 关卡上这扇门
## 一直"存在却按不到"的原因。
func _append_closed_arrival_door_port(record: Dictionary, side: String) -> void:
	if side not in ["north", "south", "east", "west"]:
		return
	var dims := record.get("custom_dimensions", Vector2(15.0, 15.0)) as Vector2
	if dims.x <= 0.0 or dims.y <= 0.0:
		return
	var ports: Array = record.get("connection_ports", []) as Array
	# 该方向已被真门占用时不再补：同侧两门会与既有门洞重叠。
	for value in ports:
		if str((value as Dictionary).get("side", "")) == side:
			return
	var position := Vector2.ZERO
	var outward := Vector2.ZERO
	# 平面坐标口径与 `FloorPlanGenerator._room_local_port_position()` 完全一致：
	# north = −Z、south = +Z、west = −X、east = +X（y 是平面上的 Z）。
	var axis := "h"
	var line := dims.x
	match side:
		"north":
			position = Vector2(0.0, -dims.y * 0.5)
			outward = Vector2(0.0, -1.0)
		"south":
			position = Vector2(0.0, dims.y * 0.5)
			outward = Vector2(0.0, 1.0)
		"west":
			position = Vector2(-dims.x * 0.5, 0.0)
			outward = Vector2(-1.0, 0.0)
			axis = "v"
			line = dims.y
		"east":
			position = Vector2(dims.x * 0.5, 0.0)
			outward = Vector2(1.0, 0.0)
			axis = "v"
			line = dims.y
	ports.append({
		"port_id": "retreat_%s" % side,
		"target": "",
		"target_room_id": "",
		"side": side,
		"lane_m": 0.0,
		"wall_length_m": line,
		"position_m": [position.x, position.y],
		"outward": [outward.x, outward.y],
		"height_m": 0.0,
		"door_axis": axis,
		"door_line_m": line,
		"door_center_m": 0.0,
		"door_width_m": TOWER_GEOMETRY.DOOR_CLEAR_WIDTH_M,
		"open_passage": false,
	})
	record["connection_ports"] = ports


## 未带朝向字段的进行中旧战局继续使用旧版，绝不迁移其世界坐标。
## 新战局（没有恢复快照）使用北向版；其他关卡不受影响。
func _expedition_rotation_for_checkpoint(snapshot: Dictionary) -> int:
	if not _uses_database_layout():
		return 0
	if snapshot.is_empty():
		return 180
	return int((snapshot.get("world_state", {}) as Dictionary).get("expedition_global_rotation_deg", 0))


## New runs use the authored locks. Only an exact saved layout may opt into pre-lock geometry.
func _generate_expedition_plan_for_checkpoint(level_id: String, rotation: int, snapshot: Dictionary) -> Dictionary:
	var displayed_floor := _expedition_display_floor_number if _expedition_display_floor_number >= 0 else 0
	var plan := FLOOR_PLAN_GENERATOR.generate_from_level_plan(level_id, displayed_floor, run_seed, rotation)
	if snapshot.is_empty() or not bool(plan.get("entry_port_locks_applied", false)):
		return plan
	if bool(plan.get("valid", false)) and _expedition_saved_layout_matches_plan(snapshot, plan):
		return plan
	var legacy := FLOOR_PLAN_GENERATOR.generate_from_level_plan(level_id, displayed_floor, run_seed, rotation, false)
	if bool(legacy.get("valid", false)) and _expedition_saved_layout_matches_plan(snapshot, legacy):
		return legacy
	return plan


func _regenerate_floor_plans_for_current_seed() -> void:
	# 纯数据规划可提前计算和存档；场景节点只保留入口壳。
	# 新战局也走同一入口，确保 run_seed、layout_id 与实际路线同步换代。
	_floor_plan_snapshots.clear()
	_floor_layout_templates.clear()
	_planned_floor_indices.clear()
	_floor_layout_plan_conflicts.clear()
	if is_expedition():
		# 远征关卡是单层关卡：只生成一张固定拓扑 + 受约束随机的版图。
		# 关卡 id 由场景声明（见 get_expedition_level_id），不再写死成 expedition_01，
		# 否则新增关卡会静默套用远征关卡01 的房表。
		var expedition_level_id := get_expedition_level_id()
		var expedition_plan: Dictionary = {}
		var expedition_rotation := _expedition_rotation_for_checkpoint(_runtime_restore_snapshot)
		# 数据驱动接缝（05.2 §8 S3）：逐关卡开关，见 FloorPlanGenerator.data_driven_enabled()。
		# 该关卡的设计源声明了 runtime_enabled=true 才走这条路；否则原样回退内置房表 ——
		# 未登记的关卡行为与接入前一字不变（因此对既有存档零影响）。
		if FLOOR_PLAN_GENERATOR.data_driven_enabled(expedition_level_id):
			expedition_plan = _generate_expedition_plan_for_checkpoint(
				expedition_level_id, expedition_rotation, _runtime_restore_snapshot
			)
			if expedition_plan.is_empty():
				if _uses_database_layout() and (expedition_rotation != 0 or not expedition_non_boss_combat_enabled):
					push_warning(
						"[TowerDescent3D] 远征北向设计源不可用，拒绝回退内置房表: %s"
						% expedition_level_id
					)
				else:
					push_warning(
						"[TowerDescent3D] 远征设计源不可用，已回退内置房表: %s"
						% expedition_level_id
					)
		if expedition_plan.is_empty() and _uses_database_layout() and (expedition_rotation != 0 or not expedition_non_boss_combat_enabled):
			# 北向版没有可验证的内置降级版，拒绝静默进入随机朝向的旧七房地图。
			expedition_plan = {
				"valid": false, "rooms": [],
				"validation_errors": ["expedition_north_design_source_unavailable"],
			}
		if not expedition_plan.is_empty() and _expedition_supports_display_floor_switch():
			expedition_plan["floor_index"] = EXPEDITION_LAYER_INDEX
		if expedition_plan.is_empty():
			expedition_plan = FLOOR_PLAN_GENERATOR.generate_expedition({
				"run_seed": run_seed,
				"expedition_id": (
					expedition_run_id if not expedition_run_id.is_empty() else EXPEDITION_PLAN_KEY
				),
			})
		_floor_plan_snapshots[EXPEDITION_LAYER_INDEX] = expedition_plan.duplicate(true)
		_floor_layout_templates[EXPEDITION_LAYER_INDEX] = str(
			expedition_plan.get("layout_id", "")
		)
		_planned_floor_indices.append(EXPEDITION_LAYER_INDEX)
		if not bool(expedition_plan.get("valid", false)):
			for error_value in expedition_plan.get("validation_errors", []):
				_floor_layout_plan_conflicts.append(
					"expedition plan generator: %s" % str(error_value)
				)
		return
	# `deepest_displayed` 是 range 的**排他上界**（不是最深层号）：值为 97 时循环只产出
	# [98]（只留 98F），值为 84 时产出 [98..85]（原口径）。深度唯一由
	# `DEEPEST_PLANNED_FLOOR` 决定，改那一个常量即可。
	var deepest_displayed := DEEPEST_PLANNED_FLOOR - 1
	for displayed_floor_number in range(98, deepest_displayed, -1):
		var sequence_index := 99 - displayed_floor_number
		var physical_floor_index := sequence_index + 1
		var stair_side := "east" if sequence_index % 2 == 1 else "west"
		var plan: Dictionary = {}
		# 数据驱动接缝（05.2 §8 S3）：与远征同一开关，默认关闭。
		if FLOOR_PLAN_GENERATOR.data_driven_enabled(BATTLE_LEVEL_ID):
			plan = FLOOR_PLAN_GENERATOR.generate_from_level_plan(
				BATTLE_LEVEL_ID, displayed_floor_number, run_seed
			)
			if plan.is_empty():
				push_warning(
					"[TowerDescent3D] %dF 设计源不可用，已回退内置房表" % displayed_floor_number
				)
		if plan.is_empty():
			plan = FLOOR_PLAN_GENERATOR.generate({
				"run_seed": run_seed,
				"floor_number": displayed_floor_number,
				"floor_index": physical_floor_index,
				"sequence_index": sequence_index,
				"entry_side": stair_side,
				"boss_floor": displayed_floor_number % 5 == 0,
			})
		# 区块00「主人的办公室」接管 98F：用 Blender 摆位源的四房拓扑整层替换生成器房表。
		# 生成器仍先跑一遍 —— 入口房的锚点、exit_side、layout_id 都从它取，
		# 覆盖只换 rooms / 主路统计（见 Block00MasterOfficeLayout3D.build_plan_override）。
		# 摆位源不可用或自检失败时返回空字典，这里原样保留生成器结果（绝不静默换布局）。
		if (
			not force_standard_floor_plan_for_test
			and not plan.is_empty()
			and physical_floor_index == Block00MasterOfficeLayout3D.FLOOR_INDEX
			and displayed_floor_number == Block00MasterOfficeLayout3D.FLOOR_NUMBER
		):
			var block00_plan := Block00MasterOfficeLayout3D.build_plan_override(plan)
			if block00_plan.is_empty():
				push_warning(
					"[TowerDescent3D] %dF 区块00 摆位源不可用，已回退内置房表"
					% displayed_floor_number
				)
			else:
				plan = block00_plan
		_floor_plan_snapshots[physical_floor_index] = plan.duplicate(true)
		_floor_layout_templates[physical_floor_index] = str(plan.get("layout_id", ""))
		_planned_floor_indices.append(physical_floor_index)
		if not bool(plan.get("valid", false)):
			for error_value in plan.get("validation_errors", []):
				_floor_layout_plan_conflicts.append(
					"floor %d generator: %s" % [physical_floor_index, str(error_value)]
				)
func _plan_spec(plan: Dictionary, key: String) -> Dictionary:
	for value in plan.get("rooms", []):
		var spec := value as Dictionary
		if str(spec.get("key", "")) == key:
			return spec
	return {}


func _plan_world_position(plan: Dictionary, spec: Dictionary) -> Vector3:
	var planar := spec.get("position", Vector2.ZERO) as Vector2
	return Vector3(planar.x, -FLOOR_HEIGHT * float(int(plan.get("floor_index", 2))) + float(spec.get("floor_offset_m", 0.0)), planar.y)


## 远征房间静态布局场景（`f00_<runtime_room_id>_static_layout.tscn`）的路径。
##
## 目录按**关卡 id**派生，不写死。写死过一次（`EXPEDITION_PLAN_KEY` ⇒ `expedition_01`）：
## 远征02 从此拿不到自己的路径，静默回退到程序化生成，用 01 的组件库拼出了 02
## —— 画面上就是「进了 01 的素材」。
##
## 抽成**公开静态函数**是为了让验证探针直接调它，而不是各自复刻一遍拼接规则
## （复刻的探针测不到真身，这正是那条 bug 溜过去的原因）。
const SHARED_DATABASE_BOSS_LEVEL := "expedition_01"

## 00 is an exact layout replica; all other expeditions keep their own asset route.
static func _expedition_layout_level_id(level_id: String) -> String:
	return SHARED_DATABASE_BOSS_LEVEL if level_id == "expedition_00" else level_id


func _uses_database_layout() -> bool:
	return _expedition_layout_level_id(get_expedition_level_id()) == SHARED_DATABASE_BOSS_LEVEL


func _resolve_branch_level_id() -> String:
	return _expedition_layout_level_id(super())


func _on_secret_branch_room_entered(room: DungeonRoom3D, with_encounter: bool) -> void:
	super(room, with_encounter and expedition_secret_combat_enabled)


const SHARED_DATABASE_BOSS_FIELDS := ["boss_content_id", "boss_reinforcement_plan", "spawn_placements", "encounter"]


static func expedition_static_layout_path(
	level_id: String, runtime_room_id: String
) -> String:
	if level_id == "99" and runtime_room_id == "boss":
		level_id = SHARED_DATABASE_BOSS_LEVEL
	else:
		level_id = _expedition_layout_level_id(level_id)
	return (
		"res://assets/art/environments/tower_zones/expedition/runtime/"
		+ "room_instances/%s/" % level_id
		+ "f00_%s_static_layout.tscn" % runtime_room_id
	)


## 该锚点目录下是否已有「房型模板 + 复用键」烘焙美术（`runtime_rooms/*.tscn`）。
##
## 远征03 起，房间美术按复用键落盘，锚点 `f00_<room_id>_static_layout.tscn`
## **只作为目录锚点**参与拼路径（`RuntimeRoomArtSource.art_path()` 只取它的父目录），
## 文件本身不必存在。因此"锚点文件不存在"≠"没有美术"。
static func has_runtime_room_art(layout_path: String) -> bool:
	if layout_path.is_empty():
		return false
	var dir := DirAccess.open(layout_path.get_base_dir().path_join("runtime_rooms"))
	if dir == null:
		return false
	dir.list_dir_begin()
	var found := false
	while true:
		var entry := dir.get_next()
		if entry.is_empty():
			break
		if entry.begins_with("."):
			continue
		# 导出包里场景可能落成 `.tscn` / `.scn` / `.res`，也可能只留 `.remap` 存根；
		# 判据放宽到这几类，避免「导出时转二进制资源」把这条告警又放回来。
		if (
			entry.ends_with(".tscn")
			or entry.ends_with(".scn")
			or entry.ends_with(".res")
			or entry.ends_with(".remap")
		):
			found = true
			break
	dir.list_dir_end()
	return found


static func shared_database_boss_content() -> Dictionary:
	var floor := LEVEL_PLAN_LOADER.load_floor_plan(SHARED_DATABASE_BOSS_LEVEL, 0)
	for value: Dictionary in floor.get("rooms", []):
		if str(value.get("key", "")) == "boss":
			var content := {}
			for field: String in SHARED_DATABASE_BOSS_FIELDS:
				if value.has(field):
					content[field] = value[field]
			return content
	push_error("Shared database boss content is missing from expedition 01")
	return {}


func _make_box_enemy(
	type_id: String, floor: int, floor_level: int, room: DungeonRoom3D, elite_encounter_id: String = ""
) -> Dictionary:
	var config := super(type_id, floor, floor_level, room, elite_encounter_id)
	if (is_expedition() and get_expedition_level_id() == "99" and room.room_id == "boss"
		and str(config.get("boss_content_id", "")) == "boss_monitor002"):
		# 99 inherits only the shared first encounter's HP, not 01's other monster rules.
		var source := LEVEL_PLAN_LOADER.load_level_plan(SHARED_DATABASE_BOSS_LEVEL)
		var rules := source.get("monster_rules", {}) as Dictionary
		var stats := rules.get("stats", {}) as Dictionary
		var kinds := stats.get("per_kind", {}) as Dictionary
		var boss := kinds.get("boss", {}) as Dictionary
		if boss.has("hp"):
			config["override_max_hp"] = maxi(1, int(boss["hp"]))
	return config


func _append_plan_room_record(plan: Dictionary, spec: Dictionary, parent_id: String) -> void:
	if is_expedition() and get_expedition_level_id() == "99" and str(spec.get("id", "")) == "boss":
		# Preserve 99's geometry, graph, and run identity; only the encounter is shared.
		spec = spec.duplicate()
		for field: String in SHARED_DATABASE_BOSS_FIELDS:
			spec.erase(field)
		spec.merge(shared_database_boss_content(), true)
	var plan_dimensions: Vector2 = spec.get("dimensions", Vector2(30.0, 25.0)) as Vector2
	# 档位：**flow 房间按真实尺寸取档，其余继续 `tower_cell`**。
	#
	# `tower_cell` 的语义是"15m 塔楼格子"，对模块壳房间是准确的；但 flow 关卡
	# （远征03）的房间真实尺寸从 5×5 到 70×50 都有，一律套 15m 格子会让
	# 「40×30 的大厅」和「5×10 的走廊」拿到同一档 —— 家具数量、家具尺寸、
	# 房型标签全按 15m 小间算。
	#
	# 判据用 `procedural_shell`（本函数后半段同一个键决定是否走程序化壳体），
	# 因此塔楼模块壳与远征01/02 的房间行为逐字不变。
	var plan_size := (
		DungeonRoom3D.size_class_for_dimensions(plan_dimensions)
		if bool(spec.get("procedural_shell", false))
		else "tower_cell"
	)
	_append_tower_record(
		str(spec.get("id", "")), str(spec.get("type", "COMBAT")), plan_size,
		_plan_world_position(plan, spec), parent_id, int(plan.get("floor_index", 2)),
		str(spec.get("role", "room")),
		plan_dimensions,
		spec.get("open_wall_directions", []) as Array
	)
	var record := _records.back() as Dictionary
	if _clear_drop_plans.has(str(spec.get("id", ""))):
		record["clear_drop_plan"] = (_clear_drop_plans[str(spec["id"])] as Dictionary).duplicate(true)
	# flow 模式房间走**程序化壳体**，不用 5m 模块壳。
	#
	# 原因是两套网格对不上，不是画质取舍：
	#   · 模块壳把每面墙按 5m 模块铺，一扇门只能占**一个模块中心**，且每面墙只留一扇
	#     （`_build_corner_aware_wall_run()` 的 `door_index` 是单个值）；
	#   · EGT 的门位落在**半个模块**上（实测 15m 墙的门在 lane −2.5），且枢纽会出现
	#     **同一面墙两扇门**（40 局里 32 间房如此）。
	# 硬用模块壳的后果实测过：26 条门洞里 15 条被墙封死 —— 图上画着门，走过去撞墙。
	# 程序化壳体按 lane 任意开门洞、支持同侧多门（`wall_openings_<side>`），
	# 白盒阶段要的是"能走通"，不是模块拼接的观感。
	if bool(spec.get("procedural_shell", false)):
		record["tower_module_shell"] = false
		# flow 关卡的门是**双扇对开**（业主 2026-10-28：「这个门，帮我做成左右打开的」）。
		# 只对程序化白盒房生效。
		record["door_opening_style"] = "slide"
		# 标记「本房墙体由房间自己生成」。走廊连接器据此**不建几何** ——
		# 见 `_room_walls_owned_by_static_layout()`。
		record["procedural_shell"] = true
		# **远征03 特例**：允许美术层保留复古公馆的结构件（护墙 / 门墙 / 5m 地砖）。
		# 业主 2026-10-31：「结构要进美术层，作为远征03的特例……让这些资产都能在远征03
		# 使用拼装」。默认规则（结构件一律剥掉、壳体程序化重建）对别的关卡逐字不变。
		# 放行范围见 `RuntimeRoomArtSource.ART_LAYER_STRUCTURE_ALLOWLIST`；是否真的跳过
		# 程序化地板/某面墙，由 `DungeonRoom3D._art_layer_coverage()` 按实际覆盖决定。
		record["art_layer_keep_structure"] = true
		# 美术复用键：同一模板的美术套到所有同模板房间（场景工坊的存在意义）。
		# **只对 flow 房间落这个键**：塔楼没有模板概念，多写一个字段会让
		# `describe()` 从 room_id 换成模板名，签名跟着变 —— 那是无谓的漂移。
		record["template_id"] = str(spec.get("template_id", ""))
		# S1 hospital shells are complete procedural whiteboxes, not missing authored art.
		if bool(plan.get("rooms", []).size() > 0) and str(plan.get("room_generation", "")) == "procedural_shell_data_driven":
			record["art_layer_keep_structure"] = false
			record["whitebox_complete_shell"] = true
			record["authored_room_light_removed"] = true
	# 和平区（enemyless 房）：本房不刷怪、门策略全放行、开局即算已清。
	#
	# **必须与 `authored_layout_shell` 解耦**：那段分支是"整房组件清单"的入口，
	# 而 flow 关卡的走廊 / 入口 / 撤离 / 商店同样是无怪房，却没有组件清单。
	# 判定只按字段本身，未声明的房间一个字段都不多 —— 塔楼与远征01/02 行为不变。
	if bool(spec.get("authored_layout_peaceful", false)):
		record["authored_layout_peaceful"] = true
		if is_expedition() and not bool(spec.get("procedural_shell", false)):
			# Static authored tower rooms do not use the flow seal path, but the
			# authored peaceful contract still owns the no-encounter decision.
			record["encounter_plan"] = {"stages": []}
			record["enemy_spawn_plan"] = {"disabled": true}
	if str(spec.get("anchor_policy", "grid")) == "static_port_layout":
		record["position"] = _plan_world_position(plan, spec)
		record["grid_position_adjusted"] = false
	var runtime_ports: Array = []
	for value in spec.get("connection_ports", []) as Array:
		var port := (value as Dictionary).duplicate(true)
		var target_key := str(port.get("target", ""))
		var target_spec := _plan_spec(plan, target_key) if not target_key.is_empty() else {}
		port["target_room_id"] = str(target_spec.get("id", ""))
		runtime_ports.append(port)
	record["connection_ports"] = runtime_ports
	record["door_endpoint_owners"] = {}
	# 传送支线位点（支线秘密房间设计 §3.2）：只在房表声明了才落字段。
	# 未声明的房间一个字段都不多 —— 塔楼与远征 02 行为逐字不变。
	# 这里**只透传**，不推导世界坐标、不建门；坐标与建门都归 Dungeon3D。
	if spec.has("secret_site") and not (spec.get("secret_site", {}) as Dictionary).is_empty():
		record["secret_site"] = (spec.get("secret_site", {}) as Dictionary).duplicate(true)
	var authored_camera_profile := (
		spec.get("camera_profile", {}) as Dictionary
	).duplicate(true)
	record["camera_profile"] = authored_camera_profile
	record["rotation_deg"] = float(spec.get("rotation_deg", 0.0))
	record["floor_layout_id"] = str(plan.get("layout_id", ""))
	record["floor_number"] = int(plan.get("floor_number", 0))
	record["floor_plan_key"] = str(spec.get("key", ""))
	record["floor_plan_main_path"] = str(spec.get("key", "")) in (plan.get("main_path_keys", []) as Array)
	# 远征关卡的静态视觉由每个具体房间自己的 TSCN 唯一持有。
	# 路径随 record 显式下发，禁止按 AssetID 或同名房间猜测，避免塔楼房间误用。
	# 路径不存在时仍由 `DungeonRoom3D._expedition_static_layout_path()` 检查后回退，
	# 但这里先告警一次，避免再次无声降级到程序化生成。
	#
	# **判据不能只看锚点文件**：远征03 的美术按复用键落在锚点同目录的
	# `runtime_rooms/` 下，锚点 `f00_<room>_static_layout.tscn` 只是路径锚点、
	# 本身不必存在。只查锚点会让远征03 每一间房都误报（实测 641 条/局），
	# 而美术其实全命中（同批日志 `COV_OK 缺口=0 未接管=0`）。
	# 锚点文件仍优先覆盖远征01/02 的原有行为，逐字不变。
	if is_expedition():
		var runtime_room_id := str(spec.get("id", ""))
		var layout_path := expedition_static_layout_path(
			get_expedition_level_id(), runtime_room_id
		)
		if not bool(record.get("whitebox_complete_shell", false)) and not ResourceLoader.exists(layout_path) and not has_runtime_room_art(layout_path):
			push_warning(
				"[TowerDescent3D] 远征房间 `%s` 缺静态布局 %s —— 将回退到程序化生成（不是本关的美术）"
				% [runtime_room_id, layout_path]
			)
		record["static_layout_scene_path"] = layout_path
		# 远征03：**所有**房间都允许公馆结构件留在美术层，不只 `procedural_shell` 那批。
		# 安全房（`start`）走 `procedural_shell = false` 的「整个静态场景照常用」分支，
		# 它的墙同样由公馆件提供 —— 不设这个开关，`_rebuild_manor_shell()` 会直接返回，
		# 于是烘焙文件里那套按旧门位摆的墙原样进游戏（门位一变就错位）。
		if get_expedition_level_id() == "expedition_03":
			record["art_layer_keep_structure"] = true
		if not room_ceiling_light_only and _uses_expedition_initial_light_roll(str(record["type"]), bool(spec.get("authored_layout_peaceful", false))) and not spec.has("authored_room_light_on"):
			# One 50/50 roll per room, independent of spawn, furnishing and reward RNGs.
			var key := "room_light:%s:%d:%s" % [_expedition_layout_level_id(get_expedition_level_id()), run_seed, runtime_room_id]
			record["authored_room_light_on"] = key.sha256_buffer()[0] < 128
	# 授权布局壳体（区块00）：把整房组件清单随记录带到 DungeonRoom3D.configure。
	# 只在房表写了 authored_layout_shell 时才落字段，未接管的房间一个字段都不多。
	if bool(spec.get("authored_layout_shell", false)):
		record["authored_layout_shell"] = true
		record["authored_layout_asset_id"] = str(spec.get("authored_layout_asset_id", ""))
		record["authored_layout_version"] = str(spec.get("authored_layout_version", ""))
		record["authored_layout_room_id"] = str(spec.get("authored_layout_room_id", ""))
		# 和平区（区块00）：本房不刷怪、门只做普通开关、门扇走 99F 基地滑升门。
		# 只在区域声明了才落字段 —— 未声明的楼层一个字段都不多，行为逐字不变。
		if spec.has("search_facilities_enabled"):
			record["search_facilities_enabled"] = bool(spec.get("search_facilities_enabled", true))
		# 初始灯亮：只在房表声明了才落字段，未声明的房间一个字段都不多。
		if bool(spec.get("authored_room_light_on", false)):
			record["authored_room_light_on"] = true
		# 整房无顶灯（98F 第四间门厅，业主 2026-12-10）：只在房表声明了才落字段。
		# 漏了这一句就是「设计源写了却被静默丢弃」—— 门厅会照旧吊一盏顶灯并带开关。
		if bool(spec.get("authored_room_light_removed", false)):
			record["authored_room_light_removed"] = true
		record["authored_layout_instances"] = (
			spec.get("authored_layout_instances", []) as Array
		).duplicate(true)
	# 房间级刷怪计划：设计源没写就不落字段，_spawn_room_enemies 见空即回退全局公式。
	var spawn_plan := spec.get("enemy_spawn_plan", {}) as Dictionary
	if not spawn_plan.is_empty():
		record["enemy_spawn_plan"] = spawn_plan.duplicate(true)
	# Boss 激活后并发增援：计划随房间记录下发，未声明的关卡行为逐字不变。
	var boss_reinforcement := spec.get("boss_reinforcement_plan", {}) as Dictionary
	if not boss_reinforcement.is_empty():
		record["boss_reinforcement_plan"] = boss_reinforcement.duplicate(true)
	# 房间级统一掉落计划（04 §22.7）：同样没写就不落字段，运行时见空即回退覆盖链下一级。
	var reward_plan := spec.get("reward_plan", {}) as Dictionary
	if not reward_plan.is_empty():
		record["reward_plan"] = reward_plan.duplicate(true)
	# 宝箱放置层（2026-10-29）：与 reward_plan 同一口径，没写就不落字段。
	# **漏了这里 = 设计源写了却被静默丢弃**（本工程已经在 spawn_placements /
	# reward_plan 上各踩过一次同形状的坑）。
	var chests := spec.get("chest_placements", []) as Array
	if not chests.is_empty():
		record["chest_placements"] = chests.duplicate(true)
	# —— 触发器刷怪（docs/v0.1/design/触发器刷怪设计.md §3.2 / §3.3）——
	# 放置层 / 调用层 / 只认盒子标记：同样没写就不落字段（未迁移关卡行为逐字不变）。
	# 漏了这里 = 设计源写了真源却被静默丢弃，运行时恒回退旧公式路径（2026-09-25 同类坑）。
	var placements := spec.get("spawn_placements", []) as Array
	if not placements.is_empty():
		record["spawn_placements"] = placements.duplicate(true)
	var encounter := spec.get("encounter", {}) as Dictionary
	if not encounter.is_empty():
		record["encounter"] = encounter.duplicate(true)
	# 房间级「额外追加一只指定精英」（2026-11-03）：没写就不落字段 ⇒ 未声明关卡行为逐字不变。
	# 与上面两段是同一形状的坑：**漏了这里 = 设计源写了却被静默丢弃**。
	var extra_elite := str(spec.get("elite_id", ""))
	if not extra_elite.is_empty():
		record["elite_id"] = extra_elite
	if bool(spec.get("spawn_boxes_only", false)):
		record["spawn_boxes_only"] = true
	if str(spec.get("type", "")) == "BOSS":
		# Boss 身份解析走唯一口径（BossContentCatalog.resolve_profile）：
		# 设计源房间的 boss_content_id 优先，其次按层号指派。取不到 → 一条 boss 字段都不落，
		# 运行时该房即「未指派首领」的合法空房（口径：没写 boss 就是没有 boss）。
		var boss_profile := BossContentCatalog.resolve_profile(
			str(spec.get("boss_content_id", "")), int(plan.get("floor_number", 0))
		)
		if not boss_profile.is_empty():
			record["boss_content_id"] = str(boss_profile["boss_content_id"])
			record["arena_asset_id"] = str(boss_profile["arena_asset_id"])
			record["arena_scene"] = str(boss_profile["arena_scene"])
	# 场景可交互易碎小物件的随机布置计划（能力段，2026-10-29）。
	# **只看关卡数据有没有写这一段**，不判断关卡 ID：任何关卡写同一段都同样生效。
	# 房间类型排除表由数据给出（安全房已摆固定五件、Boss 房有自己的构图，都不该再撒）。
	var clutter_plan := plan.get("interactive_clutter", {}) as Dictionary
	if not clutter_plan.is_empty() and bool(clutter_plan.get("enabled", false)):
		var clutter_excluded: Array = clutter_plan.get("exclude_room_types", []) as Array
		if not clutter_excluded.has(str(spec.get("type", ""))):
			record["interactive_clutter"] = clutter_plan.duplicate(true)
	# 程序化随机家具总开关（能力段，2026-10-30）：同样只看关卡数据有没有写这一段。
	# 没写 / `enabled` 缺省 ⇒ 不落字段 ⇒ DungeonRoom3D 用缺省 true，行为逐字不变。
	var furnishing_plan := plan.get("furnishing", {}) as Dictionary
	var vault := furnishing_plan.get("reactive_vault", {}) as Dictionary
	if spec.get("key", "") in vault.get("rooms", []) and str(spec.get("type", "")) != "BOSS":
		record["reactive_vault"] = vault
	if not furnishing_plan.is_empty():
		if not bool(furnishing_plan.get("enabled", true)):
			record["procedural_furniture_enabled"] = false
		# 入口安全房中央五件固定易碎陈设（能力段，2026-11-03）：与 `enabled` 同段、
		# 同一口径 —— **只在数据段显式写了 false 时**才落字段。
		# 未声明 / 写 true 的房间一个字段都不多，DungeonRoom3D 保持缺省 true。
		# 🔴 漏了这一行 = 设计源写了 false 却被静默丢弃（本工程已在 spawn_placements /
		# reward_plan / chest_placements 上各踩过一次同形状的坑）。
		if not bool(furnishing_plan.get("fixed_lobby_clutter_enabled", true)):
			record["fixed_lobby_clutter_enabled"] = false
	# 区块00等固定布局可按房间声明关闭安全房五件易碎物；
	# 不按关卡 ID 分支，未声明的房间仍保持默认 true。
	if spec.has("fixed_lobby_clutter_enabled"):
		record["fixed_lobby_clutter_enabled"] = bool(spec.get("fixed_lobby_clutter_enabled", true))
	# Data-driven shell declarations are forwarded only when authored.
	var wall_contract := plan.get("wall_contract", {}) as Dictionary
	if not wall_contract.is_empty():
		record["wall_contract"] = wall_contract.duplicate(true)
		# Both the initial safe room and streamed rooms receive this contract.
		if has_meta("ward_scene_dir") and record.has("floor_plan_key"):
			var file := "f%02d_%s.tscn" % [int(record["floor_number"]), str(record["floor_plan_key"])]
			record["wall_contract"]["ward_scene"] = str(get_meta("ward_scene_dir")).path_join(file)
			record["wall_contract"]["ward_floor"] = record["floor_number"]
		if has_meta("whitebox_near_wall_fade_m"):
			record["wall_contract"]["near_wall_fade_m"] = float(get_meta("whitebox_near_wall_fade_m"))
		record["room_wall_height_m"] = float(wall_contract.get("visual_wall_height_m", wall_contract.get("logical_wall_height_m", 0.0)))
	record["room_role"] = str(spec.get("room_role", spec.get("role", "")))
	record["room_name_zh"] = str(spec.get("room_name_zh", (plan.get("room_names_zh", {}) as Dictionary).get(str(spec.get("key", "")), "")))
	if spec.has("floor_geometry"):
		record["floor_geometry"] = (spec.get("floor_geometry", {}) as Dictionary).duplicate(true)
	if spec.has("whitebox_furnishings"):
		record["whitebox_furnishings"] = (spec.get("whitebox_furnishings", []) as Array).duplicate(true)
	if bool(plan.get("furnishing", {}).get("authored_room_light_removed", false)):
		record["authored_room_light_removed"] = true
	if spec.has("authored_room_light_removed"):
		record["authored_room_light_removed"] = bool(spec.get("authored_room_light_removed", false))


func _uses_expedition_initial_light_roll(room_type: String, peaceful: bool) -> bool:
	return is_expedition() and not peaceful and room_type != "BOSS" and room_type not in NON_CONTENT_ROOM_TYPES


func _append_tower_record(
	id: String,
	type_id: String,
	size: String,
	position: Vector3,
	parent: String,
	floor_index: int,
	role: String,
	dimensions := Vector2.ZERO,
	open_wall_directions: Array = []
) -> void:
	var resolved_dimensions := (
		dimensions
		if dimensions.x > 0.0 and dimensions.y > 0.0
		else Vector2(TOWER_GEOMETRY.CORE_SIZE_M, TOWER_GEOMETRY.CORE_SIZE_M)
		if size in ["floor", "rooftop"]
		else Vector2(
			TOWER_GEOMETRY.COMBAT_ROOM_SIZE_M,
			TOWER_GEOMETRY.COMBAT_ROOM_SIZE_Y_M
		)
	)
	var snapped_position := position
	snapped_position.x = TOWER_GEOMETRY.snap_component_axis(
		position.x, resolved_dimensions.x
	)
	snapped_position.z = TOWER_GEOMETRY.snap_component_axis(
		position.z, resolved_dimensions.y
	)
	var record := _record(
		id, type_id, size, snapped_position, [], true, parent, _records.size(), -floor_index
	)
	record["custom_dimensions"] = resolved_dimensions
	record["grid_position_adjusted"] = not snapped_position.is_equal_approx(position)
	record["tower_module_shell"] = true
	record["floor_index"] = floor_index
	record["tower_role"] = role
	record["open_wall_directions"] = open_wall_directions.duplicate()
	_records.append(record)
	_room_floor_index[id] = floor_index
	if not _floor_room_ids.has(floor_index):
		_floor_room_ids[floor_index] = []
	(_floor_room_ids[floor_index] as Array).append(id)


func _validate_floor_layout_plans() -> void:
	var records_by_floor: Dictionary = {}
	for record_value in _records:
		var record := record_value as Dictionary
		var floor_index := int(record.get("floor_index", -1))
		if not records_by_floor.has(floor_index):
			records_by_floor[floor_index] = []
		(records_by_floor[floor_index] as Array).append(record)
	for floor_value in records_by_floor.keys():
		var floor_index := int(floor_value)
		var floor_records := records_by_floor[floor_index] as Array
		for first_index in range(floor_records.size()):
			var first := floor_records[first_index] as Dictionary
			var first_rect := _record_plan_rect(first)
			for second_index in range(first_index + 1, floor_records.size()):
				var second := floor_records[second_index] as Dictionary
				if first_rect.intersection(_record_plan_rect(second)).get_area() > 0.01:
					_floor_layout_plan_conflicts.append(
						"floor %d room %s overlaps room %s" % [
							floor_index,
							str(first.get("id", "")),
							str(second.get("id", "")),
						]
					)
	for declaration_value in _declared_edges:
		var declaration := declaration_value as Dictionary
		if str(declaration.get("kind", "")) != "vertical":
			continue
		var side := str(declaration.get("side", "west"))
		var reservation := _stair_plan_rect(side)
		for endpoint_key in ["a", "b"]:
			var endpoint_id := str(declaration.get(endpoint_key, ""))
			var floor_index := int(_room_floor_index.get(endpoint_id, -1))
			for record_value in records_by_floor.get(floor_index, []):
				var record := record_value as Dictionary
				if str(record.get("id", "")) == endpoint_id:
					continue
				if reservation.intersection(_record_plan_rect(record)).get_area() <= 0.01:
					continue
				_floor_layout_plan_conflicts.append(
					"floor %d room %s overlaps %s stair reservation" % [
						floor_index,
						str(record.get("id", "")),
						side,
					]
				)
	if not _floor_layout_plan_conflicts.is_empty():
		push_error(
			"Tower floor plan rejected before scene generation: %s"
			% "; ".join(_floor_layout_plan_conflicts)
		)


func _record_plan_rect(record: Dictionary) -> Rect2:
	var position := record.get("position", Vector3.ZERO) as Vector3
	var dimensions := record.get("custom_dimensions", Vector2.ZERO) as Vector2
	return Rect2(
		Vector2(position.x, position.z) - dimensions * 0.5,
		dimensions
	)


func _stair_plan_rect(side: String) -> Rect2:
	var outward := {
		"north": Vector2(0.0, -1.0),
		"south": Vector2(0.0, 1.0),
		"west": Vector2(-1.0, 0.0),
		"east": Vector2(1.0, 0.0),
	}.get(side, Vector2.LEFT) as Vector2
	var tangent := Vector2(outward.y, -outward.x)
	var interface := (
		TOWER_GEOMETRY.CORE_CENTER_XZ
		+ outward * (TOWER_GEOMETRY.CORE_SIZE_M * 0.5)
	)
	var corners: Array[Vector2] = []
	for outward_distance in [0.0, STAIR_PLAN_OUTWARD_DEPTH_M]:
		for tangent_distance in [
			-STAIR_PLAN_TANGENT_LENGTH_M * 0.10,
			STAIR_PLAN_TANGENT_LENGTH_M * 0.90,
		]:
			corners.append(
				interface
				+ outward * float(outward_distance)
				+ tangent * float(tangent_distance)
			)
	var minimum := corners[0]
	var maximum := corners[0]
	for corner in corners:
		minimum = minimum.min(corner)
		maximum = maximum.max(corner)
	return Rect2(minimum, maximum - minimum)


func _declare_edge(
	a: String,
	b: String,
	kind: String,
	side := "",
	a_door_side := "",
	b_door_side := ""
) -> void:
	var edge := _edge_key(a, b)
	_declared_edges.append({
		"a": a,
		"b": b,
		"kind": kind,
		"side": side,
		"a_door_side": a_door_side,
		"b_door_side": b_door_side,
	})
	_edge_kind_by_key[edge] = kind
	if kind == "vertical":
		_edge_side_by_key[edge] = side
		_edge_door_sides_by_key[edge] = {
			a: a_door_side if not a_door_side.is_empty() else side,
			b: b_door_side if not b_door_side.is_empty() else side,
		}


func _door_policy_for_edge(from_room_id: String, target_room_id: String) -> Dictionary:
	if is_expedition() and get_expedition_level_id() == "99" and from_room_id == "boss" and target_room_id == "extraction":
		var source := LEVEL_PLAN_LOADER.load_level_plan(SHARED_DATABASE_BOSS_LEVEL)
		return (source.get("door_policy", {}) as Dictionary).duplicate(true)
	var edge := _edge_key(from_room_id, target_room_id)
	# 楼顶→99层和99层→98层属于固定交通接口：不检查清房、
	# 不消耗房间钥匙，也不弹命运卡，确保基地动线不会被局内经济锁死。
	if edge in [
		_edge_key("start", "facility"),
		_edge_key("facility", "floor_01_entry"),
	]:
		return {
			"requires_clear": false,
			"requires_key": false,
			"triggers_fate": false,
		}
	if _boss_descent_gate_edges.has(edge):
		return {
			"requires_clear": false,
			"requires_key": false,
			"triggers_fate": false,
		}
	if _airlock_front_edges.has(edge):
		return {
			"requires_clear": false,
			"requires_key": false,
			"triggers_fate": false,
		}
	# 远征关卡的安全屋→01 号房是入口交通门：免费开启，不掉命运卡，
	# 保证玩家在任何随机排布下都能起步。01 之后的门恢复默认清房/钥匙/命运卡流程。
	if _expedition_entry_gate_edges.has(edge):
		return {
			"requires_clear": false,
			"requires_key": false,
			"triggers_fate": false,
		}
	# 每层入口安全屋的前门都是 floor_seed_gate：免费开启，并在成功交互后
	# 原子提交该层规划。命运选择在下端到达门真正提交后触发，不能在楼梯
	# 上端门先触发或提前把下一层标成已生成。
	if _floor_seed_gate_edges.has(edge):
		return {
			"requires_clear": false,
			"requires_key": false,
			"triggers_fate": false,
		}
	# —— flow 关卡（远征03）：规则独立，不继承远征01 的钥匙/命运卡门槛 ——
	#
	# 业主 2026-10-28：「不需要房间钥匙这个设定。这个关卡的规则独立，
	# 不用走远征01 的逻辑。」三条都是 EGT 的口径：
	#   · `requires_key = false` —— 挺进地牢第一层没有锁门，钥匙是更深层的机制；
	#   · `triggers_fate = false` —— 命运卡是远征01 的局内经济，本关没有那套预算；
	#   · `requires_clear = true`  —— 留清房门槛：战斗房清完才能推门出去，
	#     这也是「进房关门、清怪开门」的另一半（封门由 `_on_room_entered` 负责）。
	# 入口那一跳（entry→room_01）已在上面按 `_expedition_entry_gate_edges` 全放行，
	# 所以开局永远不会被门卡住。
	# —— 关卡数据声明的门策略（`door_policy` 段，2026-11-06）——
	#
	# 放在固定交通接口之后、flow 默认之前：入口那一跳仍然免费通行（上面已返回），
	# 其余每一扇门按关卡自己写的口径开。远征01 用它把「钥匙」与「命运卡」两项
	# 从门上一并摘掉 —— 命运卡改由宝箱购买界面发放，钥匙经济整体退役。
	if not _plan_door_policy.is_empty():
		return _plan_door_policy.duplicate()
	if _flow_rules_active:
		return {
			"requires_clear": true,
			"requires_key": false,
			"triggers_fate": false,
		}
	return super(from_room_id, target_room_id)


## flow 关卡（远征03）：**整条房间钥匙经济退役**（业主 2026-11-05「远征03 的钥匙
## 掉落全部去掉，不需要钥匙掉落」）。
##
## 覆盖面比「不掉钥匙」更宽，因为只要还有一把钥匙能被拿到、却没有任何消费口，
## 它就只是永远花不掉的垃圾道具（同 `_room_produces_room_key()` 里 2026-09-22 的结论）：
##   · 不刷清房钥匙（`_ensure_room_key_reward` 前置拦掉）；
##   · 开局不发初始钥匙（`_build_expedition_records` 清零）；
##   · 状态栏不再写「钥匙已掉落」；
##   · 命运卡池不提供「获得房间钥匙」的空卡。
## 门策略本来就不吃钥匙（见 `_door_policy_for_edge` 的 flow 分支），所以没有消费口。
func _room_key_economy_enabled() -> bool:
	# 普通房间钥匙整体退役；主线剧情钥匙不经过此经济口。
	return false


func _try_open_room_door(target_room_id: String) -> bool:
	var edge := _edge_key(_current_room_id, target_room_id)
	# 98F 大循环首门的「反向开门=撤退」封印。2026-09-21 主人把 98↔99 楼梯间门
	# 改成纯普通门后整体停用（见 INITIAL_LOOP_GATE_SEAL_ENABLED）。
	if (
		INITIAL_LOOP_GATE_SEAL_ENABLED
		and edge == _edge_key("facility", "floor_01_entry")
		and _current_room_id == "floor_01_entry"
		and _initial_loop_gate_sealed
	):
		_show_initial_loop_retreat_warning()
		return true
	# 98↔99 楼梯间门从 98F 侧开启：走与 99F 基地门完全相同的普通交通门通道
	# （E 开，挂 SimpleTransitDoor3D，走远自动关），不用清房/钥匙/命运卡，也不
	# 弹撤退确认。下行方向（玩家在 facility）不走这里，仍由 stair_arrival 原子
	# 提交 FloorBundle，所以「从下层往上走」不会绕过整层生成。
	if edge == _edge_key("facility", "floor_01_entry") and _current_room_id == "floor_01_entry":
		return _open_simple_room_edge_door(target_room_id, edge)
	if _airlock_front_edges.has(edge) and _current_room_id == _active_airlock_room_id:
		if not _finalize_airlock_commit(int(_airlock_front_edges[edge])):
			return false
	if _boss_descent_gate_edges.has(edge) and not bool(_open_edges.get(edge, false)):
		if _boss_descent_key_count <= 0:
			status_label.text = "需要击败本段Boss并取得下行权限"
			return false
	# 100/99F的三个房间端点门只负责普通交通。授权逻辑留在edge，实体只开
	# 当前交互的这一扇，禁止刷新整条垂直边时远程联动另一端门。
	if _is_facility_transit_edge(edge) and _current_room_id in ["start", "facility"]:
		return _open_simple_room_edge_door(target_room_id, edge)
	# 竖直边的「下端到达门」默认只在玩家走到下层门槛时由 stair_arrival 放行。
	# 但玩家此刻本人就站在下层房间里开门时，他已经站在那道门槛上了，必须同步
	# 放行——否则表现为「边已开启、面前门板纹丝不动、人过不去」。标准流程都是在
	# 上层房间开向下（未触发本分支），只有「从下层房间回爬」会走到这里。
	# 98↔99 楼梯间门已在上面分流到普通交通门通道，走不到这里。
	_mark_vertical_arrival_open_from_lower_room(edge)
	var opened := super(target_room_id)
	if opened and _boss_descent_gate_edges.has(edge):
		_boss_descent_key_count = maxi(0, _boss_descent_key_count - 1)
	return opened


## 玩家在下层房间内开启竖直边时，把自己就在的那一端标成「已到达」。
## 只认连接器登记的 `to_room_id`（下层端点），上层房间开向下的边不受影响；
## `start|facility` 与 `facility|<98F入口>` 两条交通边在本调用点之前就已分流到
## 普通交通门通道，走不到这里，不会改写那些门的开合节奏。
func _mark_vertical_arrival_open_from_lower_room(edge: String) -> void:
	if str(_edge_kind_by_key.get(edge, "horizontal")) != "vertical":
		return
	if bool(_vertical_arrival_open.get(edge, false)):
		return
	var connector := _corridor_by_edge.get(edge) as Node3D
	if connector == null:
		return
	var lower_id := str(connector.get_meta("to_room_id", ""))
	if lower_id.is_empty() or lower_id != _current_room_id:
		return
	_vertical_arrival_open[edge] = true


func _open_simple_room_edge_door(target_room_id: String, edge: String) -> bool:
	var current := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if current == null:
		return false
	var door: RoomDoor3D = null
	for side_value in current.door_targets.keys():
		if str(current.door_targets[side_value]) == target_room_id:
			door = current.get_door_node(str(side_value))
			break
	if door == null:
		return false
	return _open_bound_simple_room_edge_door(
		door, _current_room_id, target_room_id, edge
	)


## 同一条边在另一端房间里的那扇门。水平边两端门物理重合，需要成对放行。
func _opposite_edge_door(owner_room_id: String, target_room_id: String) -> RoomDoor3D:
	if owner_room_id.is_empty() or target_room_id.is_empty():
		return null
	var target_room := _room_by_id.get(target_room_id) as DungeonRoom3D
	if target_room == null:
		return null
	for side_value in target_room.door_targets.keys():
		if str(target_room.door_targets[side_value]) == owner_room_id:
			return target_room.get_door_node(str(side_value))
	return null


func _open_bound_simple_room_edge_door(
	door: RoomDoor3D,
	owner_room_id: String,
	target_room_id: String,
	edge: String,
	opening_seconds := 0.0
) -> bool:
	if not is_instance_valid(door) or owner_room_id.is_empty() or target_room_id.is_empty():
		return false
	# 「不可开启」先于一切：不写 edge、不流送、不开门，只回一句拒绝理由。
	# 放在 `_open_edges` 之前是必须的 —— 否则门没开、路线却被标成已开，
	# 房间流送状态会与门板实际挡路的状态对不上。
	if not door.openable:
		status_label.text = str(
			door.get_meta("lock_reason", BASE99_ROOFTOP_STAIR_DOOR_LOCKED_REASON)
		)
		_flash_locked_door_sign(door)
		# 返回 true = 这次交互**被处理了**（有明确反馈），不是"玩家按错键"。
		# 返回 false 会让上层（圆点/输入）当成没命中，玩家反而得不到任何回应。
		return true
	if _simple_transit_component_for(door) == null:
		return false
	# start|facility 是永久结构；其它边先完成流送，再由当前实体门播放开启。
	var opening_edge := edge != _edge_key("start", "facility") and not bool(_open_edges.get(edge, false))
	if opening_edge:
		_open_edges[edge] = true
		minimap.set_edge_open(owner_room_id, target_room_id, true)
		_update_room_streaming(owner_room_id)
	if opening_seconds > 0.0:
		door.set_narrative_open_duration(opening_seconds)
	var opened := _request_simple_transit_door_open(door)
	if opening_seconds > 0.0:
		door.set_narrative_open_duration(0.0)
	if not opened:
		if opening_edge:
			_open_edges[edge] = false
			minimap.set_edge_open(owner_room_id, target_room_id, false)
			_update_room_streaming(owner_room_id)
		return false
	# 水平边的两端门是同一条门洞上的两块门板（实测两端门世界坐标完全重合，
	# 间距 0.0）。只放行玩家面前这一块会留下另一块继续挡路、表现为「门开了
	# 人还是过不去」，所以水平边必须成对放行。竖直边（100↔99 基地、98↔99
	# 入口）刻意保持「只开当前交互的这一扇」，禁止远程联动另一端门。
	if str(_edge_kind_by_key.get(edge, "horizontal")) != "vertical":
		_request_simple_transit_door_open(_opposite_edge_door(owner_room_id, target_room_id))
	if MonsterAIManager != null and player != null:
		MonsterAIManager.broadcast_sound_stimulus(player.global_position, 6.5, "door_open", player)
	status_label.text = "普通交通门已开启"
	return true


func _door_function_for_edge(a: String, b: String) -> String:
	var edge := _edge_key(a, b)
	if edge == _edge_key("start", "facility"):
		return "base_transit"
	if _boss_descent_gate_edges.has(edge):
		return "boss_descent"
	if _airlock_front_edges.has(edge):
		return "airlock_exit"
	if _floor_seed_gate_edges.has(edge):
		return "floor_arrival"
	if str(_edge_kind_by_key.get(edge, "horizontal")) == "vertical":
		return "vertical_transit"
	return "room_progression"


func _door_function_counts() -> Dictionary:
	var counts := {
		"base_transit": 0,
		"floor_arrival": 0,
		"room_progression": 0,
		"boss_descent": 0,
		"airlock_exit": 0,
		"vertical_transit": 0,
	}
	for declaration in _declared_edges:
		var function_id := _door_function_for_edge(
			str(declaration.get("a", "")), str(declaration.get("b", ""))
		)
		counts[function_id] = int(counts.get(function_id, 0)) + 1
	return counts


func _build_topology() -> void:
	_room_neighbors.clear()
	_open_edges.clear()
	for record in _records:
		_room_neighbors[str(record["id"])] = []
	for declaration in _declared_edges:
		var parent_id := str(declaration["a"])
		var child_id := str(declaration["b"])
		var edge := _edge_key(parent_id, child_id)
		var parent := _find_record(parent_id)
		var child := _find_record(child_id)
		(_room_neighbors[parent_id] as Array).append(child_id)
		(_room_neighbors[child_id] as Array).append(parent_id)
		# 100F↔99F西侧楼梯是固定建筑结构，不存在玩法授权。路线永久连通，
		# 四扇普通门只控制自己的门板；98F入口及更深路线仍按玩法状态开启。
		# 纯通洞边（flow 模式）：没有门扇，几何上永远通着，缺省即"已开"。
		var opens_by_default := (
			edge == _edge_key("start", "facility") or _open_passage_edges.has(edge)
		)
		if Block00MasterOfficeLayout3D.is_removed_door_pair(parent_id, child_id) and bool(parent.get("authored_layout_peaceful", false)):
			opens_by_default = true
		_open_edges[edge] = opens_by_default
		if str(declaration["kind"]) == "vertical":
			_vertical_arrival_open[edge] = false
			var parent_side := str(declaration.get("a_door_side", declaration["side"]))
			var child_side := str(declaration.get("b_door_side", declaration["side"]))
			(parent["doors"] as Array).append(parent_side)
			(child["doors"] as Array).append(child_side)
			(parent["door_targets"] as Dictionary)[parent_side] = child_id
			(child["door_targets"] as Dictionary)[child_side] = parent_id
		else:
			var parent_direction := _direction_between(
				parent["position"] as Vector3,
				child["position"] as Vector3
			)
			var child_direction := _opposite_direction(parent_direction)
			(parent["doors"] as Array).append(parent_direction)
			(child["doors"] as Array).append(child_direction)
			(parent["door_targets"] as Dictionary)[parent_direction] = child_id
			(child["door_targets"] as Dictionary)[child_direction] = parent_id


func _build_corridor(
	from_room: DungeonRoom3D,
	to_room: DungeonRoom3D,
	index: int,
	persistent: bool = false,
	lateral_offset_m: float = 0.0
) -> void:
	# 子图走廊走**基类**通用实现：塔楼这份重写绑了核心筒、边类型与流送开关，
	# 用在主图外的子图上既没有核心筒也没有开门边，会建出一条永远不可见、
	# 碰撞被关掉的走廊（玩家踩空掉出关卡）。
	if persistent:
		super._build_corridor(from_room, to_room, index, true, lateral_offset_m)
		return
	var edge := _edge_key(from_room.room_id, to_room.room_id)
	if str(_edge_kind_by_key.get(edge, "horizontal")) != "vertical":
		_build_tower_horizontal_corridor(from_room, to_room, index, edge)
		return
	var side := str(_edge_side_by_key.get(edge, "west"))
	var outward := {
		"north": Vector3(0, 0, -1),
		"south": Vector3(0, 0, 1),
		"west": Vector3(-1, 0, 0),
		"east": Vector3(1, 0, 0),
	}.get(side, Vector3(-1, 0, 0)) as Vector3
	# Blender 资产默认 local +X 朝核心外侧，Blender +Y 导入 Godot 后
	# 对应 local -Z，因此第二轴取 outward 的顺时针正交方向。
	var tangent := Vector3(outward.z, 0, -outward.x)
	var upper_y := from_room.global_position.y
	var lower_y := to_room.global_position.y
	var door_sides := _edge_door_sides_by_key.get(edge, {}) as Dictionary
	var upper_door_side := str(door_sides.get(from_room.room_id, side))
	var lower_door_side := str(door_sides.get(to_room.room_id, side))
	var upper_door := _room_door_world_position(from_room, upper_door_side)
	var lower_door := _room_door_world_position(to_room, lower_door_side)
	var core_center := Vector3(
		TOWER_GEOMETRY.CORE_CENTER_XZ.x,
		0.0,
		TOWER_GEOMETRY.CORE_CENTER_XZ.y
	)
	var upper_interface := (
		core_center
		+ outward * (TOWER_GEOMETRY.CORE_SIZE_M * 0.5)
		+ Vector3.UP * upper_y
	)
	# 上层接口默认落在核心边界：门厅墙恰好压在核心边界时，上层门与接口同点、
	# 接驳走廊长度为 0（98F~78F 与 Boss 层都是这个洞型，本段对它们是恒等变换）。
	# 例外：区块00「主人的办公室」把下行门装在办公室西墙 x=−40，而核心西界是 x=−30。
	# 沿用核心边界会把 10m 接驳走廊**反着修进办公室内部**（门在 −40，接口在 −30）。
	# 因此当门向与楼梯侧一致时，接口的行进轴坐标改由上层门推出，并以核心半宽为下界
	# （门若落在核心内侧，仍按核心边界摆，避免楼梯井压进核心）。
	if upper_door_side == side:
		var upper_outward_m := maxf(
			TOWER_GEOMETRY.CORE_SIZE_M * 0.5,
			(upper_door - core_center).dot(outward)
		)
		upper_interface = (
			core_center + outward * upper_outward_m + Vector3.UP * upper_y
		)
	var lower_interface := (
		core_center
		+ outward * (TOWER_GEOMETRY.CORE_SIZE_M * 0.5)
		+ Vector3.UP * lower_y
	)
	var upper_lane := (
		upper_interface
		+ outward * TOWER_GEOMETRY.STAIR_UPPER_LANE_OFFSET_M
	)
	var lower_lane := (
		upper_interface
		+ outward * TOWER_GEOMETRY.STAIR_LOWER_LANE_OFFSET_M
	)
	var middle_y := upper_y - FLOOR_HEIGHT * 0.5
	# 十一节点严格沿 Blender v006 可行走面中心线：上层门厅进入
	# 11.501m 外侧梯跑，15m 下行至半层，经过8m折角平台后由
	# 3.501m 内侧梯跑回到下层门厅；房间门在核心内侧时再由模块地砖补齐。
	var points: Array[Vector3] = [
		upper_door,
		upper_interface,
		upper_lane + tangent * TOWER_GEOMETRY.STAIR_RUN_START_M,
		upper_lane + tangent * TOWER_GEOMETRY.STAIR_RUN_END_M + Vector3.UP * (middle_y - upper_y),
		upper_lane + tangent * TOWER_GEOMETRY.STAIR_TURN_CENTER_M + Vector3.UP * (middle_y - upper_y),
		lower_lane + tangent * TOWER_GEOMETRY.STAIR_TURN_CENTER_M + Vector3.UP * (middle_y - upper_y),
		lower_lane + tangent * TOWER_GEOMETRY.STAIR_RUN_END_M + Vector3.UP * (middle_y - upper_y),
		lower_lane + tangent * TOWER_GEOMETRY.STAIR_RUN_START_M + Vector3.UP * (lower_y - upper_y),
		lower_lane + Vector3.UP * (lower_y - upper_y),
		lower_interface,
		lower_door,
	]
	var connector := Node3D.new()
	var upper_floor_index := int(_room_floor_index.get(from_room.room_id, 0))
	var lower_floor_index := int(_room_floor_index.get(to_room.room_id, 1))
	var upper_floor_number := 100 - upper_floor_index
	var lower_floor_number := 100 - lower_floor_index
	var connector_name := (
		"Stair_A" if upper_floor_number == 100 and lower_floor_number == 99
		else "Stair_B" if upper_floor_number == 99 and lower_floor_number == 98
		else "Stair_%d_%d" % [upper_floor_number, lower_floor_number]
	)
	connector.set_meta("is_vertical_connector", true)
	connector.set_meta("block_id", "stairs")
	connector.set_meta("from_room_id", from_room.room_id)
	connector.set_meta("to_room_id", to_room.room_id)
	connector.set_meta("upper_floor_index", upper_floor_index)
	connector.set_meta("lower_floor_index", lower_floor_index)
	connector.set_meta("height_delta", lower_y - upper_y)
	connector.set_meta("side", side)
	connector.set_meta("upper_door_side", upper_door_side)
	connector.set_meta("lower_door_side", lower_door_side)
	connector.set_meta("path_points", points)
	connector.set_meta("lane_spacing", STAIR_LANE_SPACING)
	connector.set_meta("guard_height", STAIR_GUARD_HEIGHT)
	connector.set_meta("passage_width", STAIR_WIDTH)
	connector.set_meta("approach_outset", TOWER_GEOMETRY.APPROACH_OUTSET_M)
	connector.set_meta("guard_end_clearance", TOWER_GEOMETRY.GUARD_END_CLEARANCE_M)
	connector.set_meta("stair_footprint_size_m", TOWER_GEOMETRY.STAIR_FOOTPRINT_SIZE_M)
	connector.set_meta(
		"stair_footprint_min_local_xz_m",
		TOWER_GEOMETRY.STAIR_FOOTPRINT_MIN_LOCAL_XZ_M
	)
	connector.set_meta(
		"stair_footprint_max_local_xz_m",
		TOWER_GEOMETRY.STAIR_FOOTPRINT_MAX_LOCAL_XZ_M
	)
	connector.set_meta(
		"stair_lower_landing_raise_m",
		TOWER_GEOMETRY.STAIR_LOWER_LANDING_RAISE_M
	)
	connector.set_meta("outward", outward)
	connector.set_meta("upper_door_position", upper_door)
	connector.set_meta("lower_door_position", lower_door)
	var rooftop_variant := from_room.room_id == "start"
	connector.set_meta(
		"stair_asset_id",
		"ENV-TOWER-STAIRWELL-ROOFTOP-12M"
		if rooftop_variant
		else "ENV-TOWER-STAIRWELL-GENERIC-12M"
	)
	connector.set_meta("uses_blender_stairwell_visual", true)
	connector.visible = false
	connector.process_mode = Node.PROCESS_MODE_DISABLED
	_block("Stairs").add_child(connector)
	connector.name = connector_name
	_corridor_by_edge[edge] = connector
	connector.set_meta("edge_key", edge)
	connector.set_meta("spatial_registry_position", (upper_door + lower_door) * 0.5)
	if GameplaySpatialRegistry3D != null:
		GameplaySpatialRegistry3D.register_node(connector, GameplaySpatialRegistry3D.KIND_CONNECTOR)
	_add_imported_stairwell_visual(
		connector,
		upper_interface,
		outward,
		rooftop_variant
	)
	var complete_camera_slabs := upper_floor_number == 99 and lower_floor_number == 98
	_add_unified_stair_support(connector, upper_interface, outward, tangent, -FLOOR_HEIGHT, complete_camera_slabs)
	for point_index in range(points.size() - 1):
		_add_stair_segment(
			connector,
			points[point_index],
			points[point_index + 1],
			point_index
		)
	_build_stair_approach_corridor(
		connector, upper_door, upper_interface, "Upper", -1, false, complete_camera_slabs
	)
	_build_stair_approach_corridor(
		connector, lower_interface, lower_door, "Lower", -1, false, complete_camera_slabs
	)
	_configure_stairwell_camera_walls(connector)


func _add_imported_stairwell_visual(
	connector: Node3D,
	upper_interface: Vector3,
	outward: Vector3,
	rooftop_variant: bool
) -> void:
	var packed := STAIR_ROOFTOP_SCENE if rooftop_variant else STAIR_GENERIC_SCENE
	var visual := packed.instantiate() as Node3D
	visual.name = (
		"ImportedStairwellRooftop12M"
		if rooftop_variant
		else "ImportedStairwellGeneric12M"
	)
	visual.position = upper_interface
	# 默认 local +X；旋转后精确朝向 north/south/east/west 任一核心边。
	visual.rotation.y = atan2(-outward.z, outward.x)
	visual.set_meta(
		"asset_id",
		"ENV-TOWER-STAIRWELL-ROOFTOP-12M"
		if rooftop_variant
		else "ENV-TOWER-STAIRWELL-GENERIC-12M"
	)
	visual.set_meta("asset_version", "v002")
	visual.set_meta("blender_source_version", "v021")
	connector.add_child(visual)
	if connector.name == &"Stair_B" and outward.is_equal_approx(Vector3.RIGHT):
		var wall := STAIR_LANDING_WALL_SLOT.wall_mesh(visual)
		var dressing := visual.find_child(str(STAIR_LANDING_WALL_SLOT.DRESSING_MESH), true, false) as MeshInstance3D
		var cut := STAIR_LANDING_WALL_SLOT.without_slot(visual, wall)
		var cut_dressing := STAIR_LANDING_WALL_SLOT.without_slot(visual, dressing, true)
		if cut == null or cut_dressing == null:
			push_error("99F east elevator wall did not match the original stair slot")
		else:
			wall.mesh = cut
			dressing.mesh = cut_dressing
	var walkable_collision_count := _add_imported_stair_collisions(visual)
	connector.set_meta("walkable_collision_count", walkable_collision_count)
	var enclosure_collision_count := 0
	for body_value in visual.find_children("*", "StaticBody3D", true, false):
		var body := body_value as StaticBody3D
		if body != null and bool(body.get_meta("stair_enclosure_collision", false)):
			enclosure_collision_count += 1
	connector.set_meta("enclosure_collision_count", enclosure_collision_count)
	_stair_support_surface_count += walkable_collision_count
	_add_stairwell_turn_rail(connector, visual)


## 折返平台护栏：几何写在楼梯间装配根局部坐标系，只做恒等挂载。
##
## 挂载时机必须在 `_add_imported_stair_collisions()` **之后** —— 那个函数会遍历
## `visual` 子树里所有 MeshInstance3D 并按名字决定是否生成 trimesh 碰撞；
## 护栏的网格名不含 `Walkable` / `EnclosureWall_`，提前挂进去虽然不生成碰撞，
## 但会让「围护碰撞数」这类计数依赖遍历顺序。挂完再补，语义最干净。
func _add_stairwell_turn_rail(connector: Node3D, visual: Node3D) -> void:
	if STAIR_TURN_RAIL_SCENE == null:
		push_error("STAIR_TURN_RAIL_SCENE 缺失：折返平台将无护栏")
		return
	var rail := STAIR_TURN_RAIL_SCENE.instantiate() as Node3D
	if rail == null:
		push_error("折返平台护栏实例化失败")
		return
	rail.name = "StairwellTurnRail"
	# 恒等：资产几何已经是装配根局部坐标。禁止在这里加 position/rotation —— 
	# 一加就会让 A（yaw π）与 B（yaw 0）两个装配根各自错位。
	visual.add_child(rail)
	var segment_count := 0
	for body_value in rail.find_children("*", "StaticBody3D", true, false):
		var body := body_value as StaticBody3D
		if body != null:
			body.set_meta("stair_turn_rail_collision", true)
			segment_count += 1
	rail.set_meta("asset_id", STAIR_TURN_RAIL_ASSET_ID)
	rail.set_meta("asset_version", "v001")
	rail.set_meta("rail_segment_count", segment_count)
	connector.set_meta("stair_turn_rail_segment_count", segment_count)
	connector.set_meta("stair_turn_rail_asset_id", STAIR_TURN_RAIL_ASSET_ID)


func _add_imported_stair_collisions(root: Node) -> int:
	var walkable_count := 0
	# 可走楼板和四面围护都直接从同一个可视Mesh生成同形碰撞。不能再用
	# 整段路径包围盒估算楼梯墙，否则包围盒会跨过接驳走廊伸进相邻房间，
	# 形成没有视觉组件对应的空气墙。
	var is_walkable := root is MeshInstance3D and "Walkable" in root.name
	# v002 的合并Walkable只保留来源追溯。摄像机净空由运行包装中的
	# 下跑专用代理负责，避免上跑/北向台阶面触发动态镜头。
	var is_camera_stair_slab := false
	var is_enclosure_wall := (
		root is MeshInstance3D
		and "EnclosureWall_" in root.name
	)
	if is_walkable or is_enclosure_wall:
		var mesh_instance := root as MeshInstance3D
		if mesh_instance.mesh != null:
			var shape := mesh_instance.mesh.create_trimesh_shape()
			if shape != null:
				var body := StaticBody3D.new()
				body.name = "%sCollisionBody" % mesh_instance.name
				# v002 的 Walkable 含离散踏步和楼板竖直唇边；它只保留给
				# 摄像机净空探针，角色通行改用下方连续坡面，避免卡台阶。
				body.collision_layer = 0 if is_walkable else 1
				body.collision_mask = 0
				body.set_meta("stair_enclosure_collision", is_enclosure_wall)
				body.set_meta("camera_stair_slab", is_camera_stair_slab)
				if is_camera_stair_slab:
					body.set_meta("camera_stair_slab_role", "combined_floor_and_flights")
				body.set_meta("source_visual_name", mesh_instance.name)
				body.set_meta("camera_only_walkable_source", false)
				mesh_instance.add_child(body)
				var collision := CollisionShape3D.new()
				collision.name = "%sCollisionShape" % mesh_instance.name
				collision.shape = shape
				collision.disabled = true
				collision.set_meta("persistent_stair_support", is_walkable)
				body.add_child(collision)
				if is_walkable:
					walkable_count += 1
	for child in root.get_children():
		walkable_count += _add_imported_stair_collisions(child)
	return walkable_count


func _plan_room_layout() -> void:
	# 门槽由连接两端的真实 5m 墙组件求交，不再各自选择“离房间中心最近”的槽。
	# 这保证房间旋转或奇偶格尺寸混接时，两扇门仍落在同一条 5m 通道中心线上。
	for room in _rooms:
		if room == null:
			continue
		for side in room.doors:
			var target_id := str(room.door_targets.get(side, ""))
			var explicit_port := room.get_connection_port_towards(target_id)
			if not explicit_port.is_empty():
				room.set_meta(
					"tower_wall_door_offset_%s" % side,
					float(explicit_port.get("lane_m", 0.0))
				)
				room.set_meta(
					"room_door_port_id_%s" % side,
					str(explicit_port.get("port_id", ""))
				)
				continue
			var target := _room_by_id.get(target_id) as DungeonRoom3D
			var target_side := _find_reciprocal_door_side(target, room.room_id)
			var shared_along := _shared_door_lane(room, side, target, target_side)
			var room_axis_center := (
				room.global_position.x
				if side in ["north", "south"]
				else room.global_position.z
			)
			room.set_meta(
				"tower_wall_door_offset_%s" % side,
				shared_along - room_axis_center
			)
	for room in _rooms:
		if room == null:
			continue
		for side in room.doors:
			room.set_meta(
				"room_door_world_%s" % side,
				_room_door_world_position(room, side)
			)


func _find_reciprocal_door_side(room: DungeonRoom3D, target_room_id: String) -> String:
	if room == null:
		return ""
	for side in room.doors:
		if str(room.door_targets.get(side, "")) == target_room_id:
			return side
	return ""


func _shared_door_lane(
	room: DungeonRoom3D,
	side: String,
	target: DungeonRoom3D,
	target_side: String
) -> float:
	# 门槽算法唯一实现在 RoomDoorLane；白盒版图导出与校验共用同一份，
	# 不再各自复刻，避免两侧静默分叉。
	var room_lanes := _door_lane_candidates(room, side)
	if room_lanes.is_empty():
		return room.global_position.x if side in ["north", "south"] else room.global_position.z
	var desired := float(room_lanes[0])
	if target != null:
		desired = (
			(room.global_position.x + target.global_position.x) * 0.5
			if side in ["north", "south"]
			else (room.global_position.z + target.global_position.z) * 0.5
		)
	return ROOM_DOOR_LANE.pick_shared(
		room_lanes, _door_lane_candidates(target, target_side), desired
	)


func _door_lane_candidates(room: DungeonRoom3D, side: String) -> Array[float]:
	if room == null or side.is_empty():
		return [] as Array[float]
	var dimensions := room.get_dimensions()
	var length := dimensions.x if side in ["north", "south"] else dimensions.y
	var axis_center := (
		room.global_position.x
		if side in ["north", "south"]
		else room.global_position.z
	)
	return ROOM_DOOR_LANE.world_candidates(axis_center, length)


func _room_door_world_position(room: DungeonRoom3D, side: String) -> Vector3:
	var target_id := str(room.door_targets.get(side, ""))
	var explicit_port := room.get_connection_port_towards(target_id)
	if not explicit_port.is_empty():
		var raw_position := explicit_port.get("position_m", []) as Array
		if raw_position.size() >= 2:
			return room.to_global(Vector3(float(raw_position[0]), float(explicit_port.get("height_m", 0.0)), float(raw_position[1])))
	var outward := {
		"north": Vector3(0, 0, -1),
		"south": Vector3(0, 0, 1),
		"west": Vector3(-1, 0, 0),
		"east": Vector3(1, 0, 0),
	}.get(side, Vector3(-1, 0, 0)) as Vector3
	var dimensions := room.get_dimensions()
	var half_extent := dimensions.y * 0.5 if side in ["north", "south"] else dimensions.x * 0.5
	# 如果是塔楼房间，门偏到沿墙最近模块位置（5m 偶数段会偏 ±2.5m）。
	var door_offset_along := 0.0
	if room.has_meta("tower_wall_door_offset_%s" % side):
		door_offset_along = float(room.get_meta("tower_wall_door_offset_%s" % side))
	var along_axis := Vector3(1, 0, 0) if side in ["north", "south"] else Vector3(0, 0, 1)
	return room.global_position + outward * half_extent + along_axis * door_offset_along


## 本房的墙体是否已由设计源的**静态布局场景**接管（远征 authored 房间）。
##
## 判据取自 `DungeonRoom3D._build_shell()` 的静态分支所落的房间 meta，
## 不是"关卡是不是远征"——`mode = constrained` 的远征关卡几何由种子现算，
## 走廊仍是它的一部分，不能一并跳过。
func _room_walls_owned_by_static_layout(room: DungeonRoom3D) -> bool:
	if room == null:
		return false
	# 两种「几何归房间自己」的情形，走同一个结论（不补 5m 塔楼墙）：
	#   ① 静态布局场景已装载（远征02 的逐房烘焙壳体）；
	#   ② 程序化壳体（远征03 的 flow 房间，`procedural_shell`）。
	# 共同点是「门位不在 5m 模块中心上」—— 塔楼走廊模型按 5m 栅格铺墙，
	# 硬补的结果就是在房间内部刷出 11.9m 高、带碰撞的塔楼墙（业主 2026-10-28
	# 报的"进房后刷出 11.9 米的墙和空阻挡"）。
	if bool(room.get_meta("room_owns_walls", false)):
		return true
	return (
		bool(room.get_meta("static_layout_scene_loaded", false))
		and not str(room.get_meta("static_layout_scene_path", "")).is_empty()
	)


func _build_tower_horizontal_corridor(
	from_room: DungeonRoom3D,
	to_room: DungeonRoom3D,
	index: int,
	edge: String
) -> void:
	var delta := to_room.global_position - from_room.global_position
	var horizontal_x := absf(delta.x) >= absf(delta.z)
	var direction := Vector3(signf(delta.x), 0.0, 0.0) if horizontal_x else Vector3(0.0, 0.0, signf(delta.z))
	var from_side := "east" if direction.x > 0.0 else "west" if direction.x < 0.0 else "south" if direction.z > 0.0 else "north"
	var to_side := _opposite_direction(from_side)
	# 显式端口允许门洞偏离房间中心，甚至让两房中心形成斜向偏移；连接侧必须读取
	# edge 拓扑，不能再用中心差猜测。旧关卡没有显式端口时保留历史推导。
	var declared_sides := _edge_door_sides_by_key.get(edge, {}) as Dictionary
	if declared_sides.has(from_room.room_id) and declared_sides.has(to_room.room_id):
		from_side = str(declared_sides[from_room.room_id])
		to_side = str(declared_sides[to_room.room_id])
		horizontal_x = from_side in ["east", "west"]
	# 两端房都由设计源静态布局自持墙体（远征 authored 关卡）时，**不生成走廊几何**：
	#
	# 设计源已把相邻两房**逐房共墙**排死（远征02 实测 25/25 对父子房贴合到 0.00m），
	# 门墙也逐扇烘进各自的静态布局（长廊 room_02 一间就有 10 面 `wall_door_5m_h3`），
	# 所以根本不存在"门厅与门厅之间要补一段走廊"这回事。
	#
	# 而塔楼这套走廊模型表达不了这种拓扑：它**一面墙只认一扇门** ——
	# `RoomDoor3D` 按 `room.doors` 里最多 4 个方向各建一个节点，
	# `_room_door_world_position(room, side)` 每面墙只返回那一扇。
	# 远征02 的长廊一间房有 11 扇门（5 西 + 5 东 + 1 南 + 1 北），
	# 10 扇侧墙门被塌成 2 扇 ⇒ 门间距离被算成 15~60m ⇒ 在**错误位置**
	# 凭空铺出地板与双侧墙（修复前实测 286 段墙 / 143 块地板 / 46 个挡人碰撞体，
	# 就是业主看到的"刷出一堆通用墙、排列很糟糕、很多空阻挡"）。
	#
	# 判据用「静态布局是否已接管本房墙体」，而不是 `is_expedition()`：
	# `mode = constrained` 的远征01 几何由种子现算、走廊本来就是它的一部分，
	# 判据不成立 ⇒ 行为逐字不变。
	var static_layout_owns_walls := (
		_room_walls_owned_by_static_layout(from_room)
		and _room_walls_owned_by_static_layout(to_room)
	)
	# 走廊端点必须取真实门组件坐标；房间中心不能代替门位。
	var start := _room_door_world_position(from_room, from_side)
	var end := _room_door_world_position(to_room, to_side)
	if static_layout_owns_walls:
		# 一墙多门时这两个坐标本就无意义（取到的是同侧第一扇门），
		# 且其间距会被下面当成"走廊长度"。统一退回两房房间中心的连线中点，
		# 让 meta 自洽（长度 0、无几何），不再让错误坐标流进 registry。
		var contact_mid := (from_room.global_position + to_room.global_position) * 0.5
		start = contact_mid
		end = contact_mid
	# 只检查垂直于走廊轴线的偏差，门间距离是走廊长度，不是错位量。
	var tangent_error := absf(start.z - end.z) if horizontal_x else absf(start.x - end.x)
	if tangent_error > 0.01 and not static_layout_owns_walls:
		push_error(
			"Tower corridor %s door modules are off the 5m lane by %.3fm" % [
				edge, tangent_error,
			]
		)
	var center := (start + end) * 0.5
	var length := start.distance_to(end)
	var connector := Node3D.new()
	connector.name = "TowerRoomCorridor_%02d" % index
	connector.set_meta("is_vertical_connector", false)
	connector.set_meta("from_room_id", from_room.room_id)
	connector.set_meta("to_room_id", to_room.room_id)
	connector.set_meta("passage_width", TOWER_GEOMETRY.GRID_UNIT_M)
	connector.set_meta("start_door_position", start)
	connector.set_meta("end_door_position", end)
	connector.set_meta("door_tangent_error_m", tangent_error)
	var module_count := maxi(
		1,
		int(round(length / TOWER_GEOMETRY.GRID_UNIT_M))
	)
	connector.set_meta("module_count", module_count)
	connector.set_meta("floor_module_count", module_count)
	connector.set_meta("wall_module_count", module_count * 2)
	connector.set_meta(
		"module_coverage_length_m",
		float(module_count) * TOWER_GEOMETRY.GRID_UNIT_M
	)
	connector.visible = false
	connector.process_mode = Node.PROCESS_MODE_DISABLED
	# 塔楼落 Blocks/Battle，远征落 Blocks/Expedition——远征关卡必须是自持的干净场景。
	_connector_block().add_child(connector)
	connector.name = "Corridor_%02d" % index
	_corridor_by_edge[edge] = connector
	connector.set_meta("edge_key", edge)
	connector.set_meta("spatial_registry_position", center)
	if GameplaySpatialRegistry3D != null:
		GameplaySpatialRegistry3D.register_node(connector, GameplaySpatialRegistry3D.KIND_CONNECTOR)
	# Boss竞技场与下行大厅共墙，两个门洞重合即构成通道；保留连接器状态节点，
	# 但不生成零长度地板或墙碰撞，避免透明阻挡。
	# 同一分支也覆盖「静态布局自持墙体」的远征房间：连接器只留拓扑与开门判定，
	# 地板/墙/碰撞一件都不生成 —— 那些几何全部由各房静态布局自带。
	if length <= 0.05 or static_layout_owns_walls:
		connector.set_meta("module_count", 0)
		connector.set_meta("floor_module_count", 0)
		connector.set_meta("wall_module_count", 0)
		connector.set_meta("module_coverage_length_m", 0.0)
		if static_layout_owns_walls:
			connector.set_meta("corridor_geometry_owned_by_static_layout", true)
		return

	# 门到门距离始终是5m网格的整数倍。地面与双侧墙按实际长度逐格排布，
	# 但重复模块由 MultiMesh 批量提交，避免随机层一次生成后节点数随通道长度暴涨。
	# 不能只在中点放一块5m墙、再用整段碰撞补齐，否则长通道会形成空气墙。
	var perpendicular := Vector3(0.0, 0.0, 1.0) if horizontal_x else Vector3(1.0, 0.0, 0.0)
	var direction_from_start := start.direction_to(end)
	var floor_transforms: Array[Transform3D] = []
	var wall_transforms: Array[Transform3D] = []
	var wall_basis := Basis.IDENTITY if horizontal_x else Basis(Vector3.UP, PI * 0.5)
	var wall_mesh := _get_corridor_wall_module_mesh()
	# v003墙源网格已原生制作成11.9m，底面保持Y=0；阻挡为完整12m。
	# 水平走廊和楼梯接驳走廊必须共用该源资产，禁止再以运行时缩放凑高度。
	var wall_floor_offset_y := (
		-wall_mesh.get_aabb().position.y
		if wall_mesh != null
		else 0.0
	)
	for module_index in range(module_count):
		var module_center := (
			start
			+ direction_from_start * TOWER_GEOMETRY.GRID_UNIT_M
			* (float(module_index) + 0.5)
		)
		# v002 地砖是 centered_slab，顶面自带 +0.1505m，与 TowerFloorStage3D 的
		# 楼层地砖顶面（标称层高 + 0.1505）天然齐平，所以摆放点直接落在行走面，
		# 不再需要旧 v001（底面原点）时代的 +0.015 抬升。
		floor_transforms.append(
			Transform3D(Basis.IDENTITY, module_center)
		)
		for side_sign in [-1.0, 1.0]:
			# 与楼梯接驳走廊同一口径：墙件装饰面朝局部 +Z，走廊两侧墙必须相向
			# （各自朝走廊内）⇒ 世界南（东）侧那面比北（西）侧多转 180°，
			# 否则那一侧会把结构背板朝向通道（2026-10-12 主人报的就是这个）。
			var side_basis := (
				wall_basis * Basis(Vector3.UP, PI) if side_sign > 0.0 else wall_basis
			)
			wall_transforms.append(
				Transform3D(
					side_basis,
					module_center
					+ perpendicular * side_sign
					* (TOWER_GEOMETRY.GRID_UNIT_M * 0.5)
					+ Vector3.UP * wall_floor_offset_y
				)
			)
	_add_horizontal_corridor_multimesh(
		connector,
		"ImportedCorridorFloorGrid5M",
		_get_corridor_floor_module_mesh(),
		floor_transforms,
		"ENV-TOWER-FLOOR-TILE-5M",
		"floor"
	)
	_add_horizontal_corridor_multimesh(
		connector,
		"ImportedCorridorWallGrid5M",
		wall_mesh,
		wall_transforms,
		"ENV-TOWER-WALL-SOLID-5M",
		"wall"
	)
	# 两侧碰撞保持整段连续盒体，不在5m拼缝处分割，避免角色和子弹卡缝。
	for side_sign in [-1.0, 1.0]:
		var wall_size := (
			Vector3(length, FLOOR_HEIGHT, 0.30)
			if horizontal_x
			else Vector3(0.30, FLOOR_HEIGHT, length)
		)
		_add_connector_box(
			connector,
			"CorridorWallCollision_%s" % ("L" if side_sign < 0.0 else "R"),
			center + perpendicular * side_sign * (TOWER_GEOMETRY.GRID_UNIT_M * 0.5) + Vector3.UP * (FLOOR_HEIGHT * 0.5),
			wall_size,
			Vector3.ZERO,
			false,
			true,
			# 只让东西向通道世界南侧的实墙参与固定镜头抬升；
			# 南北向通道的两侧是东/西墙，不应触发。
			horizontal_x and side_sign > 0.0
		)
	connector.set_meta(
		"south_camera_wall_count",
		1 if horizontal_x else 0
	)

func _add_horizontal_corridor_multimesh(
	connector: Node3D,
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	asset_id: String,
	module_kind: String
) -> void:
	if mesh == null or transforms.is_empty():
		push_error("Tower corridor %s mesh is unavailable" % module_kind)
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in range(transforms.size()):
		multimesh.set_instance_transform(index, transforms[index])
	var visual := MultiMeshInstance3D.new()
	visual.name = node_name
	visual.multimesh = multimesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	visual.set_meta("asset_id", asset_id)
	visual.set_meta("horizontal_corridor_module_batch", true)
	visual.set_meta("corridor_module_kind", module_kind)
	visual.set_meta("corridor_module_instance_count", transforms.size())
	if module_kind == "wall":
		visual.set_meta("logical_height_m", TOWER_GEOMETRY.WALL_LOGICAL_HEIGHT_M)
		visual.set_meta("visual_height_m", TOWER_GEOMETRY.WALL_VISUAL_HEIGHT_M)
		visual.set_meta("visual_top_clearance_m", TOWER_GEOMETRY.WALL_VISUAL_TOP_CLEARANCE_M)
		visual.set_meta("uses_native_wall_visual_height", true)
	var module_origins := PackedVector3Array()
	var module_facings := PackedVector3Array()
	for module_transform in transforms:
		module_origins.append(module_transform.origin)
		# 墙件装饰面 = 局部 +Z。记下世界水平法向，供门禁断言「走廊两侧相向」。
		var facing := module_transform.basis * Vector3(0.0, 0.0, 1.0)
		facing.y = 0.0
		module_facings.append(facing.normalized())
	# Dummy/headless 渲染器不会回读 MultiMesh transform buffer；保留生成坐标清单，
	# 让网格、覆盖范围和随机种子回归仍可精确验证。
	visual.set_meta("corridor_module_origins", module_origins)
	if module_kind == "wall":
		visual.set_meta("corridor_wall_facings", module_facings)
	connector.add_child(visual)


func _get_corridor_floor_module_mesh() -> Mesh:
	if _corridor_floor_module_mesh == null:
		_corridor_floor_module_mesh = _mesh_from_packed_scene(TOWER_FLOOR_TILE_SCENE)
	return _corridor_floor_module_mesh


func _get_corridor_wall_module_mesh() -> Mesh:
	if _corridor_wall_module_mesh == null:
		_corridor_wall_module_mesh = _mesh_from_packed_scene(TOWER_WALL_SCENE)
	return _corridor_wall_module_mesh


## 从模块 Prefab 取「用于批渲染的单一 Mesh 资源」。
## 走 TowerGeometry3D 的唯一解析入口（按 metadata/visual_node_name 声明），
## 不再本地递归取第一个 MeshInstance3D。
func _mesh_from_packed_scene(scene: PackedScene) -> Mesh:
	if scene == null:
		return null
	var instance := scene.instantiate()
	var mesh := TOWER_GEOMETRY.resolve_visual_mesh(instance)
	instance.free()
	return mesh

func _build_stair_approach_corridor(
	connector: Node3D,
	start: Vector3,
	end: Vector3,
	label: String,
	open_south_module := -1,
	flush_floor := false,
	camera_slabs := false
) -> void:
	var delta := end - start
	delta.y = 0.0
	var length := delta.length()
	if length <= 0.05:
		return
	var along_x := absf(delta.x) >= absf(delta.z)
	var module_count := maxi(
		1,
		int(round(length / TOWER_GEOMETRY.GRID_UNIT_M))
	)
	var direction := delta.normalized()
	var center := (start + end) * 0.5
	center.y = start.y
	var perpendicular := (
		Vector3(0.0, 0.0, 1.0)
		if along_x
		else Vector3(1.0, 0.0, 0.0)
	)
	var wall_rotation_y := 0.0 if along_x else PI * 0.5
	for module_index in range(module_count):
		var module_center := (
			start
			+ direction * TOWER_GEOMETRY.GRID_UNIT_M
			* (float(module_index) + 0.5)
		)
		var floor_tile := TOWER_FLOOR_TILE_SCENE.instantiate() as Node3D
		floor_tile.name = "StairApproachFloor_%s_I%02d" % [
			label,
			module_index,
		]
		# 与水平走廊同一口径：v002 地砖顶面自带 +0.1505m，摆放点落在行走面即可。
		floor_tile.position = module_center
		if flush_floor:
			floor_tile.position.y += OFFICE_APPROACH_TILE_ORIGIN_Y
			floor_tile.scale.z = TOWER_GEOMETRY.PASSAGE_WIDTH_M / TOWER_GEOMETRY.GRID_UNIT_M
		floor_tile.set_meta("asset_id", "ENV-TOWER-FLOOR-TILE-5M")
		floor_tile.set_meta("stair_approach_corridor", true)
		if camera_slabs:
			_add_stair_approach_camera_slab(connector, floor_tile)
		connector.add_child(floor_tile)
		for side_sign in [-1.0, 1.0]:
			if side_sign > 0.0 and module_index == open_south_module:
				continue
			var wall := TOWER_WALL_SCENE.instantiate() as Node3D
			wall.name = "StairApproachWall_%s_%s_I%02d" % [
				label,
				"A" if side_sign < 0.0 else "B",
				module_index,
			]
			wall.position = (
				module_center
				+ perpendicular * side_sign
				* (TOWER_GEOMETRY.PASSAGE_WIDTH_M * 0.5)
			)
			# 墙件（塔楼 A 套）装饰面朝局部 +Z —— 见
			# art_source/environments/tower_descent_3d/source/wall_height12/
			# export_env_tower_wall_solid_5m_v004.py（forward_axis="+Z"）。
			# 走廊是通道，两侧墙必须「装饰面各自朝走廊内」⇒ 两面朝向相差 180°。
			# 2026-10-12 主人报「99F 基地东/西两条走廊的南面墙反面朝走廊」：
			# 此前两侧共用 wall_rotation_y，世界南（东）侧那面把结构背板朝了通道。
			wall.rotation.y = wall_rotation_y + (PI if side_sign > 0.0 else 0.0)
			wall.set_meta("asset_id", "ENV-TOWER-WALL-SOLID-5M")
			wall.set_meta("stair_approach_corridor", true)
			wall.set_meta("wall_facing_sign", 1.0 if side_sign > 0.0 else -1.0)
			wall.set_meta("logical_height_m", TOWER_GEOMETRY.WALL_LOGICAL_HEIGHT_M)
			wall.set_meta("visual_height_m", TOWER_GEOMETRY.WALL_VISUAL_HEIGHT_M)
			wall.set_meta("visual_top_clearance_m", TOWER_GEOMETRY.WALL_VISUAL_TOP_CLEARANCE_M)
			wall.set_meta("uses_native_wall_visual_height", true)
			wall.set_meta("source_visual_version", "v004")
			connector.add_child(wall)
	for side_sign in [-1.0, 1.0]:
		var side_name := (
			("North" if side_sign < 0.0 else "South")
			if along_x
			else ("West" if side_sign < 0.0 else "East")
		)
		var runs := [Vector2(0.0, length)]
		if side_sign > 0.0 and open_south_module >= 0:
			var gap_start := open_south_module * TOWER_GEOMETRY.GRID_UNIT_M
			runs = [Vector2(0.0, gap_start), Vector2(gap_start + TOWER_GEOMETRY.GRID_UNIT_M, length)]
		for span: Vector2 in runs:
			var span_length := span.y - span.x
			if span_length <= 0.0:
				continue
			_add_connector_box(
				connector,
				"StairApproachWall_%s_%s" % [label, side_name],
				center + direction * ((span.x + span.y - length) * 0.5)
				+ perpendicular * side_sign * (TOWER_GEOMETRY.PASSAGE_WIDTH_M * 0.5)
				+ Vector3.UP * (FLOOR_HEIGHT * 0.5),
				Vector3(span_length, FLOOR_HEIGHT, 0.30) if along_x else Vector3(0.30, FLOOR_HEIGHT, span_length),
				Vector3.ZERO, false, true, along_x and side_sign > 0.0
			)
	connector.set_meta(
		"stair_approach_%s_module_count" % label.to_lower(),
		module_count
	)


func _add_stair_approach_camera_slab(connector: Node3D, tile: Node3D) -> void:
	# Read the actual module envelope (including the office entry half tile).
	# Do not span the doorway or fill the gap between the two flights.
	var bounds := tile.transform * TOWER_GEOMETRY.resolve_visual_bounds(tile)
	if bounds.has_volume():
		_add_stair_camera_box(connector, "%sCameraSlab" % tile.name, bounds.get_center(),
			bounds.size, Vector3.ZERO, STAIR_UNDERSIDE_CAMERA_LAYER, "approach")


func _configure_stairwell_camera_walls(connector: Node3D) -> void:
	# 楼梯间同样只让世界南侧朝北的可视墙触发抬镜。直接依据导入墙体的
	# 世界AABB选择最南侧水平墙，避免组件旋转后依赖不稳定的本地名称。
	var south_body: StaticBody3D = null
	var south_z := -INF
	for value in connector.find_children("*", "StaticBody3D", true, false):
		var body := value as StaticBody3D
		if body == null or not bool(body.get_meta("stair_enclosure_collision", false)):
			continue
		body.set_meta("camera_lower_wall", false)
		var visual := body.get_parent() as MeshInstance3D
		if visual == null or visual.mesh == null:
			continue
		var world_aabb := visual.global_transform * visual.get_aabb()
		if world_aabb.size.x <= world_aabb.size.z:
			continue
		var center_z := world_aabb.get_center().z
		if center_z > south_z:
			south_z = center_z
			south_body = body
	if south_body != null:
		south_body.set_meta("camera_lower_wall", true)
		return

	# v002 为降低运行节点数把四面围护合并成一个 Mesh。合并网格的世界
	# AABB不再能选出单独南墙；玩法围护仍使用原同形碰撞，这里只补一片
	# camera-only 代理，避免把东西墙/北墙错误识别为角色身后的下方墙。
	var enclosure_visual: MeshInstance3D = null
	for value in connector.find_children("*", "MeshInstance3D", true, false):
		var mesh := value as MeshInstance3D
		if mesh != null and mesh.mesh != null and "EnclosureWall_" in mesh.name:
			enclosure_visual = mesh
			break
	if enclosure_visual == null:
		return
	var bounds := enclosure_visual.global_transform * enclosure_visual.get_aabb()
	var proxy := StaticBody3D.new()
	proxy.name = "StairwellSouthCameraWallProxy"
	proxy.collision_layer = GameDesignConfig.COLLISION_LAYER_CAMERA_ONLY
	proxy.collision_mask = 0
	proxy.set_meta("camera_lower_wall", true)
	proxy.set_meta("stair_camera_wall_proxy", true)
	connector.add_child(proxy)
	proxy.global_position = Vector3(
		bounds.get_center().x,
		bounds.get_center().y,
		bounds.end.z - 0.15
	)
	var collision := CollisionShape3D.new()
	collision.name = "StairwellSouthCameraWallShape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(bounds.size.x, 0.3), maxf(bounds.size.y, 0.3), 0.30)
	collision.shape = shape
	proxy.add_child(collision)


func _add_unified_stair_support(
	root: Node3D, origin: Vector3, outward: Vector3, tangent: Vector3,
	lower_floor_y := -FLOOR_HEIGHT, complete_camera_slabs := false
) -> void:
	# 平台完整宽度与梯跑端点共用同一组顶点；专用底板存在时，不重复生成下平台。
	var xs := [0.0, TOWER_GEOMETRY.STAIR_LOWER_LANE_OFFSET_M - STAIR_WIDTH * 0.5,
		TOWER_GEOMETRY.STAIR_LOWER_LANE_OFFSET_M + STAIR_WIDTH * 0.5,
		TOWER_GEOMETRY.STAIR_UPPER_LANE_OFFSET_M - STAIR_WIDTH * 0.5,
		TOWER_GEOMETRY.STAIR_UPPER_LANE_OFFSET_M + STAIR_WIDTH * 0.5, 15.0]
	var start := TOWER_GEOMETRY.STAIR_RUN_START_M
	var end := TOWER_GEOMETRY.STAIR_RUN_END_M
	var quads: Array = []
	var landing_levels := [0.0, lower_floor_y] if is_equal_approx(lower_floor_y, -FLOOR_HEIGHT) else [0.0]
	for i in range(xs.size() - 1):
		for level in landing_levels:
			quads.append([Vector3(xs[i], level, -2.5), Vector3(xs[i+1], level, -2.5), Vector3(xs[i+1], level, start), Vector3(xs[i], level, start)])
		quads.append([Vector3(xs[i], -FLOOR_HEIGHT * 0.5, end), Vector3(xs[i+1], -FLOOR_HEIGHT * 0.5, end), Vector3(xs[i+1], -FLOOR_HEIGHT * 0.5, 27.5), Vector3(xs[i], -FLOOR_HEIGHT * 0.5, 27.5)])
	for lane in [1, 3]:
		var start_height := lower_floor_y if lane == 1 else 0.0
		var end_height := -FLOOR_HEIGHT * 0.5
		# 每跑只用一个从坡脚到坡顶的平面；可见踏步不参与角色碰撞。
		quads.append([
			Vector3(xs[lane], start_height, start),
			Vector3(xs[lane+1], start_height, start),
			Vector3(xs[lane+1], end_height, end),
			Vector3(xs[lane], end_height, end),
		])
	var vertices: Array[Vector3] = []
	var lookup := {}
	var indices: Array[int] = []
	var edges := {}
	for quad in quads:
		var ids: Array[int] = []
		for vertex in quad:
			if not lookup.has(vertex):
				lookup[vertex] = vertices.size()
				vertices.append(vertex)
			ids.append(lookup[vertex])
		indices.append_array([ids[0], ids[1], ids[2], ids[0], ids[2], ids[3]])
		for i in range(4):
			var a := ids[i]
			var b := ids[(i + 1) % 4]
			var key := Vector2i(mini(a,b), maxi(a,b))
			if edges.has(key):
				edges.erase(key)
			else:
				edges[key] = Vector2i(a,b)
	var count := vertices.size()
	for i in range(count):
		vertices.append(vertices[i] - Vector3.UP * 0.20)
	var top_count := indices.size()
	for i in range(0, top_count, 3):
		indices.append_array([indices[i+2]+count, indices[i+1]+count, indices[i]+count])
	for edge: Vector2i in edges.values():
		indices.append_array([edge.y, edge.x, edge.x+count, edge.y, edge.x+count, edge.y+count])
	var faces := PackedVector3Array()
	for i in indices:
		var v := vertices[i]
		faces.append(origin + outward * v.x + tangent * v.z + Vector3.UP * v.y)
	var body := StaticBody3D.new()
	body.name = "StairUnifiedSupport"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("stair_surface_raise_m", 0.0)
	body.set_meta("stair_flight_plane_count", 2)
	body.set_meta("stair_surface_segment_count_per_flight", 1)
	var collision := CollisionShape3D.new()
	collision.name = "ContinuousFloorFlightsLanding"
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	collision.shape = shape
	collision.set_meta("persistent_stair_support", true)
	body.add_child(collision)
	root.add_child(body)
	if complete_camera_slabs:
		_add_complete_stair_camera_slabs(root, origin, outward, tangent)
	else:
		_add_lower_flight_camera_slab(root, origin, outward, tangent)
	_add_upper_landing_guards(root, origin, outward, tangent)


func _add_complete_stair_camera_slabs(root: Node3D, origin: Vector3, outward: Vector3, tangent: Vector3) -> void:
	# Both v021 stair meshes share these measured Walkable dimensions. The decorative
	# steps sit on 5m-wide inclined slabs, not on the 6m-wide player support ramps.
	const FLIGHT_SLOPE_DROP := 5.983
	const FLIGHT_DEPTH := 0.30
	const FLIGHT_END_OFFSET := 0.0085
	var half_drop := FLOOR_HEIGHT * 0.5
	var yaw := atan2(tangent.x, tangent.z)
	for upper in [false, true]:
		var lane := TOWER_GEOMETRY.STAIR_UPPER_LANE_OFFSET_M if upper else TOWER_GEOMETRY.STAIR_LOWER_LANE_OFFSET_M
		var start_y := -FLIGHT_END_OFFSET if upper else -FLOOR_HEIGHT + FLIGHT_END_OFFSET
		var end_y := -half_drop + FLIGHT_END_OFFSET if upper else -half_drop - FLIGHT_END_OFFSET
		var a := origin + outward * lane + tangent * TOWER_GEOMETRY.STAIR_RUN_START_M + Vector3.UP * start_y
		var b := origin + outward * lane + tangent * TOWER_GEOMETRY.STAIR_RUN_END_M + Vector3.UP * end_y
		var pitch := atan2(FLIGHT_SLOPE_DROP, TOWER_GEOMETRY.RUN_LENGTH_M) * (1.0 if upper else -1.0)
		var rotation := Vector3(pitch, yaw, 0.0)
		var normal := Basis.from_euler(rotation) * Vector3.UP
		var center := (a + b) * 0.5 - normal * FLIGHT_DEPTH * 0.5
		# Stair_B faces east. Lower only its outer (upper) flight's camera proxy, not the walk surface.
		if upper:
			center.y -= 0.30
		_add_stair_camera_box(root, "UpperFlightCameraSlab" if upper else "LowerFlightCameraSlab",
			center,
			Vector3(TOWER_GEOMETRY.GRID_UNIT_M, FLIGHT_DEPTH, a.distance_to(b)), rotation,
			STAIR_UNDERSIDE_CAMERA_LAYER, "upper" if upper else "lower")
	# Upper and turn landings have different footprints. Keep the center of the
	# stairwell open along the flights; a single box covering the well would not.
	# 上平台代理比可视平台再向梯井外侧错开 6m（-2.6221..3.3779 → -8.6221..-2.6221）：
	# 代理原本压在上跑正上方的回镜通道里，角色踩上跑时会被当成头顶楼板。
	for row in [["UpperLandingCameraSlab", 0.0, 15.0, -8.6221, -2.6221, 0.0],
			["TurnLandingCameraSlab", 0.3615, 14.5341, 18.0071, 23.0071, -half_drop]]:
		var center := origin + outward * ((float(row[1]) + float(row[2])) * 0.5)
		center += tangent * ((float(row[3]) + float(row[4])) * 0.5)
		center.y += float(row[5]) - FLIGHT_DEPTH * 0.5
		_add_stair_camera_box(root, str(row[0]), center,
			Vector3(float(row[2]) - float(row[1]), FLIGHT_DEPTH, float(row[4]) - float(row[3])),
			Vector3(0.0, yaw, 0.0), STAIR_UNDERSIDE_CAMERA_LAYER, "landing")


func _add_stair_camera_box(root: Node3D, slab_name: String, center: Vector3, size: Vector3,
	rotation: Vector3, layer: int, role: String) -> void:
	var body := StaticBody3D.new()
	body.name = slab_name
	body.position = center
	body.rotation = rotation
	body.collision_layer = layer
	body.collision_mask = 0
	body.set_meta("camera_stair_slab", true)
	body.set_meta("camera_stair_slab_role", role)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	_stair_camera_guard_shapes.append(collision)


func _add_lower_flight_camera_slab(
	root: Node3D, origin: Vector3, outward: Vector3, tangent: Vector3,
	camera_layer := GameDesignConfig.COLLISION_LAYER_CAMERA_ONLY,
	lower_floor_y := -FLOOR_HEIGHT
) -> void:
	var run_start := TOWER_GEOMETRY.STAIR_RUN_START_M
	var run_end := TOWER_GEOMETRY.STAIR_RUN_END_M
	var start := (
		origin
		+ outward * TOWER_GEOMETRY.STAIR_LOWER_LANE_OFFSET_M
		+ tangent * run_start
		+ Vector3.UP * lower_floor_y
	)
	var end := (
		origin
		+ outward * TOWER_GEOMETRY.STAIR_LOWER_LANE_OFFSET_M
		+ tangent * run_end
		- Vector3.UP * (FLOOR_HEIGHT * 0.5)
	)
	var delta := end - start
	var planar_length := Vector2(delta.x, delta.z).length()
	var body := StaticBody3D.new()
	body.name = "LowerFlightCameraSlab"
	body.position = (start + end) * 0.5
	body.rotation.y = atan2(tangent.x, tangent.z)
	body.rotation.x = -atan2(delta.y, planar_length)
	body.collision_layer = camera_layer
	body.collision_mask = 0
	body.set_meta("camera_stair_slab", true)
	body.set_meta("camera_stair_slab_role", "lower")
	body.set_meta("stair_lower_camera_only", true)
	var shape := BoxShape3D.new()
	shape.size = Vector3(STAIR_WIDTH, 0.12, delta.length())
	var collision := CollisionShape3D.new()
	collision.name = "LowerFlightCameraSlabShape"
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	_stair_camera_guard_shapes.append(collision)


func _add_upper_landing_guards(
	root: Node3D, origin: Vector3, outward: Vector3, tangent: Vector3
) -> void:
	# Blender v021 的楼板边缘栏杆是两段，楼梯上口位于二者之间。
	# 不能在折返中心横放整宽阻挡，否则会把正常转向路线封死。
	var stair_open_min := (
		TOWER_GEOMETRY.STAIR_UPPER_LANE_OFFSET_M
		- STAIR_VISIBLE_GUARD_HALF_WIDTH_M
		+ STAIR_GUARD_CORNER_JOIN_OVERLAP_M
	)
	var stair_open_max := (
		TOWER_GEOMETRY.STAIR_UPPER_LANE_OFFSET_M
		+ STAIR_VISIBLE_GUARD_HALF_WIDTH_M
		- STAIR_GUARD_CORNER_JOIN_OVERLAP_M
	)
	var rail_ranges := [Vector2(0.22, stair_open_min), Vector2(stair_open_max, 14.78)]
	var along_x := absf(outward.x) >= absf(outward.z)
	for range_index in range(rail_ranges.size()):
		var rail_range: Vector2 = rail_ranges[range_index]
		var rail_length := rail_range.y - rail_range.x
		var center := (
			origin
			+ outward * ((rail_range.x + rail_range.y) * 0.5)
			+ tangent * 3.30
			+ Vector3.UP * (STAIR_GUARD_HEIGHT * 0.5)
		)
		_add_connector_box(
			root,
			"StairGuard_UpperLanding_%02d" % range_index,
			center,
			Vector3(rail_length, STAIR_GUARD_HEIGHT, 0.24)
				if along_x else Vector3(0.24, STAIR_GUARD_HEIGHT, rail_length),
			Vector3.ZERO,
			false,
			true
		)


func _add_stair_segment(
	root: Node3D,
	start: Vector3,
	end: Vector3,
	index: int
) -> void:
	var delta := end - start
	var along_x := absf(delta.x) >= absf(delta.z)
	var planar_length := absf(delta.x) if along_x else absf(delta.z)
	if planar_length <= 0.05:
		return
	var length := sqrt(planar_length * planar_length + delta.y * delta.y)
	var center := (start + end) * 0.5
	var rotation := Vector3.ZERO
	if along_x:
		rotation.z = atan(delta.y / delta.x) if absf(delta.x) > 0.01 else 0.0
	else:
		rotation.x = -atan(delta.y / delta.z) if absf(delta.z) > 0.01 else 0.0
	var surface_normal := Basis.from_euler(rotation) * Vector3.UP
	var sloped := absf(delta.y) > 0.05
	# 仅保留楼梯间外的上下门接驳段；内部由单一封闭网格承重。
	var support_size := (
		Vector3(length, 0.20, STAIR_WIDTH)
		if along_x
		else Vector3(STAIR_WIDTH, 0.20, length)
	)
	if index == 0 or index == 9:
		_add_connector_box(
			root,
			"StairApproachSupport_%02d" % index,
			center - surface_normal * 0.10,
			support_size,
			rotation,
			true,
			true
		)
	if sloped:
		# 可见台阶仍来自 Blender；程序层用有厚度的坡面楼板和两侧护栏。
		var perpendicular := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
		var guard_planar_length := planar_length + STAIR_GUARD_COLLISION_OVERLAP_M * 2.0
		var guard_length := length * guard_planar_length / planar_length
		for side_sign in [-1.0, 1.0]:
			var guard_center: Vector3 = (
				center
				+ perpendicular * side_sign * STAIR_VISIBLE_GUARD_HALF_WIDTH_M
				+ surface_normal * (STAIR_GUARD_HEIGHT * 0.5)
			)
			var guard_size := (
				Vector3(guard_length, STAIR_GUARD_HEIGHT, 0.24)
				if along_x
				else Vector3(0.24, STAIR_GUARD_HEIGHT, guard_length)
			)
			_add_connector_box(
				root,
				"StairGuard_%02d" % index,
				guard_center,
				guard_size,
				rotation,
				false,
				true
			)


func _add_connector_box(
	root: Node3D,
	node_name: String,
	position: Vector3,
	size: Vector3,
	rotation: Vector3,
	is_support := false,
	collision_enabled := false,
	camera_lower_wall := false
) -> void:
	var body := StaticBody3D.new()
	body.name = "%sBody" % node_name
	body.position = position
	body.rotation = rotation
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = "%sShape" % node_name
	collision.shape = shape
	# 默认禁用（走廊墙/楼梯护栏/门楣都有视觉 prefab 自带碰撞）。
	# 楼梯围护碰撞只在连接器可见且开放时启用，不能留下隐藏阻挡。
	collision.disabled = not collision_enabled
	collision.set_meta("persistent_stair_support", is_support)
	body.set_meta("camera_lower_wall", camera_lower_wall)
	body.set_meta("stair_guard_collision", node_name.begins_with("StairGuard_"))
	if node_name.begins_with("StairGuard_"):
		body.set_meta("stair_guard_full_coverage", true)
		body.set_meta("stair_guard_visual_half_width_m", STAIR_VISIBLE_GUARD_HALF_WIDTH_M)
	body.add_child(collision)


## 05·吊桥前（胖子展示）的位置触发原点：机房北侧通道上的固定世界点。
##
## 沿革（2026-10-13 业主红框指定改位）：原口径是「桥口正南 10m」
## （`Vector3(bridge_x, y, north_z + 10.0)` = 世界 (20, 0, −22.5)），玩家要横穿整块
## 天台、走到桥口正下方才触发 —— 既**太晚**、又**贴着桥与刷怪点**（`rooftop_bridge_guard`
## 只在它南面 5.5m）。现改为机房北侧通道上的定点，玩家从 99F 上行楼梯口（−28, 0, 2.5）
## 过来、还在通道西段时就触发，离桥口还有 17.2m。
##
## ⚠️ 触发判定是「水平半径 + 垂直带」（`NarrativeDirector3D._evaluate_point`），
## 半径写在剧本 JSON 的 `trigger.radius` 里。半径必须够大才能覆盖这条通道的南北走向：
## 业主红框 7.4m(x) × 23.8m(z)、中心即本点，外接圆半径 12.46；玩家可贴机房北墙
## 走到 z≈−10.4，到本点 13.1。当前取 13.5。**半径调小会在玩家贴着机房或女儿墙走时
## 静默漏触发**（症状：胖子剧情永不触发、日志干净）。
const ROOFTOP_BRIDGE_APPROACH_X := 5.4
const ROOFTOP_BRIDGE_APPROACH_Z := -23.5


## 剧情锚点只读查询；楼梯点沿实际承重中心线，吊桥口取正式路线元数据。
func narrative_anchor(anchor_id: String) -> Variant:
	if is_expedition():
		return null
	var stair_b := _corridor_by_edge.get(_edge_key("facility", "floor_01_entry")) as Node3D
	var stair_a := _corridor_by_edge.get(_edge_key("start", "facility")) as Node3D
	var connector := stair_b if anchor_id.begins_with("stair_b_") else stair_a
	if anchor_id.begins_with("stair_b_") or anchor_id.begins_with("stair_a_") or anchor_id in ["base_west_exit", "rooftop_stair_exit"]:
		if connector == null:
			return null
		var points: Array = connector.get_meta("path_points", [])
		if points.size() < 11:
			return null
		match anchor_id:
			"stair_b_entry": return (points[9] as Vector3) + Vector3.RIGHT * 1.6
			"stair_b_bottom": return points[7]
			"stair_b_up": return points[6]
			"stair_b_middle", "stair_a_middle": return ((points[4] as Vector3) + (points[5] as Vector3)) * 0.5
			"stair_a_bottom": return points[8]
			"stair_a_upper": return ((points[2] as Vector3) + (points[3] as Vector3)) * 0.5
			"base_west_exit": return (points[10] as Vector3) + Vector3.LEFT * 2.3
			"rooftop_stair_exit": return (points[0] as Vector3) + Vector3.RIGHT * 2.0
	var rooftop := _room_by_id.get("start") as DungeonRoom3D
	var route := get_node_or_null("Blocks/Rooftop/CrossTowerRoute") as Node3D
	if rooftop == null or route == null:
		return null
	var bridge_x := route.global_position.x + float(route.get_meta("north_bridge_opening_x", INF))
	if not is_finite(bridge_x):
		return null
	# 桥面第一跨的承重盒南端就是吊桥入口；楼板外框与房心有偏移，不能相减猜位置。
	var bridge_support := route.get_node_or_null("Collision/BridgeSupport_0") as CollisionShape3D
	if bridge_support == null or not (bridge_support.shape is BoxShape3D):
		return null
	var bridge_shape := bridge_support.shape as BoxShape3D
	var mouth := bridge_support.to_global(Vector3(0.0, bridge_shape.size.y * 0.5, bridge_shape.size.z * 0.5))
	var north_z := mouth.z
	match anchor_id:
		"rooftop_bridge_approach":
			# 见 ROOFTOP_BRIDGE_APPROACH_* 的注释：机房北侧通道定点，不再随桥口取点。
			return Vector3(
				ROOFTOP_BRIDGE_APPROACH_X,
				rooftop.global_position.y,
				ROOFTOP_BRIDGE_APPROACH_Z
			)
		"rooftop_bridge_guard": return Vector3(bridge_x, rooftop.global_position.y, north_z + 4.5)
	return null


func _is_player_on_connector(connector: Node3D) -> bool:
	var points: Array = connector.get_meta("path_points", [])
	if points.size() < 2:
		return false
	var lower_y := INF
	var upper_y := -INF
	for point_value in points:
		var point := point_value as Vector3
		lower_y = minf(lower_y, point.y)
		upper_y = maxf(upper_y, point.y)
	if player.global_position.y < lower_y - 0.7 or player.global_position.y > upper_y + 1.0:
		return false
	var player_planar := Vector2(player.global_position.x, player.global_position.z)
	for index in range(points.size() - 1):
		var start := points[index] as Vector3
		var end := points[index + 1] as Vector3
		var a := Vector2(start.x, start.z)
		var b := Vector2(end.x, end.z)
		var segment := b - a
		var length_squared := segment.length_squared()
		if length_squared <= 0.001:
			continue
		var ratio := clampf((player_planar - a).dot(segment) / length_squared, 0.0, 1.0)
		if player_planar.distance_to(a + segment * ratio) <= STAIR_WIDTH * 0.64:
			return true
	return false


func _refresh_edge_visuals(a: String, b: String, opened: bool) -> void:
	var edge := _edge_key(a, b)
	if str(_edge_kind_by_key.get(edge, "horizontal")) != "vertical":
		super(a, b, opened)
		return
	var connector := _corridor_by_edge.get(edge) as Node3D
	if connector == null:
		return
	var side := str(_edge_side_by_key.get(edge, "west"))
	var door_sides := _edge_door_sides_by_key.get(edge, {}) as Dictionary
	var upper_id := str(connector.get_meta("from_room_id", a))
	var lower_id := str(connector.get_meta("to_room_id", b))
	var upper_room := _room_by_id.get(upper_id) as DungeonRoom3D
	var lower_room := _room_by_id.get(lower_id) as DungeonRoom3D
	if upper_room == null or lower_room == null:
		return
	# 打开当前楼层的上端门只启用楼梯；下端门保持独立关闭，直到玩家
	# 真实走到下一层门槛并按E，避免在上层开门时远程跳过下一层入口。
	var upper_door := upper_room.get_door_node(str(door_sides.get(upper_id, side)))
	var lower_door := lower_room.get_door_node(str(door_sides.get(lower_id, side)))
	# 普通交通门的实体开闭不再由路线edge驱动；否则读档恢复已授权路线时
	# 会把本应自动关闭的100/99F门全部重新打开。非普通门继续遵守原规则。
	if _simple_transit_component_for(upper_door) == null:
		upper_room.set_door_open(str(door_sides.get(upper_id, side)), opened)
	if _simple_transit_component_for(lower_door) == null:
		lower_room.set_door_open(
			str(door_sides.get(lower_id, side)),
			opened and bool(_vertical_arrival_open.get(edge, false))
		)


## 仅供已登记到达的端门重开：路线和楼层事务不由门板的自动关门撤销。
func _can_reopen_committed_stair_door(edge: String, door: RoomDoor3D) -> bool:
	return (
		bool(_open_edges.get(edge, false))
		and str(_edge_kind_by_key.get(edge, "")) == "vertical"
		and not _boss_descent_gate_edges.has(edge)
		and int(_floor_seed_gate_edges.get(edge, -1)) in _generated_floor_indices
		and _simple_transit_component_for(door) != null
	)


func _find_nearby_stair_arrival() -> Dictionary:
	if player == null or _current_room_id.is_empty():
		return {}
	var nearest_distance := STAIR_ARRIVAL_INTERACTION_DISTANCE_M
	var nearest: Dictionary = {}
	for edge_value in _corridor_by_edge.keys():
		var edge := str(edge_value)
		var connector := _corridor_by_edge.get(edge) as Node3D
		if (
			connector == null
			or not bool(connector.get_meta("is_vertical_connector", false))
			or not bool(_open_edges.get(edge, false))
		):
			continue
		var upper_id := str(connector.get_meta("from_room_id", ""))
		var lower_id := str(connector.get_meta("to_room_id", ""))
		if _current_room_id != upper_id:
			continue
		var lower_room := _room_by_id.get(lower_id) as DungeonRoom3D
		if lower_room == null or not lower_room.visible:
			continue
		var door_sides := _edge_door_sides_by_key.get(edge, {}) as Dictionary
		var lower_side := str(
			door_sides.get(
				lower_id,
				connector.get_meta("lower_door_side", "west")
			)
		)
		var lower_door := lower_room.get_door_node(lower_side)
		if lower_door == null or lower_door.is_open:
			continue
		if bool(_vertical_arrival_open.get(edge, false)) and not _can_reopen_committed_stair_door(edge, lower_door):
			continue
		var distance := player.global_position.distance_to(lower_door.global_position)
		if distance > nearest_distance:
			continue
		nearest_distance = distance
		nearest = {
			"edge": edge,
			"connector": connector,
			"lower_room": lower_room,
			"lower_door": lower_door,
			"lower_room_id": lower_id,
			"distance": distance,
		}
	return nearest


func _find_nearby_stair_return() -> Dictionary:
	# 下行到达门由上层房间上下文处理；反向爬楼时玩家在穿过上端门之前
	# 仍属于下层房间，不能依赖当前房间的 get_nearest_door() 找到上端门。
	# 对永久基础楼梯或已开放的战局路线显式查询上端门，保证楼梯内部不会形成单向陷阱。
	if player == null or _current_room_id.is_empty():
		return {}
	var nearest_distance := STAIR_ARRIVAL_INTERACTION_DISTANCE_M
	var nearest: Dictionary = {}
	for edge_value in _corridor_by_edge.keys():
		var edge := str(edge_value)
		var connector := _corridor_by_edge.get(edge) as Node3D
		if (
			connector == null
			or not bool(connector.get_meta("is_vertical_connector", false))
			or not bool(_open_edges.get(edge, false))
		):
			continue
		var upper_id := str(connector.get_meta("from_room_id", ""))
		var lower_id := str(connector.get_meta("to_room_id", ""))
		if _current_room_id != lower_id:
			continue
		var upper_room := _room_by_id.get(upper_id) as DungeonRoom3D
		if upper_room == null or not upper_room.visible:
			continue
		var door_sides := _edge_door_sides_by_key.get(edge, {}) as Dictionary
		var upper_side := str(
			door_sides.get(
				upper_id,
				connector.get_meta("upper_door_side", "west")
			)
		)
		var upper_door := upper_room.get_door_node(upper_side)
		if upper_door == null or upper_door.is_open:
			continue
		var distance := player.global_position.distance_to(upper_door.global_position)
		if distance > nearest_distance:
			continue
		nearest_distance = distance
		nearest = {
			"edge": edge,
			"connector": connector,
			"upper_room": upper_room,
			"upper_door": upper_door,
			"upper_room_id": upper_id,
			"distance": distance,
		}
	return nearest


func _try_open_nearby_stair_arrival() -> bool:
	var candidate := _find_nearby_stair_arrival()
	if not candidate.is_empty():
		return _activate_stair_arrival(candidate)
	candidate = _find_nearby_stair_return()
	if candidate.is_empty():
		return false
	var upper_door := candidate.get("upper_door") as RoomDoor3D
	if upper_door == null:
		return false
	if not _request_simple_transit_door_open(upper_door):
		upper_door.set_open(true)
	status_label.text = "上行交通门已开启"
	if MonsterAIManager != null and player != null:
		MonsterAIManager.broadcast_sound_stimulus(
			player.global_position, 6.5, "door_open", player
		)
	return true


func _activate_stair_arrival(candidate: Dictionary) -> bool:
	if _arrival_gate_pending:
		return true
	var edge := str(candidate.get("edge", ""))
	var lower_room := candidate.get("lower_room") as DungeonRoom3D
	var lower_door := candidate.get("lower_door") as RoomDoor3D
	if edge.is_empty() or lower_room == null or lower_door == null:
		return false
	if bool(_vertical_arrival_open.get(edge, false)):
		if not _can_reopen_committed_stair_door(edge, lower_door):
			return false
		# 已提交的普通交通门只重开本端，仍走原有开门权限与动画，不再写档。
		return _open_bound_simple_room_edge_door(lower_door, lower_room.room_id, lower_door.target_room_id, edge)
	if _boss_descent_gate_edges.has(edge):
		_pending_airlock_candidate = candidate.duplicate()
		_show_airlock_warning()
		return true
	# 权限判定必须在任何门态 / 路线态写入之前：不可开启的门连
	# `_vertical_arrival_open` 都不能标 —— 那是"已到达"的账，
	# 门板没开却把账做了，后续判定会以为这条路已经通了。
	if not lower_door.openable:
		status_label.text = str(
			lower_door.get_meta("lock_reason", BASE99_ROOFTOP_STAIR_DOOR_LOCKED_REASON)
		)
		_flash_locked_door_sign(lower_door)
		return true
	var floor_index := int(_room_floor_index.get(lower_room.room_id, 0))
	var bundle_floor_index := int(_floor_seed_gate_edges.get(edge, -1))
	if (
		bundle_floor_index == Block00MasterOfficeLayout3D.FLOOR_INDEX
		and bundle_floor_index not in _generated_floor_indices
		and not is_expedition() and DisplayServer.get_name() != "headless"
	):
		_commit_arrival_gate_in_frames(edge, lower_room, lower_door, bundle_floor_index)
		return true
	if bundle_floor_index >= 0 and not _commit_floor_bundle(bundle_floor_index, "arrival_gate"):
		return true
	return _persist_and_open_arrival_gate(edge, lower_door, floor_index, bundle_floor_index)


func _persist_and_open_arrival_gate(
	edge: String, lower_door: RoomDoor3D, floor_index: int, bundle_floor_index: int
) -> bool:
	# A generated floor is recoverable scene state; the door is the irreversible
	# player-facing boundary. Persist the committed bundle before opening it.
	if bundle_floor_index >= 0 and not _persist_runtime_boundary("arrival_gate:%d" % bundle_floor_index):
		status_label.text = "楼层已建立但保存失败 · 入口门保持关闭"
		return false
	_vertical_arrival_open[edge] = true
	if not _request_simple_transit_door_open(lower_door):
		lower_door.set_open(true)
	if INITIAL_LOOP_GATE_SEAL_ENABLED and edge == _edge_key("facility", "floor_01_entry"):
		_initial_loop_gate_armed = true
	# 开门不等于进入房间；严格RoomTrigger/物理位置权威仍负责提交切换。
	if bundle_floor_index >= 0:
		var plan := _floor_plan_snapshots.get(bundle_floor_index, {}) as Dictionary
		status_label.text = "%d层已建立 · 主路%d房 · 支线%d条" % [
			int(plan.get("floor_number", _floor_number_from_index(bundle_floor_index))),
			int(plan.get("main_path_content_count", 0)),
			int(plan.get("branch_count", 0)),
		]
	else:
		status_label.text = "%d层交通门已开启 · 未触发关卡生成" % _floor_number_from_index(floor_index)
	return true


func _on_initial_loop_entry_physically_entered(room: DungeonRoom3D) -> void:
	if not INITIAL_LOOP_GATE_SEAL_ENABLED:
		# 98↔99 楼梯间门已按 2026-09-21 主人要求改成纯普通门：进 98F 后身后
		# 不再封门，玩家可以随时从 98F 侧走回 99F 基地。
		return
	if room == null or room.room_id != "floor_01_entry" or not _initial_loop_gate_armed or _initial_loop_gate_sealed:
		return
	var edge := _edge_key("facility", room.room_id)
	_open_edges[edge] = false
	minimap.set_edge_open("facility", room.room_id, false)
	_refresh_edge_visuals("facility", room.room_id, false)
	_initial_loop_gate_sealed = true
	status_label.text = "98–95F Boss大循环已开始 · 身后入口已封闭 · 反向开门将视为撤退"


func _show_initial_loop_retreat_warning() -> void:
	if _initial_loop_retreat_overlay != null and is_instance_valid(_initial_loop_retreat_overlay):
		return
	# 「棱镜线框」撤退警戒卡：冷蓝压暗 + 四角括号模态 + 黑徽章警戒头 + 内嵌规则说明白线框；
	# 左侧"留在 98F"是实心近白高对比安全钮（默认焦点），右侧"确认撤退"是平红危险钮。
	var spec := UIStyleFactory.make_prism_confirm_modal(
		"放弃 98–95F Boss 大循环？",
		"RETREAT WARNING",
		"确认撤退后，背包内物品与装备的近战武器会丢失，主、副枪械随你返回。\n保险格物资按保险规则安全保留；此操作不可撤销。",
		[
			UIStyleFactory.prism_button_spec("CancelButton", "取消 · 留在98F", "primary", 250.0, 54.0),
			UIStyleFactory.prism_button_spec("ConfirmButton", "确认撤退 · 全部丢失", "danger", 270.0, 54.0),
		],
		UIPalette.PRISM_DANGER,
		Vector2(760, 400),
		0.70
	)
	var overlay := spec["overlay"] as Control
	overlay.name = "InitialLoopRetreatWarning"
	overlay.z_index = 920
	var panel := spec["panel"] as Control
	var buttons := spec["buttons"] as Array
	var cancel := buttons[0] as Button
	var confirm := buttons[1] as Button
	UIStyleFactory.attach_prism_keycap(cancel, "ESC")
	$HUD.add_child(overlay)
	_initial_loop_retreat_overlay = overlay
	cancel.pressed.connect(_cancel_initial_loop_retreat)
	confirm.pressed.connect(_confirm_initial_loop_retreat)
	UIFX.pop_in_modal(panel)
	cancel.grab_focus()
	_sync_player_input_lock()



func _cancel_initial_loop_retreat() -> void:
	if _initial_loop_retreat_overlay != null and is_instance_valid(_initial_loop_retreat_overlay):
		_initial_loop_retreat_overlay.queue_free()
	_initial_loop_retreat_overlay = null
	_sync_player_input_lock()
	status_label.text = "已取消撤退 · 入口继续封闭"


func _confirm_initial_loop_retreat() -> void:
	if not test_mode and not _commit_abandon_return(
			_build_settlement_return_checkpoint(true), "initial_loop_retreat"):
		status_label.text = "撤退交接保存失败，请重试"
		return
	_forfeit_run_coins("initial_loop_retreat")
	var discarded := _discard_run_carry_for_retreat()
	_cancel_initial_loop_retreat()
	var facility_room := _room_by_id.get("facility") as DungeonRoom3D
	if facility_room != null:
		player.global_position = facility_room.global_position + Vector3(0.0, 0.05, 2.7)
		player.velocity = Vector3.ZERO
		_on_room_entered(facility_room)
	_reset_initial_loop_world_after_retreat()
	_close_character_run()
	_queue_runtime_autosave("initial_loop_retreat")
	status_label.text = "已撤退至99F基地 · 枪械已保留 · 丢失物品%d格、背包%d个" % [
		int(discarded.get("inventory_slots", 0)),
		int(discarded.get("backpack", 0)),
	]


func _discard_run_carry_for_retreat() -> Dictionary:
	if player != null:
		player.get_special_item_controller().clear_world()
	var discarded_inventory := _inventory.get_occupied_slots().size() if _inventory != null else 0
	var discarded_backpack := player.get_equipped_backpack_item() if player != null and player.has_method("get_equipped_backpack_item") else {}
	if _inventory != null:
		_inventory.clear_all()
		_inventory.resize_capacity_collect_overflow(BASE_INVENTORY_CAPACITY)
	if player != null:
		for slot_index in range(2):
			var equipped := player.get_equipped_weapon_item_for_slot(slot_index)
			if not equipped.is_empty() and not _is_retained_firearm(equipped):
				player.unequip_weapon_item_from_slot(slot_index)
	if player != null and player.has_method("clear_equipped_backpack"):
		player.call("clear_equipped_backpack")
	_emit_backpack_equipment_changed()
	_quick_inventory.clear_all()
	_quick_item_ids = ["", ""]
	if _inventory_ui != null:
		_inventory_ui.set_quick_item_module(_quick_inventory)
	_refresh_quick_item_hud()
	FateCardGameBridge.reset_run_state()
	reset_world_fate_state()
	return {
		"inventory_slots": discarded_inventory,
		"backpack": 0 if discarded_backpack.is_empty() else 1,
	}


func _show_expedition_exit_warning() -> void:
	# 独立副本的“退出战局”门：与塔楼 98F 首门反向撤退共用物品契约，但落点是
	# return_scene_path（正式基地场景），因为独立副本不生成 99F 基地房，
	# 场景内没有可传送的 facility。文案必须独立，不能出现塔楼专属的 98F 字样。
	# 首门开启后经重新上线回到 98F 安全房的玩家走的是同一个入口，故同样生效。
	if _expedition_exit_overlay != null and is_instance_valid(_expedition_exit_overlay):
		return
	var spec := UIStyleFactory.make_prism_confirm_modal(
		"退出本次独立副本行动？",
		"EXPEDITION ABORT",
		"确认后，背包内物品与装备的近战武器会丢失，主、副枪械随你返回。\n"
		+ "保险格按保险规则安全保留；你将立即返回%s，本次行动结束且不可撤销。" % _expedition_return_label(),
		[
			UIStyleFactory.prism_button_spec("CancelButton", "取消 · 留在副本", "primary", 250.0, 54.0),
			UIStyleFactory.prism_button_spec("ConfirmButton", "确认退出", "danger", 270.0, 54.0),
		],
		UIPalette.PRISM_DANGER,
		Vector2(780, 404),
		0.70
	)
	var overlay := spec["overlay"] as Control
	overlay.name = "ExpeditionExitWarning"
	overlay.z_index = 920
	var panel := spec["panel"] as Control
	var buttons := spec["buttons"] as Array
	var cancel := buttons[0] as Button
	var confirm := buttons[1] as Button
	UIStyleFactory.attach_prism_keycap(cancel, "ESC")
	$HUD.add_child(overlay)
	_expedition_exit_overlay = overlay
	cancel.pressed.connect(_cancel_expedition_exit)
	confirm.pressed.connect(_confirm_expedition_exit)
	UIFX.pop_in_modal(panel)
	cancel.grab_focus()
	_sync_player_input_lock()



func _cancel_expedition_exit() -> void:
	if _expedition_exit_overlay != null and is_instance_valid(_expedition_exit_overlay):
		_expedition_exit_overlay.queue_free()
	_expedition_exit_overlay = null
	_sync_player_input_lock()
	status_label.text = "已取消退出 · 行动继续"


func _confirm_expedition_exit() -> void:
	if _completed or not _commit_first_boss_victory():
		return
	_cancel_main_story_extraction()
	if not test_mode and not _commit_abandon_return(
			_build_settlement_return_checkpoint(true), "expedition_retreat"):
		status_label.text = "退出交接保存失败，请重试"
		return
	_forfeit_run_coins("expedition_retreat")
	_completed = true
	_close_inventory_for_modal()
	_sync_player_input_lock()
	_unregister_runtime_persistence(false)
	var discarded := _discard_run_carry_for_retreat()
	status_label.text = "已退出独立副本 · 枪械已保留 · 丢失物品%d格、背包%d个 · 正在返回%s" % [
		int(discarded.get("inventory_slots", 0)),
		int(discarded.get("backpack", 0)),
		_expedition_return_label(),
	]
	run_completed.emit(false, {
		"success": false,
		"aborted": true,
		"character_xp": _settled_character_xp,
		"kills": _kills,
		"value": _run_value,
		"loot": [],
		"seed": run_seed,
		"theme_id": gameplay_theme.theme_id,
		"return_room_id": "start" if _expedition_entry_source == ExpeditionEntryContext.TOWER03 else "facility",
	})
	# 独立副本返回主场景并登记来源出生点；自动化不切场景，仍验证入口意图。
	var entry_request_id := _request_expedition_return(GameEntryFlow.REASON_ABORT_RETURN_99F)
	if test_mode:
		return
	await get_tree().create_timer(0.8).timeout
	await _return_to_scene_after_settlement(entry_request_id)


func _reset_initial_loop_world_after_retreat() -> void:
	# 撤退不是一次普通跨房传送，而是放弃98–95F整个行动事务。必须销毁
	# 首门开启后提交的全部楼层、门状态与运行缓存，再恢复为新场景的3房壳体。
	# 若只把edge关上，残留的_vertical_arrival_open和sealed标志会让玩家
	# 再次从基地下来时看到下端门常开，并跳过“首次进入后封门”的循环。
	_unload_completed_segment(6)
	_start_new_run_generation()
	# 旧局的交接协程会在下一帧按种子失效。新局存档不能读取它的旧快照。
	_arrival_gate_checkpoint = {}
	_generated_floor_indices.assign([0])
	for floor_value in _floor_plan_commit_reasons.keys().duplicate():
		if int(floor_value) >= 2:
			_floor_plan_commit_reasons.erase(floor_value)
	_unloaded_segment_floor_indices.clear()
	_floor_seed_gate_edges.clear()
	_boss_descent_gate_edges.clear()
	_airlock_front_edges.clear()
	_pending_airlock_candidate.clear()
	_active_airlock_room_id = ""
	_boss_descent_key_count = 0
	_level_elevator_edge = ""
	_unlocked_elevator_floors = {99: true}
	_last_bundle_room_count = 0
	_last_bundle_corridor_count = 0
	_last_unloaded_room_count = 0
	_last_destroyed_world_loot_count = 0
	_initial_loop_gate_armed = false
	_initial_loop_gate_sealed = false
	_descent_side_sequence.assign(["west"])
	if minimap != null:
		minimap.reset_exploration_for_new_run()

	var first_plan := _floor_plan_snapshots.get(2, {}) as Dictionary
	var first_entry := _plan_spec(first_plan, "entry")
	var first_hub := _plan_spec(first_plan, "hub")
	_append_plan_room_record(first_plan, first_entry, "facility")
	var entry_id := str(first_entry.get("id", "floor_01_entry"))
	var entry_record := _find_record(entry_id)
	var front_direction := _direction_between(
		entry_record.get("position", Vector3.ZERO) as Vector3,
		_plan_world_position(first_plan, first_hub)
	)
	(entry_record["doors"] as Array).append(front_direction)
	(entry_record["door_targets"] as Dictionary)[front_direction] = str(first_hub.get("id", ""))
	var edge := _edge_key("facility", entry_id)
	_declare_and_register_edge("facility", entry_id, "vertical", "east", "east", "east")
	_floor_seed_gate_edges[edge] = 2
	_descent_side_sequence.append("east")
	_validate_floor_layout_plans()
	# 与首次加载一致：基地侧楼梯可通行，但98F下端到达门保持关闭，
	# 只有再次交互并成功提交98层FloorBundle后才会打开。
	_open_edges[edge] = true
	_vertical_arrival_open[edge] = false
	_instantiate_dynamic_room(entry_record)
	# 撤退重建也必须遵循正常 FloorBundle 的顺序：先让连接两端共同计算
	# 5m 门槽，再生成房间壳体与楼梯接驳。否则新入口会按默认 0 偏移
	# 开门，而旧基地门及连接器仍位于规划门槽，表现为门已打开但墙体
	# 碰撞留在通道中的“空气墙”。
	_plan_room_layout()
	_ensure_structural_shells_resident()
	_bind_shared_edge_doors()
	var entry_room := _room_by_id.get(entry_id) as DungeonRoom3D
	var base_room := _room_by_id.get("facility") as DungeonRoom3D
	if base_room != null and entry_room != null:
		_build_corridor(base_room, entry_room, _corridor_by_edge.size())
		if not entry_room.player_entered.is_connected(_on_initial_loop_entry_physically_entered):
			entry_room.player_entered.connect(_on_initial_loop_entry_physically_entered)
	_rebuild_floor_stage(2)
	_refresh_edge_visuals("facility", entry_id, true)
	minimap.configure(_records, _open_edges)
	_update_room_streaming("facility")
	_reset_base_doors_closed()
	_prefetch_arrival_facilities()


func _start_new_run_generation() -> void:
	# 成功撤离和确认撤退都是上一行动的终结；保留玩家物品不等于保留战局。
	# 以旧行动 RNG 的下一值派生新种子，保证同一进程内必定换代，同时让
	# 自动化可以复现“给定旧种子 -> 给定新种子”的生命周期。
	var previous_seed := run_seed
	var next_seed := int(_rng.randi())
	if next_seed == previous_seed:
		next_seed = previous_seed + 1
	run_seed = next_seed
	run_seed_override = next_seed
	_run_id = RUN_PERSISTENCE_SERVICE.generate_run_id(run_seed)
	_rng.seed = run_seed
	if _loot_module != null:
		_loot_module.set_seed(run_seed ^ 0x4C4F4F54)
	if _monster_injector != null:
		_monster_injector.set_seed(run_seed ^ 0x454E454D)
	_regenerate_floor_plans_for_current_seed()
	_hud_run_elapsed = 0.0
	_hud_last_elapsed_second = -1
	if _map_fate_triggers != null:
		_map_fate_triggers.reset_for_new_run()
	seed_label.text = "塔楼种子 %d" % run_seed


func _reset_base_doors_closed() -> void:
	# 回到基地后只复位物理门板，不撤销路线授权。
	# 这样下一轮仍可从基地开启98F入口，同时不会把上一次行动留下的
	# 门板开合状态、自动关门上下文或100F天台门状态带回基地。
	var base_edges: Array[String] = [
		_edge_key("start", "facility"),
		_edge_key("facility", "floor_01_entry"),
	]
	for edge in base_edges:
		var endpoints: PackedStringArray = edge.split("|")
		if endpoints.size() != 2:
			continue
		var room_a := _room_by_id.get(str(endpoints[0])) as DungeonRoom3D
		var room_b := _room_by_id.get(str(endpoints[1])) as DungeonRoom3D
		if room_a == null or room_b == null:
			continue
		var direction_a := _direction_between(room_a.global_position, room_b.global_position)
		var door_sides := _edge_door_sides_by_key.get(edge, {}) as Dictionary
		var side_a := str(door_sides.get(room_a.room_id, direction_a))
		var side_b := str(door_sides.get(room_b.room_id, _opposite_direction(direction_a)))
		room_a.set_door_open(side_a, false, true)
		room_b.set_door_open(side_b, false, true)
	if _base_rooftop_transit_door != null and is_instance_valid(_base_rooftop_transit_door):
		_base_rooftop_transit_door.set_open(false, true)
	_active_transition_edge = ""
	_transition_upper_floor = -1
	_transition_lower_floor = -1
	_transition_progress = 0.0
	if _airlock_warning_overlay != null and is_instance_valid(_airlock_warning_overlay):
		_airlock_warning_overlay.queue_free()
	_airlock_warning_overlay = null
	if _door_fate_active:
		_close_door_fate_overlay()


func confirm_initial_loop_retreat_for_test() -> void:
	_confirm_initial_loop_retreat()


func try_open_stair_arrival_for_test() -> bool:
	return _try_open_nearby_stair_arrival()


func activate_arrival_between_for_test(upper_room_id: String, lower_room_id: String) -> bool:
	var edge := _edge_key(upper_room_id, lower_room_id)
	var connector := _corridor_by_edge.get(edge) as Node3D
	var lower_room := _room_by_id.get(lower_room_id) as DungeonRoom3D
	if connector == null or lower_room == null:
		return false
	lower_room.ensure_shell_built()
	var door_sides := _edge_door_sides_by_key.get(edge, {}) as Dictionary
	var lower_side := str(door_sides.get(lower_room_id, connector.get_meta("lower_door_side", "west")))
	var lower_door := lower_room.get_door_node(lower_side)
	if lower_door == null:
		return false
	return _activate_stair_arrival({
		"edge": edge,
		"connector": connector,
		"lower_room": lower_room,
		"lower_door": lower_door,
		"lower_room_id": lower_room_id,
	})


func _show_airlock_warning() -> void:
	if _airlock_warning_overlay != null and is_instance_valid(_airlock_warning_overlay):
		return
	var spec := UIStyleFactory.make_prism_confirm_modal(
		"跨段隔离确认",
		"AIRLOCK SEAL",
		"进入隔离间后，未拾取物将永久丢失；旧段房间、敌人和碰撞将卸载。\n默认取消，确认后才打开下端门。",
		[
			UIStyleFactory.prism_button_spec("CancelButton", "取消", "primary", 220.0, 52.0),
			UIStyleFactory.prism_button_spec("ConfirmButton", "确认进入", "warn", 220.0, 52.0),
		],
		UIPalette.PRISM_WARN,
		Vector2(720, 386),
		0.62
	)
	var overlay := spec["overlay"] as Control
	overlay.name = "SegmentAirlockWarning"
	overlay.z_index = 900
	var panel := spec["panel"] as Control
	var buttons := spec["buttons"] as Array
	var cancel_button := buttons[0] as Button
	var confirm_button := buttons[1] as Button
	UIStyleFactory.attach_prism_keycap(cancel_button, "ESC")
	$HUD.add_child(overlay)
	_airlock_warning_overlay = overlay
	cancel_button.pressed.connect(cancel_airlock_transition)
	confirm_button.pressed.connect(confirm_airlock_transition)
	UIFX.pop_in_modal(panel)
	cancel_button.grab_focus()



func cancel_airlock_transition() -> void:
	_pending_airlock_candidate.clear()
	if _airlock_warning_overlay != null and is_instance_valid(_airlock_warning_overlay):
		_airlock_warning_overlay.queue_free()
	_airlock_warning_overlay = null
	status_label.text = "已取消跨段，下端门保持关闭"


func confirm_airlock_transition() -> bool:
	if _pending_airlock_candidate.is_empty():
		return false
	var candidate := _pending_airlock_candidate.duplicate()
	_pending_airlock_candidate.clear()
	if _airlock_warning_overlay != null and is_instance_valid(_airlock_warning_overlay):
		_airlock_warning_overlay.queue_free()
	_airlock_warning_overlay = null
	var edge := str(candidate.get("edge", ""))
	var lower_room := candidate.get("lower_room") as DungeonRoom3D
	var lower_door := candidate.get("lower_door") as RoomDoor3D
	if edge.is_empty() or lower_room == null or lower_door == null:
		return false
	var floor_index := int(_room_floor_index.get(lower_room.room_id, 0))
	if not _commit_floor_bundle(floor_index, "boss_airlock_confirm"):
		return false
	if not _persist_runtime_boundary("boss_airlock_confirm:%d" % floor_index):
		status_label.text = "隔离段保存失败 · 下端门保持关闭"
		return false
	_vertical_arrival_open[edge] = true
	lower_door.set_open(true)
	_active_airlock_room_id = lower_room.room_id
	status_label.text = "隔离间已开启 · 穿过后旧段未拾取物永久丢失"
	return true


func _update_corridor_streaming(current_id: String) -> void:
	for edge in _corridor_by_edge.keys():
		var connector := _corridor_by_edge[edge] as Node3D
		if connector == null:
			continue
		var ids := str(edge).split("|")
		var active := bool(_open_edges.get(edge, false)) and current_id in ids
		connector.visible = active
		connector.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
		# 连接器隐藏时所有碰撞一并卸载；不能保留看不见但仍挡角色/子弹的楼梯面。
		_set_connector_collision_enabled(connector, active, false)


func _set_connector_collision_enabled(
	root: Node,
	enabled: bool,
	support_enabled := false
) -> void:
	if root is CollisionShape3D:
		var collision := root as CollisionShape3D
		var persistent_support := bool(collision.get_meta("persistent_stair_support", false))
		collision.set_deferred(
			"disabled",
			not ((enabled or support_enabled) if persistent_support else enabled)
		)
	for child in root.get_children():
		_set_connector_collision_enabled(child, enabled, support_enabled)


## flow 关卡（远征03）的房门语义：进战斗房即封门，清完自动开门。
##
## 与塔楼/远征01 的区别：那些关卡是"玩家按 E 开门 + `requires_clear` 门槛"，
## 门在被清房之前**关着且开不了**；本关按 EGT 的口径 ——
## 进房先把所有出口关上（把玩家和怪关在一起打完），清完恢复**可开启**
## （门板不替你敞开，走近才开 —— 见 `_sync_flow_room_doors`）。
##
## 不封的情形，逐条都是刻意的：
##   · `authored_layout_peaceful`（走廊 / 入口 / 撤离 / 商店）：屋里本来没怪，
##     封门只是把玩家关进一个空房间 —— EGT 里 connector 就明确是 enemyless；
##   · `room.cleared` 已清：回头再进不该被关；
##   · 没有门（`door_targets` 为空）：单门死路房，封不封都走不出去，白封。
func _apply_flow_room_seal(room: DungeonRoom3D) -> void:
	if not _flow_rules_active or room == null:
		return
	if room.authored_layout_peaceful or room.cleared:
		# 已清房 / 和平房：门权限是 `cleared` 的**派生量**，这里收敛一次。
		#
		# 为什么必须在这里做：`_open_all_flow_doors()` 只挂在
		# `_complete_expedition_loading()` 里，而它要求 `_expedition_loading_active`
		# （有 IrisTransition 加载圈）。续局走的是另一条路 —— 装配完直接回灌存档，
		# 收尾不跑。于是「已清房的门」没人把权限翻回可开启，玩家下线重进后
		# 回头路的门全变成开不了的死门。
		#
		# 不另存一份门态：存了就会与 `cleared` 分叉，那正是「门自己开了又关不回去」
		# 这类 bug 的源头。EGT 的机制本来就是「清完恢复通行」，没有第二种真相；
		# 门板位置是感应器的产物，随玩家距离实时变，更不该进存档。
		_sync_flow_room_doors(room, true)
		return
	if (room.door_targets as Dictionary).is_empty():
		return
	if _pending_flow_seals.has(room.room_id):
		return
	# **不是**立刻 `set_room_seal`：门扇落下时碰撞是启用的，贴着门框关会把人夹住；
	# 而且 Gungeon 的节奏本来就是"先走进来、门再落"。
	_stage_flow_room_entry(room)


## flow 关卡**门权限**的唯一推导点：连通门可开启、封闭抵达门不可开启。
##
## 2026-10-30 业主改口径：「这个门的状态，使用可开启和不可开启。在可开启状态，
## 人走近了会自动打开，然后再关闭。不可开启状态人走近了不会打开。」
##
## 所以本函数推导的是 `openable`（权限），**不是** `is_open`（门板位置）：
##   · 连通门 + 房间未封锁 ⇒ 可开启 —— 门板留在门洞里，玩家走近由
##     `RoomDoor3D._process()` 感应推开，走远自动关上；
##   · 连通门 + 房间封锁中 ⇒ 不可开启 —— 门板落下并拒绝自动开；
##   · 封闭抵达门（目标空串）⇒ **恒不可开启**：那是入口安全屋东墙带 EXIT 牌、
##     点了就退局的气闸，它不是通道，任何批量开门路径都必须绕过它。
##     早期实现把 `door_targets` 里所有方向一起推开（含气闸），slide 双扇开到位
##     就滑进墙体，玩家看到的是「出口的门不见了」（业主 2026-10-30 报单）。
##
## 为什么不再"清完房就把门推开"：那样门只有「开」和「关死」两种画面，
## 「可开启」这个状态在画面上根本不存在。门态仍然是 `cleared` / 封锁的派生量，
## 依旧不单独存档 —— 存一份门板位置就会与进度分叉。
##
## 共享边：门扇只在一端手里（另一端 `_door_nodes` 里没有节点），必须按
## "通向哪一间"去对端取同一扇 —— 否则封锁时对端那扇门还留着「可开启」，
## 玩家能在战斗中用身体把门顶开走出去。
func _sync_flow_room_doors(room: DungeonRoom3D, immediate := false) -> Dictionary:
	var openable_count := 0
	var closed := 0
	var sealed := _room_is_sealed(room.room_id)
	var synced_sides := {}
	for port: Dictionary in room.connection_ports:
		if not port.has("owns_leaf"):
			continue
		var leaf := room.get_door_node_by_port(str(port.get("port_id", "")))
		if not is_instance_valid(leaf):
			continue
		var linked := not str(port.get("target_room_id", "")).is_empty()
		leaf.set_openable(linked and not sealed, immediate)
		synced_sides[str(port.get("side", ""))] = true
		openable_count += int(linked)
		closed += int(not linked)
	for direction_value in (room.door_targets as Dictionary).keys():
		if synced_sides.has(direction_value):
			continue
		var direction := str(direction_value)
		var target_id := str((room.door_targets as Dictionary)[direction_value])
		var door := room.get_door_node(direction)
		if door == null:
			var peer := _room_by_id.get(target_id) as DungeonRoom3D
			if peer != null and is_instance_valid(peer):
				door = peer.get_door_node_towards(room.room_id)
		if door == null or not is_instance_valid(door):
			continue
		if target_id.is_empty():
			door.set_openable(false, immediate)
			closed += 1
			continue
		door.set_openable(not sealed, immediate)
		openable_count += 1
	# 感应目标在这里兜底绑定：装配收尾与续局回灌都会经过本函数，
	# 少绑一次的表现就是「那扇门怎么走都不开」（玩家直接卡死）。
	_bind_flow_door_proximity(room)
	return {"openable": openable_count, "closed": closed}


## 把玩家交给一扇门，之后由门自己按距离开合。
##
## 只在 flow 关卡调用；塔楼 / 基地 / 远征01-02 的门保持 `_proximity_target = null`，
## `_process` 不跑，开合行为逐字不变。
##
## ⚠️ **必须按房间绑、不能只做一次全局绑**：`_sync_flow_room_doors()` 在建房过程中
## 就会对每个房间被调到，那时后面的房间连门节点都还没建出来 —— 一次性绑完
## 并置「已绑」标记，后建的房间就永远拿不到感应器，表现为「这扇门怎么走都不开」。
func _bind_flow_door_proximity(room: DungeonRoom3D = null) -> void:
	if not _flow_rules_active or player == null:
		return
	if room != null:
		_bind_proximity_on_room(room)
		return
	# 全局兜底（`_process` 里跑一次）：把还没拿到感应器的门补上。
	var pending := 0
	for room_value in _room_by_id.values():
		var each := room_value as DungeonRoom3D
		if each == null or not is_instance_valid(each):
			continue
		pending += _bind_proximity_on_room(each)
	_flow_door_proximity_bound = pending == 0


## 绑一个房间内的门，返回本房**本次新绑上**的门数（0 = 早就都就位了）。
##
## 门在「不可开启」时也照样绑 —— 这里只负责"谁可以被检测"，权限由
## `_sync_flow_room_doors()` 单独管，两件事混在一起会让权限翻动时反复重绑。
func _bind_proximity_on_room(room: DungeonRoom3D) -> int:
	var bound := 0
	for child in room.get_children():
		if child is not RoomDoor3D:
			continue
		var door := child as RoomDoor3D
		# 封闭抵达门（退局气闸）不绑感应：它恒不可开启，靠的是
		# `_get_configured_base_door_bindings()` 那条「[E] 退出战局」通道。
		# 绑上去只会让 `is_manual_interaction_enabled()` 变假，把 E 交互一并掐掉。
		if door.target_room_id.is_empty():
			continue
		if door.has_proximity_target():
			continue
		door.set_proximity_target(player)
		bound += 1
	return bound


## 封锁 / 解封是 flow 门权限的另一个入口：`set_room_seal` 只管把门板关上，
## 权限必须跟着一起翻 —— 否则封锁期间门仍是「可开启」，玩家走近就把自己放出去了。
##
## `immediate = false` 是刻意的：`set_room_seal` 刚刚才发起关门动画，
## 这里再传 true 会把正在下落的门板**瞬移**到关死位，画面上是一次硬跳。
func set_room_seal(room_id: String, sealed: bool, reason: String = "") -> void:
	super(room_id, sealed, reason)
	if not _flow_rules_active:
		return
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room != null and is_instance_valid(room):
		_sync_flow_room_doors(room, false)



## 进房的完整时序（Gungeon 口径）：**走进来 → 门落 → 短暂停顿 → 出怪**。
##
## 三段各自的理由（业主 2026-10-28 明确要这一段手感）：
##   ① 落门延迟 `FLOW_ROOM_SEAL_DELAY_S` —— 跨过门槛的瞬间关门会把玩家夹在门框里，
##      也给玩家两步路看清房间（哪个方向有几扇门）；
##   ② 关门→出怪的静默 `FLOW_ROOM_SPAWN_PAUSE_S` —— Gungeon 里这段是"落锁"的反馈窗口：
##      门砸下来、房间静一下、敌人才出场。没有这段，怪和门同时出现会显得很挤；
##   ③ 玩家若在这期间退出去（还站在门洞里），**不封锁** —— 只在房里才关。
##
## 本来 `_spawn_room_enemies()` 在 `super(room)` 里就刷完了，那时门还没落，顺序是反的。
## 所以 flow 关卡的刷怪被 `_spawn_room_enemies()` 的覆盖挡在这里，由本函数在
## 落门之后补上（`_flow_spawn_passthrough` 让那一次调用能穿过覆盖）。
func _stage_flow_room_entry(room: DungeonRoom3D) -> void:
	var room_id := room.room_id
	if _pending_flow_seals.has(room_id):
		return
	_pending_flow_seals[room_id] = 0.0
	var tree := get_tree()
	var elapsed := 0.0
	while elapsed < FLOW_ROOM_SEAL_DELAY_S:
		await tree.process_frame
		if not is_instance_valid(room) or not is_inside_tree():
			_pending_flow_seals.erase(room_id)
			return
		elapsed += get_process_delta_time()
	# 玩家贴着门洞时多等一会儿（最多 `FLOW_ROOM_SEAL_DOORWAY_WAIT_S`）：
	# 关门时碰撞是启用的，夹住人比晚关一秒糟糕得多。
	var extra := 0.0
	var inside := _is_player_inside_room(room)
	while inside and extra < FLOW_ROOM_SEAL_DOORWAY_WAIT_S and _player_near_room_door(room):
		await tree.process_frame
		if not is_instance_valid(room) or not is_inside_tree():
			_pending_flow_seals.erase(room_id)
			return
		inside = _is_player_inside_room(room)
		extra += get_process_delta_time()
	_pending_flow_seals.erase(room_id)
	if not is_instance_valid(room) or room.cleared:
		return
	var sealed_now := false
	if inside and _is_player_inside_room(room):
		set_room_seal(room_id, true, "flow_room")
		sealed_now = true
		status_label.text = "肃清本区 · 门已封锁"
		if AudioManager != null:
			AudioManager.play_sfx("door_locked", -4.0)
	# ② 门落之后的静默：此时才轮到敌人出场。
	var pause := 0.0
	while pause < FLOW_ROOM_SPAWN_PAUSE_S:
		await tree.process_frame
		if not is_instance_valid(room) or not is_inside_tree():
			return
		pause += get_process_delta_time()
	if not is_instance_valid(room) or room.cleared:
		return
	# A returning player can enter during a regular wave intermission.
	# Only the room's own combat progress can suppress its initial spawn.
	if _room_has_pending_combat(room) or _has_room_clear_actor(room_id):
		return
	_flow_spawn_passthrough[room_id] = true
	_spawn_room_enemies(room)
	_flow_spawn_passthrough.erase(room_id)
	if sealed_now:
		_update_wave_hud(room_id)


## flow 关卡把刷怪推迟到落门之后（见 `_stage_flow_room_entry`）。
##
## 这是**覆盖**基类的同名方法：`Dungeon3D._on_room_entered()` 里对
## `HOSTILE_ROOM_TYPES` 的调用会动态派发到这里。
func _spawn_room_enemies(room: DungeonRoom3D) -> bool:
	# The base encounter service owns the peaceful-room decision and allows explicitly placed boxes.
	var sentinel := _bind_platform_sentinel(room)
	if sentinel != null and sentinel.is_pending():
		return true
	if (
		_flow_rules_active
		and room != null
		and not room.authored_layout_peaceful
		and room.room_type in HOSTILE_ROOM_TYPES
		and not _flow_spawn_passthrough.has(room.room_id)
	):
		# 交给 `_stage_flow_room_entry()`；返回值表示"已接管"。
		#
		# ⚠️ 这里必须走**排程**而不是直接 `return true` 就算完：这条覆盖同时也被
		# `_repair_hostile_room_progress()` 复用（重进未清的房时补刷）。若只是吞掉调用，
		# 玩家在落门延迟窗口里快步走出去一次，该房就永远停在"无怪、未清、门也锁不上"，
		# 之后每次重进都只是再吞一次 —— 一条路过的走廊就能把房间永久弄坏。
		# `_apply_flow_room_seal()` 内部对"正在等待落门"做了去重，重入是安全的。
		_apply_flow_room_seal(room)
		return true
	return super(room)


## flow 关卡不在"房间刚可见"时预刷怪。
##
## 塔楼的做法是门一开就把下一间房的怪生出来（玩家靠近时它们已经站好了）。
## EGT 不是：门落之后才出怪，这是"进房即被围住"这套节奏的一部分。
## 预刷怪会让 `_spawned_rooms` 提前置真，真正的进房反而什么都不做。
func _prepare_revealed_hostile_room(room: DungeonRoom3D) -> bool:
	if _flow_rules_active and room != null and not room.authored_layout_peaceful:
		return false
	return super(room)


## 玩家是否还贴着本房某扇门的门洞（关门会夹住他）。
func _player_near_room_door(room: DungeonRoom3D) -> bool:
	if player == null:
		return false
	for direction_value in (room.door_targets as Dictionary).keys():
		var door := room.get_door_node(str(direction_value))
		if door == null or not is_instance_valid(door):
			continue
		if player.global_position.distance_to(door.global_position) < 1.6:
			return true
	return false


## 清房钩子（基类在解封之后调用）：flow 关卡把门**自动推开**。
##
## `set_room_seal(false)` 只恢复"可以开"，不替玩家推门（塔楼的语义：门该自己按 E）。
## EGT 不是这样 —— 清完怪门就开了，玩家不会站在门口按交互键。
## 只对 flow 关卡生效，且只推开本房的门（对端那扇由下面这段补上）。
##
## ⛔ **封闭抵达门一律不动**（2026-10-30）。那是入口安全屋东墙那条带 EXIT 牌、
## 点了就退局的气闸，`door_targets` 里目标为空串。安全屋没有怪、开局即 `cleared`，
## 本函数会被清房回调触发，早期实现把 `door_targets` 里**所有**方向一起推开
## —— 包括气闸 —— slide 双扇开到位就滑进墙体，玩家看到的就是「出口的门不见了」。
## 而且本函数只改门扇不写 `_open_edges`，事后没有任何存档能把它关回去。
## 现在本房开门统一走 `_sync_flow_room_doors()`，规则的唯一来源在那一个函数里。
##
## ⚠️ 2026-10-30 起「清房」不等于「门推开」：清房只是把门从**不可开启**翻成
## **可开启**（见 `_sync_flow_room_doors`）。门板留在门洞里，玩家走近才开、走远自关。
func _on_room_unsealed(room: DungeonRoom3D) -> void:
	if is_instance_valid(_expedition02_lower_gameplay):
		_expedition02_lower_gameplay.restore_pending_seal(room)
	if not _flow_rules_active or room == null:
		return
	var report := _sync_flow_room_doors(room, false)
	# 共享边的门扇只在一端手里（另一端 `_door_nodes` 里没有节点，
	# `set_door_open` 会静默空转）—— 必须按"通向哪一间"去对端放开同一扇。
	for direction_value in (room.door_targets as Dictionary).keys():
		var peer_id := str((room.door_targets as Dictionary)[direction_value])
		if peer_id.is_empty():
			continue
		var peer := _room_by_id.get(peer_id) as DungeonRoom3D
		if peer == null or not is_instance_valid(peer):
			continue
		var peer_door := peer.get_door_node_towards(room.room_id)
		if peer_door != null:
			peer_door.set_openable(true)
	if int(report.get("openable", 0)) > 0:
		status_label.text = "本区肃清 · 通道已开启"


# 位置权威可先于 Area 的延迟通知提交同一次到达。只消费紧随的那次区域确认。
var _tracked_entry_ref: WeakRef


func _consume_tracked_entry(room: DungeonRoom3D) -> bool:
	var tracked := _tracked_entry_ref
	_tracked_entry_ref = null
	return (
		tracked != null and tracked == _last_room_entry_ref and room != null
		and tracked.get_ref() == room and _current_room_id == room.room_id
		and not _is_locked_stair_arrival_room(room.room_id) and _is_player_inside_room(room)
	)


func _on_room_trigger_entered(room: DungeonRoom3D) -> void:
	if _consume_tracked_entry(room):
		_on_initial_loop_entry_physically_entered(room)
		return
	super(room)


func _on_room_entered(room: DungeonRoom3D) -> void:
	if room != null and _is_locked_stair_arrival_room(room.room_id):
		return
	# 首循环封门属于“角色已被严格物理范围认定进入98F”的房间事务，不能只
	# 依赖RoomTrigger的body_entered信号。撤退后房间会被销毁重建，而流送会在
	# 房间切换时停用触发区，单靠该信号存在丢事件窗口。并且必须在super()的
	# room_transition存档点之前提交封门状态，避免读档把已经关上的门恢复为开启。
	var physically_inside := room != null and _is_player_inside_room(room)
	if physically_inside:
		_on_initial_loop_entry_physically_entered(room)
	# 物理跨界允许重试；重复通知不能在基类早退后继续执行塔楼副作用。
	if room == null or _is_duplicate_room_entry(room):
		return
	super(room)
	# Existing saves, completed prologues and runs without P4 must retain a playable room.
	if room.room_id == MAIN_STORY_SCRIPT.PROLOGUE_SCRIPT.LOBBY_ROOM_ID \
			and (not test_mode or force_main_story_for_test) \
			and (not is_instance_valid(_main_story_controller) or not _main_story_controller.can_stage_prologue_ambush()):
		set_room_staged_ambush_released(room.room_id, true)
	# Keep the channel manager as an optional interaction in a combat-free room.
	if is_expedition() and not expedition_non_boss_combat_enabled and room.room_type == "EVENT":
		_mark_room_cleared(room, false)
	# 换房 ⇒ 黑幕的洞跟着换（Gungeon 的"一次只有一间房是舞台"）。
	# 必须在 `super()` 之后：`_current_room_id` 由基类更新，早读会拿到上一间。
	_refresh_flow_view_mask()
	_apply_flow_room_seal(room)
	var depth := int(_room_floor_index.get(room.room_id, maxi(0, -int(round(room.global_position.y / FLOOR_HEIGHT)))))
	if is_expedition():
		# 远征是单层独立关卡：既没有 100F 天台也没有 99F 基地，
		# 房间标签必须走远征自己的口径，不能落进塔楼的楼层分支。
		room_label.text = _expedition_room_label(room)
	elif room.room_id == "start":
		room_label.text = "100F · 天台避风港"
	elif room.room_id == "facility":
		room_label.text = "99F · 归航基地 · 安全区"
		if not test_mode and BaseManager != null and not is_new_game_opening_run():
			BaseManager.mark_tutorial_completed()
		# 回到基地时重新求值 NPC 的一次性迎宾节拍：同一次塔楼运行里"出去打完再回来"
		# 不会重建 NPC，只在 `_ready` 判一次就会漏掉这条提醒。
		if _base_npc != null and is_instance_valid(_base_npc):
			_base_npc.refresh_story_state()
	else:
		var role := str(_find_record(room.room_id).get("tower_role", "room"))
		var floor_number := 100 - depth
		if room.room_type == "STAIR_LOBBY":
			var lobby_name := "楼梯出口大厅" if role == "stair_exit" else "楼梯入口大厅"
			room_label.text = "%d层 · %s · 交通区" % [floor_number, lobby_name]
		else:
			room_label.text = "%d层 · %s · %s" % [
				floor_number,
				"守卫核心" if room.room_type == "BOSS" else "探索区",
				_room_display_name(room.room_type),
			]
	_update_facility_combat_lock()
	_set_base99_radio_floor_active(depth)
	if _atmosphere != null:
		_atmosphere.call("set_floor_number", _floor_number_from_index(depth))
	if player.camera != null:
		player.camera.far = 520.0 if depth == 0 else 145.0
	_refresh_tower_hud()
	_announce_floor_arrival(100 - depth)
	_refresh_facility_runtime()


func _is_locked_stair_arrival_room(room_id: String) -> bool:
	for edge_value in _vertical_arrival_open.keys():
		var edge := str(edge_value)
		if (
			bool(_vertical_arrival_open.get(edge, false))
			or not bool(_open_edges.get(edge, false))
		):
			continue
		var connector := _corridor_by_edge.get(edge) as Node3D
		if connector == null:
			continue
		if (
			str(connector.get_meta("to_room_id", "")) == room_id
			and str(connector.get_meta("from_room_id", "")) == _current_room_id
		):
			return true
	return false


func _is_player_inside_room(room: DungeonRoom3D) -> bool:
	return room != null and player != null and _room_owns_world_position(
		room,
		int(_room_floor_index.get(room.room_id, _physical_floor_index())),
		player.global_position
	)


func _is_player_near_base_rooftop_transit_door() -> bool:
	var component: Node = _simple_transit_component_for(_base_rooftop_transit_door)
	return component != null and bool(component.call("is_player_in_interaction_range"))


func _install_simple_transit_door_components() -> void:
	_simple_transit_door_components.clear()
	# 远征关卡没有天台/基地交通门：安全房的封闭抵达门走远征专用"退出战局"绑定，
	# 不能被这里的普通交通门组件抢走交互候选。
	if is_expedition():
		return
	var doors: Array[RoomDoor3D] = []
	var rooftop := _room_by_id.get("start") as DungeonRoom3D
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if rooftop != null:
		var rooftop_stair_door := rooftop.get_door_node("west")
		if rooftop_stair_door != null:
			doors.append(rooftop_stair_door)
	if facility != null:
		for side in ["west", "east"]:
			var facility_door := facility.get_door_node(side)
			if facility_door != null:
				doors.append(facility_door)
	# 98↔99 楼梯间门的下端（区块00 门厅东门）：2026-09-21 主人指定按普通门办，
	# 与 99F 基地门同一套组件（E 开 + 走远自动关）。这里**只挂组件**，不登记
	# E 交互候选绑定：从门厅内侧走 `_try_open_room_door`，从楼梯间侧走 `stair_arrival`。
	# 后者首次先提交 FloorBundle；已到达且门自动关闭后，只重开本端门板。
	# 上端是 `facility` 东门，已在上面按基地门挂过同一组件。
	var lobby_room := _room_by_id.get("floor_01_entry") as DungeonRoom3D
	if lobby_room != null:
		for side_value in lobby_room.door_targets.keys():
			if str(lobby_room.door_targets[side_value]) != "facility":
				continue
			var lobby_up_door := lobby_room.get_door_node(str(side_value))
			if lobby_up_door != null:
				doors.append(lobby_up_door)
	# 和平区普通门与基地门同一套组件：E 开、走远自动关、不参与路线授权联动。
	for entry in _peaceful_plain_door_entries():
		var plain_door := entry.get("door") as RoomDoor3D
		if plain_door != null:
			doors.append(plain_door)
	if _base_rooftop_transit_door != null:
		doors.append(_base_rooftop_transit_door)
	for door in doors:
		var existing: Node = door.get_node_or_null("SimpleTransitDoor3D")
		var component: Node = existing
		if component == null:
			component = SIMPLE_TRANSIT_DOOR_SCRIPT.new() as Node
			component.name = "SimpleTransitDoor3D"
			door.add_child(component)
		component.call("configure", door, player)
		_simple_transit_door_components.append(component)
	# 全部普通交通门就位后再上锁：`configure()` 会重设运动档位与手动关闭开关，
	# 但不会碰 `openable` —— 顺序放这里是为了让「组件已挂、门已关」的状态一体化，
	# 而不是先上一把锁再被组件初始化刷一遍。
	_apply_base99_rooftop_stair_door_lock()


## 给 99F↔100F 西侧楼梯门（两端）上锁。见 `BASE99_ROOFTOP_STAIR_DOOR_LOCKED`。
##
## 幂等：重复调用只会重复写同一份状态，不会叠出第二块门牌。
func _apply_base99_rooftop_stair_door_lock() -> void:
	if not BASE99_ROOFTOP_STAIR_DOOR_LOCKED or is_expedition():
		return
	var candidates: Array[RoomDoor3D] = []
	var rooftop := _room_by_id.get("start") as DungeonRoom3D
	if rooftop != null:
		candidates.append(rooftop.get_door_node("west"))
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if facility != null:
		for side_value in facility.door_targets.keys():
			var side := str(side_value)
			if _edge_key("facility", str(facility.door_targets[side_value])) != _edge_key("start", "facility"):
				continue
			candidates.append(facility.get_door_node(side))
	for door in candidates:
		if door == null or not is_instance_valid(door):
			continue
		_lock_base99_rooftop_stair_door(door)


func _lock_base99_rooftop_stair_door(door: RoomDoor3D) -> void:
	# `immediate = true`：门板**当场**落到底。进场时门若正在升降会读成"能开"，
	# 这扇门要的状态是"从第一帧起就是关的"。
	door.set_openable(false, true)
	# 三条 access policy 全部按"不设局内门槛、只拒绝"写：requires_key 只服务文案与快照。
	door.set_access_policy({
		"requires_clear": false,
		"requires_key": true,
		"triggers_fate": false,
	})
	# 圆点按键牌从 `[E] …` 里抽功能词，所以文案必须保留 `[E]` 前缀，
	# 否则 `extract_action_verb()` 判定为"状态文案"、连圆点牌都不显示。
	door.set_prompt_override("[E] %s" % BASE99_ROOFTOP_STAIR_DOOR_LOCKED_REASON)
	door.set_meta("base99_rooftop_stair_door_locked", true)
	door.set_meta("lock_reason", BASE99_ROOFTOP_STAIR_DOOR_LOCKED_REASON)
	_install_locked_door_sign(door)


## 门顶常驻门牌。唯一目的：把「需要钥匙」这半句完整交到玩家眼前。
##
## 不复用 `RoomDoor3D` 自己的 `DoorPrompt`：那块 Label3D 的显隐自 2026-10-02
## 圆点接管后已整体退役（`set_prompt_visible()` 是空实现，且位置正好落在圆点锚点上，
## 硬打开会与圆点叠字）。本牌挂在自己的节点名下，只挂在本扇门，不改变其它门的行为。
func _install_locked_door_sign(door: RoomDoor3D) -> void:
	if door.get_node_or_null("LockedDoorSign") != null:
		return
	var sign_label := Label3D.new()
	sign_label.name = "LockedDoorSign"
	sign_label.text = BASE99_ROOFTOP_STAIR_DOOR_LOCKED_REASON
	sign_label.font_size = BASE99_ROOFTOP_STAIR_DOOR_SIGN_FONT_SIZE
	sign_label.pixel_size = 0.0105
	sign_label.outline_size = 7
	sign_label.modulate = Color(1.0, 0.42, 0.28)
	# 门牌是状态说明，不是场景道具：不该被门框/墙体深度裁掉，也不该投影。
	sign_label.no_depth_test = true
	sign_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign_label.position = Vector3(
		0.0,
		TOWER_GEOMETRY.DOOR_CLEAR_HEIGHT_M + BASE99_ROOFTOP_STAIR_DOOR_SIGN_LIFT_M,
		0.0
	)
	door.add_child(sign_label)


## 玩家对一扇"不可开启"的门按 E 时的可见反馈：门牌亮一下、字号涨一档再回落。
##
## 为什么需要它：门不会动、碰撞不会变，如果什么反馈都没有，玩家的第一反应是
## "按键没响应 / 卡了"，而不是"这扇门锁着"。这段是纯表现，不写任何门态。
##
## ⚠️ 不用 `scale` 做放大：Label3D 默认开 billboard，着色器会把基向量归一化、
## 连带吃掉 node.scale（`InteractionDot3D._apply_placement` 那段注释记的是同一个坑）。
## 改字号与颜色是能稳定落到画面上的两个通道。
func _flash_locked_door_sign(door: RoomDoor3D) -> void:
	var sign_label := door.get_node_or_null("LockedDoorSign") as Label3D
	if sign_label == null or not is_instance_valid(sign_label):
		return
	if sign_label.has_meta("flash_tween_running"):
		return
	sign_label.set_meta("flash_tween_running", true)
	var base_font_size := sign_label.font_size
	sign_label.font_size = int(round(float(base_font_size) * 1.30))
	sign_label.modulate = Color(1.0, 0.88, 0.45)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(sign_label, "font_size", base_font_size, 0.24)
	tween.parallel().tween_property(
		sign_label, "modulate", Color(1.0, 0.42, 0.28), 0.24
	)
	tween.finished.connect(func() -> void:
		if is_instance_valid(sign_label):
			sign_label.remove_meta("flash_tween_running")
	)


func _simple_transit_component_for(door: RoomDoor3D) -> Node:
	if door == null or not is_instance_valid(door):
		return null
	return door.get_node_or_null("SimpleTransitDoor3D")


## 和平区（区块00 98F）里「像 99F 基地两边的门那样自由开关」的普通门清单。
## 2026-09-20 主人要求：这个区域的门一律普通门，不看清房/钥匙/命运卡，E 开、
## 走远自动关。刻意排除竖直边两端的楼梯间门（`floor_01_entry` 东门与
## `floor_01_exit` 西门）——那两扇是 FloorBundle 的提交门槛，交互必须留给
## `stair_arrival` / `stair_return`，被普通交通门抢走会让整层静默不生成。
##
## ⚠️ 98↔99 上行门（`floor_01_entry` 东门）虽然同样被排除在本清单外，但
## **已经**在 `_install_simple_transit_door_components()` 里单独挂了同一套组件
## （2026-09-21 主人要求它按普通门办），只是没登记 E 交互绑定。本清单管的是
## 「E 交互绑定 + 组件」成套的那批，所以这里保持排除，不要把它挪进来。
func _peaceful_plain_door_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for room_id_value in _room_by_id.keys():
		var room := _room_by_id.get(room_id_value) as DungeonRoom3D
		if room == null or not room.authored_layout_peaceful:
			continue
		for side_value in room.door_targets.keys():
			var target_room_id := str(room.door_targets[side_value])
			if target_room_id.is_empty():
				continue
			var edge := _edge_key(room.room_id, target_room_id)
			if str(_edge_kind_by_key.get(edge, "horizontal")) == "vertical":
				continue
			var door := room.get_door_node(str(side_value))
			if door == null or not is_instance_valid(door):
				continue
			entries.append({
				"door": door,
				"owner_room_id": room.room_id,
				"target_room_id": target_room_id,
				"edge_key": edge,
			})
	return entries


func _request_simple_transit_door_open(door: RoomDoor3D) -> bool:
	var component: Node = _simple_transit_component_for(door)
	return component != null and bool(component.call("request_open"))


func _get_configured_base_door_bindings() -> Array[Dictionary]:
	# 基地三个可从房间侧直接交互的实体门共用同一入口；100F西侧上端门
	# 继续由房间门/楼梯内侧查询找到，但四扇实体门都挂同一普通交通门组件。
	# 98层入口安全房间的下端门不属于基地门集合，继续走战局专用流程。
	# 独立战局的 start 房没有 facility 边；其出生侧封闭门是“入口撤退门”，
	# 必须进入统一的 E 交互候选，否则空 target_room_id 会被父类直接过滤。
	var bindings: Array[Dictionary] = []
	if is_expedition():
		var start_room := _room_by_id.get("start") as DungeonRoom3D
		if start_room != null:
			for side_value in start_room.door_targets.keys():
				var side := str(side_value)
				if not str(start_room.door_targets[side_value]).is_empty():
					continue
				var exit_door := start_room.get_door_node(side)
				if exit_door == null or not is_instance_valid(exit_door):
					continue
				exit_door.set_prompt_override("[E] 退出战局")
				bindings.append({
					"door": exit_door,
					"mode": "expedition_retreat",
					"owner_room_id": "start",
					"target_room_id": "",
					"edge_key": "",
					"interaction_distance_m": STAIR_ARRIVAL_INTERACTION_DISTANCE_M,
				})
		return bindings
	if _base_rooftop_transit_door != null and is_instance_valid(_base_rooftop_transit_door):
		bindings.append({
			"door": _base_rooftop_transit_door,
			"mode": "rooftop_transit",
			"owner_room_id": "facility",
			"target_room_id": "start",
			"edge_key": _edge_key("start", "facility"),
			"interaction_distance_m": float(SIMPLE_TRANSIT_DOOR_SCRIPT.INTERACTION_DISTANCE_M),
		})
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if facility != null:
		for side in ["west", "east"]:
			var door := facility.get_door_node(side)
			if door == null or not is_instance_valid(door):
				continue
			bindings.append({
				"door": door,
				"mode": "room_edge",
				"owner_room_id": "facility",
				"target_room_id": door.target_room_id,
				"edge_key": _edge_key("facility", door.target_room_id),
				"interaction_distance_m": STAIR_ARRIVAL_INTERACTION_DISTANCE_M,
			})
	# 和平区（98F 区块00）的普通门走与基地门完全相同的 E 交互通道：
	# 只开玩家面前这一扇、只写它自己那条边的授权，不远程联动另一端门板。
	# 竖直边两端（98↔99 上行门、98↔97 下行门）已被 `_peaceful_plain_door_entries`
	# 排除，仍走 stair_arrival / stair_return，FloorBundle 提交不会被绕过。
	for entry in _peaceful_plain_door_entries():
		bindings.append({
			"door": entry.get("door"),
			"mode": "room_edge",
			"owner_room_id": str(entry.get("owner_room_id", "")),
			"target_room_id": str(entry.get("target_room_id", "")),
			"edge_key": str(entry.get("edge_key", "")),
			"interaction_distance_m": STAIR_ARRIVAL_INTERACTION_DISTANCE_M,
		})
	return bindings


func get_interaction_candidate(interacting_player: Player3D) -> Dictionary:
	if _completed or interacting_player == null or interacting_player != player:
		return {}
	var candidates: Array[Dictionary] = []
	for binding in _get_configured_base_door_bindings():
		var door := binding.get("door") as RoomDoor3D
		if not _closed_door_is_in_range(
			door,
			float(binding.get("interaction_distance_m", STAIR_ARRIVAL_INTERACTION_DISTANCE_M))
		):
			continue
		var candidate := _make_door_interaction_candidate(
			door,
			"configured_%s" % str(binding.get("mode", "room_edge")),
			str(binding.get("target_room_id", door.target_room_id)),
			95
		)
		candidate["owner_room_id"] = str(binding.get("owner_room_id", "facility"))
		candidate["edge_key"] = str(binding.get("edge_key", ""))
		candidates.append(candidate)
	var arrival := _find_nearby_stair_arrival()
	if not arrival.is_empty():
		var lower_door := arrival.get("lower_door") as RoomDoor3D
		var arrival_candidate := _make_door_interaction_candidate(
			lower_door, "stair_arrival", str(arrival.get("lower_room_id", "")), 95
		)
		arrival_candidate["stair_candidate"] = arrival
		candidates.append(arrival_candidate)
	var stair_return := _find_nearby_stair_return()
	if not stair_return.is_empty():
		var upper_door := stair_return.get("upper_door") as RoomDoor3D
		var return_candidate := _make_door_interaction_candidate(
			upper_door, "stair_return", str(stair_return.get("upper_room_id", "")), 95
		)
		return_candidate["stair_candidate"] = stair_return
		candidates.append(return_candidate)
	var office_route := _office_north_route()
	if office_route != null and _physical_floor_index() == OfficeNorthRoute3D.FLOOR_INDEX:
		for door in office_route.get_route_doors():
			if door == office_route.get_door(OfficeNorthRoute3D.TERMINUS_DOOR):
				if _can_depart_from_floor97(door):
					candidates.append(_make_door_interaction_candidate(door, "office_97_expedition", GameDesignConfig.FIRST_EXPEDITION_LEVEL_ID, 95))
			elif _closed_door_is_in_range(door, SimpleTransitDoor3D.INTERACTION_DISTANCE_M):
				candidates.append(_make_door_interaction_candidate(door, "office_97_transit", "", 95))
	var ordinary := super(interacting_player)
	if not ordinary.is_empty():
		candidates.append(ordinary)
	return _select_nearest_priority_candidate(candidates)


func perform_interaction(
	interacting_player: Player3D,
	candidate: Dictionary
) -> bool:
	if interacting_player == null or interacting_player != player or _completed:
		return false
	var mode := str(candidate.get("mode", "room_door"))
	# r5 P4.1：新开场走到东门按 E 时，门不由 `_try_open_room_door` 立刻弹开，
	# 而是交给开场段的开门演出（门灯亮 → 1.0s 抬升 → 归还输入）。
	# 只有在 P4 已完成、P4.1/P5 未完成、门就在门前框内时才接管；其余路径原样走旧逻辑。
	if _try_stage_opening_east_door(candidate.get("door") as RoomDoor3D):
		return true
	match mode:
		"configured_expedition_retreat":
			# 独立副本没有 99F 基地房，退出战局必须另走“清空物品 + 回基地场景”，
			# 不能复用塔楼的场景内反向撤退（那会按塔楼 98F 重建世界，只剩白盒房）。
			_show_expedition_exit_warning()
			return true
		"configured_rooftop_transit":
			return _try_open_base_rooftop_transit_door()
		"configured_room_edge":
			var door := candidate.get("door") as RoomDoor3D
			return _open_bound_simple_room_edge_door(
				door,
				str(candidate.get("owner_room_id", "")),
				str(candidate.get("target_room_id", "")),
				str(candidate.get("edge_key", ""))
			)
		"office_97_expedition":
			return _request_floor97_departure(candidate.get("door") as RoomDoor3D)
		"office_97_transit":
			var door := candidate.get("door") as RoomDoor3D
			var route := _office_north_route()
			if route == null or door not in route.get_route_doors() or not _closed_door_is_in_range(door, SimpleTransitDoor3D.INTERACTION_DISTANCE_M):
				return false
			if door == route.get_door(OfficeNorthRoute3D.TERMINUS_DOOR) or not door.is_openable():
				return false
			return _request_simple_transit_door_open(door)
		"stair_arrival":
			return _activate_stair_arrival(
				candidate.get("stair_candidate", {}) as Dictionary
			)
		"stair_return":
			return _activate_stair_return_interaction(
				candidate.get("stair_candidate", {}) as Dictionary
			)
	return super(interacting_player, candidate)


## P4.1 只拥有时序。提交仍走普通交通边，98F 到达门和 FloorBundle 仍由楼梯到达处理。
func open_narrative_east_transit(door: RoomDoor3D, duration: float) -> bool:
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if not is_instance_valid(facility) or _current_room_id != facility.room_id or not is_instance_valid(door):
		return false
	if facility.get_door_node("east") != door or not door.is_openable():
		return false
	var target_id := door.target_room_id
	var edge := _edge_key(facility.room_id, target_id)
	if not is_instance_valid(_corridor_by_edge.get(edge)):
		return false
	return _open_bound_simple_room_edge_door(door, facility.room_id, target_id, edge, maxf(0.05, duration))


## r5：把"在新开场东门按 E"转成 P4.1 开门段。返回 true = 已被本段接管。
func _try_stage_opening_east_door(door: RoomDoor3D) -> bool:
	if door == null or not is_instance_valid(door) or _completed or is_expedition():
		return false
	if not is_instance_valid(_main_story_controller):
		return false
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if facility == null or not is_instance_valid(facility):
		return false
	if facility.get_door_node("east") != door:
		return false
	if not _main_story_controller.has_method("begin_east_door_open"):
		return false
	return bool(_main_story_controller.call("begin_east_door_open"))


## The authored 97F terminus is an interaction anchor, not a traversable edge.
func _can_depart_from_floor97(door: RoomDoor3D) -> bool:
	if _floor97_departing or _completed or is_expedition() or not is_instance_valid(player) \
			or player.input_locked or _is_player_dead() or _physical_floor_index() != OfficeNorthRoute3D.FLOOR_INDEX:
		return false
	var route := _office_north_route()
	if route == null or not is_instance_valid(door) or door != route.get_door(OfficeNorthRoute3D.TERMINUS_DOOR) \
			or door not in route.get_route_doors() or not _closed_door_is_in_range(door, SimpleTransitDoor3D.INTERACTION_DISTANCE_M):
		return false
	var corridor := _room_by_id.get(Floor97Encounter3D.CORRIDOR_ID) as DungeonRoom3D
	return is_instance_valid(corridor) and corridor.contains_world_position(player.global_position)


func _request_floor97_departure(door: RoomDoor3D) -> bool:
	if not _can_depart_from_floor97(door) or test_mode:
		return false
	var level_id := GameDesignConfig.FIRST_EXPEDITION_LEVEL_ID
	if not BaseManager.is_expedition_level_unlocked(level_id) \
			or not ResourceLoader.exists(GameDesignConfig.expedition_level_scene(level_id), "PackedScene") \
			or not ResourceLoader.exists("res://scenes/ExpeditionLoadingScreen.tscn", "PackedScene"):
		status_label.text = "远征00尚未就绪"
		return true
	_floor97_departing = true
	player.set_departure_invulnerability(true)
	set_scripted_input_hold(true, true, "floor97_departure")
	_commit_floor97_departure.call_deferred(level_id)
	return true


func _commit_floor97_departure(level_id: String) -> void:
	if DisplayServer.get_name() != "headless" and IrisTransition != null:
		await IrisTransition.iris_close(IrisTransition.CLOSE_SECONDS)
	if not is_inside_tree():
		return
	if _completed or not is_instance_valid(player) or _is_player_dead():
		_cancel_floor97_departure("出发已中断")
		return
	var ticket := ExpeditionDepartureService.prepare(self, ExpeditionEntryContext.FLOOR97)
	if not bool(ticket.get("success", false)):
		_cancel_floor97_departure(str(ticket.get("message", "出发失败，请重试")))
		return
	if not GameDesignConfig.select_expedition_level(level_id):
		var restored := ExpeditionDepartureService.rollback(ticket)
		_cancel_floor97_departure("远征入口未登记，请重试" if restored else "出发交接恢复未保存，请重新保存后重试")
		return
	var request_id := GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_MISSION_OPERATIONS_TELEPORT)
	if IrisTransition != null:
		IrisTransition.loading_destination_scene = ""
		IrisTransition.loading_destination_name = ""
	var error := get_tree().change_scene_to_file("res://scenes/ExpeditionLoadingScreen.tscn")
	if error != OK:
		GameEntryFlow.cancel_request(request_id)
		var restored := ExpeditionDepartureService.rollback(ticket)
		_cancel_floor97_departure("读取界面加载失败，请重试" if restored else "出发交接恢复未保存，请重新保存后重试")


func _cancel_floor97_departure(message: String) -> void:
	_floor97_departing = false
	GameDesignConfig.pending_expedition_level_id = ""
	if IrisTransition != null:
		IrisTransition.clear_now()
	if is_instance_valid(player):
		player.set_departure_invulnerability(false)
	set_scripted_input_hold(false, true, "floor97_departure")
	status_label.text = message


func _activate_stair_return_interaction(candidate: Dictionary) -> bool:
	var upper_door := candidate.get("upper_door") as RoomDoor3D
	if upper_door == null:
		return false
	# 兜底 `set_open(true)` 必须排在权限判定之后：`request_open()` 在不可开启时
	# 返回 false（如实汇报"没开"），若这里不看 openable 就直接硬开，等于从天台
	# 一侧绕过锁 —— 西侧楼梯门两端同锁的意义就没了。
	if not upper_door.openable:
		status_label.text = str(
			upper_door.get_meta("lock_reason", BASE99_ROOFTOP_STAIR_DOOR_LOCKED_REASON)
		)
		_flash_locked_door_sign(upper_door)
		return true
	if not _request_simple_transit_door_open(upper_door):
		upper_door.set_open(true)
	status_label.text = "上行交通门已开启"
	if MonsterAIManager != null and player != null:
		MonsterAIManager.broadcast_sound_stimulus(
			player.global_position, 6.5, "door_open", player
		)
	return true


func _closed_door_is_in_range(door: RoomDoor3D, max_distance: float) -> bool:
	return (
		door != null
		and is_instance_valid(door)
		and not door.is_open
		and not (
			door.is_in_motion()
			and bool(door.get_snapshot().get("target_open", false))
		)
		and player.global_position.distance_to(door.global_position) <= max_distance
	)


func _select_nearest_priority_candidate(candidates: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	for candidate in candidates:
		if candidate.is_empty():
			continue
		var position := candidate.get("position", Vector3.INF) as Vector3
		var distance := player.global_position.distance_to(position)
		candidate["distance_m"] = distance
		if (
			best.is_empty()
			or int(candidate.get("priority", 0)) > int(best.get("priority", 0))
			or (
				int(candidate.get("priority", 0)) == int(best.get("priority", 0))
				and distance < float(best.get("distance_m", INF))
			)
		):
			best = candidate
	return best


func _try_open_base_rooftop_transit_door() -> bool:
	if not _is_player_near_base_rooftop_transit_door():
		return false
	# 东侧阁楼门只控制自身，不写入西侧楼梯或任何拓扑状态。
	status_label.text = "普通交通门已开启"
	return _request_simple_transit_door_open(_base_rooftop_transit_door)


func is_player_inside_facility() -> bool:
	# 基地安全区以建筑壳体为准，不再只认99层地面的房间触发器。这样从
	# 99层平台走上100层阁楼/天台时，禁射与手电暂停耗电仍保持基地规则。
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if facility == null or player == null:
		return false
	var local_pos := facility.to_local(player.global_position)
	var dimensions := facility.get_dimensions()
	return (
		absf(local_pos.x) <= dimensions.x * 0.505
		and absf(local_pos.z) <= dimensions.y * 0.505
		and local_pos.y >= -1.0
		and local_pos.y <= FLOOR_HEIGHT + 0.8
	)


func _is_player_on_facility_ground_level() -> bool:
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if facility == null or player == null:
		return false
	var local_pos := facility.to_local(player.global_position)
	var dimensions := facility.get_dimensions()
	return (
		absf(local_pos.x) <= dimensions.x * 0.47
		and absf(local_pos.z) <= dimensions.y * 0.47
		and local_pos.y >= -1.0
		and local_pos.y <= 2.2
	)


func _is_special_skill_base() -> bool:
	return (not is_expedition() and not _expedition_bootstrap_failed
		and _active_transition_edge.is_empty() and _is_player_on_facility_ground_level())


func _can_equip_special_skill() -> bool:
	return (_is_special_skill_base() and not _has_exclusive_modal() and not _is_player_dead()
		and not _expedition_loading_active and not bool(get_meta("loading_bootstrap_pending", false))
		and not is_main_entry_input_locked() and not _narrative_holds_player_input() and not get_tree().paused)


func _can_allocate_character_talent() -> bool:
	return (_is_special_skill_base() and _character_run_id.is_empty() and not _is_player_dead()
		and not _expedition_loading_active and not bool(get_meta("loading_bootstrap_pending", false))
		and not is_main_entry_input_locked() and not _narrative_holds_player_input() and not _completed)


func _update_facility_combat_lock() -> void:
	if player == null:
		return
	var should_enable_combat := not is_player_inside_facility()
	if player.combat_enabled != should_enable_combat:
		player.set_combat_enabled(should_enable_combat)
	player.get_special_item_controller().sync_base_presence(not should_enable_combat and _is_special_skill_base())


func _set_base99_radio_floor_active(floor_index: int) -> void:
	# 只接管本 TowerDescent3D 世界中的基地收音机；其他场景/世界的同组节点不受影响。
	var active := not is_expedition() and _floor_number_from_index(floor_index) == 99
	for node in get_tree().get_nodes_in_group("base99_radio_3d"):
		var radio := node as Base99Radio3D
		if radio == null or not is_ancestor_of(radio):
			continue
		if radio.get_world_3d() != get_world_3d():
			continue
		radio.set_floor_active(active)


func _is_facility_transit_edge(edge: String) -> bool:
	return edge in [
		_edge_key("start", "facility"),
		_edge_key("facility", "floor_01_entry"),
	]


func _update_room_streaming(current_id: String) -> void:
	super(current_id)
	_update_floor_visibility_state()
	_refresh_facility_runtime()


func _ensure_floor_generated(floor_index: int, reason := "runtime") -> void:
	if floor_index < 0 or floor_index in _generated_floor_indices:
		return
	# 楼层首次触发时，以整层为最小布局事务：一次冻结全部房间组件坐标、
	# 门轴、水平通道及上下楼梯接口。Mesh实体仍按当前房/已开启邻房流送，
	# 避免四层全部常驻造成节点预算失控；流送绝不能再改动布局坐标。
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var room := _room_by_id.get(str(room_id_value)) as DungeonRoom3D
		if room == null:
			continue
		room.set_meta("floor_plan_generated", true)
		room.set_meta("floor_plan_commit_reason", reason)
		room.set_meta(
			"floor_layout_id",
			str((_floor_plan_snapshots.get(floor_index, {}) as Dictionary).get("layout_id", ""))
		)
		room.set_meta("floor_plan_position", room.position)
		room.set_meta("floor_plan_dimensions", room.get_dimensions())
	for edge_value in _corridor_by_edge.keys():
		var edge := str(edge_value)
		var connector := _corridor_by_edge.get(edge) as Node3D
		if connector == null:
			continue
		var from_id := str(connector.get_meta("from_room_id", ""))
		var to_id := str(connector.get_meta("to_room_id", ""))
		if (
			int(_room_floor_index.get(from_id, -2)) != floor_index
			and int(_room_floor_index.get(to_id, -2)) != floor_index
		):
			continue
		connector.set_meta("floor_plan_generated_%d" % floor_index, true)
	_generated_floor_indices.append(floor_index)
	if floor_index == Block00MasterOfficeLayout3D.FLOOR_INDEX:
		_clear_arrival_prefetch()
	_generated_floor_indices.sort()
	_floor_plan_commit_reasons[floor_index] = reason


func _clear_arrival_prefetch() -> void:
	_arrival_prefetch_running = false
	_arrival_facility_resources = []
	_arrival_prefetch_plan = {}
	for nodes: Array in _arrival_layout_nodes.values():
		for node: Node in nodes:
			node.free()
	_arrival_layout_nodes.clear()


## 只预热实际规划需要的设施与组件。不解锁、生成楼层或推进存档。
func _prefetch_arrival_facilities() -> void:
	# 无渲染时没有首绘收益。避免后台上传与空渲染后端的同步材质创建竞争。
	if DisplayServer.get_name() == "headless":
		return
	var index := Block00MasterOfficeLayout3D.FLOOR_INDEX
	if not is_inside_tree() or index in _generated_floor_indices or not _floor_seed_gate_edges.values().has(index):
		return
	var plan := _floor_plan_snapshots.get(index, {}) as Dictionary
	if not bool(plan.get("valid", false)) or is_same(plan, _arrival_prefetch_plan):
		return
	_clear_arrival_prefetch()
	if not tree_exiting.is_connected(_clear_arrival_prefetch):
		tree_exiting.connect(_clear_arrival_prefetch)
	_arrival_prefetch_plan = plan
	_arrival_prefetch_running = true
	var keep_alive: Array[Resource] = []
	_arrival_facility_resources = keep_alive
	var paths: Array[String] = []
	var entry: DungeonRoom3D
	var counts := {}
	var instances: Array = []
	for spec: Dictionary in plan.get("rooms", []):
		if spec.get("authored_layout_asset_id") != Block00MasterOfficeLayout3D.LAYOUT_ASSET_ID:
			continue
		if spec.get("key") == "entry":
			entry = _room_by_id.get(str(spec.get("id", ""))) as DungeonRoom3D
			continue
		var path := Block00MasterOfficeLayout3D.facility_scene_path(str(spec.get("authored_layout_room_id", "")))
		if not path.is_empty() and not paths.has(path):
			paths.append(path)
			counts[path] = 1
		instances.append_array(spec.get("authored_layout_instances", []))
	# 复用同布局门厅的地砖映射与组件表。持有 PackedScene 到本次提交，避免每块砖都重新读盘。
	if is_instance_valid(entry) and entry.authored_layout_asset_id == Block00MasterOfficeLayout3D.LAYOUT_ASSET_ID:
		paths.append_array(entry.get_layout_component_warmup_paths(instances, counts))
		var route := _office_north_route()
		if is_instance_valid(route) and not route.has_node("ClosedElevator98F"):
			paths.append(STAIR_LANDING_WALL_SLOT.ELEVATOR_PATH)
			route.warm_deep_shaft_meshes()
		# 只填音效缓存，不播音、不推进轮播序号。
		AudioManager.warm_expedition_event_sounds()
	var tree := get_tree()
	for path in paths:
		await tree.process_frame
		# 进门提交或重开一局时换掉持有数组。已启动的批次收尾后不再投递新请求。
		if not is_inside_tree() or not is_same(_arrival_facility_resources, keep_alive):
			return
		if not ResourceLoader.exists(path):
			continue
		var cached := ResourceLoader.get_cached_ref(path)
		if cached != null:
			keep_alive.append(cached)
			continue
		var error := await LOADING_RESOURCE_WARMUP.warm(path, tree, keep_alive)
		if not is_inside_tree() or not is_same(_arrival_facility_resources, keep_alive):
			return
		# 依赖就绪后预读场景本身，不提前实例化房间、碰撞和交互。
		cached = ResourceLoader.get_cached_ref(path)
		if cached != null:
			keep_alive.append(cached)
		elif error == OK:
			await LOADING_RESOURCE_WARMUP.prefetch_scene(path, tree, keep_alive)
	# 仅备妥确定的离树设施和地砖，不提前应用房间位置、碰撞或门态。
	for path: String in counts:
		await tree.process_frame
		if not is_inside_tree() or not is_same(_arrival_facility_resources, keep_alive):
			return
		var packed := ResourceLoader.get_cached_ref(path) as PackedScene
		if packed == null:
			continue
		var nodes: Array = []
		_arrival_layout_nodes[packed] = nodes
		var deadline := Time.get_ticks_usec() + 1800
		for i in int(counts[path]):
			if Time.get_ticks_usec() >= deadline:
				await tree.process_frame
				if not is_inside_tree() or not is_same(_arrival_facility_resources, keep_alive):
					return
				deadline = Time.get_ticks_usec() + 1800
			var node := packed.instantiate()
			if node != null:
				nodes.append(node)
	_arrival_prefetch_running = false


func _commit_floor_bundle(floor_index: int, reason := "arrival_gate") -> bool:
	if floor_index in _generated_floor_indices:
		return true
	var context := _begin_floor_bundle(floor_index)
	if context.is_empty():
		return false
	_ensure_structural_shells_resident()
	_connect_floor_bundle_rooms()
	return _finish_floor_bundle(floor_index, reason, context)


func _begin_floor_bundle(floor_index: int) -> Dictionary:
	var context := _prepare_floor_bundle(floor_index)
	if context.is_empty():
		return {}
	context["before_rooms"] = _rooms.size()
	context["before_corridors"] = _corridor_by_edge.size()
	# 记录、拓扑全部有效后才实例化，避免半层节点留在场景树中。
	for record in _records:
		var room_id := str(record.get("id", ""))
		if not _room_by_id.has(room_id):
			_instantiate_dynamic_room(record)
	_plan_room_layout()
	return context


func _connect_floor_bundle_rooms() -> void:
	_bind_shared_edge_doors()
	for declaration in _declared_edges:
		var edge := _edge_key(str(declaration["a"]), str(declaration["b"]))
		if _corridor_by_edge.has(edge):
			continue
		var parent := _room_by_id.get(str(declaration["a"])) as DungeonRoom3D
		var child := _room_by_id.get(str(declaration["b"])) as DungeonRoom3D
		if parent != null and child != null:
			_build_corridor(parent, child, _corridor_by_edge.size())


## 首次按 E 后分批交接。只消费一次交互，不暂停场景、不覆盖玩家输入锁。
## 开门前写盘仍是唯一的不可逆边界。外部存档读不到装配中的临时世界。
func _commit_arrival_gate_in_frames(
	edge: String, lower_room: DungeonRoom3D, lower_door: RoomDoor3D, index: int
) -> void:
	_arrival_gate_pending = true
	var tree := get_tree()
	var seed_at_request := run_seed
	var route := _office_north_route()
	# 过早抵达时继续当前分帧预热，不能在主线程抢读仍在途的资源。
	while _arrival_prefetch_running or (is_instance_valid(route) and route.is_shaft_preparing()):
		await tree.process_frame
		if not is_inside_tree() or _completed or seed_at_request != run_seed:
			_arrival_gate_pending = false
			return
	if not is_instance_valid(lower_door) or not lower_door.openable or not is_instance_valid(lower_room):
		_arrival_gate_pending = false
		return
	_arrival_gate_checkpoint = build_runtime_save_snapshot()
	var ready := await _assemble_arrival_floor(index, tree)
	_arrival_gate_checkpoint = {}
	_arrival_gate_pending = false
	if not ready or not is_inside_tree() or _completed or seed_at_request != run_seed:
		return
	if not is_instance_valid(lower_door) or not lower_door.openable or not is_instance_valid(lower_room):
		return
	_persist_and_open_arrival_gate(edge, lower_door, int(_room_floor_index.get(lower_room.room_id, 0)), index)


func _assemble_arrival_floor(index: int, tree: SceneTree) -> bool:
	var seed_at_start := run_seed
	if index in _generated_floor_indices:
		return true
	var context := _begin_floor_bundle(index)
	if context.is_empty():
		return false
	# 每间新增房的壳体和首次渲染独占一帧，已有常驻壳不重建。
	for i in range(_rooms.size()):
		if i >= int(context["before_rooms"]):
			await tree.process_frame
			if not is_inside_tree() or is_queued_for_deletion() or run_seed != seed_at_start:
				return false
		var room := _rooms[i] as DungeonRoom3D
		if is_instance_valid(room):
			room.ensure_shell_built()
			room.visible = true
	await tree.process_frame
	if not is_inside_tree() or is_queued_for_deletion() or run_seed != seed_at_start:
		return false
	_connect_floor_bundle_rooms()
	# 连接帧余量用于井道挂接，避免 29 层副本同时入树、启用物理并首次绘制。
	# 支线仍整体隐藏且禁用。楼台就绪后才由 _bind_office_north_route 注册房间并激活。
	var route := _office_north_route()
	if is_instance_valid(route) and not route.visible and route.process_mode == Node.PROCESS_MODE_DISABLED:
		var layout := _office_north_passage_layout(index)
		if not layout.is_empty():
			var anchor: Vector2 = layout["stair_origin"]
			var floor_y := _room_block_for_floor(index).to_global(Vector3.DOWN * FLOOR_HEIGHT * index).y
			var interface_point := Vector3(anchor.x, floor_y, anchor.y)
			if route.global_position.distance_to(interface_point) <= 0.01:
				route.build_deep_shaft()
	await tree.process_frame
	if not is_inside_tree() or is_queued_for_deletion() or run_seed != seed_at_start:
		return false
	# 首次显示井道和 97F 的渲染管线开销集中在同一帧。仅延后这两组原本
	# 可见的子树，不改房间、碰撞或灯具的逻辑状态。入口门仍等全部完成才写盘开启。
	var reveal: Array[Node3D] = []
	if is_instance_valid(route) and not route.visible and route.process_mode == Node.PROCESS_MODE_DISABLED:
		for part_name in ["DeepShaft", "Floor97"]:
			var part := route.get_node_or_null(NodePath(part_name)) as Node3D
			if is_instance_valid(part) and part.visible:
				part.hide()
				reveal.append(part)
	var committed := _finish_floor_bundle(index, "arrival_gate", context)
	for part in reveal:
		if committed and is_inside_tree() and not is_queued_for_deletion() and run_seed == seed_at_start:
			await tree.process_frame
		# 即使换局打断交接，也要还原原有子树的可见标记；整条支线由上级统一控制。
		if is_instance_valid(part):
			part.show()
	if not committed or not is_inside_tree() or is_queued_for_deletion() or run_seed != seed_at_start:
		return false
	await tree.process_frame
	return is_inside_tree() and not is_queued_for_deletion() and run_seed == seed_at_start


# 预读选壳和正式生成共享同一份模板表，只持有到本层记录补齐。
var _loading_branch_templates: Dictionary = {}


func _load_secret_branch_room_templates(level_id: String = "") -> Dictionary:
	if not _expedition_loading_active or not is_expedition() or level_id.is_empty():
		return super(level_id)
	if not _loading_branch_templates.has(level_id):
		_loading_branch_templates[level_id] = super(level_id)
	return _loading_branch_templates[level_id] as Dictionary


## 暗门位点读的是手调 TSCN 的根节点，不能拿烘焙壳替换。预读只保留本层真实声明。
func _warm_secret_sites_for_loading(floor_index: int) -> void:
	var plan := _floor_plan_snapshots.get(floor_index, {}) as Dictionary
	if not is_expedition() or not bool(plan.get("valid", false)):
		return
	var paths: Array[String] = []
	var sites: Array[Dictionary] = []
	for spec: Dictionary in plan.get("rooms", []):
		var site := spec.get("secret_site", {}) as Dictionary
		if site.is_empty():
			continue
		sites.append(site)
		var path := expedition_static_layout_path(get_expedition_level_id(), str(spec.get("id", "")))
		if not paths.has(path) and ResourceLoader.exists(path):
			paths.append(path)
		var test_room := site.get("test_room", {}) as Dictionary
		var test_path := str(test_room.get("layout", ""))
		if not test_path.is_empty() and not paths.has(test_path) and ResourceLoader.exists(test_path):
			paths.append(test_path)
	if not sites.is_empty():
		# 与正式分支使用相同入口参数，离树查询后即释放。位点 TSCN 和支线壳共享依赖扫描。
		var level_id := _resolve_branch_level_id()
		var selector := SECRET_BRANCH_SCRIPT.new()
		selector.configure(Vector3.ZERO, run_seed, [], Callable(), Callable(), Callable(),
			_load_secret_branch_room_templates(level_id), Callable(), null, Callable(), level_id)
		paths.append_array(selector.loading_shell_paths(sites))
		selector.free()
	if not paths.is_empty():
		# 读不到时沿用原有的位点回退和逐房必需资源检查。
		await LOADING_RESOURCE_WARMUP.warm_scenes(paths, get_tree(), _loading_scene_resources)
		RuntimePerformanceManager.keep_layouts(paths)


func _prepare_loading_pair(first: int, pair: Dictionary) -> void:
	await _warm_static_layout_pair(first)
	pair["done"] = true


func _commit_floor_bundle_for_loading(floor_index: int, reason: String) -> bool:
	if floor_index in _generated_floor_indices:
		return true
	await _warm_secret_sites_for_loading(floor_index)
	if not is_inside_tree() or is_queued_for_deletion() or _expedition_bootstrap_failed:
		_loading_branch_templates.clear()
		return false
	var context := _prepare_floor_bundle(floor_index)
	_loading_branch_templates.clear()
	if context.is_empty():
		return false
	context["before_rooms"] = _rooms.size()
	context["before_corridors"] = _corridor_by_edge.size()
	# 记录、拓扑全部有效后才实例化，避免半层节点留在场景树中。
	for record in _records:
		var room_id := str(record.get("id", ""))
		if not _room_by_id.has(room_id):
			_instantiate_dynamic_room(record)
	_plan_room_layout()
	# 只提前一对。当前房壳在主线程装配时，下一对可继续走原加载队列。
	# 空渲染后端维持串行，正式校验和读失败的回退仍由建壳入口负责。
	var overlap := DisplayServer.get_name() != "headless"
	var pair := {}
	if overlap and not _rooms.is_empty():
		_prepare_loading_pair(0, pair)
	await get_tree().process_frame
	for index in _rooms.size():
		if index % 2 == 0:
			if overlap:
				while not pair.has("done"):
					if not is_inside_tree() or is_queued_for_deletion() or _expedition_bootstrap_failed:
						return false
					await get_tree().process_frame
			else:
				await _warm_static_layout_pair(index)
			if not is_inside_tree() or is_queued_for_deletion() or _expedition_bootstrap_failed:
				return false
			if overlap and index + 2 < _rooms.size():
				pair = {}
				_prepare_loading_pair(index + 2, pair)
		if not await _build_room_shell_for_loading(_rooms[index]):
			return false
		_report_expedition_loading(0.75 + 0.10 * float(index + 1) / float(_rooms.size()), "正在装配地图 · %d/%d" % [index + 1, _rooms.size()])
	_bind_shared_edge_doors()
	# 走廊按实际建造开销让帧，低开销连接不再固定各等一帧。
	const CORRIDOR_BUDGET_USEC := 2500
	var deadline := Time.get_ticks_usec() + CORRIDOR_BUDGET_USEC
	var built_in_frame := false
	for declaration in _declared_edges:
		var edge := _edge_key(str(declaration["a"]), str(declaration["b"]))
		if _corridor_by_edge.has(edge):
			continue
		var parent := _room_by_id.get(str(declaration["a"])) as DungeonRoom3D
		var child := _room_by_id.get(str(declaration["b"])) as DungeonRoom3D
		if parent != null and child != null:
			_build_corridor(parent, child, _corridor_by_edge.size())
			built_in_frame = true
			if Time.get_ticks_usec() >= deadline:
				await get_tree().process_frame
				if not is_inside_tree() or is_queued_for_deletion() or _expedition_bootstrap_failed:
					return false
				deadline = Time.get_ticks_usec() + CORRIDOR_BUDGET_USEC
				built_in_frame = false
	if built_in_frame:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion() or _expedition_bootstrap_failed:
			return false
	return _finish_floor_bundle(floor_index, reason, context)


func _prepare_floor_bundle(floor_index: int) -> Dictionary:
	var plan := _floor_plan_snapshots.get(floor_index, {}) as Dictionary
	if plan.is_empty() or not bool(plan.get("valid", false)):
		status_label.text = "楼层规划校验失败，入口门保持关闭"
		return {}
	var ids_by_key: Dictionary = {}
	for value in plan.get("rooms", []):
		var spec := value as Dictionary
		ids_by_key[str(spec.get("key", ""))] = str(spec.get("id", ""))
	# 入口壳已由上一层事务创建；本次只补齐其余房间。
	for value in plan.get("rooms", []):
		var spec := value as Dictionary
		if str(spec.get("key", "")) == "entry":
			continue
		var parent_key := str(spec.get("parent_key", ""))
		_append_plan_room_record(plan, spec, str(ids_by_key.get(parent_key, "")))
	# 传送支线（支线秘密房间设计）：本函数是远征房间记录**真正补齐**的地方，
	# 位点声明随这批记录一起到位。`_create_secret_branches` 幂等 ——
	# 入口房那一轮调用会因 records 里还没有带位点的房间而提前返回。
	_create_secret_branches()
	# —— 拓扑边：优先用计划声明的 `connections`，否则回退 `parent_key` ——
	#
	# `parent_key` 只能表达**一棵树**：每个房间一个父，边数 = 房间数 − 1。
	# 这对远征01/02（主路 + 挂法）成立，但对 EGT 式骨架不成立 —— 它是**带环的图**，
	# flow_01/02 各有 2 个环。只按 parent_key 声明边，回连边一条都不会存在：
	# 门不建、`_room_neighbors` 缺边、环闭合的那间房从入口走不到。
	# 实测 25 间房、25 条边声明、`doors_total=0` —— 玩家卡死在入口房。
	#
	# 两条路都声明同一批「无向边」，`_declare_and_register_edge` 内部去重，
	# 所以计划里两种信息都写也不会重复建边。
	var declared_edges := 0
	# `connections` 里存的是**运行时 id**（生成器已做过别名换算），
	# 所以先按 id 直认，认不到再回退按 key 查 —— 两道都试过才不会静默丢边。
	var plan_ids := {}
	for value in plan.get("rooms", []):
		plan_ids[str((value as Dictionary).get("id", ""))] = true
	for value in plan.get("connections", []) as Array:
		var connection := value as Dictionary
		var raw_a := str(connection.get("a", ""))
		var raw_b := str(connection.get("b", ""))
		var a_id := raw_a if plan_ids.has(raw_a) else str(ids_by_key.get(raw_a, ""))
		var b_id := raw_b if plan_ids.has(raw_b) else str(ids_by_key.get(raw_b, ""))
		if a_id.is_empty() or b_id.is_empty() or a_id == b_id:
			continue
		_declare_and_register_edge(a_id, b_id, "horizontal")
		# 纯通洞边：拓扑状态必须如实标成"已开"。
		#
		# `_open_edges` 缺省是 false（"要清房才开"），flow 模式的门**没有门扇**
		# （端口是 `open_passage`，宽度 5m 只挖洞不建门），洞本身永远是通的。
		# 若这里留 false，小地图 / 探索统计 / 后续"进门关人"之类的判据会把
		# 一条明明通着的边当成锁着 —— 状态和几何不一致，是最难查的一类。
		_open_edges[_edge_key(a_id, b_id)] = true
		declared_edges += 1
	for value in plan.get("rooms", []):
		var spec := value as Dictionary
		var parent_key := str(spec.get("parent_key", ""))
		if parent_key.is_empty():
			continue
		var parent_id := str(ids_by_key.get(parent_key, ""))
		var child_id := str(spec.get("id", ""))
		if parent_id.is_empty() or child_id.is_empty() or parent_id == child_id:
			continue
		_declare_and_register_edge(parent_id, child_id, "horizontal")
		declared_edges += 1
	# 手工层的父子树不含回环。只把双端明确标记的通口登记为常开边，
	# 普通侧室门继续沿用原先的开门流程。
	for spec: Dictionary in plan.get("rooms", []):
		var a := str(spec.get("id", ""))
		for port: Dictionary in spec.get("connection_ports", []):
			if not bool(port.get("open_passage", false)):
				continue
			var b := str(ids_by_key.get(str(port.get("target", "")), ""))
			if b.is_empty() or a >= b:
				continue
			var peer_port := _record_connection_port_towards(_find_record(b), a)
			if not bool(peer_port.get("open_passage", false)):
				continue
			var passage := _edge_key(a, b)
			if not _edge_kind_by_key.has(passage):
				_declare_and_register_edge(a, b, "horizontal")
				declared_edges += 1
			_open_passage_edges[passage] = true
			_open_edges[passage] = true
	if declared_edges == 0 and not (plan.get("rooms", []) as Array).is_empty():
		push_warning("[TowerDescent3D] 计划没有声明任何连通边：%s" % str(plan.get("rooms", []).size()))

	var current_exit_id := str(ids_by_key.get("exit", ""))
	var next_floor_index := floor_index + 1
	var next_plan := _floor_plan_snapshots.get(next_floor_index, {}) as Dictionary
	if not next_plan.is_empty():
		_append_next_arrival_shell(plan, current_exit_id, next_plan)

	return {"plan": plan, "ids_by_key": ids_by_key, "current_exit_id": current_exit_id, "next_floor_index": next_floor_index}


## 把计划里 `connections` 声明的边标成"已开"（纯通洞）。
##
## 独立成函数是因为要能被重复调用：`_open_edges` 会被 `_build_topology()` 整体重建，
## 任何"在声明时顺手设一次"的写法都会在它之后失效。本函数只看计划，
## 幂等、与调用时机无关。
func _apply_open_passage_edge_states(plan: Dictionary) -> void:
	for value in plan.get("connections", []) as Array:
		var connection := value as Dictionary
		var a := str(connection.get("a", ""))
		var b := str(connection.get("b", ""))
		if a.is_empty() or b.is_empty() or a == b:
			continue
		var edge := _edge_key(a, b)
		_open_passage_edges[edge] = true
		_open_edges[edge] = true


## flow 关卡开局门权限：**连通门可开启、封闭抵达门不可开启**。
##
## EGT 的门是"通道"，不是"需要按 E 的隔断"：玩家一路走过去，进战斗房时才落门，
## 清完恢复可开启。**门板开局都是关着的**——「可开启」靠走近自动开表达，
## 不是靠"先替你敞开"（见 `RoomDoor3D` 的感应段与业主 2026-10-30 的口径）。
##
## 反过来，**封闭抵达门**（`door_targets` 该侧为空串）恒不可开启：它是退局气闸，
## 打开等于在墙上开一个通向房间外的洞 —— 玩家直接走出地图。
## `RoomDoor3D` 自身缺省就是开的，所以这里要**显式关**，不能靠默认值。
##
## 判据统一收在 `_sync_flow_room_doors()` 里（同一条规则也管「进已清房」），
## 本函数只负责"对全部房间跑一遍 + 记账"。
func _open_all_flow_doors() -> void:
	var openable_count := 0
	var closed := 0
	for room_value in _room_by_id.values():
		var room := room_value as DungeonRoom3D
		if room == null or not is_instance_valid(room):
			continue
		var report := _sync_flow_room_doors(room, true)
		openable_count += int(report.get("openable", 0))
		closed += int(report.get("closed", 0))
	set_meta("flow_doors_openable_on_start", openable_count)
	set_meta("flow_doors_closed_on_start", closed)


## 竖直幕墙挂场景根，世界坐标不随楼层流送或区块变换。
func _flow_view_mask_parent() -> Node:
	return self


## 当前房间变化后重建黑幕。幂等：只有房间真的变了才重建。
##
## 装配完成时 `_current_room_id` 还没被基类写过（玩家刚出生），此时按入口房
## `start` 挖洞 —— 否则第一帧会是"整屏全黑"，玩家以为关卡坏了。
func _refresh_flow_view_mask(force := false) -> void:
	if not _uses_room_view_curtain():
		return
	var room_id := _current_room_id
	if room_id.is_empty() or not _room_by_id.has(room_id):
		room_id = "start"
	if not force and _flow_view_mask_room_id == room_id:
		return
	_flow_view_mask_room_id = room_id
	_build_flow_view_mask(room_id)


## 清掉所有黑幕 / 幕墙节点（包括历史遗留位置）。
##
## 两个坑叠在一起，必须都处理：
##
## ① **挂载点在历史上变过**（先 `Blocks/Expedition`，后场景根）。只清"当前 parent 下"
##    会把旧位置那份留在树上 —— 它是 27m 高的墙，会一直被当成"塔楼高墙穿房"。
##    所以按**名字前缀**全树扫描，不看 parent。
## ② **`queue_free()` 是延迟的，名字要到帧末才释放**。先 free 旧节点、紧接着
##    `add_child` 同名新节点，Godot 会因为重名把**新**节点自动改成匿名
##    `@MeshInstance3D@NNN` —— 于是它在树里既搜不到名字、又被当成"塔楼高墙"。
##    所以这里先 `remove_child()`（立刻释放名字），再 free。
func _clear_flow_view_nodes() -> void:
	if _legacy_flow_masks_cleared:
		if is_instance_valid(_flow_view_wall_root):
			var parent := _flow_view_wall_root.get_parent()
			if parent != null:
				parent.remove_child(_flow_view_wall_root)
			_flow_view_wall_root.queue_free()
			_flow_view_wall_root = null
		return
	# Discover historical authored roots once. Subsequent masks have a single owner.
	_legacy_flow_masks_cleared = true
	_flow_view_wall_root = null
	for node in find_children("FlowViewWalls*", "", true, false):
		var parent := node.get_parent()
		if parent != null:
			parent.remove_child(node)
		node.queue_free()
	for node in find_children("FlowViewMask*", "", true, false):
		var parent := node.get_parent()
		if parent != null:
			parent.remove_child(node)
		node.queue_free()


func _build_flow_view_mask(hole_room_id: String) -> void:
	## 房间外遮挡：**只建竖直幕墙**（见下方 `_build_flow_view_walls()`）。
	##
	## 早期版本还有一层"水平黑色平面 + 挖洞"（FlowViewMask）。它被删掉有两个原因：
	##
	## ① **视差**。平面在 Y = 2.88m、相机在 10.26m，视线穿过平面的交点比地面落点
	##    更靠近相机（约 0.72 倍）。于是"世界坐标的洞"和"屏幕上的洞"永远对不上：
	##    洞外扩一点就露出墙外地面（业主红框那条缝），洞内缩一点就把墙顶剖面也盖黑。
	##    挪相机位置缝宽还会变 —— 这个形状无解。
	## ② **观感**。业主 2026-10-28：「顶部横截面可以露出来，这样更有顶视角游戏的感觉」。
	##    水平面在墙顶上方 0.08m，正好把房间四周的墙顶剖面整圈盖掉，
	##    房间看着像个"顶被掀了的盒子"，反而没有顶视角厚度。
	##
	## 竖直幕墙没有这两个问题：它贴在**墙外表面**、从地面以下一直到 26m（远高于相机），
	## 从房间内看向房间外的任何视线都必然穿过它，与相机位置无关；
	## 而它是竖直的，俯视时完全不遮挡墙顶水平剖面。
	##
	## 留一个空壳函数是为了保留调用点与"换房重建"的语义（幕墙要跟着房间走）。
	_clear_flow_view_nodes()
	_build_flow_view_walls(hole_room_id)


func _uses_room_view_curtain() -> bool:
	return _flow_rules_active or room_view_curtain_enabled


func _room_view_curtain_footprint(room: DungeonRoom3D, dimensions: Vector2) -> Rect2:
	var origin := Vector2(room.global_position.x, room.global_position.z)
	var footprint := Rect2(origin - dimensions * 0.5, dimensions)
	var bounds := room_view_curtain_bounds.get(room.room_id, AABB()) as AABB
	if bounds.has_volume():
		var world_bounds := room.get_authored_layout_world_transform() * bounds
		footprint = footprint.merge(Rect2(
			Vector2(world_bounds.position.x, world_bounds.position.z),
			Vector2(world_bounds.size.x, world_bounds.size.z)
		))
	return footprint


func _room_view_curtain_vertical_span(room: DungeonRoom3D) -> Vector2:
	var bottom := room.global_position.y + FLOW_VIEW_WALL_BOTTOM_M
	var top := room.global_position.y + FLOW_VIEW_WALL_TOP_M
	for value: Variant in _rooms:
		if not is_instance_valid(value):
			continue
		var level_room := value as DungeonRoom3D
		var y := level_room.global_position.y
		var bounds := room_view_curtain_bounds.get(level_room.room_id, AABB()) as AABB
		bottom = minf(bottom, y + FLOW_VIEW_WALL_BOTTOM_M)
		top = maxf(top, y + FLOW_VIEW_WALL_TOP_M)
		if bounds.has_volume():
			var world_bounds := level_room.get_authored_layout_world_transform() * bounds
			bottom = minf(bottom, world_bounds.position.y + FLOW_VIEW_WALL_BOTTOM_M)
			top = maxf(top, world_bounds.end.y + FLOW_VIEW_WALL_GAP_M)
	return Vector2(bottom, top)


func _build_flow_view_walls(hole_room_id: String) -> void:
	var room := _room_by_id.get(hole_room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		return
	var dims := room.get_dimensions()
	if dims.x <= 0.0 or dims.y <= 0.0:
		return
	var rp := room.global_position
	# 沿脚印外侧竖起幕墙，保留当前房间的墙顶和门洞。
	var off := room_view_curtain_wall_thickness_m * 0.5 + FLOW_VIEW_WALL_GAP_M
	var footprint := _room_view_curtain_footprint(room, dims).grow(off)
	var x0 := footprint.position.x
	var x1 := footprint.end.x
	var z0 := footprint.position.y
	var z1 := footprint.end.y
	var vertical_span := _room_view_curtain_vertical_span(room)
	var bottom := vertical_span.x
	var top := vertical_span.y
	var material := _flow_view_mask_material()
	var walls := Node3D.new()
	walls.name = "FlowViewWalls"
	var door_count := 0
	for side_value in ["north", "south", "west", "east"]:
		var side := str(side_value)
		var along_x := side in ["north", "south"]
		var fixed := z0 if side == "north" else (z1 if side == "south" else (x0 if side == "west" else x1))
		var u_start := (x0 - off) if along_x else (z0 - off)
		var u_end := (x1 + off) if along_x else (z1 + off)
		var openings := _room_view_curtain_openings(room, side, u_start, u_end, vertical_span)
		door_count += openings.size()
		var quads := _flow_view_side_quads(u_start, u_end, openings, bottom, top)
		if quads.is_empty():
			continue
		var vertices := PackedVector3Array()
		for quad_value in quads:
			var quad: Array = quad_value
			var a := _flow_view_point(along_x, fixed, float(quad[0]), float(quad[2]))
			var b := _flow_view_point(along_x, fixed, float(quad[1]), float(quad[2]))
			var c := _flow_view_point(along_x, fixed, float(quad[1]), float(quad[3]))
			var d := _flow_view_point(along_x, fixed, float(quad[0]), float(quad[3]))
			vertices.append(a)
			vertices.append(b)
			vertices.append(c)
			vertices.append(a)
			vertices.append(c)
			vertices.append(d)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		var panel := MeshInstance3D.new()
		panel.name = "FlowViewWalls%s" % side.capitalize()
		panel.mesh = mesh
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		panel.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		panel.set_meta("view_wall_side", side)
		panel.set_meta("view_wall_quad_count", quads.size())
		panel.set_meta("view_wall_hole_count", openings.size())
		panel.set_meta("view_wall_openings", openings)
		# 保留同标高幕墙的原有只读验收字段。
		panel.set_meta("view_wall_holes", openings.map(func(hole: Rect2) -> Vector2:
			return Vector2(hole.position.x, hole.end.x)))
		panel.set_meta("view_wall_hole_top", rp.y + FLOW_ROOM_WALL_HEIGHT_M)
		walls.add_child(panel)
	# 顶点是世界坐标：用 top_level 忽略父节点变换，避免被区块偏移一次。
	walls.top_level = true
	_flow_view_mask_parent().add_child(walls)
	walls.global_transform = Transform3D.IDENTITY
	walls.set_meta("view_wall_room_id", hole_room_id)
	walls.set_meta("view_wall_bottom", bottom)
	walls.set_meta("view_wall_top", top)
	walls.set_meta("view_wall_offset", off)
	walls.set_meta("view_wall_door_count", door_count)
	walls.set_meta("view_wall_rect", Rect2(x0, z0, x1 - x0, z1 - z0))
	_flow_view_wall_root = walls


## 洞沿墙位置服从已有门扇测量，匹配端口后再取净宽和门槛标高。
func _room_view_curtain_openings(
	room: DungeonRoom3D, side: String, u_start: float, u_end: float, span: Vector2
) -> Array[Rect2]:
	var along_x := side in ["north", "south"]
	var origin := room.global_position
	var axis_origin := origin.x if along_x else origin.z
	var door_metrics: Dictionary[float, Vector2] = {}
	var full_height := {}
	for lane_value in room.get_wall_door_lanes(side):
		door_metrics[float(lane_value)] = Vector2(origin.y, TOWER_GEOMETRY.DOOR_CLEAR_WIDTH_M)
	for port: Dictionary in room.connection_ports:
		if str(port.get("side", "")) != side:
			continue
		var target_id := str(port.get("target_room_id", ""))
		var neighbor := _room_by_id.get(target_id) as DungeonRoom3D
		var declared_lane := float(port.get("lane_m", 0.0))
		var lane := declared_lane
		var sill_y := origin.y + float(port.get("height_m", 0.0))
		if bool(port.get("open_passage", false)):
			full_height[lane] = true
			door_metrics[lane] = Vector2(sill_y, float(port["door_width_m"]))
			continue
		var door := room.get_door_node_by_port(str(port.get("port_id", "")))
		if door == null:
			door = room.get_door_node_towards(target_id)
		# 共墙上的门可以完全由对面房间持有。端口仍为当前房间保留洞口。
		if door == null and room_view_curtain_enabled and is_instance_valid(neighbor):
			door = neighbor.get_door_node_towards(room.room_id)
		if is_instance_valid(door):
			var offset := door.global_position - origin
			lane = offset.x if along_x else offset.z
			sill_y = door.global_position.y
		if (
			not door_metrics.has(lane) and not door_metrics.has(declared_lane)
			and (not room_view_curtain_enabled or not is_instance_valid(neighbor))
		):
			continue
		if not is_equal_approx(lane, declared_lane):
			door_metrics.erase(declared_lane)
		var width := maxf(TOWER_GEOMETRY.DOOR_CLEAR_WIDTH_M, float(port.get("door_width_m", 0.0)))
		door_metrics[lane] = Vector2(sill_y, width)
	var openings: Array[Rect2] = []
	for lane: float in door_metrics:
		var metrics := door_metrics[lane]
		var half_width := metrics.y * 0.5 + FLOW_VIEW_DOOR_HOLE_BLEED_M
		var from := maxf(u_start, axis_origin + lane - half_width)
		var to := minf(u_end, axis_origin + lane + half_width)
		var low := maxf(span.x, metrics.x + FLOW_VIEW_WALL_BOTTOM_M)
		var high := span.y if full_height.has(lane) else minf(span.y, metrics.x + _room_view_curtain_opening_top_m(room))
		if to - from > 0.01 and high > low:
			openings.append(Rect2(from, low, to - from, high - low))
	openings.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	return openings


## 实心墙段加门上过梁。门下还有深井时也生成门下的挡片。
func _flow_view_side_quads(
	u_start: float, u_end: float, openings: Array[Rect2], bottom: float, top: float
) -> Array:
	var quads: Array = []
	var cursor := u_start
	for hole: Rect2 in openings:
		var hole_from := maxf(cursor, hole.position.x)
		var hole_to := hole.end.x
		if hole_to <= hole_from:
			continue
		if hole_from > cursor:
			quads.append([cursor, hole_from, bottom, top])
		if hole.position.y > bottom:
			quads.append([hole_from, hole_to, bottom, hole.position.y])
		if hole.end.y < top:
			quads.append([hole_from, hole_to, hole.end.y, top])
		cursor = hole_to
	if cursor < u_end:
		quads.append([cursor, u_end, bottom, top])
	return quads


func _flow_view_point(along_x: bool, fixed: float, u: float, y: float) -> Vector3:
	return Vector3(u, y, fixed) if along_x else Vector3(fixed, y, u)


func _flow_view_mask_material() -> StandardMaterial3D:
	if _flow_curtain_material != null:
		return _flow_curtain_material
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	material.disable_fog = true
	_flow_curtain_material = material
	return material


## EGT 的"连通房"（两房之间的 5×5 小间，本关的 `cr*`）原本**一盏灯都没有** ——
## 实测 9 间里 8 间 `WastelandLight3D` 计数为 0。
##
## 幕墙在门洞处留口只解决了"被遮挡"，解决不了"门后本来就没光"：洞是通了，
## 可看进去还是个没光的盒子，业主看到的依旧是"门的位置有黑幕"。
##
## 数值全部按**房间尺寸**定，不是试出来的：
##   · 范围 4.5m：5×5 小间半对角 √(2.5² + 2.5²) = 3.54m，4.5 刚好照满自身，
##     且**不外溢到隔壁大房**。
##   · 能量 3.0：小间 25㎡，比战斗房小一个数量级，3.0 让它落在与房间地面同档亮度。
##   · 高度 2.35m：低于门洞净高 2.5m，从隔壁看进来是一层平铺的环境光，不像挂了盏灯。
##
## ⚠️ **范围绝不能放大**。项目用 `gl_compatibility` 后端（`project.godot` →
## `renderer/rendering_method`），该后端**每个物体最多接收 8 盏灯**。第一版取 9m /
## 2.4 能量，九盏灯的范围全部盖住隔壁战斗房，把房间自己的顶灯挤出预算 ——
## 表现是"房间比改之前更暗"（实测截图）。范围压到自身尺寸后不再影响隔壁。
##
## 判据用**几何**（两向都 ≤ `FLOW_PASSAGE_ROOM_MAX_SIDE_M`）+ flow 开关，不看 room_id：
## ID 是内容，机制不该按 ID 分支（见 `docs/v0.1/关卡接入规范.md`）。
const FLOW_PASSAGE_ROOM_MAX_SIDE_M := 8.0
const FLOW_PASSAGE_FILL_ENERGY := 3.0
const FLOW_PASSAGE_FILL_RANGE_M := 4.5


func _ensure_flow_passage_lighting() -> void:
	if not _flow_rules_active:
		return
	for room in _rooms:
		var passage := room as DungeonRoom3D
		if passage == null or not is_instance_valid(passage):
			continue
		var dims := passage.get_dimensions()
		if dims.x <= 0.0 or dims.y <= 0.0:
			continue
		if maxf(dims.x, dims.y) > FLOW_PASSAGE_ROOM_MAX_SIDE_M:
			continue
		# 幂等：房间节点随 bundle 重建，这里兜住"同一节点被重复调用"的情况。
		if passage.get_node_or_null("FlowPassageFill") != null:
			continue
		var light := OmniLight3D.new()
		light.name = "FlowPassageFill"
		# 颜色沿用 `WastelandLight3D` 的出厂色（房间顶灯同色系）：
		# 小间的光与房间里的灯是同一套冷暖，才不像贴了个补丁。
		light.light_color = Color(0.34, 0.75, 1.0)
		light.light_energy = FLOW_PASSAGE_FILL_ENERGY
		light.omni_range = FLOW_PASSAGE_FILL_RANGE_M
		light.shadow_enabled = false
		light.distance_fade_enabled = false
		light.light_cull_mask = GameDesignConfig.LIGHT_MASK_WORLD_AND_PLAYER
		light.position = Vector3(0.0, 2.35, 0.0)
		passage.add_child(light)


func _finish_floor_bundle(floor_index: int, reason: String, context: Dictionary) -> bool:
	var plan: Dictionary = context["plan"]
	var ids_by_key: Dictionary = context["ids_by_key"]
	var current_exit_id: String = context["current_exit_id"]
	var next_floor_index: int = context["next_floor_index"]
	# 纯通洞边的"已开"状态**在这里再落一次**：`_prepare_floor_bundle()` 里设过一次，
	# 但后续 `_build_topology()` 会 `_open_edges.clear()` 并按「缺省要清房才开」重建，
	# 把那次设置冲掉（实测 26 条边全部回到 false）。
	# 注册楼层及手作支线后统一提交小地图，避免先深拷贝一份不完整的房间表。
	_apply_open_passage_edge_states(plan)
	_rebuild_floor_stage(floor_index)
	if _floor_room_ids.has(next_floor_index):
		_rebuild_floor_stage(next_floor_index)
	_ensure_floor_generated(floor_index, reason)
	if _flow_rules_active:
		_ensure_flow_passage_lighting()
	_last_bundle_room_count = _rooms.size() - int(context["before_rooms"])
	_last_bundle_corridor_count = _corridor_by_edge.size() - int(context["before_corridors"])
	# ⚠️ 远征豁免：远征关卡的设计源里也有一间 role=="boss" 的房（13 房版主路含 Boss），
	# 于是 `plan.boss_floor` 会是 true。但远征的终点契约是**撤离房里的 STANDARD 信标**，
	# 不是塔楼的「Boss 层打完开撤离」。若这里不排除远征，BOSS_KILL 信标会先把
	# `_extraction` 占住 ⇒ 下面 4492 行的 `is_expedition() and _extraction == null`
	# 永远为假 ⇒ STANDARD 信标从不生成 ⇒ `has_expedition_extraction()` 恒假
	# （内置回退 7 房没有 boss 房才不会踩到，13 房数据驱动版必踩）。
	if not is_expedition() and bool(plan.get("boss_floor", false)) and _extraction == null:
		var boss_room := _room_by_id.get(str(ids_by_key.get("boss", ""))) as DungeonRoom3D
		if boss_room != null:
			_extraction = _create_extraction_beacon(boss_room, "BOSS_KILL", 30.0, true, Vector3.ZERO)
			_conditional_extractions["BOSS_KILL"] = _extraction
	# 远征关卡的终点就是撤离房：不生成 Boss 门、不生成楼层电梯，
	# 只在尽头那间 25×25 撤离房里放一座常驻可用的 STANDARD 撤离信标。
	if is_expedition() and _extraction == null:
		# The terminal is identified by its role, not a particular blueprint key.
		# Authored and flow plans may use different keys for the same extraction capability.
		var extraction_room: DungeonRoom3D = null
		for terminal_value in plan.get("rooms", []) as Array:
			var terminal := terminal_value as Dictionary
			if str(terminal.get("role", "")) == "extraction":
				extraction_room = _room_by_id.get(
					str(ids_by_key.get(str(terminal.get("key", "")), ""))
				) as DungeonRoom3D
				break
		if extraction_room != null:
			var expedition_beacon := _create_extraction_beacon(
				extraction_room, "STANDARD", 30.0, false, Vector3.ZERO
			)
			expedition_beacon.defense_encounter_enabled = expedition_extraction_defense_enabled
			_extraction = expedition_beacon
			_standard_extraction = expedition_beacon
			_conditional_extractions["STANDARD"] = expedition_beacon
	# 塔楼 95F 是终端 Boss：不生成楼层电梯，由 Boss 撤离信标收尾。
	if not is_expedition() and int(plan.get("floor_number", 0)) == 95 and not _elevator_facilities_by_floor.has(95):
		var exit_room := _room_by_id.get(current_exit_id) as DungeonRoom3D
		if exit_room != null:
			var pose := _elevator_wall_pose(exit_room)
			var level_elevator := _create_level_elevator(
				95, current_exit_id, pose["position"] as Vector3, float(pose["rotation_y"])
			)
			level_elevator.set_meta("unique_level_elevator", true)
	# 本层房间是在这里才实例化的：和平区普通门必须在生成之后补挂交通门组件
	# （`_ready()` 那次只能覆盖开场就已在场的房间；98F 四房在标准流程里由到达门
	# 事务才建）。安装器本身幂等，重复调用只会重新 configure 既有组件。
	_install_simple_transit_door_components()
	# `_ensure_floor_generated()` 会走 `_prepare_layout_rooms() → _build_topology()`，
	# 那一步 `_open_edges.clear()` 之后按「缺省要清房才开」重建 —— 所以纯通洞边的
	# "已开"状态必须在这里**最后一次**落，否则前面设过的都会被冲掉
	# （实测 26 条边全部回到 false，与几何完全相反）。
	_apply_open_passage_edge_states(plan)
	minimap.configure(_records, _open_edges)
	_update_floor_visibility_state()
	return true


func _append_next_arrival_shell(
	current_plan: Dictionary, current_exit_id: String, next_plan: Dictionary
) -> void:
	var next_entry := (_plan_spec(next_plan, "entry") as Dictionary).duplicate(true)
	var next_hub := _plan_spec(next_plan, "hub")
	var upper_floor_number := int(current_plan.get("floor_number", 98))
	var next_floor_index := int(next_plan.get("floor_index", 3))
	var lower_endpoint_id := str(next_entry.get("id", ""))
	if upper_floor_number % 5 == 0:
		var original_position := next_entry.get("position", Vector2.ZERO) as Vector2
		var hub_position := next_hub.get("position", Vector2.ZERO) as Vector2
		var toward_hub := (hub_position - original_position).normalized()
		next_entry["position"] = original_position + toward_hub * 20.0
		lower_endpoint_id = "airlock_%d_%d" % [upper_floor_number, upper_floor_number - 1]
		_append_tower_record(
			lower_endpoint_id, "STAIR_LOBBY", "tower_cell",
			Vector3(original_position.x, -FLOOR_HEIGHT * float(next_floor_index), original_position.y),
			current_exit_id, next_floor_index, "segment_airlock", Vector2(15.0, 15.0)
		)
	_append_plan_room_record(next_plan, next_entry, lower_endpoint_id)
	var next_entry_id := str(next_entry.get("id", ""))
	var entry_record := _find_record(next_entry_id)
	var front_direction := _direction_between(
		entry_record.get("position", Vector3.ZERO) as Vector3,
		_plan_world_position(next_plan, next_hub)
	)
	(entry_record["doors"] as Array).append(front_direction)
	(entry_record["door_targets"] as Dictionary)[front_direction] = str(next_hub.get("id", ""))
	if lower_endpoint_id != next_entry_id:
		_declare_and_register_edge(lower_endpoint_id, next_entry_id, "horizontal")
		_airlock_front_edges[_edge_key(lower_endpoint_id, next_entry_id)] = next_floor_index
	var side := str(current_plan.get("exit_side", "west"))
	_declare_and_register_edge(current_exit_id, lower_endpoint_id, "vertical", side, side, side)
	var vertical_edge := _edge_key(current_exit_id, lower_endpoint_id)
	_floor_seed_gate_edges[vertical_edge] = next_floor_index
	_descent_side_sequence.append(side)
	if upper_floor_number % 5 == 0:
		_boss_descent_gate_edges[vertical_edge] = next_floor_index
	if upper_floor_number == 95:
		_level_elevator_edge = vertical_edge


func _declare_and_register_edge(
	a: String, b: String, kind: String, side := "", a_door_side := "", b_door_side := ""
) -> void:
	var edge := _edge_key(a, b)
	if not _edge_kind_by_key.has(edge):
		_declare_edge(a, b, kind, side, a_door_side, b_door_side)
	_register_edge_topology(a, b, kind, side, a_door_side, b_door_side)


func _register_edge_topology(
	a: String, b: String, kind: String, side := "", a_door_side := "", b_door_side := ""
) -> void:
	if not _room_neighbors.has(a):
		_room_neighbors[a] = []
	if not _room_neighbors.has(b):
		_room_neighbors[b] = []
	if b not in (_room_neighbors[a] as Array):
		(_room_neighbors[a] as Array).append(b)
	if a not in (_room_neighbors[b] as Array):
		(_room_neighbors[b] as Array).append(a)
	var edge := _edge_key(a, b)
	if not _open_edges.has(edge):
		_open_edges[edge] = false
	var a_record := _find_record(a)
	var b_record := _find_record(b)
	if a_record.is_empty() or b_record.is_empty():
		return
	if Block00MasterOfficeLayout3D.is_removed_door_pair(a, b) and bool(a_record.get("authored_layout_peaceful", false)):
		_open_edges[edge] = true
	var a_side := a_door_side
	var b_side := b_door_side
	if kind == "vertical":
		a_side = side if a_side.is_empty() else a_side
		b_side = side if b_side.is_empty() else b_side
		_vertical_arrival_open[edge] = false
	else:
		var a_port := _record_connection_port_towards(a_record, b)
		var b_port := _record_connection_port_towards(b_record, a)
		if not a_port.is_empty() and not b_port.is_empty():
			a_side = str(a_port.get("side", ""))
			b_side = str(b_port.get("side", ""))
		else:
			a_side = _direction_between(a_record["position"], b_record["position"])
			b_side = _opposite_direction(a_side)
		_edge_door_sides_by_key[edge] = {a: a_side, b: b_side}
	for pair in [[a_record, a_side, b, true], [b_record, b_side, a, false]]:
		var record := pair[0] as Dictionary
		var direction := str(pair[1])
		# 兜底：恢复到旧档 / 由更早路径构建、没吃 `_record()` 新初始化的 record
		# 可能仍缺这个键。补齐即可 —— 缺键的正确语义与空字典完全一致。
		if not (record.get("door_endpoint_owners") is Dictionary):
			record["door_endpoint_owners"] = {}
		if direction not in (record["doors"] as Array):
			(record["doors"] as Array).append(direction)
		(record["door_targets"] as Dictionary)[direction] = str(pair[2])
		(record["door_endpoint_owners"] as Dictionary)[direction] = bool(pair[3])
		# An assembled flow wall can have both an inbound and an outbound edge.
		# This record is local to the run; never write ownership into the whitebox.
		if _flow_rules_active and kind == "horizontal" and bool(record.get("art_layer_keep_structure", false)):
			var local_port := _record_connection_port_towards(record, str(pair[2]))
			if not local_port.is_empty() and not str(local_port.get("port_id", "")).is_empty():
				local_port["owns_leaf"] = bool(pair[3])


func _record_connection_port_towards(record: Dictionary, target_room_id: String) -> Dictionary:
	for value in record.get("connection_ports", []) as Array:
		var port := value as Dictionary
		if str(port.get("target_room_id", "")) == target_room_id:
			return port
	return {}


## 显式端口关卡的一条水平边只生成一套门墙、门扇和门功能。父端（edge.a）
## 是唯一实体所有者；子端房间只把同一 RoomDoor3D 引用登记到自己的门槽，
## 因而从任一侧交互都命中同一个状态机，不会再出现两扇门重叠。
## 该房间的这个方向上，是否存在**本该建出实体门扇**的端口（门宽 ≤3m 的标准门）。
## 用来区分「通洞边本来就没有门扇」与「门扇该有却没建出来」两种 shared_door == null。
func _edge_expects_door_leaf(room: DungeonRoom3D, side: String) -> bool:
	if room == null:
		return false
	for port_value in room.connection_ports:
		var port := port_value as Dictionary
		if str(port.get("side", "")) != side:
			continue
		var width := float(port.get("door_width_m", 0.0))
		if width > 0.0 and (width <= 3.0 or str(port.get("door_kind", "")) in ["double_slide", "barred_slide", "wide_slide"]):
			return true
	return false


func _bind_shared_edge_doors() -> void:
	for declaration_value in _declared_edges:
		var declaration := declaration_value as Dictionary
		if str(declaration.get("kind", "horizontal")) != "horizontal":
			continue
		var owner_id := str(declaration.get("a", ""))
		var peer_id := str(declaration.get("b", ""))
		var owner := _room_by_id.get(owner_id) as DungeonRoom3D
		var peer := _room_by_id.get(peer_id) as DungeonRoom3D
		if owner == null or peer == null:
			continue
		if owner.authored_layout_asset_id == "ENV-BATTLE-BLOCK00-ART-LAYOUT-3D" and Block00MasterOfficeLayout3D.is_removed_door_pair(owner_id, peer_id):
			continue
		var edge := _edge_key(owner_id, peer_id)
		var sides := _edge_door_sides_by_key.get(edge, {}) as Dictionary
		var owner_side := str(sides.get(owner_id, ""))
		var peer_side := str(sides.get(peer_id, ""))
		if owner_side.is_empty() or peer_side.is_empty():
			continue
		var owner_port := owner.get_connection_port_towards(peer_id)
		var peer_port := peer.get_connection_port_towards(owner_id)
		if bool(owner_port.get("open_passage", false)):
			continue
		if not bool(owner_port.get("owns_leaf", owner.owns_door_endpoint(owner_side))) or bool(peer_port.get("owns_leaf", peer.owns_door_endpoint(peer_side))):
			continue
		# 一墙多门时 `get_door_node(方向)` 只给该方向第一扇，会张冠李戴
		# （room_04 的门会被指向"通向 room_03 的那扇"）。按端口取才精确 ——
		# 端口的 target 就是"这扇门通向哪一间"。
		#
		# ⚠ 2026-10-16 修：按端口取不到时必须**回落**到按方向取。
		# 远征01 的门扇走 `_build_door()` 的**按方向**路径建出，`_door_nodes_by_port`
		# 始终为空 ⇒ 旧实现按端口拿到 null 就直接 `continue`，**共享门在本关从未被绑过**。
		# 后果两个，都是玩家直接摸得到的：
		#   ① 本房 `_door_nodes` 里没有入口门 ⇒ `set_room_seal()` 关不到它；
		#   ② `get_nearest_door()` 只遍历 `_door_nodes` ⇒ 本房一侧开不了那扇门
		#      （共享门沦为单向门）。
		# 一墙多门时端口优先（target 更精确），回落只在端口取不到时生效、不会覆盖它。
		#
		# 绑进来的门，其 `RoomDoor3D.direction` 记的仍是**建门方**的方位标号，与本房
		# 登记的键**不同名**（共享边两端方位是镜像的）。这不影响功能：`direction` 只作
		# 诊断用，全仓**没有任何生产代码读它**；交互目标走的是本房
		# `door_targets[登记键]`（见 `DungeonRoom3D.get_nearest_door`），所以对端拿到的
		# 目标房是**正确**的。唯一依赖「键 == door.direction」的是
		# `verify_door_passability` 测试 1，已随之改正。
		var shared_door: RoomDoor3D = null
		var owner_port_id := str(owner_port.get("port_id", ""))
		if not owner_port_id.is_empty():
			shared_door = owner.get_door_node_by_port(owner_port_id)
		if shared_door == null and not owner_port.has("owns_leaf"):
			shared_door = owner.get_door_node(owner_side)
		if shared_door == null:
			# 该边是 5m 通洞 / 坍塌（白盒里本来就没有墙件）⇒ 本来就没有门扇可共享。
			# 只有"按端口本该有门扇、却没建出来"才是真错误。
			if _edge_expects_door_leaf(owner, owner_side):
				push_error("TowerDescent3D: 边 %s 的唯一门实体缺失" % edge)
			continue
		var local_id := str(peer_port.get("port_id", "")) if peer_port.has("owns_leaf") else ""
		peer.bind_shared_door(peer_side, shared_door, local_id)
		shared_door.set_meta("shared_edge_key", edge)
		shared_door.set_meta("shared_door_owner_room_id", owner_id)
		shared_door.set_meta("shared_door_peer_room_id", peer_id)
		for endpoint in [owner, peer]:
			var art := endpoint.get_node_or_null("AuthoredLayoutArtRoot") as Node3D
			if art != null:
				endpoint._adopt_static_port_door_visuals(art)


func _instantiate_dynamic_room(record: Dictionary) -> void:
	var room := DYNAMIC_ROOM_SCENE.instantiate() as DungeonRoom3D
	room.configure({
		"room_id": record["id"], "room_type": record["type"], "size_class": record["size"],
		"doors": record["doors"], "door_targets": record.get("door_targets", {}), "theme": visual_theme,
		"door_policies": _door_policies_for_record(record),
		"seed": run_seed + int(record["index"]) * 104729, "is_main_path": record["main"],
		"custom_dimensions": record.get("custom_dimensions", Vector2.ZERO),
		"tower_module_shell": bool(record.get("tower_module_shell", false)),
		"open_wall_directions": record.get("open_wall_directions", []),
		"enemy_spawn_plan": record.get("enemy_spawn_plan", {}),
		"boss_reinforcement_plan": record.get("boss_reinforcement_plan", {}),
		"spawn_placements": record.get("spawn_placements", []),
		"encounter": record.get("encounter", {}),
		# 房间级「额外追加一只指定精英」（2026-11-03）。与其余房间级字段同样逐级透传；
		# 未写本段的关卡得到空串 ⇒ 不追加，行为逐字不变。
		"elite_id": str(record.get("elite_id", "")),
		"spawn_boxes_only": bool(record.get("spawn_boxes_only", false)),
		"reward_plan": record.get("reward_plan", {}),
		"chest_placements": record.get("chest_placements", []),
		"safe_room_corner_l": bool(record.get("safe_room_corner_l", false)),
		"authored_layout_shell": bool(record.get("authored_layout_shell", false)),
		"authored_layout_asset_id": str(record.get("authored_layout_asset_id", "")),
		"authored_layout_version": str(record.get("authored_layout_version", "")),
		"authored_layout_room_id": str(record.get("authored_layout_room_id", "")),
		"authored_layout_peaceful": bool(record.get("authored_layout_peaceful", false)),
		"search_facilities_enabled": bool(record.get("search_facilities_enabled", true)),
		# 程序化随机家具总开关：记录里没有这个键 ⇒ true（未声明关卡行为逐字不变）。
		"procedural_furniture_enabled": bool(record.get("procedural_furniture_enabled", true)),
		"reactive_vault": record.get("reactive_vault", {}),
		# 入口安全房中央五件固定易碎陈设：与上一条同一口径，记录里没有这个键 ⇒ true。
		"fixed_lobby_clutter_enabled": bool(record.get("fixed_lobby_clutter_enabled", true)),
		"authored_room_light_on": bool(record.get("authored_room_light_on", false)),
		"authored_room_light_removed": bool(record.get("authored_room_light_removed", false)),
		"room_ceiling_light_only": room_ceiling_light_only,
		"require_entry_reachable_spawn": require_entry_reachable_spawns and (record.get("encounter", {}) as Dictionary).get("spawn_mode", "") == "preplaced" and str(record.get("type", "")) != "BOSS",
		"authored_layout_instances": record.get("authored_layout_instances", []),
		"static_layout_scene_path": str(record.get("static_layout_scene_path", "")),
		# 美术复用键的主体（`RuntimeRoomArtSource.describe()` 拿它当文件名前缀）。
		# 未声明模板的楼层（塔楼）为空的 ⇒ describe() 退回 room_id，行为与旧版等价。
		"template_id": str(record.get("template_id", "")),
		"connection_ports": record.get("connection_ports", []),
		"camera_profile": record.get("camera_profile", {}),
		"door_endpoint_owners": record.get("door_endpoint_owners", {}),
		"door_opening_style": str(record.get("door_opening_style", room_door_opening_style)),
		"door_panel_visual_scene": room_door_panel_visual,
		"procedural_shell": bool(record.get("procedural_shell", false)),
		"art_layer_keep_structure": bool(record.get("art_layer_keep_structure", false)),
		"interactive_clutter": record.get("interactive_clutter", {}),
		"wall_contract": record.get("wall_contract", {}),
		"floor_geometry": record.get("floor_geometry", {}),
		"room_role": str(record.get("room_role", "")),
		"room_name_zh": str(record.get("room_name_zh", "")),
		"whitebox_furnishings": record.get("whitebox_furnishings", []),
	})
	if record.has("room_wall_height_m"):
		room.set_meta("room_wall_height_m", float(record["room_wall_height_m"]))
	if bool(record.get("whitebox_complete_shell", false)):
		room.set_meta("whitebox_complete_shell", true)
	room.position = record["position"]
	room.set_meta("template_rotation_deg", float(record.get("rotation_deg", 0.0)))
	room.set_meta("floor_number", int(record.get("floor_number", _floor_number_from_index(int(record.get("floor_index", 0))))))
	room.set_meta("boss_content_id", str(record.get("boss_content_id", "")))
	room.set_meta("arena_asset_id", str(record.get("arena_asset_id", "")))
	room.set_meta("arena_scene", str(record.get("arena_scene", "")))
	var floor_index := int(record.get("floor_index", 0))
	room.set_meta("block_id", _block_id_for_floor(floor_index))
	if not _arrival_layout_nodes.is_empty() and floor_index == Block00MasterOfficeLayout3D.FLOOR_INDEX:
		room.prepared_layout_nodes = _arrival_layout_nodes
	_room_block_for_floor(floor_index).add_child(room)
	room.name = str(record["id"])
	_rooms.append(room)
	_room_by_id[room.room_id] = room
	room.player_entered.connect(_on_room_trigger_entered)
	room.prop_searched.connect(_on_prop_searched)
	room.service_activated.connect(_on_service_activated)
	room.light_toggled.connect(_on_room_light_toggled)
	# 破碎掉币的路由与 Dungeon3D 房间创建处同款。远征房间走这条路径，
	# 漏这一行就等于「远征里砸罐子永远不掉币」，而且不打任何日志。
	if not room.clutter_broken.is_connected(_on_clutter_broken):
		room.clutter_broken.connect(_on_clutter_broken)
	# 宝箱开启的路由：**同一个坑，2026-11-05 实测又踩了一次**。
	# 远征房间由本函数创建（不走 Dungeon3D 的建房间循环），此处漏连的后果是
	# 「按 E 之后箱子抖动一下、然后什么都不发生」—— 信号发出去了，但
	# `chest_open_requested` 一个监听者都没有，`_on_chest_open_requested()` 从没被调用。
	# 而且不报任何错：箱子照常可交互、`perform_interaction()` 照常返回 true。
	# ⚠ 之前几轮宝箱验收全绿，是因为探针直接调 `tower._on_chest_open_requested()` ——
	# 绕过了信号，正好绕过了这条断链。`_egt_chest_probe` 现在有一条走
	# `perform_interaction()` 的真实链路断言盯着它。
	if not room.chest_open_requested.is_connected(_on_chest_open_requested):
		room.chest_open_requested.connect(_on_chest_open_requested)


func generate_through_floor_for_test(target_floor_number: int) -> bool:
	var target_index := 100 - target_floor_number
	for floor_index in range(2, target_index + 1):
		if not _commit_floor_bundle(floor_index, "verification"):
			return false
	return true


func _mark_room_cleared(room: DungeonRoom3D, spawn_key: bool) -> void:
	var sentinel := _platform_sentinel(room)
	if sentinel != null and sentinel.stage != PlatformSentinelEncounter3D.Stage.WON:
		return
	var was_cleared := room != null and room.cleared
	super(room, spawn_key)
	if room != null and room.room_type == "BOSS" and not was_cleared:
		if is_expedition():
			status_label.text = "Boss房已肃清 · 前往终点撤离点"
		else:
			_boss_descent_key_count += 1
			status_label.text = "Boss已击败 · 获得本段下行权限"


func _persist_runtime_boundary(reason: String) -> bool:
	if BaseManager == null:
		push_warning("[TowerDescent3D] Runtime boundary has no BaseManager: %s" % reason)
		return false
	var snapshot := build_runtime_save_snapshot()
	if snapshot.is_empty() or not BaseManager.set_active_run_checkpoint(snapshot, reason):
		push_warning("[TowerDescent3D] Runtime boundary save failed: %s" % reason)
		return false
	return true


func _segment_floor_indices_before(lower_floor_index: int) -> Array[int]:
	var first_floor := 2 if lower_floor_index == 6 else lower_floor_index - 5
	var indices: Array[int] = []
	for floor_index in range(first_floor, lower_floor_index):
		indices.append(floor_index)
	return indices


func _finalize_airlock_commit(lower_floor_index: int) -> bool:
	if _active_airlock_room_id.is_empty():
		return false
	# 双门隔离的锁门+卸载是一个不可逆边界。先在内存中构造「已提交」
	# 快照并落盘，然后才真正删除旧房间；崩溃在两步之间时，读档会消费
	# unloaded_segment_floor_indices 重放卸载，不会复活已丢失物资。
	var affected_edges: Array[String] = []
	var previous_open: Dictionary = {}
	var previous_arrival: Dictionary = {}
	for edge_value in _boss_descent_gate_edges.keys():
		var edge := str(edge_value)
		if int(_boss_descent_gate_edges[edge]) != lower_floor_index:
			continue
		affected_edges.append(edge)
		previous_open[edge] = bool(_open_edges.get(edge, false))
		previous_arrival[edge] = bool(_vertical_arrival_open.get(edge, false))
		_open_edges[edge] = false
		_vertical_arrival_open[edge] = false
	var old_unloaded := _unloaded_segment_floor_indices.duplicate()
	for floor_index in _segment_floor_indices_before(lower_floor_index):
		if floor_index not in _unloaded_segment_floor_indices:
			_unloaded_segment_floor_indices.append(floor_index)
	_unloaded_segment_floor_indices.sort()
	var saved := _persist_runtime_boundary("airlock_unload:%d" % lower_floor_index)
	_unloaded_segment_floor_indices.assign(old_unloaded)
	for edge in affected_edges:
		_open_edges[edge] = bool(previous_open.get(edge, false))
		_vertical_arrival_open[edge] = bool(previous_arrival.get(edge, false))
	if not saved:
		status_label.text = "隔离提交保存失败 · 旧段与前门均保留"
		return false
	for edge in affected_edges:
		_open_edges[edge] = false
		_vertical_arrival_open[edge] = false
		var ids := edge.split("|")
		for room_id_value in ids:
			var room := _room_by_id.get(str(room_id_value)) as DungeonRoom3D
			if room != null:
				_refresh_edge_visuals(room.room_id, _active_airlock_room_id, false)
	_unload_completed_segment(lower_floor_index)
	_active_airlock_room_id = ""
	status_label.text = "旧段已卸载 · 未拾取物永久丢失"
	return true


func commit_active_airlock_for_test(lower_floor_index: int) -> bool:
	return _finalize_airlock_commit(lower_floor_index)


func _unload_completed_segment(lower_floor_index: int) -> void:
	var first_floor := 2 if lower_floor_index == 6 else lower_floor_index - 5
	var removed_ids: Array[String] = []
	_last_unloaded_room_count = 0
	_last_destroyed_world_loot_count = 0
	for floor_index in range(first_floor, lower_floor_index):
		if floor_index not in _unloaded_segment_floor_indices:
			_unloaded_segment_floor_indices.append(floor_index)
		for room_id_value in (_floor_room_ids.get(floor_index, []) as Array).duplicate():
			var room_id := str(room_id_value)
			removed_ids.append(room_id)
			var room := _room_by_id.get(room_id) as DungeonRoom3D
			if room != null and is_instance_valid(room):
				if _extraction != null and is_instance_valid(_extraction) and room.is_ancestor_of(_extraction):
					_extraction = null
					_conditional_extractions.erase("BOSS_KILL")
				_last_destroyed_world_loot_count += _count_group_in_subtree(room, "ground_loot_3d")
				_rooms.erase(room)
				room.queue_free()
				_last_unloaded_room_count += 1
			_room_by_id.erase(room_id)
			_clear_room_runtime_caches(room_id)
		_floor_room_ids.erase(floor_index)
		var stage = _floor_stages.get(floor_index)
		if stage != null and is_instance_valid(stage):
			stage.queue_free()
		_floor_stages.erase(floor_index)
		if floor_index == Block00MasterOfficeLayout3D.FLOOR_INDEX:
			var route := _office_north_route()
			if route != null:
				route.set_route_active(false)
				_clear_office_route_rooms()
				_register_office_cloud_keepouts()
		var elevator := _elevator_facilities_by_floor.get(_floor_number_from_index(floor_index)) as BaseFacility3D
		if elevator != null and is_instance_valid(elevator):
			var bay := elevator.get_parent()
			if bay != null:
				bay.queue_free()
			_elevator_facilities_by_floor.erase(_floor_number_from_index(floor_index))
			_elevator_access_room_by_floor.erase(_floor_number_from_index(floor_index))
	for edge_value in _corridor_by_edge.keys().duplicate():
		var edge := str(edge_value)
		var connector := _corridor_by_edge.get(edge) as Node3D
		if connector == null:
			continue
		if (
			str(connector.get_meta("from_room_id", "")) in removed_ids
			or str(connector.get_meta("to_room_id", "")) in removed_ids
		):
			if GameplaySpatialRegistry3D != null:
				GameplaySpatialRegistry3D.unregister_node(connector)
			connector.queue_free()
			_corridor_by_edge.erase(edge)
			_open_edges.erase(edge)
			_vertical_arrival_open.erase(edge)
			_edge_kind_by_key.erase(edge)
			_edge_side_by_key.erase(edge)
			_edge_door_sides_by_key.erase(edge)
	for index in range(_declared_edges.size() - 1, -1, -1):
		var declaration := _declared_edges[index] as Dictionary
		if str(declaration.get("a", "")) in removed_ids or str(declaration.get("b", "")) in removed_ids:
			_declared_edges.remove_at(index)
	for index in range(_records.size() - 1, -1, -1):
		if str(_records[index].get("id", "")) in removed_ids:
			_records.remove_at(index)
	for room_id in removed_ids:
		_room_floor_index.erase(room_id)
		_room_neighbors.erase(room_id)
	for neighbors_value in _room_neighbors.values():
		for room_id in removed_ids:
			(neighbors_value as Array).erase(room_id)
	minimap.configure(_records, _open_edges)
	_unloaded_segment_floor_indices.sort()


func _clear_room_runtime_caches(room_id: String) -> void:
	_wave_schedule.forget(room_id)
	for cache in [
		_alive_by_room, _spawned_rooms, _spawned_key_rooms, _enemy_nodes_by_room,
		_room_wave_queues, _room_wave_numbers, _room_wave_totals,
		_resolved_event_rooms, _event_combat_rooms, _room_enemy_hp_multipliers,
		_room_enemy_damage_multipliers, _room_currency_multipliers,
	]:
		(cache as Dictionary).erase(room_id)
	_segment_runtime_state.erase(room_id)
	_room_graph_runtime.erase_stream_state(room_id)


func _count_group_in_subtree(root: Node, group_name: String) -> int:
	var count := 1 if root.is_in_group(group_name) else 0
	for child in root.get_children():
		count += _count_group_in_subtree(child, group_name)
	return count


func _install_facilities() -> void:
	var facility_floor := _room_by_id.get("facility") as DungeonRoom3D
	if facility_floor == null or not _facility_nodes.is_empty():
		return
	_facility_art_layout = get_node_or_null("Blocks/Base/Art") as Node3D
	if _facility_art_layout != null:
		# 美术布置层及其设施的position/rotation/scale是作者最终值。
		# reparent(false)会保留局部Transform；禁止再归零或按房间中心校正。
		_facility_art_layout.reparent(facility_floor, false)
	else:
		_facility_art_layout = BASE_FACILITY_ART_LAYOUT_SCENE.instantiate() as Node3D
	if _facility_art_layout == null:
		push_error("基地美术布置层实例化失败")
		return
	_facility_art_layout.name = "Art"
	if _facility_art_layout.get_parent() == null:
		facility_floor.add_child(_facility_art_layout)
	_facility_art_layout.visible = true
	facility_floor.bind_base_power_presentation()
	var editor_guide := _facility_art_layout.get_node_or_null("编辑器参考_运行时自动隐藏") as Node3D
	if editor_guide != null:
		editor_guide.visible = false
	_collect_facility_art_nodes(_facility_art_layout, facility_floor.global_position)
	for value in _facility_art_layout.find_children("*", "CollisionShape3D", true, false):
		var shape := value as CollisionShape3D
		if shape.shape is BoxShape3D and bool(shape.get_parent().get_meta("base99_walkable_collision", false)):
			_stair_camera_guard_shapes.append(shape)
	_install_base_rooftop_transit_door(facility_floor)
	if _facility_nodes.size() != 8:
		push_error("基地美术布置层应包含8个交互设施，当前为%d个" % _facility_nodes.size())


## 99F 基地常驻 NPC（`BASE-NPC`，见 `docs/v0.1/20_技术施工_基地NPC.md`）。
##
## 装在哪里：挂在 `_facility_art_layout`（`Art` 布置层）下，与 8 个设施同一个父级 ——
## 房间流送/隐藏时它跟着一起走。**不装进 `BaseWorld3D.tscn`**：那个场景是
## "基地与荒野"旧兼容场景，不是 99F 室内基地（2026-11-02 第一版就装错了）。
##
## 日常路线从布置层上的起点与终点生成，共用起点换路；迎宾用独立锚点。
## 日常锚点缺失时只警告、不装 —— 宁可没有 NPC，也不要让它站到墙里。
func _install_base_npc() -> void:
	if _base_npc != null:
		return
	# 远征关卡没有 99F 基地，跳过。
	if _room_by_id.get("facility") == null:
		return
	if _facility_art_layout == null:
		push_warning("[TowerDescent3D] 基地布置层未就绪，NPC 未装配。")
		return
	var anchor_root := _facility_art_layout.get_node_or_null("玩法锚点_只移动不删除") as Node3D
	if anchor_root == null:
		push_warning("[TowerDescent3D] 布置层缺少锚点容器，NPC 未装配。")
		return
	var start_anchor := anchor_root.get_node_or_null(BASE_NPC_ANCHOR_START) as Node3D
	var end_anchor := anchor_root.get_node_or_null(BASE_NPC_ANCHOR_END) as Node3D
	if start_anchor == null or end_anchor == null:
		push_warning("[TowerDescent3D] 布置层缺少 NPC 巡逻锚点，NPC 未装配。")
		return
	var npc := BASE_NPC_SCENE.instantiate() as NpcCharacter3D
	if npc == null:
		push_error("[TowerDescent3D] NPC 场景实例化失败")
		return
	npc.name = "BaseNpc99F"
	npc.npc_id = BASE_NPC_ID
	_facility_art_layout.add_child(npc)
	# 世界坐标交给 NPC 自己缓存：房间本身有位置/旋转，这里把锚点的世界点直接给它，
	# 避免"房间旋转算两遍"。
	npc.set_patrol_world([start_anchor.global_position, end_anchor.global_position])
	npc.set_ambient_routes(_build_base_npc_routes(start_anchor.global_position, end_anchor.global_position))
	# 迎宾站位：锚点缺失时退回巡逻起点（NPC 仍会站定并招呼，只是位置不在归航点旁）。
	var standby_anchor := anchor_root.get_node_or_null(BASE_NPC_ANCHOR_STANDBY) as Node3D
	if standby_anchor == null:
		push_warning(
			"[TowerDescent3D] 布置层缺少迎宾锚点『%s』，NPC 将退到巡逻起点站定。"
				% BASE_NPC_ANCHOR_STANDBY
		)
		npc.set_standby_world(start_anchor.global_position, FACILITY_LOGOUT_SPAWN)
	else:
		npc.set_standby_world(standby_anchor.global_position, FACILITY_LOGOUT_SPAWN)
	_base_npc = npc


## 日常路线只描在原巡逻线两侧。锚点决定布局，NPC 不读取基地或场景节点。
func _build_base_npc_routes(start: Vector3, end: Vector3) -> Array[Dictionary]:
	var axis := end - start
	if absf(axis.y) > 0.08 or axis.length() < 1.5:
		return []
	var side := Vector3(-axis.z, 0.0, axis.x).normalized()
	return [
		{"id": "listen_walk", "points": [start, end], "stop_index": 1,
			"behavior": "listen", "speed": 1.05, "dwell": 2.4},
		{"id": "inspect_loop", "points": [start, start.lerp(end, 0.45) + side * 0.65,
			end, start.lerp(end, 0.55) - side * 0.65], "stop_index": 2,
			"behavior": "inspect", "speed": 0.95, "dwell": 3.0},
		{"id": "stretch_stop", "points": [start, start.lerp(end, 0.55) - side * 0.60],
			"stop_index": 1, "behavior": "stretch", "speed": 0.85, "dwell": 2.6},
	]


## 基地层的**只读** NPC 投影。巡逻/对话状态归 `NpcCharacter3D` 自己持有，
## 基地只做"数一下、拿个快照" —— 与设施同样的单向投影，不复制第二份状态。
func get_npc_count() -> int:
	var count := 0
	for value in get_tree().get_nodes_in_group(NpcCharacter3D.INTERACTION_GROUP):
		var npc := value as NpcCharacter3D
		if npc != null and is_ancestor_of(npc):
			count += 1
	return count


func get_npc_snapshots() -> Array[Dictionary]:
	var snapshots: Array[Dictionary] = []
	for value in get_tree().get_nodes_in_group(NpcCharacter3D.INTERACTION_GROUP):
		var npc := value as NpcCharacter3D
		if npc != null and is_ancestor_of(npc):
			snapshots.append(npc.get_snapshot())
	return snapshots


func find_npc(npc_id: String) -> NpcCharacter3D:
	for value in get_tree().get_nodes_in_group(NpcCharacter3D.INTERACTION_GROUP):
		var npc := value as NpcCharacter3D
		if npc != null and is_ancestor_of(npc) and npc.npc_id == npc_id:
			return npc
	return null


# —— 战败归航救援（2026-11-08 业主设计，见 20 号文档 §14）——

## 归航点世界坐标（99F 基地）。救援演出按它算站位：
## 「玩家在哪醒来，绿苔就站哪边」，两处必须是同一个点。
func get_facility_spawn_point() -> Vector3:
	return FACILITY_LOGOUT_SPAWN


## 装配救援演出。**判定不在这里**：要不要演、演什么全在 `Base99Rescue3D` 里，
## 这里只负责把房间/玩家/NPC 三个引用交出去，并让它在装配完成后开始。
func _install_base_rescue() -> void:
	if is_expedition():
		return
	if _base_rescue != null:
		return
	var room := _room_by_id.get("facility") as DungeonRoom3D
	if room == null or player == null:
		return
	_base_rescue = BASE_RESCUE_SCRIPT.new() as Base99Rescue3D
	if _base_rescue == null:
		push_error("[TowerDescent3D] 救援演出脚本实例化失败")
		return
	_base_rescue.name = "Base99Rescue"
	add_child(_base_rescue)
	_base_rescue.setup(self, room, player, _base_npc)
	# 延到下一帧：`_ready()` 末尾还有楼层可见性/物理归属/播报要跑，
	# 立刻锁人可能与它们抢玩家位置。
	call_deferred("_start_base_rescue")


func _start_base_rescue() -> void:
	if _base_rescue != null and is_instance_valid(_base_rescue):
		_base_rescue.begin()


## 只读投影：验收与调试要拿阶段、箱子引用、是否还锁着人。
func find_base_rescue() -> Base99Rescue3D:
	if _base_rescue != null and is_instance_valid(_base_rescue):
		return _base_rescue
	return null


func _install_base_rooftop_transit_door(facility_floor: DungeonRoom3D) -> void:
	if facility_floor == null or _base_rooftop_transit_door != null:
		return
	# 东侧上层门墙的洞口是新外梯唯一的100F接口。门扇、碰撞与提示继续
	# 使用既有RoomDoor3D，而不是把玩法逻辑烘进上层围护GLB。
	var door := ROOM_DOOR_SCENE.instantiate() as RoomDoor3D
	if door == null:
		push_error("基地天台门的通用RoomDoor3D Prefab实例化失败")
		return
	door.name = "BaseRooftopTransitDoor"
	door.configure(
		"east_rooftop",
		"start",
		Color(0.42, 0.88, 1.0),
		BASE99_DOOR_LIFT_PREFAB
	)
	door.name = "BaseRooftopTransitDoor"
	door.set_access_policy({
		"requires_clear": false,
		"requires_key": false,
		"triggers_fate": false,
	})
	# 门跨越100F/99F两套流送范围，必须独立常驻；否则玩家从100F靠近时
	# 99F父房间尚未激活，门板可见但StaticBody碰撞不会进入物理空间。
	door.process_mode = Node.PROCESS_MODE_ALWAYS
	# 与ENV-BASE100-UPPER-SHELL-30X30-H12的东侧门洞严格同位：本地
	# (15, 12, -7.5)，底边处于100F门槛。RoomDoor3D的朝向沿X轴。
	door.position = Vector3(15.0, FLOOR_HEIGHT, -7.5)
	door.rotation.y = PI * 0.5
	door.set_meta("asset_id", "ENV-BASE99-DOOR-LIFT-22X25")
	door.set_meta("door_role", "base_rooftop_transit")
	door.set_meta("edge_key", _edge_key("start", "facility"))
	door.set_meta("shadow_policy", "cast_and_receive")
	_facility_art_layout.add_child(door)
	_base_rooftop_transit_door = door


func _collect_facility_art_nodes(root: Node, room_center: Vector3) -> void:
	for child in root.get_children():
		if child is BaseFacility3D:
			var facility := child as BaseFacility3D
			_configure_persistent_base_facility(facility)
			facility.configure_front_interaction_toward(room_center)
			if not facility.activated.is_connected(_on_facility_activated):
				facility.activated.connect(_on_facility_activated)
			_facility_nodes.append(facility)
		elif child is Node3D and str(child.get_meta("placement_role", "")) == "基地墙边装饰":
			_facility_decor_nodes.append(child as Node3D)
		_collect_facility_art_nodes(child, room_center)


func _configure_persistent_base_facility(facility: BaseFacility3D) -> void:
	if facility == null:
		return
	# 99层只有固定数量的常驻基地设施。它们的模型由可见性系统处理，实体
	# 碰撞与交互Area不再跟随房间/楼层整批启停；是否能使用只由各设施
	# 自己的Area进入、E键和功能脚本决定。
	facility.process_mode = Node.PROCESS_MODE_ALWAYS
	facility.monitoring = true
	facility.monitorable = true
	facility.set_meta("runtime_activation_policy", "always_present_distance_interaction")
	for body_value in facility.find_children("*", "StaticBody3D", true, false):
		var body := body_value as StaticBody3D
		if body == null:
			continue
		body.process_mode = Node.PROCESS_MODE_ALWAYS
		body.set_meta("persistent_base_facility_collision", true)


func _install_elevator_facility() -> void:
	var facility_floor := _room_by_id.get("facility") as DungeonRoom3D
	if facility_floor == null or not _elevator_facilities_by_floor.is_empty():
		return
	# 99F 基地电梯默认隐藏：不要在基地场景里创建该电梯节点，
	# 改设塔楼入口走楼梯/其他入口；以后要带回基地只需将下面这段
	# base_elevator_enabled 检查改为 true 即可恢复。
	var base_elevator_enabled := false
	if base_elevator_enabled:
		# 电梯全部挂在塔楼的独立设施层级下；视觉贴墙，但不再是房间内容节点。
		var elevator_position := facility_floor.position + Vector3(9.0, 0.0, 11.6)
		var elevator_rotation := PI
		if _facility_art_layout != null:
			var elevator_anchor := _facility_art_layout.get_node_or_null("玩法锚点_只移动不删除/99层电梯锚点") as Marker3D
			if elevator_anchor != null:
				elevator_position = elevator_anchor.global_position
				elevator_rotation = elevator_anchor.global_rotation.y
		_elevator_facility = _create_level_elevator(
			99,
			"facility",
			elevator_position,
			elevator_rotation
		)
	for floor_index in range(2, COMBAT_FLOOR_COUNT + 2):
		var floor_number := _floor_number_from_index(floor_index)
		var access_room_id := ""
		for room_id_value in _floor_room_ids.get(floor_index, []):
			var candidate_id := str(room_id_value)
			if (
				str(_find_record(candidate_id).get("tower_role", ""))
				== "elevator_access"
			):
				access_room_id = candidate_id
				break
		if access_room_id.is_empty():
			continue
		var access_room := _room_by_id.get(access_room_id) as DungeonRoom3D
		if access_room == null:
			continue
		var pose := _elevator_wall_pose(access_room)
		_create_level_elevator(
			floor_number,
			access_room_id,
			pose["position"] as Vector3,
			float(pose["rotation_y"])
		)


func _create_level_elevator(
	floor_number: int,
	access_room_id: String,
	world_position: Vector3,
	rotation_y: float
) -> BaseFacility3D:
	var bay := Node3D.new()
	bay.name = "StandaloneElevatorBay_%dF" % floor_number
	bay.position = world_position
	bay.rotation.y = rotation_y
	bay.set_meta("standalone_facility", true)
	bay.set_meta("floor_number", floor_number)
	bay.set_meta("access_room_id", access_room_id)
	_room_block_for_floor(100 - floor_number).add_child(bay)
	bay.name = "Elevator_%dF" % floor_number

	var pad_material := StandardMaterial3D.new()
	pad_material.albedo_color = Color(0.035, 0.12, 0.15)
	pad_material.metallic = 0.72
	pad_material.roughness = 0.30
	pad_material.emission_enabled = true
	pad_material.emission = Color(0.02, 0.45, 0.52)
	pad_material.emission_energy_multiplier = 0.72
	var pad_mesh := BoxMesh.new()
	pad_mesh.size = Vector3(5.0, 0.08, 4.8)
	pad_mesh.material = pad_material
	var pad := MeshInstance3D.new()
	pad.name = "ElevatorBayFloor"
	pad.position = Vector3(0.0, 0.045, 0.0)
	pad.mesh = pad_mesh
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	bay.add_child(pad)

	var facility := FACILITY_SCENE.instantiate() as BaseFacility3D
	facility.name = "TowerElevatorConsole_%dF" % floor_number
	facility.display_name = "%d层塔楼电梯" % floor_number
	facility.description = "独立墙边设施 · 点亮本层后可往返已解锁楼层"
	facility.facility_color = Color(0.22, 0.82, 0.88)
	facility.activation_type = BaseFacility3D.ActivationType.SHOW_INFO
	# 99F基地严格只保留房间中央一盏玩法顶灯；电梯仍用自发光材质表达状态。
	if access_room_id == "facility":
		facility.beacon_light_enabled = false
	facility.set_meta("tower_elevator_floor", floor_number)
	facility.set_meta("access_room_id", access_room_id)
	facility.set_meta("placement", "standalone_wall_edge")
	bay.add_child(facility)
	facility.activated.connect(_on_facility_activated)
	_elevator_facilities_by_floor[floor_number] = facility
	_elevator_access_room_by_floor[floor_number] = access_room_id
	return facility


func _elevator_wall_pose(room: DungeonRoom3D) -> Dictionary:
	var dimensions := room.get_dimensions()
	var planar_from_core := Vector2(
		room.position.x - TOWER_GEOMETRY.CORE_CENTER_XZ.x,
		room.position.z - TOWER_GEOMETRY.CORE_CENTER_XZ.y
	)
	var local_offset := Vector3.ZERO
	var rotation_y := 0.0
	if absf(planar_from_core.x) > absf(planar_from_core.y):
		var side_sign := signf(planar_from_core.x)
		local_offset.x = side_sign * (dimensions.x * 0.5 - 3.2)
		rotation_y = PI * 0.5 * side_sign
	else:
		var side_sign := signf(planar_from_core.y)
		local_offset.z = side_sign * (dimensions.y * 0.5 - 3.2)
		rotation_y = PI if side_sign > 0.0 else 0.0
	return {
		"position": room.position + local_offset,
		"rotation_y": rotation_y,
	}


func _on_facility_activated(facility: BaseFacility3D) -> void:
	if _active_facility_menu != null and is_instance_valid(_active_facility_menu):
		return
	if facility.has_meta("tower_elevator_floor"):
		var elevator_floor := int(
			facility.get_meta("tower_elevator_floor", 99)
		)
		_unlocked_elevator_floors[elevator_floor] = true
		status_label.text = "%d层独立电梯已点亮" % elevator_floor
		_refresh_tower_hud()
		_open_elevator_panel()
		return
	status_label.text = "%s：%s" % [facility.display_name, facility.description]
	if facility.activation_type == BaseFacility3D.ActivationType.OPEN_MENU:
		_open_facility_menu(facility.menu_scene_path, facility)


func _open_facility_menu(scene_path: String, facility: BaseFacility3D = null) -> void:
	# Revalidate the domain permission at the host boundary, not just on the nearby prompt.
	if is_instance_valid(facility):
		var snapshot := BaseManager.get_facility_snapshot(facility.facility_id)
		if not bool(snapshot.get("available", false)):
			status_label.text = str(snapshot.get("availability_reason", "设施不可用"))
			return
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path, "PackedScene"):
		status_label.text = "该设施尚未接入功能。"
		return
	var menu_scene := load(scene_path) as PackedScene
	var menu := menu_scene.instantiate() as CanvasLayer
	if menu == null:
		status_label.text = "设施功能加载失败。"
		return
	if menu is BaseMenu:
		menu.overlay_mode = true
	if menu.has_method("set_inventory_module"):
		menu.call("set_inventory_module", get_inventory_module())
	if menu.has_method("set_player"):
		menu.call("set_player", player)
	if menu.has_method("set_facility"):
		menu.call("set_facility", facility)
	_active_facility_menu = menu
	add_child(menu)
	menu.tree_exited.connect(_on_active_facility_menu_closed)
	_sync_player_input_lock()


func _on_active_facility_menu_closed() -> void:
	_active_facility_menu = null
	_sync_player_input_lock()
	# 基地商店/改造台/工坊都在菜单里扣基地金币。关菜单后补一次读数刷新，
	# 否则左上「金币：◈ N」会停在下潜前的旧值（`RUN-BANK` 期间尤其刺眼：
	# 刚看完入账滚动，买完东西数字却不动）。
	# 场景卸载时菜单可能先于玩家释放，必须挡一道 `is_instance_valid`。
	if is_inside_tree() and player != null and is_instance_valid(player):
		_refresh_tower_hud()


func _install_atmosphere() -> void:
	if _atmosphere != null:
		return
	_atmosphere = ATMOSPHERE_SCRIPT.new()
	_atmosphere.name = "TowerAtmosphere3D"
	# 远景楼只使用用户手工布局，禁止旧环带叠加或在布局为空时自动兜底。
	_atmosphere.set("legacy_city_silhouette_enabled", false)
	# 远征关卡是单层独立行动，不播全局背景音乐：本关 floor_index 恒为 0，
	# 楼层口径会把它当成楼顶而误播 rooftop_relax。开关必须写在 add_child 之前——
	# add_child 会立刻触发 atmosphere._ready()、进而走一次 set_floor_number(100)，
	# 晚一步就漏掉第一次判定、残留上一场景的曲目。
	_atmosphere.set("background_music_enabled", not is_expedition())
	_atmosphere.call("configure", world_environment.environment, key_light)
	_atmosphere.call("set_fog_profile_override", atmosphere_fog_density_override, atmosphere_volumetric_fog_density_override)
	add_child(_atmosphere)
	_atmosphere.call("set_floor_number", _current_floor_number())
	# 远征02 旅馆旧版的远景压暗已随旧资产清理；新关是否启用由新关数据/场景决定。


## 2026-11-18 主人要求：撤掉左侧整块引导卡（楼层号 / 目标文案 / 按键提示），
## 只留金币读数，并把它挪到电池（`FlashlightBatteryPanel`）正下方。
##
## 位置由容器负责：`_hud_stat_column` 里依次是血条 → 电芯 → 本行，帧内自动堆叠，
## 不再有独立的 `TowerCurrentInfoHUD` 绝对锚框。楼层号信息没有丢失 ——
## 右上 `_hud_floor_label`（`高塔外层 · 99F`）仍然是楼层读数的唯一出口。
func _install_tower_hud() -> void:
	if _tower_base_currency_label != null:
		return
	if _hud_stat_column == null:
		# 防御：唯一调用点（`_ready` 第 1219 行）晚于基类 `_install_holographic_hud_style()`，
		# 正常运行到不了这里。宁可本帧不装，也不建一个无父节点的孤儿 Label。
		return
	_tower_base_currency_label = CoinBankLabel.new()
	_tower_base_currency_label.roll_finished.connect(_show_bank_balance)
	_tower_base_currency_label.name = "TowerBaseCurrencyHUD"
	UIStyleFactory.apply_prism_label(_tower_base_currency_label, "warn", 2, 13)
	_hud_stat_column.add_child(_tower_base_currency_label)
	# 口径与 `Dungeon3D._outline_labels` 对齐（纯黑 0.85 / 5px）：
	# 楼顶白墙 + 云海天空上，4px 会明显发虚。
	_tower_base_currency_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_tower_base_currency_label.add_theme_constant_override("outline_size", 5)


func _install_world_time_hud() -> void:
	if _world_time_label != null:
		return
	var parent_control := _reference_hud_root if _reference_hud_root != null else $HUD
	var panel := _make_bare_hud_panel()
	panel.name = "WorldDateTimeHUD"
	# 2026-10-17 主人要求：时间读数撤掉背框，只留文字。内边距原样保留，读数不会贴边；
	# 该 Label 自带 4px 描边，落在实景上仍可读。
	var clock_style := _make_bare_hud_style()
	# 左缘内边距归零：这块现在与左上血条块**同一条左缘**（30 设计 px）对齐，
	# 再留 10 px 会视觉上比血条"缩进去一截"。
	clock_style.content_margin_left = 0.0
	clock_style.content_margin_right = 0.0
	clock_style.content_margin_top = 2.0
	clock_style.content_margin_bottom = 2.0
	panel.add_theme_stylebox_override("panel", clock_style)
	# —— 2026-12-02 主人要求②③：世界时间整块从**右上**挪到**左上**（原「塔楼种子」的位置）。
	# 右上从此只剩小地图：此前这块读数被小地图矩形压住半行，「地点 + 时间」还与顶部中央的
	# 房间标签重复。左上落点紧贴血条块下缘（块 20..150），左缘与血条同一条线。
	_anchor_control(panel, 0.0, 0.0, 0.0, 0.0, 30, 154, 330, 180)
	parent_control.add_child(panel)
	# 日期年月日 + 时分都在 `WorldTimeDomain.get_time_snapshot()["display_text"]` 里
	# （格式 `%04d-%02d-%02d  %02d:%02d`）—— 这里绝不二次拼装：
	# 要改"年月日"口径只改那一处，否则两处格式必然漂移。
	_world_time_label = _make_hud_label(
		"2075-01-01  09:00", 15, Color(0.86, 0.96, 1.0)
	)
	_world_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_world_time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(_world_time_label)
	# 加字距 —— 参考图里时间这类读数也是"宽字距技术排印"
	UIStyleFactory.apply_prism_label(_world_time_label, "value", 2, 15)
	_world_time_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_world_time_label.add_theme_constant_override("outline_size", 5)
	if (
		GameTimeManager != null
		and not GameTimeManager.minute_changed.is_connected(_on_world_time_minute_changed)
	):
		GameTimeManager.minute_changed.connect(_on_world_time_minute_changed)
	_refresh_world_time_hud()



func _on_world_time_minute_changed(snapshot: Dictionary) -> void:
	_refresh_world_time_hud(snapshot)


func _refresh_world_time_hud(snapshot: Dictionary = {}) -> void:
	if _world_time_label == null:
		return
	var current := snapshot
	if current.is_empty() and GameTimeManager != null:
		current = GameTimeManager.get_time_snapshot()
	_world_time_label.text = str(current.get("display_text", "2075-01-01  09:00"))
	_world_time_label.tooltip_text = "20个现实分钟推进一个游戏日"


func _install_main_entry_screen() -> void:
	# 启动页跟随本次进程入口：远征上线续档也显示；基地出发、死亡、撤离与局内重入不显示。
	if not _entry_context_requests_main_entry():
		return
	if test_mode or DisplayServer.get_name() == "headless" or _main_entry_screen != null:
		return
	# 2026-12-07 开场重制：全新存档**不再装全屏开场影片**，也不进主页菜单 ——
	# 影片改在 P1（`nar_main_000_mask_wake`）里映射到主角的面罩屏幕上播放
	# （`MainStoryPrologue3D.set_mask_movie`）。全屏层再播一遍等于让玩家连看两次同一部片。
	# 已有存档照旧进主页菜单（`_main_entry_overlay_scene()` 走 MAIN_ENTRY 分支）。
	#
	# ⚠️ 这里必须读 `new_game_opening_run` 这个**已经落定的结果**，
	# 不能重新调 `_should_open_new_game_in_master_office()`：本函数在 `_ready()` 末尾
	# （约 1543 行）执行，而玩家落位（约 1490 行）已经把玩家放进 `facility` 房、
	# 顺带 `mark_tutorial_completed()` ⇒ 此刻再问「是不是新档」会得到 false，
	# 于是菜单被装上、盖在已经坐在二楼的角色身上。实测（2026-12-07 真机复现）：
	# 复位存档 → 进游戏 ⇒ 屏幕上同时有「开始游戏」按钮和已落座的角色。
	if is_new_game_opening_run():
		return
	if _should_open_new_game_in_master_office():
		return
	# 全新存档播开场影片（播完直接落 98F 主人办公室，不进主页菜单）；
	# 已有存档照旧进主页菜单。二者互斥，共用同一个 `_main_entry_screen` 槽位。
	# ⚠️ headless/test_mode 的早退在上一行 —— 判据函数刻意保持纯逻辑，
	# 好让 headless 验收能直接调它验分流，不必真放视频
	# （实测 headless 下 `load()` 一个 .ogv 会让整个进程挂死）。
	var scene := _main_entry_overlay_scene()
	_main_entry_screen = scene.instantiate() as CanvasLayer
	if _main_entry_screen == null:
		push_error("主页面实例化失败")
		return
	if _main_entry_screen.has_method("prepare_gameplay_hud"):
		_main_entry_screen.call("prepare_gameplay_hud", $HUD)
	add_child(_main_entry_screen)


## 本次入口该装哪个覆盖层。抽成独立查询，让验收能在 headless 下比对分流结果，
## 而不必真的实例化视频层（headless 一碰 .ogv 解码就挂死）。
func _main_entry_overlay_scene() -> PackedScene:
	return OPENING_MOVIE_SCREEN_SCENE if _should_play_opening_movie() else MAIN_ENTRY_SCREEN_SCENE


## 本次入口是否走「新档开场影片」而不是主页菜单。
##
## 判据刻意复用 `_should_open_new_game_in_master_office()`：它同时定义了
## 「新游戏 98F 办公室开局」，而影片正是要无缝接进那个开局 —— 两件事必须是
## 同一个判据。若另立一套，就会出现「播了影片却落 99F 基地」这种只在真机复现的错位。
##
## 复用还自带三道否决：`is_expedition()`（远征没有 98F 办公室）、
## `SPAWN_BASE_99F`（死亡返城/撤离返航显式落 99F）、`_returning_to_tower03`。
## 另外「有 runtime 快照」也必然否决 —— 这与 `REASON_RUNTIME_RESTORE` 入口互斥，
## 所以续档重进永远只走主页菜单，不会重播开场影片。
func _should_play_opening_movie() -> bool:
	# 2026-12-07 起恒为 false：新档的影片改在面罩上播（见 `_install_main_entry_screen`
	# 顶部那段说明）。方法保留是为了 `is_opening_movie_active()` 与历史验收仍能问这句，
	# 答案是「本次不放开场全屏影片」—— 这是设计结论，不是兜底。
	return false


## 本次是否真的在放开场影片（而非主页菜单）。约定：没装覆盖层时恒为 false。
func is_opening_movie_active() -> bool:
	return _main_entry_screen is OpeningMovieScreen3D


## Dungeon3D 的统一输入锁裁决查询。主页面/开场影片展示期间，真实玩家的
## 移动、瞄准、开火等全部输入必须保持锁定；过渡完成后由覆盖层关闭并自动解除。
func is_main_entry_input_locked() -> bool:
	return _startup_gate_held or (
		_main_entry_screen != null
		and is_instance_valid(_main_entry_screen)
		and _main_entry_screen.has_method("is_camera_override_active")
		and bool(_main_entry_screen.call("is_camera_override_active"))
	)


func _cursor_context() -> UiCursorMode.Presentation:
	var presentation := super()
	if presentation == UiCursorMode.Presentation.AIM and not _main_story_gameplay_started:
		return UiCursorMode.Presentation.HIDDEN
	return presentation


func _entry_context_requests_main_entry() -> bool:
	return (
		str(_entry_context.get("kind", "")) == GameEntryFlow.KIND_MAIN_ENTRY
		and bool(_entry_context.get("show_main_entry", false))
	)


## 把 gameplay_started 排到「开场页真的把相机与输入交回来」之后。
## ⛔ 不能就在 _ready 里直接发：那一刻开场页的 present() 可能还没跑
## （它自己 call_deferred），剧情会抢在开场页前面拿到输入锁，随后被开场页
## 的 _finish_transition() 还原成"可操控"。
func _defer_gameplay_started() -> void:
	if _main_entry_screen != null and is_instance_valid(_main_entry_screen):
		if (
			_main_entry_screen.has_signal("transition_finished")
			and not _main_entry_screen.is_connected(
				"transition_finished", _on_entry_transition_finished
			)
		):
			_main_entry_screen.connect("transition_finished", _on_entry_transition_finished)
		return
	# 启动页还在盖着：等它撤页时通过 `release_gameplay_after_startup_screen()` 放行。
	# 这一步把「主场景首帧的着色器编译」藏在标题动画后面，玩家不会看到黑屏等待；
	# 但**必须先扣住玩法**，否则 P1 在 logo 底下就开播了，撤页时 CG 已经播过一秒。
	if _startup_gate_held:
		return
	# test_mode / headless / 非冷启动：没有开场页，玩法从本帧末起就正式开始。
	call_deferred("_emit_gameplay_started")


## 启动页在覆盖首帧编译期间扣住玩法开始。由 `StartupLoadingScreen` 显式调用。
##
## 为什么需要这条契约：`add_child(主场景)` 之后主场景会立刻 `_ready`，
## 而 `gameplay_started` 是 `call_deferred` —— 它会在**首帧渲染那一帧的末尾**发出。
## 首帧正是一次几百毫秒到数秒的着色器编译，于是 P1 会在加载页还盖着的时候起播，
## 等加载页淡出，CG 已经过去一段了。扣住它，撤页后才从 0 秒开始。
func hold_gameplay_for_startup_screen(screen: Node) -> void:
	_startup_gate_held = true
	# No wall-clock watchdog may start P1 under a valid loading overlay.
	screen.tree_exiting.connect(release_gameplay_after_startup_screen, CONNECT_ONE_SHOT)


func is_startup_gameplay_held() -> bool:
	return _startup_gate_held


func is_startup_world_ready() -> bool:
	return _startup_world_ready


## 启动页撤页时放行。重复调用安全（已经发过就只清标志）。
func release_gameplay_after_startup_screen() -> void:
	if not _startup_gate_held:
		return
	_startup_gate_held = false
	if not is_inside_tree() or not _startup_world_ready or _main_story_gameplay_started:
		return
	# ⚠ 旧档会装开场页（主页菜单 / 全屏影片），它的 `transition_finished` 才是
	# 正确的开播时机 —— 那条路径由 `_defer_gameplay_started()` 连好的信号负责。
	# 这里抢先 `_emit_gameplay_started()` 会让剧情在开场页还没交回相机与输入时
	# 就拿到输入锁，随后被开场页的收尾还原成"可操控"（见该函数的注释）。
	if _main_entry_screen != null and is_instance_valid(_main_entry_screen):
		return
	_emit_gameplay_started()


func _on_entry_transition_finished() -> void:
	_apply_expedition_entry_flashlight()
	_emit_gameplay_started()


func _emit_gameplay_started() -> void:
	if _main_story_gameplay_started:
		return
	if is_instance_valid(_main_story_controller):
		_main_story_controller.arm_opening_veil_guard()
	_main_story_gameplay_started = true
	_sync_main_story_processing()
	gameplay_started.emit(str(_current_room_id))
	if not is_expedition() and is_inside_tree():
		_prefetch_arrival_facilities()


## 读取页交接完成并且 IrisTransition 已经打开后，由 ExpeditionLoadingScreen 调用。
## 这条边界必须独立于 gameplay_started：后者可能在目标树被禁用前就已排队。
func prepare_expedition_entry_ceremony() -> void:
	if not _is_valid_expedition_entry_ceremony():
		return
	var narrative_id := _expedition_entry_narrative_id()
	if NarrativeDirector.is_playing():
		return
	# 入场近景是"从角色背后拍过去"的，所以角色的朝向决定了画面里能看见什么。
	# 必须在 prepare 之前把角色转向主路第一间房的门 —— 否则出生时的 aim_yaw=0（世界−Z）
	# 会让近景正对入口/出口侧，玩家先看到的是"回去的路"。
	_face_player_toward_forward_door()
	# 读取页会冻结普通镜头更新；首个玩法机位可能仍是出生房生效前算的。
	if player != null and player.camera != null:
		var position := player.camera.global_position
		if not constrain_expedition_entry_camera_position(position).is_equal_approx(position):
			_apply_indoor_camera_pose()
	_expedition_entry_ceremony_prepared = NarrativeDirector.prepare_expedition_entry(narrative_id)
	_expedition_entry_ceremony_notified = false


## 只改朝向，不碰位置与输入：输入锁由叙事适配器统一持有。
## 算不出目标点（房间未建/无下一间）就保持原朝向 —— 宁可朝向不变，也不要用随机方位。
func _face_player_toward_forward_door() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var from_room_id := str(_current_room_id)
	if from_room_id.is_empty():
		from_room_id = "start"
	var point: Variant = forward_door_point_from(from_room_id)
	if point == null:
		return false
	var delta := (point as Vector3) - player.global_position
	delta.y = 0.0
	if delta.length_squared() <= 0.0001:
		return false
	# 与 Player3D 同一口径（aim_yaw = atan2(-dir.x, -dir.z)），别另造一套角度约定。
	# 只写 aim_yaw：avatar 的 visual_root 每帧朝它插值（PlayerAvatar3D），
	# 这里再手动转一次会和插值打架，还会把换装根节点的旋转语义搅乱。
	player.aim_yaw = atan2(-delta.x, -delta.z)
	return true


func notify_expedition_entry_ceremony_ready() -> void:
	if _expedition_entry_ceremony_notified or not _expedition_entry_ceremony_prepared or not _is_valid_expedition_entry_ceremony():
		return
	_expedition_entry_ceremony_notified = true
	# 两套演出按本局稳定 seed 轮换：同一局读档不会因为重载随机换片。
	if posmod(run_seed, 2) == 0:
		expedition_entry_ceremony_scan_ready.emit("start")
	else:
		expedition_entry_ceremony_materialize_ready.emit("start")


func _is_valid_expedition_entry_ceremony() -> bool:
	if not is_expedition() or not is_inside_tree() or _runtime_restore_snapshot.size() > 0:
		return false
	if str(_current_room_id) != "start" or _entry_context.is_empty():
		return false
	if str(_entry_context.get("reason", "")) != GameEntryFlow.REASON_MISSION_OPERATIONS_TELEPORT:
		return false
	return _expedition_entry_source == ExpeditionEntryContext.BASE


func _expedition_entry_narrative_id() -> String:
	return (
		"nar_expedition_entry_hologram_scan"
		if posmod(run_seed, 2) == 0
		else "nar_expedition_entry_hologram_materialize"
	)


func _maybe_sweep_run_coins_into_base() -> void:
	if _completed or is_expedition() or GameManager.currency <= 0 or not is_player_inside_facility():
		return
	if not BaseManager.has_runtime_checkpoint_provider(self) or Time.get_ticks_msec() < _coin_sweep_retry_after_ms:
		return
	var coins := GameManager.currency
	if not BaseManager.sweep_run_coins_into_bank(coins).get("success", false):
		_coin_sweep_retry_after_ms = Time.get_ticks_msec() + 2000
		return
	GameManager.currency = 0
	_run_value = 0
	GameManager.currency_changed.emit(0)
	_refresh_loot_label()


func _refresh_tower_hud() -> void:
	if _arrival_tween != null and _arrival_tween.is_valid():
		if player != null and (player.input_locked or not $HUD.visible):
			if not _arrival_tween_paused_for_lock and _arrival_tween.is_running():
				_arrival_tween.pause()
				_arrival_tween_paused_for_lock = true
		elif _arrival_tween_paused_for_lock:
			_arrival_tween.play()
			_arrival_tween_paused_for_lock = false
	_maybe_sweep_run_coins_into_base()
	if _tower_base_currency_label == null or player == null:
		return
	if _tower_base_currency_label.is_rolling() or _try_play_pending_coin_bank():
		return
	_show_bank_balance()


func _show_bank_balance() -> void:
	_tower_base_currency_label.show_balance(BaseManager.get_extraction_points())


func _try_play_pending_coin_bank() -> bool:
	if _tower_base_currency_label == null or _tower_base_currency_label.is_rolling() or BaseManager == null:
		return false
	# 远征场景不是基地：**只跳过、不消费**，回执留给真正回到 99F 的那一次。
	if is_expedition():
		return false
	var pending := BaseManager.peek_pending_bank_receipt()
	if not COIN_BANK_ROLL.should_roll(int(pending.get("delta", 0))):
		return false
	var receipt := BaseManager.take_pending_bank_receipt()
	if receipt.is_empty():
		return false
	_tower_base_currency_label.play_roll(
		int(receipt.get("before", 0)),
		int(receipt.get("delta", 0)),
		int(receipt.get("after", 0))
	)
	return true


func get_coin_bank_roll_state() -> Dictionary:
	if _tower_base_currency_label == null:
		return {"active": false, "delta": 0}
	return _tower_base_currency_label.get_roll_state()


func _room_display_name(type_id: String) -> String:
	return {
		"COMBAT": "警戒区", "SCAVENGE": "物资搜索区", "STORAGE": "储备仓库",
		"ELITE": "精英信号", "BOSS": "核心守卫", "EVENT": "异常信号",
		"MERCHANT": "交易站", "UPGRADE": "改造站", "TRAP": "危险区域",
		"EXTRACTION": "撤离信标", "STAIR_LOBBY": "楼梯安全屋",
		"START": "入口", "BASEMENT": "地下储藏区",
	}.get(type_id, "探索区")


## 逐楼层目标文案的唯一真源。**2026-11-18 起不再渲染到 HUD**（业主撤掉了引导卡），
## 保留因为它仍是「本层该往哪走」的规则表述，被 `verify_tower_journey_polish`
## 与 `verify_opening_script_runtime` 直接调用做回归；将来接任务系统时从这里取值，
## 不要另写一份平行实现。
func _journey_objective(floor_number: int) -> String:
	if floor_number >= 100:
		return "沿天台前往西侧楼梯，进入99F基地"
	if floor_number == 99:
		return "恢复状态、补充物资；准备好后从东侧楼梯下行"
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null or room.room_type == "STAIR_LOBBY":
		return "检查装备，开门探索；返程前留意撤退损失"
	if room.room_type == "EXTRACTION":
		return "靠近信标查看撤离条件，带着物资安全返航"
	if room.room_type == "EVENT" and not room.cleared:
		return "靠近异常信号，按 E 调查"
	if not room.cleared:
		var alive := int(_alive_by_room.get(room.room_id, 0))
		return "肃清威胁 · 剩余 %d 个敌对信号" % alive if alive > 0 else "保持警戒，留意增援与周围掩体"
	return "区域已肃清 · 直接开启下一扇门"


## 带本关名字的进场目标文案（HUD 状态栏）。取自关卡清单，未登记时回退到通用文案。
func _expedition_entry_objective() -> String:
	var line := GameDesignConfig.expedition_level_objective(expedition_run_id)
	if not line.is_empty():
		return line
	return "肃清全部内容房，穿过命运之门，抵达终点撤离点。"


func _announce_floor_arrival(floor_number: int) -> void:
	if player != null:
		var special_controller := player.get_special_item_controller()
		if is_instance_valid(special_controller.world) and special_controller.world.floor_number != floor_number:
			special_controller.clear_world()
			special_controller.world.floor_number = floor_number
	# 哨兵换成金币读数：引导卡撤除后它是本类唯一挂在状态块里的控件，
	# 同样只在 `_install_tower_hud()` 之后才不为 null。
	if _announced_floors.has(floor_number) or _tower_base_currency_label == null:
		return
	_announced_floors[floor_number] = true
	if _arrival_title == null:
		_arrival_title = _make_hud_label("", 28, Color(0.72, 0.95, 1.0))
		_arrival_title.name = "FloorArrivalTitle"
		_arrival_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_arrival_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_anchor_control(_arrival_title, 0.5, 0.0, 0.5, 0.0, -300, 72, 300, 132)
		_reference_hud_root.add_child(_arrival_title)
	if _arrival_tween != null and _arrival_tween.is_valid():
		_arrival_tween.kill()
	_arrival_tween_paused_for_lock = false
	_arrival_title.text = (
		"%s  /  单层独立行动" % get_expedition_display_name()
		if is_expedition()
		else {
			100: "100F  /  天台避风港", 99: "99F  /  归航基地", 98: "98F  /  失落前哨",
		}.get(floor_number, "%dF  /  继续深入" % floor_number)
	)
	if is_expedition() and get_expedition_level_id() == "expedition_02":
		_arrival_title.text = {
			3: "3F   门诊区   /   找到西侧楼梯",
			2: "2F   住院区   /   从东侧下楼",
			1: "1F   急诊区   /   突围到西侧后院",
		}.get(_expedition_display_floor_number, _arrival_title.text)
	_arrival_title.modulate.a = 0.0
	_arrival_tween = create_tween()
	_arrival_tween.tween_property(_arrival_title, "modulate:a", 1.0, 0.35)
	_arrival_tween.tween_interval(2.2)
	_arrival_tween.tween_property(_arrival_title, "modulate:a", 0.0, 0.65)


func _on_service_activated(room: DungeonRoom3D, station: ServiceStation3D) -> void:
	if station != null and station.station_type == "elevator":
		var floor_index := int(_room_floor_index.get(room.room_id, -1))
		var floor_number := _floor_number_from_index(floor_index)
		if floor_number < 99:
			_unlocked_elevator_floors[floor_number] = true
			status_label.text = "%d层电梯已点亮 · 现在可快速返回99层" % floor_number
			_refresh_tower_hud()
		_open_elevator_panel()
		return
	super(room, station)


func _open_elevator_panel() -> void:
	if _elevator_overlay != null and is_instance_valid(_elevator_overlay):
		return
	_close_inventory_for_modal()
	_elevator_overlay = Control.new()
	_elevator_overlay.name = "TowerElevatorOverlay"
	_elevator_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_elevator_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	$HUD.add_child(_elevator_overlay)
	var dim := ColorRect.new()
	# 冷蓝压暗（棱镜），非纯黑。
	dim.color = Color(UIPalette.PRISM_DIM.r, UIPalette.PRISM_DIM.g, UIPalette.PRISM_DIM.b, 0.70)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_elevator_overlay.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -230.0
	panel.offset_top = -235.0
	panel.offset_right = 230.0
	panel.offset_bottom = 235.0
	_elevator_overlay.add_child(panel)
	# 棱镜模态面板：冷蓝加厚底衬 + 四角括号（一屏唯一的"选框"），全方角零投影。
	var style := UIStyleFactory.make_prism_panel(true, 0.72)
	style.content_margin_left = 28.0
	style.content_margin_right = 28.0
	style.content_margin_top = 24.0
	style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", style)
	UIStyleFactory.attach_prism_bracket_frame(panel, "solid", 26.0, 2.0, 0.0)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "塔楼电梯"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIStyleFactory.apply_prism_label(title, "value", 5, 26)
	vbox.add_child(title)
	var hint := Label.new()
	hint.text = "只能前往99层与已经亲自点亮的楼层"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIStyleFactory.apply_prism_label(hint, "faint", 1, 13)
	vbox.add_child(hint)
	for floor_number in _sorted_unlocked_elevator_floors():
		var button := Button.new()
		button.text = "%dF%s" % [
			floor_number,
			" · 当前层" if floor_number == _current_floor_number() else "",
		]
		button.custom_minimum_size.y = 48.0
		button.disabled = floor_number == _current_floor_number()
		button.pressed.connect(_travel_elevator_to.bind(floor_number))
		UIStyleFactory.apply_prism_button(button, "ghost", 2, 18, 3, "none")
		vbox.add_child(button)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 6.0
	vbox.add_child(spacer)
	var close_button := Button.new()
	close_button.text = "关闭"
	close_button.custom_minimum_size.y = 42.0
	close_button.pressed.connect(_close_elevator_panel)
	# 安全侧 = 实心近白主行动钮（棱镜默认焦点铁律）。
	UIStyleFactory.apply_prism_button(close_button, "primary", 2, 16, 2, "none")
	vbox.add_child(close_button)
	# 手柄通路：选层面板此前没有默认焦点，纯手柄玩家打开后无法直接用十字键选层。
	UiMenuFocus.ensure_focus(_elevator_overlay)
	_sync_player_input_lock()


func _close_elevator_panel() -> void:
	if _elevator_overlay != null and is_instance_valid(_elevator_overlay):
		_elevator_overlay.queue_free()
	_elevator_overlay = null
	_sync_player_input_lock()


func _travel_elevator_to(floor_number: int) -> void:
	if not bool(_unlocked_elevator_floors.get(floor_number, false)):
		status_label.text = "%d层尚未点亮，不能向未探索楼层跳层" % floor_number
		return
	var target_room := _room_by_id.get("facility") as DungeonRoom3D
	if floor_number != 99:
		target_room = null
		var target_index := 100 - floor_number
		for room_id in _floor_room_ids.get(target_index, []):
			var record := _find_record(str(room_id))
			if str(record.get("tower_role", "")) == "elevator_access":
				target_room = _room_by_id.get(str(room_id)) as DungeonRoom3D
				break
	if target_room == null:
		status_label.text = "电梯目标楼层未生成"
		return
	_close_elevator_panel()
	player.global_position = target_room.global_position + Vector3(0.0, 0.05, 2.7)
	player.velocity = Vector3.ZERO
	_on_room_entered(target_room)
	status_label.text = "电梯抵达 %dF" % floor_number


func _floor_number_from_index(floor_index: int) -> int:
	return 100 - maxi(0, floor_index)


func _physical_floor_index() -> int:
	# Expeditions are independent single-layer plans. Internal stairs change room
	# elevation, not the logical floor or room-key lifetime.
	if is_expedition():
		return int(_room_floor_index.get(_current_room_id, 0))
	if player == null:
		return maxi(0, int(_room_floor_index.get(_current_room_id, 0)))
	var position := player.global_position if player.is_inside_tree() else player.position
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	if facility != null:
		var local_pos := (
			facility.to_local(position)
			if facility.is_inside_tree()
			else position - facility.position
		)
		var dimensions := facility.get_dimensions()
		# 基地阁楼、楼中楼和外梯内侧都是99F建筑体；100F只从东侧
		# 门槛外的天台空间开始。这个体积判定不依赖经过哪一扇门，
		# 也避免5m平台被全局9m网格错误标成100F。
		if (
			local_pos.x <= dimensions.x * 0.5 + 0.10
			and local_pos.x >= -dimensions.x * 0.5 - 0.10
			and absf(local_pos.z) <= dimensions.y * 0.5 + 0.10
			and local_pos.y >= -1.0
			and local_pos.y <= FLOOR_HEIGHT + 0.80
		):
			return 1
	return maxi(0, int(round(-position.y / FLOOR_HEIGHT)))


func _refresh_physical_location_authority(force := false) -> void:
	if not is_inside_tree() or player == null or not is_instance_valid(player):
		return
	var floor_index := _physical_floor_index()
	_expire_temporary_room_keys(str(100 - floor_index))
	# 收音机楼层权限直接跟随物理位置权威，不能依赖房间 Area 是否已经切换；
	# 也不能放在下面的早退之后，否则同层强制刷新不会修正初始状态。
	_set_base99_radio_floor_active(floor_index)
	var current_room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	# 雷达楼层直接跟随物理位置权威，不能依赖房间Area是否已经切换。
	# set_current_floor_height内部会忽略未变化值，不会增加重复重绘。
	if minimap != null:
		var display_height := current_room.global_position.y if is_expedition() and current_room != null else -FLOOR_HEIGHT * float(floor_index)
		minimap.set_current_floor_height(display_height)
	var floor_changed := floor_index != _authoritative_floor_index
	if floor_changed and not is_expedition() and not test_mode:
		if _floor_number_from_index(floor_index) == 99:
			AudioManager.begin_event_audio()
			RuntimePerformanceManager.plan_shared(self, true, true)
		else:
			RuntimePerformanceManager.stop_idle_plan(self)
	# 楼层未变化时也必须复核房间归属。角色可能先从100F进入99F基地阁楼：
	# 此时物理楼层已经是1，但旧房间仍可能是start；若只按楼层变化刷新，
	# 后续走到99F地面也永远不会把小地图、房间标签和存档房间同步为facility。
	if (
		not force
		and not floor_changed
		and _room_contains_player_on_floor(current_room, floor_index)
	):
		return
	# 走出归属区域后即使仍显示原房间，也不能吞掉下次真正的进入。
	if _tracked_entry_ref != null and (floor_changed or not _room_contains_player_on_floor(current_room, floor_index)):
		_tracked_entry_ref = null
	var containing_room := _find_containing_room_on_floor(floor_index)
	var room_changed := (
		containing_room != null
		and containing_room.room_id != _current_room_id
	)
	if not force and not floor_changed and not room_changed:
		return
	_authoritative_floor_index = floor_index
	if room_changed:
		var previous_id := _current_room_id
		var previous_entry := _last_room_entry_ref
		_on_room_entered(containing_room)
		if _last_room_entry_ref != previous_entry and _current_room_id == containing_room.room_id:
			_tracked_entry_ref = _last_room_entry_ref
		# 物理落层不能被只服务于门路由的到达锁拒绝。若角色已经真实落在
		# 房间地面，至少同步位置权威和地图状态，后续房间逻辑仍走原链路。
		if _current_room_id == previous_id:
			_current_room_id = containing_room.room_id
			_refresh_flow_view_mask()
			minimap.set_current_room(containing_room.room_id)
			minimap.reveal_room(containing_room.room_id)
	_refresh_tower_hud()
	_refresh_facility_runtime()
	_update_facility_combat_lock()
	if _atmosphere != null:
		_atmosphere.call("set_floor_number", _floor_number_from_index(floor_index))


func _find_containing_room_on_floor(floor_index: int) -> DungeonRoom3D:
	# 99F基地是带阁楼、夹层和内梯的多层建筑体。它的房间归属必须与
	# _physical_floor_index()/is_player_inside_facility()使用同一个体积合同，
	# 否则会出现楼层已是99F、房间和雷达却仍停在100F start的分裂状态。
	if floor_index == 1 and is_player_inside_facility():
		var facility := _room_by_id.get("facility") as DungeonRoom3D
		if facility != null:
			return facility
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var room := _room_by_id.get(str(room_id_value)) as DungeonRoom3D
		if _room_contains_player_on_floor(room, floor_index):
			return room
	for id: String in _office_route_room_ids:
		if int(_office_route_room_ids[id]) != floor_index:
			continue
		var room := _room_by_id.get(id) as DungeonRoom3D
		if _room_contains_player_on_floor(room, floor_index):
			return room
	return null


func _room_contains_player_on_floor(room: DungeonRoom3D, floor_index: int) -> bool:
	if room == null or player == null:
		return false
	if int(_room_floor_index.get(room.room_id, -1)) != floor_index:
		return false
	return _room_owns_world_position(room, floor_index, player.global_position)


func _room_owns_world_position(
	room: DungeonRoom3D,
	floor_index: int,
	world_position: Vector3
) -> bool:
	if room == null:
		return false
	# 99F基地是同一房间内的多层建筑，只扩展垂直所有权；水平边界仍严格
	# 位于墙体内沿，不能使用安全区/自动门的壳体余量代替房间归属。
	if room.room_id == "facility" and floor_index == 1:
		return room.contains_world_position(
			world_position,
			-1.0,
			FLOOR_HEIGHT + 0.8
		)
	return room.contains_world_position(world_position)


func _is_runtime_restore_position_valid(room: DungeonRoom3D, world_position: Vector3) -> bool:
	if room != null and not (room.get_meta("walkable_navigation_polygons", []) as Array).is_empty():
		return world_position.is_finite() and room.contains_world_position(world_position)
	return super(room, world_position)


func _runtime_restore_fallback_position(room: DungeonRoom3D) -> Vector3:
	if room != null:
		var polygons := room.get_meta("walkable_navigation_polygons", []) as Array
		if not polygons.is_empty():
			var polygon := polygons[0] as Array
			var center := Vector3.ZERO
			for point_value in polygon:
				var point := point_value as Array
				center += Vector3(float(point[0]), float(point[1]), float(point[2]))
			if not polygon.is_empty():
				return room.to_global(center / float(polygon.size()) + Vector3.UP * 0.05)
	return super(room)


func get_physical_location_snapshot() -> Dictionary:
	return {
		"floor_index": _physical_floor_index(),
		"floor_number": _current_floor_number(),
		"room_id": _current_room_id,
		"inside_base_safe_volume": is_player_inside_facility(),
		"on_facility_ground_level": _is_player_on_facility_ground_level(),
		"route_trigger_independent": true,
	}


func _current_floor_number() -> int:
	return _floor_number_from_index(_physical_floor_index())


## The pause test shortcut must not leave a live run or a scene handoff.
func can_launch_expedition_test_from_pause() -> bool:
	return (not is_expedition() and not _completed and not _expedition_bootstrap_failed
		and not _expedition_loading_active and not bool(get_meta("loading_bootstrap_pending", false))
		and _active_transition_edge.is_empty() and not _is_player_dead()
		and is_player_inside_facility() and _is_player_on_facility_ground_level())


func get_return_to_base_context() -> Dictionary:
	if _expedition_bootstrap_failed:
		return {
			"in_active_run": false,
			"combat_active": false,
			"transition_active": false,
			"base_center_available": true,
			"unavailable_reason": "",
		}
	var in_base_structure := is_player_inside_facility()
	return {
		"in_active_run": not in_base_structure,
		"combat_active": not in_base_structure,
		"transition_active": _active_transition_edge != "",
		"base_center_available": _room_by_id.get("facility") != null,
		"unavailable_reason": "战局中不可使用" if not in_base_structure else "",
	}


func can_return_player_to_base_center() -> bool:
	if _expedition_bootstrap_failed:
		return is_expedition() and is_inside_tree()
	return (
		player != null
		and is_player_inside_facility()
		and _room_by_id.get("facility") != null
		and _active_transition_edge.is_empty()
	)


func return_player_to_base_center_from_pause() -> Dictionary:
	if _expedition_bootstrap_failed:
		var request_id := _request_expedition_return(GameEntryFlow.REASON_ABORT_RETURN_99F)
		if test_mode:
			return {"success": true, "reason": "测试模式已允许离开失败场景"}
		var change_error := get_tree().change_scene_to_file(return_scene_path)
		if change_error != OK:
			if request_id > 0:
				GameEntryFlow.cancel_request(request_id)
			return {
				"success": false,
				"reason": "返回入口失败：%s" % error_string(change_error),
			}
		return {"success": true, "reason": "已离开远征启动失败场景"}
	if not can_return_player_to_base_center():
		return {"success": false, "reason": "战局中不可使用"}
	var facility := _room_by_id.get("facility") as DungeonRoom3D
	player.global_position = facility.global_position + Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	_authoritative_floor_index = -999
	_on_room_entered(facility)
	_refresh_physical_location_authority(true)
	return {
		"success": true,
		"reason": "已返回99层基地中心",
		"position": player.global_position,
	}


func _sorted_unlocked_elevator_floors() -> Array:
	var floors: Array = _unlocked_elevator_floors.keys()
	floors.sort_custom(func(a, b): return int(a) > int(b))
	return floors


func _should_defer_weapon_talent_choice() -> bool:
	return is_instance_valid(_main_story_controller) and _main_story_controller.is_opening_combat_handoff_pending()


func _has_exclusive_modal() -> bool:
	return (
		(_active_facility_menu != null and is_instance_valid(_active_facility_menu))
		or (_elevator_overlay != null and is_instance_valid(_elevator_overlay))
		or (_initial_loop_retreat_overlay != null and is_instance_valid(_initial_loop_retreat_overlay))
		or (_expedition_exit_overlay != null and is_instance_valid(_expedition_exit_overlay))
		or super()
	)


func try_close_modal_for_pause() -> bool:
	if _floor97_departing:
		return true
	if _expedition_exit_overlay != null and is_instance_valid(_expedition_exit_overlay):
		_cancel_expedition_exit()
		return true
	if _initial_loop_retreat_overlay != null and is_instance_valid(_initial_loop_retreat_overlay):
		_cancel_initial_loop_retreat()
		return true
	if _elevator_overlay != null and is_instance_valid(_elevator_overlay):
		_close_elevator_panel()
		return true
	if _active_facility_menu != null and is_instance_valid(_active_facility_menu):
		if _active_facility_menu.has_method("request_close"):
			_active_facility_menu.call("request_close")
		else:
			_active_facility_menu.queue_free()
		return true
	return super()


func _refresh_facility_runtime() -> void:
	# 普通基地设施始终保留自己的Area、E键逻辑和实体碰撞，不再参与房间
	# 流送激活。此函数只继续维护真正跨楼层的电梯设施可用性。
	for floor_number_value in _elevator_facilities_by_floor.keys():
		var floor_number := int(floor_number_value)
		var elevator := (
			_elevator_facilities_by_floor[floor_number_value] as BaseFacility3D
		)
		if elevator == null or not is_instance_valid(elevator):
			continue
		var access_room_id := str(
			_elevator_access_room_by_floor.get(floor_number, "")
		)
		var elevator_active := _current_room_id == access_room_id
		var floor_index := 100 - floor_number
		var floor_loaded := floor_index in _loaded_floor_indices
		var bay := elevator.get_parent() as Node3D
		if bay != null:
			bay.visible = floor_loaded
			bay.process_mode = (
				Node.PROCESS_MODE_INHERIT
				if floor_loaded
				else Node.PROCESS_MODE_DISABLED
			)
		elevator.process_mode = (
			Node.PROCESS_MODE_INHERIT
			if elevator_active
			else Node.PROCESS_MODE_DISABLED
		)
		elevator.set_deferred("monitoring", elevator_active)
		elevator.set_deferred("monitorable", elevator_active)


func _room_status(type_id: String) -> String:
	if type_id == "FACILITY":
		return "设施安全层：整备完成后从右侧通道继续下行"
	return super(type_id)


func get_facility_count() -> int:
	return _facility_nodes.size()


func _runtime_current_floor_index() -> int:
	var route := _office_north_route()
	if route != null and player != null and route.owns_lower_position(player.global_position):
		return Block00MasterOfficeLayout3D.FLOOR_INDEX
	if player == null:
		return int(_room_floor_index.get(_current_room_id, 0))
	var position := player.global_position if player.is_inside_tree() else player.position
	var physical_floor := _physical_floor_index()
	var room_floor := int(_room_floor_index.get(_current_room_id, physical_floor))
	# 楼梯/门槛处 Area 可能尚未切换 current_room_id；世界高度比旧房间标签更可信。
	return physical_floor if absf(position.y + FLOOR_HEIGHT * room_floor) > FLOOR_HEIGHT * 0.45 else room_floor


func _runtime_current_room_id_for_save() -> String:
	if player == null:
		return _current_room_id
	var position := player.global_position if player.is_inside_tree() else player.position
	var route := _office_north_route()
	if route != null and route.owns_lower_position(position):
		return "floor_01_entry"
	var floor_index := _runtime_current_floor_index()
	# 保存归属与实时归属使用同一严格内部体积。楼梯和门槛不属于任何房间，
	# 此时保留最后一个合法房间；禁止再用“最近房间”或读档2米容差猜测。
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var room := _room_by_id.get(str(room_id_value)) as DungeonRoom3D
		if _room_owns_world_position(room, floor_index, position):
			return room.room_id
	return _current_room_id


func _runtime_scope_for_save(floor_index: int, room_id: String) -> String:
	# 远征关卡是独立单层行动：入口安全屋的 floor_index 同样是 0，但它不是塔楼
	# 100F/99F 的基地落脚点。若按基地保存，行动检查点会被判成不可续局，
	# 关卡内重新上线将无法路由回远征场景。
	if is_expedition():
		return "combat"
	# 100F天台与99F基地都不是可续局战斗；它们的快照只作为下次冷启动
	# 选择固定出生点的“最后基地楼层”记录。
	return "base" if floor_index <= 1 and room_id in ["start", "facility"] else "combat"


func _base_runtime_restore_position(_room: DungeonRoom3D) -> Vector3:
	return FACILITY_LOGOUT_SPAWN


func _restore_runtime_save_snapshot(snapshot: Dictionary) -> void:
	super(snapshot)
	_restore_main_story_extraction(snapshot)
	# 兼容旧档中尚未开启的start|facility edge。西侧楼梯现为永久建筑，
	# 旧路线状态不得继续隐藏楼梯或让东侧普通门承担“授权”副作用。
	var permanent_edge := _edge_key("start", "facility")
	_open_edges[permanent_edge] = true
	minimap.set_edge_open("start", "facility", true)
	_update_corridor_streaming(_current_room_id)


func _build_runtime_world_save_snapshot() -> Dictionary:
	_capture_loaded_runtime_rooms()
	var layout_ids: Dictionary = {}
	for floor_index in _generated_floor_indices:
		layout_ids[str(floor_index)] = str(
			(_floor_plan_snapshots.get(floor_index, {}) as Dictionary).get("layout_id", "bootstrap")
		)
	var room_progress: Dictionary = {}
	for room_id_value in _room_by_id.keys():
		var room_id := str(room_id_value)
		var room := _room_by_id.get(room_id) as DungeonRoom3D
		if room == null:
			continue
		room_progress[room_id] = {
			"visited": room.visited,
			"cleared": room.cleared,
			"spawned": _spawned_rooms.has(room_id),
			"event_resolved": _resolved_event_rooms.has(room_id),
			"event_combat": _event_combat_rooms.has(room_id),
		}
	var world_state := RUN_PERSISTENCE_SERVICE.build_world_state(
		"tower_world_state_v1",
		_segment_runtime_state,
		{
		"committed_floor_indices": _generated_floor_indices.duplicate(),
		"floor_layout_ids": layout_ids,
		"room_progress": room_progress,
		"vertical_arrival_open": _vertical_arrival_open.duplicate(true),
		"initial_loop_gate_armed": _initial_loop_gate_armed,
		"initial_loop_gate_sealed": _initial_loop_gate_sealed,
		"unloaded_segment_floor_indices": _unloaded_segment_floor_indices.duplicate(),
		"narrative_spawned_keys": _narrative_spawned_keys.duplicate(true),
		}
	)
	world_state["encounter_events"] = _encounter_event_director.export_snapshot() if _encounter_event_director != null else {
		"schema_version": 1, "next_instance_number": 1, "instances": [],
	}
	if is_expedition() and _uses_database_layout():
		world_state["expedition_global_rotation_deg"] = int(
			(_floor_plan_snapshots.get(EXPEDITION_LAYER_INDEX, {}) as Dictionary).get("expedition_global_rotation_deg", 0)
		)
	world_state["roaming_elite"] = _roaming_elite.export_snapshot()
	_export_flow_integration_state(world_state)
	if _expedition_supports_display_floor_switch() and _expedition_display_floor_number >= 0:
		world_state["expedition_display_floor_number"] = _expedition_display_floor_number
	return world_state


func _expedition_checkpoint_layout_matches(snapshot: Dictionary) -> bool:
	if not is_expedition() or not _uses_database_layout():
		return true
	return _expedition_saved_layout_matches_plan(
		snapshot, _floor_plan_snapshots.get(EXPEDITION_LAYER_INDEX, {}) as Dictionary
	)


func _expedition_saved_layout_matches_plan(snapshot: Dictionary, plan: Dictionary) -> bool:
	var state := snapshot.get("world_state", {}) as Dictionary
	var rotation := _expedition_rotation_for_checkpoint(snapshot)
	if rotation not in [0, 180] or rotation != int(plan.get("expedition_global_rotation_deg", 0)):
		return false
	if _expedition_supports_display_floor_switch():
		var saved_display := int(state.get("expedition_display_floor_number", _expedition_display_floor_number))
		if saved_display != int(plan.get("floor_number", -1)):
			return false
	var expected := str((state.get("floor_layout_ids", {}) as Dictionary).get("0", ""))
	# 朝向相同不代表布局相同；无法证明历史几何一致时仅恢复携带物，不回灌世界坐标。
	return not expected.is_empty() and expected == str(plan.get("layout_id", ""))


func _restore_runtime_world_save_snapshot(snapshot: Dictionary) -> bool:
	# 在任何房间进度或动态实体回灌之前检查远征0层。
	if not _expedition_checkpoint_layout_matches(snapshot):
		push_warning("[TowerDescent3D] 远征布局不匹配，拒绝恢复旧世界坐标")
		return false
	var world_state := snapshot.get("world_state", {}) as Dictionary
	var committed_values: Array = []
	if world_state.get("committed_floor_indices", []) is Array:
		committed_values.assign(world_state.get("committed_floor_indices", []) as Array)
	var saved_floor_index := int(snapshot.get("current_floor_index", 0))
	if saved_floor_index > 1 and saved_floor_index not in committed_values:
		committed_values.append(saved_floor_index)
	var committed: Array[int] = []
	for value in committed_values:
		var floor_index := int(value)
		if floor_index > 1 and floor_index not in committed:
			committed.append(floor_index)
	committed.sort()
	var layout_ids := world_state.get("floor_layout_ids", {}) as Dictionary
	for floor_index in committed:
		var plan := _floor_plan_snapshots.get(floor_index, {}) as Dictionary
		var expected_layout := str(layout_ids.get(str(floor_index), ""))
		if not expected_layout.is_empty() and expected_layout != str(plan.get("layout_id", "")):
			push_error("Runtime floor layout mismatch on floor index %d" % floor_index)
			return false
		if not _commit_floor_bundle(floor_index, "runtime_restore"):
			return false
	var room_progress := world_state.get("room_progress", {}) as Dictionary
	for room_id_value in room_progress.keys():
		var room_id := str(room_id_value)
		var room := _room_by_id.get(room_id) as DungeonRoom3D
		var progress := room_progress.get(room_id_value, {}) as Dictionary
		if room == null:
			continue
		room.visited = bool(progress.get("visited", false))
		room.cleared = bool(progress.get("cleared", false))
		if room.visited:
			minimap.reveal_room(room_id)
		if bool(progress.get("spawned", false)):
			_spawned_rooms[room_id] = true
		if bool(progress.get("event_resolved", false)):
			_resolved_event_rooms[room_id] = true
		if bool(progress.get("event_combat", false)):
			_event_combat_rooms[room_id] = true
	var vertical_state: Variant = world_state.get("vertical_arrival_open", {})
	if vertical_state is Dictionary:
		for edge_value in (vertical_state as Dictionary).keys():
			var edge := str(edge_value)
			if _vertical_arrival_open.has(edge):
				_vertical_arrival_open[edge] = bool((vertical_state as Dictionary)[edge_value])
	_initial_loop_gate_armed = bool(world_state.get("initial_loop_gate_armed", false))
	_initial_loop_gate_sealed = bool(world_state.get("initial_loop_gate_sealed", false))
	_segment_runtime_state = RUN_PERSISTENCE_SERVICE.read_segment_runtime_state(snapshot)
	_ensure_roaming_elite()
	_roaming_elite.import_snapshot(world_state.get("roaming_elite", {}) as Dictionary)
	if _encounter_event_director != null:
		# 显式标 Variant：`Dictionary.get()` 返回 Variant，用 `:=` 推断会被
		# 「警告即错误」拦下，整份脚本编译失败（连带塔楼/远征回归全红）。
		var encounter_state: Variant = world_state.get("encounter_events", {})
		if encounter_state is Dictionary:
			_encounter_event_director.import_snapshot(encounter_state as Dictionary)
	_import_flow_integration_state(world_state)
	_restore_narrative_spawned_keys(snapshot)
	# Airlock commits persist their post-unload intent before queue_free starts.
	# Replaying that intent is required when the process died after the save but
	# before the in-memory unload completed.
	var unloaded_values := world_state.get("unloaded_segment_floor_indices", []) as Array
	var unloaded: Array[int] = []
	for value in unloaded_values:
		var floor_index := int(value)
		if floor_index >= 2 and floor_index not in unloaded:
			unloaded.append(floor_index)
	unloaded.sort()
	if not unloaded.is_empty():
		var lower_boundary := 6
		var max_unloaded := unloaded[unloaded.size() - 1]
		while lower_boundary - 1 <= max_unloaded:
			var expected := _segment_floor_indices_before(lower_boundary)
			var complete_segment := true
			for floor_index in expected:
				if floor_index not in unloaded:
					complete_segment = false
					break
			if complete_segment:
				_unload_completed_segment(lower_boundary)
			lower_boundary += 5
		_unloaded_segment_floor_indices.assign(unloaded)
	return true


func _resolve_runtime_restore_room(snapshot: Dictionary) -> DungeonRoom3D:
	if bool(snapshot.get("world_restore_failed", false)):
		return _room_by_id.get("start" if is_expedition() else "facility") as DungeonRoom3D
	# 续局不恢复战斗房内的精确坐标：统一投放到保存楼层的入口安全房间中心。
	# 世界仍完整按快照重建，故房间进度、门、背包和装备不受此出生策略影响。
	if str(snapshot.get("scope", "")) != "base":
		var entry_room := _resolve_floor_entry_safe_room(int(snapshot.get("current_floor_index", 1)))
		if entry_room != null:
			return entry_room
	var room_id := str(snapshot.get("current_room_id", ""))
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room != null:
		return room
	var floor_index := int(snapshot.get("current_floor_index", 1))
	if is_expedition() and floor_index <= 1:
		return _room_by_id.get("start") as DungeonRoom3D
	var preferred_role := "stair_entry" if floor_index > 1 else "facility"
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var candidate_id := str(room_id_value)
		var candidate := _room_by_id.get(candidate_id) as DungeonRoom3D
		if candidate == null:
			continue
		if floor_index == 1 and candidate_id == "facility":
			return candidate
		if str(_find_record(candidate_id).get("tower_role", "")) == preferred_role:
			return candidate
	return _room_by_id.get("start" if is_expedition() else "facility") as DungeonRoom3D


func _resolve_floor_entry_safe_room(floor_index: int) -> DungeonRoom3D:
	if floor_index <= 1:
		return _room_by_id.get("start" if is_expedition() else "facility") as DungeonRoom3D
	for room_id_value in _floor_room_ids.get(floor_index, []):
		var room_id := str(room_id_value)
		if str(_find_record(room_id).get("tower_role", "")) == "stair_entry":
			return _room_by_id.get(room_id) as DungeonRoom3D
	return null


func get_active_facility_menu() -> CanvasLayer:
	return _active_facility_menu


func get_tower_snapshot() -> Dictionary:
	var combat_floor_records: Array[Dictionary] = []
	var floor_heights: Array[float] = []
	var support_floor_count := 0
	var rendered_floor_count := 0
	var protected_floor_patch_stage_count := 0
	var protected_floor_patch_tile_count := 0
	var protected_floor_patch_indices: Array[int] = []
	var floor_stage_snapshots: Array[Dictionary] = []
	var stage_indices: Array = _floor_stages.keys()
	stage_indices.sort()
	for floor_value in stage_indices:
		var floor_index := int(floor_value)
		floor_heights.append(-FLOOR_HEIGHT * float(floor_index))
		var stage = _floor_stages.get(floor_index)
		if stage != null:
			var stage_snapshot: Dictionary = stage.call("get_snapshot")
			floor_stage_snapshots.append(stage_snapshot)
			if bool(stage_snapshot.get("support_collision_persistent", false)):
				support_floor_count += 1
			if bool(stage_snapshot.get("shell_visible", false)):
				rendered_floor_count += 1
			if bool(stage_snapshot.get("protected_floor_patch_visible", false)):
				protected_floor_patch_stage_count += 1
				protected_floor_patch_tile_count += int(
					stage_snapshot.get("protected_floor_patch_tile_count", 0)
				)
				protected_floor_patch_indices.append(floor_index)
	for combat_floor in range(1, COMBAT_FLOOR_COUNT + 1):
		var physical_index := combat_floor + 1
		var plan := _floor_plan_snapshots.get(physical_index, {}) as Dictionary
		combat_floor_records.append({
			"id": "floor_%02d" % combat_floor,
			"floor_number": int(plan.get("floor_number", 99 - combat_floor)),
			"type": "BOSS" if bool(plan.get("boss_floor", false)) else "COMBAT",
			"layout_template": str(_floor_layout_templates.get(physical_index, "")),
			"layout_id": str(plan.get("layout_id", "")),
			"dimensions": Vector2(TOWER_GEOMETRY.MAP_SIZE_M, TOWER_GEOMETRY.MAP_SIZE_M),
			"height": -FLOOR_HEIGHT * float(physical_index),
			"room_ids": (_floor_room_ids.get(physical_index, []) as Array).duplicate(),
			"room_count": (_floor_room_ids.get(physical_index, []) as Array).size(),
			"planned_room_count": (plan.get("rooms", []) as Array).size(),
			"main_path_content_count": int(plan.get("main_path_content_count", 0)),
			"branch_count": int(plan.get("branch_count", 0)),
			"area_budget": (plan.get("area_budget", {}) as Dictionary).duplicate(true),
			"seed_gate_committed": physical_index in _generated_floor_indices,
		})
	var vertical_connector_count := 0
	var closed_door_count := 0
	var visible_room_ids: Array[String] = []
	var visible_room_floor_indices: Array[int] = []
	var vertical_arrival_open_count := 0
	for opened in _vertical_arrival_open.values():
		if bool(opened):
			vertical_arrival_open_count += 1
	for corridor in _corridor_by_edge.values():
		if corridor is Node3D and bool((corridor as Node3D).get_meta("is_vertical_connector", false)):
			vertical_connector_count += 1
	for room in _rooms:
		if room.visible:
			visible_room_ids.append(room.room_id)
			var visible_floor_index := int(_room_floor_index.get(room.room_id, -1))
			if visible_floor_index not in visible_room_floor_indices:
				visible_room_floor_indices.append(visible_floor_index)
		for door_snapshot in room.get_room_snapshot().get("door_snapshots", []):
			if bool(door_snapshot.get("blocks_passage", false)):
				closed_door_count += 1
	var facility_room := _room_by_id.get("facility") as DungeonRoom3D
	return {
		"mode": "tower_descent",
		"rooftop_dimensions": TowerFloorStage3D.ROOFTOP_MAP_DIMENSIONS,
		"rooftop_grid_dimensions": TowerFloorStage3D.ROOFTOP_GRID_DIMENSIONS,
		"facility_dimensions": facility_room.get_dimensions() if facility_room != null else Vector2.ZERO,
		"combat_floor_count": combat_floor_records.size(),
		"combat_floors": combat_floor_records,
		"floor_layout_templates": _floor_layout_templates.duplicate(),
		"floor_plan_snapshots": _floor_plan_snapshots.duplicate(true),
		"rooms_per_normal_combat_floor": ((_floor_plan_snapshots.get(2, {}) as Dictionary).get("rooms", []) as Array).size(),
		"boss_floor_room_count": ((_floor_plan_snapshots.get(COMBAT_FLOOR_COUNT + 1, {}) as Dictionary).get("rooms", []) as Array).size(),
		"logical_combat_room_count": _rooms.size() - 2,
		"combat_room_size": Vector2(
			TOWER_GEOMETRY.COMBAT_ROOM_SIZE_M,
			TOWER_GEOMETRY.COMBAT_ROOM_SIZE_Y_M
		),
		"combat_room_grid": TOWER_GEOMETRY.COMBAT_ROOM_GRID,
		"room_corridor_gap_m": TOWER_GEOMETRY.ROOM_CORRIDOR_GAP_M,
		"combat_stair_lobby_size": Vector2(
			TOWER_GEOMETRY.COMBAT_STAIR_LOBBY_SIZE_M,
			TOWER_GEOMETRY.COMBAT_STAIR_LOBBY_SIZE_M
		),
		"boss_arena_size": Vector2(
			TOWER_GEOMETRY.BOSS_ARENA_SIZE_M,
			TOWER_GEOMETRY.BOSS_ARENA_SIZE_M
		),
		"floor_heights": floor_heights,
		"floor_height": FLOOR_HEIGHT,
		"map_size": TOWER_GEOMETRY.MAP_SIZE_M,
		"core_size": TOWER_GEOMETRY.CORE_SIZE_M,
		"grid_unit": TOWER_GEOMETRY.GRID_UNIT_M,
		"facility_grid_dimensions": Vector2i(6, 6),
		"facility_grid_tile_count": 36,
		"base_to_stair_corridor_length_m": (
			15.0
		),
		"facility_count": get_facility_count(),
		"has_base_elevator": _elevator_facility != null,
		"standalone_elevator_count": _elevator_facilities_by_floor.size(),
		"level_elevator_count": 1 if _elevator_facilities_by_floor.has(95) else 0,
		"level_elevator_floor": 95 if _elevator_facilities_by_floor.has(95) else -1,
		"elevator_facilities_are_room_content": false,
		"elevator_access_rooms": _elevator_access_room_by_floor.duplicate(),
		"unlocked_elevator_floors": _sorted_unlocked_elevator_floors(),
		"vertical_connector_count": vertical_connector_count,
		"descent_sides": _descent_side_sequence.duplicate(),
		"support_floor_count": support_floor_count,
		"rendered_floor_count": rendered_floor_count,
		"protected_floor_patch_stage_count": protected_floor_patch_stage_count,
		"protected_floor_patch_tile_count": protected_floor_patch_tile_count,
		"protected_floor_patch_indices": protected_floor_patch_indices,
		"protected_floor_patch_center": _protected_floor_patch_center,
		"loaded_floor_count": _loaded_floor_indices.size(),
		"loaded_floor_indices": _loaded_floor_indices.duplicate(),
		"floor_visibility_poll_count": _floor_visibility_poll_count,
		"floor_visibility_apply_count": _floor_visibility_apply_count,
		"floor_visibility_runtime_state_read": "o1_stream_state",
		"floor_generation_mode": "arrival_gate_atomic_floor_bundle",
		"planned_floor_count": _planned_floor_indices.size(),
		"planned_floor_indices": _planned_floor_indices.duplicate(),
		"instantiated_room_count": _rooms.size(),
		"last_bundle_room_count": _last_bundle_room_count,
		"last_bundle_corridor_count": _last_bundle_corridor_count,
		"floor_seed_gate_count": _floor_seed_gate_edges.size(),
		"floor_seed_gate_edges": _floor_seed_gate_edges.duplicate(),
		"door_function_counts": _door_function_counts(),
		"door_function_taxonomy": [
			"base_transit", "floor_arrival", "room_progression",
			"boss_descent", "airlock_exit", "vertical_transit",
		],
		"generated_floor_count": _generated_floor_indices.size(),
		"generated_floor_indices": _generated_floor_indices.duplicate(),
		"floor_plan_commit_reasons": _floor_plan_commit_reasons.duplicate(),
		"floor_layout_plan_valid": _floor_layout_plan_conflicts.is_empty(),
		"floor_layout_plan_conflicts": _floor_layout_plan_conflicts.duplicate(),
		"stair_plan_reservations": {
			"north": _stair_plan_rect("north"),
			"south": _stair_plan_rect("south"),
			"west": _stair_plan_rect("west"),
			"east": _stair_plan_rect("east"),
		},
		"floor_stages": floor_stage_snapshots,
		"closed_door_count": closed_door_count,
		"visible_room_ids": visible_room_ids,
		"visible_room_floor_indices": visible_room_floor_indices,
		"current_room_id": _current_room_id,
		"return_scene_path": return_scene_path,
		"stair_surface_snap_count": _stair_surface_snap_count,
		"stair_surface_snap_enabled": false,
		"stair_support_surface_count": _stair_support_surface_count,
		"stair_support_mode": "imported_walkable_mesh_colliders",
		"camera_height_m": (
			_camera_profile_height_current_m
			+ _camera_lift_current_m
			- _camera_stair_slab_drop_current_m
		),
		"camera_base_height_m": _camera_profile_height_current_m,
		"camera_default_distance_offset_m": _camera_default_distance_offset_m(),
		"camera_profile_active": _camera_profile_active,
		"camera_profile_id": _current_camera_profile_id(),
		"camera_profile_height_target_m": _camera_profile_height_target_m,
		"camera_profile_trailing_target_m": _camera_profile_trailing_target_m,
		"camera_profile_yaw_current_deg": _camera_profile_yaw_current_deg,
		"camera_profile_yaw_target_deg": _camera_profile_yaw_target_deg,
		"camera_lift_current_m": _camera_lift_current_m,
		"camera_lift_target_m": _camera_lift_target_m,
		"camera_lift_max_m": CAMERA_LOWER_WALL_LIFT_MAX_M,
		"camera_trailing_current_m": _camera_trailing_current_m,
		"camera_trailing_target_m": _camera_trailing_target_m,
		"camera_trailing_min_m": CAMERA_LOWER_WALL_MIN_TRAILING_M,
		"camera_lower_wall_enabled": is_south_wall_camera_enabled(),
		"camera_lower_wall_detected": _camera_lower_wall_detected,
		"camera_lower_wall_distance_m": _camera_lower_wall_distance_m,
		"camera_lower_wall_probe_height_m": CAMERA_LOWER_WALL_PROBE_HEIGHT_M,
		"camera_lower_wall_probe_start_m": CAMERA_LOWER_WALL_PROBE_START_M,
		"camera_lower_wall_probe_length_m": CAMERA_LOWER_WALL_PROBE_LENGTH_M,
		"camera_lower_wall_retract_trigger_m": _camera_lower_wall_retract_trigger_m(),
		"camera_lower_wall_retract_active": _camera_lower_wall_retract_active,
		"camera_lower_wall_retract_exit_m": _camera_lower_wall_retract_trigger_m() + CAMERA_LOWER_WALL_RETRACT_EXIT_MARGIN_M,
		"camera_wall_look_blocked_direction": _camera_wall_look_direction,
		"camera_collision_mode": "lower_wall_lift_and_retract_arc",
		"camera_stair_slab_mode": "tagged_upper_lower_flight_vertical_clamp",
		"camera_stair_slab_detected": _camera_stair_slab_detected,
		"camera_stair_slab_clearance_height_m": _camera_stair_slab_clearance_height_m,
		"camera_stair_slab_drop_current_m": _camera_stair_slab_drop_current_m,
		"camera_stair_slab_drop_target_m": _camera_stair_slab_drop_target_m,
		"camera_trailing_offset_m": _camera_trailing_current_m,
		"camera_planar_offset": Vector3(
			0.0,
			0.0,
			_camera_trailing_current_m
		),
		"camera_desired_trailing_offset_m": _camera_default_local_position().z,
		"camera_look_height_m": CAMERA_LOOK_HEIGHT_M,
		"camera_look_ahead_m": CAMERA_LOOK_AHEAD_M,
		"camera_fov_deg": CAMERA_FOV_DEG,
		"camera_collision_adjusted": (
			_camera_lift_current_m > 0.01
			or _camera_stair_slab_drop_current_m > 0.01
		),
		"camera_collision_enabled": true,
		"camera_fixed_pose": false,
		"camera_horizontal_pose_fixed": player.camera_feedback.look_offset.is_zero_approx(),
		"camera_look_offset": player.camera_feedback.look_offset,
		"camera_look_max_m": player.camera_feedback.LOOK_MAX_M,
		"camera_yaw_locked": true,
		"camera_floor_cutaway_enabled": false,
		"camera_cutaway_mode": "occluded_player_silhouette",
		"camera_cutaway_count": 0,
		"camera_hidden_wall_count": 0,
		"camera_occlusion_silhouette_enabled": true,
		"camera_occluded_player": _player_occluded,
		"camera_occlusion_blocked_ray_count": _camera_blocked_ray_count,
		"camera_probe_mode": "adaptive_60hz_moving_30hz_idle",
		"camera_probe_interval_s": _camera_probe_interval_s,
		"camera_probe_refresh_count": _camera_probe_refresh_count,
		"camera_silhouette_mesh_count": _player_occlusion_meshes.size(),
		"camera_near_fade_candidate_count": 0,
		"camera_near_faded_mesh_count": 0,
		"camera_near_fade_alpha": 1.0,
		"camera_wall_material_mutation_enabled": false,
		"camera_door_bypass_active": false,
		"camera_door_bypass_half_width_m": 0.0,
		"camera_door_bypass_half_depth_m": 0.0,
		"camera_door_bypass_node_count": 0,
		"vertical_arrival_gate_count": _vertical_arrival_open.size(),
		"vertical_arrival_open_count": vertical_arrival_open_count,
		"boss_descent_gate_count": _boss_descent_gate_edges.size(),
		"boss_descent_key_count": _boss_descent_key_count,
		"airlock_front_gate_count": _airlock_front_edges.size(),
		"airlock_warning_active": _airlock_warning_overlay != null and is_instance_valid(_airlock_warning_overlay),
		"unloaded_segment_floor_indices": _unloaded_segment_floor_indices.duplicate(),
		"last_unloaded_room_count": _last_unloaded_room_count,
		"last_destroyed_world_loot_count": _last_destroyed_world_loot_count,
		"stair_arrival_interaction_distance_m": STAIR_ARRIVAL_INTERACTION_DISTANCE_M,
		"physical_occlusion_only": true,
		"transition_edge": _active_transition_edge,
		"transition_upper_floor": _transition_upper_floor,
		"transition_lower_floor": _transition_lower_floor,
		"transition_progress": _transition_progress,
		"atmosphere": (
			_atmosphere.call("get_snapshot")
			if _atmosphere != null
			else {}
		),
		"stair_geometry_m": {
			"door_clear_width": TOWER_GEOMETRY.DOOR_CLEAR_WIDTH_M,
			"door_clear_height": TOWER_GEOMETRY.DOOR_CLEAR_HEIGHT_M,
			"passage_width": STAIR_WIDTH,
			"approach_outset": TOWER_GEOMETRY.APPROACH_OUTSET_M,
			"run_length": STAIR_RUN,
			"lane_center_spacing": STAIR_LANE_SPACING,
			"guard_end_clearance": TOWER_GEOMETRY.GUARD_END_CLEARANCE_M,
			"floor_thickness": TOWER_GEOMETRY.FLOOR_THICKNESS_M,
		},
	}


func _expedition_return_label() -> String:
	return "塔3天台" if _expedition_entry_source == ExpeditionEntryContext.TOWER03 else "99F基地"


func _request_expedition_return(reason: String) -> int:
	return GameEntryFlow.request_gameplay_entry(reason, GameEntryFlow.SPAWN_TOWER03_ROOFTOP if _expedition_entry_source == ExpeditionEntryContext.TOWER03 else GameEntryFlow.SPAWN_BASE_99F)


func _request_return_entry_context(success: bool) -> int:
	if not is_expedition():
		return super(success)
	return _request_expedition_return(GameEntryFlow.REASON_SUCCESSFUL_RETURN_99F if success else GameEntryFlow.REASON_DEATH_RETURN_99F)


func _build_settlement_return_checkpoint(include_insurance := false) -> Dictionary:
	var marker := super(include_insurance)
	if is_expedition() and _expedition_entry_source == ExpeditionEntryContext.TOWER03:
		marker.merge(ExpeditionEntryContext.return_marker(_expedition_entry_source), true)
		marker["special_items"] = player.get_special_item_controller().export_state()
	return marker


func build_runtime_save_snapshot() -> Dictionary:
	# 异步装配中途外部请求存档时只提供上一次完整的边界，避免把半层记录写入存档。
	if not _arrival_gate_checkpoint.is_empty():
		return _arrival_gate_checkpoint.duplicate(true)
	var snapshot := super()
	if snapshot.is_empty():
		return snapshot
	if is_expedition():
		snapshot[ExpeditionEntryContext.SOURCE_KEY] = _expedition_entry_source
	elif _returning_to_tower03 and player != null and ExpeditionEntryContext.is_on_tower03(player.position):
		snapshot[ExpeditionEntryContext.RETURN_KEY] = ExpeditionEntryContext.TOWER03
		snapshot["scope"] = "base"
		snapshot["current_room_id"] = "start"
		snapshot["current_floor_index"] = 0
	if not _main_story_auto_extraction.is_empty():
		snapshot[MAIN_STORY_EXTRACTION_KEY] = _main_story_auto_extraction.duplicate(true)
	return snapshot


func _restore_carried_ownership(snapshot: Dictionary, restore_location := true) -> void:
	# 延迟恢复携带物不能覆盖已经选定的塔3出生点。
	if not is_expedition() and _returning_to_tower03:
		super(snapshot, false)
		player.global_position = ExpeditionEntryContext.TOWER03_SPAWN
		player.velocity = Vector3.ZERO
		_current_room_id = "start"
		_authoritative_floor_index = 0
		_refresh_physical_location_authority(true)
	else:
		super(snapshot, restore_location)


func _death_return_location_text() -> String:
	return "塔3天台门前" if is_expedition() and _expedition_entry_source == ExpeditionEntryContext.TOWER03 else super()


func _death_return_button_text() -> String:
	return "确认结算并返回塔3天台" if is_expedition() and _expedition_entry_source == ExpeditionEntryContext.TOWER03 else super()



# ---------------------------------------------------------------------------
# Expedition 02 hospital whitebox runtime bridge. State is always derived from
# the current plan, never from an asset id or a hard-coded room key.
# ---------------------------------------------------------------------------
func _expedition_declared_display_floors() -> Array[int]:
	var rows: Array[int] = []
	if not is_expedition():
		return rows
	var source := LevelPlanLoader.load_level_plan(get_expedition_level_id())
	for entry in LevelPlanLoader.list_floors(source):
		var number := int(entry.get("floor_number", 0))
		if number != 0:
			rows.append(number)
	return rows


func _expedition_supports_display_floor_switch() -> bool:
	return _expedition_declared_display_floors().size() > 1


func _select_expedition_display_floor() -> void:
	var rows := _expedition_declared_display_floors()
	if rows.is_empty():
		_expedition_display_floor_number = 0
		return
	var restored := -1
	if not _runtime_restore_snapshot.is_empty():
		var state := _runtime_restore_snapshot.get("world_state", {}) as Dictionary
		if state.has("expedition_display_floor_number"):
			restored = int(state.get("expedition_display_floor_number", rows[0]))
	if restored not in rows:
		restored = rows[0]
	_expedition_display_floor_number = restored


func _expedition_next_display_floor() -> int:
	var rows := _expedition_declared_display_floors()
	var current := rows.find(_expedition_display_floor_number)
	return rows[current + 1] if current >= 0 and current + 1 < rows.size() else -1


func _whitebox_floor_opening_rects(floor_index: int) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if not is_expedition():
		return result
	for record_value in _records:
		var record := record_value as Dictionary
		if int(record.get("floor_index", -1)) != floor_index:
			continue
		var geometry := record.get("floor_geometry", {}) as Dictionary
		if str(geometry.get("schema", "")) != "shellstorm2.floor_opening.bridge_pit.v1":
			continue
		var opening := geometry.get("opening_size_m", [0.0, 0.0]) as Array
		if opening.size() < 2:
			continue
		var width := float(opening[0])
		var depth := float(opening[1])
		var center := record.get("position", Vector3.ZERO) as Vector3
		result.append(Rect2(center.x - width * 0.5, center.z - depth * 0.5, width, depth))
	return result


func _hospital_record_for_display_floor() -> Dictionary:
	var plan := _floor_plan_snapshots.get(EXPEDITION_LAYER_INDEX, {}) as Dictionary
	if plan.is_empty():
		return {}
	for record_value in _records:
		var record := record_value as Dictionary
		if int(record.get("floor_index", -1)) == EXPEDITION_LAYER_INDEX:
			return record
	return {}


func _hospital_plan_theme() -> Dictionary:
	var plan := _floor_plan_snapshots.get(EXPEDITION_LAYER_INDEX, {}) as Dictionary
	return plan.get("lighting_theme", {}) as Dictionary


func _color_from_theme(value: Variant, fallback: Color) -> Color:
	if value is Color:
		return value as Color
	if value is Array and (value as Array).size() >= 3:
		return Color(float((value as Array)[0]), float((value as Array)[1]), float((value as Array)[2]), 1.0)
	return fallback


func _install_hospital_whitebox_lighting() -> void:
	if not is_expedition() or _expedition_declared_display_floors().is_empty():
		return
	# Only a data-declared theme drives the environment; absent means legacy layout.
	var theme := _hospital_plan_theme()
	if theme.is_empty() or world_environment == null or world_environment.environment == null:
		return
	_apply_hospital_floor_environment()
	_schedule_hospital_environment_refresh()
	if has_meta("ward_scene_dir") and player != null and not is_instance_valid(_ward_light_rig):
		_ward_light_rig = preload("res://src/world3d/WardLighting3D.gd").install_focus(player)


func _schedule_hospital_environment_refresh() -> void:
	# Once more after every scene node _ready; atmosphere may settle during bootstrap.
	if is_inside_tree():
		get_tree().process_frame.connect(_apply_hospital_floor_environment, CONNECT_ONE_SHOT)


func _apply_hospital_floor_environment() -> void:
	if not is_inside_tree() or world_environment == null or world_environment.environment == null:
		return
	var theme := _hospital_plan_theme()
	if theme.is_empty():
		return
	if has_meta("ward_scene_dir"):
		theme = theme.duplicate()
		theme["sun_energy"] = 0.0
		theme["ambient_color"] = Color("80cedd")
		theme["ambient_energy"] = 0.16
		world_environment.environment.glow_intensity = 0.13
		world_environment.environment.glow_hdr_threshold = 1.65
	if _atmosphere != null and _atmosphere.has_method("set_scene_lighting_override"):
		_atmosphere.call("set_scene_lighting_override", theme)
		return
	var environment := world_environment.environment
	var ambient := _color_from_theme(theme.get("ambient_color"), Color(0.18, 0.22, 0.26))
	var fog := _color_from_theme(theme.get("fog_color"), Color(0.11, 0.14, 0.17))
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.012, 0.016, 0.022)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = ambient
	environment.ambient_light_energy = float(theme.get("ambient_energy", 0.085))
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.16
	environment.fog_enabled = true
	environment.fog_light_color = fog
	environment.fog_light_energy = 0.13
	environment.fog_density = float(theme.get("fog_density", 0.018))
	if key_light != null:
		key_light.light_color = _color_from_theme(theme.get("sun_color"), Color(0.70, 0.82, 0.92))
		key_light.light_energy = float(theme.get("sun_energy", 0.16))
	# This is a local floor seal in addition to the scene key light. It stays inside
	# the hospital shell and is overridden if a future floor declares its own theme.
	if _atmosphere != null and _atmosphere.has_method("set_expedition_dark_distant"):
		_atmosphere.call("set_expedition_dark_distant", false)


func _update_hospital_whitebox_runtime(delta: float) -> void:
	if is_instance_valid(_ward_light_rig):
		_ward_light_rig.global_position = player.global_position
	if not is_expedition() or _expedition_declared_display_floors().is_empty():
		return
	for room_value in _room_by_id.values():
		var room := room_value as DungeonRoom3D
		if room != null and is_instance_valid(room) and room.has_method("_process_hospital_light_flicker"):
			# Only streamed rooms animate; background shells remain settled.
			if room.is_streamed():
				room.call("_process_hospital_light_flicker", delta)
	# The stair-exit room is not a normal combat objective: walk into it and
	# hand off through the project's standard loading screen.
	_handle_hospital_stair_exit()


func _handle_hospital_stair_exit() -> void:
	if _expedition_display_floor_transitioning or _expedition_loading_active or _completed or player == null:
		return
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null:
		return
	var record := _find_record(room.room_id)
	if str(record.get("room_role", "")) == "stair_exit":
		var next_floor := _expedition_next_display_floor()
		_begin_hospital_floor_transition(next_floor)


func _ensure_expedition02_gameplay() -> void:
	if not gameplay_controllers_enabled or not is_inside_tree():
		return
	if (
		not is_expedition() or get_expedition_level_id() != "expedition_02"
		or _expedition_loading_active
	):
		return
	if not has_node("Expedition02Wayfinding"):
		var signs := preload("res://src/world3d/Expedition02Wayfinding3D.gd").new()
		signs.name = "Expedition02Wayfinding"
		add_child(signs)
		signs.setup(self, _expedition_display_floor_number)
	if _expedition_display_floor_number in [1, 2]:
		if not is_instance_valid(_expedition02_lower_gameplay):
			_expedition02_lower_gameplay = EXP02_LOWER_GAMEPLAY_SCRIPT.new()
			_expedition02_lower_gameplay.name = "Expedition02LowerGameplay"
			add_child(_expedition02_lower_gameplay)
			_expedition02_lower_gameplay.setup(self, _expedition_display_floor_number)
		return
	if _expedition_display_floor_number != 3 or is_instance_valid(_expedition02_floor3_gameplay):
		return
	var controller = EXP02_FLOOR3_GAMEPLAY_SCRIPT.new()
	if controller == null:
		return
	controller.name = "Expedition02Floor3Gameplay"
	add_child(controller)
	_expedition02_floor3_gameplay = controller
	controller.setup(self)


func get_expedition02_lower_gameplay():
	return _expedition02_lower_gameplay if is_instance_valid(_expedition02_lower_gameplay) else null


func get_expedition02_floor3_gameplay():
	return _expedition02_floor3_gameplay if is_instance_valid(_expedition02_floor3_gameplay) else null


func _hospital_safe_player_position() -> Vector3:
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room != null and not room._is_bridge_pit_geometry():
		return room.global_position + Vector3(0.0, 0.12, 0.0)
	if room == null:
		return Vector3(0, 0.12, 0)
	var local := room.to_local(player.global_position)
	var geometry := room.floor_geometry
	var half_width := float(geometry.get("deck_width_m", 10.0)) * 0.5
	var deck_axis := str(geometry.get("deck_axis", "z"))
	if deck_axis == "x":
		local.x = clampf(local.x, -20.0, 20.0)
		local.z = clampf(local.z, -half_width + 1.1, half_width - 1.1)
		if absf(local.x) < 16.2:
			local.x = -16.2 if local.x < 0.0 else 16.2
	else:
		local.x = clampf(local.x, -half_width + 1.1, half_width - 1.1)
		local.z = clampf(local.z, -20.0, 20.0)
		if absf(local.z) < 16.2:
			local.z = -16.2 if local.z < 0.0 else 16.2
	local.y = 0.0
	return room.to_global(local) + Vector3(0.0, 0.15, 0.0)


func _update_expedition_pit_recovery() -> void:
	if not is_expedition() or _expedition_declared_display_floors().is_empty():
		return
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null or not room._is_bridge_pit_geometry():
		return
	if (player.global_position - room.global_position).y < -9.5:
		player.global_position = _hospital_safe_player_position()
		player.velocity = Vector3.ZERO


func _begin_hospital_floor_transition(next_floor: int) -> void:
	if next_floor < 0 or _expedition_display_floor_transitioning:
		return
	_expedition_display_floor_transitioning = true
	set_scripted_input_hold(true, true, "expedition_descent")
	var seed_value := run_seed
	var rotation := _expedition_rotation_for_checkpoint({})
	var next_plan := FLOOR_PLAN_GENERATOR.generate_from_level_plan(get_expedition_level_id(), next_floor, seed_value, rotation)
	if next_plan.is_empty() or not bool(next_plan.get("valid", false)):
		_expedition_display_floor_transitioning = false
		set_scripted_input_hold(false, true, "expedition_descent")
		status_label.text = "下一层读取失败，请重试。"
		return
	var next_layout := str(next_plan.get("layout_id", ""))
	var carried := build_runtime_save_snapshot()
	var next_snapshot := carried.duplicate(true)
	next_snapshot.erase(Dungeon3D.MISSION_OPERATIONS_DEPARTURE_CARRY_KEY)
	next_snapshot.erase(Dungeon3D.SUCCESSFUL_EXTRACTION_CARRY_KEY)
	next_snapshot["current_floor_index"] = EXPEDITION_LAYER_INDEX
	next_snapshot["current_room_id"] = "start"
	next_snapshot["player_position"] = []
	next_snapshot["player_rotation_y"] = 0.0
	next_snapshot["edge_states"] = {}
	next_snapshot["run_seed"] = seed_value
	next_snapshot["run_id"] = _run_id
	next_snapshot["runtime_map_id"] = get_runtime_map_id()
	next_snapshot["world_restore_failed"] = false
	next_snapshot["layout_id"] = next_layout
	var world_state := next_snapshot.get("world_state", {}) as Dictionary
	world_state["schema"] = "tower_world_state_v1"
	world_state["committed_floor_indices"] = [EXPEDITION_LAYER_INDEX]
	world_state["floor_layout_ids"] = {str(EXPEDITION_LAYER_INDEX): next_layout}
	world_state["segment_runtime_state"] = {}
	world_state["room_progress"] = {}
	world_state["vertical_arrival_open"] = {}
	world_state["initial_loop_gate_armed"] = false
	world_state["initial_loop_gate_sealed"] = false
	world_state["unloaded_segment_floor_indices"] = []
	world_state["narrative_spawned_keys"] = {}
	world_state["room_encounter_flow"] = {"fired": {}, "active": {}, "sealed": {}, "completed_history": [], "event_resolved": {}}
	world_state["encounter_events"] = {"schema_version": 1, "next_instance_number": 1, "instances": []}
	world_state["roaming_elite"] = {}
	world_state["expedition_display_floor_number"] = next_floor
	world_state.erase("expedition_global_rotation_deg")
	next_snapshot["world_state"] = world_state
	# Drop any queued write from the old floor before replacing the checkpoint.
	if BaseManager != null:
		if BaseManager.has_method("unregister_runtime_checkpoint_provider"):
			BaseManager.unregister_runtime_checkpoint_provider(self, false)
		if not BaseManager.set_active_run_checkpoint(next_snapshot, "expedition_descent"):
			_expedition_display_floor_transitioning = false
			set_scripted_input_hold(false, true, "expedition_descent")
			if BaseManager.has_method("register_runtime_checkpoint_provider"):
				BaseManager.register_runtime_checkpoint_provider(self)
			status_label.text = "楼层切换存档失败，请重试。"
			return
	var level_id := get_expedition_level_id()
	if not GameDesignConfig.select_expedition_level(level_id):
		push_error("Expedition02: cannot select floor destination")
		return
	GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_MISSION_OPERATIONS_TELEPORT)
	get_tree().paused = false
	if get_tree().change_scene_to_file("res://scenes/ExpeditionLoadingScreen.tscn") != OK:
		push_error("Expedition02: loading scene unavailable")
