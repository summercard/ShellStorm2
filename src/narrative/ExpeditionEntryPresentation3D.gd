class_name ExpeditionEntryPresentation3D
extends RefCounted
## 仅负责角色几何与特效；输入和相机由适配器持有。

const VFX_SCAN := "VFX-HOLOGRAM-ENTRY-SCAN-3D"
const VFX_MATERIALIZE := "VFX-HOLOGRAM-ENTRY-MATERIALIZE-3D"
const HOLOGRAM_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_prepass_alpha;
uniform float scan_y = 0.0;
uniform float world_min = 0.0;
uniform float world_max = 1.0;
uniform float opacity = 1.0;
uniform vec4 hologram_color : source_color = vec4(0.20, 0.86, 1.0, 1.0);
varying float world_height;
void vertex() {
    world_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
    float scan_distance = (world_height - scan_y) / max(world_max - world_min, 0.001);
    float body = 1.0 - smoothstep(-0.025, 0.025, scan_distance);
    float scan = 1.0 - smoothstep(0.0, 0.045, abs(scan_distance));
    float stripes = 0.82 + 0.18 * sin(world_height * 145.0);
    ALBEDO = hologram_color.rgb;
    EMISSION = hologram_color.rgb * (0.48 + scan * 1.25);
    ALPHA = opacity * body * (0.35 * stripes + scan * 0.42);
    if (ALPHA < 0.002) { discard; }
}
"""

static var _shader: Shader
var _player: Node3D
var _expression: Object
var _expression_was_held := false
var _state_vfx: Node3D
var _state_vfx_was_visible := false
var _materials: Array[Dictionary] = []
var _hologram: ShaderMaterial
var _vfx: VfxHologramEntry3D
var _mode := "scan"
var _active := false
var _elapsed := 0.0
var _rebuild_seconds := 1.55
var _solidify_seconds := 0.25
var _solidifying := false
var _solid := false
var _world_bounds := AABB()
const SCAN_OVERSHOOT := 0.07
## 挡在"近景相机 → 角色"之间、入场期间被临时淡出的场景几何。
## 角色朝向改成面向第一间房的门之后，近景会落进家具背后（实测起始房一张办公椅
## 正卡在机位与角色之间，把角色挡掉八成）。这里沿用项目既有的
## `RogueMapSelectMenu._world_fades` 手法：只改 `transparency`，记录原值，结束精确归还。
var _occluders: Array[Dictionary] = []
## 参与遮挡判定的最大单件尺寸。地板/承重底板/墙体/碎屑群都超过它，必须排除。
const MAX_OCCLUDER_EXTENT_M := 3.0
## 角色水平半径近似（兔子体型 0.6 m 宽的一半取整）。用于「擦线而过」的判定余量。
const CHARACTER_RADIUS_M := 0.45


func prepare(player: Node3D, params: Dictionary = {}) -> bool:
	restore()
	if not is_instance_valid(player) or not player.is_inside_tree():
		return false
	_player = player
	_expression = player.get("expression_system") as Object
	if is_instance_valid(_expression):
		_expression_was_held = bool(_expression.get("presentation_held"))
		_expression.set("presentation_held", true)
	_mode = str(params.get("mode", "scan"))
	_rebuild_seconds = maxf(0.05, float(params.get("rebuild_seconds", 1.55)))
	_solidify_seconds = maxf(0.05, float(params.get("solidify_seconds", 0.25)))
	var avatar: Variant = player.get("avatar")
	if not is_instance_valid(avatar):
		restore()
		return false
	var root_value: Variant = avatar.get("visual_root")
	var root := root_value as Node3D if is_instance_valid(root_value) else null
	if root == null or not root.is_visible_in_tree():
		restore()
		return false
	var state_ring: Variant = avatar.get("lock_ring")
	var state_root: Node = state_ring.get_parent() if is_instance_valid(state_ring) else null
	var meshes: Array[MeshInstance3D] = []
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if state_root != null and state_root.is_ancestor_of(mesh):
			continue
		if mesh.is_visible_in_tree() and mesh.mesh != null and mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			meshes.append(mesh)
	if meshes.is_empty():
		restore()
		return false
	# Suppress the lock indicator during the shot without changing avatar state logic.
	_state_vfx = state_root as Node3D
	if is_instance_valid(_state_vfx):
		_state_vfx_was_visible = _state_vfx.visible
		_state_vfx.hide()
	if _shader == null:
		_shader = Shader.new()
		_shader.code = HOLOGRAM_SHADER_CODE
	_hologram = ShaderMaterial.new()
	_hologram.shader = _shader
	for mesh in meshes:
		_materials.append({
			"mesh_id": mesh.get_instance_id(), "material_override": mesh.material_override,
			"material_overlay": mesh.material_overlay, "cast_shadow": mesh.cast_shadow,
			"transparency": mesh.transparency, "ghost_id": 0,
		})
		mesh.material_overlay = null
		mesh.material_override = _hologram
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_update_scan(0.0)
	return true


func _update_scan(progress: float) -> void:
	# The hologram and the pooled effect sample the same live model bounds and clock.
	var parts: Array[AABB] = []
	for entry in _materials:
		var mesh := instance_from_id(entry["mesh_id"]) as MeshInstance3D
		if mesh == null or not mesh.is_visible_in_tree():
			continue
		var bounds := mesh.global_transform * mesh.get_aabb()
		_world_bounds = bounds if parts.is_empty() else _world_bounds.merge(bounds)
		parts.append(bounds)
	var span := maxf(_world_bounds.size.y, 0.001)
	var scan_y := _world_bounds.position.y + span * lerpf(-SCAN_OVERSHOOT, 1.0 + SCAN_OVERSHOOT, progress)
	_hologram.set_shader_parameter("scan_y", scan_y)
	_hologram.set_shader_parameter("world_min", _world_bounds.position.y)
	_hologram.set_shader_parameter("world_max", _world_bounds.end.y)
	if is_instance_valid(_vfx):
		_vfx.apply_entry_frame(progress, _world_bounds, parts, scan_y)


func start(_params: Dictionary = {}) -> bool:
	if not is_instance_valid(_player) or _materials.is_empty():
		return false
	if _active:
		return true
	_active = true
	_elapsed = 0.0
	if DisplayServer.get_name() != "headless":
		_vfx = VfxPool.acquire(VFX_SCAN if _mode == "scan" else VFX_MATERIALIZE,
			_player.global_position, Color(0.20, 0.86, 1.0), 1.0,
			{"duration": _rebuild_seconds, "timeline_driven": true}) as VfxHologramEntry3D
		if _vfx != null:
			_vfx.retired.connect(_on_vfx_retired, CONNECT_ONE_SHOT)
	_update_scan(0.0)
	return true


func _on_vfx_retired(effect: VfxEffectBase3D) -> void:
	if _vfx == effect:
		_vfx = null


func tick(delta: float) -> void:
	if not _active:
		return
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		restore()
		return
	_elapsed += maxf(delta, 0.0)
	if _solid:
		return
	if not _solidifying:
		_update_scan(clampf(_elapsed / _rebuild_seconds, 0.0, 1.0))
	if _elapsed < _rebuild_seconds:
		return
	if not _solidifying:
		if is_instance_valid(_vfx):
			_vfx.finish()
		_begin_solidify()
	var weight := smoothstep(0.0, 1.0, clampf((_elapsed - _rebuild_seconds) / _solidify_seconds, 0.0, 1.0))
	_hologram.set_shader_parameter("opacity", 1.0 - weight)
	for entry in _materials:
		var mesh := instance_from_id(entry["mesh_id"]) as MeshInstance3D
		if mesh == null:
			continue
		mesh.transparency = lerpf(1.0, float(entry["transparency"]), weight)
		var ghost := instance_from_id(entry["ghost_id"]) as MeshInstance3D
		if ghost != null:
			ghost.transform = mesh.transform
	if weight >= 1.0:
		_restore_materials()
		_solid = true


## 入场期间临时移出挡在相机与角色之间的场景陈设。
##
## 为什么不是淡出：这批家具是 GLB 导入的不透明材质，`GeometryInstance3D.transparency`
## 只对已开启透明混合的材质生效 —— 实测把它设成 0.12 后画面**完全没变**
## （诊断打印里 faded=2，截图里椅子照样实心）。要么改共享材质（会波及玩法画面），
## 要么直接把它移出这一镜。
##
## 为什么可以移：调用点在 `prepare()` 里、黑幕仍全覆盖时（见设计 §8.5.2 的交接时序），
## 观众看不到消失的那一帧；`restore()` 在演出收尾时恢复。代价是这 3 秒内家具不参与
## 构图与阴影，换来的是角色不被挡住 —— 后者才是这一镜要展示的东西。
##
## 判据与阈值（线段命中 or 「擦线而过」的体量近似）见下方注释，两条都必须留着：
## 只判线段会漏掉椅子这种"体积大、中心偏离中心线"的家具，得到 faded=0 却看不见人的假绿。
func suppress_occluders(camera: Camera3D) -> int:
	restore_occluders()
	if not is_instance_valid(_player) or not is_instance_valid(camera):
		return 0
	var host := _player.get_parent()
	if not is_instance_valid(host):
		return 0
	var target := Vector3(
		_player.global_position.x,
		_world_bounds.get_center().y,
		_player.global_position.z
	)
	var from := camera.global_position
	if from.distance_squared_to(target) <= 0.01:
		return 0
	var debug := OS.has_environment("SHELLSTORM_DEBUG_OCCLUDER")
	var segment := target - from
	for node in host.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		if _player.is_ancestor_of(mesh):
			continue
		if not mesh.is_visible_in_tree():
			continue
		if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var local_aabb := mesh.get_aabb()
		if not local_aabb.has_volume():
			continue
		var max_dim := maxf(local_aabb.size.x, maxf(local_aabb.size.y, local_aabb.size.z))
		# 上限 3 m：地板、承重底板、墙体、散落碎屑群的 AABB 都超过它。
		# 它们必然覆盖任何线段，移掉等于把地面和墙一起抹掉。
		if max_dim > MAX_OCCLUDER_EXTENT_M:
			continue
		var world_center := (mesh.global_transform * local_aabb).get_center()
		var closest := Geometry3D.get_closest_point_to_segment(world_center, from, target)
		var along := (closest - from).dot(segment) / maxf(segment.length_squared(), 0.0001)
		# 端点之外（角色背后/相机背后）不算遮挡。
		if along <= 0.02 or along >= 1.0:
			continue
		var blocking := closest.distance_to(world_center) < CHARACTER_RADIUS_M + max_dim * 0.5
		if not blocking:
			var inv := mesh.global_transform.affine_inverse()
			blocking = local_aabb.intersects_segment(inv * from, inv * target) != null
		if not blocking:
			continue
		if debug:
			print("DBG_OCC_HIT ", mesh.name, " center=", world_center, " max_dim=", max_dim, " dist=", closest.distance_to(world_center))
		_occluders.append({"mesh": mesh, "visible": mesh.visible})
		mesh.visible = false
	if debug:
		print("DBG_OCC from=", from, " to=", target, " suppressed=", _occluders.size())
	return _occluders.size()


func restore_occluders() -> void:
	for entry in _occluders:
		var mesh: Variant = entry["mesh"]
		if is_instance_valid(mesh):
			(mesh as MeshInstance3D).visible = bool(entry["visible"])
	_occluders.clear()


func _begin_solidify() -> void:
	_solidifying = true
	# 独立全息副层逐渐消退；真实几何使用原材质和原shader渐入，不近似重建原材质。
	for entry in _materials:
		var mesh := instance_from_id(entry["mesh_id"]) as MeshInstance3D
		if mesh == null:
			continue
		var ghost := MeshInstance3D.new()
		ghost.mesh = mesh.mesh
		ghost.skin = mesh.skin
		ghost.skeleton = mesh.skeleton
		ghost.layers = mesh.layers
		ghost.material_override = _hologram
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.get_parent().add_child(ghost)
		ghost.transform = mesh.transform
		for index in mesh.get_blend_shape_count():
			ghost.set_blend_shape_value(index, mesh.get_blend_shape_value(index))
		entry["ghost_id"] = ghost.get_instance_id()
		mesh.transparency = 1.0
		mesh.material_override = entry["material_override"]
		mesh.material_overlay = entry["material_overlay"]


func restore() -> void:
	if is_instance_valid(_vfx):
		_vfx.finish()
	_vfx = null
	_restore_materials()
	if is_instance_valid(_expression):
		_expression.set("presentation_held", _expression_was_held)
	_expression = null
	if is_instance_valid(_state_vfx):
		_state_vfx.visible = _state_vfx_was_visible
	_state_vfx = null
	restore_occluders()
	_player = null
	_hologram = null
	_active = false
	_solidifying = false
	_solid = false
	_elapsed = 0.0


func _restore_materials() -> void:
	for entry in _materials:
		var mesh := instance_from_id(entry["mesh_id"]) as MeshInstance3D
		if mesh != null:
			mesh.material_override = entry["material_override"]
			mesh.material_overlay = entry["material_overlay"]
			mesh.cast_shadow = entry["cast_shadow"]
			mesh.transparency = entry["transparency"]
		var ghost := instance_from_id(entry["ghost_id"]) as MeshInstance3D
		if ghost != null:
			ghost.visible = false
			ghost.queue_free()
	_materials.clear()


func is_active() -> bool:
	return _active


func get_snapshot() -> Dictionary:
	return {"active": _active, "mode": _mode, "mesh_count": _materials.size(),
		"progress": clampf(_elapsed / _rebuild_seconds, 0.0, 1.0),
		"solid": _solid, "solidifying": _solidifying, "world_min": _world_bounds.position.y, "world_max": _world_bounds.end.y,
		"suppressed_occluders": _occluders.size()}
