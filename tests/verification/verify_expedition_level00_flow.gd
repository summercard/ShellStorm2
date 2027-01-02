extends Node

const FLOW_QA := preload("res://tests/verification/verify_expedition_level01_flow.gd")
const MAP := preload("res://scenes/ExpeditionLevel00_3D.tscn")
const GENERATOR := preload("res://src/map/FloorPlanGenerator.gd")
const FATE_POLICY := preload("res://src/weapons/FateOfferPolicy.gd")
const LEVEL := "expedition_00"
const BASE := "expedition_01"
const SEED := 77001199
const FIXED_LAYOUT_SEED := 77032875
const FIXED_LAYOUT_ID := "f00_11b43cd596040012"
const F97_FLOW_ARG := "--floor97-entry-flow"
const F97_ABORT_ARG := "--floor97-abort-after-victory"
const F97_LOADING_FAILURE_ARG := "--floor97-loading-failure"
const LOADING_PATH := "res://scenes/ExpeditionLoadingScreen.tscn"
const OFFICE_ROUTE_PATH := "Blocks/Stairs/OfficeNorthPassage"
const CARRY_ITEM := "item_health_potion"
const CARRY_COUNT := 2
const SCENE_WAIT_MS := 180000
const CRT_KINDS := ["crt_lasher", "crt_shooter", "crt_orb", "interferer_a", "interferer_b", "interferer_c"]
## 03 工位撤场前的局部变换；刷怪净空沿用全部 13 个实测包围盒，不能对空数组取 any。
const OFFICE_DESK_POSES := [
	Transform3D(Vector3(0.018673979, 0, 0.99982584), Vector3(0, 1, 0), Vector3(-0.99982584, 0, 0.018673979), Vector3(-2.6141357, 0, 14.884997)), # work_cluster_a3
	Transform3D(Vector3(0.0926139, 0, 0.9957021), Vector3(0, 1, 0), Vector3(-0.9957021, 0, 0.0926139), Vector3(-3.372278, 0, 9.035141)), # work_cluster_a2
	Transform3D(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(-5.349107, 0, 4.777866)), # work_cluster_a
	Transform3D(Vector3(-0.9999999, 0, 8.742276e-08), Vector3(0, 1, 0), Vector3(-8.742276e-08, 0, -0.9999999), Vector3(10.420488, 0, 10.85711)), # work_cluster_b2
	Transform3D(Vector3(-4.3711385e-08, 0, -0.99999994), Vector3(0, 1, 0), Vector3(0.99999994, 0, -4.3711385e-08), Vector3(6.500001, 0, 14.316082)), # work_cluster_b
	Transform3D(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(-11.408176, 0, 4.7430735)), # work_cluster_c
	Transform3D(Vector3(0.16346365, 0, -0.98654944), Vector3(0, 1, 0), Vector3(0.98654944, 0, 0.16346365), Vector3(2.3388982, -1.9073486e-06, -16.484581)), # work_cluster_d4
	Transform3D(Vector3(0.009615419, 0, 0.9999537), Vector3(0, 1, 0), Vector3(-0.9999537, 0, 0.009615419), Vector3(-8.390005, -1.04904175e-05, -15.768411)), # work_cluster_d7
	Transform3D(Vector3(0.013839215, 0, -0.99990416), Vector3(0, 1, 0), Vector3(0.99990416, 0, 0.013839215), Vector3(-4.748279, -5.2452087e-06, -13.237009)), # work_cluster_d6
	Transform3D(Vector3(-0.99188995, 0, 0.12709945), Vector3(0, 1, 0), Vector3(-0.12709945, 0, -0.99188995), Vector3(-11.419662, -1.9073486e-06, -8.342344)), # work_cluster_d5
	Transform3D(Vector3(0.88252115, 0, -0.47027278), Vector3(0, 1, 0), Vector3(0.47027278, 0, 0.88252115), Vector3(4.9187417, -9.536743e-07, -13.692556)), # work_cluster_d3
	Transform3D(Vector3(0.6405521, 0, 0.7679147), Vector3(0, 1, 0), Vector3(-0.7679147, 0, 0.6405521), Vector3(8.03011, 0, -10.395342)), # work_cluster_d2
	Transform3D(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(11.5504265, 0, -6.836232)), # work_cluster_d
]
const STATS := {
	"crt_lasher": Vector2i(129, 23), "crt_shooter": Vector2i(195, 39), "crt_orb": Vector2i(257, 46),
	"interferer_a": Vector2i(83, 10), "interferer_b": Vector2i(83, 10), "interferer_c": Vector2i(83, 10),
	"exploder": Vector2i(164, 39),
	# 2026-12-09：room_10 显式点名强化胖子。关卡表里不写这一行（写了就是两份真源），
	# 运行值由 MonsterVariants 从原怪派生：198×4 HP、35×2 伤害、体型×1.5。
	"fat_zombie03": Vector2i(198, 35), "fat_zombie03_strong": Vector2i(792, 70),
	"melee_chaser": Vector2i(99, 18), "ranged_caster": Vector2i(150, 30),
}
## 三个干扰者共用同一池；盒子把这一组声明为 `type_pool`。
const INTERFERER_POOL := ["interferer_a", "interferer_b", "interferer_c"]
var _retired := FLOW_QA.RetiredFurnishings.new()
var failures := 0
var checks := 0

