extends RefCounted
## Visual adapter for the Vault kit. No damage or simulation state lives here.
## The GLBs contain one flattened Body and optional Lamps, both in prefab space.
## Split at authored joints/supports, retaining the atlas, palette UV and tangents.

const ROLES := {
	"locker_bank": ["base", "upper", "upper", "upper"],
	"cargo_rack": ["frame", "cargo", "cargo", "cargo", "cargo", "cargo", "cargo", "cargo", "cargo", "cargo"],
	"data_core": ["base", "shard", "shard", "shard", "shard", "shard", "shard", "shard", "shard", "shard"],
	"robot_arm": ["base", "upper_arm", "forearm", "claw"],
}
const AXLES := [Vector3.ZERO, Vector3(0.755, 1.209, 0), Vector3(1.743, 3.457, 0), Vector3(-1.371, 4.154, 0)]
const LOCKER_CUT := 1.55
const SERVER_CUT := 1.784 # gap between trays 4 and 5
const DENT_RADIUS := 0.385


class PanelVertex:
	var point: Vector3
	var normal: Vector3
	var tangent: Plane
	var uv: Vector2
	var palette_uv: Vector2

	func along(other: PanelVertex, t: float) -> PanelVertex:
		var result := PanelVertex.new()
		result.point = point.lerp(other.point, t)
		result.normal = normal
		result.tangent = tangent
		result.uv = uv.lerp(other.uv, t)
		result.palette_uv = palette_uv.lerp(other.palette_uv, t)
		return result


class Part:
	var surfaces := {}
	var bounds: AABB

	func surface(material: Material) -> SurfaceTool:
		if not surfaces.has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			surfaces[material] = st
		return surfaces[material]

	func finish(recenter: bool) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		var batches := []
		for material in surfaces:
			var st: SurfaceTool = surfaces[material]
			st.index()
			var arrays := st.commit_to_arrays()
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if batches.is_empty():
				bounds = AABB(positions[0], Vector3.ZERO)
			for value in positions:
				bounds = bounds.expand(value)
			batches.append([arrays, material])
		for batch in batches:
			var arrays: Array = batch[0]
			if recenter:
				var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var center := bounds.get_center()
				for j in positions.size():
					positions[j] -= center
				arrays[Mesh.ARRAY_VERTEX] = positions
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, batch[1])
		return mesh


