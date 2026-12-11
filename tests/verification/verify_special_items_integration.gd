extends Node

const RUN_SCHEMA := SpecialItemController3D.RUN_SCHEMA
const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
var failures: Array[String] = []
var checks := 0
var _persistent_edges := 0

func _ready() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error("SPECIAL_SKILLS_INTEGRATION_FAIL: " + message)

func _mouse(button: MouseButton, down: bool, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = at
	event.global_position = at
	Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().physics_frame

func _right(down: bool) -> void:
	await _mouse(MOUSE_BUTTON_RIGHT, down, Vector2(640, 430))

func _move_pointer(target: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = target
	move.global_position = target
	get_viewport().push_input(move, true)
	await get_tree().process_frame

func _hover(target: Control) -> void:
	await get_tree().process_frame
	await _move_pointer(target.get_global_transform_with_canvas() * (target.size * 0.5))

func _click(button: Control) -> void:
	# Exercise real GUI hit testing in viewport coordinates (headless OS windows may
	# have a different stretch transform and do not move the hardware pointer).
	await get_tree().process_frame
	await _click_at(button.get_global_transform_with_canvas() * (button.size * 0.5))

func _click_at(target: Vector2) -> void:
	await _move_pointer(target)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = target
		click.global_position = target
		get_viewport().push_input(click, true)
		await get_tree().process_frame

func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame

func _joy(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame

func _picker(ui: InventoryUI) -> Control:
	var result := ui.get_node_or_null("SpecialSkillPicker") as Control
	return result if is_instance_valid(result) and result.visible else null

func _run() -> void:
	var combat_only := "--combat-hud-only" in OS.get_cmdline_user_args()
	print("SPECIAL_SKILLS_INTEGRATION_STAGE: combat")
	await _verify_actual_dungeon()
	if not combat_only:
		print("SPECIAL_SKILLS_INTEGRATION_STAGE: 99F")
		await _verify_base_picker_and_refill()
	if failures.is_empty():
		var scope := "actual combat HUD, inventory lock, mouse skill use, and run snapshot"
		if not combat_only:
			scope += "; 99F skill picker and refill"
		print("SPECIAL_SKILLS_INTEGRATION_OK: %d checks; %s" % [checks, scope])
	get_tree().quit(0 if failures.is_empty() else 1)

func _verify_actual_dungeon() -> void:
	var dungeon := preload("res://scenes/Dungeon3D.tscn").instantiate() as Dungeon3D
	dungeon.test_mode = true
	add_child(dungeon)
	for _frame in 8:
		await get_tree().physics_frame
	var inventory := dungeon.get_inventory_module()
	var controller := dungeon.player.get_special_item_controller()
	controller.persistent_state_changed.connect(func() -> void: _persistent_edges += 1)
	var hud := dungeon.get_node("HUD/ReferenceCombatHUD/SpecialItemHUD") as SpecialItemHUD
	_check(hud.controller == controller and hud.get_ui_snapshot().info == "1/1", "the actual HUD shows one default use without inventory")
	var hud_icon := hud.find_child("SkillIcon", true, false) as TOTEM
	_check(hud_icon != null and hud_icon.get_icon_snapshot().glyph_index == 0 and hud.find_children("*", "SubViewport", true, false).is_empty(), "the HUD uses the flat burst glyph, never a 3D viewport")
	var readout := hud.find_child("SkillReadout", true, false) as Label
	_check(hud.is_visible_in_tree() and readout != null and not readout.visible and hud_icon != null and hud_icon.size == Vector2(52, 52), "combat shows the larger hex badge, not its retained text readout")
	_check(hud_icon != null and hud_icon.get_icon_snapshot().action_state == TOTEM.ActionState.READY and not hud.is_processing(), "a usable skill starts colored and does not poll")
	_check(inventory.get_item_count(SpecialItemCatalog.GRENADE) == 0, "a new run does not mint a backpack item")
	await _key(KEY_I)
	var ui := dungeon._inventory_ui
	_check(ui.is_inventory_open() and ui.special_equipment_slot.controller == controller, "actual I and equipment slot bind the same owner")
	await _click(ui.special_equipment_slot.get_node("SpecialItemButton") as Button)
	_check(_picker(ui) == null and controller.equip(SpecialItemCatalog.MOLOTOV).reason == "base_only", "combat UI and direct command both deny switching")
	await _right(true)
	_check(controller.get_snapshot().remaining == 1, "an open backpack blocks right click")
	await _key(KEY_I)
	await get_tree().physics_frame
	_check(controller.get_snapshot().remaining == 1, "closing inventory while held does not cast")
	await _right(false)
	await _right(true)
	_check(controller.get_snapshot().remaining == 0 and hud.get_ui_snapshot().info == "0/1", "real right click consumes the only use")
	_check(hud_icon != null and hud_icon.get_icon_snapshot().action_state == TOTEM.ActionState.SPENT and not hud.get_ui_snapshot().cooling and not hud.is_processing(), "the last use goes gray immediately, even if the controller still has a cooldown")
	await _right(false)
	controller._physics_process(float(controller.get_snapshot().cooldown_total))
	await _right(true)
	await _right(false)
	_check(_persistent_edges == 1 and controller.get_snapshot().remaining == 0, "repeated input and cooldown never mint an extra use")
	_check(hud_icon != null and hud_icon.get_icon_snapshot().action_state == TOTEM.ActionState.SPENT and hud_icon.material == null, "a spent badge stays gray after its cooldown ends")
	var legacy := ItemRegistry.get_instance().get_item(SpecialItemCatalog.GRENADE)
	inventory.add_item(legacy, 3)
	var slot := -1
	for entry: Dictionary in inventory.get_occupied_slots():
		if str(entry.item.id) == SpecialItemCatalog.GRENADE:
			slot = int(entry.slot)
	_check(slot >= 0, "legacy fixture is a real item")
	if slot >= 0:
		dungeon._on_inventory_item_clicked(slot, {})
	_check(controller.get_snapshot().remaining == 0 and inventory.get_item_count(SpecialItemCatalog.GRENADE) == 3, "legacy inventory click neither equips nor feeds the skill")
	var snapshot := dungeon.build_runtime_save_snapshot()
	_check(snapshot.special_items.schema == RUN_SCHEMA and snapshot.special_items.remaining == 0, "formal runtime snapshot exports a spent skill")
	controller.restore_state({})
	var wrong_map := snapshot.duplicate(true)
	wrong_map["runtime_map_id"] = "another_map"
	dungeon._restore_active_special_skill(wrong_map)
	_check(controller.get_snapshot().remaining == 1, "another map cannot overwrite the action loadout")
	var carry := snapshot.duplicate(true)
	carry[Dungeon3D.MISSION_OPERATIONS_DEPARTURE_CARRY_KEY] = true
	dungeon._restore_active_special_skill(carry)
	_check(controller.get_snapshot().remaining == 1, "departure carry cannot import spent charges")
	dungeon._restore_active_special_skill(snapshot)
	_check(controller.get_snapshot().remaining == 0 and inventory.get_item_count(SpecialItemCatalog.GRENADE) == 3, "same-map active restore keeps the spent skill and old items")
	await _verify_hud_cooldown(hud, hud_icon, controller)
	controller.pouring = true
	dungeon.player.set_input_locked(true)
	_check(not controller.pouring, "opening player input lock stops pour immediately")
	controller.pouring = true
	controller._notification(NOTIFICATION_PAUSED)
	_check(not controller.pouring, "tree pause cancels held pouring")
	controller.clear_world()
	var player := dungeon.player
	player.is_invincible = false
	var health_before := player.current_hp
	controller.world.add_fire(player.global_position, 1.25, 5.0, 12, player)
	controller.world._damage_fire_tick()
	_check(player.current_hp == health_before - 12, "own fire still damages the actual player")
	player.is_invincible = false
	controller.world.oil.append({"position": player.global_position, "burn_until": controller.world.clock + 5.0, "attacker": player})
	health_before = player.current_hp
	controller.world._damage_fire_tick()
	_check(player.current_hp == health_before - 16, "overlap uses only highest fire tick")
	player.is_invincible = true
	health_before = player.current_hp
	controller.world._damage_fire_tick()
	_check(player.current_hp == health_before, "fire still respects player invincibility")
	controller.clear_world()
	_check(controller.world.oil.is_empty() and controller.world.fires.is_empty() and controller.world.projectiles.is_empty(), "scene/floor cleanup owns all temporary fields")
	await _verify_character_abilities(dungeon)
	dungeon.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _verify_character_abilities(dungeon: Dungeon3D) -> void:
	var player := dungeon.player
	var controller := player.get_special_item_controller()
	var vision := player.get_node("PlayerVision3D") as PlayerVision3D
	var screen := SpecialItemCatalog.CHARACTER_EMERGENCY_SCREEN
	var cryo := SpecialItemCatalog.CHARACTER_CRYO_PULSE
	var scan := SpecialItemCatalog.CHARACTER_SCAN_BEACON
	var room_id := dungeon._current_room_id
	var previous_members: Array = dungeon._enemy_nodes_by_room.get(room_id, [])
	# 独立空域保留真正的玩家、视野、物理遮挡和地牢施放接缝，不依赖随机房形。
	player.set_physics_process(false)
	player.set_input_locked(false)
	player._state_machine.transition_to("idle", true)
	player.global_position += Vector3.UP * 80.0
	var at := player.global_position
	var visible_enemy := _character_skill_enemy(dungeon, room_id, at + Vector3(2.0, 0.0, 0.0))
	var other_room := _character_skill_enemy(dungeon, "outside", at + Vector3(-2.0, 0.0, 0.0))
	var behind_wall := _character_skill_enemy(dungeon, room_id, at + Vector3(0.0, 0.0, -5.0))
	var story := _character_skill_enemy(dungeon, room_id, at + Vector3(-2.0, 0.0, -2.0))
	story.enemy_data["narrative_spawned"] = true
	var boss := _character_skill_enemy(dungeon, room_id, at + Vector3(2.0, 0.0, 2.0))
	boss.enemy_kind = "boss"
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 3.0, 0.35)
	shape.shape = box
	wall.add_child(shape)
	dungeon.add_child(wall)
	wall.global_position = at + Vector3(0.0, 1.0, -2.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	vision.force_refresh()
	_check(vision.is_enemy_currently_visible(visible_enemy) and not vision.is_enemy_currently_visible(behind_wall), "角色脉冲夹具沿用真实视野与墙体遮挡")

	# test_mode 不接正式档；只注入已提交资格的内存夹具，不替换地牢动作入口。
	controller._unlocked_by_character_talent = func(id: String) -> bool: return SpecialItemCatalog.is_character_ability(id)
	var action := {"schema": RUN_SCHEMA, "skill_id": cryo, "remaining": 1}
	controller.restore_state(action)
	dungeon._enemy_nodes_by_room[room_id] = [behind_wall, story, boss, other_room]
	var before := controller.export_state()
	var edges := _persistent_edges
	_check(controller.request_use().reason == "no_eligible_target" and controller.export_state() == before and _persistent_edges == edges, "本房无可见合格目标时不扣额、不进入冷却、不写行动边")
	dungeon._enemy_nodes_by_room[room_id].append(visible_enemy)
	visible_enemy.apply_slow(0.4, 7.0)
	var enemy_hp := visible_enemy.current_hp
	var enemy_state := visible_enemy.ai_state
	await _right(true)
	await _right(false)
	_check(controller.get_snapshot().remaining == 0 and _persistent_edges == edges + 1, "实际右键施放冷凝脉冲只扣一次")
	_check(is_equal_approx(visible_enemy._cryo_pulse_remaining, 2.5) and is_equal_approx(visible_enemy.get_effective_slow_factor(), 0.4), "冷凝有独立计时且与更强原减速取低")
	_check(visible_enemy.current_hp == enemy_hp and visible_enemy.ai_state == enemy_state and controller.world.projectiles.is_empty(), "冷凝不伤害、不改 AI、不生成实体")
	for excluded: Enemy3D in [behind_wall, story, boss, other_room]:
		_check(excluded._cryo_pulse_remaining == 0.0, "遮挡、剧情、首领和房间外单位均不入选")
	visible_enemy.apply_slow(0.85, 7.0)
	var old_slow: Dictionary = visible_enemy.export_runtime_state()
	_check(is_equal_approx(visible_enemy.get_effective_slow_factor(), 0.6) and not old_slow.has("cryo_pulse_remaining"), "冷凝强于原减速时生效，但不并入旧减速或存档字段")
	var spent := controller.export_state()
	controller.restore_state(spent)
	_check(controller.export_state() == spent and is_equal_approx(visible_enemy.get_effective_slow_factor(), 0.85), "续档保持耗尽与冷却，冷凝不复活且原减速保留")

	action.skill_id = scan
	controller.restore_state(action)
	var base_range := vision.vision_range
	var beyond := at + Vector3.RIGHT * (base_range + 3.0)
	_check(not vision.is_position_visible(beyond), "基线视野不能看见超距位置")
	_check(controller.request_use().success and controller.get_snapshot().remaining == 0, "扫描被视野接受才扣额度")
	var scanned := vision.get_snapshot()
	_check(is_equal_approx(float(scanned.range), base_range + 6.0) and is_equal_approx(float(scanned.scan_beacon_remaining), 8.0) and vision.is_position_visible(beyond), "扫描使用八秒临时六米远距")
	_check(not vision.is_position_visible(behind_wall.global_position) and vision.vision_range == base_range, "扫描不穿墙，不改基础视野字段")
	var hud := dungeon.get_node("HUD/ReferenceCombatHUD/SpecialItemHUD") as SpecialItemHUD
	var icon := hud.find_child("SkillIcon", true, false) as TOTEM
	_check(icon != null and icon.get_icon_snapshot().character_glyph and icon.get_icon_snapshot().action_state == TOTEM.ActionState.SPENT, "角色图腾按原 HUD 耗尽规则变灰")
	spent = controller.export_state()
	controller.clear_world()
	_check(controller.export_state() == spent and not vision.is_position_visible(beyond), "清场取消扫描而不返还额度")

	action.skill_id = screen
	controller.restore_state(action)
	_check(controller.request_use().success and player._character_guard_remaining == 4.0, "护幕进入四秒角色保护状态")
	player.is_invincible = false
	var health := player.current_hp
	player.notify_attacked_by(visible_enemy)
	player.take_damage(12)
	_check(player.current_hp == health - 6, "护幕只减半已计算的合格敌方伤害")
	player.is_invincible = false
	health = player.current_hp
	player.take_damage(8)
	_check(player.current_hp == health - 8, "无敌方来源的游戏伤害保持不变")
	player.is_invincible = false
	health = player.current_hp
	player.notify_attacked_by(visible_enemy)
	player.take_damage(8, false, Vector3.ZERO, false, 0.0, true)
	_check(player.current_hp == health - 8, "命运生命代价不受护幕影响")
	spent = controller.export_state()
	controller.restore_state(spent)
	_check(controller.export_state() == spent and player._character_guard_remaining == 0.0, "续档不重放护幕")
	dungeon._enemy_nodes_by_room[room_id] = previous_members

func _character_skill_enemy(dungeon: Dungeon3D, room_id: String, at: Vector3) -> Enemy3D:
	var enemy := Dungeon3D.ENEMY_SCENE.instantiate() as Enemy3D
	enemy.room_id = room_id
	enemy.position = dungeon.to_local(at)
	dungeon.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy

func _verify_hud_cooldown(hud: SpecialItemHUD, icon: TOTEM, controller: SpecialItemController3D) -> void:
	if icon == null:
		return
	var previous := controller.export_state()
	var edges_before := _persistent_edges
	controller.clear_world()
	controller.set_physics_process(false)
	controller.restore_state({"schema": RUN_SCHEMA, "skill_id": SpecialItemCatalog.GASOLINE, "remaining": 3})
	_check(icon.get_icon_snapshot().glyph_index == 2 and icon.get_icon_snapshot().action_state == TOTEM.ActionState.READY, "the main combat HUD switches to the equipped flat oil glyph")
	var used := controller.request_use()
	_check(used.success and controller.get_snapshot().remaining == 2, "a real deposit starts a cooldown with uses left")
	var duration := float(controller.get_snapshot().cooldown_total)
	_check(duration > 0.0 and hud.get_ui_snapshot().cooling and hud.is_processing() and icon.get_icon_snapshot().action_state == TOTEM.ActionState.COOLING and is_zero_approx(icon.get_icon_snapshot().cooldown_fill), "cooldown shows the bottom of the sweep on the same use event")
	_check(controller.request_use().reason == "cooldown", "while recovering, the next cast is denied by the unchanged owner")
	# Advance the owner's physics clock deterministically, never the HUD's own time.
	controller._physics_process(duration * 0.25)
	await get_tree().process_frame
	await get_tree().process_frame
	var quarter := float(icon.get_icon_snapshot().cooldown_fill)
	var sweep := icon.material as ShaderMaterial
	_check(is_equal_approx(quarter, 0.25) and sweep != null and is_equal_approx(float(sweep.get_shader_parameter("fill_progress")), quarter), "render uniform follows the real cooldown fraction between events")
	get_tree().paused = true
	controller.set_physics_process(true)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(is_equal_approx(controller.cooldown_remaining, duration * 0.75) and is_equal_approx(float(icon.get_icon_snapshot().cooldown_fill), quarter), "pausing freezes the owner clock and the shown fill")
	controller.set_physics_process(false)
	get_tree().paused = false
	var host := hud.get_parent() as Control
	host.hide()
	_check(not hud.is_processing(), "a hidden ancestor HUD does not poll cooldown")
	controller._physics_process(duration * 0.5)
	host.show()
	_check(hud.is_processing() and is_equal_approx(float(icon.get_icon_snapshot().cooldown_fill), 0.75), "showing the HUD samples the current fraction immediately")
	var checkpoint := controller.export_state()
	controller._physics_process(duration)
	_check(not hud.get_ui_snapshot().cooling and not hud.is_processing() and icon.material == null and icon.get_icon_snapshot().action_state == TOTEM.ActionState.READY and controller.get_snapshot().remaining == 2, "cooldown ends at full color without creating charges or retaining the effect")
	controller.restore_state(checkpoint)
	_check(hud.is_processing() and is_equal_approx(float(icon.get_icon_snapshot().cooldown_fill), 0.75), "a restored cooldown starts at its actual elapsed fraction")
	_check(_persistent_edges == edges_before + 1, "visual updates, pause, and restore do not create persistent writes")
	controller.restore_state(previous)
	controller.clear_world()
	controller.set_physics_process(true)

func _verify_base_picker_and_refill() -> void:
	GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_SUCCESSFUL_RETURN_99F, GameEntryFlow.SPAWN_BASE_99F)
	var tower_scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := tower_scene.instantiate() as TowerDescent3D
	tower.test_mode = true
	add_child(tower)
	for _frame in 24:
		await get_tree().physics_frame
	var facility := tower.get_node_or_null("Blocks/Base") as Node3D
	var base_room: Node3D = tower._room_by_id.get("facility")
	_check(base_room != null and facility != null, "formal Tower has a physical 99F base")
	if base_room == null:
		tower.queue_free()
		return
	var controller := tower.player.get_special_item_controller()
	var ui := tower._inventory_ui
	# Same owner used by the formal physical-location update; start outside the base.
	tower.player.global_position = base_room.global_position + Vector3.UP * 12.0
	tower._update_facility_combat_lock()
	controller.restore_state({"schema": RUN_SCHEMA, "skill_id": SpecialItemCatalog.GRENADE, "remaining": 0})
	_check(not controller.can_equip() and controller.get_snapshot().remaining == 0, "above the 99F floor is not the equipment area")
	tower.player.global_position = base_room.global_position + Vector3(0.0, 0.05, 2.7)
	tower.player.velocity = Vector3.ZERO
	tower._update_facility_combat_lock()
	_check(controller.can_equip() and controller.get_snapshot().remaining == 1, "arriving at actual base replenishes the default skill")
	_check(not tower.player.combat_enabled and not controller.request_use().success, "base is still a no-combat space")
	await _key(KEY_I)
	_check(ui.is_inventory_open(), "base opens the actual I inventory")
	var slot := ui.special_equipment_slot.get_node("SpecialItemButton") as Button
	await _click(slot)
	var picker := _picker(ui)
	_check(picker != null, "base slot click opens the skill picker")
	if picker != null:
		await _verify_grid_readout(picker, controller)
	await _key(KEY_ESCAPE)
	_check(_picker(ui) == null and ui.is_inventory_open() and not get_tree().paused and slot.has_focus(), "first Escape closes only the picker and restores slot focus")
	await _key(KEY_ESCAPE)
	_check(not ui.is_inventory_open() and not get_tree().paused, "second Escape closes only inventory")
	await _key(KEY_TAB)
	_check(ui.is_inventory_open(), "Tab still opens inventory outside the picker")
	await _verify_locked_tile(ui, slot, controller)
	await _click(slot)
	await _key(KEY_TAB)
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	_check(_picker(ui) == null and slot.has_focus() and controller.get_snapshot().skill_id == SpecialItemCatalog.MOLOTOV, "keyboard confirmation immediately equips an unlocked skill")
	await _click(slot)
	picker = _picker(ui)
	if picker != null:
		var gas := picker.find_child(SpecialItemCatalog.GASOLINE, true, false) as Button
		if gas != null:
			await _click(gas)
	_check(_picker(ui) == null and slot.has_focus() and controller.get_snapshot().skill_id == SpecialItemCatalog.GASOLINE and controller.get_snapshot().remaining == 25, "one actual click equips gasoline at full uses and returns focus")
	var slot_icon := slot.get_node_or_null("SkillIcon") as TOTEM
	var base_hud := tower.get_node("HUD/ReferenceCombatHUD/SpecialItemHUD") as SpecialItemHUD
	var hud_icon := base_hud.find_child("SkillIcon", true, false) as TOTEM
	_check(slot_icon != null and hud_icon != null and slot_icon.get_icon_snapshot().glyph_index == 2 and hud_icon.get_icon_snapshot().glyph_index == 2 and base_hud.get_ui_snapshot().info == "25/25", "the same flat icon follows the equipped skill in the slot and HUD")
	await _key(KEY_I)
	tower.player.global_position = base_room.global_position + Vector3.UP * 12.0
	tower._update_facility_combat_lock()
	controller.restore_state({"schema": RUN_SCHEMA, "skill_id": SpecialItemCatalog.GASOLINE, "remaining": 3})
	_check(not controller.can_equip() and controller.get_snapshot().remaining == 3, "leaving 99F leaves the running skill untouched")
	tower.player.global_position = base_room.global_position + Vector3(0.0, 0.05, 2.7)
	tower._update_facility_combat_lock()
	_check(controller.get_snapshot().skill_id == SpecialItemCatalog.GASOLINE and controller.get_snapshot().remaining == 25, "reentering base refills the same equipped skill")
	var repeat := controller.export_state()
	tower._update_facility_combat_lock()
	_check(controller.export_state() == repeat, "standing in the base is an idempotent check")
	var scan := SpecialItemCatalog.CHARACTER_SCAN_BEACON
	controller._unlocked_by_character_talent = func(id: String) -> bool: return id == scan
	await _key(KEY_I)
	await _click(slot)
	picker = _picker(ui)
	var scan_tile := picker.find_child(scan, true, false) as Button if picker != null else null
	if scan_tile != null:
		await _click(scan_tile)
	_check(_picker(ui) == null and slot.has_focus() and controller.get_snapshot().skill_id == scan and controller.get_snapshot().remaining == 1, "I 槽可装配已解锁角色技能并恢复焦点")
	_check(slot_icon != null and hud_icon != null and slot_icon.get_icon_snapshot().character_glyph and hud_icon.get_icon_snapshot().character_glyph, "同一个角色矢量图腾跟随 I 槽和 HUD")
	await _key(KEY_I)

	# Alternate route uses the same shared host but must carry, not replenish, zero uses.
	tower.player.global_position = ExpeditionEntryContext.TOWER03_SPAWN
	tower._update_facility_combat_lock()
	controller.restore_state({"schema": RUN_SCHEMA, "skill_id": SpecialItemCatalog.GRENADE, "remaining": 0})
	tower._expedition_entry_source = ExpeditionEntryContext.TOWER03
	var rooftop_return := tower._build_successful_extraction_carry_snapshot()
	var rooftop_skill := rooftop_return.get("special_items", {}) as Dictionary
	_check(rooftop_skill.get("schema") == RUN_SCHEMA and rooftop_skill.get("remaining", -1) == 0, "successful rooftop return carries the spent skill")
	tower._expedition_entry_source = ExpeditionEntryContext.BASE
	_check(not tower._build_successful_extraction_carry_snapshot().has("special_items"), "99F return does not copy spent charges")
	controller.restore_state({})
	tower._returning_to_tower03 = true
	tower._restore_rooftop_special_skill(rooftop_return)
	_check(controller.get_snapshot().remaining == 0 and not controller.can_equip(), "actual alternate return type restores zero uses and cannot equip")
	tower.queue_free()
	await get_tree().process_frame

func _picker_label(picker: Control, field: String) -> String:
	var label := picker.find_child(field, true, false) as Label
	return label.text if label != null else ""

func _verify_grid_readout(picker: Control, controller: SpecialItemController3D) -> void:
	var grid := picker.find_child("SkillChoices", true, false) as GridContainer
	var details := picker.find_child("SkillDetails", true, false) as Control
	var close := picker.find_child("CloseButton", true, false) as Button
	var expected_slots := controller.get_skill_choices().size()
	_check(grid != null and grid.get_child_count() == expected_slots and details != null and close != null, "全部已登记技能共用同一个六边网格与侧栏")
	if grid == null or grid.get_child_count() != 6 or details == null or close == null:
		return
	for skill_id: String in SpecialItemCatalog.character_ability_ids():
		var tile := grid.get_node_or_null(skill_id) as Button
		var icon := tile.get_node_or_null("SkillIcon") as TOTEM if tile != null else null
		_check(icon != null and icon.get_icon_snapshot().locked and icon.get_icon_snapshot().character_glyph, "角色技能显示锁定矢量图腾：" + skill_id)
		if tile != null:
			await _hover(tile)
			_check(_picker_label(picker, "SkillNotice").contains("在 Y 角色天赋点亮"), "锁定说明指向角色天赋页")
	await _move_pointer(Vector2(8, 8))
	var grenade := grid.get_node(SpecialItemCatalog.GRENADE) as Button
	var fire := grid.get_node(SpecialItemCatalog.MOLOTOV) as Button
	var gas := grid.get_node(SpecialItemCatalog.GASOLINE) as Button
	var glyph_indices: Array[int] = []
	for tile: Button in [grenade, fire, gas]:
		var icon := tile.get_node_or_null("SkillIcon") as TOTEM
		_check(icon != null and tile is TOTEM.HexButton and icon.get_hexagon().size() == 6, "a flat glyph and six vertices share the skill silhouette")
		if icon != null:
			glyph_indices.append(int(icon.get_icon_snapshot().glyph_index))
	_check(glyph_indices == [0, 1, 2] and grid.find_children("*", "SubViewport", true, false).is_empty() and details.get_global_rect().position.x > grid.get_global_rect().end.x, "three distinct atlas glyphs with no 3D viewports and a nonoverlapping sidebar")
	_check(close.has_focus() and _picker_label(picker, "SkillName") == "手雷" and _picker_label(picker, "SkillState") == "已装备", "safe default focus shows the currently equipped grenade")
	var old_state := controller.export_state()
	await _click_at(gas.get_global_transform_with_canvas() * Vector2(3.0, 3.0))
	_check(picker.is_visible_in_tree() and controller.export_state() == old_state and close.has_focus(), "clicking inside a tile rectangle but outside its actual hexagon never equips or steals focus")
	await _hover(gas)
	_check(_picker_label(picker, "SkillName") == "汽油瓶" and _picker_label(picker, "SkillUses") == "上限 25 份" and _picker_label(picker, "SkillDescription") == SpecialItemCatalog.get_item(SpecialItemCatalog.GASOLINE).description, "mouse hover previews the correct description and unit")
	await _move_pointer(Vector2(8, 8))
	_check(_picker_label(picker, "SkillName") == "手雷", "leaving the grid restores the equipped detail when focus is on Return")
	await _key(KEY_TAB)
	_check(grenade.has_focus() and picker.is_visible_in_tree(), "Tab enters the grid without closing the inventory")
	await _key(KEY_RIGHT)
	_check(fire.has_focus() and _picker_label(picker, "SkillName") == "燃烧瓶", "keyboard navigation changes only the side readout")
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	_check(gas.has_focus() and _picker_label(picker, "SkillName") == "汽油瓶", "gamepad D-pad drives the same detail and focus")
	await _joy(JOY_BUTTON_DPAD_DOWN)
	_check(close.has_focus() and _picker_label(picker, "SkillName") == "手雷", "focus stays in the picker and the exit is reachable")
	await _click(grenade)
	_check(controller.export_state() == old_state and picker.is_visible_in_tree(), "hover, navigation, and clicking the current skill do not submit or refill")

func _verify_locked_tile(ui: InventoryUI, slot: Button, controller: SpecialItemController3D) -> void:
	# Test-only: simulate a talent skill without shipping any new content or changing unlock rules.
	var fire_definition := SpecialItemCatalog._definitions[SpecialItemCatalog.MOLOTOV] as Dictionary
	var previous_unlock := str(fire_definition.unlock)
	fire_definition["unlock"] = "talent"
	await _click(slot)
	var picker := _picker(ui)
	_check(picker != null, "picker opens with a locked choice in the catalog")
	if picker != null:
		var locked := picker.find_child(SpecialItemCatalog.MOLOTOV, true, false) as Button
		var gas := picker.find_child(SpecialItemCatalog.GASOLINE, true, false) as Button
		if locked != null and gas != null:
			var icon := locked.get_node("SkillIcon") as TOTEM
			var unlocked_icon := gas.get_node("SkillIcon") as TOTEM
			var locked_ink: Color = icon.get_icon_snapshot().ink
			var open_ink: Color = unlocked_icon.get_icon_snapshot().ink
			_check(is_equal_approx(locked_ink.r, locked_ink.g) and is_equal_approx(locked_ink.g, locked_ink.b) and not is_equal_approx(open_ink.r, open_ink.g) and _picker_label(locked, "TileState") == "未解锁", "only the locked glyph is gray and marked")
			var old_state := controller.export_state()
			await _hover(locked)
			_check(_picker_label(picker, "SkillName") == "燃烧瓶" and _picker_label(picker, "SkillState") == "未解锁" and _picker_label(picker, "SkillNotice").contains("天赋"), "locked choice is inspectable by mouse and explains how to unlock")
			await _click(locked)
			_check(_picker(ui) == picker and locked.has_focus() and controller.export_state() == old_state, "clicking gray keeps focus and never equips")
			await _key(KEY_RIGHT)
			await _joy(JOY_BUTTON_DPAD_LEFT)
			_check(locked.has_focus() and _picker_label(picker, "SkillState") == "未解锁", "controller focus can land on a gray tile from a neighboring tile")
			await _joy(JOY_BUTTON_A)
			_check(_picker(ui) == picker and controller.export_state() == old_state and controller.equip(SpecialItemCatalog.MOLOTOV).reason == "locked_skill", "keyboard/gamepad confirmation and the controller both respect the lock")
			var commit := controller._commit_selection
			controller._commit_selection = func(_id: String, _expected: String) -> Dictionary: return {"success": false, "reason": "save_failed"}
			await _key(KEY_RIGHT)
			await _key(KEY_ENTER)
			controller._commit_selection = commit
			_check(_picker(ui) == picker and controller.export_state() == old_state and _picker_label(picker, "SkillNotice").contains("未能保存"), "failed save keeps the picker and the old choice")
		else:
			_check(false, "locked and unlocked fixtures both have tiles")
		await _joy(JOY_BUTTON_B)
		_check(_picker(ui) == null and slot.has_focus(), "gamepad cancel closes the picker and returns to the slot")
	fire_definition["unlock"] = previous_unlock
