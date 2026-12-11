extends Node
## 剧情导演（autoload）。系统编号 6，契约见 docs/v0.1/08_技术施工_剧情触发.md。
##
## 它做三件事，且只做这三件：
##   1. **判断该不该演** —— 三种触发源（数据驱动的 event / point，代码驱动的 arm() 手动判定）；
##   2. **按时刻喊人干活** —— 时间轴按绝对秒数派发 cue，全部经 NarrativeAdapter3D 转发；
##   3. **收口** —— 声明式占用清单 + 四条时机（duration / flow.end / 被打断 / abort）
##      无条件强制归还。权限给得越大，收口越不能靠作者自觉。
##
## 它**不**实现任何表现（动画归角色系统、特效归 VfxPool、文字归 DialogueUI），
## 也**不**抓任何节点路径（唯一耦合点是适配器）。
##
## 为什么是 autoload：触发脚本要能在任意场景登记，`arm()` 的注册表必须跨场景存活；
## 与 DialogueUI 同为跨场景系统。⛔ 依 AGENTS.md 存档隔离约定，本节点在 _ready 不碰 user://。

signal narrative_started(narrative_id: String)
signal narrative_finished(narrative_id: String, reason: String)

## 位置触发的轮询间隔。见 08 文档 §4.2：不用 Area3D（性能门禁 total 余量仅 11 个节点），
## 改成距离轮询 —— 零新增常驻节点。代价是理论漏触发，由 radius >= 1.0 下限兜住。
const POINT_POLL_INTERVAL := 0.1
## 手动判定（arm 的 check）的轮询间隔。
const MANUAL_CHECK_INTERVAL := 0.2
const MAIN_STORY_BARRIER_TIMEOUT := 60.0

## 归还优先级：数字越小越先归还。输入与相机不还 = 卡死玩家，必须最先行（08 文档 §6.2）。
const RELEASE_PRIORITY := {
	"player.input": 0,
	"camera": 1,
	"player.combat": 2,
	"player.invulnerable": 3,
	"music": 4,
}

var _adapter := NarrativeAdapter3D.new()
var _scripts: Dictionary = {}
var _armed: Dictionary = {}
var _active: Dictionary = {}
var _flags: Dictionary = {}
var _diagnostics: Array[String] = []
var _dispatch_log: Array[String] = []
var _dungeon: Node = null
var _poll_accumulator := 0.0
var _check_accumulator := 0.0
var _paused_dialogue_synced := false
var _waiting_for_flashlight := false
var _space_press_frame := -1
var _dialogue_cue: Dictionary = {}
var _dialogue_carrier: Dictionary = {}
var _advance_target := -1
var _pending_entry: Dictionary = {}
var _play_transition := false
var _finishing := false
var _dispatching := false
var _advancing_dialogue := false
var _play_generation := 0
var _dialogue_waiting := false
var _enemy_combat_held := false


func _ready() -> void:
	# PAUSABLE（Godot 默认）：树一暂停，_process 不再被调用，时间轴自动冻住 ——
	# 不需要额外代码。与 DialogueUI 的 ALWAYS 不同，后者要显式同步（见 _sync_dialogue_pause）。
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_adapter.bind(get_tree())
	get_tree().node_added.connect(_on_node_added)
	DialogueUI.set_advance_input_handler(Callable(self, "_advance_bottom_dialogue"))
	DialogueUI.set_mouse_advance_handlers(Callable(self, "can_advance_mouse_dialogue"), Callable(self, "advance_mouse_dialogue"))
	_arm_catalog_triggers()

	# 复位存档 = 新档：本局内存态（once / 标记）必须归零。BaseManager 是 autoload 且
	# 注册在本节点之前，其 game_save_reset_completed 只在复位**成功**时发（08 文档 §9）。
	# 不接这条线：复位档走 change_scene_to_file，autoload 存活 ⇒ 冷启动开场剧本的
	# fired_count 不随场景重载归零，once=run 会把它永久挡住（2026-09-21 真机实测）。
	# ⛔ 不可用节点路径取 autoload（src/narrative/** 禁路径字面量，唯一耦合点是适配器）：
	#    autoload 全局标识是既有写法（本文件的 DialogueUI 同款）。
	if BaseManager != null and BaseManager.has_signal("game_save_reset_completed"):
		BaseManager.game_save_reset_completed.connect(_on_game_save_reset_completed)
	else:
		_warn("未接上 BaseManager.game_save_reset_completed：复位存档后本局剧情标记不会归零。")


# =========================================================================
# 登记表与触发源
# =========================================================================

## 登记一条触发。触发脚本在 _ready 里调用即可，本身不新增任何节点。
func arm(narrative_id: String, params: Dictionary = {}) -> bool:
	if NarrativeCatalog.is_retired(narrative_id):
		return false
	var script := _script_for(narrative_id)
	if script == null:
		return false
	var declared: Dictionary = script.trigger.duplicate(true)
	for key: String in params:
		declared[key] = params[key]
	declared["narrative_id"] = narrative_id
	declared["fired_count"] = int(_armed.get(narrative_id, {}).get("fired_count", 0))
	declared["last_fired_msec"] = int(_armed.get(narrative_id, {}).get("last_fired_msec", -10_000_000))
	_armed[narrative_id] = declared
	return true


func disarm(narrative_id: String) -> void:
	_armed.erase(narrative_id)


func is_armed(narrative_id: String) -> bool:
	return _armed.has(narrative_id)


## 把目录里所有**数据驱动**（event / point）的剧本登记进来。手动触发的不自动登记。
func _arm_catalog_triggers() -> void:
	for missing in NarrativeCatalog.missing_files():
		_diagnose("剧本文件缺失：%s" % missing)
	for narrative_id: String in NarrativeCatalog.all_ids():
		var script := _script_for(narrative_id)
		if script == null:
			continue
		var kind := str(script.trigger.get("kind", NarrativeScript3D.TRIGGER_KIND_MANUAL))
		if kind == NarrativeScript3D.TRIGGER_KIND_MANUAL:
			continue
		arm(narrative_id)


# =========================================================================
# 解析与缓存
# =========================================================================

func _script_for(narrative_id: String) -> NarrativeScript3D:
	if _scripts.has(narrative_id):
		return _scripts[narrative_id] as NarrativeScript3D
	var script := NarrativeScript3D.load_from_id(narrative_id)
	for error in script.errors:
		_diagnose("剧情『%s』校验失败：%s" % [narrative_id, error])
	if not script.is_valid():
		return null
	_scripts[narrative_id] = script
	return script


func script_of(narrative_id: String) -> NarrativeScript3D:
	return _scripts.get(narrative_id, null) as NarrativeScript3D


