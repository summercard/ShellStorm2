class_name TreasureChest3D
extends Area3D
## 宝箱（《挺进地牢》风格）。玩家靠近按 E 开启。
##
## **本类只做表现与交互协议，绝不自己发奖励。**
## 开箱后发 `open_requested` 信号，由 `Dungeon3D._on_chest_open_requested()` 统一处理
## 宝箱只提供开箱表现与配置；奖励由 `ChestRewardService` 解析，命运卡掉落物由
## 后续统一拾取交互处理。箱子本身不直接发放奖励，也不直接弹出购买界面：
##   · 奖励解析与命运卡事务保持在各自的单一所有者内；
##   · 探针可以在不建整个地牢的前提下验证开箱配置与结果。
##
## 与 `RoomFurniture3D`（搜索容器）的区别：
##   · 家具是「搜索」，可以搜索多次无关紧要；宝箱是「开启」，**只能开一次**；
##   · 家具掉落走 `scavenge_*` 池，宝箱走品质池且必定多件；
##   · 宝箱开箱会生成由统一掉落链处理的物品与命运卡掉落物，家具不会。
## 因此不复用家具类，避免给它塞一堆 `if is_chest` 分支。
##
## **宝箱不再需要房间钥匙**（业主 2026-11-05：「开启方式是直接开启，不需要使用钥匙」）。
## 曾有 `requires_key` 字段与 `treasure_chests.requires_key` 配置，两者已一并删除 ——
## 不要为了兼容旧存档把字段加回来。若将来某个关卡真的要恢复锁箱，必须
## 「关卡数据 + 生成器 + 本类 + 交互文案」四处一起加，并留下会失败的断言；
## 只在本类塞一个字段会得到「提示要钥匙、开箱却不扣」的假锁。

## 开箱成功时发。`Dungeon3D` 接这个信号做表现与结算；命运卡掉落物由拾取交互认领。
signal open_requested(chest: TreasureChest3D)

## 箱子被**认领**（状态已开、已记进房间账）时发，**不是**动画播完时。
## 与 `open_animation_finished` 分开的理由见 `commit_opened()`：记账必须早于动画，
## 否则动画途中退出/切房会让这只箱子「没开过」，读档回来可以再开一次白嫖。
signal opened(chest: TreasureChest3D)

## 「砰」那一帧发。掉落物落地与弹窗的时机以它为锚，视觉上才和盖子弹开同步。
signal burst(chest: TreasureChest3D)

## 整套开箱动画（抖动 → 蓄力 → 砰 → 余韵）播完时发。
## 探针与真实渲染验收用它判断「视觉上真的开了」，不要用 `opened`。
signal open_animation_finished(chest: TreasureChest3D)

## 开箱动画阶段。**不要用一串布尔拼状态** —— 布尔拼状态没法回答「现在到哪一段了」，
## 探针也就只能验证"开没开"，验证不了"有没有前置过渡"。
enum OpenPhase { CLOSED, SHAKING, CHARGING, BURSTING, SETTLING, OPENED }

const CHEST_DIMENSIONS := Vector3(1.28, 1.02, 0.92)

# —— 开箱动画时间轴（业主 2026-11-05：要前置与后置，不许突然打开）——
#
#   0.00 ─ 0.42  抖动两下（±3.8°，四个半周期）
#   0.42 ─ 0.47  回正 0.05s（`SHAKE_RECENTER_SECONDS`）
#   0.47 ─ 0.59  蓄力：箱体下压、盖子反压 +3°，场子静下来
#   0.59         砰：盖子过冲到 -122° 再回 -104°、箱体上跳、内部光爆、音效
#               （= `OPEN_BURST_DELAY_SECONDS` 0.42+0.05+0.12；**别再写 0.54**，
#                 漏算回正那 0.05s 会让掉落比爆点早一帧出现）
#   0.59 ─ 0.97  余韵：落回、光回落、箱体压暗（`BURST_SECONDS + SETTLE_SECONDS` = 0.38）
#
# 抖动 0.42s 的取值理由：一个半周期 0.105s ≈ 人的「抖」觉阈值上限，
# 再快就成了高频嗡嗡（像在发信号），再慢就像在摇晃而不是被按住。
const SHAKE_SECONDS := 0.42
const SHAKE_RECENTER_SECONDS := 0.05
const CHARGE_SECONDS := 0.12
const BURST_SECONDS := 0.14
const SETTLE_SECONDS := 0.24
const OPEN_CLIP := &"open"
## 内部发光面在爆点的亮度峰值（常亮时 3.2）。
const GLOW_BURST_ENERGY := 7.0
const GLOW_IDLE_ENERGY := 3.2
## 掉落调度与骨骼开箱共用的节拍。整段时长略长于 60 fps 的剪辑末键。
const OPEN_BURST_DELAY_SECONDS := SHAKE_SECONDS + SHAKE_RECENTER_SECONDS + CHARGE_SECONDS
const OPEN_END_SECONDS := OPEN_BURST_DELAY_SECONDS + BURST_SECONDS + SETTLE_SECONDS
const OPEN_GLOW_RISE_SECONDS := 0.05
## 不交接箱体的兼容分支保留原收箱时限。正式拟态由 ChestMimicCombat3D 播完变形。
const LEGACY_MIMIC_VANISH_SECONDS := 0.74
## 品质 → 描边色。与 `Dungeon3D.FATE_RARITIES` 同序（common/uncommon/rare/epic/legendary），
## 但只用到前四档：宝箱品质在原作里是「棕/蓝/绿/红/黑」，不是五档品质。
const QUALITY_COLORS := {
	"common": Color(0.96, 0.28, 0.12),
	"uncommon": Color(0.98, 0.34, 0.10),
	"rare": Color(0.82, 0.20, 0.86),
	"epic": Color(1.00, 0.48, 0.08),
}
## —— 「出现」特效（业主 2026-11-09：「宝箱出来的时候不要很突兀」）——
#
# 用 FX01-35 `VFX-TELEPORT-IN-3D`（环 0.15 → 1.50 向外炸开、7 根竖丝向上冒出、0.26s），
# **不是**救援箱消失用的那一件 FX01-34 OUT。两者是同一个脚本（`VfxTeleport3D`，
# `mode = out|in`）的配对：OUT 的环向内收拢，播在「凭空出现」上读作「被吸走」，
# 语义正好反了 —— 复用它的颜色和几何可以，复用它的曲线不行。
const APPEAR_FX_ASSET := VfxPool3D.FX01_TELEPORT_IN
## 尺寸 2.0 = 救援箱消失那档 1.6 × 1.25。
## 1.6 只是「把箱子包住」（箱体宽 1.28 m、碰撞 1.45 m）；出现时环要超出箱子一圈，
## 才能先把视线拽过去。再大（≥2.6）会盖到隔壁家具的交互圆点。
const APPEAR_FX_SIZE := 2.0
const CLOSED_PROMPT_TEXT := "[E] 开启宝箱"
## 暖金色。不按品质分色：出现特效回答「这里有只箱子」，品质由箱边描边色回答，
## 两件事挤同一束光会让高级箱在远处也读不出档次。
const APPEAR_FX_COLOR := Color(1.00, 0.78, 0.32)
## 贴地抬 0.05 m。IN 的地面环本来就躺在地板上，贴零会和地板 z-fighting 出锯齿边。
const APPEAR_FX_LIFT_M := 0.05

