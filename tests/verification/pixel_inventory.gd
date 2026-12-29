extends Node
## Exercise the real item registry and UI both before and after _ready.
## Run tests/verification/pixel_inventory.tscn with isolated APPDATA.
const PIXELS := preload("res://src/pixel/pixel_items.gd")
const AVATAR := preload("res://scenes/pixel/avatar.tscn")
const BUILD := preload("res://src/ui/weapon_build/WeaponBuildPreview3D.gd")
var errors := PackedStringArray()

func check(ok: bool, id: String) -> void:
	if not ok:
		errors.append(id)

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var items := ItemRegistry.get_instance().get_all_items()
	var unknown := PIXELS.icon({"id":"unregistered"})
	var shown := 0
	var guns := 0
	var bags := 0
	var modules := 0
	var previews := 0
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	grid.position = Vector2(20,16)
	add_child(grid)
	for item in items:
		var key := str(item.id)
		var tex := PIXELS.icon(item)
		check(tex != null and tex != unknown and tex is AtlasTexture and tex.atlas != null,key+" missing")
		var slot := ItemModelIcon3D.new()
		slot.custom_minimum_size = Vector2(128,102)
		slot.configure(item)
		grid.add_child(slot)
		check(slot.get_snapshot()["uses_pixel_icon"],key+" icon")
		check(slot.find_children("*","SubViewport",true,false).is_empty(),key+" rendered viewport")
		slot.clear_model()
		check(not slot.visible,key+" clear")
		slot.configure(item)
		check(slot.visible and slot._preview_rect.texture != null,key+" reuse")
		var root := ItemModelFactory3D.create_model(item,Color.WHITE,ItemModelFactory3D.MODEL_ROLE_GROUND)
		var sprite := root.get_child(0) as Sprite3D
		check(sprite != null and sprite.shaded and sprite.texture != unknown,key+" loot")
		check(root.find_children("*","MeshInstance3D",true,false).is_empty(),key+" model")
		root.free()
		if key.begins_with("equipment_backpack_"):
			check(PIXELS.backpack(int(item.extra_slots)) == tex,key+" size")
			bags += 1
		if key.begins_with("weapon_") or key.begins_with("mod_bullet_"):
			var gun := key.begins_with("weapon_")
			if gun:
				guns += 1
				var preview := BUILD.new()
				add_child(preview)
				preview.present_item(item)
				preview.rotate_preview(32.0)
				check(preview.get_snapshot()["uses_pixel_icon"],key+" build")
				preview.free()
			else:
				modules += 1
			for rack in [TrainingRack3D.new(), TrainingArmoryBay3D.new()]:
				rack.configure({"item_id":item.get("assembly_id",key)}, "gunbody" if gun else "bullet")
				add_child(rack)
				var rack_art := rack.get_node("PixelItem") as Sprite3D
				check(rack_art.texture != unknown,key+" training rack")
				rack.free()
				previews += 1
		shown += 1
	var board := GridInventoryBoard.new()
	add_child(board)
	board.configure(40,8)
	var rifle := ItemRegistry.get_instance().get_item("weapon_rifle")
	board.render_items([{"item":rifle,"slot":0,"grid_rotation":1,"count":1}])
	var rifle_slot := board.get_node("GridItem_0/ItemModelIcon3D") as ItemModelIcon3D
	check(rifle_slot != null and is_equal_approx(rifle_slot.rotation, PI * 0.5),"rotated inventory slot")
	board.free()
	var portrait := ItemModelIcon3D.new()
	portrait.custom_minimum_size = Vector2(128,102)
	portrait.configure_custom_model(func() -> Node3D: return AVATAR.instantiate(), "avatar_full")
	grid.add_child(portrait)
	await get_tree().process_frame
	await get_tree().process_frame
	check(portrait.visible and portrait._model.get_node_or_null("PixelBody") != null,"portrait")
	check(shown > 30 and guns == 12 and modules == 8 and bags == 3,"coverage")
	if not OS.get_environment("PIXEL_INVENTORY_CAPTURE").is_empty():
		await RenderingServer.frame_post_draw
		var snap := get_viewport().get_texture().get_image()
		check(snap.save_png(OS.get_environment("PIXEL_INVENTORY_CAPTURE"))==OK,"screenshot")
	print("PIXEL_INVENTORY items=",shown," weapons=",guns," modules=",modules," bags=",bags," rack_displays=",previews," errors=",errors)
	get_tree().quit(0 if errors.is_empty() else 1)
