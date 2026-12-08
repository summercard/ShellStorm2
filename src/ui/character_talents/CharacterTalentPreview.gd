extends Control

const Art = preload("res://src/ui/character_talents/CharacterTalentArt.gd")
const DESIGN_SIZE := Vector2(260, 156)
const FADE_TIME := 0.16
const LOOP_TIME := 3.4
const STILL_PHASE := 0.5
const WHITE := UIPalette.PRISM_TEXT
const SOFT := UIPalette.PRISM_LABEL
const GLASS := UIPalette.PRISM_INK

var _rule_style := UIStyleFactory.make_prism_separator_style()
var _diagram_style := UIStyleFactory.make_prism_panel(false)

# 数据表只定义显示名称、绘图族和数值单位。触发条件直接使用目录原文。
const EFFECT_VIEWS := {
	"max_hp": ["最大生命", "vital", "+"],
	"healing": ["有效治疗量", "vital", "+%"],
	"incoming_guard": ["所受伤害", "guard", "−%"],
	"front_guard": ["正面所受伤害", "guard", "−%"],
	"low_hp_guard": ["低生命时受伤", "guard", "−%"],
	"emergency_guard": ["额外所受伤害", "guard", "−%"],
	"repeat_guard": ["再次受击伤害", "guard", "−%"],
	"entry_guard": ["入房所受伤害", "guard", "−%"],
	"dash_guard": ["冲刺后所受伤害", "guard", "−%"],
	"repeat_recoil": ["再次受击击退", "guard", "−%"],
	"low_hp_move": ["地面移速", "route", "+%"],
	"load_relief": ["行走移速惩罚", "route", "−%"],
	"move": ["地面移速", "route", "+%"],
	"dash_cycle": ["冷却返还", "route", "+%"],
	"reverse_move": ["反向起步移速", "route", "+%"],
	"dash_exit_move": ["冲刺后地面移速", "route", "+%"],
	"retreat_move": ["后撤地面移速", "route", "+%"],
	"dash_lateral": ["侧冲后地面移速", "route", "+%"],
	"lit_move": ["亮灯移动速度", "route", "+%"],
	"landing": ["着地恢复时长", "route", "−%"],
	"turn_move": ["转向地面移速", "route", "+%"],
	"dash_turn": ["冲刺转向移速", "route", "+%"],
	"recovery_move": ["恢复后地面移速", "route", "+%"],
	"light_start": ["首秒耗电", "lamp", "−%"],
	"light_drain": ["持续耗电", "lamp", "−%"],
	"light_capacity": ["灯电容量", "lamp", "+%"],
	"light_eta": ["剩余照明时间", "lamp", "时间显示"],
	"low_light_drain": ["低电额外耗电", "lamp", "−%"],
	"light_restart": ["首秒额外耗电", "lamp", "−%"],
	"battery_warning": ["低电提示", "lamp", "高对比"],
	"battery_receipt": ["充电回执", "lamp", "实际返还"],
	"stationary_drain": ["站定额外耗电", "lamp", "−%"],
	"patrol_drain": ["巡检额外耗电", "lamp", "−%"],
	"critical_drain": ["临界额外耗电", "lamp", "−%"],
	"battery_forecast": ["剩余照明时间", "lamp", "分段预计"],
	"dim_stabilizer": ["低电光强下限", "lamp", "+pp"],
	"battery_inspect": ["站定读数", "lamp", "档位 / 耗电率"],
}

var _current: Dictionary = {}
var _previous: Dictionary = {}
var _phase := STILL_PHASE
var _previous_phase := STILL_PHASE
var _fade := 1.0
var _reduced := false
var _animate := true
var _last_tick_usec := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func _enter_tree() -> void:
	_sync_processing()


func _ready() -> void:
	visibility_changed.connect(_sync_processing)
	resized.connect(queue_redraw)


func _exit_tree() -> void:
	_finish_fade()
	set_process(false)


