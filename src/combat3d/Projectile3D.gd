class_name Projectile3D
extends CharacterBody3D

signal hit_confirmed(target: Node, applied_damage: int, critical: bool)
signal expired
signal retired(projectile: Projectile3D)

const EFFECT_SCENE: PackedScene = preload("res://assets/art/vfx/combat_3d/vfx_combat_kit_root_top3d.tscn")
const BULLET_VISUAL_SCENE: PackedScene = preload("res://assets/art/vfx/combat_3d/vfx_bullet_visual_root_top3d.tscn")
const PROJECTILE_ENCHANT_VISUALS = preload("res://src/vfx/projectile_enchant/ProjectileEnchantmentVisuals3D.gd")
## 敌人本体 / 受击体积所在的碰撞层（第 3 层，值 4）。与玩家子弹的 `mask = 5` 同口径。
## 只用于「敌弹敌我通吃」（`hits_allies`）时把敌人层并进 mask，不改任何层的分配。
const COLLISION_LAYER_ENEMY := 4
## 2026-12-09 普通弹按俯视平面设计：X/Z 半径跟随原倍率，Y 全厚恒为 0.24 m。
## 不缩小图标、不移枪口、不关闭地板碰撞，也不靠缩放 CollisionShape3D 节点来改尺寸。
const BULLET_COLLISION_RADIUS_M := 0.12
const BULLET_COLLISION_HEIGHT_M := 0.24 # 基准直径；独立定厚，后续调水平半径也不能改变它。
const ROCK_COLLISION_RADIUS_M := 0.18
## 只对敌人体积额外增加水平擦边半径；垂直厚度与普通实体一致。
const ENEMY_GRAZE_ALLOWANCE_M := 0.08
var _enemy_graze_cylinder := CylinderShape3D.new()
## 弹种专属弹体视觉路由（落地 04 §6.2「子弹模块必填 visual_id」）。
## 键 = 子弹模块 content_id（mod_bullet_*）；查不到即回落通用弹体 BULLET_VISUAL_SCENE。
## 八个弹种一条 Prefab 一个类，见 src/vfx/VfxBullet<Type>3D.gd 与账本「子弹特效」大类。
const BULLET_VISUAL_REGISTRY: Dictionary = {
	"fate_rock": preload("res://assets/art/vfx/combat_3d/vfx_fate_rock_root_top3d.tscn"),
	VfxPool3D.FX01_BULLET_ELECTRIC: preload("res://assets/art/vfx/combat_3d/vfx_bullet_electric_root_top3d.tscn"),
	"mod_bullet_standard": preload("res://assets/art/vfx/combat_3d/vfx_bullet_standard_root_top3d.tscn"),
	"mod_bullet_sticky": preload("res://assets/art/vfx/combat_3d/vfx_bullet_sticky_root_top3d.tscn"),
	"mod_bullet_bounce": preload("res://assets/art/vfx/combat_3d/vfx_bullet_bounce_root_top3d.tscn"),
	"mod_bullet_piercing": preload("res://assets/art/vfx/combat_3d/vfx_bullet_piercing_root_top3d.tscn"),
	"mod_bullet_explosive": preload("res://assets/art/vfx/combat_3d/vfx_bullet_explosive_root_top3d.tscn"),
	"mod_bullet_homing": preload("res://assets/art/vfx/combat_3d/vfx_bullet_homing_root_top3d.tscn"),
	"mod_bullet_blackhole": preload("res://assets/art/vfx/combat_3d/vfx_bullet_blackhole_root_top3d.tscn"),
	"mod_bullet_balloon": preload("res://assets/art/vfx/combat_3d/vfx_bullet_balloon_root_top3d.tscn"),
}
## 爆炸弹命中特效统一走 VfxPool3D 的正式 AssetID；伤害半径与伤害结算仍由本脚本持有。
const EXPLOSION_EFFECT_ASSET_ID := VfxPool3D.FX01_EXPLOSION

## FX01-21：僵尸直接扣血用背侧喷溅；其它命中保留金属反馈。FX01-20 仍退役。
## 下面这组仍是**唯一**的尺寸旋钮：僵尸与其它目标、枪击与环境撞击全部从它取值。
## 要再调大小**只动下面这一组数**，别去改特效内部的几何常量（那会连死亡件一起带动）。
const HIT_EFFECT_SIZE_SCALE := 1.5
const METAL_SPARK_SIZE_TARGET := 0.34 * HIT_EFFECT_SIZE_SCALE
const METAL_SPARK_SIZE_ABSORB := 0.42 * HIT_EFFECT_SIZE_SCALE
const METAL_SPARK_SIZE_SURFACE := 0.28 * HIT_EFFECT_SIZE_SCALE
const METAL_SPARK_SIZE_BOUNCE := 0.20 * HIT_EFFECT_SIZE_SCALE
const METAL_SPARK_SIZE_CHAIN := 0.26 * HIT_EFFECT_SIZE_SCALE
# Only these enchantments add an animation over a target's material hit feedback.
# Flight attachments and surface impacts still read the full fired configuration.
const TARGET_IMPACT_ENCHANTS := ["ice", "poison", "homing"]

var _weapon_socket: Marker3D
var _carried_weapon: WeaponModel3D
const ROCK_HIT_INTERVAL := 0.3
const ROCK_SIZE_STEP := 0.2
const ROCK_BASE_HITS := 3
const ROCK_MAX_CONTACTS_PER_SWEEP := 16
var _rock_vertical_speed := 0.0
var _rock_shattered := false
var _rock_hit_limit := ROCK_BASE_HITS
var _rock_tick_damage := 0
var _rock_clock := 0.0
var _rock_waiting := false
var _rock_target_ids: Dictionary = {}
var _rock_pending_hits: Dictionary = {}

var direction := Vector3(0, 0, -1)
var speed := 24.0
var damage := 10
var critical := false
var hostile := false
var target_group := "enemy_3d"
var projectile_collision_mask := 5
var bullet_tags: Array[String] = []
var bullet_color := Color(0.45, 0.88, 1.0)
## 当前已挂载的弹体视觉所用的 visual_id（"" = 通用弹体）。池化复借时按此判断要不要换视觉。
var _visual_id := ""
## 枪身维度的弹体几何档位（2026-10-14）。由 WeaponModel3D 随 projectile_config 下发，
## 键见 WeaponModel3D.BULLET_GEOMETRY_BY_GUN_TAG；空字典 = 中性档（不改观感）。
## 决定弹体视觉尺寸/拉伸/生长包络，并同步决定水平碰撞半径。
## 2026-12-09 起普通弹 Y 全厚固定，只有实际特殊球形按原规则等比放大；不影响伤害与射程。
var _gun_bullet_geometry: Dictionary = {}
var _pistol_trail_id := -1
var _pistol_standard := false
## 是否按普通子弹外观显示玩家附魔弹（纯视觉，不影响附魔功能与碰撞）。
var _plain_enchant_visual := false
## 调用方直给的**尺寸**倍率（2026-10-30，敌弹用）。
##
## 敌弹没有「枪身档位」这一层，尺寸只能由发射方声明；远征03 的业主指令是「怪物子弹放大一倍」
## ⇒ 关卡 `monster_rules.projectile.visual_scale = 2.0` 由 `Enemy3D` 随 config 下发。
## 同时作用于判定半径：普通弹只扩大水平 X/Z，Y 厚度固定（2026-12-09）。
## 滚石和主动落地母弹仍按原规则等比放大球形。
var visual_scale := 1.0
## 敌方子弹呈现方式：-1 = 跟随 `GameDesignConfig.ENEMY_BULLET_BILLBOARD`（默认），
## 0 = 强制 3D 弹体，1 = 强制公告板图标。来源是 `projectile_config["billboard"]`。
## 池化复借必须逐发重取（缺省回 -1），否则上一发的强制档会粘到下一颗弹上。
var _billboard_override := -1
## 敌弹**敌我通吃**：为真时这颗子弹除玩家外也命中其它敌对怪（发射者自己永远排除）。
## 由发射方按关卡 `monster_rules.projectile.hit_allies` 下发，缺省 false ⇒ 旧行为逐字不变。
## 实现方式只是往 `projectile_collision_mask` 追加敌人层，不改命中半径与伤害。
var hits_allies := false
var shooter: Node3D = null
var fate_behavior: Dictionary = {}
# 命中击退强度（m/s）。默认 0 = 不让怪物位移；霰弹枪=0.8（轻微）。
# 由 WeaponModel3D / 发射逻辑在 spawn 时赋值，命中时透传给 take_projectile_damage。
var hit_knockback := 0.0
## 射程上限（米），由枪身 base_stats 的 `range` 下发；`<= 0` 表示不启用（退回旧的「按存活时间」口径）。
## 与 `speed` 独立：改弹速只改飞行时间，不再连带改射程。
var range_m := 0.0
var _level_flight_y := NAN
var _lifetime := 0.0
## 实际飞行路径长度（含反弹折线），用于判定射程上限。
var _traveled := 0.0
var _bounces_left := 0
var _pierces_left := 0
var _talent_attack: WeaponTalentAttack
var _talent_generation := 0
var _talent_hit_ids: Dictionary = {}
var _talent_hit_confirmed := false
var _built := false
var _active := true
var _collision_shape: CollisionShape3D
var _visual: VfxEffectBase3D
## 全局子弹灯预算名额（`ProjectilePool3D` 每帧按相机距离分配）。false = 本发只关灯，
## 弹体/面片/碰撞/伤害照常。见 `GameDesignConfig.BULLET_LIGHT_BUDGET_*`。
var _light_budget_active := true
var _enchantment_visuals: PROJECTILE_ENCHANT_VISUALS
var _enchant_attributes: Array[String] = []
var _returning := false
var _turret_active := false
var _turret_remaining := 0.0
var _turret_shot_timer := 0.0
var _attached_shot_timer := 0.0
var source_weapon_tree: WeaponAssemblyTree
var source_weapon: WeaponModel3D
var _flight_base_damage := 0
var _ungrown_damage := 0
var _hit_any := false
var _attached_hit_fired := false
var _initial_overlap_checked := false
var _return_hit_ids: Dictionary = {}
var _tracked_collision_exceptions: Array[PhysicsBody3D] = []
# 池引用缓存（零视觉损失）：命中特效 / 子投射物每次都要找个池；这三类池在战局里都是单例。
# `get_nodes_in_group` 每次都会新建数组，命中与炮台连发频率下是持续分配。
var _vfx_pool_cache: VfxPool3D
var _projectile_pool_cache: ProjectilePool3D
var _combat_effect_pool_cache: CombatEffectPool3D


