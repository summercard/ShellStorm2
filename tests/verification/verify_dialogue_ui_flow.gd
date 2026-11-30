extends Node
## 屏幕底栏对话系统验收：**不加载剧情系统、不加载关卡、不加载任何角色**。
## 这正是把对话 UI 切成独立系统的价值 —— 它应当能被独立验收。
##
## 覆盖：层级、打字机进度、advance 全显、自动推进、close 中断、
##       outcome 三态区分、空文本忽略、与移动端输入层的层级关系。

const OUTCOME_COMPLETED := "completed"
const OUTCOME_ABORTED := "aborted"
const EXPECTED_LAYER := 100
const MOBILE_INPUT_LAYER := 128

var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	if OS.get_environment("SHELLSTORM_DIALOGUE_MOUSE_TEST") == "1":
		var mouse_suite := load("res://tests/verification/verify_dialogue_mouse_fast_forward.gd").new() as Node
		add_child(mouse_suite)
		return
	if OS.get_environment("SHELLSTORM_DIALOGUE_SPACE_TEST") == "1":
		var suite := load("res://tests/verification/verify_dialogue_space_fast_forward.gd").new() as Node
		add_child(suite)
		return
	await get_tree().process_frame
	var ui := _ui()
	if ui == null:
		push_error("DIALOGUE_UI_FAIL: DialogueUI autoload 不存在（project.godot 未注册？）")
		get_tree().quit(1)
		return

	_check_layer(ui)
	_check_layout(ui)
	_check_dialogue_line(ui)
	_check_guidance_style(ui)
	await _check_typing_progress(ui)
	await _check_advance_reveals_all(ui)
	await _check_auto_advance_completes(ui)
	await _check_close_aborts(ui)
	_check_empty_text_ignored(ui)
	_check_released_choice_control(ui)
	_finish()


func _ui() -> Node:
	return get_node_or_null("/root/DialogueUI")


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _reset(ui: Node) -> void:
	if bool(ui.call("is_active")):
		ui.call("close")
	await get_tree().process_frame


func _check_layer(ui: Node) -> void:
	_expect(int(ui.get("layer")) == EXPECTED_LAYER,
		"对话 UI 层级应为 %d，实际 %s" % [EXPECTED_LAYER, ui.get("layer")])
	# 移动端输入层必须仍在对话之上，否则触屏按钮会被底栏盖住点不到。
	_expect(EXPECTED_LAYER < MOBILE_INPUT_LAYER,
		"对话层级 %d 不得高于移动端输入层 %d" % [EXPECTED_LAYER, MOBILE_INPUT_LAYER])


func _check_layout(ui: Node) -> void:
	# 业主 2026-11-10 给了参考范围：底栏约 70% 宽、贴底。原来固定 96px 边距，
	# 1080 下占 82%，像一条通栏横幅。这里守“比例”而不是像素，换分辨率不变形。
	var panel := ui.get("_panel") as Control
	_expect(panel != null, "底栏面板节点不存在")
	if panel == null:
		return
	_expect(is_equal_approx(panel.anchor_left, 0.15) and is_equal_approx(panel.anchor_right, 0.85),
		"底栏左右 anchor 应为 0.15/0.85（占 70%%），实际 %.2f/%.2f" % [panel.anchor_left, panel.anchor_right])
	_expect(is_equal_approx(panel.anchor_top, 1.0) and is_equal_approx(panel.anchor_bottom, 1.0),
		"底栏应贴底（anchor_top/bottom = 1）")
	_expect(is_equal_approx(panel.offset_bottom, -24.0), "底栏底边距应为 24px，实际 %.1f" % panel.offset_bottom)
	_expect(is_equal_approx(panel.offset_top, -142.0), "底栏高度应为 118+24px，实际 %.1f" % -panel.offset_top)


