class_name WeaponTalentCombat3D
extends Node3D

const MODULES := "res://assets/art/weapons/weapon_3d/runtime/pea_fate/"
const POD_SCENE := preload(MODULES + "cluster_pod.tscn")
const DRONE_SCENE := preload(MODULES + "wing_drone.tscn")
const TURRET_SCENE := preload(MODULES + "field_turret.tscn")
const TWIN_SCENE := preload(MODULES + "focus_twin.tscn")
const ROTARY_SCENE := preload(MODULES + "focus_rotary.tscn")
const RAIL_SCENE := preload(MODULES + "focus_rail.tscn")
const SCATTER_FLARE_SCENE := preload(MODULES + "scatter_flare.tscn")
const SIGHT_SCENE := preload(MODULES + "focus_sight.tscn")
const FEED_SCENE := preload(MODULES + "standby_feed.tscn")
const KILL_DEPLOY_NODES := ["W2M", "W3M", "W4M", "W5M", "W6M", "W7M", "W8M"]
const SOLO_BOSS_HITS := 20
const MAX_BLAST_VISUALS_PER_TICK := 3

## Combat projection of one held firearm. Queues and units belong to its current equip epoch.
var _weapon: WeaponModel3D
var _form := ""
var _focus_mode := "straight"
var _nodes: Array = []
var _identity := ""
var _turret_mode := "automatic"
var _epoch := 0
var _serial := 0
var _unit_serial := 0
var _attack_time := 0.0
var _sustained := 0.0
var _clock := 0.0
var _feed_ready := 0.0
var _feed_needs_reload := false
var _charge_cells := 0
var _hit_count := 0
var _solo_boss: WeakRef
var _solo_boss_hits := 0
var _next_deploy := 0.0
var _next_volley := 0.0
var _next_children := 0.0
var _tasks: Array[Dictionary] = []
var _units: Array[Dictionary] = []
var _pods: Array[Dictionary] = []
var _recent_blasts: Array[Dictionary] = []
var _blast_visual_frame := -1
var _blast_visual_count := 0
var _pushes: Array[Dictionary] = []
var _last_attack: WeaponTalentAttack
var _tracking_target: WeakRef
var _weakpoint_marker: MeshInstance3D
var _tracked_for := 0.0
var _barrels: Node3D
var _rotor: Node3D
var _rail: Node3D
var _scatter_flare: Node3D
var _focus_sight: Node3D
var _standby_feed: Node3D
var _muzzle: Marker3D


func configure(weapon: WeaponModel3D, state: Dictionary, identity: String) -> bool:
	_weapon = weapon
	var valid := WeaponTalentTree.is_valid(state)
	var form := str(state.get("form", "")) if valid else ""
	var nodes: Array = (state.get("nodes", []) as Array) if valid else []
	_turret_mode = str(state.get("turret_mode", "automatic"))
	if form == _form and nodes == _nodes and identity == _identity:
		return false
	_epoch += 1
	_serial = 0
	_unit_serial = 0
	_tasks.clear()
	for pod in _pods:
		pod.visual.queue_free()
	_pods.clear()
	_recent_blasts.clear()
	_pushes.clear()
	for unit in _units:
		unit.visual.queue_free()
	_units.clear()
	_form = form
	_focus_mode = WeaponTalentTree.focus_mode(nodes) if form == "F" else "straight"
	_nodes = nodes.duplicate()
	_identity = identity
	_last_attack = null
	_hit_count = 0
	_solo_boss = null
	_solo_boss_hits = 0
	_feed_ready = _clock + _weapon.reload_time
	_feed_needs_reload = true
	_charge_cells = 0
	_sustained = 0.0
	_attack_time = -4.0
	_tracking_target = null
	if is_instance_valid(_weakpoint_marker):
		_weakpoint_marker.queue_free()
		_weakpoint_marker = null
	_tracked_for = 0.0
	_next_deploy = _clock
	_next_volley = _clock
	_next_children = _clock
	set_process(not _form.is_empty())
	_sync_barrels(true)
	return true


func _has(ids: Array) -> bool:
	for id: String in ids:
		if id in _nodes:
			return true
	return false


func charge_seconds() -> float:
	return 0.8 if _focus_mode == "charge" else 0.0


func charge_storage_capacity() -> int:
	return 2 if _has(["F7B", "F8B"]) else 0


func can_auto_release(target: Node3D) -> bool:
	return not _has(["F7B", "F8B"]) or get_locked_target() == target


func uses_spare_magazine() -> bool:
	return _has(["F2A", "F3A", "F7A", "F8A"])


func feed_reload_seconds() -> float:
	return _weapon.reload_time * (0.75 if _has(["F7A", "F8A"]) else 1.0)


func queue_standby_reload() -> void:
	_feed_ready = _clock + feed_reload_seconds()
	_feed_needs_reload = true


func try_swap_magazine() -> int:
	if not uses_spare_magazine():
		return 0
	var rounds := _weapon.exchange_talent_magazine()
	if rounds > 0:
		queue_standby_reload()
		reload_completed()
	return rounds


