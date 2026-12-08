class_name NarrativeAdapter3D
extends RefCounted
## 剧情系统与场景之间的**唯一耦合点**。剧情的每一条 cue 都经这里转发。
##
## 纪律（机器可查，见 08 文档 §5.4 与 §11）：
##   · 本文件**不得出现任何节点路径字面量**（`get_node("...")` / `"../Player3D"` 之类）。
##     目标一律靠**分组**（`player_3d`）与**反射式鸭子类型**（`has_method` / `has_signal` /
##     `get()` / `call()`）取得。验收脚本用正则扫 src/narrative/** 命中即红。
##   · 换场景只改本文件，剧本 JSON 一字不动。
##   · 本文件**不实现任何表现**：动画归角色系统、特效归 VfxPool、文字归 DialogueUI。
##
## 每条的返回： {"ok": bool, "degraded": bool, "reason": String, "restore": Callable}
##   · ok=false 且 degraded=true  → 该条跳过并告警，**时间轴照走**（08 文档 §5.3）
##   · restore 非空 → 交导演登记进占用清单，收口时无条件归还（08 文档 §6.1）

## 相机从「接管前位姿」到「叙事位姿」的过渡由本类逐帧推算。
## 关键：**不硬编码任何相机高度/构图常量** —— 接管瞬间抓一次真实位姿当基准，
## 叙事只改「距离」「绕枢轴的方位」「俯角」与「枢轴点」，相对构图完全继承，
## 这样叙事镜头与玩法镜头永远同一套构图语言。
## 枢轴默认 = 玩家（焦点钉在主角身上）。要「脱开主角、整台机位平移过去拍别处」，
## 给 camera.focus / camera.pan 写 `pivot: last_spawn|room_center` 或 `pivot_m: [x,y,z]`。
## ⚠ 俯角必须**显式**给 `elevation_deg` 才会变 —— 只改距离的运镜只是沿同一条轴滑动，
## 观感是"推近拉远"，不是"镜头从上往下压"（实测差异极大，见 08 文档 §5.2）。
const CAMERA_MIN_DISTANCE_M := 2.0

var _tree: SceneTree = null
var _dungeon: Node = null
var _room_index: Dictionary = {}
var _room_index_scene: Node = null

# —— 相机接管状态 ——
var _camera_override_active := false
var _camera: Camera3D = null
var _camera_rest_basis := Basis.IDENTITY
var _camera_rest_offset := Vector3.ZERO
var _camera_rest_global := Transform3D.IDENTITY
var _camera_rest_transform := Transform3D.IDENTITY
var _camera_rest_local := Transform3D.IDENTITY
var _camera_rest_fov := 75.0
var _camera_sharp_original: CameraAttributes = null
var _camera_sharp_active := false
var _camera_channel := {}          # 距离通道 {from, to, t, duration}
var _camera_shot_channel := {}     # 通用镜头 {position/target/fov 起终点, t, duration}
var _camera_level_slide := false   # 固定世界高度、玩法构图的平移及回镜
var _camera_return_channel := {}   # 精确回镜 {from/to Transform3D + FOV, t, duration}
var _camera_yaw_channel := {}      # 方位通道（度）{from, to, t, duration}
var _camera_elev_channel := {}     # 仰角通道（度）{from, to, t, duration}
var _camera_rest_elevation_deg := 0.0  # 接管前那套俯角（度），elevation_deg 的缺省值

# —— 运镜枢轴（2026-09-21）：默认钉在玩家身上，可脱开去拍别处 ——
var _camera_pivot_channel := {}   # 枢轴通道（Vector3）{from, to, t, duration, value}
var _camera_pivot_mode := "player"  # player / last_spawn / room_center / light_switch / point / anchor
var _camera_pivot_anchor := ""
var _camera_pivot_point := Vector3.ZERO  # mode=point（pivot_m）时的显式坐标
var _camera_pivot_room_id := ""  # mode=room_center / light_switch 时用哪个房间
var _camera_pivot_preferred_entry := "east"
var _has_last_spawn := false      # 是否已经有过 scene.spawn
var _last_spawn_origin := Vector3.ZERO  # 最近一次剧情刷怪的队列中心

# —— 逐帧持续生效的接管项（朝向） ——
var _facing_active := false
var _facing_generation := 0
var _facing_actor: Node3D = null
var _facing_channel := {}          # {from, to, t, duration}
var _facing_yaw := 0.0
var _facing_base_yaw := 0.0        # 本条 face 序列的基准朝向（进入序列时抓一次，见 _actor_face）

# —— 逐帧持续生效的接管项（叙事姿态的相位过渡：起身 / 倒地）——
var _pose_active := false
var _pose_clip := ""
var _pose_channel := {}            # {from, to, t, duration, value}（相位 0..1）

# —— 输入独占 ——
## 演出期间玩家输入由导演持权。Dungeon3D 每帧都会 _sync_player_input_lock()
## 重算一次 input_locked，它必须问这里（is_player_input_locked），
## 否则"角色停住"会被逐帧顶掉，且运行时毫无报错。
var _player_input_taken := false
const EXPEDITION_ENTRY_PRESENTATION = preload("res://src/narrative/ExpeditionEntryPresentation3D.gd")

var _expedition_entry_presentation: RefCounted = null
var _expedition_entry_host: Node
var _expedition_entry_player: Node3D
var _expedition_entry_restores: Array[Callable] = []
var _expedition_entry_camera_yaw := 0.0
var _expedition_entry_attributes: CameraAttributes
var _expedition_entry_close_attributes: CameraAttributesPractical
var _expedition_entry_feedback: Node
var _expedition_entry_feedback_suspended := false

# —— 底栏文字占用（2026-10-09）——
## 剧情最近一次经 `ui.subtitle` / `ui.hint` / `ui.dialogue` 摆上去的 run_id。
## 收口时据此判断「底栏现在这条还是不是我摆的」⇒ 是才关，不是就不动（见 `_restore_dialogue`）。
var _narrative_dialogue_run := ""
var _dialogue_presentation_id := ""
var _dialogue_guidance_highlight := false
var _dialogue_presentation_seq := 0
var _dialogue_narrative_id := ""
var _dialogue_requires_completed := false
var _dialogue_wait_run := ""
var _dialogue_wait_outcome := ""
var _dialogue_requesting := false
var _actor_dialogue_bark: Object = null
var _actor_dialogue_bark_run := ""
var _actor_dialogue_bark_sentence := -1
var _dialogue_request_outcomes: Dictionary = {}
var _carrier_handle: Dictionary = {}
var _shake_camera: Camera3D = null
var _shake_rest := Vector2.ZERO
var _shake_time := 0.0
var _shake_duration := 0.0
var _shake_amplitude := 0.0


func bind(tree: SceneTree) -> void:
	_tree = tree
	if not DialogueUI.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueUI.dialogue_finished.connect(_on_dialogue_finished)


func begin_dialogue_presentation(narrative_id: String, config: Dictionary = {}) -> bool:
	_dialogue_narrative_id = narrative_id
	_dialogue_requires_completed = bool(config.get("require_completed_dialogue", false))
	_dialogue_guidance_highlight = bool(config.get("guidance_highlight", false))
	_dialogue_wait_run = ""
	_dialogue_wait_outcome = ""
	_dialogue_presentation_seq += 1
	var session := str(config.get("presentation_id", "")).strip_edges()
	if session.is_empty():
		session = "narrative_%d_%d" % [get_instance_id(), _dialogue_presentation_seq]
	elif session == str(DialogueUI.get_presentation_snapshot().get("session_id", "")):
		_dialogue_narrative_id = ""
		return false
	var mode := str(config.get("mode", "A")).strip_edges().to_upper()
	if mode not in ["A", "B", "A+B"]:
		_warn("presentation.dialogue.mode『%s』非法，按剧情缺省 A 处理。" % mode)
		mode = "A"
	var options: Dictionary = config.get("presentation_options", config.get("options", {})).duplicate(true)
	options["portraits_enabled"] = mode != "A"
	options["dialogue_mode"] = mode
	var accepted := DialogueUI.begin_presentation(session, config.get("participants", []), options)
	if accepted != session:
		_dialogue_narrative_id = ""
		return false
	_dialogue_presentation_id = session
	return true


func end_dialogue_presentation(immediate := false) -> void:
	var session := _dialogue_presentation_id
	_dialogue_presentation_id = ""
	_dialogue_narrative_id = ""
	_dialogue_requires_completed = false
	_dialogue_guidance_highlight = false
	DialogueUI.end_presentation(session, immediate)


func _on_dialogue_finished(run_id: String, outcome: String) -> void:
	if not run_id.is_empty() and run_id == _actor_dialogue_bark_run:
		if is_instance_valid(_actor_dialogue_bark) and _actor_dialogue_bark.has_method("hide_now") and (_actor_dialogue_bark_sentence < 0 or (_actor_dialogue_bark.has_method("current_sentence_id") and int(_actor_dialogue_bark.call("current_sentence_id")) == _actor_dialogue_bark_sentence)):
			_actor_dialogue_bark.call("hide_now")
		_actor_dialogue_bark = null
		_actor_dialogue_bark_run = ""
	if _dialogue_requesting:
		_dialogue_request_outcomes[run_id] = outcome
	if not run_id.is_empty() and run_id == _dialogue_wait_run:
		_dialogue_wait_outcome = outcome


## 唯一 run 的最终回执；被替换但 UI 没发回执也按中止处理。
func dialogue_wait_state() -> String:
	if _dialogue_wait_run.is_empty():
		return "aborted"
	if _dialogue_wait_outcome == "completed":
		return "completed"
	if not _dialogue_wait_outcome.is_empty():
		return "aborted"
	if DialogueUI.is_active() and DialogueUI.current_run_id() == _dialogue_wait_run:
		if not _dialogue_presentation_id.is_empty() and str(DialogueUI.get_presentation_snapshot().get("session_id", "")) != _dialogue_presentation_id:
			return "aborted"
		return "playing"
	return "aborted"


func _accept_dialogue_run(run_id: String, waiting := false) -> bool:
	_dialogue_requesting = false
	var outcome := str(_dialogue_request_outcomes.get(run_id, ""))
	_dialogue_request_outcomes.clear()
	if run_id.is_empty() or (not outcome.is_empty() and outcome != "completed"):
		return false
	if outcome.is_empty() and (not DialogueUI.is_active() or DialogueUI.current_run_id() != run_id):
		return false
	_narrative_dialogue_run = run_id
	if waiting:
		_dialogue_wait_run = run_id
		_dialogue_wait_outcome = outcome
	return true


## 导演每帧调用：推进相机与朝向的过渡并落到场景上。
func tick(delta: float) -> void:
	_tick_camera_shake(delta)
	var controller := _main_story_controller()
	if controller != null and controller.has_method("_sync_activation_control"):
		# 手动导演 step 也复用控制器的真实激活时钟，不另造定时器。
		controller.call("_sync_activation_control")
	if _camera_override_active:
		_advance_channel(_camera_channel, delta)
		_advance_channel(_camera_yaw_channel, delta)
		_advance_channel(_camera_elev_channel, delta)
		if not _camera_shot_channel.is_empty():
			_advance_camera_shot(delta)
		if _camera_pivot_mode == "anchor" and not _camera_pivot_channel.is_empty():
			var anchor: Variant = scene_anchor(_camera_pivot_anchor)
			if anchor is Vector3:
				_camera_pivot_channel["to"] = anchor
		var pivot_done := _advance_vector_channel(_camera_pivot_channel, delta)
		# 枢轴平滑落回玩家后清空通道 ⇒ 焦点重新「实时跟随玩家」，与接管前一字不差
		# （否则会钉在那一刻的玩家位置快照上）。
		if pivot_done and _camera_pivot_mode == "player":
			_camera_pivot_channel = {}
		if not _camera_return_channel.is_empty():
			_advance_camera_return(delta)
		elif _camera_shot_channel.is_empty():
			_apply_camera_pose()
	if _facing_active:
		_advance_channel(_facing_channel, delta)
		_apply_facing()
	if _pose_active:
		var pose_finished := _advance_channel(_pose_channel, delta)
		_apply_pose()
		if pose_finished:
			_end_pose_transition()
	if _expedition_entry_presentation != null:
		_expedition_entry_presentation.tick(delta)


