extends Node3D
## 剧情系统验收：剧本解析 + 时间轴派发 + 四时机收口 + 与既有系统的接管/归还。
##
## 三层，各自独立判死：
##   A 静态 —— 目录登记 / JSON 校验 / radius 下限的反向对照 / 禁止节点路径字面量
##   B 机制 —— 同帧顺序、duration 收口、降级不停摆、失败可诊断、暂停冻结
##   C 机制集成 —— 独立测试剧本：触发 → 接管（输入/姿态/相机/刷怪）→ 收口归还。
## 正式 P1—P5 端到端另见 verify_main_story_prologue；退役 01/02 必须拒绝起播。
##
## 防假绿：每层都打印实际参与数量（cue 数、刷怪次数、朝向最大偏转），
## 任一为 0 直接判红；「恢复原值」用**非 0 的接管前基线**做反向对照，
## 保证归还真是"还给原值"而不是"恰好都等于 0"。
##
## ⚠ 本场景刻意跑了一条执行失败的 cue（player.teleport 缺参数），
## 那行 ERROR 属预期，见 tests/verification/expected_errors/verify_narrative_timeline.txt。
##
## 运行：godot --headless --path . res://tests/verification/verify_narrative_timeline.tscn

signal room_entered(room)

const LEGACY_WAKE_ID := "nar_tower_opening_01_wake"
const LEGACY_ZOMBIES_ID := "nar_tower_opening_02_zombies"
const RETIRED_IDS := [LEGACY_WAKE_ID, LEGACY_ZOMBIES_ID, "nar_tower_opening_02_lobby",
	"nar_tower_opening_02_1_find_owner", "nar_tower_opening_02_5_stairwell_blackout",
	"nar_tower_opening_03_base_dark", "nar_main_031_green_briefing"]
const WAKE_ID := "test_timeline_wake"
const ZOMBIES_ID := "test_timeline_zombies"
const OPENING_ROOM_ID := "test_timeline_start"
const NEXT_ROOM_ID := "test_timeline_next"
const FINISH_TIMEOUT_MS := 30000
const TIME_SCALE := 8.0
## 接管前的朝向基线。刻意取非 0：归还若写成"归零"就会露馅。
const FACING_BASELINE := 0.7
## room_center 枢轴用的假房间中心（世界坐标）。
const PROBE_ROOM_CENTER := Vector3(-11.0, 0.0, 7.0)
## 第二段的位置触发点 = 房间中心 + point_offset(-14, 0, 0)，与剧本 02 的声明一致。
const TRIGGER_POINT := Vector3(-25.0, 0.0, 7.0)


class FakeActor:
	extends Node3D
	var visual_root: Node3D
	var pose_active := false
	var pose_clip := ""
	var pose_phase := 0.0
	var pose_calls := 0
	var clear_calls := 0

	func _init() -> void:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	func set_narrative_pose(clip: String, phase: float, _frozen := true) -> void:
		pose_active = true
		pose_clip = clip
		pose_phase = phase
		pose_calls += 1

	func clear_narrative_pose() -> void:
		pose_active = false
		pose_clip = ""
		clear_calls += 1


class FakePlayer:
	extends Node3D
	var input_locked := false
	var combat_enabled := true
	var is_invincible := false
	var aim_yaw := 0.0
	var camera: Camera3D = null
	var avatar: Node3D = null
	var lock_calls := 0

	func set_input_locked(locked: bool) -> void:
		input_locked = locked
		lock_calls += 1

	func set_combat_enabled(enabled: bool) -> void:
		combat_enabled = enabled


class FakeBark:
	extends Node
	var lines: Array[String] = []

	## 自言自语路径（开灯等）——仍直接写在气泡里。
	func say_text(text: String, _hold := -1.0) -> bool:
		lines.append(text)
		return true

	## 对话路径（2026-11-10 改造）：头顶只出示意框，文字由 DialogueUI 承担。
	## 本假体只需“接受”这个指令；台词由测试监听 DialogueUI.dialogue_shown 收集。
	func say_indicator(_hold := -1.0, _height := -1.0) -> bool:
		return true

	func is_indicator_active() -> bool:
		return false

	func is_speaking() -> bool:
		return false


class FakeRoom:
	extends Node3D
	var room_id := ""

	# 适配器的 room_node() 只认「有 room_id 且带 contains_world_position」的节点。
	func contains_world_position(_world_position: Vector3) -> bool:
		return true


## 只带 room_entered 信号的最小"地牢"，用来验证导演的自动绑定链。
class FakeDungeon:
	extends Node3D
	signal room_entered(room)


var _failures: Array[String] = []
var _checks := 0
var _notes: Array[String] = []
var _player: FakePlayer = null
var _avatar: FakeActor = null
var _camera: Camera3D = null
## 接管前那套俯角（度）。运镜是否真的"从上往下压"，只能拿它当基准比。
var _camera_rest_elevation := 0.0
var _bark: FakeBark = null
var _probe_room: FakeRoom = null
var _opening_room: FakeRoom = null
var _spawn_calls: Array = []
var _finish_reasons: Array[String] = []
var _granted_items: Array[Dictionary] = []


func _ready() -> void:
	_build_world()
	await get_tree().process_frame
	# 导演在 autoload 阶段已自动登记目录剧本；这里重建一次，保证从干净状态起跑。
	NarrativeDirector.reset_for_test()
	# 本测试验证的是当前进程的新本局，不应被本机既有 user:// 剧情历史挡住。
	# 历史写入仍由 C4b 专门断言；这里先清理测试投影，避免 C1/C2 变成空跑。
	if BaseManager != null and BaseManager.has_method("replace_narrative_history_for_test"):
		BaseManager.replace_narrative_history_for_test({})
	NarrativeDirector.arm_all_from_catalog()
	await get_tree().process_frame

	_phase_a_static()
	await _verify_retired_negative()
	await _phase_b_mechanics()
	await _phase_c_fixture_scripts()

	if is_equal_approx(Engine.time_scale, 1.0) == false:
		Engine.time_scale = 1.0
	_report()


# =========================================================================
# 世界搭建：一个"玩家 + 相机 + 角色 + 气泡"的最小可鸭型环境
# =========================================================================

func _build_world() -> void:
	# 假相机必须给一个**真实第三人称位姿**：运镜的基准是"接管瞬间的相机-玩家偏移"，
	# 若偏移为 0，_apply_camera_pose() 会整段早退，运镜就成了没法被断言的空操作。
	_camera = Camera3D.new()
	_camera.name = "FakeCamera"
	add_child(_camera)
	_camera.global_position = Vector3(0.0, 3.5, 6.0)
	_camera.look_at(Vector3(0.0, 1.2, 0.0), Vector3.UP)

	_avatar = FakeActor.new()
	_avatar.name = "FakeAvatar"
	add_child(_avatar)

	_player = FakePlayer.new()
	_player.name = "FakePlayer"
	_player.camera = _camera
	_player.avatar = _avatar
	_player.aim_yaw = FACING_BASELINE
	add_child(_player)
	# 入树之后再登记分组：SceneTree 的分组表只认已在树内的节点。
	_player.add_to_group("player_3d")

	# 玩法镜头的基准俯角：只量一次。运行中相机只被适配器改，所以它就是"接管前的原值"。
	_camera_rest_elevation = _camera_elevation_deg()

	_bark = FakeBark.new()
	_bark.name = "FakeBark"
	add_child(_bark)

	# 房间探针：room_center 枢轴用它。
	_probe_room = FakeRoom.new()
	_probe_room.name = "ProbeRoom"
	_probe_room.room_id = NEXT_ROOM_ID
	add_child(_probe_room)
	_probe_room.global_position = PROBE_ROOM_CENTER
	# 开场房（办公室）：剧本 01 尾段用 `actor.face` 的目标点（房间相对）指地上的枪，
	# 假世界里没有这个房就会降级成 yaw_deg —— 不报错，但也没验到那条真路径。
	_opening_room = FakeRoom.new()
	_opening_room.name = "OpeningRoom"
	_opening_room.room_id = OPENING_ROOM_ID
	add_child(_opening_room)

	NarrativeDirector.narrative_finished.connect(_on_finished)
	# 对话文字现在只在底栏（业主 2026-11-10），所以台词顺序必须从底栏收集：
	# `actor.say` 不再把字写进头顶气泡，假体也拿不到文本。
	if not DialogueUI.dialogue_shown.is_connected(_on_dialogue_shown):
		DialogueUI.dialogue_shown.connect(_on_dialogue_shown)


