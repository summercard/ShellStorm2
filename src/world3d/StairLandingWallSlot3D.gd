extends RefCounted
## Instance-only cut in the fused stair enclosure (.051). All other geometry stays shared.

const SLOT_CENTER := Vector3(14.85, 0.0, 0.0)
const SLOT_MIN := Vector3(14.686, -0.311, -2.517)
const SLOT_MAX := Vector3(15.014, 11.614, 2.517)
const WALL_MESH := &"EnclosureWall_VisualCollision"
const DRESSING_MESH := &"StairwellArt_VisualOnly"
# Inner skin and attachments stand in front of the structural slab and do not own collisions.
const DRESSING_BOUNDS := AABB(Vector3(14.45, -0.002, -2.51), Vector3(0.33, 11.232, 5.09))
const ELEVATOR_PATH := "res://assets/art/environments/base_facility_3d/runtime/env_base99_wall_elevator_5x12/env_base99_wall_elevator_5x12_root_top3d.tscn"

static func wall_mesh(root: Node3D) -> MeshInstance3D:
	return root.find_child(str(WALL_MESH), true, false) as MeshInstance3D


static func without_slot(root: Node3D, live: MeshInstance3D, dressing := false) -> ArrayMesh:
	if live == null or live.mesh == null:
		return null
	var source := live.mesh
	var local := root.global_transform.affine_inverse() * live.global_transform
	var output := {}
	prepare_slot(source, local, dressing, output)
	return output.get("cut") as ArrayMesh


## 同一套筛面规则。传入帧预算时只计算离线资源，调用方承诺入树前重验源网格和变换。
static func prepare_slot(
	source: Mesh, local: Transform3D, dressing: bool, output: Dictionary,
	tree: SceneTree = null, active: Callable = Callable(), budget_usec := 0
) -> void:
	var deadline := Time.get_ticks_usec() + budget_usec
	var result := ArrayMesh.new()
	var removed := 0
	for i in source.get_surface_count():
		if source.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			return
		var arrays := source.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty() or indices.size() % 3 != 0:
			return
		var points := local * vertices
		var kept := PackedInt32Array()
		for j in range(0, indices.size(), 3):
			if tree != null and j % 768 == 0 and Time.get_ticks_usec() >= deadline:
				await tree.process_frame
				if not active.is_valid() or not active.call():
					return
				deadline = Time.get_ticks_usec() + budget_usec
			var a := indices[j]
			var b := indices[j + 1]
			var c := indices[j + 2]
			var p := points[a]
			var q := points[b]
			var r := points[c]
			var hit := (DRESSING_BOUNDS.has_point(p) and DRESSING_BOUNDS.has_point(q) and DRESSING_BOUNDS.has_point(r)) if dressing else _slot_triangle(p, q, r)
			if hit:
				removed += 1
			else:
				kept.append(a)
				kept.append(b)
				kept.append(c)
		if not kept.is_empty():
			arrays[Mesh.ARRAY_INDEX] = kept
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			result.surface_set_material(result.get_surface_count() - 1, source.surface_get_material(i))
	if removed == 0 or result.get_surface_count() == 0:
		return
	result.set_meta("removed_landing_slot_triangles", removed)
	output["cut"] = result


static func trimmed_collision(root: Node3D, shape: CollisionShape3D) -> ConcavePolygonShape3D:
	if shape == null or not (shape.shape is ConcavePolygonShape3D):
		return null
	var old := shape.shape as ConcavePolygonShape3D
	var faces := old.get_faces()
	var local := root.global_transform.affine_inverse() * shape.global_transform
	var kept := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		if not _slot_triangle(local * faces[i], local * faces[i + 1], local * faces[i + 2]):
			kept.append(faces[i])
			kept.append(faces[i + 1])
			kept.append(faces[i + 2])
	if kept.is_empty() or kept.size() == faces.size():
		return null
	var result := ConcavePolygonShape3D.new()
	result.backface_collision = old.backface_collision
	result.set_faces(kept)
	return result


static func create_panel() -> Node3D:
	var packed := load(ELEVATOR_PATH) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as Node3D


static func _slot_triangle(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var bounds := AABB(SLOT_MIN, SLOT_MAX - SLOT_MIN)
	if not (bounds.has_point(a) and bounds.has_point(b) and bounds.has_point(c)):
		return false
	# Belt immediately below touches y=-0.30; the perpendicular return touches x=14.70.
	# Do not remove faces that have no area on the upper outer panel itself.
	return maxf(a.y, maxf(b.y, c.y)) > -0.295 and maxf(a.x, maxf(b.x, c.x)) >= 14.698
