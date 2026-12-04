class_name HudHealthBarTrim
extends Control
## 玩家主血条的**结构层**（2026-12-02 主人要求④：血条与电池示意太简陋，按主界面风格优化）。
##
## ## 它解决什么
## 优化前血条是"一条纯红矩形 + 居中白字"：没有边界、没有分段、没有受光，
## 在暗色实景上读起来像一块贴图。本控件在**不新增任何背板、不改任何布局**的前提下
## 给同一条血条补上结构：
## · 1 px 方角外框 —— 血条与实景之间的唯一分界（棱镜语言 = 线，不是底）；
## · 上沿 1 px 受光线 / 下沿 1 px 投影线 —— 让"色块"读成有厚度的实体条；
## · 25% / 50% / 75% 三条刻度 —— 两段短竖线（上下各探出一截、中间让开读数），
##   一眼能读出"这一下掉了多少血"，这是纯色块给不了的信息；
## · 左端端帽 —— 能量条起辉端，与右下武器栏的棱镜键帽同一视觉家族。
##
## ## 为什么单独一层，而不是改 `HudHealthBarTrack`
## 底纹槽负责"空槽"（斜杆 + 流动），本层负责"结构"（框 + 刻度 + 受光）。
## 两者叠加次序固定：底纹槽在最底 → 白段 → 红条 → **本层** → 回血补条 → 读数。
## 本层压在红条之上才能让刻度盖住红条，又必须在读数之下（读数不能被线穿过）。
## 拆开也让 `verify_player_hud_combat_feedback` 的"底纹在最底层"契约保持不变。
##
## ## 不持有任何数值
## 只有 `set_critical()` 一个外部开关（低血量时框线转红）。真实血量仍只活在 `hp_bar.value`。

## 外框：近黑冷调，压在任意实景上都读得出边界。
const OUTLINE_COLOR := Color(0.010, 0.022, 0.038, 0.66)
## 低血量时外框转红（与 `_on_player_hp_changed` 的读数变红同一条阈值）。
const OUTLINE_CRITICAL_COLOR := Color(0.960, 0.240, 0.190, 0.92)
## 上沿受光线：白、极淡 —— "受光"而不是"高光块"。
const TOP_GLINT_COLOR := Color(1.0, 1.0, 1.0, 0.15)
## 下沿投影线：把血条从背景里"抬起来"。
const BOTTOM_SHADE_COLOR := Color(0.0, 0.0, 0.0, 0.36)
## 刻度线：黑、弱 —— 只看位置，不抢读数。
const TICK_COLOR := Color(0.0, 0.0, 0.0, 0.26)
## 左端端帽：白、半透，宽度 3 canvas px（×80% 缩放后 2.4 px，暗场里仍看得出"起辉端"）。
const CAP_COLOR := Color(1.0, 1.0, 1.0, 0.42)
## 端帽宽度（canvas px，不随 HUD_UI_SCALE 再缩）。
const CAP_WIDTH := 3.0
## 刻度上下各探出的高度 ÷ 控件高度。0.34 ⇒ 中间 32% 留白给读数。
const TICK_REACH_RATIO := 0.34
## 25% / 50% / 75% 三处刻度。
const TICK_DIVISIONS := 4
## 正中那道刻度的长度 ÷ 控件高度。居中读数正好压在这里，
## 所以它只做"边缘小缺口"（0.12），不去碰数字 —— 三处刻度仍完整可辨。
const CENTER_NOTCH_RATIO := 0.12

var _critical := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	queue_redraw()


## 由 `Dungeon3D._on_player_hp_changed` 推。只在阈值翻转时重绘。
func set_critical(critical: bool) -> void:
	if _critical == critical:
		return
	_critical = critical
	queue_redraw()


func is_critical() -> bool:
	return _critical


func _draw() -> void:
	var width := size.x
	var height := size.y
	if width <= 4.0 or height <= 4.0:
		return
	var outline := OUTLINE_CRITICAL_COLOR if _critical else OUTLINE_COLOR
	# ① 方角外框（0.5 偏移让 1 px 线落在像素中心，避免发虚）。
	draw_rect(Rect2(0.5, 0.5, width - 1.0, height - 1.0), outline, false, 1.0)
	# ② 上沿受光 / 下沿投影：贴在外框内侧，宽度内缩 1 px 不吃框线。
	draw_line(
		Vector2(1.5, 1.5), Vector2(width - 1.5, 1.5), TOP_GLINT_COLOR, 1.0, false
	)
	draw_line(
		Vector2(1.5, height - 1.5),
		Vector2(width - 1.5, height - 1.5),
		BOTTOM_SHADE_COLOR,
		1.0,
		false
	)
	# ③ 刻度：25% / 75% 上下两段短竖线；正中那道只留边缘小缺口（读数就压在中间）。
	var reach := maxf(2.0, height * TICK_REACH_RATIO)
	var notch := maxf(2.0, height * CENTER_NOTCH_RATIO)
	for index in range(1, TICK_DIVISIONS):
		var x: float = round(width * float(index) / float(TICK_DIVISIONS)) - 0.5
		var arm := notch if index * 2 == TICK_DIVISIONS else reach
		draw_line(Vector2(x, 1.5), Vector2(x, 1.5 + arm), TICK_COLOR, 1.0, false)
		draw_line(
			Vector2(x, height - 1.5 - arm),
			Vector2(x, height - 1.5),
			TICK_COLOR,
			1.0,
			false
		)
	# ④ 左端端帽：贴左缘内侧的实心竖条。
	draw_rect(Rect2(1.5, 1.5, CAP_WIDTH, height - 3.0), CAP_COLOR, true)


## 探针读数（几何量全部由 `size` 现算，不在别处另存一份）。
func get_snapshot() -> Dictionary:
	return {
		"critical": _critical,
		"outline_color": OUTLINE_CRITICAL_COLOR if _critical else OUTLINE_COLOR,
		"tick_divisions": TICK_DIVISIONS,
		"tick_reach_px": maxf(2.0, size.y * TICK_REACH_RATIO),
		"cap_width_px": CAP_WIDTH,
		"size": size,
	}
