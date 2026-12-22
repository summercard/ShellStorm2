class_name GameDesignConfig
extends RefCounted
## 游戏设计文档 v0.1 对应的运行时公共契约。
## 这里只放跨系统稳定值；具体玩法参数仍归各自数据资源或系统所有。

const VERSION := "0.1.0"

## —— 全局节奏系数（2026-11-10 业主要求「整体节奏变慢一点」）——
##
## **这是什么**：唯一的"整体快慢"旋钮。凡是被它乘到的量，全部**同比缩放**，
## 于是玩家/敌人/弹速/动画之间的相对关系一条都不变，只有绝对时间被拉长 `1 / PACE_SCALE` 倍。
## 这是"节奏慢"与"玩家被削弱"的分界线 —— 只降玩家移速会让敌人相对更快，
## 玩家体感是"更紧、更难"，不是"更慢"。
##
## **乘在哪些量上**（四处，全部用 `× PACE_SCALE` 表达，不许各写一个魔数）：
## 1. `Player3D.SPEED`        常速四档的基数（4.845 ⇒ 空手 4.845 / 手枪 4.345 / 长枪 4.045 / 机枪 3.745）
## 2. `Player3D.DASH_SPEED`   冲刺瞬时速度（14.025 ⇒ 单次位移 `14.025 × 0.204 = 2.861 m`）
## 3. `Enemy3D.GLOBAL_MOVE_SPEED_MULTIPLIER` 与敌弹出生速度（0.70 ⇒ 0.595；弹速 5.0 ⇒ 4.25）
## 4. `CharacterMotionLibrary3D` 的动画速率倍率（1.25 ⇒ 1.0625，跑动再 ×1.3 ⇒ 1.105）
##
## **明确不乘**（否则就不是"等比缩放"了）：
## - `DASH_DURATION` / `DASH_COOLDOWN` / 敌人攻击冷却与前摇 / 换弹时长 / 射速 —— 这些是**节拍**不是速度，
##   动它们等于改玩法窗口（无敌帧、可躲性、DPS 上限），属于另一个决策。
## - `Player3D.WEAPON_FAMILY_MOVE_PENALTY`（0.5 / 0.8 / 1.1）—— 它是四档之间的**差值**，
##   乘上去会把四档压扁成几乎一样快，原来的梯度就没了。
## - 命中停顿（`Global.HITSTOP_*`）—— 那是打击感的时间锚，跟着缩放会让每一枪都变钝。
##
## **为什么不改 `Engine.time_scale`**：它已被 `Global.gd` 的命中停顿占着（`time_scale = 0.0`
## 若干帧），再做全局缩放会互相踩；而且 UI 计时、遭遇倒计时、BGM 全吃 `delta`，
## 一起拖慢会连带出一堆非预期行为。
##
## **改这个值之前先想清楚**：它按定义会同时移动「玩家可躲性」与「敌人压制力」两条曲线。
## 2026-11-09 那次单点提速（`SPEED 4.5 → 5.7`）没有配套的倍率体系，留下了
## 「冲刺相对倍率 3.67× → 2.90×」「敌弹 1.11× → 0.88× 玩家步速」两条漂移；
## 现在改为单一系数后，这类漂移不会再出现 —— 要改就改这一处。
const PACE_SCALE := 0.85

## 出厂手枪：保留上版演示的四分之一速度作为局部反馈时钟（枪口、命中、烟迹和回位）。
## 实际射速/弹速由 BlueprintRegistry.PISTOL_FIRE_RATE / PISTOL_BULLET_SPEED_MPS 独立定值；
## 改这两个战斗数值时，不连带改这里的表现节奏。不调整 Engine.time_scale、角色/敌人、换弹、音高或其它枪型。
const PISTOL_SHOT_TEMPO := 0.25


