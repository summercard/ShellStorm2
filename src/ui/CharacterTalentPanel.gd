extends Control
## The central network retains its hologram art; the surrounding GUI uses the
## shared Prism style. Progression state belongs exclusively to the host.

signal closed
signal unlock_requested(talent_id: String, rank: int, revision: int)

const ART := preload("res://src/ui/character_talents/CharacterTalentArt.gd")
const GRAPH := preload("res://src/ui/character_talents/CharacterTalentGraph.gd")
const PREVIEW := preload("res://src/ui/character_talents/CharacterTalentPreview.gd")
const AVATAR := preload("res://src/ui/wardrobe/WardrobeMenu3D.gd").AVATAR_PREVIEW_SCENE
const TOPICS: Array[String] = ["生存", "机动", "照明续航"]
const TOPIC_GLYPHS := ["shield", "dash", "lamp"]
const TOPIC_IDS := ["VITALITY", "MOBILITY", "ENERGY"]
const DESIGN_SIZE := Vector2(1280, 720)
# Preserve the original graph's translucent compositing, including its veil.
const GRAPH_VEIL := Color(0.008, 0.026, 0.065, 0.65)
const BUTTON_STATES := ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]

var _snapshot: Dictionary = {}
var _nodes: Dictionary = {}
var _buttons: Dictionary = {}
var _selected := ""
var _topic := ""
var _graph: GRAPH
var _tree_scroll: ScrollContainer
var _focus_refresh_queued := false
var _preview: PREVIEW
var _portrait: ItemModelIcon3D
var _appearance: Dictionary = {}
var _portrait_configured := false
var _panel: Control
var _veil: ColorRect
var _title: Label
var _overview: Label
var _level: Label
var _xp: Label
var _points: Label
var _spent: Label
var _pending: Label
var _detail_name: Label
var _detail_topic: Label
var _detail_rank: Label
var _details: Label
var _prerequisites: Label
var _message: Label
var _unlock: Button
var _close: Button
var _all: Button
var _topic_buttons: Dictionary = {}
var _topic_counts: Dictionary = {}
var _shown_counts: Dictionary = {}
var _topic_fills: Dictionary = {}
var _hint_left: HBoxContainer
var _hint_right: HBoxContainer
var _surface := UIStyleFactory.make_prism_panel(false)
var _rail_surface := UIStyleFactory.make_prism_panel(false, 0.50)
var _rule := UIStyleFactory.make_prism_separator_style()
var _track := UIStyleFactory.make_prism_progress_background()
var _xp_fill := UIStyleFactory.make_prism_progress_fill(UIPalette.PRISM_ACCENT)
var _left_rect := Rect2()
var _right_rect := Rect2()
var _avatar_rect := Rect2()
var _xp_rect := Rect2()
var _points_rect := Rect2()
var _spent_rect := Rect2()
var _pending_rect := Rect2()
var _detail_accent := ART.BLUE
var _accent_target := ART.BLUE
var _reduced := false
var _closing := false
var _submitting := false
var _clock := 0.0
var _last_tick_usec := 0
var _appear := 1.0
var _page_tween: Tween
var _point_flash := 0.0
var _error_flash := 0.0
var _success_message := ""
var _error_message := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_veil = ColorRect.new()
	_veil.name = "TalentBackdrop"
	_veil.color = GRAPH_VEIL
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = Control.new()
	_panel.name = "TalentConsole"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_panel.draw.connect(_draw_chrome)
	_title = _label("角色天赋", 26, UIPalette.PRISM_TEXT, false, 4)
	_overview = _label("", 14, UIPalette.PRISM_LABEL, false, 1)
	_level = _label("", 24, UIPalette.PRISM_TEXT, false, 2)
	_xp = _label("", 13, UIPalette.PRISM_LABEL, false, 1)
	_points = _label("", 24, UIPalette.PRISM_TEXT, false, 2)
	_spent = _label("", 22, UIPalette.PRISM_TEXT, false, 2)
	_pending = _label("", 22, UIPalette.PRISM_TEXT, false, 2)
	_portrait = ItemModelIcon3D.new()
	_portrait.name = "TalentCharacterPreview"
	_portrait.icon_resolution = 384
	_panel.add_child(_portrait)
	_all = _button("全部", "AllTopics", 14)
	_all.pressed.connect(_set_topic.bind(""))
	for i in TOPICS.size():
		var topic := TOPICS[i]
		var button := _button(topic, "Topic_%s" % TOPIC_IDS[i], 16)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for state: String in BUTTON_STATES:
			var style := button.get_theme_stylebox(state) as StyleBoxFlat
			style.content_margin_left = 44.0
			style.content_margin_right = 6.0
			style.content_margin_bottom = 24.0
		button.tooltip_text = "高亮%s天赋（再次点击取消）" % topic
		button.pressed.connect(_set_topic.bind(topic))
		_topic_buttons[topic] = button
		_topic_fills[topic] = UIStyleFactory.make_prism_progress_fill(ART.topic_color(topic))
	_tree_scroll = ScrollContainer.new()
	_tree_scroll.name = "TalentTreeScroll"
	_tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tree_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_tree_scroll.follow_focus = true
	_tree_scroll.focus_mode = Control.FOCUS_NONE
	_tree_scroll.clip_contents = true
	_panel.add_child(_tree_scroll)
	UIStyleFactory.apply_prism_scrollbar(_tree_scroll)
	var scroll_bar := _tree_scroll.get_v_scroll_bar()
	scroll_bar.custom_minimum_size.x = 10.0
	scroll_bar.focus_mode = Control.FOCUS_NONE
	scroll_bar.value_changed.connect(_on_tree_scroll)
	_graph = GRAPH.new()
	_graph.name = "CharacterTalentGraph"
	# 中央网络保留全息绘制，滚动条仍使用共用棱镜样式。
	_graph.set_meta("ui_prism_exempt", true)
	_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree_scroll.add_child(_graph)
	_graph.resized.connect(_queue_focus_refresh)
	_graph.selected.connect(_on_graph_selected)
	_detail_name = _label("", 22, UIPalette.PRISM_TEXT, false, 2)
	_detail_topic = _label("", 13, UIPalette.PRISM_LABEL, false, 1)
	_detail_rank = _label("", 13, UIPalette.PRISM_LABEL, false, 1)
	_preview = PREVIEW.new()
	_preview.name = "TalentEffectPreview"
	_panel.add_child(_preview)
	_details = _label("", 15, UIPalette.PRISM_TEXT, true, 1)
	_prerequisites = _label("", 13, UIPalette.PRISM_TEXT, true, 1)
	_message = _label("", 14, UIPalette.PRISM_LABEL, true, 1)
	_unlock = _button("点亮天赋", "UnlockTalent", 18, "primary", 4)
	_unlock.pressed.connect(_request_unlock)
	_close = _button("返回", "CloseButton", 16, "ghost", 2)
	UIStyleFactory.attach_prism_keycap(_close, "ESC", 12, 10.0)
	_close.pressed.connect(begin_close)
	_hint_left = _make_hint_row("TalentSelectionHints", ["鼠标 / 方向键选择", "TAB", "切换焦点"])
	_hint_right = _make_hint_row("TalentNavigationHints", ["Y", "返回", "M", "楼层地图（返回后）"], true)
	visibility_changed.connect(_on_visibility)
	resized.connect(_layout)
	_layout()
	_on_visibility()


