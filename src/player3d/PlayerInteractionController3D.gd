class_name PlayerInteractionController3D
extends Node
## 3D世界唯一的“interact”输入入口。
## 可交互对象只实现候选/聚焦/执行协议，不得自行读取E键。

const PROVIDER_GROUP := "interaction_provider_3d"
const INTERACTION_DOT_SCRIPT := preload("res://src/ui/InteractionDot3D.gd")
## provider 没有提供锚点时的兜底高度：悬在对象原点上方，避免圆点埋进地板。
const DOT_ANCHOR_FALLBACK_HEIGHT_M := 1.7
## 不挂圆点的 provider（2026-10-02 主人指定）。
##
## 基地设施保留自己那套「黄色文字提示牌」：牌子的显隐由 BaseFacility3D 自己的
## set_interaction_focus() 负责，这里再挂一个圆点就成了双份提示。
##
## 用脚本路径、而不是 `provider is BaseFacility3D`：控制器在 player3d/ 下，
## 不该为了一条表现策略反向依赖 base3d/。
##
## 🔴 清单写的是**家族**，不是单个文件：匹配时沿 `get_base_script()` 一路向上走。
## 只比 `resource_path` 相等会让子类静默漏网 —— 99F 远征情报室的**中央全息平台**
## （`HologramExpeditionFacility3D extends BaseFacility3D`）就是这么长出一个圆点的
## （2026-10-04 主人指出：「那个圆点没去掉」）；同族的 `WardrobeFacility3D` 一样。
## 代价仍是改了文件名会失效，所以由 verify_interaction_dot_presentation 的
## 「基地设施家族不挂圆点」断言盯着（父类与子类各钉一条）—— 谁动了这条路径，测试当场变红。
const DOT_EXCLUDED_PROVIDER_SCRIPTS := [
	"res://src/base3d/BaseFacility3D.gd",
	# 基地 NPC（2026-11-02 业主：「这个白色的交谈和白点不要了」）。
	#
	# NPC 自己有一块**黄色** `[E] 交谈`（`NpcCharacter3D.PromptLabel`，与基地设施同款
	# 50 号字 / 暖黄），再叠一个白点 + 白色「(e) 交谈」就是两套提示抢同一处。
	# `is_interaction_dot_visible() = false` 只是把圆点**淡出**（还要等插值、期间按键牌
	# 仍可能闪一下）；列进这张表是**根本不创建**节点，行为上更干净。
	"res://src/npc/NpcCharacter3D.gd",
]

var player: Player3D
## 全局白点抑制（主线开场 P1—P5）。`true` = 所有圆点不显示，按 E 仍可用。
var _dots_suppressed := false
var _focused_provider: Node
var _focused_candidate: Dictionary = {}
## 常驻圆点表。键 = `"<provider instance_id>:<anchor index>"`。
##
## 2026-12-02 起一个 provider 可以挂**多个**圆点：门要在两侧各放一个
## （业主：「如果是陷进门里头的话，就在门的两边一边放一个」）。
## 锚点由 provider 的**可选**接口 `get_interaction_dot_anchors() -> Array[Vector3]` 给出；
## 没实现就退回旧的单锚点 `get_interaction_dot_anchor()`，行为与改动前逐字一致。
## 索引 0 是该 provider 的主圆点，`get_interaction_dot_snapshot()` 只报它。
var _dots: Dictionary = {}


func configure(p_player: Player3D) -> void:
	player = p_player
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_refresh_focused_candidate()
	_sync_interaction_dots(delta)


func _exit_tree() -> void:
	for id in _dots.keys():
		var dot: Variant = _dots.get(id)
		if dot != null and is_instance_valid(dot):
			(dot as Node).queue_free()
	_dots.clear()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	request_interaction(true)