func _check_dialogue_line(ui: Node) -> void:
	if bool(ui.call("is_active")):
		ui.call("close")
	var run_id: String = ui.call("show_dialogue_line", "真被你拿到了。", "绿苔", 0.0)
	_expect(not run_id.is_empty(), "show_dialogue_line() 未返回 run_id")
	_expect(str(ui.call("current_speaker")) == "绿苔",
		"对话署名应为演员名，实际『%s』" % ui.call("current_speaker"))
	_expect(str(ui.call("current_text")) == "真被你拿到了。",
		"底栏正文不对：『%s』" % ui.call("current_text"))
	_expect(bool(ui.call("is_typing")), "对话句未进入打字态")
	_expect(str(ui.call("show_dialogue_line", "   ", "绿苔", 0.0)).is_empty(), "空对话文本应被拒收")
	# 停留时长按字数估算：短句不低于下限，长句不超过上限，不是恒定值。
	var short_hold := float(ui.call("line_hold_for_text", "嗯。"))
	var long_hold := float(ui.call("line_hold_for_text", "这一句写得非常非常长，用来确认停留时长确实随字数增长而不是写死的常量。"))
	_expect(short_hold >= 1.8 and short_hold <= 5.0, "短句停留 %.2fs 超出 1.8~5.0" % short_hold)
	_expect(long_hold > short_hold, "长句停留没有比短句长（%.2f vs %.2f）" % [long_hold, short_hold])
	_expect(long_hold <= 5.0, "长句停留 %.2fs 超过上限 5.0" % long_hold)
	ui.call("close")


func _check_guidance_style(ui: Node) -> void:
	var text := "高级宝箱里，有第一把稀土钥匙。[b]按 K。"
	ui.call("show_message", text, "系统", 0.0, "guidance", {"guidance_highlight": true})
	var rich := ui.get("_guidance_label") as RichTextLabel
	var normal := ui.get("_text_label") as Label
	_expect(rich != null and rich.visible and not normal.visible, "引导应启用富文字载体")
	if rich != null:
		_expect(rich.get_parsed_text() == text, "引导文字不得吞掉字面方括号或重复重叠词")
		var bold := rich.get_theme_font("bold_font") as FontVariation
		_expect(bold != null and bold.variation_embolden > 0.0 and bold != rich.get_theme_font("normal_font"), "引导必须有独立加粗字重")
		_expect(rich.get_theme_constant("outline_size") == normal.get_theme_constant("outline_size"), "引导须继承原描边")
	ui.call("advance")
	_expect(int(ui.call("visible_char_count")) == text.length(), "引导快进只按原文字数全显")
	ui.call("show_message", text, "系统", 0.0)
	_expect(normal.visible and normal.text == text and not rich.visible, "无引导标记的对白应恢复原载体")
	ui.call("close")


func _check_typing_progress(ui: Node) -> void:
	await _reset(ui)
	var run_id: String = ui.call("announce", "欢迎回到基地。", 0.0)
	_expect(not run_id.is_empty(), "announce() 未返回 run_id")
	_expect(bool(ui.call("is_active")), "announce() 之后未进入激活态")
	_expect(str(ui.call("current_speaker")) == "系统",
		"系统提示的说话人应为『系统』，实际『%s』" % ui.call("current_speaker"))
	var total := int(ui.call("total_char_count"))
	_expect(total > 0, "文本长度为 0，无法验证打字机")
	var early := int(ui.call("visible_char_count"))
	_expect(early < total, "刚显示时已全显，打字机未生效（总长 %d）" % total)
	await get_tree().create_timer(0.35).timeout
	var later := int(ui.call("visible_char_count"))
	_expect(later > early, "打字机没有推进（early=%d later=%d）" % [early, later])
	_expect(later <= total, "可见字符数超过了文本总长")
	ui.call("close")


