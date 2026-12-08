extends Control

const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
signal inspected(slot_index: int)
var slot_index := 0
var record: Dictionary = {}
var pending := false
var occupied := false
var next_slot := false
var compact_display := false
var _art: Control
var _totem: Control
var _number: Label
var _effect_brief: Label
var _branch: Label
var _hover := false

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_entered.connect(func() -> void:
		_hover = true
		queue_redraw()
		inspected.emit(slot_index))
	mouse_exited.connect(func() -> void:
		_hover = false
		queue_redraw())
	focus_entered.connect(func() -> void:
		queue_redraw()
		inspected.emit(slot_index))
	focus_exited.connect(queue_redraw)
	resized.connect(_layout)

func configure(index: int, entry: Dictionary, card: FateCard, is_pending: bool, is_next: bool, branches: Array, compact_brief: String = "") -> void:
	slot_index = index
	record = entry.duplicate(true)
	pending = is_pending
	occupied = not entry.is_empty() and not pending
	next_slot = is_next
	tooltip_text = "%s · %s\n%s" % [card.card_name, card.orientation_name(), card.description] if occupied and card != null else ""
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_number = Label.new()
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_number.text = "%02d / %s" % [index, "同步中" if pending else ("已刻印" if occupied else ("下一槽" if next_slot else "未激活"))]
	if compact_display:
		_number.text = "%02d · %s" % [index, card.orientation_name() if occupied and card != null else ("可用" if next_slot else "空槽")]
		_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		accessibility_name = "%s · %s" % [_number.text, card.card_name] if card != null else _number.text
		accessibility_description = card.description if card != null else ""
	_number.clip_text = true
	_number.add_theme_font_size_override("font_size", 11)
	_number.add_theme_color_override("font_color", UIPalette.PRISM_ACCENT if next_slot else UIPalette.PRISM_LABEL)
	add_child(_number)
	_art = Control.new()
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	_totem = TOTEM.new()
	_totem.name = "FateSocketTotem"
	_art.add_child(_totem)
	_totem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stat := str(card.effect.get("weapon_talent_stat", "")) if card != null else ""
	var mark := str(WeaponTalentTree.LEGACY_STAT_GLYPHS.get(stat, card.orientation_symbol())) if occupied and card != null else ("+" if next_slot else "·")
	var ink := Color("ff6159")
	_totem.call("set_mark", mark, ink, not occupied, occupied)
	_totem.call("set_accent", ink)
	_effect_brief = Label.new()
	_effect_brief.name = "EffectBrief"
	_effect_brief.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effect_brief.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_effect_brief.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_effect_brief.autowrap_mode = TextServer.AUTOWRAP_OFF
	_effect_brief.max_lines_visible = 1
	_effect_brief.clip_text = true
	_effect_brief.add_theme_font_size_override("font_size", 11 if compact_display else 13)
	_effect_brief.add_theme_color_override("font_color", Color(0.95, 0.97, 0.99))
	if occupied:
		var brief := ""
		if card != null:
			brief = card.short_description if not stat.is_empty() else GameText.fate_effect_brief(card.get_stable_card_id(), card.is_reversed())
		_effect_brief.text = compact_brief if not compact_brief.is_empty() else brief
	_effect_brief.visible = not _effect_brief.text.is_empty()
	add_child(_effect_brief)
	_branch = Label.new()
	_branch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_branch.add_theme_font_size_override("font_size", 11)
	_branch.add_theme_color_override("font_color", Color(0.91, 0.76, 0.47))
	_branch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_branch.clip_text = true
	_branch.text = ""
	if not branches.is_empty() and occupied:
		var names: Array[String] = []
		for branch: Dictionary in branches:
			names.append(str(branch.get("display_name", "来源枪")))
		_branch.text = "来源模块 ×%d" % branches.size()
		_branch.tooltip_text = "同类共享来源 · 无逐槽映射\n" + "\n".join(names)
		_branch.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_branch)
	_layout()
	queue_redraw()

func _layout() -> void:
	if _art == null:
		return
	_number.position = Vector2(0, 0)
	_number.size = Vector2(size.x, 18)
	if compact_display:
		_art.position = Vector2(5, 19)
		_art.size = Vector2(maxf(1, size.x - 10), maxf(1, size.y - 36))
		_effect_brief.position = Vector2(0, _art.position.y + _art.size.y + 1)
		_effect_brief.size = Vector2(size.x, 16)
		return
	_art.position = Vector2(6, 22)
	var module_space := 22.0 if _branch != null and not _branch.text.is_empty() else 0.0
	# 20px 独立页脚留给作用短句，暖色分支计数再接在下面。
	_art.size = Vector2(maxf(1, size.x - 12), maxf(1, size.y - 22 - 20 - module_space - 6))
	var actual := Rect2(Vector2.ZERO, _art.size)
	_effect_brief.position = Vector2(0, _art.position.y + actual.end.y + 2)
	_effect_brief.size = Vector2(size.x, 20)
	_branch.position = Vector2(0, _effect_brief.position.y + 20)
	_branch.size = Vector2(size.x, module_space)
	_branch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_branch.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func get_art_global_rect() -> Rect2:
	if _totem == null:
		return get_global_rect()
	var points := _totem.call("get_hexagon") as PackedVector2Array
	var transform := _totem.get_global_transform()
	var bounds := Rect2(transform * points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(transform * point)
	return bounds

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		inspected.emit(slot_index)
	if event.is_action_pressed("ui_accept"):
		inspected.emit(slot_index)
		accept_event()

func _draw() -> void:
	if _art == null:
		return
	if not _branch.text.is_empty():
		var y := _branch.position.y
		var module_color := Color(0.91, 0.76, 0.47, 0.70)
		var branch_box := Rect2(Vector2(-2, y), Vector2(size.x + 4, 22))
		draw_rect(branch_box, Color(0.16, 0.13, 0.08, 0.55))
		draw_line(branch_box.position, Vector2(branch_box.end.x, y), module_color, 1.0)
		draw_line(branch_box.position, branch_box.position + Vector2(0, 9), module_color, 1.5)
		draw_line(Vector2(branch_box.end.x, y), Vector2(branch_box.end.x, y + 9), module_color, 1.5)
