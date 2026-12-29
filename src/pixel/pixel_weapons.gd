extends RefCounted
## Shared by hand, inventory, weapon stands, drops and talent modules.
## Packed rects are in atlas pixels. Frame offsets use +Y down, relative to the trigger.
const BASE := "res://assets/art/pixel/weapons/"
const ALIASES := {
	"Att_TripleMuzzle": "attach_triple_muzzle", "Att_RubberStock": "attach_rubber_stock",
	"Att_Scope": "attach_scope", "Att_BigMag": "attach_big_mag",
	"Att_Fan": "attach_fan", "Att_CopySticker": "attach_copy_sticker",
}
static var _index: Dictionary = {}
static var _icons: Dictionary = {}
static var _ink: Texture2D
static var _relief: Texture2D

static func color() -> Texture2D:
	if _ink == null:
		_ink = load(BASE + "arsenal.png") as Texture2D
	return _ink


static func normal() -> Texture2D:
	if _relief == null:
		_relief = load(BASE + "arsenal_normal.png") as Texture2D
	return _relief


static func _ensure_index() -> void:
	if not _index.is_empty():
		return
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BASE + "arsenal.json"))
	for key in source:
		var frames: Array[Dictionary] = []
		for data: Array in source[key]:
			frames.append({
				"rect": Rect2(data[0],data[1],data[2],data[3]),
				"origin": Vector2(data[4],data[5]),
				"muzzle": Vector2(data[6],data[7]),
			})
		_index[key] = frames


static func has(id: String) -> bool:
	_ensure_index()
	return _index.has(ALIASES.get(id, id))


static func frame(id: String, face: int) -> Dictionary:
	_ensure_index()
	var key: String = ALIASES.get(id, id)
	return _index[key][posmod(face, 16)] if _index.has(key) else {}


static func icon(id: String) -> Texture2D:
	var key: String = ALIASES.get(id, id)
	if not has(key):
		return null
	if not _icons.has(key):
		var region := AtlasTexture.new()
		region.atlas = color()
		region.region = frame(key, 4).rect
		region.filter_clip = true
		_icons[key] = region
	return _icons[key]
