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
const LIVE_PATH := "res://data/progression/character_catalog.json"
const LEGACY_ROOT := "talent_hex_c_13"
const LEGACY_CHILD := "talent_hex_c_12"
const BRIDGE_ID := "talent_bridge_emergency_screen"
const ABILITIES := {
	"fixture_hp": {"kind": "modifier", "scopes": ["character"], "params": {"amount": {"min": 1, "max": 20, "integer": true}}},
	"fixture_trigger": {"kind": "trigger", "scopes": ["character"], "params": {"seconds": {"min": 0.1, "max": 3.0}}},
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
	var catalog: CATALOG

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
		if catalog != null:
			var resolved := TALENTS.resolve_profile(current, catalog)
			if not resolved.ok:
				return resolved
			current = resolved.profile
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
		{"effect_type": "fixture_trigger", "scope": "character", "params": {"seconds": 1.1}}])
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
		"talents": [a, b, join, fork, draft, expensive]}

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
	_verify_r10_compatibility()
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
	bad["gun_family_map"] = {"pistol": ["fixture_gun"]}
	_check(CATALOG.build(bad, ABILITIES).code == "weapon_progression_not_supported", "character progression rejects a gun family")
	var effect := _effect()
	effect.scope = "gun"
	_check(not (CATALOG.build(raw, ABILITIES).catalog as CATALOG).validate_effect(effect), "character catalog rejects a firearm effect")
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
	_check(raw is Dictionary and raw.get("status") == "design_only" and int(raw.get("budget", 0)) == 99 and raw.get("concept_source", "").contains("r11"), "r11 design remains a draft with a 99-point budget")
	if not raw is Dictionary:
		return
	var preview := _fixture()
	preview.runtime_enabled = false
	preview.points_budget = raw.budget
	preview.talents = raw.nodes
	for node: Dictionary in preview.talents:
		node.status = "design_only"
	var result := CATALOG.build(preview)
	_check(result.ok and not result.catalog.is_runtime_enabled(), "character design validates without enabling XP")
	if not result.ok:
		return
	var catalog := result.catalog as CATALOG
	var edges := 0
	var entries := 0
	var bridges := 0
	var total_cost := 0
	var all_design_only := true
	var topics: Dictionary = {}
	for talent: Dictionary in catalog.get_talents():
		var is_bridge: bool = talent.kind == "bridge"
		all_design_only = all_design_only and talent.status == CATALOG.DISABLED
		edges += talent.requires_all.size() + talent.requires_any.size()
		entries += int(talent.kind == "entry")
		bridges += int(is_bridge)
		total_cost += int(talent.cost) * int(talent.max_rank)
		topics[str(talent.topic)] = int(topics.get(str(talent.topic), 0)) + 1
		for id: String in talent.requires_all + talent.requires_any:
			_check(catalog.get_talent(id).topic == talent.topic, "draft prerequisite stays within its theme: " + str(talent.id))
	_check(catalog.get_talents().size() == 156 and entries >= 6 and bridges == 15 and edges == 171 and total_cost >= 268 and all_design_only, "r11 draft contains 15 skill bridges, multi-rank nodes and no live action")
	_check(topics == {"生存": 49, "输出": 35, "机动探索": 72}, "r11 draft keeps the three authored topic budgets")
	var memory := MemoryPort.new()
	var service := SERVICE.new()
	service.configure(catalog, memory.read, memory.can_allocate, memory.commit)
	var view: Dictionary = service.get_progression_view().snapshot
	_check(view.level == 1 and view.earned_points == 0 and view.nodes.size() == 156 and not view.can_allocate and view.unlocked_special_skill_ids.is_empty(), "draft projection cannot grant a skill or XP")
	_check(service.begin_run("draft_run").code == "runtime_disabled" and service.request_talent_unlock(LEGACY_ROOT, 0, 0, "draft_intent").code == "runtime_disabled" and memory.attempts == 0, "disabled catalog cannot record XP or spend")

