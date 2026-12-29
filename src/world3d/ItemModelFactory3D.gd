class_name ItemModelFactory3D
extends RefCounted
## 共用内容身份的模型工厂；地面与预览按用途显式选择表现角色。

const MODEL_ROLE_PREVIEW := &"preview"
const MODEL_ROLE_GROUND := &"ground"
const MODEL_ROLE_ICON := &"icon"
const GROUND_DISPLAY_SCALE := {"item_battery_l": 1.30, "item_health_potion": 1.30}
const PIXELS := preload("res://src/pixel/pixel_items.gd")

static func create_model(item: Dictionary, _tint := Color(0.38, 0.88, 0.72), model_role: StringName = MODEL_ROLE_PREVIEW) -> Node3D:
	var root := Node3D.new()
	root.name = "ItemModel3D"
	var kind := get_model_kind(item)
	var key := str(item.get("id", ""))
	root.set_meta("model_role", model_role)
	root.set_meta("model_kind", kind)
	root.set_meta("asset_id", key)
	var span := 1.24 if kind == "weapon" else 0.9
	if model_role == MODEL_ROLE_GROUND:
		span *= float(GROUND_DISPLAY_SCALE.get(key, 1.0))
	var sprite := PIXELS.sprite(item, span)
	sprite.position.y = sprite.texture.get_height() * sprite.pixel_size * 0.38
	if kind == "weapon":
		sprite.name = "WeaponModel"
		sprite.set_meta("weapon_item_data", item.duplicate(true))
		var upgrades: Variant = item.get("fate_upgrades", [])
		sprite.set_meta("fate_slot_used", upgrades.size() if upgrades is Array else 0)
	elif kind == "backpack":
		root.set_meta("backpack_extra_slots", int(item.get("extra_slots", 2)))
	root.add_child(sprite)
	return root

static func is_fate_card_drop_data(item: Dictionary) -> bool:
	return str(item.get("type", "")) == "fate_pickup" \
		and str(item.get("id", "")) == "item_fate_card_drop"


static func get_item_color(item: Dictionary) -> Color:
	var kind := get_model_kind(item)
	var type_color := {
		"weapon": Color(0.96, 0.52, 0.12),
		"backpack": Color(0.16, 0.78, 0.72),
		"bullet": Color(0.26, 0.66, 1.0),
		"attachment": Color(0.70, 0.40, 1.0),
		"heal": Color(0.24, 0.94, 0.50),
		"ammo": Color(0.20, 0.68, 1.0),
		"beacon": Color(1.0, 0.34, 0.10),
		"currency": Color(1.0, 0.72, 0.12),
		"crate": Color(0.80, 0.56, 0.22),
	}.get(kind, Color(0.34, 0.86, 0.72)) as Color
	var rarity_color := {
		"uncommon": Color(0.28, 0.90, 0.48),
		"rare": Color(0.22, 0.60, 1.0),
		"epic": Color(0.68, 0.34, 1.0),
		"legendary": Color(1.0, 0.48, 0.10),
	}.get(str(item.get("rarity", "common")), type_color) as Color
	return type_color.lerp(rarity_color, 0.42).lightened(0.08)


static func get_model_kind(item: Dictionary) -> String:
	if str(item.get("type", "")) == "special_item":
		return "special_item"
	var item_id := str(item.get("id", ""))
	var item_type := str(item.get("type", ""))
	var subtype := str(item.get("subtype", ""))
	if is_fate_card_drop_data(item):
		return "fate_pickup"
	if bool(item.get("is_currency", false)) or item_id == "__currency__":
		return "currency"
	if item_type == "weapon" or subtype == "gun_body":
		return "weapon"
	if item_type == "equipment" and subtype == "backpack":
		return "backpack"
	if subtype == "bullet":
		return "bullet"
	if item_type == "attachment" or subtype in ["muzzle", "magazine", "mount"]:
		return "attachment"
	if str(item.get("use_action", "")) == "heal":
		return "heal"
	if str(item.get("use_action", "")) == "refill_ammo":
		return "ammo"
	if item_id == "item_beacon":
		return "beacon"
	return "crate"


static func count_mesh_instances(root: Node) -> int:
	var count := 1 if root is MeshInstance3D else 0
	for child in root.get_children():
		count += count_mesh_instances(child)
	return count
