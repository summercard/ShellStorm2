class_name GroundLootPickup3D
extends Area3D
## 3D 地面物品。生成后先抛高并在地面弹两次，弹完才开放拾取。
## 拾取使用角色中心的水平距离，不要求整个人体碰到物品；事务成功后物品飞入角色身体。

signal pickup_requested(pickup: GroundLootPickup3D, item_data: Dictionary)

var item_data: Dictionary = {}
var _visual: Node3D
var _accepted := false
var _label: Label3D
var _pickup_grace_until_msec := 0
var _spawn_animating := false
var _pickup_unlocked := true
## 主动丢弃的物品需要玩家先离开拾取范围，避免“丢下就立刻回包”。
var _pickup_requires_player_exit := false
var _player_exit_observed := false
var _pickup_request_cooldown_until_msec := 0
## 生成动画**结束后**再锁多久才允许拾取（秒）。0 = 只受动画本身约束。
## 与 `_pickup_requires_player_exit` 是两件事：这里只推迟时间，不要求玩家离开。
var _post_spawn_lockout_s := 0.0
var _collecting := false
var _collection_target: Node3D
var _collection_start := Vector3.ZERO
var _collection_elapsed := 0.0
var _collection_start_scale := Vector3.ONE
var _nearby_player: Node3D
var _pickup_collision_shape: CollisionShape3D
## 宝箱专用空间抛射状态。普通掉落仍走下方的旧两次弹跳动画。
var _chest_spawn_mode := false
var _chest_spawn_start_global := Vector3.ZERO
var _chest_spawn_landing_global := Vector3.ZERO
var _chest_spawn_start_rotation := Vector3.ZERO
var _chest_spawn_roll_vector := Vector3.ZERO
var _chest_spawn_elapsed := 0.0
var _chest_spawn_tween: Tween
var _chest_label_was_visible := false

