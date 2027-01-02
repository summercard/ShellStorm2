class_name VfxPool3D
extends Node3D
## FX01-01~05 等战斗反馈特效的全局对象池（autoload 单例）

const VfxEffectBase3D = preload("res://src/vfx/VfxEffectBase3D.gd")
## 规范见 docs/v0.1/14.6_特效系统与制作规范.md §5
## 调用方按 AssetID（如 "VFX-MUZZLE-FLASH-3D"）路由到对应 bucket

const FX01_FATE_FIRE := "VFX-FATE-FIRE-3D"
const FX01_BOOKCASE_LANDING_DUST := "VFX-BOOKCASE-LANDING-DUST-3D"
const FX01_VAULT_BURST := "VFX-VAULT-BURST-3D"
const FX01_FATE_FROST := "VFX-FATE-FROST-3D"
const FX01_FATE_POISON := "VFX-FATE-POISON-3D"
const FX01_FATE_LIGHTNING := "VFX-FATE-LIGHTNING-3D"

const FX01_PISTOL_SMOKE := "VFX-PISTOL-SMOKE-3D"
const PistolSmoke = preload("res://src/vfx/VfxPistolSmoke3D.gd")
const FX01_MUZZLE_FLASH := "VFX-MUZZLE-FLASH-3D"
const FX01_IMPACT := "VFX-IMPACT-3D"
const FX01_EXPLOSION := "VFX-EXPLOSION-3D"
const FX01_FLASH_EXPLOSION_YELLOW := "VFX-FLASH-EXPLOSION-YELLOW-3D"
const FX01_MELEE_SLASH := "VFX-MELEE-SLASH-3D"
const FX01_MELEE_IMPACT := "VFX-MELEE-IMPACT-3D"
const FX01_SHELL_CASING := "VFX-SHELL-CASING-3D"
## 胖子僵尸死亡自爆（FX01-17）——由 `Enemy3D._detonate_death_explosion()` 经本池借出。
##
## ⚠ 它的**地面残留伤害场**（FX01-18 `VFX-BLAST-ZONE-3D`）**刻意不进本注册表**：
## 那片场地由 `DeathBlastZone3D` 作为**长期子实例**持有（时长 = 场地持续时长），
## 池化的瞬时计时语义与它冲突；与 FX01-16 头顶吼叫图标、FX03-03 收音机音符同一口径。
## 场地侧的 AssetID 常量见 `src/enemy3d/DeathBlastZone3D.gd` 的 `ZONE_VFX_ASSET_ID`。
const FX01_DEATH_BLAST := "VFX-DEATH-BLAST-3D"
## 小僵尸 / 警察僵尸死亡「绿色方块爆开」特效（FX01-19）——由 `Enemy3D._die()`
## 经 `_spawn_goo_death_burst()` 借出。一次性、1.35s、纯视觉、无朝向契约。
const FX01_ZOMBIE_GOO_DEATH := "VFX-ZOMBIE-GOO-DEATH-3D"
## 金属打击火星（FX01-21）——**所有**目标的命中反馈（墙面 / 掩体 / 地面 / 全部怪种）。
## 与 FX01-02 `VFX-IMPACT-3D` 刻意是两件：后者保留了「非僵尸怪种死亡爆点 / 护盾弹开」等用途。
##
## ⚠ 2026-12-10 业主「这个特效先去掉……退役这个」⇒ **FX01-20 `VFX-GOO-HIT-3D` 整件退役**，
## 僵尸三兄弟不再有专属受击件，与其余目标同用本件。退役前它是本件的**绿色同形子类**
## （`VfxGooHit3D` 只覆盖色板与资产身份），所以造型、件数、寿命、朝向契约一律不变，
## 变的只有颜色（绿 → 白方块 + 金火星）和「打僵尸比打别的目标大 10%」这条派生尺寸。
const FX01_METAL_SPARK_HIT := "VFX-METAL-SPARK-HIT-3D"
const FX02_DAMAGE_NUMBER := "VFX-DAMAGE-NUMBER-3D"
const FX02_HEAL_NUMBER := "VFX-HEAL-NUMBER-3D"

const FX01_FATE_ROCK_SHATTER := "VFX-FATE-ROCK-SHATTER-3D"

