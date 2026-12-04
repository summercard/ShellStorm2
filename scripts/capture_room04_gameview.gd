extends SceneTree
## room_04 中央空洞改造的**游戏视角**验收图：按主相机真实参数斜视。
##
## 为什么不能只看顶视图：这次改动的全部意义是"3 m 墙 + 3 m 封盖不再挡视线"，
## 而顶视图对遮挡完全不敏感 —— 顶视时任何高度都投影成同一个形状。
## 只有用主相机的真实高度（`CAMERA_HEIGHT_M`）与后拖距离去看，才能判断
## 封盖会不会把走道遮住、能不能看到对面那条臂。
##
## 出图：outputs/exp01_topdown/_qa/room_04_游戏视角_*.png
##
## 跑法：godot --path "<项目根>" --resolution 1600x900 --script scripts/capture_room04_gameview.gd

const ROOM := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/f00_room_04_static_layout.tscn"
const OUT_DIR := "res://outputs/exp01_topdown/_qa"
## 与 TowerDescent3D 一致：相机高 10.262659、后拖 4.914455 + 远征01 偏移 2.6。
const CAM_HEIGHT_M := 10.262659
const CAM_TRAIL_M := 4.914455 + 2.6
const LOOK_HEIGHT_M := 0.45

## 取点：站在这三处看，能覆盖「贴着封盖看」「看对面臂」「看封盖背面」。
## ⚠ 取点必须让**相机位置**也在房内：`eye = at - forward * 后拖`，
## 后拖 7.5 m 时 at 贴墙就会把相机塞进墙里（实测首张出图是纯底色）。
const VIEWS := [
	{"name": "南臂朝北", "at": [10.0, 6.0], "yaw_deg": 0.0},
	{"name": "西竖臂朝东", "at": [-16.0, 0.0], "yaw_deg": -90.0},
	{"name": "东臂朝西", "at": [17.0, 12.0], "yaw_deg": 180.0},
]

var _holder: Node3D
var _cam: Camera3D
var _cursor := -1
var _staged := false


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_build_world()
	_advance()


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.010)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.84, 0.94)
	env.ambient_light_energy = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58.0, 24.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	root.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30.0, -140.0, 0.0)
	fill.light_energy = 0.45
	fill.light_color = Color(0.7, 0.8, 1.0)
	fill.shadow_enabled = false
	root.add_child(fill)

	_holder = Node3D.new()
	_holder.name = "Room"
	root.add_child(_holder)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 65.0
	_cam.near = 0.1
	_cam.far = 400.0
	_cam.current = true
	root.add_child(_cam)


func _advance() -> void:
	_cursor += 1
	if _cursor >= VIEWS.size():
		print("GAMEVIEW_DONE %d 张" % VIEWS.size())
		quit(0)
		return
	_staged = false
	for child in _holder.get_children():
		child.queue_free()
	var packed := load(ROOM) as PackedScene
	var room := packed.instantiate() as Node3D
	_holder.add_child(room)
	# 屋顶必须隐藏：房间里 12 m 高处还有一层普通屋顶，不摘就是黑屏。
	var roof := room.find_child("RoomRoof", true, false)
	if roof != null:
		(roof as Node3D).visible = false

	var view: Dictionary = VIEWS[_cursor]
	var at := Vector3(float(view["at"][0]), 0.0, float(view["at"][1]))
	var yaw := deg_to_rad(float(view["yaw_deg"]))
	# yaw=0 表示朝 -Z（北）。相机在朝向的反方向后拖。
	var forward := Vector3(sin(yaw), 0.0, -cos(yaw))
	# 必须用 `look_at_from_position`：`_initialize()` 阶段节点尚未进树，
	# `look_at()` 会报 "Node not inside tree" 并静默保持默认朝向（出图是纯背景色）。
	var eye := at - forward * CAM_TRAIL_M + Vector3.UP * CAM_HEIGHT_M
	_cam.look_at_from_position(eye, at + Vector3.UP * LOOK_HEIGHT_M, Vector3.UP)
	print("  view[%d] eye=(%.1f, %.1f, %.1f)" % [_cursor, eye.x, eye.y, eye.z])
	# 首帧的 framebuffer 是上一帧的残留（实测第一张会是纯底色），所以第一张等更久。
	_waiting = 40 if _cursor == 0 else 24


var _waiting := 0


func _process(_delta: float) -> bool:
	if _waiting > 0:
		_waiting -= 1
		return false
	if _cursor < 0 or _cursor >= VIEWS.size():
		return false
	var image := root.get_texture().get_image()
	if image != null and not image.is_empty():
		var name := str(VIEWS[_cursor]["name"])
		var out := ProjectSettings.globalize_path(OUT_DIR) + "/room_04_游戏视角_%s.png" % name
		image.save_png(out)
		print("saved %s" % out)
	_advance()
	return false