## 与 _advance_channel 同构，但值是 Vector3 —— 枢轴要能做空间位移，不能只 lerpf。
func _advance_vector_channel(channel: Dictionary, delta: float) -> bool:
	if channel.is_empty():
		return false
	var duration := float(channel.get("duration", 0.0))
	var elapsed := float(channel.get("t", 0.0)) + delta
	channel["t"] = elapsed
	var to: Vector3 = channel.get("to", Vector3.ZERO)
	if duration <= 0.0:
		channel["value"] = to
		return true
	var weight := clampf(elapsed / duration, 0.0, 1.0)
	var from: Vector3 = channel.get("from", Vector3.ZERO)
	channel["value"] = from.lerp(to, weight)
	return weight >= 1.0


func _advance_channel(channel: Dictionary, delta: float) -> bool:
	if channel.is_empty():
		return false
	var duration := float(channel.get("duration", 0.0))
	var elapsed := float(channel.get("t", 0.0)) + delta
	channel["t"] = elapsed
	if duration <= 0.0:
		channel["value"] = float(channel.get("to", 0.0))
		return true
	var weight := clampf(elapsed / duration, 0.0, 1.0)
	channel["value"] = lerpf(float(channel.get("from", 0.0)), float(channel.get("to", 0.0)), weight)
	return weight >= 1.0


# =========================================================================
# 目标解析（全部反射式，无路径字面量）
# =========================================================================

func player_node() -> Node3D:
	if _tree == null:
		return null
	if is_instance_valid(_dungeon) and _dungeon.is_inside_tree():
		var player := _dungeon.get("player") as Node3D
		if is_instance_valid(player) and player.is_inside_tree():
			return player
	return _tree.get_first_node_in_group("player_3d") as Node3D


## 由导演在认领场景根时注入（`NarrativeDirector3D._bind_dungeon()`）——
## 与导演持有的是**同一份绑定**。
## ⚠️ 为什么不让适配器自己猜 `current_scene`：验收里场景常是手动 `add_child` 进 root 的
## （`current_scene` 不是它），自猜会**静默降级**（症状是"剧情刷的东西一个都没出现"，
## 而运行时只有一行降级告警）。2026-09-23 实测踩到。
func bind_dungeon(node: Node) -> void:
	if node == null:
		_dungeon = null
		_room_index_scene = null
		_room_index = {}
		return
	_dungeon = node
	_room_index_scene = null
	_room_index = {}


func dungeon_node() -> Node:
	if _tree == null:
		return null
	if is_instance_valid(_dungeon) and _dungeon.is_inside_tree():
		return _dungeon
	_dungeon = null
	var scene := _tree.current_scene
	if scene != null and scene.has_signal("room_entered"):
		_dungeon = scene
	return _dungeon


## 房间索引：按 `room_id` 属性在场景树里反射式收集，按**地牢根**缓存。
## 用遍历而不是路径字面量 —— 楼层/房间是运行时生成的，路径本来就不稳定。
## 收集根优先用已绑定的地牢（见 `bind_dungeon`），拿不到才退回 `current_scene`。
func scene_anchor(anchor_id: String) -> Variant:
	var dungeon := dungeon_node()
	if dungeon != null and dungeon.has_method("narrative_anchor"):
		var anchor: Variant = dungeon.call("narrative_anchor", anchor_id)
		if anchor != null:
			return anchor
	var controller := _main_story_controller()
	if controller != null and controller.has_method("resolve_anchor"):
		return controller.call("resolve_anchor", anchor_id)
	return null


func room_node(room_id: String) -> Node3D:
	if room_id.is_empty():
		return null
	var root: Node = dungeon_node()
	if root == null:
		root = _tree.current_scene if _tree != null else null
	if root == null:
		return null
	if _room_index_scene != root:
		_room_index_scene = root
		_room_index = {}
		_collect_rooms(root)
	return _room_index.get(room_id, null) as Node3D


func _collect_rooms(node: Node) -> void:
	var room_id_value: Variant = node.get("room_id")
	if room_id_value is String and not (room_id_value as String).is_empty() and node is Node3D:
		if node.has_method("contains_world_position"):
			_room_index[room_id_value as String] = node
	for child in node.get_children():
		_collect_rooms(child)


## 在房间子树里找第一个满足判定的节点（门、灯开关都是房间的可选成员）。
func _find_in_room(room: Node, method_name: String) -> Node:
	if room == null:
		return null
	if room.has_method(method_name):
		return room
	for child in room.get_children():
		if child.has_method(method_name):
			return child
	return null


func _all_in_room(room: Node, method_name: String) -> Array:
	var found: Array = []
	if room == null:
		return found
	if room.has_method(method_name):
		found.append(room)
	for child in room.get_children():
		if child.has_method(method_name):
			found.append(child)
	return found


# =========================================================================
# 指令派发
# =========================================================================

## 适配器自己的告警口。与导演的 _warn 同义：**只用于错用/接线缺口**
## （例如 camera.pivot 写错），不影响时间轴照走；正常路径一声不响。
func _warn(message: String) -> void:
	push_warning("[NarrativeAdapter3D] %s" % message)


static func _ok() -> Dictionary:
	return {"ok": true, "degraded": false, "reason": "", "restore": Callable()}


static func _degraded(reason: String) -> Dictionary:
	return {"ok": false, "degraded": true, "reason": reason, "restore": Callable()}


static func _failed(reason: String) -> Dictionary:
	return {"ok": false, "degraded": false, "reason": reason, "restore": Callable()}


static func _done(restore: Callable) -> Dictionary:
	return {"ok": true, "degraded": false, "reason": "", "restore": restore}


## 派发一条指令。`verb` = 『域.动作』。
func call_instruction(verb: String, params: Dictionary) -> Dictionary:
	var parts := verb.split(".", false, 1)
	if parts.size() != 2:
		return _failed("指令『%s』不是『域.动作』形式。" % verb)
	return dispatch(parts[0], parts[1], params)


func dispatch(domain: String, action: String, params: Dictionary) -> Dictionary:
	match domain:
		"story":
			return _story_instruction(action, params)
		"player":
			return _player_instruction(action, params)
		"camera":
			return _camera_instruction(action, params)
		"actor":
			return _actor_instruction(action, params)
		"fx":
			return _fx_instruction(action, params)
		"ui":
			return _ui_instruction(action, params)
		"scene":
			return _scene_instruction(action, params)
		"presentation":
			return _presentation_instruction(action, params)
		"grant":
			return _grant_instruction(action, params)
	return _failed("未知指令域『%s』。" % domain)


# -------------------------------------------------------------------------
# story
# -------------------------------------------------------------------------

func _story_instruction(action: String, params: Dictionary) -> Dictionary:
	var controller := _main_story_controller()
	if controller == null or not controller.has_method("call_instruction"):
		return _degraded("story.%s：主线控制器不可用。" % action)
	return controller.call("call_instruction", action, params) as Dictionary


func _main_story_controller() -> Node:
	var root := dungeon_node()
	if root != null and root.has_method("get_main_story_controller"):
		return root.call("get_main_story_controller") as Node
	if _tree != null:
		var scene := _tree.current_scene
		if scene != null and scene.has_method("get_main_story_controller"):
			return scene.call("get_main_story_controller") as Node
	return null


# -------------------------------------------------------------------------
# player
# -------------------------------------------------------------------------

func _player_instruction(action: String, params: Dictionary) -> Dictionary:
	match action:
		"lock_input":
			return _player_lock_input(params)
		"combat":
			return _player_combat(params)
		"invulnerable":
			return _player_invulnerable(params)
		"teleport":
			return _player_teleport(params)
		"walk_to":
			return _player_walk_to(params)
	return _degraded("player.%s 尚未接通（见 08 文档 §5.2 指令表）。" % action)


func _player_lock_input(params: Dictionary) -> Dictionary:
	var player := player_node()
	if player == null:
		return _degraded("player.lock_input：找不到玩家（分组 player_3d）。")
	if not player.has_method("set_input_locked"):
		return _degraded("player.lock_input：玩家没有 set_input_locked()。")
	var locked := bool(params.get("locked", true))
	if locked:
		# 只登记「叙事持有输入」，**不记录接管前的值**：开场页 / 背包 / 模态各自也会改
		# input_locked，把它们的中间态当成"原值"存下来，归还时就变成替它们做决定。
		# 实测反例：开场页 present() 先锁 → 剧情记下 before=true → 收口把玩家永久锁死，
		# 键盘与开枪全废、鼠标仍能转向，且运行时零报错。
		_player_input_taken = true
		player.call("set_input_locked", true)
	else:
		_release_player_input()
	return _done(Callable(self, "_release_player_input"))


## 演出是否正在独占玩家输入。被 Dungeon3D 的锁同步查询（08 文档 §5.5）。
func is_player_input_locked() -> bool:
	return _player_input_taken


## 朝向是否由叙事接管。actor.face 期间，以及任何剧情独占输入期间，
## Player3D 的鼠标瞄准都必须让位；否则 input_locked 只会锁键盘，鼠标仍能改写 aim_yaw。
func is_actor_facing_overridden() -> bool:
	return _facing_active or _player_input_taken


## 归还入口：交回独占权，再请游戏侧**重新裁决**一次 —— 模态 / 背包 / 开场页各自的
## 需求都要重新算进去。绝不写回快照值：写回快照 = 替别的系统做决定。
func _release_player_input() -> void:
	_stop_player_walk()
	_player_input_taken = false
	var dungeon := dungeon_node()
	if dungeon != null and dungeon.has_method("refresh_player_input_lock"):
		dungeon.call("refresh_player_input_lock")
		return
	var player := player_node()
	if player != null and player.has_method("set_input_locked"):
		player.call("set_input_locked", false)


func _player_combat(params: Dictionary) -> Dictionary:
	var player := player_node()
	if player == null:
		return _degraded("player.combat：找不到玩家。")
	var enabled := bool(params.get("enabled", false))
	var before := bool(player.get("combat_enabled"))
	if not player.has_method("set_combat_enabled"):
		return _degraded("player.combat：玩家没有 set_combat_enabled()。")
	player.call("set_combat_enabled", enabled)
	return _done(Callable(self, "_player_combat").bind({"enabled": before}))


func _player_invulnerable(params: Dictionary) -> Dictionary:
	var player := player_node()
	if player == null:
		return _degraded("player.invulnerable：找不到玩家。")
	# Player3D 已有 is_invincible 开关（take_damage 首行即 `if current_hp <= 0 or is_invincible: return`），
	# 因此这一条不需要给玩家系统加新接口，只需占用 + 归还。
	var enabled := bool(params.get("enabled", true))
	var before := bool(player.get("is_invincible"))
	player.set("is_invincible", enabled)
	return _done(Callable(self, "_player_invulnerable").bind({"enabled": before}))


func _player_walk_to(params: Dictionary) -> Dictionary:
	var player := player_node()
	var target: Variant = _resolve_face_point(params)
	if not _player_input_taken or player == null or not player.has_method("begin_narrative_walk"):
		return _degraded("player.walk_to 需要剧情输入独占与玩家步行接口。")
	if not (target is Vector3):
		return _degraded("player.walk_to 目标锚点不可用。")
	# 时间轴已持有输入独占，但在某些测试/切场边界上，Dungeon 的逐帧锁同步
	# 可能尚未把 Player3D.input_locked 写回。这里补一次幂等锁定，确保
	# 自动步行不会因为锁状态落后一帧而被玩家状态机拒绝。
	if not bool(player.get("input_locked")) and player.has_method("set_input_locked"):
		player.call("set_input_locked", true)
	if not bool(player.call("begin_narrative_walk", target, float(params.get("duration", 2.4)), float(params.get("speed", 2.8)))):
		return _failed("player.walk_to 被玩家状态拒绝。")
	# 站立对话的 actor.face 每帧持有 aim_yaw。真实行走须接管这一个写入权，
	# 否则两套系统交替写同一朝向，角色会一直横着走。仍保留整段输入独占。
	if _facing_actor == player:
		_facing_active = false
		_facing_actor = null
		_facing_channel = {}
	return _done(Callable(self, "_stop_player_walk"))


func _stop_player_walk() -> void:
	var player := player_node()
	if player != null and player.has_method("end_narrative_walk"):
		player.call("end_narrative_walk")


