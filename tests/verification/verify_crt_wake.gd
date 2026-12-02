extends Node3D

const ENEMY := preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const KINDS := ["crt_lasher", "crt_shooter", "crt_orb", "interferer_a", "interferer_b", "interferer_c"]
var player: WakeTarget
var current_room := "crt_probe"
var failures: Array[String] = []
var checks := 0

class WakeTarget extends Node3D:
	var current_hp := 1000

func _ready() -> void:
	call_deferred("_verify")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func is_crt_room_player(room_id: String, target: Node3D) -> bool:
	return room_id == current_room and target == player and player.current_hp > 0

func spawn(kind: String, id: String) -> Enemy3D:
	var cfg := MonsterInjector.new().generate_box_enemy(kind, 1, 1)
	check(str(cfg.get("enemy_type", "")) == kind, "%s explicit kind" % kind)
	cfg["persistent_id"] = id
	var unit := ENEMY.instantiate() as Enemy3D
	unit.room_id = "crt_probe"
	unit.stage_configure_after_ready()
	add_child(unit)
	unit.configure_from_enemy_data(cfg)
	unit.set_physics_process(false)
	return unit

func phase(unit: Enemy3D) -> String:
	return str(unit.get_state_snapshot().get("crt_power_phase", ""))

func _verify_active_actions(unit: Enemy3D, kind: String) -> void:
	var visual := unit.avatar
	var anim := visual.get("_crt_animation") as AnimationPlayer
	if anim == null or not anim.has_animation(&"crt_move"):
		check(false, "%s has imported locomotion" % kind)
		return
	var old_position := unit.position
	if kind.begins_with("interferer_"):
		var model := visual.get("_crt_visual") as Node3D
		var monitors := model.find_children("Monitor_*", "Node3D", true, false)
		check(monitors.size() == 6, "%s keeps six distinct monitors" % kind)
		anim.play(&"crt_boot")
		anim.advance(0.0)
		anim.seek(anim.get_animation(&"crt_boot").length, true, true)
		var standing := PackedVector3Array()
		for monitor in monitors:
			standing.append((monitor as Node3D).position)
		visual.sync_presentation("idle", 0.0, 0.0, 0.5, 0.3, 2.0, 0.1)
		var max_shift := 0.0
		for i in monitors.size():
			max_shift = maxf(max_shift, (monitors[i] as Node3D).position.distance_to(standing[i]))
		check(max_shift < 0.02, "%s idle keeps the boot-end monitor positions" % kind)
	visual.sync_presentation("idle", 0.1, 0.0, 0.5, 0.3, 2.0, 0.1)
	check(visual.get_crt_clip() == &"crt_idle", "%s plays imported idle" % kind)
	visual.sync_presentation("chase", 0.1, 1.75, 0.5, 0.3, 2.0, 0.1)
	var time := anim.current_animation_position
	visual.sync_presentation("chase", 0.2, 1.75, 0.5, 0.3, 2.0, 0.1)
	check(visual.get_crt_clip() == &"crt_move" and anim.current_animation_position > time, "%s moves and advances authored gait" % kind)
	var move_clip := anim.get_animation(&"crt_move")
	var has_deformation := false
	for index in move_clip.get_track_count():
		if move_clip.track_get_type(index) == Animation.TYPE_BLEND_SHAPE and move_clip.track_get_key_count(index) > 1:
			var node := anim.get_node(anim.root_node).get_node_or_null(NodePath(str(move_clip.track_get_path(index).get_concatenated_names()))) as MeshInstance3D
			if node == null:
				continue
			var shape := node.find_blend_shape_by_name(StringName(move_clip.track_get_path(index).get_subname(0)))
			if shape < 0:
				continue
			anim.seek(0.0, true, true)
			var weight := node.get_blend_shape_value(shape)
			for t in [0.17, 0.39, 0.61]:
				anim.seek(move_clip.length * t, true, true)
				if absf(node.get_blend_shape_value(shape) - weight) > 0.005:
					has_deformation = true
					break
			if has_deformation:
				break
	check(has_deformation, "%s imported move changes actual cable blend shapes" % kind)
	visual.sync_presentation("telegraph", 0.3, 0.0, 0.5, 0.3, 2.0, 0.1)
	check(visual.get_crt_clip() == &"crt_attack", "%s plays attack or cast on windup" % kind)
	var before_release := anim.current_animation_position
	visual.sync_presentation("attack", 0.0, 0.0, 0.5, 0.3, 2.0, 0.1)
	var on_release := anim.current_animation_position
	visual.sync_presentation("recovery", 0.2, 0.0, 0.5, 0.3, 2.0, 0.1)
	check(before_release < on_release and on_release < anim.current_animation_position, "%s follows windup, release and recovery" % kind)
	check(unit.position == old_position, "%s animation never moves gameplay root" % kind)


