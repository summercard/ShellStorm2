shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

#include "res://src/enemy3d/damage_flash.gdshaderinc"

void fragment() {
	ALBEDO = DAMAGE_FLASH_ALBEDO;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// Alpha supplies both the red tint and the linear decay of the added emission.
	ALPHA = hit_flash * DAMAGE_FLASH_BLEND;
	// Two-frame warm edge on top of the existing 120 ms red confirmation.
	float edge = 1.0 - abs(dot(NORMAL, VIEW));
	float contact = smoothstep(0.67, 0.94, hit_flash) * smoothstep(0.24, 0.87, edge);
	EMISSION = DAMAGE_FLASH_EMISSION / DAMAGE_FLASH_BLEND + vec3(1.25, 1.04, 0.86) * contact;
}
