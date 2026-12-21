extends Node
## 远征02 下两层。只编排本场景内的事件，怪物、伤害、导航和门仍由正式战斗系统管理。

const SIMPLE := preload("res://src/world3d/Expedition02SimpleMonster3D.gd")
const TYPES := {"zombie": "melee_chaser", "nurse": "ranged_caster"}
const DATA_PATH := "res://data/level_plans/expedition_02/gameplay/floor_%02d_gameplay.json"

const LIGHT_RANGE_M := 7.5
const LIGHT_HOLD_SEC := 1.0
const LIGHT_SUCCESS_SEC := 0.85
const LIGHT_AIM_DOT := 0.9781476 # cos(12°)，比入口手电门更窄
const ALERT_COLOR := Color(1.0, 0.13, 0.08)
const FOCUS_COLOR := Color(1.0, 0.8, 0.2)
const SAFE_COLOR := Color(0.45, 1.0, 0.78)

var _tower
var _floor_number: int
var _installed := false
var _shadow := preload("res://src/world3d/Expedition02NurseShadow3D.gd").new()
var _rooms := {}
var _events := {}
var _by_room := {}
var _groups := {}
var _sealed := {}
var _spawned := {}
var _cleared := {}
var _failed := {}
var _retry := {}
var _rings := {}
var _focus_labels := {}
var _approach_rings := {}
var _focus_progress := {}
var _bypassed := {}
var _feedback := {}
var _pending_rewards := {}
var _corridors := {}
var _pursuit_rooms := {}
var _target_refresh := 0.0
var _last_room := ""
var _last_point := Vector2.ZERO


var _glimpse := preload("res://src/world3d/Expedition02PeripheralCrawl3D.gd").new()

func setup(tower, floor_number: int) -> void:
	if _installed:
		return
	_tower = tower
	_floor_number = floor_number
	for room in tower._rooms:
		var record: Dictionary = tower._find_record(room.room_id)
		_rooms[str(record.get("floor_plan_key", record.get("key", "")))] = room
		var dims: Vector2 = room.get_dimensions()
		if minf(dims.x, dims.y) <= 5.01:
			_corridors[room.room_id] = room
	var path := DATA_PATH % floor_number
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary or int(raw.get("floor_number", 0)) != floor_number or not _load_events(raw.get("events", [])):
		push_error("[Expedition02] Invalid lower floor encounter data: %s" % path)
		set_physics_process(false)
		return
	_shadow.name = "NurseShadow"
	add_child(_shadow)
	_shadow.configure(raw.get("nurse_shadow", {}))
	for id in _events:
		var event: Dictionary = _events[id]
		if event.has("center"):
			_rings[id] = _make_ring(event)
	# 反向进廊时圈缘可能紧挨通口，记录能直接照到该圈的相邻廊段。
	for room in _corridors.values():
		for port in room.connection_ports:
			var peer := str(port.get("target_room_id", ""))
			if not port.get("open_passage", false) or not _corridors.has(peer):
				continue
			var mouth := Vector2(port.position_m[0], port.position_m[1])
			var tangent := Vector2(port.outward[1], -port.outward[0])
			for id in _by_room.get(peer, []):
				if not _focus_labels.has(id):
					continue
				var local: Vector3 = room.to_local(_rings[id].global_position)
				var target := Vector2(local.x, local.z)
				if target.distance_to(mouth) <= 4.0:
					if not _approach_rings.has(room.room_id):
						_approach_rings[room.room_id] = []
					_approach_rings[room.room_id].append({
						"id": id, "target": target,
						"a": mouth - tangent * 2.35, "b": mouth + tangent * 2.35,
					})
	add_child(_glimpse)
	_glimpse.configure(_rooms, floor_number)
	_installed = true


func _load_events(values: Array) -> bool:
	for event in values:
		var id := str(event.get("id", ""))
		var room := _rooms.get(event.get("room_key", "")) as DungeonRoom3D
		if id.is_empty() or _events.has(id) or not is_instance_valid(room):
			return false
		if event.has("center") and (event.center.size() != 2 or float(event.get("radius", 0)) <= 0):
			return false
		var group := str(event.get("seal_group", ""))
		# 无门通廊永不封锁。旧配置遗留的组不能变成空气墙或拦住通向支室的门。
		if _corridors.has(room.room_id) and not group.is_empty():
			event = event.duplicate()
			event["seal_group"] = ""
			group = ""
		if not group.is_empty():
			if not _groups.has(group):
				_groups[group] = []
			for other in _groups[group]:
				if _events[other].room_key != event.room_key:
					return false
			_groups[group].append(id)
		for pack in event.get("packs", []):
			if not TYPES.has(pack.get("kind")) or pack.get("points", []).is_empty():
				return false
			for point in pack.points:
				if point.size() != 2:
					return false
		_events[id] = event
		if not _by_room.has(room.room_id):
			_by_room[room.room_id] = []
		_by_room[room.room_id].append(id)
	# 即使表内顺序不同也允许前置依赖，拒绝循环和缺失，避免封门死锁。
	var resolved := {}
	while resolved.size() < _events.size():
		var before := resolved.size()
		for id in _events:
			if _requirements_met(_events[id], resolved):
				resolved[id] = true
		if resolved.size() == before:
			return false
	return not _events.is_empty()


func _requirements_met(event: Dictionary, complete: Dictionary) -> bool:
	for id in event.get("requires", []):
		if not complete.has(id):
			return false
	return true


func _make_ring(event: Dictionary) -> MeshInstance3D:
	var room := _rooms[event.room_key] as DungeonRoom3D
	var ring := MeshInstance3D.new()
	ring.name = "Trigger_" + str(event.id)
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.12, float(event.radius) - 0.14)
	mesh.outer_radius = float(event.radius)
	mesh.rings = 40
	mesh.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = ALERT_COLOR if not event.get("packs", []).is_empty() else SAFE_COLOR
	mesh.material = mat
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	add_child(ring)
	ring.global_position = room.to_global(Vector3(event.center[0], 0.05, event.center[1]))
	if (_corridors.has(room.room_id) and not event.get("packs", []).is_empty()
			and str(event.get("seal_group", "")).is_empty() and str(event.get("reward_item_id", "")).is_empty()):
		var hint := Label3D.new()
		hint.name = "Focus"
		hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		hint.pixel_size = 0.010 if _floor_number == 2 else 0.012
		hint.font_size = 32
		hint.outline_size = 8
		hint.position = Vector3(0.0, 0.3, -1.48) if _floor_number == 2 else Vector3(0.0, 0.65, 0.0)
		hint.visible = false
		ring.add_child(hint)
		_focus_labels[event.id] = hint
	return ring


func _cancel_focus(id: String) -> void:
	if _focus_progress.erase(id):
		var ring := _rings[id] as MeshInstance3D
		(ring.get_active_material(0) as StandardMaterial3D).albedo_color = ALERT_COLOR
		_focus_labels[id].visible = false


func _aims_at(ring: MeshInstance3D) -> bool:
	var light := _tower.player.get_node_or_null("PlayerFlashlight3D") as PlayerFlashlight3D
	if light == null or not light.is_light_enabled() or light.is_depleted() or light.get_effective_charge_ratio() <= 0.001:
		return false
	var offset: Vector3 = ring.global_position - _tower.player.global_position
	var aim: Vector3 = _tower.player.aim_direction
	offset.y = 0.0
	aim.y = 0.0
	return offset.length_squared() <= LIGHT_RANGE_M * LIGHT_RANGE_M and aim.normalized().dot(offset.normalized()) >= LIGHT_AIM_DOT


func _focus_ring(id: String, ring: MeshInstance3D, delta: float) -> void:
	if not _focus_labels.has(id):
		return
	if not _aims_at(ring):
		_cancel_focus(id)
		return
	var progress := minf(1.0, float(_focus_progress.get(id, 0.0)) + delta / LIGHT_HOLD_SEC)
	var label := _focus_labels[id] as Label3D
	var mat := ring.get_active_material(0) as StandardMaterial3D
	label.visible = true
	if not is_equal_approx(progress, 1.0):
		_focus_progress[id] = progress
		mat.albedo_color = ALERT_COLOR.lerp(FOCUS_COLOR, progress)
		label.text = "照稳  %d%%" % floori(progress * 100.0)
		return
	# 绕过不提交出怪或清场，不调用奖励链。先留短暂确认，再撤下标记。
	_focus_progress.erase(id)
	_bypassed[id] = true
	_feedback[id] = LIGHT_SUCCESS_SEC
	mat.albedo_color = SAFE_COLOR
	label.text = "保持休眠"
	label.modulate = SAFE_COLOR


func _preview_nearby(current: String, delta: float) -> void:
	if not _approach_rings.has(current):
		return
	var pos: Vector3 = _corridors[current].to_local(_tower.player.global_position)
	var here := Vector2(pos.x, pos.z)
	for preview in _approach_rings[current]:
		var id: String = preview.id
		if _spawned.has(id) or _failed.has(id) or _bypassed.has(id) or _retry.has(id) or not _requirements_met(_events[id], _cleared):
			continue
		var ring := _rings[id] as MeshInstance3D
		var distance := here.distance_to(preview.target)
		ring.visible = distance <= LIGHT_RANGE_M and Geometry2D.segment_intersects_segment(here, preview.target, preview.a, preview.b) != null
		if ring.visible and distance > float(_events[id].radius):
			_focus_ring(id, ring, delta)
		else:
			_cancel_focus(id)


