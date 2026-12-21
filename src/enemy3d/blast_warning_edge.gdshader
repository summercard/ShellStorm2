shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

instance uniform float charge_progress = 0.0;
instance uniform float outer_size = 1.0;
varying vec2 direction;
varying float band;

void vertex() {
	// Reuse the state torus and thin it towards its actual outer edge.
	direction = normalize(VERTEX.xz);
	band = clamp((1.0 - length(VERTEX.xz) / outer_size) * 7.2, 0.0, 1.0);
	VERTEX.xz = direction * outer_size * (1.0 - band * 0.038);
}

void fragment() {
	float phase = fract(atan(direction.x, -direction.y) / TAU + 1.0);
	float remaining = 1.0 - charge_progress;
	float fuse = 1.0 - smoothstep(remaining - 0.006, remaining, phase);
	float notch = smoothstep(0.91, 0.97, fract(phase * 16.0));
	float outside = 1.0 - smoothstep(0.28, 0.49, band);
	float on = max(outside, fuse * (1.0 - notch));
	ALBEDO = mix(vec3(1.0, 0.12, 0.033), vec3(1.0, 0.71, 0.14), fuse * (1.0 - outside));
	ALPHA = mix(0.28, 0.88, on);
}
