class_name EnemyIllumination3D
extends RefCounted
## 敌人三态受光传感器。只读取显式登记的真实 3D 光源，并使用物理射线确认投影遮挡。

signal illumination_state_changed(previous: String, current: String, context: Dictionary)

const STATE_DARKNESS := "darkness"
const STATE_ARTIFICIAL_LIGHT := "artificial_light"
const STATE_SUNLIGHT := "sunlight"
const VALID_STATES := [STATE_DARKNESS, STATE_ARTIFICIAL_LIGHT, STATE_SUNLIGHT]
const SUN_GROUP := &"gameplay_sun_3d"
const LOCAL_LIGHT_GROUP := &"gameplay_local_light_3d"
const RECEIVER_GROUP := &"enemy_3d"
const WORLD_RENDER_LAYER := 1

# 广播发现与装配事务都只覆盖同步调用栈，不跨帧保存。
static var _broadcast_tree: SceneTree
static var _broadcast_discovery_valid := false
static var _broadcast_batch: Dictionary = {}
static var _state_signal_depth := 0
static var _assembly_batches: Array[Dictionary] = []


static func begin_assembly_batch(tree: SceneTree) -> void:
	_assembly_batches.append({"tree": tree, "dirty": false, "registered": {}})


## 仅在同一棵树的同步装配已承诺整组刷新时，恢复实体可用最终落点作首次采样。
static func assembly_refresh_pending(tree: SceneTree) -> bool:
	return (
		_state_signal_depth == 0 and _broadcast_tree == null
		and not _assembly_batches.is_empty() and _assembly_batches.back()["tree"] == tree
		and bool(_assembly_batches.back()["dirty"])
	)


static func end_assembly_batch(tree: SceneTree) -> void:
	assert(not _assembly_batches.is_empty())
	assert(_assembly_batches.back()["tree"] == tree)
	var batch: Dictionary = _assembly_batches.pop_back()
	if not _assembly_batches.is_empty():
		_assembly_batches.back()["registered"].clear()
	if not batch["dirty"]:
		return
	if not _assembly_batches.is_empty() and _assembly_batches.back()["tree"] == tree:
		_assembly_batches.back()["dirty"] = true
	else:
		# 先关闭作用域，提交信号中的开关必须当场采样。
		refresh_light_receivers(tree)


static func notify_light_changed(tree: SceneTree) -> void:
	if _state_signal_depth == 0 and not _assembly_batches.is_empty() and _assembly_batches.back()["tree"] == tree:
		_assembly_batches.back()["dirty"] = true
		_assembly_batches.back()["registered"].clear()
		return
	refresh_light_receivers(tree)


static func refresh_light_receivers(tree: SceneTree) -> void:
	if not _assembly_batches.is_empty():
		_assembly_batches.back()["registered"].clear()
	var previous_tree := _broadcast_tree
	_broadcast_tree = tree
	_broadcast_discovery_valid = false
	_broadcast_batch = {"registered": {}}
	# 保留原 group 调用顺序和 Enemy3D 的 AI 失效入口。
	tree.call_group(RECEIVER_GROUP, "force_refresh_illumination", true)
	_broadcast_tree = previous_tree
	_broadcast_batch = {"registered": {}} if previous_tree != null else {}
	# 嵌套广播可能改变灯集合或空间桶，外层下一只敌人必须重新发现。
	_broadcast_discovery_valid = false


static func _discover_group_lights(tree: SceneTree, batch: Dictionary = {}) -> void:
	if GameplaySpatialRegistry3D == null:
		return
	for node in tree.get_nodes_in_group(SUN_GROUP):
		if node is DirectionalLight3D and (batch.is_empty() or _needs_registration(node, batch["registered"])):
			GameplaySpatialRegistry3D.register_node(node, GameplaySpatialRegistry3D.KIND_SUN)
	for node in tree.get_nodes_in_group(LOCAL_LIGHT_GROUP):
		if node is Light3D and not node is DirectionalLight3D:
			if batch.is_empty() or _needs_registration(node, batch["registered"]):
				GameplaySpatialRegistry3D.register_node(node, GameplaySpatialRegistry3D.KIND_LOCAL_LIGHT)