const MAIN_SCENE := "res://scenes/TowerDescent3D.tscn"
const BASE_SCENE_3D := "res://scenes/BaseWorld3D.tscn"
const TRAINING_SCENE_3D := "res://scenes/TrainingRange3D.tscn"
## 97F 长廊直达的首战；仍不参与情报室的四关导航。
const FIRST_EXPEDITION_LEVEL_ID := "expedition_00"
## 远征关卡的**唯一清单**。每一条 =「一份可以直接进的单层独立关卡」，
## 记录它的关卡 id（= 设计源目录名 = LevelPlanLoader 的 level_id）、
## 运行时标识 run_id（进存档、也是续局路由的键）、显示名与到达场景。
##
## 「99F 远征情报室 → 选关菜单 → 读取界面 → 到达关卡」这条传送链的**唯一终点真源**：
## 基地设施目录（mission_operations 的下一跳）、RogueMapSelectMenu、
## ExpeditionLoadingScreen 与续局路由都必须由它取值，不允许任何一处再各写一份路径字符串
## （否则改场景会漏改某一跳，见 05.1 §3.0）。
##
## **新增一张远征关卡 = 往这里加一条 + 建一个场景文件 + 建一份设计源，不必改任何游戏逻辑。**
##
## `nav_order` 只决定它在 99F 远征情报室里的**排位**（小的在前），与解锁顺序、通关顺序无关。
## 缺这个字段时排在最后。它存在的理由：清单的声明顺序是"设计/发布顺序"，而情报室的
## 全息城站位是**视觉布局**，两者不该互相绑死（早期就是靠两张硬编码数组各写一份，加关就错位）。
##
## `nav_visibility` 决定它**要不要出现在情报室里**，缺省 `"always"`：
## - `"always"`：恒列出。适用于"玩家随时该看到"的关卡。
## - `"on_unlock"`：玩家解锁后才列出（仅保留给旧式可见性策略）。
## - `"hidden"`：保留在清单，允许专用入口或开发接口，但不进入正式情报室导航（首战00、测试03/99）。
## 注意这与"能不能真的出发"是两件事 —— 后者由 `unlock_policy` + 到达场景是否存在共同决定。
##
## `unlock_policy` 决定**能不能真的出发**，缺省 `"always"`：
## - `"always"`：恒可进（远征01 / 99）。
## - `"on_clear"`：通关 `unlock_required_clear` 指定关卡后解锁（旧式权限）。
## - `"main_story"`：由 BaseManager 根据主线快照中的 deposited key 判定。
##
## 为什么把解锁规则写在这里，而不是继续写死在 `BaseManager` 里：
## 那一处原本是 `return level_id in ["expedition_01", "99"]` 的**硬编码白名单**，
## 于是「新增一张远征关卡」必须同时改清单和 BaseManager —— 漏改第二处的表现是
## **牌面写着"点击进入"、按下去却弹"尚未解锁"**，也就是远征03 从上线起就一直进不去的原因。
## 清单本来就声明"新增一张关卡 = 往这里加一条"，那解锁规则就必须跟着一起声明。
const EXPEDITION_LEVELS: Array[Dictionary] = [
	{
		"level_id": "expedition_01",
		"run_id": "expedition_01",
		"display_name": "CloseAI数据库",
		"setting_name": "CloseAI数据库",
		"subtitle": "单层独立行动 · 入口安全屋 → 01—10 号房 → 撤离点",
		"objective_line": "肃清 01—10 号房，开启宝箱构筑命运，抵达终点撤离点。",
		"scene_3d": "res://scenes/ExpeditionLevel01_3D.tscn",
		"main_story_order": 1,
		"unlocks_mission_operations_on_boss_victory": true,
		"nav_order": 10,
		"nav_badge": "01  /  EXPEDITION",
		"nav_visibility": "always",
		"unlock_policy": "always",
	},
	{
		"level_id": "expedition_02",
		"run_id": "expedition_02",
		"display_name": "破旧医院",
		"setting_name": "破旧医院",
		"subtitle": "三层独立楼层 · 门诊层 → 住院层 → 底层（旧旅馆资产已清理，新关设计与白盒制作中）",
		"objective_line": "逐层下行，穿过破旧医院的三层楼，抵达底层撤离点。",
		"scene_3d": "res://scenes/ExpeditionLevel02_3D.tscn",
		"main_story_order": 3,
		"nav_order": 30,
		"nav_badge": "03  /  EXPEDITION",
		"nav_visibility": "always",
		"unlock_policy": "main_story",
		"main_story_required_key": "mq_key_manor",
	},
	{
		"level_id": "expedition_03",
		"run_id": "expedition_03",
		"display_name": "无限公馆",
		"setting_name": "无限公馆",
		"subtitle": "单层独立行动 · 六张 flow 骨架每局抽一张 · 16~18 间房 + 0~3 间注入房",
		"objective_line": "沿本局抽中的骨架推进，肃清战斗房，取走两处宝箱，穿过命运之门抵达撤离点。",
		"scene_3d": "res://scenes/ExpeditionLevel03_3D.tscn",
		"main_story_order": 2,
		"nav_order": 20,
		"nav_badge": "02  /  EXPEDITION",
		"nav_visibility": "hidden",
		"unlock_policy": "main_story",
		"main_story_required_key": "mq_key_rare_earth",
	},
	{
		"level_id": "expedition_04",
		"run_id": "expedition_04",
		"display_name": "未知区域",
		"setting_name": "未知区域",
		"subtitle": "主线远征目标 · 场景尚未制作",
		"objective_line": "收集旅馆钥匙后解锁此区域。",
		"scene_3d": "res://scenes/ExpeditionLevel04_3D.tscn",
		"main_story_order": 4,
		"nav_order": 40,
		"nav_badge": "04  /  EXPEDITION",
		"nav_visibility": "always",
		"unlock_policy": "main_story",
		"main_story_required_key": "mq_key_hotel",
	},
	{
		"level_id": "expedition_00",
		"run_id": "expedition_00",
		"display_name": "远征00 · CloseAI数据库",
		"setting_name": "CloseAI数据库",
		"subtitle": "单层独立行动 · 97F首战 · CloseAI数据库",
		"objective_line": "穿过01–10号房，挑战最终首领，从撤离点返航。",
		"scene_3d": "res://scenes/ExpeditionLevel00_3D.tscn",
		"unlocks_mission_operations_on_boss_victory": true,
		"nav_order": 50,
		"nav_badge": "00  /  EXPEDITION",
		"nav_visibility": "hidden",
		"unlock_policy": "always",
	},
	{
		"level_id": "99",
		"run_id": "99",
		"display_name": "测试关卡99",
		"setting_name": "远征试验场",
		"subtitle": "单层独立行动 · 入口安全屋 → 2 间内容房 → 撤离点",
		"objective_line": "肃清两间内容房，穿过命运之门，抵达终点撤离点。",
		"scene_3d": "res://scenes/ExpeditionLevel99_3D.tscn",
		"nav_order": 90,
		"nav_badge": "99  /  TEST SECTOR",
		"nav_visibility": "hidden",
		"unlock_policy": "always",
	},
]

