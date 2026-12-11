extends CanvasLayer
## 屏幕底栏对话系统：**系统 / 画外音**的台词载体。
##
## 定位（[技术架构总则](../../docs/v0.1/02_技术架构总则.md) §4 五层、§8 依赖方向）：
##   本系统**独立**，不认识剧情、不认识基地、不认识玩家、不认识任何玩法系统；
##   它只认"谁在什么时候说什么"。任何系统都可以调用 show_message() / show_lines()。
##   它不判断该不该说话（那是调用方的权力），不持有玩法状态，也不写存档。
##
## 与 3D 头顶气泡的分工（[18 号文档](../../docs/v0.1/18_技术施工_UI与对话系统.md) §1.1）：
##   - 说话人**有实体**（玩家 / NPC / 敌人）→ 头顶气泡 SpeechBubble3D
##   - 说话人**无实体**（系统、旁白、区域播报）→ 本系统
##
## 注册为 autoload：对话是跨场景能力（基地 / 塔楼 / 远征都要用）。
## 注意：_ready() 里**不得**触碰 user:// —— 本工程 runner 尚未隔离用户数据目录，
## 自动测试会在 Autoload 启动前污染正式存档（见 AGENTS.md）。

signal dialogue_shown(run_id: String, line_id: String)
signal line_finished(run_id: String, line_id: String)
signal dialogue_finished(run_id: String, outcome: String)

## 层级取模态档（与设施菜单同档，低于移动端输入层 128）。
## 数值只在这里定义一处，不在场景里另写。
const LAYER := 100
## 底栏宽度占视口比例（左右各 15%）。
##
## 业主 2026-11-10 给的范围图：1080 宽下红框 x=180→935，即 **70%**、居中偏左一点。
## 原来是 `MARGIN_SIDE=96` 的“满屏减两边”（1080 下占 82%），看着像一条通栏横幅；
## 收窄到 70% 后才是“对话框”的比例。字号不动（业主：“就用原来的字体和大小”）。
const PANEL_SIDE_RATIO := 0.15
const MARGIN_BOTTOM := 24.0
const PANEL_HEIGHT := 118.0
const DEFAULT_CHARS_PER_SEC := 30.0
const DEFAULT_AUTO_ADVANCE_S := 3.2
const SPEAKER_SYSTEM := "系统"
## 玩家自己说话时的署名。剧情里主角是台机器人，没有名字，NPC 也从不呼名。
const SPEAKER_PLAYER := "主角"

const OUTCOME_COMPLETED := "completed"
const OUTCOME_SKIPPED := "skipped"
const OUTCOME_ABORTED := "aborted"

const PORTRAIT_STAGE = preload("res://assets/art/ui/dialogue/dialogue_portrait_stage.tscn")

var _portrait_stage: DialoguePortraitStage
var _explicit_presentation := false
var _run_presentation_id := ""
var _run_auto_presentation := false
var _panel: PanelContainer
var _dialogue_column: VBoxContainer
var _mounted_choice_controls: Array[Control] = []
const CHOICE_PANEL_EXTRA_HEIGHT := 190.0
var _speaker_label: Label
var _text_label: Label
var _guidance_label: RichTextLabel
var _guidance_active := false
var _raw_text := ""
var _hint_label: Label

var _lines: Array[Dictionary] = []
var _index := 0
var _run_seq := 0
var _run_id := ""
var _elapsed := 0.0
var _auto_left := 0.0
var _typing := false
var _active := false
var _last_input_frame := -1
var _advance_input_handler := Callable()
var _mouse_available_handler := Callable()
var _mouse_advance_handler := Callable()
var _mouse_left_down := false
var _mouse_dialogue_hold := false
var _mouse_poll_observed_down := false
var _mouse_window_focused := true
var _mouse_press_event_id := 0
var _mouse_consumed_frame := -1
var _mouse_consumed_physics_frame := -1
## 显式暂停标志。本节点是 PROCESS_MODE_ALWAYS（跨场景系统，改 process_mode
## 会波及它自己的独立验收），所以树暂停时它仍会打字并自动推进 ——
## 由剧情系统在暂停切换时调用 set_paused() 同步冻结（08 文档 §6.3 / §8.4）。
var _paused := false


