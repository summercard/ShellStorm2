extends Node
## 远征03：按真实关卡渲染「每间房 · 45° 俯视」评审图。
##
## ## 与既有出图工具的区别
##
## - `_exp03_manor_shell_shots.gd` / `_exp03_furnishing_shots.gd`：把单个烘焙
##   `runtime_rooms/*.tscn` 拖进空场景，**自建**蓝色环境光 + 一盏假太阳 ⇒ 光影是评审灯。
## - `_exp03_seat_ingame_shot.gd`：走真实关卡，但出图前**关雾、另加环境光和太阳**。
##
## 本工具**只**动两处，光照一分不改：
##   1. 相机 = 垂直面 45° 的正交俯视；
##   2. 隐藏房间「上段墙」（`UpperRoomPerimeter`，2.8–11.9m 那段仅在俯视时挡住画面的实体）。
## 其余全部是游戏自身：`WorldEnvironment`（背景/环境光/色调映射/曝光/距离雾）、
## `DirectionalLight3D`、`Expedition03IndoorLightEnvelope`（每房顶光 bounce + 关灯底光）、
## 以及正式 TSCN 里的作者灯。
##
## 为什么必须隐藏上段墙：正交投影下 45° 仰角，高 h 的墙会遮盖其后 h 米地面。
## 上段墙高 9.1m（2.8→11.9），不摘掉的话任何房间都只剩一条缝。摘墙不影响光影。
##
## 房间灯默认 `authored_room_light_on = false`（游戏里要按开关），评审图取玩家开灯后的常态。
##
## ## 用法（必须真实渲染，headless 拍出来是黑的）
##
##   godot --path . tools/_exp03_rooms_45_shots.tscn
##
## 输出：`outputs/expedition03_rooms_45deg_<日期>/`

const LEVEL_SCENE: PackedScene = preload("res://scenes/ExpeditionLevel03_3D.tscn")
const OUT_DIR := "res://outputs/expedition03_rooms_45deg_20261210"
## 与 `_exp03_seat_ingame_shot.gd` 同一个种子，房间集合稳定、可对照。
const SEED := 1118653462
## 垂直面仰角。45° ⇒ 水平偏移 a、竖直偏移 a·tan(45°)=a。
const PITCH_DEG := 45.0
## 相机水平退距 = 房间跨度 × 该系数。
##
## 下限 0.9 是**几何硬约束**，不为观感：45° 时相机在 `(d, d, d)/√2` 方向，
## 水平投影到 x、z 轴各 `d/√2`。要让正交相机整个落在房外墙之外，必须
## `d/√2 > span/2` ⇒ `d > 0.707·span`；取 0.9 留余量，同时竖直高度 `0.9·span`
## 也能越过高 11.9m 的上段墙。小于这个值时相机会站在房间里，被四面室内上段墙
## 围成一口黑井（实测 15×15 房拍出来只剩中间一块亮斑）。
const BACK_RATIO := 0.9
## 游戏内相机到被看物的典型视距：高 `CAMERA_HEIGHT_M = 10.262659`、后移
## `CAMERA_DEFAULT_TRAILING_M = 4.914455` ⇒ √(10.26² + 4.91²) ≈ 11.4m。
##
## 关卡的雾是按这个距离调的（`fog_density = 0.04`、体积雾 `0.0057`）。正交 45° 俯视
## 必须把相机退到房外（否则穿入房间被近裁剪），视距变成 ~35m，雾的透射率
## `exp(-density · d)` 会掉到游戏内的 1/3，整屏糊成褐板。
##
## 补偿方式不是"调好看"，是**保持游戏内的等效透射率**：按 `play / shot` 等比缩放
## 两种雾的密度，使 35m 处看到的雾量等于 11.4m 处。除雾外不改任何光照参数。
const PLAY_VIEW_DISTANCE_M := 11.4
## 命令行可只拍一间：`--only hub_01`（试机位用，全量留空）。
var _only := ""
## 调试：`--pitch=90` 拍正俯视、`--ortho=0.5` 放大一倍，用于快速定位取景问题。
var _pitch_deg := PITCH_DEG
var _ortho_mul := 1.0

