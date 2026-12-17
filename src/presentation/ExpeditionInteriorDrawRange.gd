extends Node
## Scene-local depth budget for the enclosed vault kit. Keep the normal gameplay
## projection through the entire playable floor. No FOV, pose, layer or object changes.
@export_range(24.0, 520.0, 1.0) var minimum_depth_m := 24.0
const FLOOR_MARGIN_M := 1.25

var _level: TowerDescent3D
var _camera: Camera3D
var _previous_far := 0.0
var _applied_far := 0.0


func _ready() -> void:
	_level = get_parent() as TowerDescent3D
	process_priority = 100
	if _level != null:
		_level.room_entered.connect(_release_on_transition)


func _release_on_transition(_room: Variant) -> void:
	_restore()


func _restore() -> void:
	if is_instance_valid(_camera) and is_equal_approx(_camera.far, _applied_far):
		_camera.far = _previous_far
	_camera = null


func _exit_tree() -> void:
	_restore()


func _process(_delta: float) -> void:
	if not is_instance_valid(_level) or not is_instance_valid(_level.player):
		_restore()
		return
	var camera := _level.player.camera
	var room := _level.get_main_story_room(_level.get_current_room_id()) as DungeonRoom3D
	if room == null or not is_instance_valid(camera) or not camera.current or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		_restore()
		return
	var art := room.get_node_or_null("AuthoredLayoutArtRoot")
	if art == null:
		art = room.get_node_or_null("SafeRoomArtRoot")
	if art == null or not art.has_meta("interior_depth_below_walk_m"):
		_restore()
		return
	# A raised / tilted camera must retain the farthest floor point, including
	# the bridge pit. A horizontal or cinematic view gets the original range.
	var down := -camera.global_basis.z.y
	var half_angle := deg_to_rad(camera.fov * 0.5)
	var upper_slope := -down - tan(half_angle) * absf(camera.global_basis.y.y)
	if upper_slope < 0.35 or absf(camera.global_basis.x.y) > 0.001 or camera.keep_aspect != Camera3D.KEEP_HEIGHT:
		_restore()
		return
	if _camera != camera:
		_restore()
		_camera = camera
		_previous_far = camera.far
	elif not is_equal_approx(camera.far, _applied_far):
		_previous_far = camera.far
	var bottom := room.global_position.y - float(art.get_meta("interior_depth_below_walk_m")) - FLOOR_MARGIN_M
	var depth := (camera.global_position.y - bottom) / upper_slope
	_applied_far = minf(_previous_far, maxf(minimum_depth_m, ceilf(depth)))
	if not is_equal_approx(_applied_far, camera.far):
		camera.far = _applied_far
