extends Node3D
## 宝箱点位 prefab 的**手摆契约**（2026-12-03 业主口径）。
##
## 业主要求：「把宝箱刷新的位置做成 prefab（tscn），我自己摆；示意就用宝箱外观，
## 朝向也要和实物一致；摆完就能直接调位置。」随后追加：「远征03 的房间也一样」。
##
## 这条用例守五件事，任何一条缺失都会退化成「编辑器里摆了，进游戏不认」：
##   A TSCN 侧：远征01 十个普通房 / 远征03 五个战斗房美术文件各有 3 个
##     `ChestSpot_01..03`，节点带宝箱外观预览；
##   B 闭环：运行时读到的房间本地坐标 ↔ TSCN 里的 layout 本地坐标，往返差 ≤ 1cm；
##   C 端到端：`spot_chest` 掷中时，真实宝箱落在**摆的那个点**、朝向就是摆的朝向；
##   D 即时性：临时挪动点位 2 m，下一次读取立刻跟着变（证明读节点、不是读缓存）；
##   E 共享一致性：远征03 同一 layout 文件被多间房共用时，各房读到的点位必须相同
##     —— 一份美术只有一套家具，点位若跟着房间漂，说明坐标没按 layout 本地算。
##
## ⛔ 不要改成只断 `get_chest_spots().size() == 3` —— 程序化兜底也满足这一条，
## 那样「手摆被完全忽略」照样全绿。

const LEVEL01 := preload("res://scenes/ExpeditionLevel00_3D.tscn")
const LEVEL03 := preload("res://scenes/ExpeditionLevel03_3D.tscn")
const LAYOUT_DIR01 := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01"
## 远征03 的战斗房美术：**只列当前代码真会命中的 5 份**。
##
## 同族还有 `combat_25x25_..._6110d3` / `_645a21`、`combat_45x40_..._684203` / `_926694`
## 四个文件 —— 它们是旧版 style 算法残留，任何种子都不会加载（seed 77003244 与 2026
## 两轮实测均未命中）。往它们身上摆点位不会生效，只会让人误以为「摆了没用」。
const LAYOUTS03 := [
	"combat_25x25_38083aa33b1a_897612",
	"combat_30x40_5fbbae7662fe_e86e98",
	"combat_40x30_18c0881f3934_e86e98",
	"combat_45x40_6351962d84c2_007418",
	"combat_45x40_6351962d84c2_68065f",
]
const LAYOUT_DIR03 := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_03/runtime_rooms"
const SPOT_ROOMS := [
	"room_01", "room_02", "room_03", "room_04", "room_05",
	"room_06", "room_07", "room_08", "room_09", "room_10",
]
const SEED01 := 77001199
## 远征03 是随机 flow 关卡：不锁种子，两次跑出来的房型/尺寸都不同，
## 用例会拿另一局的房间去比这一局摆的点位。
const SEED03 := 77003244
const POSITION_TOLERANCE_M := 0.01
const CHEST_GROUND_TOLERANCE_M := 0.16
const YAW_TOLERANCE_DEG := 1.0

var _checks := 0
var _failures := 0