## —— 宝箱自带地面光（业主 2026-11-09：「宝箱在里头根本看不见」）——
#
# 挂在 `_visual_root` 下面，**跟着模型走**，不是场景里另摆一盏固定灯：
# 同一只箱子的视觉、碰撞、开箱动画都在本节点上，灯跑到别处就会出现
# 「光在箱子外一米」这种一眼假的画面。
#
# 参照 `FateCardDropPickup3D.FateCardGlow`（同类"地上掉落物局部光"）：OmniLight3D、
# `shadow_enabled = false`、低能量小半径。**阴影必须关** —— 2026-11-08 帧时归因那条教训：
# 27 盏灯里 24 盏 `light_energy == 0` 却仍每帧渲一张完整阴影贴图，纯浪费 35% 帧时。
const LOOT_LIGHT_COLOR := Color(1.00, 0.87, 0.64)
## 1.1 略低于命运卡的 1.25：那只卡是**唯一**要抢注意力的东西，宝箱房里可能同时有 1~3 只，
## 逐只都按 1.25 打会在房间中央堆出一块过曝的白斑。
const LOOT_LIGHT_ENERGY := 1.1
## range 3.0 的推导：灯高 = 箱体 1.02 + 0.45 = 1.47 m，斜照到 1.0 m 外的地板边缘
## 距离 √(1.47² + 1.0²) ≈ 1.78 m；3.0 给出约 2.6 m 半径的地面光斑 ——
## 暗处能认出"那儿有东西"，又不越过 5 m 房间网格去打亮隔壁家具。
const LOOT_LIGHT_RANGE := 3.0
## 灯高偏移（在箱体高之上再抬 0.45）。低于 0.3 会把箱盖木纹打爆成一片白，
## 高于 0.6 又够不到地面 —— 光斑会缩到只剩箱子脚下一点点。
const LOOT_LIGHT_LIFT := 0.45

## 保留主页面聚光演出的灯光曲线；地面亮区由独立的真实灯照出来。
const CHEST_SPOTLIGHT_HEIGHT_M := 5.2
const CHEST_SPOTLIGHT_ENERGY := 7.0
const CHEST_SPOTLIGHT_RANGE_M := 8.0
const CHEST_SPOTLIGHT_ANGLE := 34.0
## 业主 2026-12-02：「宝箱上方这个锥形的光去掉，其它保留」。
##
## 关的是**锥形光柱**这一个节点（`ChestSpotlightBeam` 圆柱网 + 加法着色器）。它最亮的一段
## 落在地面上方 1.56 m（着色器 `height_ratio` 0.78~0.82 的平台），在箱盖上糊出一根亮柱，
## 与「聚光灯照亮宝箱」的意图重复。顶部聚光、正面补光、箱下真实地面灯**全部保留**。
##
## 用开关而不是删代码：开启/收灯动画按节点名 `get_node_or_null` 取光柱，节点不存在时
## 该段自然跳过，展开曲线无需分叉；将来要回滚只需改这一个布尔。
const CHEST_SPOTLIGHT_BEAM_ENABLED := false
const CHEST_SPOTLIGHT_BEAM_BOTTOM_RADIUS_M := 1.45
const CHEST_SPOTLIGHT_BEAM_APEX_RADIUS_M := 0.09
const CHEST_SPOTLIGHT_BEAM_STRENGTH := 0.230
## 光从上方落下并完成展开，先见光、后见箱。
const CHEST_SPOTLIGHT_APPEAR_DURATION_S := 0.84
const CHEST_SPOTLIGHT_DISMISS_DURATION_S := 0.30
const CHEST_SPOTLIGHT_DISMISS_END_SCALE := 0.04
const NORMAL_CHEST_SPOTLIGHT_COLOR := Color(1.0, 0.78, 0.08)
const ADVANCED_CHEST_SPOTLIGHT_COLOR := Color(0.72, 0.08, 0.16)
const ADVANCED_CHEST_GROUND_LIGHT_COLOR := Color(1.0, 0.27, 0.37)
const SPOTLIGHT_BEAM_SHADER := preload("res://assets/shaders/chest_spotlight_beam.gdshader")
const GROUND_LIGHT_SCENE := preload("res://assets/art/items_weapons/props/reward_chests/runtime/chest_ground_light.tscn")

var _chest_spotlight_stage: Node3D
var _chest_spotlight_tween: Tween
var _chest_spotlight_progress := 0.0

const NORMAL_VISUAL_SCENE: PackedScene = preload(
	"res://assets/art/items_weapons/props/reward_chests/runtime/prp_reward_chest_normal_root_top3d.tscn"
)
const ADVANCED_VISUAL_SCENE: PackedScene = preload(
	"res://assets/art/items_weapons/props/reward_chests/runtime/prp_reward_chest_advanced_root_top3d.tscn"
)

var chest_id := ""
var quality := "common"
## 奖励档位由生成器从 `treasure_chests` 配置逐箱抄下；品质只用于视觉和品质加成。
var chest_tier := "normal"
var reward_pool_id := "loot_floor_1_2"
var drop_count := 1
## 旧 Dungeon3D 读取该属性仅作为兼容探针；新奖励链不再使用它，也不会从配置读取。
var fate_card_per_open: int:
	get:
		return 0