func check(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		printerr("EXPEDITION00_FAIL ", message)

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var expected_user_dir := OS.get_environment("SS_EXP00_EXPECT_USER_DIR").replace("\\", "/").simplify_path()
	if not expected_user_dir.is_empty():
		var actual_user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path()
		var actual_save := ProjectSettings.globalize_path(BaseManager.save_path).replace("\\", "/").simplify_path()
		if actual_user_dir.nocasecmp_to(expected_user_dir) != 0 or not actual_save.to_lower().begins_with(actual_user_dir.to_lower() + "/"):
			printerr("EXPEDITION00_FAIL isolation mismatch: ", actual_user_dir, " / ", actual_save)
			get_tree().quit(2 if F97_FLOW_ARG in args else 1)
			return
		print("EXPEDITION00_ISOLATION ", actual_user_dir, " / ", actual_save)
	if F97_FLOW_ARG in args:
		if not _has_fresh_floor97_profile(expected_user_dir):
			printerr("F97_ENTRY_REFUSED: set isolated APPDATA/LOCALAPPDATA (or XDG_DATA_HOME) and SS_EXP00_EXPECT_USER_DIR before launching Godot; use a fresh shellstorm-f97-* data root")
			get_tree().quit(2)
			return
		await _verify_floor97_entry_flow(F97_ABORT_ARG in args)
		BaseManager.force_save_failure_for_test = false
		print("F97_ENTRY_FLOW_", "OK" if failures == 0 else "FAILED", " checks=", checks, " failed=", failures)
		get_tree().quit(0 if failures == 0 else 1)
		return
	if "--crt-resource-preload-only" in args:
		if expected_user_dir.is_empty():
			printerr("EXPEDITION00_FAIL resource probe requires isolated user data")
			get_tree().quit(2)
			return
		await _verify_crt_resource_preload()
		print("EXPEDITION00_CRT_PRELOAD checks=", checks, " failed=", failures)
		get_tree().quit(0 if failures == 0 else 1)
		return
	if "--bridge-roster-plan-only" in args:
		if expected_user_dir.is_empty():
			printerr("EXPEDITION00_FAIL bridge plan test requires isolated user data")
			get_tree().quit(2)
			return
		_verify_plan(FIXED_LAYOUT_SEED)
		print("EXPEDITION00_BRIDGE_PLAN_", "OK" if failures == 0 else "FAILED", " checks=", checks, " failed=", failures)
		get_tree().quit(0 if failures == 0 else 1)
		return
	check(GameDesignConfig.default_expedition_level_id() == BASE, "01 remains default")
	check(BaseManager.is_expedition_level_unlocked(LEVEL), "00 is independently unlocked")
	check(GameDesignConfig.select_expedition_level(LEVEL) and GameDesignConfig.consume_pending_expedition_level_id() == LEVEL, "00 routes from the expedition catalog")
	check(GameDesignConfig.expedition_level_scene(LEVEL) == MAP.resource_path, "catalog points to the exact 00 scene")
	check(not FATE_POLICY.policy(BASE).is_empty() and FATE_POLICY.policy(LEVEL) == FATE_POLICY.policy(BASE), "same fate rewards policy")
	for seed_value: int in [SEED, FIXED_LAYOUT_SEED, 2026, 514, 10001, 11]:
		_verify_plan(seed_value)
	print("EXPEDITION00_PLAN seed_samples=6 checks=", checks, " failed=", failures)
	var tower := MAP.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.force_main_story_for_test = true
	check(tower.run_seed_override == FIXED_LAYOUT_SEED, "official 00 scene pins the new run seed")
	add_child(tower)
	await get_tree().physics_frame
	check(tower.get_runtime_map_id() == LEVEL and tower.get_expedition_level_id() == LEVEL, "00 uses its own checkpoint and data IDs")
	check(not tower._snapshot_matches_runtime_map({"runtime_map_id": BASE}) and tower._snapshot_matches_runtime_map({"runtime_map_id": LEVEL}), "00 rejects 01 checkpoint")
	check(tower._main_story_run_profile() == "boss_test", "00 retains both Boss encounters without formal story progression")
	check(tower._room_by_id.size() == 13, "actual scene has 13 rooms")
	check(tower.run_seed == FIXED_LAYOUT_SEED, "real fresh run uses its scene seed without a test override")
	if tower._room_by_id.size() == 13:
		_verify_fixed_layout(tower)
	var event_source := tower._room_by_id.get("room_09") as DungeonRoom3D
	if event_source != null:
		check(not tower._event_requires_resolution_for_clear(event_source), "00 event interaction is optional")
		var base_event := GENERATOR.generate_from_level_plan(BASE, 0, SEED).get("rooms", []) as Array
		for row: Dictionary in base_event:
			if row.get("id") == "room_09":
				check(not bool((row.get("encounter", {}) as Dictionary).get("requires_event_resolution", true)), "01 room_09 event resolution must be optional")
	if tower._room_by_id.size() == 13:
		var base := load("res://scenes/ExpeditionLevel01_3D.tscn").instantiate() as TowerDescent3D
		check(not base.room_ceiling_light_only and base.require_entry_reachable_spawns and base.run_seed_override < 0, "01 uses reachable placement and its own daylight / seed policies")
		check((base.get_node("DirectionalLight3D") as DirectionalLight3D).sky_mode != DirectionalLight3D.SKY_MODE_SKY_ONLY, "01 keeps its daylight")
		base.free()
		var entry := tower._room_by_id["start"] as DungeonRoom3D
		entry.ensure_detail_built()
		_verify_entry_furnishings(entry)
		_verify_room_lighting(entry, true)
		check(tower.key_light.sky_mode == DirectionalLight3D.SKY_MODE_SKY_ONLY, "sealed vault does not receive outdoor sun")
		var vault_env := tower.world_environment.environment
		check(is_zero_approx(vault_env.ambient_light_energy), "no outdoor ambient light inside vault")
		check(is_equal_approx(vault_env.fog_light_energy, TowerAtmosphere3D.SEALED_FOG_ENERGY), "sealed vault keeps dim interior fog")
		check(tower.find_child("RooftopSkyBounce", true, false) == null, "no unshadowed sky fill inside vault")
		var lamp := entry._central_light.get_node("LampLight") as Light3D
		var energy := lamp.light_energy
		entry.set_stream_state(DungeonRoom3D.STREAM_SHELL_READY)
		check(entry.is_room_light_on() and is_zero_approx(lamp.light_energy), "standby ceiling keeps switch but cannot light neighbours")
		entry.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
		check(energy > 0 and is_equal_approx(lamp.light_energy, energy), "active room regains the previous ceiling energy")
		check(entry.set_room_light_on(false), "entry switch accepts an explicit off state")
		tower._capture_room_runtime_state(entry.room_id)
		check(tower._segment_runtime_state[entry.room_id].get("room_light_on") == false, "safety room saves player-selected off")
		entry._unload_runtime_detail()
		tower._restore_room_runtime_state(entry.room_id)
		entry.ensure_detail_built()
		_verify_retired_furnishings(entry)
		check(not entry.is_room_light_on(), "saved off overrides the safety room default after rebuild")
		entry.apply_runtime_detail_state({"room_light_on": true})
		check(entry.is_room_light_on(), "explicit restore turns the safety room ceiling back on")
		await _verify_rooms(tower)
		await _verify_finale(tower)
	print("EXPEDITION00_FLOW_", "OK" if failures == 0 else "FAILED", " checks=", checks, " failed=", failures)
	get_tree().quit(0 if failures == 0 else 1)

func _has_fresh_floor97_profile(expected_user_dir: String) -> bool:
	# Autoload 已启动：这里只核验进程启动前的隔离，不重定向或清理任何正式档。
	var env_name := "APPDATA" if OS.get_name() == "Windows" else "XDG_DATA_HOME"
	var root := OS.get_environment(env_name).replace("\\", "/").simplify_path().trim_suffix("/")
	if root.is_empty() or not root.is_absolute_path() or not root.get_file().to_lower().begins_with("shellstorm-f97-"):
		return false
	if OS.get_name() == "Windows":
		var local_root := OS.get_environment("LOCALAPPDATA").replace("\\", "/").simplify_path().trim_suffix("/")
		if local_root.nocasecmp_to(root) != 0:
			return false
	if expected_user_dir.is_empty() or not expected_user_dir.to_lower().begins_with(root.to_lower() + "/"):
		return false
	if BaseManager.save_path != BaseManager.SAVE_PATH:
		return false
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(BaseManager.save_path + suffix):
			return false
	return BaseManager.get_active_run_checkpoint().is_empty() and not BaseManager.has_completed_first_boss()


func _verify_floor97_entry_flow(abort_after_victory: bool) -> void:
	var tree := get_tree()
	# 让验证节点留在根窗口下，不随正式主场景与读取页销毁。
	tree.current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameTimeManager.set_clock_running(false)
	var power := BaseManager.set_base_generator_enabled(true)
	check(bool(power.get("success", false)) and BaseManager.is_base_power_on(), "隔离档已通电，情报室锁定不得由断电造成")
	if not bool(power.get("success", false)):
		return
	GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_SCENE_REENTRY, GameEntryFlow.SPAWN_BASE_99F)
	var switched := tree.change_scene_to_file(GameDesignConfig.MAIN_SCENE) == OK
	check(switched, "加载正式塔楼场景")
	if not switched:
		return
	var source := await _wait_for_live_tower(GameDesignConfig.MAIN_SCENE)
	if source == null:
		return
	check(not source.test_mode and source.get_current_room_id() == "facility", "从正式 99F 进入测试，不消费新档开场")
	await _verify_floor97_operations(source, false)
	var assembled := source.generate_through_floor_for_test(98)
	check(assembled, "复用装配探针准备真实 98F 裂口及 97F 附楼")
	if not assembled:
		return
	var route := source.get_node_or_null(OFFICE_ROUTE_PATH) as OfficeNorthRoute3D
	var annex := route.get_node_or_null("Floor97") as Node3D if route != null else null
	var terminus := route.get_door(OfficeNorthRoute3D.TERMINUS_DOOR) if route != null else null
	var office_door := route.get_door(&"east_office") if route != null else null
	var corridor := source.get_main_story_room(Floor97Encounter3D.CORRIDOR_ID) as DungeonRoom3D
	check(annex != null and annex.is_visible_in_tree() and terminus != null and office_door != null and corridor != null,
		"正式附楼有逻辑主廊和已挂接的端门、侧门")
	if annex == null or terminus == null or office_door == null or corridor == null:
		return
	var actor := source.player
	if not source._is_retained_firearm(actor.get_equipped_weapon_item()):
		check(bool(actor.equip_weapon_item(ItemRegistry.get_instance().get_item("weapon_pistol")).get("success", false)), "隔离档装备正式手枪")
	var gun_id := actor.get_equipped_weapon_instance_id()
	check(not gun_id.is_empty() and source._is_retained_firearm(actor.get_equipped_weapon_item()), "记录可随退出保留的枪械唯一实例 ID，而不是枪型 ID")
	var inventory := source.get_inventory_module()
	check(inventory.add_item(ItemRegistry.get_instance().get_item(CARRY_ITEM), CARRY_COUNT) == CARRY_COUNT,
		"隔离档植入明确数量的普通携带物")
	var source_run := source._run_id
	var near_terminus := annex.to_global(Vector3(7.5, 0.12, -40.0))
	# 只跳过步行时间；候选、物理位置归属、E 派发、保存与切场景皆走正式逻辑。
	_place_actor(actor, near_terminus)
	await tree.physics_frame
	source._refresh_physical_location_authority(true)
	await tree.process_frame
	var candidate := source.get_interaction_candidate(actor)
	check(candidate.get("door") == terminus and candidate.get("mode") == "office_97_expedition"
		and candidate.get("target_room_id") == LEVEL and source._physical_floor_index() == OfficeNorthRoute3D.FLOOR_INDEX,
		"真实 97F 主廊端门候选指向远征00")
	if candidate.get("door") != terminus or candidate.get("mode") != "office_97_expedition":
		return
	_place_actor(actor, annex.to_global(Vector3(12.5, 0.12, -30.0)))
	var side_candidate := source.get_interaction_candidate(actor)
	check(side_candidate.get("door") == office_door and side_candidate.get("mode") == "office_97_transit",
		"远离端门时只命中普通侧门")
	check(not source.perform_interaction(actor, candidate), "缓存的真实端门候选在远处重新校验并被拒绝")
	# 在侧门范围内冒充端门，单独验证门实例校验，不依赖距离拒绝。
	var wrong_door := candidate.duplicate()
	wrong_door["door"] = office_door
	check(not source.perform_interaction(actor, wrong_door) and not source._floor97_departing,
		"侧门就在交互距离内也不可当成远征入口")
	_place_actor(actor, near_terminus)
	# Settle the real Area/room-entry callbacks before freezing the write-failure baseline.
	# These callbacks may independently queue a newer ordinary checkpoint.
	var flashlight := actor.get_node_or_null("PlayerFlashlight3D") as PlayerFlashlight3D
	if flashlight != null:
		flashlight.set_light_enabled(false)
	for _frame in range(4):
		await tree.physics_frame
		source._refresh_physical_location_authority(true)
	await tree.process_frame
	var was_invincible := actor.is_invincible
	var was_locked := actor.input_locked
	var saved := BaseManager.flush_runtime_checkpoint("floor97_qa_before_departure")
	check(saved and not was_locked, "出发前控制可用，正式 provider 可落盘")
	if not saved or was_locked:
		return
	var old_checkpoint := BaseManager.get_active_run_checkpoint()
	var old_digest := FileAccess.get_sha256(BaseManager.save_path)
	BaseManager.force_save_failure_for_test = true
	var attempted := actor.request_interaction_for_test()
	check(attempted and source._floor97_departing and actor.input_locked and actor.is_invincible,
		"E 受理后立即锁输入并保护角色")
	check(not source.perform_interaction(actor, candidate), "出发提交在途拒绝重复请求")
	_check_departure_protection(actor)
	check(_terminus_still_blocks(terminus), "等待写盘时端门仍有物理阻挡")
	var deadline := Time.get_ticks_msec() + 10000
	while attempted and is_instance_valid(source) and source._floor97_departing and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	BaseManager.force_save_failure_for_test = false
	if not is_instance_valid(source) or tree.current_scene != source:
		check(false, "写盘失败不得离开塔楼")
		return
	check(not source._floor97_departing and actor.input_locked == was_locked and actor.is_invincible == was_invincible,
		"出发写盘失败释放流程锁并恢复原输入/无敌状态")
	check(BaseManager.has_runtime_checkpoint_provider(source) and BaseManager.get_active_run_checkpoint() == old_checkpoint
		and not old_digest.is_empty() and FileAccess.get_sha256(BaseManager.save_path) == old_digest,
		"失败保留原 provider、检查点与磁盘内容")
	check(GameEntryFlow.peek_pending_entry().is_empty() and GameDesignConfig.pending_expedition_level_id.is_empty()
		and inventory.get_item_count(CARRY_ITEM) == CARRY_COUNT and actor.get_equipped_weapon_instance_id() == gun_id,
		"失败不遗留选关/入口意图，也不消费物资和枪械")
	print("F97_ENTRY_EXPECTED_FAILURE departure_save")
	var retried := actor.request_interaction_for_test()
	check(retried and source._floor97_departing and _terminus_still_blocks(terminus),
		"相同端门允许重试 E，仍不开门")
	if not retried:
		return
	var loader := (await _wait_for_scene_path(LOADING_PATH)) as ExpeditionLoadingScreen
	check(loader != null, "正式读取页使用 ExpeditionLoadingScreen")
	if loader == null:
		return
	var carry := _floor97_disk_payload().get("active_run_snapshot", {}) as Dictionary
	check(loader._target_scene == MAP.resource_path and loader._level_id == LEVEL,
		"正式读取页解析到 00 的实际场景路径")
	check(bool(carry.get(Dungeon3D.MISSION_OPERATIONS_DEPARTURE_CARRY_KEY, false))
		and carry.get(ExpeditionEntryContext.SOURCE_KEY) == ExpeditionEntryContext.FLOOR97
		and carry.get("run_id") == source_run and not BaseManager.has_runtime_checkpoint_provider(),
		"读取页接收已落盘的 97F 携带交接，塔楼已释放 provider")
	if F97_LOADING_FAILURE_ARG in OS.get_cmdline_user_args():
		await _verify_floor97_loading_failure(loader, carry, gun_id)
		return
	var expedition := await _wait_for_live_tower(MAP.resource_path, loader)
	if expedition == null:
		return
	var entry := expedition.get_entry_context_snapshot()
	var entry_room := expedition.get_main_story_room("start") as DungeonRoom3D
	check(not expedition.test_mode and expedition.get_expedition_level_id() == LEVEL and expedition.get_runtime_map_id() == LEVEL
		and expedition._main_story_run_profile() == "boss_test" and not expedition._run_id.is_empty() and expedition._run_id != source_run
		and not expedition._snapshot_matches_runtime_map(carry) and not expedition._snapshot_matches_runtime_map({"runtime_map_id": BASE}),
		"正式 00 使用独立地图及新行动身份，不续塔楼或 01")
	check(entry.get("reason") == GameEntryFlow.REASON_MISSION_OPERATIONS_TELEPORT
		and expedition.get_expedition_entry_source() == ExpeditionEntryContext.FLOOR97
		and not expedition._expedition_entry_ceremony_prepared and not expedition._expedition_entry_ceremony_notified
		and not expedition.player.input_locked and entry_room != null
		and entry_room.contains_world_position(expedition.player.global_position),
		"从 97F 在 00 安全房交回操作，不播放基地入场仪式")
	check(expedition.player.get_equipped_weapon_instance_id() == gun_id
		and expedition.get_inventory_module().get_item_count(CARRY_ITEM) == CARRY_COUNT,
		"新场景按实例 ID 恢复同一把枪及原数量携带物")
	await _verify_finale(expedition, true, abort_after_victory)
	if is_instance_valid(expedition) and not expedition._completed:
		check(false, "正式结算未受理，不能继续返航断言")
		return
	var return_loader := (await _wait_for_scene_path(LOADING_PATH)) as ExpeditionLoadingScreen
	check(return_loader != null and return_loader._target_scene == GameDesignConfig.MAIN_SCENE,
		"结算后的正式读取页以塔楼主场景为返航目标")
	if return_loader == null:
		return
	var returned := await _wait_for_live_tower(GameDesignConfig.MAIN_SCENE, return_loader)
	if returned == null:
		return
	var reason := GameEntryFlow.REASON_ABORT_RETURN_99F if abort_after_victory else GameEntryFlow.REASON_SUCCESSFUL_RETURN_99F
	check(returned.get_entry_context_snapshot().get("reason") == reason and returned.get_current_room_id() == "facility",
		"正式结算回到 99F，不回 97F 或塔3天台")
	check(returned.player.get_equipped_weapon_instance_id() == gun_id and returned.get_inventory_module().get_item_count(CARRY_ITEM) == (0 if abort_after_victory else CARRY_COUNT),
		"返航保留枪和物资；主动退出只保留枪")
	if not BaseManager.flush_runtime_checkpoint("floor97_qa_returned"):
		check(false, "99F 返回检查点未落盘")
		return
	var old_data := BaseManager.data
	BaseManager.load_base()
	check(BaseManager.data != old_data and _floor97_first_boss_is_saved() and not BaseFacilityService.checkpoint_proves_first_boss(BaseManager.get_active_run_checkpoint()),
		"99F 重读磁盘后仍永久开放，不依赖旧远征 Boss 快照迁移")
	await _verify_floor97_operations(returned, true)


