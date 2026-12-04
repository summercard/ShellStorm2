extends Node
## 楼梯落地双开门电梯墙验收。
##
## 在真实 TowerDescent3D 主场景 test_mode 中提交 98F，并按需激活
## Blocks/Stairs/OfficeNorthPassage；99F 与 98F 两个落点都只读验收：
## 单位缩放、闭门初态、双扇动画轨迹、独占静态碰撞、落点坐标，以及
## 99F/98F 的电梯件不会被复制到相邻槽、楼板或深井副本。
##
## 可选：--capture-elevators
## 将 99F / 98F 各截一张真实渲染相机图到 OS.get_environment("ELEVATOR_QA_OUT")。

const TOWER_SCENE_PATH := "res://scenes/TowerDescent3D.tscn"
const ELEVATOR_SCENE_PATH := "res://assets/art/environments/base_facility_3d/runtime/env_base99_wall_elevator_5x12/env_base99_wall_elevator_5x12_root_top3d.tscn"
const BASE_ELEVATOR_PATH := "Blocks/Base/Floor_99/ClosedElevator99F"
const OFFICE_ROUTE_PATH := "Blocks/Stairs/OfficeNorthPassage"
const OFFICE_ELEVATOR_PATH := OFFICE_ROUTE_PATH + "/ClosedElevator98F"
const EXPECTED_BASE_POSITION := Vector3(49.85, -12.0, 2.5)
const EXPECTED_OFFICE_POSITION := Vector3(-67.35, -24.0, -8.5)
const POSITION_TOLERANCE := 0.08
const SCALE_TOLERANCE := 0.01
const RAY_DEPTH_M := 3.0
const FRONT_OFFSET_M := 0.75
const LEFT_ANIMATION := &"Elevator_LeftSlide"
const RIGHT_ANIMATION := &"Elevator_RightSlide"
const DOOR_ASSET_ID := "ENV-BASE99-WALL-ELEVATOR-5X12"

var _failures: Array[String] = []
var _checks := 0
var _tower: Node3D
var _capture_enabled := false
var _capture_out := ""


func _ready() -> void:
	_capture_enabled = "--capture-elevators" in OS.get_cmdline_user_args()
	_capture_out = OS.get_environment("ELEVATOR_QA_OUT")
	var scene := load(TOWER_SCENE_PATH) as PackedScene
	_check(scene != null, "TowerDescent3D.tscn 加载失败")
	if scene == null:
		_finish()
		return
	_tower = scene.instantiate() as Node3D
	_check(_tower != null, "主场景根节点实例化失败")
	if _tower == null:
		_finish()
		return
	if _tower.get("test_mode") != null:
		_tower.set("test_mode", true)
	if _tower.get("run_seed_override") != null:
		_tower.set("run_seed_override", 990098)
	add_child(_tower)
	await _settle()

	# 98F 不依赖真实玩家走到门前；只提交到目标层，再显式激活 office route。
	var committed := bool(_tower.call("generate_through_floor_for_test", 98))
	_check(committed, "generate_through_floor_for_test(98) 返回 false")
	await _settle()
	var office_route := _tower.get_node_or_null(OFFICE_ROUTE_PATH) as Node3D
	_check(office_route != null, "98F OfficeNorthPassage 节点不存在")
	if office_route != null:
		if office_route.has_method("build_deep_shaft"):
			office_route.call("build_deep_shaft")
		if office_route.has_method("set_route_active"):
			office_route.call("set_route_active", true)
	await _settle()

	var base_elevator := _tower.get_node_or_null(BASE_ELEVATOR_PATH) as Node3D
	var office_elevator := _tower.get_node_or_null(OFFICE_ELEVATOR_PATH) as Node3D
	_check(base_elevator != null, "99F 缺少 %s" % BASE_ELEVATOR_PATH)
	_check(office_elevator != null, "98F 缺少 %s" % OFFICE_ELEVATOR_PATH)
	if base_elevator != null:
		_check_elevator(base_elevator, EXPECTED_BASE_POSITION, Vector3(-1.0, 0.0, 0.0), "99F")
	if office_elevator != null:
		_check_elevator(office_elevator, EXPECTED_OFFICE_POSITION, Vector3(1.0, 0.0, 0.0), "98F")

	_check_no_elevator_copies(office_route, base_elevator, office_elevator)
	if _capture_enabled and base_elevator != null and office_elevator != null:
		await _capture_elevator(base_elevator, "99F", Vector3(-1.0, 0.0, 0.0))
		await _capture_elevator(office_elevator, "98F", Vector3(1.0, 0.0, 0.0))
	_finish()


func _check_elevator(root: Node3D, expected_position: Vector3, front_direction: Vector3, label: String) -> void:
	_check(root.get_meta("asset_id", "") == DOOR_ASSET_ID, "%s asset_id 不是 %s" % [label, DOOR_ASSET_ID])
	_check(root.get_meta("component", "") == "wall_elevator", "%s component 不是 wall_elevator" % label)
	_check(root.global_position.distance_to(expected_position) <= POSITION_TOLERANCE,
		"%s 世界坐标 %s，期望 %s" % [label, str(root.global_position), str(expected_position)])
	_check(root.global_transform.basis.get_scale().distance_to(Vector3.ONE) <= SCALE_TOLERANCE,
		"%s 根节点单位缩放异常：%s" % [label, str(root.global_transform.basis.get_scale())])
	_check(float(root.get_meta("grid_unit_m", 0.0)) == 5.0, "%s grid_unit_m 不是 5" % label)
	_check((root.get_meta("dimensions_m", Vector3.ZERO) as Vector3).is_equal_approx(Vector3(5.0, 12.0, 0.3)),
		"%s dimensions_m 不是 5x12x0.3" % label)
	_check(root.get_meta("door_initial_state", "") == "closed", "%s 不是 closed 初态" % label)
	_check(not bool(root.get_meta("door_autoplay", true)), "%s door_autoplay 未关闭" % label)
	_check(root.get_meta("door_behavior", "") == "none_in_prefab_control_animation_only",
		"%s 存在 prefab 自动行为" % label)
	_check(root.get_meta("control_animations", []).has(LEFT_ANIMATION), "%s 缺少左扇动画名" % label)
	_check(root.get_meta("control_animations", []).has(RIGHT_ANIMATION), "%s 缺少右扇动画名" % label)

	var animation_player := _find_animation_player(root)
	_check(animation_player != null, "%s 缺少 AnimationPlayer" % label)
	if animation_player != null:
		_check(not animation_player.is_playing(), "%s 装载后动画正在自动播放" % label)
		_check(animation_player.has_animation(LEFT_ANIMATION), "%s 缺少 Elevator_LeftSlide 轨迹" % label)
		_check(animation_player.has_animation(RIGHT_ANIMATION), "%s 缺少 Elevator_RightSlide 轨迹" % label)
		if animation_player.has_animation(LEFT_ANIMATION):
			_check(_animation_has_motion(animation_player.get_animation(LEFT_ANIMATION)), "%s 左扇没有可动轨迹" % label)
		if animation_player.has_animation(RIGHT_ANIMATION):
			_check(_animation_has_motion(animation_player.get_animation(RIGHT_ANIMATION)), "%s 右扇没有可动轨迹" % label)

	var door_body := root.get_node_or_null("ClosedDoorStaticBox") as StaticBody3D
	_check(door_body != null, "%s 缺少 ClosedDoorStaticBox" % label)
	if door_body != null:
		_check(door_body.collision_layer & 1 != 0, "%s 闭门 body 未在世界碰撞层" % label)
		_check(door_body.get_meta("role", "") == "closed_door_full_slot_collision",
			"%s 闭门 body role 不正确" % label)
		var shapes := door_body.find_children("*", "CollisionShape3D", true, false)
		_check(shapes.size() == 1, "%s 闭门 body 碰撞形状数量=%d，期望独占1个" % [label, shapes.size()])
		if shapes.size() == 1:
			var shape := shapes[0] as CollisionShape3D
			var box := shape.shape as BoxShape3D
			_check(box != null, "%s 闭门碰撞不是 BoxShape3D" % label)
			if box != null:
				_check(box.size.is_equal_approx(Vector3(5.0, 12.0, 0.3)),
					"%s 闭门碰撞尺寸为 %s，期望 5x12x0.3" % [label, str(box.size)])
		_check_closed_door_ray(root, door_body, expected_position, front_direction, label)


func _check_closed_door_ray(root: Node3D, door_body: StaticBody3D, center: Vector3, front_direction: Vector3, label: String) -> void:
	var space := get_viewport().get_world_3d().direct_space_state
	var seam := center + Vector3.UP * 1.30
	var start := seam + front_direction * FRONT_OFFSET_M
	var end := seam - front_direction * RAY_DEPTH_M
	var query := PhysicsRayQueryParameters3D.create(start, end, 1)
	query.collide_with_areas = false
	var first := space.intersect_ray(query)
	_check(not first.is_empty(), "%s 闭门射线没有命中任何碰撞" % label)
	if first.is_empty():
		return
	var hit := first.get("collider") as Node
	_check(hit == door_body or (hit != null and door_body.is_ancestor_of(hit)),
		"%s 射线首命中不是自身独占闭门 body：%s" % [label, str(hit)])
	var exclude_query := PhysicsRayQueryParameters3D.create(start, end, 1)
	exclude_query.collide_with_areas = false
	exclude_query.exclude = [door_body.get_rid()]
	var behind := space.intersect_ray(exclude_query)
	_check(behind.is_empty(), "%s 排除闭门 body 后仍命中墙背/重复碰撞：%s" % [label, str(behind.get("collider"))])


