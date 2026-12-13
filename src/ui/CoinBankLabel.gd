extends Label
## 仅负责金币读数和浮字。宿主在动画结束时提供最新余额。
signal roll_finished

const COIN_BANK_ROLL = preload("res://src/base/CoinBankRoll.gd")

var _coin_bank_roll_active := false
var _coin_bank_roll_tween: Tween
var _coin_bank_roll_delta := 0
var _coin_bank_tag: Label


func is_rolling() -> bool:
	return _coin_bank_roll_active


func get_roll_state() -> Dictionary:
	return {"active": _coin_bank_roll_active, "delta": _coin_bank_roll_delta}


func show_balance(amount: int) -> void:
	if not _coin_bank_roll_active:
		text = "金币：◈ %d" % amount


func play_roll(before: int, delta: int, after: int) -> void:
	if _coin_bank_roll_active or not COIN_BANK_ROLL.should_roll(delta):
		return
	_coin_bank_roll_active = true
	_coin_bank_roll_delta = delta
	# 首帧先落到"入账前"，否则玩家会先看到终值再往回跳。
	_apply_coin_bank_value(0.0, before, delta)
	_spawn_coin_bank_tag(delta)
	if _coin_bank_roll_tween != null and _coin_bank_roll_tween.is_valid():
		_coin_bank_roll_tween.kill()
	_coin_bank_roll_tween = create_tween()
	_coin_bank_roll_tween.tween_method(
		Callable(self, "_apply_coin_bank_value").bind(before, delta),
		0.0,
		1.0,
		COIN_BANK_ROLL.duration_seconds(delta)
	)
	_coin_bank_roll_tween.finished.connect(_on_coin_bank_roll_finished.bind(after))


func _apply_coin_bank_value(progress: float, before: int, delta: int) -> void:
	text = "金币：◈ %d" % COIN_BANK_ROLL.display_value(
		progress, before, delta
	)
	# 位数在滚动中会变长（9 → 10 → 402），浮字跟着挪，别压住数字。
	_align_coin_bank_tag()


func _on_coin_bank_roll_finished(after: int) -> void:
	_coin_bank_roll_active = false
	_coin_bank_roll_tween = null
	_coin_bank_roll_delta = 0
	show_balance(after)
	roll_finished.emit()


## 数值右侧浮一个「＋N」。滚动只改同一个数字，玩家视线不在左上时看不出入账发生过。
func _spawn_coin_bank_tag(delta: int) -> void:
	if _coin_bank_tag != null and is_instance_valid(_coin_bank_tag):
		_coin_bank_tag.queue_free()
		_coin_bank_tag = null
	var tag := Label.new()
	tag.name = "CoinBankDeltaTag"
	UIStyleFactory.apply_prism_label(tag, "warn", 2, 13)
	tag.text = COIN_BANK_ROLL.tag_text(delta)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 描边口径与另两处基地读数一致（纯黑 0.85 / 5px）：白墙与云海上 4px 发虚。
	tag.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	tag.add_theme_constant_override("outline_size", 5)
	tag.modulate = Color(1.0, 1.0, 1.0, 0.0)
	tag.position = Vector2(0.0, -1.0)
	add_child(tag)
	_coin_bank_tag = tag
	_align_coin_bank_tag()
	var lift_from := tag.position.y
	var tween := tag.create_tween()
	tween.tween_interval(COIN_BANK_ROLL.TAG_DELAY)
	tween.tween_property(tag, "modulate:a", 1.0, 0.12)
	tween.parallel().tween_property(
		tag, "position:y", lift_from - COIN_BANK_ROLL.TAG_LIFT, COIN_BANK_ROLL.TAG_SECONDS
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(tag, "modulate:a", 0.0, 0.18)
	tween.finished.connect(_on_coin_bank_tag_finished.bind(tag))


func _on_coin_bank_tag_finished(tag: Label) -> void:
	if tag == _coin_bank_tag:
		_coin_bank_tag = null
	if tag != null and is_instance_valid(tag):
		tag.queue_free()


func _align_coin_bank_tag() -> void:
	if _coin_bank_tag == null or not is_instance_valid(_coin_bank_tag):
		return
	# 用"当前文本真正要占的宽"，滚动中位数变长时浮字不会压上去。
	var width := maxf(size.x, get_minimum_size().x)
	_coin_bank_tag.position.x = width + 6.0
