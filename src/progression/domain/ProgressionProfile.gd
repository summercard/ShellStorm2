class_name ProgressionProfile
extends RefCounted
## Validate the optional long-term value without altering the original payload.

const VALUE := preload("res://src/progression/domain/ProgressionValues.gd")
const SCHEMA := "shellstorm2.character_progression.v1"
const VERSION := 1
const OUTCOMES := ["extraction", "death", "abandon"]

static func default_state(curve_id: String) -> Dictionary:
	return {"schema": SCHEMA, "schema_version": VERSION, "xp_curve_id": curve_id, "total_xp": 0,
		"progression_revision": 0, "allocations": {}, "settled_run_receipts": {}}

static func validate(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {"ok": false, "code": "invalid_profile"}
	var source := raw as Dictionary
	if source.get("schema") != SCHEMA or not VALUE.is_integer(source.get("schema_version"), VERSION, VERSION):
		return {"ok": false, "code": "unsupported_profile_schema"}
	if not VALUE.is_id(source.get("xp_curve_id")) or not VALUE.is_integer(source.get("total_xp")) or not VALUE.is_integer(source.get("progression_revision")):
		return {"ok": false, "code": "invalid_profile"}
	var allocations: Variant = source.get("allocations")
	var receipts: Variant = source.get("settled_run_receipts")
	if not allocations is Dictionary or not receipts is Dictionary or not VALUE.is_json_value(source):
		return {"ok": false, "code": "invalid_profile"}
	var request_ids := {}
	var allocation_revisions := {}
	for talent_id: Variant in allocations:
		var ranks: Variant = allocations[talent_id]
		if not VALUE.is_id(talent_id) or not ranks is Array or ranks.is_empty():
			return {"ok": false, "code": "invalid_allocation"}
		for index in ranks.size():
			var rank: Variant = ranks[index]
			if not rank is Dictionary or not VALUE.is_integer(rank.get("rank"), index + 1, index + 1) or not VALUE.is_integer(rank.get("paid_points"), 1, 99) or not VALUE.is_id(rank.get("request_id")) or not VALUE.is_integer(rank.get("expected_progression_revision"), 0, int(source.progression_revision) - 1):
				return {"ok": false, "code": "invalid_allocation"}
			if request_ids.has(rank.request_id):
				return {"ok": false, "code": "duplicate_request_id"}
			var revision := int(rank.expected_progression_revision)
			if allocation_revisions.has(revision):
				return {"ok": false, "code": "duplicate_progression_revision"}
			request_ids[rank.request_id] = true
			allocation_revisions[revision] = true
	var recorded_xp := 0
	for run_id: Variant in receipts:
		var receipt: Variant = receipts[run_id]
		if not VALUE.is_run_id(run_id) or not receipt is Dictionary or receipt.get("transaction_id") != settlement_id(run_id) or receipt.get("outcome") not in OUTCOMES or not VALUE.is_integer(receipt.get("xp_delta"), 0, int(source.total_xp) - recorded_xp):
			return {"ok": false, "code": "invalid_settlement_receipt"}
		recorded_xp += int(receipt.xp_delta)
	return {"ok": true, "profile": source.duplicate(true)}

## Apply only a narrow child-domain candidate to an already validated snapshot.
## This never writes a file, confirms a host outcome or replaces a parent profile.
static func apply_candidate(profile: Dictionary, candidate: Dictionary) -> Dictionary:
	if not VALUE.is_integer(candidate.get("schema_version"), VERSION, VERSION) or not VALUE.is_integer(candidate.get("expected_progression_revision")):
		return {"ok": false, "code": "invalid_candidate"}
	var expected := int(candidate.expected_progression_revision)
	var transaction: Variant = candidate.get("transaction_id")
	var kind: Variant = candidate.get("kind")
	if not VALUE.is_id(transaction):
		return {"ok": false, "code": "invalid_candidate"}
	if kind == "talent_unlock":
		if not VALUE.is_id(candidate.get("talent_id")) or not VALUE.is_integer(candidate.get("expected_rank"), 0, 98) or not VALUE.is_integer(candidate.get("paid_points"), 1, 99):
			return {"ok": false, "code": "invalid_candidate"}
		var previous := find_request(profile, transaction)
		if not previous.is_empty():
			if previous.talent_id != candidate.talent_id or int(previous.record.rank) != int(candidate.expected_rank) + 1 or int(previous.record.expected_progression_revision) != expected or int(previous.record.paid_points) != int(candidate.paid_points):
				return {"ok": false, "code": "request_identity_conflict"}
			return {"ok": true, "duplicate": true, "profile": profile.duplicate(true)}
	elif kind == "settlement":
		if not VALUE.is_run_id(candidate.get("run_id")) or transaction != settlement_id(candidate.run_id) or candidate.get("outcome") not in OUTCOMES or not VALUE.is_integer(candidate.get("xp_delta")):
			return {"ok": false, "code": "invalid_candidate"}
		var previous: Dictionary = profile.settled_run_receipts.get(candidate.run_id, {})
		if not previous.is_empty():
			if previous.outcome != candidate.outcome or int(previous.xp_delta) != int(candidate.xp_delta):
				return {"ok": false, "code": "settlement_identity_conflict"}
			return {"ok": true, "duplicate": true, "profile": profile.duplicate(true)}
	else:
		return {"ok": false, "code": "invalid_candidate_kind"}
	if expected != int(profile.progression_revision):
		return {"ok": false, "code": "revision_conflict"}
	if expected >= VALUE.MAX_SAFE_INTEGER:
		return {"ok": false, "code": "revision_overflow"}
	var next := profile.duplicate(true)
	if kind == "talent_unlock":
		var ranks: Array = next.allocations.get(candidate.talent_id, [])
		if ranks.size() != int(candidate.expected_rank):
			return {"ok": false, "code": "stale_rank"}
		ranks.append({"rank": ranks.size() + 1, "paid_points": int(candidate.paid_points),
			"request_id": transaction, "expected_progression_revision": expected})
		next.allocations[candidate.talent_id] = ranks
	else:
		var amount := int(candidate.xp_delta)
		if amount > VALUE.MAX_SAFE_INTEGER - int(next.total_xp):
			return {"ok": false, "code": "xp_overflow"}
		next.total_xp = int(next.total_xp) + amount
		next.settled_run_receipts[candidate.run_id] = {"transaction_id": transaction, "outcome": candidate.outcome, "xp_delta": amount}
	next.progression_revision = expected + 1
	return {"ok": true, "duplicate": false, "profile": next}

static func settlement_id(run_id: String) -> String:
	return "run_settlement:" + run_id

static func find_request(profile: Dictionary, request_id: String) -> Dictionary:
	var allocations: Dictionary = profile.allocations
	for talent_id: String in allocations:
		for rank: Dictionary in allocations[talent_id]:
			if rank.request_id == request_id:
				return {"talent_id": talent_id, "record": rank.duplicate(true)}
	return {}
