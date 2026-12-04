extends Node
## Actual combat HUD and base inventory/vendor UI, then an isolated art/VFX showroom.
const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
var _output := ""
var _failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run")

func _capture(filename: String) -> Image:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	if picture == null or picture.is_empty() or picture.save_png(_output.path_join(filename)) != OK:
		_failures.append("screenshot " + filename)
		return null
	return picture

func _capture_combat_hud() -> void:
	var dungeon := preload("res://scenes/Dungeon3D.tscn").instantiate() as Dungeon3D
	dungeon.test_mode = true
	add_child(dungeon)
	for _frame in 16:
		await get_tree().physics_frame
	var hud := dungeon.get_node("HUD/ReferenceCombatHUD/SpecialItemHUD") as SpecialItemHUD
	var icon := hud.find_child("SkillIcon", true, false) as TOTEM
	var readout := hud.find_child("SkillReadout", true, false) as Label
	if not hud.is_visible_in_tree() or icon == null or readout == null or readout.is_visible_in_tree():
		_failures.append("combat special-skill badge missing or draws a readout")
	else:
		await _capture("special_skill_hud.png")
		await _capture_cooldown(dungeon.player.get_special_item_controller(), icon)
	dungeon.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _capture_cooldown(controller: SpecialItemController3D, icon: TOTEM) -> void:
	# Freeze automatic steps only in the fixture, then sample the owner's actual
	# cooldown at fractions reproducible in both renderer resolutions.
	controller.set_physics_process(false)
	controller.restore_state({"schema": SpecialItemController3D.RUN_SCHEMA, "skill_id": SpecialItemCatalog.GASOLINE, "remaining": 2})
	var ready := await _capture("special_skill_hud_gasoline.png")
	if not controller.request_use().success:
		_failures.append("combat fixture did not place the first oil charge")
		return
	var duration := float(controller.get_snapshot().cooldown_total)
	var frames: Array[Image] = []
	var previous := 0.0
	for percentage: int in [20, 50, 80]:
		var progress := percentage * 0.01
		controller._physics_process(duration * (progress - previous))
		var frame := await _capture("special_skill_hud_cooldown_%d.png" % percentage)
		frames.append(frame)
		previous = progress
		if not is_equal_approx(icon.get_icon_snapshot().cooldown_fill, progress):
			_failures.append("rendered cooldown does not match the owner at %d%%" % percentage)
	controller._physics_process(duration)
	var recovered := await _capture("special_skill_hud_recovered.png")
	if icon.get_icon_snapshot().action_state != TOTEM.ActionState.READY:
		_failures.append("completion did not restore the colored icon")
	controller.clear_world()
	if not controller.request_use().success or controller.get_snapshot().remaining != 0:
		_failures.append("combat fixture did not spend the last oil charge")
		return
	var spent := await _capture("special_skill_hud_spent.png")
	controller._physics_process(duration)
	if icon.get_icon_snapshot().action_state != TOTEM.ActionState.SPENT:
		_failures.append("the last charge became colored again when its cooldown ended")
	if ready != null and recovered != null and spent != null and null not in frames:
		_check_cooldown_pixels(icon, frames)

func _check_cooldown_pixels(icon: TOTEM, frames: Array[Image]) -> void:
	var transform := icon.get_global_transform_with_canvas()
	var pixel_scale := Vector2(frames[0].get_size()) / get_viewport().get_visible_rect().size
	var center := icon.size * 0.5
	var hex := icon.get_hexagon()
	var span := (hex[3].y - hex[0].y) * 0.22
	var upper := Vector2i((transform * (center - Vector2(0.0, span)) * pixel_scale).round())
	var lower := Vector2i((transform * (center + Vector2(0.0, span)) * pixel_scale).round())
	var early_lower := frames[0].get_pixelv(lower)
	var mid_lower := frames[1].get_pixelv(lower)
	var mid_upper := frames[1].get_pixelv(upper)
	var late_upper := frames[2].get_pixelv(upper)
	for pixel: Color in [early_lower, mid_lower, mid_upper, late_upper]:
		if absf(pixel.r - pixel.g) > 0.02 or absf(pixel.g - pixel.b) > 0.02:
			_failures.append("cooldown sample must be neutral gray")
			break
	if mid_lower.r <= early_lower.r + 0.035 or late_upper.r <= mid_upper.r + 0.035:
		_failures.append("rendered gray fill must lighten the bottom before the top")
	var bounds := Rect2(transform.origin * pixel_scale, icon.size * pixel_scale)
	print("SPECIAL_SKILL_HUD_PIXEL_BOUNDS: %s; bottom %.3f → %.3f; top %.3f → %.3f" % [bounds, early_lower.r, mid_lower.r, mid_upper.r, late_upper.r])

