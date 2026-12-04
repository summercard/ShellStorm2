class_name RewardChestVisual3D
extends Node3D
## 宝箱视觉包装：GLB 内是 Skeleton3D + Skin + 骨骼动画。
## 玩法层只调用本类的剪辑/挂点接口；不再写盖子、箱体或四肢 Node3D 变换。

const PALETTE: Texture2D = preload("res://assets/art/shared/palette/设施低亮多巴胺色盘_10x10_512.png")
const SHELL := "SS2_Mimic_Shell"
const ARMOR := "SS2_Mimic_Armor"
const EMITTER := "SS2_Mimic_Emitter"
const STEEL := "SS2_Mimic_Steel"
const INNER := "SS2_Mimic_Inner"
const TEETH := "SS2_Mimic_Teeth"
const OPEN_GLOW := "SS2_Mimic_OpenGlow"
const MATERIAL_ROLES := [SHELL, ARMOR, EMITTER, STEEL, INNER, TEETH, OPEN_GLOW]

var visual_root: Node3D
var glow: MeshInstance3D
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var glow_material: StandardMaterial3D
var body_material: StandardMaterial3D
var trim_material: StandardMaterial3D

var _prepared_model: Node3D
var _role_materials: Dictionary = {}
var _legacy_body: Array[StandardMaterial3D] = []
var _legacy_trim: Array[StandardMaterial3D] = []
var _attachments: Dictionary = {}


func _ready() -> void:
	refresh_handles()


func refresh_handles() -> void:
	var model := get_node_or_null("ImportedModel") as Node3D
	# 预热或现形交接重挂同一实例时，不重建材质与挂点。
	if model == null or _prepared_model == model:
		return
	_prepared_model = model
	visual_root = model
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	animation_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	glow = model.find_child("ChestGlow", true, false) as MeshInstance3D
	_role_materials.clear()
	_legacy_body.clear()
	_legacy_trim.clear()
	_attachments.clear()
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
	if glow_material == null and glow != null:
		glow_material = glow.get_active_material(0) as StandardMaterial3D
	if glow != null:
		glow.hide()


func socket_node(bone_name: StringName) -> BoneAttachment3D:
	if _attachments.has(bone_name) and is_instance_valid(_attachments[bone_name]):
		return _attachments[bone_name] as BoneAttachment3D
	if skeleton == null or skeleton.find_bone(bone_name) < 0:
		return null
	var attachment := BoneAttachment3D.new()
	attachment.name = bone_name
	attachment.bone_name = bone_name
	skeleton.add_child(attachment)
	_attachments[bone_name] = attachment
	return attachment


## 物理帧里 seek 后直接读取当前骨姿态；BoneAttachment3D 的节点同步可能晚一帧。
func socket_world_position(socket: BoneAttachment3D) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(socket.bone_idx).origin


func lid_open_degrees() -> float:
	if skeleton == null:
		return 0.0
	var index := skeleton.find_bone(&"LidPivot")
	if index < 0:
		return 0.0
	var rest := skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
	var delta := rest.inverse() * skeleton.get_bone_pose_rotation(index)
	return rad_to_deg(wrapf(2.0 * atan2(delta.x, delta.w), -PI, PI))


func has_animation(clip: StringName) -> bool:
	return skeleton != null and animation_player != null and animation_player.has_animation(clip)


func animation_length(clip: StringName, fallback := 0.0) -> float:
	return animation_player.get_animation(clip).length if has_animation(clip) else fallback


func play_clip(clip: StringName, manual := true) -> float:
	if not has_animation(clip):
		return 0.0
	animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if manual else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	animation_player.stop(true)
	# 导入器可能省略静止轨道；切段不能沿用上一段留下的姿势。
	skeleton.reset_bone_poses()
	animation_player.play(clip)
	animation_player.advance(0.0)
	return animation_player.get_animation(clip).length


func seek_clip(clip: StringName, time: float) -> void:
	if not has_animation(clip):
		return
	if animation_player.current_animation != clip:
		play_clip(clip)
	animation_player.seek(clampf(time, 0.0, animation_length(clip)), true)


func _register_legacy_material(material: StandardMaterial3D) -> void:
	var material_name := String(material.resource_name)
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
	elif material_name.begins_with("04_") and glow_material == null:
		glow_material = material


func _get_role(material_name: String) -> String:
	for role: String in MATERIAL_ROLES:
		if material_name == role or material_name.begins_with(role + "_") or material_name.begins_with(role + "."):
			return role
	return ""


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
	_apply_glow_material(glow_material, accent.lightened(0.25), 3.2)


func set_opened_visual_state(accent: Color, glow_energy: float) -> void:
	if glow != null:
		glow.visible = true
	_apply_glow_material(glow_material, accent.lightened(0.25), glow_energy)


func set_visual_visible(enabled: bool) -> void:
	if visual_root != null:
		visual_root.visible = enabled