func _check_departure_protection(actor: Player3D) -> void:
	# The black iris in a real renderer lasts longer than the original damage
	# immunity timer. A reversible departure hold must survive that update.
	var before := actor.current_hp
	var timer := float(actor.get("_invincible_remaining"))
	actor._update_invincibility(10.0)
	actor.take_damage(1)
	check(actor.is_invincible and actor.current_hp == before
		and is_equal_approx(float(actor.get("_invincible_remaining")), timer),
		"出发保护在黑幕等待期间不会被普通倒计时取消")


func _verify_floor97_loading_failure(loader: ExpeditionLoadingScreen, carry: Dictionary, gun_id: String) -> void:
	# Inject only the destination's assembly-failure fact. All loading UI, entry
	# routing, player ownership and persistence use the real production path.
	var inject := func(node: Node) -> void:
		if node is TowerDescent3D and node.scene_file_path == MAP.resource_path:
			(node as TowerDescent3D)._mark_expedition_bootstrap_failed("QA: intentional destination assembly failure")
	var tree := get_tree()
	tree.node_added.connect(inject)
	var before := _floor97_disk_payload()
	var deadline := Time.get_ticks_msec() + SCENE_WAIT_MS
	while is_instance_valid(loader) and loader._failure_kind != "map_bootstrap" and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	tree.node_added.disconnect(inject)
	var failed := is_instance_valid(loader) and loader._failure_kind == "map_bootstrap"
	check(failed, "注入的目标装配失败进入正式读取页返回入口分支")
	if not failed:
		return
	check(is_instance_valid(loader._retry_button) and loader._retry_button.visible
		and not BaseManager.has_runtime_checkpoint_provider()
		and _floor97_disk_payload().get("active_run_snapshot", {}) == carry
		and not _floor97_operations_available(), "读取失败未覆盖有效携带检查点或提前解锁")
	print("F97_ENTRY_EXPECTED_FAILURE map_bootstrap")
	loader._retry_button.pressed.emit()
	var returned := await _wait_for_live_tower(GameDesignConfig.MAIN_SCENE, loader)
	if returned == null:
		return
	check(returned.get_current_room_id() == "facility" and returned.is_player_inside_facility()
		and returned._runtime_restore_snapshot.is_empty() and returned._run_id != str(carry.get("run_id", "")),
		"失败返航落在99F，不把已标记的97F快照当作同地图战斗续档")
	check(returned.player.get_equipped_weapon_instance_id() == gun_id
		and returned.get_inventory_module().get_item_count(CARRY_ITEM) == CARRY_COUNT
		and not returned.player.input_locked and not returned.player.is_invincible,
		"失败返航完整交接携带物并归还操作")
	check(BaseManager.flush_runtime_checkpoint("floor97_qa_failed_loading_return"), "安全落点的新基地检查点已落盘")
	var after := _floor97_disk_payload()
	var snapshot := after.get("active_run_snapshot", {}) as Dictionary
	check(snapshot.get("scope") == "base" and snapshot.get("current_room_id") == "facility"
		and not bool(snapshot.get(Dungeon3D.MISSION_OPERATIONS_DEPARTURE_CARRY_KEY, false))
		and int(after.get("total_runs", -1)) == int(before.get("total_runs", -2))
		and int(after.get("successful_extractions", -1)) == int(before.get("successful_extractions", -2)),
		"读图失败不是一次撤离/死亡结算，不留下出发标记")
	await _verify_floor97_operations(returned, false)


