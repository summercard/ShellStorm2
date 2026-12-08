class_name SpecialItemEquipmentSlot
extends VBoxContainer
## Slot and nested picker are views. They never move items or own gameplay state.
const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
const TILE_SIZE := 80
const TILE_GAP := 10
const GRID_COLUMNS := 6
const VISIBLE_GRID_ROWS := 3
const LOCK_TEXT := Color(0.70, 0.70, 0.70)

var controller: SpecialItemController3D
var _layer: Control
var _button: TOTEM.HexButton
var _icon: TOTEM
var _label: Label
var _shown_id := "?"
var _picker: Control
var _picker_choices: Dictionary = {}
var _hovered_skill := ""
var _detail_skill := ""
var _detail_name: Label
var _detail_state: Label
var _detail_uses: Label
var _detail_description: Label
var _notice: Label

func _ready() -> void:
	name = "SpecialItemEquipmentSlot"
	var title := Label.new()
	title.text = "特殊技能"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", UIPalette.TEXT_GOLD)
	title.add_theme_font_size_override("font_size", 12)
	add_child(title)
	_button = TOTEM.HexButton.new()
	_button.name = "SpecialItemButton"
	_button.custom_minimum_size = Vector2(50, 50)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button.pressed.connect(open_picker)
	add_child(_button)
	_icon = _attach_totem(_button)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.add_theme_font_size_override("font_size", 11)
	_button.add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.offset_right = -3
	_label.offset_bottom = -2
	refresh_context()

func configure(value: SpecialItemController3D, layer: Control = null) -> void:
	if controller != value:
		close_picker()
		if is_instance_valid(controller) and controller.changed.is_connected(_on_changed):
			controller.changed.disconnect(_on_changed)
		controller = value
		if is_instance_valid(controller):
			controller.changed.connect(_on_changed)
	_layer = layer
	refresh_context()

func open_picker() -> void:
	if is_instance_valid(_picker) or not is_instance_valid(controller) or not is_instance_valid(_layer):
		return
	if not is_visible_in_tree() or not controller.can_equip():
		return
	controller.refresh_base_selection()
	_picker = Control.new()
	_picker.name = "SpecialSkillPicker"
	_picker.z_index = 12
	_picker.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(_picker)
	_picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(UIPalette.PRISM_DIM.r, UIPalette.PRISM_DIM.g, UIPalette.PRISM_DIM.b, 0.68)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_picker.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "SkillPickerPanel"
	panel.add_theme_stylebox_override("panel", UIStyleFactory.make_prism_panel(true, 0.95))
	center.add_child(panel)
	UIStyleFactory.attach_prism_bracket_frame(panel, "solid", 24.0, 2.0, 0.0)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	margin.add_child(body)
	body.add_child(UIStyleFactory.make_prism_header("特殊技能", "99F · 基地整备", UIPalette.TEXT_GOLD, 22))
	body.add_child(_make_label("PickerHint", "点击已解锁的图标装备，回到基地自动补满。", "label", 14))
	body.add_child(UIStyleFactory.make_prism_rule(UIPalette.PRISM_LINE_FAINT))

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 18)
	body.add_child(split)
	var choices := controller.get_skill_choices()
	var columns := clampi(choices.size(), 1, GRID_COLUMNS)
	var tiles := _build_grid(split, choices, columns)
	var rule := ColorRect.new()
	rule.color = UIPalette.PRISM_LINE_FAINT
	rule.custom_minimum_size.x = 1.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(rule)
	_build_details(split)

	var close := Button.new()
	close.name = "CloseButton"
	close.text = "返回装备界面"
	UIStyleFactory.apply_prism_button(close, "ghost", 2, 15)
	close.pressed.connect(close_picker)
	close.focus_entered.connect(_on_picker_focus_entered)
	body.add_child(close)
	_link_picker_focus(tiles, columns, close)
	UiMenuFocus.ensure_focus(_picker)
	_refresh_picker_detail()

func _build_grid(parent: HBoxContainer, choices: Array[Dictionary], columns: int) -> Array[Button]:
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	parent.add_child(left)
	left.add_child(_make_label("GridCaption", "选择技能", "label", 13))
	var scroll := ScrollContainer.new()
	var row_count := maxi(1, ceili(float(choices.size()) / float(columns)))
	var visible_rows := mini(row_count, VISIBLE_GRID_ROWS)
	scroll.custom_minimum_size = Vector2(
		columns * TILE_SIZE + (columns - 1) * TILE_GAP,
		visible_rows * TILE_SIZE + (visible_rows - 1) * TILE_GAP + 4
	)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if row_count > visible_rows else ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	left.add_child(scroll)
	if row_count > visible_rows:
		scroll.custom_minimum_size.x += scroll.get_v_scroll_bar().get_combined_minimum_size().x

	var grid := GridContainer.new()
	grid.name = "SkillChoices"
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	grid.add_theme_constant_override("h_separation", TILE_GAP)
	grid.add_theme_constant_override("v_separation", TILE_GAP)
	scroll.add_child(grid)
	var tiles: Array[Button] = []
	for choice: Dictionary in choices:
		var skill_id := str(choice.skill_id)
		_picker_choices[skill_id] = choice
		tiles.append(_add_skill_tile(grid, skill_id, choice))
	return tiles

