class_name OfficeNorthRoute3D
extends Node3D
## Authored 98–97F annex. Geometry and sockets belong to the PackedScene;
## this adapter binds traffic doors and proximity-scoped dressing.

signal stream_connections_changed

const DOOR_LEAF := preload("res://assets/art/props/dungeon_3d/prp_tower_door_leaf_5m.tscn")
const ANNEX_VISUALS := preload("res://src/world3d/F97CableAnnexVisuals3D.gd")
const FLOOR_INDEX := 3
const LANDING_DOOR := &"landing"
const TERMINUS_DOOR := &"terminus"
## 仅同层手作通路的流送关系，门扇与权限仍由原交通门持有。
const STREAM_DOOR_CONNECTIONS := [
	{"door": &"west_office", "room": Floor97Encounter3D.WEST_ID},
	{"door": &"east_office", "room": Floor97Encounter3D.EAST_ID},
]

var _doors: Dictionary = {}
var _arc_group: Node3D
var _arc_group_authored_visible := false
var _active := false

# 两跑的层间出口与入口同在井道前端，同向下移后可用端平台横跨两跑。
const DEEP_SHAFT_LEVEL_COUNT := 30 # 含原 98F→97F 段。
const DEEP_SHAFT_FLOOR_DROP_M := TowerGeometry3D.FLOOR_HEIGHT_M
const DEEP_SHAFT_MODEL := "ImportedStairwellRooftop12M"
const DEEP_SHAFT_OPENS_PLATE := "OfficeNorthLowerFloorBody"
const DEEP_SHAFT_ART_MESH := "StairwellArt_VisualOnly"
# 原上平台长横栏有三跨。副本的右两跨跨在上一段下跑的入口上；
# 在现有分段接点 x=-6.113 截掉这两跨，保留中间临空边及该处立柱。
const COPY_RAIL_CUTS := [
	AABB(Vector3(-6.114, 0.514, 3.224), Vector3(5.895, 0.642, 0.152)),
	AABB(Vector3(-3.233, -0.021, 3.234), Vector3(0.132, 1.102, 0.132)),
	AABB(Vector3(-0.286, -0.021, 3.234), Vector3(0.132, 1.102, 0.132)),
]
const COPY_CENTER_GUARD := Vector2(-9.501, -6.046)
const BROKEN_SHAFT_SECTION := 1 # 97F → 96F only.
const BROKEN_RUN_X := Vector2(-14.501, -8.501)
const BROKEN_RUN_START := 3.1203
const BROKEN_RUN_SLOPE := 0.4 # 6 m drop over 15 m run.
const BROKEN_EDGE_Z := Vector2(8.0, 14.0)
const BROKEN_EDGE_SHEAR := Vector2(0.22, -0.19)
# 支路局部 Y：共享 GLB 中的整幅结构底板，以及叠在上面的地砖、标线和铆钉。
const DEEP_SHAFT_BOTTOM_BANDS := {
	"FloorAndFlight_Walkable": Vector2(-12.201, -11.899),
	"StairwellArt_VisualOnly": Vector2(-11.902, -11.850),
}
const DEEP_SHAFT_PARTS := [
	DEEP_SHAFT_MODEL,
	"StairUnifiedSupport",
	"LowerFlightCameraSlab",
	"UpperFlightCameraSlab",
	"UpperLandingCameraSlab",
	"TurnLandingCameraSlab",
	# The original entrance guards close the lower lane at the upper storey. Copies
	# receive the preceding lower flight here, so only retain the outer wing.
	"StairGuard_UpperLanding_01Body",
	"StairGuard_02Body",
	"ApproachGuard_35",
	"StairGuard_06Body",
	"ApproachGuard_37",
]
var _deep_shaft_ready := false
# 仅缓存当前楼梯模板的离线网格，场景树、碰撞和交互在开门事务中一次提交。
const SHAFT_PREPARE_BUDGET_USEC := 2300
var _shaft_mesh_cache: Dictionary = {}
var _shaft_preparing := false
const LANDING_SLOT := preload("res://src/world3d/StairLandingWallSlot3D.gd")
var _prepared_dressing: Dictionary = {}
var _prepared_flight: Dictionary = {}
var _shaft_copies: Dictionary = {}



