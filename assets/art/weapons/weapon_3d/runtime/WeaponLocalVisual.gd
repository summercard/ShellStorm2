extends Node3D
## Optional authored motion for the refreshed visual prefabs. No gameplay state is written.

var _player: AnimationPlayer
var _rest: Dictionary[NodePath, Vector3] = {}


func _ready() -> void:
	var visual := get_node_or_null("VisualRoot")
	if visual == null:
		return
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if material != null:
				material.metallic_specular = 0.0
				material.clearcoat_enabled = false
	_player = visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player == null:
		return
	var animation_root := _player.get_node_or_null(_player.root_node)
	if animation_root == null:
		return
	for key in [&"fire", &"reload"]:
		if not _player.has_animation(key):
			continue
		var clip := _player.get_animation(key)
		for i in clip.get_track_count():
			if clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
				var path := clip.track_get_path(i)
				var node := animation_root.get_node_or_null(path) as Node3D
				if node != null:
					_rest[path] = node.position
	var parent := get_parent()
	var host := parent.get_parent() if parent != null else null
	if host != null and host.has_signal(&"shot_fired") and host.has_signal(&"reload_started") and host.has_signal(&"reload_ended"):
		host.connect(&"shot_fired", _on_shot)
		host.connect(&"reload_started", _on_reload)
		host.connect(&"reload_ended", _on_reload_end)


func _on_shot(_count: int) -> void:
	_play(&"fire")


func _on_reload(duration: float) -> void:
	_play(&"reload", duration)


func _on_reload_end(_completed: bool) -> void:
	_reset_pose()


func _play(clip: StringName, duration := 0.0) -> void:
	if _player == null or not _player.has_animation(clip):
		return
	_reset_pose()
	var speed := _player.get_animation(clip).length / duration if duration > 0.0 else 1.0
	_player.play(clip, 0.0, speed)
	_player.advance(0.0)


func _reset_pose() -> void:
	if _player == null:
		return
	_player.stop()
	var animation_root := _player.get_node_or_null(_player.root_node)
	if animation_root != null:
		for path in _rest:
			var target := animation_root.get_node_or_null(path) as Node3D
			if target != null:
				target.position = _rest[path]
