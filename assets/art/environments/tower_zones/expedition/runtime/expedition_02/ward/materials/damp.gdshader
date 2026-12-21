shader_type spatial;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D metallic_texture : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec2 floor_position;

void vertex() {
	floor_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float grain(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float patina(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(i), grain(i + vec2(1,0)), f.x),
		mix(grain(i + vec2(0,1)), grain(i+1.0), f.x), f.y);
}

void fragment() {
	// World-space water marks cross module edges. Tile glaze follows the atlas.
	vec2 p = floor_position * vec2(1.17, 1.39);
	float age = patina(p * .44) * .44 + patina(p*1.4) * .31 +
		patina(p * 4.2) * .16 + patina(p*19.0) * .09;
	float damp = smoothstep(.59,.68,age);
	float rim = smoothstep(.565,.592,age)*(1.0-smoothstep(.592,.61,age));
	float tile = grain(floor(UV*16.0)+floor(MODEL_MATRIX[3].xz));
	vec3 base = texture(albedo_texture, UV).rgb;
	base *= mix(vec3(.39,.53,.54),vec3(.75,.74,.67),smoothstep(.06,.29,tile));
	base *= 1.09 - .36*age - .26*rim;
	ALBEDO = base * mix(vec3(1.),vec3(.52,.48,.41),damp);
	METALLIC = .83 * texture(metallic_texture, UV).r;
	ROUGHNESS = mix(.66, .34, damp);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = .58;
}