func set_route_active(value: bool) -> void:
	_active = value
	visible = value
	process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED
	for key in _doors:
		var door := _doors[key] as RoomDoor3D
		if is_instance_valid(door):
			if not value:
				door.set_open(false, true)
			door.process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED
			var transit := door.get_node_or_null("SimpleTransitDoor3D")
			if transit != null:
				transit.process_mode = door.process_mode


## Stage all pieces before opening the live route; on an asset mismatch retain the original floor.
func build_deep_shaft() -> void:
	if _deep_shaft_ready:
		return
	var template := get_node_or_null(DEEP_SHAFT_MODEL) as Node3D
	var plate := get_node_or_null(DEEP_SHAFT_OPENS_PLATE) as StaticBody3D
	if template == null or plate == null:
		push_error("[OfficeNorthRoute3D] Missing shaft model or terminal support")
		return
	var sources: Array[Node3D] = []
	for part_name: String in DEEP_SHAFT_PARTS:
		var source := get_node_or_null(part_name) as Node3D
		if source == null:
			push_error("[OfficeNorthRoute3D] Missing shaft piece: " + part_name)
			return
		sources.append(source)
	var open_meshes := _prepare_shaft_meshes(template, true, false, false)
	var copy_meshes := _prepare_shaft_meshes(template, true, true, false)
	var terminal_meshes := _prepare_shaft_meshes(template, false, true, false)
	var broken_meshes := _prepare_shaft_meshes(template, true, true, true)
	var guard := get_node_or_null("StairGuard_UpperLanding_00Body") as StaticBody3D
	var guard_box := _first_box(guard)
	if open_meshes.size() != DEEP_SHAFT_BOTTOM_BANDS.size() \
			or copy_meshes.size() != open_meshes.size() or terminal_meshes.size() != 1 \
			or broken_meshes.size() != copy_meshes.size() or guard_box == null:
		push_error("[OfficeNorthRoute3D] Shaft visual, floor or rail contract mismatch")
		return
	var host := Node3D.new()
	host.name = "DeepShaft"
	for level in range(1, DEEP_SHAFT_LEVEL_COUNT):
		var offset := Vector3.DOWN * DEEP_SHAFT_FLOOR_DROP_M * level
		var broken := level == BROKEN_SHAFT_SECTION
		for source: Node3D in sources:
			if broken and source.name in [&"UpperFlightCameraSlab", &"StairGuard_02Body", &"ApproachGuard_35"]:
				if not _add_split_shaft_proxy(host, source as StaticBody3D, offset, level):
					host.free()
					push_error("[OfficeNorthRoute3D] Cannot split shaft proxy: " + str(source.name))
					return
				continue
			var staged: Array = _shaft_copies.get(source, [])
			var piece := staged.pop_back() as Node3D if not staged.is_empty() else source.duplicate() as Node3D
			if piece == null or (broken and not _configure_broken_shaft_piece(piece)):
				if piece != null:
					piece.free()
				host.free()
				push_error("[OfficeNorthRoute3D] Cannot prepare shaft piece: " + str(source.name))
				return
			piece.name = "%s_L%02d" % [source.name, level]
			piece.position += offset
			host.add_child(piece)
			if source == template:
				var meshes := terminal_meshes if level == DEEP_SHAFT_LEVEL_COUNT - 1 else copy_meshes
				_apply_open_shaft_meshes(piece, broken_meshes if broken else meshes)
		var center := guard.position + offset
		center.x = (COPY_CENTER_GUARD.x + COPY_CENTER_GUARD.y) * 0.5
		_add_shaft_box(host, "LandingCenterRail_L%02d" % level, center,
			Vector3(COPY_CENTER_GUARD.y - COPY_CENTER_GUARD.x, guard_box.size.y, guard_box.size.z))
		if broken:
			_add_broken_shaft_stops(host, offset)
	var shaft_end := plate.duplicate() as StaticBody3D
	if shaft_end == null:
		host.free()
		push_error("[OfficeNorthRoute3D] Cannot duplicate shaft bottom support")
		return
	shaft_end.name = "TerminalFloorBody"
	shaft_end.position.y += _last_shaft_origin_y()
	host.add_child(shaft_end)
	_apply_open_shaft_meshes(template, open_meshes)
	add_child(host)
	plate.collision_layer = 0
	plate.set_meta("deep_shaft_open", true)
	_deep_shaft_ready = true
	_shaft_mesh_cache.clear()
	_prepared_flight = {}
	_clear_shaft_copies()