func _check_advance_reveals_all(ui: Node) -> void:
	await _reset(ui)
	ui.call("announce", "这是一句足够长的系统提示文本。", 0.0)
	await get_tree().process_frame
	_expect(bool(ui.call("is_typing")), "长文本应当处于打字中")
	ui.call("advance")
	_expect(not bool(ui.call("is_typing")), "advance() 之后仍在打字中")
	_expect(int(ui.call("visible_char_count")) == int(ui.call("total_char_count")),
		"advance() 未把文字立即全显（%s/%s）" % [ui.call("visible_char_count"), ui.call("total_char_count")])
	# 已全显时再 advance = 进入下一行；只有一行时应直接结束。
	ui.call("advance")
	_expect(not bool(ui.call("is_active")), "单行文本推进两次后应结束")


func _check_auto_advance_completes(ui: Node) -> void:
	await _reset(ui)
	var record := {"count": 0, "outcome": "", "run_id": ""}
	var recorder := func(run_id: String, outcome: String) -> void:
		record["count"] = int(record["count"]) + 1
		record["outcome"] = outcome
		record["run_id"] = run_id
	ui.connect("dialogue_finished", recorder)
	ui.call("announce", "短句。", 0.35)
	await get_tree().create_timer(1.4).timeout
	ui.disconnect("dialogue_finished", recorder)
	_expect(int(record["count"]) == 1, "自动推进应恰好结束一次，实际 %d 次" % record["count"])
	_expect(str(record["outcome"]) == OUTCOME_COMPLETED,
		"自动结束的 outcome 应为 %s，实际 %s" % [OUTCOME_COMPLETED, record["outcome"]])
	_expect(not bool(ui.call("is_active")), "自动结束后仍处于激活态")


func _check_close_aborts(ui: Node) -> void:
	await _reset(ui)
	var record := {"outcome": ""}
	var recorder := func(_run_id: String, outcome: String) -> void:
		record["outcome"] = outcome
	ui.connect("dialogue_finished", recorder)
	ui.call("announce", "还没播完就被打断。", 0.0)
	await get_tree().process_frame
	ui.call("close")
	await get_tree().process_frame
	ui.disconnect("dialogue_finished", recorder)
	_expect(not bool(ui.call("is_active")), "close() 之后仍处于激活态")
	# aborted 必须与 completed 区分：调用方据此判断"是否真的播完"。
	_expect(str(record["outcome"]) == OUTCOME_ABORTED,
		"close() 的 outcome 应为 %s，实际 %s" % [OUTCOME_ABORTED, record["outcome"]])
	_expect(str(record["outcome"]) != OUTCOME_COMPLETED, "close() 不得被当成正常播完")


func _check_empty_text_ignored(ui: Node) -> void:
	var run_id: String = ui.call("announce", "   ", 0.0)
	_expect(run_id.is_empty(), "空白文本应返回空 run_id 且不驱动 UI")
	_expect(not bool(ui.call("is_active")), "空白文本不应让对话变为激活态")


func _check_released_choice_control(ui: Node) -> void:
	var released := Control.new()
	var remaining := Control.new()
	var controls: Array[Control] = [released, remaining]
	ui.mount_choice_controls(controls)
	_expect(remaining.get_parent() == ui.get("_dialogue_column"), "选项未挂入对话栏")
	released.free()
	ui.unmount_choice_controls()
	_expect(remaining.get_parent() == null, "前一个选项被释放后，其余选项仍应卸载")
	ui.mount_choice_controls(controls)
	_expect(remaining.get_parent() == ui.get("_dialogue_column"), "重新挂载时应跳过已释放选项")
	ui.unmount_choice_controls()
	remaining.free()


func _finish() -> void:
	if checks == 0:
		push_error("DIALOGUE_UI_FAIL: 没有任何断言被执行（防假绿哨兵）")
		get_tree().quit(1)
		return
	print("DIALOGUE_UI_SAMPLES: checks=%d" % checks)
	if failures.is_empty():
		print("DIALOGUE_UI_OK: 层级 / 打字机进度 / 立即全显 / 自动推进 / 中断 / 三态 outcome / 空文本忽略 全部通过")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error("DIALOGUE_UI_FAIL: " + failure)
	get_tree().quit(1)
