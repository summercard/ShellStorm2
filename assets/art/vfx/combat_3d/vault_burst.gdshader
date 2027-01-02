shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
instance uniform float burn = 0.0;
instance uniform float variation = 0.0;

// Screen-facing fire plume at the physical contact, depth tested against the room.
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0), MODEL_MATRIX[3]);
}

float hash(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float field(vec2 p) {
	vec2 base = floor(p);
	vec2 s = fract(p);
	s *= s * (3.0 - 2.0 * s);
	return mix(mix(hash(base), hash(base + vec2(1, 0)), s.x),
		mix(hash(base + vec2(0, 1)), hash(base + vec2(1, 1)), s.x), s.y);
}

void fragment() {
	float t = burn;
	vec2 p = vec2(UV.x - 0.5, 0.6 - UV.y) * 2.0;
	float radius = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	float expansion = 1.0 - exp(-14.0 * t);
	vec2 q = p - vec2(0.0, t * 0.58);
	q.x *= 1.0 + 0.3 * t;
	vec2 v = q * (5.7 - expansion * 2.1) + vec2(variation, -t * 1.9);
	float curl = field(v + vec2(field(v * 1.7), field(-v)) * 1.25);
	float noise = 0.58 * curl + 0.29 * field(v * 2.7) + 0.13 * field(v * 7.1);
	float billows = sin(7.0 * angle + variation + curl * 3.0) * 0.055;
	float boundary = (0.12 + 0.45 * expansion + billows) * (1.0 - 0.22 * t);
	float gas = boundary - length(q) + (noise - 0.5) * 0.55;
	float heat = gas * 1.62 + noise * 0.72 + 0.32 - 1.94 * t;
	vec3 ash = mix(vec3(0.028, 0.032, 0.048), vec3(0.22, 0.18, 0.17), noise);
	vec3 fire = mix(ash, vec3(1.8, 0.095, 0.006), smoothstep(0.0, 0.32, heat));
	fire = mix(fire, vec3(3.5, 1.1, 0.035), smoothstep(0.3, 0.61, heat));
	fire = mix(fire, vec3(5.0, 3.6, 1.1), smoothstep(0.61, 0.92, heat));
	float front = 0.09 + 0.83 * (1.0 - exp(-8.2 * t));
	float ring = (1.0 - smoothstep(0.0, 0.032, abs(radius - front))) * (1.0 - smoothstep(0.04, 0.29, t));
	float rays = pow(max(0.0, cos(15.0 * angle + variation + 1.2 * sin(9.0 * angle))), 14.0);
	rays *= (1.0 - smoothstep(front * 0.4, front + 0.07, radius)) * (1.0 - smoothstep(0.06, 0.33, t));
	float alpha = smoothstep(-0.07, 0.056, gas) * (1.0 - smoothstep(0.4, 1.0, t));
	float flash = ring * 0.56 + rays;
	ALBEDO = mix(fire, vec3(4.0, 1.8, 0.25), clamp(flash, 0.0, 1.0));
	ALPHA = clamp(alpha + flash, 0.0, 1.0);
}