## 远征关卡01 的正式场景。保留为**默认终点**：未指定关卡（或指定了未登记的关卡 id）时，
## 传送链一律落到它，行为与引入关卡清单之前一字不变。
const EXPEDITION_LEVEL_SCENE_3D := "res://scenes/ExpeditionLevel01_3D.tscn"

## 当前待进入的远征关卡 id。由选关菜单在切场景前写入，读取界面在切关卡前读取。
## 为什么用「待定态」而不是给读取界面各做一个场景：读取界面是一段过场，
## 它只需要知道终点，多做一个副本就意味着多一处要同步维护的路径字符串。
static var pending_expedition_level_id := ""


## 远征关卡清单里的全部关卡 id（按声明顺序）。
static func expedition_level_ids() -> Array[String]:
	var result: Array[String] = []
	for entry in EXPEDITION_LEVELS:
		result.append(str((entry as Dictionary).get("level_id", "")))
	return result


## 情报室排位：按 `nav_order` 升序排好的关卡 id（缺字段的排最后，同值按声明顺序）。
## 只决定 99F 远征情报室里谁站前排，与解锁顺序、通关顺序无关。
static func expedition_nav_order() -> Array[String]:
	var entries: Array[Dictionary] = []
	for entry in EXPEDITION_LEVELS:
		entries.append(entry as Dictionary)
	var slots: Array = []
	for i in entries.size():
		slots.append({"index": i, "order": int(entries[i].get("nav_order", 0x7fffffff))})
	slots.sort_custom(func(a, b): return a["order"] < b["order"] if a["order"] != b["order"] else a["index"] < b["index"])
	var result: Array[String] = []
	for slot in slots:
		result.append(str(entries[slot["index"]].get("level_id", "")))
	return result


