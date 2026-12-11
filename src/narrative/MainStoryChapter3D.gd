class_name MainStoryChapter3D
extends Node
## 主线 3.1/3.2/3.3 的条件、领域命令与演员/锚点投影。
## 台词与时间轴仍由 NarrativeDirector3D + NarrativeScript3D 消费。

const BRIEFING_ID := "nar_main_031_green_briefing"
const BOSS_ID := "nar_main_032_monitor_audience"
const KEY_RETURN_CALL_ID := "nar_main_032_key_return_call"
const DEPOSIT_ID := "nar_main_033_key_install"
const KEY_RARE_EARTH := "mq_key_rare_earth"
const KEY_SCENE_PATH := "res://assets/art/props/main_story/runtime/rare_earth_key.tscn"

const NPC_ID := "npc_base99_green"
## 开场（99F 二楼醒来 → 98F 门厅）的表现控制器。只在 `setup()` 里建一次；
## 它与 3.1—3.3 共用同一个 `story.*` 指令入口，互不持有对方状态。
const PROLOGUE_SCRIPT = preload("res://src/narrative/MainStoryPrologue3D.gd")
const INTRO_ID := PROLOGUE_SCRIPT.INTRO_ID
const CALL_ID := PROLOGUE_SCRIPT.CALL_ID
const TALK_ID := PROLOGUE_SCRIPT.TALK_ID
const FAREWELL_ID := PROLOGUE_SCRIPT.FAREWELL_ID
const EAST_DOOR_ID := PROLOGUE_SCRIPT.EAST_DOOR_ID
const TRAP_ID := PROLOGUE_SCRIPT.TRAP_ID
const PROLOGUE_IDS := [INTRO_ID, CALL_ID, TALK_ID, FAREWELL_ID, TRAP_ID]
const BOOM_IDS := ["nar_tower_opening_02_3_aftershock", "nar_tower_opening_02_2_outside_boom"]
const BOSS_ROOM_ID := "boss"
const FACILITY_ROOM_ID := "facility"
const FACILITY_ID := "mission_operations"
const BASE_OPENING_GUIDE_ID := "nar_tower_opening_03_base_dark"
const BASE_DARK_ENTRY_CLEARANCE_M := 6.5
const BASE_BRIEFING_WALK_SPEED := 3.2
const BOSS_CONTROL_RETURN_SECONDS := 5.4

var _host: Node = null
var _activation_enemy: Node = null
var _activation_requested := false
var _control_held := false
var _extraction_started := false
var _key_return_call_succeeded := false
var _key_return_ready_committing := false
var _briefing_succeeded := false
var _deposit_succeeded := false
var _deposit_npc_started := false
var _diagnostics: Array[String] = []
var _briefing_npc_started := false
var _briefing_meet: Variant = null
var _briefing_switch: RoomLightSwitch3D
var _briefing_switch_stand: Variant = null
var _briefing_wait_for_lights := false
var _briefing_route: Array[Vector3] = []
var _move_target: Variant = null
var _move_anchor := ""
var _key_visual: Node3D = null
var _boss_camera_return_requested := false
var _boss_control_released := false
var _boss_waiting_for_walk := false
var _performance_fault := ""
var _player_meet_anchor: Variant = null


var _boss_test_only := false
## 类型写成 `Node` 而不是 `MainStoryPrologue3D`：本类在 `preload` 时就解析类型，
## 而全局类缓存在某些冷启动顺序下尚未注册（实测单脚本检查会报 "Could not find
## type MainStoryPrologue3D"）。它只需要 Node 接口（`setup` / `call_instruction` /
## `resolve_anchor` / `should_play_intro` / `play_intro`），用基类型不会丢能力。
var _prologue: Node = null
var _prologue_retry_at_msec := 0
var _prologue_light_stage := -1


func setup(host: Node, boss_test_only := false) -> void:
	_host = host
	_boss_test_only = boss_test_only
	set_process(host != null)
	var director := _director()
	if director != null:
		if _boss_test_only:
			return
		# 开场控制器必须在 arm 之前建好：它要按 host 的「新档开场」标记决定播不播，
		# 而那个标记由 `TowerDescent3D` 在出生落位时写。
		_install_prologue(host)
		director.call("arm", BOSS_ID)
		director.call("arm", KEY_RETURN_CALL_ID)
		director.call("arm", DEPOSIT_ID)
		var finished := Callable(self, "_on_narrative_finished")
		if director.has_signal("narrative_finished") and not director.is_connected("narrative_finished", finished):
			director.connect("narrative_finished", finished)


func _install_prologue(host: Node) -> void:
	if _prologue != null and is_instance_valid(_prologue):
		return
	_prologue = PROLOGUE_SCRIPT.new()
	if _prologue == null:
		push_error("[MainStoryChapter3D] 开场控制器实例化失败")
		return
	_prologue.name = "MainStoryPrologue3D"
	add_child(_prologue)
	_prologue.setup(host)


func get_opening_spawn_point() -> Variant:
	return _prologue.get_opening_spawn_point() if is_instance_valid(_prologue) else null


func can_stage_prologue_ambush() -> bool:
	return is_instance_valid(_prologue) and _completed(FAREWELL_ID) and not _completed(TRAP_ID) and _prologue.has_lobby_cast()


## 首把枪的强制择才不得卡在东门至门厅之间。旧档、无演员的降级房不受影响。
func is_opening_combat_handoff_pending() -> bool:
	if not is_instance_valid(_prologue) or not _completed(FAREWELL_ID) or _completed(TRAP_ID):
		return false
	var room_id := _current_room_id()
	return room_id == FACILITY_ROOM_ID or (room_id == PROLOGUE_SCRIPT.LOBBY_ROOM_ID and _prologue.has_lobby_cast())


func can_start_prologue(id: String) -> bool:
	if id not in PROLOGUE_IDS and id not in BOOM_IDS:
		return true
	if _boss_test_only or not is_instance_valid(_prologue) or not is_instance_valid(_host):
		return false
	if _host.has_method("is_main_story_gameplay_started") and not bool(_host.call("is_main_story_gameplay_started")):
		return false
	if id in BOOM_IDS:
		return _completed(FAREWELL_ID)
	if _completed(id) or _is_modal_or_unavailable():
		return false
	var index := PROLOGUE_IDS.find(id)
	if index == 0:
		return _host.has_method("is_new_game_opening_run") and bool(_host.call("is_new_game_opening_run")) \
			and _is_player_in_facility()
	if not _completed(PROLOGUE_IDS[index - 1]):
		return false
	if id == TALK_ID:
		var player := _player() as Player3D
		# P3 的脚点触发还需实体落地，避免下坡途中开始向绿苔转弯。
		if player == null or not player.is_on_floor():
			return false
	if id == TRAP_ID:
		var room := _main_story_room(PROLOGUE_SCRIPT.LOBBY_ROOM_ID) as DungeonRoom3D
		var player := _player()
		return _current_room_id() == PROLOGUE_SCRIPT.LOBBY_ROOM_ID and room != null and player != null \
			and room.contains_world_position(player.global_position) and _prologue.has_lobby_cast()
	return _is_player_in_facility() and _current_room_id() == FACILITY_ROOM_ID


