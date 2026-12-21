class_name EnemyAvatar3D
extends Node3D
## 七类敌人的共用模块化外壳。核心、护甲、附肢和状态特效均为独立组件，
## 运行时只改变组合与材质，避免为每个关卡复制模型。

const COLORS := {
	"fat_zombie03": Color(0.38, 0.43, 0.26),
	"fat_zombie21": Color(0.46, 0.50, 0.30),
	"melee_chaser": Color(0.58, 0.19, 0.12),
	"ranged_caster": Color(0.18, 0.44, 0.50),
	"summoner": Color(0.42, 0.22, 0.52),
	"shielded": Color(0.28, 0.34, 0.30),
	"exploder": Color(0.72, 0.30, 0.08),
	"ambusher": Color(0.14, 0.20, 0.18),
	"boss": Color(0.37, 0.12, 0.09),
	# —— CRT 干扰者及其两种定向召唤：先走现有程序化/正式占位资产，
	# 但保留独立颜色键，避免运行时 ID 静默落回默认小僵尸色。——
	"interferer_a": Color(0.82, 0.10, 0.22),
	"interferer_b": Color(0.12, 0.70, 0.46),
	"interferer_c": Color(0.24, 0.52, 0.92),
	"crt_lasher": Color(0.62, 0.20, 0.14),
	"crt_shooter": Color(0.96, 0.76, 0.16),
	"crt_orb": Color(0.62, 0.34, 0.17),
	# —— 远征03 复刻怪：**这一表只管"与借用基类不同色"的那几只**（2026-10-29）——
	#
	# 规则：颜色 = 它能伤害你的方式。远程族 5 只的身体色**与自己的弹幕色完全一致**
	# （对比 `Enemy3D._egt_projectile_color()`），玩家看怪的颜色就知道要躲什么弹。
	#
	# ⚠ 未在此登记的复刻怪**刻意**沿用基类色，靠 `_rebuild()` 的 `COLORS.get(enemy_kind, …)` 回退：
	#   egt_blobulon / egt_blobuloid / egt_blobulin → melee_chaser 暗红
	#     （分裂体就该长得跟母体一样，变色反而破坏"这是同一只怪炸开的"这层信息）
	#   egt_pinhead → exploder 橙
	#     （它就是标准爆炸怪，橙是这一族的基准色；变异的 nitra/bullat 才换色）
	"egt_bullet_kin": Color(0.20, 0.82, 0.92),
	"egt_bandana_kin": Color(0.36, 0.62, 0.98),
	"egt_veteran_kin": Color(0.98, 0.60, 0.28),
	"egt_red_shotgun": Color(0.92, 0.26, 0.26),
	"egt_blue_shotgun": Color(0.32, 0.52, 0.96),
	"egt_nitra": Color(0.58, 0.68, 0.18),
	"egt_bullat": Color(0.94, 0.80, 0.20),
	# 保险销头**显式写成 exploder 的橙**，而不是靠回退。
	# 理由：回退在数值上等价，但注册一致性探针无法区分「刻意同色」和「忘了登记」——
	# 一旦有人后来改了 exploder 的橙色，pinhead 会静默跟着变，而它是这一族的**基准色**。
	"egt_pinhead": Color(0.72, 0.30, 0.08),
	"egt_gunsinger": Color(0.64, 0.30, 0.82),
	# —— 第二批 21 只（2026-10-29）：全族覆盖，颜色仍守「身体色 = 弹色 = 伤你的方式」——
	# 本表只对**程序化外壳**生效（exploder / summoner 借来的那批）。
	# 借 melee_chaser / ranged_caster / fat_zombie03 的走 FORMAL_MODEL_TINT，原因见 §T3.4。
	# —— 子弹族：青 → 蓝 → 橙 → 玫红 → 紫 ——
	"egt_cardinal": Color(0.86, 0.30, 0.42),
	"egt_hollowpoint": Color(0.66, 0.42, 0.92),
	# —— 霰弹枪族：红 → 金黄 → 深蓝（老兵的金黄＝"必喷"警告色）——
	"egt_veteran_shotgun": Color(0.94, 0.72, 0.10),
	# —— 爆炸族：橙 → 黄绿 → 亮黄 → 红橙 → 紫金（王）——
	"egt_king_bullat": Color(0.62, 0.42, 0.78),
	"egt_grenat": Color(0.90, 0.34, 0.12),
	# —— 冲撞族：青绿 / 青（它们不炸，所以不占用暖色）——
	"egt_shotgat": Color(0.42, 0.78, 0.62),
	"egt_spirat": Color(0.36, 0.86, 0.86),
	# —— 书怪族：米白 / 蓝 / 绿，同血只换色（与弹形一一对应）——
	"egt_bookllet": Color(0.90, 0.88, 0.80),
	"egt_blue_bookllet": Color(0.44, 0.66, 0.98),
	"egt_green_bookllet": Color(0.52, 0.88, 0.48),
	# —— 法术族：淡紫 / 米黄 ——
	"egt_gunjurer": Color(0.72, 0.52, 1.0),
	"egt_gigi": Color(0.96, 0.82, 0.42),
	# —— 触发 / 逃逸族：金（钥匙）→ 青（运气）→ 暗紫 → 棕金（拟态）→ 淡黄 → 蓝紫 ——
	"egt_keybullet_kin": Color(0.98, 0.84, 0.24),
	"egt_chance_kin": Color(0.40, 0.86, 0.90),
	"egt_confirmed": Color(0.56, 0.36, 0.72),
	"egt_mimic": Color(0.70, 0.52, 0.26),
	"egt_gun_fairy": Color(0.98, 0.90, 0.60),
	"egt_gripmaster": Color(0.54, 0.48, 0.92),
	# —— 重型族：灰蓝 / 棕 ——
	"egt_chain_gunner": Color(0.62, 0.68, 0.80),
	"egt_gun_nut": Color(0.66, 0.50, 0.28),
}

## 远征03 复刻怪的**占位资产别名**（2026-10-29）。
##
## 业主指令：先用现有怪物资产把 EGT 第一层的怪做出来，美术后期再换。
## 这张表就是「套入」的**唯一落点** —— 新 kind 在表现层解析成一只已有怪的资产，
## 同时 `enemy_kind` **保留原名**（名字、血条、掉落、诊断仍按新 kind 走）。
##
## ⚠ 不加这张表的后果（本文件里已写过的同类坑）：`configure()` 开头是
## `var known := COLORS.has(kind) ...`，未知 kind 会被**静默降级成 `melee_chaser`** ——
## 表现退化成一只默认怪，日志一个字都不说。新怪种必须在这里登记，否则等于没做。
##
## 键 = 新怪种 ID，值 = 借用哪只怪的表现资产（必须是 `COLORS` 里已有的基类）。
const PROXY_ASSET_KIND := {
	# —— CRT 干扰者与定向召唤：明确借用姿态，不允许未知 ID 静默降级。——
	"interferer_a": "summoner",
	"interferer_b": "summoner",
	"interferer_c": "summoner",
	"crt_lasher": "melee_chaser",
	"crt_shooter": "ranged_caster",
	# —— 远程五兄弟：借保安僵尸（有枪、有射击动作）——
	"egt_bullet_kin": "ranged_caster",
	"egt_bandana_kin": "ranged_caster",
	"egt_veteran_kin": "ranged_caster",
	"egt_red_shotgun": "ranged_caster",
	"egt_blue_shotgun": "ranged_caster",
	# —— 布洛布三阶：借小僵尸（近战扑击动作正好对应接触伤害）——
	"egt_blobulon": "melee_chaser",
	"egt_blobuloid": "melee_chaser",
	"egt_blobulin": "melee_chaser",
	# —— 爆炸/冲撞系：借炸弹果（自爆动作）——
	"egt_pinhead": "exploder",
	"egt_nitra": "exploder",
	"egt_bullat": "exploder",
	# —— 辅助系：借蜂巢怪（原地施法姿态）——
	"egt_gunsinger": "summoner",
	# —— 第二批 21 只（2026-10-29）——
	# 选资产的唯一标准是**姿态对得上**：有枪的借保安僵尸、贴身的借小僵尸、
	# 会炸的借炸弹果、悬浮施法的借蜂巢怪、笨重的借胖子僵尸。
	# ⚠ 这张表是"这套占位会不会静默失效"的开关：漏登记 = 该 kind 在
	# `configure()` 里被判未知、静默降级成小僵尸，日志一个字都不说。
	"egt_cardinal": "ranged_caster",
	"egt_hollowpoint": "ranged_caster",
	"egt_veteran_shotgun": "ranged_caster",
	"egt_confirmed": "ranged_caster",
	"egt_gun_fairy": "ranged_caster",
	"egt_chancebulon": "melee_chaser",
	"egt_keybullet_kin": "melee_chaser",
	"egt_chance_kin": "melee_chaser",
	"egt_king_bullat": "exploder",
	"egt_shotgat": "exploder",
	"egt_grenat": "exploder",
	"egt_spirat": "exploder",
	"egt_bookllet": "summoner",
	"egt_blue_bookllet": "summoner",
	"egt_green_bookllet": "summoner",
	"egt_gunjurer": "summoner",
	"egt_gigi": "summoner",
	"egt_gripmaster": "summoner",
	"egt_mimic": "fat_zombie03",
	"egt_gun_nut": "fat_zombie03",
	"egt_chain_gunner": "fat_zombie03",
}


