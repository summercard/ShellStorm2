shader_type spatial;
render_mode specular_schlick_ggx;
// UV.x wraps the animal from belly to belly; UV.y measures metres from the skull.
// The scale and pigment fields move with the skin, including at the weak-point line.
uniform float exposed : hint_range(0,1);
uniform float feeding : hint_range(0,1);
uniform float wound_z;

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y)*q.z);
}
float fleck(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0),vec2(1.0),fract(p));
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
		mix(hash21(i+vec2(0,1)),hash21(i+vec2(1)),f.x),f.y);
}
void fragment() {
	float z = UV.y;
	float x = (UV.x-0.5)*12.0;
	float d = abs(x);
	float head = 1.0-smoothstep(0.25,2.0,z);
	// Broken, asymmetric bands running *along* the back with a pale lateral keel.
	vec2 p = vec2(x, z);
	float small = fleck(p*3.7);
	float drift = fleck(vec2(1.37*x,0.49*z)) + 0.18*small;
	float edge = d + 0.37*drift + 0.12*sin(z*1.91 + x);
	float stripe = 1.0-smoothstep(0.028,0.11,abs(edge-(1.52+head*0.20)));
	float saddles = smoothstep(0.45,0.64,drift+0.23*cos(3.4*d+1.75*sin(1.23*z)));
	vec3 hide = mix(vec3(.033,.051,.048),vec3(.171,.195,.141),saddles);
	hide *= 0.76 + 0.41*small;
	hide = mix(hide,vec3(.43,.347,.206),stripe*(0.47+0.44*small));
	hide = mix(hide,vec3(.38,.334,.244),smoothstep(3.10,4.35,d));
	// Overlapping scale facets. Reduce the relief at a distance to prevent shimmer.
	vec2 q = vec2(x*5.0,z*3.7);
	q.y += 0.27*abs(x) + 0.10*drift;
	vec2 cell = fract(vec2(q.x+q.y,q.x-q.y)) - .5;
	float seam = max(abs(cell.x),abs(cell.y));
	float resolved = 1.0-smoothstep(.23,.85,max(fwidth(q.x),fwidth(q.y)));
	float rim = smoothstep(.34,.5,seam)*resolved;
	float tile = hash21(floor(vec2(q.x+q.y,q.x-q.y)));
	hide *= 1.0 - rim*.55 + resolved*(tile-.5)*.34;
	vec3 n = normalize(NORMAL);
	vec3 along = normalize(dFdx(VERTEX));
	vec3 across = normalize(dFdy(VERTEX));
	float lift = (.12*dot(cell,cell)+.067*rim)*resolved;
	NORMAL = normalize(n + along*dFdx(lift) + across*dFdy(lift));
	float glow = exposed * smoothstep(32.96,33.04,z);
	float wound = feeding * (1.0-smoothstep(.2,2.65,abs(z-wound_z))) * (1.0-smoothstep(.22,1.8,d));
	ALBEDO = mix(hide,vec3(.69,.35,.038),glow*.76);
	ROUGHNESS = .32 + rim*.30 + tile*.10;
	SPECULAR = .56;
	EMISSION = hide*.09 + vec3(1.0,.51,.034)*glow*(.4+.42*stripe-.21*rim)
		+ vec3(1.0,.054,.012)*wound*(.24+rim*1.4);
}
