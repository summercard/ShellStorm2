extends Node
## 实拍：2026-12-02 主界面调整（四条要求的视觉证据）。
##
## headless 探针只能证明"节点在、可见性对、叠放次序对"，证明不了
## "血条刻度和端帽看着舒不舒服""电芯像不像电池""空快捷槽只剩 [3] 干不干净"。
## 所以必须出图。
##
## 三张图各判一件事：
##   · full —— 满血：外框/端帽/刻度在红条上，电芯三格点亮 + 正极凸头；
##   · 62   —— 掉血：空槽斜纹 + 刻度能读出"掉了多少"；
##   · 25   —— 告急：外框与读数同时转红（同一条 30% 阈值）。
##
## 窗口必须窗口化跑（`--headless` 下 `frame_post_draw` 不触发，截图段会被静默跳过）：
##   godot --path . --resolution 1920x1000 --scene res://tests/verification/capture_hud_layout_20261202.tscn
## 输出：`outputs/verification/hud_layout_20261202_*.png`（全屏 + 左上/左下放大）

const SCENE_PATH := "res://scenes/TowerDescent3D.tscn"
const OUT_DIR := "res://outputs/verification"
## 左上（血条 + 电芯 + 世界时钟）在 1920×1000 窗口里的裁剪盒。
const LEFT_TOP_BOX := Rect2i(0, 0, 560, 280)
## 左下（翻滚环 + 两个快捷槽）。
const LEFT_BOTTOM_BOX := Rect2i(40, 860, 380, 140)
const ZOOM_FACTOR := 3


func _ready() -> void:
	var tower := (load(SCENE_PATH) as PackedScene).instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.run_seed_override = 8312026
	add_child(tower)
	for _frame in range(10):
		await get_tree().process_frame
	if not tower.generate_through_floor_for_test(99):
		print("CAPTURE_HUD_LAYOUT_FAIL cannot_generate_99f")
		get_tree().quit(1)
		return
	for _frame in range(6):
		await get_tree().process_frame
	# 冻住场景主循环：血条白段/刻度相位都由本脚本手动推，三张图才可复现。
	tower.set_process(false)
	var hp_bar := tower.hp_bar
	if hp_bar == null:
		print("CAPTURE_HUD_LAYOUT_FAIL hp_bar_missing")
		get_tree().quit(1)
		return
	var full_hp := int(maxf(1.0, hp_bar.max_value))

	# ① 满血
	tower.call("_on_player_hp_changed", full_hp, full_hp)
	for _step in 40:
		tower.call("_tick_player_health_bar_delay", 0.05)
	await _shoot("hud_layout_20261202_1_full")

	# ② 62%：白段收干净，露出斜纹空槽与刻度
	tower.call("_on_player_hp_changed", int(round(float(full_hp) * 0.62)), full_hp)
	for _step in 80:
		tower.call("_tick_player_health_bar_delay", 0.05)
		tower.call("_tick_player_vitals_fx", 0.05)
	await _shoot("hud_layout_20261202_2_62pct")

	# ③ 25%：告急态（外框转红）
	tower.call("_on_player_hp_changed", int(round(float(full_hp) * 0.25)), full_hp)
	for _step in 80:
		tower.call("_tick_player_health_bar_delay", 0.05)
		tower.call("_tick_player_vitals_fx", 0.05)
	await _shoot("hud_layout_20261202_3_critical")

	print("CAPTURE_HUD_LAYOUT_OK")
	get_tree().quit(0)


func _shoot(tag: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null:
		print("CAPTURE_HUD_LAYOUT_FAIL null_image %s" % tag)
		return
	image.convert(Image.FORMAT_RGBA8)
	image.save_png("%s/%s.png" % [OUT_DIR, tag])
	for entry in [["lt", LEFT_TOP_BOX], ["lb", LEFT_BOTTOM_BOX]]:
		var name := str(entry[0])
		var box: Rect2i = entry[1]
		var clipped := box.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		if not clipped.has_area():
			continue
		var zoom := image.get_region(clipped)
		zoom.resize(
			clipped.size.x * ZOOM_FACTOR,
			clipped.size.y * ZOOM_FACTOR,
			Image.INTERPOLATE_NEAREST
		)
		zoom.save_png("%s/%s_%s_zoom.png" % [OUT_DIR, tag, name])