func _wait_for_scene_path(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + SCENE_WAIT_MS
	while Time.get_ticks_msec() < deadline:
		var scene := get_tree().current_scene
		if scene != null and scene.scene_file_path == path:
			return scene
		await get_tree().process_frame
	check(false, "未切到正式场景: " + path)
	return null


func _wait_for_live_tower(path: String, loader: ExpeditionLoadingScreen = null) -> TowerDescent3D:
	var deadline := Time.get_ticks_msec() + SCENE_WAIT_MS
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(loader) and not loader._failure_kind.is_empty():
			check(false, "正式读取失败: %s (%s)" % [path, loader._failure_kind])
			return null
		var scene := get_tree().current_scene as TowerDescent3D
		if scene != null and scene.scene_file_path == path and BaseManager.has_runtime_checkpoint_provider(scene) \
				and not is_instance_valid(loader) and not scene._expedition_loading_active and scene.is_main_story_gameplay_started():
			return scene
		await get_tree().process_frame
	check(false, "场景未完成正式装配及 provider 交接: " + path)
	return null


func _place_actor(actor: Player3D, point: Vector3) -> void:
	actor.global_position = point
	actor.velocity = Vector3.ZERO


func _terminus_still_blocks(door: RoomDoor3D) -> bool:
	return not door.is_open and not door.is_openable() and not door.is_in_motion() and bool(door.get_snapshot().get("blocks_passage", false))


func _floor97_operations_available() -> bool:
	return bool(BaseManager.get_facility_snapshot("mission_operations").get("available", false))


func _floor97_disk_payload() -> Dictionary:
	return ProfileSaveService.read_profile(BaseManager.save_path).get("payload", {}) as Dictionary


func _floor97_first_boss_is_saved() -> bool:
	return bool(_floor97_disk_payload().get("boss_defeated", false))


func _verify_floor97_operations(tower: TowerDescent3D, expected: bool) -> void:
	var facility := tower.get_main_story_facility("mission_operations") as BaseFacility3D
	var shape := facility.get_node_or_null("InteractionShape") as CollisionShape3D if facility != null else null
	check(BaseManager.has_completed_first_boss() == expected and _floor97_operations_available() == expected
		and facility != null and shape != null, "实际 99F 情报室权限: %s" % expected)
	if shape == null:
		return
	var spot := shape.global_position
	spot.y = tower.get_main_story_floor_y() + 0.12
	_place_actor(tower.player, spot)
	for _frame in range(3):
		await get_tree().physics_frame
	var candidate := facility.get_interaction_candidate(tower.player)
	check(candidate.get("interaction_id") == "base_facility:mission_operations"
		and facility.perform_interaction(tower.player, candidate), "命中实际 99F 设施的交互区")
	var menu := tower.get_active_facility_menu()
	check((menu is RogueMapSelectMenu) if expected else menu == null,
		"只有胜利写盘重载后，实际设施才打开正式远征菜单")


## Only the real resource planner and thread loader run; no game world is built.
class ResourceWarmHost extends Dungeon3D:
	func _ready() -> void:
		pass

	func _exit_tree() -> void:
		pass


func _verify_crt_resource_preload() -> void:
	# Preserve the base scene's @onready paths without running the room assembler.
	var scene := MAP.instantiate()
	scene.set_script(ResourceWarmHost)
	var host := scene as ResourceWarmHost
	host.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(host)
	var plan := GENERATOR.generate_from_level_plan(LEVEL, 0, FIXED_LAYOUT_SEED, 180)
	check(bool(plan.get("valid", false)), "resource probe starts from the actual level plan")
	var rooms: Array[DungeonRoom3D] = []
	for row: Dictionary in plan.get("rooms", []):
		var room := DungeonRoom3D.new()
		room.room_type = str(row.get("type", ""))
		room.spawn_placements = row.get("spawn_placements", [])
		room.encounter = row.get("encounter", {})
		rooms.append(room)
	# Independent expected paths: six bodies and exactly two dedicated, deduplicated break Prefabs.
	const EXPECTED := {
		"enemies/normal_enemy_3d/crt_lasher/components/enm_crt_lasher_wake.glb": ["crt_lasher"],
		"enemies/normal_enemy_3d/crt_shooter/components/enm_crt_shooter_wake.glb": ["crt_shooter"],
		"vfx/combat_3d/vfx_crt_lasher_break_root_top3d.tscn": ["crt_lasher", "crt_shooter"],
		"enemies/normal_enemy_3d/crt_orb/components/enm_crt_orb_wake.glb": ["crt_orb"],
		"vfx/combat_3d/vfx_crt_orb_break_root_top3d.tscn": ["crt_orb"],
		"enemies/normal_enemy_3d/interferer/components/enm_interferer_a_wake.glb": ["interferer_a"],
		"enemies/normal_enemy_3d/interferer/components/enm_interferer_b_wake.glb": ["interferer_b"],
		"enemies/normal_enemy_3d/interferer/components/enm_interferer_c_wake.glb": ["interferer_c"],
	}
	var recruit_room := DungeonRoom3D.new()
	recruit_room.room_type = "COMBAT"
	for room in rooms:
		if not room.spawn_placements.is_empty():
			var source: Dictionary = room.spawn_placements[0]
			var only_recruiter := source.duplicate(true)
			only_recruiter["spawn_overrides"] = [{"type": "interferer_b", "count": 1}]
			recruit_room.spawn_placements = [only_recruiter]
			break
	var recruit_paths := host._box_enemy_resource_plan([recruit_room])
	var common_break := "res://assets/art/vfx/combat_3d/vfx_crt_lasher_break_root_top3d.tscn"
	check(recruit_paths.size() == 4 and recruit_paths.get(common_break, []) == ["crt_lasher", "crt_shooter"],
		"a recruiter-only box also warms both possible recruits and their shared break")
	recruit_room.authored_layout_peaceful = true
	check(host._box_enemy_resource_plan([recruit_room]).is_empty(), "a peaceful room does not warm unused CRT actors")
	recruit_room.free()
	var before_enemies := get_tree().get_node_count_in_group("enemy_3d")
	var report := await host._warm_box_enemy_resources(rooms)
	var by_path := {}
	var entries: Array = report.get("entries", [])
	for entry: Dictionary in entries:
		by_path[entry["path"]] = entry
	check(bool(report.get("completed", false)) and entries.size() == by_path.size(), "resource report completed without duplicate paths")
	check(by_path.size() == EXPECTED.size(), "eight CRT paths: six bodies, one shared break Prefab, one Orb break Prefab")
	for suffix: String in EXPECTED:
		var path := "res://assets/art/" + suffix
		var item: Dictionary = by_path.get(path, {})
		var kinds: Array = item.get("kinds", []).duplicate()
		kinds.sort()
		check(kinds == EXPECTED[suffix] and item.get("state", "") in ["loaded", "reused"], "exact route and kinds loaded: " + path)
		var held := ResourceLoader.get_cached_ref(path) as PackedScene
		check(held != null and host._loading_scene_resources.has(held), "level holds the same cached PackedScene: " + path)
	var held_count := host._loading_scene_resources.size()
	var repeated := await host._warm_box_enemy_resources(rooms)
	var reused: Array = repeated.get("entries", [])
	check(reused.size() == by_path.size() and reused.all(func(row): return row["state"] == "reused"),
		"second request reuses all room scenes")
	check(host._loading_scene_resources.size() == held_count, "repeated warmup never appends duplicate references")
	var first_draw: Dictionary = await EnemyWarmup.warm_crt_first_draw(self, Vector2i(480, 270), report, host._loading_scene_resources)
	check(bool(first_draw.get("applicable", false)), "the actual room plan has CRT visuals to pre-draw")
	if DisplayServer.get_name() == "headless":
		check(not first_draw["completed"] and first_draw["reason"] == "headless_no_render" and first_draw["rendered_frames"] == 0,
			"headless preload never claims a successful draw")
	else:
		check(first_draw["completed"] and first_draw["bodies"] == 6 and first_draw["break_variants"] == 3
			and first_draw["round_icon"] and first_draw["support_markers"] and first_draw["rendered_frames"] == 17,
			"actual renderer draws all six bodies and three break looks plus the round and support markers")
		check(first_draw["retained_materials"] > 0, "the loader keeps the warmed materials alive after freeing the viewport")
		var bad_entries: Array[Dictionary] = [{"path": "res://assets/art/" + EXPECTED.keys()[0], "kinds": ["crt_lasher"], "state": "failed"}]
		var size_before := host._loading_scene_resources.size()
		var failed := await EnemyWarmup.warm_crt_first_draw(self, Vector2i(480, 270), {"entries": bad_entries}, host._loading_scene_resources)
		check(not failed["completed"] and failed["bodies"] == 0 and failed["rendered_frames"] == 0
			and host._loading_scene_resources.size() == size_before, "a failed preload is not replaced by an unreported first draw")
	check(not has_node("CrtFirstDrawViewport"), "the private sample viewport is freed before player handoff")
	var normal_plan := EnemyWarmup.normal_first_draw_plan(host._box_enemy_resource_plan(rooms, true))
	var expected_normal: Array[String] = []
	for kind: String in ["melee_chaser", "ranged_caster", "fat_zombie03_strong", "exploder"]:
		var path := EnemyAvatar3D.formal_normal_scene_path_for(kind)
		if not expected_normal.has(path):
			expected_normal.append(path)
		# The standalone fixture bypasses stage A of the real loading screen.
		check(load(path) is PackedScene, "ordinary route is available for the render contract: " + kind)
	check(normal_plan.size() == expected_normal.size() and expected_normal.all(func(path: String) -> bool: return normal_plan.has(path)),
		"real plan deduplicates normal routes (including the small zombie and explicit strong fat zombie)")
	var normal := await EnemyWarmup.warm_normal_first_draw(self, Vector2i(480, 270), normal_plan, host._loading_scene_resources)
	if DisplayServer.get_name() == "headless":
		check(not normal["completed"] and normal["reason"] == "headless_no_render" and normal["rendered_frames"] == 0,
			"ordinary headless coverage never claims actual draw")
	else:
		check(normal["completed"] and normal["failures"].is_empty() and normal["rendered_frames"] == expected_normal.size() * 2,
			"ordinary first draw completed both looks for every planned body: %s" % normal)
		for path: String in expected_normal:
			var looks: Array = []
			for entry: Dictionary in normal["entries"]:
				if entry["path"] == path and int(entry["draw_calls"]) > 0:
					looks.append(entry["state"])
			check(looks == ["normal", "damage_flash"], "actual draw in both states: " + path)
		var missing := "res://__missing_normal_draw_probe__.tscn"
		var skipped := await EnemyWarmup.warm_normal_first_draw(self, Vector2i(480, 270), {missing: "melee_chaser"}, host._loading_scene_resources)
		check(not skipped["completed"] and skipped["rendered_frames"] == 0 and skipped["failures"] == [missing + ":not_loaded"],
			"a missing ordinary preload never claims a draw or triggers a cold fallback")
	check(not has_node("NormalFirstDrawViewport"), "ordinary viewport is freed before handoff")
	print("EXPEDITION00_NORMAL_FIRST_DRAW ", normal)
	check(get_tree().get_node_count_in_group("enemy_3d") == before_enemies and host._spawned_rooms.is_empty(), "preload did not spawn any actor or update the spawn ledger")
	print("EXPEDITION00_CRT_RESOURCE_REPORT ", report)
	print("EXPEDITION00_CRT_FIRST_DRAW ", first_draw)
	for room in rooms:
		room.free()
	host.free()


func _verify_plan(seed_value: int) -> void:
	var original := GENERATOR.generate_from_level_plan(BASE, 0, seed_value, 180)
	var clone := GENERATOR.generate_from_level_plan(LEVEL, 0, seed_value, 180)
	check(bool(original.get("valid", false)) and bool(clone.get("valid", false)), "valid generated plans seed=%d: %s / %s" % [seed_value, original.get("validation_errors"), clone.get("validation_errors")])
	check(clone.get("layout_id") != original.get("layout_id") and clone.get("expedition_global_rotation_deg") == 180, "layout identity is independent and orientation is north")
	var rows := clone.get("rooms", []) as Array
	var source_rows := original.get("rooms", []) as Array
	check(rows.size() == 13 and source_rows.size() == 13 and clone.get("main_path_keys") == original.get("main_path_keys"), "13-room topology with identical main path")
	if rows.size() != source_rows.size():
		return
	for i in rows.size():
		var a := (source_rows[i] as Dictionary).duplicate(true)
		var b := (rows[i] as Dictionary).duplicate(true)
		var id := str(b.get("id", ""))
		if id == "room_05":
			_verify_bridge_roster_plan(b.get("spawn_placements", []))
		if id.begins_with("room_"):
			check(not (b.get("spawn_placements", []) as Array).is_empty(), "00 has authored CRT groups in %s" % id)
			var encounter := b.get("encounter", {}) as Dictionary
			check(encounter.get("spawn_mode") == "preplaced" and encounter.get("authored_box_direct") == true
				and not encounter.has("min_player_distance_m") and not encounter.has("trigger") and not encounter.has("duration_sec"),
				"00 ordinary room uses authored boxes without dynamic detection: %s" % id)
			check(not bool((a.get("encounter", {}) as Dictionary).get("authored_box_direct", false)), "01 does not inherit the 00 placement policy: %s" % id)
			for key in ["spawn_placements", "encounter"]:
				a.erase(key)
				b.erase(key)
		check(a == b, "same room geometry/content (outside spawn plan): seed=%d %s" % [seed_value, id])
		check(TowerDescent3D.expedition_static_layout_path(LEVEL, id) == TowerDescent3D.expedition_static_layout_path(BASE, id), "same art route: %s" % id)
	check(not (source_rows[1].get("spawn_placements", []) as Array).is_empty(), "01 retains ordinary monsters")


func _verify_retired_furnishings(room: DungeonRoom3D) -> void:
	var issues := _retired.room_issues(room)
	check(issues.is_empty(), "%s hand-placed furniture / collision: %s" % [room.room_id, "; ".join(issues)])


func _verify_entry_furnishings(entry: DungeonRoom3D) -> void:
	_verify_retired_furnishings(entry)
	var art := entry._authored_static_layout_root()
	var shared_path := TowerDescent3D.expedition_static_layout_path(BASE, "start")
	check(art != null and entry.get_meta("static_layout_scene_path", "") == shared_path, "live 00 loads the same entrance layout as 01")
	if art == null:
		return
	var compact := Vector3(1.42, 3.696, 1.3384)
	var wide := Vector3(1.8878, 3.696, 1.8792)
	var repair := Vector3(2.7533, 2.75, 4.375)
	var slots := {
		"SafeRoomPackage_north_server_00": compact,
		"SafeRoomPackage_north_server_00/SafeRoomPackage_north_server_00": compact,
		"SafeRoomPackage_north_server_01": compact,
		"SafeRoomPackage_north_server_02": wide,
		"SafeRoomPackage_north_server_03": wide,
		"SafeRoomPackage_north_server_04": compact,
		"SafeRoomPackage_north_server_05": compact,
		"SafeRoomPackage_east_repair_bay": repair,
	}
	var asset_root := "res://assets/art/environments/tower_zones/battle/"
	for path: String in slots:
		check(not art.has_node(path), "retired entrance slot must be empty: " + path)
		# Keep the shared v008 material and blocker tests on the actual prefab, off the expedition tree.
		var slug := path.get_file().trim_prefix("SafeRoomPackage_")
		var expected := asset_root + "runtime/entry_safe_room/%s/%s_root_top3d.tscn" % [slug, slug]
		var packed := load(expected) as PackedScene
		var instance := packed.instantiate() as Node3D if packed != null else null
		check(instance != null and instance.scene_file_path == expected and instance.get_meta("asset_id", "") == "ENV-BATTLE-L01-SAFE-ENTRY", "shared package keeps the original prefab and AssetID: " + path)
		if instance == null:
			continue
		var size: Vector3 = slots[path]
		var blocker: StaticBody3D
		for child in instance.get_children():
			if child is StaticBody3D:
				blocker = child as StaticBody3D
				break
		var shape := blocker.get_node_or_null("CollisionShape3D") as CollisionShape3D if blocker != null else null
		check(shape != null and shape.shape is BoxShape3D and (shape.shape as BoxShape3D).size.is_equal_approx(size) and shape.position.is_equal_approx(Vector3(0.0, size.y / 2.0, 0.0)) and blocker.collision_layer == 1 and blocker.collision_mask == 0, "shared package retains its original blocker: " + path)
		var visual := instance.get_node_or_null("ImportedModel") as Node3D
		var has_pbr := false
		if visual != null:
			for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
				if mesh.mesh == null:
					continue
				for surface in mesh.mesh.get_surface_count():
					var material := mesh.get_active_material(surface) as BaseMaterial3D
					if material != null and material.albedo_texture != null and material.normal_enabled and material.normal_texture != null:
						var texture_root := asset_root + "components/entry_safe_room/textures/"
						if slug.begins_with("north_server") or slug == "east_repair_bay":
							texture_root = "res://assets/art/environments/tower_zones/expedition/components/room_type_components/textures/"
						if material.albedo_texture.resource_path.begins_with(texture_root) and material.normal_texture.resource_path.begins_with(texture_root):
							has_pbr = true
		check(has_pbr and instance.get_meta("asset_version", "") == "v008", "shared package loads v008 PBR at the shared path: " + path)
		instance.free()


func _verify_fixed_layout(tower: TowerDescent3D) -> void:
	var plan := tower._floor_plan_snapshots.get(0, {}) as Dictionary
	check(bool(plan.get("valid", false)) and not bool(plan.get("used_fallback", true)) and plan.get("layout_id") == FIXED_LAYOUT_ID, "official scene assembles the selected layout fingerprint")
	var route: Array[String] = ["start"]
	for i in range(1, 11):
		route.append("room_%02d" % i)
	route.append_array(["boss", "extraction"])
	for i in range(route.size() - 1):
		var a := tower._room_by_id[route[i]] as DungeonRoom3D
		var b := tower._room_by_id[route[i + 1]] as DungeonRoom3D
		var out_port := a.get_connection_port_towards(b.room_id)
		var in_port := b.get_connection_port_towards(a.room_id)
		check(not out_port.is_empty() and not in_port.is_empty(), "reciprocal runtime doors: %s → %s" % [a.room_id, b.room_id])
		if out_port.is_empty() or in_port.is_empty():
			continue
		check(_port_world(a, out_port).distance_to(_port_world(b, in_port)) < 0.02, "wall-to-wall threshold: %s → %s" % [a.room_id, b.room_id])
		check(b.global_position.z <= a.global_position.z + 0.01, "room centers never turn back south: %s → %s" % [a.room_id, b.room_id])
	var entry := tower._room_by_id["start"] as DungeonRoom3D
	var bridge := tower._room_by_id["room_05"] as DungeonRoom3D
	var before_boss := tower._room_by_id["room_10"] as DungeonRoom3D
	var boss := tower._room_by_id["boss"] as DungeonRoom3D
	var extraction := tower._room_by_id["extraction"] as DungeonRoom3D
	check(entry.get_connection_port_towards("room_01").get("side") == "north", "safe room starts northward")
	check(bridge.get_dimensions() == Vector2(30.0, 60.0) and bridge.get_connection_port_towards("room_04").get("side") == "south" and bridge.get_connection_port_towards("room_06").get("side") == "north", "05 bridge is 30×60 with the south entrance and north exit")
	var boss_entry := boss.get_connection_port_towards("room_10")
	check(before_boss.get_connection_port_towards("boss").get("side") == "north" and boss_entry.get("side") == "south" and is_equal_approx(float(boss_entry.get("height_m", 0.0)), 12.0), "10 north door aligns with high south door of the boss")
	check(is_zero_approx(float(tower._plan_spec(plan, "boss").get("rotation_deg", -1.0))) and boss.global_position.z < before_boss.global_position.z and extraction.global_position.z < boss.global_position.z, "boss has the native upright orientation and the finale sits north")
	print("EXPEDITION00_FIXED seed=", tower.run_seed, " layout=", plan.get("layout_id"), " entry=", entry.global_position,
		" bridge_in=", _port_world(bridge, bridge.get_connection_port_towards("room_04")),
		" bridge_out=", _port_world(bridge, bridge.get_connection_port_towards("room_06")), " boss=", boss.global_position)


func _port_world(room: DungeonRoom3D, port: Dictionary) -> Vector3:
	var point: Array = port.get("position_m", [0.0, 0.0])
	return room.to_global(Vector3(float(point[0]), float(port.get("height_m", 0.0)), float(point[1])))


func _uses_formal_crt_body(enemy: Enemy3D, check_initial_clip := true) -> bool:
	var avatar := enemy.avatar
	if not is_instance_valid(avatar):
		return false
	var body := avatar.get("_pixel") as EnemyAvatar3D.Pixel
	if not is_instance_valid(body) or body.sprite_id != enemy.enemy_kind or body.mesh == null:
		return false
	if not is_instance_valid(body.bones) or body.bones.get_bone_count() != EnemyAvatar3D.Pixel.JOINTS.size():
		return false
	if body.skin == null or body.skin.get_bind_count() != body.bones.get_bone_count():
		return false
	if check_initial_clip:
		var off := str(enemy.get_state_snapshot().get("crt_power_phase", "")) == "off"
		if not body.is_visible_in_tree() or off != is_zero_approx(body.power):
			return false
	return true


func _verify_rooms(tower: TowerDescent3D) -> void:
	var crt_seen := {}
	for i in range(1, 11):
		var id := "room_%02d" % i
		var room := tower._room_by_id.get(id) as DungeonRoom3D
		check(room != null, "room exists: %s" % id)
		if room == null:
			continue
		var previous_id := "start" if i == 1 else "room_%02d" % (i - 1)
		var next_id := "boss" if i == 10 else "room_%02d" % (i + 1)
		var port := room.get_connection_port_towards(previous_id)
		check(not port.is_empty(), "main-path entrance exists: %s" % id)
		if port.is_empty():
			continue
		var pos: Array = port["position_m"]
		var outward: Array = port["outward"]
		# Enter at the doorway; placement is now authored inside each original box.
		# Place the fixture well inside the threshold so closing doors and
		# deferred physics callbacks cannot report the adjacent room instead.
		var entrance := room.to_global(Vector3(float(pos[0]) - float(outward[0]) * 2.0,
			float(port.get("height_m", 0.0)) + 0.12, float(pos[1]) - float(outward[1]) * 2.0))
		check(room.contains_world_position(entrance), "test entry is owned by the target room: %s" % id)
		# The level is teleported across closed edges in this fixture. Pause the
		# player while observing the selected room so physics cannot push them
		# back through the door mid-batch. The real cross-door test is separate.
		var player_was_processing := tower.player.is_physics_processing()
		tower.player.set_physics_process(false)
		tower.player.global_position = entrance
		tower.player.velocity = Vector3.ZERO
		tower._on_room_entered(room)
		var direct := tower._uses_authored_box_direct(room)
		check(direct and not room.has_spawn_entry(), "ordinary 00 spawn must not construct an entry reachability probe: %s" % id)
		var was_budgeted := tower._has_budgeted_preplaced(id)
		if was_budgeted:
			# This fixture jumps between rooms rather than walking the route. Keep
			# transforms and AI at delivery time while pumping the real frame budget.
			var previous_mode := tower.process_mode
			tower.process_mode = Node.PROCESS_MODE_DISABLED
			var budget_frames := 90
			while tower._has_budgeted_preplaced(id) and budget_frames > 0:
				budget_frames -= 1
				await get_tree().process_frame
				tower._tick_preplaced_spawn_budget()
			tower.process_mode = previous_mode
		tower.player.set_physics_process(player_was_processing)
		check(not tower._has_budgeted_preplaced(id), "all authored batches have arrived: %s (current=%s, stream=%d, loading=%s, complete=%s, blocked=%s, pending=%d)" % [id, tower._current_room_id, room.get_stream_state(), tower._expedition_loading_active, tower._completed, tower._room_spawn_blocked.has(id), tower._reserved_spawn_count(id)])
		_verify_room_lighting(room)
		_verify_retired_furnishings(room)
		var workstations: Array[AABB] = []
		if i == 3:
			var office := room._authored_static_layout_root()
			check(office != null and office.find_children("work_cluster*", "Node3D", true, false).is_empty(), "03 has no office workstations")
			if office != null:
				var size := Vector3(5.8, 1.67, 2.44)
				for pose: Transform3D in OFFICE_DESK_POSES:
					workstations.append((office.global_transform * pose) * AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size))
			check(workstations.size() == 13, "03 keeps all pre-retirement spawn exclusion samples")
		var spawned := (tower._enemy_nodes_by_room.get(id, []) as Array).duplicate()
		var count_range := _authored_count(room)
		check(not tower._room_spawn_blocked.has(id) and spawned.size() >= count_range.x and spawned.size() <= count_range.y,
			"%s direct spawn count %d expected %s" % [id, spawned.size(), str(count_range)])
		check(not room.cleared and tower._room_has_pending_combat(room) and not tower.try_open_room_door(next_id), "live enemies gate exit: %s" % id)
		# 2026-12-02：普通箱改由**进房**三处点位掷一次（33%），清房不再产箱。
		# 旧断言「清房前不许有箱」是旧语义，会在这里假红；改断「进房最多 1 只」。
		var entry_chest_count := _chest_count_in(room)
		var entry_chest_present := (room.get_persistent_detail_state("treasure_chests") as Dictionary).has("drop_%s" % id)
		check(entry_chest_count <= 1, "entry chest at most one: %s = %d" % [id, entry_chest_count])
		var interferers_by_group := {}
		var bomb_count := 0
		# 断言从**本房作者数据**派生，不再硬编码每房编成：
		# 2026-12-09 十房重排后，写死「04 起每组一只干扰者」「炸弹果 2/5/8 = 2/2/3」都会过期，
		# 而「运行结果是否符合本房声明」才是这条专项真正要盯的东西。
		var authored_off := 0
		var authored_off_kinds := {}
		var authored_bombs := 0
		var authored_interferer_boxes := {}
		for placement_index in room.spawn_placements.size():
			for entry: Dictionary in (room.spawn_placements[placement_index] as Dictionary).get("spawn_overrides", []):
				var count: Variant = entry["count"]
				var low := int(count["min"]) if count is Dictionary else int(count)
				var pool: Array = entry.get("type_pool", [])
				if pool.size() == INTERFERER_POOL.size() and not pool.any(func(t: String) -> bool: return t not in INTERFERER_POOL):
					authored_interferer_boxes[placement_index] = true
					continue
				if not bool(entry.get("crt_start_powered", false)) and CRT_KINDS.has(str(entry.get("type", ""))):
					authored_off += low
					authored_off_kinds[str(entry.get("type", ""))] = true
				if str(entry.get("type", "")) == "exploder":
					authored_bombs += low
		var off_count := 0
		var placed: Array[Enemy3D] = []
		var closest_gap := INF
		var space := room.get_world_3d().direct_space_state
		for enemy: Enemy3D in spawned:
			var kind := enemy.enemy_kind
			var pos3 := enemy.global_position
			var contact := PhysicsShapeQueryParameters3D.new()
			contact.shape = enemy.collision_shape.shape
			contact.transform = enemy.collision_shape.global_transform.translated(Vector3.UP * DungeonRoom3D.SPAWN_GROUND_TOP_MAX_M)
			contact.collision_mask = 1
			var wall := space.intersect_shape(contact, 1)
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos3 + Vector3.UP * 0.45, pos3 - Vector3.UP * 0.8, 1))
			var which := "%s %s at %s" % [enemy.get_persistent_id(), kind, room.to_local(pos3)]
			check(wall.is_empty(), "static obstruction: " + which + " " + str(wall))
			check(not floor_hit.is_empty(), "unsupported spawn: " + which)
			for prior in placed:
				var gap := prior.global_position.distance_to(pos3) - prior.get_world_body_radius() - enemy.get_world_body_radius()
				closest_gap = minf(closest_gap, gap)
				if gap < -0.001:
					check(false, "overlap %s with %s gap=%.3f" % [which, prior.get_persistent_id(), gap])
			placed.append(enemy)
			check(STATS.has(kind), "%s authored kind: %s" % [id, kind])
			var box_id := enemy.get_persistent_id().get_slice(":", 1)
			var box_index := box_id.trim_prefix("box_").to_int() if box_id.begins_with("box_") else -1
			var placement := tower._box_placement_at(room.spawn_placements, box_index)
			if placement.is_empty():
				check(false, "actor is missing an authored box: %s/%s" % [id, enemy.get_persistent_id()])
			else:
				var local := room.to_local(enemy.global_position)
				var center: Vector2 = placement["box_center"]
				var half: Vector2 = placement["box_size"] * 0.5
				var offset := (Vector2(local.x, local.z) - center).rotated(-deg_to_rad(float(placement["box_rotation"])))
				check(absf(offset.x) < half.x and absf(offset.y) < half.y, "actual spawn stays within its original box: %s/%s" % [id, box_id])
			if i == 3:
				check(not workstations.any(func(bounds: AABB) -> bool:
						return bounds.grow(0.34).has_point(enemy.global_position)), "03 enemy is outside authored desk volumes: "+which)
			var stats: Vector2i = STATS.get(kind, Vector2i.ZERO)
			check(Vector2i(enemy.max_hp, enemy.contact_damage) == stats, "%s actual HP/DMG: %s %d/%d" % [id, kind, enemy.max_hp, enemy.contact_damage])
			if kind == "exploder":
				bomb_count += 1
			else:
				var state := str(enemy.get_state_snapshot().get("crt_power_phase", ""))
				if state == "off":
					off_count += 1
					check(authored_off_kinds.has(kind), "%s off-phase %s is declared unpowered" % [id, kind])
					check(enemy.ai_state in ["idle", "dormant", "patrol"], "%s off-phase %s does not chase" % [id, kind])
				else:
					check(state == "active" and (was_budgeted or enemy.ai_state in ["idle", "patrol"]), "%s initial %s: %s/%s" % [id, kind, state, enemy.ai_state])
			if CRT_KINDS.has(kind):
				crt_seen[kind] = true
				check(_uses_formal_crt_body(enemy, not was_budgeted), "%s actual room spawn of %s uses its bound pixel skeleton" % [id, kind])
			if kind == "crt_orb":
				check(is_equal_approx(enemy.get_world_body_radius(), 1.1088)
					and is_equal_approx(enemy.get_world_body_height(), 1.7094)
					and is_equal_approx(enemy.attack_range, 3.12), "%s actual Orb spawn uses the enlarged collider and melee range" % id)
				var footprint := PhysicsShapeQueryParameters3D.new()
				footprint.shape = enemy.collision_shape.shape
				# Stay above floor trim on the authored walkable surface; keep the real cylinder's scale.
				footprint.transform = enemy.collision_shape.global_transform.translated(Vector3.UP * DungeonRoom3D.SPAWN_GROUND_TOP_MAX_M)
				footprint.collision_mask = 1
				check(enemy.get_world_3d().direct_space_state.intersect_shape(footprint, 1).is_empty(),
					"%s enlarged Orb has static-geometry clearance at its real spawn" % id)
			if kind.begins_with("interferer_"):
				var group := enemy.get_persistent_id().get_slice(":", 1)
				interferers_by_group[group] = int(interferers_by_group.get(group, 0)) + 1
		print("DENSITY ", id, " count=", placed.size(), " min_body_gap_m=", closest_gap)
		check(off_count == authored_off, "%s off-phase count %d matches declared unpowered count %d" % [id, off_count, authored_off])
		check(interferers_by_group.keys().size() == authored_interferer_boxes.size()
			and interferers_by_group.keys().all(func(key: Variant) -> bool: return authored_interferer_boxes.has(str(key).trim_prefix("box_").to_int()))
			and not interferers_by_group.values().any(func(n: int) -> bool: return n != 1),
			"interferer appears once per declaring box only: %s" % id)
		check(bomb_count == authored_bombs, "authored bomb count: %s = %d (declared %d)" % [id, bomb_count, authored_bombs])
		if i == 9:
			check(is_instance_valid(tower._channel_manager_encounter), "room 09 keeps its optional NPC")
		if tower._room_spawn_blocked.has(id) or spawned.is_empty():
			continue
		# Kill through the real damage/death path, including any delayed death accounting.
		for enemy: Enemy3D in spawned:
			if is_instance_valid(enemy):
				enemy.take_damage(enemy.max_hp * 10)
		# Death warnings tick on process delta, which can lag the physics clock
		# in a headless fixture when several physics steps run per process frame.
		var elapsed := 0.0
		var clear_deadline := Time.get_ticks_msec() + 12000
		while not room.cleared and elapsed < 4.0 and Time.get_ticks_msec() < clear_deadline:
			await get_tree().process_frame
			elapsed += tower.get_process_delta_time()
		check(room.cleared and not tower._room_has_pending_combat(room), "real kills settle room: %s (alive=%d, pending=%d)" % [id, int(tower._alive_by_room.get(id, 0)), tower._reserved_spawn_count(id)])
		await get_tree().process_frame # Clear rewards are queued with call_deferred.
		# 清房**不许**新增或移除箱子：箱子的生杀只归进房那一次掷骰。
		var chest_ledger := room.get_persistent_detail_state("treasure_chests") as Dictionary
		check(
			_chest_count_in(room) == entry_chest_count
			and chest_ledger.has("drop_%s" % id) == entry_chest_present,
			"clearing must not add or drop a chest: %s" % id
		)
		var opened := tower.try_open_room_door(next_id)
		check(opened, "clear unlocks next door: %s" % id)
		if opened:
			# Open requests resolve asynchronously. Do not teleport into the next
			# room while the previous door still owns the streaming handoff.
			var edge := tower._edge_key(id, next_id)
			var deadline := Time.get_ticks_msec() + 5000
			while tower._pending_room_door_open_edges.has(edge) and Time.get_ticks_msec() < deadline:
				await get_tree().process_frame
			check(tower._open_edges.get(edge, false) and not tower._pending_room_door_open_edges.has(edge), "door handoff finishes before crossing: %s" % id)
		print("EXPEDITION00_ROOM ", id, " spawned=", spawned.size(), " cleared=", room.cleared, " bombs=", bomb_count)
	check(crt_seen.size() == CRT_KINDS.size(), "actual Expedition 00 rooms exercise all six formal CRT content IDs: %s" % str(crt_seen.keys()))
	await get_tree().process_frame
	check(is_instance_valid(tower._secret_branch), "secret branch remains in the scene")
	if is_instance_valid(tower._secret_branch):
		var branch_rooms: Dictionary = tower._secret_branch._branch_rooms
		check(not branch_rooms.is_empty(), "real secret rooms are present for lighting checks")
		for record: Dictionary in branch_rooms.values():
			var branch_room := record["room"] as DungeonRoom3D
			branch_room.ensure_detail_built()
			_verify_room_lighting(branch_room)
			_verify_retired_furnishings(branch_room)
	var probe := DungeonRoom3D.new()
	probe.room_id = "secret_0_0"
	tower._on_secret_branch_room_entered(probe, true)
	check(tower._current_room_id == probe.room_id and not tower._spawned_rooms.has(probe.room_id), "secret branch handles entry but skips combat")
	tower._secret_branch_room_ids.erase(probe.room_id)
	probe.free()

