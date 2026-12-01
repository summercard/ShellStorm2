class_name VfxTowerCableArc3D
extends VfxEffectBase3D
## 97F cable-route ambient attachment. Host owns the instance and toggles it with set_emitting().
## The socket's local -Z is the cable-facing direction; no collision and no light are created.

const ARC_NODE_COUNT := 5
const SPARK_NODE_COUNT := 4

@export_range(0.0, 1.0, 0.001) var instance_phase := 0.0
@export_range(0.4, 4.0, 0.05) var cycle_seconds := 1.65
@export_range(0.05, 0.35, 0.01) var on_fraction := 0.18
@export_range(0.18, 0.9, 0.01) var arc_length_m := 0.44
@export_range(0.02, 0.12, 0.005) var core_width_m := 0.036
@export_range(0.04, 0.2, 0.005) var halo_width_m := 0.11
@export var start_enabled := true

var _clock := 0.0
var _emitting := false
var _arc_nodes: Array[MeshInstance3D] = []
var _spark_nodes: Array[MeshInstance3D] = []
var _arc_materials: Array[StandardMaterial3D] = []
var _spark_materials: Array[StandardMaterial3D] = []

const _ARC_POINTS: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.11, 0.025, -0.09),
	Vector3(-0.09, -0.018, -0.18),
	Vector3(0.075, 0.022, -0.285),
	Vector3(-0.045, -0.012, -0.37),
	Vector3(0.018, 0.0, -0.45),
]
const _SPARK_RAYS: Array[Vector3] = [
	Vector3(-0.8, 0.55, 0.25),
	Vector3(0.65, 0.75, 0.1),
	Vector3(-0.35, -0.72, 0.3),
	Vector3(0.8, -0.35, -0.15),
]

func _ready() -> void:
	for index in ARC_NODE_COUNT:
		var arc := get_node("Arc%d" % index) as MeshInstance3D
		arc.material_override = arc.material_override.duplicate()
		_arc_nodes.append(arc)
		_arc_materials.append(arc.material_override as StandardMaterial3D)
	for index in SPARK_NODE_COUNT:
		var spark := get_node("Spark%d" % index) as MeshInstance3D
		spark.material_override = spark.material_override.duplicate()
		_spark_nodes.append(spark)
		_spark_materials.append(spark.material_override as StandardMaterial3D)
	_set_material_palette()
	set_emitting(start_enabled)

func set_emitting(enabled: bool) -> void:
	_emitting = enabled
	visible = enabled
	set_process(enabled)
	if not enabled:
		_hide_visuals()
	else:
		_clock = 0.0
		_update_visuals(0.0)

func set_instance_phase(value: float) -> void:
	instance_phase = fposmod(value, 1.0)

func _on_configure(context: Dictionary) -> void:
	if context.has("instance_phase"):
		set_instance_phase(float(context["instance_phase"]))
	if context.has("enabled"):
		set_emitting(bool(context["enabled"]))
	_set_material_palette()

func _process(delta: float) -> void:
	if not _emitting:
		return
	_clock = fposmod(_clock + delta, maxf(cycle_seconds, 0.01))
	_update_visuals(_clock)

func _update_visuals(clock: float) -> void:
	var normalized := fposmod(clock / maxf(cycle_seconds, 0.01) + instance_phase, 1.0)
	var active := normalized < clampf(on_fraction, 0.01, 0.95)
	if not active:
		_hide_visuals()
		return
	var burst_t := normalized / maxf(on_fraction, 0.01)
	var envelope := smoothstep(0.0, 0.08, burst_t) * (1.0 - smoothstep(0.62, 1.0, burst_t))
	var flicker := 0.86 + 0.14 * sin((burst_t * 17.0) + instance_phase * TAU)
	var strength := envelope * flicker
	var length_scale := arc_length_m / 0.45
	for index in ARC_NODE_COUNT:
		var a := _scaled_point(_ARC_POINTS[index], length_scale)
		var b := _scaled_point(_ARC_POINTS[index + 1], length_scale)
		var direction := b - a
		var mesh := _arc_nodes[index]
		mesh.visible = strength > 0.001
		mesh.position = (a + b) * 0.5
		mesh.basis = Basis.looking_at(direction.normalized(), Vector3.UP if absf(direction.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT)
		var width := core_width_m if index % 2 == 0 else halo_width_m
		mesh.scale = Vector3(width * strength, width * strength, maxf(direction.length(), 0.001))
		_set_alpha(_arc_materials[index], strength * (0.94 if index % 2 == 0 else 0.28))
	for index in SPARK_NODE_COUNT:
		var spark_t := clampf((burst_t - float(index % 2) * 0.035) / 0.74, 0.0, 1.0)
		var spark := _spark_nodes[index]
		var spark_strength := strength * (1.0 - spark_t)
		spark.visible = spark_strength > 0.001
		var origin := _scaled_point(_ARC_POINTS[5 if index < 2 else 3], length_scale)
		var ray := _SPARK_RAYS[index].normalized()
		spark.position = origin + ray * (0.025 + 0.18 * (1.0 - pow(1.0 - spark_t, 3.0))) * effect_size
		spark.basis = Basis.looking_at(ray, Vector3.UP if absf(ray.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT)
		spark.scale = Vector3(0.018 * spark_strength, 0.018 * spark_strength, 0.11 * (1.0 - spark_t) * effect_size)
		_set_alpha(_spark_materials[index], spark_strength * 0.9)

func _scaled_point(point: Vector3, length_scale: float) -> Vector3:
	return Vector3(point.x * effect_size, point.y * effect_size, point.z * length_scale * effect_size)

func _set_material_palette() -> void:
	for material in _arc_materials:
		material.albedo_color = Color(effect_color.r, effect_color.g, effect_color.b, 0.0)
		material.emission = effect_color
	for material in _spark_materials:
		material.albedo_color = Color(0.96, 0.99, 1.0, 0.0)
		material.emission = Color(0.72, 0.94, 1.0, 1.0)

func _set_alpha(material: StandardMaterial3D, alpha: float) -> void:
	var color := material.albedo_color
	color.a = clampf(alpha * effect_color.a, 0.0, 1.0)
	material.albedo_color = color

func _hide_visuals() -> void:
	for mesh in _arc_nodes:
		mesh.hide()
	for mesh in _spark_nodes:
		mesh.hide()
