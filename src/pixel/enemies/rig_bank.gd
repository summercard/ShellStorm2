extends RefCounted
## Resolve only the requested skin. Descriptors are shared, animation and page
## references belong to the instance. Godot releases unused textures normally.
const Zombie = preload("res://src/pixel/enemies/zombie8.gd")
const Mechanism = preload("res://src/pixel/enemies/crt8.gd")
const Ensemble = preload("res://src/pixel/enemies/ensemble.gd")
const DIR := "res://assets/art/pixel/"
const INDEX := DIR+"ensemble/index.json"
const ORIGIN := DIR+"zombie8/"
static var _descriptions: Dictionary
static var _loaded := false

static func _read(path: String) -> Dictionary:
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			return parsed
	return {}

static func _valid(info: Dictionary, original: bool) -> bool:
	if info.get("height",0) <= 0 or info.get("cell",0) <= 0 or info.get("origin",[]).size()!=2:
		return false
	if info.get("faces",[]).size()!=8 or info.get("row",0)<0:
		return false
	var cell := int(info.cell)
	for i in 8:
		var row: Dictionary = info.faces[i]
		if row.get("label","")!=Zombie.LABELS[i] or row.get("parts",[]).is_empty():
			return false
		var mask := 0
		for part: Dictionary in row.parts:
			var bone := int(part.get("joint",-1))
			if bone<0 or bone>=6 or mask & (1<<bone):
				return false
			mask |= 1<<bone
			var box: Array = part.get("box",[])
			if box.size()!=4 or part.get("pivot",[]).size()!=2:
				return false
			if box[0]<0 or box[1]<0 or box[2]>cell or box[3]>cell or box[2]<=box[0] or box[3]<=box[1]:
				return false
		if original and mask!=63:
			return false
	return true

static func _ensure_index() -> void:
	if _loaded:
		return
	_loaded = true
	var original := _read(ORIGIN+"rig.json")
	if _valid(original,true):
		_descriptions["melee_chaser"] = original
	var rows := _read(INDEX)
	for id: String in rows:
		if id=="melee_chaser" or id.begins_with("sentinel_") or id in ["serpent_head","serpent_tail","serpent_scale"]:
			continue
		if not rows[id] is Dictionary:
			continue
		var info: Dictionary = rows[id]
		if _valid(info,false) and not str(info.get("page","")).is_empty():
			_descriptions[id] = info
		else:
			push_warning("Invalid pixel rig for "+id+", using its single sprite")

static func create(id: String, height: float) -> Zombie:
	_ensure_index()
	if not _descriptions.has(id):
		return null
	var info: Dictionary = _descriptions[id]
	var original := id=="melee_chaser"
	var base := DIR+"ensemble/"+str(info.get("page",""))
	var color_path := ORIGIN+"color.png" if original else base+".png"
	var normal_path := ORIGIN+"normal.png" if original else base+"_n.png"
	if not ResourceLoader.exists(color_path) or not ResourceLoader.exists(normal_path):
		return null
	var ink := load(color_path) as Texture2D
	var normal := load(normal_path) as Texture2D
	if not ink or not normal or ink.get_size()!=normal.get_size():
		return null
	if ink.get_width()!=8*int(info.cell) or ink.get_height()<6*(int(info.get("row",0))+1)*int(info.cell):
		return null
	if original:
		return Zombie.new(height,info,ink,normal)
	if id in Mechanism.IDS and info.get("mechanism","")==id:
		return Mechanism.new(height,info,ink,normal)
	return Ensemble.new(height,info,ink,normal)
