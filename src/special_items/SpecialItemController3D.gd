class_name SpecialItemController3D
extends Node
## Owns the equipped special skill and its action budget. No inventory dependency.
signal changed(snapshot: Dictionary)
signal used(skill_id: String)
signal persistent_state_changed()

const RUN_SCHEMA := "special_skills_v2"
const LEGACY_SCHEMA := "special_items_v1"
var cooldown_remaining := 0.0
var pouring := false
var world: SpecialItemWorld3D
var _skill_id := SpecialItemCatalog.DEFAULT_SKILL
var _remaining := 0
var _definition: Dictionary = {}
var _player: Node3D
var _input_allowed: Callable
var _equip_allowed: Callable
var _read_selection: Callable
var _commit_selection: Callable
var _unlocked_by_weapon_talent: Callable
var _unlocked_by_character_talent: Callable
var _read_skill_tuning: Callable
var _character_ability_handler: Callable
var _clear_character_abilities: Callable
var _base_present := false
var _fixture_selection := ""
var _observed_profile_skill := ""
var _last_oil_position := Vector3.ZERO
var _has_oil_position := false
var _require_release := false
var _last_pour_cue := -1.0

func configure(player_node: Node3D, input_allowed: Callable, equip_allowed := Callable(), read_selection := Callable(), commit_selection := Callable(), unlocked_by_weapon_talent := Callable(), unlocked_by_character_talent := Callable(), character_ability_handler := Callable(), clear_character_abilities := Callable(), read_skill_tuning := Callable()) -> void:
	_player = player_node
	_input_allowed = input_allowed
	_equip_allowed = equip_allowed
	_read_selection = read_selection
	_commit_selection = commit_selection
	_unlocked_by_weapon_talent = unlocked_by_weapon_talent
	_unlocked_by_character_talent = unlocked_by_character_talent
	_read_skill_tuning = read_skill_tuning
	_character_ability_handler = character_ability_handler
	_clear_character_abilities = clear_character_abilities
	if not is_instance_valid(world):
		world = SpecialItemWorld3D.new()
		world.name = "SpecialItemWorld3D"
		_player.get_parent().add_child(world)
	_observed_profile_skill = _get_profile_selection()
	_set_fresh_loadout(_observed_profile_skill)
	_notify()

func can_equip() -> bool:
	return _equip_allowed.is_valid() and bool(_equip_allowed.call())

func _is_skill_unlocked(skill_id: String) -> bool:
	return SpecialItemCatalog.is_unlocked(skill_id, _unlocked_by_weapon_talent, _unlocked_by_character_talent)


## 长期天赋给出的额度与效能。控制器只读取投影，不自行解释节点。
func _skill_tuning() -> Dictionary:
	if not _read_skill_tuning.is_valid() or _skill_id.is_empty():
		return {}
	var value: Variant = _read_skill_tuning.call(_skill_id)
	return value if value is Dictionary else {}


func _effective_max_uses() -> int:
	return maxi(0, int(_definition.get("max_uses", 0)) + int(_skill_tuning().get("uses", 0)))


func _tuned_definition() -> Dictionary:
	var tuned := _definition.duplicate(true)
	var tuning := _skill_tuning()
	tuned["duration"] = float(tuned.get("duration", 0.0)) + float(tuning.get("duration", 0.0))
	tuned["talent_tuning"] = tuning
	return tuned

func get_skill_choices() -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	for definition: Dictionary in SpecialItemCatalog.definitions():
		var skill := str(definition.id)
		var unlocked := _is_skill_unlocked(skill)
		if str(definition.unlock) == "weapon_talent" and not unlocked:
			continue
		choices.append({
			"skill_id": skill, "name": definition.name, "description": definition.description,
			"max_uses": int(definition.max_uses), "equipped": skill == _skill_id,
			"unlocked": unlocked, "design_only": false,
		})
	return choices

func equip(skill_id: String) -> Dictionary:
	if not can_equip():
		return {"success": false, "reason": "base_only"}
	if not SpecialItemCatalog.contains(skill_id):
		return {"success": false, "reason": "invalid_skill"}
	if not _is_skill_unlocked(skill_id):
		return {"success": false, "reason": "locked_skill"}
	if skill_id == _skill_id:
		return {"success": true, "reason": "", "duplicate": true}
	if _commit_selection.is_valid():
		var result: Dictionary = _commit_selection.call(skill_id, _observed_profile_skill)
		if not bool(result.get("success", false)):
			return result
	elif _read_selection.is_valid():
		return {"success": false, "reason": "save_failed"}
	else:
		_fixture_selection = skill_id
	_observed_profile_skill = skill_id
	_set_fresh_loadout(skill_id)
	_notify()
	persistent_state_changed.emit()
	return {"success": true, "reason": ""}

