class_name Expedition02Floor3Gameplay3D
extends Node3D
## 远征02 3F 门诊层玩法控制器。
## 唯一持有本层的事件标志与钩子状态；敌人、伤害、存活账、补给均走 Dungeon3D 正式入口。
## 输入只来自真实进房事件、玩家手电/位置/朝向和房门的正式交互结果。

const DATA_PATH := "res://data/level_plans/expedition_02/gameplay/floor_03_gameplay.json"
const SCHEMA := "shellstorm2.expedition02.floor3_gameplay"
const STREAM_GROUP := "exp02_f03_combat"
const MEDIC_AI_SCRIPT := preload("res://src/world3d/Expedition02MedicAI3D.gd")
const SIMPLE_MONSTER_SCRIPT := preload("res://src/world3d/Expedition02SimpleMonster3D.gd")
const SIMPLE_ZOMBIE_SCALE := 1.36
const SIMPLE_NURSE_SCALE := 1.5
const CRAWL_NURSE_SCALE := 1.3
const RUSH_WAIT_SEC := 2.0
const CRAWL_CYCLES_SEC := 2.3
const N1_VIEW_RADIUS_M := 8.0
const N1_HEIGHT_M := 3.5
const N1_DOOR_INSET_M := 1.8

var _tower
var _data: Dictionary = {}
var _installed := false
var _data_error := ""
var _rooms: Dictionary = {}
var _entered_keys: Dictionary = {}

var _first_wave_spawned := false
var _first_wave_count := 0
var _flashlight_triggered := false
var _rush_spawned := false
var _rush_reserves: Array[int] = []
var _rush_remaining := 0.0
var _rush_spawn_count := 0
var _red_spawned: Dictionary = {}
var _red_activated: Dictionary = {}
var _red_ids: Dictionary = {}
var _corridor_spawned: Dictionary = {}
const MAX_CORRIDOR_CHASERS := 6
const MIN_AMBUSH_DISTANCE := 5.0
var _pursuit_key := ""
var _nearby_corridors := {}
var _corridor_ids: Dictionary = {}
var _corridor_enter: Dictionary = {}
var _dead_end_spawned: Dictionary = {}
var _dead_end_ids: Dictionary = {}
var _crawl_started: Dictionary = {}
var _crawl_done: Dictionary = {}
var _crawl_nodes: Dictionary = {}
var _crawl_timers: Dictionary = {}
var _n1_armed := false
var _n1_done := false
var _n1_turn := 0.0
var _ambush_triggered := false
var _ambush_wave := 0
var _ambush_spawned_wave := 0
var _ambush_ids: Array[int] = []
var _ambush_wave_ids: Dictionary = {}
var _ambush_sealed := false
var _medic_node
var _medic_claimed := false
var _medic_granted_indices: Dictionary = {}
var _medic_report: Dictionary = {}

var _boss_state := "none"
var _boss_id := 0
var _boss_defeated := false
var _boss_max_hp := 0
var _minion_spawned := 0
var _minion_ids: Array[int] = []
var _chase_ids: Dictionary = {}
var _hook_elapsed := 0.0
var _hook_cooldown := 0.0
var _hooked_id := 0
var _hooked_side := Vector3.FORWARD
var _hooks_cast := 0
var _minions_eaten := 0
var _hook_events: Array[String] = []
var _hook_visual: MeshInstance3D
var _hook_mesh: CylinderMesh
var _trigger_visuals: Dictionary = {}
const TRIGGER_VISUAL_NAMES := ["red_north", "red_south", "corner_ambush"]


var _glimpse := preload("res://src/world3d/Expedition02PeripheralCrawl3D.gd").new()

func setup(tower: Node3D) -> void:
	if _installed:
		return
	_tower = tower
	_data = _load_data()
	if _data.is_empty():
		push_warning("[Expedition02Floor3] 3F 玩法数据不可用：%s" % _data_error)
		set_physics_process(false)
		return
	for room_value in tower._rooms:
		var room := room_value as DungeonRoom3D
		if room == null:
			continue
		var record: Dictionary = tower._find_record(room.room_id)
		var key := str(record.get("floor_plan_key", record.get("key", "")))
		if not key.is_empty():
			_rooms[key] = room
	add_child(_glimpse)
	_glimpse.configure(_rooms, 3)
	_installed = true
	if not tower.room_entered.is_connected(_on_room_entered):
		tower.room_entered.connect(_on_room_entered)
	# 保持玩法的非当前房可被看见且不被休眠回收；开放边与清房仍由 Dungeon3D 管理。
	for key in (["room_02", "corner_hall", "room_04"] + _corridor_keys() + _dead_end_keys()):
		var room := _room(key)
		if room != null:
			tower.register_gameplay_keepalive_room(room.room_id, STREAM_GROUP)
	for room_value in _rooms.values():
		if room_value is DungeonRoom3D and (room_value as DungeonRoom3D).visited:
			var key := _key_for_room(room_value as DungeonRoom3D)
			if not key.is_empty():
				_entered_keys[key] = true
	_hook_cooldown = _hook_interval()
	_ensure_trigger_visuals()


func _load_data() -> Dictionary:
	if not FileAccess.file_exists(DATA_PATH):
		_data_error = "missing_data"
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		_data_error = "invalid_json"
		return {}
	var value := parsed as Dictionary
	for field in ["first_wave", "flashlight_door", "red_groups", "medic", "corridor_packs", "dead_end_packs", "corner_ambush", "crawl_events", "miniboss"]:
		if not value.has(field):
			_data_error = "missing_field:%s" % field
			return {}
	if str(value.get("schema", "")) != SCHEMA or int(value.get("schema_version", 0)) != 2:
		_data_error = "schema_mismatch"
		return {}
	if str(value.get("level_id", "")) != "expedition_02" or int(value.get("floor_number", 0)) != 3:
		_data_error = "level_or_floor_mismatch"
		return {}
	return value


func _room(key: String) -> DungeonRoom3D:
	var room := _rooms.get(key) as DungeonRoom3D
	return room if is_instance_valid(room) else null


func _room_id(key: String) -> String:
	var room := _room(key)
	return room.room_id if room != null else ""


func _corridor_keys() -> Array:
	var out: Array = []
	for value in _data.get("corridor_packs", []) as Array:
		var k := str((value as Dictionary).get("room_key", ""))
		if not k.is_empty() and not out.has(k):
			out.append(k)
	return out


func _dead_end_keys() -> Array:
	var out: Array = []
	for value in _data.get("dead_end_packs", []) as Array:
		var k := str((value as Dictionary).get("room_key", ""))
		if not k.is_empty() and not out.has(k):
			out.append(k)
	return out


func _key_for_room(room: DungeonRoom3D) -> String:
	for key in _rooms.keys():
		if _rooms[key] == room:
			return str(key)
	return ""


func _current_key() -> String:
	if _tower == null or _tower.player == null:
		return ""
	var current := _room_id_for_runtime(_tower.get_current_room_id())
	return current


func _room_id_for_runtime(room_id: String) -> String:
	for key in _rooms.keys():
		var room := _rooms[key] as DungeonRoom3D
		if room != null and room.room_id == room_id:
			return str(key)
	return ""


func _on_room_entered(room: DungeonRoom3D) -> void:
	if room == null:
		return
	var key := _key_for_room(room)
	if not key.is_empty():
		_entered_keys[key] = true


func _difficulty_floor() -> int:
	return maxi(1, int(_tower.visual_theme.difficulty_rank)) if _tower != null and _tower.visual_theme != null else 1


