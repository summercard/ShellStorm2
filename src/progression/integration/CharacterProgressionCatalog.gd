extends RefCounted

const CATALOG := preload("res://src/progression/domain/ProgressionCatalog.gd")
const CONTENT := "res://data/progression/character_catalog.json"
const MODIFIERS := [
	"max_hp", "load_relief", "incoming_guard", "move", "light_drain",
	"light_capacity", "repeat_recoil", "healing", "landing",
]
const TRIGGERS := [
	"low_hp_move", "light_start", "dash_cycle", "front_guard", "reverse_move",
	"dash_exit_move", "light_eta", "low_light_drain", "light_restart",
	"low_hp_guard", "retreat_move", "dash_lateral", "lit_move", "battery_warning",
	"battery_receipt", "emergency_guard", "turn_move", "stationary_drain",
	"patrol_drain", "critical_drain", "repeat_guard", "entry_guard", "dash_turn",
	"battery_forecast", "dim_stabilizer", "battery_inspect", "recovery_move", "dash_guard",
]
const CHARACTER_SKILL_IDS := [
	"special_emergency_screen", "special_cryo_pulse", "special_scan_beacon",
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
	var skill_ids: Array[String] = CHARACTER_SKILL_IDS.duplicate()
	for value: Dictionary in SpecialItemCatalog.design_definitions():
		var skill_id := str(value.get("id", ""))
		if not skill_id.is_empty() and skill_id not in skill_ids:
			skill_ids.append(skill_id)
	capabilities["special_skill_unlock"] = {"kind": "skill", "scopes": ["character"],
		"params": {"skill_id": {"ids": skill_ids}}}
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
