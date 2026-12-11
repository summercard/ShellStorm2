extends Node3D

const PLAYER := preload("res://scenes/Player3D.tscn")
const TARGET := preload("res://scenes/enemies/fat_zombie03.tscn")
const PANEL := preload("res://scenes/WeaponAssemblyTreePanel.tscn")
const TILE := preload("res://src/ui/weapon_build/WeaponTalentTile.gd")
const BOUNCE := "fate_bounce_bullet"
var _checks := 0
var _failures := 0
var _shots: Array[Dictionary] = []


func _ready() -> void:
	call_deferred("_verify")


func _verify() -> void:
	_verify_catalog()
	var player := PLAYER.instantiate() as Player3D
	player.weapon_talents_enabled = true
	add_child(player)
	await get_tree().process_frame
	var pistol := ItemRegistry.get_instance().get_item("weapon_pistol")
	_check(bool(player.equip_weapon_item_to_slot(pistol, 0).get("success")), "equip first pistol")
	_check(bool(player.equip_weapon_item_to_slot(pistol, 1).get("success")), "equip second pistol")
	var owned := player.get_equipped_weapon_instance_for_slot(0)
	var sibling := player.get_equipped_weapon_instance_for_slot(1)
	_check(owned.weapon_instance_id != sibling.weapon_instance_id, "two instances")
	FateCardGameBridge.set_player(player)
	_check(not player.choose_weapon_talent(0, sibling.weapon_instance_id, "F"), "stale instance command")
	_check(not player.choose_weapon_talent(0, owned.weapon_instance_id, "S") and not player.has_pending_weapon_talent(), "fresh pistol cannot choose any form")
	var ammo := player.weapon.current_ammo
	player.weapon.projectile_spawned.connect(_remember_shot)
	_check(player.weapon.bullet_id == "mod_bullet_standard" and player.weapon.try_fire(Vector3.FORWARD, player), "fresh pistol fires standard ammo immediately")
	_check(_shots.size() == 1 and player.weapon.current_ammo == ammo - 1, "one real projectile at zero cards")
	_verify_legacy(pistol)
	var panel := _open_panel(player)
	await get_tree().create_timer(0.38).timeout
	var gun := panel.find_child("TalentWeaponModel", true, false) as ItemModelIcon3D
	_check(gun != null and int(gun.get_snapshot().mesh_count) > 0, "K tree root uses the equipped gun's real model")
	_check(_tile_state(panel.find_child("Card_01", true, false)) == TILE.State.SOCKET
		and _tile_state(panel.find_child("Card_02", true, false)) == TILE.State.LOCKED, "first slot is an empty socket and later slots are locked")
	var root := panel.get_node_or_null("WeaponTalentGraph/WeaponRoot") as Control
	var first_card := panel.find_child("Card_01", true, false) as Control
	_check(root != null and first_card != null and absf(root.get_global_rect().get_center().y - first_card.get_global_rect().get_center().y) < 1.1,
		"first straight row begins at the gun center (%s vs %s)" % [root.get_global_rect() if root != null else Rect2(), first_card.get_global_rect() if first_card != null else Rect2()])
	_check(_tile_state(panel.find_child("S", true, false)) == TILE.State.LOCKED and _symmetric_fork(panel, 0), "initial five slots lead to a locked symmetric form fork")
	await _capture_if_requested("empty")
	var unapplied := FateCardPresets.get_by_card_id("fate_attachment_parasite")
	_check(not FateCardGameBridge.apply_card_instance(unapplied).get("success", false)
		and int(owned.get_fate_talent().card_count) == 0, "requires real source and failed original effect does not advance")
	var original_range := player.weapon.range_m
	for index in WeaponTalentTree.TOTAL_CARDS:
		var count := index + 1
		var reached := count % WeaponTalentTree.PER_TIER == 0
		var result := _apply_bounce(index == 1)
		_check(bool(result.get("success", false)) and int(owned.get_fate_talent().card_count) == count
			and bool(result.get("talent_pending", false)) == reached, "original application advances exactly once: %d" % count)
		if index in [0, 1]:
			var expected_bounces := 3 if index == 0 else 1
			var expected_multiplier := 0.85 if index == 0 else 1.35
			var bullet := player.get_weapon_tree().root.slots.get(AssemblyNode.SlotType.BULLET) as AssemblyNode
			_check(int(bullet.base_stats.get("bounce_count", 0)) == expected_bounces
				and is_equal_approx(float(bullet.base_stats.get("bounce_damage_scale", 0.0)), expected_multiplier)
				and is_equal_approx(player.weapon.range_m, original_range), "original orientation controls bounce, not +range")
		if count == 4:
			_check(not player.has_pending_weapon_talent() and not player.choose_weapon_talent(0, owned.weapon_instance_id, "S"), "fourth card does not open a talent")
		if reached:
			var tier := int(float(count) / WeaponTalentTree.PER_TIER) - 1
			var choice_id := "S" if tier == 0 else "S%dA" % tier
			_check(WeaponTalentTree.choices(owned.get_fate_talent()).size() == 3, "exactly three options at card %d" % count)
			_check(not _buy_card(), "pending decision blocks another card")
			_check(not player.choose_weapon_talent(0, owned.weapon_instance_id, choice_id, func() -> bool: return false)
				and WeaponTalentTree.choices(owned.get_fate_talent()).size() == 3, "failed save rolls back the decision")
			panel.refresh_from_owner()
			await get_tree().process_frame
			_check(_symmetric_fork(panel, tier), "tier %d branches equally around the fifth card" % tier)
			if tier == 0:
				var scatter := panel.find_child("S", true, false) as Button
				await _capture_if_requested("first_fork")
				if scatter != null:
					_confirm_talent(panel, scatter, owned)
				_check(str(owned.get_fate_talent().form) == "S" and not player.choose_weapon_talent(0, owned.weapon_instance_id, "F"), "the fifth card unlocks and locks the chosen form")
				_check(_tile_state(panel.find_child("S", true, false)) == TILE.State.LEARNED
					and _tile_state(panel.find_child("Card_06", true, false)) == TILE.State.SOCKET, "chosen form connects to the sixth socket")
				player.weapon.set("_cooldown", 0.0)
				_shots.clear()
				var form_damage := player.weapon.damage
				ammo = player.weapon.current_ammo
				_check(player.weapon.try_fire(Vector3.FORWARD, player), "fire spread form")
				_check(_shots.size() == 5 and player.weapon.current_ammo == ammo - 1, "five real pellets for one round")
				var span := 0.0
				if _shots.size() == 5:
					span = (_shots.front().direction as Vector3).angle_to(_shots.back().direction)
				_check(is_equal_approx(span, deg_to_rad(50.0)), "50 degree spread")
				_check(_shots.all(func(row: Dictionary) -> bool: return row.damage < form_damage and row.generation == 0 and int(row.bounces) == 3), "pellets share damage and retain original card behavior")
			elif tier == 4:
				panel.set_required_choice(true)
				panel.hide_panel()
				_check(panel.visible and not bool(panel.get("_closing")), "required choice keeps the panel open")
				var middle := panel.find_child("S4M", true, false) as Button
				_check(is_instance_valid(middle) and middle.is_visible_in_tree(), "K page exposes pending node")
				if middle != null:
					var state_before := owned.get_fate_talent()
					middle.grab_focus()
					await get_tree().process_frame
					await get_tree().process_frame
					var preview := panel.find_child("AttackPreview", true, false) as Control
					var projection: Dictionary = preview.get("_comparison") if is_instance_valid(preview) else {}
					_check(preview != null and preview.is_visible_in_tree() and projection.get("after", {}).get("effect") == "blast",
						"candidate focus displays its animated attack comparison")
					_check(owned.get_fate_talent() == state_before and int(projection.get("before", {}).get("pellets", 0)) == 9,
						"preview projects the active scatter pattern without applying the candidate")
					_check(is_instance_valid(preview) and preview.get_global_rect().end.y < panel.get_global_rect().end.y - 7.0,
						"comparison stays inside the K panel")
					await get_tree().create_timer(0.21).timeout
					_check(_pending_preview_clear(panel, ["S4A", "S4M", "S4B"]), "a long skill explanation leaves all later choices clear")
					_send_ui_action(&"ui_up")
					await get_tree().process_frame
					await get_tree().process_frame
					_check(get_viewport().gui_get_focus_owner() == panel.find_child("S4A", true, false), "up reaches the upper branch")
					_send_ui_action(&"ui_down")
					await get_tree().process_frame
					await get_tree().process_frame
					_check(get_viewport().gui_get_focus_owner() == middle, "down returns to the middle branch")
				_check(_tile_state(panel.find_child("Card_25", true, false)) == TILE.State.INSTALLED, "fifth purchased card becomes a small installed hex")
				_check(_tile_state(middle) == TILE.State.CHOICE and _tile_state(panel.find_child("Card_26M", true, false)) == TILE.State.LOCKED,
					"available junction and future locked continuation have distinct states")
				await _capture_if_requested("pending")
				if middle != null:
					_confirm_talent(panel, middle, owned)
				await get_tree().process_frame
				_check(_tile_state(panel.find_child("S4M", true, false)) == TILE.State.LEARNED and _tile_state(panel.find_child("S4A", true, false)) == TILE.State.LOCKED,
					"selected junction is lit and unchosen junction shows a gray lock")
				_check(panel.find_child("Card_26M", true, false) == null and _tile_state(panel.find_child("Card_26", true, false)) == TILE.State.SOCKET,
					"only the chosen route carries a new empty socket")
				var last_card := panel.find_child("Card_30", true, false) as Control
				var canvas := panel.find_child("TalentTrackCanvas", true, false) as Control
				_check(last_card != null and canvas != null and last_card.position.x + last_card.size.x <= canvas.size.x,
					"complete next group fits inside the scrollable graph")
				await _capture_if_requested("selected")
				await _verify_hover(panel, owned)
			else:
				_check(player.choose_weapon_talent(0, owned.weapon_instance_id, "S%dA" % tier), "choose one route")
	panel.queue_free()
	_check(_buy_card() and int(owned.get_fate_talent().card_count) == 46 and owned.get_fate_talent().nodes.size() == 8, "46th original card works but creates no new fork")
	_check(not FateCardPresets.get_by_card_id(BOUNCE).effect.has("weapon_talent_stat"), "catalog stays original")
	_check(int(sibling.get_fate_talent().card_count) == 0, "sibling progression stays untouched")
	_check(player.get_weapon_talent_skill_unlocked("special_talent_blast"), "chosen node grants a real special skill")
	var controller := player.get_special_item_controller()
	controller.configure(player, Callable(), func() -> bool: return true, Callable(), Callable(), player.get_weapon_talent_skill_unlocked)
	_check(bool(controller.equip("special_talent_blast").success), "I skill controller equips node skill")
	var serialized := owned.to_item_dictionary()
	var restored := WeaponInstance.from_item(JSON.parse_string(JSON.stringify(serialized)) as Dictionary)
	_check(restored.weapon_instance_id == owned.weapon_instance_id and restored.get_fate_talent() == owned.get_fate_talent()
		and restored.fate_upgrades.size() == 46 and restored.fate_upgrades[1].orientation == "REVERSED"
		and int(restored.fate_upgrades[1].effect_params_snapshot.bounce_count) == 1, "JSON roundtrip preserves original card effects, form and all eight nodes")
	_check(bool(player.switch_weapon_slot(1).get("success", false)), "switch to untouched sibling pistol")
	for _card in WeaponTalentTree.PER_TIER:
		_check(_buy_card(), "wingman pistol earns its own first form")
	_check(player.choose_weapon_talent(1, sibling.weapon_instance_id, "W"), "choose wingman after five cards")
	player.set_physics_process(false)
	player.set_combat_enabled(true)
	var wing_target := TARGET.instantiate() as Enemy3D
	add_child(wing_target)
	wing_target.global_position = player.global_position + Vector3.BACK * 4.0
	wing_target.set_physics_process(false)
	var wing_ammo := player.weapon.current_ammo
	_shots.clear()
	await get_tree().create_timer(0.30).timeout
	_check(not _shots.is_empty() and player.weapon.current_ammo == wing_ammo, "selecting wingman in the real card flow enables autonomous fire")
	_check(_shots.all(func(row: Dictionary) -> bool: return row.generation == 1 and row.position.distance_to(player.weapon.muzzle_global_position()) > 0.25), "wingman shots have their own origin and lineage")
	wing_target.queue_free()
	var third := WeaponInstance.ensure_weapon_item(pistol)
	_check(bool(player.equip_weapon_item_to_slot(third, 1).get("success")), "equip an unmodified pistol")
	var focus_id := player.get_equipped_weapon_instance_id_for_slot(1)
	for _card in WeaponTalentTree.PER_TIER:
		_check(_buy_card(), "focused gun earns its form")
	_check(player.choose_weapon_talent(1, focus_id, "F"), "choose focused fire at five cards")
	for _card in WeaponTalentTree.PER_TIER:
		_check(_buy_card(), "focused gun earns its first branch")
	_check(player.choose_weapon_talent(1, focus_id, "F1A"), "choose three-round burst")
	var focus_ammo := player.weapon.current_ammo
	_shots.clear()
	_check(player.weapon.try_fire(Vector3.FORWARD, player), "begin real focused burst")
	await get_tree().create_timer(0.18).timeout
	_check(_shots.size() == 3 and player.weapon.current_ammo == focus_ammo - 3, "burst consumes three rounds at emission")
	_check(_shots.all(func(row: Dictionary) -> bool: return (row.direction as Vector3).is_equal_approx(Vector3.FORWARD)), "burst shares one narrow firing line")
	FateCardGameBridge.reset_run_state()
	await get_tree().process_frame
	print("WEAPON_TALENT_TREE checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _verify_catalog() -> void:
	var initial := WeaponTalentTree.fresh()
	_check(WeaponTalentTree.TOTAL_CARDS == 45 and WeaponTalentTree.choices(initial).is_empty(), "nine fixed choices over 45 cards, no initial choice")
	for _card in WeaponTalentTree.PER_TIER:
		initial = WeaponTalentTree.add_card(initial)
	_check(WeaponTalentTree.choices(initial) == ["S", "F", "W"], "fixed first fork order")
	for form: String in WeaponTalentTree.FORM_IDS:
		var preview := WeaponTalentTree.attack_preview(initial, form)
		_check(preview.get("before", {}).get("pellets", 0) == 1 and preview.get("after", {}).get("form", "") == form,
			"form previews native single shot and real candidate " + form)
		var state := WeaponTalentTree.choose(initial, form)
		_check(_count_complete_paths(state) == 6561, "%s supports every valid three-way route" % form)
		for tier in range(1, WeaponTalentTree.TOTAL_CHOICES):
			for _card in WeaponTalentTree.PER_TIER:
				_check(WeaponTalentTree.choices(state).is_empty(), "no early branch at %d cards" % int(state.card_count))
				state = WeaponTalentTree.add_card(state)
			var options := WeaponTalentTree.choices(state)
			_check(int(state.card_count) == (tier + 1) * 5 and options == ["%s%dA" % [form, tier], "%s%dM" % [form, tier], "%s%dB" % [form, tier]],
				"catalog %s tier %d has fixed choices at the recorded threshold" % [form, tier])
			for node_id in options:
				var info := WeaponTalentTree.node_info(node_id)
				_check(not info.get("description", "").is_empty() and WeaponTalentTree.is_valid(WeaponTalentTree.choose(state, node_id)), "catalog node " + node_id)
				_check(not WeaponTalentTree.attack_preview(state, node_id).get("after", {}).get("effect", "").is_empty(), "candidate preview " + node_id)
			state = WeaponTalentTree.choose(state, options[tier % 3])
		state = WeaponTalentTree.add_card(state)
		_check(int(state.card_count) == 46 and state.nodes.size() == 8 and WeaponTalentTree.choices(state).is_empty(), "cards after graduation")
	var invalid := WeaponTalentTree.fresh()
	invalid.schema = 999
	_check(WeaponTalentTree.choose(invalid, "S").is_empty() and WeaponTalentTree.add_card(invalid).is_empty(), "unknown schema blocked")


func _count_complete_paths(state: Dictionary) -> int:
	if state.nodes.size() >= WeaponTalentTree.TIERS:
		return 1 if WeaponTalentTree.choices(state).is_empty() else 0
	var advanced := state
	for _card in WeaponTalentTree.PER_TIER:
		advanced = WeaponTalentTree.add_card(advanced)
		if advanced.is_empty():
			return 0
	var complete := 0
	for node_id: String in WeaponTalentTree.choices(advanced):
		complete += _count_complete_paths(WeaponTalentTree.choose(advanced, node_id))
	return complete


func _verify_legacy(pistol: Dictionary) -> void:
	var legacy := WeaponInstance.ensure_weapon_item(pistol.merged({"bullet_module_id": "mod_bullet_blackhole"}, true))
	var old_effect := {"weapon_talent_stat": "range"}
	legacy["fate_upgrades"] = [{"slot_index": 1, "tarot_name": "权杖·八", "stable_card_id": BOUNCE,
		"orientation": "REVERSED", "effect_params_snapshot": old_effect}]
	legacy["fate_talent"] = {"schema": 1.0, "form": "S", "card_count": 1.0, "nodes": []}
	var migrated := WeaponInstance.from_item(legacy)
	var state := migrated.get_fate_talent()
	_check(state.schema == 2 and state.form == "S" and state.card_count == 1 and state.nodes.is_empty()
		and WeaponTalentTree.choices(state).is_empty(), "legacy form is preserved without giving fictitious cards")
	var stored := migrated.to_item_dictionary()
	_check(stored.bullet_module_id == "mod_bullet_blackhole" and stored.assembly_snapshot == legacy.assembly_snapshot
		and stored.fate_upgrades == legacy.fate_upgrades, "migration preserves bullet, assembly and old records")
	_check(WeaponTalentTree.installed_card(stored.fate_upgrades[0]).short_description == "射程 +1 米", "legacy card describes its actual recorded modifier")
	var first := WeaponTalentTree.normalize_saved({"schema": 1, "form": "S", "card_count": 5, "nodes": ["S1M"]})
	_check(first.nodes == ["S1M"] and first.card_count == 5 and WeaponTalentTree.choices(first).is_empty(), "already learned node survives migration")
	var old_pending := WeaponTalentTree.normalize_saved({"schema": 1, "form": "S", "card_count": 5, "nodes": []})
	_check(WeaponTalentTree.can_add_card(old_pending) and WeaponTalentTree.choices(old_pending).is_empty(), "old pending node moves to the new threshold")
	var unknown := {"schema": 99, "opaque": "keep"}
	legacy["fate_talent"] = unknown
	var unsupported := WeaponInstance.from_item(legacy)
	_check(not unsupported.has_free_fate_slot() and unsupported.to_item_dictionary().fate_talent == unknown, "unknown schema is retained verbatim and rejects new writes")


func _apply_bounce(reversed := false) -> Dictionary:
	var card := FateCardPresets.get_by_card_id(BOUNCE)
	card.set_orientation(FateCard.Orientation.REVERSED if reversed else FateCard.Orientation.UPRIGHT)
	return FateCardGameBridge.apply_card_instance(card)


func _buy_card() -> bool:
	return bool(_apply_bounce().get("success"))


func _remember_shot(projectile: Projectile3D) -> void:
	_shots.append({"position": projectile.global_position, "direction": projectile.direction,
		"damage": projectile.damage, "generation": int(projectile.fate_behavior.get("generation", -1)),
		"bounces": int(projectile.fate_behavior.get("bounce_count", 0))})


func _open_panel(player: Player3D) -> WeaponAssemblyTreePanel:
	var panel := PANEL.instantiate() as WeaponAssemblyTreePanel
	add_child(panel)
	var viewport_size := get_viewport().get_visible_rect().size
	panel.size = Vector2(minf(1120, viewport_size.x - 48), minf(500, viewport_size.y - 48))
	panel.set_layout_origin((viewport_size - panel.size) * 0.5)
	panel.set_weapon_owner(player)
	panel.talent_selected.connect(func(slot: int, id: String, node_id: String) -> void:
		_check(player.choose_weapon_talent(slot, id, node_id), "UI confirms the selected node")
		panel.refresh_from_owner()
		panel.set_required_choice(false))
	panel.show_panel()
	return panel


func _confirm_talent(panel: Control, choice: Button, weapon: WeaponInstance) -> void:
	var before := weapon.get_fate_talent()
	choice.pressed.emit()
	var confirm := panel.get_node_or_null("WeaponTalentConfirmation")
	_check(confirm != null and before == weapon.get_fate_talent(), "clicking a choice opens confirmation without mutating the route")
	if confirm == null:
		return
	for action: Button in confirm.find_children("*", "Button", true, false):
		if action.text == "确认":
			action.pressed.emit()
			return
	_check(false, "talent confirmation offers an accept button")


func _tile_state(tile: Node) -> int:
	if tile == null or tile.get_child_count() == 0:
		return -1
	return int(tile.get_child(0).get("state"))


func _center(control: Control) -> Vector2:
	return control.position + control.size * 0.5


func _symmetric_fork(panel: Control, tier: int) -> bool:
	var a := panel.find_child("S" if tier == 0 else "S%dA" % tier, true, false) as Control
	var m := panel.find_child("F" if tier == 0 else "S%dM" % tier, true, false) as Control
	var b := panel.find_child("W" if tier == 0 else "S%dB" % tier, true, false) as Control
	var threshold := WeaponTalentTree.cards_required(tier)
	var last := panel.find_child("Card_%02d" % threshold, true, false) as Control
	if a == null or m == null or b == null or last == null:
		return false
	for index in range(threshold - 4, threshold):
		var card := panel.find_child("Card_%02d" % index, true, false) as Control
		if card == null or not is_equal_approx(_center(card).y, _center(last).y):
			return false
	return is_equal_approx(_center(last).y, _center(m).y) and _center(a).y < _center(m).y and _center(b).y > _center(m).y \
		and (_center(a) + _center(b)).is_equal_approx(_center(m) * 2.0)


func _pending_preview_clear(panel: Control, ids: Array[String]) -> bool:
	var preview := panel.find_child("TalentHoverPreview", true, false) as Control
	var graph := panel.get_node_or_null("WeaponTalentGraph") as Control
	if preview == null or graph == null or not preview.is_visible_in_tree():
		return false
	var transform := preview.get_global_transform_with_canvas()
	var rect := transform * Rect2(Vector2.ZERO, preview.size)
	if not (graph.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, graph.size)).encloses(rect):
		return false
	for id: String in ids:
		var button := panel.find_child(id, true, false) as Control
		if button == null or rect.intersects(button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)):
			return false
	return true


