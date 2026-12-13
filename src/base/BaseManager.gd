extends Node

signal base_power_changed(enabled: bool)
signal game_save_reset_completed(result: Dictionary)
signal blueprint_tier_changed(category_id: String, tier: int, transaction_id: String)
signal main_story_changed(snapshot: Dictionary)

const SAVE_PATH := "user://base_save.json"
const FacilityCatalog = preload("res://src/base/BaseFacilityCatalog.gd")
const FacilityService = preload("res://src/base/BaseFacilityService.gd")
const EnergyService = preload("res://src/base/BaseEnergyService.gd")
const SaveService = preload("res://src/base/ProfileSaveService.gd")
const ShopService = preload("res://src/base/BaseShopService.gd")
const BlueprintService = preload("res://src/base/BlueprintUpgradeService.gd")
const MainStoryProgress = preload("res://src/narrative/MainStoryProgress.gd")
const CHARACTER_CATALOG := preload("res://src/progression/integration/CharacterProgressionCatalog.gd")
const GROWTH_PROFILE := preload("res://src/progression/domain/ProgressionProfile.gd")
const GROWTH_TALENTS := preload("res://src/progression/domain/TalentRules.gd")
const BASE_LOADOUT_CAPACITY := 40
const BASE_VAULT_CAPACITY := 20
const RUNTIME_SAVE_DEBOUNCE_SECONDS := 0.45

## 剧情「完整收口」的三个结果值，口径与 `NarrativeDirector3D._finish()` 的 reason 对齐：
## 演到 `duration` / 显式 `flow.end` / 玩家 `skip` 算完成；被抢占（`interrupted`）与
## `abort:<reason>`（死亡·撤离·场景卸载·解析失败）**不算** ⇒ 那类桥段下次仍会触发。
const COMPLETABLE_NARRATIVE_RESULTS: Array[String] = ["duration", "flow.end", "skip"]

var data: BaseData
var save_path: String = SAVE_PATH
var force_save_failure_for_test := false
var _runtime_checkpoint_provider: WeakRef
var _runtime_checkpoint_timer: Timer
var _runtime_checkpoint_dirty := false
var _pending_runtime_reason := ""
var _room_writer: Thread
var _verified_file_digest := ""
var _verified_file_revision := -1
var _pending_room_payload: Dictionary = {}
var _pending_write_reason := ""
var _pending_write_retry_due_msec := -1
const PROFILE_WRITE_RETRY_DELAY_MSEC := 250

## ————————————————————————————————
## 归航入账回执（`RUN-BANK`，**表现专用**）
## ————————————————————————————————
## 局内金币在**结算事务提交时**就已写进 `data.extraction_points`，那一刻玩家还停在
## 战局或读取页。所以"钱滚进基地账上"这件事只能在落到 99F 之后补播一段数字滚动。
## 这份回执只回答一个问题：**这次是从多少滚到多少**。
##
## **绝不能进 `BaseData`、任何 `to_dictionary()` 或存档**：
##   · 落盘 ⇒ 读档会重播一次入账动画，玩家以为又赚了一笔；
##   · 落盘 ⇒ 它会被后来的读者当成第二份余额。
## 内存字段即可 —— 回执的唯一用途是喂给下一次 99F HUD 装配，跨场景靠 autoload 存活，
## 进程重启丢失也无所谓（那时本来就不该再播）。
var _bank_receipt_before := 0
var _bank_receipt_delta := 0
var _bank_receipt_serial := 0

func _ready() -> void:
	set_process(false)
	_runtime_checkpoint_timer = Timer.new()
	_runtime_checkpoint_timer.name = "RuntimeCheckpointDebounce"
	_runtime_checkpoint_timer.one_shot = true
	_runtime_checkpoint_timer.timeout.connect(_on_runtime_checkpoint_timer_timeout)
	add_child(_runtime_checkpoint_timer)
	load_base()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]:
		flush_runtime_checkpoint("application_boundary")

func load_base() -> void:
	_finish_room_writes(true)
	_apply_loaded_profile(_read_validated_profile())


func _apply_loaded_profile(unpacked: Dictionary) -> void:
	call_deferred("_publish_loaded_base_power")
	_verified_file_revision = int(unpacked.get("revision", -1)) if not unpacked.is_empty() else -1
	_verified_file_digest = FileAccess.get_sha256(save_path) if not unpacked.is_empty() and FileAccess.file_exists(save_path) else ""
	if not unpacked.is_empty():
		var payload := unpacked.get("payload", {}) as Dictionary
		var save_version := str(payload.get("save_version", "legacy"))
		if save_version != BaseData.SAVE_VERSION:
			push_warning("[BaseManager] Loading compatible save version %s" % save_version)
		data = BaseData.from_dict(payload)
		data.save_revision = maxi(data.save_revision, int(unpacked.get("revision", 0)))
		data.last_saved_at_unix = maxi(data.last_saved_at_unix, int(unpacked.get("saved_at_unix", 0)))
		if data.last_save_reason.is_empty():
			data.last_save_reason = str(unpacked.get("reason", ""))
		_migrate_owned_item_instances()
		var insurance_return_migrated := _migrate_legacy_insurance_returns()
		var flashlight_migrated := _migrate_flashlight_module_unlocks()
		# Also preserve an older, already committed final-boss checkpoint on profile load.
		var first_boss_migrated := not data.boss_defeated and FacilityService.checkpoint_proves_first_boss(data.active_run_snapshot)
		if first_boss_migrated:
			data.boss_defeated = true
		if bool(unpacked.get("legacy", false)) or flashlight_migrated or insurance_return_migrated or first_boss_migrated:
			save_base("migrate_legacy_profile")
		return
	data = BaseData.new()


func _publish_loaded_base_power() -> void:
	if data != null:
		base_power_changed.emit(data.base_generator_enabled)


func _read_validated_profile() -> Dictionary:
	return SaveService.read_profile(save_path)


func _ensure_data() -> void:
	if data == null:
		load_base()

func save_base(reason: String = "base_mutation") -> bool:
	_ensure_data()
	if not _finish_room_writes(true):
		return false
	var result := SaveService.write_profile(save_path, data._to_dict(), data.save_revision,
		reason if not reason.is_empty() else "base_mutation", force_save_failure_for_test, _verified_file_digest, _verified_file_revision)
	if result.get("stale", false):
		load_base()
	return _accept_write(result)


func _accept_write(result: Dictionary) -> bool:
	if not result.get("success", false):
		return false
	_verified_file_digest = str(result.file_digest)
	_verified_file_revision = int(result.revision)
	data.save_revision = int(result["revision"])
	data.last_saved_at_unix = int(result["time"])
	data.last_save_reason = str(result["reason"])
	return true


func queue_room_transition_checkpoint() -> void:
	_queue_snapshot_write("room_transition")


## Room entries and debounced gameplay changes share one writer. Explicit flush is a barrier.
func _queue_snapshot_write(reason: String) -> void:
	var snapshot := _capture_runtime_checkpoint()
	if not bool(snapshot.get("valid", false)) or str(snapshot.get("checkpoint_id", snapshot.get("layout_id", ""))).is_empty():
		return
	_ensure_data()
	_runtime_checkpoint_timer.stop()
	_runtime_checkpoint_dirty = false
	_pending_runtime_reason = ""
	# First Boss victory is a permanent unlock. Use the synchronous transaction only for
	# this first promotion, so availability never precedes a confirmed profile write.
	if not data.boss_defeated and FacilityService.checkpoint_proves_first_boss(snapshot):
		if not set_active_run_checkpoint(snapshot, reason):
			_runtime_checkpoint_dirty = true
			_pending_runtime_reason = reason
			_runtime_checkpoint_timer.start(1.0)
		return
	data.active_run_snapshot = snapshot
	_queue_profile_write("active_run_checkpoint:%s" % reason)


func queue_world_time_save() -> void:
	_ensure_data()
	# The latest full profile also contains any pending room checkpoint.
	var reason := _pending_write_reason if not _pending_room_payload.is_empty() else "world_time_interval"
	_queue_profile_write(reason)


func _queue_profile_write(reason: String) -> void:
	# The pending slot is the newest immutable profile snapshot. If a writer is
	# already in flight, replacing this slot coalesces updates without touching
	# the payload owned by the worker thread.
	_pending_room_payload = data._to_dict().duplicate(true)
	_pending_write_reason = reason
	_pending_write_retry_due_msec = -1
	if _room_writer == null:
		_start_room_write()


func _start_room_write() -> void:
	if _pending_room_payload.is_empty() or _room_writer != null:
		return
	var payload := _pending_room_payload
	_pending_room_payload = {}
	var reason := _pending_write_reason
	var operation := SaveService.write_queued_profile.bind(save_path, payload, data.save_revision,
		reason, force_save_failure_for_test, _verified_file_digest, _verified_file_revision)
	_pending_write_retry_due_msec = -1
	_room_writer = Thread.new()
	if _room_writer.start(operation) == OK:
		set_process(true)
	else:
		_room_writer = null
		_complete_room_write(operation.call())


func _schedule_profile_write_retry(payload: Dictionary, reason: String) -> void:
	# A newer queued snapshot always wins. Never replay an older failed payload
	# over it; the next completion will start the newer slot first.
	if _pending_room_payload.is_empty():
		_pending_room_payload = payload.duplicate(true)
		_pending_write_reason = reason
	_pending_write_retry_due_msec = Time.get_ticks_msec() + PROFILE_WRITE_RETRY_DELAY_MSEC
	set_process(true)


func _complete_room_write(result: Dictionary) -> void:
	if bool(result.get("stale", false)):
		# The disk profile is authoritative. Drop both the failed payload and any
		# coalesced snapshot created from the old revision; retrying either would
		# overwrite an external writer. The clock/provider will publish a fresh
		# snapshot on its next explicit boundary.
		_pending_room_payload = {}
		_pending_write_retry_due_msec = -1
		_runtime_checkpoint_timer.stop()
		_runtime_checkpoint_dirty = false
		_pending_runtime_reason = ""
		_apply_loaded_profile(result.get("disk_profile", {}))
		return
	if bool(result.get("success", false)):
		_accept_write(result)
		return
	var retry_reason := str(result.get("reason", _pending_write_reason))
	if retry_reason.begins_with("active_run_checkpoint:"):
		_runtime_checkpoint_dirty = true
		_pending_runtime_reason = retry_reason.trim_prefix("active_run_checkpoint:")
	var retry_payload := result.get("retry_payload", {}) as Dictionary
	if not retry_payload.is_empty():
		_schedule_profile_write_retry(retry_payload, retry_reason)


func _finish_room_writes(block: bool) -> bool:
	var current := true
	# An explicit save/exit is a barrier: do not leave a previously failed
	# asynchronous payload waiting for the debounce retry window.
	if block and _room_writer == null and not _pending_room_payload.is_empty():
		_pending_write_retry_due_msec = -1
		_start_room_write()
	while _room_writer != null and (block or not _room_writer.is_alive()):
		var result: Dictionary = _room_writer.wait_to_finish()
		_room_writer = null
		current = current and bool(result.get("success", false)) and not bool(result.get("stale", false))
		_complete_room_write(result)
		if not _pending_room_payload.is_empty() and _pending_write_retry_due_msec < 0:
			_start_room_write()
	set_process(_room_writer != null or _pending_write_retry_due_msec >= 0)
	return current


func _process(_delta: float) -> void:
	_finish_room_writes(false)
	if _room_writer == null and not _pending_room_payload.is_empty() and _pending_write_retry_due_msec >= 0 and Time.get_ticks_msec() >= _pending_write_retry_due_msec:
		_start_room_write()


func _exit_tree() -> void:
	_finish_room_writes(true)


## 只读档案投影。跨域服务不得直接持有或修改 BaseData；需要写入时使用下方
## 明确的领域命令，由 BaseManager 负责写盘失败回滚。
func get_profile_snapshot() -> Dictionary:
	_ensure_data()
	return data._to_dict().duplicate(true) if data != null else {}


## Read-only boundary: preserve the distinction between missing and unrecognized.
## Do not load/migrate or save a profile merely to answer a progression query.
func get_character_progression_snapshot() -> Dictionary:
	if data == null:
		return {"ok": false, "code": "profile_unavailable"}
	var record := data.get_character_progression_record()
	record["ok"] = true
	record["present"] = record.has("value")
	return record


func _read_character_progression_for_write(catalog: RefCounted) -> Dictionary:
	if catalog == null or not catalog.is_runtime_enabled():
		return {"ok": false, "code": "runtime_disabled"}
	var record := data.get_character_progression_record()
	if not record.has("value"):
		return {"ok": true, "profile": GROWTH_PROFILE.default_state(catalog.get_curve_id())}
	return GROWTH_TALENTS.resolve_profile(record.value, catalog)


