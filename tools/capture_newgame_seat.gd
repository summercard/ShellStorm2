extends Node
## P1 隔离验收：无头验证完整时间轴；实机额外捕获影像。

const SHOTS := [
	[1.5, "01_fullscreen"],
	[18.30, "02_reveal_start"],
	[19.35, "03_mask_movie"],
	[20.60, "04_black_glass"],
	[21.65, "05_surprised"],
	[22.35, "06_question"],
	[23.30, "07_neutral"],
	[25.45, "08_seat_turn"],
	[26.48, "09_dismounted"],
	[27.45, "10_unlocked"],
	[28.55, "11_finished"],
]

var _headless := false
var _out_dir := ""
var _start_ms := 0
var _tower: Node
var _prologue: MainStoryPrologue3D
var _player: Player3D
var _fixture_room: Node3D
var _failures := 0


func _ready() -> void:
	if not _guard_isolation():
		printerr("P1_CAPTURE_REFUSED：需要外置的一次性探针目录、匹配的 APPDATA/LOCALAPPDATA 和全新存档。")
		get_tree().quit(2)
		return
	_headless = DisplayServer.get_name() == "headless"
	print("P1_CAPTURE renderer=%s driver=%s display=%s user_data=%s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(), DisplayServer.get_name(), OS.get_user_data_dir()])
	if "--p1-fixture" in OS.get_cmdline_user_args():
		await _start_fixture()
	else:
		var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
		if scene == null:
			printerr("P1_CAPTURE：正式塔楼场景加载失败。")
			get_tree().quit(1)
			return
		_tower = scene.instantiate()
		add_child(_tower)
	_start_ms = Time.get_ticks_msec()
	while NarrativeDirector.active_id() != "nar_main_000_mask_wake":
		await get_tree().process_frame
		if Time.get_ticks_msec() > _start_ms + 45000:
			printerr("P1_CAPTURE：P1 未启动，当前=%s" % NarrativeDirector.active_id())
			get_tree().quit(1)
			return
	_start_ms = Time.get_ticks_msec()
	for shot in SHOTS:
		await _wait_for_cue_time(float(shot[0]))
		if not _headless:
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			_check(image.save_png(_out_dir.path_join(str(shot[1]) + ".png")) == OK, "截图写入 %s" % shot[1])
		_report(str(shot[1]), float(shot[0]))
	print("P1_CAPTURE_FAILURES=%d DISPATCH=%s" % [_failures, str(NarrativeDirector.get("_dispatch_log"))])
	get_tree().quit(0 if _failures == 0 else 1)


## 正式场景加载受其他楼层素材影响时，仍用原版模型、碰撞、角色和导演验证 P1。
func _start_fixture() -> void:
	_fixture_room = Node3D.new()
	add_child(_fixture_room)
	var art := (load("res://assets/art/environments/tower_zones/base/runtime/zone_base.tscn") as PackedScene).instantiate()
	_fixture_room.add_child(art)
	_player = (load("res://scenes/Player3D.tscn") as PackedScene).instantiate() as Player3D
	_fixture_room.add_child(_player)
	var lighting := WorldEnvironment.new()
	lighting.environment = Environment.new()
	lighting.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lighting.environment.ambient_light_color = Color(0.68, 0.78, 0.93)
	lighting.environment.ambient_light_energy = 0.45
	_fixture_room.add_child(lighting)
	_prologue = MainStoryPrologue3D.new()
	add_child(_prologue)
	_prologue.setup(self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var spot: Variant = _prologue.get_opening_spawn_point()
	if not (spot is Vector3):
		printerr("P1_FIXTURE：未找到安全落脚点")
		return
	_player.global_position = spot
	_player.clear_weapon()
	_player.camera.position = Vector3(2.3, 3.1, 3.4)
	_player.camera.look_at(_player.global_position + Vector3(0.0, 1.0, -1.0))
	_player.camera_feedback.configure(_player)
	NarrativeDirector.bind_dungeon_for_test(self)
	_prologue.play_intro()


func get_main_story_room(id: String) -> Node3D:
	return _fixture_room if id == "facility" else null


func get_narrative_player() -> Node3D:
	return _player


func get_main_story_controller() -> Node:
	return self


func call_instruction(action: String, params: Dictionary) -> Dictionary:
	return _prologue.call_instruction(action.trim_prefix("prologue."), params)


func resolve_anchor(id: String) -> Variant:
	return _prologue.resolve_anchor(id)


func should_end_narrative(id: String) -> bool:
	return id == MainStoryPrologue3D.INTRO_ID and _prologue.is_intro_complete()


func can_commit_narrative(_id: String, _reason: String) -> bool:
	return false # 夹具只验证表现，不写历史。


func _guard_isolation() -> bool:
	# 本场景绝不重置存档。Autoload 隔离由进程启动前的环境变量建立，这里再验实际路径。
	_start_ms = Time.get_ticks_msec()
	var project := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
	var probes := project.get_base_dir().path_join("ShellStorm2-work/probes").to_lower()
	var raw_root := OS.get_environment("SS2_P1_PROBE_ROOT").replace("\\", "/")
	if not raw_root.is_absolute_path():
		return false
	var probe := raw_root.simplify_path().trim_suffix("/").to_lower()
	if probe.get_base_dir() != probes:
		return false
	var app := OS.get_environment("APPDATA").replace("\\", "/").simplify_path().to_lower()
	var local := OS.get_environment("LOCALAPPDATA").replace("\\", "/").simplify_path().to_lower()
	var userdata := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	if app != probe.path_join("appdata") or local != probe.path_join("localappdata") or not userdata.begins_with(app + "/"):
		return false
	if BaseManager.has_method("should_start_on_rooftop") and not BaseManager.should_start_on_rooftop():
		return false
	_out_dir = raw_root.simplify_path().path_join("shots")
	return DirAccess.make_dir_recursive_absolute(_out_dir) == OK


func _wait_for_cue_time(target: float) -> void:
	while Time.get_ticks_msec() - _start_ms < 42000:
		if NarrativeDirector.active_id() != "nar_main_000_mask_wake":
			return
		var active: Dictionary = NarrativeDirector.get("_active")
		if float(active.get("t", -1.0)) >= target:
			return
		await get_tree().process_frame


func _report(label: String, at: float) -> void:
	var prologue := _tower.get_node_or_null("MainStoryChapter3D/MainStoryPrologue3D") as MainStoryPrologue3D if _tower != null else _prologue
	var player := _tower.get("player") as Player3D if _tower != null else _player
	if prologue == null or player == null:
		_check(false, "主角和序章控制器存在")
		return
	var seated := bool(prologue.get("_seated"))
	var chair := prologue.get("_chair") as PushableSeat3D
	var pose := player.avatar.get_narrative_pose_snapshot()
	var mask := prologue.call("_resolve_mask_adapter") as Node3D
	var clip := str(pose.get("clip", ""))
	var expr := str(mask.get("current_expression")) if mask != null else ""
	var power := float(mask.get("cinematic_screen_power")) if mask != null else -1.0
	var movie := prologue.get("_mask_movie_player") as VideoStreamPlayer
	var layer := prologue.get("_mask_movie_layer") as CanvasLayer
	var movie_pos := movie.stream_position if movie != null else -1.0
	var shade := prologue.get("_mask_shell_material") as ShaderMaterial
	var weight: Variant = shade.get_shader_parameter("movie_weight") if shade != null else null
	var reflection := float(weight) if weight != null else 0.0
	print("P1_SHOT %s t=%.2f chair=%s seated=%s pos=%s yaw=%.2f swivel=%.2f clip=%s expression=%s power=%.2f movie=%.2f reflection=%.2f lock=%s floor=%s mask_frame=%s camera=%s diagnostic=%s" % [label, at, chair.global_position if chair != null else Vector3.INF, seated, player.global_position, player.aim_yaw, chair.swivel_pivot.rotation.y if chair != null else 0.0, clip, expr, power, movie_pos, reflection, player.input_locked, player.is_on_floor(), prologue.resolve_anchor("mask_screen"), player.camera.global_position, str(prologue.get("_mask_movie_diagnostic"))])
	if at < 26.0:
		_check(seated and chair != null and chair.rider == player and player.global_position.is_equal_approx(chair.get_seat_position()), "主角固定在真实座位 %s" % label)
		_check(clip == "seated" and bool(pose.get("pose_lock_enabled", false)) and player.input_locked, "坐姿锁定 %s" % label)
		if chair != null:
			var face := -chair.swivel_pivot.global_basis.x.normalized()
			var actor_face := Vector3.FORWARD.rotated(Vector3.UP, player.aim_yaw)
			_check(actor_face.dot(face) > 0.98, "椅子与主角同向 %s" % label)
	else:
		var floor_point: Variant = prologue.get_opening_spawn_point()
		_check(not seated and floor_point is Vector3 and player.global_position.distance_to(floor_point) < 0.12 and player.is_on_floor(), "玩家真实落到可走阁楼 %s" % label)
	if label == "01_fullscreen":
		_check((movie == null and _headless) or (movie_pos > 0.0 and layer != null and layer.visible), "实机全屏影片 / 无头不解码")
	if label == "03_mask_movie":
		_check(power == 0.0 and (_headless or (movie_pos > 0.0 and layer != null and not layer.visible and reflection == 1.0)), "同一影片在未上电的 3D 玻璃上")
	if label == "04_black_glass":
		_check(power == 0.0 and movie == null and reflection == 0.0, "影片退出后保留熄屏间拍")
	if label in ["05_surprised", "06_question", "07_neutral"]:
		_check(power > 0.0 and expr == label.substr(3), "三段表情：%s" % label)
	if label == "09_dismounted":
		_check(player.input_locked and player.collision_layer != 0, "先离座恢复碰撞，再归还输入")
	if label == "10_unlocked":
		_check(not player.input_locked and prologue.is_intro_complete(), "P1 完成且输入归还")
	if label == "11_finished":
		var dispatch: Array = NarrativeDirector.get("_dispatch_log")
		var ended := dispatch.any(func(line: Variant) -> bool: return str(line) == "finish:flow.end")
		_check(ended and not dispatch.has("finish:abort:story_cue_failed"), "导演正常结束 P1")


func _check(success: bool, label: String) -> void:
	if not success:
		_failures += 1
		printerr("P1_ASSERT_FAIL %s" % label)
