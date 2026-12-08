extends Control
## Shared 2D badge for the special-skill picker, equipment slot, and HUD.
const CHARACTER_GLYPH := preload("res://src/special_items/ui/CharacterSkillGlyph.gd")
const ATLAS := preload("res://assets/art/ui/special_items/runtime/ui_skill_totem_atlas.png")
const CELL := 128
const ATLAS_COLUMNS := 4
const HEX_ANGLE := TAU / 6.0
const BRANCH_INK := {
	"special_grenade": Color("ffc478"),
	"special_molotov": Color("ff947b"),
	"special_gasoline": Color("70e1c8"),
}
const GLYPHS := {
	"special_grenade": 0, "special_molotov": 1, "special_gasoline": 2,
	"special_talent_blast": 0, "special_talent_pulse": 0, "special_talent_sentry": 1,
}
const LOCK_INK := Color("a5a5a5")
const SPENT_INK := Color("747474")
const COOLDOWN_SHADER_CODE := """
shader_type canvas_item;

uniform float fill_progress;
uniform vec2 icon_top_and_height;
varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	// UI coordinates grow downward. Measure the sweep from the bottom tip.
	float up = 1.0 - clamp((local_y - icon_top_and_height.x) / max(icon_top_and_height.y, 1.0), 0.0, 1.0);
	float feather = 0.04;
	float front = mix(-feather, 1.0 + feather, fill_progress);
	float filled = smoothstep(up - feather, up + feather, front);
	float tone = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	// Preserve alpha: the fill colors only the hex, its rims and the existing glyph.
	COLOR.rgb = vec3(mix(0.025 + tone * 0.44, 0.075 + tone * 0.87, filled));
}
"""

enum ActionState { READY, COOLING, SPENT }
static var _cooldown_shader: Shader

class HexButton extends Button:
	var hit_shape: Callable

	func _init() -> void:
		var empty := StyleBoxEmpty.new()
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, empty)

	func _has_point(point: Vector2) -> bool:
		return hit_shape.is_valid() and Geometry2D.is_point_in_polygon(point, hit_shape.call())

var _skill_id := ""
var _locked := false
var _equipped := false
var _has_caption := false
var _mark := ""
var _mark_ink := Color.WHITE
var _accent := Color.TRANSPARENT
var _target: BaseButton
var _action_state := ActionState.READY
var _cooldown_fill := 0.0
var _cooldown_material: ShaderMaterial

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	resized.connect(_on_resized)
	_target = get_parent() as BaseButton
	if _target != null:
		_target.mouse_entered.connect(queue_redraw)
		_target.mouse_exited.connect(queue_redraw)
		_target.focus_entered.connect(queue_redraw)
		_target.focus_exited.connect(queue_redraw)
		_target.button_down.connect(queue_redraw)
		_target.button_up.connect(queue_redraw)

func set_skill(skill_id: String, locked := false, equipped := false, has_caption := false) -> void:
	_skill_id = skill_id
	_locked = locked
	_equipped = equipped and not locked
	_has_caption = has_caption
	_mark = ""
	_accent = Color.TRANSPARENT
	queue_redraw()


func set_mark(mark: String, ink: Color, locked := false, equipped := false) -> void:
	set_skill("talent_mark", locked, equipped)
	_mark = mark
	_mark_ink = ink


func set_accent(ink: Color) -> void:
	_accent = ink
	queue_redraw()

func set_action_state(state: ActionState, cooldown_fill := 0.0) -> void:
	var fill := clampf(cooldown_fill, 0.0, 1.0) if state == ActionState.COOLING else 0.0
	if _action_state == state and _cooldown_fill == fill:
		return
	var state_changed := _action_state != state
	_action_state = state
	_cooldown_fill = fill
	if state == ActionState.COOLING:
		if _cooldown_material == null:
			if _cooldown_shader == null:
				_cooldown_shader = Shader.new()
				_cooldown_shader.code = COOLDOWN_SHADER_CODE
			_cooldown_material = ShaderMaterial.new()
			_cooldown_material.shader = _cooldown_shader
		if state_changed:
			material = _cooldown_material
			_update_cooldown_bounds()
		_cooldown_material.set_shader_parameter("fill_progress", _cooldown_fill)
	elif state_changed:
		material = null
	if state_changed:
		queue_redraw()

