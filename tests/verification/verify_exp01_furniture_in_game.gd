extends SceneTree
## Prove the rebuilt furniture is actually IN the game, not just on disk.
##
## The file-level checks (GLB installed, .import present, prefab hash fresh) only show the
## files exist. This script loads the real room layouts and the real safe-room prefabs, then
## walks the instantiated tree and reads the meshes Godot actually built:
##
##   * every furniture instance found in a layout carries the atlas material
##   * the triangle count matches the rebuild report
##   * no layout still references a deleted asset (hanging_cable_*, service_cart_b)
##   * the safe-room components load through the path DungeonRoom3D.gd builds
##
## Run: godot --headless --path . --script tests/verification/verify_exp01_furniture_in_game.gd

const WORK := "res://../ShellStorm2-work/sessions/2026-12-12_exp01_furniture_rebuild/"
const LAYOUT_ROOT := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/"
const SAFE_ROOM_ROOT := "res://assets/art/environments/tower_zones/battle/runtime/entry_safe_room/"
const REMOVED := ["hanging_cable_a", "hanging_cable_b", "hanging_cable_c",
		"hanging_cable_d", "hanging_cable_e", "service_cart_b"]

var failures: Array[String] = []
var instances := 0
var tris_seen := 0
var slugs_seen := {}


func _init() -> void:
	var report_path := ProjectSettings.globalize_path("res://").path_join(
		"../ShellStorm2-work/sessions/2026-12-12_exp01_furniture_rebuild/round3_report.json")
	var text := FileAccess.get_file_as_string(report_path)
	if text.is_empty():
		_fail("cannot read round3 report: " + report_path)
		_report()
		return
	var expected := {}
	for row in JSON.parse_string(text):
		if row.get("path", "DROP") == "DROP":
			continue
		expected[row["slug"]] = row
	# shelving exists twice (db_room 276 tris, office_room 564 tris), so the table is keyed
	# by room_type + slug, not by slug alone
	expected["office_room/shelving"] = expected.get("shelving_office", {})

	_scan_layouts(expected)
	_scan_safe_room(expected)
	_check_removed()
	_report()


func _scan_layouts(expected: Dictionary) -> void:
	var dir := DirAccess.open(LAYOUT_ROOT)
	if dir == null:
		_fail("cannot open layout root: " + LAYOUT_ROOT)
		return
	for file in _layout_files(LAYOUT_ROOT):
		var packed := load(file) as PackedScene
		if packed == null:
			_fail("layout failed to load: " + file)
			continue
		var root := packed.instantiate()
		_walk(root, expected, file)
		root.free()


func _layout_files(base: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(base)
	if dir == null:
		return out
	for name in dir.get_directories():
		out.append_array(_layout_files(base + name + "/"))
	for name in dir.get_files():
		if name.ends_with(".tscn"):
			out.append(base + name)
	return out


func _scan_safe_room(expected: Dictionary) -> void:
	for slug in ["north_server_00", "north_server_01", "north_server_02", "north_server_03",
			"north_server_04", "north_server_05", "east_repair_bay"]:
		var path := "%s%s/%s_root_top3d.tscn" % [SAFE_ROOM_ROOT, slug, slug]
		var packed := load(path) as PackedScene
		if packed == null:
			_fail("safe-room prefab failed to load: " + path)
			continue
		var root := packed.instantiate()
		_walk(root, expected, path)
		root.free()


func _walk(node: Node, expected: Dictionary, where: String) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var key := _key_of(node)
		if key != "" and expected.has(key):
			instances += 1
			slugs_seen[key] = int(slugs_seen.get(key, 0)) + 1
			_check_mesh(mi, key, expected[key], where)
	for child in node.get_children():
		_walk(child, expected, where)


func _key_of(node: Node) -> String:
	var n := node
	var slug := ""
	var room := ""
	while n != null:
		if slug == "":
			var v: Variant = n.get_meta("component_slug", "")
			if str(v) != "":
				slug = str(v)
		if room == "":
			var r: Variant = n.get_meta("room_type", "")
			if str(r) != "":
				room = str(r).to_lower()
		n = n.get_parent()
	if slug == "":
		return ""
	if room != "" and expected_has_room(slug, room):
		return "%s/%s" % [room, slug]
	return slug


func expected_has_room(slug: String, room: String) -> bool:
	return slug == "shelving" and room == "office_room"


func _slug_of(node: Node) -> String:
	var n := node
	while n != null:
		var v: Variant = n.get_meta("component_slug", "")
		if str(v) != "":
			return str(v)
		n = n.get_parent()
	return ""


func _check_mesh(mi: MeshInstance3D, slug: String, row: Dictionary, where: String) -> void:
	if mi.mesh == null:
		_fail("%s: %s has no mesh (%s)" % [slug, where, mi.name])
		return
	var tris := 0
	var atlas := false
	for surface in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(surface)
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			if bm.albedo_texture != null and bm.normal_texture != null:
				var p := bm.albedo_texture.resource_path
				if p.contains("furniture_"):
					atlas = true
		var arrays := mi.mesh.surface_get_arrays(surface)
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		if idx != null:
			tris += (idx as PackedInt32Array).size() / 3
	tris_seen += tris
	if not atlas:
		_fail("%s: no furniture atlas bound (%s)" % [slug, where])
	if tris != int(row["tris"]):
		_fail("%s: %d triangles loaded, report says %d (%s)" % [slug, tris, int(row["tris"]), where])


func _check_removed() -> void:
	for file in _layout_files(LAYOUT_ROOT):
		var text := FileAccess.get_file_as_string(file)
		for slug in REMOVED:
			if text.contains("/%s/" % slug):
				_fail("layout still references removed asset %s: %s" % [slug, file])


func _fail(msg: String) -> void:
	failures.append(msg)


func _report() -> void:
	print("FURNITURE_IN_GAME instances=%d slugs=%d tris=%d failures=%d" % [
		instances, slugs_seen.size(), tris_seen, failures.size()])
	for f in failures:
		print("  FAIL " + f)
	if failures.is_empty():
		print("FURNITURE_IN_GAME_QA PASS")
		quit(0)
	else:
		quit(1)