## 暗门木板被打碎时飞出的**大块木碎片**（FX01-33）——由 `SecretDoor3D._break_open()` 借出。
##
## ⚠ 与 FX01-01~05 的区别：它是**事件型**（一整扇门板被轰开），不是高频件
##   ⇒ 带一盏 0.55s 的短灯（塔内夜间光下没灯就看不见碎块），成本可以接受。
## 抛出物同族：**不绑 follow**、无碰撞体、程序化落地（见 `VfxBoardDebris3D`）。
const FX01_BOARD_DEBRIS := "VFX-BOARD-DEBRIS-3D"
const FX01_FAT_ENTRY_BREACH := "VFX-FAT-ENTRY-BREACH-3D"
## 胖子僵尸2.1攻击砸地视觉事件：透明贴图烟尘 + 外扩落地波纹；不拥有伤害。
const FX01_FAT_ZOMBIE_SLAM := "VFX-FAT-ZOMBIE-SLAM-3D"

## 瞬移「消失 / 出现」配对特效（FX01-34 / FX01-35）。由 `Enemy3D` 的
## `_play_teleport_fx()` 在 blink 位移的两端（原点 + 落点）与 `_vanish()` 时借出。
##
## 两件**必须成对**理解：它们回答的是同一个问题「它刚才去了哪」，
## 只有「消失」会让玩家以为怪跑掉了，只有「出现」会让人以为怪是凭空刷的。
const FX01_TELEPORT_OUT := "VFX-TELEPORT-OUT-3D"
const FX01_TELEPORT_IN := "VFX-TELEPORT-IN-3D"
## 99F 基地出发后的远征入场仪式：扫描成形 + 碎片凝实。
## 两个 AssetID 保持独立池桶，便于分别统计生命周期与阶段语义。
const FX01_HOLOGRAM_ENTRY_SCAN := "VFX-HOLOGRAM-ENTRY-SCAN-3D"
const FX01_HOLOGRAM_ENTRY_MATERIALIZE := "VFX-HOLOGRAM-ENTRY-MATERIALIZE-3D"
const FX01_BULLET_ELECTRIC := "VFX-BULLET-ELECTRIC-3D"
const FX01_ARMS_TAKER_FLOOR_CAST := "VFX-ARMS-TAKER-FLOOR-CAST-3D"

const FX01_AXE_CHARGE := "VFX-MELEE-AXE-CHARGE-3D"
const FX01_AXE_CLEAVE := "VFX-MELEE-AXE-CLEAVE-3D"
const FX01_AXE_IMPACT := "VFX-MELEE-AXE-IMPACT-3D"
const FX01_BLADE_SWEEP := "VFX-MELEE-BLADE-SWEEP-3D"
const FX01_BLADE_WHIRLWIND := "VFX-MELEE-BLADE-WHIRLWIND-3D"

const FX01_SPECIAL_FIRE := &"VFX-SPECIAL-FIRE-3D"
const FX01_SPECIAL_OIL := &"VFX-SPECIAL-OIL-3D"
const FX01_SPECIAL_BLAST := &"VFX-SPECIAL-BLAST-3D"