func _exit_tree() -> void:
	_clear_shaft_copies()


func _clear_shaft_copies() -> void:
	for copies: Array in _shaft_copies.values():
		for piece: Node3D in copies:
			piece.free()
	_shaft_copies.clear()


func _last_shaft_origin_y() -> float:
	return -DEEP_SHAFT_FLOOR_DROP_M * (DEEP_SHAFT_LEVEL_COUNT - 1)


## 复用正式筛面规则。分帧准备网格与未挂树的模板副本。
func warm_deep_shaft_meshes() -> void:
	if _deep_shaft_ready or _shaft_preparing or not is_inside_tree():
		return
	var template := get_node_or_null(DEEP_SHAFT_MODEL) as Node3D
	if template == null:
		return
	_shaft_preparing = true
	for flags in [[true, false, false], [true, true, false], [false, true, false], [true, true, true]]:
		var jobs := _shaft_mesh_jobs(template, flags[0], flags[1], flags[2])
		for key: Array in jobs.values():
			if _shaft_mesh_cache.has(key):
				continue
			await get_tree().process_frame
			if _deep_shaft_ready or not is_inside_tree() or not is_instance_valid(template):
				_shaft_preparing = false
				return
			await _filter_shaft_mesh(key, true)
			if _deep_shaft_ready or not is_inside_tree() or not is_instance_valid(template):
				_shaft_preparing = false
				return
	await get_tree().process_frame
	if _can_warm_shaft() and is_instance_valid(template):
		await _warm_upper_dressing(template)
	if _can_warm_shaft():
		await get_tree().process_frame
		if _can_warm_shaft():
			var collider := get_node_or_null("StairUnifiedSupport/ContinuousFloorFlightsLanding") as CollisionShape3D
			if collider != null and collider.shape is ConcavePolygonShape3D:
				await _prepare_broken_flight(collider.shape as ConcavePolygonShape3D, true)
	if _can_warm_shaft():
		await _warm_shaft_copies()
	_shaft_preparing = false


## 只提前复制固定模板。变换、断梯替换、加入场景和碰撞生效均保持原提交位置。
func _warm_shaft_copies() -> void:
	await get_tree().process_frame
	if not _can_warm_shaft():
		return
	var deadline := Time.get_ticks_usec() + SHAFT_PREPARE_BUDGET_USEC
	for part_name: String in DEEP_SHAFT_PARTS:
		var source := get_node_or_null(part_name) as Node3D
		if source == null:
			continue
		var copies: Array = []
		_shaft_copies[source] = copies
		for level in range(1, DEEP_SHAFT_LEVEL_COUNT):
			if level == BROKEN_SHAFT_SECTION and source.name in [&"UpperFlightCameraSlab", &"StairGuard_02Body", &"ApproachGuard_35"]:
				continue
			if Time.get_ticks_usec() >= deadline:
				await get_tree().process_frame
				if not _can_warm_shaft() or not is_instance_valid(source) or not _shaft_copies.has(source):
					return
				deadline = Time.get_ticks_usec() + SHAFT_PREPARE_BUDGET_USEC
			var piece := source.duplicate() as Node3D
			if piece != null:
				copies.append(piece)


