shader_type spatial;
// UV = AtlasUV. Only the equipment half of the master is shipped. UV2 retains PaletteUV.
uniform sampler2D surface_color : source_color, filter_linear, repeat_disable;
uniform sampler2D surface_normal : hint_normal, filter_linear, repeat_disable;
uniform sampler2D surface_orm : filter_linear, repeat_disable;
uniform float glow = 0.0;
void fragment() {
    vec2 st = vec2(UV.x, UV.y * 2.0 - 1.0);
    vec3 color = texture(surface_color, st).rgb;
    vec3 orm = texture(surface_orm, st).rgb;
    ALBEDO = color;
    METALLIC = orm.b;
    ROUGHNESS = orm.g;
    AO = orm.r;
    NORMAL_MAP = texture(surface_normal, st).rgb;
    NORMAL_MAP_DEPTH = 0.85;
    EMISSION = color * glow;
}