## 把怪种 ID 解析成**用于查表现资产**的基类。
## 未登记别名的 kind 原样返回 —— 这样旧怪种的行为逐字不变。
static func resolve_asset_kind(kind: String) -> String:
	return str(PROXY_ASSET_KIND.get(kind, kind))


static func _base_kind_for_asset(asset_kind: String) -> String:
	var base_kind := MonsterVariants.base_of(asset_kind)
	if base_kind.is_empty():
		base_kind = asset_kind
	return base_kind if COLORS.has(base_kind) else "melee_chaser"


## 读条与正式表现走同一资源路由；空路径表示程序化外壳。
static func formal_normal_scene_path_for(kind: String) -> String:
	return _formal_normal_path(kind, _base_kind_for_asset(resolve_asset_kind(kind)))


## All scene resources used by a boxed enemy's formal presentation. The CRT
## shell is separate from its fallback avatar; only some kinds have debris.
static func box_presentation_scene_paths_for(kind: String) -> Array[String]:
	var paths: Array[String] = []
	for path: String in [formal_normal_scene_path_for(kind),
		str(CrtRules.WAKE_VISUALS.get(kind, "")), str(CrtRules.DEATH_DEBRIS.get(kind, ""))]:
		if not path.is_empty() and not paths.has(path):
			paths.append(path)
	return paths


static func _formal_normal_path(kind: String, base_kind: String) -> String:
	# 复刻爆炸/冲撞怪仍走原有程序壳。三种借旧胖子的怪也保留原资产。
	if base_kind == "exploder" and kind not in ["exploder", MonsterVariants.EXPLODER_STRONG]:
		return ""
	if kind in ["egt_mimic", "egt_gun_nut", "egt_chain_gunner"]:
		return "res://assets/art/enemies/normal_enemy_3d/fat_zombie03/runtime/enm_normal_fat_zombie03_root_top3d.tscn"
	return str(FORMAL_NORMAL_SCENES.get(base_kind, ""))

# 与实际模块化模型的最大横向轮廓同源；Enemy3D 直接读取该表生成受击/物理体积。
#
# ⚠ 2026-10-15 业主：「胖子僵尸、小僵尸、警察僵尸的碰撞盒子，**高度不调整，
# **直径**缩小到现在的 **80%**」⇒ 只把这三只的 `radius` ×0.8，`height` **逐字不动**。
#   fat_zombie03  1.10 → 0.88   （1.10 × 0.8）
#   melee_chaser  1.02 → 0.816  （1.02 × 0.8）
#   ranged_caster 1.10 → 0.88   （1.10 × 0.8）
# ⚠️ **这是玩法口径，不是纯视觉**：`radius` 同时被三处消费 ——
#   ① `Enemy3D` 的碰撞柱（能不能被打到、能不能挤过去）；
#   ② `_navigation_agent.radius = radius × 0.72`（寻路能否穿过窄缝）；
#   ③ 状态快照的 `collision_profile`（供验收读取）。
#   `height` 不动 ⇒ 头顶血条高度、伤害飘字高度都不受影响。
# ⚠️ 副作用要知悉：这三只的碰撞柱**变细**了 —— 挤过窄缝更容易，但贴墙时模型会更容易穿进墙里
#   （该表原本刻意留了余量避免穿模）。胖子僵尸尤其明显：它的模型半宽（世界 ≈1.84m）
#   本来就比碰撞柱（现 0.62m）宽得多，缩到 0.8 后差距进一步拉大。
# 其余怪种（summoner / shielded / exploder / ambusher / boss）**逐字不动**。
const FOOTPRINT_PROFILES := {
	"fat_zombie03": {"radius": 0.88, "height": 3.142857},
	"fat_zombie21": {"radius": 0.88, "height": 3.142857},
	"melee_chaser": {"radius": 0.816, "height": 1.30},
	"ranged_caster": {"radius": 0.88, "height": 1.62},
	"summoner": {"radius": 1.22, "height": 1.82},
	"shielded": {"radius": 0.98, "height": 1.42},
	"exploder": {"radius": 0.88, "height": 1.28},
	"ambusher": {"radius": 1.22, "height": 0.86},
	"boss": {"radius": 1.92, "height": 2.30},
	"crt_orb": {"radius": 1.20, "height": 1.85},
}

# 正式普通怪表现按逻辑 ID 路由；这里只替换视觉，不改变 Enemy3D 的 AI、碰撞、伤害与掉落。
# 碰撞 FOOTPRINT 仍由各 kind 的既有玩法口径提供，不随美术替换自动收紧。
## 材质管线缓存 keeper。用 preload 而非裸类名：裸类名依赖 `.godot` 全局类缓存，
## 新脚本刚落地时缓存还没扫到，会直接编译失败（本轮实测）。
const PipelineKeeper := preload("res://src/enemy3d/MaterialPipelineKeeper.gd")
## 远征03 逐只标识件。用 preload 而非裸类名：理由同 PipelineKeeper。
const Distinction := preload("res://src/enemy3d/EnemyDistinction3D.gd")

## 正式模型 / Boss / 精英表现层的 **PackedScene 强引用缓存**。
##
## ⚠ 必须缓存，不能每次 `load()`：Godot 的资源缓存是**弱引用** —— 场上最后一只
## `melee_chaser` 被回收后，那份 `PackedScene` 就没人持有了，下一次生成又要**从磁盘重新
## 解析**。实测（真渲染，`--disable-vsync`）单次 `load()` 100~118 ms，而它就在
## `apply_profile()` 里、在**刷怪那一帧**同步执行。
##
## 用 `static` 而不是 `preload`：preload 会在**启动时**把三种怪的 GLB 全部读进内存，
## 而这个缓存只在真用到时才留，既不拖慢启动，也不会在怪物全灭后再回落。
static var _scene_cache: Dictionary = {}


## 取一份常驻的 PackedScene。命中缓存时是字典查找（微秒级）。
static func _cached_scene(path: String) -> PackedScene:
	if path.is_empty():
		return null
	var cached: Variant = _scene_cache.get(path)
	if cached != null:
		return cached as PackedScene
	# 加载页和邻房已完成预读的路径直接取强引用。仅真正的冷缺失才同步兜底。
	var scene := ResourceLoader.get_cached_ref(path) as PackedScene
	if scene == null:
		scene = load(path) as PackedScene
	if scene != null:
		# 跨关仅常驻普通基类。专属资源由当前关卡预热引用和活实例持有。
		if path in FORMAL_NORMAL_SCENES.values():
			_scene_cache[path] = scene
	return scene


const FORMAL_NORMAL_SCENES := {
	# 旧玩法/存档 ID 映射到 2.1 视觉，不能把 _base_kind 改成新玩法 ID。
	"fat_zombie03": "res://assets/art/enemies/normal_enemy_3d/fat_zombie21/runtime/enm_normal_fat_zombie21_root_top3d.tscn",
	"fat_zombie21": "res://assets/art/enemies/normal_enemy_3d/fat_zombie21/runtime/enm_normal_fat_zombie21_root_top3d.tscn",
	"melee_chaser": "res://assets/art/enemies/normal_enemy_3d/melee_chaser/runtime/enm_melee_fungboar01_root_top3d.tscn",
	"ranged_caster": "res://assets/art/enemies/normal_enemy_3d/ranged_caster/runtime/enm_ranged_sporeshooter01_root_top3d.tscn",
	"exploder": "res://assets/art/enemies/normal_enemy_3d/exploder/runtime/enm_bomber_fruit01_root_top3d.tscn",
}
const FORMAL_NORMAL_HEIGHTS := {"fat_zombie03": 3.142857, "fat_zombie21": 3.142857, "melee_chaser": 1.857143, "ranged_caster": 1.857143, "exploder": 1.15}
const FORMAL_MELEE_KIND := "melee_chaser"
const FORMAL_MELEE_SCENE_PATH := FORMAL_NORMAL_SCENES[FORMAL_MELEE_KIND]
const FORMAL_MELEE_VISUAL_HEIGHT := FORMAL_NORMAL_HEIGHTS[FORMAL_MELEE_KIND]

