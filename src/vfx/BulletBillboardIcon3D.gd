class_name BulletBillboardIcon3D
extends Node3D
## 子弹的「始终面对相机的图标」表现（2026-11-09 主人：「敌方子弹也一样」——
## 即敌方子弹也做成一直面对摄像机的公告板）。
##
## 为什么独立成一个节点，而不是塞进两个弹体类：敌方子弹有**两条**路由 ——
## ① 通用弹体 `VfxBulletVisual3D`（`visual_id` 为空，绝大多数敌人走这条）；
## ② 八弹种 `VfxBulletBody3D`（关卡在 `monster_rules` 里点名 `visual_id` 时）。
## 两处都要 billboard，各写一遍必然漂移（朝向算法 / 尺寸契约 / 快照字段）。
##
## 契约：
##   - **朝向**：面片正对相机，局部 X 轴对准视觉宿主 -Z 在屏幕上的投影。
##   - **尺寸**：短径按 `ENEMY_BULLET_ICON_SCALE`，长径最多为短径的 3 倍。
##     白热核心的 UV 直径占 0.6；两轴都只影响视觉。玩家弹在调用方额外乘
##     `PLAYER_BULLET_ICON_VISUAL_SCALE`，敌弹保持原倍率。
##   - **配色**：默认保留敌弹的白热核心；玩家弹设 `flat_color = true`，核心与
##     光刃都直接使用 `bullet_color`，不混白也不额外提亮。
##   - **池化安全**：节点恒建、靠 `visible` 切换，绝不重建 —— 重建会让调用方手里的引用失效。
##
## 为什么挂在 `self` 而不是弹体的 `_body_root`：`_body_root` 会被弹体的脉动 / 轴向拉伸缩放，
## 图标需要独立的「朝向层 + 尺寸层」两段，否则旋转与缩放互相覆盖。

const ICON_SHADER: Shader = preload(
	"res://assets/art/vfx/combat_3d/enemy_bullet_icon.gdshader"
)
## 图标里白热核心的 UV 半径 —— 必须与 shader 的 `core_radius` 一致。
## 用它把「判定球直径」反算成面片世界边长。
const CORE_UV_RADIUS := 0.30
# Small negative-space marks inside the original disc. Enemy bullets keep
# their full white core and sort above translucent combat decorations.
const MARKS := {
	"fire":1, "ice":2, "poison":3, "lightning":4, "bounce":5, "homing":6, "return":7,
	"mod_bullet_bounce":5, "mod_bullet_homing":6, "mod_bullet_piercing":8,
	"mod_bullet_explosive":9, "mod_bullet_blackhole":10, "mod_bullet_balloon":11, "mod_bullet_sticky":12,
}
var _mark := 0
var _speed_glint := false
var _glint_drawn := false
var _flat_color := false
var _bullet_color := Color(1.0, 0.36, 0.32, 1.0)
var _pistol_spindle := false
## 判定球基准半径（与 `Projectile3D` 的 0.12 同口径）。
const HIT_RADIUS_M := 0.12
const FLIGHT_ASPECT_MAX := 3.0
# Fade to a circle if barely moving across the screen (e.g. straight into the lens).
const PROJECTION_FADE_START := 0.02
const PROJECTION_FADE_END := 0.15

var _icon: MeshInstance3D
var _material: ShaderMaterial
var _hit_diameter := HIT_RADIUS_M * 2.0
var _icon_size_scale := GameDesignConfig.ENEMY_BULLET_ICON_SCALE
var _round_only := false


## 惰性建节点：父类可能在自己的 `_ready` 里 add_child，此时本节点尚未入树，
## 用 `_ready` 建会有时序依赖；这里由调用方显式 `ensure_built()` 更稳。
func ensure_built() -> void:
	if _icon != null:
		return
	_material = ShaderMaterial.new()
	_material.shader = ICON_SHADER
	_material.render_priority = 8
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_icon = MeshInstance3D.new()
	_icon.name = "Icon"
	_icon.mesh = quad
	_icon.material_override = _material
	_icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_icon)
	visible = false


## 逐发染色（池化复借会换色）。
func set_tint(color: Color) -> void:
	ensure_built()
	_bullet_color = color
	_material.set_shader_parameter("bullet_color", color)


func set_pistol_spindle(enabled: bool) -> void:
	ensure_built()
	_pistol_spindle = enabled
	_material.set_shader_parameter(&"pistol_spindle", enabled)


## 玩家圆形子弹专用：true = 核心/光刃直接用 bullet_color，不混白、不额外提亮。
## 池化复借逐发重写；敌弹调用方不传，保持默认白热核心。
func set_flat_color(enabled: bool) -> void:
	ensure_built()
	_flat_color = enabled
	_material.set_shader_parameter(&"flat_color", enabled)


func set_speed_glint(enabled: bool) -> void:
	ensure_built()
	_speed_glint = enabled
	if not enabled and _glint_drawn:
		_material.set_shader_parameter(&"speed_glint", false)
		_glint_drawn = false


func set_mark(key: String) -> void:
	ensure_built()
	var next: int = MARKS.get(key, 0)
	if next == _mark:
		return
	_mark = next
	_material.set_shader_parameter("mark", next)