func configure(config: Dictionary) -> void:
	direction = (config.get("direction", direction) as Vector3).normalized()
	speed = float(config.get("speed", speed))
	damage = int(config.get("damage", damage))
	critical = bool(config.get("critical", critical))
	hostile = bool(config.get("hostile", hostile))
	target_group = str(config.get("target_group", "player_3d" if hostile else "enemy_3d"))
	projectile_collision_mask = int(config.get("projectile_collision_mask", 1 if hostile else 5))
	# 敌我通吃：只追加敌人层，不改其它层；shooter 由 _tracked_collision_exceptions 排除。
	hits_allies = bool(config.get("hit_allies", false))
	if hits_allies:
		projectile_collision_mask |= COLLISION_LAYER_ENEMY
	bullet_tags.assign(config.get("tags", []))
	bullet_color = config.get("color", bullet_color) as Color
	# 复借时旧发射者可能已释放；必须先判有效，再做类型转换。
	var shooter_value: Variant = config.get("shooter", shooter)
	shooter = shooter_value as Node3D if is_instance_valid(shooter_value) else null
	fate_behavior = (config.get("behavior", {}) as Dictionary).duplicate(true)
	_talent_attack = fate_behavior.get("weapon_talent_attack") as WeaponTalentAttack
	_talent_generation = int(fate_behavior.get("generation", 0))
	_talent_hit_ids.clear()
	_talent_hit_confirmed = false
	_enchant_attributes = PROJECTILE_ENCHANT_VISUALS.selected_attributes(fate_behavior)
	# 每次 configure 一律重取（缺省空字典 ⇒ 中性档），池化复借不得残留上一发的枪身档位。
	_gun_bullet_geometry = (config.get("gun_bullet_geometry", {}) as Dictionary).duplicate(true)
	# 同上：敌弹的纯视觉倍率也必须逐发重取，否则池化复借会把上一只怪的放大档带过来。
	visual_scale = maxf(0.05, float(config.get("visual_scale", 1.0)))
	# 敌方子弹呈现方式：单发可显式覆盖总开关（验收脚本 / 将来按怪物选）。
	# 缺省一律回 -1（跟随总开关），不复用上一发的强制档。
	var billboard_value: Variant = config.get("billboard", null)
	_billboard_override = -1 if billboard_value == null else (1 if bool(billboard_value) else 0)
	var source_tree_value: Variant = fate_behavior.get("source_weapon_tree")
	var source_weapon_value: Variant = fate_behavior.get("source_weapon")
	source_weapon_tree = source_tree_value as WeaponAssemblyTree if is_instance_valid(source_tree_value) else null
	source_weapon = source_weapon_value as WeaponModel3D if is_instance_valid(source_weapon_value) else null
	_hit_any = false
	_rock_vertical_speed = 0.0
	_rock_shattered = false
	_rock_clock = 0.0
	_rock_waiting = false
	_rock_target_ids.clear()
	_rock_pending_hits.clear()
	_ungrown_damage = damage
	_attached_hit_fired = false
	_initial_overlap_checked = false
	_return_hit_ids.clear()
	if bool(fate_behavior.get("size_growth", false)) and is_instance_valid(source_weapon_tree):
		var growth := minf(float(fate_behavior.get("max_fate_scale", 3.0)), 1.0 + source_weapon_tree.growth_stacks * float(fate_behavior.get("growth_per_hit", 0.2)))
		damage = maxi(1, int(damage * growth))
		var growth_size := minf(float(fate_behavior.get("max_fate_scale", 3.0)), 1.0 + source_weapon_tree.growth_stacks * float(fate_behavior.get("growth_scale_per_hit", 0.12)))
		fate_behavior["fate_scale"] = float(fate_behavior.get("fate_scale", 1.0)) * growth_size
	_flight_base_damage = damage
	damage = maxi(1, int(damage * float(fate_behavior.get("outbound_damage_multiplier", 1.0))))
	if _is_crushing_rock():
		var rock_size_steps := maxi(0, floori((_fate_size_multiplier() - 1.0) / ROCK_SIZE_STEP + 0.000001))
		_rock_hit_limit = ROCK_BASE_HITS + rock_size_steps
		_rock_tick_damage = maxi(1, floori(float(damage) * (1.0 + ROCK_SIZE_STEP * rock_size_steps) + 0.000001))
	# 默认 0 = 不让怪物位移；霰弹枪在 WeaponModel3D 注入 0.8（轻微击退）。
	hit_knockback = float(config.get("hit_knockback", hit_knockback))
	# 射程上限（米）。0/缺省 = 不启用，保持旧行为（敌弹与旧内容不受影响）。
	range_m = maxf(0.0, float(config.get("range", 0.0)))
	_level_flight_y = float(config.get("level_flight_y", NAN))
	_bounces_left = int(fate_behavior.get("bounce_count", 2 if bullet_tags.has("bounce") else 0))
	_pierces_left = int(fate_behavior.get("pierce_level", 2 if bullet_tags.has("piercing") else 0))
	_lifetime = 0.0
	_traveled = 0.0
	_returning = false
	_turret_active = false
	_turret_remaining = 0.0
	_turret_shot_timer = 0.0
	_attached_shot_timer = 0.12
	_sync_visual_route(config)
	_pistol_standard = not hostile and bool(_gun_bullet_geometry.get("pistol", false)) \
		and _visual_id == "mod_bullet_standard" and _enchant_attributes.is_empty()
	_plain_enchant_visual = not hostile and GameDesignConfig.PLAYER_ENCHANT_BULLET_PLAIN_STYLE \
		and not _enchant_attributes.is_empty() \
		and not bool(fate_behavior.get("rock_projectile", false))
	_pistol_trail_id = -1
	if _built:
		_rebuild_carried_weapon()
		_sync_visual_orientation()
	# configure可先于入树；弹体脚本必须提前保存本发的灯抑制上下文。
	_apply_visual_configuration()
	_sync_original_visual_body_visibility()
	_configure_enchantment_visuals()


func activate(config: Dictionary, world_position: Vector3) -> void:
	configure(config)
	collision_mask = projectile_collision_mask
	for exception in _tracked_collision_exceptions:
		# 对象池保留的碰撞例外可能指向已死亡并释放的上一任发射者；Godot
		# 会把服务端列表中的对象变成null占位，连枚举都会触发body=null报错。
		if is_instance_valid(exception):
			remove_collision_exception_with(exception)
	_tracked_collision_exceptions.clear()
	if shooter is PhysicsBody3D:
		_add_tracked_collision_exception(shooter as PhysicsBody3D)
	var ignored: Variant = fate_behavior.get("ignore_body")
	if is_instance_valid(ignored) and ignored is PhysicsBody3D and ignored != shooter:
		_add_tracked_collision_exception(ignored)
	_active = true
	_sync_hostile_group()
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	global_position = world_position
	velocity = Vector3.ZERO
	_sync_visual_orientation()
	if _visual != null:
		var resolved_visual_color := _bullet_visual_color()
		_visual.activate(global_position, resolved_visual_color, _visual_scale_factor(), _bullet_visual_context())
		_sync_original_visual_body_visibility()
	# 独立实例默认点亮。池化实例由 acquire 在首绘前分配名额。
	_light_budget_active = true
	_apply_light_budget()
	if _enchantment_visuals != null:
		_enchantment_visuals.set_emitting(true)
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", false)


func _sync_hostile_group() -> void:
	if hostile and not is_in_group("hostile_projectile_3d"):
		add_to_group("hostile_projectile_3d")


func _ready() -> void:
	_sync_hostile_group()
	collision_layer = 8
	collision_mask = projectile_collision_mask
	if shooter is PhysicsBody3D:
		_add_tracked_collision_exception(shooter as PhysicsBody3D)
	_build_visual()
	_built = true
	_rebuild_carried_weapon()
	_apply_visual_configuration()
	_sync_original_visual_body_visibility()
	_sync_visual_orientation()
	_configure_enchantment_visuals()
	if _enchantment_visuals != null:
		_enchantment_visuals.set_emitting(_active)


func _physics_process(delta: float) -> void:
	if not _active:
		return
	if hostile and NarrativeDirector != null and NarrativeDirector.holds_enemy_combat():
		_retire()
		return
	if _is_crushing_rock():
		_rock_clock += delta
		_tick_rock_hits()
		if not _active:
			return
		if _rock_waiting:
			if _rock_pending_hits.is_empty():
				_retire()
			return
	if _turret_active:
		_tick_turret(delta)
		return
	_lifetime += delta
	# 子弹最大存活时间：默认下限 1.0 秒；命运卡行为可注入更长的 home_lifetime（如追踪弹 5 秒）。
	# 有射程字段时，生存时间按「飞满射程」反推并留 50% 余量 —— 否则固定 1 秒会把远射武器提前掐断
	# （例：狙击 60 m ÷ 23 m·s⁻¹ = 2.6 s，远超 1 s）。距离本身仍由 `range_m` 判定，这里只是兜底。
	var max_lifetime := maxf(1.0, float(fate_behavior.get("home_lifetime", 1.0)))
	if range_m > 0.0:
		max_lifetime = maxf(max_lifetime, range_m / maxf(1.0, speed) * 1.5)
	if _lifetime >= max_lifetime:
		if not _returning and bool(fate_behavior.get("spawn_turret_on_land", false)):
			_become_turret()
		elif not _returning and bool(fate_behavior.get("home_on_land", false)):
			_begin_return()
		else:
			expired.emit()
			_finish_flight()
		return
	_tick_attached_gun(delta)
	if _returning:
		if not is_instance_valid(shooter):
			_finish_flight()
			return
		var destination := _return_destination()
		if global_position.distance_to(destination) <= maxf(0.72, speed * delta):
			if is_instance_valid(source_weapon):
				source_weapon.refund_projectile_ammo(int(fate_behavior.get("refund_ammo", 0)), source_weapon_tree)
			_finish_flight()
			return
		direction = (destination - global_position).normalized()
	elif (bullet_tags.has("homing") or bool(fate_behavior.get("homing", false))) and not hostile:
		var target := _nearest_target()
		if target != null:
			var desired := (target.global_position + Vector3(0, 0.68, 0) - global_position).normalized()
			var homing_rate := lerpf(1.6, 7.0, clampf(float(fate_behavior.get("homing_strength", 0.3)), 0.0, 1.0))
			direction = direction.slerp(desired, minf(1.0, delta * homing_rate)).normalized()
	_sync_visual_orientation()
	if _resolve_initial_overlap():
		return
	velocity = direction * speed
	if bool(fate_behavior.get("rock_projectile", false)) and not _returning:
		_rock_vertical_speed -= 18.0 * delta
		velocity.y = _rock_vertical_speed
		if is_instance_valid(_visual):
			_visual.call("roll", speed * delta / (ROCK_COLLISION_RADIUS_M * _collision_scale_factor()))
	var step := velocity * delta
	if is_finite(_level_flight_y):
		step.y = move_toward(global_position.y, _level_flight_y, speed * delta * 0.36) - global_position.y
	# 射程上限：按实际飞行路径长度累计（含反弹折线）。榴弹类到点自动引爆，其余直接消失。
	# 回旋镖返航（_returning）不受射程限制，否则会被掐在半路。
	var last_pistol_step := false
	if not _returning and range_m > 0.0:
		# 到达射程的最后一个物理步也需扫完剩余距离，再回收。
		last_pistol_step = _pistol_standard and _traveled + step.length() >= range_m
		if last_pistol_step:
			step = step.limit_length(maxf(0.0, range_m - _traveled))
		_traveled += step.length()
		if _traveled >= range_m and not last_pistol_step:
			_expire_at_range()
			return
	var previous_position := global_position
	var graze := _enemy_graze(step)
	if not graze.is_empty():
		global_position += step * float(graze["fraction"])
		if _uses_pistol_plain_visual():
			_leave_smoke(previous_position)
		for oil_world: Node in get_tree().get_nodes_in_group("special_item_world_3d"):
			oil_world.call("ignite_bullet_segment", previous_position, global_position)
		_hit_target(graze["collider"], graze)
		return
	var collision := _move_through_rock_targets(step) if _is_crushing_rock() and not _returning else move_and_collide(step)
	if not _active or _rock_waiting:
		return
	if _uses_pistol_plain_visual():
		_leave_smoke(previous_position)
	if damage > 0:
		for oil_world: Node in get_tree().get_nodes_in_group("special_item_world_3d"):
			oil_world.call("ignite_bullet_segment", previous_position, global_position)
	if collision == null:
		if last_pistol_step:
			_expire_at_range()
			return
		# Electric child projectiles are short-lived, low-speed radial bullets. Keep a
		# narrow shape-query fallback for the rare frame where CharacterBody3D motion
		# does not return a KinematicCollision3D (pool checkout / moving target / a
		# manually stepped verification scene). The target group is still authoritative
		# and _hit_target remains the single damage/root path.
		if _resolve_target_overlap_for_electric():
			return
		return
	if bullet_tags.has("electric"):
		var electric_collider := collision.get_collider() as Node
	# 物理命中上下文（先于反弹方向变化），供命中特效读取法线/接触点。
	var hit_context := {"normal": collision.get_normal(), "position": collision.get_position()}
	var collider := collision.get_collider() as Node
	if collider == shooter:
		return
	if fate_behavior.has("floor_burst"):
		_land_floor_burst(collision.get_normal(), collision.get_position(), collider)
		_finish_flight()
		return
	if _hit_reactive_surface(collider, hit_context):
		return
	if collider != null and collider.has_method("take_damage"):
		_hit_target(collider, hit_context)
		return
	if bool(fate_behavior.get("rock_projectile", false)) and collision.get_normal().y > 0.55:
		_rock_vertical_speed = 0.0
		var planar := Vector3(direction.x, 0.0, direction.z).normalized() * speed * delta
		var ground_collision := _move_through_rock_targets(planar) if _is_crushing_rock() else move_and_collide(planar)
		if not _active or _rock_waiting:
			return
		if ground_collision != null:
			var obstacle := ground_collision.get_collider() as Node
			if _hit_reactive_surface(obstacle, {"normal": ground_collision.get_normal(), "position": ground_collision.get_position()}):
				return
			if obstacle != null and obstacle.has_method("take_damage"):
				_hit_target(obstacle)
			else:
				_hit_surface(ground_collision.get_normal())
		return
	_hit_surface(collision.get_normal(), hit_context)


