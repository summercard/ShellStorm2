extends Node
## 宝箱拟态探针（2026-10-30 接回拟态）。
##
## 分三层，**每层只验一件事**，因为这三件事的失败方式完全不同：
##
## | 层 | 验什么 | 失败长什么样 |
## |---|---|---|
## | A 生成器掷骰（不建地牢） | 品质按权重真的出现、拟态率 ≈ `chance`、同盐幂等 | 一层里每只箱子都是 common（旧实现就是这样，且**不报错**） |
## | B 字段透传 | `chest_placements` 的 `mimic` 能活着穿过 `room_from_source()` 白名单 | 数据里有、运行时全是 false（宝箱那次就栽在这一步） |
## | C 运行时全链路 | 开箱 → 箱子消失 / 不扣钥匙 / 不掉物 / 刷怪 → 击杀掉回 / **不算清房** | 开箱直接掉东西（拟态等于白送一只怪）；或宝箱房被记成「已清」 |
##
## 用法：godot --headless --path . --scene res://tools/_egt_mimic_chest_probe.tscn
## 可选 CHEST_MIMIC_RENDER_DIR：真实窗口下只拍正式房内的单只拟态，并记录短程帧时。

const SCENE: PackedScene = preload("res://scenes/ExpeditionLevel03_3D.tscn")
const PLAN_PATH := "res://data/level_plans/expedition_03/level_plan.json"
const SEED_VALUE := 77003244
const FATE_BRIDGE_PATH := "/root/FateCardGameBridge"

## A 层的虚拟房间数。4000 次时最常见的 common 也有 2480 次，
## 允许 ±1.5 个百分点的绝对偏差足够挡住"权重没生效"，又不会被正常抖动打红。
const ROLL_SAMPLES := 4000
const ROLL_TOLERANCE := 0.015

## 同帧交接视觉，留少量时间给碰撞状态同步。
const REVEAL_SETTLE_SEC := 0.1
const COMBAT := preload("res://src/enemy3d/ChestMimicCombat3D.gd")
const ENEMY := preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const PLAYER := preload("res://scenes/Player3D.tscn")

var failures: Array[String] = []
var _render_dir := ""


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _ready() -> void:
	_render_dir = OS.get_environment("CHEST_MIMIC_RENDER_DIR").strip_edges()
	if not _render_dir.is_empty():
		if DisplayServer.get_name() == "headless" or not _render_dir.is_absolute_path() \
				or not DirAccess.dir_exists_absolute(_render_dir):
			push_error("拟态实渲需要真实窗口和现有的工程外输出目录")
			get_tree().quit(2)
			return
		RuntimePerformanceManager.set_quality_profile("high")
		RuntimePerformanceManager.set_verification_frame_budget_override(1000)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("=== EGT_MIMIC_CHEST_PROBE 宝箱拟态 ===")
	_verify_rolls()
	await _verify_combat()
	await _verify_range_and_volley()
	await _verify_chest_placement()
	await _verify_runtime()
	_finish()


# ---------------------------------------------------------------------------
# A. 生成器掷骰
# ---------------------------------------------------------------------------