func _local_points(origin: Array, axis: Array, spread: float, count: int) -> Array:
	var origin_xz := Vector2(float(origin[0]), float(origin[1]))
	var axis_xz := Vector2(float(axis[0]), float(axis[1]))
	axis_xz = axis_xz.normalized() if axis_xz.length_squared() > 0.0001 else Vector2.RIGHT
	var points: Array = []
	var row := float(count - 1) * 0.5
	for index in count:
		points.append(origin_xz + axis_xz * (float(index) - row) * spread)
	return points


func _normal_configs(kind: String, count: int, spawn_key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _tower == null or _tower._monster_injector == null:
		return out
	for index in count:
		var config: Dictionary = _tower._monster_injector.generate_explicit_enemy(kind, _difficulty_floor(), 1)
		if config.is_empty():
			return []
		config["persistent_id"] = "%s:%d" % [spawn_key, index]
		config["counts_for_room_clear"] = true
		out.append(config)
	return out


func _spawn_group(spawn_key: String, room_key: String, configs: Array[Dictionary], points: Array) -> Array[Enemy3D]:
	var actors: Array[Enemy3D] = []
	var room := _room(room_key)
	if room == null or configs.is_empty() or configs.size() != points.size():
		return actors
	var spawned: int = _tower.gameplay_spawn_batch(room.room_id, configs, points, spawn_key)
	if spawned != configs.size():
		return actors
	var prefix := spawn_key + ":"
	for enemy in _tower.get_room_encounter_enemies(room.room_id):
		if enemy.get_persistent_id().begins_with(prefix):
			actors.append(enemy)
	if actors.size() != configs.size():
		return []
	for enemy in actors:
		_attach_simple_monster(enemy)
	return actors


## 3F 关卡怪物简模：按 enemy_kind 叠加病人僵尸 / 怪物护士简模；不动玩法对象、碰撞与 AI。
func _attach_simple_monster(enemy: Enemy3D) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var simple_kind := SIMPLE_MONSTER_SCRIPT.simple_kind_for_enemy_kind(enemy.enemy_kind)
	if simple_kind.is_empty():
		return
	var model_scale := SIMPLE_ZOMBIE_SCALE if simple_kind == "zombie" else SIMPLE_NURSE_SCALE
	SIMPLE_MONSTER_SCRIPT.attach_to_enemy(enemy, simple_kind, model_scale)


func _hold_actor(enemy: Enemy3D) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	_tower.set_enemy_gameplay_gate(enemy, false)


func _wake_actor(enemy: Enemy3D, chase_player := true) -> void:
	if enemy == null or not is_instance_valid(enemy) or enemy.current_hp <= 0:
		return
	_tower.set_enemy_gameplay_gate(enemy, true)
	if chase_player and _tower.player != null:
		_chase_ids[enemy.get_instance_id()] = true
		_set_ai_gameplay_target(enemy)


func _set_ai_gameplay_target(enemy: Enemy3D) -> void:
	if _tower == null or _tower.player == null:
		return
	var ai := get_node_or_null("/root/MonsterAIManager")
	if ai != null:
		ai.call("set_gameplay_target", enemy, _tower.player, 1500)


func _physics_process(delta: float) -> void:
	if not _installed or _tower == null or not is_instance_valid(_tower):
		return
	_tick(delta)


## 验收可暂停节点物理后用固定步长驱动同一状态机，不复制规则。
func tick_for_test(delta: float) -> void:
	if _installed and _tower != null and is_instance_valid(_tower):
		_tick(delta)


func _tick(delta: float) -> void:
	_glimpse.advance(delta, _tower.get_current_room_id(), _tower.player)
	_tick_first_wave()
	_tick_rush_reserves(delta)
	_tick_flashlight()
	_tick_red_groups()
	_tick_medic()
	_tick_corridor_packs()
	_tick_dead_end_packs()
	_tick_corner_ambush()
	_tick_crawls(delta)
	_tick_boss(delta)
	_refresh_chase_targets()


func _tick_first_wave() -> void:
	if _first_wave_spawned or _current_key() != "room_01":
		return
	var wave: Dictionary = _data.get("first_wave", {}) as Dictionary
	var count := int(wave.get("count", 0))
	var key := "exp02_f03_room01_first_wave"
	var configs := _normal_configs(str(wave.get("kind", "melee_chaser")), count, key)
	var points := _local_points(wave.get("origin_local_m", [0.0, 4.0]) as Array,
		wave.get("axis_local_m", [1.0, 0.0]) as Array, float(wave.get("spread_m", 1.4)), count)
	var actors := _spawn_group(key, "room_01", configs, points)
	if actors.size() != count:
		return
	_first_wave_count = actors.size()
	_first_wave_spawned = true


func _tick_flashlight() -> void:
	if _rush_spawned:
		return
	var cfg: Dictionary = _data.get("flashlight_door", {}) as Dictionary
	var from_key := str(cfg.get("from_room_key", "room_01"))
	var to_key := str(cfg.get("to_room_key", "room_02"))
	var from_room := _room(from_key)
	var to_room := _room(to_key)
	if from_room == null or to_room == null:
		return
	if not _flashlight_triggered:
		if _current_key() != from_key or _tower.player == null:
			return
		var flashlight := _tower.player.get_node_or_null("PlayerFlashlight3D") as PlayerFlashlight3D
		if flashlight == null or not flashlight.is_light_enabled() or flashlight.is_depleted():
			return
		if float(flashlight.get_effective_charge_ratio()) <= 0.001:
			return
		var door := from_room.get_door_node_towards(to_room.room_id)
		if door == null:
			return
		var to_door: Vector3 = door.global_position - _tower.player.global_position
		to_door.y = 0.0
		var distance: float = to_door.length()
		if distance > float(cfg.get("trigger_distance_m", 7.5)) or distance <= 0.05:
			return
		var aim: Vector3 = _tower.player.aim_direction
		aim.y = 0.0
		if aim.length_squared() <= 0.0001:
			return
		if aim.normalized().dot(to_door.normalized()) < float(cfg.get("aim_dot_min", 0.68)):
			return
		# 普通 E 已被门自身禁用；这里走地图边开门事务，不直接改门板或开放边。
		if _tower.try_open_room_door(to_room.room_id):
			_flashlight_triggered = true
			_set_status("感应门开启 · 注意门后")
	if not _flashlight_triggered:
		return
	if not _tower.is_room_edge_open(from_room.room_id, to_room.room_id):
		return
	var rush: Dictionary = cfg.get("rush", {}) as Dictionary
	var count := int(rush.get("count", 0))
	var key := "exp02_f03_flashlight_rush"
	var configs := _normal_configs(str(rush.get("kind", "melee_chaser")), count, key)
	var points := _local_points(rush.get("origin_local_m", [8.0, -12.0]) as Array,
		rush.get("axis_local_m", [1.0, 0.0]) as Array, float(rush.get("spread_m", 1.2)), count)
	var actors := _spawn_group(key, to_key, configs, points)
	if actors.size() != count:
		return
	# 整批登记并显示，左右交错启动。快速推进或先头减员时，伏兵提前合流。
	for i in range(actors.size()):
		if i % 2 == 0:
			_wake_actor(actors[i])
		else:
			_hold_actor(actors[i])
			_rush_reserves.append(actors[i].get_instance_id())
	_rush_remaining = RUSH_WAIT_SEC
	_pose_rush_reserves(false)
	_rush_spawn_count = actors.size()
	_rush_spawned = true
	_set_status("候诊区有伏兵 · 留意还没动的病人")


func _tick_rush_reserves(delta: float) -> void:
	if _rush_reserves.is_empty():
		return
	_rush_remaining -= delta
	if _rush_remaining > 0.00001 and _current_key() != "room_02" and _alive_count("room_02", "exp02_f03_flashlight_rush:") > _rush_spawn_count - 2:
		_pose_rush_reserves(false)
		return
	_pose_rush_reserves(true)
	for id in _rush_reserves:
		if is_instance_id_valid(id):
			_wake_actor(instance_from_id(id) as Enemy3D)
	_rush_reserves.clear()


## 只转动简模，敌人本身的位置、朝向、伤害判定与唤醒时机仍由战斗系统负责。
func _pose_rush_reserves(release: bool) -> void:
	var elapsed := RUSH_WAIT_SEC - _rush_remaining
	for i in range(_rush_reserves.size()):
		var id := _rush_reserves[i]
		if not is_instance_id_valid(id):
			continue
		var enemy := instance_from_id(id) as Enemy3D
		var model := enemy.get_node_or_null(SIMPLE_MONSTER_SCRIPT.ZOMBIE_NODE_NAME) as Node3D
		if model == null:
			continue
		var head := _head_pivot(model)
		if head == null:
			continue
		if release or enemy.current_hp <= 0 or _tower.player == null:
			head.rotation = Vector3.ZERO
			model.rotation = Vector3.ZERO
			continue
		var target := enemy.to_local(_tower.player.global_position)
		var start := 0.38 + 0.33 * i
		var lift := smoothstep(start, start + 0.28, elapsed)
		model.rotation.y = atan2(-target.x, -target.z)
		head.rotation.x = deg_to_rad(lerpf(-52.0, 4.0, lift))


## 简模各网格原本平铺在根节点上。以颈部为转轴，让眼睛、头发和帽子随头一起动。
func _head_pivot(model: Node3D) -> Node3D:
	var pivot := model.get_node_or_null("HeadPivot") as Node3D
	if pivot != null:
		return pivot
	var neck := model.get_node_or_null("Neck") as Node3D
	if neck == null:
		return null
	pivot = Node3D.new()
	pivot.name = "HeadPivot"
	pivot.position = neck.position
	model.add_child(pivot)
	for piece in ["Head", "Hair", "HairBack", "EyeL", "EyeR", "Mouth", "NurseCap", "CapCrossV", "CapCrossH"]:
		var part := model.get_node_or_null(piece) as Node3D
		if part != null:
			part.reparent(pivot, true)
	return pivot


func _tick_red_groups() -> void:
	if _current_key() != "room_02" or _tower.player == null:
		return
	var room := _room("room_02")
	if room == null:
		return
	for value in _data.get("red_groups", []) as Array:
		var group := value as Dictionary
		var id := str(group.get("id", ""))
		if id.is_empty() or _room(str(group.get("room_key", ""))) != room:
			continue
		var ids: Array = _red_ids.get(id, []) as Array
		if not bool(_red_spawned.get(id, false)):
			var count := int(group.get("count", 0))
			var spawn_key := "exp02_f03_red_%s" % id
			var configs := _normal_configs(str(group.get("kind", "melee_chaser")), count, spawn_key)
			var points := _local_points(group.get("center_local_m", [0.0, 0.0]) as Array,
				group.get("axis_local_m", [1.0, 0.0]) as Array, float(group.get("spread_m", 1.25)), count)
			var actors := _spawn_group(spawn_key, "room_02", configs, points)
			if actors.size() != count:
				continue
			for enemy in actors:
				_hold_actor(enemy)
				ids.append(enemy.get_instance_id())
			_red_ids[id] = ids
			_red_spawned[id] = true
		if bool(_red_activated.get(id, false)):
			continue
		var center_data: Array = group.get("center_local_m", [0.0, 0.0]) as Array
		var center := room.to_global(Vector3(float(center_data[0]), 0.0, float(center_data[1])))
		var player_pos: Vector3 = _tower.player.global_position
		center.y = player_pos.y
		if player_pos.distance_to(center) > float(group.get("radius_m", 5.0)):
			continue
		for id_value in ids:
			_wake_actor(instance_from_id(int(id_value)) as Enemy3D, true)
		_red_activated[id] = true
		var red_ring := _trigger_visuals.get("red_%s" % id) as Node3D
		if red_ring != null and is_instance_valid(red_ring):
			red_ring.visible = false
		_hook_events.append("red_%s" % id)
		_set_status("红圈怪群靠近触发 · %s 侧候诊区" % ("北" if id == "north" else "南"))


## 只在没门的相邻廊间保留追击。当前段优先，其次是刚离开的段。
## 保留原来的敌人和血量，折返不会再刷一批。
func _update_corridor_chase(current: String) -> int:
	if current != _pursuit_key:
		var previous := _pursuit_key
		_pursuit_key = current
		_nearby_corridors.clear()
		var keys := _corridor_keys()
		if current in keys:
			_nearby_corridors[current] = true
			var peers := {}
			for port in _room(current).connection_ports:
				if port.get("open_passage", false):
					var key := _room_id_for_runtime(str(port.get("target_room_id", "")))
					if key in keys:
						peers[key] = true
			if peers.has(previous):
				_nearby_corridors[previous] = true
			_nearby_corridors.merge(peers)
		for key in _corridor_ids:
			if _nearby_corridors.has(key):
				continue
			for id in _corridor_ids[key]:
				var enemy := instance_from_id(id) as Enemy3D
				if is_instance_valid(enemy) and _chase_ids.erase(id):
					_tower.set_enemy_gameplay_gate(enemy, null)
	var active := 0
	for key in _nearby_corridors:
		for id in _corridor_ids.get(key, []):
			var enemy := instance_from_id(id) as Enemy3D
			if not is_instance_valid(enemy) or enemy.current_hp <= 0 or enemy.is_queued_for_deletion():
				continue
			if active < MAX_CORRIDOR_CHASERS:
				if not _chase_ids.has(id):
					_wake_actor(enemy)
				active += 1
			elif _chase_ids.erase(id):
				_hold_actor(enemy)
	return active


## 从侧门贴近配置点入廊时，把整批沿长轴挪向较远的一端，保留阵形和反应空间。
func _reserve_approach(room: DungeonRoom3D, points: Array) -> Array:
	var local := room.to_local(_tower.player.global_position)
	var player_xz := Vector2(local.x, local.z)
	var axis := Vector2.RIGHT if room.get_dimensions().x > room.get_dimensions().y else Vector2.DOWN
	if axis.dot(player_xz) > 0:
		axis = -axis
	var offset := 0.0
	for point in points:
		if point.distance_to(player_xz) < MIN_AMBUSH_DISTANCE:
			for member in points:
				offset = maxf(offset, MIN_AMBUSH_DISTANCE - axis.dot(member - player_xz))
			break
	if offset > 0.0:
		for i in points.size():
			points[i] += axis * offset
	return points


func _tick_corridor_packs() -> void:
	if _tower.player == null:
		return
	var current := _current_key()
	var active := _update_corridor_chase(current)
	if current.is_empty() or _corridor_spawned.has(current):
		return
	# 进段即生成一次；同段全部清完不刷新（幂等 spawn_key）。
	for value in _data.get("corridor_packs", []) as Array:
		var pack := value as Dictionary
		var room_key := str(pack.get("room_key", ""))
		if room_key != current or bool(_corridor_spawned.get(room_key, false)):
			continue
		var room := _room(room_key)
		if room == null:
			continue
		var count := int(pack.get("count", 0))
		if active + count > MAX_CORRIDOR_CHASERS:
			return
		var spawn_key := "exp02_f03_corridor_%s" % room_key
		var configs := _normal_configs(str(pack.get("kind", "melee_chaser")), count, spawn_key)
		var points := _local_points(pack.get("origin_local_m", [0.0, 0.0]) as Array,
			pack.get("axis_local_m", [1.0, 0.0]) as Array, float(pack.get("spread_m", 1.6)), count)
		points = _reserve_approach(room, points)
		var actors := _spawn_group(spawn_key, room_key, configs, points)
		if actors.size() != count:
			continue
		var ids: Array = []
		for enemy in actors:
			_wake_actor(enemy, true)
			ids.append(enemy.get_instance_id())
		_corridor_ids[room_key] = ids
		_corridor_spawned[room_key] = true
		_corridor_enter[room_key] = true
		_hook_events.append("corridor_pack_%s" % room_key)


func _tick_dead_end_packs() -> void:
	if _tower.player == null:
		return
	var current := _current_key()
	if current.is_empty():
		return
	for value in _data.get("dead_end_packs", []) as Array:
		var pack := value as Dictionary
		var room_key := str(pack.get("room_key", ""))
		if room_key != current or bool(_dead_end_spawned.get(room_key, false)):
			continue
		var room := _room(room_key)
		if room == null:
			continue
		var count := int(pack.get("count", 0))
		var spawn_key := "exp02_f03_deadend_%s" % room_key
		var configs := _normal_configs(str(pack.get("kind", "melee_chaser")), count, spawn_key)
		var points := _local_points(pack.get("origin_local_m", [-2.0, 0.0]) as Array,
			pack.get("axis_local_m", [1.0, 0.0]) as Array, float(pack.get("spread_m", 1.8)), count)
		var actors := _spawn_group(spawn_key, room_key, configs, points)
		if actors.size() != count:
			continue
		var ids: Array = []
		for enemy in actors:
			_wake_actor(enemy, true)
			ids.append(enemy.get_instance_id())
		_dead_end_ids[room_key] = ids
		_dead_end_spawned[room_key] = true
		_hook_events.append("dead_end_pack_%s" % room_key)


func _tick_corner_ambush() -> void:
	if _tower.player == null:
		return
	var cfg: Dictionary = _data.get("corner_ambush", {}) as Dictionary
	if cfg.is_empty():
		return
	var room := _room(str(cfg.get("room_key", "corner_hall")))
	if room == null:
		return
	if not _ambush_triggered:
		if _current_key() != _key_for_room(room):
			return
		var trigger := cfg.get("trigger_local_m", [0.0, 0.0]) as Array
		var center := room.to_global(Vector3(float(trigger[0]), 0.0, float(trigger[1])))
		var player_pos: Vector3 = _tower.player.global_position
		center.y = player_pos.y
		if player_pos.distance_to(center) > float(cfg.get("trigger_radius_m", 2.5)):
			return
		_ambush_triggered = true
		_ambush_wave = 1
		_ambush_spawned_wave = 0
		var corner_ring := _trigger_visuals.get("corner_ambush") as Node3D
		if corner_ring != null and is_instance_valid(corner_ring):
			corner_ring.visible = false
		if bool(cfg.get("seal_on_trigger", true)):
			_tower.set_room_seal(room.room_id, true, "转诊厅拐角遭遇")
			_ambush_sealed = true
		_hook_events.append("corner_ambush_triggered")
		_set_status("转诊厅 · 门被封死了，有什么东西在头顶爬")
		_spawn_ambush_wave(room, 1)
		# 刚生成的第 1 波尚未经过击杀检查，下一次 tick 再进入清波判定。
		return
	# 清完当前波才出下一波
	if _ambush_wave >= 1 and _ambush_wave <= (cfg.get("waves", []) as Array).size():
		var wave_ids: Array = _ambush_wave_ids.get(_ambush_wave, []) as Array
		var alive := 0
		for id_value in wave_ids:
			var enemy := instance_from_id(int(id_value)) as Enemy3D
			if is_instance_valid(enemy) and enemy.current_hp > 0:
				alive += 1
		if alive == 0:
			# 本波清完：进入下一波；最后一波清完解封。
			if _ambush_wave < (cfg.get("waves", []) as Array).size():
				_ambush_wave += 1
				_hook_events.append("corner_wave_%d_cleared" % (_ambush_wave - 1))
				_spawn_ambush_wave(room, _ambush_wave)
			else:
				_tower.gameplay_unseal_room(room.room_id)
				_ambush_sealed = false
				_hook_events.append("corner_ambush_cleared")
				_set_status("转诊厅 · 封锁解除，西门可以开了")


func _spawn_ambush_wave(room: DungeonRoom3D, wave_number: int) -> bool:
	var cfg: Dictionary = _data.get("corner_ambush", {}) as Dictionary
	var waves: Array = cfg.get("waves", []) as Array
	if wave_number < 1 or wave_number > waves.size():
		return false
	var wave := waves[wave_number - 1] as Dictionary
	var wave_id := str(wave.get("id", "w%d" % wave_number))
	var spawns: Array = wave.get("spawns", []) as Array
	# 整波先预校验：每项生成配置与散点，任一项不足则整波不生成（下次 tick 重试）。
	var plans: Array = []
	for spawn_index in spawns.size():
		var spawn := spawns[spawn_index] as Dictionary
		var count := int(spawn.get("count", 0))
		if count <= 0:
			continue
		var kind := str(spawn.get("kind", cfg.get("zombie_kind", "melee_chaser")))
		var points := _local_points(spawn.get("origin_local_m", [0.0, 0.0]) as Array,
			spawn.get("axis_local_m", [1.0, 0.0]) as Array, float(spawn.get("spread_m", 1.5)), count)
		# 同一波里每组怪必须有各自的 spawn_key：批量入口按 spawn_key 幂等，重复键会让第二组被当成“已生成”。
		plans.append({"count": count, "kind": kind, "points": points, "spawn_key": "exp02_f03_corner_%s_%d" % [wave_id, spawn_index]})
	var all_ids: Array = []
	for plan in plans:
		var spawn_key := str(plan["spawn_key"])
		var configs := _normal_configs(str(plan["kind"]), int(plan["count"]), spawn_key)
		if configs.size() != int(plan["count"]):
			return false
		var actors := _spawn_group(spawn_key, "corner_hall", configs, plan["points"] as Array)
		if actors.size() != int(plan["count"]):
			return false
		for enemy in actors:
			_wake_actor(enemy, true)
			all_ids.append(enemy.get_instance_id())
	_ambush_wave_ids[wave_number] = all_ids
	_ambush_ids.append_array(all_ids)
	_ambush_spawned_wave = wave_number
	# 上一波清空时 Dungeon3D 可能按「房间已清」顺手解封；新一波出现后必须重新封门直到两波全清。
	if wave_number > 1 and bool(cfg.get("seal_on_trigger", true)):
		_tower.set_room_seal(room.room_id, true, "转诊厅拐角遭遇")
		_ambush_sealed = true
	_hook_events.append("corner_wave_%d_spawned" % wave_number)
	_set_status("转诊厅 · 第 %d 波：病人僵尸和天花板上的怪物护士" % wave_number)
	return true


func _tick_crawls(delta: float) -> void:
	if _tower.player == null:
		return
	var current := _current_key()
	var events: Array = _data.get("crawl_events", []) as Array
	for value in events:
		var cfg := value as Dictionary
		var event_id := str(cfg.get("id", ""))
		if event_id.is_empty() or bool(_crawl_done.get(event_id, false)):
			continue
		var trigger := str(cfg.get("trigger", "corridor_enter"))
		if not bool(_crawl_started.get(event_id, false)):
			if trigger == "first_wave_cleared":
				# 已经越过门则不在身后补播。提前开门但仍在门前时允许照常播放。
				if _entered_keys.has(str(cfg.get("to_room_key", ""))):
					_end_crawl(event_id)
					_n1_done = true
					continue
				if not _first_wave_spawned:
					continue
				if not _n1_armed:
					var first_alive := _alive_count("room_01", "exp02_f03_room01_first_wave:")
					if first_alive > 0:
						continue
					_n1_armed = true
					if not _flashlight_triggered and current == "room_01":
						_set_status("靠近北门，用手电照向感应门")
					_crawl_timers[event_id] = float(cfg.get("delay_sec", 2.2))
					_hook_events.append("n1_armed")
				_crawl_timers[event_id] = float(_crawl_timers.get(event_id, 0.0)) - delta
				if float(_crawl_timers[event_id]) > 0.00001 or current != str(cfg.get("from_room_key", "")):
					continue
				var gate := _crawl_endpoint(event_id, "from")
				var offset: Vector3 = _tower.player.global_position - gate
				if Vector2(offset.x, offset.z).length_squared() > N1_VIEW_RADIUS_M * N1_VIEW_RADIUS_M:
					continue
			else:
				if current != str(cfg.get("room_key", "")):
					_crawl_timers.erase(event_id)
					continue
				var delay := float(_crawl_timers.get(event_id, cfg.get("delay_sec", 0.0))) - delta
				_crawl_timers[event_id] = delay
				if delay > 0.00001:
					continue
			_start_crawl(event_id, cfg)
			continue
		# 行进中：推进计时，时长到后隐没（不可击杀、不计存活账）。
		if bool(_crawl_started.get(event_id, false)) and not bool(_crawl_done.get(event_id, false)):
			_crawl_timers[event_id] = float(_crawl_timers.get(event_id, 0.0)) + delta
			var duration := maxf(0.2, float(cfg.get("duration_sec", 2.5)))
			_update_crawl_visual(event_id, minf(1.0, float(_crawl_timers[event_id]) / duration), duration)
			if float(_crawl_timers[event_id]) >= duration:
				_end_crawl(event_id)
				if trigger == "first_wave_cleared":
					_n1_done = true


func is_door_crawl_visible() -> bool:
	return _crawl_started.has("n1") and not _crawl_done.has("n1")


func _start_crawl(event_id: String, cfg: Dictionary) -> void:
	_crawl_started[event_id] = true
	_crawl_timers[event_id] = 0.0
	_hook_events.append("crawl_%s" % event_id)
	var node := _ensure_crawl_node(event_id)
	_crawl_nodes[event_id] = node
	_update_crawl_visual(event_id, 0.0, float(cfg.get("duration_sec", 2.5)))


func _crawl_endpoint(event_id: String, from_to: String) -> Vector3:
	var cfg: Dictionary = {}
	for value in (_data.get("crawl_events", []) as Array):
		if str((value as Dictionary).get("id", "")) == event_id:
			cfg = value as Dictionary
			break
	var room := _room(str(cfg.get(from_to + "_room_key", cfg.get("room_key", ""))))
	var local: Array = cfg.get(from_to + "_local_m", [0.0, 0.0]) as Array
	if room != null:
		var pos := room.to_global(Vector3(float(local[0]), 0.0, float(local[1])))
		return pos + Vector3.UP * (N1_HEIGHT_M if event_id == "n1" else 6.5)
	return Vector3.ZERO


func _update_crawl_visual(event_id: String, t: float, duration: float) -> void:
	var node: Node3D = _crawl_nodes.get(event_id) as Node3D
	if node == null or not is_instance_valid(node):
		return
	var from := _crawl_endpoint(event_id, "from")
	var to := _crawl_endpoint(event_id, "to")
	# N1 在门上方停 0.6 秒，再加速离开。始终占用原来的 3 秒，不阻塞任何操作。
	var progress := t
	var gaze := 0.0
	if event_id == "n1":
		# 数据给出门心和通向候诊区的方向。在来路这一侧横过门楣，
		# 正常斜俯视下眼睛留在画面内，关门时也不会隔墙回望。
		var heading := (to - from).normalized()
		var lateral := heading.cross(Vector3.UP)
		var pause := from - heading * N1_DOOR_INSET_M
		from = pause - lateral * 3.5
		to = pause + lateral * 6.5
		var approach := clampf(t / 0.40, 0.0, 1.0)
		var depart := clampf((t - 0.60) / 0.40, 0.0, 1.0)
		progress = 0.35 * (approach + approach * approach * (1.0 - approach)) + 0.65 * depart * depart
		gaze = smoothstep(0.30, 0.44, t) * (1.0 - smoothstep(0.56, 0.70, t))
	if from.is_equal_approx(Vector3.ZERO) and to.is_equal_approx(Vector3.ZERO):
		node.visible = false
		return
	node.visible = true
	node.global_position = from.lerp(to, progress)
	var dir := to - from
	if dir.length() > 0.05:
		node.global_rotation = Vector3(0.0, atan2(-dir.x, -dir.z), 0.0)
	var nurse := node.get_node_or_null(SIMPLE_MONSTER_SCRIPT.NURSE_NODE_NAME) as Node3D
	if nurse == null:
		return
	var phase := TAU * CRAWL_CYCLES_SEC * duration * lerpf(progress, t, 0.10)
	SIMPLE_MONSTER_SCRIPT.pose_crawl(nurse, phase, lerpf(1.0, 0.18, gaze))
	if event_id == "n1":
		_pose_n1_gaze(node, nurse, gaze)


func _pose_n1_gaze(path_node: Node3D, nurse: Node3D, gaze: float) -> void:
	var head := _head_pivot(nurse)
	if head == null:
		return
	if gaze <= 0.0 or _tower.player == null:
		head.rotation = Vector3.ZERO
		_n1_turn = 0.0
		return
	# 转身承担主要角度，余下部分由头颈完成。倒挂模型的局部 X、Y 轴与世界相反。
	var target := path_node.to_local(_tower.player.global_position + Vector3.UP * 1.1)
	var planar := Vector2(target.x, target.z).length()
	if planar > 0.05:
		_n1_turn = lerp_angle(_n1_turn, atan2(-target.x, -target.z), 1.0)
	var head_yaw := clampf(_n1_turn * 0.32, -1.05, 1.05)
	path_node.rotation.y += (_n1_turn - head_yaw) * gaze
	var pitch := atan2(maxf(0.0, -target.y - head.position.y * CRAWL_NURSE_SCALE), planar)
	head.rotation = Vector3(minf(pitch, 1.12), -head_yaw, 0.0) * gaze


func _end_crawl(event_id: String) -> void:
	_crawl_done[event_id] = true
	var node: Node3D = _crawl_nodes.get(event_id) as Node3D
	if node != null and is_instance_valid(node):
		node.visible = false


func _ensure_crawl_node(event_id: String) -> Node3D:
	var root := get_node_or_null("CrawlVisuals") as Node3D
	if root == null:
		root = Node3D.new()
		root.name = "CrawlVisuals"
		add_child(root)
	var node := root.get_node_or_null("Crawl_%s" % event_id) as Node3D
	if node == null:
		node = Node3D.new()
		node.name = "Crawl_%s" % event_id
		root.add_child(node)
	if node.get_child_count() == 0:
		# 怪物护士简模（天花板倒挂姿态），挂在路径节点下，随路线移动与转向。
		var nurse: Node3D = SIMPLE_MONSTER_SCRIPT.build_monster_nurse(true)
		nurse.scale = Vector3.ONE * CRAWL_NURSE_SCALE
		node.add_child(nurse)
	return node


## 关卡触发位置的场景可视：红圈怪群地面红环（半径 5 m）与转诊厅踩点触发环（半径 2.5 m）。
## 仅提示触发范围，不参与判定；触发后隐藏。
func _ensure_trigger_visuals() -> void:
	if not _trigger_visuals.is_empty():
		return
	var root := Node3D.new()
	root.name = "TriggerVisuals"
	add_child(root)
	for value in _data.get("red_groups", []) as Array:
		var group := value as Dictionary
		var room := _room(str(group.get("room_key", "")))
		if room == null:
			continue
		var id := str(group.get("id", ""))
		var center_data: Array = group.get("center_local_m", [0.0, 0.0]) as Array
		var ring := _make_trigger_ring(float(group.get("radius_m", 5.0)), Color(0.92, 0.14, 0.12, 0.88))
		ring.name = "RedCircle_%s" % id
		root.add_child(ring)
		ring.top_level = true
		ring.global_position = room.to_global(Vector3(float(center_data[0]), 0.04, float(center_data[1])))
		_trigger_visuals["red_%s" % id] = ring
	var ambush: Dictionary = _data.get("corner_ambush", {}) as Dictionary
	if not ambush.is_empty():
		var room := _room(str(ambush.get("room_key", "corner_hall")))
		if room != null:
			var trigger: Array = ambush.get("trigger_local_m", [0.0, 0.0]) as Array
			var ring := _make_trigger_ring(float(ambush.get("trigger_radius_m", 2.5)), Color(0.96, 0.45, 0.10, 0.9))
			ring.name = "CornerAmbushTrigger"
			root.add_child(ring)
			ring.top_level = true
			ring.global_position = room.to_global(Vector3(float(trigger[0]), 0.04, float(trigger[1])))
			_trigger_visuals["corner_ambush"] = ring


func _make_trigger_ring(radius: float, color: Color) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.2, radius - 0.14)
	mesh.outer_radius = radius
	mesh.rings = 48
	mesh.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.material_override = mat
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh_instance


