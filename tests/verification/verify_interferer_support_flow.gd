extends Node3D
## 干扰者 A/B/C 运行时验收：真实 Enemy3D 状态机、光环、招募、电流环与复活。
## 本测试不伪造 Enemy3D 生命周期；只用本地宿主提供 Dungeon3D 的最小交接接口。

const ENEMY_SCENE: PackedScene = preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const INJECTOR_SCRIPT := preload("res://src/map/MonsterInjector.gd")
const CRT := preload("res://src/enemy3d/CrtEnemyRules.gd")

var player: Target
var recruit_requests := 0
var killed_events := 0
var failures: Array[String] = []
var checks := 0
var serial := 0


class Target extends Node3D:
	var current_hp := 1000
	var damage_events := 0

	func take_damage(amount: int, _critical := false, _direction := Vector3.ZERO, _forced := false, _strength := 0.0) -> void:
		current_hp -= amount
		damage_events += 1

	func notify_attacked_by(_source: Node) -> void:
		pass


func _ready() -> void:
	_add_floor()
	player = Target.new()
	player.name = "TestPlayer"
	player.add_to_group("player_3d")
	player.position = Vector3(5.0, 0.05, 0.0)
	add_child(player)
	await get_tree().process_frame
	await _verify_content_ids()
	await _verify_disrupt()
	await _verify_recruit()
	await _verify_ring()
	await _verify_support_approach()
	await _verify_melee_cone()
	await _verify_extend_time()
	if failures.is_empty():
		print("INTERFERER_SUPPORT_FLOW_OK checks=%d recruits=%d" % [checks, recruit_requests])
	else:
		for failure in failures:
			push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func _add_floor() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "TestFloor"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 0.30, 60.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.15
	add_child(floor_body)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok and not failures.has(message):
		failures.append(message)


func _enemy(kind: String, room: String, at: Vector3) -> Enemy3D:
	serial += 1
	var enemy := ENEMY_SCENE.instantiate() as Enemy3D
	enemy.name = "%s_%d" % [kind, serial]
	enemy.room_id = room
	add_child(enemy)
	enemy.position = at
	await get_tree().process_frame
	var injector := INJECTOR_SCRIPT.new()
	var data := injector.generate_box_enemy(kind, 1, 1)
	_check(not data.is_empty(), "MonsterInjector accepts explicit CRT kind: %s" % kind)
	if data.is_empty():
		data = {"enemy_type": kind, "hp": 64, "max_hp": 64, "damage": 8, "speed": 40.0}
	data["persistent_id"] = "%s:%d" % [room, serial]
	# This scenario isolates the support logic of already powered allies.
	data["crt_start_powered"] = true
	enemy.configure_from_enemy_data(data)
	enemy.set_physics_process(false)
	enemy.set_process(false)
	return enemy


func _verify_content_ids() -> void:
	var injector := INJECTOR_SCRIPT.new()
	for kind in ["interferer_a", "interferer_b", "interferer_c", "crt_lasher", "crt_shooter"]:
		var data := injector.generate_box_enemy(kind, 1, 1)
		_check(str(data.get("enemy_type", "")) == kind, "explicit content keeps exact kind: %s" % kind)
		_check(Enemy3D.profile_for(kind).has("telegraph"), "content profile has FSM timings: %s" % kind)