func _verify_screen(unit: Enemy3D, kind: String, powered: bool) -> void:
	var model := unit.avatar.get("_crt_visual") as Node3D
	var eyes := model.find_children("*_Eye*", "MeshInstance3D", true, false)
	check(eyes.size() == (7 if kind == "crt_orb" else 6 if kind.begins_with("interferer_") else 1), "%s expected eye meshes" % kind)
	for eye: MeshInstance3D in eyes:
		var material := eye.get_surface_override_material(0) as ShaderMaterial
		check(material != null and material.get_shader_parameter(&"screen_atlas") is Texture2D, "%s eye uses signal shader with source artwork" % kind)
		if material != null:
			var background: Color = material.get_shader_parameter(&"screen_background")
			match kind:
				"interferer_a":
					check(background.a == 1.0 and background.r > 3.0 * maxf(background.g, background.b), "A has a red field")
				"interferer_b":
					check(background.a == 1.0 and background.g > 3.0 * maxf(background.r, background.b), "B has a green field")
				"interferer_c":
					check(background.a == 1.0 and background.b > 2.0 * maxf(background.r, background.g), "C has a blue field")
				"crt_shooter":
					check(background.a == 1.0 and background.r > 0.5 and background.g > 0.3 and background.b < 0.05, "shooter has a yellow field")
				_:
					check(background.a == 0.0, "%s keeps its original field" % kind)
		check((eye.scale.length() > 0.1) == powered, "%s eye still obeys power phase" % kind)
	for glass: MeshInstance3D in model.find_children("*_Black*", "MeshInstance3D", true, false):
		check(glass.get_surface_override_material(0) == null, "%s unlit glass stays unchanged" % kind)
	var lamps := model.find_children("CRTAerialLamp*", "MeshInstance3D", true, false)
	check(lamps.size() == (2 if kind == "crt_shooter" else 0), "%s antenna lamps only on shooter" % kind)
	for lamp: MeshInstance3D in lamps:
		var bulb := lamp.mesh as SphereMesh
		check(bulb != null and is_equal_approx(bulb.radius, 0.080) and is_equal_approx(bulb.height, 0.160), "shooter tip has a 0.160 m diameter")
		check(lamp.visible == powered, "%s antenna follows power" % kind)


func _verify_death(pool: VfxPool3D) -> void:
	for kind: String in KINDS:
		var unit := spawn(kind, kind + "_death")
		player.position = Vector3(3, 0, 0)
		unit._physics_process(0.016)
		unit._physics_process(1.5)
		var events: Array[Dictionary] = []
		unit.killed.connect(func(_enemy: Enemy3D, data: Dictionary) -> void: events.append(data))
		unit.transition_to("telegraph")
		var position_before := unit.position
		unit.take_damage(100000)
		unit.take_damage(100000)
		check(unit.ai_state == "dead" and events.size() == 1 and not unit.is_queued_for_deletion(), "%s settles exactly once before freeing" % kind)
		check(unit.avatar.get_crt_clip() == &"crt_death" and unit.collision_layer == 0 and not unit.is_in_group("damageable_3d"), "%s switches to noncombat death" % kind)
		check(not unit.uses_goo_death_burst() and not unit.uses_no_corpse_death(), "%s does not use zombie death" % kind)
		var animation := unit.avatar.get("_crt_death_animation") as AnimationPlayer
		var duration := 0.95
		if kind.begins_with("interferer_"):
			check(animation == null, "%s uses its own collapse, not another enemy's fragments" % kind)
		else:
			check(animation != null, "%s plays authored fragments" % kind)
			if animation != null:
				duration = animation.get_animation(&"crt_death").length
				check(duration > 1.4 and duration < 1.9, "%s preserves authored timing" % kind)
				var model := animation.get_parent()
				var fragments := model.find_children("Fragment_*", "MeshInstance3D", true, false)
				check(fragments.size() == (18 if kind == "crt_orb" else 39), "%s preserves original fragments" % kind)
				if not fragments.is_empty():
					check((fragments[0] as Node3D).scale.length() < 0.01, "%s fragments hidden before break" % kind)
					unit._process(0.60)
					check((fragments[0] as Node3D).scale.length() > 0.1, "%s fragments visible after break" % kind)
					duration -= 0.60
		check(unit.position == position_before, "%s death animation does not move gameplay root" % kind)
		unit.set_runtime_active(false)
		unit._process(duration + 0.05)
		check(unit.is_queued_for_deletion(), "%s finishes while room AI is asleep" % kind)
		unit.free()
	var zombie_bucket: Array = (pool.get("_active") as Dictionary).get(VfxPool3D.FX01_ZOMBIE_GOO_DEATH, [])
	check(zombie_bucket.is_empty(), "no CRT spawns the zombie death effect")
	var control := spawn("melee_chaser", "zombie_control")
	control.take_damage(100000)
	check(control.uses_goo_death_burst(), "ordinary zombie keeps its goo death policy")
	check(control.is_queued_for_deletion(), "ordinary zombie retires immediately")
	zombie_bucket = (pool.get("_active") as Dictionary).get(VfxPool3D.FX01_ZOMBIE_GOO_DEATH, [])
	check(zombie_bucket.size() == 1, "ordinary zombie spawns its goo effect (count=%d)" % zombie_bucket.size())