func _tick_medic() -> void:
	if _current_key() != "branch_a":
		return
	var room := _room("branch_a")
	if room == null:
		return
	if is_instance_valid(_medic_node) and _medic_node.is_inside_tree():
		return
	var detail := room.get_node_or_null("RuntimeDetail") as Node3D
	if detail == null:
		return
	var cfg: Dictionary = _data.get("medic", {}) as Dictionary
	var position_data: Array = cfg.get("position_local_m", [-4.0, -3.0]) as Array
	var medic = MEDIC_AI_SCRIPT.new()
	medic.name = "Expedition02MedicAI"
	medic.npc_id = str(cfg.get("id", "exp02_f03_medic"))
	medic.display_name = str(cfg.get("name", "药房值班员"))
	medic.role = str(cfg.get("role", "医药 AI"))
	medic.interaction_text = str(cfg.get("text", "药在这里，拿上就走。"))
	var accent: Array = cfg.get("accent", [0.58, 0.86, 0.78]) as Array
	if accent.size() >= 3:
		medic.accent_color = Color(float(accent[0]), float(accent[1]), float(accent[2]), 1.0)
	medic.set_supply_handler(_grant_medic_supplies)
	detail.add_child(medic)
	medic.global_position = room.to_global(Vector3(float(position_data[0]), 0.05, float(position_data[1])))
	if _medic_claimed:
		medic.set_supply_state(true, _medic_report)
	_medic_node = medic


