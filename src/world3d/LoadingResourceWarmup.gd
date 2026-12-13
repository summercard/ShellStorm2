extends RefCounted
## 将场景依赖里的 GPU 资源分批读取，避免一次 PackedScene 请求集中提交大量上传。
## 只处理资源缓存；节点装配与所有玩法状态仍由主线程/目标场景负责。
const SCAN_BUDGET_USEC := 2000
const IMAGE_WINDOW := 3
const MODEL_WINDOW := 2
const SCENE_WINDOW := 2


static func warm(path: String, tree: SceneTree, keep_alive: Array[Resource], report: Callable = Callable(), include_models := true) -> Error:
	var paths: Array[String] = [path]
	return await _warm_dependencies(paths, tree, keep_alive, report, include_models)


## 就绪资源只保留一份强引用，避免同场景被多个房间重复请求。
static func hold_cached(path: String, type_hint: String, keep_alive: Array[Resource]) -> Resource:
	var resource := ResourceLoader.get_cached_ref(path)
	if resource == null or (not type_hint.is_empty() and not resource.is_class(type_hint)):
		return null
	if not keep_alive.has(resource):
		keep_alive.append(resource)
	return resource


## 同一批独立的场景共享依赖扫描。必需与可选资源由调用方分开。
static func warm_scenes(paths: Array[String], tree: SceneTree, keep_alive: Array[Resource]) -> Error:
	var unique := {}
	var pending: Array[String] = []
	for path in paths:
		if unique.has(path):
			continue
		unique[path] = true
		if hold_cached(path, "PackedScene", keep_alive) == null:
			pending.append(path)
	if pending.is_empty():
		return OK
	var error := await _warm_dependencies(pending, tree, keep_alive, Callable(), true)
	if error != OK:
		return error
	return await _warm_batch(pending, SCENE_WINDOW, tree, keep_alive, Callable(), 0, pending.size(), "PackedScene")


static func _warm_dependencies(paths: Array[String], tree: SceneTree, keep_alive: Array[Resource],
		report: Callable, include_models: bool) -> Error:
	# 在入栈时标记，同一路径同时被多个父场景引用时也只排一次。
	var pending: Array[String] = []
	var seen := {}
	for path in paths:
		if not seen.has(path):
			seen[path] = true
			pending.append(path)
	var images: Array[String] = []
	var models: Array[String] = []
	var scan_started := Time.get_ticks_usec()
	while not pending.is_empty():
		var current: String = pending.pop_back()
		if not ResourceLoader.has_cached(current):
			var extension := current.get_extension().to_lower()
			if extension in ["png", "jpg", "jpeg", "webp", "svg", "res"]:
				images.append(current)
			elif include_models and extension in ["glb", "gltf"]:
				models.append(current)
			# 导入为独立位图的叶子节点无需再开文件遍历依赖。保留 res、模型和矢量资源的递归。
			if extension not in ["png", "jpg", "jpeg", "webp"]:
				for dependency: String in ResourceLoader.get_dependencies(current):
					# Godot 依赖描述可为 uid::type::fallback_path；最后一段是可加载路径。
					var delimiter := dependency.rfind("::")
					var child := dependency.substr(delimiter + 2) if delimiter >= 0 else dependency
					if not child.is_empty() and not seen.has(child):
						seen[child] = true
						pending.append(child)
		if Time.get_ticks_usec() - scan_started >= SCAN_BUDGET_USEC:
			await tree.process_frame
			scan_started = Time.get_ticks_usec()
	# 先完成纹理，再允许模型入队，避免模型依赖抢占未完成的纹理请求。
	var total := images.size() + models.size()
	if total == 0:
		return OK
	var error := await _warm_batch(images, IMAGE_WINDOW, tree, keep_alive, report, 0, total)
	if error != OK:
		return error
	return await _warm_batch(models, MODEL_WINDOW, tree, keep_alive, report, images.size(), total)


## 可选预读使用独立的请求生命周期，宿主换层时只需放弃其持有数组。
static func prefetch_scene(path: String, tree: SceneTree, keep_alive: Array[Resource]) -> void:
	if hold_cached(path, "PackedScene", keep_alive) != null:
		return
	if ResourceLoader.load_threaded_request(path, "PackedScene") != OK:
		return
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	if scene != null:
		keep_alive.append(scene)


static func _warm_batch(paths: Array[String], limit: int, tree: SceneTree,
		keep_alive: Array[Resource], report: Callable, offset: int, total: int, type_hint := "") -> Error:
	# Dummy 渲染后端不能并发创建材质 RID，按同一请求顺序逐件回收。
	if DisplayServer.get_name() == "headless":
		limit = 1
	var active: Array[String] = []
	var next := 0
	var finished := 0
	var error := OK
	while not active.is_empty() or (next < paths.size() and error == OK):
		var started := Time.get_ticks_usec()
		var previous := finished
		# 出错后停止提交，但已发起的请求仍要逐一收回；每帧限量接收。
		for i in range(active.size() - 1, -1, -1):
			var path := active[i]
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			active.remove_at(i)
			var resource := ResourceLoader.load_threaded_get(path)
			if status != ResourceLoader.THREAD_LOAD_LOADED or resource == null:
				error = ERR_CANT_OPEN
			else:
				keep_alive.append(resource)
				finished += 1
			if Time.get_ticks_usec() - started >= SCAN_BUDGET_USEC:
				break
		while error == OK and next < paths.size() and active.size() < limit:
			if Time.get_ticks_usec() - started >= SCAN_BUDGET_USEC:
				break
			var path := paths[next]
			next += 1
			var cached := ResourceLoader.get_cached_ref(path)
			if cached != null and (type_hint.is_empty() or cached.is_class(type_hint)):
				# 扫描与入队之间可能有其他加载任务完成，场景必须持有到实际使用。
				if not type_hint.is_empty() and not keep_alive.has(cached):
					keep_alive.append(cached)
				finished += 1
				continue
			error = ResourceLoader.load_threaded_request(path, type_hint)
			if error == OK:
				active.append(path)
		if finished != previous and error == OK and report.is_valid():
			report.call(float(offset + finished) / float(total))
		if not active.is_empty() or (next < paths.size() and error == OK):
			await tree.process_frame
	return error
