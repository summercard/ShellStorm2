class_name CharacterSkillGlyph
extends RefCounted
## 角色天赋技能共用的纯矢量符号，不绘制外框。

const EMERGENCY_SCREEN := "special_emergency_screen"
const CRYO_PULSE := "special_cryo_pulse"
const SCAN_BEACON := "special_scan_beacon"
const DESIGN_SKILL_IDS := [
	"special_nanite_return", "special_reserve_shell", "special_stasis_shell", "special_phase_mist",
	"special_pulse_orb", "special_heavy_energy", "special_resonance_field", "special_arc_link", "special_mag_overclock",
	"special_drive_boost", "special_phase_step", "special_echo_clone",
]

static func contains(skill_id: String) -> bool:
	return skill_id in [EMERGENCY_SCREEN, CRYO_PULSE, SCAN_BEACON] or skill_id in DESIGN_SKILL_IDS

static func color_for(skill_id: String) -> Color:
	match skill_id:
		EMERGENCY_SCREEN:
			return Color("8bd8ff")
		CRYO_PULSE:
			return Color("a8efff")
		SCAN_BEACON:
			return Color("d7c0ff")
		"special_nanite_return", "special_reserve_shell", "special_stasis_shell", "special_phase_mist":
			return Color("ffb348")
		"special_pulse_orb", "special_heavy_energy", "special_resonance_field", "special_arc_link", "special_mag_overclock":
			return Color("ff8f79")
		"special_drive_boost", "special_phase_step", "special_echo_clone":
			return Color("b28aff")
	return Color.WHITE

static func draw(c: CanvasItem, at: Vector2, radius: float, skill_id: String, ink: Color) -> void:
	if c == null or radius <= 1.0 or not contains(skill_id):
		return
	var line_width := maxf(1.5, radius * 0.09)
	var core := Color(ink, ink.a * 0.95)
	match skill_id:
		EMERGENCY_SCREEN:
			var shield := PackedVector2Array([
				at + Vector2(0.0, -radius * 0.78),
				at + Vector2(radius * 0.68, -radius * 0.45),
				at + Vector2(radius * 0.56, radius * 0.32),
				at + Vector2(0.0, radius * 0.78),
				at + Vector2(-radius * 0.56, radius * 0.32),
				at + Vector2(-radius * 0.68, -radius * 0.45),
			])
			c.draw_colored_polygon(shield, Color(core, core.a * 0.16))
			c.draw_polyline(PackedVector2Array([shield[0], shield[1], shield[2], shield[3], shield[4], shield[5], shield[0]]), core, line_width, true)
			c.draw_line(at + Vector2(0.0, -radius * 0.35), at + Vector2(0.0, radius * 0.38), core, line_width, true)
			c.draw_line(at + Vector2(-radius * 0.30, 0.0), at + Vector2(radius * 0.30, 0.0), core, line_width, true)
		CRYO_PULSE:
			for arm in 6:
				var direction := Vector2.UP.rotated(TAU * float(arm) / 6.0)
				var tip := at + direction * radius * 0.78
				var shoulder := at + direction * radius * 0.28
				c.draw_line(shoulder, tip, core, line_width, true)
				var side := direction.orthogonal() * radius * 0.16
				c.draw_line(tip, tip - direction * radius * 0.18 + side, core, line_width, true)
				c.draw_line(tip, tip - direction * radius * 0.18 - side, core, line_width, true)
			c.draw_circle(at, radius * 0.18, Color(core, core.a * 0.35))
		SCAN_BEACON:
			for ring: float in [0.38, 0.65, 0.92]:
				c.draw_arc(at, radius * ring, -PI * 0.82, PI * 0.82, 24, Color(core, core.a * (0.82 - ring * 0.3)), line_width, true)
			c.draw_line(at + Vector2(-radius * 0.82, 0.0), at + Vector2(radius * 0.82, 0.0), core, line_width, true)
			c.draw_line(at + Vector2(0.0, radius * 0.82), at + Vector2(radius * 0.18, -radius * 0.12), core, line_width, true)
		_:
			# Draft r11 abilities still need a readable identity in the Y tree.
			# Their glyph is presentation-only until their action owner is wired.
			if skill_id in ["special_nanite_return", "special_reserve_shell", "special_stasis_shell", "special_phase_mist"]:
				c.draw_arc(at, radius * 0.62, 0.0, TAU * 0.78, 24, core, line_width, true)
				c.draw_arc(at, radius * 0.34, PI, PI + TAU * 0.72, 20, Color(core, core.a * 0.62), line_width, true)
				c.draw_circle(at, radius * 0.13, Color(core, core.a * 0.35))
			elif skill_id in ["special_pulse_orb", "special_heavy_energy", "special_resonance_field", "special_arc_link", "special_mag_overclock"]:
				var bolt := PackedVector2Array([
					at + Vector2(-radius * 0.20, -radius * 0.82),
					at + Vector2(radius * 0.18, -radius * 0.14),
					at + Vector2(-radius * 0.02, -radius * 0.14),
					at + Vector2(radius * 0.22, radius * 0.82),
					at + Vector2(-radius * 0.30, radius * 0.06),
					at + Vector2(-radius * 0.08, radius * 0.06),
				])
				c.draw_polyline(bolt, core, line_width, true)
				c.draw_circle(at, radius * 0.16, Color(core, core.a * 0.32))
			else:
				var arrow := PackedVector2Array([
					at + Vector2(-radius * 0.72, radius * 0.30),
					at + Vector2(radius * 0.12, -radius * 0.46),
					at + Vector2(radius * 0.72, radius * 0.30),
				])
				c.draw_polyline(arrow, core, line_width, true)
				c.draw_circle(at, radius * 0.14, Color(core, core.a * 0.35))