func arm_all_from_catalog() -> void:
	_arm_catalog_triggers()


func diagnostics() -> Array[String]:
	return _diagnostics.duplicate()


func dispatch_log() -> Array[String]:
	return _dispatch_log.duplicate()


func _diagnose(message: String) -> void:
	_diagnostics.append(message)
	push_error("[NarrativeDirector] %s" % message)


func _warn(message: String) -> void:
	_diagnostics.append(message)
	push_warning("[NarrativeDirector] %s" % message)


# =========================================================================
# 触发评估
# =========================================================================

func _on_node_added(node: Node) -> void:
	# 场景根进入树 **早于** 它的 _ready（孩子先就位、_ready 后发），
	# 所以这里接得上「新游戏开场」这一发 room_entered —— 那一发就发生在
	# TowerDescent3D._ready 里，等第一帧 _process 就已经错过了。
	#
	# `room_entered` 属于 Dungeon3D，而 `gameplay_started` 属于 TowerDescent3D，
	# 两个信号不一定在同一个节点上。旧逻辑只在绑定地牢节点时接 gameplay_started，
	# 导致真实塔楼里开场页结束后信号无人接收，开场剧情永远不启动且无运行时报错。
	if node.has_signal("room_entered") and node != _dungeon:
		_bind_dungeon(node)
	if node.has_signal("gameplay_started"):
		if not node.gameplay_started.is_connected(_on_dungeon_gameplay_started):
			node.gameplay_started.connect(_on_dungeon_gameplay_started)
	if node.has_signal("expedition_entry_ceremony_scan_ready"):
		if not node.expedition_entry_ceremony_scan_ready.is_connected(_on_expedition_entry_ceremony_scan_ready):
			node.expedition_entry_ceremony_scan_ready.connect(_on_expedition_entry_ceremony_scan_ready)
	if node.has_signal("expedition_entry_ceremony_materialize_ready"):
		if not node.expedition_entry_ceremony_materialize_ready.is_connected(_on_expedition_entry_ceremony_materialize_ready):
			node.expedition_entry_ceremony_materialize_ready.connect(_on_expedition_entry_ceremony_materialize_ready)


func _bind_dungeon(node: Node) -> void:
	if _dungeon != node and is_instance_valid(_dungeon):
		abort("host_rebound")
		for binding in [["room_entered", _on_dungeon_room_entered], ["room_cleared", _on_dungeon_room_cleared], ["run_completed", _on_dungeon_run_completed], ["gameplay_started", _on_dungeon_gameplay_started], ["expedition_entry_ceremony_scan_ready", _on_expedition_entry_ceremony_scan_ready], ["expedition_entry_ceremony_materialize_ready", _on_expedition_entry_ceremony_materialize_ready]]:
			if _dungeon.has_signal(binding[0]) and _dungeon.is_connected(binding[0], binding[1]):
				_dungeon.disconnect(binding[0], binding[1])
	_dungeon = node
	var exiting := Callable(self, "_on_host_exiting").bind(node)
	if not node.tree_exiting.is_connected(exiting):
		node.tree_exiting.connect(exiting, CONNECT_ONE_SHOT)
	# 同步给适配器：它按这份绑定解析房间与正门。适配器自己猜 `current_scene` 在
	# 验收环境（场景手动 add_child 进 root）会拿到 null ⇒ 所有 scene.* 指令静默降级。
	_adapter.bind_dungeon(node)
	if not node.room_entered.is_connected(_on_dungeon_room_entered):
		node.room_entered.connect(_on_dungeon_room_entered)
	if node.has_signal("room_cleared") and not node.room_cleared.is_connected(_on_dungeon_room_cleared):
		node.room_cleared.connect(_on_dungeon_room_cleared)
	if node.has_signal("run_completed") and not node.run_completed.is_connected(_on_dungeon_run_completed):
		node.run_completed.connect(_on_dungeon_run_completed)
	if node.has_signal("gameplay_started") and not node.gameplay_started.is_connected(_on_dungeon_gameplay_started):
		node.gameplay_started.connect(_on_dungeon_gameplay_started)
	if node.has_signal("expedition_entry_ceremony_scan_ready") and not node.expedition_entry_ceremony_scan_ready.is_connected(_on_expedition_entry_ceremony_scan_ready):
		node.expedition_entry_ceremony_scan_ready.connect(_on_expedition_entry_ceremony_scan_ready)
	if node.has_signal("expedition_entry_ceremony_materialize_ready") and not node.expedition_entry_ceremony_materialize_ready.is_connected(_on_expedition_entry_ceremony_materialize_ready):
		node.expedition_entry_ceremony_materialize_ready.connect(_on_expedition_entry_ceremony_materialize_ready)


func _on_host_exiting(host: Node) -> void:
	if host != _dungeon:
		return
	abort("host_unloaded")
	_adapter.bind_dungeon(null)
	_dungeon = null


func _exit_tree() -> void:
	abort("director_unloaded")


func _on_dungeon_room_entered(room: Variant) -> void:
	var room_id := str((room as Object).get("room_id")) if room is Object else ""
	_evaluate_event("room_entered", room_id)


func _on_dungeon_room_cleared(room: Variant) -> void:
	var room_id := str((room as Object).get("room_id")) if room is Object else ""
	_evaluate_event("room_cleared", room_id)


func _on_dungeon_run_completed(success: bool, _summary: Dictionary) -> void:
	# 终止路径必须在剧情演到一半时切场景之前先把现场还回去（08 文档 §8.8）。
	abort("run_completed:%s" % ("success" if success else "failure"))


## 玩法正式开始（开场页动画播完 / 没有开场页时 = 本帧末）。
## 开场类剧情必须挂这一发，不能挂 room_entered —— room_entered 在场景 `_ready` 里就发了，
## 那一刻开场页还在接管相机与输入，剧情会在菜单背后空跑、并与开场页互相顶：
## 相机被钉在近景、输入锁被开场页还原、玩家的鼠标还能把剧本摆好的朝向顶掉。
func _on_dungeon_gameplay_started(room_id: String) -> void:
	_evaluate_event("gameplay_started", room_id)


func _on_expedition_entry_ceremony_scan_ready(room_id: String) -> void:
	_evaluate_event("expedition_entry_ceremony_scan_ready", room_id)
	if not _pending_entry.is_empty():
		_cancel_pending_entry()


func _on_expedition_entry_ceremony_materialize_ready(room_id: String) -> void:
	_evaluate_event("expedition_entry_ceremony_materialize_ready", room_id)
	if not _pending_entry.is_empty():
		_cancel_pending_entry()