func commit_character_talent(candidate: Dictionary) -> Dictionary:
	_ensure_data()
	if candidate.get("kind") != "talent_unlock":
		return {"ok": false, "code": "invalid_candidate"}
	var catalog := CHARACTER_CATALOG.read()
	var loaded := _read_character_progression_for_write(catalog)
	if not loaded.ok:
		return loaded
	var staged := GROWTH_PROFILE.apply_candidate(loaded.profile, candidate)
	if not staged.ok or staged.duplicate:
		return staged
	var talent := catalog.get_talent(str(candidate.get("talent_id", "")))
	var points := int(catalog.get_curve_state(int(loaded.profile.total_xp)).earned_points)
	var code := GROWTH_TALENTS.unlock_code(loaded.profile, talent, points - GROWTH_TALENTS.points_spent(loaded.profile))
	if not code.is_empty() or int(candidate.paid_points) != int(talent.cost):
		return {"ok": false, "code": code if not code.is_empty() else "invalid_point_cost"}
	var owner := data
	var previous := data.get_character_progression_record()
	data.replace_character_progression_record({"value": staged.profile})
	if save_base("character_talent:%s" % candidate.talent_id):
		return {"ok": true, "duplicate": false}
	if data == owner:
		data.replace_character_progression_record(previous)
	return {"ok": false, "code": "save_failed"}


func get_avatar_customization_snapshot() -> Dictionary:
	_ensure_data()
	return data.avatar_customization.duplicate(true) if data != null else {}


func commit_avatar_customization(loadout: Dictionary, reason := "avatar_customization") -> bool:
	_ensure_data()
	if data == null:
		return false
	var previous := data.avatar_customization.duplicate(true)
	data.avatar_customization = loadout.duplicate(true)
	if save_base(reason):
		return true
	data.avatar_customization = previous
	return false


func ensure_elite_archive_records(default_records: Dictionary) -> void:
	_ensure_data()
	if data == null:
		return
	for elite_id_value in default_records.keys():
		var elite_id := str(elite_id_value)
		if not data.elite_archive_records.has(elite_id):
			var record: Variant = default_records[elite_id_value]
			if record is Dictionary:
				data.elite_archive_records[elite_id] = (record as Dictionary).duplicate(true)


func get_elite_archive_records_snapshot() -> Dictionary:
	_ensure_data()
	return data.elite_archive_records.duplicate(true) if data != null else {}


func get_elite_archive_record(elite_id: String, fallback: Dictionary = {}) -> Dictionary:
	_ensure_data()
	if data == null:
		return fallback.duplicate(true)
	return (data.elite_archive_records.get(elite_id, fallback) as Dictionary).duplicate(true)


func commit_elite_archive_records(records: Dictionary, reason: String) -> bool:
	_ensure_data()
	if data == null:
		return false
	var previous := data.elite_archive_records.duplicate(true)
	data.elite_archive_records = records.duplicate(true)
	if save_base(reason):
		return true
	data.elite_archive_records = previous
	return false


func commit_elite_archive_record(elite_id: String, record: Dictionary, reason: String) -> bool:
	if elite_id.is_empty() or record.is_empty():
		return false
	var records := get_elite_archive_records_snapshot()
	records[elite_id] = record.duplicate(true)
	return commit_elite_archive_records(records, reason)


func commit_elite_and_runtime_checkpoint(elite_id: String, record: Dictionary, snapshot: Dictionary, reason: String) -> bool:
	if elite_id.is_empty() or record.is_empty() or not bool(snapshot.get("valid", false)):
		return false
	if str(snapshot.get("checkpoint_id", snapshot.get("layout_id", ""))).is_empty():
		return false
	_ensure_data()
	var old_records := data.elite_archive_records.duplicate(true)
	var old_checkpoint := data.active_run_snapshot.duplicate(true)
	data.elite_archive_records[elite_id] = record.duplicate(true)
	data.active_run_snapshot = snapshot.duplicate(true)
	if save_base(reason):
		return true
	data.elite_archive_records = old_records
	data.active_run_snapshot = old_checkpoint
	return false


## roaming 出生专用乐观令牌；先收齐旧写者，准备过程不修改档案。
func prepare_roaming_spawn(elite_id: String) -> Dictionary:
	_ensure_data()
	if elite_id.is_empty() or not _finish_room_writes(true):
		return {}
	var digest := FileAccess.get_sha256(save_path) if FileAccess.file_exists(save_path) else ""
	# Identical bytes already passed full envelope validation on the last write.
	# Keep the strict digest token without reparsing the entire world checkpoint.
	var verified := not digest.is_empty() and digest == _verified_file_digest
	var disk := {} if verified else _read_validated_profile()
	var revision := _verified_file_revision if verified else int(disk.get("revision", -1))
	if (not digest.is_empty() and not verified and disk.is_empty()) or revision > data.save_revision or (not _verified_file_digest.is_empty() and digest != _verified_file_digest):
		load_base()
		_verified_file_digest = digest
		_verified_file_revision = revision
		return {}
	return {
		"revision": data.save_revision, "digest": digest, "disk_revision": revision, "path": save_path,
		"record": get_elite_archive_record(elite_id),
	}


## 只在专用边界 patch 两个域；失败时从未改内存，无旧副本回灌。
func commit_roaming_spawn_checkpoint(elite_id: String, record: Dictionary, snapshot: Dictionary, expected: Dictionary) -> bool:
	if elite_id.is_empty() or record.is_empty() or expected.is_empty() or not bool(snapshot.get("valid", false)):
		return false
	if str(snapshot.get("checkpoint_id", snapshot.get("layout_id", ""))).is_empty():
		return false
	if not _finish_room_writes(true) or str(expected.get("path", "")) != save_path:
		return false
	var digest := FileAccess.get_sha256(save_path) if FileAccess.file_exists(save_path) else ""
	if digest != str(expected.get("digest", "")):
		load_base()
		return false
	if data.save_revision != int(expected.get("revision", -1)) or get_elite_archive_record(elite_id) != expected.get("record", {}):
		return false
	var payload := data._to_dict().duplicate(true)
	payload["elite_archive_records"][elite_id] = record.duplicate(true)
	payload["active_run_snapshot"] = snapshot.duplicate(true)
	var result := SaveService.write_profile(save_path, payload, data.save_revision,
		"roaming_elite_spawn:%s" % elite_id, force_save_failure_for_test, digest, int(expected.get("disk_revision", -1)), expected["digest"])
	if bool(result.get("stale", false)):
		load_base()
		return false
	if not bool(result.get("success", false)):
		return false
	data.elite_archive_records[elite_id] = record.duplicate(true)
	data.active_run_snapshot = snapshot.duplicate(true)
	_accept_write(result)
	_runtime_checkpoint_timer.stop()
	_runtime_checkpoint_dirty = false
	_pending_runtime_reason = ""
	return true


func replace_elite_archive_records_for_test(records: Dictionary) -> void:
	_ensure_data()
	if data != null:
		data.elite_archive_records = records.duplicate(true)


# =========================================================================
# 主线3.1-3.3永久事实
# =========================================================================

func get_main_story_snapshot() -> Dictionary:
	_ensure_data()
	return MainStoryProgress.normalize_state(data.main_story).duplicate(true) if data != null else MainStoryProgress.default_state()

func accept_main_story() -> Dictionary:
	_ensure_data()
	if data == null:
		return {"success": false, "reason": "主线档案不可用"}
	if bool(data.main_story.get("accepted", false)):
		return {"success": true, "duplicate": true, "snapshot": get_main_story_snapshot()}
	var transaction_data := data
	var previous := data.main_story.duplicate(true)
	data.main_story["accepted"] = true
	if save_base("main_story_accept"):
		var snapshot := get_main_story_snapshot()
		main_story_changed.emit(snapshot.duplicate(true))
		return {"success": true, "duplicate": false, "snapshot": snapshot}
	if data == transaction_data:
		data.main_story = previous
	return {"success": false, "reason": "存档失败，主线接受状态已回滚"}

func claim_main_story_key(key_id: String, source: Dictionary, checkpoint: Dictionary = {}) -> Dictionary:
	_ensure_data()
	if data == null:
		return {"success": false, "reason": "主线档案不可用"}
	if key_id not in MainStoryProgress.KEY_IDS:
		return {"success": false, "reason": "未知主线钥匙"}
	var expected_key := MainStoryProgress.key_for_level(str(source.get("level_id", "")))
	if expected_key != key_id:
		return {"success": false, "reason": "钥匙与来源关卡不匹配"}
	var source_result := MainStoryProgress.validate_key_source(source)
	if not bool(source_result.get("success", false)):
		return source_result
	if not checkpoint.is_empty():
		if not bool(checkpoint.get("valid", false)) or str(checkpoint.get("checkpoint_id", checkpoint.get("layout_id", ""))).is_empty():
			return {"success": false, "reason": "传入行动检查点不合法"}
	var current_state := MainStoryProgress.normalize_state(data.main_story)
	var current_key_state := MainStoryProgress.key_state(current_state, key_id)
	if current_key_state in [MainStoryProgress.STATE_ACQUIRED, MainStoryProgress.STATE_DEPOSITED]:
		return {"success": true, "duplicate": true, "snapshot": current_state}
	var transaction_data := data
	var previous_story := data.main_story.duplicate(true)
	var previous_checkpoint := data.active_run_snapshot.duplicate(true)
	var record := {
		"state": MainStoryProgress.STATE_ACQUIRED,
		"acquired_at_unix": int(Time.get_unix_time_from_system()),
		"acquired_source": source.duplicate(true),
	}
	data.main_story["schema_version"] = MainStoryProgress.SCHEMA_VERSION
	data.main_story["keys"] = (data.main_story.get("keys", {}) as Dictionary).duplicate(true)
	data.main_story["keys"][key_id] = record
	if not checkpoint.is_empty():
		data.active_run_snapshot = checkpoint.duplicate(true)
	if save_base("main_story_key_acquired:%s" % key_id):
		var snapshot := get_main_story_snapshot()
		main_story_changed.emit(snapshot.duplicate(true))
		return {"success": true, "duplicate": false, "key_id": key_id, "snapshot": snapshot}
	if data == transaction_data:
		data.main_story = previous_story
		data.active_run_snapshot = previous_checkpoint
	return {"success": false, "reason": "存档失败，主线钥匙领取已整体回滚"}

func deposit_main_story_key(key_id: String) -> Dictionary:
	_ensure_data()
	if data == null:
		return {"success": false, "reason": "主线档案不可用"}
	if key_id not in MainStoryProgress.KEY_IDS:
		return {"success": false, "reason": "未知主线钥匙"}
	var current_state := MainStoryProgress.normalize_state(data.main_story)
	var current_key_state := MainStoryProgress.key_state(current_state, key_id)
	if current_key_state == MainStoryProgress.STATE_DEPOSITED:
		return {"success": true, "duplicate": true, "snapshot": current_state}
	if current_key_state != MainStoryProgress.STATE_ACQUIRED:
		return {"success": false, "reason": "主线钥匙尚未领取"}
	var transaction_data := data
	var previous_story := data.main_story.duplicate(true)
	var record := ((data.main_story.get("keys", {}) as Dictionary).get(key_id, {}) as Dictionary).duplicate(true)
	record["state"] = MainStoryProgress.STATE_DEPOSITED
	record["deposited_at_unix"] = int(Time.get_unix_time_from_system())
	data.main_story["keys"][key_id] = record
	if save_base("main_story_key_deposited:%s" % key_id):
		var snapshot := get_main_story_snapshot()
		main_story_changed.emit(snapshot.duplicate(true))
		return {"success": true, "duplicate": false, "key_id": key_id, "snapshot": snapshot}
	if data == transaction_data:
		data.main_story = previous_story
	return {"success": false, "reason": "存档失败，主线钥匙安装已回滚"}

# =========================================================================
# 跨局剧情历史（2026-09-23 落地；08 文档 §9 预留的 `BaseData.narrative_history`）
# =========================================================================
## 唯一写入权在本类：`NarrativeDirector` 只持有本局内存态，**绝不直写档案**。
## 裁决 = 本局内存态 ∪ 本档案（见导演 `_try_fire`）：内存管"这一局演过没"，档案管"跨局演过没"。

func get_narrative_history_snapshot() -> Dictionary:
	_ensure_data()
	if data == null:
		return {}
	return data.narrative_history.duplicate(true)


func get_narrative_history(narrative_id: String) -> Dictionary:
	if narrative_id.is_empty():
		return {}
	_ensure_data()
	if data == null:
		return {}
	var record: Variant = data.narrative_history.get(narrative_id, {})
	return (record as Dictionary).duplicate(true) if record is Dictionary else {}


## `once = "run"` 剧本的跨局裁决依据：**完成过**就永远不再播。
func has_narrative_completed(narrative_id: String) -> bool:
	if narrative_id.is_empty():
		return false
	_ensure_data()
	if data == null:
		return false
	var record: Variant = data.narrative_history.get(narrative_id, null)
	if not (record is Dictionary):
		return false
	return int((record as Dictionary).get("completed_count", 0)) > 0


