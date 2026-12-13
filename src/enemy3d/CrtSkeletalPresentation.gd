extends RefCounted
## 四族 CRT 的骨骼表现。状态、时钟、伤害和回收仍由 Enemy3D 提供。

const SCREEN_SHADER := preload("res://assets/shaders/crt_pair_screen.gdshader")
const PALETTE_SHADER := preload("res://assets/shaders/crt_pair_break_palette.gdshader")
const MULTI_SIGNAL := preload("res://assets/shaders/crt_multiscreen_signal.gdshader")
const MULTI_INDICATOR := preload("res://assets/shaders/crt_multiscreen_indicator.gdshader")
const MULTI_BACKGROUNDS := {
	"interferer_a": Color(0.71, 0.075, 0.13),
	"interferer_b": Color(0.055, 0.50, 0.16),
	"interferer_c": Color(0.075, 0.34, 0.77),
}
const SUPPORT_CARDS := [5, 2, 3, 4, 6, 7]
const SUPPORT_BOOT := [9, 11, 14, 17, 21, 25]
const ORB_BOOT := [9, 12, 16, 17, 21, 24, 28]
const FPS := 24.0
const BREAK_CLIP := &"break"
const UNPOWERED_SECONDS := 0.95
const UNPOWERED_BLEND := 0.12
const ATTACK_RELEASE := 12.0 / 20.0
const LED_ENERGY := 1.55
const PUPIL_NAME := "CRT_Shooter_Pupil"
const SCREEN_KEYS := {
	&"crt_off": [[0, 3]],
	&"crt_boot": [[0, 3], [6, 2], [11, 3], [12, 2], [17, 1], [20, 0]],
	&"crt_idle": [[0, 0], [31, 1], [34, 0]],
	&"crt_move": [[0, 0]],
	&"crt_attack": [[0, 0], [8, 1], [10, 0]],
	&"crt_hurt": [[0, 0], [1, 2], [4, 1], [5, 0]],
	&"crt_death": [[0, 2], [2, 3]],
	&"crt_death_unpowered": [[0, 3]],
}
const SHOT_SCREEN_KEYS := [[0, 0], [6, 4], [12, 5], [14, 0]]
const SHOT_GAIN_KEYS := [[6.0, 1.72], [10.0, 2.22], [11.75, 2.46], [12.0, 3.32], [13.0, 2.35], [14.0, 1.50]]

var skeleton: Skeleton3D
var screen_slot := 3
var death_clip: StringName = &""
var break_attempted := false
var break_player: AnimationPlayer
var _shooter := false
var _orb := false
var _panel_count := 1
var _panel_slots_low := Vector4(-1.0, -1.0, -1.0, -1.0)
var _panel_slots_high := Vector4(-1.0, -1.0, -1.0, -1.0)
var _panel_materials: Array[ShaderMaterial] = []
var _screens: Array[ShaderMaterial] = []
var _leds: Array[BaseMaterial3D] = []
var _leds_on := false
var _lamp_state_set := false
var _pupil: Node3D
var _starting_pose: Array[Transform3D] = []