func request_interaction(consume_input: bool = false) -> bool:
	if consume_input and is_inside_tree():
		# provider 可能在当前调用栈内同步切换场景；必须先消费输入，
		# 避免旧场景被摘除后仍把同一个事件继续送入旧 Viewport。
		get_viewport().set_input_as_handled()
	if not _can_player_interact():
		_clear_focus()
		return false
	_refresh_focused_candidate()
	if _focused_provider == null or _focused_candidate.is_empty():
		return false
	if not _focused_provider.has_method("perform_interaction"):
		return false
	var performed := bool(_focused_provider.call(
		"perform_interaction", player, _focused_candidate.duplicate()
	))
	if performed and is_inside_tree() and is_instance_valid(_focused_provider):
		# 交互成功的一次性反馈：圆点放大脉冲。读条类交互由进度环触顶自己触发。
		# provider 可能在上面的同步调用中切换场景；脱离树后不要再触碰旧圆点。
		pulse_dot(_focused_provider)
	return performed


func get_focus_snapshot() -> Dictionary:
	if _focused_provider == null or _focused_candidate.is_empty():
		return {}
	return {
		"provider": _focused_provider.name,
		"interaction_id": str(_focused_candidate.get("interaction_id", "")),
		"prompt": str(_focused_candidate.get("prompt", "")),
		"priority": int(_focused_candidate.get("priority", 0)),
		"distance_m": float(_focused_candidate.get("distance_m", INF)),
	}


func _refresh_focused_candidate() -> void:
	if not _can_player_interact() or not is_inside_tree():
		_clear_focus()
		return
	var best_provider: Node = null
	var best_candidate: Dictionary = {}
	for value in get_tree().get_nodes_in_group(PROVIDER_GROUP):
		var provider := value as Node
		if not _provider_is_eligible(provider):
			continue
		var candidate := provider.call("get_interaction_candidate", player) as Dictionary
		if candidate.is_empty() or not bool(candidate.get("available", false)):
			continue
		var position := candidate.get("position", Vector3.INF) as Vector3
		if not position.is_finite():
			continue
		candidate["distance_m"] = player.global_position.distance_to(position)
		if _candidate_is_better(candidate, provider, best_candidate, best_provider):
			best_provider = provider
			best_candidate = candidate
	_set_focus(best_provider, best_candidate)


func _provider_is_eligible(provider: Node) -> bool:
	if (
		provider == null
		or not is_instance_valid(provider)
		or not provider.is_inside_tree()
		or not provider.has_method("get_interaction_candidate")
		or not provider.has_method("perform_interaction")
	):
		return false
	if provider is Node3D:
		return (provider as Node3D).get_world_3d() == player.get_world_3d()
	return true


## 这个 provider 该不该拿圆点。见 DOT_EXCLUDED_PROVIDER_SCRIPTS 的说明。
##
## 沿基类链匹配：豁免一个家族，子类自动继承（全息远征设施 / 衣柜设施都是
## `extends BaseFacility3D`，它们和黄字提示牌的关系与父类完全相同）。
func _provider_uses_dot(provider: Node) -> bool:
	var cursor := provider.get_script() as Script
	while cursor != null:
		if DOT_EXCLUDED_PROVIDER_SCRIPTS.has(cursor.resource_path):
			return false
		cursor = cursor.get_base_script()
	return true


func _candidate_is_better(
	candidate: Dictionary,
	provider: Node,
	current: Dictionary,
	current_provider: Node
) -> bool:
	if current_provider == null or current.is_empty():
		return true
	var priority := int(candidate.get("priority", 0))
	var current_priority := int(current.get("priority", 0))
	if priority != current_priority:
		return priority > current_priority
	var distance := float(candidate.get("distance_m", INF))
	var current_distance := float(current.get("distance_m", INF))
	if not is_equal_approx(distance, current_distance):
		return distance < current_distance
	return provider.get_instance_id() < current_provider.get_instance_id()


func _set_focus(provider: Node, candidate: Dictionary) -> void:
	var previous_id := str(_focused_candidate.get("interaction_id", ""))
	var next_id := str(candidate.get("interaction_id", ""))
	if (
		_focused_provider != null
		and is_instance_valid(_focused_provider)
		and (_focused_provider != provider or previous_id != next_id)
		and _focused_provider.has_method("set_interaction_focus")
	):
		_focused_provider.call("set_interaction_focus", _focused_candidate, false)
	_focused_provider = provider
	_focused_candidate = candidate
	if (
		_focused_provider != null
		and _focused_provider.has_method("set_interaction_focus")
	):
		_focused_provider.call("set_interaction_focus", _focused_candidate, true)


