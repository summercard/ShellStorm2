extends Node

const EXPEDITION := preload("res://scenes/ExpeditionLevel99_3D.tscn")
const TOWER := preload("res://scenes/TowerDescent3D.tscn")
var _failures := 0


func _ready() -> void:
	call_deferred("_verify")


func _verify() -> void:
	if not OS.get_environment("SHELLSTORM_WEAPON_TALENT_ISOLATED") == "1":
		push_error("Run this verification with an isolated profile before Autoload starts.")
		get_tree().quit(2)
		return
	var expedition := EXPEDITION.instantiate() as TowerDescent3D
	expedition.test_mode = true
	add_child(expedition)
	await get_tree().process_frame
	expedition.set_process(false)
	expedition.player.set_physics_process(false)
	expedition.player.weapon_talents_enabled = true
	var pistol := ItemRegistry.get_instance().get_item("weapon_pistol")
	var rifle := ItemRegistry.get_instance().get_item("weapon_rifle")
	_assert(bool(expedition.player.equip_weapon_item_to_slot(pistol, 0).get("success")), "equip pistol")
	_assert(bool(expedition.player.equip_weapon_item_to_slot(rifle, 1).get("success")), "equip secondary rifle")
	expedition.player.switch_weapon_slot(0)
	var primary_id := expedition.player.get_equipped_weapon_instance_id_for_slot(0)
	var secondary_id := expedition.player.get_equipped_weapon_instance_id_for_slot(1)
	FateCardGameBridge.set_player(expedition.player)
	for tier in range(2):
		for _index in WeaponTalentTree.PER_TIER:
			var card := FateCardPresets.get_by_card_id("fate_bounce_bullet")
			card.set_orientation(FateCard.Orientation.REVERSED)
			var accepted := FateCardGameBridge.apply_card_instance(card)
			_assert(bool(accepted.get("success")), "apply original card")
		_assert(expedition.player.choose_weapon_talent(0, primary_id, "S" if tier == 0 else "S1M"), "choose form at five and first node at ten")
	var insured := ItemRegistry.get_instance().get_item("item_battery_s")
	insured["item_instance_id"] = "weapon_talent_return_insured"
	var insurance := expedition.get_insurance_module()
	_assert(insurance.insure_item_direct(insured), "arrange insurance")
	var inventory := expedition.get_inventory_module()
	var stale := expedition.player.get_equipped_weapon_item_for_slot(0)
	_assert(inventory.add_item(stale, 1) == 1, "carry a simulated stale duplicate")
	var combat_checkpoint := expedition.build_runtime_save_snapshot()
	_assert(BaseManager.set_active_run_checkpoint(combat_checkpoint, "weapon_talent_return_fixture"), "save original action")

	# Verify the actual failure branch including save refusal. The fixture is removed
	# before its delayed scene-change callback and the 99F scene is loaded below.
	expedition.test_mode = false
	BaseManager.force_save_failure_for_test = true
	expedition._finish_run(false)
	_assert(not expedition._completed and expedition.player.get_equipped_weapon_instance_id_for_slot(0) == primary_id, "save refusal leaves the action and gun intact")
	_assert(BaseManager.get_active_run_checkpoint().get("run_id") == combat_checkpoint.run_id, "failed save keeps previous checkpoint")
	BaseManager.force_save_failure_for_test = false
	expedition._finish_run(false)
	_assert(expedition._completed, "death commits successfully on retry")
	var saved := BaseManager.get_active_run_checkpoint()
	_assert(bool(saved.get(Dungeon3D.EQUIPPED_FIREARM_CARRY_KEY, false)) and str(saved.scope) == "base", "death writes a player-only return marker")
	for entry in BaseManager.get_rescue_cache():
		_assert(entry.get("item", {}).get("weapon_instance_id", "") not in [primary_id, secondary_id], "retained instances excluded from rescue")
	expedition.queue_free()
	await get_tree().process_frame
	BaseManager.load_base()
	GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_RUNTIME_RESTORE)
	var returned := TOWER.instantiate() as TowerDescent3D
	add_child(returned)
	for _frame in range(10):
		await get_tree().process_frame
	var resumed := returned.player.get_equipped_weapon_instance_for_slot(0)
	_assert(resumed != null and resumed.weapon_instance_id == primary_id, "actual base loads original primary")
	if resumed != null:
		_assert(resumed.get_fate_talent().get("nodes", []) == ["S1M"] and resumed.get_fate_talent().get("form") == "S"
			and int(resumed.get_fate_talent().get("card_count", 0)) == 10, "base loads exact form, branch and card progress")
		_assert(resumed.fate_upgrades.size() == 10 and resumed.fate_upgrades[0].orientation == "REVERSED"
			and int(resumed.fate_upgrades[0].effect_params_snapshot.get("bounce_count", 0)) == 1,
			"base preserves installed original cards and their effect parameters")
	_assert(returned.player.get_equipped_weapon_instance_id_for_slot(1) == secondary_id, "actual base loads original secondary")
	_assert(returned.get_insurance_module().get_used_slots() == 1 and BaseManager.get_pending_insurance_slots().is_empty(), "insurance and gun return coexist")
	BaseManager.unregister_runtime_checkpoint_provider(returned, false)
	var primary := returned.player.get_equipped_weapon_item_for_slot(0)
	var secondary := returned.player.get_equipped_weapon_item_for_slot(1)
	returned.queue_free()
	await get_tree().process_frame
	var retreat := EXPEDITION.instantiate() as TowerDescent3D
	retreat.test_mode = true
	add_child(retreat)
	await get_tree().process_frame
	retreat.player.equip_weapon_item_to_slot(primary, 0)
	retreat.player.equip_weapon_item_to_slot(secondary, 1)
	retreat._configure_character_progression()
	retreat._begin_character_run()
	retreat._record_character_experience("kill", "abort_fixture_enemy", "normal")
	retreat.test_mode = false
	retreat._confirm_expedition_exit()
	var abort_checkpoint := BaseManager.get_active_run_checkpoint()
	_assert(retreat._completed and abort_checkpoint.get(Dungeon3D.EQUIPPED_FIREARM_CARRY_KEY, false),
		"actual abandon command commits the ownership handoff")
	_assert(abort_checkpoint.equipped_weapon_items[0].weapon_instance_id == primary_id, "abandon marker retains primary identity")
	_assert(abort_checkpoint.equipped_weapon_items[1].weapon_instance_id == secondary_id, "abandon marker retains secondary identity")
	_assert(abort_checkpoint.equipped_weapon_items[0].fate_talent.nodes == ["S1M"], "abandon marker retains the selected route")
	_assert(int(BaseManager.get_character_progression_snapshot().value.total_xp) == 0, "actual abandon leaves pending XP unbanked")
	retreat.queue_free()
	await get_tree().process_frame
	print("WEAPON_TALENT_RETURN failures=%d" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _assert(value: bool, message: String) -> void:
	if not value:
		_failures += 1
		push_error("WEAPON_TALENT_RETURN_ASSERT: " + message)
