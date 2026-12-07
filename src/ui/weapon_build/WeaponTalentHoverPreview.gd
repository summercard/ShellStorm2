extends Panel
## One floating preview per tree. It ignores pointer events so it cannot break hover.

const ATTACK := preload("res://src/ui/weapon_build/WeaponTalentAttackPreview.gd")
const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")

var _title: Label
var _description: Label
var _skill_name: Label
var _skill_icon: Control
var _art_host: Control
var _art: TextureRect
var _art_fallback: Control
var _attack: ATTACK
var _style: StyleBoxFlat
var _motion: Tween
var _anchor := Vector2.ZERO
var _has_anchor := false


func _ready() -> void:
	name = "TalentHoverPreview"
	z_index = 5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = StyleBoxFlat.new()
	_style.bg_color = Color("#081726")
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(5)
	_style.shadow_color = Color(0.01, 0.06, 0.13, 0.87)
	_style.shadow_size = 10
	add_theme_stylebox_override("panel", _style)
	_art_host = Control.new()
	_art_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_host.position = Vector2(12, 10)
	_art_host.size = Vector2(73, 105)
	add_child(_art_host)
	_art = FateCardView.build_art_layer(_art_host, null, false, "TalentCardFace")
	_art_fallback = TOTEM.new()
	_art_host.add_child(_art_fallback)
	_art_fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = _label(18)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_description = _label(14)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skill_icon = TOTEM.new()
	_skill_icon.size = Vector2.ONE * 25
	add_child(_skill_icon)
	_skill_name = _label(13)
	_skill_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_attack = ATTACK.new()
	_attack.name = "AttackPreview"
	add_child(_attack)
	modulate.a = 0.0
	hide()


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", UIPalette.PRISM_TEXT)
	add_child(label)
	return label


func show_inspection(row: Dictionary, comparison: Dictionary, ink: Color, anchor: Vector2, bounds: Vector2) -> void:
	var reduced := bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	var old_alpha := modulate.a
	_cancel_motion()
	_title.text = str(row.get("name", ""))
	_title.add_theme_color_override("font_color", ink.lerp(Color.WHITE, 0.44))
	_description.text = str(row.get("description", ""))
	var card_id := str(row.get("card_id", ""))
	_art_host.visible = not card_id.is_empty()
	if _art_host.visible:
		var card := FateCardPresets.get_by_card_id(card_id)
		_art.texture = FateCardView.art_for(card)
		_art.rotation = PI if bool(row.get("reversed", false)) else 0.0
		_art.visible = _art.texture != null
		_art_fallback.visible = not _art.visible
		_art_fallback.call("set_mark", str(row.get("mark", "◇")), ink, false, true)
	var skill_id := str(row.get("skill_id", ""))
	var definition := SpecialItemCatalog.get_item(skill_id) if not skill_id.is_empty() else {}
	_skill_icon.visible = not definition.is_empty()
	_skill_name.visible = _skill_icon.visible
	if _skill_name.visible:
		_skill_icon.call("set_skill", skill_id, false, true)
		_skill_icon.call("set_accent", ink)
		_skill_name.text = "%s · %s" % [definition.name, definition.description]
	_attack.set_comparison(comparison)
	_style.border_color = Color(ink, 0.78)
	_layout_content(minf(bounds.x - 16.0, 398.0 if not comparison.is_empty() else 314.0))
	var target := _place(anchor, bounds)
	var switching := not _has_anchor or _anchor.distance_to(anchor) > 4.0
	_anchor = anchor
	_has_anchor = true
	pivot_offset = (anchor - target).clamp(Vector2.ZERO, size)
	if switching:
		position = target + (Vector2.ZERO if reduced else Vector2(0, 6 if anchor.y > target.y else -6))
		scale = Vector2.ONE * (1.0 if reduced else 0.86)
		modulate.a = minf(old_alpha, 0.18)
	show()
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "position", target, 0.19 if not reduced else 0.08)
	_motion.tween_property(self, "scale", Vector2.ONE, 0.19 if not reduced else 0.08)
	_motion.tween_property(self, "modulate:a", 1.0, 0.15 if not reduced else 0.08)


func _layout_content(width: float) -> void:
	var x := 97.0 if _art_host.visible else 12.0
	var text_width := width - x - 12.0
	var y := 9.0
	y = _place_label(_title, Vector2(x, y), text_width) + 3.0
	y = _place_label(_description, Vector2(x, y), text_width)
	if _skill_name.visible:
		_skill_icon.position = Vector2(x - 2.0, y + 4.0)
		y = maxf(_place_label(_skill_name, Vector2(x + 29.0, y + 7.0), text_width - 29.0), y + 29.0)
	if _attack.visible:
		_attack.position = Vector2(x, y + 7.0)
		_attack.size = Vector2(text_width, 67.0)
		y = _attack.position.y + _attack.size.y
	if _art_host.visible:
		y = maxf(y, _art_host.position.y + _art_host.size.y)
	size = Vector2(width, y + 10.0)


func _place_label(label: Label, location: Vector2, width: float) -> float:
	label.position = location
	label.size = Vector2(width, 1.0)
	var lines := label.get_line_count()
	var spacing := label.get_theme_constant("line_spacing")
	label.size.y = maxf(1.0, float(lines) * label.get_line_height() + maxi(0, lines - 1) * spacing + 2.0)
	return location.y + label.size.y


func dismiss(immediate := false) -> void:
	_cancel_motion()
	if not visible or immediate:
		_finish_hiding()
		return
	var reduced := bool(ProjectSettings.get_setting("accessibility/reduce_motion", false))
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "scale", Vector2.ONE * (1.0 if reduced else 0.87), 0.16)
	_motion.tween_property(self, "modulate:a", 0.0, 0.16)
	_motion.finished.connect(_finish_hiding)


func _cancel_motion() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null


func _finish_hiding() -> void:
	_has_anchor = false
	hide()
	modulate.a = 0.0
	_attack.set_comparison({})


func _place(anchor: Vector2, bounds: Vector2) -> Vector2:
	var above := anchor.y - size.y - 28.0
	var below := anchor.y + 28.0
	var y := below if above < 6.0 and below + size.y <= bounds.y - 5.0 else above
	return Vector2(clampf(anchor.x - size.x * 0.5, 8.0, maxf(8.0, bounds.x - size.x - 8.0)),
		clampf(y, 5.0, maxf(5.0, bounds.y - size.y - 5.0)))
