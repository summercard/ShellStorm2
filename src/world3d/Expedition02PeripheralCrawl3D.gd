extends Node3D
## Local, silent sightings. No AI, physics, persistence, lights or camera input.
const RIDER := preload("res://src/world3d/Expedition02SerpentSkin3D.gd")
# room, turn x, branch direction, nearest-wall room
const LANES := {
	3: ["m2", -10.0, -1, "t2"],
	2: ["west", -10.0, -1, "s2"],
	1: ["e", 0.0, -1, "top"]
}
var kind := ""
var age := 0.0
var seen := {}
var cooldown := 0.0
var _lane: Array
var _corner: DungeonRoom3D
var _wall: DungeonRoom3D
var _source := ""
var _view := RIDER.new()
var _origin := Vector3.ZERO
var _sign := 1.0
var _active: MeshInstance3D

func configure(rooms: Dictionary, floor_number: int) -> void:
	name = "PeripheralCrawl"
	_lane = LANES[floor_number]
	_corner = rooms.get(_lane[0])
	_wall = rooms.get(_lane[3])
	_view.nurse_only = true
	add_child(_view)
	_active = _view.get_node("Skeleton3D/Nurse") as MeshInstance3D
	_active.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func advance(delta: float, current: String, player: Player3D) -> void:
	cooldown = maxf(0,cooldown-delta)
	if not is_instance_valid(player) or player.current_hp<=0 or player.input_locked:
		_end()
		return
	if kind.is_empty():
		if cooldown>0 or seen.size()==2:
			return
		if is_instance_valid(_corner) and current==_corner.room_id and not seen.has("corner"):
			_origin = _corner.global_position+Vector3(_lane[1],0.36,0)
			if not _lit(player):
				return
			kind="corner"
		elif is_instance_valid(_wall) and current==_wall.room_id and not seen.has("wall"):
			var local := player.global_position-_wall.global_position
			if absf(local.x)>1.5:
				return
			kind="wall"
			_sign=-1.0 if player.velocity.x>0 else 1.0
			_origin = _wall.global_position + Vector3(0,5.0,_wall.get_dimensions().y*0.5-0.48)
		else:
			return
		seen[kind]=true
		age=0
		_source=current
		show()
	if current!=_source:
		_end()
		return
	age+=delta
	var duration := 0.91 if kind=="corner" else 0.78
	if age>=duration:
		_end()
		return
	var u := age/duration
	var point := _origin
	var roll := 0.0
	if kind=="corner":
		var flight := clampf((u-0.1)/0.90,0,1)
		point.z += float(_lane[2])*flight*flight*(_corner.get_dimensions().y*0.5+3.2)
	else:
		point.x += _sign*lerpf(-7.8,7.8,u)
		point.y += 0.48*sin(PI*u)
		roll = -_sign*PI*0.5
	_active.transparency = maxf(1-smoothstep(0,0.08,u),smoothstep(0.61,1.0,u))
	_view.scale = Vector3.ONE * (0.58 if kind=="corner" else 0.74)
	_view.pose_nurse(_view.to_local(point),age*1.6,false,roll)

func _lit(player: Player3D) -> bool:
	var light := player.get_node_or_null("PlayerFlashlight3D") as PlayerFlashlight3D
	if not light or not light.is_light_enabled() or light.is_depleted() or light.get_effective_charge_ratio()<=0.001:
		return false
	var offset := (_origin-player.global_position).slide(Vector3.UP)
	var aim := player.aim_direction.slide(Vector3.UP)
	if offset.length()<3.5 or offset.length()>9 or aim.normalized().dot(offset.normalized())<0.968:
		return false
	var ray := PhysicsRayQueryParameters3D.create(player.global_position+Vector3.UP*0.85,_origin,1,[player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _end() -> void:
	if not kind.is_empty():
		hide()
		kind=""
		cooldown=10