func _grant_medic_supplies(_npc) -> Dictionary:
	if _medic_claimed:
		return {"success": true, "already_claimed": true, "granted_count": 0, "deferred_count": 0, "errors": []}
	var supplies: Array = (_data.get("medic", {}) as Dictionary).get("supplies", []) as Array
	var report := {"success": true, "granted_count": 0, "deferred_count": 0, "errors": []}
	for index in supplies.size():
		if bool(_medic_granted_indices.get(index, false)):
			continue
		var entry := supplies[index] as Dictionary
		var result: Dictionary = _tower.narrative_grant_item(str(entry.get("item_id", "")), int(entry.get("count", 0)))
		if not bool(result.get("success", false)):
			report["success"] = false
			report["errors"] = result.get("errors", [])
			# 已成功的前项记入控制器账，重试只补余下项，不重复发放。
			_medic_report = report.duplicate(true)
			return report
		_medic_granted_indices[index] = true
		report["granted_count"] = int(report.get("granted_count", 0)) + int(result.get("granted_count", 0))
		report["deferred_count"] = int(report.get("deferred_count", 0)) + int(result.get("deferred_count", 0))
	if bool(report.get("success", false)):
		_medic_claimed = true
		report["success"] = true
		report["already_claimed"] = false
		_hook_events.append("medic_supplies_claimed")
		_set_status("药房值班员交出了一次性补给")
	_medic_report = report.duplicate(true)
	return report


