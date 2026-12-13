extends Node
## 主塔与远征等目标场景冷读。Godot 4.7.2 在线程池中解析嵌套 preload 会遗留 LoadToken（godotengine/godot#120661）。
## 单独线程只读取资源。进度、实例化与交接均由主线程处理，禁止并发拆分楼层依赖。
var _worker := Thread.new()
var _dependencies := PackedStringArray()
var _completed := 0


func start(path: String) -> Error:
	# 挂在常驻节点下，读取页提前退出时可以继续回收，不持有读取页。
	process_mode = Node.PROCESS_MODE_ALWAYS
	RuntimePerformanceManager.add_child(self)
	set_process(false)
	for entry in ResourceLoader.get_dependencies(path):
		var dependency := entry.get_slice("::", entry.get_slice_count("::") - 1)
		if not dependency.is_empty() and not _dependencies.has(dependency):
			_dependencies.append(dependency)
	var error := _worker.start(ResourceLoader.load.bind(path, "PackedScene"))
	if error != OK:
		queue_free()
	return error


## 只有最终结果的调用由常驻读取节点自己等到回收，发起预热的房间可先退出。
func read_scene(path: String) -> PackedScene:
	if start(path) != OK:
		return null
	while is_pending():
		await get_tree().process_frame
	return collect()


func is_pending() -> bool:
	return _worker.is_alive()


## 依据已缓存的直接依赖计数，最后一份留给主场景自身，避免提前报完成。
func progress() -> float:
	var count := 0
	for path in _dependencies:
		if ResourceLoader.has_cached(path):
			count += 1
	_completed = maxi(_completed, count)
	return float(_completed) / float(_dependencies.size() + 1)


func collect() -> PackedScene:
	if _worker.is_alive() or not _worker.is_started():
		return null
	var result := _worker.wait_to_finish() as PackedScene
	queue_free()
	return result


func abandon() -> void:
	set_process(true)


func _process(_delta: float) -> void:
	if not is_pending():
		collect()


func _exit_tree() -> void:
	# 只有整棵树先于读取结束退出时才需要等待。
	if _worker.is_started():
		_worker.wait_to_finish()
