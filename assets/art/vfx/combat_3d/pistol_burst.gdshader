shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Shared by the two pistol accents, never by the source library particles.
uniform bool muzzle = false;
instance uniform float seconds = 0.0;
instance uniform float phase = 0.0;
varying vec2 axis;

void vertex() {
	vec2 forward = -MODELVIEW_MATRIX[2].xy;
	axis = length(forward) > 0.0001 ? normalize(forward) : vec2(1., 0.);
	float size = length(MODELVIEW_MATRIX[0].xyz);
	vec4 center = MODELVIEW_MATRIX[3];
	center.z += size * (muzzle ? 0.12 : 0.22);
	MODELVIEW_MATRIX = mat4(vec4(size,0.,0.,0.), vec4(0.,size,0.,0.), vec4(0.,0.,size,0.), center);
}

float hash(float n) {
	return fract(sin(n * 127.1 + phase) * 4375.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	if (muzzle) {
		p = vec2(dot(p, axis), dot(p, vec2(-axis.y,axis.x)));
		p.x -= 0.16;
	}
	float t = clamp(seconds / (muzzle ? 0.074 : 0.098), 0., 1.);
	float hot = 1.0 - smoothstep(0.013, muzzle ? 0.041 : 0.046, seconds);
	float r = length(p);
	float theta = atan(p.y, p.x + 0.00001);
	float sector = (theta / 6.283185 + 0.5) * 23.0;
	if (muzzle) { sector = theta / 0.68 + 1.5; }
	float id = floor(sector);
	float v = hash(id);
	float lateral = abs(fract(sector) - (0.19 + 0.62 * hash(id + 40.0)));
	float flank = muzzle ? step(0.0, id) * (1.0 - step(3.0, id)) : 1.0;
	float radius = (0.25 + 0.63 * v) * (muzzle ? 0.83 : 1.0);
	float travel = 1.0 - (1.0-t) * (1.0-t);
	float tip = radius * (0.28 + travel * 0.72);
	float width = (0.047 + hash(id + 70.0) * 0.092) * (1.0 - t * 0.52);
	if (muzzle) { width *= 0.57; radius = 0.46 + 0.27 * v; tip = radius * (0.42 + travel * 0.58); }
	float ray = 1.0 - smoothstep(width * 0.15, width, lateral);
	float streak = 1.0 - smoothstep(0.0, 0.045 + 0.16 * (1.0-t) * v, abs(r - tip));
	float sparks = ray * streak * flank * (1.0 - smoothstep(0.28, 1.0, t));
	vec2 q = p * (muzzle ? vec2(0.74,1.32) : vec2(1.0));
	float d = length(q) * (1.0 + 0.09 * sin(7.0 * theta + phase) + 0.07 * sin(11.0 * theta));
	float white = 1.0 - smoothstep(0.015, 0.23, d / (0.45 + 0.55 * hot));
	float halo = exp(-d * d * 14.0);
	vec3 flash = vec3(2.8,2.5,2.1) * white + vec3(1.22,0.46,0.095) * halo;
	ALBEDO = flash * hot + mix(vec3(1.9,0.48,0.08), vec3(2.3,1.7,0.88), v) * sparks;
	ALPHA = 1.0 - smoothstep(0.88, 1.0, length(UV * 2.0 - 1.0));
}