func _tick_boss(delta: float) -> void:
	if _boss_defeated or _boss_state == "none":
		if _boss_state == "none" and _current_key() == "room_04" and _tower.player != null:
			_spawn_boss_encounter()
		return
	var boss := instance_from_id(_boss_id) as Enemy3D
	if not is_instance_valid(boss) or boss.current_hp <= 0 or boss.is_queued_for_deletion():
		if _boss_state == "active":
			_finish_boss_defeat()
		return
	if _boss_state == "sealed_pending":
		# 进门事件返回后再封，避免和平房同步清房把封门顺手解掉。
		_tower.set_room_seal(boss.room_id, true, "抢救室小Boss")
		_boss_state = "active"
	_tick_hook(delta, boss)


func _spawn_boss_encounter() -> void:
	var room := _room("room_04")
	var cfg: Dictionary = _data.get("miniboss", {}) as Dictionary
	if room == null or cfg.is_empty() or _tower._monster_injector == null:
		return
	var content_id := str(cfg.get("boss_content_id", ""))
	room.set_meta("boss_content_id", content_id)
	var boss_config: Dictionary = _tower._make_box_enemy("boss", _difficulty_floor(), 1, room)
	if boss_config.is_empty():
		return
	var boss_key := "exp02_f03_room04_boss"
	boss_config["persistent_id"] = "%s:0" % boss_key
	boss_config["name"] = str(cfg.get("display_name", "抢救室吞噬者"))
	boss_config["counts_for_room_clear"] = true
	# 临时小 Boss 复用普通 Boss 的追逐/受击/近战与技能行动；它不是静态剧情道具。
	# 只做钩回+吞噬，不额外召唤，因此关闭技能袋召唤与三阶段固定增援。
	boss_config["boss_phase_skill_bags"] = {}
	# 这个小 Boss 只钩回并吞噬场上原有小怪，不额外召唤；关掉通用 Boss 三阶段增援。
	boss_config["suppress_boss_phase3_summon"] = true
	boss_config["suppress_boss_skill_summon"] = true
	boss_config["override_max_hp"] = int(cfg.get("max_hp", 520))
	boss_config["override_damage"] = int(cfg.get("damage", 18))
	boss_config["override_speed"] = float(cfg.get("speed", 2.2))
	boss_config["boss_scale"] = float(cfg.get("boss_scale", 0.92))
	var minions_cfg: Dictionary = cfg.get("minions", {}) as Dictionary
	var count := int(minions_cfg.get("count", 0))
	var minion_configs := _normal_configs(str(minions_cfg.get("kind", "melee_chaser")), count, boss_key)
	if minion_configs.size() != count:
		return
	var configs: Array[Dictionary] = [boss_config]
	var boss_pos: Array = cfg.get("position_local_m", [0.0, -8.0]) as Array
	var points: Array = [Vector2(float(boss_pos[0]), float(boss_pos[1]))]
	var minion_points := _local_points(minions_cfg.get("origin_local_m", [3.0, -3.0]) as Array,
		minions_cfg.get("axis_local_m", [0.0, 1.0]) as Array, float(minions_cfg.get("spread_m", 1.35)), count)
	for index in count:
		# 小怪从 1 开始编号，避免与 Boss 的 persistent id 冲突。
		minion_configs[index]["persistent_id"] = "%s:%d" % [boss_key, index + 1]
		configs.append(minion_configs[index])
		points.append(minion_points[index])
	var actors := _spawn_group(boss_key, "room_04", configs, points)
	if actors.size() != configs.size():
		return
	var boss: Enemy3D = null
	for enemy in actors:
		if enemy.enemy_kind == "boss":
			boss = enemy
			break
	if boss == null:
		return
	_boss_id = boss.get_instance_id()
	_boss_max_hp = boss.max_hp
	_minion_spawned = 0
	for enemy in actors:
		if enemy == boss:
			_wake_actor(enemy, true)
			enemy.killed.connect(_on_boss_killed)
			continue
		_wake_actor(enemy, true)
		_minion_ids.append(enemy.get_instance_id())
		_minion_spawned += 1
	_boss_state = "sealed_pending"
	_hook_elapsed = 0.0
	_hook_cooldown = _hook_interval()
	_hook_events.append("boss_spawned")
	_set_status("抢救室 · 小Boss「%s」苏醒了，先活下来" % str(cfg.get("display_name", "抢救室吞噬者")))


