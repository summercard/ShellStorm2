shader_type spatial;

uniform sampler2D palette : source_color, filter_nearest, repeat_disable;
uniform vec4 panel_slots_low = vec4(-1.0);
uniform vec4 panel_slots_high = vec4(-1.0);

void fragment() {
	int panel = clamp(int(floor(UV.x * 8.0)), 0, 7);
	float slot = panel < 4 ? panel_slots_low[panel] : panel_slots_high[panel - 4];
	vec3 tint = texture(palette, UV2).rgb;
	ALBEDO = tint * (slot >= 0.0 ? 0.52 : 0.12);
	ROUGHNESS = 0.42;
	EMISSION = slot >= 0.0 ? COLOR.rgb * 0.95 : vec3(0.0);
}
