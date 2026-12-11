extends Node3D
## 5m 地砖 v007（PBR 面片版）外观验收截图。
##
## 为什么要有这个脚本
## ------------------
## `verify_floor_tile_pbr_material` 断言的是「接线对不对」，断言不了
## 「贴图方向对不对、接缝有没有台阶、A/B 两块看起来是不是一样」。
## 这三件事只有真实渲染器画出来才能判，所以这里跑真窗口、存 PNG 人工看。
##
## 用法（必须真渲染器，不能 --headless）：
##     godot --path . res://tests/verification/capture_floor_tile_pbr.tscn
##
## 输出：I:/工作项目/shellstrom2/ShellStorm2-work/probes/floor_tile_pbr/

const OUT_DIR := "I:/工作项目/shellstrom2/ShellStorm2-work/probes/floor_tile_pbr"
const C01 := preload("res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m/floor_tile_r01_c01_root_top3d.tscn")
const C02 := preload("res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m/floor_tile_r01_c02_root_top3d.tscn")
const GRID := 5.0

var _camera: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_build_environment()
	_build_floor()
	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	_camera.current = true

	await _capture([Vector3(4.2, 2.4, 4.6), Vector3(0, 0.15, 0), 55.0], "01_single_tile_closeup.png")
	await _capture([Vector3(9.0, 12.0, 12.0), Vector3(0, 0.2, 0), 50.0], "02_grid_3x3_top.png")
	await _capture([Vector3(0.15, 0.38, 2.6), Vector3(0, 0.25, 0), 60.0], "03_grazing_seam.png")
	await _capture([Vector3(-6.5, 0.9, 6.8), Vector3(0, 0.3, 0), 50.0], "04_low_angle.png")
	print("CAPTURE_DONE ", OUT_DIR)
	get_tree().quit(0)


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.05, 0.07, 0.11)
	sky_material.sky_horizon_color = Color(0.18, 0.19, 0.22)
	sky_material.ground_bottom_color = Color(0.04, 0.04, 0.05)
	sky_material.ground_horizon_color = Color(0.16, 0.16, 0.18)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -35, 0)
	key.light_energy = 1.35
	key.shadow_enabled = true
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 140, 0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.62, 0.72, 1.0)
	add_child(fill)


func _build_floor() -> void:
	for row in range(3):
		for column in range(3):
			var uses_c01 := (row + column) % 2 == 0
			var tile: Node3D = (C01 if uses_c01 else C02).instantiate()
			var snap := float(tile.get_meta("snap_to_walk_plane_offset_m", 0.0))
			tile.position = Vector3(GRID * (column - 1), snap, GRID * (row - 1))
			add_child(tile)


func _capture(spec: Array, file_name: String) -> void:
	var eye: Vector3 = spec[0]
	var target: Vector3 = spec[1]
	_camera.fov = float(spec[2])
	_camera.look_at_from_position(eye, target, Vector3.UP)
	# 两帧：一帧让相机变换生效，一帧让光照/材质完成首次着色。
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(OUT_DIR.path_join(file_name))
	print("SHOT ", file_name, " ", image.get_size())