func _player_teleport(params: Dictionary) -> Dictionary:
	var player := player_node()
	if player == null:
		return _degraded("player.teleport：找不到玩家。")
	var point: Variant = params.get("point", null)
	if point is Array and (point as Array).size() == 3:
		var coordinates: Array = point
		point = Vector3(float(coordinates[0]), float(coordinates[1]), float(coordinates[2]))
	var at_room := str(params.get("at_room", ""))
	if not (point is Vector3) and at_room.is_empty():
		return _failed("player.teleport 需要 point 或 at_room。")
	var origin := Vector3.ZERO
	if point is Vector3:
		origin = point
	else:
		var room := room_node(at_room)
		if room == null:
			return _degraded("player.teleport：房间『%s』不存在。" % at_room)
		origin = room.global_position
	var before := player.global_position
	player.global_position = origin
	return _done(Callable(self, "_teleport_restore").bind({"point": before}))


func _teleport_restore(argument: Dictionary) -> void:
	var player := player_node()
	if player != null:
		player.global_position = argument.get("point", Vector3.ZERO)


# -------------------------------------------------------------------------
# camera
# -------------------------------------------------------------------------

func is_camera_override_active() -> bool:
	return _camera_override_active


func _camera_instruction(action: String, params: Dictionary) -> Dictionary:
	match action:
		"focus":
			return _camera_focus(params)
		"pan":
			return _camera_pan(params)
		"shot":
			return _camera_shot(params)
		"slide":
			return _camera_slide(params)
		"restore":
			return _camera_restore(params)
		"shake":
			return _camera_shake(params)
	return _degraded("camera.%s 尚未接通（见 08 文档 §5.2 指令表）。" % action)


func _camera_shake(params: Dictionary) -> Dictionary:
	var player := player_node()
	if player == null:
		return _degraded("camera.shake 找不到玩家。")
	var camera := player.get("camera") as Camera3D
	if camera == null:
		return _degraded("camera.shake 找不到相机。")
	if _shake_camera == null:
		_shake_camera = camera
		_shake_rest = Vector2(camera.h_offset, camera.v_offset)
	_shake_time = 0.0
	_shake_duration = maxf(0.01, float(params.get("duration", 0.65)))
	_shake_amplitude = clampf(float(params.get("amplitude", 0.12)), 0.0, 0.5)
	return _done(Callable(self, "_stop_camera_shake"))


func _tick_camera_shake(delta: float) -> void:
	if _shake_camera == null or not is_instance_valid(_shake_camera):
		_shake_camera = null
		return
	_shake_time += delta
	if _shake_time >= _shake_duration:
		_stop_camera_shake()
		return
	var envelope := 1.0 - _shake_time / _shake_duration
	_shake_camera.h_offset = _shake_rest.x + sin(_shake_time * 83.0) * _shake_amplitude * envelope
	_shake_camera.v_offset = _shake_rest.y + sin(_shake_time * 107.0) * _shake_amplitude * 0.7 * envelope


func _stop_camera_shake() -> void:
	if _shake_camera != null and is_instance_valid(_shake_camera):
		_shake_camera.h_offset = _shake_rest.x
		_shake_camera.v_offset = _shake_rest.y
	_shake_camera = null


func _ensure_camera_override() -> bool:
	if _camera_override_active:
		return _camera != null and is_instance_valid(_camera)
	var player := player_node()
	if player == null:
		return false
	var camera_value: Variant = player.get("camera")
	if not (camera_value is Camera3D) or not is_instance_valid(camera_value):
		return false
	var camera := camera_value as Camera3D
	if not camera.is_inside_tree():
		return false
	_camera = camera
	_camera_rest_global = camera.global_transform
	_camera_rest_transform = camera.global_transform
	_camera_rest_local = camera.transform
	_camera_rest_basis = camera.global_basis
	_camera_rest_fov = camera.fov
	_camera_rest_offset = camera.global_position - player.global_position
	# 接管前那套俯角：elevation_deg 不给时沿用它，保证「只改距离」的老行为一字不变。
	_camera_rest_elevation_deg = rad_to_deg(
		atan2(
			_camera_rest_offset.y,
			Vector2(_camera_rest_offset.x, _camera_rest_offset.z).length()
		)
	)
	_camera_pivot_channel = {}
	_camera_return_channel = {}
	_camera_pivot_mode = "player"
	_camera_override_active = true
	return true


func _camera_focus(params: Dictionary) -> Dictionary:
	_camera_level_slide = false
	_camera_return_channel = {}
	_camera_shot_channel = {}
	if not _ensure_camera_override():
		return _degraded("camera.focus：拿不到玩家相机，本镜头的运镜被跳过。")
	_restore_camera_sharp()
	var target_distance := maxf(CAMERA_MIN_DISTANCE_M, float(params.get("distance", _camera_rest_offset.length())))
	var duration := maxf(0.0, float(params.get("duration", 0.6)))
	_apply_camera_pivot_params(params, duration)
	_camera_channel = {
		"from": _camera_distance(), "to": target_distance, "t": 0.0, "duration": duration,
		"value": _camera_distance(),
	}
	# 仰角通道：**显式给 elevation_deg 才建** —— 这是「镜头从上往下压」的唯一正确做法。
	# 只改 distance 不改仰角，镜头只会沿同一条轴滑动，看上去只是拉近拉远、不叫俯冲。
	if params.has("elevation_deg"):
		_camera_elev_channel = {
			"from": _camera_elev_deg(),
			"to": float(params.get("elevation_deg", _camera_rest_elevation_deg)),
			"t": 0.0, "duration": duration, "value": _camera_elev_deg(),
		}
	# 登记归还：收口时必须把相机位姿还原并放权给玩法镜头，否则玩家永久被钉在叙事机位上。
	return _done(Callable(self, "release_camera_override"))


func _camera_pan(params: Dictionary) -> Dictionary:
	_camera_level_slide = false
	_camera_return_channel = {}
	_camera_shot_channel = {}
	if not _ensure_camera_override():
		return _degraded("camera.pan：拿不到玩家相机，本镜头的运镜被跳过。")
	_restore_camera_sharp()
	var target_yaw := float(params.get("yaw_deg", 0.0))
	if _expedition_entry_presentation != null:
		target_yaw += _expedition_entry_camera_yaw
	var duration := maxf(0.0, float(params.get("duration", 0.6)))
	_apply_camera_pivot_params(params, duration)
	_camera_yaw_channel = {
		"from": _camera_yaw_deg(), "to": target_yaw, "t": 0.0, "duration": duration,
		"value": _camera_yaw_deg(),
	}
	# 平移默认只绕竖轴甩（老行为一字不变）。**要俯冲就得另给 elevation_deg** ——
	# 与 camera.focus 同一套仰角通道，只是不改距离。
	# 缺席时通道保持为空 = 俯角沿用接管前那套，所以老剧本不会被动到。
	if params.has("elevation_deg"):
		_camera_elev_channel = {
			"from": _camera_elev_deg(),
			"to": float(params.get("elevation_deg", _camera_rest_elevation_deg)),
			"t": 0.0, "duration": duration, "value": _camera_elev_deg(),
		}
	# 同上：运镜也是一种占用，必须登记归还。
	return _done(Callable(self, "release_camera_override"))


## 固定高度平移：把目标放在原俯视相机的中心射线上，只改变 XZ。
## 不从目标向相机扫球（跨层时那会把镜头拖到楼板下）；由场景沿镜头自身移动段限位。
func _camera_slide(params: Dictionary) -> Dictionary:
	var target: Variant = _resolve_camera_shot_point(params, "target_anchor", "target_offset")
	if not (target is Vector3) or not (target as Vector3).is_finite():
		return _degraded("camera.slide：目标锚点不可用。")
	var player := player_node()
	var camera := player.get("camera") as Camera3D if player != null else null
	if not is_instance_valid(camera) or not camera.is_inside_tree() or _expedition_entry_presentation != null:
		return _degraded("camera.slide：当前没有可平移的玩法相机。")
	var start := camera.global_transform
	var direction := -start.basis.z.normalized()
	var height_gap := (target as Vector3).y - start.origin.y
	if direction.y >= -0.01 or height_gap >= -0.01:
		return _degraded("camera.slide：目标须在俯视镜头下方。")
	if not _ensure_camera_override():
		return _degraded("camera.slide：无法取得相机占用。")
	var destination: Vector3 = (target as Vector3) - direction * (height_gap / direction.y)
	destination.y = start.origin.y
	_restore_camera_sharp()
	_camera_level_slide = true
	_camera_return_channel = {}
	_camera_channel = {}
	_camera_yaw_channel = {}
	_camera_elev_channel = {}
	_camera_pivot_channel = {}
	var duration := maxf(0.0, float(params.get("duration", 1.0)))
	_camera_shot_channel = {"from": start, "to": Transform3D(start.basis, destination),
		"t": 0.0, "duration": duration, "level_slide": true}
	_apply_camera_shot(1.0 if duration <= 0.0 else 0.0)
	return _done(Callable(self, "release_camera_override"))


func _apply_level_camera_pose(pose: Transform3D) -> void:
	var dungeon := dungeon_node()
	if dungeon != null and dungeon.has_method("constrain_narrative_camera_slide"):
		pose.origin = dungeon.call("constrain_narrative_camera_slide", _camera.global_position, pose.origin) as Vector3
	_camera.global_transform = pose


func _camera_shot(params: Dictionary) -> Dictionary:
	_camera_level_slide = false
	_camera_return_channel = {}
	_camera_channel = {}
	_camera_yaw_channel = {}
	_camera_elev_channel = {}
	if not _ensure_camera_override():
		return _degraded("camera.shot：拿不到玩家相机，本镜头被跳过。")
	var position_to: Variant = _resolve_camera_shot_point(params, "position_anchor", "position_offset")
	var target_to: Variant = _resolve_camera_shot_point(params, "target_anchor", "target_offset")
	var position_from: Variant = _resolve_camera_shot_point(params, "position_anchor", "position_from_offset")
	var target_from: Variant = _resolve_camera_shot_point(params, "target_anchor", "target_from_offset")
	if not (position_to is Vector3) or not (target_to is Vector3):
		return _degraded("camera.shot：position_anchor/target_anchor 不可用。")
	if not (position_from is Vector3):
		position_from = _camera.global_position
	var arc := bool(params.get("arc", false))
	if arc and not params.has("target_from_offset"):
		target_from = target_to
	elif not (target_from is Vector3):
		target_from = position_from - _camera.global_basis.z * 10.0
	var from_transform := _camera_shot_transform(position_from as Vector3, target_from as Vector3)
	var to_transform := _camera_shot_transform(position_to as Vector3, target_to as Vector3)
	var duration := maxf(0.0, float(params.get("duration", 0.0)))
	if bool(params.get("sharp_near", false)):
		_take_camera_sharp()
	else:
		_restore_camera_sharp()
	_camera_return_channel = {}
	_camera_shot_channel = {
		"from": from_transform, "to": to_transform,
		"from_target": target_from as Vector3, "to_target": target_to as Vector3,
		"from_fov": float(params.get("fov_from", _camera.fov)), "to_fov": float(params.get("fov", _camera.fov)),
		"arc": arc, "precise_focus": bool(params.get("precise_focus", false)),
		"t": 0.0, "duration": duration,
	}
	# 机位切换先落到起点，之后才进行镜内平移/取景；duration=0 直接到终点。
	_camera.global_transform = from_transform
	_apply_camera_shot(1.0 if duration <= 0.0 else 0.0)
	return _done(Callable(self, "release_camera_override"))


## 短时道具近景借用相机自身的属性副本，不改共享玩法景深资源。
func _take_camera_sharp() -> void:
	if _camera_sharp_active or not is_instance_valid(_camera) or _expedition_entry_presentation != null:
		return
	var original := _camera.attributes as CameraAttributesPractical
	if original == null or not original.dof_blur_near_enabled:
		return
	var sharp := original.duplicate() as CameraAttributesPractical
	sharp.dof_blur_near_enabled = false
	_camera_sharp_original = original
	_camera_sharp_active = true
	_camera.attributes = sharp


func _restore_camera_sharp() -> void:
	if _camera_sharp_active and is_instance_valid(_camera):
		_camera.attributes = _camera_sharp_original
	_camera_sharp_original = null
	_camera_sharp_active = false


func _camera_shot_transform(position: Vector3, target: Vector3) -> Transform3D:
	var transform := Transform3D.IDENTITY
	transform.origin = position
	return transform.looking_at(target, Vector3.UP)


