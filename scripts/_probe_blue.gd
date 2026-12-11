extends SceneTree
## 在 room_08 场景里，从相机的多个屏幕点发射射线，打印命中的节点名与材质

const ROOM := "res://assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/f00_room_08_static_layout.tscn"

var _room: Node3D
var _cam: Camera3D
var _done := false


func _initialize() -> void:
	var packed: PackedScene = load(ROOM)
	_room = packed.instantiate() as Node3D
	root.add_child(_room)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.042, 0.055)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.36, 0.46)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	for spec in [[Vector3(1, 1.4, 1), 1.0], [Vector3(-1, 0.8, 0.6), 0.45], [Vector3(0.2, 0.5, -1), 0.35]]:
		var dl := DirectionalLight3D.new()
		dl.light_color = Color(1, 0.96, 0.9)
		dl.light_energy = spec[1]
		root.add_child(dl)
		var d: Vector3 = (spec[0] as Vector3).normalized()
		dl.global_position = -d * 40.0
		dl.look_at(Vector3.ZERO, Vector3.UP)

	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.fov = 58.0
	_cam.far = 400.0


func _process(_dt: float) -> void:
	if _done:
		return
	_done = true

	# 与截图脚本相同的取景
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for n in _all_meshes():
		var ab: AABB = n.mesh.get_aabb()
		for ix in [ab.position.x, ab.position.x + ab.size.x]:
			for iy in [ab.position.y, ab.position.y + ab.size.y]:
				for iz in [ab.position.z, ab.position.z + ab.size.z]:
					var w: Vector3 = n.global_transform * Vector3(ix, iy, iz)
					mn = mn.min(w)
					mx = mx.max(w)
	var ctr := (mn + mx) * 0.5
	var floor_y: float = mn.y
	var span: float = max(mx.x - mn.x, mx.z - mn.z)
	_cam.global_position = Vector3(ctr.x + span * 0.42, floor_y + span * 0.55, ctr.z + span * 0.42)
	_cam.look_at(Vector3(ctr.x, floor_y + 1.2, ctr.z), Vector3.UP)

	print("PROBE frame ", mn, " ", mx)

	# 射线打屏幕点
	var vp := root.get_viewport().get_visible_rect().size
	for p in [Vector2(0.78, 0.72), Vector2(0.76, 0.74), Vector2(0.80, 0.70), Vector2(0.74, 0.76)]:
		var sp := Vector2(vp.x * p.x, vp.y * p.y)
		var from := _cam.project_ray_origin(sp)
		var to := from + _cam.project_ray_normal(sp) * 400.0
		var q := PhysicsRayQueryParameters3D.create(from, to)
		var res := _room.get_world_3d().direct_space_state.intersect_ray(q)
		if res.is_empty():
			# 用 mesh 拾取代替（场景无碰撞体）
			for n in _all_meshes():
				var ab2: AABB = n.mesh.get_aabb()
				var local_from: Vector3 = n.global_transform.affine_inverse() * from
				var local_to: Vector3 = n.global_transform.affine_inverse() * to
				if ab2.intersects_segment(local_from, local_to):
					var mat: Material = n.get_active_material(0)
					print("PROBE hit node=", n.name, " parent=", n.get_parent().name,
						" mat=", (mat.resource_name if mat else "none"),
						" aabb=", n.global_transform * ab2)
					break
		else:
			print("PROBE ray hit ", res.get("collider"))

	return true


func _all_meshes() -> Array:
	var out: Array = []
	var stack: Array[Node] = [_room]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and n.mesh != null:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out
