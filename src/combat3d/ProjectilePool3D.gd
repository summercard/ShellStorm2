class_name ProjectilePool3D
extends Node3D
## 统一复用玩家与敌人的投射物，避免高射速/散弹组合持续创建网格、材质和物理体。

@export var max_pool_size := 128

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
	return projectile


func _create_projectile() -> Projectile3D:
	var projectile := Projectile3D.new()
	add_child(projectile)
	projectile.retired.connect(_on_projectile_retired)
	_created += 1
	return projectile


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
	if _inactive.size() >= max_pool_size:
		projectile.queue_free()
		_created = maxi(0, _created - 1)
		return
	_inactive.append(projectile)


func get_snapshot() -> Dictionary:
	return {
		"created": _created, "active": _active, "inactive": _inactive.size(),
		"peak_active": _peak_active, "max_pool_size": max_pool_size,
	}
