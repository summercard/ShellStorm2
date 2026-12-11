extends Node3D
## 地砖套件并排对照：战局通用棋盘砖 vs 远征走廊抛光砖。
##
## 用途：98F 区块00 在 2026-12-10 从「战局通用 C01/C02 棋盘砖」换成「走廊 A/B/C 抛光砖」。
## 换套前后必须能一眼看出差别，但 98F 的布局截图工坊（capture_floor98_rooms_45）
## 带整层雾效与白化后处理，颜色被洗掉，判断不了观感 —— 所以单独做这个中性光照对照。
##
## 用法（必须真渲染器）：
##     godot --path . res://tests/verification/capture_floor_tile_sets.tscn --resolution 1600x900
##
## 输出：I:/工作项目/shellstrom2/ShellStorm2-work/probes/floor_tile_pbr/

const OUT_DIR := "I:/工作项目/shellstrom2/ShellStorm2-work/probes/floor_tile_pbr"
const GRID := 5.0

const BATTLE_C01 := preload("res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m/floor_tile_r01_c01_root_top3d.tscn")
const BATTLE_C02 := preload("res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m/floor_tile_r01_c02_root_top3d.tscn")
const CORRIDOR_A := preload("res://assets/art/environments/tower_zones/expedition/runtime/room_type_components/l_corridor/floor_tile_5m_a/floor_tile_5m_a_root_top3d.tscn")
const CORRIDOR_B := preload("res://assets/art/environments/tower_zones/expedition/runtime/room_type_components/l_corridor/floor_tile_5m_b/floor_tile_5m_b_root_top3d.tscn")
const CORRIDOR_C := preload("res://assets/art/environments/tower_zones/expedition/runtime/room_type_components/l_corridor/floor_tile_5m_c/floor_tile_5m_c_root_top3d.tscn")

var _camera: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_build_environment()
	# 左半边（x<0）：战局通用棋盘砖；右半边（x>0）：走廊抛光砖
	_build_patch(Vector3(-15.0, 0.0, 0.0), [BATTLE_C01, BATTLE_C02], 2)
	_build_patch(Vector3(5.0, 0.0, 0.0), [CORRIDOR_A, CORRIDOR_B, CORRIDOR_C], 3)

	_camera = Camera3D.new()
	_camera.fov = 50.0
	add_child(_camera)
	_camera.current = true

	await _capture(Vector3(-2.0, 14.0, 16.0), Vector3(0.0, 0.2, 0.0), "set_compare_overview.png")
	await _capture(Vector3(-6.0, 2.2, 6.0), Vector3(-10.0, 0.2, 0.0), "set_battle_closeup.png")
	await _capture(Vector3(14.0, 2.2, 6.0), Vector3(10.0, 0.2, 0.0), "set_corridor_closeup.png")
	await _capture(Vector3(0.0, 11.0, 0.4), Vector3(0.0, 0.2, 0.0), "set_seam_between_sets.png")
	print("CAPTURE_DONE ", OUT_DIR)
	get_tree().quit(0)


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.05, 0.07, 0.11)
	sky_material.sky_horizon_color = Color(0.20, 0.21, 0.24)
	sky_material.ground_bottom_color = Color(0.04, 0.04, 0.05)
	sky_material.ground_horizon_color = Color(0.16, 0.16, 0.18)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.60
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.30
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-46, -38, 0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-22, 145, 0)
	fill.light_energy = 0.32
	fill.light_color = Color(0.62, 0.72, 1.0)
	add_child(fill)


## 铺一个 size×size 的方块，按变体数组轮换（与运行时 parity 轮换同口径）。
func _build_patch(origin: Vector3, variants: Array, size: int) -> void:
	for row in range(size):
		for column in range(size):
			var scene: PackedScene = variants[(row + column) % variants.size()]
			var tile := scene.instantiate() as Node3D
			# 走廊砖原点=底面中心（顶面=厚度）；棋盘砖同样底面中心。
			# 两者 snap 都把顶面落到 Y=0，这里统一用各自声明值。
			var snap := float(tile.get_meta("snap_to_walk_plane_offset_m", 0.0))
			tile.position = origin + Vector3(
				GRID * (float(column) - float(size - 1) * 0.5),
				snap,
				GRID * (float(row) - float(size - 1) * 0.5)
			)
			add_child(tile)


func _capture(eye: Vector3, target: Vector3, file_name: String) -> void:
	_camera.look_at_from_position(eye, target, Vector3.UP)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(OUT_DIR.path_join(file_name))
	print("SHOT ", file_name, " ", image.get_size())