func reload_completed() -> void:
	if _last_attack != null and _has(["F5A"]):
		var attack := _independent_attack(_last_attack, _weapon.muzzle_global_position())
		var direction: Vector3 = attack.config.direction
		var from := _module_muzzle(_barrels, "RightMuzzleSocket", attack.origin + Vector3.UP.cross(direction) * 0.15)
		_queue(0.04, _emit.bind(attack, from, direction, 0.45))
		_queue(0.13, _emit.bind(attack, from, direction, 0.45))


func begin_round(shooter: Node3D, origin: Vector3) -> WeaponTalentAttack:
	if _form.is_empty() or not shooter is Player3D:
		return null
	_serial += 1
	_sustained = _sustained + (_clock - _attack_time) if _clock - _attack_time < 0.36 else 0.0
	_attack_time = _clock
	_sync_barrels()
	var attack := WeaponTalentAttack.new()
	attack.resolver = weakref(self)
	attack.root_attack_id = "%s:%d:%d" % [_identity, _epoch, _serial]
	attack.owner_epoch = _epoch
	attack.mode = _form
	attack.nodes = _nodes
	attack.origin = origin
	attack.full_charge = _weapon.is_talent_full_charge_shot()
	_last_attack = attack
	return attack


func get_round_profile(attack: WeaponTalentAttack, native_count: int, native_spread: float) -> Dictionary:
	var profile := {"count": native_count, "spread": native_spread, "damage_scale": 1.0, "period_scale": 1.0}
	if attack == null:
		return profile
	if attack.mode == "S":
		var pattern := WeaponTalentTree.scatter_pattern(attack.nodes, _serial)
		profile.count = int(pattern.x)
		profile.spread = pattern.y
		profile.damage_scale = 1.0 / float(profile.count)
	elif attack.mode == "F":
		profile.spread = 0.0
		if _focus_mode == "heavy":
			profile.damage_scale = 2.0
			profile.period_scale = 2.0
		if _rotary_active():
			profile.period_scale = 0.62
	return profile


func get_shot_angle(attack: WeaponTalentAttack, index: int, count: int, spread: float) -> float:
	if attack.allows("S3A") and count == 9:
		if index < 5:
			return lerpf(-spread * 0.5, spread * 0.5, float(index) / 4.0)
		return lerpf(-spread * 0.19, spread * 0.19, float(index - 5) / 3.0)
	return lerpf(-spread * 0.5, spread * 0.5, float(index) / float(count - 1))


func prepare_projectile(attack: WeaponTalentAttack, config: Dictionary, last_round: bool) -> void:
	if attack == null:
		return
	var behavior := config.behavior as Dictionary
	behavior["weapon_talent_attack"] = attack
	behavior["root_attack_id"] = attack.root_attack_id
	behavior["generation"] = 0
	behavior["source_type"] = "primary"
	behavior["owner_id"] = _identity
	if _has(["S2A", "S5A", "S8A"]):
		behavior["pierce_level"] = maxi(int(behavior.get("pierce_level", 0)), 2 if _has(["S2A", "S8A"]) else 1)
		behavior["talent_close_pierce"] = true
	if attack.allows("F2M") or attack.full_charge and _has(["F4B", "F8B"]) or last_round and attack.allows("F3M"):
		behavior["pierce_level"] = maxi(int(behavior.get("pierce_level", 0)), 24 if attack.full_charge and _has(["F4B", "F8B"]) else 2)
	if last_round and attack.allows("F3M"):
		config.damage = int(config.damage * 1.8)
	if attack.full_charge and attack.allows("F8B"):
		config.damage = int(config.damage * 1.28)


func finish_round(attack: WeaponTalentAttack, primary_config: Dictionary, aim: Vector3) -> void:
	if attack == null or primary_config.is_empty():
		return
	attack.config = primary_config.duplicate(true)
	attack.config.erase("behavior")
	attack.config.direction = aim
	if attack.mode == "S":
		if _has(["S3B", "S8B"]):
			var count := 3
			for index in count:
				var direction := aim.rotated(Vector3.UP, (float(index) - 1.0) * 0.26)
				_plant(attack, _open_position(attack.origin, direction, 4.2 + float(index) * 0.8), 0.8)
		elif _has(["S5B", "S7B"]):
			_plant(attack, _open_position(attack.origin, aim.rotated(Vector3.UP, -0.18), 5.0), 0.8)
			_plant(attack, _open_position(attack.origin, aim.rotated(Vector3.UP, 0.18), 5.4), 0.95)
		elif attack.allows("S6B"):
			_plant(attack, _open_position(attack.origin, aim, 5.0), 0.8)
		if attack.allows("S8A") or (attack.allows("S7A") and _serial % 2 == 1) or (not attack.allows("S7A") and attack.allows("S6A")):
			for angle in [-0.33, 0.0, 0.33]:
				_emit(attack, attack.origin, aim.rotated(Vector3.UP, angle), 0.9, 3, 5.0, false, 1, 2.1, 1.9, {}, true)
		if _has(["S6B", "S8B"]) and _serial % 3 == 0:
			_detonate_pods(attack.origin, INF)
	elif attack.mode == "F":
		if _focus_mode == "burst":
			_queue(0.065, _burst_round.bind(attack, aim))
			_queue(0.13, _burst_round.bind(attack, aim))
		var rail_active := _has(["F7M", "F8M"])
		var charged := rail_active or attack.allows("F5M")
		var heavy := charged and _charge_cells >= 10
		if charged:
			_charge_cells = 1 if heavy else _charge_cells + 1
			if rail_active and _charge_cells >= 10:
				heavy = true
				_charge_cells = 0
		else:
			var period := 5 if _has(["F6M", "F4M"]) else (4 if attack.allows("F1M") else 0)
			heavy = period > 0 and _serial % period == 0
		if heavy:
			var source := _module_muzzle(_rail, "MuzzleSocket", attack.origin)
			var width := 2.8 if attack.allows("F8M") else 1.7
			var replay := {"origin": source, "direction": aim, "width": width} if _has(["F6M", "F8M"]) else {}
			_emit(attack, source, aim, 2.25 if rail_active else 1.65, 24, 35.0, false, 1, width, 2.9, replay)
		if attack.full_charge and _has(["F6B", "F8B"]):
			_queue(0.35, _emit.bind(attack, attack.origin, aim, 1.2, 7, 28.0))
	elif attack.mode == "W":
		_sync_drones(attack.origin)
		_fire_drones(attack, aim)
		if attack.allows("W1M") and _serial % 6 == 0:
			_deploy(attack, _open_position(attack.origin, aim, 7.0))


