shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;

uniform sampler2D shared_palette : source_color, filter_nearest, repeat_disable;
uniform vec2 palette_uv = vec2(0.85, 0.35);
uniform float cue_level = 0.0;
uniform float scan_center = -2.0;

void fragment() {
	vec2 centered = abs(UV * 2.0 - 1.0);
	vec2 spread = vec2(max(centered.x - 0.68, 0.0) / 0.32, centered.y);
	float falloff = 1.0 - smoothstep(0.06, 0.98, length(spread));
	vec3 signal = texture(shared_palette, palette_uv).rgb;
	ALBEDO = signal / max(max(signal.r, signal.g), max(signal.b, 0.001));
	float lens_x = (UV.x - 0.5) * 1.78;
	float scan = 1.0 - smoothstep(0.05, 0.38, abs(lens_x - scan_center));
	float opacity = OUTPUT_IS_SRGB ? 0.26 : 0.115;
	ALPHA = opacity * falloff * falloff * (1.0 + cue_level + 0.62 * scan);
}
