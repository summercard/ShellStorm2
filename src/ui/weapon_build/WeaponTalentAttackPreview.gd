extends Control
## Read-only attack diagram inside the K page. The gameplay projection supplies
## pellet count, spread, active firing mode and companion count.

const CHANGE := Color("#87e0ae")
const BASE := Color("#a3bfd7")
const EDGE := Color("#34475b")
const PANEL := Color("#0b1420")
var _comparison := {}
var _clock := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(260, 67)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	hide()


func set_comparison(value: Dictionary) -> void:
	_comparison = value
	_clock = 0.0
	visible = not _comparison.is_empty()
	queue_redraw()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_clock = fmod(_clock + delta, 5.0)
		queue_redraw()


func _draw() -> void:
	if _comparison.is_empty():
		return
	var half := (size.x - 8.0) * 0.5
	_draw_stage(Rect2(0, 0, half, size.y), _comparison.before, "点亮前", BASE)
	_draw_stage(Rect2(half + 8, 0, half, size.y), _comparison.after, "点亮后", CHANGE)


func _draw_stage(frame: Rect2, stage: Dictionary, title: String, ink: Color) -> void:
	draw_rect(frame, PANEL)
	draw_rect(frame, EDGE, false)
	draw_string(get_theme_default_font(), frame.position + Vector2(10, 17), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, ink)
	var muzzle := frame.position + Vector2(22, 42)
	var target := frame.end - Vector2(25, 25)
	var effect := str(stage.effect)
	var mode := str(stage.mode)
	var phase := fmod(_clock * (1.65 if mode == "rotary" else 1.0), 1.0)
	if mode == "charge":
		draw_arc(muzzle, 11, -PI * 0.5, -PI * 0.5 + phase * TAU, 14, ink, 1.5, true)
		phase = clampf(inverse_lerp(0.62, 1.0, phase), 0.0, 1.0)
	draw_circle(muzzle, 5.0, ink)
	draw_circle(target, 6.0, Color(ink, 0.30), false, 1.0, true)
	var pellets := int(stage.pellets)
	var spread := float(stage.spread)
	for index in pellets:
		var offset := (float(index) / float(pellets - 1) - 0.5) * spread if pellets > 1 else 0.0
		var end := target + Vector2(0, sin(offset) * 32.0)
		_trace(muzzle, end, phase, ink, 4.0 if mode == "heavy" or mode == "charge" else 2.4)
	if mode == "burst":
		for stagger: float in [0.15, 0.30]:
			_trace(muzzle, target, fmod(phase + stagger, 1.0), ink)
	for index in int(stage.wings):
		var emitter := muzzle + Vector2(13 + (index % 2) * 13, -12 - (index / 2) * 7)
		_device(emitter, ink)
		var aim := target if effect in ["wing", "homing"] else target + Vector2(0, -12)
		_trace(emitter, aim, fmod(phase + float(index) * 0.11, 1.0), ink)
	_draw_effect(effect, muzzle, target, phase, ink)


func _trace(start: Vector2, end: Vector2, phase: float, ink: Color, radius := 2.4) -> void:
	draw_line(start, end, Color(ink, 0.22), 1.0, true)
	draw_circle(start.lerp(end, phase), radius, ink)


func _device(at: Vector2, ink: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(-5, 0), at + Vector2(0, -4), at + Vector2(5, 0), at + Vector2(0, 4)]), ink)


func _draw_effect(effect: String, muzzle: Vector2, target: Vector2, phase: float, ink: Color) -> void:
	match effect:
		"push":
			var point := muzzle.lerp(target, phase)
			draw_arc(point, 16.0, -PI / 3, PI / 3, 14, ink, 2.0, true)
		"pierce", "rail":
			var second := target + Vector2(14, 0)
			draw_circle(target - Vector2(19, 0), 4.0, Color(ink, 0.55), false, 1.0, true)
			_trace(muzzle + Vector2(0, 3), second + Vector2(0, 3), phase, ink, 3.5)
		"split":
			for angle: float in [-0.45, 0.0, 0.45]:
				_trace(target - Vector2(34, 0), target - Vector2(34, 0) + Vector2(39, 0).rotated(angle), phase, ink)
		"blast", "pods":
			for delta_x: float in [0.0, -26.0] if effect == "pods" else [0.0]:
				var at := target + Vector2(delta_x, 0)
				if effect == "pods":
					_device(at, ink)
				draw_arc(at, 5.0 + phase * 12.0, 0.0, TAU, 20, Color(ink, 1.0 - phase), 1.5, true)
		"feed":
			for index in 2:
				draw_rect(Rect2(muzzle + Vector2(index * 13 - 8, 12), Vector2(10, 6)), Color(ink, 0.6 if (phase > 0.5) == (index == 0) else 1.0))
		"twin":
			_trace(muzzle + Vector2(0, -8), target + Vector2(0, -8), fmod(phase + 0.5, 1.0), ink)
		"turret":
			var at := muzzle.lerp(target, 0.50) + Vector2(0, 15)
			_device(at, ink)
			_trace(at, target, phase, ink)
		"homing":
			var from := muzzle + Vector2(20, -14)
			var bend := from.lerp(target, 0.72) + Vector2(0, -13)
			var at := from.lerp(bend, phase).lerp(bend.lerp(target, phase), phase)
			draw_circle(at, 3.4, ink)
		"charge":
			if phase > 0.76:
				draw_circle(target, 11.0, Color(ink, (1.0 - phase) * 3.0), false, 1.4, true)
