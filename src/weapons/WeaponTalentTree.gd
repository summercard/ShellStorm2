class_name WeaponTalentTree
extends RefCounted

const CATALOG_PATH := "res://data/fate/weapon_talents.json"
const PER_TIER := 5
const TIERS := 8
const TOTAL_CHOICES := TIERS + 1 # First choose a form, then the eight existing nodes.
const TOTAL_CARDS := TOTAL_CHOICES * PER_TIER
const STATE_SCHEMA := 2
const MAX_CARDS := 2147483646
const LANES := ["A", "M", "B"]
const FORM_IDS := ["S", "F", "W"]
const FOCUS_MODES := {
	"F1A": "burst", "F1B": "heavy", "F2B": "charge", "F4B": "charge",
	"F6A": "rotary", "F6B": "charge", "F7B": "charge", "F8A": "rotary", "F8B": "charge",
}
const TURRET_MODES := {"automatic": "机枪", "scatter": "散弹", "beam": "光束"}
# Display only: old applied stat imprints must not be shown as the new original effects.
const LEGACY_STAT_GLYPHS := {"damage": "伤", "rate": "速", "critical": "暴", "magazine": "匣", "reserve": "备", "range": "程"}
const LEGACY_STAT_LABELS := {
	"damage": "伤害 +6%", "rate": "射速 +5%", "critical": "暴击率 +2 个百分点",
	"magazine": "弹匣 +2", "reserve": "备弹容量 +6", "range": "射程 +1 米",
}
static var _catalog: Dictionary = {}
static var _nodes: Dictionary = {}


static func _load() -> void:
	if not _catalog.is_empty():
		return
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if not value is Dictionary or int(value.get("schema", 0)) != 1:
		return
	_catalog = value
	for row: Dictionary in _catalog.get("nodes", []):
		_nodes[str(row.id)] = row


static func supports(content_id: String) -> bool:
	_load()
	return not _nodes.is_empty() and content_id == str(_catalog.get("weapon_content_id", ""))


static func fresh() -> Dictionary:
	return {"schema": STATE_SCHEMA, "form": "", "card_count": 0, "nodes": []}


## tier 0 is the first choice (form); tiers 1–8 keep their original node IDs.
static func cards_required(tier: int) -> int:
	return (tier + 1) * PER_TIER


static func _is_whole_in_range(value: Variant, max_value: int) -> bool:
	if not value is int and not value is float:
		return false
	var number := float(value)
	return is_finite(number) and number == floorf(number) and number >= 0.0 and number <= max_value


static func _has_valid_fields(state: Dictionary) -> bool:
	_load()
	if not state.get("nodes") is Array or not state.get("form") is String or not _is_whole_in_range(state.get("card_count"), MAX_CARDS):
		return false
	var form: String = state.form
	var nodes: Array = state.nodes
	if form.is_empty():
		return nodes.is_empty() and not state.has("turret_mode")
	if form not in FORM_IDS or nodes.size() > TIERS:
		return false
	for index in nodes.size():
		var id := str(nodes[index])
		if id.length() != 3 or id.left(2) != "%s%d" % [form, index + 1] or not _nodes.has(id):
			return false
	return not state.has("turret_mode") or ("W4M" in nodes and TURRET_MODES.has(str(state.turret_mode)))


static func decision_count(state: Dictionary) -> int:
	return 0 if str(state.get("form", "")).is_empty() else (state.get("nodes", []) as Array).size() + 1


static func is_valid(state: Dictionary) -> bool:
	if state.get("schema") != STATE_SCHEMA or not _has_valid_fields(state):
		return false
	var reached := mini(TOTAL_CHOICES, int(float(state.card_count) / PER_TIER))
	var taken := decision_count(state)
	var legacy: Variant = state.get("legacy_decisions", 0)
	if not _is_whole_in_range(legacy, taken):
		return false
	if taken < reached:
		return taken == reached - 1 and int(state.card_count) == cards_required(taken)
	return taken <= maxi(reached, int(legacy)) and taken <= reached + 1


## Restore an old earned form/node without pretending the gun earned five extra cards.
## Empty means unsupported/malformed; WeaponInstance keeps that payload untouched.
static func normalize_saved(state: Dictionary) -> Dictionary:
	var restored := state.duplicate(true)
	if state.get("schema") == 1 and not state.has("legacy_decisions") and _has_valid_fields(state):
		var count := int(state.card_count)
		var old_reached := mini(TIERS, int(float(count) / PER_TIER))
		var old_nodes: int = state.nodes.size()
		if str(state.form).is_empty():
			if count != 0:
				return {}
		elif old_nodes < old_reached - 1 or old_nodes > old_reached:
			return {}
		restored.schema = STATE_SCHEMA
		var taken := decision_count(state)
		if taken > int(float(count) / PER_TIER):
			restored.legacy_decisions = taken
	if not is_valid(restored):
		return {}
	restored.schema = STATE_SCHEMA
	restored.card_count = int(restored.card_count)
	if restored.has("legacy_decisions"):
		restored.legacy_decisions = int(restored.legacy_decisions)
	return restored


