extends Node
## 5m 地砖 v007「PBR 面片」契约验收（无渲染）。
##
## ## 为什么需要这条断言
## v007 把两块地砖从「20 个输出网格的压边/拼缝/标识/自发光堆叠」换成
## 「单块薄盒 + 一套外链 PBR 贴图」。这次改动跨四处，且**任何一处错了都不报错**：
##
##   1. **GLB 材质通道**：贴图接错通道（比如金属度接到 baseColor）画面只是"颜色不对"，
##      没有异常、没有日志。glTF 的 metallicRoughness 必须是「G=roughness / B=metallic」。
##   2. **贴图外链**：GLB 内嵌贴图时编辑器里换不了图；但外链后若 `images[].uri`
##      指向不存在的文件，Godot 只会静默给白模。
##   3. **import_script**：`scene_facility_shared_palette_post_import.gd` 会无条件把
##      `albedo_texture` 改写成共享色盘 —— 一旦被重新挂上，整套 PBR 贴图**全白**，
##      而且 import 过程零报错。这是本组最容易复发的一处。
##   4. **厚度/碰撞/snap 偏移**：这三项被 55+ 处静态布局硬编码引用，动了就整层错位。
##
## 所以这里逐项钉死，任何一条不成立即退出码 1。
##
## 用法：
##     godot --headless --path . res://tests/verification/verify_floor_tile_pbr_material.tscn

const PREFABS := [
	{
		"component_id": "ENV-BATTLE-COMMON-FLOOR-TILE-R01-C01",
		"prefab": "res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m/floor_tile_r01_c01_root_top3d.tscn",
		"glb": "res://assets/art/environments/tower_zones/battle/components/common_components/floor_tile_5m/floor_tile_r01_c01_visual_top3d.glb",
		"thickness": 0.056,
		"snap": -0.056,
		"triangles": 12,
	},
	{
		"component_id": "ENV-BATTLE-COMMON-FLOOR-TILE-R01-C02",
		"prefab": "res://assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m/floor_tile_r01_c02_root_top3d.tscn",
		"glb": "res://assets/art/environments/tower_zones/battle/components/common_components/floor_tile_5m/floor_tile_r01_c02_visual_top3d.glb",
		"thickness": 0.081,
		"snap": -0.081,
		"triangles": 12,
	},
]

const TEX_DIR := "res://assets/art/environments/tower_zones/battle/components/common_components/floor_tile_5m/textures"
const ALBEDO := TEX_DIR + "/tex_env_battle_floor_tile_5m_r01_albedo.png"
const NORMAL := TEX_DIR + "/tex_env_battle_floor_tile_5m_r01_normal.png"
const METALLIC_ROUGHNESS := TEX_DIR + "/tex_env_battle_floor_tile_5m_r01_orm.png"

## 共享色盘后处理脚本：它能把这个 prefab 的 PBR 贴图覆写成色盘，必须保持摘除。
const PALETTE_POST_IMPORT := "scene_facility_shared_palette_post_import.gd"
const GRID_UNIT_M := 5.0
const EPS := 0.0015
const EXPECTED_ROUGHNESS := 0.45


func _ready() -> void:
	var failures: Array[String] = []
	_check_texture_files(failures)
	_check_import_config(failures)
	for spec in PREFABS:
		_check_prefab(spec, failures)
	_report(failures)


# ── 贴图文件本体 ─────────────────────────────────────────────────────────────

func _check_texture_files(failures: Array[String]) -> void:
	for path in [ALBEDO, NORMAL, METALLIC_ROUGHNESS]:
		if not ResourceLoader.exists(path):
			failures.append("贴图不存在：%s" % path)
			continue
		var tex := load(path) as Texture2D
		if tex == null:
			failures.append("贴图无法加载为 Texture2D：%s" % path)
			continue
		print("贴图 OK %s  %dx%d" % [path.get_file(), tex.get_width(), tex.get_height()])
		if tex.get_width() != tex.get_height():
			failures.append("贴图非正方形：%s (%dx%d)" % [
				path.get_file(), tex.get_width(), tex.get_height()
			])
	# 三张贴图同分辨率，否则 UV 会错位。
	var albedo := load(ALBEDO) as Texture2D
	var normal := load(NORMAL) as Texture2D
	var mr := load(METALLIC_ROUGHNESS) as Texture2D
	if albedo and normal and mr:
		if albedo.get_width() != normal.get_width() or albedo.get_width() != mr.get_width():
			failures.append("三张贴图分辨率不一致：albedo %d / normal %d / mr %d" % [
				albedo.get_width(), normal.get_width(), mr.get_width()
			])


