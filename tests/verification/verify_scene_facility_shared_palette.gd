extends Node

const SHARED_PALETTE_PATH := "res://assets/art/shared/palette/设施低亮多巴胺色盘_10x10_512.png"
const SHARED_PALETTE_IMPORT_PATH := SHARED_PALETTE_PATH + ".import"
const PALETTE_IMPORT_CONTRACT := {
	"compress/mode": "0",
	"mipmaps/generate": "false",
	"detect_3d/compress_to": "0",
}
const SHARED_PALETTE_POST_IMPORT_SCRIPT := "res://tools/asset_pipeline/scene_facility_shared_palette_post_import.gd"
const DOOR_PALETTE_POST_IMPORT_SCRIPT := "res://tools/asset_pipeline/scene_facility_door_visual_post_import.gd"
const ALLOWED_PALETTE_POST_IMPORT_SCRIPTS := [SHARED_PALETTE_POST_IMPORT_SCRIPT, DOOR_PALETTE_POST_IMPORT_SCRIPT]
const MINIMUM_GLB_COUNT := 44
const F97_ARMOR_ROOT := "res://assets/art/environments/tower_descent_3d/components/f97_cable_route"
const F97_ARMOR_FILES := [
	"env_tower_armor_peeled_root_top3d.glb",
	"env_tower_armor_breached_root_top3d.glb",
	"env_tower_cable_stain_clamp_root_top3d.glb",
]
const F97_WALL_DAMAGE_FILES := [
	"env_tower_wall_damage_peeled_5m_root_top3d.glb",
	"env_tower_wall_damage_breached_5m_root_top3d.glb",
	"env_tower_wall_damage_ruptured_5m_root_top3d.glb",
]
# Godot UVs are top-down; Blender's PaletteUV cells are bottom-up.
const F97_ARMOR_PALETTE_CELLS := {
	"01_精工金属_紫色骨架": Vector2i(4, 7),
	"02_细腻哑光_青绿大面": Vector2i(5, 5),
	"03_清漆反光_紫粉点缀": Vector2i(6, 8),
}
const COMPONENT_ROOTS := [
	F97_ARMOR_ROOT,
	"res://assets/art/environments/base_facility_3d/components",
	"res://assets/art/props/base_world_3d/components",
	"res://assets/art/environments/tower_zones/battle/components/common_components",
	"res://assets/art/environments/tower_zones/expedition/components/common_components/boss_door_ritual",
	"res://assets/art/environments/tower_zones/expedition/components/common_components/manor_door_double",
]
## 这些目录使用统一的后处理导入契约。早期基地/道具 GLB 保留原有绑定方式。
const PALETTE_CONTRACT_ROOTS := [
	F97_ARMOR_ROOT,
	"res://assets/art/environments/tower_zones/battle/components/common_components",
]


