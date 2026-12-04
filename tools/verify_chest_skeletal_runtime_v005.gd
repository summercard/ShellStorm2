extends Node

const REDUCE_MOTION := "accessibility/reduce_motion"

var failures: Array[String] = []


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _ready() -> void:
	var settings_before: Variant = ProjectSettings.get_setting(REDUCE_MOTION, false)
	ProjectSettings.set_setting(REDUCE_MOTION, false)
	await _verify_tier("normal")
	await _verify_tier("advanced")
	ProjectSettings.set_setting(REDUCE_MOTION, settings_before)
	if failures.is_empty():
		print("CHEST_SKELETAL_RUNTIME_V005_OK normal+advanced open/mimic/restore")
		get_tree().quit(0)
	else:
		print("CHEST_SKELETAL_RUNTIME_V005_FAIL count=%d" % failures.size())
		for failure in failures:
			print("  - ", failure)
		get_tree().quit(1)


func _verify_tier(tier: String) -> void:
	var config := {"id": "v005_%s" % tier, "chest_tier": tier, "quality": "common"}
	var chest := TreasureChest3D.new()
	chest.configure(config)
	add_child(chest)
	var model := chest._visual_model
	var ready := model != null and model.has_animation(&"open") and model.has_animation(&"mimic_transform")
	_check(ready, "%s chest missing skeleton, player or clips" % tier)
	if not ready:
		chest.queue_free()
		return
	_check(model.skeleton.get_bone_count() == 23, "%s runtime bone count != 23" % tier)
	var bursts: Array[float] = []
	var finishes: Array[float] = []
	chest.burst.connect(func(box: TreasureChest3D) -> void: bursts.append(box._open_animation_elapsed))
	chest.open_animation_finished.connect(func(box: TreasureChest3D) -> void: finishes.append(box._open_animation_elapsed))
	chest.commit_opened()
	_check(chest.is_opened() and bursts.is_empty(), "%s not claimed before burst" % tier)
	var remaining := 1.3
	while finishes.is_empty() and remaining > 0.0:
		await get_tree().process_frame
		remaining -= get_process_delta_time()
	await get_tree().process_frame
	_check(bursts.size() == 1 and bursts[0] >= 0.59 and bursts[0] <= 0.64, "%s burst timing %s" % [tier, bursts])
	_check(finishes.size() == 1 and is_equal_approx(finishes[0], 0.97), "%s finish timing %s" % [tier, finishes])
	_check(chest.is_open_animation_done() and chest._collision.disabled, "%s opening did not reach terminal state" % tier)
	var snapshot := chest.get_save_data()
	var lid := model.lid_open_degrees()
	chest.queue_free()

	var restored := TreasureChest3D.new()
	restored.from_snapshot(snapshot)
	add_child(restored)
	_check(restored.is_open_animation_done() and restored.chest_tier == tier and restored._visual_model != null
		and absf(restored._visual_model.lid_open_degrees() - lid) < 0.5, "%s restored lid pose/tier differs" % tier)
	restored.queue_free()

	var trap := TreasureChest3D.new()
	trap.configure(config)
	add_child(trap)
	var before := trap._visual_model
	var handed := trap.commit_mimic_reveal(true)
	_check(handed != null and handed == before and trap._solid_body == null
		and handed.socket_node(&"MouthSocket") != null, "%s mimic did not hand off the skinned original" % tier)
	trap.queue_free()
	await get_tree().process_frame
