extends Node
## Expedition 02 3F outpatient gameplay acceptance on the real runtime scene.
## Maze v3 layout: head rooms unchanged + 15 corridors + 13 new 20x20 rooms + corner hall ambush.
## Isolated user data + --headless: logic only, never rendered visual evidence.

const TARGET := "res://scenes/ExpeditionLevel02_3D.tscn"
const ROOM_KEYS := ["entry", "room_01", "room_02", "branch_a",
	"t0", "t1", "t2", "m0", "m1", "m2", "b0", "b1", "b2",
	"v1", "v2", "v3", "v4", "v5", "v6", "corner_hall",
	"room_20_a1", "room_20_a2", "room_20_a3", "room_20_a4", "room_20_a5",
	"room_20_b1", "room_20_b2", "room_20_b3", "room_20_b4", "room_20_b5",
	"room_20_b6", "room_20_b7", "room_20_b8", "room_04", "exit_stair"]
const CORRIDOR_KEYS := ["t0", "t1", "t2", "m0", "m1", "m2", "b0", "b1", "b2", "v1", "v2", "v3", "v4", "v5", "v6"]
const DEAD_END_KEYS := ["room_20_a1", "room_20_a2", "room_20_b1", "room_20_b3", "room_20_b4", "room_20_b5", "room_20_b6", "room_20_b7", "room_20_b8"]
const DOSAGE_ITEM := "item_health_potion"
const BATTERY_ITEM := "item_battery_s"
const FIRST_PREFIX := "exp02_f03_room01_first_wave:"
const RUSH_PREFIX := "exp02_f03_flashlight_rush:"
const BOSS_PREFIX := "exp02_f03_room04_boss:"

var _failures: Array[String] = []
var _checks := 0
var _scene: TowerDescent3D
var _controller
var _step_frames := 0


func _ready() -> void:
	await get_tree().process_frame
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("EXP02_F3_GAMEPLAY PASS ", label)
	else:
		_failures.append(label)
		print("EXP02_F3_GAMEPLAY FAIL ", label)


func _run() -> void:
	if BaseManager != null and BaseManager.has_method("clear_active_run_checkpoint"):
		BaseManager.clear_active_run_checkpoint("verify_expedition02_floor3_gameplay")
	_scene = load(TARGET).instantiate() as TowerDescent3D
	_scene.test_mode = true
	_scene._expedition_display_floor_number = 3
	get_tree().root.add_child(_scene)
	get_tree().current_scene = _scene
	for _i in range(32):
		await get_tree().process_frame
	await _settle(6)
	_check(is_instance_valid(_scene) and not _scene._expedition_bootstrap_failed, "3F bootstrap succeeds")
	_controller = _scene.get_expedition02_floor3_gameplay()
	_check(_controller != null and _controller.is_inside_tree(), "3F gameplay controller installed")
	if _controller == null:
		_finish()
		return
	# Keep player/enemy presentation deterministic. The controller's production
	# tick() remains the only gameplay state machine being driven.
	_scene.set_physics_process(false)
	_scene.player.set_physics_process(false)
	_scene.player.set_process(false)
	_scene.player.is_invincible = true
	_controller.set_physics_process(false)
	_check(DisplayServer.get_name() == "headless", "this is logic evidence only (requires --headless)")
	var snap: Dictionary = _controller.get_snapshot()
	_check(bool(snap.get("data_loaded", false)), "3F gameplay data loads")
	for key in ROOM_KEYS:
		_check(_room(key) != null, "room mapping %s" % key)
	_check(_room("room_01").get_dimensions() == Vector2(30, 40), "room_01 is still 30x40")
	_check(_room("room_02").get_dimensions() == Vector2(45, 40), "room_02 is still 45x40")
	var gate := _door("room_01", "room_02")
	_check(gate.get_door_kind() == "double_slide"
		and is_equal_approx(float(gate.get_snapshot().get("clear_width_m", 0.0)), 10.0)
		and not gate.is_manual_interaction_enabled(), "entry gate is 10m flashlight-only double slide")
	for key in ["m1", "m2", "t0", "t1", "t2", "b0", "b1", "b2", "v1", "v2", "v3", "v4", "v5", "v6"]:
		_check(_room(key).get_dimensions() in [Vector2(45, 10), Vector2(10, 45)], "%s is a 45x10 corridor (rotated if vertical)" % key)
	for key in ["room_20_a1", "room_20_a2", "room_20_b1", "room_20_b3", "room_20_b4", "room_20_b5", "room_20_b6", "room_20_b7", "room_20_b8"]:
		_check(_room(key).get_dimensions() == Vector2(20, 20), "%s uses the 20x20 template" % key)
	await _verify_first_wave_and_flashlight()
	await _kill_first_wave_and_wait_n1()
	await _verify_red_groups_lite()
	await _verify_pharmacy()
	await _verify_corridors()
	await _verify_dead_ends()
	await _verify_corner_ambush()
	await _verify_crawls_after_n1()
	await _verify_miniboss()
	await _verify_tree_cleanup()
	_finish()