func _on_boss_killed(enemy: Enemy3D, _loot: Dictionary) -> void:
	if enemy != null and enemy.get_instance_id() == _boss_id:
		_finish_boss_defeat()


func _finish_boss_defeat() -> void:
	if _boss_defeated:
		return
	_boss_defeated = true
	_boss_state = "defeated"
	_release_hook()
	_tower.gameplay_unseal_room(_room_id("room_04"))
	_hook_events.append("boss_defeated")
	_set_status("抢救室小Boss已击倒 · 封锁解除")


func _hook_interval() -> float:
	return maxf(0.5, float(((_data.get("miniboss", {}) as Dictionary).get("hook", {}) as Dictionary).get("interval_sec", 3.2)))


func _tick_hook(delta: float, boss: Enemy3D) -> void:
	var hook_cfg: Dictionary = (_data.get("miniboss", {}) as Dictionary).get("hook", {}) as Dictionary
	if _hooked_id != 0:
		var pulled := instance_from_id(_hooked_id) as Enemy3D
		if not is_instance_valid(pulled) or pulled.current_hp <= 0 or pulled.is_queued_for_deletion():
			_clear_hook_visual()
			_hooked_id = 0
			return
		var target := boss.global_position + _hooked_side * 1.1
		target.y = pulled.global_position.y
		var speed := maxf(0.1, float(hook_cfg.get("pull_speed_mps", 9.0)))
		pulled.global_position = pulled.global_position.move_toward(target, speed * delta)
		var eaten_distance := maxf(0.2, float(hook_cfg.get("eat_distance_m", 1.7)))
		if pulled.global_position.distance_to(target) <= eaten_distance:
			var direction := boss.global_position - pulled.global_position
			direction.y = 0.0
			pulled.take_damage(int(pulled.current_hp), false, direction.normalized(), 0.0, true, true)
			if not is_instance_valid(pulled) or pulled.current_hp <= 0:
				_chase_ids.erase(pulled.get_instance_id() if is_instance_valid(pulled) else _hooked_id)
				_minions_eaten += 1
				_hook_events.append("minion_eaten")
				_clear_hook_visual()
				_hooked_id = 0
				_set_status("小Boss用钩子拖回并吃掉了一只小怪")
		else:
			_update_hook_visual(boss.global_position + Vector3.UP * 1.2, pulled.global_position + Vector3.UP * 0.8)
		return
	_hook_cooldown -= delta
	if _hook_cooldown > 0.0:
		return
	var range_m := maxf(1.0, float(hook_cfg.get("range_m", 16.0)))
	var best: Enemy3D = null
	var best_distance := INF
	for id_value in _minion_ids:
		var candidate := instance_from_id(int(id_value)) as Enemy3D
		if not is_instance_valid(candidate) or candidate.current_hp <= 0 or candidate.is_queued_for_deletion():
			continue
		var distance := candidate.global_position.distance_to(boss.global_position)
		if distance <= range_m and distance < best_distance:
			best = candidate
			best_distance = distance
	if best == null:
		_hook_cooldown = 0.25
		return
	_hooked_id = best.get_instance_id()
	var side := best.global_position - boss.global_position
	side.y = 0.0
	_hooked_side = side.normalized() if side.length_squared() > 0.0001 else Vector3.FORWARD
	_chase_ids.erase(_hooked_id)
	_tower.set_enemy_gameplay_gate(best, false)
	_hooks_cast += 1
	_hook_events.append("hook_cast")
	_hook_cooldown = _hook_interval()
	_update_hook_visual(boss.global_position + Vector3.UP * 1.2, best.global_position + Vector3.UP * 0.8)