## `.import` 层面：GLB 不得挂共享色盘后处理；法线贴图必须按 normal_map 导入。
func _check_import_config(failures: Array[String]) -> void:
	for spec in PREFABS:
		var glb: String = spec["glb"]
		var import_path := glb + ".import"
		if not FileAccess.file_exists(import_path):
			failures.append("找不到导入配置：%s" % import_path)
			continue
		var text := FileAccess.get_file_as_string(import_path)
		if text.contains(PALETTE_POST_IMPORT):
			failures.append(
				"%s 仍挂着 %s —— 它会把 baseColor 覆写成共享色盘，整套 PBR 贴图失效。"
				% [glb.get_file(), PALETTE_POST_IMPORT]
			)
		else:
			print("导入配置 OK %s 未挂色盘后处理" % glb.get_file())
		if text.contains("gltf/embedded_image_handling=1"):
			failures.append("%s 的贴图仍被内嵌，编辑器里换不了图" % glb.get_file())

	var normal_import := NORMAL + ".import"
	if FileAccess.file_exists(normal_import):
		var text := FileAccess.get_file_as_string(normal_import)
		if not text.contains("compress/normal_map=1") and not text.contains("compress/normal_map=2"):
			failures.append(
				"%s 未按法线贴图导入（compress/normal_map 应为 1 或 2），否则法线会被当 sRGB 处理"
				% NORMAL.get_file()
			)
		if not text.contains("mipmaps/generate=true"):
			failures.append("%s 未生成 mipmap，远处地板会闪烁" % NORMAL.get_file())


# ── prefab 与材质 ───────────────────────────────────────────────────────────

func _check_prefab(spec: Dictionary, failures: Array[String]) -> void:
	var tag := "%s (%s)" % [str(spec["component_id"]), str(spec["prefab"]).get_file()]
	print("--- ", tag)
	var packed := load(str(spec["prefab"])) as PackedScene
	if packed == null:
		failures.append("%s prefab 无法加载" % tag)
		return
	var root := packed.instantiate()
	if root == null:
		failures.append("%s prefab 实例化失败" % tag)
		return
	_check_meta(root, spec, tag, failures)
	var mesh_node := _first_mesh(root)
	if mesh_node == null:
		failures.append("%s 没有 MeshInstance3D" % tag)
		root.free()
		return
	_check_mesh(mesh_node, spec, tag, failures)
	_check_material(mesh_node, tag, failures)
	_check_collision(root, spec, tag, failures)
	root.free()


func _check_meta(root: Node, spec: Dictionary, tag: String, failures: Array[String]) -> void:
	var version := str(root.get_meta("asset_version", ""))
	if version != "v007":
		failures.append("%s asset_version 应为 v007，实为「%s」" % [tag, version])
	var expected_snap := float(spec["snap"])
	var actual_snap := float(root.get_meta("snap_to_walk_plane_offset_m", 0.0))
	if absf(actual_snap - expected_snap) > EPS:
		failures.append("%s snap_to_walk_plane_offset_m 应为 %.3f，实为 %.3f（改砖不许带偏移位）" % [
			tag, expected_snap, actual_snap
		])
	var thickness := float(root.get_meta("thickness_m", 0.0))
	if absf(thickness - float(spec["thickness"])) > EPS:
		failures.append("%s thickness_m 应为 %.3f，实为 %.3f" % [
			tag, float(spec["thickness"]), thickness
		])
	# 厚度与 snap 必须互为相反数：砖顶面才落在行走面 Y=0。
	if absf(thickness + actual_snap) > EPS:
		failures.append(
			"%s 厚度 %.3f 与 snap %.3f 不互为相反数 ⇒ 砖顶面不在行走面 Y=0"
			% [tag, thickness, actual_snap]
		)


func _first_mesh(root: Node) -> MeshInstance3D:
	if root is MeshInstance3D:
		return root as MeshInstance3D
	for child in root.get_children():
		var found := _first_mesh(child)
		if found != null:
			return found
	return null


func _check_mesh(node: MeshInstance3D, spec: Dictionary, tag: String, failures: Array[String]) -> void:
	var mesh := node.mesh
	if mesh == null:
		failures.append("%s 视觉节点没有 mesh" % tag)
		return
	var aabb := mesh.get_aabb()
	var size := aabb.size
	print("  包围盒 %s" % str(size))
	# v007 契约：可视包围盒必须是 5.00 × 厚度 × 5.00（薄盒）。
	if absf(size.x - GRID_UNIT_M) > EPS or absf(size.z - GRID_UNIT_M) > EPS:
		failures.append("%s 可视包围盒 XZ 应为 %.2f×%.2f，实为 %.3f×%.3f" % [
			tag, GRID_UNIT_M, GRID_UNIT_M, size.x, size.z
		])
	if absf(size.y - float(spec["thickness"])) > EPS:
		failures.append("%s 可视厚度应为 %.3f，实为 %.3f（薄盒与碰撞同厚）" % [
			tag, float(spec["thickness"]), size.y
		])
	if absf(aabb.position.x + GRID_UNIT_M * 0.5) > EPS or absf(aabb.position.z + GRID_UNIT_M * 0.5) > EPS:
		failures.append("%s 包围盒不是底面中心原点（position=%s）" % [tag, str(aabb.position)])
	if absf(aabb.position.y) > EPS:
		failures.append("%s 包围盒底面应在 Y=0，实为 %.3f" % [tag, aabb.position.y])

	var triangles := 0
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += indices.size() / 3
	print("  三角面 %d" % triangles)
	if triangles != int(spec["triangles"]):
		failures.append("%s 三角面应为 %d，实为 %d（v007 是单块薄盒，不应再出现细节几何）" % [
			tag, int(spec["triangles"]), triangles
		])


