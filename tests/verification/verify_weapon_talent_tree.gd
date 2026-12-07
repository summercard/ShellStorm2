extends Node3D

const PLAYER := preload("res://scenes/Player3D.tscn")
const PANEL := preload("res://scenes/WeaponAssemblyTreePanel.tscn")
const TILE := preload("res://src/ui/weapon_build/WeaponTalentTile.gd")
const OVERCLOCK := "fate_overclock"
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
	_check(not _buy_card(), "cannot buy before selecting form")
	_check(not player.choose_weapon_talent(0, sibling.weapon_instance_id, "F"), "stale instance command")
	_check(player.choose_weapon_talent(0, owned.weapon_instance_id, "S"), "select spread form")
	_check(not player.choose_weapon_talent(0, owned.weapon_instance_id, "F"), "cannot replace form")
	var form_damage := player.weapon.damage
	var ammo := player.weapon.current_ammo
	player.weapon.projectile_spawned.connect(_remember_shot)
	_check(player.weapon.try_fire(Vector3.FORWARD, player), "fire spread form")
	_check(_shots.size() == 5 and player.weapon.current_ammo == ammo - 1, "five real pellets for one round")
	var span := 0.0
	if _shots.size() == 5:
		span = (_shots.front().direction as Vector3).angle_to(_shots.back().direction)
	_check(is_equal_approx(span, deg_to_rad(50.0)), "50 degree spread")
	_check(_shots.all(func(row: Dictionary) -> bool: return row.damage < form_damage and row.generation == 0), "pellets share damage budget")
	var card := FateCardPresets.get_by_card_id(OVERCLOCK)
	var original_rate := player.weapon.fire_rate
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
	await _capture_if_requested("empty")
	for index in range(20):
		_check(_buy_card(), "purchase %d through FateCardGameBridge" % (index + 1))
		if (index + 1) % 5 == 0:
			var tier := int(float(index + 1) / 5.0)
			_check(WeaponTalentTree.choices(owned.get_fate_talent()).size() == 3, "exactly three options at tier %d" % tier)
			_check(not _buy_card(), "pending decision blocks another card")
			_check(not player.choose_weapon_talent(0, owned.weapon_instance_id, "S%dA" % tier, func() -> bool: return false)
				and WeaponTalentTree.choices(owned.get_fate_talent()).size() == 3, "failed save rolls back the decision")
			panel.refresh_from_owner()
			await get_tree().process_frame
			_check(_symmetric_fork(panel, tier), "tier %d branches equally around the fifth card after upper-lane choices" % tier)
			if tier == 1:
				await _capture_if_requested("first_fork")
			if tier == 4:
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
					_send_ui_action(&"ui_up")
					await get_tree().process_frame
					await get_tree().process_frame
					_check(get_viewport().gui_get_focus_owner() == panel.find_child("S4A", true, false), "up reaches the upper branch")
					_send_ui_action(&"ui_down")
					await get_tree().process_frame
					await get_tree().process_frame
					_check(get_viewport().gui_get_focus_owner() == middle, "down returns to the middle branch")
				_check(_tile_state(panel.find_child("Card_20", true, false)) == TILE.State.INSTALLED, "fifth purchased card becomes a small installed hex")
				_check(_tile_state(middle) == TILE.State.CHOICE and _tile_state(panel.find_child("Card_21M", true, false)) == TILE.State.LOCKED,
					"available junction and future locked continuation have distinct states")
				await _capture_if_requested("pending")
				if middle != null:
					middle.pressed.emit()
				await get_tree().process_frame
				_check(_tile_state(panel.find_child("S4M", true, false)) == TILE.State.LEARNED and _tile_state(panel.find_child("S4A", true, false)) == TILE.State.LOCKED,
					"selected junction is lit and unchosen junction shows a gray lock")
				_check(panel.find_child("Card_21M", true, false) == null and _tile_state(panel.find_child("Card_21", true, false)) == TILE.State.SOCKET,
					"only the chosen route carries a new empty socket")
				var last_card := panel.find_child("Card_25", true, false) as Control
				var canvas := panel.find_child("TalentTrackCanvas", true, false) as Control
				_check(last_card != null and canvas != null and last_card.position.x + last_card.size.x <= canvas.size.x,
					"complete next group fits inside the scrollable graph")
				await _capture_if_requested("selected")
				await _verify_hover(panel, owned)
			else:
				_check(player.choose_weapon_talent(0, owned.weapon_instance_id, "S%dA" % tier), "choose one route")
	panel.queue_free()
	_check(player.weapon.fire_rate > original_rate and not card.effect.has("weapon_talent_stat"), "stat projector applies without mutating catalog")
	_check(int(sibling.get_fate_talent().card_count) == 0, "sibling progression stays untouched")
	_check(player.get_weapon_talent_skill_unlocked("special_talent_blast"), "chosen node grants a real special skill")
	var controller := player.get_special_item_controller()
	controller.configure(player, Callable(), func() -> bool: return true, Callable(), Callable(), player.get_weapon_talent_skill_unlocked)
	_check(bool(controller.equip("special_talent_blast").success), "I skill controller equips node skill")
	var serialized := owned.to_item_dictionary()
	var restored := WeaponInstance.from_item(JSON.parse_string(JSON.stringify(serialized)) as Dictionary)
	_check(restored.weapon_instance_id == owned.weapon_instance_id and restored.get_fate_talent() == owned.get_fate_talent() and restored.fate_upgrades.size() == 20, "JSON roundtrip with cards and branch decisions")
	_check(player.choose_weapon_talent(1, sibling.weapon_instance_id, "W") and player.switch_weapon_slot(1), "switch to wingman pistol")
	_shots.clear()
	_check(player.weapon.try_fire(Vector3.FORWARD, player) and _shots.size() == 2, "wingman shoots from independent point")
	if _shots.size() == 2:
		_check(_shots[0].position.distance_to(_shots[1].position) > 0.25 and _shots[1].generation == 1, "wingman shot has its own origin and lineage")
	var third := WeaponInstance.ensure_weapon_item(pistol)
	_check(bool(player.equip_weapon_item_to_slot(third, 1).get("success")), "equip an unmodified pistol")
	var focus_id := player.get_equipped_weapon_instance_id_for_slot(1)
	_check(player.choose_weapon_talent(1, focus_id, "F"), "choose focused fire")
	for _index in range(5):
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
	for form: String in WeaponTalentTree.FORM_IDS:
		var state := WeaponTalentTree.choose(WeaponTalentTree.fresh(), form)
		_check(_count_complete_paths(state) == 6561, "%s supports every valid three-way route" % form)
		for tier in range(1, 9):
			for _count in range(5):
				state = WeaponTalentTree.add_card(state)
			var options := WeaponTalentTree.choices(state)
			_check(options.size() == 3, "catalog %s tier %d has three choices" % [form, tier])
			for node_id in options:
				var info := WeaponTalentTree.node_info(node_id)
				_check(not info.get("description", "").is_empty() and WeaponTalentTree.is_valid(WeaponTalentTree.choose(state, node_id)), "catalog node " + node_id)
				_check(not WeaponTalentTree.attack_preview(state, node_id).get("after", {}).get("effect", "").is_empty(), "candidate preview " + node_id)
			state = WeaponTalentTree.choose(state, options[tier % 3])
		state = WeaponTalentTree.add_card(state)
		_check(int(state.card_count) == 41 and state.nodes.size() == 8 and WeaponTalentTree.choices(state).is_empty(), "cards after graduation")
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


