class_name EnemyWarmup
extends RefCounted
## 把「每个怪种本局第一次生成」的 460 ms 挪到加载页背后。
##
## ## 为什么这件事值得做，以及为什么放在加载页
##
## 实测（`tools/_enemy_lifetime_cost_probe`，真渲染 / `--disable-vsync`）：
##
## | 场景 | 每只 |
## |---|---:|
## | 该怪种**本局第一次** | **460 ms** |
## | 同族后续，上一批仍存活 | **1.6 ms** |
## | 上一批全部销毁后再刷同族 | **1.8 ms** |
##
## ⇒ 460 ms 是**一次性**成本（读盘 + 材质变体编译），不是"每只都付"。
## 而它必然发生在"第一只这类怪被刷出来"的那一帧 —— 也就是玩家刚进门、正要开打的时候。
##
## 加载页是唯一的空档：玩家操作锁着、画面被黑幕/光圈盖着、而且**没有战斗**。
## 把 460 ms 放这里有三个好处：
##   ① 玩家完全看不到（不是"快一点"，是"不在他的视野里发生"）；
##   ② 不改变任何玩法时序（怪的刷新时机、数量、位置一个字节都没动）；
##   ③ 不影响表现（材质与模型都是同一套，预热只是让它们**提前被画过一次**）。
##
## ## 为什么预热「Avatar」而不是「Enemy3D」
##
## 460 ms 几乎全在表现层：正式模型 load（100~120 ms）+ 染色（106 ms）+ 壳/核/环材质与网格（101 ms）。
## 而 `Enemy3D` 还带 AI 登记、房间编成、血条、`killed` 记账 —— 在加载期造完整实例要牵连
## `MonsterAIManager` 与 `GameplaySpatialRegistry3D` 的登记/注销，风险远大于收益。
## 只造 `EnemyAvatar3D`（纯表现层，不引用任何玩法系统）就能覆盖掉绝大部分成本。
##
## 实测：预热 3 个基类（398 ms）之后，33 个 `egt_*` 怪种连续生成从 **1038 ms → 603 ms**。
##
## ## 正式普通怪基类的预热集合（对所有关卡成立）
##
## `melee_chaser` / `ranged_caster` / `fat_zombie03` / 原生 `exploder` 使用正式 GLB。
## 其余程序化基类没有模型读盘成本；七个借 exploder 的代理怪仍使用程序壳，
## 不跟随炸弹果换装。其它借正式模型的复刻怪共享基类管线，无须逐只预热。
##
## ⚠ 因此这份集合**与关卡无关**：塔楼、远征 01/02/03/99 一律取同一套。
## 新增一个「有正式 GLB 的普通怪基类」时必须同步加进来，漏加的症状是该怪种第一次
## 出现时卡 460 ms，而不报错。
##
## ## 它还剩什么没解决
##
## 预热后单只仍要 **~18 ms**（骨绑点、血条、碰撞形状、AI 记录…）。
## 一间房 10 只一次刷满 = 一帧 180 ms。这一项**预热解决不了**，要靠分帧生成 ——
## 那会改变"怪什么时候出现"，属手感判断，不在本文件的职责内。

## 预热件的摆放位置：远在场景之外。
##
## 不需要它在视锥内 —— 实测「节点带材质**进渲染场景**」这一下就已经触发管线准备
## （把特效摆在相机背后、根本不绘制，照样 64 ms）。放远处只是为了让它在任何镜头下
## 都不可能被看见，同时避免与房间几何/遮挡判断产生任何交互。
const WARM_OFFSET := Vector3(0.0, -1200.0, 0.0)

const AVATAR_SCRIPT := preload("res://src/enemy3d/EnemyAvatar3D.gd")
const CRT := preload("res://src/enemy3d/CrtEnemyRules.gd")
const CRT_DRAW_BUDGET_MS := 8000
const NORMAL_DRAW_BUDGET_MS := 4000


## The room plan is keyed by formal resource path, not by enemy count or alias.
static func normal_first_draw_plan(routes: Dictionary) -> Dictionary:
	var plan := {}
	for path: String in routes:
		for kind: String in routes[path]:
			if not CRT.PROFILES.has(kind) and AVATAR_SCRIPT.formal_normal_scene_path_for(kind) == path:
				plan[path] = kind
				break
	return plan