func shot_socket(fallback: Marker3D) -> Marker3D:
	var socket: Marker3D
	if is_instance_valid(_scatter_flare):
		socket = _scatter_flare.get_node_or_null("MuzzleSocket") as Marker3D
	if is_instance_valid(_rotor) and _rotary_active():
		socket = _rotor.get_node_or_null(NodePath("MuzzleSocket%d" % (_serial % 6))) as Marker3D
	elif is_instance_valid(_barrels) and _barrels.visible:
		socket = _barrels.get_node_or_null("LeftMuzzleSocket" if _serial % 2 == 0 else "RightMuzzleSocket") as Marker3D
	return socket if socket != null else fallback


func _rotary_active() -> bool:
	return _focus_mode == "rotary" and (_has(["F8A"]) or _sustained >= 1.5 and _clock - _attack_time < 0.36)


func _sync_barrels(force := false) -> void:
	var muzzle := _weapon.get_muzzle_socket()
	if not force and muzzle == _muzzle:
		return
	# A replaced muzzle can already have freed its attached modules.
	for module: Variant in [_barrels, _rotor, _rail, _scatter_flare, _focus_sight, _standby_feed]:
		if is_instance_valid(module):
			module.hide()
			module.queue_free()
	_barrels = null
	_rotor = null
	_rail = null
	_scatter_flare = null
	_focus_sight = null
	_standby_feed = null
	_muzzle = muzzle
	if muzzle == null:
		return
	if _form == "S":
		_scatter_flare = _mount(SCATTER_FLARE_SCENE, muzzle)
		var shape := WeaponTalentTree.scatter_pattern(_nodes, 1)
		_scatter_flare.scale.x = 1.0 + 0.06 * _nodes.size() + (0.20 if shape.x == 9.0 else 0.0)
		return
	if _form != "F":
		return
	var mount := muzzle.get_parent()
	var sight_socket := mount.get_node_or_null("ScopeSocket") as Marker3D
	if sight_socket != null:
		_focus_sight = _mount(SIGHT_SCENE, sight_socket)
		_focus_sight.scale = Vector3.ONE * (1.0 + 0.06 * _nodes.size())
	var magazine_socket := mount.get_node_or_null("MagazineSocket") as Marker3D
	if uses_spare_magazine() and magazine_socket != null:
		_standby_feed = _mount(FEED_SCENE, magazine_socket)
	if _has(["F4A", "F6A", "F7A", "F8A"]):
		_barrels = _mount(TWIN_SCENE, muzzle)
	if _has(["F6A", "F8A"]):
		_rotor = _mount(ROTARY_SCENE, muzzle)
		_rotor.hide()
	if _has(["F7M", "F8M"]):
		_rail = _mount(RAIL_SCENE, muzzle)
		_rail.position.y = 0.105


func _mount(scene: PackedScene, parent: Node3D) -> Node3D:
	var module := scene.instantiate() as Node3D
	parent.add_child(module)
	for mesh: MeshInstance3D in module.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = _weapon.render_layers
	return module


func _module_muzzle(module: Node3D, socket: String, fallback: Vector3) -> Vector3:
	var exit := module.get_node_or_null(NodePath(socket)) as Marker3D if is_instance_valid(module) else null
	return exit.global_position if exit != null else fallback


