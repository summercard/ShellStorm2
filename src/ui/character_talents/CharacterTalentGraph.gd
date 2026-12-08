extends Control
## Layout and light traces of the character projection. Edges come exclusively
## from the snapshot; coordinates, topics and highlights never authorize a rank.

signal selected(talent_id: String)
const ART := preload("res://src/ui/character_talents/CharacterTalentArt.gd")
const HEX := preload("res://src/ui/character_talents/CharacterTalentHex.gd")
const EDGE_SECONDS := 1.12
const ROW_STEP := 86.0
const TOP := 51.0
const BOTTOM := 57.0

var _nodes: Dictionary = {}
var _topology: Dictionary = {}
var _buttons: Dictionary = {}
var _depths: Dictionary = {}
var _ordered: Array[String] = []
var _edges: Array[Dictionary] = []
var _terminals: Dictionary = {}
var _selected := ""
var _hovered := ""
var _topic := ""
var _topic_alpha: Dictionary = {}
var _reduced := false
var _clock := 0.0
var _edge_burst := 0.0
var _burst_id := ""
var _max_depth := 0
var _max_row := 0
var _rows: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)


func get_buttons() -> Dictionary:
	return _buttons.duplicate()


func get_order() -> Array[String]:
	return _ordered.duplicate()


func set_nodes(nodes: Dictionary, reduced: bool, committed_id: String = "") -> void:
	# Rank/permission changes must not reassign any geometry or focus target.
	var next_topology := {}
	for id: String in nodes:
		var node: Dictionary = nodes[id]
		next_topology[id] = [node.get("q"), node.get("r"), node.get("kind"),
			node.get("requires_all", []).duplicate(), node.get("requires_any", []).duplicate(), ART.skill_id_for(node)]
	var topology_changed := next_topology != _topology
	_nodes = nodes.duplicate(true)
	_reduced = reduced
	if topology_changed:
		_topology = next_topology
		_build_topology()
	for id: String in _buttons.keys():
		if not _nodes.has(id):
			var old: Button = _buttons[id]
			remove_child(old)
			old.queue_free()
			_buttons.erase(id)
	for id: String in _ordered:
		if not _buttons.has(id):
			var button := HEX.new()
			button.name = id
			add_child(button)
			button.pressed.connect(_select_node.bind(id))
			button.focus_entered.connect(_select_node.bind(id))
			button.mouse_entered.connect(_hover.bind(id, true))
			button.mouse_exited.connect(_hover.bind(id, false))
			_buttons[id] = button
		var badge: HEX = _buttons[id]
		badge.configure(_nodes[id], _terminals.has(id), reduced, id == committed_id)
	if reduced:
		reset_motion()
	elif not committed_id.is_empty():
		_burst_id = committed_id
		_edge_burst = EDGE_SECONDS
	set_context(_selected, _topic, reduced)
	if topology_changed:
		custom_minimum_size.y = TOP + _max_row * ROW_STEP + BOTTOM
		_layout()


func set_context(id: String, topic: String, reduced: bool) -> void:
	_selected = id
	_topic = topic
	_reduced = reduced
	for key: String in ["生存", "机动", "照明续航"]:
		if reduced or not _topic_alpha.has(key):
			_topic_alpha[key] = 0.42 if not topic.is_empty() and key != topic else 1.0
	for talent_id: String in _buttons:
		var badge: HEX = _buttons[talent_id]
		badge.set_context(talent_id == id, not topic.is_empty() and str(_nodes[talent_id].topic) != topic, reduced)
	queue_redraw()


func _select_node(id: String) -> void:
	selected.emit(id)


func _hover(id: String, active: bool) -> void:
	if active:
		_hovered = id
	elif _hovered == id:
		_hovered = ""
	queue_redraw()


func reset_motion() -> void:
	_edge_burst = 0.0
	_burst_id = ""
	_hovered = ""
	_clock = 0.0
	_topic_alpha.clear()
	for key: String in ["生存", "机动", "照明续航"]:
		_topic_alpha[key] = 0.42 if not _topic.is_empty() and key != _topic else 1.0
	for badge: HEX in _buttons.values():
		badge.reset_motion()
	queue_redraw()


