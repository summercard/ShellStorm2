class_name WeaponAssemblyTreePanel
extends Control

## K 页只拥有显示生命周期；K / ESC 与玩家输入锁由宿主负责。
signal panel_shown()
signal panel_hidden()
signal talent_selected(slot: int, weapon_instance_id: String, node_id: String)
const TALENT_GRAPH := preload("res://src/ui/weapon_build/WeaponTalentGraph.gd")
const TRANSITION := preload("res://src/ui/weapon_build/WeaponHologramTransition.gd")
const TALENT_CONFIRM := preload("res://src/ui/weapon_build/FateIrreversibleConfirm.gd")
const BOARD_PATH := "res://assets/art/ui/weapon_build/weapon_build_board.tscn"
const PREVIEW_SLIDE := preload("res://src/ui/weapon_build/WeaponPreviewSlide.gd")
var _weapon_tree: WeaponAssemblyTree = null
var _owner: Node = null
var _weapon_owner: Node = null
var _identity_label: Label
var _fate_track_label: Label
var _is_visible := false
var _closing := false
var _transition_serial := 0
var _board: Control
var _graph: Control
var _required_choice := false
var _talent_confirmation: TALENT_CONFIRM
var _header: Label
var _hint: Label
var _close_button: Button
var _prev_button: Button
var _next_button: Button
var _slide: PREVIEW_SLIDE
var _layout_origin := Vector2.ZERO
var _animation: Tween
var _previous_focus: WeakRef

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta("ui_prism_exempt", true)
	_build_panel()
	_slide = PREVIEW_SLIDE.new(self, _apply_page_offset, _show_preview_slot)
	resized.connect(_layout)
	visible = false
	if is_instance_valid(_owner):
		_board.call("set_weapon_owner", _owner)
	else:
		_board.call("set_weapon_tree", _weapon_tree)
	_layout()

func _build_panel() -> void:
	_header = Label.new()
	_header.text = "枪械命运天赋"
	_header.add_theme_font_override("font", UIStyleFactory.make_prism_font(3))
	_header.add_theme_font_size_override("font_size", 23)
	_header.add_theme_color_override("font_color", UIPalette.PRISM_TEXT)
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_header)
	_hint = Label.new()
	_hint.text = "永久升级，不可拆卸    /    拖动枪身旋转 · 滚轮 / 拖动轨道 · 方向键聚焦"
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", UIPalette.PRISM_LABEL)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.clip_text = true
	add_child(_hint)
	_close_button = Button.new()
	_close_button.text = "收起"
	_close_button.add_theme_font_size_override("font_size", 15)
	UIStyleFactory.apply_prism_button(_close_button, "ghost", 0, 15, 1, "none")
	_close_button.pressed.connect(hide_panel)
	add_child(_close_button)
	_prev_button = _make_page_button("‹")
	_prev_button.name = "PreviewPreviousWeapon"
	_prev_button.pressed.connect(func() -> void: _shift_preview(-1))
	add_child(_prev_button)
	_next_button = _make_page_button("›")
	_next_button.name = "PreviewNextWeapon"
	_next_button.pressed.connect(func() -> void: _shift_preview(1))
	add_child(_next_button)
	var scene := load(BOARD_PATH) as PackedScene
	_board = scene.instantiate() as Control
	_board.name = "WeaponBuildBoard"
	add_child(_board)
	move_child(_board, _prev_button.get_index())
	_board.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_board.connect("presentation_changed", _on_presentation_changed)
	_graph = TALENT_GRAPH.new()
	_graph.name = "WeaponTalentGraph"
	add_child(_graph)
	move_child(_graph, _prev_button.get_index())
	_graph.hide()
	_graph.connect("selected", _on_talent_selected)
	# 保留旧探针可读 Label，不再把整棵树输出成文本表格。
	_identity_label = Label.new()
	_identity_label.name = "IdentityProbe"
	_identity_label.hide()
	add_child(_identity_label)
	_fate_track_label = Label.new()
	_fate_track_label.name = "FateTrackProbe"
	_fate_track_label.hide()
	add_child(_fate_track_label)