func _verify_bridge_roster_plan(placements: Array) -> void:
	var expected := {"melee_chaser": 110, "exploder": 2, "crt_lasher": 2, "crt_shooter": 2, "crt_orb": 1}
	var expected_crt_by_box := {5: "crt_lasher", 10: "crt_orb", 11: "crt_lasher", 15: "crt_shooter", 20: "crt_shooter"}
	var expected_box_counts := [4, 4, 4, 4, 4, 4, 4, 6, 3, 4, 1, 6, 4, 3, 6, 4, 4, 6, 6, 4, 4, 4, 4, 6, 4, 4, 6]
	var box_counts: Array[int] = []
	var totals := {}
	var crt_by_box := {}
	for i in placements.size():
		var box: Dictionary = placements[i]
		var bonus := int(box.get("count_bonus", 0))
		var box_count := 0
		for entry: Dictionary in box.get("spawn_overrides", []):
			var kind := str(entry.get("type", ""))
			var count: Variant = entry.get("count")
			check(expected.has(kind) and (count is int or count is float), "05 uses an explicit kind and fixed count in box %d" % i)
			if not (count is int or count is float):
				continue
			var effective := int(count) * int(box.get("count_multiplier", 1)) + bonus
			bonus = 0
			box_count += effective
			totals[kind] = int(totals.get(kind, 0)) + effective
			if kind.begins_with("crt_"):
				check(effective == 1 and not crt_by_box.has(i) and entry.get("crt_start_powered", false), "05 keeps one powered CRT in bridge box %d" % i)
				crt_by_box[i] = kind
		box_counts.append(box_count)
	check(totals == expected, "05 declares 117 actors including two shoulder bombers: %s" % str(totals))
	check(crt_by_box == expected_crt_by_box, "05 spreads its five CRTs across the assigned bridge boxes: %s" % str(crt_by_box))
	check(box_counts == expected_box_counts, "05 has 28 at entry, 53 along the bridge and 36 at exit: %s" % str(box_counts))


