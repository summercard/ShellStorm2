extends Node

const MANAGER_SCRIPT := preload("res://src/base/BaseManager.gd")
const TEST_PATH := "user://runtime_autosave_probe.json"


class RuntimeProvider extends Node:
	var inventory := InventoryModule.new(12)
	var snapshot_serial := 0

	func build_runtime_save_snapshot() -> Dictionary:
		return {
			"valid": true,
			"schema": "runtime_player_state_v1",
			"checkpoint_id": "runtime_player_state_v1",
			"layout_id": "runtime_player_state_v1",
			"snapshot_serial": snapshot_serial,
			"inventory_capacity": inventory.get_capacity(),
			"inventory_slots": inventory.get_slots_snapshot(),
		}


func _ready() -> void:
	_cleanup()
	var failures: Array[String] = []
	var manager := MANAGER_SCRIPT.new()
	manager.save_path = TEST_PATH
	add_child(manager)
	manager.data = BaseData.new()
	var provider := RuntimeProvider.new()
	add_child(provider)
	manager.register_runtime_checkpoint_provider(provider)

	provider.inventory.add_item(ItemRegistry.get_instance().get_item("item_health_potion"), 1)
	provider.snapshot_serial = 1
	manager.queue_runtime_checkpoint("first_change", 0.06)
	provider.inventory.add_item(ItemRegistry.get_instance().get_item("item_health_potion"), 1)
	provider.snapshot_serial = 2
	manager.queue_runtime_checkpoint("second_change", 0.06)
	await get_tree().create_timer(0.12).timeout
	var deadline := Time.get_ticks_msec() + 2000
	while manager.data.save_revision == 0 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if manager.data.save_revision != 1 or manager.data.last_save_reason != "active_run_checkpoint:second_change":
		failures.append("合并窗口内两次变化没有合并成一次磁盘提交")
	var stored := manager.get_active_run_checkpoint()
	if int(stored.get("snapshot_serial", 0)) != 2:
		failures.append("合并写入没有保存窗口内最后一份状态")

	provider.inventory.add_item(ItemRegistry.get_instance().get_item("item_battery_s"), 1)
	provider.snapshot_serial = 3
	if not manager.flush_runtime_checkpoint("room_transition"):
		failures.append("房门关键节点没有同步提交")
	if manager.data.save_revision != 2:
		failures.append("关键节点同步提交的 revision 不正确")

	var restored := MANAGER_SCRIPT.new()
	restored.save_path = TEST_PATH
	restored.load_base()
	var reloaded := restored.get_active_run_checkpoint()
	if int(reloaded.get("snapshot_serial", 0)) != 3:
		failures.append("模拟重启后没有恢复最后一次关键节点快照")
	var slots := reloaded.get("inventory_slots", []) as Array
	var occupied := 0
	for entry in slots:
		if entry is Dictionary and not (entry as Dictionary).is_empty():
			occupied += 1
	if occupied != 2:
		failures.append("重启快照没有保留背包的精确格位/堆叠")

	# Submit three transitions without yielding. One write is in flight and the
	# remaining two coalesce. A critical transaction must follow the last room.
	for serial in [4, 5, 6]:
		provider.snapshot_serial = serial
		manager.queue_room_transition_checkpoint()
	if int(manager.get_active_run_checkpoint().get("snapshot_serial", 0)) != 6:
		failures.append("连续跨房后内存镜像不是最新状态")
	manager.data.total_kills += 1
	if not manager.save_base("critical_after_rooms") or manager.data.save_revision != 5:
		failures.append("关键事务未在后台过房写入之后有序提交")
	restored.load_base()
	if restored.data.total_kills != manager.data.total_kills or int(restored.get_active_run_checkpoint().get("snapshot_serial", 0)) != 6:
		failures.append("磁盘回读丢失最近房间或后续关键事务")

	manager.force_save_failure_for_test = true
	provider.snapshot_serial = 7
	manager.queue_room_transition_checkpoint()
	# The first failed write has an even newer snapshot coalesced behind it.
	# The retry must preserve serial 8 instead of replaying stale serial 7.
	provider.snapshot_serial = 8
	manager.queue_room_transition_checkpoint()
	manager._finish_room_writes(true)
	restored.load_base()
	var pending_after_failure := manager._pending_room_payload.get("active_run_snapshot", {}) as Dictionary
	if (
		int(restored.get_active_run_checkpoint().get("snapshot_serial", 0)) != 6
		or int(pending_after_failure.get("snapshot_serial", 0)) != 8
		or not manager._runtime_checkpoint_dirty
	):
		failures.append("后台写失败覆盖或丢失了更新中的最新检查点")
	manager.force_save_failure_for_test = false
	if not manager.flush_runtime_checkpoint("retry_after_io_failure"):
		failures.append("注入写失败后的强制检查点重试失败")

	var insurance := InsuranceModule.new(2)
	insurance.insure_item_direct(ItemRegistry.get_instance().get_item("weapon_pistol"))
	var insurance_copy := InsuranceModule.new(2)
	insurance_copy.restore_slots_snapshot(insurance.get_slots_snapshot())
	if insurance_copy.get_used_slots() != 1:
		failures.append("保险格完整快照不能恢复")

	manager.unregister_runtime_checkpoint_provider(provider, false)
	# A clock tick must work in the base with no room provider. Freeze the value at
	# submission even when the live profile changes again before the writer joins.
	manager.data.world_time_elapsed_game_seconds = 1234.0
	manager.queue_world_time_save()
	manager.data.world_time_elapsed_game_seconds = 2345.0
	manager._finish_room_writes(true)
	restored.load_base()
	if restored.data.world_time_elapsed_game_seconds != 1234.0 or restored.data.last_save_reason != "world_time_interval":
		failures.append("时钟异步提交没有冻结提交时的档案")

	manager.register_runtime_checkpoint_provider(provider)
	var preceding_revision: int = manager.data.save_revision
	manager.queue_world_time_save()
	provider.snapshot_serial = 8
	manager.queue_room_transition_checkpoint()
	manager.data.world_time_elapsed_game_seconds = 3456.0
	manager.queue_world_time_save()
	manager._finish_room_writes(true)
	restored.load_base()
	if restored.data.save_revision != preceding_revision + 2 or restored.data.last_save_reason != "active_run_checkpoint:room_transition" or restored.data.world_time_elapsed_game_seconds != 3456.0 or restored.get_active_run_checkpoint().snapshot_serial != 8:
		failures.append("时钟/房间交错提交丢失房态、时间或合并顺序")

	restored.data.total_kills += 9
	if not restored.save_base("external_writer"):
		failures.append("并发测试未建立较新的磁盘版本")
	manager.queue_world_time_save()
	manager.queue_world_time_save()
	if manager._finish_room_writes(true) or manager.data.total_kills != restored.data.total_kills or manager.data.save_revision != restored.data.save_revision:
		failures.append("旧时钟写者没有丢弃排队副本并恢复磁盘版本")
	manager.unregister_runtime_checkpoint_provider(provider, false)
	manager.force_save_failure_for_test = true
	manager.queue_world_time_save()
	manager._finish_room_writes(true)
	restored.load_base()
	if restored.data.last_save_reason != "external_writer":
		failures.append("时钟写失败覆盖了磁盘")
	manager.force_save_failure_for_test = false
	await get_tree().create_timer(0.30).timeout
	var retry_deadline := Time.get_ticks_msec() + 2000
	while (not manager._pending_room_payload.is_empty() or manager._room_writer != null) and Time.get_ticks_msec() < retry_deadline:
		await get_tree().process_frame
	restored.load_base()
	if restored.data.last_save_reason != "world_time_interval":
		failures.append("异步周期写失败后没有在下一次重试窗口自动提交")
	manager.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	provider.queue_free()
	restored.free()
	_cleanup()
	await get_tree().process_frame
	if failures.is_empty():
		print("RUNTIME_AUTOSAVE_OK: coalesced changes, forced room checkpoint, restart and insurance restore pass")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


func _cleanup() -> void:
	for path in [TEST_PATH, TEST_PATH + ".tmp", TEST_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
