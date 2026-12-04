extends SceneTree
## room_04 中央空洞改造验收：内墙实际高度 / 封盖高度 / 空洞是否还有可见高墙。
##
## 这不是"读 tscn 文本"的检查 —— 直接实例化房间场景，用 `VisualInstance3D.get_aabb()`
## 乘全局变换算**真实世界高度**。文本里写 y 缩放 0.252 不代表导入后的 GLB 就是这个高度，
## 而且墙组件是 Prefab 嵌套实例，中间任何一层改了原点契约都会让结论失效。
##
## 跑法：godot --headless --path "<项目根>" --script scripts/probe_room04_void.gd

const ROOM := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/f00_room_04_static_layout.tscn"

## 允许误差（米）。导入精度 + 组件自带 0.02 m 踢脚差异。
const TOL := 0.12
const WALL_TARGET_M := 3.0
const COVER_TARGET_M := 3.0

var failures: Array[String] = []


func _initialize() -> void:
	var packed := load(ROOM) as PackedScene
	if packed == null:
		printerr("FAIL  载入失败 %s" % ROOM)
		quit(1)
		return
	var room := packed.instantiate()
	root.add_child(room)
	await process_frame

	var inner: Array[String] = []
	var highest_inner := 0.0
	var lowest_inner := INF
	for node in _all(room):
		var name := String(node.name)
		if not name.begins_with("ROOM04_U_WALL_INNER_"):
			continue
		var top := _top_y(node)
		if top < 0.0:
			continue
		inner.append("%s top=%.2f m" % [name, top])
		highest_inner = maxf(highest_inner, top)
		lowest_inner = minf(lowest_inner, top)

	print("内墙 %d 面" % inner.size())
	for line in inner:
		print("  " + line)
	if inner.is_empty():
		_fail("找不到内墙")
	else:
		print("内墙顶面范围: %.2f ~ %.2f m（目标 %.1f m）" % [lowest_inner, highest_inner, WALL_TARGET_M])
		if absf(highest_inner - WALL_TARGET_M) > TOL:
			_fail("内墙最高 %.2f m，目标 %.1f m（差 %.2f）" % [
				highest_inner, WALL_TARGET_M, highest_inner - WALL_TARGET_M])

	# 封盖
	var cover := room.find_child("VoidCover3m", true, false)
	if cover == null:
		_fail("找不到 VoidCover3m")
	else:
		var cap := cover.get_node_or_null("Cap") as MeshInstance3D
		if cap == null:
			_fail("VoidCover3m 下缺 Cap 网格")
		else:
			var box := cap.global_transform * cap.get_aabb()
			print("封盖: 中心 y=%.2f 厚 %.2f m 覆盖 x[%.1f,%.1f] z[%.1f,%.1f]" % [
				box.get_center().y, box.size.y,
				box.position.x, box.end.x, box.position.z, box.end.z])
			if absf(box.get_center().y - COVER_TARGET_M) > TOL:
				_fail("封盖高度 %.2f m，目标 %.1f m" % [box.get_center().y, COVER_TARGET_M])
			# 空洞范围按 INNER 墙内沿算：x ∈ [-7.39, 22.5]，z ∈ [-5.11, 4.89]
			if box.position.x > -7.0 or box.end.x < 22.0:
				_fail("封盖未盖满空洞 x 向：实得 [%.2f, %.2f]" % [box.position.x, box.end.x])
			if box.position.z > -4.8 or box.end.z < 4.6:
				_fail("封盖未盖满空洞 z 向：实得 [%.2f, %.2f]" % [box.position.z, box.end.z])
			# 封盖必须是纯视觉：挡人会让 U 形走廊中央多出一道看不见的墙
			var body := cover as StaticBody3D
			if body != null and (body.collision_layer != 0 or body.collision_mask != 0):
				_fail("封盖带碰撞（layer=%d mask=%d），会变成隐形墙" % [
					body.collision_layer, body.collision_mask])

	# 外墙必须**没有被改动**：确认改造只落在内墙
	var outer_tops: Array[float] = []
	for node in _all(room):
		var name := String(node.name)
		if not (name.begins_with("ROOM04_U_WALL_NORTH_") or name.begins_with("ROOM04_U_WALL_SOUTH_")
				or name.begins_with("ROOM04_U_WALL_EAST_") or name.begins_with("ROOM04_U_WALL_WEST_")):
			continue
		var top := _top_y(node)
		if top > 0.0:
			outer_tops.append(top)
	if outer_tops.is_empty():
		_fail("找不到外墙")
	else:
		outer_tops.sort()
		print("外墙 %d 面，顶面 %.2f ~ %.2f m（应保持 11.9）" % [
			outer_tops.size(), outer_tops[0], outer_tops[-1]])
		if outer_tops[-1] < 11.5:
			_fail("外墙被误改矮：最高仅 %.2f m（原 11.9）" % outer_tops[-1])

	room.queue_free()
	print("")
	if failures.is_empty():
		print("ROOM04_VOID_PASS")
		quit(0)
	else:
		print("ROOM04_VOID_FAIL %d 项" % failures.size())
		quit(1)


func _top_y(node: Node) -> float:
	var acc := -1.0
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is VisualInstance3D and (cur as VisualInstance3D).visible:
			var vi := cur as VisualInstance3D
			var box := vi.global_transform * vi.get_aabb()
			acc = maxf(acc, box.end.y)
		for child in cur.get_children():
			stack.append(child)
	return acc


func _all(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		out.append(cur)
		for child in cur.get_children():
			stack.append(child)
	return out


func _fail(message: String) -> void:
	failures.append(message)
	printerr("FAIL  " + message)