func _resolve_camera_shot_point(params: Dictionary, anchor_key: String, offset_key: String) -> Variant:
	var anchor_id := str(params.get(anchor_key, ""))
	if anchor_id.is_empty():
		return null
	var anchor: Variant = scene_anchor(anchor_id)
	var position := Vector3.ZERO
	var basis := Basis.IDENTITY
	if anchor is Vector3:
		position = anchor
	elif anchor is Dictionary and (anchor as Dictionary).get("position", null) is Vector3:
		var frame: Dictionary = anchor
		position = frame["position"]
		if frame.get("basis", null) is Basis:
			basis = frame["basis"]
	else:
		return null
	var offset_value: Variant = params.get(offset_key, [0.0, 0.0, 0.0])
	if not (offset_value is Array) or (offset_value as Array).size() != 3:
		return null
	var values: Array = offset_value
	return position + basis * Vector3(float(values[0]), float(values[1]), float(values[2]))


func _advance_camera_shot(delta: float) -> void:
	if _camera_shot_channel.is_empty():
		return
	var duration := float(_camera_shot_channel.get("duration", 0.0))
	var elapsed := float(_camera_shot_channel.get("t", 0.0)) + delta
	_camera_shot_channel["t"] = elapsed
	var weight := 1.0 if duration <= 0.0 else clampf(elapsed / duration, 0.0, 1.0)
	_apply_camera_shot(weight)
	if weight >= 1.0:
		_camera_shot_channel["t"] = duration


func _advance_camera_return(delta: float) -> void:
	if _camera_return_channel.is_empty() or _camera == null or not is_instance_valid(_camera):
		return
	var duration := float(_camera_return_channel.get("duration", 1.0))
	var elapsed := float(_camera_return_channel.get("t", 0.0)) + delta
	_camera_return_channel["t"] = elapsed
	var weight := 1.0 if duration <= 0.0 else smoothstep(0.0, 1.0, clampf(elapsed / duration, 0.0, 1.0))
	var from_transform: Transform3D = _camera_return_channel.get("from", _camera.global_transform)
	var to_transform: Transform3D = _camera_return_channel.get("to", _camera_rest_transform)
	if _expedition_entry_presentation != null:
		# 插值终点与归还同用原本地位姿，角色落地时也不会跳回过期的世界坐标。
		var parent := _camera.get_parent_node_3d()
		if parent != null and not _camera.is_set_as_top_level():
			to_transform = parent.global_transform * _camera_rest_local
		var pose := from_transform.interpolate_with(to_transform, weight)
		# 入口房内从近景直接过渡。不能从玩法机位 +0.9m 反向扫球，封顶后那个起点在顶板上方。
		pose.origin = _constrain_expedition_entry_camera_position(pose.origin)
		_camera.global_transform = pose
		if _expedition_entry_close_attributes != null and _expedition_entry_attributes is CameraAttributesPractical:
			var original := _expedition_entry_attributes as CameraAttributesPractical
			_expedition_entry_close_attributes.dof_blur_near_enabled = original.dof_blur_near_enabled
			_expedition_entry_close_attributes.dof_blur_far_enabled = original.dof_blur_far_enabled
			_expedition_entry_close_attributes.dof_blur_amount = original.dof_blur_amount * weight
	elif _camera_level_slide:
		_apply_level_camera_pose(from_transform.interpolate_with(to_transform, weight))
	else:
		_camera.global_transform = to_transform if weight >= 1.0 else _constrain_camera_pose(from_transform.interpolate_with(to_transform, weight), to_transform.origin)
	_camera.fov = lerpf(float(_camera_return_channel.get("from_fov", _camera.fov)), _camera_rest_fov, weight)
	if weight >= 1.0:
		_restore_camera_sharp()
		if bool(_camera_return_channel.get("release_on_finish", false)):
			release_camera_override()


func _apply_camera_shot(weight: float) -> void:
	if _camera == null or not is_instance_valid(_camera) or _camera_shot_channel.is_empty():
		return
	var progress := clampf(weight, 0.0, 1.0)
	var from_transform: Transform3D = _camera_shot_channel.get("from", _camera.global_transform)
	var to_transform: Transform3D = _camera_shot_channel.get("to", from_transform)
	if bool(_camera_shot_channel.get("level_slide", false)):
		_apply_level_camera_pose(from_transform.interpolate_with(to_transform, smoothstep(0.0, 1.0, progress)))
		return
	var target_from: Vector3 = _camera_shot_channel.get("from_target", to_transform.origin - to_transform.basis.z * 10.0)
	var target_to: Vector3 = _camera_shot_channel.get("to_target", target_from)
	var target := target_from.lerp(target_to, progress)
	var pose := from_transform.interpolate_with(to_transform, progress)
	if bool(_camera_shot_channel.get("arc", false)):
		var start := from_transform.origin - target_from
		var end := to_transform.origin - target_to
		var start_flat := start.slide(Vector3.UP)
		var end_flat := end.slide(Vector3.UP)
		if not start_flat.is_zero_approx() and not end_flat.is_zero_approx():
			var angle := start_flat.signed_angle_to(end_flat, Vector3.UP)
			var radial := start_flat.normalized().rotated(Vector3.UP, angle * progress)
			var radius := lerpf(start_flat.length(), end_flat.length(), progress)
			pose = _camera_shot_transform(target + radial * radius + Vector3.UP * lerpf(start.y, end.y, progress), target)
	_camera.global_transform = _constrain_camera_pose(pose, target, bool(_camera_shot_channel.get("precise_focus", false)))
	_camera.fov = lerpf(float(_camera_shot_channel.get("from_fov", _camera_rest_fov)), float(_camera_shot_channel.get("to_fov", _camera_rest_fov)), progress)


func _camera_restore(params: Dictionary) -> Dictionary:
	_camera_shot_channel = {}
	_camera_channel = {}
	_camera_yaw_channel = {}
	_camera_elev_channel = {}
	_camera_pivot_channel = {}
	if not _camera_override_active:
		return _ok()
	var duration := maxf(0.0, float(params.get("duration", 1.0)))
	_camera_return_channel = {
		"from": _camera.global_transform,
		"to": _camera_rest_transform,
		"from_fov": _camera.fov,
		"to_fov": _camera_rest_fov,
		"t": 0.0,
		"duration": duration,
		"release_on_finish": bool(params.get("release_on_finish", false)),
	}
	return _done(Callable(self, "release_camera_override"))


func _camera_distance() -> float:
	if _camera_channel.is_empty():
		return _camera_rest_offset.length()
	return float(_camera_channel.get("value", _camera_rest_offset.length()))


func _camera_current_distance_from_pivot(player: Node3D) -> float:
	if _camera == null or not is_instance_valid(_camera):
		return _camera_distance()
	var pivot := _current_camera_pivot(player)
	var measured := _camera.global_position.distance_to(pivot)
	return measured if measured > CAMERA_MIN_DISTANCE_M else _camera_distance()


func _camera_yaw_deg() -> float:
	if _camera_yaw_channel.is_empty():
		return 0.0
	return float(_camera_yaw_channel.get("value", 0.0))


## 当前俯角（度）。没有仰角通道时 = 接管前那套俯角。
func _camera_elev_deg() -> float:
	if _camera_elev_channel.is_empty():
		return _camera_rest_elevation_deg
	return float(_camera_elev_channel.get("value", _camera_rest_elevation_deg))


## 从 cue 里读枢轴声明。三个字段都没给 ⇒ 沿用当前枢轴（默认玩家）。
##   `pivot`："player"（默认）/ "last_spawn" / "room_center" / "light_switch"
##   `room_id`：用于 "room_center" / "light_switch"
##   `preferred_entry`：light_switch 的入口侧偏好，默认 east
##   `pivot_m`：[x, y, z] 显式世界坐标（最优先，压过 pivot）
func _apply_camera_pivot_params(params: Dictionary, duration: float) -> void:
	var player := player_node()
	if player == null:
		return
	var pivot_from := _current_camera_pivot(player)
	if params.has("pivot_anchor"):
		var anchor: Variant = scene_anchor(str(params["pivot_anchor"]))
		if anchor is Vector3:
			_camera_pivot_anchor = str(params["pivot_anchor"])
			_camera_pivot_point = anchor
			_camera_pivot_mode = "anchor" if bool(params.get("follow_anchor", false)) else "point"
			_start_camera_pivot_move(player, duration, pivot_from)
		else:
			_warn("camera.pivot_anchor 不可用，保持原枢轴。")
		return
	if params.has("pivot_m"):
		var raw: Variant = params.get("pivot_m")
		if raw is Array and (raw as Array).size() == 3:
			_camera_pivot_point = Vector3(
				float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2])
			)
			_camera_pivot_mode = "point"
			_start_camera_pivot_move(player, duration, pivot_from)
		else:
			_warn("camera.pivot_m 必须是 [x, y, z] 三个数，本镜头枢轴未变。")
		return
	if not params.has("pivot"):
		return
	var mode := str(params.get("pivot", "player"))
	if mode not in ["player", "last_spawn", "room_center", "light_switch"]:
		_warn(
			"camera.pivot『%s』未知（可选 player / last_spawn / room_center / light_switch，或直接用 pivot_m），本镜头退回玩家。"
			% mode
		)
		mode = "player"
	_camera_pivot_mode = mode
	if mode in ["room_center", "light_switch"]:
		_camera_pivot_room_id = str(params.get("room_id", ""))
		_camera_pivot_preferred_entry = str(params.get("preferred_entry", "east"))
	_start_camera_pivot_move(player, duration, pivot_from)


## 把枢轴从当前位置平滑移到「当前声明」解析出的目标点。
func _start_camera_pivot_move(player: Node3D, duration: float, from: Vector3) -> void:
	var target := _resolve_camera_pivot(player)
	_camera_pivot_channel = {
		"from": from, "to": target, "t": 0.0,
		"duration": maxf(0.0, duration), "value": from,
	}


## 当前枢轴世界坐标：有通道走通道值，否则按声明实时解析。
func _current_camera_pivot(player: Node3D) -> Vector3:
	if not _camera_pivot_channel.is_empty():
		# 显式定型：Dictionary.get 返回 Variant，直接 return 会撞「警告即错误」。
		var value: Vector3 = _camera_pivot_channel.get("value", player.global_position)
		return value
	return _resolve_camera_pivot(player)


## 按 `_camera_pivot_mode` 解析枢轴目标点。拿不到就**告警并退回玩家**（不静默）。
func _resolve_camera_pivot(player: Node3D) -> Vector3:
	match _camera_pivot_mode:
		"anchor":
			var anchor: Variant = scene_anchor(_camera_pivot_anchor)
			return anchor as Vector3 if anchor is Vector3 else _camera_pivot_point
		"point":
			return _camera_pivot_point
		"last_spawn":
			if _has_last_spawn:
				return _last_spawn_origin
			_warn("camera.pivot=last_spawn，但本段还没有 scene.spawn，退回玩家。")
		"room_center":
			var room := room_node(_camera_pivot_room_id)
			if room != null:
				# 房间节点原点即房间中心（DungeonRoom3D 的 ±dimensions/2 约定）。
				return room.global_position
			_warn("camera.pivot=room_center，但找不到房间『%s』，退回玩家。" % _camera_pivot_room_id)
		"light_switch":
			var switch_room := room_node(_camera_pivot_room_id)
			if switch_room != null and switch_room.has_method("get_narrative_light_switch_anchor"):
				var anchor: Variant = switch_room.call(
					"get_narrative_light_switch_anchor", _camera_pivot_preferred_entry
				)
				if anchor is Dictionary and (anchor as Dictionary).has("position"):
					return (anchor as Dictionary)["position"]
			_warn("camera.pivot=light_switch，但房间『%s』没有稳定开关锚点，退回玩家。" % _camera_pivot_room_id)
	return player.global_position


