shader_type spatial;

uniform sampler2D palette : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float metal = 0.0;
uniform float rough = 0.5;
uniform int palette_role = 0;

void fragment() {
	vec2 p = UV;
	// glTF 已翻转 Blender 的 V。保留每个色格内的原始取样偏移。
	if (palette_role == 4) {
		p = vec2(0.85, 0.35);
	} else if (p.x > 0.9) {
		if (palette_role == 2) {
			p += vec2(-0.10, (3.0 - floor(p.y * 10.0)) * 0.10);
		} else if (palette_role == 1 && p.y > 0.2 && p.y < 0.3) {
			p += vec2(-0.50, 0.10);
		} else if (palette_role == 3) {
			p.x -= 0.30;
		}
	}
	ALBEDO = texture(palette, p).rgb * base_color.rgb;
	METALLIC = metal;
	ROUGHNESS = rough;
}
