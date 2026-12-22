extends Node3D
## AI 完整契约：统一记忆、房间/楼层目标合法性、有限告警、攻击令牌、
## 30怪错峰/空间注册，以及 Boss 技能袋确定性。

const ENEMY_SCENE: PackedScene = preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/Player3D.tscn")


func _ready() -> void:
	var failures: Array[String] = []
	GameplaySpatialRegistry3D.clear_runtime_records()
	var player := PLAYER_SCENE.instantiate() as Player3D
	player.start_with_weapon = false
	player.position = Vector3.ZERO
	add_child(player)
	await get_tree().process_frame
	player.set_physics_process(false)

	var pursuit_only := OS.get_cmdline_user_args().has("--extended-pursuit-only")
	await _verify_extended_pursuit(player, failures)
	if not pursuit_only:
		_verify_decision_cache_ownership(failures)
		await _verify_memory_legality_and_alert(player, failures)
		await _verify_target_hysteresis(player, failures)
		await _verify_attack_tokens(player, failures)
		await _verify_thirty_enemy_registry(failures)
		await _verify_boss_skill_bag(failures)

	player.queue_free()
	await get_tree().process_frame
	if failures.is_empty():
		var manager := MonsterAIManager.get_manager_snapshot()
		print("MONSTER_AI_SYSTEM_COMPLETE_OK: memory/legality/hysteresis/alert/tokens/30-enemy registry/boss bag pass snapshot=%s" % manager)
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


func _verify_decision_cache_ownership(failures: Array[String]) -> void:
	var enemy := _make_enemy("melee_chaser", Vector3(100, 0, 0), "cache_ownership", 0)
	var first := MonsterAIManager.evaluate_enemy_read_only(enemy, true)
	var cached := MonsterAIManager.evaluate_enemy_read_only(enemy)
	var owned := MonsterAIManager.evaluate_enemy(enemy)
	owned["awareness"] = "caller_mutation"
	if not first.is_read_only() or not cached.is_read_only() or not is_same(first, cached) or cached["awareness"] == "caller_mutation":
		failures.append("Decision cache ownership or snapshot isolation failed")
	enemy.global_position = Vector3(170, 0, 0)
	var moved := MonsterAIManager.evaluate_physics_decision(enemy)
	var kinds: Array[String] = [GameplaySpatialRegistry3D.KIND_ENEMY]
	if not is_same(cached, moved) or not enemy in GameplaySpatialRegistry3D.query_radius(enemy.global_position, 1.0, kinds):
		failures.append("Cached physics decisions must still move the enemy to its current spatial bucket")
	enemy.global_position = Vector3(240, 0, 0)
	MonsterAIManager.evaluate_enemy_read_only(enemy, true)
	if not enemy in GameplaySpatialRegistry3D.query_radius(enemy.global_position, 1.0, kinds):
		failures.append("A forced decision outside the physics loop must refresh spatial membership")
	enemy.queue_free()


func _verify_target_hysteresis(player: Player3D, failures: Array[String]) -> void:
	player.position = Vector3(0, 0, -12.5)
	var enemy := _make_enemy("melee_chaser", Vector3.ZERO, "hysteresis", 0)
	enemy.look_at(player.global_position + Vector3.UP * 0.7, Vector3.UP)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2, -5)
	lamp.omni_range = 20.0
	lamp.light_energy = 5.0
	lamp.add_to_group(EnemyIllumination3D.LOCAL_LIGHT_GROUP)
	lamp.set_meta("gameplay_light_kind", "omni")
	add_child(lamp)
	GameplaySpatialRegistry3D.register_node(lamp, GameplaySpatialRegistry3D.KIND_LOCAL_LIGHT)
	await get_tree().physics_frame
	enemy.force_refresh_illumination()
	var first := MonsterAIManager.force_refresh_enemy(enemy)
	var challenger := PLAYER_SCENE.instantiate() as Player3D
	challenger.start_with_weapon = false
	challenger.position = Vector3(0.4, 0, -11.8)
	add_child(challenger)
	await get_tree().process_frame
	challenger.set_physics_process(false)
	var held := MonsterAIManager.force_refresh_enemy(enemy)
	challenger.position = Vector3(0.2, 0, -1.0)
	var switched := MonsterAIManager.force_refresh_enemy(enemy)
	if (
		int(first.get("target_instance_id", 0)) != player.get_instance_id()
		or int(held.get("target_instance_id", 0)) != player.get_instance_id()
		or str(held.get("reason_code", "")) != "target_lock_hysteresis"
		or int(switched.get("target_instance_id", 0)) != challenger.get_instance_id()
	):
		failures.append("15%% target-switch hysteresis is not stable: %s / %s / %s" % [first, held, switched])
	for node in [enemy, lamp, challenger]:
		node.queue_free()
	await get_tree().process_frame
	player.position = Vector3.ZERO


