extends Node
## A world-local queue for visual-only work. No gameplay state lives here.

const NODE_NAME := "WorldPresentationQueue3D"
const PREFETCH_MARGIN_M := 6.0
const PREFETCH_VERTICAL_M := 5.0
const FALLBACK_SCREEN_RADIUS_M := 12.0
const MAX_SCREEN_RADIUS_M := 40.0
const SOFT_JOBS_PER_FRAME := 2
const SOFT_BUDGET_USEC := 2000
const RESERVE_MODEL_LIMIT := 8
const OUTSIDE := -1
const PREFETCH := 0
const REQUIRED := 1

var enabled := true
var room_preparation_enabled := true
const CRT_LIMIT := 6
var _crt_stock: Array[Dictionary] = []
var _crt_borrowed := 0
var _crt_misses := 0
var _normal_model_reserve: Dictionary[String, Array] = {}
var _reserved_model_count := 0
var _recent_models: Array[String] = []
var _refill_pending := false
var _refilled_model_count := 0
var _missed_model_count := 0
var _borrowed_model_count := 0
var _optional_visuals_submitted := 0
var _focus_id := 0
var _pending: Dictionary = {}
var _last_required := 0
var _last_prefetched := 0
var _last_usec := 0


func _ready() -> void:
	# Run after normal game and camera updates, before rendering this frame.
	process_priority = 100
	set_process(not _pending.is_empty())


static func install(host: Node, focus: Node3D = null) -> void:
	var queue := host.get_node_or_null(NODE_NAME)
	if queue == null:
		queue = load("res://src/world3d/WorldPresentationQueue3D.gd").new()
		queue.name = NODE_NAME
		queue.set("enabled", not OS.get_cmdline_user_args().has("--no-presentation-stream"))
		queue.set("room_preparation_enabled", bool(queue.get("enabled")) and not OS.get_cmdline_user_args().has("--no-room-preparation"))
		host.add_child(queue)
	if is_instance_valid(focus):
		queue.set_focus(focus)


func set_focus(focus: Node3D) -> void:
	_focus_id = focus.get_instance_id() if is_instance_valid(focus) else 0


static func find_for(node: Node) -> Node:
	var host := node.get_parent()
	while host != null and not host is Viewport:
		var queue := host.get_node_or_null(NODE_NAME)
		if queue != null:
			return queue
		host = host.get_parent()
	return null


func submit(anchor: Node3D, slot: StringName, local_bounds: AABB, attach: Callable, available := Callable(), required_in_view := true) -> void:
	if not enabled or not is_inside_tree() or get_viewport().get_camera_3d() == null:
		attach.call()
		return
	var key := _key(anchor, slot)
	if not required_in_view and not _pending.has(key):
		_optional_visuals_submitted += 1
	_pending[key] = {"id": anchor.get_instance_id(), "bounds": local_bounds, "attach": attach,
		"available": available, "required_in_view": required_in_view}
	set_process(true)


func cancel(anchor: Node3D, slot: StringName) -> void:
	_pending.erase(_key(anchor, slot))


## A reserve contains pristine visual nodes outside the SceneTree. The real
## avatar runs its normal initialization and owns the node after checkout.
func prepare_crt(kind: String) -> bool:
	if not room_preparation_enabled:
		return false
	var path := str(preload("res://src/enemy3d/CrtEnemyRules.gd").WAKE_VISUALS.get(kind, ""))
	var scene := ResourceLoader.get_cached_ref(path) as PackedScene
	if scene == null:
		return false
	if _crt_stock.size() >= CRT_LIMIT:
		for old in _crt_stock:
			if old.kind != kind:
				old.visual.free()
				_crt_stock.erase(old)
				break
		if _crt_stock.size() >= CRT_LIMIT:
			return false
	var item := EnemyAvatar3D.build_crt_body(kind, scene)
	if item.is_empty():
		return false
	item.kind = kind
	_crt_stock.append(item)
	return true


func take_crt(kind: String) -> Dictionary:
	for item in _crt_stock:
		if item.kind == kind:
			_crt_stock.erase(item)
			_crt_borrowed += 1
			return item
	_crt_misses += 1
	return {}


func prepare_normal_model(path: String, limit := RESERVE_MODEL_LIMIT) -> bool:
	if not room_preparation_enabled or _reserved_model_count >= limit:
		return false
	var scene := ResourceLoader.get_cached_ref(path) as PackedScene
	if scene == null:
		return false
	var model := scene.instantiate()
	if not model is Node3D:
		if is_instance_valid(model):
			model.free()
		return false
	if not _normal_model_reserve.has(path):
		_normal_model_reserve[path] = []
	_normal_model_reserve[path].append(model)
	_reserved_model_count += 1
	return true


func take_normal_model(path: String) -> Node3D:
	# 按实际需求补货。邻房预测没命中时，下一批同模型也能使用离树实例。
	if enabled and room_preparation_enabled and not path.is_empty():
		if _recent_models.size() >= RESERVE_MODEL_LIMIT:
			_recent_models.pop_front()
		_recent_models.append(path)
		_refill_pending = true
		set_process(true)
	if not _normal_model_reserve.has(path):
		_missed_model_count += 1
		return null
	var model := _normal_model_reserve[path].pop_back() as Node3D
	if _normal_model_reserve[path].is_empty():
		_normal_model_reserve.erase(path)
	_reserved_model_count -= 1
	_borrowed_model_count += 1
	return model


## 最近 8 次实际挂载决定每条路径的目标数量。单一编成允许占满 8 个名额，
## 混编则按需要分配。只替换未入树且没有对应需求的余量，每次空闲帧最多做一次创建或释放。
func _refill_normal_model(delta: float, started: int) -> void:
	if not enabled or not room_preparation_enabled:
		_recent_models.clear()
		_refill_pending = false
		return
	if delta > 0.020 or Time.get_ticks_usec() - started >= SOFT_BUDGET_USEC:
		return
	var path := ""
	var shortage := 0
	for index in range(_recent_models.size() - 1, -1, -1):
		var candidate := _recent_models[index]
		var held := _normal_model_reserve[candidate].size() if _normal_model_reserve.has(candidate) else 0
		var needed := _recent_models.count(candidate) - held
		if needed > shortage and ResourceLoader.has_cached(candidate):
			path = candidate
			shortage = needed
	_refill_pending = false
	if path.is_empty():
		return
	if _reserved_model_count >= RESERVE_MODEL_LIMIT:
		for other: String in _normal_model_reserve.keys():
			var stock: Array = _normal_model_reserve[other]
			if stock.size() <= _recent_models.count(other):
				continue
			var excess := stock.pop_front() as Node3D
			if stock.is_empty():
				_normal_model_reserve.erase(other)
			_reserved_model_count -= 1
			excess.free()
			_refill_pending = true
			return
		return
	if prepare_normal_model(path):
		_refilled_model_count += 1
		_refill_pending = true


func _exit_tree() -> void:
	for item in _crt_stock:
		item.visual.free()
	_crt_stock.clear()
	_recent_models.clear()
	_refill_pending = false
	for models: Array in _normal_model_reserve.values():
		for model: Node3D in models:
			model.free()
	_normal_model_reserve.clear()
	_reserved_model_count = 0
	_pending.clear()


func get_snapshot() -> Dictionary:
	return {"crt_stock": _crt_stock.size(), "crt_borrowed": _crt_borrowed, "crt_misses": _crt_misses,
		"pending": _pending.size(), "required": _last_required, "prefetched": _last_prefetched,
		"usec": _last_usec, "reserved_models": _reserved_model_count, "borrowed_models": _borrowed_model_count,
		"refilled_models": _refilled_model_count, "model_misses": _missed_model_count,
		"optional_visuals_submitted": _optional_visuals_submitted}


