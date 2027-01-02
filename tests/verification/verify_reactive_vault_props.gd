extends Node3D
## Run via scripts/verify_reactive_vault.py. A real physics floor, production
## proxies, player projectiles, VFX pool and fresh JSON round trips.
const VAULT := preload("res://src/world3d/ReactiveVaultProp3D.gd")
const TILE := preload("res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m/floor_tile_r01_c02_root_top3d.tscn")
const SEEDS := [11, 29, 53]
const STAGES := {
	"locker_bank": [0, 10, 22, 37, 74, 300],
	"cargo_rack": [0, 5, 22, 42, 74, 300],
	"robot_arm": [0, 4, 43, 76, 98, 300],
	"data_core": [0, 4, 43, 64, 112, 300],
	"server_matrix_rack": [0, 4, 39, 95, 129, 300],
}
var checks := 0
var failures: Array[String] = []
var samples := []
var gallery := false
var output := ""
@onready var pool: VfxPool3D = get_node("/root/VfxPool")
var camera := Camera3D.new()

class Victim extends CharacterBody3D:
	var events := 0
	var current_hp := 1000
	func take_damage(amount: int, _critical := false, _motion := Vector3.ZERO) -> void:
		events += 1
		current_hp -= amount


func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures.append(note)
		push_error(note)


func _ready() -> void:
	output = OS.get_environment("VAULT_QA").replace("\\", "/")
	print("USER_DATA ", OS.get_user_data_dir())
	if output.is_empty() or not OS.get_user_data_dir().replace("\\", "/").begins_with(output + "/"):
		push_error("Set VAULT_QA and isolate APPDATA below it before starting Godot.")
		get_tree().quit(1)
		return
	gallery = DisplayServer.get_name() != "headless"
	check(pool == get_tree().get_first_node_in_group("vfx_pool_3d"), "observe the gameplay pool")
	for x in range(-3, 4):
		for z in range(-3, 4):
			var tile := TILE.instantiate() as Node3D
			tile.position = Vector3(x * 5, -0.081, z * 5)
			add_child(tile)
	_light()
	await frames(4)
	await _burst_reuse()
	await _protected()
	await _repeat_hits()
	for kind: String in STAGES:
		var paths := {}
		for s: int in SEEDS:
			var signature: String = await _sample(kind, s)
			paths[signature] = true
		if kind != "server_matrix_rack":
			check(paths.size() == SEEDS.size(), kind + " independent pose sequences")
	await _hazards()
	await _player_contacts()
	await _reload_during_motion()
	await _streamed_shell()
	check(pool._retained_scenes.size() == 4, "only the four multi-spawn templates are retained")
	pool.clear_all()
	check(pool._retained_scenes.is_empty(), "full pool teardown releases templates")
	await frames(3)
	var summary := {"samples": samples, "checks": checks, "failures": failures}
	var file := FileAccess.open(output.path_join("vault_" + DisplayServer.get_name() + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "\t"))
	file.close()
	print("VAULT_DONE checks=", checks, " failures=", failures.size(), " gallery=", gallery)
	get_tree().quit(0 if failures.is_empty() else 1)


func _burst_reuse() -> void:
	var id := VfxPool3D.FX01_VAULT_BURST
	var burst := pool.acquire(id, Vector3.UP, Color.WHITE, 2.15)
	check(burst.get_node("Pulse").visible and burst.find_children("*", "CollisionObject3D", true, false).is_empty(), "burst light, no damage shape")
	await frames(15)
	check(not burst.get_node("Pulse").visible and burst.visible, "light expires before soot")
	await frames(43)
	check(pool.active_count(id) == 0 and not burst.visible and burst.get_node("Pulse").light_energy == 0.0, "burst retired")
	var second := pool.acquire(id, Vector3.ZERO, Color.WHITE, 0.81, {"skip_light": true})
	check(second == burst and not second.get_node("Pulse").visible and second.lifetime == 0.59, "small variant resets pooled emitter")
	await frames(42)
	check(pool.active_count(id) == 0 and not second.get_node("Embers").emitting, "small burst retired")


