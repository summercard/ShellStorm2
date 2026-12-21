extends Node3D
## 病区的无声投影。只读已提交的战斗结果，投影无碰撞，离开或击倒真身即收回。
const SIMPLE := preload("res://src/world3d/Expedition02SimpleMonster3D.gd")

var _cue: Dictionary
var _model: Node3D
var _light: OmniLight3D
var _parts: Array[MeshInstance3D] = []
var _room_id := ""
var _source := ""
var _nurse: Enemy3D
var _base := Vector3.ZERO
var _direction := Vector3.ZERO
var _start := Vector3.ZERO
var _target := Vector3.ZERO
var _age := 0.0
var _escape_age := -1.0
var _finished := false
var _phase := 0.0


func configure(config: Dictionary) -> void:
	_cue = config
	hide()
	if _cue.is_empty():
		_finished = true
		return
	var projection := Node3D.new()
	projection.scale = Vector3(1.12, 0.018, 1.28)
	add_child(projection)
	_model = SIMPLE.build_monster_nurse()
	projection.add_child(_model)
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("100d18")
	for part in _model.get_children():
		var shape := part as MeshInstance3D
		if shape == null:
			continue
		_parts.append(shape)
		shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not str(shape.name).begins_with("Eye") and shape.name != &"CapCrossH" and shape.name != &"CapCrossV":
			shape.material_override = ink
	_light = OmniLight3D.new()
	_light.position.y = 0.76
	_light.light_color = Color("a0a6df")
	_light.omni_range = 2.15
	_light.light_energy = 0.0
	add_child(_light)


func bind_nurse(id: String, room: DungeonRoom3D, enemy: Enemy3D, player: Vector3) -> void:
	if _finished or _source != "" or id != _cue.get("trigger", ""):
		return
	_source = id
	_room_id = room.room_id
	_nurse = enemy
	_base = room.global_position + Vector3.UP * 0.025
	var offset := player - enemy.global_position
	offset.y = 0
	_direction = offset.normalized()
	_start = enemy.global_position + _direction * minf(_cue.reach_m, offset.length() * 0.72)
	_start.y = _base.y
	show()


func _finish() -> void:
	_finished = true
	hide()
	_nurse = null


func advance(delta: float, current: String, player: Vector3, rings: Dictionary, eligible: Dictionary,
		progress: Dictionary, bypassed: Dictionary, spawned: Dictionary, room: DungeonRoom3D) -> void:
	if _finished:
		return
	if _source.is_empty() and _cue.trigger == "first_visible_ring" and room != null:
		for id in eligible:
			var ring := rings[id] as MeshInstance3D
			if not ring.visible or bypassed.has(id) or spawned.has(id):
				continue
			var offset := player - ring.global_position
			offset.y = 0
			if offset.length() > float(_cue.range_m):
				continue
			_room_id = current
			_source = id
			_base = ring.global_position - Vector3.UP * 0.028
			_direction = Vector3.RIGHT if room.get_dimensions().x > room.get_dimensions().y else Vector3.BACK
			if _direction.dot(offset) < 0:
				_direction = -_direction
			show()
			break
	if _source.is_empty():
		return
	if _room_id != current:
		_finish()
		return
	_age += delta
	var strength := smoothstep(0.0, 0.1, _age)
	var pace := 1.0
	if _cue.trigger == "first_visible_ring":
		if _escape_age < 0.0:
			var crawl := smoothstep(0.0, _cue.reach_sec, _age)
			var focus := float(progress.get(_source, 0.0))
			global_position = _base + _direction * (lerpf(-1.22, 0.28, crawl) - focus * 0.94)
			pace = 1.0 - 0.91 * crawl
			if spawned.has(_source) or bypassed.has(_source) or (_age >= float(_cue.linger_sec) and focus <= 0.0):
				_escape_age = 0.0
				_start = global_position
				# 踩圈向前扑，照稳时沿原路缩回。
				_target = _base + _direction * (1.8 if spawned.has(_source) else -1.72)
		if _escape_age >= 0.0:
			_escape_age += delta
			pace = 1.4
			global_position = _start.lerp(_target, smoothstep(0.0, _cue.escape_sec, _escape_age))
	else:
		if not is_instance_valid(_nurse) or _nurse.current_hp <= 0 or _nurse.is_queued_for_deletion():
			_finish()
			return
		_escape_age = maxf(0.0, _age - float(_cue.linger_sec))
		_target = _nurse.global_position
		_target.y = _base.y
		global_position = _start.lerp(_target, smoothstep(0.0, _cue.escape_sec, _escape_age))
	if _escape_age >= float(_cue.escape_sec):
		_finish()
		return
	rotation.y = atan2(-_direction.x, -_direction.z)
	strength *= smoothstep(0.0, _cue.fade_sec, float(_cue.escape_sec) - _escape_age)
	_light.light_energy = 1.65 * strength
	for shape in _parts:
		shape.transparency = 1.0 - strength
	_phase += delta * TAU * 2.35 * pace
	SIMPLE.pose_crawl(_model, _phase)
