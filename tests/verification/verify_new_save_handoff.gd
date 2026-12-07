extends Node
## 99F P3 剧情枪：生成 → 下线 → 磁盘恢复 → 拾取 → 再读档。
## 入口用例 verify_opening_movie_entry_flow 验证正式 P1 才激活存档。这里只构造 P1
## 刚结束、尚未拾枪的档案样本，独立验证 P3 刷物指令和正式拾取事务，不推进对白。
## Windows 直跑须在启动 Godot 前设置独立的 APPDATA / LOCALAPPDATA（见下方护栏）。

const TOWER_SCENE := preload("res://scenes/TowerDescent3D.tscn")
const P1_ID := "nar_main_000_mask_wake"
const P3_ID := "nar_main_002_green_talk"
const ROOM_ID := "facility"
const ITEM_ID := "weapon_pistol"
const SPAWN_KEY := "nar_main_002_green_talk:starter_weapon"
const REPLACEMENT_ID := "weapon_rifle"
const REPLACEMENT_KEY := "verify_new_save_handoff:full_backpack_replacement"
const SEED := 990098

var _failures: Array[String] = []


func _ready() -> void:
	if not _has_isolated_profile():
		push_error("须在启动 Godot 前隔离用户目录，再运行存档交接验证。")
		get_tree().quit(2)
		return
	if FileAccess.file_exists(BaseManager.save_path) or BaseManager.is_tutorial_completed() \
			or not BaseManager.get_active_run_checkpoint().is_empty() or BaseManager.has_narrative_completed(P1_ID):
		push_error("存档交接验证需要全新隔离档，不复位既有探针档。")
		get_tree().quit(2)
		return
	await _verify_handoff()
	_report()


func _has_isolated_profile() -> bool:
	var user := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	var suite_dir := OS.get_environment("SHELLSTORM_VERIFICATION_USER_DIR_NAME").to_lower()
	if OS.get_name() != "Windows":
		return suite_dir.begins_with("shellstorm2verification_") and user.get_file() == suite_dir
	var app := OS.get_environment("APPDATA").replace("\\", "/").simplify_path().to_lower()
	var local := OS.get_environment("LOCALAPPDATA").replace("\\", "/").simplify_path().to_lower()
	var root := app.get_base_dir()
	return app.is_absolute_path() and app.get_file() == "appdata" and local == root.path_join("localappdata") \
		and (root.get_file().begins_with("shellstorm-verification.") or "/shellstorm2-work/probes/" in root + "/") \
		and user.begins_with(app + "/")