func _evaluate_event(event_name: String, room_id: String) -> void:
	for narrative_id: String in _armed.keys():
		var entry: Dictionary = _armed[narrative_id]
		if str(entry.get("kind", "")) != NarrativeScript3D.TRIGGER_KIND_EVENT:
			continue
		if str(entry.get("on", "")) != event_name:
			continue
		var filter: Dictionary = entry.get("filter", {})
		var wanted_room := str(filter.get("room_id", ""))
		if not wanted_room.is_empty() and wanted_room != room_id:
			continue
		_try_fire(narrative_id, entry, {"event": event_name, "room_id": room_id})


## 位置触发的原点。`point` 直接给世界坐标；`point_room` 用「房间节点原点 + point_offset」。
## **惰性解析**：房间是运行时生成的，`arm()` 那一刻它还不存在 —— 解出后缓存进登记表。
## 解不出（房间还没建/房间 id 写错）就返回 null，本轮跳过，不误触发。
func _resolve_point_origin(entry: Dictionary) -> Variant:
	if entry.has("point_anchor"):
		return _adapter.scene_anchor(str(entry["point_anchor"]))
	if entry.has("point"):
		return entry.get("point")
	var room_id := str(entry.get("point_room", ""))
	if room_id.is_empty():
		return null
	var cached: Variant = entry.get("point_resolved", null)
	if cached is Vector3:
		return cached
	var room := _adapter.room_node(room_id)
	if room == null:
		return null
	var offset: Vector3 = entry.get("point_offset", Vector3.ZERO)
	# 走**房间局部系**（to_global）而不是直接加世界位移：房间若带旋转，
	# 作者写的「往房间 x 方向 14m」应当跟着房间转。
	var resolved := room.to_global(offset)
	entry["point_resolved"] = resolved
	return resolved


func _evaluate_point() -> void:
	var player := _adapter.player_node()
	if player == null:
		return
	var position := player.global_position
	for narrative_id: String in _armed.keys():
		var entry: Dictionary = _armed[narrative_id]
		if str(entry.get("kind", "")) != NarrativeScript3D.TRIGGER_KIND_POINT:
			continue
		var origin_value: Variant = _resolve_point_origin(entry)
		if not (origin_value is Vector3):
			continue
		var origin := origin_value as Vector3
		var tolerance := float(entry.get("height_tolerance", NarrativeScript3D.DEFAULT_HEIGHT_TOLERANCE_M))
		# 圆形或矩形平面足迹与同一条垂直带组合，不能在同轴的另一层误触发。
		var offset := position - origin
		if absf(offset.y) > tolerance:
			continue
		var planar := Vector2(offset.x, offset.z).length()
		if entry.has("point_size_xz"):
			var size: Variant = entry["point_size_xz"]
			if not (size is Vector2):
				continue
			# 房间相对声明随房间朝向；具名点锚的矩形沿世界 XZ 轴。
			var room_id := str(entry.get("point_room", ""))
			if not room_id.is_empty():
				var room := _adapter.room_node(room_id)
				if room == null:
					continue
				offset = room.global_basis.orthonormalized().inverse() * offset
			var half := (size as Vector2) * 0.5
			if absf(offset.x) > half.x or absf(offset.z) > half.y:
				continue
		elif planar > float(entry.get("radius", NarrativeScript3D.MIN_POINT_RADIUS_M)):
			continue
		_try_fire(narrative_id, entry, {"event": "point", "distance": planar})


func _evaluate_manual() -> void:
	for narrative_id: String in _armed.keys():
		var entry: Dictionary = _armed[narrative_id]
		if str(entry.get("kind", "")) != NarrativeScript3D.TRIGGER_KIND_MANUAL:
			continue
		var check: Variant = entry.get("check", null)
		if not (check is Callable) or not (check as Callable).is_valid():
			continue
		if bool((check as Callable).call()):
			_try_fire(narrative_id, entry, {"event": "manual"})


## `once` 与 `cooldown` 的裁决点。判定为真 ≠ 一定播 —— 这里才是"该不该真播"。
func _try_fire(narrative_id: String, entry: Dictionary, context: Dictionary) -> void:
	var once := str(entry.get("once", NarrativeScript3D.ONCE_RUN))
	var fired_count := int(entry.get("fired_count", 0))
	# `run` 档的裁决 = **本局内存态 ∪ 跨局档案**（2026-09-23）：
	#   内存 `fired_count` 管「这一局演过没」（防同局内重复）；
	#   档案 `narrative_history` 管「跨局演过没」（防下线重开又把开场演一遍）。
	# 只查内存 = 业主报的"下线再上线剧情重播"；只查档案 = 同局内 quit 时机不同结果不一致。
	if once == NarrativeScript3D.ONCE_RUN:
		if fired_count > 0 or _history_has(narrative_id):
			return
	if once == NarrativeScript3D.ONCE_DEPARTURE:
		if str(_pending_entry.get("id", "")) != narrative_id:
			return
		var departure_id := _expedition_departure_id()
		if departure_id.is_empty() or str(entry.get("last_departure_id", "")) == departure_id:
			return
		if not _is_new_expedition_departure():
			return
	if once == NarrativeScript3D.ONCE_NEVER:
		return
	var cooldown := float(entry.get("cooldown", 0.0))
	var now_msec := Time.get_ticks_msec()
	var last_msec := int(entry.get("last_fired_msec", -10_000_000))
	if cooldown > 0.0 and now_msec - last_msec < int(cooldown * 1000.0):
		return
	if not play(narrative_id, context):
		return
	entry["fired_count"] = fired_count + 1
	entry["last_fired_msec"] = now_msec
	if once == NarrativeScript3D.ONCE_DEPARTURE:
		entry["last_departure_id"] = _expedition_departure_id()
	_armed[narrative_id] = entry


# =========================================================================
# 播放
# =========================================================================

## 请求播放。返回 false = 没播（校验不过 / 被互斥裁决丢弃 / 被更高优先级抢占后仍失败）。
func play(narrative_id: String, context: Dictionary = {}) -> bool:
	# 同步回执中的重入直接拒绝，不排队；调用方可在后续帧重试。
	if _play_transition or _finishing or _dispatching or _advancing_dialogue:
		return false
	_play_transition = true
	var accepted := _play_internal(narrative_id, context)
	_play_transition = false
	return accepted