func knockback(attack: WeaponTalentAttack, target: Node3D, fallback: float, shock_front := false) -> float:
	if (not shock_front and not _has(["S1A", "S2A", "S4A", "S8A"])) or not _valid(attack) or attack.origin.distance_to(target.global_position) > 7.0:
		return fallback
	if not target is Enemy3D or attack.pushed.has(target.get_instance_id()):
		return fallback
	attack.pushed[target.get_instance_id()] = true
	if target.enemy_kind == "boss":
		return maxf(fallback, 2.2) if target.monitor_combat != null else fallback
	if _has(["S4A", "S8A"]):
		_pushes.append({"attack": attack, "target": weakref(target), "from": target.global_position, "until": _clock + 0.28})
	return maxf(fallback, 1.1 if bool(target.enemy_data.get("is_elite", false)) else 2.2)


func _tick_collisions() -> void:
	for index in range(_pushes.size() - 1, -1, -1):
		var push := _pushes[index]
		var target := (push.target as WeakRef).get_ref() as Enemy3D
		if not _live_target(target) or _clock > float(push.until):
			_pushes.remove_at(index)
			continue
		var from: Vector3 = push.from
		var end := target.global_position
		if from.distance_squared_to(end) < 0.0001:
			continue
		push.from = end
		for candidate: Node in get_tree().get_nodes_in_group(str(push.attack.config.target_group)):
			var other := candidate as Enemy3D
			if other == target or not _live_target(other):
				continue
			var contact := Geometry3D.get_closest_point_to_segment(other.global_position, from, end)
			if contact.distance_to(other.global_position) < 0.72 and _clear_line(contact, other.global_position):
				_blast(push.attack, contact, 0.95, 0.4, 0, target)
				_pushes.remove_at(index)
				break


func resolve_projectile_event(attack: WeaponTalentAttack, event: String, projectile: Node3D, target: Node3D, generation: int) -> void:
	if not _valid(attack) or not projectile is Projectile3D:
		return
	var at := projectile.global_position
	var primary := generation == 0
	var impact_key := "impact_%d" % projectile.get_instance_id()
	if event == "hit":
		if attack.mode == "S":
			if primary and attack.allows("S1M") and attack.claim_once("first_splinter"):
				_split(attack, at, projectile.direction, 2, 1)
			if primary and not attack.allows("S8B") and _has(["S2M", "S3M", "S4M", "S6M", "S7M", "S8M"]) and attack.claim_once(impact_key):
				_blast(attack, at, 1.28, 0.64, generation)
			elif generation == 1 and _has(["S7M", "S8M"]) and attack.claim_once(impact_key):
				_blast(attack, at, 1.0, 0.38, generation)
		elif attack.mode == "F" and primary:
			_hit_count += 1
			if attack.allows("F3A") and _hit_count % 5 == 0:
				_weapon.refund_talent_round()
			if _has(["F5B", "F8B"]) and is_instance_valid(target) and target == get_locked_target() and attack.claim_once("weakpoint_pierce"):
				_emit(attack, at + projectile.direction * 0.65, projectile.direction, 0.8, 6, 15.0)
		elif attack.mode == "W":
			if primary and _has(KILL_DEPLOY_NODES):
				_record_solo_boss_hit(attack, target as Enemy3D, at)
			elif not primary and attack.auxiliary_kind != "turret" and _has(["W5M", "W8M"]):
				_hit_count = mini(12, _hit_count + 1)
				if _hit_count == 12 and _deploy(attack, at):
					_hit_count = 0
	elif event == "pierce" and primary and attack.allows("S5A"):
		_split(attack, at + projectile.direction * 0.6, projectile.direction, 2, 1)
	elif event == "kill" and attack.mode == "W" and _has(KILL_DEPLOY_NODES):
		_deploy(attack, at)
	elif event == "end":
		var replay: Dictionary = projectile.fate_behavior.get("talent_rail_replay", {})
		if not replay.is_empty():
			_queue(0.25, _emit.bind(attack, replay.origin, replay.direction, 1.3, 24, 35.0, false, 1, replay.width, 2.9))
		if not primary:
			return
		if attack.mode == "F" and not (projectile as Projectile3D).did_talent_hit():
			_hit_count = 0
		if attack.mode != "S":
			return
		if attack.allows("S8M") and attack.claim_once(impact_key):
			_blast(attack, at, 1.42, 0.62, generation)
		elif _has(["S2B", "S3B", "S5B", "S6B", "S7B", "S8B"]) and not attack.allows("S8M"):
			_plant(attack, at, 0.8)
		elif attack.allows("S6M") or _has(["S1B", "S4B"]) and not attack.triggered.has(impact_key):
			_queue(0.3 if attack.allows("S6M") else 0.0, _blast.bind(attack, at, 1.45, 0.52, generation))


func _burst_round(attack: WeaponTalentAttack, aim: Vector3) -> void:
	if _valid(attack) and _weapon.consume_talent_round():
		_emit(attack, attack.origin, aim, 0.72, 0, 0.0, false, 1)


func _valid(attack: WeaponTalentAttack) -> bool:
	return attack != null and attack.owner_epoch == _epoch and is_instance_valid(attack.config.get("shooter"))