func _verify_handoff() -> void:
	var cue := _load_p3_spawn_cue()
	if cue.is_empty():
		return
	if not BaseManager.commit_narrative_completion(P1_ID, "flow.end") or not BaseManager.mark_tutorial_completed():
		_failures.append("无法写入 P1 已完成的样本档")
		return
	var first := await _create_tower()
	if first == null:
		return
	# 样本不走 P1 的清武装步骤，显式清掉场景预设武装后才构造 P3 前检查点。
	first.player.clear_all_equipped_weapons()
	_check(first.player.get_equipped_weapon_item_for_slot(0).is_empty(), "P3 前的样本主武器槽为空")
	_check(first.get_current_room_id() == ROOM_ID and not first.is_new_game_opening_run(),
		"P1 后样本应落 99F 基地且不重走开场")
	_check(_ground_count(first) == 0, "P3 刷物前 99F 无开场枪")
	var origin := _authored_origin(first, cue)
	_check(_dispatch_spawn(first, cue), "P3 正式刷物指令可通过奖励服务生成地面枪")
	_check(_ground_count(first) == 1, "P3 开场枪只有一件")
	_check(_dispatch_spawn(first, cue) and _ground_count(first) == 1, "相同剧情刷物键重复调用不复制")
	var drop := _ground_pickup(first, ITEM_ID)
	var instance_id := str(drop.item_data.get("weapon_instance_id", "")) if drop != null else ""
	_check(not instance_id.is_empty(), "地面枪有稳定武器实例 ID")
	if drop != null:
		_check(bool(drop.item_data.get("narrative_auto_equip", false)), "P3 地面实体保留自动装备标记")
		_check(Vector2(drop.global_position.x, drop.global_position.z).distance_to(Vector2(origin.x, origin.z)) < 0.15,
			"P3 枪落在剧本的房间局部偏移处，允许地面支撑修正高度")
	# 源快照刻意不使用归航点，重登仍必须由基地归航点裁决。
	first.player.global_position = origin + Vector3(0.0, 0.05, 2.0)
	_check(BaseManager.flush_runtime_checkpoint("new_save_base_logout"), "99F 未拾枪时下线快照写盘成功")
	await _dispose(first)
	_reload_from_disk()
	var saved := BaseManager.get_active_run_checkpoint()
	_check(str(saved.get("scope", "")) == "base", "磁盘下线快照属于基地作用域")
	_check(_saved_ground_count(saved) == 1, "磁盘基地快照仍保存 99F 未拾取地面枪")
	var world := saved.get("world_state", {}) as Dictionary
	_check(bool((world.get("narrative_spawned_keys", {}) as Dictionary).get(SPAWN_KEY, false)),
		"磁盘快照保存 P3 剧情刷物键")

	var second := await _create_tower()
	if second == null:
		return
	_check_base_respawn(second)
	_check(bool((second.get("_narrative_spawned_keys") as Dictionary).get(SPAWN_KEY, false)), "刷物键跨磁盘重载恢复")
	_check(_ground_count(second) == 1, "99F 地面枪跨磁盘恢复为一件")
	_check(second.player.get_equipped_weapon_item_for_slot(0).is_empty() \
		and not second.get_inventory_module().has_item(ITEM_ID), "未拾取枪不能同时进入主枪槽或背包")
	_check(_dispatch_spawn(second, cue) and _ground_count(second) == 1, "剧本重播不复制已恢复的枪")
	var restored_drop := _ground_pickup(second, ITEM_ID)
	_check(restored_drop != null and str(restored_drop.item_data.get("weapon_instance_id", "")) == instance_id,
		"地面枪实例 ID 跨磁盘重载不变")
	if restored_drop != null:
		_check(bool(restored_drop.item_data.get("narrative_auto_equip", false)), "地面枪跨重载保留自动装备标记")
		second.call("_on_ground_loot_requested", restored_drop, restored_drop.item_data.duplicate(true))
		var equipped := second.player.get_equipped_weapon_item_for_slot(0)
		_check(restored_drop.is_pickup_accepted() and str(equipped.get("id", "")) == ITEM_ID \
			and str(equipped.get("weapon_instance_id", "")) == instance_id, "拾取将同一把地面枪的实例装入主枪槽")
		_check(not equipped.has("narrative_auto_equip") and not second.get_inventory_module().has_item(ITEM_ID),
			"拾取标记不进入装备，同一把枪不重复进入背包")
		_check(_saved_ground_count(second.build_runtime_save_snapshot()) == 0,
			"拾取动画未结束时快照也不再记地面枪")
		_check(_dispatch_spawn(second, cue) and _ground_count(second) == 0, "已拾取后剧本重播不能再刷枪")
		_verify_full_backpack(second, _authored_origin(second, cue), instance_id)
		await get_tree().process_frame
	_check(BaseManager.flush_runtime_checkpoint("new_save_pickup_logout"), "拾取后基地快照写盘成功")
	await _dispose(second)
	_reload_from_disk()
	_check(_saved_ground_count(BaseManager.get_active_run_checkpoint()) == 0, "拾枪后的磁盘快照无重叠地面所有权")
	var third := await _create_tower()
	if third == null:
		return
	_check_base_respawn(third)
	var resumed_weapon := third.player.get_equipped_weapon_item_for_slot(0)
	_check(str(resumed_weapon.get("id", "")) == ITEM_ID and str(resumed_weapon.get("weapon_instance_id", "")) == instance_id,
		"再次重登后同一把枪仍在主武器槽")
	_check(not third.get_inventory_module().has_item(ITEM_ID), "再次重登后背包未复制主枪")
	_check(_dispatch_spawn(third, cue) and _ground_count(third) == 0 \
		and _saved_ground_count(third.build_runtime_save_snapshot()) == 0,
		"已拾取的枪跨磁盘后仍不能重刷或与主槽同时留在地面")
	_check(not bool(third.call("_snapshot_matches_runtime_map", {"runtime_map_id": "expedition_01"})),
		"塔楼不接收远征地图快照")
	await _dispose(third)


func _load_p3_spawn_cue() -> Dictionary:
	var script := NarrativeScript3D.load_from_id(P3_ID)
	var matches: Array[Dictionary] = []
	if script != null and script.is_valid():
		for cue in script.cues:
			if str(cue.get("do", "")) == "scene.spawn_item" and str(cue.get("item_id", "")) == ITEM_ID:
				matches.append(cue)
	if matches.size() != 1:
		_failures.append("正式 P3 应声明恰好一条豌豆手枪刷物指令")
		return {}
	var cue := matches[0]
	if str(cue.get("spawn_key", "")) != SPAWN_KEY or str(cue.get("point_room", "")) != ROOM_ID \
			or int(cue.get("count", 0)) != 1 or bool(cue.get("spread", true)) or not bool(cue.get("auto_equip", false)) \
			or str(cue.get("point_anchor", "")) != "prologue_weapon":
		_failures.append("正式 P3 未声明预期刷物键、99F 正式枪位、单件定点落地及自动装备")
		return {}
	return cue