func _on_resized() -> void:
	if _action_state == ActionState.COOLING:
		_update_cooldown_bounds()
	queue_redraw()

func _update_cooldown_bounds() -> void:
	var radius := _get_radius()
	_cooldown_material.set_shader_parameter("icon_top_and_height", Vector2(size.y * 0.5 - radius, radius * 2.0))

func get_hexagon() -> PackedVector2Array:
	return _points(_get_radius())

func get_icon_snapshot() -> Dictionary:
	return {"skill_id": _skill_id, "glyph_index": int(GLYPHS.get(_skill_id, -1)), "character_glyph": CHARACTER_GLYPH.contains(_skill_id), "locked": _locked,
		"ink": _get_ink(), "mark": _mark, "vertices": get_hexagon(), "action_state": _action_state, "cooldown_fill": _cooldown_fill}

func _get_ink() -> Color:
	if _locked:
		return LOCK_INK
	if _action_state == ActionState.SPENT:
		return SPENT_INK
	if _accent.a > 0.0:
		return _accent
	if _skill_id == "talent_mark":
		return _mark_ink
	if CHARACTER_GLYPH.contains(_skill_id):
		return CHARACTER_GLYPH.color_for(_skill_id)
	return BRANCH_INK.get(_skill_id, UIPalette.PRISM_TEXT)

func _get_radius() -> float:
	return maxf(0.0, minf(size.y * 0.5, size.x / sqrt(3.0)) - 4.0)

func _points(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var center := size * 0.5
	for side in 6:
		points.append(center + Vector2.UP.rotated(side * HEX_ANGLE) * radius)
	return points

func _draw_ring(radius: float, color: Color, thickness: float) -> void:
	if radius <= 0.0:
		return
	var line := _points(radius)
	line.append(line[0])
	draw_polyline(line, color, thickness, true)

func _draw() -> void:
	var radius := _get_radius()
	if _skill_id.is_empty() or radius <= 4.0:
		return
	var hovered := _target != null and _target.is_hovered()
	var focused := _target != null and _target.has_focus()
	var ink := _get_ink()
	var edge := UIPalette.TEXT_GOLD if _equipped and _accent.a == 0.0 else ink
	var muted := _locked or _action_state == ActionState.SPENT
	var surface := Color("151515") if muted else Color("111a26").lerp(ink, 0.13 if hovered or focused else 0.055)
	if _target != null and _target.is_pressed() and not muted:
		surface = surface.lerp(ink, 0.12)
	draw_colored_polygon(get_hexagon(), surface)
	_draw_ring(radius, Color(edge, 0.92 if _equipped or hovered else 0.62), 2.0 if _equipped else 1.15)
	if _has_caption or radius > 24.0:
		_draw_ring(radius - 4.5, Color(edge, 0.20), 1.0)
	if focused:
		_draw_ring(radius + 2.8, LOCK_INK if _locked else UIPalette.PRISM_TEXT, 1.4)
	if not _mark.is_empty():
		var font := get_theme_default_font()
		var font_size := maxi(10, int(radius * 0.72))
		var width := font.get_string_size(_mark, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, size * 0.5 + Vector2(-width * 0.5, (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5), _mark, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
		return
	if CHARACTER_GLYPH.contains(_skill_id):
		CHARACTER_GLYPH.draw(self, size * 0.5 + (Vector2.UP * radius * 0.20 if _has_caption else Vector2.ZERO), radius * 0.58, _skill_id, ink)
		return
	var glyph := int(GLYPHS.get(_skill_id, -1))
	if glyph < 0:
		return
	var width := radius * (1.36 if _has_caption else 1.57)
	var center := size * 0.5
	if _has_caption:
		center.y -= radius * 0.22
	var cell := Vector2(glyph % ATLAS_COLUMNS, floori(float(glyph) / ATLAS_COLUMNS)) * CELL
	draw_texture_rect_region(ATLAS, Rect2(center - Vector2.ONE * width * 0.5, Vector2.ONE * width), Rect2(cell, Vector2.ONE * CELL), ink)