func _play_internal(narrative_id: String, context: Dictionary) -> bool:
	if NarrativeCatalog.is_retired(narrative_id) or not _adapter.can_start_narrative(narrative_id):
		return false
	var entry_ceremony := narrative_id.begins_with("nar_expedition_entry_hologram_")
	if entry_ceremony and (str(_pending_entry.get("id", "")) != narrative_id or str(_pending_entry.get("departure", "")) != _expedition_departure_id()):
		_cancel_pending_entry()
		return false
	if not entry_ceremony:
		_cancel_pending_entry()
	var script := _script_for(narrative_id)
	if script == null:
		_warn("请求播放『%s』但剧本校验不过，已丢弃。" % narrative_id)
		return false
	if not _active.is_empty():
		var current_id := str(_active.get("id", ""))
		if current_id == narrative_id:
			return false
		var current_priority := int(_active.get("priority", 0))
		var incoming := int(context.get("priority", script.priority))
		if incoming <= current_priority:
			# 不排队（08 文档 §3.4）：排队的剧情会在玩家走远后才播，比不播更糟。
			_warn(
				"剧情『%s』(priority=%d) 被正在播放的『%s』(priority=%d) 丢弃。"
				% [narrative_id, incoming, current_id, current_priority]
			)
			return false
		_finish("interrupted")
	# 单一会话可带一条互斥演出轨；对白快进和时间轴读同一份过滤后的 cue。
	var cues: Array[Dictionary] = []
	var branch := str(context.get("branch", ""))
	for cue: Dictionary in script.cues:
		if not cue.has("branch") or str(cue["branch"]) == branch:
			cues.append(cue)
	var has_dialogue := false
	var dialogue_config: Dictionary = {}
	for cue: Dictionary in cues:
		if _is_dialogue_cue(cue):
			has_dialogue = true
		if str(cue.get("do", "")) == "ui.dialogue" and dialogue_config.is_empty():
			dialogue_config = {"presentation_id": cue.get("presentation_id", ""), "participants": cue.get("participants", []), "options": cue.get("presentation_options", cue.get("options", {}))}
	dialogue_config.merge(script.presentation.get("dialogue", {}), true)
	dialogue_config["require_completed_dialogue"] = bool(script.presentation.get("require_completed_dialogue", dialogue_config.get("require_completed_dialogue", false)))
	dialogue_config["guidance_highlight"] = bool(script.presentation.get("guidance_highlight", false))
	if not dialogue_config.is_empty() and not dialogue_config.has("mode"):
		dialogue_config["mode"] = "A"
	if has_dialogue and not _adapter.begin_dialogue_presentation(narrative_id, dialogue_config):
		_warn("剧情『%s』对白会话被拒绝。" % narrative_id)
		return false
	_play_generation += 1
	_dialogue_waiting = false
	_active = {
		"id": narrative_id,
		"script": script,
		"cues": cues,
		"priority": int(context.get("priority", script.priority)),
		"t": 0.0,
		"index": 0,
		"occupancy": [],
		"auto_invulnerable": not _script_declares_invulnerable(script),
	}
	_enemy_combat_held = true
	_occupy("scene.enemy_combat", _release_enemy_combat)
	for enemy in get_tree().get_nodes_in_group("enemy_3d"):
		if enemy.has_method("interrupt_for_narrative"):
			enemy.call("interrupt_for_narrative")
	get_tree().call_group("hostile_projectile_3d", "cancel")
	get_tree().call_group("enemy_death_blast_zone_3d", "finish")
	if entry_ceremony:
		_pending_entry.clear()
		_occupy("presentation.entry", Callable(_adapter, "restore_expedition_entry"))
	_dispatch_log.clear()
	_dispatch_log.append("start:%s" % narrative_id)
	var generation := _play_generation
	narrative_started.emit(narrative_id)
	return not _active.is_empty() and generation == _play_generation


func _expedition_departure_id() -> String:
	var dungeon := _adapter.dungeon_node()
	if dungeon == null:
		return ""
	var context: Dictionary = dungeon.call("get_entry_context_snapshot") as Dictionary if dungeon.has_method("get_entry_context_snapshot") else {}
	var run_id := str(dungeon.call("get_expedition_run_id")) if dungeon.has_method("get_expedition_run_id") else ""
	return "%s:%s:%s" % [str(context.get("request_id", "")), run_id, str(context.get("reason", ""))]


func _is_new_expedition_departure() -> bool:
	var dungeon := _adapter.dungeon_node()
	if dungeon == null or not dungeon.has_method("get_entry_context_snapshot"):
		return false
	var context := dungeon.call("get_entry_context_snapshot") as Dictionary
	return (
		dungeon.has_method("is_expedition")
		and bool(dungeon.call("is_expedition"))
		and str(context.get("reason", "")) == GameEntryFlow.REASON_MISSION_OPERATIONS_TELEPORT
		and dungeon.has_method("get_expedition_entry_source")
		and str(dungeon.call("get_expedition_entry_source")) == ExpeditionEntryContext.BASE
	)


func _script_declares_invulnerable(script: NarrativeScript3D) -> bool:
	for cue in script.cues:
		if str(cue.get("do", "")) == "player.invulnerable":
			return true
	return false


func is_playing() -> bool:
	return not _active.is_empty()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or (key.keycode != KEY_SPACE and key.physical_keycode != KEY_SPACE):
		return
	if get_tree().paused:
		return
	if _active.is_empty():
		# 基地救援演出（死亡归航）不走时间轴，但空格要能推进它 ——
		# 语义与剧情对白完全一致：先全显，已全显才收起这句去说下一句。
		var rescue := _rescue_cutscene()
		if rescue == null or not bool(rescue.call("can_advance_rescue_line")):
			return
		get_viewport().set_input_as_handled()
		if key.pressed and not key.echo:
			_advance_rescue_dialogue()
		return
	# 主线/对白优先于场景交互；等待实体期间也消费，但绝不缓存下一次推进。
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo:
		advance_dialogue()


## 按组发现基地救援演出节点。没有在演时返回 null。
##
## 为什么导演要管它：那两句台词由 `Base99Rescue3D` 的协程铺开，不是时间轴 cue，
## 所以导演手里没有载体；这里只借它的公开推进接口，不碰阶段、指针与落盘。
func _rescue_cutscene() -> Node:
	if not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group("rescue_cutscene_3d"):
		if node.has_method("can_advance_rescue_line") and node.has_method("advance_rescue_line"):
			return node
	return null


## 推进救援台词。同一帧只认一次（空格与左键同帧按下不该直接跳过一整句）。
func _advance_rescue_dialogue() -> bool:
	var rescue := _rescue_cutscene()
	if rescue == null or not bool(rescue.call("can_advance_rescue_line")):
		return false
	var frame := Engine.get_process_frames()
	if frame == _space_press_frame:
		return true
	_space_press_frame = frame
	return bool(rescue.call("advance_rescue_line"))


func _advance_bottom_dialogue() -> bool:
	# 底栏现在也是**对话**的文字载体（2026-11-10），所以没有时间轴时
	# 先看救援演出与自由交谈：那两条的“下一句”指针不在底栏手里。
	if _active.is_empty():
		if _advance_rescue_dialogue():
			return true
		if _adapter.free_dialogue_actor() != null:
			return _adapter.advance_free_dialogue()
	return advance_dialogue()


