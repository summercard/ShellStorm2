extends RefCounted
## 角色天赋页的共用矢量绘制；由调用方在 CanvasItem 的绘制回调内调用。

const SKILL_GLYPH := preload("res://src/special_items/ui/CharacterSkillGlyph.gd")
const GOLD := Color("#ffb348")
const VIOLET := Color("#b28aff")
const CYAN := Color("#42e5f4")
const BLUE := Color("#68b6ff")
const MUTED := Color("#62768a")
const DARK := Color("#081526")
const TEXT := Color("#e4f5ff")
const LABEL := Color("#9bb2c8")

# 目录效果与界面快照的 glyph 字段使用同一组图形，不以名称或说明匹配。
const _EFFECT_GLYPHS := {
	"max_hp": "heart", "healing": "heal", "incoming_guard": "shield",
	"front_guard": "shield", "low_hp_guard": "shield", "repeat_guard": "shield",
	"repeat_recoil": "brace", "entry_guard": "brace", "emergency_guard": "charged_shield",
	"dash_guard": "charged_shield",
	"move": "boot", "low_hp_move": "boot", "recovery_move": "boot", "load_relief": "load",
	"dash_exit_move": "dash", "dash_lateral": "dash", "dash_cycle": "cycle",
	"reverse_move": "return", "retreat_move": "return", "turn_move": "turn", "dash_turn": "turn",
	"landing": "land", "lit_move": "lit_move",
	"light_start": "lamp", "light_restart": "power", "light_drain": "bolt",
	"light_capacity": "battery", "low_light_drain": "low_battery", "critical_drain": "low_battery",
	"stationary_drain": "power", "light_eta": "timer", "battery_forecast": "timer",
	"battery_warning": "warning", "battery_receipt": "charge", "battery_inspect": "scan",
	"patrol_drain": "beam", "dim_stabilizer": "beam",
}
const _CATALOG_GLYPHS := {
	"自检": "root", "生命": "heart", "治疗": "heal", "护甲": "shield", "正面": "shield",
	"低血": "shield", "连击": "shield", "抗推": "brace", "入场": "brace",
	"应变": "charged_shield", "冲护": "charged_shield",
	"移速": "boot", "应急": "boot", "恢复": "boot", "负重": "load",
	"冲出": "dash", "侧冲": "dash", "循环": "cycle", "折返": "return", "后撤": "return",
	"急转": "turn", "冲转": "turn", "着地": "land", "照明": "lit_move",
	"启灯": "lamp", "重启": "power", "节能": "bolt", "容量": "battery",
	"低电": "low_battery", "临界": "low_battery", "站定": "power", "计时": "timer", "预测": "timer",
	"警示": "warning", "回执": "charge", "检测": "scan", "巡航": "beam", "稳光": "beam",
}


static func topic_color(topic: String) -> Color:
	match topic:
		"生存":
			return GOLD
		"机动":
			return VIOLET
		"照明续航":
			return CYAN
	return BLUE


static func hexagon(center: Vector2, radius: float) -> PackedVector2Array:
	var half := radius * 0.5
	var span := radius * 0.8660254038
	return PackedVector2Array([
		center + Vector2(0.0, -radius), center + Vector2(span, -half),
		center + Vector2(span, half), center + Vector2(0.0, radius),
		center + Vector2(-span, half), center + Vector2(-span, -half),
	])


static func octagon(center: Vector2, radius: float) -> PackedVector2Array:
	var inset := radius * 0.4142135624
	return PackedVector2Array([
		center + Vector2(-inset, -radius), center + Vector2(inset, -radius),
		center + Vector2(radius, -inset), center + Vector2(radius, inset),
		center + Vector2(inset, radius), center + Vector2(-inset, radius),
		center + Vector2(-radius, inset), center + Vector2(-radius, -inset),
	])