func _expire_at_range() -> void:
	if _is_explosive_payload():
		_explode()
	else:
		expired.emit()
	_finish_flight()


## 对敌擦边是连续形状查询，而不是第二个物理实体。只加水平半径，不能扩大垂直范围。
func _enemy_graze(step: Vector3) -> Dictionary:
	if damage <= 0 or step.is_zero_approx() or not _is_round_bullet() or fate_behavior.has("floor_burst"):
		return {}
	if (collision_mask & COLLISION_LAYER_ENEMY) == 0 or _collision_shape == null:
		return {}
	var native := _collision_shape.shape as CylinderShape3D
	if native == null:
		return {}
	var space := get_world_3d().direct_space_state
	_enemy_graze_cylinder.radius = native.radius + ENEMY_GRAZE_ALLOWANCE_M
	_enemy_graze_cylinder.height = native.height
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _enemy_graze_cylinder
	q.transform = _collision_shape.global_transform
	q.collision_mask = COLLISION_LAYER_ENEMY
	var excluded: Array[RID] = [get_rid()]
	if is_instance_valid(shooter) and shooter is PhysicsBody3D:
		excluded.append(shooter.get_rid())
	for body in _tracked_collision_exceptions:
		if is_instance_valid(body):
			excluded.append(body.get_rid())
	q.exclude = excluded
	var hit := space.get_rest_info(q)
	var fraction := 0.0
	if hit.is_empty():
		q.motion = step
		var span := space.cast_motion(q)
		if span.size() < 2 or span[1] >= 1.0:
			return {}
		fraction = minf(1.0, span[1] + 0.001 / step.length())
		q.motion = Vector3.ZERO
		q.transform.origin += step * fraction
		hit = space.get_rest_info(q)
	if hit.is_empty():
		return {}
	var target := instance_from_id(int(hit.get("collider_id", 0))) as Node3D
	if not is_instance_valid(target) or not target.has_method("take_damage") or (_returning and _return_hit_ids.has(target.get_instance_id())):
		return {}
	var owner: Node3D = ((target as EnemyHitVolume3D).owner_enemy as Node3D) if target is EnemyHitVolume3D else target
	if _target_is_dead(owner):
		return {}
	# Native collision wins ties, including thin cover in front of a grazing shot.
	if move_and_collide(step * fraction, true) != null:
		return {}
	var ray := PhysicsRayQueryParameters3D.create(q.transform.origin, hit["point"], collision_mask & ~COLLISION_LAYER_ENEMY)
	ray.exclude = excluded
	ray.hit_from_inside = true
	if not space.intersect_ray(ray).is_empty():
		return {}
	return {"collider": target, "fraction": fraction, "position": hit["point"], "normal": hit["normal"]}


func _is_crushing_rock() -> bool:
	return bool(fate_behavior.get("rock_projectile", false)) and not bool(fate_behavior.get("rock_shatter", false))


func _rock_target(collider: Node) -> Node3D:
	var target := collider as Node3D
	if collider is EnemyHitVolume3D:
		target = (collider as EnemyHitVolume3D).owner_enemy as Node3D
	if not is_instance_valid(target) or target == shooter or not target.is_in_group(target_group):
		return null
	if not target.has_method("take_projectile_damage") and not target.has_method("take_damage"):
		return null
	return target


## Use native collision order: each enemy body is ignored only after contact, never walls.
func _move_through_rock_targets(step: Vector3) -> KinematicCollision3D:
	var remaining := step
	for contact in range(ROCK_MAX_CONTACTS_PER_SWEEP):
		var collision := move_and_collide(remaining)
		if collision == null:
			return null
		var body := collision.get_collider() as PhysicsBody3D
		if body == null or _rock_target(body) == null:
			return collision
		var hit_context := {"normal": collision.get_normal(), "position": collision.get_position()}
		remaining = collision.get_remainder()
		_add_tracked_collision_exception(body)
		_hit_target(body, hit_context)
		if not _active or _rock_waiting or remaining.is_zero_approx():
			return null
	return null


func _start_rock_hits(target: Node3D, collider: Node, hit_context: Dictionary) -> void:
	var target_id := target.get_instance_id()
	if _rock_target_ids.has(target_id) or _target_is_dead(target) or damage <= 0:
		return
	_rock_target_ids[target_id] = true
	if target.has_method("can_absorb_projectile") and bool(target.call("can_absorb_projectile", bullet_tags)):
		if target.has_method("on_projectile_absorbed"):
			target.call("on_projectile_absorbed", _rock_tick_damage)
		_spawn_hit_effect(collider, METAL_SPARK_SIZE_ABSORB, hit_context)
		_finish_flight()
		return
	_hit_any = true
	_rock_pending_hits[target_id] = {"count": 1, "next": _rock_clock + ROCK_HIT_INTERVAL, "direction": direction}
	var weight := _apply_direct_damage(target, _rock_tick_damage, direction, hit_knockback)
	if not _active or not is_instance_valid(target):
		return
	var outbound_damage := damage
	damage = _rock_tick_damage
	_apply_secondary_effect(target)
	_apply_fate_on_hit(target)
	damage = outbound_damage
	hit_confirmed.emit(target, _rock_tick_damage, critical)
	_spawn_hit_effect(collider, METAL_SPARK_SIZE_TARGET, hit_context, null, weight)


func _tick_rock_hits() -> void:
	for target_id: int in _rock_pending_hits.keys():
		var target := instance_from_id(target_id) as Node3D
		if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() or _target_is_dead(target):
			_rock_pending_hits.erase(target_id)
			continue
		var entry: Dictionary = _rock_pending_hits[target_id]
		if _rock_clock + 0.000001 < float(entry["next"]):
			continue
		entry["count"] = int(entry["count"]) + 1
		entry["next"] = float(entry["next"]) + ROCK_HIT_INTERVAL
		if int(entry["count"]) >= _rock_hit_limit:
			_rock_pending_hits.erase(target_id)
		_apply_direct_damage(target, _rock_tick_damage, entry["direction"], 0.0)
		if not _active:
			return
		if is_instance_valid(target):
			hit_confirmed.emit(target, _rock_tick_damage, critical)
		if not _active:
			return


func _apply_direct_damage(collider: Node, amount: int, hit_direction: Vector3, knockback: float) -> int:
	var body := _hit_body(collider)
	var before := body.current_hp if is_instance_valid(body) else 0
	var attacker: Node3D = shooter if is_instance_valid(shooter) and not (hits_allies and _is_ally_target(collider)) else null
	if collider.has_method("take_projectile_damage"):
		collider.call("take_projectile_damage", amount, critical, hit_direction, bullet_tags, fate_behavior, attacker, knockback)
	else:
		if attacker != null and collider.has_method("notify_attacked_by"):
			collider.call("notify_attacked_by", attacker)
		collider.call("take_damage", amount, critical, hit_direction, knockback)
	# Sample only direct damage, before any secondary triggers or talent callbacks.
	if is_instance_valid(body) and body.current_hp < before:
		return body.impact_weight(before - body.current_hp, critical, knockback)
	return -1


func _hit_target(collider: Node, hit_context: Dictionary = {}) -> void:
	if not _active:
		return
	if _is_crushing_rock() and not _returning:
		var target := _rock_target(collider)
		if target != null:
			_start_rock_hits(target, collider, hit_context)
			return
	if _returning and (damage <= 0 or _return_hit_ids.has(collider.get_instance_id())):
		return
	if collider != null:
		if collider.has_method("can_absorb_projectile") and bool(collider.call("can_absorb_projectile", bullet_tags)):
			if collider.has_method("on_projectile_absorbed"):
				collider.call("on_projectile_absorbed", damage)
			_spawn_hit_effect(collider, METAL_SPARK_SIZE_ABSORB, hit_context)
			if bool(fate_behavior.get("rock_shatter", false)):
				_shatter_rock()
			_finish_flight()
			return
		if bool(fate_behavior.get("size_growth", false)) and is_instance_valid(source_weapon_tree):
			var growth := minf(float(fate_behavior.get("max_fate_scale", 3.0)), 1.0 + source_weapon_tree.growth_stacks * float(fate_behavior.get("growth_per_hit", 0.2)))
			_flight_base_damage = maxi(1, int(_ungrown_damage * growth))
			damage = maxi(0, int(_flight_base_damage * float(fate_behavior.get("return_damage_multiplier", 0.6)))) if _returning else maxi(1, int(_flight_base_damage * float(fate_behavior.get("outbound_damage_multiplier", 1.0))))
		_hit_any = true
		if _returning:
			_return_hit_ids[collider.get_instance_id()] = true
		var shock_target := collider as Player3D
		var root_seconds := float(fate_behavior.get("electric_root_seconds", 0.0))
		var previous_hp := shock_target.current_hp if shock_target != null and root_seconds > 0.0 else 0
		var enemy := collider as Enemy3D if _talent_attack != null else null
		var hp_before := enemy.current_hp if enemy != null else 0
		var actual_knockback := hit_knockback
		if enemy != null:
			if _talent_hit_ids.has(enemy.get_instance_id()):
				return
			_talent_hit_ids[enemy.get_instance_id()] = true
			var resolver := _talent_attack.resolver.get_ref() as WeaponTalentCombat3D
			if is_instance_valid(resolver):
				actual_knockback = resolver.knockback(_talent_attack, enemy, hit_knockback, bool(fate_behavior.get("talent_shock_front", false)))
			if bool(fate_behavior.get("talent_close_pierce", false)) and _traveled > 7.0:
				_pierces_left = 0
		var weight := _apply_direct_damage(collider, damage, direction, actual_knockback)
		if is_instance_valid(enemy) and enemy.current_hp < hp_before:
			_talent_hit_confirmed = true
			_talent_attack.dispatch("hit", self, enemy, _talent_generation)
			if hp_before > 0 and enemy.current_hp <= 0:
				_talent_attack.dispatch("kill", self, enemy, _talent_generation)
		if previous_hp > 0 and is_instance_valid(shock_target) and shock_target.current_hp < previous_hp:
			shock_target.apply_electric_root(root_seconds)
		_apply_secondary_effect(collider)
		_apply_fate_on_hit(collider)
		if bool(fate_behavior.get("rock_shatter", false)):
			_shatter_rock()
			_retire()
			return
		hit_confirmed.emit(collider, damage, critical)
		_spawn_hit_effect(collider, METAL_SPARK_SIZE_TARGET, hit_context, null, weight)
		if bool(fate_behavior.get("spawn_turret_on_land", false)):
			var body := _hit_body(collider)
			_become_turret(true, weight >= 0 and is_instance_valid(body) and body.is_zombie_family())
			return
		if _returning:
			if collider is PhysicsBody3D:
				_add_tracked_collision_exception(collider as PhysicsBody3D)
			return
		if bool(fate_behavior.get("return_on_hit", false)) or bool(fate_behavior.get("return_to_player", false)) or bool(fate_behavior.get("home_on_land", false)):
			_begin_return()
			if bool(fate_behavior.get("return_on_hit", false)) and damage > 0:
				_hit_target(collider, hit_context)
			global_position += direction * 0.28
			return
		if _pierces_left > 0:
			_pierces_left -= 1
			if _talent_attack != null:
				_talent_attack.dispatch("pierce", self, enemy, _talent_generation)
			if collider is PhysicsBody3D:
				_add_tracked_collision_exception(collider as PhysicsBody3D)
			global_position += direction * 0.28
			return
		if _is_explosive_payload():
			_explode()
		_finish_flight()
		return


