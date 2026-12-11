class_name ScreenVeil
extends CanvasLayer
## 全屏黑幕的唯一实现。开场转场（P1 的黑幕、CG 与面罩之间的遮切）共用这一个组件。
##
## 为什么要有它（2026-12-10 主人反馈「不要用补丁的方式」）：
## 之前塔楼为了"第一帧之前就盖住"，自己新建了一个 `CanvasLayer + ColorRect("BlackVeil")`，
## 再靠节点名把它交给剧情控制器 —— 那是跨节点的私有约定，谁改名字谁就静默失效。
## 现在两侧都只认这个类型：塔楼 `ScreenVeil.raise()` 建、剧情侧拿到实例直接淡出，
## 不存在"按名字找孩子"这一层。
##
## 只做一件事：一个可淡入淡出的全屏黑色 `ColorRect`。不改画面其它层、不吃输入。

const LAYER_INDEX := 101
const NODE_NAME := "ScreenVeil"

var _rect: ColorRect = null
var _tween: Tween = null


## 建一块已铺满（alpha=1）的黑幕。已存在则直接复用。
static func raise(parent: Node, layer_index := LAYER_INDEX) -> ScreenVeil:
	if parent == null or not parent.is_inside_tree():
		return null
	for child in parent.get_children():
		if child is ScreenVeil:
			return child as ScreenVeil
	var veil := ScreenVeil.new()
	veil.name = NODE_NAME
	veil.layer = layer_index
	parent.add_child(veil)
	veil.cover_now()
	return veil


## 全屏盖满，不播动画。
func cover_now() -> void:
	_ensure_rect()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	_rect.color.a = 1.0
	visible = true


## 淡到目标透明度。`duration <= 0` 立刻到位。
func fade_to(alpha: float, duration: float) -> void:
	_ensure_rect()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	var target := clampf(alpha, 0.0, 1.0)
	visible = true
	if duration <= 0.0:
		_rect.color.a = target
		return
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_rect, "color:a", target, duration)


func alpha() -> float:
	if not is_instance_valid(_rect):
		return 0.0
	return _rect.color.a


func is_fading() -> bool:
	return _tween != null and _tween.is_valid()


func _ensure_rect() -> void:
	if is_instance_valid(_rect):
		return
	_rect = ColorRect.new()
	_rect.name = "Fill"
	_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
