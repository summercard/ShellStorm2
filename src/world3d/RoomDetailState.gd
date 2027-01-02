extends RefCounted
## 房间拥有的持久细节。只替换快照显式提供的分区，禁止把内部容器交给调用者。
var _sections := {}


func is_empty() -> bool:
	return _sections.is_empty()


func has_records(key: String) -> bool:
	var value: Variant = _sections.get(key)
	return value is Dictionary and not value.is_empty()


func merge(snapshot: Dictionary) -> void:
	_sections.merge(snapshot.duplicate(true), true)


func section(key: String) -> Dictionary:
	var value: Variant = _sections.get(key, {})
	return value.duplicate(true) if value is Dictionary else {}


func record(key: String, id: String) -> Dictionary:
	var entries: Dictionary = _sections.get(key, {})
	return (entries.get(id, {}) as Dictionary).duplicate(true)


func put(key: String, id: String, value: Dictionary) -> void:
	if not _sections.has(key):
		_sections[key] = {}
	_sections[key][id] = value.duplicate(true)


func patch(key: String, id: String, fields: Dictionary) -> void:
	var entry := record(key, id)
	entry.merge(fields, true)
	put(key, id, entry)


func remove(key: String, id: String) -> void:
	if _sections.has(key):
		_sections[key].erase(id)
		if _sections[key].is_empty():
			_sections.erase(key)


func has_light() -> bool:
	return _sections.has("room_light_on")


func light_on() -> bool:
	return bool(_sections.get("room_light_on", false))