## 这只箱子是不是**拟态**（开箱变怪）。由生成器掷骰后写进 `chest_placements`。
## **箱子自己不知道也管不着结算** —— 它只负责「开箱时表现成被咬了一口再消失」，
## 刷什么怪、掉什么全在 `Dungeon3D`。
var mimic := false
## 拟态变什么怪。同 `chest_placements.mimic_monster_kind`，缺省 `egt_mimic`。
var mimic_monster_kind := "egt_mimic"
## 明确奖励清单（`[{kind:"item", item:{...}}]`，与 `RewardSink` 同一形状）。
##
## 固定奖励模式**不再走 `ChestRewardService` 的池子解析**（见 `Dungeon3D._resolve_chest_grants`）：
## 箱子里装什么由调用方给定。用途只有一个——基地救援箱要把「上一局捞回来的东西」
## 原样还回去，那不是任何一张掉落表能表达的内容。
## 走的是同一条开箱链（认领 → 冻结 → 砰 → 落地 → 房间账），只是奖励来源换成这份清单。
var explicit_grants: Array = []
# 旧固定箱的全部物品退役时，仍是固定箱，不能重新抽奖。
var _explicit_reward_mode := false
## 关卡保底条目（`[{item_id, count, grade?}]`），**在池子掉落之外额外另给**。
##
## 与上面 `explicit_grants` 的区别：`explicit_grants` 会**取代**整只箱子的解析，
## 这里只是往正常奖励后面追加几条确定性的东西。用途（2026-11-09 业主）：
## 远征01 第一或第二个房间里那只箱子，必掉一把最低品质的霰弹枪/步枪 + 100 发通用弹药。
var guaranteed_items: Array = []
## 计划阶段冻结的奖励来源与命运报价元数据；随运行期箱账往返，不在读档时重抽。
var source_room_id := ""
var fate_card_chance := -1.0
var fate_common_offer := false
## 平涂配色。alpha = 0 表示不染，用模型自带色盘（普通/高级箱的现行观感）。
## 非 0 时按 `body_tint` 给身板、`trim_tint` 给箱边，见 `RewardChestVisual3D.apply_flat_tint`。
var body_tint := Color(0, 0, 0, 0)
var trim_tint := Color(0, 0, 0, 0)

var _opened := false
var _open_phase: int = OpenPhase.CLOSED
var _opened_visual_applied := false
var _player_in_range := false
var _visual_model: RewardChestVisual3D
var _visual_root: Node3D
var _prompt: Label3D
var _body_material: StandardMaterial3D
var _trim_material: StandardMaterial3D
var _glow: MeshInstance3D
var _glow_material: StandardMaterial3D
## 宝箱自带地面光。挂在视觉子树的 `ChestVisual` 骨上，跟随侧摇和上跳，隐藏时一起熄灭。
var _loot_light: OmniLight3D
var _collision: CollisionShape3D
var _solid_body: StaticBody3D


static func body_dimensions(tier: String) -> Vector3:
	return Vector3(1.45, 1.18, 1.40) * (1.2 if tier == "advanced" else 1.0)


## 使用胶囊的水平保守投影；玩家站到箱顶也不能触发实体交接。
func body_overlaps_player(actor: Player3D, yaw: float) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(actor.virtual_collision_capsule):
		return false
	var collider := actor.virtual_collision_capsule
	var capsule := collider.shape as CapsuleShape3D
	if capsule == null:
		return false
	var dimensions := body_dimensions(chest_tier)
	var delta := Basis(Vector3.UP, yaw).inverse() * (collider.global_position - global_position)
	var height := capsule.height * collider.global_basis.y.length() * 0.5
	if delta.y + height < 0.0 or delta.y - height > dimensions.y + 0.14:
		return false
	var radius := capsule.radius * maxf(collider.global_basis.x.length(), collider.global_basis.z.length())
	var edge := Vector2(maxf(0.0, absf(delta.x) - dimensions.x * 0.5), maxf(0.0, absf(delta.z) - dimensions.z * 0.5))
	return edge.length() < radius + 0.012
## 只在开箱期间推进；动作姿态归 GLB，时钟、事件与灯光仍归箱子。
var _open_animation_elapsed := 0.0
## 头顶提示牌的淡入淡出句柄。聚焦让位与开箱淡出共用一条 —— 两条 tween 同时写
## `transparency` 时后创建的赢，表现为「牌淡出一半又亮回来」。
var _prompt_tween: Tween


func configure(config: Dictionary) -> void:
	chest_id = str(config.get("id", chest_id))
	quality = str(config.get("quality", quality))
	var configured_tier := str(config.get("chest_tier", chest_tier)).to_lower()
	chest_tier = configured_tier if configured_tier in ["normal", "advanced"] else ("advanced" if quality in ["rare", "epic"] else "normal")
	reward_pool_id = str(config.get("reward_pool_id", reward_pool_id))
	drop_count = maxi(1, int(config.get("drop_count", drop_count)))
	mimic = bool(config.get("mimic", mimic))
	mimic_monster_kind = str(config.get("mimic_monster_kind", mimic_monster_kind))
	var configured_grants := config.get("grants", explicit_grants) as Array
	_explicit_reward_mode = bool(config.get("explicit_reward_mode", _explicit_reward_mode)) or not configured_grants.is_empty()
	explicit_grants = ItemRegistry.without_retired_items(configured_grants).duplicate(true)
	guaranteed_items = ItemRegistry.without_retired_items(config.get("guaranteed_items", guaranteed_items)).duplicate(true)
	source_room_id = str(config.get("source_room_id", source_room_id))
	fate_card_chance = clampf(float(config["fate_card_chance"]), 0.0, 1.0) if config.has("fate_card_chance") else -1.0
	fate_common_offer = bool(config.get("fate_common_offer", false))
	var tint_value: Variant = config.get("body_tint", null)
	if tint_value is Array and (tint_value as Array).size() >= 3:
		var tint: Array = tint_value
		body_tint = Color(float(tint[0]), float(tint[1]), float(tint[2]), float(tint[3]) if tint.size() >= 4 else 1.0)
		trim_tint = body_tint.darkened(0.28)
	var trim_value: Variant = config.get("trim_tint", null)
	if trim_value is Array and (trim_value as Array).size() >= 3:
		var trim: Array = trim_value
		trim_tint = Color(float(trim[0]), float(trim[1]), float(trim[2]), float(trim[3]) if trim.size() >= 4 else 1.0)


## 返回给奖励调度层的最小宝箱配置；不暴露节点状态，也不直接解析奖励。
func get_reward_config() -> Dictionary:
	var config := {
		"id": chest_id,
		"chest_tier": chest_tier,
		"quality": quality,
		"reward_pool_id": reward_pool_id,
		"drop_count": drop_count,
		"mimic": mimic,
		"mimic_monster_kind": mimic_monster_kind,
		"guaranteed_items": guaranteed_items.duplicate(true),
		"source_room_id": source_room_id,
		"fate_common_offer": fate_common_offer,
	}
	if fate_card_chance >= 0.0:
		config["fate_card_chance"] = fate_card_chance
	return config


## 固定奖励的副本；是否走池子解析由 has_explicit_grants() 判定。
func get_explicit_grants() -> Array:
	return explicit_grants.duplicate(true)


func has_explicit_grants() -> bool:
	return _explicit_reward_mode or not explicit_grants.is_empty()


func _ready() -> void:
	add_to_group("treasure_chest_3d")
	# 交互系统靠这个组发现可交互物（`PlayerInteractionController3D._refresh_focused_candidate`）。
	add_to_group(PlayerInteractionController3D.PROVIDER_GROUP)
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	set_process(false)
	_build_visual()
	if _opened:
		if mimic:
			_vanish_for_mimic()
		else:
			_apply_opened_visual_state()