func _make_page_button(symbol: String) -> Button:
	var button := Button.new()
	button.text = symbol
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 28)
	UIStyleFactory.apply_prism_button(button, "ghost", 0, 26, 1, "none")
	return button

func set_layout_origin(origin: Vector2) -> void:
	_layout_origin = origin
	_apply_page_offset()

func _apply_page_offset() -> void:
	var offset := _slide.offset if _slide != null else 0.0
	var displacement := Vector2(offset * (get_viewport_rect().size.x + 8.0), 0.0)
	position = _layout_origin + displacement
	# 导航热区固定，鼠标连续点击不会追着翻页内容跑。
	_prev_button.position.x = 8.0 - displacement.x
	_next_button.position.x = maxf(0.0, size.x - 52.0) - displacement.x
	_close_button.position.x = maxf(0.0, size.x - 94.0) - displacement.x

func _layout() -> void:
	if _board == null:
		return
	_header.position = Vector2(18, 8)
	_header.size = Vector2(maxf(1, size.x - 130), 32)
	_close_button.position = Vector2(maxf(0, size.x - 94), 7)
	_close_button.size = Vector2(76, 32)
	_prev_button.position = Vector2(8, size.y * 0.50 - 24)
	_prev_button.size = Vector2(44, 48)
	_next_button.position = Vector2(maxf(0, size.x - 52), size.y * 0.50 - 24)
	_next_button.size = Vector2(44, 48)
	_hint.position = Vector2(18, size.y - 27)
	_hint.size = Vector2(maxf(1, size.x - 36), 22)
	_board.position = Vector2(0, 46)
	_board.size = Vector2(size.x, maxf(1, size.y - 79))
	_graph.position = Vector2(54, 52)
	_graph.size = Vector2(maxf(1, size.x - 108), maxf(1, size.y - 82))
	queue_redraw()

func _draw() -> void:
	if is_instance_valid(_graph) and _graph.visible:
		_draw_talent_frame()
		return
	var color := UIPalette.PRISM_LINE_SOFT
	for corner in [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]:
		var sx := 1.0 if corner.x == 0 else -1.0
		var sy := 1.0 if corner.y == 0 else -1.0
		draw_line(corner, corner + Vector2(sx * 24, 0), color, 2.0)
		draw_line(corner, corner + Vector2(0, sy * 18), color, 2.0)
	draw_line(Vector2(18, 42), Vector2(size.x - 18, 42), UIPalette.PRISM_LINE_FAINT)


func _draw_talent_frame() -> void:
	var frame := PackedVector2Array([Vector2(16, 2), Vector2(size.x - 16, 2), Vector2(size.x - 2, 16),
		Vector2(size.x - 2, size.y - 16), Vector2(size.x - 16, size.y - 2), Vector2(16, size.y - 2),
		Vector2(2, size.y - 16), Vector2(2, 16)])
	draw_colored_polygon(frame, Color("#091522"))
	frame.append(frame[0])
	draw_polyline(frame, Color(0.20, 0.62, 0.91, 0.11), 8.0, true)
	draw_polyline(frame, Color("#285f86"), 1.25, true)
	var strip := Color("#60b7e4")
	draw_line(Vector2(17, 2), Vector2(120, 2), strip, 2.0, true)
	draw_line(Vector2(size.x - 120, size.y - 2), Vector2(size.x - 17, size.y - 2), strip, 2.0, true)
	draw_line(Vector2(18, 43), Vector2(size.x - 18, 43), Color("#1f415b"), 1.0, true)

func toggle() -> void:
	if _is_visible and not _closing:
		hide_panel()
	else:
		show_panel()