func setup(visual: Node3D, player: AnimationPlayer, kind: String) -> bool:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		return false
	skeleton = rigs[0] as Skeleton3D
	_shooter = kind == "crt_shooter"
	_orb = kind == "crt_orb"
	_panel_count = 7 if _orb else 6 if MULTI_BACKGROUNDS.has(kind) else 1
	var bones := 23 if _orb else 73 if _panel_count == 6 else 32
	if skeleton.get_bone_count() != bones or skeleton.find_bone("Root") < 0 \
			or skeleton.find_bone("Chassis" if _panel_count == 6 else "Body") < 0:
		return false
	for clip: StringName in SCREEN_KEYS:
		if not player.has_animation(clip) or player.get_animation(clip).length <= 0.0:
			return false
	var meshes := visual.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return false
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null or mesh.skin == null or mesh.skin.get_bind_count() == 0 \
				or mesh.get_node_or_null(mesh.skeleton) != skeleton:
			return false
	if _panel_count > 1:
		return _setup_multiscreen(visual, meshes, kind)
	_pupil = visual.find_child(PUPIL_NAME, true, false) as Node3D if _shooter else null
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			if mesh.name.contains("_Eye") and source.albedo_texture != null \
					and mesh.mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_TEX_UV2:
				var screen := ShaderMaterial.new()
				screen.shader = SCREEN_SHADER
				screen.set_shader_parameter(&"screen_atlas", source.albedo_texture)
				screen.set_shader_parameter(&"screen_slot", 3)
				screen.set_shader_parameter(&"signal_gain", 0.0)
				screen.set_shader_parameter(&"signal_phase", float(visual.get_instance_id() % 19) * 0.11)
				mesh.set_surface_override_material(surface, screen)
				_screens.append(screen)
			elif mesh.name.ends_with("_LED") or source.resource_name == "CRT_Palette_Indicator" \
					or source.resource_name.contains("_04_") or source.resource_name.contains("_status_"):
				var led := source.duplicate() as BaseMaterial3D
				led.emission = Color(1.0, 0.72, 0.13) if _shooter else Color(1.0, 0.43, 0.09)
				# 同一份灯材质贯穿断电、启动和受击。只改亮度，避免折返反复编译自发光变体。
				led.emission_enabled = true
				led.emission_energy_multiplier = 0.0
				mesh.set_surface_override_material(surface, led)
				_leds.append(led)
	return not _screens.is_empty()


func _setup_multiscreen(visual: Node3D, meshes: Array[Node], kind: String) -> bool:
	var eye_surfaces := 0
	var indicator_surfaces := 0
	for mesh: MeshInstance3D in meshes:
		var eye := mesh.name.ends_with("_Eye")
		if not eye and not mesh.name.ends_with("_LED"):
			continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if source == null or source.albedo_texture == null:
				return false
			var format: int = mesh.mesh.surface_get_format(surface)
			if (format & Mesh.ARRAY_FORMAT_TEX_UV) == 0 or (format & Mesh.ARRAY_FORMAT_TEX_UV2) == 0:
				return false
			var material := ShaderMaterial.new()
			if eye:
				material.shader = MULTI_SIGNAL
				material.set_shader_parameter(&"screen_atlas", source.albedo_texture)
				material.set_shader_parameter(&"screen_background", MULTI_BACKGROUNDS.get(kind, Color.TRANSPARENT))
				material.set_shader_parameter(&"signal_phase", float(visual.get_instance_id() % 19) * 0.11)
				eye_surfaces += 1
			else:
				if not (format & Mesh.ARRAY_FORMAT_COLOR):
					return false
				material.shader = MULTI_INDICATOR
				material.set_shader_parameter(&"palette", source.albedo_texture)
				indicator_surfaces += 1
			material.set_shader_parameter(&"panel_slots_low", _panel_slots_low)
			material.set_shader_parameter(&"panel_slots_high", _panel_slots_high)
			mesh.set_surface_override_material(surface, material)
			_panel_materials.append(material)
	return eye_surfaces == (3 if _orb else 1) and indicator_surfaces == 1


## These are material-only cues sampled in the authored 24 fps time space.
## One grouped mesh retains per-panel slots through its constant UV.x panel ID.
func _panel_slot_at(panel: int, clip: StringName, frame: int) -> int:
	match clip:
		&"crt_off", &"crt_death_unpowered":
			return -1
		&"crt_boot":
			var on: int = (ORB_BOOT if _orb else SUPPORT_BOOT)[panel]
			return -1 if frame < on else -2 if frame < on + 4 else 1 if frame == on + 4 else 0
		&"crt_idle":
			var blink := 9 + (panel * 9) % (35 if _orb else 59)
			return 1 if frame >= blink and frame < blink + 2 else 0
		&"crt_attack":
			if _orb:
				return 4 if panel == 0 and frame >= 8 and frame < 14 else 5 if panel == 0 and frame >= 14 and frame <= 16 else 0
			if frame < 4 or frame >= 34:
				return 0
			return -2 if frame < 10 or frame >= 29 + panel % 3 else SUPPORT_CARDS[panel]
		&"crt_hurt":
			return (2 if _orb else -2) if frame >= 1 + panel % 2 and frame <= 3 + panel % 3 else 0
		&"crt_death":
			return (2 if _orb else -2) if frame < (3 + panel % 3 if _orb else 4 + panel % 4) else -1
	return 0