## Return immutable mesh references. Cache only pristine partitions, on the
## imported mesh that owns their lifetime. Never share localized hit geometry.
static func split(root: Node3D, kind: String, dents: Array = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var body := _source(root, "Body")
	if body == null or not ROLES.has(kind):
		return result
	var original := _original(body)
	var cache_key := "reactive_parts_" + kind
	if dents.is_empty() and original.has_meta(cache_key):
		return original.get_meta(cache_key)
	var pieces: Array[Part] = []
	for role in ROLES[kind]:
		pieces.append(Part.new())
	for name in ["Body", "Lamps"]:
		var source := _source(root, name)
		if source != null:
			_partition(source, kind, pieces, dents)
	for i in pieces.size():
		var piece := pieces[i]
		if piece.surfaces.is_empty():
			push_error("Missing %s visual partition %d. Check the imported Vault revision." % [kind, i])
			return []
		var mesh := piece.finish(true)
		var center := piece.bounds.get_center()
		result.append({
			"role": ROLES[kind][i], "mesh": mesh, "size": piece.bounds.size, "center": center,
			"pivot": AXLES[i] if kind == "robot_arm" and i > 0 else center,
		})
	if dents.is_empty():
		original.set_meta(cache_key, result)
	return result


static func _source(root: Node3D, label: String) -> MeshInstance3D:
	var imported := root.get_node_or_null("ImportedModel")
	return imported.find_child(label, true, false) as MeshInstance3D if imported != null else null


static func _original(source: MeshInstance3D) -> Mesh:
	return source.get_meta("undamaged_mesh", source.mesh) as Mesh


static func dent(root: Node3D, dents: Array) -> void:
	for label in ["Body", "Lamps"]:
		var source := _source(root, label)
		if source == null:
			continue
		if not source.has_meta("undamaged_mesh"):
			source.set_meta("undamaged_mesh", source.mesh)
		if dents.is_empty():
			source.mesh = _original(source)
			continue
		var pieces: Array[Part] = [Part.new()]
		_partition(source, "hit", pieces, dents)
		source.mesh = pieces[0].finish(false)


# Weld only for classifying disconnected components. A metal cuff can have
# several UV seams and hard normals, all of which must move with its link.
static func _islands(points: PackedVector3Array, indices: PackedInt32Array) -> Dictionary:
	var labels := {}
	var groups := []
	for i in range(0, indices.size(), 3):
		var link := -1
		for j in 3:
			var point := points[indices[i + j]]
			var existing: int = labels.get(point, -1)
			if existing != -1:
				if link == -1:
					link = existing
				elif existing != link:
					for member in groups[existing]:
						labels[member] = link
					groups[link].append_array(groups[existing])
					groups[existing].clear()
		if link == -1:
			link = groups.size()
			groups.append([])
		for j in 3:
			var point := points[indices[i + j]]
			if not labels.has(point):
				groups[link].append(point)
				labels[point] = link
	for group in groups:
		if group.is_empty():
			continue
		var box := AABB(group[0], Vector3.ZERO)
		for point in group:
			box = box.expand(point)
		for point in group:
			labels[point] = box
	return labels


static func _part_index(kind: String, box: AABB) -> int:
	var p := box.get_center()
	match kind:
		"robot_arm":
			if p.y < 1.30:
				return 0
			if p.x < -1.0:
				return 3 # gripper with wrist and its two hoses
			if p.y < 3.30 or p.x > 1.45:
				return 1
			return 2
		"cargo_rack":
			if absf(p.x) > 1.42 or box.size.x > 1.4 or box.size.y > 0.8:
				return 0
			if p.y > 2.45:
				return 8 if p.x < 0 else 9
			if p.y > 1.4:
				return 6 + roundi(p.x / 0.925)
			if p.x < 0:
				return 1 if p.x < -0.5 else 2
			return 3 if p.x < 0.66 else 4
		"data_core":
			if p.y < 0.45:
				return 0
			if p.z > 0.75:
				return 9 # angled operator console
			var side := 0 if p.x < 0 else 1
			if absf(p.x) > 1.6:
				return 7 + side
			if p.y > 3.5:
				return 5 + side # top covers
			return 1 + side # each enclosure is cut through the gap between trays
		"locker_bank":
			return 2 + clampi(roundi(p.x / 1.093), -1, 1)
	return 0


static func _partition(source: MeshInstance3D, kind: String, pieces: Array[Part], dents: Array) -> void:
	var mesh := _original(source)
	for surface in mesh.get_surface_count():
		var material := source.material_override if source.material_override != null else mesh.surface_get_material(surface)
		# Cached partitions may be built during loading or a cold restore,
		# before this particular instance has reached the smoke phase.
		if source.name == "Lamps" and kind in ["data_core", "robot_arm"]:
			material = _metal(Color("24242b"))
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var corners: Array[PanelVertex] = []
		for i in points.size():
			var v := PanelVertex.new()
			v.point = points[i]
			v.normal = arrays[Mesh.ARRAY_NORMAL][i]
			v.uv = arrays[Mesh.ARRAY_TEX_UV][i]
			v.palette_uv = arrays[Mesh.ARRAY_TEX_UV2][i]
			v.tangent = Plane(tangents[4*i], tangents[4*i+1], tangents[4*i+2], tangents[4*i+3])
			corners.append(v)
		var islands := _islands(points, indices) if kind != "hit" else {}
		for i in range(0, indices.size(), 3):
			var a := corners[indices[i]]
			var b := corners[indices[i+1]]
			var c := corners[indices[i+2]]
			var part := _part_index(kind, islands[a.point]) if kind != "hit" else 0
			if kind == "locker_bank":
				_cut(pieces[0], pieces[part], material, a, b, c, LOCKER_CUT, dents)
			elif kind == "data_core" and part in [1, 2]:
				_cut(pieces[part], pieces[part+2], material, a, b, c, SERVER_CUT, dents)
			else:
				_triangle(pieces[part].surface(material), a, b, c, dents)
			# Use this cabinet's own bevelled top face to close both separation
			# planes. Preserve its atlas orientation, reverse winding underneath.
			if kind in ["locker_bank", "data_core"]:
				var ceiling := 3.068 if kind == "locker_bank" else 3.96
				if absf(a.point.y-ceiling) < 0.001 and absf(b.point.y-ceiling) < 0.001 and absf(c.point.y-ceiling) < 0.001:
					var height := LOCKER_CUT if kind == "locker_bank" else SERVER_CUT
					var low: Part = pieces[0] if kind == "locker_bank" else pieces[part-4]
					var high: Part = pieces[part] if kind == "locker_bank" else pieces[part-2]
					_cap(low, high, material, a, b, c, height, dents)


static func _cap(low: Part, high: Part, mat: Material, a: PanelVertex, b: PanelVertex, c: PanelVertex, height: float, dents: Array) -> void:
	var tri: Array[PanelVertex] = []
	for vertex: PanelVertex in [a, b, c]:
		var cap := vertex.along(vertex, 0.0)
		cap.point.y = height
		tri.append(cap)
	_triangle(low.surface(mat), tri[0], tri[1], tri[2], dents)
	for vertex in tri:
		vertex.normal = Vector3.DOWN
		vertex.tangent.d *= -1
	_triangle(high.surface(mat), tri[0], tri[2], tri[1], dents)


static func _cut(low: Part, high: Part, mat: Material, a: PanelVertex, b: PanelVertex, c: PanelVertex, y: float, dents: Array) -> void:
	if maxf(a.point.y, maxf(b.point.y, c.point.y)) <= y:
		_triangle(low.surface(mat), a, b, c, dents)
	elif minf(a.point.y, minf(b.point.y, c.point.y)) >= y:
		_triangle(high.surface(mat), a, b, c, dents)
	else:
		var sides := [[], []]
		var last := c
		for v: PanelVertex in [a, b, c]:
			if (v.point.y - y) * (last.point.y - y) < 0:
				var cross_point := last.along(v, inverse_lerp(last.point.y, v.point.y, y))
				sides[0].append(cross_point)
				sides[1].append(cross_point)
			if v.point.y <= y:
				sides[0].append(v)
			if v.point.y >= y:
				sides[1].append(v)
			last = v
		for i in 2:
			var polygon: Array = sides[i]
			var st := low.surface(mat) if i == 0 else high.surface(mat)
			for j in range(2, polygon.size()):
				_triangle(st, polygon[0], polygon[j-1], polygon[j], dents)


# Only refine triangles intersecting the strike. Split the longest edge so
# adjacent faces acquire identical boundary samples despite hard normal seams.
static func _triangle(st: SurfaceTool, a: PanelVertex, b: PanelVertex, c: PanelVertex, dents: Array) -> void:
	var local := []
	if not dents.is_empty():
		var bounds := AABB(a.point, Vector3.ZERO).expand(b.point).expand(c.point).grow(DENT_RADIUS)
		for hit in dents:
			if bounds.has_point(hit.point):
				local.append(hit)
	if not local.is_empty():
		var ab := a.point.distance_squared_to(b.point)
		var bc := b.point.distance_squared_to(c.point)
		var ca := c.point.distance_squared_to(a.point)
		var length_sq := maxf(ab, maxf(bc, ca))
		if length_sq > 0.016:
			if bc == length_sq:
				_bisect(st, b, c, a, local)
			elif ca == length_sq:
				_bisect(st, c, a, b, local)
			else:
				_bisect(st, a, b, c, local)
			return
	for v: PanelVertex in [a, b, c]:
		var displacement := Vector3.ZERO
		var normal := v.normal
		for hit in local:
			var offset: Vector3 = v.point - hit.point
			var t := maxf(0, 1.0 - offset.length_squared() / (DENT_RADIUS * DENT_RADIUS))
			if t <= 0:
				continue
			var inward: Vector3 = hit.direction.normalized()
			displacement += inward * (0.145 * t * t)
			normal += offset.slide(v.normal) * (inward.dot(v.normal) * 3.9 * t)
		st.set_normal(normal.normalized())
		st.set_tangent(v.tangent)
		st.set_uv(v.uv)
		st.set_uv2(v.palette_uv)
		st.add_vertex(v.point + displacement.limit_length(0.275))


static func _bisect(st: SurfaceTool, a: PanelVertex, b: PanelVertex, c: PanelVertex, dents: Array) -> void:
	var mid := a.along(b, 0.5)
	_triangle(st, a, mid, c, dents)
	_triangle(st, mid, b, c, dents)


# The matrix uses the original twin chassis. Add a slotted face, two banks of
# drive LEDs, and top indicators that can be read from the overhead camera.
static func matrix(root: Node3D) -> void:
	var imported := root.get_node_or_null("ImportedModel")
	if imported == null or imported.has_node("MatrixPanel"):
		return
	var panel := MeshInstance3D.new()
	panel.name = "MatrixPanel"
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := ArrayMesh.new()
	var plate := SurfaceTool.new()
	var lights := SurfaceTool.new()
	var signals := SurfaceTool.new()
	for st: SurfaceTool in [plate, lights, signals]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1, 1]:
		var x: float = 0.816 * side
		for i in 9:
			var y := 0.608 + 0.336 * i
			_tile(plate, Vector3(x, y, 0.666), 1.07, 0.216)
			_tile(lights, Vector3(x - 0.408, y, 0.67), 0.156, 0.057)
			for j in 6:
				var lit: int = (i * 7 + j * 5 + side + 2) % 9
				if lit >= 6:
					continue
				_tile(signals if lit == 1 else lights, Vector3(x - 0.19 + j * 0.127, y, 0.67), 0.079, 0.073)
		_tile(plate, Vector3(x, 3.966, -0.32), 1.07, 1.21, true)
		for i in 6:
			var z := -0.786 + i * 0.184
			_tile(lights, Vector3(x - 0.11, 3.971, z), 0.633, 0.061, true)
			_tile(signals, Vector3(x + 0.377, 3.971, z), 0.114, 0.061, true)
	plate.set_material(_metal(Color("162638")))
	lights.set_material(_metal(Color("12d8ef"), 1.8))
	signals.set_material(_metal(Color("74ffbc"), 1.65))
	for st: SurfaceTool in [plate, lights, signals]:
		st.commit(mesh)
	panel.mesh = mesh
	imported.add_child(panel)


static func _tile(st: SurfaceTool, center: Vector3, w: float, h: float, top := false) -> void:
	var right := Vector3.RIGHT * (w * 0.5)
	var up := (Vector3.FORWARD if top else Vector3.UP) * (h * 0.5)
	st.set_normal(Vector3.UP if top else Vector3.BACK)
	for offset: Vector3 in [-right-up, -right+up, right+up, -right-up, right+up, right-up]:
		st.add_vertex(center + offset)


static func _metal(color: Color, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.38
	mat.roughness = 0.58
	if glow > 0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	return mat


static func scorch(root: Node3D) -> void:
	var lamps := _source(root, "Lamps")
	if lamps != null:
		lamps.material_override = _metal(Color("24242b"))
	var panel := _source(root, "MatrixPanel")
	if panel != null:
		panel.set_surface_override_material(1, _metal(Color("28313c")))
		panel.set_surface_override_material(2, _metal(Color("f35a23"), 0.7))