func show_panel() -> void:
	if not is_node_ready():
		call_deferred("show_panel")
		return
	if _is_visible and not _closing:
		return
	_transition_serial += 1
	_closing = false
	_is_visible = true
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and not is_ancestor_of(focused):
		_previous_focus = weakref(focused)
	show()
	_board.call("clear_preview_item")
	refresh_from_owner()
	_animation = TRANSITION.open(self, _owner)
	_update_preview_buttons()
	_animation.finished.connect(_update_preview_buttons)
	if _required_choice:
		_graph.call("focus_choice")
	else:
		_close_button.grab_focus()
	panel_shown.emit()

func hide_panel() -> void:
	if is_instance_valid(_talent_confirmation):
		_talent_confirmation.cancel()
		return
	if _required_choice or not _is_visible or _closing or not is_node_ready():
		return
	_closing = true
	_slide.reset()
	_update_preview_buttons()
	_transition_serial += 1
	var serial := _transition_serial
	_animation = TRANSITION.close(self, _owner)
	_animation.finished.connect(func() -> void:
		if serial != _transition_serial:
			return
		_closing = false
		_is_visible = false
		if _previous_focus != null:
			var focused := _previous_focus.get_ref() as Control
			if is_instance_valid(focused) and focused.is_visible_in_tree():
				focused.grab_focus()
		_previous_focus = null
		panel_hidden.emit())

func set_weapon_tree(tree: WeaponAssemblyTree) -> void:
	_weapon_tree = tree
	if _board != null:
		if is_instance_valid(_owner):
			_board.call("refresh_from_owner")
		else:
			_board.call("set_weapon_tree", tree)

func set_weapon_owner(owner: Node) -> void:
	_owner = owner
	_weapon_owner = owner
	if _board != null:
		_board.call("set_weapon_owner", owner)

func get_build_board() -> Control:
	return _board

func refresh_from_owner() -> void:
	if _board != null:
		_board.call("refresh_from_owner")
	_update_preview_buttons()

func _weapon_item_for_slot(slot_index: int) -> Dictionary:
	if not is_instance_valid(_owner) or not _owner.has_method("get_equipped_weapon_item_for_slot"):
		return {}
	return _owner.call("get_equipped_weapon_item_for_slot", slot_index) as Dictionary

func _update_preview_buttons() -> void:
	var can_switch := (not _required_choice and not is_instance_valid(_talent_confirmation)
		and _is_visible and not _closing and not has_meta(TRANSITION.TWEEN_KEY)
		and not _weapon_item_for_slot(1 - _shown_slot()).is_empty())
	_prev_button.disabled = not can_switch
	_next_button.disabled = not can_switch

func _shown_slot() -> int:
	var slot := int(_board.call("get_preview_slot"))
	if slot >= 0:
		return slot
	return int(_owner.call("get_active_weapon_slot")) if is_instance_valid(_owner) and _owner.has_method("get_active_weapon_slot") else 0

func _shift_preview(direction: int) -> void:
	if _prev_button.disabled or not is_visible_in_tree():
		return
	var shown := _shown_slot()
	var target := 1 - (_slide.requested_slot if _slide.requested_slot >= 0 else shown)
	if not _weapon_item_for_slot(target).is_empty():
		_slide.request(target, shown, direction)

func _show_preview_slot(slot: int) -> void:
	var active := int(_owner.call("get_active_weapon_slot")) if is_instance_valid(_owner) and _owner.has_method("get_active_weapon_slot") else 0
	var item := _weapon_item_for_slot(slot)
	if slot == active or item.is_empty():
		_board.call("clear_preview_item")
	else:
		_board.call("set_preview_item", item, slot)
	_update_preview_buttons()