## A solid cover hit keeps surface bounce/retirement. It is never a combat target.
func _hit_reactive_surface(collider: Node, context: Dictionary) -> bool:
	if collider == null or not collider.has_meta("surface_hit_owner"):
		return false
	var surface: Node = collider.get_meta("surface_hit_owner")
	if not hostile and not _returning and is_instance_valid(surface):
		surface.call("take_hit_at", damage, direction, context.position)
	_hit_surface(context.normal, context)
	return true


func _hit_surface(normal: Vector3, hit_context: Dictionary = {}) -> void:
	# 撞墙炸散（Gun Nut 的「大 jammed 弹」）。原作原文：
	#   "they also fire a larger jammed bullet that **explodes into non-jammed bullets
	#    in all directions upon hitting an obstacle**"
	# 默认关闭：只有 `fate_behavior.shatter_on_wall = true` 的子弹走这条，
	# 其余所有子弹（玩家武器、Boss、既有敌人）行为逐字不变。
	if bool(fate_behavior.get("shatter_on_wall", false)):
		_shatter_into_ring()
		_finish_flight()
		return
	if bool(fate_behavior.get("rock_shatter", false)):
		_shatter_rock()
		_retire()
		return
	if _returning:
		return
	if _bounces_left > 0:
		direction = direction.bounce(normal).normalized()
		damage = maxi(1, int(damage * float(fate_behavior.get("bounce_damage_scale", 0.85))))
		_sync_visual_orientation()
		_bounces_left -= 1
		# 反弹：打在**表面**上 ⇒ 金属火星（没有 collider，直接指定）
		_spawn_effect(
			VfxPool3D.FX01_METAL_SPARK_HIT, global_position, bullet_color,
			METAL_SPARK_SIZE_BOUNCE, hit_context
		)
		return
	if bool(fate_behavior.get("spawn_turret_on_land", false)):
		_become_turret()
		return
	if bool(fate_behavior.get("return_to_player", false)) or bool(fate_behavior.get("home_on_land", false)):
		_begin_return()
		return
	if _is_explosive_payload():
		_explode()
	# 落地：打在**表面**上 ⇒ 金属火星
	_spawn_effect(
		VfxPool3D.FX01_METAL_SPARK_HIT, global_position, bullet_color,
		METAL_SPARK_SIZE_SURFACE, hit_context
	)
	_finish_flight()


## 处理投射物出生帧的物理重叠。
##
## 发射点通常已经离开发射者，但枪口贴墙、近距离朝目标开火以及池化复借时，
## 弹体可能在第一帧就处于某个碰撞体内部。若直接 move_and_collide()，这类重叠
## 不一定返回 KinematicCollision3D，表现就是「弹体穿过目标」或电击链完全不触发。
## 只消费一次；发射者和显式 ignore_body 已经通过碰撞例外排除。
## floor_burst 的出生重叠不能当成落地：母弹必须先飞到真实地面接触，不能在出生点
## 因为贴近地面而提前吞掉八向电击释放。
func _resolve_initial_overlap() -> bool:
	if _initial_overlap_checked:
		return false
	_initial_overlap_checked = true
	if not _active or _collision_shape == null or _collision_shape.shape == null:
		return false
	if not is_inside_tree() or get_world_3d() == null:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _collision_shape.shape
	query.transform = _collision_shape.global_transform
	query.collision_mask = collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var excluded: Array[RID] = [get_rid()]
	for exception in _tracked_collision_exceptions:
		if is_instance_valid(exception):
			excluded.append(exception.get_rid())
	query.exclude = excluded
	var overlaps := get_world_3d().direct_space_state.intersect_shape(query, 16)
	if overlaps.is_empty():
		return false
	for overlap in overlaps:
		var collider := overlap.get("collider") as Node
		if collider == null or collider == shooter:
			continue
		# 地面爆发必须由飞行中的实际接触触发；出生重叠只完成一次检查，
		# 不把弹体在枪口/出生点的贴地状态误判成落地。
		if fate_behavior.has("floor_burst"):
			return false
		if _hit_reactive_surface(collider, {"position": global_position, "normal": -direction}):
			return true
		if collider.has_method("take_projectile_damage") or collider.has_method("take_damage"):
			if _is_crushing_rock() and _rock_target(collider) != null:
				if collider is PhysicsBody3D:
					_add_tracked_collision_exception(collider as PhysicsBody3D)
				_hit_target(collider, {"position": global_position, "normal": Vector3.ZERO})
				if not _active or _rock_waiting:
					return true
				continue
			_hit_target(collider, {"position": global_position, "normal": Vector3.ZERO})
			return true
	return false


## 电击子弹的窄范围目标兜底。
##
## `move_and_collide()` 在手动步进、对象池复借或移动目标的边界帧可能没有返回
## KinematicCollision3D，但电击子弹仍然已经进入目标判定体。这里重新使用当前
## 投射物形状、collision_mask、target_group 和发射者排除规则；实际伤害与定身
## 仍统一从 `_hit_target()` 进入，避免兜底路径产生第二套命中语义。
func _resolve_target_overlap_for_electric() -> bool:
	if not bullet_tags.has("electric") or not _active or _collision_shape == null or _collision_shape.shape == null:
		return false
	if not is_inside_tree() or get_world_3d() == null:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _collision_shape.shape
	query.transform = _collision_shape.global_transform
	query.collision_mask = projectile_collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var excluded: Array[RID] = [get_rid()]
	for exception in _tracked_collision_exceptions:
		if is_instance_valid(exception):
			excluded.append(exception.get_rid())
	query.exclude = excluded
	var overlaps := get_world_3d().direct_space_state.intersect_shape(query, 16)
	for overlap in overlaps:
		var collider := overlap.get("collider") as Node
		if collider == null or collider == shooter:
			continue
		var target: Node = collider
		while target != null and not target.is_in_group(target_group):
			target = target.get_parent()
		if target == null or target == shooter:
			continue
		if _target_is_dead(target as Node3D):
			continue
		if not target.has_method("take_projectile_damage") and not target.has_method("take_damage"):
			continue
		_hit_target(target, {"position": global_position, "normal": -direction})
		return true
	# PhysicsShapeQuery 在手动推进/对象池复借的边界帧可能读到上一帧的
	# broad-phase。电击是短程径向弹，补一条基于目标组和实际碰撞形状的窄
	# 几何判定：仍严格检查目标组、投射物 mask、发射者排除和死亡状态，
	# 伤害/定身仍只走 _hit_target，避免产生第二套命中语义。
	for candidate in get_tree().get_nodes_in_group(target_group):
		var candidate_3d := candidate as Node3D
		var candidate_body := candidate as CollisionObject3D
		if candidate_3d == null or candidate == shooter or candidate_body == null:
			continue
		if (candidate_body.collision_layer & projectile_collision_mask) == 0:
			continue
		if _target_is_dead(candidate_3d):
			continue
		if not candidate.has_method("take_projectile_damage") and not candidate.has_method("take_damage"):
			continue
		if _electric_target_geometry_overlaps(candidate_3d):
			_hit_target(candidate, {"position": global_position, "normal": -direction})
			return true
	return false


func _electric_target_geometry_overlaps(target: Node3D) -> bool:
	var cylinder := _collision_shape.shape as CylinderShape3D
	var sphere := _collision_shape.shape as SphereShape3D
	var origin := _collision_shape.global_position
	var shapes := target.find_children("*", "CollisionShape3D", true, false)
	if bullet_tags.has("electric") and _lifetime > 0.30 and _lifetime < 0.34:
		print("PROJECTILE_ELECTRIC_GEOMETRY target=%s shapes=%d projectile=%s" % [str(target), shapes.size(), str(global_position)])
	for node in shapes:
		var shape_node := node as CollisionShape3D
		if shape_node == null or shape_node.disabled or shape_node.shape == null:
			continue
		var shape := shape_node.shape
		var center := shape_node.global_position
		if shape is CapsuleShape3D:
			var capsule := shape as CapsuleShape3D
			# 保留原电击目标胶囊的 0.46 m 最小容差；它是目标侧规则，不是弹体 Y 缩放。
			var half_segment := maxf(0.0, capsule.height * 0.5 - capsule.radius)
			if _electric_round_target_overlaps(origin - center, half_segment, maxf(capsule.radius, 0.46)):
				return true
			continue
		if shape is SphereShape3D:
			if _electric_round_target_overlaps(origin - center, 0.0, (shape as SphereShape3D).radius):
				return true
			continue
		if shape is BoxShape3D:
			var box := shape as BoxShape3D
			var local := shape_node.global_transform.affine_inverse() * origin
			var closest := Vector3(
				clampf(local.x, -box.size.x * 0.5, box.size.x * 0.5),
				clampf(local.y, -box.size.y * 0.5, box.size.y * 0.5),
				clampf(local.z, -box.size.z * 0.5, box.size.z * 0.5)
			)
			if cylinder != null:
				# 仅为直立盒做几何兜底；有俯仰的盒交给前面的原生形状查询。
				# 水平距离与垂直间距分别判断，不能再拿半径当作 Y 方向容差。
				if absf(shape_node.global_basis.y.normalized().dot(Vector3.UP)) < 0.9999:
					continue
				var gap := shape_node.global_basis * (local - closest)
				if absf(gap.y) <= cylinder.height * 0.5 and Vector2(gap.x, gap.z).length_squared() <= cylinder.radius * cylinder.radius:
					return true
			elif sphere != null and local.distance_squared_to(closest) <= sphere.radius * sphere.radius:
				return true
			continue
	# 保留原无形状目标代理的固定兜底范围；它不随弹体放大，也不用于已有形状的目标。
	var horizontal_distance := Vector2(origin.x - target.global_position.x, origin.z - target.global_position.z).length()
	return shapes.is_empty() and horizontal_distance <= 0.58 and absf(origin.y - target.global_position.y) <= 1.0


## 直立胶囊 = 垂直轴线段 + 球半径。球体则是长度为零的线段。
## 使用线段到实际投射物圆柱的最短距离；扩大 X/Z 不会扩大 Y 接触容差。
func _electric_round_target_overlaps(offset: Vector3, half_segment: float, target_radius: float) -> bool:
	var horizontal := Vector2(offset.x, offset.z).length()
	var vertical := maxf(0.0, absf(offset.y) - half_segment)
	var cylinder := _collision_shape.shape as CylinderShape3D
	if cylinder != null:
		var gap := Vector2(maxf(0.0, horizontal - cylinder.radius), maxf(0.0, vertical - cylinder.height * 0.5))
		return gap.length_squared() <= target_radius * target_radius
	var sphere := _collision_shape.shape as SphereShape3D
	if sphere != null:
		var radius := sphere.radius + target_radius
		return Vector2(horizontal, vertical).length_squared() <= radius * radius
	return false