func _on_dialogue_shown(_run_id: String, _line_id: String) -> void:
	# 只收**角色台词**：底栏现在也承载系统提示（ui.hint/ui.subtitle），
	# 那不是 FakeBark 的语义。改前 `actor.say` 只把角色台词写进气泡，
	# 所以这里用同一个过滤口径（系统署名的不算角色台词）。
	if DialogueUI.current_speaker() == DialogueUI.SPEAKER_SYSTEM:
		return
	_bark.lines.append(DialogueUI.current_text())


func _on_finished(_narrative_id: String, reason: String) -> void:
	_finish_reasons.append(reason)


## 场景根同时充当"地牢"：剧本的两个正门都开在这里。
func narrative_player_bark() -> Node:
	return _bark


func narrative_spawn_enemies(
	room_id: String, kind: String, count: int,
	origin: Vector3, axis: Vector3 = Vector3.RIGHT, spread: float = 1.6,
	stagger: Vector3 = Vector3.ZERO, _options: Dictionary = {}
) -> int:
	_spawn_calls.append({
		"room_id": room_id, "kind": kind, "count": count,
		"origin": origin, "axis": axis, "spread": spread, "stagger": stagger,
	})
	return count


func narrative_despawn_enemies(_room_id: String) -> int:
	return 0


func narrative_grant_item(item_id: String, count: int) -> Dictionary:
	if not ItemRegistry.get_instance().has_item(item_id):
		return {"success": false, "code": "unknown_item"}
	_granted_items.append({"item_id": item_id, "count": count})
	return {"success": true, "item_id": item_id, "count": count}


# =========================================================================
# A 静态
# =========================================================================

func _phase_a_static() -> void:
	print("[A] 静态：目录登记 / 剧本校验 / 纪律")
	for narrative_id in RETIRED_IDS:
		_check(NarrativeCatalog.has_id(narrative_id), "目录登记 %s" % narrative_id)
		_check(
			FileAccess.file_exists(NarrativeCatalog.path_for(narrative_id)),
			"剧本文件存在 %s" % narrative_id,
		)
		var script := NarrativeScript3D.load_from_id(narrative_id)
		if script == null:
			_check(false, "剧本可加载 %s" % narrative_id)
			continue
		_check(script.is_valid(), "剧本校验通过 %s errors=%s" % [narrative_id, str(script.errors)])
		var minimum_cues := 3 if narrative_id in [LEGACY_WAKE_ID, LEGACY_ZOMBIES_ID] else 1
		_check(script.cues.size() >= minimum_cues, "历史剧本 cue 非空且保留原01/02覆盖（%s = %d）" % [narrative_id, script.cues.size()])
		if not script.cues.is_empty():
			var last_at := float(script.cues[script.cues.size() - 1]["at"])
			_check(
				script.duration >= last_at - 0.0001,
				"%s duration %.2f >= 末条 at %.2f" % [narrative_id, script.duration, last_at],
			)
		_check(NarrativeCatalog.is_retired(narrative_id) and script.trigger.get("kind") == NarrativeScript3D.TRIGGER_KIND_MANUAL,
			"历史 ID 保留但退出正式自动触发：%s" % narrative_id)
		_check(not NarrativeDirector.is_armed(narrative_id), "%s 未挂入正式触发表" % narrative_id)
	var event_fixture := _make_wake_fixture()
	var point_fixture := _make_zombies_fixture()
	_check(event_fixture.is_valid() and event_fixture.trigger.get("kind") == "event"
		and event_fixture.trigger.get("filter", {}).get("room_id") == OPENING_ROOM_ID, "独立事件机制 fixture 校验及房间过滤")
	_check(point_fixture.is_valid() and point_fixture.trigger.get("kind") == "point"
		and point_fixture.trigger.get("point_room") == NEXT_ROOM_ID, "独立位置机制 fixture 校验及房间相对锚点")

	# 方式A/B隔离：主线14段显式A，三段命运教学显式B；A仍必须保留合法对白会话能力。
	var main_presentation_ids := [
		"nar_tower_opening_01_wake", "nar_tower_opening_02_1_find_owner", "nar_tower_opening_02_2_outside_boom",
		"nar_tower_opening_02_3_aftershock", "nar_tower_opening_02_5_stairwell_blackout", "nar_tower_opening_02_lobby",
		"nar_tower_opening_02_zombies", "nar_tower_opening_03_base_dark", "nar_tower_opening_04_stair_zombies",
		"nar_tower_opening_05_bridge_fat", "nar_tower_opening_05_rooftop_crowd", "nar_main_031_green_briefing",
		"nar_main_032_monitor_audience", "nar_main_033_key_install",
	]
	for narrative_id in main_presentation_ids:
		var main_script := NarrativeScript3D.load_from_id(narrative_id)
		_check(main_script.is_valid() and str((main_script.presentation.get("dialogue", {}) as Dictionary).get("mode", "")) == "A", "%s 使用方式A" % narrative_id)
	for narrative_id in ["nar_tutorial_fate_drop_01", "nar_tutorial_fate_open_01", "nar_tutorial_fate_assembled_01"]:
		var fate_script := NarrativeScript3D.load_from_id(narrative_id)
		_check(fate_script.is_valid() and str((fate_script.presentation.get("dialogue", {}) as Dictionary).get("mode", "")) == "B", "%s 使用方式B" % narrative_id)
	var monitor_script := NarrativeScript3D.load_from_id("nar_main_032_monitor_audience")
	var shot_times: Array[float] = []
	for cue in monitor_script.cues:
		if str(cue.get("do", "")) == "camera.shot":
			shot_times.append(float(cue.get("at", -1.0)))
	_check(shot_times == [26.2, 30.7, 35.2, 39.751, 44.3, 48.8, 53.0, 57.497, 62.0], "Boss032 九组camera.shot分界准确（实际 %s）" % str(shot_times))
	var shot_specs: Array[Dictionary] = []
	for cue in monitor_script.cues:
		if str(cue.get("do", "")) == "camera.shot":
			shot_specs.append(cue)
	var position_keys: Array[String] = []
	var target_keys: Array[String] = []
	var composition_labels: Array[String] = []
	var projection_target_count := 0
	var low_angle_count := 0
	var wide_pan_count := 0
	for cue in shot_specs:
		position_keys.append(str(cue.get("position_from_offset", [])) + "->" + str(cue.get("position_offset", [])))
		target_keys.append(str(cue.get("target_anchor", "")) + str(cue.get("target_from_offset", [])) + str(cue.get("target_offset", [])))
		composition_labels.append(str(cue.get("composition", "")))
		projection_target_count += (cue.get("projection_targets", []) as Array).size()
		var from_offset: Array = cue.get("position_from_offset", [])
		var to_offset: Array = cue.get("position_offset", [])
		if from_offset.size() == 3 and to_offset.size() == 3:
			if float(from_offset[1]) <= 1.5 and float(to_offset[1]) <= 1.6:
				low_angle_count += 1
			if absf(float(to_offset[0]) - float(from_offset[0])) >= 0.5:
				wide_pan_count += 1
	_check(position_keys.size() == 9 and _unique_strings(position_keys).size() == 9, "Boss032 九镜position起终点全部唯一（实际 %d）" % _unique_strings(position_keys).size())
	_check(_unique_strings(target_keys).size() >= 5, "Boss032 至少五种target构图（实际 %d）" % _unique_strings(target_keys).size())
	_check(_unique_strings(composition_labels).size() >= 5, "Boss032 至少五种composition标签（实际 %d）" % _unique_strings(composition_labels).size())
	_check(projection_target_count >= 14, "Boss032 每镜声明目标投影对象（实际 %d）" % projection_target_count)
	_check(low_angle_count >= 5, "Boss032 至少五镜低位仰拍（实际 %d）" % low_angle_count)
	_check(wide_pan_count >= 5, "Boss032 至少五镜0.5m以上横移（实际 %d）" % wide_pan_count)
	_check(shot_specs.size() == 9 and str(shot_specs[6].get("target_anchor", "")) == "player_frame", "Boss032 第七镜为主角独立反拍")
	_check(_dialogue_ab_contract_wired(), "DialogueUI/PortraitStage 已接入 A/B portraits_enabled 隔离")
	_check(_camera_shot_contract_wired(), "NarrativeAdapter3D 已接入 camera.shot 明确 look_at 与FOV归还")

	# 正式新开场是宿主显式启动的 manual；通用 gameplay_started 与俯角能力在独立 fixture 中验证。
	var opening := NarrativeScript3D.load_from_id(MainStoryPrologue3D.INTRO_ID)
	_check(opening.is_valid() and opening.trigger.get("kind") == "manual" and not NarrativeDirector.is_armed(MainStoryPrologue3D.INTRO_ID),
		"P1 不在旧档 gameplay_started 或房间入树时自动播放")
	var wake := event_fixture
	if wake != null and wake.is_valid():
		_check(
			str(wake.trigger.get("on", "")) == "gameplay_started",
			"%s 挂在 gameplay_started 上（实际 on=%s）" % [WAKE_ID, str(wake.trigger.get("on", ""))],
		)
		var scripted_elev := _scripted_elevation_deg(wake)
		_check(
			not is_nan(scripted_elev),
			"%s 的运镜显式给了 elevation_deg（只给 distance 不会有俯冲感）" % WAKE_ID,
		)
		if not is_nan(scripted_elev):
			_check(
				scripted_elev > 5.0 and scripted_elev < 88.0,
				"%s 的 elevation_deg=%.1f° 落在可用区间" % [WAKE_ID, scripted_elev],
			)

	# radius 下限：轮询判定的漏触发风险必须有下限兜住 —— 反向对照
	var too_small := NarrativeScript3D.from_dictionary(_point_script(0.5))
	_check(not too_small.is_valid(), "point radius=0.5 判死（反向对照）")
	_check(_any_contains(too_small.errors, "radius"), "判死理由点名 radius")
	var ok_radius := NarrativeScript3D.from_dictionary(_point_script(2.0))
	_check(
		ok_radius.is_valid(),
		"point radius=2.0 放行（对照组）errors=%s" % str(ok_radius.errors),
	)

	# duration 早于最后一步 = 该 cue 永远没机会执行 —— 反向对照
	var short_duration := NarrativeScript3D.from_dictionary({
		"narrative_id": "test_short_duration",
		"schema_version": 1,
		"duration": 0.2,
		"cues": [
			{"at": 0.0, "do": "flow.mark", "key": "a"},
			{"at": 0.6, "do": "flow.mark", "key": "b"},
		],
	})
	_check(not short_duration.is_valid(), "duration < 末条 at 判死（反向对照）")

	# schema 版本与 id 一致性
	var bad_id := NarrativeScript3D.from_dictionary({
		"narrative_id": "test_bad_id",
		"schema_version": 99,
		"cues": [{"at": 0.0, "do": "flow.mark", "key": "a"}],
	})
	_check(not bad_id.is_valid(), "schema_version 不符判死（反向对照）")

	_check(_no_path_literals(), "src/narrative/** 无节点路径字面量（注释除外）")
	_check(_tower_camera_override_wired(), "TowerDescent3D 的相机接管查询已接入剧情导演")
	_check(_dungeon_binding_wired(), "room_entered 信号节点入树即被导演绑定（触发链接线面）")
	# 第三处"断了也不报错"的接线：复位存档 = 新档，本局内存态必须归零。
	# 这条断了只表现为「复位存档 → 重新开始后开场剧本不播」，运行时没有任何报错。
	_check(
		BaseManager != null
		and BaseManager.game_save_reset_completed.is_connected(
			Callable(NarrativeDirector, "_on_game_save_reset_completed")
		),
		"复位存档信号已接入导演（否则复位档后冷启动开场不再播，运行时零报错）",
	)
	_check(
		_dungeon_input_lock_yields(),
		"Dungeon3D 的每帧输入锁同步已让权给演出（否则'停住'会被逐帧顶掉）",
	)