func _release_hook() -> void:
	if _hooked_id != 0:
		var enemy := instance_from_id(_hooked_id) as Enemy3D
		if is_instance_valid(enemy) and enemy.current_hp > 0:
			_wake_actor(enemy, true)
	_clear_hook_visual()
	_hooked_id = 0


func _ensure_hook_visual() -> void:
	if _hook_visual != null and is_instance_valid(_hook_visual):
		return
	_hook_mesh = CylinderMesh.new()
	_hook_mesh.top_radius = 0.065
	_hook_mesh.bottom_radius = 0.065
	_hook_mesh.height = 1.0
	_hook_mesh.radial_segments = 8
	_hook_mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.32, 0.10, 0.08)
	material.metallic = 0.75
	material.roughness = 0.32
	material.emission_enabled = true
	material.emission = Color(0.90, 0.16, 0.10)
	material.emission_energy_multiplier = 1.3
	_hook_mesh.material = material
	_hook_visual = MeshInstance3D.new()
	_hook_visual.name = "Expedition02MiniBossHookVisual"
	_hook_visual.mesh = _hook_mesh
	_hook_visual.top_level = true
	_hook_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hook_visual)


func _update_hook_visual(from: Vector3, to: Vector3) -> void:
	_ensure_hook_visual()
	var delta := to - from
	var length := delta.length()
	if length <= 0.01:
		_hook_visual.visible = false
		return
	_hook_mesh.height = length
	_hook_visual.visible = true
	_hook_visual.global_transform = Transform3D(
		Basis(Quaternion(Vector3.UP, delta / length)),
		(from + to) * 0.5
	)


func _clear_hook_visual() -> void:
	if _hook_visual != null and is_instance_valid(_hook_visual):
		_hook_visual.visible = false