func _verify_r10_compatibility() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIVE_PATH))
	_check(raw is Dictionary, "r11 runtime data is available to the isolated domain")
	if not raw is Dictionary:
		return
	# Replace only executable effects in the fixture copy; compatibility graphs
	# and authored design-only nodes remain structurally visible.
	for node: Dictionary in raw.talents:
		if node.status == "active":
			node.effects = [_effect(4)] if node.kind != "bridge" else [
				{"effect_type": "fixture_skill", "scope": "character", "params": {"skill_id": "fixture_screen"}}]
	for node: Dictionary in raw.previous.talents:
		if node.status == "active":
			node.effects = [_effect(4)] if node.kind != "bridge" else [
				{"effect_type": "fixture_skill", "scope": "character", "params": {"skill_id": "fixture_screen"}}]
	var built := CATALOG.build(raw, ABILITIES)
	_check(built.ok, "r11, r10 previous and r7 legacy catalogs validate: %s" % built.get("code", ""))
	if not built.ok:
		return
	var catalog := built.catalog as CATALOG
	var previous := catalog.get_previous_catalog()
	var legacy := catalog.get_legacy_catalog()
	_check(catalog.get_rules_revision() == "character-r11" and catalog.get_curve_id() == "character_r11_curve" and catalog.get_curve_state(459).earned_points == 58 and catalog.get_curve_state(460).earned_points == 59 and catalog.get_curve_state(1000).level == 100 and catalog.get_curve_state(1000).earned_points == 99, "r11 caps at level 100 and 99 points at 1000 XP")
	_check(previous != null and previous.get_rules_revision() == "character-r10" and previous.get_curve_id() == "character_r10_curve" and previous.get_talents().size() == 72 and previous.get_curve_state(460).level == 60, "r10 previous catalog remains separate and validates old nodes")
	_check(legacy != null and legacy.get_legacy_catalog() == null and legacy.get_rules_revision() == "character-r7" and legacy.get_curve_id() == "character_r7_curve" and legacy.get_talents().size() == 39 and legacy.get_talent(BRIDGE_ID).is_empty(), "r7 catalog is separate, has only the old cells and never recurses")
	if legacy == null:
		return
	var legacy_edges := 0
	var legacy_entries := 0
	var legacy_nodes_ok := true
	for node: Dictionary in legacy.get_talents():
		legacy_edges += node.requires_all.size() + node.requires_any.size()
		legacy_entries += int(node.kind == "entry")
		legacy_nodes_ok = legacy_nodes_ok and node.branch == "C" and int(node.cost) == 1 and int(node.max_rank) == 1 and node.effects == catalog.get_talent(node.id).effects
	_check(legacy_nodes_ok and legacy_edges == 67 and legacy_entries == 1, "legacy preserves original edges, prices, ranks and effects")
	var full_legacy := PROFILE.default_state(legacy.get_curve_id())
	full_legacy.total_xp = 12012
	while full_legacy.allocations.size() < 39:
		var added := false
		for node: Dictionary in legacy.get_talents():
			if not TALENTS.unlock_code(full_legacy, node, 39 - TALENTS.points_spent(full_legacy)).is_empty():
				continue
			var next := PROFILE.apply_candidate(full_legacy, _unlock_fixture(full_legacy, node.id))
			if next.ok:
				full_legacy = next.profile
				added = true
		if not added:
			break
	_check(full_legacy.allocations.size() == 39 and TALENTS.resolve_profile(full_legacy, catalog).ok, "a historically full r7 tree remains valid after migration")
	var bad := (raw as Dictionary).duplicate(true)
	bad.legacy.xp_curve.xp_to_next[0] = 79
	_check(not CATALOG.build(bad, ABILITIES).ok, "invalid legacy curve rejects the catalog before use")
	bad = raw.duplicate(true)
	bad.legacy.talents[LEGACY_CHILD].requires_all = [BRIDGE_ID]
	_check(CATALOG.build(bad, ABILITIES).get("code") == "missing_prerequisite", "legacy graph cannot borrow a new bridge as its prerequisite")
	_verify_migration(catalog, legacy)
	_verify_budget(catalog)
	_verify_exclusive_choice(catalog)

