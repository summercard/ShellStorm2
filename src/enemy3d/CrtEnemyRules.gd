extends RefCounted
## Explicit content only; the normal random pools do not reference these IDs.

const BOOT_SECONDS := 1.5
const WAKE_RADIUS := 5.0
const WAKE_VISUALS := {
	"crt_lasher": "res://assets/art/enemies/normal_enemy_3d/crt_lasher/components/enm_crt_lasher_wake.glb",
	"crt_shooter": "res://assets/art/enemies/normal_enemy_3d/crt_shooter/components/enm_crt_shooter_wake.glb",
	"crt_orb": "res://assets/art/enemies/normal_enemy_3d/crt_orb/components/enm_crt_orb_wake.glb",
	"interferer_a": "res://assets/art/enemies/normal_enemy_3d/interferer/components/enm_interferer_a_wake.glb",
	"interferer_b": "res://assets/art/enemies/normal_enemy_3d/interferer/components/enm_interferer_b_wake.glb",
	"interferer_c": "res://assets/art/enemies/normal_enemy_3d/interferer/components/enm_interferer_c_wake.glb",
}
const PAIR_BREAK_SCENE := "res://assets/art/vfx/combat_3d/vfx_crt_lasher_break_root_top3d.tscn"
const ORB_BREAK_SCENE := "res://assets/art/vfx/combat_3d/vfx_crt_orb_break_root_top3d.tscn"
# 两只单屏怪共用六件碎块，滚屏球独立十四件（七壳七屏）；干扰者没有碎块。
const DEATH_DEBRIS := {
	"crt_lasher": PAIR_BREAK_SCENE,
	"crt_shooter": PAIR_BREAK_SCENE,
	"crt_orb": ORB_BREAK_SCENE,
}
const SUPPORT_RADIUS := 10.0
const HEIGHT_TOLERANCE := 1.5
const DISRUPT_FACTOR := 1.2
const RECRUIT_INTERVAL := 8.0
const RECRUIT_CAP := 2
const RECRUITS := ["crt_lasher", "crt_shooter"]
const REVIVE_TIME := 5.0
const REVIVE_HP_RATIO := 0.5
const RING_RADIUS := 3.0
const RING_DURATION := 3.0
const RING_COOLDOWN := 10.0
const RING_PERIOD := 1.0
const SHOOTER_SINGLE_ROUNDS := 3
const SHOOTER_ROUND_COLOR := Color(1.0, 0.87, 0.18)
# Preserve the approved visible core size without inheriting ordinary bullet tuning.
const SHOOTER_ROUND_ICON_SCALE := 0.525 * 0.70 * 2.5
const SHOOTER_SPREAD_RAD := PI / 15.0 # 12 degrees per side.
# Relative to the previous live Orb. The root also scales the existing collider.
const ORB_SIZE_MULTIPLIER := 1.20
const ORB_ROLL_STATES := ["patrol", "chase", "search", "return"]
const ORB_ROLL_MIN_SPEED := 0.35
const ORB_ROLL_SIZE_GAP := 0.01
const ORB_ROLL_MIN_VERTICAL_OVERLAP := 0.10
const ORB_ROLL_PUSH := 0.55
const ORB_ROLL_MIN_ESCAPE := 0.18
const ORB_ROLL_DAMAGE_FACTOR := 0.50
const ORB_ROLL_CONTACT_SLOP := 0.025
const ORB_ROLL_RELEASE_GAP := 0.12


# Radius, bottom, top from the actual gameplay shape rather than the mesh.
static func roll_bounds(collider: CollisionShape3D) -> Vector3:
	if not is_instance_valid(collider) or collider.disabled:
		return Vector3.ZERO
	var radius: float
	var height: float
	if collider.shape is CylinderShape3D:
		radius = (collider.shape as CylinderShape3D).radius
		height = (collider.shape as CylinderShape3D).height
	elif collider.shape is CapsuleShape3D:
		radius = (collider.shape as CapsuleShape3D).radius
		height = (collider.shape as CapsuleShape3D).height
	else:
		return Vector3.ZERO
	var basis := collider.global_basis
	var half_height := height * basis.y.length() * 0.5
	return Vector3(radius * maxf(basis.x.length(), basis.z.length()), collider.global_position.y - half_height, collider.global_position.y + half_height)