func _verify_rolls() -> void:
	var plan := _load_json(PLAN_PATH)
	var cfg := plan.get("treasure_chests", {}) as Dictionary
	if cfg.is_empty():
		_check(false, "level_plan 里没有 treasure_chests")
		return
	var weights := cfg.get("quality_weights", {}) as Dictionary
	var mimic_chance := float((cfg.get("mimic", {}) as Dictionary).get("chance", 0.0))
	var total_weight := 0.0
	for value in weights.values():
		total_weight += maxf(0.0, float(value))
	print("\n--- A 生成器掷骰（%d 个虚拟房间）---" % ROLL_SAMPLES)
	print("  配置：权重 %s（合计 %.0f），拟态 %.0f%%" % [str(weights), total_weight, mimic_chance * 100.0])

	var counts := {}
	var mimic_hits := 0
	for index in range(ROLL_SAMPLES):
		# 盐模拟真实调用：房号会重复出现（每张骨架都有 reward_01），层种子每局不同。
		var salt := "reward_%02d#%d" % [index % 7, 900000 + index]
		var placements := FloorPlanGenerator._chest_placements_for(
			Vector2(40.0, 30.0), cfg, salt
		)
		if placements.is_empty():
			_check(false, "盐『%s』算不出任何宝箱" % salt)
			return
		var entry := placements[0] as Dictionary
		var quality := str(entry.get("quality", ""))
		counts[quality] = int(counts.get(quality, 0)) + 1
		if bool(entry.get("mimic", false)):
			mimic_hits += 1

	for quality in weights.keys():
		var key := str(quality)
		var expected := maxf(0.0, float(weights[quality])) / maxf(1.0, total_weight)
		var actual := float(counts.get(key, 0)) / float(ROLL_SAMPLES)
		print(
			"  %-10s 期望 %5.1f%%  实测 %5.1f%%  %s"
			% [key, expected * 100.0, actual * 100.0, "✓" if absf(actual - expected) <= ROLL_TOLERANCE else "✗"]
		)
		# 期望为 0 的档位只要求"真的没出现"，不做区间比较。
		if expected <= 0.0:
			_check(int(counts.get(key, 0)) == 0, "%s 权重为 0 却出现了 %d 次" % [key, int(counts.get(key, 0))])
			continue
		_check(
			absf(actual - expected) <= ROLL_TOLERANCE,
			"%s 实测出现率 %.1f%%，配置期望 %.1f%%（容差 ±%.1f 个百分点）"
			% [key, actual * 100.0, expected * 100.0, ROLL_TOLERANCE * 100.0]
		)

	# 旧实现（按箱序号轮转）在这里会得到 epic 0 次、rare 0 次 —— 这条断言就是给它的墓碑。
	_check(int(counts.get("epic", 0)) > 0, "epic 一次都没出现（权重是死配置）")
	_check(int(counts.get("rare", 0)) > 0, "rare 一次都没出现（权重是死配置）")

	var mimic_rate := float(mimic_hits) / float(ROLL_SAMPLES)
	print(
		"  拟态      期望 %5.1f%%  实测 %5.1f%%  %s"
		% [mimic_chance * 100.0, mimic_rate * 100.0,
		   "✓" if absf(mimic_rate - mimic_chance) <= ROLL_TOLERANCE else "✗"]
	)
	_check(
		absf(mimic_rate - mimic_chance) <= ROLL_TOLERANCE,
		"拟态率实测 %.1f%%，配置 %.1f%%" % [mimic_rate * 100.0, mimic_chance * 100.0]
	)

	# 幂等：同一个盐调用两次必须逐字段相同 —— 否则流送卸载重建、读档重进会让箱子换品质/换身份。
	var salt_a := "reward_01#77003244"
	var first := FloorPlanGenerator._chest_placements_for(Vector2(40.0, 30.0), cfg, salt_a)
	var second := FloorPlanGenerator._chest_placements_for(Vector2(40.0, 30.0), cfg, salt_a)
	_check(first == second, "同一个盐两次生成结果不一致（掷骰不是纯函数）")
	print("  同盐幂等：%s ✓" % str(first))


# ---------------------------------------------------------------------------
# D. 真角色 / 碰撞 / 动画，独立布置以固定走位与障碍。

