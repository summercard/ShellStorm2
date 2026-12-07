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
	var result := CATALOG.build(JSON.parse_string(FileAccess.get_file_as_string(CONTENT)), capabilities)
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