func _reload_during_motion() -> void:
	for kind: String in ["cargo_rack", "robot_arm", "locker_bank", "data_core"]:
		var prop := _make(kind) as VAULT
		prop.rng.seed = 11
		prop.take_damage(500, false, Vector3.FORWARD)
		await frames(53 if kind == "cargo_rack" else 78)
		var data: Dictionary = JSON.parse_string(JSON.stringify(prop.export_prop_state()))
		var spent := prop._bursts
		check(not data.parts.settled and not data.parts.poses.is_empty(), kind + " captured in flight")
		if kind == "cargo_rack":
			check(spent > 0 and spent < 9, "cargo partially consumed at checkpoint")
		prop.get_parent().queue_free()
		await frames(3)
		var restored := _make(kind) as VAULT
		restored.restore_prop_state(data)
		check(restored.wreck._pieces.size() == data.parts.poses.size() and restored._bursts == 0, kind + " restored only remaining pieces")
		await frames(400)
		check(restored.wreck.settled, kind + " resumed physics settles")
		check(restored._bursts == (9 - spent if kind == "cargo_rack" else 0), kind + " no duplicate burst after reload")
		restored.get_parent().queue_free()
		await frames(3)


func _neighbor(data: Dictionary = {}) -> DungeonRoom3D:
	var room := DungeonRoom3D.new()
	room.set_meta("borrowed_layout_room_id", "room_06")
	room.configure({"room_id": "adjacent", "room_type": "COMBAT", "size_class": "large",
		"custom_dimensions": Vector2(50, 40), "procedural_shell": false,
		"reactive_vault": {"rooms": ["adjacent"]}, "procedural_furniture_enabled": false,
		"static_layout_scene_path": "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/f00_room_06_static_layout.tscn"})
	room.position.x = 80.0
	add_child(room)
	if not data.is_empty():
		room.apply_runtime_detail_state({"reactive_props": data})
	room.set_stream_state(DungeonRoom3D.STREAM_SHELL_READY)
	return room


func _streamed_shell() -> void:
	var dungeon := load("res://scenes/Dungeon3D.tscn").instantiate() as Dungeon3D
	dungeon.test_mode = true
	add_child(dungeon)
	dungeon.process_mode = Node.PROCESS_MODE_DISABLED
	var room := _neighbor()
	var key := "Vault_01_locker_bank"
	var prop := room._authored_static_layout_root().get_node(key) as VAULT
	dungeon._rooms.append(room)
	dungeon._room_by_id[room.room_id] = room
	prop.take_damage(33, false, -prop.global_basis.z)
	dungeon._capture_loaded_runtime_rooms()
	var saved: Dictionary = dungeon._segment_runtime_state.get(room.room_id, {}).get("reactive_props", {})
	check(saved.get(key, {}).get("hp") == 267 and not room._detail_built, "unvisited neighbor hit captured")
	dungeon.queue_free()
	room.queue_free()
	await frames(4)
	room = _neighbor()
	room.apply_runtime_detail_state({"reactive_props": saved})
	prop = room._authored_static_layout_root().get_node(key) as VAULT
	check(prop.current_hp == 267 and prop.dents.size() == 1, "shell-only restore before activation")
	prop.take_damage(300, false, -prop.global_basis.z)
	await frames(10)
	room.capture_reactive_prop_states()
	saved = JSON.parse_string(JSON.stringify(room.get_persistent_detail_state("reactive_props")))
	room.queue_free()
	await frames(4)
	room = _neighbor(saved)
	prop = room._authored_static_layout_root().get_node(key) as VAULT
	await frames(3)
	room.set_stream_state(DungeonRoom3D.STREAM_DATA_ONLY)
	await frames(2)
	var paused := prop.wreck.snapshot()
	await frames(25)
	check(paused == prop.wreck.snapshot() and not paused.settled, "in-flight components pause with shell")
	room.set_stream_state(DungeonRoom3D.STREAM_SHELL_READY)
	var tray := room._authored_static_layout_root().get_node("Vault_16_data_core") as VAULT
	tray.rng.seed = -1579531022194638282
	tray.take_damage(tray.max_hp, false, -tray.global_basis.z)
	await frames(355)
	check(prop.wreck.settled and prop._bursts == 0, "in-flight neighbor resumes without replay")
	await frames(275)
	check(tray.wreck.settled and tray._bursts == 1, "tray on beveled support comes to rest")
	room.queue_free()
	await frames(4)