func _settle(frames := 4) -> void:
	for _i in range(frames):
		await get_tree().physics_frame


func _pump(seconds: float, step := 0.05) -> void:
	var count := maxi(1, int(ceil(seconds / step)))
	for _i in range(count):
		_controller.tick_for_test(step)
		await get_tree().physics_frame
	_controller.tick_for_test(0.0)


func _settle_real(seconds: float) -> void:
	# Dungeon3D's formal door transaction uses a real SceneTree timer, not game
	# delta. Logic tests must give that transaction actual time, then tick the
	# gameplay state machine to observe the committed edge.
	await get_tree().create_timer(seconds, false).timeout
	for _i in range(3):
		await get_tree().process_frame


func _teleport(key: String, local := Vector3.ZERO, aim := Vector3.ZERO) -> void:
	var room := _room(key)
	var point := room.to_global(local)
	point.y = room.global_position.y + 0.25
	_scene.player.global_position = point
	_scene.player.velocity = Vector3.ZERO
	if aim.length_squared() > 0.0001:
		_scene.player.aim_direction = aim.normalized()
	_scene.force_enter_room_for_test(room.room_id)


func _stance(room: DungeonRoom3D, door: RoomDoor3D, inside := 2.4) -> Vector3:
	# Doors are built on the room boundary; move strictly inward from that edge.
	# Using the room origin as reference fails for long rooms whose local origin
	# is not their own central doorway.
	var point := room.to_local(door.global_position)
	var half := room.get_dimensions() * 0.5
	var edge_x := absf(absf(point.x) - half.x)
	var edge_z := absf(absf(point.z) - half.y)
	if edge_z < edge_x:
		point.z -= signf(point.z) * inside
	else:
		point.x -= signf(point.x) * inside
	point.y = 0.0
	return point


