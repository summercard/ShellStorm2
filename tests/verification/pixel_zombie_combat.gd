extends "res://tests/verification/verify_enemy_attack_stance.gd"
## Exercise the real AI and pixel bones on the same fixed tick, even in headless mode.
const DT := 1.0 / 60.0
var kills := 0


func _ready() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0., 18., 10.)
	camera.look_at(Vector3(0., .7, 0.))
	camera.current = true
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 0.4, 30)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.2
	add_child(ground)
	await get_tree().physics_frame
	var listener := _enemy("melee_chaser")
	if listener.avatar._pixel == null or listener.avatar._pixel.rig == null:
		push_error("melee_chaser missing six-piece pixel rig")
		get_tree().quit(1)
		return
	# No player exists in this first case. An audible position alone isn't discovery.
	check(MonsterAIManager.broadcast_sound_stimulus(Vector3.RIGHT, 5.) > 0, "sound failed to reach enemy")
	MonsterAIManager.force_refresh_enemy(listener)
	for frame in 10:
		_tick(listener)
		check(is_zero_approx(listener.avatar._pixel.rig.notice), "sound alone caused a discovery pose")
	check(listener.ai_state == "alert" and not listener._startup_active, "sound did not yield a plain alert")
	listener.queue_free()
	await get_tree().process_frame

	target = Target.new()
	target.add_to_group("player_3d")
	add_child(target)
	for dodge in [false, true]:
		var enemy := _enemy("melee_chaser")
		target.position = Vector3(0, 0.05, -enemy.attack_range * 0.85)
		_bind(enemy)
		# Resolve the final profile height before retaining a pointer to the rig.
		_sample(enemy)
		_swing(enemy, dodge)
		if dodge:
			_damage(enemy)
		else:
			enemy.queue_free()
		await get_tree().process_frame

	var pool := get_tree().get_first_node_in_group("vfx_pool_3d") as VfxPool3D
	if pool != null:
		pool.clear_all()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("PIXEL_ZOMBIE_COMBAT_OK checks=", checks, " hits=", target.damage_events, " kills=", kills)
	get_tree().quit(0 if failures.is_empty() else 1)


func _sample(enemy: Enemy3D) -> void:
	enemy._sync_ordinary_body(DT)
	enemy.avatar._process(DT)
	enemy.avatar._pixel._process(DT)


func _tick(enemy: Enemy3D) -> void:
	_step(enemy, DT)
	_sample(enemy)


func _swing(enemy: Enemy3D, dodge: bool) -> void:
	var model := enemy.avatar._pixel
	var rig := model.rig
	var hits := target.damage_events
	var notice_peak := 0.
	var windup_peak := 0.
	var clipped := false
	var raised_hand := Vector3.ZERO
	var origin := _flat(enemy.position)
	for frame in 130:
		_tick(enemy)
		if enemy._startup_active and enemy._roar_icon_fired:
			notice_peak = maxf(notice_peak, rig.notice)
		if enemy.ai_state == "telegraph" and rig.windup > windup_peak:
			windup_peak = rig.windup
			raised_hand = model.bones.get_bone_pose(4) * rig.centers[4]
		if not dodge and not clipped and rig.windup > .65:
			var age := enemy._state_time
			enemy.take_damage(1, false, Vector3.RIGHT, 0., false)
			check(enemy.ai_state == "telegraph" and is_equal_approx(enemy._state_time, age),
					"non-interrupting hit changed attack timing")
			check(is_zero_approx(rig.hit_age), "protected windup suppressed the hit response")
			clipped = true
		if enemy.ai_state == "attack":
			break
	check(dodge or clipped, "windup hit was not exercised")
	check(model.rig == rig, "rig rebound during the swing")
	check(notice_peak > .5 and is_zero_approx(rig.notice), "confirmed discovery missing or stuck")
	check(windup_peak > .5 and enemy.ai_state == "attack", "windup did not reach the attack tick")
	check(target.damage_events == hits, "damage occurred before the strike")
	if dodge:
		target.position.z = -enemy.attack_range - .30
	_tick(enemy)
	var result := "miss" if dodge else "hit"
	check(enemy.ai_state == "recovery" and enemy._last_attack_result == result, "expected " + result)
	check(rig.strike > .7 and is_zero_approx(rig.windup), "strike did not coincide with " + result)
	var extended_hand := model.bones.get_bone_pose(4) * rig.centers[4]
	check(raised_hand.distance_to(extended_hand) > 3. * rig.unit, "no independent hand movement")
	for frame in 40:
		_tick(enemy)
		if enemy.ai_state != "recovery":
			break
	check(enemy.ai_state == "chase" and is_zero_approx(rig.strike), "strike outlasted recovery")
	check(_flat(enemy.position).distance_to(origin) < .05, "swing changed world position")
	check(target.damage_events == hits + (0 if dodge else 1), "wrong damage count for " + result)


func _damage(enemy: Enemy3D) -> void:
	var model := enemy.avatar._pixel
	var rig := model.rig
	enemy.avatar.flash_hit()
	_sample(enemy)
	check(rig.hit_age >= .28, "cosmetic flash incorrectly triggered physical hit")
	var hp := enemy.current_hp
	var head := Vector3.ZERO
	for direction in [Vector3.RIGHT, Vector3.LEFT]:
		enemy.take_damage(1, false, direction, 0., false)
		check(is_zero_approx(rig.hit_age), "damage failed to start or restart reaction")
		for frame in 5:
			_sample(enemy)
		var next_head := model.bones.get_bone_pose(1) * rig.centers[1]
		if direction == Vector3.LEFT:
			check(head.x - next_head.x > 3. * rig.unit, "head recoil ignored hit direction")
		head = next_head
	check(enemy.current_hp == hp - 2 and enemy.ai_state == "chase", "light hits interrupted gameplay")
	for frame in 20:
		_sample(enemy)
	check(rig.hit_age >= .28, "reaction failed to settle")
	enemy.take_damage(1, false, Vector3.LEFT, .85, true)
	_sample(enemy)
	check(enemy.ai_state == "stagger" and rig.hit_age < .1, "stagger missing or hit pose lost")
	check(is_zero_approx(rig.strike) and is_zero_approx(rig.windup), "stale attack during stagger")
	enemy.killed.connect(func(_victim: Enemy3D, _loot: Dictionary): kills += 1)
	enemy.take_damage(enemy.current_hp, false, Vector3.LEFT)
	var debris := get_node_or_null("PixelZombieDebris")
	check(kills == 1 and debris != null, "lethal hit failed to settle and scatter once")
