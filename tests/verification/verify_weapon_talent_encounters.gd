extends Node3D
## Real expedition room, actors, collisions, ammunition and projectiles. Each
## pressure fixture uses the existing host spawn port with a controlled roster.

const EXPEDITION := preload("res://scenes/ExpeditionLevel99_3D.tscn")
const FIXTURES := [
	{"id": "crowd", "kinds": ["melee_chaser", "melee_chaser", "melee_chaser", "melee_chaser", "melee_chaser", "melee_chaser"],
		"offsets": [Vector2(-2.0, -1.4), Vector2(0.0, -1.5), Vector2(2.0, -1.2), Vector2(-2.2, -3.5), Vector2(0.0, -3.8), Vector2(2.2, -3.5)],
		"routes": ["SABMAMABM", "SBMMBMMMB", "WAAMAAMAA"]},
	{"id": "armored_elite", "kinds": ["egt_gun_nut", "fat_zombie03_strong"],
		"offsets": [Vector2(-1.5, -2.0), Vector2(1.6, -2.6)],
		"routes": ["SBMAMBAAA", "FBAAABAAB"]},
	{"id": "solo_boss", "kinds": ["boss"],
		"offsets": [Vector2(0, -3.3)], "routes": ["FBABMAMAA", "WAAAABMAM"]},
	{"id": "split_targets", "kinds": ["ranged_caster", "melee_chaser", "ranged_caster"],
		"offsets": [Vector2(-4.3, -1.8), Vector2(0.0, -4.3), Vector2(4.1, -1.8)],
		"routes": ["FBAMAMAMM", "WBAABMABB"]},
]

var _checks := 0
var _failures := 0
var _shots := 0
var _main_shots := 0
var _root_counts := {}
var _depth := 0


func _ready() -> void:
	call_deferred("_verify")