func _process(delta: float) -> void:
	_open_animation_elapsed = minf(_open_animation_elapsed + delta, OPEN_END_SECONDS)
	if is_instance_valid(_visual_model):
		_visual_model.seek_clip(OPEN_CLIP, _open_animation_elapsed)
	if _open_phase == OpenPhase.SHAKING and _open_animation_elapsed >= SHAKE_SECONDS + SHAKE_RECENTER_SECONDS:
		_open_phase = OpenPhase.CHARGING
	if _open_phase == OpenPhase.CHARGING and _open_animation_elapsed >= OPEN_BURST_DELAY_SECONDS:
		_fire_burst()
	if _open_phase not in [OpenPhase.BURSTING, OpenPhase.SETTLING]:
		return
	var since_burst := _open_animation_elapsed - OPEN_BURST_DELAY_SECONDS
	if _glow_material != null:
		if since_burst <= OPEN_GLOW_RISE_SECONDS:
			_glow_material.emission_energy_multiplier = lerpf(GLOW_IDLE_ENERGY, GLOW_BURST_ENERGY, since_burst / OPEN_GLOW_RISE_SECONDS)
		else:
			var fade := clampf((since_burst - OPEN_GLOW_RISE_SECONDS) / SETTLE_SECONDS, 0.0, 1.0)
			_glow_material.emission_energy_multiplier = lerpf(GLOW_BURST_ENERGY, GLOW_IDLE_ENERGY, fade)
	if since_burst >= BURST_SECONDS:
		_open_phase = OpenPhase.SETTLING
	if _open_animation_elapsed >= OPEN_END_SECONDS:
		_finish_open_sequence()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player_3d"):
		_player_in_range = true


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player_3d"):
		_player_in_range = false


# ---------------------------------------------------------------------------
# 交互协议（`PlayerInteractionController3D` 的约定）
# ---------------------------------------------------------------------------

func get_interaction_candidate(_player: Player3D) -> Dictionary:
	if _opened or not _player_in_range:
		return {}
	return {
		"available": true,
		"interaction_id": "treasure_chest:%s:%d" % [chest_id, get_instance_id()],
		"position": global_position,
		# 60 > 家具的 40：宝箱与家具挨着时优先开箱（玩家一定是冲着箱子来的）。
		"priority": 60,
		# prompt 仅作为交互控制器内部动作词来源；可见反馈统一由圆点承担。
		"prompt": _prompt_text(),
	}


## 宝箱与椅子、灯、可搜索组件统一：只显示交互圆点，不显示头顶文字。
## `prompt` 仍保留在候选协议里，供交互控制器提取动作词；它不是世界空间文字牌。
func set_interaction_focus(_candidate: Dictionary, _focused: bool) -> void:
	# 保留协议入口，避免交互控制器为宝箱分叉。
	pass
	pass


## 提示牌的显示/收起。开箱后恒为收起：`_opened` 一旦置真，之后任何一次
## 失焦回调都不许把牌子亮回来（玩家会看到一只已开的箱子头顶又冒出「开启宝箱」）。
func _set_prompt_shown(shown: bool) -> void:
	if _prompt == null:
		return
	if _opened:
		shown = false
	if _prompt_tween != null and _prompt_tween.is_valid():
		_prompt_tween.kill()
	_prompt_tween = null
	if shown:
		_prompt.visible = true
	var fade := create_tween()
	fade.tween_property(_prompt, "transparency", 0.0 if shown else 1.0, 0.10)
	if not shown:
		fade.tween_callback(func() -> void:
			if _prompt != null:
				_prompt.visible = false
		)
	_prompt_tween = fade


## 播一次「宝箱出现」特效。**由生成方决定播不播**，箱子自己不判断该不该出现：
##   · 关卡里数据摆位的箱子首次装配 ⇒ 播（`DungeonRoom3D._build_treasure_chests()`）；
##   · 清房 / Boss 阵亡掉的那只        ⇒ 播（`DungeonRoom3D.spawn_runtime_chest()`）；
##   · 流送走远再回来按账重建          ⇒ 不播（那不是"出现"，是"还在"）；
##   · 基地救援箱                      ⇒ 不播（那时玩家正趴着听绿苔说话，金光会抢戏）。
func play_appear_effect() -> void:
	if _opened or not is_inside_tree():
		return
	VfxPool.acquire(
		StringName(APPEAR_FX_ASSET),
		global_position + Vector3.UP * APPEAR_FX_LIFT_M,
		APPEAR_FX_COLOR,
		APPEAR_FX_SIZE
	)


func perform_interaction(_player: Player3D, _candidate: Dictionary) -> bool:
	if _opened or not _player_in_range:
		return false
	# ⚠ **这里不置 `_opened`**。开箱结算由 `Dungeon3D` 负责，
	# 由它回调 `commit_opened()` 收口状态。先置位再结算，一旦结算抛错就会出现
	# 「箱子已经开了、地上什么也没有」的假成功。
	open_requested.emit(self)
	return true


func get_interaction_dot_anchor() -> Vector3:
	return global_position + Vector3.UP * (CHEST_DIMENSIONS.y + 0.62)


func is_interaction_dot_visible() -> bool:
	return not _opened


func get_interaction_progress() -> Dictionary:
	# 开箱是瞬发（不像家具要读条），不画进度环。
	return {"active": false, "progress": 0.0}


func _prompt_text() -> String:
	if _opened:
		return "已开启"
	return CLOSED_PROMPT_TEXT


# ---------------------------------------------------------------------------
# 状态收口（由 Dungeon3D 调用）
# ---------------------------------------------------------------------------

## 认领这只箱子并开播动画。**幂等** —— 重复调用不会重播（`_opened` 早退）。
##
## 拆成「状态收口」与「视觉序列」两件事，顺序是刻意的：
##   ① 先置 `_opened` 与动画阶段 —— 在**同一个同步块**里落到 SHAKING，再发 `opened`。
##      任何监听方（房间记账、探针）读到的都是「已认领且正在播」这一致状态，
##      不会出现「收到了已开信号、但阶段还是闭合」的空窗；
##   ② 再播 `_play_open_sequence()` —— 抖动 → 蓄力 → 砰 → 余韵。
##
## ⚠ **不要改成「播完动画再记账」**：动画还有 0.9s，玩家在途中退出/切房/读档就会
## 让这只箱子回到未开状态，回来能再开一次白嫖。
func commit_opened() -> void:
	if _opened:
		return
	_opened = true
	_player_in_range = false
	_open_phase = OpenPhase.SHAKING
	opened.emit(self)
	# 先通知房间记账，再发任何视觉事件。减少动效也遵守这个顺序。
	_play_open_sequence()


## 「砰」距按下 E 的秒数。`Dungeon3D` 用它把掉落物落地对齐到盖子弹开那一帧。
## 硬编码在调用方是最容易漂的一种耦合 —— 改了抖动时长，掉落就会先于箱子出现。
##
## 减少动效时返回 0：那时箱子在 `commit_opened()` 当帧就落到终态，
## 再让掉落等 0.59s 会变成「箱子早开了、东西半天不出来」。
func get_open_burst_delay() -> float:
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		return 0.0
	return OPEN_BURST_DELAY_SECONDS


