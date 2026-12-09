class_name ProgressionCatalog
extends RefCounted
## Immutable-by-interface directory. Loading and enabling live content belong to the host.

const VALUE := preload("res://src/progression/domain/ProgressionValues.gd")
const EXPERIENCE := preload("res://src/progression/domain/ExperienceRules.gd")
const PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const SCHEMA := "shellstorm2.progression_catalog.v1"
const DISABLED := "design_only"
const ACTIVE := "active"
const LEGACY_RULES_REVISION := "character-r7"
const LEGACY_CURVE_ID := "character_r7_curve"
const LEGACY_POINT_BUDGET := 39
const LEGACY_ROW_COUNTS := [5, 6, 7, 7, 6, 5, 3]

var _enabled := false
var _revision := ""
var _budget := 0
var _curve: Dictionary = {}
var _sources: Dictionary = {}
var _outcomes: Dictionary = {}
var _talents: Dictionary = {}
var _capabilities: Dictionary = {}
var _legacy_catalog: ProgressionCatalog
var _previous_catalog: ProgressionCatalog

static func build(raw: Variant, capabilities: Dictionary = {}) -> Dictionary:
	var catalog := ProgressionCatalog.new()
	var result := catalog._initialize(raw, capabilities)
	return {"ok": true, "catalog": catalog} if result.ok else result

func _initialize(raw: Variant, capabilities: Dictionary) -> Dictionary:
	if not raw is Dictionary or raw.get("schema") != SCHEMA or not VALUE.is_integer(raw.get("catalog_schema_version"), 1, 1):
		return _failure("invalid_catalog_schema")
	if not VALUE.is_id(raw.get("rules_revision")) or not VALUE.is_integer(raw.get("points_budget"), 0, EXPERIENCE.POINT_BUDGET_CAP) or not raw.get("runtime_enabled") is bool:
		return _failure("invalid_catalog_header")
	if not raw.get("talents") is Array or not VALUE.is_json_value(capabilities):
		return _failure("invalid_catalog_content")
	if raw.get("gun_family_map", {}) != {}:
		return _failure("weapon_progression_not_supported")
	# Validate authored fields first so malformed input retains actionable error codes.
	var result := _validate_content(raw, capabilities)
	if not result.ok:
		return result
	if not VALUE.is_json_value(raw):
		return _failure("invalid_catalog_values")
	var initialized := result
	if raw.has("previous"):
		initialized = _initialize_previous(raw.previous) if initialized.ok else initialized
	if raw.has("legacy") and initialized.ok:
		initialized = _initialize_legacy(raw.legacy)
	return initialized

