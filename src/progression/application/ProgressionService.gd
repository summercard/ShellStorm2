class_name ProgressionService
extends RefCounted
## Commands/queries over injected values. The only writable state here is one run's ledger.

const CATALOG := preload("res://src/progression/domain/ProgressionCatalog.gd")
const PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const RULES := preload("res://src/progression/domain/ExperienceRules.gd")
const TALENTS := preload("res://src/progression/domain/TalentRules.gd")
const LEDGER := preload("res://src/progression/domain/RunExperienceLedger.gd")
const VALUE := preload("res://src/progression/domain/ProgressionValues.gd")

signal run_experience_changed(snapshot: Dictionary)
signal progression_committed(result: Dictionary)

var _catalog: CATALOG
var _read_profile: Callable
var _can_allocate: Callable
var _commit_talent: Callable
var _ledger := LEDGER.new()
var _accepted_settlement := ""

func configure(catalog: CATALOG, read_profile: Callable, can_allocate := Callable(), commit_talent := Callable()) -> Dictionary:
	if _catalog != null or catalog == null or not read_profile.is_valid():
		return _failure("invalid_service_configuration")
	_catalog = catalog
	_read_profile = read_profile
	_can_allocate = can_allocate
	_commit_talent = commit_talent
	return {"ok": true}

func is_runtime_enabled() -> bool:
	return _catalog != null and _catalog.is_runtime_enabled()

func uses_catalog(catalog: CATALOG) -> bool:
	return _catalog != null and _catalog == catalog

func begin_run(run_id: String) -> Dictionary:
	return _bind_run(run_id, false, null)

func restore_run_ledger(run_id: String, snapshot: Variant) -> Dictionary:
	return _bind_run(run_id, true, snapshot)

func _bind_run(run_id: String, restoring: bool, snapshot: Variant) -> Dictionary:
	if not is_runtime_enabled():
		return _failure("runtime_disabled")
	var loaded := _read_authoritative_profile()
	if not loaded.ok:
		return loaded
	var receipt: Dictionary = loaded.profile.settled_run_receipts.get(run_id, {})
	if not restoring and not receipt.is_empty():
		return _failure("run_already_settled")
	var result := _ledger.restore_state(snapshot, run_id, _catalog) if restoring else _ledger.begin(run_id, _catalog)
	if result.ok and not receipt.is_empty():
		_accepted_settlement = receipt.transaction_id
	return result

func record_experience_fact(fact: Dictionary) -> Dictionary:
	if not is_runtime_enabled():
		return _failure("runtime_disabled")
	if not _accepted_settlement.is_empty():
		return _failure("run_already_settled")
	var result := _ledger.record_experience_fact(fact, _catalog)
	if result.ok and not result.duplicate:
		run_experience_changed.emit({"run_id": _ledger.get_run_id(), "grant_id": result.grant_id,
			"xp_delta": result.xp_delta, "pending_xp": _ledger.pending_xp()})
	return result

func export_run_ledger() -> Dictionary:
	return _ledger.export_state()

## Reject missing confirmation or a failed handoff without discarding the ledger.
func finish_run_handoff(run_id: String) -> bool:
	if not _ledger.is_active() or _ledger.get_run_id() != run_id or _accepted_settlement.is_empty():
		return false
	_ledger.close()
	_ledger = LEDGER.new()
	_accepted_settlement = ""
	return true

func get_progression_view() -> Dictionary:
	var loaded := _read_authoritative_profile()
	return {"ok": true, "snapshot": _view(loaded.profile)} if loaded.ok else loaded

func get_planned_effects(run_id := "") -> Dictionary:
	var loaded := _read_authoritative_profile()
	return {"ok": true, "snapshot": TALENTS.effect_snapshot(loaded.profile, _catalog, run_id)} if loaded.ok else loaded

func is_special_skill_unlocked(skill_id: String) -> bool:
	if not is_runtime_enabled() or not VALUE.is_id(skill_id):
		return false
	var loaded := _read_authoritative_profile()
	return loaded.ok and TALENTS.has_unlocked_special_skill(loaded.profile, _catalog, skill_id)

## 汇总一项角色技能已购买的额度、效能与机制选择。只读权威档案，不写任何端口。
func get_skill_tuning(skill_id: String) -> Dictionary:
	var result := {"uses": 0, "duration": 0.0, "mastery": 0.0, "evolution": ""}
	if not is_runtime_enabled() or not VALUE.is_id(skill_id):
		return result
	var loaded := _read_authoritative_profile()
	if not loaded.ok:
		return result
	var profile: Dictionary = loaded.profile
	return TALENTS.skill_tuning(profile, _catalog, skill_id)