const _REGISTRY := {
	FX01_FAT_ENTRY_BREACH: "res://assets/art/vfx/combat_3d/vfx_fat_entry_breach_root_top3d.tscn",
	FX01_FAT_ZOMBIE_SLAM: "res://assets/art/vfx/combat_3d/vfx_fat_zombie_slam_root_top3d.tscn",
	FX01_SPECIAL_FIRE: "res://assets/art/vfx/combat_3d/vfx_special_fire_root_top3d.tscn",
	FX01_SPECIAL_OIL: "res://assets/art/vfx/combat_3d/vfx_special_oil_root_top3d.tscn",
	FX01_SPECIAL_BLAST: "res://assets/art/vfx/combat_3d/vfx_special_blast_root_top3d.tscn",
	FX01_BOOKCASE_LANDING_DUST: "res://assets/art/vfx/combat_3d/vfx_bookcase_landing_dust_root_top3d.tscn",
	FX01_VAULT_BURST: "res://assets/art/vfx/combat_3d/vfx_vault_burst_root_top3d.tscn",
	FX01_AXE_CHARGE: "res://assets/art/vfx/combat_3d/vfx_axe_charge_root_top3d.tscn",
	FX01_AXE_CLEAVE: "res://assets/art/vfx/combat_3d/vfx_axe_cleave_root_top3d.tscn",
	FX01_AXE_IMPACT: "res://assets/art/vfx/combat_3d/vfx_axe_impact_root_top3d.tscn",
	FX01_BLADE_SWEEP: "res://assets/art/vfx/combat_3d/vfx_blade_sweep_root_top3d.tscn",
	FX01_BLADE_WHIRLWIND: "res://assets/art/vfx/combat_3d/vfx_blade_whirlwind_root_top3d.tscn",

	FX01_FATE_FIRE: "res://assets/art/vfx/combat_3d/vfx_fate_fire_root_top3d.tscn",
	FX01_FATE_FROST: "res://assets/art/vfx/combat_3d/vfx_fate_frost_root_top3d.tscn",
	FX01_FATE_POISON: "res://assets/art/vfx/combat_3d/vfx_fate_poison_root_top3d.tscn",
	FX01_FATE_LIGHTNING: "res://assets/art/vfx/combat_3d/vfx_fate_lightning_root_top3d.tscn",
	FX01_FATE_ROCK_SHATTER: "res://assets/art/vfx/combat_3d/vfx_fate_rock_shatter_root_top3d.tscn",
	FX01_BOARD_DEBRIS: "res://assets/art/vfx/combat_3d/vfx_board_debris_root_top3d.tscn",
	FX01_TELEPORT_OUT: "res://assets/art/vfx/combat_3d/vfx_teleport_out_root_top3d.tscn",
	FX01_TELEPORT_IN: "res://assets/art/vfx/combat_3d/vfx_teleport_in_root_top3d.tscn",
	FX01_HOLOGRAM_ENTRY_SCAN: "res://assets/art/vfx/combat_3d/vfx_hologram_entry_scan_root_top3d.tscn",
	FX01_HOLOGRAM_ENTRY_MATERIALIZE: "res://assets/art/vfx/combat_3d/vfx_hologram_entry_materialize_root_top3d.tscn",
	FX01_BULLET_ELECTRIC: "res://assets/art/vfx/combat_3d/vfx_bullet_electric_root_top3d.tscn",
	FX01_ARMS_TAKER_FLOOR_CAST: "res://assets/art/vfx/combat_3d/vfx_arms_taker_floor_cast_root_top3d.tscn",
	FX01_PISTOL_SMOKE: "res://assets/art/vfx/combat_3d/vfx_pistol_smoke_root_top3d.tscn",
	FX01_MUZZLE_FLASH: "res://assets/art/vfx/combat_3d/vfx_library_muzzle_fire_root_top3d.tscn",
	FX01_IMPACT: "res://assets/art/vfx/combat_3d/vfx_impact_root_top3d.tscn",
	FX01_EXPLOSION: "res://assets/art/vfx/combat_3d/vfx_library_bullet_explosion_fire_root_top3d.tscn",
	FX01_FLASH_EXPLOSION_YELLOW: "res://assets/art/vfx/combat_3d/vfx_library_flash_explosion_yellow_root_top3d.tscn",
	FX01_MELEE_SLASH: "res://assets/art/vfx/combat_3d/vfx_library_sword_slash_thin_root_top3d.tscn",
	FX01_MELEE_IMPACT: "res://assets/art/vfx/combat_3d/vfx_library_sword_hit_root_top3d.tscn",
	FX01_SHELL_CASING: "res://assets/art/vfx/combat_3d/vfx_shell_casing_root_top3d.tscn",
	FX01_DEATH_BLAST: "res://assets/art/vfx/combat_3d/vfx_death_blast_root_top3d.tscn",
	FX01_ZOMBIE_GOO_DEATH: "res://assets/art/vfx/combat_3d/vfx_zombie_goo_death_root_top3d.tscn",
	FX01_METAL_SPARK_HIT: "res://assets/art/vfx/combat_3d/vfx_metal_spark_hit_root_top3d.tscn",
	FX02_DAMAGE_NUMBER: "res://assets/art/vfx/combat_3d/vfx_damage_number_root_top3d.tscn",
	FX02_HEAL_NUMBER: "res://assets/art/vfx/combat_3d/vfx_heal_number_root_top3d.tscn",
}