func _verify_disrupt() -> void:
	var source := await _enemy("interferer_a", "disrupt_room", Vector3.ZERO)
	var receiver := await _enemy("crt_lasher", "disrupt_room", Vector3(9.99, 0.05, 0.0))
	var base_hp := receiver.max_hp
	var base_damage := receiver.contact_damage
	receiver.call("_tick_crt_receiver", 0.15)
	_check(receiver.max_hp == roundi(float(base_hp) * CRT.DISRUPT_FACTOR), "A applies 20% maximum HP inside 10m")
	_check(receiver.contact_damage == roundi(float(base_damage) * CRT.DISRUPT_FACTOR), "A applies 20% damage inside 10m")
	_check(receiver.get_effective_move_speed() > receiver.move_speed, "A applies 20% effective movement speed")
	_check(is_equal_approx(receiver.avatar.scale.x, CRT.DISRUPT_FACTOR), "A exposes 20% visual scale multiplier")
	var boosted_hp := receiver.max_hp
	var second := await _enemy("interferer_a", "disrupt_room", Vector3(0.5, 0.05, 0.0))
	receiver.call("_tick_crt_receiver", 0.15)
	_check(receiver.max_hp == boosted_hp, "two A sources do not stack")
	receiver.global_position = Vector3(20.1, 0.05, 0.0)
	receiver.call("_tick_crt_receiver", 0.15)
	print("CRT_DISRUPT_RESTORE max_hp=", receiver.max_hp, " base_hp=", base_hp, " damage=", receiver.contact_damage, " base_damage=", base_damage)
	_check(receiver.max_hp == base_hp and receiver.contact_damage == base_damage, "A restores base HP and damage outside 10m")
	_check(receiver.current_hp <= receiver.max_hp, "A restoration keeps HP bounded")
	source.queue_free()
	second.queue_free()
	receiver.queue_free()
	await get_tree().process_frame


func _verify_recruit() -> void:
	var source := await _enemy("interferer_b", "recruit_room", Vector3.ZERO)
	player.position = Vector3(5.0, 0.05, 0.0)
	source.set("_target", player)
	source.set("_crt_cast", "recruit")
	source.call("_crt_release_cast")
	_check(recruit_requests == 1, "B submits one recruit request")
	_check(source.get_state_snapshot().get("last_attack_result") == "crt_recruit_reserved", "B reports successful reservation, not a guaranteed spawn")
	_check(is_equal_approx(float(source.get("_crt_recruit_cd")), CRT.RECRUIT_INTERVAL), "B starts recruit interval on release")
	_check(int(source.get("_crt_serial")) == 1, "B increments cast serial once")
	source.call("_crt_release_cast")
	_check(recruit_requests == 1, "B does not duplicate an empty cast")
	source.queue_free()
	await get_tree().process_frame


func _verify_ring() -> void:
	for index in range(3):
		var kind: String = ["interferer_a", "interferer_b", "interferer_c"][index]
		var source := await _enemy(kind, "ring_room_%d" % index, Vector3.ZERO)
		player.position = Vector3(2.0, 0.05, 0.0)
		player.current_hp = 1000
		player.damage_events = 0
		source.set("_target", player)
		source.set("_crt_cast", "ring")
		source.call("_crt_release_cast")
		_check(player.damage_events == 1, "%s ring hits immediately" % kind)
		_check(float(source.get("_crt_ring_cd")) > 0.0, "%s ring starts 10s cooldown" % kind)
		source.call("_tick_crt_ring", 1.0)
		source.call("_tick_crt_ring", 1.0)
		source.call("_tick_crt_ring", 1.0)
		_check(player.damage_events == 3, "%s ring has exactly three one-second pulses" % kind)
		_check(float(source.get("_crt_ring_elapsed")) < 0.0, "%s ring ends after 3s" % kind)
		_check(float(source.get("_crt_ring_cd")) > 6.9, "%s cooldown remains after active window" % kind)
		source.queue_free()
		await get_tree().process_frame


func _verify_support_approach() -> void:
	var source := await _enemy("interferer_a", "ring_room_0", Vector3(0.0, 0.05, 0.0))
	player.position = Vector3(0.0, 0.05, -4.5)
	player.current_hp = 1000
	player.damage_events = 0
	source.set("_target", player)
	source.transition_to("chase")
	var start_distance := source.position.distance_to(player.position)
	for step in range(150):
		await get_tree().physics_frame
		var offset := player.global_position - source.global_position
		source.call("_tick_chase", offset, offset.length(), 1.0 / 60.0)
		if source.ai_state == "telegraph":
			break
	_check(source.position.distance_to(player.position) < start_distance - 1.0, "A advances from 4.5m instead of stopping at 7m")
	_check(source.ai_state == "telegraph" and source.get("_crt_cast") == "ring", "A chooses the ring after reaching 3m")
	source.call("_crt_release_cast")
	source.transition_to("stagger", "test_interrupt_after_release")
	source.call("_tick_crt_ring", 1.0)
	_check(player.damage_events == 2, "stagger does not remove an already released ring")
	source.set_runtime_active(false)
	_check(float(source.get("_crt_ring_elapsed")) < 0.0, "room deactivation removes an active ring")
	source.queue_free()
	await get_tree().process_frame


