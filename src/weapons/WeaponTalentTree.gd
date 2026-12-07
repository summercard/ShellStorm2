class_name WeaponTalentTree
extends RefCounted

const CATALOG_PATH := "res://data/fate/weapon_talents.json"
const PER_TIER := 5
const TIERS := 8
const LANES := ["A", "M", "B"]
const FORM_IDS := ["S", "F", "W"]
const FOCUS_MODES := {
	"F1A": "burst", "F1B": "heavy", "F2B": "charge", "F4B": "charge",
	"F6A": "rotary", "F6B": "charge", "F7B": "charge", "F8A": "rotary", "F8B": "charge",
}
const TURRET_MODES := {"automatic": "机枪", "scatter": "散弹", "beam": "光束"}
const STAT_GLYPHS := {"damage": "伤", "rate": "速", "critical": "暴", "magazine": "匣", "reserve": "备", "range": "程"}
const STAT_ROWS := {
	"damage": ["fate_damage_multiplier", 1.0, 1.06, "伤害 +6%"],
	"rate": ["fire_rate", 4.6, 1.05, "射速 +5%"],
	"critical": ["talent_critical_bonus", 0.0, 0.02, "暴击率 +2 个百分点"],
	"magazine": ["magazine_size", 20, 2, "弹匣 +2"],
	"reserve": ["reserve_ammo", 120, 6, "备弹容量 +6"],
	"range": ["range", 10.0, 1.0, "射程 +1 米"],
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
	return {"schema": 1, "form": "", "card_count": 0, "nodes": []}


static func is_valid(state: Dictionary) -> bool:
	_load()
	if not state.get("schema") in [1, 1.0] or not state.get("nodes") is Array:
		return false
	var count: Variant = state.get("card_count")
	if (not count is int and not count is float) or not is_finite(float(count)) or float(count) != floorf(float(count)) or float(count) < 0.0 or float(count) > 2147483646.0:
		return false
	var form := str(state.get("form", ""))
	var nodes: Array = state.nodes
	if form.is_empty():
		return int(count) == 0 and nodes.is_empty()
	var reached := mini(TIERS, int(float(count) / PER_TIER))
	if form not in FORM_IDS or nodes.size() > reached or nodes.size() < reached - 1:
		return false
	for index in nodes.size():
		var id := str(nodes[index])
		if id.length() != 3 or id.left(2) != "%s%d" % [form, index + 1] or not _nodes.has(id):
			return false
	if state.has("turret_mode") and (not "W4M" in nodes or not TURRET_MODES.has(str(state.turret_mode))):
		return false
	return true


static func choices(state: Dictionary) -> Array[String]:
	var result: Array[String] = []
	if not is_valid(state):
		return result
	var form := str(state.form)
	if form.is_empty():
		result.assign(FORM_IDS)
		return result
	var next: int = state.nodes.size() + 1
	if next <= TIERS and int(state.card_count) >= next * PER_TIER:
		for lane: String in LANES:
			result.append("%s%d%s" % [form, next, lane])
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


static func add_card(state: Dictionary) -> Dictionary:
	if not is_valid(state) or not choices(state).is_empty():
		return {}
	var result := state.duplicate(true)
	result.card_count = mini(2147483646, int(result.card_count) + 1)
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


static func project_card(card: FateCard) -> FateCard:
	if card == null or card.scope != FateCard.Scope.WEAPON:
		return card
	_load()
	var projected := FateCardPresets.get_by_card_id(card.get_stable_card_id())
	if projected == null:
		return card
	projected.set_orientation(card.orientation, card.orientation_roll)
	var stat := str(_catalog.get("ordinary_cards", {}).get(card.get_stable_card_id(), "damage"))
	projected.description = str(STAT_ROWS[stat][3])
	projected.short_description = projected.description
	projected.card_type = FateCard.CardType.ENHANCE
	projected.effect = {"weapon_talent_stat": stat}
	projected.visual = {}
	projected.target_rules.clear()
	return projected


static func apply_stat(card: FateCard, tree: WeaponAssemblyTree) -> bool:
	if card == null or tree == null or tree.root == null:
		return false
	var stat := str(card.effect.get("weapon_talent_stat", ""))
	if not STAT_ROWS.has(stat):
		return false
	var row: Array = STAT_ROWS[stat]
	var stats := tree.root.get_base_stats()
	var key := str(row[0])
	var value := float(stats.get(key, row[1]))
	if stat in ["damage", "rate"]:
		# Multipliers eventually plateau without allowing repeated upgrades to overflow.
		var ceiling := 6.0 if stat == "damage" else 20.0
		stats[key] = maxf(value, minf(ceiling, value * float(row[2])))
	else:
		var limits := {"critical": 0.75, "magazine": 120.0, "reserve": 720.0, "range": 60.0}
		stats[key] = maxf(value, minf(float(limits[stat]), value + float(row[2])))
	tree.root.set_base_stats(stats)
	tree.refresh_stats()
	return true
