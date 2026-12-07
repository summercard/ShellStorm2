shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// 电子面具的「玻璃罩」反光层。
//
// 为什么是独立一层、而不是改进表情材质：
//   表情材质由 `ElectronicMaskExpression3D` 每次切换表情时整份替换，
//   开场影片还会把 `material_override` 临时换成 SubViewport 贴图。
//   把反光写进材质 ⇒ 换表情/播影片时反光一起消失。
//   所以反射做成盖在屏幕前面的第二层网格，只吃法线与视角，不碰底图。
//
// 全部程序化：不采屏幕纹理、不依赖反射探针。99F 基地那种室内暗光下，
// 真 PBR 反射会算出一片黑，端到端看起来就是「没加」。

uniform float strength : hint_range(0.0, 1.0) = 0.32;
uniform vec4 tint : source_color = vec4(0.66, 0.82, 1.0, 1.0);
uniform float fresnel_power : hint_range(1.0, 8.0) = 3.4;
uniform float fresnel_gain : hint_range(0.0, 2.0) = 0.55;
// 斜向窗光：一条宽而柔的亮带，随视角在面罩上滑动。
uniform float sheen_angle = 0.72;
uniform float sheen_width : hint_range(0.02, 0.9) = 0.26;
uniform float sheen_softness : hint_range(0.01, 0.6) = 0.22;
uniform float sheen_gain : hint_range(0.0, 2.0) = 0.72;
uniform float sheen_speed = 0.035;
// 窄高光：模拟屏幕边缘的一道硬反光。
uniform float glint_width : hint_range(0.005, 0.2) = 0.035;
uniform float glint_gain : hint_range(0.0, 2.0) = 0.55;
uniform float glint_offset : hint_range(-0.5, 0.5) = 0.34;
// 玻璃表面的细划痕与尘点，压到几乎看不见，只在近景特写里出质感。
uniform float scratch_amount : hint_range(0.0, 1.0) = 0.14;
// 沿法线外扩，避免与底图 z-fighting（米）。
uniform float overlay_offset = 0.0015;
uniform float clock = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	VERTEX += NORMAL * overlay_offset;
}

void fragment() {
	vec3 normal = normalize(NORMAL);
	float facing = clamp(abs(dot(normal, normalize(VIEW))), 0.0, 1.0);
	// 菲涅尔：正对屏幕时几乎全透，侧看时反光明显。
	float fresnel = pow(1.0 - facing, fresnel_power) * fresnel_gain;

	// 扫光坐标：把 UV 投影到 sheen_angle 方向。UV 不是 0..1 满铺时
	// 只是亮带位置偏一些，不会把整层面罩打亮。
	vec2 axis = vec2(cos(sheen_angle), sin(sheen_angle));
	float along = dot(UV - vec2(0.5), axis) + 0.5 + clock * sheen_speed;
	float band_center = 0.5;
	float band = 1.0 - smoothstep(
		sheen_width - sheen_softness,
		sheen_width,
		abs(along - band_center)
	);
	// 亮带内部再给一点渐变，读作「一整块窗玻璃」而不是一条描边。
	band *= 0.55 + 0.45 * smoothstep(0.0, sheen_width, sheen_width - abs(along - band_center));

	float glint_along = abs(along - (band_center + glint_offset));
	float glint = 1.0 - smoothstep(0.0, glint_width, glint_along);

	// 划痕：沿水平方向拉长的稀疏噪点。
	vec2 scratch_uv = vec2(UV.x * 380.0, UV.y * 22.0);
	float scratch = pow(hash21(floor(scratch_uv)), 9.0) * scratch_amount;

	vec3 glare = tint.rgb * (fresnel + band * sheen_gain + glint * glint_gain);
	glare += vec3(scratch) * (0.35 + fresnel);
	ALBEDO = glare * strength;
}