static func choices(state: Dictionary) -> Array[String]:
	var result: Array[String] = []
	if not is_valid(state):
		return result
	var next := decision_count(state)
	if next > TIERS or int(state.card_count) < cards_required(next):
		return result
	if next == 0:
		result.assign(FORM_IDS)
	else:
		for lane: String in LANES:
			result.append("%s%d%s" % [state.form, next, lane])
	return result


static func choose(state: Dictionary, node_id: String) -> Dictionary:
	if node_id.begins_with("turret:") and is_valid(state) and "W4M" in state.nodes:
		var mode := node_id.trim_prefix("turret:")
		if TURRET_MODES.has(mode) and mode != str(state.get("turret_mode", "automatic")):
			var next := state.duplicate(true)
			next.turret_mode = mode
			return next
		return {}
	if node_id not in choices(state):
		return {}
	var result := state.duplicate(true)
	if node_id in FORM_IDS:
		result.form = node_id
	else:
		result.nodes.append(node_id)
	return result


static func can_add_card(state: Dictionary) -> bool:
	return is_valid(state) and int(state.card_count) < MAX_CARDS and choices(state).is_empty()


static func add_card(state: Dictionary) -> Dictionary:
	if not can_add_card(state):
		return {}
	var result := state.duplicate(true)
	result.card_count = int(result.card_count) + 1
	return result


static func form_info(id: String) -> Dictionary:
	_load()
	return (_catalog.get("forms", {}).get(id, {}) as Dictionary).duplicate(true)


static func node_info(id: String) -> Dictionary:
	_load()
	return (_nodes.get(id, {}) as Dictionary).duplicate(true)


static func focus_mode(nodes: Array) -> String:
	for index in range(nodes.size() - 1, -1, -1):
		if FOCUS_MODES.has(nodes[index]):
			return FOCUS_MODES[nodes[index]]
	return "straight"


static func scatter_pattern(nodes: Array, round_index: int) -> Vector2:
	var degrees := 50.0
	if "S8A" in nodes:
		degrees = 66.0
	elif "S7A" in nodes and round_index % 2 == 0:
		degrees = 22.0
	return Vector2(9 if "S3A" in nodes else 5, deg_to_rad(degrees))


static func wing_count(nodes: Array) -> int:
	return 4 if "W6A" in nodes or "W8A" in nodes else (2 if "W2A" in nodes else 1)


static func attack_preview(state: Dictionary, candidate_id: String) -> Dictionary:
	var projected := choose(state, candidate_id)
	if projected.is_empty():
		return {}
	return {"before": _preview_stage(state), "after": _preview_stage(projected)}


static func _preview_stage(state: Dictionary) -> Dictionary:
	var form := str(state.form)
	var nodes: Array = state.nodes
	var latest := node_info(str(nodes[-1])) if not nodes.is_empty() else {}
	var pattern := scatter_pattern(nodes, 2) if form == "S" else Vector2(1.0, 0.0)
	return {
		"form": form, "pellets": int(pattern.x), "spread": pattern.y,
		"wings": wing_count(nodes) if form == "W" else 0,
		"mode": focus_mode(nodes) if form == "F" else "straight",
		"effect": latest.get("preview", ""),
	}


static func unlocks_skill(state: Dictionary, skill_id: String) -> bool:
	if not is_valid(state):
		return false
	for id: String in state.nodes:
		if _nodes[id].get("skill_id", "") == skill_id:
			return true
	return false


## Read-only card face reconstructed from the installed record. The legacy flag
## belongs to the recorded effect, not the ID: new cards of the same ID stay original.
static func installed_card(record: Dictionary) -> FateCard:
	if record.is_empty():
		return null
	var card_id := str(record.get("stable_card_id", ""))
	var card := FateCardPresets.get_by_card_id(card_id)
	if card == null:
		card = FateCard.new()
		card.stable_card_id = card_id
		card.card_name = str(record.get("tarot_name", "既有刻印"))
		card.description = "此刻印已保留原槽与冻结参数。"
	card.set_orientation(FateCard.Orientation.REVERSED if record.get("orientation") == "REVERSED" else FateCard.Orientation.UPRIGHT,
		float(record.get("orientation_roll", 0.0)))
	var frozen: Variant = record.get("effect_params_snapshot")
	if frozen is Dictionary and frozen.has("weapon_talent_stat"):
		var stat := str(frozen["weapon_talent_stat"])
		card.short_description = str(LEGACY_STAT_LABELS.get(stat, "已保留数值"))
		card.description = "旧版数值刻印 · " + card.short_description
		card.card_type = FateCard.CardType.ENHANCE
		card.effect = frozen.duplicate(true)
	return card
