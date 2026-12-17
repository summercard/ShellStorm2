extends Node3D

const QUEUE := preload("res://src/world3d/WorldPresentationQueue3D.gd")
const ENEMY := preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const ROOM := preload("res://assets/art/environments/dungeon_3d/env_dungeon_runtime_kit_top3d.tscn")
const BOX := AABB(Vector3(-0.2, -0.2, -0.2), Vector3(0.4, 0.4, 0.4))
var _failures: Array[String] = []
var _checks := 0
var _hits := 0
var _settled := 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var isolated := OS.get_environment("PROFILE_ROOT").replace("\\", "/")
	var actual := OS.get_user_data_dir().replace("\\", "/")
	var suite_dir := OS.get_environment("SHELLSTORM_VERIFICATION_USER_DIR_NAME")
	var isolated_profile := not isolated.is_empty() and actual.begins_with(isolated + "/")
	var isolated_suite := suite_dir.begins_with("ShellStorm2Verification_") and actual.get_file() == suite_dir
	if not isolated_profile and not isolated_suite:
		push_error("Presentation verification needs an isolated user directory before startup")
		get_tree().quit(2)
		return
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8.0
	add_child(camera)
	camera.make_current()
	QUEUE.install(self)
	var queue := get_node(QUEUE.NODE_NAME)
	queue.set("enabled", true)
	queue.process_mode = Node.PROCESS_MODE_DISABLED  # Clock the same process entry deterministically.
	var frustum := camera.get_frustum()
	_check(QUEUE.classify_bounds(frustum, _bounds_at(Vector3(0, 0, -10))) == QUEUE.REQUIRED, "center is required")
	_check(QUEUE.classify_bounds(frustum, _bounds_at(Vector3(0, 6, -10))) == QUEUE.PREFETCH, "expanded frustum prepares a border object")
	_check(QUEUE.classify_bounds(frustum, _bounds_at(Vector3(0, 20, -10))) == QUEUE.OUTSIDE, "far object remains outside")
	_check(QUEUE.classify_bounds(frustum, _bounds_at(Vector3(0, 0, 10))) == QUEUE.OUTSIDE, "behind camera remains outside")

	var crt_scene := load(str(preload("res://src/enemy3d/CrtEnemyRules.gd").WAKE_VISUALS["crt_lasher"])) as PackedScene
	_check(crt_scene != null and queue.prepare_crt("crt_lasher"), "cached CRT binds skeletal presentation before activation")
	_check(queue.get_snapshot().crt_stock == 1 and queue.get_snapshot().crt_borrowed == 0, "CRT body stays in the world reserve")
	var prepared_crt := EnemyAvatar3D.new()
	add_child(prepared_crt)
	prepared_crt.configure("crt_lasher", true, true)
	_check(prepared_crt.has_crt_visual() and queue.get_snapshot().crt_stock == 0 and queue.get_snapshot().crt_borrowed == 1,
		"real CRT avatar consumes exactly one prepared body")
	prepared_crt.free()
	var copies := EnemyAvatar3D.common_warmup_kinds()
	var distinct := {}
	for kind in copies:
		distinct[EnemyAvatar3D.formal_normal_scene_path_for(kind)] = true
	_check(distinct.size() == copies.size() and not distinct.is_empty(), "warmup uses distinct formal routes")
	var probe := EnemyWarmup.spawn_probe(self, "melee_chaser")
	probe.free()
	queue._process(0.016)
	_check(queue.get_snapshot().model_misses == 0 and queue.get_snapshot().refilled_models == 0
			and queue.get_snapshot().reserved_models == 0, "warmup probe does not consume or schedule gameplay reserves")
	for n in range(5):
		var anchor := Node3D.new()
		anchor.position = Vector3(float(n) * 0.2, 6, -10)
		add_child(anchor)
		queue.submit(anchor, &"decor", BOX, func(): _hits += 1)
	queue._process(0.0)
	_check(_hits == 2 and queue.get_snapshot().pending == 3, "prefetch budget applies across anchors")
	camera.position.y = 6.0
	queue._process(0.0)
	_check(_hits == 5 and queue.get_snapshot().required == 3, "camera jump serves newly visible work immediately")
	camera.position.y = 0.0

	# Player-centered prefetch works even when a cutaway is looking elsewhere.
	var focus := Node3D.new()
	focus.position = Vector3(60, 0, -10)
	add_child(focus)
	queue.set_focus(focus)
	var nearby := Node3D.new()
	var upstairs := Node3D.new()
	nearby.position = focus.position + Vector3(10, 0, 0)
	upstairs.position = focus.position + Vector3(0, 12, 0)
	add_child(nearby)
	add_child(upstairs)
	queue.submit(nearby, &"decor", BOX, func(): _hits += 1)
	queue.submit(upstairs, &"decor", BOX, func(): _hits += 10)
	queue._process(0.0)
	_check(_hits == 6 and queue.get_snapshot().prefetched == 1, "off-camera player prepares nearby same-floor presentation")
	_check(queue.get_snapshot().pending == 1, "other floor does not prefetch just because XZ is nearby")
	focus.position.y += 12.0
	queue._process(0.0)
	_check(_hits == 16 and queue.get_snapshot().pending == 0, "prefetch range moves with player rather than camera")
	camera.position = Vector3(0, 10, 0)
	camera.rotation_degrees.x = -90.0
	var small_radius := QUEUE.screen_ground_radius(camera, 0.0)
	camera.size = 16.0
	_check(small_radius > 0.0 and QUEUE.screen_ground_radius(camera, 0.0) > small_radius * 1.9, "ground coverage follows zoom")
	camera.size = 8.0
	camera.position = Vector3.ZERO
	camera.rotation_degrees.x = 0.0
	focus.free()

	var room := ROOM.instantiate() as DungeonRoom3D
	room.configure({"room_id": "probe", "room_type": "COMBAT", "size_class": "small"})
	room.position = Vector3(120, 0, -15)
	add_child(room)
	room.ensure_shell_built()
	_check(room.find_child("FloorBody", true, false) is StaticBody3D, "floor support exists before decoration")
	queue._process(0.0)
	_check(room.find_child("FloorInset", true, false) == null, "far room does not attach decoration")
	camera.position = Vector3(120, 10, -15)
	camera.rotation_degrees.x = -90
	queue._process(0.0)
	_check(room.find_child("FloorInset", true, false) != null, "room decoration attached on camera arrival")
	camera.position = Vector3.ZERO
	camera.rotation_degrees.x = 0.0
	var art := Node3D.new()
	art.name = "AuthoredLayoutArtRoot"
	room.add_child(art)
	var rug := Node3D.new()
	rug.set_meta("component_family", "rug")
	rug.set_meta("collision_policy", "visual_only")
	rug.set_meta("room_owned_geometry", false)
	rug.set_meta("bounds_size_m", Vector3(2, 0.06, 3))
	art.add_child(rug)
	var decoration := MeshInstance3D.new()
	decoration.mesh = BoxMesh.new()
	decoration.name = "Visual"
	rug.add_child(decoration)
	room.index_authored_decorations()
	room.queue_authored_decorations()
	queue._process(0.0)
	_check(not decoration.visible and rug.visible, "decorative mesh waits while its authored anchor stays visible")
	camera.position = Vector3(120, 10, -15)
	camera.rotation_degrees.x = -90
	queue._process(0.0)
	_check(decoration.visible and decoration.get_parent() == rug, "view restores decoration at the original anchor")
	room.free()
	queue._process(0.0)
	_check(queue.get_snapshot().pending == 0, "room teardown drops its pending decorations")
	camera.position = Vector3(0, 0, 0)
	camera.rotation_degrees.x = 0

	var model_path := EnemyAvatar3D.formal_normal_scene_path_for("melee_chaser")
	_check(queue.prepare_normal_model(model_path), "cached ordinary scene yields a ready model")
	_check(queue.get_snapshot().reserved_models == 1 and queue.get_snapshot().borrowed_models == 0,
		"detached model is held without being attached")
	var enemy := _spawn("melee_chaser", Vector3(50, -0.6, -10))
	var hp := enemy.current_hp
	var pre_state := enemy.export_runtime_state()
	_check(not enemy.avatar.is_body_attached() and enemy.collision_layer != 0 and enemy.is_runtime_ai_active(), "gameplay body active with no visual nodes")
	queue._process(0.0)
	_check(not enemy.avatar.is_body_attached() and queue.get_snapshot().pending == 1, "outside enemy remains queued")
	camera.position.x = enemy.position.x
	queue._process(0.0)
	_check(enemy.avatar.has_formal_normal(), "original skeletal model attaches in view")
	_check(queue.get_snapshot().reserved_models == 0 and queue.get_snapshot().borrowed_models == 1,
		"ordinary monster borrows exactly one same-path model")
	queue._process(0.030)
	_check(queue.get_snapshot().refilled_models == 0, "slow frames leave model refill pending")
	var active_nodes := get_tree().get_node_count()
	queue._process(0.016)
	_check(queue.get_snapshot().refilled_models == 1 and queue.get_snapshot().reserved_models == 1
			and get_tree().get_node_count() == active_nodes, "idle refill stays outside the SceneTree")
	queue._process(0.016)
	_check(queue.get_snapshot().reserved_models == 1, "one checkout does not trigger endless refill")
	_check(enemy.current_hp == hp and enemy.export_runtime_state() == pre_state, "attaching changes no saved gameplay state")
	var mesh := enemy.avatar.find_children("*", "MeshInstance3D", true, false)
	_check(not mesh.is_empty(), "formal model contains real mesh")
	if DisplayServer.get_name() != "headless":
		enemy.set_physics_process(false)
		var before := Engine.get_frames_drawn()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		_check(Engine.get_frames_drawn() > before and get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME) > 0, "real renderer draws attached model")
	camera.position = Vector3.ZERO
	queue._process(0.0)
	_check(enemy.avatar.has_formal_normal(), "no churn when camera leaves")
	enemy.free()

	var far := _spawn("melee_chaser", Vector3(80, 0, -10))
	var restored_hp := far.current_hp - 2
	var saved := far.export_runtime_state()
	saved["hp"] = restored_hp
	_check(far.import_runtime_state(saved) and not far.avatar.is_body_attached() and far.current_hp == restored_hp, "snapshot restores gameplay before any model attachment")
	var surviving_hp := far.current_hp
	far.take_damage(1)
	_check(far.avatar.has_formal_normal() and far.current_hp == surviving_hp - 1, "first hit preserves feedback and damage")
	far.killed.connect(func(_enemy, _data): _settled += 1)
	far.take_damage(far.current_hp)
	_check(_settled == 1 and far.ai_state == "dead", "ordinary death settles exactly once")
	var discarded := _spawn("summoner", Vector3(120, 0, -10))
	_check(not discarded.avatar.is_body_attached(), "different presentation family needs no per-kind case")
	discarded.free()
	queue._process(0.0)
	_check(queue.get_snapshot().pending == 0, "exit cancels visual lease")
	var crt := _spawn("crt_shooter", Vector3(120, 0, -10))
	_check(crt.avatar.is_body_attached() and crt.avatar.get_crt_clip() != &"", "bone-dependent CRT remains eager")
	crt.free()
	queue.set("enabled", false)
	var eager := _spawn("melee_chaser", Vector3(120, 0, -10))
	_check(eager.avatar.has_formal_normal(), "disabled queue returns eager behavior")
	_check(not eager.avatar.has_node("VisualRoot/Shell") and not eager.avatar.has_node("VisualRoot/Core")
			and not eager.avatar.has_node("VisualRoot/Appendages"), "formal body omits hidden procedural geometry")
	var peer := _spawn("melee_chaser", Vector3(125, 0, -10))
	var first_ring := eager.avatar.get_node("VisualRoot/StateVFX") as MeshInstance3D
	var other_ring := peer.avatar.get_node("VisualRoot/StateVFX") as MeshInstance3D
	eager.avatar.set_ai_state("telegraph")
	_check(first_ring.mesh == other_ring.mesh and first_ring.visible and not other_ring.visible,
			"matching rings reuse geometry with independent visibility")
	var original_shape := eager.collision_shape.shape as CylinderShape3D
	var original_size := Vector2(original_shape.radius, original_shape.height)
	eager.avatar.disable_formal_normal()
	_check(eager.avatar.has_node("VisualRoot/Shell") and eager.avatar.has_node("VisualRoot/Core")
			and eager.avatar.has_node("VisualRoot/Appendages"), "explicit fallback restores procedural geometry")
	eager.apply_profile("ranged_caster")
	eager.apply_profile("melee_chaser")
	_check(eager.collision_shape.shape == original_shape and original_shape != peer.collision_shape.shape
			and Vector2(original_shape.radius, original_shape.height) == original_size,
			"reconfiguration restores the original footprint and keeps each collider private")
	peer.free()
	eager.free()
	_check_model_stock(model_path)
	_check_eye_materials()
	for failure in _failures:
		push_error(failure)
	print("WORLD_PRESENTATION %d/%d renderer=%s" % [_checks - _failures.size(), _checks, DisplayServer.get_name()])
	get_tree().quit(0 if _failures.is_empty() else 1)


