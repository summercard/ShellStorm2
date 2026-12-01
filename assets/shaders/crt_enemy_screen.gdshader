shader_type spatial;
render_mode specular_disabled;

uniform sampler2D screen_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float signal_phase = 0.0;
uniform vec4 screen_background : source_color = vec4(0.0);

float signal_noise(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// The eye mesh already points into the upper-left cell of the original 4x3 atlas.
	vec2 cells = vec2(4.0, 3.0);
	vec2 local_uv = UV * cells;
	float clock = TIME + signal_phase;
	float tick = floor(clock * 15.0);
	float scan = 0.93 + 0.07 * sin(local_uv.y * 290.0 + clock * 5.0);
	float band = 1.0 - smoothstep(0.018, 0.056, abs(local_uv.y - fract(clock * 0.69)));
	float tear = band * (signal_noise(vec2(floor(local_uv.y * 26.0), tick)) - 0.5) * 0.10;
	float grain = signal_noise(floor(local_uv * vec2(135.0, 92.0)) + vec2(tick * 2.0, tick));
	vec2 art_uv = clamp(local_uv + vec2(tear, 0.0), vec2(0.009), vec2(0.991));
	vec3 art = texture(screen_atlas, art_uv / cells).rgb;
	if (screen_background.a > 0.0) {
		// The four tinted eye cells share the same pupil position. Protect its dark core as well as the bright eye.
		float pupil = 1.0 - smoothstep(0.83, 1.05, length((art_uv - vec2(0.49, 0.513)) / vec2(0.092, 0.192)));
		float eye = smoothstep(0.075, 0.40, max(art.r, max(art.g, art.b)));
		float fill = screen_background.a * (1.0 - max(pupil, eye));
		float field = 0.70 + 0.30 * (1.0 - smoothstep(0.16, 0.69, length(local_uv - 0.5)));
		art = mix(art, screen_background.rgb * field + art * 0.20, fill);
	}
	vec3 signal = art * scan + vec3(0.045, 0.067, 0.094) * (0.42 + band * 0.75) * (0.38 + grain * grain);
	ALBEDO = signal * 0.35;
	EMISSION = signal * 1.65;
}