const PICKUP_ANIMATION_DURATION := 0.32
const CHEST_SPAWN_DURATION_S := 1.35
## 相对箱口到最终落点连线的抛物线峰值；0.5 进度处达到最高点。
const CHEST_SPAWN_ARC_HEIGHT_M := 2.5
const CHEST_SPAWN_DEFAULT_ROLL_VECTOR := Vector3(1.45, 0.72, 0.90)
const SPAWN_LAUNCH_HEIGHT_M := 1.65
const SPAWN_FIRST_LANDING_S := 0.30
const SPAWN_RISE_S := 0.12
const SPAWN_BOUNCE_HEIGHTS_M := [1.02, 0.72]
const SPAWN_BOUNCE_DURATIONS_S := [0.29, 0.22]
## 默认获取距离；实际运行值由 `pickup_distance_m` 持有，可通过
## `set_pickup_distance_m()` 动态调整，后续调手感不需要改判定逻辑。
const DEFAULT_PICKUP_DISTANCE_M := 2.00
## 金币（货币）的拾取半径（业主 2026-12-02：「玩家拾取金币的距离是 15 米半径」）。
## 只认 `is_currency_item_data()`：弹药、血包、枪械仍是 2 m，不然整层物资会自己飞过来，
## 「走过去捡」这个动作就没了。
## 15 m 是**半径**（以金币为圆心），不是直径；判定用水平距离（去掉 Y），
## 上下层叠的房间不会被隔层吸走 —— `_update_player_distance()` 里 `offset.y = 0`。
const CURRENCY_PICKUP_DISTANCE_M := 15.0
## 运行时允许的最大拾取半径。开到金币这一档，是为了让 `set_pickup_distance_m()`
## 不必为单一品类开特例；默认值与 Inspector 滑条仍是 2 m。
const MAX_PICKUP_DISTANCE_M := CURRENCY_PICKUP_DISTANCE_M
## 兼容旧探针和外部读取；正式逻辑统一读取实例的动态距离。
const PICKUP_DISTANCE_M := DEFAULT_PICKUP_DISTANCE_M
@export_range(0.25, 5.0, 0.05) var pickup_distance_m: float = DEFAULT_PICKUP_DISTANCE_M
const PICKUP_REQUEST_RETRY_S := 0.18
const COLLECTION_ARC_HEIGHT_M := 0.45
## —— 头顶名牌（业主 2026-09-29：俯视镜头读不到名字）——
## 原来 Label3D 用的是默认朝向（不 billboard），文字躺在自己的 XY 平面上、
## 只朝世界 +Z。俯视镜头看到的是纸片侧面 ⇒ 一个字都读不出来。
## 现在与敌人血条 / 伤害数字同一口径：始终正对镜头，且不被家具与墙体遮掉。
## 下面这几个常量**当前是空转的**（2026-12-02 起 `LABEL_DISPLAY_POLICY` = "none"，
## 名牌整块不创建）。保留数值是因为「加回来」只改策略一个字就能复原，不必重新标定。
##    2026-10-10 ~ 2026-10-15 期间同样为 "none"；
##    它们本来就是 2026-09-29 为调「上面的文字」定出来的：
##      LABEL_FONT_SIZE / LABEL_PIXEL_SIZE（字号与世界像素比）、LABEL_HEIGHT_M（离地高度）、
##      LABEL_OUTLINE_SIZE（黑描边宽度；结论：8 太粗会连成黑框，真要用给 2~3）
## ⚠️ 淡出硬约束（业主 2026-10-10）：Label3D 的描边不吃 modulate 的 alpha。
##    只把 `modulate.a` 归零，正文没了、**描边原地留下** —— 表现就是「物品被捡走后
##    地上还压着一块黑色字」。淡出必须走 `GeometryInstance3D.transparency`
##    （0=不透明 / 1=全透明）：它由渲染器统一相乘，正文与描边一起走，且可连续插值。
##    静态门禁：`scripts/check_label3d_fade.py`，违反会红。
##
## —— 名牌显示策略 ——
## 业主 2026-12-02 最新口径：「这个文字还在」「帮我移除掉」—— 地面掉落物头顶的物品名
## 全都不再显示，改回 **"none"**。背景是同一轮先把门/宝箱的 `(e) 功能词` 按键牌撤掉，
## 全场交互与物品提示统一到「只看 3D 模型本身」。
## 沿革（别丢，防反复；这已是第三次反转，改动前先确认最新一条）：
##   ① 2026-10-10「把掉落的金币上面的文字『魂』隐藏掉」（当时货币显示名是「魂」，
##      2026-10-15 已改名「金币」）⇒ 先做成 no_currency
##   ② 2026-10-10「我说的是上面的字也不要，不是不要黑边，不要显示字」⇒ 收成 none
##   ③ 2026-10-15「原来去掉的掉落在地上的物品头上的物品名称，加回来」⇒ 回到 all
##   ④ 2026-12-02「这个文字还在啊 帮我移除掉」⇒ 回到 none（当前）
## 改这一个常量即可切换，别去别处复刻判定：
##   "all"         —— 所有掉落都显示名字
##   "no_currency" —— 只有货币不显示
##   "none"        —— 所有掉落都不显示（当前）
##
## ⚠ 只关**名字**，不关物品本身：`_build_label()` 里创建 Label3D 的分支会整块跳过，
##    捡拾/飞行/旋转/货币分档缩放/距离判定全部照旧；`_label` 为 null 时的
##    淡出逻辑（transparency 硬约束）本来就有空判，不需要另加分支。
const LABEL_HEIGHT_M := 1.05
const LABEL_FONT_SIZE := 30
const LABEL_PIXEL_SIZE := 0.010
const LABEL_OUTLINE_SIZE := 0
const LABEL_DISPLAY_POLICY := "none"
## entity_size_baseline_v2：旧资产的 70% 定义为当前世界道具的 100%。
## 保留旧倍率用于迁移/回退，禁止把 0.70 直接烘进各物品类型的旧值。
const CURRENT_BASE_SIZE_MULTIPLIER := 0.70
const LEGACY_WEAPON_VISUAL_SCALE := 0.82
const LEGACY_ITEM_VISUAL_SCALE := 0.72

## —— 货币按**数量**放大模型（业主 2026-10-14：「越多的货币，模型越大」）——
## 只对货币生效；其它物品一律 1.0（堆叠数量不改模型大小）。
## 用分档而不是连续缩放：同档看起来一致、跨档有明确台阶，玩家一眼能读「这一堆值多少」。
## 最小档略小于 1.0、最大档近 2 倍，跨度约 2.18×，在俯视机位下可辨但不夸张。
## ⚠ 这张表是**唯一真源**：运行时与验收场景都调 `size_scale_for_stack()`，别在别处复刻。
const CURRENCY_SCALE_TIERS := [
	{ "min_count": 0, "scale": 0.85 },
	{ "min_count": 10, "scale": 1.10 },
	{ "min_count": 30, "scale": 1.45 },
	{ "min_count": 80, "scale": 1.85 },
]