## A new base entry only. Repeated occupancy and floor cleanup never grant uses.
func sync_base_presence(present: bool) -> void:
	if present == _base_present:
		return
	_base_present = present
	if not present:
		return
	_clear_character_ability_states()
	_refill_from_profile()

## If the profile was reloaded after a conflict, a reopened base picker sees the
## authoritative choice. This is not a retry of the failed equip command.
func refresh_base_selection() -> void:
	if not can_equip():
		return
	var selection := _get_profile_selection()
	var effective := selection if _is_skill_unlocked(selection) else SpecialItemCatalog.DEFAULT_SKILL
	if selection != _observed_profile_skill or effective != _skill_id:
		_refill_from_profile()

func _refill_from_profile() -> void:
	var previous := export_state()
	_observed_profile_skill = _get_profile_selection()
	_set_fresh_loadout(_observed_profile_skill)
	_notify()
	if export_state() != previous:
		persistent_state_changed.emit()

func _get_profile_selection() -> String:
	return str(_read_selection.call()) if _read_selection.is_valid() else _fixture_selection

func _set_fresh_loadout(selection: String) -> void:
	var skill := selection if _is_skill_unlocked(selection) else SpecialItemCatalog.DEFAULT_SKILL
	var definition := SpecialItemCatalog.get_item(skill)
	_set_state(skill, definition, int(definition.get("max_uses", 0)), 0.0)

