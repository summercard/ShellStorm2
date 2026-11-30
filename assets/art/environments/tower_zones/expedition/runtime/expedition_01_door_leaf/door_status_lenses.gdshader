shader_type spatial;

uniform sampler2D shared_palette : source_color, filter_nearest, repeat_disable;
uniform vec2 palette_uv = vec2(0.85, 0.35);
uniform float emission_strength = 5.0;
uniform float cue_level = 0.0;
uniform float scan_center = -2.0;

varying float lens_x;

void vertex() {
	lens_x = VERTEX.x;
}

void fragment() {
	vec3 signal = texture(shared_palette, palette_uv).rgb;
	float scan = 1.0 - smoothstep(0.05, 0.38, abs(lens_x - scan_center));
	ALBEDO = signal;
	ROUGHNESS = 0.51;
	SPECULAR = 0.12;
	// Compatibility composes this material in sRGB. Scale the gain to retain hue.
	float gain = emission_strength * (OUTPUT_IS_SRGB ? 0.38 : 1.0);
	EMISSION = signal * (gain * (1.0 + cue_level + 0.62 * scan));
}