func is_shaft_preparing() -> bool:
	return _shaft_preparing


func _can_warm_shaft() -> bool:
	return not _deep_shaft_ready and is_inside_tree() and not is_queued_for_deletion()


func _warm_upper_dressing(template: Node3D) -> void:
	var dressing := template.find_child(str(LANDING_SLOT.DRESSING_MESH), true, false) as MeshInstance3D
	if dressing == null:
		return
	# 电梯开孔在开底板之后执行，必须用开底板后的同一份网格。
	var jobs := _shaft_mesh_jobs(template, true, false, false)
	var key: Array = jobs.get(template.get_path_to(dressing), [])
	var source := _shaft_mesh_cache.get(key) as ArrayMesh
	if source == null:
		return
	var local := template.global_transform.affine_inverse() * dressing.global_transform
	var prepared := {"source": source, "local": local}
	await LANDING_SLOT.prepare_slot(source, local, true, prepared, get_tree(), _can_warm_shaft, SHAFT_PREPARE_BUDGET_USEC)
	if _can_warm_shaft() and prepared.has("cut"):
		_prepared_dressing = prepared


func take_upper_dressing(template: Node3D, dressing: MeshInstance3D) -> ArrayMesh:
	var prepared := _prepared_dressing
	_prepared_dressing = {}
	if dressing != null and prepared.get("source") == dressing.mesh and prepared.has("cut"):
		var local := template.global_transform.affine_inverse() * dressing.global_transform
		if prepared.get("local") == local:
			return prepared["cut"] as ArrayMesh
	return LANDING_SLOT.without_slot(template, dressing, true)


func _shaft_mesh_jobs(template: Node3D, open_floor: bool, open_rail: bool, broken: bool) -> Dictionary:
	var jobs := {}
	for visual: MeshInstance3D in template.find_children("*", "MeshInstance3D", true, false):
		var band: Vector2 = DEEP_SHAFT_BOTTOM_BANDS.get(str(visual.name), Vector2.ZERO)
		var is_art := visual.name == DEEP_SHAFT_ART_MESH
		if band == Vector2.ZERO or (not open_floor and not is_art):
			continue
		var local := global_transform.affine_inverse() * visual.global_transform
		jobs[template.get_path_to(visual)] = [
			visual.mesh, local, band if open_floor else Vector2.ZERO, open_rail and is_art, broken
		]
	return jobs


func _prepare_shaft_meshes(template: Node3D, open_floor: bool, open_rail: bool, broken: bool) -> Dictionary:
	var variants := {}
	var jobs := _shaft_mesh_jobs(template, open_floor, open_rail, broken)
	for path in jobs:
		var key: Array = jobs[path]
		if not _shaft_mesh_cache.has(key):
			# 抢先到门时照常同步计算，调用方无须等预热协程。
			_filter_shaft_mesh(key)
		if _shaft_mesh_cache.has(key):
			variants[path] = _shaft_mesh_cache[key]
	return variants


func _apply_open_shaft_meshes(model: Node3D, variants: Dictionary) -> void:
	for path: NodePath in variants:
		(model.get_node(path) as MeshInstance3D).mesh = variants[path]