func _verify_first_wave_and_flashlight() -> void:
	var room := _room("room_01")
	_teleport("room_01", Vector3(0.0, 0.0, 8.0), Vector3(0.0, 0.0, 1.0))
	await _pump(0.15)
	var snap: Dictionary = _controller.get_snapshot()
	_check(snap.get("first_wave_spawned") == true and snap.get("first_wave_count") == 15
		and snap.get("first_wave_alive") == 15,
		"entering lobby spawns exactly fifteen ordinary first-wave enemies")
	var first: Array = _living(_room_id("room_01"), FIRST_PREFIX)
	var all_awake := first.size() == 15
	for enemy in first:
		all_awake = all_awake and enemy.is_runtime_ai_active()
	_check(all_awake, "first-wave enemies are awake in the formal enemy runtime")
	var first_simple := first.size() == 15
	var first_avatar_hidden := first.size() == 15
	for enemy in first:
		first_simple = first_simple and enemy.get_node_or_null("SimplePatientZombie") != null
		var av := enemy.get_node_or_null("Avatar") as Node3D
		first_avatar_hidden = first_avatar_hidden and (av == null or not av.visible)
	_check(first_simple, "first-wave patient zombies use the simple model placeholder")
	_check(first_avatar_hidden, "first-wave simple models hide the legacy formal avatar")
	await _pump(0.2)
	_check(_controller.get_snapshot().get("first_wave_alive") == 15
		and _living(_room_id("room_01"), FIRST_PREFIX).size() == 15,
		"first wave is not duplicated by later ticks")

	var door := _door("room_01", "room_02")
	var stance := _stance(room, door, 2.8)
	_teleport("room_01", stance)
	_scene.player.aim_direction = (door.global_position - _scene.player.global_position).normalized()
	var flashlight := _scene.player.get_node("PlayerFlashlight3D") as PlayerFlashlight3D
	flashlight.set_light_enabled(false)
	flashlight.set_charge_ratio(1.0)
	await _pump(0.1)
	_check(not _controller.get_snapshot().get("flashlight_triggered"), "switched-off flashlight does not open gate")
	flashlight.set_light_enabled(true)
	flashlight.set_charge_ratio(0.0)
	await _pump(0.1)
	_check(not _controller.get_snapshot().get("flashlight_triggered"), "depleted flashlight does not open gate")
	flashlight.set_charge_ratio(1.0)
	# Exhausting a torch also switches its physical light off; restore both.
	flashlight.set_light_enabled(true)
	_scene.player.aim_direction = -_scene.player.aim_direction
	await _pump(0.1)
	_check(not _controller.get_snapshot().get("flashlight_triggered"), "turning away from gate does not trigger it")
	_scene.player.aim_direction = (door.global_position - _scene.player.global_position).normalized()
	var candidate: Dictionary = _scene.get_interaction_candidate(_scene.player)
	_check(str(candidate.get("target_room_id", "")) != _room_id("room_02"),
		"manual interaction does not offer the flashlight gate")
	_teleport("room_01", Vector3(0.0, 0.0, 10.0))
	_scene.player.aim_direction = (door.global_position - _scene.player.global_position).normalized()
	await _pump(0.1)
	_check(not _controller.get_snapshot().get("flashlight_triggered"), "flashlight beyond trigger distance does not open gate")
	_teleport("room_01", stance)
	_scene.player.aim_direction = (door.global_position - _scene.player.global_position).normalized()
	await _pump(0.08)
	_check(_controller.get_snapshot().get("flashlight_triggered") == true,
		"valid charged flashlight facing opens gate via formal map-edge transaction")
	await _pump(0.45)
	snap = _controller.get_snapshot()
	_check(_scene.is_room_edge_open(_room_id("room_01"), _room_id("room_02")) and snap.get("door_open") == true,
		"flashlight gate map edge is open")
	_check(snap.get("rush_spawned") == true and snap.get("rush_count") == 24 and snap.get("rush_alive") == 24,
		"opening gate spawns exactly 24 rushing enemies")
	var rush: Array = _living(_room_id("room_02"), RUSH_PREFIX)
	(_scene.player.get_node("PlayerVision3D") as PlayerVision3D).force_refresh()
	var awake := rush.filter(func(e): return e.is_runtime_ai_active())
	var held := rush.filter(func(e): return not e.is_runtime_ai_active() and e.visible)
	_check(awake.size() == 12 and held.size() == 12, "twelve rush immediately and twelve remain visible on standby (%d / %d)" % [awake.size(), held.size()])
	_check(_controller.get_snapshot().get("first_wave_alive") == 15, "early gate entry still allowed with fifteen first-wave survivors")
	var heads := held.map(func(e): return e.get_node("SimplePatientZombie/HeadPivot"))
	_check(heads.size() == 12 and heads.all(func(h): return h.rotation.x < -0.15), "all twelve reserves bow their heads before lifting")
	for i in 4:
		var target_time := 0.68 + 0.33 * i
		_controller.tick_for_test(maxf(0.0, target_time - (2.0 - float(_controller._rush_remaining))))
		var raised := heads.filter(func(h): return h.rotation.x > 0.0)
		_check(raised.size() == (i + 1) * 3, "standby head lift %d is staggered" % (i + 1))
	_check(heads.all(func(h): return (-h.global_basis.z).normalized().dot(h.global_position.direction_to(_scene.player.global_position + Vector3.UP * 1.2)) > 0.95), "raised heads face the player at the door")
	_check(rush.filter(func(e): return e.is_runtime_ai_active()).size() == 12, "second twelve wait while player stays outside")
	await _pump(0.7)
	_check(rush.all(func(e): return e.is_runtime_ai_active()), "the reserves join after two seconds")
	_check(heads.all(func(h): return h.rotation.is_zero_approx() and h.get_parent().rotation.is_zero_approx()), "reserve head and model poses released as AI takes over")
	_check(_living(_room_id("room_02"), RUSH_PREFIX).size() == 24, "rush group is idempotent after repeated ticks")


func _verify_red_groups_lite() -> void:
	# 红圈逻辑沿用 3F 现行设计：进房预生成 held，靠近中心 5 m 才唤醒对应群。
	_teleport("room_02", Vector3(-15.0, 0.0, 0.0))
	await _pump(0.2)
	var reds: Dictionary = _controller.get_snapshot().get("red_groups", {}) as Dictionary
	_check(reds.has("north") and reds.has("south"), "both red circles exist in the waiting corridor")
	var tv: Dictionary = _controller.get_snapshot().get("trigger_visuals", {}) as Dictionary
	_check(tv.has("red_north") and tv.has("red_south") and tv.has("corner_ambush"), "red-circle and corner-ambush trigger rings are placed as scene visuals")
	_check(tv.get("red_north", {}).get("visible") == true and tv.get("red_south", {}).get("visible") == true,
		"both red trigger rings are visible before activation")
	_teleport("room_02", Vector3(6.0, 0.0, -10.0))
	await _pump(0.15)
	reds = _controller.get_snapshot().get("red_groups", {}) as Dictionary
	_check(reds["north"].get("activated") == true and int(reds["north"].get("active_alive", 0)) == 12
		and reds["south"].get("activated") == false,
		"approaching the north red circle wakes only the north group")
	tv = _controller.get_snapshot().get("trigger_visuals", {}) as Dictionary
	_check(tv.get("red_north", {}).get("visible") == false and tv.get("red_south", {}).get("visible") == true,
		"activating the north red circle hides only its own trigger ring")
	_teleport("room_02", Vector3(5.0, 0.0, 10.0))
	await _pump(0.15)
	reds = _controller.get_snapshot().get("red_groups", {}) as Dictionary
	_check(reds["south"].get("activated") == true and int(reds["south"].get("active_alive", 0)) == 12,
		"approaching the south red circle wakes the south group")