## Stage A or the additional box preload must already hold the PackedScene.
## Draw one avatar at a time; neither the room world nor its visual reserve is involved.
static func warm_normal_first_draw(parent: Node, view_size: Vector2i, plan: Dictionary, keep_alive: Array[Resource], budget_ms := NORMAL_DRAW_BUDGET_MS) -> Dictionary:
	var report := {"applicable": not plan.is_empty(), "completed": false, "reason": "not_applicable",
		"planned_paths": plan.keys(), "rendered_frames": 0, "elapsed_ms": 0, "entries": [], "failures": []}
	if plan.is_empty():
		return report
	if "--no-normal-first-draw" in OS.get_cmdline_user_args():
		report["reason"] = "disabled"
		return report
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or not parent.is_inside_tree():
		report["reason"] = "headless_no_render" if DisplayServer.get_name() == "headless" else "no_parent"
		return report
	var started := Time.get_ticks_msec()
	var tree := parent.get_tree()
	var viewport := SubViewport.new()
	viewport.name = "NormalFirstDrawViewport"
	viewport.own_world_3d = true
	viewport.size = view_size
	viewport.msaa_3d = tree.root.msaa_3d
	viewport.use_taa = tree.root.use_taa
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(viewport)
	var stage := Node3D.new()
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	viewport.add_child(stage)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 2.9, -7.0)
	stage.add_child(camera)
	camera.look_at(Vector3(0, 0.9, 0))
	camera.make_current()
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, 20, 0)
	key.shadow_enabled = true
	viewport.add_child(key)
	var entries: Array = report["entries"]
	var failures: Array = report["failures"]
	for path: String in plan:
		if budget_ms > 0 and Time.get_ticks_msec() - started >= budget_ms:
			failures.append("budget")
			break
		if not (ResourceLoader.get_cached_ref(path) is PackedScene):
			failures.append(path + ":not_loaded")
			continue
		var kind: String = plan[path]
		var avatar := spawn_probe(stage, kind) as EnemyAvatar3D
		if avatar == null or not avatar.has_formal_normal():
			if is_instance_valid(avatar):
				avatar.free()
			failures.append(path + ":invalid_body")
			continue
		avatar.process_mode = Node.PROCESS_MODE_DISABLED
		avatar.position = Vector3.ZERO
		for state: String in ["normal", "damage_flash"]:
			if budget_ms > 0 and Time.get_ticks_msec() - started >= budget_ms:
				failures.append("budget")
				break
			if state == "damage_flash":
				avatar.flash_hit(false, true)
			var draws := await _draw_visual_probe(tree, viewport)
			if not is_instance_valid(viewport):
				report["reason"] = "interrupted"
				return report
			entries.append({"kind": kind, "path": path, "state": state, "draw_calls": draws})
			if draws <= 0:
				failures.append(path + ":" + state + "_not_drawn")
			else:
				report["rendered_frames"] += 1
				for mesh: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
					if not mesh.is_visible_in_tree() or mesh.mesh == null:
						continue
					for material: Material in [mesh.material_override, mesh.material_overlay]:
						if material != null and not keep_alive.has(material):
							keep_alive.append(material)
					for surface in mesh.mesh.get_surface_count():
						var material := mesh.get_active_material(surface)
						if material != null and not keep_alive.has(material):
							keep_alive.append(material)
		avatar.free()
		if failures.has("budget"):
			break
	report["completed"] = failures.is_empty() and report["rendered_frames"] == plan.size() * 2
	report["reason"] = "" if report["completed"] else "budget" if failures.has("budget") else "incomplete"
	report["elapsed_ms"] = Time.get_ticks_msec() - started
	viewport.free()
	return report


## Consume the already loaded, deduplicated room plan; never fall back to a cold
## load on a missing route here. One shared break scene can have two material looks.
static func crt_first_draw_plan(resources: Dictionary) -> Dictionary:
	var states := {}
	var kinds := {}
	for entry: Dictionary in resources.get("entries", []):
		var path := str(entry.get("path", ""))
		states[path] = entry.get("state", "failed") in ["loaded", "reused"]
		for kind: String in entry.get("kinds", []):
			if CRT.WAKE_VISUALS.get(kind, "") == path:
				kinds[kind] = {"body": path, "break": str(CRT.DEATH_DEBRIS.get(kind, ""))}
	return {"kinds": kinds, "loaded": states}