func present(node: Dictionary, accent: Color, reduced: bool, animate: bool = true) -> void:
	var frozen := node.duplicate(true)
	var id := str(frozen.get("id", ""))
	var changed := id != str(_current.get("id", ""))
	_reduced = reduced
	_animate = animate
	if changed:
		if reduced or not animate or not is_visible_in_tree():
			_finish_fade()
		else:
			_previous = _current
			_previous_phase = _phase
			_fade = 0.0
		_phase = STILL_PHASE
		_last_tick_usec = Time.get_ticks_usec()
	_current = _make_view(frozen, id, accent)
	_sync_processing()
	queue_redraw()


func get_visual_snapshot() -> Dictionary:
	return {
		"selected_id": _current.get("id", ""),
		"effect_type": _current.get("effect_type", ""),
		"effect_params": _current.get("params", {}).duplicate(true),
		"description": _current.get("description", ""),
		"skill_id": _current.get("skill_id", ""),
		"skill_preview": _current.get("skill_preview", {}).duplicate(true),
		"topic": _current.get("topic", ""),
		"value": _current.get("value", ""),
		"previous_id": _previous.get("id", ""),
		"phase": _phase,
		"transition": _fade,
		"reduced": _reduced,
		"processing": is_processing(),
	}


func _make_view(node: Dictionary, id: String, accent: Color) -> Dictionary:
	var topic := str(node.get("topic", ""))
	var effect_type := ""
	var params: Dictionary = {}
	var effects: Array = node.get("effects", [])
	if not effects.is_empty():
		var first: Dictionary = effects[0]
		effect_type = str(first.get("effect_type", ""))
		params = first.get("params", {})
	var description := str(node.get("description", ""))
	var skill_id := Art.skill_id_for(node)
	if not skill_id.is_empty():
		var skill_preview: Dictionary = node.get("skill_preview", {})
		var duration := float(skill_preview.get("duration", 0.0))
		var max_uses := int(skill_preview.get("max_uses", 0))
		return {"id": id, "effect_type": effect_type, "params": params, "topic": topic,
			"description": str(skill_preview.get("description", description)),
			"family": "skill", "skill_id": skill_id, "skill_preview": skill_preview,
			"accent": Art.SKILL_GLYPH.color_for(skill_id), "label": Art.skill_name_for(node),
			"value": ("持续 %s 秒" % String.num(duration, 2)) if duration > 0.0 else "",
			"unit": ("每次行动 %d 次" % max_uses) if max_uses > 0 else ""}
	var detail: Array = EFFECT_VIEWS.get(effect_type, ["效果详情", "", ""])
	var mode: String = detail[2]
	var value := mode
	var unit := ""
	if mode.begins_with("+") or mode.begins_with("−"):
		value = ""
		var amount: Variant = params.get("amount")
		if amount is float or amount is int:
			var multiplier := 100.0 if mode.length() > 1 else 1.0
			# 只去掉小数末尾的零，不改写目录中的符号、单位或触发条件。
			var digits := ("%.6f" % (float(amount) * multiplier)).rstrip("0").trim_suffix(".")
			value = mode.left(1) + digits + ("%" if mode.ends_with("%") else "")
			if mode.ends_with("pp"):
				unit = "个百分点"
	return {
		"id": id, "effect_type": effect_type, "params": params,
		"topic": topic, "description": description,
		"family": detail[1], "label": detail[0], "value": value, "unit": unit,
		"accent": accent if accent.a > 0.0 else Art.topic_color(topic),
	}


func _finish_fade() -> void:
	_previous = {}
	_fade = 1.0


func _sync_processing() -> void:
	var motion := is_visible_in_tree() and not _reduced and _animate
	if not motion:
		_finish_fade()
	if _reduced or not _animate:
		_phase = STILL_PHASE
	var should_process := motion and (_fade < 1.0 or not str(_current.get("id", "")).is_empty())
	if should_process and not is_processing():
		_last_tick_usec = Time.get_ticks_usec()
	set_process(should_process)
	queue_redraw()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var delta := float(now - _last_tick_usec) / 1000000.0 if _last_tick_usec > 0 else 0.0
	_last_tick_usec = now
	_phase = fposmod(_phase + delta / LOOP_TIME, 1.0)
	if _fade < 1.0:
		_fade = minf(1.0, _fade + delta / FADE_TIME)
		if _fade >= 1.0:
			_finish_fade()
			_sync_processing()
	queue_redraw()


func _draw() -> void:
	var fit := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	if fit <= 0.0:
		return
	draw_set_transform((size - DESIGN_SIZE * fit) * 0.5, 0.0, Vector2.ONE * fit)
	_draw_frame()
	if _fade < 1.0:
		_draw_view(_previous, _previous_phase, 1.0 - _fade)
	_draw_view(_current, _phase, _fade)
	draw_set_transform(Vector2.ZERO)


func _draw_frame() -> void:
	# Shared Prism rules separate the illustration and value, not a second card.
	_text(Vector2(8, 19), "效果示意", SOFT, 13, 3)
	draw_style_box(_rule_style, Rect2(84, 14, 168, 1))
	draw_style_box(_diagram_style, Rect2(4, 30, 128, 114))
	for x in range(12, 132, 10):
		_segment(Vector2(x, 32), Vector2(x, 142), Color(UIPalette.PRISM_LINE_FAINT, 0.07))
	for y in range(42, 144, 10):
		_segment(Vector2(6, y), Vector2(130, y), Color(UIPalette.PRISM_LINE_FAINT, 0.07))
	draw_style_box(_rule_style, Rect2(140, 38, 1, 98))


func _draw_view(view: Dictionary, phase: float, alpha: float) -> void:
	if alpha <= 0.0:
		return
	var tone: Color = _tint(view.get("accent", Art.CYAN), alpha)
	var effect := str(view.get("effect_type", ""))
	var family := str(view.get("family", ""))
	var motion := 0.5 - 0.5 * cos(TAU * phase)
	match family:
		"vital": _draw_vital(effect, tone, motion)
		"guard": _draw_guard(effect, tone, motion)
		"route": _draw_route(effect, tone, motion)
		"lamp": _draw_lamp(effect, tone, motion)
		"skill": _draw_skill(str(view.get("skill_id", "")), tone, motion)
		_:
			var center := Vector2(69, 83)
			Art.outline(self, Art.hexagon(center, 30.0), _tint(tone, 0.35), 1.0)
			Art.diamond(self, center, 7.0, _tint(tone, 0.70), false)
	if str(view.get("id", "")).is_empty():
		_text(Vector2(150, 75), "请选择天赋", _tint(WHITE, alpha), 14, 1, 102.0)
		return
	# The adjacent inspector owns the full description. This schematic only
	# displays the catalog effect label, value and (if present) its real unit.
	_text(Vector2(150, 52), str(view["label"]), _tint(SOFT, alpha), 12, 1, 102.0)
	var value: String = view["value"]
	var unit: String = view["unit"]
	var numeric := value.begins_with("+") or value.begins_with("−")
	if not value.is_empty():
		_text(Vector2(150, 89), value, _tint(WHITE, alpha), 22 if numeric else 15, 2 if numeric else 1, 102.0)
	if not unit.is_empty():
		_text(Vector2(150, 117), unit, _tint(SOFT, alpha), 12, 1, 102.0)


func _draw_skill(skill_id: String, tone: Color, motion: float) -> void:
	var center := Vector2(68, 78)
	Art.outline(self, Art.octagon(center, 34.0), _tint(tone, 0.52), 1.4)
	Art.outline(self, Art.octagon(center, 27.0), _tint(tone, 0.23), 1.0)
	Art.SKILL_GLYPH.draw(self, center, 21.0, skill_id, tone)
	_clock(Vector2(27, 126), _tint(tone, 0.72))
	for i in 5:
		var at := Vector2(43 + i * 14, 126)
		_segment(at, at + Vector2(10, 0), _tint(tone, 0.30 + 0.55 * clampf(motion * 5.0 - i, 0.0, 1.0)), 2.0)


func _draw_vital(effect: String, tone: Color, motion: float) -> void:
	var center := Vector2(69, 79)
	Art.outline(self, Art.hexagon(center, 37.0), _tint(tone, 0.34), 1.0)
	Art.outline(self, Art.hexagon(center, 30.0 + 3.0 * motion), _tint(tone, 0.30 + 0.20 * motion), 1.0)
	var cross := PackedVector2Array([
		center + Vector2(-5, -17), center + Vector2(5, -17), center + Vector2(5, -5),
		center + Vector2(17, -5), center + Vector2(17, 5), center + Vector2(5, 5),
		center + Vector2(5, 17), center + Vector2(-5, 17), center + Vector2(-5, 5),
		center + Vector2(-17, 5), center + Vector2(-17, -5), center + Vector2(-5, -5),
	])
	draw_colored_polygon(cross, _tint(tone, 0.12 + 0.12 * motion))
	Art.outline(self, cross, tone, 1.5)
	if effect == "healing":
		_trace([Vector2(23, 124), Vector2(43, 124), Vector2(49, 117), Vector2(55, 131),
			Vector2(63, 119), Vector2(70, 124), Vector2(113, 124)], _tint(tone, 0.8), 1.25)
		Art.diamond(self, Vector2(81 + 27 * motion, 124), 2.8, tone)
	else:
		_segment(Vector2(26, 124), Vector2(111, 124), _tint(tone, 0.70), 1.25)
		_segment(Vector2(26, 119), Vector2(26, 129), tone)
		_segment(Vector2(84, 119), Vector2(84, 129), _tint(tone, 0.62))
		_arrow(Vector2(84, 124), Vector2(111, 124), tone)


func _draw_guard(effect: String, tone: Color, motion: float) -> void:
	var center := Vector2(77, 87)
	var shield := PackedVector2Array([
		center + Vector2(0, -31), center + Vector2(23, -20), center + Vector2(20, 6),
		center + Vector2(12, 20), center + Vector2(0, 30), center + Vector2(-12, 20),
		center + Vector2(-20, 6), center + Vector2(-23, -20),
	])
	draw_colored_polygon(shield, _tint(tone, 0.16))
	Art.outline(self, shield, tone, 1.5)
	Art.outline(self, Art.hexagon(center, 10 + 1.5 * motion), _tint(tone, 0.6), 1.0)
	Art.diamond(self, center, 3.3, tone)
	match effect:
		"front_guard":
			draw_arc(center, 30, 2.42, 3.86, 14, _tint(tone, 0.78), 2.0, true)
			_arrow(Vector2(20, 87), Vector2(43, 87), tone)
		"repeat_recoil", "repeat_guard":
			for y in [77.0, 98.0]:
				_arrow(Vector2(20, y), Vector2(43 + 4 * motion, y), _tint(tone, 0.65 if y < 90 else 1.0))
			if effect == "repeat_recoil":
				_arrow(Vector2(92, 122), Vector2(110, 122), _tint(tone, 0.47))
		"low_hp_guard", "emergency_guard":
			_small_cross(Vector2(31, 80), _tint(tone, 0.85))
			_segment(Vector2(24, 91), Vector2(38, 91), _tint(tone, 0.30), 1.5)
			_segment(Vector2(31, 88), Vector2(31, 94), tone)
			if effect == "emergency_guard":
				_small_lamp(Vector2(32, 109), _tint(tone, 0.85))
		"entry_guard":
			_trace([Vector2(22, 112), Vector2(22, 62), Vector2(44, 62), Vector2(44, 112)], _tint(tone, 0.64), 1.5)
			_arrow(Vector2(30, 95), Vector2(48, 95), tone)
		"dash_guard":
			_chevron(Vector2(30, 89), 0, _tint(tone, 0.45), 6.0)
			_chevron(Vector2(41 + motion * 3, 89), 0, tone, 6.0)
		_:
			_arrow(Vector2(22, 66), Vector2(45, 77), _tint(tone, 0.74))
			_arrow(Vector2(22, 105), Vector2(45, 94), _tint(tone, 0.74))
			Art.diamond(self, Vector2(47, 86), 2.0 + 1.4 * motion, tone)


