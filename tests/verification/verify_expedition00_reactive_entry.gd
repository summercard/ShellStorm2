extends "res://tests/verification/verify_expedition_level00_flow.gd"
## -- --floor97-entry-flow with the same isolated user directory as the base test.
## The normal entry and settlement checks run on either side of the room probe.

const VAULT_PROP := preload("res://src/world3d/ReactiveVaultProp3D.gd")


func _run() -> void:
	if F97_FLOW_ARG not in OS.get_cmdline_user_args():
		printerr("Use -- --floor97-entry-flow and a fresh, isolated shellstorm-f97-* profile.")
		get_tree().quit(2)
		return
	await super._run()


func _verify_finale(tower: TowerDescent3D, verify_floor97 := false, abort_after_victory := false) -> void:
	check(verify_floor97 and not tower.test_mode and tower == get_tree().current_scene, "actual 97F -> 00 scene")
	await _capture("00_entry")
	await _probe_vault(tower)
	_check_floor97_victory_locked("装置破坏后、首领战前")
	var boss := tower.get_main_story_room("boss") as DungeonRoom3D
	boss.ensure_shell_built()
	check(_vault_props(boss).is_empty() and not boss.cleared, "no bindings on boss console or arms")
	print("VAULT_ENTRY_PROBE checks=", checks, " failures=", failures)
	await super._verify_finale(tower, verify_floor97, abort_after_victory)


func _vault_props(room: DungeonRoom3D) -> Array[VAULT_PROP]:
	var result: Array[VAULT_PROP] = []
	for node in get_tree().get_nodes_in_group("reactive_prop_3d"):
		if node is VAULT_PROP and room.is_ancestor_of(node):
			result.append(node)
	return result


func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("APPDATA" if OS.get_name() == "Windows" else "XDG_DATA_HOME").path_join(label + ".png")
	check(get_viewport().get_texture().get_image().save_png(path) == OK, "save " + path)


