instance uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;

const vec3 DAMAGE_FLASH_ALBEDO = vec3(1.0, 0.035, 0.025);
const float DAMAGE_FLASH_BLEND = 0.92;
const vec3 DAMAGE_FLASH_EMISSION = vec3(1.0, 0.02, 0.01) * 1.8;
