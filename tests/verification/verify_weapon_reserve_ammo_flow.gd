extends Node
## 备弹跟枪专项验收（2026-12-03）。
##
## 业主口径：每把枪备弹固定 = 6 个满弹匣、跟枪绑定不进背包；回 99F 主基地补满；
## 局内没有通用弹药可捡；掉落的地面通用弹药全部去掉。
##
## 本用例钉五层：
##   ① 内容层：九把远程枪 `reserve_ammo == 6 × magazine_size`，手枪唯一无限；
##   ② 交易层：换弹从**这把枪自己**的备弹扣，扣的是缺口而不是 1 发；
##   ③ 空备弹：拒绝换弹且不产生负数；
##   ④ 持久化：切枪来回后备弹不被重置；
##   ⑤ 补给与掉落：回基地补给只补备弹不补弹匣；奖励链不再产 `item_ammo_pack`。
##
## 判据：`WEAPON_RESERVE_AMMO_OK` 行 + 失败计数（不看裸退出码）。

const DUNGEON_SCENE: PackedScene = preload("res://scenes/Dungeon3D.tscn")
const RUNTIME_REWARD_COORDINATOR := preload("res://src/rewards/RuntimeRewardCoordinator.gd")

const RIFLE_CONTENT_ID := "weapon_rifle"
const SHOTGUN_CONTENT_ID := "weapon_shotgun"
const RIFLE_RESERVE := 180
const RIFLE_MAGAZINE := 30
const SHOTGUN_RESERVE := 12

var _failures: Array[String] = []
var _samples := 0


func _ready() -> void:
	var dungeon := DUNGEON_SCENE.instantiate() as Dungeon3D
	dungeon.test_mode = true
	dungeon.run_seed_override = 20261203
	add_child(dungeon)
	await get_tree().process_frame
	await get_tree().physics_frame

	_check_content_table()
	await _check_reload_consumes_own_reserve(dungeon)
	await _check_empty_reserve_refuses(dungeon)
	await _check_reserve_survives_swap(dungeon)
	await _check_base_refill(dungeon)
	_check_no_ammo_in_rewards()
	_check_item_retired()

	dungeon.queue_free()
	await get_tree().process_frame
	_report()


func _expect(condition: bool, message: String) -> void:
	_samples += 1
	if not condition:
		_failures.append(message)


func _check_content_table() -> void:
	var expected := {
		"bp_pistol": 120, "bp_shotgun": 12, "bp_rifle": 180,
		"bp_machinegun": 360, "bp_sprinkler": 600, "bp_starter_rifle": 180,
		"bp_sniper": 30, "bp_launcher": 18, "bp_charge": 24,
	}
	for assembly_id in expected.keys():
		var node := BlueprintRegistry.create_assembly_node(assembly_id)
		if node == null:
			_failures.append("%s 造不出装配节点" % assembly_id)
			continue
		var stats := node.get_computed_stats()
		var magazine := int(stats.get("magazine_size", 0))
		var reserve := int(stats.get("reserve_ammo", -1))
		_expect(
			reserve == expected[assembly_id] and reserve == magazine * 6,
			"%s reserve=%d，期望 6 匣 = %d" % [assembly_id, reserve, magazine * 6]
		)
		var infinite := bool(stats.get("infinite_reserve_ammo", false))
		_expect(
			infinite == (assembly_id == "bp_pistol"),
			"%s infinite_reserve_ammo=%s（只有手枪应为 true）" % [assembly_id, infinite]
		)
		node.free()


func _equip(dungeon: Dungeon3D, content_id: String, slot: int) -> bool:
	var item := ItemRegistry.get_instance().get_item(content_id)
	var result := dungeon.player.equip_weapon_item_to_slot(item, slot)
	if not bool(result.get("success", false)):
		_failures.append("装备 %s 到槽 %d 失败：%s" % [content_id, slot, str(result)])
		return false
	return true


