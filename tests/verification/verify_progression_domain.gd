extends Node
## Balancing values and executable abilities below are test fixtures only.

const CATALOG := preload("res://src/progression/domain/ProgressionCatalog.gd")
const EXPERIENCE := preload("res://src/progression/domain/ExperienceRules.gd")
const LEDGER := preload("res://src/progression/domain/RunExperienceLedger.gd")
const SERVICE := preload("res://src/progression/application/ProgressionService.gd")
const BRIDGE := preload("res://src/progression/integration/ProgressionRuntimeBridge3D.gd")
const PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const TALENTS := preload("res://src/progression/domain/TalentRules.gd")
const DESIGN_PATH := "res://docs/v0.1/design/talent_hex_mesh.json"
const ABILITIES := {
	"fixture_hp": {"kind": "modifier", "scopes": ["character"], "params": {"amount": {"min": 1, "max": 20, "integer": true}}},
	"fixture_trigger": {"kind": "trigger", "scopes": ["gun"], "params": {"seconds": {"min": 0.1, "max": 3.0}}},
	"fixture_skill": {"kind": "skill", "scopes": ["character"], "params": {"skill_id": {"ids": ["fixture_screen"]}}},
}

class MemoryPort:
	var profile: Dictionary = {}
	var present := false
	var allow := true
	var fail := false
	var pretend_success := false
	var attempts := 0
	var writes := 0

	func read() -> Dictionary:
		return {"ok": true, "present": present, "value": profile.duplicate(true)}

	func can_allocate() -> bool:
		return allow

	func commit(candidate: Dictionary) -> Dictionary:
		attempts += 1
		if fail:
			return {"ok": false, "code": "save_failed"}
		if pretend_success:
			return {"ok": true, "duplicate": false}
		var current := profile if present else PROFILE.default_state("fixture_curve")
		var result := PROFILE.apply_candidate(current, candidate)
		if result.ok and not result.duplicate:
			profile = result.profile
			present = true
			writes += 1
		return {"ok": true, "duplicate": result.duplicate} if result.ok else result

var checks := 0
var failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error("PROGRESSION_DOMAIN_FAIL: " + message)

static func _effect(amount := 1) -> Dictionary:
	return {"effect_type": "fixture_hp", "scope": "character", "params": {"amount": amount}}

static func _node(id: String, q: int, kind: String, branch: String, all_ids: Array, any_ids: Array, effects: Array, max_rank := 1) -> Dictionary:
	return {"id": id, "q": q, "r": 0, "name": id, "kind": kind, "branch": branch, "cost": 1,
		"max_rank": max_rank, "status": "active", "requires_all": all_ids, "requires_any": any_ids, "effects": effects}

func _fixture() -> Dictionary:
	var a := _node("alpha", 0, "entry", "C", [], [], [_effect(4)], 2)
	var b := _node("beta", 1, "entry", "A", [], [], [_effect(7)])
	var join := _node("bridge", 2, "bridge", "", ["alpha", "beta"], [], [
		{"effect_type": "fixture_skill", "scope": "character", "params": {"skill_id": "fixture_screen"}},
		{"effect_type": "fixture_trigger", "scope": "gun", "params": {"seconds": 1.1}}])
	join["branches"] = ["C", "A"]
	var fork := _node("fork", 3, "ordinary", "A", ["beta"], ["bridge", "alpha"], [_effect()])
	var draft := _node("draft", 4, "ordinary", "C", ["alpha"], [], [])
	draft.status = "design_only"
	var expensive := _node("expensive", 5, "entry", "G", [], [], [_effect()])
	expensive.cost = 9
	return {"schema": CATALOG.SCHEMA, "catalog_schema_version": 1, "runtime_enabled": true,
		"rules_revision": "fixture-r1", "points_budget": 7, "xp_curve_id": "fixture_curve",
		"xp_curve": {"id": "fixture_curve", "max_level": 8, "points_per_level": 1, "xp_to_next": [10, 20, 10, 10, 10, 10, 10]},
		"xp_sources": {"kill": {"default": 10, "rare": 20}, "a|b": {"default": 1}, "a": {"default": 1}},
		"settlement_outcomes": {"extraction": 100, "death": 50, "abandon": 0},
		"gun_family_map": {"pistol": ["fixture_gun"]}, "talents": [a, b, join, fork, draft, expensive]}