func _ready() -> void:
	var failures: Array[String] = []
	_validate_palette_import_contract(failures)
	_validate_runtime_palette(failures)
	var args := OS.get_cmdline_user_args()
	var walls_only := args.has("--f97-wall-damage-only")
	var local_only := walls_only or args.has("--f97-armor-only")
	var roots := [F97_ARMOR_ROOT] if local_only else COMPONENT_ROOTS
	var contract_roots := [F97_ARMOR_ROOT] if local_only else PALETTE_CONTRACT_ROOTS
	var glbs: Array[String] = []
	for root in roots:
		_collect_glbs(root, glbs)
	if not local_only:
		for tile in PBR_TILES:
			_expect(glbs.has(tile), "缺少通用棋盘地砖: " + tile, failures)
		_expect(glbs.size() >= MINIMUM_GLB_COUNT, "场景/设施GLB数量异常: %d" % glbs.size(), failures)
	var expected_f97 := F97_WALL_DAMAGE_FILES if walls_only else F97_ARMOR_FILES
	if not local_only:
		expected_f97 = F97_ARMOR_FILES + F97_WALL_DAMAGE_FILES
	for file in expected_f97:
		_expect(glbs.has(F97_ARMOR_ROOT.path_join(file)), "缺少97F组件: %s" % file, failures)
	if local_only:
		glbs = glbs.filter(func(path: String) -> bool: return expected_f97.has(path.get_file()))
	var material_count := 0
	var contract_glbs: Array[String] = []
	if local_only:
		contract_glbs = glbs.duplicate()
	else:
		for contract_root in contract_roots:
			_collect_glbs(contract_root, contract_glbs)
	for path in glbs:
		var packed := load(path) as PackedScene
		_expect(packed != null, "GLB无法加载: %s" % path, failures)
		if packed == null:
			continue
		var instance := packed.instantiate()
		var asset_failures: Array[String] = []
		var checked := _validate_materials(instance, path, asset_failures)
		if PBR_TILES.has(path):
			_expect(checked > 0, "地砖缺少 PBR 材质: " + path, asset_failures)
		material_count += checked
		if path.get_base_dir() == F97_ARMOR_ROOT:
			if F97_ARMOR_FILES.has(path.get_file()):
				_validate_f97_armor_materials(instance, path, asset_failures)
			elif F97_WALL_DAMAGE_FILES.has(path.get_file()):
				_validate_f97_wall_damage(path, asset_failures)
		instance.free()
		failures.append_array(asset_failures)
	_expect(contract_glbs.size() > 0, "没有可校验导入契约的组件GLB", failures)
	for path in contract_glbs:
		_validate_glb_import_contract(path, failures)
	for root in roots:
		_validate_no_duplicate_png(root, failures)
	_expect(material_count > 0, "没有找到可验证的场景/设施材质", failures)
	if failures.is_empty():
		print("SCENE_FACILITY_SHARED_PALETTE_OK: glbs=%d materials=%d shared_texture=1 lossless_no_mipmap=1 legacy_exempt=0" % [glbs.size(), material_count])
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


## 公共色盘必须无损且无 MipMap：块压缩或 MipMap 会在纯色色块内部制造网格、
## 条纹和串色，而且这两条参数只活在 .png.import 里，删掉缓存或换机器就会被静默重置。
## 因此这里必须有一条会失败的断言盯着，而不是只写在文档里。
func _validate_palette_import_contract(failures: Array[String]) -> void:
	var params := _read_import_params(SHARED_PALETTE_IMPORT_PATH)
	if params.is_empty():
		failures.append("公共色盘缺少导入契约: %s" % SHARED_PALETTE_IMPORT_PATH)
		return
	for key in PALETTE_IMPORT_CONTRACT:
		var expected: String = PALETTE_IMPORT_CONTRACT[key]
		if not params.has(key):
			failures.append("公共色盘导入契约缺少 %s" % key)
		elif str(params[key]) != expected:
			failures.append("公共色盘 %s=%s，要求 %s（否则色块会串色）" % [key, params[key], expected])


## 文本参数正确不代表旧缓存已刷新；必须读取实际导入 Image。
func _validate_runtime_palette(failures: Array[String]) -> void:
	var palette := load(SHARED_PALETTE_PATH) as Texture2D
	_expect(palette != null, "公共色盘运行资源无法加载", failures)
	if palette == null:
		return
	var image := palette.get_image()
	_expect(image != null, "公共色盘运行资源没有Image", failures)
	if image == null:
		return
	_expect(not image.has_mipmaps(), "公共色盘运行缓存仍含MipMap，必须重新导入", failures)
	_expect(not image.is_compressed(), "公共色盘运行缓存仍为块压缩格式", failures)


## 每个组件 GLB 必须留下 .glb.import，且该文件本身要能进版本控制，
## 否则换机器后色盘后处理会静默失效，模型退化成未绑定贴图。
# 远征通用棋盘砖 v007 共享一套三通道 PBR 贴图。
const FLOOR_ROOT := "res://assets/art/environments/tower_zones/battle/components/common_components/floor_tile_5m/"
const PBR_TILES := [
	FLOOR_ROOT + "floor_tile_r01_c01_visual_top3d.glb",
	FLOOR_ROOT + "floor_tile_r01_c02_visual_top3d.glb",
]


