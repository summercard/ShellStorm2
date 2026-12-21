extends Node
## Expedition 02 3F gameplay install through the real loading screen handoff.
## Isolated APPDATA/LOCALAPPDATA required; headless is logic evidence only.

const LOADING_PATH := "res://scenes/ExpeditionLoadingScreen.tscn"
const TARGET_SCENE := "res://scenes/ExpeditionLevel02_3D.tscn"
const TARGET_LEVEL := "expedition_02"

var _checks := 0
var _failures: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("EXP02_F3_LOADING PASS ", label)
	else:
		_failures.append(label)
		print("EXP02_F3_LOADING FAIL ", label)


func _run() -> void:
	if BaseManager != null and BaseManager.has_method("clear_active_run_checkpoint"):
		BaseManager.clear_active_run_checkpoint("verify_expedition02_floor3_loading")
	var tree := get_tree()
	tree.current_scene = null
	GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_MISSION_OPERATIONS_TELEPORT)
	GameDesignConfig.select_expedition_level(TARGET_LEVEL)
	if IrisTransition != null:
		await IrisTransition.iris_close()
	var change_error := tree.change_scene_to_file(LOADING_PATH)
	_check(change_error == OK, "scene test request reaches the formal loading screen")
	await tree.scene_changed
	var screen := tree.current_scene as ExpeditionLoadingScreen
	_check(screen != null, "formal ExpeditionLoadingScreen is current scene")
	var deadline := Time.get_ticks_msec() + 90000
	var seen_locked := false
	var controller_during_lock := false
	var signs_during_lock := false
	var target: TowerDescent3D = null
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		var current := tree.current_scene as TowerDescent3D
		if current == null:
			continue
		target = current
		if target._expedition_loading_active:
			seen_locked = true
			signs_during_lock = signs_during_lock or target.has_node("Expedition02Wayfinding")
			if target.get_expedition02_floor3_gameplay() != null:
				controller_during_lock = true
		if is_instance_valid(screen) and screen.is_inside_tree():
			continue
		break
	_check(target != null and is_instance_valid(target), "formal loading screen reaches ExpeditionLevel02_3D")
	if target == null or not is_instance_valid(target):
		_finish()
		return
	_check(target.scene_file_path == "res://scenes/ExpeditionLevel02_3D.tscn"
		and target.is_expedition() and target.get_expedition_level_id() == TARGET_LEVEL,
		"world is the formal expedition_02 runtime scene")
	_check(seen_locked, "3F assembly starts under the real loading lock")
	_check(not controller_during_lock, "3F gameplay controller is not installed while loading is active")
	for _i in range(8):
		await tree.process_frame
	_check(not is_instance_valid(screen) or not screen.is_inside_tree(), "loading screen has handed off and left the tree")
	_check(not target._expedition_loading_active and target.visible and target.can_process(),
		"release_loading_scene restores the world and its process mode")
	_check(int(target._expedition_display_floor_number) == 3, "real entry selects display floor 3")
	_check(not signs_during_lock, "no guidance while loading owns input")
	var signs := target.get_node_or_null("Expedition02Wayfinding")
	_check(signs != null and signs.get_child_count() == 2, "two reusable local markers are installed")
	if signs != null:
		target._ensure_expedition02_gameplay()
		_check(target.get_node("Expedition02Wayfinding") == signs, "repeated installation keeps existing guidance")
		var marker := signs.get_node("Direction0") as Node3D
		_check(marker.is_visible_in_tree() and not signs.get_node("Direction1").visible
			and "西侧" in marker.get_node("Caption").text and marker.global_position.x < target.player.global_position.x,
			"one westward exit sign at the safe entry")
	var controller = target.get_expedition02_floor3_gameplay()
	_check(controller != null and is_instance_valid(controller) and controller.is_inside_tree()
		and controller.get_parent() == target, "3F gameplay controller installs after release_loading_scene")
	if controller != null and is_instance_valid(controller):
		var snap: Dictionary = controller.get_snapshot()
		_check(bool(snap.get("installed", false)) and bool(snap.get("data_loaded", false))
			and str(snap.get("level_id", "")) == TARGET_LEVEL and int(snap.get("floor_number", 0)) == 3,
			"installed controller reports loaded 3F data and installed state")
		_check(not bool(snap.get("first_wave_spawned", true)),
			"no gameplay wave is fabricated while the player remains in the safe entry stair")
		_check(target.get_node_or_null("Expedition02Floor3Gameplay") == controller,
			"controller is reachable on its stable runtime node name")
	_finish()


func _finish() -> void:
	print("EXP02_F3_LOADING_DONE checks=%d failures=%d %s" % [_checks, _failures.size(), str(_failures)])
	get_tree().quit(0 if _failures.is_empty() else 1)