func can_advance_mouse_dialogue() -> bool:
	if not _active.is_empty():
		return _advance_target >= 0 or _adapter.is_dialogue_carrier_current(_dialogue_carrier)
	# 救援演出与自由交谈都靠底栏显示文字（2026-11-10），必须在
	# “底栏只是系统字幕”之前判，否则左键会被漏给开火。
	var rescue := _rescue_cutscene()
	if rescue != null and bool(rescue.call("can_advance_rescue_line")):
		return true
	return _adapter.free_dialogue_actor() != null


func advance_mouse_dialogue() -> bool:
	if not _active.is_empty():
		if _advance_target < 0 and not _adapter.is_dialogue_carrier_current(_dialogue_carrier):
			return false
		return advance_dialogue()
	if _advance_rescue_dialogue():
		return true
	return _adapter.advance_free_dialogue()


func advance_dialogue() -> bool:
	if _advancing_dialogue:
		return true
	_advancing_dialogue = true
	var consumed := _advance_dialogue_internal()
	_advancing_dialogue = false
	return consumed


func _advance_dialogue_internal() -> bool:
	if _active.is_empty() or get_tree().paused:
		return false
	_sync_dialogue_pause(false)
	if _advance_target >= 0:
		return true
	if _dialogue_cue.is_empty() or not _adapter.is_dialogue_carrier_current(_dialogue_carrier):
		return true
	var frame := Engine.get_process_frames()
	if frame == _space_press_frame:
		return true
	_space_press_frame = frame
	if _adapter.dialogue_is_typing():
		_adapter.reveal_current_dialogue()
		return true
	if _adapter.advance_carrier_line():
		return true
	_adapter.finish_dialogue_hold()
	var cues: Array[Dictionary] = _active["cues"]
	if not bool(_dialogue_cue.get("wait", false)):
		for index in range(int(_active.get("index", 0)), cues.size()):
			if _is_dialogue_cue(cues[index]):
				_advance_target = index
				break
	_dialogue_cue = {}
	return true


func _is_dialogue_cue(cue: Dictionary) -> bool:
	return str(cue.get("do", "")) in ["actor.say", "ui.subtitle", "ui.hint", "ui.dialogue"]


## 当前演出已推进的游戏秒数（没有演出时为 0）。用于验收与运行时调试面板。
func active_time() -> float:
	return float(_active.get("t", 0.0))


func prepare_expedition_entry(narrative_id: String) -> bool:
	if not _active.is_empty():
		return false
	_cancel_pending_entry()
	if not narrative_id.begins_with("nar_expedition_entry_hologram_") or not _is_new_expedition_departure():
		return false
	var host := _adapter.dungeon_node()
	if host.has_method("_is_valid_expedition_entry_ceremony") and not bool(host.call("_is_valid_expedition_entry_ceremony")):
		return false
	var entry: Dictionary = _armed.get(narrative_id, {})
	if str(entry.get("last_departure_id", "")) == _expedition_departure_id():
		return false
	var script := _script_for(narrative_id)
	if script == null or script.presentation.is_empty() or not _adapter.prepare_expedition_entry(script.presentation):
		_adapter.restore_expedition_entry()
		return false
	_pending_entry = {"id": narrative_id, "departure": _expedition_departure_id()}
	return true


func _cancel_pending_entry() -> void:
	if _pending_entry.is_empty():
		return
	_adapter.restore_expedition_entry()
	_pending_entry.clear()


## 仅供验收：把一段内存剧本塞进缓存（不落文件、不进目录、不进存档）。
## 与 reset_for_test() 同属测试面，运行时无人调用。
func register_script_for_test(narrative_id: String, script: NarrativeScript3D) -> void:
	if narrative_id.is_empty() or script == null:
		return
	_scripts[narrative_id] = script


## 仅供验收：返回当前绑定的"地牢"（场景根）。用于验证 _on_node_added 的自动绑定链
## 没断 —— 它断了只会表现为"剧情不触发"，运行时没有任何报错，所以必须能断言。
func bound_dungeon_for_test() -> Node:
	return _dungeon


## 仅供验收：以「事件名 + 房间 id」走一遍真实的事件评估（等价于 Dungeon3D 的
## room_entered 信号路径），绕开信号接线本身，单独验证裁决逻辑。
func evaluate_event_for_test(event_name: String, room_id: String) -> void:
	_evaluate_event(event_name, room_id)


## 仅供验收：走一遍真实的位置评估（等价于 _process 里 0.1s 轮询的那一发）。
func evaluate_point_for_test() -> void:
	_evaluate_point()


## 仅供验收：把某条剧本的「位置触发原点」解析出来。房间相对写法必须靠它做真机几何校验
## （假世界里的算术对了，不代表真实楼层上的房间位置/朝向也对）。
func point_origin_for_test(narrative_id: String) -> Variant:
	if not _armed.has(narrative_id):
		return null
	return _resolve_point_origin(_armed[narrative_id])


func active_id() -> String:
	return str(_active.get("id", ""))


## Skip only P1's footage, not its normal wake-up, stand-up, or completion cues.
func skip_opening_movie() -> bool:
	if active_id() != "nar_main_000_mask_wake" or _dispatching or _finishing:
		return false
	var cues: Array[Dictionary] = _active["cues"]
	for index in range(int(_active.get("index", 0)), cues.size()):
		var cue := cues[index]
		var verb := str(cue.get("do", ""))
		if verb == "story.prologue.mask_reveal":
			# Use the authored close-up at its final framing, without the skipped film tail.
			var at := float(cue["at"])
			var next := index
			var cursor := int(_active["index"])
			while next > cursor and is_equal_approx(float(cues[next - 1]["at"]), at):
				next -= 1
			if cues[next].get("do") != "story.prologue.screen_dim":
				return false
			# Dispatch this same-time camera cue under the cover, then resume at the movie-off cue.
			for shot_index in range(next, index):
				if cues[shot_index].get("do") == "camera.shot":
					var shot := cues[shot_index].duplicate(true)
					shot["duration"] = 0.0
					_dispatch_cue(shot)
			continue
		if verb == "story.prologue.mask_movie" and not bool(cue.get("on", true)):
			_active["index"] = index
			_active["t"] = float(cue["at"])
			return true
	return false


func is_camera_override_active() -> bool:
	return _adapter.is_camera_override_active()


func restore_main_story_camera(seconds: float) -> void:
	_adapter.call_instruction("camera.restore", {"duration": seconds})


func release_main_story_control() -> void:
	_adapter.release_main_story_control()
	_release_enemy_combat()