## P4.1 开门段能否起播：P4 已完成、本段与 P5 都还没完成、门就在玩家面前。
func can_stage_east_door() -> bool:
	if not is_instance_valid(_prologue) or not is_instance_valid(_host):
		return false
	if _boss_test_only or _is_modal_or_unavailable():
		return false
	if not _completed(FAREWELL_ID) or _completed(EAST_DOOR_ID) or _completed(TRAP_ID):
		return false
	if _host.has_method("is_main_story_gameplay_started") and not bool(_host.call("is_main_story_gameplay_started")):
		return false
	if not _is_player_in_facility() or _current_room_id() != FACILITY_ROOM_ID:
		return false
	return _prologue.can_stage_east_door_open()


## 由门交互转发进来。返回 true = 本段接管了这次按 E，门交给时间轴打开。
func begin_east_door_open() -> bool:
	if not can_stage_east_door():
		return false
	return _prologue.begin_east_door_open()


## 黑幕所有权移交（见 `MainStoryPrologue3D.adopt_opening_veil`）。
func adopt_opening_veil(layer: CanvasLayer) -> bool:
	return is_instance_valid(_prologue) and bool(_prologue.adopt_opening_veil(layer))


func drop_opening_veil() -> void:
	if is_instance_valid(_prologue):
		_prologue.drop_opening_veil()


func preload_opening_movie() -> void:
	if is_instance_valid(_prologue):
		_prologue.preload_opening_movie()


func opening_movie_preload_progress() -> float:
	return _prologue.opening_movie_preload_progress() if is_instance_valid(_prologue) else 1.0


func arm_opening_veil_guard() -> void:
	if is_instance_valid(_prologue):
		_prologue.arm_veil_guard()


func _sync_prologue_lighting() -> void:
	var in_base := _is_player_in_facility()
	var new_opening := _host.has_method("is_new_game_opening_run") and bool(_host.call("is_new_game_opening_run"))
	var stage := -1
	if in_base and not _completed(TALK_ID):
		if _completed(CALL_ID):
			stage = 2
		elif new_opening or _completed(INTRO_ID):
			stage = 1
	if stage != _prologue_light_stage:
		_prologue_light_stage = stage
		_prologue.apply_opening_light_stage(stage)


func _process(_delta: float) -> void:
	if _host == null or not is_instance_valid(_host):
		return
	_sync_activation_control()
	if _activation_requested and _boss_is_lost():
		var director := _director()
		if director != null and bool(director.call("is_playing")) and str(director.call("active_id")) == BOSS_ID:
			director.call("abort", "main_story_boss_lost")
		return
	var director := _director()
	if director == null:
		return
	if bool(director.call("is_playing")):
		if str(director.call("active_id")) == TRAP_ID and is_instance_valid(_prologue):
			_prologue.tick_ambush(_delta)
		return
	if _is_modal_or_unavailable():
		return
	if _boss_test_only:
		if _is_boss_ready():
			director.call("play", BOSS_ID, {"priority": 30})
		return
	if is_instance_valid(_prologue):
		_sync_prologue_lighting()
		if Time.get_ticks_msec() >= _prologue_retry_at_msec:
			if _prologue.should_play_intro() and can_start_prologue(INTRO_ID):
				_prologue_retry_at_msec = Time.get_ticks_msec() + 1200
				_prologue.play_intro()
				return
			# A room event may be refused while a boom is still playing. Only retry inside the room.
			if not _completed(TRAP_ID) and can_start_prologue(TRAP_ID):
				_prologue_retry_at_msec = Time.get_ticks_msec() + 1200
				if bool(director.call("play", TRAP_ID, {"priority": 34})):
					return
	if _is_boss_ready():
		director.call("play", BOSS_ID, {"priority": 30})
		return
	if _is_key_return_ready_commit_pending():
		_commit_key_return_ready()
		return
	if _is_key_return_call_ready():
		if bool(director.call("play", KEY_RETURN_CALL_ID, {"priority": 30})):
			_key_return_call_succeeded = false
		return
	if _is_deposit_ready():
		if bool(director.call("play", DEPOSIT_ID, {"priority": 30})):
			_deposit_succeeded = false


func resolve_actor(actor_id: String) -> Node3D:
	match actor_id:
		"player", "":
			return _player()
		NPC_ID:
			return _npc()
		"boss":
			return _boss()
	return null


