class_name RewardChestVisual3D
extends Node3D
## 宝箱视觉包装只暴露节点和材质句柄，不播放导入动画；开箱仍由 TreasureChest3D 的 Tween 驱动。

const PALETTE: Texture2D = preload("res://assets/art/shared/palette/设施低亮多巴胺色盘_10x10_512.png")
const SHELL := "SS2_Mimic_Shell"
const ARMOR := "SS2_Mimic_Armor"
const EMITTER := "SS2_Mimic_Emitter"
const STEEL := "SS2_Mimic_Steel"
const INNER := "SS2_Mimic_Inner"
const TEETH := "SS2_Mimic_Teeth"
const OPEN_GLOW := "SS2_Mimic_OpenGlow"
const MATERIAL_ROLES := [SHELL, ARMOR, EMITTER, STEEL, INNER, TEETH, OPEN_GLOW]

@export var visual_root_path: NodePath = NodePath("ImportedModel/ChestVisual")
@export var lid_pivot_path: NodePath = NodePath("ImportedModel/ChestVisual/LidPivot")
@export var glow_path: NodePath = NodePath("ImportedModel/ChestVisual/ChestGlow")

var visual_root: Node3D
var lid_pivot: Node3D
var glow: MeshInstance3D
var glow_material: StandardMaterial3D
var body_material: StandardMaterial3D
var trim_material: StandardMaterial3D

var _prepared_model: Node3D
var _role_materials: Dictionary = {}
var _legacy_body: Array[StandardMaterial3D] = []
var _legacy_trim: Array[StandardMaterial3D] = []


func _ready() -> void:
	refresh_handles()


func refresh_handles() -> void:
	var model := get_node_or_null("ImportedModel") as Node3D
	if model == null:
		return
	visual_root = _resolve_handle(visual_root_path, model, "ChestVisual")
	if visual_root == null:
		visual_root = model
	lid_pivot = _resolve_handle(lid_pivot_path, model, "LidPivot")
	glow = _resolve_handle(glow_path, model, "ChestGlow") as MeshInstance3D
	# 预热实例会被重挂，保持已交给宿主 Tween 的材质引用不变。
	if _prepared_model == model:
		return
	_prepared_model = model
	if glow != null:
		glow.hide()
	_role_materials.clear()
	_legacy_body.clear()
	_legacy_trim.clear()
	body_material = null
	trim_material = null
	glow_material = null
	var legacy_copies: Dictionary = {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for index in range(mesh.mesh.get_surface_count()):
			var source := mesh.get_active_material(index) as StandardMaterial3D
			if source == null:
				continue
			var role := _get_role(String(source.resource_name))
			var material: StandardMaterial3D
			if not role.is_empty():
				material = _role_materials.get(role) as StandardMaterial3D
				if material == null:
					# 同实例的同角色表面共用一份覆写，Mesh 和导入源材质保持共享且不写入。
					material = source.duplicate() as StandardMaterial3D
					_role_materials[role] = material
			else:
				material = legacy_copies.get(source) as StandardMaterial3D
				if material == null:
					material = source.duplicate() as StandardMaterial3D
					legacy_copies[source] = material
					_register_legacy_material(material)
				if mesh == glow and glow_material == null:
					glow_material = material
			mesh.set_surface_override_material(index, material)
	if _role_materials.has(SHELL):
		body_material = _role_materials[SHELL] as StandardMaterial3D
	if _role_materials.has(EMITTER):
		trim_material = _role_materials[EMITTER] as StandardMaterial3D
	if _role_materials.has(OPEN_GLOW):
		glow_material = _role_materials[OPEN_GLOW] as StandardMaterial3D


func _register_legacy_material(material: StandardMaterial3D) -> void:
	var material_name := String(material.resource_name)
	# 仅 v001 设施色盘材质需要重新绑定贴图；未知/新材质保留导入的 RGB。
	if material_name.begins_with("01_") or material_name.begins_with("02_") or material_name.begins_with("04_"):
		material.albedo_texture = PALETTE
		material.albedo_color = Color.WHITE
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if material_name.begins_with("02_"):
		_legacy_body.append(material)
		if body_material == null:
			body_material = material
	elif material_name.begins_with("01_"):
		_legacy_trim.append(material)
		if trim_material == null:
			trim_material = material


func _get_role(material_name: String) -> String:
	for role: String in MATERIAL_ROLES:
		if material_name == role or material_name.begins_with(role + "_") or material_name.begins_with(role + "."):
			return role
	return ""


func _resolve_handle(path: NodePath, model: Node3D, target_name: String) -> Node3D:
	var handle := get_node_or_null(path) as Node3D
	return handle if handle != null else _find_named_node(model, target_name)


func _find_named_node(root: Node, target_name: String) -> Node3D:
	if root is Node3D and (root.name == target_name or root.name.begins_with(target_name + "_")):
		return root as Node3D
	for child in root.get_children():
		var found := _find_named_node(child, target_name)
		if found != null:
			return found
	return null


## 救援箱保留 body_tint / trim_tint 接口；中性零件不染，内部奖励灯与外部发光件分开写。
func apply_flat_tint(body: Color, trim: Color) -> void:
	for material in _legacy_body:
		_apply_flat_material(material, body)
	for material in _legacy_trim:
		_apply_flat_material(material, trim)
	_apply_flat_material(_role_materials.get(SHELL) as StandardMaterial3D, body)
	_apply_flat_material(_role_materials.get(ARMOR) as StandardMaterial3D, trim)
	_apply_flat_material(_role_materials.get(EMITTER) as StandardMaterial3D, trim)
	if glow_material != null:
		var glow_color := body.lightened(0.35)
		if _role_materials.has(OPEN_GLOW):
			glow_material.albedo_color = glow_color
		_apply_glow_material(glow_material, glow_color, 3.2)


func _apply_flat_material(material: StandardMaterial3D, color: Color) -> void:
	if material == null:
		return
	material.albedo_texture = null
	material.albedo_color = color
	material.emission_enabled = false


func _apply_glow_material(material: StandardMaterial3D, color: Color, energy: float) -> void:
	if material == null:
		return
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy


func set_quality_accent(accent: Color) -> void:
	for material in _legacy_trim:
		_apply_glow_material(material, accent, 0.75)
	# v002 外部发光件保持 GLB 的蓝/红金配色，宿主的 accent 只影响奖励灯。
	_apply_glow_material(glow_material, accent.lightened(0.25), 3.2)


func set_opened_visual_state(accent: Color, glow_energy: float) -> void:
	if glow != null:
		glow.visible = true
	_apply_glow_material(glow_material, accent.lightened(0.25), glow_energy)


func set_visual_visible(enabled: bool) -> void:
	if visual_root != null:
		visual_root.visible = enabled
