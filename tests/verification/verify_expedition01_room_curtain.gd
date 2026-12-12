extends Node

const EXPEDITION := preload("res://scenes/ExpeditionLevel01_3D.tscn")
const SIDES := ["north", "south", "west", "east"]
const ROOF_FOOTPRINTS := {
	"start": [Rect2(-7.5, -7.5, 15, 15)],
	"room_01": [Rect2(-20, -22.5, 40, 45)],
	"room_02": [Rect2(-20, -15, 40, 30)],
	"room_03": [Rect2(-15, -20, 30, 40)],
	"room_04": [Rect2(-22.5, -20, 45, 15), Rect2(-22.5, -5, 15, 10), Rect2(-22.5, 5, 45, 15)],
	"room_05": [Rect2(-15, -30, 30, 60)],
	"room_06": [Rect2(-15, -20, 30, 40)],
	"room_07": [Rect2(-12.5, -12.5, 25, 25)],
	"room_08": [Rect2(-20, -22.5, 40, 45)],
	"room_09": [Rect2(-15, -20, 30, 40)],
	"room_10": [Rect2(-15, -20, 30, 40)],
	"boss": [Rect2(-40, -70, 80, 120)],
	"extraction": [Rect2(-12.5, -12.5, 25, 25)],
}

var _checks := 0
var _failures: Array[String] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var doorway_only := "--doorway-camera-only" in args
	var scene := EXPEDITION
	var parity := "--room-view-parity" in args
	for level in ["00", "03", "99"]:
		if "--expedition-" + level in args:
			scene = load("res://scenes/ExpeditionLevel%s_3D.tscn" % level) as PackedScene
			break
	var world := scene.instantiate() as TowerDescent3D
	world.test_mode = true
	if doorway_only or parity:
		world.run_seed_override = 2889696114
	add_child(world)
	await get_tree().process_frame
	world.set_physics_process(false)
	world.set_process(false)
	world.player.set_physics_process(false)
	if parity:
		world.player.camera_feedback.set_physics_process(false)
		await _check_room_view_parity(world)
		_finish()
		return
	if doorway_only:
		world.player.camera_feedback.set_physics_process(false)
		await _check_south_doorway_cameras(world)
		_finish()
		return

	var entry := world._room_by_id.get("start") as DungeonRoom3D
	var corridor := world._room_by_id.get("room_01") as DungeonRoom3D
	var boss := world._room_by_id.get("boss") as DungeonRoom3D
	_expect(world._rooms.size() == 13 and entry != null and corridor != null and boss != null, "formal layout: 13 rooms")
	if entry == null or corridor == null or boss == null:
		_finish()
		return
	for room: DungeonRoom3D in world._rooms:
		room.ensure_shell_built()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_closed_roofs(world, boss)
	var original := _check_room(world, entry)
	var entry_door := corridor.get_door_node_towards(entry.room_id)
	if entry_door == null:
		entry_door = entry.get_door_node_towards(corridor.room_id)
	_expect(entry_door != null, "corridor entrance door exists")
	if entry_door == null:
		_finish()
		return
	world.player.global_position = entry_door.global_position.move_toward(corridor.global_position, 1.0)
	world._on_room_entered(corridor)
	var next := _check_room(world, corridor)
	_expect(world._current_room_id == corridor.room_id and next != original, "room entry replaces the curtain immediately")
	_expect(original == null or not original.is_inside_tree(), "previous curtain removed before building the next")
	for room: DungeonRoom3D in world._rooms:
		world._current_room_id = room.room_id
		world._refresh_flow_view_mask()
		_check_room(world, room)

	world._current_room_id = boss.room_id
	world._refresh_flow_view_mask()
	var boss_walls := world.get_node_or_null("FlowViewWalls") as Node3D
	if boss_walls != null:
		var art_back := boss.get_authored_layout_world_transform() * Vector3(0.0, 0.0, -70.0)
		var bounds := boss_walls.get_meta("view_wall_rect") as Rect2
		_expect(bounds.has_point(Vector2(art_back.x, art_back.z)), "boss curtain encompasses rotated back shell")
		_expect(float(boss_walls.get_meta("view_wall_bottom")) < boss.global_position.y - 36.4, "boss curtain covers shaft depth")
	if DisplayServer.get_name() != "headless":
		world.player.global_position = entry.global_position + Vector3.UP * 0.05
		await get_tree().physics_frame
		await get_tree().process_frame
	world._current_room_id = entry.room_id
	world._refresh_flow_view_mask()
	if DisplayServer.get_name() != "headless":
		await _check_rendered_curtain(world, entry)
		await _capture_roof_views(world, entry)
	_finish()