func _validate_floor_material(material: BaseMaterial3D, asset_path: String, failures: Array[String]) -> void:
	var prefix := FLOOR_ROOT + "textures/tex_env_battle_floor_tile_5m_r01_"
	var albedo := material.albedo_texture
	var normal := material.normal_texture
	var orm: Texture2D = material.get("orm_texture" if material is ORMMaterial3D else "roughness_texture")
	_expect(albedo != null and albedo.resource_path == prefix + "albedo.png", "地砖颜色贴图不符: " + asset_path, failures)
	_expect(material.normal_enabled and normal != null and normal.resource_path == prefix + "normal.png", "地砖法线不符: " + asset_path, failures)
	_expect(orm != null and orm.resource_path == prefix + "orm.png", "地砖 ORM 不符: " + asset_path, failures)


func _validate_glb_import_contract(glb_path: String, failures: Array[String]) -> void:
	var import_path := glb_path + ".import"
	if not FileAccess.file_exists(import_path):
		failures.append("GLB 缺少导入契约: %s" % import_path)
		return
	var params := _read_import_params(import_path)
	if params.is_empty():
		failures.append("GLB 导入契约无法解析: %s" % import_path)
		return
	if PBR_TILES.has(glb_path):
		_expect(str(params.get("import_script/path", "")).is_empty(), "地砖不应被色盘覆盖: " + glb_path, failures)
		return
	if not ALLOWED_PALETTE_POST_IMPORT_SCRIPTS.has(str(params.get("import_script/path", ""))):
		failures.append("GLB 未绑定公共色盘后处理: %s" % import_path)
	if str(params.get("gltf/embedded_image_handling", "")) != "0":
		failures.append("GLB 仍内嵌图片（embedded_image_handling=%s）: %s" % [params.get("gltf/embedded_image_handling", "?"), import_path])


## 解析 .import 的 [params] 段，返回键值字典；读不到返回空字典。
## 路径类取值在 .import 里是带引号的字符串（如 import_script/path="res://..."），
## 这里必须去掉首尾引号，否则字符串比对会永远为假，把合规资产误判成违规。
func _read_import_params(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var in_params := false
	var params := {}
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line.begins_with("["):
			in_params = line == "[params]"
			continue
		if not in_params or line.is_empty() or line.begins_with(";"):
			continue
		var separator := line.find("=")
		if separator <= 0:
			continue
		var key := line.substr(0, separator)
		var value := line.substr(separator + 1)
		if value.length() >= 2 and value.begins_with("\"") and value.ends_with("\""):
			value = value.substr(1, value.length() - 2)
		params[key] = value
	file.close()
	return params


func _validate_materials(root: Node, asset_path: String, failures: Array[String]) -> int:
	var count := 0
	if root is MeshInstance3D:
		var mesh := (root as MeshInstance3D).mesh
		if mesh != null:
			for surface_index in range(mesh.get_surface_count()):
				var material := mesh.surface_get_material(surface_index) as BaseMaterial3D
				if material == null:
					continue
				count += 1
				if PBR_TILES.has(asset_path):
					_validate_floor_material(material, asset_path, failures)
					continue
				_expect(material.albedo_texture != null, "材质缺少公共色盘: %s" % asset_path, failures)
				if material.albedo_texture != null:
					_expect(material.albedo_texture.resource_path == SHARED_PALETTE_PATH, "材质仍指向模型私有贴图: %s -> %s" % [asset_path, material.albedo_texture.resource_path], failures)
				_expect(material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, "色盘不是无MipMap最近邻采样: %s" % asset_path, failures)
				_expect(not material.texture_repeat, "色盘不允许重复采样: %s" % asset_path, failures)
	for child in root.get_children():
		count += _validate_materials(child, asset_path, failures)
	return count


func _validate_f97_armor_materials(root: Node, path: String, failures: Array[String]) -> void:
	var parts := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		parts.push_front(root)
	var roles_seen := {}
	for part in parts:
		var mesh_instance := part as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface) as BaseMaterial3D
			var role := String(material.resource_name) if material != null else ""
			if not F97_ARMOR_PALETTE_CELLS.has(role):
				failures.append("97F装甲或环扣有非标准或遗留发光材质: %s (%s)" % [path, role])
				continue
			roles_seen[role] = true
			_expect(not material.emission_enabled and material.albedo_color.is_equal_approx(Color.WHITE),
				"97F装甲只能由公共色盘着色，不能自发光或另加底色: %s (%s)" % [path, role], failures)
			var arrays := mesh_instance.mesh.surface_get_arrays(surface)
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var cell: Vector2i = F97_ARMOR_PALETTE_CELLS[role]
			var safe_corner := Vector2(cell) * 0.1 + Vector2(0.005, 0.005)
			var safe_uv := Rect2(safe_corner, Vector2(0.09, 0.09))
			var all_in_cell := not uvs.is_empty()
			for uv in uvs:
				if not safe_uv.has_point(uv):
					all_in_cell = false
					break
			_expect(all_in_cell, "97F装甲或环扣采到错误色格: %s (%s)" % [path, role], failures)
	_expect(roles_seen.size() == F97_ARMOR_PALETTE_CELLS.size(), "97F装甲的三种表面角色不齐: %s" % path, failures)