func _sample_multiscreen(clip: StringName, frame: int) -> void:
	var low := Vector4(-1.0, -1.0, -1.0, -1.0)
	var high := low
	for panel in _panel_count:
		var slot := _panel_slot_at(panel, clip, frame)
		if panel < 4:
			low[panel] = slot
		else:
			high[panel - 4] = slot
	if low == _panel_slots_low and high == _panel_slots_high:
		return
	_panel_slots_low = low
	_panel_slots_high = high
	for material in _panel_materials:
		material.set_shader_parameter(&"panel_slots_low", low)
		material.set_shader_parameter(&"panel_slots_high", high)


func sample_screen(clip: StringName, seconds: float) -> void:
	# 偏移为各剪辑的 24 fps 本地帧。离散采样，不在两个图格之间插值。
	var frame := seconds * FPS + 0.00001
	if _panel_count > 1:
		_sample_multiscreen(clip, int(floor(frame)))
		return
	var keys: Array = SHOT_SCREEN_KEYS if _shooter and clip == &"crt_attack" else SCREEN_KEYS[clip]
	var slot := 0
	for key: Array in keys:
		if frame < float(key[0]):
			break
		slot = int(key[1])
	var gain := 0.0 if slot == 3 else 0.72 if slot == 2 else 1.50
	if slot >= 4:
		for i in range(1, SHOT_GAIN_KEYS.size()):
			var a: Array = SHOT_GAIN_KEYS[i - 1]
			var b: Array = SHOT_GAIN_KEYS[i]
			if frame <= float(b[0]):
				gain = lerpf(float(a[1]), float(b[1]), inverse_lerp(float(a[0]), float(b[0]), frame))
				break
		for screen: ShaderMaterial in _screens:
			screen.set_shader_parameter(&"signal_gain", gain)
	elif slot != screen_slot:
		for screen: ShaderMaterial in _screens:
			screen.set_shader_parameter(&"signal_gain", gain)
	if slot != screen_slot:
		for screen: ShaderMaterial in _screens:
			screen.set_shader_parameter(&"screen_slot", slot)
		screen_slot = slot
	var leds_on := slot < 2 or (_shooter and slot >= 4)
	if not _lamp_state_set or leds_on != _leds_on:
		for led: BaseMaterial3D in _leds:
			led.emission_energy_multiplier = LED_ENERGY if leds_on else 0.0
		_leds_on = leds_on
		_lamp_state_set = true


func muzzle_world() -> Variant:
	if not is_instance_valid(_pupil) or not _pupil.is_inside_tree() or death_clip != &"":
		return null
	# 物理出手可能早于引擎帧末的 BoneAttachment3D 更新；同帧读当前骨矩阵。
	var socket := _pupil.get_parent() as BoneAttachment3D
	if socket != null and socket.get_parent() == skeleton and socket.bone_idx >= 0:
		return skeleton.global_transform * skeleton.get_bone_global_pose(socket.bone_idx) * _pupil.position
	return _pupil.global_position


func begin_death(powered: bool) -> void:
	death_clip = &"crt_death" if powered else &"crt_death_unpowered"
	# The new multi-panel clips may be entered from a rolled, casting or partially
	# assembled pose. Blend from that pose; do not snap to the authored first pose.
	if not powered or _panel_count > 1:
		for bone in skeleton.get_bone_count():
			_starting_pose.append(skeleton.get_bone_pose(bone))


func death_duration() -> float:
	if death_clip == &"crt_death_unpowered" or _panel_count == 6:
		return UNPOWERED_SECONDS
	return 43.0 / FPS if _orb else 1.5


func break_cue() -> float:
	if death_clip != &"crt_death" or _panel_count == 6:
		return -1.0
	return (10.0 if _orb else 5.0) / FPS