func _check_room_view_parity(world: TowerDescent3D) -> void:
	var level := world.get_expedition_level_id()
	_expect(world._rooms.size() > 0 and world.room_view_curtain_enabled, level + ": has authored curtain opt-in")
	_expect(is_equal_approx(world._camera_default_distance_offset_m(), 2.6), level + ": reference camera pullback")
	_expect(not world.is_south_wall_camera_enabled(), level + ": automatic south wall lift off by default")
	for room: DungeonRoom3D in world._rooms:
		room.ensure_shell_built()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var output := OS.get_environment("SHELLSTORM_CURTAIN_QA_DIR")
	var photographed := false
	var tested_doors := 0
	for room: DungeonRoom3D in world._rooms:
		var id := room.room_id
		world._current_room_id = id
		world._refresh_flow_view_mask()
		var curtain := world._flow_view_wall_root
		_expect(is_instance_valid(curtain) and curtain.get_meta("view_wall_room_id", "") == id, id + ": curtain switches with room")
		if not is_instance_valid(curtain):
			continue
		_expect(curtain.get_child_count() == 4 and curtain.find_children("*", "CollisionObject3D", true, false).is_empty(), id + ": four non-physical curtain faces")
		for panel: MeshInstance3D in curtain.get_children():
			var side := str(panel.get_meta("view_wall_side"))
			var material := panel.mesh.surface_get_material(0) as StandardMaterial3D
			_expect(material != null and material.albedo_color == Color.BLACK and material.disable_fog and panel.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, id + ": pure black curtain")
			for hole: Rect2 in panel.get_meta("view_wall_openings"):
				_expect(not _panel_covers(panel, side, hole.get_center()), id + ": real opening stays visible")
				_expect(_panel_covers(panel, side, Vector2(hole.get_center().x, hole.end.y + 0.05)), id + ": closed above lintel")
		if level == "expedition_03":
			_check_manor_upper_perimeter(room)
		var footprint := world._room_view_curtain_footprint(room, room.get_dimensions())
		if id != "boss":
			var marker := Vector3(footprint.get_center().x, room.global_position.y + 0.05, footprint.end.y - 0.8)
			_check_south_camera_sample(world, room, marker)
		if not photographed and id == "room_01" and DisplayServer.get_name() != "headless" and not output.is_empty():
			await RenderingServer.frame_post_draw
			_expect(get_viewport().get_texture().get_image().save_png(output.path_join("south_wall_" + level + ".png")) == OK, id + ": saves Forward+ frame")
			photographed = true
		for port: Dictionary in room.connection_ports:
			var side := str(port.get("side", ""))
			var target := str(port.get("target_room_id", ""))
			if target.is_empty() or not world._room_by_id.has(target):
				continue
			var raw := port.get("position_m", []) as Array
			if raw.size() < 2:
				continue
			var door := room.get_door_node_by_port(str(port.get("port_id", "")))
			if door == null:
				door = room.get_door_node_towards(target)
			if door == null:
				var peer := world._room_by_id[target] as DungeonRoom3D
				door = peer.get_door_node_towards(id)
			var position := room.to_global(Vector3(float(raw[0]), float(port.get("height_m", 0.0)), float(raw[1])))
			if is_instance_valid(door):
				position = door.global_position
			var panel := curtain.get_node_or_null("FlowViewWalls" + side.capitalize()) as MeshInstance3D
			var axis := position.x if side in ["north", "south"] else position.z
			_expect(panel != null and not _panel_covers(panel, side, Vector2(axis, position.y + 1.25)), id + " → " + target + ": connected passage is within the curtain opening")
			if side != "south" or not is_instance_valid(door):
				continue
			var original := door.is_open
			for opened in [false, true]:
				door.set_open(opened, true)
				_check_south_camera_sample(world, room, position + Vector3(0.0, 0.05, -0.5))
				tested_doors += 1
			door.set_open(original, true)
	_expect(tested_doors > 0, level + ": tested south-facing doors open and closed")
	print("ROOM_VIEW_PARITY level=%s rooms=%d south_door_samples=%d" % [level, world._rooms.size(), tested_doors])