var _cam: Camera3D
var _shot := 0
## 关卡自带的 Environment 副本与「游戏视角下的原始雾密度」，用于按视距做等效补偿。
var _env: Environment
var _base_distance_fog := 0.0
var _base_volumetric_fog := 0.0
## 临时隐藏的非本房网格；每间房拍完还原，不影响下一间。
var _hidden: Array[MeshInstance3D] = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
		elif arg.begins_with("--pitch="):
			_pitch_deg = float(arg.trim_prefix("--pitch="))
		elif arg.begins_with("--ortho="):
			_ortho_mul = float(arg.trim_prefix("--ortho="))
	var level := LEVEL_SCENE.instantiate()
	level.set("test_mode", true)
	level.set("run_seed_override", SEED)
	add_child(level)
	for _i in 120:
		await get_tree().process_frame
	var rooms := level.get("_rooms") as Array
	print("LEVEL_READY rooms=%d seed=%d viewport=%s"
		% [rooms.size(), SEED, str(get_viewport().size)])
	_take_environment_snapshot()
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.05
	_cam.far = 600.0
	add_child(_cam)
	_cam.make_current()

	var index := 0
	for value in rooms:
		var room := value as DungeonRoom3D
		if room == null:
			continue
		index += 1
		if _only != "" and not room.room_id.contains(_only):
			continue
		await _shoot_room(room, index)

	print("ROOMSHOT_ALL_DONE %d" % _shot)
	get_tree().quit(0)


func _shoot_room(room: DungeonRoom3D, index: int) -> void:
	room.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
	room.ensure_shell_built()
	room.ensure_detail_built()
	var lit := room.set_room_light_on(true)
	_hide_upper_perimeter(room)
	_isolate_room(room.get_parent(), room)
	_hide_hud()
	for _i in 4:
		await get_tree().process_frame

	var dim := room.get_dimensions()
	var box := _room_visual_aabb(room)
	if box.size == Vector3.ZERO:
		box = AABB(room.global_position - Vector3(dim.x * 0.5, 0.0, dim.y * 0.5),
			Vector3(dim.x, 3.0, dim.y))
	var target := box.get_center()
	target.y = box.position.y + maxf(0.6, box.size.y * 0.25)
	_diag(room, box, target)

	# 45°：相机沿 (1,0,1) 方向水平退开 dh，竖直抬 dh·tan(45°)，故视线俯角恒为 45°。
	var pitch := deg_to_rad(_pitch_deg)
	var span := maxf(box.size.x, box.size.z)
	var dh := maxf(span * BACK_RATIO, 9.0)
	var offset := Vector3(1.0, 0.0, 1.0).normalized() * dh
	offset += Vector3.UP * (dh * tan(pitch))
	_cam.look_at_from_position(target + offset, target, Vector3.UP)
	_cam.size = _fit_ortho_size(box, target, offset) * _ortho_mul
	_apply_fog_for_distance(offset.length())

	for _i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var active := get_viewport().get_camera_3d()
	print("DIAG_CAM current=%s ours=%s pos=%s size=%.1f proj=%d"
		% [str(active.get_path()) if active != null else "null",
			str(active == _cam), str(_cam.global_position), _cam.size, _cam.projection])
	var file := "%02d_%s_%s_%dx%d.png" % [
		index, str(room.room_type), room.room_id.replace("/", "-"),
		roundi(dim.x), roundi(dim.y)]
	var error := image.save_png(OUT_DIR.path_join(file))
	print("ROOMSHOT %-46s dim=%.0fx%.0f lit=%s ortho=%.1f"
		% [file, dim.x, dim.y, str(lit), _cam.size])
	if error != OK:
		push_error("保存失败 %s: %s" % [file, error_string(error)])
	_shot += 1
	for _i in 2:
		await get_tree().process_frame


## 把一个世界包围盒投影到相机局部 XY，求刚好装下所需的正交尺寸。
## 必须这样算：斜视时房间的「屏幕高」不是它的边长，直接取 span 会切边。
func _fit_ortho_size(box: AABB, target: Vector3, offset: Vector3) -> float:
	var basis_inv := Basis.looking_at(-offset.normalized(), Vector3.UP).inverse()
	var viewport_size := Vector2(get_viewport().get_visible_rect().size)
	var aspect: float = viewport_size.x / maxf(1.0, viewport_size.y)
	var half_w := 0.0
	var half_h := 0.0
	for corner in 8:
		var p := box.position + Vector3(
			box.size.x * float(corner & 1),
			box.size.y * float((corner >> 1) & 1),
			box.size.z * float((corner >> 2) & 1))
		var local := basis_inv * (p - target)
		half_w = maxf(half_w, absf(local.x))
		half_h = maxf(half_h, absf(local.y))
	# 竖直方向 = 正交 size；水平方向 = size × aspect。留 8% 边距。
	return maxf(half_h * 2.16, half_w * 2.16 / aspect)