func _verify_migration(catalog: CATALOG, legacy: CATALOG) -> void:
	var old := PROFILE.default_state(legacy.get_curve_id())
	old.total_xp = 172
	old.progression_revision = 1
	old.settled_run_receipts["legacy_bank"] = {"transaction_id": PROFILE.settlement_id("legacy_bank"), "outcome": "extraction", "xp_delta": 172}
	old = PROFILE.apply_candidate(old, _unlock_fixture(old, LEGACY_ROOT)).profile
	old = PROFILE.apply_candidate(old, _unlock_fixture(old, LEGACY_CHILD)).profile
	var result := TALENTS.resolve_profile(old, catalog)
	_check(result.ok and result.profile.xp_curve_id == catalog.get_curve_id() and result.profile.legacy_migration == {"curve_id": legacy.get_curve_id(), "cutoff_revision": 3, "total_xp": 172} and result.profile.allocations == old.allocations and result.profile.settled_run_receipts == old.settled_run_receipts and result.profile.progression_revision == 3 and old.xp_curve_id == legacy.get_curve_id() and not old.has("legacy_migration"), "migration is a copy retaining all committed facts and its cutoff")
	if not result.ok:
		return
	var broken := old.duplicate(true)
	broken.allocations[LEGACY_ROOT][0].paid_points = 2
	_check(TALENTS.resolve_profile(broken, catalog).get("code") == "invalid_point_cost", "old allocation must preserve the paid price")
	broken = old.duplicate(true)
	broken.allocations.erase(LEGACY_ROOT)
	_check(TALENTS.resolve_profile(broken, catalog).get("code") == "invalid_allocation_order", "old allocation must have its original prerequisite")
	broken = old.duplicate(true)
	broken.total_xp = 171
	broken.settled_run_receipts.clear()
	_check(TALENTS.resolve_profile(broken, catalog).get("code") == "invalid_point_balance", "r10 budget cannot launder old overspending")
	var mixed: Dictionary = result.profile
	_check(TALENTS.resolve_profile(JSON.parse_string(JSON.stringify(mixed)), catalog).ok, "已迁移档可经过 JSON 往返再次校验")
	for marker: Variant in [null, {}, {"curve_id": "wrong", "cutoff_revision": 3, "total_xp": 172}, {"curve_id": legacy.get_curve_id(), "cutoff_revision": 4, "total_xp": 172}, {"curve_id": legacy.get_curve_id(), "cutoff_revision": 3, "total_xp": 173}]:
		broken = mixed.duplicate(true)
		broken.legacy_migration = marker
		_check(TALENTS.resolve_profile(broken, catalog).get("code") == "invalid_legacy_migration", "malformed or inconsistent migration marker is rejected")
	broken = PROFILE.apply_candidate(mixed, _unlock_fixture(mixed, "talent_hex_c_14")).profile
	_check(TALENTS.resolve_profile(broken, catalog).get("code") == "invalid_allocation_order", "allocation at the cutoff must satisfy current prerequisites")
	broken = PROFILE.apply_candidate(mixed, _unlock_fixture(mixed, BRIDGE_ID, 2)).profile
	broken.legacy_migration.cutoff_revision = 4
	_check(TALENTS.resolve_profile(broken, catalog).get("code") == "unsupported_allocation", "moving the marker cannot grandfather a new bridge")
	broken = mixed.duplicate(true)
	broken.allocations[LEGACY_CHILD][0].paid_points = 2
	_check(TALENTS.resolve_profile(broken, catalog).get("code") == "invalid_point_cost", "persisted marker never bypasses revalidation of historical prices")
	var memory := MemoryPort.new()
	memory.catalog = catalog
	memory.profile = old
	memory.present = true
	var service := SERVICE.new()
	service.configure(catalog, memory.read, memory.can_allocate, memory.commit)
	_check(service.get_progression_view().ok and memory.writes == 0 and memory.profile.xp_curve_id == legacy.get_curve_id() and not service.is_special_skill_unlocked("fixture_screen"), "reading an old save never writes, adds ranks or grants a skill")
	_check(service.request_talent_unlock("talent_hex_c_23", 0, 3, "new_root").ok and service.request_talent_unlock("talent_hex_c_14", 0, 4, "new_child").ok and memory.writes == 2 and memory.profile.legacy_migration == mixed.legacy_migration and service.get_progression_view().ok, "new prerequisites and a stable cutoff are persisted by normal commits")
	_verify_legacy_run(catalog, legacy, old, memory)

