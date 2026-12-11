extends SceneTree
## 远征01 每房间三角面统计 + 新旧制作方法拆分。
##
## 「新方法」判据 = 该网格引用的 .glb 出现在本轮重建的安装清单（install_report.json 的 dst）里。
## 其余一律算「老方法」（原始几何：墙/地/顶/门窗、避难点件、未重建家具）。
## 这样不依赖 prefab 上可能有漏标/没更新的 metadata。
##
## Run: godot --headless --path . --script tools/_scan_exp01_room_tris.gd

const ROOM_ROOT := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/"
const INSTALL_REPORT := "res://../ShellStorm2-work/sessions/2026-12-12_exp01_furniture_rebuild/install_report.json"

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

var new_glbs := {}
var grand := {"tris": 0, "new": 0, "old": 0, "new_n": 0, "old_n": 0, "mesh_n": 0,
		"old_by_glb": {}, "old_glb_n": {}, "new_by_slug": {}, "new_slug_n": {},
		"old_by_slug": {}, "old_slug_n": {}, "preview": 0, "enemy": 0}


func _init() -> void:
	var text := FileAccess.get_file_as_string(INSTALL_REPORT)
	if text.is_empty():
		print("MISSING install report: " + INSTALL_REPORT)
		quit(1)
		return
	for row in JSON.parse_string(text):
		new_glbs["res://" + str(row["dst"])] = str(row["slug"])

	print("ROOM\tTOTAL\tNEW\tOLD\tOLD_PCT\tMESH\tNEW_MESH\tOLD_MESH\tPREVIEW\tENEMY\tENV_ONLY")
	for entry in ROOMS:
		var key: String = str(entry[0])
		var path: String = ROOM_ROOT + str(entry[1])
		var packed := load(path) as PackedScene
		if packed == null:
			print("%s\tMISSING" % key)
			continue
		var root := packed.instantiate()
		var acc := _blank()
		_walk(root, acc)
		var pct := 0.0 if acc.tris == 0 else 100.0 * float(acc.old) / float(acc.tris)
		print("%s\t%d\t%d\t%d\t%.1f\t%d\t%d\t%d\t%d\t%d\t%d" % [key, acc.tris, acc.new, acc.old, pct,
				acc.mesh_n, acc.new_n, acc.old_n, acc.preview, acc.enemy, acc.tris - acc.enemy])
		_dump_top(acc.old_by_glb, acc.old_glb_n, "   old_glb", 8)
		_dump_top(acc.old_by_slug, acc.old_slug_n, "   old_slug", 8)
		_dump_top(acc.new_by_slug, acc.new_slug_n, "   new_slug", 8)
		_merge(acc)
		root.free()

	var tpct := 0.0 if grand.tris == 0 else 100.0 * float(grand.old) / float(grand.tris)
	print("")
	print("TOTAL tri=%d new=%d old=%d old_pct=%.1f mesh=%d new_mesh=%d old_mesh=%d preview_hidden=%d" % [
			grand.tris, grand.new, grand.old, tpct, grand.mesh_n, grand.new_n, grand.old_n, grand.preview])
	print("")
	print("=== 全关老方法 TOP (按 glb) ===")
	_dump_top(grand.old_by_glb, grand.old_glb_n, "OLDBYGLB", 30)
	print("")
	print("=== 全关新方法 (按 slug) ===")
	_dump_top(grand.new_by_slug, grand.new_slug_n, "NEWBYSLUG", 60)
	quit(0)


func _blank() -> Dictionary:
	return {"tris": 0, "new": 0, "old": 0, "new_n": 0, "old_n": 0, "mesh_n": 0,
			"old_by_glb": {}, "old_glb_n": {}, "new_by_slug": {}, "new_slug_n": {},
			"old_by_slug": {}, "old_slug_n": {}, "preview": 0, "enemy": 0}


func _dump_top(src: Dictionary, cnt: Dictionary, tag: String, limit: int) -> void:
	var keys: Array = src.keys()
	keys.sort_custom(func(a, b): return src[a] > src[b])
	var n := 0
	for k in keys:
		if n >= limit:
			break
		print("%s\t%s\t%d\t%d" % [tag, k, src[k], cnt.get(k, 0)])
		n += 1


func _merge(acc: Dictionary) -> void:
	for k in ["tris", "new", "old", "new_n", "old_n", "mesh_n", "preview", "enemy"]:
		grand[k] = int(grand[k]) + int(acc[k])
	_add(grand.old_by_glb, acc.old_by_glb)
	_add(grand.old_glb_n, acc.old_glb_n)
	_add(grand.new_by_slug, acc.new_by_slug)
	_add(grand.new_slug_n, acc.new_slug_n)
	_add(grand.old_by_slug, acc.old_by_slug)
	_add(grand.old_slug_n, acc.old_slug_n)


func _add(dst: Dictionary, src: Dictionary) -> void:
	for k in src:
		dst[k] = int(dst.get(k, 0)) + int(src[k])


func _walk(node: Node, acc: Dictionary, preview := false) -> void:
	var is_preview := preview or bool(node.get_meta("editor_preview_only", false))
	if is_preview and node is MeshInstance3D:
		acc.preview = int(acc.preview) + _tris_of((node as MeshInstance3D).mesh)
	if node is MeshInstance3D and not is_preview:
		var mi := node as MeshInstance3D
		var tris := _tris_of(mi.mesh)
		if tris > 0:
			acc.tris = int(acc.tris) + tris
			acc.mesh_n = int(acc.mesh_n) + 1
			var glb := _glb_of(mi)
			var is_enemy := glb.contains("/enemies/")
			if new_glbs.has(glb):
				var slug: String = str(new_glbs[glb])
				acc.new = int(acc.new) + tris
				acc.new_n = int(acc.new_n) + 1
				acc.new_by_slug[slug] = int(acc.new_by_slug.get(slug, 0)) + tris
				acc.new_slug_n[slug] = int(acc.new_slug_n.get(slug, 0)) + 1
			else:
				acc.old = int(acc.old) + tris
				acc.old_n = int(acc.old_n) + 1
				if is_enemy:
					acc.enemy = int(acc.enemy) + tris
				var label := glb.get_file() if glb != "" else ("(inline)/" + _prefab_of(node))
				acc.old_by_glb[label] = int(acc.old_by_glb.get(label, 0)) + tris
				acc.old_glb_n[label] = int(acc.old_glb_n.get(label, 0)) + 1
				var slug2 := _slug_of(node)
				acc.old_by_slug[slug2] = int(acc.old_by_slug.get(slug2, 0)) + tris
				acc.old_slug_n[slug2] = int(acc.old_slug_n.get(slug2, 0)) + 1
	for child in node.get_children():
		_walk(child, acc, is_preview)


func _glb_of(mi: MeshInstance3D) -> String:
	if mi.mesh == null:
		return ""
	var p := mi.mesh.resource_path
	var cut := p.find("::")
	if cut >= 0:
		p = p.substr(0, cut)
	return p


func _prefab_of(node: Node) -> String:
	var n := node
	while n != null:
		if n.scene_file_path != "":
			return n.scene_file_path.get_file()
		n = n.get_parent()
	return "?"


func _slug_of(node: Node) -> String:
	var n := node
	while n != null:
		var v: Variant = n.get_meta("component_slug", "")
		if str(v) != "":
			return str(v)
		n = n.get_parent()
	return "(no_slug)"


func _tris_of(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var tris := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		if idx != null:
			tris += (idx as PackedInt32Array).size() / 3
		else:
			var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
			if verts != null:
				tris += (verts as PackedVector3Array).size() / 3
	return tris
