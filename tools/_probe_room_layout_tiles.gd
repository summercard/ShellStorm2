extends SceneTree
## 一次性校验：清理地砖元数据快照后，房型静态布局仍可解析、地砖仍继承 prefab 元数据。
##
## 用法：godot --headless --path . --script tools/_probe_room_layout_tiles.gd

const ROOT := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/"


func _initialize() -> void:
	var files: Array[String] = []
	for sub in DirAccess.get_directories_at(ROOT):
		var p := "%s%s/room_static_layout.tscn" % [ROOT, sub]
		if ResourceLoader.exists(p):
			files.append(p)
	var base := ROOT + "expedition_01/"
	for f in DirAccess.get_files_at(base):
		if f.begins_with("f00_") and f.ends_with("_static_layout.tscn"):
			files.append(base + f)
	print("layout files = %d" % files.size())

	var failures := 0
	for p in files:
		var packed := load(p) as PackedScene
		if packed == null:
			print("  FAIL load %s" % p)
			failures += 1
			continue
		var node := packed.instantiate()
		var tiles := 0
		var with_asset_id := 0
		var with_footprint := 0
		var versions := {}
		for child in node.find_children("*", "Node3D", true, false):
			var n := child as Node3D
			var comp := str(n.get_meta("authored_component_id", ""))
			if not comp.contains("FLOOR-TILE"):
				continue
			tiles += 1
			if n.has_meta("asset_id"):
				with_asset_id += 1
			if n.has_meta("footprint_m"):
				with_footprint += 1
				var v := str(n.get_meta("footprint_m"))
				versions[v] = int(versions.get(v, 0)) + 1
		print("  %-58s tiles=%-3d asset_id=%-3d footprint=%s" % [
			p.get_file().substr(0, 30) + " | " + p.split("/")[-2],
			tiles, with_asset_id, str(versions)
		])
		if tiles > 0 and (with_asset_id != tiles or with_footprint != tiles):
			print("    FAIL 元数据未继承：asset_id=%d footprint=%d / tiles=%d" % [
				with_asset_id, with_footprint, tiles
			])
			failures += 1
		if tiles > 0 and versions.size() == 1 and versions.has("4.94"):
			print("    FAIL 仍是 4.94 底板")
			failures += 1
		node.free()

	print("PROBE_ROOM_LAYOUT_TILES %s failures=%d" % [
		"OK" if failures == 0 else "FAILED", failures
	])
	quit(0 if failures == 0 else 1)