func _verify_room_lighting(room: DungeonRoom3D, starts_on := false) -> void:
	var id := room.room_id
	var ceiling := room._central_light
	var switches := room._all_room_light_switches()
	check(room.room_ceiling_light_only and is_instance_valid(ceiling) and not switches.is_empty(), "single-ceiling policy has a fixture and switch: %s" % id)
	if not is_instance_valid(ceiling) or switches.is_empty():
		return
	check(room.is_room_light_on() == starts_on and ceiling.is_light_enabled() == starts_on, "ceiling default %s: %s" % [starts_on, id])
	var art := room._authored_static_layout_root()
	if art != null and art.get_node_or_null("RoomCeilingLight") is WastelandLight3D:
		check(ceiling == art.get_node("RoomCeilingLight"), "original upper fixture is the bound light: %s" % id)
		if room.has_meta("room_ceiling_bottom_m") and ceiling.fixture_style == "ceiling":
			var emitter := ceiling.get_node("LampLight") as OmniLight3D
			check(art.to_local(emitter.global_position).y < float(room.get_meta("room_ceiling_bottom_m")), "emitter below roof: %s" % id)
	if art != null and art.has_meta("shared_layout_source"):
		check(art.is_ancestor_of(ceiling) and ceiling.get_parent().get_parent() == art
			and str(ceiling.get_parent().get_meta("room_id", "")) == str(art.get_meta("authored_layout_room_id", "")),
			"switch uses the borrowed room's top fixture, not a generated duplicate: %s" % id)
	if id == "start":
		var fill := art.get_node_or_null("中央冷色主灯") as Light3D if art != null else null
		check(fill != null and is_equal_approx(fill.light_energy, 5.137) and fill.visible, "safety room keeps authored native fill")
	if id == "room_02":
		var additional := art.get_node_or_null("RoomCeilingLight/RoomCeilingLight") as WastelandLight3D if art != null else null
		check(additional != null and not additional.is_light_enabled(), "02's same-named nested fixture keeps authored off state")
	var fixture_states := {}
	for lamp in room._collect_wasteland_lights(room):
		if lamp != ceiling:
			fixture_states[lamp] = lamp.is_light_enabled()
	var native_states := {}
	for lamp: Light3D in room._supplemental_room_lights:
		native_states[lamp] = [lamp.light_energy, lamp.visible, lamp.shadow_enabled]
	for wall_switch in switches:
		check(wall_switch.get_snapshot().get("controlled_light_count") == 1, "one lamp per switch: %s" % id)
		for expected in [not starts_on, starts_on]:
			check(wall_switch.toggle_light() and ceiling.is_light_enabled() == expected and room.is_room_light_on() == expected, "wall switch flips only the ceiling: %s" % id)
			for lamp: WastelandLight3D in fixture_states:
				check(lamp.is_light_enabled() == fixture_states[lamp], "independent fixture unchanged: %s/%s" % [id, lamp.name])
			for lamp: Light3D in native_states:
				check([lamp.light_energy, lamp.visible, lamp.shadow_enabled] == native_states[lamp], "authored native lamp unchanged: %s/%s" % [id, lamp.name])
		check(room.is_room_light_on() == starts_on, "default restored after switch test: %s" % id)
	print("EXPEDITION00_LIGHT ", id, " default_on=", starts_on, " switches=", switches.size(),
		" independent_fixtures=", fixture_states.size(), " independent_native_lights=", native_states.size())