static func cut_rect(rect: Rect2, cut: float) -> PackedVector2Array:
	var box := rect.abs()
	if not box.has_area():
		return PackedVector2Array()
	var start := box.position
	var end := box.end
	var bevel := clampf(cut, 0.0, minf(box.size.x, box.size.y) * 0.5)
	var points := PackedVector2Array()
	for vertex: Vector2 in [
		Vector2(start.x + bevel, start.y), Vector2(end.x - bevel, start.y),
		Vector2(end.x, start.y + bevel), Vector2(end.x, end.y - bevel),
		Vector2(end.x - bevel, end.y), Vector2(start.x + bevel, end.y),
		Vector2(start.x, end.y - bevel), Vector2(start.x, start.y + bevel),
	]:
		if points.is_empty() or points[-1] != vertex:
			points.append(vertex)
	if points[-1] == points[0]:
		points.remove_at(points.size() - 1)
	return points


static func outline(c: CanvasItem, poly: PackedVector2Array, ink: Color, width: float = 1.0) -> void:
	if poly.size() < 3 or ink.a <= 0.0 or width <= 0.0:
		return
	var path := poly.duplicate()
	if path[-1] != path[0]:
		path.append(path[0])
	c.draw_polyline(path, ink, width, true)


static func glow(c: CanvasItem, points: PackedVector2Array, ink: Color, strength: float = 1.0, width: float = 1.6) -> void:
	if points.size() < 2 or strength <= 0.0 or ink.a <= 0.0 or width <= 0.0:
		return
	# Four feathered bands give the energized paths a soft halo without relying
	# on the world's bloom settings or overexposing the whole interface.
	c.draw_polyline(points, _fade(ink, strength * 0.045), width * 9.0, true)
	c.draw_polyline(points, _fade(ink, strength * 0.105), width * 5.5, true)
	c.draw_polyline(points, _fade(ink, strength * 0.27), width * 2.8, true)
	c.draw_polyline(points, _fade(ink, strength * 0.65), width * 1.55, true)
	var hot := Color(ink.lerp(TEXT, 0.34), ink.a)
	c.draw_polyline(points, _fade(hot, strength * 0.96), width, true)


static func plate(c: CanvasItem, rect: Rect2, ink: Color, fill: Color, cut: float = 10.0, strength: float = 1.0) -> void:
	var box := rect.abs()
	var short_side := minf(box.size.x, box.size.y)
	var bevel := clampf(cut, 0.0, short_side * 0.5)
	var poly := cut_rect(box, bevel)
	if poly.is_empty():
		return
	c.draw_colored_polygon(poly, fill)
	if short_side < 6.0 or strength <= 0.0 or ink.a <= 0.0:
		return
	var rim := poly.duplicate()
	rim.append(poly[0])
	glow(c, rim, ink, strength * 0.72, 1.15)
	outline(c, cut_rect(box.grow(-3.0), maxf(1.0, bevel - 2.0)), _fade(ink, strength * 0.12), 0.8)

	# 两条对角高光与轮廓共线，短刻线留在板内，不用矩形背板补角。
	var arm := minf(clampf(bevel * 1.7, 8.0, 26.0), maxf(0.0, short_side * 0.5 - bevel))
	var start := box.position
	var end := box.end
	var corner := PackedVector2Array()
	if arm > 0.0:
		corner.append(Vector2(0.0, bevel + arm))
	corner.append(Vector2(0.0, bevel))
	if bevel > 0.0:
		corner.append(Vector2(bevel, 0.0))
	if arm > 0.0:
		corner.append(Vector2(bevel + arm, 0.0))
	var top_left := PackedVector2Array()
	var bottom_right := PackedVector2Array()
	for point: Vector2 in corner:
		top_left.append(start + point)
		bottom_right.append(end - point)
	glow(c, top_left, ink, strength * 1.10, 1.65)
	glow(c, bottom_right, ink, strength * 0.95, 1.45)

	var inset := 4.0
	var tick_from := bevel + 2.0
	var tick_length := minf(18.0, box.size.x - tick_from * 2.0)
	if box.size.y >= 12.0 and tick_length >= 4.0:
		var left := start + Vector2(tick_from, inset)
		var right := end - Vector2(tick_from, inset)
		c.draw_line(left, left + Vector2(tick_length, 0.0), _fade(ink, strength * 0.35), 1.0, true)
		c.draw_line(right, right - Vector2(tick_length, 0.0), _fade(ink, strength * 0.24), 1.0, true)