func _check_south_camera_sample(world: TowerDescent3D, room: DungeonRoom3D, position: Vector3) -> void:
	var camera := world.player.camera
	world.player.global_position = position
	world._current_room_id = ""
	world._apply_indoor_camera_pose()
	var before := camera.global_transform
	world._current_room_id = room.room_id
	world._apply_indoor_camera_pose()
	var after := camera.global_transform
	var footprint := world._room_view_curtain_footprint(room, room.get_dimensions()).grow(-0.55)
	_expect(footprint.grow(0.001).has_point(Vector2(after.origin.x, after.origin.z)), room.room_id + ": camera inside inset footprint")
	_expect(before.basis.is_equal_approx(after.basis), room.room_id + ": keeps camera angle")
	var expected_y := before.origin.y
	if room.has_meta("room_ceiling_bottom_m"):
		var bottom := float(room.get_meta("room_ceiling_bottom_m"))
		expected_y = minf(expected_y, (room.get_authored_layout_world_transform() * (Vector3.UP * bottom)).y - 0.28)
	_expect(is_equal_approx(after.origin.y, expected_y), room.room_id + ": no height jump except existing ceiling clearance")
	var projected := camera.unproject_position(position + Vector3.UP * 0.6)
	_expect(get_viewport().get_visible_rect().has_point(projected), room.room_id + ": player stays in frame")


func _check_manor_upper_perimeter(room: DungeonRoom3D) -> void:
	var root := room.get_node_or_null("UpperRoomPerimeter") as Node3D
	_expect(root != null and root.get_child_count() == 4, room.room_id + ": four perimeter-only upper sections")
	if root == null:
		return
	for wall: StaticBody3D in root.get_children():
		var shape := wall.get_child(0) as CollisionShape3D
		var box := shape.shape as BoxShape3D
		var visual := wall.get_node("UpperWallVisual") as MeshInstance3D
		var bounds := visual.get_aabb()
		_expect(wall.collision_layer == 1 and box.size.is_equal_approx(bounds.size) and is_equal_approx(wall.position.y - box.size.y * 0.5, 2.8) and is_equal_approx(wall.position.y + box.size.y * 0.5, 11.9), room.room_id + ": matched visual/collision from 2.8 to 11.9")
		var dim := room.get_dimensions()
		var along_x := wall.name in [&"North", &"South"]
		var edge := absf(wall.position.z) + box.size.z * 0.5 if along_x else absf(wall.position.x) + box.size.x * 0.5
		_expect(is_equal_approx(edge, (dim.y if along_x else dim.x) * 0.5) and is_equal_approx(box.size.z if along_x else box.size.x, 0.15), room.room_id + ": upper wall hugs the perimeter without intruding")


func _check_closed_roofs(world: TowerDescent3D, boss: DungeonRoom3D) -> void:
	var space := world.get_world_3d().direct_space_state
	for room: DungeonRoom3D in world._rooms:
		var id := room.room_id
		var frame := room.get_authored_layout_world_transform()
		var y := float(room.get_meta("room_ceiling_bottom_m", -1.0))
		_expect(y >= 11.9, id + ": authored ceiling height")
		if y < 11.9 or not ROOF_FOOTPRINTS.has(id):
			continue
		var checked := 0
		var missed := 0
		for rect: Rect2 in ROOF_FOOTPRINTS[id]:
			# Check corners and a five-metre lattice of interior points against real world-layer collision.
			var xs := [rect.position.x + 0.05, rect.end.x - 0.05]
			var zs := [rect.position.y + 0.05, rect.end.y - 0.05]
			for x in range(int(rect.size.x / 5.0)):
				xs.append(rect.position.x + 2.5 + 5.0 * x)
			for z in range(int(rect.size.y / 5.0)):
				zs.append(rect.position.y + 2.5 + 5.0 * z)
			for x: float in xs:
				for z: float in zs:
					var point := frame * Vector3(x, y, z)
					checked += 1
					if not _hits_room_roof(space, room, point):
						missed += 1
						if missed <= 4:
							print("EXP01_ROOF_MISS ", id, " local=", Vector3(x, y, z))
		_expect(checked > 0 and missed == 0, "%s: solid roof coverage (%d/%d blocked)" % [id, checked - missed, checked])
		print("EXP01_ROOF_COVERAGE %s %d/%d" % [id, checked - missed, checked])
		world._current_room_id = id
		var camera := world.player.camera
		var basis := camera.global_basis
		camera.global_position = frame * Vector3(0.0, y + 2.0, 0.0)
		world._clamp_camera_below_room_ceiling()
		_expect(is_equal_approx(camera.global_position.y, (frame * (Vector3.UP * y)).y - 0.28), id + ": gameplay camera stays below the roof")
		_expect(basis.is_equal_approx(camera.global_basis), id + ": ceiling clearance preserves camera orientation")
	var shared := (load(boss.static_layout_scene_path) as PackedScene).instantiate() as Node3D
	var unattached := DungeonRoom3D.new()
	unattached._filter_optional_room_roof(shared)
	_expect(shared.get_node_or_null("RoomRoof") == null, "shared Boss roof extension requires the expedition host opt-in")
	shared.free()
	unattached.free()
	world._current_room_id = "start"
	world._refresh_flow_view_mask(true)