static func create_unpooled(asset_id: StringName) -> VfxEffectBase3D:
	if not _REGISTRY.has(asset_id):
		return null
	var path: String = _REGISTRY[asset_id]
	var packed := ResourceLoader.get_cached_ref(path) as PackedScene
	if packed == null:
		packed = load(path) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as VfxEffectBase3D


static func warmup_paths() -> Array:
	var paths := []
	for key in COMBAT_PREWARM:
		paths.append(_REGISTRY[key])
	for path in _REGISTRY.values():
		if not paths.has(path):
			paths.append(path)
	return paths


static func has_effect(asset_id: StringName) -> bool:
	return _REGISTRY.has(asset_id)

@export var max_per_kind: int = 32
@export var spawn_parent_path: NodePath

## 预热传给特效的尺寸。实际渲染还受场景相机和材质影响。
const PREWARM_SIZE := 0.0008
## 预热件摆在相机前多远。必须**在视锥内** —— 视锥外会被裁掉，裁掉就不绘制，
## 不绘制就不编译管线，预热等于没做（这是本函数唯一容易写错的地方）。
const PREWARM_DISTANCE := 1.5

var _active: Dictionary = {}    # asset_id -> Array[VfxEffectBase3D]
var _inactive: Dictionary = {}  # asset_id -> Array[VfxEffectBase3D]
var _spawn_parent: Node3D
# 只调度无伤害、无跟随的死亡飞溅。排队时不持有已死亡的角色。
const SPLASHES_PER_FRAME := 3
## Only transient decorations. No telegraph, damaging zone or enemy projectile
## may be evicted. x = normal limit, y = barrage/slow-frame limit.
const COSMETIC_LIMITS := {
	FX01_SHELL_CASING: Vector2i(32, 12),
	FX01_MUZZLE_FLASH: Vector2i(6, 3),
	FX01_METAL_SPARK_HIT: Vector2i(24, 12),
	FX01_MELEE_IMPACT: Vector2i(12, 6),
	FX02_DAMAGE_NUMBER: Vector2i(24, 12),
	FX01_ZOMBIE_GOO_DEATH: Vector2i(14, 8),
	FX01_FATE_ROCK_SHATTER: Vector2i(8, 4),
	FX01_BOARD_DEBRIS: Vector2i(6, 3),
}
var _pending_splashes: Array[Dictionary] = []
var _splash_frame := -1
var _splash_count := 0
## 待预热队列。每帧只取一个 —— 单个特效的首次绘制要 20~65 ms，
## 一次全做等于在加载末尾塞一个 120 ms 的硬冻结。
var _prewarm_queue: Array[StringName] = []
var _prewarm_active: Array[VfxEffectBase3D] = []
var _retained_scenes: Dictionary = {}

func _ready() -> void:
	add_to_group("vfx_pool_3d")
	if spawn_parent_path.is_empty():
		_spawn_parent = self
	else:
		_spawn_parent = get_node_or_null(spawn_parent_path) as Node3D
		if _spawn_parent == null:
			_spawn_parent = self
	for asset_id in _REGISTRY.keys():
		_active[asset_id] = []
		_inactive[asset_id] = []
	set_process(false)

