extends Panel
## One floating preview per tree. It ignores pointer events so it cannot break hover.

const ATTACK := preload("res://src/ui/weapon_build/WeaponTalentAttackPreview.gd")
const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
# The annotated location is relative to the graph, not to the window pixels.
const PREFERRED_X := 0.44
const PREVIEW_WIDTH := 332.0
const EDGE_GAP := 8.0
const TOP_GAP := 2.0
const BUTTON_GAP := 8.0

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
var _fit_scale := 1.0


func _ready() -> void:
	name = "TalentHoverPreview"
	z_index = 5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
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


func show_inspection(row: Dictionary, comparison: Dictionary, ink: Color, anchor: Vector2, bounds: Vector2, protected: Array[Rect2]) -> void:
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
	var width := 398.0 if _skill_name.visible else (PREVIEW_WIDTH if _attack.visible else 314.0)
	# Keep the content legible; compact screens fit the whole panel rather than clipping text.
	var minimum_width := 284.0 if _attack.visible else 200.0
	_layout_content(clampf(bounds.x - 2.0 * EDGE_GAP, minimum_width, width))
	var placement := _place(bounds, protected)
	if not placement.has_area():
		_finish_hiding()
		return
	_fit_scale = placement.size.x / size.x
	var switching := not _has_anchor or _anchor.distance_to(anchor) > 4.0
	_anchor = anchor
	_has_anchor = true
	# Scale and fade in place. The animated rectangle stays inside its safe final footprint.
	pivot_offset = Vector2.ZERO
	position = placement.position
	var target_scale := Vector2.ONE * _fit_scale
	if switching:
		scale = target_scale * (1.0 if reduced else 0.86)
		modulate.a = minf(old_alpha, 0.18)
	else:
		scale = scale.min(target_scale)
	show()
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "scale", target_scale, 0.19 if not reduced else 0.08)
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
	_motion.tween_property(self, "scale", scale.min(Vector2.ONE * _fit_scale * (1.0 if reduced else 0.87)), 0.16)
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


func _place(bounds: Vector2, protected: Array[Rect2]) -> Rect2:
	var area := Rect2(Vector2(EDGE_GAP, TOP_GAP), bounds - Vector2(2.0 * EDGE_GAP, TOP_GAP + EDGE_GAP))
	if not area.has_area():
		return Rect2()
	var limit := minf(1.0, minf(area.size.x / size.x, area.size.y / size.y))
	var blocked: Array[Rect2] = []
	for rect: Rect2 in protected:
		var padded := rect.grow(BUTTON_GAP).intersection(area)
		if padded.has_area():
			blocked.append(padded)
	var preferred := Vector2(bounds.x * PREFERRED_X, area.position.y).clamp(area.position, area.end - size * limit)
	var fit := _scale_at(preferred, area, blocked, limit)
	# Prefer the author's annotated upper location if it can hold a readable preview.
	if fit >= limit * 0.80:
		return Rect2(preferred, size * fit)
	# Longer descriptions or an upper-lane route may need a neighboring free rectangle.
	# All candidates come from actual protected edges, not hard-coded screen coordinates.
	for ratio: float in [1.0, 0.90, 0.80, 0.70, 0.60]:
		var extent := size * limit * ratio
		var high := area.end - extent
		var xs: Array[float] = [clampf(preferred.x, area.position.x, high.x), area.position.x, high.x]
		var ys: Array[float] = [area.position.y, high.y]
		for rect: Rect2 in blocked:
			xs.append(clampf(rect.position.x - extent.x, area.position.x, high.x))
			xs.append(clampf(rect.end.x, area.position.x, high.x))
			ys.append(clampf(rect.position.y - extent.y, area.position.y, high.y))
			ys.append(clampf(rect.end.y, area.position.y, high.y))
		var best := Rect2()
		var best_cost := INF
		for x: float in xs:
			for y: float in ys:
				var at := Vector2(x, y)
				if _scale_at(at, area, blocked, limit) + 0.0001 < limit * ratio:
					continue
				var cost := absf(x - preferred.x) + absf(y - preferred.y) * 1.4
				if cost < best_cost:
					best_cost = cost
					best = Rect2(at, extent)
		if best.has_area():
			return best
	return Rect2()


func _scale_at(at: Vector2, area: Rect2, blocked: Array[Rect2], limit: float) -> float:
	# The preview expands from its top-left corner; either its right or bottom edge
	# must stop before each protected rectangle. This also bounds every tween frame.
	var fit := minf(limit, minf((area.end.x - at.x) / size.x, (area.end.y - at.y) / size.y))
	for rect: Rect2 in blocked:
		if rect.end.x <= at.x or rect.end.y <= at.y:
			continue
		fit = minf(fit, maxf((rect.position.x - at.x) / size.x, (rect.position.y - at.y) / size.y))
	return maxf(0.0, fit)
