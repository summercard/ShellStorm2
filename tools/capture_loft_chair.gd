extends Node
## 实拍二楼电脑工位区域：确认「椅子在桌前、角色坐得对」。
##
## 只做取证，不改场景。

const OUT_DIR := "res://outputs/loft_chair_check"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	BaseManager.reset_game_save()
	var scene := load("res://scenes/TowerDescent3D.tscn") as PackedScene
	var tower := scene.instantiate() as TowerDescent3D
	add_child(tower)
	get_viewport().size = Vector2i(1280, 720)
	await _settle(40)

	var art := tower.get("_facility_art_layout") as Node3D
	var chair := art.find_child("*带扶手办公椅*", true, false) as Node3D
	var desk := art.find_child("*双屏电脑完整工位*", true, false) as Node3D
	print("CHAIR_GLOBAL=%s" % str(chair.global_position if chair != null else null))
	print("DESK_GLOBAL=%s" % str(desk.global_position if desk != null else null))
	if chair != null:
		var box := AABB()
		var first := true
		var mesh_count := 0
		for value in chair.find_children("*", "MeshInstance3D", true, false):
			var m := value as MeshInstance3D
			if m.mesh == null:
				continue
			mesh_count += 1
			var w := m.global_transform * m.get_aabb()
			box = w if first else box.merge(w)
			first = false
		print("CHAIR_MESHES=%d VISIBLE=%s AABB_pos=%s size=%s" % [
			mesh_count, str(chair.is_visible_in_tree()),
			str(box.position) if not first else "-", str(box.size) if not first else "-"])

	# 自建相机：从桌前上方斜看，能同时看到桌子、椅子、角色。
	var target := desk.global_position if desk != null else Vector3(8.6, -4.0, -8.6)
	var cam := Camera3D.new()
	cam.fov = 55.0
	add_child(cam)
	cam.global_position = target + Vector3(2.6, 2.2, 4.6)
	cam.look_at(target + Vector3(0, 0.2, 0.4), Vector3.UP)
	cam.current = true
	await _settle(8)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(
		ProjectSettings.globalize_path(OUT_DIR + "/01_oblique.png"))

	# 正上方俯视：看椅子与桌子的相对位置最清楚
	cam.global_position = target + Vector3(0, 6.0, 0.5)
	cam.rotation = Vector3(-PI * 0.5, 0, 0)
	await _settle(8)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(
		ProjectSettings.globalize_path(OUT_DIR + "/02_top.png"))
	print("SHOTS_DONE")
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await get_tree().physics_frame