func _spawn(kind: String, point: Vector3) -> Enemy3D:
	var enemy := ENEMY.instantiate() as Enemy3D
	enemy.stage_configure_after_ready()
	enemy.position = point
	add_child(enemy)
	enemy.configure_from_enemy_data({"enemy_type": kind, "persistent_id": kind})
	enemy.set_runtime_active(true, true)
	return enemy


func _bounds_at(point: Vector3) -> AABB:
	return AABB(BOX.position + point, BOX.size)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _check_model_stock(first: String) -> void:
	var second := EnemyAvatar3D.formal_normal_scene_path_for("ranged_caster")
	var pinned := load(second) as PackedScene
	_check(pinned != null and first != second, "mixed model routes are distinct and cached")
	var reserve := QUEUE.new()
	add_child(reserve)
	reserve.process_mode = Node.PROCESS_MODE_DISABLED
	for _index in QUEUE.RESERVE_MODEL_LIMIT:
		_dispose_borrowed(reserve.take_normal_model(first))
	for _index in QUEUE.RESERVE_MODEL_LIMIT:
		reserve._process(0.016)
	_check(reserve.get_snapshot().reserved_models == 8, "one busy route can occupy all eight slots")
	for _index in QUEUE.RESERVE_MODEL_LIMIT:
		_dispose_borrowed(reserve.take_normal_model(second))
	reserve._process(0.030)
	_check(reserve.get_snapshot().reserved_models == 8, "slow frame does not evict any model")
	var bounded := true
	for _index in 2 * QUEUE.RESERVE_MODEL_LIMIT:
		var before := int(reserve.get_snapshot().reserved_models)
		reserve._process(0.016)
		var after := int(reserve.get_snapshot().reserved_models)
		bounded = bounded and after <= QUEUE.RESERVE_MODEL_LIMIT and absi(after - before) <= 1
	_check(bounded, "full reserve rebalances one offline operation per frame")
	var hits := 0
	for _index in QUEUE.RESERVE_MODEL_LIMIT:
		var visual := reserve.take_normal_model(second)
		if visual != null and not visual.is_inside_tree() and visual.scene_file_path == second:
			hits += 1
		_dispose_borrowed(visual)
	_check(hits == 8, "newly requested models replace excess stock without entering the tree")
	var routes: Array[String] = [first, first, second, first, second, first, first, first]
	for path in routes:
		_dispose_borrowed(reserve.take_normal_model(path))
	for _index in QUEUE.RESERVE_MODEL_LIMIT:
		reserve._process(0.016)
	hits = 0
	for path in routes:
		var visual := reserve.take_normal_model(path)
		if visual != null and visual.scene_file_path == path:
			hits += 1
		_dispose_borrowed(visual)
	_check(hits == 8, "mixed six and two checkouts preserve the requested split")
	reserve.free()


func _dispose_borrowed(visual: Node3D) -> void:
	if visual != null:
		visual.free()


func _check_eye_materials() -> void:
	var left := StrongVariantEyeGlow3D.new()
	var right := StrongVariantEyeGlow3D.new()
	for glow in [left, right]:
		glow.build([Vector3.ZERO, Vector3.RIGHT])
	var pair := left.get_eyes()
	var peer := right.get_eyes()[0]
	_check(pair[0].mesh == peer.mesh and left.get_node("HaloEyeGlowL").mesh == right.get_node("HaloEyeGlowL").mesh,
			"matching eyes share geometry and the fixed glow halo")
	var pulse := pair[0].get_active_material(0) as StandardMaterial3D
	var other := peer.get_active_material(0) as StandardMaterial3D
	var initial := other.emission_energy_multiplier
	left._process(StrongVariantEyeGlow3D.PULSE_PERIOD_SEC * 0.25)
	_check(pulse == pair[1].get_active_material(0) and pulse != other
			and pulse.emission_energy_multiplier != initial and other.emission_energy_multiplier == initial,
			"the two eyes pulse together without changing another actor")
	left.free()
	right.free()
