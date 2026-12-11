extends Node3D

const TALENT_RULES := preload("res://src/progression/domain/TalentRules.gd")
const CHARACTER_CATALOG := preload("res://src/progression/integration/CharacterProgressionCatalog.gd")

class Actor extends Node3D:
	var current_hp := 100
	var input_locked := false
	var aim_direction := Vector3.FORWARD
	func get_state_machine_state() -> String:
		return "idle"

class Target extends Node3D:
	var damage_taken := 0
	var last_attacker: Node3D
	func take_projectile_damage(amount: int, _critical: bool, _direction: Vector3, _tags: Array[String], _behavior: Dictionary, attacker: Node3D) -> void:
		damage_taken += amount
		last_attacker = attacker

var failures: Array[String] = []
var checks := 0
var _modal := false
var _at_base := false

func _ready() -> void:
	call_deferred("_run")

func _check(passed: bool, message: String) -> void:
	checks += 1
	if not passed:
		failures.append(message)
		push_error("SPECIAL_ITEMS_FAIL: " + message)

func _run() -> void:
	# The nonzero floor is deliberate: absolute-y=0 fallbacks must fail here.
	position.y = -1176.0
	_box(Vector3(0, -0.15, 0), Vector3(40, 0.3, 40))
	var actor := Actor.new()
	add_child(actor)
	var target := Target.new()
	add_child(target)
	target.add_to_group("enemy_3d")
	target.position = Vector3(0, 0, -8.0)
	var controller := SpecialItemController3D.new()
	actor.add_child(controller)
	controller.configure(actor, func() -> bool: return not _modal, func() -> bool: return _at_base)
	controller.set_physics_process(false)
	controller.world.set_physics_process(false)
	var world := controller.world
	await get_tree().physics_frame
	await get_tree().physics_frame
	var default_state := controller.get_snapshot()
	_check(default_state.skill_id == SpecialItemCatalog.GRENADE and default_state.remaining == 1 and default_state.max_uses == 1, "without inventory, default grenade starts full at one use")
	var choices := controller.get_skill_choices()
	var expected_choices := 0
	for definition: Dictionary in SpecialItemCatalog.definitions():
		if str(definition.unlock) != "weapon_talent":
			expected_choices += 1
	_check(choices.size() == expected_choices, "I 页列出全部已登记技能，未解锁枪械技能不出现")
	for choice: Dictionary in choices:
		_check(bool(choice.unlocked) != SpecialItemCatalog.is_character_ability(str(choice.skill_id)), "默认资格与技能类别相符：" + str(choice.skill_id))
	_verify_character_qualification()
	_check(controller.equip(SpecialItemCatalog.MOLOTOV).reason == "base_only", "loadout cannot change outside base")
	_at_base = true
	_check(controller.equip("invalid").reason == "invalid_skill", "foreign ID rejected")
	_check(bool(controller.equip(SpecialItemCatalog.GRENADE).duplicate), "selecting current grenade is idempotent")
	_at_base = false
	_modal = true
	_check(not bool(controller.request_use().success) and controller.get_snapshot().remaining == 1, "modal does not consume")
	_modal = false
	actor.input_locked = true
	_check(not bool(controller.request_use().success), "player lock rejects")
	actor.input_locked = false
	_check(bool(controller.request_use().success), "throw succeeds without an inventory")
	_check(controller.get_snapshot().remaining == 0, "exactly one use consumed")
	controller.cooldown_remaining = 0.0
	_check(controller.request_use().reason == "no_uses" and world.projectiles.size() == 1, "waiting does not refill")
	if world.projectiles.is_empty():
		get_tree().quit(1)
		return
	var initial_y: float = world.projectiles[0].node.global_position.y
	world.advance(0.24)
	_check(world.projectiles.size() == 1 and world.projectiles[0].node.global_position.y > initial_y + 0.2, "actual ballistic apex")
	world.advance(0.85)
	_check(world.projectiles.is_empty(), "grenade sweeps the actual floor")
	_check(target.damage_taken == 90 and target.last_attacker == actor, "grenade radius damage and attribution")
	_check(absf(actor.global_position.y + 1176.0) < 0.01, "nonzero floor retained")
	world.clear()
	await get_tree().process_frame
	controller.sync_base_presence(true)
	controller.sync_base_presence(false)
	for _projectile_index in SpecialItemWorld3D.MAX_PROJECTILES:
		world.projectiles.append({"definition": {"id": SpecialItemCatalog.GRENADE}})
	_check(controller.request_use().reason == "world_rejected" and controller.get_snapshot().remaining == 1, "a refused world launch does not spend the charge")
	world.projectiles.clear()
	var throw_wall := _box(Vector3(0, 1.1, -1.0), Vector3(5, 2.2, 0.12))
	target.damage_taken = 0
	target.position = Vector3(0, 0, -1.7)
	await get_tree().physics_frame
	await get_tree().physics_frame
	world.launch(SpecialItemCatalog.get_item(SpecialItemCatalog.GRENADE), actor, Vector3.FORWARD)
	world.advance(0.18)
	_check(world.projectiles.size() == 1 and world.projectiles[0].node.global_position.z > -0.9, "wall cancels travel without air detonation")
	world.advance(1.4)
	_check(world.projectiles.is_empty() and target.damage_taken == 0, "wall-blocked grenade lands without damaging through wall")
	world.clear()
	throw_wall.queue_free()
	await get_tree().physics_frame
	target.damage_taken = 0
	target.position = Vector3(0, 0, 1)
	world.add_fire(global_position, 2.4, 5.0, 6, actor)
	world.advance(4.99)
	_check(target.damage_taken == 54 and world.fires.size() == 1, "fire nine ticks before five seconds")
	world.advance(0.011)
	_check(target.damage_taken == 60, "fire ten ticks totals sixty damage")
	world.advance(0.1)
	_check(world.fires.is_empty() and target.damage_taken == 60, "fire expires at five seconds")
	world.clear()
	await get_tree().process_frame
	var wall := _box(Vector3(10, 1, 0.7), Vector3(5, 2, 0.2))
	target.position = Vector3(10, 0, 1.4)
	target.damage_taken = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	world.add_fire(to_global(Vector3(10, 0, 0)), 2.4, 5.0, 6, actor)
	world.advance(0.51)
	_check(target.damage_taken == 0, "solid wall blocks fire damage")
	target.position = Vector3(10, 12, 0)
	world.advance(0.5)
	_check(target.damage_taken == 0, "other floors take no damage")
	world.clear()
	wall.queue_free()
	await get_tree().physics_frame
	var start := to_global(Vector3(-8, 0, 0))
	for index in 4:
		_check(bool(world.deposit_oil(start + Vector3.RIGHT * index * 0.8, actor).success), "oil ground placement %d" % index)
	_check(bool(world.deposit_oil(start + Vector3(0, 0, 3), actor).success), "disconnected patch placement")
	world.add_fire(start, 0.1, 0.05, 6, actor)
	world.advance(0.033)
	_check(float(world.oil[0].burn_until) > 0.0 and float(world.oil[1].burn_until) < 0.0, "first ignition does not instantly flood the chain")
	_check(float(world.oil[0].burn_until) - world.clock > 4.9 and float(world.oil[0].burn_until) - world.clock <= 5.0, "ignited oil has an independently pinned five-second lifetime")
	world.advance(0.45)
	var times: Array[float] = []
	for index in 4:
		times.append(float(world.oil[index].burn_until) - 5.0)
	_check(times[0] < times[1] and times[1] < times[2] and times[2] < times[3], "connected oil ignites in order")
	_check(times[1] - times[0] >= 0.119, "spread delay has actual timing")
	_check(float(world.oil[4].burn_until) < 0.0, "disconnected oil stays unlit")
	world.advance(5.1)
	_check(world.oil.size() == 1, "each burning patch has five-second lifetime")
	world.ignite_bullet_segment(start + Vector3(0, 12, 2), start + Vector3(0, 12, 4))
	_check(float(world.oil[0].burn_until) < 0.0, "bullets on other floors cannot ignite oil")
	world.ignite_bullet_segment(start + Vector3(0, 0.7, 2), start + Vector3(0, 0.7, 4))
	_check(float(world.oil[0].burn_until) > world.clock, "ordinary bullet path ignites oil immediately")
	var oil_flames := world.oil[0].fire_visual as Array
	_check(oil_flames.size() == 1 and is_equal_approx((oil_flames[0] as VfxEffectBase3D).effect_size, 1.25), "small oil area uses one full-sized shared flame")
	world.clear()
	await get_tree().process_frame
	actor.position = Vector3(3, 0, 4)
	_at_base = true
	_check(bool(controller.equip(SpecialItemCatalog.GASOLINE).success), "base can equip gasoline without inventory")
	_at_base = false
	_check(bool(controller.request_use().success), "first gasoline deposit succeeds")
	_check(controller.get_snapshot().remaining == 24, "one patch consumes one of 25 uses")
	controller.cooldown_remaining = 0.0
	_check(not bool(controller.request_use().success) and controller.get_snapshot().remaining == 24, "standing still does not spend fuel")
	actor.position.x += 0.8
	_check(bool(controller.request_use().success) and controller.get_snapshot().remaining == 23, "walking leaves next connected patch")
	var saved := controller.export_state()
	controller.restore_state({})
	_check(controller.get_snapshot().skill_id == SpecialItemCatalog.GRENADE and controller.get_snapshot().remaining == 1, "missing legacy domain defaults to one grenade")
	controller.restore_state(saved)
	_check(controller.get_snapshot().skill_id == SpecialItemCatalog.GASOLINE and controller.get_snapshot().remaining == 23, "save roundtrip preserves skill and remaining allowance")
	controller.restore_state({"schema": SpecialItemController3D.LEGACY_SCHEMA, "item_id": SpecialItemCatalog.GASOLINE, "fuel_units": 19}, 6)
	_check(controller.get_snapshot().remaining == 19, "legacy open bottle takes priority over unopened stock")
	controller.restore_state({"schema": SpecialItemController3D.LEGACY_SCHEMA, "item_id": SpecialItemCatalog.GASOLINE}, 6)
	_check(controller.get_snapshot().remaining == 25, "legacy remaining sealed stock projects at most one bottle")
	controller.restore_state({"schema": SpecialItemController3D.LEGACY_SCHEMA, "item_id": SpecialItemCatalog.GRENADE}, 8)
	_check(controller.get_snapshot().remaining == 1, "legacy grenade stock is capped at one skill use")
	controller.restore_state({"schema": SpecialItemController3D.LEGACY_SCHEMA, "item_id": SpecialItemCatalog.GRENADE}, 0)
	_check(controller.get_snapshot().remaining == 0, "depleted legacy slot cannot farm a free throw")
	controller.restore_state({"schema": "unsupported", "skill_id": SpecialItemCatalog.GRENADE, "remaining": 99})
	_check(controller.get_snapshot().remaining == 0, "malformed skill state cannot refill a live run")
	controller.clear_world()
	_check(controller.get_snapshot().remaining == 0, "floor cleanup does not refill")
	controller.sync_base_presence(true)
	_check(controller.get_snapshot().remaining == 25, "confirmed base entry refills profile's selected skill")
	_at_base = true
	_check(bool(controller.equip(SpecialItemCatalog.MOLOTOV).success), "base equips molotov")
	_at_base = false
	actor.position = Vector3(0, 0, 0)
	_check(bool(controller.request_use().success), "molotov actual throw")
	world.advance(0.82)
	_check(world.fires.is_empty() and world.pending_fires.size() == 1, "molotov ground impact bursts before ignition")
	var impact_scene := VfxPool3D.create_unpooled(VfxPool3D.FX01_EXPLOSION)
	var impact_path := impact_scene.scene_file_path if is_instance_valid(impact_scene) else ""
	if is_instance_valid(impact_scene):
		impact_scene.free()
	var impact_seen := false
	for child: Node in world.get_children():
		if child is VfxEffectBase3D and not impact_path.is_empty() and child.scene_file_path == impact_path and child.visible:
			impact_seen = true
	_check(impact_seen, "molotov impact starts the currently registered shared explosion scene before ignition")
	world.advance(0.18)
	_check(world.fires.size() == 1 and float(world.fires[0].radius) == LampFirePatch3D.DEFAULT_RADIUS, "molotov impacts and creates configured fire field")
	_check(world.fires.size() == 1 and float(world.fires[0].until) - world.clock > 4.6 and float(world.fires[0].until) - world.clock <= 5.0, "molotov lifetime independently remains five seconds")
	_check((world.fires[0].visual as Array).size() == 5 and str((world.fires[0].visual[0] as Node).get_meta("asset_id", "")) == "VFX-FATE-FIRE-3D", "molotov shares the lamp flame prefab and composition")
	_check(is_equal_approx((world.fires[0].visual[0] as VfxEffectBase3D).effect_size, 1.25), "molotov and oil share the identical flame size")
	world.clear()
	await get_tree().process_frame
	# Purchase through the real save/transaction owner; repeated transaction is idempotent.
	_check(int(SpecialItemCatalog.get_item(SpecialItemCatalog.MOLOTOV).damage_per_tick) == 12, "molotov damage doubled to twelve per half second")
	_check(int(SpecialItemCatalog.get_item(SpecialItemCatalog.GASOLINE).damage_per_tick) == 16, "gasoline damage doubled to sixteen per half second")
	target.add_to_group("player_3d")
	target.position = Vector3(0, 0, 3)
	target.damage_taken = 0
	world.add_fire(target.global_position, 1.25, 5.0, 12, actor)
	world._damage_fire_tick()
	_check(target.damage_taken == 12, "player/enemy group overlap is deduplicated")
	world.clear()
	target.remove_from_group("player_3d")
	var manager := preload("res://src/base/BaseManager.gd").new()
	manager.save_path = "user://special_skill_selection_%s.json" % Time.get_ticks_usec()
	add_child(manager)
	var legacy_inventory := InventoryModule.new(40)
	manager.data.extraction_points = 1000
	for definition: Dictionary in SpecialItemCatalog.definitions():
		var skill := str(definition.id)
		var item := ItemRegistry.get_instance().get_item(skill)
		if definition.has("legacy_sell_price"):
			_check(not bool(item.get("base_shop_enabled", true)) and int(item.get("base_buy_price", -1)) == 0, "legacy entity cannot be bought " + skill)
			_check(BaseShopService.get_sell_price(item) == int(definition.legacy_sell_price), "legacy resale unchanged " + skill)
		else:
			_check(item.is_empty() and not SpecialItemCatalog.is_unlocked(skill), "weapon skill stays out of inventory and requires the node " + skill)
		var purchase: Dictionary = manager.purchase_base_shop_item_to_inventory(skill, legacy_inventory, "verify_special:" + skill)
		_check(not bool(purchase.get("success", false)) and legacy_inventory.get_item_count(skill) == 0 and manager.data.extraction_points == 1000, "purchase refusal changes neither inventory nor currency " + skill)
		if SpecialItemCatalog.is_character_ability(skill):
			_check(not definition.has("asset_id") and item.is_empty(), "角色技能没有模型或旧物资投影：" + skill)
			continue
		for role: StringName in [ItemModelFactory3D.MODEL_ROLE_PREVIEW, ItemModelFactory3D.MODEL_ROLE_GROUND]:
			var model := ItemModelFactory3D.create_model(definition, Color.WHITE, role)
			_check(str(model.get_meta("asset_id", "")) == str(definition.asset_id) and ItemModelFactory3D.count_mesh_instances(model) > 0, "stable model role " + skill + " " + str(role))
			model.free()
	var legacy_shelved := false
	var ordinary_sellable := false
	for item: Dictionary in ItemRegistry.get_instance().get_merchant_goods(2):
		legacy_shelved = legacy_shelved or SpecialItemCatalog.contains(str(item.id))
		ordinary_sellable = ordinary_sellable or str(item.id) == "item_health_potion"
	_check(not legacy_shelved and ordinary_sellable, "fresh run merchant stock omits only the compatibility supplies")
	_check(manager.get_special_skill_selection().is_empty(), "old profile requires no eager write")
	var fixture_actor := Actor.new()
	add_child(fixture_actor)
	var saved_controller := SpecialItemController3D.new()
	fixture_actor.add_child(saved_controller)
	saved_controller.configure(fixture_actor, Callable(), func() -> bool: return true, manager.get_special_skill_selection, manager.commit_special_skill_selection)
	manager.force_save_failure_for_test = true
	_check(saved_controller.equip(SpecialItemCatalog.MOLOTOV).reason == "save_failed" and saved_controller.get_snapshot().skill_id == SpecialItemCatalog.GRENADE and manager.get_special_skill_selection().is_empty(), "injected save failure changes neither memory nor file")
	_check(not FileAccess.file_exists(manager.save_path), "failed selection did not write")
	manager.force_save_failure_for_test = false
	_check(bool(saved_controller.equip(SpecialItemCatalog.MOLOTOV).success), "choice commits through save owner")
	manager.load_base()
	_check(manager.get_special_skill_selection() == SpecialItemCatalog.MOLOTOV and manager.data.extraction_points == 1000, "restart restores selection without altering economy")
	_check(manager.commit_special_skill_selection(SpecialItemCatalog.GASOLINE, "").reason == "revision_conflict", "stale choice cannot overwrite committed loadout")
	var hud := SpecialItemHUD.new()
	add_child(hud)
	hud.configure(saved_controller)
	_check(hud.get_ui_snapshot().skill_id == SpecialItemCatalog.MOLOTOV and hud.get_ui_snapshot().info == "1/1", "HUD subscribes to charges, not inventory")
	saved_controller.clear_world()
	manager.queue_free()
	for asset_id: StringName in [VfxPool3D.FX01_SPECIAL_FIRE, VfxPool3D.FX01_SPECIAL_OIL, VfxPool3D.FX01_SPECIAL_BLAST]:
		var effect := VfxPool3D.create_unpooled(asset_id)
		add_child(effect)
		_check(effect.find_children("*", "CollisionObject3D", true, false).is_empty(), "pure visual prefab " + str(asset_id))
		effect.activate(global_position, Color.WHITE, 1.2, {"duration": 0.2})
		effect._process(0.21)
		_check(not effect.visible, "effect retires " + str(asset_id))
	controller.clear_world()
	var audio := AudioManager.validate_runtime_assets()
	_check(int(audio.event_count) == 36 and bool(audio.mobile_safe), "legacy 36 audio assets remain mobile safe")
	var audio_requests := AudioManager.get_feedback_debug_snapshot().request_counts as Dictionary
	for cue in ["throw", "blast", "glass", "pour", "ignite", "fire_loop"]:
		var sound_set := AudioManager.get_sound_set("special_" + cue)
		_check(not sound_set.is_empty() and int(audio_requests.get("special_" + cue, 0)) > 0, "actual authored audio cue routed " + cue)
	await get_tree().process_frame
	_verify_character_ability_state()
	_verify_skill_tuning_source()
	_verify_skill_tuning_contract()
	if failures.is_empty():
		print("SPECIAL_ITEMS_SYSTEM_OK: %d checks" % checks)
	get_tree().quit(0 if failures.is_empty() else 1)