static func _fact(run_id: String, event_id: String, content := "basic", kind := "kill") -> Dictionary:
	return {"run_id": run_id, "source_kind": kind, "source_event_id": event_id, "content_id": content, "xp_delta": 9000}

func _run() -> void:
	var raw := _fixture()
	var built := CATALOG.build(raw, ABILITIES)
	_check(built.ok, "fixture is a complete enabled ruleset: %s" % built.get("code", ""))
	if built.ok:
		var catalog := built.catalog as CATALOG
		_verify_catalog(raw, catalog)
		_verify_action(catalog)
		_verify_talents(catalog)
		_verify_frozen_effects(catalog)
	_verify_prototype_topology()
	if failures.is_empty():
		print("PROGRESSION_DOMAIN_OK: %d checks; topology, XP, idempotency, lock rules and frozen effects" % checks)
	get_tree().quit(0 if failures.is_empty() else 1)

func _verify_catalog(raw: Dictionary, catalog: CATALOG) -> void:
	_check(catalog.get_curve_state(0).level == 1 and catalog.get_curve_state(0).earned_points == 0, "missing progress starts Lv.1/0 points")
	_check(catalog.get_curve_state(9).level == 1 and catalog.get_curve_state(10).level == 2, "threshold boundary is inclusive")
	var middle := catalog.get_curve_state(35)
	_check(middle.level == 3 and middle.xp_into_level == 5 and middle.xp_to_next == 10 and middle.earned_points == 2, "cumulative XP is not confused with level progress")
	var full := catalog.get_curve_state(800)
	_check(full.at_cap and full.level == 8 and full.earned_points == 7 and full.xp_to_next == 0 and full.xp_into_level == 0, "above cap does not invent a level or threshold")
	var duplicate := catalog.get_talent("alpha")
	duplicate.effects[0].params.amount = 99
	_check(catalog.get_talent("alpha").effects[0].params.amount == 4, "catalog accessor gives an isolated copy")
	var absent := raw.duplicate(true)
	absent.erase("xp_curve")
	_check(not CATALOG.build(absent, ABILITIES).ok, "flipping the enable flag without a curve is not sufficient")
	var bad := raw.duplicate(true)
	bad.xp_curve.xp_to_next[0] = 1.9
	_check(CATALOG.build(bad, ABILITIES).code == "xp_curve_threshold_invalid", "fractional XP is rejected, not rounded")
	bad = raw.duplicate(true)
	bad.xp_sources.kill.default = true
	_check(CATALOG.build(bad, ABILITIES).code == "invalid_xp_amount", "bool does not count as XP")
	bad = raw.duplicate(true)
	bad.talents[0].effects[0].params.amount = INF
	_check(CATALOG.build(bad, ABILITIES).code == "invalid_talent_effect", "non-finite ability parameter is rejected")
	_check(CATALOG.build(raw).code == "invalid_talent_effect", "an unregistered effect cannot become purchasable")
	bad = raw.duplicate(true)
	bad.talents[0].effects[0]["node_path"] = "Actors/Player"
	_check(CATALOG.build(bad, ABILITIES).code == "invalid_talent_effect", "an effect cannot forward scene bindings through extra fields")
	bad = raw.duplicate(true)
	bad.talents[0]["owner"] = self
	_check(CATALOG.build(bad, ABILITIES).code == "invalid_catalog_values", "catalog rejects referenced objects rather than copying them into a view")
	bad = raw.duplicate(true)
	bad.talents[1].q = bad.talents[0].q
	_check(CATALOG.build(bad, ABILITIES).code == "duplicate_talent_position", "two talents cannot occupy one cell")
	bad = raw.duplicate(true)
	bad.talents[1].id = bad.talents[0].id
	_check(CATALOG.build(bad, ABILITIES).code == "duplicate_talent_id", "duplicate stable IDs are rejected")
	bad = raw.duplicate(true)
	bad.talents[3].requires_any = ["absent"]
	_check(CATALOG.build(bad, ABILITIES).code == "missing_prerequisite", "unknown prerequisite is not skipped")
	bad = raw.duplicate(true)
	bad.talents[0].kind = "ordinary"
	bad.talents[0].requires_all = ["fork"]
	_check(CATALOG.build(bad, ABILITIES).code == "prerequisite_cycle", "cycle through an OR edge is rejected")
	bad = raw.duplicate(true)
	bad.talents[2].requires_all = ["alpha"]
	_check(CATALOG.build(bad, ABILITIES).code == "invalid_two_branch_bridge", "bridge cannot be authored with one incoming branch")
	bad = raw.duplicate(true)
	bad.talents[0].status = "design_only"
	_check(CATALOG.build(bad, ABILITIES).code == "inactive_prerequisite", "cannot charge points behind an unimplemented capability")
	bad = raw.duplicate(true)
	bad.gun_family_map["other"] = ["fixture_gun"]
	_check(CATALOG.build(bad, ABILITIES).code == "duplicate_or_invalid_gun", "a gun ID cannot belong to two families")
	_check(EXPERIENCE.settle_xp(11, 50) == 5 and EXPERIENCE.settle_xp(11, 0) == 0, "settlement policy applies deterministic integer rounding")