## 关卡 id → 情报室标记牌上的编号行。缺字段时回退到关卡 id，保证牌面永远不为空。
static func expedition_nav_badge(level_id: String) -> String:
	var entry := expedition_level(level_id)
	if entry.is_empty():
		return level_id
	var badge := str(entry.get("nav_badge", ""))
	return badge if not badge.is_empty() else level_id


## 默认远征关卡 id（清单首条）。
## 未登记的关卡 id 会被各处悄悄收敛成默认关卡 —— 因此清单为空属于**配置级错误**，
## 必须显式报出来，否则整条传送链会退化成「永远进第一关」而无人察觉。
static func default_expedition_level_id() -> String:
	if EXPEDITION_LEVELS.is_empty():
		push_error("[GameDesignConfig] 远征关卡清单为空，传送链将失去终点真源")
		return ""
	return str((EXPEDITION_LEVELS[0] as Dictionary).get("level_id", ""))


## 查一条关卡登记。未登记返回空字典。
static func expedition_level(level_id: String) -> Dictionary:
	for entry in EXPEDITION_LEVELS:
		var dict := entry as Dictionary
		if str(dict.get("level_id", "")) == level_id:
			return dict.duplicate(true)
	return {}


## 关卡 id → 到达场景路径。未登记回退到远征关卡01，保证任何跳转都有落点。
static func expedition_level_scene(level_id: String) -> String:
	var entry := expedition_level(level_id)
	if entry.is_empty():
		return EXPEDITION_LEVEL_SCENE_3D
	return str(entry.get("scene_3d", EXPEDITION_LEVEL_SCENE_3D))


## 关卡 id → 解锁规则。缺字段或未登记一律按 `"always"`（宁可多开放，也不要静默进不去）。
const UNLOCK_POLICY_ALWAYS := "always"
const UNLOCK_POLICY_ON_CLEAR := "on_clear"
const UNLOCK_POLICY_MAIN_STORY := "main_story"

static func expedition_unlock_policy(level_id: String) -> String:
	var entry := expedition_level(level_id)
	if entry.is_empty():
		return UNLOCK_POLICY_ALWAYS
	return str(entry.get("unlock_policy", UNLOCK_POLICY_ALWAYS))


## `on_clear` 关卡的前置通关关卡 id。非 `on_clear` 返回空串。
static func expedition_unlock_required_clear(level_id: String) -> String:
	if expedition_unlock_policy(level_id) != UNLOCK_POLICY_ON_CLEAR:
		return ""
	return str(expedition_level(level_id).get("unlock_required_clear", ""))


## 通关 `cleared_level_id` 之后应当解锁的关卡 id 列表。
##
## 由解锁规则**反查**得到，而不是在结算处写 `if level_id == "expedition_01"`。
## 后者就是「新增关卡要改两处」的来源：结算支路漏改时，牌面可进、按下说未解锁。
static func expedition_levels_unlocked_by_clearing(cleared_level_id: String) -> Array[String]:
	var result: Array[String] = []
	if cleared_level_id.is_empty():
		return result
	for entry_value in EXPEDITION_LEVELS:
		var entry := entry_value as Dictionary
		if str(entry.get("unlock_policy", UNLOCK_POLICY_ALWAYS)) != UNLOCK_POLICY_ON_CLEAR:
			continue
		if str(entry.get("unlock_required_clear", "")) != cleared_level_id:
			continue
		result.append(str(entry.get("level_id", "")))
	return result


## 关卡 id → 玩家可见的关卡名。未登记回退到清单首条的显示名。
static func expedition_level_display_name(level_id: String) -> String:
	var entry := expedition_level(level_id)
	if entry.is_empty():
		var fallback := expedition_level(default_expedition_level_id())
		return str(fallback.get("display_name", "远征关卡"))
	return str(entry.get("display_name", "远征关卡"))