static func skill_id_for(node: Dictionary) -> String:
	var preview: Variant = node.get("skill_preview", {})
	if preview is Dictionary and not str(preview.get("skill_id", "")).is_empty():
		return str(preview.skill_id)
	for effect: Variant in node.get("effects", []):
		if effect is Dictionary and str(effect.get("effect_type", "")) == "special_skill_unlock":
			return str((effect.get("params", {}) as Dictionary).get("skill_id", ""))
	return ""


static func skill_name_for(node: Dictionary) -> String:
	var preview: Dictionary = node.get("skill_preview", {})
	return str(preview.get("name", node.get("name", "主动技能")))


static func node_glyph(c: CanvasItem, at: Vector2, radius: float, node: Dictionary, ink: Color) -> void:
	var skill_id := skill_id_for(node)
	if SKILL_GLYPH.contains(skill_id):
		SKILL_GLYPH.draw(c, at, radius, skill_id, ink)
	else:
		glyph(c, at, radius, glyph_for(node), ink)


static func glyph_for(node: Dictionary) -> String:
	var node_kind := str(node.get("kind", node.get("type", "")))
	if node_kind == "root" or node_kind == "entry":
		return "root"
	var effects: Variant = node.get("effects", [])
	if effects is Array:
		for effect: Variant in effects:
			if effect is Dictionary:
				var effect_type := str(effect.get("effect_type", ""))
				if _EFFECT_GLYPHS.has(effect_type):
					return str(_EFFECT_GLYPHS[effect_type])
	var authored := str(node.get("glyph", ""))
	if _CATALOG_GLYPHS.has(authored):
		return str(_CATALOG_GLYPHS[authored])
	match str(node.get("topic", "")):
		"生存":
			return "shield"
		"机动":
			return "dash"
		"照明续航":
			return "lamp"
	return "root"


