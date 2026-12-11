extends SceneTree
## 定位某族资产在远征01 各房间的摆放：房间本地坐标 + 方位 + 朝向。
##
## Run: godot --headless --path . --script tools/_locate_exp01_asset.gd -- server_rack

const ROOT := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/"
const FLOOR := "res://data/level_plans/expedition_01/floors/floor_00.json"

const ROOMS := [
	["entry", "f00_start_static_layout.tscn"],
	["room_01", "f00_room_01_static_layout.tscn"],
	["room_02", "f00_room_02_static_layout.tscn"],
	["room_03", "f00_room_03_static_layout.tscn"],
	["room_04", "f00_room_04_static_layout.tscn"],
	["room_05", "f00_room_05_static_layout.tscn"],
	["room_06", "f00_room_06_static_layout.tscn"],
	["room_07", "f00_room_07_static_layout.tscn"],
	["room_08", "f00_room_08_static_layout.tscn"],
	["room_09", "f00_room_09_static_layout.tscn"],
	["room_10", "f00_room_10_static_layout.tscn"],
	["boss", "f00_boss_static_layout.tscn"],
	["extraction", "f00_extraction_static_layout.tscn"],
]


func _init() -> void:
	var needles: Array[String] = []
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("-"):
			for part in a.split(","):
				if part.strip_edges() != "":
					needles.append(part.strip_edges())
	if needles.is_empty():
		print("usage: -- slug1,slug2")
		quit(1)
		return

	var sizes := {}
	var kind := {}
	var text := FileAccess.get_file_as_string(FLOOR)
	if not text.is_empty():
		var d: Dictionary = JSON.parse_string(text)
		for r in d["rooms"]:
			sizes[str(r["key"])] = Vector2(float(r["size_m"][0]), float(r["size_m"][1]))
			kind[str(r["key"])] = "%s/%s" % [str(r["template_id"]), str(r.get("content_type", "-"))]

	var total := 0
	print("ROOM\ttemplate\tslug\tinstance\tlocal_x\tlocal_z\trot_y\tface\tpos_in_room")
	for entry in ROOMS:
		var key: String = str(entry[0])
		var path: String = ROOT + str(entry[1])
		var packed := load(path) as PackedScene
		if packed == null:
			continue
		var root := packed.instantiate()
		var hits: Array = []
		_collect(root, needles, hits)
		if not hits.is_empty():
			var size: Vector2 = sizes.get(key, Vector2.ZERO)
			for h in hits:
				var rel: Vector3 = h[0]
				var deg: float = h[1]
				var nm: String = h[2]
				total += 1
				print("%s\t%s\t%s\t%s\t%.2f\t%.2f\t%.1f\t%s\t%s" % [key, kind.get(key, "?"),
						h[3], nm, rel.x, rel.z, deg, _face_of(deg), _where(rel, size)])
		root.free()
	print("")
	print("LOCATE_ASSET slugs=%s instances=%d" % [",".join(needles), total])
	quit(0)


func _collect(node: Node, needles: Array[String], out: Array) -> void:
	if node is Node3D and _match(_slug_of(node), needles) and _is_root_of_component(node):
		var n3 := node as Node3D
		var deg := rad_to_deg(n3.rotation.y)
		deg = fposmod(deg, 360.0)
		out.append([n3.position, deg, String(node.name), _slug_of(node)])
	for c in node.get_children():
		_collect(c, needles, out)


func _match(slug: String, needles: Array[String]) -> bool:
	if slug == "":
		return false
	for nd in needles:
		if slug == nd:
			return true
	return false


func _is_root_of_component(node: Node) -> bool:
	var slug := str(node.get_meta("component_slug", ""))
	if slug == "":
		return false
	var p := node.get_parent()
	if p != null and _slug_of(p) == slug:
		return false
	return true


func _slug_of(node: Node) -> String:
	var n := node
	while n != null:
		var v: Variant = n.get_meta("component_slug", "")
		if str(v) != "":
			return str(v)
		n = n.get_parent()
	return ""


func _face_of(deg: float) -> String:
	if deg < 22.5 or deg >= 337.5:
		return "+Z"
	if deg < 67.5:
		return "+Z+X"
	if deg < 112.5:
		return "+X"
	if deg < 157.5:
		return "-Z+X"
	if deg < 202.5:
		return "-Z"
	if deg < 247.5:
		return "-Z-X"
	if deg < 292.5:
		return "-X"
	return "+Z-X"


func _where(rel: Vector3, size: Vector2) -> String:
	if size == Vector2.ZERO:
		return "(%.1f, %.1f)" % [rel.x, rel.z]
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var ex := clampf(rel.x / hx, -1.0, 1.0)
	var ez := clampf(rel.z / hz, -1.0, 1.0)
	var sx := "东" if ex > 0.33 else ("西" if ex < -0.33 else "中")
	var sz := "南" if ez > 0.33 else ("北" if ez < -0.33 else "中")
	var wall := ""
	if absf(ex) >= absf(ez):
		wall = "东墙" if ex > 0 else "西墙"
	else:
		wall = "南墙" if ez > 0 else "北墙"
	var dist := minf(hx - absf(rel.x), hz - absf(rel.z))
	return "%s%s 距边%.1fm" % [sx, sz, dist]