func configure(data: Dictionary, color := Color(0.38, 0.88, 0.72)) -> void:
	item_data = WeaponInstance.ensure_weapon_item(data)
	# 必须在 `_build_visual()` 之前定：拾取球的半径在那里一次性建出来，
	# 建完再改会让「物理触发范围」和「距离判定」短暂不一致。
	if is_currency_item_data(item_data):
		pickup_distance_m = CURRENCY_PICKUP_DISTANCE_M
	_build_visual(color)


## 子类可关闭普通地面物的自动拾取请求，保留落地/回收动画和距离判定。
## 手动交互物必须同时挡住 process 与 body_entered 两条自动请求路径。
func requires_manual_interaction() -> bool:
	return false


func _ready() -> void:
	add_to_group("ground_loot_3d")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


## 玩家主动从物品栏丢到地面的物品需要短暂拾取保护，
## 否则玩家胶囊与新掉落物同帧重叠时会立即自动拾回背包。
func set_pickup_grace_seconds(seconds: float) -> void:
	_pickup_grace_until_msec = Time.get_ticks_msec() + int(maxf(0.0, seconds) * 1000.0)
	# 只有主动丢弃才传入保护时间；自然掉落继续沿用原有自动拾取规则。
	_pickup_requires_player_exit = seconds > 0.0
	_player_exit_observed = false


## 动态调节地面物获取距离。范围同步更新到 Area3D 的碰撞球，
## 距离判定和物理触发始终使用同一个运行时数值。
func set_pickup_distance_m(distance_m: float) -> void:
	pickup_distance_m = clampf(distance_m, 0.25, MAX_PICKUP_DISTANCE_M)
	if _pickup_collision_shape != null and is_instance_valid(_pickup_collision_shape):
		var sphere := _pickup_collision_shape.shape as SphereShape3D
		if sphere != null:
			sphere.radius = pickup_distance_m


func get_pickup_distance_m() -> float:
	return pickup_distance_m


## 生成落地后再锁 `seconds` 秒才可拾取。
##
## ⛔ **不要用 `set_pickup_grace_seconds()` 代替它。** 那个函数把两件事绑在一起：
##     `_pickup_grace_until_msec = now + seconds`
##     `_pickup_requires_player_exit = seconds > 0`
## 后一项要求玩家先离开拾取范围、再回来才能捡 —— 那是「玩家主动丢下物品」的防回包保护。
## 破碎掉币的场景正好相反：玩家站在金币上把它打碎，若照搬就会变成
## 「站在原地永远捡不到，必须先走开 2 m 再走回来」。本函数只推迟时间，绝不碰离场标志。
func lock_pickup_after_spawn(seconds: float) -> void:
	_post_spawn_lockout_s = maxf(0.0, seconds)


func get_post_spawn_lockout_s() -> float:
	return _post_spawn_lockout_s


## 把「落地后再等 T 秒」写进同一个 `_pickup_grace_until_msec`：
## 只延后、不提前（取 max），因此与任何既有保护期取交集而非互相覆盖。
func _apply_post_spawn_lockout() -> void:
	if _post_spawn_lockout_s <= 0.0:
		return
	var until_msec := Time.get_ticks_msec() + int(round(_post_spawn_lockout_s * 1000.0))
	_pickup_grace_until_msec = maxi(_pickup_grace_until_msec, until_msec)


func _process(delta: float) -> void:
	if _collecting:
		_process_collection(delta)
		return
	if _chest_spawn_mode:
		_process_chest_spawn(delta)
		_update_player_distance()
		return
	if not _accepted and _visual != null and not _spawn_animating:
		_visual.rotation.y += delta * 1.35
		_visual.position.y = 0.46 + sin(Time.get_ticks_msec() * 0.0035 + float(get_instance_id() % 13)) * 0.07
	_update_player_distance()
	if not requires_manual_interaction() and _player_in_range and is_pickup_available() and Time.get_ticks_msec() >= _pickup_request_cooldown_until_msec:
		_pickup_request_cooldown_until_msec = Time.get_ticks_msec() + int(PICKUP_REQUEST_RETRY_S * 1000.0)
		pickup_requested.emit(self, item_data.duplicate(true))


