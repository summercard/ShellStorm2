class_name RunExperienceLedger
extends RefCounted
## One run's pending experience. Grants are the sole persisted source of claims.

const VALUE := preload("res://src/progression/domain/ProgressionValues.gd")
const CATALOG := preload("res://src/progression/domain/ProgressionCatalog.gd")
const SCHEMA := "shellstorm2.progression_run.v1"

var _run_id := ""
var _rules_revision := ""
var _grants: Dictionary = {}
var _pending_xp := 0
var _closed := false

func begin(run_id: String, catalog: CATALOG) -> Dictionary:
	if catalog == null or not catalog.is_runtime_enabled():
		return {"ok": false, "code": "runtime_disabled"}
	if not VALUE.is_run_id(run_id):
		return {"ok": false, "code": "invalid_run_id"}
	if not _run_id.is_empty():
		return {"ok": false, "code": "run_already_bound"}
	_run_id = run_id
	_rules_revision = catalog.get_rules_revision()
	return {"ok": true}

func record_experience_fact(fact: Dictionary, catalog: CATALOG) -> Dictionary:
	if _closed or _run_id.is_empty():
		return {"ok": false, "code": "run_not_active"}
	if catalog == null or not catalog.is_runtime_enabled() or catalog.get_rules_revision() != _rules_revision:
		return {"ok": false, "code": "catalog_mismatch"}
	if fact.get("run_id") != _run_id:
		return {"ok": false, "code": "run_id_mismatch"}
	for key: String in ["source_kind", "source_event_id", "content_id"]:
		if not VALUE.is_id(fact.get(key)):
			return {"ok": false, "code": "invalid_experience_fact"}
	# Encoding the tuple avoids collisions when stable source IDs contain separators.
	var grant_id := JSON.stringify([_run_id, fact.source_kind, fact.source_event_id])
	if _grants.has(grant_id):
		if _grants[grant_id].content_id != fact.content_id:
			return {"ok": false, "code": "experience_fact_conflict"}
		return {"ok": true, "duplicate": true, "xp_delta": 0, "grant_id": grant_id}
	var amount := catalog.xp_for_fact(fact.source_kind, fact.content_id)
	if amount == 0:
		return {"ok": false, "code": "source_not_configured"}
	if amount > VALUE.MAX_SAFE_INTEGER - _pending_xp:
		return {"ok": false, "code": "xp_overflow"}
	_grants[grant_id] = {"grant_id": grant_id, "run_id": _run_id,
		"source_kind": fact.source_kind, "source_event_id": fact.source_event_id,
		"content_id": fact.content_id, "amount": amount}
	_pending_xp += amount
	return {"ok": true, "duplicate": false, "xp_delta": amount, "grant_id": grant_id}

func get_run_id() -> String:
	return _run_id

func is_active() -> bool:
	return not _closed and not _run_id.is_empty()

func pending_xp() -> int:
	return _pending_xp

func export_state() -> Dictionary:
	return {"schema": SCHEMA, "schema_version": 1, "run_id": _run_id,
		"rules_revision": _rules_revision, "grants": _grants.values().duplicate(true)} if is_active() else {}

func restore_state(raw: Variant, expected_run_id: String, catalog: CATALOG) -> Dictionary:
	if not _run_id.is_empty():
		return {"ok": false, "code": "run_already_bound"}
	if not raw is Dictionary or raw.get("schema") != SCHEMA or not VALUE.is_integer(raw.get("schema_version"), 1, 1) or not raw.get("grants") is Array:
		return {"ok": false, "code": "invalid_run_ledger"}
	if raw.get("run_id") != expected_run_id or catalog == null:
		return {"ok": false, "code": "run_ledger_identity_mismatch"}
	var validation_catalog := catalog
	if raw.get("rules_revision") != catalog.get_rules_revision():
		validation_catalog = catalog.get_legacy_catalog()
		if validation_catalog == null or raw.get("rules_revision") != validation_catalog.get_rules_revision():
			return {"ok": false, "code": "run_ledger_identity_mismatch"}
	var staged := RunExperienceLedger.new()
	var started := staged.begin(expected_run_id, validation_catalog)
	if not started.ok:
		return started
	for grant: Variant in raw.grants:
		if not grant is Dictionary:
			return {"ok": false, "code": "invalid_experience_grant"}
		var check := staged.record_experience_fact(grant, validation_catalog)
		if not check.ok or check.duplicate or grant.get("grant_id") != check.grant_id or not VALUE.is_integer(grant.get("amount"), check.xp_delta, check.xp_delta):
			return {"ok": false, "code": "invalid_experience_grant"}
	_run_id = expected_run_id
	_rules_revision = catalog.get_rules_revision()
	_grants = staged._grants
	_pending_xp = staged._pending_xp
	return {"ok": true}

func close() -> void:
	_closed = true
	_grants.clear()
	_pending_xp = 0