## 把一批特效「提前造一次」，把首次装配的编译代价挪到加载期。
##
## ## 为什么必须有
##
## 2026-10-31 实测（`tools/_vfx_cold_start_probe`，真渲染 / `--disable-vsync`）：
##
## | 特效 | 第一次借出 | 第二次 |
## |---|---:|---:|
## | VFX-IMPACT-3D | **64.97 ms** | 0.39 ms |
## | VFX-MELEE-IMPACT-3D | **32.87 ms** | — |
## | VFX-MELEE-SLASH-3D | **20.75 ms** | — |
## | 其余 5 种 | 0.3~1.3 ms | — |
##
## 8 种合计 **121.8 ms**，同批第二次只要 2.8 ms ⇒ 差价是**首次装配时的着色器/管线准备**。
## 它每局只发生一次，所以"平均帧时"永远看不见它；玩家感受是「进关卡后第一枪顿一下」。
##
## ## 代价到底落在哪一步（拆过，别猜）
##
## ```
## instantiate 0.04ms / add_child 0.01ms / activate 64.36ms / 首帧渲染 14.68ms
## 把第一次摆在相机**背后**（必然被视锥剔除、根本不绘制）⇒ activate 仍 64.65ms，第二次 0.37ms
## 单独 new 一个同款 StandardMaterial3D ⇒ 0.03ms
## ```
##
## ⇒ 贵的是「**节点带材质实例化进渲染场景**」这一下，不是 `new` 材质、也不是"画"。
## 所以预热只需要让它进一次场景树；`draw` 不是必要条件。
##
## 仍摆在镜头前（有相机时）是**保险**：万一将来某个驱动/版本把编译推迟到首绘，
## 这里已经覆盖到。没有相机就退回池自身位置，照样能省 —— 不因为"没相机"就什么都不做。
##
## ## 为什么尺寸是 0.0008
##
## 尽量缩小预热件的绘制范围。读取页负责在移除遮罩前结束预热。
##
## ## 队列而不是一把梭
##
## 单个首次装配 20~65 ms，8 个一次做完就是一个 120 ms 的硬冻结。
## 每帧只做一个，把同样的总代价摊到 8 帧，加载末尾不会突然卡死。
func prewarm(asset_ids: Array, retain_scenes := false) -> void:
	for value in asset_ids:
		var asset_id := StringName(value)
		if not _REGISTRY.has(asset_id):
			continue
		# A live instance doesn't hold the PackedScene itself. Keep the
		# requested multi-spawn templates in the loader cache until teardown.
		if retain_scenes and not _retained_scenes.has(asset_id):
			_retained_scenes[asset_id] = load(_REGISTRY[asset_id])
		if _prewarm_queue.has(asset_id):
			continue
		# 重进时复用仍在池内且有效的实例；失效、待删除、正在播放的对象不能抵扣。
		var ready := false
		for sample in _inactive[asset_id]:
			if is_instance_valid(sample) and sample.is_inside_tree() and not sample.is_queued_for_deletion():
				ready = true
				break
		if not ready:
			_prewarm_queue.append(asset_id)
	if not _prewarm_queue.is_empty():
		set_process(true)


func _reset_splash_budget() -> void:
	var frame := Engine.get_process_frames()
	if _splash_frame != frame:
		_splash_frame = frame
		_splash_count = 0


func submit_death_splash(at: Vector3, color: Color, size: float, floor_y: float, direction := Vector3.ZERO) -> VfxEffectBase3D:
	_reset_splash_budget()
	var context := {"floor_y":floor_y, "combat_splash":true, "direction":direction}
	if _pending_splashes.is_empty() and _splash_count < SPLASHES_PER_FRAME:
		_splash_count += 1
		return acquire(FX01_ZOMBIE_GOO_DEATH, at, color, size, context)
	var scene := get_tree().current_scene
	if scene != null and not scene.is_queued_for_deletion() and _pending_splashes.size() < SPLASHES_PER_FRAME * 2:
		_pending_splashes.append({"scene_id":scene.get_instance_id(), "at":at, "color":color, "size":size, "context":context})
		set_process(true)
	return null


func _flush_splashes() -> void:
	_reset_splash_budget()
	var scene := get_tree().current_scene
	while not _pending_splashes.is_empty() and _splash_count < SPLASHES_PER_FRAME:
		var request: Dictionary = _pending_splashes.pop_front()
		if not is_instance_valid(scene) or scene.is_queued_for_deletion() or scene.get_instance_id() != request.scene_id:
			continue
		_splash_count += 1
		acquire(FX01_ZOMBIE_GOO_DEATH, request.at, request.color, request.size, request.context)


func _process(_delta: float) -> void:
	if not _pending_splashes.is_empty():
		_flush_splashes()
	if _prewarm_queue.is_empty():
		set_process(not _pending_splashes.is_empty())
		return
	var asset_id: StringName = _prewarm_queue.pop_front()
	# 有相机就摆在它前方（覆盖"编译推迟到首绘"的可能）；没有就用池自身位置。
	var origin := global_position
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		origin = camera.global_position - camera.global_basis.z * PREWARM_DISTANCE
	var effect := acquire(asset_id, origin, Color.WHITE, PREWARM_SIZE, {"prewarm": true})
	if effect != null:
		_prewarm_active.append(effect)
	if _prewarm_queue.is_empty() and _pending_splashes.is_empty():
		set_process(false)