## 触发链接线面之外的第二处"断了也不报错"的接线：Dungeon3D 每帧重算 input_locked，
## 它若不认演出的独占，剧本写"停住"也拦不住玩家。这里做源码级守卫。
func _dungeon_input_lock_yields() -> bool:
	var text := FileAccess.get_file_as_string("res://src/world3d/Dungeon3D.gd")
	var sync_body := _function_body(text, "func _sync_player_input_lock() -> void:")
	var query_body := _function_body(text, "func _narrative_holds_player_input() -> bool:")
	return sync_body.contains("player.set_input_locked(") and sync_body.contains("or _narrative_holds_player_input()") \
		and query_body.contains("NarrativeDirector.is_player_input_locked()")


func _function_body(text: String, header: String) -> String:
	var start := text.find(header)
	if start < 0:
		return ""
	var end := text.find("\nfunc ", start + header.length())
	return text.substr(start) if end < 0 else text.substr(start, end - start)


## 触发链的**接线面**：导演靠 _on_node_added 自动认领带 room_entered 的节点。
## 这层断了只会表现为"剧情不触发"，运行时零报错 —— 所以必须能断言。
func _dungeon_binding_wired() -> bool:
	var candidate := FakeDungeon.new()
	candidate.name = "BindingProbeDungeon"
	add_child(candidate)
	var bound := NarrativeDirector.bound_dungeon_for_test()
	var wired := bound == candidate
	if not wired:
		_note("绑定失败：bound=%s 期望=%s" % [str(bound), str(candidate)])
	candidate.queue_free()
	# 探针卸载前交回当前host，不能让下一条剧本借用即将退出的绑定。
	NarrativeDirector.bind_dungeon_for_test(self)
	return wired


## 塔楼把相机交给「叙事相机」的那一处开关：一旦被误删，剧情镜头会被玩法镜头每帧顶掉，
## 而运行时只表现为"镜头没动"，不会报错。所以这里做一次源码级守卫。
func _unique_strings(values: Array[String]) -> Array[String]:
	var unique: Array[String] = []
	for value in values:
		if not unique.has(value):
			unique.append(value)
	return unique


func _dialogue_ab_contract_wired() -> bool:
	var adapter := FileAccess.get_file_as_string("res://src/narrative/NarrativeAdapter3D.gd")
	var stage := FileAccess.get_file_as_string("res://src/ui/dialogue/DialoguePortraitStage.gd")
	return adapter.contains("portraits_enabled") and adapter.contains("mode != \"A\"") and stage.contains("_portraits_enabled") and stage.contains("_slots.clear()")


func _camera_shot_contract_wired() -> bool:
	var adapter := FileAccess.get_file_as_string("res://src/narrative/NarrativeAdapter3D.gd")
	return adapter.contains("\"shot\":") and adapter.contains("looking_at(target, Vector3.UP)") and adapter.contains("_camera_rest_fov") and adapter.contains("_camera_return_channel") and adapter.contains("_advance_camera_return") and adapter.contains("_constrain_camera_pose")


func _tower_camera_override_wired() -> bool:
	var text := FileAccess.get_file_as_string("res://src/world3d/TowerDescent3D.gd")
	var marker := "func _has_camera_presentation_override() -> bool:"
	var start := text.find(marker)
	if start < 0:
		return false
	var body := text.substr(start, 800)
	return body.contains("NarrativeDirector") and body.contains("is_camera_override_active")


func _point_script(radius: float) -> Dictionary:
	return {
		"narrative_id": "test_point_radius",
		"schema_version": 1,
		"trigger": {"kind": "point", "point": [0.0, 0.0, 0.0], "radius": radius},
		"cues": [{"at": 0.0, "do": "flow.mark", "key": "p"}],
	}


func _no_path_literals() -> bool:
	var directory := DirAccess.open("res://src/narrative")
	if directory == null:
		_note("无法打开 res://src/narrative")
		return false
	var forbidden := ["get_node(\"", "get_node_or_null(\"", "NodePath(\"", "\"../"]
	var scanned := 0
	for file_name in directory.get_files():
		if not file_name.ends_with(".gd"):
			continue
		scanned += 1
		var text := FileAccess.get_file_as_string("res://src/narrative/" + file_name)
		var line_number := 0
		for raw_line in text.split("\n"):
			line_number += 1
			var line := raw_line.strip_edges()
			if line.begins_with("#"):
				continue
			for token in forbidden:
				if line.contains(token):
					_note("%s:%d 含路径字面量 %s" % [file_name, line_number, token])
					return false
	_note("扫描 %d 个叙事脚本，无路径字面量" % scanned)
	return scanned > 0


# =========================================================================
# B 机制
# =========================================================================

