extends VfxEffectBase3D
## 每发只有一枚拉伸粒子。7.5 发/s × (6 m ÷ 22.5 m/s + 0.64 s) ≈ 7 枚，留足多弹构筑空间。
const MAX_LENGTH_M := 6.0
const CAPACITY := 128
const HOLD_SECONDS := 0.16 / GameDesignConfig.PISTOL_SHOT_TEMPO
@onready var _clouds: MultiMeshInstance3D = $Clouds
var _origins := PackedVector3Array()
var _next_id := 0
var _first_id := 0


func _ready() -> void:
	# 先复制 scene-local 资源，再分配实例缓冲。
	_origins.resize(CAPACITY)
	_clouds.multimesh.instance_count = CAPACITY
	_clouds.multimesh.visible_instance_count = 0


func _on_activate(_origin: Vector3, _color: Color, _size: float, _context: Dictionary) -> void:
	_first_id = _next_id
	lifetime = HOLD_SECONDS
	_clouds.multimesh.visible_instance_count = 0
	_clouds.set_instance_shader_parameter(&"clock", 0.0)


## 起点只记一次；同发只更新这一枚粒子的轴长和末端时间。旧编号不能修改复用后的槽位。
func stretch(start: Vector3, end: Vector3, speed: float, trail_id: int) -> int:
	if start.is_equal_approx(end):
		return trail_id
	var batch := _clouds.multimesh
	if trail_id < 0:
		trail_id = _next_id
		_next_id += 1
		_origins[(trail_id - _first_id) % CAPACITY] = start
		batch.visible_instance_count = mini(_next_id - _first_id, CAPACITY)
	elif trail_id < maxi(_first_id, _next_id - CAPACITY) or trail_id >= _next_id:
		return trail_id
	var slot := (trail_id - _first_id) % CAPACITY
	var origin := _origins[slot]
	if start.distance_squared_to(origin) >= MAX_LENGTH_M * MAX_LENGTH_M:
		return trail_id
	var axis := (end - origin).limit_length(MAX_LENGTH_M)
	var length_m := axis.length()
	if length_m < 0.0001:
		return trail_id
	var side := axis.cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	var basis_world := Basis(axis, side, axis.cross(side).normalized())
	var world := Transform3D(basis_world, origin + axis * 0.5)
	batch.set_instance_transform(slot, _clouds.global_transform.affine_inverse() * world)
	var span := length_m / maxf(speed, 0.001)
	batch.set_instance_custom_data(slot, Color(_elapsed / HOLD_SECONDS, span / HOLD_SECONDS, fmod(trail_id * 0.618034, 1.0), 0.0))
	lifetime = _elapsed + HOLD_SECONDS
	return trail_id


func _on_tick(elapsed: float, _total: float) -> void:
	_clouds.set_instance_shader_parameter(&"clock", elapsed / HOLD_SECONDS)


func _on_lifetime_expired() -> void:
	_clouds.multimesh.visible_instance_count = 0