func _verify_character_qualification() -> void:
	var ids := SpecialItemCatalog.character_ability_ids()
	_check(ids.size() == 14 and "special_pulse_orb" in ids and "special_drive_boost" in ids and "special_echo_clone" not in ids, "只登记已接通的十四项角色动作，回声分身仍未启用")
	var actor := Actor.new()
	add_child(actor)
	var controller := SpecialItemController3D.new()
	actor.add_child(controller)
	var screen := SpecialItemCatalog.CHARACTER_EMERGENCY_SCREEN
	var cryo := SpecialItemCatalog.CHARACTER_CRYO_PULSE
	var weapon_skill := "special_talent_blast"
	var allow_equip := func() -> bool: return true
	var allow_any := func(_id: String) -> bool: return true
	controller.configure(actor, Callable(), allow_equip, Callable(), Callable(), allow_any)
	_check(controller.equip(screen).reason == "locked_skill" and controller.equip(weapon_skill).success, "枪械查询即使允许全部，也不能授予角色资格")
	var read_selection := func() -> String: return screen
	controller.configure(actor, Callable(), allow_equip, read_selection, Callable(), Callable(), allow_any)
	_check(controller.get_snapshot().skill_id == screen and controller.get_snapshot().remaining == 1, "冷装配直接读取已解锁的角色技能，不回退默认")
	_check(controller.equip(weapon_skill).reason == "locked_skill", "角色查询即使允许全部，也不能授予枪械资格")
	var before := controller.export_state()
	_check(controller.request_use().reason == "ability_unavailable" and controller.export_state() == before, "宿主未接入动作时不扣额也不发射实体")
	controller.restore_state({"schema": SpecialItemController3D.LEGACY_SCHEMA, "item_id": cryo, "fuel_units": 1}, 1)
	_check(controller.get_snapshot().skill_id == SpecialItemCatalog.GRENADE and controller.get_snapshot().remaining == 0, "旧实体存档不能折算成角色技能")
	controller.configure(actor, Callable(), allow_equip)
	controller.restore_state(before)
	_check(controller.get_snapshot().skill_id == SpecialItemCatalog.GRENADE and controller.get_snapshot().remaining == 0, "无角色资格的续档不能获得可施放额度")
	controller.world.queue_free()
	actor.queue_free()