func _verify_legacy_run(catalog: CATALOG, legacy: CATALOG, old: Dictionary, memory: MemoryPort) -> void:
	var run_id := "legacy_action"
	var old_port := MemoryPort.new()
	old_port.present = true
	old_port.profile = old
	var old_service := SERVICE.new()
	old_service.configure(legacy, old_port.read)
	var old_bridge := BRIDGE.new()
	old_bridge.configure(legacy, old_service)
	_check(old_bridge.begin_run(run_id, "fixture_map").ok and old_service.record_experience_fact(_fact(run_id, "legacy_kill", "normal")).ok, "r7 action produces a real old frozen snapshot and ledger")
	var state := old_bridge.export_run_state()
	if state.is_empty():
		return
	var service := SERVICE.new()
	service.configure(catalog, memory.read, memory.can_allocate, memory.commit)
	var bridge := BRIDGE.new()
	bridge.configure(catalog, service)
	var broken := state.duplicate(true)
	broken.rules_revision = "unknown_revision"
	_check(not bridge.restore_run(run_id, "fixture_map", broken).ok, "unknown action rules are rejected")
	broken = state.duplicate(true)
	broken.active_effects.rules_revision = catalog.get_rules_revision()
	_check(not bridge.restore_run(run_id, "fixture_map", broken).ok, "mixed action and effect revision tags are rejected")
	broken = state.duplicate(true)
	broken.active_effects.modifiers[0].source_talent_id = "talent_character_vital_reserve"
	_check(not bridge.restore_run(run_id, "fixture_map", broken).ok, "a new effect source cannot pass r7 snapshot validation")
	broken = state.duplicate(true)
	broken.grants[0].amount += 1
	_check(not bridge.restore_run(run_id, "fixture_map", broken).ok and bridge.export_run_state().is_empty(), "a damaged r7 grant rejects the entire restore")
	var restored := bridge.restore_run(run_id, "fixture_map", state)
	_check(restored.ok, "r7 action restores after failed attempts")
	if not restored.ok:
		return
	var upgraded := state.duplicate(true)
	upgraded.rules_revision = catalog.get_rules_revision()
	upgraded.active_effects.rules_revision = catalog.get_rules_revision()
	_check(bridge.export_run_state() == upgraded and bridge.get_active_effects().modifiers.size() == 2, "only revision tags change and newer profile effects never leak into the old action")
	var reopened_service := SERVICE.new()
	reopened_service.configure(catalog, memory.read)
	var reopened := BRIDGE.new()
	reopened.configure(catalog, reopened_service)
	_check(reopened.restore_run(run_id, "fixture_map", JSON.parse_string(JSON.stringify(upgraded))).ok, "upgraded checkpoint can be reloaded as r10 without applying additional effects")
	_check(service.record_experience_fact(_fact(run_id, "legacy_kill", "normal")).duplicate and service.record_experience_fact(_fact(run_id, "new_clear", "combat", "clear")).ok, "restored ledger dedupes old grants and accepts current facts")
	var plan := service.plan_progression_for_settlement("extraction", PROFILE.settlement_id(run_id))
	_check(plan.ok and plan.candidate.xp_delta == 20 and memory.commit(plan.candidate).ok and service.accept_settlement_commit("extraction", PROFILE.settlement_id(run_id), true).ok and memory.profile.total_xp == 192 and memory.profile.legacy_migration.total_xp == 172, "old action settles once using the original rates and preserves the cutoff XP")

