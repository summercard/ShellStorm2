extends Node
## 98F 四间房的正交俯视截图（一次性交付物，不进运行路径）。
##
## 做法照 `scripts/capture_exp01_room_topdown.gd`：**真美术**俯拍 + 米制标注，
## 不画示意方块。区别是 98F 的房不是独立 static_layout.tscn，而是
## `TowerDescent3D` 按区块00 摆位源现装的，所以这里走塔楼实例 + 逐房取景。
##
## 为什么是 Node + tscn 而不是 `--script`：`--script` 模式不注册 autoload，
## `WastelandLight3D` / `RoomDoor3D` 这些依赖 `BaseManager` / `AudioManager`
## 的脚本会整体编译失败，房间壳根本建不出来。
##
## 三个必须处理的点：
##   · 顶板要藏掉，否则俯视只看得到板面。区块00 的顶板节点名是 `RoomRoof`，
##     关 `enable_optional_room_roof` 只在**建房时**生效，已建好只能事后隐藏。
##   · 玩家与 HUD 要挪开/关掉，否则画面里出现小人和血条。
##   · 正交朝下不能 `look_at`（up 与视线共线会退化），直接写欧拉角。
##
## 用法（工程根目录，**不能 --headless**：dummy 驱动截不到画面）：
##   godot --path . --resolution 1400x1400 res://tools/capture_floor98_topdown.tscn

const OUT_DIR := "res://outputs/floor98_topdown"
const RUN_SEED := 990199
## 正交边长 = 房间长边 + 该边距（米，单侧）。留白给圆点与门箭头。
const MARGIN_M := 2.5
## 俯拍高度：必须**落在本层内部**（地面与天花板之间）。
##
## 这个数字是最容易踩的坑：一开始按 exp01 的习惯把相机拉到 +60 m，
## 结果相机穿过了 99F / 100F 的楼板，拍到的是一片均匀的楼板色
## （像素统计：全图只有 224 种颜色、前五种占了 79%）。
## 98F 层高 12 m，地面世界 y = −24，所以相机 y 取地面 + 8 就在本层内。
const CAM_HEIGHT := 8.0
const CAM_FAR := 24.0
const SHOT_PX := 1400

## 房 id → 输出文件名。顺序 = 玩家行进顺序（东→西）。
const ROOMS := [
	["floor_01_entry", "01_lobby"],
	["floor_01_hub", "02_corridor"],
	["floor_01_main_02", "03_meeting_room"],
	["floor_01_exit", "04_master_office"],
]
## 每张图的世界范围与像素尺寸写进这份 JSON，供网页生成器把米换成像素。
## 不写死比例：换房间、改 MARGIN 之后网页端不用跟着改代码。
const MANIFEST_PATH := "res://outputs/floor98_topdown/manifest.json"

var _tower: TowerDescent3D
var _report: Array[String] = []
var _manifest: Array = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	_tower = scene.instantiate() as TowerDescent3D
	_tower.test_mode = true
	_tower.run_seed_override = RUN_SEED
	add_child(_tower)
	await _settle(12)
	if not bool(_tower.call("generate_through_floor_for_test", 98)):
		_report.append("ERROR=floor98_not_generated")
		_finish()
		return
	await _settle(10)
	_hide_hud()
	_build_capture_world()
	await _settle(4)
	for slot in ROOMS.size():
		await _shot(slot)
	_finish()


func _hide_hud() -> void:
	for value in _tower.find_children("*", "CanvasLayer", true, false):
		(value as CanvasLayer).visible = false
	var player := _tower.get("player") as Node3D
	if player != null:
		player.visible = false