func _verify_memory_legality_and_alert(player: Player3D, failures: Array[String]) -> void:
	var source := _make_enemy("melee_chaser", Vector3(0, 0, -6), "room_a", 0)
	var ally := _make_enemy("shielded", Vector3(3, 0, -5), "room_a", 1)
	var other_room := _make_enemy("melee_chaser", Vector3(4, 0, -5), "room_b", 2)
	await get_tree().physics_frame
	source.look_at(player.global_position + Vector3.UP * 0.7, Vector3.UP)
	var visual := MonsterAIManager.force_refresh_enemy(source)
	var ally_decision := MonsterAIManager.force_refresh_enemy(ally)
	var other_decision := MonsterAIManager.force_refresh_enemy(other_room)
	var source_snapshot := MonsterAIManager.get_enemy_snapshot(source)
	if (
		str(visual.get("reason_code", "")) != "highest_threat_visible"
		or float(visual.get("threat_score", 0.0)) <= 0.0
		or (source_snapshot.get("memory", []) as Array).is_empty()
	):
		failures.append("Visual decision lacks threat reason code or unified stimulus memory: %s" % visual)
	if str(ally_decision.get("awareness", "")) != "ally_alert" or int(ally_decision.get("target_instance_id", -1)) != 0:
		failures.append("Limited ally alert did not share only a position: %s" % ally_decision)
	if str(other_decision.get("awareness", "")) == "ally_alert":
		failures.append("Ally alert crossed the room boundary")

	source.notify_attacked_by(player)
	var damage := MonsterAIManager.force_refresh_enemy(source)
	if str(damage.get("reason_code", "")) != "damage_target_locked":
		failures.append("Damage aggro did not take deterministic priority: %s" % damage)
	player.position.y = 9.0
	var illegal := MonsterAIManager.force_refresh_enemy(source)
	if int(illegal.get("target_instance_id", 0)) != 0 or str(illegal.get("awareness", "")) in ["damage_contact", "visual_contact"]:
		failures.append("Cross-floor player remained a legal combat target: %s" % illegal)
	player.position = Vector3.ZERO
	for enemy in [source, ally, other_room]:
		enemy.queue_free()
	await get_tree().process_frame


func _pursuit_check(condition: bool, label: String, failures: Array[String]) -> void:
	print("PURSUIT_CHECK ", "ok " if condition else "fail ", label)
	if not condition:
		failures.append(label)


