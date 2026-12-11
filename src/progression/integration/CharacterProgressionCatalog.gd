extends RefCounted

const CATALOG := preload("res://src/progression/domain/ProgressionCatalog.gd")
const CONTENT := "res://data/progression/character_catalog.json"
const MODIFIERS := [
	"max_hp", "load_relief", "incoming_guard", "move", "light_drain",
	"light_capacity", "repeat_recoil", "healing", "landing", "reload_rate",
]
const TRIGGERS := [
	"low_hp_move", "light_start", "dash_cycle", "front_guard", "reverse_move",
	"dash_exit_move", "light_eta", "low_light_drain", "light_restart",
	"low_hp_guard", "retreat_move", "dash_lateral", "lit_move", "battery_warning",
	"battery_receipt", "emergency_guard", "turn_move", "stationary_drain",
	"patrol_drain", "critical_drain", "repeat_guard", "entry_guard", "dash_turn",
	"battery_forecast", "dim_stabilizer", "battery_inspect", "recovery_move", "dash_guard",
]
static var _catalog: CATALOG
static var _attempted := false

static func read() -> CATALOG:
	if _attempted:
		return _catalog
	_attempted = true
	var capabilities := {}
	for kind: String in ["modifier", "trigger"]:
		for effect_type: String in MODIFIERS if kind == "modifier" else TRIGGERS:
			capabilities[effect_type] = {
				"kind": kind, "scopes": ["character"],
				"params": {"amount": {"min": 0, "max": 100 if effect_type == "max_hp" else 1}},
			}
	# Skill execution stays with its own catalog/controller. Register only the
	# character abilities that actually have an installed action implementation.
	var skill_ids: Array[String] = []
	for value: Dictionary in SpecialItemCatalog.definitions():
		var known_id := str(value.get("id", ""))
		if not known_id.is_empty() and known_id not in skill_ids:
			skill_ids.append(known_id)
	for value: Dictionary in SpecialItemCatalog.design_definitions():
		var design_id := str(value.get("id", ""))
		if not design_id.is_empty() and design_id not in skill_ids:
			skill_ids.append(design_id)
	capabilities["special_skill_unlock"] = {"kind": "skill", "scopes": ["character"],
		"params": {"skill_id": {"ids": skill_ids}}}
	# 技能额度与效能是真实节点：数值由 ProgressionService.get_skill_tuning 汇总，
	# 控制器据此换算本次行动的可用次数和持续时间。
	capabilities["special_skill_uses"] = {"kind": "skill", "scopes": ["character"],
		"params": {"skill_id": {"ids": skill_ids}, "amount": {"min": 1, "max": 2, "integer": true}}}
	capabilities["special_skill_duration"] = {"kind": "skill", "scopes": ["character"],
		"params": {"skill_id": {"ids": skill_ids}, "amount": {"min": 0.1, "max": 5}}}
	capabilities["planned_skill_mastery"] = {"kind": "skill", "scopes": ["character"],
		"params": {"skill_id": {"ids": skill_ids}, "amount": {"min": 0.1, "max": 20}}}
	capabilities["planned_skill_evolution"] = {"kind": "skill", "scopes": ["character"],
		"params": {"skill_id": {"ids": skill_ids}, "choice": {"ids": ["a", "b"]}}}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTENT))
	if raw is Dictionary and raw.get("talents") is Array:
		for node: Variant in raw.talents:
			if not node is Dictionary:
				continue
			for effect: Variant in node.get("effects", []):
				if not effect is Dictionary or effect.get("effect_type") != "special_skill_unlock":
					continue
				var parameters: Variant = effect.get("params", {})
				if not parameters is Dictionary or not parameters.get("skill_id") is String:
					continue
				var skill_id: String = parameters.skill_id
				if not (SpecialItemCatalog.is_character_ability(skill_id) or SpecialItemCatalog.is_design_skill(skill_id)):
					continue
				var definition := SpecialItemCatalog.get_skill_definition(skill_id)
				# Immutable presentation metadata is derived from the actual skill
				# definition, never a second editable set of ability parameters.
				node["skill_preview"] = {"skill_id": skill_id, "name": definition.name,
					"max_uses": int(definition.max_uses), "duration": float(definition.duration),
					"description": str(definition.description)}
	var result := CATALOG.build(raw, capabilities)
	if result.ok:
		_catalog = result.catalog
	else:
		push_error("角色成长配置无效 · %s" % result)
	return _catalog

static func amounts(snapshot: Dictionary) -> Dictionary:
	var values := {}
	for field: String in ["modifiers", "trigger_specs"]:
		for effect: Dictionary in snapshot.get(field, []):
			var id: String = effect.effect_type
			values[id] = float(values.get(id, 0.0)) + float(effect.params.amount) * int(effect.rank)
	return values
