extends Node

const TOWER_GEOMETRY := preload("res://src/world3d/TowerGeometry3D.gd")
## 运行时近场空间注册表。只保存弱引用和稳定空间键，不拥有任何玩法节点。

signal node_registered(node: Node3D, kind: String)

const BUCKET_SIZE_M := 16.0
const KIND_ENEMY := "enemy"
const KIND_LOCAL_LIGHT := "local_light"
const KIND_SUN := "sun"
const KIND_CONNECTOR := "connector"
const EMPTY_BUCKET := {}

var _records: Dictionary = {}
var _buckets: Dictionary = {}
# 受光会对整批敌人逐个查灯。索引只含 ID，位置、有效性和遮挡仍逐次判定。
var _local_light_buckets: Dictionary = {}
# 同伴分离只解析怪物的弱引用。混合查询仍用完整桶以保留跨类型登记顺序。
var _enemy_buckets: Dictionary = {}
var _kind_ids: Dictionary = {}
var _query_count := 0
var _candidate_count := 0
var _stale_pruned := 0


func register_node(node: Node3D, kind: String, room_id := "", segment_id := "runtime") -> void:
	if node == null or not is_instance_valid(node) or kind.is_empty():
		return
	var instance_id := node.get_instance_id()
	var previous := _records.get(instance_id, EMPTY_BUCKET) as Dictionary
	if previous.is_empty() or previous["kind"] != kind:
		_kind_ids.erase(kind)
		if not previous.is_empty():
			_kind_ids.erase(previous["kind"])
	_remove_from_bucket(instance_id)
	var resolved_room := room_id if not room_id.is_empty() else _infer_room_id(node)
	var spatial_position := _spatial_position(node)
	var bucket_key := _bucket_key(spatial_position)
	_records[instance_id] = {
		"ref": weakref(node),
		"kind": kind,
		"room_id": resolved_room,
		"segment_id": segment_id,
		"floor_index": _floor_index(spatial_position),
		"bucket_key": bucket_key,
	}
	_add_to_bucket(bucket_key, instance_id)
	node_registered.emit(node, kind)


func update_node(node: Node3D, room_id := "") -> void:
	if node == null or not is_instance_valid(node):
		return
	var instance_id := node.get_instance_id()
	if not _records.has(instance_id):
		return
	var record := _records[instance_id] as Dictionary
	var spatial_position := _spatial_position(node)
	var next_bucket := _bucket_key(spatial_position)
	if int(record.get("bucket_key", BUCKET_KEY_NONE)) != next_bucket:
		_remove_from_bucket(instance_id)
		record["bucket_key"] = next_bucket
		_add_to_bucket(next_bucket, instance_id)
	record["floor_index"] = _floor_index(spatial_position)
	if not room_id.is_empty():
		record["room_id"] = room_id
	_records[instance_id] = record


func unregister_node(node: Node) -> void:
	if node != null:
		unregister_instance_id(node.get_instance_id())


func unregister_instance_id(instance_id: int) -> void:
	if not _records.has(instance_id):
		return
	_kind_ids.erase(_records[instance_id]["kind"])
	_remove_from_bucket(instance_id)
	_records.erase(instance_id)


func query_radius(
	world_position: Vector3,
	radius: float,
	kinds: Array[String] = [],
	room_ids: Array[String] = []
) -> Array[Node3D]:
	_query_count += 1
	var result: Array[Node3D] = []
	# 半径 3m ⇒ 1 个桶偏移 ⇒ 至多 3×3×3 个桶。
	var bucket_radius := maxi(1, ceili(maxf(0.0, radius) / BUCKET_SIZE_M))
	var center := _bucket_coords(world_position)
	var radius_squared := radius * radius
	var width := bucket_radius * 2 + 1
	var buckets := _buckets
	if kinds.size() == 1:
		if kinds[0] == KIND_LOCAL_LIGHT:
			buckets = _local_light_buckets
		elif kinds[0] == KIND_ENEMY:
			buckets = _enemy_buckets
	# 小于半个打包周期时，每个桶只有一个偏移；按原 floor/x/z 顺序处理稀疏桶。
	if bucket_radius < BUCKET_KEY_OFFSET and buckets.size() <= 3 * width * width:
		for ranked_key in _sparse_radius_bucket_keys(center, bucket_radius, buckets):
			var key := ranked_key & 0x3FFFFFFF
			_query_radius_bucket(buckets.get(key, EMPTY_BUCKET), world_position, radius_squared, kinds, room_ids, result)
		return result
	# 每个实例只有一个桶。大半径超过整个打包周期时只访问各桶的第一次出现，
	# 等价于逐实例去重，但常规小半径查询不必再分配和填充 seen 字典。
	var end_offset := -bucket_radius + mini(width, BUCKET_KEY_MASK + 1)
	for floor_offset in range(-1, 2):
		for x_offset in range(-bucket_radius, end_offset):
			for z_offset in range(-bucket_radius, end_offset):
				var key := _coords_key(center + Vector3i(x_offset, floor_offset, z_offset))
				var ids := buckets.get(key, EMPTY_BUCKET) as Dictionary
				if not ids.is_empty():
					_query_radius_bucket(ids, world_position, radius_squared, kinds, room_ids, result)
	return result