func _verify_combat() -> void:
	for scenario in ["miss", "hit", "wall", "death", "detach", "transform"]:
		var arena := Node3D.new()
		add_child(arena)
		_add_test_box(arena, Vector3(0, -0.2, 0), Vector3(20, 0.4, 20))
		var actor := PLAYER.instantiate() as Player3D
		actor.position = Vector3(0, 0.04, 2.7)
		arena.add_child(actor)
		actor.set_combat_enabled(true)
		var mimic := ENEMY.instantiate() as Enemy3D
		mimic.stage_configure_after_ready()
		arena.add_child(mimic)
		mimic.configure_from_enemy_data({"enemy_type": "egt_mimic", "chest_mimic": true})
		if scenario == "wall":
			_add_test_box(arena, Vector3(0, 0.85, 1.55), Vector3(4, 1.7, 0.16))
		for _frame in 4:
			await get_tree().physics_frame
		var hp := actor.current_hp
		var original_target := actor.global_position
		mimic.activate_chest_mimic(null, "advanced" if scenario == "transform" else "normal", actor, scenario != "transform", 0.0)
		var combat := mimic.chest_mimic_combat
		_check(combat.player != null and is_instance_valid(combat.mouth) and is_instance_valid(combat.muzzles[0]) and is_instance_valid(combat.muzzles[1]), "%s 缺少真实动画或模型挂点" % scenario)
		_check(not actor.input_locked and actor.current_hp == hp, "%s 前摇就锁了人或扣血" % scenario)
		if scenario == "transform":
			_check(combat.phase == "transform", "慢分支没有播放变形")
			_check(await _wait_combat_phase(combat, "idle", 100), "变形后没有回到正常战斗")
		else:
			_check(combat.phase == "direct" and combat.point.is_equal_approx(original_target), "首扑没有在前摇开始时冻结目标")
			if scenario == "miss":
				actor.global_position.x += 2.2
			if scenario in ["miss", "wall"]:
				_check(await _wait_combat_phase(combat, "recover", 135), "%s 扑空没有收招" % scenario)
				_check(actor.current_hp == hp and not actor.input_locked and combat.point.is_equal_approx(original_target), "%s 追踪改点、隔墙捕获或误伤" % scenario)
			else:
				var caught := await _wait_combat_phase(combat, "swallow", 135)
				_check(caught and actor.current_hp < hp and actor.is_control_fully_locked() and actor.avatar.visible, "%s 缺口部命中、真实伤害、可见角色或完整锁定（phase=%s mouth=%s player=%s）" % [scenario, combat.phase, combat._mouth_position(), actor.global_position])
				if caught and scenario == "death":
					mimic.global_position.y += 0.25
					mimic.take_damage(999999)
					_check(not actor.input_locked and not actor.aim_locked and combat.phase == "dead", "敌人死亡没释放玩家 / 没进死亡片段")
					_check(absf(combat.visual.global_position.y) < 0.02, "死亡散架平面没有对齐真实地面")
				elif caught and scenario == "detach":
					mimic.queue_free()
					for _frame in 3:
						await get_tree().physics_frame
					_check(not actor.input_locked and not actor.aim_locked and actor.get_mimic_capture_phase().is_empty(), "敌人被移除后未释放")
				elif caught:
					var stages := {}
					var hit_hp := actor.current_hp
					var before_spit := actor.global_position
					for _frame in 160:
						await get_tree().physics_frame
						var stage := actor.get_mimic_capture_phase()
						if stage.is_empty():
							break
						stages[stage] = true
						_check(actor.is_control_fully_locked(), "捕获阶段中途放开操作")
					_check(stages.has("knockdown") and stages.has("stand") and not actor.input_locked and not actor.aim_locked, "缺倒地/起身，或起身没有释放：%s" % stages)
					_check(actor.current_hp == hit_hp and actor.global_position.distance_to(before_spit) > 0.5, "吐出未产生位移，或额外扣血")
		arena.queue_free()
		await get_tree().process_frame
	print("  战斗：首扑锁点 / 闪躲 / 隔墙 / 伤害与捕获 / 吐出起身 / 死亡与移除 / 慢变形")


func _verify_range_and_volley() -> void:
	var arena := Node3D.new()
	add_child(arena)
	_add_test_box(arena, Vector3(0, -0.2, 0), Vector3(48, 0.4, 48))
	var pool := ProjectilePool3D.new()
	arena.add_child(pool)
	var actor := PLAYER.instantiate() as Player3D
	actor.position = Vector3(0, 0.04, 11.2)
	arena.add_child(actor)
	actor.set_combat_enabled(true)
	var mimic := ENEMY.instantiate() as Enemy3D
	mimic.stage_configure_after_ready()
	arena.add_child(mimic)
	mimic.configure_from_enemy_data({"enemy_type": "egt_mimic", "chest_mimic": true})
	mimic.activate_chest_mimic(null, "normal", actor, false, 0.0)
	var combat := mimic.chest_mimic_combat as COMBAT
	var walked := await _wait_combat_phase(combat, "walk", 135)
	_check(walked and combat.player.current_animation == &"mimic_walk", "射程外没有步行追击并播放新步态")
	var start := mimic.global_position
	var gait_time := combat.player.current_animation_position
	for _frame in 4:
		await get_tree().physics_frame
	_check(mimic.global_position.distance_to(start) > 0.05 and not is_equal_approx(combat.player.current_animation_position, gait_time), "位移没有推进步态")
	actor.global_position = mimic.global_position + Vector3(0, 0.04, 9.5)
	var pounced := await _wait_combat_phase(combat, "pounce", 20)
	_check(pounced and absf((combat.point - mimic.global_position).z - 9.5) < 0.10, "9.5 m 没锁定远距离扑击")
	if pounced:
		var locked := combat.point
		actor.global_position.x += 2.6
		var recovered := await _wait_combat_phase(combat, "recover", 105)
		_check(recovered and combat.point.is_equal_approx(locked) and not actor.input_locked and mimic.global_position.z - start.z > 8.0, "远扑未到固定点、误捕闪躲玩家或没有收招")
		actor.global_position = mimic.global_position + Vector3(0, 0.04, 9.5)
		var ordinary := await _wait_combat_phase(combat, "shoot", 50)
		_check(ordinary and combat._pounce_cooldown > 0.0, "扑击还在冷却时，9.5 m 未切成普通攻击")
		if ordinary:
			await _wait_combat_phase(combat, "recover", 100)
			_check(int(pool.get_snapshot()["peak_active"]) == 8, "第一轮普攻没有实际发出 8 枚环弹：%s" % pool.get_snapshot())
			# 放到近距离（低于常规扑击下限），观察下一轮交替到 12 发。
			actor.global_position = mimic.global_position + Vector3(0, 0.04, 5.5)
			if await _wait_combat_phase(combat, "shoot", 160):
				var before := int(pool.get_snapshot()["active"])
				await _wait_combat_phase(combat, "recover", 100)
				_check(combat._shot_directions.size() == 12 and int(pool.get_snapshot()["peak_active"]) >= 12 and before <= 8, "第二轮普攻没有实发 12 枚交替弹幕")
			else:
				_check(false, "近距离没有第二轮普攻")
	arena.queue_free()
	await get_tree().process_frame
	print("  新动作：步态 / 9.5 m 锁点扑击 / 扑击 CD 内普攻 / 8 与 12 发交替")