func get_open_phase() -> int:
	return _open_phase


func is_open_animation_done() -> bool:
	return _open_phase == OpenPhase.OPENED


# ---------------------------------------------------------------------------
# 开箱动画：抖动 → 蓄力 → 砰 → 余韵
# ---------------------------------------------------------------------------

func _play_open_sequence() -> void:
	if _open_phase != OpenPhase.SHAKING:
		return
	if not is_instance_valid(_visual_model):
		_open_phase = OpenPhase.OPENED
		_apply_opened_visual_state()
		call_deferred("_emit_open_animation_finished")
		return
	if _visual_model.play_clip(OPEN_CLIP) <= OPEN_BURST_DELAY_SECONDS:
		# 不让显示资源失效卡住已经认领的奖励，也不重启旧节点动画。
		push_error("宝箱缺少可用的骨骼开箱剪辑：%s" % chest_id)
	if _visual_root != null:
		_visual_root.show()
	if bool(ProjectSettings.get_setting("accessibility/reduce_motion", false)):
		_open_phase = OpenPhase.CHARGING
		_apply_opened_visual_state()
		_fire_burst()
		_open_phase = OpenPhase.OPENED
		call_deferred("_emit_open_animation_finished")
		return
	_fade_prompt_out()
	_open_animation_elapsed = 0.0
	set_process(true)


func _play_open_sfx(volume_db: float) -> void:
	if AudioManager != null:
		AudioManager.play_sfx("container_open", volume_db)


## 与骨骼弹盖共用爆点；本体姿势不由回调写入。
func _fire_burst() -> void:
	_open_phase = OpenPhase.BURSTING
	_dismiss_chest_spotlight()
	if _glow != null:
		_glow.show()
	_play_open_sfx(-1.0)
	burst.emit(self)


func _finish_open_sequence() -> void:
	set_process(false)
	_open_phase = OpenPhase.OPENED
	_apply_opened_visual_state()
	open_animation_finished.emit(self)


func _emit_open_animation_finished() -> void:
	if is_instance_valid(self):
		open_animation_finished.emit(self)


## 已开的**视觉终态**。三条路径共用：动画余韵收尾、读档恢复、裸箱子降级。
## 把它单独提出来的原因：这三处任何一处写法不同，就会出现「读档回来的箱子和现开的箱子长得不一样」。
func _apply_opened_visual_state() -> void:
	# 幂等：`darkened()` 连做两次会把箱子压成黑块。三条调用路径里读档恢复可能被
	# 重建流程重放一次，靠这个闸挡住。
	if _opened_visual_applied or not is_node_ready():
		return
	_opened_visual_applied = true
	if _prompt != null:
		# 读档恢复/裸箱子降级不走 `_fade_prompt_out()`，但可能有一条聚焦让位的 tween
		# 还在跑（`transparency` 0 → 1 的淡出）。不掐掉它，之后任何一次重播都会闪一下。
		if _prompt_tween != null and _prompt_tween.is_valid():
			_prompt_tween.kill()
		_prompt_tween = null
		_prompt.transparency = 1.0
		_prompt.visible = false
	if _body_material != null:
		_body_material.albedo_color = _body_material.albedo_color.darkened(0.22)
	if _trim_material != null:
		_trim_material.emission_energy_multiplier = 0.15
	if _glow != null:
		_glow.visible = true
	if _glow_material != null:
		_glow_material.emission_energy_multiplier = GLOW_IDLE_ENERGY
	if _visual_root != null:
		_visual_root.visible = true
	if is_instance_valid(_visual_model):
		_visual_model.seek_clip(OPEN_CLIP, OPEN_END_SECONDS)
		if _visual_model.animation_player != null:
			_visual_model.animation_player.pause()
	if _collision != null:
		_collision.set_deferred("disabled", true)


func _fade_prompt_out() -> void:
	if _prompt == null:
		return
	# Label3D 只能靠 `transparency` 淡出（同 GroundLootPickup3D 的口径）：描边不吃 modulate 的 alpha。
	# 句柄与 `_set_prompt_shown()` 共用：聚焦让位的淡入还没走完就按了 E，
	# 这里必须先掐掉它，否则牌子会在淡出途中被另一条 tween 拉回透明（闪一下）。
	if _prompt_tween != null and _prompt_tween.is_valid():
		_prompt_tween.kill()
	var fade := create_tween()
	fade.tween_property(_prompt, "transparency", 1.0, 0.12)
	fade.tween_callback(func() -> void:
		if _prompt != null:
			_prompt.visible = false
	)
	_prompt_tween = fade


## 存档恢复 / 探针构造已开状态的箱子。不做动画，直接落到终态。
func restore_opened_state(opened_state: bool) -> void:
	if not opened_state:
		return
	_opened = true
	_player_in_range = false
	_open_phase = OpenPhase.OPENED
	set_process(false)
	_clear_chest_spotlight()
	_apply_opened_visual_state()


func is_opened() -> bool:
	return _opened


# ---------------------------------------------------------------------------
# 拟态（开箱变怪）
# ---------------------------------------------------------------------------

## 打开一只**拟态**箱子：抖动 → 咬开 → 整体消失。
##
## 为什么不复用 `commit_opened()`：那条路径的语义是「箱子开了、里面有东西」——
## 盖子缓慢上翻、内部发光面亮起、提示牌写「已开启」。拟态正相反：**箱子吞掉了箱内的东西**，
## 玩家该看到的是「这箱子不是箱子」，而不是一盏温柔的奖励灯。
##
## 本函数**不发奖励、不刷怪**：怪由 `Dungeon3D` 生成，物资也在 `Dungeon3D` 那边挂到怪身上。
## 箱子只把「我没了」这件事演完，然后消失 —— 否则怪会跟箱子叠在同一个位置互相遮挡。
func commit_mimic_reveal(handoff := false) -> RewardChestVisual3D:
	if handoff:
		if _opened:
			return null
		_opened = true
		_open_phase = OpenPhase.OPENED
		_player_in_range = false
		_dismiss_chest_spotlight()
		if is_instance_valid(_loot_light):
			_loot_light.hide()
			_loot_light.queue_free()
		_vanish_for_mimic()
		var model := _visual_model
		_visual_model = null
		_visual_root = null
		_glow = null
		opened.emit(self)
		return model
	_play_legacy_mimic_reveal()
	return null