func _validate_content(raw: Dictionary, capabilities: Dictionary) -> Dictionary:
	_enabled = raw.runtime_enabled
	_revision = raw.rules_revision
	_budget = int(raw.points_budget)
	_capabilities = capabilities.duplicate(true)
	if _enabled:
		_curve = EXPERIENCE.validate_curve(raw.get("xp_curve"))
		if not _curve.ok:
			return _curve
		if raw.get("xp_curve_id") != _curve.id:
			return _failure("xp_curve_id_mismatch")
		var sources: Variant = raw.get("xp_sources")
		var outcomes: Variant = raw.get("settlement_outcomes")
		if not sources is Dictionary or sources.is_empty() or not outcomes is Dictionary or outcomes.size() != PROFILE.OUTCOMES.size():
			return _failure("missing_experience_policy")
		for kind: Variant in sources:
			var amounts: Variant = sources[kind]
			if not VALUE.is_id(kind) or not amounts is Dictionary or amounts.is_empty():
				return _failure("invalid_xp_source")
			for content_id: Variant in amounts:
				if not VALUE.is_id(content_id) or not VALUE.is_integer(amounts[content_id], 1):
					return _failure("invalid_xp_amount", str(kind))
		for outcome: String in PROFILE.OUTCOMES:
			if not VALUE.is_integer(outcomes.get(outcome), 0, 100):
				return _failure("invalid_settlement_policy", outcome)
		_sources = sources.duplicate(true)
		_outcomes = outcomes.duplicate(true)
	var occupied := {}
	for node: Variant in raw.talents:
		if not node is Dictionary or not VALUE.is_id(node.get("id")):
			return _failure("invalid_talent_id")
		var id: String = node.id
		if _talents.has(id):
			return _failure("duplicate_talent_id", id)
		if node.get("kind") not in ["entry", "ordinary", "bridge"] or node.get("status") not in [ACTIVE, DISABLED]:
			return _failure("invalid_talent_kind_or_status", id)
		if not VALUE.is_integer(node.get("cost"), 1, EXPERIENCE.POINT_BUDGET_CAP) or not VALUE.is_integer(node.get("max_rank"), 1, EXPERIENCE.POINT_BUDGET_CAP):
			return _failure("invalid_talent_cost_or_rank", id)
		if not VALUE.is_integer(node.get("q"), -10000, 10000) or not VALUE.is_integer(node.get("r"), -10000, 10000):
			return _failure("invalid_talent_position", id)
		var coordinate := Vector2i(int(node.q), int(node.r))
		if occupied.has(coordinate):
			return _failure("duplicate_talent_position", id)
		occupied[coordinate] = true
		var seen := {}
		for field: String in ["requires_all", "requires_any"]:
			if not node.get(field) is Array:
				return _failure("invalid_prerequisite_list", id)
			for other: Variant in node[field]:
				if not VALUE.is_id(other) or seen.has(other):
					return _failure("invalid_or_duplicate_prerequisite", id)
				seen[other] = true
		if seen.is_empty() != (node.kind == "entry"):
			return _failure("invalid_entry_prerequisites", id)
		if node.kind == "bridge":
			var branches: Variant = node.get("branches")
			if not branches is Array or branches.size() != 2 or not VALUE.is_id(branches[0]) or not VALUE.is_id(branches[1]) or branches[0] == branches[1] or node.requires_all.size() != 2 or not node.requires_any.is_empty():
				return _failure("invalid_two_branch_bridge", id)
		elif not VALUE.is_id(node.get("branch")):
			return _failure("invalid_talent_branch", id)
		if node.status == ACTIVE:
			if not _enabled:
				return _failure("active_talent_in_disabled_catalog", id)
			var effects: Variant = node.get("effects")
			if not effects is Array or effects.is_empty():
				return _failure("missing_talent_effect", id)
			var unique_effects: Array[Dictionary] = []
			for effect: Variant in effects:
				if not effect is Dictionary or effect.size() != 3 or not validate_effect(effect) or matching_effect_index(unique_effects, effect) >= 0:
					return _failure("invalid_talent_effect", id)
				unique_effects.append(effect)
		if not VALUE.is_json_value(node):
			return _failure("invalid_catalog_values", id)
		_talents[id] = node.duplicate(true)
	for id: String in _talents:
		var node: Dictionary = _talents[id]
		for prerequisite: String in node.requires_all + node.requires_any:
			if not _talents.has(prerequisite):
				return _failure("missing_prerequisite", id)
		if node.kind == "bridge":
			var first: Dictionary = _talents[node.requires_all[0]]
			var second: Dictionary = _talents[node.requires_all[1]]
			if first.get("branch") == second.get("branch") or first.get("branch") not in node.branches or second.get("branch") not in node.branches:
				return _failure("invalid_two_branch_bridge", id)
	return _validate_graph()

func _validate_graph() -> Dictionary:
	# Resolve all dependencies (even OR edges) first. This also gives a stable
	# topological order for checking that active content never costs points behind a draft.
	var remaining := _talents.keys()
	var reachable := {}
	var playable := {}
	while not remaining.is_empty():
		var deferred: Array = []
		for id: String in remaining:
			var node: Dictionary = _talents[id]
			if not _all_present(node.requires_all + node.requires_any, reachable):
				deferred.append(id)
				continue
			reachable[id] = true
			if node.status == ACTIVE:
				if not _all_present(node.requires_all, playable) or not _any_present(node.requires_any, playable):
					return _failure("inactive_prerequisite", id)
				playable[id] = true
		if deferred.size() == remaining.size():
			return _failure("prerequisite_cycle", str(deferred[0]))
		remaining = deferred
	return {"ok": true}