func _emit(attack: WeaponTalentAttack, at: Vector3, direction: Vector3, scale: float, pierce := 0, reach := 0.0, homing := false, generation := 1, size_multiplier := 1.0, axial := 1.0, rail_replay: Dictionary = {}, shock_front := false) -> void:
	if not _valid(attack) or attack.remaining <= 0 or generation > 2:
		return
	attack.remaining -= 1
	var config := attack.config.duplicate(true)
	config.direction = direction.normalized()
	config.damage = maxi(1, int(config.damage * scale))
	config.critical = false
	config.range = reach if reach > 0.0 else config.range
	config.hit_knockback = 0.0
	config.tags = ["piercing"] if pierce > 0 else []
	var geometry := (config.get("gun_bullet_geometry", {}) as Dictionary).duplicate()
	geometry["scale"] = float(geometry.get("scale", 1.0)) * size_multiplier
	geometry["axial"] = float(geometry.get("axial", 1.0)) * axial
	config.gun_bullet_geometry = geometry
	config.behavior = {
		"weapon_talent_attack": attack, "root_attack_id": attack.root_attack_id,
		"generation": generation, "source_type": "derived", "owner_id": _identity,
		"source_weapon": _weapon, "pierce_level": pierce, "homing": homing,
	}
	if not rail_replay.is_empty():
		config.behavior["talent_rail_replay"] = rail_replay
	if shock_front:
		config.behavior["talent_shock_front"] = true
	_weapon.spawn_talent_projectile(config, at)


func _split(attack: WeaponTalentAttack, at: Vector3, direction: Vector3, count: int, generation: int) -> void:
	for index in count:
		var angle := lerpf(-0.84, 0.84, float(index) / float(count - 1))
		_emit(attack, at + direction * 0.28, direction.rotated(Vector3.UP, angle), 0.48, 0, 4.8, false, generation)


func _blast(attack: WeaponTalentAttack, at: Vector3, radius: float, scale: float, generation: int, excluded: Node3D = null, inner_radius := 0.0) -> void:
	if not _valid(attack) or attack.remaining <= 0:
		return
	attack.remaining -= 1
	var shooter := attack.config.shooter as Node3D
	var frame := Engine.get_physics_frames()
	if _blast_visual_frame != frame:
		_blast_visual_frame = frame
		_blast_visual_count = 0
	if _blast_visual_count < MAX_BLAST_VISUALS_PER_TICK:
		_blast_visual_count += 1
		VfxPool.acquire(VfxPool3D.FX01_EXPLOSION, at, Color("ffc478"), radius * 0.47)
	for target in get_tree().get_nodes_in_group(str(attack.config.target_group)):
		if not target is Enemy3D or target == excluded or not _live_target(target) or at.distance_to(target.global_position) > radius:
			continue
		if inner_radius > 0.0 and at.distance_to(target.global_position) < inner_radius:
			continue
		if not _clear_line(at, target.global_position):
			continue
		(target as Enemy3D).take_projectile_damage(maxi(1, int(attack.config.damage * scale)), false, at.direction_to(target.global_position), [], {"weapon_talent_damage_batch": true}, shooter)
	if generation < 2 and _has(["S3M", "S7M", "S8M"]):
		_split(attack, at, attack.config.direction, 3, generation + 1)
	if generation <= 1:
		if _has(["S4M", "S4B", "S7B"]):
			_queue(0.25, _blast.bind(attack, at, radius + 0.85, scale * 0.62, 2, null, radius * 0.85))
		if attack.allows("S7B"):
			_detonate_pods(at, 3.5)
		if generation == 0 and attack.allows("S5M"):
			if not _detonate_pods(at, 2.7):
				_plant(attack, at, 0.65)
		if attack.allows("S5B"):
			for recent in _recent_blasts:
				var separation := at.distance_to(recent.at)
				if separation > 0.12 and separation < 2.4:
					_queue(0.1, _blast.bind(attack, at.lerp(recent.at, 0.5), 1.0, 0.65, 2))
					break
			_recent_blasts.append({"at": at, "expires": _clock + 0.6})


func _plant(attack: WeaponTalentAttack, at: Vector3, delay: float) -> void:
	if not _valid(attack) or _pods.size() >= 18:
		return
	var at_ground := _ground_point(at)
	var visual := _make_world_module(POD_SCENE, at_ground)
	_pods.append({"attack": attack, "at": at_ground, "expires": _clock + delay, "visual": visual})


func _detonate_pods(at: Vector3, radius: float) -> bool:
	var found := false
	# Remove the full batch before resolving it so explosions never recurse across the same pods.
	var detonating: Array[Dictionary] = []
	for index in range(_pods.size() - 1, -1, -1):
		var pod := _pods[index]
		if (pod.at as Vector3).distance_to(at) <= radius:
			found = true
			detonating.append(pod)
			_pods.remove_at(index)
	for pod in detonating:
		_explode_pod(pod, 1)
	return found


func _explode_pod(pod: Dictionary, generation: int) -> void:
	pod.visual.queue_free()
	_blast(pod.attack, pod.at, 1.8, 0.8, generation)
	if pod.attack.allows("S8B"):
		_queue(0.23, _blast.bind(pod.attack, pod.at, 2.65, 0.48, 2))