func _light() -> void:
	var environment := WorldEnvironment.new()
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("182638")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("c5dbff")
	sky.ambient_light_energy = 0.50
	sky.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	sky.glow_enabled = true
	environment.environment = sky
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-53, -34, 0)
	sun.light_energy = 1.42
	sun.shadow_enabled = true
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-28, 152, 0)
	rim.light_color = Color("91c4ff")
	rim.light_energy = 0.75
	add_child(rim)
	add_child(camera)
	camera.current = true


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _make(kind: String) -> Node3D:
	var slug := "data_core" if kind == "server_matrix_rack" else kind
	var prop := (load(VAULT.VAULT + slug + "/env_vault_" + slug + "_root_top3d.tscn") as PackedScene).instantiate() as Node3D
	var layout := Node3D.new()
	layout.add_child(prop)
	prop.set_meta("authored_instance_id", kind)
	prop.set_meta("authored_slot_role", "room_type_component")
	prop.set_meta("authored_component_id", prop.get_meta("asset_id"))
	VAULT.bind_layout(layout, {"matrix_instances": ["server_matrix_rack"]})
	add_child(layout)
	return prop


func _fire(point: Vector3, hostile := false, amount := 999) -> void:
	var bullet := Projectile3D.new()
	add_child(bullet)
	bullet.activate({"direction": Vector3.FORWARD, "speed": 35.0, "damage": amount, "hostile": hostile}, point)
	await frames(16)
	if is_instance_valid(bullet):
		bullet.queue_free()


func _protected() -> void:
	for kind in ["armored_bin", "armored_crate", "conduit"]:
		var prop := _make(kind)
		await frames(3)
		var body := prop.get_node("CollisionBody") as StaticBody3D
		var point := (body.get_child(0) as CollisionShape3D).global_position
		var start := point + Vector3.BACK * 4
		await _fire(start)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start, point, 1))
		check(prop.get_script() == null and hit.get("collider") == body, kind + " still blocks, no damage owner")
		prop.get_parent().queue_free()
		await frames(3)
	var locker := _make("locker_bank") as VAULT
	await frames(2)
	await _fire(Vector3(0.62, 1.8, 3), true)
	check(locker.state == "intact", "hostile projectile cannot destroy cover")
	await _fire(Vector3(0.62, 1.8, 3))
	check(locker.state == "broken" and absf(locker._point.x - 0.62) < 0.12, "real projectile forwards contact")
	locker.get_parent().queue_free()
	await frames(4)


func _repeat_hits() -> void:
	for kind in ["server_matrix_rack", "data_core", "robot_arm", "cargo_rack"]:
		var prop := _make(kind) as VAULT
		await frames(3)
		var proxy := prop._body.get_child(0) as CollisionShape3D
		var point := proxy.global_position + Vector3.BACK * 4.0
		await _fire(point, false, 33)
		check(prop.hit_count == 1 and prop.wreck == null, kind + " weak projectile hits original surface once")
		if kind != "cargo_rack":
			await frames(190)
			check(prop._sparks == 1 and prop._puffs > 0 and prop.state == "damaged" and prop._bursts == 0, kind + " nonlethal fault stops")
			check(pool.active_count(VfxPool3D.FX01_BOOKCASE_LANDING_DUST) == 0, kind + " weak hit smoke dissipates")
			await _fire(point, false, 33)
			check(prop._sparks == 2 and prop.hit_count == 2, kind + " damaged surface accepts repeat fire")
		prop.get_parent().queue_free()
		await frames(5)
	var rack := _make("cargo_rack") as VAULT
	rack.take_damage(33, false, Vector3.FORWARD)
	await frames(110)
	check(rack.state == "destabilized" and rack.wreck == null, "weak hit settles without release")
	rack.take_damage(33, false, Vector3.FORWARD)
	check(rack.state == "shaking" and rack.current_hp == rack.max_hp - 66, "second weak hit shakes again")
	rack.get_parent().queue_free()
	await frames(3)
	var cabinet := _make("locker_bank") as VAULT
	for i in 9:
		cabinet.take_damage(33, false, Vector3.FORWARD)
	check(cabinet.dents.size() == VAULT.MAX_DENTS and cabinet.current_hp == 3 and cabinet.wreck == null, "sustained fire holds until threshold")
	cabinet.take_damage(33, false, Vector3.FORWARD)
	await frames(3)
	check(cabinet.wreck != null and cabinet._bursts == 1, "sustained fire breaks upper once")
	cabinet.get_parent().queue_free()
	await frames(60)