func _capture_picker_states(ui: InventoryUI, slot: Button) -> void:
	slot.pressed.emit()
	await get_tree().process_frame
	var picker := ui.get_node_or_null("SpecialSkillPicker") as Control
	if picker == null:
		_failures.append("skill picker did not open")
		return
	var panel := picker.find_child("SkillPickerPanel", true, false) as Control
	var grid := picker.find_child("SkillChoices", true, false) as GridContainer
	var details := picker.find_child("SkillDetails", true, false) as Control
	var gas := picker.find_child(SpecialItemCatalog.GASOLINE, true, false) as Button
	var close := picker.find_child("CloseButton", true, false) as Button
	if panel == null or grid == null or details == null or gas == null or close == null:
		_failures.append("picker layout lacks a grid, details or exit")
		ui.try_close_special_skill_picker()
		return
	var move := InputEventMouseMotion.new()
	move.position = gas.get_global_transform_with_canvas() * (gas.size * 0.5)
	move.global_position = move.position
	get_viewport().push_input(move, true)
	await _capture("special_skill_picker.png")
	var detail_name := details.get_node("SkillName") as Label
	if detail_name.text != "汽油瓶":
		_failures.append("live hover did not reach the sidebar")
	if not get_viewport().get_visible_rect().encloses(panel.get_global_rect()) or not panel.get_global_rect().encloses(close.get_global_rect()) or details.get_global_rect().position.x <= grid.get_global_rect().end.x:
		_failures.append("picker extends beyond the window or overlays its own details")
	ui.try_close_special_skill_picker()
	await get_tree().process_frame

	# Show a real locked presentation without changing the three production unlocks.
	var fire_definition := SpecialItemCatalog._definitions[SpecialItemCatalog.MOLOTOV] as Dictionary
	var old_unlock := str(fire_definition.unlock)
	fire_definition["unlock"] = "talent"
	slot.pressed.emit()
	await get_tree().process_frame
	picker = ui.get_node_or_null("SpecialSkillPicker") as Control
	var locked := picker.find_child(SpecialItemCatalog.MOLOTOV, true, false) as Button if picker != null else null
	if locked == null:
		_failures.append("locked visual fixture is missing")
	else:
		locked.grab_focus()
		await _capture("special_skill_picker_locked.png")
		var state := picker.find_child("SkillState", true, false) as Label
		if state.text != "未解锁":
			_failures.append("locked tile focus does not update the sidebar")
	ui.try_close_special_skill_picker()
	fire_definition["unlock"] = old_unlock