const PROFILES := {
	"interferer_a": {"name": "干扰者 A·破坏", "crt_support": "disrupt", "hp": 64, "speed": 1.65, "damage": 8, "range": 3.0, "cooldown": 10.0, "telegraph": 0.42, "recovery": 0.28, "stagger": 0.25},
	"interferer_b": {"name": "干扰者 B·招募", "crt_support": "recruit", "hp": 64, "speed": 1.65, "damage": 8, "range": 3.0, "cooldown": 10.0, "telegraph": 0.42, "recovery": 0.28, "stagger": 0.25},
	"interferer_c": {"name": "干扰者 C·加时", "crt_support": "extend_time", "hp": 64, "speed": 1.65, "damage": 8, "range": 3.0, "cooldown": 10.0, "telegraph": 0.42, "recovery": 0.28, "stagger": 0.25},
	"crt_orb": {"name": "滚屏球怪", "crt_attack": "lash", "hp": 120, "speed": 1.75, "damage": 18, "range": 2.60 * ORB_SIZE_MULTIPLIER, "cooldown": 2.0, "telegraph": 0.65, "recovery": 0.45, "stagger": 0.28},
	"crt_lasher": {"name": "甩线怪", "crt_attack": "lash", "hp": 40, "speed": 3.2, "damage": 12, "range": 1.95, "cooldown": 1.6, "telegraph": 0.5, "recovery": 0.33, "stagger": 0.25},
	"crt_shooter": {"name": "黄眼射手", "crt_attack": "shot", "hp": 43, "speed": 2.25, "damage": 10, "range": 11.0, "projectile_range": 14.0, "projectile_round_icon": true, "cooldown": 1.8, "telegraph": 0.5, "recovery": 0.33, "stagger": 0.25},
}

static func in_range(a: Vector3, b: Vector3, radius: float) -> bool:
	var offset := a - b
	return absf(offset.y) <= HEIGHT_TOLERANCE and Vector2(offset.x, offset.z).length_squared() <= radius * radius


# Presentation-only styles: bits 0-2 can coexist on a single surface.
const MARK_DISRUPT := 1
const MARK_RECRUIT := 2
const MARK_REWIND := 4
const MARK_HAZARD := 8
const MARK_PENDING_REVIVE := 16

const MARKER_ATLAS_PATH := "res://assets/art/vfx/textures/vfx_crt_support_markers.svg"
# The art stops one texel inside each 128 px tile; size the visible edge, not the quad.
const MARKER_EDGE_RATIO := 126.0 / 128.0
const _ATLAS_COLUMNS := 3
static var _marker_atlas: Texture2D
static var _marker_meshes: Dictionary[int, PlaneMesh] = {}


## Editor Autoload can parse this rules script before a fresh checkout imports the SVG.
static func marker_atlas() -> Texture2D:
	if _marker_atlas == null and ResourceLoader.exists(MARKER_ATLAS_PATH, "Texture2D"):
		_marker_atlas = load(MARKER_ATLAS_PATH) as Texture2D
	return _marker_atlas


## One horizontal textured quad per marker. No alpha blending, lights or hitboxes.
static func marker_mesh(style: int) -> PlaneMesh:
	if _marker_meshes.has(style):
		return _marker_meshes[style]
	assert((style >= 1 and style <= 7) or style == MARK_HAZARD or style == MARK_PENDING_REVIVE)
	var atlas := marker_atlas()
	if atlas == null:
		return null
	var tile := 8 if style == MARK_PENDING_REVIVE else style - 1
	var radius := RING_RADIUS if style == MARK_HAZARD else 0.90 if style == MARK_PENDING_REVIVE else 0.85
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material.texture_repeat = false
	material.albedo_texture = atlas
	material.uv1_scale = Vector3(1.0 / _ATLAS_COLUMNS, 1.0 / _ATLAS_COLUMNS, 1.0)
	material.uv1_offset = Vector3(float(tile % _ATLAS_COLUMNS), floorf(float(tile) / _ATLAS_COLUMNS), 0.0) / _ATLAS_COLUMNS
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * (radius * 2.0 / MARKER_EDGE_RATIO)
	mesh.material = material
	_marker_meshes[style] = mesh
	return mesh
