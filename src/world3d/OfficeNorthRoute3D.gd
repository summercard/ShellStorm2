class_name OfficeNorthRoute3D
extends Node3D
## Authored 98–97F annex. Geometry and sockets belong to the PackedScene;
## this adapter binds traffic doors and proximity-scoped dressing.

const DOOR_LEAF := preload("res://assets/art/props/dungeon_3d/prp_tower_door_leaf_5m.tscn")
const ANNEX_VISUALS := preload("res://src/world3d/F97CableAnnexVisuals3D.gd")
const FLOOR_INDEX := 3
const LANDING_DOOR := &"landing"
const TERMINUS_DOOR := &"terminus"

var _doors: Dictionary = {}
var _ambient_lights: Array[OmniLight3D] = []
var _red_light: OmniLight3D
var _arc_group: Node3D
var _arc_group_authored_visible := false
var _active := false


func set_route_active(value: bool) -> void:
	_active = value
	visible = value
	process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED
	for key in _doors:
		var door := _doors[key] as RoomDoor3D
		if is_instance_valid(door):
			if not value:
				door.set_open(false, true)
			door.process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED
			var transit := door.get_node_or_null("SimpleTransitDoor3D")
			if transit != null:
				transit.process_mode = door.process_mode


func bind_traffic_doors(actor: Node3D) -> void:
	if not _doors.is_empty():
		return
	var annex := $Floor97 as ANNEX_VISUALS
	for socket in $Floor97/DoorSockets.get_children():
		if not socket is Marker3D:
			continue
		var key := StringName(socket.get_meta("route_door_id", &""))
		if key.is_empty():
			continue
		var door := RoomDoor3D.new()
		var side := str(socket.get_meta("route_door_side", "north"))
		door.configure(side, "", Color(0.52, 0.84, 0.92), DOOR_LEAF)
		door.set_access_policy({"requires_clear": false, "requires_key": false, "triggers_fate": false})
		door.set_openable(key != TERMINUS_DOOR, true)
		if key == TERMINUS_DOOR:
			door.set_prompt_override("[E] 端门封闭")
		else:
			var transit := SimpleTransitDoor3D.new()
			transit.name = "SimpleTransitDoor3D"
			door.add_child(transit)
			transit.configure(door, actor)
		socket.add_child(door)
		if annex != null:
			annex.apply_status_lens(door)
		# The same node replaces the editor-only leaf in game. One door/collider per socket.
		var preview := socket.get_node_or_null("PreviewLeaf") as Node3D
		if preview != null:
			preview.hide()
		_doors[key] = door
	for value in $Floor97/Lighting.get_children():
		if value is OmniLight3D and value.visible:
			_ambient_lights.append(value)
	_red_light = get_node_or_null("Floor97/DoorSockets/Terminus/TerminusRed") as OmniLight3D
	if _red_light != null and not _red_light.visible:
		_red_light = null
	_arc_group = get_node_or_null("Floor97/Dressing/Sparks") as Node3D
	_arc_group_authored_visible = _arc_group != null and _arc_group.visible
	refresh_local_dressing(actor.global_position)


func get_door(key: StringName) -> RoomDoor3D:
	return _doors.get(key) as RoomDoor3D


func get_route_doors() -> Array[RoomDoor3D]:
	var result: Array[RoomDoor3D] = []
	if _active:
		for door: RoomDoor3D in _doors.values():
			if is_instance_valid(door):
				result.append(door)
	return result


func cloud_keepouts() -> Array[AABB]:
	var result: Array[AABB] = []
	if not _active:
		return result
	for marker in $CloudKeepouts.get_children():
		var box: Variant = marker.get_meta("local_bounds", AABB())
		if box is AABB and (box as AABB).has_volume():
			result.append((marker as Node3D).global_transform * (box as AABB))
	return result


func owns_lower_position(world_position: Vector3) -> bool:
	if not _active:
		return false
	var floor_root := $Floor97 as Node3D
	var point := floor_root.to_local(world_position)
	if point.y < -0.45 or point.y > 2.5:
		return false
	for marker: Node3D in $Floor97/Footprints.get_children():
		var center := floor_root.to_local(marker.global_position)
		var size := marker.get_meta("size_xz_m", Vector2.ZERO) as Vector2
		if absf(point.x - center.x) <= size.x * 0.5 and absf(point.z - center.z) <= size.y * 0.5:
			return true
	return false


func refresh_local_dressing(world_position: Vector3) -> void:
	var inside := owns_lower_position(world_position)
	if _arc_group != null:
		var emit_locally := inside and _arc_group_authored_visible
		_arc_group.visible = emit_locally
		# INHERIT also respects the outer scene's pause and unload state.
		_arc_group.process_mode = Node.PROCESS_MODE_INHERIT if emit_locally else Node.PROCESS_MODE_DISABLED
	if _red_light != null:
		_red_light.visible = inside
	# At most one fill plus the authored red door light. They do not cast shadows.
	var best: OmniLight3D
	var distance := INF
	if inside:
		for light in _ambient_lights:
			var d := light.global_position.distance_squared_to(world_position)
			if d < distance:
				best = light
				distance = d
	for light in _ambient_lights:
		light.visible = light == best
