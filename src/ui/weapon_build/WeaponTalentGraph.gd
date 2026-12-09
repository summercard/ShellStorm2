extends Control
## Presents a single instance's tree. Only the panel host can commit a selection.
signal selected(node_id: String)

const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
const TILE := preload("res://src/ui/weapon_build/WeaponTalentTile.gd")
const PREVIEW := preload("res://src/ui/weapon_build/WeaponTalentHoverPreview.gd")
const WEAPON_PREVIEW := preload("res://src/ui/weapon_build/WeaponBuildPreview3D.gd")
const CARD_INK := Color("#ff6e68")
const ROOT_INK := Color("#71c7ff")
const LOCK_LINE := Color("#2d4257")
const ROOT_X := 65.0
const TRACK_LEFT := 124.0
const FIRST_CARD_X := 24.0
const CARD_PITCH := 39.0
const BRANCH_X := 258.0
const STAGE_WIDTH := 327.0
const TRACK_HEIGHT := 302.0
const CENTER_Y := TRACK_HEIGHT * 0.5
const LANE_PITCH := 49.0
const CAPTION_GAP := 10.0
const CAPTION_WIDTH := 76.0
const PROJECTION := """
shader_type canvas_item;
void fragment() {
	vec4 image = texture(TEXTURE, UV);
	float light = dot(image.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 deep = vec3(0.08, 0.25, 0.43);
	vec3 rim = vec3(0.67, 0.88, 1.0);
	COLOR = vec4(mix(deep, rim, smoothstep(0.0, 0.57, light)), image.a);
}
"""

var _progress: Label
var _headline: Label
var _message: Label
var _scroll: ScrollContainer
var _canvas: Control
var _track: Control
var _root_badge: TILE
var _weapon: WEAPON_PREVIEW
var _legacy: HBoxContainer
var _module_options: HBoxContainer
var _preview: PREVIEW
var _shown_state: Dictionary = {}
var _records: Array = []
var _identity := ""
var _weapon_model_key: Array = []
var _first_choice: Button
var _choice_buttons: Array[Button] = []
var _inspection_suspended := false
var _initial_focus := false
var _active_tile: Button
var _hovered_tile: Button
var _inspected_row: Dictionary = {}
var _links: Array[Dictionary] = []
var _levels := PackedFloat32Array()
var _progress_x := 0.0
var _track_width := 0.0
var _dragging := false
var _drag_position := 0.0
var _drag_scroll := 0


func _ready() -> void:
	_headline = _label(self, 16, UIPalette.PRISM_TEXT)
	_progress = _label(self, 14, ROOT_INK)
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scroll = ScrollContainer.new()
	_scroll.name = "TalentTrackViewport"
	_scroll.follow_focus = true
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.gui_input.connect(_on_scroll_input)
	_scroll.resized.connect(_layout_track)
	add_child(_scroll)
	_style_scrollbar(_scroll.get_h_scroll_bar())
	_scroll.get_h_scroll_bar().value_changed.connect(_on_scroll_changed)
	_canvas = Control.new()
	_canvas.name = "TalentTrackCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_canvas)
	_canvas.resized.connect(_layout_track)
	_track = Control.new()
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.draw.connect(_draw_track)
	_canvas.add_child(_track)
	_root_badge = TILE.new()
	_root_badge.name = "WeaponRoot"
	_root_badge.size = Vector2.ONE * 116.0
	_root_badge.configure(TILE.State.ROOT, ROOT_INK, "", "", false)
	add_child(_root_badge)
	_weapon = WEAPON_PREVIEW.new()
	_weapon.name = "TalentWeaponModel"
	_weapon.icon_resolution = 256
	_weapon.position = Vector2(12, 24)
	_weapon.size = Vector2(92, 65)
	var shader := Shader.new()
	shader.code = PROJECTION
	var projection := ShaderMaterial.new()
	projection.shader = shader
	_weapon.projection_material = projection
	_root_badge.add_child(_weapon)
	_module_options = HBoxContainer.new()
	add_child(_module_options)
	_module_options.hide()
	_legacy = HBoxContainer.new()
	add_child(_legacy)
	_legacy.hide()
	_message = _label(self, 13, Color("#ffb18a"))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview = PREVIEW.new()
	add_child(_preview)
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility_changed)
	_layout()