func _verify_action(catalog: CATALOG) -> void:
	var port := MemoryPort.new()
	var service := SERVICE.new()
	_check(service.configure(catalog, port.read, port.can_allocate, port.commit).ok, "service accepts ports without a scene owner")
	var signals_seen: Array[Dictionary] = []
	var pending_seen: Array[Dictionary] = []
	service.progression_committed.connect(func(payload: Dictionary) -> void: signals_seen.append(payload))
	service.run_experience_changed.connect(func(payload: Dictionary) -> void: pending_seen.append(payload))
	var run_id := "action:001"
	var tx := PROFILE.settlement_id(run_id)
	_check(service.begin_run(run_id).ok, "a newly created run can begin")
	_check(service.record_experience_fact(_fact("foreign", "1")).code == "run_id_mismatch", "foreign facts are dropped")
	var first := service.record_experience_fact(_fact(run_id, "1", "rare"))
	_check(first.ok and first.xp_delta == 20 and pending_seen.size() == 1 and pending_seen[0].pending_xp == 20 and port.writes == 0, "only the directory resolves XP; no eager save or upgrade event")
	var repeat := service.record_experience_fact(_fact(run_id, "1", "rare"))
	_check(repeat.ok and repeat.duplicate and repeat.xp_delta == 0 and pending_seen.size() == 1, "repeat does not emit or add XP")
	_check(service.record_experience_fact(_fact(run_id, "1")).code == "experience_fact_conflict", "same event with different content is a conflict")
	_check(service.record_experience_fact(_fact(run_id, "b|c", "basic", "a")).ok and service.record_experience_fact(_fact(run_id, "c", "basic", "a|b")).ok, "event tuple is collision-free with separators")
	_check(service.record_experience_fact(_fact(run_id, "2")).ok and service.get_progression_view().snapshot.pending_xp == 32, "different events accumulate pending XP")
	_check(service.begin_run("other").code == "run_already_bound", "cannot silently overwrite an active ledger")
	var saved := service.export_run_ledger()
	var tampered := saved.duplicate(true)
	tampered.grants[0].amount = 123
	var ledger := LEDGER.new()
	_check(ledger.restore_state(tampered, run_id, catalog).code == "invalid_experience_grant" and not ledger.is_active(), "restoring a damaged ledger is all-or-nothing")
	_check(ledger.restore_state(saved, "different", catalog).code == "run_ledger_identity_mismatch", "wrong run cannot adopt grants")
	_check(ledger.restore_state(saved, run_id, catalog).ok and ledger.pending_xp() == 32 and ledger.record_experience_fact(_fact(run_id, "1", "rare"), catalog).duplicate, "dedupe index is rebuilt from the only persisted grant list")
	_check(service.plan_progression_for_settlement("extraction", "random-transaction").code == "settlement_identity_mismatch", "a settlement cannot fabricate a process-local ID")
	var plan := service.plan_progression_for_settlement("extraction", tx)
	_check(plan.ok and plan.preview.new_level == 3 and plan.preview.points_delta == 2 and not port.present and signals_seen.is_empty() and not plan.candidate.has("profile"), "settlement only plans a narrow candidate and a cross-level preview")
	_check(service.accept_settlement_commit("extraction", tx, true).code == "settlement_not_committed" and not service.finish_run_handoff(run_id), "a reported success without a stored receipt does not consume the ledger")
	var death := service.plan_progression_for_settlement("death", tx)
	var abandon := service.plan_progression_for_settlement("abandon", tx)
	_check(death.ok and death.candidate.xp_delta == 16 and abandon.ok and abandon.candidate.xp_delta == 0, "distinct outcomes are injected; zero XP still has a terminal identity")
	port.fail = true
	_check(not port.commit(plan.candidate).ok and not port.present and service.export_run_ledger() == saved, "failed host commit leaves both owners untouched")
	port.fail = false
	_check(port.commit(plan.candidate).ok and port.writes == 1 and port.profile.settled_run_receipts.has(run_id), "only the host commits; permanent receipt is keyed by run ID")
	_check(port.commit(death.candidate).code == "settlement_identity_conflict" and port.writes == 1, "success and death compete for the same terminal identity")
	var accepted := service.accept_settlement_commit("extraction", tx, true)
	_check(accepted.ok and accepted.snapshot.total_xp == 32 and signals_seen.size() == 1 and signals_seen[0].new_level == 3, "first committed receipt drives upgrade feedback")
	_check(service.accept_settlement_commit("extraction", tx, true).ok and signals_seen.size() == 1 and not service.export_run_ledger().is_empty(), "failed handoff can retry; feedback cannot replay")
	_check(accepted.snapshot.pending_xp == 0, "already banked XP is no longer shown as pending even as the ledger remains for handoff")
	_check(service.record_experience_fact(_fact(run_id, "late")).code == "run_already_settled", "receipt closes the pending XP feed")
	var after_restart := SERVICE.new()
	after_restart.configure(catalog, port.read, port.can_allocate, port.commit)
	after_restart.progression_committed.connect(func(payload: Dictionary) -> void: signals_seen.append(payload))
	_check(after_restart.begin_run(run_id).code == "run_already_settled" and after_restart.restore_run_ledger(run_id, saved).ok, "restart accepts only a matching run ledger with the durable receipt")
	_check(after_restart.plan_progression_for_settlement("extraction", tx).duplicate and after_restart.accept_settlement_commit("extraction", tx, false).ok and signals_seen.size() == 1, "reload and receipt replay are silent")
	var earlier := saved.duplicate(true)
	earlier.grants.pop_back()
	var delayed := SERVICE.new()
	delayed.configure(catalog, port.read)
	_check(delayed.restore_run_ledger(run_id, earlier).ok and delayed.plan_progression_for_settlement("extraction", tx).code == "settlement_identity_conflict", "an older checkpoint must not compute a different second payout")
	_check(delayed.accept_settlement_commit("death", tx, false).code == "settlement_identity_conflict" and delayed.accept_settlement_commit("extraction", tx, false).ok and delayed.finish_run_handoff(run_id) and port.writes == 1, "older checkpoint may finish the original committed outcome but cannot award XP again")
	_check(not service.finish_run_handoff("other") and service.finish_run_handoff(run_id) and service.export_run_ledger().is_empty(), "only confirmed handoff for this run drops temporary progress")

