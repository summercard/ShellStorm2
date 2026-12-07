extends Node
## 面罩玻璃罩反光层的结构与通道验收。
##
## 验收口径（只验能在 headless 判定的事实）：
##   1. 罩层真的建出来了，且是 `ExpressionPixels` 的**最后一个兄弟**（渲染顺序前提）。
##   2. 罩层与屏幕共用同一份 mesh / 骨骼 / 层掩码 —— 否则表情一切换就错位。
##   3. `apply_expression` 换网格后，罩层跟着换。
##   4. `glass_reflection_strength` 通道写进 shader 参数。
##   5. 影片阶段整份替换 `material_override` 时罩层**不受影响**（这是本设计的核心主张）。
##
## 不验：反光在真机上的观感（必须实拍）、shader 的实际编译（headless 用 dummy 渲染器）。

const MASK_SCENE := "res://assets/art/characters/player/chr_player_capsule01_3d/variants/bunny01/components/face/electronic_mask/runtime/chr_bunny01_electronic_mask_root.tscn"
const SHADER_PATH := "res://assets/shaders/mask_glass_reflection.gdshader"

var _failures := 0
var _checks := 0


func _ready() -> void:
	var scene := load(MASK_SCENE) as PackedScene
	_check(scene != null, "面罩场景可加载")
	if scene == null:
		_finish()
		return
	var mask := scene.instantiate()
	add_child(mask)
	await get_tree().process_frame
	await get_tree().process_frame

	var pixels := mask.get_node_or_null("Visual/ExpressionPixels") as MeshInstance3D
	_check(pixels != null, "Visual/ExpressionPixels 存在")
	if pixels == null:
		_finish()
		return
	var glass := mask.get_node_or_null("Visual/MaskGlassReflection") as MeshInstance3D
	_check(glass != null, "罩层 MaskGlassReflection 已创建")
	if glass == null:
		_finish()
		return

	# 1. 渲染顺序：罩层必须是 Visual 的最后一个子节点。
	var visual := pixels.get_parent()
	_check(
		visual.get_child(visual.get_child_count() - 1) == glass,
		"罩层是屏幕的最后一个兄弟（最后渲染）",
	)
	# 2. 共用网格与骨架绑定。
	_check(glass.mesh == pixels.mesh, "罩层与屏幕共用同一份 mesh")
	_check(glass.skin == pixels.skin, "罩层继承 skin")
	_check(glass.skeleton == pixels.skeleton, "罩层继承 skeleton 路径")
	_check(glass.layers == pixels.layers, "罩层与屏幕同渲染层")
	_check(
		glass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"罩层不投影",
	)
	# 罩层位置必须与屏幕逐值一致，否则反光会错位。
	_check(glass.transform.is_equal_approx(pixels.transform), "罩层变换与屏幕一致")

	# 3. 材质与通道。
	var material := glass.material_override as ShaderMaterial
	_check(material != null, "罩层用 ShaderMaterial")
	if material != null:
		_check(material.shader != null, "罩层 shader 已挂")
		if material.shader != null:
			var code := material.shader.code
			_check(code.contains("blend_add"), "shader 使用叠加混合")
			_check(code.contains("depth_draw_never"), "shader 不写深度")
			_check(code.contains("overlay_offset"), "shader 有法线外扩参量")
	mask.set("glass_reflection_strength", 0.7)
	if material != null:
		_check(
			is_equal_approx(float(material.get_shader_parameter("strength")), 0.7),
			"strength 通道写入 shader 参数",
		)
	mask.set("glass_reflection_strength", 5.0)
	if material != null:
		_check(
			is_equal_approx(float(material.get_shader_parameter("strength")), 1.0),
			"strength 通道上限收敛到 1.0",
		)

	# 4. 换表情后罩层跟着换网格。
	var before := glass.mesh
	var switched := bool(mask.call("apply_expression", "happy"))
	_check(switched, "apply_expression(happy) 成功")
	_check(glass.mesh == pixels.mesh, "换表情后罩层 mesh 同步")
	_check(glass.mesh != before, "换表情后罩层 mesh 确实变了（不是旧网格）")

	# 5. 影片式整份替换底材质时，罩层与它的材质都不动。
	var movie_material := StandardMaterial3D.new()
	movie_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var glass_material_before := glass.material_override
	pixels.material_override = movie_material
	await get_tree().process_frame
	_check(glass.material_override == glass_material_before, "替换底材质后罩层材质不变")
	_check(glass.mesh == pixels.mesh, "替换底材质后罩层 mesh 不变")

	# shader 资源本身可加载（不验编译）。
	var shader := load(SHADER_PATH) as Shader
	_check(shader != null, "反光 shader 资源可加载")

	_finish()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS %s" % label)
	else:
		_failures += 1
		printerr("FAIL %s" % label)


func _finish() -> void:
	print("MASK_GLASS_CHECKS=%d FAILURES=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