func _check_material(node: MeshInstance3D, tag: String, failures: Array[String]) -> void:
	var mesh := node.mesh
	if mesh.get_surface_count() != 1:
		failures.append("%s 应为单一 surface（一套 PBR 材质），实为 %d" % [
			tag, mesh.get_surface_count()
		])
	var material := mesh.surface_get_material(0)
	if material == null:
		failures.append("%s surface 0 没有材质" % tag)
		return
	var bm := material as BaseMaterial3D
	if bm == null:
		failures.append("%s surface 0 不是 BaseMaterial3D（%s）" % [tag, material.get_class()])
		return

	_check_texture_slot(bm.albedo_texture, ALBEDO, "%s baseColor" % tag, failures)
	if not bm.normal_enabled:
		failures.append("%s 未启用法线贴图" % tag)
	_check_texture_slot(bm.normal_texture, NORMAL, "%s normal" % tag, failures)
	# 法线强度必须非零，否则接了图也等于没接。
	if absf(bm.normal_scale - 1.0) > 0.01:
		failures.append("%s 法线强度应为 1.0，实为 %.3f" % [tag, bm.normal_scale])

	# metallicRoughness 单图双通道：B=金属度 / G=粗糙度，都指向同一张图。
	_check_texture_slot(
		bm.metallic_texture, METALLIC_ROUGHNESS, "%s metallic" % tag, failures
	)
	if bm.metallic_texture_channel != BaseMaterial3D.TEXTURE_CHANNEL_BLUE:
		failures.append("%s 金属度通道应为 BLUE，实为 %d" % [tag, bm.metallic_texture_channel])
	_check_texture_slot(
		bm.roughness_texture, METALLIC_ROUGHNESS, "%s roughness" % tag, failures
	)
	if bm.roughness_texture_channel != BaseMaterial3D.TEXTURE_CHANNEL_GREEN:
		failures.append("%s 粗糙度通道应为 GREEN，实为 %d" % [tag, bm.roughness_texture_channel])
	print("  材质 OK  metallic=%d roughness=%d" % [
		bm.metallic_texture_channel, bm.roughness_texture_channel
	])


func _check_texture_slot(actual: Texture2D, expected: String, slot: String, failures: Array[String]) -> void:
	if actual == null:
		failures.append("%s 贴图为空，应为 %s" % [slot, expected.get_file()])
		return
	var actual_path := actual.resource_path
	if actual_path.is_empty():
		# GLB 内嵌贴图没有 resource_path —— 说明外链被回退了。
		failures.append("%s 是内嵌贴图（无 resource_path），应为外链 %s" % [slot, expected.get_file()])
		return
	if actual_path != expected:
		failures.append("%s 指向 %s，应为 %s" % [slot, actual_path, expected])


func _check_collision(root: Node, spec: Dictionary, tag: String, failures: Array[String]) -> void:
	var shape := _find_collision_shape(root)
	if shape == null:
		failures.append("%s 缺少 CollisionShape3D（碰撞不得改动）" % tag)
		return
	var box := shape.shape as BoxShape3D
	if box == null:
		failures.append("%s 改动了碰撞形状类型（应为 BoxShape3D）" % tag)
		return
	var t := float(spec["thickness"])
	if absf(box.size.x - GRID_UNIT_M) > EPS or absf(box.size.z - GRID_UNIT_M) > EPS:
		failures.append("%s 碰撞 XZ 应为 %.2f×%.2f，实为 %.3f×%.3f" % [
			tag, GRID_UNIT_M, GRID_UNIT_M, box.size.x, box.size.z
		])
	if absf(box.size.y - t) > EPS:
		failures.append("%s 碰撞厚度应为 %.3f，实为 %.3f" % [tag, t, box.size.y])
	if absf(shape.position.y - t * 0.5) > EPS:
		failures.append("%s 碰撞盒中心应在 Y=%.4f，实为 %.4f" % [tag, t * 0.5, shape.position.y])
	print("  碰撞 OK  %s @ y=%.4f" % [str(box.size), shape.position.y])


func _find_collision_shape(root: Node) -> CollisionShape3D:
	if root is CollisionShape3D:
		return root as CollisionShape3D
	for child in root.get_children():
		var found := _find_collision_shape(child)
		if found != null:
			return found
	return null


# ── 汇总 ────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	if failures.is_empty():
		print("")
		print("FLOOR_TILE_PBR_OK  两块地砖 v007 契约全部通过（几何 12 面 / 外链 PBR 三通道 / 碰撞与 snap 未变）")
		get_tree().quit(0)
		return
	printerr("")
	for item in failures:
		printerr("FAIL ", item)
	printerr("FLOOR_TILE_PBR_FAILED  %d 项不成立" % failures.size())
	get_tree().quit(1)