## 正式 GLB 模型的**染色系数**（2026-10-29）。
##
## ## 为什么必须有这张表
## `COLORS` 只作用于**程序化外壳**。而 `melee_chaser` / `ranged_caster` / `fat_zombie03`
## 等基类有正式 GLB，正式模型不创建程序外壳、核心和附肢，因此不走上述配色。
##
## 远征03 的 5 只远程怪全部借用 `ranged_caster`，即**同一个 GLB 模型**。
## 不染色的后果：5 只长得一模一样，体型差 0.86~1.18 在实战距离下几乎看不出，
## 玩家无法分辨"三连发"和"预判弹"该用不同躲避方式 —— 这是可读性硬伤，不是审美问题。
##
## ## 为什么值是"偏色近白"而不是纯饱和色
## 实现是 `albedo_color *= tint`（见 `_apply_formal_tint()`）。纯饱和色会把贴图
## 压成一块平色，丢掉全部明暗细节和材质感。用接近白、只做**色相偏移**的系数，
## 既保留原模型细节，又能明显改变色相 —— 远看是"红的那只 / 蓝的那只"。
##
## ## 没登记的怪不染色
## 分裂族三只刻意不染（同一只怪的分裂体应同貌，靠体型区分）；
## 爆炸族与辅助族走程序化外壳，`COLORS` 已经生效，不需要这条通道。
const FORMAL_MODEL_TINT := {
	"egt_bullet_kin": Color(0.45, 1.00, 1.00),
	"egt_bandana_kin": Color(0.52, 0.74, 1.00),
	"egt_veteran_kin": Color(1.00, 0.72, 0.42),
	"egt_red_shotgun": Color(1.00, 0.42, 0.40),
	"egt_blue_shotgun": Color(0.40, 0.54, 1.00),
	# —— 第二批：借**正式 GLB** 的那 11 只，必须在这里给染色系数 ——
	# 借 ranged_caster 的 5 只 + 借 melee_chaser 的 3 只 + 借 fat_zombie03 的 3 只。
	# 一个都不能漏：漏了那只就是"和同族另一只长得一模一样"，而 COLORS 对它完全无效。
	"egt_cardinal": Color(1.00, 0.52, 0.62),
	"egt_hollowpoint": Color(0.84, 0.62, 1.00),
	"egt_veteran_shotgun": Color(1.00, 0.84, 0.42),
	"egt_confirmed": Color(0.80, 0.60, 0.94),
	"egt_gun_fairy": Color(1.00, 0.96, 0.72),
	"egt_chancebulon": Color(1.00, 0.88, 0.58),
	"egt_keybullet_kin": Color(1.00, 0.92, 0.46),
	"egt_chance_kin": Color(0.62, 0.96, 0.96),
	"egt_mimic": Color(1.00, 0.74, 0.40),
	"egt_gun_nut": Color(1.00, 0.84, 0.64),
	"egt_chain_gunner": Color(0.74, 0.84, 1.00),
	"crt_lasher": Color(0.88, 0.56, 0.42),
	"crt_shooter": Color(1.00, 0.84, 0.36),
}

var enemy_kind := "melee_chaser"
## 用于查表的**基类**：强化怪回退到原怪，普通怪等于自己。
##
## 本文件里所有「按种分叉」的判定（外壳尺寸、附肢、正式模型路由、埋伏姿态）
## 都必须读它而不是 `enemy_kind`。否则「小僵尸-强化怪」这种新 kind 会一路
## 掉到 `match` 的默认分支：既拿不到正式小僵尸模型，也生不出正确的外壳 ——
## 表现静默退化成一只默认怪，而日志里一个字都不会说。
var _base_kind := "melee_chaser"
var ai_state := "idle"
var _elapsed := 0.0
const CrtRules := preload("res://src/enemy3d/CrtEnemyRules.gd")
const CrtSkeletal := preload("res://src/enemy3d/CrtSkeletalPresentation.gd")
var _crt_skeletal: CrtSkeletal
var _crt_visual: Node3D
var _crt_animation: AnimationPlayer
var _crt_clip: StringName = &""
var _crt_sample_sec := -1.0
var _crt_power_visual_phase := "off"
var _crt_walk_time := 0.0
var _root: Node3D
var _core: MeshInstance3D
var _shell: MeshInstance3D
var _appendages: Node3D
var _tell_ring: MeshInstance3D
const BLAST_EDGE := preload("res://src/enemy3d/blast_warning_edge.gdshader")
static var _blast_edge_material: ShaderMaterial
var _base_color := Color.WHITE
var _core_material: StandardMaterial3D
var _shell_material: StandardMaterial3D
var _ambush_revealed := true
var _boss_content_id := ""
var _formal_boss_root: Node3D
var _elite_content_id := ""
var _elite_presentation_asset_id := ""
# 加载页的临时样本不应借走或补充实战留存的离树模型。
var use_world_model_reserve := true
var _formal_normal_root: Node3D
var _formal_normal_scene_path := ""
## 逐只标识件容器（远征03 专用）。没有标识设计的怪为 null。
var _distinction_root: Node3D
## 该容器用的锚点表（诊断与验收读取，确认"按哪个模型摆的"）。
var _distinction_anchors: Dictionary = {}
var _formal_elite_root: Node3D
const DamageFlash := preload("res://src/enemy3d/DamageFlash3D.gd")
var _damage_flash := DamageFlash.new()
const ImpactPose := preload("res://src/enemy3d/ImpactPose3D.gd")
var _impact_pose: ImpactPose
## 普通与强化僵尸的双眼红光。
var _eye_glow: StrongVariantEyeGlow3D
## 发光眼所挂的骨骼绑点（`BoneAttachment3D`，挂在 `Head` 骨上）。
var _eye_socket: BoneAttachment3D
## 挂点已建、但偏移还没算（等下一帧）。见 `_setup_eye_socket` 的说明。
var _eye_pending := false
## 骨骼绑点在场景树里的固定名字。验收按名取节点，不靠遍历猜。
const EYE_SOCKET_NODE_NAME := "StrongEyeSocket3D"
## 眼球挂载的目标骨。三个模型都只有这一根头骨（无 eye 骨，见 MonsterVariants 注释）。
const EYE_BONE_NAME := "Head"


static func common_warmup_kinds() -> Array[String]:
	var kinds: Array[String] = []
	var seen := {}
	for kind: String in FORMAL_NORMAL_SCENES:
		var path := formal_normal_scene_path_for(kind)
		if not path.is_empty() and not seen.has(path):
			seen[path] = true
			kinds.append(kind)
	return kinds


static func can_attach_without_loading(kind: String) -> bool:
	var path := formal_normal_scene_path_for(kind)
	return path.is_empty() or _scene_cache.has(path) or ResourceLoader.has_cached(path)


func configure(kind: String, build_now := true, prefer_crt := false) -> void:
	# 别名先解析：`egt_*` 这类「借用别人资产的复刻怪」要在 `known` 判定之前落地，
	# 否则会被下面的 else 分支静默换成 melee_chaser（本表存在的理由见 PROXY_ASSET_KIND 注释）。
	var asset_kind := resolve_asset_kind(kind)
	var known := COLORS.has(asset_kind) or MonsterVariants.is_variant(asset_kind)
	enemy_kind = kind if known else "melee_chaser"
	_base_kind = _base_kind_for_asset(asset_kind)
	_rebuild(build_now, prefer_crt)


func is_body_attached() -> bool:
	return is_instance_valid(_root)


func attach_body() -> void:
	if not is_body_attached():
		_rebuild()


func configure_boss_content(content_id: String) -> bool:
	_boss_content_id = content_id
	if enemy_kind != "boss" or content_id.is_empty() or _root == null:
		return false
	var profile := BossContentCatalog.get_by_content_id(content_id)
	var scene := _cached_scene(str(profile.get("presentation_scene", "")))
	if scene == null:
		return false
	_damage_flash.clear()
	if _formal_boss_root != null and is_instance_valid(_formal_boss_root):
		_root.remove_child(_formal_boss_root)
		_formal_boss_root.queue_free()
	_formal_boss_root = scene.instantiate() as Node3D
	_formal_boss_root.name = "FormalBoss_%s" % content_id
	_root.add_child(_formal_boss_root)
	_shell.visible = false
	_core.visible = false
	_appendages.visible = false
	return true


static func instantiate_elite_visual(scene_path: String) -> Node3D:
	var scene := _cached_scene(scene_path)
	return scene.instantiate() as Node3D if scene != null else null


func configure_elite_content(content_id: String, asset_id: String, scene_path: String, prepared: Node3D = null) -> bool:
	disable_formal_normal()
	_elite_content_id = content_id
	_elite_presentation_asset_id = asset_id
	if content_id.is_empty() or asset_id.is_empty() or scene_path.is_empty() or _root == null:
		return false
	var visual := prepared if is_instance_valid(prepared) and prepared.scene_file_path == scene_path else instantiate_elite_visual(scene_path)
	if visual == null:
		return false
	if _formal_elite_root != null and is_instance_valid(_formal_elite_root):
		_formal_elite_root.queue_free()
	_formal_elite_root = visual
	_formal_elite_root.name = "FormalElite_%s" % content_id
	if visual.get_parent() == null:
		_root.add_child(visual)
	else:
		visual.reparent(_root, false)
	_shell.visible = false
	_core.visible = false
	_appendages.visible = false
	return true