func _add_skill_tile(grid: GridContainer, skill_id: String, choice: Dictionary) -> Button:
	var unlocked := bool(choice.unlocked)
	var equipped := bool(choice.equipped) and unlocked
	var tile := TOTEM.HexButton.new()
	tile.name = skill_id
	tile.custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
	tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked and not equipped else Control.CURSOR_ARROW
	tile.accessibility_name = str(choice.name)
	tile.accessibility_description = "%s。%s。%s" % [_choice_state(choice), _choice_uses(choice), choice.description]
	tile.focus_entered.connect(_on_picker_focus_entered)
	tile.mouse_entered.connect(_on_picker_pointer_skill.bind(skill_id))
	tile.mouse_exited.connect(_on_picker_pointer_exit.bind(skill_id))
	tile.gui_input.connect(_on_tile_gui_input.bind(skill_id))
	# A locked badge stays focusable for inspection and never sends an equip command.
	if unlocked and not equipped:
		tile.pressed.connect(_choose.bind(skill_id))
	grid.add_child(tile)

	var has_caption := equipped or not unlocked
	var icon := _attach_totem(tile)
	icon.set_skill(skill_id, not unlocked, equipped, has_caption)
	if has_caption:
		var badge := _make_label("TileState", _choice_state(choice), "value", 11)
		badge.add_theme_color_override("font_color", UIPalette.TEXT_GOLD if equipped else LOCK_TEXT)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		badge.offset_top = -26.0
		badge.offset_bottom = -13.0
	return tile

static func _attach_totem(button: TOTEM.HexButton) -> TOTEM:
	var icon := TOTEM.new()
	icon.name = "SkillIcon"
	button.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.hit_shape = icon.get_hexagon
	return icon

static func _make_label(node_name: String, value: String, role: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIStyleFactory.apply_prism_label(label, role, 1, font_size)
	return label

func _build_details(parent: HBoxContainer) -> void:
	var details := VBoxContainer.new()
	details.name = "SkillDetails"
	details.custom_minimum_size.x = 310.0
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 7)
	parent.add_child(details)
	details.add_child(_make_label("DetailCaption", "技能说明", "label", 13))
	_detail_name = _make_label("SkillName", "", "value", 23)
	_detail_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(_detail_name)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 14)
	details.add_child(stats)
	_detail_state = _make_label("SkillState", "", "value", 13)
	stats.add_child(_detail_state)
	_detail_uses = _make_label("SkillUses", "", "label", 13)
	stats.add_child(_detail_uses)
	_detail_description = _make_label("SkillDescription", "", "value", 15)
	_detail_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Reserve space so moving the pointer between skills does not shift the grid.
	_detail_description.custom_minimum_size.y = 65.0
	details.add_child(_detail_description)
	_notice = _make_label("SkillNotice", "", "warn", 13)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size.y = 22.0
	details.add_child(_notice)

func _link_picker_focus(tiles: Array[Button], columns: int, close: Button) -> void:
	var count := tiles.size()
	if count == 0:
		close.focus_next = NodePath(".")
		close.focus_previous = NodePath(".")
		return
	var entry := tiles[0]
	for i: int in count:
		var tile := tiles[i]
		var col := i % columns
		var next_row := i - col + columns
		if bool(_picker_choices[str(tile.name)].equipped):
			entry = tile
		tile.focus_neighbor_left = tile.get_path_to(tiles[i - 1] if col > 0 else tile)
		tile.focus_neighbor_right = tile.get_path_to(tiles[i + 1] if col + 1 < columns and i + 1 < count else tile)
		tile.focus_neighbor_top = tile.get_path_to(tiles[i - columns] if i >= columns else tile)
		tile.focus_neighbor_bottom = tile.get_path_to(tiles[mini(i + columns, count - 1)] if next_row < count else close)
		tile.focus_next = tile.get_path_to(tiles[i + 1] if i + 1 < count else close)
		tile.focus_previous = tile.get_path_to(tiles[i - 1] if i > 0 else close)
	close.focus_neighbor_top = close.get_path_to(entry)
	close.focus_neighbor_left = NodePath(".")
	close.focus_neighbor_right = NodePath(".")
	close.focus_neighbor_bottom = NodePath(".")
	close.focus_next = close.get_path_to(tiles[0])
	close.focus_previous = close.get_path_to(tiles[count - 1])

