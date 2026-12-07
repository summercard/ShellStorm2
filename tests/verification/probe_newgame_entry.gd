extends Node
## 实测：复位存档后走一次「新档进场」，到底落在哪、P1 有没有 arm。
##
## 业主 2026-12-07 报告：复位存档时没有走主线、没播开场 CG、角色也没坐在二楼。
## 本探针按真机顺序跑一遍（复位 → 进场 → 看落点与剧情状态），把三件事分别取证：
##   1. 复位后 `tutorial_completed` 与运行时快照的初值
##   2. `_should_open_new_game_in_master_office()` 的返回（新档判定）
##   3. 玩家实际落点 + `new_game_opening_run` 标记 + P1 是否被 arm
##
## ⚠️ 只读：不改存档，不写任何运行时快照。

const OUTPUT_PATH := "C:/tmp/ss2_newgame_entry.json"
const RUN_PERSISTENCE := preload("res://src/world3d/RunPersistenceService.gd")


func _ready() -> void:
	var report: Dictionary = {}

	# --- A. 复位后的档案初值 ---
	var reset := BaseManager.reset_game_save()
	report["reset"] = {
		"success": bool(reset.get("success", false)),
		"reason": str(reset.get("reason", "")),
	}
	report["after_reset"] = {
		"tutorial_completed": BaseManager.is_tutorial_completed(),
		"should_start_on_rooftop": BaseManager.should_start_on_rooftop(),
		"has_runtime_snapshot": RUN_PERSISTENCE.supports_runtime_snapshot(
			BaseManager.get_active_run_checkpoint()
		),
		"checkpoint_scope": str((BaseManager.get_active_run_checkpoint() as Dictionary).get("scope", "")),
	}

	# --- B. 真机进场 ---
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := scene.instantiate() as TowerDescent3D
	# 关键：**不加 test_mode**。主人报的是真机路径，test_mode 会强行走天台/别的分支。
	add_child(tower)
	await _settle(20)

	var player := tower.get("player") as Node3D
	report["entry"] = {
		"player_position": [player.global_position.x, player.global_position.y, player.global_position.z],
		"current_room_id": str(tower.get("_current_room_id")),
		"new_game_opening_run_meta": bool(tower.get_meta("new_game_opening_run", false)),
		"should_open_new_game": bool(tower.call("_should_open_new_game_in_master_office")),
		"starts_on_rooftop": bool(tower.call("_should_start_on_rooftop_for_entry")),
		"tutorial_completed_now": BaseManager.is_tutorial_completed(),
	}
	# 楼层号：-24 = 98F，-12 = 99F，0 = 100F
	report["entry"]["floor_by_y"] = int(round(-player.global_position.y / 12.0))

	# --- B2. 二楼电脑椅为什么找不到 ---
	var art := tower.get("_facility_art_layout") as Node3D
	report["art"] = {"present": art != null, "path": str(art.get_path()) if art != null else ""}
	if art != null:
		var chairs := art.find_children("*带扶手办公椅*", "Node3D", true, false)
		report["art"]["chair_matches"] = chairs.size()
		report["art"]["chair_names"] = chairs.slice(0, 5).map(func(n): return str(n.name))
		if not chairs.is_empty():
			var chair := chairs[0] as Node3D
			report["art"]["chair_global_pos"] = [chair.global_position.x, chair.global_position.y, chair.global_position.z]
			report["art"]["chair_local_pos"] = [chair.position.x, chair.position.y, chair.position.z]
			var chain: Array[String] = []
			var walker: Node = chair.get_parent()
			while walker != null and chain.size() < 6:
				chain.append("%s(y=%.2f)" % [str(walker.name), (walker as Node3D).global_position.y if walker is Node3D else 0.0])
				walker = walker.get_parent()
			report["art"]["chair_parent_chain"] = chain
		if chairs.is_empty():
			# 列出所有含「椅」字的节点，看实际命名是什么
			var any_chair := art.find_children("*椅*", "Node3D", true, false)
			report["art"]["any_chair_count"] = any_chair.size()
			report["art"]["any_chair_names"] = any_chair.slice(0, 12).map(func(n): return str(n.name))
		report["art"]["child_count"] = art.get_child_count()
	var base_art := tower.get_node_or_null("Blocks/Base/Art")
	report["blocks_base_art"] = base_art != null
	report["seat_point"] = str(tower.call("_new_game_opening_seat_point"))

	# --- C. P1 是否被 arm / 播过 ---
	var host := tower.get("_main_story") as Node
	if host != null:
		report["narrative"] = {
			"host_present": true,
			"history_has_p1": bool((BaseManager.get_narrative_history_snapshot() as Dictionary).has("nar_main_000_mask_wake")),
		}
	else:
		report["narrative"] = {"host_present": false}

	var prologue := tower.get_node_or_null("MainStoryChapter3D/MainStoryPrologue3D")
	report["prologue_node"] = prologue != null

	var file := FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  ", true))
		file.close()
		print("WROTE=%s" % OUTPUT_PATH)
	print(JSON.stringify(report, "  ", true))
	tower.free()
	await get_tree().process_frame
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame
