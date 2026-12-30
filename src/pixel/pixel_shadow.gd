extends MeshInstance3D
## Ground projection of the actual cropped sprite meshes.
## Attach under a foot-anchored, camera-facing MeshInstance3D, then call setup.
## Ground receivers are flat. Depth rejects gaps, walls and other elevations.

var forced_light: Light3D
var ground_drop := 0.0
var _sprite: MeshInstance3D
var _foot: MeshInstance3D
var _shade := ShaderMaterial.new()
var _light: Light3D
var _direction := Vector2.ZERO
var _next_pick := 0
var _height := 1.0

static var _shader: Shader
static var _lights: Array[Node] = []
static var _users := 0

const PROJECTION := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;
uniform sampler2D weapon_ink : filter_nearest, repeat_disable;
uniform sampler2D ink : filter_nearest, repeat_disable;
uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 slope;
uniform float opacity = 0.56;
uniform float drop = 0.0;
uniform bool contact = false;
uniform bool has_depth = false;
varying float plane_y;
void vertex() {
    vec3 p = MODEL_MATRIX[3].xyz;
    plane_y = p.y - drop;
    vec2 right = normalize(INV_VIEW_MATRIX[0].xz);
    vec2 back = vec2(right.y, -right.x);
    if (contact) {
        p.xz += right * VERTEX.x + back * VERTEX.z;
    } else {
        // A small turn of the cross-section keeps side-lit ears and barrels legible.
        vec2 across = normalize(right - back * dot(slope, right) * clamp(dot(slope, back) * 5.0, -1.0, 1.0) * 0.42);
        if (has_depth) {
            // The new mesh runs from the near to the far edge of its footprint.
            p.xz += right * VERTEX.x - back * VERTEX.z;
        } else {
            p.xz += across * VERTEX.x;
        }
        p.xz += slope * max(0.0, VERTEX.y + drop);
    }
    p.y = plane_y + 0.023;
    VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
}
void fragment() {
    if (!contact && opacity <= 0.0) discard;
    if (!contact && (abs(UV2.y-1.)<.1 ? texture(weapon_ink,UV).a : texture(ink, UV).a) < 0.5) discard;
    float z = textureLod(depth_map, SCREEN_UV, 0.0).r;
    vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
    float receiver_y = (INV_VIEW_MATRIX * hit).y / hit.w;
    if (abs(receiver_y - plane_y) > 0.16) discard;
    // Fog over an unlit floor must not reveal actors as black footprints.
    vec3 color = textureLod(scene, SCREEN_UV, 0.0).rgb;
    float light = smoothstep(0.012, 0.065, dot(color, vec3(0.2126, 0.7152, 0.0722)));
    if (light <= 0.0) discard;
    if (contact) {
        ALBEDO = vec3(0.002, 0.004, 0.009);
        ALPHA = 0.61 * light * (1.0 - smoothstep(0.09, 0.5, length(UV - vec2(0.5))));
    } else {
        // Every overlapping piece samples the same opaque frame, so a stack
        // of hands, ears, face and body darkens a receiver exactly once.
        ALBEDO = color * (vec3(1.0) - vec3(1.0, 0.96, 0.85) * opacity * light);
        ALPHA = 1.0;
    }
}
"""

func setup(source_mesh_instance: MeshInstance3D, ink: Texture2D, width: float, height: float, footprint_depth := 0.0) -> void:
	_sprite = source_mesh_instance
	_height = maxf(height, 0.1)
	process_priority = maxi(_sprite.process_priority + 1, 98)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = _height * 1.7
	if not _shader:
		_shader = Shader.new()
		_shader.code = PROJECTION
	_shade.shader = _shader
	_shade.render_priority = -125
	_shade.set_shader_parameter("ink", ink)
	_shade.set_shader_parameter("has_depth", footprint_depth>0.)
	material_override = _shade
	_foot = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, maxf(width*.46,footprint_depth) if footprint_depth>0. else width*.60)
	_foot.mesh = plane
	_foot.cast_shadow = cast_shadow
	_foot.gi_mode = gi_mode
	_foot.extra_cull_margin = extra_cull_margin
	var soft := ShaderMaterial.new()
	soft.shader = _shader
	soft.render_priority = -124
	soft.set_shader_parameter("contact", true)
	soft.set_shader_parameter("ink", ink)
	_foot.material_override = soft
	add_child(_foot)
	_register()
	_process(0.0)

func _enter_tree() -> void:
	if is_instance_valid(_sprite):
		_register()

func _register() -> void:
	_users += 1
	var tree := get_tree()
	if _users == 1:
		_lights = tree.root.find_children("*", "Light3D", true, false)
		tree.node_added.connect(_track_light)
		tree.node_removed.connect(_forget_light)

func _exit_tree() -> void:
	if not _foot:
		return
	_users -= 1
	if _users == 0:
		var tree := get_tree()
		tree.node_added.disconnect(_track_light)
		tree.node_removed.disconnect(_forget_light)
		_lights.clear()
		_shader = null

static func _track_light(node: Node) -> void:
	if node is Light3D:
		_lights.append(node)

static func _forget_light(node: Node) -> void:
	if node is Light3D:
		_lights.erase(node)

# A projected silhouette needs light on both the sprite and the floor.
# The sky sun and avatar-only fill can be bright even in a dark room.
func _lights_ground(lamp: Light3D) -> bool:
	return (
		not (lamp is DirectionalLight3D and lamp.sky_mode == DirectionalLight3D.SKY_MODE_SKY_ONLY)
		and (lamp.light_cull_mask & GameDesignConfig.RENDER_LAYER_WORLD) != 0
		and (lamp.light_cull_mask & _sprite.layers) != 0
	)

func _pick() -> Light3D:
	var score := 0.012
	var best: Light3D
	for node in _lights:
		var lamp := node as Light3D
		if not is_instance_valid(lamp) or not lamp.is_visible_in_tree() or lamp.light_negative:
			continue
		if not _lights_ground(lamp) or lamp.get_world_3d() != get_world_3d():
			continue
		var power := lamp.light_energy
		if lamp is DirectionalLight3D:
			if lamp.global_basis.z.y < 0.03:
				continue
		else:
			var dist := lamp.global_position - global_position
			var reach: float = lamp.omni_range if lamp is OmniLight3D else (lamp as SpotLight3D).spot_range
			# Ignore the hand-held muzzle light and transient, low, small-range VFX.
			if dist.y < 0.45 or reach < 1.8 or dist.length_squared() >= reach * reach or _sprite.is_ancestor_of(lamp):
				continue
			if lamp is SpotLight3D and dist.normalized().dot(lamp.global_basis.z) < cos(deg_to_rad(lamp.spot_angle)):
				continue
			var falloff := 1.0 - dist.length_squared() / (reach * reach)
			power *= falloff * falloff / maxf(0.65, dist.length_squared())
		if lamp == _light:
			power *= 1.15
		if power > score:
			best = lamp
			score = power
	return best

func _process(delta: float) -> void:
	if not is_instance_valid(_sprite) or not is_visible_in_tree():
		return
	if mesh != _sprite.mesh:
		mesh = _sprite.mesh
		var bones := _sprite.get_node_or_null(_sprite.skeleton) as Skeleton3D
		if bones:
			skeleton = get_path_to(bones)
			skin = _sprite.skin
	layers = _sprite.layers
	_foot.layers = layers
	_shade.set_shader_parameter("drop", ground_drop)
	_foot.material_override.set_shader_parameter("drop", ground_drop)
	var frame := Engine.get_process_frames()
	if is_instance_valid(forced_light):
		_light = forced_light
		_next_pick = 0
	elif frame >= _next_pick:
		_light = _pick()
		_next_pick = frame + 10 + int(get_instance_id() % 4)
	var target := Vector2(0.43, -0.51)
	var strength := 0.0
	if is_instance_valid(_light) and _light.is_visible_in_tree() and _light.light_energy > 0.0 and _lights_ground(_light):
		var ray := -_light.global_basis.z
		if not _light is DirectionalLight3D:
			ray = global_position - _light.global_position
		target = (Vector2(ray.x, ray.z) / maxf(0.15, -ray.y)).limit_length(1.12)
		strength = .59 * smoothstep(.0,.55,_light.light_energy)
	if delta == 0.0 or is_instance_valid(forced_light):
		_direction = target
	else:
		_direction = _direction.lerp(target, 1.0 - exp(-delta * 12.0))
	_shade.set_shader_parameter("slope", _direction)
	_shade.set_shader_parameter("opacity", strength)

func set_weapon_texture(texture: Texture2D) -> void:
	_shade.set_shader_parameter("weapon_ink", texture)