func _apply_camera_pose() -> void:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return
	var player := player_node()
	if player == null:
		return
	if _camera_rest_offset.length_squared() <= 0.000001:
		return
	# 相机绕**枢轴**做刚体轨道：先把「接管前那条 枢轴→相机 轴」绕水平轴抬/压到目标俯角，
	# 再绕枢轴竖轴转方位角。位置与朝向同步旋转，所以焦点恒在枢轴上 ——
	# 枢轴默认 = 玩家（焦点钉在主角身上，老行为一字不变）；显式给 pivot 时枢轴移到别处，
	# 整台相机就「平移过去」并对准新焦点。
	# 俯角变化 = 镜头真的从上方压下来，而不是沿同一条轴滑动。
	var elev_pivot := _camera_elevation_pivot()
	var orbit := Basis(Vector3.UP, deg_to_rad(_camera_yaw_deg()))
	var offset := orbit * elev_pivot * _camera_rest_offset
	if offset.length_squared() <= 0.000001:
		return
	var distance := maxf(CAMERA_MIN_DISTANCE_M, _camera_distance())
	var center := _current_camera_pivot(player)
	var desired := Transform3D(
		orbit * elev_pivot * _camera_rest_basis,
		center + offset.normalized() * distance
	)
	if _expedition_entry_presentation != null:
		var snapshot: Dictionary = _expedition_entry_presentation.get_snapshot()
		var target := player.global_position + Vector3.UP * (float(snapshot["world_min"]) + float(snapshot["world_max"]) - player.global_position.y * 2.0) * 0.5
		desired.origin = _constrain_expedition_entry_camera_position(desired.origin)
		var entry_pose := _constrain_camera_pose(desired, center)
		entry_pose.origin = _constrain_expedition_entry_camera_position(entry_pose.origin)
		if (entry_pose.origin - target).slide(Vector3.UP).length_squared() > 0.0001:
			entry_pose = entry_pose.looking_at(target, Vector3.UP)
		_camera.global_transform = entry_pose
		return
	var constrained := _constrain_camera_pose(desired, center)
	if _camera_pivot_mode != "player":
		constrained = constrained.looking_at(center, Vector3.UP)
	_camera.global_transform = constrained


func _constrain_expedition_entry_camera_position(desired: Vector3) -> Vector3:
	if is_instance_valid(_expedition_entry_host) and _expedition_entry_host.has_method("constrain_expedition_entry_camera_position"):
		return _expedition_entry_host.call("constrain_expedition_entry_camera_position", desired) as Vector3
	return desired


func _constrain_camera_pose(desired: Transform3D, center: Vector3, precise_focus := false) -> Transform3D:
	var dungeon := dungeon_node()
	if dungeon != null and dungeon.has_method("constrain_narrative_camera_pose"):
		if precise_focus:
			return dungeon.call("constrain_narrative_camera_pose", desired, center, true) as Transform3D
		return dungeon.call("constrain_narrative_camera_pose", desired, center) as Transform3D
	return desired


## 「接管前俯角 → 目标俯角」的旋转。没有仰角需求时是单位阵（= 老行为）。
func _camera_elevation_pivot() -> Basis:
	var horizontal := Vector3(_camera_rest_offset.x, 0.0, _camera_rest_offset.z)
	if horizontal.length_squared() <= 0.000001:
		return Basis.IDENTITY
	var delta := deg_to_rad(_camera_elev_deg() - _camera_rest_elevation_deg)
	if absf(delta) <= 0.000001:
		return Basis.IDENTITY
	return Basis(horizontal.normalized().cross(Vector3.UP).normalized(), delta)


## 归还相机：先还原到接管前的精确位姿，再放权给玩法镜头。
func release_camera_override() -> void:
	_restore_camera_sharp()
	if is_instance_valid(_camera):
		if _expedition_entry_presentation != null:
			_camera.attributes = _expedition_entry_attributes
			_camera.transform = _camera_rest_local
		elif _camera_level_slide:
			# 回到平移前的真实玩法位姿，不以脚点扫球重新降低机位。
			_apply_level_camera_pose(_camera_rest_transform)
		else:
			var player := player_node()
			if player != null:
				_camera.global_transform = _constrain_camera_pose(Transform3D(_camera_rest_basis, player.global_position + _camera_rest_offset), player.global_position)
			else:
				_camera.global_transform = _camera_rest_global
		_camera.fov = _camera_rest_fov
	_camera_level_slide = false
	_camera_return_channel = {}
	_camera_override_active = false
	_camera = null
	_camera_shot_channel = {}
	_camera_channel = {}
	_camera_yaw_channel = {}
	_camera_elev_channel = {}
	_camera_pivot_channel = {}
	_camera_pivot_mode = "player"
	_camera_pivot_point = Vector3.ZERO
	_camera_pivot_room_id = ""


# -------------------------------------------------------------------------
# actor
# -------------------------------------------------------------------------

func _actor_instruction(action: String, params: Dictionary) -> Dictionary:
	match action:
		"say":
			return _actor_say(params)
		"face":
			return _actor_face(params)
		"show":
			return _actor_visibility(params, true)
		"hide":
			return _actor_visibility(params, false)
		"pose":
			return _actor_pose(params)
	return _degraded("actor.%s 尚未接通（见 08 文档 §5.2 指令表）。" % action)


func _resolve_actor(params: Dictionary) -> Node3D:
	var who := str(params.get("who", "player"))
	if who == "player" or who.is_empty():
		return player_node()
	var controller := _main_story_controller()
	if controller != null and controller.has_method("resolve_actor"):
		return controller.call("resolve_actor", who) as Node3D
	return null


func free_dialogue_actor() -> Node:
	if _tree == null:
		return null
	for actor in _tree.get_nodes_in_group("base_npc_3d"):
		if actor.has_method("is_free_bark_active") and bool(actor.call("is_free_bark_active")):
			return actor
	return null


func advance_free_dialogue() -> bool:
	var actor := free_dialogue_actor()
	return actor != null and bool(actor.call("advance_free_bark"))


func current_dialogue_carrier() -> Dictionary:
	return _carrier_handle.duplicate()


func is_dialogue_carrier_current(handle: Dictionary) -> bool:
	var carrier: Object = handle.get("carrier")
	if carrier == null or not is_instance_valid(carrier):
		return false
	if str(handle.get("kind", "")) == "bubble":
		return carrier.has_method("current_sentence_id") and int(carrier.call("current_sentence_id")) == int(handle.get("sentence", -1)) and bool(carrier.call("is_speaking"))
	return DialogueUI.is_active() and DialogueUI.current_run_id() == str(handle.get("run", ""))


func dialogue_is_typing() -> bool:
	var carrier: Object = _carrier_handle.get("carrier")
	return carrier != null and is_instance_valid(carrier) and carrier.has_method("is_typing") and bool(carrier.call("is_typing"))


func reveal_current_dialogue() -> void:
	var carrier: Object = _carrier_handle.get("carrier")
	if carrier != null and is_instance_valid(carrier) and carrier.has_method("reveal_all"):
		carrier.call("reveal_all")


func advance_carrier_line() -> bool:
	if str(_carrier_handle.get("kind", "")) == "bubble" or not DialogueUI.has_next_line():
		return false
	DialogueUI.advance()
	return true


func finish_dialogue_hold() -> void:
	var carrier: Object = _carrier_handle.get("carrier")
	if carrier == null or not is_instance_valid(carrier):
		return
	if str(_carrier_handle.get("kind", "")) == "bubble":
		carrier.call("compress_hold_to_next")
	else:
		DialogueUI.finish_current_hold()


func clear_dialogue_carrier() -> void:
	_carrier_handle = {}


func _bind_dialogue_carrier(carrier: Object, kind: String, text: String, run_id := "") -> void:
	_carrier_handle = {"carrier": carrier, "kind": kind, "text": text}
	if kind == "bubble" and carrier != null and carrier.has_method("current_sentence_id"):
		_carrier_handle["sentence"] = carrier.call("current_sentence_id")
	else:
		_carrier_handle["run"] = run_id if not run_id.is_empty() else _narrative_dialogue_run


## 实体角色说一句**对话**：头顶只出示意框，文字统一进底栏（业主 2026-11-10）。
##
## 返回底栏 run_id（空 = 拒绝/未接管）。示意框自带兜底停留，底栏被顶掉时不会
## 永久挂在头上；正常路径由底栏 `dialogue_finished` 收。
func _say_dialogue_on_actor(actor: Node3D, who: String, text: String, hold: float, metadata: Dictionary = {}) -> String:
	var speaker := DialogueUI.SPEAKER_PLAYER
	if actor.has_method("get_display_name"):
		var named := str(actor.call("get_display_name")).strip_edges()
		if not named.is_empty():
			speaker = named
	if actor.has_method("get_dialogue_run_id") and actor.has_method("say_scripted_line"):
		# 正规 NPC：示意、文字、署名都由它自己收口（节拍/自由交谈/救援同一条路）。
		if not bool(actor.call("say_scripted_line", text, maxf(0.6, hold), metadata)):
			return ""
		return str(actor.call("get_dialogue_run_id"))
	# 非玩家 actor 且没有脚本台词接口 ⇒ 不许落到主角 bark 上（那会把 NPC 的话
	# 挂到玩家头顶）。这正是「非玩家actor不误走主角bark」的硬约束。
	if who != "player" and not who.is_empty():
		return ""
	var bark: Object = null
	var dungeon := dungeon_node()
	if dungeon != null and dungeon.has_method("narrative_player_bark"):
		bark = dungeon.call("narrative_player_bark")
	if bark == null:
		bark = CharacterBark3D.attach_to(actor)
	if bark == null or not (bark as Object).has_method("say_indicator"):
		return ""
	var auto := hold if hold > 0.0 else DialogueUI.line_hold_for_text(text)
	var typing := float(text.length()) / DialogueUI.DEFAULT_CHARS_PER_SEC
	(bark as Object).call("say_indicator", typing + auto + 0.5, -1.0)
	var player_metadata := metadata.duplicate(true)
	player_metadata["speaker_id"] = "player"
	var run_id := DialogueUI.show_dialogue_line(text, speaker, auto, player_metadata)
	if not run_id.is_empty() and DialogueUI.current_run_id() == run_id:
		_actor_dialogue_bark = bark
		_actor_dialogue_bark_run = run_id
		_actor_dialogue_bark_sentence = int(bark.call("current_sentence_id")) if bark.has_method("current_sentence_id") else -1
	elif bark.has_method("hide_now"):
		(bark as Object).call("hide_now")
	return run_id


func _actor_say(params: Dictionary) -> Dictionary:
	if not _dialogue_presentation_is_current():
		return _failed("actor.say：剧情对白会话已被替换。")
	_carrier_handle = {}
	var actor := _resolve_actor(params)
	if actor == null:
		return _degraded("actor.say：演员『%s』当前不可用。" % str(params.get("who", "player")))
	var text := str(params.get("text", ""))
	if text.strip_edges().is_empty():
		return _failed("actor.say 缺少 text。")
	var hold := float(params.get("hold", -1.0))
	var who := str(params.get("who", "player"))
	_dialogue_requesting = true
	var metadata := params.duplicate(true)
	if not _dialogue_presentation_id.is_empty():
		metadata["presentation_id"] = _dialogue_presentation_id
	metadata["guidance_highlight"] = _dialogue_guidance_highlight
	var run_id := _say_dialogue_on_actor(actor, who, text, hold, metadata)
	if not _accept_dialogue_run(run_id, bool(params.get("wait", false))):
		return _failed("actor.say：演员『%s』拒绝脚本台词或底栏未接管。" % who)
	_bind_dialogue_carrier(DialogueUI, "subtitle", text, run_id)
	return _done(Callable(self, "_restore_dialogue"))


## 解析 `actor.face` 的目标点：给了就返回世界坐标 `Vector3`，没给返回 `null`
## （= 走 `yaw_deg` 老通道）。
## · `to_point_room` + `to_point_offset` —— **房间相对**（推荐）。房间是运行时生成的，
##   写死世界坐标会在换布局后**静默指偏**；世界坐标 = `room.to_global(offset)`。
## · `point_m` —— 显式世界坐标 `[x, y, z]`（优先级最高）。
## 为什么要有这条：「对着地上的某件东西说」不能写死相对角度 ——
## 玩家出生朝向由鼠标决定、不确定，只有目标点反解出来的绝对方位才稳。
func _resolve_face_point(params: Dictionary) -> Variant:
	if params.has("to_anchor"):
		return scene_anchor(str(params["to_anchor"]))
	var raw_point: Variant = params.get("point_m", null)
	if raw_point is Array and (raw_point as Array).size() == 3:
		var point: Array = raw_point
		return Vector3(float(point[0]), float(point[1]), float(point[2]))
	var room_id := str(params.get("to_point_room", ""))
	if room_id.is_empty():
		return null
	var room := room_node(room_id)
	if room == null:
		_warn("actor.face：找不到房间 %s，退回 yaw_deg。" % room_id)
		return null
	var raw_offset: Variant = params.get("to_point_offset", null)
	if not (raw_offset is Array) or (raw_offset as Array).size() != 3:
		_warn("actor.face：to_point_offset 需要 [x, y, z]，退回 yaw_deg。")
		return null
	var offset: Array = raw_offset
	return room.to_global(Vector3(float(offset[0]), float(offset[1]), float(offset[2])))


