class_name SpecialItemCatalog
extends RefCounted
## 技能定义与旧实体投影共用稳定 ID，但只有控制器拥有技能额度。
const PATH := "res://data/special_items/catalog.json"
const GRENADE := "special_grenade"
const MOLOTOV := "special_molotov"
const GASOLINE := "special_gasoline"
const DEFAULT_SKILL := GRENADE
static var _definitions: Dictionary = {}

static func definitions() -> Array[Dictionary]:
	_load()
	var result: Array[Dictionary] = []
	for value: Dictionary in _definitions.values():
		result.append(value.duplicate(true))
	return result

static func get_item(skill_id: String) -> Dictionary:
	_load()
	return (_definitions.get(skill_id, {}) as Dictionary).duplicate(true)

static func contains(skill_id: String) -> bool:
	_load()
	return _definitions.has(skill_id)

static func is_unlocked(skill_id: String, unlocked_by_talent: Callable = Callable()) -> bool:
	_load()
	var definition := _definitions.get(skill_id, {}) as Dictionary
	match str(definition.get("unlock", "")):
		"base":
			return true
		"talent", "weapon_talent":
			return unlocked_by_talent.is_valid() and bool(unlocked_by_talent.call(skill_id))
	return false

# Preserve existing owned items and the rescue grant without offering them for sale.
# New skills need not have a compatibility projection at all.
static func legacy_item_definitions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for definition: Dictionary in definitions():
		if not definition.has("legacy_sell_price"):
			continue
		result.append({
			"id": definition.id, "name": definition.name, "type": "special_item",
			"subtype": definition.subtype, "rarity": definition.rarity, "asset_id": definition.asset_id,
			"description": "旧物资 · 可回收；不提供特殊技能次数。请在99F基地的特殊技能槽更换技能。",
			"stack_max": 10, "grid_size": [1, 1], "tags": ["special_item", "consumable"],
			"price": int(definition.legacy_item_value), "base_sell_price": int(definition.legacy_sell_price),
			"base_buy_price": 0, "base_shop_enabled": false, "base_stock_rule": "not_listed",
			"legacy_special_supply": true,
		})
	return result

static func _load() -> void:
	if not _definitions.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary or str(parsed.get("schema", "")) != "special_skill_catalog_v2":
		push_error("SPECIAL_SKILL_CATALOG_INVALID")
		return
	for value: Dictionary in parsed.get("items", []):
		_definitions[str(value.id)] = value