## The host registers executable abilities, their owning scopes and parameter specs.
## Neither the catalog nor an imported effect can register its own behavior.
func validate_effect(raw: Variant) -> bool:
	if not raw is Dictionary or not VALUE.is_id(raw.get("effect_type")) or raw.get("scope") != "character" or not raw.get("params") is Dictionary:
		return false
	var spec: Variant = _capabilities.get(raw.effect_type)
	if not spec is Dictionary or spec.get("kind") not in ["modifier", "trigger", "skill"] or not spec.get("scopes") is Array or raw.scope not in spec.scopes or not spec.get("params") is Dictionary:
		return false
	var params: Dictionary = raw.params
	if params.size() != spec.params.size():
		return false
	for field: Variant in spec.params:
		var rule: Variant = spec.params[field]
		if not VALUE.is_id(field) or not rule is Dictionary:
			return false
		var value: Variant = params.get(field)
		if rule.has("ids"):
			if not rule.ids is Array or not VALUE.is_id(value) or value not in rule.ids:
				return false
		else:
			var low: Variant = rule.get("min")
			var high: Variant = rule.get("max")
			if not VALUE.is_finite_number(low) or not VALUE.is_finite_number(high) or not VALUE.is_finite_number(value) or float(value) < float(low) or float(value) > float(high):
				return false
			if rule.get("integer", false) and (not VALUE.is_integer(low, -VALUE.MAX_SAFE_INTEGER) or not VALUE.is_integer(high, -VALUE.MAX_SAFE_INTEGER) or not VALUE.is_integer(value, int(low), int(high))):
				return false
	return spec.kind != "skill" or (VALUE.is_id(params.get("skill_id")) and raw.scope == "character")

## Validated effects contain scalar parameters. Compare numbers by value, since
## a JSON checkpoint can turn an integer into a float without changing its meaning.
static func matching_effect_index(effects: Array, target: Dictionary) -> int:
	for index in effects.size():
		var spec: Dictionary = effects[index]
		if spec.effect_type != target.effect_type or spec.scope != target.scope or spec.params.size() != target.params.size():
			continue
		var matched := true
		for key: String in spec.params:
			var left: Variant = spec.params[key]
			var right: Variant = target.params.get(key)
			if VALUE.is_finite_number(left) and VALUE.is_finite_number(right):
				matched = float(left) == float(right)
			else:
				matched = typeof(left) == typeof(right) and left == right
			if not matched:
				break
		if matched:
			return index
	return -1

func effect_kind(effect_type: String) -> String:
	return str((_capabilities.get(effect_type, {}) as Dictionary).get("kind", ""))

func is_runtime_enabled() -> bool:
	return _enabled

func get_rules_revision() -> String:
	return _revision

func get_curve_id() -> String:
	return str(_curve.get("id", ""))

func get_legacy_catalog() -> ProgressionCatalog:
	return _legacy_catalog

func get_previous_catalog() -> ProgressionCatalog:
	return _previous_catalog

func _initialize_previous(previous: Variant) -> Dictionary:
	if not previous is Dictionary or previous.get("rules_revision") == _revision or not VALUE.is_id(previous.get("rules_revision")):
		return _failure("invalid_previous_catalog")
	# The prior catalog is a compatibility validator, not a second active
	# runtime source. Reuse the currently validated definitions for stable IDs so
	# isolated domain fixtures can replace effect capabilities without leaving a
	# second unvalidated capability set behind; restore the prior graph, costs,
	# ranks and curve metadata from the authored previous snapshot.
	var prior := (previous as Dictionary).duplicate(true)
	var prior_nodes: Variant = prior.get("talents", [])
	if not prior_nodes is Array:
		return _failure("invalid_previous_catalog")
	var current_by_id := _talents.duplicate(true)
	var merged: Array[Dictionary] = []
	for authored: Variant in prior_nodes:
		if not authored is Dictionary or not current_by_id.has(str(authored.get("id", ""))):
			return _failure("invalid_previous_talent", str(authored.get("id", "")))
		var node: Dictionary = (current_by_id[str(authored.id)] as Dictionary).duplicate(true)
		for field: String in ["kind", "branch", "q", "r", "cost", "max_rank", "requires_all", "requires_any"]:
			if authored.has(field):
				node[field] = authored[field]
		merged.append(node)
	prior["talents"] = merged
	prior.erase("previous")
	var built := ProgressionCatalog.build(prior, _capabilities)
	if not built.ok:
		return built
	_previous_catalog = built.catalog
	return {"ok": true}