## A story encounter can begin moving while the director still owns player input.
func resume_enemy_combat(narrative_id: String) -> bool:
	if active_id() != narrative_id or narrative_id.is_empty():
		return false
	_release_enemy_combat()
	return true


func holds_enemy_combat() -> bool:
	return _enemy_combat_held


func _release_enemy_combat() -> void:
	_enemy_combat_held = false


## 演出是否正在独占玩家输入。Dungeon3D 每帧的 _sync_player_input_lock() 必须问这里，
## 否则演出的"停住"会被逐帧顶掉（运行时零报错，只表现为角色照常能动）。
func is_player_input_locked() -> bool:
	return _adapter.is_player_input_locked()


## 叙事是否正在接管演员朝向（actor.face 生效期间）。Player3D 的鼠标瞄准必须问这里让位，
## 否则玩家一晃鼠标就把剧本摆好的"左右张望"顶掉（运行时零报错，只表现为中间错乱）。
func is_actor_facing_overridden() -> bool:
	return _adapter.is_actor_facing_overridden()


## 第二段开场专用等待：玩家按 F 真实打开手电后才允许剧情收口。
func is_waiting_for_flashlight() -> bool:
	return _waiting_for_flashlight and not _active.is_empty()


func complete_flashlight_wait() -> void:
	if not is_waiting_for_flashlight():
		return
	_waiting_for_flashlight = false
	_dispatch_log.append("flashlight.enabled")
	_dispatch_log.append("flow.end")
	_finish("flow.end")


# =========================================================================
# 时间轴
# =========================================================================

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if not _pending_entry.is_empty() or active_id().begins_with("nar_expedition_entry_hologram_"):
		var host := _adapter.dungeon_node()
		var player := _adapter.player_node()
		var camera := player.get("camera") as Camera3D if is_instance_valid(player) else null
		if not is_instance_valid(host) or not is_instance_valid(player) or not is_instance_valid(camera) or not camera.is_inside_tree():
			abort("entry_target_invalid")
			return
		if not _pending_entry.is_empty() and (str(_pending_entry.get("departure", "")) != _expedition_departure_id() or not _is_new_expedition_departure()):
			abort("entry_context_changed")
			return
	if _active.is_empty():
		_tick_triggers(delta)
		return
	_adapter.tick(delta)
	if _active.is_empty() or _dialogue_barrier_blocks() or _main_story_barrier_blocks(delta):
		return
	var script := _active.get("script") as NarrativeScript3D
	if script == null:
		_finish("aborted")
		return
	if _waiting_for_flashlight:
		return
	_active["t"] = float(_active.get("t", 0.0)) + delta
	var now := float(_active["t"])
	var index := int(_active.get("index", 0))
	var cues: Array[Dictionary] = _active["cues"]
	if _advance_target >= index and _advance_target < cues.size():
		now = maxf(now, float(cues[_advance_target]["at"]))
	# 同一 at 的多条 cue 在**同一帧内连续执行**（不跨帧），与 08 文档 §3.3 一致。
	while index < cues.size() and float(cues[index]["at"]) <= now + 0.0001:
		var cue := cues[index]
		index += 1
		var generation := _play_generation
		_dispatching = true
		var finished_early := _dispatch_cue(cue)
		_dispatching = false
		# 同步回执可能中止当前段，绝不向新段或空字典写回旧游标。
		if _active.is_empty() or generation != _play_generation:
			return
		_active["index"] = index
		if _advance_target >= 0:
			_active["t"] = float(cue["at"])
		if finished_early:
			_finish("flow.end")
			return
		var target_reached := _advance_target >= 0 and index > _advance_target
		if target_reached:
			_advance_target = -1
		if _dialogue_barrier_blocks() or _main_story_barrier_blocks(0.0):
			if not _active.is_empty():
				_active["t"] = float(cue["at"])
			return
		if target_reached or (_advance_target >= 0 and _waiting_for_flashlight):
			return
	_active["index"] = index
	if now >= script.duration:
		if _adapter.should_end_narrative(script.narrative_id):
			_finish("duration")
		else:
			_diagnose("剧情『%s』关键业务条件未完成，已中止而非写入历史。" % script.narrative_id)
			_finish("abort:main_story_contract")


## 仅新 wait=true cue 冻结时间游标；打字和阅读进度仍只归 DialogueUI。
func _dialogue_barrier_blocks() -> bool:
	if not _dialogue_waiting:
		return false
	match _adapter.dialogue_wait_state():
		"playing":
			return true
		"completed":
			_dialogue_waiting = false
			return false
	abort("dialogue_incomplete")
	return true


func _main_story_barrier_blocks(delta: float) -> bool:
	if not active_id().begins_with("nar_main_"):
		return false
	var can_advance := _adapter.should_advance_narrative()
	if _active.is_empty():
		return true
	if can_advance:
		_active["blocked_seconds"] = 0.0
		return false
	var blocked := float(_active.get("blocked_seconds", 0.0)) + delta
	_active["blocked_seconds"] = blocked
	if blocked >= MAIN_STORY_BARRIER_TIMEOUT:
		_diagnose("剧情『%s』实体屏障等待超过60秒，已中止。" % active_id())
		abort("main_story_barrier_timeout")
	return true


func _tick_triggers(delta: float) -> void:
	_adapter.tick(delta)
	_poll_accumulator += delta
	if _poll_accumulator >= POINT_POLL_INTERVAL:
		_poll_accumulator = fmod(_poll_accumulator, POINT_POLL_INTERVAL)
		_evaluate_point()
	_check_accumulator += delta
	if _check_accumulator >= MANUAL_CHECK_INTERVAL:
		_check_accumulator = fmod(_check_accumulator, MANUAL_CHECK_INTERVAL)
		_evaluate_manual()