## 只留目标房：其余房间、走廊与邻房几何全部隐藏。
##
## 纯取景，不改本房光照 —— 邻房的灯本来就不该照亮本房（游戏内每房各自成篇）。
## 只关 `DungeonRoom3D.visible` 不够：走廊/连接件的网格不一定挂在房间下（实测
## small 房仍被隔壁墙板切成碎片），所以按「网格是否属于目标房」逐件判定。
func _isolate_room(level: Node, keep: DungeonRoom3D) -> void:
	_restore_visibility()
	for node in level.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or not mesh_instance.visible:
			continue
		# 仅投影的遮光片本来就不可见，别记进还原表。
		if mesh_instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if keep.is_ancestor_of(mesh_instance):
			continue
		_hidden.push_back(mesh_instance)
		mesh_instance.visible = false


func _restore_visibility() -> void:
	for node in _hidden:
		if is_instance_valid(node):
			node.visible = true
	_hidden.clear()


## 取证用诊断：打印包围盒与画面里最大的几件网格，定位「房间成了小菱形」这类取景错。
func _diag(room: DungeonRoom3D, box: AABB, target: Vector3) -> void:
	print("DIAG room=%s origin=%s box_pos=%s box_size=%s target=%s"
		% [room.room_id, str(room.global_position), str(box.position),
			str(box.size), str(target)])
	var rows: Array = []
	for node in room.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		if not mesh_instance.is_visible_in_tree():
			continue
		var world_box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
		rows.append({"name": str(mesh_instance.get_path()), "size": world_box.size.length(),
			"y": world_box.position.y, "box": world_box})
	rows.sort_custom(func(a, b): return float(a["size"]) > float(b["size"]))
	for i in mini(4, rows.size()):
		print("DIAG_BIG %s size=%.1f pos=%s"
			% [str(rows[i]["name"]), float(rows[i]["size"]), str(rows[i]["box"].position)])


## 上段墙（2.8–11.9m）只是俯视时的遮挡物，摘掉它不改变任何光照。
##
## ⚠ 不能用 `find_children("*", "")` 空 type 去筛：`type` 为空串时匹配不到任何节点，
## 会静默返回空数组（本工具第一版就这么踩了，拍出来是四面墙围着的黑井）。
func _hide_upper_perimeter(root: Node) -> void:
	_walk_hide_upper(root)


func _walk_hide_upper(node: Node) -> void:
	if str(node.name).begins_with("UpperRoomPerimeter"):
		for child in node.get_children():
			var n3 := child as Node3D
			if n3 != null:
				n3.visible = false
		return
	for child in node.get_children():
		_walk_hide_upper(child)


## 复制关卡 Environment 并接管 WorldEnvironment 引用。
##
## 必须复制：`TowerAtmosphere3D._apply_base_fog_density()` 会在每间房进出时
## 直接写 `_environment.fog_density`。改副本后原对象仍归它管，本工具的补偿值
## 不会被后续房间切换抹掉，也不反向污染关卡配置。
func _take_environment_snapshot() -> void:
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var world_env := node as WorldEnvironment
		if world_env == null or world_env.environment == null:
			continue
		var source := world_env.environment
		_base_distance_fog = source.fog_density
		_base_volumetric_fog = float(source.get("volumetric_fog_density"))
		_env = source.duplicate() as Environment
		world_env.environment = _env
		print("ENV_SNAPSHOT fog=%.4f vol=%.4f tonemap=%d exposure=%.2f"
			% [_base_distance_fog, _base_volumetric_fog,
				_env.tonemap_mode, _env.tonemap_exposure])
		return
	push_error("找不到 WorldEnvironment，雾补偿跳过")


## 保持「游戏内视距下的等效雾量」：透射率 exp(-d·ρ) 相等 ⇒ ρ_shot = ρ_play · d_play / d_shot。
func _apply_fog_for_distance(distance_m: float) -> void:
	if _env == null or distance_m <= 0.01:
		return
	var scale := PLAY_VIEW_DISTANCE_M / distance_m
	_env.fog_density = _base_distance_fog * scale
	if float(_env.get("volumetric_fog_density")) > 0.0:
		_env.set("volumetric_fog_density", _base_volumetric_fog * scale)


## 评审图不要 HUD；CanvasLayer 只影响绘制，不影响 3D 光照。
func _hide_hud() -> void:
	for node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false


## 房间可见几何的世界包围盒；跳过仅投影（SHADOWS_ONLY）的遮光片。
func _room_visual_aabb(room: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for node in room.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		if mesh_instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if not mesh_instance.is_visible_in_tree():
			continue
		var world_box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
		box = world_box if first else box.merge(world_box)
		first = false
	return box
