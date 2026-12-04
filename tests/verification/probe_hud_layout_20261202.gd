extends Node
## 2026-12-02 主界面调整验收（主人四条要求）。
##
## ① 左下两个快捷槽：空态只留 `[3]` / `[4]`，不得再出现「空」字与方块背板；
## ② 右上「地点」标签去掉（`_hud_floor_label` 隐藏，方法契约保留）；
## ③ 左上最上一行白字去掉、塔楼种子去掉、世界时钟从右上挪到左上并带年月日；
## ④ 血条结构层（外框/刻度/端帽）与电芯（外壳+电芯+正极凸头）就位且叠放次序正确。
##
## 只验结构与可见性。像素观感必须另外真渲染截图，本用例不做替代。

const SCENE := "res://scenes/TowerDescent3D.tscn"


func _ready() -> void:
	var failures: Array[String] = []
	var tower := (load(SCENE) as PackedScene).instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = 8312026
	add_child(tower)
	for _frame in range(8):
		await get_tree().process_frame
	if not tower.generate_through_floor_for_test(99):
		failures.append("无法生成 99F 用于 HUD 验收")
		_finish(failures)
		return
	for _frame in range(4):
		await get_tree().process_frame

	var hud := tower.get_node_or_null("HUD/ReferenceCombatHUD") as Control
	_check(hud != null, "ReferenceCombatHUD 缺失", failures)
	if hud == null:
		_finish(failures)
		return

	# ① 左上最高一行白字：整块不建节点
	var top_line_found := false
	for child in hud.get_children():
		var label := child as Label
		if label != null and label.visible and label.text.contains("弹壳风暴"):
			top_line_found = true
	_check(not top_line_found, "左上最上一行白字仍在（要求③）", failures)

	# ② 塔楼种子：隐藏但文本契约仍在
	var seed_label := tower.get("seed_label") as Label
	_check(seed_label != null, "seed_label 节点被删（探针契约会红）", failures)
	if seed_label != null:
		_check(not seed_label.visible, "塔楼种子仍可见（要求③）", failures)
		_check(
			seed_label.text == "塔楼种子 %d" % int(tower.run_seed),
			"塔楼种子文本契约漂移：%s" % seed_label.text,
			failures
		)

	# ③ 右上地点标签：隐藏
	var floor_label := tower.get("_hud_floor_label") as Label
	_check(floor_label != null, "_hud_floor_label 节点被删", failures)
	if floor_label != null:
		_check(not floor_label.visible, "右上地点标签仍可见（要求②）", failures)
		print("PROBE floor_text=%s visible=%s" % [floor_label.text, floor_label.visible])

	# ④ 世界时钟：可见、在左上、带年月日
	var clock := hud.get_node_or_null("WorldDateTimeHUD") as Control
	_check(clock != null, "WorldDateTimeHUD 缺失（base_overhaul_flow 会红）", failures)
	if clock != null:
		var clock_rect := clock.get_global_rect()
		var viewport_size := get_viewport().get_visible_rect().size
		print(
			"PROBE clock rect=%s canvas=%s right_gap=%.1f top=%.1f"
			% [clock_rect, viewport_size, viewport_size.x - clock_rect.end.x, clock_rect.position.y]
		)
		_check(clock.visible, "世界时钟不可见", failures)
		_check(
			clock_rect.position.x <= viewport_size.x * 0.06
				and clock_rect.end.x <= viewport_size.x * 0.45,
			"世界时钟没有落在左上角：%s（canvas %s）" % [clock_rect, viewport_size],
			failures
		)
		var clock_label := clock.find_children("*", "Label", true, false)
		_check(not clock_label.is_empty(), "世界时钟没有 Label", failures)
		if not clock_label.is_empty():
			var clock_text := (clock_label[0] as Label).text
			print("PROBE clock_text=%s" % clock_text)
			# `%04d-%02d-%02d  %02d:%02d` ⇒ 至少 "2075-01-01  09:00"
			_check(
				clock_text.length() >= 16 and clock_text[4] == "-" and clock_text[7] == "-",
				"世界时钟不含年月日：%s" % clock_text,
				failures
			)

	# ⑤ 血条结构层
	var hp_stack := hud.find_child("PlayerHealthBarStack", true, false) as Control
	var hp_bar := hud.find_child("HPBar", true, false) as ProgressBar
	var track := hud.find_child("PlayerHealthBarTrack", true, false) as Control
	var trim := hud.find_child("PlayerHealthBarTrim", true, false) as Control
	var heal := hud.find_child("PlayerHealthBarHeal", true, false) as Control
	_check(hp_stack != null and hp_bar != null, "血条栈/红条缺失", failures)
	_check(track != null, "血条底纹槽缺失", failures)
	_check(trim != null, "血条结构层 PlayerHealthBarTrim 缺失（要求④）", failures)
	_check(heal != null, "回血补条缺失", failures)
	if hp_stack != null and hp_bar != null and track != null and trim != null and heal != null:
		_check(track.get_index() == 0, "底纹槽不在最底层", failures)
		_check(
			trim.get_index() > hp_bar.get_index() and heal.get_index() > trim.get_index(),
			"叠放次序错：应为 底纹 < 红条 < 结构层 < 补条，实际 %d/%d/%d"
				% [track.get_index(), trim.get_index(), heal.get_index()],
			failures
		)
		_check(
			trim.size.is_equal_approx(hp_bar.size),
			"结构层与红条不等尺寸：%s vs %s" % [trim.size, hp_bar.size],
			failures
		)

	# ⑥ 电芯：3 格 + 每格一个核心 + 末端正极凸头
	var battery := hud.find_child("FlashlightBatteryPanel", true, false) as Control
	_check(battery != null, "电芯面板缺失", failures)
	if battery != null:
		var cells := battery.find_children("BatteryCell_*", "Panel", false, false)
		_check(cells.size() == 3, "电芯格数不是 3（实际 %d）" % cells.size(), failures)
		var core_count := 0
		for cell_value in cells:
			var cell := cell_value as Panel
			if cell.find_child("BatteryCellCore", false, false) != null:
				core_count += 1
		_check(core_count == 3, "电芯核心缺失（%d/3）" % core_count, failures)
		_check(
			battery.find_child("BatteryCellNub", true, false) != null,
			"正极凸头 BatteryCellNub 缺失",
			failures
		)

	# ⑦ 快捷槽：空态只留快捷键
	for quick_index in range(2):
		var quick := hud.get_node_or_null("QuickItemHUD_%d" % quick_index) as PanelContainer
		_check(quick != null, "QuickItemHUD_%d 缺失" % quick_index, failures)
		if quick == null:
			continue
		var labels := quick.find_children("*", "Label", true, false)
		var quick_text := ""
		if not labels.is_empty():
			quick_text = (labels[0] as Label).text
		var quick_style := quick.get_theme_stylebox("panel") as StyleBoxFlat
		var quick_alpha := quick_style.bg_color.a if quick_style != null else -1.0
		print(
			"PROBE quick_%d text='%s' bg_alpha=%.2f size=%s"
			% [quick_index, quick_text, quick_alpha, quick.size]
		)
		_check(
			not quick_text.contains("空"),
			"快捷槽仍写着「空」：%s" % quick_text,
			failures
		)
		_check(
			quick_text.begins_with("[%d]" % (quick_index + 3)),
			"快捷槽没有只保留快捷键：%s" % quick_text,
			failures
		)
		_check(quick_alpha <= 0.02, "空快捷槽仍带背板（alpha=%.2f）" % quick_alpha, failures)
		_check(quick.size.x <= 50.0 and quick.size.y <= 48.0, "快捷槽尺寸超契约：%s" % quick.size, failures)

	_finish(failures)


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)


func _finish(failures: Array[String]) -> void:
	if failures.is_empty():
		print("HUD_LAYOUT_20261202_OK: 四条要求全部就位")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)