func _draw_route(effect: String, tone: Color, motion: float) -> void:
	var path: Array[Vector2] = [Vector2(24, 104), Vector2(65, 104), Vector2(113, 104)]
	var dash := effect in ["dash_cycle", "dash_exit_move", "dash_lateral", "dash_turn", "recovery_move"]
	match effect:
		"reverse_move": path = [Vector2(26, 106), Vector2(93, 106), Vector2(106, 93), Vector2(93, 80), Vector2(38, 80)]
		"retreat_move": path = [Vector2(25, 69), Vector2(75, 69), Vector2(75, 111), Vector2(56, 122)]
		"turn_move", "dash_turn": path = [Vector2(24, 110), Vector2(75, 110), Vector2(75, 75), Vector2(111, 75)]
		"dash_lateral": path = [Vector2(49, 112), Vector2(49, 82), Vector2(114, 82)]
		"landing": path = [Vector2(34, 60), Vector2(61, 109), Vector2(111, 109)]
		"recovery_move": path = [Vector2(24, 110), Vector2(65, 110), Vector2(112, 110)]
	if effect == "landing" or effect == "recovery_move":
		_segment(Vector2(24, 116), Vector2(117, 116), _tint(tone, 0.33))
	if effect == "recovery_move":
		_arrow(Vector2(46, 66), path[1], _tint(tone, 0.50))
	_trace(path, _tint(tone, 0.21), 6.0)
	_trace(path, _tint(tone, 0.82), 1.45)
	var end := path[path.size() - 1]
	var travel := end - path[path.size() - 2]
	_chevron(end, travel.angle(), tone, 6.0)
	var pivot := path[1]
	draw_circle(pivot, 3.4, _tint(GLASS, tone.a))
	draw_arc(pivot, 3.4, 0.0, TAU, 14, tone, 1.1, true)
	Art.diamond(self, pivot.lerp(path[2], lerpf(0.25, 0.75, motion)), 3.0, tone)
	if dash and effect != "dash_cycle":
		var angle := (pivot - path[0]).angle()
		_chevron(path[0].lerp(pivot, 0.43), angle, _tint(tone, 0.50), 4.0)
		_chevron(path[0].lerp(pivot, 0.66), angle, _tint(tone, 0.77), 4.0)
	match effect:
		"low_hp_move":
			_small_cross(Vector2(60, 65), tone)
			_segment(Vector2(73, 65), Vector2(95, 65), _tint(tone, 0.42), 1.5)
			_segment(Vector2(80, 61), Vector2(80, 69), tone)
		"load_relief":
			var pack := Art.cut_rect(Rect2(53, 55, 31, 21), 4)
			draw_colored_polygon(pack, _tint(tone, 0.15))
			Art.outline(self, pack, tone, 1.1)
			_arrow(Vector2(93, 56), Vector2(93, 74), _tint(tone, 0.77))
		"lit_move": _draw_beam(Vector2(41, 67), tone, 45.0, 15.0, motion)
		"dash_cycle":
			var center := Vector2(69, 68)
			var spin := PI * lerpf(0.20, 0.64, motion)
			draw_arc(center, 17, 0.0, TAU, 32, _tint(tone, 0.24), 1.0, true)
			draw_arc(center, 17, -PI * 0.69, spin, 22, tone, 1.8, true)
			_chevron(center + Vector2.from_angle(spin) * 17, spin + PI * 0.5, tone, 4.2)
		"move":
			_trace([Vector2(52, 54), Vector2(69, 54), Vector2(69, 67), Vector2(83, 71),
				Vector2(87, 79), Vector2(52, 79), Vector2(52, 54)], tone, 1.6)
			_segment(Vector2(52, 74), Vector2(83, 74), _tint(tone, 0.70))
		_:
			pass