func _run() -> void:
	_output = OS.get_environment("SHELLSTORM_VERIFICATION_OUTPUT")
	if _output.is_empty():
		push_error("SPECIAL_ITEMS_PREVIEW requires external SHELLSTORM_VERIFICATION_OUTPUT")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	print("SPECIAL_ITEMS_VISUAL_STAGE: combat HUD")
	await _capture_combat_hud()
	if "--combat-hud-only" in OS.get_cmdline_user_args():
		_finish("actual combat HUD; ready, bottom-up cooldown, recovered and spent")
		return
	print("SPECIAL_ITEMS_VISUAL_STAGE: 99F equipment and vendor")
	GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_SUCCESSFUL_RETURN_99F, GameEntryFlow.SPAWN_BASE_99F)
	var tower_scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var dungeon := tower_scene.instantiate() as TowerDescent3D
	dungeon.test_mode = true
	add_child(dungeon)
	for _frame in 24:
		await get_tree().physics_frame
	var inventory := dungeon.get_inventory_module()
	var controller := dungeon.player.get_special_item_controller()
	dungeon._inventory_ui.set_inventory_panel_open(true)
	for _frame in 6:
		await get_tree().process_frame
	await _capture("special_skill_equipment.png")
	var slot := dungeon._inventory_ui.special_equipment_slot
	if not is_instance_valid(slot) or not controller.can_equip():
		_failures.append("99F special skill slot not available")
	else:
		await _capture_picker_states(dungeon._inventory_ui, slot.get_node("SpecialItemButton") as Button)
		controller.equip(SpecialItemCatalog.GASOLINE)
	dungeon._inventory_ui.set_inventory_panel_open(false)
	BaseManager.data.extraction_points = 1000
	var vendor := preload("res://scenes/BaseVendingMenu.tscn").instantiate() as BaseVendingMenu
	vendor.set_inventory_module(inventory)
	add_child(vendor)
	for _frame in 8:
		await get_tree().process_frame
	(vendor._buy_list.get_parent() as ScrollContainer).scroll_vertical = 10000
	await get_tree().process_frame
	await _capture("special_items_vending.png")
	if vendor._buy_list.get_child_count() != 7:
		_failures.append("vending must preserve all seven ordinary products")
	vendor.queue_free()
	dungeon.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	# The showroom keeps the same imported meshes/effects, viewed at legible art scale.
	var studio := Node3D.new()
	add_child(studio)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("111b25")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("a7c8d8")
	environment.environment.ambient_light_energy = 0.65
	studio.add_child(environment)
	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-50, -25, 0)
	sunlight.light_energy = 1.8
	studio.add_child(sunlight)
	var camera := Camera3D.new()
	studio.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 14.0
	camera.position = Vector3(9, 10, 15)
	camera.look_at(Vector3(0, 0.4, 0))
	camera.current = true
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 20)
	ground.mesh = plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color("26333d")
	ground_material.roughness = 0.8
	ground.material_override = ground_material
	studio.add_child(ground)
	for index in 3:
		var definition := SpecialItemCatalog.definitions()[index]
		var model := ItemModelFactory3D.create_model(definition)
		studio.add_child(model)
		model.position = Vector3(index * 4.5 - 4.5, 0.6, -1.6)
		model.scale = Vector3.ONE * 5.0
		var caption := Label3D.new()
		caption.text = str(definition.name)
		caption.font_size = 64
		caption.pixel_size = 0.008
		caption.position = Vector3(index * 4.5 - 4.5, 0.05, 1.0)
		caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		caption.no_depth_test = true
		studio.add_child(caption)
	var oil := VfxPool3D.create_unpooled(VfxPool3D.FX01_SPECIAL_OIL)
	studio.add_child(oil)
	oil.activate(Vector3(4.2, 0.02, 3.0), Color.WHITE, 1.3, {"duration": 20.0})
	var fire_world := SpecialItemWorld3D.new()
	studio.add_child(fire_world)
	fire_world.add_fire(Vector3(0, 0.02, 3.0), LampFirePatch3D.DEFAULT_RADIUS, 5.0, 6, null)
	fire_world.add_fire(Vector3(4.2, 0.04, 3.0), 0.58, 5.0, 8, null)
	var blast := VfxPool3D.create_unpooled(VfxPool3D.FX01_SPECIAL_BLAST)
	studio.add_child(blast)
	blast.activate(Vector3(-4.4, 0.02, 3.0), Color.WHITE, 1.5, {"duration": 20.0})
	blast._on_tick(5.0, 20.0)
	blast.set_process(false)
	for _frame in 20:
		await get_tree().process_frame
	await _capture("special_items_assets.png")
	studio.queue_free()
	await get_tree().process_frame
	_finish("actual HUD, equipment, vending and imported asset frames")

func _finish(verified_scope: String) -> void:
	if _failures.is_empty():
		print("SPECIAL_ITEMS_VISUAL_OK: " + verified_scope)
	else:
		for failure in _failures:
			push_error(failure)
	get_tree().quit(0 if _failures.is_empty() else 1)