func _verify_character_ability_state() -> void:
	var stub := AbilityStub.new()
	add_child(stub)
	var state := CharacterAbilityState3D.new()
	var shell: Dictionary = SpecialItemCatalog.get_item(SpecialItemCatalog.CHARACTER_RESERVE_SHELL)
	_check(state.apply_local(SpecialItemCatalog.CHARACTER_RESERVE_SHELL, shell, {}, stub).success and is_equal_approx(state.temp_hp, 25.0), "储能机壳按常态生命25%给临时槽")
	_check(state.absorb(40) == 25 and is_equal_approx(state.temp_hp, 0.0), "临时槽先承受合格伤害且不溢出")
	state.clear()
	var nanite: Dictionary = SpecialItemCatalog.get_item(SpecialItemCatalog.CHARACTER_NANITE_RETURN)
	state.apply_local(SpecialItemCatalog.CHARACTER_NANITE_RETURN, nanite, {}, stub)
	_check(state.note_damage_dealt(100) == 8 and state.note_damage_dealt(100) == 8 and state.note_damage_dealt(100) == 4 and state.note_damage_dealt(100) == 0, "回流协议按8%修复并守住20点单次预算")
	state.clear()
	var stasis: Dictionary = SpecialItemCatalog.get_item(SpecialItemCatalog.CHARACTER_STASIS_SHELL)
	stub.silenced = false
	state.apply_local(SpecialItemCatalog.CHARACTER_STASIS_SHELL, stasis, {}, stub)
	_check(state.is_stasis_active() and stub.silenced, "停机护体同时给出免疫窗口与攻击封锁")
	state.tick(3.1, stub)
	_check(not state.is_stasis_active(), "停机窗口自然结束")
	state.clear()
	var boost: Dictionary = SpecialItemCatalog.get_item(SpecialItemCatalog.CHARACTER_DRIVE_BOOST)
	state.apply_local(SpecialItemCatalog.CHARACTER_DRIVE_BOOST, boost, {}, stub)
	_check(is_equal_approx(state.move_speed_multiplier(), 1.3), "推进加速给出1.3倍地面移速")
	state.tick(5.1, stub)
	_check(is_equal_approx(state.move_speed_multiplier(), 1.0), "加速到期恢复原速")
	var mist: Dictionary = SpecialItemCatalog.get_item(SpecialItemCatalog.CHARACTER_PHASE_MIST)
	state.apply_local(SpecialItemCatalog.CHARACTER_PHASE_MIST, mist, {}, stub)
	_check(state.is_untargetable(), "相位迷雾让普通敌人无法选取目标")
	state.clear()
	_check(not state.is_untargetable() and is_zero_approx(state.temp_hp) and is_equal_approx(state.move_speed_multiplier(), 1.0), "清理后不残留任何技能状态")
	stub.queue_free()