func set_ai_state(state_id: String) -> void:
	ai_state = state_id
	if is_instance_valid(_tell_ring):
		if state_id != "death_warning" and _blast_edge_material != null and _tell_ring.material_override == _blast_edge_material:
			_tell_ring.material_override = null
			_tell_ring.scale = Vector3.ONE
			_tell_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_tell_ring.visible = state_id == "telegraph" and not has_animated_boss()
	if state_id == "dormant":
		_damage_flash.clear()
	if state_id in ["dormant", "attack", "telegraph"] and is_instance_valid(_impact_pose):
		_impact_pose.reset()
	if state_id == "attack" and enemy_kind == "crt_shooter" and _crt_skeletal != null \
			and _crt_power_visual_phase == "active" and _crt_skeletal.death_clip == &"":
		# 出手可发生在渲染同步之前；先定位这一帧的眼位，不派发任何玩法事件。
		_sync_crt_active(state_id, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	if _base_kind == "exploder" and has_formal_normal() and state_id == "dead":
		# 只读玩法已提交标志；通知发生在死亡当帧，不等下一次 _process。
		var enemy := get_parent()
		var exploded: bool = enemy != null and enemy.get("_active_explosion_committed") == true
		_formal_normal_root.call("on_state_changed", state_id, exploded)
		_tell_ring.hide()


func set_ambush_revealed(revealed: bool) -> void:
	_ambush_revealed = revealed


static func get_footprint_profile(kind: String) -> Dictionary:
	return _footprint_profile(kind).duplicate()


## 头顶标记每步只读高度，避免为每只怪复制整份形体参数。
static func get_footprint_height(kind: String) -> float:
	return float(_footprint_profile(kind).get("height", 1.3))


static func _footprint_profile(kind: String) -> Dictionary:
	# 强化怪回退基类：变种的碰撞体形状照抄原怪，**不在这里放大**。
	# 世界尺寸由 `Enemy3D` 根节点的 `scale`（含变种体型倍率）统一放大，
	# 碰撞柱是它的子节点 ⇒ 自动跟随。在表里再乘一次 1.5 会放大两遍。
	#
	# 远征03 的复刻怪先过一层别名（`egt_*` → 借用的那只怪）：它们借的是**表现资产**，
	# 碰撞柱也就该跟被借的那只一致 —— 否则「模型是保安僵尸、碰撞柱是默认小僵尸」。
	var proxied := resolve_asset_kind(kind)
	var base_kind := MonsterVariants.base_of(proxied)
	var lookup := base_kind if not base_kind.is_empty() else proxied
	return FOOTPRINT_PROFILES.get(lookup, FOOTPRINT_PROFILES["melee_chaser"]) as Dictionary


## 命中确认后使用共用闪红。技能预警与完全格挡仍可调用原表现。
func flash_hit(play_hit_pose := true, damage_confirmed := false) -> void:
	if damage_confirmed:
		var meshes: Array[Node] = []
		if _damage_flash.remaining <= 0.0:
			meshes = _damage_flash_meshes()
		_damage_flash.start(meshes, true)
	if has_animated_boss() and play_hit_pose:
		_formal_boss_root.flash_hit()
	if has_formal_normal():
		_formal_normal_root.flash_hit(play_hit_pose, not damage_confirmed)
	flash_elite_hit(play_hit_pose, not damage_confirmed)
	if not damage_confirmed and _shell_material != null:
		_shell_material.albedo_color = Color(1.0, 0.78, 0.60)


func _ensure_impact_pose() -> bool:
	if is_instance_valid(_impact_pose):
		return true
	if not has_formal_normal() or _base_kind not in ["melee_chaser", "ranged_caster", "fat_zombie03", "fat_zombie21"]:
		return false
	var rig := _find_formal_normal_skeleton()
	if rig == null:
		return false
	_impact_pose = ImpactPose.new()
	rig.add_child(_impact_pose)
	return true


func show_impact(direction: Vector3, weight: int) -> void:
	direction.y = 0.0
	if direction.length_squared() > 0.0001 and _ensure_impact_pose():
		_impact_pose.impulse(direction, weight)


func _damage_flash_meshes() -> Array[Node]:
	if is_instance_valid(_formal_boss_root) and _formal_boss_root.has_method("get_damage_flash_meshes"):
		return _formal_boss_root.get_damage_flash_meshes()
	var visual: Node3D
	for candidate: Variant in [_crt_visual, _formal_boss_root, _formal_normal_root, _formal_elite_root, _root]:
		if is_instance_valid(candidate):
			visual = candidate as Node3D
			break
	var meshes: Array[Node] = []
	if not is_instance_valid(visual):
		return meshes
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		# Treat the signal as a display, not a paint surface. Keep it readable during hit flash.
		if visual == _crt_visual and mesh.name.contains("_Eye"):
			continue
		if mesh.mesh != null and mesh != _tell_ring and (
			not is_instance_valid(_eye_socket) or not _eye_socket.is_ancestor_of(mesh)
		):
			meshes.append(mesh)
	return meshes


func get_formal_death_duration() -> float:
	if has_animated_boss():return 2.0
	if has_formal_normal():
		return float(_formal_normal_root.get_presentation_snapshot().get("death_duration", 2.4))
	if _formal_elite_root != null and is_instance_valid(_formal_elite_root) \
			and _formal_elite_root.has_method("get_presentation_snapshot"):
		return float(_formal_elite_root.get_presentation_snapshot().get("death_duration", 2.4))
	return 0.34


func get_component_snapshot() -> Dictionary:
	var skeletal_body := has_formal_normal() or has_crt_visual()
	return {
		"enemy_kind": enemy_kind,
		# 强化怪查表走基类；把两件事分开暴露，验收才能断言
		# 「kind 是变种、但外观/碰撞确实取自原怪」。
		"base_kind": _base_kind,
		"ai_state": ai_state,
		"body_attached": is_body_attached(),
		"components": [] if not is_body_attached() else (["skeletal_model", "state_vfx"] if skeletal_body else ["core", "shell", "appendages", "state_vfx"]),
		"component_count": 0 if not is_body_attached() else (2 if skeletal_body else 4),
		"formal_normal_asset": has_formal_normal(),
		"presentation": _formal_normal_root.get_presentation_snapshot() if has_formal_normal() else {},
		"elite_presentation": (
			_formal_elite_root.get_presentation_snapshot()
			if _formal_elite_root != null and is_instance_valid(_formal_elite_root)
				and _formal_elite_root.has_method("get_presentation_snapshot")
			else {}
		),
		"procedural_pose": is_body_attached() and not skeletal_body and not has_animated_boss() and not has_animated_elite(),
		"boss_presentation": _formal_boss_root.get_presentation_snapshot() if has_animated_boss() else {},
		"footprint": get_footprint_profile(enemy_kind),
		"ambush_revealed": _ambush_revealed,
		"boss_content_id": _boss_content_id,
		"formal_boss_asset": _formal_boss_root != null,
		"elite_content_id": _elite_content_id,
		"elite_presentation_asset_id": _elite_presentation_asset_id,
		"formal_elite_asset": _formal_elite_root != null,
		"eye_glow": _eye_glow.get_presentation_snapshot() if _eye_glow != null else {},
		"eye_socket_bone": _eye_socket.bone_name if _eye_socket != null else "",
		# 逐只标识：族 + 形状名。验收据此断言"每只都有自己的标识"，
		# 而不是只数一遍节点在不在。
		"distinction": {
			"family": Distinction.family_of(enemy_kind),
			"shape": "",
			"anchor": "",
			"attached": _distinction_root != null,
			# 当前契约：所有变种均应为0，不再生成附加几何。
			"piece_count": _distinction_root.get_child_count() if _distinction_root != null else 0,
			"anchors_from": str(_distinction_anchors.get("__source__", _base_kind if has_formal_normal() else "program")),
		},
		"is_3d": true,
	}


func _process(delta: float) -> void:
	_damage_flash.tick(delta)
	if is_instance_valid(_impact_pose) and _impact_pose.active:
		_impact_pose.advance(delta)
	_elapsed += delta
	# 强化怪的发光眼要等一帧：GLB 刚实例化时骨架位姿与挂点世界矩阵还没解析完。
	# 见 `_setup_eye_socket` 的说明（同帧就算会把眼睛送到脚底）。
	if _eye_pending:
		_finalize_eye_glow()
	if _root == null:
		return
	if is_instance_valid(_crt_visual):
		_root.position = Vector3.ZERO
		_root.scale = Vector3.ONE
		_tell_ring.visible = ai_state == "telegraph"
		return
	if has_formal_normal() or has_animated_boss() or has_animated_elite():
		_root.position = Vector3.ZERO
		_root.scale = Vector3.ONE
		_tell_ring.visible = (ai_state == "telegraph" and not has_animated_boss()) \
			or (ai_state == "death_warning" and _tell_ring.material_override != null)
		return
	var bob := sin(_elapsed * 3.3 + float(get_instance_id() % 11)) * 0.07
	var hidden_offset := -0.58 if _base_kind == "ambusher" and not _ambush_revealed else 0.0
	_root.position.y = lerpf(_root.position.y, bob + hidden_offset, minf(1.0, delta * 12.0))
	var target_scale := Vector3(1.0, 0.24, 1.0) if _base_kind == "ambusher" and not _ambush_revealed else Vector3.ONE
	_root.scale = _root.scale.lerp(target_scale, minf(1.0, delta * 14.0))
	_appendages.rotation.y += delta * (1.5 if ai_state == "attack" else 0.18 if ai_state == "recovery" else 0.35)
	_tell_ring.visible = ai_state == "telegraph"
	if _tell_ring.visible:
		_tell_ring.scale = Vector3.ONE * (1.0 + sin(_elapsed * 8.0) * 0.14)
		_tell_ring.rotation.y += delta * 2.5
	var target_color := _base_color
	if ai_state == "dead":
		target_color = _base_color.darkened(0.72)
	elif ai_state == "stagger":
		target_color = Color(1.0, 0.55, 0.34)
	if _shell_material != null:
		_shell_material.albedo_color = _shell_material.albedo_color.lerp(target_color, minf(1.0, delta * 13.0))
	if _core_material != null:
		var pulse := 1.7 + sin(_elapsed * (7.0 if ai_state == "telegraph" else 2.4)) * 0.45
		_core_material.emission_energy_multiplier = pulse


func _rebuild(build_now := true, prefer_crt := false) -> void:
	_impact_pose = null
	_damage_flash.clear()
	_crt_visual = null
	_crt_animation = null
	_crt_skeletal = null
	_crt_clip = &""
	_crt_sample_sec = -1.0
	_crt_power_visual_phase = "off"
	_crt_walk_time = 0.0
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_root = null
	_core = null
	_shell = null
	_appendages = null
	_tell_ring = null
	_shell_material = null
	_core_material = null
	_formal_boss_root = null
	_formal_elite_root = null
	_formal_normal_root = null
	_formal_normal_scene_path = ""
	_distinction_root = null
	# 重建等于换一只怪：上一任的发光眼与绑点必须一起走，
	# 否则残留的 BoneAttachment3D 会挂在新骨架的名字上（骨名相同，静默错挂）。
	_eye_glow = null
	_eye_socket = null
	_eye_pending = false
	_elite_content_id = ""
	_elite_presentation_asset_id = ""
	if not build_now:
		return
	_root = Node3D.new()
	_root.name = "VisualRoot"
	add_child(_root)
	# 颜色优先取**怪种本身**，没登记才回退基类。
	# 必须这样写：复刻怪的 `_base_kind` 是借用的资产（5 只远程全是 `ranged_caster`），
	# 若直接 `COLORS[_base_kind]`，它们会共用一个颜色，体型之外的区分全部失效。
	_base_color = COLORS.get(enemy_kind, COLORS[_base_kind])
	var body_size := _procedural_size()
	# CRT 从关机到战斗使用同一骨架。先验收正式外观，失败时仍在本帧创建原代理。
	# 加载探针会显式传入预读场景，沿用原来独立的 prepare_crt_visual 入口。
	var crt_ready := prefer_crt and prepare_crt_visual()
	var scene_path := "" if crt_ready else _formal_normal_path(enemy_kind, _base_kind)
	if not crt_ready and scene_path.is_empty():
		_build_procedural_body(body_size)
	_tell_ring = MeshInstance3D.new()
	_tell_ring.name = "StateVFX"
	_tell_ring.visible = ai_state == "telegraph"
	_tell_ring.position.y = 0.055
	_tell_ring.mesh = _state_ring_mesh(body_size.x)
	_tell_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_root.add_child(_tell_ring)
	if not scene_path.is_empty() and _root != null:
		_load_formal_normal_model(scene_path)
		# 按配方为普通与强化僵尸挂接红眼。
		if monster_has_eye_glow():
			_setup_eye_socket()
	# 2026-11-02 用户要求移除变种球/方块等附加件；保留模型本体、染色和体型。


func _procedural_size() -> Vector3:
	var body_size := Vector3(1.25, 1.15, 1.25)
	if _base_kind == "boss":
		body_size = Vector3(2.3, 2.1, 2.3)
	elif _base_kind in ["ranged_caster", "summoner"]:
		body_size = Vector3(1.05, 1.5, 1.05)
	elif _base_kind == "ambusher":
		body_size = Vector3(1.45, 0.72, 1.45)
	return body_size


func _build_procedural_body(body_size: Vector3) -> void:
	_shell_material = _material(_base_color, 0.42, 0.66)
	_core_material = _material(_base_color.lightened(0.42), 0.18, 0.32, true)
	_appendages = Node3D.new()
	_appendages.name = "Appendages"
	_root.add_child(_appendages)

	_shell = _add_capsule("Shell", Vector3(0, body_size.y * 0.54, 0), body_size, _shell_material, _root)
	_core = _add_sphere("Core", Vector3(0, body_size.y * 0.75, -body_size.z * 0.48), body_size.x * 0.20, _core_material, _root)

	match _base_kind:
		"melee_chaser":
			_add_claws(0.84, 0.50)
		"ranged_caster":
			_add_orbitals(3, 0.90)
		"summoner":
			_add_orbitals(4, 1.02)
			_add_cylinder("Crown", Vector3(0, 1.72, 0), 0.42, 0.12, _core_material, _appendages)
		"shielded":
			_add_box("FrontShield", Vector3(0, 0.82, -0.84), Vector3(1.65, 1.25, 0.15), _material(Color(0.20, 0.28, 0.25), 0.78, 0.28), _appendages)
		"exploder":
			for side in [-1.0, 1.0]:
				_add_cylinder("Tank", Vector3(side * 0.56, 0.75, 0.18), 0.25, 0.86, _core_material, _appendages)
		"ambusher":
			_add_claws(1.05, 0.32)
		"boss":
			_add_claws(1.45, 0.82)
			_add_orbitals(5, 1.72)
			_add_box("BossPlate", Vector3(0, 1.33, -1.18), Vector3(1.6, 0.72, 0.16), _material(Color(0.10, 0.12, 0.11), 0.82, 0.26), _appendages)


# 仅共用不可变的几何和预警材质。每只怪仍独立控制显隐、位置及缩放。
static var _state_ring_meshes: Dictionary = {}


func _state_ring_mesh(width: float) -> TorusMesh:
	var key := -width if _base_kind in ["fat_zombie03", "fat_zombie21"] else width
	if _state_ring_meshes.has(key):
		return _state_ring_meshes[key] as TorusMesh
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = width * 0.62
	ring_mesh.outer_radius = width * 0.72
	# The fat zombie also projects this mesh to its full 5 m blast radius.
	ring_mesh.rings = 64 if _base_kind in ["fat_zombie03", "fat_zombie21"] else 16
	ring_mesh.ring_segments = 5
	ring_mesh.material = _material(Color(1.0, 0.20, 0.08, 0.76), 0.0, 0.55, true, true)
	_state_ring_meshes[key] = ring_mesh
	return ring_mesh


## 是否有已标定的僵尸眼位配方；普通版和强化版均可用。
func monster_has_eye_glow() -> bool:
	return not MonsterVariants.eye_socket_for(enemy_kind).is_empty()


## 在 `Head` 骨上建绑点。**只建挂点，不算偏移** —— 偏移要等下一帧。
##
## ## 为什么必须走骨骼绑点而不是固定世界坐标
## 怪物的头会随 idle / 攻击 / 受击转动。把眼球做成固定子节点，转脸时眼睛会留在原处 ——
## 那是明显的穿帮。挂到骨骼上则由引擎跟骨，与 `ranged_caster` 的枪
## （`SecurityShotgunAttachment`，同款 `BoneAttachment3D`）是同一套机制。
##
## ## 为什么要分两步（这步是实测逼出来的）
## GLB 是**本帧内刚实例化**的，骨架位姿与挂点世界矩阵在同一帧里还没解析完。
## 此刻读 `_eye_socket.global_transform` 会拿到未解析的值，反解出的偏移把眼睛送到脚底
## （实测 ratio=0.057，应为 0.535）。所以：本帧只建挂点，`_process` 下一帧再算偏移。
func _formal_eye_socket_spec() -> Dictionary:
	# 模型提供自己的头骨/瞳孔校准；其它模型继续使用既有变种配方。
	if _formal_normal_root != null and _formal_normal_root.has_method("get_eye_socket_spec"):
		var authored: Dictionary = _formal_normal_root.call("get_eye_socket_spec")
		if not authored.is_empty():
			return authored
	return MonsterVariants.eye_socket_for(enemy_kind)


func _setup_eye_socket() -> void:
	var socket := _formal_eye_socket_spec()
	if socket.is_empty() or _formal_normal_root == null:
		return
	var skeleton := _find_formal_normal_skeleton()
	if skeleton == null:
		# 找不到骨架就**明确放弃**，而不是退化成固定坐标节点 ——
		# 后者会在转头时穿帮，且没人会发现。
		push_warning("强化怪 %s 找不到 Skeleton3D，发光眼未挂载" % enemy_kind)
		return
	var eye_bone := str(socket.get("bone_name", EYE_BONE_NAME))
	if skeleton.find_bone(eye_bone) < 0:
		push_warning("强化怪 %s 的骨架里没有 %s 骨，发光眼未挂载" % [enemy_kind, eye_bone])
		return
	if _eye_socket != null and is_instance_valid(_eye_socket):
		_eye_socket.queue_free()
	_eye_socket = BoneAttachment3D.new()
	_eye_socket.name = EYE_SOCKET_NODE_NAME
	_eye_socket.bone_name = eye_bone
	skeleton.add_child(_eye_socket)
	_eye_pending = true


## 第二帧：算偏移 + 建眼球。由 `_process` 在 `_eye_pending` 时调用。
##
## ## 眼位是怎么算出来的（关键，别改成拍脑袋的常量）
## 三个模型**没有 eye 骨**，且小僵尸 / 保安僵尸的 `Head` 骨 pose 在**胸口**（y≈0.85）
## 而网格的头在 y≈1.5 —— 骨空间与网格**不同源**。所以：
##   ① 用**蒙皮后顶点**算总高，再取两眼附近窄带的脸部表面深度；
##   ② 按配方（`MonsterVariants.EYE_SOCKETS`）算出**模型根空间**的左右眼点；
##   ③ 把眼点换算成挂点的局部坐标 —— 直接对**引擎给出的挂点世界矩阵求逆**。
##
## ③ 刻意不自己拼 `骨位姿`：`BoneAttachment3D` 的 global_transform 除平移外还含骨的
## **旋转 basis**，手写骨空间换算必须逐位对上那个 basis，稍有偏差整只眼就飞走
## （实测把眼睛算到过胸口、下巴、脚底各一次）。让引擎给矩阵、我们求逆，天然一致。
func _finalize_eye_glow() -> void:
	_eye_pending = false
	if _eye_socket == null or not is_instance_valid(_eye_socket) or _formal_normal_root == null:
		return
	var socket_spec := _formal_eye_socket_spec()
	if socket_spec.is_empty():
		return
	var local_offsets: Array = socket_spec.get("bone_offsets", []).duplicate()
	if local_offsets.is_empty():
		var points := _eye_points_in_model_space(socket_spec)
		if points.is_empty():
			return
		var socket_inverse := _eye_socket.global_transform.affine_inverse()
		for point in points:
			local_offsets.append(socket_inverse * (global_transform * (point as Vector3)))

	if _eye_glow != null and is_instance_valid(_eye_glow):
		_eye_glow.queue_free()
	_eye_glow = StrongVariantEyeGlow3D.new()
	_eye_glow.name = "StrongEyeGlow3D"
	_eye_glow.variant_id = enemy_kind
	_eye_glow.eye_radius = float(socket_spec.get("radius", 0.030))
	# 先把眼球建好再入树，`_process` 一开始就跑在完整结构上。
	_eye_socket.add_child(_eye_glow)
	_eye_glow.build(local_offsets)


## 求左右眼点（**模型根空间**，即 `_root` 的局部空间）。
##
## 返回 `[左眼, 右眼]`（左 = −x）；取不到返回空数组。
##
## ⚠ 用**蒙皮后**顶点，不是 GLB 原始顶点：
## 模型是被骨架驱动摆姿势的，原始顶点只是静止姿势。用原始顶点算眼位，
## 再与「当前姿势的挂点矩阵」配合，两套空间不一致 ⇒ 头部一动眼睛就偏
## （实测：静止看还行，动画一跑就飞到下巴）。
## 蒙皮顶点与挂点同处当前姿势空间，两者相减才有意义。
func _eye_points_in_model_space(socket: Dictionary) -> Array:
	var points := PackedVector3Array()
	var root_inverse := _root.global_transform.affine_inverse()
	for node in _formal_normal_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		var mesh := mesh_node.mesh
		if mesh == null:
			continue
		# **只取有蒙皮的角色本体**：保安僵尸（ranged_caster）身上还有一把双管炮，
		# 它是独立的无蒙皮网格。把它算进包围盒会拉低下界（实测 bottom 从 0 掉到 −0.41、
		# 高度从 1.82 涨到 2.24），眼位比例随之被算低 0.11 —— 眼睛落到下巴。
		if mesh_node.skin == null or not (mesh_node.get_parent() is Skeleton3D):
			continue
		var skeleton := mesh_node.get_parent() as Skeleton3D
		var xform := root_inverse * mesh_node.global_transform
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
			if verts == null:
				continue
			var vertex_list := verts as PackedVector3Array
			var bone_list := arrays[Mesh.ARRAY_BONES] as PackedInt32Array
			var weight_list := arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
			for index in range(vertex_list.size()):
				points.append(xform * _skinned_vertex(
					skeleton, mesh_node.skin, vertex_list[index], bone_list, weight_list, index
				))
	if points.is_empty():
		return []
	var bounds := _vertex_bounds(points)
	var bottom := bounds.position.y
	var height := bounds.size.y
	if height <= 0.0:
		return []
	# 只在每只眼附近取脸部表面。整个头部带的最前点会命中头发、帽檐或鼻尖，
	# 把红眼悬到脸前 0.2–0.3m；正面图看似对齐，俯视就落到下巴/胸口。
	var eye_y := bottom + height * float(socket.get("y_ratio", 0.5))
	var half_x := float(socket.get("half_x", 0.15))
	var front := INF
	for point in points:
		if absf(point.y - eye_y) <= 0.06 and absf(absf(point.x) - half_x) <= 0.09:
			front = minf(front, point.z)
	if front == INF:
		push_warning("Eye surface calibration missing: %s" % enemy_kind)
		return []
	var eye_z := front + float(socket.get("front_offset", -0.015))
	return [Vector3(-half_x, eye_y, eye_z), Vector3(half_x, eye_y, eye_z)]



## 单顶点蒙皮：`Σ wᵢ · (bone_global_poseᵢ · skin.get_bind_poseᵢ) · v`。
##
## 必须用 `Skin.get_bind_pose()`，**不能**用 `get_bone_global_rest().affine_inverse()`：
## 实测两者不等（`Head` 的 bind origin y = −0.890，而 rest y = +0.890），
## 用后者会把整只怪算歪（这是本项目探针里踩过的第二个同类坑）。
func _skinned_vertex(
	skeleton: Skeleton3D, skin: Skin, vertex: Vector3,
	bones: PackedInt32Array, weights: PackedFloat32Array, index: int
) -> Vector3:
	var result := Vector3.ZERO
	var total := 0.0
	for slot_index in range(4):
		var slot := index * 4 + slot_index
		if slot >= bones.size() or slot >= weights.size():
			break
		var weight := weights[slot]
		if weight <= 0.0:
			continue
		var bone := bones[slot]
		# 减骨后骨架骨数可能多于 bind 数：宁可退回原始顶点，也不猜一个错的矩阵。
		if bone < 0 or bone >= skeleton.get_bone_count() or bone >= skin.get_bind_count():
			return vertex
		result += ((skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bone)) * vertex) * weight
		total += weight
	return vertex if total <= 0.0 else result / total


