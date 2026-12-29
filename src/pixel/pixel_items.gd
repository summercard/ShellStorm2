extends RefCounted
## A single inventory skin shared by the HUD, vending slots, ground loot and training racks.
const WEAPONS := preload("res://src/pixel/pixel_weapons.gd")
const ATLAS := preload("res://assets/art/pixel/items/pixel_items.png")
const KEYS := [
	"equipment_backpack_2", "equipment_backpack_4", "equipment_backpack_8",
	"mod_bullet_standard", "mod_bullet_sticky", "mod_bullet_bounce",
	"mod_bullet_piercing", "mod_bullet_explosive", "mod_bullet_homing",
	"mod_bullet_blackhole", "mod_bullet_balloon", "item_health_potion",
	"item_battery_s", "item_battery_l", "item_cell_pack",
	"item_flashlight_basic", "item_flashlight_advanced", "item_flashlight_efficient",
	"item_beacon", "special_grenade", "special_molotov", "special_gasoline",
	"__currency__", "item_fate_card_drop", "crate"
]
static var _textures := {}

static func backpack(slots: int) -> Texture2D:
	return _tile("equipment_backpack_%d" % (8 if slots >= 8 else 4 if slots >= 4 else 2))

static func _tile(key: String) -> Texture2D:
	if not _textures.has(key):
		var index := KEYS.find(key)
		if index < 0:
			return _tile("crate")
		var tex := AtlasTexture.new()
		tex.atlas = ATLAS
		tex.region = Rect2((index % 6) * 40, floori(index / 6.0) * 40, 40, 40)
		tex.filter_clip = true
		_textures[key] = tex
	return _textures[key]

static func icon(item: Dictionary) -> Texture2D:
	var key := str(item.get("id", item.get("item_id", "")))
	if item.get("is_currency", false):
		return _tile("__currency__")
	if item.get("subtype") == "backpack" and item.has("extra_slots"):
		return backpack(int(item.extra_slots))
	if item.get("type") == "special_skill" and not key in KEYS:
		key = str(SpecialItemCatalog.get_item(key).get("base_action", key))
	if key in KEYS:
		return _tile(key)
	if WEAPONS.has(key):
		return WEAPONS.icon(key)
	var assembly := str(item.get("assembly_id", item.get("gun_id", "")))
	if WEAPONS.has(assembly):
		return WEAPONS.icon(assembly)
	if key.begins_with("weapon_"):
		var bp := "bp_" + key.trim_prefix("weapon_")
		if WEAPONS.has(bp):
			return WEAPONS.icon(bp)
	return _tile(assembly)

static func sprite(item: Dictionary, span: float) -> Sprite3D:
	var node := Sprite3D.new()
	node.name = "PixelItem"
	node.texture = icon(item)
	node.pixel_size = span / maxf(node.texture.get_width(), node.texture.get_height())
	node.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.shaded = true
	node.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