## Only proposes a candidate for the existing settlement owner; never calls a write port.
func plan_progression_for_settlement(outcome: String, transaction_id: String) -> Dictionary:
	if not is_runtime_enabled():
		return _failure("runtime_disabled")
	var run_id := _ledger.get_run_id()
	if not _ledger.is_active() or transaction_id != PROFILE.settlement_id(run_id):
		return _failure("settlement_identity_mismatch")
	var percent := _catalog.settlement_percent(outcome)
	if percent < 0:
		return _failure("invalid_settlement_outcome")
	var loaded := _read_authoritative_profile()
	if not loaded.ok:
		return loaded
	var profile: Dictionary = loaded.profile
	var candidate := {"schema_version": PROFILE.VERSION, "kind": "settlement", "run_id": run_id,
		"transaction_id": transaction_id, "outcome": outcome,
		"expected_progression_revision": int(profile.progression_revision),
		"xp_delta": RULES.settle_xp(_ledger.pending_xp(), percent)}
	var applied := PROFILE.apply_candidate(profile, candidate)
	if not applied.ok:
		return applied
	if applied.duplicate:
		return {"ok": true, "duplicate": true, "transaction_id": transaction_id, "candidate": candidate}
	var before := _catalog.get_curve_state(int(profile.total_xp))
	var after := _catalog.get_curve_state(int(applied.profile.total_xp))
	return {"ok": true, "duplicate": false, "transaction_id": transaction_id, "candidate": candidate,
		"preview": {"xp_delta": candidate.xp_delta, "old_level": before.level, "new_level": after.level,
			"points_delta": int(after.earned_points) - int(before.earned_points)}}

## Host calls after the original settlement has committed. The ledger remains until
## the return/carry handoff succeeds. Even a successful-looking receipt is read back.
func accept_settlement_commit(outcome: String, transaction_id: String, first_commit: bool) -> Dictionary:
	if not is_runtime_enabled():
		return _failure("runtime_disabled")
	var run_id := _ledger.get_run_id()
	if not _ledger.is_active() or transaction_id != PROFILE.settlement_id(run_id):
		return _failure("settlement_identity_mismatch")
	if _catalog.settlement_percent(outcome) < 0:
		return _failure("invalid_settlement_outcome")
	var loaded := _read_authoritative_profile()
	if not loaded.ok:
		return loaded
	var profile: Dictionary = loaded.profile
	var receipt: Dictionary = profile.settled_run_receipts.get(run_id, {})
	if receipt.get("transaction_id") != transaction_id:
		return _failure("settlement_not_committed")
	if receipt.get("outcome") != outcome:
		return _failure("settlement_identity_conflict")
	# A resumed checkpoint may predate the terminal write. Only the persisted
	# receipt confirms the committed amount; never calculate a second payout here.
	var publish := first_commit and _accepted_settlement.is_empty()
	_accepted_settlement = transaction_id
	var snapshot := _view(profile)
	if publish:
		var xp_delta := int(receipt.xp_delta)
		var before := _catalog.get_curve_state(int(profile.total_xp) - xp_delta)
		progression_committed.emit(_event(transaction_id, "settlement", before, snapshot, xp_delta, ""))
	return {"ok": true, "duplicate": not publish, "transaction_id": transaction_id, "snapshot": snapshot}