static func glyph(c: CanvasItem, center: Vector2, radius: float, kind: String, ink: Color) -> void:
	if radius <= 0.0 or ink.a <= 0.0:
		return
	var w := _glyph_width(radius)
	match kind:
		"heart":
			_fill(c, center, radius, ink, [
				0.0, 0.74, -0.76, -0.04, -0.76, -0.38, -0.52, -0.62, -0.25, -0.62,
				0.0, -0.40, 0.25, -0.62, 0.52, -0.62, 0.76, -0.38, 0.76, -0.04,
			])
		"heal":
			_fill(c, center, radius, ink, [
				-0.23, -0.72, 0.23, -0.72, 0.23, -0.23, 0.72, -0.23, 0.72, 0.23, 0.23, 0.23,
				0.23, 0.72, -0.23, 0.72, -0.23, 0.23, -0.72, 0.23, -0.72, -0.23, -0.23, -0.23,
			])
		"shield", "charged_shield", "brace":
			var shield_center := center - Vector2(radius * 0.21, 0.0) if kind == "brace" else center
			var shield_size := radius * 0.78 if kind == "brace" else radius
			var hull := _points(shield_center, shield_size, [
				0.0, -0.77, 0.67, -0.49, 0.62, 0.16, 0.38, 0.51, 0.0, 0.76,
				-0.38, 0.51, -0.62, 0.16, -0.67, -0.49,
			])
			c.draw_colored_polygon(hull, _fade(ink, 0.20))
			outline(c, hull, ink, w)
			if kind == "charged_shield":
				_bolt(c, center, radius * 0.48, ink)
			elif kind == "brace":
				_path(c, center, radius, ink, w, [0.64, -0.53, 0.80, -0.36, 0.80, 0.29, 0.62, 0.49])
			else:
				_path(c, center, radius, ink, w, [-0.33, -0.18, 0.0, 0.11, 0.33, -0.18])
		"boot":
			_fill(c, center, radius, ink, [
				-0.51, -0.70, 0.03, -0.70, 0.13, -0.04, 0.64, 0.16, 0.74, 0.40,
				0.57, 0.58, -0.48, 0.58, -0.70, 0.41, -0.60, 0.04,
			])
			_path(c, center, radius, _fade(ink, 0.66), w, [-0.51, 0.80, 0.53, 0.80])
		"load":
			outline(c, _points(center, radius, [-0.29, -0.37, -0.29, -0.67, 0.29, -0.67, 0.29, -0.37]), ink, w)
			var weight := _points(center, radius, [-0.46, -0.32, 0.46, -0.32, 0.72, 0.64, -0.72, 0.64])
			c.draw_colored_polygon(weight, _fade(ink, 0.24))
			outline(c, weight, ink, w)
		"dash":
			_fill(c, center, radius, ink, [-0.12, -0.68, 0.23, -0.68, 0.81, 0.0, 0.23, 0.68, -0.12, 0.68, 0.43, 0.0])
			_path(c, center, radius, ink, w, [-0.76, -0.42, -0.43, -0.42, -0.08, 0.0, -0.43, 0.42, -0.76, 0.42])
		"cycle", "power":
			if kind == "cycle":
				c.draw_arc(center, radius * 0.61, -0.09, TAU - 0.94, 24, ink, w, true)
				_fill(c, center, radius, ink, [0.13, -0.78, 0.70, -0.69, 0.57, -0.19])
				diamond(c, center, radius * 0.21, ink)
			else:
				c.draw_arc(center, radius * 0.62, -0.88, PI + 0.88, 24, ink, w, true)
				_path(c, center, radius, ink, w, [0.0, -0.78, 0.0, 0.08])
		"return", "turn":
			if kind == "return":
				_path(c, center, radius, ink, w, [-0.46, -0.53, 0.46, -0.53, 0.71, -0.26, 0.71, 0.19, 0.46, 0.45, -0.37, 0.45])
				_fill(c, center, radius, ink, [-0.80, 0.45, -0.18, 0.07, -0.18, 0.83])
			else:
				_path(c, center, radius, ink, w, [-0.70, 0.61, -0.35, 0.61, 0.37, -0.10, 0.37, -0.37])
				_fill(c, center, radius, ink, [0.37, -0.80, 0.79, -0.27, -0.05, -0.27])
		"land":
			_path(c, center, radius, ink, w, [0.0, -0.76, 0.0, 0.24])
			_fill(c, center, radius, ink, [-0.47, -0.03, 0.47, -0.03, 0.0, 0.43])
			_path(c, center, radius, ink, w, [-0.74, 0.54, -0.48, 0.72, 0.48, 0.72, 0.74, 0.54])
		"lamp", "beam", "lit_move":
			var lamp := _points(center, radius, [-0.76, -0.24, -0.35, -0.24, -0.04, -0.46, -0.04, 0.46, -0.35, 0.24, -0.76, 0.24])
			c.draw_colored_polygon(lamp, _fade(ink, 0.53))
			outline(c, lamp, ink, w)
			if kind == "beam":
				_fill(c, center, radius, _fade(ink, 0.82), [0.17, -0.16, 0.80, -0.28, 0.80, 0.28, 0.17, 0.16])
			elif kind == "lit_move":
				_path(c, center, radius, ink, w, [0.32, -0.43, 0.76, 0.0, 0.32, 0.43])
			else:
				_path(c, center, radius, ink, w, [0.23, -0.32, 0.68, -0.57])
				_path(c, center, radius, ink, w, [0.29, 0.0, 0.80, 0.0])
				_path(c, center, radius, ink, w, [0.23, 0.32, 0.68, 0.57])
		"bolt":
			_bolt(c, center, radius, ink)
		"battery", "low_battery", "charge":
			outline(c, _points(center, radius, [-0.75, -0.42, 0.54, -0.42, 0.54, 0.42, -0.75, 0.42]), ink, w)
			_path(c, center, radius, ink, w, [0.75, -0.19, 0.75, 0.19])
			if kind == "charge":
				_bolt(c, center - Vector2(radius * 0.11, 0.0), radius * 0.39, ink)
			else:
				var level := -0.30 if kind == "low_battery" else 0.31
				_fill(c, center, radius, ink, [-0.54, -0.19, level, -0.19, level, 0.19, -0.54, 0.19])
		"timer":
			var clock_center := center + Vector2(0.0, radius * 0.11)
			c.draw_arc(clock_center, radius * 0.58, 0.0, TAU, 28, ink, w, true)
			_path(c, center, radius, ink, w, [-0.22, -0.77, 0.22, -0.77])
			_path(c, clock_center, radius, ink, w, [0.0, -0.32, 0.0, 0.01, 0.24, 0.16])
		"warning":
			outline(c, _points(center, radius, [0.0, -0.77, 0.80, 0.63, -0.80, 0.63]), ink, w)
			_path(c, center, radius, ink, w, [0.0, -0.29, 0.0, 0.06])
			c.draw_circle(center + Vector2(0.0, radius * 0.34), w * 0.48, ink, true, -1.0, true)
		"scan":
			for direction: Vector2 in [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]:
				var corner := center + direction * radius * 0.68
				var tips := PackedVector2Array([
					corner - Vector2(direction.x, 0.0) * radius * 0.32,
					corner, corner - Vector2(0.0, direction.y) * radius * 0.32,
				])
				c.draw_polyline(tips, ink, w, true)
			diamond(c, center, radius * 0.29, ink)
		_:
			outline(c, hexagon(center, radius * 0.62), ink, w)
			diamond(c, center, radius * 0.30, ink)
			_path(c, center, radius, ink, w, [0.0, -0.85, 0.0, -0.64])
			_path(c, center, radius, ink, w, [0.0, 0.64, 0.0, 0.85])


