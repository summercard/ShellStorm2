shader_type spatial;
render_mode cull_disabled;

uniform sampler2D shared_palette : source_color, filter_nearest, repeat_disable;

void fragment() {
	// Remove only the tower wall/door amber lens swatch (top-down cell 7, 3).
	// Its housing and the cyan indicators use other surfaces or swatches.
	ivec2 cell = ivec2(floor(UV * 10.0));
	if (cell.x == 7 && cell.y == 3) {
		discard;
	}
	vec3 swatch = texture(shared_palette, UV).rgb;
	ALBEDO = swatch * 0.8;
	ROUGHNESS = 0.38;
	EMISSION = swatch * 1.5;
}