func _record_solo_boss_hit(attack: WeaponTalentAttack, target: Enemy3D, at: Vector3) -> void:
	if not _live_target(target):
		return
	if target.enemy_kind != "boss":
		var previous := _solo_boss.get_ref() as Enemy3D if _solo_boss != null else null
		if previous != null and target.room_id == previous.room_id:
			_solo_boss_hits = 0
		return
	if not attack.claim_once("solo_boss_primary"):
		return
	if _solo_boss == null or _solo_boss.get_ref() != target:
		_solo_boss = weakref(target)
		_solo_boss_hits = 0
	# Room IDs avoid interference from adjacent streamed encounters.
	for candidate: Node in get_tree().get_nodes_in_group(str(attack.config.target_group)):
		var other := candidate as Enemy3D
		if other != target and _live_target(other) and other.room_id == target.room_id:
			if not target.room_id.is_empty() or other.global_position.distance_squared_to(target.global_position) <= 225.0:
				_solo_boss_hits = 0
				return
	_solo_boss_hits = mini(SOLO_BOSS_HITS, _solo_boss_hits + 1)
	if _solo_boss_hits == SOLO_BOSS_HITS and _deploy(attack, at):
		_solo_boss_hits = 0


func _deploy(attack: WeaponTalentAttack, at: Vector3) -> bool:
	if _clock < _next_deploy or not _valid(attack):
		return false
	_next_deploy = _clock + 2.0
	var turrets := _units.filter(func(unit: Dictionary) -> bool: return unit.kind == "turret")
	if turrets.size() >= (6 if attack.allows("W8M") else 2):
		var oldest := turrets.front() as Dictionary
		oldest.visual.queue_free()
		_units.erase(oldest)
	_create_unit("turret", at, 8.0)
	return true


func _sync_drones(origin: Vector3) -> void:
	var count := WeaponTalentTree.wing_count(_nodes)
	var current := _units.filter(func(unit: Dictionary) -> bool: return unit.kind == "drone").size()
	for index in range(current, count):
		_create_unit("drone", origin + Vector3(0.8 if index % 2 == 0 else -0.8, 0.2, 0.0), INF, index)
	if _has(["W7B", "W8B"]) and not _units.any(func(unit: Dictionary) -> bool: return unit.kind == "mother"):
		_create_unit("mother", origin + Vector3.UP * 0.65, INF)


func _create_unit(kind: String, at: Vector3, duration: float, index := 0) -> void:
	var turret := kind == "turret"
	var visual := _make_world_module(TURRET_SCENE if turret else DRONE_SCENE, _ground_point(at) if turret else at)
	if kind == "child":
		visual.scale = Vector3.ONE * 0.58
	elif kind == "mother":
		visual.scale = Vector3.ONE * 1.45
	_units.append({"kind": kind, "visual": visual, "expires": _clock + duration, "ready": _clock, "index": index})


func _make_world_module(scene: PackedScene, at: Vector3) -> Node3D:
	var visual := scene.instantiate() as Node3D
	visual.top_level = true
	add_child(visual)
	visual.global_position = at
	return visual


func _make_lock_ring(at: Vector3) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.19
	mesh.outer_radius = 0.23
	mesh.rings = 16
	mesh.ring_segments = 5
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#77cfff")
	material.emission_enabled = true
	material.emission = Color("#77cfff")
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.top_level = true
	add_child(visual)
	visual.global_position = at
	return visual


func _ground_point(at: Vector3) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.25, at - Vector3.UP * 2.0, 1))
	return hit.get("position", at)


func _fire_drones(attack: WeaponTalentAttack, aim: Vector3) -> void:
	for unit in _units:
		if unit.kind != "drone" or float(unit.ready) > _clock:
			continue
		var visual := unit.visual as Node3D
		var at := visual.global_position
		var target := _closest_target(at) if _has(["W1B", "W3B", "W4B"]) else null
		if _has(["W1B"]) and target != null and at.distance_to(target.global_position) > 6.0:
			continue
		var direction := at.direction_to(target.global_position) if target != null else aim
		var wing_pattern := _serial % 3
		if attack.allows("W3A") or attack.allows("W8A") and wing_pattern == 1:
			var converge := target.global_position if target != null else attack.origin + aim * 10.0
			direction = at.direction_to(converge)
		visual.rotation.y = atan2(-direction.x, -direction.z)
		unit.ready = _clock + (0.32 if _has(["W2A", "W6A", "W8A"]) else 0.2)
		var homing := _has(["W2B", "W6B", "W8B"])
		var fan := attack.allows("W5A") and wing_pattern == int(unit.index) % 3 or attack.allows("W8A") and wing_pattern == 2
		var count := 3 if fan else (2 if _has(["W1A", "W8A"]) else 1)
		for index in count:
			var socket := "MuzzleSocket" if count != 2 else ("LeftMuzzleSocket" if index == 0 else "RightMuzzleSocket")
			var muzzle := _module_muzzle(visual, socket, at)
			_emit(attack, muzzle, direction.rotated(Vector3.UP, float(index - 1) * 0.16 if count == 3 else 0.0), 0.43, 0, 12.0, homing)
		if attack.allows("W3A") and not _has(["W2A", "W6A", "W8A"]):
			var opposite := attack.origin - (at - attack.origin)
			_emit(attack, opposite, opposite.direction_to(at + direction * 7.0), 0.42, 0, 12.0)


