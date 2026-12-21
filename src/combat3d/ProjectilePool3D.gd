class_name ProjectilePool3D
extends Node3D
## 统一复用玩家与敌人的投射物，避免高射速/散弹组合持续创建网格、材质和物理体。
##
## 同时是**子弹灯预算**的唯一所有者（2026-12-10）：
## 每发子弹恒 1 盏 `OmniLight3D`，中高射速同屏 20~35 发 ⇒ 20~35 盏动态点光。
## 本类每帧按**相机距离**排序，只让最近的 N 发真正开灯，其余把 `light_energy` 归零。
## 只关灯，不动弹体/面片/碰撞/伤害/生命周期。预算值与开关见
## `GameDesignConfig.BULLET_LIGHT_BUDGET_*`。

@export var max_pool_size := 128

## 活跃子弹集。预算分配只遍历它，不去扫整棵子树的池化节点。
var _live: Array[Projectile3D] = []
## 预算重算节流：灯的位置在 33 ms 内的变化不可辨，30 Hz 足够，且把排序成本摊薄。
const LIGHT_BUDGET_INTERVAL := 1.0 / 30.0
var _light_budget_clock := 0.0
## 上一次实际点亮的发数（供快照与验收核对，不参与任何玩法）。
var _light_budget_lit := 0

var _inactive: Array[Projectile3D] = []
var _created := 0
var _active := 0
var _peak_active := 0
## 已经预热过的弹体视觉路由。同一条路由不重复预热 —— 每个样本都要占一次
## 「首次装配」的代价，重复预热等于在加载页里白烧几十毫秒。
var _warmed_visual_ids: Dictionary = {}


func _ready() -> void:
	add_to_group("projectile_pool_3d")


func acquire(config: Dictionary, world_position: Vector3) -> Projectile3D:
	var projectile: Projectile3D
	if not _inactive.is_empty():
		projectile = _inactive.pop_back()
	else:
		projectile = _create_projectile()
	_active += 1
	_peak_active = maxi(_peak_active, _active)
	projectile.activate(config, world_position)
	# A salvo can land between two 30 Hz assignments. Admit new lights only
	# into free slots, then let the normal camera ranking rebalance them.
	var lit := _light_budget_lit < GameDesignConfig.bullet_light_budget()
	projectile.set_light_budget(lit)
	if lit:
		_light_budget_lit += 1
	if not _live.has(projectile):
		_live.append(projectile)
	return projectile


func _create_projectile() -> Projectile3D:
	var projectile := Projectile3D.new()
	add_child(projectile)
	projectile.retired.connect(_on_projectile_retired)
	_created += 1
	return projectile


## 每帧按相机距离分配灯预算。早退在 `_live` 为空时，空场景零成本。
func _process(delta: float) -> void:
	if _live.is_empty():
		return
	_light_budget_clock += delta
	if _light_budget_clock < LIGHT_BUDGET_INTERVAL:
		return
	_light_budget_clock = 0.0
	_assign_light_budget()


## 只让最近的 N 发开灯。
##
## 判据用**相机**距离而不是玩家距离：灯照亮的是屏幕上的像素，离相机越远的那一发，
## 光斑在屏幕上越小、越该先被裁。顶视角下被裁掉的多是几十像素外的远弹，肉眼难辨。
func _assign_light_budget() -> void:
	# 排序前剔除失效实例：超池容量被 `queue_free` 的那一发可能已在释放队列里，
	# 直接读它的 `global_position` 会在日志里刷无效实例错误。
	for index in range(_live.size() - 1, -1, -1):
		var entry := _live[index]
		if not is_instance_valid(entry) or entry.is_queued_for_deletion():
			_live.remove_at(index)
	if _live.is_empty():
		_light_budget_lit = 0
		return
	var budget := GameDesignConfig.bullet_light_budget()
	var camera := get_viewport().get_camera_3d()
	var reference := camera.global_position if camera != null else global_position
	_light_budget_lit = mini(budget, _live.size())
	if _live.size() <= budget:
		for projectile in _live:
			projectile.set_light_budget(true)
		return
	# Only 3–8 lights survive. Keep the nearest distances in a short sorted
	# list instead of calling into GDScript twice per full-sort comparison.
	var nearest: Array[Projectile3D] = []
	var distances := PackedFloat32Array()
	for projectile in _live:
		var distance := projectile.global_position.distance_squared_to(reference)
		if nearest.size() == budget and distance >= distances[budget - 1]:
			continue
		var slot := distances.bsearch(distance, false)
		nearest.insert(slot, projectile)
		distances.insert(slot, distance)
		if nearest.size() > budget:
			nearest.pop_back()
			distances.resize(budget)
	for projectile in _live:
		projectile.set_light_budget(nearest.has(projectile))


## Render one real pooled round behind the loading screen without a physics tick.
##
## `visual_id` 指定要热的弹体视觉路由（`Projectile3D.BULLET_VISUAL_REGISTRY` 的键，`""` = 通用弹体）。
##
## 2026-12-04 实测（`tools/_bullet_first_shot_probe.gd`，真渲染 RTX 4060 Ti）：
##   不预热：首发 126.3 ms（装配 124.9 / 首帧绘制 2.2），第二次 0.9 ms；
##   热过通用弹体之后：首发 1.6 ms ⇒ **通用那条已经把标准弹一起覆盖了**
##   （两者材质特性同套，管线共用），所以默认传 `""` 就够，不必为每个弹种各热一份。
## 参数留给"某个弹种将来用上独有着色器"的情况 —— 那时按 id 单独热，别去动这份默认。
func begin_render_warmup(world_position: Vector3, visual_id: String = "") -> Projectile3D:
	if max_pool_size < 1 or _warmed_visual_ids.has(visual_id):
		return null
	_warmed_visual_ids[visual_id] = true
	var sample := _create_projectile()
	sample.activate({"projectile_collision_mask": 0, "visual_id": visual_id}, world_position)
	sample.collision_layer = 0
	sample.process_mode = Node.PROCESS_MODE_DISABLED
	_active += 1
	return sample


func finish_render_warmup(sample: Projectile3D) -> void:
	sample.collision_layer = 8
	sample._retire()


func _on_projectile_retired(projectile: Projectile3D) -> void:
	_active = maxi(0, _active - 1)
	var index := _live.find(projectile)
	if index >= 0:
		_live.remove_at(index)
		if projectile.is_light_budget_active():
			_light_budget_lit = maxi(0, _light_budget_lit - 1)
	if _inactive.size() >= max_pool_size:
		projectile.queue_free()
		_created = maxi(0, _created - 1)
		return
	_inactive.append(projectile)


func get_snapshot() -> Dictionary:
	return {
		"created": _created, "active": _active, "inactive": _inactive.size(),
		"peak_active": _peak_active, "max_pool_size": max_pool_size,
		# 子弹灯预算（2026-12-10）：`budget` 是本次生效的上限，`lit` 是实际点亮的发数。
		# 正常状态下 `lit == min(budget, live)` —— 验收据此判断"灯数真的被压住了"。
		"light_budget": GameDesignConfig.bullet_light_budget(),
		"light_budget_lit": _light_budget_lit,
		"light_budget_enabled": GameDesignConfig.BULLET_LIGHT_BUDGET_ENABLED,
	}
