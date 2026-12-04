class_name ExperienceRules
extends RefCounted
## Level and budgets are derived; there is no second stored XP or point balance.

const VALUE := preload("res://src/progression/domain/ProgressionValues.gd")
const POINT_BUDGET_CAP := 99

static func validate_curve(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {"ok": false, "code": "invalid_xp_curve"}
	var curve := raw as Dictionary
	var deltas: Variant = curve.get("xp_to_next")
	if not VALUE.is_id(curve.get("id")) or not VALUE.is_integer(curve.get("points_per_level"), 0, POINT_BUDGET_CAP) or not deltas is Array:
		return {"ok": false, "code": "invalid_xp_curve"}
	if not VALUE.is_integer(curve.get("max_level"), 1) or int(curve.max_level) != deltas.size() + 1:
		return {"ok": false, "code": "xp_curve_threshold_count_mismatch"}
	var cumulative: Array[int] = [0]
	for value: Variant in deltas:
		if not VALUE.is_integer(value, 1, VALUE.MAX_SAFE_INTEGER - cumulative[-1]):
			return {"ok": false, "code": "xp_curve_threshold_invalid"}
		cumulative.append(cumulative[-1] + int(value))
	return {"ok": true, "id": curve.id, "cumulative": cumulative, "points_per_level": int(curve.points_per_level)}

## Consumes a validated curve. A capped level never displays a nonexistent next threshold.
static func state(total_xp: int, curve: Dictionary, budget: int) -> Dictionary:
	var totals: Array = curve.cumulative
	var level := totals.bsearch(total_xp, false)
	var capped := level == totals.size()
	return {
		"level": level, "total_xp": total_xp, "max_level": totals.size(), "at_cap": capped,
		"xp_into_level": 0 if capped else total_xp - int(totals[level - 1]),
		"xp_to_next": 0 if capped else int(totals[level]) - int(totals[level - 1]),
		"earned_points": mini(budget, (level - 1) * int(curve.points_per_level)),
	}

## The outcome percentage is supplied by the catalog, not chosen by the host.
@warning_ignore("integer_division")
static func settle_xp(pending_xp: int, percent: int) -> int:
	return (pending_xp / 100) * percent + ((pending_xp % 100) * percent) / 100