func _process(_delta: float) -> void:
	var start := Time.get_ticks_usec()
	_last_required = 0
	_last_prefetched = 0
	if _pending.is_empty():
		if _refill_pending:
			_refill_normal_model(_delta, start)
		_last_usec = Time.get_ticks_usec() - start
		set_process(_refill_pending)
		return
	var camera := get_viewport().get_camera_3d()
	var planes: Array[Plane] = camera.get_frustum() if camera != null else []
	var focus := instance_from_id(_focus_id) as Node3D if _focus_id != 0 else null
	var has_focus := is_instance_valid(focus) and focus.is_inside_tree() and not focus.is_queued_for_deletion()
	var origin := focus.global_position if has_focus else (camera.global_position if camera != null else Vector3.ZERO)
	# 只保留本帧能提交的最近几项，避免为每个候选分配字典并全量排序。
	var radius_squared := -1.0
	var keys: Array[String] = []
	var distances: Array[float] = []
	var visible_count := 0
	for key: String in _pending.keys():
		# 上一个挂接回调可能撤销同组的其它待办。
		if not _pending.has(key):
			continue
		var job: Dictionary = _pending[key]
		var anchor := instance_from_id(int(job.id)) as Node3D
		if not is_instance_valid(anchor) or not anchor.is_inside_tree() or anchor.is_queued_for_deletion():
			_pending.erase(key)
			continue
		var available: Callable = job.available
		if available.is_valid() and not bool(available.call()):
			continue
		var bounds: AABB = anchor.global_transform * (job.bounds as AABB)
		var priority := classify_bounds(planes, bounds) if enabled else REQUIRED
		if priority == REQUIRED and bool(job.required_in_view):
			if _commit(key):
				_last_required += 1
			continue
		var on_screen := priority == REQUIRED
		if not on_screen:
			if has_focus:
				if radius_squared < 0.0:
					var radius := screen_ground_radius(camera, origin.y) + PREFETCH_MARGIN_M
					radius_squared = radius * radius
				if focus_distance_squared(bounds, origin) > radius_squared:
					continue
			elif priority != PREFETCH:
				continue
		var distance := origin.distance_squared_to(bounds.get_center())
		var slot := 0 if on_screen else visible_count
		var end := visible_count if on_screen else keys.size()
		while slot < end and distances[slot] <= distance:
			slot += 1
		if slot >= SOFT_JOBS_PER_FRAME:
			continue
		keys.insert(slot, key)
		distances.insert(slot, distance)
		if on_screen:
			visible_count = mini(visible_count + 1, SOFT_JOBS_PER_FRAME)
		if keys.size() > SOFT_JOBS_PER_FRAME:
			keys.pop_back()
			distances.pop_back()
	for key in keys:
		if Time.get_ticks_usec() - start >= SOFT_BUDGET_USEC:
			break
		if _commit(key):
			_last_prefetched += 1
	if _last_required == 0 and _last_prefetched == 0 and _refill_pending:
		_refill_normal_model(_delta, start)
	_last_usec = Time.get_ticks_usec() - start
	if _pending.is_empty() and not _refill_pending:
		set_process(false)


## Camera frustum normals point outward. Test the closest corner against each plane.
static func classify_bounds(planes: Array[Plane], bounds: AABB) -> int:
	var center := bounds.get_center()
	var half := bounds.size * 0.5
	var result := REQUIRED
	for plane in planes:
		var distance := plane.distance_to(center) - plane.normal.abs().dot(half)
		if distance > PREFETCH_MARGIN_M:
			return OUTSIDE
		if distance > 0.0:
			result = PREFETCH
	return result


## Take the largest horizontal distance from screen center to a corner where
## the camera rays meet the player's floor. Deliberately ignore camera offset
## from the player: a cutaway should not inflate the player-centered circle.
static func screen_ground_radius(camera: Camera3D, floor_y: float) -> float:
	if camera == null:
		return FALLBACK_SCREEN_RADIUS_M
	var rect := camera.get_viewport().get_visible_rect()
	var ground := Plane(Vector3.UP, floor_y)
	var screen_center := rect.get_center()
	var center: Variant = ground.intersects_ray(camera.project_ray_origin(screen_center), camera.project_ray_normal(screen_center))
	if center == null:
		return FALLBACK_SCREEN_RADIUS_M
	var radius := 0.0
	for point: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
		var corner: Variant = ground.intersects_ray(camera.project_ray_origin(point), camera.project_ray_normal(point))
		if corner == null:
			return clampf(maxf(radius, FALLBACK_SCREEN_RADIUS_M), 0.0, MAX_SCREEN_RADIUS_M)
		radius = maxf(radius, (corner as Vector3).distance_to(center as Vector3))
	return minf(radius, MAX_SCREEN_RADIUS_M)


static func focus_distance_squared(bounds: AABB, origin: Vector3) -> float:
	var nearest := origin.clamp(bounds.position, bounds.end)
	if absf(nearest.y - origin.y) > PREFETCH_VERTICAL_M:
		return INF
	return Vector2(nearest.x - origin.x, nearest.z - origin.z).length_squared()


func _commit(key: String) -> bool:
	if not _pending.has(key):
		return false
	var attach: Callable = _pending[key].attach
	_pending.erase(key)
	if not attach.is_valid():
		return false
	attach.call()
	return true


static func _key(anchor: Node3D, slot: StringName) -> String:
	return "%d:%s" % [anchor.get_instance_id(), slot]