func _vertex_bounds(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box


## 正式普通怪包装里的骨架（三个模型结构一致：VisualGLB/<armature>/Skeleton3D）。
func _find_formal_normal_skeleton() -> Skeleton3D:
	if _formal_normal_root == null:
		return null
	for node in _formal_normal_root.find_children("*", "Skeleton3D", true, false):
		return node as Skeleton3D
	return null


func _load_formal_normal_model(scene_path: String) -> void:
	var queue := preload("res://src/world3d/WorldPresentationQueue3D.gd").find_for(self) if use_world_model_reserve else null
	_formal_normal_root = queue.take_normal_model(scene_path) if queue != null else null
	if _formal_normal_root == null:
		_formal_normal_root = _build_normal_model(scene_path)
	_attach_normal_model(scene_path)


func _build_normal_model(scene_path: String) -> Node3D:
	var scene := _cached_scene(scene_path)
	assert(scene != null, "Formal normal scene missing for %s" % enemy_kind)
	return scene.instantiate() as Node3D


func _attach_normal_model(scene_path: String) -> void:
	_formal_normal_root.name = "FormalNormal_%s" % enemy_kind
	if enemy_kind in ["melee_chaser", "melee_chaser_strong"]:
		_formal_normal_root.set("use_small_zombie_head_lift", true)
	_root.add_child(_formal_normal_root)
	_formal_normal_scene_path = scene_path
	_apply_formal_tint()


## 给正式 GLB 模型染色。见 `FORMAL_MODEL_TINT` 的表头注释说明「为什么必须有」。
##
## 实现要点：
## ① **必须 duplicate 材质**。GLB 里的材质在多个实例间共享 —— 直接改 albedo
##    会把场上所有借同一模型的怪一起染成同色（实测踩过：改一只，全变红）。
## ② 逐 MeshInstance3D、逐 surface 处理。一个模型常有多段材质（身体/配件/枪）。
## ③ 只处理 `BaseMaterial3D`。自定义 shader 材质没有 albedo_color，跳过并留日志 ——
##    静默跳过等于"以为染了其实没染"，那是本文件反复警告过的同类坑。
## ④ **染色必须改「已经装在面上的那份 override」，不能换一份新的**。
##
## ## ④ 是 2026-10-31 修的一个静默失效
##
## 表现层的受击闪白在它自己的 `_ready()` 里收集 `_materials`（逐面 duplicate + 设 override），
## 而本函数在 `_load_formal_normal_model()` 之后才跑 —— 那时表现层的 `_ready` 已经跑完了。
## 旧的写法在这里又 `duplicate()` 了一份**新的** override 盖上去，于是：
##   · 表现层手里那批材质成了没人用的孤儿，闪白写的是死对象；
##   · 场上真实渲染的那份从来没被闪过。
## 实测（`_flash_bind_check_tmp`）：`_materials` 只有 1 个实例 id，而 4 个 surface 的
## `get_surface_override_material` 全是**别的** id ⇒ **远征03 所有复刻怪的受击闪白都是空的**。
## 因为受伤瞬间除了"卡一下"没有任何画面反馈，这条一直没人报。
##
## 修法：优先复用面已有的 override（就是表现层那份），只改它的 albedo。
## 取原色走 `mesh.surface_get_material()`（资产原材质），不要走 `get_active_material()`
## —— 后者会返回 override，重复调用会把色重复乘一遍。
func _apply_formal_tint() -> void:
	if not FORMAL_MODEL_TINT.has(enemy_kind):
		return
	if _formal_normal_root == null:
		return
	var tint: Color = FORMAL_MODEL_TINT[enemy_kind]
	var meshes := _formal_normal_root.find_children("*", "MeshInstance3D", true, false)
	var tinted := 0
	var skipped := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surface in range(mi.mesh.get_surface_count()):
			var source := mi.mesh.surface_get_material(surface) as BaseMaterial3D
			if source == null:
				skipped += 1
				continue
			var applied := mi.get_surface_override_material(surface) as BaseMaterial3D
			if applied == null:
				applied = source.duplicate() as BaseMaterial3D
			applied.albedo_color = source.albedo_color * tint
			mi.set_surface_override_material(surface, applied)
			tinted += 1
	if tinted == 0:
		push_warning(
			"复刻怪 %s 染色失败：模型里没有可染的 BaseMaterial3D（跳过 %d 个 surface）。"
			% [enemy_kind, skipped]
			+ " 该怪将与同族其它变种共用外观。"
		)


func disable_formal_normal() -> void:
	_impact_pose = null
	_damage_flash.clear()
	if is_instance_valid(_formal_normal_root):
		_root.remove_child(_formal_normal_root)
		_formal_normal_root.queue_free()
	_formal_normal_root = null
	_formal_normal_scene_path = ""
	_distinction_root = null
	_distinction_anchors = {}
	if _root == null:
		return
	if not is_instance_valid(_shell):
		_build_procedural_body(_procedural_size())
	_shell.show()
	_core.show()
	_appendages.show()


func has_formal_normal() -> bool:
	return is_instance_valid(_formal_normal_root)


func has_animated_boss() -> bool:
	return is_instance_valid(_formal_boss_root) and _formal_boss_root.has_method("sync_context")


func has_animated_elite() -> bool:
	return is_instance_valid(_formal_elite_root) and _formal_elite_root.has_method("sync_context")


func sync_death_warning(elapsed: float, duration: float, radius := 0.0) -> void:
	if radius > 0.0 and is_instance_valid(_tell_ring) and _base_kind in ["fat_zombie03", "fat_zombie21"]:
		if _blast_edge_material == null:
			_blast_edge_material = ShaderMaterial.new()
			_blast_edge_material.shader = BLAST_EDGE
			_blast_edge_material.render_priority = 4
		var size := (_tell_ring.mesh as TorusMesh).outer_radius
		var factor := radius / (size * _root.global_basis.x.length())
		_tell_ring.scale = Vector3(factor, 0.12, factor)
		_tell_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tell_ring.material_override = _blast_edge_material
		_tell_ring.set_instance_shader_parameter(&"outer_size", size)
		_tell_ring.set_instance_shader_parameter(&"charge_progress", clampf(elapsed / maxf(0.001, duration), 0.0, 1.0))
		_tell_ring.show()
	if has_formal_normal() and _formal_normal_root.has_method("sync_death_warning"):
		_formal_normal_root.call("sync_death_warning", elapsed, duration)
		if _base_kind in ["fat_zombie03", "fat_zombie21"] and _ensure_impact_pose():
			_impact_pose.collapse(-global_basis.z, elapsed / maxf(duration, 0.001))


func sync_elite_presentation(context: Dictionary) -> void:
	if has_animated_elite():
		_formal_elite_root.call("sync_context", context)

func get_animated_elite_root() -> Node3D:
	return _formal_elite_root if has_animated_elite() else null

## 已挂载的正式 Boss 表现根；没有则返回 null。
## 给 `Enemy3D` 读骨姿态用（受击体积要跟着骨骼走），不交出物理所有权。
func get_animated_boss_root() -> Node3D:
	return _formal_boss_root if has_animated_boss() else null

func sync_boss_presentation(context: Dictionary) -> void:
	if has_animated_boss():_formal_boss_root.sync_context(context)

## `base_speed` = 这只怪的**满速**（`get_effective_move_speed()`）。
## 表现层用它把"当前速度"换算成比例，从而决定放走路还是跑步 ——
## 只靠状态名选段是不够的，见 `melee_chaser_formal_visual.gd` 的 `_locomotion_clip()`。
##
## 精英（`elite_arms_taker` 这类**真骨骼动画**的精英）走同一条驱动链：
## 首只精英 `rift_boar_armed` 的 GLB 是纯静态（0 骨 / 0 动画）所以不需要，
## 但新精英带了 41 骨 + 18 剪辑，不驱动就会僵在 bind pose。
## 判据是"表现根有没有 `sync_state`"，而不是按 `elite_id` 写死分支。
## The boot model is also the post-boot shell. Never swap to an unrelated proxy on the last frame.
func prepare_crt_visual(prepared_scene: PackedScene = null) -> bool:
	var path := str(CrtRules.WAKE_VISUALS.get(enemy_kind, ""))
	if path.is_empty():
		return false
	var scene := prepared_scene
	if scene == null:
		scene = _cached_scene(path) if _scene_cache.has(path) or ResourceLoader.has_cached(path) or ResourceLoader.exists(path) else null
	if scene == null or scene.resource_path != path:
		return false
	var prepared := {}
	if use_world_model_reserve and prepared_scene == null:
		var queue := preload("res://src/world3d/WorldPresentationQueue3D.gd").find_for(self)
		if queue != null:
			prepared = queue.take_crt(enemy_kind)
	if prepared.is_empty():
		prepared = build_crt_body(enemy_kind, scene)
	if prepared.is_empty():
		return false
	var visual: Node3D = prepared.visual
	var player: AnimationPlayer = prepared.player
	var skeletal: CrtSkeletal = prepared.skeletal
	_crt_skeletal = skeletal
	_crt_visual = visual
	_crt_animation = player
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_root.add_child(visual)
	for proxy in [_shell, _core, _appendages, _formal_normal_root]:
		if is_instance_valid(proxy):
			proxy.hide()
	return true


## 仅实例化离树蒙皮、校验动作并绑定屏幕材质。动画时钟仍由正式角色启动。
static func build_crt_body(kind: String, scene: PackedScene) -> Dictionary:
	var path := scene.resource_path
	var visual := scene.instantiate() as Node3D
	if visual == null:
		return {}
	var player := visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation(&"crt_off") or not player.has_animation(&"crt_boot") or absf(player.get_animation(&"crt_boot").length - CrtRules.BOOT_SECONDS) > 0.045:
		visual.free()
		push_warning("Invalid CRT wake clips: %s" % path)
		return {}
	var skeletal := CrtSkeletal.new()
	if not skeletal.setup(visual, player, kind):
		visual.free()
		push_warning("CRT 骨骼、蒙皮或屏幕契约不满足，不挂载该表现：%s" % path)
		return {}
	return {"visual": visual, "player": player, "skeletal": skeletal}


## Only used on a disposable presentation node in the loader's private viewport.
func sample_crt_first_draw(state: String, prepared_break: PackedScene = null) -> bool:
	if _crt_skeletal == null:
		return false
	_tell_ring.hide() # Do not count the player's state indicator as a successful model draw.
	match state:
		"off":
			sample_crt_visual("off", 0.0)
			return true
		"lit_hit":
			sample_crt_visual("active", 0.0)
			# Draw the production lit mesh/signal and first-hit overlay together.
			sync_presentation("attack", 0.0, 0.0, 0.0, 0.0)
			flash_hit(false, true)
			return true
		"break":
			if prepared_break == null or prepared_break.resource_path != CrtRules.DEATH_DEBRIS.get(enemy_kind, ""):
				return false
			begin_crt_death(true)
			var cue := _crt_skeletal.break_cue()
			if cue < 0.0:
				return false
			sample_crt_death(cue + 0.08, prepared_break)
			return is_instance_valid(_crt_skeletal.break_player)
	return false


## Keep material RIDs from the private draw alive with the other loading resources.
func retain_crt_first_draw_materials(keep_alive: Array[Resource]) -> void:
	for mesh: MeshInstance3D in _root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface)
			if material != null and not keep_alive.has(material):
				keep_alive.append(material)
		if mesh.material_overlay != null and not keep_alive.has(mesh.material_overlay):
			keep_alive.append(mesh.material_overlay)