func _roll_static(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body


func _roll_step(orb: Enemy3D, speed := 1.75) -> void:
	orb.velocity = Vector3(speed, -0.8, 0.0)
	orb._commit_motion(1.0 / 60.0)


func _verify_roll() -> void:
	var floor_body := _roll_static(Vector3(0, -0.25, 0), Vector3(22, 0.5, 16))
	var orb := spawn("crt_orb", "roll_source")
	orb.set_runtime_active(true)
	orb.set_physics_process(false)
	orb.set("_crt_power_phase", "active")
	orb.transition_to("chase")
	orb.contact_damage = 46
	orb.position = Vector3.ZERO
	var small := spawn("crt_lasher", "roll_small")
	var equal := spawn("crt_orb", "roll_equal")
	var large := spawn("summoner", "roll_large")
	var above := spawn("crt_lasher", "roll_upper_floor")
	var behind := spawn("crt_lasher", "roll_behind")
	var other_room := spawn("crt_lasher", "roll_other_room")
	var actors: Array[Enemy3D] = [small, equal, large, above, behind, other_room]
	for actor in actors:
		actor.current_hp = 1000
		actor.max_hp = 1000
	other_room.room_id = "roll_other_room"
	small.position = Vector3(1.43, 0, 0)
	equal.position = Vector3(0.85, 0, 0.85)
	large.position = Vector3(0.85, 0, -0.85)
	above.position = Vector3(1.0, 1.9, 0)
	behind.position = Vector3(-0.85, 0, 0)
	other_room.position = Vector3(1.1, 0, 0)
	await get_tree().physics_frame
	_roll_step(orb)
	check(orb.is_on_floor() and small.current_hp == 977, "real floor roll inflicts half contact damage on allied monster")
	check(small.position.x > 1.93, "open-floor impacts push forward with collision-safe motion")
	check(equal.current_hp == 1000 and large.current_hp == 1000, "equal-size orb and larger enemy are immune")
	check(above.current_hp == 1000 and behind.current_hp == 1000 and other_room.current_hp == 1000, "roll ignores higher floor, trailing and adjacent-room enemies")
	# Keep the target in contact to prove this is a latch, not a per-frame hit.
	small.position = Vector3(1.43, 0, 0)
	_roll_step(orb)
	check(small.current_hp == 977, "continuous contact is debounced")
	small.position = Vector3(4, 0, 0)
	_roll_step(orb)
	small.position = orb.position + Vector3(1.43, 0, 0)
	_roll_step(orb)
	check(small.current_hp == 954, "separation rearms the target")
	for actor in actors:
		actor.free()
	orb.position = Vector3(0, 0, 4)
	var wall := _roll_static(Vector3(2.06, 1, 4), Vector3(0.10, 2, 2))
	var crushed := spawn("crt_lasher", "roll_crushed")
	crushed.position = Vector3(1.43, 0, 4)
	crushed.current_hp = 1000
	crushed.max_hp = 1000
	var kills: Array[int] = []
	crushed.killed.connect(func(_enemy: Enemy3D, _data: Dictionary) -> void: kills.append(1))
	await get_tree().physics_frame
	_roll_step(orb)
	check(crushed.ai_state == "dead" and kills.size() == 1, "real wall pinch immediately settles a high-HP monster once")
	crushed.free()
	wall.free()
	orb.position = Vector3(0, 0, -4)
	var screened := spawn("crt_lasher", "roll_behind_wall")
	screened.position = Vector3(1.54, 0, -4)
	var partition := _roll_static(Vector3(0.97, 1, -4), Vector3(0.08, 2, 2))
	var screened_hp := screened.current_hp
	await get_tree().physics_frame
	_roll_step(orb)
	check(screened.current_hp == screened_hp, "an intervening solid partition blocks roll damage")
	screened.free()
	partition.free()
	orb.position = Vector3.ZERO
	var hero := (load("res://scenes/Player3D.tscn") as PackedScene).instantiate() as Player3D
	hero.position = Vector3(1.23, 0, 0)
	add_child(hero)
	hero.set_physics_process(false)
	hero.current_hp = 1000
	hero.max_hp = 1000
	var hero_radius := (hero.virtual_collision_capsule.shape as CapsuleShape3D).radius
	hero.position.x = orb.get_world_body_radius() + hero_radius - 0.005
	var player_wall := _roll_static(Vector3(hero.position.x + hero_radius + 0.12, 1, 0), Vector3(0.10, 2, 2))
	await get_tree().physics_frame
	hero.is_dashing = true
	_roll_step(orb)
	check(hero.current_hp == 1000, "player dash still escapes a wall pinch")
	hero.is_dashing = false
	hero.is_invincible = true
	_roll_step(orb)
	check(hero.current_hp == 0 and hero.get_state_machine_state() == "dead", "pinched player uses normal death flow: hp=%d state=%s orb=%s player=%s floor=%s collisions=%d" % [hero.current_hp, hero.get_state_machine_state(), orb.position, hero.position, orb.is_on_floor(), orb.get_slide_collision_count()])
	hero.free()
	player_wall.free()
	orb.free()
	floor_body.free()


func _verify() -> void:
	var pool := get_tree().get_first_node_in_group("vfx_pool_3d") as VfxPool3D
	player = WakeTarget.new()
	player.add_to_group("player_3d")
	add_child(player)
	for kind: String in KINDS:
		var unit := spawn(kind, kind + "_stable")
		var size_factor := 1.2 * 0.8 if kind.begins_with("interferer_") else 1.1 if kind == "crt_orb" else 1.0
		check(unit.scale.is_equal_approx(Vector3.ONE * Enemy3D.DEFAULT_BASE_SIZE_MULTIPLIER * size_factor), "%s uses the intended whole-body scale" % kind)
		check(phase(unit) == "off" and unit.avatar.get_crt_clip() == &"crt_off", "%s loads real off clip" % kind)
		_verify_screen(unit, kind, false)
		check(not unit.get_node("OverheadHealthBar").visible and unit.crt_support_role().is_empty(), "%s hides hostile tells and disables support" % kind)
		player.position = Vector3(5.01, 0, 0)
		unit._physics_process(0.016)
		check(phase(unit) == "off", "%s does not wake outside 5m" % kind)
		player.position.x = 3.0
		current_room = "another_room"
		unit._physics_process(0.016)
		check(phase(unit) == "off", "%s does not wake across rooms" % kind)
		current_room = "crt_probe"
		unit._physics_process(0.016)
		check(phase(unit) == "boot" and unit.avatar.get_crt_clip() == &"crt_boot", "%s starts boot on proximity" % kind)
		unit._physics_process(0.60)
		var saved := unit.export_runtime_state()
		check(phase(unit) == "boot" and is_equal_approx(float(saved.get("crt_power", {}).get("elapsed_sec", -1.0)), 0.60), "%s real boot time" % kind)
		unit.set_runtime_active(false, true)
		unit._physics_process(0.60)
		check(is_equal_approx(float(unit.export_runtime_state().get("crt_power", {}).get("elapsed_sec", -1.0)), 0.60), "%s inactive room freezes boot" % kind)
		unit.free()
		unit = spawn(kind, kind + "_stable")
		check(unit.import_runtime_state(saved) and phase(unit) == "boot", "%s restores boot phase" % kind)
		unit._physics_process(0.89)
		check(phase(unit) == "boot", "%s cannot act at t=1.49" % kind)
		unit._physics_process(0.02)
		check(phase(unit) == "active" and unit.get_node("OverheadHealthBar").visible, "%s activates after 1.5s and shows HP" % kind)
		unit.set_runtime_active(false, true)
		unit.set_runtime_active(true)
		unit.set_physics_process(false)
		check(phase(unit) == "active", "%s does not replay on room resume" % kind)
		_verify_active_actions(unit, kind)
		_verify_screen(unit, kind, true)
		unit.free()
	_verify_death(pool)
	var shot := spawn("crt_lasher", "nonlethal")
	var hp := shot.current_hp
	shot.take_damage(1)
	check(phase(shot) == "boot" and shot.current_hp == hp - 1, "surviving direct hit starts boot without cancelling damage")
	shot.take_damage(100000)
	check(shot.ai_state == "dead", "lethal damage kills during boot")
	await _verify_roll()
	if failures.is_empty():
		print("CRT_WAKE_OK kinds=6 checks=%d" % checks)
	else:
		for failure in failures:
			push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)
