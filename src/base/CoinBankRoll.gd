extends RefCounted
## 归航入账的**数字滚动**规格 —— 纯函数，唯一真源。
##
## 为什么单独一份而不是写在 HUD 里：滚动时长与逐帧取值要能被无头验收逐值钉住
## （`verify_coin_bank_roll` 直接调这里）。写在 HUD 里就只剩"截图看着像"，
## 而"滚了多久""末帧是不是正好等于终值"这类判据，截图量不出来。
##
## 本文件不读存档、不碰节点、不知道金币存在哪，只回答三件事：
##   ① 这么大一笔该滚多久  ② 进度 t 时该显示多少  ③ 浮字写什么
##
## 规则出处：`docs/v0.1/design/基地经济与存档结算设计.md`「归航入账与数字滚动」。

## 时长下限：再小的一笔也要看得见"在滚"。低于 0.75s 会被读成瞬间跳变。
const MIN_SECONDS := 0.75
## 时长上限：归航是过渡不是演出。滚 2 秒以上，玩家会以为卡住了。
const MAX_SECONDS := 1.80
## 每 1 金币加多少秒。402 金币 → 0.75 + 0.24 = 0.99s。
const SECONDS_PER_COIN := 0.0006

## 浮字：延迟起手（先让数字滚起来）、上升距离、上升时长。淡出另有 0.18s 尾段。
## 延迟 0.18s 是为了让浮字和数字**错开** —— 同时出现会像两个都在闪。
const TAG_DELAY := 0.18
const TAG_LIFT := 22.0
const TAG_SECONDS := 1.10


## 这一笔要不要播。0 与负数都不播：死亡时不该演一段"掉钱"。
static func should_roll(delta: int) -> bool:
	return delta > 0


## 滚动时长（秒）。不播的输入返回 0.0，调用方据此跳过整个动画。
static func duration_seconds(delta: int) -> float:
	if not should_roll(delta):
		return 0.0
	return clampf(
		MIN_SECONDS + SECONDS_PER_COIN * float(delta), MIN_SECONDS, MAX_SECONDS
	)


## 进度 `progress`（0..1）时的显示值。
##
## 曲线用 ease-out cubic：`e = 1-(1-t)^3`。前段快、末段收 —— 读起来是"数钱"，
## 线性插值读起来像进度条，而进度条在这里没有对应的物理量。
##
## **必须满足 `progress=1 ⇒ before+delta`**：HUD 的末帧定格还要再对一次权威值，
## 这条只是保证"看着滚到位了"，不是账目真源。
static func display_value(progress: float, before: int, delta: int) -> int:
	var start := maxi(0, before)
	var span := maxi(0, delta)
	if span == 0:
		return start
	var t := clampf(progress, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)
	return start + int(round(float(span) * eased))


## 浮字文案。全角 `＋`：与 HUD 现有的「金币：◈ N」同一套棱镜排印，
## 半角 `+` 在这个字号下会贴住数字。
static func tag_text(delta: int) -> String:
	return "＋%d" % maxi(0, delta)