## 仅合并同次装配中未移动灯的重复空间注册。保留每只怪的候选查询、遮挡射线和状态提交。
static func _needs_registration(light: Light3D, registered: Dictionary) -> bool:
	var id := light.get_instance_id()
	var position := light.global_position
	if registered.has(id) and registered[id] == position and GameplaySpatialRegistry3D.has_registration(light):
		return false
	registered[id] = position
	return true


var sample_interval := 0.12
var sunlight_ray_length := 1000.0
var minimum_light_contribution := 0.035
var maximum_local_raycasts := 4
var occlusion_mask := 1

var illumination_state := STATE_DARKNESS
var sun_exposure_ratio := 0.0
var artificial_light_contribution := 0.0
var dominant_light_instance_id := 0
var dominant_light_kind := "none"
var last_sample_world_position := Vector3.ZERO
var last_sun_raycast_count := 0
var last_local_raycast_count := 0

var _enemy: CharacterBody3D
var _accumulator := 0.0
var _candidate_state := STATE_DARKNESS
var _candidate_count := 0
var _sun_lights: Array[DirectionalLight3D] = []
var _local_lights: Array[Light3D] = []
var _cache_age := INF


func configure(enemy: CharacterBody3D) -> void:
	_enemy = enemy
	# 依据实例错峰，避免同一帧集中对所有怪物执行物理射线。
	_accumulator = float(get_instance_id() % 97) / 97.0 * sample_interval


func tick(delta: float) -> void:
	if not is_instance_valid(_enemy) or not _enemy.is_inside_tree():
		return
	if str(_enemy.get("ai_state")) == "dead":
		return
	_accumulator += delta
	_cache_age += delta
	if _accumulator < sample_interval:
		return
	_accumulator = fmod(_accumulator, sample_interval)
	_sample_and_submit(false)


func force_refresh(commit_immediately := true, initial_sample := false, spawn_lights: Dictionary = {}) -> void:
	if not is_instance_valid(_enemy) or not _enemy.is_inside_tree():
		return
	var tree := _enemy.get_tree()
	var in_broadcast := tree == _broadcast_tree and _state_signal_depth == 0
	if in_broadcast and not _broadcast_discovery_valid:
		# 状态信号后仍重查两个组。只复用这次广播里位置不变且仍在登记的灯。
		_discover_group_lights(tree, _broadcast_batch)
		_broadcast_discovery_valid = true
	var discovery_done := in_broadcast and _broadcast_discovery_valid
	if initial_sample and _state_signal_depth == 0 and not in_broadcast:
		# 房间装配优先。普通出怪批次只复用登记，逐只重新发现移动、新增或注销的灯。
		var batch := spawn_lights
		if not _assembly_batches.is_empty() and _assembly_batches.back()["tree"] == tree:
			batch = _assembly_batches.back()
		if not batch.is_empty():
			_discover_group_lights(tree, batch)
			discovery_done = true
	_refresh_light_cache(not in_broadcast and not discovery_done, discovery_done)
	_sample_and_submit(commit_immediately)


func get_snapshot() -> Dictionary:
	return {
		"illumination_state": illumination_state,
		"valid_illumination_states": VALID_STATES.duplicate(),
		"sun_exposure_ratio": sun_exposure_ratio,
		"artificial_light_contribution": artificial_light_contribution,
		"dominant_light_instance_id": dominant_light_instance_id,
		"dominant_light_kind": dominant_light_kind,
		"last_sample_world_position": last_sample_world_position,
		"last_sun_raycast_count": last_sun_raycast_count,
		"last_local_raycast_count": last_local_raycast_count,
		"sun_light_count": _sun_lights.size(),
		"sunlight_required_sample_count": 2,
		"local_light_count": _local_lights.size(),
		"sample_interval": sample_interval,
	}