func _pursuit_wall(point: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	body.add_child(shape)
	body.position = point
	add_child(body)
	return body


func _pursuit_unit(kind: String, point: Vector3, room: String) -> Enemy3D:
	var enemy := _make_enemy(kind, point, room, 0)
	enemy.enemy_data["monster_ai"] = Floor97Encounter3D.CORRIDOR_AI.duplicate(true)
	enemy.set_physics_process(false)
	enemy.rotation.y = PI
	return enemy


func _verify_extended_pursuit(player: Player3D, failures: Array[String]) -> void:
	const ROOM := "extended_pursuit_fixture"
	var player_id := player.get_instance_id()
	var flashlight := player.get_node_or_null("PlayerFlashlight3D") as PlayerFlashlight3D
	if flashlight != null:
		flashlight.set_light_enabled(false)
	var source := _pursuit_unit("melee_chaser", Vector3.ZERO, ROOM)
	var near := _pursuit_unit("melee_chaser", Vector3(0, 0, 5), ROOM)
	var chain := _pursuit_unit("melee_chaser", Vector3(0, 0, 9.9), ROOM)
	var far := _pursuit_unit("melee_chaser", Vector3(0, 0, 15.1), ROOM)
	var near_player := _pursuit_unit("melee_chaser", Vector3(3, 0, -10), ROOM)
	var other := _pursuit_unit("melee_chaser", Vector3(-3, 0, 0), "other_room")
	var held := _pursuit_unit("melee_chaser", Vector3(-3, 0, 2), ROOM)
	var crt := _pursuit_unit("crt_shooter", Vector3(-4, 0, -1), ROOM)
	var blocked := _pursuit_unit("melee_chaser", Vector3(4, 0, 0), ROOM)
	var barrier := _pursuit_wall(Vector3(2, 1.5, 0), Vector3(0.3, 3, 1.5))
	var units: Array[Enemy3D] = [source, near, chain, far, near_player, other, held, crt, blocked]
	held.set_runtime_active(false, true, true)
	source.rotation.y = 0.0
	player.position = Vector3(0, 0, -28)
	await get_tree().physics_frame
	for unit in units:
		unit.force_refresh_illumination()
	var initial := MonsterAIManager.force_refresh_enemy(source)
	_pursuit_check(int(initial.get("target_instance_id", 0)) == 0, "未接战不使用42m追击视距", failures)
	player.position.z = -12.0
	await get_tree().physics_frame
	var seen := MonsterAIManager.force_refresh_enemy(source)
	var original := MonsterAIManager.get_enemy_snapshot(source)
	_pursuit_check(str(seen.get("awareness")) == "visual_contact" and int(seen.get("target_instance_id", 0)) == player_id
		and int(original.get("pursuit_target_instance_id", 0)) == player_id, "黑暗12m首次发现并建立追击锁", failures)
	_pursuit_check(int(original.get("pursuit_until_msec", -1)) - int(original.get("pursuit_contact_msec", 0)) == 20000, "有限记忆精确20秒", failures)
	_pursuit_check(int(MonsterAIManager.get_enemy_snapshot(near).get("pursuit_target_instance_id", 0)) == player_id, "怪物自身半径正好5m的背向同伴接战", failures)
	_pursuit_check(int(MonsterAIManager.get_enemy_snapshot(chain).get("pursuit_target_instance_id", 0)) == 0, "超过第一只怪5m没有直接广播", failures)
	for rejected in [far, near_player, other, held, crt, blocked]:
		_pursuit_check(int(MonsterAIManager.get_enemy_snapshot(rejected).get("pursuit_target_instance_id", 0)) == 0,
			"未收到强告警：%s 位置=%s 房=%s" % [rejected.enemy_kind, rejected.position, rejected.room_id], failures)
	_pursuit_check(str(crt.get_state_snapshot().get("crt_power_phase")) == "off" and not held.is_runtime_ai_active(), "CRT和未入房门闩没有抢跑", failures)
	var near_decision := MonsterAIManager.force_refresh_enemy(near)
	_pursuit_check(str(near_decision.get("awareness")) == "pursuit_contact" and int(near_decision.get("target_instance_id", 0)) == player_id, "5m同伴不用重新满足初始视锥即可追击", failures)
	var chain_decision := MonsterAIManager.force_refresh_enemy(chain)
	_pursuit_check(int(chain_decision.get("target_instance_id", 0)) == player_id and int(MonsterAIManager.get_enemy_snapshot(far).get("pursuit_target_instance_id", 0)) == 0,
		"逐只接力但链末仍有5m边界", failures)
	player.position.z = -33.0
	await get_tree().physics_frame
	var long_contact := MonsterAIManager.force_refresh_enemy(source)
	_pursuit_check(str(long_contact.get("awareness")) == "pursuit_contact" and int(long_contact.get("target_instance_id", 0)) == player_id,
		"已接战后33m仍有真实目标", failures)
	MonsterAIManager.force_refresh_enemy(near)
	var outside_range := MonsterAIManager.force_refresh_enemy(chain)
	_pursuit_check(str(outside_range.get("awareness")) == "pursuit_memory" and int(outside_range.get("target_instance_id", -1)) == 0,
		"追击超过42m只保留确认点", failures)
	var cover := _pursuit_wall(Vector3(0, 1.5, -7), Vector3(20, 3, 0.4))
	await get_tree().physics_frame
	var last := MonsterAIManager.get_enemy_snapshot(source)
	var memory := MonsterAIManager.force_refresh_enemy(source)
	_pursuit_check(str(memory.get("awareness")) == "pursuit_memory" and int(memory.get("target_instance_id", -1)) == 0
		and memory.get("stimulus_position") == last.get("pursuit_position"), "墙后只调查最后可信位置", failures)
	var deadline_ceiling := 0
	for unit in [source, near, chain]:
		deadline_ceiling = maxi(deadline_ceiling, int(MonsterAIManager.get_enemy_snapshot(unit).get("pursuit_until_msec", 0)))
	player.position.z = -35.0
	await get_tree().create_timer(0.56).timeout
	for unit in [source, near, chain, source]:
		MonsterAIManager.force_refresh_enemy(unit)
		_pursuit_check(int(MonsterAIManager.get_enemy_snapshot(unit).get("pursuit_until_msec", 0)) <= deadline_ceiling,
			"遮挡后接力不续写凭空证据", failures)
	_pursuit_check(MonsterAIManager.get_enemy_snapshot(source).get("pursuit_position") != player.position,
		"墙后移动不泄露新坐标", failures)
	# Advance only the fixture's existing record beyond its deadline; no real 20s wait.
	var records := MonsterAIManager.get("_records") as Dictionary
	var record := records[source.get_instance_id()] as Dictionary
	var now := Time.get_ticks_msec()
	record["pursuit_until_msec"] = now - 1
	record["pursuit_contact_msec"] = now - 20001
	record["last_contact_msec"] = now - 20001
	record["next_update_msec"] = now + 1000
	var expired := MonsterAIManager.evaluate_enemy(source)
	_pursuit_check(int(expired.get("target_instance_id", -1)) == 0 and not bool(expired.get("pursuit_active", false))
		and int(MonsterAIManager.get_enemy_snapshot(source).get("pursuit_target_instance_id", -1)) == 0, "到期立即清除缓存追击", failures)
	near.set_runtime_active(false, true, true)
	_pursuit_check(int(MonsterAIManager.get_enemy_snapshot(near).get("pursuit_target_instance_id", -1)) == 0, "休眠清除短期目标记录", failures)
	player.position.y = 9.0
	var illegal := MonsterAIManager.force_refresh_enemy(chain)
	_pursuit_check(int(illegal.get("target_instance_id", -1)) == 0 and int(MonsterAIManager.get_enemy_snapshot(chain).get("pursuit_target_instance_id", -1)) == 0,
		"换层不能继续保留锁", failures)
	for node in units:
		node.queue_free()
	cover.queue_free()
	barrier.queue_free()
	await get_tree().process_frame
	player.position = Vector3.ZERO


func _verify_attack_tokens(player: Player3D, failures: Array[String]) -> void:
	var enemies: Array[Enemy3D] = []
	for index in range(6):
		# 同一目标的并发上限与同房出手间隔是两条规则，每个申请者使用独立房间。
		enemies.append(_make_enemy("melee_chaser", Vector3(20 + index, 0, 20), "tokens_%d" % index, index))
	var peer := _make_enemy("melee_chaser", Vector3(26, 0, 20), "tokens_0", 6)
	await get_tree().process_frame
	var melee_granted := 0
	var ranged_granted := 0
	for index in range(3):
		melee_granted += 1 if MonsterAIManager.request_attack_token(enemies[index], player, "melee") else 0
		# 此时远程名额全空，只有房间间隔能拦下同房的第二只怪。
		if index == 0 and MonsterAIManager.request_attack_token(peer, player, "ranged"):
			failures.append("Room attack interval allowed simultaneous melee and ranged attacks")
		ranged_granted += 1 if MonsterAIManager.request_attack_token(enemies[index + 3], player, "ranged") else 0
	if melee_granted != 2 or ranged_granted != 2:
		failures.append("Attack token budget is not exactly 2 melee + 2 ranged: %d/%d" % [melee_granted, ranged_granted])
	MonsterAIManager.release_attack_token(enemies[0])
	if not MonsterAIManager.request_attack_token(enemies[2], player, "melee"):
		failures.append("Released melee token was not reusable")
	peer.queue_free()
	for enemy in enemies:
		enemy.queue_free()
	await get_tree().process_frame


func _verify_thirty_enemy_registry(failures: Array[String]) -> void:
	var enemies: Array[Enemy3D] = []
	for index in range(30):
		var enemy := _make_enemy(
			"ranged_caster" if index % 3 == 0 else "melee_chaser",
			Vector3(80 + float(index % 6) * 2.0, 0, 80 + float(index / 6) * 2.0),
			"stress_room",
			index
		)
		if PlayerVision3D.TARGET_VISIBILITY_ENABLED:
			if enemy.visible:
				failures.append("A newly registered far enemy was visible before the vision query admitted it")
		elif not enemy.visible:
			failures.append("目标显隐总闸关闭后，新注册的敌人不应被视野系统默认隐藏")
		enemy.set_runtime_active(false, true)
		enemies.append(enemy)
	await get_tree().process_frame
	var before := MonsterAIManager.get_manager_snapshot()
	var registry := before.get("spatial_registry", {}) as Dictionary
	if int((registry.get("by_room", {}) as Dictionary).get("stress_room", 0)) != 30:
		failures.append("Spatial registry does not hold exactly 30 stress enemies: %s" % registry)
	for enemy in enemies:
		MonsterAIManager.evaluate_enemy(enemy)
	for enemy in enemies:
		MonsterAIManager.evaluate_enemy(enemy)
	var after := MonsterAIManager.get_manager_snapshot()
	if int(after.get("cache_hit_count", 0)) <= int(before.get("cache_hit_count", 0)):
		failures.append("110ms AI update budget did not serve cached decisions")
	for enemy in enemies:
		enemy.queue_free()
	await get_tree().process_frame
	GameplaySpatialRegistry3D.prune_stale()
	var final_registry := GameplaySpatialRegistry3D.get_snapshot()
	if int((final_registry.get("by_room", {}) as Dictionary).get("stress_room", 0)) != 0:
		failures.append("Freed stress enemies remained in the spatial registry: %s" % final_registry)


func _verify_boss_skill_bag(failures: Array[String]) -> void:
	var boss := _make_enemy("boss", Vector3(140, 0, 140), "boss_room", 0)
	boss.configure_from_enemy_data({"enemy_type": "boss", "floor": 5, "spawn_index": 0})
	boss.boss_phase = 2
	var sequence: Array[String] = []
	for _index in range(4):
		sequence.append(str(boss.call("_next_boss_skill")))
	for index in range(1, sequence.size()):
		if sequence[index] == sequence[index - 1] and sequence[index] in ["burst", "summon"]:
			failures.append("Boss skill bag repeated a high-pressure skill: %s" % sequence)
	boss.queue_free()
	await get_tree().process_frame


func _make_enemy(kind: String, world_position: Vector3, room_id: String, spawn_index: int) -> Enemy3D:
	var enemy := ENEMY_SCENE.instantiate() as Enemy3D
	enemy.enemy_kind = kind
	enemy.room_id = room_id
	enemy.enemy_data = {"spawn_index": spawn_index, "floor": 1}
	enemy.position = world_position
	add_child(enemy)
	return enemy
