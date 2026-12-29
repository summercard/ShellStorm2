class_name PlayerAvatar3D
extends Node3D
## Logical rig used by gameplay. The visible mesh has a separate camera-facing basis.
const Actor := preload("res://src/pixel/actor.gd")
const RELOAD_RING_THICKNESS_RATIO := 0.2226
const BUNNY_LINEAR_SCALE := 1.5 / 2.475
const DEFAULT_CUSTOMIZATION := {
	"body": "bunny_white",
	"head": "bunny_white",
	"hand": "bunny_white",
	"feet": "bunny_white",
	"hat": "bunny_ears",
	"glasses": "electronic_mask",
}
const CHIBI_ANIME_HEAD_VARIANT := "chibi_anime"
const BUNNY_EARS_HAT_VARIANT := "bunny_ears"
const ELECTRONIC_MASK_VARIANT := "electronic_mask"
## 朝向平滑速率（1/s）。常规 16；剧本步行提到 26，见 `_update_orientation`。
const ORIENTATION_RATE := 16.0
const NARRATIVE_ORIENTATION_RATE := 26.0
const CUSTOMIZATION_OPTIONS := {
	"body": ["bunny_white", "cat_orange", "suit_olive", "suit_sand", "suit_cobalt", "suit_green"],
	"head": ["bunny_white", "cat_orange", "sensor_olive", "visor_cyan", "plated_amber", CHIBI_ANIME_HEAD_VARIANT],
	"hand": ["bunny_white", "cat_orange", "grip_olive", "safety_orange", "gauntlet_teal"],
	"feet": ["bunny_white", "cat_orange", "boot_sand", "boot_cobalt", "boot_teal"],
	"hat": [BUNNY_EARS_HAT_VARIANT, "none", "field_cap", "hard_hat", "sealed_hood"],
	"glasses": [ELECTRONIC_MASK_VARIANT, "none", "mono_lens", "dual_goggles", "wide_visor"],
}
const BODY_COLORS := {
	"bunny_white": Color.WHITE,
	"cat_orange": Color(0.96, 0.48, 0.10),
	"suit_olive": Color(0.46, 0.49, 0.31),
	"suit_sand": Color(0.66, 0.50, 0.30),
	"suit_cobalt": Color(0.20, 0.42, 0.56),
	## 苔绿作业服。99F 基地 NPC「绿苔」的皮肤色源就是这一档 —— NPC 不另存色值，
	## 转调 `AvatarCustomizationCatalog.get_variant_color("suit_green")`。
	## 玩家在衣柜里选它，拿到的绿与 NPC 身上完全相同。
	"suit_green": Color(0.16, 0.68, 0.30),
}
const HEAD_COLORS := {
	"bunny_white": Color.WHITE,
	"cat_orange": Color(1.0, 0.56, 0.12),
	"sensor_olive": Color(0.56, 0.56, 0.30),
	"visor_cyan": Color(0.22, 0.52, 0.56),
	"plated_amber": Color(0.62, 0.39, 0.16),
}
const HAND_COLORS := {
	"bunny_white": Color.WHITE,
	"cat_orange": Color(0.93, 0.40, 0.07),
	"grip_olive": Color(0.56, 0.51, 0.27),
	"safety_orange": Color(0.78, 0.29, 0.09),
	"gauntlet_teal": Color(0.10, 0.52, 0.50),
}
const FEET_COLORS := {
	"bunny_white": Color.WHITE,
	"cat_orange": Color(0.88, 0.35, 0.055),
	"boot_sand": Color(0.54, 0.36, 0.19),
	"boot_cobalt": Color(0.13, 0.30, 0.44),
	"boot_teal": Color(0.07, 0.39, 0.38),
}

@onready var visual_root: Node3D = $VisualRoot
@onready var body: Node3D = $VisualRoot/Body
@onready var head: Node3D = $VisualRoot/Head
@onready var weapon_socket: Marker3D = $VisualRoot/WeaponSocket
@onready var backpack_socket: Marker3D = $VisualRoot/Body/BackpackSocket
@onready var stowed_weapon_socket_primary: Marker3D = $VisualRoot/Primary
@onready var stowed_weapon_socket_secondary: Marker3D = $VisualRoot/Secondary
@onready var lower_body_socket: Marker3D = $VisualRoot/LowerBody
var pixel: Actor
var _player: Player3D
var _customization := DEFAULT_CUSTOMIZATION.duplicate()
var _state := "idle"
var _pose := ""
var _phase := 0.0
var _frozen := false
var _pose_time := 0.0