func _phase_b_mechanics() -> void:
	print("[B] 机制：同帧顺序 / 降级不停摆 / 失败可诊断 / 暂停冻结")

	# B1 同一 at 的多条 cue 必须按书写顺序、在同一帧内连续执行
	var pulse := NarrativeScript3D.from_dictionary({
		"narrative_id": "test_pulse",
		"schema_version": 1,
		"cues": [
			{"at": 0.0, "do": "actor.say", "text": "同步1"},
			{"at": 0.0, "do": "actor.say", "text": "同步2"},
			{"at": 0.15, "do": "flow.mark", "key": "mid"},
			{"at": 0.3, "do": "actor.say", "text": "末句"},
		],
	})
	NarrativeDirector.register_script_for_test("test_pulse", pulse)
	_bark.lines.clear()
	_finish_reasons.clear()
	_check(NarrativeDirector.play("test_pulse"), "test_pulse 开始播放")
	await _wait_until_finished()
	_check(
		_finish_reasons.size() == 1 and _finish_reasons[0] == "duration",
		"无 flow.end 时按 duration 收口（reason=%s）" % str(_finish_reasons),
	)
	_check(
		_bark.lines == ["同步1", "同步2", "末句"],
		"同帧两条按书写顺序执行（实际 %s）" % str(_bark.lines),
	)
	_check(bool(NarrativeDirector.has_flag("mid")), "flow.mark 落标记")
	_check(not _player.input_locked, "收口后输入未被锁死")
	_note("B1 cue 数=%d 台词数=%d" % [pulse.cues.size(), _bark.lines.size()])

	# B2 降级（能继续）与失败（要诊断）都不许把时间轴卡死
	var rocky := NarrativeScript3D.from_dictionary({
		"narrative_id": "test_rocky",
		"schema_version": 1,
		"cues": [
			{"at": 0.0, "do": "grant.item", "id": "does_not_exist"},
			{"at": 0.1, "do": "player.teleport"},
			{"at": 0.2, "do": "actor.say", "text": "仍然走到这里"},
			{"at": 0.3, "do": "flow.end"},
		],
	})
	NarrativeDirector.register_script_for_test("test_rocky", rocky)
	_bark.lines.clear()
	_finish_reasons.clear()
	_check(NarrativeDirector.play("test_rocky"), "test_rocky 开始播放")
	await _wait_until_finished()
	_check(
		_finish_reasons.size() == 1 and _finish_reasons[0] == "flow.end",
		"降级与失败都不停摆，flow.end 仍被派发（reason=%s）" % str(_finish_reasons),
	)
	_check(_bark.lines == ["仍然走到这里"], "失败条之后的 cue 照常执行")
	var diagnostics := NarrativeDirector.diagnostics()
	_check(_any_contains(diagnostics, "grant.item"), "降级写入诊断（%s）" % str(diagnostics))
	_check(_any_contains(diagnostics, "player.teleport"), "执行失败写入诊断")

	# B2b 合法物品必须走地牢的统一奖励正门，不能像历史实现那样恒定降级。
	var grant_ok := NarrativeScript3D.from_dictionary({
		"narrative_id": "test_grant_item",
		"schema_version": 1,
		"cues": [
			{"at": 0.0, "do": "grant.item", "id": "item_health_potion", "count": 2},
			{"at": 0.1, "do": "flow.end"},
		],
	})
	NarrativeDirector.register_script_for_test("test_grant_item", grant_ok)
	_granted_items.clear()
	_check(NarrativeDirector.play("test_grant_item"), "test_grant_item 开始播放")
	await _wait_until_finished()
	_check(
		_granted_items == [{"item_id": "item_health_potion", "count": 2}],
		"grant.item 通过地牢统一奖励正门发放（实际 %s）" % str(_granted_items),
	)

	# B3 暂停冻结：本 autoload 是 PAUSABLE；DialogueUI 是 ALWAYS，靠显式同步
	var long_run := NarrativeScript3D.from_dictionary({
		"narrative_id": "test_long",
		"schema_version": 1,
		"cues": [
			{"at": 0.0, "do": "player.lock_input", "locked": true},
			{"at": 3.0, "do": "flow.end"},
		],
	})
	NarrativeDirector.register_script_for_test("test_long", long_run)
	_check(NarrativeDirector.play("test_long"), "test_long 开始播放")
	await _wait_frames(3)
	get_tree().paused = true
	await _wait_frames(2)
	var frozen_a := NarrativeDirector.active_time()
	await _wait_frames(6)
	var frozen_b := NarrativeDirector.active_time()
	_check(
		is_equal_approx(frozen_a, frozen_b),
		"树暂停时时间轴冻结（%.3f 保持为 %.3f）" % [frozen_a, frozen_b],
	)
	_check(DialogueUI.is_paused(), "暂停时 DialogueUI 被显式冻结（ALWAYS 节点必须同步）")
	get_tree().paused = false
	await _wait_frames(3)
	_check(NarrativeDirector.active_time() > frozen_b, "取消暂停后时间轴继续推进")
	_check(not DialogueUI.is_paused(), "取消暂停后 DialogueUI 解冻")
	NarrativeDirector.abort("b3_cleanup")
	await _wait_frames(2)
	_check(not _player.input_locked, "abort 立即归还输入（不等 duration）")


# =========================================================================
# C 正式退役负控与独立机制剧本
# =========================================================================

func _verify_retired_negative() -> void:
	NarrativeDirector.bind_dungeon_for_test(self)
	var starts: Array[String] = []
	var record_start := func(id: String) -> void: starts.append(id)
	NarrativeDirector.narrative_started.connect(record_start)
	# 保持旧事件的房间身份和旧位置命中点，不能靠缺房间或已有历史把退役测试测绿。
	_opening_room.room_id = "floor_01_exit"
	_probe_room.room_id = "floor_01_main_02"
	for id: String in RETIRED_IDS:
		_check(not BaseManager.has_narrative_completed(id), "退役负控没有预置完成历史：" + id)
	_emit_gameplay_started("floor_01_exit")
	NarrativeDirector.evaluate_event_for_test("room_entered", "floor_01_main_02")
	_place_player_and_camera(TRIGGER_POINT)
	NarrativeDirector.evaluate_point_for_test()
	await _wait_frames(3)
	for id: String in RETIRED_IDS:
		_check(not NarrativeDirector.arm(id, {"kind": "event", "on": "gameplay_started"}), "正式退役拒绝重新挂触发：" + id)
		_check(not NarrativeDirector.play(id, {"priority": 99}), "正式退役拒绝显式播放：" + id)
	_check(starts.is_empty() and not NarrativeDirector.is_playing() and not _player.input_locked
		and not NarrativeDirector.is_camera_override_active() and _spawn_calls.is_empty(), "旧触发路径和显式请求均不复活退役演出")
	for id: String in RETIRED_IDS:
		_check(not BaseManager.has_narrative_completed(id), "不伪造退役完成记录：" + id)
	NarrativeDirector.narrative_started.disconnect(record_start)
	NarrativeDirector.abort("retired_probe_cleanup")
	_opening_room.room_id = OPENING_ROOM_ID
	_probe_room.room_id = NEXT_ROOM_ID
	_place_player_and_camera(Vector3.ZERO)
	NarrativeDirector.bind_dungeon_for_test(self)
	await _wait_frames(2)


## 专门验证导演能力，不读、不改名播放旧主线文件；这些 ID 永不加入正式目录。
func _make_wake_fixture() -> NarrativeScript3D:
	return NarrativeScript3D.from_dictionary({
		"narrative_id": WAKE_ID, "schema_version": 1, "priority": 10,
		"trigger": {"kind": "event", "on": "gameplay_started", "filter": {"room_id": OPENING_ROOM_ID}, "once": "run"},
		"duration": 18.0, "presentation": {"dialogue": {"mode": "A"}},
		"cues": [
			{"at": 0.0, "do": "player.lock_input", "locked": true},
			{"at": 0.0, "do": "actor.pose", "clip": "dead", "phase": 1.0, "frozen": true},
			{"at": 0.1, "do": "camera.focus", "distance": 6.0, "elevation_deg": 34.0, "duration": 6.0},
			{"at": 7.0, "do": "actor.pose", "clip": "dead", "phase": 1.0, "to_phase": 0.0, "duration": 1.5},
			{"at": 9.0, "do": "actor.face", "yaw_deg": 32.0, "relative": true, "duration": 0.45},
			{"at": 9.6, "do": "actor.face", "yaw_deg": -32.0, "relative": true, "duration": 0.6},
			{"at": 10.3, "do": "actor.face", "yaw_deg": 32.0, "relative": true, "duration": 0.6},
			{"at": 11.0, "do": "actor.face", "yaw_deg": -32.0, "relative": true, "duration": 0.6},
			{"at": 11.7, "do": "actor.face", "yaw_deg": 0.0, "relative": true, "duration": 0.45},
			{"at": 12.0, "do": "actor.say", "text": "人呢", "hold": 1.6},
			{"at": 13.8, "do": "camera.restore", "duration": 0.9},
			{"at": 14.4, "do": "actor.face", "to_point_room": OPENING_ROOM_ID, "to_point_offset": [5.3, 0.05, -0.7], "duration": 0.6},
			{"at": 15.2, "do": "actor.say", "text": "那是主人留下的礼物……", "hold": 2.4},
			{"at": 18.0, "do": "flow.end"},
		],
	})