func needs_death_blend(seconds: float) -> bool:
	return not _starting_pose.is_empty() and seconds < UNPOWERED_BLEND


func blend_death_pose(seconds: float) -> void:
	if _starting_pose.is_empty():
		return
	var weight := smoothstep(0.0, UNPOWERED_BLEND, seconds)
	if weight >= 1.0:
		_starting_pose.clear()
		return
	for bone in _starting_pose.size():
		var pose := _starting_pose[bone].interpolate_with(skeleton.get_bone_pose(bone), weight)
		skeleton.set_bone_pose_position(bone, pose.origin)
		skeleton.set_bone_pose_rotation(bone, pose.basis.get_rotation_quaternion())
		skeleton.set_bone_pose_scale(bone, pose.basis.get_scale())


func start_break(scene: PackedScene, visual: Node3D) -> void:
	if break_attempted or break_cue() < 0.0:
		return
	break_attempted = true
	if scene == null:
		return
	var instance := scene.instantiate()
	var debris := instance as Node3D
	if debris == null:
		if instance != null:
			instance.free()
		return
	var player := debris.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var shards := debris.find_children("*", "MeshInstance3D", true, false)
	if player == null or not player.has_animation(BREAK_CLIP) or shards.size() != (14 if _orb else 6) \
			or not debris.find_children("*", "Skeleton3D", true, false).is_empty() \
			or not debris.find_children("*", "CollisionObject3D", true, false).is_empty():
		debris.free()
		return
	var clip := player.get_animation(BREAK_CLIP)
	if absf(clip.length - (death_duration() - break_cue())) > 0.02 or clip.get_track_count() == 0:
		debris.free()
		return
	var animation_root := player.get_node_or_null(player.root_node)
	if animation_root == null:
		debris.free()
		return
	# 数量和时长都对，仍需逐块核对是否有可解析的变换轨道。
	var animated: Dictionary = {}
	for i in clip.get_track_count():
		if clip.track_get_type(i) not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var path := NodePath(clip.track_get_path(i).get_concatenated_names())
		var target := animation_root.get_node_or_null(path)
		if target in shards and clip.track_get_key_count(i) > 0:
			animated[target] = true
	if animated.size() != shards.size():
		debris.free()
		return
	if _shooter:
		_apply_shooter_palette(shards)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	debris.hide()
	debris.transform = visual.transform
	visual.get_parent().add_child(debris)
	player.play(BREAK_CLIP)
	player.advance(0.0)
	player.seek(0.0, true, true)
	break_player = player
	visual.hide()
	debris.show()


func sample_break(seconds: float) -> void:
	if is_instance_valid(break_player):
		break_player.seek(clampf(seconds, 0.0, break_player.get_animation(BREAK_CLIP).length), true, true)


func _apply_shooter_palette(shards: Array[Node]) -> void:
	var variants: Dictionary[Material, ShaderMaterial] = {}
	for shard: MeshInstance3D in shards:
		# 源变体只换四块大壳的色盘，不换黑玻璃缺角或游离断线。
		if shard.mesh == null or shard.name in [&"Fragment_05", &"Fragment_06"]:
			continue
		for surface in shard.mesh.get_surface_count():
			var source := shard.get_active_material(surface) as BaseMaterial3D
			if source == null or source.albedo_texture == null:
				continue
			if not variants.has(source):
				var role := ["", "CRT_Palette_Metal", "CRT_Palette_Enamel", "CRT_Palette_Trim", "CRT_Palette_Indicator"].find(source.resource_name)
				if role < 0:
					continue
				if role == 0:
					continue
				var material := ShaderMaterial.new()
				material.shader = PALETTE_SHADER
				material.set_shader_parameter(&"palette", source.albedo_texture)
				material.set_shader_parameter(&"base_color", source.albedo_color)
				material.set_shader_parameter(&"metal", source.metallic)
				material.set_shader_parameter(&"rough", source.roughness)
				material.set_shader_parameter(&"palette_role", role)
				variants[source] = material
			shard.set_surface_override_material(surface, variants[source])
