extends Node
## 局内实拍：同一个房间、同一机位的「贴地特写」，用于对比地砖拼接缝修复前后。
##
## 用法：SS2_SHOT_TAG=before|after godot --path . res://tools/_shot_floor_seam_closeup.tscn
## 输出：outputs/verification/floor_seam_closeup/<tag>.png

const SCENE := "res://scenes/ExpeditionLevel01_3D.tscn"
const OUT_DIR := "res://outputs/verification/floor_seam_closeup"
## 拍哪个房间：office_room 用通用 C01/C02 棋盘砖，是本次修复的受益者。
const TARGET_ROOM := "room_01"

var _tower: TowerDescent3D = null
var _cam: Camera3D = null


func _ready() -> void:
	var tag := OS.get_environment("SS2_SHOT_TAG")
	if tag.is_empty():
		tag = "shot"
	_tower = (load(SCENE) as PackedScene).instantiate() as TowerDescent3D
	_tower.test_mode = false
	add_child(_tower)
	var waited := 0.0
	while waited < 60.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
		if not (_tower.get("_records") as Array).is_empty():
			break
	for _i in range(8):
		await get_tree().process_frame

	var room: DungeonRoom3D = null
	for node in _tower.find_children("*", "", true, false):
		if node is DungeonRoom3D and str((node as DungeonRoom3D).room_id) == TARGET_ROOM:
			room = node as DungeonRoom3D
			break
	if room == null:
		print("SHOT room_missing")
		get_tree().quit(1)
		return
	room.ensure_shell_built()
	room.ensure_detail_built()
	if room.has_method("set_room_light_on"):
		room.call("set_room_light_on", true)
	for _i in range(14):
		await get_tree().process_frame
		await get_tree().physics_frame

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for node in _tower.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false
	for node in _tower.find_children("*", "Camera3D", true, false):
		(node as Camera3D).current = false

	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.near = 0.03
	add_child(_cam)
	_cam.current = true

	# 相机贴着行走面（0.55m 高）斜看地面 —— 掠射角最容易暴露砖间空隙。
	var center: Vector3 = room.global_position
	_cam.global_position = center + Vector3(-6.0, 0.55, 7.0)
	_cam.look_at(center + Vector3(2.0, 0.0, -1.0), Vector3.UP)
	for _i in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_cam.current = true
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, tag]
	var err := image.save_png(ProjectSettings.globalize_path(path))
	print("SHOT tag=%s err=%d path=%s" % [tag, err, path])
	get_tree().quit(0)
