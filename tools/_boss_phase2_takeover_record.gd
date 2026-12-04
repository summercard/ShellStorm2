extends Node
## 二阶段「平台接管」过场真实渲染取证。
##
## 不伪造演出：只把玩家送进正式 Boss 房、生成正式 Monitor002，然后调
## `PlatformSentinelEncounter3D.monitor_defeated()` —— 也就是玩家把 Boss
## 打空血后引擎回调的那一步；此后 `_tick_takeover` 自己按 0.25 s 延迟
## `NarrativeDirector.play("nar_main_032_platform_takeover")`，镜头、屏组后撤、
## 臂击、大屏点火全部走正式 cue 链。
##
## 用法（工程外输出目录）：
##   SHELLSTORM_PHASE2_OUT=/abs/out \
##     /Applications/Godot.app/Contents/MacOS/Godot --path . \
##     --resolution 1280x720 --fixed-fps 30 \
##     --quit-after 30000 tools/_boss_phase2_takeover_record.tscn
##
## `--fixed-fps 30` 让逻辑 delta 恒为 1/30，抓到的帧与剧本时间一一对应；
## 不写 Movie Maker 是因为它会把场景生成期的几十秒黑屏一起录进去。

const MAP: PackedScene = preload("res://scenes/ExpeditionLevel01_3D.tscn")
const TAKEOVER := "nar_main_032_platform_takeover"
const SEED := 77001199
const MAX_SECONDS := 60.0

var _out := ""
var _frames_dir := ""
var _tower: TowerDescent3D
var _fight: PlatformSentinelEncounter3D
var _frame := 0
var _start_frame := 0
var _trace: Array[String] = []
var _fail_reason := ""


func _ready() -> void:
	_out = OS.get_environment("SHELLSTORM_PHASE2_OUT").strip_edges()
	if _out.is_empty() or not _out.is_absolute_path():
		push_error("[phase2] 缺 SHELLSTORM_PHASE2_OUT（必须是绝对路径）")
		get_tree().quit(2)
		return
	_frames_dir = _out.path_join("f")
	DirAccess.make_dir_recursive_absolute(_frames_dir)
	call_deferred("_run")


func _run() -> void:
	BaseManager.data = BaseData.new()
	BaseManager.replace_narrative_history_for_test({})
	BaseManager.save_path = "user://boss_phase2_record.json"
	NarrativeDirector.reset_for_test()

	_tower = MAP.instantiate() as TowerDescent3D
	_tower.test_mode = true
	_tower.force_main_story_for_test = true
	_tower.run_seed_override = SEED
	var mounted := {"generated": false, "started": false}
	_tower.connect("generation_completed", func(_s: Dictionary) -> void: mounted.generated = true)
	_tower.connect("gameplay_started", func(_r: String) -> void: mounted.started = true)
	add_child(_tower)
	var deadline := Time.get_ticks_msec() + 90000
	while (not mounted.generated or not mounted.started) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not mounted.started:
		_fail("场景 90 秒内未进入 gameplay_started")
		return
	await get_tree().physics_frame

	var room := _tower.get_main_story_room("boss") as DungeonRoom3D
	if room == null:
		_fail("远征01 没有 boss 房")
		return
	room.ensure_shell_built()
	room.ensure_detail_built()
	_fight = _tower._bind_platform_sentinel(room)
	if _fight == null:
		_fail("正式装配没有产出战斗台 encounter")
		return
	_tower.player.global_position = _fight.to_global(Vector3(0.0, 0.08, 26.0))
	_tower.player.set("velocity", Vector3.ZERO)
	_tower._on_room_entered(room)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# 本台只播这一条：其余自动触发全部解除，避免别的剧情插进来抢镜头。
	NarrativeDirector.reset_for_test()
	for entry in NarrativeCatalog.all_ids():
		NarrativeDirector.disarm(str(entry))
	NarrativeDirector.bind_dungeon_for_test(_tower)
	NarrativeDirector.set_process(true)

	var boss := _tower.get_main_story_boss() as Enemy3D
	if boss == null:
		_fail("Boss 房里没有正式 Monitor002")
		return
	boss.set_runtime_active(true)
	await get_tree().physics_frame
	print("PHASE2_BOSS ", boss.name, " hp=", boss.current_hp, "/", boss.max_hp, " stage_before=", _fight.stage)
	_fight.monitor_defeated(boss)
	print("PHASE2_STAGE_AFTER_DEFEAT ", _fight.stage)

	# 交给 encounter 自己在 0.25 s 后 play；本台只等它真的起播。
	deadline = Time.get_ticks_msec() + 15000
	while NarrativeDirector.active_id() != TAKEOVER and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if NarrativeDirector.active_id() != TAKEOVER:
		_fail("TAKEOVER 未起播，当前 active=%s" % NarrativeDirector.active_id())
		return
	print("PHASE2_PLAYING at=%.3f" % NarrativeDirector.active_time())
	await _record()


func _record() -> void:
	# 交给 Movie Maker 出图时本台不自己存帧，只记起播帧号，供 ffmpeg 裁掉
	# 场景生成期的黑屏。
	_start_frame = Engine.get_frames_drawn()
	print("PHASE2_START_FRAME ", _start_frame)
	# `--fixed-fps 30` 下逻辑时间恒等于 帧号/30，与真实耗时无关（PNG 写盘
	# 会让真实帧率掉到个位数），所以上限按逻辑帧算，不按墙钟。
	var max_frames := int(MAX_SECONDS * 30.0)
	var tail := 0
	while true:
		await RenderingServer.frame_post_draw
		_frame = Engine.get_frames_drawn() - _start_frame
		if _frame % 30 == 0 and _trace.size() < 64:
			_trace.append("%d t=%.3f" % [_frame, NarrativeDirector.active_time()])
		# 只认这一条：TAKEOVER 收口后导演可能立刻接上别的剧情（本台已 disarm
		# 自动触发，但 Boss 房消费链仍会续播），不能再录进去。
		if NarrativeDirector.active_id() != TAKEOVER:
			tail += 1
			if tail >= 12:
				break
		else:
			tail = 0
		if _frame > max_frames:
			_fail_reason = "frame_cap"
			break
	print("PHASE2_END_FRAME ", Engine.get_frames_drawn())
	_report()


func _fail(message: String) -> void:
	push_error("[phase2] " + message)
	_fail_reason = "error: " + message
	_report()


func _report() -> void:
	var payload := {
		"narrative_id": TAKEOVER,
		"frames": _frame,
		"start_frame": _start_frame,
		"fps": 30,
		"fail_reason": _fail_reason,
		"trace": _trace,
		"rear_screens": _rear_state(),
	}
	var file := FileAccess.open(_out.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(payload, "  "))
	print("PHASE2_DONE frames=%d reason=%s rear=%s" % [_frame, _fail_reason, _rear_state()])
	NarrativeDirector.abort("record_cleanup")
	get_tree().quit(0 if _frame > 30 else 1)


func _rear_state() -> String:
	if _fight == null or _fight.deck == null:
		return "none"
	return "retracted" if _fight.deck.rear_screens_are_retracted() else "rest"