func _verify_talents(catalog: CATALOG) -> void:
	var port := MemoryPort.new()
	port.present = true
	port.profile = PROFILE.default_state("fixture_curve")
	port.profile.total_xp = 80
	var service := SERVICE.new()
	service.configure(catalog, port.read, port.can_allocate, port.commit)
	var events: Array[Dictionary] = []
	service.progression_committed.connect(func(payload: Dictionary) -> void: events.append(payload))
	_check(service.request_talent_unlock("bridge", 0, 0, "b00").code == "missing_prerequisite", "bridge requires both branches")
	_check(service.request_talent_unlock("draft", 0, 0, "draft").code == "design_only" and service.request_talent_unlock("expensive", 0, 0, "cost").code == "insufficient_points", "drafts and unaffordable nodes do not charge")
	port.allow = false
	_check(service.request_talent_unlock("alpha", 0, 0, "a00").code == "not_allowed" and port.attempts == 0, "live host permission gates spending")
	port.allow = true
	port.fail = true
	_check(service.request_talent_unlock("alpha", 0, 0, "a00").code == "save_failed" and port.profile.allocations.is_empty() and events.is_empty(), "unconfirmed talent write is not applied or announced")
	port.fail = false
	port.pretend_success = true
	_check(service.request_talent_unlock("alpha", 0, 0, "a00").code == "talent_not_committed" and events.is_empty(), "port must actually commit before the app publishes")
	port.pretend_success = false
	_check(service.request_talent_unlock("alpha", 0, 0, "a00").ok and int(port.profile.progression_revision) == 1 and events.size() == 1, "first valid allocation increments its own revision and publishes once")
	_check(service.request_talent_unlock("bridge", 0, 1, "b00").code == "missing_prerequisite" and service.get_progression_view().snapshot.unlocked_special_skill_ids.is_empty(), "a single side cannot grant a skill")
	_check(service.request_talent_unlock("fork", 0, 1, "f00").code == "missing_prerequisite", "AND plus OR require the AND even if an OR candidate is already lit")
	_check(service.request_talent_unlock("alpha", 1, 1, "a01").ok and TALENTS.points_spent(port.profile) == 2, "later ranks append paid points, never overwrite history")
	var attempts := port.attempts
	_check(service.request_talent_unlock("alpha", 0, 0, "a00").duplicate and port.attempts == attempts and events.size() == 2, "same original request replays even after another rank and revision")
	_check(service.request_talent_unlock("beta", 0, 2, "a00").code == "request_identity_conflict", "same request ID cannot repoint to another talent")
	var stale := service.request_talent_unlock("beta", 0, 0, "beta_stale")
	_check(stale.code == "revision_conflict" and stale.snapshot.progression_revision == 2 and port.attempts == attempts, "stale panel receives the authoritative projection")
	_check(service.request_talent_unlock("beta", 0, 2, "beta").ok and service.get_progression_view().snapshot.unlocked_special_skill_ids.is_empty(), "having both sides does not auto-purchase a bridge")
	_check(service.request_talent_unlock("bridge", 0, 3, "bridge").ok and service.get_progression_view().snapshot.unlocked_special_skill_ids == ["fixture_screen"], "only committed bridge unlocks the registered skill ID")
	_check(service.request_talent_unlock("fork", 0, 4, "fork").ok, "combined AND/OR evaluates both sets")
	var view: Dictionary = service.get_progression_view().snapshot
	view.nodes[0].effects[0].params.amount = 99
	view.unlocked_special_skill_ids.clear()
	_check(service.get_progression_view().snapshot.unlocked_special_skill_ids.size() == 1 and not service.get_progression_view().snapshot.has("profile") and catalog.get_talent("alpha").effects[0].params.amount == 4, "presentation values cannot mutate the directory, stored data or eligibility")
	var valid_payload := port.profile.duplicate(true)
	port.profile.xp_curve_id = "old-unsupported-curve"
	_check(service.request_talent_unlock("expensive", 0, 5, "x").code == "unsupported_xp_curve", "must not reinterpret a saved curve")
	port.profile = valid_payload.duplicate(true)
	port.profile.allocations["unknown_paid_talent"] = [{"rank": 1, "paid_points": 1, "request_id": "unknown", "expected_progression_revision": 5}]
	port.profile.progression_revision = 6
	_check(service.get_progression_view().code == "unsupported_allocation" and port.profile.allocations.has("unknown_paid_talent"), "unknown paid facts are preserved and block progression writes")
	port.profile = {"schema_version": 9, "data": [1, 2]}
	_check(service.get_progression_view().code == "unsupported_profile_schema", "present unsupported child is not a default empty profile")