func _on_presentation_changed(snapshot: Dictionary) -> void:
	_weapon_tree = _board.get("_weapon_tree") as WeaponAssemblyTree
	if _graph != null:
		_update_talent_graph(snapshot)
	_identity_label.text = GameText.text("panel.identity_format", [snapshot.get("display_name", "未装备武器"), GameText.rarity_name(str(snapshot.get("rarity", "common"))), snapshot.get("instance_suffix", "------"), GameText.location_name(str(snapshot.get("owner_location", "")))])
	var labels: Array[String] = []
	for entry: Dictionary in snapshot.get("cards", []):
		labels.append("%02d %s" % [int(entry.get("slot_index", 0)), "已刻印" if bool(entry.get("occupied", false)) else "空"])
	_fate_track_label.text = GameText.text("panel.fate_track_format", [int(snapshot.get("used", 0)), int(snapshot.get("slot_count", 0)), " / ".join(labels)])


func set_required_choice(required: bool) -> void:
	_required_choice = required
	_close_button.disabled = required
	_update_preview_buttons()
	if required and _graph.visible:
		_graph.call("focus_choice")


func _update_talent_graph(snapshot: Dictionary) -> void:
	var item := _weapon_item_for_slot(_shown_slot())
	var graph_snapshot := snapshot.duplicate()
	graph_snapshot["slot_name"] = "主武器" if _shown_slot() == 0 else "副武器"
	var use_graph := WeaponTalentTree.supports(str(item.get("weapon_content_id", ""))) and item.get("fate_talent") != null
	_graph.visible = use_graph
	_board.visible = not use_graph
	_hint.visible = not use_graph
	_hint.text = "滚轮 / 拖动轨道 · 方向键聚焦"
	_prev_button.visible = not use_graph or not _weapon_item_for_slot(1 - _shown_slot()).is_empty()
	_next_button.visible = _prev_button.visible
	if use_graph:
		var state: Variant = item.get("fate_talent")
		graph_snapshot["display_name"] = item.get("name", "豌豆手枪")
		graph_snapshot["fate_talent"] = state if state is Dictionary else {}
		graph_snapshot["fate_upgrades"] = item.get("fate_upgrades", [])
		_graph.call("configure", graph_snapshot, item)
	queue_redraw()


func _on_talent_selected(node_id: String) -> void:
	if is_instance_valid(_talent_confirmation) or not is_visible_in_tree() or _closing:
		return
	if has_meta(TRANSITION.TWEEN_KEY) or (_slide != null and _slide.requested_slot >= 0):
		return
	var slot := _shown_slot()
	var item := _weapon_item_for_slot(slot)
	var instance_id := str(item.get("weapon_instance_id", ""))
	if instance_id.is_empty():
		return
	# The turret weapon is a reversible setting, not a route decision.
	if node_id.begins_with("turret:"):
		talent_selected.emit(slot, instance_id, node_id)
		return
	var state: Variant = item.get("fate_talent")
	if not state is Dictionary or node_id not in WeaponTalentTree.choices(state):
		return
	var info := WeaponTalentTree.form_info(node_id) if node_id in WeaponTalentTree.FORM_IDS else WeaponTalentTree.node_info(node_id)
	var confirm := TALENT_CONFIRM.new()
	_talent_confirmation = confirm
	confirm.name = "WeaponTalentConfirmation"
	confirm.message = "确认选择「%s」？\n点亮后无法更换。" % str(info.get("name", node_id))
	confirm.weapon_instance_id = instance_id
	confirm.accept_text = "确认"
	confirm.cancel_text = "取消"
	confirm.solid_surface = true
	_graph.call("set_inspection_suspended", true)
	_update_preview_buttons()
	confirm.completed.connect(_on_talent_confirmation.bind(slot, instance_id, node_id), CONNECT_ONE_SHOT)
	add_child(confirm)


func _on_talent_confirmation(accepted: bool, slot: int, instance_id: String, node_id: String) -> void:
	_talent_confirmation = null
	if not is_inside_tree() or not is_instance_valid(_graph) or not _graph.is_inside_tree():
		return
	_graph.call("set_inspection_suspended", false)
	_update_preview_buttons()
	if accepted and _is_visible and not _closing:
		# The host revalidates this captured slot and instance before applying or saving anything.
		talent_selected.emit(slot, instance_id, node_id)


func show_talent_message(message: String) -> void:
	_graph.call("show_message", message)