func _hits_room_roof(space: PhysicsDirectSpaceState3D, room: DungeonRoom3D, point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(point - Vector3.UP * 0.08, point + Vector3.UP * 0.08, 1)
	var excluded: Array[RID] = []
	# An oversized neighboring deck may be encountered first. Still require this room's own slab.
	for i in range(8):
		ray.exclude = excluded
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return false
		var body := hit.get("collider") as StaticBody3D
		if body != null and room.is_ancestor_of(body):
			var parent := body.get_parent() as Node3D
			if bool(body.get_meta("top_cover_occluder", false)) or str(parent.name).to_lower().contains("ceiling_deck") or str(parent.get_meta("component_slug", "")) == "shell_horizontal_80x100m":
				return true
		excluded.append(hit["rid"])
	return false


func _capture_roof_views(world: TowerDescent3D, entry: DungeonRoom3D) -> void:
	var output := OS.get_environment("SHELLSTORM_CURTAIN_QA_DIR")
	if output.is_empty():
		return
	var camera := world.player.camera
	var roof_y := entry.global_position.y + float(entry.get_meta("room_ceiling_bottom_m"))
	camera.global_position = Vector3(entry.global_position.x + 4.0, roof_y + 6.0, entry.global_position.z + 5.0)
	camera.look_at(Vector3(entry.global_position.x, roof_y, entry.global_position.z), Vector3.UP)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_expect(get_viewport().get_texture().get_image().save_png(output.path_join("entry_roof_exterior.png")) == OK, "saves the exterior roof frame")
	world.player.global_position = entry.global_position + Vector3.UP * 0.05
	world._apply_indoor_camera_pose()
	_expect(camera.global_position.y <= roof_y - 0.27, "rendered gameplay camera sits under entry roof")
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_expect(get_viewport().get_texture().get_image().save_png(output.path_join("entry_gameplay_below_roof.png")) == OK, "saves gameplay under the roof")


func _check_room(world: TowerDescent3D, room: DungeonRoom3D) -> Node3D:
	var root := world.get_node_or_null("FlowViewWalls") as Node3D
	var label := room.room_id
	_expect(root != null, label + ": missing curtain")
	if root == null:
		return null
	_expect(root.get_meta("view_wall_room_id", "") == label, label + ": follows active room")
	_expect(root.top_level and root.is_visible_in_tree() and root.get_child_count() == 4, label + ": four visible world-space panels")
	_expect(root.find_children("*", "CollisionObject3D", true, false).is_empty(), label + ": no collision")
	var rect := root.get_meta("view_wall_rect") as Rect2
	_expect(rect.has_point(Vector2(room.global_position.x, room.global_position.z)), label + ": room center inside")
	var top := float(root.get_meta("view_wall_top"))
	_expect(top > room.global_position.y + 20.0, label + ": extends above high camera")
	var ordinary_room := label != "boss"
	if ordinary_room:
		_expect(is_equal_approx(float(room.get_meta("room_wall_height_m", 0.0)), 12.0), label + ": restores the logical high-wall height")
	for side: String in SIDES:
		var panel := root.get_node_or_null("FlowViewWalls" + side.capitalize()) as MeshInstance3D
		if panel == null:
			_expect(false, label + ": " + side + " missing")
			continue
		var material := panel.mesh.surface_get_material(0) as StandardMaterial3D
		_expect(
			panel.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and material != null
			and material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			and material.disable_fog and material.albedo_color == Color.BLACK,
			label + ": " + side + " opaque black with no shadow"
		)
		for opening: Rect2 in panel.get_meta("view_wall_openings"):
			var point := opening.get_center()
			_expect(not _panel_covers(panel, side, point), label + ": " + side + " aperture clear")
			_expect(_panel_covers(panel, side, Vector2(point.x, top - 0.25)), label + ": " + side + " stays black above opening")
			if ordinary_room:
				_expect(_panel_covers(panel, side, Vector2(point.x, opening.position.y + 5.0)), label + ": " + side + " does not expose neighbors above the door")
			if opening.position.y > float(root.get_meta("view_wall_bottom")) + 1.0:
				_expect(_panel_covers(panel, side, Vector2(point.x, opening.position.y - 0.5)), label + ": " + side + " stays black below door sill")
	for port: Dictionary in room.connection_ports:
		if not world._room_by_id.has(str(port.get("target_room_id", ""))):
			continue
		var side := str(port.get("side"))
		var door := room.get_door_node_by_port(str(port.get("port_id", "")))
		var raw := port.get("position_m", []) as Array
		var position := room.to_global(Vector3(float(raw[0]), float(port.get("height_m", 0.0)), float(raw[1])))
		if is_instance_valid(door):
			position = door.global_position
		var axis := position.x if side in ["north", "south"] else position.z
		var panel := root.get_node_or_null("FlowViewWalls" + side.capitalize()) as MeshInstance3D
		if panel != null:
			_expect(not _panel_covers(panel, side, Vector2(axis, position.y + 1.25)), label + ": " + side + " actual connected door stays clear")
			if ordinary_room:
				_expect(not _panel_covers(panel, side, Vector2(axis, position.y + 2.75)), label + ": " + side + " curtain clears the lintel")
				_expect(_panel_covers(panel, side, Vector2(axis, position.y + 2.85)), label + ": " + side + " curtain closes directly above the lintel")

	var camera := world.player.camera
	camera.global_position = Vector3(rect.end.x + 3.0, room.global_position.y + 12.5, rect.end.y + 3.0)
	world._clamp_flow_camera_into_room()
	var local := camera.global_position
	_expect(rect.has_point(Vector2(local.x, local.z)), label + ": camera stays inside curtain")
	_expect(is_equal_approx(local.y, room.global_position.y + 12.5), label + ": clamp preserves camera height")
	return root


func _panel_covers(panel: MeshInstance3D, side: String, sample: Vector2) -> bool:
	var vertices := panel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var along_x := side in ["north", "south"]
	var fixed := vertices[0].z if along_x else vertices[0].x
	var origin := Vector3(sample.x, sample.y, fixed - 1.0) if along_x else Vector3(fixed - 1.0, sample.y, sample.x)
	var direction := Vector3.BACK if along_x else Vector3.RIGHT
	for i in range(0, vertices.size(), 3):
		if Geometry3D.ray_intersects_triangle(origin, direction, vertices[i], vertices[i + 1], vertices[i + 2]) != null:
			return true
	return false


func _check_south_doorway_cameras(world: TowerDescent3D) -> void:
	_expect(world._uses_room_view_curtain() and not world.is_south_wall_camera_enabled(), "door test uses the expedition defaults")
	var player := world.player
	var camera := player.camera
	var capture_dir := OS.get_environment("SHELLSTORM_CURTAIN_QA_DIR")
	var cases := 0
	var max_rotation := 0.0
	for room: DungeonRoom3D in world._rooms:
		for port: Dictionary in room.connection_ports:
			if str(port.get("side", "")) != "south":
				continue
			var neighbor := world._room_by_id.get(str(port.get("target_room_id", ""))) as DungeonRoom3D
			if neighbor == null:
				continue
			var door := room.get_door_node_towards(neighbor.room_id)
			if door == null:
				door = neighbor.get_door_node_towards(room.room_id)
			if door == null:
				continue
			var footprint := world._room_view_curtain_footprint(room, room.get_dimensions())
			player.global_position = door.global_position + Vector3(0.0, 0.05, -0.50)
			player.camera_feedback.look_offset = Vector3(1.2, 0.0, 1.0)
			var was_open := door.is_open
			for opened: bool in [false, true]:
				door.set_open(opened, true)
				await get_tree().physics_frame
				world._current_room_id = ""
				world._apply_indoor_camera_pose()
				var reference := camera.global_transform
				world._current_room_id = room.room_id
				world._refresh_flow_view_mask()
				world._apply_indoor_camera_pose()
				var clamped := camera.global_transform
				var delta_rotation := (reference.basis.inverse() * clamped.basis).get_rotation_quaternion()
				var rotation := rad_to_deg(2.0 * atan2(
					Vector3(delta_rotation.x, delta_rotation.y, delta_rotation.z).length(),
					absf(delta_rotation.w)
				))
				max_rotation = maxf(max_rotation, rotation)
				var label := "%s door to %s open=%s" % [room.room_id, neighbor.room_id, opened]
				_expect(reference.origin.z > footprint.end.y and footprint.has_point(Vector2(clamped.origin.x, clamped.origin.z)), label + " keeps camera inside the curtain")
				var expected_y := reference.origin.y
				if room.has_meta("room_ceiling_bottom_m"):
					var ceiling := float(room.get_meta("room_ceiling_bottom_m"))
					expected_y = minf(expected_y, (room.get_authored_layout_world_transform() * (Vector3.UP * ceiling)).y - 0.28)
				_expect(is_equal_approx(expected_y, clamped.origin.y), label + " preserves height except for ceiling clearance")
				_expect(reference.basis.is_equal_approx(clamped.basis), label + " preserves camera heading and pitch")
				_expect(get_viewport().get_visible_rect().has_point(camera.unproject_position(player.global_position + Vector3.UP * 0.6)), label + " keeps player in frame")
				cases += 1
				if room.room_id == "room_01" and not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
					await RenderingServer.frame_post_draw
					var image := get_viewport().get_texture().get_image()
					var filename := "south_door_open.png" if opened else "south_door_closed.png"
					_expect(image.save_png(capture_dir.path_join(filename)) == OK, label + " saves a rendered frame")
			door.set_open(was_open, true)
	_expect(cases > 0, "scene includes paired south-facing doorways")
	print("EXPEDITION_DOORWAY_CAMERA level=%s cases=%d orientation_drift_deg=%.3f" % [
		world.get_expedition_level_id(), cases, max_rotation
	])


func _check_rendered_curtain(world: TowerDescent3D, room: DungeonRoom3D) -> void:
	var root := world.get_node_or_null("FlowViewWalls") as Node3D
	if root == null:
		return
	var rect := root.get_meta("view_wall_rect") as Rect2
	# 用实际场景渲染。探针块在墙的另一侧，射线跨过实际墙顶且避开门洞。
	var target := Vector3(room.global_position.x - 3.0, room.global_position.y + 16.0, rect.position.y - 6.0)
	var camera := world.player.camera
	camera.make_current()
	camera.global_position = Vector3(target.x, room.global_position.y + 22.0, rect.position.y + 5.0)
	camera.look_at(target, Vector3.UP)
	var marker := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2.0
	marker.mesh = box
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.disable_fog = true
	material.albedo_color = Color(1.0, 0.0, 1.0)
	marker.material_override = material
	world.add_child(marker)
	marker.global_position = target
	var uv := camera.unproject_position(target) / get_viewport().get_visible_rect().size
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var covered := get_viewport().get_texture().get_image()
	var pixel := Vector2i(uv * Vector2(covered.get_size()))
	root.hide()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var uncovered := get_viewport().get_texture().get_image()
	root.show()
	marker.queue_free()
	_expect(Rect2i(Vector2i.ZERO, covered.get_size()).has_point(pixel), "probe sample in viewport")
	if Rect2i(Vector2i.ZERO, covered.get_size()).has_point(pixel):
		var black := covered.get_pixelv(pixel)
		var magenta := uncovered.get_pixelv(pixel)
		print("ROOM_CURTAIN_RENDER covered=", black, " uncovered=", magenta)
		_expect(maxf(maxf(black.r, black.g), black.b) < 0.08, "curtain makes the adjacent sample black")
		_expect(magenta.r > 0.45 and magenta.b > 0.45 and magenta.g < 0.20, "outside marker is visible when the curtain is removed")
	var output := OS.get_environment("SHELLSTORM_CURTAIN_QA_DIR")
	if not output.is_empty():
		covered.save_png(output.path_join("curtain_enabled.png"))
		uncovered.save_png(output.path_join("curtain_disabled_control.png"))


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("EXPEDITION01_ROOM_CURTAIN_OK checks=%d renderer=%s" % [_checks, DisplayServer.get_name()])
	else:
		for failure in _failures:
			push_error("EXPEDITION01_ROOM_CURTAIN_FAIL: " + failure)
	get_tree().quit(0 if _failures.is_empty() else 1)