## 本房当前在册的宝箱数量（含手摆箱）。2026-12-02 起箱子只由进房点位制产生，
## 清房前后数量必须一致。
##
## ⛔ 不要用 `get_nodes_in_group("treasure_chest_3d")` 统计：箱子节点是进房当帧新建的，
## `_ready` 还没跑，group 里查不到 —— 那一刻会数成 0，清房后数成 1，制造假红。
## 房间自己的账（`treasure_chests`）才是权威。
func _chest_count_in(room: DungeonRoom3D) -> int:
	return (room.get_persistent_detail_state("treasure_chests") as Dictionary).size()


func _authored_count(room: DungeonRoom3D) -> Vector2i:
	# `count_bonus` / `count_multiplier` 是放置层语义：倍率先乘、增量加在**首条非身份条目**上
	# （与 `Dungeon3D._collect_box_stage_entries` 同口径）。
	var result := Vector2i.ZERO
	for placement: Dictionary in room.spawn_placements:
		var multiplier := maxi(1, int(placement.get("count_multiplier", 1)))
		var bonus := maxi(0, int(placement.get("count_bonus", 0)))
		var bonus_used := false
		for entry: Dictionary in placement.get("spawn_overrides", []):
			var count: Variant = entry["count"]
			var low := int(count["min"]) if count is Dictionary else int(count)
			var high := int(count["max"]) if count is Dictionary else int(count)
			low *= multiplier
			high *= multiplier
			if bonus > 0 and not bonus_used:
				low += bonus
				high += bonus
				bonus_used = true
			result += Vector2i(low, high)
	return result