func sample_crt_visual(phase: String, seconds: float) -> void:
	if not is_instance_valid(_crt_animation) or ai_state == "dead" \
			or (_crt_skeletal != null and _crt_skeletal.death_clip != &""):
		return
	if phase != _crt_power_visual_phase:
		_crt_walk_time = 0.0
	_crt_power_visual_phase = phase
	if phase == "active" and _crt_animation.has_animation(&"crt_idle"):
		_sample_crt_clip(&"crt_idle", 0.0)
		return
	var clip: StringName = &"crt_off" if phase == "off" else &"crt_boot"
	var duration := _crt_animation.get_animation(clip).length
	var sample := 0.0 if phase == "off" else duration if phase == "active" else clampf(seconds / CrtRules.BOOT_SECONDS, 0.0, 1.0) * duration
	_sample_crt_clip(clip, sample)


func _sample_crt_clip(clip: StringName, sample: float, force := false) -> void:
	if not force and _crt_clip == clip and is_equal_approx(sample, _crt_sample_sec):
		return
	if _crt_clip != clip:
		_crt_animation.play(clip)
		_crt_animation.advance(0.0)
	_crt_animation.seek(sample, true, true)
	_crt_clip = clip
	_crt_sample_sec = sample
	if _crt_skeletal != null:
		_crt_skeletal.sample_screen(clip, sample)