func _probe_vault(tower: TowerDescent3D) -> void:
	var totals := {}
	var protected := {}
	for i in range(1, 11):
		var room := tower.get_main_story_room("room_%02d" % i) as DungeonRoom3D
		room.ensure_shell_built()
		var root := room._authored_static_layout_root()
		check(root != null, "static layout " + room.room_id)
		if root == null:
			continue
		for node in root.get_children():
			if not node.scene_file_path.contains("/runtime/vault/"):
				continue
			var slug := node.scene_file_path.get_base_dir().get_file()
			if slug in ["armored_bin", "armored_crate", "conduit"]:
				protected[slug] = int(protected.get(slug, 0)) + 1
				check(not node is ReactiveProp3D and not node.get_node("CollisionBody").has_method("take_damage"), "untouched " + str(node.name))
				continue
			if str(node.get_meta("authored_instance_id", "")) in ["room_04_Vault_01_data_core", "room_04_Vault_02_data_core"]:
				slug = "server_matrix_rack"
			var prop := node as VAULT_PROP
			check(prop != null and prop.prop_kind == slug and prop.has_meta("reactive_prop_id") and prop._body == prop.get_node("CollisionBody"), "real shell binding %s/%s" % [room.room_id, node.name])
			if prop != null:
				totals[prop.prop_kind] = int(totals.get(prop.prop_kind, 0)) + 1
	check(totals.size() == 5 and totals.get("server_matrix_rack") == 2 and protected.size() == 3, "all families represented")
	print("VAULT_ENTRY_CENSUS ", totals, " unchanged=", protected)
	var room6 := tower.get_main_story_room("room_06") as DungeonRoom3D
	var locker := room6._authored_static_layout_root().get_node_or_null("Vault_01_locker_bank") as VAULT_PROP
	if locker == null:
		check(false, "room_06 has a bound locker")
		return
	var actor := tower.player
	var was_invincible := actor.is_invincible
	var was_processing := actor.is_physics_processing()
	# Skip corridor walking, keep real room activation, physics, projectiles and live enemies.
	actor.set_physics_process(false)
	actor.is_invincible = true
	_place_actor(actor, locker.to_global(Vector3(0, 0.12, 4.1)))
	tower._on_room_entered(room6)
	room6.set_room_light_on(true)
	for frame in 30:
		await get_tree().process_frame
		if frame > 8 and not tower._has_budgeted_preplaced(room6.room_id):
			break
	var props := _vault_props(room6)
	check(props.size() == 12, "06 actual 3 lockers + 4 cores + 3 racks + 2 arms")
	_verify_route(room6, "before")
	var chest_count := _chest_count_in(room6)
	var gun := actor.weapon
	check(gun != null and tower._room_has_pending_combat(room6), "live combat with 97F weapon")
	if gun != null:
		var direction := gun.muzzle_global_position().direction_to(locker.to_global(Vector3(0, 1.4, 0)))
		check(gun.try_fire(direction, actor), "fire through production weapon")
		for frame in 35:
			await get_tree().physics_frame
			if locker.hit_count > 0:
				break
		print("VAULT_ENTRY_SHOT ", gun.gun_id, " hp=", locker.current_hp, " hits=", locker.hit_count, " state=", locker.state)
		check(locker.hit_count == 1 and locker.current_hp < locker.max_hp, "real projectile -> original receiver once")
	await _capture("06_shot")
	# Sample the same loaded room with live combat before simultaneous hits.
	# Leave the physics deadline and all post-hit checks unchanged.
	var baseline: Array[float] = []
	var sample_start := Time.get_ticks_usec()
	for i in 36:
		await get_tree().process_frame
		var sample_end := Time.get_ticks_usec()
		baseline.append((sample_end - sample_start) / 1000.0)
		sample_start = sample_end
	baseline.sort()
	print("VAULT_ENTRY_BASELINE frames=", baseline.size(), " p50_ms=", baseline[18], " p95_ms=", baseline[34], " worst_ms=", baseline.back())
	var timings: Array[float] = []
	var peak := 0
	var previous := Time.get_ticks_usec()
	var start_frame := Engine.get_physics_frames()
	for prop in props:
		if prop.name == "Vault_16_data_core":
			# Regression for a tray rocking against the bevel of its own base.
			prop.rng.seed = -1579531022194638282
		prop.take_damage(prop.max_hp, false, -prop.global_basis.z)
	var captured := false
	var finished := false
	var next_trace := 60
	var trace := {}
	while Engine.get_physics_frames() - start_frame < 630:
		await get_tree().process_frame
		var elapsed := Engine.get_physics_frames() - start_frame
		var now := Time.get_ticks_usec()
		timings.append((now - previous) / 1000.0)
		if timings.back() > 100.0:
			print("VAULT_ENTRY_SLOW tick=", elapsed, " frame_ms=", timings.back())
		previous = now
		var active := 0
		finished = true
		for prop in props:
			if prop.wreck == null or not prop.wreck.settled:
				finished = false
				if prop.wreck != null:
					active += prop.wreck._pieces.size()
					if elapsed >= next_trace:
						var samples: Array = trace.get(prop.name, [])
						samples.append(_motion_sample(prop, elapsed))
						trace[prop.name] = samples
		if elapsed >= next_trace:
			next_trace += 60
		peak = maxi(peak, active)
		if not captured and elapsed >= 71:
			captured = true
			await _capture("06_release")
			previous = Time.get_ticks_usec()
		if finished:
			break
	timings.sort()
	print("VAULT_ENTRY_PERF renderer=", DisplayServer.get_name(), " actors=", tower._alive_by_room.get("room_06"), " simultaneous=", props.size(), " peak_moving=", peak, " frames=", timings.size(), " p50_ms=", timings[timings.size() / 2], " p95_ms=", timings[int(timings.size() * 0.95)], " worst_ms=", timings.back(), " settled=", finished)
	for prop in props:
		if prop.wreck != null and not prop.wreck.settled:
			print("VAULT_ENTRY_UNSETTLED ", prop.name, " global=", prop.global_position, " seed=", prop.rng.seed, " samples=", trace.get(prop.name, []), " last=", _motion_sample(prop, Engine.get_physics_frames() - start_frame))
	await _capture("06_rest")
	check(peak > 0 and finished, "dense room pieces settled within 10.5s")
	check(not room6.cleared and not tower.try_open_room_door("room_07") and tower._room_has_pending_combat(room6), "destruction does not clear 06")
	check(_chest_count_in(room6) == chest_count, "treasure unchanged")
	tower._capture_room_runtime_state("room_06")
	var saved: Dictionary = tower._segment_runtime_state["room_06"]["reactive_props"].duplicate(true)
	check(saved.size() == props.size(), "independent room state entries")
	check(BaseManager.flush_runtime_checkpoint("vault_qa"), "save in live expedition")
	check(JSON.stringify(_floor97_disk_payload().get("active_run_snapshot", {})).contains("Vault_01_locker_bank"), "prop state on disk")
	room6.set_stream_state(DungeonRoom3D.STREAM_DATA_ONLY)
	room6.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
	room6.apply_runtime_detail_state({"reactive_props": saved})
	await get_tree().physics_frame
	_verify_route(room6, "restored")
	for prop in props:
		var state_before := prop.state
		var count_before := prop._bursts
		var key := str(prop.get_meta("reactive_prop_id"))
		prop.take_damage(prop.max_hp)
		check(saved.get(key, {}).get("state") == state_before and prop.state == state_before and prop._bursts == count_before, "stream and repeat hit " + key)
		check(state_before == ("fallen" if prop.prop_kind in ["robot_arm", "cargo_rack"] else "broken"), "terminal " + key + " " + state_before)
		for body: RigidBody3D in prop.find_children("*", "RigidBody3D", true, false):
			check(body.freeze and not body.get_collision_layer_value(1), "no new movement blockers " + key)
		print("VAULT_ENTRY_REST ", key, " ", state_before, " bursts=", count_before)
	actor.is_invincible = was_invincible
	actor.set_physics_process(was_processing)


func _verify_route(room: DungeonRoom3D, phase: String) -> void:
	var endpoints: Array[Vector3] = []
	for neighbor in ["room_05", "room_07"]:
		var port := room.get_connection_port_towards(neighbor)
		if port.is_empty():
			check(false, "missing 06 port to " + neighbor)
			return
		var point: Array = port.position_m
		var outward: Array = port.outward
		endpoints.append(room.to_global(Vector3(point[0] - 2.0 * outward[0], 0.0, point[1] - 2.0 * outward[1])))
	var route := room.resolve_narrative_walk_route(endpoints[0], endpoints[1])
	print("VAULT_ENTRY_ROUTE ", phase, " endpoints=", endpoints, " route=", route)
	check(not route.is_empty(), "06 static clearance and floor support between doors " + phase)


func _motion_sample(prop: VAULT_PROP, frame: int) -> Dictionary:
	var sample := {"frame": frame, "age": prop.wreck._age, "quiet": prop.wreck._quiet}
	for body: RigidBody3D in prop.wreck._pieces.values():
		sample[body.name] = {"local": body.position, "q": body.quaternion, "v": body.linear_velocity,
			"w": body.angular_velocity, "sleeping": body.sleeping}
	return sample