func _verify_skill_tuning_source() -> void:
	var catalog = CHARACTER_CATALOG.read()
	_check(catalog != null and catalog.get_talents().size() == 156, "正式角色目录可读取并含 156 节点")
	if catalog == null:
		return
	var profile := {"allocations": {"talent_skill_drive_boost_uses": [{}, {}], "talent_skill_drive_boost_evolve_b": [{}]}}
	var tuning: Dictionary = TALENT_RULES.skill_tuning(profile, catalog, "special_drive_boost")
	_check(int(tuning.uses) == 2 and str(tuning.evolution) == "b", "储备扩充与机制选择按已购阶数汇总")
	var other: Dictionary = TALENT_RULES.skill_tuning(profile, catalog, "special_emergency_screen")
	_check(int(other.uses) == 0 and str(other.evolution).is_empty(), "其它技能不串用额度")


func _verify_skill_tuning_contract() -> void:
	var actor := Actor.new()
	add_child(actor)
	var controller := SpecialItemController3D.new()
	actor.add_child(controller)
	var skill := SpecialItemCatalog.CHARACTER_DRIVE_BOOST
	var tuned := {"uses": 2, "duration": 2.0, "mastery": 0.0, "evolution": ""}
	var handler_calls: Array = []
	controller.configure(actor, func() -> bool: return true, func() -> bool: return true,
		func() -> String: return skill, Callable(), Callable(),
		func(_id: String) -> bool: return true,
		func(_id: String, definition: Dictionary) -> Dictionary:
			handler_calls.append(definition)
			return {"success": true},
		Callable(), func(_id: String) -> Dictionary: return tuned)
	_check(controller.get_snapshot().max_uses == 3, "储备扩充把可用次数从1提到3")
	controller.cooldown_remaining = 0.0
	_check(controller.request_use().success and handler_calls.size() == 1 and is_equal_approx(float(handler_calls[0].duration), 7.0), "效能节点把本次持续时间加进技能参数")
	controller.world.queue_free()
	actor.queue_free()


class AbilityStub extends Node:
	var max_hp := 100
	var healed := 0
	var silenced := false

	func heal(amount: int) -> void:
		healed += amount

	func apply_silence(_duration: float) -> void:
		silenced = true


func _box(at: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body
