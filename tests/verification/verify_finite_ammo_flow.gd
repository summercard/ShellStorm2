extends Node

## 有限备弹 / HUD 口径验收（2026-12-03 起改为「备弹跟枪」）。
##
## 旧口径（背包里的 `item_ammo_pack`）已退役；本用例保留原名，钉三件事：
##   ① 战局 HUD 布局与 50% 透明度契约不变；
##   ② 有限备弹的枪换弹只扣自己的备弹，HUD 的 `N备弹` 必须跟着这把枪走；
##   ③ 备弹耗尽后拒绝换弹；切枪来回不重置备弹；怪物不再掉通用弹药。
##
## 判据：`FINITE_AMMO_FLOW_OK`。

const DUNGEON_SCENE: PackedScene = preload("res://scenes/Dungeon3D.tscn")
const RUNTIME_REWARD_COORDINATOR := preload("res://src/rewards/RuntimeRewardCoordinator.gd")


func _ready() -> void:
	var failures: Array[String] = []
	var dungeon := DUNGEON_SCENE.instantiate() as Dungeon3D
	dungeon.test_mode = true
	dungeon.run_seed_override = 8312026
	add_child(dungeon)
	await get_tree().process_frame
	await get_tree().physics_frame
	if BaseManager.get_vault_capacity() < 20:
		failures.append("base vault capacity is still below twenty slots")

	var hud := dungeon.get_node("HUD/ReferenceCombatHUD") as Control
	var info_panel := hud.get_node("CurrentInfoPanel") as PanelContainer
	var weapon_panel := hud.get_node("CurrentWeaponPanel") as PanelContainer
	var quick_panel := hud.get_node("QuickItemHUD_0") as PanelContainer
	if info_panel.position.x > 20.0 or info_panel.position.y < 290.0:
		failures.append("current-info HUD was not moved below the left objective region")
	if weapon_panel.size.x > 312.0 or weapon_panel.size.y > 59.0 or weapon_panel.size.x < 250.0 or weapon_panel.size.y < 44.0:
		failures.append("weapon HUD was not reduced to approximately sixty percent: %s" % weapon_panel.size)
	if quick_panel.size.x > 50.0 or quick_panel.size.y > 48.0:
		failures.append("quick-item HUD was not reduced with the weapon HUD")
	for panel in [info_panel, weapon_panel, quick_panel]:
		var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
		if style == null or style.bg_color.a > 0.51:
			failures.append("gameplay HUD panel background exceeds the fifty-percent alpha contract")
			break

	# 出厂枪是备弹无限的豌豆手枪 ⇒ 规则样本换步枪。
	if not bool(dungeon.player.weapon.get("infinite_reserve_ammo")):
		failures.append("出场手枪应为无限备弹（2026-11-09 业主口径，2026-12-03 确认保留）")
	var finite_gun := ItemRegistry.get_instance().get_item("weapon_rifle")
	var equip_finite := dungeon.player.equip_weapon_item_to_slot(finite_gun, 0)
	if not bool(equip_finite.get("success", false)):
		failures.append("cannot equip rifle for the finite-reserve reload check")
	else:
		var weapon := dungeon.player.weapon
		await get_tree().process_frame
		if weapon.reserve_ammo != 180 or weapon.reserve_ammo_max != 180:
			failures.append("rifle reserve is %d/%d, expected 180/180" % [weapon.reserve_ammo, weapon.reserve_ammo_max])
		# 换弹只扣自己的备弹
		var before := maxi(0, weapon.magazine_size - 8)
		weapon.current_ammo = before
		weapon.call("cancel_reload")
		weapon.set("_reload_remaining", 0.0)
		if not dungeon.player.request_reload():
			failures.append("finite reload refused despite reserve ammo")
		else:
			weapon.call("_finish_reload")
			if weapon.current_ammo != weapon.magazine_size:
				failures.append("reload did not fill the magazine from the gun's own reserve")
			if weapon.reserve_ammo != 180 - 8:
				failures.append("reload consumed %d reserve, expected 8" % (180 - weapon.reserve_ammo))
			await get_tree().process_frame
			if dungeon.ammo_label == null or not dungeon.ammo_label.text.ends_with("· %d备弹" % weapon.reserve_ammo):
				failures.append(
					"weapon HUD did not show the gun's own reserve: %s"
					% ("<null>" if dungeon.ammo_label == null else dungeon.ammo_label.text)
				)
		# 空备弹拒绝
		weapon.set_reserve_ammo(0)
		weapon.current_ammo = 0
		weapon.call("cancel_reload")
		weapon.set("_reload_remaining", 0.0)
		if dungeon.player.request_reload():
			failures.append("reload started with an empty reserve")

	# 主副武器各自保存弹匣与备弹。直接发出弹量事件等价于一次真实射击后的同步。
	var secondary := ItemRegistry.get_instance().get_item("weapon_shotgun")
	var equip_result := dungeon.player.equip_weapon_item_to_slot(secondary, 1)
	if not bool(equip_result.get("success", false)):
		failures.append("cannot equip secondary weapon for magazine persistence check")
	else:
		var primary_ammo := maxi(0, dungeon.player.weapon.magazine_size - 3)
		dungeon.player.weapon.current_ammo = primary_ammo
		dungeon.player.weapon.ammo_changed.emit(primary_ammo, dungeon.player.weapon.magazine_size)
		dungeon.player.weapon.set_reserve_ammo(77)
		if not bool(dungeon.player.switch_weapon_slot(1).get("success", false)):
			failures.append("cannot switch to secondary weapon")
		elif not bool(dungeon.player.switch_weapon_slot(0).get("success", false)):
			failures.append("cannot switch back to primary weapon")
		elif dungeon.player.weapon.current_ammo != primary_ammo:
			failures.append("switching away and back refilled the primary magazine")
		elif dungeon.player.weapon.reserve_ammo != 77:
			failures.append("switching away and back reset the primary reserve")

	var rewards := RUNTIME_REWARD_COORDINATOR.new()
	rewards.configure(8312026)
	var elite_drops := rewards.resolve_kill({}, {
		"enemy_type": "melee_chaser",
		"floor": 2,
		"loot_table": "loot_floor_1_2",
		"is_elite": true,
	}, "finite_ammo_elite").get("grants", []) as Array
	for grant in elite_drops:
		if str(grant.get("item_id", "")) == "item_ammo_pack":
			failures.append("elite enemy still drops retired universal ammo")

	dungeon.queue_free()
	await get_tree().process_frame
	if failures.is_empty():
		print("FINITE_AMMO_FLOW_OK: reserve follows the gun, reload consumes its own pool, empty reserve blocks reload, magazines and reserve persist across swaps, enemies no longer drop universal ammo")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)