## 关卡 id → 读取界面副标题。
static func expedition_level_subtitle(level_id: String) -> String:
	var entry := expedition_level(level_id)
	if entry.is_empty():
		return ""
	return str(entry.get("subtitle", ""))


## 关卡 id → HUD 里的行动目标文案。
static func expedition_level_objective(level_id: String) -> String:
	var entry := expedition_level(level_id)
	if entry.is_empty():
		return ""
	return str(entry.get("objective_line", ""))


## 关卡 id → 运行时标识。它同时是存档里的隔离标识、也是续局路由的键。
## 未登记回退到关卡 id 本身，保证「设计源目录名 == 运行时标识」这条口径不被破坏。
static func expedition_run_id(level_id: String) -> String:
	var entry := expedition_level(level_id)
	if entry.is_empty():
		return level_id
	var run_id := str(entry.get("run_id", ""))
	return run_id if not run_id.is_empty() else level_id


## 运行时标识 → 到达场景。续局/断线重连按存档里的 runtime_map_id 回到原关卡，
## 未登记的标识返回空串（调用方按「不是独立关卡」处理，留在主场景，避免坏档循环跳转）。
static func expedition_scene_for_run_id(run_id: String) -> String:
	for entry in EXPEDITION_LEVELS:
		var dict := entry as Dictionary
		if str(dict.get("run_id", "")) == run_id:
			return str(dict.get("scene_3d", ""))
	return ""


## 登记一次待进入的关卡。返回 false 表示该关卡未登记（调用方应据此拒绝传送，
## 而不是把玩家丢进默认关卡 —— 静默改道比报错更难排查）。
static func select_expedition_level(level_id: String) -> bool:
	if expedition_level(level_id).is_empty():
		push_error("[GameDesignConfig] 未登记的远征关卡 id: %s" % level_id)
		return false
	pending_expedition_level_id = level_id
	return true


## 消费待进入的关卡 id：取值即清空，避免上一次的选择泄漏到下一次传送。
static func consume_pending_expedition_level_id() -> String:
	var level_id := pending_expedition_level_id
	pending_expedition_level_id = ""
	if level_id.is_empty() or expedition_level(level_id).is_empty():
		return default_expedition_level_id()
	return level_id


## 只读地看待进入的关卡 id（不清空），供界面在构建时取文案。
static func peek_pending_expedition_level_id() -> String:
	if pending_expedition_level_id.is_empty() or expedition_level(pending_expedition_level_id).is_empty():
		return default_expedition_level_id()
	return pending_expedition_level_id

const RENDER_LAYER_WORLD := 1
const RENDER_LAYER_PLAYER := 2
const LIGHT_MASK_WORLD_ONLY := RENDER_LAYER_WORLD
const LIGHT_MASK_WORLD_AND_PLAYER := RENDER_LAYER_WORLD | RENDER_LAYER_PLAYER
const SHADOW_MASK_WORLD_ONLY := RENDER_LAYER_WORLD
const SHADOW_MASK_WORLD_AND_PLAYER := RENDER_LAYER_WORLD | RENDER_LAYER_PLAYER
const COLLISION_LAYER_CAMERA_ONLY := 16

## 子弹尾迹（弹体身后那条渐缩小尾巴）总开关。
## 2026-11-05 业主：先隐藏起来看效果，**不要删实现** —— 回头把这里改回 `true` 即完整恢复。
## 只控制可见性：`VfxBulletBody3D` / `VfxBulletVisual3D` 的尾迹几何照旧建造，
## 面数、快照字段（`trail_parts` / `trail_is_behind` / `trail_local_z`）与玩法数据一律不变，
## 所以既有验证脚本不需要跟着改。
const BULLET_TRAIL_VISIBLE := false