func _on_tile_gui_input(event: InputEvent, skill_id: String) -> void:
	# Actual motion retakes the readout even if keyboard navigation left the mouse on this tile.
	if event is InputEventMouseMotion:
		_on_picker_pointer_skill(skill_id)

func _on_picker_pointer_skill(skill_id: String) -> void:
	if _hovered_skill != skill_id:
		_hovered_skill = skill_id
		_refresh_picker_detail()

func _on_picker_pointer_exit(skill_id: String) -> void:
	if _hovered_skill == skill_id:
		_hovered_skill = ""
		_refresh_picker_detail()

func _on_picker_focus_entered() -> void:
	_hovered_skill = ""
	_refresh_picker_detail()

func _refresh_picker_detail() -> void:
	if not is_picker_open() or _detail_name == null:
		return
	var skill_id := _hovered_skill
	if skill_id.is_empty():
		var focused := _picker.get_viewport().gui_get_focus_owner()
		if focused != null and _picker.is_ancestor_of(focused) and _picker_choices.has(str(focused.name)):
			skill_id = str(focused.name)
		else:
			skill_id = str(controller.get_snapshot().skill_id)
	var choice := _picker_choices.get(skill_id, {}) as Dictionary
	if _detail_skill != skill_id:
		_detail_skill = skill_id
		_notice.text = ""
	_detail_name.text = str(choice.get("name", "暂无可查看的技能"))
	_detail_description.text = str(choice.get("description", ""))
	_detail_state.text = _choice_state(choice) if not choice.is_empty() else ""
	_detail_uses.text = _choice_uses(choice) if not choice.is_empty() else ""
	if not choice.is_empty() and not bool(choice.unlocked):
		_detail_state.add_theme_color_override("font_color", LOCK_TEXT)
		if _notice.text.is_empty():
			_notice.text = "在 Y 角色天赋点亮后可装备。" if SpecialItemCatalog.is_character_ability(skill_id) else "点亮对应天赋后可装备。"
			_notice.add_theme_color_override("font_color", LOCK_TEXT)
	else:
		_detail_state.add_theme_color_override("font_color", UIPalette.TEXT_GOLD if bool(choice.get("equipped", false)) else UIPalette.PRISM_ACCENT)

static func _choice_state(choice: Dictionary) -> String:
	if not bool(choice.unlocked):
		return "未解锁"
	return "已装备" if bool(choice.equipped) else "可装备"

static func _choice_uses(choice: Dictionary) -> String:
	return "上限 %d %s" % [choice.max_uses, "份" if str(choice.skill_id) == SpecialItemCatalog.GASOLINE else "次"]

func is_picker_open() -> bool:
	return is_instance_valid(_picker) and _picker.is_visible_in_tree()

func close_picker(restore_focus := true) -> bool:
	if not is_instance_valid(_picker):
		return false
	_picker.hide()
	_picker.queue_free()
	_picker = null
	_picker_choices.clear()
	_hovered_skill = ""
	_detail_skill = ""
	_detail_name = null
	_detail_state = null
	_detail_uses = null
	_detail_description = null
	_notice = null
	if restore_focus and is_instance_valid(_button) and _button.is_visible_in_tree():
		_button.grab_focus()
	return true

func _choose(skill_id: String) -> void:
	if not is_picker_open() or not is_instance_valid(controller):
		return
	var result := controller.equip(skill_id)
	if bool(result.get("success", false)):
		close_picker()
		return
	_notice.text = str({
		"base_only": "只能在 99F 基地整备区更换。",
		"locked_skill": "这个技能尚未点亮。",
		"revision_conflict": "存档已变化，请关闭列表后重试。",
		"save_failed": "未能保存，原技能保持不变。",
	}.get(str(result.get("reason", "")), "无法装配，原技能保持不变。"))
	_notice.add_theme_color_override("font_color", UIPalette.PRISM_WARN)

func _on_changed(_state: Dictionary) -> void:
	refresh_context()

func refresh_context() -> void:
	if _label == null:
		return
	var state := controller.get_snapshot() if is_instance_valid(controller) else {}
	var skill_id := str(state.get("skill_id", ""))
	if skill_id != _shown_id:
		_shown_id = skill_id
		_icon.set_skill(skill_id)
	var binding := "未就绪" if skill_id.is_empty() else "%s %d/%d" % [state.name, state.remaining, state.max_uses]
	_label.text = "" if skill_id.is_empty() else "%d/%d" % [state.remaining, state.max_uses]
	_button.accessibility_name = "特殊技能：%s" % binding
	_button.accessibility_description = "点击查看可更换的技能。" if is_instance_valid(controller) and controller.can_equip() else "战局中只读；返回99F基地后可更换。"
	_button.tooltip_text = "%s\n%s" % [binding, _button.accessibility_description]