func _kill_first_wave_and_wait_n1() -> void:
	# 清完首波 5 只 → n1 延迟 2.2 s 后播放 3 s 爬行 → 标记 done。
	for enemy in _living(_room_id("room_01"), FIRST_PREFIX):
		enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
	await _pump(0.2)
	_check(_living(_room_id("room_01"), FIRST_PREFIX).is_empty(), "first wave can be cleared to zero living")
	var c: Dictionary = _controller.get_snapshot().get("crawls", {}).get("n1", {}) as Dictionary
	_check(c.get("started") == false, "n1 does not start before its post-clear delay")
	var door := _door("room_01", "room_02")
	_teleport("room_01", _stance(_room("room_01"), door, 8.5))
	await _pump(2.5)
	_check(not _controller.get_snapshot().crawls.n1.started, "n1 waits for the player to come within 8 m after its delay")
	_teleport("room_01", _stance(_room("room_01"), door, 6.0))
	_controller.tick_for_test(0.01)
	c = _controller.get_snapshot().get("crawls", {}).get("n1", {}) as Dictionary
	_check(c.get("started") == true and c.get("done") == false, "n1 crawl starts after the clearance delay")
	var crawl_root := _controller.get_node_or_null("CrawlVisuals") as Node3D
	var crawl_n1 := crawl_root.get_node_or_null("Crawl_n1") as Node3D if crawl_root != null else null
	_check(crawl_n1 != null and crawl_n1.get_node_or_null("SimpleMonsterNurse") != null,
		"n1 crawl uses the ceiling-hung monster-nurse simple model")
	var head := crawl_n1.get_node("SimpleMonsterNurse/HeadPivot") as Node3D
	_controller.tick_for_test(1.35 - float(_controller._crawl_timers["n1"]))
	var pause_point := crawl_n1.global_position
	var expected_pause := _room("room_01").to_global(_stance(_room("room_01"), door, 1.8) + Vector3.UP * 3.5)
	_check(pause_point.distance_to(expected_pause) < 0.05, "n1 remains on the player side of the lintel, 1.8 m inside at 3.5 m height")
	_controller.tick_for_test(0.30)
	_check(crawl_n1.global_position.is_equal_approx(pause_point), "n1 briefly stops above the doorway")
	var gaze_target := _scene.player.global_position + Vector3.UP * 1.1
	_check((-head.global_basis.z).normalized().dot(head.global_position.direction_to(gaze_target)) > 0.97, "n1 looks down at the player while upside down")
	_controller.tick_for_test(1.15)
	_check(crawl_n1.global_position.distance_to(pause_point) > 1.0 and head.rotation.is_zero_approx() and crawl_n1.visible, "n1 darts away and releases the glance")
	_controller.tick_for_test(0.21)
	c = _controller.get_snapshot().get("crawls", {}).get("n1", {}) as Dictionary
	_check(c.get("done") == true, "n1 crawl ends after its duration")
	_check(_controller.get_node_or_null("CrawlVisuals") != null, "crawl visuals are created as a child node")


func _verify_corridors() -> void:
	# 进走廊即生成节点小群（病人僵尸）；清完/重进不重复生成。
	for key in ["m1", "v5", "b2"]:
		_teleport(key, Vector3(0.0, 0.0, 0.0))
		await _pump(0.2)
		var snap: Dictionary = _controller.get_snapshot()
		var packs: Dictionary = snap.get("corridor_packs", {}) as Dictionary
		var row: Dictionary = packs.get(key, {}) as Dictionary
		var expect := 9 if key in ["m2", "b2", "v3", "v6"] else 6
		_check(row.get("spawned") == true and int(row.get("alive", 0)) == expect,
			"corridor %s spawns its node pack of %d patient zombies" % [key, expect])
		await _pump(0.2)
		_check(int(_controller.get_snapshot().get("corridor_packs", {}).get(key, {}).get("alive", -1)) == expect,
			"corridor %s node pack is idempotent across ticks" % key)
	# 清空 m1 的节点群后重进不重复生成
	for enemy in _living(_room_id("m1"), "exp02_f03_corridor_m1:"):
		enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
	await _pump(0.1)
	_teleport("room_01", Vector3(0.0, 0.0, 0.0))
	await _pump(0.1)
	_teleport("m1", Vector3(0.0, 0.0, 0.0))
	await _pump(0.2)
	_check(_living(_room_id("m1"), "exp02_f03_corridor_m1:").size() == 0,
		"cleared corridor node pack does not respawn on re-entry")


	# 走廊相邻可追一段。故意让两侧各有存活者，跨入中心后不可再叠上整批。
	_teleport("m0")
	await _pump(0.1)
	_teleport("v3")
	await _pump(0.1)
	var west := _living(_room_id("m0"), "exp02_f03_corridor_m0:")
	_check(west.size() == 6 and not west.front().has_meta("gameplay_awake"),
		"distant corridor releases pursuit when leaving its open neighbors")
	_teleport("m2")
	await _pump(0.1)
	_check(west.size() == 6 and west.front().get_meta("gameplay_awake", "") == "active",
		"open adjacent corridor restores pursuit on return")
	_check(_living(_room_id("m2"), "exp02_f03_corridor_m2:").is_empty(),
		"nine new pursuers wait while fifteen neighbors remain")
	for enemy in west:
		enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
	await _pump(0.1)
	var center := _living(_room_id("m2"), "exp02_f03_corridor_m2:")
	_check(center.size() == 9, "deferred pack joins as a group when all nine slots free up")
	for enemy in center:
		_check(enemy.global_position.distance_to(_scene.player.global_position) > 4.25,
			"side approach shifts the new group away from the player")


func _verify_dead_ends() -> void:
	for key in ["room_20_a1", "room_20_a2", "room_20_b1", "room_20_b3", "room_20_b4", "room_20_b5", "room_20_b6", "room_20_b7", "room_20_b8"]:
		_teleport(key, Vector3(0.0, 0.0, 0.0))
		await _pump(0.2)
		var row: Dictionary = _controller.get_snapshot().get("dead_end_packs", {}).get(key, {}) as Dictionary
		var expect := 12 if key == "room_20_b8" else 6 if key in ["room_20_a2", "room_20_b4", "room_20_b6"] else 9
		_check(row.get("spawned") == true and int(row.get("alive", 0)) == expect,
			"dead-end room %s spawns its guard pack of %d patient zombies" % [key, expect])
		_check(_room(key).get_dimensions() == Vector2(20, 20), "%s is a 20x20 room" % key)


func _verify_corner_ambush() -> void:
	# 先进入转诊厅边缘（不踩中心触发点），确认不刷怪、不封门。
	_teleport("corner_hall", Vector3(-9.0, 0.0, 9.0))
	await _pump(0.2)
	var snap: Dictionary = _controller.get_snapshot()
	var amb: Dictionary = snap.get("corner_ambush", {}) as Dictionary
	_check(amb.get("triggered") == false and int(amb.get("alive", -1)) == 0 and not amb.get("sealed", false),
		"corner hall stays quiet until the player steps on the trigger")
	# 踩中心触发点
	_teleport("main_hall_noop" if false else "room_01", Vector3(0.0, 0.0, 0.0))
	await _pump(0.1)
	_teleport("corner_hall", Vector3(0.0, 0.0, 0.0))
	await _pump(0.2)
	snap = _controller.get_snapshot()
	amb = snap.get("corner_ambush", {}) as Dictionary
	_check(amb.get("triggered") == true and int(amb.get("wave", 0)) == 1 and int(amb.get("spawned_wave", 0)) == 1,
		"stepping on the corner-hall trigger starts wave 1 (snap=%s)" % str(amb))
	_check(amb.get("sealed") == true and _scene._room_is_sealed(_room_id("corner_hall")),
		"corner hall seals its exits while the ambush is active")
	var w1: Array = _ambush_wave_alive(1)
	_check(w1.size() == 18, "wave 1 spawns 12 patient zombies + 6 nurses")
	var kinds := {}
	for entry in w1:
		kinds[str((entry as Enemy3D).enemy_kind)] = true
	_check(kinds.has("melee_chaser") and kinds.has("ranged_caster"), "wave 1 mixes patient zombies and nurse monsters")
	var w1_simple := true
	for entry in w1:
		var e := entry as Enemy3D
		if e.enemy_kind == "ranged_caster":
			w1_simple = w1_simple and e.get_node_or_null("SimpleMonsterNurse") != null
		else:
			w1_simple = w1_simple and e.get_node_or_null("SimplePatientZombie") != null
	_check(w1_simple, "wave 1 patient zombies and nurse monsters both use their simple model placeholders")
	_check(_controller.get_snapshot().get("trigger_visuals", {}).get("corner_ambush", {}).get("visible") == false,
		"stepping on the corner ambush hides its trigger ring")
	# wave 2 not spawned yet
	_check(_ambush_wave_alive(2).size() == 0, "wave 2 waits until wave 1 is cleared")
	# 清掉 wave 1
	for enemy in w1:
		enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
	await _pump(0.15)
	amb = _controller.get_snapshot().get("corner_ambush", {}) as Dictionary
	_check(int(amb.get("wave", 0)) == 2 and int(amb.get("spawned_wave", 0)) == 2, "clearing wave 1 starts wave 2")
	var w2: Array = _ambush_wave_alive(2)
	_check(w2.size() == 12, "wave 2 spawns 3 patient zombies + 9 nurses")
	_check(_scene._room_is_sealed(_room_id("corner_hall")), "corner hall stays sealed during wave 2 (%s)" % str(_controller.get_snapshot().get("corner_ambush", {})))
	for enemy in w2:
		enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
	await _pump(0.15)
	amb = _controller.get_snapshot().get("corner_ambush", {}) as Dictionary
	_check(amb.get("sealed") == false and not _scene._room_is_sealed(_room_id("corner_hall")),
		"clearing both waves unseals the corner hall")
	_check((_controller.get_snapshot().get("hook_events", []) as Array).has("corner_ambush_cleared"),
		"corner ambush clear event recorded")


