class_name Expedition02MedicAI3D
extends ThemedNPC3D
## 3F 药房驻留医药 AI：不参与战斗，只做对白与一次性补给发放。
## 视觉沿用 ThemedNPC3D 的可替换程序化占位，不冒充正式角色资产。

var _supply_handler: Callable
var _supply_claimed := false
var _supply_report := {}
var _interaction_count := 0


func set_supply_handler(handler: Callable) -> void:
	_supply_handler = handler


func is_supply_claimed() -> bool:
	return _supply_claimed


func get_supply_report() -> Dictionary:
	return _supply_report.duplicate(true)


func set_supply_state(claimed: bool, report: Dictionary) -> void:
	_supply_claimed = claimed
	_supply_report = report.duplicate(true)


func get_snapshot() -> Dictionary:
	# ThemedNPC3D has no get_snapshot(); keep its public fields here without a bad super call.
	var snapshot := {
		"npc_id": npc_id, "display_name": display_name, "role": role, "text": interaction_text,
		"in_range": _player_in_range, "dialogue_visible": _dialogue_visible, "is_3d": true,
	}
	snapshot["supply_claimed"] = _supply_claimed
	snapshot["supply_report"] = _supply_report.duplicate(true)
	snapshot["interaction_count"] = _interaction_count
	snapshot["is_hostile"] = false
	return snapshot


func perform_interaction(interacting_player: Player3D, candidate: Dictionary) -> bool:
	if not super.perform_interaction(interacting_player, candidate):
		return false
	_interaction_count += 1
	if _supply_claimed or not _supply_handler.is_valid():
		return true
	var report: Variant = _supply_handler.call(self)
	if report is Dictionary and bool((report as Dictionary).get("success", false)):
		_supply_report = (report as Dictionary).duplicate(true)
		_supply_claimed = true
	elif report is Dictionary:
		# 背包或落点拒绝时保留未领取状态，下次交谈重试。
		_supply_report = (report as Dictionary).duplicate(true)
	return true