## Isolated World3D, no Enemy3D, collisions, VFX pool checkout or gameplay state.
## Draw the production mesh/material combinations, then free all test nodes.
## Only the already held resources and renderer caches survive the loading page.
static func warm_crt_first_draw(parent: Node, view_size: Vector2i, resources: Dictionary, keep_alive: Array[Resource], budget_ms := CRT_DRAW_BUDGET_MS) -> Dictionary:
	var plan := crt_first_draw_plan(resources)
	var kinds: Dictionary = plan["kinds"]
	var loaded: Dictionary = plan["loaded"]
	var report := {"applicable": not kinds.is_empty(), "completed": false, "reason": "not_applicable",
		"bodies": 0, "break_variants": 0, "round_icon": false, "support_markers": false,
		"rendered_frames": 0, "retained_materials": 0, "elapsed_ms": 0, "entries": [], "failures": []}
	if kinds.is_empty():
		return report
	if "--no-crt-first-draw" in OS.get_cmdline_user_args():
		report["reason"] = "disabled"
		return report
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or not parent.is_inside_tree():
		report["reason"] = "headless_no_render" if DisplayServer.get_name() == "headless" else "no_parent"
		return report
	var started := Time.get_ticks_msec()
	var retained_before := keep_alive.size()
	var tree := parent.get_tree()
	var viewport := SubViewport.new()
	viewport.name = "CrtFirstDrawViewport"
	viewport.own_world_3d = true
	viewport.size = view_size
	viewport.msaa_3d = tree.root.msaa_3d
	viewport.use_taa = tree.root.use_taa
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(viewport)
	var stage := Node3D.new()
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	viewport.add_child(stage)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 2.9, -7.0)
	stage.add_child(camera)
	camera.look_at(Vector3(0, 0.9, 0))
	camera.make_current()
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, 20, 0)
	key.shadow_enabled = true
	stage.add_child(key)
	var needs_support := false
	var entries: Array = report["entries"]
	var failures: Array = report["failures"]
	for kind: String in kinds:
		if not is_instance_valid(viewport):
			report["reason"] = "interrupted"
			return report
		if _crt_draw_budget_expired(started, budget_ms):
			failures.append("budget")
			break
		needs_support = needs_support or CRT.PROFILES[kind].has("crt_support")
		var body_path: String = kinds[kind]["body"]
		var break_path: String = kinds[kind]["break"]
		var body := ResourceLoader.get_cached_ref(body_path) as PackedScene if loaded.get(body_path, false) else null
		if body == null:
			failures.append(kind + ":body_not_loaded")
			continue
		var debris := ResourceLoader.get_cached_ref(break_path) as PackedScene if loaded.get(break_path, false) else null
		var avatar := spawn_probe(stage, kind) as EnemyAvatar3D
		if avatar == null or not avatar.prepare_crt_visual(body):
			if is_instance_valid(avatar):
				avatar.free()
			failures.append(kind + ":invalid_body")
			continue
		avatar.position = Vector3.ZERO
		var body_ok := true
		var states: Array[String] = ["off", "lit_hit"]
		if not break_path.is_empty():
			states.append("break")
		for state in states:
			if _crt_draw_budget_expired(started, budget_ms):
				body_ok = false
				break
			var path := break_path if state == "break" else body_path
			if not avatar.sample_crt_first_draw(state, debris):
				failures.append(kind + ":" + state)
				if state != "break":
					body_ok = false
				continue
			var draws := await _draw_visual_probe(tree, viewport)
			if not is_instance_valid(viewport):
				report["reason"] = "interrupted"
				return report
			entries.append({"kind": kind, "state": state, "path": path, "draw_calls": draws})
			if draws <= 0:
				failures.append(kind + ":" + state + "_not_drawn")
				if state != "break":
					body_ok = false
				continue
			report["rendered_frames"] += 1
			avatar.retain_crt_first_draw_materials(keep_alive)
			if state == "break":
				report["break_variants"] += 1
		if body_ok:
			report["bodies"] += 1
		avatar.free()
	# Same native billboard shader and geometry, with no live projectile or pool side effect.
	if is_instance_valid(viewport) and not _crt_draw_budget_expired(started, budget_ms):
		if kinds.has("crt_shooter") and bool(loaded.get(CRT.WAKE_VISUALS["crt_shooter"], false)):
			var icon := BulletBillboardIcon3D.new()
			stage.add_child(icon)
			icon.ensure_built()
			icon.set_tint(CRT.SHOOTER_ROUND_COLOR)
			icon.configure_round(BulletBillboardIcon3D.HIT_RADIUS_M * 2.0, CRT.SHOOTER_ROUND_ICON_SCALE)
			icon.position = Vector3.UP
			icon.show()
			icon.pose()
			var draws := await _draw_visual_probe(tree, viewport)
			if not is_instance_valid(viewport):
				report["reason"] = "interrupted"
				return report
			entries.append({"kind": "crt_shooter", "state": "round_icon", "draw_calls": draws})
			report["round_icon"] = draws > 0
			if draws > 0:
				var mesh := icon.get_node("Icon") as MeshInstance3D
				keep_alive.append(mesh.material_override)
				report["rendered_frames"] += 1
			icon.free()
		if needs_support and not _crt_draw_budget_expired(started, budget_ms):
			var hazard_mesh := CRT.marker_mesh(CRT.MARK_HAZARD)
			if hazard_mesh != null:
				var marker := MeshInstance3D.new()
				marker.mesh = hazard_mesh
				marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				stage.add_child(marker)
				# All nine styles share this alpha-scissor pipeline; build their real
				# meshes during loading while the viewport is separate from gameplay.
				for style in range(1, 8):
					CRT.marker_mesh(style)
				CRT.marker_mesh(CRT.MARK_PENDING_REVIVE)
				var draws := await _draw_visual_probe(tree, viewport)
				if not is_instance_valid(viewport):
					report["reason"] = "interrupted"
					return report
				entries.append({"state": "support_marker", "draw_calls": draws})
				report["support_markers"] = draws > 0
				if draws > 0:
					report["rendered_frames"] += 1
			else:
				failures.append("support_atlas_not_loaded")
	if _crt_draw_budget_expired(started, budget_ms) and not failures.has("budget"):
		failures.append("budget")
	if kinds.has("crt_shooter") and not report["round_icon"]:
		failures.append("round_icon")
	if needs_support and not report["support_markers"]:
		failures.append("support_markers")
	report["completed"] = failures.is_empty() and report["bodies"] == kinds.size()
	report["reason"] = "" if report["completed"] else "budget" if failures.has("budget") else "incomplete"
	report["elapsed_ms"] = Time.get_ticks_msec() - started
	report["retained_materials"] = keep_alive.size() - retained_before
	viewport.free()
	return report