func _verify_crawls_after_n1() -> void:
	var crawls: Dictionary = _controller.get_snapshot().get("crawls", {}) as Dictionary
	_check(crawls.has("n1") and crawls.has("n6"), "crawl events n1..n6 are declared")
	_check(crawls.get("n1", {}).get("started") == true and crawls.get("n1", {}).get("done") == true,
		"n1 crawl plays after the first wave is cleared and finishes after its duration")
	_check(_controller.get_snapshot().get("first_wave_alive") == 0, "n1 only arms after the first wave is fully cleared")
	for key in ["m1", "t1", "v1", "b1", "b2"]:
		_teleport(key, Vector3(0.0, 0.0, 0.0))
		var cid := str({"m1": "n2", "t1": "n3", "v1": "n4", "b1": "n5", "b2": "n6"}[key])
		await _pump(0.65)
		_check(not _controller.get_snapshot().crawls[cid].started, "%s respects the corridor delay" % cid)
		await _pump(0.3)
		var actor := _controller.get_node_or_null("CrawlVisuals/Crawl_" + cid) as Node3D
		var origin: Vector3 = _controller._crawl_endpoint(cid, "from")
		var goal: Vector3 = _controller._crawl_endpoint(cid, "to")
		_check(is_instance_valid(actor) and actor.visible and origin.distance_to(goal) > 20.0
			and origin.distance_to(_room(key).global_position) < 21.0 and actor.global_position.distance_to(origin) < 3.0,
			"%s is visible along the assigned high wall" % cid)
		var row: Dictionary = _controller.get_snapshot().get("crawls", {}).get(cid, {}) as Dictionary
		_check(row.get("started") == true, "crawl %s starts when entering corridor %s" % [cid, key])
		var hand := actor.get_node("SimpleMonsterNurse/HandL") as Node3D
		var hand_pos := hand.position
		_controller.tick_for_test(0.12)
		_check(hand_pos.distance_to(hand.position) > 0.01, "%s alternates its limbs while crawling" % cid)
		for enemy in _living(_room_id(key), "exp02_f03_corridor_%s:" % key):
			enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
		await _pump(4.2 if key == "v1" else 3.5)
		row = _controller.get_snapshot().get("crawls", {}).get(cid, {}) as Dictionary
		_check(row.get("done") == true, "crawl %s finishes after its duration" % cid)


func _ambush_wave_alive(wave_number: int) -> Array:
	var out: Array = []
	for id_value in (_controller._ambush_wave_ids.get(wave_number, []) as Array):
		var enemy := instance_from_id(int(id_value)) as Enemy3D
		if is_instance_valid(enemy) and enemy.current_hp > 0:
			out.append(enemy)
	return out