## 派发一条 cue。返回 true = 该条要求提前收场（flow.end）。
func _dispatch_cue(cue: Dictionary) -> bool:
	var verb := str(cue.get("do", ""))
	var params := cue.duplicate(true)
	params.erase("at")
	params.erase("do")
	if verb == "flow.end":
		if not _adapter.should_end_narrative(str(_active.get("id", ""))):
			_diagnose("剧情『%s』关键业务条件未完成，已中止而非写入历史。" % str(_active.get("id", "")))
			_finish("abort:main_story_contract")
			return true
		_dispatch_log.append("%.2f flow.end" % float(cue.get("at", 0.0)))
		return true
	if verb == "flow.mark":
		_flags[str(params.get("key", ""))] = true
		_dispatch_log.append("%.2f flow.mark:%s" % [float(cue.get("at", 0.0)), str(params.get("key", ""))])
		return false
	if verb == "flow.wait_for_flashlight":
		_waiting_for_flashlight = true
		_dispatch_log.append("%.2f flow.wait_for_flashlight" % float(cue.get("at", 0.0)))
		return false
	if verb == "grant.flag":
		_flags[str(params.get("key", ""))] = params.get("value", true)
		_dispatch_log.append("%.2f grant.flag:%s" % [float(cue.get("at", 0.0)), str(params.get("key", ""))])
		return false

	var result := _adapter.call_instruction(verb, params)
	if _active.is_empty():
		# 请求期间同步 abort，尚未来得及登记的对白也要归还。
		if _is_dialogue_cue(cue):
			_adapter._restore_dialogue()
		return true
	if bool(result.get("ok", false)):
		if verb in ["ui.dialogue", "actor.say"] and bool(params.get("wait", false)):
			_dialogue_waiting = true
		if _is_dialogue_cue(cue):
			_dialogue_cue = cue.duplicate(true)
			_dialogue_carrier = _adapter.current_dialogue_carrier()
			_space_press_frame = Engine.get_process_frames()
		_dispatch_log.append("%.2f %s" % [float(cue.get("at", 0.0)), verb])
		var restore: Variant = result.get("restore", null)
		if restore is Callable and (restore as Callable).is_valid():
			_occupy(_occupancy_label(verb), restore as Callable)
		if verb == "player.lock_input" and bool(params.get("locked", true)):
			_apply_auto_invulnerability()
		return false
	if verb in ["ui.dialogue", "actor.say"] and bool(params.get("wait", false)):
		_warn("等待型对白拒收：%s" % str(result.get("reason", "")))
		_finish("abort:dialogue_rejected")
		return true
	if verb == "presentation.start":
		_finish("abort:presentation_failed")
		return true
	if verb.begins_with("story."):
		_diagnose("关键cue『%s』执行失败（degraded=%s）：%s" % [verb, str(result.get("degraded", false)), str(result.get("reason", ""))])
		_finish("abort:story_cue_failed")
		return true
	if bool(result.get("degraded", false)):
		# 非业务表现指令允许降级跳过，关键story指令已在上方中止。
		_warn("cue『%s』降级跳过：%s" % [verb, str(result.get("reason", ""))])
	else:
		_diagnose("cue『%s』执行失败：%s" % [verb, str(result.get("reason", ""))])
	return false


func _occupancy_label(verb: String) -> String:
	match verb:
		"player.lock_input":
			return "player.input"
		"player.combat":
			return "player.combat"
		"player.invulnerable":
			return "player.invulnerable"
		"fx.music", "fx.music_push":
			return "music"
	if verb == "camera.shake":
		return "camera.shake"
	if verb.begins_with("camera."):
		return "camera"
	if verb.begins_with("actor.face"):
		return "actor.facing"
	if verb.begins_with("actor.pose"):
		return "actor.pose"
	return verb


## 声明式占用：同一标签只登记第一次，因此「还原的是接管前的原始值」天然成立。
func _occupy(label: String, restore: Callable) -> void:
	var occupancy: Array = _active.get("occupancy", [])
	for entry: Dictionary in occupancy:
		if str(entry.get("label", "")) == label:
			return
	occupancy.append({"label": label, "restore": restore})
	_active["occupancy"] = occupancy


## §5.5：演出期间玩家被锁输入 = 站着挨打，默认挂受击免疫（作者不用写）。
## 剧本若**显式**写了 player.invulnerable，以显式值为准，本默认不介入。
func _apply_auto_invulnerability() -> void:
	if not bool(_active.get("auto_invulnerable", false)):
		return
	_dispatch_log.append("auto player.invulnerable:true")
	var result := _adapter.call_instruction("player.invulnerable", {"who": "player", "enabled": true})
	var restore: Variant = result.get("restore", null)
	if restore is Callable and (restore as Callable).is_valid():
		_occupy("player.invulnerable", restore as Callable)


# =========================================================================
# 收口：四条时机，同一个归还入口
# =========================================================================

## 正常 / flow.end / 被打断 / abort 全部走这里 —— 一个都不能漏（08 文档 §6.1）。
func _finish(reason: String) -> void:
	if _finishing:
		return
	if _active.is_empty():
		_cancel_pending_entry()
		return
	_finishing = true
	_play_generation += 1
	_dialogue_waiting = false
	# 清掉导演的显式冻结；树仍暂停时 UI 自己继续遵守树暂停。
	if _paused_dialogue_synced:
		DialogueUI.set_paused(false)
	_paused_dialogue_synced = false
	_waiting_for_flashlight = false
	_dialogue_cue = {}
	_dialogue_carrier = {}
	_advance_target = -1
	_adapter.clear_dialogue_carrier()
	var narrative_id := str(_active.get("id", ""))
	# 先落历史再归还：拿到 id 最保险的时机，且写盘失败也不影响归还路径。
	_commit_history_if_completed(narrative_id, reason)
	if narrative_id.begins_with("nar_expedition_entry_hologram_") and reason not in COMPLETABLE_RESULTS and _armed.has(narrative_id):
		var retry_entry: Dictionary = _armed[narrative_id]
		retry_entry.erase("last_departure_id")
		_armed[narrative_id] = retry_entry
	var finished_script := _active.get("script") as NarrativeScript3D
	var requires_read := finished_script != null and bool(finished_script.presentation.get("require_completed_dialogue", (finished_script.presentation.get("dialogue", {}) as Dictionary).get("require_completed_dialogue", false)))
	if (narrative_id.begins_with("nar_main_") or NarrativeAdapter3D.is_fate_tutorial(narrative_id) or requires_read) and not _history_has(narrative_id):
		var entry: Dictionary = _armed.get(narrative_id, {})
		entry["fired_count"] = 0
		entry["last_fired_msec"] = -10_000_000
		if _armed.has(narrative_id):
			_armed[narrative_id] = entry
	_release_all(reason)
	_adapter.end_dialogue_presentation(reason not in ["duration", "flow.end"])
	_active = {}
	_dispatch_log.append("finish:%s" % reason)
	# 完成事件延后到旧调用栈退出，避免推进/抢占调用栈误写新会话。
	_finishing = false
	_emit_narrative_finished.call_deferred(narrative_id, reason)


func _emit_narrative_finished(narrative_id: String, reason: String) -> void:
	narrative_finished.emit(narrative_id, reason)


## 「完整收口」的三个结果值，与 `BaseManager.COMPLETABLE_NARRATIVE_RESULTS` 同口径。
## ⚠️ 刻意在本文件再写一份字面量，**不跨模块读 autoload 的常量**：实测通过 autoload 单例
## 访问常量会让本节点在编译期整体失效（症状是剧情全部不起播、且只有一行 Parse Error）。
## 两侧一致性由验收断言盯着（`verify_narrative_timeline` 的跨局历史段）。
const COMPLETABLE_RESULTS: Array[String] = ["duration", "flow.end", "skip"]


