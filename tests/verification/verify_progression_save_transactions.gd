extends Node
## Confirm existing profile persistence preserves a growth child without knowing its rules.

const PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const ADAPTER := preload("res://src/progression/integration/ProgressionProfileAdapter.gd")
const MANAGER := preload("res://src/base/BaseManager.gd")
const STORE := preload("res://src/core/AtomicJsonStore.gd")
const SAVE := preload("res://src/base/ProfileSaveService.gd")
const CHILD_KEY := "character_progression"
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
