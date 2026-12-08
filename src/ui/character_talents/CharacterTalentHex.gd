extends Button
## Read-only character talent badge. Only the paint radius is animated; the hit
## polygon and the keyboard focus target stay put throughout an interaction.

const ART := preload("res://src/ui/character_talents/CharacterTalentArt.gd")
enum State { LOCKED, REACHABLE, AVAILABLE, LEARNED }
const BURST_SECONDS := 0.92

var state := State.LOCKED
var node_id := ""
var accent := ART.BLUE
var major := false
var entry := false
var skill := false
var skill_id := ""
var _skill_name := ""
var _glyph := ""
var _selected := false
var _muted := false
var _topic_opacity := 1.0
var _reduced := false
var _emphasis := 0.0
var _paint_scale := 1.0
var _clock := 0.0
var _burst := 0.0


func _ready() -> void:
	var empty := StyleBoxEmpty.new()
	for key: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(key, empty)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_force_pass_scroll_events = true
	focus_mode = Control.FOCUS_ALL
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	resized.connect(queue_redraw)


func configure(node: Dictionary, is_terminal: bool, reduced: bool, committed: bool = false) -> void:
	node_id = str(node.get("id", ""))
	entry = str(node.get("kind", "")) == "entry"
	skill_id = ART.skill_id_for(node)
	skill = str(node.get("kind", "")) == "bridge" and not skill_id.is_empty()
	_skill_name = str(node.get("name", "")) if skill else ""
	major = entry or is_terminal or skill
	accent = ART.BLUE if entry else ART.topic_color(str(node.get("topic", "")))
	_glyph = ART.glyph_for(node)
	_reduced = reduced
	var rank := int(node.get("rank", 0))
	var code := str(node.get("unlock_code", ""))
	if rank > 0:
		state = State.LEARNED
	elif code.is_empty():
		state = State.AVAILABLE
	elif code in ["insufficient_points", "not_allowed"]:
		state = State.REACHABLE
	else:
		state = State.LOCKED
	var status := {State.LOCKED: "前置未满足", State.REACHABLE: "暂不可点亮", State.AVAILABLE: "可点亮", State.LEARNED: "已点亮"}
	tooltip_text = "%s · %s\n%s" % [str(node.get("name", "")), status[state], str(node.get("description", ""))]
	if reduced or state != State.LEARNED:
		_burst = 0.0
	elif committed:
		_burst = BURST_SECONDS
	queue_redraw()


func set_context(selected: bool, muted: bool, reduced: bool) -> void:
	_selected = selected
	_muted = muted
	_reduced = reduced
	if reduced:
		reset_motion()
	queue_redraw()


func reset_motion() -> void:
	_burst = 0.0
	_paint_scale = 1.0
	_topic_opacity = 0.46 if _muted and not (_selected or has_focus() or is_hovered()) else 1.0
	_emphasis = 1.0 if _selected or has_focus() or is_hovered() else 0.0
	queue_redraw()


func advance(delta: float, clock: float) -> void:
	var emphasis := 1.0 if _selected or has_focus() or is_hovered() else 0.0
	var factor := 1.0 if _reduced else (0.91 if is_pressed() else (1.10 if is_hovered() or has_focus() else (1.035 if _selected else 1.0)))
	var old_scale := _paint_scale
	var old_emphasis := _emphasis
	var old_burst := _burst
	var old_opacity := _topic_opacity
	var target_opacity := 0.46 if _muted and emphasis == 0.0 else 1.0
	_topic_opacity = target_opacity if _reduced else move_toward(_topic_opacity, target_opacity, delta * 4.5)
	_emphasis = emphasis if _reduced else move_toward(_emphasis, emphasis, delta * 8.0)
	_paint_scale = move_toward(_paint_scale, factor, delta * 1.7)
	_burst = maxf(0.0, _burst - delta)
	_clock = clock
	if state == State.AVAILABLE or _selected or old_burst > 0.0 or old_scale != _paint_scale or old_emphasis != _emphasis or old_opacity != _topic_opacity:
		queue_redraw()


func hit_radius() -> float:
	return maxf(1.0, minf(size.y * 0.5, size.x / sqrt(3.0)) - 2.0)


func get_hexagon() -> PackedVector2Array:
	# 保留旧接口名；返回实际可点击的轮廓，而不是随动画变化的外框。
	return ART.octagon(size * 0.5, hit_radius()) if skill else ART.hexagon(size * 0.5, hit_radius())


func _has_point(point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point, get_hexagon())


func get_visual_snapshot() -> Dictionary:
	return {"id": node_id, "state": state, "selected": _selected, "muted": _muted,
		"major": major, "entry": entry, "skill": skill, "skill_id": skill_id,
		"shape": "octagon" if skill else "hexagon", "radius": hit_radius(),
		"burst": _burst, "paint_scale": _paint_scale, "hit_radius": hit_radius(), "rect": get_rect()}