## 记一次「完整收口」。`result` 只收 duration / flow.end / skip（其余一律拒绝，不写）。
## 写盘失败 ⇒ 内存回滚并返回 false；调用方（导演）此时仍用本局内存态兜住"同局不重播"，
## 但下次上线可能重播一次 —— 这与"老档没有历史"的代价同一量级，属可接受并留痕。
func commit_narrative_completion(narrative_id: String, result: String) -> bool:
	if narrative_id.is_empty() or result not in COMPLETABLE_NARRATIVE_RESULTS:
		return false
	_ensure_data()
	if data == null:
		return false
	var original_data := data
	var previous := data.narrative_history.duplicate(true)
	var record := get_narrative_history(narrative_id)
	var now := int(Time.get_unix_time_from_system())
	record["completed_count"] = int(record.get("completed_count", 0)) + 1
	record["first_completed_unix"] = int(record.get("first_completed_unix", now))
	record["last_completed_unix"] = now
	record["last_result"] = result
	data.narrative_history[narrative_id] = record
	if save_base("narrative_completed:%s" % narrative_id):
		return true
	# stale revision 会重载并替换 data；不能把事务前的旧历史写回权威对象。
	if data == original_data:
		data.narrative_history = previous
	return false


## 验收与复位用：只改内存投影，不写盘（与 `replace_elite_archive_records_for_test` 同规格）。
func replace_narrative_history_for_test(records: Dictionary) -> void:
	_ensure_data()
	if data != null:
		data.narrative_history = records.duplicate(true)


func _read_disk_revision() -> int:
	return int(_read_validated_profile().get("revision", -1))


## 复位长期档和当前行动的唯一入口。先写入并回读一份合法的全新封套，
## 成功后才清掉旧 `.bak`；同时断开运行态快照提供者，避免旧场景卸载时
## 把刚清空的档案再次覆盖。画面设置使用独立 cfg，不属于本操作。
func reset_game_save() -> Dictionary:
	_finish_room_writes(true)
	_ensure_data()
	var previous_data := data
	# “复位”清空的是档案内容，不是并发写保护使用的修订序列。若直接用
	# BaseData.new() 的 revision=0，save_base() 会把它判为旧实例回写并拒绝，
	# 导致任何已经保存过两次以上的正式档都无法通过ESC复位。
	var reset_revision_baseline := maxi(previous_data.save_revision, _read_disk_revision())
	var previous_provider := _runtime_checkpoint_provider
	var previous_dirty := _runtime_checkpoint_dirty
	var previous_reason := _pending_runtime_reason
	var previous_timer_time_left: float = (
		_runtime_checkpoint_timer.time_left
		if _runtime_checkpoint_timer != null else 0.0
	)
	if _runtime_checkpoint_timer != null:
		_runtime_checkpoint_timer.stop()
	_runtime_checkpoint_provider = null
	_runtime_checkpoint_dirty = false
	_pending_runtime_reason = ""
	data = BaseData.new()
	data.save_revision = reset_revision_baseline
	if not save_base("game_save_reset"):
		data = previous_data
		_runtime_checkpoint_provider = previous_provider
		_runtime_checkpoint_dirty = previous_dirty
		_pending_runtime_reason = previous_reason
		if previous_dirty and _runtime_checkpoint_timer != null:
			_runtime_checkpoint_timer.start(maxf(0.01, previous_timer_time_left))
		return {
			"success": false,
			"reason": "新存档写入或回读校验失败，原存档未复位",
			"save_path": save_path,
		}
	var backup_cleared := _remove_save_artifact(save_path + ".bak")
	var temp_cleared := _remove_save_artifact(save_path + ".tmp")
	var result: Dictionary = {
		"success": true,
		"reason": "游戏存档已复位",
		"save_path": save_path,
		"backup_cleared": backup_cleared,
		"temp_cleared": temp_cleared,
		"profile_schema": BaseData.SAVE_VERSION,
		"graphics_settings_preserved": true,
	}
	if not backup_cleared or not temp_cleared:
		push_warning("[BaseManager] Fresh profile is valid but stale save artifacts could not be removed")
	game_save_reset_completed.emit(result.duplicate(true))
	return result