func _dispatch_spawn(tower: TowerDescent3D, cue: Dictionary) -> bool:
	var adapter := NarrativeAdapter3D.new()
	adapter.bind(get_tree())
	adapter.bind_dungeon(tower)
	var result := adapter.call_instruction(str(cue["do"]), cue)
	return bool(result.get("ok", false)) and not bool(result.get("degraded", false))


func _authored_origin(tower: TowerDescent3D, cue: Dictionary) -> Vector3:
	var anchor: Variant = tower.get_main_story_controller().resolve_anchor(str(cue["point_anchor"]))
	_check(anchor is Vector3, "P3 枪位锚点在正式布局中可解析")
	return anchor as Vector3 if anchor is Vector3 else Vector3.INF


func _verify_full_backpack(tower: TowerDescent3D, origin: Vector3, primary_instance_id: String) -> void:
	var inventory := tower.get_inventory_module()
	var before := inventory.get_slots_snapshot()
	for index in inventory.get_free_slots():
		var id := "probe_full_slot_%02d" % index
		_check(inventory.add_item({"id": id, "name": id, "type": "item", "stack_max": 1}, 1) == 1,
			"满包测试填充第 %d 格" % index)
	_check(inventory.get_used_slots() == inventory.get_capacity(), "满包测试确实占满背包")
	var full := inventory.get_slots_snapshot()
	_check(tower.narrative_spawn_item(ROOM_ID, REPLACEMENT_ID, 1, origin, false, REPLACEMENT_KEY, true) == 1,
		"满包用例生成自动装备替换枪")
	var replacement := _ground_pickup(tower, REPLACEMENT_ID)
	_check(replacement != null and bool(replacement.item_data.get("narrative_auto_equip", false)),
		"满包用例有带正确拾取标记的替换枪")
	if replacement != null:
		tower.call("_on_ground_loot_requested", replacement, replacement.item_data.duplicate(true))
		_check(not replacement.is_pickup_accepted() and _saved_ground_count(tower.build_runtime_save_snapshot()) == 1,
			"满包替换拒绝时，替换枪仍在地面并可存盘")
		_check(str(tower.player.get_equipped_weapon_item_for_slot(0).get("weapon_instance_id", "")) == primary_instance_id,
			"满包替换失败时主武器仍为原枪")
		_check(inventory.get_slots_snapshot() == full, "满包替换失败不改变任一背包格位")
		replacement.queue_free()
	inventory.restore_slots_snapshot(before)


func _create_tower() -> TowerDescent3D:
	var tower := TOWER_SCENE.instantiate() as TowerDescent3D
	tower.test_mode = false
	tower.run_seed_override = SEED
	add_child(tower)
	for _frame in 60:
		await get_tree().process_frame
		if bool(tower.get("_runtime_persistence_active")) and tower.get_main_story_room(ROOM_ID) != null:
			return tower
	_failures.append("正式塔楼未生成 99F 房间或未注册运行时存档提供者")
	await _dispose(tower)
	return null


func _ground_pickup(tower: TowerDescent3D, item_id: String) -> GroundLootPickup3D:
	for pickup in _room_pickups(tower):
		if str(pickup.item_data.get("id", "")) == item_id:
			return pickup
	return null


func _ground_count(tower: TowerDescent3D) -> int:
	return _room_pickups(tower).size()


func _room_pickups(tower: TowerDescent3D) -> Array[GroundLootPickup3D]:
	var room := tower.get_main_story_room(ROOM_ID)
	var pickups: Array[GroundLootPickup3D] = []
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		var pickup := value as GroundLootPickup3D
		if room != null and pickup != null and room.is_ancestor_of(pickup) and not pickup.is_pickup_accepted():
			pickups.append(pickup)
	return pickups


func _saved_ground_count(snapshot: Dictionary) -> int:
	var world := snapshot.get("world_state", {}) as Dictionary
	var rooms := world.get("segment_runtime_state", {}) as Dictionary
	var state := rooms.get(ROOM_ID, {}) as Dictionary
	return (state.get("ground_items", []) as Array).size()


func _check_base_respawn(tower: TowerDescent3D) -> void:
	_check(tower.get_current_room_id() == ROOM_ID and not tower.is_new_game_opening_run(), "基地重登不走 P1，仍落 99F")
	_check(tower.player.global_position.distance_to(TowerDescent3D.FACILITY_LOGOUT_SPAWN) < 0.2,
		"基地重登使用归航点，不使用保存的旧坐标")


func _reload_from_disk() -> void:
	BaseManager.data = BaseData.new()
	BaseManager.load_base()


func _dispose(tower: TowerDescent3D) -> void:
	tower.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _report() -> void:
	if _failures.is_empty():
		print("NEW_SAVE_HANDOFF_OK: 99F P3 pistol, base logout, disk reload, pickup, replay and full-backpack ownership")
		get_tree().quit(0)
		return
	for failure in _failures:
		push_error(failure)
	get_tree().quit(1)
