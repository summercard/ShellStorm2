class_name BaseFacilityService
extends RefCounted
## 无场景依赖的基地设施查询与命令规划。持久化仍由 BaseManager 统一提交。

const FacilityCatalog = preload("res://src/base/BaseFacilityCatalog.gd")
const EnergyService = preload("res://src/base/BaseEnergyService.gd")
const StoryProgress = preload("res://src/narrative/MainStoryProgress.gd")


## 首战永久事实来自原 boss_defeated 字段。老档已领/安装数据库首把钥匙也证明了最终胜利，
## 不以总击杀、撤离次数、教程结束或普通地图权限推断首战已完成。
static func is_mission_operations_unlocked(data: BaseData) -> bool:
	return data != null and (data.boss_defeated or StoryProgress.key_state(data.main_story, StoryProgress.KEY_RARE_EARTH) != StoryProgress.STATE_NOT_ACQUIRED)


## 00 与原数据库主线的最终首领房记录；第一阶段切换不会登记 boss_defeated。
## 只有关卡目录明确授权的地图能产出此永久事实，测试99和普通房间清理不能开情报室。
static func checkpoint_proves_first_boss(snapshot: Dictionary) -> bool:
	if not RunPersistenceService.supports_runtime_snapshot(snapshot) or str(snapshot.get("scope", "")) != "combat":
		return false
	var level := GameDesignConfig.expedition_level(str(snapshot.get("runtime_map_id", "")))
	if not bool(level.get("unlocks_mission_operations_on_boss_victory", false)):
		return false
	var boss := RunPersistenceService.read_segment_runtime_state(snapshot).get("boss", {}) as Dictionary
	return bool(boss.get("boss_defeated", false)) and bool(boss.get("cleared", false))