func _capture(kind: String, s: int, stage: int) -> void:
	if not gallery:
		return
	await RenderingServer.frame_post_draw
	var path := output.path_join("%s_%d_%d.png" % [kind, s, stage])
	check(get_viewport().get_texture().get_image().save_png(path) == OK, "capture " + path)


func _sample(kind: String, s: int) -> String:
	var prop := _make(kind) as VAULT
	check(prop != null and prop.prop_kind == kind, kind + " binding")
	if prop == null:
		return ""
	prop.rng.seed = s
	var high := kind in ["locker_bank", "data_core"]
	camera.position = Vector3(4.1, 7.8, 12.5) if high else Vector3(3.8, 6.8, 10.4)
	camera.fov = 45 if high else 36
	camera.look_at(Vector3(0, 3.65 if high else 2.1, 0))
	await frames(4)
	var label := kind + "/" + str(s)
	# Fix both the camera and the impulse. Only the simulation seed changes.
	var x := -0.38
	var point := Vector3(x, 1.86, 0.61) if kind != "robot_arm" else Vector3(x, 3.8, 0.3)
	var direction := Vector3(x * 0.85, 0.02, -1).normalized()
	var trace := {}
	var rotations := {}
	var peak := 0.0
	var stages: Array = STAGES[kind]
	var active := []
	var previous := ""
	var first_pose := ""
	for tick in range(301):
		if tick == 1:
			prop.take_hit_at(38 if kind in ["locker_bank", "cargo_rack"] else 350, direction, point)
			if kind in ["server_matrix_rack", "robot_arm", "data_core"]:
				check(prop._sparks == 1 and prop._puffs == 0 and prop.state == "sparks", label + " sparks before smoke")
		if tick == 6 and kind == "locker_bank":
			prop.take_hit_at(38, direction, point)
			check(prop.dents.size() == 2 and prop.state == "hit", label + " stacked impact")
		if tick == 12 and kind in ["locker_bank", "cargo_rack"]:
			prop.take_hit_at(220, direction, point)
		if tick == 30 and kind in ["server_matrix_rack", "robot_arm", "data_core"]:
			check(prop._puffs > 0 and prop.state == "smoke" and prop.wreck == null, label + " visible warning window")
		if tick == 132 and kind == "server_matrix_rack":
			check(prop.state == "damaged" and pool.active_count(VfxPool3D.FX01_BOOKCASE_LANDING_DUST) > 0, label + " stopped emitting before fade")
		if prop.state != previous:
			active.append([tick, prop.state])
			previous = prop.state
		if prop.wreck != null:
			for body: RigidBody3D in prop.wreck._pieces.values():
				peak = maxf(peak, body.global_position.y)
				if body.rotation.length() > 0.3:
					rotations[body.name] = true
			if tick % 15 == 0:
				trace[tick] = prop.wreck.snapshot().poses
				if first_pose.is_empty() and not trace[tick].is_empty():
					first_pose = str(trace[tick])
		if tick in stages:
			await _capture(kind, s, stages.find(tick))
		await frames(1)
	if high:
		check(peak > 5.2 and prop._bursts == 1, label + " high throw and one burst")
	if kind == "locker_bank":
		check(is_equal_approx(prop._body.get_child(0).shape.size.y, 1.55), label + " lower cover")
	if kind == "cargo_rack":
		check(prop._bursts == 9 and prop._body.collision_layer == 0, label + " nine single-use contacts")
	if kind == "server_matrix_rack":
		check(prop.wreck == null and prop._bursts == 0 and prop._body.get_child_count() == 5 and prop.state == "damaged", label + " matrix retained")
	else:
		check(prop.wreck != null and prop.wreck.settled, label + " settled under gravity")
		check(rotations.size() >= 3, label + " independent tumbling parts")
	if kind == "robot_arm":
		check(prop._landed and prop._body.get_child_count() == 3, label + " arm lands, base proxies remain")
	check(pool.active_count(VfxPool3D.FX01_BOOKCASE_LANDING_DUST) == 0 and pool.active_count(VfxPool3D.FX01_VAULT_BURST) == 0, label + " natural fade")
	var record := {"kind": kind, "seed": s, "stages": active, "peak_m": peak, "bursts": prop._bursts,
		"smoke_pulses": prop._puffs, "contacts": prop._arm_hits.keys(), "poses_every_15_ticks": trace}
	samples.append(record)
	print("SAMPLE ", label, " ", active, " peak=", peak, " bursts=", prop._bursts, " smoke=", prop._puffs)
	var data: Dictionary = JSON.parse_string(JSON.stringify(prop.export_prop_state()))
	var events := prop._bursts
	if kind != "server_matrix_rack":
		prop.take_damage(500)
		await frames(4)
		check(prop._bursts == events and prop.hit_count == int(data.hits), label + " terminal hit ignored")
	prop.get_parent().queue_free()
	await frames(2)
	var restored := _make(kind) as VAULT
	restored.restore_prop_state(data)
	restored.restore_prop_state(data)
	await frames(3)
	check(restored.state == data.state and restored._bursts == 0 and restored._sparks == 0, label + " JSON restore without replay")
	if restored.wreck != null:
		check(restored.wreck.snapshot().poses.size() == data.parts.poses.size(), label + " no cargo resurrection")
	restored.get_parent().queue_free()
	await frames(3)
	return first_pose


