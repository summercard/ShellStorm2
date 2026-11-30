shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

#include "res://src/enemy3d/damage_flash.gdshaderinc"

void fragment() {
	ALBEDO = DAMAGE_FLASH_ALBEDO;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// Alpha supplies both the red tint and the linear decay of the added emission.
	ALPHA = hit_flash * DAMAGE_FLASH_BLEND;
	EMISSION = DAMAGE_FLASH_EMISSION / DAMAGE_FLASH_BLEND;
}