static func get_snapshot(facility_id: String, data: BaseData) -> Dictionary:
	var snapshot := FacilityCatalog.get_definition(facility_id)
	if snapshot.is_empty():
		return {
			"facility_id": facility_id,
			"available": false,
			"availability_reason": "未知设施",
			"summary": "配置缺失",
			"attention": true,
		}
	if data == null:
		snapshot.merge({
			"available": false,
			"availability_reason": "基地存档尚未就绪",
			"level": 0,
			"summary": "数据未就绪",
			"attention": true,
		}, true)
		return snapshot

	var level_property := str(snapshot.get("level_property", ""))
	var level := int(data.get(level_property)) if not level_property.is_empty() else 0
	snapshot["available"] = true
	snapshot["availability_reason"] = ""
	snapshot["level"] = level
	snapshot["attention"] = false
	# 世界空间提示牌的屏蔽开关，缺省 false。语义见 `mission_operations` 分支与
	# `BaseFacility3D.apply_snapshot()`：只有"进度未达成"这类长期状态才置位。
	snapshot["prompt_suppressed"] = false

	match facility_id:
		"mission_operations":
			snapshot["summary"] = "中央全息平台 · 远征情报"
			if not is_mission_operations_unlocked(data):
				snapshot["available"] = false
				snapshot["availability_reason"] = "远征情报室已锁定 · 击败首个Boss后开启"
				# 2026-12-10 业主指令：这条锁定原因**不上世界空间提示牌**。
				# 原文案压在中央全息平台正上方、横穿画面中央（业主截了图）。
				# 用结构化字段而不是让渲染层按字符串匹配：原因文字将来可以随便改，
				# 屏蔽语义不会跟着失效。仅"进度未达成"这类长期状态置位；
				# 断电/存档未就绪这类运行态提示仍然照常上屏（见下方总电源分支）。
				snapshot["prompt_suppressed"] = true
				snapshot["summary"] = "尚未完成首次首领挑战"
				snapshot["attention"] = true
		"training_range":
			snapshot["summary"] = "全武器测试 · 不保存"
		"weapon_workshop":
			snapshot["summary"] = "蓝图 %d/%d/%d · Lv.%d" % [
				data.blueprint_gunbody_tier,
				data.blueprint_bullet_tier,
				data.blueprint_attachment_tier,
				level,
			]
		"vault":
			var capacity := 2 + data.vault_level
			snapshot["summary"] = "仓储 %d/%d · 带入 %d" % [
				data.vault_items.size(), capacity, data.pending_loadout_items.size()
			]
			snapshot["attention"] = not data.extraction_loot.is_empty()
		"monster_archive":
			snapshot["summary"] = "精英档案 · Lv.%d" % level
		"weapon_forge":
			# 不写配方条数：那个数字的真源在 `SynthesisCatalog.RECIPES`，
			# 在这里抄一份就会在改配方时悄悄过期。读的是"能做什么"，不是"有多少条"。
			snapshot["summary"] = "炼金合成 · 武器与材料换枪"
		"fate_collection":
			snapshot["summary"] = "48张牌 · 正/逆位"
		"base_vending":
			var vending_capacity := 2 + data.vault_level
			snapshot["summary"] = "6类常备货（含电池）· 仓储 %d/%d" % [
				data.vault_items.size(), vending_capacity
			]
			snapshot["attention"] = data.vault_items.size() >= vending_capacity
		"base_recovery":
			var energy := EnergyService.get_snapshot(
				data, data.world_time_elapsed_game_seconds
			)
			snapshot["summary"] = "基地电量 %.0f/%.0f · +%.0f/游戏时" % [
				float(energy.get("current", 0.0)),
				float(energy.get("capacity", 100.0)),
				float(energy.get("regen_per_game_hour", 0.0)),
			]
			snapshot["attention"] = float(energy.get("ratio", 0.0)) <= 0.25
		"avatar_wardrobe":
			snapshot["summary"] = "6类外观组件 · 每类至少3款"
			snapshot["attention"] = false
		_:
			snapshot["summary"] = str(snapshot.get("description", "设施可用"))
	if facility_id in ["mission_operations", "weapon_workshop", "weapon_forge", "monster_archive", "base_vending", "base_recovery"] and not data.base_generator_enabled:
		snapshot["available"] = false
		snapshot["availability_reason"] = "基地断电，请启动100层天台发电机"
		# 断电优先于"进度未达成"：这是玩家当场能处理的问题，必须提示。
		snapshot["prompt_suppressed"] = false
		snapshot["summary"] = "总电源已关闭"
		snapshot["attention"] = true
	return snapshot


static func get_all_snapshots(data: BaseData) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for definition in FacilityCatalog.all_definitions():
		result.append(get_snapshot(str(definition.get("facility_id", "")), data))
	return result


static func apply_upgrade(facility_id: String, data: BaseData, upgrade_cost: int) -> Dictionary:
	var definition := FacilityCatalog.get_definition(facility_id)
	if definition.is_empty():
		return {"success": false, "reason": "未知设施"}
	var level_property := str(definition.get("level_property", ""))
	if level_property.is_empty():
		return {"success": false, "reason": "该设施没有等级升级"}
	if upgrade_cost <= 0:
		return {"success": false, "reason": "升级费用配置无效"}
	if data.extraction_points < upgrade_cost:
		return {"success": false, "reason": "金币不足"}

	var old_level := int(data.get(level_property))
	var old_points := data.extraction_points
	data.extraction_points -= upgrade_cost
	data.set(level_property, old_level + 1)
	return {
		"success": true,
		"facility_id": facility_id,
		"level_property": level_property,
		"old_level": old_level,
		"new_level": old_level + 1,
		"old_points": old_points,
		"new_points": data.extraction_points,
		"cost": upgrade_cost,
	}


static func rollback_upgrade(result: Dictionary, data: BaseData) -> void:
	if not bool(result.get("success", false)) or data == null:
		return
	data.extraction_points = int(result.get("old_points", data.extraction_points))
	var level_property := str(result.get("level_property", ""))
	if not level_property.is_empty():
		data.set(level_property, int(result.get("old_level", 0)))