func _verify_exclusive_choice(catalog: CATALOG) -> void:
	var wanted := ["talent_skill_drive_boost", "talent_skill_drive_boost_uses", "talent_skill_drive_boost_evolve_b"]
	var ancestors := {}
	for id: String in wanted:
		_collect_ancestors(catalog, id, ancestors)
	var memory := MemoryPort.new()
	memory.catalog = catalog
	memory.profile = PROFILE.default_state(catalog.get_curve_id())
	memory.profile.total_xp = 1000
	memory.present = true
	var service := SERVICE.new()
	service.configure(catalog, memory.read, memory.can_allocate, memory.commit)
	for guard in 120:
		var view: Dictionary = service.get_progression_view().snapshot
		var pending := ""
		for node: Dictionary in view.nodes:
			if str(node.id) in wanted and int(node.rank) == 0:
				pending = str(node.id)
				break
		if pending.is_empty():
			break
		var bought := false
		for node: Dictionary in view.nodes:
			if str(node.unlock_code) != "" or int(node.rank) > 0:
				continue
			if str(node.id) != pending and not ancestors.has(str(node.id)):
				continue
			service.request_talent_unlock(str(node.id), 0, int(view.progression_revision), "buy:%s:%d" % [node.id, guard])
			bought = true
			break
		if not bought:
			break
	var revision := int(service.get_progression_view().snapshot.progression_revision)
	_check(service.request_talent_unlock("talent_skill_drive_boost_evolve_a", 0, revision, "evo_conflict").get("code") == "exclusive_conflict", "同一技能的两种机制进化只能买一个")


func _collect_ancestors(catalog: CATALOG, talent_id: String, out: Dictionary) -> void:
	var talent: Dictionary = catalog.get_talent(talent_id)
	for prerequisite: String in talent.requires_all + talent.requires_any:
		if out.has(prerequisite):
			continue
		out[prerequisite] = true
		_collect_ancestors(catalog, prerequisite, out)


func _verify_budget(catalog: CATALOG) -> void:
	var memory := MemoryPort.new()
	memory.catalog = catalog
	memory.profile = PROFILE.default_state(catalog.get_curve_id())
	memory.profile.total_xp = 1000
	memory.present = true
	var service := SERVICE.new()
	service.configure(catalog, memory.read, memory.can_allocate, memory.commit)
	var first_active := ""
	for talent: Dictionary in catalog.get_talents():
		if talent.status == CATALOG.ACTIVE and talent.kind != "bridge" and talent.requires_all.is_empty() and talent.requires_any.is_empty():
			first_active = talent.id
			break
	_check(not first_active.is_empty() and service.request_talent_unlock(first_active, 0, 0, "r11_root").ok, "r11 active root can be purchased")
	var design := catalog.get_talent("talent_skill_echo_clone")
	_check(not design.is_empty() and design.status == CATALOG.DISABLED and service.request_talent_unlock(design.id, 0, int(service.get_progression_view().snapshot.progression_revision), "draft_skill").get("code") == "design_only", "the one held-back skill stays non-purchasable")
	var live := catalog.get_talent("talent_skill_pulse_orb")
	_check(not live.is_empty() and live.status == CATALOG.ACTIVE and not live.skill_preview.is_empty(), "promoted skill node is playable and shows its runtime preview")
	var final_view: Dictionary = service.get_progression_view().snapshot
	_check(final_view.spent_points <= 99 and final_view.available_points >= 0, "r11 finite budget never goes negative")
	var active_count := 0
	for talent: Dictionary in final_view.nodes:
		if talent.status == CATALOG.ACTIVE:
			active_count += 1
	_check(active_count > 0 and final_view.nodes.size() == 156, "r11 projection keeps active and design-only nodes separate")

static func _unlock_fixture(profile: Dictionary, talent_id: String, cost := 1) -> Dictionary:
	return {"kind": "talent_unlock", "schema_version": 1, "transaction_id": "fixture:" + talent_id,
		"talent_id": talent_id, "expected_rank": 0, "expected_progression_revision": profile.progression_revision, "paid_points": cost}