func find_nearby_dark_position(radius: float, candidate_count: int) -> Vector3:
	if not is_instance_valid(_enemy) or not _enemy.is_inside_tree():
		return Vector3.ZERO
	if _cache_age >= 1.0:
		_refresh_light_cache()
	var saved_sun_rays := last_sun_raycast_count
	var saved_local_rays := last_local_raycast_count
	var start_angle := float(_enemy.get_instance_id() % 29) / 29.0 * TAU
	var count := clampi(candidate_count, 4, 12)
	for index in range(count):
		var angle := start_angle + TAU * float(index) / float(count)
		var candidate := _enemy.global_position + Vector3(cos(angle), 0.0, sin(angle)) * radius
		if not _ray_is_clear(
			_enemy.global_position + Vector3.UP * 0.45,
			candidate + Vector3.UP * 0.45
		):
			continue
		var samples: Array[Vector3] = [
			candidate + Vector3.UP * 0.22,
			candidate + Vector3.UP * 0.68,
			candidate + Vector3.UP * 1.12,
		]
		var result := _evaluate(samples)
		if str(result.get("state", STATE_DARKNESS)) == STATE_DARKNESS:
			last_sun_raycast_count = saved_sun_rays
			last_local_raycast_count = saved_local_rays
			return candidate
	last_sun_raycast_count = saved_sun_rays
	last_local_raycast_count = saved_local_rays
	return Vector3.ZERO


func _sample_and_submit(commit_immediately: bool) -> void:
	if _cache_age >= 1.0:
		_refresh_light_cache()
	var samples := _body_sample_points()
	last_sample_world_position = samples[1]
	var result := _evaluate(samples)
	sun_exposure_ratio = float(result.get("sun_exposure_ratio", 0.0))
	artificial_light_contribution = float(result.get("artificial_light_contribution", 0.0))
	dominant_light_instance_id = int(result.get("dominant_light_instance_id", 0))
	dominant_light_kind = str(result.get("dominant_light_kind", "none"))
	_submit_state(str(result.get("state", STATE_DARKNESS)), commit_immediately)


func _evaluate(samples: Array[Vector3]) -> Dictionary:
	last_sun_raycast_count = 0
	last_local_raycast_count = 0
	var sun_result := _evaluate_sunlight(samples)
	if float(sun_result.get("ratio", 0.0)) > 0.0:
		return {
			"state": STATE_SUNLIGHT,
			"sun_exposure_ratio": sun_result["ratio"],
			"artificial_light_contribution": 0.0,
			"dominant_light_instance_id": sun_result["instance_id"],
			"dominant_light_kind": "sun",
		}
	var local_result := _evaluate_local_lights(samples)
	var contribution := float(local_result.get("contribution", 0.0))
	if contribution >= minimum_light_contribution:
		return {
			"state": STATE_ARTIFICIAL_LIGHT,
			"sun_exposure_ratio": 0.0,
			"artificial_light_contribution": contribution,
			"dominant_light_instance_id": local_result["instance_id"],
			"dominant_light_kind": local_result["kind"],
		}
	return {
		"state": STATE_DARKNESS,
		"sun_exposure_ratio": 0.0,
		"artificial_light_contribution": 0.0,
		"dominant_light_instance_id": 0,
		"dominant_light_kind": "none",
	}


func _evaluate_sunlight(samples: Array[Vector3]) -> Dictionary:
	for sun in _sun_lights:
		# Typed arrays can retain a freed Object placeholder until the next cache refresh.
		# Validate before passing it to a typed helper or reading its transform.
		if not is_instance_valid(sun):
			continue
		if sun.sky_mode == DirectionalLight3D.SKY_MODE_SKY_ONLY or not _is_active_light(sun):
			continue
		var toward_sun := sun.global_transform.basis.z.normalized()
		if toward_sun.is_zero_approx():
			continue
		# 中点直射是判定的必要条件。被挡时直接看下一盏太阳；
		# 通过时仍读取全部采样，保持曝光比例、两个采样点的门槛和优先级。
		var center := samples[1]
		last_sun_raycast_count += 1
		if not _ray_is_clear(center, center + toward_sun * sunlight_ray_length):
			continue
		var exposed := 1
		for sample_index in range(samples.size()):
			if sample_index == 1:
				continue
			var sample := samples[sample_index]
			last_sun_raycast_count += 1
			if _ray_is_clear(sample, sample + toward_sun * sunlight_ray_length):
				exposed += 1
		var required_samples := mini(samples.size(), maxi(1, int(ceil(samples.size() * 2.0 / 3.0))))
		if exposed >= required_samples:
			return {
				"ratio": float(exposed) / float(samples.size()),
				"instance_id": sun.get_instance_id(),
			}
	return {"ratio": 0.0, "instance_id": 0}