func _verify_melee_cone() -> void:
	for kind in ["crt_lasher", "crt_orb"]:
		var source := await _enemy(kind, "melee_room", Vector3(0.0, 0.05, 0.0))
		source.rotation = Vector3.ZERO
		source.set("_target", player)
		player.current_hp = 1000
		player.damage_events = 0
		var front := Vector3.FORWARD * 1.5
		player.position = source.position + front
		source.call("_perform_attack", front, front.length())
		_check(player.damage_events == 1 and player.current_hp == 1000 - source.effective_contact_damage(), "%s hits once at ordinary 0.70 scale" % kind)
		for offset: Vector3 in [Vector3.RIGHT * 1.5, Vector3.BACK * 1.5, Vector3.FORWARD * (source.attack_range + 0.1)]:
			player.position = source.position + offset
			source.call("_perform_attack", offset, offset.length())
			_check(player.damage_events == 1, "%s rejects %s outside cone/range" % [kind, offset])
		player.position = source.position + front
		var wall := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.0, 2.0, 0.2)
		collision.shape = shape
		wall.position = source.position + Vector3(0.0, 0.9, -0.75)
		wall.add_child(collision)
		add_child(wall)
		await get_tree().physics_frame
		await get_tree().physics_frame
		source.call("_perform_attack", front, front.length())
		_check(player.damage_events == 1, "%s rejects a frontal attack through a wall" % kind)
		wall.queue_free()
		source.queue_free()
		await get_tree().process_frame


func _verify_extend_time() -> void:
	var source := await _enemy("interferer_c", "revive_room", Vector3.ZERO)
	var victim := await _enemy("crt_lasher", "revive_room", Vector3(5.0, 0.05, 0.0))
	var death_count_before := killed_events
	victim.take_damage(victim.max_hp + 1)
	_check(bool(victim.get("_crt_revive_pending")), "C reserves a lethal victim for revival")
	_check(victim.ai_state == "death_warning", "C uses death_warning as the 5s revive state")
	_check(victim.current_hp == 0, "C victim is not alive during the revive delay")
	_check(killed_events == death_count_before, "C does not emit final killed before revive resolves")
	victim.call("_process", CRT.REVIVE_TIME - 0.01)
	_check(bool(victim.get("_crt_revive_pending")), "C does not revive before 5s")
	victim.call("_process", 0.01)
	_check(not bool(victim.get("_crt_revive_pending")), "C clears pending state at 5s")
	_check(bool(victim.get("_crt_revived")), "C marks the unit as revived")
	_check(victim.current_hp == ceili(float(victim.max_hp) * CRT.REVIVE_HP_RATIO), "C restores 50% HP rounded up")
	_check(victim.ai_state == "alert", "C returns the same unit to alert state")
	_check(killed_events == death_count_before, "C revival still emits no final kill")
	source.queue_free()
	victim.queue_free()
	await get_tree().process_frame


func is_crt_room_player(room_id: String, target: Node3D) -> bool:
	return room_id in ["ring_room_0", "ring_room_1", "ring_room_2", "recruit_room"] and target == player and player.current_hp > 0


func can_crt_reserve_revive(enemy: Enemy3D) -> bool:
	return enemy.room_id == "revive_room" and enemy.enemy_kind != "boss"


func find_crt_revive_position(_enemy: Enemy3D) -> Vector3:
	return Vector3(5.5, 0.05, 0.0)


func request_crt_recruit(_source: Enemy3D, _cast_serial: int) -> bool:
	recruit_requests += 1
	return true
