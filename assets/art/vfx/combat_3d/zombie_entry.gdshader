shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform float seconds = 0.0;
instance uniform float variation = 0.0;

// X points back towards the shooter. Face the camera but keep the centre on the entry point.
void vertex() {
	vec3 axis = MODELVIEW_MATRIX[0].xyz;
	float size = length(axis);
	vec2 along = axis.xy / max(length(axis.xy), 0.0001);
	vec2 across = vec2(-along.y, along.x);
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	center.z += size * 0.20;
	VERTEX = center + vec3(along * VERTEX.x + across * VERTEX.y, 0.0) * size;
	MODELVIEW_MATRIX = mat4(1.0);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y);
	float t = clamp(seconds / 0.13, 0.0, 1.0);
	float hot = 1.0 - smoothstep(0.012, 0.060, seconds);
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float edge = 1.0 + 0.13 * sin(5.0 * a + variation) + 0.09 * sin(8.0 * a);
	float core = hot * (1.0 - smoothstep(0.026, 0.125, r * edge / (0.55 + 0.45 * hot)));
	float glow = hot * exp(-r * r * 67.0);

	// Five liquid flecks spread to either side and back; each thickens into a bead.
	float d = 1.0;
	for (int i = 0; i < 5; i++) {
		float k = float(i);
		float seed = variation + k * 2.4;
		float angle = (k - 2.0) * 0.81 + 0.19 * sin(seed);
		vec2 dir = vec2(cos(angle), sin(angle));
		float travel = (0.32 + 0.092 * cos(seed)) * (0.19 + 0.81 * t * (2.0 - t));
		vec2 q = p - dir * travel + vec2(0.0, 0.044 * t * t);
		float x = dot(q, dir);
		float y = dot(q, vec2(-dir.y, dir.x));
		float radius = (0.028 + 0.008 * sin(seed)) * (1.0 - smoothstep(0.48, 1.0, t));
		d = min(d, length(vec2(x * (0.36 + 0.56 * t), y)) - radius);
	}
	float aa = clamp(0.55 * fwidth(d), 0.002, 0.022);
	float drops = (1.0 - smoothstep(-aa, aa, d)) * (1.0 - smoothstep(0.62, 1.0, t));
	vec3 green = mix(vec3(0.005, 0.18, 0.026), vec3(0.06, 0.86, 0.09), smoothstep(-0.004, 0.018, -d));
	ALBEDO = green + vec3(2.7, 2.6, 2.35) * core + vec3(0.25, 0.58, 0.08) * glow;
	ALPHA = max(drops, min(1.0, core + 0.56 * glow));
}
