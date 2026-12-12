extends Node
## 可装备背包专项：内容、UI、动态容量、背部Mesh与缩容溢出地面事务。

const DUNGEON_SCENE: PackedScene = preload("res://scenes/Dungeon3D.tscn")
const BACKPACK_CONTRACT = preload("res://tests/verification/backpack_asset_contract.gd")


func _ready() -> void:
	var failures: Array[String] = []
	var registry := ItemRegistry.get_instance()
	for slots in [2, 4, 8]:
		var item := registry.get_item("equipment_backpack_%d" % slots)
		_check(
			str(item.get("type", "")) == "equipment"
			and str(item.get("subtype", "")) == "backpack"
			and int(item.get("extra_slots", 0)) == slots
			and int(item.get("stack_max", 0)) == 1,
			"%d格背包物品定义不完整" % slots, failures
		)
		var model := ItemModelFactory3D.create_model(item)
		BACKPACK_CONTRACT.verify(model, slots, failures)
		model.free()
	_check(
		_has_loot_item(registry.get_loot_table("scavenge_floor_1"), "equipment_backpack_2")
		and _has_loot_item(registry.get_loot_table("elite_floor_1"), "equipment_backpack_4")
		and _has_loot_item(registry.get_loot_table("boss_floor_1"), "equipment_backpack_8"),
		"3种背包没有分别进入搜索/精英/Boss掉落池", failures
	)

	var dungeon := DUNGEON_SCENE.instantiate() as Dungeon3D
	dungeon.test_mode = true
	add_child(dungeon)
	for _frame in 5:
		await get_tree().process_frame
	var inventory := dungeon.get_inventory_module()
	var ui := dungeon.get("_inventory_ui") as InventoryUI
	ui.set_inventory_panel_open(true)
	await get_tree().process_frame
	_check(ui.equipment_backpack_slot != null, "角色装备栏没有独立背包槽", failures)
	_check(str(ui.equipment_backpack_slot.get_meta("slot_kind", "")) == "backpack", "背包槽类型错误", failures)

	# 左键装备8格包：物品离开普通格，容量扩为48，背部挂点实例化正式背包。
	var expedition := registry.get_item("equipment_backpack_8")
	_check(inventory.add_item(expedition, 1) == 1, "无法放入8格背包", failures)
	var expedition_slot := _find_item_slot(inventory, "equipment_backpack_8")
	ui.call("_on_slot_clicked", expedition_slot, true)
	await get_tree().process_frame
	var equipped := dungeon.get_equipped_backpack_item()
	var presentation := dungeon.get_backpack_equipment_snapshot()
	_check(str(equipped.get("id", "")) == "equipment_backpack_8", "左键没有装备8格背包", failures)
	_check(inventory.get_capacity() == 48 and ui._slots.size() == 48, "8格背包没有把40格扩为48格", failures)
	_check(
		str(presentation.get("socket_name", "")) == "BackpackSocket"
		and bool(presentation.get("model_visible", false))
		and str(presentation.get("model_kind", "")) == "backpack"
		and str((dungeon.player.get("_backpack_model") as Node3D).get_meta("asset_id", "")) == "ITM-EQUIPMENT-BACKPACK-LARGE-3D",
		"背部挂点或8格背包Mesh表现没有同步", failures
	)
	var backpack_model := dungeon.player.get("_backpack_model") as Node3D
	BACKPACK_CONTRACT.verify(backpack_model, 8, failures)
	_check(
		backpack_model != null
		and backpack_model.find_children("*", "CollisionShape3D", true, false).is_empty(),
		"背部占位Mesh不应增加玩法碰撞", failures
	)
	var extraction_preview := dungeon.call("_collect_extracted_items", true) as Array[Dictionary]
	_check(
		_has_item(extraction_preview, "equipment_backpack_8"),
		"成功撤离结算没有包含已装备背包本体", failures
	)
	for slot_index in range(40, 48):
		_check(bool(ui._slots[slot_index].get_meta("backpack_bonus_slot", false)), "扩展格%d没有特殊框标记" % slot_index, failures)
	var base_style := ui._slots[0].get_theme_stylebox("normal") as StyleBoxFlat
	var bonus_style := ui._slots[40].get_theme_stylebox("normal") as StyleBoxFlat
	_check(base_style != null and bonus_style != null and base_style.border_color != bonus_style.border_color, "扩展格没有使用不同颜色边框", failures)

	# 先把小包放在起点，留够换回大包的连续区域，再填满其余格。
	var light_pack := registry.get_item("equipment_backpack_2")
	_check(inventory.add_item(light_pack, 1) == 1, "无法放入2格背包", failures)
	var light_slot := _find_item_slot(inventory, "equipment_backpack_2")
	var fillers := inventory.get_capacity() - inventory.get_used_area()
	for index in fillers:
		var filler := {"id": "test_backpack_filler_%02d" % index, "name": "测试物资", "type": "material", "stack_max": 1}
		_check(inventory.add_item(filler, 1) == 1, "无法填充测试物资%d" % index, failures)
	var ground_before := get_tree().get_nodes_in_group("ground_loot_3d").size()
	ui.call("_on_slot_drop_received", light_slot, 0, "inventory", "backpack")
	await get_tree().process_frame
	var landed := get_tree().get_nodes_in_group("ground_loot_3d").size() - ground_before
	_check(str(dungeon.get_equipped_backpack_item().get("id", "")) == "equipment_backpack_2", "拖拽没有换装2格背包", failures)
	_check(inventory.get_capacity() == 42 and inventory.has_item("equipment_backpack_8"), "换包后旧包或容量错误", failures)
	_check(landed == 18 and inventory.get_used_area() == 42 and inventory.get_used_slots() + landed == fillers + 1, "换包溢出数量不守恒", failures)
	# 已占用目标必须拒绝并保持所有权。腾出 2×2 后再卸包，42→40 多出的两件落地。
	var before_reject := inventory.get_slots_snapshot()
	ui.call("_on_slot_drop_received", 0, 0, "backpack", "inventory")
	_check(inventory.get_slots_snapshot() == before_reject and inventory.get_capacity() == 42 and not dungeon.get_equipped_backpack_item().is_empty(), "重叠目标未回滚", failures)
	inventory.clear_all()
	for index in 42:
		if index not in [0, 1, 8, 9]:
			_check(inventory.put_item_in_empty_slot(index, {"id": "unload_%d" % index, "type": "material", "stack_max": 1}), "卸包前置占格失败", failures)
	var ground_before_unequip := get_tree().get_nodes_in_group("ground_loot_3d").size()
	ui.call("_on_slot_drop_received", 0, 0, "backpack", "inventory")
	_check(get_tree().get_nodes_in_group("ground_loot_3d").size() == ground_before_unequip + 2 and inventory.get_used_area() == 40 and inventory.get_used_slots() == 37, "卸包溢出数量不守恒", failures)
	await get_tree().process_frame
	_check(dungeon.get_equipped_backpack_item().is_empty() and inventory.get_capacity() == 40, "卸包后没有恢复40格", failures)
	_check(str((inventory.get_slot(0).get("item", {}) as Dictionary).get("id", "")) == "equipment_backpack_2", "卸下的背包没有进入指定基础格", failures)
	_check(not bool(dungeon.get_backpack_equipment_snapshot().get("model_visible", true)), "卸下后背部背包Mesh仍然存在", failures)
	ui.call("_on_slot_drop_received", 0, 0, "inventory", "backpack")
	var ground_before_backpack_drop := get_tree().get_nodes_in_group("ground_loot_3d").size()
	ui.call("_on_slot_drop_received", 0, -1, "backpack", "drop")
	var ground_after_backpack_drop := get_tree().get_nodes_in_group("ground_loot_3d").size()
	_check(
		dungeon.get_equipped_backpack_item().is_empty()
		and ground_after_backpack_drop == ground_before_backpack_drop + 1,
		"装备背包拖到红区后没有卸装并生成当前房间掉落", failures
	)

	dungeon.queue_free()
	await get_tree().process_frame
	var fit_player := preload("res://scenes/Player3D.tscn").instantiate() as Player3D
	fit_player.start_with_weapon = false
	add_child(fit_player)
	fit_player.process_mode = Node.PROCESS_MODE_DISABLED
	var capsule := fit_player.get_node("VirtualCollisionCapsule") as CollisionShape3D
	var shape := capsule.shape as CapsuleShape3D
	var collision_before := Vector3(shape.radius, shape.height, capsule.position.y)
	var fit_results: Array = []
	for slots in [2, 4, 8]:
		var item := registry.get_item("equipment_backpack_%d" % slots)
		fit_player.equip_backpack_item(item)
		var result := BACKPACK_CONTRACT.measure_worn(fit_player, slots, failures)
		fit_results.append(result)
		print("BACKPACK_HEAD_FIT slots=%d gap=%.6f samples=%d" % [slots, result.minimum_socket_gap_m, result.samples])
		_check(fit_player.get_equipped_backpack_item() == item, "背负修复不应改物品快照", failures)
		var world_model := ItemModelFactory3D.create_model(item)
		_check(world_model.transform.is_equal_approx(Transform3D.IDENTITY), "背负偏移泄漏到世界/UI模型", failures)
		BACKPACK_CONTRACT.verify(world_model, slots, failures)
		world_model.free()
	_check(Vector3(shape.radius, shape.height, capsule.position.y) == collision_before, "背负修复改变角色碰撞", failures)
	DirAccess.make_dir_recursive_absolute("res://outputs/backpack_head_fit_20261008")
	var fit_file := FileAccess.open("res://outputs/backpack_head_fit_20261008/fit_test.json", FileAccess.WRITE)
	fit_file.store_string(JSON.stringify({"results": fit_results, "failures": failures}, "\t"))
	fit_file.close()
	fit_player.queue_free()
	await get_tree().process_frame
	_finish(failures)


func _has_loot_item(items: Array[Dictionary], item_id: String) -> bool:
	for item in items:
		if str(item.get("id", "")) == item_id:
			return true
	return false


func _has_item(items: Array[Dictionary], item_id: String) -> bool:
	for item in items:
		if str(item.get("id", "")) == item_id:
			return true
	return false


func _find_item_slot(inventory: InventoryModule, item_id: String) -> int:
	for entry in inventory.get_occupied_slots():
		if str((entry.get("item", {}) as Dictionary).get("id", "")) == item_id:
			return int(entry.get("slot", -1))
	return -1


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)


func _finish(failures: Array[String]) -> void:
	if failures.is_empty():
		print("BACKPACK_EQUIPMENT_FLOW_OK: 2/4/8 loot, click/drag equip/unequip/drop, colored bonus slots, back socket mesh, shrink overflow and item conservation pass")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)