func _ready() -> void:
	RuntimePerformanceManager.set_verification_frame_budget_override(60)
	await _run()
	print("CHEST_SPOT_PREFAB checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("CHEST_SPOT_PREFAB_OK")
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	# A 段（远征01：逐房一份 TSCN）
	for room_id in SPOT_ROOMS:
		_verify_layout_file(_layout_path01(room_id), "01/" + room_id)
	# A 段（远征03：房型复用，一份美术服务多间房）
	for stem in LAYOUTS03:
		_verify_layout_file("%s/%s.tscn" % [LAYOUT_DIR03, stem], "03/" + stem)

	await _verify_level(LEVEL01, SEED01, SPOT_ROOMS, "01")
	await _verify_level(LEVEL03, SEED03, [], "03")


## A 段：一份 layout TSCN 里有 3 个点位、点位带宝箱外观、只绕 Y 转。
func _verify_layout_file(path: String, label: String) -> void:
	var packed := load(path) as PackedScene
	if not _check(packed != null, "%s 静态布局不可加载：%s" % [label, path]):
		return
	var root := packed.instantiate() as Node3D
	if not _check(root != null, "%s 静态布局实例化失败" % label):
		return
	var spots: Array[ChestSpot3D] = []
	for child in root.get_children():
		if child is ChestSpot3D:
			spots.append(child as ChestSpot3D)
	_check(spots.size() == 3, "%s 应有 3 个 ChestSpot3D，实际 %d" % [label, spots.size()])
	for index in range(spots.size()):
		var spot := spots[index]
		_check(
			str(spot.name) == "ChestSpot_%02d" % (index + 1),
			"%s 点位名必须是 ChestSpot_01..03（顺序即 spot_index），实得 %s" % [label, str(spot.name)]
		)
		_check(
			bool(spot.get_meta("editor_preview_only", false)),
			"%s/%s 缺 editor_preview_only：运行时不会自动隐藏预览" % [label, str(spot.name)]
		)
		var preview := spot.get_node_or_null("Preview")
		_check(
			preview is RewardChestVisual3D,
			"%s/%s 预览必须是 normal 档宝箱正式视觉（找不到 RewardChestVisual3D）" % [label, str(spot.name)]
		)
		# 外观朝向 = 出箱朝向：宝箱只绕 Y 转，点位也必须只绕 Y 转。
		_check(
			absf(spot.rotation.x) < 0.001 and absf(spot.rotation.z) < 0.001,
			"%s/%s 点位只许绕 Y 转（倾斜会让外观与出箱朝向不一致）" % [label, str(spot.name)]
		)
	root.free()


## B/C/D/E 段：真关卡里对账。`room_ids` 为空表示按房型动态筛（远征03）。
func _verify_level(scene: PackedScene, seed_value: int, room_ids: Array, tag: String) -> void:
	var tower := scene.instantiate() as TowerDescent3D
	tower.set("test_mode", true)
	tower.set("force_main_story_for_test", true)
	tower.set("run_seed_override", seed_value)
	add_child(tower)
	await _settle(20)
	tower.set_process(false)
	var rooms := tower.get("_room_by_id") as Dictionary
	if not _check(not rooms.is_empty(), "%s 关卡没有房间表" % tag):
		return

	var targets: Array[String] = []
	if room_ids.is_empty():
		# 远征03：只有「参与点位刷箱」的房才该有点位。
		for room_key in rooms.keys():
			var candidate := rooms[room_key] as DungeonRoom3D
			if candidate == null or not is_instance_valid(candidate):
				continue
			if candidate.authored_layout_peaceful or candidate.room_type == "BOSS":
				continue
			if candidate.chest_placements.size() > 0:
				continue
			targets.append(str(room_key))
		targets.sort()
	else:
		for room_id in room_ids:
			targets.append(str(room_id))
	_check(not targets.is_empty(), "%s 没有可检查的战斗房" % tag)

	var spawned_checked := 0
	# E 段：同一 layout 文件被多房共用时，各房读到的点位必须一致。
	var by_layout := {}
	for room_id in targets:
		var room := rooms.get(room_id) as DungeonRoom3D
		if not _check(room != null, "%s 缺少房间 %s" % [tag, room_id]):
			continue
		var layout := room.get_node_or_null("AuthoredLayoutArtRoot") as Node3D
		if layout == null:
			layout = room.get_node_or_null("SafeRoomArtRoot") as Node3D
		if not _check(layout != null, "%s/%s 缺 AuthoredLayoutArtRoot，点位无从挂载" % [tag, room_id]):
			continue

		var spots := room.get_chest_spots()
		_check(spots.size() == 3, "%s/%s 运行时读到 %d 个点位（应为 3）" % [tag, room_id, spots.size()])
		var all_authored := true
		for spot: Dictionary in spots:
			if not bool(spot.get("authored", false)):
				all_authored = false
		_check(
			all_authored,
			"%s/%s 运行时点位不是手摆来源（说明退回程序化，TSCN 里的节点没被认到）" % [tag, room_id]
		)

		# 远端03 的美术按复用键落在 `runtime_rooms/` 下：`room.static_layout_scene_path`
		# 只是**锚点**（`f00_<room>_static_layout.tscn`，文件可能根本不存在），
		# 真正加载的路径写在 meta 里（`_build_art_layer_only` 写入）。读变量会拿到锚点。
		var layout_path := str(room.get_meta("static_layout_scene_path", room.static_layout_scene_path))
		var signature: Array = []
		for spot: Dictionary in spots:
			var offset: Vector2 = spot.get("offset", Vector2.ZERO)
			signature.append("%.3f|%.3f|%.2f" % [offset.x, offset.y, float(spot.get("rotation_deg", 0.0))])
		var key := layout_path
		if by_layout.has(key):
			_check(
				str(by_layout[key]) == str(signature),
				"%s 同一 layout（%s）被多房共用，但各房点位不同：%s vs %s"
				% [tag, layout_path.rsplit("/", 1)[-1], str(by_layout[key]), str(signature)]
			)
		else:
			by_layout[key] = signature

		# —— B 闭环：房间本地 ↔ layout 本地 ——
		var saved: Node3D = null
		if ResourceLoader.exists(layout_path):
			var packed_layout := load(layout_path) as PackedScene
			if packed_layout != null:
				saved = packed_layout.instantiate() as Node3D
		if _check(saved != null, "%s/%s layout 无法实例化对账：%s" % [tag, room_id, layout_path]):
			var room_to_layout := layout.global_transform.affine_inverse() * room.global_transform
			for index in range(mini(3, spots.size())):
				var saved_node := saved.get_node_or_null("ChestSpot_%02d" % (index + 1)) as Node3D
				if not _check(saved_node != null, "%s/%s TSCN 缺 ChestSpot_%02d" % [tag, room_id, index + 1]):
					continue
				var offset: Vector2 = spots[index].get("offset", Vector2.ZERO)
				var point_layout := room_to_layout * Vector3(offset.x, 0.0, offset.y)
				_check(
					point_layout.distance_to(saved_node.position) <= POSITION_TOLERANCE_M,
					"%s/%s/%s 手摆坐标往返不一致：layout=%s 回算=%s"
					% [tag, room_id, saved_node.name, str(saved_node.position), str(point_layout)]
				)
			saved.free()

		# —— 运行时预览必须隐藏 ——
		var spot_node := layout.get_node_or_null("ChestSpot_01") as ChestSpot3D
		_check(spot_node != null, "%s/%s 运行时找不到 ChestSpot_01 节点" % [tag, room_id])
		if spot_node == null:
			continue
		_check(
			not spot_node.visible,
			"%s/%s 点位预览在运行时仍可见（会多出一只点不动的假箱子）" % [tag, room_id]
		)
		# —— D 即时性：挪 2 m，下一次读取立刻跟着变 ——
		var before := room.get_chest_spots()
		var before_offset: Vector2 = before[0].get("offset", Vector2.ZERO)
		spot_node.position.x += 2.0
		var moved := room.get_chest_spots()
		var moved_offset: Vector2 = moved[0].get("offset", Vector2.ZERO)
		spot_node.position.x -= 2.0
		_check(
			moved_offset.distance_to(before_offset) >= 1.5,
			"%s/%s 挪动点位后读到的坐标没变（读的是缓存，不是节点）" % [tag, room_id]
		)
		var restored := room.get_chest_spots()
		var restored_offset: Vector2 = restored[0].get("offset", Vector2.ZERO)
		_check(
			restored_offset.distance_to(before_offset) <= POSITION_TOLERANCE_M,
			"%s/%s 点位复位后坐标未恢复" % [tag, room_id]
		)

		# —— C 端到端：掷中点位时，箱子必须落在摆的位置与朝向 ——
		room.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
		room.ensure_detail_built()
		var plans := tower.get("_clear_drop_plans") as Dictionary
		var plan := plans.get(room_id, {}) as Dictionary
		if str(plan.get("kind", "")) != "spot_chest":
			continue
		tower.set("_current_room_id", room_id)
		tower.call("_ensure_room_spot_chest", room)
		await _settle(2)
		var chest := room.find_chest_by_id("drop_%s" % room_id)
		if chest == null:
			# 掷中 spot_chest 却没出箱，是比坐标更严重的断链；单独报。
			_check(false, "%s/%s 计划为 spot_chest 却没生成宝箱" % [tag, room_id])
			continue
		spawned_checked += 1
		var pick := clampi(int(plan.get("spot_index", 0)), 0, spots.size() - 1)
		var expected: Dictionary = spots[pick]
		var expected_offset: Vector2 = expected.get("offset", Vector2.ZERO)
		var actual := room.to_local(chest.global_position)
		_check(
			Vector2(actual.x, actual.z).distance_to(expected_offset) <= CHEST_GROUND_TOLERANCE_M,
			"%s/%s 箱子没落在点位 %d：期望 %s 实得 (%f, %f)"
			% [tag, room_id, pick, str(expected_offset), actual.x, actual.z]
		)
		var expected_yaw := deg_to_rad(float(expected.get("rotation_deg", 0.0)))
		var actual_yaw := chest.global_rotation.y - room.global_rotation.y
		_check(
			absf(rad_to_deg(angle_difference(actual_yaw, expected_yaw))) <= YAW_TOLERANCE_DEG,
			"%s/%s 箱子朝向与点位不一致：期望 %.2f° 实得 %.2f°"
			% [tag, room_id, rad_to_deg(expected_yaw), rad_to_deg(actual_yaw)]
		)
	_check(spawned_checked > 0, "%s 整层没有一间房掷中 spot_chest，C 段什么都没验到" % tag)

	# —— D 反向对照：没有点位的房仍走程序化兜底 ——
	var fallback_room: DungeonRoom3D = null
	if tag == "01":
		fallback_room = rooms.get("start") as DungeonRoom3D
	else:
		# 远征03：任取一间无怪房（走廊 / 商店 / 前厅都行）。
		for room_key in rooms.keys():
			var candidate := rooms[room_key] as DungeonRoom3D
			if candidate != null and candidate.authored_layout_peaceful:
				fallback_room = candidate
				break
	if _check(fallback_room != null, "%s 缺可用于兜底反向对照的无点位房间" % tag):
		var fallback_spots := fallback_room.get_chest_spots()
		_check(not fallback_spots.is_empty(), "%s/%s 连程序化点位都没有" % [tag, fallback_room.room_id])
		var fallback_authored := (
			bool(fallback_spots[0].get("authored", true)) if not fallback_spots.is_empty() else true
		)
		_check(
			not fallback_authored,
			"%s/%s 应走程序化兜底（它不是战斗房，没有摆点位）" % [tag, fallback_room.room_id]
		)

	tower.call("_unregister_runtime_persistence", false)
	tower.queue_free()
	await _settle(2)


func _layout_path01(room_id: String) -> String:
	return "%s/f00_%s_static_layout.tscn" % [LAYOUT_DIR01, room_id]


func _settle(frames := 3) -> void:
	for _frame in range(frames):
		await get_tree().process_frame
		await get_tree().physics_frame


func _check(ok: bool, message: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("CHEST_SPOT_PREFAB_FAIL " + message)
	return ok