func _physics_process(delta: float) -> void:
	_tick(delta)


func tick_for_test(delta: float) -> void:
	_tick(delta)


func _tick(delta: float) -> void:
	if not _installed or not is_instance_valid(_tower) or not is_instance_valid(_tower.player):
		return
	_glimpse.advance(delta, _tower.get_current_room_id(), _tower.player)
	var current: String = _tower.get_current_room_id()
	if current != _last_room:
		_update_pursuit_rooms(current)
		for prev in _approach_rings.get(_last_room, []):
			_cancel_focus(prev.id)
			_feedback.erase(prev.id)
			_rings[prev.id].visible = false
		for id in _by_room.get(_last_room, []):
			if _rings.has(id):
				_cancel_focus(id)
				_feedback.erase(id)
				_rings[id].visible = false
	for id in _feedback.keys():
		_feedback[id] -= delta
		if _feedback[id] <= 0.0:
			_feedback.erase(id)
			_rings[id].visible = false
	_preview_nearby(current, delta)
	for id in _by_room.get(current, []):
		if _spawned.has(id) and not _cleared.has(id):
			if _tower.get_gameplay_enemy_count(current, _spawn_key(id) + ":") == 0:
				_complete(id)
	var here := Vector2.ZERO
	for id in _by_room.get(current, []):
		var event: Dictionary = _events[id]
		var room := _rooms[event.room_key] as DungeonRoom3D
		var pos := room.to_local(_tower.player.global_position)
		here = Vector2(pos.x, pos.z)
		if _pending_rewards.has(id):
			_try_reward(id, delta)
		if _spawned.has(id) or _failed.has(id) or _bypassed.has(id) or not _requirements_met(event, _cleared):
			continue
		if _rings.has(id):
			var ring := _rings[id] as MeshInstance3D
			var center := Vector2(event.center[0], event.center[1])
			var sample := here
			if ring.visible and _last_room == current and not _last_point.is_equal_approx(here):
				sample = Geometry2D.get_closest_point_to_segment(center, _last_point, here)
			ring.visible = true
			if sample.distance_to(center) > float(event.radius) and not _retry.has(id):
				_focus_ring(id, ring, delta)
				continue
			_cancel_focus(id)
		if not _spawn(event, room):
			_retry[id] = int(_retry.get(id, 0)) + 1
			if _retry[id] >= 3:
				_failed[id] = true
				_cleared[id] = true
				if _rings.has(id):
					_rings[id].visible = false
				push_error("[Expedition02] Failed to place encounter %s" % id)
			continue
		_spawned[id] = true
		if _rings.has(id):
			_rings[id].visible = false
		if event.get("packs", []).is_empty():
			_complete(id)
		var group := str(event.get("seal_group", ""))
		if not group.is_empty() and not _sealed.has(group):
			_sealed[group] = current
			_tower.set_room_seal(current, true, "清除本区敌人和剩余红圈")
	_shadow.advance(delta, current, _tower.player.global_position, _rings, _focus_labels,
		_focus_progress, _bypassed, _spawned, _corridors.get(current) as DungeonRoom3D)
	_update_seals()
	_target_refresh -= delta
	if _target_refresh <= 0.0:
		_target_refresh = 0.4
		for room_id in _pursuit_rooms:
			for enemy in _tower.get_room_encounter_enemies(room_id):
				MonsterAIManager.set_gameplay_target(enemy, _tower.player, 1500)
	_last_room = current
	_last_point = here


## 仅保留当前走廊和一跳无门邻廊的追击。进侧房后交还常规房间流送。
func _update_pursuit_rooms(current: String) -> void:
	var active := {}
	if _corridors.has(current):
		active[current] = true
		var corridor := _corridors[current] as DungeonRoom3D
		for port in corridor.connection_ports:
			var peer := str(port.get("target_room_id", ""))
			if _corridors.has(peer) and corridor.get_door_node_towards(peer) == null:
				active[peer] = true
	for room_id in _pursuit_rooms:
		if not active.has(room_id):
			for enemy in _tower.get_room_encounter_enemies(room_id):
				_tower.set_enemy_gameplay_gate(enemy, null)
	for room_id in active:
		for enemy in _tower.get_room_encounter_enemies(room_id):
			var kind := SIMPLE.simple_kind_for_enemy_kind(enemy.enemy_kind)
			SIMPLE.attach_to_enemy(enemy, kind, 1.36 if kind == "zombie" else 1.5)
			_tower.set_enemy_gameplay_gate(enemy, true)
	_pursuit_rooms = active
	_target_refresh = 0.0