static func _crt_draw_budget_expired(started: int, budget_ms: int) -> bool:
	return budget_ms > 0 and Time.get_ticks_msec() - started >= budget_ms


static func _draw_visual_probe(tree: SceneTree, viewport: SubViewport) -> int:
	await tree.process_frame
	await RenderingServer.frame_post_draw
	if not is_instance_valid(viewport):
		return 0
	return viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)


## 建一个影子 Avatar 并塞进渲染场景。**调用方负责在下一帧 `free()` 它**。
##
## 之所以拆出"建"和"释放"两步，是为了让调用方能把预热夹进它自己的逐帧循环里
## （加载页要把它和"最低可见时长"的空等重叠，见 `ExpeditionLoadingScreen._warm_and_hold()`）。
##
## 返回 null 表示环境不满足（stage 不在树里 / 脚本实例化失败），调用方据此收手即可。
static func spawn_probe(stage: Node3D, kind: String) -> Node3D:
	if stage == null or not is_instance_valid(stage) or not stage.is_inside_tree():
		return null
	var avatar := AVATAR_SCRIPT.new() as Node3D
	if avatar == null:
		return null
	avatar.set("use_world_model_reserve", false)
	avatar.name = "WarmupAvatar_%s" % kind
	avatar.position = WARM_OFFSET
	# 关掉 `_process`：影子实例不需要跑眼位延迟结算 / 状态同步，
	# 跑起来只会在加载期触发一堆与玩法状态相关的分支（而它根本没有玩法状态）。
	avatar.set_process(false)
	stage.add_child(avatar)
	avatar.call("configure", kind)
	return avatar


## 逐帧预热。**每个怪种一帧**，不是一帧全做 ——
## 单个 ~330 ms 一次排完就是一个硬冻结，摊开之后加载页最多只慢 3 帧。
##
## `stage` 必须是一个**已经在场景树里、且它的 world_3d 是可见的**节点
## （加载页里传当前关卡场景根）。传 null 或未入树时会静默跳过。
##
## `frame_gap`：怪种之间额外空等的帧数。缺省 0 = 每个怪种紧挨着下一帧，
## 这是加载页要的口径（那里就是要抢时间，玩家看不到）。
## 传正数则把同样的总成本摊到更长的窗口里 —— 用于**玩家正在看演出**的场合
## （开场 P1 收口后）：4 个怪种各 ~330 ms 连续四帧，落在对白/步行里就是四次顿。
static func warm_avatars(stage: Node3D, kinds: Array = [], frame_gap := 0) -> void:
	if kinds.is_empty():
		kinds = AVATAR_SCRIPT.common_warmup_kinds()
	if stage == null or not is_instance_valid(stage) or not stage.is_inside_tree():
		return
	var tree := stage.get_tree()
	if tree == null:
		return
	var probe: Node3D = null
	for value in kinds:
		if probe != null and is_instance_valid(probe):
			probe.free()
			probe = null
		probe = spawn_probe(stage, str(value))
		# 等一帧让它真正进入渲染场景（管线准备发生在这里，不是 `configure()` 返回时）。
		await tree.process_frame
		for _gap in maxi(0, frame_gap):
			await tree.process_frame
	if probe != null and is_instance_valid(probe):
		# `free()` 而不是 `queue_free()`：后者排到帧末，加载页后面紧接着就是开圈，
		# 留一个 1200 m 外的影子节点在树里没有必要。它没有任何外部引用，可以直接释放。
		probe.free()
