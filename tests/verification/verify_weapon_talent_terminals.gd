extends Node3D

const PLAYER := preload("res://scenes/Player3D.tscn")
const TARGET := preload("res://scenes/enemies/fat_zombie03.tscn")

var _player: Player3D
var _target: Enemy3D
var _combat: WeaponTalentCombat3D
var _shots: Array[Dictionary] = []
var _checks := 0
var _failures := 0


func _ready() -> void:
	call_deferred("_verify")


func _verify() -> void:
	_player = PLAYER.instantiate() as Player3D
	_player.weapon_talents_enabled = true
	add_child(_player)
	_player.set_combat_enabled(true)
	_player.set_physics_process(false)
	_player.aim_direction = Vector3.FORWARD
	for module: String in ["cluster_pod", "field_turret", "wing_drone", "focus_twin", "focus_rotary", "focus_rail", "scatter_flare", "focus_sight", "standby_feed"]:
		var part := load("res://assets/art/weapons/weapon_3d/runtime/pea_fate/%s.tscn" % module) as PackedScene
		_check(part != null, "%s imports as a PackedScene" % module)
		if part != null:
			var view := part.instantiate() as Node3D
			_check(view.find_children("*", "MeshInstance3D", true, false).size() > 1, "%s contains model geometry" % module)
			view.free()
	await get_tree().process_frame
	await _verify_scatter()
	await _verify_focus()
	await _verify_wings()
	_verify_mixed_routes()
	_verify_solo_boss_deployment()
	print("WEAPON_TALENT_TERMINALS checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _verify_scatter() -> void:
	_equip_terminal("S", "A")
	var flare := _combat.get("_scatter_flare") as Node3D
	_check(is_instance_valid(flare) and _combat.shot_socket(_player.weapon.get_muzzle_socket()).get_parent() == flare,
		"scatter mounts a flared barrel and uses its actual muzzle socket")
	_check(_fire() and _shots.size() == 12, "S8A emits nine pellets and three shock fronts")
	_check(_count_shots(1, 3) == 3, "S8A shock fronts are penetrating derived attacks")

	_equip_terminal("S", "M")
	_place_target(4000)
	await get_tree().physics_frame
	_check(_fire(), "S8M fires a real round")
	await get_tree().create_timer(0.7).timeout
	_check(_target.current_hp < 4000 and _count_shots(1) > 0, "S8M physical impact creates follow-up fragments")
	_check(_shots.size() <= 37 and _shots.all(func(shot: Dictionary) -> bool: return shot.generation <= 2),
		"S8M respects root budget and recursion bounds")
	_remove_target()

	_equip_terminal("S", "B")
	_check(_fire() and (_combat.get("_pods") as Array).size() == 3, "S8B lays three fan pods")
	_repeat_fire(2)
	_check((_combat.get("_pods") as Array).is_empty(), "S8B third shot detonates the current pod field")
	_check((_combat.get("_tasks") as Array).size() > 0, "S8B schedules a propagation wave")


func _verify_focus() -> void:
	_equip_terminal("F", "A")
	var weapon := _player.weapon
	_check(is_instance_valid(_combat.get("_rotor")), "F8A mounts six real rotary exits")
	_check(is_instance_valid(_combat.get("_standby_feed")) and is_instance_valid(_combat.get("_focus_sight")),
		"focus uses the formal magazine and scope sockets for the standby feed and sight")
	_combat._process(weapon.reload_time + 0.01)
	var instance := _player.get_equipped_weapon_instance_for_slot(0)
	_check(instance.talent_standby_ammo == weapon.magazine_size, "F8A standby magazine fills on its own timer")
	var copies := WeaponInstance.from_item(JSON.parse_string(JSON.stringify(instance.to_item_dictionary())) as Dictionary)
	_check(copies.talent_standby_ammo == instance.talent_standby_ammo, "standby ammunition follows serialized gun identity")
	var pool_before := weapon.reserve_ammo
	weapon.current_ammo = 1
	_check(_fire() and weapon.current_ammo == weapon.magazine_size, "F8A swaps to a loaded magazine when the active feed empties")
	_check(weapon.reserve_ammo == pool_before and instance.talent_standby_ammo == 0, "swap uses the preloaded rounds without double charging")

	_equip_terminal("F", "M")
	_check(is_instance_valid(_combat.get("_rail")), "F8M mounts a dedicated rail emitter")
	_repeat_fire(10)
	_check(_count_shots(1, 24) == 1, "F8M tenth main attack powers one rail shot")
	await get_tree().create_timer(5.0).timeout
	_check(_count_shots(1, 24) == 2, "F8M releases the second shot on the same line")

	_equip_terminal("F", "B")
	weapon = _player.weapon
	_check(is_equal_approx(weapon.charge_time, 0.8), "F8B enables the specified charge time")
	weapon.try_fire(Vector3.FORWARD, _player)
	weapon._process(0.81)
	weapon._process(0.81)
	_check(int(weapon.get("_talent_stored_rounds")) == 2, "F8B stores two fully charged rounds")
	_check(weapon.release_charge() and _count_shots(0, 24) == 1, "F8B releases a penetrating full-charge projectile")
	_combat._process(0.36)
	_check(_count_shots(1, 7) >= 1, "F8B follows a fully charged shot with a delayed shot")


func _verify_wings() -> void:
	_equip_terminal("W", "A")
	_combat._process(0.04)
	_check(_unit_count("drone") == 4, "W8A assembles four drones before first fire")
	_check(_fire() and _count_shots(1) >= 8, "W8A fires multiple real muzzle paths")

	_equip_terminal("W", "M")
	_place_target(1)
	await get_tree().physics_frame
	_check(_fire(), "W8M opens with a real attack")
	await get_tree().create_timer(0.42).timeout
	_check(_unit_count("turret") >= 1 and _unit_count("turret") <= 6,
		"W8M kill creates a turret · target HP %d · hits %d · time %s · deploy %s · nodes %s" % [
			_target.current_hp if is_instance_valid(_target) else -1,
			int(_combat.get("_hit_count")), _combat.get("_clock"), _combat.get("_next_deploy"), _combat.get("_nodes"),
		])
	_remove_target()
	_place_target(4000)
	await get_tree().physics_frame
	var before := _count_shots(1)
	await get_tree().create_timer(0.75).timeout
	_check(_count_shots(1) > before, "W8M turret fires without player trigger input")
	_remove_target()

	_equip_terminal("W", "B")
	_place_target(4000)
	await get_tree().physics_frame
	await get_tree().create_timer(1.2).timeout
	_check(_unit_count("mother") == 1 and _unit_count("child") >= 1 and _unit_count("child") <= 6, "W8B assembles one mother device and bounded children")
	_check(_shots.any(func(shot: Dictionary) -> bool: return shot.homing), "W8B independent children launch a homing projectile")
	_remove_target()


func _verify_mixed_routes() -> void:
	_equip_route("S", "BMMBMAAB")
	_check(_fire() and _count_shots(1, 3) == 3, "S7A takes over the earlier shock front on the wide round")
	_shots.clear()
	_check(_fire() and _count_shots(1, 3) == 0, "S7A narrow round suppresses the superseded S6A front")

	_equip_route("F", "BBBBMAMA")
	_check(_player.weapon.charge_time == 0.0 and _fire(), "F8A rotary takes over earlier charge slots")
	_check(is_instance_valid(_combat.get("_rail")) and is_instance_valid(_combat.get("_rotor")),
		"the compatible rail mount survives the rotary terminal")

	_equip_route("F", "BABAMAAB")
	_check(is_equal_approx(_player.weapon.charge_time, 0.8), "F8B charge takes over the earlier rotary mode")
	_check(_combat.uses_spare_magazine() and _combat.charge_storage_capacity() == 2,
		"independent standby feed is retained with the sniper module")


func _verify_solo_boss_deployment() -> void:
	_equip_route("W", "AAAAAAAM")
	_place_target(80000)
	_target.enemy_kind = "boss"
	_target.room_id = "solo_deployment_fixture"
	_player.weapon.current_ammo = 80
	_check(_hit_solo_fixture(), "primary damage on the boss enters the existing hit dispatch")
	var root_attack := _combat.get("_last_attack") as WeaponTalentAttack
	_combat._record_solo_boss_hit(root_attack, _target, _target.global_position)
	_check(int(_combat.get("_solo_boss_hits")) == 1, "the same root cannot add a second boss hit")

	var escort := TARGET.instantiate() as Enemy3D
	escort.room_id = _target.room_id
	add_child(escort)
	escort.global_position = _target.global_position + Vector3.RIGHT * 4.0
	_check(_hit_solo_fixture() and int(_combat.get("_solo_boss_hits")) == 0, "a living escort invalidates solo boss progress")
	escort.queue_free()

	for _index in 19:
		if not _hit_solo_fixture():
			_check(false, "boss hits must travel through projectile damage")
			break
	_check(_unit_count("turret") == 0 and int(_combat.get("_solo_boss_hits")) == 19, "19 effective rounds do not deploy a turret")
	_check(_hit_solo_fixture() and _unit_count("turret") == 1, "the twentieth eligible main-gun hit deploys one turret")

	for _index in 20:
		_hit_solo_fixture()
	_check(_unit_count("turret") == 1 and int(_combat.get("_solo_boss_hits")) == 20, "existing pool cooldown keeps the earned deployment pending")
	var feedback: Dictionary = _target.get("_pending_talent_damage_numbers")
	_check(feedback.size() == 1 and int(feedback.get("", {}).get("amount", 0)) == 80000 - _target.current_hp,
		"same-frame talent hits combine into one damage number without changing net damage")
	_combat._process(2.01)
	_check(_hit_solo_fixture() and _unit_count("turret") == 2 and int(_combat.get("_solo_boss_hits")) == 0,
		"the first eligible hit after the shared cooldown redeems the pending deployment")
	_remove_target()


func _hit_solo_fixture() -> bool:
	var first := _shots.size()
	var previous := _target.current_hp
	if not _fire() or first >= _shots.size():
		return false
	var primary := _shots[first].projectile as Projectile3D
	primary.global_position = _target.global_position + Vector3.UP * 0.5
	primary._hit_target(_target)
	return _target.current_hp < previous


func _equip_terminal(form: String, lane: String) -> void:
	_equip_route(form, lane.repeat(WeaponTalentTree.TIERS))


func _equip_route(form: String, lanes: String) -> void:
	# Remaining projectiles from the previous terminal keep their original lane.
	_player.position.x += 40.0
	var state := WeaponTalentTree.fresh()
	for _card in WeaponTalentTree.PER_TIER:
		state = WeaponTalentTree.add_card(state)
	state = WeaponTalentTree.choose(state, form)
	for tier in range(1, lanes.length() + 1):
		for _card in WeaponTalentTree.PER_TIER:
			state = WeaponTalentTree.add_card(state)
		state = WeaponTalentTree.choose(state, "%s%d%s" % [form, tier, lanes[tier - 1]])
	var item := WeaponInstance.ensure_weapon_item(ItemRegistry.get_instance().get_item("weapon_pistol"))
	item["fate_talent"] = state
	_player.equip_weapon_item_to_slot(item, 0)
	_player.switch_weapon_slot(0)
	_combat = _player.weapon.get_node("WeaponTalentCombat3D") as WeaponTalentCombat3D
	if not _player.weapon.projectile_spawned.is_connected(_remember):
		_player.weapon.projectile_spawned.connect(_remember)
	_player.weapon.set("_cooldown", 0.0)
	_shots.clear()


func _place_target(hp: int) -> void:
	_target = TARGET.instantiate() as Enemy3D
	add_child(_target)
	_target.global_position = _player.weapon.muzzle_global_position() + Vector3(0.0, -0.48, -3.1)
	_target.max_hp = hp
	_target.current_hp = hp
	_target.set_physics_process(false)


func _remove_target() -> void:
	if is_instance_valid(_target):
		remove_child(_target)
		_target.queue_free()
	_target = null


func _fire() -> bool:
	_player.weapon.set("_cooldown", 0.0)
	return _player.weapon.try_fire(Vector3.FORWARD, _player)


func _repeat_fire(count: int) -> void:
	for index in range(count):
		_check(_fire(), "repeated primary attack %d" % (index + 1))


func _unit_count(kind: String) -> int:
	var units: Array = _combat.get("_units")
	return units.filter(func(unit: Dictionary) -> bool: return unit.kind == kind).size()


func _count_shots(generation: int, minimum_pierce := 0) -> int:
	return _shots.filter(func(shot: Dictionary) -> bool: return shot.generation == generation and shot.pierce >= minimum_pierce).size()


func _remember(projectile: Projectile3D) -> void:
	_shots.append({
		"generation": int(projectile.fate_behavior.get("generation", -1)),
		"pierce": int(projectile.fate_behavior.get("pierce_level", 0)),
		"homing": bool(projectile.fate_behavior.get("homing", false)),
		"projectile": projectile,
	})


func _check(value: bool, description: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error("WEAPON_TALENT_TERMINALS_FAIL: %s" % description)