func _evaluate_local_lights(samples: Array[Vector3]) -> Dictionary:
	var candidates: Array[Dictionary] = []
	# 身体和寻暗点均沿竖线采样。水平距离已超出照射半径时，整列采样点都不可能受光。
	var column := samples[0] if not samples.is_empty() else Vector3.ZERO
	for light in _local_lights:
		# 房间卸载后，缓存刷新前可能残留已释放的灯，先验证再传入带类型的辅助函数。
		if not is_instance_valid(light) or not _is_active_light(light):
			continue
		if minimum_light_contribution > 0.0:
			var reach := light.get_param(Light3D.PARAM_RANGE)
			var offset := light.global_position - column
			if offset.x * offset.x + offset.z * offset.z > reach * reach:
				continue
		for sample in samples:
			var contribution := _theoretical_contribution(light, sample)
			if contribution < minimum_light_contribution:
				continue
			candidates.append({
				"light": light,
				"sample": sample,
				"contribution": contribution,
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["contribution"]) > float(b["contribution"])
	)
	var raycast_count := mini(candidates.size(), maximum_local_raycasts)
	for index in range(raycast_count):
		var candidate := candidates[index]
		var light := candidate["light"] as Light3D
		last_local_raycast_count += 1
		if light == null or not _ray_is_clear(
			candidate["sample"],
			light.global_position,
			_light_owner_exclusion(light)
		):
			continue
		return {
			"contribution": candidate["contribution"],
			"instance_id": light.get_instance_id(),
			"kind": str(light.get_meta("gameplay_light_kind", _light_kind(light))),
		}
	return {"contribution": 0.0, "instance_id": 0, "kind": "none"}


func _theoretical_contribution(light: Light3D, sample: Vector3) -> float:
	var offset := sample - light.global_position
	var distance := offset.length()
	if light is OmniLight3D:
		var omni := light as OmniLight3D
		if distance >= omni.omni_range or omni.omni_range <= 0.0:
			return 0.0
		var remaining := clampf(1.0 - distance / omni.omni_range, 0.0, 1.0)
		return omni.light_energy * pow(remaining, maxf(0.1, omni.omni_attenuation))
	if light is SpotLight3D:
		var spot := light as SpotLight3D
		if distance >= spot.spot_range or spot.spot_range <= 0.0 or distance <= 0.001:
			return 0.0
		var beam_direction := -spot.global_transform.basis.z.normalized()
		var alignment := beam_direction.dot(offset / distance)
		var outer_cos := cos(deg_to_rad(spot.spot_angle))
		if alignment <= outer_cos:
			return 0.0
		var angular := clampf((alignment - outer_cos) / maxf(0.0001, 1.0 - outer_cos), 0.0, 1.0)
		angular = pow(angular, maxf(0.1, spot.spot_angle_attenuation))
		var remaining := clampf(1.0 - distance / spot.spot_range, 0.0, 1.0)
		return spot.light_energy * pow(remaining, maxf(0.1, spot.spot_attenuation)) * angular
	return 0.0


func _is_active_light(light: Light3D) -> bool:
	return (
		is_instance_valid(light)
		and light.is_inside_tree()
		and light.is_visible_in_tree()
		and light.light_energy > 0.001
		and (light.light_cull_mask & WORLD_RENDER_LAYER) != 0
	)


# 每个传感器独立复用参数。每次覆盖端点、掩码和排除对象，不缓存物理查询结果。
var _shadow_query: PhysicsRayQueryParameters3D


func _ray_is_clear(from: Vector3, to: Vector3, extra_exclude: Array[RID] = []) -> bool:
	if from.distance_squared_to(to) <= 0.0001:
		return true
	var exclude: Array[RID] = [_enemy.get_rid()]
	for rid in extra_exclude:
		if rid.is_valid() and rid not in exclude:
			exclude.append(rid)
	var direction := (to - from).normalized()
	if _shadow_query == null:
		_shadow_query = PhysicsRayQueryParameters3D.new()
		_shadow_query.collide_with_areas = false
		_shadow_query.collide_with_bodies = true
	_shadow_query.from = from + direction * 0.025
	_shadow_query.to = to - direction * 0.025
	_shadow_query.collision_mask = occlusion_mask
	_shadow_query.exclude = exclude
	return _enemy.get_world_3d().direct_space_state.intersect_ray(_shadow_query).is_empty()


