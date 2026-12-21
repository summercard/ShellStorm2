shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

instance uniform float travel = 0.0;
varying vec2 plane;

void vertex() {
	plane = VERTEX.xz * 2.0;
}

void fragment() {
	// A swept crescent with a thicker leading ridge and a split trailing wisp.
	float x = plane.x;
	float y = plane.y + (0.58 * x * x - 0.26);
	float width = (1.0 - smoothstep(0.2, 0.91, abs(x))) * (1.0 - travel);
	float lip = 1.0 - smoothstep(0.02, 0.065 + width * 0.14, abs(y));
	float wisp = 1.0 - smoothstep(0.02, 0.18 + width * 0.13, abs(y + 0.30 + 0.16 * x));
	float alpha = max(lip, wisp * smoothstep(0.28, 0.46, abs(x)) * 0.65);
	ALBEDO = mix(vec3(0.28, 0.19, 0.105), vec3(1.0, 0.83, 0.54), lip * (1.0 - travel));
	ALPHA = width * alpha * 0.81;
}
