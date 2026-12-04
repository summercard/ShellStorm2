class_name TalentRules
extends RefCounted
## Knowledge of prerequisites/costs, not files, scene permissions or combat behavior.

const CATALOG := preload("res://src/progression/domain/ProgressionCatalog.gd")
const EFFECT_SCHEMA := "shellstorm2.talent_effect_snapshot.v1"

static func rank_for(profile: Dictionary, talent_id: String) -> int:
	var ranks: Array = profile.allocations.get(talent_id, [])
	return ranks.size()

static func points_spent(profile: Dictionary) -> int:
	var total := 0
	for ranks: Array in profile.allocations.values():
		for rank: Dictionary in ranks:
			total += int(rank.paid_points)
	return total

static func check_allocations(profile: Dictionary, catalog: CATALOG, earned_points: int) -> String:
	for talent_id: String in profile.allocations:
		var talent := catalog.get_talent(talent_id)
		if talent.is_empty() or talent.status != CATALOG.ACTIVE or rank_for(profile, talent_id) > int(talent.max_rank):
			return "unsupported_allocation"
		var ranks: Array = profile.allocations[talent_id]
		var first_revision := int(ranks[0].expected_progression_revision)
		if not missing_prerequisites(profile, talent, first_revision).is_empty():
			return "invalid_allocation_order"
		for index in range(1, ranks.size()):
			if int(ranks[index].expected_progression_revision) <= int(ranks[index - 1].expected_progression_revision):
				return "invalid_allocation_order"
	return "invalid_point_balance" if points_spent(profile) > earned_points else ""

static func unlock_code(profile: Dictionary, talent: Dictionary, available: int) -> String:
	if talent.is_empty():
		return "invalid_talent_id"
	if talent.status != CATALOG.ACTIVE:
		return "design_only"
	if rank_for(profile, talent.id) >= int(talent.max_rank):
		return "max_rank"
	if not missing_prerequisites(profile, talent).is_empty():
		return "missing_prerequisite"
	return "insufficient_points" if available < int(talent.cost) else ""

static func missing_prerequisites(profile: Dictionary, talent: Dictionary, before_revision := -1) -> Dictionary:
	var all_missing: Array[String] = []
	for id: String in talent.requires_all:
		if not _has_rank(profile, id, before_revision):
			all_missing.append(id)
	var any_missing: Array[String] = []
	for id: String in talent.requires_any:
		if _has_rank(profile, id, before_revision):
			any_missing.clear()
			break
		any_missing.append(id)
	return {} if all_missing.is_empty() and any_missing.is_empty() else {"all": all_missing, "any": any_missing}

static func _has_rank(profile: Dictionary, talent_id: String, before_revision: int) -> bool:
	var ranks: Array = profile.allocations.get(talent_id, [])
	return not ranks.is_empty() and (before_revision < 0 or int(ranks[0].expected_progression_revision) < before_revision)

static func effect_snapshot(profile: Dictionary, catalog: CATALOG, run_id := "") -> Dictionary:
	var modifiers: Array[Dictionary] = []
	var triggers: Array[Dictionary] = []
	if catalog.is_runtime_enabled():
		var ids: Array = profile.allocations.keys()
		ids.sort()
		for id: String in ids:
			var talent := catalog.get_talent(id)
			if talent.is_empty() or talent.status != CATALOG.ACTIVE:
				continue
			var rank := rank_for(profile, id)
			for spec: Dictionary in talent.effects:
				var effect := spec.duplicate(true)
				effect["source_talent_id"] = id
				effect["rank"] = rank
				match catalog.effect_kind(effect.effect_type):
					"modifier": modifiers.append(effect)
					"trigger": triggers.append(effect)
	return {"schema": EFFECT_SCHEMA, "schema_version": 1,
		"run_id": run_id, "source_progression_revision": int(profile.progression_revision),
		"rules_revision": catalog.get_rules_revision(), "modifiers": modifiers, "trigger_specs": triggers}

## Long-term eligibility is queried separately from frozen combat effects.
static func unlocked_special_skill_ids(profile: Dictionary, catalog: CATALOG) -> Array[String]:
	var skills: Array[String] = []
	if catalog.is_runtime_enabled():
		for id: String in profile.allocations:
			var talent := catalog.get_talent(id)
			if talent.is_empty() or talent.status != CATALOG.ACTIVE:
				continue
			for spec: Dictionary in talent.effects:
				if catalog.effect_kind(spec.effect_type) == "skill" and spec.params.skill_id not in skills:
					skills.append(spec.params.skill_id)
		skills.sort()
	return skills