func _sparse_radius_bucket_keys(center: Vector3i, bucket_radius: int, buckets: Dictionary) -> Array[int]:
	var ranked_keys: Array[int] = []
	var width := bucket_radius * 2 + 1
	for key_value in buckets:
		var key := int(key_value)
		# 解码后取 wrapped signed offset，保留远坐标每 1024 桶的既有 alias。
		var floor_offset := ((((key >> 10) & BUCKET_KEY_MASK) - center.y) & BUCKET_KEY_MASK) - BUCKET_KEY_OFFSET
		if absi(floor_offset) > 1:
			continue
		var x_offset := (((key & BUCKET_KEY_MASK) - center.x) & BUCKET_KEY_MASK) - BUCKET_KEY_OFFSET
		if absi(x_offset) > bucket_radius:
			continue
		var z_offset := ((((key >> 20) & BUCKET_KEY_MASK) - center.z) & BUCKET_KEY_MASK) - BUCKET_KEY_OFFSET
		if absi(z_offset) > bucket_radius:
			continue
		var rank := ((floor_offset + 1) * width + x_offset + bucket_radius) * width + z_offset + bucket_radius
		ranked_keys.append((rank << 30) | key)
	ranked_keys.sort()
	return ranked_keys


func _query_radius_bucket(
	ids: Dictionary,
	world_position: Vector3,
	radius_squared: float,
	kinds: Array[String],
	room_ids: Array[String],
	result: Array[Node3D]
) -> void:
	# 清理失效记录时会改桶；按原登记顺序迭代键快照。
	var candidates := 0
	for instance_id_value in ids.keys():
		var instance_id := int(instance_id_value)
		var record := _records.get(instance_id, EMPTY_BUCKET) as Dictionary
		var node := _resolve_record(instance_id, record)
		if node == null:
			continue
		if not kinds.is_empty() and not kinds.has(record["kind"]):
			continue
		if not room_ids.is_empty() and not room_ids.has(record["room_id"]):
			continue
		candidates += 1
		if _spatial_position(node).distance_squared_to(world_position) <= radius_squared:
			result.append(node)
	_candidate_count += candidates


func query_kind(kind: String) -> Array[Node3D]:
	_query_count += 1
	var result: Array[Node3D] = []
	# 保留原记录顺序。重新登记同种对象不改变顺序，变更类别时才重建受影响的列表。
	var ids: Array[int] = []
	if _kind_ids.has(kind):
		ids = _kind_ids[kind]
	else:
		for id: int in _records:
			if _records[id]["kind"] == kind:
				ids.append(id)
		if not ids.is_empty() or kind == KIND_SUN:
			_kind_ids[kind] = ids
	# _resolve 清理已失效节点时会作废缓存，但不会改动本次遍历的列表。
	for instance_id in ids:
		var node := _resolve(instance_id)
		if node != null:
			_candidate_count += 1
			result.append(node)
	return result


## 同步灯光回调可能撤销登记。只读存在性，避免每次复制整份空间记录。
func has_registration(node: Node) -> bool:
	return _records.has(node.get_instance_id())


func get_record(node: Node) -> Dictionary:
	if node == null:
		return {}
	var record := _records.get(node.get_instance_id(), {}) as Dictionary
	var result := record.duplicate(true)
	result.erase("ref")
	return result


func prune_stale() -> int:
	var before := _stale_pruned
	for instance_id_value in _records.keys().duplicate():
		_resolve(int(instance_id_value))
	return _stale_pruned - before


func clear_runtime_records() -> void:
	_records.clear()
	_buckets.clear()
	_local_light_buckets.clear()
	_enemy_buckets.clear()
	_kind_ids.clear()