func _draw_lamp(effect: String, tone: Color, motion: float) -> void:
	var center := Vector2(40, 72)
	var spread := 23.0
	if effect == "patrol_drain":
		_trace([Vector2(47, 68), Vector2(111, 48)], _tint(tone, 0.25))
		_trace([Vector2(47, 76), Vector2(111, 96)], _tint(tone, 0.25))
		spread = 15.0
	_draw_beam(center, tone, 70, spread, motion)
	# The small track is illustration content, not another colored GUI frame.
	_segment(Vector2(22, 104), Vector2(118, 104), _tint(UIPalette.PRISM_LINE_SOFT, tone.a))
	_draw_battery(Vector2(35, 117), tone)
	match effect:
		"light_start", "light_restart":
			_clock(Vector2(75, 117), tone)
			if effect == "light_restart":
				draw_arc(Vector2(101, 117), 7, -PI * 0.5, PI, 14, tone, 1.2, true)
				_chevron(Vector2(101, 110), 0, tone, 3.4)
			else:
				Art.diamond(self, Vector2(101, 117), 3.0 + motion, tone)
		"light_capacity":
			_draw_battery(Vector2(78, 117), _tint(tone, 0.56))
			_small_cross(Vector2(102, 117), tone)
		"light_eta":
			_clock(Vector2(82, 117), tone)
		"low_light_drain", "critical_drain":
			var x := 73.0 if effect == "critical_drain" else 85.0
			_segment(Vector2(58, 117), Vector2(106, 117), _tint(tone, 0.48), 1.0)
			_segment(Vector2(x, 111), Vector2(x, 123), tone, 1.3)
			Art.diamond(self, Vector2(x - 6, 117), 2.5, tone)
		"battery_warning":
			var warning := PackedVector2Array([Vector2(85, 107), Vector2(96, 126), Vector2(74, 126)])
			draw_colored_polygon(warning, _tint(tone, 0.48 + 0.12 * motion))
			Art.outline(self, warning, tone, 1.1)
			_segment(Vector2(85, 113), Vector2(85, 119), _tint(GLASS, tone.a), 1.5)
			draw_circle(Vector2(85, 122), 1.1, _tint(GLASS, tone.a))
		"battery_receipt":
			_small_cross(Vector2(69, 117), tone)
			Art.check_mark(self, Vector2(97, 117), 6.0, tone)
		"stationary_drain":
			_clock(Vector2(66, 117), _tint(tone, 0.50))
			_segment(Vector2(89, 111), Vector2(89, 123), tone, 2.0)
			_segment(Vector2(96, 111), Vector2(96, 123), tone, 2.0)
		"battery_forecast":
			for x in [55.0, 73.0, 91.0]:
				_segment(Vector2(x, 119), Vector2(x + 14, 119), _tint(tone, 0.9 - (x - 55.0) * 0.012), 2.0)
		"dim_stabilizer":
			_segment(Vector2(60, 121), Vector2(105, 121), _tint(tone, 0.66))
			_arrow(Vector2(83, 121), Vector2(83, 110), tone)
		"battery_inspect":
			_segment(Vector2(58, 113), Vector2(106, 113), _tint(tone, 0.58))
			_segment(Vector2(58, 121), Vector2(106, 121), _tint(tone, 0.58))
			Art.diamond(self, Vector2(83, 113), 2.7, tone, false)
			Art.diamond(self, Vector2(72, 121), 2.7, tone, false)
		_:
			_arrow(Vector2(88, 109), Vector2(88, 124), tone)
			_segment(Vector2(59, 117), Vector2(76, 117), _tint(tone, 0.55))