func _refresh_chase_targets() -> void:
	if _tower.player == null or not is_instance_valid(_tower.player):
		return
	for id_value in _chase_ids.keys():
		var enemy := instance_from_id(int(id_value)) as Enemy3D
		if not is_instance_valid(enemy) or enemy.current_hp <= 0 or enemy.is_queued_for_deletion():
			_chase_ids.erase(id_value)
			continue
		if enemy.get_meta("gameplay_awake", "") != "active":
			continue
		_set_ai_gameplay_target(enemy)


func _set_status(text: String) -> void:
	if _tower != null and is_instance_valid(_tower) and _tower.status_label != null:
		_tower.status_label.text = text


func _alive_count(room_key: String, prefix := "") -> int:
	return _tower.get_gameplay_enemy_count(_room_id(room_key), prefix) if _tower != null else 0


func get_boss_actor() -> Enemy3D:
	if _boss_id == 0:
		return null
	var enemy := instance_from_id(_boss_id) as Enemy3D
	return enemy if is_instance_valid(enemy) and enemy.current_hp > 0 else null


func _trigger_visuals_snapshot() -> Dictionary:
	var out := {}
	for key in TRIGGER_VISUAL_NAMES:
		var node := _trigger_visuals.get(key) as Node3D
		if node != null and is_instance_valid(node):
			out[key] = {"visible": node.visible, "position": [node.global_position.x, node.global_position.z]}
	return out


func get_snapshot() -> Dictionary:
	var reds := {}
	for value in _data.get("red_groups", []) as Array:
		var id := str((value as Dictionary).get("id", ""))
		if id.is_empty():
			continue
		var alive := 0
		for id_value in _red_ids.get(id, []) as Array:
			var enemy := instance_from_id(int(id_value)) as Enemy3D
			if is_instance_valid(enemy) and enemy.current_hp > 0 and enemy.get_meta("gameplay_awake", "") == "active":
				alive += 1
		reds[id] = {"spawned": bool(_red_spawned.get(id, false)),
			"activated": bool(_red_activated.get(id, false)), "active_alive": alive}
	var corridor_packs := {}
	for value in _data.get("corridor_packs", []) as Array:
		var key := str((value as Dictionary).get("room_key", ""))
		if key.is_empty():
			continue
		corridor_packs[key] = {"spawned": bool(_corridor_spawned.get(key, false)), "alive": _alive_count(key, "exp02_f03_corridor_%s:" % key)}
	var dead_end_packs := {}
	for value in _data.get("dead_end_packs", []) as Array:
		var key := str((value as Dictionary).get("room_key", ""))
		if key.is_empty():
			continue
		dead_end_packs[key] = {"spawned": bool(_dead_end_spawned.get(key, false)), "alive": _alive_count(key, "exp02_f03_deadend_%s:" % key)}
	var waves_snap: Array = []
	var alive_by_wave: Dictionary = {}
	for wave_number in _ambush_wave_ids.keys():
		var alive_n := 0
		for id_value in (_ambush_wave_ids[wave_number] as Array):
			var enemy := instance_from_id(int(id_value)) as Enemy3D
			if is_instance_valid(enemy) and enemy.current_hp > 0:
				alive_n += 1
		alive_by_wave[int(wave_number)] = alive_n
	var crawls := {}
	for value in _data.get("crawl_events", []) as Array:
		var cid := str((value as Dictionary).get("id", ""))
		if not cid.is_empty():
			crawls[cid] = {"started": bool(_crawl_started.get(cid, false)), "done": bool(_crawl_done.get(cid, false))}
	var ambush_snap := {
		"triggered": _ambush_triggered, "wave": _ambush_wave, "spawned_wave": _ambush_spawned_wave,
		"sealed": _ambush_sealed, "alive_by_wave": alive_by_wave,
		"alive": _alive_count("corner_hall", "exp02_f03_corner_"),
	}
	var boss := get_boss_actor()
	var first_room := _room("room_01")
	var last_room := _room("room_02")
	return {
		"installed": _installed, "data_loaded": not _data.is_empty(), "data_error": _data_error,
		"schema": str(_data.get("schema", "")), "schema_version": int(_data.get("schema_version", 0)),
		"level_id": str(_data.get("level_id", "")), "floor_number": int(_data.get("floor_number", 0)),
		"stream_group": STREAM_GROUP,
		"first_wave_spawned": _first_wave_spawned, "first_wave_count": _first_wave_count,
		"first_wave_alive": _alive_count("room_01", "exp02_f03_room01_first_wave:"),
		"flashlight_triggered": _flashlight_triggered,
		"door_open": first_room != null and last_room != null and _tower.is_room_edge_open(first_room.room_id, last_room.room_id),
		"rush_spawned": _rush_spawned, "rush_count": _rush_spawn_count,
		"rush_alive": _alive_count("room_02", "exp02_f03_flashlight_rush:"),
		"red_groups": reds,
		"medic_present": is_instance_valid(_medic_node) and _medic_node.is_inside_tree(),
		"medic_id": str((_data.get("medic", {}) as Dictionary).get("id", "")),
		"medic_claimed": _medic_claimed, "medic_granted_indices": _medic_granted_indices.duplicate(true),
		"medic_report": _medic_report.duplicate(true),
		"medic_snapshot": _medic_node.get_snapshot() if is_instance_valid(_medic_node) else {},
		"pharmacy_enemy_count": _alive_count("branch_a"),
		"trigger_visuals": _trigger_visuals_snapshot(),
		"corridor_packs": corridor_packs,
		"dead_end_packs": dead_end_packs,
		"corner_ambush": ambush_snap,
		"crawls": crawls,
		"boss_state": _boss_state, "boss_spawned": _boss_state != "none",
		"boss_defeated": _boss_defeated, "boss_alive": boss != null,
		"boss_instance_id": _boss_id, "boss_name": str((_data.get("miniboss", {}) as Dictionary).get("display_name", "")),
		"boss_content_id": str((_data.get("miniboss", {}) as Dictionary).get("boss_content_id", "")),
		"boss_max_hp": _boss_max_hp, "boss_hp": boss.current_hp if boss != null else 0,
		"boss_sealed": _boss_state == "sealed_pending" or _boss_state == "active",
		"minions_spawned": _minion_spawned,
		"minions_alive": _alive_count("room_04", "exp02_f03_room04_boss:") - (1 if boss != null else 0),
		"hooked_instance_id": _hooked_id, "hooks_cast": _hooks_cast, "minions_eaten": _minions_eaten,
		"hook_events": _hook_events.duplicate(),
	}


func _exit_tree() -> void:
	if _medic_node != null and is_instance_valid(_medic_node):
		_medic_node.queue_free()
	_medic_node = null
	if _hook_visual != null and is_instance_valid(_hook_visual):
		_hook_visual.queue_free()
	_hook_visual = null
	var crawl_root := get_node_or_null("CrawlVisuals")
	if crawl_root != null and is_instance_valid(crawl_root):
		crawl_root.queue_free()
	_crawl_nodes.clear()
	var trigger_root := get_node_or_null("TriggerVisuals")
	if trigger_root != null and is_instance_valid(trigger_root):
		trigger_root.queue_free()
	_trigger_visuals.clear()
	if _installed and _tower != null and is_instance_valid(_tower) and _tower.is_inside_tree() and not _tower.is_queued_for_deletion():
		if _tower.room_entered.is_connected(_on_room_entered):
			_tower.room_entered.disconnect(_on_room_entered)
		_tower.clear_gameplay_stream_group(STREAM_GROUP)
	_installed = false