func _ready() -> void:
	_player = get_parent() as Player3D
	pixel = Actor.new()
	pixel.name = "PixelBody"
	pixel.actor = _player if _player else visual_root
	pixel.preview = _player == null
	pixel.show_shadow = not pixel.preview
	pixel.face = 2
	pixel.scale = Vector3.ONE / Player3D.DEFAULT_BASE_SIZE_MULTIPLIER
	_apply_customization()
	add_child(pixel)
	if pixel.preview:
		pixel.layers = 1
		pixel.face = 2
		pixel._process(0)

func _process(delta: float) -> void:
	if not _player:
		return
	_state = _player.get_presentation_state()
	if _pose != "seated":
		visual_root.rotation.y = _player.aim_yaw
	_pose_time += delta
	if not _pose.is_empty() and not _frozen:
		_phase = fmod(_phase + delta, 1.0)
	var tilt := 0.0
	var drop := 0.0
	var squash := 1.0
	if _state == "dead":
		tilt = -1.46 * smoothstep(0.0, .72, _player._death_animation_progress)
		drop = .08
	elif _pose == "dead":
		tilt = -1.43 * _phase
		drop = .08 * _phase
	elif _pose in ["prone","lying","sleep","lying_down","knocked_down"]:
		tilt = -1.43
		drop = .08
	elif _pose == "seated":
		squash = .80
	elif not _pose.is_empty():
		squash = .88+.12*cos(_phase*TAU)
	elif _state == "dashing":
		tilt = -.22 * signf(_player.aim_direction.dot(pixel.global_basis.x))
		squash = .86
	pixel.lean = tilt
	pixel.position.y = drop
	pixel.compression = squash
	body.position.y = .52 + (.024 * sin(pixel.stride * TAU / .24) if pixel.run>.1 else 0.0)
	head.position.y = body.position.y + .4

func get_stowed_weapon_socket(index: int) -> Marker3D:
	return stowed_weapon_socket_primary if index == 0 else stowed_weapon_socket_secondary

func get_backpack_socket() -> Marker3D:
	return backpack_socket

func get_lower_body_socket() -> Marker3D:
	return lower_body_socket

func get_visual_muzzle_socket() -> Marker3D:
	return pixel.flash_socket if pixel else weapon_socket

func set_narrative_pose(clip: String, phase: float, frozen := true) -> void:
	_pose = clip
	_phase = phase
	_frozen = frozen
	if pixel:
		pixel.pose = clip

func clear_narrative_pose() -> void:
	set_narrative_pose("",0.0,false)

func has_narrative_pose() -> bool:
	return not _pose.is_empty()

func get_narrative_pose_snapshot() -> Dictionary:
	return {"active":has_narrative_pose(),"clip":_pose,"phase":_phase,"frozen":_frozen}

func get_component_snapshot() -> Dictionary:
	return {"assembly_version":"pixel16","animation_driver":"pixel16","state":_state,
		"face":pixel.face,"visual_yaw":visual_root.rotation.y,"customization":get_customization(),
		"weapon_socket_position":weapon_socket.position,"pose":get_narrative_pose_snapshot()}

static func has_customization_variant(slot_id: String, variant_id: String) -> bool:
	return slot_id in CUSTOMIZATION_OPTIONS and variant_id in (CUSTOMIZATION_OPTIONS[slot_id] as Array)

func set_customization(loadout: Dictionary) -> void:
	for slot in DEFAULT_CUSTOMIZATION:
		if has_customization_variant(slot,str(loadout.get(slot,""))):
			_customization[slot] = loadout[slot]
	if pixel:
		_apply_customization()

func get_customization() -> Dictionary:
	return _customization.duplicate()

func _apply_customization() -> void:
	var head_color: Color = HEAD_COLORS.get(_customization.head,Color("ffcbbb"))
	var hands: Color = HAND_COLORS[_customization.hand]
	var boots: Color = FEET_COLORS[_customization.feet]
	pixel.tint = {"Suit":BODY_COLORS[_customization.body],"Boot1":boots,"Boot2":boots,
		"PawGrip":hands,"PawSupport":hands,"Head":head_color,"Ear1":head_color,"Ear2":head_color}
	pixel.hat = _customization.hat
	pixel.glasses = _customization.glasses
	pixel.ears = _customization.hat == "bunny_ears"
	pixel.previous.clear()
