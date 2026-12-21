shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

// One ground plane. The shot travels towards local -Z. Keep the leading edge
// broken, with no closed contour that could be read as a damage radius.
instance uniform float splash_age = 0.0;

float spot(vec2 p, vec2 center, vec2 radii) {
	return length((p - center) / radii);
}

void fragment() {
	float t = splash_age;
	float wave = clamp(t * 5.2, 0.0, 1.0);
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	vec2 n = uv / max(0.001, r);
	float arc = abs(r - (0.18 + 0.75 * wave * (2.0 - wave)));
	float breaks = smoothstep(0.12, 0.52, abs(n.x * n.x - 0.6 * n.y * n.y + n.x * n.y));
	float rim = (1.0 - smoothstep(0.005, 0.048 - 0.03 * wave, arc)) * breaks * (1.0 - wave);
	float settle = smoothstep(0.02, 0.18, t);
	float fade = smoothstep(0.42, 1.1, t);
	vec2 p = uv / (0.24 + settle * 0.76 - fade * 0.38);
	float d = spot(p, vec2(0.02, 0.0), vec2(0.39, 0.31));
	d = min(d, spot(p, vec2(-0.19, -0.20), vec2(0.15, 0.22)));
	d = min(d, spot(p, vec2(0.23, -0.22), vec2(0.11, 0.26)));
	d = min(d, spot(p, vec2(-0.41, 0.09), vec2(0.15, 0.095)));
	d = min(d, spot(p, vec2(0.43, -0.28), vec2(0.07, 0.085)));
	d = min(d, spot(p, vec2(-0.33, -0.50), vec2(0.052, 0.075)));
	d = min(d, spot(p, vec2(0.21, -0.63), vec2(0.036, 0.075)));
	d = min(d, spot(p, vec2(0.26, 0.28), vec2(0.066, 0.047)));
	float pool = (1.0 - smoothstep(0.93, 1.01, d)) * (1.0 - fade) * 0.72;
	float lip = smoothstep(0.69, 0.88, d) * (1.0 - smoothstep(0.88, 1.0, d));
	vec3 goo = mix(vec3(0.034, 0.19, 0.085), vec3(0.19, 0.55, 0.16), lip);
	ALBEDO = goo;
	ROUGHNESS = 0.42;
	SPECULAR = 0.22;
	EMISSION = vec3(0.52, 0.95, 0.48) * (rim + 0.2 * lip * max(-n.y, 0.0));
	ALPHA = max(pool, rim * 0.8);
}