func present_open(snapshot: Dictionary, appearance: Dictionary) -> void:
	# Even though the node is cached, a new opening is a new presentation session.
	_cancel_page_tween()
	_reduced = bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	_closing = false
	_submitting = false
	_topic = ""
	_clock = 0.0
	_last_tick_usec = Time.get_ticks_usec()
	_point_flash = 0.0
	_error_flash = 0.0
	_success_message = ""
	_error_message = ""
	_graph.set_context(_selected, _topic, _reduced)
	_graph.reset_motion()
	show()
	_tree_scroll.scroll_vertical = 0
	set_view(snapshot)
	_shown_counts.clear()
	_sync_counts(true)
	_detail_accent = _accent_target
	if not _portrait_configured or _appearance != appearance:
		_appearance = appearance.duplicate(true)
		_portrait_configured = true
		_portrait.configure_custom_model(_make_avatar_preview, "avatar_full")
	# Fade in without changing the layout's scale or per-node hit geometry.
	_set_appear(1.0 if _reduced else 0.0)
	if not _reduced:
		_page_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_page_tween.set_ignore_time_scale(true)
		_page_tween.tween_method(_set_appear, 0.0, 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	focus_close()


func _make_avatar_preview() -> Node3D:
	# Same isolated, non-playing avatar projection as the character inventory.
	var avatar := AVATAR.instantiate() as PlayerAvatar3D
	avatar.set_customization(_appearance)
	avatar.set_process(false)
	avatar.set_physics_process(false)
	return avatar


func set_view(snapshot: Dictionary, committed_id: String = "") -> void:
	# Keep the previous rendered rank only to determine whether a confirmed
	# transaction deserves an animation. The incoming authoritative view wins.
	var before: Dictionary = _nodes.get(committed_id, {})
	var previous_revision := int(_snapshot.get("progression_revision", -1))
	_snapshot = snapshot.duplicate(true)
	_nodes.clear()
	for node: Dictionary in _snapshot.get("nodes", []):
		_nodes[str(node.id)] = node
	var played_id := ""
	var after: Dictionary = _nodes.get(committed_id, {})
	if not before.is_empty() and not after.is_empty() and int(after.rank) > int(before.rank) \
		and int(_snapshot.get("progression_revision", 0)) > previous_revision:
		played_id = committed_id
		# Start the visual clock at the durable receipt, not before the disk write.
		_last_tick_usec = Time.get_ticks_usec()
		_success_message = "点亮成功 · 消耗 %d 天赋点" % int(after.cost)
		if not ART.skill_id_for(after).is_empty():
			_success_message += "\n在 I 页装备"
		_point_flash = 0.0 if _reduced else 0.95
	else:
		_success_message = ""
	_error_message = ""
	_error_flash = 0.0
	_submitting = false
	_graph.set_nodes(_nodes, _reduced, played_id)
	_buttons = _graph.get_buttons()
	if not _nodes.has(_selected):
		_selected = _default_node()
	_sync_counts(_reduced or _shown_counts.is_empty())
	_update_summary()
	# The console is laid out on resize, and the graph on topology/size changes.
	# A point purchase only changes the display state, not any control geometry.
	_select(_selected)


func _default_node() -> String:
	for id: String in _graph.get_order():
		if int(_nodes[id].rank) == 0 and str(_nodes[id].unlock_code).is_empty():
			return id
	for id: String in _graph.get_order():
		if str(_nodes[id].kind) == "entry":
			return id
	return "" if _nodes.is_empty() else str(_nodes.keys()[0])


func show_message(message: String) -> void:
	_error_message = message
	_success_message = ""
	_last_tick_usec = Time.get_ticks_usec()
	_error_flash = 0.0 if _reduced else 0.42
	_submitting = false
	_update_details()


func focus_close() -> void:
	_close.grab_focus()


func begin_close() -> void:
	if not visible or _closing:
		return
	_closing = true
	_cancel_page_tween()
	_unlock.disabled = true
	_sync_button_frame(_unlock)
	var focused := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and is_ancestor_of(focused):
		focused.release_focus()
	if _reduced:
		_finish_close()
	else:
		_page_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_page_tween.set_ignore_time_scale(true)
		_page_tween.tween_method(_set_appear, _appear, 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_page_tween.tween_callback(_finish_close)


func _finish_close() -> void:
	_page_tween = null
	# The original Dungeon3D callback alone hides the modal and releases its
	# pause token. Do not resume the scene from the presentation layer.
	closed.emit()


func _cancel_page_tween() -> void:
	if _page_tween != null and _page_tween.is_valid():
		_page_tween.kill()
	_page_tween = null


func _set_appear(value: float) -> void:
	_appear = value
	_veil.color = Color(GRAPH_VEIL, GRAPH_VEIL.a * value)
	_panel.modulate.a = value
	_panel.queue_redraw()


func _on_visibility() -> void:
	set_process(is_visible_in_tree())
	if not is_visible_in_tree():
		_cancel_page_tween()
		_submitting = false
		_graph.reset_motion()
		_point_flash = 0.0
		_error_flash = 0.0
		if is_instance_valid(_preview):
			_preview.present(_nodes.get(_selected, {}), _accent_target, _reduced, false)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _closing:
		get_viewport().set_input_as_handled()
		return
	if event.is_action("toggle_character_talents"):
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("toggle_character_talents") and not event.is_echo():
			begin_close()
		return
	if event.is_action("toggle_floor_map"):
		# A paused talent screen cannot be replaced by the map.
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and not event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		begin_close()
	# Escape/Start otherwise use Global's single pause_input_guard route.


func _set_topic(topic: String) -> void:
	if _closing:
		return
	_topic = "" if _topic == topic else topic
	_graph.set_context(_selected, _topic, _reduced)
	_panel.queue_redraw()


func _on_graph_selected(id: String) -> void:
	_select(id)
	var badge := _buttons.get(id) as Control
	if not _closing and is_instance_valid(badge) and badge.has_focus():
		_reveal_focused_badge.call_deferred(badge)


func _reveal_focused_badge(badge: Control) -> void:
	if not is_instance_valid(badge) or not badge.has_focus() or not is_visible_in_tree():
		return
	# 保留少量画面余量，让键盘导航到技能时也能看到其外框和名称。
	var rect := badge.get_rect().grow(8.0)
	if bool(badge.get("skill")):
		rect.size.y += 16.0
	var offset := _tree_scroll.scroll_vertical
	if rect.position.y < offset:
		_tree_scroll.scroll_vertical = floori(rect.position.y)
	elif rect.end.y > offset + _tree_scroll.size.y:
		_tree_scroll.scroll_vertical = ceili(rect.end.y - _tree_scroll.size.y)


func _select(id: String) -> void:
	if _closing or not _nodes.has(id):
		return
	var changed := id != _selected
	_selected = id
	if changed:
		_error_message = ""
		_success_message = ""
		_error_flash = 0.0
	_graph.set_context(id, _topic, _reduced)
	_update_details()


func _can_unlock(node: Dictionary) -> bool:
	return not _closing and not _submitting and not node.is_empty() and bool(_snapshot.get("can_allocate", false)) \
		and str(node.get("unlock_code", "")).is_empty() and int(node.get("rank", 0)) < int(node.get("max_rank", 1))


func _request_unlock() -> void:
	var node: Dictionary = _nodes.get(_selected, {})
	if not _can_unlock(node):
		return
	_submitting = true
	_error_message = ""
	_success_message = ""
	_unlock.disabled = true
	# The signal is synchronous; only a new snapshot (or show_message) can
	# confirm success. The UI never advances a rank on its own.
	unlock_requested.emit(_selected, int(node.rank), int(_snapshot.progression_revision))
	if _submitting:
		_submitting = false
		_update_details()


func _sync_counts(immediate: bool) -> void:
	for topic: String in TOPICS:
		_topic_counts[topic] = Vector2i.ZERO
	for node: Dictionary in _nodes.values():
		var topic := str(node.topic)
		if _topic_counts.has(topic):
			var count: Vector2i = _topic_counts[topic]
			_topic_counts[topic] = count + Vector2i(1 if int(node.rank) > 0 else 0, 1)
	for topic: String in TOPICS:
		if immediate or not _shown_counts.has(topic):
			_shown_counts[topic] = float((_topic_counts[topic] as Vector2i).x)


func _update_summary() -> void:
	var level := int(_snapshot.get("level", 1))
	_level.text = "%d / %d" % [level, int(_snapshot.get("max_level", 60))]
	_xp.text = "经验已满" if bool(_snapshot.get("at_cap", false)) else "经验 %d / %d" % [int(_snapshot.get("xp_into_level", 0)), int(_snapshot.get("xp_to_next", 0))]
	var learned := 0
	for node: Dictionary in _nodes.values():
		learned += 1 if int(node.rank) > 0 else 0
	_points.text = str(_snapshot.get("available_points", 0))
	_spent.text = "%d / %d" % [learned, _nodes.size()]
	_pending.text = "+%d" % int(_snapshot.get("pending_xp", 0))
	_overview.text = "99F 基地 · 可分配天赋点" if bool(_snapshot.get("can_allocate", false)) else "行动中 · 只读"


func _update_details() -> void:
	var node: Dictionary = _nodes.get(_selected, {})
	var was_confirmation_focused := _unlock.has_focus()
	_unlock.disabled = not _can_unlock(node)
	_unlock.focus_mode = Control.FOCUS_NONE if _unlock.disabled else Control.FOCUS_ALL
	_sync_button_frame(_unlock)
	if node.is_empty():
		_detail_name.text = "请选择天赋"
		_detail_topic.text = "能力解析"
		_detail_rank.text = ""
		_details.text = "选择节点查看效果。"
		_prerequisites.text = "—"
		_message.text = ""
		_unlock.text = "选择节点"
		_preview.present({}, ART.BLUE, _reduced, false)
		return
	var rank := int(node.rank)
	var cap := int(node.get("max_rank", 1))
	var code := str(node.unlock_code)
	var ink := ART.BLUE if str(node.kind) == "entry" else ART.topic_color(str(node.topic))
	_accent_target = ink
	if _reduced:
		_detail_accent = ink
	var skill := not ART.skill_id_for(node).is_empty()
	_detail_name.text = str(node.name)
	_detail_topic.text = "主动技能 · 右键" if skill else "%s · %s" % [str(node.topic), "核心入口" if str(node.kind) == "entry" else "被动天赋"]
	_detail_rank.text = "阶数 %d / %d · 花费 %d 点" % [rank, cap, int(node.cost)]
	var skill_preview: Dictionary = node.get("skill_preview", {})
	_details.text = str(skill_preview.get("description", node.description)) if skill else str(node.description)
	_prerequisites.text = _prerequisite_text(node)
	var reason := ""
	var status := UIPalette.PRISM_LABEL
	if rank >= cap:
		reason = "主动技能已解锁 · 在 I 页装备" if skill else "角色被动已解锁。"
		_unlock.text = "已点亮"
	elif not bool(_snapshot.get("can_allocate", false)):
		reason = "结束行动并返回 99F 基地后可加点。"
		_unlock.text = "仅基地可点亮"
	elif code == "missing_prerequisite":
		reason = "满足前置条件后可点亮。"
		_unlock.text = "前置未满足"
	elif code == "insufficient_points":
		reason = "需要 %d 天赋点 · 当前 %d 点" % [int(node.cost), int(_snapshot.get("available_points", 0))]
		_unlock.text = "天赋点不足"
	elif code.is_empty():
		reason = "确认后消耗 %d 天赋点。" % int(node.cost)
		_unlock.text = "点亮天赋"
		status = UIPalette.PRISM_TEXT
	else:
		reason = "当前条件不允许点亮。"
		_unlock.text = "暂不可点亮"
	if skill and rank == 0:
		reason = "技能未解锁 · " + reason
	if not _success_message.is_empty():
		reason = _success_message
		status = UIPalette.PRISM_OK if _point_flash > 0.0 else UIPalette.PRISM_TEXT
	if not _error_message.is_empty():
		reason = _error_message
		status = UIPalette.PRISM_DANGER
	_message.text = reason
	_message.add_theme_color_override("font_color", status)
	_preview.present(node, ink, _reduced, not _closing)
	_refresh_focus()
	if was_confirmation_focused and _unlock.disabled and not _closing and _buttons.has(_selected):
		(_buttons[_selected] as Button).grab_focus()
	_panel.queue_redraw()


func _prerequisite_text(node: Dictionary) -> String:
	var rows := PackedStringArray()
	for field: String in ["requires_all", "requires_any"]:
		var ids: Array = node.get(field, [])
		if ids.is_empty():
			continue
		var names := PackedStringArray()
		for id: String in ids:
			var prior: Dictionary = _nodes.get(id, {})
			var mark := "✓" if int(prior.get("rank", 0)) > 0 else "○"
			names.append("%s %s" % [mark, str(prior.get("name", id))])
		rows.append(("全部：" if field == "requires_all" else "任选：") + " / ".join(names))
	return "无前置要求" if rows.is_empty() else "\n".join(rows)


func _process(_delta: float) -> void:
	# The UI clock runs in real seconds, even during pause, hit stop or slow
	# rendering. Godot's scaled/clamped scene delta is not a reliable UI clock.
	var now := Time.get_ticks_usec()
	var delta := float(now - _last_tick_usec) / 1000000.0 if _last_tick_usec > 0 else 0.0
	_last_tick_usec = now
	var reduced := bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	if _reduced != reduced:
		_reduced = reduced
		_graph.set_context(_selected, _topic, reduced)
		_sync_counts(reduced)
		_update_details()
		if reduced:
			_graph.reset_motion()
			_point_flash = 0.0
			_error_flash = 0.0
			_cancel_page_tween()
			if _closing:
				_finish_close()
				return
			_set_appear(1.0)
	if not _reduced:
		_clock += delta
		_point_flash = maxf(0.0, _point_flash - delta)
		_error_flash = maxf(0.0, _error_flash - delta)
	_detail_accent = _accent_target if _reduced else _detail_accent.lerp(_accent_target, clampf(delta * 11.0, 0.0, 1.0))
	for topic: String in TOPICS:
		var target := float((_topic_counts.get(topic, Vector2i.ZERO) as Vector2i).x)
		_shown_counts[topic] = target if _reduced else move_toward(float(_shown_counts.get(topic, target)), target, delta * 8.0)
	# Restrict receipt feedback to the affected readouts, not the entire frame.
	var flash := clampf(_point_flash / 0.95, 0.0, 1.0)
	var point_color := UIPalette.PRISM_TEXT.lerp(UIPalette.PRISM_ACCENT, flash)
	if _points.get_theme_color("font_color") != point_color:
		_points.add_theme_color_override("font_color", point_color)
	if not _success_message.is_empty() and _error_message.is_empty():
		var status_color := UIPalette.PRISM_TEXT.lerp(UIPalette.PRISM_OK, flash)
		if _message.get_theme_color("font_color") != status_color:
			_message.add_theme_color_override("font_color", status_color)
	_graph.advance(delta, _clock)
	_panel.queue_redraw()


func _on_tree_scroll(_value: float) -> void:
	if is_instance_valid(_graph):
		_graph.queue_redraw()
		_queue_focus_refresh()
	_panel.queue_redraw()


func _queue_focus_refresh() -> void:
	if _focus_refresh_queued:
		return
	_focus_refresh_queued = true
	_refresh_focus.call_deferred()


func _refresh_focus() -> void:
	_focus_refresh_queued = false
	if _close == null or _buttons.is_empty():
		return
	var controls: Array[Control] = [_close, _all]
	for topic: String in TOPICS:
		controls.append(_topic_buttons[topic])
	for id: String in _graph.get_order():
		controls.append(_buttons[id])
	if not _unlock.disabled:
		controls.append(_unlock)
	for i in controls.size():
		var from := controls[i]
		from.focus_next = from.get_path_to(controls[(i + 1) % controls.size()])
		from.focus_previous = from.get_path_to(controls[(i + controls.size() - 1) % controls.size()])
		for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var neighbor := _nearest_focus(from, controls, direction)
			# Self at the outer edge prevents focus escaping into the paused HUD.
			var path := from.get_path_to(neighbor)
			if direction == Vector2.UP:
				from.focus_neighbor_top = path
			elif direction == Vector2.DOWN:
				from.focus_neighbor_bottom = path
			elif direction == Vector2.LEFT:
				from.focus_neighbor_left = path
			else:
				from.focus_neighbor_right = path


func _nearest_focus(from: Control, controls: Array[Control], direction: Vector2) -> Control:
	var from_graph := from.get_parent() == _graph
	var center := from.get_rect().get_center() if from_graph else from.position + from.size * 0.5
	var visible_graph := Rect2(Vector2(0, _tree_scroll.scroll_vertical), Vector2(_graph.size.x, _tree_scroll.size.y))
	var graph_offset := _tree_scroll.position + Vector2(0, -_tree_scroll.scroll_vertical)
	var best := from
	var best_score := INF
	for candidate: Control in controls:
		if candidate == from:
			continue
		var in_graph := candidate.get_parent() == _graph
		var target := candidate.get_rect().get_center()
		var origin := center
		if in_graph and not from_graph:
			if not visible_graph.intersects(candidate.get_rect()):
				continue
			target += graph_offset
		elif from_graph and not in_graph:
			if not visible_graph.intersects(from.get_rect()):
				continue
			origin += graph_offset
		var difference := target - origin
		var forward := difference.dot(direction)
		if forward <= 3.0:
			continue
		var sideways := absf(difference.cross(direction))
		var score := forward + sideways * 2.8 + sideways * sideways / maxf(forward, 1.0)
		if from_graph and not in_graph and direction.x == 0.0:
			score += 1000.0
		if score < best_score:
			best_score = score
			best = candidate
	return best


func _layout() -> void:
	if _panel == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var fit := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	var frame := Vector2(minf(1680.0, size.x / fit), minf(860.0, size.y / fit))
	_panel.size = frame
	_panel.scale = Vector2.ONE * fit
	_panel.position = (size - frame * fit) * 0.5
	const LEFT_W := 236.0
	const RIGHT_W := 296.0
	const GAP := 16.0
	var body_top := 98.0
	var body_h := frame.y - body_top - 48.0
	_left_rect = Rect2(18, body_top, LEFT_W, body_h)
	_right_rect = Rect2(frame.x - RIGHT_W - 18, body_top, RIGHT_W, body_h)
	var central := Rect2(_left_rect.end.x + GAP, body_top, _right_rect.position.x - _left_rect.end.x - GAP * 2.0, body_h)
	_place(_title, Rect2(24, 17, 228, 42))
	_place(_overview, Rect2(26, 61, 410, 25))
	_points_rect = Rect2(frame.x - 620, 20, 132, 62)
	_spent_rect = Rect2(frame.x - 472, 20, 144, 62)
	_pending_rect = Rect2(frame.x - 310, 20, 124, 62)
	_place(_points, Rect2(_points_rect.position + Vector2(10, 22), Vector2(112, 36)))
	_place(_spent, Rect2(_spent_rect.position + Vector2(10, 22), Vector2(124, 36)))
	_place(_pending, Rect2(_pending_rect.position + Vector2(10, 22), Vector2(104, 36)))
	_place(_close, Rect2(frame.x - 172, 24, 154, 44))
	var left := _left_rect.position
	var profile_extra := minf(56.0, maxf(0.0, body_h - 574.0) * 0.5)
	_avatar_rect = Rect2(left + Vector2(12, 37), Vector2(LEFT_W - 24, 171 + profile_extra))
	_place(_portrait, Rect2(_avatar_rect.position + Vector2(14, 4), _avatar_rect.size - Vector2(28, 18)))
	_place(_level, Rect2(left + Vector2(16, 226 + profile_extra), Vector2(204, 36)))
	_place(_xp, Rect2(left + Vector2(16, 262 + profile_extra), Vector2(204, 23)))
	_xp_rect = Rect2(left + Vector2(16, 290 + profile_extra), Vector2(204, 7))
	_place(_all, Rect2(left + Vector2(LEFT_W - 75, body_h - 263), Vector2(59, 28)))
	for i in TOPICS.size():
		_place(_topic_buttons[TOPICS[i]], Rect2(left + Vector2(12, body_h - 229 + i * 67), Vector2(LEFT_W - 24, 58)))
	_place(_tree_scroll, Rect2(central.position + Vector2(0, 29), central.size - Vector2(0, 29)))
	var right := _right_rect.position
	var extra := minf(42.0, maxf(0.0, body_h - 574.0) * 0.38)
	_place(_detail_name, Rect2(right + Vector2(98, 43), Vector2(RIGHT_W - 113, 36)))
	_place(_detail_topic, Rect2(right + Vector2(99, 80), Vector2(RIGHT_W - 114, 21)))
	_place(_detail_rank, Rect2(right + Vector2(99, 102), Vector2(RIGHT_W - 114, 23)))
	_place(_preview, Rect2(right + Vector2(15, 134), Vector2(RIGHT_W - 30, 156 + extra)))
	_place(_details, Rect2(right + Vector2(17, 315 + extra), Vector2(RIGHT_W - 34, 63)))
	_place(_prerequisites, Rect2(right + Vector2(17, 408 + extra), Vector2(RIGHT_W - 34, 43)))
	_place(_message, Rect2(right + Vector2(17, body_h - 116), Vector2(RIGHT_W - 34, 50)))
	_place(_unlock, Rect2(right + Vector2(18, body_h - 61), Vector2(RIGHT_W - 36, 44)))
	_place(_hint_left, Rect2(28, frame.y - 36, 365, 24))
	_place(_hint_right, Rect2(frame.x - 338, frame.y - 36, 310, 24))
	_refresh_focus()
	_panel.queue_redraw()


func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size


func _button(caption: String, id: String, font_size: int, role: String = "ghost", spacing: int = 2) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL
	_panel.add_child(button)
	UIStyleFactory.apply_prism_button(button, role, 2, font_size, spacing, "none", 15.0, 2.0, false, true)
	# Retain the original fixed hit regions. Only the shared paint states change.
	for state: String in BUTTON_STATES:
		var style := button.get_theme_stylebox(state) as StyleBoxFlat
		style.content_margin_left = 8.0
		style.content_margin_right = 8.0
		style.content_margin_top = 3.0
		style.content_margin_bottom = 3.0
	if role == "primary":
		var disabled_style := button.get_theme_stylebox("disabled") as StyleBoxFlat
		disabled_style.bg_color = Color(UIPalette.PRISM_TEXT, 0.06)
		button.add_theme_color_override("font_disabled_color", UIPalette.PRISM_LABEL)
	var focus_frame := UIStyleFactory.attach_prism_bracket_frame(button, "solid", 14.0, 2.0, -3.0 if role == "primary" else 0.0)
	focus_frame.hide()
	var refresh_frame := _sync_button_frame.bind(button)
	button.mouse_entered.connect(refresh_frame)
	button.mouse_exited.connect(refresh_frame)
	button.focus_entered.connect(refresh_frame)
	button.focus_exited.connect(refresh_frame)
	return button


func _sync_button_frame(button: Button) -> void:
	var frame := button.get_node_or_null("PrismBracketFrame") as Control
	if frame != null:
		frame.visible = not _closing and not button.disabled and (button.has_focus() or button.is_hovered())


func _label(contents: String, font_size: int, ink: Color, wrap: bool = false, spacing: int = 2) -> Label:
	var label := Label.new()
	label.text = contents
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UIStyleFactory.make_prism_tracking_font(spacing))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_constant_override("outline_size", 0)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.add_theme_constant_override("line_spacing", 3)
	else:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(label)
	return label


func _make_hint_row(id: String, parts: Array[String], align_right: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = id
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END if align_right else BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 7)
	_panel.add_child(row)
	for part: String in parts:
		if part in ["TAB", "Y", "M", "ESC"]:
			var badge := UIStyleFactory.make_prism_keycap_badge(part, 12, Vector2(24, 22))
			badge.name = "PrismKeycap_" + part
			badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(badge)
		else:
			var label := Label.new()
			label.text = part
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_font_override("font", UIStyleFactory.make_prism_tracking_font(1))
			label.add_theme_font_size_override("font_size", 12)
			label.add_theme_color_override("font_color", UIPalette.PRISM_LABEL)
			row.add_child(label)
	return row


func _text(at: Vector2, text: String, font_size: int, ink: Color, width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, spacing: int = 1) -> void:
	_panel.draw_string(UIStyleFactory.make_prism_tracking_font(spacing), at, text, align, width, font_size, ink)


func _horizontal_rule(left: float, right: float, y: float) -> void:
	if right > left:
		_panel.draw_style_box(_rule, Rect2(left, y, right - left, 1.0))


func _draw_chrome() -> void:
	if _left_rect.size.x < 1.0:
		return
	var frame := _panel.size
	# One shared, quiet surface per information column. No inset cards or glow.
	_panel.draw_style_box(_rail_surface, Rect2(18, 12, frame.x - 36, 78))
	_panel.draw_style_box(_surface, _left_rect)
	_panel.draw_style_box(_surface, _right_rect)
	_horizontal_rule(18, frame.x - 18, 90)
	for rect: Rect2 in [_points_rect, _spent_rect, _pending_rect]:
		_panel.draw_style_box(_rule, Rect2(rect.position, Vector2(1.0, 52.0)))
	_text(_points_rect.position + Vector2(10, 18), "可用天赋点", 13, UIPalette.PRISM_LABEL, -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
	_text(_spent_rect.position + Vector2(10, 18), "已点亮节点", 13, UIPalette.PRISM_LABEL, -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
	_text(_pending_rect.position + Vector2(10, 18), "待结算经验", 13, UIPalette.PRISM_LABEL, -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
	# Real character preview; the model itself is unchanged.
	var left := _left_rect.position
	_text(left + Vector2(16, 25), "角色档案", 18, UIPalette.PRISM_TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, 2)
	_horizontal_rule(left.x + 16, _left_rect.end.x - 16, left.y + 33)
	_horizontal_rule(left.x + 16, _left_rect.end.x - 16, _avatar_rect.end.y + 4)
	_text(_level.position + Vector2(0, -1), "角色等级", 12, UIPalette.PRISM_LABEL, -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
	var xp_ratio := 1.0 if bool(_snapshot.get("at_cap", false)) else clampf(float(_snapshot.get("xp_into_level", 0)) / maxf(1.0, float(_snapshot.get("xp_to_next", 1))), 0.0, 1.0)
	_draw_track(_xp_rect, _xp_fill, xp_ratio, 1)
	_text(Vector2(left.x + 16, _all.position.y + 20), "天赋分区", 18, UIPalette.PRISM_TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, 2)
	if _topic.is_empty():
		_panel.draw_rect(Rect2(_all.position.x + 6, _all.get_rect().end.y - 2, _all.size.x - 12, 2), UIPalette.PRISM_LINE)
	for i in TOPICS.size():
		var topic := TOPICS[i]
		var ink := ART.topic_color(topic)
		var button: Button = _topic_buttons[topic]
		var rect := button.get_rect()
		_horizontal_rule(rect.position.x, rect.end.x, rect.position.y)
		if topic == _topic:
			_panel.draw_rect(Rect2(rect.position + Vector2(0, 5), Vector2(2, rect.size.y - 10)), UIPalette.PRISM_LINE)
		ART.glyph(_panel, rect.position + Vector2(24, 22), 15, TOPIC_GLYPHS[i], ink)
		var count: Vector2i = _topic_counts.get(topic, Vector2i.ZERO)
		_text(rect.position + Vector2(128, 23), "%d / %d" % [count.x, count.y], 13, UIPalette.PRISM_LABEL, rect.size.x - 136, HORIZONTAL_ALIGNMENT_RIGHT)
		var fill_style: StyleBoxFlat = _topic_fills[topic]
		_draw_track(Rect2(rect.position + Vector2(44, 36), Vector2(rect.size.x - 52, 9)), fill_style, float(_shown_counts.get(topic, count.x)) / maxf(1.0, float(count.y)), maxi(1, count.y))
	var caption_at := _tree_scroll.position + Vector2(10.0, -9.0)
	var caption_font := get_theme_default_font()
	_panel.draw_string(caption_font, caption_at, "成长网络  /  TALENT GRID", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, ART.TEXT)
	_panel.draw_string(caption_font, caption_at + Vector2(_tree_scroll.size.x * 0.5 - 108.0, 0.0), "实线：全部　虚线：任选", HORIZONTAL_ALIGNMENT_CENTER, 196.0, 12, ART.LABEL)
	var scroll_max := _tree_scroll_max()
	var progress := roundi(100.0 * _tree_scroll.scroll_vertical / scroll_max) if scroll_max > 0.0 else 0
	var scroll_hint := "滚轮浏览 %d%%　·　" % progress if scroll_max > 0.0 else ""
	_panel.draw_string(caption_font, caption_at + Vector2(_tree_scroll.size.x - 230.0, 0.0), "%s%d 个节点" % [scroll_hint, _nodes.size()], HORIZONTAL_ALIGNMENT_RIGHT, 210, 13, ART.LABEL)
	# Detail inspector: semantic glyphs only, with neutral typography and rules.
	var right := _right_rect.position
	_text(right + Vector2(16, 25), "天赋解析", 18, UIPalette.PRISM_TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, 2)
	_horizontal_rule(right.x + 16, _right_rect.end.x - 16, right.y + 33)
	var node: Dictionary = _nodes.get(_selected, {})
	if not node.is_empty():
		var anchor := right + Vector2(53, 83)
		ART.node_glyph(_panel, anchor, 27.0, node, _detail_accent)
		if int(node.rank) > 0:
			ART.check_mark(_panel, anchor + Vector2(25, 26), 8.0, UIPalette.PRISM_TEXT)
		elif not str(node.unlock_code).is_empty():
			ART.lock(_panel, anchor + Vector2(25, 26), 7.0, UIPalette.PRISM_LABEL)
	_text(Vector2(right.x + 17, _details.position.y - 7), "效果说明", 13, UIPalette.PRISM_LABEL, -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
	_horizontal_rule(right.x + 92, _right_rect.end.x - 17, _details.position.y - 12)
	_text(Vector2(right.x + 17, _prerequisites.position.y - 7), "前置条件", 13, UIPalette.PRISM_LABEL, -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
	_horizontal_rule(right.x + 92, _right_rect.end.x - 17, _prerequisites.position.y - 12)
	var message_y := _message.position.y - 5
	_horizontal_rule(right.x + 17, _right_rect.end.x - 17, message_y)
	if _error_flash > 0.0:
		_panel.draw_rect(Rect2(right.x + 17, message_y, _right_rect.size.x - 34, 2), Color(UIPalette.PRISM_DANGER, clampf(_error_flash / 0.42, 0.0, 1.0)))
	# Keep the graph's four state markers in a compact, unboxed footer.
	_panel.draw_style_box(_rail_surface, Rect2(18, frame.y - 40, frame.x - 36, 30))
	_horizontal_rule(18, frame.x - 18, frame.y - 40)
	var y := frame.y - 18
	var legend_x := frame.x * 0.5 - 174
	for i in 4:
		var x := legend_x + i * 105
		var icon_at := Vector2(x, y - 4)
		match i:
			0: ART.check_mark(_panel, icon_at, 6.0, UIPalette.PRISM_TEXT)
			1: ART.diamond(_panel, icon_at, 5.0, UIPalette.PRISM_ACCENT, false)
			2: ART.diamond(_panel, icon_at, 5.0, UIPalette.PRISM_TEXT_FAINT, false)
			3: ART.lock(_panel, icon_at, 7.0, UIPalette.PRISM_LABEL)
		_text(Vector2(x + 12, y), ["已点亮", "可点亮", "暂不可用", "前置未满足"][i], 12, UIPalette.PRISM_LABEL)


func _draw_track(rect: Rect2, fill_style: StyleBoxFlat, ratio: float, segments: int) -> void:
	var count := maxi(1, segments)
	var gap := 2.0
	var width := (rect.size.x - float(count - 1) * gap) / float(count)
	for i in count:
		var segment := Rect2(rect.position + Vector2(i * (width + gap), 0), Vector2(width, rect.size.y))
		_panel.draw_style_box(_track, segment)
		var fill := clampf(ratio * count - i, 0.0, 1.0)
		if fill > 0.01:
			var inner := Rect2(segment.position + Vector2.ONE, Vector2(maxf(0.05, (segment.size.x - 2.0) * fill), maxf(0.1, segment.size.y - 2.0)))
			_panel.draw_style_box(fill_style, inner)


func _tree_scroll_max() -> float:
	var bar := _tree_scroll.get_v_scroll_bar()
	return maxf(0.0, bar.max_value - bar.page)


func get_visual_snapshot() -> Dictionary:
	var viewport_rect := _tree_scroll.get_global_rect()
	viewport_rect.size.x = _graph.get_global_rect().size.x
	return {"selected": _selected, "topic": _topic, "closing": _closing, "appear": _appear,
		"scroll": {"offset": _tree_scroll.scroll_vertical, "viewport_rect": viewport_rect,
			"content_rect": _graph.get_global_rect(), "max": _tree_scroll_max()},
		"point_flash": _point_flash, "error_flash": _error_flash, "reduced": _reduced,
		"available_points": int(_snapshot.get("available_points", 0)), "topic_counts": _topic_counts.duplicate(),
		"confirmation_enabled": not _unlock.disabled, "message": _message.text,
		"graph": _graph.get_visual_snapshot(), "preview": _preview.get_visual_snapshot(),
		"portrait": _portrait.get_snapshot(),
		"left": _left_rect, "right": _right_rect, "console": _panel.size}