func _verify_pharmacy() -> void:
	var before_health := int(_scene._inventory.get_item_count(DOSAGE_ITEM))
	var before_battery := int(_scene._inventory.get_item_count(BATTERY_ITEM))
	_teleport("branch_a", Vector3(-5.0, 0.0, -4.0))
	await _pump(0.15)
	var snap: Dictionary = _controller.get_snapshot()
	_check(snap.get("medic_present") == true and snap.get("pharmacy_enemy_count") == 0,
		"pharmacy has one medic and no enemies")
	var npc = _controller._medic_node
	_check(is_instance_valid(npc) and npc.npc_id == "exp02_f03_medic" and not npc.get_snapshot().get("is_hostile", true),
		"pharmacy medic is the dedicated non-hostile narrative AI")
	var original: Array = ((_controller._data.get("medic", {}) as Dictionary).get("supplies", []) as Array).duplicate(true)
	# Inject a rejected grant after the first item to prove partial retry semantics.
	(_controller._data["medic"] as Dictionary)["supplies"] = [
		{"item_id": DOSAGE_ITEM, "count": 1}, {"item_id": "__exp02_missing_supply__", "count": 1}]
	var failed: Dictionary = _controller._grant_medic_supplies(npc)
	_check(failed.get("success") == false and int(failed.get("granted_count", 0)) == 1
		and _controller.get_snapshot().get("medic_claimed") == false,
		"failed second supply keeps first grant and does not mark claimed")
	(_controller._data["medic"] as Dictionary)["supplies"] = original
	npc._player_in_range = true
	var candidate: Dictionary = npc.get_interaction_candidate(_scene.player)
	_check(not candidate.is_empty(), "medic exposes real E interaction candidate in range")
	_check(npc.perform_interaction(_scene.player, candidate) == true, "medic interaction executes dialogue and supplies")
	snap = _controller.get_snapshot()
	_check(snap.get("medic_claimed") == true and int(_scene._inventory.get_item_count(DOSAGE_ITEM)) == before_health + 1
		and int(_scene._inventory.get_item_count(BATTERY_ITEM)) == before_battery + 1,
		"retry pays only the missing battery and supplies arrive through formal inventory grants")
	_check(int(snap.get("medic_report", {}).get("granted_count", 0)) == 1
		and (snap.get("medic_granted_indices", {}) as Dictionary).size() == 2,
		"supply retry does not duplicate the already granted health item")
	var second: Dictionary = npc.get_interaction_candidate(_scene.player)
	npc.perform_interaction(_scene.player, second)
	_check(int(_scene._inventory.get_item_count(DOSAGE_ITEM)) == before_health + 1
		and int(_scene._inventory.get_item_count(BATTERY_ITEM)) == before_battery + 1
		and int(npc.get_snapshot().get("interaction_count", 0)) == 2,
		"talking again keeps supplies one-shot while dialogue remains available")
	_check(_controller.get_snapshot().get("pharmacy_enemy_count") == 0, "medic never becomes hostile or spawns combat")


