extends Node
## `RUN-BANK` 归航入账的回归入口。
##
## 判据只钉**可量化的东西**：滚动时长/取值的逐点数值、回执"读即消费"、
## 入账横扫"写盘成功才清局内账户"、惩罚先于入账的源码顺序，
## 以及四条源码门禁（回执不落盘、写盘成功后才盖章、滚动期间不许被刷新覆盖、
## 死亡/中途退出必须先调用 `_forfeit_run_coins`）。
## "好不好看"不在这里下结论 —— 那要真渲染，属未执行项。

const COIN_BANK_ROLL := preload("res://src/base/CoinBankRoll.gd")
const BASE_MANAGER_SOURCE := "res://src/base/BaseManager.gd"
const BASE_DATA_SOURCE := "res://src/base/BaseData.gd"
const TOWER_SOURCE := "res://src/world3d/TowerDescent3D.gd"
const DUNGEON_SOURCE := "res://src/world3d/Dungeon3D.gd"

var failures: Array[String] = []


func _ready() -> void:
	_check_roll_spec()
	_check_receipt_one_shot()
	_check_sweep_contract()
	_check_source_gates()
	await _check_label()
	if failures.is_empty():
		print(
			"COIN_BANK_ROLL_OK: duration/value/one-shot receipt pinned; "
			+ "sweep writes before clearing run coins; forfeit judged before banking; "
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


## 横扫入账的账目契约：**写盘成功才清局内账户**，且 0 金额不落盘。
## 场景侧的"清 0 在成功之后"由源码门禁钉住（见 `_check_source_gates`）。
func build_runtime_save_snapshot() -> Dictionary:
	return {"valid": true, "checkpoint_id": "coin_test", "run_currency": 37, "run_value": 37}


func _check_sweep_contract() -> void:
	if BaseManager == null:
		failures.append("BaseManager 不在树上，无法验证横扫入账")
		return
	var before := BaseManager.get_extraction_points()
	# 0 与负数：不写盘、不改余额、不盖回执。
	var zero := BaseManager.sweep_run_coins_into_bank(0)
	if bool(zero.get("success", true)):
		failures.append("金额 0 竟然转账成功")
	if BaseManager.get_extraction_points() != before:
		failures.append("金额 0 改动了基地余额")
	if not BaseManager.peek_pending_bank_receipt().is_empty():
		failures.append("金额 0 盖了回执")
	# 正数：余额精确增加、盖回执、回执 before 是转账前余额。
	BaseManager.register_runtime_checkpoint_provider(self)
	var original := BaseManager.get_active_run_checkpoint()
	BaseManager.force_save_failure_for_test = true
	var rejected := BaseManager.sweep_run_coins_into_bank(37)
	BaseManager.force_save_failure_for_test = false
	if rejected.get("reason") != "save_failed" or BaseManager.get_extraction_points() != before or BaseManager.get_active_run_checkpoint() != original or not BaseManager.peek_pending_bank_receipt().is_empty():
		failures.append("写盘失败未完整回滚余额、行动快照和回执")
	var swept := BaseManager.sweep_run_coins_into_bank(37)
	BaseManager.unregister_runtime_checkpoint_provider(self, false)
	BaseManager.load_base()
	var restored := BaseManager.get_active_run_checkpoint()
	if int(restored.get("run_currency", -1)) != 0 or int(restored.get("run_value", -1)) != 0:
		failures.append("入账后读档仍可重复领取局内金币")
	if not bool(swept.get("success", false)):
		failures.append("转账失败：%s" % str(swept))
	if BaseManager.get_extraction_points() != before + 37:
		failures.append(
			"转账后余额不对：%d != %d" % [BaseManager.get_extraction_points(), before + 37]
		)
	var receipt := BaseManager.peek_pending_bank_receipt()
	if int(receipt.get("before", -1)) != before:
		failures.append("横扫回执的 before 不是转账前余额：%s" % str(receipt))
	if int(receipt.get("delta", -1)) != 37:
		failures.append("横扫回执的 delta 不对：%s" % str(receipt))
	if int(receipt.get("after", -1)) != before + 37:
		failures.append("横扫回执的 after 不是 before+delta：%s" % str(receipt))
	BaseManager.take_pending_bank_receipt()
	# 还原：本用例是隔离用户目录，但也不留余额漂移给后续断言。
	if not BaseManager.spend_extraction_points(37):
		failures.append("无法还原转账，后续断言余额会漂移")


func _check_label() -> void:
	var label := preload("res://src/ui/CoinBankLabel.gd").new()
	add_child(label)
	label.show_balance(9)
	label.play_roll(9, 5, 14)
	label.show_balance(99)
	label.play_roll(9, 7, 16)
	if label.text != "金币：◈ 9" or label.get_roll_state() != {"active": true, "delta": 5}:
		failures.append("滚动首帧被刷新或重复回执覆盖")
	var tag := label.get_node_or_null("CoinBankDeltaTag") as Label
	if tag == null or tag.text != "＋5":
		failures.append("入账浮字缺失或金额错误")
	await get_tree().create_timer(2.0).timeout
	if label.is_rolling() or label.text != "金币：◈ 14" or is_instance_valid(tag):
		failures.append("滚动未正确结束或浮字未清理")
	label.show_balance(99)
	if label.text != "金币：◈ 99":
		failures.append("动画结束后不能刷新余额")
	label.queue_free()


func _check_source_gates() -> void:
	var tower := _read_source(TOWER_SOURCE)
	var manager := _read_source(BASE_MANAGER_SOURCE)
	var data := _read_source(BASE_DATA_SOURCE)
	var dungeon := _read_source(DUNGEON_SOURCE)
	if tower.is_empty() or manager.is_empty() or data.is_empty() or dungeon.is_empty():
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
	# ③ 滚动期间不得覆盖显示值。
	var refresh_body := _function_body(tower, "_refresh_tower_hud")
	if refresh_body.is_empty():
		failures.append("找不到 _refresh_tower_hud")
	elif not refresh_body.contains("_tower_base_currency_label.is_rolling()"):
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
	# ⑤ 横扫入账：必须"人在基地"才转，且**写盘成功之后**才清局内账户。
	var sweep_body := _function_body(tower, "_maybe_sweep_run_coins_into_base")
	if sweep_body.is_empty():
		failures.append("找不到 _maybe_sweep_run_coins_into_base")
	else:
		if not sweep_body.contains("is_player_inside_facility()"):
			failures.append("横扫入账没有「人在基地」的门")
		var commit_at := sweep_body.find("sweep_run_coins_into_bank(coins)")
		var clear_at := sweep_body.find("GameManager.currency = 0")
		if commit_at < 0 or clear_at < 0:
			failures.append("横扫入账缺少转账或清账户语句")
		elif clear_at < commit_at:
			failures.append("横扫入账先清局内账户再写盘（写失败就白丢）")
	# ⑥ 进基地先结账，再看有没有待播滚动。
	if refresh_body.contains("_maybe_sweep_run_coins_into_base()"):
		var sweep_call := refresh_body.find("_maybe_sweep_run_coins_into_base()")
		var play_call := refresh_body.find("_try_play_pending_coin_bank()")
		if play_call >= 0 and sweep_call > play_call:
			failures.append("_refresh_tower_hud 先播滚动再结账（本帧看不出入账）")
	elif not refresh_body.is_empty():
		failures.append("_refresh_tower_hud 没有调用归航入账")
	# ⑦ 死亡：惩罚必须在 `run_completed` 之前落地。
	var death_body := _function_body(dungeon, "_finish_run")
	if death_body.is_empty():
		failures.append("找不到 Dungeon3D._finish_run")
	else:
		var forfeit_at := death_body.find("_forfeit_run_coins(\"death\")")
		var emit_at := death_body.find("run_completed.emit(")
		if forfeit_at < 0:
			failures.append("死亡路径没有作废局内金币")
		elif emit_at >= 0 and forfeit_at > emit_at:
			failures.append("死亡作废发生在 run_completed 之后")
	# ⑧ 中途退出的两条入口都必须先作废，否则玩家会带着钱走进基地。
	for entry in ["_confirm_initial_loop_retreat", "_confirm_expedition_exit"]:
		var body := _function_body(tower, entry)
		if body.is_empty():
			failures.append("找不到 %s" % entry)
		elif not body.contains("_forfeit_run_coins("):
			failures.append("%s 没有作废局内金币（中途退出会当成成功撤离）" % entry)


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