func resolve_anchor(anchor_id: String) -> Variant:
	if _host == null or not is_instance_valid(_host):
		return null
	# 开场锚点（面罩机位、开场枪位、98F 门厅机位）由开场控制器算 ——
	# 它们依赖二楼美术层的实时变换，写在本类里会让 3.1—3.3 也跟着背这套坐标。
	if _prologue != null and is_instance_valid(_prologue):
		var prologue_anchor: Variant = _prologue.resolve_anchor(anchor_id)
		if prologue_anchor != null:
			return prologue_anchor
	if anchor_id == "platform_takeover" and _host.has_method("get_platform_takeover_anchor"):
		return _host.call("get_platform_takeover_anchor")
	if anchor_id in ["boss_frame", "boss_room_frame", "player_frame"]:
		var boss := _boss()
		var player := _player()
		if anchor_id == "boss_frame":
			return {"position": boss.global_position, "basis": boss.global_basis} if boss != null else null
		if anchor_id == "player_frame":
			return {"position": player.global_position, "basis": player.global_basis} if player != null else null
		var boss_room := _main_story_room(BOSS_ROOM_ID)
		if boss_room != null:
			return {"position": boss_room.global_position, "basis": boss_room.global_basis}
		return null
	if anchor_id == "briefing_room_frame":
		var base_room := _main_story_room(FACILITY_ROOM_ID)
		if base_room != null:
			return {"position": base_room.global_position, "basis": base_room.global_basis}
	if anchor_id == "briefing_switch" and is_instance_valid(_briefing_switch):
		return _briefing_switch.get_interaction_dot_anchor()
	if anchor_id == "briefing_finish" and _host.has_method("get_facility_spawn_point"):
		# 收尾沿基地中央主通道走近终端；不把玩法镜头还到贴墙吊灯下方。
		return _host.call("get_facility_spawn_point")
	if anchor_id in ["boss_listening", "boss_ramp_top"]:
		var room := _main_story_room(BOSS_ROOM_ID)
		if room != null:
			return room.to_global(Vector3(0.0, 0.08, -14.0) if anchor_id == "boss_listening" else Vector3(0.0, 12.08, 40.0))
	if anchor_id == "boss_duo":
		var player := _player()
		var boss := _boss()
		if player != null and boss != null:
			return (player.global_position + boss.global_position) * 0.5 + Vector3.UP * 1.4
	if anchor_id == "player_front" and _player_meet_anchor is Vector3:
		return _player_meet_anchor
	if anchor_id == "npc_tracking":
		var npc := _npc()
		return npc.global_position + Vector3.UP * 1.7 if npc != null else null
	if anchor_id == "duo_dialogue":
		var player := _player()
		var npc := _npc()
		if player != null and npc != null:
			return (player.global_position + npc.global_position) * 0.5 + Vector3.UP * 1.7
	if anchor_id == "duo":
		var player := _player()
		var npc := _npc()
		if player != null and npc != null:
			return (player.global_position + npc.global_position) * 0.5 + Vector3.UP * 0.9
	if anchor_id == "pedestal_dialogue":
		var npc := _npc()
		var pedestal := _pedestal()
		if npc != null and pedestal != null:
			var slot: Vector3 = pedestal.call("get_anchor", "key_slot_rare_earth")
			return (npc.global_position + slot) * 0.5 + Vector3.UP * 1.4
	if anchor_id in ["pedestal_stand", "key_slot_rare_earth", "pedestal_focus"]:
		var pedestal := _pedestal()
		if pedestal != null:
			return pedestal.call("get_anchor", anchor_id)
	if _host.has_method("resolve_main_story_anchor"):
		var host_anchor: Variant = _host.call("resolve_main_story_anchor", anchor_id)
		if host_anchor is Vector3:
			return host_anchor
	if anchor_id == "player_front":
		var player := _player()
		if player != null:
			return player.global_position - player.global_basis.z.normalized() * 1.25
	if anchor_id == "npc_front":
		var npc := _npc()
		if npc != null:
			return npc.global_position - npc.global_basis.z.normalized() * 1.0
	if anchor_id == "facility":
		var room := _main_story_room(FACILITY_ROOM_ID)
		return room.global_position if room != null else null
	if anchor_id == "boss":
		var boss := _boss()
		return boss.global_position if boss != null else null
	var facility := _main_story_facility(FACILITY_ID)
	if facility == null:
		return null
	if facility.has_method("get_hologram_anchor") and anchor_id in [FACILITY_ID, "operations", "mission_operations"]:
		return facility.call("get_hologram_anchor")
	if facility.has_method("get_narrative_anchor"):
		var facility_anchor: Variant = facility.call("get_narrative_anchor", anchor_id)
		if facility_anchor is Vector3:
			return facility_anchor
	if facility.has_method("resolve_narrative_anchor"):
		var resolved: Variant = facility.call("resolve_narrative_anchor", anchor_id)
		if resolved is Vector3:
			return resolved
	if anchor_id in [FACILITY_ID, "operations", "mission_operations"]:
		return facility.global_position
	return null


func configure_enemy(enemy: Node) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if enemy.has_method("set_story_activation_hold"):
		enemy.call("set_story_activation_hold", true)


func on_key_claimed() -> void:
	var snapshot := _main_story_snapshot()
	if not _key_is_acquired(snapshot):
		return
	_extraction_started = false
	_key_return_call_succeeded = false


func _on_narrative_finished(narrative_id: String, reason: String) -> void:
	if narrative_id in PROLOGUE_IDS and is_instance_valid(_prologue):
		var committed := _completed(narrative_id)
		_prologue.finish_stage(narrative_id, committed)
		_prologue_light_stage = -2
		# 完成/中止一律立即按持久历史恢复灯光与等待站位，不能再等模态空闲。
		_sync_prologue_lighting()
		if narrative_id == INTRO_ID and committed and is_instance_valid(_host) and _host.has_method("complete_new_game_opening"):
			_host.call("complete_new_game_opening")
		return
	if narrative_id != KEY_RETURN_CALL_ID or reason not in ["duration", "flow.end"]:
		return
	if BaseManager == null or not BaseManager.has_narrative_completed(KEY_RETURN_CALL_ID):
		return
	if not _key_return_call_succeeded:
		return
	if _host == null or not _host.has_method("commit_main_story_beacon_ready"):
		return
	_key_return_ready_committing = true
	var committed: Variant = _host.call("commit_main_story_beacon_ready")
	_key_return_ready_committing = false
	if committed is Dictionary and bool((committed as Dictionary).get("success", false)):
		_key_return_call_succeeded = true


func _commit_key_return_ready() -> Dictionary:
	if _host == null or not _host.has_method("commit_main_story_beacon_ready"):
		return _failed("安全信标待办保存接口不可用。")
	var result: Variant = _host.call("commit_main_story_beacon_ready")
	if result is Dictionary and bool((result as Dictionary).get("success", false)):
		_key_return_call_succeeded = true
		return _ok()
	return _failed("安全信标待办保存失败，保留通讯待办以便重试。")


func claim_main_story_key(source: Dictionary, checkpoint: Dictionary = {}) -> Dictionary:
	var base := _root_service("BaseManager")
	if base == null or not base.has_method("claim_main_story_key"):
		return _failed("BaseManager.claim_main_story_key 不可用。")
	var result: Variant = base.call("claim_main_story_key", KEY_RARE_EARTH, source, checkpoint)
	if not result is Dictionary:
		return _failed("主线钥匙领取返回值不是 Dictionary。")
	var output: Dictionary = result as Dictionary
	if bool(output.get("success", false)):
		on_key_claimed()
	return output


func call_instruction(action: String, params: Dictionary) -> Dictionary:
	if _boss_test_only and not (action.begins_with("boss.") or action.begins_with("platform.")):
		return _failed("测试关卡仅允许首领演出指令。")
	# 开场指令独立成域：`prologue.*` 全部转给开场控制器，
	# 3.1—3.3 的 `briefing./boss./key.` 一个都不经过它。
	if action.begins_with("prologue."):
		if _prologue == null or not is_instance_valid(_prologue):
			return _degraded("story.prologue：开场控制器不可用。")
		return _prologue.call_instruction(action.trim_prefix("prologue."), params)
	if action.begins_with("platform.") and _host != null and _host.has_method("play_platform_takeover_cue"):
		if bool(_host.call("play_platform_takeover_cue", action.trim_prefix("platform."), params)):
			return _ok()
		return _failed("武装平台接管指令无法执行。")
	match action:
		"briefing.prepare":
			return _prepare_briefing()
		"briefing.dark_meet":
			return _move_briefing_npc(_briefing_meet)
		"briefing.flashlight":
			var green := _npc() as NpcCharacter3D
			if green == null:
				return _failed("3.1 缺少手电演员。")
			green.set_scripted_flashlight(bool(params.get("enabled", true)))
			return _ok()
		"briefing.walk_switch":
			return _move_briefing_npc(_briefing_switch_stand)
		"briefing.press_switch":
			var green := _npc() as NpcCharacter3D
			if green == null or not is_instance_valid(_briefing_switch):
				return _failed("3.1 缺少真实灯开关。")
			_face_briefing_npc(_briefing_switch.global_position)
			green.scripted_gesture("press_switch")
			return _ok()
		"briefing.light_up":
			if not is_instance_valid(_briefing_switch):
				return _failed("3.1 缺少真实灯开关。")
			var green := _npc() as NpcCharacter3D
			if green != null:
				green.scripted_gesture("")
			if not _facility_light_is_on() and not _briefing_switch.toggle_light():
				return _failed("3.1 绿苔未能启动基地灯。")
			return _ok()
		"briefing.wait_for_lights":
			_briefing_wait_for_lights = true
			return _ok()
		"briefing.approach":
			return _move_briefing_npc(_briefing_meet)
		"briefing.face_player":
			var player := _player()
			if player == null:
				return _failed("3.1 缺少主角。")
			_face_briefing_npc(player.global_position)
			return _ok()
		"briefing.point_operations":
			return _briefing_point_operations()
		"briefing.complete":
			_briefing_succeeded = true
			_release_briefing()
			return _ok()
		"boss.hold":
			var boss := _boss()
			if boss == null:
				return _failed("数据库首领不可用，3.2 中止。")
			_activation_enemy = boss
			_activation_requested = false
			_boss_camera_return_requested = false
			_boss_control_released = false
			_boss_waiting_for_walk = false
			configure_enemy(boss)
			return _done(Callable(self, "_release_boss_hold"))
		"boss.wait_for_walk":
			# 冻结剧情时间，不冻结玩家物理；步行停止后才开始计算聚焦前的停顿。
			if _player() == null:
				return _failed("下坡演员不可用。")
			_boss_waiting_for_walk = true
			return _ok()
		"boss.activate":
			return _request_boss_activation()
		"boss.control_hold":
			return _set_control_hold(bool(params.get("held", true)))
		"boss.release_control":
			if not should_return_boss_control():
				return _failed("首领真实激活尚未达到5.4秒，拒绝提前解锁。")
			_release_control()
			_boss_control_released = true
			return _ok()
		"key.claim":
			var claim := claim_main_story_key(
				params.get("source", {}) as Dictionary,
				params.get("checkpoint", {}) as Dictionary
			)
			return _domain_result(claim, "稀土钥匙领取失败。")
		"key_return.complete":
			_key_return_call_succeeded = true
			return _ok()
		"deposit.prepare":
			return _prepare_deposit()
		"deposit.move_to_player":
			return _move_npc_to("player_front")
		"deposit.move_to_slot":
			return _move_npc_to("pedestal_stand")
		"deposit.key_present":
			return _key_action("present", {})
		"deposit.key_handoff":
			return _key_action("handoff", {})
		"deposit.key_insert":
			var slot: Variant = resolve_anchor("key_slot_rare_earth")
			if not slot is Vector3 or not _npc_at_anchor("pedestal_stand"):
				return _failed("绿苔未到台座站位或缺少插槽，拒绝插入。")
			var pedestal := _pedestal()
			var insert := {"slot": slot, "basis": pedestal.global_basis}
			# 嵌件是 20° 斜孔：钥匙沿着孔轴插进去，而不是垂直砸进台面。
			if pedestal.has_method("get_insert_params"):
				var insert_params: Variant = pedestal.call("get_insert_params")
				if insert_params is Dictionary:
					insert.merge(insert_params as Dictionary, true)
			return _key_action("insert", insert)
		"deposit.gesture":
			return _npc_gesture(str(params.get("name", "present")))
		"deposit.commit":
			return _commit_deposit()
		"deposit.release":
			return _release_deposit()
		"deposit.complete":
			if not _deposit_succeeded:
				return _failed("主线钥匙安装尚未成功，拒绝完成 3.3。")
			return _ok()
	return _degraded("主线指令『%s』未接通。" % action)


func get_snapshot() -> Dictionary:
	var activation := _activation_snapshot()
	return {
		"briefing_id": BRIEFING_ID,
		"boss_id": BOSS_ID,
		"deposit_id": DEPOSIT_ID,
		"key_id": KEY_RARE_EARTH,
		"briefing_succeeded": _briefing_succeeded,
		"key_return_call_succeeded": _key_return_call_succeeded,
		"activation_requested": _activation_requested,
		"activation_enemy_valid": _activation_enemy != null and is_instance_valid(_activation_enemy),
		"activation": activation,
		"control_held": _control_held,
		"extraction_started": _extraction_started,
		"deposit_succeeded": _deposit_succeeded,
		"diagnostics": _diagnostics.duplicate(),
		"move_anchor": _move_anchor,
		"move_target": _move_target,
		"performance_fault": _performance_fault,
		"key_visual": _key_visual.call("get_snapshot") if is_instance_valid(_key_visual) else {},
		"boss_camera_return_requested": _boss_camera_return_requested,
		"boss_control_released": _boss_control_released,
	}


func should_end_narrative(narrative_id: String) -> bool:
	if narrative_id in PROLOGUE_IDS:
		return is_instance_valid(_prologue) and _prologue.can_finish_stage(narrative_id)
	# P4.1 刻意**不进** `PROLOGUE_IDS`：那段是顺序链上的第 5 段，插进去会让
	# 「旧档已完成 P4、未完成 P5」的玩家因为缺 P4.1 历史而永远播不出 P5。
	# 它只在自己的门交互里起播，这里单独给一条完成判据。
	if narrative_id == EAST_DOOR_ID:
		return is_instance_valid(_prologue) and _prologue.can_finish_stage(narrative_id)
	match narrative_id:
		BRIEFING_ID:
			return _briefing_succeeded
		KEY_RETURN_CALL_ID:
			return _key_return_call_succeeded
		BOSS_ID:
			return _activation_requested and _activation_is_complete()
		DEPOSIT_ID:
			return _deposit_succeeded
	return true


func can_commit_narrative(narrative_id: String, reason: String) -> bool:
	if _boss_test_only:
		return false
	if narrative_id in PROLOGUE_IDS:
		return reason in ["flow.end", "duration"] and should_end_narrative(narrative_id)
	match narrative_id:
		BRIEFING_ID:
			return _briefing_succeeded
		KEY_RETURN_CALL_ID:
			return _key_return_call_succeeded
		BOSS_ID:
			return _activation_is_complete()
		DEPOSIT_ID:
			return _deposit_succeeded
	return true


func _prepare_briefing() -> Dictionary:
	var npc := _npc()
	if npc == null or not npc.has_method("begin_scripted_appearance"):
		return _failed("绿苔 NPC 或脚本接管接口不可用，3.1 中止。")
	var base := _root_service("BaseManager")
	if base != null and base.has_method("accept_main_story"):
		var accepted: Variant = base.call("accept_main_story")
		if accepted is Dictionary and not bool((accepted as Dictionary).get("success", false)):
			return _failed("主线接纳失败，3.1 中止。")
		if accepted is bool and not bool(accepted):
			return _failed("主线接纳失败，3.1 中止。")
	var player := _player()
	var room := _main_story_room(FACILITY_ROOM_ID) as DungeonRoom3D
	if player == null or room == null:
		return _failed("3.1 缺少主角或基地场景。")
	_briefing_succeeded = false
	_briefing_meet = _resolve_meet_position(player, npc)
	if not _briefing_meet is Vector3:
		return _failed("3.1 玩家附近没有可会合站位。")
	var side := "east" if room.to_local(player.global_position).x >= 0.0 else "west"
	_briefing_switch = room.get_narrative_light_switch(side)
	if is_instance_valid(_briefing_switch):
		# 开关 local -Z 朝室内，NPC 停在面板前而不是进墙。
		var stand := _briefing_switch.to_global(Vector3(0.0, 0.0, -0.9))
		stand.y = room.global_position.y
		_briefing_switch_stand = stand
	npc.call("begin_scripted_appearance", npc.global_position, player.global_position)
	_briefing_npc_started = true
	return _done(Callable(self, "_release_briefing"))


func _move_briefing_npc(target: Variant) -> Dictionary:
	var green := _npc() as NpcCharacter3D
	var room := _main_story_room(FACILITY_ROOM_ID) as DungeonRoom3D
	if green == null or room == null or not target is Vector3:
		return _failed("3.1 缺少绿苔移动目标。")
	# 绿苔的基地演出站位由固定墙边锚点提供；这里沿现有基地地面直线走位，
	# 不把通用刷怪可达性网格当成剧情导航。该网格可能因陈设清单尚未完成而拒绝
	# 一条视觉上可走的演出线，导致摸黑分支在台词后直接中止。
	_briefing_route.clear()
	green.clear_scripted_facing()
	_move_anchor = "briefing_route"
	if not green.scripted_move_to(target as Vector3, BASE_BRIEFING_WALK_SPEED):
		return _failed("3.1 绿苔拒绝脚本移动。")
	_move_target = target
	return _ok()


func _step_briefing_route_started(green: NpcCharacter3D) -> bool:
	var next: Vector3 = _briefing_route.pop_front()
	if not green.scripted_move_to(next, BASE_BRIEFING_WALK_SPEED):
		return false
	_move_target = next
	return true


func _face_briefing_npc(point: Vector3) -> void:
	var green := _npc() as NpcCharacter3D
	if green == null:
		return
	var heading := point - green.global_position
	if Vector2(heading.x, heading.z).length_squared() > 0.001:
		green.set_scripted_facing(atan2(-heading.x, -heading.z))


func _briefing_point_operations() -> Dictionary:
	var anchor: Variant = resolve_anchor(FACILITY_ID)
	if not anchor is Vector3:
		return _failed("情报室 mission_operations 没有稳定锚点，3.1 中止。")
	var npc := _npc()
	if npc != null and npc.has_method("scripted_gesture"):
		npc.call("scripted_gesture", "point")
	return _ok()


func _release_boss_hold() -> void:
	_boss_waiting_for_walk = false
	_activation_requested = false
	if _activation_enemy != null and is_instance_valid(_activation_enemy) and _activation_enemy.has_method("set_story_activation_hold"):
		_activation_enemy.call("set_story_activation_hold", false)


func _request_boss_activation() -> Dictionary:
	var boss := _boss()
	if boss == null:
		return _failed("数据库首领不可用，无法激活。")
	if not boss.has_method("request_story_activation"):
		return _failed("数据库首领缺少 request_story_activation()，不写 3.2 历史。")
	configure_enemy(boss)
	var requested: Variant = boss.call("request_story_activation")
	if requested is Dictionary:
		if not bool((requested as Dictionary).get("started", false)) and not bool((requested as Dictionary).get("success", false)):
			return _failed("数据库首领拒绝主线激活。")
	elif requested is bool and not bool(requested):
		return _failed("数据库首领拒绝主线激活。")
	_activation_enemy = boss
	_activation_requested = true
	return _ok()


func _set_control_hold(held: bool) -> Dictionary:
	if _host == null or not _host.has_method("set_scripted_input_hold"):
		return _failed("主线控制锁缺少 set_scripted_input_hold()。")
	_host.call("set_scripted_input_hold", held, true)
	_control_held = held
	return _done(Callable(self, "_release_control")) if held else _ok()


func _release_control() -> void:
	if _host != null and is_instance_valid(_host) and _host.has_method("set_scripted_input_hold"):
		_host.call("set_scripted_input_hold", false, true)
	_control_held = false