func _sync_crt_active(state: String, time: float, speed: float, windup: float, recovery: float, base_speed: float, delta: float) -> void:
	if state in ["dead", "death_warning", "defeated"] \
			or _crt_skeletal.death_clip != &"":
		return
	if state in ["telegraph", "attack", "recovery"] and _crt_animation.has_animation(&"crt_attack"):
		var duration := _crt_animation.get_animation(&"crt_attack").length
		var release := CrtSkeletal.ATTACK_RELEASE
		if enemy_kind == "crt_orb":
			release = 14.0 / 25.0
		elif CrtRules.PROFILES.get(enemy_kind, {}).has("crt_support"):
			release = 10.0 / 36.0
		var progress := release
		if state == "telegraph":
			progress = release * clampf(time / maxf(0.001, windup), 0.0, 1.0)
		elif state == "recovery":
			progress = lerpf(release, 1.0, clampf(time / maxf(0.001, recovery), 0.0, 1.0))
		_sample_crt_clip(&"crt_attack", duration * progress)
		return
	if state == "stagger" and _crt_animation.has_animation(&"crt_hurt"):
		var duration := _crt_animation.get_animation(&"crt_hurt").length
		var window := float(CrtRules.PROFILES.get(enemy_kind, {}).get("stagger", duration))
		_sample_crt_clip(&"crt_hurt", duration * clampf(time / maxf(0.001, window), 0.0, 1.0))
		return
	if state in ["patrol", "chase", "search", "return"] and speed > 0.05 and _crt_animation.has_animation(&"crt_move"):
		var duration := _crt_animation.get_animation(&"crt_move").length
		var rate := speed / maxf(0.1, base_speed)
		if enemy_kind == "crt_orb":
			var world_radius := 1.25 * global_basis.x.length()
			rate = duration * speed / maxf(0.1, TAU * world_radius)
		_crt_walk_time = fposmod(_crt_walk_time + maxf(0.0, delta) * rate, duration)
		_sample_crt_clip(&"crt_move", _crt_walk_time)
		return
	if _crt_animation.has_animation(&"crt_idle"):
		var duration := _crt_animation.get_animation(&"crt_idle").length
		_sample_crt_clip(&"crt_idle", 0.0 if state == "dormant" else fposmod(time, duration))


