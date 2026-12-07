extends Control
## Shared HUD presentation of the read-only character growth projection.

signal closed
signal unlock_requested(talent_id: String, rank: int, revision: int)

const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
const ACTIVE := Color("#83deb4")
const AVAILABLE := Color("#71cafa")
const LOCKED := Color("#747f8b")

var _snapshot := {}
var _nodes := {}
var _buttons := {}
var _selected := ""
var _graph: Control
var _panel: Panel
var _overview: Label
var _title: Label
var _details: Label
var _message: Label
var _unlock: Button
var _close: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color(0.02, 0.038, 0.055, 0.88)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = Panel.new()
	add_child(_panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#10202b")
	style.border_color = Color("#365163")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	_title = _label("角色天赋", 28, _panel)
	_overview = _label("", 16, _panel)
	_graph = Control.new()
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_graph)
	_graph.draw.connect(_draw_edges)
	_details = _label("", 17, _panel)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message = _label("", 14, _panel)
	_unlock = Button.new()
	_unlock.text = "点亮天赋"
	_unlock.pressed.connect(_request_unlock)
	_panel.add_child(_unlock)
	_close = Button.new()
	_close.text = "关闭  M"
	_close.pressed.connect(func(): closed.emit())
	_panel.add_child(_close)
	resized.connect(_layout)
	_layout()


func set_view(snapshot: Dictionary) -> void:
	_snapshot = snapshot
	_overview.text = "Lv.%d   %s   可用天赋点 %d   本局待结算经验 %d" % [
		int(snapshot.get("level", 1)),
		"满级" if snapshot.get("at_cap", false) else "%d / %d XP" % [snapshot.get("xp_into_level", 0), snapshot.get("xp_to_next", 0)],
		int(snapshot.get("available_points", 0)), int(snapshot.get("pending_xp", 0)),
	]
	for button: Button in _buttons.values():
		_graph.remove_child(button)
		button.queue_free()
	_nodes.clear()
	_buttons.clear()
	for node: Dictionary in snapshot.get("nodes", []):
		var id: String = node.id
		_nodes[id] = node
		var button := TOTEM.HexButton.new()
		button.name = id
		_graph.add_child(button)
		var totem := TOTEM.new()
		button.add_child(totem)
		totem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var ink := ACTIVE if int(node.rank) > 0 else AVAILABLE if str(node.unlock_code).is_empty() else LOCKED
		totem.set_mark(str(node.get("glyph", node.topic)), ink, ink == LOCKED, ink == ACTIVE)
		totem.set_accent(ink)
		button.hit_shape = totem.get_hexagon
		button.tooltip_text = node.name
		button.pressed.connect(_select.bind(id))
		button.focus_entered.connect(_select.bind(id))
		_buttons[id] = button
	_layout()
	_select(_selected)


func show_message(message: String) -> void:
	_message.text = message


func focus_close() -> void:
	_close.grab_focus()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("toggle_character_talents"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _select(id: String) -> void:
	_selected = id
	var node: Dictionary = _nodes.get(id, {})
	_unlock.disabled = node.is_empty() or not str(node.unlock_code).is_empty() or int(node.rank) > 0
	if node.is_empty():
		_details.text = "选择一个六边形查看天赋效果"
		_message.text = "" if _snapshot.get("can_allocate", false) else "回到 99F 基地后可加点"
		return
	_details.text = "%s  ·  %s" % [node.name, node.description]
	var missing: Dictionary = node.get("missing_prerequisites", {})
	if int(node.rank) > 0:
		_message.text = "已点亮"
	elif not missing.is_empty():
		var names := PackedStringArray()
		for prerequisite: String in missing.get("all", []) + missing.get("any", []):
			names.append(str((_nodes.get(prerequisite, {}) as Dictionary).get("name", prerequisite)))
		_message.text = "前置天赋  %s" % " / ".join(names)
	elif node.unlock_code == "not_allowed":
		_message.text = "回到 99F 基地后可加点"
	elif node.unlock_code == "insufficient_points":
		_message.text = "天赋点不足"
	else:
		_message.text = "消耗 %d 天赋点" % int(node.cost)


func _request_unlock() -> void:
	if not _unlock.disabled:
		unlock_requested.emit(_selected, int(_nodes[_selected].rank), int(_snapshot.progression_revision))


func _layout() -> void:
	if _panel == null:
		return
	_panel.size = Vector2(minf(size.x - 48.0, 1160.0), minf(size.y - 40.0, 810.0))
	_panel.position = (size - _panel.size) * 0.5
	var frame := _panel.size
	_title.position = Vector2(28, 20)
	_overview.position = Vector2(30, 64)
	_close.position = Vector2(frame.x - 120, 26)
	_close.size = Vector2(92, 34)
	_graph.position = Vector2(24, 100)
	_graph.size = frame - Vector2(48, 196)
	_details.position = Vector2(28, frame.y - 81)
	_details.size = Vector2(frame.x - 200, 44)
	_message.position = Vector2(28, frame.y - 33)
	_unlock.position = Vector2(frame.x - 156, frame.y - 66)
	_unlock.size = Vector2(126, 40)
	var points := {}
	var bounds := Rect2()
	for id: String in _nodes:
		var node: Dictionary = _nodes[id]
		var at := Vector2(sqrt(3.0) * (float(node.q) + 0.5 * float(node.r)), 1.5 * float(node.r))
		bounds = Rect2(at, Vector2.ZERO) if points.is_empty() else bounds.expand(at)
		points[id] = at
	var scale_factor := minf(45.0, minf(
		_graph.size.x / (bounds.size.x + 2.6), _graph.size.y / (bounds.size.y + 2.6)))
	for id: String in points:
		var button: Button = _buttons[id]
		button.size = Vector2.ONE * scale_factor * 1.50
		button.position = _graph.size * 0.5 + ((points[id] as Vector2) - bounds.get_center()) * scale_factor - button.size * 0.5
	_graph.queue_redraw()


func _draw_edges() -> void:
	for id: String in _nodes:
		var node: Dictionary = _nodes[id]
		var button: Button = _buttons[id]
		for target: String in node.requires_all + node.requires_any:
			var previous: Button = _buttons.get(target)
			if previous != null:
				var ink := Color(ACTIVE, 0.65) if int(node.rank) > 0 and int(_nodes[target].rank) > 0 else Color("#415363")
				_graph.draw_line(button.position + button.size * 0.5, previous.position + previous.size * 0.5, ink, 1.5, true)


func _label(contents: String, font_size: int, parent: Control) -> Label:
	var label := Label.new()
	label.text = contents
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#e0eef4"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
