shader_type spatial;
render_mode specular_disabled;

uniform sampler2D screen_atlas : source_color, filter_linear, repeat_disable;
uniform vec4 screen_background : source_color = vec4(0.0);
uniform float signal_phase = 0.0;
uniform vec4 panel_slots_low = vec4(-1.0);
uniform vec4 panel_slots_high = vec4(-1.0);

float signal_noise(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// UV.x is an unshared, constant value on each panel. UV2 is a local atlas cell.
	int panel = clamp(int(floor(UV.x * 8.0)), 0, 7);
	int slot = int(round(panel < 4 ? panel_slots_low[panel] : panel_slots_high[panel - 4]));
	ROUGHNESS = 0.30;
	if (slot == -1) {
		ALBEDO = vec3(0.0085, 0.013, 0.018);
		EMISSION = vec3(0.0);
	} else {
		bool snow = slot == -2;
		float clock = TIME + signal_phase + float(panel) * 0.37;
		float tick = floor(clock * 15.0);
		float band = 1.0 - smoothstep(0.018, 0.056, abs(UV2.y - fract(clock * 0.69)));
		float tear = band * (signal_noise(vec2(floor(UV2.y * 26.0), tick)) - 0.5) * (snow ? 0.10 : 0.027);
		vec2 grid = vec2(4.0, 3.0);
		vec2 inset = max(vec2(0.009), grid / (2.0 * vec2(textureSize(screen_atlas, 0))));
		vec2 local_uv = clamp(UV2 + vec2(tear, 0.0), inset, 1.0 - inset);
		float grain = signal_noise(floor(UV2 * vec2(135.0, 92.0)) + vec2(tick * 2.0, tick));
		float scan = 0.93 + 0.07 * sin(UV2.y * 290.0 + clock * 5.0);
		vec3 art;
		if (snow) {
			art = mix(vec3(0.29, 0.40, 0.52), screen_background.rgb, screen_background.a * 0.28)
				* (0.18 + 0.42 * grain * grain + 0.15 * band);
		} else {
			vec2 cell = vec2(float(slot % 4), float(slot / 4));
			art = texture(screen_atlas, (cell + local_uv) / grid).rgb;
			if (screen_background.a > 0.0 && slot < 2) {
				float eye = smoothstep(0.075, 0.40, max(art.r, max(art.g, art.b)));
				float pupil = 1.0 - smoothstep(0.83, 1.05, length((local_uv - vec2(0.49, 0.513)) / vec2(0.092, 0.192)));
				float fill = screen_background.a * (1.0 - max(pupil, eye));
				float field = 0.70 + 0.30 * (1.0 - smoothstep(0.16, 0.69, length(local_uv - 0.5)));
				art = mix(art, screen_background.rgb * field + art * 0.20, fill);
			}
		}
		float gain = snow ? 0.86 : (slot == 5 && screen_background.a < 0.01 ? 2.45 : 1.50);
		vec3 signal = art * scan + vec3(0.017, 0.025, 0.035) * (0.28 + band * 0.42) * grain;
		ALBEDO = signal * 0.34 + vec3(0.013);
		EMISSION = signal * gain;
	}
}