func _filter_shaft_mesh(key: Array, warmup := false) -> void:
	var source := key[0] as Mesh
	var local: Transform3D = key[1]
	var band: Vector2 = key[2]
	var open_rail: bool = key[3]
	var broken: bool = key[4]
	var deadline := Time.get_ticks_usec() + SHAFT_PREPARE_BUDGET_USEC
	if source == null:
		return
	var mesh := ArrayMesh.new()
	var removed_floor := 0
	var removed_rail := 0
	var cut_flight := 0
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty() or indices.size() % 3 != 0:
			return
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var points := local * vertices
		var kept := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			if warmup and i % 384 == 0 and Time.get_ticks_usec() >= deadline:
				await get_tree().process_frame
				if _deep_shaft_ready or not is_inside_tree():
					return
				deadline = Time.get_ticks_usec() + SHAFT_PREPARE_BUDGET_USEC
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			var p := points[a]
			var q := points[b]
			var r := points[c]
			if band != Vector2.ZERO and minf(p.y, minf(q.y, r.y)) >= band.x \
					and maxf(p.y, maxf(q.y, r.y)) <= band.y:
				removed_floor += 1
				continue
			if open_rail and _is_copy_rail_cut(p, q, r):
				removed_rail += 1
				continue
			if broken and _in_broken_flight(p, q, r):
				cut_flight += 1
				for weight: Vector3 in _broken_flight_triangles(p, q, r):
					kept.append(vertices.size())
					vertices.append(_triangle_point(vertices[a], vertices[b], vertices[c], weight))
					if not normals.is_empty():
						normals.append(_triangle_point(normals[a], normals[b], normals[c], weight).normalized())
					if not uvs.is_empty():
						uvs.append(uvs[a] * weight.x + uvs[b] * weight.y + uvs[c] * weight.z)
					if not tangents.is_empty():
						for k in 4:
							tangents.append(tangents[4 * a + k] * weight.x + tangents[4 * b + k] * weight.y + tangents[4 * c + k] * weight.z)
				continue
			kept.append(a)
			kept.append(b)
			kept.append(c)
		if not kept.is_empty():
			arrays[Mesh.ARRAY_INDEX] = kept
			arrays[Mesh.ARRAY_VERTEX] = vertices
			if not normals.is_empty():
				arrays[Mesh.ARRAY_NORMAL] = normals
			if not uvs.is_empty():
				arrays[Mesh.ARRAY_TEX_UV] = uvs
			if not tangents.is_empty():
				arrays[Mesh.ARRAY_TANGENT] = tangents
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, source.surface_get_material(surface))
	if (band != Vector2.ZERO and removed_floor == 0) or (open_rail and removed_rail == 0) \
			or (broken and cut_flight == 0) or mesh.get_surface_count() == 0:
		return
	_shaft_mesh_cache[key] = mesh


func _is_copy_rail_cut(a: Vector3, b: Vector3, c: Vector3) -> bool:
	for bounds: AABB in COPY_RAIL_CUTS:
		if bounds.has_point(a) and bounds.has_point(b) and bounds.has_point(c):
			return true
	return false


func _in_broken_flight(a: Vector3, b: Vector3, c: Vector3) -> bool:
	if maxf(a.z, maxf(b.z, c.z)) < 7.2 or minf(a.z, minf(b.z, c.z)) > 14.8:
		return false
	for point: Vector3 in [a, b, c]:
		if point.x < BROKEN_RUN_X.x - 0.01 or point.x > BROKEN_RUN_X.y + 0.01:
			return false
		var height := point.y - _broken_run_y(point.z)
		if height < -0.43 or height > 1.34:
			return false
	return true


func _broken_run_y(z: float) -> float:
	return -(z - BROKEN_RUN_START) * BROKEN_RUN_SLOPE


func _triangle_point(a: Vector3, b: Vector3, c: Vector3, weight: Vector3) -> Vector3:
	return a * weight.x + b * weight.y + c * weight.z