func _play_legacy_mimic_reveal() -> void:
	if _opened:
		return
	_opened = true
	_dismiss_chest_spotlight()
	_open_phase = OpenPhase.OPENED
	_player_in_range = false
	if _prompt != null:
		_prompt.visible = false
	if _visual_model != null:
		_visual_model.set_visual_visible(true)
		_visual_model.play_clip(&"mimic_transform", false)
	_play_open_sfx(-2.0)
	opened.emit(self)
	var vanish := create_tween()
	vanish.tween_interval(LEGACY_MIMIC_VANISH_SECONDS)
	vanish.tween_callback(_vanish_for_mimic)


## 拟态的终态：视觉与碰撞一起收掉。
## 只藏视觉不关碰撞，会在房间里留一块看不见的挡路石头（玩家会以为是 bug）。
func _vanish_for_mimic() -> void:
	set_process(false)
	if is_instance_valid(_visual_model) and _visual_model.animation_player != null:
		_visual_model.animation_player.pause()
	if _visual_root != null:
		_visual_root.visible = false
	if _collision != null:
		_collision.set_deferred("disabled", true)
	if is_instance_valid(_solid_body):
		_solid_body.collision_layer = 0
		_solid_body.queue_free()
		_solid_body = null
	set_deferred("monitoring", false)
	if _prompt != null:
		_prompt.visible = false


## detail 重建 / 读档回灌已"咬过"的拟态箱：直接落到终态，不重播抖动。
func restore_mimic_state() -> void:
	_opened = true
	_open_phase = OpenPhase.OPENED
	_player_in_range = false
	_clear_chest_spotlight()
	_vanish_for_mimic()


## 演出用：整只消失（视觉、碰撞、交互一起收掉），不重播任何动画。
##
## 与拟态终态是同一套收尾（`_vanish_for_mimic`）：只藏视觉不关碰撞，会在场上留一块
## 看不见的挡路石头。调用方负责在同帧播离场特效 —— 箱子本身不认识 VFX。
func despawn() -> void:
	_opened = true
	_open_phase = OpenPhase.OPENED
	_player_in_range = false
	_vanish_for_mimic()


## 品质 → 掉落品质加成档数。`Dungeon3D._apply_fate_item_quality()` 吃这个值。
## 宝箱品质在原作里是「棕/蓝/绿/红/黑」五档，我们映射到 4 档品质加成（0~3）。
func quality_tier() -> int:
	match quality:
		"uncommon":
			return 1
		"rare":
			return 2
		"epic":
			return 3
		_:
			return 0


func get_save_data() -> Dictionary:
	var snapshot := get_reward_config()
	snapshot["opened"] = _opened
	snapshot["grants"] = explicit_grants.duplicate(true)
	if has_explicit_grants():
		snapshot["explicit_reward_mode"] = true
	snapshot["body_tint"] = [body_tint.r, body_tint.g, body_tint.b, body_tint.a]
	snapshot["trim_tint"] = [trim_tint.r, trim_tint.g, trim_tint.b, trim_tint.a]
	return snapshot


func from_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	var config := snapshot.duplicate(true)
	config["id"] = str(snapshot.get("chest_id", snapshot.get("id", chest_id)))
	config["source_room_id"] = str(snapshot.get("source_room_id", ""))
	config["guaranteed_items"] = (snapshot.get("guaranteed_items", []) as Array).duplicate(true)
	config["grants"] = (snapshot.get("grants", []) as Array).duplicate(true)
	configure(config)
	if bool(snapshot.get("mimic", false)) and bool(snapshot.get("opened", false)):
		restore_mimic_state()
	elif bool(snapshot.get("opened", false)):
		restore_opened_state(true)


func get_chest_snapshot() -> Dictionary:
	return {
		"chest_id": chest_id,
		"source_room_id": source_room_id,
		"quality": quality,
		"opened": _opened,
		# 动画阶段：0 闭合 / 1 抖动 / 2 蓄力 / 3 砰 / 4 余韵 / 5 已开。
		# 快照必须带上它 —— 只报 `opened` 的话，「按下 E 后有没有前置过渡」在探针里不可见。
		"open_phase": _open_phase,
		"open_phase_name": OpenPhase.keys()[_open_phase] if _open_phase >= 0 and _open_phase < OpenPhase.size() else "",
		"open_animation_done": is_open_animation_done(),
		"burst_delay_seconds": OPEN_BURST_DELAY_SECONDS,
		"mimic": mimic,
		"fate_card_chance": fate_card_chance,
		"fate_common_offer": fate_common_offer,
		"guaranteed_items": guaranteed_items.duplicate(true),
		"visual_visible": _visual_root.visible if _visual_root != null else false,
		"collision_disabled": _collision.disabled if _collision != null else false,
		"prompt": _prompt.text if _prompt != null else "",
		"dot_visible": is_interaction_dot_visible(),
		"lid_open_deg": _visual_model.lid_open_degrees() if _visual_model != null else 0.0,
		# 明确奖励清单：箱子里装的是调用方给的那几件，不是池子抽的。
		"has_explicit_grants": has_explicit_grants(),
		"explicit_grant_count": explicit_grants.size(),
		# 外观：浅灰箱的判据是「身板材质真的没绑色盘贴图、albedo 就是那个灰」，
		# 只比配置值会放过"配置写了但没生效"的情况。
		"body_tint": body_tint,
		"body_has_palette_texture": (
			_body_material != null and _body_material.albedo_texture != null
		),
		"body_albedo_color": (
			_body_material.albedo_color if _body_material != null else Color.BLACK
		),
	}


# ---------------------------------------------------------------------------
# 视觉（程序化，不依赖美术资产）
# ---------------------------------------------------------------------------

func _build_visual() -> void:
	# 宝箱模型档位只由 chest_tier 决定：普通房清怪掉落即使品质掷到 rare/epic，
	# 仍然是普通黄色箱；只有 Boss 配置显式给 advanced，才使用高级酒红箱。
	var trim_color: Color = ADVANCED_CHEST_SPOTLIGHT_COLOR if chest_tier == "advanced" else NORMAL_CHEST_SPOTLIGHT_COLOR
	var visual_scene := ADVANCED_VISUAL_SCENE if chest_tier == "advanced" else NORMAL_VISUAL_SCENE
	var visual := _take_warmed_model()
	if visual == null:
		visual = visual_scene.instantiate() as RewardChestVisual3D
	if visual == null:
		push_error("奖励宝箱视觉 Prefab 实例化失败")
		return
	if visual.get_parent() == null:
		add_child(visual)
	else:
		visual.reparent(self, false)
	if not visual.is_node_ready():
		visual.refresh_handles()
	_visual_model = visual
	_visual_root = visual.visual_root
	_glow = visual.glow
	_glow_material = visual.glow_material
	_body_material = visual.body_material
	_trim_material = visual.trim_material
	if _visual_root == null:
		_visual_root = visual.get_node_or_null("ImportedModel") as Node3D
	_set_closed_model_appearance(visual, trim_color)
	# 平涂配色放在品质光之后：它会把箱边自发光关掉，浅灰箱不该带任何品质色。
	if body_tint.a > 0.0:
		visual.apply_flat_tint(body_tint, trim_tint if trim_tint.a > 0.0 else body_tint.darkened(0.28))

	_build_loot_light()

	var dimensions := body_dimensions(chest_tier)
	var shape := BoxShape3D.new()
	shape.size = dimensions + Vector3(0.62, 0.30, 0.62)
	_collision = CollisionShape3D.new()
	_collision.position.y = dimensions.y * 0.5
	_collision.shape = shape
	_collision.disabled = true
	add_child(_collision)
	_solid_body = StaticBody3D.new()
	_solid_body.name = "ChestSolidBody"
	_solid_body.collision_layer = 1
	_solid_body.collision_mask = 0
	var solid_shape := BoxShape3D.new()
	solid_shape.size = dimensions
	var solid := CollisionShape3D.new()
	solid.name = "CollisionShape3D"
	solid.position.y = dimensions.y * 0.5
	solid.shape = solid_shape
	_solid_body.add_child(solid)
	add_child(_solid_body)

	var prompt_color := body_tint.lightened(0.55) if body_tint.a > 0.0 else trim_color.lightened(0.3)
	var slot := _warmed_tier_slot()
	_prompt = slot.get_node_or_null("ChestPrompt") as Label3D if slot != null else null
	if _prompt == null:
		_prompt = _make_hidden_prompt(_prompt_text(), prompt_color)
		add_child(_prompt)
	else:
		_prompt.reparent(self, false)
		if _prompt.text != _prompt_text():
			_prompt.text = _prompt_text()
		if _prompt.modulate != prompt_color:
			_prompt.modulate = prompt_color
	_prompt.position = Vector3(0, dimensions.y + 0.62, 0)
	# 先让光落下并完成展开，宝箱模型在光效结束前不显示。
	_visual_root.visible = false
	_collision.disabled = true
	_build_chest_spotlight()


## 光柱和灯同进同出；箱下亮区只用实际照明，不再叠一张贴地圆盘。
func _build_chest_spotlight() -> void:
	if _chest_spotlight_stage != null and is_instance_valid(_chest_spotlight_stage):
		return
	var slot := _warmed_tier_slot()
	if slot != null:
		_chest_spotlight_stage = slot.get_node_or_null("ChestSpotlightStage") as Node3D
	if _chest_spotlight_stage == null:
		_chest_spotlight_stage = _make_spotlight_stage(chest_tier == "advanced")
		add_child(_chest_spotlight_stage)
	else:
		_chest_spotlight_stage.reparent(self, false)
	if body_tint.a > 0.0:
		var floor_light := _chest_spotlight_stage.get_node("ChestGroundLight") as OmniLight3D
		floor_light.light_color = body_tint.lightened(0.5)
	# 在首个可渲染帧之前置零，避免全亮一帧再开始展开。
	_apply_chest_spotlight_progress(0.0)
	call_deferred("_play_chest_spotlight_appear")


static func _make_spotlight_stage(advanced: bool) -> Node3D:
	var color := ADVANCED_CHEST_SPOTLIGHT_COLOR if advanced else NORMAL_CHEST_SPOTLIGHT_COLOR
	var stage := Node3D.new()
	stage.name = "ChestSpotlightStage"
	stage.set_meta("reused_main_entry_spotlight", true)
	if CHEST_SPOTLIGHT_BEAM_ENABLED:
		stage.add_child(_make_spotlight_beam(color))
	_add_spotlight_lamps(stage, color)
	var floor_light := GROUND_LIGHT_SCENE.instantiate() as OmniLight3D
	if advanced:
		floor_light.position.y += 1.416 - 1.18 # 两档均在各自箱盖上方 0.20 m。
		floor_light.light_color = ADVANCED_CHEST_GROUND_LIGHT_COLOR
	floor_light.set_meta("full_energy", floor_light.light_energy)
	stage.add_child(floor_light)
	return stage


static func _add_spotlight_lamps(stage: Node3D, color: Color) -> void:
	var spot := SpotLight3D.new()
	spot.name = "ChestSpotlight"
	spot.light_color = color
	spot.light_energy = CHEST_SPOTLIGHT_ENERGY
	spot.spot_range = CHEST_SPOTLIGHT_RANGE_M
	spot.spot_angle = CHEST_SPOTLIGHT_ANGLE
	spot.spot_angle_attenuation = 1.4
	spot.shadow_enabled = false
	# 与 `chest_ground_light.tscn` 同口径：宝箱的灯一律不进体积雾。
	# 否则 7 能量的聚光会在这条 5.2 m 高度上散出一根真·体积锥，去掉了网格光柱也还剩它。
	spot.light_volumetric_fog_energy = 0.0
	spot.position.y = CHEST_SPOTLIGHT_HEIGHT_M
	spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	stage.add_child(spot)
	var key_light := OmniLight3D.new()
	key_light.name = "ChestSpotlightKeyLight"
	key_light.light_color = color
	key_light.light_energy = 2.0
	key_light.omni_range = 2.6
	key_light.shadow_enabled = false
	stage.add_child(key_light)
	key_light.position = Vector3(0.0, 0.84, 0.72)


func _play_chest_spotlight_appear() -> void:
	if not is_instance_valid(_chest_spotlight_stage):
		return
	# 同帧读档或交接可能已消耗箱子，不得再展开或留下待执行的收灯回调。
	if _opened:
		_clear_chest_spotlight()
		return
	_stop_chest_spotlight_tween()
	_chest_spotlight_tween = create_tween()
	_chest_spotlight_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_chest_spotlight_tween.tween_method(
		_apply_chest_spotlight_progress, 0.0, 1.0, CHEST_SPOTLIGHT_APPEAR_DURATION_S
	)
	_chest_spotlight_tween.tween_callback(_finish_chest_spotlight_appear)


func _finish_chest_spotlight_appear() -> void:
	if _opened:
		return
	if _visual_root != null:
		_visual_root.visible = true
	if _collision != null:
		_collision.disabled = false


