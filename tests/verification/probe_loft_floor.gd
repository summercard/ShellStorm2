extends Node
## 测二楼地板高度与电脑桌朝向，给「把椅子复制到二楼」定坐标。

const OUT := "C:/tmp/ss2_loft_floor.json"


func _ready() -> void:
	var report: Dictionary = {}
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := scene.instantiate() as TowerDescent3D
	add_child(tower)
	await _settle(18)

	var art := tower.get("_facility_art_layout") as Node3D
	report["art_path"] = str(art.get_path()) if art != null else ""
	var workstation := art.find_child("*双屏电脑完整工位*", true, false) as Node3D if art != null else null
	report["workstation"] = [workstation.global_position.x, workstation.global_position.y, workstation.global_position.z] if workstation != null else null
	var chair := art.find_child("*带扶手办公椅*", true, false) as Node3D if art != null else null
	report["chair_1f"] = [chair.global_position.x, chair.global_position.y, chair.global_position.z] if chair != null else null

	# 用射线测二楼地板：从电脑工位上方往下打
	var space := get_viewport().world_3d.direct_space_state
	if space != null and workstation != null:
		var origin := workstation.global_position + Vector3(0, 3.0, 1.5)
		var q := PhysicsRayQueryParameters3D.create(origin, origin + Vector3(0, -12, 0))
		var hit := space.intersect_ray(q)
		report["loft_floor_hit"] = str(hit.get("position")) if not hit.is_empty() else "NONE"

	# 工位各子件的位置（显示器在哪一侧 = 椅子该朝哪边）
	if workstation != null:
		var parts: Array = []
		for value in workstation.find_children("*", "Node3D", true, false):
			var n := value as Node3D
			if n == null or n == workstation:
				continue
			var child_mesh := 0
			for m in n.find_children("*", "MeshInstance3D", true, false):
				child_mesh += 1
			if child_mesh == 0:
				continue
			parts.append("%s local=(%.2f,%.2f,%.2f) meshes=%d" % [
				str(n.name), n.global_position.x - workstation.global_position.x,
				n.global_position.y - workstation.global_position.y,
				n.global_position.z - workstation.global_position.z, child_mesh])
		report["workstation_parts"] = parts.slice(0, 14)

	# 工位的世界 AABB 与朝向：判断显示器面朝哪侧（椅子该坐哪侧）
	if workstation != null:
		var box2 := AABB()
		var first2 := true
		for value in workstation.find_children("*", "MeshInstance3D", true, false):
			var m2 := value as MeshInstance3D
			if m2.mesh == null:
				continue
			var w2 := m2.global_transform * m2.get_aabb()
			box2 = w2 if first2 else box2.merge(w2)
			first2 = false
		report["workstation_world_aabb"] = {
			"min": [box2.position.x, box2.position.y, box2.position.z],
			"max": [box2.end.x, box2.end.y, box2.end.z],
		}
		report["workstation_basis"] = str(workstation.global_transform.basis)

	# 整台工位的 mesh 逐个位置（判断显示器在 +z 还是 -z 侧）
	if workstation != null:
		var mesh_info: Array = []
		for value in workstation.find_children("*", "MeshInstance3D", true, false):
			var m := value as MeshInstance3D
			if m.mesh == null:
				continue
			mesh_info.append("%s c=(%.2f,%.2f,%.2f) size=(%.2f,%.2f,%.2f)" % [
				str(m.name),
				m.global_position.x - workstation.global_position.x,
				m.global_position.y - workstation.global_position.y,
				m.global_position.z - workstation.global_position.z,
				m.get_aabb().size.x, m.get_aabb().size.y, m.get_aabb().size.z])
		report["workstation_meshes"] = mesh_info

	# 工位包内的子节点尺寸，判断桌面朝哪边
	if workstation != null:
		var box := AABB()
		var first := true
		for value in workstation.find_children("*", "MeshInstance3D", true, false):
			var m := value as MeshInstance3D
			if m.mesh == null:
				continue
			var w := m.global_transform * m.get_aabb()
			box = w if first else box.merge(w)
			first = false
		report["workstation_aabb"] = {
			"pos": [box.position.x, box.position.y, box.position.z],
			"size": [box.size.x, box.size.y, box.size.z],
		}

	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  ", true))
		f.close()
	print(JSON.stringify(report, "  ", true))
	tower.free()
	await get_tree().process_frame
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame
