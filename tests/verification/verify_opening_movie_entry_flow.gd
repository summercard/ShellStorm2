extends Node
## 新档直接进入 99F 二楼 P1；旧档仍走主页分流，旧影片页保留无头自交接护栏。
## 不直接加载 .ogv；Godot headless 可能因影片解码挂死。真实播放与画面转场另验。
## Windows 直跑须在启动 Godot 前设置独立的 APPDATA / LOCALAPPDATA（见下方护栏）。

const P1_ID := "nar_main_000_mask_wake"
const MOVIE_PATH := "res://assets/movie/opening_mv.ogv"
const MOVIE_SCENE_PATH := "res://scenes/ui/OpeningMovieScreen3D.tscn"
const MAIN_ENTRY_SCENE_PATH := "res://scenes/ui/MainEntryScreen3D.tscn"
const TOWER_SCENE := preload("res://scenes/TowerDescent3D.tscn")
const STARTUP_SCENE := preload("res://scenes/StartupLoadingScreen.tscn")

var _failures: Array[String] = []
var _p1_starts := 0
var _p1_results: Array[String] = []


func _ready() -> void:
	var rendered := DisplayServer.get_name() != "headless"
	if not _has_isolated_profile():
		push_error("须在启动 Godot 前隔离用户目录。")
		get_tree().quit(2)
		return
	if FileAccess.file_exists(BaseManager.save_path) or BaseManager.is_tutorial_completed() \
			or not BaseManager.get_active_run_checkpoint().is_empty() or BaseManager.has_narrative_completed(P1_ID):
		push_error("开场回归需要全新隔离档，不复位既有探针档。")
		get_tree().quit(2)
		return
	_verify_movie_asset()
	if rendered:
		await _verify_rendered_startup_and_skip()
	else:
		await _verify_legacy_overlay_self_aborts_in_headless()
		_verify_entry_routing()
		await _verify_p1_cold_start()
	_report()


func _has_isolated_profile() -> bool:
	var user := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	var suite_dir := OS.get_environment("SHELLSTORM_VERIFICATION_USER_DIR_NAME").to_lower()
	if OS.get_name() != "Windows":
		return suite_dir.begins_with("shellstorm2verification_") and user.get_file() == suite_dir
	var app := OS.get_environment("APPDATA").replace("\\", "/").simplify_path().to_lower()
	var local := OS.get_environment("LOCALAPPDATA").replace("\\", "/").simplify_path().to_lower()
	var root := app.get_base_dir()
	return app.is_absolute_path() and app.get_file() == "appdata" and local == root.path_join("localappdata") \
		and (root.get_file().begins_with("shellstorm-verification.") or "/shellstorm2-work/probes/" in root + "/") \
		and user.begins_with(app + "/")


func _verify_movie_asset() -> void:
	_check(ResourceLoader.exists(MOVIE_PATH), "开场影片未注册为可用运行资产")
	var file := FileAccess.open(MOVIE_PATH, FileAccess.READ)
	_check(file != null and file.get_length() > 0, "开场影片不存在、打不开或为空")
	if file != null:
		file.close()


func _verify_entry_routing() -> void:
	var tower := TowerDescent3D.new()
	tower.return_scene_path = GameDesignConfig.MAIN_SCENE
	tower.set("_entry_context", _main_entry_context())
	_check(bool(tower.call("_should_open_new_game_in_master_office")), "新档冷启动没有选择 P1 出生分支")
	_check(not bool(tower.call("_should_play_opening_movie")), "新档不应再选择独立影片页")
	tower.call("_install_main_entry_screen")
	_check(tower.get("_main_entry_screen") == null and not tower.is_opening_movie_active(),
		"headless 新档不应安装独立影片页或主页")

	# 只用内存标记模拟无 P1 历史的旧档；恢复后再启动正式塔楼。
	BaseManager.data.tutorial_completed = true
	_check(not bool(tower.call("_should_open_new_game_in_master_office")), "旧档没有 P1 历史也不可重走新档分支")
	_check(bool(tower.call("_entry_context_requests_main_entry")), "旧档冷启动仍应请求主页")
	var overlay := tower.call("_main_entry_overlay_scene") as PackedScene
	_check(overlay != null and overlay.resource_path == MAIN_ENTRY_SCENE_PATH, "旧档冷启动未选中原主菜单场景")
	_check(not bool(tower.call("_should_play_opening_movie")), "旧档不应选择独立影片页")
	tower.call("_install_main_entry_screen")
	_check(tower.get("_main_entry_screen") == null and not tower.is_opening_movie_active(),
		"headless 守卫必须拦住旧档原本会安装的主菜单")

	var gameplay := _main_entry_context()
	gameplay["kind"] = GameEntryFlow.KIND_GAMEPLAY
	gameplay["show_main_entry"] = false
	gameplay["reason"] = GameEntryFlow.REASON_SCENE_REENTRY
	tower.set("_entry_context", gameplay)
	_check(not bool(tower.call("_entry_context_requests_main_entry")) \
		and not bool(tower.call("_should_play_opening_movie")), "旧档局内重入不应安装任何入口层")
	BaseManager.data.tutorial_completed = false

	var death := _main_entry_context()
	death["spawn_target"] = GameEntryFlow.SPAWN_BASE_99F
	death["reason"] = GameEntryFlow.REASON_DEATH_RETURN_99F
	tower.set("_entry_context", death)
	_check(not bool(tower.call("_should_open_new_game_in_master_office")) \
		and not bool(tower.call("_should_play_opening_movie")), "显式落 99F 的死亡返城不能触发 P1 或独立影片")
	tower.expedition_mode = true
	tower.set("_entry_context", _main_entry_context())
	_check(not bool(tower.call("_should_open_new_game_in_master_office")) \
		and not bool(tower.call("_should_play_opening_movie")), "远征不能触发塔楼 P1 或独立影片")
	tower.free()


func _verify_rendered_startup_and_skip() -> void:
	NarrativeDirector.narrative_started.connect(_on_narrative_started)
	NarrativeDirector.narrative_finished.connect(_on_narrative_finished)
	var startup := STARTUP_SCENE.instantiate() as StartupLoadingScreen
	get_tree().root.add_child.call_deferred(startup)
	var deadline := Time.get_ticks_msec() + 90_000
	var last := 0.0
	var monotonic := true
	var held := true
	var input_held := true
	var saw_warmup := false
	var saw_full := false
	while is_instance_valid(startup) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if not is_instance_valid(startup):
			break
		var bar := startup.get_node_or_null("Root/Progress") as ProgressBar
		if bar == null:
			continue
		monotonic = monotonic and bar.value >= last
		held = held and _p1_starts == 0
		var staged_tower := get_tree().current_scene as TowerDescent3D
		if is_instance_valid(staged_tower) and staged_tower.is_startup_world_ready() and last >= 75.0:
			input_held = input_held and staged_tower.player.input_locked
		last = bar.value
		saw_warmup = saw_warmup or (last > 80.0 and last < 100.0)
		saw_full = saw_full or last == 100.0
	_check(monotonic and saw_warmup and saw_full and held and input_held and not is_instance_valid(startup),
		"正式 Loading 进度要经过预热、到达 100%，撤页前保持锁控且 P1 不得起播")
	var tower := get_tree().current_scene as TowerDescent3D
	if not is_instance_valid(tower):
		_check(false, "Loading 未交接到塔楼")
		return
	var chapter := tower.get_main_story_controller()
	var prologue := chapter.get_node_or_null("MainStoryPrologue3D") as MainStoryPrologue3D if chapter != null else null
	if prologue == null:
		_check(false, "塔楼未装配 P1 控制器")
		return
	var hint: Label
	var movie: VideoStreamPlayer
	deadline = Time.get_ticks_msec() + 20_000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		hint = prologue.get("_movie_skip_hint") as Label
		movie = prologue.get("_mask_movie_player") as VideoStreamPlayer
		if is_instance_valid(movie) and movie.stream_position > 0.0 and is_instance_valid(hint):
			break
	_check(is_instance_valid(movie) and movie.stream_position > 0.0 and _p1_starts == 1,
		"Loading 结束后，正式 CG 输出实际视频帧并仅起播一次")
	if not is_instance_valid(hint):
		_check(false, "未构建 CG 跳过提示")
		return
	_check(not hint.visible, "CG 跳过提示初始隐藏")
	_send_key(KEY_SPACE, true)
	await get_tree().create_timer(0.2).timeout
	_send_key(KEY_SPACE, false)
	_check(not hint.visible and is_instance_valid(movie) and movie.is_playing(), "空格不能唤出提示或立即跳过")
	_send_key(KEY_ESCAPE, true)
	_send_key(KEY_ESCAPE, false)
	await get_tree().process_frame
	_check(hint.visible and not get_tree().paused and is_equal_approx(hint.anchor_right, 1.0)
		and is_equal_approx(hint.anchor_bottom, 1.0), "Esc 唤出右下提示，不触发全局暂停")
	_send_key(KEY_SPACE, true)
	await get_tree().create_timer(0.3).timeout
	_send_key(KEY_SPACE, false)
	await get_tree().process_frame
	_check(is_instance_valid(movie) and movie.is_playing() and is_zero_approx(float(prologue.get("_movie_skip_elapsed"))),
		"不足一秒松开不跳，并清空本次计时")
	_send_key(KEY_SPACE, true)
	await get_tree().create_timer(1.2).timeout
	_send_key(KEY_SPACE, false)
	_check(prologue.get("_mask_movie_player") == null and prologue.get("_movie_skip_hint") == null
		and NarrativeDirector.active_id() == P1_ID and NarrativeDirector.active_time() >= 20.2
		and not BaseManager.has_narrative_completed(P1_ID), "长按只跳过影片，P1 唤醒仍在进行")
	deadline = Time.get_ticks_msec() + 20_000
	while _p1_results.is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_p1_results == ["flow.end"] and not tower.player.input_locked
		and tower.player.get("_narrative_chair") == null and BaseManager.is_tutorial_completed()
		and int(BaseManager.get_narrative_history(P1_ID).get("completed_count", 0)) == 1,
		"跳过后仍正常下椅、还控并只写一次 P1 完成历史")


func _send_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _verify_p1_cold_start() -> void:
	NarrativeDirector.narrative_started.connect(_on_narrative_started)
	NarrativeDirector.narrative_finished.connect(_on_narrative_finished)
	var tower := TOWER_SCENE.instantiate() as TowerDescent3D
	add_child(tower)
	var start_deadline := Time.get_ticks_msec() + 30_000
	var prologue: MainStoryPrologue3D
	while Time.get_ticks_msec() < start_deadline:
		await get_tree().process_frame
		var chapter := tower.get_main_story_controller()
		if chapter != null:
			prologue = chapter.get_node_or_null("MainStoryPrologue3D") as MainStoryPrologue3D
		if (prologue != null and bool(prologue.get("_mask_movie_started"))) or not _p1_results.is_empty():
			break
	_check(_p1_starts == 1 and NarrativeDirector.active_id() == P1_ID,
		"真实新档应开始一次 P1，且没有提前结束：%s" % str(NarrativeDirector.dispatch_log()))
	if prologue == null or NarrativeDirector.active_id() != P1_ID:
		return
	_check(tower.is_new_game_opening_run() and tower.get_current_room_id() == "facility",
		"正式 P1 必须从 99F 基地开启")
	var room := tower.get_main_story_room("facility")
	var chair := tower.player.get("_narrative_chair") as PushableSeat3D
	_check(room != null and chair != null and room.is_ancestor_of(chair) and chair.rider == tower.player \
		and tower.player.global_position.y > room.global_position.y + 1.5 and tower.player.input_locked,
		"P1 应让玩家在基地二楼的剧情椅上落座并锁定输入")
	_check(tower.player.get_equipped_weapon_item_for_slot(0).is_empty(), "P1 开场主枪槽应为空")
	_check(tower.get("_main_entry_screen") == null and not tower.is_opening_movie_active(), "P1 不应叠装独立入口页")
	_check(not BaseManager.is_tutorial_completed() and not BaseManager.has_narrative_completed(P1_ID) \
		and not bool(tower.get("_runtime_persistence_active")) and BaseManager.get_active_run_checkpoint().is_empty() \
		and not BaseManager.flush_runtime_checkpoint("verify_p1_before_completion"),
		"P1 完成前不可消费新档资格、挂接存档提供者或写入运行时检查点")

	var decoded_in_headless := false
	var finish_deadline := Time.get_ticks_msec() + 55_000
	while Time.get_ticks_msec() < finish_deadline:
		decoded_in_headless = decoded_in_headless or prologue.get("_mask_movie_player") != null \
			or prologue.get("_mask_movie_layer") != null
		if not _p1_results.is_empty():
			break
		await get_tree().process_frame
	_check(not decoded_in_headless and str(prologue.get("_mask_movie_diagnostic")).begins_with("headless"),
		"P1 在 headless 中应报告跳过解码，全程不建播放器或影片层")
	_check(_p1_results == ["flow.end"], "P1 应走完正式时间轴，而非跳过/中止：%s" % str(_p1_results))
	var log := NarrativeDirector.dispatch_log()
	var movie_cues := 0
	for entry in log:
		if entry.ends_with(" story.prologue.mask_movie"):
			movie_cues += 1
	_check(movie_cues == 2, "P1 时间轴应该恰好派发一次影片打开与一次关闭")
	_check(not tower.player.input_locked and tower.player.get("_narrative_chair") == null \
		and (chair == null or chair.rider == null), "P1 结束必须放开玩家和椅子")
	_check(not prologue.should_play_intro() and _p1_starts == 1, "同一新档进场不能重播 P1")
	_check(int(BaseManager.get_narrative_history(P1_ID).get("completed_count", 0)) == 1 \
		and BaseManager.is_tutorial_completed() and bool(tower.get("_runtime_persistence_active")),
		"P1 完成后应只写一次历史、完成教程并注册正式存档提供者")
	_check(BaseManager.flush_runtime_checkpoint("verify_p1_completed"), "正式 P1 后可保存运行时检查点")
	tower.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	BaseManager.data = BaseData.new()
	BaseManager.load_base()
	_check(int(BaseManager.get_narrative_history(P1_ID).get("completed_count", 0)) == 1 \
		and BaseManager.is_tutorial_completed() and not BaseManager.get_active_run_checkpoint().is_empty(),
		"P1 完成历史、教程资格和检查点须可从磁盘恢复")
	GameEntryFlow.request_main_entry(GameEntryFlow.REASON_COLD_START)
	var resumed := TOWER_SCENE.instantiate() as TowerDescent3D
	add_child(resumed)
	for _frame in 30:
		await get_tree().process_frame
	_check(resumed.is_main_story_gameplay_started() and not resumed.is_new_game_opening_run() and _p1_starts == 1,
		"旧档冷启动模拟重登后不能补播 P1")
	resumed.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _verify_legacy_overlay_self_aborts_in_headless() -> void:
	var scene := load(MOVIE_SCENE_PATH) as PackedScene
	if scene == null:
		_failures.append("旧开场影片层场景加载失败：%s" % MOVIE_SCENE_PATH)
		return
	var screen := scene.instantiate() as OpeningMovieScreen3D
	if screen == null:
		_failures.append("旧开场影片层不是 OpeningMovieScreen3D")
		return
	var finished_count := [0]
	screen.transition_finished.connect(func() -> void: finished_count[0] += 1)
	add_child(screen)
	# _ready 同步发出交接并 queue_free，所以立即取快照，不等帧。
	var snapshot := screen.get_entry_snapshot()
	_check(finished_count[0] == 1, "旧影片页未恰好发出一次无头交接")
	_check(bool(snapshot.get("finished", false)), "旧影片页未结束")
	_check(not bool(snapshot.get("started", false)), "旧影片页在 headless 启动了视频")
	_check(not bool(snapshot.get("player_input_locked", false)), "旧影片页交接后仍锁输入")
	_check(not bool(snapshot.get("skip_hint_visible", false)), "旧影片页交接后仍显示跳过提示")
	await get_tree().process_frame
	_check(not is_instance_valid(screen) or not screen.is_inside_tree(), "旧影片页交接后没有自移除")


func _on_narrative_started(id: String) -> void:
	if id == P1_ID:
		_p1_starts += 1


func _on_narrative_finished(id: String, reason: String) -> void:
	if id == P1_ID:
		_p1_results.append(reason)


func _main_entry_context() -> Dictionary:
	return {
		"request_id": 0,
		"kind": GameEntryFlow.KIND_MAIN_ENTRY,
		"reason": GameEntryFlow.REASON_COLD_START,
		"spawn_target": GameEntryFlow.SPAWN_SAVED_PROGRESS,
		"show_main_entry": true,
	}


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _report() -> void:
	if _failures.is_empty():
		print("OPENING_MOVIE_ENTRY_OK: P1 at the 99F loft, old-save menu routing and legacy headless guard")
		get_tree().quit(0)
		return
	for failure in _failures:
		push_error(failure)
	get_tree().quit(1)