## 逐发设置纯视觉尺寸和形状，不反写碰撞；复借不继承上一发。
func configure_shape(meters: float, size_scale: float, round_only: bool) -> void:
	ensure_built()
	_hit_diameter = maxf(0.01, meters)
	_icon_size_scale = maxf(0.05, size_scale)
	_round_only = round_only
	# 先复位为圆形；只为允许拉伸的面片在 pose() 中更新长轴。
	var icon_core := _hit_diameter * _icon_size_scale
	var short_side := icon_core / (CORE_UV_RADIUS * 2.0)
	_icon.scale = Vector3(short_side, short_side, 1.0)


func configure_round(meters: float, size_scale: float) -> void:
	configure_shape(meters, size_scale, true)


## 每帧校朝向。折**父节点**基写局部基：宿主 `Projectile3D` 每帧 `look_at()` 飞行方向，
## 直接写 `global_transform` 会被它覆盖成「朝向飞行方向」，图标就又侧对镜头了。
## 同 `SpeechBubble3D._face_camera` 的口径（那里也踩过「父节点每帧覆盖」的坑）。
##
## ⚠ 反算必须用**父**基，不能用 `self.global_transform.basis`：
## 后者的值已经包含本节点上一帧的旋转，`self⁻¹ × wanted` 会算出 identity，
## 下一帧又被拉回相机基 ⇒ 两帧一次来回振荡（实测朝向余弦停在 cos45° 附近）。
func pose() -> void:
	if _icon == null or not is_inside_tree():
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var camera := viewport.get_camera_3d()
	if camera == null or not is_instance_valid(camera):
		return
	var camera_transform := camera.get_camera_transform()
	var camera_basis := camera_transform.basis.orthonormalized()
	var parent := get_parent() as Node3D
	var parent_basis := parent.global_transform.basis.orthonormalized() if parent != null else Basis.IDENTITY
	var projected := Vector2.ZERO
	if not _round_only or _speed_glint:
		var inverse_camera_basis := camera_basis.transposed()
		var flight := inverse_camera_basis * -parent_basis.z
		projected = Vector2(flight.x, flight.y)
		if camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
			var view_pos := inverse_camera_basis * (global_position - camera_transform.origin)
			if -view_pos.z > camera.near:
				# Derivative of projected xy / depth, also valid away from the optical axis.
				projected += Vector2(view_pos.x, view_pos.y) * (flight.z / -view_pos.z)
			else:
				projected = Vector2.ZERO
	var projection_strength := projected.length()
	var stretch := lerpf(1.0, FLIGHT_ASPECT_MAX, smoothstep(PROJECTION_FADE_START, PROJECTION_FADE_END, projection_strength))
	var glint := _speed_glint and projection_strength > PROJECTION_FADE_END
	if _glint_drawn != glint:
		_material.set_shader_parameter(&"speed_glint", glint)
		_glint_drawn = glint
	var desired_length := _icon.scale.y if _round_only else _icon.scale.y * stretch
	if not is_equal_approx(_icon.scale.x, desired_length):
		_icon.scale.x = desired_length
	var wanted := camera_basis
	if projection_strength > PROJECTION_FADE_START:
		var axis := projected / projection_strength
		var long_axis := camera_basis.x * axis.x + camera_basis.y * axis.y
		wanted = Basis(long_axis, camera_basis.z.cross(long_axis), camera_basis.z)
	var local := parent_basis.transposed() * wanted
	if transform.basis.is_equal_approx(local):
		return
	transform.basis = local


## 面片法线 (+Z) 与**相机光轴**的夹角余弦（1 = 面片平行于近平面，即标准 billboard）。
## 用光轴而不是「图标→相机」向量：后者在视场边缘会天然偏离几度（透视），
## 会把「朝向完全正确」误判成 0.98，门槛就失去意义。
## 没有图标 / 没有相机时返回 -1，让调用方能区分「没测到」与「测到 0」。
func camera_alignment() -> float:
	if _icon == null or not is_inside_tree():
		return -1.0
	var viewport := get_viewport()
	if viewport == null:
		return -1.0
	var camera := viewport.get_camera_3d()
	if camera == null or not is_instance_valid(camera):
		return -1.0
	var normal := global_transform.basis.z.normalized()
	var camera_axis := camera.global_transform.basis.z.normalized()
	return normal.dot(camera_axis)


## 呈现快照（供验收读）。
func get_snapshot() -> Dictionary:
	return {
		"icon_visible": visible,
		"icon_world_side": _icon.scale.y if _icon != null else 0.0,
		"icon_core_diameter": (
			_icon.scale.y * CORE_UV_RADIUS * 2.0 if _icon != null else 0.0
		),
		"icon_hit_diameter": _hit_diameter,
		# 白热核短径相对判定球直径的倍率。
		"icon_size_scale": _icon_size_scale,
		"icon_flat_color": _flat_color,
		"icon_bullet_color": _bullet_color,
		"icon_pistol_spindle": _pistol_spindle,
		"icon_camera_alignment": camera_alignment(),
	}