func _verify() -> void:
	if OS.get_environment("SHELLSTORM_WEAPON_TALENT_ISOLATED") != "1":
		push_error("WEAPON_TALENT_ENCOUNTERS_REQUIRES_ISOLATED_USER_DIR")
		get_tree().quit(2)
		return
	if RuntimePerformanceManager != null:
		RuntimePerformanceManager.set_verification_frame_budget_override(60)
	var expedition := EXPEDITION.instantiate() as TowerDescent3D
	expedition.test_mode = true
	expedition.run_seed_override = 120700
	add_child(expedition)
	await get_tree().process_frame
	var room := (expedition.get("_room_by_id") as Dictionary).get("start") as DungeonRoom3D
	_check(room != null and expedition.is_expedition(), "pressure runs inside the production expedition entrance room")
	if room == null:
		get_tree().quit(1)
		return
	# Keep the loaded expedition layout, physics, enemy AI and combat services.
	# The fixture supplies the encounter roster and does not run scripted offers.
	expedition.set_process(false)
	expedition.force_enter_room_for_test(room.room_id)
	for fixture: Dictionary in FIXTURES:
		for route: String in fixture.routes:
			await _run_fixture(expedition, room, fixture, route)
	expedition.queue_free()
	await get_tree().process_frame
	print("WEAPON_TALENT_ENCOUNTERS checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _run_fixture(expedition: TowerDescent3D, room: DungeonRoom3D, fixture: Dictionary, route: String) -> void:
	var label := "%s/%s" % [fixture.id, route]
	var player := expedition.player
	player.weapon_talents_enabled = true
	player.global_position = room.global_position + Vector3(0, 0.10, 4.6)
	player.max_hp = 20000
	player.current_hp = 20000
	player.set_physics_process(false)
	player.set_combat_enabled(true)
	player.aim_direction = Vector3.FORWARD
	var actors := _spawn_fixture(expedition, room, fixture)
	_check(actors.size() == fixture.kinds.size(), label + " spawns the controlled roster through the host")
	if actors.is_empty() or not _equip_route(player, route):
		_cleanup_fixture(expedition, room, actors)
		return
	await get_tree().physics_frame
	await get_tree().process_frame
	var weapon := player.weapon
	var combat := weapon.get_node_or_null("WeaponTalentCombat3D") as WeaponTalentCombat3D
	if combat == null:
		_check(false, label + " assembles the talent combat owner")
		_cleanup_fixture(expedition, room, actors)
		return
	_shots = 0
	_main_shots = 0
	_root_counts.clear()
	_depth = 0
	weapon.projectile_spawned.connect(_on_projectile_spawned)
	var total_hp := _remaining_hp(actors)
	var started := Time.get_ticks_usec()
	var slowest_frame := 0.0
	var frame_count := 0
	var max_units := 0
	var max_pods := 0
	var max_tasks := 0
	var elapsed := 0.0
	while elapsed < 3.6 and _remaining_hp(actors) > 0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		elapsed += dt
		frame_count += 1
		slowest_frame = maxf(slowest_frame, dt)
		var enemy := _closest_actor(actors, weapon.muzzle_global_position())
		if enemy == null:
			break
		var muzzle := weapon.muzzle_global_position()
		var aim := muzzle.direction_to(enemy.global_position + Vector3.UP * 0.6)
		player.aim_direction = aim
		if weapon.charge_time > 0.0 and float(weapon.get_snapshot().get("charge_ratio", 0.0)) >= 0.999:
			weapon.release_charge()
		else:
			weapon.try_fire(aim, player)
		max_pods = maxi(max_pods, (combat.get("_pods") as Array).size())
		max_units = maxi(max_units, (combat.get("_units") as Array).size())
		max_tasks = maxi(max_tasks, (combat.get("_tasks") as Array).size())
	var damage := total_hp - _remaining_hp(actors)
	_check(_main_shots > 0 and damage > 0, label + " produces real projectile hits on registered actors")
	_check(_depth <= 2 and _root_counts.values().all(func(count: int) -> bool: return count <= 32), label + " bounds derived projectile lineage")
	_check(max_units <= 11 and max_pods <= 18 and max_tasks <= 64, label + " bounds active units, charges and scheduled attacks")
	_check(weapon.current_ammo >= 0 and weapon.current_ammo <= weapon.magazine_size, label + " keeps ammo inside the loaded magazine")
	print("WEAPON_TALENT_ENCOUNTER %s" % JSON.stringify({
		"fixture": fixture.id, "route": route, "damage": damage, "shots": _shots, "main_projectiles": _main_shots,
		"max_units": max_units, "max_pods": max_pods, "max_tasks": max_tasks, "frames": frame_count,
		"wall_ms": (Time.get_ticks_usec() - started) / 1000.0, "slowest_process_step_ms": slowest_frame * 1000.0,
		"renderer": DisplayServer.get_name(),
	}))
	weapon.projectile_spawned.disconnect(_on_projectile_spawned)
	_cleanup_fixture(expedition, room, actors)
	await get_tree().process_frame


func _spawn_fixture(expedition: TowerDescent3D, room: DungeonRoom3D, fixture: Dictionary) -> Array[Enemy3D]:
	var configs: Array[Dictionary] = []
	var positions: Array = []
	for index in fixture.kinds.size():
		var kind: String = fixture.kinds[index]
		var extra := {"boss_content_id": "boss_monitor002"} if kind == "boss" else {}
		var config := expedition._monster_injector.generate_box_enemy(kind, 6, 1, extra)
		if config.is_empty():
			continue
		config["persistent_id"] = "weapon_pressure:%s:%d" % [fixture.id, index]
		config["counts_for_room_clear"] = false
		if fixture.id == "armored_elite":
			config["is_elite"] = true
		var offset: Vector2 = fixture.offsets[index]
		positions.append(room.global_position + Vector3(offset.x, 0.10, offset.y))
		configs.append(config)
	expedition._spawn_enemy_batch(room, configs, true, false, positions)
	var result: Array[Enemy3D] = []
	for actor: Enemy3D in expedition.get("_enemy_nodes_by_room").get(room.room_id, []):
		if actor.get_persistent_id().begins_with("weapon_pressure:"):
			result.append(actor)
	return result


func _cleanup_fixture(expedition: TowerDescent3D, room: DungeonRoom3D, actors: Array[Enemy3D]) -> void:
	var room_actors: Array = expedition.get("_enemy_nodes_by_room").get(room.room_id, [])
	for actor in actors:
		room_actors.erase(actor)
		if is_instance_valid(actor):
			actor.queue_free()
	for pool: Node in get_tree().get_nodes_in_group("projectile_pool_3d"):
		for child in pool.get_children():
			if child is Projectile3D:
				child._retire()
	for child in get_children():
		if child is Projectile3D:
			child._retire()
	FateCardGameBridge.reset_run_state()


func _equip_route(player: Player3D, route: String) -> bool:
	var pistol := WeaponInstance.ensure_weapon_item(ItemRegistry.get_instance().get_item("weapon_pistol"))
	var result := player.equip_weapon_item_to_slot(pistol, 0)
	if not result.get("success", false):
		_check(false, route + " equips the production pistol")
		return false
	player.switch_weapon_slot(0)
	player.set_weapon_holstered(false)
	FateCardGameBridge.set_player(player)
	var id := player.get_equipped_weapon_instance_id_for_slot(0)
	if not _install_five_cards(route) or not player.choose_weapon_talent(0, id, route[0]):
		_check(false, route + " selects form at five installed cards")
		return false
	for tier in range(1, WeaponTalentTree.TOTAL_CHOICES):
		if not _install_five_cards(route):
			return false
		if not player.choose_weapon_talent(0, id, "%s%d%s" % [route[0], tier, route[tier]]):
			_check(false, route + " selects the branch the real card counter unlocks")
			return false
	return true


func _install_five_cards(route: String) -> bool:
	for _card in WeaponTalentTree.PER_TIER:
		# Reapply an idempotent original card so the stress fixture does not
		# accidentally compound 45 attack-rate/damage modifiers.
		var applied := FateCardGameBridge.apply_card_instance(FateCardPresets.get_by_card_id("fate_bounce_bullet"))
		if not applied.get("success", false):
			_check(false, route + " applies an original card through FateCardGameBridge")
			return false
	return true


func _remaining_hp(actors: Array[Enemy3D]) -> int:
	var total := 0
	for actor in actors:
		if is_instance_valid(actor):
			total += actor.current_hp
	return total


func _closest_actor(actors: Array[Enemy3D], at: Vector3) -> Enemy3D:
	var closest: Enemy3D
	var distance := INF
	for actor in actors:
		if not is_instance_valid(actor) or actor.current_hp <= 0:
			continue
		var squared := at.distance_squared_to(actor.global_position)
		if squared < distance:
			distance = squared
			closest = actor
	return closest


func _on_projectile_spawned(projectile: Projectile3D) -> void:
	_shots += 1
	var generation := int(projectile.fate_behavior.get("generation", 0))
	_depth = maxi(_depth, generation)
	if generation == 0:
		_main_shots += 1
		return
	var root := str(projectile.fate_behavior.get("root_attack_id", ""))
	_root_counts[root] = int(_root_counts.get(root, 0)) + 1


func _check(value: bool, description: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error("WEAPON_TALENT_ENCOUNTERS_FAIL: " + description)