## 剧情系统的暂停同步入口。冻结打字进度与自动推进计时，不关闭、不清行。
func set_paused(paused: bool) -> void:
	_paused = paused
	if _portrait_stage != null:
		_portrait_stage.set_paused(paused or get_tree().paused)


func is_paused() -> bool:
	return _paused


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_set_shown(false)


func _process(delta: float) -> void:
	_sync_mouse_release()
	if _portrait_stage != null:
		_portrait_stage.set_paused(_paused or get_tree().paused)
	if _paused or get_tree().paused:
		return
	if not _active:
		return
	var line := _current_line()
	if line.is_empty():
		return
	if _typing:
		_advance_typing(delta, line)
		return
	if _auto_left > 0.0:
		_auto_left -= delta
		if _auto_left <= 0.0:
			_auto_left = 0.0
			_step_next()


func _input(event: InputEvent) -> void:
	consume_advance_input(event)


func _unhandled_input(event: InputEvent) -> void:
	consume_advance_input(event)


func consume_advance_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return _consume_mouse_advance(event as InputEventMouseButton)
	if _paused or get_tree().paused or not _active:
		return false
	var key := event as InputEventKey
	var is_space := key != null and (key.keycode == KEY_SPACE or key.physical_keycode == KEY_SPACE)
	if not is_space and not event.is_action("ui_accept"):
		return false
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return true
	var frame := Engine.get_process_frames()
	if frame == _last_input_frame:
		return true
	_last_input_frame = frame
	if _advance_input_handler.is_valid() and bool(_advance_input_handler.call()):
		return true
	advance()
	return true


func set_advance_input_handler(handler: Callable) -> void:
	_advance_input_handler = handler


func set_mouse_advance_handlers(available: Callable, advance_handler: Callable) -> void:
	_mouse_available_handler = available
	_mouse_advance_handler = advance_handler


func _has_mouse_dialogue() -> bool:
	return _active or (_mouse_available_handler.is_valid() and bool(_mouse_available_handler.call()))


func _consume_mouse_advance(event: InputEventMouseButton) -> bool:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return false
	var was_down := _mouse_left_down
	_mouse_left_down = event.pressed
	if event.pressed and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_mouse_poll_observed_down = true
	if _paused or get_tree().paused or not _mouse_window_focused:
		if not event.pressed:
			_clear_mouse_hold()
		return false
	if not event.pressed:
		var owned := _mouse_dialogue_hold
		_clear_mouse_hold()
		if owned:
			_mark_mouse_consumed()
			get_viewport().set_input_as_handled()
		return owned
	if not _has_mouse_dialogue() and not _mouse_dialogue_hold:
		return false
	_mouse_dialogue_hold = true
	_mark_mouse_consumed()
	get_viewport().set_input_as_handled()
	if was_down or event.is_echo() or event.get_instance_id() == _mouse_press_event_id:
		return true
	_mouse_press_event_id = event.get_instance_id()
	var frame := Engine.get_process_frames()
	if frame == _last_input_frame:
		return true
	_last_input_frame = frame
	if _mouse_advance_handler.is_valid() and bool(_mouse_advance_handler.call()):
		return true
	advance()
	return true


func _mark_mouse_consumed() -> void:
	_mouse_consumed_frame = Engine.get_process_frames()
	_mouse_consumed_physics_frame = Engine.get_physics_frames()


func _clear_mouse_hold() -> void:
	if _mouse_dialogue_hold:
		_mark_mouse_consumed()
	_mouse_dialogue_hold = false
	_mouse_left_down = false
	_mouse_poll_observed_down = false