func _clear_focus() -> void:
	if (
		_focused_provider != null
		and is_instance_valid(_focused_provider)
		and _focused_provider.has_method("set_interaction_focus")
	):
		_focused_provider.call("set_interaction_focus", _focused_candidate, false)
	_focused_provider = null
	_focused_candidate.clear()


func _can_player_interact() -> bool:
	return (
		player != null
		and is_instance_valid(player)
		and player.is_inside_tree()
		and not get_tree().paused
		and not player.input_locked
		and player.current_hp > 0
	)


# ============================================================================
# 常驻交互圆点
# ----------------------------------------------------------------------------
# 控制器是唯一知道「谁可交互、谁被聚焦、距离多远、按 e 能做什么」的地方，所以圆点
# 也在这里统一创建与驱动：provider 只按需暴露三个可选接口，不实现也能得到一个默认圆点。
#   get_interaction_dot_anchor() -> Vector3    圆点世界锚点（缺省：原点上方）
#   get_interaction_dot_anchors() -> Array[Vector3]  多圆点锚点（可选，覆盖上面那条）
#   is_interaction_dot_visible() -> bool       圆点是否该常驻显示（缺省：true）
#   get_interaction_progress() -> Dictionary   {"active": bool, "progress": float}
# 圆点主色**不在这里分派**：全场是同一个白点，见 InteractionDot3D.DOT_COLOR。
# ============================================================================

func _sync_interaction_dots(delta: float) -> void:
	if player == null or not is_instance_valid(player) or not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	# 暂停时停住动画时间，但位置与可见性继续跟随，暂停画面里圆点不会「卡在半空」。
	var step := 0.0 if tree.paused else delta
	var live_keys := {}
	for value in tree.get_nodes_in_group(PROVIDER_GROUP):
		var provider := value as Node
		if not _provider_is_eligible(provider) or not _provider_uses_dot(provider):
			continue
		var anchors := _dot_anchors(provider)
		if anchors.is_empty():
			continue
		var id := provider.get_instance_id()
		var show := _dot_should_show(provider)
		var focused := provider == _focused_provider
		# 按键牌的功能词只在被聚焦的那个 provider 上显示；其余清空，
		# 免得残留上一句文案（聚焦量平滑衰减期间牌子上会挂着旧词）。
		var prompt_text := str(_focused_candidate.get("prompt", "")) if focused else ""
		# 读条进度是 provider 级状态，一次取出喂给它的每个圆点。
		var progress_active := false
		var progress_value := 0.0
		if provider.has_method("get_interaction_progress"):
			var progress := provider.call("get_interaction_progress") as Dictionary
			progress_active = bool(progress.get("active", false))
			progress_value = float(progress.get("progress", 0.0))
		for index in range(anchors.size()):
			var key := _dot_key(id, index)
			live_keys[key] = true
			var dot := _ensure_dot(provider, key, index)
			if dot == null:
				continue
			var anchor: Vector3 = anchors[index]
			(dot as Node3D).global_position = anchor
			# 距离 →（尺寸档, 清晰度）的映射只有一处实现：圆点脚本里的两个 static。
			# 控制器曾自己抄一份算式，两处口径一旦漂移，「走近才变大」会静默失效 ——
			# 画面看着还行，数字却对不上。故收回成一个真源。
			var distance := player.global_position.distance_to(anchor)
			dot.call("set_approach_from_distance", distance)
			var clarity := INTERACTION_DOT_SCRIPT.clarity_for_distance(distance)
			dot.call("set_visible_state", show)
			dot.call("set_progress", progress_active, progress_value)
			dot.call("set_prompt", prompt_text)
			dot.call("update_state", clarity, focused, step)
	_prune_dots(live_keys)


