extends Node
## Confirm existing profile persistence preserves a growth child without knowing its rules.

const PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const ADAPTER := preload("res://src/progression/integration/ProgressionProfileAdapter.gd")
const MANAGER := preload("res://src/base/BaseManager.gd")
const STORE := preload("res://src/core/AtomicJsonStore.gd")
const SAVE := preload("res://src/base/ProfileSaveService.gd")
const CATALOG_HOST := preload("res://src/progression/integration/CharacterProgressionCatalog.gd")
const SERVICE := preload("res://src/progression/application/ProgressionService.gd")
const CHILD_KEY := "character_progression"
const LEGACY_ROOT := "talent_hex_c_13"
const LEGACY_CHILD := "talent_hex_c_12"
const SKILL_BRIDGE := "talent_bridge_emergency_screen"
const TALENT_SKILL := "special_emergency_screen"
const BASE_SKILL := "special_grenade"
var checks := 0
var failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error("PROGRESSION_SAVE_FAIL: " + message)

func _run() -> void:
	var isolated_name := OS.get_environment("SHELLSTORM_VERIFICATION_USER_DIR_NAME")
	if not isolated_name.begins_with("ShellStorm2Verification_") or OS.get_user_data_dir().get_file() != isolated_name:
		push_error("PROGRESSION_SAVE_REQUIRES_ISOLATED_USER_DIR")
		get_tree().quit(2)
		return
	var real_profile := MANAGER.new()
	var path := "user://growth_fixture_%d.json" % Time.get_ticks_usec()
	real_profile.save_path = path
	# An unmounted manager uses the same save methods without running unrelated world timers.
	var reader := ADAPTER.bind_reader(real_profile)
	_check(reader.is_valid() and reader.call().get("code") == "profile_unavailable" and not FileAccess.file_exists(path), "progression query alone cannot initialize or write the profile")
	_check(not ADAPTER.bind_reader(null).is_valid(), "unknown owner exposes no read port")
	var absence := BaseData.from_dict({"save_version": "2.0", "total_runs": 7, "extraction_points": 42})
	_check(not absence._to_dict().has(CHILD_KEY) and absence._to_dict().get("save_version") == "2.0", "old archive remains absent, without migration or schema bump")
	real_profile.data = absence
	_check(reader.call() == {"ok": true, "present": false} and not FileAccess.file_exists(path), "missing child is distinct from an explicit invalid value")
	_verify_payloads(real_profile, path, reader)
	_verify_growth_migration(real_profile, path + "_r7", reader)
	real_profile.free()
	if failures.is_empty():
		print("PROGRESSION_SAVE_OK: %d checks; raw child preservation, write failure, ordinary settlement and reload" % checks)
	get_tree().quit(0 if failures.is_empty() else 1)

func _verify_payloads(manager: Node, root_path: String, reader: Callable) -> void:
	var known := PROFILE.default_state("fixture_curve")
	known["total_xp"] = 55
	known["progression_revision"] = 2
	known["allocations"] = {"fixture_talent": [{"rank": 1, "paid_points": 1, "request_id": "fixture_choice", "expected_progression_revision": 1}]}
	known["settled_run_receipts"] = {"fixture_run": {"transaction_id": "run_settlement:fixture_run", "outcome": "extraction", "xp_delta": 55}}
	known["future_extension"] = {"a": ["preserve", null, 3]}
	var values: Array = [known, {"schema_version": 999, "new_layout": [{"carried": true}]}, {"schema_version": 1, "total_xp": "bad"}, ["unexpected", 7], null]
	for index in values.size():
		var value: Variant = values[index]
		var path := root_path + "_%d" % index
		manager.save_path = path
		var payload := {"save_version": "2.0", "save_revision": 3, "total_runs": 7, "extraction_points": 42,
			"tutorial_completed": true, CHILD_KEY: value}
		_check(STORE.save_dictionary(path, SAVE.build_envelope(payload, 3, "isolated_growth_fixture")), "seed fixture %d on disk" % index)
		manager.load_base()
		var before: Dictionary = reader.call()
		var current := SAVE.read_profile(path)
		var packed: Dictionary = current.get("payload", {})
		_check(before.get("present", false) and before.has("value") and packed.has(CHILD_KEY) and before.value == packed[CHILD_KEY], "load exposes the original child including invalid values: %d" % index)
		if before.get("value") is Dictionary:
			var exposed: Variant = before.value
			exposed.clear()
			_check(not (reader.call().value as Dictionary).is_empty(), "read is a deep copy: %d" % index)
		var digest := FileAccess.get_sha256(path)
		manager.force_save_failure_for_test = true
		var request := {"transaction_id": "fixture_run_%d" % index, "success": true, "kills": 2, "extraction_points": 11}
		var failed: Dictionary = manager.commit_run_settlement(request)
		_check(not failed.get("success", false) and FileAccess.get_sha256(path) == digest and manager.data.total_runs == 7 and reader.call().value == packed[CHILD_KEY], "ordinary settlement failure leaves the raw child, file and stats unchanged: %d" % index)
		manager.force_save_failure_for_test = false
		var committed: Dictionary = manager.commit_run_settlement(request)
		_check(committed.get("success", false), "ordinary settlement still commits when progression is off: %d" % index)
		manager.load_base()
		var reloaded: Dictionary = manager.get_profile_snapshot()
		_check(reloaded.has(CHILD_KEY) and reloaded[CHILD_KEY] == packed[CHILD_KEY] and reloaded.get("save_version") == "2.0", "disk and reload retain the child as an opaque value: %d" % index)
		_check(int(reloaded.total_runs) == 8 and int(reloaded.total_kills) == 2 and int(reloaded.extraction_points) == 53, "the settlement owner retains its original responsibilities: %d" % index)
		var deduplicated: Dictionary = manager.commit_run_settlement(request)
		_check(deduplicated.get("duplicate", false) and reader.call().value == packed[CHILD_KEY], "ordinary settlement replay neither grants XP nor changes the child: %d" % index)
	var old_path := root_path + "_absent"
	manager.save_path = old_path
	manager.load_base()
	_check(manager.save_base("unrelated_fixture_save") and not (SAVE.read_profile(old_path).payload as Dictionary).has(CHILD_KEY), "ordinary write does not add a neutral child to a legacy or new archive")