func _player_contacts() -> void:
	for kind in ["cargo_rack", "robot_arm"]:
		var arm: bool = kind == "robot_arm"
		var prop := _make(kind) as VAULT
		prop.rng.seed = 29
		var player := (load("res://scenes/Player3D.tscn") as PackedScene).instantiate() as Player3D
		player.position = Vector3(-2.35, 0.0, 0.0) if arm else Vector3(0, 0, -1.65)
		add_child(player)
		player.set_physics_process(false)
		camera.current = true
		await frames(3)
		var original := player.current_hp
		prop.take_damage(400, false, Vector3.FORWARD)
		await frames(25)
		check(player.current_hp == original, kind + " no early player damage")
		await frames(240)
		var loss := original - player.current_hp
		print("VAULT_PLAYER ", kind, " hp=", original, " loss=", loss, " arm_targets=", prop._arm_hits.keys())
		check(loss == (VAULT.ARM_DAMAGE if arm else VAULT.CARGO_DAMAGE), kind + " player contact through production damage and immunity")
		if arm:
			check(prop._arm_hits.has("player"), "persistent player already struck")
		player.queue_free()
		prop.get_parent().queue_free()
		await frames(5)


func _victim(point: Vector3, size: Vector3) -> Victim:
	var actor := Victim.new()
	actor.collision_layer = 4
	actor.collision_mask = 1
	actor.add_to_group("enemy_3d")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	actor.add_child(shape)
	add_child(actor)
	actor.position = point
	return actor


func _hazards() -> void:
	for kind in ["cargo_rack", "robot_arm"]:
		var arm: bool = kind == "robot_arm"
		var prop := _make(kind) as VAULT
		prop.rng.seed = 29
		var inside := _victim(Vector3(-2.35, 0, 0) if arm else Vector3(0, 0, -1.65), Vector3(1.6, 1.45, 2) if arm else Vector3(3, 1.5, 0.7))
		var outside := _victim(Vector3(8, 0, 6), Vector3.ONE)
		await frames(3)
		prop.take_damage(400, false, Vector3.FORWARD)
		await frames(25)
		check(inside.events == 0 and outside.events == 0, kind + " no timer damage")
		await frames(210)
		print("HAZARD ", kind, " contacts=", inside.events, " lost=", 1000 - inside.current_hp, " outside=", outside.events)
		check(inside.events > 0 and inside.events <= (1 if arm else 9), kind + " actual bounded hits")
		check(1000 - inside.current_hp == inside.events * (VAULT.ARM_DAMAGE if arm else VAULT.CARGO_DAMAGE), kind + " amount per contact")
		var before := inside.events
		await frames(60)
		check(inside.events == before and outside.events == 0, kind + " no passive or remote hits")
		prop.get_parent().queue_free()
		inside.queue_free()
		outside.queue_free()
		await frames(4)