static func lock(c: CanvasItem, center: Vector2, radius: float, ink: Color) -> void:
	if radius <= 0.0 or ink.a <= 0.0:
		return
	var w := _glyph_width(radius)
	var shackle := center + Vector2(0.0, -radius * 0.29)
	c.draw_arc(shackle, radius * 0.34, PI, TAU, 14, ink, w, true)
	c.draw_line(shackle + Vector2(-radius * 0.34, 0.0), center + Vector2(-radius * 0.34, -radius * 0.09), ink, w, true)
	c.draw_line(shackle + Vector2(radius * 0.34, 0.0), center + Vector2(radius * 0.34, -radius * 0.09), ink, w, true)
	var body := cut_rect(Rect2(center + Vector2(-0.59, -0.09) * radius, Vector2(1.18, 0.81) * radius), radius * 0.13)
	c.draw_colored_polygon(body, _fade(ink, 0.25))
	outline(c, body, ink, w)
	c.draw_circle(center + Vector2(0.0, radius * 0.27), maxf(0.62, radius * 0.096), ink, true, -1.0, true)


static func check_mark(c: CanvasItem, center: Vector2, radius: float, ink: Color) -> void:
	if radius <= 0.0 or ink.a <= 0.0:
		return
	_path(c, center, radius, ink, _glyph_width(radius) * 1.22, [-0.69, 0.01, -0.25, 0.47, 0.72, -0.53])


static func diamond(c: CanvasItem, center: Vector2, radius: float, ink: Color, filled: bool = true) -> void:
	if radius <= 0.0 or ink.a <= 0.0:
		return
	var contour := _points(center, radius, [0.0, -1.0, 1.0, 0.0, 0.0, 1.0, -1.0, 0.0])
	if filled:
		c.draw_colored_polygon(contour, ink)
	outline(c, contour, ink, 0.8 if filled else _glyph_width(radius))


static func _fade(ink: Color, factor: float) -> Color:
	return Color(ink, clampf(ink.a * factor, 0.0, 1.0))


static func _glyph_width(radius: float) -> float:
	return clampf(radius * 0.15, 1.05, 3.4)


static func _points(center: Vector2, radius: float, xy: Array[float]) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in range(0, xy.size(), 2):
		points.append(center + Vector2(xy[i], xy[i + 1]) * radius)
	return points


static func _path(c: CanvasItem, center: Vector2, radius: float, ink: Color, width: float, xy: Array[float]) -> void:
	c.draw_polyline(_points(center, radius, xy), ink, width, true)


static func _fill(c: CanvasItem, center: Vector2, radius: float, ink: Color, xy: Array[float]) -> void:
	var shape := _points(center, radius, xy)
	c.draw_colored_polygon(shape, ink)
	outline(c, shape, ink, 0.8)


static func _bolt(c: CanvasItem, center: Vector2, radius: float, ink: Color) -> void:
	_fill(c, center, radius, ink, [-0.07, -0.81, 0.45, -0.81, 0.14, -0.11, 0.55, -0.11, -0.17, 0.82, -0.02, 0.20, -0.48, 0.20])
