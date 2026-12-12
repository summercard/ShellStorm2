extends RefCounted
## 每个世界持有一份。暂停保留剩余时间，永久卸载丢弃它。
## 令牌在整个世界内单调递增，同 ID 重建也不会接收旧回调。
var _serial := 0
var _active := {}
var _paused := {}


func pending_ids() -> Array:
	return _active.keys()


func token(room_id: String) -> int:
	return int(_active[room_id].token) if _active.has(room_id) else -1


func remaining(room_id: String, fallback: float, now_ms: int) -> float:
	if _active.has(room_id):
		return maxf(0.0, (int(_active[room_id].deadline) - now_ms) / 1000.0)
	return maxf(0.0, float(_paused.get(room_id, fallback)))


func begin(room_id: String, seconds: float, now_ms: int) -> int:
	if room_id.is_empty() or _active.has(room_id):
		return -1
	_serial += 1
	_paused.erase(room_id)
	_active[room_id] = {"token": _serial, "deadline": now_ms + int(maxf(0.0, seconds) * 1000.0)}
	return _serial


func pause(room_id: String, now_ms: int) -> void:
	if _active.has(room_id):
		restore(room_id, remaining(room_id, 0.0, now_ms))


func restore(room_id: String, seconds: float) -> void:
	_active.erase(room_id)
	_paused[room_id] = maxf(0.0, seconds)


func consume(room_id: String, expected: int) -> bool:
	if expected < 0 or expected != token(room_id):
		return false
	forget(room_id)
	return true


func forget(room_id: String) -> void:
	_active.erase(room_id)
	_paused.erase(room_id)