## 世界点 → `aim_yaw`。与 `Player3D` 同口径（`aim_yaw = atan2(-dir.x, -dir.z)`），
## 只取水平分量；点与角色重合时保持当前朝向不动（不产生 NaN）。
func _yaw_towards(from: Vector3, to: Vector3) -> float:
	var delta := to - from
	delta.y = 0.0
	if delta.length_squared() <= 0.0001:
		return float(_facing_base_yaw)
	delta = delta.normalized()
	return atan2(-delta.x, -delta.z)


func _actor_face(params: Dictionary) -> Dictionary:
	var actor := _resolve_actor(params)
	if actor == null:
		return _degraded("actor.face：演员不可用。")
	# 玩家用 aim_yaw，NPC 用自身公开脚本化朝向入口；两者都由适配器登记归还。
	var before_yaw := actor.rotation.y
	if actor == player_node():
		before_yaw = float(actor.get("aim_yaw"))
	var duration := maxf(0.0, float(params.get("duration", 0.35)))
	# 序列基准：一条 face 序列（`actor.facing` 占用期间）只认**进入序列那一刻**的朝向。
	# 若按"当前值"逐条累加，+32/−32 这种来回摆动会退化成单向漂移
	# （+32→0→+32→0，所谓"左右张望"实际只朝一边晃两下）。
	if not _facing_active:
		_facing_base_yaw = before_yaw
	# relative=true：以序列基准偏转（「左右张望」用这个），
	# 否则 yaw_deg 是绝对方位 —— 角色出生朝向不同也不该让「左看」变成「右看」。
	var target_yaw := deg_to_rad(float(params.get("yaw_deg", 0.0)))
	var face_point: Variant = _resolve_face_point(params)
	if face_point != null:
		# 给了目标点就是**绝对**朝向，压过 yaw_deg / relative。
		target_yaw = _yaw_towards(actor.global_position, face_point as Vector3)
	elif bool(params.get("relative", false)):
		target_yaw += _facing_base_yaw
	_facing_active = true
	_facing_actor = actor
	_facing_channel = {
		"from": before_yaw, "to": target_yaw,
		"t": 0.0, "duration": duration, "value": before_yaw,
	}
	return _done(Callable(self, "_restore_facing").bind({"generation": _facing_generation}))


func _apply_facing() -> void:
	var actor := _facing_actor
	if actor == null or not is_instance_valid(actor):
		return
	_facing_yaw = float(_facing_channel.get("value", _facing_yaw))
	if actor.has_method("set_scripted_facing"):
		actor.call("set_scripted_facing", _facing_yaw)
	elif actor.get("aim_yaw") != null:
		actor.set("aim_yaw", _facing_yaw)
	else:
		actor.rotation.y = _facing_yaw


func _restore_facing(argument: Dictionary) -> void:
	if int(argument.get("generation", _facing_generation)) != _facing_generation:
		return
	# player.walk_to may already have consumed the previous facing ownership.
	# Restore only the currently live stationary-facing sequence; never replay a stale yaw.
	if not _facing_active:
		return
	_facing_active = false
	_facing_channel = {}
	_facing_yaw = _facing_base_yaw
	var actor := _facing_actor
	_facing_actor = null
	if actor is Node3D and is_instance_valid(actor):
		if (actor as Node3D).has_method("clear_scripted_facing"):
			(actor as Node3D).call("clear_scripted_facing")
		elif (actor as Node3D).get("aim_yaw") != null:
			(actor as Node3D).set("aim_yaw", _facing_yaw)
		else:
			(actor as Node3D).rotation.y = _facing_yaw


func _actor_visibility(params: Dictionary, visible: bool) -> Dictionary:
	var actor := _resolve_actor(params)
	if actor == null:
		return _degraded("actor.show/hide：演员不可用。")
	var before := actor.visible
	actor.visible = visible
	return _done(Callable(self, "_restore_visibility").bind({"actor": actor, "visible": before}))


func _restore_visibility(argument: Dictionary) -> void:
	var actor: Variant = argument.get("actor")
	if actor is Node3D and is_instance_valid(actor):
		(actor as Node3D).visible = bool(argument.get("visible", true))


## 叙事姿态（趴 / 起身等）。动画归角色系统，剧情只点名要哪一段、停在第几成。
## 实现依赖的是角色自带的动作库数据，**不新增任何美术资产**。
func _actor_pose(params: Dictionary) -> Dictionary:
	var actor := _resolve_actor(params)
	if actor == null:
		return _degraded("actor.pose：演员不可用。")
	var avatar: Variant = actor.get("avatar")
	if not (avatar is Node3D) or not (avatar as Object).has_method("set_narrative_pose"):
		return _degraded("actor.pose：角色系统没有叙事姿态接入口。")
	var clip := str(params.get("clip", ""))
	if clip.is_empty():
		return _failed("actor.pose 缺少 clip。")
	var phase := float(params.get("phase", 0.0))
	var duration := maxf(0.0, float(params.get("duration", 0.0)))
	if duration > 0.0 and params.has("to_phase"):
		# 相位过渡：例「起身」= 把倒地剪辑的相位从 1.0 推到 0.0（倒放）。
		_pose_active = true
		_pose_clip = clip
		_pose_channel = {
			"from": phase, "to": float(params.get("to_phase", 1.0)),
			"t": 0.0, "duration": duration, "value": phase,
		}
		(avatar as Object).call("set_narrative_pose", clip, phase, true)
	else:
		_pose_active = false
		_pose_clip = clip
		_pose_channel = {}
		(avatar as Object).call(
			"set_narrative_pose", clip, phase, bool(params.get("frozen", true))
		)
	return _done(Callable(self, "_restore_pose").bind({"actor": actor}))


func _apply_pose() -> void:
	var actor := player_node()
	if actor == null:
		return
	var avatar: Variant = actor.get("avatar")
	if avatar is Object and (avatar as Object).has_method("set_narrative_pose"):
		(avatar as Object).call(
			"set_narrative_pose", _pose_clip, float(_pose_channel.get("value", 0.0)), true
		)


## 姿态过渡走完 = 角色已经站好/躺好，必须把动画交还给角色系统。
## 否则 pose_lock 会把角色永久钉在这段剪辑的这一帧上 —— 玩家看到的是
## "起身之后一直僵在死亡动画的第一帧、待机动画根本不会播"，
## 于是剧本里的"左右张望"只能是硬转身体，观感全错。
func _end_pose_transition() -> void:
	_pose_active = false
	_pose_clip = ""
	_pose_channel = {}
	var actor := player_node()
	if actor == null:
		return
	var avatar: Variant = actor.get("avatar")
	if avatar is Object and (avatar as Object).has_method("clear_narrative_pose"):
		(avatar as Object).call("clear_narrative_pose")


func _restore_pose(argument: Dictionary) -> void:
	_pose_active = false
	_pose_clip = ""
	_pose_channel = {}
	var actor: Variant = argument.get("actor")
	if actor is Node3D and is_instance_valid(actor):
		var avatar: Variant = (actor as Node3D).get("avatar")
		if avatar is Object and (avatar as Object).has_method("clear_narrative_pose"):
			(avatar as Object).call("clear_narrative_pose")


# -------------------------------------------------------------------------
# fx
# -------------------------------------------------------------------------

func _presentation_instruction(action: String, params: Dictionary) -> Dictionary:
	match action:
		"start":
			if _expedition_entry_presentation == null:
				return _degraded("presentation.start：入场表现尚未预热。")
			return _ok() if _expedition_entry_presentation.start(params) else _degraded("presentation.start：角色全息重建无法开始。")
		"restore":
			restore_expedition_entry()
			return _ok()
	return _degraded("presentation.%s 尚未接通。" % action)


func prepare_expedition_entry(params: Dictionary) -> bool:
	restore_expedition_entry()
	var player := player_node()
	if player == null or _camera_override_active or _player_input_taken:
		return false
	_expedition_entry_presentation = EXPEDITION_ENTRY_PRESENTATION.new()
	if not _expedition_entry_presentation.prepare(player, params):
		restore_expedition_entry()
		return false
	_expedition_entry_player = player
	_expedition_entry_host = dungeon_node()
	var lock_result := _player_lock_input({"locked": true})
	if not bool(lock_result.get("ok", false)):
		restore_expedition_entry()
		return false
	_expedition_entry_restores.append(lock_result["restore"] as Callable)
	if is_instance_valid(_expedition_entry_host) and _expedition_entry_host.has_method("set_scripted_input_hold"):
		_expedition_entry_host.call("set_scripted_input_hold", true, true, "expedition_entry")
	var camera_params: Dictionary = (params.get("camera", {}) as Dictionary).duplicate(true)
	camera_params["duration"] = 0.0
	var camera_result := _camera_instruction("focus", camera_params)
	if not bool(camera_result.get("ok", false)):
		restore_expedition_entry()
		return false
	_expedition_entry_restores.append(camera_result["restore"] as Callable)
	_expedition_entry_attributes = _camera.attributes
	if _camera.attributes is CameraAttributesPractical:
		_expedition_entry_close_attributes = _camera.attributes.duplicate() as CameraAttributesPractical
		_expedition_entry_close_attributes.dof_blur_near_enabled = false
		_expedition_entry_close_attributes.dof_blur_far_enabled = false
		_camera.attributes = _expedition_entry_close_attributes
	_expedition_entry_feedback = player.get("camera_feedback") as Node
	if is_instance_valid(_expedition_entry_feedback):
		_expedition_entry_feedback_suspended = bool(_expedition_entry_feedback.get("suspended"))
		_expedition_entry_feedback.set("suspended", true)
	var yaw: Variant = player.get("aim_yaw")
	var avatar: Variant = player.get("avatar")
	var root := (avatar as Object).get("visual_root") as Node3D
	var behind := Vector3.BACK.rotated(Vector3.UP, float(yaw) if yaw != null else root.global_rotation.y)
	var rest_angle := atan2(_camera_rest_offset.x, _camera_rest_offset.z)
	_expedition_entry_camera_yaw = rad_to_deg(wrapf(atan2(behind.x, behind.z) - rest_angle, -PI, PI)) + float(camera_params.get("rear_side_deg", 12.0))
	_camera_yaw_channel = {"value": _expedition_entry_camera_yaw, "to": _expedition_entry_camera_yaw}
	tick(0.0)
	# 相机就位后才能判断"谁挡在镜头和角色之间"。此刻黑幕仍全覆盖，移走的陈设
	# 观众看不到消失的那一帧；恢复由 presentation.restore() 负责。
	if is_instance_valid(_camera) and _expedition_entry_presentation.has_method("suppress_occluders"):
		_expedition_entry_presentation.call("suppress_occluders", _camera)
	return true


func start_expedition_entry(params: Dictionary = {}) -> bool:
	if _expedition_entry_presentation == null:
		return false
	return _expedition_entry_presentation.start(params)


func restore_expedition_entry() -> void:
	if _expedition_entry_presentation == null:
		return
	if is_instance_valid(_expedition_entry_host) and _expedition_entry_host.has_method("set_scripted_input_hold"):
		_expedition_entry_host.call("set_scripted_input_hold", false, true, "expedition_entry")
	if is_instance_valid(_camera):
		_camera.attributes = _expedition_entry_attributes
	if is_instance_valid(_expedition_entry_feedback):
		_expedition_entry_feedback.set("suspended", _expedition_entry_feedback_suspended)
	_expedition_entry_feedback = null
	for restore in _expedition_entry_restores:
		if restore.is_valid():
			restore.call()
	_expedition_entry_close_attributes = null
	_expedition_entry_attributes = null
	_expedition_entry_restores.clear()
	if is_instance_valid(_expedition_entry_player) and (not is_instance_valid(_expedition_entry_host) or not _expedition_entry_host.is_inside_tree()):
		_expedition_entry_player.call("set_input_locked", false)
	_expedition_entry_presentation.restore()
	_expedition_entry_presentation = null
	_expedition_entry_host = null
	_expedition_entry_player = null