func _buy_card() -> bool:
	return bool(FateCardGameBridge.apply_card_instance(FateCardPresets.get_by_card_id(OVERCLOCK)).get("success"))


func _remember_shot(projectile: Projectile3D) -> void:
	_shots.append({"position": projectile.global_position, "direction": projectile.direction,
		"damage": projectile.damage, "generation": int(projectile.fate_behavior.get("generation", -1))})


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


func _tile_state(tile: Node) -> int:
	if tile == null or tile.get_child_count() == 0:
		return -1
	return int(tile.get_child(0).get("state"))


func _center(control: Control) -> Vector2:
	return control.position + control.size * 0.5


func _symmetric_fork(panel: Control, tier: int) -> bool:
	var a := panel.find_child("S%dA" % tier, true, false) as Control
	var m := panel.find_child("S%dM" % tier, true, false) as Control
	var b := panel.find_child("S%dB" % tier, true, false) as Control
	var last := panel.find_child("Card_%02d" % (tier * 5), true, false) as Control
	if a == null or m == null or b == null or last == null:
		return false
	for index in range(tier * 5 - 4, tier * 5):
		var card := panel.find_child("Card_%02d" % index, true, false) as Control
		if card == null or not is_equal_approx(_center(card).y, _center(last).y):
			return false
	return is_equal_approx(_center(last).y, _center(m).y) and _center(a).y < _center(m).y and _center(b).y > _center(m).y \
		and (_center(a) + _center(b)).is_equal_approx(_center(m) * 2.0)


func _verify_hover(panel: Control, weapon: WeaponInstance) -> void:
	var card := panel.find_child("Card_20", true, false) as Button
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
