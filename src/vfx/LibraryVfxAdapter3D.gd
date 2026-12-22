class_name LibraryVfxAdapter3D
extends "res://src/vfx/VfxEffectBase3D.gd"
## ShellStorm2 生命周期壳。
## 不修改素材源场景或运行脚本；枪口可单独重染播放实例的粒子色阶。

## Wrapper scale = existing call-site size × source_to_game_scale.
@export var source_to_game_scale: float = 1.0
@export var source_lifetime: float = 2.0
@export var align_forward: bool = false
@export var track_mount_rotation: bool = false
@export var mirror_second_swing: bool = false
@export var yaw_offset_degrees: float = 0.0
@export var forward_offset_per_size: float = 0.0
## Only the muzzle wrapper opts in. Its Unity emitters use RGB lifetime gradient keys.
@export var allow_shot_color: bool = false

@onready var library_effect: Node3D = $LibraryEffect
const PISTOL_LIGHT_PEAK := 8.8
const PISTOL_LIGHT_SECONDS := 0.043
@onready var _pistol_light := get_node_or_null("MuzzleLight") as OmniLight3D
@onready var _pistol_burst := get_node_or_null("PistolBurst") as MeshInstance3D
var _pistol := false
var _forward := Vector3.FORWARD
var _shot_gradients: Array[Dictionary] = []

func _enter_tree() -> void:
	# Parent enters before the library child. Configure only this instance,
	# not the source PackedScene or its shared resources.
	var child := get_node("LibraryEffect") as Node3D
	prepare_visual(child)
	if allow_shot_color and _shot_gradients.is_empty():
		_cache_shot_gradients(child)


func _cache_shot_gradients(parent: Node) -> void:
	for child in parent.get_children():
		if child.has_signal("source_event"):
			var source: Dictionary = child.get("source")
			var local_source := source.duplicate(true)
			var gradient: Dictionary = local_source.get("color_over_lifetime", {}).get("color", {}).get("gradient", {})
			var keys: Array = gradient.get("color_keys", [])
			if not keys.is_empty():
				# The library emitter holds this instance-local dictionary after prepare().
				child.set("source", local_source)
				_shot_gradients.append({"keys": keys, "original": keys.duplicate(true)})
		_cache_shot_gradients(child)


func _apply_shot_color(color: Color, use_shot_color: bool) -> void:
	for gradient in _shot_gradients:
		var keys: Array = gradient["keys"]
		var original: Array = gradient["original"]
		for index in keys.size():
			var key: Array = keys[index]
			var source_key: Array = original[index]
			var value := maxf(float(source_key[1]), maxf(float(source_key[2]), float(source_key[3])))
			key[1] = color.r * value if use_shot_color else source_key[1]
			key[2] = color.g * value if use_shot_color else source_key[2]
			key[3] = color.b * value if use_shot_color else source_key[3]


## Also used by compound effects that own their timing instead of retiring with the library clip.
static func prepare_visual(child: Node3D, keep_lights: bool = true) -> void:
	child.set("auto_play", false)
	child.hide()
	var components: Array[Dictionary] = child.get("components").duplicate(true)
	for component: Dictionary in components:
		var qualified_type := str(component.get("type", ""))
		var type_name := qualified_type.get_slice(".", qualified_type.get_slice_count(".") - 1)
		if type_name == "AudioSource" or (not keep_lights and type_name == "Light"):
			component["enabled"] = false
	child.set("components", components)


static func play_visual(child: Node3D, size: float, seed_value: int) -> void:
	child.scale = Vector3.ONE * maxf(0.00001, size)
	child.show()
	child.call("play_exact", seed_value)


static func stop_visual(child: Node3D) -> void:
	child.call("stop_exact", true)
	child.hide()

func _ready() -> void:
	lifetime = source_lifetime
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

func _on_activate(_world_pos: Vector3, color: Color, size: float, context: Dictionary) -> void:
	lifetime = source_lifetime
	if _pistol_light != null:
		_pistol = bool(context.get("pistol", false))
		_pistol_burst.visible = _pistol
		_pistol_light.visible = _pistol
		_pistol_light.light_energy = PISTOL_LIGHT_PEAK if _pistol else 0.0
		if _pistol:
			lifetime = 0.075 / GameDesignConfig.PISTOL_SHOT_TEMPO
			_pistol_light.light_cull_mask = GameDesignConfig.LIGHT_MASK_WORLD_AND_PLAYER
			_pistol_burst.position = Vector3.FORWARD * size * 0.12
			_pistol_burst.scale = Vector3.ONE * size * 1.46
			_pistol_burst.set_instance_shader_parameter(&"phase", float(context.get("shot_index", 0)) * 2.4)
			_pistol_burst.set_instance_shader_parameter(&"seconds", 0.0)
	_forward = context.get("forward", Vector3.FORWARD)
	var fit := maxf(0.00001, size * source_to_game_scale)
	var swing_sign := -1.0 if mirror_second_swing and int(context.get("combo_step", 1)) == 2 else 1.0
	library_effect.scale = Vector3(fit * swing_sign, fit, fit)
	_update_pose()
	library_effect.visible = true
	if _pistol_light != null:
		# Glow 与主发射器是兄弟节点，保留原始光晕。
		var emitter := library_effect.get_node_or_null("Source/Particle_1") as Node3D
		if emitter != null:
			emitter.visible = not _pistol
		_pistol_light.light_volumetric_fog_energy = 0.0
	library_effect.call("stop_exact", true)
	if allow_shot_color:
		_apply_shot_color(color, bool(context.get("use_shot_color", false)))
	library_effect.call("play_exact", -1)
	if _pistol:
		# 手枪只显示三束程序火星，保留素材 Glow；保留本地时钟；非手枪复借时 play_exact 自行恢复。
		library_effect.set_physics_process(false)

func _update_pose() -> void:
	var forward := follow_forward() if track_mount_rotation and has_follow_target() else _forward
	if align_forward:
		if absf(forward.normalized().dot(Vector3.UP)) > 0.999:
			forward = Vector3.FORWARD
		if forward.length_squared() < 0.0001:
			forward = Vector3.FORWARD
		global_basis = Basis.looking_at(forward) * Basis(Vector3.UP, deg_to_rad(yaw_offset_degrees))
	library_effect.position = Vector3.FORWARD * forward_offset_per_size * effect_size

func _on_tick(elapsed_time: float, _total: float) -> void:
	if _pistol:
		elapsed_time *= GameDesignConfig.PISTOL_SHOT_TEMPO
		_pistol_burst.set_instance_shader_parameter(&"seconds", elapsed_time)
		_pistol_light.light_energy = PISTOL_LIGHT_PEAK * (1.0 - smoothstep(0.0, PISTOL_LIGHT_SECONDS, elapsed_time))
		_pistol_light.visible = elapsed_time < PISTOL_LIGHT_SECONDS
	if track_mount_rotation and has_follow_target():
		_update_pose()

func _process(delta: float) -> void:
	if _active and _pistol:
		library_effect.call("advance_exact", delta * GameDesignConfig.PISTOL_SHOT_TEMPO)
	super._process(delta)
	# Both runtimes stop their own processing once authored playback ends.
	# Check after the base timeout to avoid retiring twice on the same frame.
	if _active and not _pistol and not library_effect.is_physics_processing():
		finish()

func _on_lifetime_expired() -> void:
	if _pistol_light != null:
		_pistol_light.light_energy = 0.0
		_pistol_light.hide()
		_pistol_burst.hide()
	library_effect.call("stop_exact", true)
	library_effect.visible = false