func _make_zombies_fixture() -> NarrativeScript3D:
	var cues: Array[Dictionary] = [
		{"at": 0.0, "do": "player.lock_input", "locked": true},
		{"at": 0.0, "do": "scene.spawn", "room_id": NEXT_ROOM_ID, "kind": "melee_chaser", "count": 5,
			"point_room": NEXT_ROOM_ID, "point_offset": [6.0, 0.0, 0.0], "axis": "z", "spread": 1.6, "stagger_m": 1.4},
	]
	for point: Array in [[13.0, 0.0, 3.8], [15.0, 0.0, -3.8], [8.5, 0.0, -5.0]]:
		cues.append({"at": 0.0, "do": "scene.spawn", "room_id": NEXT_ROOM_ID, "kind": "melee_chaser", "count": 1,
			"point_room": NEXT_ROOM_ID, "point_offset": point, "camera_target": false, "stationary": false,
			"placement": "room_floor", "max_adjustment_m": 6.0})
	cues.append_array([
		{"at": 0.1, "do": "camera.pan", "pivot": "last_spawn", "yaw_deg": 0.0, "duration": 1.3},
		{"at": 2.6, "do": "camera.pan", "pivot": "player", "yaw_deg": 0.0, "duration": 1.2},
		{"at": 4.6, "do": "actor.say", "text": "黑暗中是什么东西！", "hold": 1.8},
		{"at": 4.6, "do": "ui.hint", "text": "打开你身上的手电，那里有危险！按F开启手电", "auto": 0.0},
		{"at": 4.6, "do": "flow.wait_for_flashlight"},
	])
	return NarrativeScript3D.from_dictionary({"narrative_id": ZOMBIES_ID, "schema_version": 1, "priority": 10,
		"trigger": {"kind": "point", "point_room": NEXT_ROOM_ID, "point_offset": [-14.0, 0.0, 0.0], "radius": 2.5, "once": "run"},
		"duration": 20.0, "presentation": {"dialogue": {"mode": "A"}}, "cues": cues})


