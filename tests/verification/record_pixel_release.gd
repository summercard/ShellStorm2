extends "res://tests/verification/record_exp01_low_wall_gameplay.gd"
## Only record the production replay. Do not attach or replace visuals.
var frame := 0
var out := OS.get_environment("HARE_OUT")

func _ready() -> void:
	super._ready()
	if not out.is_empty():
		RenderingServer.frame_post_draw.connect(_capture)

func _capture() -> void:
	if not player or not started_at:
		return
	if frame == 0:
		print("RELEASE_PLAYER ",player.avatar.scene_file_path," weapon=",player.weapon.gun_id)
	var image := get_viewport().get_texture().get_image()
	image.save_jpg(out.path_join("%04d.jpg" % frame),.95)
	frame += 1
