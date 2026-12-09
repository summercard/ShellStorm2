extends Node
## 拍「贩卖机」紧凑商品卡（真实渲染器）。业主验收用。
##
## 用法：SS2_SHOT_DIR=<绝对目录> godot --path . res://tools/_vending_compact_shot.tscn
## 缺省输出到 <工程>/outputs/verification/vending_compact.png

const MENU := "res://scenes/BaseVendingMenu.tscn"
const CURRENCY := 60


func _ready() -> void:
	var out := OS.get_environment("SS2_SHOT_DIR")
	if out.is_empty():
		out = ProjectSettings.globalize_path("res://outputs/verification")
	DirAccess.make_dir_recursive_absolute(out)
	# 只在内存里给一笔读数让「买得起 / 买不起」两种价格态同框；不落盘。
	BaseManager.data.extraction_points = CURRENCY
	var inventory := InventoryModule.new(24)
	var menu := (load(MENU) as PackedScene).instantiate() as BaseVendingMenu
	menu.set_inventory_module(inventory)
	add_child(menu)
	for _i in range(4):
		await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	for _i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		print("SHOT fail=empty")
		get_tree().quit(1)
		return
	var path := "%s/vending_compact.png" % out
	var card := menu._buy_list.get_child(0) as Control
	print("SHOT ok=%s %dx%d cards=%d columns=%d card=%s" % [
		path, image.get_width(), image.get_height(),
		menu._buy_list.get_child_count(), menu._buy_list.columns, str(card.size),
	])
	image.save_png(path)
	get_tree().quit(0)