func _light_owner_exclusion(light: Light3D) -> Array[RID]:
	var result: Array[RID] = []
	var owner_instance_id := int(light.get_meta("gameplay_light_owner_instance_id", 0))
	if owner_instance_id <= 0:
		return result
	var owner_object := instance_from_id(owner_instance_id)
	if owner_object is CollisionObject3D and is_instance_valid(owner_object):
		result.append((owner_object as CollisionObject3D).get_rid())
	return result


func _body_sample_points() -> Array[Vector3]:
	var height := 1.2 * absf(_enemy.global_transform.basis.y.length())
	var shape_node := _enemy.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node != null:
		if shape_node.shape is CylinderShape3D:
			height = (shape_node.shape as CylinderShape3D).height * absf(_enemy.global_transform.basis.y.length())
		elif shape_node.shape is CapsuleShape3D:
			height = (shape_node.shape as CapsuleShape3D).height * absf(_enemy.global_transform.basis.y.length())
	var base := _enemy.global_position
	return [
		base + Vector3.UP * height * 0.18,
		base + Vector3.UP * height * 0.52,
		base + Vector3.UP * height * 0.86,
	]


func _submit_state(next_state: String, commit_immediately: bool) -> void:
	if not VALID_STATES.has(next_state):
		next_state = STATE_DARKNESS
	if commit_immediately:
		_candidate_state = next_state
		_candidate_count = 2
		_commit_state(next_state)
		return
	if next_state != _candidate_state:
		_candidate_state = next_state
		_candidate_count = 1
		return
	_candidate_count += 1
	if _candidate_count >= 2:
		_commit_state(next_state)


func _commit_state(next_state: String) -> void:
	if illumination_state == next_state:
		return
	var previous := illumination_state
	illumination_state = next_state
	# 同步订阅者可新增/移动灯或再次开关；下一次刷新不可复用回调前的发现。
	_broadcast_discovery_valid = false
	_state_signal_depth += 1
	illumination_state_changed.emit(previous, next_state, get_snapshot())
	_state_signal_depth -= 1
	_broadcast_discovery_valid = false


func _refresh_light_cache(discover_group_lights := false, group_discovery_already_done := false) -> void:
	_sun_lights.clear()
	_local_lights.clear()
	# 单敌公开强刷仍重新发现；广播内只复用当前同步调用栈的发现结果。
	if discover_group_lights:
		_discover_group_lights(_enemy.get_tree())
	var sun_candidates: Array = (
		GameplaySpatialRegistry3D.query_kind(GameplaySpatialRegistry3D.KIND_SUN)
		if GameplaySpatialRegistry3D != null
		else _enemy.get_tree().get_nodes_in_group(SUN_GROUP)
	)
	var local_candidates: Array = (
		GameplaySpatialRegistry3D.query_radius(
			_enemy.global_position,
			72.0,
			[GameplaySpatialRegistry3D.KIND_LOCAL_LIGHT]
		)
		if GameplaySpatialRegistry3D != null
		else _enemy.get_tree().get_nodes_in_group(LOCAL_LIGHT_GROUP)
	)
	# 无注册表的降级路径仍支持单文件场景。
	if sun_candidates.is_empty():
		sun_candidates = _enemy.get_tree().get_nodes_in_group(SUN_GROUP)
		if GameplaySpatialRegistry3D != null and not group_discovery_already_done:
			for node in sun_candidates:
				if node is DirectionalLight3D:
					GameplaySpatialRegistry3D.register_node(node, GameplaySpatialRegistry3D.KIND_SUN)
	if local_candidates.is_empty():
		local_candidates = _enemy.get_tree().get_nodes_in_group(LOCAL_LIGHT_GROUP)
		if GameplaySpatialRegistry3D != null and not group_discovery_already_done:
			for node in local_candidates:
				if node is Light3D and not node is DirectionalLight3D:
					GameplaySpatialRegistry3D.register_node(node, GameplaySpatialRegistry3D.KIND_LOCAL_LIGHT)
	for node in sun_candidates:
		if node is DirectionalLight3D:
			_sun_lights.append(node as DirectionalLight3D)
	for node in local_candidates:
		if node is Light3D and not node is DirectionalLight3D:
			_local_lights.append(node as Light3D)
	_cache_age = 0.0


func _light_kind(light: Light3D) -> String:
	if light is SpotLight3D:
		return "spot"
	if light is OmniLight3D:
		return "omni"
	return "none"
