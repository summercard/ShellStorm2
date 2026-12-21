class_name RoomGraphRuntime
extends RefCounted
## 房间拓扑和流送决策的数据层。只保存可序列化数据，不引用场景节点。

var _records: Array[Dictionary] = []
var _neighbors: Dictionary = {}
var _edge_states: Dictionary = {}
var _stream_states: Dictionary = {}
## 仅作呈现流送的链接：让指定邻房保持壳体可见，不参与开放边/房间清场/存档。
var _visible_links: Dictionary = {}
## 关卡玩法登记为需要保留壳体的房间；仍不获得 ACTIVE 或开放边。
var _keepalive_rooms: Dictionary = {}


func configure(records: Array[Dictionary], neighbors: Dictionary, edge_states: Dictionary, stream_connections: Array[Dictionary] = [], visible_links: Array = [], keepalive_rooms: Array = []) -> void:
	_records.clear()
	var room_ids := {}
	for record in records:
		_records.append(record.duplicate(true))
		room_ids[str(record.get("id", ""))] = int(record.get("floor_index", 0))
	_neighbors = neighbors.duplicate(true)
	sync_edge_states(edge_states)
	# 已装配的外部几何可以声明实际通洞/交通门，只参与同一流送图。
	# 不回写调用方的玩法门、地图或存档；常规边仍拥有自己的状态。
	for connection in stream_connections:
		var a := str(connection.get("a", ""))
		var b := str(connection.get("b", ""))
		if a.is_empty() or b.is_empty() or a == b or not room_ids.has(a) or not room_ids.has(b):
			continue
		if room_ids[a] != room_ids[b]:
			continue
		var key := edge_key(a, b)
		if _edge_states.has(key):
			continue
		if not _neighbors.has(a):
			_neighbors[a] = []
		if not _neighbors.has(b):
			_neighbors[b] = []
		if b not in (_neighbors[a] as Array):
			(_neighbors[a] as Array).append(b)
		if a not in (_neighbors[b] as Array):
			(_neighbors[b] as Array).append(a)
		_edge_states[key] = bool(connection.get("open", false))
	_visible_links.clear()
	for value in visible_links:
		if value is Dictionary:
			var link := value as Dictionary
			var link_a := str(link.get("a", ""))
			var link_b := str(link.get("b", ""))
			if not link_a.is_empty() and not link_b.is_empty() and link_a != link_b:
				_visible_links[edge_key(link_a, link_b)] = {"a": link_a, "b": link_b}
	_keepalive_rooms.clear()
	for room_id in keepalive_rooms:
		_keepalive_rooms[str(room_id)] = true


func sync_edge_states(edge_states: Dictionary) -> void:
	_edge_states = edge_states.duplicate(true)


func set_edge_open(a: String, b: String, opened: bool) -> bool:
	var key := edge_key(a, b)
	if not _edge_states.has(key):
		return false
	_edge_states[key] = opened
	return true


func is_edge_open(a: String, b: String) -> bool:
	return bool(_edge_states.get(edge_key(a, b), false))


func get_neighbors(room_id: String) -> Array:
	return (_neighbors.get(room_id, []) as Array).duplicate()


func resolve_stream_state(
	room_id: String,
	current_room_id: String,
	data_only_state: int,
	shell_ready_state: int,
	active_state: int
) -> int:
	if room_id == current_room_id:
		return active_state
	if room_id in (_neighbors.get(current_room_id, []) as Array) and is_edge_open(current_room_id, room_id):
		return shell_ready_state
	var visible_link: Dictionary = _visible_links.get(edge_key(current_room_id, room_id), {})
	if not visible_link.is_empty() and room_id in [str(visible_link.get("a", "")), str(visible_link.get("b", ""))]:
		return shell_ready_state
	if _keepalive_rooms.has(room_id):
		return shell_ready_state
	return data_only_state


func commit_stream_state(room_id: String, next_state: int, data_only_state: int) -> Dictionary:
	var previous := int(_stream_states.get(room_id, data_only_state))
	_stream_states[room_id] = next_state
	return {
		"changed": previous != next_state,
		"previous": previous,
		"current": next_state,
		"hibernate": previous != data_only_state and next_state == data_only_state,
	}


func get_stream_states_snapshot() -> Dictionary:
	return _stream_states.duplicate(true)


func erase_stream_state(room_id: String) -> void:
	_stream_states.erase(room_id)


func get_topology_snapshot() -> Dictionary:
	return {
		"schema": "room_graph_runtime_v1",
		"records": _records.duplicate(true),
		"neighbors": _neighbors.duplicate(true),
		"edge_states": _edge_states.duplicate(true),
		"stream_states": _stream_states.duplicate(true),
	}


static func edge_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]