func _add_tracked_collision_exception(body: PhysicsBody3D) -> void:
	if not is_instance_valid(body) or body in _tracked_collision_exceptions:
		return
	add_collision_exception_with(body)
	_tracked_collision_exceptions.append(body)


## 敌我通吃时，这一发是否打在**敌对怪**身上（而不是玩家 / 墙）。
## 命中动画受击体积（`EnemyHitVolume3D`）时 collider 是代理体、自身不在 `enemy_3d` 组，
## 所以还要看它转发的 `owner_enemy` —— 只看组名会把代理体漏掉，attacker 就会传进
## `notify_attacked_by()`，把一只怪当玩家塞进 AI 目标链。
func _is_ally_target(collider: Node) -> bool:
	if not hits_allies or collider == null:
		return false
	if collider.is_in_group("enemy_3d"):
		return true
	var owner_value: Variant = collider.get("owner_enemy")
	return (
		owner_value is Node
		and is_instance_valid(owner_value)
		and (owner_value as Node).is_in_group("enemy_3d")
	)


func _apply_secondary_effect(target: Node) -> void:
	if bullet_tags.has("sticky") or bullet_tags.has("slow") or bullet_tags.has("balloon"):
		if target.has_method("apply_slow"):
			target.call("apply_slow", 0.62, 2.0)
	if bullet_tags.has("sticky") and target.has_method("apply_damage_over_time"):
		target.call("apply_damage_over_time", maxi(2, damage / 3), 2.4)
	if bullet_tags.has("pull") and shooter != null and target.has_method("apply_pull"):
		target.call("apply_pull", shooter.global_position, 3.2)


func _apply_fate_on_hit(target: Node) -> void:
	if target.has_method("apply_fate_element"):
		var elements: Dictionary = fate_behavior.get("fate_elements", {})
		for element in elements:
			# 出膛时有效的装配树和射手可能在命中前已释放。缺来源仍结算元素效果，不能把已释放对象传给带类型的接口。
			var source: WeaponAssemblyTree = source_weapon_tree if is_instance_valid(source_weapon_tree) else null
			var attacker: Node3D = shooter if is_instance_valid(shooter) else null
			target.call("apply_fate_element", element, elements[element], _flight_base_damage, source, attacker)
	var attached: Dictionary = fate_behavior.get("attached_gun", {})
	if bool(attached.get("fire_on_hit", false)) and not _attached_hit_fired:
		_attached_hit_fired = true
		_fire_attached_gun(attached, direction)
	if bool(fate_behavior.get("chain_lightning", false)):
		_apply_chain_lightning(target)
	if is_instance_valid(source_weapon_tree):
		source_weapon_tree.record_growth_result(true, fate_behavior)
		var attachment := source_weapon_tree.claim_attachment_trigger("hit", target) if bool(fate_behavior.get("fate_attachment_hit_trigger", false)) else {}
		if attachment.has("pull_strength") and target.has_method("apply_pull") and is_instance_valid(shooter):
			target.call("apply_pull", shooter.global_position, float(attachment["pull_strength"]))
		var count := int(attachment.get("bullet_count", 0))
		if randf() < float(attachment.get("copy_chance", 0.0)):
			count += 1
		for index in range(count):
			var angle := (float(index) - float(count - 1) * 0.5) * float(attachment.get("spread", 0.0))
			_spawn_child_projectile(direction.rotated(Vector3.UP, angle), damage, bullet_color)


func _apply_chain_lightning(first_target: Node) -> void:
	var chain_count := maxi(0, int(fate_behavior.get("chain_count", 3)))
	var chain_range := maxf(1.0, float(fate_behavior.get("chain_range", 150.0)) / 30.0)
	var chain_scale := clampf(float(fate_behavior.get("chain_damage_scale", 0.7)), 0.05, 1.0)
	var current := first_target as Node3D
	var visited := {first_target.get_instance_id(): true}
	var chain_damage := damage
	for _index in range(chain_count):
		var nearest: Node3D = null
		var nearest_distance := chain_range
		for value in get_tree().get_nodes_in_group(target_group):
			var candidate := value as Node3D
			if candidate == null or candidate == shooter or _target_is_dead(candidate) or visited.has(candidate.get_instance_id()):
				continue
			var distance := current.global_position.distance_to(candidate.global_position)
			if distance < nearest_distance:
				nearest = candidate
				nearest_distance = distance
		if nearest == null:
			break
		chain_damage = maxi(1, int(chain_damage * chain_scale))
		var hit_behavior := fate_behavior.duplicate()
		hit_behavior["damage_element"] = "lightning"
		var arc_start := current.global_position + Vector3.UP * 0.6
		var arc_end := nearest.global_position + Vector3.UP * 0.6
		_spawn_effect(VfxPool3D.FX01_FATE_LIGHTNING, arc_start, Color.WHITE, 1.0, {"end_position": arc_end, "delay": _index * 0.025})
		if nearest.has_method("take_projectile_damage"):
			nearest.call("take_projectile_damage", chain_damage, false, (nearest.global_position - current.global_position).normalized(), bullet_tags, hit_behavior, shooter)
		elif nearest.has_method("take_damage"):
			nearest.call("take_damage", chain_damage, false, (nearest.global_position - current.global_position).normalized())
		visited[nearest.get_instance_id()] = true
		current = nearest


func _is_explosive_payload() -> bool:
	## 命中/到期时应当引爆而不是直接消失的弹体。命中路径与射程上限共用同一判据，
	## 避免「到射程上限直接消失」与「命中就爆炸」两套条件漂移。
	return (
		bullet_tags.has("explosive") or bullet_tags.has("blackhole")
		or bullet_tags.has("balloon") or bool(fate_behavior.get("nth_explosion", false))
	)


func _explode() -> void:
	var radius := maxf(0.5, float(fate_behavior.get("explosion_radius", 90.0)) / 30.0) if fate_behavior.has("explosion_radius") else 3.0
	if bullet_tags.has("blackhole"):
		radius = 4.0
	elif bullet_tags.has("balloon"):
		radius = 3.6
	_spawn_effect(EXPLOSION_EFFECT_ASSET_ID, global_position, bullet_color, radius * 0.42)
	if MonsterAIManager != null:
		MonsterAIManager.broadcast_sound_stimulus(
			global_position, maxf(12.0, radius * 4.0), "explosion", shooter
		)
	var group_name := target_group
	for target in get_tree().get_nodes_in_group(group_name):
		if target == shooter or not target is Node3D or not target.has_method("take_damage"):
			continue
		var target_3d := target as Node3D
		var distance := global_position.distance_to(target_3d.global_position)
		if distance > radius:
			continue
		var falloff := clampf(1.0 - distance / radius, 0.25, 1.0)
		var hit_direction := (target_3d.global_position - global_position).normalized()
		var explosion_scale := float(fate_behavior.get("explosion_damage_scale", 0.72))
		if shooter != null and target.has_method("notify_attacked_by"):
			target.call("notify_attacked_by", shooter)
		if target.has_method("take_projectile_damage"):
			target.call("take_projectile_damage", maxi(1, int(damage * falloff * explosion_scale)), false, hit_direction, bullet_tags, fate_behavior, shooter)
		else:
			target.call("take_damage", maxi(1, int(damage * falloff * explosion_scale)), false, hit_direction)
		if bullet_tags.has("blackhole") and target.has_method("apply_pull"):
			target.call("apply_pull", global_position, 3.0 + falloff * 5.0)
		if bullet_tags.has("balloon") and target.has_method("apply_slow"):
			target.call("apply_slow", 0.48, 2.6)


func _nearest_target() -> Node3D:
	var best: Node3D = null
	var farthest := str(fate_behavior.get("target_mode", "nearest")) == "farthest"
	var best_distance := -1.0 if farthest else 12.0
	for candidate in get_tree().get_nodes_in_group(target_group):
		if not candidate is Node3D:
			continue
		var candidate_3d := candidate as Node3D
		if _target_is_dead(candidate_3d):
			continue
		var distance := global_position.distance_to(candidate_3d.global_position)
		if distance > 12.0:
			continue
		if farthest and not _target_visible(candidate_3d):
			continue
		if (distance > best_distance if farthest else distance < best_distance):
			best = candidate_3d
			best_distance = distance
	return best


func _target_is_dead(target: Node3D) -> bool:
	if target == null:
		return true
	if target.has_method("is_dead"):
		return bool(target.call("is_dead"))
	var hp: Variant = target.get("current_hp")
	return hp != null and float(hp) <= 0.0


func _target_visible(target: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position, target.global_position + Vector3(0, 0.68, 0), 1)
	query.exclude = [get_rid()]
	if shooter is CollisionObject3D:
		query.exclude.append(shooter.get_rid())
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == target


func _build_visual() -> void:
	# 独立子弹纯视觉 Prefab：由 ProjectilePool3D 宿主生命周期管理，不放 VfxPool 自动计时。
	# ⚠️ 视觉可能已在未入树时由 configure() 按 visual_id 建好（回落路径 configure→add_child），
	#    此处不得无条件覆盖成通用弹体，否则弹种视觉被悄悄换回默认。
	if not is_instance_valid(_visual):
		_ensure_visual(_visual_scene_for(_visual_id))
	# 一个运行时物理节点，形状在 _apply_collision_configuration() 中按本发行为选择。
	# 视觉 Prefab 不拥有任何碰撞；普通圆柱与特殊球复借时使用同一节点。
	_collision_shape = CollisionShape3D.new()
	add_child(_collision_shape)


## 挂载/替换弹体视觉实例：释放旧实例，按目标 Prefab 重建。
## 池化复借时同种弹药（visual_id 不变）零成本——由 _sync_visual_route 拦在调用之前。
func _ensure_visual(scene: PackedScene) -> void:
	if _visual != null and is_instance_valid(_visual):
		# 延迟释放前先灭旧灯，避免同帧切弹种时与附魔灯重叠。
		if _visual.has_method("deactivate"):
			_visual.call("deactivate")
		_visual.visible = false
		_visual.queue_free()
	_visual = scene.instantiate() as VfxEffectBase3D
	add_child(_visual)
	# 新实例默认点亮；换弹种后仍须服从当前预算名额（同帧切弹种不放大灯数）。
	_apply_light_budget()


## 全局子弹灯预算：`ProjectilePool3D` 每帧按相机距离分配，只让最近的 N 发真正开灯。
## 只作用于灯的能量与可见性 —— 弹体、面片、碰撞、伤害、生命周期一律不变。
func set_light_budget(active: bool) -> void:
	if _light_budget_active == active:
		return
	_light_budget_active = active
	_apply_light_budget()


func _apply_light_budget() -> void:
	if _visual != null and _visual.has_method("set_light_budget"):
		_visual.call("set_light_budget", _light_budget_active)
	# 附魔弹的主体灯被 `suppress_body_light` 熄掉、由附魔灯接管 ⇒ 名额必须同时下发到附魔层，
	# 否则「预算 N 盏」只数得住主体灯，附魔弹的灯整批漏网（2026-12-10 修）。
	# 下发后语义仍是「一发一个名额」，与「一弹一灯」的既有设计一致。
	if _enchantment_visuals != null and _enchantment_visuals.has_method("set_light_budget"):
		_enchantment_visuals.call("set_light_budget", _light_budget_active)