func advance(delta: float, clock: float) -> void:
	_clock = clock
	var before := _edge_burst
	_edge_burst = maxf(0.0, _edge_burst - delta)
	if _edge_burst == 0.0:
		_burst_id = ""
	for key: String in _topic_alpha:
		var target := 0.42 if not _topic.is_empty() and key != _topic else 1.0
		_topic_alpha[key] = target if _reduced else move_toward(float(_topic_alpha[key]), target, delta * 4.5)
	for badge: HEX in _buttons.values():
		badge.advance(delta, clock)
	if not _reduced or before != _edge_burst:
		queue_redraw()


func _build_topology() -> void:
	_depths.clear()
	_edges.clear()
	_terminals.clear()
	_ordered.clear()
	_max_depth = 0
	_max_row = 0
	_rows.clear()
	for id: String in _nodes:
		var node: Dictionary = _nodes[id]
		var row := maxi(0, roundi(float(node.get("r", 0)) * 0.5))
		_rows[id] = row
		_max_row = maxi(_max_row, row)
	var remaining: Array[String] = []
	for id: String in _nodes:
		remaining.append(id)
		_terminals[id] = true
	for id: String in _nodes:
		var node: Dictionary = _nodes[id]
		for kind: String in ["requires_all", "requires_any"]:
			for prerequisite: String in node.get(kind, []):
				if _nodes.has(prerequisite):
					_edges.append({"from": prerequisite, "to": id, "kind": kind, "points": PackedVector2Array()})
					_terminals.erase(prerequisite)
	# The validated catalog is a DAG. Longest prerequisite depth gives a top root
	# even when the original axial grid placed several prerequisites in one row.
	while not remaining.is_empty():
		var deferred: Array[String] = []
		for id: String in remaining:
			var node: Dictionary = _nodes[id]
			var depth := 0
			var ready := true
			for prerequisite: String in node.get("requires_all", []) + node.get("requires_any", []):
				if not _depths.has(prerequisite):
					ready = false
					break
				depth = maxi(depth, int(_depths[prerequisite]) + 1)
			if ready:
				_depths[id] = depth
				_max_depth = maxi(_max_depth, depth)
			else:
				deferred.append(id)
		if deferred.size() == remaining.size():
			# Keep malformed display data inspectable instead of hanging the UI.
			for id: String in deferred:
				_depths[id] = _max_depth + 1
			_max_depth += 1
			break
		remaining = deferred
	for id: String in _nodes:
		_ordered.append(id)
	_ordered.sort_custom(func(a: String, b: String) -> bool:
		if _rows[a] != _rows[b]:
			return int(_rows[a]) < int(_rows[b])
		var ax := _axial_x(_nodes[a])
		var bx := _axial_x(_nodes[b])
		return a < b if is_equal_approx(ax, bx) else ax < bx)


func _axial_x(node: Dictionary) -> float:
	return float(node.get("q", 0.0)) + float(node.get("r", 0.0)) * 0.5


func _layout() -> void:
	if _buttons.is_empty() or size.x < 40.0 or size.y < 40.0:
		queue_redraw()
		return
	var min_x := INF
	var max_x := -INF
	for node: Dictionary in _nodes.values():
		var axis := _axial_x(node)
		min_x = minf(min_x, axis)
		max_x = maxf(max_x, axis)
	var axis_extent := maxf(1.0, max_x - min_x)
	# 目录坐标决定分路与行距，前置深度只保留给调试快照。
	var step := minf(100.0, maxf(3.0, size.x - 152.0) / axis_extent)
	var center_axis := (min_x + max_x) * 0.5
	for id: String in _ordered:
		var badge: HEX = _buttons[id]
		var r := 38.0 if badge.skill else (27.0 if badge.entry else 23.0)
		var center := Vector2(size.x * 0.5 + (_axial_x(_nodes[id]) - center_axis) * step, TOP + float(_rows[id]) * ROW_STEP)
		# Keep positions on the same design-pixel lattice; repeated Control size /
		# offset conversion must not make the click shape drift by float roundoff.
		badge.size = Vector2.ONE * roundf((r + 2.0) * 2.0)
		badge.position = (center - badge.size * 0.5).round()
	for edge: Dictionary in _edges:
		var origin: HEX = _buttons[edge.from]
		var target: HEX = _buttons[edge.to]
		var a := origin.position + origin.size * 0.5
		var b := target.position + target.size * 0.5
		var d := b - a
		if absf(d.x) < 1.0:
			edge.points = PackedVector2Array([a, b])
		else:
			# 折线在节点下绘制，走线不占用交互区域。
			edge.points = PackedVector2Array([a, a + d * Vector2(0.20, 0.45), b - d * Vector2(0.20, 0.45), b])
		var points: PackedVector2Array = edge.points
		edge.strokes = _dashed(points) if edge.kind == "requires_any" else [points]
		edge.min_y = minf(a.y, b.y) - 16.0
		edge.max_y = maxf(a.y, b.y) + 16.0
	queue_redraw()


