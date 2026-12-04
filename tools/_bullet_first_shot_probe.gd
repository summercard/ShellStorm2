extends Node3D
## 「进关卡第一枪为什么顿一下」体检：把子弹视觉的**首次装配**拆出来量。
##
## ## 要回答的问题
##
## 玩家子弹的实际显示形态是 `BulletBillboardIcon3D` 的公告板面片（`Projectile3D` 里
## `billboard = _is_round_bullet()`），而弹体视觉 Prefab 是按 `visual_id` 查表换的：
## `""` = 通用弹体，`mod_bullet_standard` = 标准弹专属。加载页的预热样本
## （`ProjectilePool3D.begin_render_warmup`）**过去不传 `visual_id`**，只热了通用那条。
## 本探针量「那条差价到底有多大」，从而判断第一枪的顿挫是不是预热漏了路由。
##
## ## 三种口径（同一进程只能冷一次，所以分三次跑）
##
## ```
## godot --path . --scene res://tools/_bullet_first_shot_probe.tscn --disable-vsync -- --mode=none
## godot --path . --scene res://tools/_bullet_first_shot_probe.tscn --disable-vsync -- --mode=generic
## godot --path . --scene res://tools/_bullet_first_shot_probe.tscn --disable-vsync -- --mode=standard
## ```
##
##   `none`     不预热，直接量首发的装配 + 首帧绘制
##   `generic`  复刻 2026-12-04 之前的加载页（只热 `visual_id=""`）
##   `standard` 复刻修好后的加载页（热 `mod_bullet_standard`）
##
## 判据：`acquire_ms`（同步装配）与 `first_draw_ms`（含首帧绘制）之和。第二次同名借出是
## 基线，两者之差就是「玩家感受到的那一顿」。
##
## 只读：不改任何正式状态，不写存档。

const BULLET_VISUAL := "mod_bullet_standard"
const SHOOT_COLOR := Color(0.76, 0.86, 0.92, 1.0)
## 超过这个数就算「会顿一下」（2 帧 @60fps）。
const HITCH_BUDGET_MS := 33.0

var _pool: ProjectilePool3D
var _failures: Array[String] = []


func _ready() -> void:
	_build_stage()
	var mode := "none"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.get_slice("=", 1)
	for _i in 5:
		await get_tree().process_frame
	if mode == "phases":
		await _measure_phases()
		print("BULLET_PROBE_%s failures=%d" % ["OK" if _failures.is_empty() else "FAILED", _failures.size()])
		get_tree().quit(0 if _failures.is_empty() else 1)
		return
	_pool = ProjectilePool3D.new()
	_pool.name = "ProbeProjectilePool"
	add_child(_pool)
	await get_tree().process_frame
	if mode == "generic" or mode == "standard":
		var warmed_id := "" if mode == "generic" else BULLET_VISUAL
		var sample := _pool.begin_render_warmup(_shot_point(), warmed_id)
		if sample == null:
			_failures.append("begin_render_warmup 拒绝了预热（visual_id=%s）" % warmed_id)
		else:
			# 预热件必须真画两帧才轮到管线编译；只等一帧会把它算进首发的账上。
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
			_pool.finish_render_warmup(sample)
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
	var first := await _measure_shot()
	var hot := await _measure_shot()
	var first_total := float(first["acquire"]) + float(first["draw"])
	var hot_total := float(hot["acquire"]) + float(hot["draw"])
	print(
		"BULLET_PROBE mode=%s acquire_ms=%.2f first_draw_ms=%.2f total_ms=%.2f hot_total_ms=%.2f hitch_ms=%.2f"
		% [mode, first["acquire"], first["draw"], first_total, hot_total, first_total - hot_total]
	)
	if first_total - hot_total > HITCH_BUDGET_MS:
		_failures.append(
			"首发比第二次多花 %.1fms（阈值 %.0fms）—— 这笔钱落在玩家扣扳机那一帧"
			% [first_total - hot_total, HITCH_BUDGET_MS]
		)
	print("BULLET_PROBE_%s failures=%d" % ["OK" if _failures.is_empty() else "FAILED", _failures.size()])
	for reason in _failures:
		printerr("BULLET_PROBE_FAIL ", reason)
	get_tree().quit(0 if _failures.is_empty() else 1)


func _measure_shot() -> Dictionary:
	var started := Time.get_ticks_usec()
	var projectile := _pool.acquire(
		{
			"visual_id": BULLET_VISUAL,
			"projectile_collision_mask": 0,
			"direction": Vector3(0.0, 0.0, -1.0),
			"speed": 0.0,
			"color": SHOOT_COLOR,
		},
		_shot_point()
	)
	var acquire_ms := float(Time.get_ticks_usec() - started) / 1000.0
	var draw_started := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var draw_ms := float(Time.get_ticks_usec() - draw_started) / 1000.0
	await get_tree().process_frame
	if is_instance_valid(projectile):
		projectile.call("_retire")
		await get_tree().process_frame
	return {"acquire": acquire_ms, "draw": draw_ms}


## 把首发那 600+ms 拆到具体步骤：哪一步贵，就只预哪一步。
func _measure_phases() -> void:
	var scene := load("res://assets/art/vfx/combat_3d/vfx_bullet_standard_root_top3d.tscn") as PackedScene
	var started := Time.get_ticks_usec()
	var visual := scene.instantiate()
	print("  PHASE instantiate %.2fms" % (float(Time.get_ticks_usec() - started) / 1000.0))
	started = Time.get_ticks_usec()
	add_child(visual)
	print("  PHASE add_child(含_ready造材质) %.2fms" % (float(Time.get_ticks_usec() - started) / 1000.0))
	started = Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	print("  PHASE first_draw %.2fms" % (float(Time.get_ticks_usec() - started) / 1000.0))
	if is_instance_valid(visual):
		visual.queue_free()
	await get_tree().process_frame
	# 图标单独再量一次：它是唯一带自定义 `.gdshader` 的件。
	var icon := BulletBillboardIcon3D.new()
	started = Time.get_ticks_usec()
	icon.ensure_built()
	print("  PHASE icon_ensure_built %.2fms" % (float(Time.get_ticks_usec() - started) / 1000.0))
	icon.position = _shot_point()
	add_child(icon)
	icon.visible = true
	started = Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	print("  PHASE icon_first_draw %.2fms" % (float(Time.get_ticks_usec() - started) / 1000.0))


func _shot_point() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3(0.0, 1.2, 0.0)
	return camera.global_position - camera.global_basis.z * 2.0


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.12, 0.12, 0.14)
	env.environment = environment
	add_child(env)
	var camera := Camera3D.new()
	camera.name = "ProbeCamera"
	camera.current = true
	add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.6, 3.0), Vector3(0.0, 1.2, 0.0), Vector3.UP)