func _fx_instruction(action: String, params: Dictionary) -> Dictionary:
	match action:
		"vfx":
			return _fx_vfx(params)
		"sfx":
			return _fx_sfx(params)
		"music":
			return _fx_music(params, "play")
		"music_push":
			return _fx_music(params, "push")
		"music_restore":
			return _fx_music_restore()
	return _degraded("fx.%s 尚未接通（见 08 文档 §5.2 指令表）。" % action)


func _fx_vfx(params: Dictionary) -> Dictionary:
	var asset_id := str(params.get("asset_id", ""))
	if asset_id.is_empty():
		return _failed("fx.vfx 缺少 asset_id。")
	var origin_value: Variant = _anchor_position(params)
	if origin_value == null:
		return _degraded("fx.vfx：锚点不可用，本例特效被跳过。")
	var origin: Vector3 = origin_value
	var color := Color.WHITE
	var color_value: Variant = params.get("color", null)
	if color_value is Array and (color_value as Array).size() >= 3:
		var channels: Array = color_value
		color = Color(float(channels[0]), float(channels[1]), float(channels[2]))
	VfxPool.acquire(asset_id, origin, color, float(params.get("size", 1.0)), params.get("context", {}))
	return _ok()


static func is_fate_tutorial(narrative_id: String) -> bool:
	return narrative_id in ["nar_tutorial_fate_drop_01", "nar_tutorial_fate_open_01", "nar_tutorial_fate_assembled_01"]


func can_start_narrative(narrative_id: String) -> bool:
	var controller := _main_story_controller()
	if controller != null and controller.has_method("can_start_prologue"):
		return bool(controller.call("can_start_prologue", narrative_id))
	return not NarrativeCatalog.is_tower_prologue(narrative_id)


func can_commit_narrative(narrative_id: String, reason: String) -> bool:
	if is_fate_tutorial(narrative_id) or (narrative_id == _dialogue_narrative_id and _dialogue_requires_completed):
		if narrative_id != _dialogue_narrative_id or reason not in ["duration", "flow.end"] or dialogue_wait_state() != "completed":
			return false
	if not narrative_id.begins_with("nar_main_"):
		return true
	var controller := _main_story_controller()
	if controller != null and controller.has_method("can_commit_narrative"):
		return bool(controller.call("can_commit_narrative", narrative_id, reason))
	return false


func should_end_narrative(narrative_id: String) -> bool:
	if not narrative_id.begins_with("nar_main_"):
		return true
	var controller := _main_story_controller()
	if controller != null and controller.has_method("should_end_narrative"):
		return bool(controller.call("should_end_narrative", narrative_id))
	return false


func should_advance_narrative() -> bool:
	var controller := _main_story_controller()
	if controller != null and controller.has_method("should_advance_narrative"):
		return bool(controller.call("should_advance_narrative"))
	return true


## 只归还适配器与 host 的占用；控制器自行标记完成，绝不反向调用其 release 指令。
func release_main_story_control() -> void:
	var actor := _facing_actor
	if actor != null and is_instance_valid(actor) and actor.has_method("clear_scripted_facing"):
		actor.call("clear_scripted_facing")
	_facing_active = false
	_facing_actor = null
	_facing_channel = {}
	_facing_generation += 1
	_stop_camera_shake()
	release_camera_override()
	var host := dungeon_node()
	if host != null and host.has_method("set_scripted_input_hold"):
		host.call("set_scripted_input_hold", false, true)
	_release_player_input()


func _anchor_position(params: Dictionary) -> Variant:
	var actor := _resolve_actor(params)
	if actor == null:
		return null
	var anchor := str(params.get("anchor", "root"))
	var offset := Vector3(0.0, 0.0, 0.0)
	var offset_value: Variant = params.get("offset", null)
	if offset_value is Array and (offset_value as Array).size() == 3:
		var parts: Array = offset_value
		offset = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
	match anchor:
		"head":
			var avatar: Variant = actor.get("avatar")
			if avatar is Node3D:
				var head: Variant = (avatar as Node3D).get("head")
				if head is Node3D:
					return (head as Node3D).global_position + offset
			return actor.global_position + Vector3.UP * 1.6 + offset
		"feet":
			return actor.global_position + offset
		_:
			return actor.global_position + Vector3.UP * 0.9 + offset


func _fx_sfx(params: Dictionary) -> Dictionary:
	var name := str(params.get("name", ""))
	if name.is_empty():
		return _failed("fx.sfx 缺少 name。")
	AudioManager.play_sfx(name, float(params.get("volume_db", 0.0)), float(params.get("pitch", 1.0)))
	return _ok()


func _fx_music(params: Dictionary, mode: String) -> Dictionary:
	var music_id := str(params.get("id", ""))
	if music_id.is_empty():
		return _failed("fx.music 缺少 id。")
	if mode == "push":
		MusicManager.push_and_play(music_id)
		return _done(Callable(self, "_music_restore_callable"))
	MusicManager.play(music_id)
	return _done(Callable(self, "_music_restore_callable"))


func _music_restore_callable() -> void:
	MusicManager.restore()


func _fx_music_restore() -> Dictionary:
	MusicManager.restore()
	return _ok()


# -------------------------------------------------------------------------
# ui
# -------------------------------------------------------------------------

func _dialogue_presentation_is_current() -> bool:
	if _dialogue_presentation_id.is_empty():
		return true
	var snapshot := DialogueUI.get_presentation_snapshot()
	return str(snapshot.get("session_id", "")) == _dialogue_presentation_id and not bool(snapshot.get("exit_running", false))


func _ui_instruction(action: String, params: Dictionary) -> Dictionary:
	if not _dialogue_presentation_is_current():
		return _failed("ui.%s：剧情对白会话已被替换。" % action)
	match action:
		"subtitle":
			var text := str(params.get("text", ""))
			if text.strip_edges().is_empty():
				return _failed("ui.subtitle 缺少 text。")
			_dialogue_requesting = true
			var subtitle_metadata := params.duplicate(true)
			subtitle_metadata["guidance_highlight"] = _dialogue_guidance_highlight
			var run_id := DialogueUI.show_message(
				text,
				str(params.get("speaker", DialogueUI.SPEAKER_SYSTEM)),
				float(params.get("auto", 3.0)), "", subtitle_metadata
			)
			if not _accept_dialogue_run(run_id):
				return _failed("ui.subtitle：底栏拒绝或被同步替换。")
			_bind_dialogue_carrier(DialogueUI, "subtitle", text)
			return _done(Callable(self, "_restore_dialogue"))
		"hint":
			var hint := str(params.get("text", ""))
			if hint.strip_edges().is_empty():
				return _failed("ui.hint 缺少 text。")
			# `auto = 0` 是**保持型**提示（等玩家动作），它不会自己消失 ——
			# 必须由收口收掉，否则「按 F 之后那句提示还挂在屏幕上」（08 文档 §5.2 已写明
			# 「保持到显式交互或剧情收口」，这里补上后半句的实现）。
			_dialogue_requesting = true
			var hint_metadata := params.duplicate(true)
			hint_metadata["guidance_highlight"] = _dialogue_guidance_highlight
			var run_id := DialogueUI.show_message(
				hint,
				DialogueUI.SPEAKER_SYSTEM,
				float(params.get("auto", 3.0)), "", hint_metadata
			)
			if not _accept_dialogue_run(run_id):
				return _failed("ui.hint：底栏拒绝或被同步替换。")
			_bind_dialogue_carrier(DialogueUI, "hint", hint)
			return _done(Callable(self, "_restore_dialogue"))
		"dialogue":
			var lines: Variant = params.get("lines", null)
			if not (lines is Array) or (lines as Array).is_empty():
				return _failed("ui.dialogue 缺少 lines。")
			for line: Variant in lines:
				if not (line is Dictionary) or str((line as Dictionary).get("text", "")).strip_edges().is_empty():
					return _failed("ui.dialogue：lines 含无效或空台词。")
			var dialogue_lines: Array = []
			for line: Dictionary in lines:
				var decorated_line := line.duplicate(true)
				decorated_line["guidance_highlight"] = _dialogue_guidance_highlight
				dialogue_lines.append(decorated_line)
			var request := {
				"lines": dialogue_lines,
				"interrupt": bool(params.get("interrupt", true)),
				"presentation_id": str(params.get("presentation_id", _dialogue_presentation_id)),
				"participants": params.get("participants", []),
				"presentation_options": params.get("presentation_options", params.get("options", {})),
			}
			# 剧情会话由导演持有；cue 不能替换成一个无人归还的外部会话。
			if not _dialogue_presentation_id.is_empty() and str(request["presentation_id"]) != _dialogue_presentation_id:
				return _failed("ui.dialogue：presentation_id 不属于当前剧情。")
			_dialogue_requesting = true
			var run_id := DialogueUI.show_lines(request)
			if not _accept_dialogue_run(run_id, bool(params.get("wait", false))):
				return _failed("ui.dialogue：底栏拒绝或被同步替换。")
			_bind_dialogue_carrier(DialogueUI, "dialogue", str(dialogue_lines[0].get("text", "")))
			return _done(Callable(self, "_restore_dialogue"))
	return _degraded("ui.%s 尚未接通（见 08 文档 §5.2 指令表）。" % action)


## 收口时收掉剧情摆在底栏上的那条文字。
## **只关自己摆的那条**：`run_id` 与当前在播的不一致 ⇒ 已被更新的消息替换（可能是别的系统
## 的播报），剧情不该去关别人的东西。本方法读的是**最近一次** ui cue 记下的 run_id，
## 因此同一场里连写多条 ui 提示也只有最后一条会在收口被关。
func _restore_dialogue() -> void:
	if is_instance_valid(_actor_dialogue_bark) and _actor_dialogue_bark.has_method("hide_now") and (_actor_dialogue_bark_sentence < 0 or (_actor_dialogue_bark.has_method("current_sentence_id") and int(_actor_dialogue_bark.call("current_sentence_id")) == _actor_dialogue_bark_sentence)):
		_actor_dialogue_bark.call("hide_now")
	_actor_dialogue_bark = null
	_actor_dialogue_bark_run = ""
	if _narrative_dialogue_run.is_empty():
		return
	var still_showing := DialogueUI.current_run_id() == _narrative_dialogue_run
	_narrative_dialogue_run = ""
	if still_showing:
		DialogueUI.close()
	_carrier_handle = {}


# -------------------------------------------------------------------------
# scene
# -------------------------------------------------------------------------

func _scene_instruction(action: String, params: Dictionary) -> Dictionary:
	match action:
		"door":
			return _scene_door(params)
		"light":
			return _scene_light(params)
		"opening_02_5_blackout":
			return _scene_opening_02_5_blackout(params)
		"spawn":
			return _scene_spawn(params)
		"spawn_item":
			return _scene_spawn_item(params)
		"despawn":
			return _scene_despawn(params)
	return _degraded("scene.%s 尚未接通（见 08 文档 §5.2 指令表）。" % action)


func _scene_door(params: Dictionary) -> Dictionary:
	var room := room_node(str(params.get("room_id", "")))
	if room == null:
		return _degraded("scene.door：房间『%s』不存在。" % str(params.get("room_id", "")))
	var opened := bool(params.get("open", true))
	var doors := _all_in_room(room, "set_open")
	if doors.is_empty():
		return _degraded("scene.door：房间『%s』里没有可控制的门。" % str(params.get("room_id", "")))
	var before: Array = []
	for door: Node in doors:
		before.append({"door": door, "opened": bool(door.get("opened"))})
		door.call("set_open", opened, false)
	return _done(Callable(self, "_restore_doors").bind({"doors": before}))


func _restore_doors(argument: Dictionary) -> void:
	for entry: Dictionary in (argument.get("doors", []) as Array):
		var door: Variant = entry.get("door")
		if door is Object and is_instance_valid(door):
			(door as Object).call("set_open", bool(entry.get("opened", false)), true)


