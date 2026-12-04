extends SceneTree
## 临时探针（2026-12-02）：验证房间点位刷箱的分布、稳定性与配置口径。
## 只读 ClearDropService，不建场景、不碰存档。用完即删。

const LEVELS := ["expedition_00", "expedition_01", "expedition_03"]
const ROOMS := ["room_01", "room_02", "room_03", "room_04", "room_05", "room_06", "room_07", "room_08"]
const SEEDS := 4000


func _initialize() -> void:
	var failures: Array[String] = []
	var service_script := load("res://src/game/ClearDropService.gd")
	for level_id in LEVELS:
		var raw := FileAccess.get_file_as_string("res://data/level_plans/%s/level_plan.json" % level_id)
		var plan: Dictionary = JSON.parse_string(raw)
		if plan.is_empty():
			failures.append("%s: level_plan 读取失败" % level_id)
			continue
		var service = service_script.new()
		var report: Dictionary = service.configure(plan.get("clear_drops", {}))
		if not bool(report.get("ok", false)) or not service.is_configured():
			failures.append("%s: configure 失败 %s" % [level_id, str(report.get("errors", []))])
			continue
		var total := 0
		var chests := 0
		var spots := [0, 0, 0, 0]
		var fate_offers := 0
		var kinds := {}
		for room_id in ROOMS:
			var room_total := 0
			var room_chests := 0
			for seed_value in range(SEEDS):
				var drop: Dictionary = service.roll_room_drop(room_id, "content", seed_value)
				total += 1
				room_total += 1
				var kind := str(drop.get("kind", ""))
				kinds[kind] = int(kinds.get(kind, 0)) + 1
				if kind == "spot_chest":
					chests += 1
					room_chests += 1
					var index := int(drop.get("spot_index", 0))
					spots[index] = int(spots[index]) + 1
					var chest: Dictionary = drop.get("chest", {})
					if float(chest.get("fate_card_chance", -1.0)) != 0.0:
						failures.append("%s/%s: fate_card_chance 非 0（%s）" % [level_id, room_id, str(chest.get("fate_card_chance"))])
				if bool(drop.get("clear_fate_offer", false)):
					fate_offers += 1
			# 远征01 room_02 是刻意锁 1.0 的首枪保底房，其它房按 0.33 判。
			var expected := 1.0 if (level_id == "expedition_01" and room_id == "room_02") else 0.33
			var room_ratio := float(room_chests) / float(maxi(1, room_total))
			if absf(room_ratio - expected) > 0.02:
				failures.append("%s/%s: 出箱率 %.4f 偏离 %.2f" % [level_id, room_id, room_ratio, expected])
		var ratio := float(chests) / float(maxi(1, total))
		print("%s ratio=%.4f fate=%.4f kinds=%s spots=%s" % [level_id, ratio, float(fate_offers) / float(maxi(1, total)), str(kinds), str(spots)])
		if int(kinds.get("item", 0)) > 0:
			failures.append("%s: 仍出现已退役的 item 分支" % level_id)
		for index in range(3):
			var share := float(spots[index]) / float(maxi(1, chests))
			if absf(share - 1.0 / 3.0) > 0.02:
				failures.append("%s: 点位 %d 占比 %.4f 偏离 1/3" % [level_id, index, share])

		# 同 seed 同房必须恒定，且与调用次数无关。
		var first: Dictionary = service.roll_room_drop("room_03", "content", 987654)
		var second: Dictionary = service.roll_room_drop("room_03", "content", 987654)
		if str(first.get("kind")) != str(second.get("kind")):
			failures.append("%s: 同 seed 同房结果不稳定" % level_id)
		elif str(first.get("kind")) == "spot_chest" and int(first.get("spot_index", -1)) != int(second.get("spot_index", -2)):
			failures.append("%s: 同 seed 同房点位不稳定" % level_id)
		# Boss 分支必须是保底高级箱。
		var boss: Dictionary = service.roll_room_drop("boss_room", "boss", 987654)
		if str(boss.get("kind")) != "chest" or str((boss.get("chest", {}) as Dictionary).get("chest_tier", "")) != "advanced":
			failures.append("%s: Boss 保底箱口径不符 %s" % [level_id, str(boss)])

	# 远征01 首枪保底房必须 100% 出箱。
	var raw01 := FileAccess.get_file_as_string("res://data/level_plans/expedition_01/level_plan.json")
	var plan01: Dictionary = JSON.parse_string(raw01)
	var service01 = service_script.new()
	service01.configure(plan01.get("clear_drops", {}))
	var misses := 0
	for seed_value in range(SEEDS):
		if str(service01.roll_room_drop("room_02", "content", seed_value).get("kind", "")) != "spot_chest":
			misses += 1
	if misses > 0:
		failures.append("expedition_01 room_02 有 %d/%d 次不出箱（首枪保底会断）" % [misses, SEEDS])

	if failures.is_empty():
		print("CHEST_SPOT_PROBE_OK")
		quit(0)
		return
	for line in failures:
		print("FAIL " + line)
	quit(1)