func _verify_finale(tower: TowerDescent3D, verify_floor97 := false, abort_after_victory := false) -> void:
	# This headless test jumps directly to the mechanical handoff. Do not start a
	# dialogue timeline whose actor is intentionally removed by the test.
	var chapter := tower.get_main_story_controller()
	if chapter != null:
		chapter.set_process(false)
		if verify_floor97:
			# 正式塔楼会逐帧同步 set_process；专项只跳过对白，不让它重新启动。
			chapter.process_mode = Node.PROCESS_MODE_DISABLED
	var room := tower.get_main_story_room("boss") as DungeonRoom3D
	check(room != null, "Boss room is available")
	if room == null:
		return
	room.ensure_shell_built()
	room.ensure_detail_built()
	_verify_room_lighting(room)
	var fight := tower._bind_platform_sentinel(room)
	check(fight != null, "Boss room retains the real platform controller")
	if fight == null:
		return
	check(not room.cleared and bool(tower._door_policy_for_edge("boss", "extraction").get("requires_clear")), "Boss still gates extraction")
	tower.player.global_position = fight.to_global(Vector3(0.0, 12.08, 64.0))
	tower.player.velocity = Vector3.ZERO
	tower._on_room_entered(room)
	await get_tree().physics_frame
	var monitor := tower.get_main_story_boss() as Enemy3D
	check(monitor != null and monitor.max_hp == 8000 and monitor.current_hp == 8000, "Monitor spawns at 8000 HP")
	check(bool(room.boss_reinforcement_plan.get("enabled", false)), "Boss retains reinforcements")
	check(fight.arm_health() == [2200, 2200, 2200, 2200], "all four arms keep their full HP")
	if verify_floor97:
		check(fight.stage == PlatformSentinelEncounter3D.Stage.DORMANT and not tower.is_room_boss_defeated("boss"), "正式第一阶段有显示器、未记胜利")
		_check_floor97_victory_locked("显示器第一阶段")
	if monitor != null:
		check(tower.try_handoff_boss_death(monitor) and fight.stage == PlatformSentinelEncounter3D.Stage.TAKEOVER and not room.cleared, "Monitor death hands off to takeover instead of clearing the room")
		monitor.queue_free()
	if verify_floor97:
		_check_floor97_victory_locked("显示器倒下，平台尚未展开")
	# Exercise the same platform runtime state machine, but skip timed dialogue in headless QA.
	fight._deploy()
	fight._arm_combat()
	if verify_floor97:
		check(fight.stage == PlatformSentinelEncounter3D.Stage.COMBAT, "四机械臂进入正式战斗阶段")
		_check_floor97_victory_locked("显示器倒下、机械臂仍在战斗")
	for arm in fight._arm_targets:
		arm.take_damage(PlatformSentinelEncounter3D.ARM_HP)
	check(fight.stage == PlatformSentinelEncounter3D.Stage.COLLAPSE and not room.cleared, "four arms down begins collapse; does not clear early")
	fight._clock = fight._collapse_finish()
	fight._tick_collapse()
	tower.player.global_position = fight.to_global(Vector3(0, 0.08, 0.9))
	var shutdown := {"interaction_id": "platform_core_shutdown"}
	if verify_floor97:
		_check_floor97_victory_locked("机械臂全灭，核心尚未停机")
		shutdown = fight.get_interaction_candidate(tower.player)
		check(shutdown.get("interaction_id") == "platform_core_shutdown", "最终核心提供真实停机候选")
		if not BaseManager.flush_runtime_checkpoint("floor97_qa_before_finale"):
			check(false, "核心停机前未能写入检查点")
			return
		BaseManager.force_save_failure_for_test = true
	check(fight.perform_interaction(tower.player, shutdown), "platform shutdown interaction remains usable")
	fight._tick_core(0.61)
	if verify_floor97:
		_check_floor97_victory_locked("核心停机后，回桥尚未完成")
	fight._tick_core(0.81)
	if verify_floor97:
		check(fight.stage == PlatformSentinelEncounter3D.Stage.WON and tower._first_boss_victory_needs_commit()
			and not BaseFacilityService.checkpoint_proves_first_boss(BaseManager.get_active_run_checkpoint())
			and BaseManager.has_runtime_checkpoint_provider(tower)
			and tower.status_label.text.contains("尚未保存"), "最终回桥立即尝试写盘；失败保留活跃行动、provider 和待重试事实")
		_check_floor97_victory_locked("最终胜利写盘失败")
	await get_tree().process_frame
	check(room.cleared and tower.is_room_boss_defeated("boss"), "final phase commits room victory")
	check(tower.try_open_room_door("extraction"), "Boss victory unlocks the real extraction door")
	var recorded := room.get_persistent_detail_state("treasure_chests").get("drop_boss", {}) as Dictionary
	var recorded_config := recorded.get("config", {}) as Dictionary
	var reward_delivered: bool = bool(recorded.get("spawned", false)) and str(recorded_config.get("chest_tier", "")) == "advanced"
	check(reward_delivered, "original advanced Boss reward is recorded at victory")
	var chest := room.find_chest_by_id("drop_boss")
	# The real door request and room streaming can replace the physical node while
	# the reward remains delivered. Wait only for a recorded reward's instance.
	for _frame in range(30):
		if not reward_delivered or chest != null:
			break
		await get_tree().physics_frame
		chest = room.find_chest_by_id("drop_boss")
	check(chest != null and chest.chest_tier == "advanced", "original advanced Boss reward remains a live chest")
	var beacon := tower._extraction as ExtractionBeacon3D
	check(beacon != null and not beacon.defense_encounter_enabled, "standard extraction is present without an ambush")
	if beacon != null:
		var extraction_room := beacon.get_parent() as DungeonRoom3D
		tower.player.global_position = beacon.global_position + Vector3.UP * 0.12
		tower.player.velocity = Vector3.ZERO
		tower._on_room_entered(extraction_room)
		_verify_room_lighting(extraction_room)
		_verify_retired_furnishings(extraction_room)
		await get_tree().physics_frame
		if verify_floor97:
			await _verify_floor97_settlement_retry(tower, beacon, abort_after_victory)
		else:
			check(beacon.force_start_for_test() and tower._extraction_encounter_instance_id.is_empty(), "real extraction start has no encounter queue")
			beacon.abort_extraction()


func _check_floor97_victory_locked(boundary: String) -> void:
	check(not BaseManager.has_completed_first_boss() and not _floor97_operations_available() and not _floor97_first_boss_is_saved(),
		"情报室仍锁定（内存与磁盘）: " + boundary)


func _verify_floor97_settlement_retry(tower: TowerDescent3D, beacon: ExtractionBeacon3D, abort_after_victory: bool) -> void:
	var actor := tower.player
	for _frame in range(3):
		await get_tree().physics_frame
	var beacon_candidate := beacon.get_interaction_candidate(actor)
	var started := not beacon_candidate.is_empty() and beacon.perform_interaction(actor, beacon_candidate)
	check(started and not beacon.locked and tower._extraction_encounter_instance_id.is_empty(), "最终阶段结束后可用真实撤离信标，无拦截遭遇")
	if not started or beacon.locked:
		return
	# 使用真实计时归零信号；写盘失败不能落回基地或吞掉第二次交互。
	beacon._process(beacon.duration)
	beacon_candidate = beacon.get_interaction_candidate(actor)
	check(not tower._completed and BaseManager.has_runtime_checkpoint_provider(tower)
		and tower._active_extraction_beacon == null and not tower.extraction_panel.visible and not actor.input_locked
		and not beacon_candidate.is_empty() and not bool(beacon.get_snapshot().get("active", true)),
		"胜利写盘故障下撤离退回待机，可重新交互且不提前结算")
	_check_floor97_victory_locked("故障下触发结算")
	print("F97_ENTRY_EXPECTED_FAILURE first_boss_victory_save")
	# run_completed 在结算落盘之后，但场景尚未销毁。
	var reports: Array[Dictionary] = []
	tower.run_completed.connect(func(success: bool, summary: Dictionary) -> void:
		reports.append({"success": success, "return_room_id": summary.get("return_room_id"), "saved": _floor97_first_boss_is_saved()}), CONNECT_ONE_SHOT)
	if abort_after_victory:
		if not await _confirm_floor97_abort(tower):
			return
	else:
		BaseManager.force_save_failure_for_test = false
		var restarted := not beacon_candidate.is_empty() and beacon.perform_interaction(actor, beacon_candidate)
		check(restarted, "恢复写盘后可重新启动同一信标")
		if not restarted:
			return
		beacon._process(beacon.duration)
	check(tower._completed and reports.size() == 1 and reports[0].get("success") == (not abort_after_victory)
		and reports[0].get("return_room_id") == "facility" and bool(reports[0].get("saved", false))
		and BaseManager.has_completed_first_boss() and _floor97_operations_available(),
		"正式边界重试后永久胜利已写盘，然后才完成本局结算")
	check(MainStoryProgress.key_state(BaseManager.get_main_story_snapshot(), MainStoryProgress.KEY_RARE_EARTH) == MainStoryProgress.STATE_NOT_ACQUIRED,
		"远征 00 不授予 01 的稀土钥匙")


func _confirm_floor97_abort(tower: TowerDescent3D) -> bool:
	var entry := tower.get_main_story_room("start") as DungeonRoom3D
	if entry == null:
		check(false, "主动退出缺少远征入口安全房")
		return false
	entry.ensure_shell_built()
	var actor := tower.player
	for binding in tower._get_configured_base_door_bindings():
		var door := binding.get("door") as RoomDoor3D
		if door == null or binding.get("mode") != "expedition_retreat":
			continue
		var inward := entry.global_position - door.global_position
		inward.y = 0.0
		_place_actor(actor, door.global_position + inward.normalized() * 1.6 + Vector3.UP * 0.12)
		tower._on_room_entered(entry)
		await get_tree().physics_frame
		var candidate := tower.get_interaction_candidate(actor)
		if candidate.get("mode") != "configured_expedition_retreat" or not tower.perform_interaction(actor, candidate):
			continue
		var confirm := tower._expedition_exit_overlay.find_child("ConfirmButton", true, false) as Button if is_instance_valid(tower._expedition_exit_overlay) else null
		check(confirm != null, "00 退出走实际撤退门及确认面板")
		if confirm == null:
			return false
		confirm.pressed.emit()
		check(not tower._completed and is_instance_valid(tower._expedition_exit_overlay)
			and BaseManager.has_runtime_checkpoint_provider(tower), "胜利写盘故障下主动退出仍可确认重试")
		_check_floor97_victory_locked("故障下确认主动退出")
		if tower._completed:
			return false
		BaseManager.force_save_failure_for_test = false
		confirm.pressed.emit()
		return true
	check(false, "未命中实际撤退门的 E 交互")
	return false