func _prepare_deposit() -> Dictionary:
	var npc := _npc()
	var player := _player()
	if npc == null or player == null or not npc.has_method("begin_scripted_appearance"):
		return _failed("3.3 真实演员或接管接口不可用。")
	if not resolve_anchor("pedestal_stand") is Vector3 or not resolve_anchor("key_slot_rare_earth") is Vector3:
		return _failed("3.3 缺少台座站位或插入点。")
	_cleanup_deposit()
	_player_meet_anchor = _resolve_meet_position(player, npc)
	if not _player_meet_anchor is Vector3:
		return _failed("玩家附近没有可交接的安全站位。")
	_deposit_succeeded = false
	_performance_fault = ""
	var scene := load(KEY_SCENE_PATH) as PackedScene
	if scene == null:
		return _failed("3.3 稀土钥匙实体资源不可用。")
	_key_visual = scene.instantiate() as Node3D
	add_child(_key_visual)
	_key_visual.call("setup_performance", player, npc)
	npc.call("begin_scripted_appearance", npc.global_position, player.global_position)
	_deposit_npc_started = true
	return _done(Callable(self, "_cleanup_deposit"))


func _move_npc_to(anchor_id: String) -> Dictionary:
	var npc := _npc()
	var point: Variant = resolve_anchor(anchor_id)
	if npc == null or not point is Vector3:
		return _failed("绿苔移动目标锚点『%s』不可用，3.3 中止。" % anchor_id)
	if not npc.has_method("scripted_move_to"):
		return _failed("绿苔缺少 scripted_move_to()，3.3 中止。")
	if npc.has_method("clear_scripted_facing"):
		npc.call("clear_scripted_facing")
	if not bool(npc.call("scripted_move_to", point as Vector3, 3.2)):
		return _failed("绿苔拒绝脚本化移动，3.3 中止。")
	_move_target = point
	_move_anchor = anchor_id
	return _ok()


func _npc_gesture(name: String) -> Dictionary:
	var npc := _npc()
	if npc == null or not npc.has_method("scripted_gesture"):
		return _failed("绿苔缺少 scripted_gesture()，3.3 中止。")
	if not bool(npc.call("scripted_gesture", name)):
		return _failed("绿苔手势『%s』不可用，3.3 中止。" % name)
	return _ok()


func _commit_deposit() -> Dictionary:
	if not _npc_at_anchor("pedestal_stand") or _key_visual == null or not bool(_key_visual.call("is_insertion_complete")):
		return _failed("绿苔或钥匙尚未到插入接触点，拒绝安装事务。")
	var base := _root_service("BaseManager")
	if base == null or not base.has_method("deposit_main_story_key"):
		return _failed("BaseManager.deposit_main_story_key 不可用，3.3 中止。")
	var result: Variant = base.call("deposit_main_story_key", KEY_RARE_EARTH)
	if not result is Dictionary:
		return _failed("钥匙安装返回值不是 Dictionary，3.3 中止。")
	var output := result as Dictionary
	if not bool(output.get("success", false)):
		return _failed("钥匙安装未提交成功：%s" % str(output.get("reason", "unknown")))
	_deposit_succeeded = true
	var pedestal := _pedestal()
	if pedestal != null:
		pedestal.call("apply_main_story_key_visual", KEY_RARE_EARTH)
	_key_visual.hide()
	return _ok()


func _release_deposit() -> Dictionary:
	_cleanup_deposit()
	return _ok()


func _release_briefing() -> void:
	var npc := _npc()
	if _briefing_npc_started and npc != null and npc.has_method("end_scripted_appearance"):
		npc.call("end_scripted_appearance")
	_briefing_npc_started = false
	_briefing_meet = null
	_briefing_switch = null
	_briefing_switch_stand = null
	_briefing_wait_for_lights = false
	_briefing_route.clear()
	if _move_anchor == "briefing_route":
		_move_target = null
		_move_anchor = ""


func _resolve_meet_position(player: Node3D, npc: Node3D) -> Variant:
	var toward := npc.global_position - player.global_position
	toward.y = 0.0
	if toward.length_squared() < 0.001:
		toward = -player.global_basis.z
	var room := _main_story_room(FACILITY_ROOM_ID)
	for angle in [0.0, 0.5, -0.5, 1.0, -1.0, 1.57, -1.57, 3.14]:
		var point := player.global_position + toward.normalized().rotated(Vector3.UP, float(angle)) * 1.1
		point.y = npc.global_position.y
		if room != null and room.has_method("is_narrative_floor_position_valid"):
			if not bool(room.call("is_narrative_floor_position_valid", point)):
				continue
		return point
	return null


func _cleanup_deposit() -> void:
	_player_meet_anchor = null
	_move_target = null
	_move_anchor = ""
	if is_instance_valid(_key_visual):
		_key_visual.call("cleanup_performance")
		_key_visual.queue_free()
	_key_visual = null
	var npc := _npc()
	if _deposit_npc_started and npc != null and npc.has_method("end_scripted_appearance"):
		npc.call("end_scripted_appearance")
	_deposit_npc_started = false


func _key_action(action: String, params: Dictionary) -> Dictionary:
	if not is_instance_valid(_key_visual):
		return _failed("3.3 临时钥匙已丢失。")
	if action == "present" and not _npc_at_anchor("player_front"):
		return _failed("绿苔未到玩家身前，拒绝空交接。")
	if not bool(_key_visual.call("perform", action, params)):
		return _failed("钥匙动作『%s』缺少真实手部挂点或前置状态。" % action)
	return _ok()


func _npc_at_anchor(anchor_id: String) -> bool:
	var npc := _npc()
	var point: Variant = resolve_anchor(anchor_id)
	if npc == null or not point is Vector3:
		return false
	var offset: Vector3 = npc.global_position - (point as Vector3)
	offset.y = 0.0
	return offset.length() <= 0.24


