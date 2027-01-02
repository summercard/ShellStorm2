class_name Dungeon3D
extends Node3D
## 四主题关卡共用的 3D 运行时。MapThemeProfile 保留原玩法配方，DungeonTheme3D 负责空间美术；
## 随机地图、房间内容、敌人、撤离和结算只有这一套实现。

const EQUIPMENT_TRANSACTION_SERVICE = preload("res://src/game/EquipmentTransactionService.gd")
const ROOM_GRAPH_RUNTIME_SCRIPT = preload("res://src/world3d/RoomGraphRuntime.gd")
const RUN_PERSISTENCE_SERVICE = preload("res://src/world3d/RunPersistenceService.gd")
const HUD_PRESENTER_SCRIPT = preload("res://src/ui/HUDPresenter3D.gd")
const RUNTIME_REWARD_COORDINATOR_SCRIPT = preload("res://src/rewards/RuntimeRewardCoordinator.gd")
const REWARD_SINK_SCRIPT = preload("res://src/rewards/RewardSink.gd")
const RUN_MERCHANT_SERVICE_SCRIPT = preload("res://src/game/RunMerchantService.gd")
const FATE_ECONOMY_SERVICE_SCRIPT = preload("res://src/game/FateEconomyService.gd")
const CLEAR_DROP_SERVICE_SCRIPT = preload("res://src/game/ClearDropService.gd")
const SPAWN_BOX_CATALOG_SCRIPT = preload("res://src/map/SpawnBoxCatalog.gd")
const ENCOUNTER_EVENT_DIRECTOR_SCRIPT = preload("res://src/world3d/EncounterEventDirector3D.gd")
const ENCOUNTER_EVENT_HOST_SCRIPT = preload("res://src/world3d/EncounterEventHost3D.gd")
## `encounter.trigger` 单值/数组归一化。直接 `as Dictionary` 读数组会静默得空字典，
## 表现是「触发区消失、房间永不接敌、且不报错」—— 见该脚本头注释。
const ENCOUNTER_TRIGGER_SPEC = preload("res://src/map/EncounterTriggerSpec.gd")


const AVATAR_CUSTOMIZATION_PERSISTENCE = preload(
	"res://src/player3d/customization/AvatarCustomizationPersistence.gd"
)

signal generation_completed(snapshot: Dictionary)
signal run_completed(success: bool, summary: Dictionary)
signal kill_recorded()
signal room_cleared(room_data)
## 本房**首领已阵亡**。与 `room_cleared` 刻意分开：后者还要求增援与波次全清。
## 需要的场合（Boss房02 竞技场门控「Boss 一死就开闸」）只认这条。
signal room_boss_defeated(room_id: String)
signal room_entered(room_data)
signal backpack_equipment_changed(snapshot: Dictionary)
signal encounter_event_started(snapshot: Dictionary)
signal encounter_event_stage_started(snapshot: Dictionary, stage_index: int)
signal encounter_event_finished(snapshot: Dictionary)

const ROOM_SCENE: PackedScene = preload("res://assets/art/environments/dungeon_3d/env_dungeon_runtime_kit_top3d.tscn")
const ENEMY_SCENE: PackedScene = preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const EXTRACTION_SCENE: PackedScene = preload("res://assets/art/props/dungeon_3d/prp_extraction_beacon_root_top3d.tscn")
## 房间钥匙脚本仅保留旧快照兼容，不再由运行时实例化。
## 传送支线管理器（支线秘密房间设计）。只在房表声明了 `secret_site` 的关卡上实例化。
const SECRET_BRANCH_SCRIPT := preload("res://src/world3d/SecretBranch3D.gd")
## 子图房型表走 L3 加载器（与生成器/校验器同一份读取口径，不另写文件解析）。
const LEVEL_PLAN_LOADER := preload("res://src/map/LevelPlanLoader.gd")
const GROUND_LOOT_SCRIPT := preload("res://src/world3d/GroundLootPickup3D.gd")
const FATE_CARD_DROP_SCRIPT := preload("res://src/world3d/FateCardDropPickup3D.gd")
const CHEST_REWARD_SERVICE_SCRIPT := preload("res://src/rewards/ChestRewardService.gd")
const ELITE_RENT_TRANSFER_SCRIPT := preload("res://src/world3d/EliteRentTransfer3D.gd")
const WORKBENCH_SCENE: PackedScene = preload("res://scenes/WorkbenchPanel.tscn")
const WEAPON_PRESENTATION_SCENE: PackedScene = preload("res://scenes/WeaponAssemblyTreePanel.tscn")
const CORRIDOR_FLOOR_PREFAB: PackedScene = preload("res://assets/art/props/dungeon_3d/prp_corridor_floor_segment.tscn")
const CORRIDOR_WALL_PREFAB: PackedScene = preload("res://assets/art/props/dungeon_3d/prp_corridor_wall_segment.tscn")
const CORRIDOR_CEILING_PREFAB: PackedScene = preload("res://assets/art/props/dungeon_3d/prp_corridor_ceiling_segment.tscn")
const CORRIDOR_STAIR_TREAD_PREFAB: PackedScene = preload("res://assets/art/props/dungeon_3d/prp_corridor_stair_tread.tscn")
const CODE_HUD_GLYPH_SCRIPT := preload("res://src/ui/CodeHUDGlyph.gd")
const ITEM_MODEL_ICON_SCENE: PackedScene = preload("res://assets/art/ui/inventory_3d/ui_item_model_icon_root.tscn")
const HUD_RELOAD_RING_SCRIPT := preload("res://src/ui/HudReloadRing.gd")
const ENCOUNTER_COUNTDOWN_RING_SCRIPT := preload("res://src/ui/EncounterCountdownRing.gd")
const ENCOUNTER_ALERT_OVERLAY_SCRIPT := preload("res://src/ui/EncounterAlertOverlay.gd")
## —— 玩家血条反馈三件（2026-11-10 主人要求）——
## 血条底纹槽（斜杆 + 横向位移）、回血补条、翻滚冷却环。三者都是**只画不收数**的 Control：
## 生命值仍只由 `Player3D` 拥有，冷却仍只由 `Player3D.dash_cooldown_timer` 拥有。
const HUD_HEALTH_BAR_TRACK_SCRIPT := preload("res://src/ui/HudHealthBarTrack.gd")
## 血条结构层（**2026-12-02 主人要求④**：血条太简陋）。外框 + 25% 刻度 + 受光线 + 端帽，
## 全部由 `_draw` 画在既有矩形内 —— 不新增背板、不改锚框、不参与血量口径。
const HUD_HEALTH_BAR_TRIM_SCRIPT := preload("res://src/ui/HudHealthBarTrim.gd")
const HUD_HEALTH_BAR_HEAL_SCRIPT := preload("res://src/ui/HudHealthBarHeal.gd")
const HUD_DASH_RING_SCRIPT := preload("res://src/ui/HudDashCooldownRing.gd")
## —— HUD 遭遇倒计时环（2026-10-16，业主标注放右上角）——
## 外径取 108 设计 px（×HUD_UI_SCALE ⇒ 86.4 canvas px）：
## 圆心那行 `M:SS` 用的是与右下金币读数**同一个**字号（26×0.8≈21 px），
## 环再小一圈就会让 5 个字符贴到环带上。
const ENCOUNTER_COUNTDOWN_RING_DIAMETER_DESIGN := 108.0
const FATE_CARD_FEEDBACK_SCRIPT := preload("res://src/ui/FateCardFeedback.gd")
const HUD_UI_SCALE := 0.80
## —— HUD 换弹环（2026-10-15：从武器图标迁到角色右下侧）——
## 继续复用 2D HudReloadRing；退役的世界环 RELOAD_RING_IN_WORLD 保持 false。
## 新标注圈约 24×25 屏幕像素。1280×720 基准取外径 25 canvas px，
## 尺寸与偏移仍统一写成「设计 px × HUD_UI_SCALE」，随 HUD/stretch 同比例缩放。
const HUD_RELOAD_RING_OUTER_DIAMETER_DESIGN := 31.25
## 相对角色脚底投影点：基准屏幕右 34 px、下 10 px，让环位于角色身侧而不盖住模型。
## 相机投影决定锚点，偏移只决定身侧位置；不硬编码标注图的绝对圈心。
const HUD_RELOAD_RING_CHARACTER_OFFSET_DESIGN := Vector2(42.5, 12.5)
##
## 武器图标「弹一下」：时长与峰值放大倍率。主人要求「枪械的图标要放大缩小的弹一下」。
## 0.42 s 比一次换弹（2 s 上下）短一档 —— 它标的是"扣下换弹键"那一下，不是整个装填过程。
const HUD_WEAPON_ICON_POP_DURATION := 0.42
const HUD_WEAPON_ICON_POP_PEAK := 0.30
## 弹跳曲线三段在归一化时间轴上的宽度，**三者之和必须 = 1.0**（`hud_weapon_icon_pop_scale`
## 的 else 分支就是按这个前提写的）：起跳 22% / 回落 40% / 收尾 38%。
## 高峰落在 t ≈ 0.22 × 0.42 s ≈ 0.09 s —— "扣下换弹键"那一下的即时反馈。
const HUD_WEAPON_ICON_POP_RISE_SPAN := 0.22
const HUD_WEAPON_ICON_POP_FALL_SPAN := 0.40
const HUD_WEAPON_ICON_POP_SETTLE_SPAN := 0.38
const EXTRACTION_MID_PROGRESS := 0.36
const EXTRACTION_FINAL_PROGRESS := 0.70
const ENEMY_PREACTIVATION_RANGE := 38.0
const ENEMY_PREACTIVATION_INTERVAL := 0.12
const ROOM_WAVE_INTERMISSION_SECONDS := 2.0
const PREPLACED_BUDGET_MIN_ACTORS := 13
const PREPLACED_ACTORS_PER_FRAME := 3
# 仅缓存从未进树、未配置的普通敌人实例。宿主总量封顶，全部相邻房间共用。
const PREPLACED_RESERVE_LIMIT := 15
const PREPLACED_RESERVE_USEC := 1000
const PREPLACED_RETRY_MSEC := 200
const HOSTILE_ROOM_TYPES: Array[String] = GameDesignConfig.ROOM_TYPES_WITH_HOSTILES
const ENEMY_FILL_ATTEMPT_LIMIT := 4
## —— 地面掉落的散布（业主 2026-09-29：原来的落点太集中，但要散得开又不能不进墙）——
## 半径曲线按「等面积」取 sqrt：落点铺满圆面，而不是件数越多越往外稀、中心却空一圈。
## 外半径随件数按 sqrt 抬：`r_max = clamp(单件基准半径 × sqrt(件数), 下限, 上限)`。
## 掉落散布使用以落点为中心的方形范围，而不是无限扩大的圆。
## `LOOT_SCATTER_HALF_EXTENT_M = 1.0` 表示 X/Z 各自 [-1.0m, +1.0m]，
## 即总范围 2m × 2m；后续可在 Inspector 内把它调小，但不会超过设计上限。
@export_range(0.5, 1.0, 0.05) var loot_scatter_half_extent_m: float = 1.0
const LOOT_SCATTER_HALF_EXTENT_M := 1.0
const LOOT_SCATTER_MIN_RADIUS_M := 0.30
## 黄金角：逐件错开、件数少时也不会连成一条同向螺旋线。
const LOOT_SCATTER_GOLDEN_ANGLE := 2.399963
## 落点水平净空：贴地后在这个高度上用这个半径探一次，撞到层 1 的墙/家具就换候选点。
## 高度取 0.45 m（矮于台面、高于地面），半径取 0.30 m（略大于掉落物自身半径）。
## 单件家具贴脸时最多退到原点附近 —— 宁可挤，不可塞进墙里。
const LOOT_SCATTER_CLEARANCE_HEIGHT_M := 0.45
const LOOT_SCATTER_CLEARANCE_RADIUS_M := 0.30
## 候选点被占时按这个比例向原点方向收缩重试。
const LOOT_SCATTER_FALLBACK_SHRINK := [0.66, 0.33]
## 宝箱奖励专用外围环带：排除箱体及箱体近身区域，避免物品继续堆在绿框内。
## 这些值只作用于 `presentation_context.mode == "chest_arc"`，普通掉落不变。
const CHEST_SCATTER_INNER_RADIUS_M := 1.75
const CHEST_SCATTER_OUTER_RADIUS_M := 3.80
const CHEST_SCATTER_MIN_PAIR_DISTANCE_M := 0.88
const CHEST_SCATTER_MAX_CANDIDATE_ATTEMPTS := 28
const CHEST_SCATTER_CLEARANCE_RADIUS_M := 0.34
const CHEST_SCATTER_CLEARANCE_HEIGHT_M := 0.52
const CHEST_SPAWN_ROLL_VECTOR := Vector3(1.45, 0.72, 0.90)

## —— 易碎陈设破碎掉币（设计 r7，2026-11-02）——
## 单件 · 单次 · 独立同分布。业主要求演进：8% → 60%（因当时未实现、误以为概率太小）→ **10%**（手感确认后收回）。
## ⚠ 体量口径：远征03 现有 535 件，全清期望 535 × 0.10 × 5.5 ≈ **294 枚**，
##    是同层怪物掉落（约 61 枚）的 4.8 倍。业主指定的手感值，不是经济基准线；
##    要再调只需改本常量或关卡 `interactive_clutter.coin_drop_chance`，不动一行逻辑。
const CLUTTER_COIN_DROP_CHANCE := 0.1
const CLUTTER_COIN_DROP_MIN := 1
const CLUTTER_COIN_DROP_MAX := 10
## 落地稳定后再锁这么久才能捡。总不可拾取 = 弹跳动画 0.81 s（在
## `GroundLootPickup3D` 内部实算）+ 本值。⛔ 不许把 0.81 抄到这里相加 —— 那是第二处真源。
const CLUTTER_COIN_PICKUP_LOCKOUT_S := 0.5
## 「原地」= 破碎点邻域，不是散布：水平偏移上限 0.30 m，避免金币正压在碎片堆中心被遮住。
const CLUTTER_COIN_OFFSET_RADIUS_M := 0.30
const MINIMAP_RUNTIME_INTERVAL := 1.0 / 15.0
const OFFSCREEN_INDICATOR_SCRIPT := preload("res://src/ui/OffscreenEnemyIndicator3D.gd")
## 屏幕外怪物指示箭头的喂数节奏。比小地图快一档：相机一转，整屏的"屏幕外"就全变了。
const OFFSCREEN_INDICATOR_INTERVAL := 1.0 / 20.0
## 取数半径（米，平面距离）。最大战斗房 65×65 ⇒ 半对角线 ≈ 46 m，向上取整到 50，
## 保证"站在房中央能指到房间四角还活着的那只"；再远就跨到别的房间了，箭头会变成噪音。
## 这只是上限：真正的门是 `Enemy3D.is_runtime_ai_active()`（休眠怪不给箭头）。
const OFFSCREEN_INDICATOR_RANGE_M := 50.0
## 同层容差，沿用 `Enemy3D.activate_from_player_proximity` 的楼板口径（4.5 m）。
## 分两层楼的怪不互相指 —— 塔楼里指到上一层没有任何意义。
const OFFSCREEN_INDICATOR_FLOOR_TOLERANCE_M := 4.5
## 箭头指向的高度：怪的原点在脚底，指脚底会让箭头在透视下偏低；
## 取 0.9 m ≈ 躯干中线（小怪体高约 1.7 m），指向与肉眼看到的身体位置一致。
const OFFSCREEN_INDICATOR_TARGET_HEIGHT_M := 0.9
## HUD 血条白色延迟层只负责视觉追赶，真实生命值仍由 ProgressBar.value 立即同步。
## 速度与头顶条**同一个真源**（`Enemy3D.HEALTH_BAR_DELAY_SPEED`）—— 全游戏所有白段的
## 追赶手感必须一致，否则同一场战斗里 Boss 屏条、玩家主界面条、小怪头顶条会三种节奏。
## 2026-10-15：Boss 屏条与玩家主界面条共用这两个常量（此前只有 Boss 条一个使用者）。
const HUD_HEALTH_BAR_DELAY_SPEED := Enemy3D.HEALTH_BAR_DELAY_SPEED
const HUD_HEALTH_BAR_DELAY_COLOR := Enemy3D.HEALTH_BAR_DELAY_COLOR
## —— 玩家状态块受击震动（2026-11-10 主人要求②）——
## 主人原话：「受到攻击后，角色血条要有震动动画，很显眼。」
## 抖的是整个 `PlayerStatusBlock`（血条 + 电芯 + 翻滚环一起晃）：血条自己挂在
## `VBoxContainer` 里，容器每帧会覆盖子节点的 `position`；而状态块整体是
## `_reference_hud_root` 下的绝对锚定控件，改 `position` 不会被任何人抢回去。
const HUD_PLAYER_SHAKE_DURATION := 0.34
## 峰值位移（设计 px，×HUD_UI_SCALE ⇒ canvas px）。横向比纵向大，读成"被撞了一下"。
## 2026-11-10 实拍后上调（原 9 / 5）：状态块只有 272×104 canvas px，7 px 的位移
## 在真渲染里几乎看不出来，而主人要的是「很显眼」。现在 9.6 / 5.2 canvas px，
## 相对块宽约 3.5%，是"明显被推了一下"但仍不会撞到右侧小地图的量级。
const HUD_PLAYER_SHAKE_AMPLITUDE_X_DESIGN := 12.0
const HUD_PLAYER_SHAKE_AMPLITUDE_Y_DESIGN := 6.5
## 抖动频率（Hz）。两个不互为整数倍的分量叠加，避免看出规律的往复。
const HUD_PLAYER_SHAKE_FREQUENCY := 26.0
## 两次震动之间的最小间隔：持续伤害（电击/灼烧）会高频改血，不设间隔会一直抖。
const HUD_PLAYER_SHAKE_MIN_INTERVAL := 0.16
## 冲击瞬间的放大峰值（1.0 = 不放大）。只放大不缩小 ⇒ 不构成回弹。
const HUD_PLAYER_SHAKE_PUNCH_SCALE := 1.06
## 受击染色（与位移同一条包络）。选暖红而不是纯红：纯红会让血条自己失去层次，
## 淡淡偏暖就已经把"刚挨打"和"平时"分开了。
const HUD_PLAYER_SHAKE_TINT := Color(1.0, 0.58, 0.52, 1.0)
const HUD_PLAYER_SHAKE_TINT_STRENGTH := 0.55
## —— 翻滚冷却环（2026-11-10 主人要求①）——
## 2026-11-10 第二轮：业主原话「翻滚提示放在那个位置也太难看见了，放到左下角来」。
## 位置由左上角色状态块**改为屏幕左下角**，直径 28 → **60 设计 px**
## （×0.8 ⇒ 48 canvas px，是原来的 2.14 倍）—— 尺寸按业主截图上的红框定：
## 红框在 1242×693 截图里是 (11,627)..(64,676)，换算到 1280×720 canvas 是
## (11.3,646.2)..(66.0,696.7)，直径约 50 canvas px ⇒ 60 设计 px 正好落在框内。
## 落点设计 px (18,-86)..(78,-26)：距左 18、距底 26。
## ⚠ 左下角原本是**遭遇倒计时环**的地盘（设计 (40,-40)..(148,-148)），
## 两者在 y 646..688 会重叠 30 px —— 倒计时环已同步右移 60 设计 px 让位，
## 见 `_install_capture_countdown_ring` 的常量注释。
const HUD_DASH_RING_DIAMETER_DESIGN := 60.0
const HUD_DASH_RING_LEFT_DESIGN := 18.0
const HUD_DASH_RING_BOTTOM_DESIGN := 26.0
## 命运卡**唯一价格源**：按稀有度五档固定售价（普通/稀有/史诗/传说/禁忌）。
## 正式远征拾取入口与其它入口都只读这张表，同稀有度同价。
## 只由 `GameManager.currency`（本局金币）支付；局外总池 `BaseManager.get_extraction_points()` 永不参与。
const FATE_PRICE_BY_RARITY := [30, 60, 110, 180, 270]

## 命运经济纯服务仍持有远征参考收益与击杀统计，供稀有度解锁与核对快照使用；
## 它**不再参与任何报价**（2026-11-20 定价口径改为按稀有度固定售价）。
var _fate_economy = FATE_ECONOMY_SERVICE_SCRIPT.new()
var _fate_door_quote: Dictionary = {}
var _fate_door_offer_id := 0
## 报价用的「进度序号」。0 = 用 `_fate_door_offer_id`（门后入口的历史口径）。
## 宝箱入口必须**显式**给这个值：宝箱出现在第几间房与它是第几次报价无关，
## 拿报价次数当门序号会让 room_09 的箱子按 room_02 的价格卖卡。
var _fate_offer_price_index := 0
var _fate_door_snapshot_to_restore: Dictionary = {}
## 已被主动交互事务认领的命运卡世界凭据。只记录稳定 ID，避免同一物体重复开报价。
var _fate_pickup_claimed: Dictionary = {}
## 拟态/动画期间已冻结但尚未落地的箱内奖励，所有者是房间 detail 账。

## 清房掉落纯服务（2026-11-06）。未配置 ⇒ 不发宝箱、不发补给，房间清理逐字走原路径。
var _clear_drop_service = CLEAR_DROP_SERVICE_SCRIPT.new()
## 计划与交付分账随世界存档；缺少计划的旧局不得按新配置补发。
var _clear_drop_settled: Dictionary = {}
var _clear_drop_plans: Dictionary = {}
var _clear_drop_config: Dictionary = {}
var _clear_drop_delivery: Dictionary = {}
var _clear_chest_retry_elapsed := 0.0
## 清房后自动弹命运卡购买页的待办队列（2026-12-02）。
##
## 两种入队原因，共用一个队列、各自带倒计时：
##   · **首次弹出**：打完最后一只怪后**停 1 秒**再弹（业主 2026-12-02），
##     让「房间肃清」的反馈（击杀音、飘字、门开）先落地，别被一张全屏卡当场盖掉；
##   · **暂时性阻塞重试**：模态 / 暂停 / 弹窗正在关时按 0.5 s 再试。
## 报价索引缺失属于配置问题，重试也等不到 —— 只警告一次并出队，不然会刷满日志。
const CLEAR_FATE_OFFER_DELAY_S := 1.0
const CLEAR_FATE_OFFER_RETRY_S := 0.5
var _pending_clear_fate_offers: Array[String] = []
var _fate_preview_room_id := ""
var _fate_ui_resources := FateCardView.OfferResources.new()
## room_id -> 剩余等待秒数。与队列同进同出；缺键按 0 处理（立刻尝试）。
var _clear_fate_offer_delays: Dictionary = {}
var _flow_barks: Array = []
var _flow_barks_fired: Dictionary = {}
var _flow_bark_text := ""
var _flow_bark_first_run := false
var _wave_schedule := preload("res://src/world3d/RoomWaveSchedule.gd").new()

## 已购买卡的整体缩小倍率（业主 2026-10-14 指定 70%）。
## ⚠️ 这一档是**基准缩放**，不是悬停反馈 —— `_tween_fate_card_scale` 收到的所有 target
## 都是「相对基准的倍率」，最终尺寸 = `target × 基准`。否则 `_reset_fate_feedback()` 那句
## 「把所有卡复位到 1.0」会把已购卡的 0.70 直接冲掉。
const FATE_PURCHASED_CARD_SCALE := 0.70
## 已购卡的压暗（乘性 modulate）：整列统一乘这个值，卡背线稿与卡下文字一起变暗。
##
## 取值 0.40（2026-10-14 主人先要「暗下去」给了 0.62，随后追加「还要再暗一些」⇒ 下调）：
## 卡背线稿去色后亮度约 0.85，× 0.40 ≈ 0.34 深灰 —— 在深色弹窗底上仍看得出「这里有一张卡」，
## 但已经明显退到背景，不会再和未购卡抢注意力。
##
## 🔴 **必须是中性灰（R=G=B）**：这里只管「暗多少」，色相归零是灰度材质的职责；
## 掺一点冷调就会让「所有都改成灰色」变成「所有都改成灰蓝」，与主人要求不符。
const FATE_PURCHASED_DIM_COLOR := Color(0.40, 0.40, 0.40)
## 已购卡**卡背贴图**的半透明档（主人 2026-10-15：「翻过去的命运卡做一下半透明处理，更淡一些」）。
##
## ⚠️ 只作用在卡背贴图层（`tarot_back_node`），**不作用在整列**：卡下那行「已购买」是这张卡
## 唯一还需要被读到的事实（它证明这张卡买过了），整列半透明会让它变成
## `0.72 × 0.40 × α ≈ 0.13` 的有效亮度，直接读不出来。所以「淡」只淡卡牌本身。
##
## 与 `FATE_PURCHASED_DIM_COLOR` 分工：那个管「暗多少」（乘性颜色），这个管「透多少」（alpha）。
## 取 0.45：线稿去色压暗后线条亮度约 0.34，半透明混到深底（≈0.03）上落到 ≈0.17 ——
## 卡形仍读得出，但已经明显像一张「翻过去不用的牌」。
const FATE_PURCHASED_CARD_ALPHA := 0.45
## 已购卡的文字色：中性灰。卡下说明原本按作用域着色（紫/金/浅蓝）、价格行原本是绿，
## 这两个彩色都是「这张卡有什么效果」的信息载体，卡买完就不需要再抢注意力了。
##
## 比 `FATE_PURCHASED_DIM_COLOR` 留一点余量（0.72 vs 0.40）：整列 modulate 会**再乘一次**，
## 「已购买」这三个字是这张卡唯一还需要被读到的事实（它证明这张卡买过了），
## 跟着卡面一起沉到 0.34 会读不出来。实测有效亮度 = 0.72 × 0.40 ≈ 0.29，是暗但可辨的一档。
## 同样必须 R=G=B，理由同上。
const FATE_PURCHASED_TEXT_COLOR := Color(0.72, 0.72, 0.72)
## 已购卡的灰度去色 shader（`canvas_item`，挂在卡背层上）。
##
## 为什么非要用材质而不是只调 `modulate`：卡背线稿本身是亮青绿（`#02FC8E` 级别），
## `modulate` 只能整体压暗、**去不掉色相**，压完仍是「暗绿」而不是「灰」。
## 这里保留原亮度分布、只丢掉色相，压暗交给 `FATE_PURCHASED_DIM_COLOR` 管（职责分开，
## 将来单独调「灰多少」或「暗多少」互不影响）。
const FATE_GREYSCALE_SHADER_CODE := """
shader_type canvas_item;
varying vec4 canvas_tint;

void vertex() {
    canvas_tint = COLOR;
}

void fragment() {
    vec4 base = texture(TEXTURE, UV);
    float luminance = dot(base.rgb, vec3(0.2126, 0.7152, 0.0722));
    // Keep inherited dim/alpha: replacing COLOR without its vertex tint makes purchased cards ignore exit fades.
    COLOR = vec4(vec3(luminance), base.a) * canvas_tint;
}
"""

## 右下角本局金币读数（`RunLootReadout`）的常色（金色）。
## 抽成常量：「金币不足」反馈要在闪红之后**恢复**它，两处必须取同一个值，不能各写一份。
const RUN_COIN_READOUT_COLOR := UIPalette.PRISM_WARN
## —— 门后购卡的交互反馈（主人 2026-10-15：让反馈更容易被看到）——
##
## 总原则：**视线在哪里，反馈就落在哪里**。金币的唯一读数在右下角（主人 2026-10-15：
## 顶部余额行移除，右下金币作为高亮），三张卡在屏幕中央；所以「为什么买不了」「花了多少」
## 这类反馈必须落在卡上和右下金币读数上，状态栏文字只作为补充。
##
## 卡上拒绝反馈：卡片横向抖动（px）与总时长。抖动是**拒绝**语义，与购买成功的
## 卡背翻转是两套完全不同的动作，不会被混淆。
const FATE_REJECT_SHAKE_PX := 12.0
const FATE_REJECT_SHAKE_DURATION := 0.30
## 拒绝时价格行的瞬时提亮（乘性 modulate，>1 才能压过字色本身）。
const FATE_REJECT_PRICE_FLASH := Color(1.5, 1.5, 1.5)
const FATE_REJECT_PRICE_SCALE := 1.14
## 金币读数扣款时的一次脉冲缩放与时长。
const FATE_BALANCE_PULSE_SCALE := 1.16
const FATE_BALANCE_PULSE_DURATION := 0.30
## 金币读数「金币不足」时闪红的颜色与持续时长（之后恢复 `RUN_COIN_READOUT_COLOR`）。
const FATE_BALANCE_SHORTAGE_COLOR := Color(1.0, 0.38, 0.32)
const FATE_BALANCE_SHORTAGE_DURATION := 0.50
## 扣款飘字：`-N 金币` 从右下金币读数上方浮起并淡出。
## 为什么要飘字：读数是「32 → 2」的一次数字替换，一闪而过很难被注意到；
## 飘字把「刚才那一下花了多少」写明白，玩家不用自己去减。
const FATE_SPEND_POPUP_COLOR := Color(1.0, 0.74, 0.38)
const FATE_SPEND_POPUP_LIFETIME := 0.90
const FATE_SPEND_POPUP_RISE := 42
## 点击退出后，卡列先完成「翻回背面 + 缩小淡出」，再回收整个命运卡弹窗。
## 这段时长要足够让翻面被看见，但不能让退出像卡住；减少动效时直接跳过。
const FATE_OVERLAY_EXIT_DURATION := 0.42
const FATE_OVERLAY_EXIT_FLIP_DURATION := 0.16
## 弹窗**入场**淡入时长。业主 2026-11-05「不要突然……完全没有过渡」：
## 开箱的前置过渡在箱子上（抖动→砰），后置过渡就是这层淡入 ——
## 暗化层与三张卡整体从 0 淡到 1，玩家的眼睛不用在「看箱子」和「看弹窗」之间硬切。
const FATE_OVERLAY_INTRO_DURATION := 0.18
## 门后购卡弹窗（含全屏暗化层）的 `z_index`，写在 `HUD` 下。
const FATE_OVERLAY_Z_INDEX := 900
## 弹窗打开期间给金币读数的 `z_index`（`loot_label` 挂在 `ReferenceCombatHUD` 下，父 z=100）。
## 100 + 900 = 1000 > 弹窗 900 ⇒ 读数不被暗化层压暗。
## 主人 2026-10-19：别把金币 UI 遮掉 —— 这张弹窗里唯一的对照数字就是它（价格 vs 余额）。
const FATE_COIN_READOUT_Z_ABOVE_VEIL := 900

const BASE_INVENTORY_CAPACITY := 40
## 开场保底备弹已于 2026-11-09 由业主**取消**（原 `GUARANTEED_LOADOUT_AMMO_ROUNDS = 300`）。
## 原因是豌豆手枪改为**备弹无限**（`infinite_reserve_ammo`），备弹对它没有意义；
## 其它枪要么从掉落/宝箱获得、要么由关卡保底发放（见远征01 `clear_drops.room_guarantees`）。
## **不要恢复这个发放**：它会与「入场背包应当干净」的口径冲突，也会掩盖弹药经济设计。
## 玩家头顶气泡的挂高（米）。玩家是 1.5m 级小机器人，气泡放在头顶正上方；
## 偏移**只含垂直分量**，角色绕 Y 轴转身不会带动气泡横向位移。
## 2026-09-21 主人反馈"太低、挡住角色"：1.95 → 2.55。俯视角下原高度让气泡底边
## 压在角色身上，抬高后与头顶拉开约 0.8m。
const PLAYER_BARK_HEIGHT_M := 2.55

const SceneColorGrading = preload("res://src/postfx/SceneColorGrading.gd")

@export var gameplay_theme: MapThemeProfile
@export var visual_theme: DungeonTheme3D
@export var color_grading_profile: SceneColorGrading
@export_enum("lift", "lower") var room_door_opening_style := "lift"
@export var room_door_panel_visual: PackedScene
@export var room_ceiling_light_only := false
@export var require_entry_reachable_spawns := false
@export var run_seed_override := -1
@export var test_mode := false
@export var enable_fate_tutorial_in_test := false
@export var enable_run_vending_tutorial_in_test := false
@export_file("*.tscn") var return_scene_path := GameDesignConfig.BASE_SCENE_3D

@onready var player: Player3D = $Player3D
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var key_light: DirectionalLight3D = $DirectionalLight3D
@onready var title_label: Label = $HUD/TopBar/Margin/HBox/TitleLabel
@onready var seed_label: Label = $HUD/TopBar/Margin/HBox/SeedLabel
@onready var hp_label: Label = $HUD/TopBar/Margin/HBox/HPLabel
@onready var hp_bar: ProgressBar = $HUD/TopBar/Margin/HBox/HPBar
@onready var ammo_label: Label = $HUD/TopBar/Margin/HBox/AmmoLabel
@onready var room_label: Label = $HUD/TopBar/Margin/HBox/RoomLabel
@onready var loot_label: Label = $HUD/TopBar/Margin/HBox/LootLabel
@onready var status_label: Label = $HUD/StatusPanel/Margin/StatusLabel
@onready var extraction_bar: ProgressBar = $HUD/ExtractionPanel/Margin/VBox/ExtractionBar
@onready var extraction_panel: PanelContainer = $HUD/ExtractionPanel
@onready var minimap: DungeonMinimap3D = $HUD/DungeonMinimap3D
@onready var low_health_vignette: ColorRect = $HUD/LowHealthVignette

var run_seed := 1
var _run_id := ""
var _rng := RandomNumberGenerator.new()
const PRESENTATION_QUEUE := preload("res://src/world3d/WorldPresentationQueue3D.gd")
const NEARBY_PREPARATION_DISTANCE_M := 10.0
const NEARBY_PREPARATION_INTERVAL_S := 0.08
var _rooms: Array[DungeonRoom3D] = []
var _room_by_id: Dictionary = {}
var _records: Array[Dictionary] = []
var _alive_by_room: Dictionary = {}
var _arms_taker_defeat_commits: Dictionary = {}
## 本房首领**已被击杀**的登记（房 id → true）。只由 `_on_enemy_killed` 里的
## `enemy_kind == "boss"` 分支写入，且**只在真死时**写 —— 与 `room.cleared`
## （还要求增援/波次全清）是两条独立事实，门控按需各取其一。
var _boss_defeated_rooms: Dictionary = {}
var _spawned_rooms: Dictionary = {}

## 本房**真出过算清房的怪**（房 id → true）。2026-12-02 业主口径：
## 「统一成怪物清理后弹出命运卡购买界面」。
##
## 为什么不能拿 `room.cleared` 当判据：房间的肃清判定按房型各走一套 ——
## 触发盒房、踩点遭遇房、无盒空房、事件房分别在不同时机置 `cleared`，
## 其中「无编排战斗的房」进房即放行、「终波已处理」的房要等开门修复
## （`_try_open_room_door()` → `_repair_room_progress()`）才补上 clear。于是命运卡
## 会跟着这些各不相同的时机弹：有的是推门那一下，有的根本没有怪也弹。
##
## 这本账只记一件事：本房**实到过**至少一只 `_counts_for_room_clear()` 的怪。
## 没怪的房间永远不弹卡；有怪的房间只在最后一只倒下、清房真正成立时弹。
var _room_combat_engaged: Dictionary = {}
var _run_loot: Array[Dictionary] = []
var _run_value := 0
## 上一次写进右下金币读数的值，用于判断这次刷新是「获得 / 消费 / 无变化」。
## `-1` 表示还没显示过任何值（首帧初始化不播动画）。
var _loot_readout_last_value := -1
var _kills := 0
var _completed := false
var _death_dialog: Control = null
var _death_animation_ready := false
var _death_filter_ready := false
## 脚本化演出（不走时间轴剧本的短演出，如基地战败救援）是否独占玩家输入。
## 与叙事导演的独占同一优先级，见 `_narrative_holds_player_input()`。
var _scripted_input_hold := false
var _scripted_input_hold_sources: Dictionary = {}
var _defeat_transition: CanvasLayer
## 行动代际：每次「本次行动已终局结算并把世界复位成新一轮」时 +1。
## 死亡动画 1.35s 比成功撤离的 0.8s 返航窗口更长，复位之后才结束的那次死亡
## 属于上一代行动，必须作废 —— 否则同一次行动会先判撤离成功、再判阵亡结算。
var _run_generation := 0
## 当前这次死亡是在哪一代行动里发生的。与 _run_generation 不一致即表示
## 该死亡已被终局结算覆盖，不得再弹框、不得再结算。
var _death_recorded_generation := -1
var _extraction: ExtractionBeacon3D = null
## 传送支线管理器（支线秘密房间设计）。未声明 `secret_site` 的关卡恒为 null。
var _secret_branch: Node3D = null
## 子图房间登记表：room_id -> DungeonRoom3D。**只收已经在子图里刷过怪的房**。
## 用途有三，都不碰主图那套账：
##   · `_on_enemy_killed` 取 `loot_room`（掉落要按房间做散布，null 会静默掉 0 件）；
##   · `_resolve_room_enemy_departure` 判「这是子图的房」⇒ 走子图清房分支；
##   · 门交互路由：子图房不在 `_room_by_id` 里。
var _secret_branch_room_ids: Dictionary = {}
## 最近一次进入的**主图**房间。子图不参与存档，在子图里存档时回落到它
## （见 `_runtime_current_room_id_for_save`）。
var _last_main_room_id := ""
var _standard_extraction: ExtractionBeacon3D = null
var _emergency_extraction: ExtractionBeacon3D = null
var _conditional_extractions: Dictionary = {}
var _active_extraction_beacon: ExtractionBeacon3D = null
var _extraction_defense_active := false
var _extraction_encounter_instance_id := ""
var _last_player_hp := -1
var _current_room_id := ""
var _encounter_event_director: EncounterEventDirector3D
var _encounter_event_host: EncounterEventHost3D
var _encounter_event_completed_history: Array[String] = []
var _room_neighbors: Dictionary = {}
var _open_edges: Dictionary = {}
var _pending_room_door_open_edges: Dictionary = {}
var _room_door_open_request_serial := 0
var _door_status_room_id := ""
var _corridor_by_edge: Dictionary = {}
var _spawned_key_rooms: Dictionary = {}
## 旧存档字段保留只读兼容，但运行时钥匙余额恒为零。
var _room_key_count := 0
var _enemy_nodes_by_room: Dictionary = {}
## 角色主动技能在这一层留下的世界状态（区域结算、闪步锚点）。
var _character_fields: Array = []
var _phase_anchor := Vector3.ZERO
var _phase_anchor_until_msec := 0
var _room_wave_queues: Dictionary = {}
var _room_wave_numbers: Dictionary = {}
var _room_wave_totals: Dictionary = {}
var _reserved_room_spawns: Dictionary = {}
var _preplaced_budget_frame := -1
var _preplaced_retry_after: Dictionary = {}
var _preplaced_staged_actors: Dictionary = {}
var _preplaced_actor_reserve: Array[Enemy3D] = []
var _preplaced_nearby_targets: Dictionary[int, int] = {}
## —— 触发器刷怪：延迟出怪在途（`docs/v0.1/design/触发器刷怪设计.md` §3.1 delay_sec）——
## room_id → [{serial, config, position, delay_sec}]。摘出来的怪记在「待生成」账上
## （见 `_pending_delayed_spawn_count`），期间本波**不判清**，到点后再实例化 ——
## 这就是「延迟几秒怪才出现」的落地方式，且不破坏既有「全灭才推进」的波次语义。
var _pending_delayed_spawns: Dictionary = {}
## 延迟出怪的唯一序号（每批一个），用于定时器回执时在队列里认领自己那一条。
var _delayed_spawn_serial := 0
## 本房波间隙秒数。缺省沿用 ROOM_WAVE_INTERMISSION_SECONDS；
## `encounter.intermission_sec` 可逐房覆盖（触发器刷怪设计 §3.3）。
var _room_fate_wave_queued: Dictionary = {}
var _room_spawn_blocked: Dictionary = {}
## —— 踩点触发式遭遇（`docs/v0.1/design/触发器刷怪设计.md` §3.3 调用层扩展）——
## 本房声明了 `encounter.trigger` 时就**不在进房时刷怪**，改由玩家走到房间内某个点触发。
## `_room_encounters_fired` 记录已触发过的房（每局一次），`_room_encounter_active` 记录
## 进行中的事件实例 —— 后者是「本房有怪没清完」之外的**第二个不判清房**的理由：
## 波与波之间场上会短暂清空，若没有这道门，房间会在两波之间被误判为已肃清并放行。
var _room_encounters_fired: Dictionary = {}
var _room_encounter_active: Dictionary = {}
## 被「落下门扇」封住的房间（room_id → 原因）。封住期间门不可交互、且保持关闭。
var _sealed_rooms: Dictionary = {}
var _loot_module: LootModule
var _reward_coordinator: RuntimeRewardCoordinator
var _monster_injector: MonsterInjector
## 关卡级怪物规则（`level_plan.json` 顶层 `monster_rules`，远征01 专属）。
## 空字典 = 未配置 ⇒ 数值与 AI 全部走原常量，未配置关卡逐字不变。
var _monster_rules: Dictionary = {}
var _roaming_elite := preload("res://src/enemy3d/RoamingEliteRunDirector.gd").new()
var _warm_elite_holders: Dictionary[String, Node3D] = {}
var _roaming_retry_scheduled := false
var _inventory: InventoryModule
var _insurance: InsuranceModule
var _quick_inventory: InventoryModule
var _death_settlement: DeathSettlementModule
var _player_killer_elite_settled := false
var _inventory_ui: InventoryUI
var _weapon_panel: WeaponAssemblyTreePanel
const CHARACTER_CATALOG := preload("res://src/progression/integration/CharacterProgressionCatalog.gd")
const CHARACTER_SERVICE := preload("res://src/progression/application/ProgressionService.gd")
const CHARACTER_BRIDGE := preload("res://src/progression/integration/ProgressionRuntimeBridge3D.gd")
const CHARACTER_PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const CHARACTER_PANEL := preload("res://src/ui/CharacterTalentPanel.gd")
var _character_panel: CHARACTER_PANEL
var _character_progression: CHARACTER_SERVICE
var _character_run: CHARACTER_BRIDGE
var _character_run_id := ""
var _character_run_incompatible := false
var _preserved_character_run: Variant
var _settled_character_xp := 0
var _settled_character_points := 0
var _weapon_talent_poll := 0.0
var _weapon_talent_pause := false
var _workbench_panel: WorkbenchPanel
var _merchant_ui: MerchantUI
var _merchant_service: RunMerchantService
var _merchant_stock_restore_failed := false
## 本次商人会话是否在成交后解锁交易撤离条件。取自打开它的服务点
## （`ServiceStation3D.unlocks_trade_extraction`，默认 true）；作者锚点可显式关掉。
var _merchant_unlocks_trade_extraction := true
var _trade_extraction_unlocked := false
var _trade_extraction_room_id := ""
var _enemy_preactivation_accumulator := 0.0
var _door_fate_active := false
var _fate_offer_policy_snapshot: Dictionary = {}
var _door_fate_choices: Array[FateCard] = []
## 本次门后购卡中已被买下的卡位（与 `_door_fate_choices` 同序）；退出后清空。
var _door_fate_purchased: Array[bool] = []
## 底部退出按钮的引用，供退出流程与验收查询。
## 顶部「本局金币」余额行已按主人 2026-10-15 要求整体移除：右下角的
## `RunLootReadout`（`loot_label`）是唯一的金币读数，扣款/获得反馈都落在它身上。
var _fate_exit_button: Button = null
var _pending_fate_door_from_id := ""
var _pending_fate_door_target_id := ""
var _fate_offer_source := "door"
var _fate_offer_pickup_id := ""
var _fate_overlay: Control
var _fate_overlay_closing := false
var _fate_purchase_busy := false
var _fate_tutorial_locked := false
var _fate_tutorial_focus: WeakRef
var _fate_tutorial: Node
var _run_vending_tutorial_locked := false
var _run_vending_tutorial_lock_reason := ""
var _run_vending_tutorial: Node
var _fate_confirm: Control
var _fate_presentation: Control
var _fate_board: Control
var _fate_coin_restore: Dictionary = {}
var _fate_choice_buttons: Array[Button] = []
var _fate_feedback_label: Label = null
var _fate_feedback_tweens: Dictionary = {}
var _fate_feedback_locked := false
var _fate_feedback_selected_index := -1
var _fate_feedback_dispatch: Tween = null
var _fate_initializing_focus := false
## 已购卡共用的灰阶材质（懒建一次，三张卡共享同一实例）。
var _fate_greyscale_material: ShaderMaterial = null
## 卡片「拒绝」抖动的 tween，按按钮 instance_id 存。
## 🔴 与 `_fate_feedback_tweens` **分开存**：那个表里是缩放 tween，两者动的是不同属性
## （`position:x` vs `scale`），共用一个槽会在求值时把对方 kill 掉。
var _fate_shake_tweens: Dictionary = {}
## 价格行「拒绝」闪烁的 tween，同样按按钮 instance_id 存（与抖动分开，属性也不重叠）。
var _fate_price_flash_tweens: Dictionary = {}
## 余额行的扣款脉冲 / 不足闪红 tween。两个分开持有，各自只在同类反馈里互相替换。
## 名称里的 balance 是历史叫法：反馈宿主现在是右下角金币读数 `loot_label`。
var _fate_balance_pulse_tween: Tween = null
var _fate_balance_warn_tween: Tween = null
var _map_fate_triggers: MapFateTriggers
# 模态浮窗（雷达 / 背包）的 ESC 关闭按钮
var _radar_close_button: Button = null
var _inventory_close_button: Button = null
var last_killed_enemy_data: Dictionary = {}
var _resolved_event_rooms: Dictionary = {}
var _event_combat_rooms: Dictionary = {}
var _next_chest_quality_boost := 0
var _extra_loot_next_chest_count := 0
var _next_room_enemy_count := 0
var _next_room_enemy_hp_multiplier := 1.0
var _next_room_enemy_damage_multiplier := 1.0
var _next_room_currency_multiplier := 1.0
var _room_enemy_hp_multipliers: Dictionary = {}
var _room_enemy_damage_multipliers: Dictionary = {}
var _room_currency_multipliers: Dictionary = {}
var _room_spawn_plan_suppressed_reinforcements: Dictionary = {}
var _world_currency_multiplier := 1.0
var _fate_visited_rooms: Dictionary = {}
var _next_chest_max_rarity := ""
var _next_room_elite_configs: Array[Dictionary] = []
var _fate_elite_reservation_serial := 0
var _next_room_clear_currency := 0
var _room_fate_clear_currency: Dictionary = {}
var _fate_bounty_queues: Array[Dictionary] = []
var _room_fate_bounties: Dictionary = {}
var _room_zero_currency: Dictionary = {}
var _fate_drop_quality_rules: Array[Dictionary] = []
var _temporary_room_keys := 0
var _temporary_key_floor := ""
var _extraction_time_multiplier := 1.0
var _extraction_enemy_speed_multiplier := 1.0
var _starter_cache_opened := false
var _boss_panel: PanelContainer = null
var _boss_label: Label = null
var _boss_bar: ProgressBar = null
var _boss_delayed_bar: ProgressBar = null
var _boss_delayed_value := 1.0
## 玩家主界面条（`ReferenceCombatHUD/PlayerStatusBlock`）的延迟白段。
## 与 Boss 屏条同构：白条在下、红条在上，两层占同一矩形 —— 见 `_build_reference_main_hud`。
var _player_delayed_bar: ProgressBar = null
var _player_delayed_ratio := 1.0
var _player_health_bar_initialized := false
## 2026-11-10 三件血条反馈（见 `HUD_HEALTH_BAR_TRACK_SCRIPT` 上方的常量块）。
## 三者都只吃视觉参数，**不持有生命值** —— 真实血量仍然只有 `hp_bar.value` 一处。
var _player_hp_track: HudHealthBarTrack = null
## 血条结构层（外框 + 刻度 + 受光 + 端帽）。纯 `_draw`，无背板、无数值。
var _player_hp_trim: HudHealthBarTrim = null
var _player_heal_bar: HudHealthBarHeal = null
var _hud_dash_ring: HudDashCooldownRing = null
## 受击震动只提供瞬时偏移，和模态位移一起应用到原始锚点。
var _player_status_block: Control = null
var _player_shake_elapsed := 0.0
var _player_shake_active := false
var _player_shake_offset := Vector2.ZERO
## 当前振幅包络（1 → 0）。单独存一份是为了让验收能验"衰减"本身：
## 位移瞬时值受相位影响（`sin` 可能正好过零），拿它判衰减会误判。
var _player_shake_decay := 0.0
var _active_boss: Enemy3D = null
# 常驻交互圆点（门的锚点）单帧缓存：见 _refresh_interaction_dot_cache。
var _dot_cache_frame := -1
var _dot_anchor_cache := Vector3.ZERO
var _dot_visible_cache := false
## 当前候选门的两侧锚点（2026-12-02：门要在两边各放一个圆点）。
## 空数组 = 没有候选，控制器不会为本 provider 建圆点。
var _dot_anchors_cache: Array[Vector3] = []
var _reference_hud_root: Control = null
var _hud_corner_transition_tween: Tween = null
var _hud_corners: Dictionary[int, Dictionary] = {}
var _hud_corner_progress := 0.0
var _hud_corners_obscured := false
var _hud_coin_progress := 0.0
var _hud_coin_obscured := false
var _hud_coin_transition_tween: Tween
var _hud_weapon_meta_label: Label = null
var _hud_weapon_fate_label: Label = null
var _hud_weapon_model_icon: ItemModelIcon3D = null
## HUD 换弹环（角色右下侧的屏幕投影）。见 HUD_RELOAD_RING_* 一族常量。
var _hud_reload_ring: HudReloadRing = null
## 遭遇倒计时环（只在事件声明了 `hud_countdown` 且仍在跑时可见）。
var _hud_countdown_ring: EncounterCountdownRing = null
## 准备期边缘警报纯表现层；状态仍由事件快照提供。
var _hud_encounter_alert: ENCOUNTER_ALERT_OVERLAY_SCRIPT = null
var _hud_reload_ring_active := false
## 图标弹跳的已用时长；< 0 表示没在弹（负数不用 0 是因为 t=0 本身是合法采样点）。
var _hud_weapon_icon_pop_elapsed := -1.0
var _hud_presenter: HUDPresenter3D = HUD_PRESENTER_SCRIPT.new()
var _hud_quick_item_icons: Array = [null, null]
var _hud_quick_item_icon_hosts: Array[Control] = []
var _hud_quick_item_labels: Array[Label] = []
var _quick_item_ids: Array[String] = ["", ""]

# 手电筒电量 HUD 复用头像下方原本未接玩法的三格指示器。
var _hud_battery_time_label: Label = null
var _hud_battery_cells: Array[Panel] = []
var _hud_battery_panel: Control = null
## 状态块右列（血条 → 电芯 → 后续行）的垂直容器。子类往这里追加读数，
## 由容器负责落位，不必跟着 `PlayerStatusBlock` 的锚框手算绝对坐标。
var _hud_stat_column: VBoxContainer = null
var _hud_battery_cell_prev_filled: Array[bool] = []
var _hud_battery_blink_accum := 0.0
var _last_battery_tier := -1
var _hud_battery_blink_visible := 1.0
var _full_map_overlay: Control = null
var _full_map_control: DungeonMinimap3D = null
var _offscreen_indicator: OffscreenEnemyIndicator3D = null
var _offscreen_indicator_accumulator := 0.0
var _hud_floor_label: Label = null
var _hud_timer_label: Label = null
var _hud_wave_label: Label = null
var _hud_run_elapsed := 0.0
var _hud_last_elapsed_second := -1
var _minimap_runtime_accumulator := 0.0
var _runtime_restore_snapshot: Dictionary = {}
## 基地快照只恢复世界和携带物；玩家仍在基地固定点出生。
var _runtime_base_restore_snapshot: Dictionary = {}
## 独立副本「撤离信号塔成功返航」的所有权交接快照。与 `_runtime_restore_snapshot`
## 的区别是只交接玩家携带物，绝不恢复世界布局、房间状态与坐标。
var _runtime_carry_restore_snapshot: Dictionary = {}
## 基地 → 新行动地图（远征情报室传送）的出发交接快照。与 `_runtime_carry_restore_snapshot`
## 的区别：返航交接的落点就是 99F 基地房，所以它顺带恢复房间与坐标；而出发交接的落点
## 是新地图自己的出生点，坐标与房间一律不许被基地快照覆盖（见
## `MISSION_OPERATIONS_DEPARTURE_CARRY_KEY`）。
var _runtime_departure_carry_snapshot: Dictionary = {}
var _runtime_persistence_active := false
var _runtime_checkpoint_exit_guard: Node
var _runtime_checkpoint_guard_reordering := false
var _pending_run_settlement_transaction_id := ""
var _pending_insurance_return_restore := false
var _segment_runtime_state: Dictionary = {}
## 角色二级命运凭据投递账：唯一 fate_pickup_id → {request, room_id, currency_cost, status}。
## status=pending 表示尚未落地；status=landed 表示已由 RewardSink 正式生成地面实体。
var _character_fate_delivery: Dictionary = {}
## Boss 房持续增援状态：room_id → {armed, elapsed, round, cursor, stopped}。
## 轮次与倒计时随房间段快照保存；不使用裸 Timer，切房/续局不会重复启动或遗留回调。
var _boss_reinforcement_states: Dictionary = {}
var _narrative_spawned_keys: Dictionary = {}
## 关卡专属玩法通过下面的通用入口登记；核心只认能力，不认关卡 ID。
var _gameplay_stream_links: Dictionary = {}
var _gameplay_spawned_keys: Dictionary = {}
var _gameplay_keepalive: Dictionary = {}
var _room_graph_runtime: RoomGraphRuntime = ROOM_GRAPH_RUNTIME_SCRIPT.new()


const MAIN_SCENE_LOAD := preload("res://src/world3d/MainSceneLoad.gd")
const LOADING_RESOURCE_WARMUP := preload("res://src/world3d/LoadingResourceWarmup.gd")
const DEFAULT_VISUAL_THEME_PATH := "res://assets/art/environments/dungeon_3d/env_iron_frontier_kit_top3d_v001.tres"

var _loading_scene_resources: Array[Resource] = []
var _nearby_presentation_jobs: Dictionary[int, Array] = {}
var _nearby_presentation_elapsed := 0.0


var _expedition_bootstrap_failed: bool = false
var _cursor_world_ready := false
var _expedition_loading_active: bool = false
var _loading_viewport_modes: Dictionary = {}
var _loading_render_gate_released := false
var _expedition_loading_completed: bool = false
var _expedition_loading_process_modes: Dictionary = {}
var _expedition_loading_player_input_locked := false
var _expedition_loading_player_combat_enabled := false
var _expedition_loading_player_state_saved := false
var _expedition_loading_previous_visible := true


func _begin_expedition_loading_if_active() -> void:
	if _expedition_loading_active or test_mode or IrisTransition == null:
		return
	if not _is_expedition_loading_active() or not IrisTransition.is_loading_scene(self):
		return
	_expedition_loading_active = true
	set_meta("loading_bootstrap_pending", true)
	_expedition_loading_previous_visible = visible
	set_meta("loading_previous_visible", visible)
	# 场景进入读取阶段时先隐藏整个目标世界，避免场景切换后在第一帧
	# 地图未装配完成前把玩家和空场景暴露在屏幕上；黑圈/读取页负责唯一可见画面。
	visible = false
	set_meta("loading_previous_process_mode", process_mode)
	set_meta("loading_scene_ready", false)
	set_meta("loading_scene_failed", false)
	set_meta("loading_status", "正在装配地图…")
	IrisTransition.set("loading_scene_ready", false)
	IrisTransition.set("loading_scene_failed", false)
	IrisTransition.set("loading_status", "正在装配地图…")
	if player != null and is_instance_valid(player):
		_expedition_loading_player_input_locked = player.input_locked
		_expedition_loading_player_combat_enabled = player.combat_enabled
		_expedition_loading_player_state_saved = true
		player.velocity = Vector3.ZERO
		player.set_input_locked(true)
		player.set_combat_enabled(false)
	# 同时冻结玩家输入状态，完成后由读取页释放时恢复原值。
	process_mode = Node.PROCESS_MODE_DISABLED
	_freeze_expedition_loading_subtree(self)
	for viewport in find_children("*", "SubViewport", true, false):
		_loading_viewport_modes[viewport] = viewport.render_target_update_mode
	hold_loading_render()
	get_tree().node_added.connect(_on_loading_node_added)


func _on_loading_node_added(node: Node) -> void:
	if node is SubViewport and is_ancestor_of(node) and not _loading_render_gate_released:
		_loading_viewport_modes[node] = (node as SubViewport).render_target_update_mode


func hold_loading_render() -> void:
	if _loading_render_gate_released:
		return
	for node in _loading_viewport_modes.keys():
		if not is_instance_valid(node):
			_loading_viewport_modes.erase(node)
			continue
		var viewport := node as SubViewport
		if viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_loading_viewport_modes[node] = viewport.render_target_update_mode
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func prepare_loading_render() -> void:
	_loading_render_gate_released = true
	if get_tree().node_added.is_connected(_on_loading_node_added):
		get_tree().node_added.disconnect(_on_loading_node_added)
	for node in _loading_viewport_modes:
		if is_instance_valid(node):
			(node as SubViewport).render_target_update_mode = _loading_viewport_modes[node]
	_loading_viewport_modes.clear()


func _is_expedition_loading_active() -> bool:
	return IrisTransition.has_method("is_loading_active") and IrisTransition.is_loading_active()


func _lock_expedition_loading_player() -> void:
	if player != null and is_instance_valid(player):
		player.velocity = Vector3.ZERO
		player.set_input_locked(true)
		player.set_combat_enabled(false)


func _freeze_expedition_loading_subtree(node: Node) -> void:
	for child in node.get_children():
		# 显式 ALWAYS/PAUSABLE 等模式会越过根节点的禁用；改成继承，释放时再还原。
		if child.process_mode not in [Node.PROCESS_MODE_INHERIT, Node.PROCESS_MODE_DISABLED]:
			_expedition_loading_process_modes[child] = child.process_mode
			child.process_mode = Node.PROCESS_MODE_INHERIT
		_freeze_expedition_loading_subtree(child)


func _report_expedition_loading(progress: float, status: String) -> void:
	if not _expedition_loading_active or _expedition_loading_completed or _expedition_bootstrap_failed:
		return
	set_meta("loading_status", status)
	if IrisTransition.has_method("report_loading"):
		IrisTransition.report_loading(progress, status)
	else:
		IrisTransition.set("loading_progress", progress)
		IrisTransition.set("loading_status", status)


func _complete_expedition_loading(failed: bool, status: String) -> void:
	if not _expedition_loading_active or _expedition_loading_completed:
		return
	_expedition_loading_completed = true
	set_meta("loading_scene_ready", not failed)
	set_meta("loading_scene_failed", failed)
	set_meta("loading_status", status)
	IrisTransition.set("loading_scene_ready", not failed)
	IrisTransition.set("loading_scene_failed", failed)
	IrisTransition.set("loading_status", status)
	if IrisTransition.has_method("complete_loading"):
		IrisTransition.complete_loading(failed)
	# 此处绝不恢复 process_mode；读取页开圈前释放根节点才会触发 NOTIFICATION_ENABLED。


func release_loading_scene() -> void:
	# 在根节点仍禁用时恢复子节点；不要在 Godot 传播 ENABLED 通知的中途
	# 重写后代 process_mode，否则其 process owner 尚未刷新，会触发引擎断言。
	if not _expedition_loading_active:
		return
	if not _expedition_loading_completed or _expedition_bootstrap_failed:
		return
	# 兼容读取页只恢复根节点；也兼容 IrisTransition.release_loading_scene(self)。
	# 先撤销 loading 状态，再恢复子节点模式：恢复过程中 Godot 可能递归派发
	# NOTIFICATION_ENABLED，必须让重入通知直接返回，避免重复恢复同一节点。
	_expedition_loading_active = false
	var saved_process_modes := _expedition_loading_process_modes.duplicate()
	_expedition_loading_process_modes.clear()
	for node in saved_process_modes:
		if is_instance_valid(node):
			node.process_mode = saved_process_modes[node]
	var previous_process_mode := int(
		get_meta("loading_previous_process_mode", Node.PROCESS_MODE_INHERIT)
	)
	# 根节点已经因 release_loading_scene() 切回 INHERIT 时，不要再次写同值；
	# Godot 4.6 会把这次重复写判成 _can_process 断言错误。
	if process_mode != previous_process_mode:
		process_mode = previous_process_mode
	visible = _expedition_loading_previous_visible
	var queue := get_node(PRESENTATION_QUEUE.NODE_NAME)
	if bool(queue.get("room_preparation_enabled")):
		for room: DungeonRoom3D in _rooms:
			if room.room_id != _current_room_id:
				room.queue_authored_decorations()
	if _expedition_loading_player_state_saved and player != null and is_instance_valid(player):
		player.set_input_locked(_expedition_loading_player_input_locked)
		player.set_combat_enabled(_expedition_loading_player_combat_enabled)
	_expedition_loading_player_state_saved = false


func _ready() -> void:
	PRESENTATION_QUEUE.install(self, player)
	_install_fate_tutorial()
	_install_run_vending_tutorial()
	_begin_expedition_loading_if_active()
	UiCursorMode.bind_world(player.aim_cursor, _cursor_context)
	if not _hud_presenter.weapon_hud_command_ready.is_connected(_apply_weapon_hud_command):
		_hud_presenter.weapon_hud_command_ready.connect(_apply_weapon_hud_command)
	add_to_group("room_game_mode")
	add_to_group(PlayerInteractionController3D.PROVIDER_GROUP)
	if not test_mode and BaseManager != null:
		# 死亡保险中转是已经完成结算的更高优先级边界。即使上一次清理
		# 战斗检查点时写盘失败，也不能让旧战斗房快照覆盖保险返城数据。
		var has_death_insurance_return := (
			_accepts_pending_insurance_return_at_spawn()
			and not BaseManager.get_pending_insurance_slots().is_empty()
		)
		var candidate := BaseManager.get_active_run_checkpoint()
		if _is_equipped_firearm_carry_snapshot(candidate) and _snapshot_matches_runtime_map(candidate):
			_runtime_carry_restore_snapshot = candidate
		elif not has_death_insurance_return:
			if _is_combat_runtime_snapshot(candidate) and _snapshot_matches_runtime_map(candidate):
				_runtime_restore_snapshot = candidate
				run_seed_override = int(candidate.get("run_seed", run_seed_override))
				_run_id = str(candidate.get("run_id", ""))
			elif _is_successful_extraction_carry_snapshot(candidate):
				# 独立副本的成功撤离已经完成结算，这里只是把同一批物品实例
				# 从关卡场景交接给返航落点（99F）。它绝不是一次可续局行动，
				# 所以不走上面的 combat 分支，也不改 run_seed / run_id。
				_runtime_carry_restore_snapshot = candidate
			elif (
				RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(candidate)
				and str(candidate.get("scope", "")) == "base"
				and _snapshot_matches_runtime_map(candidate)
				and str((candidate.get("world_state", {}) as Dictionary).get("schema", ""))
				in ["tower_world_state_v1", "dungeon_world_state_v1"]
			):
				_runtime_base_restore_snapshot = candidate
				run_seed_override = int(candidate.get("run_seed", run_seed_override))
				_run_id = str(candidate.get("run_id", ""))
			elif _is_mission_operations_departure_carry_snapshot(candidate):
				# 基地 → 新行动地图的出发交接（见 MISSION_OPERATIONS_DEPARTURE_CARRY_KEY）。
				# ⚠️ 顺序是契约：必须排在 base 分支之后 —— 塔楼自己的场景要靠 base 分支
				# 恢复世界与坐标，而出发交接刻意不恢复它们。这里也刻意不继承 run_seed /
				# run_id：远征是新行动，身份由目的地场景自己派生。
				_runtime_departure_carry_snapshot = candidate
	if gameplay_theme == null:
		if _uses_loading_frame_budget():
			gameplay_theme = await _load_bootstrap_resource("res://data/map_themes/iron_frontier.tres") as MapThemeProfile
		else:
			gameplay_theme = load("res://data/map_themes/iron_frontier.tres") as MapThemeProfile
	if visual_theme == null:
		if _uses_loading_frame_budget():
			visual_theme = await _load_bootstrap_resource(DEFAULT_VISUAL_THEME_PATH) as DungeonTheme3D
		else:
			visual_theme = load(DEFAULT_VISUAL_THEME_PATH) as DungeonTheme3D
	if gameplay_theme == null or visual_theme == null:
		_on_loading_resource_failed("地图主题")
		return
	run_seed = run_seed_override
	if run_seed < 0:
		run_seed = LevelSelect.selected_seed if LevelSelect != null and LevelSelect.selected_seed >= 0 else int(Time.get_unix_time_from_system()) ^ randi()
	if _run_id.is_empty():
		_run_id = RUN_PERSISTENCE_SERVICE.generate_run_id(run_seed)
	_rng.seed = run_seed
	_setup_run_modules()
	if _uses_loading_frame_budget() and DisplayServer.get_name() != "headless" and RuntimePerformanceManager.quality_profile == RuntimePerformanceManager.PROFILE_HIGH:
		_fate_ui_resources.plan_level(get_runtime_map_id())
	if _uses_loading_frame_budget():
		await get_tree().process_frame
	# 热返城不会重新创建主入口界面，因此玩法场景自身必须恢复已保存外观。
	# test_mode 禁止读取开发者真实档案，专项测试可显式调用持久化服务。
	if not test_mode:
		AVATAR_CUSTOMIZATION_PERSISTENCE.apply_saved_to_player(player)
	_map_fate_triggers = MapFateTriggers.new()
	_map_fate_triggers.name = "MapFateTriggers3D"
	add_child(_map_fate_triggers)
	_install_holographic_hud_style()
	_configure_environment()
	if RuntimePerformanceManager != null:
		RuntimePerformanceManager.register_atmosphere(self)
	if _uses_loading_frame_budget():
		if has_method("hold_loading_render"):
			call("hold_loading_render")
		await get_tree().process_frame
		await _generate_layout_for_loading()
	else:
		_generate_layout()
	if not _can_finish_layout_bootstrap():
		return
	player.set_combat_enabled(true)
	FateCardGameBridge.reset_run_state()
	FateCardGameBridge.set_player(player)
	if not FateCardGameBridge.scope_state_changed.is_connected(_on_fate_scope_state_changed):
		FateCardGameBridge.scope_state_changed.connect(_on_fate_scope_state_changed)
	player.hp_changed.connect(_on_player_hp_changed)
	player.ammo_changed.connect(_on_ammo_changed)
	# 翻滚冷却环的驱动源（2026-11-10）：`Player3D` 每物理帧把
	# `dash_cooldown_timer / get_dash_cooldown_duration()` 作为比例推出来。
	# HUD 只消费这个比例，**不拥有冷却计时**，也不反向改翻滚时长/无敌帧。
	player.dash_cooldown_changed.connect(_on_player_dash_cooldown_changed)
	# 换弹环的驱动源：武器换弹进度 → Player3D 透传 → 本 HUD 环（2026-10-08）。
	# 只听不写：环的进度与显隐完全由武器换弹计时器决定，HUD 不反向影响换弹时长。
	player.reload_progress_changed.connect(_on_player_reload_progress_changed)
	player.reload_ended.connect(_on_player_reload_ended)
	player.presentation_state_changed.connect(_on_player_state_changed)
	player.death_animation_finished.connect(_on_player_death_animation_finished)
	player.debug_scale_changed.connect(_on_player_debug_scale_changed)
	if not player.weapon_instance_changed.is_connected(_on_hud_weapon_instance_changed):
		player.weapon_instance_changed.connect(_on_hud_weapon_instance_changed)
	var flashlight := player.get_node_or_null("PlayerFlashlight3D")
	if flashlight != null:
		_apply_persisted_flashlight_module()
		if not flashlight.charge_changed.is_connected(_on_flashlight_charge_changed):
			flashlight.charge_changed.connect(_on_flashlight_charge_changed)
		if not flashlight.state_changed.is_connected(_on_flashlight_state_changed):
			flashlight.state_changed.connect(_on_flashlight_state_changed)
		_update_battery_hud()
	player.global_position = Vector3(0, 0.05, 0)
	_on_room_entered(_room_by_id.get("start") as DungeonRoom3D)
	_on_player_hp_changed(player.current_hp, player.max_hp)
	var weapon_snapshot := player.get_weapon_snapshot()
	_on_ammo_changed(int(weapon_snapshot.get("current_ammo", 0)), int(weapon_snapshot.get("magazine_size", 0)))
	title_label.text = "%s · 3D行动区" % gameplay_theme.display_name
	seed_label.text = "SEED %d" % run_seed
	status_label.text = "%s · 把战利品安全带到撤离点" % gameplay_theme.fantasy
	_refresh_loot_label()
	generation_completed.emit(get_generation_snapshot())
	var world_audio := preload("res://src/audio/WorldAudioEnvironment3D.gd").new()
	world_audio.name = "WorldAudioEnvironment"
	add_child(world_audio)
	world_audio.configure(self, player)
	_cursor_world_ready = true
	call_deferred("_activate_runtime_persistence")


## 子类可在规划失败时阻止出生、生成完成信号与持久化激活。
func _can_finish_layout_bootstrap() -> bool:
	return not _expedition_bootstrap_failed


func _exit_tree() -> void:
	for actor in _preplaced_actor_reserve:
		actor.free()
	_preplaced_actor_reserve.clear()
	_preplaced_nearby_targets.clear()
	_release_fate_preview()
	_fate_ui_resources.release()
	for room_id in _preplaced_staged_actors.keys():
		_free_staged_preplaced(str(room_id))
	if is_instance_valid(_character_panel) and _character_panel.visible:
		Global.release_pause("character_talents")
	if _weapon_talent_pause:
		get_tree().paused = false
	if _encounter_event_director != null:
		_encounter_event_director.cancel_all("scene_unloaded")
	for room_id in _wave_schedule.pending_ids():
		_cancel_room_wave_intermission(str(room_id))
	# Children have already exited here. The exit guard performs the final live capture.
	_unregister_runtime_persistence(false)


func _unregister_runtime_persistence(flush_before_unregister: bool) -> void:
	if not test_mode and BaseManager != null and _runtime_persistence_active:
		BaseManager.unregister_runtime_checkpoint_provider(self, flush_before_unregister)
	_runtime_persistence_active = false


## Tree exit follows reverse insertion order, independently of move_child().
## Reinsert this plain Node after runtime root children so it saves before them.
func _install_runtime_checkpoint_exit_guard() -> void:
	if not is_instance_valid(_runtime_checkpoint_exit_guard):
		_runtime_checkpoint_exit_guard = Node.new()
		_runtime_checkpoint_exit_guard.name = "RuntimeCheckpointExitGuard"
		_runtime_checkpoint_exit_guard.tree_exiting.connect(_on_runtime_checkpoint_guard_exiting)
		add_child(_runtime_checkpoint_exit_guard)
	if not child_entered_tree.is_connected(_keep_runtime_checkpoint_exit_guard_last):
		child_entered_tree.connect(_keep_runtime_checkpoint_exit_guard_last)
	_keep_runtime_checkpoint_exit_guard_last(self)


func _keep_runtime_checkpoint_exit_guard_last(child: Node) -> void:
	if child == _runtime_checkpoint_exit_guard or not _runtime_persistence_active:
		return
	_runtime_checkpoint_guard_reordering = true
	remove_child(_runtime_checkpoint_exit_guard)
	add_child(_runtime_checkpoint_exit_guard)
	_runtime_checkpoint_guard_reordering = false


func _on_runtime_checkpoint_guard_exiting() -> void:
	if not _runtime_checkpoint_guard_reordering:
		_unregister_runtime_persistence(true)


func _activate_runtime_persistence() -> void:
	_restore_and_register_runtime_persistence()
	if _expedition_loading_active:
		set_meta("loading_bootstrap_pending", false)
		_finish_loading_after_persistence("地图已就绪")


func _finish_loading_after_persistence(status: String) -> void:
	if _expedition_loading_active:
		hold_loading_render()
		_freeze_expedition_loading_subtree(self)
		_lock_expedition_loading_player()
		_report_expedition_loading(0.96, status)
		_complete_expedition_loading(false, status)
	_loading_scene_resources.clear()


func _restore_and_register_runtime_persistence() -> void:
	if test_mode or BaseManager == null or not is_inside_tree():
		return
	_configure_character_progression()
	if not _runtime_restore_snapshot.is_empty():
		_begin_character_run(_runtime_restore_snapshot)
	if not _runtime_restore_snapshot.is_empty():
		_restore_runtime_save_snapshot(_runtime_restore_snapshot)
		if not _character_run_id.is_empty():
			var growth: Dictionary = _runtime_restore_snapshot.get("progression_run", {})
			if growth.get("trigger_state") is Dictionary:
				player.restore_character_triggers(growth.trigger_state)
	if not _runtime_base_restore_snapshot.is_empty():
		_restore_base_runtime_save_snapshot(_runtime_base_restore_snapshot)
	if not _runtime_carry_restore_snapshot.is_empty():
		# 独立副本成功撤离的交接只认玩家所有权：世界、房间、坐标一律按落点
		# 场景自己生成，否则会把返航目标改成刚离开的那张关卡地图。
		_restore_carried_ownership(_runtime_carry_restore_snapshot)
		_runtime_carry_restore_snapshot = {}
	if not _runtime_departure_carry_snapshot.is_empty():
		# 基地 → 新行动地图的出发交接：装所有权与状态（背包/主副枪/装备背包/快捷栏/
		# 保险格/HP/手电/钥匙），坐标与房间留给落点场景自己的出生点 —— 远征是
		# 「安全房中心朝前门方向偏 4m」，而 `_resolve_runtime_restore_room()` 会拿基地的
		# `current_room_id=facility` 兜底解析成安全房中心，直接把出生点偏移抹掉。
		_restore_carried_ownership(_runtime_departure_carry_snapshot, false)
		_runtime_departure_carry_snapshot = {}
	if _pending_insurance_return_restore:
		# 中转集合与当前基地检查点必须原子交接；失败时清掉内存投影，
		# 长期中转仍在，下次进入基地可以安全重试且不会复制。
		if BaseManager.commit_pending_insurance_to_runtime(build_runtime_save_snapshot()):
			_pending_insurance_return_restore = false
		else:
			_insurance.clear_all()
			push_error("[Dungeon3D] Failed to commit death-insurance return to the 99F runtime checkpoint")
	_runtime_persistence_active = true
	_try_begin_character_run()
	if _door_fate_active:
		call_deferred("_restore_pending_door_fate_overlay")
	BaseManager.register_runtime_checkpoint_provider(self)
	_install_runtime_checkpoint_exit_guard()
	var special_controller := player.get_special_item_controller()
	if not special_controller.persistent_state_changed.is_connected(_on_runtime_special_item_changed):
		special_controller.persistent_state_changed.connect(_on_runtime_special_item_changed)
	if _inventory != null and not _inventory.inventory_changed.is_connected(_on_runtime_inventory_changed):
		_inventory.inventory_changed.connect(_on_runtime_inventory_changed)
	if _insurance != null and not _insurance.insurance_changed.is_connected(_on_runtime_insurance_changed):
		_insurance.insurance_changed.connect(_on_runtime_insurance_changed)
	if _quick_inventory != null and not _quick_inventory.inventory_changed.is_connected(_on_runtime_quick_inventory_changed):
		_quick_inventory.inventory_changed.connect(_on_runtime_quick_inventory_changed)
	if player != null:
		if not player.weapon_loadout_changed.is_connected(_on_runtime_weapon_changed):
			player.weapon_loadout_changed.connect(_on_runtime_weapon_changed)
		if not player.backpack_equipment_changed.is_connected(_on_runtime_backpack_changed):
			player.backpack_equipment_changed.connect(_on_runtime_backpack_changed)
	BaseManager.queue_runtime_checkpoint("runtime_ready", 0.1)


func _on_runtime_inventory_changed() -> void:
	_queue_runtime_autosave("inventory_changed")


func _on_runtime_special_item_changed() -> void:
	_queue_runtime_autosave("special_item_changed")


func _on_runtime_insurance_changed() -> void:
	_queue_runtime_autosave("insurance_changed")


func _on_runtime_quick_inventory_changed() -> void:
	_queue_runtime_autosave("quick_inventory_changed")


func _on_runtime_weapon_changed(_snapshot: Dictionary) -> void:
	_queue_runtime_autosave("weapon_changed")


func _on_runtime_backpack_changed(_snapshot: Dictionary) -> void:
	_queue_runtime_autosave("backpack_changed")


func _queue_runtime_autosave(reason: String) -> void:
	if _runtime_persistence_active and not _completed and BaseManager != null:
		BaseManager.queue_runtime_checkpoint(reason)


func ai_current_room_id() -> String:
	return _current_room_id


# 运行时存档归属的独立地图 ID。默认空字符串即“旧塔楼/兼容”地图；
# 独立副本（如 RogueMap01）覆盖为自身 ID，实现存档隔离与旧档兼容。
func get_runtime_map_id() -> String:
	return ""

func _configure_character_progression() -> void:
	_ensure_character_progression_service()
	_refresh_character_effects()


func _ensure_character_progression_service() -> void:
	if _character_progression != null:
		return
	var catalog := CHARACTER_CATALOG.read()
	if catalog == null:
		return
	_character_progression = CHARACTER_SERVICE.new()
	_character_progression.configure(catalog, BaseManager.get_character_progression_snapshot,
		_can_allocate_character_talent, BaseManager.commit_character_talent)
	_character_progression.progression_committed.connect(_on_character_progression_committed)
	_character_run = CHARACTER_BRIDGE.new()
	_character_run.configure(catalog, _character_progression)


func _can_allocate_character_talent() -> bool:
	return false


func _open_character_talent_panel() -> void:
	if (_character_progression == null or get_tree().paused or _is_player_dead() or is_main_entry_input_locked()
		or _narrative_holds_player_input() or bool(get_meta("loading_bootstrap_pending", false)) or not _can_switch_weapon_slot()):
		return
	var view := _character_progression.get_progression_view()
	if not view.ok:
		status_label.text = "角色天赋暂不可用"
		return
	if not is_instance_valid(_character_panel):
		_character_panel = CHARACTER_PANEL.new()
		_character_panel.name = "CharacterTalentPanel"
		_character_panel.z_index = 420
		$HUD.add_child(_character_panel)
		_character_panel.closed.connect(_close_character_talent_panel)
		_character_panel.unlock_requested.connect(_unlock_character_talent)
	_character_panel.present_open(view.snapshot, player.get_avatar_customization())
	Global.acquire_pause("character_talents")
	_sync_player_input_lock()


func _close_character_talent_panel() -> void:
	_character_panel.hide()
	Global.release_pause("character_talents")
	_sync_player_input_lock()


func _unlock_character_talent(id: String, rank: int, revision: int) -> void:
	var request := BaseShopService.generate_transaction_id("talent")
	var result := _character_progression.request_talent_unlock(id, rank, revision, request)
	if result.ok:
		_refresh_character_effects()
		_character_panel.set_view(result.snapshot, "" if bool(result.get("duplicate", false)) else id)
		return
	var latest := _character_progression.get_progression_view()
	if latest.ok:
		_character_panel.set_view(latest.snapshot)
	_character_panel.show_message("存档失败，天赋点已保留" if result.code == "save_failed" else "当前无法点亮，请重新选择")


func _on_character_progression_committed(result: Dictionary) -> void:
	if result.cause == "settlement":
		_settled_character_points = int(result.points_delta)


func _character_settlement_suffix() -> String:
	var earned := " · 角色经验 +%d" % _settled_character_xp if _settled_character_xp > 0 else ""
	if _settled_character_points > 0:
		earned += " · 天赋点 +%d" % _settled_character_points
	return earned


func _refresh_character_effects() -> void:
	if _character_progression == null or not is_instance_valid(player):
		return
	var effects := _character_run.get_active_effects()
	if _character_run_id.is_empty():
		var planned := _character_progression.get_planned_effects()
		effects = planned.get("snapshot", {})
	player.apply_character_talent_amounts(CHARACTER_CATALOG.amounts(effects))


func _try_begin_character_run() -> void:
	if not _runtime_persistence_active or _current_room_id.is_empty() or _completed:
		return
	if _runtime_scope_for_save(_runtime_current_floor_index(), _runtime_current_room_id_for_save()) == "combat":
		_begin_character_run()


func _begin_character_run(checkpoint: Dictionary = {}) -> void:
	if _character_run == null or not _character_run_id.is_empty() or _character_run_incompatible:
		return
	var result: Dictionary
	if checkpoint.has("progression_run"):
		result = _character_run.restore_run(_run_id, get_runtime_map_id(), checkpoint.progression_run)
	else:
		result = _character_run.begin_run(_run_id, get_runtime_map_id())
	if not result.ok:
		_character_run_incompatible = true
		_preserved_character_run = checkpoint.get("progression_run")
		push_warning("角色成长状态无法进入本次行动 · %s" % result.code)
		return
	_character_run_id = _run_id
	_settled_character_xp = 0
	_settled_character_points = 0
	_refresh_character_effects()


func _record_character_experience(source_kind: String, event_id: String, content_id: String) -> void:
	if _character_run_id.is_empty() or _completed:
		return
	var result := _character_progression.record_experience_fact({
		"run_id": _character_run_id, "source_kind": source_kind,
		"source_event_id": event_id, "content_id": content_id,
	})
	if result.ok and not result.duplicate:
		_queue_runtime_autosave("character_xp")


func _commit_settlement_with_progression(request: Dictionary, outcome: String) -> Dictionary:
	request["outcome"] = outcome
	if _character_run_id.is_empty():
		return BaseManager.commit_run_settlement(request)
	var transaction_id := str(request.transaction_id)
	var plan := _character_progression.plan_progression_for_settlement(outcome, transaction_id)
	if not plan.ok:
		return {"success": false, "reason": plan.code}
	request["progression_candidate"] = plan.candidate
	var committed := BaseManager.commit_run_settlement(request)
	if committed.success:
		_character_progression.accept_settlement_commit(outcome, transaction_id, not committed.duplicate)
		_settled_character_xp = int(plan.candidate.xp_delta)
	return committed


func _close_character_run() -> void:
	_character_run_incompatible = false
	_preserved_character_run = null
	if not _character_run_id.is_empty() and _character_run.finish_run_handoff(_character_run_id):
		_character_run_id = ""
		player.restore_character_triggers()
		_refresh_character_effects()


func _commit_abandon_return(checkpoint: Dictionary, legacy_reason: String) -> bool:
	if _character_run_id.is_empty():
		return BaseManager.set_active_run_checkpoint(checkpoint, legacy_reason)
	var committed := _commit_settlement_with_progression({
		"transaction_id": _get_run_settlement_transaction_id(false), "success": false,
		"return_checkpoint": checkpoint,
	}, "abandon")
	return bool(committed.get("success", false))


## 普通检查点与成功返航共用所有权快照。世界、门、命运和局内进度只在续档路径采集。
func _build_runtime_player_snapshot() -> Dictionary:
	if player == null or _inventory == null or _insurance == null:
		return {}
	var weapon_items: Array[Dictionary] = []
	for slot_index in range(2):
		weapon_items.append(player.get_equipped_weapon_item_for_slot(slot_index))
	var flashlight := player.get_node_or_null("PlayerFlashlight3D")
	# 场景卸载时子节点可能已经离开 SceneTree；此时读取 global_position 会触发引擎错误。
	# Tower 根节点没有运行时位移，因此本地 position 是安全的最终兜底。
	var position := player.global_position if player.is_inside_tree() else player.position
	var runtime_room_id := _runtime_current_room_id_for_save()
	var runtime_floor_index := _runtime_current_floor_index()
	var snapshot := {
		"valid": true,
		"schema": "runtime_player_state_v2",
		"checkpoint_id": "runtime_player_state_v2",
		"layout_id": "runtime_player_state_v2",
		"scope": _runtime_scope_for_save(runtime_floor_index, runtime_room_id),
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"run_seed": run_seed,
		"run_id": _run_id,
		"current_room_id": runtime_room_id,
		"current_floor_index": runtime_floor_index,
		"player_position": [position.x, position.y, position.z],
		# 玩家根节点同时是固定俯视相机的父节点，不能持久化角色朝向。
		# 武器/角色朝向由 aim_yaw 与表现层单独管理；保留字段仅用于旧存档结构兼容。
		"player_rotation_y": 0.0,
		"player_hp": player.current_hp,
		"inventory_capacity": _inventory.get_capacity(),
		"inventory_slots": _inventory.get_slots_snapshot(),
		"insurance_capacity": _insurance.get_max_slots(),
		"insurance_slots": _insurance.get_slots_snapshot(),
		"equipped_weapon_items": weapon_items,
		"active_weapon_slot": player.get_active_weapon_slot(),
		"weapon_holstered": player.weapon_holstered,
		"equipped_backpack_item": player.get_equipped_backpack_item(),
		"special_items": player.get_special_item_controller().export_state(),
		"flashlight_module_id": flashlight.get_module_id() if flashlight != null else "basic",
		"flashlight_charge_ratio": flashlight.get_charge_ratio() if flashlight != null else 1.0,
		"quick_item_slots": _quick_inventory.get_slots_snapshot(),
		"quick_item_ids": _quick_item_ids.duplicate(),
		"room_key_count": 0,
		"run_value": _run_value,
		"kills": _kills,
		"run_currency": GameManager.currency,
		"trade_extraction_unlocked": _trade_extraction_unlocked,
		"trade_extraction_room_id": _trade_extraction_room_id,
		"merchant_stock": _merchant_service.export_stock_snapshot() if _merchant_service != null else {
			"schema": "run_merchant_stock_v1", "stocks": {},
		},
		"runtime_map_id": get_runtime_map_id(),
	}
	return snapshot


## 存档管理器独占返回值，可修改或入队。子类也须返回新快照，不能移交仍在使用的缓存。
func take_runtime_checkpoint_snapshot() -> Dictionary:
	return build_runtime_save_snapshot()


func build_runtime_save_snapshot() -> Dictionary:
	var snapshot := _build_runtime_player_snapshot()
	if snapshot.is_empty():
		return {}
	snapshot["edge_states"] = _open_edges.duplicate(true)
	var world_state := _build_runtime_world_save_snapshot()
	if snapshot.scope == "combat" and not _character_run_id.is_empty():
		snapshot["progression_run"] = _character_run.export_run_state()
		snapshot.progression_run["trigger_state"] = player.export_character_triggers()
	elif snapshot.scope == "combat" and _preserved_character_run != null:
		snapshot["progression_run"] = _preserved_character_run
	snapshot["fate_run_state"] = {
		"version": 1,
		"player": player.export_fate_snapshot(),
		"world": export_world_fate_snapshot(),
		"bridge": FateCardGameBridge.export_fate_snapshot(),
		"economy": _fate_economy.export_snapshot(),
		"door": _export_door_fate_snapshot(),
		"character_delivery": _export_character_fate_delivery_snapshot(),
	}
	return RUN_PERSISTENCE_SERVICE.finalize_runtime_snapshot(snapshot, world_state)


func _runtime_current_floor_index() -> int:
	return 0


func _runtime_current_room_id_for_save() -> String:
	# 在子图里存档时**不能**把 `secret_*` 写进去：那个 id 不在 `_room_by_id` 里，
	# 续局按它取房只会得到 null，玩家会被丢进一个没有房间的世界。
	# 回落到最近一次主图房间 —— 子图本来就不参与存档（它不在 `_records`、
	# 不写全层地图、刷出来的怪也不进 segment 状态）。
	if _secret_branch_room_ids.has(_current_room_id):
		return _last_main_room_id
	return _current_room_id


func _runtime_scope_for_save(_floor_index: int, room_id: String) -> String:
	return "base" if room_id == "facility" else "combat"


## 只有仍在塔内的行动快照才续局。99F/100F 的基地快照只记录上次
## 下线所在楼层，下一次进入按固定基地出生点重建，不能把玩家投回旧的任意坐标。
func _is_combat_runtime_snapshot(snapshot: Dictionary) -> bool:
	if not RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(snapshot):
		return false
	# 97F 出发交接来自 combat 域，却已经不是可续用的塔楼世界。
	# 读取失败回到塔楼时仍只装回携带物，不恢复 98F/97F 的旧落点或行动身份。
	# 普通基地快照仍走原 base 分支，普通未标记的塔楼战斗仍可续局。
	if str(snapshot.get("scope", "")) == "base" or _is_mission_operations_departure_carry_snapshot(snapshot):
		return false
	# v1 旧档没有 scope；只要并非99F facility，按原行动快照兼容恢复。
	return str(snapshot.get("current_room_id", "")) != "facility"


const SUCCESSFUL_EXTRACTION_CARRY_KEY := "successful_extraction_carry"
const EQUIPPED_FIREARM_CARRY_KEY := "equipped_firearm_return"

## 基地 → 新行动地图（远征情报室传送）的出发交接标记。
##
## 起因（2026-09-26 实测 bug）：基地快照的身份是塔楼 —— `scope=base` 且
## `runtime_map_id` 为空串；而远征场景的身份是 `expedition_01`。三条既有恢复通道
## 的判据全都要求地图 ID 相同（见 `_snapshot_matches_runtime_map`），于是这一跳
## 被整条丢弃：玩家带着 99F 基地的背包与主副枪出发，进远征却只剩空背包 +
## 白送武器 + 保底备弹。业主裁定「远征入场必然带着 99F 基地的所有物品和状态入场」，
## 故新增本标记：目的地图命中它时**只交接玩家所有权与状态，不再要求地图 ID 相同，
## 也绝不恢复塔楼世界、房间进度与坐标**（远征是单层独立关卡，塔楼世界对它无意义）。
##
## 判据必须是显式的：基地快照本身就是 `scope=base` + 空 map id，光看这两项无法把它
## 与「塔楼自己的基地快照」区分开 —— 后者必须连世界一起恢复，所以不能放宽
## `_snapshot_matches_runtime_map()`，只能新增标记。
const MISSION_OPERATIONS_DEPARTURE_CARRY_KEY := "mission_operations_departure_carry"


## 独立副本「撤离信号塔」成功返航写入的所有权交接快照。它与可续局行动快照
## 互斥：标记存在时只交接携带物，绝不把玩家送回刚撤离的那张关卡地图。
func _is_successful_extraction_carry_snapshot(snapshot: Dictionary) -> bool:
	if not RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(snapshot):
		return false
	return bool(snapshot.get(SUCCESSFUL_EXTRACTION_CARRY_KEY, false))


func _is_equipped_firearm_carry_snapshot(snapshot: Dictionary) -> bool:
	return RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(snapshot) and bool(snapshot.get(EQUIPPED_FIREARM_CARRY_KEY, false))


## 基地 → 新行动地图的出发交接快照（见 `MISSION_OPERATIONS_DEPARTURE_CARRY_KEY`）。
## 与 `_is_successful_extraction_carry_snapshot` 同构：同样只交接玩家所有权与状态。
func _is_mission_operations_departure_carry_snapshot(snapshot: Dictionary) -> bool:
	if not RUN_PERSISTENCE_SERVICE.supports_runtime_snapshot(snapshot):
		return false
	return bool(snapshot.get(MISSION_OPERATIONS_DEPARTURE_CARRY_KEY, false))


## 运行时存档按 runtime_map_id 隔离：旧塔楼（空）只匹配缺失/空的 map id，
## 独立副本只匹配自身 ID，互不续对方的局。
func _snapshot_matches_runtime_map(snapshot: Dictionary) -> bool:
	var snapshot_map := str(snapshot.get("runtime_map_id", ""))
	var self_map := get_runtime_map_id()
	if self_map.is_empty():
		return snapshot_map.is_empty()
	return snapshot_map == self_map


func _build_runtime_world_save_snapshot() -> Dictionary:
	_capture_loaded_runtime_rooms()
	var world_state := RUN_PERSISTENCE_SERVICE.build_world_state(
		"dungeon_world_state_v1", _segment_runtime_state,
		{"narrative_spawned_keys": _narrative_spawned_keys}
	)
	world_state["encounter_events"] = _encounter_event_director.export_snapshot() if _encounter_event_director != null else {
		"schema_version": 1, "next_instance_number": 1, "instances": [],
	}
	world_state["roaming_elite"] = _roaming_elite.export_snapshot()
	_export_flow_integration_state(world_state)
	return world_state


func _restore_runtime_save_snapshot(snapshot: Dictionary) -> void:
	if not _restore_runtime_world_save_snapshot(snapshot):
		# 世界布局或版本校验失败时保留玩家所有权数据，但拒绝使用旧房间和坐标。
		# 子类可据此回退基地/入口安全点，不能把角色投放进半生成世界。
		snapshot = snapshot.duplicate(true)
		snapshot["world_restore_failed"] = true
		snapshot["current_room_id"] = ""
		snapshot["player_position"] = []
		# 世界被拒绝时路线、商人和撤离解锁也属于旧世界，不能混入新布局。
		snapshot["edge_states"] = {}
		snapshot.erase("merchant_stock")
		snapshot["trade_extraction_unlocked"] = false
		snapshot["trade_extraction_room_id"] = ""
	_restore_carried_ownership(snapshot)
	_restore_active_special_skill(snapshot)
	if not _fate_door_snapshot_to_restore.is_empty():
		call_deferred("_restore_pending_door_fate_overlay")
	_restore_merchant_stock_from_snapshot(snapshot)
	_trade_extraction_unlocked = bool(snapshot.get("trade_extraction_unlocked", false)) and _merchant_unlocks_trade_extraction
	_trade_extraction_room_id = str(snapshot.get("trade_extraction_room_id", "")) if _merchant_unlocks_trade_extraction else ""
	if _merchant_unlocks_trade_extraction and _trade_extraction_unlocked and not _trade_extraction_room_id.is_empty():
		var trade_room := _room_by_id.get(_trade_extraction_room_id) as DungeonRoom3D
		if trade_room != null:
			_ensure_conditional_extraction("TRADE", trade_room, Vector3(-4.0, 0.0, 3.0))


func _restore_active_special_skill(snapshot: Dictionary) -> void:
	if not _is_combat_runtime_snapshot(snapshot) or not _snapshot_matches_runtime_map(snapshot):
		return
	if _is_successful_extraction_carry_snapshot(snapshot) or _is_mission_operations_departure_carry_snapshot(snapshot):
		return
	var special_state: Variant = snapshot.get("special_items", {})
	var legacy_count := 0
	if special_state is Dictionary and str(special_state.get("schema", "")) == SpecialItemController3D.LEGACY_SCHEMA:
		legacy_count = _inventory.get_item_count(str(special_state.get("item_id", "")))
	player.get_special_item_controller().restore_state(special_state, legacy_count)


func _restore_base_runtime_save_snapshot(snapshot: Dictionary) -> void:
	var restored := snapshot.duplicate(true)
	var world_restored := _restore_runtime_world_save_snapshot(snapshot)
	if not world_restored:
		restored["world_restore_failed"] = true
	var base_room_id := "facility" if _room_by_id.has("facility") else "start"
	var base_room := _room_by_id.get(base_room_id) as DungeonRoom3D
	if base_room == null:
		push_error("[Dungeon3D] Base snapshot has no safe spawn room")
		return
	var already_active := base_room.get_stream_state() == DungeonRoom3D.STREAM_ACTIVE
	restored["current_room_id"] = base_room_id
	var safe_position := _base_runtime_restore_position(base_room)
	restored["player_position"] = [safe_position.x, safe_position.y, safe_position.z]
	_restore_carried_ownership(restored)
	# 出生装配可先激活基地，晚到的磁盘档不会再触发 DATA_ONLY → ACTIVE。
	# 只在这个入口补一次回灌，不能靠每次开门重放旧快照。
	if world_restored and already_active:
		_restore_room_runtime_state(base_room_id)
	_restore_merchant_stock_from_snapshot(snapshot)


func _restore_merchant_stock_from_snapshot(snapshot: Dictionary) -> void:
	_merchant_stock_restore_failed = false
	_merchant_service = RUN_MERCHANT_SERVICE_SCRIPT.new()
	if not snapshot.has("merchant_stock"):
		return # 旧档：本局尚未生成商人货架。
	var stock_value: Variant = snapshot.get("merchant_stock")
	if not stock_value is Dictionary or not _merchant_service.restore_stock_snapshot(stock_value as Dictionary):
		_merchant_stock_restore_failed = true
		push_warning("[Dungeon3D] Merchant stock snapshot rejected; merchant stays closed")


func _base_runtime_restore_position(room: DungeonRoom3D) -> Vector3:
	return room.global_position + Vector3.UP * 0.05


## 玩家携带物的所有权恢复 —— 世界、房间与坐标不归这里管。
## 独立副本「撤离信号塔成功返航」只走这一半（见 `_runtime_carry_restore_snapshot`），
## 因此它必须自洽：按快照整格装回，重复调用幂等，不会留下第二份实例。
##
## `restore_location=false` 是「基地 → 新行动地图」出发交专用的读法（见
## `MISSION_OPERATIONS_DEPARTURE_CARRY_KEY`）：所有权与状态照常装回，但房间与坐标
## 一律留给落点场景自己的出生点。不这么做的话，基地快照的 `current_room_id=facility`
## 会在目的地图里被 `_resolve_runtime_restore_room()` 兜底解析成"入口安全房"，
## 把远征刻意的出生点偏移（安全房中心朝前门偏 4m）直接抹掉。
func _export_door_fate_snapshot() -> Dictionary:
	var cards: Array = []
	for index in range(_door_fate_choices.size()):
		var card := _door_fate_choices[index]
		cards.append({
			"stable_card_id": card.get_stable_card_id(),
			"orientation": "REVERSED" if card.is_reversed() else "UPRIGHT",
			"orientation_roll": card.orientation_roll,
			"purchased": bool(_door_fate_purchased[index]) if index < _door_fate_purchased.size() else false,
			"price": int(_fate_door_quote.get(card.get_stable_card_id(), _fate_price(card))),
		})
	return {
		"schema_version": 2,
		"policy": _fate_offer_policy_snapshot.duplicate(true),
		"active": _door_fate_active,
		"source": _fate_offer_source,
		"pickup_id": _fate_offer_pickup_id,
		"offer_id": _fate_door_offer_id,
		"price_index": _fate_offer_price_index,
		"from_id": _pending_fate_door_from_id,
		"target_id": _pending_fate_door_target_id,
		"closing": false,
		"cards": cards,
		"quotes": _fate_door_quote.duplicate(true),
		"claimed_pickups": _fate_pickup_claimed.duplicate(true),
	}


func _import_door_fate_snapshot(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var snapshot: Dictionary = value as Dictionary
	var schema_version := int(snapshot.get("schema_version", 0))
	if schema_version not in [1, 2]:
		return false
	var restored_cards: Array[FateCard] = []
	var restored_purchased: Array[bool] = []
	var had_saved_candidates := false
	for row_value in snapshot.get("cards", []) as Array:
		if not row_value is Dictionary:
			return false
		var row: Dictionary = row_value as Dictionary
		var stable_id := str(row.get("stable_card_id", ""))
		had_saved_candidates = true
		if stable_id == "fate_sun_key":
			continue
		var card: FateCard = null
		for candidate in FateCardPresets.door_reward_presets():
			if candidate.get_stable_card_id() == stable_id:
				card = candidate
				break
		if card == null:
			return false
		var orientation := FateCard.Orientation.REVERSED if str(row.get("orientation", "UPRIGHT")) in ["REVERSED", "逆位"] else FateCard.Orientation.UPRIGHT
		card.set_orientation(orientation, float(row.get("orientation_roll", 0.0)))
		restored_cards.append(card)
		restored_purchased.append(bool(row.get("purchased", false)))
	_fate_offer_policy_snapshot = (snapshot.get("policy", {}) as Dictionary).duplicate(true)
	_fate_offer_source = str(snapshot.get("source", "door"))
	_fate_offer_pickup_id = str(snapshot.get("pickup_id", ""))
	_door_fate_choices.assign(restored_cards)
	_door_fate_purchased.assign(restored_purchased)
	_fate_door_offer_id = maxi(0, int(snapshot.get("offer_id", 0)))
	# 旧档没有这一项 ⇒ 0 ⇒ 报价序号退回「用门序号」（历史口径；固定价下该序号已不影响价格）。
	_fate_offer_price_index = maxi(0, int(snapshot.get("price_index", 0)))
	_fate_door_quote = (snapshot.get("quotes", {}) as Dictionary).duplicate(true)
	_fate_door_quote.erase("fate_sun_key")
	# 2026-11-20：恢复到正式入口后，**未购**候选一律按当前固定售价重新报价，
	# 旧档里的参考收益价/保底压价不得把报价带回旧口径。已购位的报价属于已成交记录，
	# 保持原值不重写（该位本来就不可再购买）。
	for index in range(restored_cards.size()):
		if bool(restored_purchased[index]) if index < restored_purchased.size() else false:
			continue
		var restored_card: FateCard = restored_cards[index]
		_fate_door_quote[restored_card.get_stable_card_id()] = _fate_fixed_price(restored_card)
	_fate_pickup_claimed = (snapshot.get("claimed_pickups", {}) as Dictionary).duplicate(true)
	# 过渡档可能已有 pickup offer 而尚未写 claimed_pickups；冻结候选就是已认领证据。
	if (_fate_offer_source == "pickup" or _fate_offer_source == "room_clear") and not _fate_offer_pickup_id.is_empty() and had_saved_candidates:
		# 存档里有候选卡 ⇒ 这张报价已经开过并已认领。房间清房卡与箱子凭据共用这本账，
		# 少写一个来源就会「读档后清房卡又弹一次、再买一遍」。
		_fate_pickup_claimed[_fate_offer_pickup_id] = true
	_pending_fate_door_from_id = str(snapshot.get("from_id", ""))
	_pending_fate_door_target_id = str(snapshot.get("target_id", ""))
	_door_fate_active = bool(snapshot.get("active", false)) and not restored_cards.is_empty()
	_fate_door_snapshot_to_restore = snapshot.duplicate(true) if (
		_door_fate_active or not _pending_fate_door_target_id.is_empty()
	) else {}
	return true


func _restore_pending_door_fate_overlay() -> void:
	if _fate_door_snapshot_to_restore.is_empty() or _fate_overlay != null:
		return
	_fate_door_snapshot_to_restore = {}
	if not _door_fate_active:
		# 旧档只有门目标但没有冻结候选时，只完成流送，不补抽新卡。
		_commit_pending_fate_door_streaming()
		return
	_build_door_fate_overlay()
	for index in range(_door_fate_purchased.size()):
		if not _door_fate_purchased[index]:
			continue
		var button := _fate_choice_button(index)
		if button != null:
			button.set_meta("tarot_purchased", true)
			_flip_fate_card_to_back(button, index)
	_refresh_door_fate_prices()
	_sync_player_input_lock()
	if is_instance_valid(_fate_tutorial):
		_fate_tutorial.call("notify_offer_open", _fate_offer_pickup_id, _fate_door_offer_id)
		_fate_tutorial.call("restore_offer_assembly", _fate_offer_pickup_id, _fate_door_offer_id)


func _restore_carried_ownership(snapshot: Dictionary, restore_location := true) -> void:
	# 角色在位置恢复期间保持无命运效果，避免安全落点被算成一次进房奖励。
	player.reset_character_fate_state()
	var fate: Variant = snapshot.get("fate_run_state", {})
	var resume_fate: bool = fate is Dictionary and int((fate as Dictionary).get("version", 0)) == 1 and not bool(snapshot.get(SUCCESSFUL_EXTRACTION_CARRY_KEY, false)) and not bool(snapshot.get(MISSION_OPERATIONS_DEPARTURE_CARRY_KEY, false))
	if resume_fate and not bool(snapshot.get("world_restore_failed", false)):
		import_world_fate_snapshot(fate.get("world"))
		_fate_economy.import_snapshot(fate.get("economy", {}))
		_import_door_fate_snapshot(fate.get("door", {}))
		_import_character_fate_delivery_snapshot(fate.get("character_delivery", {}))
	else:
		import_world_fate_snapshot({})
	var backpack := snapshot.get("equipped_backpack_item", {}) as Dictionary
	if player.has_method("clear_equipped_backpack"):
		player.clear_equipped_backpack()
	if not backpack.is_empty():
		player.equip_backpack_item(backpack)
	_inventory.set_capacity(maxi(1, int(snapshot.get("inventory_capacity", BASE_INVENTORY_CAPACITY))))
	var inventory_slots: Variant = snapshot.get("inventory_slots", [])
	if inventory_slots is Array:
		_inventory.restore_slots_snapshot(inventory_slots as Array)
	_insurance.set_max_slots(maxi(16, int(snapshot.get("insurance_capacity", _insurance.get_max_slots()))))
	var insurance_slots: Variant = snapshot.get("insurance_slots", [])
	if insurance_slots is Array and not (_pending_insurance_return_restore and _is_equipped_firearm_carry_snapshot(snapshot)):
		_insurance.restore_slots_snapshot(insurance_slots as Array)
	player.clear_all_equipped_weapons()
	player.clear_fate_weapon_cache_for_restore()
	var weapon_items: Variant = snapshot.get("equipped_weapon_items", [])
	if weapon_items is Array:
		for slot_index in mini(2, (weapon_items as Array).size()):
			var item: Variant = (weapon_items as Array)[slot_index]
			if item is Dictionary and not (item as Dictionary).is_empty():
				player.equip_weapon_item_to_slot(item as Dictionary, slot_index)
	var active_slot := clampi(int(snapshot.get("active_weapon_slot", 0)), 0, 1)
	if not player.get_equipped_weapon_item_for_slot(active_slot).is_empty():
		player.switch_weapon_slot(active_slot)
	player.set_weapon_holstered(bool(snapshot.get("weapon_holstered", false)))
	var flashlight := player.get_node_or_null("PlayerFlashlight3D")
	if flashlight != null:
		player.restore_flashlight_module(str(snapshot.get("flashlight_module_id", "basic")))
		flashlight.set_charge_ratio(float(snapshot.get("flashlight_charge_ratio", 1.0)))
	var quick_slots: Variant = snapshot.get("quick_item_slots", [])
	if quick_slots is Array and not (quick_slots as Array).is_empty():
		_quick_inventory.restore_slots_snapshot(quick_slots as Array)
	else:
		# v2旧档的快捷栏只是背包物品ID引用。首次恢复时把对应整组物品
		# 原子迁入真实快捷槽，避免新旧模型同时拥有同一件物品。
		var legacy_quick_ids := snapshot.get("quick_item_ids", ["", ""]) as Array
		for quick_index in mini(2, legacy_quick_ids.size()):
			var item_id := str(legacy_quick_ids[quick_index])
			var source_slot := _find_inventory_item_slot(item_id)
			if source_slot >= 0:
				_move_inventory_item_to_quick(source_slot, quick_index)
	_sync_quick_item_ids()
	# 旧存档里的房间钥匙字段只读兼容并零化，不恢复旧钥匙。
	_room_key_count = 0
	_run_value = maxi(0, int(snapshot.get("run_value", 0)))
	_kills = maxi(0, int(snapshot.get("kills", 0)))
	GameManager.currency = maxi(0, int(snapshot.get("run_currency", 0)))
	GameManager.currency_changed.emit(GameManager.currency)
	# 出发只交接玩家。即使旧世界与落点地图存在同名的门边，也不能沿用旧开门状态。
	var departure_carry_only := not restore_location and _is_mission_operations_departure_carry_snapshot(snapshot)
	var restored_edges := RUN_PERSISTENCE_SERVICE.merge_known_edge_states(
		_open_edges, {} if departure_carry_only else snapshot.get("edge_states", {})
	)
	for edge_value in restored_edges.keys():
		var edge := str(edge_value)
		var opened := bool(restored_edges[edge_value])
		_open_edges[edge] = opened
		var edge_rooms := edge.split("|", false, 1)
		if edge_rooms.size() == 2:
			_refresh_edge_visuals(edge_rooms[0], edge_rooms[1], opened)
	if not restored_edges.is_empty():
		minimap.configure(_records, _open_edges)
	if restore_location:
		var room := _resolve_runtime_restore_room(snapshot)
		if room != null:
			_current_room_id = ""
			_on_room_entered(room)
		var saved_position: Variant = snapshot.get("player_position", [])
		var restore_position := _runtime_restore_fallback_position(room)
		if saved_position is Array and (saved_position as Array).size() >= 3:
			var candidate_position := Vector3(
				float((saved_position as Array)[0]),
				float((saved_position as Array)[1]),
				float((saved_position as Array)[2]),
			)
			if room != null and _is_runtime_restore_position_valid(room, candidate_position):
				restore_position = candidate_position
		if room != null:
			player.global_position = restore_position
			player.velocity = Vector3.ZERO
		# 旧存档曾写入约 +/-PI 的玩家根节点旋转，恢复后会连同子相机一起掉头，
		# 造成整幅画面与输入的屏幕相对方向同时反转。固定相机项目中根节点必须归零。
		player.rotation.y = 0.0
	player.import_fate_snapshot(fate.get("player", {}) if resume_fate else {})
	FateCardGameBridge.set_player(player)
	FateCardGameBridge.import_fate_snapshot(fate.get("bridge", {}) if resume_fate else {})
	player.current_hp = clampi(int(snapshot.get("player_hp", player.current_hp)), 1, player.max_hp)
	player.hp_changed.emit(player.current_hp, player.max_hp)
	if _inventory_ui != null:
		_inventory_ui.set_quick_item_module(_quick_inventory)
	_refresh_quick_item_hud()
	_refresh_loot_label()
	# 边状态恢复可能重新推开共享入口；封门事实须在边投影之后再应用。
	for sealed_room_id in _sealed_rooms.keys():
		set_room_seal(str(sealed_room_id), true, str(_sealed_rooms[sealed_room_id]))


func _export_flow_integration_state(world_state: Dictionary) -> void:
	world_state["room_encounter_flow"] = {
		"fired": _room_encounters_fired.duplicate(true),
		"active": _room_encounter_active.duplicate(true),
		"sealed": _sealed_rooms.duplicate(true),
		"completed_history": _encounter_event_completed_history.duplicate(),
		"event_resolved": _resolved_event_rooms.duplicate(true),
		"event_combat": _event_combat_rooms.duplicate(true),
	}
	world_state["clear_drop_plans"] = _clear_drop_plans.duplicate(true)
	world_state["clear_drop_config"] = _clear_drop_config.duplicate(true)
	world_state["clear_drop_delivery"] = _clear_drop_delivery.duplicate(true)
	world_state["clear_drop_settled"] = _clear_drop_settled.duplicate(true)
	world_state["flow_barks_fired"] = _flow_barks_fired.duplicate(true)
	world_state["flow_bark_first_run"] = _flow_bark_first_run


func _import_flow_integration_state(world_state: Dictionary) -> void:
	_clear_drop_plans = (world_state.get("clear_drop_plans", {}) as Dictionary).duplicate(true)
	_clear_drop_delivery = (world_state.get("clear_drop_delivery", {}) as Dictionary).duplicate(true)
	_clear_drop_settled = (world_state.get("clear_drop_settled", {}) as Dictionary).duplicate(true)
	if not world_state.has("clear_drop_plans"):
		_migrate_legacy_clear_drop_plans(world_state)
	_flow_barks_fired = (world_state.get("flow_barks_fired", {}) as Dictionary).duplicate(true)
	_flow_bark_first_run = bool(world_state.get("flow_bark_first_run", false))
	var flow := world_state.get("room_encounter_flow", {}) as Dictionary
	_room_encounters_fired = (flow.get("fired", {}) as Dictionary).duplicate(true)
	_room_encounter_active = (flow.get("active", {}) as Dictionary).duplicate(true)
	_sealed_rooms = (flow.get("sealed", {}) as Dictionary).duplicate(true)
	_encounter_event_completed_history.assign(flow.get("completed_history", []))
	if flow.has("event_resolved"):
		_resolved_event_rooms = (flow["event_resolved"] as Dictionary).duplicate(true)
	if flow.has("event_combat"):
		_event_combat_rooms = (flow["event_combat"] as Dictionary).duplicate(true)
	# 旧档只认冻结 Director，不根据当前关卡重新编译已开始的遭遇。
	if _encounter_event_director != null:
		for row in _encounter_event_director.get_snapshot_rows():
			var room_id := str(row.get("room_id", ""))
			if str(row.get("event_id", "")) != "room_encounter:%s" % room_id:
				continue
			_room_encounters_fired[room_id] = true
			if not bool(row.get("terminal", false)):
				_room_encounter_active[room_id] = str(row["instance_id"])
			else:
				_room_encounter_active.erase(room_id)
	for room_id in _room_by_id:
		var room := _room_by_id[room_id] as DungeonRoom3D
		var saved := _segment_runtime_state.get(room_id, {}) as Dictionary
		var progress := (world_state.get("room_progress", {}) as Dictionary).get(room_id, {}) as Dictionary
		if flow.is_empty() and _room_has_encounter_trigger(room) and (bool(progress.get("spawned", false)) or bool(saved.get("cleared", false)) or not (saved.get("enemies", []) as Array).is_empty()):
			_room_encounters_fired[room_id] = true
		if _sealed_rooms.has(room_id):
			set_room_seal(str(room_id), true, str(_sealed_rooms[room_id]))
		elif _room_encounter_active.has(room_id) and bool(room.encounter.get("seal_room", true)):
			set_room_seal(str(room_id), true, "encounter")


## 缺计划的历史档保留原奖励；仅兼容生成剥离本次新增覆盖和强制弹种。
##
## 2026-12-02：配置源改用**当前关卡配置**，不再读存档里冻结的 `clear_drop_config`。
## 旧档那份是 2026-11-07 口径（`chest_chance = 1.0` = 清房必掉），拿它迁移会让
## 读旧档后每间战斗房都被判成「必刷一只箱」—— 那是旧语义，不是点位制。
func _migrate_legacy_clear_drop_plans(world_state: Dictionary) -> void:
	var source := _clear_drop_config
	if source.is_empty():
		source = world_state.get("clear_drop_config", {}) as Dictionary
	var config := source.duplicate(true)
	# 只保留**决定出不出箱**的键，其余覆盖一律剥掉：
	#   · `chest_chance` 必须留 —— 远征01 `room_02` 的 `1.0` 是首枪保底的载体，
	#     整段抹掉会让旧档在 room_02 掷到 `none`，保底永久丢失（用例曾报「历史首枪保底丢失」）；
	#   · `grants` / `additional_weapon`（逐房小包与紫枪）剥掉 —— 旧档不该因为迁移凭空多出奖励；
	#   · `fate_card_chance` / `fate_common_offer` 已退役，剥掉。
	var raw_overrides := config.get("room_overrides", {}) as Dictionary
	if not raw_overrides.is_empty():
		var sanitized_overrides := {}
		for room_key in raw_overrides:
			var override := raw_overrides[room_key] as Dictionary
			var kept := {}
			for key in ["chest_chance", "mimic_chance"]:
				if override.has(key):
					kept[key] = override[key]
			sanitized_overrides[room_key] = kept
		config["room_overrides"] = sanitized_overrides
	for entry: Dictionary in config.get("room_guarantees", []):
		entry.erase("bullet_module_id")
	var legacy_service = CLEAR_DROP_SERVICE_SCRIPT.new()
	if not bool(legacy_service.configure(config).get("ok", false)) or not legacy_service.is_configured():
		return
	var segments := world_state.get("segment_runtime_state", {}) as Dictionary
	var progress := world_state.get("room_progress", {}) as Dictionary
	for room_id in _room_by_id:
		var room := _room_by_id[room_id] as DungeonRoom3D
		var saved := segments.get(room_id, {}) as Dictionary
		var state := progress.get(room_id, {}) as Dictionary
		var chests := saved.get("treasure_chests", {}) as Dictionary
		var existing := chests.get("drop_%s" % room_id, {}) as Dictionary
		var frozen := saved.get("clear_drop_plan", {}) as Dictionary
		if not frozen.is_empty():
			_clear_drop_plans[room_id] = frozen.duplicate(true)
		elif not (existing.get("config", {}) as Dictionary).is_empty():
			_clear_drop_plans[room_id] = {"kind": "chest", "chest": (existing["config"] as Dictionary).duplicate(true), "grants": [], "additional_weapon": {}}
		else:
			_clear_drop_plans[room_id] = legacy_service.roll_room_drop(str(room_id), "boss" if room.room_type == "BOSS" else "content", run_seed)
		# 已落地/已开箱的账本拥有原奖励，不能迁移为第二次产出。
		var already_delivered := not existing.is_empty() or bool(saved.get("clear_drop_settled", false)) or _clear_drop_settled.has(room_id)
		if room.room_type == "BOSS":
			already_delivered = already_delivered or _legacy_boss_reward_claimed()
		elif frozen.is_empty() and str((_clear_drop_plans[room_id] as Dictionary).get("kind", "none")) != "chest" and bool(saved.get("cleared", state.get("cleared", false))):
			# 旧item分支无独立交付账；已清房视为原奖励已兑现，避免补发。
			already_delivered = true
		if already_delivered:
			_clear_drop_settled[room_id] = true


func _legacy_boss_reward_claimed() -> bool:
	return false


## JSON 存盘时保留冻结队列中的世界坐标类型，不让 Vector3 变成不可恢复的字符串。
func _flow_pack(value: Variant) -> Variant:
	if value is Vector3:
		return {"flow_vector3": [value.x, value.y, value.z]}
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _flow_pack(value[key])
		return out
	if value is Array:
		var out: Array = []
		for entry in value:
			out.append(_flow_pack(entry))
		return out
	return value


func _flow_unpack(value: Variant) -> Variant:
	if value is Dictionary:
		if value.has("flow_vector3"):
			var point: Array = value["flow_vector3"]
			return Vector3(float(point[0]), float(point[1]), float(point[2]))
		var out := {}
		for key in value:
			out[key] = _flow_unpack(value[key])
		return out
	if value is Array:
		var out: Array = []
		for entry in value:
			out.append(_flow_unpack(entry))
		return out
	return value


func _export_delayed_room_spawns(room_id: String) -> Array:
	var out: Array = []
	for entry: Dictionary in _pending_delayed_spawns.get(room_id, []):
		out.append({
			"config": _flow_pack(entry["config"]),
			"position": _flow_pack(entry["position"]),
			"remaining_sec": maxf(0.0, float(int(entry.get("due_msec", 0)) - Time.get_ticks_msec()) / 1000.0),
		})
	return out


func _restore_runtime_world_save_snapshot(snapshot: Dictionary) -> bool:
	_segment_runtime_state = RUN_PERSISTENCE_SERVICE.read_segment_runtime_state(snapshot)
	_ensure_roaming_elite()
	_roaming_elite.import_snapshot((snapshot.get("world_state", {}) as Dictionary).get("roaming_elite", {}) as Dictionary)
	if _encounter_event_director != null:
		var encounter_world_state: Dictionary = snapshot.get("world_state", {}) as Dictionary
		var encounter_state: Variant = encounter_world_state.get("encounter_events", {})
		if encounter_state is Dictionary:
			_encounter_event_director.import_snapshot(encounter_state as Dictionary)
	_import_flow_integration_state(snapshot.get("world_state", {}) as Dictionary)
	_restore_narrative_spawned_keys(snapshot)
	# 旧档自愈：老版本收尾被吞掉会留下「事件已完成、房间没肃清」的死锁存档（门还锁着、地上没箱）。
	# 延迟一帧等房间/玩家/小地图稳定，再按只读账补跑一次清房链；幂等，且有活体时不动。
	call_deferred("_settle_orphaned_completed_encounters")
	return true


## 收尾孤儿自愈：判定只读既有账 —— 事件已记为完成、房间仍未肃清、场上真的空了。
## 三条同时成立才补跑 `_try_settle_encounter_room_clear`，因此不会替玩家清掉还没打完的房；
## 已清房 / 未完成 / 还有活体的房间一律跳过。
func _settle_orphaned_completed_encounters() -> void:
	for room_id_value in _room_by_id.keys():
		var room_id := str(room_id_value)
		var room := _room_by_id.get(room_id) as DungeonRoom3D
		if room == null or room.cleared:
			continue
		if "room_encounter:%s" % room_id not in _encounter_event_completed_history:
			continue
		_try_settle_encounter_room_clear(room_id)


func _restore_narrative_spawned_keys(snapshot: Dictionary) -> void:
	_narrative_spawned_keys.clear()
	var world_state := snapshot.get("world_state", {}) as Dictionary
	var saved_keys: Variant = world_state.get("narrative_spawned_keys", {})
	if saved_keys is Dictionary:
		for key_value in (saved_keys as Dictionary).keys():
			var key := str(key_value)
			if not key.is_empty() and bool((saved_keys as Dictionary)[key_value]):
				_narrative_spawned_keys[key] = true


func _resolve_runtime_restore_room(snapshot: Dictionary) -> DungeonRoom3D:
	return _room_by_id.get(str(snapshot.get("current_room_id", ""))) as DungeonRoom3D


func _runtime_restore_fallback_position(room: DungeonRoom3D) -> Vector3:
	return room.global_position + Vector3.UP * 0.05 if room != null else Vector3.ZERO


func _is_runtime_restore_position_valid(room: DungeonRoom3D, world_position: Vector3) -> bool:
	if room == null or not world_position.is_finite():
		return false
	var local := (
		room.to_local(world_position)
		if room.is_inside_tree()
		else world_position - room.position
	)
	var dimensions := room.get_dimensions()
	return (
		absf(local.x) <= dimensions.x * 0.5 + 2.0
		and absf(local.z) <= dimensions.y * 0.5 + 2.0
		and local.y >= -0.6
		and local.y <= 2.5
	)


## 每局只在初始化时从 BaseData 注入模块；局内仍由 PlayerFlashlight3D 拒绝换装。
func _apply_persisted_flashlight_module() -> void:
	if player == null or not player.has_method("restore_flashlight_module"):
		return
	var module_id := BaseManager.get_equipped_flashlight_module_id()
	if not BaseManager.is_flashlight_module_unlocked(module_id):
		module_id = "basic"
	player.restore_flashlight_module(module_id)


func _unhandled_input(event: InputEvent) -> void:
	# 脚本化演出（基地战败救援）期间不接受任何玩法按键：换枪、快捷物品、大地图、
	# 武器展示面板都算"操作"。暂停/ESC 属系统动作，不在这里拦 ——
	# 万一段演出卡住，玩家仍能呼出菜单退出。
	if _scripted_input_hold:
		return
	if event.is_action_pressed("toggle_character_talents", true):
		if not event.is_echo():
			_open_character_talent_panel()
		get_viewport().set_input_as_handled()
		return
	# 这一组走 InputMap action 而不是硬比 keycode：project.godot 里
	# toggle_floor_map / select_primary_weapon / select_secondary_weapon /
	# use_quick_item_1 / use_quick_item_2 已经绑好 M 与 1/2/3/4；手柄侧由
	# GamepadInput 在运行时补上左摇杆按下 / LB / RB / 十字键左右，
	# 因此键盘与手柄共用同一条通路，键位重绑也自动跟随。
	if event.is_action_pressed("toggle_floor_map", true):
		if not event.is_echo():
			_toggle_full_map()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("select_primary_weapon") and _can_switch_weapon_slot():
		_select_weapon_slot(0)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("select_secondary_weapon") and _can_switch_weapon_slot():
		_select_weapon_slot(1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("use_quick_item_1") and _can_switch_weapon_slot():
		_use_quick_item(0)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("use_quick_item_2") and _can_switch_weapon_slot():
		_use_quick_item(1)
		get_viewport().set_input_as_handled()
		return
	# 命运卡弹窗的「放弃」走 InputMap action：键盘 ESC 与手柄 B 都能放弃。
	# 硬比 KEY_ESCAPE 只有键盘能触发，手柄的 ui_cancel（B 键）到不了这里
	# —— 与 0808 记录里把 M/1/2/3/4 从硬比 keycode 改成 action 是同一类修正。
	if _door_fate_active and not _fate_tutorial_locked and event.is_action_pressed("ui_cancel"):
		_cancel_door_fate_selection()
		get_viewport().set_input_as_handled()
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo and (key_event.keycode == KEY_K or key_event.physical_keycode == KEY_K):
		var k_visible := is_instance_valid(_weapon_panel) and _weapon_panel.visible
		if not k_visible and (_has_exclusive_modal() or (_inventory_ui != null and _inventory_ui.is_inventory_open())):
			return
		var presentation_panel := _ensure_weapon_presentation_panel()
		if presentation_panel != null:
			presentation_panel.toggle()
			get_viewport().set_input_as_handled()
		return


## 换武器 / 用快捷物品的共同前置：没有独占弹窗、背包没打开。
func _can_switch_weapon_slot() -> bool:
	return not _has_exclusive_modal() and not (
		_inventory_ui != null and _inventory_ui.is_inventory_open()
	)


func get_interaction_candidate(interacting_player: Player3D) -> Dictionary:
	if _completed or interacting_player == null or interacting_player != player:
		return {}
	# 被封住的房间：整房不提供任何门交互（门扇已落下，玩家按不出"开门"）。
	# 放在最前面，先于「最近的门」查询 —— 否则玩家走到门前仍会看到开门提示与圆点。
	if _room_is_sealed(_current_room_id):
		return {}
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null:
		# 子图房间不在 `_room_by_id`（设计 §1：主图与子图刻意隔离）。不补这条，
		# 子图里的房间门永远给不出候选 —— 玩家按 E 没反应，卡在第二间门外。
		return _secret_branch_door_candidate(interacting_player)
	var door_info := room.get_nearest_door(player.global_position)
	if door_info.is_empty() or bool(door_info.get("is_open", false)):
		return {}
	var door := door_info.get("door") as RoomDoor3D
	if door == null:
		return {}
	# 感应门（远征03 的「可开启」态）不按 E：玩家走近它就开。
	# 这类门还给交互圆点/提示，会和自动开合打架，也会让玩家以为门卡住了。
	if not door.is_manual_interaction_enabled():
		return {}
	return _make_door_interaction_candidate(
		door,
		"room_door",
		str(door_info.get("target_room_id", "")),
		80
	)


## 门的文字提示牌退役为纯文案载体；可见反馈统一由常驻圆点承担。
func set_interaction_focus(candidate: Dictionary, focused: bool) -> void:
	var door := candidate.get("door") as RoomDoor3D
	if door != null and is_instance_valid(door):
		door.set_prompt_visible(focused)


## 房间门不是独立 provider，交互候选由本场景统一路由。因此门的常驻圆点也挂在本场景
## 这个 provider 上：锚点取当前候选门的提示位置，没候选（或已通关）时圆点淡出。
func get_interaction_dot_anchor() -> Vector3:
	_refresh_interaction_dot_cache()
	return _dot_anchor_cache


## 门的两侧各一个圆点（2026-12-02 业主：「就在门的两边一边放一个」）。
## 候选门自己算锚点（`RoomDoor3D.get_interaction_dot_anchors()`），这里只做路由与缓存。
## 返回空数组 ⇒ 控制器不为本 provider 建圆点，与「没有候选」等价。
func get_interaction_dot_anchors() -> Array[Vector3]:
	_refresh_interaction_dot_cache()
	return _dot_anchors_cache


func is_interaction_dot_visible() -> bool:
	_refresh_interaction_dot_cache()
	return _dot_visible_cache


## 每帧最多解析一次候选（TowerDescent3D 的多门路由成本不低）。
func _refresh_interaction_dot_cache() -> void:
	var frame := Engine.get_process_frames()
	if frame == _dot_cache_frame:
		return
	_dot_cache_frame = frame
	var candidate := get_interaction_candidate(player) if player != null else {}
	if candidate.is_empty():
		_dot_visible_cache = false
		_dot_anchor_cache = global_position
		_dot_anchors_cache.clear()
		return
	_dot_visible_cache = true
	var raw: Variant = candidate.get("dot_anchor")
	_dot_anchor_cache = (
		raw as Vector3
		if raw is Vector3 and (raw as Vector3).is_finite()
		else global_position + Vector3.UP * 1.7
	)
	# 候选门若支持两侧锚点就用它；否则退回单锚点（保持旧行为，不留空窗）。
	var door := candidate.get("door") as RoomDoor3D
	if door != null and is_instance_valid(door) and door.has_method("get_interaction_dot_anchors"):
		var anchors: Variant = door.call("get_interaction_dot_anchors")
		if anchors is Array and not (anchors as Array).is_empty():
			_dot_anchors_cache.assign(anchors)
			return
	var single: Array[Vector3] = [_dot_anchor_cache]
	_dot_anchors_cache.assign(single)


func perform_interaction(
	interacting_player: Player3D,
	candidate: Dictionary
) -> bool:
	if interacting_player == null or interacting_player != player or _completed:
		return false
	# 子图房间门：不消耗钥匙、不触发命运卡、不要求清房（见 `SecretBranch3D` 的
	# `door_policies`）。这里只做「把那扇门抬起来」。
	if str(candidate.get("mode", "")) == "secret_branch_door":
		return _open_secret_branch_door(candidate.get("door"))
	var target_room_id := str(candidate.get("target_room_id", ""))
	return not target_room_id.is_empty() and _try_open_room_door(target_room_id)


## 子图房间最近的一扇关着的门 → 交互候选。
## 门位与距离判定都在 `SecretBranch3D.nearest_closed_door`（它手里才有子图房间表）。
func _secret_branch_door_candidate(interacting_player: Player3D) -> Dictionary:
	if _secret_branch == null or not is_instance_valid(_secret_branch):
		return {}
	var info := _secret_branch.call(
		"nearest_closed_door", interacting_player.global_position
	) as Dictionary
	if info.is_empty():
		return {}
	var door := info.get("door") as RoomDoor3D
	if door == null or not is_instance_valid(door):
		return {}
	return _make_door_interaction_candidate(
		door, "secret_branch_door", str(info.get("target_room_id", "")), 80
	)


func _open_secret_branch_door(door_value: Variant) -> bool:
	var door := door_value as RoomDoor3D
	if door == null or not is_instance_valid(door) or door.is_open:
		return false
	door.set_open(true)
	status_label.text = "暗室通道已开启"
	if MonsterAIManager != null and player != null:
		MonsterAIManager.broadcast_sound_stimulus(player.global_position, 6.5, "door_open", player)
	return true


func _make_door_interaction_candidate(
	door: RoomDoor3D,
	mode: String,
	target_room_id: String,
	priority: int
) -> Dictionary:
	if door == null or not is_instance_valid(door):
		return {}
	return {
		"available": true,
		"interaction_id": "door:%d:%s" % [door.get_instance_id(), mode],
		"position": door.global_position,
		"priority": priority,
		"prompt": door.get_interaction_prompt_text(),
		"mode": mode,
		"door": door,
		"target_room_id": target_room_id,
		# 供常驻圆点使用的精确锚点：门自己的提示牌位置。
		"dot_anchor": door.get_interaction_dot_anchor(),
	}


## 启动一项独立运行时遭遇事件。配置先由 Owner 完整校验，拒绝不产生刷怪/标志副作用。
func start_encounter_event(config: Dictionary) -> Dictionary:
	if _encounter_event_director == null:
		return {"ok": false, "error": "encounter_event_unavailable"}
	return _encounter_event_director.start(config)


func cancel_encounter_event(instance_id: String, reason: String = "cancelled", despawn := false) -> Dictionary:
	if _encounter_event_director == null:
		return {"ok": false, "error": "encounter_event_unavailable"}
	return _encounter_event_director.cancel(instance_id, reason, despawn)


func get_encounter_event_snapshot(instance_id: String) -> Dictionary:
	if _encounter_event_director == null:
		return {}
	return _encounter_event_director.get_snapshot(instance_id)


func advance_encounter_event(instance_id: String, progress: float) -> Dictionary:
	if _encounter_event_director == null:
		return {"ok": false, "error": "encounter_event_unavailable"}
	return _encounter_event_director.advance_external(instance_id, progress)


func _on_encounter_event_started(snapshot: Dictionary) -> void:
	encounter_event_started.emit(snapshot)


func _on_encounter_event_stage_started(snapshot: Dictionary, stage_index: int) -> void:
	encounter_event_stage_started.emit(snapshot, stage_index)


func _on_encounter_event_alarm_started(snapshot: Dictionary) -> void:
	# 警报只在触发冻结结束时发一次；倒计时/刷怪仍由Director快照驱动。
	if AudioManager != null:
		AudioManager.play_sfx("wave_start", -3.0)
	if _is_current_room(str(snapshot.get("room_id", ""))):
		status_label.text = "接敌警报 · 倒计时开始"


func _on_encounter_event_finished(snapshot: Dictionary) -> void:
	var event_id := str(snapshot.get("event_id", ""))
	var status := str(snapshot.get("status", ""))
	if str(snapshot.get("status", "")) == "completed" and not event_id.is_empty() and event_id not in _encounter_event_completed_history:
		_encounter_event_completed_history.append(event_id)
	var room_id := str(snapshot.get("room_id", ""))
	if room_id.is_empty():
		encounter_event_finished.emit(snapshot)
		_queue_runtime_autosave("encounter_event_finished")
		return
	# 完成事实以 Director 快照为准，**不以 `_room_encounter_active` 这份易失索引为前置条件**：
	# 清房（`_mark_room_cleared`）、读档恢复与流送卸载都会改写/擦除它，
	# 一旦把它当门禁，事件真的结束了也会被静默吞掉 —— 表现正是「打完倒计时怪不出箱、门还锁着」。
	var instance_id := str(snapshot.get("instance_id", ""))
	var active_instance := str(_room_encounter_active.get(room_id, ""))
	if not active_instance.is_empty() and not instance_id.is_empty() and active_instance != instance_id:
		# 旧实例的迟到回调不能收掉新事件；保留新实例登记。
		encounter_event_finished.emit(snapshot)
		_queue_runtime_autosave("encounter_event_finished_stale")
		return
	_room_encounter_active.erase(room_id)
	if status == "completed":
		# 计时到点：不再出新波，但**已出的怪还要打完**。
		# 若此刻场上已空（玩家在到点前刚把最后一波清干净），本房直接判肃清 ——
		# 否则不会再有击杀事件来推动清房判定，房间会一直锁着。
		_try_settle_encounter_room_clear(room_id)
	else:
		# 取消 / 失败一律解封：任何非正常收尾都不能把玩家永久锁死在房里。
		set_room_seal(room_id, false)
	encounter_event_finished.emit(snapshot)
	_queue_runtime_autosave("encounter_event_finished")


## 遭遇收尾补判：场上真的空了 ⇒ 本房肃清。
## Director 完成回调与恢复/重入路径都可调用，必须幂等。
## 判据**不复用增量账** `_alive_by_room`：它只由击杀/取消逐笔维护，任何一次漏记
## （自爆连杀、休眠卸载、读档重放）都会留下清不掉的幽灵计数，房间就永远不解封。
## 这里按「真实节点 + 休眠快照 + 在途预约」重算，并顺手把账修正回真实值。
func _try_settle_encounter_room_clear(room_id: String) -> void:
	if _synchronize_room_clear_live_count(room_id) > 0:
		return
	if _has_room_clear_actor(room_id):
		return
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or room.cleared:
		return
	if room.room_type == "EVENT" and _event_requires_resolution_for_clear(room) and not _resolved_event_rooms.has(room_id):
		return
	_mark_room_cleared(room, true)
	status_label.text = "遭遇结束 · 房间肃清"


## 清房存活重算：已实例化节点、休眠房间快照、在途预约三者合一，写回 `_alive_by_room`。
## 口径与 `EncounterEventHost3D.encounter_event_live_count()` 对齐 —— 同一批事实不能
## 一边按节点算、一边按增量账算，否则「Director 说打完 / 房间说还有怪」就会互相打架。
func _synchronize_room_clear_live_count(room_id: String) -> int:
	var count := _reserved_spawn_count(room_id)
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	var has_valid_nodes := false
	for value in _enemy_nodes_by_room.get(room_id, []):
		var enemy := value as Enemy3D
		if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or enemy.ai_state == "dead":
			continue
		if not _counts_for_room_clear(enemy.enemy_data):
			continue
		has_valid_nodes = true
		count += 1
	# 流送卸载后节点不存在，房间快照才是实体集合的权威来源；不要把旧增量账带回来。
	if not has_valid_nodes and (room == null or not room.is_streamed()):
		var runtime_state := _segment_runtime_state.get(room_id, {}) as Dictionary
		for enemy_state_value in runtime_state.get("enemies", []) as Array:
			var enemy_state := enemy_state_value as Dictionary
			var enemy_data := enemy_state.get("enemy_data", {}) as Dictionary
			if _counts_for_room_clear(enemy_data):
				count += 1
	_alive_by_room[room_id] = count
	return count


func _process(delta: float) -> void:
	_tick_preplaced_spawn_budget()
	_weapon_talent_poll -= delta
	if _weapon_talent_poll <= 0.0:
		_weapon_talent_poll = 0.25
		_maybe_open_weapon_talent_choice()
	if _encounter_event_director != null:
		_encounter_event_director.tick(delta)
	_tick_room_encounter_triggers(delta)
	if room_door_panel_visual != null:
		_refresh_room_door_indicators()
	_emit_flow_bark(_current_room_id, "enter")
	_tick_encounter_countdown_hud()
	_tick_character_abilities(delta)
	_tick_bless_dead(delta)
	_tick_boss_health_bar_delay(delta)
	_tick_player_health_bar_delay(delta)
	_tick_player_vitals_fx(delta)
	_tick_boss_reinforcements(delta)
	_tick_battery_blink(delta)
	_tick_enemy_preactivation(delta)
	_tick_pending_clear_chest(delta)
	_tick_pending_clear_fate_offer(delta)
	_tick_nearby_room_preparation(delta)
	_hud_run_elapsed += delta
	var elapsed_seconds := int(_hud_run_elapsed)
	if _hud_timer_label != null and elapsed_seconds != _hud_last_elapsed_second:
		_hud_last_elapsed_second = elapsed_seconds
		_hud_timer_label.text = "%02d:%02d" % [elapsed_seconds / 60, elapsed_seconds % 60]
	_minimap_runtime_accumulator += delta
	if _minimap_runtime_accumulator >= MINIMAP_RUNTIME_INTERVAL:
		_minimap_runtime_accumulator = fmod(
			_minimap_runtime_accumulator, MINIMAP_RUNTIME_INTERVAL
		)
		if _hud_floor_label != null and minimap != null:
			var next_floor_text := _hud_floor_label_text()
			if _hud_floor_label.text != next_floor_text:
				_hud_floor_label.text = next_floor_text
		if minimap != null and player != null:
			minimap.set_player_state(
				player.global_position,
				player.aim_direction
			)
			# 「战斗之外」档（原作默认）要靠这个开关判断当前该不该显示地图：
			# 当前房还有活怪 = 战斗中。取数口与红点同一处，避免两套口径。
			var live_enemies := _get_minimap_enemy_positions()
			minimap.set_enemy_positions(live_enemies)
			minimap.set_in_combat(not live_enemies.is_empty())
			if _full_map_control != null and is_instance_valid(_full_map_control):
				_full_map_control.copy_state_from(minimap)
	_offscreen_indicator_accumulator += delta
	if _offscreen_indicator_accumulator >= OFFSCREEN_INDICATOR_INTERVAL:
		_offscreen_indicator_accumulator = fmod(
			_offscreen_indicator_accumulator, OFFSCREEN_INDICATOR_INTERVAL
		)
		if _offscreen_indicator != null and is_instance_valid(_offscreen_indicator):
			_offscreen_indicator.set_targets(
				_get_offscreen_enemy_positions(),
				get_viewport().get_camera_3d()
			)
	_tick_hud_reload_feedback(delta)


## 换弹反馈（HUD 侧）每帧步进：① 从当前相机投影角色位置；② 保留武器图标弹跳。
## 每帧重算锚点，跟随角色移动、镜头跟随/切换和窗口变化，不依赖武器图标的布局。
##
## 单独成函数（而不是直接写进 `_process`）是为了让验收能**手动步进固定 delta**：
## `verify_reference_hud_fate_visual` 会在冻结 `set_process(false)` 的场景里直接调它，
## 否则"图标弹一下"这条动画契约在无渲染/冻结帧的验收里根本取不到采样点。
func _tick_hud_reload_feedback(delta: float) -> void:
	_place_hud_reload_ring()
	_tick_hud_weapon_icon_pop(delta)


func _place_hud_reload_ring() -> void:
	if not is_instance_valid(_hud_reload_ring):
		return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(player) or not is_instance_valid(camera):
		_hud_reload_ring.visible = false
		return
	if camera.is_position_behind(player.global_position):
		_hud_reload_ring.visible = false
		return
	# unproject_position 返回视口坐标（非物理窗口像素），逆变换到 HUD 父控件局部坐标。
	var target := camera.unproject_position(player.global_position)
	var parent := _hud_reload_ring.get_parent() as Control
	if parent != null:
		target = parent.get_global_transform_with_canvas().affine_inverse() * target
	target += _hud_size(HUD_RELOAD_RING_CHARACTER_OFFSET_DESIGN)
	_hud_reload_ring.position = target - _hud_reload_ring.size * 0.5
	_hud_reload_ring.visible = _hud_reload_ring_active


func _tick_hud_weapon_icon_pop(delta: float) -> void:
	if _hud_weapon_model_icon == null or not is_instance_valid(_hud_weapon_model_icon):
		return
	if _hud_weapon_icon_pop_elapsed < 0.0:
		return
	if not _hud_weapon_model_icon.visible:
		# 近战/空手时图标本身被隐藏（clear_model）—— 不弹，也不留下半格缩放与残留枢轴。
		_hud_weapon_icon_pop_elapsed = -1.0
		_hud_weapon_model_icon.scale = Vector2.ONE
		_hud_weapon_model_icon.pivot_offset = Vector2.ZERO
		return
	_hud_weapon_icon_pop_elapsed += delta
	var ratio := _hud_weapon_icon_pop_elapsed / HUD_WEAPON_ICON_POP_DURATION
	if ratio >= 1.0:
		_hud_weapon_icon_pop_elapsed = -1.0
		_hud_weapon_model_icon.scale = Vector2.ONE
		_hud_weapon_model_icon.pivot_offset = Vector2.ZERO
		return
	# 绕控件中心缩放：`scale` 的原点是控件左上角，不设 pivot 会朝右下角"长"出去，
	# 看着像整个 HUD 在抖，而不是图标在原地弹。
	_hud_weapon_model_icon.pivot_offset = _hud_weapon_model_icon.size * 0.5
	_hud_weapon_model_icon.scale = Vector2.ONE * hud_weapon_icon_pop_scale(ratio)


## 武器图标「弹一下」的缩放曲线：`t ∈ [0,1]` → 缩放倍率。
##
## 三段、写成**纯函数**：起止都精确归 1、冲高到 `1 + HUD_WEAPON_ICON_POP_PEAK`、
## 回落时略低于 1（回弹感）、收在 1 上不留偏移。
## 纯函数的意义是这条动画能被**逐点断言**（`verify_reference_hud_fate_visual` 直接调它），
## 否则"弹得对不对"只能靠人眼看动画 —— 而那正是本项目吃过亏的地方。
static func hud_weapon_icon_pop_scale(t: float) -> float:
	var clamped := clampf(t, 0.0, 1.0)
	var peak := 1.0 + HUD_WEAPON_ICON_POP_PEAK
	var dip := 1.0 - HUD_WEAPON_ICON_POP_PEAK * 0.35
	var value := peak
	if clamped < HUD_WEAPON_ICON_POP_RISE_SPAN:
		# 起跳到峰值：三次缓出（起步快、到顶慢），不会在 t=0 出现速度突跳。
		var rise := clamped / HUD_WEAPON_ICON_POP_RISE_SPAN
		value = lerpf(1.0, peak, 1.0 - pow(1.0 - rise, 3.0))
	elif clamped < HUD_WEAPON_ICON_POP_RISE_SPAN + HUD_WEAPON_ICON_POP_FALL_SPAN:
		var fall := (clamped - HUD_WEAPON_ICON_POP_RISE_SPAN) / HUD_WEAPON_ICON_POP_FALL_SPAN
		value = lerpf(peak, dip, fall * fall * (3.0 - 2.0 * fall))
	else:
		var settle := (clamped - HUD_WEAPON_ICON_POP_RISE_SPAN - HUD_WEAPON_ICON_POP_FALL_SPAN) / HUD_WEAPON_ICON_POP_SETTLE_SPAN
		value = lerpf(dip, 1.0, settle * settle * (3.0 - 2.0 * settle))
	return value


func _on_player_reload_progress_changed(progress: float, _remaining: float) -> void:
	if _hud_reload_ring == null:
		return
	if not _hud_reload_ring_active:
		# 只有**这一轮换弹的第一次**推送才起弹跳；之后的进度推送不动图标。
		_hud_reload_ring_active = true
		_hud_weapon_icon_pop_elapsed = 0.0
	# 进度 0 也可见：那是一圈"空槽"，与退役的世界环同口径（0 是"刚开始装填"，不是"没在装填"）。
	_hud_reload_ring.progress = progress
	_place_hud_reload_ring()


func _on_player_reload_ended(_completed: bool) -> void:
	_hud_reload_ring_active = false
	if _hud_reload_ring == null:
		return
	# 取消/切枪/死亡都会走到这里（reload_ended(false)），环一并收干净。
	_hud_reload_ring.progress = 0.0
	_hud_reload_ring.visible = false


## HUD 右上、小地图正上方那块「当前所处区域」标签的文案。
## 塔楼口径是「高塔外层 · <层或 LIVE>」；单层独立关卡必须覆写它，
## 否则会一直顶着塔楼语义（既没有「高塔外层」也没有楼层号）。
func _hud_floor_label_text() -> String:
	return "高塔外层 · %s" % minimap.get_floor_label()


## 装载关卡级怪物规则（远征01 专属）。由 `TowerDescent3D` 在 bootstrap 拿到 plan 时调一次。
## 空字典合法 = 本关未配置 ⇒ 全部回退全局常量。
func set_monster_rules(rules: Dictionary) -> void:
	_monster_rules = rules.duplicate(true) if rules != null else {}
	if _monster_injector != null:
		_monster_injector.set_level_rules(_monster_rules)
	# 房间级攻击节拍器：`monster_rules.ai.room_attack_gap_sec`。
	# 未配置的关卡传 0 ⇒ 回到全局默认；**旧关卡一个字都不用改**。
	# 依据见 `MonsterAIManager.ROOM_ATTACK_GAP_MSEC` 的注释（原作「错开攻击时机 + 喘息」）。
	if MonsterAIManager != null:
		var ai: Dictionary = _monster_rules.get("ai", {}) as Dictionary
		MonsterAIManager.set_room_attack_gap_sec(
			float(ai.get("room_attack_gap_sec", 0.0))
		)
	# 货币分档同步给奖励协调器：货币是**独立通道**，不经过 MonsterInjector。
	if _reward_coordinator != null:
		_reward_coordinator.configure_level_currency(
			_monster_rules.get("currency", {}) as Dictionary
		)


## 远征命运经济仍从当前关卡设计源的真实刷怪盒/遭遇编成建模，
## 但它**只服务稀有度解锁与核对快照**，不参与报价（2026-11-20：售价统一为按稀有度固定价）。
##
## **关卡无关**：本函数不判断 `level_id` 是否等于某个具体关卡。
## 任何远征关卡只要 `plan` 非空、能从中读出真实编成，就会被建模并置 `_configured = true`；
## 读不出（空 plan / 缺编成）时保持未配置，此时 `uses_dynamic_fate_economy()` 为假。
## 两条分支的**售价完全相同**（都取 `FATE_PRICE_BY_RARITY`），差别只在统计快照是否存在。
##
## ⚠️ 历史上这里写的是 `level_id != "expedition_01" → return`，那会造成自锁：
## 新增关卡永远不配置经济 ⇒ `is_configured()` 恒假 ⇒ 永远拿不到稀有度统计。
## 新增关卡时**不要**在这里补 `== "expedition_0N"`，见
## [关卡接入规范](../../docs/v0.1/关卡接入规范.md) §3。
func configure_expedition_fate_economy(plan: Dictionary) -> void:
	if plan.is_empty():
		return
	var box_catalog: Dictionary = {}
	for box_id_value in SPAWN_BOX_CATALOG_SCRIPT.all_ids():
		var box_id := str(box_id_value)
		box_catalog[box_id] = SPAWN_BOX_CATALOG_SCRIPT.load_box(box_id)
	var rooms: Array = plan.get("rooms", []) as Array
	var floor := maxi(1, visual_theme.difficulty_rank if visual_theme != null else 1)
	_fate_economy.configure_from_runtime(
		rooms,
		box_catalog,
		(_monster_rules.get("currency", {}) as Dictionary),
		floor,
		maxi(1, int(plan.get("content_room_count", 10))),
		float((_monster_rules.get("strong_variant", {}) as Dictionary).get("chance", 0.0))
	)


## **唯一判据**：本局是否已建立「关卡级命运经济统计」（稀有度解锁 / 核对快照 / 正式候选池）。
##
## 2026-11-20 起**它不再决定售价**：无论真假，报价都取 `FATE_PRICE_BY_RARITY` 固定售价。
## 它仍决定候选池来源与统计快照是否存在，因此保留这条唯一判据。
##
## 只看能力，不看关卡 ID：
## - 为真 ⇒ 候选走 `_gate_expedition_fate_offer()`，并持有参考收益/击杀统计快照；
## - 为假 ⇒ 候选走 `FateCardPresets.draw_offer()`（塔楼与非远征路径）。
##
## ❗ 这是全文件**唯一**允许判断"要不要用关卡经济统计"的地方。
## 新增关卡时不要在别处再写 `get_runtime_map_id() == "expedition_0N"`：
## 那个写法会让新关卡在配置环节被挡掉、在消费环节却以为已配置，
## 形成"永远走不到"的死分支。见 [关卡接入规范](../../docs/v0.1/关卡接入规范.md) §3。
func uses_dynamic_fate_economy() -> bool:
	return _fate_economy.is_configured()


## 配置「清房掉落」段（`clear_drops`）。空字典 ⇒ 服务关闭，房间清理与
## 首领阵亡两条链**逐字保持**旧行为（钥匙时代与无掉落关卡都走这条）。
##
## 与命运经济同一口径：只看能力、不看关卡 ID；配什么由关卡计划决定。
func configure_clear_drops(config: Dictionary) -> Dictionary:
	_clear_drop_settled.clear()
	# 新一局（换关 / 重开）必须重算「哪些房打过仗」：留着上一局的账会让没打过的房
	# 在新局清房时误弹命运卡 —— 这本账的生命周期与本局进度一致，不跨局。
	_room_combat_engaged.clear()
	_clear_drop_config = config.duplicate(true)
	var report := _clear_drop_service.configure(config)
	if not bool(report.get("ok", false)):
		push_error("[Dungeon3D] clear_drops 配置失败：%s" % str(report.get("errors", [])))
	return report


## 取关卡级 AI 参数（`monster_rules.ai.<key>`）。键不存在 ⇒ 回退传入的全局常量，
## 于是「未配置本段」与「配了但没写这个键」两种情形行为都逐字不变。
func _ai_param(key: String, fallback: Variant) -> Variant:
	var ai: Dictionary = _monster_rules.get("ai", {}) as Dictionary
	return ai.get(key, fallback)


func _tick_enemy_preactivation(delta: float) -> void:
	_enemy_preactivation_accumulator += delta
	if _enemy_preactivation_accumulator < ENEMY_PREACTIVATION_INTERVAL:
		return
	_enemy_preactivation_accumulator = fmod(
		_enemy_preactivation_accumulator, ENEMY_PREACTIVATION_INTERVAL
	)
	if player == null:
		return
	# 预激活半径可由关卡级规则覆盖（远征01）：默认 38 m = 现有全局常量。
	var preactivation_range := float(_ai_param("preactivation_range_m", ENEMY_PREACTIVATION_RANGE))
	var candidates: Array[Node3D] = (
		GameplaySpatialRegistry3D.query_radius(
			player.global_position,
			preactivation_range,
			[GameplaySpatialRegistry3D.KIND_ENEMY]
		)
		if GameplaySpatialRegistry3D != null
		else []
	)
	for value in candidates:
		var enemy := value as Enemy3D
		if enemy == null or not is_instance_valid(enemy) or not is_ancestor_of(enemy):
			continue
		var room := _room_by_id.get(enemy.room_id) as DungeonRoom3D
		if _room_requires_entry_activation(room) and enemy.room_id != _current_room_id:
			continue
		enemy.activate_from_player_proximity(player, preactivation_range)


func _setup_run_modules() -> void:
	GameManager.currency = 0
	GameManager.currency_changed.emit(0)
	_inventory = InventoryModule.new(BASE_INVENTORY_CAPACITY)
	# 2026-12-03：备弹跟枪走，正式战局不再注入背包备弹提供者。
	# `WeaponModel3D` 直接扣自己的 `reserve_ammo`；外部提供者只留给精英夺枪者。
	_insurance = InsuranceModule.new()
	_quick_inventory = InventoryModule.new(2)
	_death_settlement = DeathSettlementModule.new()
	if not test_mode and BaseManager != null and _accepts_pending_insurance_return_at_spawn():
		var pending_insurance := BaseManager.get_pending_insurance_slots()
		if not pending_insurance.is_empty():
			var restored_slots: Array[Dictionary] = []
			restored_slots.resize(_insurance.get_max_slots())
			for index in restored_slots.size():
				restored_slots[index] = {}
			for entry in pending_insurance:
				var target_index := clampi(
					int(entry.get("insurance_slot", 0)), 0, restored_slots.size() - 1
				)
				if not restored_slots[target_index].is_empty():
					target_index = restored_slots.find({})
				if target_index < 0:
					break
				restored_slots[target_index] = (entry as Dictionary).duplicate(true)
			_insurance.restore_slots_snapshot(restored_slots)
			_pending_insurance_return_restore = _insurance.get_used_slots() > 0
	_loot_module = LootModule.new()
	_loot_module.set_seed(run_seed ^ 0x4C4F4F54)
	_reward_coordinator = RUNTIME_REWARD_COORDINATOR_SCRIPT.new()
	_reward_coordinator.configure(run_seed ^ 0x52455744)
	_monster_injector = MonsterInjector.new()
	_monster_injector.set_seed(run_seed ^ 0x454E454D)
	_monster_injector.set_theme_profile(gameplay_theme)
	_monster_injector.set_level_rules(_monster_rules)
	_encounter_event_host = ENCOUNTER_EVENT_HOST_SCRIPT.new(self)
	_encounter_event_director = ENCOUNTER_EVENT_DIRECTOR_SCRIPT.new(_encounter_event_host)
	_encounter_event_director.encounter_event_started.connect(_on_encounter_event_started)
	_encounter_event_director.encounter_event_stage_started.connect(_on_encounter_event_stage_started)
	_encounter_event_director.encounter_event_alarm_started.connect(_on_encounter_event_alarm_started)
	_encounter_event_director.encounter_event_finished.connect(_on_encounter_event_finished)
	if not test_mode and BaseManager != null:
		for staged in BaseManager.consume_pending_loadout():
			if not staged is Dictionary:
				continue
			var item := (staged as Dictionary).duplicate(true)
			var requested := int(item.get("count", 1))
			var added := _inventory.add_item(item, requested)
			if added < requested:
				item["count"] = requested - added
				BaseManager.add_vault_item(item)
	# 开场**不再**发放保底备弹（2026-11-09 业主取消，原 GUARANTEED_LOADOUT_AMMO_ROUNDS=300）。
	# 2026-12-03 起备弹是枪的自带属性（6 匣，回基地补满），背包里不再有通用弹药。
	_inventory.inventory_changed.connect(_refresh_loot_label)
	# 右下武器栏的 `N备弹` 跟着枪走：换弹扣备弹、切枪、基地补给都通过这条重推。
	if not player.reserve_ammo_changed.is_connected(_on_weapon_reserve_ammo_changed):
		player.reserve_ammo_changed.connect(_on_weapon_reserve_ammo_changed)
	GameManager.currency_changed.connect(_on_run_currency_changed)
	player.weapon_talents_enabled = not test_mode
	_configure_special_skill_controller(not test_mode and BaseManager != null)
	_inventory_ui = InventoryUI.new()
	_inventory_ui.name = "InventoryUI3D"
	_inventory_ui.accept_tab_shortcut = true
	$HUD.add_child(_inventory_ui)
	_inventory_ui.set_inventory_module(_inventory)
	_inventory_ui.set_insurance_module(_insurance)
	_inventory_ui.set_quick_item_module(_quick_inventory)
	_inventory_ui.set_weapon_tree(player.get_weapon_tree())
	_inventory_ui.set_weapon_owner(player)
	_inventory_ui.set_backpack_owner(self)
	_inventory_ui.set_world_drop_handler(_drop_inventory_item_to_world)
	_inventory_ui.item_to_insurance_requested.connect(_on_insure_item_requested)
	_inventory_ui.item_to_insurance_slot_requested.connect(_on_insure_item_to_slot_requested)
	_inventory_ui.item_extraction_requested.connect(_on_claim_insurance_requested)
	_inventory_ui.insurance_item_move_requested.connect(_on_insurance_item_move_requested)
	_inventory_ui.item_clicked.connect(_on_inventory_item_clicked)
	_inventory_ui.inventory_open_changed.connect(_on_inventory_open_changed)
	_inventory_ui.weapon_slot_equip_requested.connect(_on_weapon_slot_equip_requested)
	_inventory_ui.equipped_weapon_to_inventory_requested.connect(_on_equipped_weapon_to_inventory_requested)
	_inventory_ui.equipped_weapon_drop_requested.connect(_on_equipped_weapon_drop_requested)
	_inventory_ui.attachment_slot_install_requested.connect(_on_attachment_slot_install_requested)
	_inventory_ui.attachment_slot_remove_requested.connect(_on_attachment_slot_remove_requested)
	_inventory_ui.attachment_slot_drop_requested.connect(_on_attachment_slot_drop_requested)
	_inventory_ui.bullet_module_install_requested.connect(_on_bullet_module_install_requested)
	_inventory_ui.backpack_slot_equip_requested.connect(_on_backpack_slot_equip_requested)
	_inventory_ui.equipped_backpack_to_inventory_requested.connect(_on_equipped_backpack_to_inventory_requested)
	_inventory_ui.equipped_backpack_drop_requested.connect(_on_equipped_backpack_drop_requested)
	_inventory_ui.quick_item_assignment_requested.connect(_on_quick_item_assignment_requested)
	_inventory_ui.inventory_item_to_quick_requested.connect(_on_inventory_item_to_quick_requested)
	_inventory_ui.quick_item_move_requested.connect(_on_quick_item_move_requested)
	_inventory_ui.quick_item_use_requested.connect(_use_quick_item)
	_sync_quick_item_state()


## 开场保底备弹的发放已由业主于 2026-11-09 取消（原常量 `GUARANTEED_LOADOUT_AMMO_ROUNDS = 300`）。
##
## 保留这两个只读查询**只为让门禁能验证「确实没发」**：`get_guaranteed_loadout_ammo_rounds()`
## 恒返回 0，`_grant_guaranteed_loadout_ammo()` 恒返回 0 且不改背包。测试读它们而不是自己写死
## 数字，这样将来若有人把发放加回来，反向门禁会立刻判红。**不要**用它们反向恢复功能。
func _grant_guaranteed_loadout_ammo() -> int:
	return 0


func get_guaranteed_loadout_ammo_rounds() -> int:
	return 0


## 武器表现页只在玩家首次按 K 时创建。隐藏的完整树面板无需常驻 HUD，
## 这既保持真实输入契约，也把固定 UI 壳节点留在性能预算内。
func _ensure_weapon_presentation_panel() -> WeaponAssemblyTreePanel:
	if _weapon_panel != null and is_instance_valid(_weapon_panel):
		return _weapon_panel
	_weapon_panel = WEAPON_PRESENTATION_SCENE.instantiate() as WeaponAssemblyTreePanel
	if _weapon_panel != null:
		_weapon_panel.name = "WeaponPresentationPage3D"
		$HUD.add_child(_weapon_panel)
		# 独立管理页居中覆盖战场，与背包/基地设施的模态信息架构一致。
		# Godot 4 中 Control.position 当锐点都是 0.5 时会直接成为全局位置（不是相对父容器中心偏移），
		# 所以需要从 viewport size 计算使面板中心 = 屏幕中心。
		_weapon_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_layout_weapon_presentation_panel()
		if not get_viewport().size_changed.is_connected(_layout_weapon_presentation_panel):
			get_viewport().size_changed.connect(_layout_weapon_presentation_panel)
		_weapon_panel.panel_shown.connect(_sync_player_input_lock)
		_weapon_panel.panel_hidden.connect(_sync_player_input_lock)
		_weapon_panel.talent_selected.connect(_on_weapon_talent_selected)
		_weapon_panel.z_index = 420
		_weapon_panel.set_weapon_tree(player.get_weapon_tree())
		_weapon_panel.set_weapon_owner(player)
	return _weapon_panel


func _maybe_open_weapon_talent_choice() -> void:
	if not is_instance_valid(player) or not player.weapon_talents_enabled or _weapon_talent_pause or not _cursor_world_ready:
		return
	if _completed or _is_player_dead() or is_main_entry_input_locked() or _narrative_holds_player_input() or _expedition_loading_active:
		return
	# 演出发出 started 到第一条 lock_input 之间仍是一笔在途事务；不能被强制择才暂停。
	if (NarrativeDirector != null and NarrativeDirector.is_playing()) or _should_defer_weapon_talent_choice():
		return
	if _fate_tutorial_locked or _fate_purchase_busy or _fate_overlay_closing or get_tree().paused:
		return
	if (_has_exclusive_modal() and not _door_fate_active) or (is_instance_valid(_inventory_ui) and _inventory_ui.is_inventory_open()):
		return
	if not _door_fate_active and _runtime_scope_for_save(_runtime_current_floor_index(), _runtime_current_room_id_for_save()) != "combat":
		return
	if not player.has_pending_weapon_talent():
		return
	var panel := _ensure_weapon_presentation_panel()
	_weapon_talent_pause = true
	# z_index only controls drawing. A previously opened K panel must also sit
	# after the purchase overlay in GUI order to actually receive pointer input.
	panel.get_parent().move_child(panel, -1)
	panel.z_index = 950
	panel.set_required_choice(true)
	panel.show_panel()
	if _door_fate_active:
		_refresh_door_fate_prices()
	get_tree().paused = true


## 场景可让不可推迟的入场演出先完成；通用战局默认不持有这段约束。
func _should_defer_weapon_talent_choice() -> bool:
	return false


func _on_weapon_talent_selected(slot: int, instance_id: String, node_id: String) -> void:
	var save_choice := BaseManager.flush_runtime_checkpoint.bind("weapon_talent_selected") if _runtime_persistence_active else Callable()
	if not player.choose_weapon_talent(slot, instance_id, node_id, save_choice):
		_weapon_panel.show_talent_message("未保存选择，请重试")
		return
	_weapon_panel.refresh_from_owner()
	if _weapon_talent_pause:
		_weapon_panel.set_required_choice(false)
		_weapon_panel.hide_panel()
		_weapon_talent_pause = false
		get_tree().paused = false
		if _door_fate_active:
			_refresh_door_fate_prices()
	_weapon_panel.z_index = 420 if not _door_fate_active else 950


func _layout_weapon_presentation_panel() -> void:
	if not is_instance_valid(_weapon_panel):
		return
	var canvas_size := get_viewport().get_visible_rect().size
	_weapon_panel.size = Vector2(minf(1120, canvas_size.x - 48), minf(500, canvas_size.y - 48))
	_weapon_panel.set_layout_origin((canvas_size - _weapon_panel.size) * 0.5)


func _accepts_pending_insurance_return_at_spawn() -> bool:
	return false


func _install_holographic_hud_style() -> void:
	# 原节点路径仍由自动化读取；视觉层改由独立锚点控件承载。
	($HUD/TopBar as Control).visible = false
	($HUD/StatusPanel as Control).visible = false
	($HUD/ControlHint as Control).visible = false
	($HUD/VisionHint as Control).visible = false
	_build_reference_main_hud()
	_install_offscreen_enemy_indicator()

	# 2026-10-17 主人要求：主 HUD 的背框全部撤掉，撤离进度条外壳同样改为全透明。
	# 进度条本体（background + fill）保留 —— 那是内容，不是背板。
	extraction_panel.add_theme_stylebox_override("panel", _make_bare_hud_style())
	_anchor_control(extraction_panel, 0.5, 1.0, 0.5, 1.0, -250, -252, 250, -184)
	extraction_bar.custom_minimum_size = _hud_size(Vector2(460, 22))
	var progress_background := StyleBoxFlat.new()
	progress_background.bg_color = Color(1.0, 1.0, 1.0, 0.16)
	progress_background.border_color = UIPalette.PRISM_LINE_SOFT
	progress_background.set_border_width_all(1)
	progress_background.set_corner_radius_all(1)
	extraction_bar.add_theme_stylebox_override("background", progress_background)
	var progress_fill := StyleBoxFlat.new()
	progress_fill.bg_color = UIPalette.PRISM_ACCENT
	progress_fill.set_corner_radius_all(1)
	progress_fill.shadow_size = 0
	extraction_bar.add_theme_stylebox_override("fill", progress_fill)



func _build_reference_main_hud() -> void:
	_reference_hud_root = Control.new()
	_reference_hud_root.name = "ReferenceCombatHUD"
	_reference_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reference_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reference_hud_root.z_index = 100
	$HUD.add_child(_reference_hud_root)

	var cyan := Color(0.23, 0.88, 1.0)
	var subdued := Color(0.62, 0.74, 0.82)
	# 2026-12-02 主人要求③：左上**最上一行**的白字「弹壳风暴 2 | 向下，寻找世界的答案」去掉。
	# 不建节点、也不隐藏节点 —— 坐标那块位置随后交给世界时钟（原来在右上，与地点重复）。
	# 理由与 `_install_offscreen_enemy_indicator` 同口径：建了再藏等于每帧还占一个 HUD 子节点。
	room_label = _make_hud_label("ROOM", 14, Color(0.60, 0.90, 1.0))
	room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor_control(room_label, 0.5, 0.0, 0.5, 0.0, -220, 14, 220, 38)
	_reference_hud_root.add_child(room_label)
	_hud_wave_label = _make_hud_label("波次 —", 14, Color(0.98, 0.78, 0.32))
	_hud_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor_control(_hud_wave_label, 0.5, 0.0, 0.5, 0.0, -220, 40, 220, 62)
	_reference_hud_root.add_child(_hud_wave_label)

	var player_panel := _make_hud_panel(cyan, Color(0.006, 0.018, 0.030, 0.88))
	# 2026-10-17 主人要求：主 HUD 的背框（底衬 + 描边 + 四角括号）**全部撤掉** —— 太占视野。
	# 统一收敛到 `_make_bare_hud_style()` 的全透明外壳：内边距仍由内层 MarginContainer 承担，
	# 所以血条 / 电芯 / 文字的落位一像素不动；可读性交给 `_make_hud_label` 自带的描边兜底。
	player_panel.add_theme_stylebox_override("panel", _make_bare_hud_style())
	player_panel.name = "PlayerStatusBlock"
	# 受击震动要改它的 `position`：必须是 `_reference_hud_root` 下的绝对锚定控件，
	# 不能是任何 `Container` 的子节点（容器每帧会覆盖子节点位置）。
	_player_status_block = player_panel
	# 2026-12-02 主人要求③：左上最上一行白字撤掉后，状态块整体上提 24 设计 px 补位
	# （44..174 → 20..150）—— 否则顶部会空出一条比血条还高的空档，左上角读起来是"缺了一块"。
	# 尺寸一个像素不动（宽 340 / 高 130 设计 px），`verify_reference_hud_fate_visual`
	# 的 `size.x <= 280` 契约不受影响；受击震动/模态退场均按初始 offsets 平移，自动跟随。
	_anchor_control(player_panel, 0.0, 0.0, 0.0, 0.0, 18, 20, 358, 150)
	_reference_hud_root.add_child(player_panel)
	# tap 头像 → 切换背包（键 I / Tab 等效）
	player_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	player_panel.tooltip_text = "点击打开/关闭背包 [键 I / Tab]"
	player_panel.gui_input.connect(_on_player_status_gui_input.bind(player_panel))
	var player_margin := _make_margin(12, 8, 12, 8)
	player_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player_panel.add_child(player_margin)
	var player_row := HBoxContainer.new()
	player_row.add_theme_constant_override("separation", _hud_int(12))
	player_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player_margin.add_child(player_row)
	var portrait := CODE_HUD_GLYPH_SCRIPT.new() as CodeHUDGlyph
	portrait.custom_minimum_size = _hud_size(Vector2(82, 82))
	portrait.configure("robot", Color(1.0, 0.25, 0.84))
	portrait.visible = false
	player_row.add_child(portrait)
	var stat_vbox := VBoxContainer.new()
	stat_vbox.name = "PlayerStatColumn"
	stat_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	stat_vbox.add_theme_constant_override("separation", _hud_int(6))
	player_row.add_child(stat_vbox)
	_hud_stat_column = stat_vbox
	# 对标《逃离鸭科夫》圆角胶囊血条：HP 读数直接居中嵌在圆角红血条正中央，省去上方冗余独立行
	var hp_stack := Control.new()
	hp_stack.name = "PlayerHealthBarStack"
	hp_stack.custom_minimum_size = _hud_size(Vector2(220, 26))
	hp_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_vbox.add_child(hp_stack)
	# 2026-11-10 主人要求③：血条空槽底纹（斜杆 + 横向位移，灰、暗）。
	# 它是**最底层**（先 add 再让两条 ProgressBar 叠上去），负责把"血条总长"画出来。
	# 此前这段空槽没有任何图形 —— 掉血后只看到红条变短，读不出总量与扣血量。
	_player_hp_track = HUD_HEALTH_BAR_TRACK_SCRIPT.new() as HudHealthBarTrack
	_player_hp_track.name = "PlayerHealthBarTrack"
	_player_hp_track.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player_hp_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_stack.add_child(_player_hp_track)
	_player_delayed_bar = ProgressBar.new()
	_player_delayed_bar.name = "PlayerHealthBarDelayed"
	_player_delayed_bar.custom_minimum_size = _hud_size(Vector2(220, 26))
	_player_delayed_bar.show_percentage = false
	_player_delayed_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player_delayed_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 2026-11-10：本层的 `background` 改为**全透明**，血条槽的唯一所有者让给
	# `PlayerHealthBarTrack`。此前这里是 `PRISM_HP_BG`（alpha 0.72）的空槽，
	# 它会把底纹斜杆整片盖掉；两条 ProgressBar 各带一层空槽，视觉上还会互相叠色。
	var hp_bg_style := _make_bar_style(Color(0.0, 0.0, 0.0, 0.0), 1)
	_player_delayed_bar.add_theme_stylebox_override("background", hp_bg_style)
	_player_delayed_bar.add_theme_stylebox_override(
		"fill", _make_bar_style(HUD_HEALTH_BAR_DELAY_COLOR, 1)
	)
	hp_stack.add_child(_player_delayed_bar)
	hp_bar = ProgressBar.new()
	hp_bar.name = "HPBar"
	hp_bar.custom_minimum_size = _hud_size(Vector2(220, 26))
	hp_bar.show_percentage = false
	hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.12, 0.02, 0.04, 0.0), 1))
	# 平红实心条，无辉光 —— 棱镜语言的条是"色块"，不是"发光管"
	var hp_fill := _make_bar_style(UIPalette.PRISM_HP_RED, 1)
	hp_fill.shadow_size = 0
	hp_bar.add_theme_stylebox_override("fill", hp_fill)
	hp_stack.add_child(hp_bar)
	# 2026-12-02 主人要求④：血条结构层 —— 方角外框 + 上沿受光 + 下沿投影 + 25/50/75 刻度 + 左端端帽。
	# 压在红条之上（刻度要盖住红条）、回血补条与读数之下（补条与数字不能被线穿过）。
	# 纯 `_draw`：不新增背板、不改锚框尺寸，`hp_bar.value` 仍是唯一血量真源。
	_player_hp_trim = HUD_HEALTH_BAR_TRIM_SCRIPT.new() as HudHealthBarTrim
	_player_hp_trim.name = "PlayerHealthBarTrim"
	_player_hp_trim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player_hp_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_stack.add_child(_player_hp_trim)
	# 2026-11-10 主人要求④：回血补条。压在红条**之上**、读数之下 ——
	# 它只在治疗的那一截上把白色前沿推过去，播完自行隐藏。
	_player_heal_bar = HUD_HEALTH_BAR_HEAL_SCRIPT.new() as HudHealthBarHeal
	_player_heal_bar.name = "PlayerHealthBarHeal"
	_player_heal_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player_heal_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_stack.add_child(_player_heal_bar)
	hp_label = _make_hud_label("230 / 230", 16, Color.WHITE)
	hp_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_stack.add_child(hp_label)
	var energy := HBoxContainer.new()
	energy.name = "FlashlightBatteryPanel"
	energy.custom_minimum_size = _hud_size(Vector2(220, 18))
	# 0 间距：三格共用一条边线 ⇒ 读成"一节电池分三舱"，而不是三块独立方块。
	energy.add_theme_constant_override("separation", 0)
	energy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_vbox.add_child(energy)
	_hud_battery_panel = energy
	# 2026-12-02 主人要求④：电芯示意重做 —— 三舱串成**一节电池**：
	#   中性白细线外壳（恒在，是"电池壳"）+ 内缩 2 px 的实心电芯（按电量点亮、tier 变色）
	#   + 末端正极凸头。首/末舱只在外侧倒角，中间舱方角 ⇒ 整体是一个圆柱件的三段。
	# 优化前是三只同样的细框空方块，满格/空格只差 0.32 的透明度，读不出"还剩几格"。
	const BATTERY_CELL_COUNT := 3
	for index in range(BATTERY_CELL_COUNT):
		var pip := Panel.new()
		pip.name = "BatteryCell_%d" % index
		pip.custom_minimum_size = _hud_size(Vector2(32, 13))
		# HBox 默认把子节点纵向拉满（18 设计 px），会把电芯拉成一块竖条 —— 必须 SHRINK_CENTER。
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.add_theme_stylebox_override(
			"panel", _make_battery_cell_shell(false, index, BATTERY_CELL_COUNT)
		)
		energy.add_child(pip)
		var cell_core := Panel.new()
		cell_core.name = "BatteryCellCore"
		cell_core.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell_core.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var core_inset := _hud_size(Vector2(2, 2))
		cell_core.offset_left = core_inset.x
		cell_core.offset_top = core_inset.y
		cell_core.offset_right = -core_inset.x
		cell_core.offset_bottom = -core_inset.y
		# 电芯本体默认隐形；`_apply_battery_fill_color` 按格点亮。
		cell_core.visible = false
		pip.add_child(cell_core)
		if index == BATTERY_CELL_COUNT - 1:
			# 正极凸头：挂在末舱右缘外侧。`Panel` 不裁剪子节点，可以画到框外 ——
			# 这是"这一串是电池而不是三个色块"的形状线索。高度约 40% 舱高、上下居中。
			var nub := Panel.new()
			nub.name = "BatteryCellNub"
			nub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nub.anchor_left = 1.0
			nub.anchor_right = 1.0
			nub.anchor_top = 0.5
			nub.anchor_bottom = 0.5
			nub.offset_left = 0.0
			nub.offset_right = maxf(3.0, _hud_size(Vector2(4, 0)).x)
			nub.offset_top = maxf(2.0, -_hud_size(Vector2(0, 3)).y)
			nub.offset_bottom = maxf(2.0, _hud_size(Vector2(0, 3)).y)
			var nub_style := StyleBoxFlat.new()
			nub_style.bg_color = Color(1.0, 1.0, 1.0, 0.55)
			nub_style.set_corner_radius_all(1)
			nub_style.shadow_size = 0
			nub.add_theme_stylebox_override("panel", nub_style)
			pip.add_child(nub)
		_hud_battery_cells.append(pip)
	_hud_battery_time_label = _make_hud_label("基地内暂停耗电 · 100%", 12, Color(0.84, 0.92, 0.98))
	_hud_battery_time_label.name = "BatteryTimeLabel"
	_hud_battery_time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_battery_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_battery_time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	energy.add_child(_hud_battery_time_label)
	for label in [hp_label, _hud_battery_time_label]:
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.88))
		label.add_theme_constant_override("outline_size", 4)

	# 2026-11-10 主人要求①：翻滚（冲刺）冷却环 —— 不写字，只用环形扫描读数 + 兔子剪影。
	# 第二轮按业主红框改到**屏幕左下角**并放大到 60 设计 px（详见常量块注释）。
	# 用绝对锚定挂在 `_reference_hud_root`：它已不再是状态块的一部分，
	# 塞进 `PlayerStatusBlock` 会撑破那块 130 设计 px 的锚框。
	var dash_ring_size := HUD_DASH_RING_DIAMETER_DESIGN * HUD_UI_SCALE
	_hud_dash_ring = HUD_DASH_RING_SCRIPT.new() as HudDashCooldownRing
	_hud_dash_ring.name = "HudDashCooldownRing"
	_hud_dash_ring.visible = true
	# 锚 (0,1,0,1) = 相对左下角；y 用负偏移表示「距底边多少」。
	_hud_dash_ring.anchor_left = 0.0
	_hud_dash_ring.anchor_top = 1.0
	_hud_dash_ring.anchor_right = 0.0
	_hud_dash_ring.anchor_bottom = 1.0
	_hud_dash_ring.offset_left = HUD_DASH_RING_LEFT_DESIGN * HUD_UI_SCALE
	_hud_dash_ring.offset_top = -(
		HUD_DASH_RING_BOTTOM_DESIGN * HUD_UI_SCALE + dash_ring_size
	)
	_hud_dash_ring.offset_right = (
		HUD_DASH_RING_LEFT_DESIGN * HUD_UI_SCALE + dash_ring_size
	)
	_hud_dash_ring.offset_bottom = -HUD_DASH_RING_BOTTOM_DESIGN * HUD_UI_SCALE
	_hud_dash_ring.z_index = 121
	_reference_hud_root.add_child(_hud_dash_ring)


	# 2026-12-02 主人要求③：左上「塔楼种子 996278409」去掉 —— 这块位置让给世界时钟。
	# **只隐藏、不删节点**：`verify_tower_extraction_return_flow` 逐字读 `tower.seed_label.text`
	# （"塔楼种子 %d"）；`visible=false` 时 text 仍可读写、仍由 `_update_hud_seed_label` 刷新，
	# 探针契约零影响。将来要恢复只需删掉下面这一行。
	seed_label = _make_hud_label("SEED", 12, subdued)
	_anchor_control(seed_label, 0.0, 0.0, 0.0, 0.0, 22, 180, 360, 202)
	_reference_hud_root.add_child(seed_label)
	seed_label.visible = false

	# 右上角小地图：**2026-10-28 起改为"挺进地牢式"矩形拼图**（业主指令）。
	# 与 2026-09-28 退役的圆形雷达不是同一个形态：不跟随玩家、不居中、不裁圆，
	# 固定缩放、右上贴边、房间是"填充+描边+门洞"的矩形块，房型靠图标区分。
	# 规格与依据：docs/v0.1/reference/挺进地牢/minimap实现方式.md
	# 节点名与路径保持不变 —— 多枚探针直接读 get_node("HUD/DungeonMinimap3D")。
	minimap.z_index = 105
	# 设计盒 382×265（×HUD_UI_SCALE 0.8 ⇒ 305.6×212 canvas）。
	# 2026-10-29 业主指令：**去掉半透明底 + 整体缩到业主红框的大小**。
	# 红框在实机截图（1280×720，与 canvas 1:1）上的包围盒是 x 962..1267、y 40..251，
	# 反推设计 px：宽 306/0.8=382.5、高 212/0.8=265 ⇒ 取 382×265；
	# 右缘距屏幕右 13 canvas px ⇒ offset_right=-16（设计 px）；
	# 上缘 40 canvas px ⇒ offset_top=50。
	# 上一版是 458×346（⇒366×277 canvas），因为面板太大糊掉半个右上角 ——
	# 业主直接标了红框要求缩小。这个盒是**上限**，楼层更方时会自动填满（缩放按盒夹紧）。
	_anchor_control(minimap, 1.0, 0.0, 1.0, 0.0, -398, 50, -16, 315)
	minimap.visible = true
	# 2026-10-31 业主指令：**撤掉右上小地图的点击热区**，打开/关闭全层地图只保留键 M。
	# 原先这里挂 MOUSE_FILTER_STOP + tooltip + gui_input，鼠标划过右上角会被小地图吃掉，
	# 战斗中贴边瞄准时误触就弹出全图。现在小地图纯展示：不接管鼠标、无 tooltip、无点击回调，
	# 鼠标事件穿透回战斗（`DungeonMinimap3D._ready()` 本身就把 mouse_filter 设成 IGNORE，
	# 这里不再覆写即恢复该默认）。键 M 走 `_unhandled_input` 的 toggle_floor_map，未受影响。
	_hud_floor_label = _make_hud_label("高塔外层", 15, Color(0.90, 0.94, 0.96))
	_hud_floor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor_control(_hud_floor_label, 1.0, 0.0, 1.0, 0.0, -300, 12, -12, 38)
	_reference_hud_root.add_child(_hud_floor_label)
	# 2026-12-02 主人要求②：右上「高塔外层 · 99F」去掉 —— 与顶部中央的房间标签重复
	# （那里已经写了「99F · 旧航基地 · 安全区」）。只隐藏节点：`_hud_floor_label_text()`
	# 仍被 `verify_expedition_level01_flow` / `verify_test_level_99_flow` 调用，
	# 且每 MINIMAP_RUNTIME_INTERVAL 仍在写 text，口径与可见性无关。
	_hud_floor_label.visible = false

	# —— 右上角遭遇倒计时环（2026-10-16）——
	# 位置按业主标注：右上角，落在世界时间（`WorldDateTimeHUD`，右缘 -18、y 48..98）
	# 正下方。右缘与世界时间对齐同一列 —— 两块右边缘对齐才不会是"一高一低地飘"。
	# 外径 = -126 到 -18 = 108 设计 px，与 `ENCOUNTER_COUNTDOWN_RING_DIAMETER_DESIGN` 同值。
	# 2026-10-28 业主裁定：**挪到画面左下方**。原位置（右上 1.0/0.0 锚点）与小地图矩形拼图
	# 在 y 100..208 必叠，环压在地图上读数虽不被盖住，但两块 UI 抢同一块空间。
	# 改锚 (0.0, 1.0, 0.0, 1.0) = 相对**左下角**定位，地图与环从此分居屏幕两侧，结构上不可能重叠。
	# 落点 40..148 / -148..-40（设计 px）：距左边缘 40、距底边 40。
	# 同区域核查过不撞：`hint` 是居中锚（x 280..1000），`extraction_panel` 居中（x 390..890），
	# `weapon_panel` / `loot_label` 在右下，左侧 y 500 以下原本全空。
	#
	# 2026-11-10 **右移让位给翻滚冷却环**：业主把翻滚环指到左下角（标注红框换算成
	# canvas 是 x 11..66、y 646..697）。本环原设计 (40,-148)..(148,-40) ⇒ canvas
	# x 32..118 / y 602..688，与红框在 x 32..66、y 646..688 重叠 30+ px ——
	# 而本环是有事件才出现的临时件、翻滚环是常驻件，常驻件优先占角落。
	# 右移 60 设计 px 后：canvas x 80..166，与翻滚环右缘 62.4 留 17.6 px。
	_hud_countdown_ring = ENCOUNTER_COUNTDOWN_RING_SCRIPT.new() as EncounterCountdownRing
	_hud_countdown_ring.name = "EncounterCountdownRing"
	_hud_countdown_ring.visible = false
	_hud_countdown_ring.z_index = 120
	_anchor_control(_hud_countdown_ring, 0.0, 1.0, 0.0, 1.0, 220, -148, 328, -40)
	_reference_hud_root.add_child(_hud_countdown_ring)
	# 中间那行时间「用下方金币的字体」= 与右下 `RunLootReadout` **同一个** `_make_hud_label`。
	var countdown_label := _make_hud_label("1:00", 26, RUN_COIN_READOUT_COLOR)
	_outline_labels([countdown_label])
	_hud_countdown_ring.bind_label(countdown_label)
	_hud_countdown_ring.presentation_pulse_requested.connect(_on_encounter_countdown_pulse)
	_hud_encounter_alert = ENCOUNTER_ALERT_OVERLAY_SCRIPT.new()
	_hud_encounter_alert.name = "EncounterAlertOverlay"
	_hud_encounter_alert.visible = false
	_hud_encounter_alert.z_index = 119
	_hud_encounter_alert.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_encounter_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reference_hud_root.add_child(_hud_encounter_alert)
	var alert_warning_label := _make_hud_label("WARNING", 18, Color(1.0, 0.10, 0.08))
	_outline_labels([alert_warning_label])
	_hud_encounter_alert.bind_warning_label(alert_warning_label)
	var reduce_motion := bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	_hud_countdown_ring.set_reduce_motion(reduce_motion)
	_hud_encounter_alert.set_reduce_motion(reduce_motion)
	# 2026-09-28 主人要求：右侧两块「时间」分开处置 —— 下面的本局计时栏（「◷ 00:12 ⏸」）
	# 整个去掉，上面的世界时间只去背板（见 TowerDescent3D._install_world_time_hud）。
	# 只隐藏外壳、不删节点：_update_hud_timer 仍每帧写 _hud_timer_label.text，
	# 节点在树上才不会让那处空引用；将来要恢复也只需删掉下面这一行。
	# 显式命个名：此前它只有自动名 @PanelContainer@N，调试与探针只能按内容猜。
	var timer_panel := _make_bare_hud_panel()
	timer_panel.name = "SessionTimerPanel"
	_anchor_control(timer_panel, 1.0, 0.0, 1.0, 0.0, -214, 318, -18, 358)
	_reference_hud_root.add_child(timer_panel)
	timer_panel.visible = false
	var timer_row := HBoxContainer.new()
	timer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	timer_row.add_theme_constant_override("separation", _hud_int(16))
	timer_panel.add_child(timer_row)
	var timer_caption := _make_hud_label("◷", 18, Color.WHITE)
	timer_row.add_child(timer_caption)
	_hud_timer_label = _make_hud_label("00:00", 17, Color.WHITE)
	timer_row.add_child(_hud_timer_label)
	var pause_icon := CODE_HUD_GLYPH_SCRIPT.new() as CodeHUDGlyph
	pause_icon.custom_minimum_size = _hud_size(Vector2(30, 30))
	pause_icon.configure("pause", Color(0.84, 0.90, 0.96))
	timer_row.add_child(pause_icon)
	_outline_labels([timer_caption, _hud_timer_label])

	var info_panel := _make_hud_panel(cyan, Color(0.008, 0.035, 0.052, 0.50))
	info_panel.name = "CurrentInfoPanel"
	# 放到左侧目标卡下方，避免继续遮挡角色前方与中央战斗视野。
	_anchor_control(info_panel, 0.0, 0.0, 0.0, 0.0, 18, 370, 338, 425)
	_reference_hud_root.add_child(info_panel)
	var info_margin := _make_margin(10, 5, 10, 5)
	info_panel.add_child(info_margin)
	status_label = _make_hud_label("正在建立行动区……", 11, Color(0.76, 0.91, 0.98))
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_margin.add_child(status_label)
	# 2026-09-28 主人要求：任务卡下方那条状态栏（「返回已探索房间 · 已肃清」等）不再显示。
	# 只隐藏外壳：status_label 仍在树上可读写 text —— 多枚探针（门通行提示、波次间歇、
	# 远征 01 门未开诊断、奖励落地回执、有限弹药）都读它的 text，隐藏不影响那些断言。
	info_panel.visible = false

	# 2026-09-28 主人要求（第五轮）：武器栏精简并**挪到右下角**。只保留三项有效信息 ——
	# 枪械模型图标、当前子弹数 · N备弹、命运卡槽占用（0/4）；武器名与「实例 #… · K 详情」
	# 两行不再显示；字号放大。背板口径不变：仍是全透明外壳（_make_bare_hud_panel），
	var weapon_panel := _make_bare_hud_panel()
	weapon_panel.name = "CurrentWeaponPanel"
	# 2026-10-17 主人要求：右下武器栏同样撤掉背框（`_make_bare_hud_panel` 已是全透明外壳，
	# 原先附加的棱镜卡片底衬 + 四角括号在此删除）。弹药读数靠描边压在实景上仍然清晰。
	# 右下角。offset 仍是 canvas 坐标、且会被 ×HUD_UI_SCALE：350×70 → 实际 280×56，
	# 落在 verify_finite_ammo_flow 的「250..312 × 44..59」尺寸契约内（内容更小 ⇒ 由锚框决定）。
	_anchor_control(weapon_panel, 1.0, 1.0, 1.0, 1.0, -368, -90, -18, -20)
	_reference_hud_root.add_child(weapon_panel)
	var special_hud := preload("res://assets/art/ui/special_items/ui_special_item_hud_root.tscn").instantiate() as SpecialItemHUD
	special_hud.name = "SpecialItemHUD"
	special_hud.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	special_hud.offset_left = -336.0
	special_hud.offset_top = -76.0
	special_hud.offset_right = -240.0
	special_hud.offset_bottom = -14.0
	_reference_hud_root.add_child(special_hud)
	special_hud.configure(player.get_special_item_controller())
	# 右下武器栏：tap 在主武器 / 副武器 之间切换（_on_ammo_changed 里 [N] 会自动反映新槽位）
	weapon_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	weapon_panel.tooltip_text = "点击切换主/副武器 [键 1 / 2]"
	weapon_panel.gui_input.connect(_on_weapon_panel_gui_input.bind(weapon_panel))
	var weapon_margin := _make_margin(8, 4, 10, 4)
	weapon_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_panel.add_child(weapon_margin)
	var weapon_row := HBoxContainer.new()
	# 内容靠右贴角：面板宽度由锚框（280）撑住，内容只有约 200 ⇒ 右侧对齐才不会飘在中间。
	weapon_row.alignment = BoxContainer.ALIGNMENT_END
	weapon_row.add_theme_constant_override("separation", _hud_int(8))
	weapon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_margin.add_child(weapon_row)
	# 棱镜实体白底黑字方键帽 [1/2]
	var weapon_keycap := UIStyleFactory.make_prism_keycap_badge("1", _hud_int(12), _hud_size(Vector2(22, 20)))
	weapon_keycap.name = "WeaponSlotKeycap"
	weapon_keycap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	weapon_row.add_child(weapon_keycap)
	_hud_weapon_model_icon = ITEM_MODEL_ICON_SCENE.instantiate() as ItemModelIcon3D
	_hud_weapon_model_icon.name = "CurrentWeaponModelIcon3D"
	_hud_weapon_model_icon.custom_minimum_size = _hud_size(Vector2(60, 44))
	_hud_weapon_model_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hud_weapon_model_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_row.add_child(_hud_weapon_model_icon)
	_refresh_hud_weapon_model(true)
	# 有效信息一：当前子弹数 · N备弹（不再显示弹匣容量）。font 26×0.8 → 21 px。
	ammo_label = _make_hud_label("0 · 0备弹", 26, Color.WHITE)
	ammo_label.custom_minimum_size = _hud_size(Vector2(92, 42))
	ammo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_row.add_child(ammo_label)
	# 有效信息二：命运卡槽占用，只留「已用/容量」。天青色小号，与左边白色弹药数区分开。
	_hud_weapon_fate_label = _make_hud_label("0/0", 15, UIPalette.PRISM_ACCENT)
	_hud_weapon_fate_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_weapon_fate_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_row.add_child(_hud_weapon_fate_label)
	# 武器名（[N] 名称 · 主/副武器）：主人要求「其它文字不要」⇒ 不再显示。
	# 但节点保留在树上并继续接收 weapon_meta_text —— Presenter 的只读投影契约
	# （verify_hud_presenter_3d）要求该字段逐字产出，删节点会让写入路径空引用。
	_hud_weapon_meta_label = _make_hud_label("当前武器 · 未装备", 9, Color(0.92, 0.95, 0.98))
	_hud_weapon_meta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_weapon_meta_label.visible = false
	weapon_panel.add_child(_hud_weapon_meta_label)
	_outline_labels([ammo_label, _hud_weapon_fate_label])
	# 有效信息三（2026-10-15）：右下角只显示本局金币（保持字号26与右对齐契约）。
	loot_label = _make_hud_label("金币 0", 26, RUN_COIN_READOUT_COLOR)
	loot_label.name = "RunLootReadout"
	loot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	loot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_anchor_control(loot_label, 1.0, 1.0, 1.0, 1.0, -420, -148, -36, -90)
	_reference_hud_root.add_child(loot_label)
	_outline_labels([loot_label])
	# 角色身侧换弹环继续挂在 HUD 根：不受武器图标缩放/隐藏影响，不恢复世界环。
	# 每帧投影角色位置；进度与生命周期仍只消费真实武器事件。
	# z_index 保证提示画在场景之上。
	_hud_reload_ring = HUD_RELOAD_RING_SCRIPT.new() as HudReloadRing
	_hud_reload_ring.name = "HudReloadRing"
	_hud_reload_ring.z_index = 1
	_hud_reload_ring.visible = false
	_hud_reload_ring.size = _hud_size(
		Vector2(HUD_RELOAD_RING_OUTER_DIAMETER_DESIGN, HUD_RELOAD_RING_OUTER_DIAMETER_DESIGN)
	)
	_reference_hud_root.add_child(_hud_reload_ring)
	_place_hud_reload_ring()
	for quick_index in range(2):
		var quick_panel := _make_bare_hud_panel()
		quick_panel.name = "QuickItemHUD_%d" % quick_index
		# 2026-12-02 主人要求①：左下两个快捷槽的「空」去掉，**只保留快捷键**。
		# 空槽 = 全透明外壳 + 只有 `[3]` / `[4]`；背板由 `_refresh_quick_item_hud`
		# 在槽里真有物品时现给（那时需要一层底托住 3D 图标，不然模型飘在实景上）。
		# 面板尺寸仍由锚框决定（46.4×44 canvas），`verify_finite_ammo_flow` 的
		# 「≤50×48 且 bg alpha ≤ 0.51」两条契约都不受影响。
		quick_panel.add_theme_stylebox_override("panel", _make_quick_item_slot_style(false))
		# Position both beside the dash portrait, in the same lower-left modal group.
		var left := HUD_DASH_RING_LEFT_DESIGN + HUD_DASH_RING_DIAMETER_DESIGN + 8.0 + 65.0 * quick_index
		var bottom := -HUD_DASH_RING_BOTTOM_DESIGN
		_anchor_control(quick_panel, 0.0, 1.0, 0.0, 1.0, left, bottom - 55.0, left + 58.0, bottom)
		_reference_hud_root.add_child(quick_panel)
		# 快捷物品槽：[3]/[4] 直接 tap 使用，对应键位 use_quick_item_1/2
		quick_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		quick_panel.tooltip_text = "点击使用快捷物品 [键%d]" % (quick_index + 3)
		quick_panel.gui_input.connect(_on_quick_item_gui_input.bind(quick_index, quick_panel))
		var quick_box := VBoxContainer.new()
		quick_box.alignment = BoxContainer.ALIGNMENT_CENTER
		quick_box.add_theme_constant_override("separation", _hud_int(2))
		quick_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quick_panel.add_child(quick_box)
		var quick_icon_host := Control.new()
		quick_icon_host.name = "QuickItemIconHost_%d" % quick_index
		quick_icon_host.custom_minimum_size = _hud_size(Vector2(48, 35))
		quick_icon_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quick_box.add_child(quick_icon_host)
		_hud_quick_item_icon_hosts.append(quick_icon_host)
		var quick_label := _make_hud_label("[%d]" % (quick_index + 3), 13, Color(0.92, 0.96, 1.0))
		quick_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		quick_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quick_box.add_child(quick_label)
		_hud_quick_item_labels.append(quick_label)
		_outline_labels([quick_label])
	_refresh_quick_item_hud()

	# 从布局原始锚点登记一次。迟装的世界时钟在模态同步时补登记。
	var upper_left := Vector2(-540, -300)
	var upper_right := Vector2(420, -300)
	var lower_left := Vector2(-420, 260)
	var lower_right := Vector2(420, 260)
	for node: Control in [player_panel, seed_label]:
		_register_hud_corner(node, upper_left)
	for node: Control in [minimap, _hud_floor_label]:
		_register_hud_corner(node, upper_right)
	for node: Control in [_hud_dash_ring, _reference_hud_root.get_node("QuickItemHUD_0"), _reference_hud_root.get_node("QuickItemHUD_1")]:
		_register_hud_corner(node, lower_left)
	for node: Control in [weapon_panel, special_hud, loot_label]:
		_register_hud_corner(node, lower_right)

	# 右下角不再放 R/SHIFT/F/E 四个动作键图标：动作本身仍走 InputMap（键盘与手柄照常），
	# 这里只去掉 HUD 上的可视 + 点击入口。


## 屏幕外怪物指示箭头（UI-HUD r2）。设计与判据见
## `docs/v0.1/design/对话与战斗信息呈现设计.md` 的「屏幕外怪物指示箭头」。
##
## 2026-12-02 主人要求隐藏：屏幕边缘那两支红色小三角不再出现。
## 关掉的是**安装点**（这里直接不建节点），不是把箭头画成透明 ——
## 建了再藏等于每帧还在算投影、还在占 HUD 子节点，只是看不见，属于自欺。
## 恢复：把 OFFSCREEN_ENEMY_INDICATOR_ENABLED 改回 true，其余代码一行不动。
const OFFSCREEN_ENEMY_INDICATOR_ENABLED := false
##
## 放在 `$HUD` 下、而**不是** ReferenceCombatHUD 里：它与小地图同属"看世界"的层，
## 不参与 HUD 面板布局；`z_index = 110` 压在小地图（105）之上、低血量暗角（220）之下，
## 保证箭头不被面板背板吃掉，但也盖不住血量告急的全屏效果。
func _install_offscreen_enemy_indicator() -> void:
	if not OFFSCREEN_ENEMY_INDICATOR_ENABLED:
		return
	if _offscreen_indicator != null and is_instance_valid(_offscreen_indicator):
		return
	var indicator := OFFSCREEN_INDICATOR_SCRIPT.new() as OffscreenEnemyIndicator3D
	indicator.name = "OffscreenEnemyIndicator3D"
	indicator.set_anchors_preset(Control.PRESET_FULL_RECT)
	indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	indicator.z_index = 110
	$HUD.add_child(indicator)
	_offscreen_indicator = indicator


func _on_weapon_panel_gui_input(event: InputEvent, panel: PanelContainer) -> void:
	# tap 在主/副武器槽之间循环：当前 0 → 切 1，当前 1 → 切 0。状态本身存于 Player3D.active_weapon_slot。
	if not _is_panel_press(event):
		return
	if player == null:
		return
	var current_slot := 0
	if player.has_method("get_active_weapon_slot"):
		current_slot = int(player.call("get_active_weapon_slot"))
	var next_slot := 1 if current_slot == 0 else 0
	_select_weapon_slot(next_slot)
	_flash_action_key(panel)
	get_viewport().set_input_as_handled()

func _on_quick_item_gui_input(event: InputEvent, quick_index: int, panel: PanelContainer) -> void:
	# tap 使用快捷物品：对齐键位 3/4。空槽/物品耗尽时 _use_quick_item 会写 status_label 反馈。
	if not _is_panel_press(event):
		return
	_use_quick_item(quick_index)
	_flash_action_key(panel)
	get_viewport().set_input_as_handled()

func _is_panel_press(event: InputEvent) -> bool:
	# 同时识别 PC 鼠标左键和移动端触屏按下（武器栏 / 快捷物品 / 小地图 / 头像面板共用）
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		return st.pressed
	return false

func _on_player_status_gui_input(event: InputEvent, panel: PanelContainer) -> void:
	# tap 头像面板 = I / Tab 键
	if not _is_panel_press(event):
		return
	# 演出期间点 HUD 也不开背包（与键盘 I 同一判据）。
	if _scripted_input_hold:
		return
	if _inventory_ui != null:
		_inventory_ui.toggle_inventory_panel()
	_flash_action_key(panel)
	get_viewport().set_input_as_handled()

func _build_modal_close_button(label: String, on_press: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.tooltip_text = label + "（对应 ESC 键）"
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = _hud_size(Vector2(150, 36))
	btn.add_theme_font_size_override("font_size", _hud_int(13))
	UIStyleFactory.apply_prism_button(btn, "ghost", 2, 13, 2, "none")
	btn.pressed.connect(on_press)
	return btn

func _ensure_inventory_close_button() -> void:
	_teardown_inventory_close_button()

func _teardown_inventory_close_button() -> void:
	if _inventory_close_button != null and is_instance_valid(_inventory_close_button):
		_inventory_close_button.queue_free()
	_inventory_close_button = null

func _close_inventory_via_button() -> void:
	if _inventory_ui != null:
		_inventory_ui.set_inventory_panel_open(false)


func _flash_action_key(panel: Control) -> void:
	if not is_instance_valid(panel):
		return
	var original_modulate := panel.modulate
	panel.modulate = Color(1.55, 1.55, 1.55, 1.0)
	var tween := create_tween()
	tween.tween_interval(0.10)
	tween.tween_callback(func():
		if is_instance_valid(panel):
			panel.modulate = original_modulate
	)


func _tap_input_action(action: StringName) -> void:
	# 仿照 Player3D._tap_input_action：把一次性的 input action 注入 Input 单次队列。
	# Player3D 端 _update_combat_input / PlayerFlashlight3D._unhandled_input / 状态机的
	# is_action_just_pressed("dash") 都会在下一帧检测到。
	var pressed_event := InputEventAction.new()
	pressed_event.action = action
	pressed_event.pressed = true
	Input.parse_input_event(pressed_event)
	var released_event := InputEventAction.new()
	released_event.action = action
	released_event.pressed = false
	Input.parse_input_event(released_event)


func _make_hud_panel(accent: Color, background: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_hud_style(accent, background, 1))
	return panel


func _make_hud_style(accent: Color, background: Color, border_width: int) -> StyleBoxFlat:
	# 局内 HUD 弹层统一到「棱镜线框」：冷蓝半透底 + 白系细线，零圆角、零投影。
	# 底色 alpha 仍严格 <= 0.50（verify_finite_ammo_flow 的透明度契约）。
	var style := StyleBoxFlat.new()
	style.bg_color = Color(
		UIPalette.PRISM_SURFACE.r,
		UIPalette.PRISM_SURFACE.g,
		UIPalette.PRISM_SURFACE.b,
		minf(maxf(background.a, 0.0), 0.50)
	)
	# 只有"语义色"（危险 / 警告 / 强调）才允许给线着色，其余一律走次级白线 ——
	# 避免把旧的霓虹青当成"结构色"铺满整屏。
	var semantic := UIStyleFactory.prism_normalize_color(accent)
	if semantic == UIPalette.PRISM_DANGER or semantic == UIPalette.PRISM_WARN or semantic == UIPalette.PRISM_ACCENT:
		style.border_color = semantic
	else:
		style.border_color = UIPalette.PRISM_LINE_SOFT
	style.set_border_width_all(maxi(1, border_width))
	style.set_corner_radius_all(2)
	style.shadow_size = 0
	return style


## 构造「棱镜线框」HUD 卡片 StyleBox：极淡深蓝底衬 + 1px 白线方角细框，零辉光。
## 严格保证 alpha <= 0.50 —— verify_finite_ammo_flow 的五十趴透明度探针契约。
func _make_prism_hud_card_style(
	border_color: Color = UIPalette.PRISM_LINE_SOFT,
	alpha: float = 0.44,
	radius: int = 2,
	border_width: int = 1
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(
		UIPalette.PRISM_SURFACE.r,
		UIPalette.PRISM_SURFACE.g,
		UIPalette.PRISM_SURFACE.b,
		clampf(alpha, 0.0, 0.50)
	)
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.shadow_size = 0
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style



## 全透明 HUD 外壳：撤掉底色、描边、圆角与外发光，只保留 PanelContainer 的布局职责。
## 2026-09-28 主人连续要求去掉各处背板，统一收敛到这一个口径，免得每处各写一遍。
## 注意：全透明 StyleBox 仍参与 PanelContainer 的内容边距计算，所以内层
## MarginContainer 的数值是唯一内边距来源时，内容位置不会变。
func _make_bare_hud_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = Color(0, 0, 0, 0)
	style.set_border_width_all(0)
	style.set_corner_radius_all(0)
	style.shadow_size = 0
	return style


## 无背板 HUD 外壳的构造入口。对齐 _make_hud_panel 的签名习惯，但外观恒为全透明。
## 必须走 StyleBoxFlat 覆盖：PanelContainer 若不覆盖 panel，会退回主题默认深色底，
## 那样「去掉背板」就失效了。
func _make_bare_hud_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_bare_hud_style())
	return panel


## 快捷物品槽（左下 `[3]` / `[4]`）的外壳。**空槽全透明** —— 2026-12-02 主人要求①：
## 那两个空方块去掉，只留快捷键读数（读数靠 `_make_hud_label` 自带描边压在实景上）。
## 只有槽里真有物品时才给一层 46% 墨底 + 1 px 弱线：那时底下有一个 3D 模型图标，
## 没有底会跟实景糊在一起。
func _make_quick_item_slot_style(has_item: bool) -> StyleBoxFlat:
	var style := _make_bare_hud_style()
	if not has_item:
		return style
	style.bg_color = Color(UIPalette.PRISM_INK, 0.46)
	style.border_color = Color(
		UIPalette.PRISM_LINE_SOFT.r,
		UIPalette.PRISM_LINE_SOFT.g,
		UIPalette.PRISM_LINE_SOFT.b,
		0.24
	)
	style.set_border_width_all(1)
	style.set_corner_radius_all(_hud_int(3))
	return style


## 给 Label 加文字描边。撤掉背板后文字直接压在实景上，浅色天花板/桥体下
## 白字与浅蓝字会同明度而读不出。描边不是背板 —— 不占像素、不改颜色、不改布局。
func _outline_labels(labels: Array) -> void:
	for entry in labels:
		var label := entry as Label
		if label == null:
			continue
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		label.add_theme_constant_override("outline_size", 5)


func _make_bar_style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	return style


## 电芯外壳（2026-12-02 主人要求④）：1 px 方角细线 + 极淡内底。
## **外壳恒为中性白**，颜色只由内部电芯给 —— 外壳跟着 tier 变绿会变成"三块绿方块"，
## 读不出"电池外壳 + 里面的电"这层结构。`filled` 只改亮度，不改存在性：
## 三格总量必须任何时候都读得出来。
## `index` / `count` 只用于把首末舱的外侧倒角，让三舱连成一个圆柱件。
func _make_battery_cell_shell(filled: bool, index: int = 1, count: int = 3) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.020, 0.035, 0.055, 0.16 if filled else 0.26)
	style.border_color = Color(1.0, 1.0, 1.0, 0.52 if filled else 0.26)
	style.set_border_width_all(1)
	var radius := 2
	var first := index <= 0
	var last := index >= count - 1
	style.corner_radius_top_left = radius if first else 0
	style.corner_radius_bottom_left = radius if first else 0
	style.corner_radius_top_right = radius if last else 0
	style.corner_radius_bottom_right = radius if last else 0
	style.shadow_size = 0
	return style


## 电芯本体：外壳内缩 2 px 的实心块，颜色吃 `_apply_battery_fill_color` 的 tier 色。
func _make_battery_core_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color.r, color.g, color.b, 0.92)
	style.set_corner_radius_all(1)
	style.shadow_size = 0
	return style


func _make_hud_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", _hud_int(font_size))
	# 调色板收口：HUD 里散落的硬编码色（近白 / 霓虹青 / 金币金 / 平红）按色相
	# 归到棱镜语义槽，不再逐处改写 —— 语义分工（危险/警告/强调/成功）完整保留。
	# 原色的 alpha 予以保留（有些 HUD 字本来就带半透，例如淡出态）。
	var normalized := UIStyleFactory.prism_normalize_color(color)
	normalized.a = color.a
	label.add_theme_color_override("font_color", normalized)
	# HUD 压在明亮低多边形实景上，白字必须留描边 —— 棱镜规范 §4.4 的可读性例外，
	# 也是"无背板 / 无卡片"语言下唯一能保证任意背景可读的手段。
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.025, 0.045, 0.94))
	label.add_theme_constant_override("outline_size", 3)
	var font := UIStyleFactory.make_prism_font(1)
	if font != null:
		label.add_theme_font_override("font", font)
	return label


func _make_margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", _hud_int(left))
	margin.add_theme_constant_override("margin_top", _hud_int(top))
	margin.add_theme_constant_override("margin_right", _hud_int(right))
	margin.add_theme_constant_override("margin_bottom", _hud_int(bottom))
	return margin


func _anchor_control(
	control: Control,
	anchor_left: float, anchor_top: float, anchor_right: float, anchor_bottom: float,
	offset_left: float, offset_top: float, offset_right: float, offset_bottom: float
) -> void:
	control.anchor_left = anchor_left
	control.anchor_top = anchor_top
	control.anchor_right = anchor_right
	control.anchor_bottom = anchor_bottom
	control.offset_left = offset_left * HUD_UI_SCALE
	control.offset_top = offset_top * HUD_UI_SCALE
	control.offset_right = offset_right * HUD_UI_SCALE
	control.offset_bottom = offset_bottom * HUD_UI_SCALE


func _hud_size(value: Vector2) -> Vector2:
	return value * HUD_UI_SCALE


func _hud_int(value: int) -> int:
	return maxi(1, int(round(float(value) * HUD_UI_SCALE)))


func _register_hud_corner(node: Control, retreat: Vector2) -> void:
	if not is_instance_valid(node):
		return
	var node_id := node.get_instance_id()
	if _hud_corners.has(node_id):
		return
	_hud_corners[node_id] = {
		"offsets": Vector4(node.offset_left, node.offset_top, node.offset_right, node.offset_bottom),
		"retreat": retreat,
	}


func _apply_hud_corner(node: Control) -> void:
	if not is_instance_valid(node):
		return
	var entry := _hud_corners.get(node.get_instance_id(), {}) as Dictionary
	if entry.is_empty():
		return
	var original: Vector4 = entry["offsets"]
	var progress := _hud_coin_progress if node == loot_label else _hud_corner_progress
	var offset: Vector2 = entry["retreat"] * progress
	if node == _player_status_block:
		offset += _player_shake_offset
	# 成对平移锚偏移，不用动画中的 position 重建锚框。
	node.offset_left = original.x + offset.x
	node.offset_right = original.z + offset.x
	node.offset_top = original.y + offset.y
	node.offset_bottom = original.w + offset.y


func _set_hud_corner_progress(progress: float) -> void:
	_hud_corner_progress = progress
	for node_id in _hud_corners.keys():
		var node := instance_from_id(node_id) as Control
		if node == null:
			_hud_corners.erase(node_id)
		elif node != loot_label:
			_apply_hud_corner(node)


func _set_hud_coin_progress(progress: float) -> void:
	_hud_coin_progress = progress
	_apply_hud_corner(loot_label)


func _sync_hud_corners(inventory_open: bool) -> void:
	if _hud_corners.is_empty():
		return
	var world_clock := _reference_hud_root.get_node_or_null("WorldDateTimeHUD") as Control if is_instance_valid(_reference_hud_root) else null
	if world_clock != null and not _hud_corners.has(world_clock.get_instance_id()):
		# 2026-12-02：世界时钟从右上挪到左上（塔楼种子原位），退场方向随之改成左上。
		# 仍用右上那套 (420, -300) 会让它在模态时往**屏幕里**滑，压在血条上。
		_register_hud_corner(world_clock, Vector2(-540, -300))
		_apply_hud_corner(world_clock)
	var obscured := inventory_open or _has_exclusive_modal()
	var coin_obscured := obscured and not _door_fate_active
	var reduced := bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	if obscured != _hud_corners_obscured or (reduced and not is_equal_approx(_hud_corner_progress, float(obscured))):
		_hud_corners_obscured = obscured
		if _hud_corner_transition_tween != null and _hud_corner_transition_tween.is_valid():
			_hud_corner_transition_tween.kill()
		if reduced:
			_set_hud_corner_progress(float(obscured))
		else:
			_hud_corner_transition_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_hud_corner_transition_tween.tween_method(_set_hud_corner_progress, _hud_corner_progress, float(obscured), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if coin_obscured != _hud_coin_obscured or (_door_fate_active and not is_zero_approx(_hud_coin_progress)) or (reduced and not is_equal_approx(_hud_coin_progress, float(coin_obscured))):
		_hud_coin_obscured = coin_obscured
		if _hud_coin_transition_tween != null and _hud_coin_transition_tween.is_valid():
			_hud_coin_transition_tween.kill()
		if reduced or _door_fate_active:
			_set_hud_coin_progress(float(coin_obscured))
		else:
			_hud_coin_transition_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_hud_coin_transition_tween.tween_method(_set_hud_coin_progress, _hud_coin_progress, float(coin_obscured), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _on_inventory_open_changed(opened: bool) -> void:
	if opened and _has_exclusive_modal():
		_inventory_ui.set_inventory_panel_open(false)
		status_label.text = "先完成当前交互，再打开背包"
		return
	_sync_player_input_lock()
	if opened:
		status_label.text = "背包已打开 · 左键使用/装备，右键存入保险格"
		_ensure_inventory_close_button()
	else:
		status_label.text = "背包已关闭 · 继续搜索、战斗或撤离"
		_teardown_inventory_close_button()


func _has_exclusive_modal() -> bool:
	# 撤离不再锁定输入：玩家可以自由移动/开枪/翻滚；
	# _extraction_defense_active 仅作为“撤离进行中”标记存在。
	return (
		_completed
		or _door_fate_active
		or (is_instance_valid(_weapon_panel) and _weapon_panel.visible)
		or (is_instance_valid(_character_panel) and _character_panel.visible)
		or (_full_map_overlay != null and is_instance_valid(_full_map_overlay))
		or (_workbench_panel != null and is_instance_valid(_workbench_panel))
		or (_merchant_ui != null and is_instance_valid(_merchant_ui) and _merchant_ui.visible)
	)


## 子类覆盖：塔楼入口层持有主页面/开场影片；普通 Dungeon 不持有入口覆盖层。
## 输入锁仍由本 Owner 统一裁决，避免覆盖层直接写入后被下一帧清掉。
func is_main_entry_input_locked() -> bool:
	return false


func _cursor_context() -> UiCursorMode.Presentation:
	if not _cursor_world_ready or _expedition_loading_active or _expedition_bootstrap_failed:
		return UiCursorMode.Presentation.HIDDEN
	if is_main_entry_input_locked() or _has_exclusive_modal():
		return UiCursorMode.Presentation.UI
	if is_instance_valid(_inventory_ui) and _inventory_ui.is_inventory_open():
		return UiCursorMode.Presentation.UI
	if is_instance_valid(_death_dialog) and _death_dialog.is_visible_in_tree():
		return UiCursorMode.Presentation.UI
	if _is_player_dead():
		return UiCursorMode.Presentation.HIDDEN
	if is_instance_valid(_channel_manager_encounter) and _channel_manager_encounter.dialogue_needs_cursor():
		return UiCursorMode.Presentation.UI
	if (
		_run_vending_tutorial_locked or player.aim_locked or _narrative_holds_player_input()
		or NarrativeDirector.is_camera_override_active() or NarrativeDirector.is_actor_facing_overridden()
	):
		if NarrativeDirector.can_advance_mouse_dialogue():
			return UiCursorMode.Presentation.UI
		return UiCursorMode.Presentation.HIDDEN
	return UiCursorMode.Presentation.AIM


func _sync_player_input_lock() -> void:
	if player == null:
		return
	var inventory_open := _inventory_ui != null and _inventory_ui.is_inventory_open()
	_sync_hud_corners(inventory_open)
	# 主页面/开场影片是塔楼层的进程级覆盖层，不属于 Dungeon3D 的普通模态 UI。
	# 但它们仍然占有真实 Player3D 的相机与展示期输入；若不纳入这里的唯一
	# 锁裁决，MainEntryScreen3D.present() 写入的 true 会在下一帧被覆盖回 false，
	# 造成主页面期间可以移动、瞄准和开火。
	var main_entry_open := is_main_entry_input_locked()
	player.set_input_locked(
		_has_exclusive_modal()
		or inventory_open
		or main_entry_open
		or _run_vending_tutorial_locked
		or _narrative_holds_player_input()
	)


## 剧情演出期间的输入独占归叙事导演（08 文档 §5.5）。本函数被 15+ 处调用，
## 不加这一条就会逐帧把演出的锁顶掉 —— 表现为"剧本说了停住，角色照常能动"，
## 且运行时没有任何报错。所以这里显式让权。
##
## `_scripted_input_hold` 是**同一优先级的第二条来源**：不走时间轴剧本的短演出
## （基地战败救援，见 `Base99Rescue3D`）也要独占输入。它必须并入本函数而不是
## 让演出方直接 `player.set_input_locked(true)` —— 直接写会被这里逐帧覆盖。
func _narrative_holds_player_input() -> bool:
	if _scripted_input_hold:
		return true
	return (
		NarrativeDirector != null
		and NarrativeDirector.has_method("is_player_input_locked")
		and bool(NarrativeDirector.is_player_input_locked())
	)


## 脚本化演出登记/释放输入独占。重复调用幂等（同值不重算）。
##
## `force = true` 用于**逐帧兜底**：`set_input_locked()` 在 `current_hp <= 0` 时会
## 静默不生效，而血量可能在锁之后再被回填。演出方每帧发现"锁没落下"就强制重来一次，
## 不能指望那一发一定成功。
##
## 除了 `input_locked`，这里**同时停掉鼠标朝向**（`Player3D.set_aim_locked()`）：
## `input_locked` 按设计只拦移动/开火/交互，鼠标仍能转身 —— 那是给剧本 `actor.face`
## 留的口子。整段演出要求"玩家完全无法操作"时，必须把这条也关掉，否则玩家
## 晃一下鼠标就能把趴着的人转过来（2026-11-08 业主反馈）。
func set_scripted_input_hold(held: bool, force := false, source: String = "legacy") -> void:
	if held:
		_scripted_input_hold_sources[source] = true
	else:
		_scripted_input_hold_sources.erase(source)
	var effective := not _scripted_input_hold_sources.is_empty()
	if _scripted_input_hold == effective and not force:
		return
	_scripted_input_hold = effective
	_sync_player_input_lock()
	if player == null or not is_instance_valid(player):
		return
	if player.has_method("set_aim_locked"):
		player.call("set_aim_locked", effective)
	if effective:
		# 锁只拦输入；进锁前那一帧的残余速度仍会把人推走几十厘米。
		player.velocity = Vector3.ZERO


## 供叙事收口时要求重算（08 文档 §5.5）。归还独占权后必须再裁决一次 ——
## 本函数是事件驱动的（27 处调用），演出结束后没人再喊它，
## 玩家就会一直锁着：键盘与开枪全废、鼠标仍能转向，且运行时零报错。
func refresh_player_input_lock() -> void:
	_sync_player_input_lock()


func _close_inventory_for_modal() -> void:
	if _inventory_ui != null and _inventory_ui.is_inventory_open():
		_inventory_ui.set_inventory_panel_open(false)


func _install_fate_tutorial() -> void:
	if is_instance_valid(_fate_tutorial) or (test_mode and not enable_fate_tutorial_in_test):
		return
	_fate_tutorial = preload("res://src/narrative/FateTutorial3D.gd").new()
	_fate_tutorial.name = "FateTutorial3D"
	_fate_tutorial.call("configure", self)
	add_child(_fate_tutorial)


func _install_run_vending_tutorial() -> void:
	if is_instance_valid(_run_vending_tutorial) or (test_mode and not enable_run_vending_tutorial_in_test):
		return
	_run_vending_tutorial = preload("res://src/narrative/RunVendingTutorial3D.gd").new()
	_run_vending_tutorial.name = "RunVendingTutorial3D"
	_run_vending_tutorial.call("configure", self)
	add_child(_run_vending_tutorial)


func set_run_vending_tutorial_locked(locked: bool, reason := "run_vending_tutorial") -> void:
	_run_vending_tutorial_locked = locked
	_run_vending_tutorial_lock_reason = reason if locked else ""
	_sync_player_input_lock()


func get_run_vending_tutorial_station_snapshot() -> Dictionary:
	if _completed or player == null or not is_instance_valid(player) or player.current_hp <= 0:
		return {}
	if _current_room_id.is_empty() or not is_inside_tree() or (not _room_by_id.has(_current_room_id) and not _secret_branch_room_ids.has(_current_room_id)):
		return {}
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null:
		room = _secret_branch_room_ids.get(_current_room_id) as DungeonRoom3D
	if room == null or not room.is_inside_tree() or not is_ancestor_of(room):
		return {}
	for value in room.find_children("*", "ServiceStation3D", true, false):
		var station := value as ServiceStation3D
		if station == null or station.station_type != "merchant" or not station.is_inside_tree() or not room.is_ancestor_of(station):
			continue
		var snapshot := station.get_snapshot()
		if bool(snapshot.get("player_in_range", false)):
			return {"station": station, "room_id": room.room_id, "station_type": "merchant", "player_in_range": true}
	return {}


func set_fate_tutorial_locked(locked: bool) -> void:
	if _fate_tutorial_locked == locked:
		return
	if locked:
		var focus := get_viewport().gui_get_focus_owner()
		_fate_tutorial_focus = weakref(focus) if is_instance_valid(focus) and is_instance_valid(_fate_overlay) and _fate_overlay.is_ancestor_of(focus) else null
		if _fate_tutorial_focus != null:
			focus.release_focus()
	_fate_tutorial_locked = locked
	if is_instance_valid(_fate_presentation):
		_fate_presentation.call("set_dialogue_reserved", locked)
	_refresh_door_fate_prices()
	_sync_player_input_lock()
	if not locked and _door_fate_active and not _fate_overlay_closing:
		var previous := _fate_tutorial_focus.get_ref() as Control if _fate_tutorial_focus != null else null
		_fate_tutorial_focus = null
		if is_instance_valid(previous) and previous.is_visible_in_tree() and _fate_overlay.is_ancestor_of(previous) and UiMenuFocus.is_focusable(previous):
			previous.grab_focus()
		else:
			for button in _fate_choice_buttons:
				if is_instance_valid(button) and not button.disabled:
					_maybe_focus_fate_card(button)
					break


func try_close_modal_for_pause() -> bool:
	if _fate_tutorial_locked:
		return false
	if is_instance_valid(_channel_manager_encounter) and _channel_manager_encounter.try_close_dialogue():
		return true
	if is_instance_valid(_fate_confirm):
		_fate_confirm.call("cancel")
		return true
	if _fate_purchase_busy:
		return true
	if is_instance_valid(_character_panel) and _character_panel.visible:
		_character_panel.begin_close()
		return true
	if is_instance_valid(_weapon_panel) and _weapon_panel.visible:
		_weapon_panel.hide_panel()
		return true
	if _full_map_overlay != null and is_instance_valid(_full_map_overlay):
		_close_full_map()
		return true
	if _inventory_ui != null and _inventory_ui.is_inventory_open():
		if not _inventory_ui.try_close_special_skill_picker():
			_inventory_ui.set_inventory_panel_open(false)
		return true
	if _workbench_panel != null and is_instance_valid(_workbench_panel):
		handle_esc()
		return true
	if _merchant_ui != null and is_instance_valid(_merchant_ui) and _merchant_ui.visible:
		_merchant_ui.hide_merchant()
		return true
	if _door_fate_active:
		_cancel_door_fate_selection()
		return true
	return false


func _toggle_full_map() -> void:
	if _full_map_overlay != null and is_instance_valid(_full_map_overlay):
		_close_full_map()
		return
	if _has_exclusive_modal():
		status_label.text = "先完成当前交互，再打开楼层大地图"
		return
	_close_inventory_for_modal()
	_full_map_overlay = Control.new()
	_full_map_overlay.name = "ExploredFloorMapOverlay"
	_full_map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_full_map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_map_overlay.z_index = 850
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(UIPalette.PRISM_DIM.r, UIPalette.PRISM_DIM.g, UIPalette.PRISM_DIM.b, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_map_overlay.add_child(dim)
	_full_map_control = DungeonMinimap3D.new()
	_full_map_control.name = "FullFloorMap3D"
	_full_map_control.set_anchors_preset(Control.PRESET_CENTER)
	_full_map_control.position = Vector2(-470, -300)
	_full_map_control.size = Vector2(940, 600)
	_full_map_control.custom_minimum_size = Vector2(940, 600)
	_full_map_control.set_full_map_mode(true)
	_full_map_control.copy_state_from(minimap)
	_full_map_overlay.add_child(_full_map_control)
	var hint := _make_hud_label("M / ESC 关闭 · 仅显示本层已探索房间与当前位置", 14, UIPalette.PRISM_LABEL)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor_control(hint, 0.5, 1.0, 0.5, 1.0, -360, -44, 360, -16)
	_full_map_overlay.add_child(hint)
	$HUD.add_child(_full_map_overlay)
	_sync_player_input_lock()
	# tap 关闭按钮（ESC 等效）
	var radar_close_btn := _build_modal_close_button("关闭 · ESC", _close_full_map)
	_anchor_control(radar_close_btn, 1.0, 0.0, 1.0, 0.0, -180, 18, -18, 60)
	_full_map_overlay.add_child(radar_close_btn)
	_radar_close_button = radar_close_btn
	status_label.text = "楼层大地图已打开 · 仅展示已探索区域"


func _close_full_map() -> void:
	if _full_map_overlay != null and is_instance_valid(_full_map_overlay):
		_full_map_overlay.queue_free()
	_full_map_overlay = null
	_full_map_control = null
	if _radar_close_button != null and is_instance_valid(_radar_close_button):
		_radar_close_button.queue_free()
	_radar_close_button = null
	_sync_player_input_lock()
	status_label.text = "楼层大地图已关闭"


func _configure_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = visual_theme.fog_color.darkened(0.32)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = visual_theme.ambient_color
	# 暗室保留低照度层次而非纯黑；玩家真实灯光只影响材质，玩法显隐仍完全独立。
	environment.ambient_light_energy = clampf(visual_theme.ambient_energy * 0.32, 0.16, 0.22)
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.18
	environment.fog_enabled = true
	environment.fog_light_color = visual_theme.fog_color.lightened(0.13)
	environment.fog_light_energy = 0.36
	environment.fog_density = visual_theme.fog_density
	environment.fog_height = 0.0
	environment.fog_height_density = 0.0  # 纯距离雾，关闭高度差异
	world_environment.environment = environment
	if GraphicsSettingsManager != null:
		GraphicsSettingsManager.set_environment_color_grading(environment, scene_file_path, color_grading_profile)
		GraphicsSettingsManager.register_environment(environment)
	key_light.light_color = visual_theme.key_light_color.lerp(Color(1.0, 0.54, 0.24), 0.18)
	key_light.light_energy = 0.10
	key_light.shadow_enabled = true
	key_light.light_cull_mask = GameDesignConfig.LIGHT_MASK_WORLD_AND_PLAYER
	key_light.shadow_caster_mask = GameDesignConfig.SHADOW_MASK_WORLD_AND_PLAYER
	key_light.add_to_group(EnemyIllumination3D.SUN_GROUP)
	key_light.set_meta("gameplay_light_kind", "sun")
	if GameplaySpatialRegistry3D != null:
		GameplaySpatialRegistry3D.register_node(key_light, GameplaySpatialRegistry3D.KIND_SUN)
		key_light.tree_exiting.connect(GameplaySpatialRegistry3D.unregister_node.bind(key_light))


func apply_performance_quality(profile: String) -> void:
	if world_environment.environment != null:
		world_environment.environment.fog_enabled = (
			profile != "low"
			and (GraphicsSettingsManager == null or GraphicsSettingsManager.is_enabled("distance_fog"))
		)
		world_environment.environment.fog_density = (
			visual_theme.fog_density
			if profile == "high"
			else visual_theme.fog_density * 0.72
		)
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 96.0 if profile == "high" else 64.0 if profile == "balanced" else 36.0


## 读取页活动时让装配按房间交还主线程；普通入口与专项仍同步完成。
func _uses_loading_frame_budget() -> bool:
	return not test_mode and IrisTransition != null and IrisTransition.is_loading_scene(self)


func _load_bootstrap_resource(path: String, type_hint := "", required := true, isolate_script_load := false) -> Resource:
	# 同一关卡的多个房间常共享资源。直接持有就绪对象，省去重复扫描和逐件等待。
	var cached := LOADING_RESOURCE_WARMUP.hold_cached(path, type_hint, _loading_scene_resources)
	if cached != null:
		return cached
	if type_hint == "PackedScene":
		var warm_error := await LOADING_RESOURCE_WARMUP.warm(path, get_tree(), _loading_scene_resources)
		if warm_error != OK:
			return null
		# 依赖扫描可能跨帧，期间其他请求也可能已完成目标。
		cached = LOADING_RESOURCE_WARMUP.hold_cached(path, type_hint, _loading_scene_resources)
		if cached != null:
			return cached
		if isolate_script_load:
			# 外观脚本可能带嵌套 preload，和主场景一样让独立线程收取最终场景。
			# 纹理、模型仍沿用原有批次，缓存命中也不启动线程。
			var scene := await MAIN_SCENE_LOAD.new().read_scene(path)
			if scene != null:
				_loading_scene_resources.append(scene)
			elif required:
				push_error("后台场景读取失败：%s" % path)
			return scene
	var error := ResourceLoader.load_threaded_request(path, type_hint)
	if error != OK:
		if required:
			push_error("后台读取失败：%s (%s)" % [path, error_string(error)])
		return null
	# 已就绪则同帧收取，仍在加载时每帧只轮询一次。
	var status := ResourceLoader.load_threaded_get_status(path)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(path)
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		if status == ResourceLoader.THREAD_LOAD_FAILED:
			ResourceLoader.load_threaded_get(path)
		if required:
			push_error("后台资源读取失败：%s" % path)
		return null
	var resource := ResourceLoader.load_threaded_get(path)
	# 保持强引用，确保房间内的 load 只命中缓存。
	if resource != null:
		_loading_scene_resources.append(resource)
	return resource


func _load_room_visual_for_loading(room: DungeonRoom3D) -> bool:
	var path := room.static_layout_scene_path
	if path.is_empty() or not DungeonRoom3D.use_expedition_static_layout_scenes or not ResourceLoader.exists(path):
		return true
	return await _load_bootstrap_resource(path, "PackedScene") != null


func _build_room_shell_for_loading(room: DungeonRoom3D) -> bool:
	if not await _load_room_visual_for_loading(room):
		_on_loading_resource_failed(room.static_layout_scene_path)
		return false
	room.ensure_shell_built()
	room.visible = true
	await get_tree().process_frame
	return true


func _on_loading_resource_failed(path: String) -> void:
	_expedition_bootstrap_failed = true
	_complete_expedition_loading(true, "地图装配资源不可用：%s" % path)
	push_error("地图装配资源不可用：%s" % path)


func _generate_layout() -> void:
	_prepare_layout_rooms()
	_plan_room_layout()
	_ensure_structural_shells_resident()
	_finish_layout_connections()


## 分批预读实际候选。正式装配仍由 matching_path 核签，失配及失败走原静态布局。
func _warm_static_layout_pair(first: int) -> void:
	if not DungeonRoom3D.use_expedition_static_layout_scenes:
		return
	const ArtSource := preload("res://src/world3d/RuntimeRoomArtSource.gd")
	var paths: Array[String] = []
	for index in range(first, mini(first + 2, _rooms.size())):
		var room := _rooms[index]
		var path := room.static_layout_scene_path
		if path.is_empty():
			continue
		if not paths.has(path) and ResourceLoader.exists(path):
			paths.append(path)
		if ArtSource.supports(room):
			var candidate := ArtSource.art_path(path, ArtSource.describe(room))
			if not candidate.is_empty() and not paths.has(candidate) and ResourceLoader.exists(candidate, "PackedScene"):
				paths.append(candidate)
	if not paths.is_empty():
		await LOADING_RESOURCE_WARMUP.warm_scenes(paths, get_tree(), _loading_scene_resources)
		RuntimePerformanceManager.keep_layouts(paths)


func _generate_layout_for_loading() -> void:
	_prepare_layout_rooms()
	_plan_room_layout()
	await get_tree().process_frame
	for index in _rooms.size():
		if index % 2 == 0:
			await _warm_static_layout_pair(index)
			if not is_inside_tree() or is_queued_for_deletion() or _expedition_bootstrap_failed:
				return
		if not await _build_room_shell_for_loading(_rooms[index]):
			return
	_finish_layout_connections()
	await _prebuild_entry_room_details()


## 加载页「逐房渲染预热」的取数口：本局所有可游玩房间，按装配顺序。
##
## 为什么需要它：跨门那一帧墙钟 200~1100 ms，但 GPU 只有 7~9 ms、draw call 不变、
## `OBJECT_RESOURCE_COUNT` 恒定 —— 资源早在装配期随壳体一起 load 完了。剩下的是
## **渲染管线第一次遇到这间房的材质组合时同步编译**（同一间房第二遍就快一半）。
## 解法是在加载页把每间房各画一帧，让这笔编译在玩家看不到的时候付掉。
##
## 只读：不建细节、不改流送、不刷怪。加载页自己建临时视口与相机取景。
func get_room_warmup_targets() -> Array[DungeonRoom3D]:
	var targets: Array[DungeonRoom3D] = []
	for room in _rooms:
		var typed := room as DungeonRoom3D
		if typed != null and is_instance_valid(typed):
			targets.append(typed)
	return targets


## 只读本局会经过盒编排的内容声明，不编排波次、不抽随机数、不预约身份。
func _box_enemy_resource_plan(rooms: Array[DungeonRoom3D], include_common := false, index_preplaced := false) -> Dictionary:
	var common := {}
	if not include_common:
		for kind in EnemyAvatar3D.common_warmup_kinds():
			common[EnemyAvatar3D.formal_normal_scene_path_for(kind)] = true
	var paths := {}
	for room in rooms:
		if room.authored_layout_peaceful:
			continue
		if _room_has_encounter_trigger(room):
			for stage: Dictionary in room.encounter.get("stages", []):
				for spec: Dictionary in stage.get("monsters", []):
					var kind := str(spec.get("type", ""))
					if kind == "strong_random":
						var choices := MonsterVariants.all_variant_ids()
						for candidate: String in (choices if not choices.is_empty() else STRONG_RANDOM_FALLBACK):
							_add_enemy_and_recruits_resource_routes(paths, common, candidate)
					elif MonsterInjector.is_authorable_enemy_type(kind):
						_add_enemy_and_recruits_resource_routes(paths, common, kind)
			continue
		if room.room_type not in HOSTILE_ROOM_TYPES and room.room_type != "EVENT":
			continue
		var placements := room.spawn_placements
		var plan_actors := index_preplaced and room.room_type == "COMBAT" and _uses_authored_box_direct(room) and not _room_requires_entry_activation(room)
		var actor_count := 0
		var seen := {}
		for stage: Array in _resolve_encounter_stages(room.encounter, placements.size()):
			for index: int in stage:
				if seen.has(index) or not placements[index] is Dictionary:
					continue
				seen[index] = true
				var box := SpawnBoxCatalog.resolve_placement_box(placements[index])
				for spawn: Dictionary in box.get("spawns", []):
					# 仅估算下限，不掷骰、不调用注入器、不产生预约或占位。
					var count := maxi(0, int(spawn.get("count_min", 0))) * maxi(1, int(placements[index].get("box_count_multiplier", 1)))
					if plan_actors:
						actor_count += count
					var pool: Array = spawn.get("type_pool", [])
					var candidates: Array = pool if not pool.is_empty() else [spawn.get("type", "")]
					for kind: String in candidates:
						if not MonsterInjector.is_authorable_enemy_type(kind):
							continue
						_add_enemy_and_recruits_resource_routes(paths, common, kind)
						if index_preplaced and room.room_type == "COMBAT" and candidates.size() == 1:
							var id := room.get_instance_id()
							var jobs: Array = _nearby_presentation_jobs.get(id, [])
							var route := "crt:" + kind if CRT_RULES.WAKE_VISUALS.has(kind) else EnemyAvatar3D.formal_normal_scene_path_for(kind)
							if not route.is_empty():
								for _n in mini(count, PREPLACED_RESERVE_LIMIT - jobs.size()):
									jobs.append(route)
								if not jobs.is_empty():
									_nearby_presentation_jobs[id] = jobs
		if actor_count >= PREPLACED_BUDGET_MIN_ACTORS:
			_preplaced_nearby_targets[room.get_instance_id()] = mini(PREPLACED_RESERVE_LIMIT, actor_count)
	return paths


static func _add_enemy_and_recruits_resource_routes(paths: Dictionary, common: Dictionary, kind: String) -> void:
	_add_box_enemy_resource_routes(paths, common, kind)
	if CRT_RULES.PROFILES.get(kind, {}).get("crt_support", "") == "recruit":
		for recruit: String in CRT_RULES.RECRUITS:
			_add_box_enemy_resource_routes(paths, common, recruit)


static func _add_box_enemy_resource_routes(paths: Dictionary, common: Dictionary, kind: String) -> void:
	for path: String in EnemyAvatar3D.box_presentation_scene_paths_for(kind):
		if common.has(path):
			continue
		if not paths.has(path):
			paths[path] = []
		var kinds: Array = paths[path]
		if not kinds.has(kind):
			kinds.append(kind)


## 仅用于互相独立、已经按路径去重的表现资源。先持有已命中项，失败后只重试缺失项。
func _warm_scene_group(paths: Dictionary, required: bool) -> Dictionary:
	var states := {}
	var pending: Array[String] = []
	for path: String in paths:
		var scene := ResourceLoader.get_cached_ref(path) as PackedScene
		if scene == null:
			pending.append(path)
			continue
		if not _loading_scene_resources.has(scene):
			_loading_scene_resources.append(scene)
		states[path] = "reused"
	if pending.is_empty():
		return states
	await LOADING_RESOURCE_WARMUP.warm_scenes(pending, get_tree(), _loading_scene_resources)
	for path in pending:
		var scene := await _load_bootstrap_resource(path, "PackedScene", required) as PackedScene
		if scene != null:
			states[path] = "loaded"
	return states


## 只持有 PackedScene 和依赖，不实例化。失败留给正式首用的现有装配路径处理。
var _loading_enemy_report := {}
var _reading_enemy_resources := false


func begin_loading_enemy_resources() -> void:
	if _reading_enemy_resources or not _loading_enemy_report.is_empty():
		return
	_reading_enemy_resources = true
	_loading_enemy_report = await _warm_box_enemy_resources(get_room_warmup_targets())
	_reading_enemy_resources = false


func _warm_box_enemy_resources(rooms: Array[DungeonRoom3D]) -> Dictionary:
	var started := Time.get_ticks_msec()
	var paths := _box_enemy_resource_plan(rooms)
	var entries: Array[Dictionary] = []
	var completed := true
	var states := await _warm_scene_group(paths, false)
	for path: String in paths:
		var state := str(states.get(path, "failed"))
		if state == "failed":
			completed = false
			push_warning("刷怪表现资源未预加载，保留首用路径：%s" % path)
		entries.append({"path": path, "kinds": paths[path], "state": state})
	return {"completed": completed, "elapsed_ms": Time.get_ticks_msec() - started, "entries": entries}


## 逐房各画一帧，把渲染管线的首次编译提前付掉。**加载页与验收探针共用这一份实现**，
## 免得探针里另写一份复制品、量到的不是正式路径。
##
## `parent` 用来挂临时视口，必须已在场景树里；`budget_ms <= 0` 表示不限时。
## 返回 `{skipped, rooms, total, elapsed_ms, truncated}`。
##
## 取景：房间中心抬高 2.6 m、俯 12°、偏 35°，一帧里同时看到两面墙与角落陈设。
## 相机走独立 `SubViewport`（继承根视口的 `World3D`）⇒ 不动玩家、不触发房间切换、
## 不建 `RuntimeDetail`、不刷怪，玩法时序一个字节都没改。
## Prepare clean visual instances independently of room streaming and encounters.
func _index_nearby_room_presentation(rooms: Array[DungeonRoom3D]) -> void:
	_nearby_presentation_jobs.clear()
	_preplaced_nearby_targets.clear()
	for room in rooms:
		var paths := _box_enemy_resource_plan([room], true, true)
		var normal_paths: Array[String] = []
		for path: String in paths:
			for kind: String in paths[path]:
				if path == EnemyAvatar3D.formal_normal_scene_path_for(kind) and not CRT_RULES.PROFILES.has(kind):
					normal_paths.append(path)
					break
		var id := room.get_instance_id()
		var jobs: Array = _nearby_presentation_jobs.get(id, [])
		for path in normal_paths:
			if not jobs.has(path) and jobs.size() < PREPLACED_RESERVE_LIMIT:
				jobs.append(path)
				if jobs.size() < PREPLACED_RESERVE_LIMIT:
					jobs.append(path)
		if not jobs.is_empty():
			_nearby_presentation_jobs[id] = jobs


func _next_nearby_room_to_prepare(current: DungeonRoom3D, position: Vector3) -> DungeonRoom3D:
	var best_distance := NEARBY_PREPARATION_DISTANCE_M * NEARBY_PREPARATION_DISTANCE_M
	var best: DungeonRoom3D
	for value in _room_neighbors.get(current.room_id, []):
		var target := _room_by_id.get(str(value)) as DungeonRoom3D
		if not is_instance_valid(target) or target.is_queued_for_deletion() or target.cleared:
			continue
		var id := target.get_instance_id()
		if not _nearby_presentation_jobs.has(id):
			if _spawned_rooms.has(target.room_id) or int(_preplaced_nearby_targets.get(id, 0)) <= _preplaced_actor_reserve.size():
				continue
		var local_point: Variant = current.get_connection_port_towards(target.room_id).get("position")
		var point := target.global_position
		if local_point is Vector3:
			point = current.to_global(local_point as Vector3)
		else:
			var door := current.get_door_node_towards(target.room_id)
			if is_instance_valid(door):
				point = door.global_position
		var distance := position.distance_squared_to(point)
		if distance <= best_distance:
			best_distance = distance
			best = target
	return best


func _prepare_neighbor_presentation_step(current: DungeonRoom3D, position: Vector3) -> bool:
	var target := _next_nearby_room_to_prepare(current, position)
	if target == null:
		return false
	var id := target.get_instance_id()
	if not _nearby_presentation_jobs.has(id):
		return _prepare_preplaced_reserve(_preplaced_nearby_targets[id])
	var jobs: Array = _nearby_presentation_jobs[id]
	var path := str(jobs.pop_front())
	if jobs.is_empty():
		_nearby_presentation_jobs.erase(id)
	var queue := get_node(PRESENTATION_QUEUE.NODE_NAME)
	if path.begins_with("crt:"):
		return queue.prepare_crt(path.trim_prefix("crt:"))
	return queue.prepare_normal_model(path, PREPLACED_RESERVE_LIMIT)


func _prepare_preplaced_reserve(target: int) -> bool:
	# 复用邻房空闲时隙，先做模型，下一时隙才准备逻辑实例。单次开销过大时立即停。
	var count := mini(PREPLACED_ACTORS_PER_FRAME, mini(target, PREPLACED_RESERVE_LIMIT) - _preplaced_actor_reserve.size())
	var started := Time.get_ticks_usec()
	for index in count:
		var actor := ENEMY_SCENE.instantiate() as Enemy3D
		if actor == null:
			return index > 0
		_preplaced_actor_reserve.append(actor)
		if Time.get_ticks_usec() - started >= PREPLACED_RESERVE_USEC:
			break
	return count > 0


func _tick_nearby_room_preparation(delta: float) -> void:
	if (_nearby_presentation_jobs.is_empty() and _preplaced_nearby_targets.is_empty()) or _expedition_loading_active or _completed:
		return
	_nearby_presentation_elapsed += delta
	if _nearby_presentation_elapsed < NEARBY_PREPARATION_INTERVAL_S:
		return
	_nearby_presentation_elapsed = 0.0
	if player == null or player.input_locked or delta > 0.020:
		return
	var current := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if current == null or _room_is_sealed(current.room_id) or int(_alive_by_room.get(current.room_id, 0)) > 0:
		return
	_prepare_neighbor_presentation_step(current, player.global_position)


func _draw_enemy_group(group: String, parent: Node, view_size: Vector2i, plan: Dictionary) -> Dictionary:
	var crt := group == "crt"
	var routes := EnemyWarmup.crt_first_draw_plan(plan) if crt else plan
	var paths: Array = routes.loaded.keys() if crt else routes.keys()
	var scenes: Array[Resource] = []
	var cacheable := not paths.is_empty() and not ("--no-" + group + "-first-draw") in OS.get_cmdline_user_args()
	for path: String in paths:
		var scene := ResourceLoader.get_cached_ref(path)
		if scene == null or (crt and not routes.loaded[path]):
			cacheable = false
			break
		scenes.append(scene)
	var signature := RuntimePerformanceManager.draw_signature(routes, view_size)
	signature.append(scenes)
	if cacheable:
		var cached := RuntimePerformanceManager.reuse_draw(group, signature, _loading_scene_resources)
		if not cached.is_empty():
			return cached
	var first := _loading_scene_resources.size()
	var report: Dictionary
	if crt:
		report = await EnemyWarmup.warm_crt_first_draw(parent, view_size, plan, _loading_scene_resources)
	else:
		report = await EnemyWarmup.warm_normal_first_draw(parent, view_size, plan, _loading_scene_resources)
	if cacheable:
		RuntimePerformanceManager.retain_draw(group, signature, report, _loading_scene_resources.slice(first))
	return report


func warm_room_materials(parent: Node, view_size: Vector2i, frames_per_room: int, budget_ms: int) -> Dictionary:
	var report := {"skipped": false, "rooms": 0, "total": 0, "elapsed_ms": 0, "truncated": "",
		"roar_icon": {"completed": false, "reason": "not_started", "rendered_frames": 0, "alpha_states": [], "retained": false},
		"occlusion_overlay": {"applicable": false, "completed": false, "reason": "not_applicable", "frames": 0}}
	var targets := get_room_warmup_targets()
	report["total"] = targets.size()
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree() or targets.is_empty():
		report["skipped"] = true
		return report

	var geometry_started := Time.get_ticks_msec()
	var direct_boxes_skipped := 0
	var boxes := 0
	var navigation_meshes := 0
	var clutter_paths := {}
	var service_paths := {}
	var queue := get_node(PRESENTATION_QUEUE.NODE_NAME)
	var prepare_neighbors := bool(queue.get("room_preparation_enabled"))
	for room in targets:
		if prepare_neighbors:
			room.index_authored_decorations()
			for path in room.get_authored_service_visual_paths():
				service_paths[path] = true
		for path in room.get_clutter_warmup_paths():
			clutter_paths[path] = true
		if prepare_neighbors and room.room_type == "COMBAT":
			room.prepare_streamed_navigation(room.room_id in _room_neighbors.get(_current_room_id, []))
		if room.prepare_authored_navigation_mesh() != null:
			navigation_meshes += 1
			_fate_ui_resources.tick(false)
			await get_tree().process_frame
		if room.encounter.get("spawn_mode", "") != "preplaced":
			continue
		# 直刷房仅跳过不会消费的盒内安全候选，不跳过导航与正式编成。
		if _uses_authored_box_direct(room):
			direct_boxes_skipped += room.spawn_placements.size()
			continue
		for index in room.spawn_placements.size():
			var placement := _box_placement_at(room.spawn_placements, index)
			if placement.is_empty():
				continue
			var box := SpawnBoxCatalog.resolve_placement_box(placement)
			var center := room.snap_box_center_to_tile(placement["box_center"], int(box.get("wall_recess_tiles", SpawnBoxCatalog.DEFAULT_WALL_RECESS_TILES)))
			var radians := deg_to_rad(float(placement["box_rotation"]))
			room.static_box_candidates(center, (placement["box_size"] as Vector2) * 0.5, cos(radians), sin(radians), room._spawn_clearance(), true)
			boxes += 1
		await get_tree().process_frame
	report["navigation_meshes"] = navigation_meshes
	report["direct_boxes_skipped"] = direct_boxes_skipped
	report["static_boxes"] = boxes
	report["static_box_ms"] = Time.get_ticks_msec() - geometry_started
	var scene_started := Time.get_ticks_msec()
	var clutter := await _warm_scene_group(clutter_paths, true)
	var services := await _warm_scene_group(service_paths, false)
	report["clutter_scenes"] = clutter.size()
	report["authored_service_scenes"] = services.size()
	report["scene_prepare_ms"] = Time.get_ticks_msec() - scene_started
	report["scenes_reused"] = clutter.values().count("reused") + services.values().count("reused")
	report["scenes_missing"] = clutter_paths.size() + service_paths.size() - clutter.size() - services.size()
	while _reading_enemy_resources:
		await get_tree().process_frame
	var box_resources := _loading_enemy_report
	_loading_enemy_report = {}
	if box_resources.is_empty() or not box_resources.get("completed", false):
		box_resources = await _warm_box_enemy_resources(targets)
	report["box_enemy_resources"] = box_resources
	if prepare_neighbors:
		_index_nearby_room_presentation(targets)
		var current := _room_by_id.get(_current_room_id) as DungeonRoom3D
		if current != null and player != null:
			var deadline := Time.get_ticks_usec() + 2400
			for _sample in PREPLACED_RESERVE_LIMIT * 2:
				if _next_nearby_room_to_prepare(current, player.global_position) == null:
					break
				_prepare_neighbor_presentation_step(current, player.global_position)
				if Time.get_ticks_usec() >= deadline:
					await get_tree().process_frame
					deadline = Time.get_ticks_usec() + 2400
			report["reserve"] = queue.get_snapshot()
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		report["truncated"] = "interrupted"
		return report
	report["crt_first_draw"] = await _draw_enemy_group("crt", parent, view_size, box_resources)
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		report["truncated"] = "interrupted"
		return report
	var normal_plan := EnemyWarmup.normal_first_draw_plan(_box_enemy_resource_plan(targets, true))
	var normal_draw := await _draw_enemy_group("normal", parent, view_size, normal_plan)
	report["normal_first_draw"] = normal_draw
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		report["truncated"] = "interrupted"
		return report
	if normal_draw["applicable"] and not normal_draw["completed"] and normal_draw["reason"] not in ["disabled", "headless_no_render"]:
		push_warning("普通怪首绘未完成：%s %s" % [normal_draw["reason"], normal_draw["failures"]])
	var viewport := SubViewport.new()
	viewport.name = "RoomWarmViewport"
	viewport.size = view_size
	# 不建自己的 World3D：继承父视口 ⇒ 画的就是关卡本身。
	viewport.own_world_3d = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	parent.add_child(viewport)
	var camera := Camera3D.new()
	camera.name = "RoomWarmCamera"
	camera.fov = 70.0
	camera.near = 0.05
	camera.far = 160.0
	camera.rotation_degrees = Vector3(-12.0, 35.0, 0.0)
	camera.current = true
	viewport.add_child(camera)
	camera.global_position = targets[0].global_position + Vector3.UP * 2.6

	await _warm_level_elite_visuals(camera, targets)
	report["elite_visuals"] = _warm_elite_holders.keys()
	report["roar_icon"] = await _warm_monster_roar_icon(camera)

	var started := Time.get_ticks_msec()
	var done := 0
	# 用同一离屏相机按房分摊首次材质提交，不追加独立等待帧。
	var gear := player.get_weapon_snapshot() if is_instance_valid(player) else {}
	var visual_id := str(gear.get("bullet_id", ""))
	if not Projectile3D.BULLET_VISUAL_REGISTRY.has(visual_id):
		visual_id = ""
	var model_samples: Array[Dictionary] = [
		{"id": "item_health_potion", "use_action": "heal"},
		{"id": "item_battery_l"},
	]
	var gun_id := str(gear.get("gun_id", ""))
	if not gun_id.is_empty():
		# 快照给出的是装配 ID。只预绘对应外观，不把装配 ID 当成物品 ID 创建临时武器实例。
		model_samples.push_front({"subtype": "gun_body", "assembly_id": gun_id, "id": gun_id})
	var drawn_models: Array[String] = []
	var variants := Projectile3D.BULLET_VISUAL_REGISTRY.keys()
	variants.erase(visual_id)
	report["extra_projectiles"] = []
	var reward_visuals := TreasureChest3D.make_render_warmup_sample()
	reward_visuals.position = Vector3(0.0, -1.0, -5.0)
	camera.add_child(reward_visuals)
	for room in targets:
		if not is_instance_valid(room) or not room.is_inside_tree():
			continue
		if budget_ms > 0 and Time.get_ticks_msec() - started > budget_ms:
			report["truncated"] = "budget"
			break
		_fate_ui_resources.tick(false)
		camera.global_position = room.global_position + Vector3(0, 2.6, 0)
		var pool := get_node_or_null("ProjectilePool3D") as ProjectilePool3D
		var round_sample: Projectile3D
		if done > 0 and pool != null and not variants.is_empty():
			var variant_id := str(variants.pop_front())
			round_sample = pool.begin_render_warmup(camera.to_global(Vector3(0, 0, -4)), variant_id)
			if round_sample != null:
				report["extra_projectiles"].append(variant_id)
		var display_sample: Node3D
		# 首房已有宝箱、怪和弹体。后续每次仅提交一个显示模型，无拾取体、伤害或计时。
		if done > 0 and done <= model_samples.size():
			var item := model_samples[done - 1]
			display_sample = ItemModelFactory3D.create_model(item, Color.WHITE, ItemModelFactory3D.MODEL_ROLE_GROUND)
			display_sample.process_mode = Node.PROCESS_MODE_DISABLED
			display_sample.position = Vector3(0, 0, -3)
			camera.add_child(display_sample)
		var event_sample: Node3D
		if room.room_type == "EVENT" and _is_channel_manager_room(room) and not report.has("channel_manager_visual"):
			# 仅预绘显示模型和屏幕，不创建房间事件、交互入口或传送门。
			event_sample = CHANNEL_MANAGER_ENCOUNTER_SCRIPT.make_npc_visual()
			event_sample.process_mode = Node.PROCESS_MODE_DISABLED
			event_sample.position = Vector3(0, -1.2, -5)
			camera.add_child(event_sample)
		var avatar: Node3D
		var effects: Array[VfxEffectBase3D] = []
		if done == 0:
			var origin := camera.to_global(Vector3(0, 0, -4))
			if pool != null:
				round_sample = pool.begin_render_warmup(origin, visual_id)
				report["projectile_visual"] = visual_id
			avatar = EnemyWarmup.spawn_probe(camera, "melee_chaser")
			if avatar != null:
				avatar.position = Vector3(1, -0.8, -4)
				avatar.call("flash_hit", false)
			# 命中件只有 FX01-21 一件（2026-12-10 FX01-20 僵尸受击件退役后合并）。
			effects.append(VfxPool.acquire(VfxPool3D.FX01_METAL_SPARK_HIT, origin, Color.WHITE, 1.0))
			effects.append(VfxPool.acquire(TreasureChest3D.APPEAR_FX_ASSET, origin, TreasureChest3D.APPEAR_FX_COLOR, TreasureChest3D.APPEAR_FX_SIZE))
		for _i in maxi(1, frames_per_room):
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		if is_instance_valid(event_sample):
			report["channel_manager_visual"] = room.room_id
			# 保留一份已首绘的休眠实例，关卡卸载时由场景树回收。
			if not has_node("WarmChannelManagerVisual") and not is_instance_valid(_channel_manager_encounter):
				event_sample.visible = false
				event_sample.name = "WarmChannelManagerVisual"
				event_sample.reparent(self, false)
			else:
				event_sample.free()
		if is_instance_valid(display_sample):
			drawn_models.append(str(model_samples[done - 1]["id"]))
			display_sample.free()
		done += 1
		if is_instance_valid(round_sample):
			pool.finish_render_warmup(round_sample)
		if done == 1:
			if is_instance_valid(avatar):
				avatar.free()
			for effect in effects:
				if is_instance_valid(effect):
					effect.finish()
			report["pooled_round"] = is_instance_valid(round_sample)
			# Keep the initialized models and their per-instance material RIDs alive.
			# The first chest of each tier takes its model; scene teardown owns unused ones.
			if not has_node("RewardChestWarmVisuals"):
				reward_visuals.visible = false
				reward_visuals.process_mode = Node.PROCESS_MODE_DISABLED
				reward_visuals.reparent(self, false)
			else:
				reward_visuals.free()
	report["occlusion_overlay"] = await _warm_loading_occlusion_overlay(camera)
	report["ground_models"] = drawn_models
	report["rooms"] = done
	report["elapsed_ms"] = Time.get_ticks_msec() - started
	if is_instance_valid(viewport):
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		viewport.queue_free()
	return report


## 无遮挡轮廓能力的关卡正常跳过；子类复用既有预热相机完成实绘。
func _warm_loading_occlusion_overlay(_camera: Camera3D) -> Dictionary:
	return {"applicable": false, "completed": false, "reason": "not_applicable", "frames": 0}


## 保留原 Sprite 与纹理，避免首次起吼才付管线编译；不借用正式怪物的图标。
func _warm_monster_roar_icon(camera: Camera3D) -> Dictionary:
	var report := {"completed": false, "reason": "not_started", "rendered_frames": 0,
		"alpha_states": [], "retained": false, "elapsed_ms": 0}
	if DisplayServer.get_name() == "headless":
		report["reason"] = "headless_no_render"
		return report
	if has_node("MonsterRoarWarmVisual"):
		return get_node("MonsterRoarWarmVisual").get_meta("render_warmup_report").duplicate(true)
	var started := Time.get_ticks_msec()
	var scene := load("res://assets/art/vfx/combat_3d/vfx_monster_roar_icon_root_top3d.tscn") as PackedScene
	var sample := scene.instantiate() as VfxMonsterRoarIcon3D
	camera.add_child(sample)
	sample.activate(camera.to_global(Vector3(0, 0, -3)), Color.WHITE, 0.7, {})
	sample.process_mode = Node.PROCESS_MODE_DISABLED
	for alpha: float in [1.0, 0.5]:
		sample.set_render_warmup_alpha(alpha)
		var state := {"alpha": alpha, "rendered_frames": 0, "frames_drawn_before": Engine.get_frames_drawn()}
		for _i in 3:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			state["rendered_frames"] += 1
			report["rendered_frames"] += 1
		state["frames_drawn_after"] = Engine.get_frames_drawn()
		report["alpha_states"].append(state)
	sample.visible = false
	sample.reparent(self, false)
	sample.name = "MonsterRoarWarmVisual"
	report["retained"] = sample.get_parent() == self
	report["completed"] = report["retained"] and report["rendered_frames"] == 6
	for state: Dictionary in report["alpha_states"]:
		if state["frames_drawn_after"] <= state["frames_drawn_before"]:
			report["completed"] = false
	report["reason"] = "" if report["completed"] else "draw_not_confirmed"
	report["elapsed_ms"] = Time.get_ticks_msec() - started
	sample.set_meta("render_warmup_report", report.duplicate(true))
	return report


## Read the same identities as the encounter system without generating or reserving an actor.
func _warm_level_elite_visuals(camera: Camera3D, rooms: Array[DungeonRoom3D]) -> void:
	var ids: Array[String] = []
	var roaming := _monster_rules.get("roaming_elite", {}) as Dictionary
	if bool(roaming.get("enabled", false)) and not str(roaming.get("elite_id", "")).is_empty():
		ids.append(str(roaming.elite_id))
	for room in rooms:
		if not room.elite_id.is_empty() and not room.elite_id in ids:
			ids.append(room.elite_id)
	for id in ids:
		var record := EliteRosterService.get_record(id)
		var path := str(record.get("presentation_scene", ""))
		if path.is_empty() or _warm_elite_holders.has(path) or str(record.get("state", "")) == "Killed":
			continue
		if await _load_bootstrap_resource(path, "PackedScene", true, true) == null:
			continue
		var visual := EnemyAvatar3D.instantiate_elite_visual(path)
		if visual == null:
			continue
		var holder := Node3D.new()
		holder.position = Vector3(-1, -1.3, -6)
		holder.process_mode = Node.PROCESS_MODE_DISABLED
		camera.add_child(holder)
		holder.add_child(visual)
		await RenderingServer.frame_post_draw
		holder.visible = false
		holder.reparent(self, false)
		_warm_elite_holders[path] = holder


## 加载期把「开局第一眼就要走进去的房间」的细节一起建好。
##
## 为什么只建 start 与其开门邻房、而不是全部：
## `DungeonRoom3D.set_stream_state()` 在 `STREAM_DATA_ONLY` 分支会
## `_unload_runtime_detail()` 把细节整棵 `queue_free()` 并复位 `_detail_built`。
## 装配收尾的 `_update_room_streaming()` 会把「非当前房、非开门邻房」全部降到
## DATA_ONLY ⇒ 那些房间此刻建了也会立刻被卸掉，白付一次实例化 + 一次释放。
## 而 start 是 ACTIVE、开门邻房是 SHELL_READY，两者都不触发卸载，建了就留得住。
##
## 实测（2026-11-08，真渲染 1280x720，RTX 3060）：单间 detail 114~507 ms，
## 进战斗房那一帧合计 195 ms，`_refresh_physical_location_authority()` 同帧 263 ms
## ——玩家感知就是「推门进来一顿」。挪到加载页只多 0.2~0.6 s。
##
## 注意：这一步**不建敌人、不刷波次、不动 `_spawned_rooms`**，只补房间陈设，
## 所以不改变任何"怪什么时候出现"的时序。
## 出生/入场朝向的几何真源：从 `from_room_id` 出发，**主路下一间房**那扇门的世界坐标。
##
## 为什么需要它：角色出生时 `aim_yaw` 是 0（面向世界 −Z），这个方位与关卡朝向无关 ——
## 实测远征01 的起始房入口在东侧（`entry_side = east`）、前进方向在西侧，于是角色
## 出生时正好背对第一间房、面对入口/出口侧，入场近景也跟着拍到了出口。
##
## 判据只用房间图，不认关卡 ID（符合《关卡接入规范》的能力/ID 分离）：
##   1. 主路下一间 = record 的 `parent` 指向本房的第一个房间（计划用 parent_key 表达树，
##      远征01 的 room_01 就是这样挂在 entry 下面）；
##   2. 环状图（EGT 骨架）没有可用 parent 时，退回开放邻边里第一个；
##   3. 门节点优先于房间中心 —— 门在墙上，朝向门才是"朝着出口走"的观感。
##
## 返回 `null` 表示无从判断（没有下一间、也没有门与记录），调用方必须保持原朝向不动。
func forward_door_point_from(from_room_id: String) -> Variant:
	var room := _room_by_id.get(from_room_id) as DungeonRoom3D
	if room == null:
		return null
	var next_id := _main_path_next_room_id(from_room_id)
	if next_id.is_empty():
		return null
	var links := room.get_door_links_snapshot()
	for direction_value in links.keys():
		var door := links[direction_value] as RoomDoor3D
		if door == null or not door.is_inside_tree():
			continue
		if str(door.target_room_id) == next_id:
			return door.global_position
	var next_room := _room_by_id.get(next_id) as DungeonRoom3D
	if next_room != null:
		return next_room.global_position
	return null


func _main_path_next_room_id(from_room_id: String) -> String:
	for record_value in _records:
		var record := record_value as Dictionary
		if str(record.get("parent", "")) != from_room_id:
			continue
		var candidate := str(record.get("id", ""))
		if not candidate.is_empty() and candidate != from_room_id:
			return candidate
	for neighbor_value in (_room_neighbors.get(from_room_id, []) as Array):
		var neighbor_id := str(neighbor_value)
		if not neighbor_id.is_empty() and neighbor_id != from_room_id:
			return neighbor_id
	return ""


func _prebuild_entry_room_details() -> void:
	var start_room := _room_by_id.get("start") as DungeonRoom3D
	if start_room == null:
		return
	var prebuilt: Array[DungeonRoom3D] = [start_room]
	for neighbor_value in (_room_neighbors.get(start_room.room_id, []) as Array):
		var neighbor_id := str(neighbor_value)
		if not bool(_open_edges.get(_edge_key(start_room.room_id, neighbor_id), false)):
			continue
		var neighbor := _room_by_id.get(neighbor_id) as DungeonRoom3D
		if neighbor != null:
			prebuilt.append(neighbor)
	for room in prebuilt:
		room.ensure_detail_built()
		await get_tree().process_frame


func _prepare_layout_rooms() -> void:
	_build_records()
	_build_topology()
	minimap.configure(_records, _open_edges)
	minimap.reveal_room("start")
	for record in _records:
		var room := ROOM_SCENE.instantiate() as DungeonRoom3D
		room.configure({
			"room_id": record["id"], "room_type": record["type"], "size_class": record["size"],
			"doors": record["doors"], "door_targets": record.get("door_targets", {}), "theme": visual_theme,
			"door_policies": _door_policies_for_record(record),
			"seed": run_seed + int(record["index"]) * 104729, "is_main_path": record["main"],
			"custom_dimensions": record.get("custom_dimensions", Vector2.ZERO),
			"tower_module_shell": bool(record.get("tower_module_shell", false)),
			"open_wall_directions": record.get("open_wall_directions", []),
			"enemy_spawn_plan": record.get("enemy_spawn_plan", {}),
			"spawn_placements": record.get("spawn_placements", []),
			"encounter": record.get("encounter", {}),
			# 房间级「额外追加一只指定精英」（2026-11-03）。与其余房间级字段同样逐级透传。
			# 未写本段的关卡得到空串 ⇒ 不追加任何精英，行为逐字不变。
			"elite_id": str(record.get("elite_id", "")),
			"spawn_boxes_only": bool(record.get("spawn_boxes_only", false)),
			"reward_plan": record.get("reward_plan", {}),
			# 宝箱放置层（2026-10-29）：与其余房间级字段同样逐级透传。
			# 未写本段的关卡得到空数组 ⇒ 一个箱子都不建，行为逐字不变。
			"chest_placements": record.get("chest_placements", []),
			"safe_room_corner_l": bool(record.get("safe_room_corner_l", false)),
			# 授权布局壳体（区块00 98F 入口房）：入口房由本路径在开局就实例化，
			# 而其余房间在 FloorBundle 里走 TowerDescent3D._instantiate_dynamic_room。
			# 两处 configure 必须同样透传，否则入口房会退回通用 5m 程序化壳体。
			"authored_layout_shell": bool(record.get("authored_layout_shell", false)),
			"authored_layout_asset_id": str(record.get("authored_layout_asset_id", "")),
			"authored_layout_version": str(record.get("authored_layout_version", "")),
			"authored_layout_room_id": str(record.get("authored_layout_room_id", "")),
			"authored_layout_peaceful": bool(record.get("authored_layout_peaceful", false)),
			"search_facilities_enabled": bool(record.get("search_facilities_enabled", true)),
			"procedural_shell": bool(record.get("procedural_shell", false)),
			"art_layer_keep_structure": bool(record.get("art_layer_keep_structure", false)),
			"wall_contract": record.get("wall_contract", {}),
			"floor_geometry": record.get("floor_geometry", {}),
			"room_role": str(record.get("room_role", "")),
			"room_name_zh": str(record.get("room_name_zh", "")),
			"whitebox_furnishings": record.get("whitebox_furnishings", []),
			# 程序化随机家具总开关：记录里没有这个键 ⇒ true（未声明关卡行为逐字不变）。
			"procedural_furniture_enabled": bool(record.get("procedural_furniture_enabled", true)),
			"reactive_vault": record.get("reactive_vault", {}),
			# 入口安全房中央五件固定易碎陈设：与上一条同一口径，记录里没有这个键 ⇒ true。
			"fixed_lobby_clutter_enabled": bool(record.get("fixed_lobby_clutter_enabled", true)),
			"authored_room_light_on": bool(record.get("authored_room_light_on", false)),
			# 整房无顶灯（98F 第四间门厅，业主 2026-12-10）：与入口房同一条透传路径，
			# 缺省 false ⇒ 未声明该字段的关卡行为逐字不变。
			"authored_room_light_removed": bool(record.get("authored_room_light_removed", false)),
			"room_ceiling_light_only": room_ceiling_light_only,
			"authored_layout_instances": record.get("authored_layout_instances", []),
			"static_layout_scene_path": str(record.get("static_layout_scene_path", "")),
			"connection_ports": record.get("connection_ports", []),
			"camera_profile": record.get("camera_profile", {}),
			"door_endpoint_owners": record.get("door_endpoint_owners", {}),
			"door_opening_style": str(record.get("door_opening_style", room_door_opening_style)),
			"door_panel_visual_scene": room_door_panel_visual,
			# 传送支线位点（支线秘密房间设计 §3.2）：与其余房间级字段同样逐级透传。
			# 未声明位点的房间得到空字典 ⇒ 一个节点都不建，行为逐字不变。
			"secret_site": record.get("secret_site", {}),
			# 易碎小物件随机布置计划：与其余房间级字段同样逐级透传。
			# 未写本段的关卡得到空字典 ⇒ 房间只摆固定件，行为逐字不变。
			"interactive_clutter": record.get("interactive_clutter", {}),
		})
		if record.has("room_wall_height_m"):
			room.set_meta("room_wall_height_m", float(record["room_wall_height_m"]))
		if bool(record.get("whitebox_complete_shell", false)):
			room.set_meta("whitebox_complete_shell", true)
		room.position = record["position"]
		$GeneratedRooms.add_child(room)
		_rooms.append(room)
		_room_by_id[room.room_id] = room
		room.player_entered.connect(_on_room_trigger_entered)
		room.prop_searched.connect(_on_prop_searched)
		room.service_activated.connect(_on_service_activated)
		room.light_toggled.connect(_on_room_light_toggled)
		# 加固：房间可能同时被两条创建路径处理（`TowerDescent3D` 有自己的建房间循环），
		# 重复连接会让一次开箱起两条协程。虽有 `is_opened()` 早退挡着，但那是兜底不是设计。
		if not room.chest_open_requested.is_connected(_on_chest_open_requested):
			room.chest_open_requested.connect(_on_chest_open_requested)
		# 破碎掉币：房间只报「哪一件碎了」，掷骰与发放都在本类。
		# 接线放在与其余房间信号同一处；另一条房间创建路径（TowerDescent3D）也要接，
		# 漏接的表现是「房间里有罐子但永远不掉币」，且不打任何日志。
		if not room.clutter_broken.is_connected(_on_clutter_broken):
			room.clutter_broken.connect(_on_clutter_broken)


## 装配器提供真实场景的足迹和变换；这里仅登记既有房间生命周期，不建第二套壳或门。
func register_external_geometry_room(spec: Dictionary) -> DungeonRoom3D:
	var id := str(spec["id"])
	var existing := _room_by_id.get(id) as DungeonRoom3D
	if is_instance_valid(existing):
		return existing if existing.external_geometry else null
	var pose: Transform3D = spec["transform"]
	var dimensions: Vector2 = spec["dimensions"]
	var size := DungeonRoom3D.size_class_for_dimensions(dimensions)
	var type_id := str(spec.get("type", "COMBAT"))
	var floor_index := int(spec["floor_index"])
	var record := _record(id, type_id, size, pose.origin, [], true, "", _records.size(), -floor_index)
	record.merge({"custom_dimensions": dimensions, "floor_index": floor_index,
		"tower_role": str(spec.get("role", "room")), "external_geometry": true}, true)
	var room := ROOM_SCENE.instantiate() as DungeonRoom3D
	room.configure({"room_id": id, "room_type": type_id, "size_class": size,
		"theme": visual_theme, "seed": run_seed + id.hash(), "is_main_path": true,
		"custom_dimensions": dimensions, "external_geometry": true,
		"search_facilities_enabled": false, "spawn_boxes_only": true,
		"authored_layout_peaceful": true, "spawn_placements": spec.get("spawn_placements", []),
		"encounter": spec.get("encounter", {}), "chest_placements": spec.get("chest_placements", [])})
	var host := $GeneratedRooms as Node3D
	room.transform = host.global_transform.affine_inverse() * pose
	room.name = id
	host.add_child(room)
	_rooms.append(room)
	_room_by_id[id] = room
	_records.append(record)
	_room_neighbors[id] = []
	room.player_entered.connect(_on_room_trigger_entered)
	room.chest_open_requested.connect(_on_chest_open_requested)
	room.ensure_shell_built()
	return room


func _finish_layout_connections() -> void:
	_bind_shared_edge_doors()
	for record in _records:
		if str(record.get("parent", "")).is_empty():
			continue
		var parent: DungeonRoom3D = _room_by_id.get(str(record["parent"])) as DungeonRoom3D
		var child: DungeonRoom3D = _room_by_id.get(str(record["id"])) as DungeonRoom3D
		if parent != null and child != null:
			_build_corridor(parent, child, int(record["index"]))
	_create_extraction()
	_create_secret_branches()


## 传送支线（支线秘密房间设计 §3）：房表声明了 `secret_site` 才装配。
##
## 刻意与主图隔离：
##   · 子图房间**不进** `_records`、不进全层地图、不参与流送与拓扑校验；
##   · 位点坐标由房间外框 + wall 现算，不读设计源世界坐标；
##   · 未声明位点的关卡（塔楼、远征 02）一个节点都不建，行为逐字不变。
func _create_secret_branches() -> void:
	# 幂等：远征在 bootstrap 里显式调用一次，`_finish_layout_connections` 那条链
	# 也可能在别的关卡路径上再调一次。重复装配会造出两套板体。
	#
	# 第二次进来时房间已全部装配完，正好补做「位点外推」：bootstrap 那次房间还没进树，
	# 拿不到墙体几何，暗门会埋在墙里（远征 01 的 S1 实测被墙包住 0.465m）。
	if _secret_branch != null and is_instance_valid(_secret_branch):
		_secret_branch.call("settle_sites")
		return
	var declared := false
	for record in _records:
		if not (record.get("secret_site", {}) as Dictionary).is_empty():
			declared = true
			break
	if not declared:
		return
	var branch_node := SECRET_BRANCH_SCRIPT.new()
	branch_node.name = "SecretBranches"
	add_child(branch_node)
	# 主图房间坐标已是世界坐标，原点取零即可 —— 子图按 +1000m 偏移，不撞主图。
	#
	# 子图房型、走廊、美术都**取自现成实现**，不给支线单开一套：
	#   · `room_templates` = L3 模板表（设计 §3.5 的房型池）；
	#   · `corridor_builder` = 主路同一条 `_build_corridor`；
	#   · `room_theme` = 本关主题，子图房与主路房同材质；
	#   · `beacon_factory` = 主撤离房同一个信标工厂；
	#   · `level_id` = 拼共享房壳路径（子图房借主路房间的正式 tscn，不是灰盒）。
	# 缺任一项时支线**降级但不崩**：模板缺失退回内值尺寸，走廊缺失只告警，
	# 房间壳缺失退回程序化（A18 会把「灰盒」判红）。
	var branch_level_id := _resolve_branch_level_id()
	branch_node.configure(
		Vector3.ZERO, run_seed, _records, Callable(self, "_count_cleared_content_rooms"),
		Callable(self, "_room_cleared"), Callable(self, "_count_content_rooms"),
		_load_secret_branch_room_templates(branch_level_id),
		Callable(self, "_build_secret_branch_corridor"), visual_theme,
		Callable(self, "_create_secret_branch_extraction_beacon"), branch_level_id,
		Callable(self, "_on_secret_branch_room_entered"),
		Callable(self, "_set_secret_branch_status")
	)
	branch_node.room_ceiling_light_only = room_ceiling_light_only
	branch_node.build()
	_secret_branch = branch_node


## 子图撤离房的信标：**复用** `_create_extraction_beacon`，不新建撤离系统。
##
## `STANDARD` + 非锁定（设计 §6.1）。结算走现成的 `extraction_completed →
## _finish_run(true)`，与主撤离房完全一致（设计 §6.3）。
##
## 打 `secret_branch` 标记只有一个用处：`_on_extraction_started` 据此**跳过防线遭遇** ——
## 子图房间不进 `_room_by_id`，那份遭遇会按 `_current_room_id` 落到玩家已经离开的主图房间上，
## 表现成「人在子图读条，主图房里刷怪」。
func _create_secret_branch_extraction_beacon(room: DungeonRoom3D) -> void:
	var beacon := _create_extraction_beacon(room, "STANDARD", 30.0, false, Vector3.ZERO)
	if beacon == null:
		push_warning("[Dungeon3D] 子图撤离信标创建失败：%s" % str(room.room_id if room else "<null>"))
		return
	beacon.defense_encounter_enabled = false
	beacon.set_meta("secret_branch", true)


## 子图走廊：与主路**同一条实现**，但常驻启用（子图房间不进流送/开门边集合），
## 且按房间声明的 lane 平移中心线。
func _build_secret_branch_corridor(
	from_room: DungeonRoom3D, to_room: DungeonRoom3D, index: int, lateral_offset_m: float
) -> void:
	_build_corridor(from_room, to_room, index, true, lateral_offset_m)


# ============================================================================
# 子图战斗（业主 2026-10-18：基础 5 强化 + 2 普通，关卡可按房型增派守卫，不加掉落加成）
# ----------------------------------------------------------------------------
# 子图房间**不在** `_records` / `_room_by_id` / 流送图里（设计 §1：物理与拓扑都
# 刻意隔离）。所以这里既不调 `_on_room_entered`，也不调 `_mark_room_cleared`，
# 只借用两件**与本图无关**的东西：
#   · `_spawn_enemy_batch`：实例化、接信号、挂 `$ActiveEnemies`、写存活账；
#   · `_enemy_nodes_by_room` / `_alive_by_room`：击杀与掉落本来就在这张账上。
# ============================================================================


## 玩家踏进子图房间：切「当前房间」，首次进入时按编成刷怪。
##
## 为什么必须切 `_current_room_id`（漏了这条，怪会站着不动）：
##   · `MonsterAIManager._target_is_legal` 只允许「本房敌人」追玩家；
##   · `_spawn_enemy_batch` 用 `room.room_id == _current_room_id` 决定敌人是否激活；
##   · `_update_wave_hud` 也按它决定这一屏该显示谁的波次。
##
## 为什么不走 `_on_room_entered`：那条链要重算流送、换小地图、写存档检查点，
## 全部以「主图房间图」为前提。子图不在那张图里，塞进去会改坏主图的流送状态。
func _on_secret_branch_room_entered(room: DungeonRoom3D, with_encounter: bool) -> void:
	if room == null or not is_instance_valid(room):
		return
	_secret_branch_room_ids[room.room_id] = room
	_current_room_id = room.room_id
	room_label.text = "%s · 暗室" % room.room_id
	if room.get_meta("test_room_objective", "") == "channel_manager" and _ensure_channel_manager_encounter(room):
		room_label.text = "频道管理者 · 测试支线"
		status_label.text = "靠近频道管理者按 E 交谈；由返程门回到主路"
	_update_wave_hud(room.room_id)
	if not with_encounter or _spawned_rooms.has(room.room_id):
		return
	_spawned_rooms[room.room_id] = true
	_spawn_secret_branch_room_enemies(room)


## 子图沿用轮转基础组，按房型配置普通守卫及整队锚点。
##
## 基础组由 `MonsterInjector.build_secret_branch_encounter` 出，
## 实例化/掉落/击杀账全部复用 `_spawn_enemy_batch` —— 不给子图另开一套刷怪链，
## 否则「召唤、延迟出怪、掉落、清房判定」会出现两份实现并且迟早分叉。
##
## 与主路的四处差别（都是有意的）：
##   · 不消费命运卡给的「下一房加成」（不调 `_note_room_enemy_modifiers`）；
##   · 不吃「已清房数」难度曲线；
##   · 不产房间钥匙（子图的门不消耗钥匙，见 `SecretBranch3D` 的 `door_policies`）；
##   · 不加掉落加成（业主 2026-10-18：收益就走常规击杀掉落）。
func _spawn_secret_branch_room_enemies(room: DungeonRoom3D) -> int:
	if _monster_injector == null:
		return 0
	var floor_number := maxi(1, visual_theme.difficulty_rank)
	var floor_level := RoomData.FloorLevel.MEDIUM
	var configs := _monster_injector.build_secret_branch_encounter(
		floor_number, floor_level, run_seed ^ room.room_id.hash()
	)
	var layout: Dictionary = _monster_rules.get("secret_guards", {}).get(room.get_meta("secret_template", ""), {})
	var points: Array[Vector3] = []
	if not layout.is_empty():
		var anchors: Array = layout.get("anchors_m", [])
		for kind: String in layout.get("guards", []):
			var guard := _monster_injector.generate_explicit_enemy(kind, floor_number, floor_level)
			if guard.is_empty():
				configs.clear()
				break
			configs.append(guard)
		if not configs.is_empty() and configs.size() == anchors.size():
			points = room.secret_guard_positions(anchors, player.global_position)
		if points.size() != configs.size():
			configs.clear()
	if configs.is_empty():
		push_error("[Dungeon3D] 子图房间 %s 编成为空，本间保持空置" % room.room_id)
		room.cleared = true
		return 0
	# 一间只有一波：波次账写 1/1，HUD 显示「波次 1/1」而不是「波次 —」。
	_room_wave_queues[room.room_id] = []
	_room_wave_numbers[room.room_id] = 1
	_room_wave_totals[room.room_id] = 1
	_enemy_nodes_by_room[room.room_id] = []
	var spawned := _spawn_enemy_batch(room, configs, false, false, points, not points.is_empty())
	if spawned <= 0:
		push_error("[Dungeon3D] 子图房间 %s 刷怪失败，本间放行" % room.room_id)
		_room_wave_queues[room.room_id] = []
		_alive_by_room[room.room_id] = 0
		# 刷不出来也不能让玩家对着空房等：直接标清。
		room.cleared = true
		_update_wave_hud(room.room_id, "刷怪失败 · 已放行")
		return 0
	_update_wave_hud(room.room_id, "暗室清剿")
	room.set_meta("secret_guard_total", spawned)
	status_label.text = "暗室警戒 · %d 只强化怪 + %d 只普通怪" % [
		MonsterInjector.SECRET_BRANCH_STRONG_COUNT,
		spawned - MonsterInjector.SECRET_BRANCH_STRONG_COUNT,
	]
	return spawned


## 子图房间肃清（本间全部击杀）。
##
## **不走 `_mark_room_cleared`**：那条链会发房间钥匙、走奖励协调器结算、推进命运卡、
## 刷新撤离信标锁 —— 全是主图语义，用在子图上会凭空多出钥匙与结算。
func _on_secret_branch_room_cleared(room_id: String) -> void:
	var room := _secret_branch_room_ids.get(room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		return
	room.cleared = true
	if AudioManager != null:
		AudioManager.play_sfx("wave_clear", -3.0)
	var total := int(room.get_meta("secret_guard_total", MonsterInjector.SECRET_BRANCH_STRONG_COUNT + MonsterInjector.SECRET_BRANCH_NORMAL_COUNT))
	status_label.text = "暗室肃清 · 本间 %d 个敌对信号已清除" % total
	_update_wave_hud(room_id, "房间肃清")


## 子图状态栏文案（`SecretBranch3D` 打开房间门时上报）。缺省不写。
func _set_secret_branch_status(text: String) -> void:
	if not text.is_empty():
		status_label.text = text


## 供验收与诊断：子图逐间的编成/存活/清房状态。
## 存活数按 `_enemy_nodes_by_room` 里**还没死**的实体数算，与击杀账同一口径。
func secret_branch_encounter_snapshot() -> Array:
	var rows: Array = []
	for room_id in _secret_branch_room_ids:
		var room := _secret_branch_room_ids[room_id] as DungeonRoom3D
		var strong := 0
		var plain := 0
		var kinds: Array = []
		for value in _enemy_nodes_by_room.get(room_id, []):
			if not is_instance_valid(value) or not (value is Enemy3D):
				continue
			var enemy := value as Enemy3D
			if enemy.ai_state == "dead":
				continue
			var kind := str(enemy.enemy_kind)
			kinds.append(kind)
			if MonsterVariants.is_variant(kind):
				strong += 1
			else:
				plain += 1
		rows.append({
			"room_id": room_id,
			"strong_alive": strong,
			"plain_alive": plain,
			"kinds": kinds,
			"cleared": room.cleared if room != null and is_instance_valid(room) else false,
			"current": room_id == _current_room_id,
		})
	return rows


## 子图房型表：按当前关卡 id 读 L3 模板。取不到返回空字典（支线用内值尺寸兜底）。
##
## 关卡 id 从祖先节点取 —— `Dungeon3D` 自己不知道关卡身份，但远征/塔楼的
## 上层节点知道（`get_expedition_level_id` / `get_runtime_map_id`）。
func _load_secret_branch_room_templates(level_id: String = "") -> Dictionary:
	var resolved := level_id if not level_id.is_empty() else _resolve_branch_level_id()
	if resolved.is_empty():
		return {}
	return LEVEL_PLAN_LOADER.load_room_templates(resolved)


## 本关 id（支线用）。逐级向上问，先问远征关卡 id，再问运行时地图 id。
func _resolve_branch_level_id() -> String:
	var node: Node = self
	while node != null:
		if node.has_method("get_expedition_level_id"):
			var expedition_id := str(node.call("get_expedition_level_id"))
			if not expedition_id.is_empty():
				return expedition_id
		if node.has_method("get_runtime_map_id"):
			var map_id := str(node.call("get_runtime_map_id"))
			if not map_id.is_empty():
				return map_id
		node = node.get_parent()
	return ""


## 「已清内容房数」：板体血量与撤离门解锁条件都吃这个值（设计 §4.1 / §6.2）。
##
## 什么算「内容房」：玩家必须清掉才有进度的房间。
## 排除项的口径在 2026-10-18 修正过一次 —— 原来的排除表只有
## `START/EXTRACTION/ELEVATOR/FACILITY`，但**运行时的 room_type 是语义类型**
## （`COMBAT`/`SCAVENGE`/`STORAGE`/`EVENT`/`BOSS`/`STAIR_LOBBY`/`EXTRACTION`），
## 设计源里的 `COMMON_ROOM` 到这里已经不存在了。于是入口大厅（`STAIR_LOBBY`，
## 初始即 `cleared == true`）被当成内容房，造成两处偏差：
##   · 远征 01 内容房总数虚高到 12（实际 11）
##   · 已清数开局就是 1 ⇒ 所有木板白送 20 血、撤离门白送 1 点进度
## 加上 `STAIR_LOBBY` 与 `SAFE_ROOM` 之后远征 01：总数 11、开局 0、阈值 5。
const NON_CONTENT_ROOM_TYPES := [
	"START", "EXTRACTION", "ELEVATOR", "FACILITY", "STAIR_LOBBY", "SAFE_ROOM",
]


func _is_content_room(room: DungeonRoom3D) -> bool:
	if room == null or not is_instance_valid(room) or room.external_geometry:
		return false
	return not (str(room.room_type) in NON_CONTENT_ROOM_TYPES)


func _count_cleared_content_rooms() -> int:
	var count := 0
	for room in _rooms:
		if _is_content_room(room) and room.cleared:
			count += 1
	return count


## 内容房总数：撤离门阈值 `ceil(总内容房数 × 0.4)` 的分母（设计 §6.2）。
func _count_content_rooms() -> int:
	var count := 0
	for room in _rooms:
		if _is_content_room(room):
			count += 1
	return count


## 清房后刷新支线两道锁。只做「解锁」，不做「重新上锁」——
## 已经打开的门不该因为后续状态变化再关上。
func _refresh_secret_locks_after_clear() -> void:
	if _secret_branch == null or not is_instance_valid(_secret_branch):
		return
	_secret_branch.call("refresh_entry_locks", Callable(self, "_room_cleared"))
	_secret_branch.call("refresh_extraction_locks")


## 按 room_id 查某间房是否已清。入口板是否可破吃这个（设计 §5.2）。
## 查不到一律返回 false —— 位点对应不到房间时宁可锁着，也不要放玩家进一条
## 状态未知的支线。
func _room_cleared(room_id: String) -> bool:
	if room_id.is_empty():
		return false
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		return false
	return room.cleared


func _ensure_structural_shells_resident() -> void:
	# 必须在门轴/最终房间坐标提交后构建，避免用未冻结拓扑生成错误门洞。
	for room in _rooms:
		if room != null and is_instance_valid(room):
			room.ensure_shell_built()
			room.visible = true


## 子类可在全部结构壳体完成后，把一条边唯一的门实体绑定给另一端房间。
## 默认关卡仍各房自持门，本实现为空以保持旧行为。
func _bind_shared_edge_doors() -> void:
	pass


func _build_records() -> void:
	_records.clear()
	var path_length := int(gameplay_theme.get_layout_rule("path_length", 6))
	var sequence: Array = gameplay_theme.get_layout_rule("path_sequence", ["COMBAT", "SCAVENGE", "EVENT"])
	# 最大 ARENA 仍保留 6m 以上门外缓冲，避免房间扩大后互相穿插。
	var spacing := 62.0
	_records.append(_record("start", "START", "medium", Vector3.ZERO, ["east"], true, "", 0))
	for index in range(1, path_length + 1):
		var room_type := str(sequence[(index - 1) % sequence.size()])
		var size := _room_size_for(room_type, index)
		var doors: Array[String] = ["west", "east"]
		_records.append(_record("main_%02d" % index, room_type, size, Vector3(index * spacing, 0, 0), doors, true, "main_%02d" % (index - 1) if index > 1 else "start", index))
	var boss_index := path_length + 1
	_records.append(_record("boss", "BOSS", "arena", Vector3(boss_index * spacing, 0, 0), ["west", "east"], true, "main_%02d" % path_length, boss_index))
	_records.append(_record("extraction", "EXTRACTION", "medium", Vector3((boss_index + 1) * spacing, 0, 0), ["west"], true, "boss", boss_index + 1))

	var branch_types: Array[String] = gameplay_theme.required_branch_types.duplicate()
	var chance := float(gameplay_theme.get_layout_rule("branch_chance", 0.5))
	var optional_types := ["SCAVENGE", "STORAGE", "EVENT", "TRAP"]
	for optional in optional_types:
		if _rng.randf() <= chance * 0.42:
			branch_types.append(optional)
	var used_parents: Dictionary = {}
	for branch_index in range(branch_types.size()):
		var parent_index := 1 + ((branch_index * 2 + _rng.randi_range(0, maxi(1, path_length - 2))) % path_length)
		while used_parents.has(parent_index) and used_parents.size() < path_length:
			parent_index = 1 + parent_index % path_length
		used_parents[parent_index] = true
		var sign_z := -1.0 if branch_index % 2 == 0 else 1.0
		var parent_id := "main_%02d" % parent_index
		var parent_record: Dictionary = _find_record(parent_id)
		var parent_doors: Array = parent_record["doors"]
		parent_doors.append("north" if sign_z < 0.0 else "south")
		var branch_id := "branch_%02d" % (branch_index + 1)
		var branch_position := Vector3(parent_index * spacing, 0, sign_z * 50.0)
		var branch_doors: Array[String] = ["south" if sign_z < 0.0 else "north"]
		_records.append(_record(branch_id, branch_types[branch_index], _room_size_for(branch_types[branch_index], branch_index), branch_position, branch_doors, false, parent_id, boss_index + 2 + branch_index))

	var basement_created := false
	if _rng.randf() < float(gameplay_theme.get_layout_rule("basement_chance", 0.30)):
		basement_created = _try_add_vertical_branch("basement", "STAIRS_DOWN", -1, 2, path_length)
	if _rng.randf() < float(gameplay_theme.get_layout_rule("upper_chance", 0.20)):
		var access_type := "ELEVATOR" if visual_theme.difficulty_rank >= 3 else "STAIRS_UP"
		_try_add_vertical_branch("upper", access_type, 1, 1, path_length)
	# 深层主题至少展示一次原 2D 的垂直探索结构；普通主题仍完全遵循概率。
	if not basement_created and visual_theme.difficulty_rank >= 3:
		_try_add_vertical_branch("basement", "STAIRS_DOWN", -1, 2, path_length)


func _record(id: String, type_id: String, size: String, position: Vector3, doors: Array[String], main: bool, parent: String, index: int, vertical_level := 0) -> Dictionary:
	return {
		"id": id, "type": type_id, "size": size, "position": position,
		"doors": doors, "door_targets": {}, "main": main, "parent": parent,
		"index": index, "vertical_level": vertical_level,
		# 🔴 门端口归属必须**在这里**就初始化。`TowerDescent3D._register_edge_topology`
		#    会无条件执行 `(record["door_endpoint_owners"] as Dictionary)[dir] = ...`；
		#    若某条 record 缺这个键，`record[...]` 返回 null、`as Dictionary` 仍是 null，
		#    对 null 索引赋值即抛
		#    `Invalid access to property or key 'door_endpoint_owners' on a base object of type 'Dictionary'`。
		#    之前只有 `_append_plan_room_record` 补过它，经 `_append_tower_record`
		#    创建的 record（塔楼壳体、楼梯端点等）一直缺键 —— 撤离返航重建初始环时就会踩到。
		"door_endpoint_owners": {},
	}


func _try_add_vertical_branch(prefix: String, access_type: String, target_level: int, room_count: int, path_length: int) -> bool:
	var parent_indices: Array[int] = []
	for index in range(2, maxi(3, path_length)):
		parent_indices.append(index)
	for shuffle_index in range(parent_indices.size() - 1, 0, -1):
		var swap_index := _rng.randi_range(0, shuffle_index)
		var held := parent_indices[shuffle_index]
		parent_indices[shuffle_index] = parent_indices[swap_index]
		parent_indices[swap_index] = held
	for parent_index in parent_indices:
		var parent_id := "main_%02d" % parent_index
		var parent_record := _find_record(parent_id)
		if parent_record.is_empty():
			continue
		var parent_doors := parent_record["doors"] as Array
		var outward := "south" if "south" not in parent_doors else "north" if "north" not in parent_doors else ""
		if outward.is_empty():
			continue
		parent_doors.append(outward)
		var sign_z := 1.0 if outward == "south" else -1.0
		var parent_position := parent_record["position"] as Vector3
		var access_id := "%s_access" % prefix
		var access_position := parent_position + Vector3(0, 0, sign_z * 52.0)
		var back := "north" if outward == "south" else "south"
		_records.append(_record(
			access_id, access_type, "small", access_position, [back, outward], false,
			parent_id, _records.size(), 0
		))
		var previous_id := access_id
		for room_index in range(maxi(1, room_count)):
			var room_id := "%s_%02d" % [prefix, room_index + 1]
			var type_id := "BASEMENT" if target_level < 0 and room_index == 0 else _choose_vertical_room_type()
			var room_position := Vector3(
				parent_position.x + (54.0 * room_index), target_level * 7.5,
				parent_position.z + sign_z * 104.0
			)
			var room_doors: Array[String] = []
			room_doors.append(back if room_index == 0 else "west")
			if room_index < room_count - 1:
				room_doors.append("east")
			_records.append(_record(
				room_id, type_id, _room_size_for(type_id, room_index + 2), room_position,
				room_doors, false, previous_id, _records.size(), target_level
			))
			previous_id = room_id
		return true
	return false


func _choose_vertical_room_type() -> String:
	var weights := gameplay_theme.get_layout_rule("vertical_room_weights", {}) as Dictionary
	if weights.is_empty():
		return ["SCAVENGE", "COMBAT", "ELITE", "STORAGE", "EVENT"][_rng.randi_range(0, 4)]
	var total := 0.0
	for value in weights.values():
		total += maxf(0.0, float(value))
	var roll := _rng.randf() * maxf(0.001, total)
	for key in weights.keys():
		roll -= maxf(0.0, float(weights[key]))
		if roll <= 0.0:
			return str(key)
	return "SCAVENGE"


func _build_topology() -> void:
	_room_neighbors.clear()
	_open_edges.clear()
	for record in _records:
		_room_neighbors[str(record["id"])] = []
	for record in _records:
		var child_id := str(record["id"])
		var parent_id := str(record.get("parent", ""))
		if parent_id.is_empty():
			continue
		(_room_neighbors[parent_id] as Array).append(child_id)
		(_room_neighbors[child_id] as Array).append(parent_id)
		_open_edges[_edge_key(parent_id, child_id)] = false
		var child_pos := record["position"] as Vector3
		var parent_record := _find_record(parent_id)
		var parent_pos := parent_record["position"] as Vector3
		var parent_direction := _direction_between(parent_pos, child_pos)
		var child_direction := _opposite_direction(parent_direction)
		(parent_record["door_targets"] as Dictionary)[parent_direction] = child_id
		(record["door_targets"] as Dictionary)[child_direction] = parent_id
	_room_graph_runtime.configure(_records, _room_neighbors, _open_edges)


func _edge_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


func _door_policy_for_edge(_from_room_id: String, _target_room_id: String) -> Dictionary:
	return {
		"requires_clear": true,
		"requires_key": false,
		"triggers_fate": true,
	}


func _door_policies_for_record(record: Dictionary) -> Dictionary:
	var policies := {}
	var room_id := str(record.get("id", ""))
	var targets := record.get("door_targets", {}) as Dictionary
	# 和平区（区块00 等）：门**只做普通开关** —— 不看清房进度、不要钥匙、不弹命运卡。
	# 覆盖放在这里而不是 `_door_policy_for_edge` 的逐边白名单里：区域内加门/改拓扑
	# 都不需要再动一次策略表，区域的全部门天然同策。
	if bool(record.get("authored_layout_peaceful", false)):
		for direction in targets.keys():
			policies[str(direction)] = {
				"requires_clear": false,
				"requires_key": false,
				"triggers_fate": false,
			}
		return policies
	for direction in targets.keys():
		policies[str(direction)] = _door_policy_for_edge(
			room_id,
			str(targets[direction])
		)
	return policies


func _direction_between(from: Vector3, to: Vector3) -> String:
	var delta := to - from
	if absf(delta.x) >= absf(delta.z):
		return "east" if delta.x >= 0.0 else "west"
	return "south" if delta.z >= 0.0 else "north"


func _opposite_direction(direction: String) -> String:
	return {"north": "south", "south": "north", "west": "east", "east": "west"}.get(direction, "east")


func _find_record(id: String) -> Dictionary:
	for record in _records:
		if record["id"] == id:
			return record
	return {}


func _room_size_for(type_id: String, index: int) -> String:
	if type_id == "BOSS":
		return "arena"
	if type_id in ["ELITE", "BASEMENT"]:
		return "large"
	if type_id in ["STORAGE", "TRAP", "STAIRS_DOWN", "STAIRS_UP", "ELEVATOR"]:
		return "small"
	if type_id in ["MERCHANT", "UPGRADE", "EVENT"]:
		return "small" if index % 2 == 0 else "medium"
	return ["small", "medium", "medium", "large"][index % 4]


func _build_corridor(
	from_room: DungeonRoom3D,
	to_room: DungeonRoom3D,
	index: int,
	persistent: bool = false,
	lateral_offset_m: float = 0.0
) -> void:
	var from := from_room.global_position
	var to := to_room.global_position
	var delta := to - from
	var horizontal := absf(delta.x) > absf(delta.z)
	var planar_delta := Vector3(delta.x, 0, delta.z)
	var direction := planar_delta.normalized()
	var from_dimensions := from_room.get_dimensions()
	var to_dimensions := to_room.get_dimensions()
	var from_half := from_dimensions.x * 0.5 if horizontal else from_dimensions.y * 0.5
	var to_half := to_dimensions.x * 0.5 if horizontal else to_dimensions.y * 0.5
	var start := from + direction * (from_half - 0.18)
	var end := to - direction * (to_half - 0.18)
	# 走廊中心线 = 两端门位（05.2 §3.5.2「两侧 lane 决定同一条走廊中心线」）。
	# 门位不在墙面中心时，走廊必须整体沿切向平移同样的距离，否则门在左侧、
	# 走道在中轴，玩家出门就撞墙。
	if not is_zero_approx(lateral_offset_m):
		var lateral_axis := Vector3(0, 0, 1) if horizontal else Vector3(1, 0, 0)
		start += lateral_axis * lateral_offset_m
		end += lateral_axis * lateral_offset_m
	var center := (start + end) * 0.5
	var length := maxf(0.6, start.distance_to(end))
	var body := StaticBody3D.new()
	body.name = "Corridor_%02d" % index
	body.position = center + Vector3(0, -0.12, 0)
	var is_vertical_connector := absf(end.y - start.y) > 0.01
	if horizontal and is_vertical_connector:
		var dx := end.x - start.x
		body.rotation.z = atan((end.y - start.y) / dx) if absf(dx) > 0.01 else 0.0
	elif not horizontal and is_vertical_connector:
		var dz := end.z - start.z
		body.rotation.x = -atan((end.y - start.y) / dz) if absf(dz) > 0.01 else 0.0
	body.set_meta("is_vertical_connector", is_vertical_connector)
	body.set_meta("from_room_id", from_room.room_id)
	body.set_meta("to_room_id", to_room.room_id)
	body.set_meta("height_delta", to.y - from.y)
	body.collision_layer = 1
	body.collision_mask = 0
	$GeneratedCorridors.add_child(body)
	var edge := _edge_key(from_room.room_id, to_room.room_id)
	if not persistent:
		_corridor_by_edge[edge] = body
	# `persistent` = 子图走廊：子图房间不进 `_open_edges` / `_spawned_rooms`，
	# 走流送判定的走廊会永远 visible=false 且碰撞被禁用 —— 玩家一脚踩空掉出关卡。
	body.visible = persistent
	body.process_mode = Node.PROCESS_MODE_INHERIT if persistent else Node.PROCESS_MODE_DISABLED
	var floor_size := Vector3(length, 0.26, 3.8) if horizontal else Vector3(3.8, 0.26, length)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = visual_theme.floor_color.lightened(0.055)
	floor_material.metallic = 0.08
	floor_material.roughness = 0.90
	_spawn_corridor_piece(body, "CorridorFloor_%02d" % index, CORRIDOR_FLOOR_PREFAB, floor_size, Vector3.ZERO, floor_material, not persistent)
	var wall_material := StandardMaterial3D.new()
	wall_material.albedo_color = visual_theme.wall_color.darkened(0.08)
	wall_material.metallic = 0.62
	wall_material.roughness = 0.58
	for side in [-1.0, 1.0]:
		var wall_size := Vector3(length, 2.25, 0.25) if horizontal else Vector3(0.25, 2.25, length)
		var wall_offset := Vector3(0, 1.25, side * 1.92) if horizontal else Vector3(side * 1.92, 1.25, 0)
		var side_index := 0 if side < 0.0 else 1
		_spawn_corridor_piece(body, "CorridorWall_%02d_%d" % [index, side_index], CORRIDOR_WALL_PREFAB, wall_size, wall_offset, wall_material, not persistent)
	if is_vertical_connector:
		# 封闭楼梯间顶部与墙共同阻挡视线；台阶只做可读表现，连续斜坡承担移动碰撞。
		var ceiling_size := Vector3(length, 0.22, 3.8) if horizontal else Vector3(3.8, 0.22, length)
		_spawn_corridor_piece(body, "StairwellCeiling_%02d" % index, CORRIDOR_CEILING_PREFAB, ceiling_size, Vector3(0, 2.38, 0), wall_material)
		var step_count := maxi(5, int(length / 0.85))
		for step_index in range(step_count):
			var ratio := (float(step_index) + 0.5) / float(step_count)
			var tread_size := Vector3(length / float(step_count) * 0.82, 0.07, 3.46) if horizontal else Vector3(3.46, 0.07, length / float(step_count) * 0.82)
			var tread_offset := Vector3(
				lerpf(-length * 0.5, length * 0.5, ratio) if horizontal else 0.0,
				0.075,
				0.0 if horizontal else lerpf(-length * 0.5, length * 0.5, ratio)
			)
			_spawn_corridor_piece(body, "StairTread_%02d_%02d" % [index, step_index], CORRIDOR_STAIR_TREAD_PREFAB, tread_size, tread_offset, wall_material, not persistent)


func _spawn_corridor_piece(parent: Node3D, node_name: String, prefab: PackedScene, scale_vec: Vector3, local_position: Vector3, material: StandardMaterial3D, collisions_disabled: bool = true) -> void:
	if prefab == null:
		push_error("Dungeon3D: missing corridor prefab for %s" % node_name)
		return
	var instance := prefab.instantiate() as Node3D
	if instance == null:
		return
	instance.name = node_name
	instance.position = local_position
	instance.scale = scale_vec
	_apply_corridor_material_override(instance, material)
	_set_corridor_collisions_disabled(instance, collisions_disabled)
	parent.add_child(instance)


func _apply_corridor_material_override(root: Node, material: StandardMaterial3D) -> void:
	if material == null:
		return
	if root is MeshInstance3D:
		(root as MeshInstance3D).material_override = material
	for child in root.get_children():
		_apply_corridor_material_override(child, material)


func _set_corridor_collisions_disabled(root: Node, disabled: bool) -> void:
	if root is CollisionShape3D:
		(root as CollisionShape3D).disabled = disabled
	for child in root.get_children():
		_set_corridor_collisions_disabled(child, disabled)


## v0.1 v2 房间布局规划阶段
## 遍历所有房与门，根据门 world pos 预存 “room_door_world_<dir>” meta。
## 拼墙阶段 (_build_corner_aware_wall_run) 读这个 meta 以门 world pos 作锥点拼门洞。
func _plan_room_layout() -> void:
	for room in _rooms:
		if room == null:
			continue
		var dimensions := room.get_dimensions()
		# 1. 为每扇门算 door_offset_along（距 0 最近的 5m 段中心点），写 meta
		for direction in room.doors:
			var horizontal := direction in ["north", "south"]
			var length := dimensions.x if horizontal else dimensions.y
			if length <= 0.0:
				continue
			var module_count := maxi(1, int(round(length / 5.0)))
			# 默认门位于沿墙中心：选距 0 最近的 5m 段。
			var best_module := -1
			var best_dist := 1e9
			for module_index in range(module_count):
				var segment_center := -length * 0.5 + 5.0 * (float(module_index) + 0.5)
				var d := absf(segment_center)
				if d < best_dist:
					best_dist = d
					best_module = module_index
			var door_offset_along := -length * 0.5 + 5.0 * (float(best_module) + 0.5)
			room.set_meta("tower_wall_door_offset_%s" % direction, door_offset_along)
		# 2. meta 写完后，门 world pos 重新算（读完刚写入的 meta）→ 存 room_door_world_<dir>
		for direction in room.doors:
			var door_world: Vector3 = _room_door_world_position(room, direction)
			room.set_meta("room_door_world_%s" % direction, door_world)


## 房间门 world 位置（基类实现，默认门位于房间中心偏门所在墙中点）。
## TowerDescent3D 会重写以支持楼梯特殊情况。

func _room_door_world_position(room: DungeonRoom3D, side: String) -> Vector3:
	var outward := {
		"north": Vector3(0, 0, -1),
		"south": Vector3(0, 0, 1),
		"west": Vector3(-1, 0, 0),
		"east": Vector3(1, 0, 0),
	}.get(side, Vector3(-1, 0, 0)) as Vector3
	var dimensions := room.get_dimensions()
	var half_extent := dimensions.y * 0.5 if side in ["north", "south"] else dimensions.x * 0.5
	var along_axis := Vector3(1, 0, 0) if side in ["north", "south"] else Vector3(0, 0, 1)
	# 默认门距 0：门位于沿墙中心位置 (0 + 0)
	var door_offset_along := 0.0
	return room.global_position + outward * half_extent + along_axis * door_offset_along


func _create_extraction() -> void:
	var room: DungeonRoom3D = _room_by_id.get("extraction") as DungeonRoom3D
	if room == null:
		return
	_extraction = _create_extraction_beacon(room, "BOSS_KILL", 30.0, true, Vector3.ZERO)
	_conditional_extractions["BOSS_KILL"] = _extraction
	var fixed_candidates: Array[String] = []
	for record in _records:
		var candidate_id := str(record.get("id", ""))
		var candidate_role := str(record.get("role", ""))
		# TowerDescent3D 把战斗房 id 写成 floor_NN_main_XX，
		# 早期手写关卡才是 main_XX；两种 id 格式都要兼容。
		if (candidate_id.begins_with("main_") or candidate_role == "main") and int(record.get("index", 0)) >= 2:
			fixed_candidates.append(candidate_id)
	# 1. facility（99 层基地）：玩家随时撤离的兑底点，locally 始终存在。
	var facility_room := _room_by_id.get("facility") as DungeonRoom3D
	if facility_room != null:
		_standard_extraction = _create_extraction_beacon(facility_room, "STANDARD", 30.0, false, Vector3(-4.2, 0.0, 3.2))
		_conditional_extractions["STANDARD"] = _standard_extraction
	# 2. 随机战斗房：随机放置一个额外的 STANDARD 撤离点。
	if not fixed_candidates.is_empty():
		var fixed_id := fixed_candidates[_rng.randi_range(0, fixed_candidates.size() - 1)]
		var fixed_room := _room_by_id.get(fixed_id) as DungeonRoom3D
		if fixed_room != null:
			var extra := _create_extraction_beacon(fixed_room, "STANDARD", 30.0, false, Vector3(-4.2, 0.0, 3.2))
			# 非塔楼行动区没有 facility：此时随机战斗房就是唯一 STANDARD，
			# 仍需写入标准键并保存主引用，不能只登记成 BONUS 后失去测试/交互入口。
			if _standard_extraction == null:
				_standard_extraction = extra
				_conditional_extractions["STANDARD"] = extra
			else:
				_conditional_extractions["STANDARD_BONUS"] = extra


func _create_extraction_beacon(room: DungeonRoom3D, type_id: String, countdown: float, locked: bool, local_position: Vector3) -> ExtractionBeacon3D:
	if room == null:
		return null
	var beacon := EXTRACTION_SCENE.instantiate() as ExtractionBeacon3D
	beacon.configure(visual_theme.accent_color, countdown * _extraction_time_multiplier, type_id)
	room.add_child(beacon)
	beacon.position = local_position
	beacon.set_locked(locked)
	beacon.extraction_started.connect(_on_extraction_started.bind(beacon))
	beacon.extraction_progress.connect(_on_extraction_progress.bind(beacon))
	beacon.extraction_cancelled.connect(_on_extraction_cancelled.bind(beacon))
	beacon.extraction_completed.connect(_on_extraction_completed.bind(beacon))
	return beacon


func _drop_flow_bark() -> void:
	if _flow_bark_text.is_empty():
		return
	var bark := _ensure_player_bark()
	if bark != null and bark.get_current_text() == _flow_bark_text:
		bark.hide_now()
	_flow_bark_text = ""


func _emit_flow_bark(room_id: String, on: String) -> void:
	if room_id != _current_room_id or not is_instance_valid(player) or player.input_locked or _completed:
		return
	for row: Dictionary in _flow_barks:
		var id := str(row.get("id", ""))
		var target := str(row.get("room_id", ""))
		if target == "entry":
			target = "start"
		if id.is_empty() or _flow_barks_fired.has(id) or target != room_id or str(row.get("on", "")) != on:
			continue
		_flow_barks_fired[id] = true
		if bool(row.get("first_run_only", false)) and not _flow_bark_first_run:
			continue
		var bark := _ensure_player_bark()
		if bark == null or bark.is_speaking():
			return
		_flow_bark_text = str(row.get("text", ""))
		bark.say_text(_flow_bark_text, float(row.get("duration_sec", 4.0)))
		return


var _last_room_entry_ref: WeakRef
var _last_room_entry_frame := -1


## 只合并连续的帧内重复通知；换房、重建节点、下一帧修复仍走完整入口。
func _is_duplicate_room_entry(room: DungeonRoom3D) -> bool:
	return (
		room != null
		and _current_room_id == room.room_id
		and _last_room_entry_frame == Engine.get_process_frames()
		and _last_room_entry_ref != null
		and _last_room_entry_ref.get_ref() == room
	)


func _on_room_trigger_entered(room: DungeonRoom3D) -> void:
	_on_room_entered(room)


func _on_room_entered(room: DungeonRoom3D) -> void:
	if room == null or _is_duplicate_room_entry(room):
		return
	_last_room_entry_ref = weakref(room)
	_last_room_entry_frame = Engine.get_process_frames()
	if _current_room_id != room.room_id:
		_drop_flow_bark()
	call_deferred("_emit_flow_bark", room.room_id, "enter")
	var first_visit := not _fate_visited_rooms.has(room.room_id)
	var prepared_before_entry := first_visit and bool(room.encounter.get("activate_on_entry", false)) and _spawned_rooms.has(room.room_id)
	var resume_prepared_details := room.get_stream_state() == DungeonRoom3D.STREAM_SHELL_READY and _room_requires_entry_activation(room)
	if first_visit:
		_fate_visited_rooms[room.room_id] = true
		player.on_fate_room_entered(room.room_id)
	_expire_temporary_room_keys(_fate_floor_key(room))
	var previous_runtime_room_id := _current_room_id
	if not _current_room_id.is_empty() and _current_room_id != room.room_id:
		var previous_room := _room_by_id.get(_current_room_id) as DungeonRoom3D
		if previous_room != null:
			previous_room.hide_door_prompts()
	if not previous_runtime_room_id.is_empty() and previous_runtime_room_id != room.room_id:
		_cancel_room_wave_intermission(previous_runtime_room_id)
		_capture_room_runtime_state(previous_runtime_room_id)
	_current_room_id = room.room_id
	_last_main_room_id = room.room_id
	_try_begin_character_run()
	# The area and the physical room tracker can report the same arrival on
	# different frames. Do not replace a real inbound port with this room's ID.
	if room.require_entry_reachable_spawn and not _uses_authored_box_direct(room) and (previous_runtime_room_id != room.room_id or not room.has_spawn_entry()):
		room.set_spawn_entry(player.global_position, previous_runtime_room_id)
	_observe_roaming_elite_room(room)
	call_deferred("_retry_pending_character_fate_pickups", room.room_id)
	# 叙事订阅者在进入信号中就会取演员，先同步提交入场编成。
	var staged_ambush := bool(room.encounter.get("staged_ambush", false))
	if staged_ambush:
		# 读档/流送休眠的演员也要在剧情监听者查询之前恢复。
		_update_room_streaming(room.room_id)
		if not _spawned_rooms.has(room.room_id):
			_spawned_rooms[room.room_id] = true
			_spawn_room_enemies(room)
	if room.external_geometry:
		room.visited = true
	room_entered.emit(room)
	if _runtime_persistence_active and BaseManager != null:
		BaseManager.queue_room_transition_checkpoint()
	minimap.set_current_room(room.room_id)
	_update_room_streaming(room.room_id)
	# Preparing an encounter must not consume the first actual combat-entry talent window.
	if prepared_before_entry and not room.cleared and _has_room_clear_actor(room.room_id) and not _character_run_id.is_empty():
		player.begin_character_combat_entry()
	# 宝箱"出现"特效的触发点（业主 2026-11-09）。放在流送之后：
	# `_update_room_streaming` 把本房置 ACTIVE 后 detail 才建、箱子才在册。
	# 重进已探索房间也走这里，房间侧的旗标与 `is_opened()` 会挡掉重播。
	room.ensure_detail_built()
	room.play_chest_appear_effects()
	if resume_prepared_details:
		_resume_pending_chest_grants(room)
	# 2026-12-02：普通箱在**进房**这一刻结算（三处点位掷一次），不再等清怪。
	# 必须在 `ensure_detail_built()` 之后 —— 运行期箱要挂进 detail 树才跟流送一起走。
	_ensure_room_spot_chest(room)
	# 已清房重进 / 读档恢复时补一次清房命运卡报价；`_fate_pickup_claimed` 挡住重复弹。
	# 2026-12-02：补调改成**排队 1 秒**，不再直接开窗 —— 直接开窗的表现是
	# 「一推门/一读档就弹出全屏购买页」，与业主说的「开门那一下判定过关」同观感。
	call_deferred("_resume_room_clear_fate_offer", room)
	room_label.text = "%s · %s/%s" % [room.room_id, room.room_type, room.size_class.to_upper()]
	_update_wave_hud(room.room_id)
	if _spawned_rooms.has(room.room_id):
		_ensure_room_spot_chest(room)
		if is_room_boss_defeated(room.room_id):
			_ensure_boss_chest_drop(room.room_id)
		# 房间钥匙已退役；清房只结算保留的奖励。
		_repair_room_progress(room)
		if not (get_pending_wave_token(room.room_id) >= 0):
			status_label.text = _return_room_status(room)
		return
	_spawned_rooms[room.room_id] = true
	if _room_grants_starter_supply(room):
		call_deferred("_spawn_starter_weapon_pickup", room)
	if room.room_type in HOSTILE_ROOM_TYPES or bool(room.encounter.get("staged_ambush", false)):
		_spawn_room_enemies(room)
	elif room.room_type == "EVENT":
		room.cleared = false
		var event_ready := _ensure_event_room_objective(room)
		# 「事件 + 战斗」双职房（业主裁定 2026-09-26）：EVENT 房带**编排战斗**时，事件终端照常保留、
		# 同时出波。⚠️ 只有真有编排战斗才进刷怪入口 —— 否则无编成的 EVENT 房会掉进
		# `_spawn_room_enemies` 的公式兜底刷出随机怪（不是本意）。
		# 编排战斗的两种承载（触发盒 / 踩点触发式遭遇）都由 `_event_room_has_authored_combat` 认。
		if _event_room_has_authored_combat(room):
			_event_combat_rooms[room.room_id] = true
			_spawn_room_enemies(room)
			if event_ready and _event_requires_resolution_for_clear(room):
				status_label.text = "事件房：清除异常敌群，并按 E 使用紫色光柱"
			else:
				status_label.text = "事件房：清除异常敌群"
		elif event_ready:
			if _is_channel_manager_room(room):
				_ensure_channel_manager_encounter(room)
				status_label.text = "事件房：靠近频道管理者并按 E 交谈"
			else:
				status_label.text = "事件房：前往紫色光柱，按 E 使用异常信号终端"
	else:
		status_label.text = _room_status(room.room_type)
		_mark_room_cleared(room, room.room_type not in ["START", "EXTRACTION", "ELEVATOR"])


## 「事件 + 战斗」双职房判据：EVENT 房带了**编排战斗**才带战斗（业主裁定 2026-09-26）。
## 刻意与 `HOSTILE_ROOM_TYPES` 分开：EVENT 不在**公式刷怪**的入口门里，只有带编排战斗才有战斗，
## 免得塔楼 / 主题池里没有编排战斗的程序化事件房被顺带刷上随机怪。
## 判据只看设计源（`spawn_placements` / `encounter.trigger`），不看运行态 —— 进房首帧就要定。
##
## ⚠ 2026-10-16 扩展：编排战斗现在有两种承载 —— **触发盒**与**踩点触发式遭遇**。
## 旧判据只认盒子，而 `room_09`（本关唯一 EVENT 房）改踩点遭遇后 `spawn_placements` 清空 ⇒
## 判据返回 false ⇒ `_on_room_entered` 的 EVENT 分支**根本不调 `_spawn_room_enemies()`**，
## 该房于是被当成「纯事件房」：`_event_combat_rooms` 不登记 ⇒
## 事件终端一结算就走到 `_mark_room_cleared()`，**敌群还在场上就把去路门放行**。
## 所以判据必须与「编排战斗由谁承载」同步扩，不能只认其中一种。
func _event_requires_resolution_for_clear(room: DungeonRoom3D) -> bool:
	return bool(room.encounter.get("requires_event_resolution", true))


func _event_room_has_authored_combat(room: DungeonRoom3D) -> bool:
	if room == null or room.room_type != "EVENT":
		return false
	if _room_has_encounter_trigger(room):
		return true
	return not room.spawn_placements.is_empty()


## —— 踩点触发式遭遇（`encounter.trigger`，调用层扩展）——
##
## 与既有「触发盒」的关系：**盒子管出什么怪，这里管什么时候开始**，正是
## `触发器刷怪设计.md` §3.3「调用机制与盒子分开写」那条分层的直接落地。
## 现有调用机制只有一种（玩家进房即出）；本段加上第二种（走到房间内某点才出）。
##
## 三条硬约束，缺一都会表现成「说不清的怪现象」：
##   1. 进房时**不刷怪、且不判清房**（见 `_spawn_room_enemies` 的早退分支）——
##      否则去路门立刻解锁，玩家根本不会走到触发点。
##   2. 波与波之间场上会短暂清空 ⇒ `_resolve_room_enemy_departure` 必须认
##      `_room_encounter_active` 这道门，否则第一波清完就把房间判清、门放行。
##   3. 计时到点后不再开新波（由 Director 的 `_drop_unstarted_stages` 负责），
##      但**已出的怪仍要打完** —— 所以封门只在「房间真被肃清」时解除。
const CHANNEL_MANAGER_ENCOUNTER_SCRIPT := preload("res://assets/art/characters/npc/channel_manager/runtime/channel_manager_encounter.gd")
var _channel_manager_encounter: Node = null

const STRONG_RANDOM_FALLBACK: Array[String] = [
	"melee_chaser_strong", "fat_zombie03_strong", "ranged_caster_strong",
]


func _room_has_encounter_trigger(room: DungeonRoom3D) -> bool:
	if room == null:
		return false
	return not ENCOUNTER_TRIGGER_SPEC.is_empty(room.encounter.get("trigger", null))


## 触发区中心（带心 / 圆心 / 盒心）。**按房间局部坐标换算到世界**，不是把偏移当世界轴用 ——
## 远征01 的 room_04 / room_06 / room_10 被端口对接链旋转过 90°，布局里的
## `size_m` / `position_m` 是**示例版图**口径，与运行时局部轴不是同一套
## （实测：room_04 布局写 45×40，运行时是 40×45；布局写 `template_rotation_deg: 0`，
## 而运行时几何已经转过了）。
##
## ⚠ 多触发区时这里只返回**第一个**区的中心 —— 它只服务于「警报/HUD 朝哪边看」这类
## 表现用途，不参与判定。判定走 `_encounter_trigger_hit()` 逐区遍历。
func _room_encounter_trigger_center(room: DungeonRoom3D) -> Vector3:
	var triggers := ENCOUNTER_TRIGGER_SPEC.normalize(room.encounter.get("trigger", null))
	var trigger: Dictionary = triggers[0] if not triggers.is_empty() else {}
	if trigger.is_empty():
		return room.to_global(Vector3.ZERO)
	# 盒用绝对中心（`center_m`），circle/band 用相对房心的 `offset_m`。
	# 后者是为了兼容既有数据，别统一成一种 —— 已发布的 circle/band 配置不能改语义。
	var raw: Variant = trigger.get("center_m", [0.0, 0.0]) if str(trigger.get("shape", "circle")) == "box" \
		else trigger.get("offset_m", [0.0, 0.0])
	var offset := _placement_vec2(raw)
	return room.to_global(Vector3(offset.x, 0.0, offset.y))


## 兼容入口：任一触发区命中即为真。形状细节见 `_trigger_entry_contains()`。
func _room_encounter_trigger_contains(room: DungeonRoom3D, world_position: Vector3) -> bool:
	return bool(_encounter_trigger_hit(room, world_position).get("hit", false))


## 逐区遍历触发区，返回**第一个命中**的区域信息。
##
## 返回 `{hit, index, port_id, origin_port_id}`：
##   · `port_id` 只有 `door_entries` 才有（命中那扇门）；
##   · `origin_port_id` 是该区声明的入口门覆盖（box 用于算反半区）。
## `_room_encounter_trigger_contains` 与触发入口都从这里取，避免两处各判一遍 ——
## 分了岔就会出现「HUD 说踩到了、实际没起遭遇」这类只在多区房间出现的错位。
func _encounter_trigger_hit(room: DungeonRoom3D, world_position: Vector3) -> Dictionary:
	if room == null:
		return {"hit": false, "index": -1, "port_id": "", "origin_port_id": ""}
	var triggers := ENCOUNTER_TRIGGER_SPEC.normalize(room.encounter.get("trigger", null))
	for index in triggers.size():
		var entry: Dictionary = triggers[index]
		if not _trigger_entry_contains(room, entry, world_position):
			continue
		var port_id := ""
		if str(entry.get("shape", "circle")) == "door_entries":
			port_id = str(room.match_door_entry_trigger(entry, world_position).get("port_id", ""))
		return {
			"hit": true,
			"index": index,
			"port_id": port_id,
			"origin_port_id": ENCOUNTER_TRIGGER_SPEC.origin_port_id(entry),
		}
	return {"hit": false, "index": -1, "port_id": "", "origin_port_id": ""}


## 单个触发区的命中判定（形状规则**唯一实现**）。
##
## 为什么要有带：圆的半径再大也**绕得过去** —— 玩家贴着墙走就能从旁边溜过，
## 触发不了。带的作用是**不可绕过**：它沿 `axis` 铺满房间在该轴上的整个跨度，
## 只在另一根轴上有 `thickness_m` 的厚度；只要厚度轴与**入口门的法线同轴**，
## 从入口进来的任何一条连续路径都必须穿过它。
##
## 为什么还要有盒（2026-12-04 业主）：带子不可绕过，但只能是横贯整房的一条，
## 框不住「房间中部那一小块」。盒 = 任意中心 + 长宽，既不可绕过又能落在指定位置。
## 判据见设计 §3.3.8 / §3.3.9。
##
## 判定在**房间局部坐标**里做（`to_local`），因此房间被旋转过也照样正确 ——
## 而且「铺满整轴」按的是运行时 `get_dimensions()`，不是写死的数字：
## 房间被重新对接、尺寸变化时，带子自动跟着铺满，不会留下一条可钻的缝。
func _trigger_entry_contains(room: DungeonRoom3D, trigger: Dictionary, world_position: Vector3) -> bool:
	if trigger.is_empty():
		return false
	var shape := str(trigger.get("shape", "circle"))
	if shape == "door_entries":
		return bool(room.match_door_entry_trigger(trigger, world_position).get("hit", false))
	if shape == "box":
		# 盒心是绝对位置（房间局部米），**不再叠 `offset_m`** —— 两套中心并存会让
		# 「到底哪个生效」说不清；校验器把 offset_m 当报错键处理。
		var box_center := _placement_vec2(trigger.get("center_m", [0.0, 0.0]))
		var box_size := _placement_vec2(trigger.get("size_m", [1.0, 1.0]))
		var spot := room.to_local(world_position) - Vector3(box_center.x, 0.0, box_center.y)
		return absf(spot.x) <= box_size.x * 0.5 and absf(spot.z) <= box_size.y * 0.5
	var offset := _placement_vec2(trigger.get("offset_m", [0.0, 0.0]))
	var local := room.to_local(world_position) - Vector3(offset.x, 0.0, offset.y)
	local.y = 0.0
	if shape == "band":
		var thickness := maxf(0.1, float(trigger.get("thickness_m", 6.0)))
		var dimensions := room.get_dimensions()
		# 轴约定与 `DungeonRoom3D` 的门位表同一套：北 = -z、南 = +z、东 = +x、西 = -x。
		if str(trigger.get("axis", "z")) == "x":
			return absf(local.z) <= thickness * 0.5 and absf(local.x) <= dimensions.x * 0.5
		return absf(local.x) <= thickness * 0.5 and absf(local.z) <= dimensions.y * 0.5
	var radius := maxf(1.0, float(trigger.get("radius_m", 6.0)))
	return local.length() <= radius


## 遭遇倒计时 HUD：只读事件投影，不在 UI 中创建计时 Owner。
## 有 `preparation_*` 字段时展示准备期；缺少时逐字保持旧总倒计时行为。
func _tick_encounter_countdown_hud() -> void:
	if _hud_countdown_ring == null:
		return
	apply_encounter_hud_snapshot(get_encounter_hud_snapshot(_current_room_id))


## 装配/专项的窄入口；空快照、离房、终态、行动结束和玩家死亡均立即收掉表现。
func apply_encounter_hud_snapshot(snapshot: Dictionary) -> void:
	if _hud_countdown_ring == null:
		return
	var current := snapshot
	if (_completed or _current_room_id.is_empty()
		or str(snapshot.get("room_id", _current_room_id)) != _current_room_id
		or (is_instance_valid(player) and player.current_hp <= 0)):
		current = {}
	var reduced := bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	_hud_countdown_ring.set_reduce_motion(reduced)
	var alert := ENCOUNTER_COUNTDOWN_RING_SCRIPT.project_alert(current)
	# 数码倒计时上移至20%高度；固定槽位容纳小标题与七段数字，旧环位置不变。
	if bool(alert.modern):
		_anchor_control(_hud_countdown_ring, 0.5, 0.20, 0.5, 0.20, -270, -44, 270, 44)
	else:
		_anchor_control(_hud_countdown_ring, 0.0, 1.0, 0.0, 1.0, 220, -148, 328, -40)
	# 反馈由本次apply集中消费，避免旧信号回调重复蜂鸣，也不改装配或输入链。
	var old_feedback := Callable(self, "_on_encounter_countdown_pulse")
	if _hud_countdown_ring.presentation_pulse_requested.is_connected(old_feedback):
		_hud_countdown_ring.presentation_pulse_requested.disconnect(old_feedback)
	_hud_countdown_ring.consume_snapshot(current)
	var presentation := _hud_countdown_ring.get_snapshot()
	if bool(presentation.get("beep_requested", false)) and AudioManager != null:
		AudioManager.play_sfx("ui_error", -13.0, 0.82)
	if (bool(presentation.get("impact_requested", false)) and not reduced
		and is_instance_valid(player) and player.camera_feedback != null):
		player.camera_feedback.request_environment_impact(0.20, 0.12)
	if _hud_encounter_alert != null:
		_hud_encounter_alert.set_reduce_motion(reduced)
		_hud_encounter_alert.consume_snapshot(current)


## HUD 专用只读投影接口。Director 仍是事件状态 Owner；缺少准备期字段时不补造。
func get_encounter_hud_snapshot(room_id: String) -> Dictionary:
	if _encounter_event_director == null:
		return {}
	if room_id.is_empty():
		return {}
	# 准备期与 hud_countdown（战斗总时长）正交；显式投影优先，不从 at_sec 猜准备期。
	for row: Dictionary in _encounter_event_director.get_snapshot_rows():
		var config := row.get("config", {}) as Dictionary
		if (str(row.get("room_id", "")) == room_id and not bool(row.get("terminal", false))
			and (config.has("alert_style") or row.has("alert_phase")
				or (row.has("preparation_remaining_sec") and row.has("preparation_total_sec")))):
			return row
	return _encounter_event_director.get_room_countdown_snapshot(room_id)


func _on_encounter_countdown_pulse(_alert_port_id: String, preparation_active: bool) -> void:
	if not preparation_active:
		return
	if (not bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
		and is_instance_valid(player) and player.camera_feedback != null):
		player.camera_feedback.request_environment_impact(0.20, 0.12)
	if AudioManager != null:
		# 每事件秒至多一次，复用现有声音；减少动效仅禁位移/脉冲，不把声音也静音。
		AudioManager.play_sfx("ui_error", -13.0, 0.82)


## 逐帧轮询触发点。**刻意不用 Area3D**：与剧情位置触发同一取舍 ——
## 多一个常驻 Area3D 就是多一份节点预算与碰撞层维护，而这里只需要一次距离比较。
func _tick_room_encounter_triggers(_delta: float) -> void:
	if _completed or _current_room_id.is_empty() or player == null:
		return
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if not _room_has_encounter_trigger(room):
		return
	if _room_encounters_fired.has(room.room_id):
		return
	if not _room_encounter_trigger_contains(room, player.global_position):
		return
	# 命中哪一个区就在这里定：`door_entries` 只有命中那扇门才有 port，
	# `box` 则带上该区自己声明的 `origin_port_id`（多区房间各对应一个入口）。
	var hit := _encounter_trigger_hit(room, player.global_position)
	if not bool(hit.get("hit", false)):
		return
	_start_room_encounter(room, str(hit.get("port_id", "")), str(hit.get("origin_port_id", "")))


## 触发时「入口门 id」口径。三级优先，顺序不能换：
##   ① 命中的门（`door_entries`）；
##   ② 命中那个触发区自己声明的 `origin_port_id` —— 多触发区房间靠它区分方向，
##      例如 room_04 的 A 门侧区与 B 门侧区，反半区必须各自算；
##   ③ encounter 级 `spawn_origin_port_id`（单区房间的兜底）。
## 抽成独立函数是为了能被探针直接断言 —— 这段逻辑一旦被删/改，`opposite_entry`
## 会静默退化成「一只怪都不出」，表现是「踩了触发、封了门、计时在走、就是不打」。
func _encounter_entry_port_id(room: DungeonRoom3D, matched_port_id: String, trigger_origin_port_id := "") -> String:
	if not matched_port_id.is_empty():
		return matched_port_id
	if not trigger_origin_port_id.is_empty():
		return trigger_origin_port_id
	return str(room.encounter.get("spawn_origin_port_id", ""))


func _start_room_encounter(room: DungeonRoom3D, trigger_port_id: String = "", trigger_origin_port_id: String = "") -> Dictionary:
	if _room_encounters_fired.has(room.room_id):
		return {"ok": true, "already_fired": true, "instance_id": str(_room_encounter_active.get(room.room_id, ""))}
	# `door_entries` 触发区必须有「命中的门」才能定入口。多区时逐区看谁命中，
	# 而不是拿第一个区去 match —— 拿错了会直接判 `door_entry_not_hit` 拒开。
	var door_entries_hit := false
	var triggers := ENCOUNTER_TRIGGER_SPEC.normalize(room.encounter.get("trigger", null))
	for entry: Dictionary in triggers:
		if str(entry.get("shape", "circle")) == "door_entries":
			door_entries_hit = true
			break
	if door_entries_hit and trigger_port_id.is_empty() and trigger_origin_port_id.is_empty():
		var hit := _encounter_trigger_hit(room, player.global_position) if is_instance_valid(player) \
			else {"hit": false, "port_id": "", "origin_port_id": ""}
		if bool(hit.get("hit", false)):
			trigger_port_id = str(hit.get("port_id", ""))
			trigger_origin_port_id = str(hit.get("origin_port_id", ""))
		if trigger_port_id.is_empty() and trigger_origin_port_id.is_empty():
			return {"ok": false, "error": "door_entry_not_hit"}
	# 矩形盒（及其它不含门信息的形状）自己没有「命中的门」，但 `opposite_entry`
	# 的远端域仍然需要一个入口才能算出反半区 —— 用触发区或 encounter 显式声明的
	# `origin_port_id`。校验器强制 box + opposite_entry 必须写它，见设计 §3.3.8。
	# 不填时整条远端域为空、怪一只都不出，而这种失败**不报错**，所以宁可在这里补全。
	trigger_port_id = _encounter_entry_port_id(room, trigger_port_id, trigger_origin_port_id)
	# 房间一次性闸拥有两个入口；封门必须早于 Director 的启动信号和准备锁。
	_room_encounters_fired[room.room_id] = true
	var was_sealed := _sealed_rooms.has(room.room_id)
	if bool(room.encounter.get("seal_room", true)):
		set_room_seal(room.room_id, true, "encounter")
	var config := _build_room_encounter_config(room)
	config["trigger_port_id"] = trigger_port_id
	var started := start_encounter_event(config)
	if not bool(started.get("ok", false)):
		if not was_sealed:
			set_room_seal(room.room_id, false)
		push_warning("[Dungeon3D] 踩点遭遇启动失败（%s）：%s" % [room.room_id, str(started)])
		_queue_runtime_autosave("room_encounter_rejected")
		return started
	_room_encounter_active[room.room_id] = str(started.get("instance_id", ""))
	if _is_current_room(room.room_id):
		status_label.text = "接敌准备 · 警报即将响起"
	_drop_flow_bark()
	_emit_flow_bark(room.room_id, "encounter_start")
	_queue_runtime_autosave("room_encounter_started")
	return started


## 由房间的 `encounter` 编译成遭遇事件配置。
##
## 与撤离防守的差别只有两处，都是刻意的：
##   · `progress_mode: tick`（自己计时，不需要外部喂进度）；
##   · `stage_advance: clear`（一波清完才出下一波，而不是按撤离进度追加）。
func _build_room_encounter_config(room: DungeonRoom3D) -> Dictionary:
	var encounter := room.encounter
	var floor := maxi(1, visual_theme.difficulty_rank)
	var floor_level := clampi(
		int(float(_record_index(room.room_id)) / maxf(1.0, float(_records.size() - 1)) * 3.0), 0, 3
	)
	var start_delay := maxf(0.0, float(encounter.get("start_delay_sec", 1.0)))
	var stages: Array = []
	var raw_stages := encounter.get("stages", []) as Array
	for index in raw_stages.size():
		var raw_stage := raw_stages[index] as Dictionary
		var monsters := _resolve_encounter_stage_monsters(
			raw_stage, room, floor, floor_level
		)
		if monsters.is_empty():
			continue
		stages.append({
			# 第一波给「落门 → 出怪」的准备间隔；后续波的门槛由清算条件把关，
			# 时间阈值只写 0 表示「前一波刚清完即可立刻开始」。
			"at_sec": start_delay if stages.is_empty() else 0.0,
			"monsters": monsters,
		})
	var actions: Array = []
	if bool(encounter.get("light_on_finish", false)):
		actions.append({"type": "light", "room_id": room.room_id, "on": true})
	# `hunt_player`：让这一波的怪**主动围向玩家**（而不是站在暗处等玩家撞上来）。
	# 触发式遭遇是"把玩家关进房里打完"，等同竞技场 —— 若还按野外潜行那套
	# 「要有视锥 + 视线才追」，关灯房里会有一半怪站原地不动。
	# `hud_countdown`：右上角倒计时环。二者都只是开关，判据全在机制侧。
	var config := {
		"schema_version": 1,
		"event_id": "room_encounter:%s" % room.room_id,
		"room_id": room.room_id,
		"duration_sec": float(encounter.get("duration_sec", 60.0)),
		"completion": str(encounter.get("completion", "timer")),
		"progress_mode": "tick",
		# 从数据读，缺省 `clear`。**不能写死**：`stage_advance` 是被
		# `LevelPlanValidator` 逐值校验的正式键（只许 `time` / `clear`），
		# 硬编码会让 `"time"` 静默失效 —— 数据说"按时间叠加"、
		# 实际表现却是"清完才出下一波"，这类"配了没生效"最难查。
		"stage_advance": str(encounter.get("stage_advance", "clear")),
		"deadline_behavior": encounter.get("deadline_behavior", "fail_if_uncleared"),
		"repeat_last_stage": encounter.get("repeat_last_stage", false),
		"hunt_player": bool(encounter.get("hunt_player", false)),
		"hud_countdown": bool(encounter.get("hud_countdown", true)),
		"leave_policy": str(encounter.get("leave_policy", "pause")),
		"max_alive": int(encounter.get("max_alive", 2147483647)),
		"intermission_sec": float(encounter.get("intermission_sec", 0.0)),
		"min_player_distance_m": float(encounter.get("min_player_distance_m", 0.0)),
		"preparation_sec": float(encounter.get("preparation_sec", 0.0)),
		"freeze_player_sec": float(encounter.get("freeze_player_sec", 0.0)),
		"spawn_origin_port_id": str(encounter.get("spawn_origin_port_id", "")),
		"remote_spawn_policy": str(encounter.get("remote_spawn_policy", "")),
		"prereqs": {"player_alive": true, "run_active": true},
		"stages": stages,
		"on_completed": actions,
	}
	# 保留原始类型交给Director严格校验；缺席style不补造，避免旧事件自动启用新警报。
	for alert_key in ["alert_style", "alert_text", "alert_beep_interval_sec", "alert_pulse"]:
		if encounter.has(alert_key):
			config[alert_key] = encounter[alert_key]
	return config


## 把一波的声明解析成遭遇事件的 `monsters` 数组。
##
## 两种写法，同一房里**只许用其中一种**：
##   · `{"monsters": [{"type": "melee_chaser", "count": 8}, ...]}` —— 显式编成；
##   · `{"type": "strong_random", "count": 2}` —— 「随机的强化僵尸」，
##     触发时从 `MonsterVariants` 的变种池里抽，抽成几个具体 `*_strong` 条目。
##     解析放在这里而不是 Director 里：Director 的配置契约只认**具体怪种**，
##     留在那边会污染它的类型白名单。
func _resolve_encounter_stage_monsters(
	raw_stage: Dictionary, room: DungeonRoom3D, floor: int, floor_level: int
) -> Array:
	var monsters: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ room.room_id.hash() ^ 0x53545247
	var pool: Array[String] = []
	pool.assign(MonsterVariants.all_variant_ids())
	if pool.is_empty():
		pool.assign(STRONG_RANDOM_FALLBACK)
	for value in raw_stage.get("monsters", []) as Array:
		var entry := value as Dictionary
		var type_id := str(entry.get("type", ""))
		var count := maxi(0, int(entry.get("count", 0)))
		if count <= 0:
			continue
		if type_id != "strong_random":
			var resolved := {"type": type_id, "count": count}
			for key in ["min_player_distance_m", "content_id", "spawn_vfx_asset_id"]:
				if entry.has(key):
					resolved[key] = entry[key]
			monsters.append(resolved)
			continue
		# 抽成逐只的具体变种，再按怪种归并 —— Director 只认「具体怪种 + 数量」。
		var tally: Dictionary = {}
		for _unit in count:
			var picked: String = pool[rng.randi() % pool.size()]
			tally[picked] = int(tally.get(picked, 0)) + 1
		for picked_value in tally.keys():
			var resolved := {"type": str(picked_value), "count": int(tally[picked_value])}
			for key in ["min_player_distance_m", "content_id", "spawn_vfx_asset_id"]:
				if entry.has(key):
					resolved[key] = entry[key]
			monsters.append(resolved)
	return monsters


## 封住 / 解开一个房间：封住期间门保持关闭且不可交互。
##
## 为什么不能只 `set_door_open(false)`：门关上了玩家按 E 还能再开（来路的边已是
## 开启状态，`_try_open_room_door` 会直接回「通道已经开启」）。所以必须同时
## 掐掉交互候选与开门判定，见 `get_interaction_candidate` / `_try_open_room_door`。
##
## ⚠ **共享边的门扇不在本房手里**（2026-10-16 修）：一条边只由一端建门扇，另一端
## `_door_nodes` 里没有节点。旧实现只遍历本房 `door_targets` 并 `room.set_door_open(...)`：
## 入口方向拿不到节点时 `set_door_open` 里 `if door != null` 静默早退 —— 门根本没关，
## 玩家可以直接从进来那扇门走出去。所以本房没有节点时，必须**按目标房去对端关那扇**。
func set_room_seal(room_id: String, sealed: bool, reason: String = "") -> void:
	if room_id.is_empty():
		return
	if sealed:
		_sealed_rooms[room_id] = reason
	else:
		_sealed_rooms.erase(room_id)
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		return
	if not sealed:
		# 解封只恢复「可以开」，不替玩家把门推开 —— 门该由玩家自己按 E。
		return
	for direction_value in room.door_targets.keys():
		var direction := str(direction_value)
		var peer_id := str(room.door_targets[direction_value])
		var local_door := room.get_door_node(direction)
		var door := local_door
		if door == null:
			# 共享门可能由对端持有。
			var peer := _room_by_id.get(peer_id) as DungeonRoom3D
			if is_instance_valid(peer):
				door = peer.get_door_node_towards(room_id)
		if door == null:
			continue
		if door.get_opening_style() == RoomDoor3D.OPENING_STYLE_LOWER:
			_pending_room_door_open_edges.erase(_edge_key(room_id, peer_id))
		if local_door != null:
			room.set_door_open(direction, false)
		else:
			door.set_open(false)


## 房间肃清、解封之后的关卡级收尾。基类什么都不做。
##
## 存在的理由：flow 关卡（远征03）要在这一刻**自动把门推开**，
## 而 `_mark_room_cleared()` 是塔楼与远征共用的实现 —— 直接往里塞关卡分支
## 会让两个玩法的清房语义互相污染。钩子只给需要定制的关卡一个落点。
func _on_room_unsealed(_room: DungeonRoom3D) -> void:
	pass


func _room_is_sealed(room_id: String) -> bool:
	return _sealed_rooms.has(room_id)


func _is_current_room(room_id: String) -> bool:
	return room_id == _current_room_id


## 出怪入口。只做一件事：告诉 `MonsterInjector` 当前在给哪间房出怪，
## 让 `monster_rules.strong_variant.suppressed_rooms` 能按房间禁用强化升级。
## 本房所有波次的配置（盒子 / 设计源 / 公式 / 增援补差）都在 `_spawn_room_enemies_impl`
## 内同步生成完毕，所以出口处还原即可，不会漏掉后续波次。
func get_room_encounter_enemies(room_id: String) -> Array[Enemy3D]:
	var result: Array[Enemy3D] = []
	for value in _enemy_nodes_by_room.get(room_id, []):
		if is_instance_valid(value) and value is Enemy3D and not value.is_queued_for_deletion() and value.current_hp > 0:
			result.append(value)
	return result


## —— 关卡玩法装配用的通用能力（不携带任何关卡 ID）——

func is_room_edge_open(a: String, b: String) -> bool:
	return bool(_open_edges.get(_edge_key(a, b), false))


## 可见性流送链接只让邻房保持可见壳体/角色，不会把门视为已开，也不推进房间清场。
func register_gameplay_stream_link(a: String, b: String, group := "") -> void:
	if a.is_empty() or b.is_empty() or a == b:
		return
	var key := _edge_key(a, b)
	_gameplay_stream_links[key] = {"a": a, "b": b, "group": group}
	if not _current_room_id.is_empty():
		_update_room_streaming(_current_room_id)


## 玩法要求某个非当前房在整段玩法期间不被休眠回收时登记；它只保持 SHELL_READY。
func register_gameplay_keepalive_room(room_id: String, group: String) -> void:
	if room_id.is_empty() or group.is_empty():
		return
	if not _gameplay_keepalive.has(group):
		_gameplay_keepalive[group] = []
	if room_id not in (_gameplay_keepalive[group] as Array):
		(_gameplay_keepalive[group] as Array).append(room_id)
	if not _current_room_id.is_empty():
		_update_room_streaming(_current_room_id)


func _gameplay_keepalive_room_ids() -> Array:
	var ids: Array = []
	for group_ids in _gameplay_keepalive.values():
		for room_id in group_ids as Array:
			if room_id not in ids:
				ids.append(room_id)
	return ids


func clear_gameplay_stream_group(group: String) -> void:
	if group.is_empty():
		return
	for key in _gameplay_stream_links.keys():
		if str((_gameplay_stream_links[key] as Dictionary).get("group", "")) == group:
			_gameplay_stream_links.erase(key)
	_gameplay_keepalive.erase(group)
	if not _current_room_id.is_empty():
		_update_room_streaming(_current_room_id)


func set_enemy_gameplay_gate(enemy: Enemy3D, awake: Variant) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if awake == null:
		enemy.remove_meta("gameplay_awake")
	else:
		enemy.set_meta("gameplay_awake", "active" if bool(awake) else "held")
	_set_room_enemy_runtime(enemy, _room_by_id.get(enemy.room_id) as DungeonRoom3D, _current_room_id)


func get_gameplay_enemy_count(room_id: String, persistent_prefix := "") -> int:
	var count := 0
	for enemy in get_room_encounter_enemies(room_id):
		if persistent_prefix.is_empty() or enemy.get_persistent_id().begins_with(persistent_prefix):
			count += 1
	return count


## 关卡玩法的唯一批量入口：预校验所有落点后复用常规批次实例化。
## 只有整批实到才写幂等键；半批失败回滚，不留下隐藏的残兵。
func gameplay_spawn_batch(room_key: String, configs: Array[Dictionary], local_points: Array, spawn_key: String) -> int:
	if room_key.is_empty() or spawn_key.is_empty() or configs.is_empty() or configs.size() != local_points.size():
		return 0
	if _gameplay_spawned_keys.has(spawn_key):
		return configs.size()
	var room := _room_by_id.get(room_key) as DungeonRoom3D
	if room == null:
		return 0
	# 可见壳体先建好；DATA_ONLY 只补壳体，不把整房提前标为 ACTIVE。
	if not room.is_streamed():
		room.set_stream_state(DungeonRoom3D.STREAM_SHELL_READY)
	var requested: Array[Vector3] = []
	for point in local_points:
		if point is Vector2:
			requested.append(room.to_global(Vector3(point.x, 0.05, point.y)))
		elif point is Vector3:
			requested.append(room.to_global(point))
		else:
			return 0
	var occupied: Array[Vector3] = []
	for other in _enemy_nodes_by_room.get(room_key, []):
		if is_instance_valid(other) and other is Enemy3D and (other as Enemy3D).current_hp > 0:
			occupied.append((other as Enemy3D).global_position)
	var safe := room.resolve_narrative_floor_positions(requested, occupied, 10.0)
	if safe.size() != configs.size():
		return 0
	var prepared: Array[Dictionary] = []
	for index in configs.size():
		var config := configs[index].duplicate(true)
		config["enemy_type"] = str(config.get("enemy_type", config.get("kind", "melee_chaser")))
		if not config.has("persistent_id"):
			config["persistent_id"] = "%s:%d" % [spawn_key, index]
		config["counts_for_room_clear"] = bool(config.get("counts_for_room_clear", true))
		prepared.append(config)
	var before: Array = (_enemy_nodes_by_room.get(room_key, []) as Array).duplicate()
	var before_alive := int(_alive_by_room.get(room_key, 0))
	var spawned := _spawn_enemy_batch(room, prepared, true, false, safe)
	if spawned == configs.size():
		_gameplay_spawned_keys[spawn_key] = true
		return spawned
	for node in _enemy_nodes_by_room.get(room_key, []) as Array:
		if node not in before and is_instance_valid(node) and node is Enemy3D:
			_enemy_nodes_by_room[room_key].erase(node)
			(node as Node).queue_free()
	_enemy_nodes_by_room[room_key] = before
	_alive_by_room[room_key] = before_alive
	return 0


func gameplay_mark_boss_defeated(room_id: String) -> void:
	_mark_room_boss_defeated(room_id)


func gameplay_unseal_room(room_id: String) -> void:
	set_room_seal(room_id, false)


## 只有声明了剧情伏击的房间可以使用此入口。沿用 CRT 自己的开机状态机。
func wake_staged_ambush_crt(room_id: String) -> bool:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or not bool(room.encounter.get("staged_ambush", false)) or room_id != _current_room_id:
		return false
	for actor in get_room_encounter_enemies(room_id):
		if actor.enemy_kind != "crt_lasher":
			continue
		actor.set_runtime_active(true)
		if not bool(actor.enemy_data.get("narrative_stationary", false)):
			return not actor.is_concealed_in_world() or str((actor.export_runtime_state().get("crt_power", {}) as Dictionary).get("phase", "")) == "boot"
		actor.enemy_data.erase("narrative_stationary")
		if actor.request_crt_wake():
			_queue_runtime_autosave("staged_ambush_crt_wake")
			return true
		actor.enemy_data["narrative_stationary"] = true
		return false
	return false


## 剧情解除自己的表演门闩；敌人数据随现有敌人快照存档，不增加世界状态字段。
func set_room_staged_ambush_released(room_id: String, released: bool) -> bool:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or not bool(room.encounter.get("staged_ambush", false)) or not released:
		return false
	if room_id == _current_room_id:
		wake_staged_ambush_crt(room_id)
	room.set_meta("staged_ambush_released", true)
	for actor in get_room_encounter_enemies(room_id):
		actor.enemy_data.erase("narrative_stationary")
		if room_id == _current_room_id and is_instance_valid(player) and MonsterAIManager != null:
			MonsterAIManager.set_hunt_target(actor, player, 5000)
	_queue_runtime_autosave("staged_ambush_released")
	return true


func _spawn_room_enemies(room: DungeonRoom3D) -> bool:
	if room == null:
		return false
	if _monster_injector != null:
		_monster_injector.set_active_room_id(room.room_id)
	var result := _spawn_room_enemies_impl(room)
	if _monster_injector != null:
		_monster_injector.set_active_room_id("")
	return result


func _spawn_room_enemies_impl(room: DungeonRoom3D) -> bool:
	if room == null:
		return false
	if _has_budgeted_preplaced(room.room_id):
		return true
	if room.encounter.has("spawn_mode") or room.encounter.has("authored_box_direct"):
		var mode_errors := LevelPlanValidator._validate_encounter(
			{"encounter": room.encounter, "room_type": room.room_type}, room.room_id, room.spawn_placements.size())
		if not mode_errors.is_empty():
			_room_spawn_blocked[room.room_id] = true
			push_error("[Dungeon3D] 拒绝无效刷怪模式且不发奖励：%s" % mode_errors)
			return false
	# —— 踩点触发式遭遇（`encounter.trigger`）——
	# 本房不在进房时刷怪：玩家走到房间里那个触发点才开始。这里**刻意清空**波次账、
	# 但**绝不 `_mark_room_cleared`** —— 房间要保持「未肃清」，否则去路门会被当成
	# 已通、玩家可以直接走到下一房，触发也就没意义了。
	# 触发本身由 `_tick_room_encounter_triggers()` 逐帧轮询（零新增常驻节点）。
	if _room_has_encounter_trigger(room):
		if _room_encounters_fired.has(room.room_id):
			return true
		_alive_by_room[room.room_id] = 0
		_room_wave_queues[room.room_id] = []
		room.cleared = false
		_update_wave_hud(room.room_id)
		return true
	# 和平区（区块00 等叙事固定关卡）：本房**不刷怪**，开局即放行。
	#   · 房型保持 COMBAT 不变（HUD / 小地图 / 流送语义与塔楼其余楼层一致），
	#     只是没有敌人 —— 与「未指派首领的 BOSS 房」同口径：立刻清房，绝不留下锁门。
	#   · `cleared = true` 同时挡住 `_repair_hostile_room_progress` 的补刷路径
	#     （它头一行就是 `room.cleared` 早退），所以这里不需要在那边再加分支。
	#   · 不给钥匙奖励（spawn_key=false）：门策略已全放行，区域不产生战斗收益。
	#
	# ⚠ 2026-12-07 起多一个例外：**本房显式摆了刷怪盒**。主线开场要把「三只背对门的
	# 小僵尸 + 壁画下一台伪装电视」这种手摆敌人放进叙事固定关卡，那不是随机编成，
	# 也不该被"和平区"整条挡掉。判据只认 `spawn_placements` 非空 —— 没摆盒子的和平区
	# 房间（走廊、撤离房、商店）行为逐字不变。
	if room.authored_layout_peaceful and room.spawn_placements.is_empty():
		_alive_by_room[room.room_id] = 0
		_room_wave_queues[room.room_id] = []
		_mark_room_cleared(room, false)
		_set_spawn_status(room.room_id, "和平区 · 无敌对信号")
		return true
	var floor := maxi(1, visual_theme.difficulty_rank)
	var floor_level := clampi(int(float(_record_index(room.room_id)) / maxf(1.0, float(_records.size() - 1)) * 3.0), 0, 3)
	# —— 触发盒路径（`docs/v0.1/design/触发器刷怪设计.md` §4）——
	# 房间声明了 `spawn_placements` 就**只认盒子**：出什么怪、几只、几时出全部由盒子给，
	# 旧的三条路（enemy_spawn_plan / 房型分支 / 数量公式）一律不参与。
	# 「只认盒子」层（spawn_boxes_only）里没摆盒子 ⇒ **不刷怪**（业主裁定：没盒子就不刷）：
	# 房型保持敌对不变（门/小地图/HUD 语义一致），只是没有敌人，立刻清房，绝不留锁门。
	var box_waves := _spawn_box_waves(room, floor, floor_level)
	if _room_spawn_blocked.has(room.room_id):
		return false
	if not box_waves.is_empty():
		return _commit_room_waves(room, box_waves, room.encounter.get("spawn_mode", "") == "preplaced")
	if room.spawn_boxes_only:
		_alive_by_room[room.room_id] = 0
		_room_wave_queues[room.room_id] = []
		_mark_room_cleared(room, false)
		_set_spawn_status(room.room_id, "本区未布置触发盒 · 无敌对信号")
		return true
	# —— 设计源覆盖（房间级）——
	# 房间若声明了 enemy_spawn_plan，则波次数、每波数量、怪物组成全部以设计源为准：
	# desired 数量公式、COMBAT 波次表 [1,2,2,3]、主题权重池（enemy_pool）一律不参与。
	# 单只怪的数值仍由 MonsterInjector 出（主题倍率 + 楼层缩放照常生效）。
	var authored_waves := _authored_spawn_waves(room, floor, floor_level)
	if not authored_waves.is_empty():
		return _commit_room_waves(room, authored_waves)
	var enemy_configs: Array[Dictionary] = []
	match room.room_type:
		"BOSS":
			# Boss 身份由 BossContentCatalog 唯一解析（设计源 boss_content_id 优先，其次按层号）。
			# 取不到 → 本房不出 Boss，这是「没写 boss 就是没有 boss」的口径，属**合法空房**。
			var boss_configs := _monster_injector.generate_enemies({
				"type": "boss", "floor": floor, "floor_level": floor_level,
				"floor_number": _elite_floor_number(room),
				"boss_content_id": str(room.get_meta("boss_content_id", "")),
			})
			# 声明了 Boss 增援计划的房间同时声明唯一中心出生点；只改 Boss，不挪精英随从。
			if not room.boss_reinforcement_plan.is_empty():
				for boss_config in boss_configs:
					boss_config["spawn_position"] = room.boss_spawn_position_world()
			enemy_configs.assign(boss_configs)
			# 没有 Boss 就不配精英随从：否则「未指派首领房」会变成精英房，与本房声明不符。
			if not boss_configs.is_empty():
				enemy_configs.append_array(_monster_injector.generate_enemies({"type": "elite", "floor": floor, "floor_level": floor_level, "floor_number": _elite_floor_number(room), "encounter_id": _elite_encounter_id(room), "seed": run_seed}))
		"ELITE":
			enemy_configs.assign(_monster_injector.generate_enemies({"type": "elite", "floor": floor, "floor_level": floor_level, "floor_number": _elite_floor_number(room), "encounter_id": _elite_encounter_id(room), "seed": run_seed}))
		"TRAP":
			enemy_configs.assign(_monster_injector.generate_enemies({"type": "ambush", "count": 3 + floor / 2, "floor": floor, "floor_level": floor_level}))
		"BASEMENT":
			enemy_configs.assign(_monster_injector.generate_enemies({"type": "elite", "floor": floor, "floor_level": maxi(RoomData.FloorLevel.MEDIUM, floor_level), "floor_number": _elite_floor_number(room), "encounter_id": _elite_encounter_id(room), "seed": run_seed}))
			enemy_configs.append_array(_monster_injector.generate_enemies({"type": "random", "floor": floor, "floor_level": maxi(RoomData.FloorLevel.MEDIUM, floor_level)}))
		_:
			enemy_configs.assign(_monster_injector.generate_enemies({"type": "random", "floor": floor, "floor_level": floor_level}))
			var desired := 4 + floor * 2 + (2 if room.size_class == "large" else 4 if room.size_class == "arena" else 0)
			var attempts := 0
			while enemy_configs.size() < desired and attempts < ENEMY_FILL_ATTEMPT_LIMIT:
				attempts += 1
				var generated := _monster_injector.generate_enemies({
					"type": "random", "floor": floor, "floor_level": floor_level,
				})
				if generated.is_empty():
					continue
				enemy_configs.append_array(generated)
			# 主题怪物池损坏时也不能无限循环或留下未清空的锁房。
			while enemy_configs.size() < desired:
				var fallback := _monster_injector.generate_enemies({
					"type": "safe_fallback", "floor": floor, "floor_level": floor_level,
				})
				if fallback.is_empty():
					break
				enemy_configs.append(fallback[0])
	# 未正式投放的精英不会以通用外壳混入游戏。精英/地下室房在当前楼层
	# 没有可用内容时降级为普通战斗；Boss房则保持Boss单独出场。
	if enemy_configs.is_empty() and room.room_type in ["ELITE", "BASEMENT"]:
		enemy_configs.assign(_monster_injector.generate_enemies({
			"type": "random", "floor": floor, "floor_level": floor_level,
		}))
	# 设计源把 BOSS 房留空（未指派首领，且本层也没有按层指派的内容）是**合法空房**：
	# 不刷 Boss、不报错、直接放行 —— 这是「没写 boss 就是没有 boss」这一条口径的落地。
	# 必须早于下面的通用空房分支，否则会以「敌群生成失败」误报并刷屏 push_error。
	# 顺序要紧：塔楼的 _mark_room_cleared 会在 BOSS 房授予下行权限并改状态栏文案，
	# 故先清房、后写文案，免得留下「Boss 已击败」这种不实提示。
	if enemy_configs.is_empty() and room.room_type == "BOSS":
		_alive_by_room[room.room_id] = 0
		_room_wave_queues[room.room_id] = []
		_mark_room_cleared(room, true)
		_set_spawn_status(room.room_id, "首领房未指派首领 · 区域已放行")
		return true
	if enemy_configs.is_empty():
		push_error("Hostile room %s generated no enemies; unlocking room to prevent a soft lock" % room.room_id)
		_alive_by_room[room.room_id] = 0
		_room_wave_queues[room.room_id] = []
		_mark_room_cleared(room, true)
		_set_spawn_status(room.room_id, "敌群生成失败，房间已安全解锁")
		return false
	var wave_count := 1
	if room.room_type == "COMBAT":
		wave_count = [1, 2, 2, 3][floor_level]
	wave_count = clampi(wave_count, 1, maxi(1, enemy_configs.size()))
	var waves: Array = []
	var cursor := 0
	for wave_index in range(wave_count):
		var remaining := enemy_configs.size() - cursor
		var batch_size := int(ceil(float(remaining) / float(wave_count - wave_index)))
		var batch: Array[Dictionary] = []
		for _index in range(batch_size):
			batch.append(enemy_configs[cursor])
			cursor += 1
		waves.append(batch)
	return _commit_room_waves(room, waves)


## 只在真实敌群首次提交时消费下一房规则，和平房与预览不吞卡。
func _note_room_enemy_modifiers(room: DungeonRoom3D) -> void:
	if _room_enemy_hp_multipliers.has(room.room_id):
		return
	_room_enemy_hp_multipliers[room.room_id] = _next_room_enemy_hp_multiplier
	_room_enemy_damage_multipliers[room.room_id] = float(_room_enemy_damage_multipliers.get(room.room_id, 1.0)) * _next_room_enemy_damage_multiplier
	_room_currency_multipliers[room.room_id] = float(_room_currency_multipliers.get(room.room_id, 1.0)) * _next_room_currency_multiplier
	_next_room_enemy_hp_multiplier = 1.0
	_next_room_enemy_damage_multiplier = 1.0
	_next_room_currency_multiplier = 1.0
	_room_fate_clear_currency[room.room_id] = _next_room_clear_currency
	_next_room_clear_currency = 0
	var bounty := 0
	for rule in _fate_bounty_queues:
		if int(rule["rooms"]) > 0:
			bounty += int(rule["amount"])
			rule["rooms"] = int(rule["rooms"]) - 1
		elif int(rule["zero_rooms"]) > 0:
			_room_zero_currency[room.room_id] = true
			rule["zero_rooms"] = int(rule["zero_rooms"]) - 1
	_room_fate_bounties[room.room_id] = bounty
	_fate_bounty_queues = _fate_bounty_queues.filter(func(rule: Dictionary) -> bool: return int(rule["rooms"]) > 0 or int(rule["zero_rooms"]) > 0)


## 读房间设计源给出的刷怪计划并转成波次（每项一波）。
## 返回空数组 = 没有覆盖（回退全局公式），不是「零敌人」。
## 房型判据走 GameDesignConfig.is_spawn_plan_authorable_room 这一条唯一口径，不在本处复刻：
## BOSS 房一律不接管 —— 即便数据绕过了静态校验，也必须让 boss + elite 生成照常执行，
## 否则表现为「Boss 房没有 Boss」并可能锁死下楼门。
func _authored_spawn_waves(room: DungeonRoom3D, floor: int, floor_level: int) -> Array:
	if _monster_injector == null or room.enemy_spawn_plan.is_empty():
		return []
	if not GameDesignConfig.is_spawn_plan_authorable_room(room.room_type):
		return []
	return _monster_injector.build_waves_from_plan(
		room.enemy_spawn_plan,
		floor,
		floor_level,
		# 「半钉死」波次的抽取种子：run_seed + 房 id 派生 ⇒ 同一局同一房每次调用结果一致
		#（补刷兜底重调 `_spawn_room_enemies` 时不会换成另一份编成），不同局 / 不同房则不同。
		# 逐值固定写法不使用它，故老关卡（99F）行为逐字不变。
		run_seed + room.room_id.hash()
	)


## —— 触发盒波次（`docs/v0.1/design/触发器刷怪设计.md` §4）——
##
## 房间声明了 `spawn_placements` 就**只认盒子**：出什么怪（type）、几只（count）、
## 几时出（delay_sec）全部由盒子给；本房摆几个盒子、第几波调哪几个由 `encounter` 给。
##
## 返回空数组 = 本房没摆盒子 ⇒ 由调用方决定「不刷」还是「回退旧路径」。
## 盒子只负责出怪，**调用机制不在盒子里**（业主口径），故本函数只管把两层拼起来。
func _uses_authored_box_direct(room: DungeonRoom3D) -> bool:
	return room != null and room.encounter.get("authored_box_direct", false) == true \
		and room.encounter.get("spawn_mode", "") == "preplaced" \
		and not _room_has_encounter_trigger(room) and not room.encounter.has("duration_sec") \
		and room.room_type not in ["BOSS", "EXTRACTION"] \
		and not bool(room.encounter.get("narrative_resident", false)) \
		and not bool(room.encounter.get("staged_ambush", false))


## Evenly distribute a box's ordered units across rows, without consulting live geometry.
## Within each row the bin centers give a positive margin from the box edges.
func _authored_box_points(room: DungeonRoom3D, center: Vector2, size: Vector2, angle_deg: float, total: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var columns := ceili(sqrt(float(total)))
	var rows := ceili(float(total) / float(columns))
	var angle := deg_to_rad(angle_deg)
	for row in rows:
		var count := mini(columns, total - row * columns)
		for column in count:
			var offset := Vector2((float(column) + 0.5) / float(count) - 0.5,
				(float(row) + 0.5) / float(rows) - 0.5) * size
			var local := center + offset.rotated(angle)
			points.append(room.to_global(Vector3(local.x, 0.0, local.y)))
	return points


func _spawn_box_waves(room: DungeonRoom3D, floor: int, floor_level: int) -> Array:
	var placements := room.spawn_placements
	if placements.is_empty():
		return []
	if room.encounter.get("spawn_mode", "") == "preplaced":
		var errors := LevelPlanValidator._validate_encounter({"encounter": room.encounter, "room_type": room.room_type}, room.room_id, placements.size())
		if not errors.is_empty():
			_room_spawn_blocked[room.room_id] = true
			push_error("[Dungeon3D] 预置编译拒绝无效配置：%s" % errors)
			return []
	var stages := _resolve_encounter_stages(room.encounter, placements.size())
	if stages.is_empty():
		return []
	# 盒内数量区间（count.min/max）与「半钉死」编成同口径：本函数私有 rng，
	# 种子 = run_seed ^ 房 id 派生 ⇒ 同局同房每次调用恒定、不同局/不同房不同。
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ room.room_id.hash() ^ 0x424f5831
	# 距离受限/预置整房保留原预检。普通盒在首个实际需要选点的盒才采集，
	# 准备标记只活在这一次同步编排，不传给下一次正式出怪或延迟回调。
	var guarded_placement: bool = not _uses_authored_box_direct(room) and (
		room.encounter.get("spawn_mode", "") == "preplaced" or float(room.encounter.get("min_player_distance_m", 0.0)) > 0.0
	)
	if guarded_placement:
		room._prepare_safe_spawn_selection()
	var geometry_prepared := guarded_placement
	var waves: Array = []
	for stage_value in stages:
		var entries: Array[Dictionary] = []
		for instance_value in (stage_value as Array):
			var still_prepared := _collect_box_stage_entries(
				room, placements, int(instance_value), floor, floor_level, rng, entries, geometry_prepared
			)
			geometry_prepared = guarded_placement or still_prepared
		if entries.is_empty():
			continue
		# 每波至少一条**立刻**出怪：全员延迟时把第一条拉回 0。
		# 为什么必须要这条不变量：整波都是延迟 ⇒ 本批实到 0 只 ⇒ 落进既有空批分支
		# （push_error + 解锁房间），表现为「房间白送」，与作者意图完全相反。
		var has_immediate := false
		for entry in entries:
			if float(entry.get("spawn_delay_sec", 0.0)) <= 0.0:
				has_immediate = true
				break
		if not has_immediate:
			entries[0]["spawn_delay_sec"] = 0.0
		var batch: Array[Dictionary] = []
		batch.assign(entries)
		waves.append(batch)
	if waves.is_empty() and room.encounter.get("spawn_mode", "") == "preplaced":
		_room_spawn_blocked[room.room_id] = true
		push_error("[Dungeon3D] 预置整房编成为空，拒绝生成且不发奖励：%s" % room.room_id)
	return waves


## 将盒内编成追加进 entries；返回后一个普通盒是否还可复用本次同步几何。
func _collect_box_stage_entries(
	room: DungeonRoom3D,
	placements: Array,
	instance_index: int,
	floor: int,
	floor_level: int,
	rng: RandomNumberGenerator,
	entries: Array[Dictionary],
	geometry_prepared := false
) -> bool:
	var placement := _box_placement_at(placements, instance_index)
	if not placement.is_empty() and placement.has("anchor_node"):
		var anchor := room.find_child(str(placement["anchor_node"]), true, false) as Node3D
		if anchor == null:
			push_error("[Dungeon3D] 找不到刷怪盒的场景锚点：%s:%s" % [room.room_id, placement["anchor_node"]])
			placement = {}
		else:
			var local := room.to_local(anchor.global_position)
			placement["box_center"] += Vector2(local.x, local.z)
	if placement.is_empty():
		if room.encounter.get("spawn_mode", "") == "preplaced":
			_room_spawn_blocked[room.room_id] = true
			push_error("[Dungeon3D] 预置盒解析失败，整房拒绝且不发奖励：%s:%d" % [room.room_id, instance_index])
		return geometry_prepared
	var box := SpawnBoxCatalog.resolve_placement_box(placement)
	if box.is_empty():
		if room.encounter.get("spawn_mode", "") == "preplaced":
			_room_spawn_blocked[room.room_id] = true
		push_error(
			"[Dungeon3D] 房间 %s 的触发盒实例 %d（%s）解析失败，已跳过"
			% [room.room_id, instance_index, str(placement.get("box", ""))]
		)
		return geometry_prepared
	var spec: Array[Dictionary] = []
	var total := 0
	# 逐实例出怪总量增量（`spawn_placements[].count_bonus`，设计 §3.2）：
	# 只加在**首条非身份条目**上。为什么排除 `elite` / `boss`：那两条是**身份指派**
	# （内容），「加量」的语义是加普通杂兵；把它加到精英条目上会把「1 只精英」变成
	# 「N 只精英」，是阶跃式的难度跳变，不是业主口径的「多刷几只怪」。
	# 每条目仍各自抽 `count.min/max`，增量加在抽签结果上 ⇒ `box_wall_arc` 的 1~2 区间
	# 平移成 (1+N)~(2+N)，随机性保留。
	var bonus := int(placement.get("box_count_bonus", 0))
	var bonus_used := false
	# 逐实例出怪倍率（`spawn_placements[].count_multiplier`，设计 §3.2）：
	# 与 `count_bonus` 正交 —— 倍率管「每条目各自乘」，增量管「一次性平移总量」。
	# 业主 2026-09-29 口径「room1/room2 每个盒子里数量翻倍」= 倍率 2。
	# 为什么不能只靠 `count_bonus` 兑现翻倍：增量只加在**首条**条目上，
	# `box_room_spread`（近战×2 → 1s 爆×1）加 +3 会得到 5+1，不是 4+2 —— 翻不了。
	# 身份条目（elite/boss）同样**不参与**倍率：翻倍是加杂兵，不是加精英。
	var multiplier := maxi(1, int(placement.get("box_count_multiplier", 1)))
	for spawn_value in (box.get("spawns", []) as Array):
		var spawn := spawn_value as Dictionary
		var type_id := str(spawn.get("type", ""))
		var type_pool: Array = spawn.get("type_pool", []) as Array
		if type_id.is_empty() and not type_pool.is_empty():
			# Explicit author pool: deterministic per run/room/box RNG, never a global random pool.
			type_id = str(type_pool[rng.randi_range(0, type_pool.size() - 1)])
		var count := _roll_box_count(spawn, rng)
		if count > 0 and type_id != "elite" and type_id != "boss":
			# 先乘后加：`(抽签 × 倍率) + 增量`。顺序固定 ⇒ 同 seed 结果可复现。
			if multiplier > 1:
				count *= multiplier
			if bonus > 0 and not bonus_used:
				count += bonus
				bonus_used = true
		if count <= 0:
			continue
		spec.append({
			"type": type_id,
			"count": count,
			"delay_sec": 0.0 if room.encounter.get("spawn_mode", "") == "preplaced" else float(placement.get("box_delay", 0.0)) + float(spawn.get("delay_sec", 0.0)),
			"crt_start_powered": bool(spawn.get("crt_start_powered", false)),
		})
		total += count
	if total <= 0:
		return geometry_prepared
	# 一次性取满 total 个盒内落点，再按条目切分 —— 让「同盒内的怪」彼此拉开，
	# 而不是每条各自从最远点重新起算（那会让第二条压到第一条头上）。
	var available: Array[Vector3] = []
	var safe_candidates: Array[Vector3] = []
	var min_distance := float(room.encounter.get("min_player_distance_m", 0.0))
	var preplaced: bool = room.encounter.get("spawn_mode", "") == "preplaced"
	var direct := _uses_authored_box_direct(room)
	if direct:
		available = _authored_box_points(room, placement["box_center"], placement["box_size"], placement["box_rotation"], total)
	elif min_distance > 0.0 or preplaced:
		# 授权域只解析一次；重试仅在冻结盒域内重新选位置，不重掷敌群。
		var center: Vector2 = placement["box_center"]
		if not bool(room.encounter.get("exact_roster", false)):
			center = room.resolve_spawn_box_center_local(
				center, placement["box_size"], total,
				float(placement["box_rotation"]), float(box.get("min_spacing_m", 0.0)),
				int(box.get("wall_recess_tiles", SpawnBoxCatalog.DEFAULT_WALL_RECESS_TILES)), geometry_prepared
			)
		var angle := deg_to_rad(float(placement["box_rotation"]))
		for local_point in room._box_sample_points(center, (placement["box_size"] as Vector2) * 0.5, cos(angle), sin(angle), room._spawn_clearance()):
			safe_candidates.append(room.to_global(local_point))
		if safe_candidates.is_empty() and not (preplaced and room.require_entry_reachable_spawn):
			_room_spawn_blocked[room.room_id] = true
			push_error("[Dungeon3D] 授权盒没有合法候选，拒绝生成且不发奖励：%s:%d" % [room.room_id, instance_index])
			return geometry_prepared
		for index in total:
			available.append(safe_candidates[index % safe_candidates.size()] if not safe_candidates.is_empty() else room.to_global(Vector3(center.x, 0.0, center.y)))
	else:
		# 限距盒在实到时才定最终位置。只有普通盒需要现在散点并裁掉排不下的条目。
		var points := room.spawn_points_in_box(
			placement["box_center"], placement["box_size"], total,
			float(placement["box_rotation"]), float(box.get("min_spacing_m", 0.0)),
			int(box.get("wall_recess_tiles", SpawnBoxCatalog.DEFAULT_WALL_RECESS_TILES)), geometry_prepared
		)
		geometry_prepared = true
		for point in points:
			if point.is_finite():
				available.append(point)
	if available.is_empty():
		return geometry_prepared
	var cursor := 0
	for spec_value in spec:
		if cursor >= available.size():
			break
		var item := spec_value as Dictionary
		for _repeat in range(int(item["count"])):
			if cursor >= available.size():
				break
			var point := available[cursor]
			cursor += 1
			var type_id := str(item["type"])
			# 身份工厂可能预约精英并同步通知外部。下一普通盒不能跨过此边界复用。
			if type_id == "elite" or type_id == "boss":
				if direct:
					_room_spawn_blocked[room.room_id] = true
					push_error("[Dungeon3D] 手摆直刷盒不接受首领或精英身份：%s:%d" % [room.room_id, instance_index])
					return false
				geometry_prepared = false
			var config := _monster_injector.generate_explicit_enemy(type_id, floor, floor_level) \
				if bool(room.encounter.get("exact_roster", false)) else _make_box_enemy(type_id, floor, floor_level, room)
			if config.is_empty():
				if preplaced:
					_room_spawn_blocked[room.room_id] = true
					push_error("[Dungeon3D] 预置编成缺失，整房拒绝且不发奖励：%s:%d:%s" % [room.room_id, instance_index, item["type"]])
				continue
			# `spawn_position` 是落点直通键，`_spawn_enemy_batch` 会取用并在实例化前摘掉；
			# `spawn_delay_sec` 是延迟键，非 0 的条目会被摘进 `_pending_delayed_spawns`。
			config["spawn_position"] = point
			config["spawn_index"] = cursor - 1
			if placement.has("facing_deg"):
				config["authored_facing_deg"] = float(placement["facing_deg"])
			if bool(room.encounter.get("staged_ambush", false)):
				if not bool(room.get_meta("staged_ambush_released", false)):
					config["narrative_stationary"] = true
				elif type_id == "crt_lasher":
					config["crt_start_powered"] = true
			if bool(item.get("crt_start_powered", false)):
				config["crt_start_powered"] = true
			if not config.has("persistent_id"):
				config["persistent_id"] = "%s:box_%d:unit_%d" % [room.room_id, instance_index, cursor - 1]
			# Monitor encounter: center the boss only; retain the authored escort placements.
			#
			# 「居中」以**设计源声明的首领中心**为准（`boss_reinforcement_plan.boss_spawn_local_m`
			# → `boss_spawn_position_world()`），而不是房间几何中心：多标高房（Boss房02 深井）
			# 的几何中心落在楼梯与平台之间，按几何中心投放会把首领放进楼梯底下。
			# 未声明增援计划的房（历史 Boss 房）走原路径 ⇒ 行为逐字不变。
			if str(config.get("boss_content_id", "")) == "boss_monitor002":
				if room.boss_reinforcement_plan.is_empty():
					config["spawn_position"] = Vector3(
						room.global_position.x, point.y, room.global_position.z
					)
				else:
					var boss_center := room.boss_spawn_position_world()
					config["spawn_position"] = Vector3(boss_center.x, point.y, boss_center.z)
			config["spawn_delay_sec"] = float(item["delay_sec"])
			if direct:
				config["spawn_authored_box_direct"] = true
			else:
				if min_distance > 0.0 or preplaced:
					config["spawn_safe_candidates"] = safe_candidates.duplicate()
					config["spawn_min_player_distance_m"] = min_distance
				if preplaced:
					config["spawn_preplaced_box"] = instance_index
					config["spawn_box_min_spacing_m"] = float(box.get("min_spacing_m", 0.0))
			entries.append(config)
	return geometry_prepared


## 解析调用层：返回「每波 = 一组盒子实例下标」。空 = 本房没摆盒子（由调用方决定语义）。
## `encounter.stages` 缺省时全部实例并进一波（口径与设计 §3.3 一致）。
func _resolve_encounter_stages(encounter: Dictionary, placement_count: int) -> Array:
	if placement_count <= 0:
		return []
	var raw: Variant = encounter.get("stages", [])
	if raw is Array and not (raw as Array).is_empty():
		var stages: Array = []
		for stage_value in (raw as Array):
			if not (stage_value is Dictionary):
				continue
			var boxes: Array = []
			for index_value in ((stage_value as Dictionary).get("boxes", []) as Array):
				var index := int(index_value)
				# 越界下标在静态层已被拦；此处再兜一层是「绝不静默替换成别的实例」，
				# 直接丢弃并让该波少一个盒子 —— 表现是少出怪，不是出到别的盒子上去。
				if index >= 0 and index < placement_count:
					boxes.append(index)
			stages.append(boxes)
		return stages
	var all: Array = []
	for index in range(placement_count):
		all.append(index)
	return [all]


## 取一个盒子实例并预解析成运行时结构（盒心/尺寸/姿态/额外延迟）。
## 非法引用（box 空、未登记、文件坏）返回 {}，由调用方跳过 —— 不静默替换成别的盒子。
func _box_placement_at(placements: Array, index: int) -> Dictionary:
	if index < 0 or index >= placements.size():
		return {}
	var raw: Variant = placements[index]
	if not (raw is Dictionary):
		return {}
	var placement := (raw as Dictionary).duplicate(true)
	var box_id := str(placement.get("box", ""))
	if box_id.is_empty() or not SpawnBoxCatalog.has_id(box_id):
		return {}
	var box := SpawnBoxCatalog.resolve_placement_box(placement)
	if box.is_empty():
		return {}
	var size := box.get("size_m", Vector2.ZERO) as Vector2
	var raw_size: Variant = placement.get("size_m", null)
	if raw_size is Array and (raw_size as Array).size() >= 2:
		size = Vector2(float((raw_size as Array)[0]), float((raw_size as Array)[1]))
	placement["box"] = box_id
	placement["box_center"] = _placement_vec2(placement.get("center_m", []))
	placement["box_size"] = size
	placement["box_rotation"] = float(placement.get("rotation_deg", 0.0))
	placement["box_delay"] = float(placement.get("delay_sec", 0.0))
	# 逐实例出怪增量：数据键为 `count_bonus` / `count_multiplier`（设计 §3.2），
	# 运行时统一挂在 `box_*` 上供 `_collect_box_stage_entries` 取用 —— 一处归一，
	# 避免数据层与运行层各叫一个名字。缺省 0 / 1 = 维持盒子资产原始数量。
	placement["box_count_bonus"] = int(placement.get("count_bonus", 0))
	placement["box_count_multiplier"] = maxi(
		1, int(placement.get("count_multiplier", 1))
	)
	return placement


## 盒子数量区间抽签（含 `count` 写死为正整数的情况，此时 min == max）。
func _roll_box_count(spawn: Dictionary, rng: RandomNumberGenerator) -> int:
	var minimum := int(spawn.get("count_min", 0))
	var maximum := int(spawn.get("count_max", minimum))
	if maximum < minimum:
		maximum = minimum
	if maximum <= 0:
		return 0
	return rng.randi_range(minimum, maximum)


## 按**点名怪种**生成一只敌人。普通怪直取 `MonsterInjector.generate_box_enemy`，
## elite / boss 走各自装配端（身份指派），未知 type 返回 {}。
func _make_box_enemy(
	type_id: String,
	floor: int,
	floor_level: int,
	room: DungeonRoom3D,
	elite_encounter_id: String = ""
) -> Dictionary:
	if _monster_injector == null:
		return {}
	var encounter_id := elite_encounter_id if not elite_encounter_id.is_empty() else _elite_encounter_id(room)
	var previous_room_id: String = _monster_injector._active_room_id
	_monster_injector.set_active_room_id(room.room_id)
	var generated: Dictionary = _monster_injector.generate_box_enemy(type_id, floor, floor_level, {
		"floor": floor,
		"floor_level": floor_level,
		"floor_number": _elite_floor_number(room),
		"encounter_id": encounter_id,
		"seed": run_seed,
		"boss_content_id": str(room.get_meta("boss_content_id", "")),
	})
	_monster_injector.set_active_room_id(previous_room_id)
	return generated


func _placement_vec2(value: Variant) -> Vector2:
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float((value as Array)[0]), float((value as Array)[1]))
	return Vector2.ZERO


## —— 延迟出怪（盒子 `spawns[].delay_sec`）——
## 摘出来的怪记进 `_pending_delayed_spawns` 并挂一枚定时器；期间计入「待生成」，
## 本波不会被判清（见 `_pending_delayed_spawn_count` 并入 `_reserved_spawn_count`），
## 到点后回 `_spawn_enemy_batch` 实到。这样「延迟几秒再出怪」与既有
## 「全灭才推进」的波次语义相容，不需要另造一套调度。
func _queue_delayed_spawn(
	room: DungeonRoom3D, config: Dictionary, position: Vector3, delay_sec: float
) -> void:
	var payload := config.duplicate(true)
	payload.erase("spawn_delay_sec")
	_delayed_spawn_serial += 1
	var serial := _delayed_spawn_serial
	if not _pending_delayed_spawns.has(room.room_id):
		_pending_delayed_spawns[room.room_id] = []
	(_pending_delayed_spawns[room.room_id] as Array).append({
		"serial": serial,
		"config": payload,
		"position": position,
		"due_msec": Time.get_ticks_msec() + int(maxf(0.05, delay_sec) * 1000.0),
	})
	get_tree().create_timer(maxf(0.05, delay_sec), false).timeout.connect(
		_on_delayed_spawn_timeout.bind(room.room_id, serial)
	)


func _on_delayed_spawn_timeout(room_id: String, serial: int) -> void:
	var entries := _pending_delayed_spawns.get(room_id, []) as Array
	var found := -1
	for index in entries.size():
		if int((entries[index] as Dictionary).get("serial", -1)) == serial:
			found = index
			break
	# 找不到 = 本条已被撤销（房间换代/存档重载）。直接返回，不重试、不补发。
	if found < 0:
		return
	var entry := entries[found] as Dictionary
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if not _completed and _room_spawn_blocked.has(room_id) and (entry.get("config", {}) as Dictionary).has("spawn_safe_candidates"):
		return
	if not _completed and is_instance_valid(room) and not _room_spawn_blocked.has(room_id):
		var payload := entry.get("config", {}) as Dictionary
		if not room.is_streamed():
			get_tree().create_timer(0.25, false).timeout.connect(_on_delayed_spawn_timeout.bind(room_id, serial))
			return
		if payload.has("spawn_safe_candidates"):
			var selection := _select_box_spawn_position(room, payload)
			if not bool(selection.get("ok", false)):
				if not bool(selection.get("retryable", false)):
					_room_spawn_blocked[room_id] = true
					set_room_seal(room_id, false)
					push_error("[Dungeon3D] 冻结盒域失效，保留队列等待修复：%s" % room_id)
					return
				get_tree().create_timer(0.25, false).timeout.connect(_on_delayed_spawn_timeout.bind(room_id, serial))
				return
			entry["position"] = selection["position"]
	entries.remove_at(found)
	# 只认「确实还没到的」：房间不在了、或在途期间已被判无落点，就丢弃这一条。
	# 丢弃而不保留，是为了不让待生成计数永远悬着（那是软锁，不是延迟）。
	if (
		_completed
		or not is_instance_valid(room)
		or not room.is_streamed()
		or _room_spawn_blocked.has(room_id)
	):
		# The timer callback has already removed the entry. The reservation was
		# counted when queued, so release that count even when the room vanished
		# before the delayed spawn became eligible.
		if _counts_for_room_clear(entry.get("config", {}) as Dictionary):
			_alive_by_room[room_id] = maxi(0, int(_alive_by_room.get(room_id, 0)) - 1)
		if room_id == _current_room_id:
			_update_wave_hud(room_id)
		return
	var configs: Array[Dictionary] = []
	configs.append(entry.get("config", {}) as Dictionary)
	var positions: Array = [entry.get("position", Vector3.INF) as Vector3]
	# additive=true：**加**在本房存活账之上，不覆盖（首批已记账）。
	# count_reserved=true：本条在 `_queue_delayed_spawn` 那一刻就已经进了存活账
	# （见 `_spawn_enemy_batch` 尾部口径注释），到点实到时**不许再加**，
	# 否则每只延迟怪都会留下一个永远清不掉的幽灵计数。
	_spawn_enemy_batch(room, configs, true, true, positions)


func _pending_delayed_spawn_count(room_id: String) -> int:
	var count := 0
	for entry: Dictionary in _pending_delayed_spawns.get(room_id, []):
		if _counts_for_room_clear(entry.get("config", {}) as Dictionary):
			count += 1
	return count


## 落点解析优先级：**显式 positions 数组** > 配置内嵌 `spawn_position`（触发盒落点）
## > 房间级贪心 `spawn_point_for_index`。三者互斥地只走一条，绝不混算。
func _resolve_spawn_position(
	room: DungeonRoom3D, config: Dictionary, index: int, positions: Array, geometry_prepared := false
) -> Vector3:
	if bool(config.get("boss_reinforcement_spawned", false)) and config.has("spawn_landing_anchor"):
		var airborne := positions[index] as Vector3 if index < positions.size() else config.get("spawn_position", Vector3.INF) as Vector3
		return airborne if _boss_airdrop_geometry_valid(room, config, airborne) else Vector3.INF
	var bound_to_room := _uses_room_bound_spawn(config)
	if index < positions.size():
		var point := positions[index] as Vector3
		# 机械拟态沿用已通过宝箱落点校验的箱底；不能拿普通怪的更大净空去改落点。
		if bool(config.get("chest_mimic", false)) and str(config.get("enemy_type", "")) == "egt_mimic":
			return point
		return room.resolve_enemy_spawn_position(point, geometry_prepared) if bound_to_room else point
	var embedded: Variant = config.get("spawn_position", null)
	if embedded is Vector3:
		return room.resolve_enemy_spawn_position(embedded as Vector3, geometry_prepared) if bound_to_room else embedded as Vector3
	if not _counts_for_room_clear(config):
		var members := _enemy_nodes_by_room.get(room.room_id, []) as Array
		for candidate_index in range(members.size() + index, DungeonRoom3D.SPAWN_MAX_POINTS):
			var candidate := room.spawn_point_for_index(candidate_index)
			if not candidate.is_finite():
				return candidate
			var occupied := is_instance_valid(player) and candidate.distance_to(player.global_position) < 2.0
			for value in members:
				if is_instance_valid(value) and value is Enemy3D and candidate.distance_to(value.global_position) < 2.0:
					occupied = true
			if not occupied:
				return candidate
		return Vector3.INF
	return room.spawn_point_for_index(index)


func _uses_room_bound_spawn(config: Dictionary) -> bool:
	# 楼梯/天台剧情使用世界锚点，授权空间由剧情适配器拥有；它不是房间战斗落点。
	return not bool(config.get("narrative_spawned", false)) or str(config.get("narrative_placement", "")) == "room_floor"


func _configure_authored_enemy_entry(enemy: Enemy3D, room: DungeonRoom3D) -> void:
	var guide := room.encounter.get("spawn_entry_guide", []) as Array
	if guide.size() == 3:
		enemy.set_authored_entry_guide(Vector3(float(guide[0]), float(guide[1]), float(guide[2])))


func _repair_restored_enemy_room_position(enemy: Enemy3D, room: DungeonRoom3D, batch: Dictionary = {}) -> bool:
	if not _uses_room_bound_spawn(enemy.enemy_data):
		return false
	if room.contains_world_position(enemy.global_position) or room.is_in_authored_spawn_extension(enemy.global_position):
		return false
	# 调用者只在同一房间、同一轮回灌的同步校正中共享这个临时标记。
	if not batch.has(room):
		room._refresh_spawn_selection_geometry()
		batch[room] = true
	var repaired := room.resolve_enemy_spawn_position(enemy.global_position, true)
	if not repaired.is_finite():
		push_warning("[Dungeon3D] 无法修复越界怪物快照落点：%s" % enemy.get_persistent_id())
		return false
	if repaired.is_equal_approx(enemy.global_position):
		return false
	enemy.global_position = repaired
	enemy.velocity = Vector3.ZERO
	return true


## ==================== 编成外增援（远征） ====================
##
## 编成外增援只影响当前波，卡价与抽牌继续使用原关卡计划。
const SURPLUS_POLICY = preload("res://data/level_plans/expedition_surplus.tres")
var expedition_surplus_enabled := true


func _expedition_surplus_deficit(room: DungeonRoom3D, alive: int) -> int:
	if not expedition_surplus_enabled or room == null or not get_runtime_map_id().begins_with("expedition"):
		return 0
	return SURPLUS_POLICY.deficit(room.room_id, str(room.room_type), room.spawn_boxes_only, alive)


## 把差额补进**当前这一波**（additive=true，不新增波次）。
## 不新增波次 ⇒ 清房时机、波次 HUD、木板血量与撤离进度的时间轴全部不变。
## 返回实际补上的只数。
func _apply_expedition_surplus(room: DungeonRoom3D, alive: int) -> int:
	var deficit := _expedition_surplus_deficit(room, alive)
	if deficit <= 0:
		return 0
	# 随机流隔离：`MonsterInjector` 的 `_rng` / `_strong_rng` 是**全关卡共享的有状态流**，
	# 直接借用会让后续房间的编成跟着变，且同种子重开不再逐字复现。
	# 这里按 `run_seed + room_id` 派生一个确定状态生成增援，生成完原样还原 ⇒
	# 增援自身可复现（同房同种子必然同一批怪），且对其它房间零影响。
	var plain_rng: RandomNumberGenerator = _monster_injector.get("_rng")
	var strong_rng: RandomNumberGenerator = _monster_injector.get("_strong_rng")
	var saved_plain := 0
	var saved_strong := 0
	if plain_rng != null:
		saved_plain = plain_rng.state
		plain_rng.state = hash("%d|%s|fate_surplus" % [run_seed, room.room_id])
	if strong_rng != null:
		saved_strong = strong_rng.state
		strong_rng.state = hash("%d|%s|fate_surplus_strong" % [run_seed, room.room_id])
	var extra := _monster_injector.generate_enemies({
		"type": "ambush",
		"count": deficit,
		"floor": maxi(1, visual_theme.difficulty_rank if visual_theme != null else 1),
		"floor_level": 0,
	})
	if plain_rng != null:
		plain_rng.state = saved_plain
	if strong_rng != null:
		strong_rng.state = saved_strong
	if extra.is_empty():
		return 0
	if _spawn_enemy_batch(room, extra, true) < 0:
		return 0
	return extra.size()


## 把已分好的波次提交为本房的刷怪队列，并立刻刷出第一波。
## `waves` 每项是一波的敌人配置数组（公式路径与设计源路径共用此处）。
## 返回是否成功出怪；任一步失败都会把房间解锁，防软锁。
func _commit_room_waves(room: DungeonRoom3D, waves: Array, geometry_prepared := false) -> bool:
	if waves.is_empty():
		return false
	if not bool(room.encounter.get("exact_roster", false)) and not _room_enemy_hp_multipliers.has(room.room_id):
		var extra: Array[Dictionary] = []
		if _next_room_enemy_count > 0:
			extra.assign(_monster_injector.generate_enemies({
				"type": "ambush", "count": _next_room_enemy_count,
				"floor": maxi(1, visual_theme.difficulty_rank), "floor_level": 0,
			}))
		extra.append_array(_next_room_elite_configs)
		if not extra.is_empty():
			(waves[0] as Array).append_array(extra)
		_next_room_enemy_count = 0
		_next_room_elite_configs.clear()
		_note_room_enemy_modifiers(room)
	# —— 房间级「额外追加一只指定精英」（2026-11-03）——
	#
	# 落在这里而不是 `_spawn_room_enemies` 的房型分支里，是因为那个函数有**四条早退**：
	# 触发式遭遇、和平区、`spawn_placements` 盒子、`spawn_boxes_only` 空房。
	# 实测踩到：`room_01` 走的是盒子路径（`box_waves` 非空直接 return），
	# 追加逻辑放在房型分支后面 = 永远走不到，且不报错。
	# `_commit_room_waves` 是**唯一提交点**（盒子 / 授权编成 / 普通编成三条路都过它），
	# 在这里追加才对所有路径生效。
	#
	# 语义是**追加**：本房原有编成照旧，生成完再额外落一只点名的精英。
	# 与「把本房改成精英房」是两件事 —— 后者会替换整房编成。
	#
	# 只对普通战斗房生效：`ELITE` / `BASEMENT` 房上面已经出过精英，
	# `BOSS` 房自带精英随从，这三类再追加会出两只。判据是房型（能力），不是关卡 ID。
	if not room.elite_id.is_empty() \
			and room.room_type not in ["ELITE", "BASEMENT", "BOSS"] \
			and not room.has_meta("_extra_elite_appended"):
		# 防重：`_commit_room_waves` 对同一房若被调用两次（重试 / 补刷），
		# 不加这个标记就会出两只 —— 而「同 ID 全局单例」本该拦住第二只，
		# 拦住了又会让第二波少一只怪，两种结果都不对。
		room.set_meta("_extra_elite_appended", true)
		var extra_elite := _monster_injector.generate_enemies({
			"type": "elite",
			"floor": maxi(1, visual_theme.difficulty_rank),
			"floor_level": 0,
			"floor_number": _elite_floor_number(room),
			"encounter_id": _elite_encounter_id(room),
			"seed": run_seed,
			# 点名：绕过楼层窗口的三选一，直接指派这一只。
			"elite_id": room.elite_id,
		})
		if extra_elite.is_empty():
			# 点名的精英没生成出来（ID 写错 / 同局已被别处占用）必须留痕：
			# 静默跳过会让「设计源写了 elite_id，房里却没有这只怪」变成查不出的哑弹。
			push_warning(
				"Room %s declared elite_id '%s' but it produced no enemy (unknown id or already reserved)"
				% [room.room_id, room.elite_id]
			)
		else:
			(waves[0] as Array).append_array(extra_elite)
	if room.encounter.get("spawn_mode", "") == "preplaced":
		if waves.size() != 1:
			_room_spawn_blocked[room.room_id] = true
			push_error("[Dungeon3D] 预置房必须整房单次提交：%s" % room.room_id)
			return false
		var entire_room: Array[Dictionary] = []
		entire_room.assign(waves[0])
		if _can_budget_preplaced_wave(room, entire_room):
			if not _reserve_preplaced_wave(room, entire_room, geometry_prepared):
				return false
		else:
			var delivered := _spawn_enemy_batch(room, entire_room, false, false, [], geometry_prepared)
			if delivered != entire_room.size():
				return false
		_cancel_room_wave_intermission(room.room_id)
		_room_wave_queues[room.room_id] = []
		_room_wave_numbers[room.room_id] = 1
		_room_wave_totals[room.room_id] = 1
		_update_wave_hud(room.room_id)
		return true
	# Unique elites are independent actors, never room wave requirements.
	var independent: Array[Dictionary] = []
	var combat_waves: Array = []
	for wave: Array in waves:
		var combat: Array[Dictionary] = []
		for config: Dictionary in wave:
			if _counts_for_room_clear(config):
				combat.append(config)
			else:
				independent.append(config)
		if not combat.is_empty():
			combat_waves.append(combat)
	waves = combat_waves
	if waves.is_empty():
		if not independent.is_empty():
			_spawn_enemy_batch(room, independent, true)
		_room_wave_queues[room.room_id] = []
		_room_wave_totals[room.room_id] = 0
		_alive_by_room[room.room_id] = 0
		_mark_room_cleared(room, true)
		return true
	var wave_count := waves.size()
	var first_wave: Array[Dictionary] = waves.pop_front() as Array[Dictionary]
	_cancel_room_wave_intermission(room.room_id)
	_room_wave_queues[room.room_id] = waves
	_room_wave_numbers[room.room_id] = 1
	_room_wave_totals[room.room_id] = wave_count
	var spawned := _spawn_enemy_batch(room, first_wave, false)
	if not independent.is_empty():
		_spawn_enemy_batch(room, independent, true)
	if spawned < 0:
		waves.push_front(first_wave)
		_room_wave_numbers[room.room_id] = 0
		_alive_by_room[room.room_id] = 0
		_update_wave_hud(room.room_id)
		return false
	if spawned <= 0:
		push_error("Hostile room %s failed to instantiate its first wave; unlocking room" % room.room_id)
		_room_wave_queues[room.room_id] = []
		_mark_room_cleared(room, true)
		_set_spawn_status(room.room_id, "敌群载入失败，房间已安全解锁")
		return false
	# 编成外补齐：第一波先按设计源刷出来，再按「目标 − 现有存活账」补差额进同一波。
	# ① 不写回关卡计划 ⇒ 参考收益 / 冻结报价 / 抽牌规则一个字不变（卡价不动）；
	# ② 不新增波次 ⇒ 清房时机、波次 HUD、木板血量与撤离进度的时间轴全部不变。
	# 放在 `_spawn_enemy_batch` 之后而不是之前，是因为差额要按**真实存活账**算：
	# 盒子倍率、延迟在途预约都会影响实际只数，只有刷完才知道差多少。
	_apply_expedition_surplus(room, int(_alive_by_room.get(room.room_id, 0)))
	_set_spawn_status(room.room_id, "区域警戒：波次 1/%d · %d 个敌对信号" % [
		wave_count, int(_alive_by_room.get(room.room_id, spawned)),
	])
	_update_wave_hud(room.room_id)
	return true


func _elite_encounter_id(room: DungeonRoom3D) -> String:
	var run_id := "run:%d" % run_seed
	if player != null and _inventory != null and _insurance != null:
		run_id = RUN_PERSISTENCE_SERVICE._runtime_instance_id(_run_id, run_id)
	return "%s:%s:elite" % [run_id, room.room_id]


func _counts_for_room_clear(config: Dictionary) -> bool:
	return bool(config.get("counts_for_room_clear", true)) and not bool(config.get("is_elite", false))


func _combat_config_count(configs: Array) -> int:
	var count := 0
	for config: Dictionary in configs:
		if _counts_for_room_clear(config):
			count += 1
	return count


func _has_room_clear_actor(room_id: String) -> bool:
	for value in _enemy_nodes_by_room.get(room_id, []):
		if is_instance_valid(value) and value is Enemy3D and not value.is_queued_for_deletion() and value.ai_state != "dead" and _counts_for_room_clear(value.enemy_data):
			return true
	return false


func _ensure_roaming_elite() -> void:
	if not _roaming_elite.state.is_empty() and str(_roaming_elite.state.session_id).begins_with(_run_id + ":roaming:"):
		return
	_roaming_elite.state.clear()
	var rules := _monster_rules.get("roaming_elite", {}) as Dictionary
	if not bool(rules.get("enabled", false)):
		return
	var budget := 0
	for record: Dictionary in _records:
		if record.get("type", "") in rules.get("room_types", []) and not bool(record.get("authored_layout_peaceful", false)):
			budget += 1
	_roaming_elite.configure(rules, run_seed, _run_id, budget)
	if not _roaming_elite.state.is_empty():
		var archive_state := str(EliteRosterService.get_record(str(rules.elite_id)).get("state", ""))
		if archive_state == "Killed":
			_roaming_elite.state.status = "killed"
		elif archive_state == "Defeated":
			_roaming_elite.state.status = "defeated"


func _observe_roaming_elite_room(room: DungeonRoom3D) -> void:
	_ensure_roaming_elite()
	if _roaming_elite.state.is_empty():
		return
	if room.room_type in _roaming_elite.rules.get("room_types", []) and not room.authored_layout_peaceful:
		_roaming_elite.observe_room(room.room_id)
	call_deferred("_retry_roaming_elite")


func _schedule_roaming_retry() -> void:
	if _roaming_retry_scheduled or not is_inside_tree() or _completed:
		return
	_roaming_retry_scheduled = true
	get_tree().create_timer(0.8, false).timeout.connect(_retry_roaming_elite)


func _retry_roaming_elite() -> void:
	_roaming_retry_scheduled = false
	if _completed or _roaming_elite.state.is_empty():
		return
	if _roaming_elite.state.has("pending_outcome"):
		_commit_roaming_outcome()
		return
	if not _roaming_elite.pending_in(_current_room_id):
		return
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null or not room.is_streamed():
		_schedule_roaming_retry()
		return
	# The roaming actor must not advance the room's ordinary spawn RNG.
	var injector := MonsterInjector.new()
	injector.set_seed(run_seed ^ room.room_id.hash() ^ 0x41524d53)
	injector.set_theme_profile(gameplay_theme)
	injector.set_level_rules(_monster_rules)
	var prepared := EliteRosterService.prepare_roaming_record(
		str(_roaming_elite.state.elite_id), str(_roaming_elite.state.session_id), _elite_floor_number(room))
	if prepared.is_empty():
		_schedule_roaming_retry()
		return
	var config := injector.prepare_spawn_config(maxi(1, visual_theme.difficulty_rank), 0, prepared["snapshot"])
	config["roaming_elite_session_id"] = _roaming_elite.state.session_id
	config["roaming_appearance"] = int(_roaming_elite.state.appearances) + 1
	config["persistent_id"] = "%s:appearance:%d" % [_roaming_elite.state.session_id, config.roaming_appearance]
	var configs: Array[Dictionary] = [config]
	if _spawn_enemy_batch(room, configs, true, false, [], false, prepared) <= 0:
		_schedule_roaming_retry()


func commit_roaming_elite_escape(enemy: Enemy3D, context: Dictionary) -> bool:
	if not _roaming_elite.owns(enemy.enemy_data):
		return false
	var previous: Dictionary = _roaming_elite.export_snapshot()
	_roaming_elite.stage_escape(enemy)
	if bool(context.get("killed_player", false)):
		_roaming_elite.state.status = "finished"
	var appearance_stable_id := enemy.get_persistent_id()
	context = context.duplicate(true)
	context["xp_event_id"] = appearance_stable_id
	context["roaming_encounter"] = _roaming_elite.export_snapshot()
	var snapshot := build_runtime_save_snapshot()
	var committed: bool
	if _roaming_elite.state.status == "finished":
		committed = EliteRosterService.settle(enemy.elite_id, enemy.elite_encounter_instance_id, "escaped", context, snapshot)
	else:
		committed = EliteRosterService.commit_run_record(
			enemy.elite_id,
			_roaming_elite.export_snapshot(),
			snapshot,
			{
				"kind": "escape",
				"receipt_id": appearance_stable_id,
				"xp_event_id": appearance_stable_id,
			}
		)
	if not committed:
		_roaming_elite.state = previous
	return committed


func commit_arms_taker_defeat(enemy: Enemy3D, context: Dictionary) -> bool:
	if enemy == null or not is_instance_valid(enemy) or enemy.elite_id != "elite_arms_taker":
		return false
	var commit_key := enemy.get_persistent_id()
	if _arms_taker_defeat_commits.has(commit_key):
		return bool(_arms_taker_defeat_commits[commit_key])
	var room := _room_by_id.get(enemy.room_id) as DungeonRoom3D
	if room == null:
		room = _secret_branch_room_ids.get(enemy.room_id) as DungeonRoom3D
	if room == null:
		return false
	var record := EliteRosterService.get_record(enemy.elite_id) if EliteRosterService != null else {}
	var stolen_items: Variant = record.get("stolen_items", []) if record is Dictionary else []
	var drops: Array = []
	var remaining_inventory: Array = []
	var receipts: Array = []
	var normalized_inventory: Array[Dictionary] = []
	var total_inventory_count := 0
	if stolen_items is Array:
		for raw_entry in stolen_items as Array:
			if not raw_entry is Dictionary:
				continue
			var entry := raw_entry as Dictionary
			var item: Variant = entry.get("item", {})
			if not item is Dictionary or (item as Dictionary).is_empty():
				continue
			var count := maxi(0, int(entry.get("count", 1)))
			if count == 0:
				continue
			var normalized_entry := entry.duplicate(true)
			normalized_entry["count"] = count
			normalized_inventory.append(normalized_entry)
			total_inventory_count += count
			if not str(entry.get("receipt_id", "")).is_empty():
				receipts.append(str(entry.get("receipt_id")))
	var drop_total := ceili(float(total_inventory_count) / 2.0)
	for entry in normalized_inventory:
		if drop_total <= 0:
			remaining_inventory.append(entry.duplicate(true))
			continue
		var count := int(entry["count"])
		var drop_count := mini(count, drop_total)
		if drop_count > 0:
			var drop_item := (entry["item"] as Dictionary).duplicate(true)
			drop_item["count"] = drop_count
			drops.append({"item": drop_item, "count": drop_count})
			drop_total -= drop_count
		var remaining_count := count - drop_count
		if remaining_count > 0:
			var remaining_entry := entry.duplicate(true)
			remaining_entry["count"] = remaining_count
			remaining_inventory.append(remaining_entry)
	var pending_pickups: Array[GroundLootPickup3D] = []
	var before_pickups := get_tree().get_nodes_in_group("ground_loot_3d")
	var drop_items: Array = []
	for drop in drops:
		var drop_item := (drop["item"] as Dictionary).duplicate(true)
		drop_item["count"] = int(drop["count"])
		drop_items.append(drop_item)
	var spawned_drop_count := _spawn_loot_items(room, drop_items, enemy.global_position) if not drop_items.is_empty() else 0
	if spawned_drop_count != drop_items.size():
		for value in get_tree().get_nodes_in_group("ground_loot_3d"):
			if value is GroundLootPickup3D and not before_pickups.has(value) and room.is_ancestor_of(value):
				value.remove_from_group("ground_loot_3d")
				value.queue_free()
		return false
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if value is GroundLootPickup3D and not before_pickups.has(value) and room.is_ancestor_of(value):
			var pickup := value as GroundLootPickup3D
			pending_pickups.append(pickup)
			# 暂时保留 ground_loot_3d：runtime checkpoint 必须能看到这批尚未对玩家开放的掉落。
			# 隐藏、关闭监测和 process 足以阻止交互；事务失败时才移出并释放。
			pickup.visible = false
			pickup.monitoring = false
			pickup.set_process(false)
	var previous_roaming := _roaming_elite.export_snapshot()
	var previous_runtime_rooms := _segment_runtime_state.duplicate(true)
	var member_list := _enemy_nodes_by_room.get(enemy.room_id, []) as Array
	var previous_member_index := member_list.find(enemy)
	var was_member := previous_member_index >= 0
	var previous_alive := int(_alive_by_room.get(enemy.room_id, 0))
	if was_member:
		member_list.remove_at(previous_member_index)
		if _counts_for_room_clear(enemy.enemy_data):
			_alive_by_room[enemy.room_id] = maxi(0, previous_alive - 1)
	var settlement_context := context.duplicate(true)
	settlement_context["defeat_inventory_remaining"] = remaining_inventory.duplicate(true)
	settlement_context["defeat_drop_receipts"] = receipts.duplicate(true)
	if _roaming_elite.owns(enemy.enemy_data):
		_roaming_elite.stage_defeat(enemy)
		settlement_context["roaming_encounter"] = _roaming_elite.export_snapshot()
	var committed := EliteRosterService != null and EliteRosterService.settle(
		enemy.elite_id, enemy.elite_encounter_instance_id, "defeated",
		settlement_context, build_runtime_save_snapshot()
	)
	if not committed:
		_roaming_elite.state = previous_roaming
		_segment_runtime_state = previous_runtime_rooms
		if was_member:
			var restored_members := _enemy_nodes_by_room.get(enemy.room_id, []) as Array
			var insert_index := clampi(previous_member_index, 0, restored_members.size())
			restored_members.insert(insert_index, enemy)
			_alive_by_room[enemy.room_id] = previous_alive
		for pickup in pending_pickups:
			if is_instance_valid(pickup):
				pickup.remove_from_group("ground_loot_3d")
				pickup.queue_free()
		return false
	if _roaming_elite.owns(enemy.enemy_data):
		_roaming_elite.state.hp = 0
		_roaming_elite.state.status = "defeated"
		_roaming_elite.state.room_id = enemy.room_id
	for pickup in pending_pickups:
		if not is_instance_valid(pickup):
			continue
		pickup.visible = true
		pickup.monitoring = true
		pickup.set_process(true)
	_arms_taker_defeat_commits[commit_key] = true
	return true


func try_use_arms_taker_health_potion(enemy: Enemy3D) -> bool:
	if enemy == null or not is_instance_valid(enemy) or enemy.elite_id != "elite_arms_taker":
		return false
	if enemy.current_hp <= 0 or enemy.ai_state in ["dead", "defeated", "dormant"]:
		return false
	if enemy._elite_defeat_active or enemy._elite_escape_active or enemy.arms_taker_combat == null:
		return false
	if enemy.arms_taker_combat.phase_intangible or (enemy.arms_taker_combat.active and enemy.arms_taker_combat.action == EliteArmsTakerCombat.PHASE):
		return false
	if enemy.current_hp >= enemy.max_hp or EliteRosterService == null or not EliteRosterService.has_method("consume_elite_item"):
		return false
	var record := EliteRosterService.get_record(enemy.elite_id)
	var potion_count := 0
	var stolen_items: Variant = record.get("stolen_items", []) if record is Dictionary else []
	if stolen_items is Array:
		for raw_entry in stolen_items as Array:
			if not raw_entry is Dictionary:
				continue
			var entry := raw_entry as Dictionary
			var item := entry.get("item", {}) as Dictionary
			if str(item.get("id", "")) == "item_health_potion":
				potion_count += maxi(0, int(entry.get("count", 0)))
	if potion_count <= 0:
		return false
	var potion := ItemRegistry.get_instance().get_item("item_health_potion")
	var heal_amount := maxi(0, int(potion.get("heal_amount", 0)))
	var actual_heal := mini(maxi(0, enemy.max_hp - enemy.current_hp), heal_amount)
	if actual_heal <= 0:
		return false
	var previous_hp := enemy.current_hp
	var previous_serial := enemy._elite_healing_serial
	var previous_roaming := _roaming_elite.export_snapshot()
	var previous_runtime_rooms := _segment_runtime_state.duplicate(true)
	enemy._elite_healing_serial += 1
	enemy.current_hp = previous_hp + actual_heal
	if _roaming_elite.owns(enemy.enemy_data):
		_roaming_elite.capture_actor(enemy)
	var snapshot := build_runtime_save_snapshot()
	var transaction_id := "%s:healing:%d" % [enemy.get_persistent_id(), enemy._elite_healing_serial]
	var result_variant: Variant = EliteRosterService.call(
		"consume_elite_item",
		enemy.elite_id,
		enemy.elite_encounter_instance_id,
		"item_health_potion",
		1,
		transaction_id,
		snapshot
	)
	var result := result_variant as Dictionary if result_variant is Dictionary else {}
	var committed := bool(result.get("success", false)) or bool(result.get("already_committed", false))
	if not committed:
		enemy.current_hp = previous_hp
		enemy._elite_healing_serial = previous_serial
		_roaming_elite.state = previous_roaming
		_segment_runtime_state = previous_runtime_rooms
		return false
	enemy.health_changed.emit(enemy, enemy.current_hp, enemy.max_hp)
	enemy._spawn_heal_number(actual_heal)
	return true


func commit_roaming_elite_death(enemy: Enemy3D, context: Dictionary) -> void:
	if not _roaming_elite.owns(enemy.enemy_data):
		return
	if _roaming_elite.state.status == "defeated":
		return
	_roaming_elite.stage_death(enemy)
	_roaming_elite.state["pending_outcome"] = context.duplicate(true)
	_commit_roaming_outcome()


func _commit_roaming_outcome() -> void:
	var pending := _roaming_elite.state.get("pending_outcome", {}) as Dictionary
	if pending.is_empty():
		return
	var context := pending.duplicate(true)
	_roaming_elite.state.erase("pending_outcome")
	context["roaming_encounter"] = _roaming_elite.export_snapshot()
	if not EliteRosterService.settle(str(_roaming_elite.state.elite_id), str(_roaming_elite.state.session_id), "killed", context, build_runtime_save_snapshot()):
		_roaming_elite.state["pending_outcome"] = pending
		_schedule_roaming_retry()


func _elite_floor_number(room: DungeonRoom3D) -> int:
	return maxi(1, int(room.get_meta("floor_number", visual_theme.difficulty_rank)))


## Spawn timing and automatic AI wake-up are separate capabilities. An explicit
## spawn-on-entry encounter retains its first-spawn restriction as well.
func _room_requires_entry_activation(room: DungeonRoom3D) -> bool:
	return room != null and (
		bool(room.encounter.get("activate_on_entry", false))
		or bool(room.encounter.get("spawn_on_entry", false))
	)


func _set_room_enemy_runtime(enemy: Enemy3D, room: DungeonRoom3D, current_id: String) -> void:
	var active := enemy.room_id == current_id
	var presentation_ready := room != null and room.is_streamed()
	var requires_entry := _room_requires_entry_activation(room)
	# 关卡玩法可显式接管某只怪的觉醒时刻（例如手电门后冲出的伏兵）。
	# 未登记时保持原规则；登记后仍由同一 set_runtime_active 落物理暂停与显隐。
	var gate := str(enemy.get_meta("gameplay_awake", ""))
	if not gate.is_empty():
		active = gate == "active"
		requires_entry = gate != "active"
	enemy.set_runtime_active(active, presentation_ready, requires_entry)
	# A dormant actor never reaches its first physics tick. Update the existing
	# spatial bucket after its final spawn/restore transform so vision can find it.
	if MonsterAIManager != null:
		MonsterAIManager.update_enemy_spatial(enemy)


## 状态栏只反映**玩家所在房**的事。
##
## 原先这些写入是无条件的，而 `_spawn_room_enemies` 也会为"门开后的下一间房"
## 预先调用 —— 于是玩家站在 A 房，状态栏却跳出 B 房的波次/失败文案。
## 叙事固定关卡把这条预生成路径用得更早更频繁，这个既有瑕疵会变显眼，
## 故在此收口成一条规则：非当前房一律不写。
func _set_spawn_status(room_id: String, text: String) -> void:
	if room_id != _current_room_id:
		return
	status_label.text = text


func _prepare_revealed_hostile_room(room: DungeonRoom3D) -> bool:
	if (
		room == null
		or room.require_entry_reachable_spawn
		or _spawned_rooms.has(room.room_id)
	):
		return false
	# —— 叙事固定关卡：允许在"门开、房间进入可见流送"这一刻就把编成装好 ——
	#
	# 这是本次唯一新增的语义，声明写在编成里（`encounter.narrative_resident`），
	# 消费点就是本函数 —— 也就是框架本来就有的「下一房预先摆好，进门不再实例化」那条路。
	#
	# ⚠ 为什么不做成"开局把实体全部建好并常驻"：2026-12-10 首版试过，撤回。
	#   常驻必须拦住 `_hibernate_room_entities`，而那条同时负责释放导航实例与不可见
	#   邻房实体（97F「关门不预刷 / 休眠不遗留导航」两条既有断言直接红）；
	#   强行把远房钉在 SHELL_READY 还会让房间底板走另一套装配时序，
	#   「地砖内嵌碰撞必须禁用」随之失效。**常驻不是本框架给的开关，硬加就是补丁。**
	#   真正的框架钩子就是下面这条：房间可见即装好，关门照旧释放。
	var resident := _room_is_narrative_resident(room)
	if resident:
		# 声明只对"真有编排战斗"的房有意义；没有盒子的空房仍不刷，
		# 否则会掉进公式兜底，凭空出随机怪。
		if room.spawn_placements.is_empty() and not bool(room.encounter.get("staged_ambush", false)):
			return false
	elif (
		room.room_type not in HOSTILE_ROOM_TYPES
		or bool(room.encounter.get("spawn_on_entry", false))
	):
		return false
	# 房门开启后目标房间已经进入可见流送状态；首波必须在这一刻存在，
	# 不能等角色靠近触发 RoomArea 后才突然生成。AI 是否运行仍由当前房控制。
	_spawned_rooms[room.room_id] = true
	room.cleared = false
	return _spawn_room_enemies(room)


## —— 叙事固定关卡：编成声明「可见即装好」（2026-12-10）——
## 见 `docs/v0.1/design/叙事固定关卡可见即装好设计.md`。
##
## 只是一次查询：本房的编成里有没有 `narrative_resident: true`。
## 没有额外注册表、没有 id 清单、没有旁观状态 —— 声明跟着编成住在关卡源里。
func _room_is_narrative_resident(room: DungeonRoom3D) -> bool:
	return room != null and is_instance_valid(room) and bool(room.encounter.get("narrative_resident", false))


func is_narrative_resident_room(room_id: String) -> bool:
	return _room_is_narrative_resident(_room_by_id.get(room_id) as DungeonRoom3D)


## 本局声明了常驻的房 id（按编成声明派生，不看写死的列表）。纯查询、不写状态。
func get_narrative_resident_room_ids() -> Array[String]:
	var ids: Array[String] = []
	for room_value in _rooms:
		var room := room_value as DungeonRoom3D
		if not _room_is_narrative_resident(room):
			continue
		if room.spawn_placements.is_empty() and not bool(room.encounter.get("staged_ambush", false)):
			continue
		ids.append(room.room_id)
	return ids


## 起始补给（地面那把关卡起点枪）只发给**真正的关卡起点房**。
##
## ⛔ 塔楼 100F 天台是塔楼里唯一 `room_type == "START"` 的房间，但它**不再**吃这条补给：
## 2026-09-22/23 起「全新存档开场」改落 98F 主人办公室，开场那把枪由剧本
## `nar_tower_opening_01_wake` 的 `scene.spawn_item` 刷 `weapon_starter_rifle`
## （契约见 `TowerDescent3D._clear_new_game_opening_loadout()`）。
## 天台这把霰弹枪是**旧新手教程的遗留**，且它在**每一局**首次进入天台时都会重刷一次、
## 写进存档 `segment_runtime_state[].ground_items` 一直躺在天台地面上 ——
## 从 99F 归航基地抬头看天台地面，就是「一把悬在半空、捡不到也说不清的枪」。
##
## 判据用 `size_class`：`"rooftop"` 只由 `TowerDescent3D._build_records()` 的天台记录声明
## （`_append_tower_record("start", "START", "rooftop", ...)`），其余关卡 ——
## `Dungeon3D` 默认地图（起点房 size = `medium`）与 `scenes/levels3d/*` ——
## 行为逐字不变，`verify_full_3d_game_flow` 的「拾取初始霰弹枪」用例仍然成立。
func _room_grants_starter_supply(room: DungeonRoom3D) -> bool:
	if room == null or room.room_type != "START":
		return false
	return room.size_class != "rooftop"


func _spawn_starter_weapon_pickup(room: DungeonRoom3D) -> void:
	if room == null or _starter_cache_opened:
		return
	_starter_cache_opened = true
	var starter := ItemRegistry.get_instance().get_item("weapon_shotgun")
	if starter.is_empty():
		return
	_spawn_loot_items(room, [starter], room.global_position + Vector3(2.1, 0.08, -1.4))
	status_label.text = "起始补给：拾取霰弹枪后按 I 打开背包并点击装备 · 墙边 E 可开中央灯"


func _select_box_spawn_position(room: DungeonRoom3D, config: Dictionary, selected: Array[Vector3] = [], geometry_prepared := false) -> Dictionary:
	var occupied: Array[Vector3] = selected.duplicate()
	for value in _enemy_nodes_by_room.get(room.room_id, []) as Array:
		if is_instance_valid(value) and value is Enemy3D and not value.is_queued_for_deletion() and value.ai_state != "dead":
			occupied.append(value.global_position)
	return room.choose_safe_spawn_position(
		player.global_position if is_instance_valid(player) else Vector3.INF,
		float(config.get("spawn_min_player_distance_m", 0.0)), occupied,
		config.get("spawn_safe_candidates", []), geometry_prepared
	)


## 整房预选不写实体、不挂计时器；任一盒不足即硬拒绝，不能等玩家向前走后补刷。
func _select_new_preplaced_wave(room: DungeonRoom3D, configs: Array[Dictionary], geometry_prepared: bool) -> Dictionary:
	if not _uses_authored_box_direct(room):
		return _preselect_preplaced_room(room, configs, geometry_prepared)
	var positions: Array[Vector3] = []
	for config in configs:
		var point: Variant = config.get("spawn_position")
		if not config.get("spawn_authored_box_direct", false) or not point is Vector3 or not point.is_finite():
			return {"ok": false, "error": "invalid_authored_box_point", "room": room.room_id}
		positions.append(point)
	return {"ok": true, "positions": positions, "authored_box_direct": true}


func _preselect_preplaced_room(room: DungeonRoom3D, configs: Array[Dictionary], geometry_prepared := false) -> Dictionary:
	if not geometry_prepared:
		room._prepare_safe_spawn_selection()
	var occupied: Array[Vector3] = []
	for value in _enemy_nodes_by_room.get(room.room_id, []) as Array:
		if is_instance_valid(value) and value is Enemy3D and not value.is_queued_for_deletion() and value.ai_state != "dead":
			occupied.append(value.global_position)
	var groups: Dictionary = {}
	for index in configs.size():
		var config := configs[index]
		if not config.has("spawn_preplaced_box") or not config.has("spawn_safe_candidates") or not config.has("spawn_box_min_spacing_m") or not config.has("spawn_min_player_distance_m") or float(config.get("spawn_delay_sec", -1.0)) != 0.0:
			return {"ok": false, "error": "preplaced_compile_contract_missing", "index": index}
		var box_index := int(config["spawn_preplaced_box"])
		if not groups.has(box_index):
			groups[box_index] = []
		(groups[box_index] as Array).append(index)
	var order := groups.keys()
	# 先处理最紧的盒域，避免宽盒抢掉小盒唯一可用的位置。
	order.sort_custom(func(a: int, b: int) -> bool:
		var ca: Dictionary = configs[int(groups[a][0])]
		var cb: Dictionary = configs[int(groups[b][0])]
		return float((ca["spawn_safe_candidates"] as Array).size()) / (groups[a] as Array).size() < float((cb["spawn_safe_candidates"] as Array).size()) / (groups[b] as Array).size())
	var points: Array[Vector3] = []
	points.resize(configs.size())
	var fallback: Array[Vector3] = []
	var fallback_ready := false
	for box_index in order:
		var indices: Array = groups[box_index]
		var config := configs[int(indices[0])]
		var chosen := room.preplaced_points_in_box(
			config["spawn_safe_candidates"], indices.size(), float(config["spawn_box_min_spacing_m"]),
			player.global_position if is_instance_valid(player) else Vector3.INF,
			float(config["spawn_min_player_distance_m"]), occupied, run_seed ^ room.room_id.hash() ^ int(box_index))
		if chosen.size() != indices.size() and room.require_entry_reachable_spawn:
			if not fallback_ready:
				fallback = room.entry_reachable_spawn_candidates()
				fallback_ready = true
			var anchor: Vector3 = config["spawn_position"]
			fallback.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(anchor) < b.distance_squared_to(anchor))
			var spacing := maxf(DungeonRoom3D.ENEMY_BODY_RADIUS_M * 2.0 + 0.1, float(config["spawn_box_min_spacing_m"]))
			var used: Array[Vector3] = occupied.duplicate()
			used.append_array(chosen)
			for candidate in fallback:
				if room._safe_spawn_distances_valid(candidate, player.global_position, float(config["spawn_min_player_distance_m"]), []) and not used.any(func(p: Vector3) -> bool: return p.distance_to(candidate) < spacing):
					chosen.append(candidate)
					used.append(candidate)
					if chosen.size() == indices.size():
						break
		if chosen.size() != indices.size():
			return {"ok": false, "error": "preplaced_capacity_insufficient", "room": room.room_id, "box": box_index, "required": indices.size(), "selected": chosen.size(), "candidates": (config["spawn_safe_candidates"] as Array).size(), "spacing_m": maxf(DungeonRoom3D.ENEMY_BODY_RADIUS_M * 2.0 + 0.1, float(config["spawn_box_min_spacing_m"]))}
		for index in indices.size():
			points[int(indices[index])] = chosen[index]
		occupied.append_array(chosen)
	return {"ok": true, "positions": points}


## Keep the enemy-owned deep-copy boundary, but never deep-copy the discarded
## per-box candidate arrays. The wave/pending source dictionary remains untouched.
func _enemy_runtime_spawn_data(config: Dictionary) -> Dictionary:
	var data := config.duplicate(false)
	for key in ["spawn_position", "spawn_delay_sec", "spawn_safe_candidates",
		"spawn_preplaced_box", "spawn_box_min_spacing_m", "spawn_min_player_distance_m", "spawn_authored_box_direct",
		"spawn_landing_anchor", "spawn_launch_target", "spawn_launch_speed_mps",
		"spawn_launch_duration_sec"]:
		data.erase(key)
	return data.duplicate(true)


## Shared merge for spawn and restoration of opted-in extended pursuit rooms.
## Other rooms continue to restore their frozen AI data as before.
func _apply_room_monster_ai(room: DungeonRoom3D, data: Dictionary, restoring := false) -> void:
	var room_ai: Variant = room.encounter.get("monster_ai", {})
	if not room_ai is Dictionary or room_ai.is_empty():
		return
	if restoring and not (room_ai.has("pursuit_range_m") and room_ai.has("pursuit_memory_sec")):
		return
	var previous_ai: Variant = data.get("monster_ai", {})
	var merged_ai := (previous_ai as Dictionary).duplicate(true) if previous_ai is Dictionary else {}
	merged_ai.merge(room_ai, true)
	data["monster_ai"] = merged_ai


## 仅单只 roaming 候选使用；不进入普通批量/延迟/波次或 warmup 所有权路径。
func _spawn_prepared_roaming_actor(room: DungeonRoom3D, configs: Array[Dictionary], prepared: Dictionary) -> int:
	if room == null or configs.size() != 1 or _room_spawn_blocked.has(room.room_id):
		return -1
	var config := configs[0]
	if not _roaming_elite.pending_in(room.room_id) or not _roaming_elite.owns(config) or _counts_for_room_clear(config):
		return -1
	var persistent_id := str(config.get("persistent_id", ""))
	if persistent_id.is_empty():
		return -1
	for value in $ActiveEnemies.get_children():
		if value is Enemy3D and (value as Enemy3D).get_persistent_id() == persistent_id:
			return -1
	var point := _resolve_spawn_position(room, config, 0, [])
	if not point.is_finite():
		return -1
	var enemy := ENEMY_SCENE.instantiate() as Enemy3D
	if enemy == null:
		return -1
	var previous_roaming := _roaming_elite.export_snapshot()
	var had_members := _enemy_nodes_by_room.has(room.room_id)
	enemy.room_id = room.room_id
	enemy.set_block_signals(true)
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	enemy.visible = false
	enemy.stage_configure_after_ready()
	$ActiveEnemies.add_child(enemy)
	var spawn_data := _enemy_runtime_spawn_data(config)
	_apply_room_monster_ai(room, spawn_data)
	# The atomic path must retain the same loading-screen visual ownership handoff.
	var path := str(spawn_data.get("presentation_scene", ""))
	var holder := _warm_elite_holders.get(path) as Node3D
	var prepared_visual: Node3D
	if is_instance_valid(holder) and holder.get_child_count() > 0:
		prepared_visual = holder.get_child(0) as Node3D
	enemy.configure_from_enemy_data(spawn_data, prepared_visual, true)
	if is_instance_valid(prepared_visual) and prepared_visual.get_parent() != holder:
		holder.queue_free()
		_warm_elite_holders.erase(path)
	var expected_id := str(prepared.get("elite_id", ""))
	var expected_scene := str((prepared.get("snapshot", {}) as Dictionary).get("presentation_scene", ""))
	var visual_root := enemy.avatar.get_animated_elite_root() if is_instance_valid(enemy.avatar) else null
	if expected_scene.is_empty() or path != expected_scene or not is_instance_valid(visual_root) or enemy.elite_id != expected_id or str(enemy.avatar.get("_elite_content_id")) != expected_id or visual_root.scene_file_path != expected_scene:
		# configure 的 void 接口不保证正式表现成功；bind/确认前拒绝占位外壳。
		if MonsterAIManager != null:
			MonsterAIManager.unregister_enemy(enemy)
		enemy.free()
		_roaming_elite.state = previous_roaming
		return -1
	var hp_multiplier := float(_room_enemy_hp_multipliers.get(room.room_id, 1.0))
	if not is_equal_approx(hp_multiplier, 1.0):
		enemy.apply_health_multiplier(hp_multiplier)
	enemy.contact_damage = maxi(1, int(round(float(enemy.contact_damage) * float(_room_enemy_damage_multipliers.get(room.room_id, 1.0)))))
	_roaming_elite.bind_actor(enemy)
	enemy.global_position = point
	enemy.set_room_bounds(room.global_transform, room.get_dimensions() * 0.5)
	if not had_members:
		_enemy_nodes_by_room[room.room_id] = []
	(_enemy_nodes_by_room[room.room_id] as Array).append(enemy)
	var snapshot := build_runtime_save_snapshot()
	if not EliteRosterService.confirm_and_checkpoint(prepared, _roaming_elite.export_snapshot(), snapshot):
		(_enemy_nodes_by_room[room.room_id] as Array).erase(enemy)
		if not had_members and (_enemy_nodes_by_room[room.room_id] as Array).is_empty():
			_enemy_nodes_by_room.erase(room.room_id)
		if MonsterAIManager != null:
			MonsterAIManager.unregister_enemy(enemy)
		enemy.free()
		_roaming_elite.state = previous_roaming
		# 只清除本次 Actor 的缓存行；完整采集的其它世界事实不得回滚。
		var cached := _segment_runtime_state.get(room.room_id, {}) as Dictionary
		var states := cached.get("enemies", []) as Array
		for index in range(states.size() - 1, -1, -1):
			if str((states[index] as Dictionary).get("persistent_id", "")) == persistent_id:
				states.remove_at(index)
		return -1
	enemy.killed.connect(_on_enemy_killed)
	enemy.escaped.connect(_on_enemy_escaped)
	enemy.defeated.connect(_on_enemy_defeated)
	enemy.summon_requested.connect(_on_summon_requested)
	enemy.split_requested.connect(_on_split_requested)
	enemy.boss_phase_changed.connect(_on_boss_phase_changed)
	enemy.boss_activation_completed.connect(_on_boss_activation_completed)
	enemy.state_changed.connect(_on_fate_enemy_state_changed.bind(enemy))
	enemy.set_meta("fate_kill_currency", int(spawn_data.get("fate_kill_currency", 0)))
	_set_room_enemy_runtime(enemy, room, _current_room_id)
	_configure_story_enemy(enemy)
	enemy.set_block_signals(false)
	# 先刷新自身血条再接 Host，避免出生 health 又排入第二份 checkpoint。
	enemy.health_changed.emit(enemy, enemy.current_hp, enemy.max_hp)
	enemy.health_changed.connect(_on_enemy_health_changed)
	EliteRosterService.publish_roaming_spawn(prepared)
	return 1


func _spawn_enemy_batch(room: DungeonRoom3D, enemy_configs: Array[Dictionary], additive: bool, count_reserved := false, positions: Array = [], compiled_geometry_ready := false, prepared_roaming: Dictionary = {}) -> int:
	return _spawn_enemy_batch_impl(room, enemy_configs, additive, count_reserved, positions, compiled_geometry_ready, prepared_roaming)


func _spawn_enemy_batch_impl(room: DungeonRoom3D, enemy_configs: Array[Dictionary], additive: bool, count_reserved: bool, positions: Array, compiled_geometry_ready: bool, prepared_roaming: Dictionary, prepared_actors: Array[Enemy3D] = [], reservation: Dictionary = {}) -> int:
	if not prepared_roaming.is_empty():
		if not additive or count_reserved or not positions.is_empty():
			return -1
		return _spawn_prepared_roaming_actor(room, enemy_configs, prepared_roaming)
	if room == null or enemy_configs.is_empty():
		return 0
	if room.room_id == _current_room_id:
		_drop_flow_bark()
	if _room_spawn_blocked.has(room.room_id):
		return -1
	# 延迟出怪（触发盒 `spawns[].delay_sec`）：整批预检**之前**先摘出来挂定时器。
	# 摘走的条目**不参与本次实例化**，也不计入本批实到数；它们由待生成账兜着，
	# 本波因此不会被提前判清。`positions` 是并行数组，摘的时候必须同步撇掉。
	var queued_delayed := 0
	var queued_total := 0
	# 位置预检同步结束后才会挂实体。在这个窗口只收集一次静态几何；
	# 玩家距离、占位、支持面与每个位置仍逐一校验，延迟回调重新进入本函数。
	var prepared_slice := not prepared_actors.is_empty()
	if prepared_slice and (not additive or not count_reserved or prepared_actors.size() != enemy_configs.size() or positions.size() != enemy_configs.size()):
		return -1
	var preplaced: bool = room.encounter.get("spawn_mode", "") == "preplaced" and not additive and not count_reserved
	var staged_enemies: Array[Enemy3D] = prepared_actors
	if preplaced:
		var selection := _select_new_preplaced_wave(room, enemy_configs, compiled_geometry_ready)
		if not bool(selection.get("ok", false)):
			_room_spawn_blocked[room.room_id] = true
			push_error("[Dungeon3D] 预置整房拒绝且不发奖励：%s" % selection)
			return -1
		positions = selection["positions"]
		# 全部实例离树构造成功后才提交；失败时不留下半房实体。
		for _index in enemy_configs.size():
			var staged := ENEMY_SCENE.instantiate() as Enemy3D
			if staged == null:
				for previous in staged_enemies:
					previous.free()
				_room_spawn_blocked[room.room_id] = true
				push_error("[Dungeon3D] 预置实体构造失败，整房拒绝：%s" % room.room_id)
				return -1
			staged_enemies.append(staged)
	var geometry_prepared := preplaced or prepared_slice
	for index in enemy_configs.size() if not geometry_prepared else 0:
		var config := enemy_configs[index]
		if config.has("spawn_safe_candidates") or (_uses_room_bound_spawn(config) and (config.has("spawn_position") or index < positions.size())):
			room._prepare_safe_spawn_selection()
			geometry_prepared = true
			break
	if not count_reserved and not preplaced:
		var kept_configs: Array[Dictionary] = []
		var kept_positions: Array = []
		var selected: Array[Vector3] = []
		for index in enemy_configs.size():
			var candidate := enemy_configs[index]
			var delay := float(candidate.get("spawn_delay_sec", 0.0))
			if delay <= 0.0 and candidate.has("spawn_safe_candidates"):
				var selection := _select_box_spawn_position(room, candidate, selected, geometry_prepared)
				if bool(selection.get("ok", false)):
					candidate["spawn_position"] = selection["position"]
					selected.append(selection["position"] as Vector3)
				else:
					delay = 0.25
			if delay > 0.0:
				_queue_delayed_spawn(
					room, candidate, _resolve_spawn_position(room, candidate, index, positions, geometry_prepared), delay
				)
				queued_total += 1
				if _counts_for_room_clear(candidate):
					queued_delayed += 1
				continue
			kept_configs.append(candidate)
			if index < positions.size():
				kept_positions.append(positions[index])
		enemy_configs = kept_configs
		positions = kept_positions
		# 整批都是延迟：本批实到 0 只，交由既有空批分支处理（见 _spawn_box_waves 的
		# 「每波至少一条立刻出怪」不变量 —— 触发盒路径不会走到这里）。
		if enemy_configs.is_empty():
			_alive_by_room[room.room_id] = (int(_alive_by_room.get(room.room_id, 0)) if additive else 0) + queued_delayed
			return queued_total
	# 整批预检先于实例化，任何非法点都不能形成半波或写入实体transform。
	var spawn_positions: Array[Vector3] = []
	for index in enemy_configs.size():
		var point: Vector3 = positions[index] if preplaced or prepared_slice else _resolve_spawn_position(room, enemy_configs[index], index, positions, geometry_prepared)
		if not point.is_finite():
			if _combat_config_count(enemy_configs) == 0:
				return -1
			_room_spawn_blocked[room.room_id] = true
			_cancel_room_wave_intermission(room.room_id)
			_update_wave_hud(room.room_id)
			if room.room_id == _current_room_id:
				status_label.text = "刷怪暂停：无合法落点，波次保留"
			return -1
		spawn_positions.append(point)
	if _combat_config_count(enemy_configs) > 0 or queued_delayed > 0:
		_cancel_room_wave_intermission(room.room_id)
	_update_wave_hud(room.room_id)
	if not _enemy_nodes_by_room.has(room.room_id):
		_enemy_nodes_by_room[room.room_id] = []
	var spawned_count := 0
	var spawned_combat := 0
	# 此循环同步入树。灯光登记只在本批首次采样间复用，不延迟灯光开关广播。
	var spawn_lights := {"registered": {}} if enemy_configs.size() > 1 else {}
	for index in range(enemy_configs.size()):
		var enemy := staged_enemies[index] if preplaced or prepared_slice else ENEMY_SCENE.instantiate() as Enemy3D
		if enemy == null:
			continue
		enemy.room_id = room.room_id
		# ⚠ 不要在这里「入树前预置 enemy_kind」。
		#
		# 2026-11-07 试过：`enemy.enemy_kind = enemy_type` 再 `add_child()`，想省掉
		# `_ready()` 按默认 `melee_chaser` 建一套再拆掉重建的开销。
		# 2026-11-08 真渲染对照实测**这是错的**：
		#   · 开着预置：进战斗房刷怪后稳定 12 条
		#     `ERROR: Parameter "material" is null`（material_casts_shadows /
		#     material_is_animated / material_get_instance_shader_parameters /
		#     material_update_dependency 各 3 次）；
		#   · `--no-preset` 关掉预置：同样场景 0 条。
		# 原因是 `_ready()` 里 `apply_profile()` → `avatar.configure(egt_*)` 走的是
		# 复刻怪的代理资产路径，那条路径要等 `configure_from_enemy_data()` 补齐的
		# 字段才成立；提前到入树前就走，表现层会挂上空的 surface override。
		# 省下的那一次重建换成渲染服务器报错 + 材质残缺，不划算，已回退。
		enemy.stage_configure_after_ready(spawn_lights)
		$ActiveEnemies.add_child(enemy)
		var spawn_data := _enemy_runtime_spawn_data(enemy_configs[index])
		_apply_room_monster_ai(room, spawn_data)
		# 抛射仍从原配置读取；私有字段不进入独立敌人数据。
		var launch_target: Variant = enemy_configs[index].get("spawn_launch_target", null)
		var launch_speed := float(enemy_configs[index].get("spawn_launch_speed_mps", 0.0))
		var launch_duration := float(enemy_configs[index].get("spawn_launch_duration_sec", 0.0))
		if not spawn_data.has("spawn_index"):
			spawn_data["spawn_index"] = index
		if not spawn_data.has("persistent_id"):
			spawn_data["persistent_id"] = "%s:wave_%d:%d" % [
				room.room_id,
				int(_room_wave_numbers.get(room.room_id, 1)),
				index,
			]
		var prepared_visual: Node3D
		var path := str(spawn_data.get("presentation_scene", ""))
		var holder := _warm_elite_holders.get(path) as Node3D
		if holder != null and bool(spawn_data.get("is_elite", false)):
			prepared_visual = holder.get_child(0) as Node3D
		enemy.configure_from_enemy_data(spawn_data, prepared_visual)
		if prepared_visual != null and prepared_visual.get_parent() != holder:
			holder.queue_free()
			_warm_elite_holders.erase(path)
		# configure 会创建 Boss 策略；同一同步块内设门闩，早于首个 AI/物理帧。
		_configure_story_enemy(enemy)
		enemy.set_meta("fate_kill_currency", int(spawn_data.get("fate_kill_currency", 0)))
		enemy.state_changed.connect(_on_fate_enemy_state_changed.bind(enemy))
		# 剧情生成的怪打标记，剧情撤怪只认自己生成的那些。
		if bool(spawn_data.get("narrative_spawned", false)):
			enemy.set_meta("narrative_spawned", true)
		var hp_multiplier := float(_room_enemy_hp_multipliers.get(room.room_id, 1.0))
		if not is_equal_approx(hp_multiplier, 1.0):
			enemy.apply_health_multiplier(hp_multiplier)
		var damage_multiplier := float(_room_enemy_damage_multipliers.get(room.room_id, 1.0))
		if not is_equal_approx(damage_multiplier, 1.0):
			enemy.contact_damage = maxi(1, int(round(float(enemy.contact_damage) * damage_multiplier)))
		_roaming_elite.bind_actor(enemy)
		enemy.global_position = spawn_positions[index]
		# 房间矩形注入（2026-10-30）。瞬移/游荡的「别出房」判据必须用**矩形**，
		# 不能用「离出生点不超过 R」的圆形近似 —— 那个近似的 R 会随当前位置自增，
		# 于是怪能一路飘出房间（实测 25×25 房 84% 的瞬移落点在房外、最远 99.84m）。
		# 出房后玩家子弹被墙挡、它的子弹也被墙挡，就是「瞬移后双向都打不中」。
		# 这里只注入几何，不改任何 AI 决策：没声明 `blink`/`wander` 的怪一个字节都不变。
		var room_half := room.get_dimensions() * 0.5
		enemy.set_room_bounds(room.global_transform, room_half)
		_configure_authored_enemy_entry(enemy, room)
		if launch_target is Vector3 and launch_speed > 0.0 and launch_duration > 0.0:
			enemy.apply_melee_knockback(
				(launch_target as Vector3) - enemy.global_position,
				launch_speed,
				launch_duration
			)
		if spawn_data.has("authored_facing_deg"):
			enemy.global_rotation.y = room.global_rotation.y + deg_to_rad(float(spawn_data["authored_facing_deg"]))
		if str(spawn_data.get("boss_content_id", "")) == "boss_monitor002":
			# Characters face local -Z; PI points toward world south (+Z).
			enemy.global_rotation.y = PI
		enemy.killed.connect(_on_enemy_killed)
		enemy.escaped.connect(_on_enemy_escaped)
		enemy.defeated.connect(_on_enemy_defeated)
		enemy.summon_requested.connect(_on_summon_requested)
		enemy.split_requested.connect(_on_split_requested)
		enemy.boss_phase_changed.connect(_on_boss_phase_changed)
		enemy.boss_activation_completed.connect(_on_boss_activation_completed)
		enemy.health_changed.connect(_on_enemy_health_changed)
		# Move this actor from the reservation to the live set before callbacks can
		# inspect the clear count or take a checkpoint.
		(_enemy_nodes_by_room[room.room_id] as Array).append(enemy)
		if not reservation.is_empty():
			(reservation["configs"] as Array).pop_front()
			(reservation["positions"] as Array).pop_front()
			(_preplaced_staged_actors[room.room_id] as Array).pop_front()
		spawned_count += 1
		if _counts_for_room_clear(spawn_data):
			spawned_combat += 1
		_set_room_enemy_runtime(enemy, room, _current_room_id)
		if bool(room.encounter.get("lock_on_spawn", false)) and room.room_id == _current_room_id \
				and is_instance_valid(player) and MonsterAIManager != null:
			MonsterAIManager.set_hunt_target(enemy, player, 5000)
		_configure_story_enemy(enemy)
		if enemy.enemy_kind == "boss":
			_show_boss_hud(enemy)
	# 🔴 存活账口径必须**统一**：`_alive_by_room` = 已实例化敌人 ＋ **在途预约**
	#    （召唤预约 `_reserved_room_spawns` ＋ 延迟出怪 `_pending_delayed_spawns`）。
	#    证据：`_reserve_room_spawn` 在**预约时**就 `+= configs.size()`，实到时走
	#    `count_reserved=true` 不再加；`_repair_hostile_room_progress` /
	#    `_restore_room_runtime_state` 也都按 `已实例化 + _reserved_spawn_count()` 重算。
	#    延迟出怪原本两头都不占：`_queue_delayed_spawn` 时**不加**（存活账里没有它），
	#    到点实到时却按 `additive=true` **加一次** ⇒ 净多 1 个「幽灵计数」：
	#    延迟怪被杀掉后 `_alive_by_room` 永远回不到 0，
	#    `_can_advance_room_wave` 的 `alive == 0` 判据恒不成立 ⇒ 下一波永不自动来，
	#    必须靠玩家按门触发 `_repair_hostile_room_progress`（用真实实体重算）才推进。
	#    这里把「摘出去挂定时器的那几只」当场记进存活账，到点补位时账不再动。
	if not count_reserved:
		var base_alive := int(_alive_by_room.get(room.room_id, 0)) if additive else 0
		_alive_by_room[room.room_id] = base_alive + spawned_combat + queued_delayed
	elif spawned_combat < _combat_config_count(enemy_configs):
		_alive_by_room[room.room_id] = maxi(
			0,
			int(_alive_by_room.get(room.room_id, 0))
			- (_combat_config_count(enemy_configs) - spawned_combat)
		)
	# 真出了算清房的怪才算「本房打过仗」。延迟出怪的条目在到点那次重入本函数时
	# 才真正上场，届时同样走这里记账 —— 所以这里只看**本次实到**的条数。
	if spawned_combat > 0:
		if not _room_combat_engaged.has(room.room_id) and room.room_id == _current_room_id and not _character_run_id.is_empty():
			player.begin_character_combat_entry()
		_room_combat_engaged[room.room_id] = true
	return spawned_count + queued_total


## —— 剧情系统正门（见 docs/v0.1/08_技术施工_剧情触发.md §5.2 / §5.4）——
## 敌人生成要接 6 个信号、上 $ActiveEnemies、写存活账 —— 那是本系统的私事，
## 剧情只许走这三个正门，不许自己 instantiate。


## 玩家头顶气泡的稳定入口。台词内容由剧情给，气泡挂点与挂高由本系统决定。
func narrative_player_bark() -> CharacterBark3D:
	return _ensure_player_bark()


## 剧情刷怪：在指定站位生成 count 只 kind。
## 单只数值取自 MonsterInjector.BASE_ENEMY_TYPES（项目唯一真源），
## 不在这里另写一套数值，避免剧情怪与玩法怪两套口径。
## `origin` = 队列中心，`axis` = 展开轴（单位向量），沿轴 `spread` 米一字排开。
## 返回实际生成数（0 = 房间不存在或生成失败）。
func narrative_spawn_enemies(
	room_id: String, kind: String, count: int, origin: Vector3,
	axis: Vector3 = Vector3.RIGHT, spread: float = 1.6,
	stagger: Vector3 = Vector3.ZERO, options: Dictionary = {}
) -> int:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or count <= 0:
		return 0
	var spawn_key := str(options.get("spawn_key", ""))
	if not spawn_key.is_empty() and _narrative_spawned_keys.has(spawn_key):
		return count # 已刷/已死均视作已完成，镜头仍可按该锚点复演。
	var variant_base := MonsterVariants.base_of(kind)
	var base_kind := variant_base if not variant_base.is_empty() else kind
	var base_type: Dictionary = MonsterInjector.BASE_ENEMY_TYPES.get(base_kind, {})
	if base_type.is_empty():
		push_warning("[Dungeon3D] 剧情刷怪：未知怪物 kind『%s』。" % kind)
		return 0
	var presentation: Dictionary = MonsterInjector.ENEMY_PRESENTATION.get(base_kind, {})
	var flat_axis := Vector3(axis.x, 0.0, axis.z)
	flat_axis = flat_axis.normalized() if flat_axis.length_squared() > 0.000001 else Vector3.RIGHT
	var row := float(count - 1) * 0.5
	var configs: Array[Dictionary] = []
	var positions: Array = []
	for index in range(count):
		configs.append({
			"enemy_type": kind,
			"name": MonsterVariants.display_name_of(kind) if not variant_base.is_empty() else str(base_type.get("name", kind)),
			"emoji": str(presentation.get("emoji", "\u5c38")),
			"hp": int(base_type.get("hp_base", 20)),
			"max_hp": int(base_type.get("hp_base", 20)),
			"damage": int(base_type.get("damage_base", 5)),
			"speed": float(base_type.get("speed", 60.0)),
			"narrative_spawned": true,
			"narrative_stationary": bool(options.get("stationary", false)),
			"narrative_placement": str(options.get("placement", "")),
			"persistent_id": "%s:%d" % [spawn_key if not spawn_key.is_empty() else "narrative:%s:%d" % [room_id, (_enemy_nodes_by_room.get(room_id, []) as Array).size()], index],
		})
		# 交错：相邻两只沿垂直方向往两边让开一点，别站成一条笔直的队。
		var lateral_stagger := stagger * (0.5 if index % 2 == 1 else -0.5)
		positions.append(
			origin + flat_axis * ((float(index) - row) * spread) + lateral_stagger
		)
	if str(options.get("placement", "")) == "room_floor":
		var requested: Array[Vector3] = []
		requested.assign(positions)
		var occupied: Array[Vector3] = []
		for enemy in _enemy_nodes_by_room.get(room_id, []) as Array:
			if is_instance_valid(enemy) and enemy is Enemy3D and enemy.ai_state != "dead":
				occupied.append(enemy.global_position)
		var safe := room.resolve_narrative_floor_positions(requested, occupied, maxf(0.0, float(options.get("max_adjustment_m", 12.0))))
		if safe.size() != count:
			push_warning("[Dungeon3D] 剧情刷怪没有同层安全落点：%s / %s" % [room_id, spawn_key])
			return 0
		positions.assign(safe)
	# additive=true：剧情刷的怪**加**在房间原有敌人之上，不覆盖存活账。
	var before_nodes: Array = (_enemy_nodes_by_room.get(room_id, []) as Array).duplicate()
	var spawned := maxi(0, _spawn_enemy_batch(room, configs, true, false, positions))
	if spawned == count:
		if not spawn_key.is_empty():
			_narrative_spawned_keys[spawn_key] = true
		_capture_room_runtime_state(room_id)
		return spawned
	# 原子批次：失败不留半批，重试不会复制已成功的几只。
	for enemy in _enemy_nodes_by_room.get(room_id, []) as Array:
		if enemy not in before_nodes and is_instance_valid(enemy):
			enemy.queue_free()
	_enemy_nodes_by_room[room_id] = before_nodes
	_alive_by_room[room_id] = maxi(0, int(_alive_by_room.get(room_id, 0)) - spawned)
	return 0


## 镜头目标取实际生成的批次中心，避免安全落点调整后镜头仍对着旧坐标。
func narrative_spawn_origin(spawn_key: String, fallback: Vector3) -> Vector3:
	if spawn_key.is_empty():
		return fallback
	var total := Vector3.ZERO
	var count := 0
	for nodes in _enemy_nodes_by_room.values():
		for enemy in nodes as Array:
			if is_instance_valid(enemy) and enemy is Enemy3D and enemy.get_persistent_id().begins_with(spawn_key + ":"):
				total += enemy.global_position
				count += 1
	return total / float(count) if count > 0 else fallback


## 剧情撤怪：清掉本房**剧情生成**的怪。按 `narrative_spawned` 元数据认领，
## 不会误伤玩法刷出来的敌人。
func narrative_despawn_enemies(room_id: String) -> int:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null:
		return 0
	var nodes: Array = _enemy_nodes_by_room.get(room_id, [])
	var removed := 0
	var kept: Array = []
	for enemy in nodes:
		if (
			enemy is Node
			and is_instance_valid(enemy)
			and bool(enemy.get_meta("narrative_spawned", false))
		):
			(enemy as Node).queue_free()
			removed += 1
		else:
			kept.append(enemy)
	_enemy_nodes_by_room[room_id] = kept
	_alive_by_room[room_id] = maxi(0, int(_alive_by_room.get(room_id, 0)) - removed)
	return removed


## 剧情固定物品奖励的稳定入口。解析归 RewardService，背包满出的余量仍按正式地面物发放。
func narrative_grant_item(item_id: String, count: int) -> Dictionary:
	if _reward_coordinator == null or _inventory == null or item_id.is_empty() or count <= 0:
		return {"success": false, "granted_count": 0, "deferred_count": count, "errors": ["INVALID_GRANT"]}
	var report := _reward_coordinator.resolve_fixed_item(
		item_id, count, "narrative:%s:%d" % [item_id, count], maxi(1, visual_theme.difficulty_rank)
	)
	if not bool(report.get("ok", false)):
		return {"success": false, "granted_count": 0, "deferred_count": count, "errors": report.get("errors", [])}
	var grants := report.get("grants", []) as Array
	if grants.is_empty():
		return {"success": false, "granted_count": 0, "deferred_count": count, "errors": ["EMPTY_GRANT"]}
	# 先校验整批再写背包；武器 count=N 在 RewardService 中是 N 条独立实例。
	for grant_value in grants:
		var grant := grant_value as Dictionary
		var item := grant.get("item", {}) as Dictionary
		if item.is_empty() or str(item.get("id", "")) != str(grant.get("item_id", "")):
			return {"success": false, "granted_count": 0, "deferred_count": count, "errors": ["INVALID_GRANT_ITEM"]}
	var granted_total := 0
	var deferred_total := 0
	for grant_value in grants:
		var grant := grant_value as Dictionary
		var item := (grant.get("item", {}) as Dictionary).duplicate(true)
		var requested := int(grant.get("count", 1))
		item["count"] = requested
		var added := _inventory.add_item(item, requested)
		granted_total += added
		var overflow := maxi(0, requested - added)
		if overflow > 0:
			var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
			if room == null or player == null:
				return {"success": false, "granted_count": granted_total, "deferred_count": deferred_total + overflow, "errors": ["NO_GROUND_SINK"]}
			item["count"] = overflow
			if _spawn_loot_items(room, [item], player.global_position + player.aim_direction * 1.2) != 1:
				return {"success": false, "granted_count": granted_total, "deferred_count": deferred_total + overflow, "errors": ["GROUND_SINK_REJECTED"]}
			deferred_total += overflow
	_refresh_loot_label()
	return {"success": true, "granted_count": granted_total, "deferred_count": deferred_total, "errors": []}


## 剧情把物品**放到地面**（不是进包 —— 进包走 `grant.item`）。
## 为什么要有这条：地面道具的归属、贴地校位、可拾取连接都是本系统的私事
## （`_spawn_loot_items` + `_find_supported_spawn_position`），剧情不该自己 instantiate。
## `item_id` 的解析复用奖励服务（唯一真源），不在这里另写一张物品表。
## `spread=false`（默认）时**精确**落在 origin —— 剧本要"转身对着它说"就必须精确。
func narrative_spawn_item(
	room_id: String, item_id: String, count: int, origin: Vector3, spread := false,
	spawn_key: String = "", auto_equip := false, bullet_module_id := "", forced_grade := ""
) -> int:
	if not spawn_key.is_empty() and _narrative_spawned_keys.has(spawn_key):
		return 1
	if _reward_coordinator == null or item_id.is_empty() or count <= 0:
		return 0
	if not forced_grade.is_empty() and not WeaponDropGrade.is_valid(forced_grade):
		push_warning("[Dungeon3D] 剧情刷物品：无效的固定品质 %s（%s）。" % [forced_grade, item_id])
		return 0
	var report := _reward_coordinator.resolve_fixed_item(
		item_id, count, "narrative_drop:%s:%d" % [item_id, count],
		maxi(1, visual_theme.difficulty_rank), bullet_module_id, forced_grade
	)
	if not bool(report.get("ok", false)):
		push_warning(
			"[Dungeon3D] 剧情刷物品：『%s』解析失败（%s）。" % [item_id, str(report.get("errors", []))]
		)
		return 0
	var delivery := REWARD_SINK_SCRIPT.apply_ground(
		report.get("grants", []),
		func(items: Array) -> int:
			if auto_equip:
				for item_value in items:
					if item_value is Dictionary and str((item_value as Dictionary).get("type", "")) == "weapon":
						(item_value as Dictionary)["narrative_auto_equip"] = true
			return narrative_spawn_loot(room_id, items, origin, spread)
	)
	var spawned := (delivery.get("granted", []) as Array).size()
	if spawned > 0:
		if not spawn_key.is_empty():
			_narrative_spawned_keys[spawn_key] = true
		_queue_runtime_autosave("narrative_ground_loot_spawned")
	return spawned


## 剧情把**现成的 item 字典**放到地面（不解析、不重造）。
## 给「把玩家手上那把原样丢下」这类用法：实例身份与已装改造必须保持。
func narrative_spawn_loot(
	room_id: String, items: Array, origin: Vector3, spread := false
) -> int:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or items.is_empty():
		return 0
	return _spawn_loot_items(room, items, origin, 0.0, spread)


func _repair_room_progress(room: DungeonRoom3D) -> void:
	if room == null or room.cleared:
		return
	if room.room_type in HOSTILE_ROOM_TYPES:
		_repair_hostile_room_progress(room)
		return
	if room.room_type != "EVENT":
		return
	# 带战斗的事件房（自带触发盒的双职房 / 事件召唤的敌群）先把战斗修好再谈事件结算：
	# `_repair_hostile_room_progress` 在战斗没清完时自己早退，清完才 `_mark_room_cleared`，
	# 因此插在最前也不会误放行。纯事件房 `_event_combat_rooms` 为空 ⇒ 原路径逐字不变。
	if _event_combat_rooms.has(room.room_id):
		_repair_hostile_room_progress(room, true)
		return
	if not _resolved_event_rooms.has(room.room_id):
		_ensure_event_room_objective(room)
		return
	# 非战斗事件一经记录为已结算就不应继续锁门；这是热重载/旧存档兜底。
	_mark_room_cleared(room, true)


func _return_room_status(room: DungeonRoom3D) -> String:
	if room == null:
		return "返回已探索房间"
	if room.cleared:
		return "返回已探索房间 · 已肃清"
	if room.room_type == "EVENT":
		if _event_combat_rooms.has(room.room_id):
			return "返回事件房 · 异常敌群尚未肃清"
		return "返回事件房 · 前往紫色光柱，按 E 结算事件"
	return "返回已探索房间 · 战斗未结束"


func _is_channel_manager_room(room: DungeonRoom3D) -> bool:
	return room != null and (
		room.get_meta("test_room_objective", "") == "channel_manager"
		or room.room_id in ["room_09", "f00_room_09"]
	)


func _ensure_event_room_objective(room: DungeonRoom3D) -> bool:
	if room == null or room.room_type != "EVENT":
		return false
	if _is_channel_manager_room(room):
		return _ensure_channel_manager_encounter(room)
	var station := room.ensure_required_service_station()
	if station != null:
		return true
	# 必做交互物实例化失败时，优先保住流程，绝不让一局永久卡死。
	push_error("Event room %s has no event station; unlocking room to prevent a soft lock" % room.room_id)
	_resolved_event_rooms[room.room_id] = true
	_mark_room_cleared(room, true)
	status_label.text = "事件终端载入失败，房间已安全解锁"
	return false


func _ensure_channel_manager_encounter(room: DungeonRoom3D) -> bool:
	if not _is_channel_manager_room(room):
		return false
	if _channel_manager_encounter != null and is_instance_valid(_channel_manager_encounter):
		return true
	_channel_manager_encounter = CHANNEL_MANAGER_ENCOUNTER_SCRIPT.new()
	var prepared_npc := get_node_or_null("WarmChannelManagerVisual") as ChannelManagerRuntime
	_channel_manager_encounter.configure(self, room, player, prepared_npc)
	_channel_manager_encounter.event_resolved.connect(_on_channel_manager_event_resolved.bind(room))
	_channel_manager_encounter.portal_opened.connect(_on_channel_manager_portal_opened)
	return true


func _on_channel_manager_event_resolved(result: String, room: DungeonRoom3D) -> void:
	if not _is_channel_manager_room(room):
		return
	if room.get_meta("test_room_objective", "") == "channel_manager":
		status_label.text = "频道管理者已转台 · %s" % result
		return
	_resolved_event_rooms[room.room_id] = true
	status_label.text = "频道管理者已转台 · %s；等待战斗清除" % result
	_queue_runtime_autosave("channel_manager_event_resolved")
	_repair_room_progress(room)


func _on_channel_manager_portal_opened(result: String) -> void:
	status_label.text = "频道裂口已打开 · %s · 玩家穿越逻辑待设计" % result


func _repair_hostile_room_progress(room: DungeonRoom3D, allow_event_combat := false) -> void:
	if (
		room == null
		or room.cleared
		or (room.room_type not in HOSTILE_ROOM_TYPES and not allow_event_combat)
	):
		return
	if _room_encounter_active.has(room.room_id):
		return
	if _room_has_encounter_trigger(room):
		if _room_encounters_fired.has(room.room_id):
			_try_settle_encounter_room_clear(room.room_id)
		return
	# DATA_ONLY 的空节点表是流送卸载，不是死亡；预约生成也属于本波存活账。
	if not room.is_streamed() or _room_spawn_blocked.has(room.room_id):
		return
	var live_count := _reserved_spawn_count(room.room_id)
	var live_references: Array = []
	for value in _enemy_nodes_by_room.get(room.room_id, []):
		if not is_instance_valid(value):
			continue
		var enemy := value as Enemy3D
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		# 已经躺下的尸体不再算「残余敌对信号」。CRT 怪死后节点会留着播碎屏演出
		# （`_commit_death()` 的 crt 分支不 queue_free），那时 `killed` 早已发出、
		# 存活账也已减过；这里再按节点计一次，会让房间永远差一只、永远不清房。
		if enemy.ai_state == "dead":
			continue
		live_references.append(enemy)
		if _counts_for_room_clear(enemy.enemy_data):
			live_count += 1
	_enemy_nodes_by_room[room.room_id] = live_references
	_alive_by_room[room.room_id] = live_count
	if live_count > 0:
		_cancel_room_wave_intermission(room.room_id)
		_update_wave_hud(room.room_id)
		return
	var pending_waves := _room_wave_queues.get(room.room_id, []) as Array
	if not pending_waves.is_empty():
		# 到这里已确认本波全清；重进房/流送修复也必须走完整间歇。
		_schedule_room_wave_intermission(room.room_id)
		return
	if _room_wave_totals.has(room.room_id):
		# 已建立过波次的房间没有待发队列时，只能是终波已处理或失败兜底；
		# 不得重新调用 _spawn_room_enemies 形成无限刷怪。
		_mark_room_cleared(room, true)
		return
	# 尚未建立过波次的旧存档/事件战斗仍沿用原有修复入口。
	_spawn_room_enemies(room)


## 本房是否还压着未清完的战斗 —— 存活 / 在途预约 / 待发波 / 本波间歇，四者任一即算。
## 供「事件 + 战斗」双职房判定「结算事件能否直接放行」用（见 `_resolve_event_room`）。
func _room_has_pending_combat(room: DungeonRoom3D) -> bool:
	if room == null:
		return false
	if _room_encounter_active.has(room.room_id):
		return true
	if _room_has_encounter_trigger(room) and not _room_encounters_fired.has(room.room_id):
		return true
	if int(_alive_by_room.get(room.room_id, 0)) > 0:
		return true
	if _reserved_spawn_count(room.room_id) > 0:
		return true
	if not (_room_wave_queues.get(room.room_id, []) as Array).is_empty():
		return true
	return (get_pending_wave_token(room.room_id) >= 0)


func _can_advance_room_wave(room_id: String) -> bool:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	return (
		is_inside_tree() and not _completed and _current_room_id == room_id
		and is_instance_valid(room) and room.is_streamed() and not room.cleared
		and not _room_spawn_blocked.has(room_id)
		and int(_alive_by_room.get(room_id, 0)) == 0
		and _reserved_spawn_count(room_id) == 0
		and not _has_room_clear_actor(room_id)
	)


func _schedule_room_wave_intermission(room_id: String) -> void:
	if not _can_advance_room_wave(room_id):
		return
	var queue := _room_wave_queues.get(room_id, []) as Array
	if queue.is_empty() or (get_pending_wave_token(room_id) >= 0):
		return
	var intermission := _room_wave_time_remaining(room_id)
	var token := _wave_schedule.begin(room_id, intermission, Time.get_ticks_msec())
	if token < 0:
		return
	var wave_number := int(_room_wave_numbers.get(room_id, 1))
	var total := int(_room_wave_totals.get(room_id, 1))
	status_label.text = "波次 %d/%d 已清空 · %.0f秒后生成下一整波" % [wave_number, total, intermission]
	_update_wave_hud(room_id, "间歇中 · %.0f秒后下一波" % intermission)
	get_tree().create_timer(intermission, false).timeout.connect(
		_on_room_wave_intermission_timeout.bind(room_id, token)
	)


func get_pending_wave_token(room_id: String) -> int:
	return _wave_schedule.token(room_id)


func _room_wave_time_remaining(room_id: String) -> float:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	var seconds := float(room.encounter.get("intermission_sec", ROOM_WAVE_INTERMISSION_SECONDS)) if room != null else ROOM_WAVE_INTERMISSION_SECONDS
	return _wave_schedule.remaining(room_id, seconds, Time.get_ticks_msec())


func _cancel_room_wave_intermission(room_id: String) -> void:
	_wave_schedule.pause(room_id, Time.get_ticks_msec())


func _on_room_wave_intermission_timeout(room_id: String, token: int) -> void:
	_spawn_next_room_wave(room_id, token)


func _update_wave_hud(room_id: String, suffix := "") -> void:
	if _hud_wave_label == null or room_id != _current_room_id:
		return
	if _room_spawn_blocked.has(room_id):
		_hud_wave_label.text = "波次 %d/%d · 无合法落点，刷怪暂停" % [int(_room_wave_numbers.get(room_id, 0)), int(_room_wave_totals.get(room_id, 0))]
		return
	if suffix.is_empty():
		var room := _room_by_id.get(room_id) as DungeonRoom3D
		if room != null and room.cleared:
			suffix = "房间肃清"
		elif (get_pending_wave_token(room_id) >= 0):
			suffix = "间歇中 · %.0f秒后下一波" % ceilf(_room_wave_time_remaining(room_id))
	var current := int(_room_wave_numbers.get(room_id, 0))
	var total := int(_room_wave_totals.get(room_id, 0))
	if current <= 0 or total <= 0:
		_hud_wave_label.text = "波次 —"
		return
	_hud_wave_label.text = "波次 %d/%d" % [current, total]
	if not suffix.is_empty():
		_hud_wave_label.text += " · %s" % suffix


func _spawn_next_room_wave(room_id: String, token := -1) -> void:
	if not _wave_schedule.consume(room_id, token):
		return
	if not _can_advance_room_wave(room_id) or not _room_wave_queues.has(room_id):
		return
	var queue := _room_wave_queues[room_id] as Array
	if queue.is_empty():
		return
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	var batch: Array[Dictionary] = []
	batch.assign(queue[0])
	var previous_wave := int(_room_wave_numbers.get(room_id, 1))
	_room_wave_numbers[room_id] = previous_wave + 1
	var spawned := _spawn_enemy_batch(room, batch, false)
	if spawned < 0:
		_room_wave_numbers[room_id] = previous_wave
		_update_wave_hud(room_id)
		return
	queue.pop_front()
	if spawned <= 0:
		push_error("Hostile room %s failed to instantiate a later wave; unlocking room" % room_id)
		_room_wave_queues[room_id] = []
		_alive_by_room[room_id] = 0
		if room != null:
			_mark_room_cleared(room, true)
		status_label.text = "增援载入失败，房间已安全解锁"
		_update_wave_hud(room_id, "生成失败 · 房间已解锁")
		return
	status_label.text = "增援抵达：波次 %d/%d · %d 个敌对信号" % [
		int(_room_wave_numbers[room_id]), int(_room_wave_totals.get(room_id, 1)), spawned,
	]
	_update_wave_hud(room_id)
	if AudioManager != null:
		AudioManager.play_sfx("wave_start", -3.0)
	# Legacy queues can contain an elite-only wave. Its actors do not hold the room.
	if int(_alive_by_room.get(room_id, 0)) == 0:
		_repair_hostile_room_progress(room, true)


func _record_index(room_id: String) -> int:
	var record := _find_record(room_id)
	return int(record.get("index", 0))


## 死亡分裂（远征03 布洛布三阶）。子代**类型由死者指定**，因此不能用 `_on_summon_requested`
## （那条只产出 `minion` 通用小怪，表达不了「Blobulon 必裂成 Blobuloid」）。
##
## 仍然复用 `_reserve_room_spawn()` 这条既有旁路 —— 它是设计文档 §0.4 登记的
## 「预约刷怪」，会正确计入 `_reserved_spawn_count`，于是**子代没出完之前房间不会被判清**。
## 这一点必须靠它、不能直接实例化：否则玩家会看到门先开、小怪后冒出来。
func _on_split_requested(source: Enemy3D, child_kind: String, count: int) -> void:
	if _completed or not is_instance_valid(source):
		return
	var room_id := source.room_id
	# 容量保护与召唤同源：本房同时存活上限 8，分裂子代也不能突破。
	var live_count := 0
	for value in _enemy_nodes_by_room.get(room_id, []):
		if is_instance_valid(value) and value is Enemy3D and value.ai_state != "dead" and _counts_for_room_clear(value.enemy_data):
			live_count += 1
	# An exploder split is a committed death outcome, not an optional summon.
	# It still shares room placement, reservations, accounting and activation.
	var exact_exploder_split := source.enemy_kind == MonsterVariants.EXPLODER_STRONG and child_kind == "exploder"
	var spawn_count := count if exact_exploder_split else mini(mini(3, count), maxi(0, 8 - live_count))
	if spawn_count <= 0:
		return
	var floor_value := maxi(1, visual_theme.difficulty_rank)
	var configs: Array[Dictionary] = []
	var positions: Array = []
	for index in range(spawn_count):
		var child_data := _monster_injector.generate_split_child(child_kind, floor_value, 1)
		if child_data.is_empty():
			continue
		var spawn_data := child_data.duplicate(true)
		spawn_data["spawn_index"] = index
		# `persistent_id` 必须唯一：同一帧两只布洛布同时裂开会撞号，
		# 撞号会让存档恢复把两只子代认成同一只。
		spawn_data["persistent_id"] = "%s:split_%d:%d:%d" % [
			room_id, Time.get_ticks_usec(), source.get_instance_id(), index
		]
		spawn_data["no_character_xp"] = true
		configs.append(spawn_data)
		# 子代落在死者的两侧而不是正中心：中心会被玩家的下一发子弹立刻清掉。
		var angle := TAU * float(index) / float(maxi(1, spawn_count)) + PI * 0.5
		positions.append(
			source.global_position + Vector3(cos(angle) * 1.4, 0.0, sin(angle) * 1.4)
		)
	if exact_exploder_split:
		var room := _room_by_id.get(room_id) as DungeonRoom3D
		if is_instance_valid(room) and room.is_streamed():
			var preferred: Array[Vector3] = []
			preferred.assign(positions)
			var occupied: Array[Vector3] = []
			for actor in _enemy_nodes_by_room.get(room_id, []):
				if actor is Enemy3D and is_instance_valid(actor) and actor.ai_state != "dead":
					occupied.append(actor.global_position)
			var safe := room.resolve_narrative_floor_positions(preferred, occupied, 12.0)
			if safe.size() == configs.size():
				positions.assign(safe)
	_reserve_room_spawn(room_id, configs, positions)


const CRT_RULES := preload("res://src/enemy3d/CrtEnemyRules.gd")


func is_crt_room_player(room_id: String, target: Node3D) -> bool:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	return not _completed and target == player and is_instance_valid(player) and player.current_hp > 0 and _is_current_room(room_id) and is_instance_valid(room) and room.is_streamed() and not room.cleared


func can_crt_reserve_revive(enemy: Enemy3D) -> bool:
	var room := _room_by_id.get(enemy.room_id) as DungeonRoom3D
	return not _completed and is_instance_valid(room) and room.is_streamed() and not room.cleared and _is_current_room(enemy.room_id) and enemy.enemy_kind != "boss" and not bool(enemy.enemy_data.get("crt_revive_disabled", false)) and _counts_for_room_clear(enemy.enemy_data) and (_enemy_nodes_by_room.get(enemy.room_id, []) as Array).has(enemy)


func _crt_occupied(room_id: String, excluded: Enemy3D) -> Array[Vector3]:
	var occupied: Array[Vector3] = []
	if is_instance_valid(player):
		occupied.append(player.global_position)
	for value in _enemy_nodes_by_room.get(room_id, []):
		if not is_instance_valid(value):
			continue
		var enemy := value as Enemy3D
		if enemy != null and enemy != excluded and enemy.current_hp > 0:
			occupied.append(enemy.global_position)
	return occupied


func find_crt_revive_position(enemy: Enemy3D) -> Vector3:
	if not can_crt_reserve_revive(enemy):
		return Vector3.INF
	var room := _room_by_id[enemy.room_id] as DungeonRoom3D
	var requested: Array[Vector3] = [enemy.global_position]
	var positions := room.resolve_narrative_floor_positions(requested, _crt_occupied(enemy.room_id, enemy), CRT_RULES.SUPPORT_RADIUS)
	if positions.is_empty() or not CRT_RULES.in_range(positions[0], enemy.global_position, CRT_RULES.SUPPORT_RADIUS):
		return Vector3.INF
	return positions[0]


func request_crt_recruit(source: Enemy3D, cast_serial: int) -> bool:
	if not is_instance_valid(source) or source.crt_support_role() != "recruit" or cast_serial <= 0:
		return false
	var id := source.room_id
	if not is_crt_room_player(id, player) or not (_enemy_nodes_by_room.get(id, []) as Array).has(source) or _room_spawn_blocked.has(id):
		return false
	var room := _room_by_id[id] as DungeonRoom3D
	var owner := source.get_persistent_id()
	if cast_serial <= int(source.get_meta("crt_last_recruit", 0)):
		return false
	source.set_meta("crt_last_recruit", cast_serial)
	var owned := 0
	for value in _enemy_nodes_by_room.get(id, []):
		if is_instance_valid(value) and value is Enemy3D and value.ai_state != "dead" and str(value.enemy_data.get("crt_recruit_owner", "")) == owner:
			owned += 1
	for reservation in _reserved_room_spawns.get(id, []):
		for entry in reservation.get("configs", []):
			if str(entry.get("crt_recruit_owner", "")) == owner:
				owned += 1
	if owned >= CRT_RULES.RECRUIT_CAP or int(_alive_by_room.get(id, 0)) >= 8:
		return false
	var occupied := _crt_occupied(id, null)
	for reservation in _reserved_room_spawns.get(id, []):
		for point in reservation.get("positions", []):
			occupied.append(Vector3(float(point[0]), float(point[1]), float(point[2])))
	var seed_key := "%s:%s:%d" % [id, owner, cast_serial]
	var angle := TAU * float(posmod(seed_key.hash(), 1024)) / 1024.0
	var requested: Array[Vector3] = [source.global_position + Vector3(cos(angle), 0.0, sin(angle)) * 2.5]
	var positions := room.resolve_narrative_floor_positions(requested, occupied, CRT_RULES.SUPPORT_RADIUS)
	if positions.is_empty() or not CRT_RULES.in_range(positions[0], source.global_position, CRT_RULES.SUPPORT_RADIUS):
		return false
	var kind: String = CRT_RULES.RECRUITS[posmod((seed_key + ":kind").hash(), CRT_RULES.RECRUITS.size())]
	var config := _monster_injector.generate_explicit_enemy(kind, int(source.enemy_data.get("floor", 1)), int(source.enemy_data.get("floor_level", 1)))
	if config.is_empty():
		return false
	config["persistent_id"] = "%s:crt_recruit:%d" % [owner, cast_serial]
	config["crt_recruit_owner"] = owner
	if bool(source.enemy_data.get("crt_start_powered", false)):
		config["crt_start_powered"] = true
	var batch: Array[Dictionary] = [config]
	_reserve_room_spawn(id, batch, positions)
	return true


func _on_summon_requested(source: Enemy3D, count: int) -> void:
	if _completed or not is_instance_valid(source) or not (_enemy_nodes_by_room.get(source.room_id, []) as Array).has(source):
		return
	if source.ai_state == "dead" and source.elite_modifier_id != "Elite.SpawnOnDeath":
		return
	var live_count := 0
	for value in _enemy_nodes_by_room.get(source.room_id, []):
		if is_instance_valid(value) and value is Enemy3D and value.ai_state != "dead" and _counts_for_room_clear(value.enemy_data):
			live_count += 1
	var reserved_count := mini(mini(3, count), maxi(0, 8 - live_count))
	if reserved_count <= 0:
		return
	var configs: Array[Dictionary] = []
	var positions: Array = []
	for index in range(reserved_count):
		var minion_data: Array[Dictionary] = _monster_injector.generate_enemies({"type": "minion", "floor": maxi(1, visual_theme.difficulty_rank), "floor_level": 1})
		if minion_data.is_empty():
			continue
		var spawn_data := minion_data[index % minion_data.size()].duplicate(true)
		spawn_data["spawn_index"] = index
		spawn_data["persistent_id"] = "%s:summon_%d:%d:%d" % [source.room_id, Time.get_ticks_usec(), source.get_instance_id(), index]
		spawn_data["no_character_xp"] = true
		configs.append(spawn_data)
		positions.append(source.global_position + Vector3(cos(index * TAU / reserved_count) * 1.8, 0, sin(index * TAU / reserved_count) * 1.8))
	_reserve_room_spawn(source.room_id, configs, positions)


func _can_budget_preplaced_wave(room: DungeonRoom3D, configs: Array[Dictionary]) -> bool:
	if (not is_inside_tree() or _expedition_loading_active or room.room_id != _current_room_id
		or _room_by_id.get(room.room_id) != room or room.get_stream_state() != DungeonRoom3D.STREAM_ACTIVE
		or room.room_type != "COMBAT" or room.authored_layout_peaceful or room.cleared
		or configs.size() < PREPLACED_BUDGET_MIN_ACTORS or _room_wave_totals.has(room.room_id)
		or _room_is_narrative_resident(room) or _room_requires_entry_activation(room)
		or bool(room.encounter.get("staged_ambush", false)) or _room_has_encounter_trigger(room)
		or not (room.encounter.get("spawn_entry_guide", []) as Array).is_empty()
		or _reserved_spawn_count(room.room_id) > 0 or _has_room_clear_actor(room.room_id)
		or get_node_or_null("ActiveEnemies") == null):
		return false
	for config in configs:
		if (not _counts_for_room_clear(config) or str(config.get("enemy_type", "")) in ["", "boss", "egt_mimic"]
			or not str(config.get("elite_id", "")).is_empty() or not _encounter_owner_id(config).is_empty()
			or bool(config.get("narrative_spawned", false)) or bool(config.get("narrative_stationary", false))
			or bool(config.get("body_presentation_required", false)) or config.has("spawn_launch_target")
			or float(config.get("spawn_delay_sec", -1.0)) != 0.0):
			return false
	return true


func _stage_preplaced_actors(count: int) -> Array[Enemy3D]:
	var actors: Array[Enemy3D] = []
	for _index in count:
		# 整房仍须在预约前完成离树预检。未命中时按照原路径补足。
		if not _preplaced_actor_reserve.is_empty():
			actors.append(_preplaced_actor_reserve.pop_back() as Enemy3D)
			continue
		var node := ENEMY_SCENE.instantiate()
		if not node is Enemy3D:
			if is_instance_valid(node):
				node.free()
			for actor in actors:
				actor.free()
			actors.clear()
			return actors
		actors.append(node as Enemy3D)
	return actors


func _reserve_preplaced_wave(room: DungeonRoom3D, configs: Array[Dictionary], geometry_prepared: bool) -> bool:
	var selection := _select_new_preplaced_wave(room, configs, geometry_prepared)
	if not bool(selection.get("ok", false)):
		_room_spawn_blocked[room.room_id] = true
		push_error("[Dungeon3D] 预置整房拒绝且不发奖励：%s" % selection)
		return false
	var actors := _stage_preplaced_actors(configs.size())
	if actors.size() != configs.size():
		_room_spawn_blocked[room.room_id] = true
		push_error("[Dungeon3D] 预置实体构造失败，整房拒绝：%s" % room.room_id)
		return false
	var saved_configs: Array[Dictionary] = []
	var positions: Array = []
	for index in configs.size():
		var config := configs[index].duplicate(false)
		if not config.has("spawn_index"):
			config["spawn_index"] = index
		if not config.has("persistent_id"):
			config["persistent_id"] = "%s:wave_1:%d" % [room.room_id, index]
		saved_configs.append(config)
		var point: Vector3 = selection["positions"][index]
		positions.append([point.x, point.y, point.z])
	var request := {"preplaced_budget": true, "configs": saved_configs, "positions": positions}
	if bool(selection.get("authored_box_direct", false)):
		request["authored_box_direct"] = true
	elif room.has_spawn_entry():
		request["entry_local"] = room._spawn_entry_local
		request["entry_port"] = room._spawn_entry_port.duplicate(true)
	_nearby_presentation_jobs.erase(room.get_instance_id())
	_preplaced_nearby_targets.erase(room.get_instance_id())
	_preplaced_staged_actors[room.room_id] = actors
	_reserved_room_spawns[room.room_id] = [request]
	_alive_by_room[room.room_id] = configs.size()
	_preplaced_budget_frame = Engine.get_process_frames()
	return true


func _has_budgeted_preplaced(room_id: String) -> bool:
	for request: Dictionary in _reserved_room_spawns.get(room_id, []):
		if bool(request.get("preplaced_budget", false)) and not (request["configs"] as Array).is_empty():
			return true
	return false


func _free_staged_preplaced(room_id: String) -> void:
	var actors: Array = _preplaced_staged_actors.get(room_id, [])
	_preplaced_staged_actors.erase(room_id)
	_preplaced_retry_after.erase(room_id)
	for actor: Enemy3D in actors:
		if is_instance_valid(actor) and not actor.is_inside_tree():
			actor.free()


func _tick_preplaced_spawn_budget() -> void:
	if _completed or _expedition_loading_active or not is_instance_valid(player):
		return
	var room_id := _current_room_id
	var requests: Array = _reserved_room_spawns.get(room_id, [])
	if requests.is_empty() or not bool((requests[0] as Dictionary).get("preplaced_budget", false)):
		return
	var frame := Engine.get_process_frames()
	if frame == _preplaced_budget_frame or Time.get_ticks_msec() < int(_preplaced_retry_after.get(room_id, 0)):
		return
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if not is_instance_valid(room) or room.get_stream_state() != DungeonRoom3D.STREAM_ACTIVE or room.cleared or _room_spawn_blocked.has(room_id):
		return
	_preplaced_budget_frame = frame
	var request: Dictionary = requests[0]
	var remaining: Array = request["configs"]
	var saved_positions: Array = request["positions"]
	var n := mini(PREPLACED_ACTORS_PER_FRAME, remaining.size())
	var configs: Array[Dictionary] = []
	configs.assign(remaining.slice(0, n))
	var positions: Array = []
	# Read the reservation's own policy, not the current level settings; old saves
	# have guarded candidates and must still honor the original delivery contract.
	if bool(request.get("authored_box_direct", false)):
		for index in n:
			var packed: Array = saved_positions[index]
			positions.append(Vector3(float(packed[0]), float(packed[1]), float(packed[2])))
	else:
		positions = _revalidate_preplaced_positions(room, request, configs)
		if positions.is_empty():
			_preplaced_retry_after[room_id] = Time.get_ticks_msec() + PREPLACED_RETRY_MSEC
			return
	if not _preplaced_staged_actors.has(room_id):
		_preplaced_staged_actors[room_id] = _stage_preplaced_actors(remaining.size())
	var staged: Array[Enemy3D] = _preplaced_staged_actors[room_id]
	if staged.size() != remaining.size():
		_free_staged_preplaced(room_id)
		_preplaced_retry_after[room_id] = Time.get_ticks_msec() + PREPLACED_RETRY_MSEC
		return
	var actors: Array[Enemy3D] = []
	actors.assign(staged.slice(0, n))
	if _spawn_enemy_batch_impl(room, configs, true, true, positions, true, {}, actors, request) != n:
		_preplaced_retry_after[room_id] = Time.get_ticks_msec() + PREPLACED_RETRY_MSEC
		return
	_preplaced_retry_after.erase(room_id)
	if remaining.is_empty():
		_free_staged_preplaced(room_id)
		requests.pop_front()
		if requests.is_empty():
			_reserved_room_spawns.erase(room_id)
		else:
			_flush_reserved_room_spawns.call_deferred(room_id)


func _revalidate_preplaced_positions(room: DungeonRoom3D, request: Dictionary, configs: Array[Dictionary]) -> Array:
	var saved_positions: Array = request["positions"]
	if not room.has_spawn_entry() and request.get("entry_local") is Vector3:
		room._spawn_entry_local = request["entry_local"]
		room._spawn_entry_port = request.get("entry_port", {})
		room._spawn_reach_evaluated = false
		room._spawn_reach_probe_frame = -1
	var n := configs.size()
	var room_id := room.room_id
	var positions: Array = []
	room._prepare_safe_spawn_selection()
	var player_world := player.global_position
	var occupied: Array[Vector3] = []
	for actor in get_room_encounter_enemies(room_id):
		occupied.append(actor.global_position)
	for index in n:
		var packed: Array = saved_positions[index]
		var point := Vector3(float(packed[0]), float(packed[1]), float(packed[2]))
		var valid := room._safe_spawn_geometry_valid(point) and room._safe_spawn_distances_valid(
			point, player_world, float(configs[index]["spawn_min_player_distance_m"]), [])
		if valid:
			var body_spacing := DungeonRoom3D.ENEMY_BODY_RADIUS_M * 2.0 + 0.1
			for other in occupied:
				if point.distance_to(other) < body_spacing - 0.001:
					valid = false
					break
		if not valid:
			# A door, player or live actor may have moved since the wave was selected.
			# Never publish an unsafe point. Reuse the original solver for the remainder.
			var all_configs: Array[Dictionary] = []
			all_configs.assign(request["configs"])
			var selection := _preselect_preplaced_room(room, all_configs, true)
			if not bool(selection.get("ok", false)):
				return []
			saved_positions.clear()
			for replacement: Vector3 in selection["positions"]:
				saved_positions.append([replacement.x, replacement.y, replacement.z])
			return (selection["positions"] as Array).slice(0, n)
		positions.append(point)
	return positions


## Existing reservations already use JSON-compatible positions. Only the budgeted
## request needs the established Vector3 codec for its original box candidates.
func _export_room_spawn_reservations(room_id: String) -> Array:
	var requests := (_reserved_room_spawns.get(room_id, []) as Array).duplicate(true)
	for index in requests.size():
		if bool((requests[index] as Dictionary).get("preplaced_budget", false)):
			requests[index] = _flow_pack(requests[index])
	return requests


func _import_room_spawn_reservations(saved: Array) -> Array:
	var requests := saved.duplicate(true)
	for index in requests.size():
		if bool((requests[index] as Dictionary).get("preplaced_budget", false)):
			requests[index] = _flow_unpack(requests[index])
	return requests


func _reserved_spawn_count(room_id: String) -> int:
	var count := 0
	for request in _reserved_room_spawns.get(room_id, []):
		count += _combat_config_count(request.get("configs", []) as Array)
	# 延迟出怪（触发盒 delay_sec）也算「在途」：本波没到齐就不许判清房，
	# 否则会先解锁房间、再凭空冒出一波，观感与逻辑都是错的。
	count += _pending_delayed_spawn_count(room_id)
	return count


func _reserve_room_spawn(room_id: String, configs: Array[Dictionary], positions: Array = []) -> void:
	if configs.is_empty():
		return
	if _combat_config_count(configs) > 0:
		_cancel_room_wave_intermission(room_id)
	if not _reserved_room_spawns.has(room_id):
		_reserved_room_spawns[room_id] = []
	var saved_positions: Array = []
	for position_value in positions:
		var point := position_value as Vector3
		saved_positions.append([point.x, point.y, point.z])
	(_reserved_room_spawns[room_id] as Array).append({"configs": configs, "positions": saved_positions})
	_alive_by_room[room_id] = int(_alive_by_room.get(room_id, 0)) + _combat_config_count(configs)
	_update_wave_hud(room_id)
	call_deferred("_flush_reserved_room_spawns", room_id)


func _flush_reserved_room_spawns(room_id: String) -> void:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if _completed or not is_instance_valid(room) or not room.is_streamed():
		return
	var requests := _reserved_room_spawns.get(room_id, []) as Array
	if _room_spawn_blocked.has(room_id):
		return
	while not requests.is_empty():
		var request := requests[0] as Dictionary
		if bool(request.get("preplaced_budget", false)):
			if (request["configs"] as Array).is_empty():
				requests.pop_front()
				continue
			return # The process-frame budget owns this reservation, not the deferred flush.
		var configs: Array[Dictionary] = []
		configs.assign(request.get("configs", []))
		var positions: Array = []
		for point in request.get("positions", []):
			positions.append(Vector3(float(point[0]), float(point[1]), float(point[2])))
		var is_airdrop := not configs.is_empty() and bool(configs[0].get("boss_reinforcement_spawned", false))
		if is_airdrop:
			var valid := _boss_reinforcement_boss(room_id) != null
			for index in configs.size():
				valid = valid and index < positions.size() and _boss_airdrop_geometry_valid(room, configs[index], positions[index])
			if not valid:
				requests.pop_front()
				_alive_by_room[room_id] = maxi(0, int(_alive_by_room.get(room_id, 0)) - _combat_config_count(configs))
				var state := _boss_reinforcement_states.get(room_id, {}) as Dictionary
				state["round"] = maxi(0, int(state.get("round", 0)) - 1)
				state["elapsed"] = maxf(float(room.boss_reinforcement_plan.get("activation_delay_sec", 12.0)), float(room.boss_reinforcement_plan.get("initial_interval_sec", 9.0)))
				state["stopped"] = _boss_reinforcement_boss(room_id) == null
				_boss_reinforcement_states[room_id] = state
				continue
		if _spawn_enemy_batch(room, configs, true, true, positions) < 0:
			return
		requests.pop_front()
	_reserved_room_spawns.erase(room_id)


func _on_enemy_killed(enemy: Enemy3D, enemy_data: Dictionary) -> void:
	# 首领阵亡登记**先于**离场记账：门控（Boss房02 竞技场）只认这条，
	# 而离场记账可能要等增援全清才把 `room.cleared` 置真。
	# `enemy_kind == "boss"` 是导出枚举，与血量/体型倍率同一判据，不会误判增援。
	if enemy != null and is_instance_valid(enemy) and enemy.enemy_kind == "boss":
		_mark_room_boss_defeated(enemy.room_id)
	if not _claim_enemy_departure(enemy):
		return
	var is_elite := bool(enemy_data.get("is_elite", false))
	if (_counts_for_room_clear(enemy_data) or is_elite) and not bool(enemy_data.get("no_character_xp", false)) and not bool(enemy_data.get("boss_reinforcement_spawned", false)):
		var rank := "boss" if enemy.enemy_kind == "boss" else ("elite" if is_elite else "normal")
		_record_character_experience("kill", "%s:%s" % [enemy.room_id, enemy.get_persistent_id()], rank)
	_kills += 1
	last_killed_enemy_data = enemy_data.duplicate(true)
	kill_recorded.emit()
	var loot_room := _room_by_id.get(enemy.room_id) as DungeonRoom3D
	# 子图房间不在 `_room_by_id` 里；不补这一句，`_spawn_loot_items(null, ...)`
	# 会**静默返回 0** —— 表现是「怪物打完了，地上什么也没有」。
	# 这里只是借用子图房自己的包围盒做散布与贴地，掉落表仍来自敌人数据。
	if loot_room == null:
		loot_room = _secret_branch_room_ids.get(enemy.room_id) as DungeonRoom3D
	# 宝箱拟态：箱内的东西不在开箱时给，在**它肚子里**。放在击杀结算之前发 ——
	# 击杀掉落可能因为掉落表为空而返回 0 条，箱内物资不该被一起吞掉。
	if bool(enemy.enemy_data.get("chest_mimic", enemy.get_meta("chest_mimic", false))) and loot_room != null:
		_deliver_chest_mimic_loot(loot_room, enemy)
	var reward_report := _reward_coordinator.resolve_kill(
		loot_room.reward_plan if loot_room != null else {},
		enemy_data,
		"%s:%s" % [enemy.room_id, enemy.get_persistent_id()]
	)
	if not bool(reward_report.get("ok", false)):
		push_warning("[Dungeon3D] Kill reward resolution failed (%s): %s" % [
			enemy.get_persistent_id(), str(reward_report.get("errors", []))
		])
	var grants := (reward_report.get("grants", []) as Array).duplicate(true)
	# 星币王牌的精英击杀赏金并入唯一金币球；房间倍率在统一地面出口应用。
	var kill_currency := int(enemy.get_meta("fate_kill_currency", 0))
	if kill_currency > 0:
		var merged := false
		for grant in grants:
			if str(grant.get("kind", "")) == "currency":
				grant["amount"] = int(grant.get("amount", 0)) + kill_currency
				merged = true
				break
		if not merged:
			grants.append({"kind": "currency", "amount": kill_currency})
	if _fate_economy.is_configured():
		var kill_income := 0
		for grant_value in grants:
			var grant := grant_value as Dictionary
			if str(grant.get("kind", "")) != "currency":
				continue
			if bool(_room_zero_currency.get(enemy.room_id, false)):
				continue
			var multiplier := float(_room_currency_multipliers.get(enemy.room_id, 1.0))
			kill_income += maxi(0, int(round(float(grant.get("amount", 0)) * multiplier)))
		_fate_economy.record_actual_kill_income(kill_income)
	if (bool(enemy_data.get("is_elite", false)) or enemy.enemy_kind == "boss") and player.has_method("on_fate_elite_killed"):
		player.call("on_fate_elite_killed")
	if not grants.is_empty():
		call_deferred(
			"_deliver_ground_rewards", loot_room, grants, enemy.global_position,
			"kill:%s:%s" % [enemy.room_id, enemy.get_persistent_id()]
		)
	if _encounter_event_director != null:
		_encounter_event_director.notify_enemy_departed(
			_encounter_owner_id(enemy_data), "killed"
		)
	if bool(enemy_data.get("is_elite", false)) and loot_room != null:
		call_deferred("_ensure_conditional_extraction", "ELITE_KILL", loot_room, Vector3(4.0, 0.0, 3.0))
	_resolve_room_enemy_departure(enemy, false, enemy_data)


func _on_enemy_escaped(enemy: Enemy3D, _context: Dictionary) -> void:
	if not _claim_enemy_departure(enemy):
		return
	if _encounter_event_director != null:
		_encounter_event_director.notify_enemy_departed(
			_encounter_owner_id(enemy.get_enemy_data()), "escaped"
		)
	_resolve_room_enemy_departure(enemy, true, enemy.get_enemy_data())


func _on_enemy_defeated(enemy: Enemy3D, context: Dictionary) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	# commit_arms_taker_defeat 通常已先移除成员；这里再做一次幂等清理，
	# 覆盖测试恢复、旧存档或外部触发导致的信号时序差异。
	var members := _enemy_nodes_by_room.get(enemy.room_id, []) as Array
	if members.has(enemy):
		members.erase(enemy)
		if _counts_for_room_clear(enemy.enemy_data):
			_alive_by_room[enemy.room_id] = maxi(0, int(_alive_by_room.get(enemy.room_id, 0)) - 1)
	if _encounter_event_director != null:
		_encounter_event_director.notify_enemy_departed(
			_encounter_owner_id(enemy.get_enemy_data()), "defeated"
		)
	_resolve_room_enemy_departure(enemy, false, enemy.get_enemy_data())


func _encounter_owner_id(enemy_data: Dictionary) -> String:
	var event_id := str(enemy_data.get("encounter_event_instance_id", ""))
	return event_id if not event_id.is_empty() else str(enemy_data.get("encounter_instance_id", ""))


func _claim_enemy_departure(enemy: Enemy3D) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	var members := _enemy_nodes_by_room.get(enemy.room_id, []) as Array
	if not members.has(enemy) or enemy.is_queued_for_deletion():
		return false
	# 先原子提交成员与计数，再发布击杀事件；同步订阅者可能重入房间修复。
	members.erase(enemy)
	if _counts_for_room_clear(enemy.enemy_data):
		_alive_by_room[enemy.room_id] = maxi(0, int(_alive_by_room.get(enemy.room_id, 0)) - 1)
	return true


func _resolve_room_enemy_departure(enemy: Enemy3D, did_escape: bool, enemy_data: Dictionary) -> void:
	# 宝箱拟态**不是本房波次的一部分** —— 它死了不代表房间肃清。
	#
	# 不在这里拦一句，宝箱房会被 `_mark_room_cleared()` 记成「已清内容房」：白送一次
	# 清房结算（宝箱房自己 `reward_plan` 是空的，但 `resolve_clear` 有全局兜底表），
	# 还会让「已清内容房数」提前涨一格、把传送支线与撤离门的解锁条件提前满足。
	# 实测这些副作用都不报错，只是数值悄悄变了 —— 属于最难被发现的那一类。
	if enemy.get_meta("chest_mimic", false) or not _counts_for_room_clear(enemy_data):
		return
	if not _alive_by_room.has(enemy.room_id) or _room_spawn_blocked.has(enemy.room_id):
		return
	if int(_alive_by_room[enemy.room_id]) > 0:
		# 账上还有残余时**先按实体事实复核**，再决定要不要真的拦住清房。
		#
		# 只信 `_alive_by_room` 会把任何一处漏减（延迟出怪、召唤/分裂预约、CRT 死亡表现、
		# 读档回灌……）变成永久软锁：玩家把怪全打光，房间仍判「残余敌对信号」，
		# 直到去按一次门 —— `_try_open_room_door()` → `_repair_hostile_room_progress()`
		# 按节点重算 —— 才忽然清房、才弹命运卡。2026-12-02 业主报的远征00 `room_05`
		# 就是这个观感（「清完怪还要去开门才跳出命运卡」）。
		#
		# `_synchronize_room_clear_live_count()` 是踩点遭遇房清房时同一个重算口径
		# （在途预约 + 未死节点），两处用同一把尺子，才不会「Director 说打完 / 房间说还有怪」。
		var factual := _synchronize_room_clear_live_count(enemy.room_id)
		if factual > 0:
			status_label.text = "残余敌对信号：%d" % factual
			return
	var pending_waves := _room_wave_queues.get(enemy.room_id, []) as Array
	if not pending_waves.is_empty():
		_schedule_room_wave_intermission(enemy.room_id)
		return
	var room: DungeonRoom3D = _room_by_id.get(enemy.room_id) as DungeonRoom3D
	# 踩点遭遇进行中：波与波之间场上会短暂清空，这时**不能**判本房已肃清 ——
	# 否则第一波刚清完房间就被放行、封门也一并解除，后续波次形同虚设。
	if _room_encounter_active.has(enemy.room_id):
		status_label.text = "遭遇进行中 · 尚有波次待发"
		return
	if _extraction_defense_active and enemy.room_id == _current_room_id:
		status_label.text = "撤离拦截波已压制 · 信号仍在同步"
		return
	# 子图房间：清房语义与主图不同（不发钥匙、不结算、不推进命运卡），
	# 且房间不在 `_room_by_id` 里 —— 上面那句 `_mark_room_cleared(room, true)`
	# 对它会静默变成空操作（`room == null` 直接 return），于是「打完了但房间永远算不清」。
	if _secret_branch_room_ids.has(enemy.room_id):
		_on_secret_branch_room_cleared(enemy.room_id)
		return
	_mark_room_cleared(room, true)
	if did_escape:
		status_label.text = "精英已逃脱并记入跨局档案 · 房间通路恢复"
	else:
		status_label.text = "房间肃清 · 可继续搜索或推进"
	if AudioManager != null:
		AudioManager.play_sfx("wave_clear", -3.0)
	if (
		_extraction != null
		and (
			enemy.room_id == "boss"
			or (
				room != null
				and room.room_type == "BOSS"
			)
		)
	):
		_extraction.set_locked(false)
		_hide_boss_hud()
		if AudioManager != null:
			AudioManager.play_sfx("boss_defeat", -1.0)
		status_label.text = "Boss 已清除 · 撤离信标已解锁"
	_refresh_loot_label()


func _on_boss_phase_changed(enemy: Enemy3D, phase: int) -> void:
	if enemy == _active_boss and _boss_label != null:
		_boss_label.text = "%s  ·  阶段 %d" % [enemy.get_enemy_data().get("name", "废土首领"), phase]
	status_label.text = "Boss 阶段 %d · 攻击节奏与增援强度提升" % phase
	if AudioManager != null:
		AudioManager.play_sfx("boss_phase", -2.0)


func _on_fate_enemy_state_changed(_previous: String, current: String, enemy: Enemy3D) -> void:
	if current not in ["chase", "telegraph", "attack", "recovery"] or not is_instance_valid(enemy):
		return
	if bool(enemy.get_enemy_data().get("is_elite", false)) or enemy.enemy_kind == "boss":
		player.on_fate_elite_combat_started("%s:%s" % [enemy.room_id, enemy.get_persistent_id()])


func _on_boss_activation_completed(enemy: Enemy3D) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	_on_fate_enemy_state_changed("dormant", "chase", enemy)
	# Boss HUD 与战斗开放使用同一条公共激活完成信号：出场动画期间只绑定数据，
	# 完整结束后才揭示血条，避免玩家一进房就提前看到首领信息。
	if enemy == _active_boss and _boss_panel != null:
		_boss_panel.visible = true
	var room := _room_by_id.get(enemy.room_id) as DungeonRoom3D
	if room == null or room.boss_reinforcement_plan.is_empty() or room.cleared:
		return
	var state := _boss_reinforcement_states.get(room.room_id, {}) as Dictionary
	state["armed"] = true
	state["stopped"] = false
	state["elapsed"] = 0.0
	state["round"] = maxi(0, int(state.get("round", 0)))
	state["cursor"] = maxi(0, int(state.get("cursor", 0)))
	_boss_reinforcement_states[room.room_id] = state
	status_label.text = "Boss 已激活 · 10 秒后两侧增援开始投放"


func _tick_boss_reinforcements(delta: float) -> void:
	if delta <= 0.0 or _completed or _current_room_id.is_empty():
		return
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if (
		room == null
		or room.cleared
		or room.boss_reinforcement_plan.is_empty()
		or not bool(room.boss_reinforcement_plan.get("enabled", false))
	):
		return
	var boss := _boss_reinforcement_boss(room.room_id)
	if boss == null:
		if _boss_reinforcement_states.has(room.room_id):
			(_boss_reinforcement_states[room.room_id] as Dictionary)["stopped"] = true
		return
	var state := _boss_reinforcement_states.get(room.room_id, {}) as Dictionary
	# 旧存档可能已保存「Boss 激活完成」却没有本控制器状态；从 Boss 的正式恢复状态补建，
	# 但不会重置已有轮次或倒计时。
	if not bool(state.get("armed", false)):
		if boss.monitor_combat == null or not boss.monitor_combat.activation_completed:
			return
		state = {
			"armed": true,
			"stopped": false,
			"elapsed": 0.0,
			"round": 0,
			"cursor": 0,
		}
	if bool(state.get("stopped", false)):
		return
	state["elapsed"] = float(state.get("elapsed", 0.0)) + delta
	var round_index := maxi(0, int(state.get("round", 0)))
	var wait_seconds := (
		maxf(0.1, float(room.boss_reinforcement_plan.get("activation_delay_sec", 10.0)))
		if round_index == 0
		else _boss_reinforcement_interval(room.boss_reinforcement_plan, round_index)
	)
	if float(state["elapsed"]) < wait_seconds:
		_boss_reinforcement_states[room.room_id] = state
		return
	var spawned := _spawn_boss_reinforcement_round(room, state)
	if spawned > 0:
		state["elapsed"] = 0.0
		state["round"] = round_index + 1
		status_label.text = "Boss 增援第 %d 轮 · 两侧投放 %d 只" % [round_index + 1, spawned]
	else:
		# 容量已满时保持“已到期”，一旦腾出名额就在下一帧补投，不再额外等完整轮次。
		state["elapsed"] = wait_seconds
	_boss_reinforcement_states[room.room_id] = state


func _boss_reinforcement_boss(room_id: String) -> Enemy3D:
	for value in _enemy_nodes_by_room.get(room_id, []) as Array:
		if not is_instance_valid(value) or not value is Enemy3D:
			continue
		var enemy := value as Enemy3D
		if (
			enemy.ai_state != "dead"
			and str(enemy.get_enemy_data().get("boss_content_id", "")) == "boss_monitor002"
		):
			return enemy
	return null


func _boss_reinforcement_alive(room_id: String) -> int:
	var count := 0
	for value in _enemy_nodes_by_room.get(room_id, []) as Array:
		if not is_instance_valid(value) or not value is Enemy3D:
			continue
		var enemy := value as Enemy3D
		if enemy.ai_state != "dead" and bool(enemy.get_enemy_data().get("boss_reinforcement_spawned", false)):
			count += 1
	# 预约在 call_deferred 实到前已经占用存活账；上限也必须把这段窗口算进去，
	# 否则同帧重复触发或房间流送暂停时可连续预约并突破 max_reinforcement_alive。
	for request_value in _reserved_room_spawns.get(room_id, []) as Array:
		var request := request_value as Dictionary
		for config_value in request.get("configs", []) as Array:
			if bool((config_value as Dictionary).get("boss_reinforcement_spawned", false)):
				count += 1
	return count


func _boss_reinforcement_interval(plan: Dictionary, completed_rounds: int) -> float:
	var initial := maxf(0.1, float(plan.get("initial_interval_sec", 6.0)))
	var step := float(plan.get("interval_step_sec", -0.35))
	var minimum := maxf(0.1, float(plan.get("min_interval_sec", 2.5)))
	return maxf(minimum, initial + step * float(completed_rounds))


func _boss_reinforcement_marker_cycle(room: DungeonRoom3D) -> Array[Marker3D]:
	var west: Array[Marker3D] = []
	var east: Array[Marker3D] = []
	var other: Array[Marker3D] = []
	for marker in room.boss_reinforcement_spawn_markers():
		match str(marker.get_meta("spawn_side", "")):
			"west": west.append(marker)
			"east": east.append(marker)
			_: other.append(marker)
	var result: Array[Marker3D] = []
	var paired := maxi(west.size(), east.size())
	for index in range(paired):
		if index < west.size():
			result.append(west[index])
		if index < east.size():
			result.append(east[index])
	result.append_array(other)
	return result


func _spawn_boss_reinforcement_round(room: DungeonRoom3D, state: Dictionary) -> int:
	var plan := room.boss_reinforcement_plan
	var markers := _boss_reinforcement_marker_cycle(room)
	if markers.is_empty():
		return 0
	var max_alive := maxi(1, int(plan.get("max_reinforcement_alive", 18)))
	var capacity := maxi(0, max_alive - _boss_reinforcement_alive(room.room_id))
	if capacity <= 0:
		return 0
	var round_index := maxi(0, int(state.get("round", 0)))
	var desired := mini(
		maxi(1, int(plan.get("initial_count", 3)) + round_index * int(plan.get("count_step", 1))),
		maxi(1, int(plan.get("max_count_per_round", 8)))
	)
	var count := mini(desired, capacity)
	var floor := maxi(1, visual_theme.difficulty_rank)
	var floor_level := clampi(
		int(float(_record_index(room.room_id)) / maxf(1.0, float(_records.size() - 1)) * 3.0),
		0,
		3
	)
	var configs := _monster_injector.generate_enemies({
		"type": str(plan.get("enemy_request_type", "ambush")),
		"count": count,
		"floor": floor,
		"floor_level": floor_level,
	})
	if configs.is_empty():
		return 0
	count = mini(count, configs.size())
	configs.resize(count)
	var positions: Array = []
	var cursor := maxi(0, int(state.get("cursor", 0)))
	var center := room.boss_spawn_position_world()
	var requested: Array[Vector3] = []
	for index in range(count):
		var marker := markers[(cursor + index) % markers.size()]
		requested.append(room.to_global(Vector3(marker.position.x, 0.0, marker.position.z)))
	var landings: Array[Vector3] = []
	for requested_world in requested:
		var landing := room.resolve_enemy_spawn_position(
			Vector3(requested_world.x, room.global_position.y, requested_world.z)
		)
		if not landing.is_finite():
			return 0
		landings.append(landing)
	if landings.size() != count:
		return 0
	for index in range(count):
		var marker := markers[(cursor + index) % markers.size()]
		var airborne := landings[index] + Vector3.UP * (marker.global_position.y - landings[index].y)
		positions.append(airborne)
		configs[index]["boss_reinforcement_spawned"] = true
		configs[index]["spawn_landing_anchor"] = landings[index]
		configs[index]["persistent_id"] = "%s:boss_reinforcement:%d:%d" % [
			room.room_id, round_index + 1, index,
		]
		configs[index]["spawn_launch_target"] = center
		configs[index]["spawn_launch_speed_mps"] = float(plan.get("launch_speed_mps", 8.5))
		configs[index]["spawn_launch_duration_sec"] = float(plan.get("launch_duration_sec", 0.38))
	for index in count:
		if not _boss_airdrop_geometry_valid(room, configs[index], positions[index]):
			return 0
	state["cursor"] = (cursor + count) % markers.size()
	_reserve_room_spawn(room.room_id, configs, positions)
	return count


## 空投实体仍由Enemy原重力/水平击退移动；只在真实支撑地面上方开通高空起点。
func _boss_airdrop_geometry_valid(room: DungeonRoom3D, config: Dictionary, airborne: Vector3) -> bool:
	var landing: Variant = config.get("spawn_landing_anchor", null)
	if not landing is Vector3 or not airborne.is_finite():
		return false
	# Room 的正式Enemy落点解析同时校验承重面、房边和障碍；Boss空投只复用它的
	# 地面锚点，不把3m空中起点再当作普通地面实体解析。
	var resolved_landing := room.resolve_enemy_spawn_position(landing as Vector3)
	if not resolved_landing.is_finite() or resolved_landing.distance_to(landing as Vector3) > 0.05:
		return false
	if Vector2(airborne.x - resolved_landing.x, airborne.z - resolved_landing.z).length() > 0.01 or airborne.y <= resolved_landing.y:
		return false
	return true


func _on_enemy_health_changed(enemy: Enemy3D, current: int, maximum: int) -> void:
	if _roaming_elite.owns(enemy.enemy_data):
		_roaming_elite.capture_actor(enemy)
		if _runtime_persistence_active:
			BaseManager.queue_runtime_checkpoint("roaming_elite_health")
	if enemy != _active_boss or _boss_bar == null:
		return
	_boss_bar.max_value = maxi(1, maximum)
	_boss_bar.value = current
	if _boss_delayed_bar != null:
		_boss_delayed_bar.max_value = _boss_bar.max_value
	var next_ratio := clampf(float(current) / float(maxi(1, maximum)), 0.0, 1.0)
	if _boss_delayed_bar == null or next_ratio >= _boss_delayed_value:
		_boss_delayed_value = next_ratio
		if _boss_delayed_bar != null:
			_boss_delayed_bar.value = _boss_delayed_value * _boss_delayed_bar.max_value


func _tick_boss_health_bar_delay(delta: float) -> void:
	if _boss_delayed_bar == null or _boss_bar == null:
		return
	var actual_ratio := _boss_bar.value / maxf(1.0, _boss_bar.max_value)
	if _boss_delayed_value <= actual_ratio:
		return
	_boss_delayed_value = move_toward(
		_boss_delayed_value,
		actual_ratio,
		delta * HUD_HEALTH_BAR_DELAY_SPEED
	)
	_boss_delayed_bar.value = _boss_delayed_value * _boss_delayed_bar.max_value


func _show_boss_hud(enemy: Enemy3D) -> void:
	var is_new_boss := enemy != _active_boss
	_active_boss = enemy
	_present_boss_hud(
		"%s  ·  阶段 %d" % [enemy.get_enemy_data().get("name", "废土首领"), enemy.boss_phase],
		enemy.current_hp, enemy.max_hp,
		enemy.monitor_combat == null or enemy.monitor_combat.activation_completed, is_new_boss
	)
	_boss_bar.show()
	_boss_delayed_bar.show()
	var stack := _boss_bar.get_parent() as Control
	stack.custom_minimum_size.y = _hud_int(10)
	var segmented := stack.get_node_or_null("PlatformArmSegments") as Control
	if segmented != null:
		segmented.hide()


func _present_boss_hud(title: String, current: int, maximum: int, shown: bool, reset_delay: bool) -> void:
	if _boss_panel == null:
		# 简约首领条：透明外壳只负责布局，不再使用厚重面板、霓虹边框或投影。
		_boss_panel = _make_bare_hud_panel()
		_boss_panel.name = "BossHUD3D"
		# 2026-10-14 主人：「boss血条放在画面的上面一些，现在还是会遮挡」。
		# 上移 106 → 80（canvas 84.8 → 64.0），给 Boss 本体让出约 21 px。
		# 新位置的下界由**关卡标题带**定：房间行（设计 14..38）与波次行（设计 40..62）
		# 的实底在 canvas ≈49.6，64.0 留出约 14 px 净空 —— 这就是
		# `verify_expedition_monitor_boss_flow` 里那条「位于关卡标题带下方、不发生文字重叠」
		# 断言真正要守的东西（旧阈值 80.0 只是「设计 100」的口径，比标题带实底低 30 px）。
		# 注意这条要跟着 `HUD_UI_SCALE` 一起想：canvas y = 设计 y × HUD_UI_SCALE(0.80)。
		_anchor_control(_boss_panel, 0.5, 0.0, 0.5, 0.0, -340, 80, 340, 134)
		$HUD.add_child(_boss_panel)
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", _hud_int(18))
		margin.add_theme_constant_override("margin_right", _hud_int(18))
		_boss_panel.add_child(margin)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", _hud_int(7))
		margin.add_child(box)
		_boss_label = Label.new()
		_boss_label.name = "BossName"
		_boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_boss_label.add_theme_font_size_override("font_size", _hud_int(21))
		# BOSS 名归到棱镜"危险"语义槽（与 BossPanel 的 danger 线同色），
		# 不再用上一代那层暖白偏粉的手调色。
		_boss_label.add_theme_color_override("font_color", UIPalette.PRISM_DANGER)
		_boss_label.add_theme_color_override("font_outline_color", Color(0.08, 0.01, 0.015, 0.96))
		_boss_label.add_theme_constant_override("outline_size", _hud_int(5))
		var boss_font := UIStyleFactory.make_prism_font(3)
		if boss_font != null:
			_boss_label.add_theme_font_override("font", boss_font)
		box.add_child(_boss_label)
		# 两层叠放：白条追赶真实红条；两者都保留在同一薄条区域内，不增加高度。
		var bar_stack := Control.new()
		bar_stack.name = "BossHealthBarStack"
		bar_stack.custom_minimum_size.y = _hud_int(10)
		box.add_child(bar_stack)
		_boss_delayed_bar = ProgressBar.new()
		_boss_delayed_bar.name = "BossHealthBarDelayed"
		_boss_delayed_bar.show_percentage = false
		_boss_delayed_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_boss_delayed_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var delayed_background := StyleBoxFlat.new()
		delayed_background.bg_color = Color(0.07, 0.025, 0.03, 0.88)
		delayed_background.border_color = Color(1.0, 0.46, 0.42, 0.38)
		delayed_background.set_border_width_all(1)
		delayed_background.set_corner_radius_all(_hud_int(2))
		_boss_delayed_bar.add_theme_stylebox_override("background", delayed_background)
		var delayed_fill := StyleBoxFlat.new()
		delayed_fill.bg_color = HUD_HEALTH_BAR_DELAY_COLOR
		delayed_fill.set_corner_radius_all(_hud_int(2))
		_boss_delayed_bar.add_theme_stylebox_override("fill", delayed_fill)
		bar_stack.add_child(_boss_delayed_bar)
		_boss_bar = ProgressBar.new()
		_boss_bar.name = "BossHealthBar"
		_boss_bar.show_percentage = false
		_boss_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bar_background := StyleBoxFlat.new()
		bar_background.bg_color = Color(0.07, 0.025, 0.03, 0.0)
		bar_background.border_color = Color(1.0, 0.46, 0.42, 0.38)
		bar_background.set_border_width_all(1)
		bar_background.set_corner_radius_all(_hud_int(2))
		_boss_bar.add_theme_stylebox_override("background", bar_background)
		var bar_fill := StyleBoxFlat.new()
		bar_fill.bg_color = Color(0.96, 0.13, 0.17)
		bar_fill.set_corner_radius_all(_hud_int(2))
		_boss_bar.add_theme_stylebox_override("fill", bar_fill)
		bar_stack.add_child(_boss_bar)
	_boss_panel.visible = shown
	_boss_label.text = title
	_boss_bar.max_value = maxi(1, maximum)
	_boss_bar.value = current
	_boss_delayed_bar.max_value = _boss_bar.max_value
	var ratio := clampf(float(current) / float(maxi(1, maximum)), 0.0, 1.0)
	if reset_delay or ratio >= _boss_delayed_value:
		_boss_delayed_value = ratio
		_boss_delayed_bar.value = ratio * _boss_delayed_bar.max_value
	if reset_delay and AudioManager != null:
		AudioManager.play_sfx("boss_intro", -1.5)


func _hide_boss_hud() -> void:
	_active_boss = null
	if _boss_panel != null:
		_boss_panel.visible = false


func _ensure_conditional_extraction(type_id: String, room: DungeonRoom3D, local_position: Vector3) -> ExtractionBeacon3D:
	var existing := _conditional_extractions.get(type_id) as ExtractionBeacon3D
	if existing != null and is_instance_valid(existing):
		existing.set_locked(false)
		return existing
	var duration := 30.0 if type_id == "ELITE_KILL" else 30.0
	var beacon := _create_extraction_beacon(room, type_id, duration, false, local_position)
	_conditional_extractions[type_id] = beacon
	minimap.reveal_room(room.room_id)
	return beacon


func _on_prop_searched(room: DungeonRoom3D, loot_hint: Dictionary) -> void:
	if MonsterAIManager != null:
		MonsterAIManager.broadcast_sound_stimulus(
			loot_hint.get("sound_position", room.global_position) as Vector3,
			8.0,
			"container_open",
			player
		)
	if _map_fate_triggers != null:
		_map_fate_triggers.on_container_opened(str(loot_hint.get("size_class", "crate")))
	var size_class := str(loot_hint.get("size_class", "medium"))
	var container_type := "crate" if size_class == "small" else "locker" if size_class == "medium" else "hidden_cache"
	var reward_floor := maxi(1, visual_theme.difficulty_rank)
	var event_id := "search:%s:%s" % [room.room_id, str(loot_hint.get("prop_id", "unknown"))]
	var report := _reward_coordinator.resolve_search(
		room.reward_plan,
		"scavenge_floor_%d" % mini(5, reward_floor),
		reward_floor,
		event_id
	)
	if not bool(report.get("ok", false)):
		push_warning("[Dungeon3D] Search reward resolution failed (%s): %s" % [
			event_id, str(report.get("errors", []))
		])
		status_label.text = "搜索失败 · 奖励配置无效"
		return
	var candidates := _ground_reward_candidates(report.get("grants", []))
	if _extra_loot_next_chest_count > 0:
		var ranked: Array[Dictionary] = []
		ranked.append_array(candidates)
		for _extra_index in range(_extra_loot_next_chest_count):
			var extra_report := _reward_coordinator.resolve_search(
				room.reward_plan,
				"scavenge_floor_%d" % mini(5, reward_floor),
				reward_floor,
				"%s:extra:%d" % [event_id, _extra_index]
			)
			var extra := _ground_reward_candidates(extra_report.get("grants", []))
			if not extra.is_empty():
				ranked.append(extra[0])
		if not ranked.is_empty():
			ranked.sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool:
					return _fate_rarity_rank(a.get("item", {}) as Dictionary) > _fate_rarity_rank(b.get("item", {}) as Dictionary)
			)
			candidates = [ranked[0]]
		_extra_loot_next_chest_count = 0
	if candidates.is_empty():
		status_label.text = "容器为空"
		return
	var selected := (candidates[0].get("grant", {}) as Dictionary).duplicate(true)
	if str(selected.get("kind", "")) == "currency":
		selected["amount"] = 1
	else:
		selected["count"] = 1
		var item := selected.get("item", {}) as Dictionary
		_apply_fate_item_quality(item, _next_chest_quality_boost, _next_chest_max_rarity)
		item["fate_rarity_cap"] = _next_chest_max_rarity
	_next_chest_quality_boost = 0
	_next_chest_max_rarity = ""
	var delivery := _deliver_ground_rewards(
		room, [selected], player.global_position + player.aim_direction * 1.2, event_id
	)
	status_label.text = (
		"搜索完成 · 1 件物资落地"
		if not (delivery.get("granted", []) as Array).is_empty()
		else "搜索完成 · 物资落地失败"
	)


## 关卡装配器的窄接缝；通用层不识别剧情、地图 ID 或永久钥匙。
func _configure_story_enemy(_enemy: Enemy3D) -> void:
	pass


func _story_chest_claim(_room: DungeonRoom3D, _chest: TreasureChest3D) -> Dictionary:
	return {"success": true, "applicable": false}


func _prepare_story_boss_chest_config(_room: DungeonRoom3D, config: Dictionary) -> Dictionary:
	return config


## 宝箱只散落奖励，不直接购卡。奖励先冻结进房间账，再认领箱子；
## 抖动、回正、蓄力后，在 get_open_burst_delay() 的爆点统一落地。
## 动画中切房/保存保留 pending，重入补发；命运卡必须主动交互专用掉落物。
func _on_chest_open_requested(room: DungeonRoom3D, chest: TreasureChest3D) -> void:
	if room == null or chest == null or not is_instance_valid(chest):
		return
	if chest.is_opened() or _completed or _is_player_dead():
		return
	var prepared := _prepare_story_boss_chest_config(room, chest.get_reward_config())
	chest.mimic = bool(prepared.get("mimic", chest.mimic))
	var empty_fixed_chest := chest.has_explicit_grants() and chest.get_explicit_grants().is_empty()
	if empty_fixed_chest:
		chest.mimic = false
	if chest.mimic:
		# 拟态：箱子变怪，物资挂在那只怪肚子里（击杀才掉）。**不要在这里弹购买界面** ——
		# 玩家正要打怪，全屏模态会把战斗直接卡在背后。
		_reveal_chest_mimic(room, chest)
		return

	# —— 按下 E 的当帧：先认领 + 冻结奖励 + 给一句"正在开"的即时回应 ——
	# 抽奖、坐标、文案全部先记入房间 detail 账：await 期间箱子可能被流送卸载，
	# 奖励仍能从房间账补发，且不会重新抽表。
	var grants := _resolve_chest_grants(room, chest)
	var chest_id := chest.chest_id
	var burst_origin := chest.global_position + Vector3(0, 0.4, 0)
	var burst_delay := chest.get_open_burst_delay()
	if grants.is_empty() and not empty_fixed_chest:
		status_label.text = "宝箱奖励暂不可用 · 宝箱保留"
		return
	var previous_pending := room.get_pending_chest_grants()
	room.set_pending_chest_grants(chest_id, {
		"grants": grants.duplicate(true),
		"position": [burst_origin.x, burst_origin.y, burst_origin.z],
		"status": "frozen",
	})
	# 剧情领取用「已开 + pending」预览账原子写盘，成功才开动画/发 opened。
	# 失败时箱体尚未提交，只撤销刚冻结的 pending，不会消耗箱子或发出普通物资。
	var story_claim := _story_chest_claim(room, chest)
	if not bool(story_claim.get("success", false)):
		room.apply_runtime_detail_state({"pending_chest_grants": previous_pending})
		_capture_room_runtime_state(room.room_id)
		status_label.text = "主线领取保存失败 · 宝箱与奖励保留，请重试"
		return
	chest.commit_opened()
	var after_commit: Callable = story_claim.get("after_commit", Callable())
	if after_commit.is_valid():
		after_commit.call()
	_queue_runtime_autosave("chest_rewards_frozen")
	if _map_fate_triggers != null:
		# 宝箱算一次"容器开启"。给独立的 size_class 值，方便将来按箱/罐分别计数：
		# 传 "crate" 会让宝箱与普通箱子混在一起，统计再也分不开。
		_map_fate_triggers.on_container_opened("treasure_chest")
	status_label.text = "宝箱开启中…"

	# —— 等「砰」——
	# `process_always = false`：暂停时计时器与开箱剪辑一起停。房间仍持有冻结奖励，
	# 不能直接等一个可能随流送卸载而消失的宝箱节点信号。
	await get_tree().create_timer(burst_delay, false).timeout

	# 动画期间玩家可能撤离/死亡/切场景。掉落无处可落时如实吼一声，
	# 不能静默 —— 否则这只箱子的收益就凭空消失了。
	if not is_inside_tree() or not is_instance_valid(room):
		push_warning(
			"[Dungeon3D] 宝箱「%s」的开箱结算被打断（房间已卸载），%d 件箱内物资没有落地"
			% [chest_id, grants.size()]
		)
		return

	var delivered := _deliver_pending_chest_grants(room, chest_id, grants, burst_origin)
	if delivered < grants.size():
		status_label.text = "宝箱开启中 · 奖励已记账，稍后补发"
		return
	# 「砰」的触觉：音效之外再给一次短促的镜头冲击。
	# 时长取 `TreasureChest3D.BURST_SECONDS`，**不传 0.5**：弹开只有 0.14s，
	# 拖 0.5s 会读成"地震"而不是"箱子弹开"。
	# 减少动效时整段跳过（前庭刺激，同 `_animate_fate_overlay_exit` 的口径）。
	if (
		player != null
		and is_instance_valid(player)
		and player.camera_feedback != null
		and not bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	):
		player.camera_feedback.request_environment_impact(
			CHEST_BURST_CAMERA_STRENGTH, TreasureChest3D.BURST_SECONDS
		)

	status_label.text = "宝箱开启 · 无可领取物资" if empty_fixed_chest else "宝箱开启 · %d 件物资散落，命运卡需主动交互" % delivered
	_queue_runtime_autosave("chest_rewards_landed")


func _deliver_pending_chest_grants(
	room: DungeonRoom3D, chest_id: String, grants: Array, origin: Vector3
) -> int:
	if room == null or chest_id.is_empty():
		return 0
	var pending := room.get_pending_chest_grants()
	var state := (pending.get(chest_id, {}) as Dictionary).duplicate(true)
	# 已清账即已交付；旧协程/重复回调不能用参数里的副本重新发奖。
	if state.is_empty() or str(state.get("status", "frozen")) == "mimic_alive":
		return 0
	if room.room_id != _current_room_id:
		return 0
	var remaining := ItemRegistry.without_retired_items(state.get("grants", []))
	if remaining.is_empty():
		room.clear_pending_chest_grants(chest_id)
		return 0
	var delivery := _deliver_ground_rewards(
		room,
		remaining,
		origin,
		"chest:%s:%s" % [room.room_id, chest_id],
		true,
		0.0,
		{
			"mode": "chest_arc",
			"origin": origin,
			"chest_id": chest_id,
		}
	)
	var rejected := (delivery.get("rejected", []) as Array).duplicate(true)
	if rejected.is_empty():
		room.clear_pending_chest_grants(chest_id)
	else:
		state["grants"] = rejected
		room.set_pending_chest_grants(chest_id, state)
	return (delivery.get("granted", []) as Array).size()


## 开箱不再安排购卡弹窗；后续由专用掉落物主动请求。
## 开箱「砰」的镜头冲击强度（0~1，`PlayerCameraFeedback3D` 会乘 0.035 得到米数）。
## 0.62 ⇒ 约 2.2cm 位移：够让画面"顿"一下，又不至于让人以为在挨打（挨打是 11~19cm）。
const CHEST_BURST_CAMERA_STRENGTH := 0.62


## 拟态刷怪的最小离玩家距离。开箱那一刻玩家就贴在箱子前，直接在箱子位置刷怪
## 会让怪与玩家重叠 —— 接触伤害在同帧结算，玩家连后撤的机会都没有。
const CHEST_MIMIC_MIN_SPAWN_DISTANCE_M := 3.0


## 宝箱拟态现形（2026-10-30 接回）。
##
## 与普通开箱只差两处：**箱子消失**、**奖励改成击杀后才掉**。
## 这正是这条机制的全部恶意：宝箱房里那只箱子可能不是箱子，而你按 E 的时候无从分辨。
## （2026-11-05 起开箱不再消耗钥匙，所以「钥匙白花」的痛感换成「白跑一趟」：
## 箱子没了、物资在那只怪肚子里，击杀才拿得到。）
func _reveal_chest_mimic(room: DungeonRoom3D, chest: TreasureChest3D) -> void:
	if room == null or chest == null:
		return
	var kind := str(chest.mimic_monster_kind)
	if kind == "egt_mimic" and chest.body_overlaps_player(player, chest.global_rotation.y):
		status_label.text = "请离开箱体后再开启"
		return
	var grants := _resolve_chest_grants(room, chest)
	if grants.is_empty():
		status_label.text = "宝箱奖励暂不可用 · 宝箱保留"
		return
	var base_type: Dictionary = MonsterInjector.BASE_ENEMY_TYPES.get(kind, {})
	if base_type.is_empty():
		# 箱子已经没了、物资也没落地。必须吼出来 —— 否则表现是「开了个空箱」，
		# 排查时会被当成随机 bug。
		push_error(
			"[Dungeon3D] 宝箱拟态：未知怪物 kind『%s』（%s/%s），本箱无补偿"
			% [kind, room.room_id, chest.chest_id]
		)
		status_label.text = "宝箱开启 · 箱内为空"
		return
	var presentation: Dictionary = MonsterInjector.ENEMY_PRESENTATION.get(kind, {})
	var config := {
		"enemy_type": kind,
		"name": str(base_type.get("name", kind)),
		"emoji": str(presentation.get("emoji", "\u5c38")),
		"hp": int(base_type.get("hp_base", 20)),
		"max_hp": int(base_type.get("hp_base", 20)),
		"damage": int(base_type.get("damage_base", 5)),
		"speed": float(base_type.get("speed", 60.0)),
		"persistent_id": "chest_mimic:%s:%s" % [room.room_id, chest.chest_id],
		"chest_mimic": true,
		"chest_id": chest.chest_id,
		"counts_for_room_clear": false,
	}
	var before: Array = (_enemy_nodes_by_room.get(room.room_id, []) as Array).duplicate()
	var use_chest_body := kind == "egt_mimic"
	var spawn_point := chest.global_position if use_chest_body else _chest_mimic_spawn_position(room, chest)
	var spawned := _spawn_enemy_batch(room, [config], true, false, [spawn_point])
	var mimicked: Enemy3D = null
	for value in _enemy_nodes_by_room.get(room.room_id, []):
		if before.has(value):
			continue
		if is_instance_valid(value) and value is Enemy3D:
			mimicked = value as Enemy3D
			break
	if spawned <= 0 or mimicked == null:
		push_error(
			"[Dungeon3D] 宝箱拟态生成失败（%s/%s，spawned=%d）—— 箱子已消失，箱内物资丢失"
			% [room.room_id, chest.chest_id, spawned]
		)
		status_label.text = "宝箱开启 · 箱内为空"
		return
	# 先成功生成，再认领箱子。冻结奖励由房间持有，敌人存档只需稳定 chest_id。
	var origin := chest.global_position + Vector3.UP * 0.4
	room.set_pending_chest_grants(chest.chest_id, {
		"grants": grants.duplicate(true),
		"position": [origin.x, origin.y, origin.z],
		"status": "mimic_alive",
	})
	if use_chest_body:
		var yaw := chest.global_rotation.y
		var model := chest.commit_mimic_reveal(true)
		# 独立盐只选演出分支，不推进奖励 RNG，也不写新存档字段。
		var direct := posmod(("mimic_open:%d:%s:%s" % [run_seed, room.room_id, chest.chest_id]).hash(), 2) == 0
		if direct and is_instance_valid(player):
			var offset := player.global_position - spawn_point
			# 斜角贴边开箱时，转向后的盒角也不能扫进玩家。
			var pounce_yaw := atan2(offset.x, offset.z)
			direct = not chest.body_overlaps_player(player, pounce_yaw)
		mimicked.activate_chest_mimic(model, chest.chest_tier, player, direct, yaw)
	else:
		chest.commit_mimic_reveal()
		mimicked.reveal_disguise_now()
	if _map_fate_triggers != null:
		_map_fate_triggers.on_container_opened("treasure_chest")
	mimicked.set_meta("chest_mimic", true)
	mimicked.set_meta("chest_id", chest.chest_id)
	_queue_runtime_autosave("chest_mimic_revealed")
	status_label.text = "宝箱是拟态！击破它才能拿回箱内物资"


## 拟态的落点：箱子的位置，但**必须推开玩家**。
func _chest_mimic_spawn_position(room: DungeonRoom3D, chest: TreasureChest3D) -> Vector3:
	var floor_y := float(room.get_meta("walk_surface_y_m", 0.0))
	var point := chest.global_position
	point.y = floor_y
	if player != null and is_instance_valid(player):
		var away := point - player.global_position
		away.y = 0.0
		if away.length() < CHEST_MIMIC_MIN_SPAWN_DISTANCE_M:
			away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
			point = player.global_position + away * CHEST_MIMIC_MIN_SPAWN_DISTANCE_M
			point.y = floor_y
	# 夹进房间。箱子本来就在房里，这一句只是保险 —— 但少它就是「怪刷在墙外」。
	var half := room.get_dimensions() * 0.5
	var local := room.global_transform.affine_inverse() * point
	local.x = clampf(local.x, -half.x + 1.2, half.x - 1.2)
	local.z = clampf(local.z, -half.y + 1.2, half.y - 1.2)
	var resolved := room.global_transform * local
	resolved.y = floor_y
	return resolved


## 兼容只保留 persistent_id 的旧拟态快照；不重新抽奖，奖励仍以房间 pending 账为准。
func _restore_chest_mimic_identity(config: Dictionary, persistent_id: String, room_id: String) -> void:
	var prefix := "chest_mimic:%s:" % room_id
	if not bool(config.get("chest_mimic", false)) and not persistent_id.begins_with(prefix):
		return
	config["chest_mimic"] = true
	config["counts_for_room_clear"] = false
	config["persistent_id"] = persistent_id
	if str(config.get("chest_id", "")).is_empty() and persistent_id.begins_with(prefix):
		config["chest_id"] = persistent_id.trim_prefix(prefix)
	if str(config.get("enemy_type", "")).is_empty():
		config["enemy_type"] = "egt_mimic"


func _prepare_restored_mimic_visual(enemy: Enemy3D, room: DungeonRoom3D) -> void:
	if enemy.chest_mimic_combat == null:
		return
	var chest_id := str(enemy.enemy_data.get("chest_id", ""))
	var chest := room.find_chest_by_id(chest_id)
	var tier := chest.chest_tier if is_instance_valid(chest) else "normal"
	if not is_instance_valid(chest):
		for placement in room.chest_placements:
			if str(placement.get("id", "")) == chest_id:
				tier = str(placement.get("chest_tier", "normal"))
				break
	enemy.prepare_restored_chest_mimic(tier)


## 拟态被击杀：把开箱时抽好的那份物资（含命运卡凭据）散落到世界。
##
## 为什么不在开箱时就给：那样「箱子是拟态」就只是多打一只怪，风险与回报无关。
## 现在的结构是「物资在那只怪肚子里」—— 它跑掉/被卡掉，这一箱就真的没了。
func _deliver_chest_mimic_loot(room: DungeonRoom3D, enemy: Enemy3D) -> void:
	var chest_id := str(enemy.enemy_data.get("chest_id", enemy.get_meta("chest_id", "")))
	if chest_id.is_empty():
		return
	var state := (room.get_pending_chest_grants().get(chest_id, {}) as Dictionary).duplicate(true)
	if state.is_empty():
		return
	var origin := enemy.global_position + Vector3.UP * 0.4
	state["status"] = "frozen"
	state["position"] = [origin.x, origin.y, origin.z]
	room.set_pending_chest_grants(chest_id, state)
	var delivered := _deliver_pending_chest_grants(room, chest_id, state.get("grants", []), origin)
	status_label.text = "拟态击破 · %d 件物资落地，命运卡需主动交互" % delivered
	_queue_runtime_autosave("chest_mimic_rewards_landed")


## 两档规则只由独立服务解析，品质加成不作用于命运卡世界凭据。
func _resolve_chest_grants(room: DungeonRoom3D, chest: TreasureChest3D) -> Array:
	# 明确清单优先：基地救援箱装的是「上一局捞回来的东西」，不是任何一张掉落表能表达的。
	# 这条路**不套命运品质加成** —— 清单里的每一件都该原样还给玩家，
	# 随机提升稀有度会让"捡回来的还是原来那把枪"这句话不成立。
	if chest.has_explicit_grants():
		return chest.get_explicit_grants()
	var report := CHEST_REWARD_SERVICE_SCRIPT.resolve(
		chest.get_reward_config(), run_seed, room.room_id, maxi(1, visual_theme.difficulty_rank), _run_id
	)
	if not bool(report.get("ok", false)):
		push_warning("[Dungeon3D] Chest reward resolution failed: %s" % str(report.get("errors", [])))
		return []
	var grants := ItemRegistry.without_retired_items((report.get("grants", []) as Array))
	for grant: Dictionary in grants:
		var item := grant.get("item", {}) as Dictionary
		if not FATE_CARD_DROP_SCRIPT.is_fate_pickup_data(item):
			_apply_fate_item_quality(item, chest.quality_tier(), "")
	return grants


## 只补发账里尚未落地的奖励；活着的拟态仍持有自己的奖励，不因进房提前兑现。
func _resume_pending_chest_grants(room: DungeonRoom3D) -> void:
	if room == null or room.room_id != _current_room_id:
		return
	for chest_id: String in room.get_pending_chest_grants():
		var state := room.get_pending_chest_grants()[chest_id] as Dictionary
		if str(state.get("status", "frozen")) == "mimic_alive":
			continue
		var point: Array = state.get("position", [])
		var origin := room.global_position
		if point.size() >= 3:
			origin = Vector3(float(point[0]), float(point[1]), float(point[2]))
		_deliver_pending_chest_grants(room, chest_id, state.get("grants", []), origin)


const FATE_RARITIES := ["common", "uncommon", "rare", "epic", "legendary"]


func _fate_rarity_rank(item: Dictionary) -> int:
	return maxi(0, FATE_RARITIES.find(str(item.get("rarity", "common")).to_lower()))


func _apply_fate_item_quality(item: Dictionary, tiers: int, cap: String = "") -> void:
	if item.is_empty() or str(item.get("type", "")) == "currency":
		return
	var rank := clampi(_fate_rarity_rank(item) + tiers, 0, FATE_RARITIES.size() - 1)
	if not cap.is_empty():
		rank = mini(rank, maxi(0, FATE_RARITIES.find(cap.to_lower())))
	item["rarity"] = FATE_RARITIES[rank]
	if item.get("weapon_instance") is Dictionary:
		(item["weapon_instance"] as Dictionary)["rarity"] = item["rarity"]


## 候选按物品实际稀有度排序，池档位不等同于品质。
func _ground_reward_candidates(grants: Array) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for value in ItemRegistry.without_retired_items(grants):
		if not value is Dictionary:
			continue
		var item := REWARD_SINK_SCRIPT.materialize_ground_items([value])
		if item.size() == 1:
			candidates.append({"grant": (value as Dictionary).duplicate(true), "item": item[0]})
	return candidates


## —— 易碎陈设破碎掉币：掷骰与发放（设计 r7）——
##
## 触发源是 `DungeonRoom3D.clutter_broken`，只在 `shatter()` 成功那一次发；
## `restore_broken()` 刻意不发信号，所以读档/流送重建不会重掷 —— 这条不靠注释保证，
## 由 `tests/verification/probe_clutter_coin_drop.tscn` 的 B2 断言盯着。
func _on_clutter_broken(room: DungeonRoom3D, world_position: Vector3, clutter_id: String) -> void:
	if room == null or not is_instance_valid(room) or clutter_id.is_empty():
		return
	var settings := _clutter_coin_settings(room)
	var drop := resolve_clutter_coin_drop(
		clutter_coin_seed(clutter_id),
		float(settings["chance"]), int(settings["min"]), int(settings["max"])
	)
	var dropped := false
	if bool(drop.get("hit", false)) and int(drop.get("amount", 0)) > 0:
		# 零金币房不产出：命卡诅咒写的是「这房间没有金币」，掉落口开例外会让诅咒不可信。
		# 注意仍要记 `coin_dropped=false` —— 否则事后分不清「没命中」和「被诅咒吞掉」。
		if not bool(_room_zero_currency.get(room.room_id, false)):
			var origin := world_position + clutter_coin_planar_offset(clutter_id)
			var delivery := _deliver_ground_rewards(
				room,
				[{"kind": "currency", "amount": int(drop["amount"])}],
				origin,
				"clutter:%s" % clutter_id,
				false,
				float(settings["lockout"])
			)
			dropped = not (delivery.get("granted", []) as Array).is_empty()
	room.note_clutter_coin_dropped(clutter_id, dropped)


## 掉率 / 区间 / 拾取锁的能力级覆盖。缺省值只在本文件顶部有真源，
## 关卡通过 `interactive_clutter` 段覆盖即可，**不按关卡 ID 分支**。
func _clutter_coin_settings(room: DungeonRoom3D) -> Dictionary:
	var plan: Dictionary = room.interactive_clutter_plan if room != null else {}
	var min_amount := maxi(1, int(plan.get("coin_drop_min", CLUTTER_COIN_DROP_MIN)))
	var max_amount := maxi(
		min_amount, int(plan.get("coin_drop_max", CLUTTER_COIN_DROP_MAX))
	)
	return {
		"chance": clampf(
			float(plan.get("coin_drop_chance", CLUTTER_COIN_DROP_CHANCE)), 0.0, 1.0
		),
		"min": min_amount,
		"max": max_amount,
		"lockout": maxf(
			0.0, float(plan.get("coin_pickup_lockout_s", CLUTTER_COIN_PICKUP_LOCKOUT_S))
		),
	}


## 本件的掷骰种子。与 `RuntimeRewardCoordinator` 同一口径（run_seed + 事件名 + id）。
func clutter_coin_seed(clutter_id: String) -> int:
	return hash("%d|clutter_coin|%s" % [run_seed, clutter_id])


## 纯函数：给定种子与参数，返回 `{hit, roll, amount}`。
## ⛔ 不用 `randi()` / `randf()` —— 吃掉全局随机流会让怪物掉落与房间撒点的
## 既有序列整体漂移，表现为「只加了个掉币，别处数值却变了」。
## 做成 static 是为了让探针能直接复算期望值，不必搭一整个关卡。
static func resolve_clutter_coin_drop(
	seed_value: int, chance: float, min_amount: int, max_amount: int
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var roll := rng.randf()
	var hit := roll < clampf(chance, 0.0, 1.0)
	var amount := 0
	if hit:
		amount = rng.randi_range(min_amount, maxi(min_amount, max_amount))
	return {"hit": hit, "roll": roll, "amount": amount}


## 「原地」的水平偏移：确定性黄金角派生，半径 ≤ `CLUTTER_COIN_OFFSET_RADIUS_M`。
## 不读件数、不按 index 分布 —— 这不是散布。
static func clutter_coin_planar_offset(
	clutter_id: String, radius: float = CLUTTER_COIN_OFFSET_RADIUS_M
) -> Vector3:
	var raw := absi(hash("clutter_coin_offset|" + clutter_id))
	var angle := float(raw % 62832) / 10000.0
	var unit := float((raw / 7) % 1000) / 1000.0
	var distance := radius * (0.35 + 0.65 * unit)
	return Vector3(cos(angle), 0.0, sin(angle)) * distance


## 唯一的一次性地面发放回调：场景负责房间/落点，Sink 负责结果账。
##
## `spread` / `pickup_delay_after_spawn` 是 2026-11-02 新增的可选参数（破碎掉币用）：
## 前者关掉「按第几件散布」（金币要落在破碎点原地），后者让金币落地后还锁一小段。
## 既有调用方（剧情 / 宝箱 / 击杀）不传即默认 `spread=true` / 延迟 0.0，行为逐帧不变。
func _deliver_ground_rewards(
	room: DungeonRoom3D, grants: Array, origin: Vector3, context: String,
	spread: bool = true, pickup_delay_after_spawn: float = 0.0,
	presentation_context: Dictionary = {}
) -> Dictionary:
	var adjusted: Array = []
	for value in ItemRegistry.without_retired_items(grants):
		var grant := (value as Dictionary).duplicate(true)
		if str(grant.get("kind", "")) == "currency":
			if room != null and bool(_room_zero_currency.get(room.room_id, false)):
				continue
			var multiplier := float(_room_currency_multipliers.get(room.room_id, 1.0)) if room != null else 1.0
			grant["amount"] = maxi(0, int(round(float(grant.get("amount", 0)) * multiplier)))
			if int(grant["amount"]) <= 0:
				continue
		adjusted.append(grant)
	var delivery := REWARD_SINK_SCRIPT.apply_ground(
		adjusted, func(items: Array) -> int:
			for item in items:
				if str(item.get("type", "")) == "currency":
					continue
				var tiers := 0
				for rule in _fate_drop_quality_rules:
					rule["count"] = int(rule["count"]) + 1
					if int(rule["count"]) % int(rule["every"]) == 0:
						tiers += int(rule["tiers"])
				_apply_fate_item_quality(item, tiers, str(item.get("fate_rarity_cap", "")))
			return _spawn_loot_items(
				room, items, origin, 0.0, spread, pickup_delay_after_spawn, presentation_context
			)
	)
	var rejected := delivery.get("rejected", []) as Array
	if not rejected.is_empty():
		push_warning("[Dungeon3D] Ground reward rejected (%s): %d/%d" % [context, rejected.size(), grants.size()])
	return delivery


## 已持有角色牌的二级奖励也只产出世界凭据，不扣钱、不抽卡、不打开模态。
func spawn_character_fate_pickups(requests: Array) -> Dictionary:
	var report := {"granted": [], "deferred": [], "rejected": [], "duplicate": []}
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null:
		room = _secret_branch_room_ids.get(_current_room_id) as DungeonRoom3D
	for value in requests:
		if not value is Dictionary:
			report["rejected"].append(value)
			continue
		var request := (value as Dictionary).duplicate(true)
		var reward_id := str(request.get("reward_id", ""))
		var request_id := str(request.get("request_id", reward_id))
		if str(request.get("kind", "")) != "fate_pickup" or reward_id.is_empty() or request_id.is_empty():
			report["rejected"].append(request)
			continue
		if room == null or not is_instance_valid(player):
			var unavailable_id := "pending:%s" % request_id
			if _character_fate_delivery.has(unavailable_id):
				report["duplicate"].append(request)
				continue
			_character_fate_delivery[unavailable_id] = {
				"request": request,
				"room_id": _current_room_id,
				"currency_cost": int(request.get("currency_cost", 0)),
				"status": "pending",
			}
			report["deferred"].append(request)
			continue
		var pickup_id := "character:%s:%s" % [room.room_id, request_id]
		if _character_fate_delivery.has(pickup_id):
			report["duplicate"].append(request)
			continue
		var pending_id := "pending:%s" % request_id
		if _character_fate_delivery.has(pending_id):
			var pending_record := (_character_fate_delivery[pending_id] as Dictionary).duplicate(true)
			pending_record["room_id"] = room.room_id
			_character_fate_delivery.erase(pending_id)
			_character_fate_delivery[pickup_id] = pending_record
			var pending_delivery := _deliver_character_fate_request(pickup_id, room)
			for key in ["granted", "deferred", "rejected"]:
				(report[key] as Array).append_array(pending_delivery.get(key, []))
			continue
		_character_fate_delivery[pickup_id] = {
			"request": request,
			"room_id": room.room_id,
			"currency_cost": int(request.get("currency_cost", 0)),
			"status": "pending",
		}
		var delivery := _deliver_character_fate_request(pickup_id, room)
		for key in ["granted", "deferred", "rejected"]:
			(report[key] as Array).append_array(delivery.get(key, []))
	return report


func _deliver_character_fate_request(pickup_id: String, room: DungeonRoom3D) -> Dictionary:
	var report := {"granted": [], "deferred": [], "rejected": []}
	if not _character_fate_delivery.has(pickup_id) or room == null or not is_instance_valid(player):
		return {"deferred": [_character_fate_delivery.get(pickup_id, {}).get("request", {})]}
	var record := _character_fate_delivery[pickup_id] as Dictionary
	if str(record.get("status", "pending")) != "pending":
		return report
	var request := record.get("request", {}) as Dictionary
	var item := ItemRegistry.get_instance().get_item("item_fate_card_drop").duplicate(true)
	item["fate_pickup_id"] = pickup_id
	item["fate_source"] = "character_reward"
	item["source_room_id"] = room.room_id
	item["currency_cost"] = int(record.get("currency_cost", 0))
	item["fate_source_metadata"] = {
		"request_id": str(request.get("request_id", request.get("reward_id", ""))),
		"reward_id": str(request.get("reward_id", "")),
		"currency_cost": int(record.get("currency_cost", 0)),
		"source_room_id": room.room_id,
	}
	var grant := {"kind": "item", "item_id": "item_fate_card_drop", "item": item, "count": 1}
	var delivery := _deliver_ground_rewards(room, [grant], player.global_position, "character_fate_pickup")
	if (delivery.get("granted", []) as Array).size() == 1:
		record["status"] = "landed"
		_character_fate_delivery[pickup_id] = record
		report["granted"].append(request)
	else:
		report["deferred"].append(request)
	return report


func _retry_pending_character_fate_pickups(room_id: String) -> void:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null:
		room = _secret_branch_room_ids.get(room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(player):
		return
	var landed := false
	for pickup_id in _character_fate_delivery.keys():
		var record := _character_fate_delivery[pickup_id] as Dictionary
		if str(record.get("room_id", "")) != room_id or str(record.get("status", "pending")) != "pending":
			continue
		var result := _deliver_character_fate_request(str(pickup_id), room)
		if not (result.get("granted", []) as Array).is_empty():
			landed = true
	if landed:
		_queue_runtime_autosave("character_fate_pickup_retry")


func _export_character_fate_delivery_snapshot() -> Dictionary:
	return {"version": 1, "entries": _character_fate_delivery.duplicate(true)}


func _import_character_fate_delivery_snapshot(value: Variant) -> bool:
	if not value is Dictionary or int((value as Dictionary).get("version", 0)) != 1:
		return false
	var entries: Variant = (value as Dictionary).get("entries", {})
	if not entries is Dictionary:
		return false
	_character_fate_delivery = (entries as Dictionary).duplicate(true)
	return true


## 世界掉落唯一构造口；生成和恢复共用，防止命运凭据读档后降级为自动拾取物。
func _create_ground_pickup(item: Dictionary) -> GroundLootPickup3D:
	if ItemRegistry.is_retired_item_entry(item):
		return null
	var pickup: GroundLootPickup3D
	if FATE_CARD_DROP_SCRIPT.is_fate_pickup_data(item):
		if str(item.get("fate_pickup_id", "")).is_empty():
			return null
		pickup = FATE_CARD_DROP_SCRIPT.new() as GroundLootPickup3D
		pickup.set("interaction_handler", Callable(self, "_on_fate_pickup_interacted"))
	else:
		pickup = GROUND_LOOT_SCRIPT.new() as GroundLootPickup3D
		pickup.pickup_requested.connect(_on_ground_loot_requested)
	pickup.configure(item, ItemModelFactory3D.get_item_color(item))
	# 武器规范化会删宿主字段；所有创建入口（含读档）都必须保留地面拾取策略。
	if bool(item.get("narrative_auto_equip", false)) and str(item.get("type", "")) == "weapon":
		pickup.item_data["narrative_auto_equip"] = true
	return pickup


func _on_fate_pickup_interacted(pickup: GroundLootPickup3D) -> bool:
	if pickup == null or not is_instance_valid(pickup) or not pickup.is_inside_tree():
		return false
	if not FATE_CARD_DROP_SCRIPT.is_fate_pickup_data(pickup.item_data) or not pickup.requires_manual_interaction():
		return false
	if not pickup.is_pickup_available() or pickup.is_queued_for_deletion():
		return false
	if player == null or not is_instance_valid(player) or player.current_hp <= 0:
		return false
	if get_tree().paused or player.input_locked or _has_exclusive_modal() or _fate_overlay_closing:
		return false
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null:
		room = _secret_branch_room_ids.get(_current_room_id) as DungeonRoom3D
	if room == null or not room.is_ancestor_of(pickup):
		return false
	if str(pickup.item_data.get("source_room_id", "")) != room.room_id:
		return false
	var offset := player.global_position - pickup.global_position
	offset.y = 0.0
	if offset.length() > pickup.get_pickup_distance_m():
		return false
	var pickup_id := str(pickup.item_data.get("fate_pickup_id", ""))
	if pickup_id.is_empty() or _fate_pickup_claimed.has(pickup_id):
		return false
	# 创建成功后才认领，整个过程不 await；存档不能落在凭据/offer半交接状态。
	if not _show_door_fate_choices("pickup", pickup_id, pickup.item_data):
		return false
	_fate_pickup_claimed[pickup_id] = true
	pickup.accept_pickup(player)
	_queue_runtime_autosave("fate_pickup_offer_opened")
	if is_instance_valid(_fate_tutorial):
		_fate_tutorial.call("notify_offer_open", pickup_id, _fate_door_offer_id)
	return true


## `spread`：是否按「第几件」做确定性散布（多件掉落才需要，避免叠在一起）。
## 单件、且落点要被别处（如剧本的朝向目标点）精确引用时传 `false` ——
## 散布在 index=0 时也至少有 `LOOT_SCATTER_MIN_RADIUS_M` 的偏移，
## 会让「指那个常量点」与「枪实际在哪」对不上（2026-09-22 开场那把枪）。
## 散开范围与曲线见 `loot_scatter_half_extent_m`；落点仍逐件过贴地校位 + 净空校验，
## 目的是「散得开」，不是「散进墙里」。
## `pickup_delay_after_spawn`：落地动画结束**之后**再锁多久（秒）。0 = 不额外锁。
## 破碎掉币传 0.5，让玩家撞碎的罐子里的金币先在地上躺一会儿再被吸走；
## 其余来源（击杀 / 宝箱 / 剧情）保持 0.0，手感与既有验收基线零变化。
## `presentation_context.mode == "chest_arc"` 时改用**箱外环带**散布（见 `_build_chest_spawn_positions`）：
## 奖励落在箱体周围 1.75~3.80m 的环上，而不是全堆在箱子的绿框里。
## 缺省空字典 ⇒ 走原来的方形小散布，其他调用方行为逐帧不变。
func _spawn_loot_items(
	room: DungeonRoom3D,
	items: Array,
	world_position: Vector3,
	pickup_grace_seconds: float = 0.0,
	spread: bool = true,
	pickup_delay_after_spawn: float = 0.0,
	presentation_context: Dictionary = {}
) -> int:
	if room == null or not is_instance_valid(room):
		return 0
	var spawned := 0
	var chest_arc := str(presentation_context.get("mode", "")) == "chest_arc"
	var scatter_max_radius := _loot_scatter_max_radius(room, items.size())
	var chest_positions: Array = []
	if chest_arc:
		chest_positions = _build_chest_spawn_positions(
			room,
			world_position,
			items.size(),
			str(presentation_context.get("chest_id", ""))
		)
	for index in range(items.size()):
		var item_value: Variant = items[index]
		if not item_value is Dictionary:
			push_warning("[Dungeon3D] Ignored non-dictionary loot entry at index %d" % index)
			continue
		if chest_arc and index >= chest_positions.size():
			# 宝箱专用落点没有合法候选时保留该奖励在 pending，不能回缩到箱心。
			break
		# 直接落地调用（不经 RewardSink）也不得生成旧实物。保留成功前缀语义。
		if ItemRegistry.is_retired_item_entry(item_value):
			break
		var item: Dictionary = (item_value as Dictionary).duplicate(true)
		# 堆叠数量是物品真实数量；尤其弹药必须以“发”为单位落地和拾取。
		item["count"] = maxi(1, int(item.get("count", 1)))
		var pickup := _create_ground_pickup(item)
		if pickup == null:
			# Sink以成功前缀记账；失败就停，不能跳过中间项而误记后续成功。
			break
		pickup.set_pickup_grace_seconds(pickup_grace_seconds)
		var landing_position := world_position
		if chest_arc:
			landing_position = (chest_positions[index] as Dictionary).get("position", world_position)
		elif spread:
			landing_position += _loot_scatter_offset(index, items.size(), scatter_max_radius)
		room.add_child(pickup)
		# 宝箱候选已是严格支撑点；普通来源仍复用原有贴地/净空和兼容回缩。
		pickup.global_position = landing_position if chest_arc else _resolve_loot_spawn_position(
			landing_position,
			world_position
		)
		# 锁必须在 `begin_spawn_animation()` **之前**挂上：动画结束时会读这个字段
		# 把保护期往后推。顺序反了就变成「动画放完才设锁」，落地那一帧仍可被吸走。
		pickup.lock_pickup_after_spawn(pickup_delay_after_spawn)
		if chest_arc:
			var chest_config := (chest_positions[index] as Dictionary).duplicate(true)
			chest_config["mode"] = "chest_arc"
			chest_config["origin"] = world_position
			pickup.begin_spawn_animation(chest_config)
		else:
			# 怪物掉落、搜索产出和主动落地都先经过“抛高→落地→两次弹跳”；
			# 存档恢复不走这里，避免读档时把已经稳定的物品再次弹起。
			pickup.begin_spawn_animation()
		if is_instance_valid(_fate_tutorial):
			_fate_tutorial.call("register_pickup", pickup)
		spawned += 1
	return spawned


## 宝箱外围落点的确定性随机化。随机只影响候选顺序和角度扰动，不消费全局 RNG.
## 候选不足时返回短数组，让 RewardSink 只确认成功前缀，余下 grants 留在 pending.
func _build_chest_spawn_positions(
	room: DungeonRoom3D, origin: Vector3, item_count: int, chest_id: String
) -> Array:
	var result: Array = []
	if room == null or item_count <= 0:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("chest_scatter|%d|%s|%s|%d" % [run_seed, room.room_id, chest_id, item_count])
	var accepted: Array[Vector3] = []
	for index in range(item_count):
		var found := false
		var base_offset := _chest_scatter_offset(index, item_count)
		var base_angle := atan2(base_offset.z, base_offset.x)
		var base_radius := base_offset.length()
		for attempt in range(CHEST_SCATTER_MAX_CANDIDATE_ATTEMPTS):
			var angle := base_angle + rng.randf_range(-0.42, 0.42) + float(attempt) * 0.73
			var radius := clampf(
				base_radius + rng.randf_range(-0.48, 0.48),
				CHEST_SCATTER_INNER_RADIUS_M,
				CHEST_SCATTER_OUTER_RADIUS_M
			)
			var local_origin := room.to_local(origin)
			var requested_local := local_origin + Vector3(cos(angle), 0.0, sin(angle)) * radius
			requested_local.y = local_origin.y
			if absf(requested_local.x) > room.get_dimensions().x * 0.5 - 1.10:
				continue
			if absf(requested_local.z) > room.get_dimensions().y * 0.5 - 1.10:
				continue
			var report := _find_strict_supported_spawn_position(room.to_global(requested_local))
			if not bool(report.get("supported", false)):
				continue
			var landing := report.get("position", origin) as Vector3
			var planar_offset := landing - origin
			planar_offset.y = 0.0
			if planar_offset.length() < CHEST_SCATTER_INNER_RADIUS_M:
				continue
			if not _is_chest_landing_clear(room, landing, accepted):
				continue
			accepted.append(landing)
			result.append({
				"position": landing,
				"roll_vector": _chest_roll_vector(chest_id, index),
			})
			found = true
			break
		if not found:
			break
	return result


## 环带上的**基准**落点（确定性，不掷骰）：黄金角定方向 + 按件数从内到外分档半径。
##
## 只作为上一步随机扰动的起点 —— 真正的落点由 `_build_chest_spawn_positions` 在它附近
## 抖动后逐条过支撑/净空/间距校验。确定性让"同一只箱子同一次开箱"逐位可复现，
## 件数少时贴内圈（看着像从箱子里蹦出来），件数多时向外铺开。
func _chest_scatter_offset(index: int, item_count: int) -> Vector3:
	var inner := CHEST_SCATTER_INNER_RADIUS_M + CHEST_SCATTER_MIN_PAIR_DISTANCE_M * 0.5
	var outer := maxf(inner, CHEST_SCATTER_OUTER_RADIUS_M)
	var angle := float(index) * LOOT_SCATTER_GOLDEN_ANGLE + CHEST_SPAWN_ROLL_VECTOR.z
	var step := (
		0.0 if item_count <= 1
		else float(index) / float(maxi(1, item_count - 1))
	)
	return Vector3(cos(angle), 0.0, sin(angle)) * lerpf(inner, outer, step)


func _chest_roll_vector(chest_id: String, index: int) -> Vector3:
	var value := absi(hash("chest_roll|%s|%d" % [chest_id, index]))
	var sign_x := -1.0 if value % 2 == 0 else 1.0
	var sign_y := -1.0 if value % 3 == 0 else 1.0
	var sign_z := -1.0 if value % 5 == 0 else 1.0
	return Vector3(1.15 + float(value % 31) / 100.0, 0.55, 0.75 + float(value % 23) / 100.0) * Vector3(sign_x, sign_y, sign_z)


func _find_strict_supported_spawn_position(requested_world_position: Vector3) -> Dictionary:
	var world := get_world_3d()
	if world == null:
		return {"supported": false, "position": requested_world_position}
	var query := PhysicsRayQueryParameters3D.create(
		requested_world_position + Vector3.UP * 3.0,
		requested_world_position + Vector3.DOWN * 4.0,
		1
	)
	query.collide_with_areas = false
	query.hit_back_faces = true
	if player != null and is_instance_valid(player):
		query.exclude = [player.get_rid()]
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.get("normal", Vector3.ZERO) as Vector3).y < 0.55:
		return {"supported": false, "position": requested_world_position}
	return {
		"supported": true,
		"position": (hit.get("position", requested_world_position) as Vector3) + Vector3.UP * 0.05,
	}


func _is_chest_landing_clear(
	room: DungeonRoom3D, landing: Vector3, accepted: Array[Vector3]
) -> bool:
	var local := room.to_local(landing)
	var dimensions := room.get_dimensions()
	if absf(local.x) > dimensions.x * 0.5 - 1.10 or absf(local.z) > dimensions.y * 0.5 - 1.10:
		return false
	var world := get_world_3d()
	if world != null:
		var shape := SphereShape3D.new()
		shape.radius = CHEST_SCATTER_CLEARANCE_RADIUS_M
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.collision_mask = 1
		query.collide_with_bodies = true
		query.collide_with_areas = false
		query.transform = Transform3D(
			Basis.IDENTITY,
			landing + Vector3.UP * CHEST_SCATTER_CLEARANCE_HEIGHT_M
		)
		if player != null and is_instance_valid(player):
			query.exclude = [player.get_rid()]
		if not world.direct_space_state.intersect_shape(query, 1).is_empty():
			return false
	for other in accepted:
		var offset := landing - other
		offset.y = 0.0
		if offset.length() < CHEST_SCATTER_MIN_PAIR_DISTANCE_M:
			return false
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if not value is GroundLootPickup3D or not room.is_ancestor_of(value):
			continue
		if (value as GroundLootPickup3D).is_queued_for_deletion():
			continue
		var existing_offset := landing - (value as GroundLootPickup3D).global_position
		existing_offset.y = 0.0
		if existing_offset.length() < CHEST_SCATTER_MIN_PAIR_DISTANCE_M:
			return false
	return true


## 本次掉落的散布半边长：件数越多越接近 2m × 2m，但受房间尺寸夹紧。
## 返回值仍沿用旧函数名，避免已有调用方和探针改动；它现在表示方形半边长。
func _loot_scatter_max_radius(room: DungeonRoom3D, item_count: int) -> float:
	var dimensions := room.get_dimensions()
	var room_half_min := maxf(0.0, minf(dimensions.x, dimensions.y) * 0.5 - 1.2)
	var count_ratio := sqrt(float(maxi(1, item_count)) / 6.0)
	return clampf(
		minf(loot_scatter_half_extent_m * count_ratio, room_half_min),
		LOOT_SCATTER_MIN_RADIUS_M,
		LOOT_SCATTER_HALF_EXTENT_M
	)


## 第 `index` 件的水平偏移（确定性，不掷骰）：按黄金角取方向，
## 再把圆形半径映射到正方形边界。这样每个候选点都满足
## `abs(x) <= half_extent` 且 `abs(z) <= half_extent`，总散布范围严格为 2m × 2m 内。
func _loot_scatter_offset(index: int, item_count: int, max_radius: float) -> Vector3:
	var half_extent := clampf(max_radius, LOOT_SCATTER_MIN_RADIUS_M, LOOT_SCATTER_HALF_EXTENT_M)
	var unit := clampf((float(index) + 0.5) / float(maxi(1, item_count)), 0.0, 1.0)
	var angle := float(index) * LOOT_SCATTER_GOLDEN_ANGLE + 0.35
	var direction := Vector2(cos(angle), sin(angle))
	var square_boundary_radius := half_extent / maxf(absf(direction.x), absf(direction.y))
	var radius := square_boundary_radius * sqrt(unit)
	return Vector3(direction.x, 0.0, direction.y) * radius


## 把「想要的落点」变成「真能站人的落点」：
## ① 先按想要的位置找支撑面（贴地）；② 该点在 0.45 m 高、0.30 m 半径内若被层 1 碰撞体占住
## （墙、箱柜、门框），就沿原点方向按 `LOOT_SCATTER_FALLBACK_SHRINK` 收缩重试；
## ③ 都占着才回到掉落原点本身 —— 宁可几件挤在一起，也不塞进阻挡里。
## 注意：净空只在**贴地校位之后**判，否则地板自己会把所有候选点判成「被占」。
func _resolve_loot_spawn_position(
	requested_world_position: Vector3,
	fallback_world_position: Vector3
) -> Vector3:
	var supported := _find_supported_spawn_position(requested_world_position, fallback_world_position)
	if _is_loot_landing_clear(supported):
		return supported
	var offset := requested_world_position - fallback_world_position
	for shrink_value in LOOT_SCATTER_FALLBACK_SHRINK:
		var probe := fallback_world_position + offset * float(shrink_value)
		var probe_supported := _find_supported_spawn_position(probe, fallback_world_position)
		if _is_loot_landing_clear(probe_supported):
			return probe_supported
	return _find_supported_spawn_position(fallback_world_position, fallback_world_position)


## 落点上方一小段空间里有没有静态阻挡（墙/家具/门框）。
## 只查层 1 的 body、不查 Area3D：掉落物自己的拾取区是 Area 且层 0，碰不到自己人。
func _is_loot_landing_clear(landing_world_position: Vector3) -> bool:
	var world := get_world_3d()
	if world == null:
		return true
	var shape := SphereShape3D.new()
	shape.radius = LOOT_SCATTER_CLEARANCE_RADIUS_M
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.transform = Transform3D(
		Basis.IDENTITY,
		landing_world_position + Vector3.UP * LOOT_SCATTER_CLEARANCE_HEIGHT_M
	)
	if player != null and is_instance_valid(player):
		query.exclude = [player.get_rid()]
	return world.direct_space_state.intersect_shape(query, 1).is_empty()


func _on_ground_loot_requested(pickup: GroundLootPickup3D, item: Dictionary) -> void:
	if not is_instance_valid(pickup) or not pickup.is_pickup_available() or not is_instance_valid(player):
		return
	if pickup.requires_manual_interaction() or FATE_CARD_DROP_SCRIPT.is_fate_pickup_data(item):
		return
	var pickup_offset := player.global_position - pickup.global_position
	pickup_offset.y = 0.0
	# 剧情开场枪是可恢复的“一次性自动装备”实体。正式 Area3D 请求仍只能
	# 在拾取距离内发出；这里额外允许同房的恢复/重放事务完成交接，避免
	# 玩家下线后回到房间中心时，明明站在保留的枪旁边却无法完成剧情枪接管。
	var narrative_auto_equip := bool(item.get("narrative_auto_equip", false)) and str(item.get("type", "")) == "weapon"
	if pickup_offset.length() > pickup.get_pickup_distance_m() and not narrative_auto_equip:
		return
	if bool(item.get("is_currency", false)) or str(item.get("id", "")) == "__currency__":
		var granted := _grant_run_currency(int(item.get("count", 1)))
		if _map_fate_triggers != null:
			_map_fate_triggers.on_currency_collected(granted)
		pickup.accept_pickup(player)
		_queue_runtime_autosave("ground_loot_picked_up")
		status_label.text = "取得 %d 金币" % granted
		_refresh_loot_label()
		return
	var requested := maxi(1, int(item.get("count", 1)))
	# 开场剧情的武器是专门的"捡起即装备"物品：先完成正式武器实例装备，
	# 成功后再收掉地面实体，避免出现地面实体消失但武器没有落到槽位的半成功状态。
	if bool(item.get("narrative_auto_equip", false)) and str(item.get("type", "")) == "weapon":
		if player == null or not player.has_method("equip_weapon_item_to_slot"):
			status_label.text = "武器装备失败 · 物品留在地面"
			return
		# 先把旧主枪放入背包，再调用装备接口；满包时不会改主槽，装备拒绝时
		# 只恢复背包快照，不依赖一次可能再次失败的装备回滚。
		var old_item := player.get_equipped_weapon_item_for_slot(0)
		var inventory_before: Array = _inventory.get_slots_snapshot()
		if not old_item.is_empty() and _inventory.add_item(old_item, 1) != 1:
			_inventory.restore_slots_snapshot(inventory_before)
			status_label.text = "背包已满 · 无法替换当前武器，物品留在地面"
			return
		# 标记只属于这次地面拾取；失败时原实体不变，成功装备后不让
		# 玩家主动丢出的同一把枪再次触发剧情自动装备。
		var equipped_item := item.duplicate(true)
		equipped_item.erase("narrative_auto_equip")
		var equip_result := player.equip_weapon_item_to_slot(equipped_item, 0)
		if not bool(equip_result.get("success", false)):
			_inventory.restore_slots_snapshot(inventory_before)
			status_label.text = "%s · 物品留在地面" % str(equip_result.get("reason", "武器装备失败"))
			return
		pickup.accept_pickup(player)
		_queue_runtime_autosave("ground_loot_weapon_auto_equipped")
		status_label.text = "已装备 %s" % WeaponDropGrade.label_for(item)
		_refresh_loot_label()
		return
	var added := _inventory.add_item(item, requested)
	if added <= 0:
		status_label.text = "背包已满 · %s 留在地面" % WeaponDropGrade.label_for(item)
		return
	if added >= requested:
		pickup.accept_pickup(player)
	else:
		pickup.item_data["count"] = requested - added
	_queue_runtime_autosave("ground_loot_picked_up")
	status_label.text = "拾取 %s x%d%s" % [
		WeaponDropGrade.label_for(item),
		added,
		" · 按 I 打开背包，左键装备" if str(item.get("type", "")) == "weapon" else "",
	]
	_refresh_loot_label()


func _grant_run_currency(amount: int) -> int:
	var granted := maxi(0, int(round(float(maxi(0, amount)) * _world_currency_multiplier)))
	if granted > 0:
		GameManager.add_currency(granted)
	return granted


func _drop_inventory_item_to_world(item: Dictionary, count: int) -> bool:
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null or player == null or item.is_empty():
		return false
	var dropped := item.duplicate(true)
	dropped["count"] = maxi(1, count)
	_spawn_loot_items(
		room,
		[dropped],
		player.global_position + player.aim_direction * 1.55 + Vector3(0.0, 0.08, 0.0),
		0.65
	)
	var identity := ""
	if str(dropped.get("type", "")) == "weapon":
		identity = " #%s" % str(dropped.get("weapon_instance_id", "")).right(6).to_upper()
	status_label.text = "已丢弃 %s%s x%d · 完整物品留在当前房间" % [
		dropped.get("name", dropped.get("id", "物品")), identity, maxi(1, count),
	]
	return true


func _get_minimap_enemy_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	# 小地图只读。零血自爆预警仍须留在成员账，直到 killed 信号完成离场。
	for value in _enemy_nodes_by_room.get(_current_room_id, []):
		# 已释放对象不能先做类型转换；先验证实例，避免 Godot 的 freed-object cast 报错。
		if value == null or not is_instance_valid(value):
			continue
		var enemy := value as Enemy3D
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		if enemy.current_hp <= 0:
			continue
		result.append(enemy.global_position)
	return result


## 屏幕外怪物指示箭头的取数口：谁有资格被箭头指。
##
## 判据（四条，缺一不可）：
## 1. 活怪：`current_hp > 0` 且没在排队释放；
## 2. **已经醒着**：`Enemy3D.is_runtime_ai_active()`。门后还没进的房间、离玩家超过预激活半径
##    的怪一律休眠 ⇒ 不给箭头。潜行与门禁是设计的一部分，箭头不能隔墙把它报出来。
## 3. 与玩家同层：|Δy| ≤ 4.5 m（沿用 `Enemy3D.activate_from_player_proximity` 的楼板口径）；
## 4. 平面距离 ≤ 50 m（最大战斗房 65×65 的半对角线 ≈ 46 m，向上取整）。
##
## 另外显式排除"被藏起来的伏击怪"：它虽然已经醒着，但正趴在地下，箭头会毁掉伏击。
## 与 `_get_minimap_enemy_positions()` 的区别是刻意的：小地图只画当前房间（雷达口径），
## 箭头要覆盖"预激活圈内已经追着你跑的邻房怪"（改屏口径），所以这里按玩家半径取数。
func _get_offscreen_enemy_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if player == null or not is_instance_valid(player):
		return result
	var origin := player.global_position
	for node in get_tree().get_nodes_in_group(Enemy3D.GROUP_ENEMY_3D):
		var enemy := node as Enemy3D
		if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		# 只认本战局里的怪：别处（基地区域、训练场）残留的敌人物体不算。
		if not is_ancestor_of(enemy) or enemy.current_hp <= 0:
			continue
		if not enemy.is_runtime_ai_active() or enemy.is_concealed_in_world():
			continue
		var offset := enemy.global_position - origin
		if absf(offset.y) > OFFSCREEN_INDICATOR_FLOOR_TOLERANCE_M:
			continue
		if Vector2(offset.x, offset.z).length() > OFFSCREEN_INDICATOR_RANGE_M:
			continue
		result.append(enemy.global_position + Vector3.UP * OFFSCREEN_INDICATOR_TARGET_HEIGHT_M)
	return result


func _on_service_activated(_room: DungeonRoom3D, station: ServiceStation3D) -> void:
	match station.station_type:
		"merchant":
			if is_instance_valid(_run_vending_tutorial) and bool(_run_vending_tutorial.call("should_block_merchant_open", station)):
				_refresh_loot_label()
				return
			_merchant_unlocks_trade_extraction = station.unlocks_trade_extraction
			_open_merchant(_room.room_id if _room != null else "")
		"upgrade":
			_open_workbench()
		"event":
			_resolve_event_room(_room)
	_refresh_loot_label()


## 玩家自己按下的灯开关，由玩家自己嘟囔一句（3 套随机文案）。
## 剧情系统尚未建立前的最小直连实现：只做"开灯 → 说话"，不改任何玩法状态。
## 台词取自 BarkCatalog，逻辑侧不出现文本字面量。
func _on_room_light_toggled(_room: DungeonRoom3D, is_on: bool) -> void:
	var bark := _ensure_player_bark()
	if bark == null:
		return
	bark.say_bark(BarkCatalog.BARK_LAMP_ON if is_on else BarkCatalog.BARK_LAMP_OFF)


## 玩家身上的说话能力按需挂载；重复调用复用同一个实例。
func _ensure_player_bark() -> CharacterBark3D:
	if player == null or not is_instance_valid(player):
		return null
	var existing := player.get_node_or_null("CharacterBark3D") as CharacterBark3D
	if existing != null:
		existing.indicator_head_height = PLAYER_BARK_HEIGHT_M
		return existing
	var created := CharacterBark3D.attach_to(player, PLAYER_BARK_HEIGHT_M)
	# 对话示意框比原来两行文字气泡小得多，挂高沿用主角头顶口径即可；
	# 不设这条会用 `CharacterBark3D` 给小型 NPC 定的 1.86m，框会落到胸口。
	if created != null:
		created.indicator_head_height = PLAYER_BARK_HEIGHT_M
	return created


func _open_workbench() -> void:
	if _workbench_panel != null and is_instance_valid(_workbench_panel):
		return
	_workbench_panel = WORKBENCH_SCENE.instantiate() as WorkbenchPanel
	_workbench_panel.set_player(player)
	_workbench_panel.set_workbench_ref(self)
	$HUD.add_child(_workbench_panel)
	_close_inventory_for_modal()
	_sync_player_input_lock()
	status_label.text = "改造台：投入武器与弹药模块熔炼，产出品质与弹种重掷的新枪"


func _open_merchant(merchant_id: String = "") -> void:
	if _merchant_ui != null and is_instance_valid(_merchant_ui):
		return
	if _merchant_stock_restore_failed:
		status_label.text = "商人货架存档无效 · 已暂停交易"
		return
	if merchant_id.is_empty():
		merchant_id = _current_room_id
	if merchant_id.is_empty():
		status_label.text = "商人房间身份缺失"
		return
	if _merchant_service == null:
		_merchant_service = RUN_MERCHANT_SERVICE_SCRIPT.new()
	var was_new_stock := not _merchant_service.has_stock(merchant_id)
	var stock_before := _merchant_service.export_stock_snapshot()
	var goods: Array[Dictionary] = []
	if was_new_stock:
		goods = _loot_module.generate_merchant_goods(maxi(1, visual_theme.difficulty_rank), 6)
	var session_id := "%s:merchant:%d" % [_run_id, Time.get_ticks_usec()]
	var opened := _merchant_service.open_session(session_id, merchant_id, goods)
	if not bool(opened.get("success", false)):
		status_label.text = "商人会话无法开启"
		return
	if was_new_stock:
		var persisted := false
		if _runtime_persistence_active and BaseManager != null:
			persisted = BaseManager.flush_runtime_checkpoint("run_merchant_stock_opened")
		elif test_mode:
			persisted = true
		if not persisted:
			_merchant_service.restore_stock_snapshot(stock_before)
			status_label.text = "商人货架保存失败 · 请重试"
			return
	_merchant_ui = MerchantUI.new()
	_merchant_ui.name = "MerchantUI3D"
	_merchant_ui.set_tier(maxi(1, visual_theme.difficulty_rank))
	_merchant_ui.set_shop_name("贩卖机")
	_merchant_ui.set_inventory_module(_inventory)
	$HUD.add_child(_merchant_ui)
	_merchant_ui.purchase_command_requested.connect(_on_merchant_purchase_command)
	_merchant_ui.merchant_closed.connect(_on_merchant_closed)
	_merchant_ui.show_offers(session_id, _merchant_service.get_offers_snapshot())
	_close_inventory_for_modal()
	_sync_player_input_lock()
	status_label.text = "拾荒商已接入 · 购买会占用真实背包格"


func _on_merchant_purchase_command(
	session_id: String, offer_id: String, weapon_instance_id: String
) -> void:
	if _merchant_service == null:
		return
	var result := _merchant_service.purchase(
		session_id, offer_id, weapon_instance_id, _inventory, GameManager,
		Callable(self, "_commit_merchant_purchase_checkpoint"),
		Callable(self, "_merchant_weapon_instance_already_owned")
	)
	if not bool(result.get("success", false)):
		status_label.text = "商人交易失败：%s" % str(result.get("code", "unknown"))
		if is_instance_valid(_merchant_ui):
			var reasons := {
				"insufficient_currency": "本局金币不足", "inventory_full": "背包没有足够的连续空间",
				"save_failed": "保存失败，金币、背包和货架已恢复，请重试",
				"offer_missing": "商品已售出", "stale_offer": "商品已变化，请重新选择",
				"session_closed": "交易会话已关闭", "inventory_rejected": "物品无法放入背包",
			}
			_merchant_ui.show_purchase_result("购买失败：%s" % reasons.get(str(result.get("code", "")), "请重试"))
		return
	var item := result.get("item", {}) as Dictionary
	if _merchant_ui != null and is_instance_valid(_merchant_ui):
		_merchant_ui.update_offers(_merchant_service.get_offers_snapshot())
		_merchant_ui.show_purchase_result("购买成功：%s 已进入背包" % item.get("name", "物品"))
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	# 「交易撤离」是服务点自己声明的回报，不是「买过东西」的通用后果。
	# 默认 true（既有商人房逐字不变）；被作者锚点显式关掉的服务点（远征01 room_08
	# 的中庭贩卖机）成交时不改撤离契约 —— 那一关只有撤离房能结算。
	if _merchant_unlocks_trade_extraction:
		_ensure_conditional_extraction("TRADE", room, Vector3(-4.0, 0.0, 3.0))
		status_label.text = "购入 %s · 交易撤离条件已解锁" % item.get("name", "物品")
	else:
		status_label.text = "购入 %s" % item.get("name", "物品")


func _commit_merchant_purchase_checkpoint() -> bool:
	# 交易回调可能由 RunMerchantService 无条件调用；能力关闭时必须是无副作用提交。
	if not _merchant_unlocks_trade_extraction:
		return true
	var was_unlocked := _trade_extraction_unlocked
	var previous_room_id := _trade_extraction_room_id
	_trade_extraction_unlocked = true
	_trade_extraction_room_id = _current_room_id
	if not _runtime_persistence_active:
		return true
	if BaseManager != null and BaseManager.flush_runtime_checkpoint("run_merchant_purchase"):
		return true
	_trade_extraction_unlocked = was_unlocked
	_trade_extraction_room_id = previous_room_id
	return false


func _merchant_weapon_instance_already_owned(instance_id: String) -> bool:
	if instance_id.is_empty():
		return false
	if _inventory != null and _inventory.has_weapon_instance(instance_id):
		return true
	if _insurance != null and _insurance.has_weapon_instance(instance_id):
		return true
	if _quick_inventory != null and _quick_inventory.has_weapon_instance(instance_id):
		return true
	if player != null:
		for slot_index in range(2):
			if player.get_equipped_weapon_instance_id_for_slot(slot_index) == instance_id:
				return true
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if value is GroundLootPickup3D and is_ancestor_of(value):
			if str((value as GroundLootPickup3D).item_data.get("weapon_instance_id", "")) == instance_id:
				return true
	return false


func _on_merchant_closed() -> void:
	if _merchant_service != null:
		_merchant_service.close_session()
	if _merchant_ui != null and is_instance_valid(_merchant_ui):
		_merchant_ui.queue_free()
	_merchant_ui = null
	_sync_player_input_lock()


func _on_run_currency_changed(amount: int) -> void:
	_run_value = amount
	# 单独收支金币不触碰快捷物品。扣款及退款时避免重新实例化快捷栏的 3D 预览。
	_refresh_currency_readout()
	_queue_runtime_autosave("currency_changed")


## 局内金币的**惩罚**判定（`RUN-BANK` 的前半段）。
##
## 死亡与中途退出先把身上这笔钱清掉，再把玩家送回基地。顺序不能反：
## 归航入账是**无条件**的（人进基地、钱还在就转），少了这一发，
## 死亡和中途退出会跟成功撤离一样把钱原样带进全局账户。
##
## 只清局内账户（`GameManager.currency`），不碰任何长期余额 —— 那是 `BaseManager` 的事。
func _forfeit_run_coins(reason: String) -> void:
	if GameManager == null:
		return
	var coins := maxi(0, GameManager.currency)
	if coins <= 0:
		return
	# 先置 0 再发信号：`_on_run_currency_changed` 会把 `_run_value` 同步成 0，
	# 否则后续任何一次结算都会把已经作废的金额再报一遍。
	GameManager.currency = 0
	_run_value = 0
	GameManager.currency_changed.emit(0)
	_refresh_loot_label()
	push_warning("[RUN-BANK] 局内金币已按惩罚清空：%d（%s）" % [coins, reason])


func _resolve_event_room(room: DungeonRoom3D) -> void:
	if room == null or _resolved_event_rooms.has(room.room_id):
		status_label.text = "本房事件已经结算"
		return
	_resolved_event_rooms[room.room_id] = true
	var event_station := room.get_service_station("event")
	if event_station != null:
		event_station.set_objective_resolved()
	var event_id: String = ["CURSE", "BLESSING", "TRADE", "GAMBLE", "REVEAL", "SUMMON"][_rng.randi_range(0, 5)]
	match event_id:
		"CURSE":
			room.cleared = false
			_event_combat_rooms[room.room_id] = true
			# 作者遭遇是本房战斗的唯一编排，不重播已 fired 的同轮。
			if not _event_room_has_authored_combat(room):
				_spawn_room_enemies(room)
			for value in _enemy_nodes_by_room.get(room.room_id, []):
				if is_instance_valid(value) and value is Enemy3D:
					(value as Enemy3D).contact_damage = int((value as Enemy3D).contact_damage * 1.15)
			if _event_room_has_authored_combat(room):
				_room_enemy_damage_multipliers[room.room_id] = float(_room_enemy_damage_multipliers.get(room.room_id, 1.0)) * 1.15
			status_label.text = "诅咒降临：本房敌群伤害 +15%，战斗清除后结算"
		"BLESSING":
			player.apply_damage_buff("event_blessing", 0.10)
			get_tree().create_timer(60.0).timeout.connect(player.remove_damage_buff.bind("event_blessing"))
			status_label.text = "祝福降临：武器伤害 +10%，持续 60 秒"
		"TRADE":
			if FateCardGameBridge.get_card_count() > 0:
				var reward := _rng.randi_range(30, 80)
				var granted := _grant_run_currency(reward)
				status_label.text = "命运交易完成：获得 %d 金币" % granted
			else:
				status_label.text = "命运交易取消：尚无已应用卡片"
		"GAMBLE":
			if GameManager.currency < 20:
				status_label.text = "赌局取消：至少需要 20 金币"
			else:
				var bet := clampi(GameManager.currency / 2, 20, 100)
				GameManager.spend_currency(bet)
				if _rng.randf() < 0.5:
					var multiplier := _rng.randi_range(2, 5)
					var granted := _grant_run_currency(bet * multiplier)
					status_label.text = "赌局胜利：投入 %d，获得 %d 金币" % [bet, granted]
				else:
					status_label.text = "赌局失败：损失 %d 金币" % bet
		"REVEAL":
			_reveal_nearby_rooms(room.room_id, 2)
			status_label.text = "地图揭示：周围房间类型已标记"
		"SUMMON":
			room.cleared = false
			_event_combat_rooms[room.room_id] = true
			if not _event_room_has_authored_combat(room):
				_spawn_room_enemies(room)
			status_label.text = "亡者召唤：本房编排敌群清除后结算，击杀收益照常"
	# 本房若还压着编排战斗（自带触发盒的「事件 + 战斗」双职房），结算事件不足以放行 ——
	# 必须等敌群清空，由波次链的 `_repair_hostile_room_progress` 负责清房 / 开门。
	# 纯事件房（`_event_combat_rooms` 为空）此判据恒 false ⇒ 原行为逐字不变。
	if _event_combat_rooms.has(room.room_id) and _room_has_pending_combat(room):
		status_label.text = "事件已结算 · 异常敌群尚未肃清，清除后方可放行"
		return
	_mark_room_cleared(room, true)


func _reveal_nearby_rooms(origin_id: String, depth: int, hide_room_types: bool = false) -> void:
	var frontier: Array[String] = [origin_id]
	var visited := {origin_id: true}
	for _step in range(maxi(1, depth)):
		var next: Array[String] = []
		for room_id in frontier:
			for neighbor in _room_neighbors.get(room_id, []):
				var neighbor_id := str(neighbor)
				if visited.has(neighbor_id):
					continue
				visited[neighbor_id] = true
				next.append(neighbor_id)
				minimap.reveal_room(neighbor_id, hide_room_types)
		frontier = next


func trigger_extra_wave(effect: Dictionary = {}) -> Dictionary:
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if _completed or room == null or room.cleared or not _room_wave_totals.has(_current_room_id):
		return {"success": false, "error": "room_not_in_combat", "message": "当前房间不在战斗中，未消耗命运"}
	if _room_fate_wave_queued.has(room.room_id):
		return {"success": false, "error": "fate_wave_already_queued", "message": "本房已接受命运增援"}
	var configs: Array[Dictionary] = []
	if bool(effect.get("spawn_elite", false)):
		configs = _reserve_fate_elite(room, "reinforce")
	else:
		# 命运增援也要带上房间上下文，否则 suppressed_rooms 对它不生效。
		_monster_injector.set_active_room_id(room.room_id)
		configs.assign(_monster_injector.generate_enemies({
			"type": "ambush", "count": int(effect.get("spawn_count", 3)),
			"floor": maxi(1, visual_theme.difficulty_rank), "floor_level": 0,
		}))
		_monster_injector.set_active_room_id("")
	if configs.is_empty():
		return {"success": false, "error": "reinforcement_unavailable", "message": "没有可用增援，未消耗命运"}
	for config in configs:
		config["fate_kill_currency"] = int(effect.get("clear_currency", 0))
	_room_fate_wave_queued[room.room_id] = true
	(_room_wave_queues[room.room_id] as Array).append(configs)
	_room_wave_totals[room.room_id] = int(_room_wave_totals[room.room_id]) + 1
	_update_wave_hud(room.room_id)
	_schedule_room_wave_intermission(room.room_id)
	status_label.text = "命运增援已排队 · 本房最多追加一波"
	return {"success": true, "message": status_label.text}


func _reserve_fate_elite(room: DungeonRoom3D, source: String) -> Array[Dictionary]:
	_fate_elite_reservation_serial += 1
	return _monster_injector.generate_enemies({
		"type": "elite", "floor": maxi(1, visual_theme.difficulty_rank), "floor_level": 0,
		"floor_number": _elite_floor_number(room), "seed": run_seed,
		"encounter_id": "%s:fate:%s:%d" % [_elite_encounter_id(room), source, _fate_elite_reservation_serial],
	})


func set_next_chest_quality_boost(boost: int) -> void:
	_next_chest_quality_boost += boost


func set_extra_loot_next_chest(enabled: bool) -> void:
	_extra_loot_next_chest_count = maxi(_extra_loot_next_chest_count, 1 if enabled else 0)


func _on_fate_scope_state_changed(_scope: String, _stable_card_id: String) -> void:
	# 此信号只通知显示层；规则由有失败返回的命令入口一次执行。
	pass


func apply_world_fate_card(card: FateCard) -> Dictionary:
	if card == null or card.scope != FateCard.Scope.WORLD or _completed:
		return {"success": false, "error": "invalid_world_card", "message": "当前不能应用世界命运"}
	var effect := card.effect
	match card.stable_card_id:
		"fate_reinforce":
			return trigger_extra_wave(effect)
		"fate_curse_map":
			return apply_curse_to_current_room(float(effect.get("enemy_damage_multiplier", effect.get("damage_multiplier", 1.15))), float(effect.get("currency_multiplier", 1.0)))
		"fate_lucky_chest", "fate_extra_loot":
			_next_chest_quality_boost += int(effect.get("quality_boost", 0))
			_extra_loot_next_chest_count += int(effect.get("extra_count", 1 if card.stable_card_id == "fate_extra_loot" else 0))
		"fate_sun_quality":
			_next_chest_quality_boost += int(effect.get("tiers", 1))
		"fate_sun_extra_loot":
			_extra_loot_next_chest_count += maxi(0, int(effect.get("count", 1)))
			if effect.has("max_rarity"):
				_next_chest_max_rarity = str(effect["max_rarity"]).to_lower()
		"fate_sun_reinforce":
			if int(effect.get("elite_count", 0)) > 0:
				var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
				if room == null:
					return {"success": false, "error": "room_missing", "message": "没有当前楼层"}
				var elites := _reserve_fate_elite(room, "emperor")
				if elites.is_empty():
					return {"success": false, "error": "elite_unavailable", "message": "当前楼层无可用精英，未消耗命运"}
				_next_room_elite_configs.append_array(elites)
				_next_room_clear_currency += int(effect.get("clear_currency", 0))
			else:
				_next_room_enemy_count += maxi(0, int(effect.get("count", 0)))
		"fate_sun_reveal":
			_reveal_nearby_rooms(_current_room_id, int(effect.get("radius", 1)), bool(effect.get("hide_room_types", false)))
		"fate_sun_key":
			return {"success": false, "error": "retired_room_key_card", "message": "房间钥匙命运已退役；卡片未应用"}
		"fate_sun_currency":
			_world_currency_multiplier *= maxf(0.0, float(effect.get("multiplier", 1.0)))
			if int(effect.get("quality_every", 0)) > 0:
				_fate_drop_quality_rules.append({"every": int(effect["quality_every"]), "tiers": int(effect.get("quality_tiers", 1)), "count": 0})
		"fate_sun_scorch":
			_next_room_enemy_hp_multiplier *= maxf(0.01, float(effect.get("multiplier", 1.0)))
			_next_room_enemy_damage_multiplier *= maxf(0.0, float(effect.get("damage_multiplier", 1.0)))
		"fate_sun_trial":
			_next_room_enemy_damage_multiplier *= maxf(0.0, float(effect.get("damage_multiplier", 1.0)))
			_next_room_currency_multiplier *= maxf(0.0, float(effect.get("currency_multiplier", 1.0)))
		"fate_sun_bounty":
			_fate_bounty_queues.append({"rooms": int(effect.get("rooms", 0)), "amount": int(effect.get("amount", 0)), "zero_rooms": int(effect.get("zero_currency_rooms_after", 0))})
		"fate_sun_extraction":
			var multiplier := maxf(0.01, float(effect.get("multiplier", 1.0)))
			_extraction_time_multiplier *= multiplier
			_extraction_enemy_speed_multiplier *= maxf(0.01, float(effect.get("enemy_speed_multiplier", 1.0)))
			for beacon_value in get_tree().get_nodes_in_group("extraction_beacon_3d"):
				var beacon := beacon_value as ExtractionBeacon3D
				if beacon != null and is_ancestor_of(beacon):
					beacon.apply_fate_time_multiplier(multiplier)
		_:
			return {"success": false, "error": "unsupported_world_card", "message": "世界命运尚无执行器"}
	return {"success": true, "message": "已应用世界命运：%s" % card.card_name}


func reset_world_fate_state() -> void:
	_next_chest_quality_boost = 0
	_extra_loot_next_chest_count = 0
	_next_chest_max_rarity = ""
	_next_room_enemy_count = 0
	for config in _next_room_elite_configs:
		EliteRosterService.settle(str(config.get("elite_id", "")), str(config.get("encounter_instance_id", "")), "despawned")
	_next_room_elite_configs.clear()
	_next_room_clear_currency = 0
	_next_room_enemy_hp_multiplier = 1.0
	_next_room_enemy_damage_multiplier = 1.0
	_next_room_currency_multiplier = 1.0
	_world_currency_multiplier = 1.0
	_temporary_room_keys = 0
	_temporary_key_floor = ""
	_fate_visited_rooms.clear()
	_room_fate_wave_queued.clear()
	_fate_elite_reservation_serial = 0
	_fate_bounty_queues.clear()
	_fate_drop_quality_rules.clear()
	_room_fate_bounties.clear()
	_room_fate_clear_currency.clear()
	_room_zero_currency.clear()
	_room_enemy_hp_multipliers.clear()
	_room_enemy_damage_multipliers.clear()
	_room_currency_multipliers.clear()
	_extraction_enemy_speed_multiplier = 1.0
	_update_fate_extraction_slow()
	for beacon_value in get_tree().get_nodes_in_group("extraction_beacon_3d"):
		var beacon := beacon_value as ExtractionBeacon3D
		if beacon != null and is_ancestor_of(beacon):
			beacon.apply_fate_time_multiplier(1.0 / _extraction_time_multiplier)
	_extraction_time_multiplier = 1.0


const WORLD_FATE_SAVE_DEFAULTS := {
	"_next_chest_quality_boost": 0, "_extra_loot_next_chest_count": 0, "_next_chest_max_rarity": "",
	"_next_room_enemy_count": 0, "_next_room_elite_configs": [], "_fate_elite_reservation_serial": 0,
	"_next_room_clear_currency": 0, "_next_room_enemy_hp_multiplier": 1.0,
	"_next_room_enemy_damage_multiplier": 1.0, "_next_room_currency_multiplier": 1.0,
	"_world_currency_multiplier": 1.0,
	"_fate_visited_rooms": {}, "_fate_bounty_queues": [], "_fate_drop_quality_rules": [],
	"_room_fate_bounties": {}, "_room_fate_clear_currency": {}, "_room_zero_currency": {},
	"_room_enemy_hp_multipliers": {}, "_room_enemy_damage_multipliers": {}, "_room_currency_multipliers": {},
	"_room_fate_wave_queued": {}, "_extraction_time_multiplier": 1.0, "_extraction_enemy_speed_multiplier": 1.0,
}


func export_world_fate_snapshot() -> Dictionary:
	var state: Dictionary = {}
	for key in WORLD_FATE_SAVE_DEFAULTS:
		var value: Variant = get(key)
		state[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	var exploration: Dictionary = {}
	for key in ["_revealed", "_hidden_room_types", "_visited_room_types"]:
		exploration[key] = minimap.get(key).duplicate(true)
	var triggers: Dictionary = {}
	if _map_fate_triggers != null:
		for type in MapFateTriggers.TriggerType.values():
			triggers[str(type)] = {
				"count": _map_fate_triggers._counters.get(type, 0),
				"used": _map_fate_triggers._triggered_this_run.get(type, false),
				"age": maxf(0.0, Time.get_ticks_msec() / 1000.0 - float(_map_fate_triggers._last_trigger_time.get(type, -999.0))),
			}
	return {"version": 1, "state": state, "exploration": exploration, "triggers": triggers}


func import_world_fate_snapshot(value: Variant) -> bool:
	# Old temporary-key fields are intentionally not part of WORLD_FATE_SAVE_DEFAULTS.
	_temporary_room_keys = 0
	_temporary_key_floor = ""
	var previous_time := _extraction_time_multiplier
	# 恢复不是退役精英预约：不调用会 settle 的 reset_world_fate_state。
	for key in WORLD_FATE_SAVE_DEFAULTS:
		var initial: Variant = WORLD_FATE_SAVE_DEFAULTS[key]
		if initial is Array:
			get(key).clear()
		elif initial is Dictionary:
			set(key, initial.duplicate(true))
		else:
			set(key, initial)
	for beacon_value in get_tree().get_nodes_in_group("extraction_beacon_3d"):
		if beacon_value is ExtractionBeacon3D and is_ancestor_of(beacon_value):
			beacon_value.apply_fate_time_multiplier(1.0 / maxf(0.01, previous_time))
	if not value is Dictionary or value.get("version", 0) != 1:
		return false
	var state := Player3D.read_fate_snapshot_fields(value.get("state"), WORLD_FATE_SAVE_DEFAULTS, ["_next_chest_quality_boost", "_extra_loot_next_chest_count"])
	if state.is_empty() or state["_next_chest_max_rarity"] not in ["", "common", "uncommon", "rare", "epic", "legendary"]:
		return false
	for key in ["_next_room_enemy_hp_multiplier", "_extraction_time_multiplier", "_extraction_enemy_speed_multiplier"]:
		if float(state[key]) <= 0.0:
			return false
	for key in WORLD_FATE_SAVE_DEFAULTS:
		if not WORLD_FATE_SAVE_DEFAULTS[key] is Dictionary:
			continue
		for id in state[key]:
			var flag: bool = key in ["_fate_visited_rooms", "_room_zero_currency", "_room_fate_wave_queued"]
			if not id is String or id.is_empty() or (flag and state[key][id] != true) or (not flag and not Player3D.is_fate_snapshot_number(state[key][id], 0, 2147483647)):
				return false
	for key in ["_fate_bounty_queues", "_fate_drop_quality_rules"]:
		var defaults: Dictionary = {"rooms": 0, "amount": 0, "zero_rooms": 0} if key == "_fate_bounty_queues" else {"every": 1, "tiers": 0, "count": 0}
		var rules: Array[Dictionary] = []
		for row in state[key]:
			var rule := Player3D.read_fate_snapshot_fields(row, defaults)
			if rule.is_empty() or (key == "_fate_drop_quality_rules" and rule["every"] < 1):
				return false
			rules.append(rule)
		state[key] = rules
	for config in state["_next_room_elite_configs"]:
		if not config is Dictionary or not config.get("elite_id") is String or not config.get("encounter_instance_id") is String or config.get("elite_id", "").is_empty() or config.get("encounter_instance_id", "").is_empty():
			return false
		for key in ["hp", "max_hp", "damage", "speed", "floor"]:
			if not Player3D.is_fate_snapshot_number(config.get(key, 0), 0, 2147483647):
				return false
	var exploration := Player3D.read_fate_snapshot_fields(value.get("exploration", {}), {"_revealed": {}, "_hidden_room_types": {}, "_visited_room_types": {}})
	if exploration.is_empty():
		return false
	var triggers := value.get("triggers", {}) as Dictionary
	if not triggers.is_empty() and _map_fate_triggers != null:
		for type in MapFateTriggers.TriggerType.values():
			var row := triggers.get(str(type), {}) as Dictionary
			if row.is_empty() or not Player3D.is_fate_snapshot_number(row.get("count"), 0, 2147483647, true) or row.get("used") not in [true, false] or not Player3D.is_fate_snapshot_number(row.get("age"), 0.0, 315360000.0):
				return false
	for key in exploration:
		for id in exploration[key]:
			if not id is String or exploration[key][id] != true:
				return false
	for key in state:
		if WORLD_FATE_SAVE_DEFAULTS[key] is Array:
			get(key).assign(state[key])
		else:
			set(key, state[key])
	for key in exploration:
		minimap.set(key, exploration[key].duplicate(true))
	if not triggers.is_empty() and _map_fate_triggers != null:
		for type in MapFateTriggers.TriggerType.values():
			var row := triggers[str(type)] as Dictionary
			_map_fate_triggers._counters[type] = int(row["count"])
			_map_fate_triggers._triggered_this_run[type] = bool(row["used"])
			_map_fate_triggers._last_trigger_time[type] = Time.get_ticks_msec() / 1000.0 - float(row["age"])
	minimap.queue_redraw()
	for beacon_value in get_tree().get_nodes_in_group("extraction_beacon_3d"):
		if beacon_value is ExtractionBeacon3D and is_ancestor_of(beacon_value):
			beacon_value.apply_fate_time_multiplier(_extraction_time_multiplier)
	return true


func get_world_fate_snapshot() -> Dictionary:
	return {
		"next_chest_quality": _next_chest_quality_boost,
		"next_chest_extra": _extra_loot_next_chest_count,
		"next_room_enemy_count": _next_room_enemy_count,
		"next_room_enemy_hp_multiplier": _next_room_enemy_hp_multiplier,
		"next_room_enemy_damage_multiplier": _next_room_enemy_damage_multiplier,
		"next_room_currency_multiplier": _next_room_currency_multiplier,
		"currency_multiplier": _world_currency_multiplier,
		"bounty_queues": _fate_bounty_queues.duplicate(true),
		"temporary_keys": 0,
		"next_room_elite_count": _next_room_elite_configs.size(),
		"next_chest_max_rarity": _next_chest_max_rarity,
		"extraction_time_multiplier": _extraction_time_multiplier,
	}


func apply_curse_to_current_room(damage_multiplier: float, currency_multiplier: float = 1.0) -> Dictionary:
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null or room.cleared or not _room_wave_totals.has(_current_room_id):
		return {"success": false, "error": "room_not_in_combat", "message": "当前没有可诅咒的战斗，未消耗命运"}
	_room_enemy_damage_multipliers[_current_room_id] = float(_room_enemy_damage_multipliers.get(_current_room_id, 1.0)) * damage_multiplier
	_room_currency_multipliers[_current_room_id] = float(_room_currency_multipliers.get(_current_room_id, 1.0)) * currency_multiplier
	for value in _enemy_nodes_by_room.get(_current_room_id, []):
		if not is_instance_valid(value):
			continue
		var enemy := value as Enemy3D
		if enemy != null and enemy.ai_state != "dead":
			enemy.contact_damage = maxi(0, int(round(enemy.contact_damage * damage_multiplier)))
	return {"success": true, "message": "本房所有波次诅咒已生效"}


func apply_bless_dead(hp_threshold: float, survive_duration: float, damage_bonus: float) -> void:
	player.apply_character_fate_modifier({"modifier": "survival_blessing", "hp_threshold": hp_threshold, "survive_duration": survive_duration, "damage_bonus": damage_bonus})


func _tick_bless_dead(delta: float) -> void:
	if not _completed and player != null:
		player.update_fate_survival(delta)
	_update_fate_extraction_slow()


func _fate_floor_key(room: DungeonRoom3D) -> String:
	return str(room.get_meta("floor_number", room.position.y)) if room != null else ""


func _expire_temporary_room_keys(_floor_key: String) -> void:
	# 旧命运卡字段保留兼容，但临时钥匙永不创建。
	_temporary_room_keys = 0
	_temporary_key_floor = ""


func _update_fate_extraction_slow() -> void:
	for value in $ActiveEnemies.get_children():
		var enemy := value as Enemy3D
		if enemy == null or enemy.ai_state == "dead":
			continue
		var multiplier := 1.0
		if not is_equal_approx(_extraction_enemy_speed_multiplier, 1.0):
			for beacon_value in get_tree().get_nodes_in_group("extraction_beacon_3d"):
				var beacon := beacon_value as ExtractionBeacon3D
				if beacon != null and is_ancestor_of(beacon) and beacon.is_in_active_sync_area(enemy.global_position):
					multiplier = _extraction_enemy_speed_multiplier
					break
		var previous := float(enemy.get_meta("fate_extraction_speed", 1.0))
		if not is_equal_approx(previous, multiplier):
			enemy.move_speed = enemy.move_speed / previous * multiplier
			enemy.set_meta("fate_extraction_speed", multiplier)


func handle_esc() -> void:
	if _workbench_panel != null and is_instance_valid(_workbench_panel):
		_workbench_panel.queue_free()
	_workbench_panel = null
	_sync_player_input_lock()


## 本房首领是否**已被击杀**。与 `room.cleared` 是两条独立事实：
## Boss 倒下后增援可能还在跑，此时本函数为 true、`room.cleared` 仍为 false。
func is_room_boss_defeated(room_id: String) -> bool:
	return bool(_boss_defeated_rooms.get(room_id, false))


## 登记首领阵亡。幂等 —— 重复登记不重复发信号（下游据此开闸，重放会让护栏
## 在「已开」与「再开」之间抖动）。
func _mark_room_boss_defeated(room_id: String) -> void:
	if room_id.is_empty() or is_room_boss_defeated(room_id):
		return
	_boss_defeated_rooms[room_id] = true
	room_boss_defeated.emit(room_id)
	# 首领箱挂在「首领阵亡」而不是「房间肃清」上：Boss 倒下后增援可能还在跑，
	# `room.cleared` 要等它们全清 —— 玩家会在原地等一只永远不该决定奖励的杂兵。
	call_deferred("_ensure_boss_chest_drop", room_id)


func _mark_room_cleared(room: DungeonRoom3D, _spawn_key: bool) -> void:
	if room == null or _has_budgeted_preplaced(room.room_id):
		return
	if room.room_type == "EVENT" and _event_room_has_authored_combat(room):
		if _room_has_pending_combat(room) or (_event_requires_resolution_for_clear(room) and not _resolved_event_rooms.has(room.room_id)):
			return
	var was_cleared := room.cleared
	room.cleared = true
	# 小地图的绿色弹夹标记（原作"已清 + 可传送"那个图形）只认这一处状态，
	# 不另立一套"清理"口径 —— 否则地图上的"已清"和玩法里的"已清"会分叉。
	if minimap != null:
		minimap.mark_room_cleared(room.room_id)
	# 踩点遭遇的房间：肃清即解封 —— 门扇恢复可交互，玩家可以开门离开。
	_room_encounter_active.erase(room.room_id)
	set_room_seal(room.room_id, false)
	# 解封之后的关卡级收尾钩子（基类空实现）。
	# flow 关卡在这里把门**自动推开** —— EGT 清完怪门就开，不需要玩家按 E。
	# 放在 `set_room_seal(false)` 之后：钩子里要用"已解封"的状态去推门。
	_on_room_unsealed(room)
	if _boss_reinforcement_states.has(room.room_id):
		(_boss_reinforcement_states[room.room_id] as Dictionary)["stopped"] = true
	_cancel_room_wave_intermission(room.room_id)
	_update_wave_hud(room.room_id)
	if not was_cleared:
		if _room_had_combat(room.room_id):
			_record_character_experience("clear", room.room_id, "combat")
		player.on_fate_room_cleared(room.room_id)
		room_cleared.emit(room)
		_emit_flow_bark(room.room_id, "clear")
		# 传送支线的两道锁都吃「已清内容房数」：
		#   · 入口木板：入口房清完才可破（设计 §5.2）
		#   · 撤离门：已清 ≥ ceil(总数×0.4) 解锁（设计 §6.2）
		# 放在这里而不是每帧轮询 —— 这两个值只会随清房变化。
		_refresh_secret_locks_after_clear()
		var clear_report := _reward_coordinator.resolve_clear(
			room.reward_plan,
			maxi(1, visual_theme.difficulty_rank),
			"room_clear:%s" % room.room_id
		)
		_deliver_ground_rewards(
			room, clear_report.get("grants", []), room.global_position,
			"clear:%s" % room.room_id
		)
	if not was_cleared:
		var bounty := int(_room_fate_bounties.get(room.room_id, 0)) + int(_room_fate_clear_currency.get(room.room_id, 0))
		_grant_run_currency(bounty)
		_refresh_loot_label()
	# 2026-12-02 业主口径：清怪完成**不再掉普通宝箱** —— 普通箱改由「进房时三处点位掷一次」
	# 产生（见 `_ensure_room_spot_chest`）。清房只剩一件事：按配置自动开命运卡三选一。
	# Boss 保底箱不在这里，挂在 `_mark_room_boss_defeated` 上。
	if not was_cleared:
		# 2026-12-02 业主口径：「打完所有怪不要立刻弹出，间隔个 1 秒再弹出」。
		# 用队列 + 倒计时而不是 `create_timer` 的 await：await 会把这个函数拉成协程，
		# 而它被击杀链同步调用 —— 一旦挂起，`room_cleared.emit` 之后的所有收尾都会延后一帧。
		#
		# 2026-12-02 追加（业主：「统一成怪物清理后弹出命运卡购买界面」）：
		# **只有真打过怪的房才排队**。`room.cleared` 不是「怪物清理完」的同义词 ——
		# 空房 / 无编排战斗房进房即放行，终波已处理的房要等开门修复才补 clear。
		# 那两种时机都不该弹购买页；见 `_room_combat_engaged` 的注释。
		if _room_had_combat(room.room_id):
			_queue_clear_fate_offer(room.room_id, CLEAR_FATE_OFFER_DELAY_S)


## 本房该不该产出「房间钥匙」奖励（= 本房的门是否消耗钥匙）。
## （同一判据也给 HUD 目标文案用：不消耗钥匙时不提「用钥匙开门」。）
## 钥匙的唯一用途是开下一扇门；若本房所有门都不消耗钥匙（和平区如 98F 区块00），
## 钥匙就是永远用不掉的垃圾道具 —— 必须一并不发。
## ⛔ 这里必须**自检**，不能只信调用方的 `spawn_key` 形参：
## `_on_room_entered()` 的「重进已探索房间」分支是无条件调用本函数的，
## 于是玩家回头走一趟刚清过的和平区，地上就会掉出一把钥匙（2026-09-22 人报截图）。
func _room_produces_room_key(_room: DungeonRoom3D) -> bool:
	# 房间钥匙已整体退役；保留查询接口供旧调用点读取 false。
	return false


func _ensure_room_key_reward(_room: DungeonRoom3D) -> void:
	# 兼容旧调用点；房间钥匙已退役，不再创建任何奖励实体。
	return


func _spawn_room_key(_room: DungeonRoom3D) -> void:
	# 兼容旧调用点；房间钥匙已退役，不再创建任何奖励实体。
	return


func _find_supported_spawn_position(
	requested_world_position: Vector3,
	fallback_world_position: Vector3
) -> Vector3:
	var world := get_world_3d()
	if world == null:
		return requested_world_position
	for candidate in [requested_world_position, fallback_world_position]:
		var query := PhysicsRayQueryParameters3D.create(
			candidate + Vector3.UP * 3.0,
			candidate + Vector3.DOWN * 4.0,
			1
		)
		query.collide_with_areas = false
		query.hit_back_faces = true
		if player != null and is_instance_valid(player):
			query.exclude = [player.get_rid()]
		var hit := world.direct_space_state.intersect_ray(query)
		if (
			not hit.is_empty()
			and (hit.get("normal", Vector3.ZERO) as Vector3).y >= 0.55
		):
			return (hit.get("position", candidate) as Vector3) + Vector3.UP * 0.05
	return fallback_world_position + Vector3.UP * 0.05


func _on_room_key_collected(_room_id: String) -> void:
	# 旧节点兼容回调：退役钥匙不再改变任何运行时状态。
	return


## 房间三处点位的刷箱结算（2026-12-02 业主口径）。
##
## **时机从「清怪完成」挪到「进房」**：推门就看见（或看不见）箱子，
## 「这间要不要打」在进门三秒内就能决定 —— 这正是「刷宝箱」要的探索感。
## 清怪完成时**不再**产生任何普通箱。
##
## 四个判据，缺一条都会出错：
##   · 服务未配置 ⇒ 什么都不做（塔楼 / 未声明该段的关卡逐字不变）；
##   · **Boss 房不走这里**：首领箱挂在 `_mark_room_boss_defeated` 上，
##     否则「Boss 阵亡但增援未清」时会先不发，等杂兵清完才补一只；
##   · **无怪房 / 固定宝箱房不走这里**：前者没有「打不打」这个决定，后者已有手摆箱；
##   · 非内容房（入口 / 撤离 / 商店）不结算。
##
## 幂等：`_clear_drop_settled` 一房一条，重进房间只补没落地的箱子，不重掷。
func _ensure_room_spot_chest(room: DungeonRoom3D) -> void:
	if not _clear_drop_service.is_configured():
		return
	if room == null or not is_instance_valid(room):
		return
	if not _is_content_room(room):
		return
	if room.room_type == "BOSS":
		return
	# 「本房没有敌群」的唯一事实所有者，与清房判据同源。
	# 用 `authored_layout_peaceful` 而不是房型：flow 关卡走廊的 `room_type` 是空串、
	# 商店是 MERCHANT、Boss 前厅是 UPGRADE —— 都不在 `NON_CONTENT_ROOM_TYPES` 里。
	if room.authored_layout_peaceful:
		return
	# 设计期已声明固定宝箱的奖励房不参与点位刷箱（否则固定 1 只 + 随机 1 只）。
	if not room.chest_placements.is_empty():
		return
	if _clear_drop_settled.has(room.room_id):
		return
	if not _clear_drop_plans.has(room.room_id):
		return
	_apply_clear_drop(room, _clear_drop_plans[room.room_id], "spot_chest:%s" % room.room_id)


## 点位落点：`spot_index` 指向 `DungeonRoom3D.get_chest_spots()` 的一处。
##
## 2026-12-03：点位可以是**业主手摆的 `ChestSpot3D`**（`authored = true`），
## 也可以是没有摆点位的房间退回的程序化点位（`authored = false`）。
## 两者都返回 `{offset, rotation_deg, authored}`；`authored` 决定要不要在落地时
## 再走一次吸附/玩家避让 —— 手摆的坐标不能被代码挪回去。
## 越界 / 空表一律退回房心 —— 不能让一次配置手误把整只箱子丢掉。
func _spot_chest_spot(room: DungeonRoom3D, spot_index: int) -> Dictionary:
	if room == null:
		return {"offset": Vector2.ZERO, "rotation_deg": 0.0, "authored": false}
	var spots := room.get_chest_spots()
	if spots.is_empty():
		return {"offset": _clear_drop_offset(room), "rotation_deg": 0.0, "authored": false}
	return spots[clampi(spot_index, 0, spots.size() - 1)]


## 兼容：只要坐标的旧调用点。
func _spot_chest_offset(room: DungeonRoom3D, spot_index: int) -> Vector2:
	var spot := _spot_chest_spot(room, spot_index)
	var offset: Vector2 = spot.get("offset", Vector2.ZERO)
	return offset


## 清房完成自动开命运卡三选一（2026-12-02 恢复业主旧口径）。
##
## 触发条件四层：
##   · 本房计划里 `clear_fate_offer` 为真（`ClearDropService` 按 seed 掷，读档不重掷）；
##   · 本房是**有敌群的内容房**（和平房 / 固定箱房 / 商店不弹）；
##   · 本房**真出过算清房的怪**（`_room_had_combat`）—— 空房与无编排战斗房不弹；
##   · 本房这一轮才第一次清（`_mark_room_cleared` 的 `not was_cleared` 分支）
##     或读档后 `_fate_pickup_claimed` 里还没有这条凭据。
##
## 与宝箱的关系：宝箱**不再掉 `item_fate_card_drop`**，普通房命运卡改由这里直接开购买页。
## 所以这个弹窗是普通房命运卡的唯一来源，不能静默失败 —— 暂时性阻塞要重试。
##
## `pickup_id` 用 `room_clear:<room_id>`：与宝箱凭据的 `chest:...` 分属两个命名空间，
## 同一套 `_fate_pickup_claimed` 记账不会互相覆盖。
func _open_room_clear_fate_offer(room: DungeonRoom3D) -> void:
	if room == null or not is_instance_valid(room):
		return
	if not _clear_drop_service.is_configured():
		return
	if not _is_content_room(room) or room.authored_layout_peaceful:
		_forget_clear_fate_offer(room.room_id)
		return
	# **必须已清房**：本函数在 `_on_room_entered` 里也会被补调（读档 / 重进），
	# 少了这一条，玩家第一次推门就会看到一张「清房奖励」的购买页。
	if not room.cleared:
		return
	# 2026-12-02 业主口径：「统一成怪物清理后弹出命运卡购买界面」。
	# 原判据是 `spawn_placements.is_empty()`（拿盒位当「有怪」的代理），这会误伤两类房：
	# 踩点遭遇房**本来就没有盒位**却满房是怪，被判成空房一辈子不弹；
	# 而摆了几个盒位、实际一只算清房的怪都没出的房，仍会弹。
	# 现在只认「本房实到过算清房的怪」。Boss 房由首领本体的实到记账覆盖，不需要特例。
	if not _room_had_combat(room.room_id):
		_forget_clear_fate_offer(room.room_id)
		return
	var plan := _clear_drop_plans.get(room.room_id, {}) as Dictionary
	if plan.is_empty() or not bool(plan.get("clear_fate_offer", false)):
		_forget_clear_fate_offer(room.room_id)
		return
	var pickup_id := "room_clear:%s" % room.room_id
	if _fate_pickup_claimed.has(pickup_id):
		_forget_clear_fate_offer(room.room_id)
		return
	if _door_fate_active or _fate_overlay_closing or _has_exclusive_modal() or get_tree().paused:
		_queue_clear_fate_offer(room.room_id, CLEAR_FATE_OFFER_RETRY_S)
		return
	if not _show_door_fate_choices("room_clear", pickup_id, {"source_room_id": room.room_id}):
		# 报价索引缺失 / 卡池为空属于配置问题，重试也等不到；只留一条警告并出队。
		push_warning("[Dungeon3D] 清房命运卡报价失败，已跳过：%s" % room.room_id)
		_forget_clear_fate_offer(room.room_id)
		return
	_forget_clear_fate_offer(room.room_id)
	_fate_pickup_claimed[pickup_id] = true
	_queue_runtime_autosave("room_clear_fate_offer_opened")
	if is_instance_valid(_fate_tutorial):
		_fate_tutorial.call("notify_offer_open", pickup_id, _fate_door_offer_id)


## 进房补投（读档 / 走回已清房）。
##
## 只在「本房清过、真打过仗、凭据未认领、计划允许」时把这条报价**排进队列**，
## 由 `_tick_pending_clear_fate_offer` 走完 1 秒再开窗 —— 与清怪当场那条路径完全一致。
## ⛔ 不要在这里直接 `_open_room_clear_fate_offer()`：那会变成「推门即弹」。
func _resume_room_clear_fate_offer(room: DungeonRoom3D) -> void:
	if room == null or not is_instance_valid(room) or not room.cleared:
		return
	if not _clear_drop_service.is_configured():
		return
	if not _is_content_room(room) or room.authored_layout_peaceful:
		return
	if not _room_had_combat(room.room_id):
		return
	var plan := _clear_drop_plans.get(room.room_id, {}) as Dictionary
	if plan.is_empty() or not bool(plan.get("clear_fate_offer", false)):
		return
	if _fate_pickup_claimed.has("room_clear:%s" % room.room_id):
		return
	_queue_clear_fate_offer(room.room_id, CLEAR_FATE_OFFER_DELAY_S)


## 本房是否**真打过仗** —— 判定见 `_room_combat_engaged` 的注释。
##
## 只认这一本账，不再拿 `room.cleared` 或 `spawn_placements` 反推：
## 那两条都是**设计意图**，不是「怪物确实上场过」的事实，而这正是本次要修的分歧来源。
## 旧档的反推在 `_restore_room_runtime_state()` 里做一次，结果照样落进这本账。
func _room_had_combat(room_id: String) -> bool:
	return not room_id.is_empty() and bool(_room_combat_engaged.get(room_id, false))


## 入队并定一个等待秒数。同一间房重复入队取**较晚**的那个时刻：
## 「清房 1 秒后弹」与「被模态挡住、0.5 秒后重试」可能先后落在同一帧，
## 后一次不能把前一次的停顿缩短。
func _queue_clear_fate_offer(room_id: String, delay_sec: float) -> void:
	if room_id.is_empty():
		return
	if not _pending_clear_fate_offers.has(room_id):
		_pending_clear_fate_offers.append(room_id)
	_clear_fate_offer_delays[room_id] = maxf(
		float(_clear_fate_offer_delays.get(room_id, 0.0)), maxf(0.0, delay_sec)
	)


func _release_fate_preview() -> void:
	if not _fate_preview_room_id.is_empty():
		RuntimePerformanceManager.release_texture_preview(self)
		_fate_preview_room_id = ""


## 只用本地种子创建新候选。预览期间不推进报价序号，开窗时按最新状态重新计算。
func _draw_fate_offer(pickup_id: String) -> Array[FateCard]:
	var offer_rng := RandomNumberGenerator.new()
	offer_rng.seed = hash("%d|%s|fate_offer" % [run_seed, pickup_id])
	return (
		_gate_expedition_fate_offer()
		if uses_dynamic_fate_economy()
		else FateCardPresets.draw_offer(3, offer_rng, get_runtime_map_id())
	)


## 出队（已弹过 / 配置不可用 / 房间没了）。
func _forget_clear_fate_offer(room_id: String) -> void:
	if room_id == _fate_preview_room_id:
		_release_fate_preview()
	_pending_clear_fate_offers.erase(room_id)
	_clear_fate_offer_delays.erase(room_id)


## 队列滴答。逐房倒计时，到 0 才尝试开窗；与 `_tick_pending_clear_chest` 同节拍。
##
## **只在当前房开窗**，但走开不再把这条排队丢掉（2026-12-02）：清房到弹窗之间隔 1 秒，
## 玩家完全可能正好在这 1 秒里推门走人。旧实现在这里 `_forget_clear_fate_offer()`，
## 于是「打完怪 → 刚好走出去」的房永远拿不到这张卡，而凭据也没被认领 ——
## 下次推回这间房（`_on_room_entered` 的补调）才弹，表现就是「一开门就弹卡」，
## 与业主说的「开门那一下判定过关」是同一个观感。现在改为**冻结倒计时、原地等待**：
## 玩家回来时接着走完剩下的一点时间，弹窗仍然只发生在他清完怪的那间房里。
func _tick_pending_clear_fate_offer(delta: float) -> void:
	if not _fate_preview_room_id.is_empty() and _fate_preview_room_id != _current_room_id:
		_release_fate_preview()
	_fate_ui_resources.tick(not _fate_preview_room_id.is_empty() or _door_fate_active)
	if _pending_clear_fate_offers.is_empty():
		return
	# 先清掉房间已不存在的排队（流送释放 / 换局）。**只删这类确定失效的**，
	# 玩家离开本房不算失效 —— 他随时会走回来。
	var index := 0
	while index < _pending_clear_fate_offers.size():
		var queued_id := str(_pending_clear_fate_offers[index])
		if _room_by_id.has(queued_id):
			index += 1
			continue
		_forget_clear_fate_offer(queued_id)
	# **只推进当前房的那一条**：别的房间既不计时也不开窗，但不丢弃。
	# 旧实现只看队首，一个永远不满足条件的队首会把后面所有房间的卡都堵死。
	var room_id := _current_room_id
	if room_id.is_empty() or not _pending_clear_fate_offers.has(room_id):
		return
	var remaining := float(_clear_fate_offer_delays.get(room_id, 0.0)) - delta
	if remaining > 0.0:
		_clear_fate_offer_delays[room_id] = remaining
		if _fate_preview_room_id != room_id and remaining > CLEAR_FATE_OFFER_RETRY_S:
			var plan := _clear_drop_plans.get(room_id, {}) as Dictionary
			if bool(plan.get("clear_fate_offer", false)) and _room_had_combat(room_id):
				_fate_preview_room_id = room_id
				FateCardView.scan_material()
				var candidates := _draw_fate_offer("room_clear:" + room_id)
				RuntimePerformanceManager.prepare_texture_preview(self, FateCardView.preview_paths(candidates))
		return
	_clear_fate_offer_delays[room_id] = 0.0
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		_forget_clear_fate_offer(room_id)
		return
	_open_room_clear_fate_offer(room)


## 首领箱：**保底一只**，不掷概率。挂在首领阵亡上，见 `_mark_room_boss_defeated`。
func _ensure_boss_chest_drop(room_id: String) -> void:
	if not _clear_drop_service.is_configured() or _clear_drop_settled.has(room_id):
		return
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		return
	if not _clear_drop_plans.has(room_id):
		return
	_apply_clear_drop(room, _clear_drop_plans[room_id], "boss_drop:%s" % room_id)


## 箱、小包和追加枪独立记账；单件落地避免批量出口的部分失败被误当作前缀成功。
func _apply_clear_drop(room: DungeonRoom3D, drop: Dictionary, context: String) -> void:
	if drop.is_empty() or room == null or _clear_drop_settled.has(room.room_id):
		return
	var ledger := _clear_drop_delivery.get(room.room_id, {}) as Dictionary
	_clear_drop_delivery[room.room_id] = ledger
	var kind := str(drop.get("kind", "none"))
	if not bool(ledger.get("chest_done", false)):
		if kind == "spot_chest" or kind == "chest":
			var chest_config := _prepare_story_boss_chest_config(room, (drop.get("chest", {}) as Dictionary).duplicate(true))
			var chest_id := str(chest_config.get("id", ""))
			var existing := room.get_persistent_detail_state("treasure_chests")
			if existing.has(chest_id):
				ledger["chest_done"] = true
			else:
				# `spot_chest` 用房间点位表；`chest`（旧计划 / Boss 保底）仍旧走房心锚点。
				var offset := _clear_drop_offset(room)
				var rotation_deg := 0.0
				var trust_offset := false
				if kind == "spot_chest":
					var spot := _spot_chest_spot(room, int(drop.get("spot_index", 0)))
					offset = spot.get("offset", Vector2.ZERO)
					rotation_deg = float(spot.get("rotation_deg", 0.0))
					# 业主手摆的点位：坐标与朝向原样使用，不再吸附、不再避让玩家。
					trust_offset = bool(spot.get("authored", false))
				ledger["chest_done"] = (
					room.spawn_runtime_chest(chest_config, offset, rotation_deg, trust_offset) != null
				)
		else:
			ledger["chest_done"] = true
	for channel in ["grants", "additional_weapon", "item"]:
		var done_key := "%s_done" % channel
		if bool(ledger.get(done_key, false)):
			continue
		var pending_key := "%s_pending" % channel
		if not ledger.has(pending_key):
			var event_id := "%s:%s" % [context, channel]
			var report: Dictionary
			if channel == "additional_weapon":
				report = CHEST_REWARD_SERVICE_SCRIPT.resolve_additional_weapon(drop, run_seed, room.room_id, event_id, maxi(1, visual_theme.difficulty_rank), _run_id)
			else:
				var entries: Array = []
				var descriptors: Array = drop.get("grants", []) if channel == "grants" else ([drop["item"]] if kind == "item" else [])
				for descriptor: Dictionary in descriptors:
					entries.append({"kind": "item", "item_id": str(descriptor.get("item_id", "")), "count": int(descriptor.get("count", 1)), "merge_same_item": false})
				if entries.is_empty():
					report = {"ok": true, "grants": []}
				else:
					report = RewardService.resolve({"spec_id": event_id, "entries": entries}, {"seed": run_seed, "floor": maxi(1, visual_theme.difficulty_rank), "salt": event_id})
			if not bool(report.get("ok", false)) or not (report.get("rejected", []) as Array).is_empty():
				return
			ledger[pending_key] = (report.get("grants", []) as Array).duplicate(true)
		var pending := ledger[pending_key] as Array
		while not pending.is_empty():
			var delivery := _deliver_ground_rewards(room, [pending[0]], room.global_position, "%s:%s" % [context, channel])
			if (delivery.get("granted", []) as Array).size() != 1:
				return
			pending.pop_front()
		ledger[done_key] = true
	if not bool(ledger.get("chest_done", false)):
		return
	_clear_drop_settled[room.room_id] = true
	_queue_runtime_autosave("clear_drop_delivered")


## 通用箱优先房心；关卡可以提供专用锚点，仍由房间做相同的净空校验。
func _clear_drop_offset(_room: DungeonRoom3D) -> Vector2:
	return Vector2.ZERO


## 落点暂被占用时，在当前房用原冻结奖励重试，不重复交付已完成的频道。
func _tick_pending_clear_chest(delta: float) -> void:
	if not _clear_drop_delivery.has(_current_room_id) or _clear_drop_settled.has(_current_room_id):
		_clear_chest_retry_elapsed = 0.0
		return
	var ledger := _clear_drop_delivery[_current_room_id] as Dictionary
	if bool(ledger.get("chest_done", false)) or not _clear_drop_plans.has(_current_room_id):
		return
	var drop := _clear_drop_plans[_current_room_id] as Dictionary
	var drop_kind := str(drop.get("kind", ""))
	if drop_kind != "chest" and drop_kind != "spot_chest":
		return
	_clear_chest_retry_elapsed += delta
	if _clear_chest_retry_elapsed < 0.5:
		return
	_clear_chest_retry_elapsed = 0.0
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if not is_instance_valid(room):
		return
	if is_room_boss_defeated(room.room_id):
		_ensure_boss_chest_drop(room.room_id)
	else:
		_ensure_room_spot_chest(room)


## 取「从 `room_id` 走向 `target_room_id` 这扇门」的策略：**优先房间声明的那份**，
## 缺失才回落到 `_door_policy_for_edge()`。`door_policies` 是按**门方向**存的，
## 所以这里先用 `door_targets` 把目标房反查回方向。
func _door_policy_towards(room_id: String, target_room_id: String) -> Dictionary:
	var policy: Dictionary = {}
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room != null:
		var declared: Dictionary = room.door_policies
		var targets: Dictionary = room.door_targets
		for direction in targets.keys():
			if str(targets[direction]) != target_room_id:
				continue
			if declared.has(direction):
				policy = (declared[direction] as Dictionary).duplicate(true)
				break
	if policy.is_empty():
		policy = _door_policy_for_edge(room_id, target_room_id)
	# 旧关卡数据里的 requires_key 只读兼容，不恢复普通门钥匙门槛。
	policy["requires_key"] = false
	return policy


func _room_door_needs_clear(room: DungeonRoom3D, target_id: String) -> bool:
	return not room.cleared and bool(_door_policy_towards(room.room_id, target_id).get("requires_clear", true))


func _refresh_room_door_indicators() -> void:
	if _door_status_room_id != _current_room_id:
		_project_room_door_indicators(_door_status_room_id, false)
		_door_status_room_id = _current_room_id
	_project_room_door_indicators(_door_status_room_id, true)


func _project_room_door_indicators(room_id: String, active: bool) -> void:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null:
		return
	for direction: String in room.door_targets:
		var door := room.get_door_node(direction)
		if door == null or not door.has_status_indicator():
			continue
		var target_id := str(room.door_targets[direction])
		var edge := _edge_key(room_id, target_id)
		var pending := _pending_room_door_open_edges.has(edge)
		var discoverable := active and (not door.is_open or pending)
		var state := RoomDoorStatus3D.SignalState.NORMAL
		if discoverable:
			if (
				_completed or _room_is_sealed(room_id) or _door_fate_active
				or (not bool(_open_edges.get(edge, false)) and _room_door_needs_clear(room, target_id))
			):
				state = RoomDoorStatus3D.SignalState.LOCKED
			else:
				state = RoomDoorStatus3D.SignalState.READY
		var waiting := pending and not door.is_open and state == RoomDoorStatus3D.SignalState.READY
		door.show_status(state, discoverable, waiting)


func _try_open_room_door(target_room_id: String) -> bool:
	if target_room_id.is_empty() or _current_room_id.is_empty():
		return false
	# 封住期间一律拒绝，且**必须放在 `_open_edges` 早退之前**：
	# 来路那条边本来就是开启状态，否则会走到「通道已经开启」分支直接放行。
	if _room_is_sealed(_current_room_id):
		status_label.text = "通道已封锁 · 击退所有波次才能离开"
		return false
	if _door_fate_active:
		status_label.text = "先选择当前命运卡片，再开启下一扇门"
		return false
	var edge := _edge_key(_current_room_id, target_room_id)
	if _pending_room_door_open_edges.has(edge):
		status_label.text = "门扇开启中…"
		return true
	var current := _room_by_id.get(_current_room_id) as DungeonRoom3D
	var door := current.get_door_node_towards(target_room_id) if current != null else null
	var lowers := door != null and door.get_opening_style() == RoomDoor3D.OPENING_STYLE_LOWER
	var edge_open := bool(_open_edges.get(edge, false))
	if edge_open and (not lowers or door.is_open):
		# 边已开启也要刷新门视觉：默认开的 vertical edge
		# （如成顶↔99层基地）会在首次走到门附近时同时勾起门。
		_refresh_edge_visuals(_current_room_id, target_room_id, true)
		status_label.text = "通道已经开启"
		return true
	if current == null:
		return false
	if not edge_open:
		_repair_room_progress(current)
	if not edge_open and _room_door_needs_clear(current, target_room_id):
		if current.room_type == "EVENT":
			status_label.text = (
				"先清除本房异常敌群，才能开启房门"
				if _event_combat_rooms.has(current.room_id)
				else "先前往紫色光柱，按 E 结算房间事件"
			)
		else:
			status_label.text = "先清理当前房间，才能开启房门"
		return false
	_room_door_open_request_serial += 1
	var request := _room_door_open_request_serial
	_pending_room_door_open_edges[edge] = request
	status_label.text = "门扇开启中…"
	_open_room_edge_after_pause(_current_room_id, target_room_id, edge, request, door if lowers else null)
	return true


func _open_room_edge_after_pause(
	from_room_id: String, target_room_id: String, edge: String, request: int,
	lowering_door: RoomDoor3D = null
) -> void:
	var waits_for_panel := lowering_door != null
	await get_tree().create_timer(0.18, false).timeout
	if _pending_room_door_open_edges.get(edge, -1) != request:
		return
	if waits_for_panel and is_instance_valid(lowering_door) and not _completed and not _room_is_sealed(from_room_id):
		lowering_door.set_open(true)
		while (
			_pending_room_door_open_edges.get(edge, -1) == request
			and is_instance_valid(lowering_door) and lowering_door.is_open and lowering_door.is_in_motion()
		):
			await get_tree().process_frame
	# A seal can cancel this request and a retry can already own the same edge.
	if _pending_room_door_open_edges.get(edge, -1) != request:
		return
	_pending_room_door_open_edges.erase(edge)
	if _completed:
		return
	if waits_for_panel and (
		not is_instance_valid(lowering_door) or not lowering_door.is_open or _room_is_sealed(from_room_id)
	):
		return
	_open_edges[edge] = true
	if MonsterAIManager != null and player != null:
		MonsterAIManager.broadcast_sound_stimulus(player.global_position, 6.5, "door_open", player)
	minimap.set_edge_open(from_room_id, target_room_id, true)
	_refresh_edge_visuals(from_room_id, target_room_id, true)
	status_label.text = "通行门已开启"
	_refresh_loot_label()
	# 门只负责通行；旧 triggers_fate 配置不再创建新购卡事务。
	_update_room_streaming(from_room_id)


func try_open_room_door(target_room_id: String) -> bool:
	return _try_open_room_door(target_room_id)


## 保留旧内部命名供存档/UI共用；新 offer 只接受主动交互的世界凭据。
func _show_door_fate_choices(source := "", pickup_id := "", metadata: Dictionary = {}) -> bool:
	# 2026-12-02 起两种来源都合法：世界凭据（`pickup`）与清房自动报价（`room_clear`）。
	# 旧的门后 `triggers_fate` 自动弹窗仍不恢复 —— 那不是「清房」这件事的一部分。
	if (source != "pickup" and source != "room_clear") or pickup_id.is_empty() or _door_fate_active:
		return false
	var price_index := _fate_economy.price_index_for_room(str(metadata.get("source_room_id", ""))) if uses_dynamic_fate_economy() else 1
	if price_index < 0:
		return false
	var offer := _draw_fate_offer(pickup_id)
	if bool(metadata.get("fate_common_offer", false)):
		var allowed: Array[FateCard] = []
		for card in FateCardPresets.door_reward_presets():
			if preload("res://src/weapons/FateOfferPolicy.gd").allows(get_runtime_map_id(), card.get_stable_card_id()) and (_room_key_economy_enabled() or not _card_grants_room_key(card)):
				allowed.append(card)
		offer = FATE_ECONOMY_SERVICE_SCRIPT.ensure_common_offer(offer, allowed, run_seed, pickup_id)
	if offer.is_empty():
		return false
	_fate_offer_source = source
	_fate_offer_pickup_id = pickup_id
	_door_fate_choices.clear()
	_door_fate_purchased.clear()
	_fate_door_offer_id += 1
	# 报价基准属于凭据来源房，与交互位置、报价次数和当前清房数无关。
	_fate_offer_price_index = price_index
	_fate_door_quote.clear()
	for card_value in offer:
		var offered_card := card_value as FateCard
		if offered_card == null:
			continue
		# 2026-11-20：报价只按稀有度取固定售价，不看来源房、参考收益、门序号、种子与余额。
		_fate_door_quote[offered_card.get_stable_card_id()] = _fate_fixed_price(offered_card)
	var rules := preload("res://src/weapons/FateOfferPolicy.gd").policy(get_runtime_map_id())
	_fate_offer_policy_snapshot = {"policy_id": rules.get("policy_id", "global"), "revision": rules.get("revision", 0)}
	_door_fate_choices.assign(offer)
	# 三张卡全部出现在场上，买与不买由玩家决定 ⇒ 每个卡位都要有独立的购买状态。
	for _choice_index in range(_door_fate_choices.size()):
		_door_fate_purchased.append(false)
	# 2026-11-20：取消「三张全买不起就把最低价压到余额」的保底降价 ——
	# 同一张卡在任何时候都必须是同一个价，玩家靠攒钱而不是靠压价买到卡。
	_door_fate_active = true
	_close_inventory_for_modal()
	_sync_player_input_lock()
	_build_door_fate_overlay()
	status_label.text = "命运卡已交互 · 用本局金币购买，退出后放弃未购候选"
	return true


func _build_door_fate_overlay() -> void:
	if _fate_purchase_busy:
		return
	if is_instance_valid(_fate_overlay):
		_reset_fate_feedback(true)
		_fate_overlay_closing = false
		_fate_overlay.get_parent().remove_child(_fate_overlay)
		_fate_overlay.queue_free()
	_sync_hud_corners(_inventory_ui != null and _inventory_ui.is_inventory_open())
	_fate_overlay = Control.new()
	_fate_overlay.name = "DoorFateOverlay3D"
	_fate_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fate_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_fate_overlay.set_meta("ui_prism_exempt", true)
	_fate_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_fate_overlay.z_index = FATE_OVERLAY_Z_INDEX
	$HUD.add_child(_fate_overlay)
	var dim := ColorRect.new()
	dim.name = "FateBackdrop"
	dim.color = Color(0.002, 0.008, 0.016, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fate_overlay.add_child(dim)

	# 金币读数浮到暗化层之上（主人 2026-10-19：不要遮住金币 UI）。
	# 只提这一行，不动别的 HUD：暗化仍负责把战斗画面压下去，读数则保持常色可读 ——
	# 「还要攒多少」现在完全靠自己对照价格与余额，读数被压暗就等于把唯一依据抹掉。
	# 复原在 `_close_door_fate_overlay()`，与弹窗生命周期同进同出。
	if loot_label != null and is_instance_valid(loot_label):
		if _fate_coin_restore.is_empty():
			_fate_coin_restore = {
				"z": loot_label.z_index,
				"font_size": loot_label.get_theme_font_size("font_size"),
				"font": loot_label.get_theme_font("font"),
				"size_override": loot_label.has_theme_font_size_override("font_size"),
				"font_override": loot_label.has_theme_font_override("font"),
			}
		loot_label.z_index = FATE_COIN_READOUT_Z_ABOVE_VEIL
		loot_label.add_theme_font_size_override("font_size", maxi(30, loot_label.get_theme_font_size("font_size")))
		var bold := FontVariation.new()
		bold.base_font = loot_label.get_theme_font("font")
		bold.variation_embolden = 0.8
		loot_label.add_theme_font_override("font", bold)

	# 顶部标题已按主人 2026-10-14 要求移除；顶部「本局金币」余额行也按主人
	# 2026-10-15 要求整体移除 —— 金币的唯一读数是右下角的 `RunLootReadout`，
	# 两个数字说同一件事，留一份就够了。卡列纵向位置保持不变（74..800），
	# 顶部留白由暗化层吸收，不重排卡片。

	# 三张卡是本弹窗的主体，占据余额行与退出按钮之间的全部纵向空间。
	var presentation_script := _fate_ui_resources.require(FateCardView.OfferResources.PRESENTATION) as Script
	_fate_presentation = presentation_script.new() as Control
	_fate_presentation.set("board_scene", _fate_ui_resources.require(FateCardView.OfferResources.BOARD))
	_fate_presentation.name = "FateHologramPresentation"
	var expedition_purchase := (_fate_offer_source == "pickup" or _fate_offer_source == "room_clear") and has_method("is_expedition") and bool(call("is_expedition"))
	_fate_presentation.set("expedition_purchase_layout", expedition_purchase)
	_fate_overlay.add_child(_fate_presentation)
	_fate_presentation.call("set_player", player)
	var row := _fate_presentation.get("row") as HBoxContainer
	_fate_board = _fate_presentation.get("board") as Control
	_fate_choice_buttons.clear()
	var card_buttons: Array[Button] = []
	for choice_index in range(_door_fate_choices.size()):
		var card := _door_fate_choices[choice_index]
		var card_view := _create_reference_fate_card_view(card, choice_index, expedition_purchase)
		row.add_child(card_view)
		# 列交给紧凑布局，避免漂浮 tween 抢写容器坐标。
		var card_button := card_view.get_meta("tarot_button") as Button
		if card_button != null:
			card_buttons.append(card_button)
			_fate_choice_buttons.append(card_button)
	# 屏幕下方正中的退出按钮：买与不买都由它收尾，ESC / 手柄 B 是同一入口。
	# **必须在 `_configure_fate_card_focus_navigation` 之前建**：焦点链要把三张卡的「下」
	# 接到它身上，建晚了这一步拿到的就是 null，手柄会走不到退出按钮。
	_fate_exit_button = Button.new()
	_fate_exit_button.name = "FateExitButton"
	_fate_exit_button.text = "退 出"
	_fate_exit_button.tooltip_text = "退出命运卡购买（对应 ESC）· 已购买的卡继续生效"
	_fate_exit_button.focus_mode = Control.FOCUS_ALL
	_fate_exit_button.custom_minimum_size = Vector2(180, 40)
	_fate_exit_button.add_theme_font_size_override("font_size", 20)
	var exit_styles := UIStyleFactory.make_button_style(
		UIStyleFactory.make_panel_bg(2).bg_color,
		Color(0.62, 0.90, 0.96)
	)
	UIStyleFactory.apply_button_style(_fate_exit_button, exit_styles)
	_fate_exit_button.pressed.connect(_cancel_door_fate_selection)
	_fate_exit_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_fate_exit_button.offset_left = -90
	_fate_exit_button.offset_right = 90
	_fate_exit_button.offset_top = -48
	_fate_exit_button.offset_bottom = -8
	_fate_overlay.add_child(_fate_exit_button)

	_configure_fate_card_focus_navigation(card_buttons)

	# 底部信息条已移除：选择反馈通过卡片的放大/缩小动画、价格行和状态栏完成。
	_fate_feedback_label = null
	_refresh_door_fate_prices()

	# 入场淡入（后置过渡）。**必须放在最后**：先把卡片、价格、焦点链都填好再整体淡入，
	# 否则会看到"空弹窗先亮、卡再一张张冒出来"。
	# `TWEEN_PAUSE_PROCESS`：暂停时弹窗自身照常淡入完，不会停在半透明。
	var current_overlay := _fate_overlay
	_fate_presentation.call("play_intro", func() -> void:
		if current_overlay != _fate_overlay or _fate_overlay_closing:
			return
		for index in range(_fate_choice_buttons.size()):
			var button := _fate_choice_buttons[index]
			if bool(button.get_meta("tarot_purchased", false)):
				button.set_meta("tarot_face_ready", true)
				_style_purchased_fate_card(button, index)
			else:
				_play_reference_tarot_flip(button, _door_fate_choices[index], index)
		_refresh_door_fate_prices())


## 门后购卡层的单张命运卡：**塔罗图卡**（卡面贴图 + 卡下功能文字 + 卡下购买价）。
##
## 返回「卡片列」容器（卡 + 卡下功能文字 + 价格行）；真正可聚焦的按钮挂在 meta `tarot_button` 上，
## 供焦点导航与翻转动画复用。卡面图片本身已带边框与圆角，因此不再叠加程序绘制的
## 品质描边、作用域标签、方位三角、目标预览与页脚。
## 有对应塔罗美术时用贴图层；缺图时回退到程序卡面，保证补图落地前仍可玩。
func _create_reference_fate_card_view(card: FateCard, choice_index: int, expedition_purchase := false) -> Control:
	var accent := FateCard.scope_color(card.scope)
	var column := VBoxContainer.new()
	column.name = "FateChoiceColumn_%d" % choice_index
	# 卡画面不变，给三行完整短说明单独留宽。
	column.custom_minimum_size = Vector2(230, 336)
	column.set_meta("ui_prism_exempt", true)
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.add_theme_constant_override("separation", 6)

	var button := Button.new()
	button.name = "FateChoiceCard_%d" % choice_index
	button.custom_minimum_size = Vector2(143, 222) if expedition_purchase else Vector2(135, 210)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.text = ""
	button.clip_contents = false
	button.focus_mode = Control.FOCUS_ALL
	button.tooltip_text = "%s · %s\n%s" % [card.card_name, card.orientation_name(), card.description]
	button.disabled = true
	button.set_meta("tarot_face_ready", false)
	button.set_meta("tarot_orientation", card.orientation_name())
	button.set_meta("tarot_button", button)
	# 卡身份：供验收把卡面贴图与被抽中的卡牌逐一对上，防止"图装错牌"。
	button.set_meta("tarot_stable_card_id", card.get_stable_card_id())
	button.set_meta("tarot_scope_color", accent)

	# 卡面自身已经包含完整外框；按钮只承担命中区域，不再绘制紫色背框、焦点框或按下框。
	var bare_button := StyleBoxEmpty.new()
	button.add_theme_stylebox_override("normal", bare_button)
	button.add_theme_stylebox_override("hover", bare_button)
	button.add_theme_stylebox_override("focus", bare_button)
	button.add_theme_stylebox_override("pressed", bare_button)
	column.add_child(button)

	var art := FateCardView.art_for(card)
	var art_mode := art != null
	button.set_meta("tarot_art_mode", art_mode)
	var face_node: Control = null
	var back_node: Control = null
	if art_mode:
		var back_tex := FateCardView.back_texture()
		if back_tex != null:
			back_node = FateCardView.build_back_layer(button)
		face_node = FateCardView.build_art_layer(button, art, card.is_reversed(), "TarotArtFace")
		if face_node != null:
			face_node.visible = false
	else:
		face_node = _build_programmatic_fate_face(button, card, accent)
		back_node = _build_programmatic_fate_back(button, accent)

	FateCardView.build_scope_badge(button, card.scope, face_node)
	button.set_meta("tarot_face_node", face_node)
	button.set_meta("tarot_back_node", back_node)
	button.set_meta("fate_feedback_view", column)
	button.set_meta("fate_feedback_hovered", false)
	var feedback: Control = FATE_CARD_FEEDBACK_SCRIPT.new() as Control
	feedback.name = "FateCardFeedback"
	feedback.set_anchors_preset(Control.PRESET_FULL_RECT)
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feedback.setup(accent)
	button.add_child(feedback)
	button.set_meta("fate_feedback_node", feedback)
	# 枢轴同步用 lambda：静态/实例方法的 Callable 在多张卡 bind 到不同按钮时
	# 会被引擎判为同一连接，导致翻转绕旧轴心（卡面飞出）。
	var sync_pivot := func() -> void:
		if is_instance_valid(button):
			button.pivot_offset = button.size * 0.5
	sync_pivot.call()
	button.resized.connect(sync_pivot)
	var sync_column_pivot := func() -> void:
		if is_instance_valid(column):
			column.pivot_offset = column.size * 0.5
	sync_column_pivot.call()
	column.resized.connect(sync_column_pivot)
	button.mouse_entered.connect(_on_reference_fate_card_hover.bind(button, true))
	button.mouse_exited.connect(_on_reference_fate_card_hover.bind(button, false))
	button.focus_entered.connect(_on_reference_fate_card_focus.bind(button, true))
	button.focus_exited.connect(_on_reference_fate_card_focus.bind(button, false))
	button.pressed.connect(_on_reference_fate_card_pressed.bind(button, choice_index))

	var caption := FateCardView.build_caption(card, 20 if expedition_purchase else 18, 230, "", false)
	caption.custom_minimum_size = Vector2(230, 64 if expedition_purchase else 70)
	caption.clip_text = true
	caption.max_lines_visible = 3
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.tooltip_text = card.description
	caption.add_theme_color_override(
		"font_color", UIStyleFactory.prism_normalize_color(accent)
	)
	var caption_font := UIStyleFactory.make_prism_font(1)
	if caption_font != null:
		caption.add_theme_font_override("font", caption_font)
	caption.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.88))
	caption.add_theme_constant_override("outline_size", _hud_int(3))
	caption.add_theme_constant_override("line_spacing", 0)
	column.add_child(caption)
	# 卡下说明与价格行都要能被「买下后整体去色」重新着色，故各挂一份 meta。
	button.set_meta("tarot_caption_label", caption)
	# 卡下价格行：这是「购买制」对玩家的唯一价格口径，只读 `FATE_PRICE_BY_RARITY`。
	# 状态（可买 / 金币不足 / 命运槽已满 / 已购买）也由这一行承载，卡片本体不额外加角标。
	var purchase := Button.new()
	purchase.name = "FatePurchase_%d" % choice_index
	purchase.custom_minimum_size = Vector2(184, 34) if expedition_purchase else Vector2(230, 44)
	if expedition_purchase:
		purchase.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	purchase.text = ""
	purchase.disabled = true
	UIStyleFactory.apply_prism_button(purchase, "primary", 0, 24, 1, "none")
	purchase.pressed.connect(_on_reference_fate_card_pressed.bind(button, choice_index))
	column.add_child(purchase)
	var price_label := Label.new()
	price_label.name = "FateChoicePrice_%d" % choice_index
	price_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	price_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	price_label.add_theme_font_size_override("font_size", 21 if expedition_purchase else 24)
	if not expedition_purchase:
		var bold := FontVariation.new()
		bold.base_font = ThemeDB.fallback_font
		bold.variation_embolden = 0.8
		price_label.add_theme_font_override("font", bold)
	price_label.add_theme_color_override("font_color", UIPalette.PRISM_INK)
	purchase.add_child(price_label)
	button.set_meta("tarot_purchase_button", purchase)
	button.set_meta("tarot_price", _fate_price(card))
	button.set_meta("tarot_price_bounds", _fate_price_bounds(card))
	button.set_meta("tarot_price_label", price_label)
	button.set_meta("tarot_purchased", false)
	# 调用方拿到的是「列」而不是按钮，故在列上也挂一份，避免从列上取不到按钮。
	column.set_meta("tarot_button", button)
	return column


## 缺图回退：程序绘制的卡面（作用域 + 卡名 + 方位 + 功能）。
## 塔罗美术补齐后这一支不再被走到。
func _build_programmatic_fate_face(host: Control, card: FateCard, accent: Color) -> Control:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.clip_contents = true
	margin.name = "TarotFaceText"
	margin.visible = false
	host.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", _hud_int(8))
	margin.add_child(vbox)
	var scope_label := _make_hud_label(FateCard.scope_display_name(card.scope), 11, accent)
	scope_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(scope_label)
	var card_name := _make_hud_label(card.card_name, 15, UIPalette.PRISM_TEXT)
	card_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(card_name)
	var orientation_label := _make_hud_label(
		"%s %s" % [card.orientation_symbol(), card.orientation_name()],
		18,
		Color(1.0, 0.72, 0.34) if card.is_reversed() else Color(0.62, 0.94, 1.0),
	)
	orientation_label.name = "TarotOrientationLabel"
	orientation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(orientation_label)
	var effect_text := card.short_description if not card.short_description.is_empty() else card.description
	var effect := _make_hud_label(effect_text, 11, UIPalette.PRISM_LABEL)
	effect.custom_minimum_size = Vector2(100, 64)
	effect.max_lines_visible = 5
	effect.clip_text = true
	effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	effect.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(effect)
	return margin


func _build_programmatic_fate_back(host: Control, accent: Color) -> Control:
	var back := Panel.new()
	back.name = "TarotCardBack"
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 卡背要**遮住翻转中的卡面**，不能用 HUD 弹层的 0.50 半透底
	# （那是 verify_finite_ammo_flow 对 HUD 面板的透明度契约，不适用于卡牌实体）。
	# 这里给卡背一块近乎不透明的棱镜深墨板 + 1px 线，方角。
	var back_style := UIStyleFactory.make_prism_panel(true, 0.96)
	back_style.border_color = UIStyleFactory.prism_normalize_color(Color(accent, 0.92))
	back_style.set_border_width_all(1)
	back_style.set_corner_radius_all(2)
	back.add_theme_stylebox_override("panel", back_style)
	host.add_child(back)
	var back_glyph := _make_hud_label("✦\n命运塔罗\nFATE", 30, Color(accent, 0.92))
	back_glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
	back_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	back_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(back_glyph)
	return back


func _play_reference_tarot_flip(button: Button, card: FateCard, choice_index: int) -> void:
	if button == null:
		return
	button.scale = Vector2.ONE
	button.pivot_offset = button.size * 0.5
	# 注意：不能用 get_meta(key, null) 取默认——Godot 在默认值本身为 null 时仍会打错误日志。
	var face := (button.get_meta("tarot_face_node") if button.has_meta("tarot_face_node") else null) as Control
	var back := (button.get_meta("tarot_back_node") if button.has_meta("tarot_back_node") else null) as Control
	var reduce_motion := bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	var tween := button.create_tween()
	button.set_meta("fate_flip_tween", tween)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if reduce_motion:
		_reveal_reference_tarot_face(button, face, back, card.is_reversed())
		button.modulate.a = 0.0
		tween.tween_property(button, "modulate:a", 1.0, 0.15)
	else:
		tween.tween_interval(0.10 + float(choice_index) * 0.08)
		tween.tween_property(button, "scale:x", 0.04, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(_reveal_reference_tarot_face.bind(button, face, back, card.is_reversed()))
		tween.tween_property(button, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_finish_reference_tarot_flip.bind(button, card))


func _reveal_reference_tarot_face(button: Control, face: Control, back: Control, is_reversed: bool) -> void:
	# 图卡模式：只把**卡面图案**绕中心倒置，按钮与卡下功能文字层都不旋转。
	# 缺图回退保持文字与宿主正向，独立作用域图标不参与倒置。
	if button != null and is_instance_valid(button) and face != null:
		if bool(button.get_meta("tarot_art_mode", false)):
			face.pivot_offset = face.size * 0.5
			face.rotation = PI if is_reversed else 0.0
		else:
			# 缺图文字层保持正向，宿主不旋转，左上作用域图标也不倒置。
			button.rotation = 0.0
			face.rotation = 0.0
	if back != null and is_instance_valid(back):
		back.visible = false
	if face != null and is_instance_valid(face):
		face.visible = true


func _finish_reference_tarot_flip(button: Button, card: FateCard) -> void:
	if button == null or not is_instance_valid(button):
		return
	button.disabled = _fate_tutorial_locked or _fate_purchase_busy or _fate_overlay_closing
	button.set_meta("tarot_face_ready", true)
	button.set_meta("tarot_face_side", "front")
	button.set_meta("tarot_orientation", card.orientation_name())
	button.set_meta("tarot_face_rotation", button.rotation)
	if bool(button.get_meta("tarot_purchased", false)):
		_style_purchased_fate_card(button, _fate_choice_buttons.find(button))
	_refresh_door_fate_prices()
	_maybe_focus_fate_card(button)


## 买下之后把这张卡做成**灰阶 + 压暗 + 缩到 70%**，并翻回背面（主人 2026-10-14 要求）。
##
## 为什么必须翻回去：卡位已经用掉了，还露着牌面会让玩家以为这张还能再买一次；
## 而且「已购买」这个状态在视觉上要能和「买得起但没买」一眼分开，不能只靠卡下那行小字。
## 手法与 `_play_reference_tarot_flip` 严格对偶：同样在 90° 薄边时换面，减少动效时直接换。
##
## ⚠️ 不碰 `tarot_face_ready`：那是「翻牌动画结束、可以交互」的标记，不是「正在露牌面」。
## 置回 false 会让 `_set_fate_feedback_buttons_disabled(false)` 把这张卡永久禁用，
## 键盘/手柄的焦点导航当场断链（购买制下焦点链还要经过卡列回退出按钮）。
func _flip_fate_card_to_back(button: Button, choice_index: int) -> void:
	if button == null or not is_instance_valid(button):
		return
	_style_purchased_fate_card(button, choice_index)


## 翻回背面的换面动作：藏卡面、露卡背，并把 `tarot_face_side` 翻到 `back`。
## 三个动作必须在**同一步**完成 —— 谁先谁后都会让「现在到底朝哪面」有一段时间说不清。
## 卡面若原本是逆位（绕中心 180°）不必复位：它已经不可见，且这张卡不会再翻回正面。
func _show_fate_card_back(button: Control) -> void:
	if button == null or not is_instance_valid(button):
		return
	var face := (button.get_meta("tarot_face_node") if button.has_meta("tarot_face_node") else null) as Control
	var back := (button.get_meta("tarot_back_node") if button.has_meta("tarot_back_node") else null) as Control
	if face != null and is_instance_valid(face):
		face.visible = false
	if back != null and is_instance_valid(back):
		back.visible = true
	button.set_meta("tarot_face_side", "back")


## 已购卡的共用灰阶材质：懒建一次，三张卡共享。
##
## 为什么要材质而不是只调 `modulate`：卡背线稿本身是亮青绿（`#02FC8E` 级别），
## `modulate` 只能整体压暗、**去不掉色相**，压完仍是「暗绿」不是「灰」。
func _ensure_fate_greyscale_material() -> ShaderMaterial:
	if _fate_greyscale_material == null:
		var shader := Shader.new()
		shader.code = FATE_GREYSCALE_SHADER_CODE
		_fate_greyscale_material = ShaderMaterial.new()
		_fate_greyscale_material.shader = shader
	return _fate_greyscale_material


## 把一张已购卡做成「灰阶 + 压暗 + 70%」。**幂等**：重复调用不会叠加效果。
##
## 只作用于**可见的那一层贴图**（卡背 `tarot_back_node`）。卡面层 `TarotArtFace`
## 自带扫描光 shader，翻背后已隐藏，不去动它 —— 换掉会连带丢掉那条 shader，
## 万一将来要「翻回正面」就没有扫描光了。
func _style_purchased_fate_card(button: Button, choice_index: int) -> void:
	if button == null or not is_instance_valid(button):
		return
	_kill_fate_feedback_tween(button)
	var view := button.get_meta("fate_feedback_view") as Control
	view.scale = Vector2.ONE
	view.modulate = Color.WHITE
	# 卡面飞行由共享 board 承接；原位保留同尺寸可聚焦占位，不再展示灰背。
	for key in ["tarot_face_node", "tarot_back_node", "fate_feedback_node"]:
		var visual := button.get_meta(key) as CanvasItem if button.has_meta(key) else null
		if is_instance_valid(visual):
			visual.hide()
	button.text = "已购买\n%02d" % (choice_index + 1)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", UIPalette.PRISM_LABEL)
	button.scale = Vector2.ONE
	button.disabled = _fate_tutorial_locked
	button.set_meta("tarot_face_side", "purchased")


## 命运卡三选一是**代码构造**的覆盖层（不是场景菜单），因此不在
## `UiMenuFocus.ensure_focus` 的那批静态菜单里，需要自己抓默认焦点。
##
## 时机是硬约束：卡片在翻转动画期间 `disabled = true`（防止翻面前误点），
## 而 `UiMenuFocus.is_focusable` 会排除禁用按钮、`grab_focus()` 对禁用按钮也无效
## ⇒ 只有 `_finish_reference_tarot_flip` 解除 disabled 的那一刻才抓得到。
## 三张卡的翻转动画带 stagger，第一张最早解锁，于是焦点落在第一张卡上。
##
## 只在当前没有焦点持有者时抓：玩家若已用鼠标/手柄选中了某张卡，不抢回来。
func _maybe_focus_fate_card(button: Button) -> void:
	if _fate_tutorial_locked or not _door_fate_active:
		return
	if _fate_overlay == null or not is_instance_valid(_fate_overlay):
		return
	if button == null or not is_instance_valid(button):
		return
	if not button.is_inside_tree() or not button.is_visible_in_tree():
		return
	var viewport := get_viewport()
	if viewport != null and viewport.gui_get_focus_owner() != null:
		return
	_fate_initializing_focus = true
	button.grab_focus()
	_fate_initializing_focus = false
	# 默认焦点只服务键盘/手柄导航，不制造一次假的鼠标悬停放大。
	button.set_meta("fate_feedback_focused", false)
	_tween_fate_card_scale(button, 1.0, 0.0)
	var feedback := (button.get_meta("fate_feedback_node") if button.has_meta("fate_feedback_node") else null) as Control
	if feedback != null and is_instance_valid(feedback):
		feedback.call("set_hovered", bool(button.get_meta("fate_feedback_hovered", false)))


## 三张命运卡横向排布，显式指定左右邻居并首尾环绕；**下方向接到屏幕下方的退出按钮**。
##
## 为什么要显式指定而不是靠引擎自动推导：逆位卡是**整张旋转 180°** 的实体卡面，
## 自动 neighbor 推导依赖控件可见矩形的方位关系，旋转后可能失准；显式指定同时补上
## 「第一张按左回到最后一张」的环绕（自动推导不做环绕，按到头就没反应了）。
## 上下为什么不再共用左右环绕：购买制新增了底部退出按钮。若「下」还指向相邻卡，
## 手柄玩家**永远走不到退出按钮**（自动推导对跨容器、锚点差异大的两个控件同样不可靠），
## 而这张弹窗现在只有它一个出口 —— 走不到就等于手柄无法离开购卡界面。
func _configure_fate_card_focus_navigation(buttons: Array[Button]) -> void:
	var count := buttons.size()
	if count <= 0:
		return
	for index in range(count):
		var button := buttons[index]
		if button == null or not is_instance_valid(button):
			continue
		var previous := buttons[(index - 1 + count) % count]
		var following := buttons[(index + 1) % count]
		var previous_path := _safe_fate_focus_neighbor_path(button, previous)
		var following_path := _safe_fate_focus_neighbor_path(button, following)
		# Empty paths deliberately fall back to Godot's automatic neighbor search.
		# More importantly, we never call get_path_to() across detached trees: doing
		# so emits "common_parent is null" while the fate overlay is being rebuilt.
		button.focus_neighbor_left = previous_path
		button.focus_neighbor_right = following_path
		button.focus_neighbor_top = previous_path
		var purchase := button.get_meta("tarot_purchase_button") as Button if button.has_meta("tarot_purchase_button") else null
		button.focus_neighbor_bottom = _safe_fate_focus_neighbor_path(button, purchase if is_instance_valid(purchase) else _fate_exit_button)
		if is_instance_valid(purchase):
			purchase.focus_neighbor_top = _safe_fate_focus_neighbor_path(purchase, button)
			purchase.focus_neighbor_bottom = _safe_fate_focus_neighbor_path(purchase, _fate_exit_button)
			purchase.focus_neighbor_left = _safe_fate_focus_neighbor_path(purchase, previous)
			purchase.focus_neighbor_right = _safe_fate_focus_neighbor_path(purchase, following)
	if _fate_exit_button == null or not is_instance_valid(_fate_exit_button):
		return
	# 退出按钮留在同一组里：左右环绕整排卡，向上回第一张卡，再按上/下回到自己。
	# 这样手柄「下 → 退出 → 上 → 卡」形成闭环，不会把焦点扔出弹窗。
	var first_card_path := _safe_fate_focus_neighbor_path(_fate_exit_button, buttons[0])
	_fate_exit_button.focus_neighbor_left = _safe_fate_focus_neighbor_path(_fate_exit_button, buttons[count - 1])
	_fate_exit_button.focus_neighbor_right = first_card_path
	_fate_exit_button.focus_neighbor_top = first_card_path
	_fate_exit_button.focus_neighbor_bottom = first_card_path


func _safe_fate_focus_neighbor_path(source: Control, target: Control) -> NodePath:
	if source == null or target == null:
		return NodePath()
	if not is_instance_valid(source) or not is_instance_valid(target):
		return NodePath()
	if not source.is_inside_tree() or not target.is_inside_tree():
		return NodePath()
	var source_tree := source.get_tree()
	var target_tree := target.get_tree()
	if source_tree == null or target_tree == null or source_tree != target_tree:
		return NodePath()
	return source.get_path_to(target)


func _get_fate_target_preview(card: FateCard) -> String:
	if card.scope != FateCard.Scope.WEAPON:
		return FateCard.scope_target_text(card.scope)
	var target := FateCardGameBridge.get_target_summary(card)
	if bool(target.get("fate_talent_enabled", false)):
		var state := target.get("fate_talent", {}) as Dictionary
		var block := str(target.get("fate_talent_block_message", ""))
		var progress := "已装配 %d 张 · 每 5 张一次分歧" % int(state.get("card_count", 0))
		return "%s #%s\n%s" % [target.get("display_name", "枪械"), target.get("instance_suffix", ""), block if not block.is_empty() else progress]
	var used := int(target.get("fate_slot_used", 0))
	var capacity := int(target.get("fate_slot_capacity", 0))
	if capacity > 0 and used >= capacity:
		return "当前枪 #%s\n命运槽已满 %d / %d · 不可购买" % [
			target.get("instance_suffix", str(target.get("weapon_instance_id", "")).right(6).to_upper()),
			used, capacity,
		]
	return "当前枪 #%s\n下一槽 %d / %d" % [
		target.get("instance_suffix", str(target.get("weapon_instance_id", "")).right(6).to_upper()),
		mini(used + 1, capacity),
		capacity,
	]


func _start_fate_card_idle_motion(card_view: Control, choice_index: int) -> void:
	if card_view == null or not is_instance_valid(card_view):
		return
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		return
	card_view.pivot_offset = card_view.size * 0.5
	# 每张卡使用不同相位、幅度与周期，避免三张卡同步摆动。
	var phase := float(choice_index) * 0.95
	var lift := 3.0 + float(choice_index % 2) * 1.2
	var tilt := deg_to_rad(0.55 + float(choice_index) * 0.18)
	var cycle := 2.8 + float(choice_index) * 0.42
	var tween := card_view.create_tween().set_loops()
	card_view.set_meta("fate_idle_tween", tween)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_interval(fmod(phase, 0.85))
	tween.tween_property(card_view, "position:y", -lift, cycle * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(card_view, "rotation", tilt, cycle * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(card_view, "position:y", 0.0, cycle * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(card_view, "rotation", -tilt, cycle * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(card_view, "rotation", 0.0, cycle * 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _on_reference_fate_card_hover(button: Button, hovered: bool) -> void:
	_set_fate_card_pointer_state(button, hovered, false)


func _on_reference_fate_card_focus(button: Button, focused: bool) -> void:
	# 焦点反馈走独立状态，不伪造 mouse_entered，避免初始化焦点把鼠标态锁死。
	if _fate_initializing_focus:
		return
	_set_fate_card_pointer_state(button, focused, true)


func _set_fate_card_pointer_state(button: Button, active: bool, from_focus: bool) -> void:
	if button == null or not is_instance_valid(button):
		return
	button.set_meta("fate_feedback_focused" if from_focus else "fate_feedback_hovered", active)
	var hovered := bool(button.get_meta("fate_feedback_hovered", false))
	var focused := bool(button.get_meta("fate_feedback_focused", false))
	if _fate_feedback_locked or not bool(button.get_meta("tarot_face_ready", false)):
		return
	# 已购买的卡不再放大、也不再有悬停亮边（主人 2026-10-14 要求）：这张卡已经翻回背面、
	# 卡位用掉了，任何「碰得到」的反馈都是在骗玩家 —— 它再点也只会弹一句「已购买」。
	# 注意这里只掐**视觉反馈**：按钮本身仍保持可聚焦，键盘/手柄的焦点导航不能断链。
	var interactive := not bool(button.get_meta("tarot_purchased", false))
	var target := 1.045 if interactive and (hovered or focused) else 1.0
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		target = 1.0
	_tween_fate_card_scale(button, target, 0.18)
	var feedback := (button.get_meta("fate_feedback_node") if button.has_meta("fate_feedback_node") else null) as Control
	if feedback != null and is_instance_valid(feedback):
		feedback.call("set_hovered", interactive and (hovered or focused))


## 已购买卡的整体缩小倍率（业主 2026-10-14 指定 70%）。
## 这一档是**基准缩放**，不是悬停反馈 —— `_tween_fate_card_scale` 的所有 target 都是
## 「相对基准的倍率」，最终尺寸 = `target × 基准`。否则 `_reset_fate_feedback()` 那句
## 「把所有卡复位到 1.0」会把已购卡的 0.70 直接冲掉。
func _kill_fate_feedback_tween(button: Control) -> void:
	if button == null or not is_instance_valid(button):
		return
	var key := button.get_instance_id()
	var previous: Variant = _fate_feedback_tweens.get(key, null)
	if previous != null and is_instance_valid(previous):
		(previous as Tween).kill()
	_fate_feedback_tweens.erase(key)


## 一张卡的**基准缩放**：已购买 = 0.70，其余 = 1.0。
func _fate_card_base_scale(button: Control) -> float:
	if button == null or not is_instance_valid(button):
		return 1.0
	return 1.0


func _tween_fate_card_scale(button: Button, target: float, duration: float) -> void:
	if button == null or not is_instance_valid(button):
		return
	var view: Control = button.get_meta("fate_feedback_view") as Control
	view.pivot_offset = view.size * 0.5
	_kill_fate_feedback_tween(button)
	# `target` 是相对倍率（1.045 = 悬停放大 4.5%），基准由购买状态决定 ⇒ 已购卡
	# 无论被悬停、复位还是重排，都稳定停在 0.70，不会被复位到 1.0 弹回去。
	var absolute := target * _fate_card_base_scale(button)
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)) or duration <= 0.0:
		view.scale = Vector2.ONE * absolute
		return
	var tween := view.create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(view, "scale", Vector2.ONE * absolute, duration)
	_fate_feedback_tweens[button.get_instance_id()] = tween


func _on_reference_fate_card_pressed(button: Button, choice_index: int) -> void:
	if _fate_tutorial_locked or button == null or not is_instance_valid(button) or _fate_feedback_locked or _fate_purchase_busy:
		return
	if not bool(button.get_meta("tarot_face_ready", false)):
		return
	await _purchase_fate_card(choice_index)


func _set_fate_feedback_buttons_disabled(disabled: bool) -> void:
	for button in _fate_choice_buttons:
		if button == null or not is_instance_valid(button):
			continue
		button.disabled = _fate_tutorial_locked or (disabled if disabled else not bool(button.get_meta("tarot_face_ready", false)))
		var purchase := button.get_meta("tarot_purchase_button") as Button if button.has_meta("tarot_purchase_button") else null
		if is_instance_valid(purchase):
			purchase.disabled = button.disabled


func _reset_fate_feedback(immediate := false) -> void:
	if _fate_feedback_dispatch != null and _fate_feedback_dispatch.is_valid():
		_fate_feedback_dispatch.kill()
	_fate_feedback_dispatch = null
	var focus_index := _fate_feedback_selected_index
	_fate_feedback_locked = false
	_fate_feedback_selected_index = -1
	for button in _fate_choice_buttons:
		if button == null or not is_instance_valid(button):
			continue
		_tween_fate_card_scale(button, 1.0, 0.0 if immediate else 0.18)
		button.set_meta("fate_feedback_hovered", false)
		button.set_meta("fate_feedback_focused", false)
		var feedback := (button.get_meta("fate_feedback_node") if button.has_meta("fate_feedback_node") else null) as Control
		if feedback != null and is_instance_valid(feedback):
			feedback.call("reset_feedback")
		_reset_fate_price_flash(button)
	_set_fate_feedback_buttons_disabled(false)
	if not immediate and focus_index >= 0 and focus_index < _fate_choice_buttons.size():
		_fate_initializing_focus = true
		_fate_choice_buttons[focus_index].grab_focus()
		_fate_initializing_focus = false
	if immediate:
		_fate_feedback_tweens.clear()


func _apply_fate_choice_after_feedback(choice_index: int) -> void:
	if not _door_fate_active or not _fate_feedback_locked or choice_index != _fate_feedback_selected_index:
		return
	await _purchase_fate_card(choice_index)
	# 买下后弹窗**保持打开**（可以继续买另外两张），只把这一次的按下反馈复位。
	if _door_fate_active and not _fate_overlay_closing:
		_reset_fate_feedback()


func _rarity_color(rarity: FateCard.CardRarity) -> Color:
	match rarity:
		FateCard.CardRarity.COMMON: return Color(0.76, 0.82, 0.88)
		FateCard.CardRarity.RARE: return Color(0.24, 0.72, 1.0)
		FateCard.CardRarity.EPIC: return Color(0.78, 0.36, 1.0)
		FateCard.CardRarity.LEGENDARY: return Color(1.0, 0.70, 0.22)
		FateCard.CardRarity.MYSTIC: return Color(1.0, 0.22, 0.28)
	return Color.WHITE


func _get_fate_choice_text(card: FateCard) -> String:
	var target_text := FateCard.scope_target_text(card.scope)
	if card.scope == FateCard.Scope.WEAPON:
		var target := FateCardGameBridge.get_target_summary(card)
		var instance_tail := str(target.get("weapon_instance_id", "")).right(6).to_upper()
		var used := int(target.get("fate_slot_used", 0))
		var capacity := int(target.get("fate_slot_capacity", 0))
		if bool(target.get("fate_talent_enabled", false)):
			target_text = _get_fate_target_preview(card)
		else:
			target_text = "当前枪 #%s · 下一槽 %d/%d\n永久刻印，不可逆" % [
				instance_tail, mini(used + 1, capacity), capacity,
			]
	return "%s\n[%s · %s] %s\n%s\n\n%s" % [
		FateCard.scope_display_name(card.scope),
		FateCard.rarity_name(card.card_rarity), FateCard.type_name(card.card_type),
		card.card_name, target_text, card.description,
	]


## 兼容入口：直接购买指定卡位（不走按钮动画反馈）。门后流程与验收用例共用。
## 真正的购买事务在 `_purchase_fate_card`；本函数只做参数裁剪。
func _on_door_fate_selected(choice_index: int) -> void:
	if _fate_tutorial_locked:
		return
	await _purchase_fate_card(choice_index)


## 门后命运卡「购买」事务：扣**局内金币** → 应用卡牌 → 标记该卡位已购买。
##
## 硬边界：只动 `GameManager.currency`（本局金币）。局外总货币池
## `BaseManager.get_extraction_points()` 在任何分支都不得被读写 —— 门后买卡是
## 一次纯局内交易，玩家不会因为买卡而损失带出基地的抽取点。
##
## 弹窗保持打开：三张卡可以全买，也可以一张不买，退出按钮才收尾。
func _purchase_fate_card(choice_index: int) -> void:
	if _weapon_talent_pause or _fate_tutorial_locked or _fate_purchase_busy or not _door_fate_active or _fate_overlay_closing or choice_index < 0 or choice_index >= _door_fate_choices.size():
		return
	var block_reason := _fate_card_block_reason(choice_index)
	if not block_reason.is_empty():
		_report_fate_block(choice_index, block_reason)
		return
	_fate_purchase_busy = true
	if is_instance_valid(_fate_presentation):
		_fate_presentation.call("set_purchase_in_progress", true)
		if _door_fate_choices[choice_index].occupies_weapon_slot():
			_fate_presentation.call("return_to_purchase_target")
	_fate_feedback_selected_index = choice_index
	_set_fate_feedback_buttons_disabled(true)
	var overlay := _fate_overlay
	var board := _fate_board
	var tutorial_pickup_id := _fate_offer_pickup_id
	var tutorial_offer_id := _fate_door_offer_id
	var tutorial_generation := int((_fate_tutorial.call("get_snapshot") as Dictionary).get("generation", -1)) if is_instance_valid(_fate_tutorial) else -1
	var card := _door_fate_choices[choice_index]
	var target := FateCardGameBridge.get_target_summary(card)
	var target_id := str(target.get("weapon_instance_id", ""))
	if card.scope == FateCard.Scope.WEAPON:
		var confirm_script := _fate_ui_resources.require(FateCardView.OfferResources.CONFIRM) as Script
		var confirm: Control = confirm_script.new()
		confirm.set("weapon_instance_id", target_id)
		_fate_confirm = confirm
		overlay.add_child(confirm)
		var accepted: bool = await Signal(confirm, "completed")
		_fate_confirm = null
		if not accepted or overlay != _fate_overlay or not _door_fate_active:
			_finish_fate_purchase_ui(overlay)
			return
		if target_id != str(FateCardGameBridge.get_target_summary(card).get("weapon_instance_id", "")):
			status_label.text = "目标枪已改变，请重新确认；未扣款"
			_finish_fate_purchase_ui(overlay)
			return
	block_reason = _fate_card_block_reason(choice_index)
	if not block_reason.is_empty():
		_report_fate_block(choice_index, block_reason)
		_finish_fate_purchase_ui(overlay)
		return
	var price := _fate_price(card)
	if not GameManager.spend_currency(price):
		_report_fate_block(choice_index, "insufficient")
		_finish_fate_purchase_ui(overlay)
		return
	var button := _fate_choice_button(choice_index)
	var from_rect := button.get_global_rect() if is_instance_valid(button) else Rect2()
	if card.occupies_weapon_slot() and is_instance_valid(board):
		# 先标记待安装槽，提交成功后由飞卡流程同步实际装配。
		board.call("set_pending_install", int(target.get("fate_slot_used", 0)) + 1)
	var result := await FateCardGameBridge.apply_card_with_source_selection(card, overlay)
	# 退款不依赖视图仍存在：来源取消和异常退场都必须先归还金币。
	if not bool(result.get("success", false)):
		GameManager.add_currency(price)
		if is_instance_valid(board):
			board.call("clear_pending_install")
		if is_inside_tree() and overlay == _fate_overlay and _door_fate_active:
			var failure := str(result.get("message", result.get("reason", "当前目标无法承载该命运")))
			status_label.text = "购买失败 · %s：%s · 已退还 %d 金币" % [card.card_name, failure, price]
		_finish_fate_purchase_ui(overlay)
		return
	if card.scope == FateCard.Scope.WEAPON and is_instance_valid(_fate_tutorial):
		_fate_tutorial.call("notify_weapon_assembled", tutorial_pickup_id, tutorial_offer_id,
			tutorial_generation, card, result)
	if overlay != _fate_overlay or not _door_fate_active:
		_queue_runtime_autosave("fate_card_purchased")
		return
	_door_fate_purchased[choice_index] = true
	if is_instance_valid(button):
		button.set_meta("tarot_purchased", true)
		_style_purchased_fate_card(button, choice_index)
	# 提交先落状态和存档，动画绝不是事务提交点。
	_queue_runtime_autosave("fate_card_purchased")
	if AudioManager != null:
		AudioManager.play_fate_card_sfx()
	status_label.text = "命运生效：%s · 花费 %d 金币 · 剩余 %d 金币" % [card.card_name, price, GameManager.currency]
	_refresh_door_fate_prices()
	_play_fate_balance_spend_feedback(price)
	if is_instance_valid(board):
		if card.occupies_weapon_slot():
			await board.call("play_card_install", card, int(result.get("slot_index", 0)), from_rect)
		else:
			await board.call("play_scope_feedback", card)
	_finish_fate_purchase_ui(overlay)
	if bool(result.get("talent_pending", false)):
		call_deferred("_maybe_open_weapon_talent_choice")


func _finish_fate_purchase_ui(overlay: Control) -> void:
	if overlay != _fate_overlay:
		return
	_fate_purchase_busy = false
	if is_instance_valid(_fate_presentation):
		_fate_presentation.call("set_purchase_in_progress", false)
	if _door_fate_active and not _fate_overlay_closing:
		_reset_fate_feedback()
		_refresh_door_fate_prices()


func _is_weapon_fate_target_full(card: FateCard) -> bool:
	if card == null or card.scope != FateCard.Scope.WEAPON:
		return false
	var target := FateCardGameBridge.get_target_summary(card)
	if bool(target.get("fate_talent_enabled", false)):
		return not str(target.get("fate_talent_block_message", "")).is_empty()
	var capacity := int(target.get("fate_slot_capacity", 0))
	return capacity > 0 and int(target.get("fate_slot_used", 0)) >= capacity


## 单张卡的固定售价：**唯一价格源** `FATE_PRICE_BY_RARITY`。
##
## 2026-11-20 定价口径：同稀有度同价，不因来源房、参考收益、门序号、种子、
## 卡片特判封顶或当前余额而变化。正/逆位同价（售价只看稀有度，不看方位）。
func _fate_target_block_text(card: FateCard) -> String:
	var target := FateCardGameBridge.get_target_summary(card)
	return str(target.get("fate_talent_block_message", "")) if bool(target.get("fate_talent_enabled", false)) else "命运槽已满"


func _fate_fixed_price(card: FateCard) -> int:
	if card == null:
		return 0
	var rarity := clampi(int(card.card_rarity), 0, FATE_PRICE_BY_RARITY.size() - 1)
	return int(FATE_PRICE_BY_RARITY[rarity])


## 单张卡报价 = 固定售价。展示（价格行/悬停）、实扣（`_purchase_fate_card`）与
## 存档快照取的都是这一条，因此三者恒等。
##
## 本门冻结表 `_fate_door_quote` 仍然优先：它保存的是打开这一门时写下的同一组固定价，
## 恢复旧快照时也不会与当前售价规则打架（旧档里的旧式报价会被 `_import_door_fate_snapshot`
## 统一改写成固定价，见该函数）。
func _fate_price(card: FateCard) -> int:
	if card == null:
		return 0
	var stable_id := card.get_stable_card_id()
	if _fate_door_quote.has(stable_id):
		return int(_fate_door_quote[stable_id])
	return _fate_fixed_price(card)


func _fate_price_bounds(card: FateCard) -> Dictionary:
	var price := _fate_price(card)
	return {"min": price, "quote": price, "max": price}


func _gate_expedition_fate_offer() -> Array[FateCard]:
	# 只按关卡白名单过滤，不再按「已解锁稀有度」收窄：主人的口径是池子 21 张、
	# 每次随机 3 张、保底一张买得起。稀有度门槛会把初期池子压到 2 张，直接违背这条。
	var pool: Array[FateCard] = []
	var ids: Dictionary = {}
	for card in FateCardPresets.door_reward_presets():
		var stable_id := card.get_stable_card_id()
		# 本层没有钥匙经济时，「太阳钥印」这类「获得房间钥匙」的卡是纯空卡：
		# 玩家付了金币、卡也生效了，却什么都不发生。直接不出现在报价里。
		if not _room_key_economy_enabled() and _card_grants_room_key(card):
			continue
		if not ids.has(stable_id) and preload("res://src/weapons/FateOfferPolicy.gd").allows(get_runtime_map_id(), stable_id):
			pool.append(card)
			ids[stable_id] = true
	var identity_rng := RandomNumberGenerator.new()
	identity_rng.seed = hash("%d|%d|fate_identity" % [run_seed, _fate_door_offer_id + 1])
	var orientation_rng := RandomNumberGenerator.new()
	orientation_rng.seed = hash("%d|%d|fate_orientation" % [run_seed, _fate_door_offer_id + 1])
	var offer: Array[FateCard] = []
	while offer.size() < 3 and not pool.is_empty():
		var index := identity_rng.randi_range(0, pool.size() - 1)
		var card := pool[index]
		pool.remove_at(index)
		preload("res://src/weapons/FateOfferPolicy.gd").orient(card, orientation_rng.randf(), get_runtime_map_id())
		offer.append(card)
	return offer


## 这张卡是不是「发房间钥匙」。只读效果键，不看中文名 —— 名字会改，键不会。
func _card_grants_room_key(card: FateCard) -> bool:
	if card == null:
		return false
	var effect_value: Variant = card.effect
	if not effect_value is Dictionary:
		return false
	return str((effect_value as Dictionary).get("modifier", "")) == "grant_room_key"


func _fate_choice_button(choice_index: int) -> Button:
	if choice_index < 0 or choice_index >= _fate_choice_buttons.size():
		return null
	var button := _fate_choice_buttons[choice_index]
	if button == null or not is_instance_valid(button):
		return null
	return button


## 这张卡此刻能不能买。返回空串 = 可买；否则是拒绝原因码。
## 顺序即优先级：已购买 > 命运槽已满 > 金币不足。
func _fate_card_block_reason(choice_index: int) -> String:
	if not _door_fate_active or choice_index < 0 or choice_index >= _door_fate_choices.size():
		return "invalid"
	if choice_index < _door_fate_purchased.size() and _door_fate_purchased[choice_index]:
		return "purchased"
	var button := _fate_choice_button(choice_index)
	if button != null and bool(button.get_meta("tarot_purchased", false)):
		return "purchased"
	var card := _door_fate_choices[choice_index]
	if _is_weapon_fate_target_full(card):
		return "slot_full"
	if GameManager.currency < _fate_price(card):
		return "insufficient"
	return ""


## 买不了时的唯一反馈口：不扣金币、不关弹窗、不播选中动画。
##
## 反馈落在**三个地方**，优先级从高到低：卡片本身（抖动 + 价格行闪烁）→ 余额行
## （金币不足时闪红）→ 状态栏文字（最好看的理由）。原因是视线分布：状态栏在屏幕左上角，
## 而玩家的视线在三张卡上，「点了没反应」是购卡界面最容易被当成 bug 的体验。
func _report_fate_block(choice_index: int, block_reason: String) -> void:
	var card := (
		_door_fate_choices[choice_index]
		if choice_index >= 0 and choice_index < _door_fate_choices.size()
		else null
	)
	var card_name := card.card_name if card != null else "命运卡"
	match block_reason:
		"purchased":
			status_label.text = "%s 已购买 · 同一次门后不能重复购买" % card_name
		"slot_full":
			status_label.text = "%s · %s" % [card_name, _fate_target_block_text(card)]
		"insufficient":
			status_label.text = "%s 需要 %d 金币，当前只有 %d 金币" % [
				card_name, _fate_price(card), GameManager.currency,
			]
		_:
			status_label.text = "%s 当前无法购买" % card_name
	# 先刷新再闪：价格行的最终文字与字色由 `_refresh_door_fate_prices()` 决定，
	# 顺序反过来会让这次的提亮被随后的着色当场冲掉。
	_refresh_door_fate_prices()
	_play_fate_reject_feedback(choice_index)
	if block_reason == "insufficient":
		_play_fate_balance_shortage_feedback()


## 买不了时的**卡上**反馈：卡片横向抖动 + 价格行瞬时提亮放大。
##
## 为什么抖 `position:x`：这三张卡有常驻的错相漂浮（动 `position:y` 与 `rotation`），
## 悬停/选中动的是整列 `scale`。`position:x` 是这条链上唯一空闲的通道，三者叠加互不覆盖。
## 抖完回到**当次取值**而不是写死的 0：容器在抖动期间重排也不会把卡写坏。
func _play_fate_reject_feedback(choice_index: int) -> void:
	var button := _fate_choice_button(choice_index)
	if button == null:
		return
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		return
	var column := (
		button.get_meta("fate_feedback_view") if button.has_meta("fate_feedback_view") else null
	) as Control
	if column != null and is_instance_valid(column):
		var key := button.get_instance_id()
		# 🔴 基准 x 记在 meta 上、跨调用复用：若每次都以「当前 position.x」为基准，
		# 连点会在上一轮还没归位时取到中间值，卡位会一轮轮往右漂。
		var base_x := float(button.get_meta("fate_shake_base_x", column.position.x))
		button.set_meta("fate_shake_base_x", base_x)
		var previous: Variant = _fate_shake_tweens.get(key, null)
		if previous != null and is_instance_valid(previous):
			(previous as Tween).kill()
		column.position.x = base_x
		var shake := column.create_tween()
		shake.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		shake.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		shake.tween_property(column, "position:x", base_x + FATE_REJECT_SHAKE_PX, FATE_REJECT_SHAKE_DURATION * 0.18)
		shake.tween_property(column, "position:x", base_x - FATE_REJECT_SHAKE_PX * 0.72, FATE_REJECT_SHAKE_DURATION * 0.28)
		shake.tween_property(column, "position:x", base_x + FATE_REJECT_SHAKE_PX * 0.42, FATE_REJECT_SHAKE_DURATION * 0.26)
		shake.tween_property(column, "position:x", base_x, FATE_REJECT_SHAKE_DURATION * 0.28)
		# 收尾再写死一次基准：tween 的最后一帧只到「接近 base_x」，显式归位消除浮点残留。
		shake.tween_callback(_reset_fate_card_shake_x.bind(button, base_x))
		_fate_shake_tweens[key] = shake
	# 价格行同步闪一下并按一下：视线落在卡上，反馈就要落在卡上。
	var price_label := (
		button.get_meta("tarot_price_label") if button.has_meta("tarot_price_label") else null
	) as Label
	if price_label == null or not is_instance_valid(price_label):
		return
	var flash_key := button.get_instance_id()
	var previous_flash: Variant = _fate_price_flash_tweens.get(flash_key, null)
	if previous_flash != null and is_instance_valid(previous_flash):
		(previous_flash as Tween).kill()
	price_label.pivot_offset = price_label.size * 0.5
	price_label.scale = Vector2.ONE
	price_label.modulate = Color.WHITE
	var flash := price_label.create_tween()
	flash.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	flash.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flash.tween_property(price_label, "scale", Vector2.ONE * FATE_REJECT_PRICE_SCALE, 0.10)
	flash.parallel().tween_property(price_label, "modulate", FATE_REJECT_PRICE_FLASH, 0.10)
	flash.tween_property(price_label, "scale", Vector2.ONE, 0.20)
	flash.parallel().tween_property(price_label, "modulate", Color.WHITE, 0.20)
	_fate_price_flash_tweens[flash_key] = flash


func _reset_fate_card_shake_x(button: Button, base_x: float) -> void:
	if button == null or not is_instance_valid(button):
		return
	var column := (
		button.get_meta("fate_feedback_view") if button.has_meta("fate_feedback_view") else null
	) as Control
	if column != null and is_instance_valid(column):
		column.position.x = base_x


## 把价格行的拒绝闪烁归位。防御性收尾：闪烁若被中途 kill，scale 会卡在 1.14 上 ——
## 视觉上就是一行比别张卡更大的字，而且看不出原因（正是 `_reset_fate_feedback` 要清掉的那类残影）。
func _reset_fate_price_flash(button: Button) -> void:
	if button == null or not is_instance_valid(button):
		return
	var key := button.get_instance_id()
	var previous: Variant = _fate_price_flash_tweens.get(key, null)
	if previous != null and is_instance_valid(previous):
		(previous as Tween).kill()
	_fate_price_flash_tweens.erase(key)
	var price_label := (
		button.get_meta("tarot_price_label") if button.has_meta("tarot_price_label") else null
	) as Label
	if price_label != null and is_instance_valid(price_label):
		price_label.scale = Vector2.ONE
		price_label.modulate = Color.WHITE


## 金币读数「金币不足」反馈：整行闪红再回到常色。
##
## 只闪红、**不抖动**：抖动是「这张卡拒绝你」的语义，两种反馈不能共用同一个动作，
## 否则玩家分不清是卡的问题还是钱的问题。这里闪红就是把原因直接指回钱上。
## 宿主是右下角金币读数（主人 2026-10-15：顶部余额行移除后它是唯一金币口径）。
func _play_fate_balance_shortage_feedback() -> void:
	var label := loot_label
	if label == null or not is_instance_valid(label):
		return
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		return
	label.add_theme_color_override("font_color", FATE_BALANCE_SHORTAGE_COLOR)
	if _fate_balance_warn_tween != null and _fate_balance_warn_tween.is_valid():
		_fate_balance_warn_tween.kill()
	# tween 宿主用 label 本身而不是弹窗：闪红可能发生在弹窗即将关闭的瞬间，
	# 挂在弹窗上会让「恢复常色」跟着弹窗一起被销毁，读数从此卡在红色。
	_fate_balance_warn_tween = label.create_tween()
	_fate_balance_warn_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fate_balance_warn_tween.tween_interval(FATE_BALANCE_SHORTAGE_DURATION)
	_fate_balance_warn_tween.tween_callback(_restore_fate_balance_color)


func _restore_fate_balance_color() -> void:
	if loot_label != null and is_instance_valid(loot_label):
		loot_label.add_theme_color_override("font_color", RUN_COIN_READOUT_COLOR)


## 金币读数的数字变化脉冲：scale 弹到 `FATE_BALANCE_PULSE_SCALE` 再弹回。
##
## 消费（买命运卡）与获得（捡金币/击杀赏金/退款）共用同一条曲线 ——
## 主人 2026-10-15：消费时的数字变化动画，获得金币的时候也要有。
## 数值方向由调用方保证：这里只负责「数字变了，让人看见」。
func _pulse_coin_readout() -> void:
	var label := loot_label
	if label == null or not is_instance_valid(label):
		return
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		return
	if _fate_balance_warn_tween != null and _fate_balance_warn_tween.is_valid():
		_fate_balance_warn_tween.kill()
	_restore_fate_balance_color()
	label.pivot_offset = label.size * 0.5
	if _fate_balance_pulse_tween != null and _fate_balance_pulse_tween.is_valid():
		_fate_balance_pulse_tween.kill()
	label.scale = Vector2.ONE
	_fate_balance_pulse_tween = label.create_tween()
	_fate_balance_pulse_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fate_balance_pulse_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fate_balance_pulse_tween.tween_property(
		label, "scale", Vector2.ONE * FATE_BALANCE_PULSE_SCALE, FATE_BALANCE_PULSE_DURATION * 0.35
	)
	_fate_balance_pulse_tween.tween_property(label, "scale", Vector2.ONE, FATE_BALANCE_PULSE_DURATION * 0.65)


## 扣款反馈：右下金币读数弹一下 + 读数上方浮出 `-N 金币` 飘字。
##
## 为什么光靠读数数字不够：32 → 2 是一次「文本替换」，一闪而过、很容易被忽略；
## 飘字把「刚才那一下花了多少」写明白，玩家不用自己拿两次读数相减。
func _play_fate_balance_spend_feedback(amount: int) -> void:
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		return
	_pulse_coin_readout()
	_spawn_fate_spend_popup(amount)


## 扣款飘字：从右下金币读数上方浮起并淡出，播完自毁。
## 位置跟着金币读数（同为右下 1.0 锚点、贴在它正上方），确保「减去多少」贴着钱看。
func _spawn_fate_spend_popup(amount: int) -> void:
	if _fate_overlay == null or not is_instance_valid(_fate_overlay):
		return
	var popup := _make_hud_label("- %d 金币" % amount, 26, FATE_SPEND_POPUP_COLOR)
	popup.name = "FateCurrencySpendPopup"
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	popup.add_theme_constant_override("outline_size", _hud_int(4))
	# 读数占 `(-420,-148)..(-36,-90)`（右下 1.0 锚点），飘字贴其正上方 `8 px`。
	_anchor_control(popup, 1.0, 1.0, 1.0, 1.0, -430, -200, -60, -156)
	_fate_overlay.add_child(popup)
	var start_y := popup.position.y
	var rise := float(_hud_int(FATE_SPEND_POPUP_RISE))
	var tween := popup.create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(popup, "position:y", start_y - rise, FATE_SPEND_POPUP_LIFETIME)
	tween.parallel().tween_property(popup, "modulate:a", 0.0, FATE_SPEND_POPUP_LIFETIME)
	tween.tween_callback(popup.queue_free)


## 刷新三张卡的卡下价格行与置灰状态。扣金币/购买/打开弹窗后必须调用。
## （顶部余额行已移除：金币读数由 `loot_label` 经 `currency_changed` 信号链自行刷新。）
func _refresh_door_fate_prices() -> void:
	var interaction_locked := _weapon_talent_pause or _fate_tutorial_locked or _fate_purchase_busy or _fate_overlay_closing
	if is_instance_valid(_fate_exit_button):
		_fate_exit_button.disabled = interaction_locked
	for choice_index in range(_door_fate_choices.size()):
		var button := _fate_choice_button(choice_index)
		if button == null:
			continue
		button.disabled = interaction_locked or _fate_feedback_locked or not bool(button.get_meta("tarot_face_ready", false))
		var card := _door_fate_choices[choice_index]
		var purchased := bool(button.get_meta("tarot_purchased", false))
		var block_reason := (
			"purchased" if purchased else _fate_card_block_reason(choice_index)
		)
		var label := button.get_meta("tarot_price_label") as Label
		if is_instance_valid(label):
			label.text = "已购买" if purchased else (_fate_target_block_text(card) if block_reason == "slot_full" else "购买  %d" % _fate_price(card))
			label.add_theme_color_override("font_color", UIPalette.PRISM_INK)
		var purchase := button.get_meta("tarot_purchase_button") as Button if button.has_meta("tarot_purchase_button") else null
		if is_instance_valid(purchase):
			purchase.disabled = interaction_locked or not bool(button.get_meta("tarot_face_ready", false))
			purchase.tooltip_text = "已购买，不可重复交易" if purchased else ("金币不足" if block_reason == "insufficient" else "%d 金币" % _fate_price(card))
		var view := button.get_meta("fate_feedback_view") as Control
		if is_instance_valid(view):
			view.modulate = Color.WHITE


## 退出命运卡购买时的统一退场：三张卡同时「翻回背面 + 缩小 + 淡出」，
## 动画结束后才清理覆盖层。这里不直接把 `_door_fate_active` 置 false，
## 否则 ESC/手柄 B 在动画期间会让玩家输入穿透到战斗层。
func _animate_fate_overlay_exit(bought: int) -> void:
	if is_instance_valid(_fate_presentation):
		var current_overlay := _fate_overlay
		_fate_feedback_locked = true
		_set_fate_feedback_buttons_disabled(true)
		if is_instance_valid(_fate_exit_button):
			_fate_exit_button.disabled = true
		await _fate_presentation.call("play_close")
		_finish_fate_overlay_exit(current_overlay, bought)
		return
	var overlay := _fate_overlay
	if overlay == null or not is_instance_valid(overlay):
		_finish_fate_overlay_exit(overlay, bought)
		return
	_fate_feedback_locked = true
	if _fate_feedback_dispatch != null and _fate_feedback_dispatch.is_valid():
		_fate_feedback_dispatch.kill()
	_fate_feedback_dispatch = null
	# 入场淡入可能还在跑（玩家在 0.18s 内就点了退出）：它也在写 `modulate:a`，
	# 不 kill 就会和退场的淡出抢同一个属性，表现为"点退出后弹窗闪一下才消失"。
	if overlay.has_meta("fate_intro_tween"):
		var intro_tween := overlay.get_meta("fate_intro_tween") as Tween
		if intro_tween != null and intro_tween.is_valid():
			intro_tween.kill()
		overlay.remove_meta("fate_intro_tween")
	overlay.modulate.a = 1.0
	_set_fate_feedback_buttons_disabled(true)
	if _fate_exit_button != null and is_instance_valid(_fate_exit_button):
		_fate_exit_button.disabled = true
		_fate_exit_button.release_focus()
	var cards: Array[Dictionary] = []
	for button in _fate_choice_buttons:
		if button == null or not is_instance_valid(button):
			continue
		var view := (button.get_meta("fate_feedback_view") if button.has_meta("fate_feedback_view") else null) as Control
		if view == null or not is_instance_valid(view):
			continue
		# 退场接管当前姿态，不先跳回基准缩放；停掉进场/购买翻牌与漂浮，避免抢写。
		_kill_fate_feedback_tween(button)
		for host in [button, view]:
			for key in ["fate_flip_tween", "fate_idle_tween"]:
				var previous: Tween = host.get_meta(key) as Tween if host.has_meta(key) else null
				if previous != null and previous.is_valid():
					previous.kill()
		button.pivot_offset = button.size * 0.5
		view.pivot_offset = view.size * 0.5
		cards.append({"button": button, "view": view, "scale": view.scale, "alpha": view.modulate.a, "flip_x": button.scale.x})
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		_finish_fate_overlay_exit(overlay, bought)
		return
	# 全部属性由同一进度驱动：没有相互串行的 parallel()、也没有提前回收的固定计时器。
	var exit_tween := overlay.create_tween()
	overlay.set_meta("fate_exit_tween", exit_tween)
	exit_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	exit_tween.tween_method(_sample_fate_overlay_exit.bind(overlay, cards), 0.0, 1.0, FATE_OVERLAY_EXIT_DURATION)
	exit_tween.tween_callback(_finish_fate_overlay_exit.bind(overlay, bought))


func _sample_fate_overlay_exit(progress: float, overlay: Control, cards: Array[Dictionary]) -> void:
	if not is_instance_valid(overlay) or overlay != _fate_overlay:
		return
	overlay.set_meta("fate_exit_progress", progress)
	var flip_mid := FATE_OVERLAY_EXIT_FLIP_DURATION / FATE_OVERLAY_EXIT_DURATION
	for state in cards:
		var button: Button = state["button"]
		var view: Control = state["view"]
		if not is_instance_valid(button) or not is_instance_valid(view):
			continue
		if progress <= flip_mid:
			var fold := clampf(progress / flip_mid, 0.0, 1.0)
			button.scale.x = lerpf(float(state["flip_x"]), 0.04, fold * fold)
		else:
			# 有卡背时才换面，缺背图保持原层；不改变已购卡灰阶/半透明样式。
			var back := button.get_meta("tarot_back_node") as Control if button.has_meta("tarot_back_node") else null
			if back != null and is_instance_valid(back):
				_show_fate_card_back(button)
			var unfold := clampf((progress - flip_mid) / flip_mid, 0.0, 1.0)
			button.scale.x = lerpf(0.04, 1.0, 1.0 - pow(1.0 - unfold, 2.0))
		# 前段保留足够的卡形读出翻面，尾段缩到零并淡出，节点销毁时已不可见。
		view.scale = (state["scale"] as Vector2) * (1.0 - progress * progress)
		view.modulate.a = float(state["alpha"]) * (1.0 - progress * progress)
	# 余额、退出按钮和遮罩也随尾段淡出，而不是最后一帧突然消失。
	overlay.modulate.a = 1.0 - clampf((progress - 0.55) / 0.45, 0.0, 1.0)


func _finish_fate_overlay_exit(overlay: Control, bought: int) -> void:
	# 紧急清理或重开以后，旧动画不得关闭新弹窗。
	if not _door_fate_active or overlay != _fate_overlay:
		return
	var tutorial_generation := int((_fate_tutorial.call("get_snapshot") as Dictionary).get("generation", -1)) if is_instance_valid(_fate_tutorial) else -1
	var tutorial_pickup_id := _fate_offer_pickup_id
	var tutorial_offer_id := _fate_door_offer_id
	_close_door_fate_overlay()
	if is_instance_valid(_fate_tutorial):
		_fate_tutorial.call("notify_offer_exit_completed", tutorial_pickup_id, tutorial_offer_id, tutorial_generation)
	status_label.text = (
		"已退出命运购买 · 本次买下 %d 张 · 行动继续" % bought
		if bought > 0
		else "已退出命运购买 · 未消费金币 · 行动继续"
	)


func _close_door_fate_overlay() -> void:
	if is_instance_valid(_fate_tutorial):
		_fate_tutorial.call("abort_for_overlay_close")
	if _fate_purchase_busy:
		if is_instance_valid(_fate_confirm):
			_fate_confirm.call("cancel")
		return
	if is_instance_valid(_fate_confirm):
		_fate_confirm.call("cancel")
	_fate_confirm = null
	_fate_purchase_busy = false
	_fate_presentation = null
	_fate_board = null
	# 这是最终清理口。用户点击退出时会先走 `_animate_fate_overlay_exit()`；
	# 其他流程（房间切换、测试收尾、异常中止）仍可直接调用这里硬清理。
	_fate_overlay_closing = false
	_reset_fate_feedback(true)
	_door_fate_active = false
	_door_fate_choices.clear()
	_door_fate_purchased.clear()
	_fate_choice_buttons.clear()
	_fate_exit_button = null
	# 金币读数的层级随弹窗一起复原：弹窗开着时它被提到暗化层之上，
	# 关掉后必须回到普通 HUD 层，否则后续弹层（背包/暂停）再也压不住它。
	if is_instance_valid(loot_label) and not _fate_coin_restore.is_empty():
		loot_label.z_index = int(_fate_coin_restore["z"])
		if bool(_fate_coin_restore["size_override"]):
			loot_label.add_theme_font_size_override("font_size", int(_fate_coin_restore["font_size"]))
		else:
			loot_label.remove_theme_font_size_override("font_size")
		if bool(_fate_coin_restore["font_override"]):
			loot_label.add_theme_font_override("font", _fate_coin_restore["font"] as Font)
		else:
			loot_label.remove_theme_font_override("font")
	_fate_coin_restore.clear()
	if _fate_overlay != null and is_instance_valid(_fate_overlay):
		# 先摘除再回收：queue_free() 要等到帧末才真正释放节点。若同一帧内再次
		# 打开弹窗（连续两次命运卡流程/验收用例），新节点会与仍挂在树上的旧节点
		# 撞名、被引擎静默改名为 DoorFateOverlay3D2，此后所有按名查询
		# （探针/验收里的 HUD/DoorFateOverlay3D）就再也找不到这个弹窗。
		var overlay_parent := _fate_overlay.get_parent()
		if overlay_parent != null:
			overlay_parent.remove_child(_fate_overlay)
		_fate_overlay.queue_free()
	_fate_overlay = null
	_fate_feedback_label = null
	# 反馈 tween 的宿主已经销毁，引用一并清掉，免得下一轮弹窗拿到失效对象。
	_fate_shake_tweens.clear()
	_fate_price_flash_tweens.clear()
	_fate_balance_pulse_tween = null
	_fate_balance_warn_tween = null
	_commit_pending_fate_door_streaming()
	_queue_runtime_autosave("fate_door_closed")
	_sync_player_input_lock()


func _commit_pending_fate_door_streaming() -> void:
	if _pending_fate_door_target_id.is_empty():
		return
	var source_id := _pending_fate_door_from_id
	_pending_fate_door_from_id = ""
	_pending_fate_door_target_id = ""
	_update_room_streaming(source_id if not source_id.is_empty() else _current_room_id)


## 退出按钮 / ESC / 手柄 B 三条路共用：已买下的卡保持生效，未买的直接放弃。
## 点击退出不会硬切：三张卡先同步翻回背面并缩小淡出，动画完成后才关闭弹窗。
func _cancel_door_fate_selection() -> void:
	if _weapon_talent_pause or _fate_tutorial_locked:
		return
	if is_instance_valid(_fate_confirm):
		_fate_confirm.call("cancel")
		return
	if _fate_purchase_busy:
		return
	if not _door_fate_active or _fate_overlay_closing:
		return
	_fate_overlay_closing = true
	var bought := 0
	for purchased in _door_fate_purchased:
		if purchased:
			bought += 1
	_animate_fate_overlay_exit(bought)


func show_reference_fate_overlay_for_test() -> bool:
	if _door_fate_active:
		return false
	var pool := FateCardPresets.door_reward_presets()
	_door_fate_choices.clear()
	_door_fate_purchased.clear()
	for wanted_scope in [FateCard.Scope.WEAPON, FateCard.Scope.WORLD, FateCard.Scope.CHARACTER]:
		for card in pool:
			if card.scope == wanted_scope:
				_door_fate_choices.append(card)
				break
	if _door_fate_choices.size() != 3:
		return false
	_door_fate_choices[0].set_orientation(FateCard.Orientation.UPRIGHT, 0.25)
	_door_fate_choices[1].set_orientation(FateCard.Orientation.REVERSED, 0.75)
	_door_fate_choices[2].set_orientation(FateCard.Orientation.UPRIGHT, 0.25)
	_fate_door_offer_id += 1
	_fate_door_quote.clear()
	for card in _door_fate_choices:
		_fate_door_quote[card.get_stable_card_id()] = int(FATE_PRICE_BY_RARITY[clampi(int(card.card_rarity), 0, FATE_PRICE_BY_RARITY.size() - 1)])
	for _choice_index in range(_door_fate_choices.size()):
		_door_fate_purchased.append(false)
	_door_fate_active = true
	_close_inventory_for_modal()
	_sync_player_input_lock()
	_build_door_fate_overlay()
	status_label.text = "视觉验收 · 命运卡购买"
	return true


## 测试口：退出门后购卡弹窗，把门后流程推下去。
## 购买经济（扣金币 / 余额不足 / 满槽 / 已购买 / 退出按钮）由
## `verify_fate_card_purchase_flow` 专项覆盖；这里刻意不消费金币、不应用卡，
## 免得给既有流程用例塞进一张随机命运带来副作用。
func resolve_fate_choice_for_test(_choice_index := 0) -> void:
	if not _door_fate_active:
		return
	_close_door_fate_overlay()


## 历史普通钥匙经济的兼容查询：全局退役后恒为假，不读取关卡开关。
func _room_key_economy_enabled() -> bool:
	# 房间钥匙经济整体退役；主线剧情钥匙不经过此余额。
	return false


func _get_total_room_keys() -> int:
	# 旧调用方保留查询接口，但退役物品永不计入运行时余额。
	return 0


func _consume_room_key() -> void:
	# 旧调用方保留接口；正常门不再消费钥匙。
	return


func _refresh_edge_visuals(a: String, b: String, opened: bool) -> void:
	var room_a := _room_by_id.get(a) as DungeonRoom3D
	var room_b := _room_by_id.get(b) as DungeonRoom3D
	if room_a == null or room_b == null:
		return
	# 已拆门的98F固定通道不能被旧存档的关门状态重新封锁。
	if room_a.authored_layout_asset_id == "ENV-BATTLE-BLOCK00-ART-LAYOUT-3D" and Block00MasterOfficeLayout3D.is_removed_door_pair(a, b):
		opened = true
		_open_edges[_edge_key(a, b)] = true
	var direction_a := _direction_between(room_a.global_position, room_b.global_position)
	room_a.set_door_open(direction_a, opened)
	room_b.set_door_open(_opposite_direction(direction_a), opened)


## World assemblers may supply real, same-floor links for geometry they already
## own. Only RoomGraphRuntime consumes them; no parallel enemy lifecycle.
func _get_additional_room_stream_connections() -> Array[Dictionary]:
	return []


func _update_room_streaming(current_id: String) -> void:
	EnemyIllumination3D.begin_assembly_batch(get_tree())
	_room_graph_runtime.configure(
		_records, _room_neighbors, _open_edges,
		_get_additional_room_stream_connections(), _gameplay_stream_links.values(),
		_gameplay_keepalive_room_ids()
	)
	for room in _rooms:
		var state := _room_graph_runtime.resolve_stream_state(
			room.room_id,
			current_id,
			DungeonRoom3D.STREAM_DATA_ONLY,
			DungeonRoom3D.STREAM_SHELL_READY,
			DungeonRoom3D.STREAM_ACTIVE
		)
		var transition := _room_graph_runtime.commit_stream_state(
			room.room_id, state, DungeonRoom3D.STREAM_DATA_ONLY
		)
		if bool(transition.get("changed", false)):
			if bool(transition.get("hibernate", false)):
				_hibernate_room_entities(room.room_id)
		room.set_stream_state(state)
		if state > 0:
			_prepare_revealed_hostile_room(room)
			# 运行快照只在房间从 DATA_ONLY 真正重新载入时回灌。开门会刷新
			# 当前房和邻房的流送状态；若对仍处于 ACTIVE/SHELL_READY 的房间
			# 无条件回灌，战斗中较早保存的快照会覆盖刚提交的 cleared、灯光和
			# 敌人集合，表现为“清房后开门，当前房间又刷新”。
			if (
				bool(transition.get("changed", false))
				and int(transition.get("previous", DungeonRoom3D.STREAM_DATA_ONLY))
				== DungeonRoom3D.STREAM_DATA_ONLY
			):
				_restore_room_runtime_state(room.room_id)
	_update_corridor_streaming(current_id)
	for room_id in _enemy_nodes_by_room.keys():
		var members: Array = _enemy_nodes_by_room[room_id]
		if members.is_empty():
			continue
		var enemy_room := _room_by_id.get(str(room_id)) as DungeonRoom3D
		var live_references: Array = []
		for value in members:
			if not is_instance_valid(value) or (value as Node).is_queued_for_deletion():
				continue
			var enemy := value as Enemy3D
			if enemy != null:
				live_references.append(enemy)
				_set_room_enemy_runtime(enemy, enemy_room, current_id)
				_configure_story_enemy(enemy)
		_enemy_nodes_by_room[room_id] = live_references
	EnemyIllumination3D.end_assembly_batch(get_tree())


func _hibernate_room_entities(room_id: String) -> void:
	_cancel_room_wave_intermission(room_id)
	_capture_room_runtime_state(room_id)
	_free_staged_preplaced(room_id)
	for value in _enemy_nodes_by_room.get(room_id, []):
		if not is_instance_valid(value) or not value is Enemy3D:
			continue
		var enemy := value as Enemy3D
		if MonsterAIManager != null:
			MonsterAIManager.unregister_enemy(enemy)
		enemy.queue_free()
	_enemy_nodes_by_room[room_id] = []
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null:
		return
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if value is GroundLootPickup3D and room.is_ancestor_of(value) and not value.is_queued_for_deletion() and not (value as GroundLootPickup3D).is_pickup_accepted():
			(value as GroundLootPickup3D).queue_free()
	for value in get_tree().get_nodes_in_group("room_key_pickup_3d"):
		if value is Node3D and room.is_ancestor_of(value):
			(value as Node3D).queue_free()


func _capture_room_runtime_state(room_id: String) -> void:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	# A detached room has no live groups or world transforms; keep its last snapshot.
	if not is_inside_tree() or not is_instance_valid(room) or not room.is_inside_tree():
		return
	room.capture_reactive_prop_states()
	var enemy_states: Array[Dictionary] = []
	for value in _enemy_nodes_by_room.get(room_id, []):
		if not is_instance_valid(value) or not value is Enemy3D:
			continue
		var enemy := value as Enemy3D
		if enemy.ai_state == "dead":
			continue
		if not _roaming_elite.keeps_actor(enemy.enemy_data):
			continue
		_roaming_elite.capture_actor(enemy)
		enemy_states.append(enemy.export_runtime_state())
	var ground_items: Array[Dictionary] = []
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if value is GroundLootPickup3D and room.is_ancestor_of(value) and not value.is_queued_for_deletion() and not (value as GroundLootPickup3D).is_pickup_accepted():
			var pickup := value as GroundLootPickup3D
			if FATE_CARD_DROP_SCRIPT.is_fate_pickup_data(pickup.item_data) and _fate_pickup_claimed.has(str(pickup.item_data.get("fate_pickup_id", ""))):
				continue
			ground_items.append({
				"item_data": pickup.item_data.duplicate(true),
				"position": [pickup.global_position.x, pickup.global_position.y, pickup.global_position.z],
			})
	# 旧运行快照不再导出房间钥匙；旧字段由恢复逻辑忽略。
	var room_keys: Array[Dictionary] = []
	var container_states: Dictionary = {}
	for value in get_tree().get_nodes_in_group("room_prop_3d"):
		if value is RoomFurniture3D and room.is_ancestor_of(value):
			var prop := value as RoomFurniture3D
			container_states[prop.prop_id] = prop.is_searched()
	# 宝箱与易碎杂物读**房间自持的账**，不扫 group。理由见
	# `DungeonRoom3D.get_persistent_detail_state()`：detail 已随流送卸载时，
	# 组里一件实例都没有，扫出来是空表，会把「开过的箱子 / 砸碎的罐子」洗回未开。
	# 这两本账跟着房间节点走，与 `visited` / `cleared` 同一权威层级。
	_segment_runtime_state[room_id] = {
		"visited": room.visited,
		"cleared": room.cleared,
		"boss_defeated": is_room_boss_defeated(room_id),
		"room_light_on": room.is_room_light_on(),
		"enemies": enemy_states,
		"ground_items": ground_items,
		"room_keys": [],
		"containers": container_states,
		"treasure_chests": room.get_persistent_detail_state("treasure_chests"),
		"pending_chest_grants": room.get_pending_chest_grants(),
		"breakable_clutter": room.get_persistent_detail_state("breakable_clutter"),
		"reactive_props": room.get_persistent_detail_state("reactive_props"),
		"alive_count": int(_alive_by_room.get(room_id, enemy_states.size())),
		"spawn_blocked": _room_spawn_blocked.has(room_id),
		"fate_wave_queued": _room_fate_wave_queued.has(room_id),
		"reserved_spawns": _export_room_spawn_reservations(room_id),
		"wave_queue": _flow_pack(_room_wave_queues.get(room_id, [])),
		"pending_delayed_spawns": _export_delayed_room_spawns(room_id),
		"wave_intermission_remaining_sec": _room_wave_time_remaining(room_id),
		"clear_drop_plan": (_clear_drop_plans.get(room_id, {}) as Dictionary).duplicate(true),
		"wave_number": int(_room_wave_numbers.get(room_id, 1)),
		"wave_total": int(_room_wave_totals.get(room_id, 1)),
		# 🔴 本房有没有「建立过波次账」的显式标记。见 `_restore_room_runtime_state`
		#    顶部注释：没这个标记就无法区分「真的只有 1 波」和「抓快照时还没刷怪」。
		"wave_established": _room_wave_totals.has(room_id),
		# 本房是否真出过算清房的怪。清房命运卡只认这本账（业主 2026-12-02：
		# 「统一成怪物清理后弹出命运卡购买界面」），不认 `cleared` —— 后者在空房、
		# 无编排战斗房、开门修复三条路径上都会先于「怪物打完」成立。
		"combat_engaged": _room_combat_engaged.has(room_id),
		"boss_reinforcement_state": (
			_boss_reinforcement_states.get(room_id, {}) as Dictionary
		).duplicate(true),
		"captured_at_msec": Time.get_ticks_msec(),
	}


## 主线开场 2.5 的窄灯光边界：只同步目标房间的灯光布尔值，
## 不触发整房捕获/恢复，不触碰敌人、掉落物或容器状态。
func apply_narrative_light_state(room_id: String, enabled: bool) -> bool:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		return false
	if not room.has_method("apply_narrative_light_state"):
		return false
	if not bool(room.call("apply_narrative_light_state", enabled)):
		return false
	if _segment_runtime_state.has(room_id):
		var state := _segment_runtime_state[room_id] as Dictionary
		state["room_light_on"] = enabled
		_segment_runtime_state[room_id] = state
	return true


func _normalize_narrative_02_stationary_data(enemy_data: Dictionary, room_id: String) -> void:
	# 剧情02旧快照曾把98F会议室后三只怪标成冻结策略；内容已改为普通AI。
	# 只迁移稳定ID对应的三只，保留血量、位置、持久ID与幂等账，不重刷也不复活。
	if room_id != "floor_01_main_02":
		return
	var persistent_id := str(enemy_data.get("persistent_id", ""))
	if not persistent_id.begins_with("nar_tower_opening_02_zombies:stationary_"):
		return
	if persistent_id not in [
		"nar_tower_opening_02_zombies:stationary_0:0",
		"nar_tower_opening_02_zombies:stationary_1:0",
		"nar_tower_opening_02_zombies:stationary_2:0",
	]:
		return
	enemy_data["narrative_stationary"] = false
	if not enemy_data.has("narrative_placement"):
		enemy_data["narrative_placement"] = "room_floor"


func _restore_room_runtime_state(room_id: String) -> void:
	if not _segment_runtime_state.has(room_id):
		return
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room == null or not is_instance_valid(room):
		return
	_cancel_room_wave_intermission(room_id)
	var state := _segment_runtime_state[room_id] as Dictionary
	if bool(state.get("boss_defeated", false)):
		# 只回灌事实，不重发首领死亡信号和首领箱。
		_boss_defeated_rooms[room_id] = true
	if bool(state.get("spawn_blocked", false)):
		_room_spawn_blocked[room_id] = true
	if bool(state.get("fate_wave_queued", false)):
		_room_fate_wave_queued[room_id] = true
	# 战斗是否发生过：新档直接读账；旧档没有该字段，按设计源反推一次并**写进账**，
	# 之后只认账 —— 这样 `_room_had_combat()` 不会在「刚清房」的瞬间被自己的反推逻辑误导。
	if state.has("combat_engaged"):
		if bool(state.get("combat_engaged", false)):
			_room_combat_engaged[room_id] = true
	elif bool(state.get("cleared", false)):
		if (
			not room.spawn_placements.is_empty()
			or bool(state.get("wave_established", false))
			or _room_has_encounter_trigger(room)
		):
			_room_combat_engaged[room_id] = true
	# 🔴 快照可能是「本房建立波次之前」抓的：`_on_room_entered` 里的存档点
	#    (`BaseManager.flush_runtime_checkpoint("room_transition")`) 跑在
	#    `_spawn_room_enemies` **之前**，那时本房还没有 `_room_wave_totals` 条目，
	#    落进快照的 `wave_total` 只是 `get()` 的兜底值 1、`wave_queue` 是空数组、
	#    `alive_count`/`reserved_spawns` 也都是空的。
	#    这种快照一旦回灌，会把 `_commit_room_waves` 刚写好的波次账覆盖回
	#    「1 波 · 无待发队列」⇒ 清完第一波时 `_resolve_room_enemy_departure`
	#    看到空队列，直接 `_mark_room_cleared(room, true)`，第 2 波起永不出现。
	#    玩家侧观感就是「波次不续、必须跑去按离开的门才会推进」。
	#    判据：快照没建立过波次账（旧存档缺该字段一律按「没建立」处理），
	#    而本局运行态已经建立 ⇒ 保留运行态，战斗账整段不回灌。
	var snapshot_established_waves := bool(state.get("wave_established", false))
	var keep_live_combat_progress := (
		not snapshot_established_waves and _room_wave_totals.has(room_id)
	)
	# A preplaced neighbor may have hibernated before ever being visited. Do not
	# undo the actual external-room entry that triggered this restoration.
	room.visited = bool(state.get("visited", room.visited)) or (room.external_geometry and room_id == _current_room_id)
	var boss_reinforcement_state := state.get("boss_reinforcement_state", {}) as Dictionary
	if not boss_reinforcement_state.is_empty():
		_boss_reinforcement_states[room_id] = boss_reinforcement_state.duplicate(true)
	if not keep_live_combat_progress:
		_free_staged_preplaced(room_id)
		_reserved_room_spawns[room_id] = _import_room_spawn_reservations(state.get("reserved_spawns", []) as Array)
		room.cleared = bool(state.get("cleared", room.cleared))
		_alive_by_room[room_id] = maxi(0, int(state.get("alive_count", _alive_by_room.get(room_id, 0))))
		_room_wave_queues[room_id] = _flow_unpack(state.get("wave_queue", []))
		if state.has("wave_intermission_remaining_sec"):
			_wave_schedule.restore(room_id, float(state["wave_intermission_remaining_sec"]))
		if state.has("pending_delayed_spawns") and (_pending_delayed_spawns.get(room_id, []) as Array).is_empty():
			for request: Dictionary in state["pending_delayed_spawns"]:
				_queue_delayed_spawn(room, _flow_unpack(request["config"]), _flow_unpack(request["position"]), float(request["remaining_sec"]))
		if snapshot_established_waves:
			_room_wave_numbers[room_id] = maxi(0, int(state.get("wave_number", 1)))
			_room_wave_totals[room_id] = maxi(0, int(state.get("wave_total", 1)))
		else:
			_room_wave_numbers.erase(room_id)
			_room_wave_totals.erase(room_id)
	# 宝箱/杂物只在**存档确实带了这个键**时才下发：旧存档两个键都没有，
	# 传空字典会盖掉房间内存里的账（`apply_runtime_detail_state()` 是合并语义，
	# 但空字典本身也是一次有效的写入）。缺席即"这局没有记录"，不动内存账。
	var detail_state := {
		"containers": (state.get("containers", {}) as Dictionary).duplicate(true),
	}
	# Missing legacy fields are not commands to turn off the room's default lights.
	if state.has("room_light_on"):
		detail_state["room_light_on"] = bool(state["room_light_on"])
	for optional_key in ["treasure_chests", "pending_chest_grants", "breakable_clutter", "reactive_props"]:
		if state.has(optional_key):
			detail_state[optional_key] = (state[optional_key] as Dictionary).duplicate(true)
	room.apply_runtime_detail_state(detail_state)
	var live_enemies: Array = []
	var live_partitions := {}
	var restored_ids := {}
	var restored_actors: Array[Enemy3D] = []
	# 普通开放邻房可由受光变化唤醒，仍保留入树初采。当前房和要求进房才激活的邻房
	# 才能在本次装配已有广播时合并首次采样，避免在 ActiveEnemies 原点重复查询。
	var sample_restored_position := room_id == _current_room_id or _room_requires_entry_activation(room)
	var live_nodes: Array = _enemy_nodes_by_room.get(room_id, [])
	var states_by_id := {}
	if not live_nodes.is_empty():
		# 保留旧档中第一个同 ID 条目，避免每只存活敌人重新扫描整份快照。
		for record: Dictionary in state.get("enemies", []):
			var key := str(record.get("persistent_id", ""))
			if not states_by_id.has(key):
				states_by_id[key] = record
	for value in live_nodes:
		if is_instance_valid(value) and not (value as Node).is_queued_for_deletion() and value is Enemy3D:
			if not _roaming_elite.keeps_actor((value as Enemy3D).enemy_data):
				(value as Enemy3D).queue_free()
				continue
			live_enemies.append(value)
			_apply_room_monster_ai(room, (value as Enemy3D).enemy_data, true)
			live_partitions[_counts_for_room_clear((value as Enemy3D).enemy_data)] = true
			var persistent_id := (value as Enemy3D).get_persistent_id()
			restored_ids[persistent_id] = true
			if states_by_id.has(persistent_id):
				var enemy_state := states_by_id[persistent_id] as Dictionary
				_restore_chest_mimic_identity((value as Enemy3D).enemy_data, persistent_id, room_id)
				if bool((value as Enemy3D).enemy_data.get("chest_mimic", false)):
					value.set_meta("chest_mimic", true)
					value.set_meta("chest_id", (value as Enemy3D).enemy_data.get("chest_id", ""))
				_normalize_narrative_02_stationary_data((value as Enemy3D).enemy_data, room_id)
				(value as Enemy3D).import_runtime_state(enemy_state)
				_prepare_restored_mimic_visual(value as Enemy3D, room)
				_configure_story_enemy(value as Enemy3D)
				_roaming_elite.bind_actor(value as Enemy3D)
				restored_actors.append(value as Enemy3D)
	# A live roamer does not mean the ordinary roster has already been restored,
	# and a freshly spawned normal wave does not replace a saved roamer.
	if live_partitions.size() < 2 or not room.get_pending_chest_grants().is_empty():
		for runtime_value in state.get("enemies", []):
			var enemy_state := runtime_value as Dictionary
			var saved_id := str(enemy_state.get("persistent_id", ""))
			if restored_ids.has(saved_id):
				continue
			var enemy_data := (enemy_state.get("enemy_data", {}) as Dictionary).duplicate(true)
			_restore_chest_mimic_identity(enemy_data, saved_id, room_id)
			# 拟态逐个按稳定ID恢复，不能被同分区另一只怪替代。
			if not bool(enemy_data.get("chest_mimic", false)) and live_partitions.has(_counts_for_room_clear(enemy_data)):
				continue
			_normalize_narrative_02_stationary_data(enemy_data, room_id)
			if room.cleared and _counts_for_room_clear(enemy_data) and not bool(enemy_data.get("narrative_spawned", false)):
				continue
			if not _roaming_elite.keeps_actor(enemy_data):
				continue
			if enemy_data.is_empty():
				enemy_data = {
					"enemy_type": str(enemy_state.get("enemy_kind", "melee_chaser")),
					"persistent_id": str(enemy_state.get("persistent_id", "")),
					"floor": maxi(1, visual_theme.difficulty_rank),
				}
			var enemy := ENEMY_SCENE.instantiate() as Enemy3D
			if enemy == null:
				continue
			enemy.room_id = room_id
			enemy.stage_configure_after_ready({}, sample_restored_position
				and not bool(enemy_data.get("is_elite", false))
				and not bool(enemy_data.get("narrative_spawned", false))
				and not bool(enemy_data.get("chest_mimic", false))
				and str(enemy_data.get("enemy_type", "")) != "boss")
			$ActiveEnemies.add_child(enemy)
			# 与 `_spawn_enemy_batch()` **同一条注入**（2026-10-30）。
			# 漏了它的话：读档恢复出来的怪 `_has_room_bounds` 恒为 false ⇒
			# 瞬移退回「以出生点为圆心、半径随位置自增」的圆形近似 ⇒ 一路飘出房。
			# 这正是"只有读档之后才会再次出现"的那类间歇性 bug。
			var restore_half := room.get_dimensions() * 0.5
			enemy.set_room_bounds(room.global_transform, restore_half)
			_configure_authored_enemy_entry(enemy, room)
			_apply_room_monster_ai(room, enemy_data, true)
			enemy.configure_from_enemy_data(enemy_data)
			if bool(enemy_data.get("chest_mimic", false)):
				enemy.set_meta("chest_mimic", true)
				enemy.set_meta("chest_id", enemy_data.get("chest_id", ""))
			if bool(enemy_data.get("narrative_spawned", false)):
				enemy.set_meta("narrative_spawned", true)
			enemy.set_meta("fate_kill_currency", int(enemy_data.get("fate_kill_currency", 0)))
			enemy.state_changed.connect(_on_fate_enemy_state_changed.bind(enemy))
			enemy.killed.connect(_on_enemy_killed)
			enemy.escaped.connect(_on_enemy_escaped)
			enemy.defeated.connect(_on_enemy_defeated)
			enemy.summon_requested.connect(_on_summon_requested)
			enemy.split_requested.connect(_on_split_requested)
			enemy.boss_phase_changed.connect(_on_boss_phase_changed)
			enemy.boss_activation_completed.connect(_on_boss_activation_completed)
			enemy.health_changed.connect(_on_enemy_health_changed)
			enemy.import_runtime_state(enemy_state)
			_prepare_restored_mimic_visual(enemy, room)
			_configure_story_enemy(enemy)
			_roaming_elite.bind_actor(enemy)
			restored_actors.append(enemy)
			live_enemies.append(enemy)
			restored_ids[saved_id] = true
			if enemy.enemy_kind == "boss":
				_show_boss_hud(enemy)
	var repaired_enemy_position := false
	var repair_batch := {}
	for actor in restored_actors:
		repaired_enemy_position = _repair_restored_enemy_room_position(actor, room, repair_batch) or repaired_enemy_position
	_enemy_nodes_by_room[room_id] = live_enemies
	# 仅修复存活剧情怪的非法主层落点；兼容修复前原地怪/天台怪的快照。
	# 已合法的怪、血量与持久ID保持原值，快照里不存在的死怪不会被补回。
	var repaired_narrative_position := false
	for value in live_enemies:
		var enemy := value as Enemy3D
		if not bool(enemy.enemy_data.get("narrative_spawned", false)):
			continue
		var uses_room_floor := str(enemy.enemy_data.get("narrative_placement", "")) == "room_floor" or bool(enemy.enemy_data.get("narrative_stationary", false)) or room_id == "start"
		if not uses_room_floor or room.is_narrative_floor_position_valid(enemy.global_position):
			continue
		var occupied: Array[Vector3] = []
		for other in live_enemies:
			if other != enemy:
				occupied.append((other as Enemy3D).global_position)
		var safe := room.resolve_narrative_floor_positions([enemy.global_position], occupied)
		if not safe.is_empty():
			enemy.global_position = safe[0]
			enemy.velocity = Vector3.ZERO
			repaired_narrative_position = true
		else:
			push_warning("[Dungeon3D] 无法修复剧情怪快照落点：%s" % enemy.get_persistent_id())
	var combat_alive := 0
	for enemy: Enemy3D in live_enemies:
		if _counts_for_room_clear(enemy.enemy_data):
			combat_alive += 1
		_roaming_elite.capture_actor(enemy)
	_alive_by_room[room_id] = combat_alive + _reserved_spawn_count(room_id)
	if repaired_narrative_position or repaired_enemy_position:
		_capture_room_runtime_state(room_id)
	call_deferred("_flush_reserved_room_spawns", room_id)
	if room_id == _current_room_id and not room.cleared:
		_schedule_room_wave_intermission(room_id)
	_update_wave_hud(room_id)
	# 普通房仍只在 ACTIVE 恢复掉落。声明了进房激活的真实开放邻房要恢复
	# 已经落地的旧物，与 ACTIVE→SHELL_READY 保留现物对称；否则之后进房
	# 不再回灌整房快照，下一次采集又会把尚未恢复的物品记成空表。
	if room_id != _current_room_id and not (_room_requires_entry_activation(room) and room.is_streamed()):
		return
	var has_live_ground_item := false
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		if value is GroundLootPickup3D and room.is_ancestor_of(value) and not value.is_queued_for_deletion():
			has_live_ground_item = true
			break
	if not has_live_ground_item:
		for runtime_value in ItemRegistry.without_retired_items(state.get("ground_items", [])):
			var item_state := runtime_value as Dictionary
			var item_data := (item_state.get("item_data", {}) as Dictionary).duplicate(true)
			if item_data.is_empty():
				continue
			if FATE_CARD_DROP_SCRIPT.is_fate_pickup_data(item_data) and _fate_pickup_claimed.has(str(item_data.get("fate_pickup_id", ""))):
				continue
			var pickup := _create_ground_pickup(item_data)
			if pickup == null:
				continue
			room.add_child(pickup)
			var saved_position: Variant = item_state.get("position", room.global_position)
			if saved_position is Vector3:
				pickup.global_position = saved_position as Vector3
			elif saved_position is Array and (saved_position as Array).size() >= 3:
				pickup.global_position = Vector3(
					float((saved_position as Array)[0]),
					float((saved_position as Array)[1]),
					float((saved_position as Array)[2])
				)
			if is_instance_valid(_fate_tutorial):
				_fate_tutorial.call("register_pickup", pickup)
	# 邻房只恢复已落地实体，不提前兑现仍在等待的宝箱奖励。
	if room_id != _current_room_id:
		return
	_resume_pending_chest_grants(room)
	# 旧运行快照中的 room_keys 明确忽略，不恢复任何钥匙实体。
	for value in get_tree().get_nodes_in_group("room_key_pickup_3d"):
		if value is Node3D and room.is_ancestor_of(value):
			(value as Node3D).queue_free()


func get_segment_runtime_snapshot() -> Dictionary:
	_capture_loaded_runtime_rooms()
	return {
		"schema": "segment_runtime_state_v2",
		"current_room_id": _current_room_id,
		"room_count": _segment_runtime_state.size(),
		"rooms": _segment_runtime_state.duplicate(true),
		"stream_states": _room_graph_runtime.get_stream_states_snapshot(),
	}


func _capture_loaded_runtime_rooms() -> void:
	# 当前房及已预刷邻房都必须进快照。否则重启后会留下 spawned=true、
	# 但没有可恢复敌人的锁房。
	for room in _rooms:
		if room == null or room.get_stream_state() == DungeonRoom3D.STREAM_DATA_ONLY:
			continue
		if (
			room.room_id == _current_room_id
			or _spawned_rooms.has(room.room_id)
			or _segment_runtime_state.has(room.room_id)
			or room.has_changed_shell_props()
		):
			_capture_room_runtime_state(room.room_id)


func _update_corridor_streaming(current_id: String) -> void:
	for edge in _corridor_by_edge.keys():
		var corridor := _corridor_by_edge[edge] as StaticBody3D
		if corridor == null:
			continue
		var ids := str(edge).split("|")
		var active := bool(_open_edges.get(edge, false)) and current_id in ids
		if corridor.has_meta("stream_active") and bool(corridor.get_meta("stream_active")) == active:
			continue
		corridor.set_meta("stream_active", active)
		corridor.visible = active
		corridor.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
		_set_corridor_collisions_disabled(corridor, not active)


func _on_insure_item_requested(slot_index: int) -> void:
	if not _insurance.insure_item(_inventory, slot_index):
		status_label.text = "保险格已满或物品无效"


func _on_insure_item_to_slot_requested(source_slot_index: int, insurance_slot_index: int, rotation: int = -1) -> void:
	if not _insurance.insure_item_to_slot(_inventory, source_slot_index, insurance_slot_index, rotation):
		status_label.text = "目标保险格不可用或物品无效"


func _on_claim_insurance_requested(slot_index: int) -> void:
	var item := _insurance.claim_item(slot_index)
	if item.is_empty():
		return
	var count := maxi(1, int(item.get("count", 1)))
	var inventory_before := _inventory.get_slots_snapshot()
	if _inventory.add_item(item, count) != count:
		_inventory.restore_slots_snapshot(inventory_before)
		_insurance.insure_item_direct(item)
		status_label.text = "背包已满，保险物品未取出"


func _on_insurance_item_move_requested(
	insurance_slot_index: int, target_index: int, target_kind: String, rotation: int = -1
) -> void:
	# 保险是“当前所在集合享受离场保留”，不是物品锁。转出采用背包与
	# 保险双快照；目标操作失败时恢复两个集合，避免丢失或复制。
	var inventory_before := _inventory.get_slots_snapshot()
	var insurance_before := _insurance.get_slots_snapshot()
	var quick_before := _quick_inventory.get_slots_snapshot()
	var item := _insurance.claim_item(insurance_slot_index)
	if item.is_empty():
		return
	if rotation >= 0:
		item["grid_rotation"] = rotation
	var count := maxi(1, int(item.get("count", 1)))
	var moved := false
	match target_kind:
		"inventory":
			moved = _inventory.put_item_in_empty_slot(target_index, item, count)
		"drop":
			moved = _drop_inventory_item_to_world(item, count)
		"quick_0", "quick_1":
			var quick_index := int(target_kind.trim_prefix("quick_"))
			var previous := _quick_inventory.get_slot(quick_index)
			if not previous.is_empty():
				_quick_inventory.clear_slot(quick_index)
			moved = _quick_inventory.put_item_in_empty_slot(quick_index, item, count)
			if moved and not previous.is_empty():
				moved = _insurance.insure_item_direct(
					(previous.get("item", {}) as Dictionary).merged(
						{"count": int(previous.get("count", 1))}, true
					)
				)
		"weapon_0", "weapon_1", "backpack":
			var placement := _inventory.find_valid_placement(item)
			var staging_slot := int(placement.get("slot", -1))
			item["grid_rotation"] = int(placement.get("grid_rotation", 0))
			if staging_slot >= 0 and _inventory.put_item_in_empty_slot(staging_slot, item, count):
				moved = (
					_equip_weapon_from_inventory(staging_slot, item, int(target_kind.trim_prefix("weapon_")))
					if target_kind.begins_with("weapon_")
					else _equip_backpack_from_inventory(staging_slot, item)
				)
		_ when target_kind.begins_with("attachment_"):
			var placement := _inventory.find_valid_placement(item)
			var staging_slot := int(placement.get("slot", -1))
			item["grid_rotation"] = int(placement.get("grid_rotation", 0))
			var parts := target_kind.split("_")
			if staging_slot >= 0 and parts.size() >= 3 and _inventory.put_item_in_empty_slot(staging_slot, item, count):
				moved = _install_attachment_from_inventory(
					staging_slot, item, int(parts[1]), int(parts[2])
				)
	if moved:
		_sync_quick_item_state()
		return
	_inventory.restore_slots_snapshot(inventory_before)
	_quick_inventory.restore_slots_snapshot(quick_before)
	_insurance.restore_slots_snapshot(insurance_before)
	status_label.text = "移动失败，物品仍保留在保险格"


func _find_empty_inventory_slot() -> int:
	for index in _inventory.get_capacity():
		if _inventory.get_slot(index).is_empty():
			return index
	return -1


func _on_inventory_item_clicked(slot_index: int, _item_hint: Dictionary) -> void:
	var slot := _inventory.get_slot(slot_index)
	if slot.is_empty():
		return
	var item := slot.get("item", {}) as Dictionary
	if SpecialItemCatalog.contains(str(item.get("id", ""))):
		status_label.text = "旧物资可回收，不提供技能次数。请在99F基地点击特殊技能槽。"
		return
	if item.get("type", "") == "weapon":
		_equip_weapon_from_inventory(slot_index, item)
		return
	if str(item.get("type", "")) == "equipment" and str(item.get("subtype", "")) == "backpack":
		_equip_backpack_from_inventory(slot_index, item)
		return
	if str(item.get("subtype", "")) == "flashlight_module":
		var flashlight_handler := ItemUseHandler.new()
		var flashlight_applied := flashlight_handler.apply(item, {"player": player, "extraction_director": self})
		flashlight_handler.free()
		if flashlight_applied:
			_inventory.remove_from_slot(slot_index, 1)
			status_label.text = "已安装%s" % item.get("name", "手电筒模块")
		else:
			status_label.text = "%s只能在99F基地安装" % item.get("name", "手电筒模块")
		return
	if item.get("type", "") == "attachment":
		_install_attachment_from_inventory(slot_index, item, player.get_active_weapon_slot(), _slot_type_for_item(item))
		return
	if item.get("type", "") == "module":
		# 子弹模块走专用事务（写武器实例 + 旧模块回背包 + 装备界面立刻刷新）；
		# 其它模块（手电筒等）仍走原来的就地挂载路径。
		if str(item.get("subtype", "")) == "bullet":
			# 2026-10-19：手动更换总闸关闭。这里先拦一次，避免「先从背包扣 1 个、
			# 事务再拒绝」的中间态；真正的判据仍在 Player3D 事务里。
			if not WeaponBulletDrop.is_manual_swap_enabled():
				_reject_manual_bullet_module_swap()
				return
			_install_bullet_module_from_inventory(
				slot_index, item, player.get_active_weapon_slot()
			)
		elif _can_swap_installed_module(item, slot_index):
			_inventory.remove_from_slot(slot_index, 1)
			if not _install_weapon_module_from_item(item):
				_inventory.add_item(item, 1)
		return
	var use_action := str(item.get("use_action", ""))
	if use_action.is_empty():
		status_label.text = "%s：右键可存入保险格" % item.get("name", "物品")
		return
	var handler := ItemUseHandler.new()
	var applied := handler.apply(item, {"player": player, "extraction_director": self})
	handler.free()
	if applied:
		_inventory.remove_from_slot(slot_index, 1)
		status_label.text = "已使用 %s" % item.get("name", "物品")
	else:
		status_label.text = "%s 当前无法使用" % item.get("name", "物品")


func _on_weapon_slot_equip_requested(source_slot_index: int, weapon_slot_index: int) -> void:
	var slot := _inventory.get_slot(source_slot_index)
	if slot.is_empty():
		return
	var item := slot.get("item", {}) as Dictionary
	if str(item.get("type", "")) != "weapon":
		status_label.text = "只能把枪械拖入主/副武器栏"
		return
	_equip_weapon_from_inventory(source_slot_index, item, weapon_slot_index)


func _on_attachment_slot_install_requested(
	source_slot_index: int, weapon_slot_index: int, attachment_slot_type: int
) -> void:
	var source := _inventory.get_slot(source_slot_index)
	if source.is_empty():
		return
	_install_attachment_from_inventory(
		source_slot_index,
		source.get("item", {}) as Dictionary,
		weapon_slot_index,
		attachment_slot_type
	)


func _on_attachment_slot_remove_requested(
	weapon_slot_index: int, attachment_slot_type: int, target_slot_index: int
) -> void:
	_remove_attachment_to_inventory(weapon_slot_index, attachment_slot_type, target_slot_index)


func _on_attachment_slot_drop_requested(weapon_slot_index: int, attachment_slot_type: int) -> void:
	if player == null or not player.has_method("remove_attachment_from_weapon_slot"):
		return
	var result := player.call(
		"remove_attachment_from_weapon_slot", weapon_slot_index, attachment_slot_type
	) as Dictionary
	if not bool(result.get("success", false)):
		status_label.text = str(result.get("reason", "配件拆卸失败"))
		return
	var removed_item := result.get("removed_item", {}) as Dictionary
	if _drop_inventory_item_to_world(removed_item, 1):
		status_label.text = "已从%s拆下并丢弃%s" % [
			"主武器" if weapon_slot_index == 0 else "副武器",
			removed_item.get("name", "配件"),
		]
		return
	var rollback := player.call(
		"install_attachment_item_to_weapon_slot",
		removed_item,
		weapon_slot_index,
		attachment_slot_type
	) as Dictionary
	status_label.text = (
		"丢弃失败，配件已恢复到原枪"
		if bool(rollback.get("success", false))
		else "配件丢弃事务异常：恢复失败"
	)


func get_equipped_backpack_item() -> Dictionary:
	return player.get_equipped_backpack_item() if player != null and player.has_method("get_equipped_backpack_item") else {}


func get_backpack_equipment_snapshot() -> Dictionary:
	var snapshot := player.get_backpack_equipment_snapshot() if player != null and player.has_method("get_backpack_equipment_snapshot") else {}
	snapshot["base_capacity"] = BASE_INVENTORY_CAPACITY
	snapshot["inventory_capacity"] = _inventory.get_capacity() if _inventory != null else BASE_INVENTORY_CAPACITY
	return snapshot


func _on_backpack_slot_equip_requested(source_slot_index: int) -> void:
	var slot := _inventory.get_slot(source_slot_index)
	if slot.is_empty():
		return
	_equip_backpack_from_inventory(source_slot_index, slot.get("item", {}) as Dictionary)


func _equip_backpack_from_inventory(slot_index: int, item: Dictionary) -> bool:
	if player == null or not player.has_method("equip_backpack_item"):
		return false
	if str(item.get("type", "")) != "equipment" or str(item.get("subtype", "")) != "backpack":
		status_label.text = "只能把背包装备拖入背包栏"
		return false
	var source := _inventory.get_slot(slot_index)
	if int(source.get("count", 0)) != 1 or str(source.item.get("id", "")) != str(item.get("id", "")):
		return false
	var target_capacity := BASE_INVENTORY_CAPACITY + int(item.get("extra_slots", 0))
	var old_item := get_equipped_backpack_item()
	var plan := _inventory.plan_backpack_change(target_capacity, slot_index, old_item)
	if plan.is_empty() or (not plan.overflow.is_empty() and not _can_spawn_overflow_in_current_room()):
		status_label.text = "更换背包失败：当前房间无法安置物品"
		return false
	var equip_result := player.call("equip_backpack_item", item) as Dictionary
	if not bool(equip_result.get("success", false)):
		status_label.text = str(equip_result.get("reason", "背包装备失败"))
		return false
	var overflow: Array[Dictionary] = plan.overflow
	_inventory.commit_backpack_change(plan)
	_drop_backpack_capacity_overflow(overflow)
	_emit_backpack_equipment_changed()
	status_label.text = "已装备%s · 背包容量%d格%s" % [
		item.get("name", "背包"), target_capacity,
		" · %d格物品已落地" % overflow.size() if not overflow.is_empty() else "",
	]
	return true


func _on_equipped_backpack_to_inventory_requested(target_slot_index: int) -> void:
	if player == null or not player.has_method("unequip_backpack_item"):
		return
	if target_slot_index < 0 or target_slot_index >= BASE_INVENTORY_CAPACITY:
		status_label.text = "卸下背包时请选择基础%d格内的空格" % BASE_INVENTORY_CAPACITY
		return
	var current := get_equipped_backpack_item()
	if current.is_empty() or not _inventory.can_place_item_at(current, target_slot_index, int(current.get("grid_rotation", 0))):
		status_label.text = "卸下背包失败：目标区域不足"
		return
	var plan := _inventory.plan_backpack_change(BASE_INVENTORY_CAPACITY, -1, current, target_slot_index)
	if plan.is_empty() or (not plan.overflow.is_empty() and not _can_spawn_overflow_in_current_room()):
		status_label.text = "卸下背包失败：基础格或落地空间不足"
		return
	var result := player.call("unequip_backpack_item") as Dictionary
	if not bool(result.get("success", false)):
		status_label.text = str(result.get("reason", "卸下背包失败"))
		return
	var overflow: Array[Dictionary] = plan.overflow
	_inventory.commit_backpack_change(plan)
	_drop_backpack_capacity_overflow(overflow)
	_emit_backpack_equipment_changed()
	status_label.text = "已卸下%s%s" % [
		current.get("name", "背包"),
		" · %d格物品已落地" % overflow.size() if not overflow.is_empty() else "",
	]


func _on_equipped_backpack_drop_requested() -> void:
	if player == null or not player.has_method("unequip_backpack_item"):
		return
	var current := get_equipped_backpack_item()
	if current.is_empty():
		return
	var plan := _inventory.plan_backpack_change(BASE_INVENTORY_CAPACITY, -1, {})
	if not _can_spawn_overflow_in_current_room():
		status_label.text = "丢弃背包失败：当前房间无法生成溢出物"
		return
	var result := player.call("unequip_backpack_item") as Dictionary
	if not bool(result.get("success", false)):
		return
	var old_item := result.get("old_item", {}) as Dictionary
	if not _drop_inventory_item_to_world(old_item, 1):
		player.call("equip_backpack_item", old_item)
		status_label.text = "丢弃背包失败：已恢复装备"
		return
	var overflow: Array[Dictionary] = plan.overflow
	_inventory.commit_backpack_change(plan)
	_drop_backpack_capacity_overflow(overflow)
	_emit_backpack_equipment_changed()
	status_label.text = "已丢弃%s · 容量恢复%d格%s" % [
		old_item.get("name", "背包"), BASE_INVENTORY_CAPACITY,
		" · %d格物品同时落地" % overflow.size() if not overflow.is_empty() else "",
	]


func _can_spawn_overflow_in_current_room() -> bool:
	return player != null and _room_by_id.get(_current_room_id) is DungeonRoom3D


func _drop_backpack_capacity_overflow(overflow: Array[Dictionary]) -> void:
	for entry in overflow:
		var item := entry.get("item", {}) as Dictionary
		var count := int(entry.get("count", 1))
		_drop_inventory_item_to_world(item, count)


func _emit_backpack_equipment_changed() -> void:
	var snapshot := get_backpack_equipment_snapshot()
	backpack_equipment_changed.emit(snapshot)
	_refresh_loot_label()


func _on_quick_item_assignment_requested(quick_slot_index: int, item_id: String) -> void:
	# 兼容旧调用与旧测试：ID引用不再作为正式所有权，只用于定位背包
	# 中的真实物品组并迁入快捷槽。
	var source_slot := _find_inventory_item_slot(item_id)
	if source_slot < 0 or not _move_inventory_item_to_quick(source_slot, quick_slot_index):
		status_label.text = "背包中没有可移动到快捷栏的%s" % item_id


func _on_inventory_item_to_quick_requested(source_slot_index: int, quick_slot_index: int) -> void:
	_move_inventory_item_to_quick(source_slot_index, quick_slot_index)


func _move_inventory_item_to_quick(source_slot_index: int, quick_slot_index: int) -> bool:
	if quick_slot_index < 0 or quick_slot_index >= _quick_inventory.get_capacity():
		return false
	var source := _inventory.get_slot(source_slot_index)
	if source.is_empty():
		return false
	var item := source.get("item", {}) as Dictionary
	if str(item.get("use_action", "")).is_empty():
		status_label.text = "该物品不能主动使用，无法放入快捷栏"
		return false
	var inventory_before := _inventory.get_slots_snapshot()
	var quick_before := _quick_inventory.get_slots_snapshot()
	var previous := _quick_inventory.get_slot(quick_slot_index)
	_inventory.clear_slot(source_slot_index)
	if not previous.is_empty():
		_quick_inventory.clear_slot(quick_slot_index)
	var moved := _quick_inventory.put_item_in_empty_slot(
		quick_slot_index, item, int(source.get("count", 1))
	)
	if moved and not previous.is_empty():
		moved = _inventory.put_item_in_empty_slot(
			source_slot_index,
			previous.get("item", {}) as Dictionary,
			int(previous.get("count", 1))
		)
	if not moved:
		_inventory.restore_slots_snapshot(inventory_before)
		_quick_inventory.restore_slots_snapshot(quick_before)
		status_label.text = "快捷栏移动失败，物品已回滚"
		return false
	_sync_quick_item_state()
	status_label.text = "已将%s移动到快捷键%d" % [item.get("name", "物品"), quick_slot_index + 3]
	return true


func _on_quick_item_move_requested(
	source_quick_index: int, target_index: int, target_kind: String
) -> void:
	var source := _quick_inventory.get_slot(source_quick_index)
	if source.is_empty():
		return
	var quick_before := _quick_inventory.get_slots_snapshot()
	var inventory_before := _inventory.get_slots_snapshot()
	var insurance_before := _insurance.get_slots_snapshot()
	var item := source.get("item", {}) as Dictionary
	var count := int(source.get("count", 1))
	var moved := false
	match target_kind:
		"inventory":
			if _inventory.get_slot(target_index).is_empty():
				_quick_inventory.clear_slot(source_quick_index)
				moved = _inventory.put_item_in_empty_slot(target_index, item, count)
		"quick_0", "quick_1":
			var target_quick_index := int(target_kind.trim_prefix("quick_"))
			if target_quick_index == source_quick_index:
				moved = true
			else:
				moved = _quick_inventory.move_or_swap_slots(source_quick_index, target_quick_index)
		"insurance":
			moved = _insurance.insure_item_to_slot(
				_quick_inventory, source_quick_index, target_index
			)
		"drop":
			_quick_inventory.clear_slot(source_quick_index)
			moved = _drop_inventory_item_to_world(item, count)
	if not moved:
		_inventory.restore_slots_snapshot(inventory_before)
		_quick_inventory.restore_slots_snapshot(quick_before)
		_insurance.restore_slots_snapshot(insurance_before)
		status_label.text = "快捷物品移动失败，已恢复原位置"
		return
	_sync_quick_item_state()


func _sync_quick_item_ids() -> void:
	_quick_item_ids = ["", ""]
	for quick_index in range(2):
		var slot := _quick_inventory.get_slot(quick_index)
		if not slot.is_empty():
			_quick_item_ids[quick_index] = str((slot.get("item", {}) as Dictionary).get("id", ""))


func _sync_quick_item_state() -> void:
	_sync_quick_item_ids()
	if _inventory_ui != null:
		_inventory_ui.set_quick_item_module(_quick_inventory)
	_refresh_quick_item_hud()


func _find_inventory_item_slot(item_id: String) -> int:
	if item_id.is_empty():
		return -1
	for entry in _inventory.get_occupied_slots():
		if str((entry.get("item", {}) as Dictionary).get("id", "")) == item_id:
			return int(entry.get("slot", -1))
	return -1


func _use_quick_item(quick_slot_index: int) -> bool:
	if quick_slot_index < 0 or quick_slot_index >= _quick_inventory.get_capacity():
		return false
	var slot := _quick_inventory.get_slot(quick_slot_index)
	if slot.is_empty():
		status_label.text = "快捷栏%d没有物品" % (quick_slot_index + 3)
		return false
	var item := slot.get("item", {}) as Dictionary
	var handler := ItemUseHandler.new()
	var applied := handler.apply(item, {"player": player, "extraction_director": self})
	handler.free()
	if not applied:
		status_label.text = "%s当前无法使用" % item.get("name", "物品")
		return false
	if not _quick_inventory.remove_from_slot(quick_slot_index, 1):
		status_label.text = "使用结算失败，物品未扣除"
		return false
	_sync_quick_item_state()
	status_label.text = "[%d] 已使用%s" % [quick_slot_index + 3, item.get("name", "物品")]
	return true


func _refresh_quick_item_hud() -> void:
	if _hud_quick_item_icons.size() < 2 or _hud_quick_item_labels.size() < 2:
		return
	for quick_index in range(2):
		var slot := _quick_inventory.get_slot(quick_index) if _quick_inventory != null else {}
		var label := _hud_quick_item_labels[quick_index]
		var panel := label.get_parent().get_parent() as PanelContainer
		# 2026-12-02 主人要求①：空槽只留快捷键 `[3]` / `[4]`，不给"空"字、不给方块背板。
		# 有物品时才恢复 46% 墨底（图标需要底托）并显示 `[3] ×N`。
		panel.add_theme_stylebox_override("panel", _make_quick_item_slot_style(not slot.is_empty()))
		if slot.is_empty():
			var empty_icon := _hud_quick_item_icons[quick_index] as ItemModelIcon3D
			if empty_icon != null:
				empty_icon.clear_model()
			label.text = "[%d]" % (quick_index + 3)
			panel.tooltip_text = "快捷物品 [键%d] · 空" % (quick_index + 3)
			continue
		var item := slot.get("item", {}) as Dictionary
		var item_id := str(item.get("id", ""))
		var count := int(slot.get("count", 1))
		var quick_icon := _ensure_hud_quick_item_icon(quick_index)
		if quick_icon != null:
			quick_icon.configure(item)
		label.text = "[%d] ×%d" % [quick_index + 3, count]
		panel.tooltip_text = "点击使用 [键%d] · %s ×%d" % [quick_index + 3, item.get("name", item_id), count]


func _ensure_hud_quick_item_icon(quick_index: int) -> ItemModelIcon3D:
	if quick_index < 0 or quick_index >= _hud_quick_item_icons.size() or quick_index >= _hud_quick_item_icon_hosts.size():
		return null
	var existing := _hud_quick_item_icons[quick_index] as ItemModelIcon3D
	if existing != null and is_instance_valid(existing):
		return existing
	var icon := ITEM_MODEL_ICON_SCENE.instantiate() as ItemModelIcon3D
	icon.name = "QuickItemModelIcon3D_%d" % quick_index
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 同样交给自适应取景；原 0.68 是「按小图标另调一档」的写法，现在由模型外接盒决定。
	_hud_quick_item_icon_hosts[quick_index].add_child(icon)
	_hud_quick_item_icons[quick_index] = icon
	return icon


func _select_weapon_slot(slot_index: int) -> bool:
	if player == null or not player.has_method("request_weapon_slot"):
		return false
	var result := player.call("request_weapon_slot", slot_index) as Dictionary
	if not bool(result.get("success", false)):
		status_label.text = str(result.get("reason", "武器切换失败"))
		return false
	if bool(result.get("pending", false)):
		status_label.text = "正在收起武器" if bool(result.get("holstering", false)) else "正在取出[%d]武器" % (slot_index + 1)
		return true
	var snapshot := result.get("snapshot", player.get_weapon_presentation_snapshot()) as Dictionary
	status_label.text = "已切换至[%d] %s #%s" % [
		slot_index + 1, snapshot.get("display_name", "武器"), snapshot.get("instance_suffix", "------"),
	]
	return true


func _equip_weapon_from_inventory(slot_index: int, item: Dictionary, target_weapon_slot := -1) -> bool:
	var result: Dictionary = EQUIPMENT_TRANSACTION_SERVICE.equip_weapon_from_inventory(
		_inventory, player, slot_index, item, target_weapon_slot
	)
	if not bool(result.get("success", false)):
		status_label.text = str(result.get("message", "换枪失败"))
		return false
	var snapshot := result.get("snapshot", {}) as Dictionary
	status_label.text = "已装备到%s：%s #%s · 构筑 %d/%d · 原武器完整放回背包" % [
		"当前栏" if target_weapon_slot < 0 else "主武器栏" if target_weapon_slot == 0 else "副武器栏",
		snapshot.get("display_name", item.get("name", "武器")),
		snapshot.get("instance_suffix", "------"),
		snapshot.get("fate_slot_used", 0),
		snapshot.get("fate_slot_capacity", 0),
	]
	return true


func _on_equipped_weapon_to_inventory_requested(weapon_slot_index: int, target_slot_index: int) -> void:
	if player == null or not player.has_method("unequip_weapon_item_from_slot"):
		return
	if not _inventory.get_slot(target_slot_index).is_empty():
		status_label.text = "卸装失败：目标背包格已有物品"
		return
	var result := player.call("unequip_weapon_item_from_slot", weapon_slot_index) as Dictionary
	if not bool(result.get("success", false)):
		status_label.text = str(result.get("reason", "卸装失败"))
		return
	var old_item := result.get("old_item", {}) as Dictionary
	if not _inventory.put_item_in_empty_slot(target_slot_index, old_item, 1):
		var rollback := player.call("equip_weapon_item_to_slot", old_item, weapon_slot_index) as Dictionary
		status_label.text = (
			"卸装失败：背包写入失败，已恢复原武器"
			if bool(rollback.get("success", false))
			else "卸装事务异常：原武器恢复失败"
		)
		return
	status_label.text = "已卸下 %s #%s · 完整构筑进入背包" % [
		old_item.get("name", "武器"),
		str(old_item.get("weapon_instance_id", "")).right(6).to_upper(),
	]


func _on_equipped_weapon_drop_requested(weapon_slot_index: int) -> void:
	if player == null or not player.has_method("unequip_weapon_item_from_slot"):
		return
	var result := player.call("unequip_weapon_item_from_slot", weapon_slot_index) as Dictionary
	if not bool(result.get("success", false)):
		status_label.text = str(result.get("reason", "卸装失败"))
		return
	var old_item := result.get("old_item", {}) as Dictionary
	if not _drop_inventory_item_to_world(old_item, 1):
		var rollback := player.call("equip_weapon_item_to_slot", old_item, weapon_slot_index) as Dictionary
		status_label.text = (
			"丢弃失败：已恢复原武器"
			if bool(rollback.get("success", false))
			else "丢弃事务异常：原武器恢复失败"
		)
		return
	status_label.text = "已卸下并丢弃 %s #%s" % [
		old_item.get("name", "武器"),
		str(old_item.get("weapon_instance_id", "")).right(6).to_upper(),
	]


func _install_attachment_from_inventory(
	source_slot_index: int,
	item: Dictionary,
	weapon_slot_index: int,
	attachment_slot_type: int
) -> bool:
	if player == null or not player.has_method("install_attachment_item_to_weapon_slot"):
		return false
	if str(item.get("type", "")) != "attachment":
		status_label.text = "只能把枪械配件拖入配件槽"
		return false
	var inventory_before := _inventory.get_slots_snapshot()
	if not _inventory.remove_from_slot(source_slot_index, 1):
		return false
	var result := player.call(
		"install_attachment_item_to_weapon_slot", item, weapon_slot_index, attachment_slot_type
	) as Dictionary
	if not bool(result.get("success", false)):
		_inventory.restore_slots_snapshot(inventory_before)
		status_label.text = str(result.get("reason", "配件安装失败"))
		return false
	var removed_item := result.get("removed_item", {}) as Dictionary
	if not removed_item.is_empty() and _inventory.add_item(removed_item, 1) != 1:
		# 背包写入异常时把旧配件重新装回，并精确恢复格位快照。
		player.call(
			"install_attachment_item_to_weapon_slot",
			removed_item,
			weapon_slot_index,
			attachment_slot_type
		)
		_inventory.restore_slots_snapshot(inventory_before)
		status_label.text = "配件交换失败：旧配件无法返回背包，已回滚"
		return false
	status_label.text = "已给%s安装%s%s" % [
		"主武器" if weapon_slot_index == 0 else "副武器",
		item.get("name", "配件"),
		" · 旧配件已回到背包" if not removed_item.is_empty() else "",
	]
	return true


func _remove_attachment_to_inventory(
	weapon_slot_index: int, attachment_slot_type: int, target_slot_index: int = -1
) -> bool:
	if player == null or not player.has_method("remove_attachment_from_weapon_slot"):
		return false
	if target_slot_index >= 0 and not _inventory.get_slot(target_slot_index).is_empty():
		status_label.text = "拆卸失败：目标背包格已有物品"
		return false
	var result := player.call(
		"remove_attachment_from_weapon_slot", weapon_slot_index, attachment_slot_type
	) as Dictionary
	if not bool(result.get("success", false)):
		status_label.text = str(result.get("reason", "配件拆卸失败"))
		return false
	var removed_item := result.get("removed_item", {}) as Dictionary
	var stored := (
		_inventory.put_item_in_empty_slot(target_slot_index, removed_item, 1)
		if target_slot_index >= 0
		else _inventory.add_item(removed_item, 1) == 1
	)
	if not stored:
		var rollback := player.call(
			"install_attachment_item_to_weapon_slot",
			removed_item,
			weapon_slot_index,
			attachment_slot_type
		) as Dictionary
		status_label.text = (
			"背包已满，配件已恢复到原枪"
			if bool(rollback.get("success", false))
			else "拆卸事务异常：配件恢复失败"
		)
		return false
	status_label.text = "已从%s拆下%s" % [
		"主武器" if weapon_slot_index == 0 else "副武器",
		removed_item.get("name", AssemblyNode.get_attachment_slot_display_name(attachment_slot_type)),
	]
	return true


## 子弹模块从背包装入指定主/副武器的弹药槽（装备界面拖放 → 武器格）。
##
## 事务顺序：先从背包扣 1 个 → 调 `Player3D.install_bullet_module_to_weapon_slot`
## （写武器实例 + 刷新运行态）→ 换下的旧模块放回背包。任何一步失败都整体回滚，
## 不能出现「背包少了模块、枪上也没装上」的中间态。
func _on_bullet_module_install_requested(source_slot_index: int, weapon_slot_index: int) -> void:
	var source := _inventory.get_slot(source_slot_index)
	if source.is_empty():
		return
	_install_bullet_module_from_inventory(
		source_slot_index, source.get("item", {}) as Dictionary, weapon_slot_index
	)


## 手动更换弹药模块的统一拒绝口（2026-10-19 总闸关闭）。
##
## 背包左键与 `_install_bullet_module_from_inventory` 都先经过这里；账本
## 《背包物品调用索引》的「使用/装配入口」也指向本函数 —— 它如实描述当前唯一行为：
## 拒绝手动换弹，并提示去枪械工坊。
func _reject_manual_bullet_module_swap() -> bool:
	status_label.text = WeaponBulletDrop.manual_swap_block_reason()
	return false


func _install_bullet_module_from_inventory(
	source_slot_index: int, item: Dictionary, weapon_slot_index: int
) -> bool:
	if player == null or not player.has_method("install_bullet_module_to_weapon_slot"):
		return false
	if str(item.get("type", "")) != "module" or str(item.get("subtype", "")) != "bullet":
		status_label.text = "只能把子弹模块拖到武器格"
		return false
	# 先判渠道，再动背包：总闸关闭时不能先 remove_from_slot 再回滚。
	if not WeaponBulletDrop.is_manual_swap_enabled():
		return _reject_manual_bullet_module_swap()
	if not _inventory.remove_from_slot(source_slot_index, 1):
		return false
	var result := player.call(
		"install_bullet_module_to_weapon_slot", item, weapon_slot_index
	) as Dictionary
	if not bool(result.get("success", false)):
		_inventory.add_item(item, 1)
		status_label.text = str(result.get("reason", "子弹模块装配失败"))
		return false
	var removed_item := result.get("removed_item", {}) as Dictionary
	if not removed_item.is_empty() and _inventory.add_item(removed_item, 1) <= 0:
		# 背包放不下换下的旧模块 ⇒ 把旧弹装回去、新弹退回，保持与操作前一致。
		player.call("install_bullet_module_to_weapon_slot", removed_item, weapon_slot_index)
		_inventory.add_item(item, 1)
		status_label.text = "弹药槽更换失败 · 背包没有空间容纳换下的模块"
		return false
	status_label.text = "已把%s装到%s%s" % [
		item.get("name", "子弹模块"),
		"主武器" if weapon_slot_index == 0 else "副武器",
		"" if removed_item.is_empty() else "（换下%s）" % removed_item.get("name", "旧模块"),
	]
	return true


func _install_weapon_module_from_item(item: Dictionary) -> bool:
	var tree := player.get_weapon_tree()
	if tree == null or tree.get_root() == null:
		return false
	# 局内快捷装配这条链**绕过** `Player3D.install_bullet_module_to_weapon_slot`，
	# 直接改运行树；不在这里单独拦一次，绑定锁定形同虚设。
	# 2026-10-19 追加：手动更换总闸关闭后，非掉落枪也走不到这条旁路。
	if str(item.get("subtype", "")) == "bullet":
		if tree.bullet_module_locked:
			status_label.text = "该枪的弹药模块已绑定，无法手动更换（需在枪械工坊）"
			return false
		if not WeaponBulletDrop.is_manual_swap_enabled():
			return _reject_manual_bullet_module_swap()
	var new_node := BlueprintRegistry.create_assembly_node(str(item.get("assembly_id", item.get("id", ""))))
	if new_node == null:
		return false
	var slot_type := AssemblyNode.SlotType.MOUNT
	match str(item.get("subtype", "")):
		"bullet":
			slot_type = AssemblyNode.SlotType.BULLET
		"muzzle":
			slot_type = AssemblyNode.SlotType.MUZZLE
		"magazine":
			slot_type = AssemblyNode.SlotType.MAGAZINE
		_:
			slot_type = AssemblyNode.SlotType.MOUNT
	var root := tree.get_root()
	var existing := root.slots.get(slot_type) as AssemblyNode
	if existing != null and _item_id_for_assembly_node(existing) == str(item.get("id", "")):
		new_node.free()
		status_label.text = "当前槽位已经装配 %s" % item.get("name", "模块")
		return false
	if existing != null:
		tree.unmount(existing)
	if not tree.mount(root, slot_type, new_node):
		if existing != null:
			tree.mount(root, slot_type, existing)
		new_node.free()
		return false
	if existing != null:
		var old_item := _item_for_assembly_node(existing)
		if old_item.is_empty() or _inventory.add_item(old_item, 1) <= 0:
			tree.unmount(new_node)
			tree.mount(root, slot_type, existing)
			new_node.free()
			status_label.text = "模块交换失败 · 换下的模块无法放回背包"
			return false
		existing.free()
		status_label.text = "已装配 %s · 旧模块放回背包" % item.get("name", "模块")
	else:
		status_label.text = "已装配 %s" % item.get("name", "模块")
	return true


func _can_swap_installed_module(item: Dictionary, source_slot_index: int) -> bool:
	var tree := player.get_weapon_tree()
	if tree == null or tree.get_root() == null:
		return false
	var slot_type := _slot_type_for_item(item)
	var existing := tree.get_root().slots.get(slot_type) as AssemblyNode
	if existing == null:
		return true
	var existing_item := _item_for_assembly_node(existing)
	if existing_item.is_empty():
		status_label.text = "当前模块缺少物品映射，已阻止可能的数据丢失"
		return false
	if _item_id_for_assembly_node(existing) == str(item.get("id", "")):
		status_label.text = "当前槽位已经装配 %s" % item.get("name", "模块")
		return false
	if _inventory.get_free_slots() > 0:
		return true
	var source_slot := _inventory.get_slot(source_slot_index)
	if int(source_slot.get("count", 0)) <= 1:
		return true
	var existing_id := str(existing_item.get("id", ""))
	var stack_max := maxi(1, int(existing_item.get("stack_max", 1)))
	for occupied in _inventory.get_occupied_slots():
		if str((occupied.get("item", {}) as Dictionary).get("id", "")) == existing_id:
			if int(occupied.get("count", 0)) < stack_max:
				return true
	status_label.text = "背包没有空间容纳换下的模块"
	return false


func _slot_type_for_item(item: Dictionary) -> int:
	match str(item.get("subtype", "")):
		"bullet":
			return AssemblyNode.SlotType.BULLET
		"muzzle":
			return AssemblyNode.SlotType.MUZZLE
		"magazine":
			return AssemblyNode.SlotType.MAGAZINE
		"scope":
			return AssemblyNode.SlotType.SCOPE
		"stock":
			return AssemblyNode.SlotType.STOCK
		"external":
			return AssemblyNode.SlotType.TACTICAL
		"mutator":
			return AssemblyNode.SlotType.MUTATOR
		_:
			return AssemblyNode.SlotType.MOUNT


func _item_for_weapon_root(root: AssemblyNode) -> Dictionary:
	return BlueprintRegistry.get_item_for_assembly_node(root)


func _item_for_assembly_node(node: AssemblyNode) -> Dictionary:
	return BlueprintRegistry.get_item_for_assembly_node(node)


func _item_id_for_assembly_node(node: AssemblyNode) -> String:
	return BlueprintRegistry.get_item_id_for_assembly_node(node)


func summon_beacon_extraction() -> bool:
	if _emergency_extraction != null and is_instance_valid(_emergency_extraction):
		return false
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	if room == null:
		return false
	_emergency_extraction = _create_extraction_beacon(room, "BEACON", 30.0, false, Vector3.ZERO)
	_emergency_extraction.global_position = player.global_position + player.aim_direction * 2.2
	status_label.text = "紧急撤离信标已部署 · 读条期间不得离开范围"
	return true


func get_inventory_module() -> InventoryModule:
	return _inventory


func confiscate_player_carried_item(target: Node3D) -> Dictionary:
	if target != player or not is_instance_valid(player):
		return {}
	var candidates: Array[Dictionary] = []
	for inventory: InventoryModule in [_inventory, _quick_inventory]:
		if inventory == null:
			continue
		for slot in inventory.get_occupied_slots():
			candidates.append({"inventory": inventory, "slot": slot})
	if candidates.is_empty():
		return {}
	var selected: Dictionary = candidates.pick_random()
	var inventory: InventoryModule = selected["inventory"]
	var slot: Dictionary = selected["slot"]
	if inventory.remove_from_slot(int(slot["slot"]), 1):
		if inventory == _quick_inventory:
			_sync_quick_item_state()
		status_label.text = "收租人夺走了 1 件%s" % slot["item"].get("name", "物品")
		return (slot["item"] as Dictionary).duplicate(true)
	return {}


func collect_elite_rent(enemy: Enemy3D, target: Node3D, forced_kind := "") -> bool:
	if target != player or not is_instance_valid(player) or enemy == null or enemy.elite_id.is_empty():
		return false
	var branches: Array[String] = []
	if (_inventory != null and not _inventory.get_occupied_slots().is_empty()) or (_quick_inventory != null and not _quick_inventory.get_occupied_slots().is_empty()):
		branches.append("item")
	if GameManager.currency > 0:
		branches.append("currency")
	if branches.is_empty() or (not forced_kind.is_empty() and forced_kind not in branches):
		return false
	var kind: String = branches.pick_random() if forced_kind.is_empty() else forced_kind
	var old_slots: Array = _inventory.get_slots_snapshot() if _inventory != null else []
	var old_quick: Array = _quick_inventory.get_slots_snapshot() if _quick_inventory != null else []
	var old_currency := GameManager.currency
	var old_serial := enemy._elite_confiscation_serial
	var old_status := status_label.text
	var old_roaming := _roaming_elite.export_snapshot()
	var transfer_item: Dictionary = {}
	var receipt := {"kind": kind}
	# 这是给档案端的完整武器实例，不是只含 gun_id 的战斗 HUD 快照。
	# `get_equipped_weapon_item()` 返回 WeaponInstance.to_item_dictionary()，保留
	# weapon_instance_id、assembly_snapshot、fate_upgrades、current_ammo 等字段。
	receipt["weapon_snapshot"] = player.get_equipped_weapon_item().duplicate(true)
	receipt["weapon_runtime_snapshot"] = player.get_weapon_snapshot().duplicate(true)
	receipt["source_run_id"] = _run_id
	receipt["source_encounter_id"] = enemy.elite_encounter_instance_id
	if str(receipt["source_encounter_id"]).is_empty() and _roaming_elite.owns(enemy.enemy_data):
		receipt["source_encounter_id"] = str(_roaming_elite.state.get("session_id", ""))
	var source_room := _room_by_id.get(_runtime_current_room_id_for_save()) as DungeonRoom3D
	receipt["source_floor_number"] = int(enemy.enemy_data.get(
		"floor_number", _elite_floor_number(source_room) if source_room != null else maxi(1, visual_theme.difficulty_rank)
	))
	if kind == "item":
		transfer_item = confiscate_player_carried_item(target)
		if transfer_item.is_empty():
			return false
		receipt["item"] = transfer_item.duplicate(true)
	else:
		var amount := maxi(1, int(floor(float(old_currency) * 0.1)))
		if not GameManager.spend_currency(amount):
			return false
		receipt["amount"] = amount
		transfer_item = {
			"id": "__currency__",
			"type": "currency",
			"name": "金币",
			"is_currency": true,
			"count": amount,
			"stack_max": 9999,
		}
	enemy._elite_confiscation_serial += 1
	receipt["receipt_id"] = "%s:%s:%d:rent:%d" % [_run_id, enemy.get_persistent_id(), int(enemy.enemy_data.get("roaming_appearance", 0)), enemy._elite_confiscation_serial]
	_roaming_elite.capture_actor(enemy)
	var journal: Dictionary = _roaming_elite.export_snapshot() if _roaming_elite.owns(enemy.enemy_data) else {}
	# 视觉转移必须在这次档案 + 运行时快照成功落盘后才创建。
	if not EliteRosterService.commit_run_record(enemy.elite_id, journal, build_runtime_save_snapshot(), receipt):
		if _inventory != null:
			_inventory.restore_slots_snapshot(old_slots)
		if _quick_inventory != null:
			_quick_inventory.restore_slots_snapshot(old_quick)
		GameManager.currency = old_currency
		GameManager.currency_changed.emit(old_currency)
		enemy._elite_confiscation_serial = old_serial
		_roaming_elite.state = old_roaming
		status_label.text = old_status
		_sync_quick_item_state()
		_refresh_loot_label()
		return false
	if kind == "currency":
		status_label.text = "收租人夺走了 %d 货币" % int(receipt.amount)
	else:
		status_label.text = "收租人夺走了 1 件%s" % transfer_item.get("name", "物品")
	_sync_quick_item_state()
	_refresh_loot_label()
	_spawn_elite_rent_transfer(transfer_item, player.global_position + Vector3.UP * 0.72, enemy.global_position + Vector3.UP * 1.75)
	return true


func _spawn_elite_rent_transfer(item: Dictionary, source_position: Vector3, collector_position: Vector3) -> void:
	if item.is_empty() or not is_inside_tree():
		return
	var transfer := ELITE_RENT_TRANSFER_SCRIPT.new() as Node3D
	if transfer == null:
		return
	transfer.name = "EliteRentTransfer_%s" % str(item.get("id", "item"))
	add_child(transfer)
	transfer.call("configure", item, source_position, collector_position)
	transfer.call("begin")


func get_insurance_module() -> InsuranceModule:
	return _insurance


func get_last_killed_enemy() -> Dictionary:
	return last_killed_enemy_data.duplicate(true)


func _on_extraction_started(start_duration: float, beacon: ExtractionBeacon3D) -> void:
	if _active_extraction_beacon != null and is_instance_valid(_active_extraction_beacon) and _active_extraction_beacon != beacon:
		beacon.abort_extraction()
		return
	_active_extraction_beacon = beacon
	_extraction_defense_active = beacon.defense_encounter_enabled
	_close_inventory_for_modal()
	_sync_player_input_lock()
	if AudioManager != null:
		AudioManager.play_sfx("extraction_start")
	extraction_panel.visible = true
	extraction_bar.value = 0.0
	var room := _room_by_id.get(_current_room_id) as DungeonRoom3D
	# 子图撤离房跳过防线遭遇：子图房不在 `_room_by_id` 里，按 `_current_room_id`
	# 取的会是玩家**已经离开**的主图房间 —— 表现成「人在子图读条、主图房里刷怪」。
	# 读条、面板与结算全部照旧，只有这一场遭遇不建。
	var skip_defense := not beacon.defense_encounter_enabled
	if skip_defense:
		_extraction_encounter_instance_id = ""
	if not skip_defense and room != null and _encounter_event_director != null:
		var config := _build_extraction_encounter_config(room, start_duration)
		var started := start_encounter_event(config)
		if bool(started.get("ok", false)):
			_extraction_encounter_instance_id = str(started.get("instance_id", ""))
			_advance_extraction_encounter(0.0, beacon)
		else:
			_extraction_encounter_instance_id = ""
			push_warning("[Dungeon3D] Extraction encounter failed to start: %s" % str(started))
	# 自由撤离：玩家可移动、可射击，30 秒读条中只会越过阈值才离开。
	status_label.text = "%s撤离启动 · %.0f秒后安全返航，行动自由" % [
		beacon.beacon_type,
		start_duration,
	]


func _on_extraction_progress(progress: float, beacon: ExtractionBeacon3D) -> void:
	if beacon != _active_extraction_beacon:
		return
	extraction_bar.value = progress * 100.0
	_advance_extraction_encounter(progress, beacon)


func _advance_extraction_encounter(progress: float, beacon: ExtractionBeacon3D) -> void:
	if beacon != _active_extraction_beacon or _extraction_encounter_instance_id.is_empty():
		return
	var result := advance_encounter_event(_extraction_encounter_instance_id, progress)
	if not bool(result.get("ok", false)):
		push_warning("[Dungeon3D] Extraction encounter progress rejected: %s" % str(result))


func _on_extraction_cancelled(beacon: ExtractionBeacon3D) -> void:
	if beacon != _active_extraction_beacon:
		return
	if not _extraction_encounter_instance_id.is_empty() and _encounter_event_director != null:
		cancel_encounter_event(_extraction_encounter_instance_id, "extraction_cancelled", false)
	_extraction_encounter_instance_id = ""
	_extraction_defense_active = false
	_active_extraction_beacon = null
	_sync_player_input_lock()
	if AudioManager != null:
		AudioManager.play_sfx("extraction_abort")
	extraction_panel.visible = false
	status_label.text = "撤离中断 · 受击或离开同步范围，拦截者仍然存在"


func _on_extraction_completed(beacon: ExtractionBeacon3D) -> void:
	if _active_extraction_beacon != null and beacon != _active_extraction_beacon:
		return
	_extraction_encounter_instance_id = ""
	# 阵亡优先，双条件缺一不可：
	# `_completed` 防一次行动结算两次；`_is_player_dead()` 防「阵亡被判撤离成功」——
	# 信标 _process 只认读条归零，不看玩家死活，尸体旁的读条会照常走完。
	if _completed or _is_player_dead():
		_extraction_defense_active = false
		_active_extraction_beacon = null
		if is_instance_valid(beacon):
			beacon.abort_extraction()
		return
	_extraction_defense_active = false
	_active_extraction_beacon = null
	if AudioManager != null:
		AudioManager.play_sfx("extraction_done")
	_finish_run(true)


## 玩家是否已阵亡。状态机负责「死亡动画进行中」，HP 负责「动画尚未开始」，
## 两个判据都要看：只查状态机会漏掉 take_damage 里 HP 刚归零的那一帧。
func _is_player_dead() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	return player.get_state_machine_state() == "dead" or player.current_hp <= 0


## 阵亡时作废进行中的撤离：中断读条并解绑，避免信标在尸体旁读到 0 秒后判撤离成功。
## 顺序是契约 —— 先清 _active_extraction_beacon 再 abort，让 extraction_cancelled
## 回调在「不再是当前信标」处直接返回，不要用「受击中断」文案顶掉死亡文案。
func _abort_extraction_on_death() -> void:
	if _encounter_event_director != null:
		_encounter_event_director.cancel_all("player_dead")
	_extraction_encounter_instance_id = ""
	var beacon := _active_extraction_beacon
	_active_extraction_beacon = null
	_extraction_defense_active = false
	if beacon != null and is_instance_valid(beacon):
		beacon.abort_extraction()
	extraction_panel.visible = false


func _build_extraction_encounter_config(room: DungeonRoom3D, duration_sec: float) -> Dictionary:
	var floor := maxi(1, visual_theme.difficulty_rank)
	var floor_level := clampi(_record_index(room.room_id) / 3, 0, 3)
	var stages: Array = []
	stages.append({"at_ratio": 0.0, "monsters": _roll_extraction_specs("random", 4, floor, floor_level)})
	stages.append({"at_ratio": 0.18, "monsters": _roll_extraction_specs("ambush", 5, floor, floor_level)})
	stages.append({"at_ratio": 0.36, "monsters": _roll_extraction_specs("ambush", 6, floor, floor_level)})
	var mixed_stage := [{"type": "elite", "count": 1}]
	mixed_stage.append_array(_roll_extraction_specs("random", 3, floor, floor_level))
	stages.append({"at_ratio": 0.58, "monsters": mixed_stage})
	var final_stage := [{"type": "elite", "count": 2}]
	final_stage.append_array(_roll_extraction_specs("ambush", 4, floor, floor_level))
	stages.append({"at_ratio": 0.78, "monsters": final_stage})
	return {
		"schema_version": 1,
		"event_id": "extraction_defense:%s" % room.room_id,
		"room_id": room.room_id,
		"duration_sec": maxf(0.1, duration_sec),
		"completion": "timer",
		"progress_mode": "external",
		"leave_policy": "follow_current_room",
		"follow_current_room": true,
		"max_alive": 2147483647,
		"prereqs": {"player_alive": true, "run_active": true},
		"stages": stages,
		"on_completed": [],
	}

func _roll_extraction_specs(mode: String, count: int, floor: int, floor_level: int) -> Array:
	var generated: Array[Dictionary] = []
	if mode == "random":
		while generated.size() < count:
			generated.append_array(_monster_injector.generate_enemies({
				"type": "random", "floor": floor, "floor_level": floor_level,
			}))
	else:
		generated.assign(_monster_injector.generate_enemies({
			"type": mode, "count": count, "floor": floor, "floor_level": floor_level,
		}))
	var result: Array = []
	var accepted := 0
	for config in generated:
		if accepted >= count:
			break
		var type_id := str(config.get("enemy_type", ""))
		if MonsterInjector.is_authorable_enemy_type(type_id):
			accepted += 1
			var found := false
			for spec_value in result:
				var spec := spec_value as Dictionary
				if str(spec.get("type", "")) == type_id:
					spec["count"] = int(spec.get("count", 0)) + 1
					found = true
					break
			if not found:
				result.append({"type": type_id, "count": 1})
	return result


func _on_player_hp_changed(current: int, maximum: int) -> void:
	_queue_runtime_autosave("health_changed")
	hp_label.text = "%d / %d" % [current, maximum]
	hp_bar.max_value = maxi(1, maximum)
	hp_bar.value = clampi(current, 0, maximum)
	var hp_ratio := float(current) / float(maxi(1, maximum))
	var vignette_intensity := clampf((0.34 - hp_ratio) / 0.34, 0.0, 1.0) if current > 0 else 0.0
	var vignette_material := low_health_vignette.material as ShaderMaterial
	if vignette_material != null:
		vignette_material.set_shader_parameter("intensity", vignette_intensity)
	hp_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.28, 0.22) if hp_ratio <= 0.30 else Color(0.92, 0.95, 1.0),
	)
	# 2026-12-02：血条结构层同步进"告急"态（外框转红），与上面读数变红同一条 30% 阈值 ——
	# 两个视觉提示必须同一个判据，否则会出现"字红了框没红"这种自相矛盾的画面。
	if _player_hp_trim != null and is_instance_valid(_player_hp_trim):
		_player_hp_trim.set_critical(hp_ratio <= 0.30)
	var took_damage := _last_player_hp >= 0 and current < _last_player_hp
	var healed := _last_player_hp >= 0 and current > _last_player_hp
	var previous_hp := _last_player_hp
	_last_player_hp = current
	_sync_player_health_bar_delay(hp_ratio, took_damage)
	# 2026-11-10：受击震动（要求②）+ 回血补条（要求④）。
	# 两者都只用"这一帧的初/末血量"这一对数据，真实生命值在上面已经写进
	# `hp_bar.value` 了 —— 视觉层不参与伤害判定、格挡、暗角与存档。
	if took_damage:
		_start_player_status_shake()
	if healed and _player_heal_bar != null and is_instance_valid(_player_heal_bar):
		var previous_ratio := clampf(
			float(previous_hp) / float(maxi(1, maximum)), 0.0, 1.0
		)
		_player_heal_bar.play(previous_ratio, hp_ratio)
	# 自由撤离：玩家可以被打但不被中断。
	# 只要 HP 不归零就读条继续。
	if current <= 0:
		_start_defeat_transition()
		# 阵亡必须中断撤离读条。信标只认 _remaining <= 0，不看玩家死活，
		# 读条期间被打死本来就会被判「撤离成功」（塔楼双结算、独立副本吞掉死亡）。
		# 注意调用顺序：先作废信标，再写状态文案 —— abort 会同步触发
		# extraction_cancelled，写在前面会被中断文案顶掉。
		_death_recorded_generation = _run_generation
		_abort_extraction_on_death()
		status_label.text = "生命信号中断 · 正在确认防护体状态"


## 玩家主界面条的白色延迟层。语义与 Boss 屏条、小怪头顶条**逐条一致**：
## 只有「受伤」才留下白段；初始化/治疗/复活/读档立即对齐，否则开局或补血后会挂一段假白。
## 白段只在 `_player_delayed_ratio` 里活着，**永不写进 `player.current_hp`**，
## 不参与伤害判定、格挡结算与存档。
func _sync_player_health_bar_delay(hp_ratio: float, took_damage: bool) -> void:
	if _player_delayed_bar == null or hp_bar == null:
		return
	_player_delayed_bar.max_value = hp_bar.max_value
	if not _player_health_bar_initialized or not took_damage or hp_ratio >= _player_delayed_ratio:
		_player_delayed_ratio = hp_ratio
	_player_health_bar_initialized = true
	_player_delayed_bar.value = _player_delayed_ratio * _player_delayed_bar.max_value


func _tick_player_health_bar_delay(delta: float) -> void:
	if _player_delayed_bar == null or hp_bar == null:
		return
	var actual_ratio := hp_bar.value / maxf(1.0, hp_bar.max_value)
	# 白段只朝真实血量收，永不越过 —— 越过了就会在红条**左侧**露出一截白，
	# 看起来像掉血掉反。红条的 shadow 会自然糊在白段左缘，无需额外混合。
	if _player_delayed_ratio <= actual_ratio:
		return
	_player_delayed_ratio = move_toward(
		_player_delayed_ratio, actual_ratio, delta * HUD_HEALTH_BAR_DELAY_SPEED
	)
	_player_delayed_bar.value = _player_delayed_ratio * _player_delayed_bar.max_value


## 玩家主界面血条快照。白段是纯视觉层，无法从 `hp_bar.value` 反推，验收只能从这里读。
func get_player_vitals_bar_snapshot() -> Dictionary:
	return {
		"actual_ratio": (
			hp_bar.value / maxf(1.0, hp_bar.max_value) if hp_bar != null else 0.0
		),
		"delayed_ratio": _player_delayed_ratio,
		"delayed_layer_present": _player_delayed_bar != null,
		"delayed_layer_name": _player_delayed_bar.name if _player_delayed_bar != null else "",
		"delayed_speed": HUD_HEALTH_BAR_DELAY_SPEED,
		# —— 2026-11-10 新增三项视觉层读数 ——
		# 底纹槽 / 回血补条 / 受击震动都只活在视觉侧，同样无法从 `hp_bar.value` 反推。
		"track_present": _player_hp_track != null,
		"track_name": _player_hp_track.name if _player_hp_track != null else "",
		"track_scroll_px": (
			float(_player_hp_track.get_snapshot().get("scroll_px", 0.0))
			if _player_hp_track != null else 0.0
		),
		"heal_present": _player_heal_bar != null,
		"heal": _player_heal_bar.get_snapshot() if _player_heal_bar != null else {},
		"shake_active": _player_shake_active,
		"shake_elapsed": _player_shake_elapsed,
		"shake_offset": _player_shake_offset,
		"shake_decay": _player_shake_decay,
		"shake_duration": HUD_PLAYER_SHAKE_DURATION,
		"shake_amplitude_px": Vector2(
			HUD_PLAYER_SHAKE_AMPLITUDE_X_DESIGN, HUD_PLAYER_SHAKE_AMPLITUDE_Y_DESIGN
		) * HUD_UI_SCALE,
		"shake_min_interval": HUD_PLAYER_SHAKE_MIN_INTERVAL,
	}


## 翻滚冷却环快照（2026-11-10）。冷却计时的真源仍是 `Player3D.dash_cooldown_timer`，
## 这里只是把"环上此刻读到的东西"和"角色的真实计时"并排报出来，供验收比对。
func get_player_dash_gauge_snapshot() -> Dictionary:
	var timer := 0.0
	var duration := 0.0
	if player != null and is_instance_valid(player):
		timer = float(player.dash_cooldown_timer)
		duration = float(player.get_dash_cooldown_duration())
	return {
		"present": _hud_dash_ring != null,
		"name": _hud_dash_ring.name if _hud_dash_ring != null else "",
		"visible": _hud_dash_ring.visible if _hud_dash_ring != null else false,
		"cooldown_ratio": _hud_dash_ring.cooldown_ratio if _hud_dash_ring != null else 0.0,
		"ready": _hud_dash_ring.is_ready() if _hud_dash_ring != null else true,
		"ring": _hud_dash_ring.get_snapshot() if _hud_dash_ring != null else {},
		"player_timer": timer,
		"player_duration": duration,
		"design_diameter": HUD_DASH_RING_DIAMETER_DESIGN,
		"expected_size": Vector2(
			HUD_DASH_RING_DIAMETER_DESIGN, HUD_DASH_RING_DIAMETER_DESIGN
		) * HUD_UI_SCALE,
	}


## 玩家血条的运行时视觉反馈（2026-11-10）：底纹位移、回血补条、受击震动。
## 三者统一由场景主循环推进 —— 各自不开 `_process`，这样套件里 `set_process(false)`
## 冻住场景时它们也一起冻住，截图与断言不会随机器帧率漂。
func _tick_player_vitals_fx(delta: float) -> void:
	if _player_hp_track != null and is_instance_valid(_player_hp_track):
		_player_hp_track.tick(delta)
	if _player_heal_bar != null and is_instance_valid(_player_heal_bar):
		_player_heal_bar.tick(delta)
	if _hud_dash_ring != null and is_instance_valid(_hud_dash_ring):
		_hud_dash_ring.tick(delta)
	_tick_player_status_shake(delta)


## 受击震动。两个位移分量取不互为整数倍的频率 ⇒ 看不出规律的往复；
## 振幅随进度衰减；结束只归零震动分量，不改变模态位移。
func _tick_player_status_shake(delta: float) -> void:
	if not is_instance_valid(_player_status_block) or not _player_shake_active:
		return
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		_end_player_status_shake()
		return
	_player_shake_elapsed = minf(
		HUD_PLAYER_SHAKE_DURATION, _player_shake_elapsed + maxf(0.0, delta)
	)
	var progress := clampf(_player_shake_elapsed / HUD_PLAYER_SHAKE_DURATION, 0.0, 1.0)
	var decay := pow(1.0 - progress, 1.6)
	_player_shake_decay = decay
	var phase := _player_shake_elapsed * TAU * HUD_PLAYER_SHAKE_FREQUENCY
	var amplitude := Vector2(
		HUD_PLAYER_SHAKE_AMPLITUDE_X_DESIGN, HUD_PLAYER_SHAKE_AMPLITUDE_Y_DESIGN
	) * HUD_UI_SCALE
	_player_shake_offset = Vector2(
		sin(phase) * amplitude.x, sin(phase * 1.37 + 1.7) * amplitude.y
	) * decay
	_apply_hud_corner(_player_status_block)
	# 冲击放大：只放大、不回弹（棱镜规范 §6 禁止 TRANS_BACK / 弹性）。
	var punch := 1.0 + (HUD_PLAYER_SHAKE_PUNCH_SCALE - 1.0) * pow(1.0 - progress, 3.0)
	_player_status_block.pivot_offset = _player_status_block.size * 0.5
	_player_status_block.scale = Vector2(punch, punch)
	# 受击染色：位移在暗实景上不够显眼时，颜色是第二层信息（血条与数字一起偏暖红）。
	# 与位移同一条包络，不额外增加时长，也不引入新的图形元素。
	_player_status_block.modulate = Color.WHITE.lerp(
		HUD_PLAYER_SHAKE_TINT, HUD_PLAYER_SHAKE_TINT_STRENGTH * decay
	)
	if progress >= 1.0:
		_end_player_status_shake()


func _start_player_status_shake() -> void:
	if _player_status_block == null or not is_instance_valid(_player_status_block):
		return
	# 持续伤害（电击 / 灼烧）会高频改血；两次震动之间留一个最小间隔，
	# 否则表现是"整场都在抖"，反而看不出哪一下是真挨打。
	if _player_shake_active and _player_shake_elapsed < HUD_PLAYER_SHAKE_MIN_INTERVAL:
		return
	# 无障碍降级：不做位移，只做一次亮度脉冲（信息不减，运动量减）。
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		_flash_player_status_block()
		return
	_player_shake_active = true
	_player_shake_elapsed = 0.0
	_player_shake_offset = Vector2.ZERO
	_player_shake_decay = 1.0


func _end_player_status_shake() -> void:
	_player_shake_active = false
	_player_shake_elapsed = 0.0
	_player_shake_offset = Vector2.ZERO
	_player_shake_decay = 0.0
	if _player_status_block != null and is_instance_valid(_player_status_block):
		_apply_hud_corner(_player_status_block)
		_player_status_block.scale = Vector2.ONE
		_player_status_block.modulate = Color.WHITE


## `reduce_motion` 降级路径：不抖，只把状态块整体提亮一下再回落。
## 只碰 `modulate`，不碰 `position`/`scale` —— 与震动 tick 不可能互相覆盖。
func _flash_player_status_block() -> void:
	var block := _player_status_block
	if block == null or not is_instance_valid(block):
		return
	block.modulate = Color(1.45, 1.20, 1.16, 1.0)
	var tween := create_tween()
	tween.tween_property(block, "modulate", Color.WHITE, 0.16)


## 翻滚冷却环写入。`Player3D` 每物理帧推一次比例（1 = 刚翻滚，0 = 就绪）。
func _on_player_dash_cooldown_changed(cooldown_ratio: float) -> void:
	if _hud_dash_ring == null or not is_instance_valid(_hud_dash_ring):
		return
	_hud_dash_ring.set_cooldown_ratio(cooldown_ratio)


func _on_player_debug_scale_changed(snapshot: Dictionary) -> void:
	status_label.text = "角色调试尺寸：%d%% · 每档按基础尺寸增减10%%" % int(
		snapshot.get("scale_percent", 100)
	)


func _on_ammo_changed(current: int, maximum: int) -> void:
	_queue_runtime_autosave("ammo_changed")
	var snapshot := player.get_weapon_presentation_snapshot() if player != null else {}
	var weapon_snapshot := player.get_weapon_snapshot() if player != null else {}
	var active_slot := player.get_active_weapon_slot() if player != null and player.has_method("get_active_weapon_slot") else 0
	var weapon_item := player.get_equipped_weapon_item() if player != null else {}
	_hud_presenter.present_weapon(
		snapshot, weapon_snapshot, active_slot, current, maximum, weapon_item
	)


func _on_hud_weapon_instance_changed(_snapshot: Dictionary) -> void:
	_refresh_hud_weapon_model(true)
	var weapon_snapshot := player.get_weapon_snapshot() if player != null else {}
	_on_ammo_changed(
		int(weapon_snapshot.get("current_ammo", 0)),
		int(weapon_snapshot.get("magazine_size", 0)),
	)


func _refresh_hud_weapon_model(force := false) -> void:
	if player == null:
		return
	var item := player.get_equipped_weapon_item()
	var weapon_snapshot := player.get_weapon_snapshot()
	_hud_presenter.present_weapon(
		player.get_weapon_presentation_snapshot(),
		weapon_snapshot,
		player.get_active_weapon_slot(),
		int(weapon_snapshot.get("current_ammo", 0)),
		int(weapon_snapshot.get("magazine_size", 0)),
		item,
		force
	)


## 备弹变化（2026-12-03 起备弹跟枪走）⇒ 立即重推武器栏。
## 只重推投影、不碰模型图标（`force=false`，避免每次换弹重建 3D 图标）。
func _on_weapon_reserve_ammo_changed(_current: int, _maximum: int) -> void:
	_refresh_hud_weapon_model()


func _apply_weapon_hud_command(command: Dictionary) -> void:
	if ammo_label != null:
		var ammo_text := str(command.get("ammo_text", "0 / 0"))
		if ammo_text.begins_with("近战"):
			# 近战武器没有弹药口径，沿用 Presenter 的「近战 · 三段」。
			ammo_label.text = ammo_text
		else:
			# 2026-09-28 主人要求：不再显示弹匣容量（原「子弹 / 总弹药 · N备弹」），
			# 只留「当前子弹数 · N备弹」。当前值走结构化字段 ammo_current，不解析字符串。
			# 2026-11-09：无限**备弹**武器（豌豆手枪）当前弹数照常显示真实值（弹匣仍会打空），
			# 只在备弹段显示 `∞` —— 语义是「换弹不用愁」，不是「弹匣用不完」。
			var ammo_display := "%d" % int(command.get("ammo_current", 0))
			ammo_display += (
				" · ∞备弹"
				if bool(command.get("ammo_reserve_infinite", false))
				else " · %d备弹" % int(command.get("ammo_reserve", 0))
			)
			ammo_label.text = ammo_display
	if _hud_weapon_meta_label != null:
		# 面板上已不显示（visible=false），但仍按只读投影契约逐字接收文本。
		_hud_weapon_meta_label.text = str(command.get("weapon_meta_text", "当前武器 · 未装备"))
		if _reference_hud_root != null:
			var keycap_lbl := _reference_hud_root.find_child("KeycapLabel", true, false) as Label
			if keycap_lbl != null:
				var meta_str := _hud_weapon_meta_label.text
				keycap_lbl.text = "2" if meta_str.begins_with("[2]") else "1"

	if _hud_weapon_fate_label != null:
		# 只留命运卡槽占用「已用/容量」，去掉「实例 #… · 命运 … · K 详情」整行。
		_hud_weapon_fate_label.text = "%d/%d" % [
			int(command.get("fate_slot_used", 0)),
			int(command.get("fate_slot_capacity", 0)),
		]
	if _hud_weapon_model_icon == null:
		return
	match str(command.get("model_action", "keep")):
		"clear":
			_hud_weapon_model_icon.clear_model()
		"replace":
			_hud_weapon_model_icon.configure(command.get("weapon_item", {}) as Dictionary)


func get_hud_weapon_model_snapshot() -> Dictionary:
	return _hud_weapon_model_icon.get_snapshot() if _hud_weapon_model_icon != null else {}


## 旧背包备弹口径已退役（2026-12-03）。保留只读查询是为了让门禁能断言「背包里没有备弹」，
## 恒返回 0，不代表还能从背包取弹。
func _get_reserve_ammo_count() -> int:
	return 0


## 回 99F 主基地补给（2026-12-03）：主/副枪 + 背包/快捷栏里的枪，备弹全部补满。
## **只补备弹，不补弹匣** —— 弹匣仍按换弹动作装填，避免「回基地顺手白送一匣」。
## 局内任何时刻都不调用；这是唯一的备弹补充入口。
func refill_all_weapon_reserves_at_base() -> int:
	var refilled := 0
	if player != null:
		refilled += int(player.refill_weapon_reserves())
	for bag in [_inventory, _quick_inventory]:
		if bag == null:
			continue
		for entry in bag.get_occupied_slots():
			var item := entry.get("item", {}) as Dictionary
			if str(item.get("type", "")) != "weapon":
				continue
			var updated := WeaponInstance.refill_item_reserve(item)
			if bag.replace_item_in_slot(int(entry.get("slot", -1)), updated):
				refilled += 1
	if refilled > 0:
		_queue_runtime_autosave("base_ammo_refill")
	return refilled


func _on_player_state_changed(state_id: String, _context: Dictionary) -> void:
	if state_id == "dead":
		_settle_player_killer_elite()
		status_label.text = "行动失败 · 防护体失去响应"


func _settle_player_killer_elite() -> void:
	if _player_killer_elite_settled or player == null or not player.has_method("get_last_damage_source_snapshot"):
		return
	var source := player.call("get_last_damage_source_snapshot") as Dictionary
	var elite_id := str(source.get("elite_id", ""))
	var encounter_id := str(source.get("encounter_instance_id", ""))
	if elite_id.is_empty() or encounter_id.is_empty():
		return
	var settlement_context := {
		"floor_number": int(source.get("floor_number", 0)),
		"room_id": str(source.get("room_id", _current_room_id)),
		"killed_player": true,
		"weapon_snapshot": player.get_weapon_snapshot(),
	}
	for value in _enemy_nodes_by_room.get(str(source.get("room_id", _current_room_id)), []):
		if not is_instance_valid(value) or not value is Enemy3D:
			continue
		var actor := value as Enemy3D
		if actor.elite_id == elite_id and actor.elite_encounter_instance_id == encounter_id and _roaming_elite.owns(actor.enemy_data):
			_player_killer_elite_settled = commit_roaming_elite_escape(actor, settlement_context)
			if _player_killer_elite_settled:
				actor.complete_elite_escape_after_external_settlement(settlement_context)
			return
	_player_killer_elite_settled = EliteRosterService != null and EliteRosterService.settle(
		elite_id,
		encounter_id,
		"escaped",
		settlement_context
	)
	if not _player_killer_elite_settled:
		return
	for value in _enemy_nodes_by_room.get(str(source.get("room_id", _current_room_id)), []):
		if not is_instance_valid(value) or not value is Enemy3D:
			continue
		var enemy := value as Enemy3D
		if enemy.elite_id == elite_id and enemy.elite_encounter_instance_id == encounter_id:
			enemy.complete_elite_escape_after_external_settlement(settlement_context)
			break


func _on_player_death_animation_finished() -> void:
	if _completed or _death_animation_ready:
		return
	# 这次阵亡发生在一个已经被终局结算覆盖的旧代行动里：成功撤离提交后有 0.8s
	# 返航窗口，此时玩家输入被锁、站着挨打，而死亡动画要 1.35s —— 复位成新一轮
	# 之后动画才结束。再弹死亡框就会让同一次行动既记撤离成功、又记阵亡结算。
	# -1 表示本次行动没登记过死亡，保持既有行为放行。
	if _death_recorded_generation >= 0 and _death_recorded_generation != _run_generation:
		push_warning(
			"[Dungeon3D] 阵亡已被终局结算覆盖，跳过死亡结算：死亡代际 %d / 当前行动代际 %d"
			% [_death_recorded_generation, _run_generation]
		)
		return
	_death_animation_ready = true
	_show_death_confirmation_dialog()


func _start_defeat_transition() -> void:
	if _completed or is_instance_valid(_defeat_transition):
		return
	_death_filter_ready = false
	_defeat_transition = preload("res://src/postfx/DefeatTransition.gd").new()
	_defeat_transition.name = "DefeatTransition"
	_defeat_transition.connect("finished", _on_defeat_transition_finished.bind(_run_generation), CONNECT_ONE_SHOT)
	add_child(_defeat_transition)


func _on_defeat_transition_finished(generation: int) -> void:
	if _completed or generation != _run_generation or player == null or player.current_hp > 0:
		return
	_death_filter_ready = true
	_show_death_confirmation_dialog()


## 清除上一轮行动遗留的死亡状态。终局复位（塔楼成功返航）后必须调用，
## 否则新一轮再阵亡时 `_death_animation_ready` 仍是 true，死亡框不会再弹。
func _reset_death_settlement_state() -> void:
	_death_animation_ready = false
	_death_filter_ready = false
	if is_instance_valid(_defeat_transition):
		_defeat_transition.hide()
		_defeat_transition.queue_free()
	_defeat_transition = null
	if _death_dialog != null and is_instance_valid(_death_dialog):
		_death_dialog.queue_free()
	_death_dialog = null


func _show_death_confirmation_dialog() -> void:
	if _completed or not _death_animation_ready or not _death_filter_ready:
		return
	if _death_dialog != null and is_instance_valid(_death_dialog):
		return
	# 「棱镜线框」死亡结算确认：冷蓝压暗 + 四角括号模态卡 + 黑徽章标题（含下折角）
	# + 内嵌规则说明白线框 + 单枚实心近白高对比按钮（死亡本身已发生，按钮是"继续"而非"销毁"）。
	var spec := UIStyleFactory.make_prism_confirm_modal(
		"行动人员已倒下",
		"MIA / DOWNED",
		"未保险物资将按死亡规则结算，保险柜内物资予以保留。\n确认后立即返回 %s。" % _death_return_location_text(),
		[
			UIStyleFactory.prism_button_spec(
				"ConfirmButton", _death_return_button_text(), "primary", 380.0, 56.0
			)
		],
		UIPalette.PRISM_DANGER,
		Vector2(760, 382),
		0.70
	)
	var overlay := spec["overlay"] as Control
	overlay.name = "DeathConfirmationDialog"
	overlay.z_index = 950
	var panel := spec["panel"] as Control
	$HUD.add_child(overlay)
	var confirm := (spec["buttons"] as Array)[0] as Button
	confirm.pressed.connect(_confirm_death_return)
	_death_dialog = overlay
	UIFX.pop_in_modal(panel)
	confirm.grab_focus()
	_sync_player_input_lock()



func _death_return_location_text() -> String:
	return "99F 基地中点"


func _death_return_button_text() -> String:
	return "确认结算并返回基地"


func _confirm_death_return() -> void:
	if _completed or not _death_animation_ready or not _death_filter_ready:
		return
	if _death_dialog != null and is_instance_valid(_death_dialog):
		_death_dialog.queue_free()
	_death_dialog = null
	_finish_run(false)


func _finish_run(success: bool) -> void:
	if _completed:
		return
	_completed = true
	# 本局离场前结束所有正在播放的 VFX，避免全局 VfxPool 中的实例跨场景带入基地；
	# inactive 预热池由 clear_active() 保留，供后续场景继续复用。
	if VfxPool != null and VfxPool.has_method("clear_active"):
		VfxPool.clear_active()
	if _encounter_event_director != null:
		_encounter_event_director.cancel_all("run_finished")
	for room_id in _wave_schedule.pending_ids():
		_cancel_room_wave_intermission(str(room_id))
	var inventory_before := _inventory.get_slots_snapshot()
	var insurance_before := _insurance.get_slots_snapshot()
	var quick_before := _quick_inventory.get_slots_snapshot()
	_close_inventory_for_modal()
	_sync_player_input_lock()
	extraction_panel.visible = false
	_run_loot = _collect_extracted_items(success)
	var settlement: Dictionary = {}
	# 战败救援：**必须在 `process_death_settlement` 之前抽**（它会把未保险物资按比例清掉）。
	# 只有远征关卡会抽出内容；塔楼死亡返回空表，请求里也就不带这个键。
	var rescue_items: Array = []
	if not success:
		rescue_items = _plan_rescue_items(inventory_before)
	if success:
		_death_settlement.process_extraction_settlement(_inventory, _insurance, _quick_inventory)
	else:
		settlement = _death_settlement.process_death_settlement(_inventory, _insurance)
		var quick_settlement := _death_settlement.process_death_settlement(_quick_inventory, null)
		(settlement.get("dropped", []) as Array).append_array(
			quick_settlement.get("dropped", []) as Array
		)
		settlement["total_lost"] = int(settlement.get("total_lost", 0)) + int(
			quick_settlement.get("total_lost", 0)
		)
		_run_loot = _collect_extracted_items(false)
	if not test_mode:
		var transaction_id := _get_run_settlement_transaction_id(success)
		var return_checkpoint := _build_settlement_return_checkpoint()
		var extracted := _run_loot.duplicate(true) if success else []
		if success:
			var equipped_ids: Array[String] = []
			for item: Dictionary in return_checkpoint["equipped_weapon_items"]:
				if not item.is_empty():
					equipped_ids.append(str(item.get("weapon_instance_id", "")))
			extracted = extracted.filter(func(item: Dictionary) -> bool:
				return str(item.get("weapon_instance_id", "")) not in equipped_ids)
		var settlement_request := {
			"transaction_id": transaction_id,
			"success": success,
			"kills": _kills,
			"extraction_points": _run_value if success else 0,
			"extraction_loot": extracted,
			"insurance_saved": settlement.get("insurance_saved", []) if not success else [],
			"return_checkpoint": return_checkpoint,
		}
		# 塔楼死亡不带这个键：`commit_run_settlement` 只有在键存在时才替换救援暂存，
		# 这样一次还没开箱的远征救援不会被塔楼死亡顺手清空。
		if not success and has_method("is_expedition") and bool(call("is_expedition")):
			settlement_request["rescue_items"] = rescue_items
		var commit := _commit_settlement_with_progression(settlement_request, "extraction" if success else "death")
		if _absorb_duplicate_settlement(commit):
			# 本次行动已经结算过：内存里刚做的那套改动必须整体撤销，
			# 否则玩家会看到「行动失败」而档案其实是上一套结果。
			_inventory.restore_slots_snapshot(inventory_before)
			_insurance.restore_slots_snapshot(insurance_before)
			_quick_inventory.restore_slots_snapshot(quick_before)
			return
		if not bool(commit.get("success", false)):
			_inventory.restore_slots_snapshot(inventory_before)
			_insurance.restore_slots_snapshot(insurance_before)
			_quick_inventory.restore_slots_snapshot(quick_before)
			_completed = false
			status_label.text = "行动结算保存失败 · 请重试"
			push_error("[Dungeon3D] Run settlement failed: %s" % commit)
			if not success:
				_show_death_confirmation_dialog()
			return
		if not success:
			_insurance.clear_all()
		# 结算后的场景卸载不再回写旧运行态；保险/战利品已经进入长期事务。
		BaseManager.unregister_runtime_checkpoint_provider(self, false)
		_runtime_persistence_active = false
	# 惩罚先判，入账后判：死亡当场作废身上的局内金币（`RUN-BANK` 的入账是无条件的，
	# 少了这一发，死亡会被当成成功归航）。先存下本局收集额再清，
	# summary 报的仍是"这一局捡了多少"，不是"最后保住了多少"。
	var collected_value := _run_value
	if not success:
		_forfeit_run_coins("death")
	var summary := {
		"success": success, "kills": _kills, "value": collected_value,
		"loot": _run_loot.duplicate(true), "seed": run_seed,
		"theme_id": gameplay_theme.theme_id, "settlement": settlement,
		"inventory_capacity": _inventory.get_capacity(), "insurance_capacity": _insurance.get_max_slots(),
		"character_xp": _settled_character_xp,
	}
	# 终局已提交：返航窗口内玩家输入被锁、站着挨打，残留拦截怪能把他拖死，
	# 从而在已写盘的结果之上再叠一次死亡结算（或作废后以 hp=0 卡住）。
	if success:
		_hold_player_after_settlement()
	if success:
		status_label.text = "撤离成功 · %d 击杀 · %d件物资" % [_kills, _run_loot.size()]
	else:
		status_label.text = "行动失败 · 按原规则结算未保险物资"
	status_label.text += _character_settlement_suffix()
	run_completed.emit(success, summary)
	if not test_mode:
		await get_tree().create_timer(0.18 if not success else 1.6).timeout
		var entry_request_id: int = _request_return_entry_context(success)
		await _return_to_scene_after_settlement(entry_request_id)


## 结算完成后的统一返航入口。子类可覆写读取页过场，但不能改变上层结算顺序。
func _return_to_scene_after_settlement(entry_request_id: int) -> void:
	var change_error: Error = get_tree().change_scene_to_file(return_scene_path)
	if change_error != OK:
		if entry_request_id > 0:
			GameEntryFlow.cancel_request(entry_request_id)
		push_error("行动结算后的场景返回失败：%s" % error_string(change_error))


func _get_run_settlement_transaction_id(_success: bool) -> String:
	if not _character_run_id.is_empty():
		return CHARACTER_PROFILE.settlement_id(_character_run_id)
	# 一次行动共用一个结算事务 ID —— 成功与死亡必须撞同一个 ID，幂等才成立。
	# 原先按 run_success / run_death 生成两个 ID，`commit_run_settlement` 的
	# completed_transaction_ids 去重就形同虚设，同一次行动能被真写盘两次。
	# success 参数保留仅为兼容既有调用点，不参与 ID 生成。
	if _pending_run_settlement_transaction_id.is_empty():
		_pending_run_settlement_transaction_id = BaseShopService.generate_transaction_id(
			"run_settlement"
		)
	return _pending_run_settlement_transaction_id


## 幂等拦截：同一次行动的结算已经写盘过。数据以第一次为准，必须停手 ——
## 再 emit 一次 run_completed 会给出与档案相矛盾的第二套结算画面。
func _absorb_duplicate_settlement(commit: Dictionary) -> bool:
	if not bool(commit.get("duplicate", false)):
		return false
	push_error("[Dungeon3D] 行动结算已提交过，忽略重复请求：%s" % commit)
	return true


## 结算已提交后保护玩家。返航/返回场景的窗口里（塔楼 0.8s、远征 0.8s）玩家输入
## 已被锁定、无法走位，残留拦截怪足以把他打死；一旦打死就会在已写盘的结算之上
## 再叠一次死亡，或者被防御性作废后以 hp=0 卡在原地。
func _hold_player_after_settlement() -> void:
	if player != null and is_instance_valid(player):
		player.hold_post_settlement_invulnerability()


func _build_settlement_return_checkpoint(include_insurance := false) -> Dictionary:
	var weapon_items: Array[Dictionary] = []
	for slot_index in range(2):
		var item := player.get_equipped_weapon_item_for_slot(slot_index)
		weapon_items.append(item if _is_retained_firearm(item) else {})
	var snapshot := {
		EQUIPPED_FIREARM_CARRY_KEY: true,
		"scope": "base",
		"runtime_map_id": "",
		"current_room_id": "facility" if _room_by_id.has("facility") or not get_runtime_map_id().is_empty() else "start",
		"current_floor_index": 1,
		"equipped_weapon_items": weapon_items,
		"active_weapon_slot": player.get_active_weapon_slot(),
		"weapon_holstered": player.weapon_holstered,
	}
	if include_insurance:
		snapshot["insurance_slots"] = _insurance.get_slots_snapshot()
		snapshot["insurance_capacity"] = _insurance.get_max_slots()
	return RUN_PERSISTENCE_SERVICE.finalize_runtime_snapshot(snapshot)


func _is_retained_firearm(item: Dictionary) -> bool:
	if str(item.get("type", "")) != "weapon":
		return false
	var definition := ItemRegistry.get_instance().get_item(str(item.get("weapon_content_id", item.get("id", ""))))
	return str(definition.get("subtype", item.get("subtype", ""))) == "gun_body"


# —— 战败归航救援暂存（BASE-RESCUE，2026-11-08 业主设计）——
#
# 业主口径：「这个宝箱打开后会掉落随机 1-2 个你在上个战局内的物品
# （包括装备和包裹的，不包含保险箱里的），然后 1-2 个随机的补给物品」。
#
# 为什么在**结算这一刻**抽、随同一个存档事务落盘：
#   - 结算之后场景就卸载了，那一局的背包/装备只剩这一刻读得到；
#   - 抽完再单独存一次，会让「战绩已落盘、救援物没落盘」变成一个真实存在的中间态，
#     玩家退出重进就白丢一次（等于替他把损失翻倍）。
#
# 口径：只作用于**远征关卡**死亡（塔楼死亡不演救援箱），见 `is_expedition()`。

## 最多捞回几件本局物品 / 几件补给。
const RESCUE_MAX_RUN_ITEMS := 2
const RESCUE_MAX_SUPPLIES := 2
## 补给候选 → 每件的数量。四个 ID 都是正式物品（手雷走 `SpecialItemCatalog`，
## 其余走 `ItemRegistry`），不做新的内容定义。
const RESCUE_SUPPLY_COUNTS := {
	"item_health_potion": 1,
	"item_battery_s": 1,
	"special_grenade": 1,
}
## 救援抽签的独立随机流。与主 RNG 分家：救援抽到哪几件，不该因为本局多开了
## 两只宝箱而变。`run_seed` 决定它是可复现的（同种子同结果）。
const RESCUE_RNG_SALT := 0x5F3A91


## 组出这一局的救援物资清单（`RewardSink` 的 grant 形状）。
##
## `inventory_snapshot` 必须是**死亡结算之前**的背包快照（`get_slots_snapshot()`）——
## 结算会把未保险物资按比例清掉，之后再读只会剩下一半。
func _plan_rescue_items(inventory_snapshot: Array) -> Array:
	var grants: Array = []
	if not (has_method("is_expedition") and bool(call("is_expedition"))):
		return grants
	var insured := _insured_item_keys()
	var candidates: Array = []
	var seen := {}
	# 主副枪已直接返还。预先登记实例身份，背包中的陈旧副本也不能进救援箱。
	for slot_index in range(2):
		var weapon := player.get_equipped_weapon_item_for_slot(slot_index)
		var identity := _rescue_item_identity(weapon)
		if weapon.is_empty() or _is_insured_item(weapon, insured) or seen.has(identity):
			continue
		if not identity.is_empty():
			seen[identity] = true
		if not _is_retained_firearm(weapon):
			candidates.append({"item": weapon, "count": 1})
	for slot_value in inventory_snapshot:
		if not slot_value is Dictionary:
			continue
		var slot := slot_value as Dictionary
		var item := (slot.get("item", {}) as Dictionary).duplicate(true)
		if item.is_empty() or _is_insured_item(item, insured):
			continue
		var identity := _rescue_item_identity(item)
		if not identity.is_empty():
			if seen.has(identity):
				continue
			seen[identity] = true
		candidates.append({"item": item, "count": maxi(1, int(slot.get("count", 1)))})
	if player != null and is_instance_valid(player):
		if player.has_method("get_equipped_backpack_item"):
			var backpack: Dictionary = player.call("get_equipped_backpack_item") as Dictionary
			if not backpack.is_empty() and not _is_insured_item(backpack, insured):
				var backpack_identity := _rescue_item_identity(backpack)
				if backpack_identity.is_empty() or not seen.has(backpack_identity):
					if not backpack_identity.is_empty():
						seen[backpack_identity] = true
					candidates.append({"item": backpack, "count": 1})

	var rng := RandomNumberGenerator.new()
	rng.seed = int(run_seed) ^ RESCUE_RNG_SALT
	# 洗牌用 Fisher-Yates：抽「随机 1–2 件」而不重复同一件。
	for index in range(candidates.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var held: Variant = candidates[index]
		candidates[index] = candidates[swap_index]
		candidates[swap_index] = held
	if not candidates.is_empty():
		var run_pick := mini(candidates.size(), rng.randi_range(1, RESCUE_MAX_RUN_ITEMS))
		for index in range(run_pick):
			var picked := candidates[index] as Dictionary
			grants.append(_make_rescue_grant(
				picked.get("item", {}) as Dictionary, int(picked.get("count", 1)), "run"
			))
	var supply_pick := rng.randi_range(1, RESCUE_MAX_SUPPLIES)
	var supply_ids: Array = RESCUE_SUPPLY_COUNTS.keys()
	for _index in range(supply_pick):
		var supply_id := str(supply_ids[rng.randi_range(0, supply_ids.size() - 1)])
		var supply_item := _resolve_rescue_supply_item(supply_id)
		if supply_item.is_empty():
			continue
		grants.append(_make_rescue_grant(
			supply_item, int(RESCUE_SUPPLY_COUNTS.get(supply_id, 1)), "supply"
		))
	return grants


func _make_rescue_grant(item: Dictionary, count: int, source: String) -> Dictionary:
	var payload := item.duplicate(true)
	var stack := maxi(1, count)
	payload["count"] = stack
	return {
		"kind": "item",
		"item_id": str(payload.get("id", "")),
		"item": payload,
		"count": stack,
		"rescue_source": source,
	}


func _resolve_rescue_supply_item(item_id: String) -> Dictionary:
	var special := SpecialItemCatalog.get_item(item_id)
	if not special.is_empty():
		return special
	return ItemRegistry.get_instance().get_item(item_id)


## 保险格里的物品：按**实例**识别（`item_instance_id` / `weapon_instance_id`）。
##
## 不按物品 ID 识别：只按 `id` 判会把「保险了一把 pistol」变成「所有 pistol 都不算救援物」，
## 而业主的口径是"保险箱里的那些"不安全，不是"这一种枪"不安全。
func _insured_item_keys() -> Dictionary:
	var keys := {}
	if _insurance == null:
		return keys
	for entry_value in _insurance.get_all_insured_items():
		if not entry_value is Dictionary:
			continue
		var item := ((entry_value as Dictionary).get("item", {}) as Dictionary)
		for field in ["item_instance_id", "weapon_instance_id"]:
			var key := str(item.get(field, ""))
			if not key.is_empty():
				keys[key] = true
	return keys


func _is_insured_item(item: Dictionary, insured: Dictionary) -> bool:
	if insured.is_empty():
		return false
	for field in ["item_instance_id", "weapon_instance_id"]:
		var key := str(item.get(field, ""))
		if not key.is_empty() and insured.has(key):
			return true
	return false


func _rescue_item_identity(item: Dictionary) -> String:
	for field in ["item_instance_id", "weapon_instance_id"]:
		var key := str(item.get(field, ""))
		if not key.is_empty():
			return key
	return ""


## 救援箱落地后要交给箱子的一批 grants：把暂存条目（存档格式）翻回 `RewardSink`
## 认识的样子（`item_id` 必须与 `item.id` 同值，见 `BaseManager.commit_run_settlement`）。
static func build_rescue_chest_grants(cache: Array) -> Array:
	var grants: Array = []
	for value in cache:
		if not value is Dictionary:
			continue
		var entry := value as Dictionary
		var item := (entry.get("item", {}) as Dictionary).duplicate(true)
		if item.is_empty():
			continue
		var stack := maxi(1, int(entry.get("count", item.get("count", 1))))
		item["count"] = stack
		grants.append({
			"kind": "item",
			"item_id": str(item.get("id", "")),
			"item": item,
			"count": stack,
			"sink": "ground",
		})
	return grants


func _request_return_entry_context(success: bool) -> int:
	# 独立副本虽然返回正式 BaseWorld3D，但仍必须登记99F基地出生契约；
	# 否则入口场景无法区分“撤退回基地”和普通冷启动，可能落入未包装的兼容空间。
	var is_base_return := return_scene_path == GameDesignConfig.MAIN_SCENE or return_scene_path == GameDesignConfig.BASE_SCENE_3D
	if not is_base_return:
		return -1
	var reason := (
		GameEntryFlow.REASON_SUCCESSFUL_RETURN_99F
		if success
		else GameEntryFlow.REASON_DEATH_RETURN_99F
	)
	return GameEntryFlow.request_gameplay_entry(reason, GameEntryFlow.SPAWN_BASE_99F)


func _collect_extracted_items(include_equipped_weapon := false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if include_equipped_weapon and player != null:
		if player.has_method("get_equipped_backpack_item"):
			var equipped_backpack := player.call("get_equipped_backpack_item") as Dictionary
			if not equipped_backpack.is_empty():
				equipped_backpack["count"] = 1
				result.append(equipped_backpack)
		if player.has_method("get_equipped_weapon_item_for_slot"):
			for weapon_slot_index in range(2):
				var equipped := player.call("get_equipped_weapon_item_for_slot", weapon_slot_index) as Dictionary
				if not equipped.is_empty():
					equipped["count"] = 1
					result.append(equipped)
		elif player.has_method("get_equipped_weapon_item"):
			var equipped := player.call("get_equipped_weapon_item") as Dictionary
			if not equipped.is_empty():
				equipped["count"] = 1
				result.append(equipped)
	for slot in _inventory.get_occupied_slots():
		var item := (slot.get("item", {}) as Dictionary).duplicate(true)
		if item.is_empty():
			continue
		item["count"] = int(slot.get("count", 1))
		result.append(item)
	for slot in _quick_inventory.get_occupied_slots():
		var quick_item := (slot.get("item", {}) as Dictionary).duplicate(true)
		if quick_item.is_empty():
			continue
		quick_item["count"] = int(slot.get("count", 1))
		result.append(quick_item)
	for slot in _insurance.get_occupied_slots():
		var insured := (slot.get("item", {}) as Dictionary).duplicate(true)
		if insured.is_empty():
			continue
		insured["count"] = int(slot.get("count", 1))
		result.append(insured)
	return result


func _refresh_loot_label() -> void:
	if loot_label == null or _inventory == null:
		return
	_refresh_currency_readout()
	_refresh_quick_item_hud()


func _refresh_currency_readout() -> void:
	if loot_label == null or _inventory == null:
		return
	loot_label.text = "金币 %d" % _run_value
	# 主人 2026-10-15：消费金币时的数字变化动画，获得金币时也要播。
	# 数值增加（捡币/赏金/退款）→ 播脉冲；减少（消费）→ 脉冲由
	# `_play_fate_balance_spend_feedback` 在购买事务里显式播，这里不重复。
	if _loot_readout_last_value >= 0 and _run_value > _loot_readout_last_value:
		_pulse_coin_readout()
	_loot_readout_last_value = _run_value


func _room_status(type_id: String) -> String:
	return {
		"START": "废土入口已建立定位", "SCAVENGE": "搜索区：检查带提示的容器",
		"STORAGE": "大型库存区：注意占地与退路", "MERCHANT": "安全补给终端",
		"UPGRADE": "武器改造终端", "EVENT": "检测到可交互异常信号",
		"BASEMENT": "地下层：精英守卫与高价值搜索物资",
		"STAIRS_DOWN": "下行楼梯：通往地下层", "STAIRS_UP": "上行楼梯：通往二层",
		"ELEVATOR": "废土电梯：连接垂直探索层",
		"EXTRACTION": "撤离区：信标仍受 Boss 干扰",
	}.get(type_id, "区域暂时安全")


func get_generation_snapshot() -> Dictionary:
	var branch_types: Array[String] = []
	var size_counts := {"small": 0, "medium": 0, "large": 0, "arena": 0}
	var record_summary: Array[Dictionary] = []
	for record in _records:
		if not bool(record["main"]):
			branch_types.append(str(record["type"]))
		size_counts[record["size"]] = int(size_counts.get(record["size"], 0)) + 1
		record_summary.append({
			"id": record["id"], "type": record["type"], "size": record["size"],
			"position": record["position"], "main": record["main"], "parent": record["parent"],
			"index": record["index"], "vertical_level": record.get("vertical_level", 0),
			"custom_dimensions": record.get("custom_dimensions", Vector2.ZERO),
			"tower_role": record.get("tower_role", ""),
			"doors": (record.get("doors", []) as Array).duplicate(),
			"door_targets": (
				record.get("door_targets", {}) as Dictionary
			).duplicate(),
		})
	return {
		"theme_id": gameplay_theme.theme_id, "visual_theme_id": visual_theme.theme_id, "seed": run_seed,
		"room_count": _records.size(), "branch_count": branch_types.size(), "branch_types": branch_types,
		"required_branch_types": gameplay_theme.required_branch_types.duplicate(), "size_counts": size_counts,
		"records": record_summary, "has_extraction": _extraction != null, "is_3d": true,
		"room_dimensions": DungeonRoom3D.ROOM_DIMENSIONS.duplicate(true),
		"locked_edge_count": _open_edges.size(), "initial_room_keys": 0,
		"inventory_capacity": _inventory.get_capacity() if _inventory != null else BASE_INVENTORY_CAPACITY,
		"inventory_base_capacity": BASE_INVENTORY_CAPACITY,
		"equipped_backpack": get_backpack_equipment_snapshot(),
		"insurance_capacity": 2,
		"streaming_policy": "current_plus_open_neighbors",
		"minimap": minimap.get_snapshot() if minimap != null else {},
	}


func force_enter_room_for_test(room_id: String) -> void:
	var room := _room_by_id.get(room_id) as DungeonRoom3D
	if room != null:
		_on_room_entered(room)


func force_open_edge_for_test(a: String, b: String) -> void:
	var edge := _edge_key(a, b)
	if not _open_edges.has(edge):
		return
	_open_edges[edge] = true
	minimap.set_edge_open(a, b, true)
	_update_room_streaming(_current_room_id)
	_refresh_edge_visuals(a, b, true)


func get_runtime_snapshot() -> Dictionary:
	var active_rooms := 0
	var built_shells := 0
	var detailed_rooms := 0
	var active_lights := 0
	var active_ai := 0
	for room in _rooms:
		var snapshot := room.get_room_snapshot()
		if int(snapshot.get("stream_state", 0)) > 0:
			active_rooms += 1
		if bool(snapshot.get("shell_built", false)):
			built_shells += 1
		if bool(snapshot.get("detail_built", false)):
			detailed_rooms += 1
	for light in get_tree().get_nodes_in_group("wasteland_light_3d"):
		if light is WastelandLight3D and bool((light as WastelandLight3D).get_snapshot().get("illumination_active", false)):
			active_lights += 1
	for value in get_tree().get_nodes_in_group("enemy_3d"):
		if value is Enemy3D and (value as Enemy3D).is_runtime_ai_active():
			active_ai += 1
	var projectile_pool := get_node_or_null("ProjectilePool3D") as ProjectilePool3D
	var effect_pool := get_node_or_null("CombatEffectPool3D") as CombatEffectPool3D
	var vision := player.get_node_or_null("PlayerVision3D") as PlayerVision3D
	# 房间钥匙已退役；旧诊断字段固定为零，保持查询接口兼容。
	var unclaimed_key_count := 0
	return {
		"current_room_id": _current_room_id, "active_rooms": active_rooms, "built_shells": built_shells,
		"detailed_rooms": detailed_rooms, "total_rooms": _rooms.size(),
		"active_lights": active_lights, "active_ai": active_ai,
		"keys": 0, "inventory_used": _inventory.get_used_slots(),
		"inventory_capacity": _inventory.get_capacity(),
		"equipped_backpack": get_backpack_equipment_snapshot(),
		"spawned_key_room_count": 0, "unclaimed_key_count": unclaimed_key_count,
		"open_edges": _open_edges.values().count(true), "total_edges": _open_edges.size(),
		"edge_states": _open_edges.duplicate(true),
		"wave_numbers": _room_wave_numbers.duplicate(true),
		"wave_totals": _room_wave_totals.duplicate(true),
		"resolved_event_rooms": _resolved_event_rooms.keys(),
		"event_combat_rooms": _event_combat_rooms.keys(),
		"extraction_types": _conditional_extractions.keys(),
		"extraction_defense_active": _extraction_defense_active,
		"projectile_pool": projectile_pool.get_snapshot() if projectile_pool != null else {},
		"effect_pool": effect_pool.get_snapshot() if effect_pool != null else {},
		"vision": vision.get_snapshot() if vision != null else {},
	}


func force_unlock_extraction_for_test() -> void:
	if _extraction != null:
		_extraction.set_locked(false)


func force_extract_for_test() -> void:
	force_unlock_extraction_for_test()
	if _extraction != null:
		_extraction.force_complete_for_test()


## — 手电筒电量 HUD —

func _update_battery_hud() -> void:
	if player == null:
		return
	var flashlight := player.get_node_or_null("PlayerFlashlight3D")
	if flashlight == null or _hud_battery_cells.is_empty():
		return
	var tier := int(flashlight.get_tier())
	_apply_battery_fill_color(tier, flashlight.get_effective_charge_ratio())
	_last_battery_tier = tier
	_refresh_battery_time_label(flashlight)


## 把"剩余秒数"格式化为 mm:ss 或 --:-- / OFF / FULL
func _refresh_battery_time_label(flashlight: Node) -> void:
	if _hud_battery_time_label == null:
		return
	if flashlight.is_in_facility():
		_hud_battery_time_label.text = "基地内暂停耗电 · %d%%" % int(round(float(flashlight.get_charge_ratio()) * 100.0))
		return
	var ratio := float(flashlight.get_charge_ratio())
	if ratio <= 0.0:
		_hud_battery_time_label.text = "00:00 · 耗尽"
		return
	if not flashlight.is_light_enabled():
		_hud_battery_time_label.text = "OFF · %d%%" % int(round(ratio * 100.0))
		return
	var secs := float(flashlight.get_estimated_remaining_seconds())
	if is_inf(secs) or secs <= 0.0:
		_hud_battery_time_label.text = "FULL"
		return
	var total := maxi(1, int(ceil(secs - 1.0e-7)))
	var mm := total / 60
	var ss := total % 60
	_hud_battery_time_label.text = ("%02d:%02d" % [mm, ss]) + flashlight.get_talent_battery_readout()


func _apply_battery_fill_color(tier: int, ratio: float) -> void:
	if _hud_battery_cells.is_empty():
		return
	var color := Color(0.94, 0.96, 0.42)
	match tier:
		0:
			color = Color(0.32, 0.92, 0.45)
		1:
			color = Color(0.94, 0.92, 0.34)
		2:
			color = Color(0.96, 0.62, 0.20)
		3:
			color = Color(0.96, 0.30, 0.18)
		_:
			color = Color(0.86, 0.20, 0.18)
	if ratio <= 0.30 and ratio > 0.0 and player.character_talent("battery_warning") > 0.0:
		color = Color("#ffeb8a").lerp(Color("#ff6d31"), (sin(Time.get_ticks_msec() * 0.009) + 1.0) * 0.5)
	# 实时余量按三等分决定格数，不等待内部 2% 电量步长。
	var active_cells := maxi(1, int(ceil(ratio * _hud_battery_cells.size() - 1.0e-9))) if ratio > 0.0 else 0
	if player.character_talent("battery_warning") <= 0.0 and tier == _last_battery_tier and _hud_battery_cell_prev_filled.size() == _hud_battery_cells.size() and _hud_battery_cell_prev_filled.count(true) == active_cells:
		return
	while _hud_battery_cell_prev_filled.size() < _hud_battery_cells.size():
		_hud_battery_cell_prev_filled.append(false)
	for index in _hud_battery_cells.size():
		var cell := _hud_battery_cells[index]
		var filled := index < active_cells
		var was_filled := _hud_battery_cell_prev_filled[index]
		# 2026-12-02：外壳恒在、只换亮度；电芯本体按格显隐 ——
		# 优化前这里给整格换 StyleBox，满格/空格看起来只是"稍微亮一点"。
		cell.add_theme_stylebox_override(
			"panel", _make_battery_cell_shell(filled, index, _hud_battery_cells.size())
		)
		var cell_core := cell.get_node_or_null("BatteryCellCore") as Panel
		if cell_core != null:
			cell_core.visible = filled
			cell_core.add_theme_stylebox_override("panel", _make_battery_core_style(color))
		if filled != was_filled:
			_animate_battery_cell_transition(cell, was_filled, filled, color, index)
		_hud_battery_cell_prev_filled[index] = filled


## 电量格状态切换的视觉反馈：充电时一格一格闪烁变出，放电时闪一下再变空。样式保持原样。
func _animate_battery_cell_transition(cell: Panel, was_filled: bool, now_filled: bool, color: Color, position_index: int) -> void:
	if cell.has_meta("battery_anim_tween"):
		var old_tween: Variant = cell.get_meta("battery_anim_tween")
		if old_tween is Tween and (old_tween as Tween).is_valid():
			(old_tween as Tween).kill()
	var tween := create_tween()
	cell.set_meta("battery_anim_tween", tween)
	if now_filled and not was_filled:
		var stagger := float(position_index) * 0.12
		cell.scale = Vector2(0.45, 0.45)
		cell.modulate = Color(2.6, 2.6, 2.6, 1.0)
		tween.tween_interval(stagger)
		tween.tween_property(cell, "scale", Vector2(1.22, 1.22), 0.10)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(cell, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.18)
		tween.tween_property(cell, "scale", Vector2(1.0, 1.0), 0.10)
	elif was_filled and not now_filled:
		cell.modulate = Color(2.4, 2.4, 2.4, 1.0)
		cell.scale = Vector2(1.0, 1.0)
		tween.tween_property(cell, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.08)
		tween.tween_property(cell, "scale", Vector2(0.86, 0.86), 0.10)
		tween.tween_property(cell, "scale", Vector2(1.0, 1.0), 0.10)


func _on_flashlight_charge_changed(_ratio: float, _tier: int) -> void:
	_update_battery_hud()
	_persist_flashlight_state_to_checkpoint()


func _on_flashlight_state_changed(state_id: String, context: Dictionary) -> void:
	match state_id:
		"depleted":
			if status_label != null:
				status_label.text = "手电已耗尽,返回基地补给"
			if _hud_battery_panel != null:
				_flash_action_key(_hud_battery_panel)
			if AudioManager != null:
				AudioManager.play_sfx("flashlight_depleted")
		"restored":
			if status_label != null:
				var amount_field := "actual_amount" if player.character_talent("battery_receipt") > 0.0 else "amount"
				var pct := int(round(float(context.get(amount_field, 0.0)) * 100.0))
				status_label.text = "电量 +%d%%" % pct
			if AudioManager != null:
				AudioManager.play_sfx("flashlight_charge_up")
		"facility_recharged":
			if status_label != null:
				status_label.text = "已回到99F基地 · 手电筒充满"
			if AudioManager != null:
				AudioManager.play_sfx("flashlight_charge_up")
		"consume_refused":
			if status_label != null:
				status_label.text = "电量耗尽,无法开启"
	_persist_flashlight_state_to_checkpoint()


## 行动检查点由其它局内系统决定何时创建；本模块只在已有检查点上补写自身状态。
func _persist_flashlight_state_to_checkpoint() -> void:
	var flashlight := player.get_node_or_null("PlayerFlashlight3D") if player != null else null
	if BaseManager != null and flashlight != null:
		BaseManager.patch_active_run_checkpoint({
			"flashlight_charge_ratio": flashlight.get_charge_ratio(),
			"flashlight_module_id": flashlight.get_module_id(),
		})
	_queue_runtime_autosave("flashlight_state")


## 物理 tick 推进电量闪烁 (低/临界/耗尽档 3Hz/5.5Hz)
func _tick_battery_blink(delta: float) -> void:
	if _hud_battery_panel == null:
		return
	_hud_battery_blink_accum += delta
	# 默认无闪烁
	var target_alpha := 1.0
	if _last_battery_tier == 3:
		# 3 Hz blink (0..1..0) on critical tier
		var phase := fmod(_hud_battery_blink_accum, 1.0 / 3.0) * 3.0
		target_alpha = 1.0 if phase < 0.5 else 0.45
	elif _last_battery_tier >= 4:
		# 5.5 Hz on depleted
		var phase := fmod(_hud_battery_blink_accum, 1.0 / 5.5) * 5.5
		target_alpha = 1.0 if phase < 0.5 else 0.30
	_hud_battery_blink_visible = target_alpha
	_hud_battery_panel.modulate.a = target_alpha
	# 格数和秒数都需读取实时余量，不能只在内部 2% 步进时刷新。
	_update_battery_hud()


## Assemble the same controller ports for ordinary play and isolated fixtures.
## Production binds the long-term profile before the controller reads its loadout.
func _configure_special_skill_controller(bind_profile: bool) -> void:
	var read_skill := Callable()
	var commit_skill := Callable()
	var character_skill_eligible := Callable()
	if bind_profile:
		read_skill = BaseManager.get_special_skill_selection
		commit_skill = BaseManager.commit_special_skill_selection
		_ensure_character_progression_service()
		if _character_progression != null:
			character_skill_eligible = _character_progression.is_special_skill_unlocked
	player.get_special_item_controller().configure(player, _can_use_special_item, _can_equip_special_skill,
		read_skill, commit_skill, player.get_weapon_talent_skill_unlocked, character_skill_eligible,
		_request_character_special_ability, _clear_character_special_abilities, _read_character_skill_tuning)


func _can_use_special_item() -> bool:
	return not _completed and _can_switch_weapon_slot()


func _request_character_special_ability(skill_id: String, definition: Dictionary) -> Dictionary:
	var tuning: Dictionary = definition.get("talent_tuning", {})
	match skill_id:
		SpecialItemCatalog.CHARACTER_CRYO_PULSE:
			return _request_cryo_pulse(definition)
		SpecialItemCatalog.CHARACTER_PULSE_ORB, SpecialItemCatalog.CHARACTER_HEAVY_ENERGY, SpecialItemCatalog.CHARACTER_ARC_LINK:
			return _request_ability_strike(skill_id, definition, tuning)
		SpecialItemCatalog.CHARACTER_RESONANCE_FIELD:
			return _request_resonance_field(definition, tuning)
		SpecialItemCatalog.CHARACTER_PHASE_STEP:
			return _request_phase_step(tuning)
	return player.apply_character_ability(skill_id, definition, tuning)


func _request_cryo_pulse(definition: Dictionary) -> Dictionary:
	var vision := player.get_node_or_null("PlayerVision3D") as PlayerVision3D
	if vision == null:
		return {"success": false, "reason": "vision_unavailable"}
	if _current_room_id.is_empty():
		return {"success": false, "reason": "no_eligible_target"}
	var factor := float(definition.move_multiplier)
	var duration := float(definition.duration)
	var accepted := false
	for value in _enemy_nodes_by_room.get(_current_room_id, []):
		if not is_instance_valid(value):
			continue
		var enemy := value as Enemy3D
		if enemy == null or enemy.room_id != _current_room_id or not enemy.can_receive_cryo_pulse():
			continue
		if vision.is_enemy_currently_visible(enemy) and enemy.apply_cryo_pulse(factor, duration):
			accepted = true
	return {"success": accepted, "reason": "" if accepted else "no_eligible_target"}


## 读角色天赋给出的技能额度/效能/机制选择；只读投影，不写档案。
func _read_character_skill_tuning(skill_id: String) -> Dictionary:
	if _character_progression == null:
		return {}
	var value: Variant = _character_progression.get_skill_tuning(skill_id)
	return value if value is Dictionary else {}


func _ability_mastery_ranks(tuning: Dictionary) -> int:
	return maxi(0, int(round(float(tuning.get("mastery", 0.0)))))


## 效能节点只登记「每阶增量」，实际数值由定义里的 mastery 基准推导，避免两处维护。
func _ability_scaled_value(definition: Dictionary, tuning: Dictionary, key: String) -> int:
	var mastery: Dictionary = definition.get("mastery", {})
	if str(mastery.get("parameter", "")) != key:
		return int(definition.get(key, 0))
	var ranks := _ability_mastery_ranks(tuning)
	return int(round(float(mastery.get("base", 0.0)) + float(mastery.get("per_rank", 0.0)) * float(ranks)))


func _ability_visible(enemy: Enemy3D) -> bool:
	var vision := player.get_node_or_null("PlayerVision3D") as PlayerVision3D
	return vision == null or vision.is_enemy_currently_visible(enemy)


## 只在本房间、视野内、未死亡的对象里取目标；顺序按距离，保证名额可复现。
func _ability_targets(radius: float, limit: int) -> Array:
	var result: Array = []
	if player == null or _current_room_id.is_empty():
		return result
	var candidates: Array = []
	for value in _enemy_nodes_by_room.get(_current_room_id, []):
		var enemy := value as Enemy3D
		if enemy == null or enemy.room_id != _current_room_id or enemy.current_hp <= 0:
			continue
		if enemy.is_queued_for_deletion() or str(enemy.ai_state) in ["dead", "death_warning"]:
			continue
		if player.global_position.distance_to(enemy.global_position) > radius:
			continue
		if not _ability_visible(enemy):
			continue
		candidates.append(enemy)
	candidates.sort_custom(func(a: Enemy3D, b: Enemy3D) -> bool:
		return player.global_position.distance_squared_to(a.global_position) < player.global_position.distance_squared_to(b.global_position))
	for enemy: Enemy3D in candidates:
		if limit > 0 and result.size() >= limit:
			break
		result.append(enemy)
	return result


func _request_ability_strike(skill_id: String, definition: Dictionary, tuning: Dictionary) -> Dictionary:
	var evolution := str(tuning.get("evolution", ""))
	var amount := 0
	var limit := 0
	var radius := 4.0
	match skill_id:
		SpecialItemCatalog.CHARACTER_PULSE_ORB:
			amount = _ability_scaled_value(definition, tuning, "game_hp_value")
			radius = 4.0
		SpecialItemCatalog.CHARACTER_HEAVY_ENERGY:
			amount = _ability_scaled_value(definition, tuning, "game_hp_value")
			radius = 22.0
			limit = 1
			if evolution == "b":
				amount = int(round(float(amount) * 1.25))
				player.apply_silence(1.0)
		SpecialItemCatalog.CHARACTER_ARC_LINK:
			amount = int(definition.get("game_hp_value", 45))
			var links := _ability_scaled_value(definition, tuning, "game_link_count")
			if evolution == "a":
				links += 2
				amount = 34
			elif evolution == "b":
				links = 2
				amount = 72
			radius = 9.0
			limit = maxi(1, links)
	var targets := _ability_targets(radius, limit)
	if targets.is_empty():
		return {"success": false, "reason": "no_eligible_target"}
	for enemy: Enemy3D in targets:
		var direction := enemy.global_position - player.global_position
		direction.y = 0.0
		enemy.take_projectile_damage(amount, false, direction.normalized(), ["character_ability"],
			{"character_ability": true, "source_weapon_tree": null}, player)
	# 回流芯片：本次确有命中时才给出一次性临时护层，不叠加。
	if skill_id == SpecialItemCatalog.CHARACTER_PULSE_ORB and evolution == "b":
		player.grant_character_temp_hp(15, 4.0)
	return {"success": true, "reason": ""}


func _request_resonance_field(definition: Dictionary, tuning: Dictionary) -> Dictionary:
	var evolution := str(tuning.get("evolution", ""))
	var duration := float(definition.get("duration", 5.0)) + float(tuning.get("duration", 0.0))
	var per_tick := float(definition.get("game_hp_per_tick", 24.0))
	var interval := maxf(0.1, float(definition.get("tick_seconds", 1.0)))
	var slow := 0.0
	if evolution == "a":
		interval = 0.5
		per_tick = 12.0
	elif evolution == "b":
		per_tick = 18.0
		slow = 0.8
	for field: Dictionary in _character_fields:
		if str(field.get("skill_id", "")) == SpecialItemCatalog.CHARACTER_RESONANCE_FIELD:
			field["remaining"] = maxf(float(field["remaining"]), duration)
			return {"success": true, "reason": ""}
	_character_fields.append({
		"skill_id": SpecialItemCatalog.CHARACTER_RESONANCE_FIELD,
		"position": player.global_position, "remaining": duration,
		"interval": interval, "accumulator": 0.0, "per_tick": per_tick,
		"radius": 4.5, "slow": slow,
	})
	return {"success": true, "reason": ""}


func _tick_character_abilities(delta: float) -> void:
	if _character_fields.is_empty():
		return
	for index in range(_character_fields.size() - 1, -1, -1):
		var field: Dictionary = _character_fields[index]
		field["remaining"] = float(field["remaining"]) - delta
		field["accumulator"] = float(field["accumulator"]) + delta
		if float(field["remaining"]) <= 0.0:
			_character_fields.remove_at(index)
			continue
		while float(field["accumulator"]) >= float(field["interval"]):
			field["accumulator"] = float(field["accumulator"]) - float(field["interval"])
			_apply_character_field_tick(field)


func _apply_character_field_tick(field: Dictionary) -> void:
	var center: Vector3 = field["position"]
	var radius := float(field["radius"])
	for value in _enemy_nodes_by_room.get(_current_room_id, []):
		var enemy := value as Enemy3D
		if enemy == null or enemy.current_hp <= 0 or enemy.is_queued_for_deletion():
			continue
		if enemy.global_position.distance_to(center) > radius or not _ability_visible(enemy):
			continue
		var direction := enemy.global_position - center
		direction.y = 0.0
		enemy.take_projectile_damage(int(round(float(field["per_tick"]))), false, direction.normalized(),
			["character_ability"], {"character_ability": true}, player)
		if float(field["slow"]) > 0.0:
			enemy.apply_slow(float(field["slow"]), float(field["interval"]) + 0.2)


func _request_phase_step(tuning: Dictionary) -> Dictionary:
	var evolution := str(tuning.get("evolution", ""))
	var now := Time.get_ticks_msec()
	if evolution == "a" and now <= _phase_anchor_until_msec:
		_phase_anchor_until_msec = 0
		player.global_position = _phase_anchor
		if evolution == "b":
			player.grant_character_guard(1.0, 1.0)
		return {"success": true, "reason": ""}
	var direction := Vector3(player.get("aim_direction"))
	direction.y = 0.0
	if direction.length_squared() < 0.001:
		direction = Vector3.FORWARD
	direction = direction.normalized()
	var landing: Variant = _safe_step_point(player.global_position, direction, 4.5)
	if landing == null:
		return {"success": false, "reason": "no_legal_step"}
	_phase_anchor = player.global_position
	_phase_anchor_until_msec = now + 2000 if evolution == "a" else 0
	player.global_position = landing
	if evolution == "b":
		player.grant_character_guard(1.0, 1.0)
	return {"success": true, "reason": ""}


## 只接受同一房间内、地面以上、无墙体阻挡的落点；不扩大任何通行权限。
func _safe_step_point(origin: Vector3, direction: Vector3, distance: float) -> Variant:
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return null
	var mask := player.collision_mask
	var chest := origin + Vector3.UP * 0.9
	var query := PhysicsRayQueryParameters3D.create(chest, chest + direction * distance, mask, [player.get_rid()])
	var hit := space.intersect_ray(query)
	var apex := chest + direction * distance
	if not hit.is_empty():
		apex = (hit.get("position") as Vector3) - direction * 0.45
		if apex.distance_to(chest) < 0.55:
			return null
	var floor_query := PhysicsRayQueryParameters3D.create(apex + Vector3.UP * 0.4, apex - Vector3.UP * 2.2, mask, [player.get_rid()])
	var floor_hit := space.intersect_ray(floor_query)
	if floor_hit.is_empty():
		return null
	return (floor_hit.get("position") as Vector3) + Vector3.UP * 0.05


func _clear_character_special_abilities() -> void:
	_character_fields.clear()
	_phase_anchor_until_msec = 0
	if is_instance_valid(player):
		player.clear_character_ability_states()
	for members: Array in _enemy_nodes_by_room.values():
		for value in members:
			if is_instance_valid(value) and value is Enemy3D:
				(value as Enemy3D).clear_cryo_pulse()


## Only a real equipment area may opt in; expedition entry rooms are not bases.
func _can_equip_special_skill() -> bool:
	return false