## 还有没有排队中的预热件。给加载页判断"能不能开圈"用。
func has_pending_prewarm() -> bool:
	return not _prewarm_queue.is_empty()


## 队列里还剩几件。只用于加载页的完成度报告与回归断言 ——
## 「还剩 0 件」和「还剩 9 件」在只有 bool 时是同一个 `true`，看不出差多少。
func pending_prewarm_count() -> int:
	return _prewarm_queue.size()


## 停止本轮预热，已装配的实例通过正常回收信号归还。
func finish_prewarm() -> void:
	_prewarm_queue.clear()
	set_process(not _pending_splashes.is_empty())
	# finish() 同步触发 retire()，因此遍历快照。
	for effect in _prewarm_active.duplicate():
		if is_instance_valid(effect):
			effect.finish()
	_prewarm_active.clear()


## 进关卡后第一批战斗反馈会用到的那批。顺序按"最先被撞上"的概率排。
##
## 预热战斗反馈和首个奖励宝箱的出现特效；全表里另一半是低频事件件（暗门碎片、命运元素、收音机音符），
## 把它们的首次装配也塞进加载期只会拉长过场，而它们第一次出现时玩家本来就在看别的地方。
##
## 三个死亡件必须算进来：第一次打死怪就在第一次命中后几秒内，
## 实测 `ZOMBIE-GOO-DEATH` 33.1 / `EXPLOSION` 31.9 / `DEATH-BLAST` 33.9 ms ——
## 不预热的话「第一杀」会连顿三下（复刻怪的死亡就是换这三个里的一个）。
const COMBAT_PREWARM := [
	FX01_IMPACT,
	FX01_METAL_SPARK_HIT,
	FX02_DAMAGE_NUMBER,
	FX01_MUZZLE_FLASH,
	FX01_PISTOL_SMOKE,
	FX01_SHELL_CASING,
	FX01_MELEE_SLASH,
	FX01_MELEE_IMPACT,
	FX01_ZOMBIE_GOO_DEATH,
	FX01_EXPLOSION,
	FX01_DEATH_BLAST,
	FX01_TELEPORT_IN,
	FX01_FAT_ENTRY_BREACH,
	FX01_FAT_ZOMBIE_SLAM,
	FX01_BOOKCASE_LANDING_DUST,
]

## 一个池化批次接收所有弹道。只传值，不保存投射物引用，回收/复借不带走旧烟。
func leave_pistol_smoke(start: Vector3, end: Vector3, speed: float, trail_id: int) -> int:
	var live: Array = _active[FX01_PISTOL_SMOKE]
	var smoke := live.back() as PistolSmoke if not live.is_empty() else null
	if not is_instance_valid(smoke) and trail_id < 0:
		smoke = acquire(FX01_PISTOL_SMOKE, start, Color.WHITE) as PistolSmoke
	if smoke == null:
		return trail_id
	return smoke.stretch(start, end, speed, trail_id)


func _combat_crowded() -> bool:
	return get_tree().get_node_count_in_group("hostile_projectile_3d") >= 48 \
		or active_count(FX01_METAL_SPARK_HIT) >= 10 \
		or (get_process_delta_time() > 0.025 and (active_count(FX01_METAL_SPARK_HIT) >= 3 \
			or active_count(FX01_ZOMBIE_GOO_DEATH) >= 3 or active_count(FX01_SHELL_CASING) >= 10))


func _reserve_cosmetic(asset_id: StringName, context: Dictionary) -> bool:
	var crowded := _combat_crowded()
	var live: Array = _active[asset_id]
	var limits: Vector2i = COSMETIC_LIMITS[asset_id]
	var cap := limits.y if crowded else limits.x
	if live.size() >= cap:
		if asset_id == FX01_SHELL_CASING or context.get("surface_hit", false):
			return false
		# Keep the latest contact immediately. Shrink gradually at a quality
		# transition instead of draining a whole bucket on the busiest frame.
		for i in mini(2, live.size() - cap + 1):
			var oldest := live.front() as VfxEffectBase3D
			if asset_id == FX02_DAMAGE_NUMBER:
				oldest = VfxDamageNumber3D.oldest_replaceable(live, int(context.get("target_instance_id", 0)))
			if is_instance_valid(oldest):
				oldest.finish()
			else:
				live.pop_front()
	return true

