extends Node
## `RUN-BANK` 归航入账滚动的回归入口。
##
## 判据只钉**可量化的东西**：滚动时长/取值的逐点数值、回执"读即消费"、
## 以及三条源码门禁（回执不落盘、写盘成功后才盖章、滚动期间不许被刷新覆盖）。
## "好不好看"不在这里下结论 —— 那要真渲染，属未执行项。

const COIN_BANK_ROLL := preload("res://src/base/CoinBankRoll.gd")
const BASE_MANAGER_SOURCE := "res://src/base/BaseManager.gd"
const BASE_DATA_SOURCE := "res://src/base/BaseData.gd"
const TOWER_SOURCE := "res://src/world3d/TowerDescent3D.gd"

var failures: Array[String] = []


func _ready() -> void:
	_check_roll_spec()
	_check_receipt_one_shot()
	_check_source_gates()
	if failures.is_empty():
		print(
			"COIN_BANK_ROLL_OK: duration/value/one-shot receipt pinned; "
			+ "receipt stays out of save, staged only after save, roll not overwritten"
		)
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


func _check_roll_spec() -> void:
	# ——— 触发门槛：0 与负数不播（死亡不演"掉钱"）———
	if COIN_BANK_ROLL.should_roll(0):
		failures.append("delta=0 被判成可播")
	if COIN_BANK_ROLL.should_roll(-5):
		failures.append("负 delta 被判成可播")
	if not COIN_BANK_ROLL.should_roll(1):
		failures.append("delta=1 不可播")

	# ——— 时长：0 输入为 0，小额有下限，大额封顶，随金额单调 ———
	if COIN_BANK_ROLL.duration_seconds(0) != 0.0:
		failures.append("不播的输入却返回了非零时长")
	var small := COIN_BANK_ROLL.duration_seconds(1)
	if small < COIN_BANK_ROLL.MIN_SECONDS or small > COIN_BANK_ROLL.MAX_SECONDS:
		failures.append("delta=1 时长越界：%.4f" % small)
	var expected_402 := 0.75 + 0.0006 * 402.0
	var actual_402 := COIN_BANK_ROLL.duration_seconds(402)
	if absf(actual_402 - expected_402) > 0.0001:
		failures.append("delta=402 时长 %.4f != %.4f" % [actual_402, expected_402])
	if absf(COIN_BANK_ROLL.duration_seconds(100000) - COIN_BANK_ROLL.MAX_SECONDS) > 0.0001:
		failures.append("大额时长没有封顶到 MAX_SECONDS")
	var previous := 0.0
	for delta in [1, 10, 100, 500, 1000, 5000, 100000]:
		var current := COIN_BANK_ROLL.duration_seconds(int(delta))
		if current < previous:
			failures.append("时长随金额下降：delta=%d" % int(delta))
		previous = current

	# ——— 取值：端点精确、单调、越界钳制、负数 before 归零 ———
	if COIN_BANK_ROLL.display_value(0.0, 0, 402) != 0:
		failures.append("t=0 不是入账前总额")
	if COIN_BANK_ROLL.display_value(1.0, 0, 402) != 402:
		failures.append("t=1 不等于入账后总额")
	if COIN_BANK_ROLL.display_value(3.0, 0, 402) != 402:
		failures.append("t>1 没有钳制到终值")
	if COIN_BANK_ROLL.display_value(1.0, 12345, 0) != 12345:
		failures.append("delta=0 时改动了原有余额")
	if COIN_BANK_ROLL.display_value(0.0, -10, 5) != 0:
		failures.append("负 before 没有被钳到 0")
	var mid := COIN_BANK_ROLL.display_value(0.5, 100, 200)
	if mid <= 100 or mid >= 300:
		failures.append("t=0.5 的取值不在区间内：%d" % mid)
	var last := -1
	for step in range(0, 101):
		var current := COIN_BANK_ROLL.display_value(float(step) / 100.0, 17, 402)
		if current < last:
			failures.append("取值随进度回退：step=%d" % step)
			break
		last = current
	if last != 419:
		failures.append("滚动终值不是 before+delta：%d" % last)

	# ——— 浮字：全角加号，非负 ———
	if COIN_BANK_ROLL.tag_text(402) != "＋402":
		failures.append("浮字文案不是全角「＋N」：%s" % COIN_BANK_ROLL.tag_text(402))
	if COIN_BANK_ROLL.tag_text(-3) != "＋0":
		failures.append("负 delta 的浮字没有归零")


