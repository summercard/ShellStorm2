extends SceneTree
## 98F 四间房的正交俯视截图（一次性交付物，不进运行路径）。
##
## 做法照 `capture_exp01_room_topdown.gd`：**真美术**俯拍 + 米制标注，
## 不画示意方块。区别是 98F 的房不是独立 static_layout.tscn，而是
## `TowerDescent3D` 按区块00 摆位源现装的，所以这里走塔楼实例 + 逐房取景。
##
## 三个必须踩过的坑（来自 exp01 那次）：
##   · 顶板要藏掉，否则俯视只看得到板面。区块00 的顶板节点名是 `RoomRoof`，
##     关 `enable_optional_room_roof` 只在**建房时**生效，已经建好只能事后隐藏。
##   · 只显示当前这间房与它的门：其余房间的墙会侵入画框。
##   · 关掉 HUD / 玩家 / 怪物，否则俯视图里出现小人头和血条。
##
## 用法（工程根目录，**不能 --headless**：dummy 驱动截不到画面）：
##   godot --path . --resolution 1500x1500 --script scripts/capture_floor98_topdown.gd

const OUT_DIR := "res://outputs/floor98_topdown"
const RUN_SEED := 990199
## 正交边长 = 房间长边 + 该边距（米，单侧）。留白给圆点与门箭头。
const MARGIN_M := 6.0
const CAM_HEIGHT := 60.0
const SHOT_PX := 1400
const SETTLE_FRAMES := 8

## 房 id → 输出文件名。顺序 = 玩家行进顺序（东→西）。
const ROOMS := [
	["floor_01_entry", "01_lobby"],
	["floor_01_hub", "02_corridor"],
	["floor_01_main_02", "03_meeting_room"],
	["floor_01_exit", "04_master_office"],
]

var _tower: TowerDescent3D
var _index := -1
var _wait := 0
var _shot_done := false
var _report: Array[String] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	_tower = scene.instantiate() as TowerDescent3D
	_tower.test_mode = true
	_tower.run_seed_override = RUN_SEED
	root.add_child(_tower)
	# 首帧只做装载；真正的截帧在 _process 里按帧推进。
	_wait = 0


func _process(_delta: float) -> bool:
	if _tower == null:
		return false
	if _index < 0:
		_wait += 1
		if _wait < SETTLE_FRAMES:
			return false
		if not bool(_tower.call("generate_through_floor_for_test", 98)):
			_report.append("ERROR=floor98_not_generated")
			_finish()
			return true
		_wait = 0
		_index = 0
		return false
	if _index >= ROOMS.size():
		return false
	if _wait < SETTLE_FRAMES:
		_wait += 1
		return false
	if not _shot_done:
		_shot(_index)
		_shot_done = true
		_wait = 0
		return false
	if _wait < 3:
		_wait += 1
		return false
	_index += 1
	_shot_done = false
	_wait = 0
	if _index >= ROOMS.size():
		_finish()
		return true
	return false


func _shot(slot: int) -> void:
	var room_id := str(ROOMS[slot][0])
	var slug := str(ROOMS[slot][1])
	var rooms := _tower.get("_room_by_id") as Dictionary
	var room := rooms.get(room_id) as DungeonRoom3D
	if room == null:
		_report.append("MISSING_ROOM=%s" % room_id)
		return
	# 藏顶板：俯视的唯一前提。
	for value in room.find_children("*", "Node3D", true, false):
		var node := value as Node3D
		if str(node.name).begins_with("RoomRoof"):
			node.visible = false

	var dimensions := room.call("get_dimensions") as Vector2
	var span := maxf(dimensions.x, dimensions.y) + MARGIN_M * 2.0
	var center := room.global_position

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = span
	cam.near = 0.05
	cam.far = CAM_HEIGHT * 3.0
	cam.position = center + Vector3(0.0, CAM_HEIGHT, 0.0)
	# 正交朝下不能 look_at：up 与视线共线会退化，直接写欧拉角。
	cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	root.add_child(cam)
	cam.current = true

	var viewport := root.get_viewport()
	viewport.size = Vector2i(SHOT_PX, SHOT_PX)
	await process_frame
	await process_frame
	var image := viewport.get_texture().get_image()
	var path := "%s/%s_%s.png" % [OUT_DIR, slug, room_id]
	if image == null or image.is_empty():
		_report.append("EMPTY_IMAGE=%s" % room_id)
	else:
		image.save_png(ProjectSettings.globalize_path(path))
		_report.append("SAVED=%s span=%.2f size=%.2fx%.2f center=(%.2f,%.2f)" % [
			path, span, dimensions.x, dimensions.y, center.x, center.z,
		])
	cam.queue_free()


func _finish() -> void:
	for line in _report:
		print(line)
	quit(0)