func _verify_hover(panel: Control, weapon: WeaponInstance) -> void:
	var card := panel.find_child("Card_25", true, false) as Button
	var visual := card.get_child(0) as Control
	var hover := panel.find_child("TalentHoverPreview", true, false) as Control
	var original_size := card.size
	var state := weapon.get_fate_talent()
	var moving := DisplayServer.get_name() != "headless"
	if moving:
		_move_mouse(card.get_global_rect().get_center())
	else:
		card.mouse_entered.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var face := hover.find_child("TalentCardFace", true, false) as TextureRect
	_check(hover.visible and face.visible and face.texture != null, "hover displays the installed card with original face art")
	await get_tree().create_timer(0.21).timeout
	_check(visual.scale.is_equal_approx(Vector2.ONE * 1.16), "installed visual expands to its configured scale")
	_check(card.size == original_size and weapon.get_fate_talent() == state, "hover leaves hit area and weapon snapshot fixed")
	await _capture_if_requested("card_hover")
	if moving:
		_move_mouse(Vector2(5, 5))
	else:
		card.mouse_exited.emit()
	await get_tree().create_timer(0.34).timeout
	_check(not hover.visible and visual.scale.is_equal_approx(Vector2.ONE),
		"leaving smoothly restores the compact card (visible=%s, scale=%s)" % [hover.visible, visual.scale])
	var learned := panel.find_child("S4M", true, false) as Button
	learned.grab_focus()
	await get_tree().create_timer(0.20).timeout
	var attack := hover.find_child("AttackPreview", true, false) as Control
	_check(hover.visible and attack.visible and attack.get("_comparison").get("after", {}).get("effect") == "blast",
		"learned skill focus reconstructs its previous attack state")
	var description := hover.get("_description") as Label
	_check(description.get_visible_line_count() == description.get_line_count()
		and panel.get_global_rect().encloses(hover.get_global_rect()), "wrapped skill description fits its preview inside the panel")
	_check("裂爆手雷" in (hover.get("_skill_name") as Label).text, "learned node shows its granted skill name")
	await _capture_if_requested("skill_hover")


func _move_mouse(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)


func _send_ui_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event, true)
	event.pressed = false
	get_viewport().push_input(event, true)


func _capture_if_requested(stage: String) -> void:
	var directory := OS.get_environment("SHELLSTORM_WEAPON_TALENT_CAPTURE")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(directory.path_join("weapon_talent_%s.png" % stage))
	_check(error == OK, "render screenshot: " + stage)


func _check(value: bool, label: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error("WEAPON_TALENT_ASSERT: " + label)
