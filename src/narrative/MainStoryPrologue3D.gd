class_name MainStoryPrologue3D
extends Node
## 主线开场（99F 基地二楼 → 98F 门厅）的表现与前置条件。
##
## 分工：时间轴与台词在 `data/narrative/nar_main_00*.json`，本类只做**时间轴做不到的事**：
##   · 把玩家放到电脑椅上、坐下、椅子转、起身（玩法状态与座位归属）；
##   · 面罩屏幕上的开场影片、熄屏/上电、表情；
##   · 四个开场通道控制五个真实场景灯（灯光 Owner 持有短时表现覆盖，不修改墙面开关）；
##   · 绿苔的站定/朝向/挥手；
##   · 98F 门厅那台伪装电视的开机与三只小僵尸的转向。
##
## 三条硬约束：
##   1. **headless 绝不解码影片**：`mask_movie` 在 headless/编辑器下只记诊断，
##      不加载影片、不建播放器，同一条时间轴仍正常收口。
##   2. **不写死世界坐标**：房间、美术层、NPC 都是运行时装配的。锚点一律从
##      `facility/Art` 与房间节点实时解算 —— 换布局/换种子后写死的坐标会静默指偏。
##   3. **每个占用都要能还**：椅子旋转、补光、玩家座位归属都在 `complete`/`_exit_tree`
##      收口；异常卸载不得把玩家永久钉在椅子上。

const NPC_ID := "npc_base99_green"
const FACILITY_ROOM_ID := "facility"
const LOBBY_ROOM_ID := "floor_01_entry"

## 二楼电脑工位在美术层（`Art`）里的节点名。找不到 = 本层美术缺失，开场退化为
## 「站在一楼门口」，绝不把玩家放到不存在的楼板上。
const CHAIR_NODE_NAME := "99FLoftOpeningChair"
const EXIT_NODE_NAME := "99FLoftOpeningExit"
const INTRO_ID := "nar_main_000_mask_wake"
const CALL_ID := "nar_main_001_green_call"
const TALK_ID := "nar_main_002_green_talk"
const FAREWELL_ID := "nar_main_003_east_gate"
const EAST_DOOR_ID := "nar_main_003_1_east_door"
const TRAP_ID := "nar_main_004_lobby_trap"
const STARTER_ID := "weapon_pistol"
const AMBUSH_STEP_M := 0.15
const AMBUSH_STEP_TIMEOUT_S := 2.5
## 下椅跳跃时长（秒）。P1 的 `stand_up` 在 25.95s，收口 26.70s，落地必须早于收口。
const SEAT_HOP_SECONDS := 0.38
## 东门开门段：门灯亮到门开始抬升的间隔，以及抬升本身用掉的时长。
const EAST_DOOR_LIGHT_LEAD_S := 0.45
const EAST_DOOR_OPEN_SECONDS := 1.0
## 接管黑幕后等 P1 起播的兜底时长（秒）。
const VEIL_GUARD_SECONDS := 3.0
const MOVIE_PATH := "res://assets/movie/opening_mv.ogv"
# 影片映射在 MaskShell 的正面曲面（本地前轴 -Z），不使用零散的表情像素 UV。
const MASK_MOVIE_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform sampler2D movie_frame : source_color, filter_linear;
uniform float movie_weight = 0.0;
varying vec3 mask_position;
void vertex() {
	mask_position = VERTEX;
}
void fragment() {
	vec2 uv = (mask_position.xy - vec2(0.0, 0.255)) / vec2(0.39, 0.219375);
	uv = vec2(uv.x, -uv.y) + vec2(0.5);
	vec2 edge = smoothstep(vec2(0.0), vec2(0.025), min(uv, vec2(1.0) - uv));
	float frame = edge.x * edge.y * (1.0 - smoothstep(-0.307, -0.27, mask_position.z));
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 4.0);
	float sheen = 1.0 - smoothstep(0.02, 0.18, abs(uv.x + uv.y * 0.42 - 0.24));
	ALBEDO = vec3(0.009, 0.013, 0.018) + texture(movie_frame, clamp(uv, vec2(0.0), vec2(1.0))).rgb * (0.87 * frame * movie_weight)
		+ vec3(0.16, 0.23, 0.30) * (0.28 * fresnel + 0.13 * sheen);
}
"""

## 通道只发给现有 BaseFixtureGlow3D；具体的五个原生灯节点由它认领。
const OPENING_LIGHTS: Array[String] = ["workstation", "bedside", "purple", "stair"]
const OPENING_MARKERS := {
	"prologue_bed_front": "99FPrologueBedFront",
	"prologue_stair_landing": "99FPrologueStairLanding",
	"prologue_stair_look": "99FPrologueStairLight",
	"prologue_green_stand": "99FPrologueGreenStand",
	"prologue_gun_turn": "99FPrologueGunTurn",
	"prologue_weapon": "99FPrologueStarterPickup",
}

var _host: Node = null
var _room: Node3D = null
var _art: Node3D = null
var _chair: PushableSeat3D = null
var _exit_marker: Marker3D = null
var _green: Node3D = null
var _mask_pixels: MeshInstance3D = null
var _mask_shell: MeshInstance3D = null
var _mask_original_material: Material = null
var _mask_shell_material: ShaderMaterial = null
var _mask_movie_layer: CanvasLayer = null
var _mask_movie_player: VideoStreamPlayer = null
var _mask_movie_started := false
## 黑幕期是否已经发起过影片预取（见 `preload_opening_movie()`）。
var _movie_preload_started := false
var _movie_preload_settled := false
var _opening_stream: VideoStream
const MOVIE_SKIP_HOLD_SECONDS := 1.0
var _movie_skip_hint: Label
var _movie_skip_layer: CanvasLayer
var _movie_skip_pressed := false
var _movie_skip_elapsed := 0.0
var _mask_movie_verified := false
var _mask_movie_diagnostic := ""
var _mask_power_before := 1.0
var _mask_glass_before := 0.32
var _mask_taken := false
var _mask_camera: Camera3D = null
var _mask_camera_attributes: CameraAttributes = null
var _intro_hud: CanvasLayer = null
var _intro_hud_was_visible := false
var _power_tween: Tween = null
var _glass_tween: Tween = null
## 全屏遮幕（`ScreenVeil`）。塔楼在新档开场第一帧之前建好并移交给本控制器，
## 重播/测试路径由 `set_screen_dim` 自建。两者是同一个类型，不存在按节点名查找。
var _veil: ScreenVeil = null
var _chair_tween: Tween = null
var _seated := false
var _stand_position := Vector3.INF
var _intro_played := false
var _intro_complete := false
var _green_held := false
var _waiting_for_walk := false
var _starter_confirmed := false
var _starter_reveal_release := Callable()
var _ambush_turned := false
var _ambush_origins: Dictionary = {}
var _ambush_elapsed := 0.0
var _ambush_released := false
var _ambush_step := false
var _opening_light_held := false
var _opening_light_selection := {}
var _last_ambush_outcome := ""
## r5：P1 起抑制、P5 收口恢复的全局交互白点。`true` = 目前被本段关着。
var _dots_suppressed := false
## P4.1：本次开门段是否已经开完（`can_finish` 的唯一判据）。
var _east_door_opened := false
## 开场黑幕兜底守卫是否已布置（一局只布一次）。
var _veil_guard_armed := false


func setup(host: Node) -> void:
	_host = host
	_room = _resolve_room(FACILITY_ROOM_ID)
	_art = _resolve_art()
	_resolve_opening_layout()
	_green = _resolve_npc()


func _resolve_opening_layout() -> void:
	if not is_instance_valid(_art):
		_room = _resolve_room(FACILITY_ROOM_ID)
		_art = _resolve_art()
	if not is_instance_valid(_chair):
		_chair = _find_in_art(CHAIR_NODE_NAME) as PushableSeat3D
	if not is_instance_valid(_exit_marker):
		_exit_marker = _find_in_art(EXIT_NODE_NAME) as Marker3D


## 同一落脚点供 Tower 入场和演出离座。出生与离座均不从椅子高处猜位置。
func get_opening_spawn_point() -> Variant:
	_resolve_opening_layout()
	var player := _player() as Player3D
	if not is_instance_valid(_chair) or not is_instance_valid(_exit_marker) or player == null:
		return null
	var point := _exit_marker.global_position
	var space := _exit_marker.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.32, point - Vector3.UP * 0.32, 1, [player.get_rid()])
	var floor_hit := space.intersect_ray(ray)
	if floor_hit.is_empty() or (floor_hit["normal"] as Vector3).dot(Vector3.UP) < 0.95:
		return null
	point = (floor_hit["position"] as Vector3) + Vector3.UP * 0.045
	var capsule := player.virtual_collision_capsule
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule.shape
	query.transform = Transform3D(player.global_basis, point) * capsule.transform
	query.collision_mask = player.collision_mask | 17
	query.exclude = [player.get_rid()]
	return point if space.intersect_shape(query, 1).is_empty() else null


func is_intro_complete() -> bool:
	return _intro_complete


func _exit_tree() -> void:
	_release_starter_reveal()
	_restore_intro()
	apply_opening_light_stage(-1)
	_green_release()
	_set_interaction_dots_suppressed(false)


func finish_stage(id: String, committed: bool) -> void:
	_waiting_for_walk = false
	match id:
		INTRO_ID:
			_restore_intro()
			# 白点只压 P1（面罩特写里椅子那个白点入镜）。P1 一收口、也就是玩家
			# 一进 P2 就加回来 —— 用户 2026-12-10 明确要的是"进 P2 就回来"，
			# 不是等到 P5。中止同样恢复，绝不把全局白点长期关掉。
			_set_interaction_dots_suppressed(false)
			if not committed:
				_intro_played = false
				_intro_complete = false
				_mask_movie_started = false
				_mask_movie_verified = false
		CALL_ID:
			if not committed:
				_green_release()
		TALK_ID:
			_release_starter_reveal()
			_green_release()
			_starter_confirmed = false
		FAREWELL_ID:
			_green_release()
		EAST_DOOR_ID:
			# 中止时门可能停在半开：不强制关（门态不存档，硬关会夹人），
			# 但必须把输入占用与预热标记交还，并允许下次再按 E 重试。
			_east_door_opened = false
		TRAP_ID:
			if not committed and is_instance_valid(_host) and _host.has_method("set_room_staged_ambush_released"):
				_host.call("set_room_staged_ambush_released", LOBBY_ROOM_ID, true)
			_last_ambush_outcome = ("stepped" if _ambush_step else "timeout") if committed else "aborted"
			_ambush_origins.clear()
			_ambush_elapsed = 0.0
			_ambush_turned = false
			_ambush_released = false
			_ambush_step = false
			# r5：P1 起关掉的白点在这里加回来 —— 无论本段是正常收口还是中止。
			_set_interaction_dots_suppressed(false)


func can_finish_stage(id: String) -> bool:
	match id:
		INTRO_ID:
			return _intro_complete and not _seated
		TALK_ID:
			return _starter_confirmed and has_starter_weapon()
		FAREWELL_ID:
			return bool(BaseManager.get_main_story_snapshot().get("accepted", false))
		EAST_DOOR_ID:
			# 门没开完不允许收口：这一段的全部意义就是"玩家在门前等门开"。
			return _east_door_opened and not _east_door_in_motion()
		TRAP_ID:
			return _ambush_released and (_ambush_step or _ambush_elapsed >= AMBUSH_STEP_TIMEOUT_S)
	return true


func can_advance_stage() -> bool:
	if _waiting_for_walk:
		var player := _player()
		if is_instance_valid(player) and float(player.get("_narrative_walk_remaining")) > 0.0:
			return false
		_waiting_for_walk = false
	return not _ambush_released or _ambush_step or _ambush_elapsed >= AMBUSH_STEP_TIMEOUT_S


## 全新档第一次进场才播开场。判据与 `TowerDescent3D` 的落位分支同源：
## 教程未完成且本档没有运行时快照 —— 旧档、死亡返城、撤离返航都不该重播。
func should_play_intro() -> bool:
	if _intro_played:
		return false
	if _host == null or not is_instance_valid(_host):
		return false
	if _host.has_method("is_new_game_opening_run"):
		return bool(_host.call("is_new_game_opening_run"))
	return false


func play_intro() -> bool:
	if _intro_played:
		return false
	var director := _director()
	if director == null:
		return false
	_intro_played = true
	if bool(director.call("play", INTRO_ID, {"priority": 40})):
		return true
	_intro_played = false
	return false


# -------------------------------------------------------------------------
# 指令入口（`story.prologue.*`）
# -------------------------------------------------------------------------

func call_instruction(action: String, params: Dictionary) -> Dictionary:
	match action:
		"restore_room_lighting":
			return restore_room_lighting()
		"seat":
			return seat_player()
		"mask_movie":
			return set_mask_movie(bool(params.get("on", true)))
		"mask_reveal":
			return reveal_mask_movie()
		"screen_dim":
			return set_screen_dim(float(params.get("alpha", 0.0)), float(params.get("duration", 0.0)))
		"mask_power":
			return set_mask_power(bool(params.get("on", true)), float(params.get("duration", 0.5)))
		"mask_glass":
			return set_mask_glass(float(params.get("strength", -1.0)), float(params.get("duration", 0.0)))
		"expression":
			return request_expression(str(params.get("id", "neutral")), float(params.get("hold", 2.0)))
		"chair_turn":
			return turn_chair(float(params.get("degrees", 180.0)), float(params.get("duration", 0.9)))
		"stand_up":
			return stand_player(float(params.get("hop", SEAT_HOP_SECONDS)))
		"interaction_dots":
			return _set_interaction_dots_suppressed(not bool(params.get("on", true)))
		"east_door_light":
			return east_door_light(bool(params.get("on", true)))
		"east_door_open":
			return east_door_open(float(params.get("duration", EAST_DOOR_OPEN_SECONDS)))
		"light":
			return set_spare_light(str(params.get("target", "")), bool(params.get("on", true)))
		"green_standby":
			return green_standby()
		"green_face_player":
			return green_face_player()
		"confirm_green_meet":
			var player := _player()
			var green := _resolve_npc()
			var point: Variant = resolve_anchor("prologue_green_meet")
			var stand: Variant = resolve_anchor("prologue_green_stand")
			if player == null or green == null or not (point is Vector3) or not (stand is Vector3):
				return _failed("prologue.confirm_green_meet：会面演员或位置不可用。")
			if green.global_position.distance_to(stand as Vector3) > 0.15:
				return _failed("prologue.confirm_green_meet：绿苔不在 P2 的紫灯下站位。")
			var gap := player.global_position - (point as Vector3)
			return _ok() if Vector2(gap.x, gap.z).length() <= 0.4 and absf(gap.y) <= 0.35 else _failed("prologue.confirm_green_meet：主角未抵达绿苔面前。")
		"green_wave":
			return green_wave()
		"green_release":
			_green_release()
			return _ok()
		"wait_for_walk":
			_waiting_for_walk = true
			return _ok()
		"reveal_starter_pickup":
			return reveal_starter_pickup()
		"confirm_starter_weapon":
			return confirm_starter_weapon()
		"accept_task":
			var result := BaseManager.accept_main_story()
			return _ok() if bool(result.get("success", false)) else _failed(str(result.get("reason", "无法保存主线接纳。")))
		"crt_wake":
			return wake_lobby_crt()
		"zombies_turn":
			return turn_lobby_zombies()
		"horde_advance":
			return begin_ambush_advance()
		"complete":
			_intro_complete = true
			_restore_intro()
			return _ok()
	return _failed("story.prologue.%s 未定义。" % action)


# -------------------------------------------------------------------------
# 锚点
# -------------------------------------------------------------------------

func resolve_anchor(anchor_id: String) -> Variant:
	match anchor_id:
		"mask_screen":
			return _mask_screen_point()
		"mask_closeup":
			return _mask_view_point(0.48, 0.015)
		"mask_pullback":
			return _mask_view_point(0.93, 0.10)
		"prologue_bed_front", "prologue_stair_landing", "prologue_stair_look", "prologue_green_stand", "prologue_gun_turn", "prologue_weapon":
			var marker := _find_in_art(OPENING_MARKERS[anchor_id]) as Marker3D
			return marker.global_position if is_instance_valid(marker) else null
		"prologue_green_meet", "prologue_green_view":
			var spot: Variant = resolve_anchor("prologue_green_stand")
			var room := _resolve_room(FACILITY_ROOM_ID)
			if room == null or not (spot is Vector3):
				return null
			if anchor_id == "prologue_green_view":
				return (spot as Vector3) + Vector3.UP * 0.8
			return (spot as Vector3) + room.global_basis.z.normalized() * 1.6
		"prologue_east_gate":
			var room := _resolve_room(FACILITY_ROOM_ID) as DungeonRoom3D
			if not is_instance_valid(room):
				return null
			var door := room.get_door_node("east")
			if not is_instance_valid(door):
				return null
			var local := room.to_local(door.global_position)
			# 门前红框只覆盖实际门洞和内侧最后两米，不再提前在中央通道触发。
			return room.to_global(Vector3(local.x - 1.35, 0.05, local.z))
		"lobby_zombies":
			return _lobby_center(_lobby_zombie_nodes(), 1.0)
		"lobby_zombie_view":
			var lobby := _resolve_room(LOBBY_ROOM_ID)
			return lobby.to_global(Vector3(4.6, 2.0, 0.9)) if lobby != null else null
		"lobby_player_view":
			var lobby := _resolve_room(LOBBY_ROOM_ID)
			return lobby.to_global(Vector3(2.4, 1.8, 1.6)) if lobby != null else null
	return null


# -------------------------------------------------------------------------
# 座位与椅子
# -------------------------------------------------------------------------

func seat_player() -> Dictionary:
	var player := _player() as Player3D
	var exit_point: Variant = get_opening_spawn_point()
	if player == null or not (exit_point is Vector3):
		return _optional("prologue.seat：找不到椅子或安全的二楼落脚点。", _restore_intro)
	_stand_position = exit_point
	var forward := -_chair.global_basis.x
	_seated = player.begin_narrative_seat(_chair, atan2(-forward.x, -forward.z), _stand_position)
	if not _seated:
		return _optional("prologue.seat：无法接管主角座位。", _restore_intro)
	return _ok(_restore_intro)


func turn_chair(degrees: float, duration: float) -> Dictionary:
	var player := _player() as Player3D
	if not _seated or player == null:
		return _optional("prologue.chair_turn：没有落座的主角。")
	if _chair_tween != null and _chair_tween.is_valid():
		_chair_tween.kill()
	var from_yaw := player.aim_yaw
	var to_yaw := from_yaw + deg_to_rad(degrees)
	if duration <= 0.0:
		player.set_narrative_seat_yaw(to_yaw)
	else:
		_chair_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_chair_tween.tween_method(player.set_narrative_seat_yaw, from_yaw, to_yaw, duration)
	return _ok()


func stand_player(hop_seconds := 0.0) -> Dictionary:
	if _chair_tween != null and _chair_tween.is_valid():
		_chair_tween.kill()
	if _seated:
		var player := _player() as Player3D
		if is_instance_valid(player):
			var checked: Variant = get_opening_spawn_point()
			player.end_narrative_seat(
				checked if checked is Vector3 else _stand_position,
				maxf(0.0, hop_seconds)
			)
		_seated = false
	return _ok()


func _restore_intro() -> void:
	var player := _player() as Player3D
	if is_instance_valid(player) and player.has_method("cancel_seat_hop"):
		# 中止时把跳跃就地落地，绝不让主角停在半空或保留关掉的碰撞层。
		player.call("cancel_seat_hop")
	stand_player()
	_stop_mask_movie()
	_restore_mask_state()
	_clear_screen_dim()
	_restore_intro_hud()


func _restore_intro_hud() -> void:
	if is_instance_valid(_intro_hud):
		_intro_hud.visible = _intro_hud_was_visible
	_intro_hud = null


## P1 专用过渡：同一段影片仍在解码，黑幕只遮住全屏与曲面的机位切换。
## 独立于影片载体，所以 mask_reveal 隐藏影片层后仍能安全淡出。
func set_screen_dim(alpha: float, duration: float) -> Dictionary:
	if not is_instance_valid(_veil):
		_veil = ScreenVeil.raise(self)
	if not is_instance_valid(_veil):
		return _optional("prologue.screen_dim：无法建立全屏遮幕。")
	_veil.fade_to(alpha, duration)
	return _ok(_clear_screen_dim)


func _clear_screen_dim() -> void:
	if is_instance_valid(_veil):
		_veil.queue_free()
	_veil = null


## 当前黑幕透明度（探针与兜底守卫用）。无幕时为 0。
func screen_dim_alpha() -> float:
	return _veil.alpha() if is_instance_valid(_veil) else 0.0


## r5：接管 `TowerDescent3D` 在主场景第一帧之前就铺好的那块黑幕。
##
## 为什么不是本控制器自己建：启动页切场景时旧场景立刻释放，主场景 `_ready` 里还有
## `await`，所以在 `setup()` 里建幕已经晚了一帧 —— 那一帧露出的就是"logo 之后
## 闪一下场景再进 CG"。幕由塔楼在自己 `_ready` 顶部创建，走这里移交所有权：
## 之后淡出、释放全部按本控制器原来的 `set_screen_dim` / `_clear_screen_dim` 语义走。
func adopt_opening_veil(veil: ScreenVeil) -> bool:
	if not is_instance_valid(veil):
		return false
	if is_instance_valid(_veil):
		# 已经有自己的幕（重播路径）：把移交来的那块丢掉，避免两层黑幕互相盖。
		veil.queue_free()
		return true
	_veil = veil
	veil.cover_now()
	# 冷启动的守卫从 Loading 放行开始计时，不在预热中途撤幕。
	if not is_instance_valid(_host) or not _host.has_method("is_startup_gameplay_held") or not bool(_host.call("is_startup_gameplay_held")):
		arm_veil_guard()
	return true


## 黑幕兜底：万一 P1 因为任何原因起不来，3 秒后必须把幕撤掉。
## 这条守卫只在"从塔楼接管黑幕"的路径上arm —— 测试与重播路径本来就没有它。
func arm_veil_guard() -> void:
	if _veil_guard_armed or not is_inside_tree() or not is_instance_valid(_veil):
		return
	_veil_guard_armed = true
	var timer := get_tree().create_timer(VEIL_GUARD_SECONDS)
	timer.timeout.connect(_on_veil_guard_timeout)


func _on_veil_guard_timeout() -> void:
	if not is_instance_valid(_veil) or _intro_played or _intro_complete:
		return
	# P1 没起播却还盖着全屏黑：宁可让玩家先看到场景，也不能黑屏卡死。
	push_warning("[Prologue] 开场黑幕 3 秒内未等到 P1，已自动撤幕。")
	_clear_screen_dim()


## P1 的第一拍：确保黑幕已满。移交路径下这是幂等的；重播/测试路径下就地新建。
func raise_opening_veil() -> void:
	set_screen_dim(1.0, 0.0)


## P1 永远不会起播时的兜底：黑幕必须撤掉，不能让玩家停在黑屏上。
func drop_opening_veil() -> void:
	_clear_screen_dim()


# -------------------------------------------------------------------------
# 交互白点抑制（r5）
# -------------------------------------------------------------------------

## P1 起抑制、P5 收口恢复。椅子在面罩特写里那个白点就是全场的常驻交互圆点，
## 它不是椅子的私有装饰，所以关的位置只能是全局交互控制器。
func _set_interaction_dots_suppressed(suppressed: bool) -> Dictionary:
	_dots_suppressed = suppressed
	var player := _player() as Player3D
	if is_instance_valid(player) and is_instance_valid(player.interaction_controller):
		player.interaction_controller.call("set_dots_suppressed", suppressed)
	return _ok()


func are_interaction_dots_suppressed() -> bool:
	return _dots_suppressed


# -------------------------------------------------------------------------
# 面罩影片与表情
# -------------------------------------------------------------------------

## 同一个解码器和音轨，从全屏切到面罩曲面；不另开播放器，也不重新播放。
## 黑幕期预取：把 P1 起播那一帧的同步成本拆走。
##
## ## 为什么必须有这一步（2026-12-10 主人报「开场的 CG 会卡顿」）
##
## 改动前 `set_mask_movie()` 在**同一帧**里做完全部四件事：
##   ① `load("opening_mv.ogv")` —— 7.65 MB 整文件读盘 + Theora 头解析；
##   ② `_ensure_mask_shell()` —— 建 Shader 与 ShaderMaterial，首次触发着色器编译；
##   ③ 建 CanvasLayer / ColorRect / VideoStreamPlayer / TextureRect；
##   ④ `play()` 并解出第一帧、上传 YUV 纹理。
## 而这一刻恰好是 P1 的 0.10 s —— **黑幕 0.45 s 淡出刚开始**。
## 于是玩家第一次看见画面时，主线程正被这四件事占着：CG 起播即顿。
##
## ① ② 是可以提前的纯加载：调用点在主场景落位之后、剧情起播之前，
## 此刻黑幕还**全黑**（`_raise_opening_veil` 建的那块），玩家看不到任何东西。
##
## ③ ④ 故意不提前：影片必须精确在 0.0 s 起播（17.55 s 要渐黑、26.7 s 收口），
## 提前 `play()` 会让整条时间轴与画面错位；而建那几个节点只有亚毫秒级成本，
## 不值得为它冒时序风险。
##
## 幂等：重复调用无副作用；headless / 编辑器直接跳过（不解码 `.ogv`）。
func preload_opening_movie() -> void:
	if _movie_preload_started:
		return
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		return
	_movie_preload_started = true
	# ① `mask_glass`（P1 的 0.0 s cue）会用到这块 ShaderMaterial：先建好，
	#    把首次编译挪出起播帧。面罩还没就绪时它会返回 false，0.0 s 再试一次即可。
	_ensure_mask_shell()
	_opening_stream = ResourceLoader.get_cached_ref(MOVIE_PATH) as VideoStream
	_movie_preload_settled = _opening_stream != null or ResourceLoader.load_threaded_request(MOVIE_PATH) != OK


## Loading 在起播前消费请求并持有结果；直接进入塔楼时仍保留原有首用路径。
func opening_movie_preload_progress() -> float:
	if not _movie_preload_started or _movie_preload_settled:
		return 1.0
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(MOVIE_PATH, progress)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return clampf(float(progress[0]), 0.0, 0.99) if not progress.is_empty() else 0.0
	_movie_preload_settled = true
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_opening_stream = ResourceLoader.load_threaded_get(MOVIE_PATH) as VideoStream
	if _opening_stream == null:
		push_warning("[Prologue] 开场影片预取失败，保留首用回退。")
	return 1.0


func set_mask_movie(on: bool) -> Dictionary:
	if not on:
		_check_movie_playback()
		_stop_mask_movie()
		return _ok()
	if _mask_movie_started:
		return _ok()
	_mask_movie_started = true
	# 镜头从全屏影片切回黑色玻璃时仍是同一段演出，HUD 不应盖在脸上。
	if is_instance_valid(_host):
		_intro_hud = _host.get_node_or_null("HUD") as CanvasLayer
		if is_instance_valid(_intro_hud):
			_intro_hud_was_visible = _intro_hud.visible
			_intro_hud.hide()
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		_mask_movie_diagnostic = "headless：按完整时间轴运行，不解码影片。"
		return _ok()
	opening_movie_preload_progress()
	var stream := _opening_stream
	if stream == null:
		stream = load(MOVIE_PATH) as VideoStream
	if stream == null:
		return _movie_problem("开场影片加载失败。")
	_mask_movie_layer = CanvasLayer.new()
	_mask_movie_layer.layer = 100
	add_child(_mask_movie_layer)
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask_movie_layer.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mask_movie_player = VideoStreamPlayer.new()
	_mask_movie_player.name = "MaskMovie"
	_mask_movie_player.expand = true
	_mask_movie_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask_movie_layer.add_child(_mask_movie_player)
	# VideoStreamPlayer 留在树里继续解码，实际画面由同一 VideoTexture 的两个载体取样。
	_mask_movie_player.self_modulate.a = 0.0
	_mask_movie_player.stream = stream
	_mask_movie_player.finished.connect(_on_mask_movie_finished)
	_mask_movie_player.play()
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = _mask_movie_player.get_video_texture()
	_mask_movie_layer.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_movie_skip_hint()
	return _ok(_stop_mask_movie)


func _build_movie_skip_hint() -> void:
	_movie_skip_layer = CanvasLayer.new()
	_movie_skip_layer.layer = 102 # Above the film and its cut-to-mask veil.
	add_child(_movie_skip_layer)
	_movie_skip_hint = Label.new()
	_movie_skip_hint.name = "OpeningMovieSkipHint"
	_movie_skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_movie_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_movie_skip_hint.text = "长按空格跳过"
	_movie_skip_hint.add_theme_color_override("font_shadow_color", Color.BLACK)
	_movie_skip_hint.add_theme_constant_override("shadow_offset_y", 2)
	UIStyleFactory.apply_prism_label(_movie_skip_hint, "value", 2, 17)
	_movie_skip_layer.add_child(_movie_skip_hint)
	_movie_skip_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_movie_skip_hint.offset_left = -280.0
	_movie_skip_hint.offset_right = -30.0
	_movie_skip_hint.offset_top = -56.0
	_movie_skip_hint.offset_bottom = -26.0
	_movie_skip_hint.hide()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not is_instance_valid(_movie_skip_hint):
		return
	if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
		if key.pressed and not key.echo:
			_movie_skip_hint.show()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_SPACE or key.physical_keycode == KEY_SPACE:
		if not key.echo:
			_movie_skip_pressed = key.pressed and _movie_skip_hint.visible
			if not _movie_skip_pressed:
				_movie_skip_elapsed = 0.0
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_movie_skip_pressed = false
		_movie_skip_elapsed = 0.0


func _process(delta: float) -> void:
	if not _movie_skip_pressed or not is_instance_valid(_movie_skip_hint):
		return
	_movie_skip_elapsed += delta
	if _movie_skip_elapsed < MOVIE_SKIP_HOLD_SECONDS:
		return
	_movie_skip_pressed = false
	if NarrativeDirector.skip_opening_movie():
		_check_movie_playback()
		_stop_mask_movie()
		set_screen_dim(1.0, 0.0)
		set_screen_dim(0.0, 0.20)


func reveal_mask_movie() -> Dictionary:
	if _mask_movie_layer != null:
		_mask_movie_layer.hide()
	_check_movie_playback()
	if _mask_movie_player == null:
		return _ok()
	if not _ensure_mask_shell():
		return _movie_problem("找不到 3D 面罩玻璃，被跳过的仅是影片倒影。")
	_mask_shell_material.set_shader_parameter("movie_frame", _mask_movie_player.get_video_texture())
	_mask_shell_material.set_shader_parameter("movie_weight", 1.0)
	return _ok()


func _on_mask_movie_finished() -> void:
	# EOF 时立即去掉最后一帧，避免停在亮屏；接下来的唤醒仍由时间轴控制。
	if _mask_shell_material != null:
		_mask_shell_material.set_shader_parameter("movie_weight", 0.0)
	if _mask_movie_layer != null:
		_mask_movie_layer.hide()


func _check_movie_playback() -> void:
	if _mask_movie_player == null or _mask_movie_verified:
		return
	var texture := _mask_movie_player.get_video_texture()
	_mask_movie_verified = texture != null and texture.get_width() >= 2 and _mask_movie_player.stream_position > 0.0
	if not _mask_movie_verified:
		_movie_problem("播放器没有输出可用影片帧。")


func _movie_problem(reason: String) -> Dictionary:
	_mask_movie_diagnostic = reason
	return _optional("prologue.mask_movie：%s" % reason)


func _stop_mask_movie() -> void:
	_movie_skip_pressed = false
	_movie_skip_elapsed = 0.0
	_movie_skip_hint = null
	if is_instance_valid(_movie_skip_layer):
		_movie_skip_layer.hide()
		_movie_skip_layer.queue_free()
	_movie_skip_layer = null
	if _mask_movie_player != null:
		_mask_movie_player.stop()
		_mask_movie_player = null
	if _mask_movie_layer != null:
		_mask_movie_layer.hide()
		_mask_movie_layer.queue_free()
		_mask_movie_layer = null
	if _mask_shell_material != null:
		_mask_shell_material.set_shader_parameter("movie_weight", 0.0)
		_mask_shell_material.set_shader_parameter("movie_frame", null)


func _ensure_mask_shell() -> bool:
	if is_instance_valid(_mask_shell) and _mask_shell_material != null:
		return true
	var mask := _resolve_mask_adapter()
	if mask == null:
		return false
	_mask_shell = mask.get_node_or_null("Visual/MaskShell") as MeshInstance3D
	if _mask_shell == null:
		return false
	var shader := Shader.new()
	shader.code = MASK_MOVIE_SHADER
	_mask_shell_material = ShaderMaterial.new()
	_mask_shell_material.shader = shader
	_mask_original_material = _mask_shell.material_override
	_mask_shell.material_override = _mask_shell_material
	return true


func _restore_mask_state() -> void:
	if is_instance_valid(_mask_camera):
		_mask_camera.attributes = _mask_camera_attributes
	_mask_camera = null
	_mask_camera_attributes = null
	if _power_tween != null and _power_tween.is_valid():
		_power_tween.kill()
	if _glass_tween != null and _glass_tween.is_valid():
		_glass_tween.kill()
	if _mask_shell_material != null:
		if is_instance_valid(_mask_shell):
			_mask_shell.material_override = _mask_original_material
		_mask_shell_material = null
	if _mask_taken:
		var mask := _resolve_mask_adapter()
		if mask != null:
			mask.set("cinematic_screen_power", _mask_power_before)
			mask.set("glass_reflection_strength", _mask_glass_before)
		_mask_taken = false


## 面罩玻璃反光强度。`strength` < 0 表示只做过渡、不改目标值。
##
## 大特写时调高（反光看得出「有一层玻璃」），拉远后回调默认值 ——
## 远景里 0.32 已经很够，再高整张脸会发灰。
## ⚠️ 本指令是**纯装饰**，任何情况下都不许把开场打断。
## `NarrativeDirector` 对 `story.*` 的失败是致命的（`abort:story_cue_failed`），
## 所以这里只记诊断、不返回 degraded/failed —— 2026-12-07 实测：这条 cue 排在 t=0.0
## 且返回 degraded，整段 P1 在第一帧就被收口，表现正是「没播 CG、没坐上椅子、不像走主线」。
func set_mask_glass(strength: float, duration := 0.0) -> Dictionary:
	var mask := _resolve_mask_adapter()
	if mask == null:
		push_warning("[Prologue] mask_glass 跳过：找不到电子面具（纯装饰，不中止剧情）")
		return _ok()
	if not _mask_has_glass_channel(mask):
		push_warning("[Prologue] mask_glass 跳过：该面具没有反光通道（纯装饰）")
		return _ok()
	var target := strength
	if target < 0.0:
		target = float(mask.get("glass_reflection_strength"))
	if duration <= 0.0:
		mask.set("glass_reflection_strength", clampf(target, 0.0, 1.0))
		return _ok()
	if _glass_tween != null and _glass_tween.is_valid():
		_glass_tween.kill()
	_glass_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_glass_tween.tween_property(mask, "glass_reflection_strength", clampf(target, 0.0, 1.0), duration)
	return _ok()


func set_mask_power(on: bool, duration: float) -> Dictionary:
	var mask := _resolve_mask_adapter()
	if mask == null:
		return _optional("prologue.mask_power：找不到电子面具。")
	if not _mask_taken:
		_mask_power_before = float(mask.get("cinematic_screen_power"))
		_mask_glass_before = float(mask.get("glass_reflection_strength"))
		_mask_taken = true
		# 玩法景深的近焦范围会把距相机 0.2–0.9m 的玻璃全部虚化。
		var player := _player() as Player3D
		if player != null and is_instance_valid(player.camera):
			_mask_camera = player.camera
			_mask_camera_attributes = _mask_camera.attributes
			_mask_camera.attributes = null
	if not on and DisplayServer.get_name() != "headless" and not _ensure_mask_shell():
		_movie_problem("找不到 3D 面罩玻璃。")
	if _power_tween != null and _power_tween.is_valid():
		_power_tween.kill()
	var target := 1.0 if on else 0.0
	if duration <= 0.0:
		mask.set("cinematic_screen_power", target)
	else:
		_power_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_power_tween.tween_property(mask, "cinematic_screen_power", target, duration)
	return _ok(_restore_mask_state)


func request_expression(expression_id: String, hold: float) -> Dictionary:
	var player := _player()
	if player == null:
		return _optional("prologue.expression：主角不可用。")
	var system: Variant = player.get("expression_system")
	if system == null or not (system is Object):
		return _optional("prologue.expression：主角没有表情系统。")
	if not bool((system as Object).call("request_expression", expression_id, hold)):
		return _optional("prologue.expression：表情『%s』被拒绝。" % expression_id)
	return _ok()


# -------------------------------------------------------------------------
# 灯光
# -------------------------------------------------------------------------

## -1 归还灯光；1 为 P1/P2 之前；2 为 P2 完成后。中途续档据完成历史还原。
func apply_opening_light_stage(stage: int) -> void:
	if stage < 0 and not _opening_light_held:
		return
	_resolve_opening_layout()
	_opening_light_held = stage >= 0
	_opening_light_selection.clear()
	if stage >= 0:
		_opening_light_selection["workstation"] = true
	if stage == 2:
		for name_key in OPENING_LIGHTS:
			_opening_light_selection[name_key] = true
	_refresh_opening_lights()
	# P2 与 P3 共用同一实体站位；从 P2 已完成的存档回来时同样恢复。
	if stage == 2:
		green_standby()
	else:
		_green_release()


## P03 台词拍只归还灯光；绿苔、镜头和输入仍由本段持有。
func restore_room_lighting() -> Dictionary:
	_opening_light_held = false
	_opening_light_selection.clear()
	_refresh_opening_lights()
	return _ok()


func set_spare_light(target: String, on: bool) -> Dictionary:
	if target not in OPENING_LIGHTS:
		return _failed("prologue.light：未知灯位『%s』。" % target)
	_resolve_opening_layout()
	if not is_instance_valid(_room):
		return _optional("prologue.light：基地场景不可用。")
	_opening_light_held = true
	_opening_light_selection[target] = on
	_refresh_opening_lights()
	return _ok()


func _refresh_opening_lights() -> void:
	var room := _room as DungeonRoom3D
	if is_instance_valid(room):
		room.set_facility_opening_lighting(_opening_light_held, _opening_light_selection)


# -------------------------------------------------------------------------
# 绿苔
# -------------------------------------------------------------------------

func green_standby() -> Dictionary:
	var green := _resolve_npc() as NpcCharacter3D
	if green == null:
		return _optional("prologue.green_standby：找不到绿苔。")
	var spot: Variant = resolve_anchor("prologue_green_stand")
	if not (spot is Vector3):
		return _optional("prologue.green_standby：缺少紫灯下正式站位。")
	var player := _player()
	if not _green_held or not green.is_scripted_appearance() or green.global_position.distance_to(spot as Vector3) > 0.15:
		green.begin_scripted_appearance(spot as Vector3, player.global_position if player != null else _facility_center())
		_green_held = true
	return _ok()


func green_face_player() -> Dictionary:
	var green := _resolve_npc() as NpcCharacter3D
	var player := _player()
	if green == null or player == null:
		return _optional("prologue.green_face_player：演员不可用。")
	if not _green_held:
		green.begin_scripted_appearance(green.global_position, player.global_position)
		_green_held = true
	green.set_scripted_facing(_yaw_towards(green.global_position, player.global_position))
	return _ok()


func green_wave() -> Dictionary:
	var green := _resolve_npc() as NpcCharacter3D
	if green == null or _player() == null:
		return _optional("prologue.green_wave：绿苔不可用。")
	green_face_player()
	return _ok() if green.scripted_gesture("wave") else _optional("prologue.green_wave：挥手手势不可用。")


func _green_release() -> void:
	if not _green_held:
		return
	_green_held = false
	var green := _resolve_npc() as NpcCharacter3D
	if is_instance_valid(green):
		green.end_scripted_appearance()


# -------------------------------------------------------------------------
# P4.1 东门开门（r5）
# -------------------------------------------------------------------------

## 实际东门节点。门的权限、位置与门灯都归它自己，本控制器只按一拍改状态。
func east_door_node() -> RoomDoor3D:
	var room := _resolve_room(FACILITY_ROOM_ID) as DungeonRoom3D
	if not is_instance_valid(room):
		return null
	var door := room.get_door_node("east")
	return door as RoomDoor3D if is_instance_valid(door) else null


## 可以起播 P4.1 吗：门存在、关着、可开启、主角就在门内侧的触发框里。
func can_stage_east_door_open() -> bool:
	var door := east_door_node()
	var player := _player()
	if not is_instance_valid(door) or not is_instance_valid(player):
		return false
	if door.is_open or not door.is_openable() or door.is_in_motion():
		return false
	var gate: Variant = resolve_anchor("prologue_east_gate")
	if not (gate is Vector3):
		return false
	# 只认门前矩形（含门前最后一米半），远处按 E 不该把剧情拖出来。
	var local := (_resolve_room(FACILITY_ROOM_ID)).to_local(player.global_position)
	var gate_local := (_resolve_room(FACILITY_ROOM_ID)).to_local(gate as Vector3)
	return absf(local.x - gate_local.x) <= 3.2 and absf(local.z - gate_local.z) <= 2.6 and absf(local.y - gate_local.y) <= 0.8


## 由 `TowerDescent3D.perform_interaction` 在玩家按 E 的那一刻调用。
## 起播成功返回 true —— 交互被本段接管，门由时间轴打开而不是立刻弹开。
func begin_east_door_open() -> bool:
	if _east_door_opened:
		return false
	var director := _director()
	if director == null:
		return false
	if not bool(director.call("play", EAST_DOOR_ID, {"priority": 28})):
		return false
	# 这一秒是留给 98F/97F 怪物链的真实加载窗口（只预热表现层，不改编成）。
	if is_instance_valid(_host) and _host.has_method("prewarm_narrative_frontier"):
		_host.call("prewarm_narrative_frontier")
	return true


func east_door_light(on: bool) -> Dictionary:
	var door := east_door_node()
	if not is_instance_valid(door):
		return _optional("prologue.east_door_light：找不到东门。")
	if not on:
		door.show_status(RoomDoorStatus3D.SignalState.LOCKED, true, false)
		return _ok()
	# READY + 等待：门灯先亮，玩家一眼读出"这扇门马上要开"。
	door.show_status(RoomDoorStatus3D.SignalState.READY, true, true)
	return _ok()


func east_door_open(duration := EAST_DOOR_OPEN_SECONDS) -> Dictionary:
	var door := east_door_node()
	if not is_instance_valid(door):
		return _optional("prologue.east_door_open：找不到东门。")
	var opened := is_instance_valid(_host) and _host.has_method("open_narrative_east_transit") \
		and bool(_host.call("open_narrative_east_transit", door, duration))
	# 离开等待态；失败时门和连接器保持原状态，交给导演按普通失败收口。
	door.show_status(RoomDoorStatus3D.SignalState.NORMAL if door.is_openable() else RoomDoorStatus3D.SignalState.LOCKED, true, false)
	if not opened:
		return _failed("prologue.east_door_open：东门交通边未能开启。")
	_east_door_opened = true
	return _ok()


func _east_door_in_motion() -> bool:
	var door := east_door_node()
	return is_instance_valid(door) and door.is_in_motion()


func is_east_door_staged() -> bool:
	return _east_door_opened


# -------------------------------------------------------------------------
# 98F 门厅
# -------------------------------------------------------------------------

## 只从房间战斗所有者取演员：敌人不保证是房间模型的子节点。
func _lobby_actors() -> Array[Enemy3D]:
	if is_instance_valid(_host) and _host.has_method("get_room_encounter_enemies"):
		return _host.call("get_room_encounter_enemies", LOBBY_ROOM_ID)
	return []


func has_lobby_cast() -> bool:
	return _find_lobby_crt() != null and _lobby_zombie_nodes().size() == 3


func wake_lobby_crt() -> Dictionary:
	var crt := _find_lobby_crt()
	if crt == null or not is_instance_valid(_host) or not _host.has_method("wake_staged_ambush_crt"):
		return _optional("prologue.crt_wake：门厅的伪装电视不可用。")
	if not bool(_host.call("wake_staged_ambush_crt", LOBBY_ROOM_ID)):
		return _optional("prologue.crt_wake：电视未能启动开机相位。")
	var player := _player()
	if is_instance_valid(player):
		crt.rotation.y = _yaw_towards(crt.global_position, player.global_position)
	return _ok()


func turn_lobby_zombies() -> Dictionary:
	var player := _player()
	var zombies := _lobby_zombie_nodes()
	if not is_instance_valid(player) or zombies.is_empty():
		return _optional("prologue.zombies_turn：门厅演员不可用。")
	for zombie in zombies:
		zombie.rotation.y = _yaw_towards(zombie.global_position, player.global_position)
	_ambush_turned = true
	return _ok()


func begin_ambush_advance() -> Dictionary:
	if _ambush_released:
		return _ok()
	_ambush_origins.clear()
	_ambush_elapsed = 0.0
	_ambush_step = false
	for enemy in _lobby_actors():
		_ambush_origins[enemy.get_instance_id()] = enemy.global_position
	_ambush_released = true
	if is_instance_valid(_host) and _host.has_method("set_room_staged_ambush_released"):
		_host.call("set_room_staged_ambush_released", LOBBY_ROOM_ID, true)
	var director := _director()
	if director != null and director.has_method("resume_enemy_combat"):
		director.call("resume_enemy_combat", TRAP_ID)
	return _ok()


func tick_ambush(delta: float) -> void:
	if not _ambush_released or _ambush_step or _ambush_elapsed >= AMBUSH_STEP_TIMEOUT_S:
		return
	if _ambush_turned:
		for enemy in _lobby_actors():
			var origin: Variant = _ambush_origins.get(enemy.get_instance_id())
			if not (origin is Vector3) or enemy.ai_state != "chase":
				continue
			var motion: Vector3 = enemy.global_position - (origin as Vector3)
			if Vector2(motion.x, motion.z).length() > AMBUSH_STEP_M:
				_ambush_step = true
				return
	_ambush_elapsed = minf(_ambush_elapsed + delta, AMBUSH_STEP_TIMEOUT_S)
	if _ambush_elapsed >= AMBUSH_STEP_TIMEOUT_S:
		push_warning("[Prologue] P5 在 %.1f 秒内未观察到追击位移，回到玩法镜头。" % AMBUSH_STEP_TIMEOUT_S)


func get_last_ambush_outcome() -> String:
	return _last_ambush_outcome


func _find_lobby_crt() -> Enemy3D:
	for enemy in _lobby_actors():
		if enemy.enemy_kind == "crt_lasher":
			return enemy
	return null


func _lobby_zombie_nodes() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for enemy in _lobby_actors():
		if enemy.enemy_kind == "melee_chaser":
			result.append(enemy)
	return result


# -------------------------------------------------------------------------
# 工具
# -------------------------------------------------------------------------

## 开场枪是否真的落到了主枪槽。只读校验，不改任何状态 —— 装备本身由
## `scene.spawn_item(auto_equip=true)` 的正式地面拾取事务完成。
func has_starter_weapon() -> bool:
	var player := _player() as Player3D
	if not is_instance_valid(player):
		return false
	return str(player.get_equipped_weapon_item_for_slot(0).get("weapon_content_id", "")) == STARTER_ID


## 只展示已由既有奖励事务生成或恢复的那一个剧情道具，不赋予拾取或装备权限。
func reveal_starter_pickup() -> Dictionary:
	_release_starter_reveal()
	var room := _resolve_room(FACILITY_ROOM_ID)
	var player := _player()
	var anchor: Variant = resolve_anchor("prologue_weapon")
	if not is_instance_valid(room) or not is_instance_valid(player) or not (anchor is Vector3):
		return _optional("prologue.reveal_starter_pickup：场景锚点不可用。")
	var candidates: Array[GroundLootPickup3D] = []
	for value in get_tree().get_nodes_in_group("ground_loot_3d"):
		var pickup := value as GroundLootPickup3D
		if not is_instance_valid(pickup) or not room.is_ancestor_of(pickup) or pickup.is_pickup_accepted():
			continue
		if not bool(pickup.item_data.get("narrative_auto_equip", false)) or str(pickup.item_data.get("weapon_content_id", pickup.item_data.get("id", ""))) != STARTER_ID:
			continue
		var gap := pickup.global_position - (anchor as Vector3)
		if Vector2(gap.x, gap.z).length() <= 0.5 and absf(gap.y) <= 0.35:
			candidates.append(pickup)
	if candidates.size() != 1:
		if candidates.is_empty() and has_starter_weapon():
			return _ok() # 已拾取续档不复制展示物。
		return _optional("prologue.reveal_starter_pickup：未找到唯一的剧情地面道具。")
	var vision := player.find_child("PlayerVision3D", false, false)
	if not is_instance_valid(vision) or not vision.has_method("reveal_narrative_pickup") or not bool(vision.call("reveal_narrative_pickup", candidates[0])):
		return _optional("prologue.reveal_starter_pickup：视野表现接口不可用。")
	_starter_reveal_release = Callable(vision, "release_narrative_pickup_reveal").bind(candidates[0].get_instance_id())
	return _ok(_release_starter_reveal)


func _release_starter_reveal() -> void:
	var restore := _starter_reveal_release
	_starter_reveal_release = Callable()
	if restore.is_valid():
		restore.call()


func confirm_starter_weapon() -> Dictionary:
	_starter_confirmed = has_starter_weapon()
	_release_starter_reveal()
	return _ok() if _starter_confirmed else _failed("prologue.confirm_starter_weapon：主枪尚未拾取豌豆手枪。")


func _resolve_room(room_id: String) -> Node3D:
	if _host != null and _host.has_method("get_main_story_room"):
		return _host.call("get_main_story_room", room_id) as Node3D
	return null


func _resolve_art() -> Node3D:
	var room := _resolve_room(FACILITY_ROOM_ID)
	if room == null:
		return null
	return room.get_node_or_null("Art") as Node3D


func _find_in_art(node_name: String) -> Node3D:
	if not is_instance_valid(_art) or node_name.is_empty():
		return null
	var exact := _art.find_child(node_name, true, false) as Node3D
	if is_instance_valid(exact):
		return exact
	for value in _art.find_children("*%s*" % node_name, "Node3D", true, false):
		var node := value as Node3D
		if node != null:
			return node
	return null


func _resolve_npc() -> Node3D:
	if _host != null and _host.has_method("find_npc"):
		var npc := _host.call("find_npc", NPC_ID) as Node3D
		if npc != null:
			return npc
	if _art != null:
		for value in _art.find_children("*", "Node3D", true, false):
			var node := value as Node3D
			if str(node.get("npc_id")) == NPC_ID:
				return node
	return null


func _resolve_mask_pixels() -> MeshInstance3D:
	var player := _player()
	if player == null:
		return null
	var found := player.find_child("ExpressionPixels", true, false) as MeshInstance3D
	return found


func _resolve_mask_adapter() -> Node:
	var player := _player()
	if player == null:
		return null
	if not is_instance_valid(_mask_pixels):
		_mask_pixels = _resolve_mask_pixels()
	var pixels := _mask_pixels
	if pixels == null:
		return null
	# 面罩 prefab 的脚本挂在屏幕网格的祖先上（`ElectronicMaskExpression3D` 在根节点，
	# 网格是它的子节点 `Visual/ExpressionPixels`）。沿祖先找**实现 `apply_expression`
	# 的那一个**，不按节点名猜路径 —— 换一版面罩美术时路径会变，能力不会。
	var walker: Node = pixels
	while walker != null:
		if walker.has_method("apply_expression") and walker.has_method("bind_expression_system"):
			return walker
		walker = walker.get_parent()
	return null


## 面具是否带玻璃反光通道。按脚本成员判，不按节点名/版本号判。
func _mask_has_glass_channel(mask: Node) -> bool:
	for value in mask.get_property_list():
		if str((value as Dictionary).get("name", "")) == "glass_reflection_strength":
			return true
	return false


## 取黑玻璃曲面上投影的中心和真实面部坐标轴，而不是角色或附件的空节点原点。
func _mask_screen_point() -> Variant:
	var mask := _resolve_mask_adapter()
	var shell := mask.get_node_or_null("Visual/MaskShell") as MeshInstance3D if mask != null else null
	if shell == null:
		return null
	return {"position": shell.to_global(Vector3(0.0, 0.255, -0.3315)), "basis": shell.global_basis.orthonormalized()}


func _mask_view_point(distance: float, lift: float) -> Variant:
	var screen: Variant = _mask_screen_point()
	if not (screen is Dictionary):
		return null
	var frame: Dictionary = screen
	var basis: Basis = frame["basis"]
	return (frame["position"] as Vector3) - basis.z * distance + basis.y * lift


func _lobby_center(nodes: Array[Node3D], lift: float) -> Variant:
	if nodes.is_empty():
		return null
	var sum := Vector3.ZERO
	for node in nodes:
		sum += node.global_position
	return sum / float(nodes.size()) + Vector3.UP * lift


func _facility_center() -> Vector3:
	var room := _resolve_room(FACILITY_ROOM_ID)
	return room.global_position if room != null else Vector3.ZERO


func _player() -> Node3D:
	if _host == null or not _host.has_method("get_narrative_player"):
		return null
	return _host.call("get_narrative_player") as Node3D


func _director() -> Node:
	return get_node_or_null("/root/NarrativeDirector")


func _yaw_towards(from: Vector3, to: Vector3) -> float:
	var delta := to - from
	return atan2(-delta.x, -delta.z)


## 返回结构与 `MainStoryChapter3D._ok()` / `_degraded()` / `_failed()` **必须一致**。
##
## ⚠️ 2026-12-07 真机 bug：这里原先是 `{"status": "ok"}`，只带一个字符串状态。
## 但 `NarrativeDirector3D._dispatch_cue()` 判的是 `bool(result.get("ok", false))`、
## 降级判的是 `bool(result.get("degraded", false))` —— 两个键都不存在 ⇒
## **每一条 `story.prologue.*` cue 都被当成失败**，而 `story.*` 的失败是致命的
## （`abort:story_cue_failed`）。后果正是业主报的三件事：
## 复位存档后不播面罩影片、角色不坐到二楼、整段 P1 一帧都没演。
## `MainStoryChapter3D` 一直返回正确结构，所以 3.1—3.3 没事，只有开场段全灭。
func _ok(restore := Callable()) -> Dictionary:
	return {"ok": true, "degraded": false, "reason": "", "restore": restore}


## 导演会中止所有 ok=false 的 story cue。可选镜头故障应诊断，但仍完成原时间轴。
func _optional(reason: String, restore := Callable()) -> Dictionary:
	push_warning("[Prologue] %s" % reason)
	return {"ok": true, "degraded": true, "reason": reason, "restore": restore}


func _degraded(reason: String) -> Dictionary:
	return {"ok": false, "degraded": true, "reason": reason, "restore": Callable()}


func _failed(reason: String) -> Dictionary:
	return {"ok": false, "degraded": false, "reason": reason, "restore": Callable()}