## The same oblique cut works for the rendered and collision triangles.
func _broken_flight_triangles(a: Vector3, b: Vector3, c: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var center_x := (BROKEN_RUN_X.x + BROKEN_RUN_X.y) * 0.5
	var triangle := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for side in 2:
		var shear := BROKEN_EDGE_SHEAR[side]
		var edge := BROKEN_EDGE_Z[side]
		var side_sign := 1.0 if side == 0 else -1.0
		var distance := Vector3(a.z - (a.x - center_x) * shear - edge,
			b.z - (b.x - center_x) * shear - edge, c.z - (c.x - center_x) * shear - edge) * side_sign
		var polygon := PackedVector3Array()
		for i in 3:
			var start: Vector3 = triangle[i]
			var end: Vector3 = triangle[(i + 1) % 3]
			var d_start := start.dot(distance)
			var d_end := end.dot(distance)
			if d_start <= 0.0:
				polygon.append(start)
			if (d_start < 0.0 and d_end > 0.0) or (d_start > 0.0 and d_end < 0.0):
				polygon.append(start.lerp(end, d_start / (d_start - d_end)))
		for i in range(1, polygon.size() - 1):
			result.append_array(PackedVector3Array([polygon[0], polygon[i], polygon[i + 1]]))
	return result


func _first_box(body: StaticBody3D) -> BoxShape3D:
	var shape := body.get_child(0) as CollisionShape3D if body != null and body.get_child_count() == 1 else null
	return shape.shape as BoxShape3D if shape != null else null


func _configure_broken_shaft_piece(piece: Node3D) -> bool:
	if piece.name != &"StairUnifiedSupport":
		return true
	var collider := piece.get_node_or_null("ContinuousFloorFlightsLanding") as CollisionShape3D
	if collider == null or not collider.shape is ConcavePolygonShape3D:
		return false
	var source := collider.shape as ConcavePolygonShape3D
	if _prepared_flight.get("source") != source:
		_prepare_broken_flight(source)
	if _prepared_flight.get("source") != source:
		return false
	collider.shape = _prepared_flight["shape"]
	return true


# 仅计算与源碰撞一致的断梯形状。实际挂接仍在楼层提交的副本上完成。
func _prepare_broken_flight(source: ConcavePolygonShape3D, warmup := false) -> void:
	var deadline := Time.get_ticks_usec() + SHAFT_PREPARE_BUDGET_USEC
	var faces := source.get_faces()
	var remaining := PackedVector3Array()
	var changed := false
	for i in range(0, faces.size(), 3):
		if warmup and i % 384 == 0 and Time.get_ticks_usec() >= deadline:
			await get_tree().process_frame
			if not _can_warm_shaft():
				return
			deadline = Time.get_ticks_usec() + SHAFT_PREPARE_BUDGET_USEC
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		if _in_broken_flight(a, b, c):
			changed = true
			for weight: Vector3 in _broken_flight_triangles(a, b, c):
				remaining.append(_triangle_point(a, b, c, weight))
		else:
			remaining.append(a)
			remaining.append(b)
			remaining.append(c)
	if not changed:
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(remaining)
	shape.backface_collision = source.backface_collision
	_prepared_flight = {"source": source, "shape": shape}


func _add_split_shaft_proxy(host: Node3D, source: StaticBody3D, offset: Vector3, level: int) -> bool:
	var box := _first_box(source)
	if box == null or source.basis.z.z < 0.1:
		return false
	var dz := source.basis.z.z
	# Leave the whole fracture clear, with one single-shape body on each side.
	var first := (BROKEN_EDGE_Z.x - 0.66 - source.position.z) / dz
	var last := (BROKEN_EDGE_Z.y + 0.57 - source.position.z) / dz
	var end := box.size.z * 0.5
	if first <= -end or last >= end:
		return false
	var spans := [Vector2(-end, first), Vector2(last, end)]
	for i in spans.size():
		var span: Vector2 = spans[i]
		var body := source.duplicate() as StaticBody3D
		var shape := BoxShape3D.new()
		shape.size = Vector3(box.size.x, box.size.y, span.y - span.x)
		var collider := body.get_child(0) as CollisionShape3D
		collider.shape = shape
		collider.position.z += (span.x + span.y) * 0.5
		body.name = "%s_L%02d_%s" % [source.name, level, "Near" if i == 0 else "Far"]
		body.position += offset
		host.add_child(body)
	return true


func _add_shaft_box(root: Node3D, body_name: String, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = center
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)


func _add_broken_shaft_stops(root: Node3D, offset: Vector3) -> void:
	# Stop on a solid tread before the oblique lip, including the outside strip.
	for side in 2:
		var z := BROKEN_EDGE_Z.x - 0.80 if side == 0 else BROKEN_EDGE_Z.y + 0.72
		_add_shaft_box(root, "BrokenStairStop%s" % ("Upper" if side == 0 else "Lower"),
			offset + Vector3(-11.73, _broken_run_y(z) + 1.45, z), Vector3(6.60, 3.50, 0.20))


func deep_shaft_snapshot() -> Dictionary:
	return {
		"levels": DEEP_SHAFT_LEVEL_COUNT,
		"built": _deep_shaft_ready,
		"floor_drop_m": DEEP_SHAFT_FLOOR_DROP_M,
		"bottom_offset_y": _last_shaft_origin_y() + (get_node(DEEP_SHAFT_OPENS_PLATE) as Node3D).position.y \
			+ TowerGeometry3D.FLOOR_THICKNESS_M * 0.5 if _deep_shaft_ready else 0.0,
	}


func bind_traffic_doors(actor: Node3D) -> void:
	if not _doors.is_empty():
		return
	# 先拼好下行楼梯间，塔楼随后扫描相机代理时才会把副本一起登记。
	build_deep_shaft()
	var floor97 := $Floor97 as Node3D
	var annex := floor97 as ANNEX_VISUALS
	# Office sockets are children of their door walls so the preview, panel and
	# collider share the authored opening transform, including its facing.
	for socket: Marker3D in floor97.find_children("*", "Marker3D", true, false):
		var key := StringName(socket.get_meta("route_door_id", &""))
		if key.is_empty():
			continue
		var door := RoomDoor3D.new()
		var side := str(socket.get_meta("route_door_side", "north"))
		door.configure(side, "", Color(0.52, 0.84, 0.92), DOOR_LEAF)
		door.set_access_policy({"requires_clear": false, "requires_key": false, "triggers_fate": false})
		door.set_openable(key != TERMINUS_DOOR, true)
		if key == TERMINUS_DOOR:
			# 保留原门的物理阻挡；由塔楼把这一个交互接入正式远征出发事务。
			door.set_prompt_override("[E] 进入远征00")
		else:
			var transit := SimpleTransitDoor3D.new()
			transit.name = "SimpleTransitDoor3D"
			door.add_child(transit)
			transit.configure(door, actor)
		socket.add_child(door)
		if annex != null:
			annex.apply_status_lens(door)
		# The same node replaces the editor-only leaf in game. One door/collider per socket.
		var preview := socket.get_node_or_null("PreviewLeaf") as Node3D
		if preview != null:
			preview.hide()
		_doors[key] = door
		for connection in STREAM_DOOR_CONNECTIONS:
			if connection["door"] == key:
				door.stream_connection_changed.connect(_on_stream_door_changed)
				break
	_arc_group = get_node_or_null("Floor97/Dressing/Sparks") as Node3D
	_arc_group_authored_visible = _arc_group != null and _arc_group.visible
	refresh_local_dressing(actor.global_position)


const APPROACH_ROOM_ID := "floor_98_office_north_approach"


func get_encounter_room_specs(layout: Dictionary) -> Array[Dictionary]:
	if not _active or layout.is_empty():
		return []
	var passage: Rect2 = layout["passage"]
	var center := passage.get_center()
	var placements: Array = []
	var breach_x := (layout["east"] as Vector2).x - center.x
	for i in 5:
		var x := lerpf(-passage.size.x * 0.5 + 2.0, breach_x - 6.5, float(i) / 4.0)
		placements.append({"box": "box_prologue_zombie_trio", "center_m": [x, [-0.75, 0.78, -0.48, 0.62, -0.8][i]],
			"spawn_overrides": [{"type": "melee_chaser", "count": 1}]})
	var result: Array[Dictionary] = [{"id": APPROACH_ROOM_ID,
		"transform": Transform3D(Basis.IDENTITY, Vector3(center.x, global_position.y, center.y)),
		"dimensions": passage.size, "floor_index": Block00MasterOfficeLayout3D.FLOOR_INDEX,
		"spawn_placements": placements,
		"encounter": {"spawn_mode": "preplaced", "exact_roster": true, "activate_on_entry": true}}]
	result.append_array(Floor97Encounter3D.room_specs($Floor97, FLOOR_INDEX))
	return result


## These connections are physical, not FloorBundle/door-authorization edges.
func get_stream_connections(office_room_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _active:
		return result
	result.append({"a": office_room_id, "b": APPROACH_ROOM_ID, "open": true})
	result.append({"a": Floor97Encounter3D.VESTIBULE_ID, "b": Floor97Encounter3D.CORRIDOR_ID, "open": true})
	for connection in STREAM_DOOR_CONNECTIONS:
		var door := get_door(connection["door"])
		if not is_instance_valid(door):
			continue
		result.append({"a": Floor97Encounter3D.CORRIDOR_ID, "b": connection["room"],
			"open": door.is_open or door.is_in_motion()})
	return result


func _on_stream_door_changed(_opened: bool) -> void:
	if _active:
		stream_connections_changed.emit()


func get_door(key: StringName) -> RoomDoor3D:
	return _doors.get(key) as RoomDoor3D


func get_route_doors() -> Array[RoomDoor3D]:
	var result: Array[RoomDoor3D] = []
	if _active:
		for door: RoomDoor3D in _doors.values():
			if is_instance_valid(door):
				result.append(door)
	return result


func cloud_keepouts() -> Array[AABB]:
	var result: Array[AABB] = []
	if not _active:
		return result
	for marker in $CloudKeepouts.get_children():
		var box: Variant = marker.get_meta("local_bounds", AABB())
		if box is AABB and (box as AABB).has_volume():
			result.append((marker as Node3D).global_transform * (box as AABB))
	# Lower rooms, hall and vestibule share the authored footprint with position ownership.
	# A 0.30 m perimeter covers the shell; the vertical range is floor underside to roof top.
	for marker: Node3D in $Floor97/Footprints.get_children():
		var size := marker.get_meta("size_xz_m", Vector2.ZERO) as Vector2
		var box := AABB(Vector3(-size.x * 0.5 - 0.30, -0.30, -size.y * 0.5 - 0.30),
			Vector3(size.x + 0.60, 12.22, size.y + 0.60))
		result.append(marker.global_transform * box)
	return result


func owns_lower_position(world_position: Vector3) -> bool:
	if not _active:
		return false
	var floor_root := $Floor97 as Node3D
	var point := floor_root.to_local(world_position)
	if point.y < -0.45 or point.y > 2.5:
		return false
	for marker: Node3D in $Floor97/Footprints.get_children():
		var center := floor_root.to_local(marker.global_position)
		var size := marker.get_meta("size_xz_m", Vector2.ZERO) as Vector2
		if absf(point.x - center.x) <= size.x * 0.5 and absf(point.z - center.z) <= size.y * 0.5:
			return true
	return false


func refresh_local_dressing(world_position: Vector3) -> void:
	# Authored lights stay fixed. Only the non-light cable VFX is proximity-scoped.
	if _arc_group != null:
		var emit_locally := _arc_group_authored_visible and owns_lower_position(world_position)
		_arc_group.visible = emit_locally
		# INHERIT also respects the outer scene's pause and unload state.
		_arc_group.process_mode = Node.PROCESS_MODE_INHERIT if emit_locally else Node.PROCESS_MODE_DISABLED