func _initialize_legacy(legacy: Variant) -> Dictionary:
	if not _enabled or _revision == LEGACY_RULES_REVISION or get_curve_id() == LEGACY_CURVE_ID:
		return _failure("invalid_legacy_catalog")
	if not legacy is Dictionary or legacy.size() != 4 or legacy.get("rules_revision") != LEGACY_RULES_REVISION or not VALUE.is_integer(legacy.get("points_budget"), LEGACY_POINT_BUDGET, LEGACY_POINT_BUDGET):
		return _failure("invalid_legacy_catalog")
	var curve: Variant = legacy.get("xp_curve")
	if not curve is Dictionary or curve.size() != 4 or curve.get("id") != LEGACY_CURVE_ID or curve.get("max_level") != 40 or curve.get("points_per_level") != 1:
		return _failure("invalid_legacy_curve")
	var deltas: Variant = curve.get("xp_to_next")
	if not deltas is Array or deltas.size() != LEGACY_POINT_BUDGET:
		return _failure("invalid_legacy_curve")
	for index in deltas.size():
		var expected: int = 80 + int(index) * 12
		if not VALUE.is_integer(deltas[index], expected, expected):
			return _failure("invalid_legacy_curve")
	var entries: Variant = legacy.get("talents")
	if not entries is Dictionary or entries.size() != LEGACY_POINT_BUDGET:
		return _failure("invalid_legacy_talents")
	var legacy_talents: Array = []
	for row in LEGACY_ROW_COUNTS.size():
		for column in int(LEGACY_ROW_COUNTS[row]):
			var id := "talent_hex_c_%d%d" % [row + 1, column + 1]
			var old: Variant = entries.get(id)
			var node := get_talent(id)
			var kind := "entry" if id == "talent_hex_c_13" else "ordinary"
			if not old is Dictionary or old.size() != 3 or old.get("kind") != kind or not old.has("requires_all") or not old.has("requires_any"):
				return _failure("invalid_legacy_talent", id)
			if node.is_empty() or node.status != ACTIVE or node.cost != 1 or node.max_rank != 1:
				return _failure("invalid_legacy_talent", id)
			for effect: Dictionary in node.effects:
				if effect_kind(effect.effect_type) == "skill":
					return _failure("invalid_legacy_talent", id)
			node["branch"] = "C"
			node["kind"] = kind
			node["requires_all"] = old.requires_all
			node["requires_any"] = old.requires_any
			node.erase("branches")
			legacy_talents.append(node)
	# 仅重用已校验的效果、价格与经验政策；旧目录输入不含 legacy，不触发递归构建。
	var raw := {"schema": SCHEMA, "catalog_schema_version": 1, "runtime_enabled": true,
		"rules_revision": LEGACY_RULES_REVISION, "points_budget": LEGACY_POINT_BUDGET,
		"xp_curve_id": LEGACY_CURVE_ID, "xp_curve": curve,
		"xp_sources": _sources, "settlement_outcomes": _outcomes, "talents": legacy_talents}
	var result := ProgressionCatalog.build(raw, _capabilities)
	if not result.ok:
		return result
	_legacy_catalog = result.catalog
	return {"ok": true}

func get_curve_state(total_xp: int) -> Dictionary:
	if not _enabled:
		return {"level": 1, "max_level": 1, "total_xp": total_xp, "xp_into_level": 0, "xp_to_next": 0, "earned_points": 0, "at_cap": false}
	return EXPERIENCE.state(total_xp, _curve, _budget)

func get_talent(talent_id: String) -> Dictionary:
	return (_talents.get(talent_id, {}) as Dictionary).duplicate(true)

func get_talents() -> Array:
	return _talents.values().duplicate(true)

func xp_for_fact(kind: String, content_id: String) -> int:
	var amounts: Dictionary = _sources.get(kind, {})
	return int(amounts.get(content_id, amounts.get("default", 0)))

func settlement_percent(outcome: String) -> int:
	return int(_outcomes.get(outcome, -1))

static func _all_present(ids: Array, membership: Dictionary) -> bool:
	for id: String in ids:
		if not membership.has(id):
			return false
	return true

static func _any_present(ids: Array, membership: Dictionary) -> bool:
	for id: String in ids:
		if membership.has(id):
			return true
	return ids.is_empty()

static func _failure(code: String, detail := "") -> Dictionary:
	return {"ok": false, "code": code, "detail": detail}