## 生成后的真实掉落表现：默认先抛高，落地后连续弹两下；第二次落地前不允许拾取。
## 宝箱专用模式则从箱口沿空间抛物线飞到已经校验过的外围落点。
## 落点由 Dungeon3D 先做贴地与净空校验，动画只负责表现，不改变存档坐标。
func begin_spawn_animation(spawn_config: Dictionary = {}) -> void:
	if _spawn_animating or _accepted:
		return
	if str(spawn_config.get("mode", "")) == "chest_arc":
		_begin_chest_spawn_animation(spawn_config)
		return
	if _visual == null:
		# 没有视觉就没有动画可等：锁立刻起算。
		# 这里绝不能静默 return —— 否则「无视觉掉落」会整段绕过延迟。
		_apply_post_spawn_lockout()
		return
	_spawn_animating = true
	_pickup_unlocked = false
	_visual.position.y = 0.46
	var tween := create_tween()
	tween.tween_property(_visual, "position:y", 0.46 + SPAWN_LAUNCH_HEIGHT_M, SPAWN_RISE_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(_visual, "position:y", 0.46, SPAWN_FIRST_LANDING_S - SPAWN_RISE_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for index in range(SPAWN_BOUNCE_HEIGHTS_M.size()):
		var height := float(SPAWN_BOUNCE_HEIGHTS_M[index])
		var duration := float(SPAWN_BOUNCE_DURATIONS_S[index])
		tween.tween_property(_visual, "position:y", 0.46 + height, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(_visual, "position:y", 0.46, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_finish_spawn_animation)


func _begin_chest_spawn_animation(spawn_config: Dictionary) -> void:
	if _visual == null:
		_apply_post_spawn_lockout()
		return
	_spawn_animating = true
	_pickup_unlocked = false
	_chest_spawn_mode = true
	_chest_spawn_elapsed = 0.0
	_chest_spawn_start_global = spawn_config.get(
		"origin", global_position + Vector3.UP * 0.4
	) as Vector3
	_chest_spawn_landing_global = global_position + Vector3.UP * 0.46
	_chest_spawn_start_rotation = _visual.rotation
	_chest_spawn_roll_vector = spawn_config.get(
		"roll_vector", CHEST_SPAWN_DEFAULT_ROLL_VECTOR
	) as Vector3
	_visual.global_position = _chest_spawn_start_global
	if _label != null:
		_chest_label_was_visible = _label.transparency < 1.0
		_label.transparency = 1.0
	if _chest_spawn_tween != null and _chest_spawn_tween.is_valid():
		_chest_spawn_tween.kill()
	_chest_spawn_tween = create_tween()
	_chest_spawn_tween.tween_method(_update_chest_spawn_visual, 0.0, 1.0, CHEST_SPAWN_DURATION_S)
	_chest_spawn_tween.tween_callback(_finish_chest_spawn_animation)


func _update_chest_spawn_visual(progress: float) -> void:
	if _visual == null or _accepted:
		return
	_chest_spawn_elapsed = progress * CHEST_SPAWN_DURATION_S
	var curved := _chest_spawn_start_global.lerp(_chest_spawn_landing_global, progress)
	curved.y += CHEST_SPAWN_ARC_HEIGHT_M * 4.0 * progress * (1.0 - progress)
	_visual.global_position = curved
	_visual.rotation = _chest_spawn_start_rotation + _chest_spawn_roll_vector * progress


func _process_chest_spawn(_delta: float) -> void:
	# 宝箱轨迹由 Tween 驱动，而不是依赖当前房间节点仍在 process。
	# 这里保留分支只为兼容暂停/旧场景手动推进，不再重复更新位置。
	pass


func _finish_chest_spawn_animation() -> void:
	_chest_spawn_mode = false
	_spawn_animating = false
	_pickup_unlocked = true
	_visual.global_position = _chest_spawn_landing_global
	_visual.rotation = _chest_spawn_start_rotation + _chest_spawn_roll_vector
	if _label != null and _chest_label_was_visible:
		_label.transparency = 0.0
	# 落地稳定之后才起算「看得见但暂时捡不了」的窗口。
	# 起算点必须在这里，不能在生成侧写 `动画时长 + T` —— 那是第二处真源。
	_apply_post_spawn_lockout()
	if _player_in_range and not _accepted:
		_pickup_request_cooldown_until_msec = 0


func _finish_spawn_animation() -> void:
	_spawn_animating = false
	_pickup_unlocked = true
	# 落地稳定之后才起算「看得见但暂时捡不了」的窗口。
	# 起算点必须在这里，不能在生成侧写 `动画时长 + T` —— 那是第二处真源。
	_apply_post_spawn_lockout()
	if _player_in_range and not _accepted:
		_pickup_request_cooldown_until_msec = 0


func set_collection_target(target: Node3D) -> void:
	_collection_target = target


func accept_pickup(target: Node3D = null) -> void:
	if _accepted:
		return
	_accepted = true
	# 接受拾取即完成世界所有权交接。视觉飞入动画仍继续，但节点不能再作为
	# 地面物被快照、重放或再次拾取；否则“已装备但地面还留一把”会污染下线存档。
	remove_from_group("ground_loot_3d")
	_collecting = false
	if target != null:
		_collection_target = target
	if AudioManager != null:
		AudioManager.play_pickup_sfx(item_data, -4.0)
	set_deferred("monitoring", false)
	collision_mask = 0
	for child in find_children("*", "CollisionShape3D", true, false):
		(child as CollisionShape3D).set_deferred("disabled", true)
	if _visual == null:
		queue_free()
		return
	if _collection_target != null and is_instance_valid(_collection_target):
		_start_collection_animation()
		return
	# 没有目标时保留旧的向上回收兜底，仅供独立表现测试使用；正式拾取总是传玩家目标。
	var start_scale := _visual.scale
	var motion := create_tween().set_parallel(true)
	motion.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	motion.tween_property(_visual, "position", _visual.position + Vector3(0, 1.18, 0), PICKUP_ANIMATION_DURATION)
	motion.tween_property(_visual, "rotation:y", _visual.rotation.y + TAU * 1.65, PICKUP_ANIMATION_DURATION)
	if _label != null:
		# 名牌淡出必须走 transparency（见上方淡出硬约束）：描边不吃 modulate 的 alpha，
		# 只淡正文会让黑描边单独留在原地。
		motion.tween_property(_label, "transparency", 1.0, PICKUP_ANIMATION_DURATION * 0.72)
	var scale_tween := create_tween()
	scale_tween.tween_property(_visual, "scale", start_scale * 1.18, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	scale_tween.tween_property(_visual, "scale", start_scale * 0.04, PICKUP_ANIMATION_DURATION - 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	scale_tween.tween_callback(queue_free)


func _start_collection_animation() -> void:
	_collecting = true
	_collection_elapsed = 0.0
	_collection_start = _visual.global_position
	_collection_start_scale = _visual.scale
	if _label != null:
		_label.transparency = 1.0


func _process_collection(delta: float) -> void:
	if _visual == null:
		queue_free()
		return
	_collection_elapsed += delta
	var progress := clampf(_collection_elapsed / PICKUP_ANIMATION_DURATION, 0.0, 1.0)
	var target_position := _get_collection_target_position()
	var curved := _collection_start.lerp(target_position, progress)
	curved.y += COLLECTION_ARC_HEIGHT_M * 4.0 * progress * (1.0 - progress)
	_visual.global_position = curved
	_visual.rotation.y += delta * TAU * 5.0
	_visual.scale = _collection_start_scale.lerp(Vector3.ZERO, progress)
	if progress >= 1.0:
		queue_free()


func _get_collection_target_position() -> Vector3:
	if _collection_target == null or not is_instance_valid(_collection_target):
		return _collection_start + Vector3.UP * 0.5
	if _collection_target.has_method("get_loot_collection_target_position"):
		return _collection_target.get_loot_collection_target_position()
	return _collection_target.global_position + Vector3.UP * 0.65


func is_pickup_accepted() -> bool:
	return _accepted


## 发放前的统一前置条件，Dungeon3D 同样校验，避免其他请求路径绕过弹跳和保护期。
func is_pickup_available() -> bool:
	return not _accepted and _pickup_unlocked and not _spawn_animating \
		and (not _pickup_requires_player_exit or _player_exit_observed) \
		and Time.get_ticks_msec() >= _pickup_grace_until_msec


func _update_player_distance() -> void:
	if not is_instance_valid(_nearby_player) or not _nearby_player.is_inside_tree():
		_nearby_player = get_tree().get_first_node_in_group("player_3d") as Node3D
	_player_in_range = false
	if not is_instance_valid(_nearby_player) or not _nearby_player.is_inside_tree():
		return
	var offset := _nearby_player.global_position - global_position
	offset.y = 0.0
	_player_in_range = offset.length() <= pickup_distance_m
	if _pickup_requires_player_exit and not _player_in_range:
		_player_exit_observed = true


var _player_in_range := false


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player_3d"):
		return
	_nearby_player = body
	_update_player_distance()
	if requires_manual_interaction() or not _player_in_range or not is_pickup_available():
		return
	_pickup_request_cooldown_until_msec = Time.get_ticks_msec() + int(PICKUP_REQUEST_RETRY_S * 1000.0)
	pickup_requested.emit(self, item_data.duplicate(true))


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player_3d"):
		_player_in_range = false


func _build_visual(color: Color) -> void:
	_visual = ItemModelFactory3D.create_model(item_data, color, ItemModelFactory3D.MODEL_ROLE_GROUND)
	_visual.name = "LootVisual"
	var legacy_scale := (
		LEGACY_WEAPON_VISUAL_SCALE
		if str(item_data.get("type", "")) == "weapon"
		else LEGACY_ITEM_VISUAL_SCALE
	)
	_visual.scale = (
		Vector3.ONE * legacy_scale * CURRENT_BASE_SIZE_MULTIPLIER * size_scale_for_stack(item_data)
	)
	add_child(_visual)
	var shape := SphereShape3D.new()
	shape.radius = pickup_distance_m
	_pickup_collision_shape = CollisionShape3D.new()
	_pickup_collision_shape.position.y = 0.48
	_pickup_collision_shape.shape = shape
	add_child(_pickup_collision_shape)
	if not _should_show_name_label():
		return
	_label = Label3D.new()
	_label.name = "LootLabel"
	_label.position = Vector3(0, LABEL_HEIGHT_M, 0)
	## 业主 2026-09-29：地面掉落物名牌**只写名字**。
	## 原来武器会追加「 #编号 · 构筑 n/8」，那两项在拾取前对玩家没有任何决策价值，
	## 只把名牌撑长、挤小字号。武器实例号与构筑进度在背包（I）/ 工作台里看得更全。
	## 不要再把后缀加回来 —— 需要看实例身份请走 InventoryUI，别复刻到世界里。
	##
	## 业主 2026-10-18 追加：**掉落枪械必须体现品质（蓝 / 紫 / 金）**。
	## 品质决定伤害与命运卡格子，是拾取前唯一有决策价值的信息，与上面那条不冲突：
	## 这里加的是品质标签，不是实例身份。格式与取色统一由 `WeaponDropGrade` 给，
	## 别在本文件里另写一套前缀字符串。
	_label.text = WeaponDropGrade.label_for(item_data)
	_label.font_size = LABEL_FONT_SIZE
	_label.pixel_size = LABEL_PIXEL_SIZE
	_label.outline_size = LABEL_OUTLINE_SIZE
	_label.modulate = _label_tint(color)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 正对镜头 + 不参与深度遮挡：俯视相机下这才读得到（与敌人血条同口径）。
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	add_child(_label)


## 名牌着色。**品质色优先**：远处看不清两三个字时，颜色是唯一能分辨蓝/紫/金的信息。
## 无 `drop_grade`（零件 / 消耗品 / 货币）沿用旧的物品色提亮口径，行为不变。
static func label_tint_for(data: Dictionary, item_color: Color) -> Color:
	var grade := str(data.get("drop_grade", ""))
	if not WeaponDropGrade.is_valid(grade):
		return item_color.lightened(0.20)
	return WeaponDropGrade.color(grade).lightened(0.10)


func _label_tint(item_color: Color) -> Color:
	return label_tint_for(item_data, item_color)


## 货币判定。`__currency__` 与 `is_currency` 是同一口径，与
## Dungeon3D._on_ground_loot_requested / ItemModelFactory3D.get_model_kind 保持一致。
## 做成 static：验收场景直接调它取期望值，不必把策略复刻到测试里。
static func is_currency_item_data(data: Dictionary) -> bool:
	return bool(data.get("is_currency", false)) or str(data.get("id", "")) == "__currency__"


## 本堆的尺寸倍率。非货币恒 1.0；货币按 `count` 查 `CURRENCY_SCALE_TIERS`。
## 做成 static + 公开：验收场景直接调它取期望值，别在测试里复刻分档表。
static func size_scale_for_stack(data: Dictionary) -> float:
	if not is_currency_item_data(data):
		return 1.0
	return currency_scale_for_count(maxi(1, int(data.get("count", 1))))


## 货币数量 → 模型倍率（取「≤ 本数的最大档」）。分档表见 `CURRENCY_SCALE_TIERS`。
static func currency_scale_for_count(count: int) -> float:
	var scale := 1.0
	for tier in CURRENCY_SCALE_TIERS:
		if count >= int(tier["min_count"]):
			scale = float(tier["scale"])
	return scale


## 指定掉落是否挂头顶名牌。策略见 LABEL_DISPLAY_POLICY。
## 这是**唯一真源** —— 运行时与验收场景都调这里，别在别处再写一份判定。
static func should_show_name_label_for(data: Dictionary) -> bool:
	match LABEL_DISPLAY_POLICY:
		"none":
			return false
		"no_currency":
			return not is_currency_item_data(data)
		_:
			return true


func _is_currency_item() -> bool:
	return is_currency_item_data(item_data)


func _should_show_name_label() -> bool:
	return should_show_name_label_for(item_data)


func get_model_snapshot() -> Dictionary:
	var legacy_scale := (
		LEGACY_WEAPON_VISUAL_SCALE
		if str(item_data.get("type", "")) == "weapon"
		else LEGACY_ITEM_VISUAL_SCALE
	)
	return {
		"item_id": str(item_data.get("id", "")),
		"model_kind": ItemModelFactory3D.get_model_kind(item_data),
		"mesh_count": ItemModelFactory3D.count_mesh_instances(_visual) if _visual != null else 0,
		"uses_shared_model_factory": true,
		"accepted": _accepted,
		"pickup_animation_duration": PICKUP_ANIMATION_DURATION,
		"pickup_distance_m": pickup_distance_m,
		"pickup_distance_dynamic": true,
		"spawn_animating": _spawn_animating,
		"spawn_mode": "chest_arc" if _chest_spawn_mode else "default",
		"chest_spawn_elapsed_s": _chest_spawn_elapsed,
		"pickup_unlocked": _pickup_unlocked,
		"collecting": _collecting,
		"collection_target_valid": _collection_target != null and is_instance_valid(_collection_target),
		"pickup_grace_active": Time.get_ticks_msec() < _pickup_grace_until_msec,
		"post_spawn_lockout_s": _post_spawn_lockout_s,
		"pickup_grace_remaining_s": maxf(
			0.0, float(_pickup_grace_until_msec - Time.get_ticks_msec()) / 1000.0
		),
		"pickup_requires_player_exit": _pickup_requires_player_exit,
		"pickup_available": is_pickup_available(),
		"size_baseline_id": "entity_size_baseline_v2",
		"legacy_visual_scale": legacy_scale,
		"base_size_multiplier": CURRENT_BASE_SIZE_MULTIPLIER,
		"visual_scale": _visual.scale if _visual != null else Vector3.ZERO,
		"visual_world_position": _visual.global_position if _visual != null and _visual.is_inside_tree() else Vector3.ZERO,
		"visual_world_rotation": _visual.global_rotation if _visual != null and _visual.is_inside_tree() else Vector3.ZERO,
		# 名牌朝向：与 `Enemy3D.overhead_health_camera_billboard` 同一口径，
		# 让门禁能直接断言「俯视镜头读得到名字」，而不是只靠肉眼。
		# 注意：`label_shown == false`（如货币）时，下面三项一律为 false/""，
		# 那是「根本没挂名牌」，不是「挂了但没 billboard」。
		"label_shown": _label != null,
		"label_display_policy": LABEL_DISPLAY_POLICY,
		"is_currency": _is_currency_item(),
		# 货币按数量放大的实测值：探针据此断言「越多越大」，不必猜。
		"stack_size_scale": size_scale_for_stack(item_data),
		"stack_count": maxi(1, int(item_data.get("count", 1))),
		"label_camera_billboard": _label != null and _label.billboard == BaseMaterial3D.BILLBOARD_ENABLED,
		"label_no_depth_test": _label != null and _label.no_depth_test,
		"label_height_m": LABEL_HEIGHT_M,
		"label_text": _label.text if _label != null else "",
	}
