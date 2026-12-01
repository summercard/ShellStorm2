@tool
extends Path3D
## Editable cable cross-section along a Curve3D; no collision and no frame work.
## Ring stations are indexed in arc length, so editing knots preserves spacing.

const PALETTE := preload("res://assets/art/shared/palette/设施低亮多巴胺色盘_10x10_512.png")
const SIDES := 10
const STEP_M := 0.32
const CLAMP_PITCH_M := 5.0

@export_range(0.05, 0.50, 0.01) var diameter_m := 0.30:
	set(value):
		diameter_m = value
		_queue_rebuild()
@export var jacket_swatch := Vector2i(9, 3):
	set(value):
		jacket_swatch = value
		_queue_rebuild()
@export var tracer_swatch := Vector2i(3, 3):
	set(value):
		tracer_swatch = value
		_queue_rebuild()
@export_range(0.0, 5.0, 0.05) var first_clamp_m := 2.5:
	set(value):
		first_clamp_m = value
		_queue_rebuild()
@export var clamp_scene: PackedScene:
	set(value):
		clamp_scene = value
		_queue_rebuild()

var _presentation: Node3D
var _pending := false
static var _material: StandardMaterial3D


func _ready() -> void:
	curve_changed.connect(_queue_rebuild)
	_rebuild()


func _queue_rebuild() -> void:
	if not is_node_ready() or _pending:
		return
	_pending = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	if is_instance_valid(_presentation):
		remove_child(_presentation)
		_presentation.queue_free()
	if curve == null or curve.point_count < 2:
		return
	var length := curve.get_baked_length()
	if length < 0.1:
		return
	_presentation = Node3D.new()
	_presentation.name = "CablePresentation"
	add_child(_presentation)
	var segment_count := maxi(1, ceili(length / STEP_M))
	var frames: Array[Transform3D] = []
	var normal := Vector3.UP
	for i in range(segment_count + 1):
		var at := length * float(i) / float(segment_count)
		var tangent := _tangent(at, length)
		normal = normal.slide(tangent)
		if normal.length_squared() < 0.01:
			normal = (Vector3.RIGHT if absf(tangent.x) < 0.9 else Vector3.FORWARD).slide(tangent)
		normal = normal.normalized()
		frames.append(Transform3D(Basis(normal, tangent.cross(normal), tangent), curve.sample_baked(at, true)))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segment_count):
		var t0 := 0.20
		var t1 := 0.80
		for n in range(SIDES):
			var swatch := tracer_swatch if n == 1 else jacket_swatch
			var a := TAU * float(n) / SIDES
			var b := TAU * float(n + 1) / SIDES
			_vertex(surface, frames[i], a, swatch, Vector2(t0, 0.2))
			_vertex(surface, frames[i + 1], b, swatch, Vector2(t1, 0.8))
			_vertex(surface, frames[i], b, swatch, Vector2(t0, 0.8))
			_vertex(surface, frames[i], a, swatch, Vector2(t0, 0.2))
			_vertex(surface, frames[i + 1], a, swatch, Vector2(t1, 0.2))
			_vertex(surface, frames[i + 1], b, swatch, Vector2(t1, 0.8))
	for cap in [0, segment_count]:
		_add_cap(surface, frames[int(cap)], int(cap) == 0)
	surface.index()
	var body := MeshInstance3D.new()
	body.name = "JacketAndTracer"
	body.mesh = surface.commit()
	body.material_override = _jacket_material()
	_presentation.add_child(body)
	if clamp_scene == null:
		return
	var station := first_clamp_m
	while station < length - 0.16:
		var clamp_node := clamp_scene.instantiate() as Node3D
		if clamp_node == null:
			break
		var u := clampf(station / length * segment_count, 0.0, float(segment_count))
		var frame := frames[floori(u)]
		frame.origin = curve.sample_baked(station, true)
		var tangent := _tangent(station, length)
		var radial := frame.basis.x.slide(tangent).normalized()
		frame.basis = Basis(radial, tangent.cross(radial), tangent)
		clamp_node.set_meta("station_m", station)
		clamp_node.transform = frame.scaled_local(Vector3(diameter_m / 0.30, diameter_m / 0.30, 1.0))
		_presentation.add_child(clamp_node, true)
		station += CLAMP_PITCH_M


func _vertex(surface: SurfaceTool, frame: Transform3D, a: float, swatch: Vector2i, uv: Vector2) -> void:
	var n := frame.basis.x * cos(a) + frame.basis.y * sin(a)
	surface.set_normal(n)
	surface.set_uv(_palette_uv(swatch, uv))
	surface.add_vertex(frame.origin + n * diameter_m * 0.5)


func _add_cap(surface: SurfaceTool, frame: Transform3D, first: bool) -> void:
	for side in range(SIDES):
		var a := TAU * side / SIDES
		var b := TAU * (side + 1) / SIDES
		surface.set_normal(frame.basis.z * (-1.0 if first else 1.0))
		surface.set_uv(_palette_uv(jacket_swatch, Vector2(0.5, 0.5)))
		surface.add_vertex(frame.origin)
		for angle in ([a, b] if first else [b, a]):
			var uv := Vector2(cos(angle), sin(angle))
			surface.set_uv(_palette_uv(jacket_swatch, Vector2(0.5, 0.5) + uv * 0.28))
			surface.add_vertex(frame.origin + (frame.basis.x * uv.x + frame.basis.y * uv.y) * diameter_m * 0.5)


func _tangent(at: float, length: float) -> Vector3:
	return (curve.sample_baked(minf(length, at + 0.07), true)
		- curve.sample_baked(maxf(0.0, at - 0.07), true)).normalized()


static func _palette_uv(swatch: Vector2i, island_uv: Vector2) -> Vector2:
	return (Vector2(swatch.clamp(Vector2i.ZERO, Vector2i(9, 9))) + island_uv * 0.38 + Vector2(0.31, 0.31)) * 0.1


static func _jacket_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.resource_name = "02_细腻哑光_电缆胶皮"
		_material.albedo_texture = PALETTE
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_material.roughness = 0.66
	return _material