func _set_state(skill: String, definition: Dictionary, amount: int, cooldown: float) -> void:
	_stop_pouring(Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	_skill_id = skill
	_definition = definition
	_remaining = clampi(amount, 0, _effective_max_uses())
	cooldown_remaining = clampf(cooldown if is_finite(cooldown) else 0.0, 0.0, float(definition.get("cooldown", 0.0)))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if not event.pressed:
			stop_pouring(false)
			return
		if _require_release or not can_use():
			return
		if _skill_id == SpecialItemCatalog.GASOLINE:
			pouring = _remaining > 0
			_has_oil_position = false
			if pouring:
				_pour_step()
		else:
			request_use()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		stop_pouring()

func can_use() -> bool:
	if not is_instance_valid(_player) or not is_instance_valid(world) or _definition.is_empty():
		return false
	if (_player is Player3D and not (_player as Player3D).combat_enabled) or int(_player.get("current_hp")) <= 0 or bool(_player.get("input_locked")):
		return false
	if _player.has_method("get_state_machine_state") and str(_player.call("get_state_machine_state")) not in ["idle", "moving"]:
		return false
	return not get_tree().paused and (not _input_allowed.is_valid() or bool(_input_allowed.call()))

func request_use() -> Dictionary:
	if not can_use():
		return {"success": false, "reason": "input_locked"}
	if _remaining < 1:
		return {"success": false, "reason": "no_uses"}
	if cooldown_remaining > 0.0001:
		return {"success": false, "reason": "cooldown"}
	if SpecialItemCatalog.is_character_ability(_skill_id):
		if not _is_skill_unlocked(_skill_id):
			return {"success": false, "reason": "locked_skill"}
		if not _character_ability_handler.is_valid():
			return {"success": false, "reason": "ability_unavailable"}
		var result: Variant = _character_ability_handler.call(_skill_id, _tuned_definition())
		if not result is Dictionary or not bool((result as Dictionary).get("success", false)):
			return {"success": false, "reason": str((result as Dictionary).get("reason", "ability_rejected")) if result is Dictionary else "ability_rejected"}
		_consume_use()
		return {"success": true, "reason": ""}
	if _skill_id == SpecialItemCatalog.GASOLINE:
		var placed := _pour_step()
		return {"success": placed, "reason": "" if placed else "world_rejected"}
	var forward: Vector3 = _player.get("aim_direction")
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	if not world.launch(_definition, _player, forward.normalized()):
		return {"success": false, "reason": "world_rejected"}
	_consume_use()
	return {"success": true, "reason": ""}

func _physics_process(delta: float) -> void:
	var was_cooling := cooldown_remaining > 0.0
	cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
	if pouring:
		# Modal controls can consume release; require a new press after being blocked.
		if not can_use() or not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			stop_pouring()
		else:
			_pour_step()
	if was_cooling and cooldown_remaining == 0.0:
		_notify()
	if _require_release and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_require_release = false

func _pour_step() -> bool:
	if not can_use() or _skill_id != SpecialItemCatalog.GASOLINE or _remaining <= 0 or cooldown_remaining > 0.0001:
		return false
	var at := _player.global_position
	if _has_oil_position:
		var offset := at - _last_oil_position
		if offset.length() < float(_definition.spacing):
			return false
		if offset.length() < 4.0:
			at = _last_oil_position + offset.normalized() * float(_definition.spacing)
	var result := world.deposit_oil(at, _player)
	if not bool(result.get("success", false)):
		return false
	if world.clock - _last_pour_cue >= 0.3:
		AudioManager.emit_event("special.pour", {"source_node": _player, "source_position": at, "volume_db": -10.0, "max_distance": 12.0})
		_last_pour_cue = world.clock
	_last_oil_position = result.position
	_has_oil_position = true
	_consume_use()
	return true

func _consume_use() -> void:
	_remaining -= 1
	cooldown_remaining = float(_definition.get("cooldown", 0.0))
	if _remaining == 0 and pouring:
		_stop_pouring(true)
	used.emit(_skill_id)
	_notify()
	persistent_state_changed.emit()

func stop_pouring(require_release := true) -> void:
	var was_pouring := pouring
	_stop_pouring(require_release)
	if was_pouring:
		_notify()

func _stop_pouring(require_release: bool) -> void:
	pouring = false
	_has_oil_position = false
	_require_release = require_release

func get_snapshot() -> Dictionary:
	return {
		"schema": RUN_SCHEMA, "skill_id": _skill_id, "name": str(_definition.get("name", "特殊技能")),
		"remaining": _remaining, "max_uses": _effective_max_uses(),
		"cooldown_remaining": cooldown_remaining, "cooldown_total": float(_definition.get("cooldown", 0.0)),
		"pouring": pouring,
	}

func export_state() -> Dictionary:
	return {"schema": RUN_SCHEMA, "skill_id": _skill_id, "remaining": _remaining, "cooldown_remaining": cooldown_remaining}

func restore_state(value: Variant, legacy_item_count := 0) -> void:
	_clear_character_ability_states()
	_base_present = false
	var snapshot: Dictionary = value if value is Dictionary else {}
	var schema := str(snapshot.get("schema", ""))
	var skill := str(snapshot.get("skill_id" if schema == RUN_SCHEMA else "item_id", ""))
	if value is Dictionary and (snapshot.is_empty() or (schema == LEGACY_SCHEMA and skill.is_empty())):
		_set_fresh_loadout(SpecialItemCatalog.DEFAULT_SKILL)
	elif (schema in [RUN_SCHEMA, LEGACY_SCHEMA] and SpecialItemCatalog.contains(skill)
		and (not SpecialItemCatalog.is_character_ability(skill) or (schema == RUN_SCHEMA and _is_skill_unlocked(skill)))):
		var definition := SpecialItemCatalog.get_item(skill)
		var amount := _count_value(snapshot.get("remaining", 0))
		if schema == LEGACY_SCHEMA:
			var open_fuel := _count_value(snapshot.get("fuel_units", 0))
			amount = mini(1, maxi(0, legacy_item_count))
			if skill == SpecialItemCatalog.GASOLINE:
				amount = open_fuel if open_fuel > 0 else (int(definition.max_uses) if amount > 0 else 0)
		var raw_cooldown: Variant = snapshot.get("cooldown_remaining", 0.0)
		var cooldown := float(raw_cooldown) if raw_cooldown is float or raw_cooldown is int else 0.0
		_set_state(skill, definition, amount, cooldown)
	else:
		_set_state(SpecialItemCatalog.DEFAULT_SKILL, SpecialItemCatalog.get_item(SpecialItemCatalog.DEFAULT_SKILL), 0, 0.0)
	_notify()

func _count_value(value: Variant) -> int:
	return int(clampf(float(value), 0.0, 65535.0)) if (value is int or value is float) and is_finite(float(value)) else 0

func _clear_character_ability_states() -> void:
	if _clear_character_abilities.is_valid():
		_clear_character_abilities.call()

func clear_world() -> void:
	_clear_character_ability_states()
	stop_pouring()
	if is_instance_valid(world):
		world.clear()
	_last_pour_cue = -1.0

func _notify() -> void:
	changed.emit(get_snapshot())