## 导演在 tick 镜头之后、推进时间和每条 cue 派发之后都查询。
## 这里只判定；移动、手部动画、钥匙轨迹由各实体表现脚本负责。
func should_advance_narrative() -> bool:
	var director := _director()
	if director != null and is_instance_valid(_prologue) and str(director.call("active_id")) in PROLOGUE_IDS:
		return _prologue.can_advance_stage()
	if director != null and str(director.call("active_id")) == PlatformSentinelEncounter3D.TAKEOVER and is_instance_valid(_host) and _host.has_method("can_advance_platform_takeover"):
		return bool(_host.call("can_advance_platform_takeover"))
	if director != null and str(director.call("active_id")) == BRIEFING_ID:
		var walking_player := _player()
		if _briefing_npc_started and (_npc() == null or walking_player == null):
			_abort_performance("3.1 演员丢失")
			return false
		if _briefing_wait_for_lights:
			var room := _main_story_room(FACILITY_ROOM_ID) as DungeonRoom3D
			if room == null or not BaseManager.is_base_power_on():
				_abort_performance("3.1 基地灯失去供电")
				return false
			if room.is_room_light_starting() or not _facility_light_is_on():
				return false
			_briefing_wait_for_lights = false
		if walking_player != null and float(walking_player.get("_narrative_walk_remaining")) > 0.0:
			return false
	if _deposit_npc_started and (_npc() == null or _player() == null or _pedestal() == null or not is_instance_valid(_key_visual)):
		_abort_performance("安装演出中演员、设施或钥匙丢失")
		return false
	if director != null and str(director.call("active_id")) == BOSS_ID:
		if _boss_waiting_for_walk:
			var walking_player := _player()
			if walking_player == null:
				_abort_performance("下坡演员丢失")
				return false
			if float(walking_player.get("_narrative_walk_remaining")) > 0.0:
				return false
			_boss_waiting_for_walk = false
		if _activation_requested:
			return _activation_is_complete()
	if _move_target is Vector3:
		var npc := _npc()
		if npc == null:
			_abort_performance("移动中绿苔丢失")
			return false
		var offset: Vector3 = npc.global_position - (_move_target as Vector3)
		offset.y = 0.0
		var snapshot: Dictionary = npc.call("get_snapshot")
		if bool(snapshot.get("scripted_moving", snapshot.get("moving", false))) or offset.length() > 0.24:
			return false
		if _move_anchor == "briefing_route" and not _briefing_route.is_empty():
			if not _step_briefing_route_started(npc as NpcCharacter3D):
				_abort_performance("3.1 绿苔拒绝下一段路线")
			return false
		_move_target = null
		_move_anchor = ""
	if is_instance_valid(_key_visual) and bool(_key_visual.call("is_busy")):
		return false
	return true


func _abort_performance(reason: String) -> void:
	_performance_fault = reason
	_diagnostics.append(reason)
	var director := _director()
	if director != null:
		director.call_deferred("abort", "main_story_performance:" + reason)


func _pedestal() -> Node3D:
	if _host != null and _host.has_method("get_main_story_pedestal"):
		var node: Variant = _host.call("get_main_story_pedestal")
		if node is Node3D and is_instance_valid(node):
			return node as Node3D
	var facility := _main_story_facility(FACILITY_ID)
	if facility != null:
		for child in facility.get_children():
			if child.has_method("get_anchor") and child.has_method("apply_main_story_key_visual"):
				return child as Node3D
	return null


func _exit_tree() -> void:
	var director := _director()
	if director != null and str(director.call("active_id")) in [BRIEFING_ID, BOSS_ID, DEPOSIT_ID]:
		director.call("abort", "main_story_controller_unloaded")
	_release_briefing()
	_cleanup_deposit()
	_release_control()
	_release_boss_hold()


func should_return_boss_control() -> bool:
	var director := _director()
	if not _activation_requested or _boss_control_released or director == null or str(director.call("active_id")) != BOSS_ID:
		return false
	var snapshot := _activation_snapshot()
	var elapsed := float(snapshot.get("elapsed", snapshot.get("activation_elapsed", 0.0)))
	return elapsed >= BOSS_CONTROL_RETURN_SECONDS


func should_restore_boss_camera() -> bool:
	return _activation_requested and float(_activation_snapshot().get("elapsed", 0.0)) >= 4.4


func _sync_activation_control() -> void:
	if not _activation_requested or _boss_control_released:
		return
	var director := _director()
	if director == null or str(director.call("active_id")) != BOSS_ID:
		return
	if should_restore_boss_camera() and not _boss_camera_return_requested:
		if director.has_method("restore_main_story_camera"):
			director.call("restore_main_story_camera", 1.0)
			_boss_camera_return_requested = true
	if should_return_boss_control():
		if director.has_method("release_main_story_control"):
			director.call("release_main_story_control")
			_release_control()
			_boss_control_released = true
			if _host.has_method("refresh_player_input_lock"):
				_host.call("refresh_player_input_lock")


func _activation_is_complete() -> bool:
	var snapshot := _activation_snapshot()
	return bool(snapshot.get("completed", snapshot.get("activation_completed", false)))


func _activation_snapshot() -> Dictionary:
	var boss := _activation_enemy if _activation_enemy != null and is_instance_valid(_activation_enemy) else _boss()
	if boss == null or not boss.has_method("get_story_activation_snapshot"):
		return {}
	var result: Variant = boss.call("get_story_activation_snapshot")
	return result as Dictionary if result is Dictionary else {}


func _boss_is_lost() -> bool:
	if _activation_enemy == null or not is_instance_valid(_activation_enemy):
		return true
	if bool(_activation_snapshot().get("completed", false)):
		return false
	var state := str(_activation_enemy.get("ai_state"))
	return state == "dead" or int(_activation_enemy.get("current_hp")) <= 0


func _briefing_branch() -> String:
	if _completed(BRIEFING_ID) or not _is_player_in_facility() or not BaseManager.is_base_power_on():
		return ""
	var room := _main_story_room(FACILITY_ROOM_ID) as DungeonRoom3D
	var player := _player()
	if room == null or player == null or _npc() == null:
		return ""
	var local := room.to_local(player.global_position)
	if local.y < -1.0 or local.y > 2.2:
		return ""
	if room.is_room_light_starting():
		return "lit"
	if _facility_light_is_on():
		# 03在东门内是位置轮询；尚未抵达其位置时不要抢播默认亮灯的基地。
		if local.x > 8.5 and not _completed(BASE_OPENING_GUIDE_ID):
			return ""
		return "lit"
	return "dark" if absf(local.x) <= room.get_dimensions().x * 0.5 - BASE_DARK_ENTRY_CLEARANCE_M else ""


func _is_boss_ready() -> bool:
	if (not _boss_test_only and _completed(BOSS_ID)) or not _is_boss_room():
		return false
	var boss := _boss()
	if boss == null or not is_instance_valid(boss):
		return false
	var activation: Variant = boss.call("get_story_activation_snapshot") if boss.has_method("get_story_activation_snapshot") else {}
	if activation is Dictionary and bool((activation as Dictionary).get("completed", false)):
		return false
	return true


func _is_key_return_ready_commit_pending() -> bool:
	if BaseManager == null or not BaseManager.has_narrative_completed(KEY_RETURN_CALL_ID):
		return false
	if _host == null or not _host.has_method("get_main_story_extraction_state"):
		return false
	var state: Variant = _host.call("get_main_story_extraction_state")
	return state is Dictionary and str((state as Dictionary).get("stage", "")) == "call_pending"