func _process(delta: float) -> void:
	_clock += delta
	if uses_spare_magazine() and _feed_needs_reload and _clock >= _feed_ready:
		_feed_needs_reload = not _weapon.reload_talent_standby()
		_feed_ready = _clock + feed_reload_seconds()
	_sync_barrels()
	if is_instance_valid(_rotor):
		_rotor.visible = _rotary_active()
		_barrels.visible = not _rotor.visible
		if _rotor.visible:
			_rotor.rotate_z(delta * 16.0)
	if is_instance_valid(_standby_feed):
		_standby_feed.position.y = -0.025 if _feed_needs_reload else 0.0
	while not _tasks.is_empty() and float(_tasks[0].time) <= _clock:
		var task: Dictionary = _tasks.pop_front()
		task.action.call()
	if not _pushes.is_empty():
		_tick_collisions()
	for index in range(_pods.size() - 1, -1, -1):
		if index >= _pods.size():
			continue
		var pod := _pods[index]
		if float(pod.expires) <= _clock:
			_pods.remove_at(index)
			_explode_pod(pod, 0)
	_recent_blasts = _recent_blasts.filter(func(row: Dictionary) -> bool: return float(row.expires) > _clock)
	if not _valid(_last_attack) and not _try_initialize_companion_context():
		return
	if _form == "W":
		_tick_units(_last_attack, delta)
	elif _form == "F" and _has(["F3B", "F5B", "F7B", "F8B"]):
		_tick_aim_lock(_last_attack, delta)


func _tick_aim_lock(attack: WeaponTalentAttack, delta: float) -> void:
	var shooter := attack.config.shooter as Player3D
	var aim := _weapon.get_talent_aim(shooter)
	aim.y = 0.0
	aim = aim.normalized()
	var at := shooter.global_position
	var best := 24.0
	var locked: Node3D
	for target in get_tree().get_nodes_in_group(str(attack.config.target_group)):
		if not _live_target(target):
			continue
		var offset: Vector3 = target.global_position - at
		offset.y = 0.0
		if offset.length() < best and offset.normalized().dot(aim) > 0.985 and _clear_line(at + Vector3.UP * 0.6, target.global_position + Vector3.UP * 0.6):
			best = offset.length()
			locked = target
	if _tracking_target != null and locked == _tracking_target.get_ref():
		_tracked_for += delta
	else:
		_tracking_target = weakref(locked) if locked != null else null
		_tracked_for = 0.0
	var active := get_locked_target()
	if active != null and _weakpoint_marker == null:
		_weakpoint_marker = _make_lock_ring(active.global_position + Vector3.UP * 0.7)
	if is_instance_valid(_weakpoint_marker):
		_weakpoint_marker.visible = active != null
		if active != null:
			_weakpoint_marker.global_position = active.global_position + Vector3.UP * 0.7


func get_locked_target() -> Node3D:
	var target := _tracking_target.get_ref() as Enemy3D if _tracking_target != null else null
	if not _live_target(target):
		return null
	return target if _tracked_for >= 0.8 or target.enemy_kind != "boss" and not bool(target.enemy_data.get("is_elite", false)) else null


func _try_initialize_companion_context() -> bool:
	if _form != "W" and (_form != "F" or not _has(["F3B", "F5B", "F7B", "F8B"])):
		return false
	var context := _weapon.build_initial_talent_context()
	if context.is_empty():
		return false
	_last_attack = WeaponTalentAttack.new()
	_last_attack.resolver = weakref(self)
	_last_attack.owner_epoch = _epoch
	_last_attack.mode = _form
	_last_attack.nodes = _nodes
	_last_attack.config = context
	_last_attack.origin = _weapon.muzzle_global_position()
	_last_attack.root_attack_id = "%s:%d:idle" % [_identity, _epoch]
	if _form == "W":
		_sync_drones(_last_attack.origin)
	return true


