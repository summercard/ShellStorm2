extends Control
## Read-only glyph and rim. Animation leaves the parent button's hit polygon fixed.

enum State { LOCKED, SOCKET, INSTALLED, CHOICE, LEARNED, ROOT }

const LOCK_INK := Color("#67788c")
const DARK := Color("#081725")

var state: int = State.LOCKED
var ink := LOCK_INK
var mark := ""
var effect := ""
var skill := false
var _emphasized := false
var _motion: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_on_resize)
	_on_resize()


func _on_resize() -> void:
	pivot_offset = size * 0.5
	queue_redraw()


func configure(value: int, accent: Color, symbol: String, attack_effect: String, grants_skill: bool) -> void:
	state = value
	ink = LOCK_INK if state == State.LOCKED else accent
	mark = symbol
	effect = attack_effect
	skill = grants_skill
	queue_redraw()


func set_emphasized(active: bool) -> void:
	if _emphasized == active:
		return
	_emphasized = active
	if _motion != null:
		_motion.kill()
	# The visual layer grows around its center. The button and its focus never move.
	var reduced := bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	var factor := 1.16 if active and not reduced else 1.0
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "scale", Vector2.ONE * factor, 0.18 if active else 0.16)
	queue_redraw()


func get_hexagon() -> PackedVector2Array:
	return _hexagon(_radius())


func _radius() -> float:
	return maxf(1.0, minf(size.y * 0.5, size.x / sqrt(3.0)) - 3.0)


func _hexagon(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in 6:
		points.append(size * 0.5 + Vector2.UP.rotated(index * TAU / 6.0) * radius)
	return points


func _ring(radius: float, color: Color, width: float) -> void:
	var points := _hexagon(radius)
	points.append(points[0])
	draw_polyline(points, color, width, true)


func _draw() -> void:
	var radius := _radius()
	if radius < 6.0:
		return
	var powered := state in [State.INSTALLED, State.LEARNED, State.ROOT]
	if powered or _emphasized or state == State.CHOICE:
		_ring(radius, Color(ink, 0.05), 13.0)
		_ring(radius, Color(ink, 0.10), 8.0)
		_ring(radius, Color(ink, 0.20), 4.0)
	var surface := DARK.lerp(ink, 0.13 if powered or _emphasized else 0.045)
	draw_colored_polygon(get_hexagon(), surface)
	var rim := ink.lerp(Color.WHITE, 0.36 if powered or _emphasized else 0.08)
	var edge_alpha := 0.49 if state == State.LOCKED else (0.72 if state in [State.SOCKET, State.CHOICE] and not _emphasized else 1.0)
	_ring(radius, Color(rim, edge_alpha), 1.1 if state == State.LOCKED else 1.9)
	if _emphasized:
		_ring(radius + 3.5, Color(ink, 0.62), 1.0)
	var at := size * 0.5
	match state:
		State.LOCKED:
			_draw_lock(at, minf(radius * 0.47, 8.0), Color(ink, 0.76))
		State.SOCKET:
			_ring(radius - 4.0, Color(ink, 0.22), 1.0)
			for side in [-1.0, 1.0]:
				var x: float = at.x + side * radius * 0.50
				draw_polyline(PackedVector2Array([Vector2(x - side * 3.5, at.y - 4), Vector2(x, at.y - 4), Vector2(x, at.y + 4), Vector2(x - side * 3.5, at.y + 4)]), Color(ink, 0.86), 1.3, true)
		State.ROOT:
			_ring(radius - 6.0, Color(ink, 0.28), 1.0)
		_:
			if effect.is_empty():
				_draw_mark(at, radius, rim)
			else:
				_ring(radius - 4.5, Color(ink, 0.24), 1.0)
				_draw_effect(at, radius * 0.43, rim)
			if skill:
				draw_circle(at + Vector2(0, radius * 0.70), 2.1, Color.WHITE, true, -1.0, true)


func _draw_lock(at: Vector2, width: float, color: Color) -> void:
	draw_arc(at + Vector2(0, -width * 0.20), width * 0.34, PI, TAU, 10, color, 1.2, true)
	draw_rect(Rect2(at + Vector2(-width * 0.50, -width * 0.16), Vector2(width, width * 0.69)), color)
	draw_line(at + Vector2(0, width * 0.04), at + Vector2(0, width * 0.31), DARK, 1.0, true)


func _draw_mark(at: Vector2, radius: float, color: Color) -> void:
	var font := get_theme_default_font()
	var font_size := maxi(9, roundi(radius * 0.79))
	var w := font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, at + Vector2(-w * 0.5, (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5), mark, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


func _draw_effect(at: Vector2, r: float, color: Color) -> void:
	match effect:
		"blast":
			draw_circle(at, r * 0.41, color, false, 1.8, true)
			for index in 6:
				var offset := Vector2.from_angle(index * TAU / 6.0)
				draw_line(at + offset * r * 0.58, at + offset * r, color, 1.6, true)
		"push":
			for offset in [-0.48, 0.03, 0.54]:
				var middle := at + Vector2(r * offset, 0)
				draw_polyline(PackedVector2Array([middle - Vector2(r * 0.32, r * 0.56), middle,
					middle - Vector2(r * 0.32, -r * 0.56)]), color, 1.65, true)
		"pods":
			draw_arc(at + Vector2(0, r * 0.34), r * 0.91, PI, TAU, 15, color, 1.45, true)
			for offset in [-0.51, 0.0, 0.51]:
				draw_circle(at + Vector2(r * offset, r * 0.12 if offset != 0.0 else -r * 0.14), 1.7, color, true, -1.0, true)
		"wing", "homing", "turret":
			draw_rect(Rect2(at - Vector2(r * 0.42, r * 0.31), Vector2(r * 0.84, r * 0.62)), color, false, 1.6)
			for side in [-1.0, 1.0]:
				var arm := at + Vector2(side * r * 0.80, -r * 0.25)
				draw_line(at + Vector2(side * r * 0.40, 0), arm, color, 1.4, true)
				draw_circle(arm, r * 0.22, color, false, 1.3, true)
		"charge":
			draw_circle(at, r * 0.71, color, false, 1.4, true)
			for index in 4:
				var offset := Vector2.from_angle(index * TAU / 4.0)
				draw_line(at + offset * r * 0.46, at + offset * r, color, 1.5, true)
			draw_circle(at, 1.5, color, true, -1, true)
		"rail", "pierce":
			draw_line(at - Vector2(r, 0), at + Vector2(r, 0), color, 2.0, true)
			draw_polyline(PackedVector2Array([at + Vector2(r * 0.34, -r * 0.53), at + Vector2(r, 0), at + Vector2(r * 0.34, r * 0.53)]), color, 1.7, true)
		"feed":
			draw_rect(Rect2(at - Vector2(r * 0.66, r * 0.57), Vector2(r * 0.47, r * 1.1)), color, false, 1.6)
			draw_rect(Rect2(at + Vector2(r * 0.18, -r * 0.38), Vector2(r * 0.47, r * 1.1)), color, false, 1.6)
		_:
			for index in range(-1, 2):
				var origin := at + Vector2(-r * 0.74, index * r * 0.32)
				var tip := at + Vector2(r * 0.82, index * r * 0.66 - r * 0.24)
				draw_line(origin, tip, color, 1.8, true)
				draw_circle(tip, 1.55, color, true, -1, true)