## 子弹飞行时附着的**附魔粒子**（七属性 GPUParticles3D 持续附件）总开关。
## 2026-12-09 主人：「子弹上附着的粒子特效都帮我关掉 太卡了」。
##
## `false` = 不模拟、不绘制、不 restart：GPUParticles3D 逐发挂在弹体上，
##           满屏弹幕时是主要开销来源；关掉后为 0 次粒子模拟与 0 个粒子 draw pass。
## `true`  = 完整恢复 2026-11-18 v004 的包裹/短尾表现。
##
## 只关**粒子**。以下一律不受影响，照常工作：
##   · 附魔灯（`ProjectileEnchantLight3D`，能量/范围/灯色/唯一启用规则）
##   · 标准弹壳芯染色（`mod_bullet_standard` 按属性色染 Core/Shell）
##   · 命中特效、特殊弹模块本体、力量滚石
## 结构与全部实现保留（Prefab、amount 分摊、曲线、快照字段），不做删除。
const BULLET_ENCHANT_PARTICLES_VISIBLE := false

## ── 子弹灯性能收敛（2026-12-10）───────────────────────────────────────────
##
## 现状：每发子弹恒 1 盏 `OmniLight3D`（`ProjectileLight`），无阴影、mask 3、
## energy 1.15~1.65、range 1.75~2.4。中高射速同屏 20~35 发 ⇒ 20~35 盏动态点光。
##
## 本组只做**数量与像素代价**收敛，不动"一弹一灯"的观感设计（除超预算的那部分）：
##
## 1. `BULLET_LIGHT_SPECULAR` —— 子弹灯照的是地板墙面，高光项几乎不可见，
##    但每个被覆盖像素都要跑一遍 GGX。房间灯早已用 0.15（`BaseFixtureGlow3D`），
##    子弹链路此前漏设，用引擎默认 0.5。置 0 是本轮唯一零视觉损失项。
##
## 2. `BULLET_LIGHT_FADE_*` —— 引擎侧超距淡出。原值 55/15（70 m 才归零），
##    而相机距玩家仅 21.8 m、fov 43°、720p ⇒ 41.9 px/m。55 m 外的子弹在屏幕上
##    只有几个像素，却仍按满功率照亮。收到 24/10（34 m 归零）后近场观感不变。
##
## 3. `BULLET_LIGHT_BUDGET_*` —— 全局灯预算。池每帧按**相机距离**排序，只让最近的
##    N 发真正点亮，其余把 `light_energy` 归零（节点保留，回收/复借语义不变）。
##    这是唯一能减少一个数量级的项。预算按性能档位取值，`qual` 走
##    `RuntimePerformanceManager.quality_profile`（high/balanced/low）。
##
## **回退**：`BULLET_LIGHT_BUDGET_ENABLED = false` ⇒ 预算退化为无上限（每发一盏），
## 其余两项（specular / fade）仍生效 —— 那两项无观感代价，不需要回退。
const BULLET_LIGHT_SPECULAR := 0.0
const BULLET_LIGHT_FADE_BEGIN := 24.0
const BULLET_LIGHT_FADE_LENGTH := 10.0
const BULLET_LIGHT_BUDGET_ENABLED := true
const BULLET_LIGHT_BUDGET_HIGH := 8
const BULLET_LIGHT_BUDGET_BALANCED := 5
const BULLET_LIGHT_BUDGET_LOW := 3


## 当前生效的子弹灯预算（盏）。关闭预算时返回一个足够大的值而不是 `-1`：
## 调用方统一按 `i < budget` 判定，不必再分支。
static func bullet_light_budget() -> int:
	if not BULLET_LIGHT_BUDGET_ENABLED:
		return 1 << 20
	var profile := "high"
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var manager := tree.root.get_node_or_null("RuntimePerformanceManager")
		if manager != null:
			profile = str(manager.get("quality_profile"))
	match profile:
		"low":
			return BULLET_LIGHT_BUDGET_LOW
		"balanced":
			return BULLET_LIGHT_BUDGET_BALANCED
		_:
			return BULLET_LIGHT_BUDGET_HIGH


## 敌方子弹**呈现方式**总开关（2026-11-10 业主要求回退）。
##   `false` = 3D 弹体 + 白金亮芯（默认；业主要的是「判定体积 = 被放大的模型体积」，
##             不是把弹丸换成一张公告板贴图）
##   `true`  = 面向相机的 billboard 图标（2026-11-09 的形态，实现完整保留，随时可切回）
## 单发可用 `projectile_config["billboard"]` 显式覆盖（`true`/`false`），
## 供验收脚本与将来的「按怪物选呈现方式」使用 —— 不必为了测另一条分支改这个常量。
const ENEMY_BULLET_BILLBOARD := false

