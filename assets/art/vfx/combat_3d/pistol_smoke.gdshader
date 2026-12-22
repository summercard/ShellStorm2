shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D cloud : source_color, filter_linear_mipmap, repeat_disable;
instance uniform float clock = 0.0;
varying float age;
varying float seed;
varying float distance_m;
varying float span_m;

void vertex() {
	// One quad per shot. Retain both endpoints (including depth); only the transverse axis faces the camera.
	vec3 axis = MODELVIEW_MATRIX[0].xyz;
	vec2 across = vec2(-axis.y, axis.x) / max(length(axis.xy), 0.0001);
	span_m = length(axis);
	distance_m = UV.x * span_m;
	seed = INSTANCE_CUSTOM.z;
	float end_age = clock - INSTANCE_CUSTOM.x;
	age = end_age;
	vec3 offset = axis * VERTEX.x + vec3(across, 0.0) * VERTEX.y * 0.52;
	VERTEX = MODELVIEW_MATRIX[3].xyz + offset * (1.0 - step(1.0, end_age));
	MODELVIEW_MATRIX = mat4(1.0);
}

void fragment() {
	float t = clamp(age, 0.0, 1.0);
	// Coordinates are metres from the frozen muzzle, not percentages of the growing strip.
	float x = distance_m;
	float phase = seed * 6.283185;
	float curl = sin(x * 2.7 + phase) + 0.43 * sin(x * 5.3 - phase);
	float y = (UV.y - 0.5) * 2.0 + curl * (0.035 + 0.13 * t);
	vec2 grain_uv = vec2(0.49 + 0.28 * sin(x * 1.36 + phase), 0.52 + y * 0.32);
	vec4 dust = texture(cloud, grain_uv);
	float width = (0.19 + 0.49 * t) * (0.95 + 0.16 * curl);
	float profile = 1.0 - smoothstep(0.0, width, abs(y));
	float tips = smoothstep(0.0, min(0.52, span_m * 0.36), x)
		* smoothstep(0.0, min(0.34, span_m * 0.36), span_m - x);
	ALBEDO = mix(vec3(0.89, 0.78, 0.65), vec3(0.56, 0.59, 0.62), smoothstep(0.0, 0.36, t));
	ALPHA = 0.55 * profile * tips * (0.16 + dust.r * dust.a * 0.26) * (1.0 - smoothstep(0.0, 1.0, t));
}