func _validate_f97_wall_damage(glb_path: String, failures: Array[String]) -> void:
	var prefab := glb_path.replace("/components/", "/runtime/").get_basename() + ".tscn"
	var packed := load(prefab) as PackedScene
	if packed == null:
		failures.append("无法加载破损整墙场景: " + prefab)
		return
	var root := packed.instantiate() as Node3D
	if root == null:
		failures.append("破损整墙不是 Node3D: " + prefab)
		return
	var parts := root.find_children("*", "MeshInstance3D", true, false)
	_expect(root.transform.is_equal_approx(Transform3D.IDENTITY) and parts.size() == 1
		and root.find_children("*", "CollisionObject3D", true, false).is_empty(), "破损整墙应为单一、原点对齐的视觉件: " + prefab, failures)
	if parts.size() == 1:
		var visual := parts[0] as MeshInstance3D
		var bounds := visual.get_aabb()
		_expect(visual.transform.is_equal_approx(Transform3D.IDENTITY)
			and bounds.position.distance_to(Vector3(-2.5, 0, -0.15)) < 0.005
			and bounds.size.distance_to(Vector3(5, 11.9, 0.4675)) < 0.005
			and visual.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "破损整墙包络、朝向或投影错误: " + prefab, failures)
		var roles := {}
		for surface in visual.mesh.get_surface_count():
			var material := visual.get_active_material(surface) as BaseMaterial3D
			var role := String(material.resource_name) if material != null else ""
			if material == null or not F97_ARMOR_PALETTE_CELLS.has(role) or material.emission_enabled \
				or not material.albedo_color.is_equal_approx(Color.WHITE):
				failures.append("破损整墙出现非标准、黄色灯片或额外着色面: %s (%s)" % [prefab, role])
				continue
			roles[role] = true
			var arrays := visual.mesh.surface_get_arrays(surface)
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var safe := not uvs.is_empty()
			for uv in uvs:
				var cell := Vector2i((uv * 10.0).floor())
				# Original plates keep the cold-gray column; new tear faces use purple cells.
				if cell.x != 9 and cell not in [Vector2i(5, 7), Vector2i(6, 7), Vector2i(6, 8)]:
					safe = false
					break
			_expect(safe, "破损整墙未沿用母墙及破损断面的色盘格: " + prefab, failures)
		_expect(roles.size() == 3, "破损整墙的标准材质角色不齐: " + prefab, failures)
	root.free()


func _collect_glbs(path: String, result: Array[String]) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var name := directory.get_next()
	while not name.is_empty():
		if name != "." and name != "..":
			var child := path.path_join(name)
			if directory.current_is_dir():
				_collect_glbs(child, result)
			elif name.ends_with(".glb"):
				result.append(child)
		name = directory.get_next()
	directory.list_dir_end()


func _validate_no_duplicate_png(path: String, failures: Array[String]) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var name := directory.get_next()
	while not name.is_empty():
		if name != "." and name != "..":
			var child := path.path_join(name)
			if directory.current_is_dir():
				_validate_no_duplicate_png(child, failures)
			elif name.ends_with(".png") and ("色盘" in name or "palette" in name.to_lower()):
				failures.append("组件目录仍有重复色盘: %s" % child)
		name = directory.get_next()
	directory.list_dir_end()


func _expect(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)