## 查询：这一发当前是否持有灯预算名额。供验收/调试读取，不参与任何玩法判定。
func is_light_budget_active() -> bool:
	return _light_budget_active


## visual_id → 弹体视觉 Prefab；未登记的 id 一律回落通用弹体（不报错、不中断开火）。
func _visual_scene_for(visual_id: String) -> PackedScene:
	if visual_id == VfxPool3D.FX01_BULLET_ELECTRIC:
		return BULLET_VISUAL_SCENE
	if BULLET_VISUAL_REGISTRY.has(visual_id):
		return BULLET_VISUAL_REGISTRY[visual_id] as PackedScene
	return BULLET_VISUAL_SCENE


## 按 config.visual_id 切换弹体视觉（缺省 "" = 通用弹体，与未接入弹种前的行为一致）。
func _sync_visual_route(config: Dictionary) -> void:
	var requested := "fate_rock" if bool(fate_behavior.get("rock_projectile", false)) else String(config.get("visual_id", ""))
	if requested == _visual_id and is_instance_valid(_visual):
		return
	_visual_id = requested
	_ensure_visual(_visual_scene_for(_visual_id))


## 弹体视觉总尺寸 = 弹种/命运倍率 × 枪身档位倍率（枪身维度：榴弹更大 / 霰弹更大等）
## × 调用方直给的纯视觉倍率（敌弹的关卡档，见 `visual_scale`）。
func _visual_scale_factor() -> float:
	return (
		_base_scale_factor()
		* float(_gun_bullet_geometry.get("scale", 1.0))
		* visual_scale
	)


## 碰撞半径倍率与视觉同源（弹种 / 命运 / 枪身族 / 敌弹倍率）。
## 保留 2026-11-09 的水平命中范围，不能为了防碰地而缩小判定半径。
## 2026-12-09 修订：普通弹只把这个倍率用于 X/Z 半径，Y 厚度绝不乘它；
## 滚石和主动落地母弹仍用原球形。不得再拆第二份倍率表。
func _collision_scale_factor() -> float:
	return _visual_scale_factor()


## 弹种 × 命运：视觉与碰撞共用的底座倍率。
func _base_scale_factor() -> float:
	var scale_factor := 1.55 if bullet_tags.has("balloon") else 1.0
	return scale_factor * _fate_size_multiplier()


func _fate_size_multiplier() -> float:
	var size := float(fate_behavior.get("fate_scale", 1.0))
	if bool(fate_behavior.get("rock_projectile", false)):
		size *= float(fate_behavior.get("rock_size_multiplier", 1.0))
	return clampf(size, 0.35, 4.0)


func _uses_enchantment_body_visual() -> bool:
	return false # Standard enchantments no longer replace the circular body.


func _has_enchantment_body_tint() -> bool:
	return not _plain_enchant_visual and _visual_id == "mod_bullet_standard" and not _enchant_attributes.is_empty()


## 玩家普通标准手枪的视觉样式（梭形、短径 25%、留烟）；附魔后的玩家标准手枪弹
## 在普通外观开关下也走同一套，只保留功能差异。不改射速/散布/射程/伤害。
func _uses_pistol_plain_visual() -> bool:
	return _pistol_standard or (_plain_enchant_visual \
		and bool(_gun_bullet_geometry.get("pistol", false)) \
		and _visual_id == "mod_bullet_standard")


## 出膛时的弹体主色（枪口闪光取色用）。滚石使用真实石材色，不把普通弹色误当石材颜色。
## 玩家附魔普通外观下，飞行弹体/图标使用普通弹色，但枪口仍保留附魔混色反馈。
func get_body_presentation_color() -> Color:
	if _visual is VfxFateRock3D:
		return (_visual as VfxFateRock3D).get_body_color()
	if _visual_id == "mod_bullet_standard" and not _enchant_attributes.is_empty():
		return PROJECTILE_ENCHANT_VISUALS.body_tint(_enchant_attributes)
	return _bullet_visual_color()


func _bullet_visual_color() -> Color:
	if _has_enchantment_body_tint():
		return PROJECTILE_ENCHANT_VISUALS.body_tint(_enchant_attributes)
	return bullet_color


func _sync_original_visual_body_visibility() -> void:
	if _visual == null:
		return
	var uses_enchantment_body := _uses_enchantment_body_visual()
	_visual.visible = not uses_enchantment_body


func _leave_smoke(start: Vector3) -> void:
	var pool := _resolve_vfx_pool()
	if pool != null:
		_pistol_trail_id = pool.leave_pistol_smoke(start, global_position, speed, _pistol_trail_id)


func _bullet_visual_context() -> Dictionary:
	var pistol := _uses_pistol_plain_visual()
	var mark := ""
	if not hostile:
		if _visual_id != "mod_bullet_standard":
			mark = _visual_id
		elif not _enchant_attributes.is_empty() and not _plain_enchant_visual:
			mark = _enchant_attributes[0]
	var player_round := not hostile and _is_round_bullet()
	var icon_scale := (0.25 if pistol else 1.0) * float(_gun_bullet_geometry.get("billboard_icon_scale", GameDesignConfig.ENEMY_BULLET_ICON_SCALE))
	if player_round:
		icon_scale *= GameDesignConfig.PLAYER_BULLET_ICON_VISUAL_SCALE
	var speed_glint := not hostile and _visual_id == "mod_bullet_standard" \
		and (_enchant_attributes.is_empty() or _plain_enchant_visual)
	return {
		"axial_scale": float(_gun_bullet_geometry.get("axial", 1.0)),
		"grow_from": float(_gun_bullet_geometry.get("grow_from", 1.0)),
		"grow_duration": float(_gun_bullet_geometry.get("grow_duration", 0.0)),
		"projectile": true,
		"tint_core": _has_enchantment_body_tint(),
		"suppress_body_light": not _enchant_attributes.is_empty() and not _plain_enchant_visual,
		"enchantment_body_enabled": _uses_enchantment_body_visual(),
		"base_body_color": bullet_color,
		"icon_mark": mark,
		"pistol_spindle": pistol,
		"speed_glint": not pistol and speed_glint,
		"billboard": _is_round_bullet(),
		# 玩家圆形子弹统一用弹体色平涂（不混白/不额外提亮），并在图标基础尺寸上视觉放大 30%。
		# 敌弹两项都不启用，颜色、白热核心、拉伸和尺寸保持原样。
		"flat_color": player_round,
		"billboard_icon_scale": icon_scale,
		# 玩家子弹走总开关（2026-12-04 主人：「帮我改成圆形的试试」）；敌弹保留飞行方向拉伸。
		"billboard_round": not pistol and (
			bool(_gun_bullet_geometry.get("billboard_round", false))
			or (not hostile and GameDesignConfig.PLAYER_BULLET_ICON_ROUND)
		),
	}


func _is_round_bullet() -> bool:
	return not bool(fate_behavior.get("rock_projectile", false)) and (
		_visual_id.is_empty() or _visual_id.begins_with("mod_bullet_") or _visual_id == VfxPool3D.FX01_BULLET_ELECTRIC
	)


## 子投射物继承母弹的**形态覆盖**：母弹显式指定过 `billboard` 就照抄，否则留空
## （继续跟随 `GameDesignConfig.ENEMY_BULLET_BILLBOARD`，与母弹同一出口）。
## 不继承会出「母弹走公告板、炸开的子弹变回 3D 棱柱」的割裂 —— 将来按怪物配置形态时必踩。
func _inherit_billboard(config: Dictionary) -> Dictionary:
	if _billboard_override >= 0:
		config["billboard"] = _billboard_override == 1
	return config

func _apply_visual_configuration() -> void:
	if _visual != null:
		var resolved_visual_color := _bullet_visual_color()
		_visual.configure(resolved_visual_color, _visual_scale_factor(), _bullet_visual_context())
	_apply_collision_configuration()


## 每发配置（包括对象池复借）都重选形状并重算尺寸，不继承上一发的球/柱或倍率。
## 普通飞行弹为竖直圆柱；滚石、主动落地母弹必须保留原球形，否则触地时机也会改变。
func _apply_collision_configuration() -> void:
	if _collision_shape == null:
		return
	var rock := bool(fate_behavior.get("rock_projectile", false))
	var radius := (ROCK_COLLISION_RADIUS_M if rock else BULLET_COLLISION_RADIUS_M) * _collision_scale_factor()
	if rock or fate_behavior.has("floor_burst"):
		var sphere := _collision_shape.shape as SphereShape3D
		if sphere == null:
			sphere = SphereShape3D.new()
			sphere.radius = radius
			_collision_shape.shape = sphere
		else:
			sphere.radius = radius
		# 从普通圆柱归还后，特殊球恢复原来与宿主同心的单位局部变换。
		_collision_shape.transform = Transform3D.IDENTITY
	else:
		var cylinder := _collision_shape.shape as CylinderShape3D
		if cylinder == null:
			cylinder = CylinderShape3D.new()
			cylinder.radius = radius
			cylinder.height = BULLET_COLLISION_HEIGHT_M
			_collision_shape.shape = cylinder
		else:
			cylinder.radius = radius
			cylinder.height = BULLET_COLLISION_HEIGHT_M
		_sync_collision_orientation()


## 圆柱局部 Y 必须对齐世界 Y，而不是弹道的局部 Y。
## 仍由宿主 look_at() 驱动现有挂点和视觉；用子碰撞节点抵消宿主旋转，且不移动碰撞中心。
## 仅修改实际 Shape 的 radius/height，不能用非均匀节点缩放模拟扁球。
func _sync_collision_orientation() -> void:
	if _collision_shape == null or not _collision_shape.shape is CylinderShape3D or not is_inside_tree():
		return
	var upright_basis := global_basis.inverse()
	if not _collision_shape.basis.is_equal_approx(upright_basis):
		_collision_shape.basis = upright_basis


func _return_destination() -> Vector3:
	if int(fate_behavior.get("refund_ammo", 0)) > 0 and is_instance_valid(source_weapon):
		return source_weapon.global_position
	return shooter.global_position + Vector3(0, 0.72, 0)


func _begin_return() -> void:
	if _returning:
		return
	if not is_instance_valid(shooter):
		_finish_flight()
		return
	_returning = true
	_lifetime = 0.0
	damage = maxi(0, int(_flight_base_damage * float(fate_behavior.get("return_damage_multiplier", 0.6))))
	# 返航不再被去程穿透例外或墙体阻断；回程每个目标只结算一次。
	for exception in _tracked_collision_exceptions:
		if is_instance_valid(exception) and exception != shooter:
			remove_collision_exception_with(exception)
	_tracked_collision_exceptions.clear()
	if shooter is PhysicsBody3D:
		_add_tracked_collision_exception(shooter)
	collision_mask = 4 if damage > 0 else 0
	direction = (_return_destination() - global_position).normalized()
	_sync_visual_orientation()


func _hit_body(collider: Node) -> Enemy3D:
	if collider is EnemyHitVolume3D:
		return (collider as EnemyHitVolume3D).owner_enemy as Enemy3D
	return collider as Enemy3D


func _become_turret(target_impact := false, skip_landing_fx := false) -> void:
	_turret_active = true
	velocity = Vector3.ZERO
	_turret_remaining = maxf(0.5, float(fate_behavior.get("turret_duration", 5.0)))
	_turret_shot_timer = 0.0
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", true)
	if _visual != null:
		if _visual.has_method("set_trail_visible"):
			_visual.call("set_trail_visible", false)
		if _visual.has_method("apply_growth"):
			_visual.call("apply_growth", 1.45)
	if skip_landing_fx:
		return
	_spawn_effect(
		VfxPool3D.FX01_METAL_SPARK_HIT, global_position, bullet_color,
		METAL_SPARK_SIZE_SURFACE, {}, target_impact
	)