func _tick_units(attack: WeaponTalentAttack, delta: float) -> void:
	var shooter := attack.config.shooter as Node3D
	if _clock >= _next_children and _has(["W5B", "W7B", "W8B"]):
		var children := _units.filter(func(unit: Dictionary) -> bool: return unit.kind == "child").size()
		if children < (6 if attack.allows("W8B") else 2):
			var at := shooter.global_position + Vector3.UP * 0.85
			for unit in _units:
				if unit.kind == "mother":
					at = unit.visual.global_position
					break
			_create_unit("child", at, 6.0, children)
		_next_children = _clock + (1.2 if _has(["W7B", "W8B"]) else 6.0)
	var volley := _has(["W7A", "W8A"]) and _clock >= _next_volley
	if volley:
		_next_volley = _clock + 4.0
	var covered := {}
	for index in range(_units.size() - 1, -1, -1):
		var unit := _units[index]
		var visual := unit.visual as Node3D
		if _clock >= float(unit.expires):
			visual.queue_free()
			_units.remove_at(index)
			continue
		var at := visual.global_position
		var shares_targets: bool = unit.kind == "turret" and _has(["W7M", "W8M"]) or unit.kind == "child" and attack.allows("W8B")
		var target := _unit_target(unit, at, covered if shares_targets else {})
		if shares_targets and target != null:
			covered[target.get_instance_id()] = true
		if unit.kind == "turret":
			if _has(["W6M", "W8M"]) and at.distance_to(shooter.global_position) > 14.0:
				visual.global_position = _ground_point(shooter.global_position + shooter.global_basis.x * 1.0)
		else:
			var offset := Vector3(0.82, 0.32, 0.0).rotated(Vector3.UP, float(unit.index) * PI / 2.0 + (_clock * 1.6 if attack.allows("W4A") else 0.0))
			var destination := shooter.global_position + offset
			var chases: bool = unit.kind == "child" or unit.kind == "drone" and _has(["W1B", "W6B"])
			if chases and target != null:
				destination = target.global_position + offset * (3.0 if _has(["W6B", "W8B"]) else 2.0)
			visual.global_position = at.move_toward(destination, (7.5 if chases else 16.0) * delta)
		if target == null or _clock < float(unit.ready) or unit.kind == "mother":
			continue
		var independent: bool = unit.kind == "child" or unit.kind == "turret" and _has(["W3M", "W4M", "W6M", "W7M", "W8M"]) or unit.kind == "drone" and _has(["W3B", "W4B"])
		if not independent and not (volley and unit.kind == "drone") and not (unit.kind == "turret" and _clock - _attack_time < 0.3):
			continue
		covered[target.get_instance_id()] = true
		unit.ready = _clock + (0.4 if unit.kind == "child" else 0.62)
		var direction := visual.global_position.direction_to(target.global_position + Vector3.UP * 0.35)
		visual.rotation.y = atan2(-direction.x, -direction.z)
		at = _module_muzzle(visual, "MuzzleSocket", visual.global_position)
		var shot := _independent_attack(attack, at)
		shot.auxiliary_kind = unit.kind
		if volley and unit.kind == "drone":
			for angle in [-0.24, 0.0, 0.24]:
				_emit(shot, at, direction.rotated(Vector3.UP, angle), 0.44, 0, 12.0)
		elif unit.kind == "turret" and _turret_mode == "scatter":
			for angle in [-0.24, 0.0, 0.24]:
				_emit(shot, at, direction.rotated(Vector3.UP, angle), 0.38, 0, 9.0)
		elif unit.kind == "turret" and _turret_mode == "beam":
			_emit(shot, at, direction, 1.05, 6, 17.0, false, 1, 1.6)
		else:
			_emit(shot, at, direction, 0.72, 0, 13.0, unit.kind == "child" or unit.kind == "drone" and attack.allows("W2B"))


func _unit_target(unit: Dictionary, at: Vector3, covered: Dictionary) -> Node3D:
	var previous := unit.get("target") as WeakRef
	var target := previous.get_ref() as Node3D if previous != null else null
	if float(unit.get("scan_at", 0.0)) <= _clock or target != null and (not _live_target(target) or covered.has(target.get_instance_id())):
		target = _closest_target(at, covered)
		if target == null and not covered.is_empty():
			target = _closest_target(at)
		unit["target"] = weakref(target) if target != null else null
		unit["scan_at"] = _clock + 0.15
	return target


func _closest_target(at: Vector3, covered: Dictionary = {}) -> Node3D:
	var best := 15.0
	var result: Node3D
	for target in get_tree().get_nodes_in_group(str(_last_attack.config.get("target_group", "enemy"))):
		if not _live_target(target) or covered.has(target.get_instance_id()):
			continue
		var distance: float = at.distance_to(target.global_position)
		if distance < best and _clear_line(at, target.global_position + Vector3.UP * 0.5):
			best = distance
			result = target
	return result


func _independent_attack(attack: WeaponTalentAttack, at: Vector3) -> WeaponTalentAttack:
	_unit_serial += 1
	var shot := WeaponTalentAttack.new()
	shot.resolver = weakref(self)
	shot.owner_epoch = _epoch
	shot.root_attack_id = "%s:unit:%d" % [attack.root_attack_id, _unit_serial]
	shot.mode = attack.mode
	shot.nodes = attack.nodes
	shot.config = attack.config
	shot.origin = at
	return shot


func _live_target(target: Node) -> bool:
	return is_instance_valid(target) and target is Enemy3D and not target.is_queued_for_deletion() and target.current_hp > 0


func _open_position(at: Vector3, direction: Vector3, reach: float) -> Vector3:
	var end := at + direction * reach
	var query := PhysicsRayQueryParameters3D.create(at, end, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit.position as Vector3) - direction * 0.15 if hit.has("position") else end


func _clear_line(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.08, to + Vector3.UP * 0.08, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _queue(delay: float, action: Callable) -> void:
	if _tasks.size() < 64:
		var due := _clock + delay
		var index := _tasks.size()
		while index > 0 and float(_tasks[index - 1].time) > due:
			index -= 1
		_tasks.insert(index, {"time": due, "action": action})