func _await_fixture_camera(id: String) -> void:
	var deadline := Time.get_ticks_msec() + 1500
	while NarrativeDirector.active_id() == id and not NarrativeDirector.is_camera_override_active() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _phase_c_fixture_scripts() -> void:
	print("[C] 机制集成：独立事件/位置剧本，不重新启用退役剧情")
	Engine.time_scale = TIME_SCALE
	_player.aim_yaw = FACING_BASELINE
	# A 阶段的绑定链探针会暂时注入 FakeDungeon；真实剧本必须切回当前最小世界，
	# 否则 scene.* 与 actor.say 会被旧替身吞掉，触发成功但表现全部降级。
	NarrativeDirector.bind_dungeon_for_test(self)
	# C1/C2 需要每次从干净的本局开始，避免 reset_for_test 前一次运行的 fired_count
	# 或 user:// 历史影响真实剧本触发；C4b 会单独验证历史裁决。
	NarrativeDirector.reset_run_state()
	if BaseManager != null and BaseManager.has_method("replace_narrative_history_for_test"):
		BaseManager.replace_narrative_history_for_test({})
	NarrativeDirector.arm_all_from_catalog()
	var wake := _make_wake_fixture()
	var zombies := _make_zombies_fixture()
	_check(wake.is_valid() and zombies.is_valid(), "两份独立机制剧本均可编译")
	if not wake.is_valid() or not zombies.is_valid():
		return
	NarrativeDirector.register_script_for_test(WAKE_ID, wake)
	NarrativeDirector.register_script_for_test(ZOMBIES_ID, zombies)
	_check(NarrativeDirector.arm(WAKE_ID) and NarrativeDirector.arm(ZOMBIES_ID), "挂载独立事件/位置触发，不使用退役 ID")
	_emit_gameplay_started("test_timeline_wrong_room")
	await _wait_frames(2)
	_check(not NarrativeDirector.is_playing(), "事件房间过滤不匹配时不触发")

	# ---- C1 独立事件剧本：姿态过渡、镜头俯角、张望和对白
	_spawn_calls.clear()
	_bark.lines.clear()
	_finish_reasons.clear()
	_emit_gameplay_started(OPENING_ROOM_ID)
	await _wait_frames(2)
	await _await_fixture_camera(WAKE_ID)
	_check(
		NarrativeDirector.active_id() == WAKE_ID,
		"gameplay_started(%s) 触发 %s（实际 %s）"
		% [OPENING_ROOM_ID, WAKE_ID, NarrativeDirector.active_id()],
	)
	_check(_player.input_locked, "接管了输入")
	_check(NarrativeDirector.is_player_input_locked(), "演出对外声明自己持着输入独占")
	_check(
		_avatar.pose_active and _avatar.pose_clip == "dead",
		"接管了姿态（clip=%s active=%s）" % [_avatar.pose_clip, str(_avatar.pose_active)],
	)
	_check(NarrativeDirector.is_camera_override_active(), "接管了摄影机")
	_check(_player.is_invincible, "锁输入期间自动挂受击免疫（作者没写也生效）")

	var track: Dictionary = await _wait_tracking_facing()
	await _wait_frames(2)
	_check(
		_finish_reasons.size() == 1 and _finish_reasons[0] == "flow.end",
		"开场剧本按 flow.end 收口（%s）" % str(_finish_reasons),
	)
	_check(track["max_deviation"] > 0.2, "张望期间朝向真的被接管（最大偏转 %.3f rad）" % track["max_deviation"])
	_check(track["min_phase"] < 0.2, "起身是相位过渡不是瞬移（最低相位 %.3f）" % track["min_phase"])
	# 运镜必须真的动俯角：老实现只改距离，实测俯角降幅 0.0°，
	# 看上去只是推近，「镜头从上往下压」完全不成立。
	var c1_elev := _scripted_elevation_deg(NarrativeDirector.script_of(WAKE_ID))
	_check(
		float(track["elev_dev"]) > 1.0,
		"运镜真的改动了俯角（相对接管前基线最大偏离 %.2f°）" % float(track["elev_dev"]),
	)
	if not is_nan(c1_elev):
		_check(
			absf(float(track["elev_best"]) - c1_elev) < 2.5,
			"俯角到达剧本写的 %.1f°（实测 %.1f°）" % [c1_elev, float(track["elev_best"])],
		)
	_check(_avatar.pose_calls >= 2, "姿态被下过至少两次指令（实际 %d）" % _avatar.pose_calls)
	# 2026-09-22 主人要求：起身后补一段「对着地上的枪说」——台词因此从 1 句变 2 句。
	_check(
		_bark.lines == ["人呢", "那是主人留下的礼物……"],
		"台词是『人呢』+『那是主人留下的礼物……』（实际 %s）" % str(_bark.lines),
	)
	_check(not _player.input_locked, "收口后输入归还")
	_check(not NarrativeDirector.is_player_input_locked(), "收口后交回输入独占权")
	_check(not NarrativeDirector.is_camera_override_active(), "收口后摄影机归还")
	_check(not _avatar.pose_active, "收口后姿态归还")
	_check(not _player.is_invincible, "收口后受击免疫归还")
	_check(
		is_equal_approx(_player.aim_yaw, FACING_BASELINE),
		"朝向归还到接管前的原值 %.3f（实际 %.4f）" % [FACING_BASELINE, _player.aim_yaw],
	)

	# ---- C2 独立位置剧本：正常速率采样运镜驻留窗口，避免 8 倍速下的派发帧延迟混入测量。
	Engine.time_scale = 1.0
	# 触发已从 room_entered 改成 point：room_entered 在玩家**刚跨进门**那一刻就发，
	# 那一刻门还没关、玩家还站在门口 —— 实机表现就是「怪刷在门口、镜头也在门口」。
	# 现在要玩家真的走进房间（房间中心 + point_offset）才触发（2026-09-21 主人要求）。
	_spawn_calls.clear()
	_bark.lines.clear()
	_finish_reasons.clear()
	# 反向对照：站在触发点外（> radius）时轮询**不得**触发。
	_place_player_and_camera(TRIGGER_POINT + Vector3(12.0, 0.0, 0.0))
	NarrativeDirector.evaluate_point_for_test()
	await _wait_frames(2)
	_check(not NarrativeDirector.is_playing(), "位置触发：站在触发点外不触发（反向对照）")
	# 走进房间、踩到触发点 → 轮询命中
	_place_player_and_camera(TRIGGER_POINT)
	NarrativeDirector.evaluate_point_for_test()
	await _wait_frames(2)
	await _await_fixture_camera(ZOMBIES_ID)
	_check(
		NarrativeDirector.active_id() == ZOMBIES_ID,
		"走进房间触发点后起跑 %s（实际 %s）" % [ZOMBIES_ID, NarrativeDirector.active_id()],
	)
	_check(_player.input_locked, "第二段同样先停住角色")
	_check(NarrativeDirector.is_camera_override_active(), "第二段接管了摄影机（只平移不改变构图距离）")
	_check(_spawn_calls.size() == 4, "刷怪正门被调用 4 次（原5只＋3个原地站位，实际 %d）" % _spawn_calls.size())
	if not _spawn_calls.is_empty():
		var call: Dictionary = _spawn_calls[0]
		_check(int(call.get("count", 0)) == 5, "刷 5 只（实际 %s）" % str(call.get("count")))
		_check(
			str(call.get("kind", "")) == "melee_chaser",
			"怪物是 melee_chaser（显示名『小僵尸』，实际 %s）" % str(call.get("kind")),
		)
		_check(str(call.get("room_id", "")) == NEXT_ROOM_ID, "刷在 %s" % NEXT_ROOM_ID)
		var axis: Variant = call.get("axis", null)
		_check(
			axis is Vector3 and (axis as Vector3).length() > 0.5,
			"展开轴是有效向量（5 参 vs 6 参缺陷的反向对照）",
		)
		var origin: Variant = call.get("origin", null)
		_check(
			origin is Vector3 and (origin as Vector3).length() > 0.0,
			"队列中心由玩家位置推出（不是原点）",
		)
		# 队列必须**整体在玩家前方**。触发发生在玩家刚跨进房间那一刻（他还在门口），
		# 若队列压在玩家身后/门线上，实机看到的就是「怪刷在门口」（2026-09-21 主人反馈）。
		# 旧值 forward=distance*0.5=2.3 时，最后一只在 −0.7m —— 正是这个断言要挡住的情况。
		# 队列用**房间相对**锚点钉住（point_room + point_offset）：触发改成位置触发后，
		# 玩家落点会在一个半径内浮动，玩家相对的站位会跟着抖，钉不住。
		var want_center := PROBE_ROOM_CENTER + Vector3(6.0, 0.0, 0.0)
		_check(
			(origin as Vector3).distance_to(want_center) < 0.05,
			"队列钉在房间相对点上（实际 %s，期望 %s）" % [str(origin), str(want_center)],
		)
		# 排列轴：剧本写的是南北（世界 z）
		var spawn_axis: Vector3 = call.get("axis", Vector3.ZERO)
		_check(
			absf(absf(spawn_axis.z) - 1.0) < 0.05 and absf(spawn_axis.x) < 0.05,
			"队列沿**南北**排开（axis=%s）" % str(spawn_axis),
		)
		# 交错：相邻两只沿垂直方向错开，不是一条笔直的队（实机观感「太整齐」的反向对照）
		var stagger_vec: Vector3 = call.get("stagger", Vector3.ZERO)
		_check(
			stagger_vec.length() > 0.1 and absf(stagger_vec.dot(spawn_axis)) < 0.05,
			"相邻两只交错错开且垂直于排列轴（stagger=%s）" % str(stagger_vec),
		)
	# 构图断言：镜头**平移过去**看僵尸的驻留窗口（0.1+1.3 结束 → 2.6 开始回摆）内逐帧测量。
	var framing: Dictionary = await _sample_framing(1.5, 2.55)
	_check(
		int(framing["samples"]) > 0,
		"运镜驻留窗口内采到帧（%d 帧，峰值 t=%.2f）"
		% [int(framing["samples"]), float(framing["peak_t"])],
	)
	_check(
		float(framing["depth"]) > 4.0 and float(framing["depth"]) < 10.0,
		"僵尸队列在相机前方 4~10m（depth=%.2f）" % float(framing["depth"]),
	)
	# 构图契约变了：以前是「镜头绕主角右甩、僵尸落在画面右侧」（偏角 12~24°）；
	# 现在是「镜头**平移过去正对僵尸**」⇒ 僵尸应在画面**正中**（|偏角| 小）。
	# 反向对照：把 pivot 去掉（回到绕玩家），偏角会跳回 16°+ 且深度掉出这条带。
	_check(
		absf(float(framing["angle_deg"])) < 6.0,
		"镜头正对僵尸 ⇒ 僵尸在画面正中（水平偏角 %.1f°，目标 |偏角| < 6°）"
		% float(framing["angle_deg"]),
	)
	# 机位真的绕**队列**而不是绕玩家：相机到队列距离 == 接管前的相机距离。
	var queue_rest_len := _CAMERA_REST_OFFSET.length()
	_check(
		absf(float(framing.get("distance", -1.0)) - queue_rest_len) < 0.05,
		"机位绕的是**僵尸队列**（驻留采样距队列 %.2fm，接管前相机距离 %.2fm）"
		% [float(framing.get("distance", -1.0)), queue_rest_len],
	)
	_note(
		"C2 构图采样：偏角=%.1f° 深度=%.2fm 峰值 t=%.2f"
		% [float(framing["angle_deg"]), float(framing["depth"]), float(framing["peak_t"])]
	)
	# 第二段现在不是固定时长结束：到达提示后必须停在等待手电状态，
	# 直到玩家真实打开手电才走 flow.end。先等时间轴跑到 4.6s 的等待 cue。
	await _wait_until_flashlight_waiting()
	_check(
		NarrativeDirector.is_waiting_for_flashlight(),
		"提示后剧情停在等待手电状态（不会自动结束）",
	)
	_check(
		NarrativeDirector.active_time() + 0.0001 >= 4.6,
		"等待手电时已抵达提示时刻（按导演同一 0.0001s 派发容差，实际 %.5fs）" % NarrativeDirector.active_time(),
	)
	var waiting_time := NarrativeDirector.active_time()
	await _wait_frames(6)
	_check(
		is_equal_approx(waiting_time, NarrativeDirector.active_time()),
		"等待手电时剧情时间轴冻结（%.2f 保持为 %.2f）" % [waiting_time, NarrativeDirector.active_time()],
	)
	NarrativeDirector.complete_flashlight_wait()
	await _wait_frames(2)
	# 把假玩家/相机放回原点：触发点就在房间中心附近，玩家一直站在上面会让后续用例
	# （尤其 C5 复位存档后 `once` 归零的那一次轮询）被它误触发。
	_place_player_and_camera(Vector3.ZERO)
	_check(
		_finish_reasons.size() == 1 and _finish_reasons[0] == "flow.end",
		"第二段按 flow.end 收口（%s）" % str(_finish_reasons),
	)
	_check(not NarrativeDirector.is_camera_override_active(), "第二段收口后摄影机归还")
	_check(not _player.input_locked, "第二段收口后输入归还")
	_check(
		_bark.lines == ["黑暗中是什么东西！"],
		"台词是『黑暗中是什么东西！』（实际 %s）" % str(_bark.lines),
	)

	# ---- C3 once=run：先验证历史真实提交，再只清测试投影，独立验证本局 fired_count。
	var histories := {WAKE_ID: BaseManager.get_narrative_history(WAKE_ID), ZOMBIES_ID: BaseManager.get_narrative_history(ZOMBIES_ID)}
	_check(BaseManager.has_narrative_completed(WAKE_ID) and BaseManager.has_narrative_completed(ZOMBIES_ID), "两份机制剧本完整收口均已提交完成历史")
	BaseManager.replace_narrative_history_for_test({})
	_finish_reasons.clear()
	_emit_gameplay_started(OPENING_ROOM_ID)
	await _wait_frames(2)
	_check(not NarrativeDirector.is_playing(), "once=run 的第一段不会重播")
	_place_player_and_camera(TRIGGER_POINT)
	NarrativeDirector.evaluate_point_for_test()
	await _wait_frames(2)
	_check(not NarrativeDirector.is_playing(), "once=run 的第二段不会重播")
	# 离场：C5 复位存档会把 `once` 归零，玩家若还站在触发点上会被那一次轮询误触发。
	_place_player_and_camera(Vector3.ZERO)

	BaseManager.replace_narrative_history_for_test(histories)
	# ---- C4 中断路径：真正从低优先级接管切到高优先级，再主动 abort。
	var low := NarrativeScript3D.from_dictionary({"narrative_id": "test_timeline_interruptible", "schema_version": 1, "priority": 1,
		"cues": [{"at": 0.0, "do": "player.lock_input", "locked": true}, {"at": 12.0, "do": "flow.end"}]})
	NarrativeDirector.register_script_for_test(low.narrative_id, low)
	_check(NarrativeDirector.play(low.narrative_id), "抢占前低优先级剧本起播")
	await _wait_frames(2)
	_check(_player.input_locked and NarrativeDirector.active_id() == low.narrative_id, "低优先级实际接管输入")
	_check(NarrativeDirector.play(WAKE_ID, {"priority": 99}), "abort 用例：高优先级可抢占式播放")
	await _wait_frames(2)
	await _await_fixture_camera(WAKE_ID)
	_check(NarrativeDirector.active_id() == WAKE_ID and _finish_reasons.has("interrupted"), "低优先级被抢占并真实收口")
	_check(_player.input_locked and NarrativeDirector.is_camera_override_active() and _avatar.pose_active, "abort 用例：已进入输入、相机与姿态接管")
	NarrativeDirector.abort("scene_switch")
	await _wait_frames(2)
	_check(not NarrativeDirector.is_playing(), "abort 后演出结束")
	_check(not _player.input_locked, "abort 归还输入")
	_check(not NarrativeDirector.is_camera_override_active(), "abort 归还摄影机")
	_check(not _avatar.pose_active, "abort 归还姿态")
	_note(
		"C 统计：刷怪调用=%d，台词累计=%d，姿态指令=%d"
		% [_spawn_calls.size(), _bark.lines.size(), _avatar.pose_calls]
	)

	# ---- C5 复位存档 = 新本局：本局内存态归零，冷启动开场剧本必须能重新触发（2026-09-21 真机）
	# 根因：复位档走 change_scene_to_file、autoload 存活 ⇒ _armed 的 fired_count 不归零 ⇒
	# once=run 把开场永久挡住。reset_run_state() 由 BaseManager.game_save_reset_completed 驱动。
	# ---- C4b 跨局历史：完整收口必须落档，落档后不得再触发（2026-09-23 业主「桥段跟着存档走」）----
	_check(
		BaseManager.has_narrative_completed(WAKE_ID),
		"开场剧本完整收口后必须写入跨局历史（否则下线重开又会演一遍）",
	)
	NarrativeDirector.reset_run_state()
	_check(NarrativeDirector.arm(WAKE_ID), "重开本局重新挂载测试事件，单独验证已有历史")
	_emit_gameplay_started(OPENING_ROOM_ID)
	await _wait_frames(2)
	_check(
		NarrativeDirector.active_id() != WAKE_ID,
		"已有跨局历史时不得再触发（实际 active=%s）" % NarrativeDirector.active_id(),
	)
	NarrativeDirector.abort("c4b_cleanup")
	await _wait_frames(1)

	_finish_reasons.clear()
	# 走**真实信号**（暂停菜单复位存档发的就是这一发），顺带覆盖 _on_game_save_reset_completed；
	# 不实际写 user://（本用例只验证「信号 → 归零 → 能重触发」这条链）。
	# ⚠️ 2026-09-23：`once=run` 的裁决现在还看**跨局档案** `BaseData.narrative_history`，
	# 而真实复位（`BaseManager.reset_game_save()`）会把档案整体换新（`data = BaseData.new()`）。
	# 这里只发信号 ⇒ 必须**在同一处补上"档案也空"**，否则测的其实是"历史还在"的另一回事：
	# 开场会被档案挡住、永不重播（本段 3 条断言会一起变红）。
	BaseManager.replace_narrative_history_for_test({})
	_check(NarrativeDirector.is_armed(WAKE_ID), "复位前测试触发仍已登记")
	BaseManager.game_save_reset_completed.emit({"success": true})
	_check(not NarrativeDirector.is_armed(WAKE_ID), "成功复位信号真实清空了旧触发表")
	_check(NarrativeDirector.arm(WAKE_ID), "复位后重新挂载独立测试事件")
	_check(
		not BaseManager.has_narrative_completed(WAKE_ID),
		"复位存档后跨局剧情历史必须为空（否则 once=run 的开场从此永远不再播）",
	)
	_check(not NarrativeDirector.is_playing(), "reset_run_state 之后没有在演剧本")
	_emit_gameplay_started(OPENING_ROOM_ID)
	await _wait_frames(2)
	_check(
		NarrativeDirector.active_id() == WAKE_ID,
		"复位存档后开场剧本重新触发（实际 active=%s）" % NarrativeDirector.active_id(),
	)
	await _wait_until_finished()
	await _wait_frames(2)
	_check(
		_finish_reasons.size() == 1 and _finish_reasons[0] == "flow.end",
		"重触发那次仍按 flow.end 正常收口（%s）" % str(_finish_reasons),
	)
	_check(not _player.input_locked, "重触发收口后输入归还")
	# 反向对照：不调 reset_run_state、直接再发一次必须**不**播 —— 证明上面的绿不是漏检。
	_finish_reasons.clear()
	_emit_gameplay_started(OPENING_ROOM_ID)
	await _wait_frames(2)
	_check(not NarrativeDirector.is_playing(), "反向对照：once 未复位时再发一次仍被挡住")

	# ---- C6 运镜枢轴：默认钉在玩家；显式 pivot 后**整台机位平移过去**（2026-09-21）
	NarrativeDirector.reset_for_test()
	await _wait_frames(2)
	var rest_len := _CAMERA_REST_OFFSET.length()

	# (a) 不给 pivot ⇒ 焦点仍在玩家（老行为，反向对照）
	await _pivot_play([{"at": 0.0, "do": "camera.pan", "yaw_deg": 0.0, "duration": 0.0}])
	_check(
		absf(_camera.global_position.distance_to(_player.global_position) - rest_len) < 0.05,
		"不给 pivot 时机位仍绕玩家（距玩家 %.2fm，期望 %.2fm）"
		% [_camera.global_position.distance_to(_player.global_position), rest_len],
	)
	_check(
		_camera.global_position.distance_to(PROBE_ROOM_CENTER) > 3.0,
		"不给 pivot 时机位没有跑到别处",
	)
	NarrativeDirector.abort("c6a")
	await _wait_frames(2)

	# (b) pivot_m 显式坐标 ⇒ 脱开玩家、绕那个点
	await _pivot_play([{
		"at": 0.0, "do": "camera.pan", "pivot_m": [-11.0, 0.0, 7.0], "duration": 0.0,
	}])
	_check(
		absf(_camera.global_position.distance_to(PROBE_ROOM_CENTER) - rest_len) < 0.05,
		"pivot_m 后机位绕该点（距 %.2fm，期望 %.2fm）"
		% [_camera.global_position.distance_to(PROBE_ROOM_CENTER), rest_len],
	)
	_check(
		_camera.global_position.distance_to(_player.global_position) > 3.0,
		"pivot_m 后机位真**脱开**了玩家（距玩家 %.2fm）"
		% _camera.global_position.distance_to(_player.global_position),
	)
	NarrativeDirector.abort("c6b")
	await _wait_frames(2)

	# (c) last_spawn ⇒ 绕刚刷出来的那堆怪（作者不写坐标）
	_spawn_calls.clear()
	await _pivot_play([
		{
			"at": 0.0, "do": "scene.spawn", "room_id": NEXT_ROOM_ID,
			"kind": "melee_chaser", "count": 5, "side": "right",
			"distance": 5.6, "forward_m": 4.8,
		},
		{"at": 0.0, "do": "camera.pan", "pivot": "last_spawn", "duration": 0.0},
	])
	var spawn_origin: Vector3 = Vector3.ZERO
	if not _spawn_calls.is_empty():
		spawn_origin = _spawn_calls[0].get("origin", Vector3.ZERO)
	_check(_spawn_calls.size() == 1, "last_spawn 用例先刷了一次怪（实际 %d）" % _spawn_calls.size())
	_check(
		absf(_camera.global_position.distance_to(spawn_origin) - rest_len) < 0.05,
		"pivot=last_spawn 后机位绕刷怪点（距 %.2fm，期望 %.2fm）"
		% [_camera.global_position.distance_to(spawn_origin), rest_len],
	)
	_check(
		spawn_origin.distance_to(_player.global_position) > 3.0,
		"（用例前提）刷怪点确实离玩家够远，脱开看得到",
	)
	NarrativeDirector.abort("c6c")
	await _wait_frames(2)

	# (d) room_center ⇒ 绕房间中心（房间节点原点即中心）
	await _pivot_play([{
		"at": 0.0, "do": "camera.pan", "pivot": "room_center",
		"room_id": NEXT_ROOM_ID, "duration": 0.0,
	}])
	_check(
		absf(_camera.global_position.distance_to(PROBE_ROOM_CENTER) - rest_len) < 0.05,
		"pivot=room_center 后机位绕房间中心（距 %.2fm，期望 %.2fm）"
		% [_camera.global_position.distance_to(PROBE_ROOM_CENTER), rest_len],
	)
	_check(
		_camera.global_position.distance_to(_player.global_position) > 3.0,
		"pivot=room_center 后机位真脱开了玩家",
	)
	NarrativeDirector.abort("c6d")
	await _wait_frames(2)