func _check_no_elevator_copies(office_route: Node3D, base_elevator: Node3D, office_elevator: Node3D) -> void:
	var base_nodes := _nodes_named(_tower, "ClosedElevator99F")
	var office_nodes := _nodes_named(_tower, "ClosedElevator98F")
	_check(base_nodes.size() == 1, "ClosedElevator99F 全树出现%d次，存在复制" % base_nodes.size())
	_check(office_nodes.size() == 1, "ClosedElevator98F 全树出现%d次，存在复制" % office_nodes.size())
	if base_elevator != null:
		_check(_tower.get_path_to(base_elevator) == NodePath(BASE_ELEVATOR_PATH), "99F 电梯不在 Floor_99 正式槽位")
	if office_elevator != null:
		_check(office_elevator.get_parent() == office_route, "98F 电梯不直接归 OfficeNorthPassage")
	var deep_shaft := office_route.get_node_or_null("DeepShaft") as Node
	if deep_shaft != null:
		_check(_nodes_named(deep_shaft, "ClosedElevator98F").is_empty(), "深井副本复制了 ClosedElevator98F")
		_check(_nodes_with_asset(deep_shaft, DOOR_ASSET_ID).is_empty(), "深井副本复制了电梯墙资产")
	_check(_nodes_with_asset(_tower.get_node_or_null("Blocks/Battle") as Node, DOOR_ASSET_ID).is_empty(),
		"楼板/相邻战斗槽复制了电梯墙资产")


func _find_animation_player(root: Node) -> AnimationPlayer:
	var players := root.find_children("*", "AnimationPlayer", true, false)
	return players[0] as AnimationPlayer if not players.is_empty() else null


func _animation_has_motion(animation: Animation) -> bool:
	if animation == null or animation.get_track_count() == 0:
		return false
	for track_index in animation.get_track_count():
		var track_type := animation.track_get_type(track_index)
		if track_type not in [Animation.TYPE_VALUE, Animation.TYPE_POSITION_3D]:
			continue
		if animation.track_get_key_count(track_index) < 2:
			continue
		var first = animation.track_get_key_value(track_index, 0)
		for key_index in range(1, animation.track_get_key_count(track_index)):
			var sample = animation.track_get_key_value(track_index, key_index)
			if first is Vector3 and sample is Vector3 and (sample as Vector3).distance_to(first as Vector3) > 0.05:
				return true
	return false


func _nodes_named(root: Node, node_name: String) -> Array[Node]:
	var result: Array[Node] = []
	if root == null:
		return result
	for node in root.find_children("*", "Node", true, false):
		if node.name == node_name:
			result.append(node)
	return result


func _nodes_with_asset(root: Node, asset_id: String) -> Array[Node]:
	var result: Array[Node] = []
	if root == null:
		return result
	for node in root.find_children("*", "Node", true, false):
		if str(node.get_meta("asset_id", "")) == asset_id:
			result.append(node)
	return result


func _capture_elevator(elevator: Node3D, label: String, front_direction: Vector3) -> void:
	if _capture_out.is_empty():
		push_warning("--capture-elevators 已指定，但 ELEVATOR_QA_OUT 为空；跳过 %s 截图" % label)
		return
	DirAccess.make_dir_recursive_absolute(_capture_out)
	var camera := Camera3D.new()
	add_child(camera)
	var target := elevator.global_position + Vector3.UP * 1.75
	camera.global_position = elevator.global_position + front_direction * 5.5 + Vector3.UP * 2.65
	camera.look_at(target, Vector3.UP)
	camera.current = true
	var fill := OmniLight3D.new()
	fill.name = "ElevatorQAFill_%s" % label
	fill.light_color = Color(0.35, 0.75, 0.9)
	fill.light_energy = 0.75
	fill.omni_range = 14.0
	fill.set_meta("qa_only", true)
	_tower.add_child(fill)
	fill.global_position = elevator.global_position + front_direction * 2.5 + Vector3.UP * 5.0
	await _settle()
	var image := get_viewport().get_texture().get_image()
	var output_path := _capture_out.path_join("elevator_%s.png" % label.to_lower())
	_check(image != null and image.save_png(output_path) == OK, "%s 截图保存失败：%s" % [label, output_path])
	fill.queue_free()


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		return true
	_failures.append(message)
	print("  [FAIL] %s" % message)
	return false


func _finish() -> void:
	if _tower != null and is_instance_valid(_tower):
		_tower.queue_free()
	await get_tree().process_frame
	print("\n########## STAIR LANDING ELEVATOR 验收 ##########")
	print("-- 断言数 = %d，失败数 = %d" % [_checks, _failures.size()])
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("STAIR_LANDING_ELEVATORS_OK checks=%d" % _checks)
		get_tree().quit(0)
		return
	print("STAIR_LANDING_ELEVATORS_FAILED failures=%d" % _failures.size())
	get_tree().quit(1)