func get_snapshot() -> Dictionary:
	prune_stale()
	var by_kind: Dictionary = {}
	var by_room: Dictionary = {}
	for record_value in _records.values():
		var record := record_value as Dictionary
		var kind := str(record.get("kind", "unknown"))
		var room_id := str(record.get("room_id", ""))
		by_kind[kind] = int(by_kind.get(kind, 0)) + 1
		if not room_id.is_empty():
			by_room[room_id] = int(by_room.get(room_id, 0)) + 1
	return {
		"record_count": _records.size(),
		"bucket_count": _buckets.size(),
		"by_kind": by_kind,
		"by_room": by_room,
		"query_count": _query_count,
		"candidate_count": _candidate_count,
		"stale_pruned": _stale_pruned,
		"bucket_size_m": BUCKET_SIZE_M,
	}


func _resolve(instance_id: int) -> Node3D:
	return _resolve_record(instance_id, _records.get(instance_id, EMPTY_BUCKET))


func _resolve_record(instance_id: int, record: Dictionary) -> Node3D:
	if record.is_empty():
		return null
	var reference := record.get("ref") as WeakRef
	var node := reference.get_ref() as Node3D if reference != null else null
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		unregister_instance_id(instance_id)
		_stale_pruned += 1
		return null
	return node


func _spatial_position(node: Node3D) -> Vector3:
	if node != null and node.has_meta("spatial_registry_position"):
		return node.get_meta("spatial_registry_position") as Vector3
	return node.global_position if node != null else Vector3.ZERO


func _remove_from_bucket(instance_id: int) -> void:
	var record := _records.get(instance_id, {}) as Dictionary
	if record.is_empty():
		return
	var key := int(record.get("bucket_key", BUCKET_KEY_NONE))
	if key == BUCKET_KEY_NONE:
		return
	_erase_bucket_id(_buckets, key, instance_id)
	if record["kind"] == KIND_LOCAL_LIGHT:
		_erase_bucket_id(_local_light_buckets, key, instance_id)
	elif record["kind"] == KIND_ENEMY:
		_erase_bucket_id(_enemy_buckets, key, instance_id)


func _erase_bucket_id(buckets: Dictionary, key: int, instance_id: int) -> void:
	var ids := buckets.get(key, EMPTY_BUCKET) as Dictionary
	if not ids.is_empty():
		ids.erase(instance_id)
		if ids.is_empty():
			buckets.erase(key)


func _add_to_bucket(key: int, instance_id: int) -> void:
	if not _buckets.has(key):
		_buckets[key] = {}
	_buckets[key][instance_id] = true
	if _records[instance_id]["kind"] == KIND_LOCAL_LIGHT:
		if not _local_light_buckets.has(key):
			_local_light_buckets[key] = {}
		_local_light_buckets[key][instance_id] = true
	elif _records[instance_id]["kind"] == KIND_ENEMY:
		if not _enemy_buckets.has(key):
			_enemy_buckets[key] = {}
		_enemy_buckets[key][instance_id] = true


func _infer_room_id(node: Node) -> String:
	var cursor: Node = node
	while cursor != null:
		if cursor.has_method("spatial_room_id"):
			return cursor.call("spatial_room_id")
		cursor = cursor.get_parent()
	if node.has_method("spatial_enemy_room_id"):
		return node.call("spatial_enemy_room_id")
	return ""


func _floor_index(position: Vector3) -> int:
	return int(round(-position.y / TOWER_GEOMETRY.FLOOR_HEIGHT_M))


func _bucket_key(position: Vector3) -> int:
	return _coords_key(_bucket_coords(position))


func _bucket_coords(position: Vector3) -> Vector3i:
	return Vector3i(
		floori(position.x / BUCKET_SIZE_M),
		_floor_index(position),
		floori(position.z / BUCKET_SIZE_M)
	)


## 桶 key 用整数位打包，不用 `"%d:%d:%d"` 字符串。
## 一次半径查询要扫几十个桶，而字符串格式化每次约 1~4 微秒且每次新建一个 String；
## 对每帧每怪都要查询一次的调用方（怪物同类分离）来说，这一项就占掉查询成本的大半。
## 位运算版本没有分配、没有格式化，语义与原来的三元组字符串一一对应。
const BUCKET_KEY_OFFSET := 512
const BUCKET_KEY_MASK := 0x3FF
## 尚未写入任何桶时的哨兵 key。打包结果恒为非负，所以 -1 不会与真实 key 冲突。
const BUCKET_KEY_NONE := -1


func _coords_key(coords: Vector3i) -> int:
	return (
		((coords.x + BUCKET_KEY_OFFSET) & BUCKET_KEY_MASK)
		| (((coords.y + BUCKET_KEY_OFFSET) & BUCKET_KEY_MASK) << 10)
		| (((coords.z + BUCKET_KEY_OFFSET) & BUCKET_KEY_MASK) << 20)
	)