func _draw_beam(origin: Vector2, tone: Color, reach: float, spread: float, motion: float) -> void:
	var lens := origin + Vector2(7, 0)
	var tip := origin + Vector2(reach, 0)
	var cone := PackedVector2Array([lens + Vector2(0, -4), tip + Vector2(0, -spread),
		tip + Vector2(0, spread), lens + Vector2(0, 4)])
	draw_colored_polygon(cone, _tint(tone, 0.08 + 0.05 * motion))
	var core := PackedVector2Array([lens + Vector2(0, -2), tip + Vector2(0, -spread * 0.41),
		tip + Vector2(0, spread * 0.41), lens + Vector2(0, 2)])
	draw_colored_polygon(core, _tint(tone, 0.08))
	_segment(cone[0], cone[1], _tint(tone, 0.69), 1.15)
	_segment(cone[3], cone[2], _tint(tone, 0.69), 1.15)
	var scan := lerpf(0.54, 0.83, motion)
	_segment(cone[0].lerp(cone[1], scan), cone[3].lerp(cone[2], scan), _tint(tone, 0.55), 1.1)
	_small_lamp(origin, tone)


func _small_lamp(at: Vector2, tone: Color) -> void:
	var casing := PackedVector2Array([at + Vector2(-13, -4), at + Vector2(-2, -4),
		at + Vector2(5, -9), at + Vector2(8, -9), at + Vector2(8, 9),
		at + Vector2(5, 9), at + Vector2(-2, 4), at + Vector2(-13, 4)])
	draw_colored_polygon(casing, _tint(GLASS, tone.a))
	Art.outline(self, casing, tone, 1.25)
	_segment(at + Vector2(5, -8), at + Vector2(5, 8), _tint(tone, 0.63))


func _draw_battery(at: Vector2, tone: Color) -> void:
	draw_rect(Rect2(at + Vector2(-8, -5), Vector2(16, 10)), tone, false, 1.15)
	draw_rect(Rect2(at + Vector2(8, -2), Vector2(2, 4)), tone)
	_trace([at + Vector2(1, -3), at + Vector2(-2, 0), at + Vector2(2, 0), at + Vector2(-1, 3)], tone)


func _clock(at: Vector2, tone: Color) -> void:
	draw_arc(at, 7.0, 0.0, TAU, 24, tone, 1.2, true)
	_trace([at + Vector2(0, -4), at, at + Vector2(3, 1)], tone, 1.15)


func _small_cross(at: Vector2, tone: Color) -> void:
	_segment(at - Vector2(4, 0), at + Vector2(4, 0), tone, 1.6)
	_segment(at - Vector2(0, 4), at + Vector2(0, 4), tone, 1.6)


func _arrow(from: Vector2, to: Vector2, tone: Color) -> void:
	_segment(from, to, tone, 1.3)
	_chevron(to, (to - from).angle(), tone, 4.5)


func _chevron(at: Vector2, angle: float, tone: Color, reach: float) -> void:
	var left := at + Vector2(-reach, -reach * 0.66).rotated(angle)
	var right := at + Vector2(-reach, reach * 0.66).rotated(angle)
	_trace([left, at, right], tone, 1.45)


func _trace(points: Array, tone: Color, width: float = 1.0) -> void:
	draw_polyline(PackedVector2Array(points), tone, width, true)


func _segment(from: Vector2, to: Vector2, tone: Color, width: float = 1.0) -> void:
	draw_line(from, to, tone, width, true)


func _text(at: Vector2, text: String, tone: Color, font_size: int, spacing: int = 1, width: float = -1.0) -> void:
	var font := UIStyleFactory.make_prism_tracking_font(spacing)
	if width <= 0.0 or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, tone)
		return
	# Wrap at the same font size instead of drawing smaller or clipping details.
	var paragraph := TextParagraph.new()
	paragraph.width = width
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(text, font, font_size)
	paragraph.draw(get_canvas_item(), at - Vector2(0, font.get_ascent(font_size)), tone)


static func _tint(color: Color, alpha: float) -> Color:
	return Color(color, color.a * alpha)