## 公告板白热核短径相对判定球直径的倍率（历史命名，玩家与敌弹共用）。
## 2026-12-02：通用面片在上一轮 0.525 基础上缩到 70%；枪族可单独覆写。
## 只影响面片视觉，不改判定球半径与 3D 弹体尺寸。
const ENEMY_BULLET_ICON_SCALE := 0.525 * 0.70

## 玩家子弹图标**一律圆形**（2026-12-04 主人：「帮我改成圆形的试试」）。
##
## `false` = 老形态：图标沿屏幕上的飞行方向最多拉长到 `FLIGHT_ASPECT_MAX`（3 倍）的梭形；
## `true`  = 圆形，不做方向拉伸（`BulletBillboardIcon3D` 的 `round_only` 分支）。
##
## 为什么做成开关而不是直接删掉拉伸：
##   ① 主人只要求"试试"，梭形可能是想要的最终形态，删了就得重写；
##   ② 圆形省掉每帧的投影计算与 `scale.x` 写入（见 `BulletBillboardIcon3D.pose()`），
##      也把面片透明面积从最多 3 倍收回到 1 倍 —— 判断"卡是不是变形造成的"靠的就是切这一下。
##
## 只作用于**玩家**子弹（`hostile == false`）：敌弹的拉伸是"看威胁方向"的读法，另有
## 枪族级覆写 `billboard_round`（霰弹已是圆形）。两者互不覆盖。
const PLAYER_BULLET_ICON_ROUND := true

## 玩家圆形子弹图标的额外线性尺寸倍率（2026-12-22 主人：「子弹放大30%」）。
## 只乘玩家子弹的 billboard 图标短径与轮廓，不改碰撞半径、弹道、射程或敌弹。
const PLAYER_BULLET_ICON_VISUAL_SCALE := 1.30

## 玩家命运卡附魔子弹的飞行外观（2026-12-22 主人：「我说的是被命运卡附魔的子弹
## 不要用这些圆形的，也改成普通子弹的样式，功能不同而已。」）。
## true = 玩家附魔子弹沿用同弹种无附魔时的普通子弹飞行外观（标准手枪仍是梭形、
##        其它枪仍是普通圆弹；无属性标记、无属性混色、无独立附魔灯/飞行附件）；
##        附魔功能（元素、连锁、追踪、返航、反弹等）与命中反馈不变。
## false = 恢复 2026-11-18～2026-12-22 的附魔混色、图标标记与独立附魔灯。
## 敌弹（hostile）不读取本开关，保持原样。
const PLAYER_ENCHANT_BULLET_PLAIN_STYLE := true

const ROOM_TYPES_WITH_HOSTILES: Array[String] = [
	"COMBAT",
	"ELITE",
	"BOSS",
	"TRAP",
	"BASEMENT",
	"STORAGE",
	"SCAVENGE",
]

## Boss 房型。Boss 的**出场与结算**归生成工具：`BossContentCatalog` 是首领名册，
## `MonsterInjector._generate_boss` / `EnemyAvatar3D` 是装配端。设计源只做两件事：
##   ① 声明本房是 Boss 房（`role: "boss"` / `content_type: "BOSS"`）；
##   ② **可选**地用 `boss_content_id` 指定本房出场的是名册里的哪一个首领。
## 设计源**不参与编成**（不写波次/数量/技能袋/竞技场）——那些由名册条目决定。
const BOSS_ROOM_TYPE := "BOSS"

## Boss 房角色名。`FloorPlanGenerator._assign_content_types_data_driven` 依据它把房间
## **钉成** `type = "BOSS"`，所以 role 与 content_type 是同一件事的两种写法，都要认。
const BOSS_ROOM_ROLE := "boss"

