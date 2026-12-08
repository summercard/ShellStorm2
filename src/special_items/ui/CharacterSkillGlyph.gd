class_name CharacterSkillGlyph
extends RefCounted
## 角色天赋技能共用的纯矢量符号，不绘制外框。

const EMERGENCY_SCREEN := "special_emergency_screen"
const CRYO_PULSE := "special_cryo_pulse"
const SCAN_BEACON := "special_scan_beacon"

static func contains(skill_id: String) -> bool:
	return skill_id in [EMERGENCY_SCREEN, CRYO_PULSE, SCAN_BEACON]

static func color_for(skill_id: String) -> Color:
	match skill_id:
		EMERGENCY_SCREEN:
			return Color("8bd8ff")
		CRYO_PULSE:
			return Color("a8efff")
		SCAN_BEACON:
			return Color("d7c0ff")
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