## 开灯和收灯只写当前灯组；不把可能随读档、流送或交接释放的节点绑定到 Tween。
func _apply_chest_spotlight_progress(t: float) -> void:
	var stage := _chest_spotlight_stage
	if not is_instance_valid(stage) or stage.is_queued_for_deletion():
		return
	_chest_spotlight_progress = t
	var spread := lerpf(CHEST_SPOTLIGHT_DISMISS_END_SCALE, 1.0, t)
	stage.scale = Vector3(spread, 1.0, spread)
	var spot := stage.get_node_or_null("ChestSpotlight") as SpotLight3D
	if spot != null:
		spot.light_energy = CHEST_SPOTLIGHT_ENERGY * t
	var key := stage.get_node_or_null("ChestSpotlightKeyLight") as OmniLight3D
	if key != null:
		key.light_energy = 2.0 * t
	var beam := stage.get_node_or_null("ChestSpotlightBeam") as MeshInstance3D
	if beam != null:
		# 光柱已按业主口径关闭（`CHEST_SPOTLIGHT_BEAM_ENABLED = false`），正常不会有这个节点；
		# 保留该段是为了开关打开时「光从上方落下」的曲线仍然成立。
		# 光从上方落下：先只留一小段竖向光束，再拉满到箱体。
		var beam_height := lerpf(0.24, 1.0, t)
		beam.scale.y = beam_height
		beam.position.y = CHEST_SPOTLIGHT_HEIGHT_M * beam_height * 0.5
		var mat := beam.material_override as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("beam_strength", CHEST_SPOTLIGHT_BEAM_STRENGTH * t)
	var floor_light := stage.get_node_or_null("ChestGroundLight") as OmniLight3D
	if floor_light != null:
		floor_light.light_energy = float(floor_light.get_meta("full_energy")) * t


static func _make_spotlight_beam(color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = CHEST_SPOTLIGHT_BEAM_APEX_RADIUS_M
	mesh.bottom_radius = CHEST_SPOTLIGHT_BEAM_BOTTOM_RADIUS_M
	mesh.height = CHEST_SPOTLIGHT_HEIGHT_M
	mesh.radial_segments = 48
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := ShaderMaterial.new()
	material.shader = SPOTLIGHT_BEAM_SHADER
	material.set_shader_parameter("beam_color", color)
	material.set_shader_parameter("beam_strength", CHEST_SPOTLIGHT_BEAM_STRENGTH)
	var beam := MeshInstance3D.new()
	beam.name = "ChestSpotlightBeam"
	beam.mesh = mesh
	beam.material_override = material
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position.y = CHEST_SPOTLIGHT_HEIGHT_M * 0.5
	return beam


## 给读条相机看一帧正式材质。读条期间点亮正式灯组，样本隐藏后灯组随之停用。
static func make_render_warmup_sample() -> Node3D:
	var sample := Node3D.new()
	sample.name = "RewardChestWarmVisuals"
	for scene in [NORMAL_VISUAL_SCENE, ADVANCED_VISUAL_SCENE]:
		var slot := Node3D.new()
		slot.name = "normal" if scene == NORMAL_VISUAL_SCENE else "advanced"
		slot.position.x = -1.0 if scene == NORMAL_VISUAL_SCENE else 1.0
		sample.add_child(slot)
		var visual := (scene as PackedScene).instantiate() as RewardChestVisual3D
		var accent := NORMAL_CHEST_SPOTLIGHT_COLOR if scene == NORMAL_VISUAL_SCENE else ADVANCED_CHEST_SPOTLIGHT_COLOR
		visual.ready.connect(_set_closed_model_appearance.bind(visual, accent), CONNECT_ONE_SHOT)
		slot.add_child(visual)
		slot.add_child(_make_spotlight_stage(scene == ADVANCED_VISUAL_SCENE))
		slot.add_child(_make_hidden_prompt(CLOSED_PROMPT_TEXT, accent.lightened(0.3)))
	return sample


static func _make_hidden_prompt(text: String, color: Color) -> Label3D:
	var prompt := Label3D.new()
	prompt.name = "ChestPrompt"
	prompt.text = text
	prompt.modulate = color
	prompt.font_size = 32
	prompt.pixel_size = 0.010
	prompt.outline_size = 0
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.no_depth_test = true
	prompt.visible = false
	return prompt


func _take_warmed_model() -> RewardChestVisual3D:
	var slot := _warmed_tier_slot()
	if slot != null and slot.get_child_count() > 0:
		return slot.get_child(0) as RewardChestVisual3D
	return null


func _warmed_tier_slot() -> Node:
	var ancestor := get_parent()
	while ancestor != null:
		var sample := ancestor.get_node_or_null("RewardChestWarmVisuals")
		if sample != null:
			return sample.get_node_or_null("advanced" if chest_tier == "advanced" else "normal")
		ancestor = ancestor.get_parent()
	return null


static func _set_closed_model_appearance(visual: RewardChestVisual3D, accent: Color) -> void:
	visual.set_quality_accent(accent)
	if visual.glow != null:
		visual.glow.visible = false


func _dismiss_chest_spotlight() -> void:
	if not is_instance_valid(_chest_spotlight_stage):
		return
	_stop_chest_spotlight_tween()
	_chest_spotlight_tween = create_tween()
	_chest_spotlight_tween.tween_method(
		_apply_chest_spotlight_progress, _chest_spotlight_progress, 0.0, CHEST_SPOTLIGHT_DISMISS_DURATION_S
	)
	_chest_spotlight_tween.tween_callback(_finish_chest_spotlight_dismiss)


func _stop_chest_spotlight_tween() -> void:
	if _chest_spotlight_tween != null and _chest_spotlight_tween.is_valid():
		_chest_spotlight_tween.kill()
	_chest_spotlight_tween = null


func _clear_chest_spotlight() -> void:
	_stop_chest_spotlight_tween()
	_finish_chest_spotlight_dismiss()


func _finish_chest_spotlight_dismiss() -> void:
	if is_instance_valid(_chest_spotlight_stage):
		_chest_spotlight_stage.hide()
		_chest_spotlight_stage.queue_free()
	_chest_spotlight_stage = null
	_chest_spotlight_progress = 0.0


## 宝箱自带的地面光。**故意不按品质换色**：它负责近地照明；聚光灯颜色才区分普通/高级。
## 幂等：`_build_visual()` 在探针里可能被重复走到（读档重建），重复建灯会让光叠一倍。
func _build_loot_light() -> void:
	if _loot_light != null and is_instance_valid(_loot_light):
		return
	var light := OmniLight3D.new()
	light.name = "ChestLootLight"
	light.light_color = (
		body_tint.lightened(0.5) if body_tint.a > 0.0 else LOOT_LIGHT_COLOR
	)
	light.light_energy = LOOT_LIGHT_ENERGY
	light.omni_range = LOOT_LIGHT_RANGE
	# 阴影一律关。本作的阴影只给真正改变空间明暗的顶灯/路灯；
	# 掉落物的光只负责"让东西看得见"，不参与照明结构，也不该为它多渲一张阴影贴图。
	light.shadow_enabled = false
	var offset := Vector3(0.0, CHEST_DIMENSIONS.y + LOOT_LIGHT_LIFT, 0.0)
	var pivot := _visual_model.socket_node(&"ChestVisual")
	if pivot != null:
		var rig := _visual_model.skeleton
		var bind := rig.global_transform * rig.get_bone_global_rest(pivot.bone_idx)
		light.position = bind.affine_inverse() * (_visual_root.global_transform * offset)
		pivot.add_child(light)
	else:
		light.position = offset
		_visual_root.add_child(light)
	_loot_light = light