func begin_crt_death(was_powered: bool) -> void:
	if not is_instance_valid(_crt_visual) or _crt_skeletal == null or _crt_skeletal.death_clip != &"":
		return
	_damage_flash.clear()
	_tell_ring.hide()
	visible = true # Also covers a failed C revive reservation.
	_crt_skeletal.begin_death(was_powered)
	sample_crt_death(0.0)


## True once the visual has finished; only Enemy3D owns retirement and kill settlement.
func sample_crt_death(seconds: float, prepared_break: PackedScene = null) -> bool:
	if _crt_skeletal == null or _crt_skeletal.death_clip == &"":
		return true
	var time := maxf(0.0, seconds)
	var duration := _crt_skeletal.death_duration()
	var cue := _crt_skeletal.break_cue()
	var clip := _crt_skeletal.death_clip
	if cue < 0.0:
		var clip_length := _crt_animation.get_animation(clip).length
		_sample_crt_clip(clip, clampf(time / duration, 0.0, 1.0) * clip_length,
			_crt_skeletal.needs_death_blend(time))
		_crt_skeletal.blend_death_pose(time)
	else:
		if not _crt_skeletal.break_attempted:
			# Even on a frame skip, sample the intact handoff pose first. A broken or
			# absent VFX leaves that pose visible until the original retirement time.
			_sample_crt_clip(clip, minf(time, cue), _crt_skeletal.needs_death_blend(time))
			_crt_skeletal.blend_death_pose(time)
			if time >= cue:
				var path := str(CrtRules.DEATH_DEBRIS.get(enemy_kind, ""))
				var debris := prepared_break
				if debris == null and not path.is_empty() and ResourceLoader.exists(path):
					debris = _cached_scene(path)
				_crt_skeletal.start_break(debris, _crt_visual)
		_crt_skeletal.sample_break(time - cue)
	return time >= duration


func has_crt_visual() -> bool:
	return is_instance_valid(_crt_visual)


func get_crt_clip() -> StringName:
	return _crt_clip


## 找不到有效的眼位模型时返回 null，由调用方保留旧出生点。
func get_crt_shooter_muzzle_world() -> Variant:
	if enemy_kind != "crt_shooter" or _crt_skeletal == null or _crt_power_visual_phase != "active":
		return null
	return _crt_skeletal.muzzle_world()


func sync_presentation(
	state: String, state_time: float, speed: float,
	telegraph_duration: float, recovery_duration: float, base_speed := 0.0, delta := 0.0
) -> void:
	if is_instance_valid(_crt_animation):
		if _crt_power_visual_phase == "active":
			_sync_crt_active(state, state_time, speed, telegraph_duration, recovery_duration, base_speed, delta)
		return
	if has_formal_normal() and _formal_normal_root.has_method("sync_state"):
		_formal_normal_root.call(
			"sync_state", state, state_time, speed, telegraph_duration, recovery_duration, base_speed
		)
	if _formal_elite_root != null and is_instance_valid(_formal_elite_root) \
			and _formal_elite_root.has_method("sync_state"):
		_formal_elite_root.call(
			"sync_state", state, state_time, speed, telegraph_duration, recovery_duration, base_speed
		)


## 精英受击闪白 / 受击姿态。`play_hit_pose=false` 用于太阳伤害
## （每秒结算一次，插姿态会让怪反复被塞受击段而看起来在漂移）。
func flash_elite_hit(play_hit_pose := true, show_material_flash := true) -> void:
	if _formal_elite_root != null and is_instance_valid(_formal_elite_root) \
			and _formal_elite_root.has_method("flash_hit"):
		_formal_elite_root.call("flash_hit", play_hit_pose, show_material_flash)


func _add_claws(radius: float, height: float) -> void:
	for side in [-1.0, 1.0]:
		var claw := _add_box("Claw", Vector3(side * radius, height, -0.34), Vector3(0.34, 0.32, 0.94), _shell_material, _appendages)
		claw.rotation.y = side * 0.34


func _add_orbitals(count: int, radius: float) -> void:
	for index in range(count):
		var angle := TAU * float(index) / float(count)
		_add_sphere("Orbital", Vector3(cos(angle) * radius, 1.05 + sin(angle * 2.0) * 0.18, sin(angle) * radius), 0.18, _core_material, _appendages)


func _add_capsule(node_name: String, position: Vector3, size: Vector3, material: StandardMaterial3D, parent: Node3D) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = size.x * 0.5
	mesh.height = size.y
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.material = material
	return _mesh_instance(node_name, position, mesh, parent)


func _add_sphere(node_name: String, position: Vector3, radius: float, material: StandardMaterial3D, parent: Node3D) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.material = material
	return _mesh_instance(node_name, position, mesh, parent)


func _add_box(node_name: String, position: Vector3, size: Vector3, material: StandardMaterial3D, parent: Node3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	return _mesh_instance(node_name, position, mesh, parent)


func _add_cylinder(node_name: String, position: Vector3, radius: float, height: float, material: StandardMaterial3D, parent: Node3D) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.material = material
	return _mesh_instance(node_name, position, mesh, parent)


func _mesh_instance(node_name: String, position: Vector3, mesh: PrimitiveMesh, parent: Node3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.position = position
	instance.mesh = mesh
	instance.layers = 1
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	return instance


func _material(color: Color, metallic: float, roughness: float, emission := false, alpha := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emission:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.7
	if alpha:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 留一份长命引用，别让管线缓存随这只怪一起消失（否则**每只怪**都要重编译，
	# 实测每次生成 200~320 ms）。见 `MaterialPipelineKeeper` 头注的实测表。
	PipelineKeeper.pin(material)
	return material