func _check_receipt_one_shot() -> void:
	if BaseManager == null:
		failures.append("BaseManager 不在树上，无法验证回执")
		return
	# 隔离用户目录下首次进入不该有回执（回执只在结算写盘成功后盖章）。
	if not BaseManager.peek_pending_bank_receipt().is_empty():
		failures.append("未结算却存在归航入账回执")
	if not BaseManager.take_pending_bank_receipt().is_empty():
		failures.append("空回执取走时返回了内容")
	# 直接盖一份：断言字段语义与"读即消费"。
	BaseManager.call("_stage_bank_receipt", 100, 402)
	var peeked := BaseManager.peek_pending_bank_receipt()
	if int(peeked.get("before", -1)) != 100:
		failures.append("回执 before 不对：%s" % str(peeked))
	if int(peeked.get("delta", -1)) != 402:
		failures.append("回执 delta 不对：%s" % str(peeked))
	if int(peeked.get("after", -1)) != 502:
		failures.append("回执 after 不是 before+delta：%s" % str(peeked))
	if BaseManager.peek_pending_bank_receipt().is_empty():
		failures.append("peek 把回执消费掉了")
	var taken := BaseManager.take_pending_bank_receipt()
	if int(taken.get("delta", 0)) != 402:
		failures.append("take 没有返回整份回执")
	if not BaseManager.peek_pending_bank_receipt().is_empty():
		failures.append("take 之后回执仍然存在（会重复播第二遍）")
	# 0 与负数不得盖章：死亡不能留下"入账 0"的假回执。
	BaseManager.call("_stage_bank_receipt", 500, 0)
	if not BaseManager.peek_pending_bank_receipt().is_empty():
		failures.append("delta=0 也盖了回执")
	BaseManager.take_pending_bank_receipt()


func _check_source_gates() -> void:
	var tower := _read_source(TOWER_SOURCE)
	var manager := _read_source(BASE_MANAGER_SOURCE)
	var data := _read_source(BASE_DATA_SOURCE)
	if tower.is_empty() or manager.is_empty() or data.is_empty():
		failures.append("读不到源码，源码门禁未执行")
		return
	# ① 回执不得进长期档：BaseData 里出现回执字段 = 读档重播入账。
	if data.contains("bank_receipt"):
		failures.append("BaseData 出现归航入账回执字段（会随存档重播）")
	# ② 盖章必须在写盘成功之后：先落盘再盖章，否则钱没进账却已经播了动画。
	var save_at := manager.find("save_base(\"run_settlement:%s\"")
	var stage_at := manager.find("_stage_bank_receipt(old_points, extraction_points)")
	if save_at < 0 or stage_at < 0:
		failures.append("结算提交里找不到写盘或盖章语句")
	elif stage_at < save_at:
		failures.append("盖章早于写盘成功判断")
	# ③ 滚动期间不许被 `_refresh_tower_hud` 覆盖成本。
	var refresh_body := _function_body(tower, "_refresh_tower_hud")
	if refresh_body.is_empty():
		failures.append("找不到 _refresh_tower_hud")
	elif not refresh_body.contains("if _coin_bank_roll_active:"):
		failures.append("_refresh_tower_hud 没有滚动期间的写入守卫")
	# ④ 远征不消费回执：跳过要早于 take。
	var play_body := _function_body(tower, "_try_play_pending_coin_bank")
	if play_body.is_empty():
		failures.append("找不到 _try_play_pending_coin_bank")
	else:
		var gate_at := play_body.find("is_expedition()")
		var take_at := play_body.find("take_pending_bank_receipt")
		if gate_at < 0:
			failures.append("归航滚动没有远征场景的门")
		elif take_at >= 0 and gate_at > take_at:
			failures.append("远征门在消费回执之后才判（远征会把回执吃掉）")


func _read_source(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


## 取 `func <name>` 到下一个顶层 `func ` 之间的正文（够用即可，不追求语法完备）。
func _function_body(source: String, name: String) -> String:
	var start := source.find("func %s(" % name)
	if start < 0:
		return ""
	var next := source.find("\nfunc ", start + 1)
	return source.substr(start, (next - start) if next > start else -1)