func _verify_growth_migration(manager: Node, path: String, reader: Callable) -> void:
	var catalog := CATALOG_HOST.read()
	_check(catalog != null and catalog.get_legacy_catalog() != null, "运行目录提供已校验的 r7 规则")
	if catalog == null or catalog.get_legacy_catalog() == null:
		return
	var old := PROFILE.default_state("character_r7_curve")
	old.total_xp = 172
	old.progression_revision = 3
	old.allocations = {
		LEGACY_ROOT: [{"rank": 1, "paid_points": 1, "request_id": "old_root", "expected_progression_revision": 1}],
		LEGACY_CHILD: [{"rank": 1, "paid_points": 1, "request_id": "old_child", "expected_progression_revision": 2}],
	}
	old.settled_run_receipts["old_receipt"] = {"transaction_id": PROFILE.settlement_id("old_receipt"), "outcome": "extraction", "xp_delta": 172}
	manager.save_path = path
	var payload := {"save_version": "2.0", "save_revision": 3, "total_runs": 7, "tutorial_completed": true,
		"special_skill_id": BASE_SKILL, CHILD_KEY: old}
	var seeded := STORE.save_dictionary(path, SAVE.build_envelope(payload, 3, "isolated_r7_growth_fixture"))
	_check(seeded, "在隔离目录写入 r7 测试档")
	if not seeded:
		return
	manager.load_base()
	var service := SERVICE.new()
	service.configure(catalog, reader, func() -> bool: return true, Callable(manager, &"commit_character_talent"))
	var original: Dictionary = reader.call().get("value", {})
	var digest := FileAccess.get_sha256(path)
	var view := service.get_progression_view()
	_check(view.ok and view.snapshot.progression_revision == 3 and view.snapshot.spent_points == 2 and reader.call().value == original and FileAccess.get_sha256(path) == digest, "读取 r7 显示 r10 成长但不触碰真实存储")
	_check(not service.is_special_skill_unlocked(TALENT_SKILL) and manager.commit_special_skill_selection(TALENT_SKILL, BASE_SKILL).get("reason") == "locked_skill" and FileAccess.get_sha256(path) == digest, "未购买桥梁时持久化所有者拒绝技能选择")
	var run_id := "migrate_on_bank"
	var tx := PROFILE.settlement_id(run_id)
	var request := {"transaction_id": tx, "success": true, "kills": 2, "extraction_points": 11,
		"progression_candidate": {"schema_version": 1, "kind": "settlement", "run_id": run_id,
			"transaction_id": tx, "outcome": "extraction", "expected_progression_revision": 3, "xp_delta": 6}}
	manager.force_save_failure_for_test = true
	var rejected := service.request_talent_unlock("talent_hex_c_23", 0, 3, "migration_try")
	var failed: Dictionary = manager.commit_run_settlement(request)
	manager.force_save_failure_for_test = false
	_check(rejected.get("code") == "save_failed" and not failed.get("success", false) and FileAccess.get_sha256(path) == digest and reader.call().value == original and manager.data.total_runs == 7, "天赋和结算失败均保留旧曲线、旧记录和原统计")
	var committed: Dictionary = manager.commit_run_settlement(request)
	_check(committed.get("success", false), "成长成功时随原结算事务落盘")
	if not committed.get("success", false):
		return
	manager.load_base()
	var migrated: Dictionary = reader.call().value
	var marker: Dictionary = migrated.get("legacy_migration", {})
	var marker_ok: bool = marker.get("curve_id") == "character_r7_curve" and int(marker.get("cutoff_revision", -1)) == 3 and int(marker.get("total_xp", -1)) == 172
	_check(migrated.xp_curve_id == catalog.get_curve_id() and marker_ok and int(migrated.total_xp) == 178 and int(migrated.progression_revision) == 4 and migrated.allocations == original.allocations and migrated.settled_run_receipts.has("old_receipt") and migrated.settled_run_receipts.has(run_id) and manager.data.total_runs == 8 and service.get_progression_view().ok, "重载保留 r7 购买顺序、原收据和新结算")
	var replay_digest := FileAccess.get_sha256(path)
	_check(manager.commit_run_settlement(request).get("duplicate", false) and FileAccess.get_sha256(path) == replay_digest, "结算重放不再次保存或派发 XP")
	for id: String in ["talent_hex_c_11", "talent_hex_c_21", "talent_character_vital_reserve", "talent_hex_c_42", "talent_hex_c_22", "talent_hex_c_32", "talent_hex_c_31", "talent_hex_c_41", "talent_hex_c_62", SKILL_BRIDGE]:
		var current: Dictionary = reader.call().value
		_check(service.request_talent_unlock(id, 0, int(current.progression_revision), "migration:" + id).ok, "r10 事务继续使用新前置：%s" % id)
	_check(service.is_special_skill_unlocked(TALENT_SKILL), "桥梁提交后可查询角色技能资格")
	var equipped: Dictionary = manager.commit_special_skill_selection(TALENT_SKILL, BASE_SKILL)
	manager.load_base()
	_check(equipped.get("success", false) and manager.get_special_skill_selection() == TALENT_SKILL and service.is_special_skill_unlocked(TALENT_SKILL), "角色技能选择走原事务并随档案重载")