func _verify_frozen_effects(catalog: CATALOG) -> void:
	var port := MemoryPort.new()
	port.present = true
	port.profile = PROFILE.default_state("fixture_curve")
	port.profile.total_xp = 50
	var service := SERVICE.new()
	service.configure(catalog, port.read, port.can_allocate, port.commit)
	var bridge := BRIDGE.new()
	_check(bridge.configure(catalog, service).ok and bridge.begin_run("frozen_run", "fixture_map").ok, "bridge binds the supplied service and freezes first-run profile revision")
	_check(service.request_talent_unlock("alpha", 0, 0, "mid_run").ok and bridge.get_active_effects().modifiers.is_empty(), "committed new effects never alter an already running action")
	var state := bridge.export_run_state()
	var restored_service := SERVICE.new()
	restored_service.configure(catalog, port.read, port.can_allocate, port.commit)
	var restored := BRIDGE.new()
	restored.configure(catalog, restored_service)
	_check(restored.restore_run("frozen_run", "other_map", state).code == "invalid_run_effect_snapshot", "cannot restore another map's run")
	var damaged := state.duplicate(true)
	damaged.active_effects.run_id = "other_run"
	_check(restored.restore_run("frozen_run", "fixture_map", damaged).code == "invalid_run_effect_snapshot", "cannot attach effects from another run")
	_check(restored.restore_run("frozen_run", "fixture_map", state).ok and restored.get_active_effects().modifiers.is_empty(), "resume uses frozen effects, not the current profile")
	var next_service := SERVICE.new()
	next_service.configure(catalog, port.read, port.can_allocate, port.commit)
	var next_run := BRIDGE.new()
	next_run.configure(catalog, next_service)
	_check(next_run.begin_run("next_run", "fixture_map").ok and next_run.get_active_effects().modifiers.size() == 1, "next action receives the new effect once")
	var copy := next_run.get_active_effects()
	copy.modifiers.clear()
	_check(next_run.get_active_effects().modifiers.size() == 1, "freeze is a read-only copy")
	var resumed_service := SERVICE.new()
	resumed_service.configure(catalog, port.read)
	var resumed := BRIDGE.new()
	resumed.configure(catalog, resumed_service)
	var frozen := next_run.export_run_state()
	var duplicate := frozen.duplicate(true)
	duplicate.active_effects.modifiers.append(duplicate.active_effects.modifiers[0].duplicate(true))
	_check(resumed.restore_run("next_run", "fixture_map", duplicate).code == "invalid_run_effect_snapshot", "reloading cannot duplicate one talent's modifier")
	var unknown := frozen.duplicate(true)
	unknown.active_effects.modifiers[0].source_talent_id = "unknown"
	_check(resumed.restore_run("next_run", "fixture_map", unknown).code == "invalid_run_effect_snapshot", "reloading cannot introduce a false effect source")
	var from_json: Variant = JSON.parse_string(JSON.stringify(frozen))
	_check(resumed.restore_run("next_run", "fixture_map", from_json).ok and resumed.get_active_effects().modifiers.size() == 1, "authored modifier survives JSON checkpoint normalization")