## 房间灯光。缺省是**临时策略**：收口按占用清单强制归还（08 文档 §6.1）。
## `persist: true` = 这条是**世界状态变更**（如「开场把基地设成关灯，等玩家自己按开关」），
## 收口**不还原**。作者显式写才生效，缺省仍走强制归还 —— 免得把"演到一半就恢复"的效果吞掉。
func _scene_opening_02_5_blackout(params: Dictionary) -> Dictionary:
	var room_id := str(params.get("room_id", ""))
	if room_id != "facility":
		return _degraded(
			"scene.opening_02_5_blackout：只允许作用于 facility，收到『%s』。" % room_id
		)
	var dungeon := dungeon_node()
	if dungeon == null or not dungeon.has_method("apply_narrative_light_state"):
		return _degraded("scene.opening_02_5_blackout：地牢没有主线灯光状态接口。")
	if not bool(dungeon.call("apply_narrative_light_state", room_id, false)):
		return _degraded("scene.opening_02_5_blackout：99F 基地灯光状态更新失败。")
	return _ok()


func _scene_light(params: Dictionary) -> Dictionary:
	var room := room_node(str(params.get("room_id", "")))
	if room == null:
		return _degraded("scene.light：房间『%s』不存在。" % str(params.get("room_id", "")))
	var switch_node := _find_in_room(room, "set_light_on")
	if switch_node == null:
		return _degraded("scene.light：房间『%s』里没有灯开关。" % str(params.get("room_id", "")))
	# ⚠️ 开关没有 `light_on` 属性，只有 `is_light_on()` 方法（快照里才有同名字段）。
	# 早期写成 `get("light_on")` 会拿到 null，`bool(null)` 当场抛
	# 「Nonexistent 'bool' constructor」——该指令此前从未被真实剧本用过，属潜伏缺陷。
	var before := false
	if switch_node.has_method("is_light_on"):
		before = bool(switch_node.call("is_light_on"))
	switch_node.call("set_light_on", bool(params.get("on", true)))
	# `persist: true` = 这条是**世界状态变更**（如「开场把基地设成关灯，等玩家自己按开关」），
	# 收口**不还原**。作者显式写才生效，缺省仍走强制归还 —— 免得把"演到一半就恢复"的效果吞掉。
	if bool(params.get("persist", false)):
		return _ok()
	return _done(Callable(self, "_restore_light").bind({"node": switch_node, "on": before}))


func _restore_light(argument: Dictionary) -> void:
	var node: Variant = argument.get("node")
	if node is Object and is_instance_valid(node):
		(node as Object).call("set_light_on", bool(argument.get("on", false)))


## 剧情刷怪。**正门**开在 Dungeon3D 上（`narrative_spawn_enemies`），
## 因为敌人生成要接 6 个信号、上 `$ActiveEnemies`、写存活账 —— 那是地牢系统的私事。
## 这里只负责把「左边/右边」翻译成玩家的左右侧弧形站位。
func _scene_spawn(params: Dictionary) -> Dictionary:
	var dungeon := dungeon_node()
	if dungeon == null:
		return _degraded("scene.spawn：找不到地牢场景根。")
	if not dungeon.has_method("narrative_spawn_enemies"):
		return _degraded("scene.spawn：地牢没有开放剧情刷怪正门。")
	var room_id := str(params.get("room_id", ""))
	var kind := str(params.get("kind", "melee_chaser"))
	var count := int(params.get("count", 1))
	if count <= 0:
		return _failed("scene.spawn 的 count 必须 > 0。")
	var layout := _spawn_layout(params)
	if layout.is_empty():
		return _degraded(
			"scene.spawn：房间相对锚点『%s』解不出，本次刷怪跳过。" % str(params.get("point_room", ""))
		)
	var origin: Vector3 = layout["origin"]
	var axis: Vector3 = layout["axis"]
	var result: Variant = dungeon.call(
		"narrative_spawn_enemies", room_id, kind, count, origin, axis,
		float(params.get("spread", 1.5)), layout.get("stagger", Vector3.ZERO),
		{"spawn_key": str(params.get("spawn_key", "")), "stationary": bool(params.get("stationary", false)),
		"placement": str(params.get("placement", "")), "max_adjustment_m": float(params.get("max_adjustment_m", 12.0))}
	)
	if result is int and int(result) > 0:
		# 记下队列中心：相机枢轴 `pivot: "last_spawn"` 用它（作者不用写坐标）。
		if bool(params.get("camera_target", true)):
			_has_last_spawn = true
			_last_spawn_origin = dungeon.call("narrative_spawn_origin", str(params.get("spawn_key", "")), origin) if dungeon.has_method("narrative_spawn_origin") else origin
		# 刷新出来的怪是**已发生的效果**，收口时不回滚（08 文档 §6.4）：
		# 玩家看完这句就要自己动手清场，怪在这里消失才是 bug。
		return _ok()
	return _degraded(
		"scene.spawn：在『%s』生成 %s 失败（返回 %s）。" % [room_id, kind, str(result)]
	)


## 剧情刷怪的站位。返回 {"origin": 队列中心, "axis": 展开轴, "stagger": 交错向量}。
##
## 两种锚法：
##   · **房间相对**（`point_room` + `point_offset`）：队列钉在房间里的固定点。触发改成位置
##     触发后，玩家落点会在一个半径内浮动 ⇒ 玩家相对的站位跟着抖，要钉住就得用这种。
##   · 玩家相对（默认）：`origin = 玩家 + 右×distance + 前×forward_m`（老行为，逐值不变）。
##
## `axis`：队列沿哪个方向排开 —— `"forward"`（默认，沿玩家视线）/ `"x"`（东西）/ `"z"`（南北）。
## `stagger_m`：相邻两只沿**排列轴的垂直方向**交替错开，别站成一条笔直的队。
func _spawn_layout(params: Dictionary) -> Dictionary:
	var player := player_node()
	if player == null:
		return {}
	var forward := -player.global_basis.z
	forward.y = 0.0
	if forward.length_squared() <= 0.000001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var origin := Vector3.ZERO
	var anchor_room := str(params.get("point_room", ""))
	if params.has("point_anchor"):
		var anchor: Variant = scene_anchor(str(params["point_anchor"]))
		if not (anchor is Vector3):
			return {}
		origin = anchor
	elif not anchor_room.is_empty():
		var room := room_node(anchor_room)
		if room == null:
			return {}
		var offset := Vector3.ZERO
		var offset_raw: Variant = params.get("point_offset", null)
		if offset_raw is Array and (offset_raw as Array).size() == 3:
			offset = Vector3(
				float((offset_raw as Array)[0]),
				float((offset_raw as Array)[1]),
				float((offset_raw as Array)[2])
			)
		origin = room.to_global(offset)
	else:
		var side := str(params.get("side", "right"))
		var distance := float(params.get("distance", 3.6))
		var lateral := right if side == "right" else -right
		var forward_m := maxf(0.0, distance * 0.5)
		if params.get("forward_m", null) != null:
			forward_m = maxf(0.0, float(params.get("forward_m")))
		origin = player.global_position + lateral * distance + forward * forward_m
	var axis := forward
	match str(params.get("axis", "forward")):
		"x":
			axis = Vector3.RIGHT
		"z":
			axis = Vector3.BACK
	if axis.length_squared() <= 0.000001:
		axis = forward
	axis = axis.normalized()
	var stagger_axis := axis.cross(Vector3.UP).normalized()
	if stagger_axis.length_squared() <= 0.000001:
		stagger_axis = right
	# 队列沿 `axis` 展开（镜头转到侧面看过去时，这条队形在画面里是横排）。
	return {
		"origin": origin,
		"axis": axis,
		"stagger": stagger_axis * maxf(0.0, float(params.get("stagger_m", 0.0))),
	}



## 剧情**把物品刷到地面**（2026-09-23 新增，业主：「开场场地的枪要做在剧情里头，
## 刷一把枪出来，剧情编辑器需要能控制这个」）。
##
## 与 `scene.spawn`（刷怪）同族、共用同一套锚法；与 `grant.item`（直接进包）的区别是
## **它落在地上**，玩家要自己走过去捡。
##
## 参数：
##   · `item_id`（必填）—— 物品/武器的内容 id，由奖励服务解析（唯一真源）。
##   · `count`（默认 1）
##   · `bullet_module_id` / `forced_grade`（可选）—— 显式固定本次刷枪的弹种／品质；缺省仍由奖励服务抽取。
##   · `point_room` + `point_offset`（必填房间相对锚，见 `_item_anchor`）
##   · `spread`（默认 false）—— false 时**精确**落在锚点上。剧本若还要用
##     `actor.face` 的 `to_point_offset` 指着它，必须保持 false，否则会差约 0.70m。
func _scene_spawn_item(params: Dictionary) -> Dictionary:
	var dungeon := dungeon_node()
	if dungeon == null:
		return _degraded(
			"scene.spawn_item：找不到地牢场景根（current_scene 尚未就绪，或它不是带 room_entered 的场景）。"
		)
	if not dungeon.has_method("narrative_spawn_item"):
		var script_path := "?"
		var scene_script: Variant = dungeon.get_script()
		if scene_script is Script:
			script_path = (scene_script as Script).resource_path
		return _degraded(
			"scene.spawn_item：地牢脚本『%s』没有 narrative_spawn_item（脚本未刷新或版本过旧）。"
			% script_path
		)
	var item_id := str(params.get("item_id", params.get("id", "")))
	if item_id.is_empty():
		return _failed("scene.spawn_item 缺少 item_id。")
	var count := maxi(1, int(params.get("count", 1)))
	var anchor := _item_anchor(params)
	if anchor.is_empty():
		return _failed("scene.spawn_item 需要 point_room（地面物品必须挂进某个房间）。")
	var spawned: Variant = dungeon.call(
		"narrative_spawn_item", str(anchor["room_id"]), item_id, count,
		anchor["origin"] as Vector3, bool(params.get("spread", false)),
		str(params.get("spawn_key", "")), bool(params.get("auto_equip", false)),
		str(params.get("bullet_module_id", "")), str(params.get("forced_grade", ""))
	)
	if spawned is int and int(spawned) > 0:
		return _ok()
	return _degraded("scene.spawn_item：物品『%s』落地失败（房间或解析不可用）。" % item_id)


## 地面物品的落点锚。**必须有 `point_room`**：物品要被 add_child 进房间节点，
## 才能跟着房间一起流送 / 卸载（挂在场景根上会在离房后变成孤儿）。
## 位置复用 `_spawn_layout` 的房间相对分支，与刷怪同一套「房间原点 + point_offset」口径。
func _item_anchor(params: Dictionary) -> Dictionary:
	var room_id := str(params.get("point_room", ""))
	if room_id.is_empty():
		return {}
	var layout := _spawn_layout(params)
	if layout.is_empty():
		return {}
	return {"room_id": room_id, "origin": layout["origin"]}


## 撤掉本房剧情生成的怪（玩家真的不需要看见它们了时才用）。
func _scene_despawn(params: Dictionary) -> Dictionary:
	var dungeon := dungeon_node()
	if dungeon == null or not dungeon.has_method("narrative_despawn_enemies"):
		return _degraded("scene.despawn：地牢没有开放剧情撤怪正门。")
	var room_id := str(params.get("room_id", ""))
	var removed: Variant = dungeon.call("narrative_despawn_enemies", room_id)
	if removed is int:
		return _ok()
	return _degraded("scene.despawn：房间『%s』撤怪失败。" % room_id)


# -------------------------------------------------------------------------
# grant
# -------------------------------------------------------------------------

func _grant_instruction(action: String, params: Dictionary) -> Dictionary:
	match action:
		"flag":
			# 本局内存态标记，由导演持有；适配器只回报"这是本系统自建的"。
			return _ok()
		"item":
			var dungeon := dungeon_node()
			if dungeon == null or not dungeon.has_method("narrative_grant_item"):
				return _degraded("grant.item：当前场景没有开放奖励发放正门。")
			var item_id := str(params.get("item_id", params.get("id", "")))
			var count := maxi(1, int(params.get("count", 1)))
			var result: Variant = dungeon.call("narrative_grant_item", item_id, count)
			if result is Dictionary and bool((result as Dictionary).get("success", false)):
				return _ok()
			return _degraded("grant.item：物品『%s』发放失败（%s）。" % [item_id, str(result)])
		"unlock":
			return _degraded("grant.unlock 尚未接通：依赖具体解锁项（见 08 文档 §5.2）。")
	return _degraded("grant.%s 尚未接通（见 08 文档 §5.2 指令表）。" % action)
