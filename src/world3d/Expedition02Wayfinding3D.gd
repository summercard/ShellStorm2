extends Node3D
## 17 号病区疏散标线。只读运行时端口和封门状态，标线没有碰撞、交互或任务状态。
const EXIT := Color("85f4ce")
const SUPPLY := Color("8ecfff")
const RISK := Color("ffbd70")
const SIGNS := {
	3: {
		"entry": [["room_01", "17 号病区 · 西侧下楼", EXIT]],
		"room_01": [["room_02", "手电照门 · 留好退路", RISK]],
		"room_02": [["branch_a", "药房 · 补给", SUPPLY], ["m1", "西侧楼梯", EXIT]],
		"branch_a": [["room_02", "返回候诊区", EXIT]],
		"m1": [["v4", "南廊 · 下行方向", EXIT], ["v2", "北廊 · 转诊区", RISK]],
		"v4": [["b2", "南廊", EXIT]], "b2": [["b1", "往抢救室", EXIT]],
		"m2": [["v3", "南廊 · 下行方向", EXIT]],
		"m0": [["v6", "南廊 · 下行方向", EXIT]],
		"v6": [["b0", "往抢救室", EXIT]], "v3": [["b1", "往抢救室", EXIT]],
		"t2": [["v1", "返回中廊", EXIT], ["corner_hall", "转诊厅 · 封锁区", RISK]],
		"v1": [["m2", "往中廊", EXIT]], "v5": [["m0", "往中廊", EXIT]],
		"b1": [["b0", "往抢救室", EXIT]], "b0": [["room_04", "抢救室 · 封锁区", RISK]],
		"room_04": [["exit_stair", "下行 · 住院区", EXIT]],
	},
	2: {
		"entry": [["west", "廊内红圈 · 圈外照稳 1 秒", EXIT]],
		"west": [["up", "北廊 · 远袭", RISK], ["sw", "南廊 · 近战", EXIT]],
		"n1": [["branch_c", "术前室 · 药水", SUPPLY]],
		"n2": [["n3", "东侧楼梯", EXIT], ["cross", "换道 · 当心两端", RISK]],
		"n3": [["down", "东侧楼梯", EXIT]],
		"s1": [["branch_e", "药品库 · 电池", SUPPLY], ["s2", "东侧楼梯", EXIT]],
		"s2": [["se", "东侧楼梯", EXIT]], "east": [["exit_stair", "下行 · 急诊区", EXIT]],
	},
	1: {
		"entry": [["e", "后院在西侧 · 走廊可突围", EXIT]],
		"e": [["ve", "北绕 · 冷藏区", EXIT], ["theatre", "封门 · 药水", RISK]],
		"s": [["vm", "中路 · 红圈", RISK], ["w", "西路 · 强攻", EXIT]],
		"w": [["vw", "后院", EXIT], ["branch_b", "器械库 · 电池", SUPPLY]],
		"m3": [["rise", "北绕", EXIT], ["m2", "近路 · 当心身后", RISK]],
		"m2": [["m1", "后院", EXIT]],
		"top": [["branch_a", "冷藏室 · 药水", SUPPLY], ["fall", "后院", EXIT]],
		"m1": [["extraction", "后院 · 撤离", EXIT]],
	}
}

var _tower: TowerDescent3D
var _routes: Dictionary
var _key_by_id := {}
var _visited := {}
var _current := ""
var _markers: Array[Node3D] = []
var _active: Array = []


func setup(tower: TowerDescent3D, number: int) -> void:
	_tower = tower
	_routes = SIGNS.get(number, {})
	for value in tower._rooms:
		var room := value as DungeonRoom3D
		var record: Dictionary = tower._find_record(room.room_id)
		_key_by_id[room.room_id] = str(record.get("floor_plan_key", record.get("key", "")))
	for index in range(2):
		_markers.append(_make_marker(index))
	_process(0.0)


func _make_marker(index: int) -> Node3D:
	var marker := Node3D.new()
	marker.name = "Direction%d" % index
	add_child(marker)
	marker.hide()
	var arrow := MeshInstance3D.new()
	arrow.name = "Arrow"
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [0.0, 0.46]:
		for side in [-1.0, 1.0]:
			var a := Vector3(0, 0, z - 0.5)
			var b := Vector3(side * 0.54, 0, z - 0.14)
			var d := Vector3(0, 0, 0.18)
			for point in [a, b, b+d, a, b+d, a+d]:
				mesh.surface_add_vertex(point)
	mesh.surface_end()
	arrow.mesh = mesh
	arrow.scale = Vector3.ONE * 0.72
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	arrow.material_override = mat
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(arrow)
	var caption := Label3D.new()
	caption.name = "Caption"
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	caption.font_size = 44
	caption.pixel_size = 0.0065
	caption.outline_size = 9
	caption.outline_modulate = Color("142633")
	caption.position.y = 0.16
	caption.no_depth_test = true
	caption.render_priority = 2
	marker.add_child(caption)
	return marker


func _enter(room: DungeonRoom3D) -> void:
	_active.clear()
	for marker in _markers:
		marker.hide()
	if room == null:
		return
	var key := str(_key_by_id.get(room.room_id, ""))
	_visited[key] = true
	for spec in _routes.get(key, []):
		for port in room.connection_ports:
			var target := str(port.get("target_room_id", ""))
			if _key_by_id.get(target, "") != spec[0]:
				continue
			var color: Color = spec[2]
			if _visited.has(spec[0]) and (color == SUPPLY or spec[0] == "theatre"):
				break
			var marker := _markers[_active.size()]
			var outward := Vector3(port.outward[0], 0, port.outward[1])
			var point := Vector3(port.position_m[0], 0.075, port.position_m[1])
			marker.global_position = room.to_global(point - outward * 1.45)
			var arrow := marker.get_node("Arrow") as MeshInstance3D
			arrow.rotation.y = atan2(-outward.x, -outward.z)
			(arrow.material_override as StandardMaterial3D).albedo_color = color
			var caption := marker.get_node("Caption") as Label3D
			# 俯视镜头下竖直抬高文字仍会盖住箭头。沿画面上下分开放置，给玩家脚下留空。
			caption.position.z = 0.92 if outward.z > 0.5 else -0.92
			caption.text = spec[1]
			caption.modulate = color
			var door: RoomDoor3D = room.get_door_node_towards(target) if key == "room_01" else null
			_active.append(door)
			break


func _process(_delta: float) -> void:
	if _tower == null or _tower.player == null:
		return
	var id := _tower.get_current_room_id()
	if id != _current:
		_current = id
		_enter(_tower._room_by_id.get(id) as DungeonRoom3D)
	visible = not (_tower._completed or _tower._expedition_display_floor_transitioning
		or _tower._expedition_loading_active or _tower._room_is_sealed(id))
	if not visible:
		return
	for i in _active.size():
		var door := _active[i] as RoomDoor3D
		var marker := _markers[i]
		var controller = _tower.get_expedition02_floor3_gameplay() if door != null else null
		if controller != null and controller.is_door_crawl_visible():
			marker.hide()
			continue
		marker.visible = (door == null or not door.is_open) and (
			marker.global_position.distance_squared_to(_tower.player.global_position) < 144.0)