func _target_impact_attributes() -> Array[String]:
	if _enchant_attributes.is_empty():
		return _enchant_attributes
	var result: Array[String] = []
	for attribute in _enchant_attributes:
		if TARGET_IMPACT_ENCHANTS.has(attribute):
			result.append(attribute)
	return result


## 僵尸背侧取入射方向；其余目标仍从命中点按法线贴肉。
func _spawn_hit_effect(
	collider: Node,
	size: float,
	hit_context: Dictionary = {},
	world_position: Variant = null,
	weight := -1
) -> void:
	var spawn_position: Vector3 = global_position if world_position == null else world_position
	var body := _hit_body(collider)
	if weight >= 0 and is_instance_valid(body) and body.is_zombie_family():
		var travel := Vector3(direction.x, 0.0, direction.z).normalized()
		if travel.is_zero_approx():
			travel = Vector3.FORWARD
		var contact: Vector3 = hit_context.get("position", spawn_position)
		var anchors := body.spray_anchors(contact, travel)
		var spray := hit_context.duplicate()
		spray["spray_axis"] = travel
		spray["entry_position"] = anchors[0]
		spray["weight"] = weight
		_spawn_effect(VfxPool3D.FX01_METAL_SPARK_HIT, anchors[1], bullet_color, size * body.hit_effect_size_scale(), spray, true)
		return
	if collider is Enemy3D:
		size *= body.hit_effect_size_scale()
		spawn_position = body.hit_effect_anchor(
			spawn_position, hit_context.get("normal", Vector3.ZERO) as Vector3
		)
	elif collider is EnemyHitVolume3D and world_position == null:
		# 骨骼受击盒贴着肢体，火花落在接触点，避免留在弹体中心外侧。
		spawn_position = hit_context.get("position", spawn_position)
	if weight >= 0:
		hit_context = hit_context.duplicate()
		hit_context["weight"] = weight
	_spawn_effect(VfxPool3D.FX01_METAL_SPARK_HIT, spawn_position, bullet_color, size, hit_context, true)


func _tick_turret(delta: float) -> void:
	if bool(fate_behavior.get("mobile_turret", false)) and is_instance_valid(shooter):
		global_position = global_position.move_toward(shooter.global_position + Vector3(0, 0.72, 0), speed * delta)
	_turret_remaining -= delta
	if _turret_remaining <= 0.0:
		_finish_flight()
		return
	_turret_shot_timer -= delta
	if _turret_shot_timer > 0.0:
		return
	var target := _nearest_target()
	if target == null:
		return
	_turret_shot_timer = 1.0 / maxf(0.2, float(fate_behavior.get("turret_fire_rate", 2.0)))
	_spawn_child_projectile(
		(target.global_position + Vector3(0, 0.65, 0) - global_position).normalized(),
		maxi(1, int(damage * 0.30)),
		bullet_color.lightened(0.16),
	)


func _rebuild_carried_weapon() -> void:
	if is_instance_valid(_carried_weapon):
		_carried_weapon.free()
	_carried_weapon = null
	if not is_instance_valid(_weapon_socket):
		_weapon_socket = Marker3D.new()
		_weapon_socket.name = "BulletWeaponSocket"
		add_child(_weapon_socket)
	_weapon_socket.transform = Transform3D.IDENTITY
	_weapon_socket.position = Vector3(0.0, 0.12, 0.0)
	_weapon_socket.scale = Vector3.ONE * 0.45
	var attached := fate_behavior.get("attached_gun", {}) as Dictionary
	if attached.is_empty():
		return
	_weapon_socket.rotation.y = PI if bool(attached.get("mount_reversed", false)) else 0.0
	_carried_weapon = WeaponModel3D.create_mounted(attached.get("assembly_snapshot", {}), _weapon_socket)
	if is_instance_valid(_carried_weapon):
		_carried_weapon.set_damage_multiplier(float(fate_behavior.get("owner_damage_multiplier", 1.0)))


func _tick_attached_gun(delta: float) -> void:
	# Legacy saved reverse Chariot retains its recorded on-hit trigger; new r3 cards never set it.
	if bool((fate_behavior.get("attached_gun", {}) as Dictionary).get("fire_on_hit", false)):
		return
	if not is_instance_valid(_carried_weapon):
		return
	_attached_shot_timer -= delta
	if _attached_shot_timer > 0.0:
		return
	_attached_shot_timer = 0.65 if _carried_weapon.is_melee_weapon() else 1.0 / maxf(0.2, _carried_weapon.fire_rate)
	var muzzle := _carried_weapon._muzzle
	var forward := -muzzle.global_basis.z.normalized() if is_instance_valid(muzzle) else -_weapon_socket.global_basis.z.normalized()
	_carried_weapon.fire_mounted(shooter, forward)


## 环形爆散：把这一发拆成 N 发朝各个方向的小弹（同一阵营、同一射手）。
## 只在 `shatter_on_wall` 下调用；`shatter_count` / `shatter_damage_ratio` 可覆盖。
func _shatter_into_ring() -> void:
	var count := maxi(1, int(fate_behavior.get("shatter_count", 8)))
	var ratio := float(fate_behavior.get("shatter_damage_ratio", 0.5))
	var child_damage := maxi(1, int(round(float(maxi(1, damage)) * ratio)))
	var child_speed := float(fate_behavior.get("shatter_speed", maxf(4.0, speed * 1.1)))
	var pools := get_tree().get_nodes_in_group("projectile_pool_3d")
	if pools.is_empty():
		return
	var pool := pools[0] as ProjectilePool3D
	if pool == null:
		return
	var origin := global_position
	for index in range(count):
		var angle := TAU * float(index) / float(count)
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		var config := {
			"direction": dir,
			"speed": child_speed,
			"range": maxf(6.0, range_m * 0.6),
			"damage": child_damage,
			"hostile": hostile,
			"critical": false,
			"tags": [],
			"color": bullet_color,
			"shooter": shooter,
		}
		pool.acquire(
			_inherit_billboard(config),
			origin + dir * 0.35
		)


func _land_floor_burst(normal: Vector3, point: Vector3, collider: Node) -> void:
	var burst: Dictionary = fate_behavior["floor_burst"]
	if normal.y < 0.65 or collider is CharacterBody3D or absf(point.y - float(burst["floor_y"])) > 0.22:
		_spawn_effect(VfxPool3D.FX01_METAL_SPARK_HIT, point, bullet_color, METAL_SPARK_SIZE_SURFACE, {"normal": normal})
		return
	_spawn_effect(VfxPool3D.FX01_ARMS_TAKER_FLOOR_CAST, point + Vector3.UP * 0.035, bullet_color, 1.15, {"duration": 0.30, "impact": true})
	var count := int(burst["count"])
	var child_damage := maxi(1, roundi(damage * float(burst["damage_ratio"])))
	var pool := _resolve_projectile_pool()
	var origin := point + Vector3.UP * 0.26
	for index in count:
		var angle := TAU * float(index) / float(count)
		var config := {
			"direction": Vector3(sin(angle), 0.0, cos(angle)), "speed": burst["speed"],
			"damage": child_damage, "hostile": hostile, "shooter": shooter,
			"target_group": target_group, "projectile_collision_mask": projectile_collision_mask,
			"color": bullet_color, "tags": ["electric"], "visual_id": VfxPool3D.FX01_BULLET_ELECTRIC,
			# 子弹自己的行为字典必须携带定身时长；父弹的 floor_burst
			# 只负责释放八向子弹，不能靠父弹字典隐式传递到命中路径。
			"behavior": {
				"home_lifetime": burst["lifetime"],
				"electric_root_seconds": burst["root_seconds"],
			},
		}
		if pool != null:
			pool.acquire(_inherit_billboard(config), origin)
		elif get_tree().current_scene != null:
			var projectile := Projectile3D.new()
			get_tree().current_scene.add_child(projectile)
			projectile.activate(config, origin)


func _shatter_rock() -> void:
	if _rock_shattered:
		return
	_rock_shattered = true
	for target in get_tree().get_nodes_in_group("enemies"):
		if not target is Node3D or not target.has_method("apply_melee_knockback"):
			continue
		var offset: Vector3 = target.global_position - global_position
		if offset.length() <= 3.0:
			var away := Vector3(offset.x, 0.0, offset.z).normalized()
			if away.length_squared() < 0.01:
				away = Vector3(direction.x, 0.0, direction.z).normalized()
			target.call("apply_melee_knockback", away, 6.0, 0.25)
	var pool := _resolve_vfx_pool()
	if pool != null:
		pool.acquire(VfxPool3D.FX01_FATE_ROCK_SHATTER, global_position, Color(0.48, 0.40, 0.30), 1.0, {})


func _fire_attached_gun(attached: Dictionary, base_direction: Vector3) -> void:
	var count := maxi(1, int(attached.get("bullet_count", 1)))
	var child_damage := (float(attached.get("damage", 0)) + float(attached.get("bullet_damage", 5))) * float(attached.get("fate_damage_multiplier", 1.0)) * float(fate_behavior.get("owner_damage_multiplier", 1.0))
	if bool(fate_behavior.get("uncontrolled_gun", false)):
		base_direction = base_direction.rotated(Vector3.UP, randf_range(-PI, PI) * float(fate_behavior.get("aim_randomness", 1.0)))
		child_damage *= float(fate_behavior.get("uncontrolled_damage_scale", 1.0))
	var child_behavior := attached.duplicate(true)
	if bool(fate_behavior.get("uncontrolled_gun", false)) and is_instance_valid(source_weapon):
		source_weapon._recoil = maxf(source_weapon._recoil, 0.09 * float(fate_behavior.get("uncontrolled_recoil_scale", 1.0)))
		source_weapon.set_process(true)
	child_behavior.erase("attached_gun")
	child_behavior.erase("size_growth")
	for index in range(count):
		var angle := (float(index) - float(count - 1) * 0.5) * float(attached.get("spread", 0.10))
		_spawn_child_projectile(base_direction.rotated(Vector3.UP, angle), maxi(1, int(child_damage)), bullet_color.lightened(0.10), child_behavior)


func _resolve_projectile_pool() -> ProjectilePool3D:
	if is_instance_valid(_projectile_pool_cache):
		return _projectile_pool_cache
	var pools := get_tree().get_nodes_in_group("projectile_pool_3d")
	_projectile_pool_cache = pools[0] as ProjectilePool3D if not pools.is_empty() and pools[0] is ProjectilePool3D else null
	return _projectile_pool_cache


func _resolve_vfx_pool() -> VfxPool3D:
	if is_instance_valid(_vfx_pool_cache):
		return _vfx_pool_cache
	var vfx_pools := get_tree().get_nodes_in_group("vfx_pool_3d")
	_vfx_pool_cache = vfx_pools[0] as VfxPool3D if not vfx_pools.is_empty() and vfx_pools[0] is VfxPool3D else null
	return _vfx_pool_cache


func _resolve_combat_effect_pool() -> CombatEffectPool3D:
	if is_instance_valid(_combat_effect_pool_cache):
		return _combat_effect_pool_cache
	var pools := get_tree().get_nodes_in_group("combat_effect_pool_3d")
	_combat_effect_pool_cache = pools[0] as CombatEffectPool3D if not pools.is_empty() and pools[0] is CombatEffectPool3D else null
	return _combat_effect_pool_cache