## provider 的圆点锚点表。多锚点接口优先；没实现就退回旧的单锚点。
##
## 返回的数组顺序有意义：索引 0 是主圆点（快照/脉冲的默认对象）。
func _dot_anchors(provider: Node) -> Array[Vector3]:
	if provider.has_method("get_interaction_dot_anchors"):
		var raw: Variant = provider.call("get_interaction_dot_anchors")
		if raw is Array:
			var valid: Array[Vector3] = []
			for item in raw:
				if item is Vector3 and (item as Vector3).is_finite():
					valid.append(item)
			if not valid.is_empty():
				return valid
	var single: Array[Vector3] = [_dot_anchor(provider)]
	return single


func _dot_key(id: int, index: int) -> String:
	return "%d:%d" % [id, index]


## 让某个 provider 的所有圆点播一次放大脉冲。已在读条中的对象不必调用 ——
## 进度环触顶时圆点会自己触发。
func pulse_dot(provider: Node) -> void:
	if provider == null or not is_instance_valid(provider):
		return
	var id := provider.get_instance_id()
	for key in _dots.keys():
		if not str(key).begins_with("%d:" % id):
			continue
		var dot: Variant = _dots.get(key)
		if dot != null and is_instance_valid(dot):
			(dot as Node).call("play_confirm_pulse")


## 主圆点（索引 0）的快照。多锚点 provider 的其余圆点不在这里报 ——
## 它们与主圆点除世界坐标外全部同源，验收也不需要第二份。
func get_interaction_dot_snapshot(provider: Node) -> Dictionary:
	if provider == null or not is_instance_valid(provider):
		return {}
	var dot: Variant = _dots.get(_dot_key(provider.get_instance_id(), 0))
	if dot == null or not is_instance_valid(dot):
		return {}
	return (dot as Node).call("get_snapshot") as Dictionary


func get_interaction_dot_count() -> int:
	return _dots.size()


func _ensure_dot(provider: Node, key: String, index: int) -> Node:
	# provider 被 free 时圆点作为子节点一并释放，字典里可能留下悬垂引用，
	# 所以先取 Variant 判定有效性 —— 直接 `as Node` 转换已释放对象会报 cast 错误。
	var existing: Variant = _dots.get(key)
	if existing != null and is_instance_valid(existing):
		return existing as Node
	# 用 preload + Node/动态调用，而不是全局类名类型标注：新增的 class_name 在
	# .godot/global_script_class_cache.cfg 刷新前用全局名会 parse error（同
	# LevelPlanValidator 的处理）。
	var dot := INTERACTION_DOT_SCRIPT.new() as Node
	dot.name = "InteractionDot3D" if index == 0 else "InteractionDot3D_%d" % (index + 1)
	provider.add_child(dot)
	_dots[key] = dot
	return dot


func _prune_dots(live_keys: Dictionary) -> void:
	var stale: Array = []
	for key in _dots.keys():
		if live_keys.has(key):
			continue
		var dot: Variant = _dots.get(key)
		if dot != null and is_instance_valid(dot):
			(dot as Node).queue_free()
		stale.append(key)
	for key in stale:
		_dots.erase(key)


func _dot_anchor(provider: Node) -> Vector3:
	if provider.has_method("get_interaction_dot_anchor"):
		var raw: Variant = provider.call("get_interaction_dot_anchor")
		if raw is Vector3 and (raw as Vector3).is_finite():
			return raw as Vector3
	if provider is Node3D:
		return (provider as Node3D).global_position + Vector3.UP * DOT_ANCHOR_FALLBACK_HEIGHT_M
	return Vector3.ZERO


func _dot_should_show(provider: Node) -> bool:
	if _dots_suppressed:
		# 全局抑制（主线开场 P1—P5）：椅子那个白点会出现在面罩特写里，
		# 用户要求开场期间全部不要白点，P5 收口再加回来。
		return false
	if provider.has_method("is_interaction_dot_visible"):
		return bool(provider.call("is_interaction_dot_visible"))
	return true


## 全局开关：`true` = 所有 provider 的常驻圆点一律不显示（不影响按 E 交互本身）。
## 唯一调用方是主线开场的 P1 起播 / P5 收口与中止。
func set_dots_suppressed(suppressed: bool) -> void:
	if _dots_suppressed == suppressed:
		return
	_dots_suppressed = suppressed


func are_dots_suppressed() -> bool:
	return _dots_suppressed
