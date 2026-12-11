class_name TalentRules
extends RefCounted
## Knowledge of prerequisites/costs, not files, scene permissions or combat behavior.

const CATALOG := preload("res://src/progression/domain/ProgressionCatalog.gd")
const PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const VALUE := preload("res://src/progression/domain/ProgressionValues.gd")
const EFFECT_SCHEMA := "shellstorm2.talent_effect_snapshot.v1"

static func resolve_profile(raw: Variant, catalog: CATALOG) -> Dictionary:
	var validated := PROFILE.validate(raw)
	if not validated.ok:
		return validated
	if catalog == null or not catalog.is_runtime_enabled():
		return {"ok": false, "code": "unsupported_xp_curve"}
	var profile: Dictionary = validated.profile
	var legacy := catalog.get_legacy_catalog()
	var previous := catalog.get_previous_catalog()
	var compatibility: CATALOG = null
	if profile.xp_curve_id != catalog.get_curve_id():
		if previous != null and profile.xp_curve_id == previous.get_curve_id():
			compatibility = previous
		elif legacy != null and profile.xp_curve_id == legacy.get_curve_id():
			compatibility = legacy
		else:
			return {"ok": false, "code": "unsupported_xp_curve"}
		if profile.has("legacy_migration"):
			return {"ok": false, "code": "invalid_legacy_migration"}
		# Validate the old profile against its own frozen graph, then migrate a
		# copy. No old allocation is repriced or reinterpreted.
		var old_points := int(compatibility.get_curve_state(int(profile.total_xp)).earned_points)
		var old_code := check_allocations(profile, compatibility, old_points)
		if not old_code.is_empty():
			return {"ok": false, "code": old_code}
		profile["xp_curve_id"] = catalog.get_curve_id()
		profile["legacy_migration"] = {"curve_id": compatibility.get_curve_id(),
			"cutoff_revision": int(profile.progression_revision), "total_xp": int(profile.total_xp)}
	var points := int(catalog.get_curve_state(int(profile.total_xp)).earned_points)
	var code := check_allocations(profile, catalog, points)
	return {"ok": true, "profile": profile} if code.is_empty() else {"ok": false, "code": code}

## 汇总一项技能已购买的额度、效能与机制选择。纯读取，不校验档案也不写端口。
static func skill_tuning(profile: Dictionary, catalog: CATALOG, skill_id: String) -> Dictionary:
	var result := {"uses": 0, "duration": 0.0, "mastery": 0.0, "evolution": ""}
	if catalog == null:
		return result
	for talent_id: String in profile.allocations:
		var talent := catalog.get_talent(talent_id)
		if talent.is_empty() or talent.status != CATALOG.ACTIVE:
			continue
		var rank := rank_for(profile, talent_id)
		for effect: Dictionary in talent.effects:
			var params: Dictionary = effect.params
			if str(params.get("skill_id", "")) != skill_id:
				continue
			match str(effect.effect_type):
				"special_skill_uses":
					result["uses"] = int(result["uses"]) + int(params.amount) * rank
				"special_skill_duration":
					result["duration"] = float(result["duration"]) + float(params.amount) * rank
				"planned_skill_mastery":
					result["mastery"] = float(result["mastery"]) + float(params.amount) * rank
				"planned_skill_evolution":
					result["evolution"] = str(params.choice)
	return result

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
	var legacy: CATALOG
	var cutoff := 0
	var legacy_points := 0
	if profile.has("legacy_migration"):
		var marker: Variant = profile.legacy_migration
		var previous := catalog.get_previous_catalog()
		var r7 := catalog.get_legacy_catalog()
		var marker_curve := str(marker.get("curve_id", "")) if marker is Dictionary else ""
		if previous != null and marker_curve == previous.get_curve_id():
			legacy = previous
		elif r7 != null and marker_curve == r7.get_curve_id():
			legacy = r7
		if legacy == null or not marker is Dictionary or marker.size() != 3 or marker.get("curve_id") != legacy.get_curve_id() or not VALUE.is_integer(marker.get("cutoff_revision"), 0, int(profile.progression_revision)) or not VALUE.is_integer(marker.get("total_xp"), 0, int(profile.total_xp)):
			return "invalid_legacy_migration"
		cutoff = int(marker.cutoff_revision)
		legacy_points = int(legacy.get_curve_state(int(marker.total_xp)).earned_points)
	var legacy_spent := 0
	var post_cutoff_allocations := 0
	for talent_id: String in profile.allocations:
		var ranks: Array = profile.allocations[talent_id]
		var previous_revision := -1
		for index in ranks.size():
			var record: Dictionary = ranks[index]
			var revision := int(record.expected_progression_revision)
			if revision <= previous_revision:
				return "invalid_allocation_order"
			previous_revision = revision
			var is_legacy := revision < cutoff
			var rules: CATALOG = legacy if is_legacy else catalog
			var talent := rules.get_talent(talent_id)
			if talent.is_empty() or talent.status != CATALOG.ACTIVE or index >= int(talent.max_rank):
				return "unsupported_allocation"
			if int(record.paid_points) != int(talent.cost):
				return "invalid_point_cost"
			if not missing_prerequisites(profile, talent, revision).is_empty():
				return "invalid_allocation_order"
			if is_legacy:
				legacy_spent += int(record.paid_points)
			else:
				post_cutoff_allocations += 1
	if legacy != null:
		if legacy_spent > legacy_points:
			return "invalid_point_balance"
		var gained_xp := int(profile.total_xp) - int(profile.legacy_migration.total_xp)
		if gained_xp > 0 and not _receipts_can_explain_xp(profile, gained_xp, int(profile.progression_revision) - cutoff - post_cutoff_allocations):
			return "invalid_legacy_migration"
	return "invalid_point_balance" if points_spent(profile) > earned_points else ""

static func _receipts_can_explain_xp(profile: Dictionary, gained_xp: int, slots: int) -> bool:
	# 旧收据没有修订号；用剩余事务槽与最大收据金额验证 XP 增量上界。
	var amounts: Array[int] = []
	for receipt: Dictionary in profile.settled_run_receipts.values():
		amounts.append(int(receipt.xp_delta))
	amounts.sort()
	for index in mini(slots, amounts.size()):
		gained_xp -= amounts[-1 - index]
		if gained_xp <= 0:
			return true
	return false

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

static func has_unlocked_special_skill(profile: Dictionary, catalog: CATALOG, skill_id: String) -> bool:
	if catalog == null or not catalog.is_runtime_enabled():
		return false
	for id: String in profile.allocations:
		var talent := catalog.get_talent(id)
		if talent.is_empty() or talent.status != CATALOG.ACTIVE:
			continue
		for spec: Dictionary in talent.effects:
			if catalog.effect_kind(spec.effect_type) == "skill" and spec.params.skill_id == skill_id:
				return true
	return false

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
