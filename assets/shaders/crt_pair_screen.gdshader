shader_type spatial;
render_mode specular_disabled;

uniform sampler2D screen_atlas : source_color, filter_linear, repeat_disable;
uniform int screen_slot = 3;
uniform float signal_phase = 0.0;
uniform float signal_gain = 1.5;

float signal_noise(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	ROUGHNESS = 0.30;
	if (screen_slot == 3) {
		ALBEDO = vec3(0.0085, 0.013, 0.018);
		EMISSION = vec3(0.0);
	} else {
		// UV2 是单个图格的局部 0..1，原图集从左到右、从上到下编号。
		vec2 cell = vec2(float(screen_slot % 4), float(screen_slot / 4));
		vec2 grid = vec2(4.0, 3.0);
		vec2 atlas_px = vec2(textureSize(screen_atlas, 0));
		// Whole-pixel tiles keep the final padding row of the 256 atlas out of the signal.
		vec2 cell_px = floor(atlas_px / grid);
		float clock = TIME + signal_phase;
		float tick = floor(clock * 15.0);
		float band = 1.0 - smoothstep(0.018, 0.056, abs(UV2.y - fract(clock * 0.69)));
		float noise = signal_noise(vec2(floor(UV2.y * 26.0), tick));
		float tear = band * (noise - 0.5) * (screen_slot == 2 ? 0.10 : 0.018);
		vec2 inset = max(vec2(0.009), 0.5 / cell_px);
		vec2 local = clamp(UV2 + vec2(tear, 0.0), inset, 1.0 - inset);
		vec3 art = texture(screen_atlas, (cell + local) * cell_px / atlas_px).rgb;
		float scan = 0.93 + 0.07 * sin(UV2.y * 290.0 + clock * 5.0);
		float grain = signal_noise(floor(UV2 * vec2(135.0, 92.0)) + vec2(tick * 2.0, tick));
		vec3 signal = art * scan + vec3(0.045, 0.067, 0.094) * (0.42 + band * 0.75)
			* (0.38 + grain * grain) * (screen_slot == 2 ? 1.0 : 0.18);
		ALBEDO = signal * 0.34 + vec3(0.014);
		EMISSION = signal * signal_gain;
	}
}
