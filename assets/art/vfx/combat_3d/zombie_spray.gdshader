shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform float progress = 0.0;
instance uniform float variation = 0.0;

// Local X follows the shot. Pin the left edge to the exit, keeping the fan readable from above.
void vertex() {
	vec3 axis = MODELVIEW_MATRIX[0].xyz;
	vec2 across = vec2(-axis.y, axis.x) / max(length(axis.xy), 0.0001);
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	VERTEX = center + axis * (VERTEX.x + 0.5) + vec3(across, 0.0) * VERTEX.y * length(axis);
	MODELVIEW_MATRIX = mat4(1.0);
}

// A thick leading bead pulls a tapered strand behind it, then pinches off.
float jet(vec2 p, float reach, float slope, float width, float t) {
	float head = reach * (0.20 + 0.80 * (1.0 - pow(1.0 - t, 3.5)));
	float tail = head * smoothstep(0.15, 0.80, t);
	float x = clamp(p.x, tail, head);
	float u = x / head;
	float y = slope * x + 0.024 * sin(10.0 * x + variation + slope * 5.0) * u;
	float r = width * (0.91 - 0.55 * u + 0.48 * smoothstep(0.80, 1.0, u));
	r *= (0.85 + 0.23 * sin(x * 34.0 + variation)) * (1.0 - smoothstep(0.27, 0.79, t));
	return length((p - vec2(x, y)) * vec2(0.73, 1.0)) - r;
}

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	vec2 p = vec2(UV.x, 0.5 - UV.y);
	p.y += 0.095 * t * t - 0.042 * t;
	float bend = 0.11 * sin(variation);
	float d = jet(p, 0.76, bend, 0.048, t);
	d = min(d, jet(p, 0.48 + bend, 0.38, 0.038, t));
	d = min(d, jet(p, 0.54 - bend, -0.31, 0.034, t));
	for (int i = 0; i < 12; i++) {
		float k = float(i);
		float a = fract(k * 0.618 + variation * 0.21);
		float b = fract(k * 0.417 + variation * 0.53);
		float slope = (a - 0.5) * 0.91;
		float x = (0.24 + 0.69 * b) * (0.15 + 0.85 * t * (2.0 - t));
		vec2 q = p - vec2(x, x * slope);
		q.y -= q.x * slope;
		q.x *= 0.40 + 0.53 * t;
		float radius = (0.012 + 0.019 * fract(k * 0.83)) * (1.0 - smoothstep(0.52, 1.0, t));
		d = min(d, length(q) - radius);
	}
	float aa = clamp(0.55 * fwidth(d), 0.002, 0.018);
	if (t > 0.79 && d > 0.0) { discard; }
	float body = smoothstep(-0.006, 0.018, -d);
	vec3 green = mix(vec3(0.004, 0.14, 0.022), vec3(0.033, 0.62, 0.054), body);
	float shine = smoothstep(0.012, 0.034, -d) * (1.0 - smoothstep(0.08, 0.42, t));
	ALBEDO = green + vec3(0.32, 0.66, 0.08) * shine;
	ALPHA = (1.0 - smoothstep(-aa, aa, d)) * (1.0 - smoothstep(0.60, 1.0, t));
}
