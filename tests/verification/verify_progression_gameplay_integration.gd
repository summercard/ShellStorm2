extends Node

const TOWER := preload("res://scenes/TowerDescent3D.tscn")
const CATALOG := preload("res://src/progression/integration/CharacterProgressionCatalog.gd")
const PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const PANEL := preload("res://src/ui/CharacterTalentPanel.gd")
const HEX := preload("res://src/ui/character_talents/CharacterTalentHex.gd")
const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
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
	_check(catalog != null and catalog.get_talents().size() == 156, "formal r11 character strategy catalog")
	if catalog != null:
		_check(catalog.get_curve_state(459).level == 59 and catalog.get_curve_state(460).level == 60 and catalog.get_curve_state(1000).level == 100 and catalog.get_curve_state(1000).earned_points == 99, "100-level curve and finite budget at the exact threshold")
		var expedition := catalog.get_curve_state(6 * 49 + 18 * 2 + 42 + 14 * 9)
		_check(expedition.level > 60 and expedition.level < 100 and not expedition.at_cap, "498 XP is past level 60 and below the 100-level cap")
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
	tower._configure_special_skill_controller(true)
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
	_check(leveled.level == 17 and leveled.available_points == 16 and leveled.pending_xp == 0, "return reads durable cross-level progress and point budget")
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
		await _verify_panel(tower, no_talents_hp)
		if _failures == 0:
			await _verify_developed_network(tower, catalog, return_snapshot)
		if _failures == 0:
			await _verify_character_skill_loadout(tower)
		await _verify_modal_handoff(tower)
	tower.queue_free()
	await get_tree().process_frame
	print("PROGRESSION_GAMEPLAY checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _verify_panel(tower: TowerDescent3D, original_hp: float) -> void:
	var player := tower.player
	var growth := tower._character_progression
	var talent_key := _key(KEY_Y)
	var map_key := _key(KEY_M)
	_check(talent_key.is_action_pressed("toggle_character_talents") and not talent_key.is_action_pressed("toggle_floor_map"), "physical Y maps only to character talents")
	_check(map_key.is_action_pressed("toggle_floor_map") and not map_key.is_action_pressed("toggle_character_talents"), "physical M maps only to full map")
	await _press(KEY_Y)
	var panel := tower.get_node_or_null("HUD/CharacterTalentPanel") as PANEL
	_check(is_instance_valid(panel) and panel.visible and get_tree().paused and player.input_locked, "Y opens the actual paused modal")
	if not is_instance_valid(panel) or not panel.visible:
		return
	await _wait(0.32)
	var initial := panel.get_visual_snapshot()
	_check(initial.graph.nodes.size() == 156 and initial.graph.edges == 171, "complete graph uses all 156 nodes and 171 real prerequisites")
	_check(initial.portrait.mesh_count > 0, "profile projects the real avatar in its own viewport")
	_check(initial.appear > 0.99, "entry animation settles while paused")
	_check(panel.find_child("CloseButton", true, false).has_focus(), "initial safe focus is the close button")
	_check(initial.topic_counts == {"生存": Vector2i(0, 49), "机动探索": Vector2i(0, 72), "输出": Vector2i(0, 35)}, "real counts in each of the three independent themes")
	_verify_prism_chrome(panel)
	var entry := "talent_hex_c_13"
	var locked_id := "talent_hex_c_11"
	var nodes: Dictionary = panel.get("_nodes")
	var roots := 0
	for node: Dictionary in nodes.values():
		if node.kind == "entry":
			roots += 1
			_check(node.requires_all.is_empty() and node.requires_any.is_empty() and node.unlock_code == "", "independent starting talent: " + str(node.id))
	_check(roots == 8 and nodes.has(entry) and nodes.has(locked_id), "eight entries, original vitality entry and its next node exist")
	if not nodes.has(entry) or not nodes.has(locked_id):
		return
	_verify_geometry(panel, nodes)
	var root := panel.find_child(entry, true, false) as HEX
	var locked := panel.find_child(locked_id, true, false) as HEX
	var unlock := panel.find_child("UnlockTalent", true, false) as Button
	var profile_before := BaseManager.get_character_progression_snapshot()
	await _echo(KEY_Y)
	await _press(KEY_M)
	_check(panel.visible and tower.get("_full_map_control") == null and Global.has_pause_reason("character_talents"), "held Y and M cannot close or replace the talent modal")
	await _click(locked)
	var inspect := panel.get_visual_snapshot()
	_check(inspect.selected == locked_id and inspect.preview.selected_id == locked_id and unlock.disabled, "locked hex can be inspected but not purchased")
	_check(inspect.message.contains("前置") and BaseManager.get_character_progression_snapshot() == profile_before, "inspection shows reason and never writes profile")
	var topic_button := panel.find_child("Topic_VITALITY", true, false) as Button
	await _click(topic_button)
	_check(panel.get_visual_snapshot().topic == "生存" and panel.get_visual_snapshot().graph.nodes.size() == 156, "topic highlight never changes graph membership")
	await _click(topic_button)
	_check(panel.get_visual_snapshot().topic.is_empty(), "click topic twice returns to all")
	# Actual GUI input: stable hex hit, mouse hover/press, native directional focus.
	await _click(root)
	var rect_before := root.get_global_rect()
	var shape_before := root.get_hexagon()
	await _move_mouse(rect_before.get_center())
	await _wait(0.14)
	_check(root.get_visual_snapshot().paint_scale > 1.0 and root.get_global_rect() == rect_before and root.get_hexagon() == shape_before, "hover enlarges paint only, not the hit polygon")
	await _press(KEY_DOWN)
	var focus := get_viewport().gui_get_focus_owner()
	_check(focus != null and focus != root and panel.is_ancestor_of(focus), "directional UI navigation stays in the panel")
	await _click(root)
	await _wait(0.25)
	_check(not unlock.disabled and root.state == HEX.State.AVAILABLE, "legitimate base unlock is available")
	await _capture()
	BaseManager.force_save_failure_for_test = true
	await _click(unlock)
	BaseManager.force_save_failure_for_test = false
	var rejected := panel.get_visual_snapshot()
	_check(player.max_hp == original_hp and growth.get_progression_view().snapshot.available_points == initial.available_points, "failed purchase leaves HP and point balance untouched")
	_check(rejected.graph.nodes[entry].state == HEX.State.AVAILABLE and rejected.graph.burst == 0.0 and rejected.point_flash == 0.0 and rejected.message.contains("存档失败"), "failed purchase has a rejection, never a success burst")
	_check(not unlock.disabled and BaseManager.get_character_progression_snapshot() == profile_before, "rejected confirmation preserves the authoritative profile and permits retry")
	await _capture("rejected")
	var original_revision := int(growth.get_progression_view().snapshot.progression_revision)
	# The genuine purchase signal/host command runs synchronously during release.
	await _click(unlock)
	var accepted := panel.get_visual_snapshot()
	_check(player.max_hp == original_hp + 4 and growth.get_progression_view().snapshot.available_points == initial.available_points - 1, "paid node applies through Player3D")
	_check(accepted.graph.nodes[entry].state == HEX.State.LEARNED and accepted.graph.nodes[entry].burst > 0.0 and accepted.graph.burst_id == entry and accepted.point_flash > 0.0, "real confirmed rank change launches node and link effects")
	_check(accepted.graph.frontier_edges > 0 and accepted.topic_counts["生存"] == Vector2i(1, 49) and unlock.disabled, "frontier and branch counts refresh from committed state")
	_check(panel.find_child(entry, true, false) == root and root.get_global_rect() == rect_before and root.get_hexagon() == shape_before, "pointing and keyboard identity survive the same snapshot update · rect %s -> %s; shape_equal=%s" % [rect_before, root.get_global_rect(), root.get_hexagon() == shape_before])
	await _capture("ignite")
	unlock.pressed.emit()
	_check(int(growth.get_progression_view().snapshot.progression_revision) == original_revision + 1, "repeated confirmation cannot double-spend")
	await _wait(1.23)
	await get_tree().process_frame
	var settled := panel.get_visual_snapshot()
	_check(settled.graph.nodes[entry].burst == 0.0 and settled.graph.burst == 0.0 and settled.point_flash == 0.0 and settled.graph.nodes[entry].state == HEX.State.LEARNED, "animation expires without losing learned state")
	await _verify_scroll(panel)
	# Assert right at the input boundary; a slow rendered frame may already
	# finish the entire 160 ms exit before the next process_frame signal.
	get_viewport().push_input(_key(KEY_Y), true)
	_check(panel.get_visual_snapshot().closing and panel.visible and get_tree().paused, "fade-out keeps its pause token until completion")
	get_viewport().push_input(_key(KEY_Y, false), true)
	await _wait(0.24)
	_check(not panel.visible and not get_tree().paused and not Global.has_pause_reason("character_talents"), "Y closes and releases only its own pause")
	_check(not panel.is_processing() and not bool(panel.get_visual_snapshot().preview.processing), "hidden panel and preview stop processing")
	BaseManager.load_base()
	await _press(KEY_Y)
	_check(panel.visible and panel.get_visual_snapshot().graph.nodes[entry].state == HEX.State.LEARNED and panel.get_visual_snapshot().graph.burst == 0.0, "reload/reopen preserves ranks without replaying unlock")
	await _press(KEY_ESCAPE)
	await _wait(0.24)
	_check(not panel.visible and not get_tree().paused, "Escape closes the talent modal without opening pause")


func _verify_developed_network(tower: TowerDescent3D, catalog: RefCounted, return_snapshot: Dictionary) -> void:
	var growth := tower._character_progression
	# A conservative one-floor composition, through the same fact/settlement
	# interfaces as a real action. This is not a claim of full-level playtesting.
	tower._run_id = RunPersistenceService.generate_run_id(tower.run_seed)
	tower._begin_character_run()
	for i in 49:
		tower._record_character_experience("kill", "fixture_normal:%d" % i, "normal")
	for i in 2:
		tower._record_character_experience("kill", "fixture_elite:%d" % i, "elite")
	tower._record_character_experience("kill", "fixture_boss", "boss")
	for i in 9:
		tower._record_character_experience("clear", "fixture_room:%d" % i, "combat")
	_check(growth.get_progression_view().snapshot.pending_xp == 498, "one-floor XP fixture uses unchanged source awards")
	var result := tower._commit_settlement_with_progression({"transaction_id": PROFILE.settlement_id(tower._character_run_id), "success": true, "return_checkpoint": return_snapshot}, "extraction")
	_check(result.success and int(result.character_xp) == 498, "floor fixture is a durable settlement")
	tower._close_character_run()
	var cap: Dictionary = growth.get_progression_view().snapshot
	var cap_curve: Dictionary = catalog.get_curve_state(int(cap.total_xp))
	_check(cap.level == cap_curve.level and cap.earned_points == cap_curve.earned_points and cap.available_points == int(cap.earned_points) - int(cap.spent_points), "settled level and points follow the runtime r11 curve")
	var controller := tower.player.get_special_item_controller()
	var previous_skill := controller.export_state()
	# Each independent two-lane route grants an active skill only after both
	# real prerequisites and its own paid confirmation have committed.
	var bridge_ids: Array[String] = ["talent_bridge_emergency_screen", "talent_bridge_cryo_pulse", "talent_bridge_scan_beacon"]
	for bridge_id: String in bridge_ids:
		var bridge: Dictionary = catalog.get_talent(bridge_id)
		var skill_id := str(bridge.effects[0].params.skill_id)
		var view: Dictionary = growth.get_progression_view().snapshot
		_check(not growth.is_special_skill_unlocked(skill_id) and growth.request_talent_unlock(bridge_id, 0, int(view.progression_revision), "early:" + bridge_id).code == "missing_prerequisite", "bridge starts locked: " + bridge_id)
		_check(_buy_route(growth, catalog, str(bridge.requires_all[0])), "first lane can be learned independently: " + bridge_id)
		view = growth.get_progression_view().snapshot
		_check(growth.request_talent_unlock(bridge_id, 0, int(view.progression_revision), "half:" + bridge_id).code == "missing_prerequisite", "one lane cannot unlock its skill")
		_check(not growth.is_special_skill_unlocked(skill_id), "the first lane does not change the eligible skill set")
		_check(_buy_route(growth, catalog, str(bridge.requires_all[1])), "second lane can be learned independently: " + bridge_id)
		view = growth.get_progression_view().snapshot
		_check(not growth.is_special_skill_unlocked(skill_id), "meeting prerequisites is not a purchase")
		var before := BaseManager.get_character_progression_snapshot()
		BaseManager.force_save_failure_for_test = true
		var rejected: Dictionary = growth.request_talent_unlock(bridge_id, 0, int(view.progression_revision), "bridge:" + bridge_id)
		BaseManager.force_save_failure_for_test = false
		_check(not rejected.ok and not growth.is_special_skill_unlocked(skill_id) and BaseManager.get_character_progression_snapshot() == before, "failed skill unlock is atomic: " + bridge_id)
		var receipt: Dictionary = growth.request_talent_unlock(bridge_id, 0, int(view.progression_revision), "bridge:" + bridge_id)
		_check(receipt.ok and growth.is_special_skill_unlocked(skill_id) and int(receipt.snapshot.available_points) == int(view.available_points) - 2, "committed bridge grants exact permanent skill eligibility: " + bridge_id)
	_check(controller.export_state() == previous_skill, "unlocking character abilities never equips or refills the slot")
	var developed: Dictionary = growth.get_progression_view().snapshot
	_check(developed.spent_points == 36 and catalog.get_talents().size() == 156 and developed.unlocked_special_skill_ids.size() == 3, "three starter skills cost 36 total points inside the 156-node r11 tree")
	# Continue some of the passive routes past the bridge; a skill is never a
	# required gate for a deeper passive. Leave unlearned cells for inspection.
	for i in 12:
		var view: Dictionary = growth.get_progression_view().snapshot
		var candidate := {}
		for node: Dictionary in view.nodes:
			if node.unlock_code == "" and int(node.rank) == 0 and node.kind != "bridge":
				if candidate.is_empty():
					candidate = node
				if str(node.topic) == ["生存", "机动探索", "输出"][i % 3]:
					candidate = node
					break
		if candidate.is_empty():
			break
		var receipt: Dictionary = growth.request_talent_unlock(str(candidate.id), 0, int(view.progression_revision), "deep_fixture:%d" % i)
		_check(receipt.ok, "deep-route purchase: " + str(candidate.id))
		if not receipt.ok:
			break
	tower._refresh_character_effects()
	await _press(KEY_Y)
	var panel := tower.get_node_or_null("HUD/CharacterTalentPanel") as PANEL
	if not is_instance_valid(panel) or not panel.visible:
		_check(false, "developed panel opens")
		return
	await _wait(0.3)
	var check := panel.get_visual_snapshot()
	_check(check.graph.lit_edges >= 18 and check.topic_counts["生存"].x > 0 and check.topic_counts["机动探索"].x > 0 and check.topic_counts["输出"].x > 0, "all three themes include real learned nodes")
	var nodes: Dictionary = panel.get("_nodes")
	_verify_geometry(panel, nodes)
	var chosen := ""
	for node: Dictionary in nodes.values():
		if str(node.topic) == "生存" and int(node.rank) > 0 and str(node.kind) != "entry":
			chosen = str(node.id)
			break
	if not chosen.is_empty():
		await _click(panel.find_child(chosen, true, false) as Control)
	await _move_mouse(Vector2(4, 4))
	await _wait(0.22)
	await _capture("developed")
	# Preview every catalog effect using the production controls. It is deliberately
	# not an attack or gameplay simulation and cannot change the permanent state.
	var before := BaseManager.get_character_progression_snapshot()
	for node: Dictionary in nodes.values():
		panel.call("_select", str(node.id))
		var preview: Dictionary = panel.get_visual_snapshot().preview
		var effect: Dictionary = node.effects[0]
		_check(preview.selected_id == node.id and preview.effect_type == effect.effect_type and preview.effect_params == effect.params and not str(preview.description).is_empty() and preview.description == node.get("skill_preview", {}).get("description", node.description), "preview reads the catalog effect: " + str(node.id))
		if OS.get_environment("SHELLSTORM_CHARACTER_TALENT_CAPTURE_STATES") == "1" and str(node.glyph) in ["急转", "稳光"]:
			await _wait(0.2)
			await _capture("preview_" + str(node.topic))
		await get_tree().process_frame
		_verify_detail_fit(panel, node)
	_check(BaseManager.get_character_progression_snapshot() == before, "all 156 previews leave the durable state untouched")
	# Accessibility mode uses the same snapshot, snaps every visual state, and
	# closes synchronously even while a previous effect was animating.
	ProjectSettings.set_setting("accessibility/reduce_motion", true)
	await get_tree().process_frame
	var quiet := panel.get_visual_snapshot()
	_check(quiet.reduced and quiet.graph.burst == 0.0 and quiet.preview.reduced and not quiet.preview.processing, "reduced motion disables repeating effects")
	for state: Dictionary in quiet.graph.nodes.values():
		_check(state.paint_scale == 1.0 and state.burst == 0.0, "reduced motion leaves stable node " + str(state.id))
	Global.acquire_pause("verification_other_pause")
	await _press(KEY_Y)
	_check(not panel.visible and get_tree().paused and not Global.has_pause_reason("character_talents") and Global.has_pause_reason("verification_other_pause"), "close never releases a different pause owner")
	Global.release_pause("verification_other_pause")
	ProjectSettings.set_setting("accessibility/reduce_motion", false)


func _verify_scroll(panel: PANEL) -> void:
	var view := panel.get_visual_snapshot()
	var scroll := panel.get("_tree_scroll") as ScrollContainer
	var before := scroll.scroll_vertical
	var limit := int(view.scroll.max)
	_check(limit > 0, "talent tree exposes vertical overflow")
	scroll.scroll_vertical = limit
	await get_tree().process_frame
	_check(absf(panel.get_visual_snapshot().scroll.offset - limit) <= 1, "last talent row is reachable")
	scroll.scroll_vertical = before
	await get_tree().process_frame
	_check(scroll.scroll_vertical == before, "original position restored")


func _buy_route(growth: Object, catalog: Object, id: String, path: Array = []) -> bool:
	if id in path:
		return false
	var spec: Dictionary = catalog.get_talent(id)
	if spec.is_empty():
		return false
	for node: Dictionary in growth.get_progression_view().snapshot.nodes:
		if node.id == id and int(node.rank) > 0:
			return true
	for parent in spec.get("requires_all", []):
		if not _buy_route(growth, catalog, str(parent), path + [id]):
			return false
	var options: Array = spec.get("requires_any", [])
	if not options.is_empty() and not _buy_route(growth, catalog, str(options[0]), path + [id]):
		return false
	var revision := int(growth.get_progression_view().snapshot.progression_revision)
	var result: Dictionary = growth.request_talent_unlock(id, 0, revision, "route:" + id)
	return bool(result.get("ok", false))


func _verify_character_skill_loadout(tower: TowerDescent3D) -> void:
	var controller := tower.player.get_special_item_controller()
	var unlocked: Array = tower._character_progression.get_progression_view().snapshot.unlocked_special_skill_ids
	_check(unlocked.size() == 4 and unlocked.has("special_grenade") and unlocked.has("special_cryo_pulse") and unlocked.has("special_emergency_screen") and unlocked.has("special_scan_beacon"), "all bridge rewards reach the loadout: " + str(unlocked))
	for frame in 60:
		if controller.can_equip():
			break
		await get_tree().process_frame
	_check(controller.can_equip(), "equipment allowed after closing panel, paused=%s modal=%s base=%s" % [get_tree().paused, tower._has_exclusive_modal(), tower._is_special_skill_base()])
	for id in unlocked:
		var result := controller.equip(str(id))
		_check(bool(result.success), "equip unlocked bridge " + str(id) + str(result))
		await get_tree().process_frame
		var equipped := []
		for entry in controller.get_skill_choices():
			if entry.equipped:
				equipped.append(entry.skill_id)
		_check(equipped == [id], "skill selection remains exclusive")
		var previous := controller.export_state()
		_check(bool(controller.equip(str(id)).get("duplicate", false)) and controller.export_state() == previous, "repeat selection cannot refill")


func _verify_modal_handoff(tower: TowerDescent3D) -> void:
	var growth := tower._character_progression
	var panel := tower.get_node_or_null("HUD/CharacterTalentPanel") as PANEL
	if get_tree().paused:
		return
	await _press(KEY_M)
	_check(tower.get("_full_map_control") != null and (panel == null or not panel.visible), "M opens only the actual full-floor map")
	await _echo(KEY_M)
	await _press(KEY_Y)
	_check(tower.get("_full_map_control") != null and (panel == null or not panel.visible), "held M and Y cannot close/replace the full map")
	await _press(KEY_M)
	_check(tower.get("_full_map_control") == null, "second M closes the map")
	tower._run_id = RunPersistenceService.generate_run_id(tower.run_seed)
	tower._begin_character_run()
	await _press(KEY_Y)
	panel = tower.get_node_or_null("HUD/CharacterTalentPanel") as PANEL
	_check(is_instance_valid(panel) and panel.visible and not growth.get_progression_view().snapshot.can_allocate, "active run keeps talents read-only")
	if is_instance_valid(panel) and panel.visible:
		var view: Dictionary = growth.get_progression_view().snapshot
		for node: Dictionary in view.nodes:
			if int(node.rank) == 0 and node.missing_prerequisites.is_empty():
				panel.call("_select", str(node.id))
				break
		_check(not panel.get_visual_snapshot().confirmation_enabled and str(panel.get_visual_snapshot().message).contains("99F"), "read-only reason remains visible")
		await _wait(0.32)
		await _capture("readonly")
		await _click(panel.find_child("CloseButton", true, false) as Control)
		await _wait(0.24)
		_check(not panel.visible and not get_tree().paused, "close button restores gameplay")


func _verify_prism_chrome(panel: PANEL) -> void:
	# The central art is an explicit exception. All outer text and controls
	# must use the same typography and neutral primitives as the main menu.
	var font_tiers := {"_title": Vector2i(26, 4), "_overview": Vector2i(14, 1),
		"_level": Vector2i(24, 2), "_xp": Vector2i(13, 1), "_points": Vector2i(24, 2),
		"_spent": Vector2i(22, 2), "_pending": Vector2i(22, 2), "_detail_name": Vector2i(22, 2),
		"_detail_topic": Vector2i(13, 1), "_detail_rank": Vector2i(13, 1),
		"_details": Vector2i(15, 1), "_prerequisites": Vector2i(13, 1), "_message": Vector2i(14, 1)}
	for key: String in font_tiers:
		var label := panel.get(key) as Label
		var tier: Vector2i = font_tiers[key]
		_check(label != null and label.get_theme_font("font") == UIStyleFactory.make_prism_tracking_font(tier.y) and label.get_theme_font_size("font_size") == tier.x, "shared Prism typography: " + key)
	_check(UIStyleFactory.make_prism_tracking_font(1).spacing_glyph == 1 and UIStyleFactory.make_prism_tracking_font(4).spacing_glyph == 4, "tracking tiers are distinct regardless of earlier menu/font requests")
	for field in ["_surface", "_rail_surface"]:
		var surface := panel.get(field) as StyleBoxFlat
		_check(surface != null and surface.bg_color.a <= 0.50 and surface.get_border_width_min() == 0 and surface.shadow_size == 0, "quiet shared surface: " + field)
	var primary := panel.get("_unlock") as Button
	var normal := primary.get_theme_stylebox("normal") as StyleBoxFlat
	_check(normal != null and normal.bg_color == UIPalette.PRISM_PRIMARY_BG and primary.get_theme_color("font_color") == UIPalette.PRISM_INK, "confirmation uses the standard high-contrast primary action")
	for name in ["UnlockTalent", "CloseButton", "AllTopics", "Topic_VITALITY", "Topic_MOBILITY", "Topic_ENERGY"]:
		var button := panel.find_child(name, true, false) as Button
		var frame := button.get_node_or_null("PrismBracketFrame") as Control
		var style := button.get_theme_stylebox("normal") as StyleBoxFlat
		_check(style != null and style.shadow_size == 0 and style.get_border_width_min() == 0 and button.scale == Vector2.ONE, "no glowing border or moving hit region: " + name)
		_check(frame != null and frame.mouse_filter == Control.MOUSE_FILTER_IGNORE and is_equal_approx(float(frame.get_meta("prism_thickness", 0.0)), 2.0), "shared two-pixel focus brackets: " + name)
	var close := panel.get("_close") as Button
	var keys: Array[String] = []
	for child in panel.find_children("PrismKeycap*", "PanelContainer", true, false):
		var badge := child as PanelContainer
		var key_label := badge.get_node_or_null("KeycapLabel") as Label
		var box := badge.get_theme_stylebox("panel") as StyleBoxFlat
		_check(key_label != null and box != null and box.bg_color == UIPalette.PRISM_KEYCAP_BG and key_label.get_theme_color("font_color") == UIPalette.PRISM_KEYCAP_TEXT and badge.mouse_filter == Control.MOUSE_FILTER_IGNORE, "white square keycap uses shared style")
		if key_label != null:
			keys.append(key_label.text)
	keys.sort()
	_check(keys == ["ESC", "M", "TAB", "Y"] and close.text == "返回", "standard keycaps replace mixed shortcut characters")
	var graph := panel.find_child("CharacterTalentGraph", true, false) as Control
	_check(graph != null and bool(graph.get_meta("ui_prism_exempt", false)) and not panel.has_meta("ui_prism_exempt"), "central graph alone is exempt from the shared skin")


func _verify_detail_fit(panel: PANEL, node: Dictionary) -> void:
	var title := panel.get("_detail_name") as Label
	var description := panel.get("_details") as Label
	var prerequisites := panel.get("_prerequisites") as Label
	var status := panel.get("_message") as Label
	var confirm := panel.get("_unlock") as Button
	_check(title.text == str(node.name) and description.text == str(node.get("skill_preview", {}).get("description", node.description)), "no catalog text lost: " + str(node.id))
	for key: String in ["_detail_name", "_detail_topic", "_detail_rank"]:
		var label := panel.get(key) as Label
		var font := label.get_theme_font("font")
		var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		_check(width <= label.size.x + 0.5, "single-line detail fits: %s %s" % [node.id, key])
	for label: Label in [description, prerequisites, status]:
		_check(label.get_line_count() == label.get_visible_line_count(), "all wrapped lines are visible: %s %s" % [node.id, label.text])
	_check(description.get_rect().end.y <= prerequisites.position.y and prerequisites.get_rect().end.y <= status.position.y and status.get_rect().end.y <= confirm.position.y, "detail sections remain separate: " + str(node.id))


func _verify_geometry(panel: PANEL, nodes: Dictionary) -> void:
	var graph: Control = panel.find_child("CharacterTalentGraph", true, false)
	var graph_rect := graph.get_global_rect()
	var viewport_rect := get_viewport().get_visible_rect()
	var visual := panel.get_visual_snapshot()
	var scroll: Rect2 = visual.scroll.viewport_rect
	_check(viewport_rect.encloses(scroll) and scroll.size.x > 0 and scroll.size.y > 0 and graph.size.y > scroll.size.y and absf(graph.size.x - scroll.size.x) < 1.0, "scrolling graph fits the center column")
	var centers: Dictionary = visual.graph.centers
	var edges := 0
	for id: String in nodes:
		var button := panel.find_child(id, true, false) as HEX
		_check(is_instance_valid(button) and graph_rect.encloses(button.get_global_rect()) and button.hit_radius() > 10.0, "node is inside graph with a readable hit region: " + id)
		for prerequisite: String in nodes[id].requires_all + nodes[id].requires_any:
			edges += 1
			_check((centers[prerequisite] as Vector2).y < (centers[id] as Vector2).y, "real prerequisite points down into its dependent node")
	_check(edges == int(visual.graph.edges), "geometry preserves every directed edge")
	for name in ["TalentCharacterPreview", "TalentEffectPreview", "UnlockTalent", "CloseButton"]:
		var control := panel.find_child(name, true, false) as Control
		_check(is_instance_valid(control) and viewport_rect.encloses(control.get_global_rect()), "%s stays in the viewport" % name)


func _key(code: Key, down: bool = true, repeated: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeated
	return event


func _press(code: Key) -> void:
	get_viewport().push_input(_key(code), true)
	await get_tree().process_frame
	get_viewport().push_input(_key(code, false), true)
	await get_tree().process_frame


func _echo(code: Key) -> void:
	get_viewport().push_input(_key(code, true, true), true)
	await get_tree().process_frame


func _move_mouse(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _click(control: Control) -> void:
	if not is_instance_valid(control):
		_check(false, "missing click target")
		return
	var at := control.get_global_rect().get_center()
	await _move_mouse(at)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = at
		event.global_position = at
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _capture(state: String = "") -> void:
	var path := OS.get_environment("SHELLSTORM_CHARACTER_TALENT_CAPTURE")
	if path.is_empty() or (not state.is_empty() and OS.get_environment("SHELLSTORM_CHARACTER_TALENT_CAPTURE_STATES") != "1"):
		return
	if DisplayServer.get_name() == "headless":
		_check(false, "capture requires a real renderer")
		return
	if not state.is_empty():
		path = path.get_basename() + "_" + state + ".png"
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image != null and image.save_png(path) == OK, "capture visible rendered panel: " + state)
	print("TALENT_UI_CAPTURE ", path)


func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error("PROGRESSION_GAMEPLAY_FAIL: " + message)
