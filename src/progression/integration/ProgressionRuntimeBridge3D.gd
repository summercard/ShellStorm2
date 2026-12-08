class_name ProgressionRuntimeBridge3D
extends RefCounted
## Holds only the run identity and frozen effects; never owns a profile or an input lock.

const CATALOG := preload("res://src/progression/domain/ProgressionCatalog.gd")
const SERVICE := preload("res://src/progression/application/ProgressionService.gd")
const TALENTS := preload("res://src/progression/domain/TalentRules.gd")
const VALUE := preload("res://src/progression/domain/ProgressionValues.gd")

var _catalog: CATALOG
var _service: SERVICE
var _active_effects: Dictionary = {}
var _map_id := ""

func configure(catalog: CATALOG, service: SERVICE) -> Dictionary:
	if _service != null or catalog == null or service == null or not service.uses_catalog(catalog):
		return {"ok": false, "code": "invalid_bridge_configuration"}
	_catalog = catalog
	_service = service
	return {"ok": true}

func begin_run(run_id: String, runtime_map_id: String) -> Dictionary:
	if _service == null or not _service.is_runtime_enabled():
		return {"ok": false, "code": "runtime_disabled"}
	var effects := _service.get_planned_effects(run_id)
	if not effects.ok:
		return effects
	var result := _service.begin_run(run_id)
	if result.ok:
		_active_effects = effects.snapshot
		_map_id = runtime_map_id
	return result

func restore_run(run_id: String, runtime_map_id: String, raw: Variant) -> Dictionary:
	if _service == null or not _service.is_runtime_enabled():
		return {"ok": false, "code": "runtime_disabled"}
	if not raw is Dictionary or raw.get("runtime_map_id") != runtime_map_id:
		return {"ok": false, "code": "invalid_run_effect_snapshot"}
	var validation_catalog := _catalog
	if raw.get("rules_revision") != _catalog.get_rules_revision():
		validation_catalog = _catalog.get_legacy_catalog()
		if validation_catalog == null or raw.get("rules_revision") != validation_catalog.get_rules_revision():
			return {"ok": false, "code": "run_ledger_identity_mismatch"}
	if not _valid_effects(raw.get("active_effects"), run_id, validation_catalog):
		return {"ok": false, "code": "invalid_run_effect_snapshot"}
	var result := _service.restore_run_ledger(run_id, raw)
	if result.ok:
		_active_effects = raw.active_effects.duplicate(true)
		_active_effects["rules_revision"] = _catalog.get_rules_revision()
		_map_id = runtime_map_id
	return result

func get_active_effects() -> Dictionary:
	return _active_effects.duplicate(true)

func export_run_state() -> Dictionary:
	if _service == null:
		return {}
	var ledger := _service.export_run_ledger()
	if not ledger.is_empty():
		ledger["runtime_map_id"] = _map_id
		ledger["active_effects"] = get_active_effects()
	return ledger

func finish_run_handoff(run_id: String) -> bool:
	if _service == null or not _service.finish_run_handoff(run_id):
		return false
	_active_effects = {}
	_map_id = ""
	return true

func _valid_effects(value: Variant, run_id: String, validation_catalog: CATALOG) -> bool:
	if not value is Dictionary or value.size() != 7 or not VALUE.is_json_value(value) or value.get("schema") != TALENTS.EFFECT_SCHEMA or not VALUE.is_integer(value.get("schema_version"), 1, 1):
		return false
	if value.get("run_id") != run_id or value.get("rules_revision") != validation_catalog.get_rules_revision() or not VALUE.is_integer(value.get("source_progression_revision")):
		return false
	var ranks := {}
	var seen := {}
	for field: String in ["modifiers", "trigger_specs"]:
		if not value.get(field) is Array:
			return false
		var kind := "modifier" if field == "modifiers" else "trigger"
		for entry: Variant in value[field]:
			if not entry is Dictionary or entry.size() != 5 or not validation_catalog.validate_effect(entry) or validation_catalog.effect_kind(entry.effect_type) != kind or not VALUE.is_id(entry.get("source_talent_id")):
				return false
			var id: String = entry.source_talent_id
			var talent := validation_catalog.get_talent(id)
			if talent.is_empty() or talent.status != CATALOG.ACTIVE or not VALUE.is_integer(entry.get("rank"), 1, int(talent.max_rank)):
				return false
			var rank := int(entry.rank)
			var index := CATALOG.matching_effect_index(talent.effects, entry)
			if index < 0 or int(ranks.get(id, rank)) != rank:
				return false
			ranks[id] = rank
			var matched: Dictionary = seen.get(id, {})
			if matched.has(index):
				return false
			matched[index] = true
			seen[id] = matched
	# Keep valid old ranks frozen, but do not silently accept an incomplete or
	# duplicated set of effects for any source talent present in the snapshot.
	for id: String in ranks:
		var specs: Array = validation_catalog.get_talent(id).effects
		for index in specs.size():
			if validation_catalog.effect_kind(specs[index].effect_type) != "skill" and not seen[id].has(index):
				return false
	return true