func _verify_prototype_topology() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DESIGN_PATH))
	_check(raw is Dictionary and raw.get("status") == "design_only" and raw.get("budget") == 99, "frozen design data stays a draft and carries exactly 99 points")
	if not raw is Dictionary:
		return
	var preview := _fixture()
	preview.runtime_enabled = false
	preview.points_budget = raw.budget
	preview.talents = raw.nodes
	var result := CATALOG.build(preview)
	_check(result.ok and not result.catalog.is_runtime_enabled(), "design graph can be validated but cannot supply production XP")
	if not result.ok:
		return
	var catalog := result.catalog as CATALOG
	var counts := {"C": 0, "A": 0, "G": 0, "bridge": 0, "entry": 0}
	var edges := 0
	var costs_valid := true
	for talent: Dictionary in catalog.get_talents():
		var branch: String = "bridge" if talent.kind == "bridge" else talent.branch
		counts[branch] = int(counts.get(branch, 0)) + 1
		if talent.kind == "entry":
			counts.entry += 1
		edges += talent.requires_all.size() + talent.requires_any.size()
		costs_valid = costs_valid and talent.cost == 1 and talent.max_rank == 1
	_check(catalog.get_talents().size() == 120 and counts == {"C": 39, "A": 39, "G": 39, "bridge": 3, "entry": 3} and edges == 207 and costs_valid, "120 single-rank cells, 207 edges and three two-branch bridges")
	var memory := MemoryPort.new()
	var service := SERVICE.new()
	service.configure(catalog, memory.read, memory.can_allocate, memory.commit)
	var view: Dictionary = service.get_progression_view().snapshot
	_check(view.level == 1 and view.earned_points == 0 and view.nodes.size() == 120 and not view.can_allocate and view.unlocked_special_skill_ids.is_empty(), "draft projection is read-only and grants nothing")
	_check(service.begin_run("draft_run").code == "runtime_disabled" and service.request_talent_unlock("talent_hex_c_13", 0, 0, "draft_intent").code == "runtime_disabled" and memory.attempts == 0, "disabled catalog cannot record XP or spend")
	# Promote a deep copy ONLY in this test, with synthetic effects and thresholds.
	var fixture := _fixture()
	fixture.talents = raw.nodes.duplicate(true)
	fixture.points_budget = raw.budget
	fixture.xp_curve.max_level = 101
	fixture.xp_curve.xp_to_next = []
	for _level in 100:
		fixture.xp_curve.xp_to_next.append(1)
	for talent: Dictionary in fixture.talents:
		talent.status = "active"
		talent["effects"] = [_effect()]
	var built := CATALOG.build(fixture, ABILITIES)
	_check(built.ok, "the full draft graph is exercisable with entirely synthetic content")
	if not built.ok:
		return
	catalog = built.catalog as CATALOG
	_check(catalog.get_curve_state(999).earned_points == 99, "catalog caps derived points at 99 even with a superseding test level")
	for bridge_id: String in raw.computed.shortest_bridges:
		var route: Dictionary = raw.computed.shortest_bridges[bridge_id]
		var paid := _exercise_route(route.steps, catalog)
		_check(paid == 15 and route.steps[-1] == bridge_id, "single bridge witness spends exactly 15: " + bridge_id)
	_check(_exercise_route(raw.computed.shortest_all_bridges.steps, catalog) == 30, "three-bridge witness spends exactly 30 unique points")
	var profile := PROFILE.default_state("fixture_curve")
	profile.total_xp = 100
	var spend := 0
	while spend < 99:
		var next_id := ""
		for talent: Dictionary in catalog.get_talents():
			if TALENTS.unlock_code(profile, talent, 99 - spend).is_empty():
				next_id = talent.id
				break
		if next_id.is_empty():
			break
		var result_at_rank := PROFILE.apply_candidate(profile, _unlock_fixture(profile, next_id))
		if not result_at_rank.ok:
			break
		profile = result_at_rank.profile
		spend += 1
	_check(spend == 99 and profile.allocations.size() == 99 and catalog.get_talents().size() - spend == 21, "budget leaves 21 of the 120 cells unbought")

static func _unlock_fixture(profile: Dictionary, talent_id: String) -> Dictionary:
	return {"kind": "talent_unlock", "schema_version": 1, "transaction_id": "fixture:" + talent_id,
		"talent_id": talent_id, "expected_rank": 0, "expected_progression_revision": profile.progression_revision, "paid_points": 1}

static func _exercise_route(steps: Array, catalog: CATALOG) -> int:
	var profile := PROFILE.default_state("fixture_curve")
	profile.total_xp = 100
	var spent := 0
	for id: String in steps:
		if not TALENTS.unlock_code(profile, catalog.get_talent(id), 99 - spent).is_empty():
			return -1
		var applied := PROFILE.apply_candidate(profile, _unlock_fixture(profile, id))
		if not applied.ok:
			return -1
		profile = applied.profile
		spent += 1
	return spent