func _draw() -> void:
	var r := hit_radius() * _paint_scale
	if r < 5.0:
		return
	var at := size * 0.5
	var learned := state == State.LEARNED
	var available := state == State.AVAILABLE
	var reachable := state == State.REACHABLE
	var attention := _selected or has_focus() or is_hovered()
	var dim := _topic_opacity
	var pulse := 1.0 if _reduced else 0.80 + 0.20 * sin(_clock * 3.6)
	var hot := accent.lerp(Color.WHITE, 0.27 if learned or available else 0.14)
	var rim := ART.MUTED.lerp(accent, 0.24 if state == State.LOCKED else 0.78)
	if learned or available:
		rim = hot
	var strength := (1.60 if learned else (1.05 * pulse if available else (0.28 if reachable else 0.0)))
	strength = maxf(strength, _emphasis * (0.85 if state == State.LOCKED else 1.25)) * dim
	if _burst > 0.0:
		strength += 0.8 * _burst / BURST_SECONDS
	var poly := ART.octagon(at, r) if skill else ART.hexagon(at, r)
	var shell := poly.duplicate()
	shell.append(poly[0])
	if strength > 0.025:
		ART.glow(self, shell, accent, strength, 2.15 if major else 1.65)
	# Opaque-enough core keeps thin links out of the icon, without a rectangular mask.
	var interior := ART.DARK.lerp(accent, 0.26 if learned else (0.15 if available else (0.08 if reachable else 0.035)))
	interior = interior.lerp(accent, _emphasis * 0.09)
	draw_colored_polygon(poly, Color(interior.darkened(0.18 if dim < 1.0 else 0.0), 0.98))
	if learned or available or major:
		var inset := ART.octagon(at, r * 0.81) if skill else ART.hexagon(at, r * 0.81)
		draw_colored_polygon(inset, Color(interior.lerp(accent, 0.07 if learned else 0.025), 1.0))
		ART.outline(self, inset, Color(accent, (0.55 if learned else 0.26) * dim), 1.0)
	ART.outline(self, poly, Color(rim, (0.98 if learned or available else (0.88 if skill else 0.65)) * dim), 2.0 if major or learned else 1.25)
	if r >= 14.0:
		var a := poly[0]
		var facet := Color(rim.lerp(Color.WHITE, 0.25), (0.88 if learned or available else 0.38) * dim)
		if skill:
			draw_line(poly[0], poly[1], facet, 2.35, true)
			draw_line(poly[4], poly[5], facet, 2.35, true)
			ART.outline(self, ART.octagon(at, r + 4.0), Color(accent, (0.74 if learned or available else 0.40) * dim), 1.25)
		else:
			draw_polyline(PackedVector2Array([a.lerp(poly[5], 0.37), a, a.lerp(poly[1], 0.37)]), facet, 1.65, true)
			if major:
				ART.outline(self, ART.hexagon(at, r + 4.0), Color(accent, (0.64 if learned or available else 0.23) * dim), 1.0)
	var icon_ink := Color(hot if learned or available else ART.MUTED.lerp(accent, 0.30), (1.0 if learned or available else 0.83) * dim)
	if skill:
		var tone := ART.SKILL_GLYPH.color_for(skill_id)
		ART.SKILL_GLYPH.draw(self, at + Vector2(0.0, -2.0), r * 0.62, skill_id, Color(tone, (1.0 if learned or available else 0.72) * dim))
		var font := get_theme_default_font()
		draw_string(font, at + Vector2(-55.0, 58.0), _skill_name, HORIZONTAL_ALIGNMENT_CENTER, 110.0, 14, Color(ART.TEXT, (1.0 if attention or learned else 0.83) * dim))
	else:
		ART.glyph(self, at + Vector2(0.0, -r * 0.06), r * (0.60 if major else 0.56), _glyph, icon_ink)
	if state == State.LOCKED:
		var badge_at := at + Vector2(r * 0.55, r * 0.50)
		draw_circle(badge_at, maxf(5.0, r * 0.29), ART.DARK, true, -1.0, true)
		ART.lock(self, badge_at, maxf(4.5, r * 0.24), Color(ART.LABEL, 0.96 * dim))
	elif learned:
		ART.check_mark(self, at + Vector2(0, r * 0.73), maxf(2.8, r * 0.16), Color(hot, dim))
	elif available or reachable:
		ART.diamond(self, at + Vector2(0, r * 0.74), maxf(2.0, r * 0.115), Color(hot if available else rim, (0.95 if available else 0.65) * dim), false)
	if attention:
		var ring_radius := r + (5.0 if major else 3.8)
		var selected_ring := ART.octagon(at, ring_radius) if skill else ART.hexagon(at, ring_radius)
		var sides := selected_ring.size()
		for i in range(0, sides, 2):
			var p := selected_ring[i]
			draw_polyline(PackedVector2Array([p.lerp(selected_ring[(i + sides - 1) % sides], 0.27), p, p.lerp(selected_ring[(i + 1) % sides], 0.27)]), Color(hot, 0.96 if _selected else 0.72), 2.15 if _selected else 1.3, true)
	if _burst > 0.0 and not _reduced:
		var t := 1.0 - _burst / BURST_SECONDS
		var fade := pow(1.0 - t, 1.6)
		var reach := r + 5.0 + t * 21.0
		var flare := ART.octagon(at, reach) if skill else ART.hexagon(at, reach)
		flare.append(flare[0])
		ART.glow(self, flare, accent, fade * 1.65, 2.0)
		var inner_radius := r * (0.9 + t * 0.24)
		var inner := ART.octagon(at, inner_radius) if skill else ART.hexagon(at, inner_radius)
		ART.outline(self, inner, Color(Color.WHITE, fade * 0.68), 2.5 * fade + 0.5)
		for index in 9:
			var direction := Vector2.from_angle(float(index) * TAU / 9.0 + 0.18)
			var spark := at + direction * (r * 0.84 + 23.0 * t + float(index % 3) * 2.0)
			draw_line(spark - direction * (4.0 + 3.0 * fade), spark, Color(hot, fade * 0.9), 1.2 + fade, true)
			if index % 3 == 0:
				ART.diamond(self, spark, 1.5 + fade, Color(Color.WHITE, fade))
