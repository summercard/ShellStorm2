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
# Three authored break sequences. The six-screen support units collapse in place instead.
const DEATH_DEBRIS := {
	"crt_lasher": "res://assets/art/enemies/normal_enemy_3d/crt_lasher/components/enm_crt_lasher_death.glb",
	"crt_shooter": "res://assets/art/enemies/normal_enemy_3d/crt_shooter/components/enm_crt_shooter_death.glb",
	"crt_orb": "res://assets/art/enemies/normal_enemy_3d/crt_orb/components/enm_crt_orb_death.glb",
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
const PROFILES := {
	"interferer_a": {"name": "干扰者 A·破坏", "crt_support": "disrupt", "hp": 64, "speed": 1.65, "damage": 8, "range": 3.0, "cooldown": 10.0, "telegraph": 0.42, "recovery": 0.28, "stagger": 0.25},
	"interferer_b": {"name": "干扰者 B·招募", "crt_support": "recruit", "hp": 64, "speed": 1.65, "damage": 8, "range": 3.0, "cooldown": 10.0, "telegraph": 0.42, "recovery": 0.28, "stagger": 0.25},
	"interferer_c": {"name": "干扰者 C·加时", "crt_support": "extend_time", "hp": 64, "speed": 1.65, "damage": 8, "range": 3.0, "cooldown": 10.0, "telegraph": 0.42, "recovery": 0.28, "stagger": 0.25},
	"crt_orb": {"name": "滚屏球怪", "crt_attack": "lash", "hp": 120, "speed": 1.75, "damage": 18, "range": 2.6, "cooldown": 2.0, "telegraph": 0.65, "recovery": 0.45, "stagger": 0.28},
	"crt_lasher": {"name": "甩线怪", "crt_attack": "lash", "hp": 40, "speed": 3.2, "damage": 12, "range": 1.95, "cooldown": 1.6, "telegraph": 0.5, "recovery": 0.33, "stagger": 0.25},
	"crt_shooter": {"name": "黄眼射手", "crt_attack": "shot", "hp": 43, "speed": 2.25, "damage": 10, "range": 8.8, "cooldown": 1.8, "telegraph": 0.5, "recovery": 0.33, "stagger": 0.25},
}

static func in_range(a: Vector3, b: Vector3, radius: float) -> bool:
	var offset := a - b
	return absf(offset.y) <= HEIGHT_TOLERANCE and Vector2(offset.x, offset.z).length_squared() <= radius * radius


static var _markers: Dictionary = {}

## Lightweight interim gameplay indicators. No timers, lights or hitboxes belong here.
static func marker(key: String, radius: float, tint: Color) -> MeshInstance3D:
	if not _markers.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = radius - 0.045
		mesh.outer_radius = radius + 0.045
		mesh.rings = 32
		mesh.ring_segments = 6
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = tint
		mesh.material = material
		_markers[key] = mesh
	var visual := MeshInstance3D.new()
	visual.mesh = _markers[key] as Mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visual