func _dashed(points: PackedVector2Array) -> Array[PackedVector2Array]:
	var strokes: Array[PackedVector2Array] = []
	var stroke := PackedVector2Array([points[0]])
	var drawing := true
	var remaining := 7.0
	for i in range(1, points.size()):
		var from := points[i - 1]
		var length := from.distance_to(points[i])
		var traversed := 0.0
		while traversed < length - 0.001:
			var step := minf(length - traversed, remaining)
			traversed += step
			remaining -= step
			var at := from.lerp(points[i], traversed / length)
			if drawing:
				stroke.append(at)
			if remaining <= 0.001:
				if drawing:
					strokes.append(stroke)
					stroke = PackedVector2Array()
				else:
					stroke.append(at)
				drawing = not drawing
				remaining = 7.0 if drawing else 5.0
	if stroke.size() > 1:
		strokes.append(stroke)
	return strokes


func _rank(id: String) -> int:
	return int((_nodes.get(id, {}) as Dictionary).get("rank", 0))


func _glider(points: PackedVector2Array, ratio: float) -> Vector2:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	var left := clampf(ratio, 0.0, 1.0) * length
	for i in range(1, points.size()):
		var span := points[i - 1].distance_to(points[i])
		if left <= span:
			return points[i - 1].lerp(points[i], left / maxf(span, 0.001))
		left -= span
	return points[-1]


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	# Thin etched traces, row ticks and a translucent field leave the actual
	# room visible through the graph, like a projected tactical console.
	var field := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	draw_colored_polygon(ART.cut_rect(field, 16.0), Color(0.026, 0.075, 0.14, 0.48))
	for x in range(32, int(size.x - 10.0), 32):
		draw_line(Vector2(x, 12), Vector2(x, size.y - 12), Color(ART.BLUE, 0.023), 1.0)
	for y in range(24, int(size.y - 8.0), 24):
		draw_line(Vector2(10, y), Vector2(size.x - 10, y), Color(ART.BLUE, 0.035), 1.0)
	var font := get_theme_default_font()
	var scroll := get_parent() as ScrollContainer
	var first_y := float(scroll.scroll_vertical) if scroll != null else 0.0
	var last_y := first_y + (scroll.size.y if scroll != null else size.y)
	for row in range(_max_row + 1):
		var y := TOP + row * ROW_STEP
		if y < first_y - 12.0 or y > last_y + 12.0:
			continue
		draw_line(Vector2(43, y), Vector2(54, y), Color(ART.BLUE, 0.22), 1.0, true)
		for i in 3:
			draw_line(Vector2(11 + i * 4, y - 3), Vector2(8 + i * 4, y + 3), Color(ART.BLUE, 0.58 if row == 0 else 0.30), 1.3, true)
		draw_string(font, Vector2(23, y + 4), "%02d" % (row + 1), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(ART.LABEL, 0.68))
	# 同一条真实依赖在不同状态下沿用相同的实线或断线。
	for index in _edges.size():
		var edge: Dictionary = _edges[index]
		var points: PackedVector2Array = edge.points
		if points.size() < 2 or edge.max_y < first_y or edge.min_y > last_y:
			continue
		var from_id := str(edge.from)
		var to_id := str(edge.to)
		var ink := ART.topic_color(str(_nodes[to_id].topic))
		var topic_dim := float(_topic_alpha.get(str(_nodes[to_id].topic), 1.0))
		var lit := _rank(from_id) > 0 and _rank(to_id) > 0
		var connected := from_id == _selected or to_id == _selected or from_id == _hovered or to_id == _hovered
		var target_badge: HEX = _buttons[to_id]
		var frontier := _rank(from_id) > 0 and target_badge.state in [HEX.State.AVAILABLE, HEX.State.REACHABLE]
		var burst := _edge_burst > 0.0 and (from_id == _burst_id or to_id == _burst_id) and (lit or frontier)
		var age := 1.0 - _edge_burst / EDGE_SECONDS
		var pulse := sin(PI * clampf(age, 0.0, 1.0))
		for stroke: PackedVector2Array in edge.strokes:
			draw_polyline(stroke, Color(ART.MUTED.lerp(ink, 0.45), 0.20 + topic_dim * 0.31), 1.3, true)
			if burst and edge.kind == "requires_any":
				ART.glow(self, stroke, ink.lerp(Color.WHITE, 0.18), pulse * 1.5, 1.6)
			if lit:
				ART.glow(self, stroke, ink, 1.22 * topic_dim, 2.0)
			elif frontier:
				ART.glow(self, stroke, ink, (0.70 if target_badge.state == HEX.State.AVAILABLE else 0.35) * topic_dim, 1.45)
			elif connected:
				draw_polyline(stroke, Color(ink.lerp(ART.LABEL, 0.32), 0.66), 1.65, true)
		if lit and edge.kind == "requires_all" and not _reduced and topic_dim > 0.5:
			var t := fposmod(_clock * 0.34 + index * 0.137, 1.0)
			var bead := _glider(points, t)
			draw_circle(bead, 7.0, Color(ink, 0.11), true, -1.0, true)
			draw_circle(bead, 4.0, Color(ink, 0.24), true, -1.0, true)
			draw_circle(bead, 1.85, ink.lerp(Color.WHITE, 0.48), true, -1.0, true)
		if burst and edge.kind == "requires_all":
			var travel := clampf(age * 1.32, 0.0, 1.0)
			var start := _glider(points, maxf(0.0, travel - 0.22))
			var finish := _glider(points, travel)
			if start.distance_squared_to(finish) > 0.01:
				ART.glow(self, PackedVector2Array([start, finish]), ink.lerp(Color.WHITE, 0.18), pulse * 2.0, 2.35)
			ART.diamond(self, finish, 2.7, Color(Color.WHITE, pulse))
	# Open corner brackets frame the field without a heavy solid central panel.
	for side in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var corner := Vector2(4 if side.x > 0 else size.x - 4, 4 if side.y > 0 else size.y - 4)
		draw_polyline(PackedVector2Array([corner + Vector2(0, side.y * 22), corner + Vector2(0, side.y * 8), corner + Vector2(side.x * 8, 0), corner + Vector2(side.x * 24, 0)]), Color(ART.BLUE, 0.38), 1.4, true)


func get_visual_snapshot() -> Dictionary:
	var centers := {}
	var states := {}
	for id: String in _buttons:
		var badge: HEX = _buttons[id]
		centers[id] = badge.position + badge.size * 0.5
		states[id] = badge.get_visual_snapshot()
	var lit_edges := 0
	var frontier_edges := 0
	for edge: Dictionary in _edges:
		if _rank(edge.from) > 0 and _rank(edge.to) > 0:
			lit_edges += 1
		elif _rank(edge.from) > 0 and (_buttons[edge.to] as HEX).state in [HEX.State.AVAILABLE, HEX.State.REACHABLE]:
			frontier_edges += 1
	return {"nodes": states, "centers": centers, "depths": _depths.duplicate(),
		"rows": _rows.duplicate(), "row_step": ROW_STEP, "edges": _edges.size(),
		"lit_edges": lit_edges, "frontier_edges": frontier_edges, "burst_id": _burst_id,
		"burst": _edge_burst, "selected": _selected, "topic": _topic, "reduced": _reduced}