## 跨局历史的**唯一写入点**（本局内存态由 `_armed.fired_count` 自己管）。
## 只有「完整收口」才写：`duration` / `flow.end` / `skip`；被抢占（`interrupted`）与
## `abort:<reason>`（死亡·撤离·场景卸载·解析失败）**不写** —— 这正是"未达成条件的桥段
## 下次仍会触发"的实现点。只对 `run` 档写：`forever` 不消耗，写它只是白增 IO。
func _commit_history_if_completed(narrative_id: String, reason: String) -> void:
	if narrative_id.is_empty() or BaseManager == null:
		return
	if not _adapter.can_commit_narrative(narrative_id, reason):
		_warn("剧情『%s』关键业务条件未完成，拒绝写入历史。" % narrative_id)
		return
	var entry: Dictionary = _armed.get(narrative_id, {}) as Dictionary
	if str(entry.get("once", NarrativeScript3D.ONCE_RUN)) != NarrativeScript3D.ONCE_RUN:
		return
	if reason not in COMPLETABLE_RESULTS:
		return
	if bool(BaseManager.commit_narrative_completion(narrative_id, reason)):
		return
	# 写盘失败：内存态仍然记着（本局不会重播），但下次上线可能再播一次 —— 必须留痕。
	_warn("剧情『%s』的收口历史写盘失败，下次上线可能重播一次。" % narrative_id)


## 跨局历史查询。**惰性**：不在 `_ready` 预读档案 —— 按 AGENTS 存档隔离约定，
## autoload 的 `_ready` 不得触碰 `user://`；`BaseManager` 已在本节点之前 load 完档案。
func _history_has(narrative_id: String) -> bool:
	if BaseManager == null:
		return false
	return bool(BaseManager.has_narrative_completed(narrative_id))


## 已发生的效果不回滚（音效已响、门已开就保持），只还独占资源（08 文档 §6.4）。
func _release_all(reason: String) -> void:
	var occupancy: Array = _active.get("occupancy", []).duplicate()
	occupancy.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _release_priority(str(a.get("label", ""))) < _release_priority(str(b.get("label", "")))
	)
	for entry: Dictionary in occupancy:
		var restore: Variant = entry.get("restore", null)
		if not (restore is Callable) or not (restore as Callable).is_valid():
			continue
		(restore as Callable).call()
	_active["occupancy"] = []
	if reason != "duration" and reason != "flow.end":
		_warn("剧情被『%s』收口，现场已强制归还。" % reason)


func _release_priority(label: String) -> int:
	if RELEASE_PRIORITY.has(label):
		return int(RELEASE_PRIORITY[label])
	if label.begins_with("camera"):
		return 1
	return 5


## 显式跳过：整场终止（不是逐句快进，08 文档 §6.4）。
func skip() -> void:
	if _active.is_empty():
		return
	_finish("skip")


## 立刻中止：先解锁输入、先还原相机（08 文档 §6.2），再清理其余占用。
func abort(reason: String) -> void:
	_finish("abort:%s" % reason)


# =========================================================================
# 本局标记（内存态，不进存档；08 文档 §9）
# =========================================================================

func set_flag(key: String, value: Variant = true) -> void:
	if key.is_empty():
		return
	_flags[key] = value


func get_flag(key: String, fallback: Variant = false) -> Variant:
	return _flags.get(key, fallback)


func has_flag(key: String) -> bool:
	return _flags.has(key)


func get_flags_snapshot() -> Dictionary:
	return _flags.duplicate(true)


## 新档 / 新本局：把「本局内存态」整体归零，让 `once = run` 的剧本可以重新触发。
##
## 由 BaseManager.game_save_reset_completed 驱动（复位存档成功的唯一出口）。
## 为什么必须有：`once` / `flow.mark` / `grant.flag` 全是本局内存态（08 文档 §9），
## 而复位档走 `change_scene_to_file` —— autoload 存活，`_armed` 里的 `fired_count`
## 不随场景重载归零 ⇒「复位存档 → 重新开始」后冷启动开场剧本不再播（真机实测）。
## 只重挂登记表，不重解析剧本（`_scripts` 缓存保留）。
func reset_run_state() -> void:
	abort("new_profile")
	_flags.clear()
	_waiting_for_flashlight = false
	# 先清空再重挂：arm() 会从既有登记里**继承** fired_count，不清空等于没复位。
	_armed.clear()
	_diagnostics.clear()
	_arm_catalog_triggers()
	_dispatch_log.clear()
	_paused_dialogue_synced = false


func _on_game_save_reset_completed(result: Dictionary) -> void:
	# 契约上信号只在复位成功时发；这里再确认一次，避免将来 BaseManager 改口径后静默误复位。
	if not bool(result.get("success", false)):
		return
	reset_run_state()


## 仅供验收与调试：清干净一切（不动场景，场景由归还机制负责）。
func reset_for_test() -> void:
	_finish("test_reset")
	_flags.clear()
	_armed.clear()
	_scripts.clear()
	_diagnostics.clear()
	_dispatch_log.clear()
	_dungeon = null
	_adapter.bind_dungeon(null)


## 仅供验收：把替身地牢重新注入适配器。
## 正式运行只通过 _on_node_added 自动认领场景节点；验收在同一进程中会先挂载
## 绑定链探针，再运行真实剧本，必须显式切回当前最小世界，否则后续 scene.* cue
## 会被旧替身吞掉，表现为剧情触发了但刷怪/台词/道具都静默降级。
func bind_dungeon_for_test(node: Node) -> void:
	if node == null:
		return
	_dungeon = node
	# 测试阶段允许从绑定链探针切回当前最小世界；先清空适配器的保护性绑定，
	# 再注入真实测试根。正式运行不调用本接口。
	_adapter.bind_dungeon(null)
	_adapter.bind_dungeon(node)


# =========================================================================
# 暂停同步：DialogueUI 是 ALWAYS，树暂停时它仍会打字并自动推进
# =========================================================================

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_sync_dialogue_pause(true)
	elif what == NOTIFICATION_UNPAUSED:
		_sync_dialogue_pause(false)


## 只在**本系统持有演出**时同步，保证对话 UI 的独立验收与既有行为一字不变（08 文档 §6.3）。
func _sync_dialogue_pause(paused: bool) -> void:
	if _active.is_empty():
		_paused_dialogue_synced = false
		return
	if _paused_dialogue_synced == paused:
		return
	_paused_dialogue_synced = paused
	if DialogueUI != null and DialogueUI.has_method("set_paused"):
		DialogueUI.set_paused(paused)