func request_talent_unlock(talent_id: String, expected_rank: int, expected_progression_revision: int, request_id: String) -> Dictionary:
	if not is_runtime_enabled():
		return _failure("runtime_disabled")
	if not VALUE.is_id(request_id):
		return _failure("invalid_request_id")
	var loaded := _read_authoritative_profile()
	if not loaded.ok:
		return loaded
	var profile: Dictionary = loaded.profile
	var existing := PROFILE.find_request(profile, request_id)
	if not existing.is_empty():
		if existing.talent_id != talent_id or int(existing.record.rank) - 1 != expected_rank or int(existing.record.expected_progression_revision) != expected_progression_revision:
			return _failure("request_identity_conflict")
		return {"ok": true, "duplicate": true, "transaction_id": request_id, "snapshot": _view(profile)}
	if not _can_allocate.is_valid() or _can_allocate.call() != true:
		return _failure("not_allowed")
	if expected_progression_revision != int(profile.progression_revision):
		return {"ok": false, "code": "revision_conflict", "snapshot": _view(profile)}
	if expected_rank != TALENTS.rank_for(profile, talent_id):
		return _failure("stale_rank")
	var before := _catalog.get_curve_state(int(profile.total_xp))
	var talent := _catalog.get_talent(talent_id)
	var code := TALENTS.unlock_code(profile, talent, int(before.earned_points) - TALENTS.points_spent(profile))
	if code.is_empty() and _exclusive_conflict(profile, talent):
		return _failure("exclusive_conflict")
	if not code.is_empty():
		return _failure(code)
	if not _commit_talent.is_valid():
		return _failure("profile_commit_port_missing")
	var candidate := {"schema_version": PROFILE.VERSION, "kind": "talent_unlock", "transaction_id": request_id,
		"talent_id": talent_id, "expected_rank": expected_rank,
		"expected_progression_revision": expected_progression_revision, "paid_points": int(talent.cost)}
	var response: Variant = _commit_talent.call(candidate.duplicate(true))
	if not response is Dictionary or not response.get("ok", false) is bool:
		return _failure("invalid_commit_response")
	if not response.ok:
		var rejected := _failure(str(response.get("code", "save_failed")))
		if rejected.code == "revision_conflict":
			var latest := _read_authoritative_profile()
			if latest.ok:
				rejected["snapshot"] = _view(latest.profile)
		return rejected
	var committed := _read_authoritative_profile()
	if not committed.ok:
		return committed
	var confirmed := PROFILE.apply_candidate(committed.profile, candidate)
	if not confirmed.ok or not confirmed.duplicate:
		return _failure("talent_not_committed")
	var snapshot := _view(committed.profile)
	var duplicate := bool(response.get("duplicate", false))
	if not duplicate:
		progression_committed.emit(_event(request_id, "talent_unlock", before, snapshot, 0, talent_id))
	return {"ok": true, "duplicate": duplicate, "transaction_id": request_id, "snapshot": snapshot}

## 同一技能的两种机制进化只能选一个；已付费的那一项不会因再次请求被回退。
func _exclusive_conflict(profile: Dictionary, talent: Dictionary) -> bool:
	var group := str(talent.get("exclusive_group", ""))
	if group.is_empty():
		return false
	for other_id: String in profile.allocations:
		if other_id == str(talent.get("id", "")):
			continue
		var other := _catalog.get_talent(other_id)
		if not other.is_empty() and str(other.get("exclusive_group", "")) == group:
			return true
	return false

func _read_authoritative_profile() -> Dictionary:
	if _catalog == null or not _read_profile.is_valid():
		return _failure("profile_port_missing")
	var response: Variant = _read_profile.call()
	if not response is Dictionary or response.get("ok") != true or not response.get("present") is bool:
		return _failure("profile_unavailable")
	if not response.present:
		return {"ok": true, "profile": PROFILE.default_state(_catalog.get_curve_id())}
	return TALENTS.resolve_profile(response.get("value"), _catalog)

func _view(profile: Dictionary) -> Dictionary:
	var snapshot := _catalog.get_curve_state(int(profile.total_xp))
	snapshot.merge({"schema": "shellstorm2.progression_view.v1", "schema_version": 1,
		"progression_revision": int(profile.progression_revision), "runtime_enabled": is_runtime_enabled(),
		"pending_xp": _ledger.pending_xp() if _accepted_settlement.is_empty() else 0,
		"spent_points": TALENTS.points_spent(profile),
		"unlocked_special_skill_ids": TALENTS.unlocked_special_skill_ids(profile, _catalog),
		"can_allocate": is_runtime_enabled() and _can_allocate.is_valid() and _can_allocate.call() == true})
	snapshot["available_points"] = int(snapshot.earned_points) - int(snapshot.spent_points)
	var nodes: Array[Dictionary] = []
	for talent: Dictionary in _catalog.get_talents():
		var reason := TALENTS.unlock_code(profile, talent, snapshot.available_points)
		if reason.is_empty() and _exclusive_conflict(profile, talent):
			reason = "exclusive_conflict"
		if reason.is_empty() and not snapshot.can_allocate:
			reason = "not_allowed"
		talent["rank"] = TALENTS.rank_for(profile, talent.id)
		talent["unlock_code"] = reason
		talent["missing_prerequisites"] = TALENTS.missing_prerequisites(profile, talent)
		nodes.append(talent)
	snapshot["nodes"] = nodes
	return snapshot

static func _event(transaction_id: String, cause: String, before: Dictionary, snapshot: Dictionary, xp_delta: int, talent_id: String) -> Dictionary:
	return {"transaction_id": transaction_id, "cause": cause, "revision": snapshot.progression_revision,
		"xp_delta": xp_delta, "old_level": before.level, "new_level": snapshot.level,
		"points_delta": int(snapshot.earned_points) - int(before.earned_points), "changed_talent_id": talent_id,
		"snapshot": snapshot.duplicate(true)}

static func _failure(code: String) -> Dictionary:
	return {"ok": false, "code": code}