func _spawn_child_projectile(shot_direction: Vector3, shot_damage: int, color: Color, child_behavior: Dictionary = {}) -> void:
	child_behavior = child_behavior.duplicate(true)
	child_behavior["source_weapon_tree"] = source_weapon_tree
	child_behavior["source_weapon"] = source_weapon
	var is_critical := randf() < float(fate_behavior.get("owner_critical_chance", 0.0))
	var critical_multiplier := float(fate_behavior.get("owner_critical_multiplier", 1.5))
	var config := {
		"direction": shot_direction,
		"speed": 23.0 * float(child_behavior.get("bullet_speed", speed / 23.0)) * float(child_behavior.get("fate_speed_multiplier", 1.0)),
		"damage": maxi(1, int(shot_damage * (critical_multiplier / 1.5 if is_critical else 1.0))),
		"critical": is_critical,
		"hostile": hostile,
		"target_group": String(child_behavior.get("target_group", target_group)),
		"projectile_collision_mask": int(child_behavior.get("projectile_collision_mask", projectile_collision_mask)),
		"tags": child_behavior.get("tags", []),
		"color": color,
		# 子投射物默认继承父弹当前弹种视觉（_visual_id）；child_behavior 显式带 visual_id 时以它为准。
		"visual_id": String(child_behavior.get("visual_id", _visual_id)),
		# 枪身几何档位一并继承：分裂/子母弹的子弹应与母弹同尺寸。
		"gun_bullet_geometry": _gun_bullet_geometry,
		"shooter": shooter,
		"behavior": child_behavior,
	}
	_inherit_billboard(config)
	var pool := _resolve_projectile_pool()
	if pool != null:
		pool.acquire(config, global_position + shot_direction * 0.32)
		return
	var projectile := Projectile3D.new()
	projectile.configure(config)
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = global_position + shot_direction * 0.32


func _sync_visual_orientation() -> void:
	if not is_inside_tree():
		return
	if direction.length_squared() > 0.0001:
		var forward := direction.normalized()
		if absf(forward.dot(Vector3.UP)) <= 0.995:
			look_at(global_position + forward, Vector3.UP)
	# 即使方向接近垂直、视觉跳过 look_at，也必须恢复普通碰撞体的世界竖直姿态。
	_sync_collision_orientation()


func _configure_enchantment_visuals() -> void:
	if _enchantment_visuals == null:
		_enchantment_visuals = PROJECTILE_ENCHANT_VISUALS.new()
		_enchantment_visuals.name = "ProjectileEnchantments"
		add_child(_enchantment_visuals)
	# 玩家附魔子弹按普通子弹外观显示：不启动附魔飞行附件/独立灯/混色，
	# 只清空上一发的视觉缓存，避免池化复借残留。附魔功能仍走 _enchant_attributes。
	if _plain_enchant_visual:
		_enchantment_visuals.reset()
		return
	_enchantment_visuals.configure(fate_behavior, _visual_scale_factor(), _bullet_visual_context())


func get_enchantment_snapshot() -> Dictionary:
	var snapshot := {"attributes": [], "selected": [], "attribute_count": 0, "attachments": [], "cached_attachments": [], "total_amount": 0, "emitting": false, "cached_count": 0, "enchantment_light": {}, "cached_lights": [], "active_light_count": 0}
	if _enchantment_visuals != null:
		snapshot = _enchantment_visuals.get_enchantment_snapshot()
	snapshot["visual_id"] = _visual_id
	snapshot["bullet_color"] = bullet_color
	snapshot["plain_bullet_visual"] = _plain_enchant_visual
	snapshot["behavior_attributes"] = PROJECTILE_ENCHANT_VISUALS.selected_attributes(fate_behavior)
	if _plain_enchant_visual and _active and not _enchant_attributes.is_empty():
		# 附魔行为仍然生效（命中/玩法读取 attributes）；飞行视觉附件保持关闭。
		snapshot["attributes"] = _enchant_attributes.duplicate()
		snapshot["selected"] = _enchant_attributes.duplicate()
		snapshot["attribute_count"] = _enchant_attributes.size()
		snapshot["total_amount"] = 0
	snapshot["resolved_visual_color"] = _bullet_visual_color()
	snapshot["tint_core"] = _has_enchantment_body_tint()
	snapshot["body_tint_applied"] = _has_enchantment_body_tint()
	snapshot["visual_body_tint"] = _bullet_visual_color()
	snapshot["scene_body_owner"] = "enchantment_attachment" if _uses_enchantment_body_visual() else "original_visual"
	snapshot["body_root_visible"] = _uses_enchantment_body_visual() and _enchantment_visuals != null and _enchantment_visuals.visible
	if _visual != null and _visual.has_method("get_presentation_snapshot"):
		var presentation := _visual.call("get_presentation_snapshot") as Dictionary
		snapshot["body_presentation"] = presentation
		snapshot["tint_core"] = bool(presentation.get("tint_core", false))
		snapshot["shell_tint"] = presentation.get("shell_tint", bullet_color)
		snapshot["core_tint"] = presentation.get("core_tint", bullet_color)
		snapshot["body_tint_applied"] = bool(presentation.get("enchantment_body_tint", false))
		snapshot["visual_body_tint"] = presentation.get("shell_tint", bullet_color)
	if _uses_enchantment_body_visual() and snapshot["body_root_visible"]:
		var first: Dictionary = snapshot["attachments"][0]
		var shell := first["body_shell"] as MeshInstance3D
		var core := first["body_core"] as MeshInstance3D
		snapshot["shell_tint"] = Color((shell.material_override as StandardMaterial3D).albedo_color, 1.0)
		snapshot["core_tint"] = (core.material_override as StandardMaterial3D).albedo_color
		snapshot["visual_body_tint"] = snapshot["shell_tint"]
	return snapshot


func get_orientation_snapshot() -> Dictionary:
	var snapshot := {
		"direction": direction,
		"visual_forward": -global_basis.z,
		"alignment": direction.normalized().dot((-global_basis.z).normalized()),
		"trail_local_position": Vector3.ZERO,
		"trail_is_behind": false,
		"visual_asset_id": "",
		"visual_profile": "",
		"collision_radius": 0.0,
		"collision_shape": "",
		"collision_height": 0.0,
	}
	# 保留旧 radius 查询的水平含义，并直接读取实体形状真值供验收，而不是重新算期望值。
	if _collision_shape != null:
		if _collision_shape.shape is CylinderShape3D:
			var cylinder := _collision_shape.shape as CylinderShape3D
			snapshot["collision_radius"] = cylinder.radius
			snapshot["collision_shape"] = "cylinder"
			snapshot["collision_height"] = cylinder.height
		elif _collision_shape.shape is SphereShape3D:
			var sphere := _collision_shape.shape as SphereShape3D
			snapshot["collision_radius"] = sphere.radius
			snapshot["collision_shape"] = "sphere"
			snapshot["collision_height"] = 2.0 * sphere.radius
	if _visual != null and _visual.has_method("get_presentation_snapshot"):
		var presentation := _visual.call("get_presentation_snapshot") as Dictionary
		snapshot["trail_local_position"] = presentation.get("trail_local_position", Vector3.ZERO)
		snapshot["trail_is_behind"] = presentation.get("trail_is_behind", false)
		snapshot["visual_asset_id"] = presentation.get("asset_id", "")
		snapshot["visual_profile"] = presentation.get("bullet_profile", "")
		snapshot["visual_base_scale"] = presentation.get("base_scale", 0.0)
		snapshot["visual_body_scale"] = presentation.get("body_scale", 0.0)
		snapshot["visual_axial_scale"] = presentation.get("axial_scale", 1.0)
		snapshot["visual_growth_factor"] = presentation.get("growth_factor", 1.0)
		# billboard 图标（敌方子弹）：转出给验收读「图标在不在、朝向对不对、核心多大」。
		snapshot["billboard"] = presentation.get("billboard", false)
		snapshot["body_visible"] = presentation.get("body_visible", true)
		snapshot["icon_visible"] = presentation.get("icon_visible", false)
		snapshot["icon_world_side"] = presentation.get("icon_world_side", 0.0)
		snapshot["icon_core_diameter"] = presentation.get("icon_core_diameter", 0.0)
		snapshot["icon_camera_alignment"] = presentation.get("icon_camera_alignment", -1.0)
		snapshot["icon_size_scale"] = presentation.get("icon_size_scale", -1.0)
		snapshot["icon_flat_color"] = presentation.get("icon_flat_color", false)
		snapshot["icon_bullet_color"] = presentation.get("icon_bullet_color", Color.WHITE)
		snapshot["icon_mark"] = presentation.get("icon_mark", "")
		snapshot["icon_pistol_spindle"] = presentation.get("icon_pistol_spindle", false)
		snapshot["trail_visible"] = presentation.get("trail_visible", false)
	return snapshot


## Keep the pooled node reserved until already-contacted targets finish their hits.
func did_talent_hit() -> bool:
	return _talent_hit_confirmed


func _finish_flight() -> void:
	if _talent_attack != null:
		_talent_attack.dispatch("end", self, null, _talent_generation)
	if not _is_crushing_rock() or _rock_pending_hits.is_empty():
		_retire()
		return
	_rock_waiting = true
	_stop_flight_presentation()


func cancel() -> void:
	_retire()


func _stop_flight_presentation() -> void:
	_enchant_attributes.clear()
	if _enchantment_visuals != null:
		_enchantment_visuals.reset()
	if is_instance_valid(_carried_weapon):
		_carried_weapon.queue_free()
		_carried_weapon.set_process(false)
		_carried_weapon.visible = false
		_carried_weapon = null
	velocity = Vector3.ZERO
	visible = false
	if _visual != null and _visual.has_method("deactivate"):
		_visual.call("deactivate")
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", true)


func _retire() -> void:
	if not _active:
		return
	_talent_attack = null
	fate_behavior.erase("weapon_talent_attack")
	if not _rock_waiting:
		_stop_flight_presentation()
	_rock_pending_hits.clear()
	_rock_target_ids.clear()
	_active = false
	if is_in_group("hostile_projectile_3d"):
		remove_from_group("hostile_projectile_3d")
	if not _hit_any and is_instance_valid(source_weapon_tree):
		source_weapon_tree.record_growth_result(false, fate_behavior)
	process_mode = Node.PROCESS_MODE_DISABLED
	if retired.get_connections().is_empty():
		queue_free()
	else:
		retired.emit(self)


func _spawn_effect(
	effect_id: StringName, world_position: Vector3, color: Color, size: float,
	context: Dictionary = {}, target_impact := false
) -> void:
	if effect_id == VfxPool3D.FX01_METAL_SPARK_HIT:
		context = context.duplicate()
		context["impact_attributes"] = _target_impact_attributes() if target_impact else _enchant_attributes
		context["bullet_visual_id"] = _visual_id
		context["impact_direction"] = direction
		context["surface_hit"] = not target_impact
		context["pistol"] = _uses_pistol_plain_visual()
	# 已注册 AssetID（FX01-* 战斗反馈）走全局 VfxPool 新体系，按 AssetID 路由。
	var vfx_pool := _resolve_vfx_pool()
	if vfx_pool != null and VfxPool3D.has_effect(effect_id):
		vfx_pool.acquire(effect_id, world_position, color, size, context)
		return
	if get_tree().current_scene == null:
		return
	# 全局池缺失时，已注册的 AssetID 仍实例化正式 Prefab；旧池仅认识旧 kind 字符串。
	var pooled_effect := VfxPool3D.create_unpooled(effect_id)
	if pooled_effect != null:
		get_tree().current_scene.add_child(pooled_effect)
		pooled_effect.activate(world_position, color, size, context)
		return
	var effect_pool := _resolve_combat_effect_pool()
	if effect_pool != null:
		effect_pool.acquire(str(effect_id), color, size, world_position)
		return
	var effect := EFFECT_SCENE.instantiate() as CombatEffect3D
	effect.configure(str(effect_id), color, size)
	get_tree().current_scene.add_child(effect)
	effect.global_position = world_position