## 玩家也占据一个落点。通过正式散点解析先避开近身区、墙体和其它敌人。
func _safe_points(room: DungeonRoom3D, points: Array) -> Array:
	var requested: Array[Vector3] = []
	for point in points:
		requested.append(room.to_global(Vector3(point.x, 0.05, point.y)))
	var player_position: Vector3 = _tower.player.global_position
	player_position.y = room.global_position.y
	var occupied: Array[Vector3] = [player_position]
	for enemy in _tower.get_room_encounter_enemies(room.room_id):
		occupied.append(enemy.global_position)
	var safe := room.resolve_narrative_floor_positions(requested, occupied, room.get_dimensions().length())
	var result := []
	for point in safe:
		result.append(room.to_local(point))
	return result


func _spawn_key(id: String) -> String:
	return "exp02_f%02d_%s" % [_floor_number, id]


func _spawn(event: Dictionary, room: DungeonRoom3D) -> bool:
	var configs: Array[Dictionary] = []
	var points: Array = []
	var spawn_key := _spawn_key(event.id)
	var rank := maxi(1, int(_tower.visual_theme.difficulty_rank))
	for pack in event.get("packs", []):
		for point in pack.points:
			var config: Dictionary = _tower._monster_injector.generate_explicit_enemy(TYPES[pack.kind], rank, 1)
			if config.is_empty():
				return false
			config["persistent_id"] = "%s:%d" % [spawn_key, configs.size()]
			configs.append(config)
			points.append(Vector2(point[0], point[1]))
	if configs.is_empty():
		return true
	points = _safe_points(room, points)
	if points.size() != configs.size():
		return false
	if _tower.gameplay_spawn_batch(room.room_id, configs, points, spawn_key) != configs.size():
		return false
	for enemy in _tower.get_room_encounter_enemies(room.room_id):
		if enemy.get_persistent_id().begins_with(spawn_key + ":"):
			var kind := SIMPLE.simple_kind_for_enemy_kind(enemy.enemy_kind)
			SIMPLE.attach_to_enemy(enemy, kind, 1.36 if kind == "zombie" else 1.5)
			if kind == "nurse":
				_shadow.bind_nurse(event.id, room, enemy, _tower.player.global_position)
			if _corridors.has(room.room_id):
				_tower.set_enemy_gameplay_gate(enemy, true)
			MonsterAIManager.set_gameplay_target(enemy, _tower.player, 1500)
	return true


func _complete(id: String) -> void:
	_cleared[id] = true
	if not str(_events[id].get("reward_item_id", "")).is_empty():
		_pending_rewards[id] = 0.0
		_try_reward(id, 0.0)


func _try_reward(id: String, delta: float) -> void:
	_pending_rewards[id] -= delta
	if _pending_rewards[id] > 0.0:
		return
	var result: Dictionary = _tower.narrative_grant_item(_events[id].reward_item_id, 1)
	if result.get("success", false):
		_pending_rewards.erase(id)
	else:
		_pending_rewards[id] = 1.0


func _update_seals() -> void:
	for group in _sealed.keys():
		var pending := false
		for id in _groups[group]:
			if not _cleared.has(id):
				pending = true
				break
		if not pending:
			var room_id: String = _sealed[group]
			_sealed.erase(group)
			if not _sealed.values().has(room_id):
				_tower.gameplay_unseal_room(room_id)


## 通用清场链会在每批最后一只死亡时解封；仍有未触发圈时在同一事务内恢复。
func restore_pending_seal(room: DungeonRoom3D) -> void:
	if room != null and room.room_id in _sealed.values():
		_tower.set_room_seal(room.room_id, true, "清除本区敌人和剩余红圈")


func get_snapshot() -> Dictionary:
	var visible_rings: Array = []
	for id in _rings:
		if _rings[id].visible:
			visible_rings.append(id)
	return {
		"installed": _installed, "floor_number": _floor_number,
		"spawned": _spawned.keys(), "cleared": _cleared.keys(), "sealed": _sealed.keys(),
		"visible_rings": visible_rings, "failed": _failed.keys(),
		"bypassed": _bypassed.keys(), "focus_progress": _focus_progress.duplicate(), "feedback": _feedback.keys(),
		"pending_rewards": _pending_rewards.keys(), "pursuit_rooms": _pursuit_rooms.keys(),
	}
