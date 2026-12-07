extends Node

const TOWER := preload("res://scenes/TowerDescent3D.tscn")
const CATALOG := preload("res://src/progression/integration/CharacterProgressionCatalog.gd")
const PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
var _checks := 0
var _failures := 0


func _ready() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var test_dir := OS.get_environment("SHELLSTORM_VERIFICATION_USER_DIR_NAME")
	if not test_dir.begins_with("ShellStorm2Verification_") or OS.get_user_data_dir().get_file() != test_dir:
		push_error("PROGRESSION_GAMEPLAY_REQUIRES_ISOLATED_USER_DIR")
		get_tree().quit(2)
		return
	BaseManager.save_path = "user://live_growth_%d.json" % Time.get_ticks_usec()
	BaseManager.data = BaseData.new()
	_check(BaseManager.save_base("live_growth_fixture"), "initialize isolated save")
	var catalog := CATALOG.read()
	_check(catalog != null and catalog.get_talents().size() == 39, "formal character-only catalog")
	if catalog == null:
		get_tree().quit(1)
		return
	var tower := TOWER.instantiate() as TowerDescent3D
	tower.test_mode = true
	add_child(tower)
	await get_tree().process_frame
	tower.set_process(false)
	tower.player.set_physics_process(false)
	tower._configure_character_progression()
	var player := tower.player
	var no_talents_hp := player.max_hp
	var growth := tower._character_progression
	_check(growth.get_progression_view().snapshot.level == 1, "missing old save uses level 1")
	_check(tower._character_run_id.is_empty(), "base has no active action ledger")
	tower._begin_character_run()
	var run_id := tower._character_run_id
	for index in range(10):
		tower._record_character_experience("kill", "room:normal_%s" % index, "normal")
	tower._record_character_experience("kill", "room:elite", "elite")
	tower._record_character_experience("clear", "room", "combat")
	tower._record_character_experience("clear", "room", "combat")
	_check(growth.get_progression_view().snapshot.pending_xp == 92, "formal XP values and duplicate clear")
	var snapshot := tower._character_run.export_run_state()
	var restore := preload("res://src/progression/application/ProgressionService.gd").new()
	restore.configure(catalog, BaseManager.get_character_progression_snapshot)
	_check(restore.restore_run_ledger(run_id, JSON.parse_string(JSON.stringify(snapshot))).ok, "JSON round-trip of pending ledger")
	var replay := restore.record_experience_fact({
		"run_id": run_id, "source_kind": "kill", "source_event_id": "room:elite", "content_id": "elite",
	})
	_check(replay.ok and replay.duplicate and restore.get_progression_view().snapshot.pending_xp == 92, "reloaded kill is not paid twice")
	var return_snapshot := tower._build_settlement_return_checkpoint(true)
	var request := {"transaction_id": PROFILE.settlement_id(run_id), "success": true, "return_checkpoint": return_snapshot}
	BaseManager.force_save_failure_for_test = true
	var failure := tower._commit_settlement_with_progression(request, "extraction")
	BaseManager.force_save_failure_for_test = false
	_check(not failure.success and not BaseManager.get_character_progression_snapshot().present
		and growth.get_progression_view().snapshot.pending_xp == 92, "failed settlement preserves disk, profile and XP for retry")
	var extracted := tower._commit_settlement_with_progression(request, "extraction")
	_check(extracted.success and not extracted.duplicate and int(extracted.character_xp) == 92, "extraction settles all experience with carry")
	_check(tower._commit_settlement_with_progression(request, "extraction").duplicate, "stable settlement is idempotent")
	var conflict := request.duplicate(true)
	conflict["success"] = false
	_check(not tower._commit_settlement_with_progression(conflict, "death").success, "one run cannot settle both success and death")
	tower._close_character_run()
	BaseManager.load_base()
	var leveled := growth.get_progression_view().snapshot as Dictionary
	_check(leveled.level == 2 and leveled.available_points == 1 and leveled.pending_xp == 0, "return reads durable level and point")
	tower._run_id = RunPersistenceService.generate_run_id(tower.run_seed)
	tower._begin_character_run()
	var death_id := tower._character_run_id
	tower._record_character_experience("kill", "room:boss", "boss")
	var death := tower._commit_settlement_with_progression({
		"transaction_id": PROFILE.settlement_id(death_id), "success": false, "return_checkpoint": return_snapshot,
	}, "death")
	_check(death.success and int(death.character_xp) == 21, "death settles half of boss experience")
	tower._close_character_run()
	tower._run_id = RunPersistenceService.generate_run_id(tower.run_seed)
	tower._begin_character_run()
	var abandon_id := tower._character_run_id
	tower._record_character_experience("clear", "room_two", "combat")
	var runs_before := BaseManager.data.total_runs
	_check(tower._commit_abandon_return(return_snapshot, "test_abandon"), "explicit abandonment commits carry")
	_check(BaseManager.data.total_runs == runs_before and int(growth.get_progression_view().snapshot.total_xp) == 113
		and BaseManager.get_character_progression_snapshot().value.settled_run_receipts[abandon_id].outcome == "abandon",
		"abandon commits a zero XP receipt and leaves report counters alone")
	tower._close_character_run()
	var facility := tower._room_by_id.get("facility") as DungeonRoom3D
	_check(is_instance_valid(facility), "formal tower fixture contains 99F")
	if is_instance_valid(facility):
		player.global_position = facility.global_position + Vector3(0, 0.05, 0)
		tower._refresh_physical_location_authority(true)
		tower._active_transition_edge = ""
		tower._scripted_input_hold = false
		NarrativeDirector.abort("isolated_character_progression")
		tower.set_meta("loading_bootstrap_pending", false)
		_check(tower._can_allocate_character_talent(),
			"arrival at base opens spending · base=%s run=%s dead=%s loading=%s main=%s story=%s complete=%s edge=%s" % [
				tower._is_special_skill_base(), tower._character_run_id, tower._is_player_dead(),
				tower._expedition_loading_active, tower.is_main_entry_input_locked(),
				tower._narrative_holds_player_input(), tower._completed, tower._active_transition_edge,
			])
		var key := InputEventKey.new()
		key.physical_keycode = KEY_M
		key.pressed = true
		_check(key.is_action_pressed("toggle_character_talents") and not key.is_action_pressed("toggle_floor_map"), "real M mapping")
		tower._unhandled_input(key)
		var panel := tower.get_node_or_null("HUD/CharacterTalentPanel")
		_check(panel != null and panel.visible and get_tree().paused, "M opens actual modal")
		if is_instance_valid(panel):
			var nodes: Dictionary = panel.get("_nodes")
			_check(nodes.size() == 39, "all 39 nodes on the M panel")
			var entry := ""
			for id: String in nodes:
				if nodes[id].kind == "entry":
					entry = id
					break
			_check(not entry.is_empty(), "entry node exists")
			panel.call("_select", entry)
			await _capture()
			var unlock_button := panel.get("_unlock") as Button
			_check(not unlock_button.disabled, "legitimate base unlock is available · %s" % str(nodes.get(entry, {}).get("unlock_code", "")))
			BaseManager.force_save_failure_for_test = true
			unlock_button.pressed.emit()
			BaseManager.force_save_failure_for_test = false
			_check(player.max_hp == no_talents_hp and growth.get_progression_view().snapshot.available_points == 1, "failed point purchase leaves HP, rank and balance untouched")
			unlock_button.pressed.emit()
			_check(player.max_hp == no_talents_hp + 4 and growth.get_progression_view().snapshot.available_points == 0, "paid node applies through Player3D")
			panel.call("_input", key)
			_check(not panel.visible and not get_tree().paused, "M closes and releases its pause")
			tower._run_id = RunPersistenceService.generate_run_id(tower.run_seed)
			tower._begin_character_run()
			tower._unhandled_input(key)
			_check(panel.visible and not growth.get_progression_view().snapshot.can_allocate, "active run keeps the panel read-only")
			_check(tower.try_close_modal_for_pause() and not get_tree().paused, "Escape path consumes modal close")
			key.physical_keycode = KEY_Y
			_check(key.is_action_pressed("toggle_floor_map") and not key.is_action_pressed("toggle_character_talents"), "real Y mapping")
	tower.queue_free()
	await get_tree().process_frame
	print("PROGRESSION_GAMEPLAY checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _capture() -> void:
	var path := OS.get_environment("SHELLSTORM_CHARACTER_TALENT_CAPTURE")
	if path.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image != null and image.save_png(path) == OK, "capture visible rendered panel")


func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error("PROGRESSION_GAMEPLAY_FAIL: " + message)
