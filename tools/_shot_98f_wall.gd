extends Node
## 98F 实机取景（区块00 四房）—— 复现业主截图的参照系：真灯光、真家具、真 HUD。
##
## 测试模式下 `_ready` 只生成到 100F 天台，98F 四房不会齐；必须显式
## `generate_through_floor_for_test(98)` 把整层跑出来，再挪玩家。
##
## 必须真实渲染（整关冷启动约 10 分钟）：
##   godot --path . --scene res://tools/_shot_98f_wall.tscn

const OUT_DIR := "res://outputs/_diag_98f_wall"
const SEED := 990098
const FLOOR_NUMBER := 98
const FLOOR_Y_98 := -24.0

## label / 站位(世界 x,z) / 朝向 yaw(deg: 0=朝 −z 北, 180=朝 +z 南, 90=朝 +x 东) / 后拉 / 俯角
const VIEWS := [
	{"label": "S1_lobby_face_west", "at": Vector2(31.0, 2.5), "yaw": -90.0, "back": 6.0, "pitch": 30.0},
	{"label": "S2_lobby_face_southwest", "at": Vector2(32.0, 0.0), "yaw": -135.0, "back": 6.5, "pitch": 32.0},
	{"label": "S3_lobby_south_corner", "at": Vector2(28.0, 7.5), "yaw": -90.0, "back": 6.0, "pitch": 32.0},
	{"label": "S4_corridor_face_southeast", "at": Vector2(17.5, 10.0), "yaw": -150.0, "back": 6.0, "pitch": 30.0},
	{"label": "S5_lobby_top_overview", "at": Vector2(27.5, 4.0), "yaw": -90.0, "back": 13.0, "pitch": 52.0},
]

var _tower: Node = null


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	if scene == null:
		print("SHOT_FAIL: TowerDescent3D.tscn 加载失败")
		get_tree().quit(1)
		return
	_tower = scene.instantiate()
	_tower.set("test_mode", true)
	_tower.set("run_seed_override", SEED)
	add_child(_tower)
	await _settle(30)
	var committed: Variant = _tower.call("generate_through_floor_for_test", FLOOR_NUMBER)
	print("GENERATE_98 committed=%s" % str(committed))
	await _settle(40)
	var rooms: Dictionary = _tower.get("_room_by_id")
	print("ROOMS=%s" % str(rooms.keys()))
	# 98F 四房默认灯是关的（只有办公室 `authored_room_light_on=true`），不点灯
	# 整帧纯黑、什么也看不出来。出图前把四间的墙面开关都打开 —— 走**玩家真实交互**
	# 同一个入口（RoomLightSwitch3D.set_light_on），不是另外加一盏灯。
	# 灯开关要等 `_build_details` 才建（`_shot` 只等到壳体），所以这里先补建细节。
	for room_id in ["floor_01_entry", "floor_01_hub", "floor_01_main_02", "floor_01_exit"]:
		var room := rooms.get(room_id) as Node
		if room == null:
			continue
		if room.has_method("ensure_detail_built"):
			room.call("ensure_detail_built")
		var switch_count := 0
		for node in room.find_children("*", "RoomLightSwitch3D", true, false):
			switch_count += 1
			var light_switch := node as RoomLightSwitch3D
			var on: Variant = light_switch.call("set_light_on", true)
			print("LIGHT %s switch=%s on=%s" % [room_id, str(light_switch.name), str(on)])
		print("LIGHT_COUNT %s -> %d" % [room_id, switch_count])
	# 玩家手电：进 98F 后本来就是玩家自己按开的东西，出图直接打开（同一入口）。
	var player_node := _tower.get("player") as Node
	if player_node != null:
		var torch := player_node.get_node_or_null("PlayerFlashlight3D")
		if torch != null and torch.has_method("toggle_light"):
			print("TORCH %s" % str(torch.call("toggle_light")))
	await _settle(16)
	for view in VIEWS:
		await _shoot(view)
	print("SHOT_98F_DONE")
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame
	await get_tree().create_timer(0.4).timeout


func _shoot(view: Dictionary) -> void:
	var player := _tower.get("player") as Node3D
	if player == null:
		print("SHOT_SKIP %s: player 为空" % str(view["label"]))
		return
	var at := view["at"] as Vector2
	player.global_position = Vector3(at.x, FLOOR_Y_98 + 0.12, at.y)
	player.velocity = Vector3.ZERO
	player.rotation.y = deg_to_rad(float(view["yaw"]))
	player.call("reset_debug_camera_adjustments")
	player.call("adjust_debug_camera_trailing", float(view["back"]))
	player.call("adjust_debug_camera_pitch", float(view["pitch"]))
	await _settle(26)
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, str(view["label"])]
	print("SHOT %-30s player=%s -> err=%d" % [
		str(view["label"]), str(player.global_position), image.save_png(path)
	])