## 驱动"进房"事件。走导演的真实事件评估入口（Dungeon3D 的 room_entered 信号路径
## 等价物），而不是直接播 —— 这样裁决（once / cooldown / room_id 过滤）全程参与。
## 在 [from_t, to_t] 窗口内逐帧测僵尸队列中心相对相机的构图：
## 返回 {"angle_deg": 画面水平偏角（>0 = 中心右侧）, "depth": 沿视线深度, "peak_t": 峰值时刻, "samples": 帧数}。
## 判据用**角度**而不是屏幕像素：角度与分辨率/FOV 无关，headless 下也测得准。
func _sample_framing(from_t: float, to_t: float) -> Dictionary:
	var best := {"angle_deg": -999.0, "depth": -1.0, "distance": -1.0, "peak_t": -1.0, "samples": 0}
	var deadline := Time.get_ticks_msec() + FINISH_TIMEOUT_MS
	while NarrativeDirector.active_id() == ZOMBIES_ID and Time.get_ticks_msec() < deadline:
		var t := NarrativeDirector.active_time()
		if t >= from_t and t <= to_t and not _spawn_calls.is_empty():
			var point: Vector3 = _spawn_calls[0].get("origin", Vector3.ZERO)
			var basis := _camera.global_transform.basis
			var forward := -basis.z
			var to_point := point - _camera.global_position
			var depth := to_point.dot(forward)
			if depth > 0.01:
				var angle := rad_to_deg(atan2(to_point.dot(basis.x), depth))
				best["samples"] = int(best["samples"]) + 1
				if angle > float(best["angle_deg"]):
					best["angle_deg"] = angle
					best["depth"] = depth
					best["distance"] = to_point.length()
					best["peak_t"] = t
		elif t > to_t:
			break
		await get_tree().process_frame
	return best


