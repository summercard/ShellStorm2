shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D cloud : source_color, filter_linear_mipmap, repeat_disable;
instance uniform float clock = 0.0;
varying float age;
varying float variation;

void vertex() {
	age = clamp(clock - INSTANCE_CUSTOM.x, 0.0, 1.0);
	variation = INSTANCE_CUSTOM.y;
	float angle = variation * 6.28318 + (variation - 0.5) * age;
	float c = cos(angle), s = sin(angle);
	float size = (0.48 + 0.57 * age) * (0.73 + 0.56 * variation);
	// Keep the recorded center. Only the wisp expands and curls, never translates.
	vec2 offset = vec2(variation, INSTANCE_CUSTOM.z) - vec2(0.5);
	VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * (VERTEX.xy * vec2(1.0, 0.72) + offset * 0.29) * size * step(age, 0.9999);
	MODELVIEW_MATRIX = mat4(vec4(1.,0.,0.,0.), vec4(0.,1.,0.,0.), vec4(0.,0.,1.,0.), MODELVIEW_MATRIX[3]);
}

void fragment() {
	vec4 tex = texture(cloud, UV);
	float soft_edge = 1.0 - smoothstep(0.04, 0.41, length(UV - 0.5));
	vec3 ash = mix(vec3(1.0,0.78,0.54), vec3(0.54,0.54,0.53), smoothstep(0.0,0.42,age));
	ALBEDO = ash * (0.64 + tex.r * 0.68);
	ALPHA = tex.a * soft_edge * (0.15 + 0.17 * variation) * (1.0 - smoothstep(0.04, 1.0, age));
}