func _sync_mouse_release() -> void:
	if not _mouse_window_focused:
		return
	var physical_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _mouse_left_down and physical_down:
		_mouse_poll_observed_down = true
	# 仅曾被Input轮询确认的按压允许自动纠偏；Viewport/直接注入未更新Input的测试不误清。
	if _mouse_dialogue_hold and _mouse_poll_observed_down and not physical_down:
		_clear_mouse_hold()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_mouse_window_focused = false
		_clear_mouse_hold()
		_mark_mouse_consumed()
	elif what in [NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_mouse_window_focused = true
		_mark_mouse_consumed()


## 消费按压持有至release；物理release丢事件时校正，恢复/释放当帧不击发。
func is_dialogue_mouse_fire_blocked() -> bool:
	_sync_mouse_release()
	return not _mouse_window_focused or _mouse_dialogue_hold or _mouse_consumed_frame == Engine.get_process_frames() or _mouse_consumed_physics_frame == Engine.get_physics_frames()


## 临时整段表现会话，不持有文字 run 或剧情完成状态。
func begin_presentation(session_id: String, participants: Array = [], options: Dictionary = {}) -> String:
	if _portrait_stage == null:
		return ""
	_explicit_presentation = true
	# 新显式会话接管表现；旧自动 run 的结束不能再关闭它。
	_run_auto_presentation = false
	var presentation_options := options.duplicate(true)
	if not presentation_options.has("portraits_enabled"):
		presentation_options["portraits_enabled"] = true
	return _portrait_stage.begin_presentation(session_id, participants, presentation_options)


func end_presentation(session_id: String, immediate: bool = false) -> void:
	if _portrait_stage == null or session_id.is_empty() or session_id != _portrait_stage.session_id:
		return
	_explicit_presentation = false
	_portrait_stage.end_presentation(session_id, immediate)


func get_presentation_snapshot() -> Dictionary:
	if _portrait_stage != null:
		return _portrait_stage.get_presentation_snapshot()
	return {"session_id": "", "left": {}, "right": {}, "active_speaker": "", "exit_running": false, "viewport_count": 0}


## 播放一组台词。返回 run_id；lines 为空时返回空串。
func show_lines(request: Dictionary) -> String:
	var raw: Array = request.get("lines", [])
	if raw.is_empty():
		return ""
	if _active and not bool(request.get("interrupt", true)):
		# v1 不支持排队（没有多来源同时抢底栏的场景）；按调用方语义忽略。
		return ""
	_run_seq += 1
	_run_id = "dlg_%d" % _run_seq
	var requested_presentation := str(request.get("presentation_id", ""))
	var participants: Array = request.get("participants", [])
	var options: Dictionary = request.get("presentation_options", request.get("options", {}))
	if not requested_presentation.is_empty() and requested_presentation != _portrait_stage.session_id:
		begin_presentation(requested_presentation, participants, options)
	if not _explicit_presentation or _portrait_stage.session_id.is_empty() or _portrait_stage.exit_running:
		_explicit_presentation = false
		_portrait_stage.begin_presentation("auto_%s" % _run_id, participants, options)
	_run_presentation_id = _portrait_stage.session_id
	_run_auto_presentation = not _explicit_presentation
	_lines.clear()
	for entry in raw:
		_lines.append(_normalize_line(entry))
	_index = 0
	_active = true
	_set_shown(true)
	_present_current()
	return _run_id


## 便捷入口：一句话。auto_advance_sec <= 0 表示等玩家按键推进。
func show_message(
	text: String,
	speaker := SPEAKER_SYSTEM,
	auto_advance_sec := DEFAULT_AUTO_ADVANCE_S,
	line_id := "",
	metadata: Dictionary = {}
) -> String:
	var clean := text.strip_edges()
	if clean.is_empty():
		return ""
	var line := metadata.duplicate(true)
	line.merge({
		"line_id": line_id if not line_id.is_empty() else "inline",
		"speaker": speaker, "text": clean,
		"chars_per_sec": DEFAULT_CHARS_PER_SEC,
		"auto_advance_sec": auto_advance_sec,
	}, true)
	return show_lines({
		"lines": [line], "interrupt": true,
		"participants": metadata.get("participants", []),
		"presentation_id": metadata.get("presentation_id", ""),
		"presentation_options": metadata.get("presentation_options", {}),
	})


## 系统提示便捷入口：说话人固定为"系统"，默认自动消失（不打断玩家操作）。
func announce(text: String, auto_advance_sec := DEFAULT_AUTO_ADVANCE_S) -> String:
	return show_message(text, SPEAKER_SYSTEM, auto_advance_sec)


## 一句**对话**（实体角色说的）。底栏是对话文字的唯一载体（业主 2026-11-10），
## 头顶气泡只做示意。
##
## `auto_advance_sec < 0` 时按字数估算停留，保证“读完再收”；
## 传具体秒数时按调用方的节奏（剧情时间轴就是这么用的）。
func show_dialogue_line(text: String, speaker: String, auto_advance_sec := -1.0, metadata: Dictionary = {}) -> String:
	var clean := text.strip_edges()
	if clean.is_empty():
		return ""
	var hold := auto_advance_sec if auto_advance_sec > 0.0 else line_hold_for_text(clean)
	return show_message(clean, speaker, hold, "inline", metadata)


## 打完字后该停多久（秒）。
##
## 不盘到“总时长”口径：底栏自己还要按 30 字/秒逐字敲，那段已经占掉了。
## 这里只算**阅读停留**：20 字 → 3.07s，与旧气泡的 `hold_seconds=3.4` 同一个量级。
static func line_hold_for_text(text: String) -> float:
	return clampf(1.4 + float(text.strip_edges().length()) / 12.0, 1.8, 5.0)


## 推进：打字中 → 立即全显；已全显 → 下一行。
func advance() -> bool:
	if not _active:
		return false
	if _typing:
		_reveal_all()
		return true
	_step_next()
	return true


func reveal_all() -> void:
	_reveal_all()


func has_next_line() -> bool:
	return _active and _index + 1 < _lines.size()


func current_line_index() -> int:
	return _index


func finish_current_hold() -> bool:
	if not _active or _typing:
		return false
	_step_next()
	return true


func skip() -> bool:
	if not _active:
		return false
	_finish(OUTCOME_SKIPPED)
	return true


func close() -> void:
	if not _active:
		return
	_finish(OUTCOME_ABORTED)


func is_active() -> bool:
	return _active


## 当前正在播的 run_id；没有在播时为空串。
## 供调用方（剧情系统收口）判断「底栏现在挂着的这条，还是不是我摆上去的那条」——
## 已经不是了就不该去关它（那是别人的消息）。
func current_run_id() -> String:
	return _run_id


func is_typing() -> bool:
	return _typing


func current_speaker() -> String:
	return str(_current_line().get("speaker", ""))


func current_text() -> String:
	return _raw_text


# Only narrative-tagged lines opt in; ordinary UI messages stay on the original Label.
const GUIDANCE_COLOR := Color("#FF2D7E")
const GUIDANCE_TERMS := [
	"主人留下的礼物", "找到主人", "按F开启手电", "F打开手电", "打开房间的灯光",
	"被困在中心大楼", "四把钥匙", "四把都齐了", "远征情报室的传送器",
	"你是机器人，能用", "先去数据中心，打败守在那里的首领", "远征情报室：选择数据中心",
	"高级宝箱里，有第一把稀土钥匙", "第一把稀土钥匙", "钥匙接入 1/4 · 无限公馆已解锁", "下一把，在无限公馆",
	"安全信标不会引来防守遭遇", "靠近后按 E 主动启动", "八秒同步就能返航",
	"局内自动贩卖机", "只能用这局挣到的金币", "基地货币和这局金币是两本账", "本局买完就不会再刷新", "新一局里，货架可能会刷出更好的东西",
	"命运凭据", "靠近按E", "不会自动花钱", "用本局金币买", "钱够可以多买，也能一张不买",
	"退出就放弃没买的候选", "买下的继续生效", "星改当前这把枪，月改本局角色，日改世界",
	"原枪的卡巢", "卡下那五个字", "刻印不可逆，也不能换", "看清作用和价格",
	"不同卡牌、不同组合", "刻印跟着这把枪走", "保护好它，别随手丢了", "按 K", "查看枪械构筑",
]


func _write_guidance_text(text: String) -> bool:
	_guidance_label.clear()
	var marked := false
	var cursor := 0
	while cursor < text.length():
		var first := text.length()
		var match_text := ""
		# Search the original text, not inserted markup; longest match wins at the same index.
		for term: String in GUIDANCE_TERMS:
			var index := text.find(term, cursor)
			if index >= 0 and (index < first or (index == first and term.length() > match_text.length())):
				first = index
				match_text = term
		if first > cursor:
			_guidance_label.add_text(text.substr(cursor, first - cursor))
		if match_text.is_empty():
			break
		_guidance_label.push_color(GUIDANCE_COLOR)
		_guidance_label.push_bold()
		_guidance_label.add_text(match_text)
		_guidance_label.pop()
		_guidance_label.pop()
		marked = true
		cursor = first + match_text.length()
	return marked


## 已显示字符数 —— 供验收检查打字机进度（不是"节点存在"这类假绿判据）。
func visible_char_count() -> int:
	if _guidance_active:
		return _guidance_label.visible_characters
	return _text_label.visible_characters if _text_label != null else 0


func total_char_count() -> int:
	return _raw_text.length()


func _current_line() -> Dictionary:
	if _index < 0 or _index >= _lines.size():
		return {}
	return _lines[_index]


func _normalize_line(entry: Dictionary) -> Dictionary:
	# 保留 speaker_id、portrait_mode、expression、focus_target 等纯表现元数据。
	var line := entry.duplicate(true)
	line.merge({
		"line_id": str(entry.get("line_id", "inline")),
		"speaker": str(entry.get("speaker", SPEAKER_SYSTEM)),
		"text": str(entry.get("text", "")).strip_edges(),
		"chars_per_sec": float(entry.get("chars_per_sec", DEFAULT_CHARS_PER_SEC)),
		"auto_advance_sec": float(entry.get("auto_advance_sec", 0.0)),
	}, true)
	return line


func _present_current() -> void:
	var line := _current_line()
	if line.is_empty():
		_finish(OUTCOME_COMPLETED)
		return
	if _portrait_stage != null and _run_presentation_id == _portrait_stage.session_id:
		_portrait_stage.present_line(line)
	_speaker_label.text = str(line["speaker"])
	_speaker_label.visible = not _speaker_label.text.is_empty()
	_raw_text = str(line["text"])
	_guidance_active = bool(line.get("guidance_highlight", false)) and _write_guidance_text(_raw_text)
	_text_label.visible = not _guidance_active
	_guidance_label.visible = _guidance_active
	_text_label.text = "" if _guidance_active else _raw_text
	_set_visible_characters(0)
	_elapsed = 0.0
	_auto_left = 0.0
	_typing = _raw_text.length() > 0
	if not _typing:
		_on_line_typed(line)
	_hint_label.visible = float(line["auto_advance_sec"]) <= 0.0
	dialogue_shown.emit(_run_id, str(line["line_id"]))


func _advance_typing(delta: float, line: Dictionary) -> void:
	var per_second := float(line["chars_per_sec"])
	var total := _raw_text.length()
	if per_second <= 0.0:
		_set_visible_characters(total)
	else:
		_elapsed += delta
		_set_visible_characters(mini(total, int(floor(_elapsed * per_second))))
	if visible_char_count() >= total:
		_on_line_typed(line)


func _reveal_all() -> void:
	if not _typing:
		return
	_set_visible_characters(_raw_text.length())
	_on_line_typed(_current_line())


func _set_visible_characters(amount: int) -> void:
	if _guidance_active:
		_guidance_label.visible_characters = amount
	else:
		_text_label.visible_characters = amount


func _on_line_typed(line: Dictionary) -> void:
	if not _typing:
		return
	_typing = false
	line_finished.emit(_run_id, str(line.get("line_id", "inline")))
	_auto_left = float(line.get("auto_advance_sec", 0.0))


func _step_next() -> void:
	if not _active:
		return
	_index += 1
	if _index >= _lines.size():
		_finish(OUTCOME_COMPLETED)
		return
	_present_current()


func _finish(outcome: String) -> void:
	_unmount_choice_controls()
	_apply_choice_layout(false)
	var finished_run := _run_id
	var finished_presentation := _run_presentation_id
	var auto_presentation := _run_auto_presentation
	_run_presentation_id = ""
	_run_auto_presentation = false
	_active = false
	_typing = false
	_lines.clear()
	_index = 0
	_run_id = ""
	_set_shown(false)
	if auto_presentation:
		end_presentation(finished_presentation)
	# 不等待立绘退场；回执后不再改任何可被同步重入替换的状态。
	dialogue_finished.emit(finished_run, outcome)


func mount_choice_controls(controls: Array[Control]) -> void:
	_unmount_choice_controls()
	_mounted_choice_controls = controls.duplicate()
	for value: Variant in _mounted_choice_controls:
		if not is_instance_valid(value):
			continue
		var control := value as Control
		if control.get_parent() != null:
			control.get_parent().remove_child(control)
		if is_instance_valid(control):
			_dialogue_column.add_child(control)
	_apply_choice_layout(true)


func unmount_choice_controls() -> void:
	_unmount_choice_controls()
	_apply_choice_layout(false)


func _unmount_choice_controls() -> void:
	for control: Variant in _mounted_choice_controls:
		if is_instance_valid(control) and control.get_parent() == _dialogue_column:
			_dialogue_column.remove_child(control as Control)
	_mounted_choice_controls.clear()


func _apply_choice_layout(has_choices: bool) -> void:
	if _panel == null:
		return
	_panel.offset_top = -(PANEL_HEIGHT + MARGIN_BOTTOM + (CHOICE_PANEL_EXTRA_HEIGHT if has_choices else 0.0))
	_panel.visible = has_choices or _active
	if _hint_label != null:
		_hint_label.visible = not has_choices and _hint_label.visible


func _set_shown(shown: bool) -> void:
	if _panel == null:
		return
	_panel.visible = shown
	if not shown:
		_text_label.text = ""
		_text_label.visible_characters = 0
		_guidance_label.clear()
		_guidance_label.hide()
		_guidance_active = false
		_raw_text = ""
		_speaker_label.text = ""


func _build() -> void:
	var root := Control.new()
	root.name = "DialogueRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_portrait_stage = PORTRAIT_STAGE.instantiate() as DialoguePortraitStage
	root.add_child(_portrait_stage)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 叙事底栏：棱镜模态面板（冷蓝半透 + 1px 次级白线，全方角）。内容边距与旧战术面板逐值一致。
	var dialogue_panel_style := UIStyleFactory.make_prism_panel(true, 0.62)
	dialogue_panel_style.content_margin_left = 14.0
	dialogue_panel_style.content_margin_right = 14.0
	dialogue_panel_style.content_margin_top = 10.0
	dialogue_panel_style.content_margin_bottom = 10.0
	_panel.add_theme_stylebox_override("panel", dialogue_panel_style)
	# 按视口比例定宽（不是固定像素边距）：换分辨率时框始终是屏幕的 70%，
	# 不会在 21:9 上拉成通栏、也不会在 4:3 上挤成方块。
	_panel.anchor_left = PANEL_SIDE_RATIO
	_panel.anchor_right = 1.0 - PANEL_SIDE_RATIO
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 0.0
	_panel.offset_right = 0.0
	_panel.offset_top = -(PANEL_HEIGHT + MARGIN_BOTTOM)
	_panel.offset_bottom = -MARGIN_BOTTOM
	root.add_child(_panel)

	_dialogue_column = VBoxContainer.new()
	_dialogue_column.name = "Column"
	_dialogue_column.add_theme_constant_override("separation", 6)
	_panel.add_child(_dialogue_column)
	_apply_choice_layout(false)

	_speaker_label = UIStyleFactory.make_outline_label("", UIPalette.PRISM_LABEL)
	_speaker_label.name = "Speaker"
	UIStyleFactory.apply_prism_label(_speaker_label, "label", 3, 15)
	_dialogue_column.add_child(_speaker_label)

	_text_label = UIStyleFactory.make_outline_label("", UIPalette.PRISM_TEXT)
	_text_label.name = "Text"
	UIStyleFactory.apply_prism_label(_text_label, "value", 1, 19)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dialogue_column.add_child(_text_label)

	_guidance_label = RichTextLabel.new()
	_guidance_label.name = "GuidanceText"
	_guidance_label.fit_content = true
	_guidance_label.scroll_active = false
	_guidance_label.autowrap_mode = _text_label.autowrap_mode
	_guidance_label.visible_characters_behavior = _text_label.visible_characters_behavior
	_guidance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guidance_label.size_flags_vertical = _text_label.size_flags_vertical
	UIStyleFactory.apply_prism_rich_text(_guidance_label, _text_label)
	_guidance_label.hide()
	_dialogue_column.add_child(_guidance_label)

	_hint_label = UIStyleFactory.make_outline_label("[左键/空格/回车] 继续", UIPalette.PRISM_TEXT_FAINT)
	_hint_label.name = "Hint"
	UIStyleFactory.apply_prism_label(_hint_label, "faint", 1, 13)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dialogue_column.add_child(_hint_label)