## 事件房型。**不在** `ROOM_TYPES_WITH_HOSTILES` 里 —— 它走事件终端、不参与公式刷怪。
## 但**显式摆了触发盒**（`spawn_placements` 非空）时，本房变成「事件 + 战斗」双职房：
## 事件终端照常保留，同时按盒出波（业主裁定 2026-09-26，远征01 room_09）。
const EVENT_ROOM_TYPE := "EVENT"


## 房间级刷怪计划能否写在该房型上 —— **唯一口径**。
## 消费方共两处，都必须走本函数，禁止各自复刻列表（否则会出现两套口径互相冲突）：
##   ① `LevelPlanValidator._validate_enemy_spawn_plan` —— 静态校验，写错即报错；
##   ② `Dungeon3D._authored_spawn_waves` —— 运行时兜底，数据绕过校验也不接管。
## 判据 = 会刷怪的房型（否则永不调用刷怪入口，写了等于静默失效）且不是 BOSS。
## 为什么 BOSS 房必须排除：`_authored_spawn_waves` 会先于 `match room.room_type` 返回，
## boss + elite 整段被跳过，表现为「Boss 房没有 Boss」并可能锁死下楼门。
static func is_spawn_plan_authorable_room(content_type: String) -> bool:
	return (
		ROOM_TYPES_WITH_HOSTILES.has(content_type)
		and content_type != BOSS_ROOM_TYPE
	)


## 本房是不是 Boss 房 —— **唯一口径**，两个消费方都必须走本函数：
##   ① `LevelPlanValidator._validate_enemy_spawn_plan`（Boss 房禁写刷怪计划）；
##   ② `LevelPlanValidator._validate_boss_content_id`（只有 Boss 房可指派首领身份）。
## 为什么 content_type 与 role 都要看：`FloorPlanGenerator._assign_content_types_data_driven`
## 会把 `role == "boss"` 的房间**钉成** `type = "BOSS"`（玩法不变量），因此即便设计源
## 没显式写 content_type，运行时它照样是 Boss 房 —— 只看 content_type 会让这种房间
## 绕过静态校验（运行时兜底虽在，但报错点应当前移，别让作者靠猜）。
## 禁止在别处复刻这条判据。
static func is_boss_room(content_type: String, role: String) -> bool:
	return content_type == BOSS_ROOM_TYPE or role == BOSS_ROOM_ROLE


## 触发盒刷怪（`docs/v0.1/design/触发器刷怪设计.md`）下的「本房型**是否可以摆触发盒**」
## —— **唯一口径**。判据 = 「会刷怪的房型」＋「事件房」。**不排除 BOSS**：触发盒是唯一
## 刷怪机制，Boss 房也用自己的盒子（`box_boss_arena`）出怪。
##
## 为什么把 EVENT 纳进来（业主裁定 2026-09-26）：事件房默认走事件终端、不刷怪，但只要
## **显式摆了触发盒**就允许它有战斗（远征01 room_09）。⚠️ EVENT 只进了**本判据**、**没有**
## 进 `ROOM_TYPES_WITH_HOSTILES` —— 后者是**公式刷怪**的入口门（`Dungeon3D := HOSTILE_ROOM_TYPES`）；
## 若把 EVENT 塞进去，无盒的程序化事件房会掉进通用 `_:` 分支刷随机怪（塔楼 / 主题池会被误伤）。
##
## 消费方：
##   ① `LevelPlanValidator._validate_spawn_boxes` —— 不在本判据里的房型摆盒即报错。
## ⚠️ 与「**必须**摆盒」的判据不同：`spawn_boxes_only` 层只对**真敌对房**
## （`ROOM_TYPES_WITH_HOSTILES`）强制要求盒子，EVENT 房**可以没有盒子**（保持纯事件房）。
## `authored_layout_peaceful`（和平区）由调用方另行排除，不写进本判据。
static func room_type_uses_spawn_boxes(content_type: String) -> bool:
	return (
		ROOM_TYPES_WITH_HOSTILES.has(content_type)
		or content_type == EVENT_ROOM_TYPE
	)


static func scene_exists(scene_path: String) -> bool:
	return not scene_path.is_empty() and ResourceLoader.exists(scene_path, "PackedScene")