func _check_reload_consumes_own_reserve(dungeon: Dungeon3D) -> void:
	if not _equip(dungeon, RIFLE_CONTENT_ID, 0):
		return
	await get_tree().process_frame
	var weapon := dungeon.player.weapon
	_expect(weapon.reserve_ammo == RIFLE_RESERVE, "步枪初始备弹 %d，期望 %d" % [weapon.reserve_ammo, RIFLE_RESERVE])
	_expect(weapon.reserve_ammo_max == RIFLE_RESERVE, "步枪备弹上限 %d，期望 %d" % [weapon.reserve_ammo_max, RIFLE_RESERVE])
	weapon.current_ammo = 10
	weapon.call("cancel_reload")
	weapon.set("_reload_remaining", 0.0)
	_expect(weapon.request_reload(), "有备弹时步枪换弹被拒")
	weapon.call("_finish_reload")
	_expect(weapon.current_ammo == RIFLE_MAGAZINE, "换弹后弹匣 %d，期望 %d" % [weapon.current_ammo, RIFLE_MAGAZINE])
	_expect(
		weapon.reserve_ammo == RIFLE_RESERVE - (RIFLE_MAGAZINE - 10),
		"换弹后备弹 %d，期望 %d（只扣缺口）" % [weapon.reserve_ammo, RIFLE_RESERVE - (RIFLE_MAGAZINE - 10)]
	)
	# HUD 必须跟着这把枪的备弹走。
	await get_tree().process_frame
	if dungeon.ammo_label != null:
		_expect(
			dungeon.ammo_label.text.ends_with("· %d备弹" % weapon.reserve_ammo),
			"HUD 没有显示枪装备弹：%s" % dungeon.ammo_label.text
		)
	else:
		_failures.append("没有找到弹药 HUD 标签")


func _check_empty_reserve_refuses(dungeon: Dungeon3D) -> void:
	var weapon := dungeon.player.weapon
	weapon.set_reserve_ammo(0)
	weapon.current_ammo = 0
	weapon.call("cancel_reload")
	weapon.set("_reload_remaining", 0.0)
	_expect(not weapon.request_reload(), "备弹为 0 时仍然起换弹")
	_expect(weapon.reserve_ammo == 0, "被拒绝的换弹把备弹扣成了 %d" % weapon.reserve_ammo)


func _check_reserve_survives_swap(dungeon: Dungeon3D) -> void:
	if not _equip(dungeon, SHOTGUN_CONTENT_ID, 1):
		return
	await get_tree().process_frame
	dungeon.player.weapon.set_reserve_ammo(77)
	if not bool(dungeon.player.switch_weapon_slot(1).get("success", false)):
		_failures.append("切到副武器失败")
		return
	if not bool(dungeon.player.switch_weapon_slot(0).get("success", false)):
		_failures.append("切回主武器失败")
		return
	_expect(
		dungeon.player.weapon.reserve_ammo == 77,
		"切枪来回后备弹变成 %d，期望 77" % dungeon.player.weapon.reserve_ammo
	)


func _check_base_refill(dungeon: Dungeon3D) -> void:
	var weapon := dungeon.player.weapon
	weapon.set_reserve_ammo(0)
	weapon.current_ammo = 5
	var refilled := int(dungeon.player.refill_weapon_reserves())
	_expect(refilled >= 2, "回基地补给只补了 %d 把枪，期望主副两把都补" % refilled)
	_expect(weapon.reserve_ammo == RIFLE_RESERVE, "补给后备弹 %d，期望 %d" % [weapon.reserve_ammo, RIFLE_RESERVE])
	_expect(weapon.current_ammo == 5, "补给不该补弹匣，实际 %d，期望 5" % weapon.current_ammo)


func _check_no_ammo_in_rewards() -> void:
	var rewards := RUNTIME_REWARD_COORDINATOR.new()
	rewards.configure(20261203)
	for context in [
		{"enemy_type": "melee_chaser", "floor": 2, "loot_table": "loot_floor_1_2", "is_elite": true},
		{"enemy_type": "melee_chaser", "floor": 2, "loot_table": "loot_floor_1_2"},
	]:
		var grants := rewards.resolve_kill({}, context, "reserve_ammo_no_drop").get("grants", []) as Array
		for grant in grants:
			_expect(
				str(grant.get("item_id", "")) != "item_ammo_pack",
				"怪物掉落仍产出 item_ammo_pack：%s" % str(grant)
			)


func _check_item_retired() -> void:
	_expect(ItemRegistry.is_retired_item_id("item_ammo_pack"), "item_ammo_pack 没有进退役名单")
	_expect(ItemRegistry.get_instance().get_item("item_ammo_pack").is_empty(), "item_ammo_pack 仍有物品定义")


func _report() -> void:
	if _samples < 20:
		_failures.append("判据采样数只有 %d，低于防假绿下限 20" % _samples)
	if _failures.is_empty():
		print("WEAPON_RESERVE_AMMO_OK: 九把枪备弹 = 6 匣且手枪唯一无限；换弹只扣枪装备弹；空备弹拒绝；切枪保留；基地只补备弹；掉落链无通用弹药（samples=%d）" % _samples)
		get_tree().quit(0)
		return
	for failure in _failures:
		push_error(failure)
	print("WEAPON_RESERVE_AMMO_FAILED: %d 项失败 / samples=%d" % [_failures.size(), _samples])
	get_tree().quit(1)