## 驱动「玩法正式开始」。与 _emit_room 同路：走导演的真实事件评估入口，
## 绕开信号接线本身，单独验证裁决逻辑（once / room_id 过滤）。
## 接管前的「玩家→相机」位移（_build_world 里给的真实第三人称位姿）。
const _CAMERA_REST_OFFSET := Vector3(0.0, 3.5, 6.0)


## 假相机**不会**自己跟着假玩家走 —— 要挪玩家时必须一起挪相机，否则接管瞬间抓到的
## 「玩家→相机」位移会变成几十米，运镜断言全线失真（漏掉这步实测得到 25m 的假距离）。
func _place_player_and_camera(target: Vector3) -> void:
	_player.global_position = target
	_camera.global_position = target + _CAMERA_REST_OFFSET
	_camera.look_at(target + Vector3(0.0, 1.2, 0.0), Vector3.UP)


## 起一段只跑运镜的测试剧本并等它接管（C6 用）。
func _pivot_play(cues: Array) -> void:
	var script := NarrativeScript3D.from_dictionary({
		"narrative_id": "test_camera_pivot",
		"schema_version": 1,
		"duration": 30.0,
		"cues": cues,
	})
	NarrativeDirector.register_script_for_test("test_camera_pivot", script)
	NarrativeDirector.play("test_camera_pivot")
	await _wait_frames(3)


func _emit_gameplay_started(room_id: String) -> void:
	NarrativeDirector.evaluate_event_for_test("gameplay_started", room_id)


func _emit_room(room_id: String) -> void:
	var room := FakeRoom.new()
	room.name = "FakeRoom_" + room_id
	room.room_id = room_id
	add_child(room)
	NarrativeDirector.evaluate_event_for_test("room_entered", room_id)
	room.queue_free()


## 跑完整场，同时采样：朝向相对基线的最大偏转、姿态达到过的最低相位。
func _wait_tracking_facing() -> Dictionary:
	var deadline := Time.get_ticks_msec() + FINISH_TIMEOUT_MS
	var max_deviation := 0.0
	var min_phase := 1.0
	var samples := 0
	var elev_best := NAN          # 与接管前基线偏离最大那一帧的俯角
	var elev_dev := 0.0
	while NarrativeDirector.is_playing() and Time.get_ticks_msec() < deadline:
		samples += 1
		max_deviation = maxf(max_deviation, absf(_player.aim_yaw - FACING_BASELINE))
		if _avatar.pose_active and _avatar.pose_clip == "dead":
			min_phase = minf(min_phase, _avatar.pose_phase)
		var elevation := _camera_elevation_deg()
		if not is_nan(elevation):
			var deviation := absf(elevation - _camera_rest_elevation)
			if deviation > elev_dev:
				elev_dev = deviation
				elev_best = elevation
		await get_tree().process_frame
	_note("C1 采样 %d 帧" % samples)
	return {
		"max_deviation": max_deviation, "min_phase": min_phase,
		"elev_best": elev_best, "elev_dev": elev_dev,
	}


## 相机相对玩家的实际俯角（度）。运镜有没有真的"从上往下压"，只能看这个量。
func _camera_elevation_deg() -> float:
	if _camera == null or _player == null or not is_instance_valid(_camera):
		return NAN
	var offset := _camera.global_position - _player.global_position
	var planar := Vector2(offset.x, offset.z).length()
	if planar <= 0.0001:
		return NAN
	return rad_to_deg(atan2(offset.y, planar))


## 剧本里显式声明的俯角（最后一条带 elevation_deg 的运镜 cue）。没写返回 NAN。
func _scripted_elevation_deg(script: NarrativeScript3D) -> float:
	if script == null:
		return NAN
	var found := NAN
	for cue in script.cues:
		if not str(cue.get("do", "")).begins_with("camera."):
			continue
		if cue.has("elevation_deg"):
			found = float(cue.get("elevation_deg", 0.0))
	return found


func _wait_until_finished() -> void:
	var deadline := Time.get_ticks_msec() + FINISH_TIMEOUT_MS
	while NarrativeDirector.is_playing() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _wait_until_flashlight_waiting() -> void:
	var deadline := Time.get_ticks_msec() + FINISH_TIMEOUT_MS
	while (
		NarrativeDirector.is_playing()
		and not NarrativeDirector.is_waiting_for_flashlight()
		and Time.get_ticks_msec() < deadline
	):
		await get_tree().process_frame


func _wait_frames(count: int) -> void:
	for _index in range(count):
		await get_tree().process_frame


# =========================================================================
# 断言与汇报
# =========================================================================

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  ok   %s" % label)
	else:
		_failures.append(label)
		push_error("NARRATIVE_TIMELINE_FAIL: %s" % label)


func _note(message: String) -> void:
	_notes.append(message)
	print("  note %s" % message)


func _any_contains(haystack: Array, needle: String) -> bool:
	for item in haystack:
		if str(item).contains(needle):
			return true
	return false


func _report() -> void:
	print("--- 统计 %d 项检查，%d 项观察 ---" % [_checks, _notes.size()])
	if _failures.is_empty():
		print("verify_narrative_timeline_OK checks=%d" % _checks)
		get_tree().quit(0)
		return
	print("verify_narrative_timeline_FAIL checks=%d failures=%d" % [_checks, _failures.size()])
	for failure in _failures:
		print("  - %s" % failure)
	get_tree().quit(1)