func _remove_save_artifact(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK


func set_active_run_checkpoint(snapshot: Dictionary, reason: String) -> bool:
	_ensure_data()
	if snapshot.is_empty() or not bool(snapshot.get("valid", false)):
		return false
	if str(snapshot.get("checkpoint_id", snapshot.get("layout_id", ""))).is_empty():
		return false
	var original_data := data
	var previous := data.active_run_snapshot.duplicate(true)
	var previous_boss_defeated := data.boss_defeated
	data.active_run_snapshot = snapshot.duplicate(true)
	# Persist the permanent facility unlock alongside the actual final victory checkpoint.
	data.boss_defeated = previous_boss_defeated or FacilityService.checkpoint_proves_first_boss(snapshot)
	if save_base("active_run_checkpoint:%s" % reason):
		return true
	if data == original_data:
		data.active_run_snapshot = previous
		data.boss_defeated = previous_boss_defeated
	return false


func get_active_run_checkpoint() -> Dictionary:
	_ensure_data()
	return data.active_run_snapshot.duplicate(true)


## 高频运行时信号只更新内存镜像；统一防抖计时器/应用边界再把完整快照落盘。
## 这样 HUD、恢复查询立即一致，同时避免手电每扣 2% 都同步写磁盘。
func patch_active_run_checkpoint(fields: Dictionary) -> bool:
	_ensure_data()
	if data.active_run_snapshot.is_empty() or fields.is_empty():
		return false
	for key in fields.keys():
		data.active_run_snapshot[key] = fields[key]
	return true


func clear_active_run_checkpoint(reason: String = "run_finished") -> bool:
	_ensure_data()
	var previous := data.active_run_snapshot.duplicate(true)
	data.active_run_snapshot.clear()
	if save_base("active_run_clear:%s" % reason):
		return true
	data.active_run_snapshot = previous
	return false


## 只读查询：当前是否有承载背包/装备的场景在册。
## 99F 基地（`BaseWorld3D`，extends Node3D）不是 `Dungeon3D`，没有 `build_runtime_save_snapshot`，
## 所以在基地里 `flush_runtime_checkpoint()` 抓不到快照是**正常态**，不是写盘失败。
## 出发事务必须能区分这两件事，否则基地选关会恒报「保存失败，请重试」。
func has_runtime_checkpoint_provider(provider: Node = null) -> bool:
	var current := _get_runtime_checkpoint_provider()
	return current != null and (provider == null or current == provider)


## 注册当前承载玩家背包和装备的场景。只保存 WeakRef，避免自动加载单例延长场景寿命。
func register_runtime_checkpoint_provider(provider: Node) -> void:
	if provider == null:
		return
	if _runtime_checkpoint_timer != null:
		_runtime_checkpoint_timer.stop()
	_runtime_checkpoint_dirty = false
	_pending_runtime_reason = ""
	_runtime_checkpoint_provider = weakref(provider)


func unregister_runtime_checkpoint_provider(provider: Node, flush_before_unregister := true) -> void:
	var current := _get_runtime_checkpoint_provider()
	if current != provider:
		return
	if flush_before_unregister:
		flush_runtime_checkpoint("scene_unload")
	_runtime_checkpoint_provider = null
	_runtime_checkpoint_dirty = false
	_pending_runtime_reason = ""
	if _runtime_checkpoint_timer != null:
		_runtime_checkpoint_timer.stop()


## 普通物品变化只标脏并重启短计时器；计时结束时才抓取一次完整快照并落盘。
func queue_runtime_checkpoint(reason: String = "runtime_changed", delay_seconds := RUNTIME_SAVE_DEBOUNCE_SECONDS) -> void:
	if _get_runtime_checkpoint_provider() == null:
		return
	_runtime_checkpoint_dirty = true
	_pending_runtime_reason = reason
	if _runtime_checkpoint_timer == null:
		flush_runtime_checkpoint(reason)
		return
	_runtime_checkpoint_timer.start(maxf(0.01, delay_seconds))


## 房门、暂停、退出等关键边界同步重新抓取，确保位置、格位和弹药都是最新值。
func flush_runtime_checkpoint(reason: String = "runtime_flush") -> bool:
	if _runtime_checkpoint_timer != null:
		_runtime_checkpoint_timer.stop()
	var snapshot := _capture_runtime_checkpoint()
	if snapshot.is_empty():
		return false
	var saved := set_active_run_checkpoint(snapshot, reason)
	_runtime_checkpoint_dirty = not saved
	if saved:
		_pending_runtime_reason = ""
	return saved


func _on_runtime_checkpoint_timer_timeout() -> void:
	_queue_snapshot_write(
		_pending_runtime_reason if not _pending_runtime_reason.is_empty() else "runtime_changed"
	)


func _capture_runtime_checkpoint() -> Dictionary:
	var provider := _get_runtime_checkpoint_provider()
	if provider == null:
		return {}
	# 只有明确移交独立快照的提供者可省去这次复制。异步写盘仍使用另一份私有数据。
	if provider.has_method("take_runtime_checkpoint_snapshot"):
		var owned: Variant = provider.call("take_runtime_checkpoint_snapshot")
		return owned if owned is Dictionary else {}
	if not provider.has_method("build_runtime_save_snapshot"):
		return {}
	var value: Variant = provider.call("build_runtime_save_snapshot")
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


func _get_runtime_checkpoint_provider() -> Node:
	if _runtime_checkpoint_provider == null:
		return null
	var provider: Variant = _runtime_checkpoint_provider.get_ref()
	return provider as Node if provider is Node and is_instance_valid(provider) else null


## 特殊技能只持久化基地选择。行动余量与档案事务分别由原 Owner 管理。
func get_special_skill_selection() -> String:
	_ensure_data()
	return data.special_skill_id


func commit_special_skill_selection(skill_id: String, expected_id: String) -> Dictionary:
	_ensure_data()
	if not SpecialItemCatalog.contains(skill_id):
		return {"success": false, "reason": "invalid_skill"}
	if not _finish_room_writes(true):
		return {"success": false, "reason": "save_failed"}
	var digest := FileAccess.get_sha256(save_path) if FileAccess.file_exists(save_path) else ""
	if digest != _verified_file_digest:
		var disk := _read_validated_profile()
		if not disk.is_empty():
			_apply_loaded_profile(disk)
		return {"success": false, "reason": "revision_conflict"}
	if expected_id != data.special_skill_id:
		return {"success": false, "reason": "revision_conflict"}
	if SpecialItemCatalog.get_item(skill_id).get("unlock") == "talent":
		var catalog := CHARACTER_CATALOG.read()
		var loaded := _read_character_progression_for_write(catalog)
		if not loaded.ok or not GROWTH_TALENTS.has_unlocked_special_skill(loaded.profile, catalog, skill_id):
			return {"success": false, "reason": "locked_skill"}
	if skill_id == expected_id:
		return {"success": true, "reason": "", "duplicate": true}
	var payload := data._to_dict().duplicate(true)
	payload["special_skill_id"] = skill_id
	var result := SaveService.write_profile(save_path, payload, data.save_revision,
		"special_skill_equip:%s" % skill_id, force_save_failure_for_test, digest, _verified_file_revision, digest)
	if bool(result.get("stale", false)):
		var disk := _read_validated_profile()
		if not disk.is_empty():
			_apply_loaded_profile(disk)
		return {"success": false, "reason": "revision_conflict"}
	if not _accept_write(result):
		return {"success": false, "reason": "save_failed"}
	data.special_skill_id = skill_id
	return {"success": true, "reason": ""}


## — 手电筒模块持久化 —
const FLASHLIGHT_MODULE_IDS := ["basic", "advanced", "efficient"]

func set_equipped_flashlight_module(module_id: String) -> bool:
	_ensure_data()
	if module_id not in FLASHLIGHT_MODULE_IDS:
		return false
	if not is_flashlight_module_unlocked(module_id):
		return false
	var previous := data.equipped_flashlight_module_id
	data.equipped_flashlight_module_id = module_id
	if save_base("flashlight_module_equip:%s" % module_id):
		return true
	data.equipped_flashlight_module_id = previous
	return false


func get_equipped_flashlight_module_id() -> String:
	_ensure_data()
	return data.equipped_flashlight_module_id


func is_flashlight_module_unlocked(module_id: String) -> bool:
	_ensure_data()
	match module_id:
		"basic":
			return true
		"advanced":
			return data.blueprint_attachment_tier >= 1 or "advanced" in data.unlocked_flashlight_modules
		"efficient":
			return "efficient" in data.unlocked_flashlight_modules
	return false


## 稀有模块实体在基地确认安装后转为永久解锁，不再要求把原物品留在保险柜。
func unlock_flashlight_module(module_id: String) -> bool:
	_ensure_data()
	if module_id not in FLASHLIGHT_MODULE_IDS:
		return false
	if module_id == "basic" or module_id in data.unlocked_flashlight_modules:
		return true
	data.unlocked_flashlight_modules.append(module_id)
	if save_base("flashlight_module_unlock:%s" % module_id):
		return true
	data.unlocked_flashlight_modules.erase(module_id)
	return false


func _migrate_flashlight_module_unlocks() -> bool:
	_ensure_data()
	var migrated := false
	for collection in [data.vault_items, data.pending_loadout_items]:
		for item in collection:
			if not (item is Dictionary):
				continue
			var module_id := str((item as Dictionary).get("module_id", ""))
			if module_id.is_empty() and str((item as Dictionary).get("id", "")) == "item_flashlight_efficient":
				module_id = "efficient"
			if module_id == "efficient" and module_id not in data.unlocked_flashlight_modules:
				data.unlocked_flashlight_modules.append(module_id)
				migrated = true
	return migrated


func get_facility_definitions() -> Array[Dictionary]:
	return FacilityCatalog.all_definitions()


func has_completed_first_boss() -> bool:
	_ensure_data()
	return FacilityService.is_mission_operations_unlocked(data)


func get_facility_snapshot(facility_id: String) -> Dictionary:
	_ensure_data()
	return FacilityService.get_snapshot(facility_id, data)


func get_facility_snapshots() -> Array[Dictionary]:
	_ensure_data()
	return FacilityService.get_all_snapshots(data)


## — 权威世界时钟 / 基地能源 —

func get_world_time_start_unix_seconds() -> int:
	_ensure_data()
	return data.world_time_start_unix_seconds


func get_world_time_elapsed_game_seconds() -> float:
	_ensure_data()
	return maxf(0.0, data.world_time_elapsed_game_seconds)


func set_world_time_elapsed_game_seconds(value: float, persist := false) -> bool:
	_ensure_data()
	data.world_time_elapsed_game_seconds = maxf(0.0, value)
	if persist:
		return save_base("world_time_update")
	return true


func sync_base_energy_to_game_time(
	elapsed_game_seconds: float = -1.0,
	persist := false
) -> Dictionary:
	_ensure_data()
	var now := elapsed_game_seconds
	if now < 0.0:
		now = data.world_time_elapsed_game_seconds
	var restored := EnergyService.sync_to_game_time(data, now)
	if persist and restored > 0.0001:
		save_base("base_energy_regeneration")
	var snapshot := EnergyService.get_snapshot(data, now)
	snapshot["restored"] = restored
	return snapshot


func is_base_power_on() -> bool:
	_ensure_data()
	return data.base_generator_enabled


func set_base_generator_enabled(enabled: bool) -> Dictionary:
	_ensure_data()
	if data.base_generator_enabled == enabled:
		return {"success": true, "powered": enabled}
	# 先结算旧开关状态的时间，停机时间永远不能补发电量。
	EnergyService.sync_to_game_time(data, data.world_time_elapsed_game_seconds)
	var previous_data := data
	var previous := data.base_generator_enabled
	data.base_generator_enabled = enabled
	if not save_base("base_generator_switch"):
		if data == previous_data:
			data.base_generator_enabled = previous
		return {"success": false, "reason": "存档失败，发电机开关未改变"}
	base_power_changed.emit(enabled)
	return {"success": true, "powered": enabled}


func get_base_energy_snapshot(elapsed_game_seconds: float = -1.0) -> Dictionary:
	_ensure_data()
	var now := elapsed_game_seconds
	if now < 0.0:
		now = data.world_time_elapsed_game_seconds
	return EnergyService.get_snapshot(data, now)


func get_recovery_facility_snapshot(player: Node) -> Dictionary:
	_ensure_data()
	var energy := get_base_energy_snapshot()
	var result := {
		"available": false,
		"reason": "未找到角色",
		"energy": energy,
		"plan": {},
	}
	if player == null or not is_instance_valid(player):
		return result
	var flashlight := player.get_node_or_null("PlayerFlashlight3D")
	if flashlight == null or not flashlight.has_method("get_charge_ratio"):
		result["reason"] = "手电恢复接口缺失"
		return result
	var current_hp := int(player.get("current_hp"))
	var max_hp := int(player.get("max_hp"))
	var plan := EnergyService.plan_recovery(
		current_hp,
		max_hp,
		float(flashlight.call("get_charge_ratio")),
		float(energy.get("current", 0.0))
	)
	result["plan"] = plan
	result["current_hp"] = current_hp
	result["max_hp"] = max_hp
	result["flashlight_charge_ratio"] = float(flashlight.call("get_charge_ratio"))
	result["available"] = (
		current_hp > 0
		and bool(plan.get("needed", false))
		and bool(plan.get("affordable", false))
	)
	if not is_base_power_on():
		result["available"] = false
		result["reason"] = "基地断电，请启动100层天台发电机"
	elif current_hp <= 0:
		result["reason"] = "倒地状态不能使用恢复设施"
	elif not bool(plan.get("needed", false)):
		result["reason"] = "生命与手电均已充满"
	elif not bool(plan.get("affordable", false)):
		result["reason"] = "基地电量不足，需要 %d" % int(plan.get("cost", 0))
	else:
		result["reason"] = "可恢复"
	return result


func consume_base_energy(amount: float, reason := "base_energy_consume") -> bool:
	_ensure_data()
	if amount <= 0.0 or not is_base_power_on():
		return false
	sync_base_energy_to_game_time(data.world_time_elapsed_game_seconds, false)
	if data.base_energy_current + 0.0001 < amount:
		return false
	var previous := data.base_energy_current
	data.base_energy_current = maxf(0.0, data.base_energy_current - amount)
	if save_base(reason):
		return true
	data.base_energy_current = previous
	return false


func add_base_energy(amount: float, reason := "base_energy_restore") -> bool:
	_ensure_data()
	if not is_base_power_on() or amount <= 0.0 or data.base_energy_current >= data.base_energy_capacity:
		return false
	var previous := data.base_energy_current
	data.base_energy_current = minf(
		data.base_energy_capacity, data.base_energy_current + amount
	)
	if save_base(reason):
		return true
	data.base_energy_current = previous
	return false


## 恢复事务以 Prefab 功能入口为单位：先校验玩家/手电，随后原子保存能源，
## 保存成功后才修改运行态 HP 与手电，避免存档失败时白扣或白送能源。
func recover_player_state_at_facility(player: Node) -> Dictionary:
	_ensure_data()
	if not is_base_power_on():
		return {"success": false, "reason": "基地断电，请启动100层天台发电机"}
	if player == null or not is_instance_valid(player):
		return {"success": false, "reason": "未找到角色"}
	if not player.has_method("heal"):
		return {"success": false, "reason": "角色恢复接口缺失"}
	var flashlight := player.get_node_or_null("PlayerFlashlight3D")
	if flashlight == null or not flashlight.has_method("get_charge_ratio"):
		return {"success": false, "reason": "手电恢复接口缺失"}
	var current_hp := int(player.get("current_hp"))
	var max_hp := int(player.get("max_hp"))
	if current_hp <= 0:
		return {"success": false, "reason": "倒地状态不能使用恢复设施"}
	sync_base_energy_to_game_time(data.world_time_elapsed_game_seconds, false)
	var plan := EnergyService.plan_recovery(
		current_hp,
		max_hp,
		float(flashlight.call("get_charge_ratio")),
		data.base_energy_current
	)
	if not bool(plan.get("needed", false)):
		return {"success": false, "reason": "生命与手电均已充满", "plan": plan}
	if not bool(plan.get("affordable", false)):
		return {
			"success": false,
			"reason": "基地电量不足，需要 %d" % int(plan.get("cost", 0)),
			"plan": plan,
		}
	var cost := float(plan.get("cost", 0))
	var previous := data.base_energy_current
	data.base_energy_current = maxf(0.0, data.base_energy_current - cost)
	if not save_base("base_recovery_facility"):
		data.base_energy_current = previous
		return {"success": false, "reason": "存档失败，基地电量未扣除", "plan": plan}
	player.call("heal", int(plan.get("missing_hp", 0)))
	if flashlight.has_method("restore_charge"):
		flashlight.call("restore_charge", float(plan.get("missing_flashlight_ratio", 0.0)), true)
	return {
		"success": true,
		"energy_spent": int(cost),
		"energy_remaining": data.base_energy_current,
		"hp_restored": int(plan.get("missing_hp", 0)),
		"flashlight_restored_ratio": float(plan.get("missing_flashlight_ratio", 0.0)),
		"plan": plan,
	}


func upgrade_facility(facility_id: String) -> Dictionary:
	_ensure_data()
	var definition: Dictionary = FacilityCatalog.get_definition(facility_id)
	if definition.is_empty():
		return {"success": false, "reason": "未知设施"}
	var building_type := int(definition.get("legacy_building_type", -1))
	if building_type < 0:
		return {"success": false, "reason": "该设施没有等级升级"}
	var cost := get_upgrade_cost(building_type)
	var result: Dictionary = FacilityService.apply_upgrade(facility_id, data, cost)
	if not bool(result.get("success", false)):
		return result
	if save_base():
		return result
	FacilityService.rollback_upgrade(result, data)
	return {"success": false, "reason": "存档失败，资源与等级已回滚"}

func record_run(success: bool, kills: int) -> void:
	data.record_run(success, kills)
	save_base()


## 将一次行动的统计、金币、撤离战利品／死亡保险中转和行动检查点清理
## 合并为一次存档提交。相同 transaction_id 重试只返回既有成功结果。
func commit_run_settlement(request: Dictionary) -> Dictionary:
	_ensure_data()
	var transaction_id := str(request.get("transaction_id", ""))
	if transaction_id.is_empty():
		return {"success": false, "reason": "行动结算缺少事务ID"}
	if not request.has("progression_candidate") and ShopService.has_completed(data.completed_transaction_ids, transaction_id):
		return {"success": true, "duplicate": true, "transaction_id": transaction_id}
	var success := bool(request.get("success", false))
	var outcome := str(request.get("outcome", "extraction" if success else "death"))
	if outcome not in GROWTH_PROFILE.OUTCOMES or success != (outcome == "extraction"):
		return {"success": false, "reason": "行动结算结果无效"}
	var growth_candidate: Dictionary = request.get("progression_candidate", {})
	var previous_growth := data.get_character_progression_record()
	var staged_growth := {}
	if not growth_candidate.is_empty():
		if growth_candidate.get("kind") != "settlement" or growth_candidate.get("outcome") != outcome or growth_candidate.get("transaction_id") != transaction_id:
			return {"success": false, "reason": "角色经验事务身份不一致"}
		var growth := _read_character_progression_for_write(CHARACTER_CATALOG.read())
		if not growth.ok:
			return {"success": false, "reason": growth.code}
		staged_growth = GROWTH_PROFILE.apply_candidate(growth.profile, growth_candidate)
		if not staged_growth.ok:
			return {"success": false, "reason": staged_growth.code}
		if staged_growth.duplicate:
			return {"success": true, "duplicate": true, "transaction_id": transaction_id}
	var kills := maxi(0, int(request.get("kills", 0)))
	var extraction_points := maxi(0, int(request.get("extraction_points", 0))) if success else 0
	var extraction_loot := ItemRegistry.without_retired_items(request.get("extraction_loot", []) as Array)
	var insurance_saved := ItemRegistry.without_retired_items(request.get("insurance_saved", []) as Array)
	# 战败归航的救援暂存：与本次结算**同一事务**落盘，写失败一起回滚。
	# 不放第二个事务的理由：结算已经成功、救援箱却没写进去，玩家会看到"救了但没救"。
	var rescue_items := ItemRegistry.without_retired_items(request.get("rescue_items", []) as Array)
	var transaction_data := data
	var old_expedition_02_unlocked := data.expedition_02_unlocked
	var old_unlocked_levels := data.expedition_unlocked_levels.duplicate()
	var old_total_runs := data.total_runs
	var old_successful_extractions := data.successful_extractions
	var old_total_kills := data.total_kills
	var old_points := data.extraction_points
	var old_loot := data.extraction_loot.duplicate(true)
	var old_insurance := data.pending_insurance_slots.duplicate(true)
	var old_rescue := data.rescue_cache.duplicate(true)
	var old_streak := data.rescue_defeat_streak
	var old_checkpoint := data.active_run_snapshot.duplicate(true)
	var old_transactions := data.completed_transaction_ids.duplicate()

	# 通关即解锁：由**解锁规则反查**「这一关通关后该开哪几关」，
	# 不再写 `if level_id == "expedition_01": expedition_02_unlocked = true`。
	# 原先那条硬编码支路漏掉了所有后来新增的关卡 —— 通关了也不解锁，且没有任何报错。
	if success:
		for unlocked_id in GameDesignConfig.expedition_levels_unlocked_by_clearing(
				str(request.get("expedition_level_id", ""))):
			_unlock_expedition_level_data(unlocked_id)
	if outcome != "abandon":
		data.record_run(success, kills)
	data.extraction_points += extraction_points
	if success:
		for raw_item in extraction_loot:
			if raw_item is Dictionary:
				var item := ShopService.ensure_item_instance((raw_item as Dictionary).duplicate(true))
				item["count"] = maxi(1, int(item.get("count", 1)))
				data.extraction_loot.append(item)
	else:
		for raw_entry in insurance_saved:
			if not raw_entry is Dictionary:
				continue
			var entry := raw_entry as Dictionary
			var item := (entry.get("item", entry) as Dictionary).duplicate(true)
			if item.is_empty():
				continue
			var count := maxi(1, int(entry.get("count", item.get("count", 1))))
			item.erase("count")
			var identity := _owned_item_identity(item)
			if not identity.is_empty() and _insurance_return_contains_identity(identity):
				continue
			data.pending_insurance_slots.append({
				"item": ShopService.ensure_item_instance(item),
				"count": count,
				"insurance_slot": maxi(0, int(entry.get("insurance_slot", data.pending_insurance_slots.size()))),
				"insured_at": int(entry.get("insured_at", Time.get_unix_time_from_system())),
			})
	# 救援暂存：整批替换（不是追加）。一次死亡只对应一箱，
	# 上一次没开就再死一次时，玩家拿到的应该是最新这次捞回来的东西。
	#
	# **只有请求里显式带 `rescue_items` 才动这份数据**：塔楼死亡不走救援箱，
	# 它不该顺手把一次还没开箱的远征救援清成空。
	if request.has("rescue_items"):
		data.rescue_cache.clear()
		for raw_entry in rescue_items:
			if not raw_entry is Dictionary:
				continue
			var entry := raw_entry as Dictionary
			var item := (entry.get("item", entry) as Dictionary).duplicate(true)
			if item.is_empty():
				continue
			var normalized := ShopService.ensure_item_instance(item)
			data.rescue_cache.append({
				"kind": "item",
				# `item_id` 必须与 `item.id` 同值：`RewardSink.materialize_ground_items`
				# 拿这两个字段做一致性校验，缺一个整批退回（表现为"箱子开了但地上什么都没有"）。
				"item_id": str(normalized.get("id", "")),
				"item": normalized,
				"count": maxi(1, int(entry.get("count", item.get("count", 1)))),
				"rescue_source": str(entry.get("rescue_source", "run")),
			})
	data.active_run_snapshot = (request.get("return_checkpoint", {}) as Dictionary).duplicate(true)
	# 连续战败计数：成功撤离清零，远征战败 +1（塔楼死亡不动它 —— 那套没有救援演出）。
	# 与救援暂存同一个事务：台词说的「这是第几次」必须和箱子里装的东西是同一次死亡。
	if success:
		data.rescue_defeat_streak = 0
	elif request.has("rescue_items"):
		data.rescue_defeat_streak = maxi(0, data.rescue_defeat_streak) + 1
	ShopService.append_completed(data.completed_transaction_ids, transaction_id)
	if not staged_growth.is_empty():
		data.replace_character_progression_record({"value": staged_growth.profile})
	if save_base("run_settlement:%s" % outcome):
		# 归航入账回执：**必须在写盘成功之后**盖 —— 钱没进账就先播动画，
		# 玩家会看到金币滚上去、重启后却少一笔。入账额 0（死亡/放弃）不盖。
		_stage_bank_receipt(old_points, extraction_points)
		return {
			"success": true,
			"duplicate": false,
			"transaction_id": transaction_id,
			"extraction_points": extraction_points,
			"insurance_return_count": insurance_saved.size() if not success else 0,
			"character_xp": int(growth_candidate.get("xp_delta", 0)),
		}
	# 并发冲突会让 save_base 重载权威档；只回滚仍是本次旧对象的情况。
	if data == transaction_data:
		data.expedition_02_unlocked = old_expedition_02_unlocked
		data.expedition_unlocked_levels = old_unlocked_levels
		data.total_runs = old_total_runs
		data.successful_extractions = old_successful_extractions
		data.total_kills = old_total_kills
		data.extraction_points = old_points
		data.extraction_loot = old_loot
		data.pending_insurance_slots = old_insurance
		data.rescue_cache = old_rescue
		data.rescue_defeat_streak = old_streak
		data.active_run_snapshot = old_checkpoint
		data.completed_transaction_ids.assign(old_transactions)
		data.replace_character_progression_record(previous_growth)
	return {"success": false, "reason": "存档失败，行动结算已整体回滚", "transaction_id": transaction_id}


func is_tutorial_completed() -> bool:
	_ensure_data()
	return data.tutorial_completed


func should_start_on_rooftop() -> bool:
	return not is_tutorial_completed()


func is_base99_rooftop_ladder_deployed() -> bool:
	_ensure_data()
	return data.base99_rooftop_ladder_deployed


func deploy_base99_rooftop_ladder() -> bool:
	_ensure_data()
	if data.base99_rooftop_ladder_deployed:
		return true
	data.base99_rooftop_ladder_deployed = true
	if save_base("base99_rooftop_ladder_deployed"):
		return true
	data.base99_rooftop_ladder_deployed = false
	return false


func mark_tutorial_completed() -> bool:
	_ensure_data()
	if data.tutorial_completed:
		return true
	data.tutorial_completed = true
	if save_base("tutorial_completed_on_99f_entry"):
		return true
	data.tutorial_completed = false
	return false

func unlock_building(type: int) -> bool:
	match type:
		0: data.workshop_unlocked = true
		1: data.greenhouse_unlocked = true
		2: data.scrapyard_unlocked = true
		3: data.divination_unlocked = true
		4: data.vault_unlocked = true
		5: data.blackmarket_unlocked = true
		6: data.archive_unlocked = true
	save_base()
	return true

func upgrade_building(type: int) -> bool:
	match type:
		0: data.workshop_level += 1
		1: data.greenhouse_level += 1
		2: data.scrapyard_level += 1
		3: data.divination_level += 1
		4: data.vault_level += 1
		5: data.blackmarket_level += 1
		6: data.archive_level += 1
	save_base()
	return true

func is_unlocked(type: int) -> bool:
	match type:
		0: return data.workshop_unlocked
		1: return data.greenhouse_unlocked
		2: return data.scrapyard_unlocked
		3: return data.divination_unlocked
		4: return data.vault_unlocked
		5: return data.blackmarket_unlocked
		6: return data.archive_unlocked
	return false

func get_level(type: int) -> int:
	match type:
		0: return data.workshop_level
		1: return data.greenhouse_level
		2: return data.scrapyard_level
		3: return data.divination_level
		4: return data.vault_level
		5: return data.blackmarket_level
		6: return data.archive_level
	return 0

# Building unlock costs (in extraction value points)
const UNLOCK_COSTS := {
	0: 100,  # workshop
	1: 80,   # greenhouse
	2: 60,   # scrapyard
	3: 120,  # divination
	4: 150,  # vault
	5: 90,   # blackmarket
	6: 110   # archive
}

# Building upgrade costs per level
const UPGRADE_BASE_COST := {
	0: 50,   # workshop
	1: 40,   # greenhouse
	2: 30,   # scrapyard
	3: 60,   # divination
	4: 75,   # vault
	5: 45,   # blackmarket
	6: 55    # archive
}

func get_unlock_cost(type: int) -> int:
	return UNLOCK_COSTS.get(type, 999)

func get_upgrade_cost(type: int) -> int:
	var base: int = UPGRADE_BASE_COST.get(type, 0)
	return base * (get_level(type) + 1)

func update_long_term_progress(progress_type: String, value: float) -> void:
	match progress_type:
		"blueprint": data.blueprint_progress = clamp(value, 0.0, 1.0)
		"bullet": data.bullet_variant_progress = clamp(value, 0.0, 1.0)
		"boss":
			# Legacy caller may publish only an already recorded final victory, not create one.
			if FacilityService.checkpoint_proves_first_boss(data.active_run_snapshot):
				set_active_run_checkpoint(data.active_run_snapshot, "first_boss_victory")
			return
		"zero_load": data.zero_load_extraction = true
		"five_tier": data.five_tier_weapon_made = true
	save_base()

func get_stats() -> Dictionary:
	return {
		"total_runs": data.total_runs,
		"successful_extractions": data.successful_extractions,
		"total_kills": data.total_kills,
		"extraction_rate": float(data.successful_extractions) / max(1, data.total_runs)
	}

## — 命运卡片局前选择 —
var pending_fate_card: Dictionary = {}

func set_pending_fate_card(card_data: Dictionary) -> void:
	pending_fate_card = card_data
	data.pending_fate_card = card_data
	save_base()

func get_pending_fate_card() -> Dictionary:
	return data.pending_fate_card

func clear_pending_fate_card() -> void:
	pending_fate_card = {}
	data.pending_fate_card = {}
	save_base()

## — 蓝图系统 —
func get_blueprint_tier(category_id: String) -> int:
	_ensure_data()
	match category_id:
		"gunbody": return data.blueprint_gunbody_tier
		"bullet": return data.blueprint_bullet_tier
		"attachment": return data.blueprint_attachment_tier
	return 0

func set_blueprint_tier(category_id: String, tier: int) -> void:
	_ensure_data()
	match category_id:
		"gunbody": data.blueprint_gunbody_tier = tier
		"bullet": data.blueprint_bullet_tier = tier
		"attachment": data.blueprint_attachment_tier = tier
	save_base()


func get_blueprint_upgrade_cost(category_id: String, current_tier: int = -1) -> int:
	var effective_tier := get_blueprint_tier(category_id) if current_tier < 0 else current_tier
	return BlueprintService.cost_for(category_id, effective_tier)


## 工坊升级唯一命令：余额、Tier 与幂等日志只做一次落盘，失败整体回滚。
func upgrade_blueprint(
	category_id: String, expected_tier: int, transaction_id: String = ""
) -> Dictionary:
	_ensure_data()
	if not is_base_power_on():
		return {"success": false, "reason": "基地断电，请启动100层天台发电机"}
	var effective_transaction_id := transaction_id
	if effective_transaction_id.is_empty():
		effective_transaction_id = ShopService.generate_transaction_id("blueprint_%s" % category_id)
	if ShopService.has_completed(data.completed_transaction_ids, effective_transaction_id):
		return {
			"success": true, "duplicate": true,
			"transaction_id": effective_transaction_id,
			"tier": get_blueprint_tier(category_id),
		}
	var current_tier := get_blueprint_tier(category_id)
	var plan := BlueprintService.plan(
		category_id, current_tier, expected_tier, data.extraction_points
	)
	if not bool(plan.get("success", false)):
		plan["transaction_id"] = effective_transaction_id
		return plan
	var transaction_data := data
	var old_points := data.extraction_points
	var old_transactions := data.completed_transaction_ids.duplicate()
	data.extraction_points = int(plan["new_points"])
	_set_blueprint_tier_without_save(category_id, int(plan["new_tier"]))
	ShopService.append_completed(data.completed_transaction_ids, effective_transaction_id)
	if save_base("blueprint_upgrade:%s:%d" % [category_id, int(plan["new_tier"])]):
		blueprint_tier_changed.emit(category_id, int(plan["new_tier"]), effective_transaction_id)
		return {
			"success": true, "duplicate": false,
			"transaction_id": effective_transaction_id,
			"category_id": category_id,
			"old_tier": current_tier,
			"tier": int(plan["new_tier"]),
			"cost": int(plan["cost"]),
			"points": data.extraction_points,
		}
	if data == transaction_data:
		data.extraction_points = old_points
		_set_blueprint_tier_without_save(category_id, current_tier)
		data.completed_transaction_ids.assign(old_transactions)
	return {
		"success": false, "code": "save_failed",
		"transaction_id": effective_transaction_id,
		"current_tier": get_blueprint_tier(category_id),
		"points": data.extraction_points,
	}


func _set_blueprint_tier_without_save(category_id: String, tier: int) -> void:
	match category_id:
		"gunbody": data.blueprint_gunbody_tier = tier
		"bullet": data.blueprint_bullet_tier = tier
		"attachment": data.blueprint_attachment_tier = tier

## — 资源点数系统 —
func get_extraction_points() -> int:
	return data.extraction_points

## 归航余额与已清零的行动快照必须在同一次写盘中提交。
func sweep_run_coins_into_bank(amount: int) -> Dictionary:
	if amount <= 0:
		return {"success": false, "reason": "invalid_amount"}
	_ensure_data()
	var snapshot := _capture_runtime_checkpoint()
	if snapshot.is_empty() or int(snapshot.get("run_currency", -1)) != amount:
		return {"success": false, "reason": "checkpoint_unavailable"}
	var original := data
	var before := data.extraction_points
	data.extraction_points += amount
	snapshot["run_currency"] = 0
	snapshot["run_value"] = 0
	var saved := set_active_run_checkpoint(snapshot, "run_coin_sweep")
	if not saved:
		if data == original:
			data.extraction_points = before
		return {"success": false, "reason": "save_failed"}
	_stage_bank_receipt(before, amount)
	return {"success": true, "delta": amount}


func add_extraction_points(amount: int) -> void:
	data.extraction_points += amount
	save_base()

func spend_extraction_points(amount: int) -> bool:
	_ensure_data()
	if amount <= 0:
		return false
	if data.extraction_points < amount:
		return false
	var transaction_data := data
	var old_points := data.extraction_points
	data.extraction_points -= amount
	if save_base("spend_extraction_points"):
		return true
	# save_base 会在检测到磁盘 revision 更新时重新加载权威档案；这种情况下
	# 只能回滚本次被修改的旧对象，不能用旧余额覆盖刚加载的新数据。
	if data == transaction_data:
		data.extraction_points = old_points
	return false

## ————————————————————————————————
## 归航入账回执（见文件头字段注释）
## ————————————————————————————————
## 读一份回执但**不消费**。给 HUD 判断"该不该播"用：远征场景要跳过，
## 跳过时不能把回执吃掉。
func peek_pending_bank_receipt() -> Dictionary:
	if _bank_receipt_delta <= 0:
		return {}
	return {
		"before": _bank_receipt_before,
		"delta": _bank_receipt_delta,
		"after": _bank_receipt_before + _bank_receipt_delta,
		"serial": _bank_receipt_serial,
	}

## 取走回执，**读即消费**：同一笔只播一次滚动。无回执时返回空字典。
func take_pending_bank_receipt() -> Dictionary:
	var receipt := peek_pending_bank_receipt()
	_bank_receipt_delta = 0
	return receipt

## 结算写盘成功后盖章。只在**钱真的进了长期余额**之后调用 ——
## 写盘失败、重复结算、入账额 0（死亡/放弃）都不该留下一份假回执。
func _stage_bank_receipt(before: int, delta: int) -> void:
	if delta <= 0:
		return
	_bank_receipt_before = maxi(0, before)
	_bank_receipt_delta = delta
	_bank_receipt_serial += 1

## — 保险柜物品持久化 —
func get_vault_items() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in data.vault_items:
		if item is Dictionary:
			result.append((item as Dictionary).duplicate(true))
	return result

func set_vault_items(items: Array[Dictionary]) -> void:
	data.vault_items = []
	for item in items:
		if not ItemRegistry.is_retired_item_entry(item):
			data.vault_items.append(ShopService.ensure_item_instance(item))
	save_base()

func add_vault_item(item: Dictionary) -> bool:
	var previous := data.vault_items.duplicate(true)
	var result := _try_add_owned_item(data.vault_items, item, _get_vault_capacity())
	if not bool(result.get("success", false)):
		return false
	data.vault_items = result.get("items", []) as Array
	if save_base("vault_add"):
		return true
	data.vault_items = previous
	return false

func remove_vault_item(index: int) -> bool:
	if index < 0 or index >= data.vault_items.size():
		return false
	data.vault_items.remove_at(index)
	save_base()
	return true

func _get_vault_capacity() -> int:
	# 长期保险柜基础容量为20格，设施等级继续提供增量扩展。
	return BASE_VAULT_CAPACITY + data.vault_level

func get_vault_capacity() -> int:
	return _get_vault_capacity()

func get_vault_free_slots() -> int:
	return max(0, _get_vault_capacity() - data.vault_items.size())


## — 基地自动贩卖机 —
func get_base_shop_goods() -> Array[Dictionary]:
	return ShopService.get_goods()


func purchase_base_shop_item(item_id: String, transaction_id: String = "", target_owner: String = "loadout") -> Dictionary:
	_ensure_data()
	if not is_base_power_on():
		return {"success": false, "reason": "基地断电，请启动100层天台发电机"}
	var effective_transaction_id := transaction_id
	if effective_transaction_id.is_empty():
		effective_transaction_id = ShopService.generate_transaction_id("buy")
	if ShopService.has_completed(data.completed_transaction_ids, effective_transaction_id):
		return {"success": true, "duplicate": true, "transaction_id": effective_transaction_id}
	var definition := ItemRegistry.get_instance().get_item(item_id)
	if definition.is_empty() or not bool(definition.get("base_shop_enabled", false)):
		return {"success": false, "reason": "商品未在基地货架上"}
	var price := int(definition.get("base_buy_price", 0))
	if price <= 0:
		return {"success": false, "reason": "商品购买价配置无效"}
	if data.extraction_points < price:
		return {"success": false, "reason": "金币不足"}
	if target_owner not in ["loadout", "vault"]:
		return {"success": false, "reason": "购买目标无效"}

	var purchased := ShopService.make_item_instance(definition, effective_transaction_id)
	var target_items: Array = data.pending_loadout_items if target_owner == "loadout" else data.vault_items
	var target_capacity := BASE_LOADOUT_CAPACITY if target_owner == "loadout" else _get_vault_capacity()
	var add_result := _try_add_owned_item(target_items, purchased, target_capacity)
	if not bool(add_result.get("success", false)):
		return {"success": false, "reason": str(add_result.get("reason", "目标空间不足"))}
	var transaction_data := data
	var old_transactions := data.completed_transaction_ids.duplicate()
	var old_points := data.extraction_points
	var old_target := target_items.duplicate(true)
	data.extraction_points -= price
	if target_owner == "loadout":
		data.pending_loadout_items = add_result.get("items", []) as Array
	else:
		data.vault_items = add_result.get("items", []) as Array
	ShopService.append_completed(data.completed_transaction_ids, effective_transaction_id)
	if save_base("shop_buy:%s" % item_id):
		return {
			"success": true,
			"transaction_id": effective_transaction_id,
			"price": price,
			"item": purchased.duplicate(true),
			"target_owner": target_owner,
			"slot_index": int(add_result.get("slot_index", -1)),
			"merged": bool(add_result.get("merged", false)),
		}
	if data == transaction_data:
		data.extraction_points = old_points
		if target_owner == "loadout":
			data.pending_loadout_items = old_target
		else:
			data.vault_items = old_target
		data.completed_transaction_ids.assign(old_transactions)
	return {"success": false, "reason": "存档失败，购买已回滚"}


func sell_base_shop_item(item_instance_id: String, transaction_id: String = "", source_owner: String = "vault") -> Dictionary:
	_ensure_data()
	var effective_transaction_id := transaction_id
	if effective_transaction_id.is_empty():
		effective_transaction_id = ShopService.generate_transaction_id("sell")
	if ShopService.has_completed(data.completed_transaction_ids, effective_transaction_id):
		return {"success": true, "duplicate": true, "transaction_id": effective_transaction_id}
	if source_owner not in ["loadout", "vault"]:
		return {"success": false, "reason": "出售来源无效"}
	var source_items: Array = data.pending_loadout_items if source_owner == "loadout" else data.vault_items
	var index := ShopService.find_vault_item_index(source_items, item_instance_id)
	if index < 0:
		return {"success": false, "reason": "%s中不存在该物品实例" % ("随身背包" if source_owner == "loadout" else "保险柜")}
	var sold := (source_items[index] as Dictionary).duplicate(true)
	var sell_price := ShopService.get_sell_price(sold) * maxi(1, int(sold.get("count", 1)))
	if sell_price <= 0:
		return {"success": false, "reason": "该物品不在自动贩卖机收购清单"}

	var transaction_data := data
	var old_transactions := data.completed_transaction_ids.duplicate()
	var old_points := data.extraction_points
	var old_source := source_items.duplicate(true)
	source_items.remove_at(index)
	if source_owner == "loadout":
		data.pending_loadout_items = source_items
	else:
		data.vault_items = source_items
	data.extraction_points += sell_price
	ShopService.append_completed(data.completed_transaction_ids, effective_transaction_id)
	if save_base("shop_sell:%s" % str(sold.get("id", "unknown"))):
		return {
			"success": true,
			"transaction_id": effective_transaction_id,
			"value": sell_price,
			"sold_item": sold,
		}
	if data == transaction_data:
		data.extraction_points = old_points
		if source_owner == "loadout":
			data.pending_loadout_items = old_source
		else:
			data.vault_items = old_source
		data.completed_transaction_ids.assign(old_transactions)
	return {"success": false, "reason": "存档失败，出售已回滚"}

func get_pending_loadout_items() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in data.pending_loadout_items:
		if item is Dictionary:
			result.append(item.duplicate(true))
	return result

func get_pending_loadout_capacity() -> int:
	return BASE_LOADOUT_CAPACITY

func get_pending_loadout_free_slots() -> int:
	return maxi(0, BASE_LOADOUT_CAPACITY - data.pending_loadout_items.size())

func transfer_base_storage_item(source_owner: String, source_index: int, target_owner: String, target_slot: int = -1, rotation: int = -1) -> Dictionary:
	_ensure_data()
	if source_owner == target_owner or source_owner not in ["vault", "loadout"] or target_owner not in ["vault", "loadout"]:
		return {"success": false, "reason": "请选择另一侧作为目标"}
	var source: Array = data.vault_items if source_owner == "vault" else data.pending_loadout_items
	var target: Array = data.vault_items if target_owner == "vault" else data.pending_loadout_items
	if source_index < 0 or source_index >= source.size() or not source[source_index] is Dictionary:
		return {"success": false, "reason": "来源格已变化，请重试"}
	var moved := (source[source_index] as Dictionary).duplicate(true)
	if rotation >= 0:
		moved["grid_rotation"] = rotation
	var target_capacity := _get_vault_capacity() if target_owner == "vault" else BASE_LOADOUT_CAPACITY
	var add_result := _try_add_owned_item(target, moved, target_capacity, target_slot)
	if not bool(add_result.get("success", false)):
		return add_result
	var transaction_data := data
	var old_vault := data.vault_items.duplicate(true)
	var old_loadout := data.pending_loadout_items.duplicate(true)
	source.remove_at(source_index)
	if source_owner == "vault":
		data.vault_items = source
		data.pending_loadout_items = add_result.get("items", []) as Array
	else:
		data.pending_loadout_items = source
		data.vault_items = add_result.get("items", []) as Array
	if save_base("storage_transfer:%s_to_%s" % [source_owner, target_owner]):
		return {
			"success": true,
			"item": moved,
			"source_owner": source_owner,
			"target_owner": target_owner,
			"slot_index": int(add_result.get("slot_index", -1)),
			"merged": bool(add_result.get("merged", false)),
		}
	if data == transaction_data:
		data.vault_items = old_vault
		data.pending_loadout_items = old_loadout
	return {"success": false, "reason": "存档失败，转移已回滚"}

func transfer_runtime_inventory_item(source_owner: String, source_index: int, inventory: InventoryModule, target_slot: int = -1, rotation: int = -1) -> Dictionary:
	_ensure_data()
	if inventory == null or source_owner not in ["vault", "inventory"]:
		return {"success": false, "reason": "当前背包未连接"}
	var transaction_data := data
	var old_vault := data.vault_items.duplicate(true)
	var old_inventory := inventory.get_slots_snapshot()
	var moved: Dictionary
	var merged := false
	if source_owner == "inventory":
		var slot_data := inventory.get_slot(source_index)
		if slot_data.is_empty():
			return {"success": false, "reason": "I键背包中的来源格已变化"}
		moved = (slot_data.get("item", {}) as Dictionary).duplicate(true)
		moved["count"] = int(slot_data.get("count", 1))
		if rotation >= 0:
			moved["grid_rotation"] = rotation
		var add_result := _try_add_owned_item(data.vault_items, moved, _get_vault_capacity(), target_slot)
		if not bool(add_result.get("success", false)):
			return add_result
		if not inventory.remove_from_slot(source_index, int(moved.get("count", 1))):
			return {"success": false, "reason": "I键背包物品已变化，请重试"}
		data.vault_items = add_result.get("items", []) as Array
		merged = bool(add_result.get("merged", false))
	else:
		if source_index < 0 or source_index >= data.vault_items.size() or not data.vault_items[source_index] is Dictionary:
			return {"success": false, "reason": "保险柜来源格已变化"}
		moved = (data.vault_items[source_index] as Dictionary).duplicate(true)
		if rotation >= 0:
			moved["grid_rotation"] = rotation
		var requested := maxi(1, int(moved.get("count", 1)))
		var added := inventory.put_item_in_empty_slot(target_slot, moved, requested) if target_slot >= 0 else inventory.add_item(moved, requested) == requested
		if not added:
			inventory.restore_slots_snapshot(old_inventory)
			return {"success": false, "reason": "当前I键背包空间不足"}
		data.vault_items.remove_at(source_index)
	if save_base("storage_transfer:%s_to_%s" % [source_owner, "vault" if source_owner == "inventory" else "inventory"]):
		return {"success": true, "item": moved, "source_owner": source_owner, "merged": merged}
	if data == transaction_data:
		data.vault_items = old_vault
	inventory.restore_slots_snapshot(old_inventory)
	return {"success": false, "reason": "存档失败，I键背包与保险柜已同时回滚"}

func purchase_base_shop_item_to_inventory(item_id: String, inventory: InventoryModule, transaction_id: String = "") -> Dictionary:
	_ensure_data()
	if not is_base_power_on():
		return {"success": false, "reason": "基地断电，请启动100层天台发电机"}
	if inventory == null:
		return {"success": false, "reason": "当前I键背包未连接"}
	var effective_transaction_id := transaction_id if not transaction_id.is_empty() else ShopService.generate_transaction_id("buy")
	if ShopService.has_completed(data.completed_transaction_ids, effective_transaction_id):
		return {"success": true, "duplicate": true, "transaction_id": effective_transaction_id}
	var definition := ItemRegistry.get_instance().get_item(item_id)
	if definition.is_empty() or not bool(definition.get("base_shop_enabled", false)):
		return {"success": false, "reason": "商品未在基地货架上"}
	var price := int(definition.get("base_buy_price", 0))
	if price <= 0 or data.extraction_points < price:
		return {"success": false, "reason": "金币不足" if price > 0 else "商品购买价配置无效"}
	var purchased := ShopService.make_item_instance(definition, effective_transaction_id)
	var transaction_data := data
	var old_transactions := data.completed_transaction_ids.duplicate()
	var old_inventory := inventory.get_slots_snapshot()
	var purchase_plan := inventory.plan_purchase_add(purchased, 1)
	if purchase_plan.is_empty():
		return {"success": false, "reason": "当前I键背包空间不足"}
	inventory.restore_slots_snapshot(purchase_plan["slots"])
	var old_points := data.extraction_points
	data.extraction_points -= price
	ShopService.append_completed(data.completed_transaction_ids, effective_transaction_id)
	if save_base("shop_buy_runtime:%s" % item_id):
		return {"success": true, "transaction_id": effective_transaction_id, "price": price, "item": purchased, "target_owner": "inventory"}
	if data == transaction_data:
		data.extraction_points = old_points
		data.completed_transaction_ids.assign(old_transactions)
	inventory.restore_slots_snapshot(old_inventory)
	return {"success": false, "reason": "存档失败，购买已回滚"}

func sell_runtime_inventory_item(inventory: InventoryModule, slot_index: int, transaction_id: String = "") -> Dictionary:
	_ensure_data()
	if inventory == null:
		return {"success": false, "reason": "当前I键背包未连接"}
	var effective_transaction_id := transaction_id if not transaction_id.is_empty() else ShopService.generate_transaction_id("sell")
	if ShopService.has_completed(data.completed_transaction_ids, effective_transaction_id):
		return {"success": true, "duplicate": true, "transaction_id": effective_transaction_id}
	var slot_data := inventory.get_slot(slot_index)
	if slot_data.is_empty():
		return {"success": false, "reason": "I键背包中的物品已变化"}
	var sold := (slot_data.get("item", {}) as Dictionary).duplicate(true)
	var count := maxi(1, int(slot_data.get("count", 1)))
	sold["count"] = count
	var sell_value := ShopService.get_sell_price(sold) * count
	if sell_value <= 0:
		return {"success": false, "reason": "该物品不在自动贩卖机收购清单"}
	var transaction_data := data
	var old_transactions := data.completed_transaction_ids.duplicate()
	var old_inventory := inventory.get_slots_snapshot()
	if not inventory.remove_from_slot(slot_index, count):
		return {"success": false, "reason": "I键背包中的物品已变化"}
	var old_points := data.extraction_points
	data.extraction_points += sell_value
	ShopService.append_completed(data.completed_transaction_ids, effective_transaction_id)
	if save_base("shop_sell_runtime:%s" % str(sold.get("id", "unknown"))):
		return {"success": true, "transaction_id": effective_transaction_id, "value": sell_value, "sold_item": sold}
	if data == transaction_data:
		data.extraction_points = old_points
		data.completed_transaction_ids.assign(old_transactions)
	inventory.restore_slots_snapshot(old_inventory)
	return {"success": false, "reason": "存档失败，出售已回滚"}

func stage_vault_item_for_loadout(vault_index: int) -> bool:
	return bool(transfer_base_storage_item("vault", vault_index, "loadout").get("success", false))

func remove_pending_loadout_item(loadout_index: int) -> bool:
	return bool(transfer_base_storage_item("loadout", loadout_index, "vault").get("success", false))

func _try_add_owned_item(items: Array, incoming: Dictionary, capacity: int, target_slot: int = -1) -> Dictionary:
	if ItemRegistry.is_retired_item_entry(incoming):
		return {"success": false, "reason": "该物品已退役"}
	var updated := items.duplicate(true)
	var normalized := ShopService.ensure_item_instance(incoming)
	var incoming_item_instance := str(normalized.get("item_instance_id", ""))
	var incoming_weapon_instance := str(normalized.get("weapon_instance_id", ""))
	for raw_existing in updated:
		if not raw_existing is Dictionary:
			continue
		var owned_existing := raw_existing as Dictionary
		if not incoming_item_instance.is_empty() and str(owned_existing.get("item_instance_id", "")) == incoming_item_instance:
			return {"success": false, "reason": "目标中已存在同一物品实例"}
		if not incoming_weapon_instance.is_empty() and str(owned_existing.get("weapon_instance_id", "")) == incoming_weapon_instance:
			return {"success": false, "reason": "目标中已存在同一枪械实例"}
	var remaining := maxi(1, int(normalized.get("count", 1)))
	var stack_max := maxi(1, int(normalized.get("stack_max", 1)))
	var content_id := str(normalized.get("id", normalized.get("weapon_content_id", "")))
	var first_slot := -1
	var merged := false
	if target_slot < 0 and stack_max > 1 and not content_id.is_empty():
		for index in updated.size():
			if not updated[index] is Dictionary:
				continue
			var existing := updated[index] as Dictionary
			if str(existing.get("id", existing.get("weapon_content_id", ""))) != content_id:
				continue
			var existing_count := maxi(1, int(existing.get("count", 1)))
			var room := maxi(0, maxi(1, int(existing.get("stack_max", stack_max))) - existing_count)
			if room <= 0:
				continue
			var amount := mini(room, remaining)
			existing["count"] = existing_count + amount
			updated[index] = existing
			remaining -= amount
			first_slot = index if first_slot < 0 else first_slot
			merged = true
			if remaining <= 0:
				break
	while remaining > 0:
		if updated.size() >= capacity:
			return {"success": false, "reason": "%s空间不足" % ("随身背包" if capacity == BASE_LOADOUT_CAPACITY else "保险柜")}
		var stack := normalized.duplicate(true)
		stack["count"] = mini(stack_max, remaining)
		if first_slot >= 0:
			stack.erase("item_instance_id")
			stack.erase("weapon_instance_id")
			stack = ShopService.ensure_item_instance(stack)
		updated.append(stack)
		if first_slot < 0:
			first_slot = updated.size() - 1
		remaining -= int(stack.get("count", 1))
	var original := _storage_board(items, capacity, true)
	var board := _storage_board(updated, original.get_capacity(), false, first_slot if target_slot >= 0 else -1, target_slot)
	if board == null:
		return {"success": false, "reason": "目标位置没有足够的连续空间"}
	return {"success": true, "items": _storage_items(board), "slot_index": first_slot, "merged": merged}

func clear_pending_loadout() -> void:
	var not_restored: Array = []
	for item in data.pending_loadout_items:
		if item is Dictionary and data.vault_items.size() < _get_vault_capacity():
			data.vault_items.append((item as Dictionary).duplicate(true))
		elif item is Dictionary:
			not_restored.append((item as Dictionary).duplicate(true))
	data.pending_loadout_items = not_restored
	save_base()

func consume_pending_loadout() -> Array[Dictionary]:
	var consumed: Array[Dictionary] = []
	for staged in data.pending_loadout_items:
		if not (staged is Dictionary):
			continue
		consumed.append((staged as Dictionary).duplicate(true))
	data.pending_loadout_items.clear()
	save_base()
	return consumed

func _find_matching_vault_item(target: Dictionary) -> int:
	var target_instance_id := str(target.get("weapon_instance_id", ""))
	var target_id: String = target.get("id", "")
	if not target_instance_id.is_empty():
		for i in data.vault_items.size():
			var candidate: Dictionary = data.vault_items[i]
			if str(candidate.get("weapon_instance_id", "")) == target_instance_id:
				return i
		return -1
	for i in data.vault_items.size():
		var item: Dictionary = data.vault_items[i]
		if target_id != "" and item.get("id", "") == target_id:
			return i
		if item == target:
			return i
	return -1


func sell_vault_weapon(weapon_instance_id: String) -> Dictionary:
	if weapon_instance_id.is_empty():
		return {"success": false, "reason": "缺少枪械实例ID"}
	var result := sell_base_shop_item(
		weapon_instance_id, ShopService.generate_transaction_id("vault_sell")
	)
	if bool(result.get("success", false)):
		result["weapon_instance_id"] = weapon_instance_id
	return result


func _migrate_owned_item_instances() -> void:
	if data == null:
		return
	for collection_name in ["vault_items", "pending_loadout_items", "extraction_loot"]:
		var source: Array = data.get(collection_name)
		var migrated: Array = []
		for raw_item in source:
			if raw_item is Dictionary:
				migrated.append(ShopService.ensure_item_instance(raw_item as Dictionary))
		data.set(collection_name, migrated)


## 1.7曾把死亡保险物写进只有独立BaseMenu才显示的撤离待领取栏。
## 99F实际会重载TowerDescent3D，因此把带旧标记的条目迁回专用原槽快照，
## 让已有玩家存档中的“消失物品”也能在下次进入基地时恢复。
func _migrate_legacy_insurance_returns() -> bool:
	if data == null:
		return false
	var migrated := false
	var retained_loot: Array = []
	for raw_item in data.extraction_loot:
		if not raw_item is Dictionary:
			continue
		var item := (raw_item as Dictionary).duplicate(true)
		if not bool(item.get("returned_by_insurance", false)):
			retained_loot.append(item)
			continue
		var slot_index := int(item.get("insurance_slot", data.pending_insurance_slots.size()))
		var count := maxi(1, int(item.get("count", 1)))
		item.erase("returned_by_insurance")
		item.erase("insurance_slot")
		item.erase("count")
		data.pending_insurance_slots.append({
			"item": item,
			"count": count,
			"insurance_slot": slot_index,
		})
		migrated = true
	if migrated:
		data.extraction_loot = retained_loot
	return migrated

## — 撤离战利品管理（返回大厅后待存入仓库）—
func get_extraction_loot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in data.extraction_loot:
		if item is Dictionary:
			result.append(item.duplicate(true))
	return result


## — 战败救援暂存（99F 浅灰救援箱的内容）—

## 当前待开箱的救援物资（副本，`[{kind, item, rescue_source}]`）。空 = 没有待开箱。
##
## 只读：不写盘、不消耗。开箱那一刻才由 `clear_rescue_cache()` 清空。
func get_rescue_cache() -> Array[Dictionary]:
	_ensure_data()
	var result: Array[Dictionary] = []
	if data == null:
		return result
	for entry in data.rescue_cache:
		if entry is Dictionary:
			result.append((entry as Dictionary).duplicate(true))
	return result


func has_rescue_cache() -> bool:
	_ensure_data()
	return data != null and not data.rescue_cache.is_empty()


## 清空救援暂存并落盘。返回是否**成功落盘**。
##
## 失败语义：内存里已经清掉（本局不再发第二遍），但磁盘上还是旧内容 ⇒
## 重启后会再开一次箱，等于白送。所以失败必须如实返回 false 并留 warning，
## 由调用方（救援箱）在日志里留痕，而不是静默当成功。
func clear_rescue_cache(reason: String = "rescue_chest_opened") -> bool:
	_ensure_data()
	if data == null:
		return false
	if data.rescue_cache.is_empty():
		return true
	var previous := data.rescue_cache.duplicate(true)
	data.rescue_cache.clear()
	if save_base(reason):
		return true
	data.rescue_cache = previous
	push_warning("[BaseManager] 救援暂存清空失败（%s），重启后可能重复开箱。" % reason)
	return false


## 连续战败次数（只读）。绿苔按它换台词，不参与任何数值。
func get_rescue_defeat_streak() -> int:
	_ensure_data()
	if data == null:
		return 0
	return maxi(0, data.rescue_defeat_streak)


## 验收/复位用：只改内存投影，不写盘（与 `replace_narrative_history_for_test` 同规格）。
func replace_rescue_cache_for_test(entries: Array) -> void:
	_ensure_data()
	if data == null:
		return
	data.rescue_cache.clear()
	for value in entries:
		if value is Dictionary:
			data.rescue_cache.append((value as Dictionary).duplicate(true))


func replace_rescue_defeat_streak_for_test(streak: int) -> void:
	_ensure_data()
	if data != null:
		data.rescue_defeat_streak = maxi(0, streak)


func store_insurance_return_items(entries: Array, transaction_id: String = "") -> Dictionary:
	_ensure_data()
	var effective_transaction_id := transaction_id if not transaction_id.is_empty() else ShopService.generate_transaction_id("insurance_return")
	if ShopService.has_completed(data.completed_transaction_ids, effective_transaction_id):
		return {"success": true, "duplicate": true, "transaction_id": effective_transaction_id}
	var transaction_data := data
	var old_transactions := data.completed_transaction_ids.duplicate()
	var old_pending := data.pending_insurance_slots.duplicate(true)
	var returned := 0
	for raw_entry in entries:
		if not raw_entry is Dictionary:
			continue
		var entry := raw_entry as Dictionary
		var item := (entry.get("item", entry) as Dictionary).duplicate(true)
		if item.is_empty():
			continue
		var count := maxi(1, int(entry.get("count", item.get("count", 1))))
		item.erase("count")
		var identity := _owned_item_identity(item)
		if not identity.is_empty() and _insurance_return_contains_identity(identity):
			continue
		data.pending_insurance_slots.append({
			"item": ShopService.ensure_item_instance(item),
			"count": count,
			"insurance_slot": maxi(0, int(entry.get("insurance_slot", returned))),
			"insured_at": int(entry.get("insured_at", Time.get_unix_time_from_system())),
		})
		returned += 1
	if returned <= 0 and not entries.is_empty():
		data.pending_insurance_slots = old_pending
		return {"success": false, "reason": "保险返还物无法写入基地保险格中转集合"}
	ShopService.append_completed(data.completed_transaction_ids, effective_transaction_id)
	if save_base("insurance_return"):
		return {"success": true, "returned_count": returned, "transaction_id": effective_transaction_id}
	if data == transaction_data:
		data.pending_insurance_slots = old_pending
		data.completed_transaction_ids.assign(old_transactions)
	return {"success": false, "reason": "存档失败，保险返还已回滚"}


func get_pending_insurance_slots() -> Array[Dictionary]:
	_ensure_data()
	# 兼容本次修复前已在内存中生成、尚未重新load_base的1.7数据。
	if _migrate_legacy_insurance_returns():
		save_base("migrate_runtime_insurance_return")
	var result: Array[Dictionary] = []
	for entry in data.pending_insurance_slots:
		if entry is Dictionary:
			result.append((entry as Dictionary).duplicate(true))
	return result


## 将死亡中转物与99F基地运行态检查点在同一次原子写盘中交接。
## 成功前不清中转集合，避免场景切换/断电窗口造成保险物永久丢失。
func commit_pending_insurance_to_runtime(snapshot: Dictionary) -> bool:
	_ensure_data()
	if data.pending_insurance_slots.is_empty():
		return true
	if snapshot.is_empty() or not bool(snapshot.get("valid", false)):
		return false
	var transaction_data := data
	var old_pending := data.pending_insurance_slots.duplicate(true)
	var old_checkpoint := data.active_run_snapshot.duplicate(true)
	data.pending_insurance_slots.clear()
	data.active_run_snapshot = snapshot.duplicate(true)
	if save_base("death_insurance_restored_to_99f"):
		return true
	if data == transaction_data:
		data.pending_insurance_slots = old_pending
		data.active_run_snapshot = old_checkpoint
	return false


func _owned_item_identity(item: Dictionary) -> String:
	var weapon_id := str(item.get("weapon_instance_id", ""))
	if not weapon_id.is_empty():
		return "weapon:" + weapon_id
	var item_id := str(item.get("item_instance_id", ""))
	if not item_id.is_empty():
		return "item:" + item_id
	return ""


func _insurance_return_contains_identity(identity: String) -> bool:
	for raw_entry in data.pending_insurance_slots:
		if not raw_entry is Dictionary:
			continue
		var entry := raw_entry as Dictionary
		var item := entry.get("item", entry) as Dictionary
		if _owned_item_identity(item) == identity:
			return true
	return false

func add_extraction_loot(item: Dictionary, count: int = 1) -> void:
	if ItemRegistry.is_retired_item_entry(item):
		return
	var new_item := ShopService.ensure_item_instance(item)
	var instance_id := str(new_item.get("weapon_instance_id", ""))
	if not instance_id.is_empty():
		for existing in data.extraction_loot:
			if existing is Dictionary and str(existing.get("weapon_instance_id", "")) == instance_id:
				return
	new_item["count"] = count
	data.extraction_loot.append(new_item)
	save_base()

func add_extraction_loot_items(items: Array[Dictionary]) -> void:
	for item in items:
		if item is Dictionary:
			add_extraction_loot(item, item.get("count", 1))
	save_base()

func get_extraction_loot_count() -> int:
	return data.extraction_loot.size()

func deposit_extraction_loot_item(index: int) -> bool:
	if index < 0 or index >= data.extraction_loot.size():
		return false
	var item: Dictionary = data.extraction_loot[index]
	if item.is_empty():
		data.extraction_loot.remove_at(index)
		save_base()
		return false
	if add_vault_item(item):
		data.extraction_loot.remove_at(index)
		save_base()
		return true
	return false

func deposit_all_extraction_loot() -> int:
	var deposited := 0
	# 逐个存入，溢出处理
	var overflow_count := 0
	for item in data.extraction_loot:
		if item is Dictionary and not item.is_empty():
			if add_vault_item(item):
				deposited += 1
			else:
				overflow_count += 1
	# 溢出转换为资源点数
	if overflow_count > 0:
		add_extraction_points(overflow_count * 5)
	data.extraction_loot.clear()
	save_base()
	return deposited

func discard_extraction_loot_item(index: int) -> void:
	if index < 0 or index >= data.extraction_loot.size():
		return
	data.extraction_loot.remove_at(index)
	save_base()

func clear_extraction_loot() -> void:
	data.extraction_loot.clear()
	save_base()


func is_expedition_level_unlocked(level_id: String) -> bool:
	_ensure_data()
	# 解锁规则**声明在关卡清单里**（`GameDesignConfig.EXPEDITION_LEVELS.unlock_policy`），
	# 本函数只执行规则。
	#
	# 这里原先是 `return level_id in ["expedition_01", "99"]` 的硬编码白名单 ——
	# 新增的远征03 不在白名单里，于是情报室的牌面写着「点击进入」，
	# 按下去却被判「尚未解锁」，玩家完全看不出该改哪。加一张关卡要改两处，
	# 就是这类"静默进不去"的固定来源。
	var expedition_entry := GameDesignConfig.expedition_level(level_id)
	# 既有存档明确授予的权限优先保留；主线规则不能回收旧权限。
	if level_id in data.expedition_unlocked_levels:
		return true
	var unlock_policy := str(expedition_entry.get("unlock_policy", GameDesignConfig.UNLOCK_POLICY_ALWAYS))
	if unlock_policy == "main_story":
		var required_key := str(expedition_entry.get("main_story_required_key", ""))
		return not required_key.is_empty() and MainStoryProgress.key_state(data.main_story, required_key) == MainStoryProgress.STATE_DEPOSITED
	if unlock_policy == GameDesignConfig.UNLOCK_POLICY_ALWAYS:
		return true
	# 旧档兼容：远征02 的历史专用布尔。`BaseData.from_dict()` 已做过一次迁移，
	# 这里再兜一次 —— 同项目其它实例可能按旧结构回写存档，把它冲回只带旧字段的形态。
	if level_id == "expedition_02" and data.expedition_02_unlocked:
		return true
	return _is_debug_unlock_override(level_id)


## 把某张关卡记入「已解锁」集合。
##
## `expedition_02_unlocked` 同步写：它是旧档与外部判定的既有读点
## （`FlashlightColorTweaker` 也在读），不能只更集合不更它。
func _unlock_expedition_level_data(level_id: String) -> void:
	if level_id.is_empty():
		return
	if not data.expedition_unlocked_levels.has(level_id):
		data.expedition_unlocked_levels.append(level_id)
	if level_id == "expedition_02":
		data.expedition_02_unlocked = true


## 调试直通用：远征关卡解锁的「覆盖」落点。
##
## 为什么正式标志之外还要一份覆盖：正式标志写在 `user://base_save.json` 里，
## 而那是**全项目共享**的存档 —— 只要还有第二个 Godot 实例（编辑器 / 无头探针 /
## 导出进程）活着，它就会按自己内存里的档周期性回写，把刚解锁的标志冲掉。
## 覆盖文件独立于存档，不受那些实例影响；读的时候与正式标志取或。
##
## 只由 P 键调试面板「预留」页写入；`debug_relock_*` 会把它清掉。
const DEBUG_UNLOCK_OVERRIDE_PATH := "user://expedition_debug_unlock.json"

var _debug_unlock_overrides: Dictionary = {}
var _debug_unlock_overrides_loaded := false


func _load_debug_unlock_overrides() -> void:
	if _debug_unlock_overrides_loaded:
		return
	_debug_unlock_overrides_loaded = true
	_debug_unlock_overrides.clear()
	if not FileAccess.file_exists(DEBUG_UNLOCK_OVERRIDE_PATH):
		return
	var file := FileAccess.open(DEBUG_UNLOCK_OVERRIDE_PATH, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_debug_unlock_overrides = parsed as Dictionary


func _write_debug_unlock_overrides() -> bool:
	var file := FileAccess.open(DEBUG_UNLOCK_OVERRIDE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(_debug_unlock_overrides) + "\n")
	file.close()
	return true


func _is_debug_unlock_override(level_id: String) -> bool:
	_load_debug_unlock_overrides()
	return bool(_debug_unlock_overrides.get(level_id, false))


## 调试直通：把某个远征关卡直接标记为已解锁，跳过正式前置条件。
##
## 正式解锁路径只有一条 —— `commit_run_settlement()` 里按
## `GameDesignConfig` 的 `unlock_policy` 反查出的「通关后该开哪几关」，
## 本方法供 P 键调试面板「预留」页使用，不参与任何正式结算流程，
## 也不改 `total_runs` / `successful_extractions`。
##
## 对 `unlock_policy = "always"` 的关卡返回 false：那类关卡本来就是开的，
## 「解锁」这件事对它们没有意义 —— 返回 true 会让调试面板显示一个假的成功回执。
##
## 同时写正式标志与调试覆盖：正式标志负责「存档干净时是对的」，
## 覆盖负责「存档被别的实例回写时仍然生效」。
func debug_unlock_expedition_level(level_id: String) -> bool:
	_ensure_data()
	if GameDesignConfig.expedition_unlock_policy(level_id) == GameDesignConfig.UNLOCK_POLICY_ALWAYS:
		return false
	_set_debug_unlock_override(level_id, true)
	if is_expedition_level_unlocked(level_id):
		return true
	_unlock_expedition_level_data(level_id)
	if save_base("debug_unlock_expedition:%s" % level_id):
		return true
	# 存档写失败不算失败 —— 覆盖已经生效；内存态保持与覆盖一致。
	return _is_debug_unlock_override(level_id)


## 调试直通的反向操作：把关卡退回未解锁，方便重新走一遍真实解锁流程。
## 只对 `unlock_policy = "on_clear"` 的关卡有意义；恒可进的关卡无法退回。
func debug_relock_expedition_level(level_id: String) -> bool:
	_ensure_data()
	if GameDesignConfig.expedition_unlock_policy(level_id) == GameDesignConfig.UNLOCK_POLICY_ALWAYS:
		return false
	_set_debug_unlock_override(level_id, false)
	if not is_expedition_level_unlocked(level_id):
		return true
	data.expedition_unlocked_levels.erase(level_id)
	if level_id == "expedition_02":
		data.expedition_02_unlocked = false
	if save_base("debug_relock_expedition:%s" % level_id):
		return true
	return not _is_debug_unlock_override(level_id)


func _set_debug_unlock_override(level_id: String, enabled: bool) -> void:
	_load_debug_unlock_overrides()
	if enabled:
		_debug_unlock_overrides[level_id] = true
	else:
		_debug_unlock_overrides.erase(level_id)
	if not _write_debug_unlock_overrides():
		push_error("[BaseManager] 调试解锁覆盖写入失败：%s" % DEBUG_UNLOCK_OVERRIDE_PATH)

## Persistent arrays keep their stable transaction indexes; spatial anchors are separate metadata.
func _storage_board(items: Array, capacity: int, recover: bool, manual_index: int = -1, manual_slot: int = -1) -> InventoryModule:
	var board := InventoryModule.new(capacity)
	for index in items.size():
		if not items[index] is Dictionary:
			continue
		var item: Dictionary = items[index].duplicate(true)
		item["storage_source_index"] = index
		var anchor := manual_slot if index == manual_index else int(item.get("storage_slot", -1))
		var rotation := int(item.get("grid_rotation", 0))
		if not board.can_place_item_at(item, anchor, rotation):
			if index == manual_index:
				return null
			var placement := board.find_valid_placement(item)
			while placement.is_empty() and recover:
				board.set_capacity(board.get_capacity() + 8)
				placement = board.find_valid_placement(item)
			if placement.is_empty():
				return null
			anchor = int(placement.slot)
			item["grid_rotation"] = int(placement.grid_rotation)
		board.put_item_in_empty_slot(anchor, item, maxi(1, int(item.get("count", 1))))
	return board

func _storage_items(board: InventoryModule) -> Array:
	var entries := board.get_occupied_slots()
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.item.get("storage_source_index", 0)) < int(b.item.get("storage_source_index", 0)))
	var items: Array = []
	for entry in entries:
		var item: Dictionary = entry.item.duplicate(true)
		item.erase("storage_source_index")
		item["storage_slot"] = int(entry.slot)
		item["count"] = int(entry.count)
		items.append(item)
	return items

func get_storage_grid(owner: String) -> InventoryModule:
	_ensure_data()
	return _storage_board(data.vault_items if owner == "vault" else data.pending_loadout_items, _get_vault_capacity() if owner == "vault" else BASE_LOADOUT_CAPACITY, true)

func move_storage_grid_item(owner: String, source_anchor: int, target_anchor: int, rotation: int = -1, sort_all: bool = false) -> bool:
	if owner not in ["vault", "loadout"]:
		return false
	var board := get_storage_grid(owner)
	if sort_all:
		board.sort_items()
	elif not board.move_or_swap_slots(source_anchor, target_anchor, rotation):
		return false
	var before: Array = (data.vault_items if owner == "vault" else data.pending_loadout_items).duplicate(true)
	if owner == "vault":
		data.vault_items = _storage_items(board)
	else:
		data.pending_loadout_items = _storage_items(board)
	if save_base("storage_layout"):
		return true
	if owner == "vault":
		data.vault_items = before
	else:
		data.pending_loadout_items = before
	return false