## 按 AssetID 借出特效
func acquire(asset_id: StringName, world_pos: Vector3, color: Color, size: float = 1.0, context: Dictionary = {}) -> VfxEffectBase3D:
	if not _REGISTRY.has(asset_id):
		push_error("VfxPool3D: unknown asset_id '%s'" % asset_id)
		return null
	if COSMETIC_LIMITS.has(asset_id) and not context.get("prewarm", false):
		if not _reserve_cosmetic(asset_id, context):
			return null
		if asset_id == FX01_METAL_SPARK_HIT or asset_id == FX01_ZOMBIE_GOO_DEATH:
			context = context.duplicate()
			context["sparse"] = _combat_crowded() or active_count(asset_id) >= 5
	elif context.get("combat_landing", false) and active_count(asset_id) >= 3:
		return null
	var eff: VfxEffectBase3D = null
	var inactive_bucket: Array = _inactive[asset_id]
	while eff == null and not inactive_bucket.is_empty():
		var candidate: Variant = inactive_bucket.pop_back()
		if is_instance_valid(candidate) and candidate.is_inside_tree() and not candidate.is_queued_for_deletion():
			eff = candidate as VfxEffectBase3D
	if eff == null:
		eff = create_unpooled(asset_id)
		if eff == null:
			push_error("VfxPool3D: instantiate failed for '%s'" % asset_id)
			return null
		var parent := _spawn_parent if is_instance_valid(_spawn_parent) and _spawn_parent.is_inside_tree() else self
		parent.add_child(eff)
	eff.activate(world_pos, color, size, context)
	_active[asset_id].append(eff)
	# 监听 retired 信号，retire 时回收到 inactive
	# retired 已经携带 effect；这里只绑定 asset_id，避免把同一实例作为第三个参数重复传入。
	var retire_callback := _on_effect_retired.bind(asset_id)
	if not eff.retired.is_connected(retire_callback):
		eff.retired.connect(retire_callback)
	return eff

## 按 AssetID 归还特效（通常由 retired 信号自动调用）
func retire(asset_id: StringName, effect: VfxEffectBase3D) -> void:
	if not _active.has(asset_id):
		return
	_active[asset_id].erase(effect)
	_prewarm_active.erase(effect)
	if not _inactive.has(asset_id):
		_inactive[asset_id] = []
	if _inactive[asset_id].size() >= max_per_kind:
		# bucket 已满，直接 free
		effect.queue_free()
		return
	_inactive[asset_id].append(effect)

## 清理某 AssetID 的所有 active 实例（场景卸载时调用）
func clear_kind(asset_id: StringName) -> void:
	if asset_id == FX01_ZOMBIE_GOO_DEATH:
		_pending_splashes.clear()
		_splash_count = 0
	if not _active.has(asset_id):
		return
	for eff in _active[asset_id]:
		_prewarm_active.erase(eff)
		if is_instance_valid(eff):
			eff.queue_free()
	_active[asset_id].clear()

## 只结束当前正在播放的特效，保留 inactive 预热池供后续场景复用。
## 场景切换/本局结束时调用，避免 active VFX 跨场景残留。
func clear_active() -> void:
	_pending_splashes.clear()
	_splash_count = 0
	finish_prewarm()
	for asset_id in _active.keys():
		# finish() 会同步发出 retired，不能直接遍历原数组。
		var active_effects: Array = _active[asset_id].duplicate()
		for eff in active_effects:
			if is_instance_valid(eff):
				eff.finish()
		_active[asset_id].clear()

## 清理所有特效
func clear_all() -> void:
	clear_active()
	_retained_scenes.clear()
	for asset_id in _inactive.keys():
		for eff in _inactive[asset_id]:
			if is_instance_valid(eff):
				eff.queue_free()
		_inactive[asset_id].clear()

## 当前激活的某 AssetID 数量（测试用）
func active_count(asset_id: StringName) -> int:
	if not _active.has(asset_id):
		return 0
	return _active[asset_id].size()


func inactive_count(asset_id: StringName) -> int:
	if not _inactive.has(asset_id):
		return 0
	return _inactive[asset_id].size()

func _on_effect_retired(effect: VfxEffectBase3D, asset_id: StringName) -> void:
	retire(asset_id, effect)