## 自建环境与光照。98F 是「未开灯的办公室」，原环境几乎是黑的，
## 直接拍只会得到一张灰度接近 0 的图（实测全图前三种颜色占 44%，全是暗蓝）。
## 俯拍要的是「读得清布局」，所以这里换成中性的高环境光 + 正上方平行光，
## 与 exp01 那次的处理一致。
func _build_capture_world() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.055, 0.075, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.88, 0.92, 1.0)
	env.ambient_light_energy = 2.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.98, 0.94)
	# 正上方朝下；斜一点点让墙面有明暗差，纯垂直会让所有墙一样亮。
	sun.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	sun.shadow_enabled = false
	add_child(sun)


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
	# 只留这一间房：其余房间的地板会把画框填满格子，读不出哪块是本间
	# （第一版实测：15×15 的房只占画面中间 600 px，四周全被邻房地板填满）。
	var rooms_all := _tower.get("_rooms") as Array
	for value in rooms_all:
		var other := value as DungeonRoom3D
		if other != null and other != room:
			other.visible = false

	var dimensions := room.call("get_dimensions") as Vector2
	var span := maxf(dimensions.x, dimensions.y) + MARGIN_M * 2.0
	var center := room.global_position

	# 先把玩家放进这间房：房间的可见壳体是按「当前房 + 邻房」流送的，
	# 玩家留在 99F 基地时 98F 只有记录没有网格，俯拍就是一张空背景
	# （实测第一版整个画面一片灰蓝，就是漏了这一步）。
	var player := _tower.get("player") as Node3D
	if player != null:
		player.global_position = center + Vector3(0.0, 4.0, 0.0)
		player.visible = false
		_tower.call("_refresh_physical_location_authority", true)
		await _settle(14)
		_report.append("DIAG room=%s player_at=(%.2f,%.2f,%.2f) current_floor=%s" % [
			room_id, player.global_position.x, player.global_position.y, player.global_position.z,
			str(_tower.call("_current_floor_number")),
		])
		var meshes := 0
		var visible_meshes := 0
		var box := AABB()
		var first := true
		for value in room.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := value as MeshInstance3D
			meshes += 1
			if not mesh_node.is_visible_in_tree():
				continue
			visible_meshes += 1
			var world := mesh_node.global_transform * mesh_node.get_aabb()
			box = world if first else box.merge(world)
			first = false
		_report.append("DIAG meshes=%d visible=%d aabb=%s" % [
			meshes, visible_meshes, str(box) if not first else "none",
		])
		# 找出「压在头顶」的那层：顶点高于房心 8 m 的网格，逐个报名字。
		var head: Array[String] = []
		for value in room.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := value as MeshInstance3D
			var world := mesh_node.global_transform * mesh_node.get_aabb()
			if world.position.y > center.y + 8.0:
				head.append("%s(y=%.1f..%.1f)" % [
					str(mesh_node.get_path()).replace(str(room.get_path()) + "/", ""),
					world.position.y, world.end.y,
				])
		head.sort()
		_report.append("DIAG head_meshes=%d :: %s" % [head.size(), " | ".join(head.slice(0, 12))])
		# 流送会把顶板重新装出来，进来之后要再藏一次。
		for value in room.find_children("*", "Node3D", true, false):
			var node := value as Node3D
			if str(node.name).begins_with("RoomRoof"):
				node.visible = false

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = span
	cam.near = 0.05
	cam.far = CAM_FAR
	cam.position = center + Vector3(0.0, CAM_HEIGHT, 0.0)
	cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	add_child(cam)
	cam.current = true
	await _settle(8)
	var active := get_viewport().get_camera_3d()
	_report.append("DIAG camera=%s pos=%s size=%.1f ortho=%s" % [
		str(active.name) if active != null else "none",
		str(active.global_position) if active != null else "-",
		active.size if active != null else -1.0,
		str(active.projection == Camera3D.PROJECTION_ORTHOGONAL) if active != null else "-",
	])

	var viewport := get_viewport()
	viewport.size = Vector2i(SHOT_PX, SHOT_PX)
	await _settle(3)
	var image := viewport.get_texture().get_image()
	var path := "%s/%s_%s.png" % [OUT_DIR, slug, room_id]
	if image == null or image.is_empty():
		_report.append("EMPTY_IMAGE=%s" % room_id)
	else:
		image.save_png(ProjectSettings.globalize_path(path))
		_report.append("SAVED=%s span=%.2f size=%.2fx%.2f center=(%.2f,%.2f)" % [
			path, span, dimensions.x, dimensions.y, center.x, center.z,
		])
		_manifest.append({
			"room_id": room_id,
			"slug": slug,
			"png": "%s_%s.png" % [slug, room_id],
			"px": SHOT_PX,
			"span_m": span,
			"center": [center.x, center.z],
			"size": [dimensions.x, dimensions.y],
			"floor_y": center.y,
		})
	cam.queue_free()
	await _settle(2)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame


func _finish() -> void:
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_manifest, "  ", true))
		file.close()
		_report.append("MANIFEST=%s rooms=%d" % [MANIFEST_PATH, _manifest.size()])
	for line in _report:
		print(line)
	get_tree().quit(0)