func _wait_combat_phase(combat: COMBAT, wanted: String, max_frames: int) -> bool:
	for _frame in max_frames:
		if combat.phase == wanted:
			return true
		await get_tree().physics_frame
	return combat.phase == wanted


func _add_test_box(host: Node3D, at: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	host.add_child(body)


# ---------------------------------------------------------------------------
# B + C. 运行时全链路
# ---------------------------------------------------------------------------

func _verify_chest_placement() -> void:
	var room := DungeonRoom3D.new()
	add_child(room)
	room.set_stream_state(DungeonRoom3D.STREAM_SHELL_READY)
	_add_test_box(room, Vector3(0, -0.2, 0), Vector3(40, 0.4, 40))
	_add_test_box(room, Vector3(0, 0.6, 0), Vector3(2.4, 1.2, 2.4))
	var actor := PLAYER.instantiate() as Player3D
	actor.position = Vector3(0, 0.04, 2.25)
	add_child(actor)
	actor.set_combat_enabled(true)
	var drop := room.spawn_runtime_chest({"id": "solid_probe", "chest_tier": "advanced"}, Vector2.ZERO)
	_check(is_instance_valid(drop), "房心被家具占据后没有找到安全落点")
	if is_instance_valid(drop):
		var center := drop.global_position
		var separation := Vector2(center.x - actor.global_position.x, center.z - actor.global_position.z).length()
		_check(separation >= 2.2 and maxf(absf(center.x), absf(center.z)) >= 2.05 and Vector2(center.x, center.z).length() < 4.0, "近房心落点没有避开玩家与家具：%s" % center)
		# 从背离家具的一侧做水平探测，避免测到家具而不是箱子。
		var outside := Vector3(signf(center.x), 0, 0) if absf(center.x) > absf(center.z) else Vector3(0, 0, signf(center.z))
		actor.global_position = center + outside * 2.0 + Vector3.UP * 0.08
		for _frame in 3:
			await get_tree().physics_frame
		var collision := KinematicCollision3D.new()
		var from := actor.global_transform
		from.origin = center + outside * 2.0 + Vector3.UP * 0.12
		var hit := actor.test_move(from, -outside * 2.0, collision)
		_check(hit and collision.get_collider() == drop._solid_body, "闭箱没有实际挡住玩家胶囊：点=%s / 首碰=%s" % [center, collision.get_collider() if hit else null])
		var states := room.get_persistent_detail_state("treasure_chests")
		var stored: Array = states["solid_probe"]["offset"]
		_check(Vector2(float(stored[0]), float(stored[1])).is_equal_approx(Vector2(center.x, center.z)), "房间账未保存实际落点")
		drop.free()
		room._rebuild_runtime_chests(states)
		var rebuilt := room.find_chest_by_id("solid_probe")
		_check(is_instance_valid(rebuilt) and rebuilt.global_position.is_equal_approx(center), "流送重建没有复用原落点")
	actor.queue_free()
	room.queue_free()
	await get_tree().process_frame


func _verify_runtime() -> void:
	print("\n--- B/C 运行时 ---")
	var tower := SCENE.instantiate() as TowerDescent3D
	if tower == null:
		_check(false, "场景不是 TowerDescent3D")
		return
	tower.test_mode = true
	tower.run_seed_override = SEED_VALUE
	add_child(tower)
	for _frame in 12:
		await get_tree().process_frame

	# 找一间宝箱房。判据与 `_egt_chest_probe` 同：**有 `chest_placements` 的房就是宝箱房**
	# （flow 的 kind 不写进运行时 `room_type`，按 REWARD 找会是 0 间）。
	var room: DungeonRoom3D = null
	for value in tower._rooms:
		var candidate := value as DungeonRoom3D
		if candidate != null and not (candidate.chest_placements as Array).is_empty():
			room = candidate
			break
	if room == null:
		_check(false, "全层没有宝箱房")
		return
	await _enter_room(tower, room)
	var chests := room.get_treasure_chests()
	if chests.is_empty():
		_check(false, "%s 没有建出宝箱" % room.room_id)
		return
	var chest := chests[0]
	if chest == null:
		_check(false, "%s 取不到 TreasureChest3D" % room.room_id)
		return

	# —— B 字段透传 ——
	var placement := (room.chest_placements[0] as Dictionary)
	_check(placement.has("mimic"), "chest_placements 条目里没有 `mimic` 字段（生成器没写，或被白名单吃掉）")
	_check(
		placement.has("mimic_monster_kind"),
		"chest_placements 条目里没有 `mimic_monster_kind` 字段"
	)
	_check(
		chest.mimic == bool(placement.get("mimic", false)),
		"透传不一致：数据 mimic=%s，实例 mimic=%s"
		% [str(placement.get("mimic", false)), str(chest.mimic)]
	)
	_check(
		chest.mimic_monster_kind == str(placement.get("mimic_monster_kind", "")),
		"透传不一致：数据 kind=%s，实例 kind=%s"
		% [str(placement.get("mimic_monster_kind", "")), chest.mimic_monster_kind]
	)
	print(
		"  透传：数据 mimic=%s kind=%s → 实例 mimic=%s kind=%s"
		% [
			str(placement.get("mimic", false)), str(placement.get("mimic_monster_kind", "")),
			str(chest.mimic), chest.mimic_monster_kind,
		]
	)

	# —— C 运行时 ——
	# 本 seed 的这只箱子未必是拟态（每箱 20%），所以**显式置真**。
	# 这不是绕过数据：A 层已证明掷骰按 20% 出拟态、B 层已证明字段确实落到实例上，
	# 这里要测的是"标记为真之后那条分支对不对"。反过来依赖 seed 撞上拟态，
	# 会让这条探针的结论随种子飘。
	chest.mimic = true
	chest.mimic_monster_kind = "egt_mimic"

	# 2026-11-05 业主裁定本关钥匙全退役 ⇒ 开局就是 0 把，开箱也不该扣。
	tower._room_key_count = 0
	tower._temporary_room_keys = 0
	var loot_before := _count_ground_loot()
	var cards_before := _fate_card_count()
	var cleared_rooms_before := tower._count_cleared_content_rooms()
	var room_cleared_before := room.cleared
	chest._player_in_range = true

	var chest_origin := chest.global_position
	var original_visual := chest._visual_model
	var dimensions := TreasureChest3D.body_dimensions(chest.chest_tier)
	# 重现老档/传送导致与箱体重叠：拒绝这一次交接，不能吃掉宝箱或扣血。
	tower.player.global_position = chest_origin + Vector3.UP * 0.25
	var hp_before := tower.player.current_hp
	tower._on_chest_open_requested(room, chest)
	_check(not chest.is_opened() and tower.player.current_hp == hp_before and room.get_pending_chest_grants().is_empty(), "重叠交接没有安全拒绝，或写入了奖励账")
	# 一步退到实体外侧，仍处于近距离开箱位置。
	tower.player.global_position = chest_origin + chest.global_basis.z.normalized() * (dimensions.z * 0.5 + 0.44) + Vector3.UP * 0.03
	if not _render_dir.is_empty():
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 4.3
		tower.add_child(camera)
		camera.look_at_from_position(chest_origin + chest.global_basis.z.normalized() * 5.1
			+ chest.global_basis.x.normalized() * 2.2 + Vector3.UP * 2.8, chest_origin + Vector3.UP * 0.95)
		camera.make_current()
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		for _frame in 16:
			await RenderingServer.frame_post_draw
	var handoff_begin := Time.get_ticks_usec()
	tower._on_chest_open_requested(room, chest)
	var handoff_ms := float(Time.get_ticks_usec() - handoff_begin) / 1000.0

	# ⚠ **不 await 就取怪**：`_spawn_enemy_batch` 是同步 `add_child`，怪当帧就在索引里。
	# 而伪装位必须在**同一帧**读 —— 晚一帧 `_tick_egt_disguise` 会按
	# `reveal_radius_m = 3.4` 自己解除（我们刷在 3.0m 处），于是「忘了调
	# `reveal_disguise_now()`」会被探针自己的等待掩盖掉。
	# 这不是假设：把那一行删掉之后，"晚一帧再检查"的版本**仍然全绿**（实测）。
	var mimicked: Enemy3D = null
	for value in tower._enemy_nodes_by_room.get(room.room_id, []):
		var enemy := value as Enemy3D
		if enemy != null and is_instance_valid(enemy) and enemy.get_meta("chest_mimic", false):
			mimicked = enemy
			break
	if mimicked == null:
		_check(false, "开拟态箱没有刷出带 `chest_mimic` 标记的怪")
		return
	_check(
		not mimicked._disguised,
		"拟态出生仍是伪装态（静止 / 不攻击 / 不吃伤害）—— `reveal_disguise_now()` 没调或没生效"
	)

	await get_tree().process_frame
	await get_tree().process_frame

	_check(chest.is_opened(), "拟态箱没有进入已开状态（会变成无限次触发的刷怪点）")
	_check(
		tower._get_total_room_keys() == 0,
		"开拟态箱凭空多出钥匙（本关钥匙已退役，不该有任何钥匙变动）"
	)
	_check(
		_count_ground_loot() == loot_before,
		"开拟态箱就直接掉了物资（%d → %d）—— 物资应该在怪肚子里"
		% [loot_before, _count_ground_loot()]
	)
	_check(
		tower.status_label.text.contains("拟态"),
		"开拟态箱后状态栏没有提示拟态（实际：『%s』）" % tower.status_label.text
	)

	# 刷出来的怪必须承接同一个箱体，不能把模型瞬移到玩家外侧。
	_check(
		mimicked.enemy_kind == "egt_mimic",
		"刷出的怪 kind=%s，配置是 egt_mimic" % mimicked.enemy_kind
	)
	var gap := Vector2(
		mimicked.global_position.x - tower.player.global_position.x,
		mimicked.global_position.z - tower.player.global_position.z
	).length()
	var planar_origin_error := Vector2(mimicked.global_position.x - chest_origin.x, mimicked.global_position.z - chest_origin.z).length()
	_check(planar_origin_error <= 0.12 and absf(mimicked.global_position.y - chest_origin.y) < 0.13, "拟态没有贴地在原箱位置现形：%s → %s" % [chest_origin, mimicked.global_position])
	var mimic_box := mimicked.collision_shape.shape as BoxShape3D
	_check(chest._solid_body == null and mimic_box != null and (mimic_box.size * mimicked.global_basis.get_scale().abs()).is_equal_approx(dimensions), "箱体和拟态没有交接同档实体盒")
	_check(mimicked.chest_mimic_combat != null and mimicked.chest_mimic_combat.visual == original_visual and original_visual.get_parent() == mimicked, "开箱没有把同一个视觉实例交给战斗体")
	var half := room.get_dimensions() * 0.5
	var local := room.global_transform.affine_inverse() * mimicked.global_position
	_check(
		absf(local.x) <= half.x and absf(local.z) <= half.y,
		"拟态刷在房间外（局部 %s，房半尺寸 %s）" % [str(local), str(half)]
	)
	_check(not mimicked._disguised, "拟态在刷出两帧后又回到伪装态")
	print(
		"  刷怪：%s @ %s，离玩家 %.2fm，伪装=%s"
		% [mimicked.enemy_kind, str(mimicked.global_position), gap, str(mimicked._disguised)]
	)

	# —— AI 活性：拟态是"怪"，不是一尊雕像 ——
	#
	# 判据是「**离开过** dormant/idle」，不是「一直在动」：拟态 `range = 9m`、
	# 玩家就在 3m 处，它完全可能站着开火一步不挪。要求位移会误报。
	# 这一条是从业主上一次报单学来的 —— 那只瞬移怪"双向都打不中"时，
	# 在状态机上看起来也完全正常，所以这里的下限必须低到只有"真的接入战斗"才过。
	var observed := {}
	if not _render_dir.is_empty():
		observed = await _capture_runtime_mimic(room, mimicked, handoff_ms)
	else:
		var elapsed := 0.0
		while elapsed < 2.4:
			await get_tree().create_timer(0.2).timeout
			elapsed += 0.2
			observed[str(mimicked.ai_state)] = true
	var engaged := false
	for state_name in observed.keys():
		if str(state_name) not in ["dormant", "idle", "patrol"]:
			engaged = true
			break
	_check(
		engaged,
		"拟态出生 2.4s 内一直停在 %s —— 没进入战斗（会变成站在那不动、也打不还手的雕像）"
		% str(observed.keys())
	)
	print("  2.4s 内状态：%s" % str(observed.keys()))

	# 等现形动画播完：箱子视觉与碰撞都得收掉，否则房间中央留一块看不见的挡路石头。
	await get_tree().create_timer(REVEAL_SETTLE_SEC).timeout
	var snapshot := chest.get_chest_snapshot()
	_check(
		not bool(snapshot.get("visual_visible", true)),
		"拟态现形后箱子视觉还在（应该整体消失，把舞台让给怪）"
	)
	_check(
		bool(snapshot.get("collision_disabled", false)),
		"拟态现形后箱子碰撞没关（房间中央留了一块看不见的挡路石头）"
	)
	print("  现形后：箱子视觉=%s 碰撞已关=%s" % [str(snapshot.get("visual_visible")), str(snapshot.get("collision_disabled"))])

	# —— 流送重建：卸载 detail 再重建，箱子不能变回一只「已开/可开」的普通箱 ——
	#
	# 这是最容易漏的一条：房间流送出去再进来是常态，而 `_restore_treasure_chests()`
	# 在改造前只认 `true/false` 两种状态。若拟态箱重建后变成一只「已开启的空箱子」，
	# 玩家会看到房间中央凭空多出一只被开过的箱子（怪却已经没了）。
	var expected_drops := chest.drop_count
	room._unload_runtime_detail()
	room.ensure_detail_built()
	for _frame in 3:
		await get_tree().process_frame
	var rebuilt_list := room.get_treasure_chests()
	_check(not rebuilt_list.is_empty(), "detail 重建后宝箱节点直接消失了（应该隐藏，不是删除）")
	if not rebuilt_list.is_empty():
		var rebuilt := rebuilt_list[0]
		var rebuilt_snapshot := rebuilt.get_chest_snapshot()
		_check(rebuilt.is_opened(), "detail 重建后拟态箱变回未开（可以再开一次 = 刷怪的漏洞）")
		_check(
			not bool(rebuilt_snapshot.get("visual_visible", true)),
			"detail 重建后箱子视觉又出现了（房间里凭空多出一只箱子）"
		)
		_check(
			bool(rebuilt_snapshot.get("collision_disabled", false)),
			"detail 重建后箱子碰撞又回来了（看不见的挡路石头）"
		)
		print(
			"  流送重建：已开=%s 视觉=%s 碰撞已关=%s"
			% [
				str(rebuilt.is_opened()), str(rebuilt_snapshot.get("visual_visible")),
				str(rebuilt_snapshot.get("collision_disabled")),
			]
		)

	# —— 击杀：箱内物资这时才该出现（命运卡不走这里，本关一律靠买）——
	var loot_at_kill := _count_ground_loot()
	var cards_at_kill := _fate_card_count()
	var killed := false
	for _index in range(6):
		if not is_instance_valid(mimicked):
			break
		mimicked.take_damage(999999)
		if mimicked.ai_state == "dead":
			killed = true
			# Replay the kill before deferred enemy cleanup releases the instance.
			var before_duplicate := _count_ground_loot()
			tower._on_enemy_killed(mimicked, mimicked.get_enemy_data())
			_check(_count_ground_loot() == before_duplicate, "重复结算又掉了一份物资")
			break
		for _frame in 3:
			await get_tree().process_frame
	_check(killed, "拟态未进入死亡状态")
	await get_tree().process_frame
	await get_tree().process_frame

	var loot_gained := _count_ground_loot() - loot_at_kill
	var cards_gained := _fate_card_count() - cards_at_kill
	print(
		"  击杀后：物资 +%d 件（箱内 %d + 拟态自身击杀掉落），命运卡 +%d 张，status=%s"
		% [loot_gained, expected_drops, cards_gained, tower.status_label.text]
	)
	# ⚠ 判据是 `>=` 而不是 `==`：拟态**同时也是一只普通怪**，击杀会再走一次怪物掉落表，
	# 所以地面上会多出 1 件。要求 `== drop_count` 等于要求"拟态不许掉自己的东西"，
	# 那会让它比同族怪凭空少一档收益。
	_check(
		loot_gained >= expected_drops,
		"拟态击杀只掉了 %d 件，箱内配置 %d 件 —— 箱内物资没补齐" % [loot_gained, expected_drops]
	)
	_check(
		cards_gained == 0,
		"拟态击杀自动发了 %d 张命运卡（本关命运卡一律走购买，不再白送）" % cards_gained
	)

	# —— 关键：拟态死了**不算清房** ——
	_check(
		room.cleared == room_cleared_before,
		"击杀拟态把宝箱房标成了已清（%s → %s）" % [str(room_cleared_before), str(room.cleared)]
	)
	_check(
		tower._count_cleared_content_rooms() == cleared_rooms_before,
		"击杀拟态让「已清内容房数」涨了（%d → %d）—— 会提前满足撤离门 / 支线的解锁条件"
		% [cleared_rooms_before, tower._count_cleared_content_rooms()]
	)

	tower.queue_free()
	await get_tree().process_frame


## 从正式房间拍现形与进入战斗后的两个姿态；截图回读及其后两帧不计入耗时。
func _capture_runtime_mimic(room: DungeonRoom3D, mimic: Enemy3D, handoff_ms: float) -> Dictionary:
	var viewport := get_viewport()
	var rid := viewport.get_viewport_rid()
	var observed := {}
	var elapsed := 0.0
	var last_usec := Time.get_ticks_usec()
	var excluded := 0
	var wall: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var captures: Array[Image] = []
	var poses: Array[String] = []
	var capture_times := [0.82, 1.55]
	while elapsed < 2.4 and is_instance_valid(mimic):
		await RenderingServer.frame_post_draw
		if not is_instance_valid(mimic):
			break
		elapsed += get_process_delta_time()
		var now := Time.get_ticks_usec()
		observed[str(mimic.ai_state)] = true
		if captures.size() < capture_times.size() and elapsed >= capture_times[captures.size()]:
			captures.append(viewport.get_texture().get_image())
			var combat := mimic.chest_mimic_combat as COMBAT
			poses.append(String(combat.player.current_animation) if combat != null and combat.player != null else "")
			excluded = 2
		elif excluded > 0:
			excluded -= 1
		else:
			wall.append(float(now - last_usec) / 1000.0)
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		last_usec = now
	_check(captures.size() == capture_times.size() and not poses.has(""), "真实房间没有拍到两个拟态动作")
	for index in captures.size():
		var frame := captures[index]
		var file := _render_dir.path_join("mimic_reveal.png" if index == 0 else "mimic_combat.png")
		_check(frame != null and not frame.is_empty() and frame.save_png(file) == OK, "拟态画面未保存：" + file)
	var gpu_timing := _frame_percentiles(gpu)
	_check(wall.size() >= 60 and float(gpu_timing.get("p95", 0.0)) > 0.0, "真实房间渲染帧数或 GPU 时间戳不足")
	print("EGT_MIMIC_RENDER_SAMPLE ", JSON.stringify({
		"room": room.room_id, "seed": SEED_VALUE, "mimics": 1, "viewport": str(viewport.get_visible_rect().size),
		"renderer": RenderingServer.get_current_rendering_method(), "gpu": RenderingServer.get_video_adapter_name(),
		"quality": RuntimePerformanceManager.quality_profile, "sync_handoff_ms": handoff_ms,
		"sample_frames": wall.size(), "wall_ms": _frame_percentiles(wall),
		"render_cpu_ms": _frame_percentiles(cpu), "render_gpu_ms": gpu_timing, "captured_clips": poses,
	}))
	return observed


func _frame_percentiles(samples: Array[float]) -> Dictionary:
	if samples.is_empty():
		return {}
	samples.sort()
	return {
		"p95": samples[ceili(samples.size() * 0.95) - 1],
		"p99": samples[ceili(samples.size() * 0.99) - 1],
		"max": samples.back(),
	}


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------

func _finish() -> void:
	if failures.is_empty():
		print(
			"\nEGT_MIMIC_CHEST_PROBE_OK 掷骰分布 / 字段透传 / 现形 / 刷怪不贴脸 / 击杀掉回 / 不算清房"
		)
		get_tree().quit(0)
		return
	print("\nEGT_MIMIC_CHEST_PROBE_FAIL count=%d" % failures.size())
	for message in failures:
		print("  - %s" % message)
	get_tree().quit(1)


func _enter_room(tower: TowerDescent3D, room: DungeonRoom3D) -> void:
	tower.player.global_position = room.global_position + Vector3(0.0, 0.5, 0.0)
	tower.force_enter_room_for_test(room.room_id)
	for _frame in 4:
		await get_tree().process_frame


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed as Dictionary if parsed is Dictionary else {}


func _count_ground_loot() -> int:
	return get_tree().get_nodes_in_group("ground_loot_3d").size()


func _fate_card_count() -> int:
	var bridge := get_node_or_null(FATE_BRIDGE_PATH)
	if bridge == null:
		return 0
	var cards: Variant = bridge.call("get_cards")
	return (cards as Array).size() if cards is Array else 0