func _is_key_return_call_ready() -> bool:
	if not _is_boss_room() or _completed(KEY_RETURN_CALL_ID):
		return false
	var snapshot := _main_story_snapshot()
	if not _key_is_acquired(snapshot) or _key_is_deposited(snapshot):
		return false
	if _host == null or not _host.has_method("get_main_story_extraction_state"):
		return false
	var state: Variant = _host.call("get_main_story_extraction_state")
	return state is Dictionary and str((state as Dictionary).get("stage", "")) == "call_pending"


func _is_deposit_ready() -> bool:
	if _completed(DEPOSIT_ID) or not _is_player_in_facility():
		return false
	var snapshot := _main_story_snapshot()
	if not _key_is_acquired(snapshot) or _key_is_deposited(snapshot):
		return false
	var rescue: Variant = _host.call("find_base_rescue") if _host.has_method("find_base_rescue") else null
	if rescue != null and is_instance_valid(rescue):
		if rescue.has_method("is_holding_player_input") and bool(rescue.call("is_holding_player_input")):
			return false
		if rescue.has_method("get_phase_name") and str(rescue.call("get_phase_name")) == "cutscene":
			return false
	return _npc() != null


func _is_modal_or_unavailable() -> bool:
	if _host == null or not is_instance_valid(_host):
		return true
	if _host.has_method("get_active_facility_menu") and _host.call("get_active_facility_menu") != null:
		return true
	var director := _director()
	return director != null and bool(director.call("is_player_input_locked"))


func _is_player_in_facility() -> bool:
	if _host.has_method("is_player_inside_facility"):
		return bool(_host.call("is_player_inside_facility"))
	return _current_room_id() == FACILITY_ROOM_ID


func _is_boss_room() -> bool:
	var current := _current_room_id()
	if current == BOSS_ROOM_ID:
		return true
	var room := _main_story_room(BOSS_ROOM_ID)
	var player := _player()
	return room != null and player != null and room.has_method("contains_world_position") and bool(room.call("contains_world_position", player.global_position))


func _facility_light_is_on() -> bool:
	var room := _main_story_room(FACILITY_ROOM_ID)
	if room == null:
		return false
	if room.has_method("is_room_light_on"):
		return bool(room.call("is_room_light_on"))
	var state := _find_light_state(room)
	return bool(state.get("found", false)) and bool(state.get("on", false))


func _find_light_state(node: Node) -> Dictionary:
	if node.has_method("is_light_on"):
		return {"found": true, "on": bool(node.call("is_light_on"))}
	for child in node.get_children():
		var found := _find_light_state(child)
		if bool(found.get("found", false)):
			return found
	return {"found": false, "on": false}


func _completed(narrative_id: String) -> bool:
	var base := _root_service("BaseManager")
	if base != null and base.has_method("has_narrative_completed") and bool(base.call("has_narrative_completed", narrative_id)):
		return true
	var snapshot := _main_story_snapshot()
	for key in ["completed", "chapters", "narratives", "history"]:
		var value: Variant = snapshot.get(key, {})
		if value is Dictionary and bool((value as Dictionary).get(narrative_id, false)):
			return true
	return bool(snapshot.get(narrative_id, false))


func _key_is_acquired(snapshot: Dictionary) -> bool:
	var keys: Variant = snapshot.get("keys", {})
	if keys is Dictionary:
		var row: Variant = (keys as Dictionary).get(KEY_RARE_EARTH, {})
		if row is Dictionary:
			var state := str((row as Dictionary).get("state", ""))
			return state in ["acquired", "deposited"] or bool((row as Dictionary).get("acquired", false))
	return bool(snapshot.get("rare_earth_acquired", false))


func _key_is_deposited(snapshot: Dictionary) -> bool:
	var keys: Variant = snapshot.get("keys", {})
	if keys is Dictionary:
		var row: Variant = (keys as Dictionary).get(KEY_RARE_EARTH, {})
		if row is Dictionary:
			var state := str((row as Dictionary).get("state", ""))
			return state == "deposited" or bool((row as Dictionary).get("deposited", false))
	return bool(snapshot.get("rare_earth_deposited", false))


func _main_story_snapshot() -> Dictionary:
	var base := _root_service("BaseManager")
	if base != null and base.has_method("get_main_story_snapshot"):
		var result: Variant = base.call("get_main_story_snapshot")
		return result as Dictionary if result is Dictionary else {}
	return {}


func _current_room_id() -> String:
	if _host == null:
		return ""
	if _host.has_method("get_current_room_id"):
		return str(_host.call("get_current_room_id"))
	var value: Variant = _host.get("current_room")
	if value is String:
		return value as String
	if value is Node:
		return str((value as Node).get("room_id"))
	return str(_host.get("current_room_id"))


func _player() -> Node3D:
	if _host != null:
		var value: Variant = _host.get("player")
		if value is Node3D and is_instance_valid(value):
			return value as Node3D
	return get_tree().get_first_node_in_group("player_3d") as Node3D


func _npc() -> Node3D:
	if _host != null and _host.has_method("find_npc"):
		return _host.call("find_npc", NPC_ID) as Node3D
	return null


func _boss() -> Node3D:
	if _host != null and _host.has_method("get_main_story_boss"):
		return _host.call("get_main_story_boss") as Node3D
	return null


func _main_story_room(room_id: String) -> Node3D:
	if _host != null and _host.has_method("get_main_story_room"):
		return _host.call("get_main_story_room", room_id) as Node3D
	return null


func _main_story_facility(facility_id: String) -> Node3D:
	if _host != null and _host.has_method("get_main_story_facility"):
		return _host.call("get_main_story_facility", facility_id) as Node3D
	return null


func _director() -> Node:
	return _root_service("NarrativeDirector")


func _root_service(service_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.get_node_or_null(NodePath(service_name))


static func _ok() -> Dictionary:
	return {"ok": true, "degraded": false, "reason": "", "restore": Callable()}


static func _done(restore: Callable) -> Dictionary:
	return {"ok": true, "degraded": false, "reason": "", "restore": restore}


static func _failed(reason: String) -> Dictionary:
	return {"ok": false, "degraded": false, "reason": reason, "restore": Callable()}


static func _degraded(reason: String) -> Dictionary:
	return {"ok": false, "degraded": true, "reason": reason, "restore": Callable()}


static func _domain_result(result: Dictionary, fallback: String) -> Dictionary:
	if bool(result.get("success", false)):
		return _ok()
	return _failed("%s %s" % [fallback, str(result.get("reason", "unknown"))])