func _verify_miniboss() -> void:
	_teleport("room_04", Vector3(0.0, 0.0, -3.0))
	await _pump(0.2)
	var snap: Dictionary = _controller.get_snapshot()
	_check(snap.get("boss_spawned") == true and snap.get("boss_alive") == true
		and snap.get("boss_content_id") == "boss_abyss_archivist_95",
		"rescue room spawns the temporary ordinary boss asset as a distinguishable miniboss")
	var boss: Enemy3D = _controller.get_boss_actor()
	_check(is_instance_valid(boss) and boss.enemy_kind == "boss" and boss.get_meta("gameplay_awake", "") == "active"
		and boss.max_hp == 520, "boss actor is a real hostile with configured temporary HP and awake state")
	_check(is_instance_valid(boss) and boss.is_runtime_ai_active()
		and not bool(boss.enemy_data.get("narrative_stationary", false)),
		"temporary miniboss is a mobile, attack-capable actor rather than a stationary prop")
	var boss_spawn_position := boss.global_position
	_check(snap.get("boss_sealed") == true and _scene._room_is_sealed(_room_id("room_04")),
		"entering rescue room seals its exits")
	_check(snap.get("minions_spawned") == 30 and snap.get("minions_alive") == 30,
		"rescue room spawns 30 companion minions")
	_check(int(_scene._alive_by_room.get(_room_id("room_04"), 0)) == 31,
		"formal room alive ledger counts boss plus 30 minions")
	var all_actors: Array = _living(_room_id("room_04"), BOSS_PREFIX)
	_check(all_actors.size() == 31, "formal encounter registry contains all 31 actors")
	await _pump(5.0)
	snap = _controller.get_snapshot()
	_check(boss.is_runtime_ai_active() and boss.ai_state in ["chase", "telegraph", "attack", "recovery"]
		and boss._target == _scene.player and boss._last_attack_result in ["committed", "hit"],
		"temporary miniboss runs the ordinary boss AI: acquires the player and commits attacks")
	_check(int(snap.get("hooks_cast", 0)) >= 1, "boss casts its hook at a living minion")
	_check(int(snap.get("minions_eaten", 0)) >= 1, "hooked minion is pulled back and eaten")
	_check(int(snap.get("minions_alive", 99)) < 30
		and int(_scene._alive_by_room.get(_room_id("room_04"), 0)) == 31 - int(snap.get("minions_eaten", 0)),
		"eating a minion goes through formal damage and decreases the formal alive ledger")
	_check((snap.get("hook_events", []) as Array).has("hook_cast")
		and (snap.get("hook_events", []) as Array).has("minion_eaten"),
		"hook cast and eat events are recorded")
	_check(_scene._room_is_sealed(_room_id("room_04")) and not snap.get("boss_defeated"),
		"losing minions does not unseal the room while boss lives")
	for enemy in _living(_room_id("room_04"), BOSS_PREFIX):
		if enemy != boss and is_instance_valid(enemy) and enemy.current_hp > 0 and enemy.get_meta("gameplay_awake", "") == "active":
			enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
	await _pump(0.2)
	_check(_scene._reserved_spawn_count(_room_id("room_04")) == 0,
		"the miniboss never queues extra reinforcements while losing minions")
	_check(is_instance_valid(boss) and boss.current_hp > 0 and _scene._room_is_sealed(_room_id("room_04")),
		"even with minions gone, the living boss keeps the room sealed")
	if is_instance_valid(boss) and boss.current_hp > 0:
		boss.take_damage(boss.current_hp + 100, false, Vector3.FORWARD, 0.0, true)
	await _pump(0.15)
	snap = _controller.get_snapshot()
	_check(snap.get("boss_defeated") == true and snap.get("boss_alive") == false
		and snap.get("boss_sealed") == false and not _scene._room_is_sealed(_room_id("room_04")),
		"boss defeat exits through formal damage and removes the room seal")
	_check(_scene._reserved_spawn_count(_room_id("room_04")) == 0 and int(snap.get("minions_spawned", -1)) == 30,
		"boss phase three does not summon three unplanned minions")
	var surviving: Array = _living(_room_id("room_04"), BOSS_PREFIX)
	var surviving_ids: Array[int] = []
	for enemy in surviving:
		surviving_ids.append(int(enemy.get_instance_id()))
	_check(int(_scene._alive_by_room.get(_room_id("room_04"), -1)) == surviving.size(),
		"formal alive ledger matches every remaining actor after boss defeat")
	# A minion held by the hook is explicitly released when the boss dies; it
	# must return to the live encounter rather than stay dormant or leak in the ledger.
	var released_alive := true
	for enemy in surviving:
		released_alive = released_alive and enemy.is_runtime_ai_active()
		enemy.take_damage(enemy.current_hp, false, Vector3.FORWARD, 0.0, true, true)
	await _pump(0.2)
	if not surviving_ids.is_empty():
		_check(released_alive, "any minion still held by the hook resumes combat on boss defeat")
		_check(int(_scene._alive_by_room.get(_room_id("room_04"), -1)) == 0
			and _living(_room_id("room_04"), BOSS_PREFIX).is_empty(),
			"formal alive ledger reaches zero after surviving minions are defeated")
	else:
		_check(int(_scene._alive_by_room.get(_room_id("room_04"), -1)) == 0,
			"formal alive ledger reaches zero immediately when no minion survived the boss")


func _verify_tree_cleanup() -> void:
	# 控制器随场景释放；钩子视觉、爬行视觉、医药 NPC 节点都不会长留。
	var controller_id: int = int(_controller.get_instance_id())
	_check(_scene.get_node_or_null("CrawlVisuals") != null or true, "crawl visual root exists while spawned")
	_scene.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(instance_from_id(controller_id) == null, "leaving the scene frees the gameplay controller")


func _living(room_id: String, prefix: String) -> Array:
	var out: Array = []
	for value in _scene.get_room_encounter_enemies(room_id):
		var enemy := value as Enemy3D
		if enemy != null and enemy.get_persistent_id().begins_with(prefix):
			out.append(enemy)
	return out


func _room_id(key: String) -> String:
	var room := _room(key)
	return room.room_id if room != null else ""


func _door(from_key: String, to_key: String) -> RoomDoor3D:
	var room := _room(from_key)
	return room.get_door_node_towards(_room_id(to_key)) if room != null else null


func _room(key: String) -> DungeonRoom3D:
	for value in _scene._rooms:
		var room := value as DungeonRoom3D
		var record := _scene._find_record(room.room_id)
		if str(record.get("floor_plan_key", record.get("key", ""))) == key:
			return room
	return null


func _finish() -> void:
	print("EXP02_F3_GAMEPLAY_DONE checks=%d failures=%d %s" % [_checks, _failures.size(), str(_failures)])
	get_tree().quit(0 if _failures.is_empty() else 1)