func _label(parent: Control, font_size: int, ink: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	parent.add_child(label)
	return label


func _style_scrollbar(bar: HScrollBar) -> void:
	for key in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#111f30") if key == "scroll" else Color("#2f7099" if key == "grabber" else "#58b4e5")
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		style.set_corner_radius_all(2)
		bar.add_theme_stylebox_override(key, style)


func _layout() -> void:
	if _scroll == null:
		return
	_headline.position = Vector2(15, 1)
	_progress.position = Vector2(size.x * 0.52 - 14.0, 2)
	_progress.size.x = size.x * 0.48
	_scroll.position = Vector2(TRACK_LEFT, 29.0)
	# The preview floats over the graph; never reserve or resize a track column for it.
	_scroll.size = Vector2(maxf(1.0, size.x - TRACK_LEFT - 6.0), maxf(1.0, size.y - 62.0))
	_module_options.position = Vector2(12, size.y - 26)
	_legacy.position = Vector2(size.x * 0.56, size.y - 28)
	_message.position = Vector2(12, size.y - 24)
	_message.size.x = size.x - 24
	_layout_track()


func _layout_track() -> void:
	if _canvas == null:
		return
	_track.position.y = maxf(0.0, (_canvas.size.y - TRACK_HEIGHT) * 0.5)
	if _root_badge != null:
		_root_badge.position = Vector2(ROOT_X, _scroll.position.y + _track.position.y + CENTER_Y) - _root_badge.size * 0.5
	if is_instance_valid(_active_tile) and is_instance_valid(_preview):
		_show_inspection(_active_tile, _inspected_row, _active_tile.get_child(0) as TILE)
	queue_redraw()


func configure(snapshot: Dictionary, weapon_item: Dictionary) -> void:
	var state := snapshot.get("fate_talent", {}) as Dictionary
	var records: Array = snapshot.get("fate_upgrades", [])
	var identity := str(snapshot.get("weapon_instance_id", weapon_item.get("weapon_instance_id", "")))
	_headline.text = str(snapshot.get("display_name", ""))
	var nested: Dictionary = weapon_item.get("weapon_instance", {})
	var model_key := [identity, weapon_item.get("assembly_id", ""), weapon_item.get("assembly_snapshot", nested.get("assembly_snapshot", {}))]
	if _weapon_model_key != model_key:
		_weapon_model_key = model_key.duplicate(true)
		_weapon.present_item(weapon_item)
		_weapon.rotate_preview(-48.0)
	if _identity == identity and _shown_state == state and _records == records:
		return
	_identity = identity
	_shown_state = state.duplicate(true)
	_records = records.duplicate(true)
	_first_choice = null
	_choice_buttons.clear()
	_progress_x = 0.0
	_track_width = 0.0
	_links.clear()
	_levels.clear()
	_clear_inspection(true)
	_message.text = ""
	for container in [_track, _legacy, _module_options]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	_legacy.hide()
	_module_options.hide()
	if not WeaponTalentTree.is_valid(state):
		_progress.text = ""
		show_message("该枪械的成长记录需要兼容版本")
	else:
		# Pre-tree imprints precede the counted sequence on the same instance.
		var counted_start := maxi(0, records.size() - int(state.card_count))
		for index in range(counted_start):
			_add_legacy_card(records[index])
		_show_route(state, records.slice(counted_start))
	_canvas.custom_minimum_size = Vector2(maxf(0, _track_width + 32), TRACK_HEIGHT)
	_track.size = _canvas.custom_minimum_size
	_track.queue_redraw()
	_layout()
	call_deferred("_scroll_to_progress")


func _show_route(state: Dictionary, records: Array) -> void:
	var form := str(state.form)
	var form_info := WeaponTalentTree.form_info(form)
	var ink := Color.from_string(str(form_info.get("ink", "")), ROOT_INK)
	var learned: Array = state.nodes
	var count := int(state.card_count)
	var available := WeaponTalentTree.choices(state)
	var decisions := WeaponTalentTree.decision_count(state)
	var can_add := WeaponTalentTree.can_add_card(state)
	var route_name := str(form_info.get("name", "初始"))
	if form.is_empty() and not available.is_empty():
		route_name = "选择形态"
	var graduated := decisions == WeaponTalentTree.TOTAL_CHOICES and count >= WeaponTalentTree.TOTAL_CARDS
	_progress.text = "%s    %d 张" % [route_name, count] if graduated else "%s    %d / %d" % [route_name, count, WeaponTalentTree.TOTAL_CARDS]
	var previous := Vector2(0.0, CENTER_Y)
	var first_x := FIRST_CARD_X
	for tier in range(mini(decisions + 1, WeaponTalentTree.TOTAL_CHOICES)):
		# Keep every group on one baseline, including the first five sockets.
		var y := clampf(previous.y, CENTER_Y - LANE_PITCH, CENTER_Y + LANE_PITCH)
		var offset := tier * WeaponTalentTree.PER_TIER
		for index in WeaponTalentTree.PER_TIER:
			var at := Vector2(first_x + index * CARD_PITCH, y)
			var card_index := offset + index
			var mode := TILE.State.INSTALLED if card_index < count else TILE.State.LOCKED
			if card_index == count and can_add:
				mode = TILE.State.SOCKET
			var record: Dictionary = records[card_index] if card_index < records.size() else {}
			_link(previous, at, CARD_INK if mode == TILE.State.INSTALLED else (ink if mode == TILE.State.SOCKET else LOCK_LINE), mode != TILE.State.LOCKED)
			_card(at, card_index + 1, record, mode)
			previous = at
			if mode != TILE.State.LOCKED:
				_progress_x = at.x
		var chosen_id := form if tier == 0 else (str(learned[tier - 1]) if tier <= learned.size() else "")
		var branch_x := first_x + BRANCH_X
		_levels.append(branch_x)
		var waiting := count >= WeaponTalentTree.cards_required(tier) and chosen_id.is_empty()
		var exit := Vector2.ZERO
		for lane in WeaponTalentTree.LANES.size():
			var lane_id: String = WeaponTalentTree.LANES[lane]
			var id: String = WeaponTalentTree.FORM_IDS[lane] if tier == 0 else "%s%d%s" % [form, tier, lane_id]
			var info := WeaponTalentTree.form_info(id) if tier == 0 else WeaponTalentTree.node_info(id)
			var branch_ink := ink
			if tier == 0:
				info.id = id
				info.preview = ["split", "charge", "wing"][lane]
				branch_ink = Color.from_string(str(info.ink), ROOT_INK)
			var at := Vector2(branch_x, y + (lane - 1) * LANE_PITCH)
			var mode := TILE.State.LEARNED if id == chosen_id else (TILE.State.CHOICE if id in available else TILE.State.LOCKED)
			_link(previous, at, branch_ink if mode != TILE.State.LOCKED else LOCK_LINE, mode != TILE.State.LOCKED)
			_tile(_track, at, info, 47 if tier < WeaponTalentTree.TIERS else 56, branch_ink, mode)
			if mode == TILE.State.LEARNED:
				exit = at
			if chosen_id.is_empty() and tier < WeaponTalentTree.TIERS:
				var caption_space := CAPTION_WIDTH if tier == 0 and waiting else 0.0
				_show_locked_continuation(at, first_x + STAGE_WIDTH + caption_space, offset + WeaponTalentTree.PER_TIER, lane_id)
		if waiting or (not chosen_id.is_empty() and count >= WeaponTalentTree.cards_required(tier)):
			_progress_x = branch_x
		previous = exit
		first_x += STAGE_WIDTH
	if decisions == WeaponTalentTree.TOTAL_CHOICES and count >= WeaponTalentTree.TOTAL_CARDS:
		var cap := WeaponTalentTree.TOTAL_CARDS
		for card_index in range(cap, mini(count, records.size())):
			var at := Vector2(first_x + (card_index - cap) * CARD_PITCH, previous.y)
			_link(previous, at, CARD_INK, true)
			_card(at, card_index + 1, records[card_index], TILE.State.INSTALLED)
			previous = at
			_progress_x = at.x
		if can_add and count <= records.size():
			var socket := Vector2(first_x + (count - cap) * CARD_PITCH, previous.y)
			_link(previous, socket, ink, true)
			_card(socket, count + 1, {}, TILE.State.SOCKET)
	if "W4M" in learned and available.is_empty():
		_add_module_options(str(state.get("turret_mode", "automatic")))


func _show_locked_continuation(from: Vector2, x: float, offset: int, lane_id: String) -> void:
	var previous := from
	for index in WeaponTalentTree.PER_TIER:
		var next := Vector2(x + index * CARD_PITCH, from.y)
		_link(previous, next, LOCK_LINE, false)
		_card(next, offset + index + 1, {}, TILE.State.LOCKED, lane_id)
		previous = next


func _add_module_options(current: String) -> void:
	_module_options.show()
	_label(_module_options, 13, UIPalette.PRISM_LABEL).text = "炮塔武器"
	for mode: String in WeaponTalentTree.TURRET_MODES:
		var button := Button.new()
		button.text = WeaponTalentTree.TURRET_MODES[mode]
		button.disabled = mode == current
		UIStyleFactory.apply_prism_button(button, "ghost", 0, 13, 1, "none")
		button.pressed.connect(func() -> void: selected.emit("turret:" + mode))
		_module_options.add_child(button)


func _card(at: Vector2, index: int, record: Dictionary, mode: int, suffix := "") -> void:
	var row := _installed_card_row(record) if mode == TILE.State.INSTALLED else {}
	row["id"] = "Card_%02d%s" % [index, suffix]
	if row.size() == 1:
		row["name"] = "命运卡 %d" % index
		match mode:
			TILE.State.INSTALLED: row["description"] = "保留的装配进度"
			TILE.State.SOCKET: row["description"] = "待装配"
			_: row["description"] = "未解锁"
	_tile(_track, at, row, 30, CARD_INK if mode != TILE.State.SOCKET else ROOT_INK, mode)


func _installed_card_row(record: Dictionary) -> Dictionary:
	var card := WeaponTalentTree.installed_card(record)
	if card == null:
		return {}
	var stat := str(card.effect.get("weapon_talent_stat", ""))
	return {
		"name": str(record.get("tarot_name", card.card_name)),
		"mark": str(WeaponTalentTree.LEGACY_STAT_GLYPHS.get(stat, card.orientation_symbol())),
		"card_id": card.get_stable_card_id(),
		"reversed": card.is_reversed(),
		"description": "%s · %s" % [card.orientation_name(), card.description],
	}


func _add_legacy_card(record: Dictionary) -> void:
	if not _legacy.visible:
		_legacy.show()
		_label(_legacy, 13, UIPalette.PRISM_LABEL).text = "旧刻印"
	var row := _installed_card_row(record)
	row["id"] = "Legacy_%d" % _legacy.get_child_count()
	_tile(_legacy, Vector2.ZERO, row, 27, CARD_INK, TILE.State.INSTALLED)


func _tile(parent: Control, at: Vector2, row: Dictionary, extent: float, ink: Color, mode: int) -> void:
	var button := TOTEM.HexButton.new()
	var id := str(row.get("id", ""))
	button.name = id.validate_node_name()
	var named_form := mode == TILE.State.CHOICE and id in WeaponTalentTree.FORM_IDS
	button.custom_minimum_size = Vector2(extent + (CAPTION_GAP + CAPTION_WIDTH if named_form else 0.0), extent)
	button.size = button.custom_minimum_size
	button.position = at - Vector2.ONE * extent * 0.5
	button.accessibility_name = str(row.get("name", ""))
	button.accessibility_description = str(row.get("description", "未解锁")) if mode != TILE.State.LOCKED else "未解锁"
	var interactive := mode in [TILE.State.INSTALLED, TILE.State.CHOICE, TILE.State.LEARNED]
	if not interactive:
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if mode == TILE.State.CHOICE else Control.CURSOR_ARROW
	parent.add_child(button)
	var visual := TILE.new()
	button.add_child(visual)
	if named_form:
		visual.size = Vector2.ONE * extent
	else:
		visual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visual.configure(mode, ink, str(row.get("mark", "◇")), str(row.get("preview", "")), row.has("skill_id"))
	button.hit_shape = visual.get_hexagon
	if named_form:
		var caption := _label(button, 15, ink.lerp(Color.WHITE, 0.45))
		caption.name = "ChoiceCaption"
		caption.text = str(row.name)
		caption.position = Vector2(extent + CAPTION_GAP, (extent - caption.get_minimum_size().y) * 0.5)
		caption.size.x = CAPTION_WIDTH
		caption.add_theme_color_override("font_outline_color", Color("#081726"))
		caption.add_theme_constant_override("outline_size", 4)
		# One fixed hit area for the glyph and its caption; only the glyph animates.
		var hit_size := button.size
		button.hit_shape = func() -> PackedVector2Array:
			return PackedVector2Array([Vector2.ZERO, Vector2(hit_size.x, 0.0), hit_size, Vector2(0.0, hit_size.y)])
	if parent == _track:
		_track_width = maxf(_track_width, button.position.x + button.size.x)
	if not interactive:
		return
	button.mouse_entered.connect(func() -> void:
		if not _inspection_suspended:
			_hovered_tile = button
			_inspect(button, row, visual))
	button.mouse_exited.connect(func() -> void:
		if _hovered_tile == button:
			_hovered_tile = null
		if _active_tile == button:
			_clear_inspection())
	button.focus_entered.connect(func() -> void:
		if not _initial_focus and not _inspection_suspended:
			call_deferred("_inspect_focus", button, row, visual))
	button.focus_exited.connect(func() -> void:
		if _active_tile == button and _hovered_tile != button:
			_clear_inspection())
	if mode == TILE.State.CHOICE:
		button.pressed.connect(func() -> void: selected.emit(id))
		_choice_buttons.append(button)
		if _first_choice == null:
			_first_choice = button


func _inspect(button: Button, row: Dictionary, visual: TILE) -> void:
	if _inspection_suspended or not is_visible_in_tree() or button == _active_tile:
		return
	if is_instance_valid(_active_tile):
		(_active_tile.get_child(0) as TILE).set_emphasized(false)
		_active_tile.z_index = 0
	_active_tile = button
	_inspected_row = row
	button.z_index = 1
	visual.set_emphasized(true)
	_show_inspection(button, row, visual)


func _inspect_focus(button: Button, row: Dictionary, visual: TILE) -> void:
	if is_instance_valid(button) and button.has_focus() and is_visible_in_tree():
		_inspect(button, row, visual)


func _show_inspection(button: Button, row: Dictionary, visual: TILE) -> void:
	var state := _shown_state
	var id := str(row.get("id", ""))
	if visual.state == TILE.State.LEARNED:
		var tier := 0 if id in WeaponTalentTree.FORM_IDS else int(_shown_state.nodes.find(id)) + 1
		state = _shown_state.duplicate(true)
		state.nodes.resize(maxi(0, tier - 1))
		if tier == 0:
			state.form = ""
		state.card_count = WeaponTalentTree.cards_required(tier)
		state.erase("legacy_decisions")
		state.erase("turret_mode")
	var comparison := WeaponTalentTree.attack_preview(state, id) if visual.state != TILE.State.INSTALLED else {}
	var inverse := get_global_transform().affine_inverse()
	var anchor := inverse * (button.get_global_transform() * (visual.size * 0.5))
	# Only current choices and the inspected target are protected; locked future sockets
	# can sit behind the floating description, keeping the entire horizontal track visible.
	var protected: Array[Rect2] = [inverse * button.get_global_transform() * Rect2(Vector2.ZERO, button.size)]
	for choice: Button in _choice_buttons:
		if is_instance_valid(choice) and choice != button and choice.is_visible_in_tree():
			protected.append(inverse * choice.get_global_transform() * Rect2(Vector2.ZERO, choice.size))
	for label: Label in [_headline, _progress]:
		var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		var left := label.position.x if label == _headline else label.position.x + label.size.x - width
		protected.append(Rect2(Vector2(left, label.position.y), Vector2(width, label.get_minimum_size().y)))
	_preview.show_inspection(row, comparison, visual.ink, anchor, size, protected)


func _clear_inspection(immediate := false) -> void:
	if is_instance_valid(_active_tile):
		(_active_tile.get_child(0) as TILE).set_emphasized(false)
		_active_tile.z_index = 0
	_active_tile = null
	_inspected_row = {}
	if immediate:
		_hovered_tile = null
	_preview.dismiss(immediate)


func focus_choice() -> void:
	if is_visible_in_tree() and is_instance_valid(_first_choice):
		# Keep keyboard access without opening the first option's tooltip on entry.
		_initial_focus = true
		_first_choice.grab_focus()
		_initial_focus = false


func set_inspection_suspended(suspended: bool) -> void:
	_inspection_suspended = suspended
	if suspended:
		_dragging = false
		_clear_inspection(true)


func show_message(message: String) -> void:
	_message.text = message


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_dragging = false
		_clear_inspection(true)


func _scroll_to_progress() -> void:
	_scroll.scroll_horizontal = maxi(0, roundi(_progress_x - _scroll.size.x * 0.65))
	_layout_track()


func _on_scroll_changed(_value: float) -> void:
	queue_redraw()
	if is_instance_valid(_track):
		_track.queue_redraw()
	if is_instance_valid(_active_tile):
		if _active_tile.has_focus() and _hovered_tile != _active_tile:
			call_deferred("_reposition_focused_preview")
		else:
			_clear_inspection(true)


func _reposition_focused_preview() -> void:
	if not is_instance_valid(_active_tile) or not _active_tile.has_focus():
		return
	if not _scroll.get_global_rect().intersects(_active_tile.get_global_rect()):
		_clear_inspection(true)
		return
	_show_inspection(_active_tile, _inspected_row, _active_tile.get_child(0) as TILE)


func _on_scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			_scroll.scroll_horizontal += -116 if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 116
			_scroll.accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			_drag_position = get_local_mouse_position().x
			_drag_scroll = _scroll.scroll_horizontal
	elif event is InputEventMouseMotion and _dragging:
		_dragging = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if _dragging:
			_scroll.scroll_horizontal = _drag_scroll + roundi(_drag_position - get_local_mouse_position().x)
			_scroll.accept_event()
	elif event is InputEventPanGesture:
		_scroll.scroll_horizontal += roundi((event.delta.x + event.delta.y) * 40.0)
		_scroll.accept_event()


func _link(from: Vector2, to: Vector2, ink: Color, lit: bool) -> void:
	var points := PackedVector2Array([from, to])
	if not is_equal_approx(from.y, to.y):
		# Equal horizontal insets give all forks the same opening and slope.
		points = PackedVector2Array([from, from.lerp(Vector2(to.x, from.y), 0.21),
			to.lerp(Vector2(from.x, to.y), 0.23), to])
	_links.append({"points": points, "ink": ink, "lit": lit})


func _draw() -> void:
	var field := Rect2(Vector2(4, 26), Vector2(maxf(1, size.x - 8.0), maxf(1, size.y - 56.0)))
	draw_rect(field, Color("#071625"))
	for band in 7:
		var inset := float(band) * 9.0
		var box := field.grow(-inset)
		if box.size.x > 0.0 and box.size.y > 0.0:
			draw_rect(box, Color(0.06, 0.17, 0.28, 0.09))
	var lattice := Color(0.29, 0.58, 0.79, 0.075)
	for x in range(32, int(field.end.x), 38):
		draw_line(Vector2(x, field.position.y + 1), Vector2(x, field.end.y - 1), lattice)
	for y in range(int(field.position.y) + 18, int(field.end.y), 33):
		draw_line(Vector2(field.position.x + 1, y), Vector2(field.end.x - 1, y), lattice)
	var frame := PackedVector2Array([field.position + Vector2(10, 0), Vector2(field.end.x - 10, field.position.y),
		Vector2(field.end.x, field.position.y + 10), field.end - Vector2(0, 10), field.end - Vector2(10, 0),
		Vector2(field.position.x + 10, field.end.y), Vector2(field.position.x, field.end.y - 10),
		field.position + Vector2(0, 10), field.position + Vector2(10, 0)])
	draw_polyline(frame, Color(0.22, 0.58, 0.8, 0.14), 5.0, true)
	draw_polyline(frame, Color("#2d6288"), 1.25, true)
	if is_instance_valid(_root_badge) and WeaponTalentTree.is_valid(_shown_state):
		var y := _root_badge.position.y + _root_badge.size.y * 0.5
		var from := Vector2(ROOT_X + 47.0, y)
		var to := Vector2(TRACK_LEFT + 1.0, y)
		if _scroll.scroll_horizontal == 0:
			draw_line(from, to, Color(ROOT_INK, 0.14), 8.0, true)
			draw_line(from, to, ROOT_INK, 1.7, true)
		else:
			draw_circle(Vector2(TRACK_LEFT - 5, y), 1.5, Color(ROOT_INK, 0.60), true, -1, true)


func _draw_track() -> void:
	var font := get_theme_default_font()
	for index in _levels.size():
		var x := _levels[index]
		var title := "形态" if index == 0 else "第%d层" % index
		var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		_track.draw_string(font, Vector2(x - w * 0.5, 17), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#87aac5"))
		_track.draw_line(Vector2(x - 16, 25), Vector2(x + 16, 25), Color("#407ca1"), 1.0, true)
	for lit_pass in [false, true]:
		for link in _links:
			if link.lit != lit_pass:
				continue
			var points: PackedVector2Array = link.points
			var color: Color = link.ink
			if link.lit:
				_track.draw_polyline(points, Color(color, 0.09), 10.0, true)
				_track.draw_polyline(points, Color(color, 0.20), 5.0, true)
				_track.draw_polyline(points, color.lerp(Color.WHITE, 0.20), 1.8, true)
			else:
				_track.draw_polyline(points, color, 1.15, true)
