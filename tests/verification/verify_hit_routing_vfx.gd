extends Node
## 专项验收：命中特效（2026-12-10 起收敛为**单件** FX01-21）
##
## ## 当前契约
## 打中**任何**目标 —— 墙面 / 掩体 / 地面 / 全部怪种（含僵尸三兄弟）—— 一律借
## FX01-21 `VFX-METAL-SPARK-HIT-3D` v006：5 颗白方块 + 2 根金色长条火星，
## 长条沿**切平面**擦出，消费 `context.normal`。
##
## ## 2026-12-10 业主裁决：FX01-20 退役
## 原话「这个特效先去掉　包含账本也删除。退役这个。」⇒ `VFX-GOO-HIT-3D` 整件删除：
## 脚本 `VfxGooHit3D.gd`、Prefab、池注册、账本登记行（《资产主表》r39 /《3D-特效》FX01-20）全部移除。
## 它退役前是 FX01-21 的**绿色同形子类**，所以本文件原先那批「同形 / 绿色主导 / 僵尸专属尺寸
## ×1.10 / 近战僵尸独立档」的断言已随资产一并删除 —— 留着只会是自印证。
##
## ## 保留的四条纪律（都按「反向对照」验，不只验正面）
##   ① **单件**：池里不得再出现 `VFX-GOO-HIT-3D`；枪击和近战各自只引用自己那一件。
##   ② **无灯**：它是每一发子弹 / 每一次近战都要生成的高频件，带灯会把同屏灯数拉起来。
##   ③ **贴肉**：命中点必须先过 `Enemy3D.hit_effect_anchor()` 收进模型 0.2m
##      （否则弹体是在碰撞壳表面判命中的，特效会悬在怪旁边）。
##   ④ **尺寸线性**：粒子尺寸随调用方给的 size 线性放大，倍率旋钮只有一个。
## 期望值一律硬编码在验收侧（不引用被测脚本常量，防自印证）；末尾有防假绿哨兵。

const METAL_SCENE: PackedScene = preload("res://assets/art/vfx/combat_3d/vfx_metal_spark_hit_root_top3d.tscn")
const PROJECTILE_SCRIPT := preload("res://src/combat3d/Projectile3D.gd")
const ENEMY_SCENE: PackedScene = preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")

const METAL_ID := "VFX-METAL-SPARK-HIT-3D"
## 已退役的僵尸受击件。保留这个字符串**只用于反向断言**（池里不许再有它），
## 不得用来借出或 preload —— 资产文件已删除。
const RETIRED_GOO_HIT_ID := "VFX-GOO-HIT-3D"
const EXPECTED_METAL_VERSION := "v006"

## 期望值硬编码（不引用被测常量）
const EXPECTED_METAL_LIFETIME := 0.32
const EXPECTED_METAL_CUBES := 5
const EXPECTED_METAL_STREAKS := 2
## 长条火星必须**落在切平面内**：世界方向与法线的点积要小
const EXPECTED_STREAK_NORMAL_DOT_MAX := 0.20
## 长条确实在「拉长」：末端长度 / 起点长度
const EXPECTED_STREAK_STRETCH_MIN := 1.5
## 命中特效整体倍率（业主 2026-10-15「放大 50%」；2026-12-10 起作用于全部目标，不再分僵尸路）
const EXPECTED_HIT_EFFECT_SIZE_SCALE := 1.5
## 倍率作用前的金属火星基准档（业主 2026-10-14 那一轮定下来的原值）
const BASE_METAL_SPARK_TARGET := 0.34
const BASE_METAL_SPARK_SURFACE := 0.28
const BASE_METAL_SPARK_BOUNCE := 0.20
const BASE_METAL_SPARK_CHAIN := 0.26
## 贴肉判据的容差（米）：落点允许距模型盒面这么远（含 0.03 咬入 + 浮点余量）
const EXPECTED_HIT_INSET_BITE_TOLERANCE := 0.05
## **双向**判据的另一侧：贴肉**不许把落点推得比原来更深**。
##
## ⚠ 只判「在盒内」是**单向**的 —— 把包围盒算大、或把退让量调大，落点会埋得更深，
## 反而更容易判过（实测：故意让包围盒虚胖 2.6 倍，单向判据照样全绿）。
##
## 另一侧的正确不变式不是「绝对深度 < 某值」（那个值对三只怪各不相同、且没法解释），
## 而是：**新落点的埋深 ≤ 原始壳面命中点的埋深 + 咬入量**。
## 因为壳面本来就可能已经在模型里（胖子僵尸 X 向：壳半径 0.770 < 模型半宽 1.839），
## 那时**本来就不该再往里推**；这条不变式同时钉住「不许埋更深」与「该收时必须收」。
## 实测：用旧的「先 max(0.20) 再 min」写法，胖子僵尸 X 向会被推深到 0.712+0.20=0.912 ⇒ 本条变红。

## 僵尸三兄弟（含胖子僵尸）；以及一个**反例**怪种（召唤者，不属于三兄弟）
const ZOMBIE_KINDS: Array[String] = ["melee_chaser", "ranged_caster", "fat_zombie03", "fat_zombie21"]
const NON_ZOMBIE_KIND := "summoner"
const DAMAGE_FLASH_SCRIPT := preload("res://src/enemy3d/DamageFlash3D.gd")

## 2026-12-10 退役后实测 samples=103（目标附魔用例把 14 条 × 2 个怪种全算进去了）。
## 取 90 作下限：整段用例没执行时必然跌破，正常波动（改 cases 条数）也留了余量。
const MIN_SAMPLES := 90

var _failures: Array[String] = []
var _samples := 0
var _steps: Array[Callable] = []
var _step_index := 0
var _zombie_enemy: Enemy3D = null
var _fat_enemy: Enemy3D = null


func _ready() -> void:
	if "--enchant-reel" in OS.get_cmdline_user_args():
		set_process(false)
		add_child(preload("res://tests/verification/enchant_impact_reel.gd").new())
		return
	# ⚠ 分步执行：本仓 GDScript 的运行期报错会**中断当前函数**；全串在 `_ready` 里时
	# 中途一处报错会跳过 `_report()` ⇒ headless 场景永远挂着（本仓验收的经典假死）。
	_steps = [
		_check_pool_registration,
		_check_enemy_hit_anchor,
		_check_hit_effect_size_scale,
		_check_metal_contract,
		_check_metal_determinism,
		_check_metal_normal_frame,
		_check_metal_streak_tangent,
		_check_both_light_free,
		_check_collision_free,
		_check_routing_predicate,
		_check_projectile_routing,
		_check_named_monster_hit_sizes,
		_check_enemy_damage_flash,
		_check_damage_flash_mesh_lifetime,
		_check_projectile_explosion_routing,
		_check_enchant_hits,
		_check_target_enchant_hits,
		_check_melee_routing,
		_check_size_linearity,
		_enemy_death_case_begin,
		_tick_wait,
		_tick_wait,
		_enemy_death_case_check,
	]
	_step_index = 0
	set_process(true)


func _process(_delta: float) -> void:
	if _step_index < _steps.size():
		var step: Callable = _steps[_step_index]
		_step_index += 1
		print("HIT_ROUTING_VFX_STEP %d/%d %s" % [_step_index, _steps.size(), step.get_method()])
		step.call()
		return
	set_process(false)
	_report()


func _tick_wait() -> void:
	pass


func _check_enchant_hits() -> void:
	var pool := _pool()
	var rounds := ProjectilePool3D.new()
	add_child(rounds)
	var cases := [{"fate_elements":{"fire":{}}}, {"fate_elements":{"ice":{}}},
		{"fate_elements":{"poison":{}}}, {"chain_lightning":true}, {"bounce_count":1},
		{"homing":true}, {"return_on_hit":true}, {}]
	# Shared prefab contract: all 21 pairs still work when the full surface attributes are sent.
	for first in 7:
		for second in range(first + 1, 7):
			var behavior: Dictionary = cases[second].duplicate(true)
			behavior.merge(cases[first])
			var elements: Dictionary = cases[second].get("fate_elements", {}).duplicate()
			elements.merge(cases[first].get("fate_elements", {}))
			behavior["fate_elements"] = elements
			var shot := rounds.acquire({"behavior": behavior}, Vector3.ZERO)
			# 2026-12-10 起命中件只剩 FX01-21，两件同形件的「双份自证」收缩为单件一轮。
			for kind in [METAL_ID]:
				shot._spawn_effect(kind, Vector3.ZERO, Color.WHITE, 0.55, {"normal": Vector3.UP})
				var hits: Array = pool._active[kind]
				if hits.is_empty():
					_failures.append("双附魔未借出命中件 %s" % kind)
					continue
				var effect := hits.back() as VfxEffectBase3D
				var a := effect.get_node("EnchantImpact") as Sprite3D
				var b := effect.get_node("SecondEnchantImpact") as Sprite3D
				_expect(a.visible and b.visible and a.frame_coords == Vector2i(0, first)
					and b.frame_coords == Vector2i(0, second), "同一发的两种命中轮廓须同时从第零帧播放")
				_expect(a.pixel_size == b.pixel_size and not a.position.is_equal_approx(b.position),
					"双属性动画应平分视觉空间")
				_expect(effect.get_node("Cube0").visible and not effect.get_node("Cube1").visible
					and not effect.get_node("Streak0").visible, "双属性仅保留一颗目标材质碎屑")
				var duration_a: float = VfxMetalSparkHit3D.IMPACT_DURATIONS[first]
				var duration_b: float = VfxMetalSparkHit3D.IMPACT_DURATIONS[second]
				var t := (duration_a + duration_b) * 0.5
				effect._on_tick(t, effect.lifetime)
				_expect(a.visible == (t < duration_a) and b.visible == (t < duration_b),
					"两种命中反馈分别按本属性的时长消退")
				effect._retire()
				_samples += 1
			shot._retire()
	for index in cases.size():
		var shot := rounds.acquire({"behavior": cases[index]}, Vector3.ZERO)
		shot._hit_surface(Vector3.UP, {"normal":Vector3.UP})
		var hits: Array = pool._active[METAL_ID]
		_expect(not hits.is_empty(), "墙面命中必须从池借出")
		if hits.is_empty():
			break
		var effect := hits.back() as VfxEffectBase3D
		var mark := effect.get_node("EnchantImpact") as Sprite3D
		_expect(not effect.get_node("SecondEnchantImpact").visible, "单属性和普通弹清除上次第二属性")
		var enchanted := index < 7
		_expect(mark.visible == enchanted, "复借时按本发开关命中图集")
		_expect(effect.get_node("Cube2").visible != enchanted and effect.get_node("Streak0").visible != enchanted, "附魔用两颗碎屑与单面片")
		if enchanted:
			_expect(mark.frame_coords == Vector2i(0, index), "首属性选择图集行 %d" % index)
			effect._on_tick(effect.lifetime * 0.8, effect.lifetime)
			_expect(mark.frame_coords == Vector2i(4, index), "逐帧冲击推进")
		effect._retire()
		if shot._active:
			shot._retire()
		_samples += 1
	rounds.queue_free()


func _check_target_enchant_hits() -> void:
	var pool := _pool()
	if pool == null:
		_failures.append("目标受击附魔验证缺失 VfxPool")
		return
	var rounds := ProjectilePool3D.new()
	add_child(rounds)
	# 固定期望独立于正式 allowlist。保留项先跑，再复借测普通回退，防残留。
	var cases: Array[Array] = [
		["ice", {"fate_elements": {"ice": {}}}, [1], -1],
		["fire", {"fate_elements": {"fire": {}}}, [], -1],
		["poison", {"fate_elements": {"poison": {}}}, [2], -1],
		["chain lightning", {"chain_lightning": true}, [], -1],
		["homing", {"homing": true}, [5], -1],
		["bounce", {"bounce_count": 1}, [], -1],
		["return", {"return_on_hit": true}, [], -1],
		["lightning element", {"fate_elements": {"lightning": {}}}, [], -1],
		["fire + ice", {"fate_elements": {"fire": {}, "ice": {}}}, [1], -1],
		["ice + poison", {"fate_elements": {"ice": {}, "poison": {}}}, [1, 2], -1],
		["bounce + return", {"bounce_count": 1, "home_on_land": true}, [], -1],
		["ricochet module + bounce", {"bounce_count": 1}, [], 8],
		["ricochet module + fire + poison", {"fate_elements": {"fire": {}, "poison": {}}}, [2], 8],
		["plain", {}, [], -1],
	]
	# 2026-12-10 起僵尸与其它目标借**同一件**；`kind` 循环保留，是为了仍覆盖
	# 「僵尸模型」与「非僵尸模型」两条目标路径（尺寸倍率、贴肉锚点都不同）。
	for kind in ["melee_chaser", NON_ZOMBIE_KIND]:
		var hit_id := METAL_ID
		var target := _spawn_enemy(kind)
		for entry in cases:
			pool.clear_kind(RETIRED_GOO_HIT_ID)
			pool.clear_kind(METAL_ID)
			target.max_hp = 1000
			target.current_hp = 1000
			var label := "%s / %s" % [kind, entry[0]]
			var shot := rounds.acquire({"behavior": entry[1], "direction": Vector3.RIGHT,
				"damage": 10, "visual_id": "mod_bullet_bounce" if entry[3] == 8 else "mod_bullet_standard",
				"target_group": "verify_target_enchant_no_chain_targets"}, target.global_position)
			shot._hit_target(target, {"normal": Vector3.LEFT})
			_expect(target.current_hp == 990, "%s 必须保持实际伤害" % label)
			_expect(pool.active_count(RETIRED_GOO_HIT_ID) == 0, "%s 不应借出已退役的 FX01-20" % label)
			_check_target_hit_visual(pool, hit_id, entry[2], entry[3], label, kind == "melee_chaser")
			if entry[0] == "fire":
				_expect(pool.active_count(VfxPool3D.FX01_FATE_FIRE) == 1,
					"取消命中面片不应影响持续燃烧特效")
			shot.cancel()
		pool.clear_kind(RETIRED_GOO_HIT_ID)
		pool.clear_kind(METAL_ID)
		target.free()

	# 目标吸收、受击触发炮台也不应在同一落点补播已关闭的火焰动画。
	var zombie := _spawn_enemy("melee_chaser")
	zombie.elite_modifier_id = "Elite.BulletEater"
	var absorbed := rounds.acquire({"behavior": {"chain_lightning": true}, "damage": 10}, Vector3.ZERO)
	var hp := zombie.current_hp
	absorbed._hit_target(zombie)
	_expect(zombie.current_hp == hp, "吸收应保持原结算")
	_check_target_hit_visual(pool, METAL_ID, [], -1, "absorbed lightning")
	pool.clear_kind(METAL_ID)
	zombie.elite_modifier_id = ""
	var turret := rounds.acquire({"behavior": {"spawn_turret_on_land": true, "fate_elements": {"fire": {}}}}, Vector3.ZERO)
	turret._hit_target(zombie)
	_expect(turret._turret_active, "目标命中后应继续生成炮台")
	# 炮台仍创建，但不得在绿色喷溅上补播一套落地火花。
	var turret_hits: Array = pool._active.get(METAL_ID, [])
	_samples += 1
	_expect(turret_hits.size() == 1 and turret_hits[0].get_node("ZombieSpray").visible, "炮台创建重复播放火花或未喷溅")
	for item in turret_hits:
		var turret_fx := item as VfxEffectBase3D
		if turret_fx != null:
			var face := turret_fx.get_node_or_null("EnchantImpact") as Sprite3D
			_expect(face == null or not face.visible,
				"炮台落点不应补播已关闭的火焰命中动画")
	turret.cancel()
	pool.clear_kind(RETIRED_GOO_HIT_ID)
	pool.clear_kind(METAL_ID)
	zombie.free()
	_expect(rounds.get_snapshot().active == 0, "命中验证应归还所有子弹")
	rounds.queue_free()


func _check_target_hit_visual(pool: VfxPool3D, hit_id: String, rows: Array, module_row: int, label: String, spray := false) -> void:
	_samples += 1
	var hits: Array = pool._active.get(hit_id, [])
	_expect(hits.size() == 1, "%s 应借出唯一的 %s" % [label, hit_id])
	if hits.size() != 1:
		return
	var effect := hits[0] as VfxEffectBase3D
	var first := effect.get_node("EnchantImpact") as Sprite3D
	var second := effect.get_node("SecondEnchantImpact") as Sprite3D
	var module := effect.get_node("ModuleImpact") as Sprite3D
	var actual_rows: Array[int] = []
	for sprite in [first, second]:
		if sprite.visible:
			actual_rows.append(sprite.frame_coords.y)
	_expect(actual_rows == rows and first.visible == (rows.size() > 0),
		"%s 目标附魔图集行应为 %s，实际 %s" % [label, rows, actual_rows])
	_expect((module.frame_coords.y if module.visible else -1) == module_row,
		"%s 特殊弹种自身的命中动画不应被过滤" % label)
	var count := rows.size() + int(module_row >= 0)
	var visible_cubes := 0
	var visible_streaks := 0
	for i in 5:
		visible_cubes += int(effect.get_node("Cube%d" % i).visible)
	for i in 2:
		visible_streaks += int(effect.get_node("Streak%d" % i).visible)
	var blood := effect.get_node("ZombieSpray") as MeshInstance3D
	_expect(blood.visible == spray, "%s 喷溅路由错误" % label)
	var entry := effect.get_node("ZombieEntry") as MeshInstance3D
	_expect(entry.visible == spray, "%s 正面受击效果复借残留或缺失" % label)
	if spray:
		_expect(entry.global_basis.x.normalized().dot(Vector3.LEFT) > 0.999, "入弹血滴方向相反")
		_expect(entry.global_position.x < blood.global_position.x, "入弹点与背侧顺序错误")
		_expect(not effect.get_node("PistolBurst").visible and visible_cubes == 0 and visible_streaks == 0, "%s 有正面火花残留" % label)
		_expect(blood.global_basis.x.normalized().dot(Vector3.RIGHT) > 0.999, "喷溅未沿入射方向")
		if count == 0:
			_expect(is_equal_approx(effect.lifetime, 0.18), "喷溅时长错误")
			effect._on_tick(0.08, effect.lifetime)
			_expect(entry.visible, "亮芯熄灭后入弹血滴过早消失")
			effect._on_tick(0.131, effect.lifetime)
			_expect(not entry.visible and blood.visible, "前后喷溅应分别收尾")
		return
	_expect(visible_cubes == (5 if count == 0 else maxi(1, 3 - count)) and visible_streaks == (2 if count == 0 else 0),
		"%s 应按保留的动画数恢复普通反馈或保留材质碎屑" % label)
	if count == 0:
		_expect(is_equal_approx(effect.lifetime, 0.32), "%s 应恢复普通受击时长" % label)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _pool() -> VfxPool3D:
	var pools: Array = get_tree().get_nodes_in_group("vfx_pool_3d")
	if not pools.is_empty():
		return pools[0] as VfxPool3D
	return null


func _count_collision_nodes(node: Node) -> int:
	var total := 0
	if node is CollisionObject3D or node is CollisionShape3D:
		total += 1
	for child in node.get_children():
		total += _count_collision_nodes(child)
	return total


## 造一个手动步进的实例（关掉基类 `_process`，只由用例显式调 `_on_tick`）。
func _make_manual(scene: PackedScene, normal: Variant = null, size: float = 1.0) -> VfxEffectBase3D:
	var fx := scene.instantiate() as VfxEffectBase3D
	if fx == null:
		return null
	add_child(fx)
	fx.set_process(false)
	var context: Dictionary = {}
	if normal != null:
		context["normal"] = normal
	fx.activate(Vector3(3.0, 1.0, -2.0), Color(0.58, 0.19, 0.12), size, context)
	return fx


func _snap(fx: VfxEffectBase3D, elapsed: float, total: float) -> Dictionary:
	fx.call("_on_tick", elapsed, total)
	return fx.call("get_presentation_snapshot") as Dictionary


# ---------------------------------------------------------------- 池注册
func _check_pool_registration() -> void:
	var pool := _pool()
	if pool == null:
		_failures.append("VfxPool 缺失，命中特效分流用例未执行")
		return
	_samples += 1
	_expect(VfxPool3D.has_effect(VfxPool3D.FX01_METAL_SPARK_HIT), "池未注册 FX01-21 VFX-METAL-SPARK-HIT-3D")
	# ⚠ 反向断言：退役必须**真的退掉**。少这一条的话，「常量删了但注册表还留着 preload」这类
	# 半退状态会因为没人借而照样全绿，直到某天有人按老 AssetID 借出、才发现文件已被删。
	_expect(not VfxPool3D.has_effect(RETIRED_GOO_HIT_ID),
		"已退役的 FX01-20 `%s` 仍可从池借出 ⇒ 退役没做干净" % RETIRED_GOO_HIT_ID)
	var pool_script: Script = load("res://src/vfx/VfxPool3D.gd")
	var constants: Dictionary = pool_script.get_script_constant_map() if pool_script != null else {}
	_expect(not constants.has("FX01_GOO_HIT"),
		"VfxPool3D 仍保留 FX01_GOO_HIT 常量 ⇒ 退役没做干净")
	_expect(VfxPool3D.FX01_METAL_SPARK_HIT == METAL_ID,
		"FX01_METAL_SPARK_HIT 常量不是 %s：%s" % [METAL_ID, VfxPool3D.FX01_METAL_SPARK_HIT])


# ---------------------------------------------------------------- B0 FX01-21 确定性
## 脚本内不得有 `randf()`：同一 elapsed 两次求值必须逐位相同（池化复借才不会漂）。
## 2026-12-10 之前这条验的是 FX01-20（已随账本一并退役）；同一条契约现在只落在唯一的命中件上。
func _check_metal_determinism() -> void:
	var fx := _make_manual(METAL_SCENE, null, 1.0)
	if fx == null:
		_failures.append("FX01-21 确定性用例实例化失败")
		return
	_samples += 1
	var first := _snap(fx, 0.11, EXPECTED_METAL_LIFETIME)
	var second := _snap(fx, 0.11, EXPECTED_METAL_LIFETIME)
	_expect(
		is_equal_approx(
			float(first.get("cube_pos_max_y", 0.0)), float(second.get("cube_pos_max_y", 0.0))
		)
		and is_equal_approx(
			float(first.get("cube_scale_max_x", 0.0)), float(second.get("cube_scale_max_x", 0.0))
		)
		and is_equal_approx(
			float(first.get("streak_length_max", 0.0)), float(second.get("streak_length_max", 0.0))
		),
		"同一 elapsed 两次求值不一致 ⇒ 脚本里混进了随机源（逐位可复现是硬契约）"
	)
	# 对照：不同 elapsed 必须**不同**（否则上一条可能是因为「怎么算都一样」而假绿）
	var third := _snap(fx, 0.02, EXPECTED_METAL_LIFETIME)
	_expect(
		not is_equal_approx(
			float(second.get("cube_pos_max_y", 0.0)), float(third.get("cube_pos_max_y", 0.0))
		),
		"对照失效：0.02 与 0.11 的方块外推量相同 ⇒ 上一条的确定性判据没有辨别力"
	)
	fx.free()


# ---------------------------------------------------------------- B1 FX01-21 契约
func _check_metal_contract() -> void:
	var fx := _make_manual(METAL_SCENE, Vector3.UP)
	if fx == null:
		_failures.append("FX01-21 Prefab 根节点不是 VfxEffectBase3D")
		return
	_samples += 1
	var snapshot: Dictionary = fx.call("get_presentation_snapshot")
	_expect(String(snapshot.get("asset_id", "")) == METAL_ID,
		"AssetID 不正确：%s" % snapshot.get("asset_id", ""))
	_expect(String(snapshot.get("asset_version", "")) == EXPECTED_METAL_VERSION,
		"版本不是 %s：%s" % [EXPECTED_METAL_VERSION, snapshot.get("asset_version", "")])
	_expect(is_equal_approx(float(snapshot.get("lifetime", 0.0)), EXPECTED_METAL_LIFETIME),
		"寿命应为 %.2fs：%.3f" % [EXPECTED_METAL_LIFETIME, float(snapshot.get("lifetime", 0.0))])
	# 业主指定「4-5 颗 + 2 根金色火星」⇒ 刻意少量
	_expect(int(snapshot.get("cube_count", 0)) == EXPECTED_METAL_CUBES,
		"白方块数应为 %d：%d" % [EXPECTED_METAL_CUBES, int(snapshot.get("cube_count", 0))])
	_expect(int(snapshot.get("streak_count", 0)) == EXPECTED_METAL_STREAKS,
		"金色火星数应为 %d：%d" % [EXPECTED_METAL_STREAKS, int(snapshot.get("streak_count", 0))])
	for node_name in ["Cube0", "Cube4", "Streak0", "Streak1"]:
		_expect(fx.get_node_or_null(node_name) != null, "缺少节点：%s" % node_name)
	# 白方块 + 金火星
	var cube_color := snapshot.get("cube_color", Color.BLACK) as Color
	_expect(cube_color.r > 0.75 and cube_color.g > 0.75 and cube_color.b > 0.7,
		"白方块基色不白：%s" % str(cube_color))
	var streak_color := snapshot.get("streak_color", Color.BLACK) as Color
	_expect(streak_color.r > 0.9 and streak_color.g > 0.6 and streak_color.b < 0.45,
		"火星不是金色：%s" % str(streak_color))
	# 高频件刻意无灯
	_expect(not bool(snapshot.get("has_light", true)), "FX01-21 不该带灯（高频件，见脚本头）")
	_expect(bool(snapshot.get("consumes_normal", false)), "FX01-21 必须消费 context.normal")
	fx.free()


# ---------------------------------------------------------------- B2 FX01-21 法线坐标系
## 白方块必须**沿法线向外**飞：喂不同法线 ⇒ 世界方向必须跟着换（真的消费了它）。
func _check_metal_normal_frame() -> void:
	var up_fx := _make_manual(METAL_SCENE, Vector3.UP)
	if up_fx == null:
		_failures.append("FX01-21 法线用例实例化失败")
		return
	_samples += 1
	var up_mid := _snap(up_fx, EXPECTED_METAL_LIFETIME * 0.7, EXPECTED_METAL_LIFETIME)
	_expect(float(up_mid.get("cube_pos_max_y", 0.0)) > 0.05,
		"法线=上时白方块没有向上飞：最高局部 y=%.4f" % float(up_mid.get("cube_pos_max_y", 0.0)))
	up_fx.free()

	# 对照：法线改成 +X ⇒ 同一批方块在世界里必须朝 +X 走，且局部 y 仍为正
	var side_normal := Vector3.RIGHT
	var side_fx := _make_manual(METAL_SCENE, side_normal)
	if side_fx == null:
		_failures.append("FX01-21 法线对照用例实例化失败")
		return
	_samples += 1
	side_fx.call("_on_tick", EXPECTED_METAL_LIFETIME * 0.7, EXPECTED_METAL_LIFETIME)
	var cube_nodes: Array[Node] = []
	for child in side_fx.get_children():
		if child.name.begins_with("Cube"):
			cube_nodes.append(child)
	var aligned := 0
	for node in cube_nodes:
		var cube := node as Node3D
		var offset := cube.global_position - side_fx.global_position
		if offset.length() > 0.01 and offset.normalized().dot(side_normal) > 0.5:
			aligned += 1
	_expect(aligned >= cube_nodes.size() - 1,
		"对照失效：法线改成 +X 后只有 %d/%d 颗方块朝 +X 飞 ⇒ 法线没被真正消费"
		% [aligned, cube_nodes.size()])
	side_fx.free()


# ---------------------------------------------------------------- B3 火星落在切平面
## 「打击到金属」的读法关键：金色火星**擦着表面走**（落在切平面内），不是往法线方向射。
func _check_metal_streak_tangent() -> void:
	for normal in [Vector3.UP, Vector3.RIGHT, Vector3(0.4, 0.6, 0.7).normalized()]:
		var fx := _make_manual(METAL_SCENE, normal)
		if fx == null:
			_failures.append("FX01-21 切平面对照用例实例化失败")
			return
		_samples += 1
		var snapshot := _snap(fx, EXPECTED_METAL_LIFETIME * 0.5, EXPECTED_METAL_LIFETIME)
		var dot_max := float(snapshot.get("streak_normal_dot_max", 1.0))
		_expect(dot_max <= EXPECTED_STREAK_NORMAL_DOT_MAX,
			"法线 %s：火星不在切平面内（|方向·法线| 最大 %.4f > %.2f）"
			% [str(normal), dot_max, EXPECTED_STREAK_NORMAL_DOT_MAX])
		# 长条确实在「拉长」
		var stretch := (
			float(snapshot.get("streak_length_max", 0.0))
			/ maxf(0.0001, float(_snap(fx, 0.0, EXPECTED_METAL_LIFETIME).get("streak_length_max", 0.0)))
		)
		_expect(stretch >= EXPECTED_STREAK_STRETCH_MIN,
			"法线 %s：火星没有拉长（末端/起点 = %.3f < %.1f）"
			% [str(normal), stretch, EXPECTED_STREAK_STRETCH_MIN])
		fx.free()


# ---------------------------------------------------------------- B4 无灯
func _check_both_light_free() -> void:
	# 2026-12-10 起只剩一件命中件；函数名沿用是为了不改 _steps 里那条记录的语义。
	for entry in [[METAL_SCENE, METAL_ID]]:
		var packed: PackedScene = entry[0]
		var asset_id := String(entry[1])
		var count := 0
		var fx := packed.instantiate()
		for node in _walk(fx):
			if node is OmniLight3D or node is SpotLight3D or node is DirectionalLight3D:
				count += 1
		_expect(count == 0, "%s 内出现 %d 盏灯（高频命中件刻意无灯）" % [asset_id, count])
		fx.free()
		_samples += 1


func _walk(node: Node) -> Array[Node]:
	var result: Array[Node] = [node]
	for child in node.get_children():
		result.append_array(_walk(child))
	return result


# ---------------------------------------------------------------- B5 无碰撞体
func _check_collision_free() -> void:
	for entry in [[METAL_SCENE, METAL_ID]]:
		var packed: PackedScene = entry[0]
		var asset_id := String(entry[1])
		var effect := packed.instantiate()
		var collisions := _count_collision_nodes(effect)
		_expect(collisions == 0, "%s 内出现碰撞体 %d 个（特效必须纯视觉）" % [asset_id, collisions])
		effect.free()
		_samples += 1


# ---------------------------------------------------------------- C1 分流判据
func _check_routing_predicate() -> void:
	if ENEMY_SCENE == null:
		_failures.append("敌人场景未加载，分流判据用例未执行")
		return
	# ⚠ 反向钉住：FX01-20 退役后，**僵尸专属的受击入口必须已从 Enemy3D 删除**。
	# 少这一条的话，以后有人恢复一个同名方法不会立刻变红 —— 而 `Projectile3D` 那边只要有人
	# 顺手接回去，僵尸就会静默换回另一件，而其它断言（件数、寿命、尺寸）全都照样绿。
	var enemy_script: Script = load("res://src/enemy3d/Enemy3D.gd")
	var method_names: Array = []
	if enemy_script != null:
		for entry: Dictionary in enemy_script.get_script_method_list():
			method_names.append(String(entry.get("name", "")))
	_samples += 1
	_expect(not method_names.has("uses_goo_hit_burst"),
		"Enemy3D 仍保留 uses_goo_hit_burst() ⇒ 受击分流入口没退掉")
	for kind in ZOMBIE_KINDS:
		var enemy := _spawn_enemy(kind)
		if enemy == null:
			_failures.append("%s 实例化失败" % kind)
			continue
		_samples += 1
		_expect(enemy.is_zombie_family(), "%s 未归类为僵尸" % kind)
		enemy.global_position = Vector3(8, -1176, 4)
		var center := enemy.global_position + Vector3.UP * enemy.get_world_body_height() * 0.55
		for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3(1, 0, 1).normalized()]:
			var anchors := enemy.spray_anchors(center - axis * 0.6, axis)
			var exit := anchors[1]
			_expect((anchors[0] - center).dot(axis) < -0.01 and absf(anchors[0].y - center.y) < 0.01, "%s 入弹点没有贴在正面" % kind)
			_expect((exit - center).dot(axis) > 0.01 and absf(exit.y - center.y) < 0.01, "%s 出血点未在背侧 %s → %s" % [kind, axis, exit - center])
		# 死亡侧口径不变（与本轮退役无关，一并守住）
		_expect(enemy.uses_no_corpse_death(), "%s 死亡后不该留尸体 / 不该播倒地动画" % kind)
		enemy.free()
	# 反例：不属于三兄弟的怪种
	var other := _spawn_enemy(NON_ZOMBIE_KIND)
	if other == null:
		_failures.append("%s 实例化失败" % NON_ZOMBIE_KIND)
		return
	_samples += 1
	_expect(not other.uses_no_corpse_death(), "%s 不应在「无尸体」名单里（只有僵尸三兄弟）" % NON_ZOMBIE_KIND)
	other.free()


func _spawn_enemy(kind: String) -> Enemy3D:
	var enemy := ENEMY_SCENE.instantiate() as Enemy3D
	if enemy == null:
		return null
	add_child(enemy)
	enemy.set_physics_process(false)
	enemy.configure_from_enemy_data({"enemy_type": kind, "name": kind})
	return enemy


# ---------------------------------------------------------------- C1b 贴肉落点（打在怪身上）
## 业主（同轮）：「受击的盒子**没有贴着模型**，碰撞盒里陷进去坐标大概 **0.2 米**」。
##
## ⚠ 本用例的判据**不是**「下沉量 == 0.2m」—— 那只是业主给的初估，且实测**不够**：
## 碰撞壳是**玩法口径的圆柱**（世界半径 0.714 / 0.770 / 0.770，各向同性），
## 而模型是**各向异性**的（小僵尸模型半宽 0.448×0.334、胖子僵尸 1.839×0.712）。
## 只退 0.2m 时，小僵尸从正面打仍差 **0.182m**、警察僵尸差 **0.236m**。
##
## 真正的判据是「**落点落在模型身上**」，用真渲染/探针量出来的口径直接钉：
##   对三只僵尸 × 8 个水平方向 + 1 个越顶，落点必须**位于模型可视件包围盒内**
##   （或距盒面 ≤ 3cm 的浮点余量）。这才是业主看到的「贴在身上 / 悬空」。
##
## 另两条纪律：
##   ① 换一条法线 ⇒ 落点必须跟着换（否则说明法线参数没被真正用上）；
##   ② 零法线走兜底（「怪体中心 → 命中点」），落点必须仍在模型内。
func _check_enemy_hit_anchor() -> void:
	if ENEMY_SCENE == null:
		_failures.append("敌人场景未加载，贴肉落点用例未执行")
		return
	for kind in ZOMBIE_KINDS:
		var enemy := _spawn_enemy(kind)
		if enemy == null:
			_failures.append("贴肉落点用例：%s 实例化失败" % kind)
			continue
		enemy.global_position = Vector3(10.0, -1176.0, 5.0)
		enemy.rotation = Vector3.ZERO
		_samples += 1
		# ⚠ 同步执行、不 await：分步执行器 `_process` 不会等协程，
		# 一旦在这里挂起，循环会跟后面的步骤交错，测量时机就不可控了。
		# 也让「测试量包围盒」与「实现缓存包围盒」落在同一帧、同一姿势上。
		_assert_anchor_on_body(enemy, kind)
		enemy.queue_free()


## 逐方向验「落点是否在模型身上」。方向取 8 个水平角 + 1 个越顶 ——
## 圆柱壳各向同性、模型各向异性，「正面贴住了」不代表「侧面也贴住了」。
func _assert_anchor_on_body(enemy: Enemy3D, kind: String) -> void:
	# 碰撞柱世界半径/高度（含 Enemy3D 的缩放）——模拟弹体打到的壳面
	var local_r := 0.0
	var local_h := 0.0
	var shape: Shape3D = null
	if enemy.collision_shape != null:
		shape = enemy.collision_shape.shape
	if shape is CylinderShape3D:
		local_r = (shape as CylinderShape3D).radius
		local_h = (shape as CylinderShape3D).height
	var world_r := local_r * enemy.scale.x
	var world_h := local_h * enemy.scale.y
	var aim_y := enemy.global_position.y + world_h * 0.55
	# ⚠ 判据用**命中高度那一层**的横截面，不是整只怪的包围盒 —— 理由同实现：
	# 整盒会被头顶 / 脚部的宽件撑大，「在盒内」因此偏松、与观感对不上。
	var box := _model_slab_aabb(enemy, aim_y)
	if box.size.length_squared() < 0.001:
		_failures.append("%s：量不到命中高度那一层的模型横截面，贴肉用例无效" % kind)
		return

	var worst := 0.0
	var worst_dir := ""
	var deepest := 0.0
	var deepest_dir := ""
	var probes: Array[Vector3] = []
	for i in 8:
		var angle := float(i) / 8.0 * TAU
		probes.append(Vector3(sin(angle), 0.0, cos(angle)))
	probes.append(Vector3.UP)
	for outward in probes:
		var horizon := Vector3(outward.x, 0.0, outward.z)
		var hull_point := Vector3(enemy.global_position.x, aim_y, enemy.global_position.z)
		if horizon.length_squared() > 0.0001:
			hull_point += horizon.normalized() * world_r
		else:
			hull_point.y = enemy.global_position.y + world_h * 0.5
		var anchored := enemy.hit_effect_anchor(hull_point, outward)
		var gap := _outside_gap(box, anchored)
		if gap > worst:
			worst = gap
			worst_dir = str(outward.snappedf(0.01))
		# 反侧不变式：新落点**不许比原始壳面命中点更深**
		# （壳面本来就在模型里时不该再推；只允许咬入量那点余量）
		var over := _inside_depth(box, anchored) - _inside_depth(box, hull_point)
		if over > deepest:
			deepest = over
			deepest_dir = str(outward.snappedf(0.01))
	_expect(worst <= EXPECTED_HIT_INSET_BITE_TOLERANCE,
		"%s：受击特效仍悬在模型外（最差方向 %s 距模型 %.3f m，容差 %.2f）"
		% [kind, worst_dir, worst, EXPECTED_HIT_INSET_BITE_TOLERANCE])
	_expect(deepest <= EXPECTED_HIT_INSET_BITE_TOLERANCE,
		"%s：贴肉把落点推得比原来更深 %.3f m（方向 %s，容差 %.2f）⇒ 会读成「从肚子里炸」"
		% [kind, deepest, deepest_dir, EXPECTED_HIT_INSET_BITE_TOLERANCE])
	# 方向对照：换法线必须换落点。
	# ⚠ **必须带前提**：只有当原始壳面命中点在模型**外面**时，「换法线 ⇒ 落点变」才是有效判据。
	# 命中点本来就在模型里时（碰撞柱比模型窄的那一侧 —— 胖子僵尸现在就属于这种：壳世界半径
	# 0.616 而模型半宽远大于它），贴肉量为 0、落点原地不动，两条法线给出同一个点 ——
	# 那是**正确行为**，不是「法线没被消费」。测试第一次没加这个前提就误报了。
	var base_point := enemy.global_position + Vector3(0, world_h * 0.55, 0) + Vector3.FORWARD * world_r
	var base_outside := _outside_gap(box, base_point) > 0.05
	var right_anchor := enemy.hit_effect_anchor(base_point, Vector3.RIGHT)
	if base_outside:
		var up_anchor := enemy.hit_effect_anchor(base_point, Vector3.UP)
		_expect(not is_equal_approx(right_anchor.y, up_anchor.y),
			"%s：换一条法线后落点没变 ⇒ 法线参数没被真正消费" % kind)
		# 零法线兜底：兜底方向走「怪体中心 → 命中点」，落点仍必须落在模型身上
		var fallback := enemy.hit_effect_anchor(base_point, Vector3.ZERO)
		_expect(_outside_gap(box, fallback) <= EXPECTED_HIT_INSET_BITE_TOLERANCE,
			"%s：零法线兜底的落点跑到模型外（差 %.3f m）" % [kind, _outside_gap(box, fallback)])
		# 反向对照（防「怎么算都算在盒内」的假绿）：把命中点沿外法线**推远**，
		# 贴肉量必须跟着变大 —— 写死常量的实现过不了这条。
		var far_point := base_point + Vector3.FORWARD * world_r * 2.0
		var far_anchor := enemy.hit_effect_anchor(far_point, Vector3.FORWARD)
		_expect(far_anchor.distance_to(far_point) > right_anchor.distance_to(base_point) + 0.05,
			"%s：命中点被推远后，贴肉量没有跟着变大 ⇒ 判据没有辨别力" % kind)
	else:
		# 命中点已在模型内（碰撞柱比模型窄的那一侧）⇒ 这一侧的正确行为是**原地不动**：
		# 不许再往里推（推了就读成「从肚子里炸」）。法线不同不会改变这个结论，
		# 所以这里钉的是「没被推走」，而不是「换法线要变」。
		_expect(right_anchor.distance_to(base_point) <= EXPECTED_HIT_INSET_BITE_TOLERANCE,
			"%s：命中点已在模型内，贴肉却又把它推走了 %.3f m"
			% [kind, right_anchor.distance_to(base_point)])


## 模型可视件的世界包围盒 —— **滤掉隐藏件**（占位件 _core/_shell/_appendages 在挂上正式
## 模型后会被隐藏，但网格数据还在；不滤会把盒子撑到 2.6 倍，让「在不在身上」判成全在）。
func _model_world_aabb(root: Node) -> AABB:
	var box := AABB()
	var has := false
	for node in _walk(root):
		var mesh_node := node as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		if not mesh_node.is_visible_in_tree():
			continue
		var world := mesh_node.global_transform * mesh_node.get_aabb()
		if not has:
			box = world
			has = true
		else:
			box = box.merge(world)
	return box


## 点在 AABB 内的**埋深**（到最近一个面的距离）；在盒外返回 0
func _inside_depth(box: AABB, point: Vector3) -> float:
	if _outside_gap(box, point) > 0.0:
		return 0.0
	var lower := box.position
	var upper := box.position + box.size
	return minf(
		minf(point.x - lower.x, upper.x - point.x),
		minf(minf(point.y - lower.y, upper.y - point.y), minf(point.z - lower.z, upper.z - point.z))
	)


## 「命中盒」：**X/Z 取命中高度那一层的横截面**，**Y 用整只怪的全高**。
## 与实现 `_visual_local_hit_box()` 同一口径 —— 验收与实现必须量同一个盒子，
## 否则会出现「解析说贴住了、画面里明显在外面」这种对不上的结论（本项目真遇到过）。
##
## 两个空间各取所需：
##   · X/Z 用横截面 ⇒ 不被头顶 / 脚部的宽件撑大（那会让「在盒内」偏松、与观感对不上）；
##   · Y 用全高     ⇒ 沿斜法线退让后落点会自然落到更低那一层躯干上，那是**正常**的
##                    （贴肉是沿法线走，不是沿水平面走），用薄带判会把它误报成「跑到盒外」。
func _model_slab_aabb(enemy: Enemy3D, world_y: float) -> AABB:
	var band := 0.30 * enemy.scale.y
	var min_x := INF
	var min_z := INF
	var max_x := -INF
	var max_z := -INF
	var min_y := INF
	var max_y := -INF
	for node in _walk(enemy):
		var mesh_node := node as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		if not mesh_node.is_visible_in_tree():
			continue
		var world := mesh_node.global_transform * mesh_node.get_aabb()
		min_y = minf(min_y, world.position.y)
		max_y = maxf(max_y, world.position.y + world.size.y)
		if world.position.y + world.size.y < world_y - band or world.position.y > world_y + band:
			continue
		min_x = minf(min_x, world.position.x)
		min_z = minf(min_z, world.position.z)
		max_x = maxf(max_x, world.position.x + world.size.x)
		max_z = maxf(max_z, world.position.z + world.size.z)
	if min_x > max_x or min_z > max_z:
		return AABB()
	return AABB(
		Vector3(min_x, min_y, min_z),
		Vector3(
			maxf(0.001, max_x - min_x),
			maxf(0.001, max_y - min_y),
			maxf(0.001, max_z - min_z)
		)
	)


## 点离 AABB 还有多远（在盒内 = 0）
func _outside_gap(box: AABB, point: Vector3) -> float:
	var lower := box.position
	var upper := box.position + box.size
	var clamped := Vector3(
		clampf(point.x, lower.x, upper.x),
		clampf(point.y, lower.y, upper.y),
		clampf(point.z, lower.z, upper.z),
	)
	return (point - clamped).length()


# ---------------------------------------------------------------- C1c 命中特效整体放大 50%
## 业主 2026-10-15：「**击中僵尸的受击特效，放大 50%**，包括胖子僵尸的；**击中普通物品的也放大 50%**」。
##
## 2026-12-10 僵尸受击件退役后，这两句话合流成**同一个旋钮**：`HIT_EFFECT_SIZE_SCALE` 写在金属火星
## 那组基准上，全部目标（含僵尸三兄弟）都从它派生 ⇒ 不再有「只放大了其中一条路」的可能。
## 所以这里只需验「那一组基准确实 ×1.5」，外加一条「僵尸的粒子倍率仍生效」（`hit_effect_size_scale`）。
func _check_hit_effect_size_scale() -> void:
	_samples += 1
	var scale_now := float(PROJECTILE_SCRIPT.HIT_EFFECT_SIZE_SCALE)
	_expect(is_equal_approx(scale_now, EXPECTED_HIT_EFFECT_SIZE_SCALE),
		"命中特效整体倍率应为 %.2f：%.4f" % [EXPECTED_HIT_EFFECT_SIZE_SCALE, scale_now])
	# 金属火星那组（= 打普通物品 / 墙面 / 地面 / 反弹 / 链电 / 全部怪种）必须真的被倍率乘上。
	# ⚠ 逐项直接读常量，**不用** `PROJECTILE_SCRIPT.get("名字")` —— GDScript 的 `get()` 是
	# 非静态方法，对脚本类直接调用会解析失败（本用例第一版就栽在这）。
	_check_scaled(
		"METAL_SPARK_SIZE_TARGET", PROJECTILE_SCRIPT.METAL_SPARK_SIZE_TARGET,
		BASE_METAL_SPARK_TARGET, scale_now
	)
	_check_scaled(
		"METAL_SPARK_SIZE_SURFACE", PROJECTILE_SCRIPT.METAL_SPARK_SIZE_SURFACE,
		BASE_METAL_SPARK_SURFACE, scale_now
	)
	_check_scaled(
		"METAL_SPARK_SIZE_BOUNCE", PROJECTILE_SCRIPT.METAL_SPARK_SIZE_BOUNCE,
		BASE_METAL_SPARK_BOUNCE, scale_now
	)
	_check_scaled(
		"METAL_SPARK_SIZE_CHAIN", PROJECTILE_SCRIPT.METAL_SPARK_SIZE_CHAIN,
		BASE_METAL_SPARK_CHAIN, scale_now
	)
	# 僵尸的「粒子大一档」仍在：`hit_effect_size_scale()` 对僵尸三兄弟返回 2.0。
	# 这条与「选哪件资产」无关，退役后照旧要守住（否则僵尸的命中会突然变成和其它怪一样小）。
	var zombie := _spawn_enemy("melee_chaser")
	if zombie != null:
		_samples += 1
		_expect(is_equal_approx(zombie.hit_effect_size_scale(), 2.0),
			"僵尸的命中粒子倍率不再是 2.0（实测 %.2f）⇒ 退役顺手把「大一号」也删掉了"
			% zombie.hit_effect_size_scale())
		zombie.free()
	# 胖子僵尸必须在这个名单里（业主「包括胖子僵尸的」）
	_expect(Enemy3D.ZOMBIE_KINDS.has("fat_zombie03"),
		"胖子僵尸不在 ZOMBIE_KINDS 里 ⇒「包括胖子僵尸」不成立")


## 单项：实际值是否等于「倍率作用前的基准 × **验收侧硬编码的倍率**」。
##
## ⚠ 期望值**不能**用被测脚本自己报的 `HIT_EFFECT_SIZE_SCALE` 去乘 —— 那样倍率写错时
## 两边一起动、断言照样绿。反向对照实测过：把倍率改成 1.0 时，
## 「基准 × scale_now」这种写法**一次都没红**（只有单独那条 `scale_now == 1.5` 抓住了它）。
## 这里一律用 `EXPECTED_HIT_EFFECT_SIZE_SCALE`，让两个错各自独立暴露。
func _check_scaled(label: String, actual: float, base: float, _scale_now: float) -> void:
	var wanted := base * EXPECTED_HIT_EFFECT_SIZE_SCALE
	_expect(is_equal_approx(actual, wanted),
		"%s 应为基础 %.2f × %.2f = %.4f，实测 %.4f"
		% [label, base, EXPECTED_HIT_EFFECT_SIZE_SCALE, wanted, actual])


# ---------------------------------------------------------------- C1d（已退役）
## 原先这里钉「近战僵尸档 `ZOMBIE_HIT_BASE_SIZE` 与枪击僵尸档的比例落在 1.0~1.5」。
## 2026-12-10 僵尸受击件退役、近战改走 FX01-05 后，僵尸不再有独立尺寸档，
## 这条判据失去对照物 ⇒ 整段删除。近战尺寸的正确性由 `_check_named_monster_hit_sizes`
## 的硬编码期望值（僵尸 1.76 / 其它 0.88）继续守住。


# ---------------------------------------------------------------- C2 枪击路由
func _check_projectile_routing() -> void:
	var pool := _pool()
	if pool == null:
		_failures.append("VfxPool 缺失，枪击路由用例未执行")
		return
	var projectile := PROJECTILE_SCRIPT.new() as Projectile3D
	if projectile == null:
		_failures.append("Projectile3D 实例化失败")
		return
	add_child(projectile)
	projectile.set_physics_process(false)
	projectile.bullet_color = Color(0.45, 0.88, 1.0)

	# ① 打中小僵尸 ⇒ 与其它目标**同一件** FX01-21（僵尸专属件已退役）
	var zombie := _spawn_enemy("melee_chaser")
	var retired_before := pool.active_count(RETIRED_GOO_HIT_ID)
	var metal_before := pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT)
	projectile.call("_spawn_hit_effect", zombie, 0.55, {"normal": Vector3.RIGHT})
	_samples += 1
	_expect(pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT) == metal_before + 1,
		"打中小僵尸未借出 FX01-21（%d → %d）"
		% [metal_before, pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT)])
	_expect(pool.active_count(RETIRED_GOO_HIT_ID) == retired_before,
		"打中小僵尸仍借出已退役的 FX01-20")
	# 贴肉：借出的那件必须**落在僵尸的模型上**，而不是停在碰撞壳表面（业主：「没有贴着模型」）。
	# ⚠ 判据是「在模型包围盒内」，不是「退了正好 0.2m」—— 退让量是按模型体型现算的，三只怪各不相同。
	var metal_bucket: Array = pool._active.get(VfxPool3D.FX01_METAL_SPARK_HIT, [])
	_expect(not metal_bucket.is_empty(), "枪击路由用例：借出的僵尸命中件读不到")
	if not metal_bucket.is_empty():
		var pooled := metal_bucket.back() as VfxEffectBase3D
		if pooled == null:
			_failures.append("枪击路由用例：借出的僵尸命中件不是 VfxEffectBase3D")
		else:
			var body_box := _model_world_aabb(zombie)
			var gap := _outside_gap(body_box, pooled.global_position)
			_expect(gap <= EXPECTED_HIT_INSET_BITE_TOLERANCE,
				"借出的僵尸命中件没落在模型身上（距模型 %.3f m，落点 %s）"
				% [gap, str(pooled.global_position)])
			# 反向对照：**当原始出生点在模型外时**，必须确实往里收了 ——
			# 「原地不动」也能满足「在盒内」（弹体本来就打得很近时），所以这条要带前提，
			# 否则会误报（本用例第一次就是栽在这个无条件断言上）。
			var raw_gap := _outside_gap(body_box, projectile.global_position)
			if raw_gap > 0.05:
				_expect(
					pooled.global_position.distance_to(projectile.global_position) > 0.05,
					"原始出生点在模型外 %.3f m，却完全没做贴肉收进" % raw_gap
				)

	# ② 对照：打中召唤者 ⇒ 同一件 FX01-21（不再有第二件可借）
	var other := _spawn_enemy(NON_ZOMBIE_KIND)
	retired_before = pool.active_count(RETIRED_GOO_HIT_ID)
	metal_before = pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT)
	projectile.call("_spawn_hit_effect", other, 0.55, {})
	_samples += 1
	_expect(pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT) == metal_before + 1,
		"打中召唤者未借出 FX01-21（%d → %d）"
		% [metal_before, pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT)])
	_expect(pool.active_count(RETIRED_GOO_HIT_ID) == retired_before,
		"对照失效：打中召唤者借了已退役的 FX01-20")

	# ③ 对照：打在墙面上（`_hit_surface` 那条路）⇒ 同一件
	retired_before = pool.active_count(RETIRED_GOO_HIT_ID)
	metal_before = pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT)
	projectile.call("_hit_surface", Vector3.UP, {})
	_samples += 1
	_expect(pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT) == metal_before + 1,
		"打墙面未借出 FX01-21（%d → %d）"
		% [metal_before, pool.active_count(VfxPool3D.FX01_METAL_SPARK_HIT)])
	_expect(pool.active_count(RETIRED_GOO_HIT_ID) == retired_before,
		"对照失效：打墙面借了已退役的 FX01-20")

	pool.clear_kind(RETIRED_GOO_HIT_ID)
	pool.clear_kind(VfxPool3D.FX01_METAL_SPARK_HIT)
	zombie.free()
	other.free()
	projectile.queue_free()


func _check_named_monster_hit_sizes() -> void:
	var pool := _pool()
	if pool == null:
		return
	var projectile := PROJECTILE_SCRIPT.new() as Projectile3D
	add_child(projectile)
	projectile.set_physics_process(false)
	var player := (load("res://scenes/Player3D.tscn") as PackedScene).instantiate() as Player3D
	add_child(player)
	player.set_physics_process(false)
	player.melee_combat._combo_index = 0
	# 期望值硬编码（2026-12-10 起僵尸不再有专属档，全部从金属火星档派生）：
	#   枪击 = 0.34 × 1.5（整体倍率）= 0.51；僵尸三兄弟与炸弹果再 × 2.0（`hit_effect_size_scale`）= 1.02。
	#   近战 = (0.88 + 0.18 × 0) × 暴击 1.0 = 0.88；僵尸三兄弟与炸弹果再 × 2.0 = 1.76。
	# ⚠ 僵尸那三行原来写的是 1.122 / 1.26（绿件的 ×1.10 与近战独立档），本轮随件退役一并改为 1.02 / 1.76。
	var cases := [
		["melee_chaser", 1.02, 1.76],
		["ranged_caster", 1.02, 1.76],
		["fat_zombie03", 1.02, 1.76],
		["exploder", 1.02, 1.76],
		["exploder_strong", 1.02, 1.76],
		["summoner", 0.51, 0.88],
		["egt_pinhead", 0.51, 0.88],
	]
	for entry: Array in cases:
		var enemy := _spawn_enemy(entry[0])
		var gun_id := VfxPool3D.FX01_METAL_SPARK_HIT
		var melee_id := VfxPool3D.FX01_MELEE_IMPACT
		pool.clear_kind(gun_id)
		projectile._spawn_hit_effect(enemy, PROJECTILE_SCRIPT.METAL_SPARK_SIZE_TARGET)
		_check_borrowed_hit_size(pool, gun_id, entry[1], "%s 枪击" % entry[0])
		pool.clear_kind(gun_id)
		pool.clear_kind(melee_id)
		player.melee_combat._spawn_hit_feedback(enemy, {})
		_check_borrowed_hit_size(pool, melee_id, entry[2], "%s 近战" % entry[0])
		pool.clear_kind(melee_id)
		enemy.free()
	player.queue_free()
	projectile.queue_free()


func _check_borrowed_hit_size(pool: VfxPool3D, id: StringName, expected: float, label: String) -> void:
	var active: Array = pool._active.get(id, [])
	_samples += 1
	_expect(active.size() == 1 and is_equal_approx(active[0].effect_size, expected),
		"%s 未借出尺寸为 %.3f 的 %s" % [label, expected, id])


func _check_enemy_damage_flash() -> void:
	var hit := _spawn_enemy("melee_chaser")
	var neighbor := _spawn_enemy("melee_chaser")
	var meshes := hit.avatar._damage_flash_meshes()
	var neighbor_meshes := neighbor.avatar._damage_flash_meshes()
	_samples += 1
	_expect(not meshes.is_empty() and not neighbor_meshes.is_empty(), "闪红素材缺失")
	if not meshes.is_empty() and not neighbor_meshes.is_empty():
		var mesh := meshes[0] as MeshInstance3D
		var neighbor_mesh := neighbor_meshes[0] as MeshInstance3D
		var old_overlay := mesh.material_overlay
		hit.take_projectile_damage(1)
		_expect(mesh.material_overlay != old_overlay and mesh.get_instance_shader_parameter("hit_flash") == 1.0,
			"真实枪击命中没有启动闪红")
		_expect(neighbor_mesh.material_overlay == old_overlay, "同模型的相邻敌人也闪红")
		hit.avatar._damage_flash.tick(0.06)
		_expect(is_equal_approx(mesh.get_instance_shader_parameter("hit_flash"), 0.5), "闪红应线性衰减")
		hit.take_damage(1)
		_expect(mesh.get_instance_shader_parameter("hit_flash") == 1.0, "重复命中没有刷新闪红")
		hit.avatar._damage_flash.tick(0.12)
		_expect(mesh.material_overlay == old_overlay and hit.avatar._damage_flash.remaining == 0.0,
			"0.12秒后闪红未恢复原材质")
		hit.set_runtime_active(false)
		hit.set_runtime_active(true)
		hit.take_damage(1)
		hit.set_runtime_active(false)
		_expect(mesh.material_overlay == old_overlay, "休眠敌人残留闪红")
	hit.free()
	neighbor.free()


func _check_damage_flash_mesh_lifetime() -> void:
	var freed_mesh := MeshInstance3D.new()
	var survivor := MeshInstance3D.new()
	add_child(freed_mesh)
	add_child(survivor)
	var original_overlay := StandardMaterial3D.new()
	survivor.material_overlay = original_overlay
	var meshes: Array[Node] = [freed_mesh, survivor, survivor]
	var flash := DAMAGE_FLASH_SCRIPT.new()
	flash.start(meshes, true)
	_expect(survivor.material_overlay != original_overlay, "闪红没有应用到存活网格")
	freed_mesh.free()
	flash.tick(0.06)
	_expect(is_equal_approx(float(survivor.get_instance_shader_parameter(&"hit_flash")), 0.5),
		"首个网格被释放后，其余网格仍应继续衰减")
	flash.tick(0.06)
	_expect(survivor.material_overlay == original_overlay and flash.remaining == 0.0,
		"网格释放及重复登记后仍应恢复存活网格的原叠层")
	flash.start(meshes, true)
	_expect(survivor.material_overlay != original_overlay, "带失效引用重新启动闪红时跳过了有效网格")
	var replacement_overlay := StandardMaterial3D.new()
	survivor.material_overlay = replacement_overlay
	flash.clear()
	_expect(survivor.material_overlay == replacement_overlay, "清理闪红覆盖了之后写入的叠层")
	survivor.free()
	_samples += 1


func _check_projectile_explosion_routing() -> void:
	var pool := _pool()
	if pool == null:
		_failures.append("VfxPool 缺失，投射物爆炸路由用例未执行")
		return
	var legacy := CombatEffectPool3D.new()
	add_child(legacy)
	var projectile := PROJECTILE_SCRIPT.new() as Projectile3D
	add_child(projectile)
	projectile.set_physics_process(false)
	projectile.target_group = &"verify_explosion_vfx_no_targets"
	projectile.global_position = Vector3(2.0, 0.7, -3.0)
	var asset_id := VfxPool3D.FX01_EXPLOSION
	var before := pool.active_count(asset_id)
	projectile._explode()
	_samples += 1
	_expect(pool.active_count(asset_id) == before + 1, "爆炸弹必须借出一个 FX01-03")
	_expect(int(legacy.get_snapshot().acquire_counts.get("explosion", 0)) == 0, "爆炸弹不应走旧 explosion 池")
	if pool.active_count(asset_id) == before + 1:
		var bucket: Array = pool._active[asset_id]
		var effect := bucket.back() as VfxEffectBase3D
		_expect(effect.scene_file_path == "res://assets/art/vfx/combat_3d/vfx_library_bullet_explosion_fire_root_top3d.tscn", "FX01-03 未加载库爆炸 Prefab")
		_expect(effect.global_position.is_equal_approx(projectile.global_position), "爆炸特效未落在爆点")
		_expect(is_equal_approx(effect.effect_size, 1.26), "默认 3m 爆炸的视觉尺寸应仍为 3 × 0.42")
		effect.finish()
	projectile.queue_free()
	legacy.queue_free()


# ---------------------------------------------------------------- C3 近战路由
## 业主追问后明确「枪击 + 近战都用」⇒ 近战打中同一只怪必须走到**同一件**特效。
func _check_melee_routing() -> void:
	var source_path := "res://src/player3d/melee/PlayerMeleeCombat3D.gd"
	var source := FileAccess.get_file_as_string(source_path)
	_expect(not source.is_empty(), "读不到 %s，近战路由静态用例未执行" % source_path)
	_samples += 1
	# 静态门禁（2026-12-10 退役后）：近战**只**走近战专属件，不得再引用僵尸受击件。
	_expect(source.contains("VfxPool3D.FX01_MELEE_IMPACT"),
		"近战命中未引用 FX01_MELEE_IMPACT ⇒ FX01-05 会变成无人引用的孤儿资产")
	_expect(not source.contains("FX01_GOO_HIT"),
		"近战仍在引用已退役的 FX01_GOO_HIT")
	_expect(not source.contains("uses_goo_hit_burst"),
		"近战仍按已删除的 uses_goo_hit_burst() 分流")
	_expect(not source.contains("ZOMBIE_HIT_BASE_SIZE"),
		"近战仍保留僵尸专属尺寸档 ZOMBIE_HIT_BASE_SIZE ⇒ 退役没做干净")
	# 静态门禁：`Projectile3D` 同样不得再碰僵尸件，且必须仍只有一个命中资产入口。
	var proj_source := FileAccess.get_file_as_string("res://src/combat3d/Projectile3D.gd")
	_expect(proj_source.contains("VfxPool3D.FX01_METAL_SPARK_HIT"),
		"Projectile3D 未引用 FX01_METAL_SPARK_HIT ⇒ 命中件路由缺失")
	_expect(not proj_source.contains("FX01_GOO_HIT"),
		"Projectile3D 仍在引用已退役的 FX01_GOO_HIT")
	_expect(not proj_source.contains("uses_goo_hit_burst"),
		"Projectile3D 仍按已删除的 uses_goo_hit_burst() 分流")
	_expect(not proj_source.contains("ZOMBIE_HIT_SIZE_RATIO"),
		"Projectile3D 仍保留僵尸尺寸派生常量 ZOMBIE_HIT_SIZE_RATIO ⇒ 退役没做干净")
	# 静态门禁：`VFX-IMPACT-3D` 不该再从命中路径出（它保留给非僵尸死亡爆点 / 护盾弹开）
	_expect(not proj_source.contains("FX01_IMPACT"),
		"Projectile3D 仍在借用 FX01_IMPACT ⇒ 命中特效路由不干净")
	# 静态门禁：命中点必须过 `hit_effect_anchor()` 收进模型，否则又会悬在壳外
	_expect(proj_source.contains("hit_effect_anchor"),
		"Projectile3D 命中特效没经过 Enemy3D.hit_effect_anchor() ⇒ 会重新悬在碰撞壳外")


# ---------------------------------------------------------------- C4 尺寸线性
func _check_size_linearity() -> void:
	for entry in [
		[METAL_SCENE, "cube_scale_max_x"]
	]:
		var packed: PackedScene = entry[0]
		var key := String(entry[1])
		var a := _make_manual(packed, Vector3.UP, 1.0)
		var b := _make_manual(packed, Vector3.UP, 0.8)
		if a == null or b == null:
			_failures.append("尺寸线性用例实例化失败：%s" % entry[0])
			continue
		_samples += 1
		var value_a := float(_snap(a, 0.05, 0.32).get(key, 0.0))
		var value_b := float(_snap(b, 0.05, 0.32).get(key, 0.0))
		a.free()
		b.free()
		if value_b <= 0.0:
			_failures.append("尺寸用例：size 0.8 下的 %s 未测到" % key)
			continue
		_expect(absf(value_a / value_b - 1.25) <= 0.02,
			"未随 size 线性（比值 %.4f，期望 1.25）" % (value_a / value_b))


# ---------------------------------------------------------------- D 死亡接线（胖子僵尸）
func _enemy_death_case_begin() -> void:
	# 胖子僵尸：无关卡自爆规格 ⇒ 仍必须出**表现**（橙红方块 + 绿色冲击波），且**不留尸体**
	var pool := _pool()
	if pool == null:
		_failures.append("VfxPool 缺失，胖子僵尸死亡用例未执行")
		return
	var fat := ENEMY_SCENE.instantiate() as Enemy3D
	if fat == null:
		_failures.append("胖子僵尸实例化失败")
		return
	add_child(fat)
	fat.set_physics_process(false)
	fat.global_position = Vector3(6.0, -1176.0, -4.0)
	fat.configure_from_enemy_data({"enemy_type": "fat_zombie03", "name": "胖子僵尸"})
	fat.room_id = "room_hit_probe"
	_expect(not fat.uses_goo_death_burst(), "胖子僵尸不该走 FX01-19（它走自爆 FX01-17）")
	_expect(fat.uses_no_corpse_death(), "胖子僵尸应在「无尸体」名单里")
	var blast_before := pool.active_count(VfxPool3D.FX01_DEATH_BLAST)
	var goo_before := pool.active_count(VfxPool3D.FX01_ZOMBIE_GOO_DEATH)
	fat.take_damage(999999)
	_samples += 1
	_fat_enemy = fat
	# 同帧：模型必须已收起（倒地动画做不到 —— 它要先留一具躯干播 2.6s）
	if fat.avatar != null and fat.avatar.has_formal_normal():
		_expect(not fat.avatar.visible, "胖子僵尸死亡同帧模型未收起（仍在走倒地表现）")
	_expect(not fat.is_in_group("enemy_death_visual_3d"),
		"胖子僵尸不应进入死亡显影组（本表现没有尸体）")
	_expect(pool.active_count(VfxPool3D.FX01_DEATH_BLAST) == blast_before + 1,
		"胖子僵尸死亡未借出自爆特效（%d → %d）"
		% [blast_before, pool.active_count(VfxPool3D.FX01_DEATH_BLAST)])
	_expect(pool.active_count(VfxPool3D.FX01_ZOMBIE_GOO_DEATH) == goo_before,
		"胖子僵尸死亡误借了 FX01-19（小僵尸死亡件）")
	var bucket: Array = pool._active.get(VfxPool3D.FX01_DEATH_BLAST, [])
	if not bucket.is_empty():
		var fx := bucket.back() as VfxEffectBase3D
		if fx != null:
			var library := fx.get_node_or_null("LibraryBurst") as Node3D
			var playback: Dictionary = library.call("debug_exact") if library != null else {}
			_expect(fx.get_child_count() == 1 and library != null and library.is_visible_in_tree()
				and bool(playback.get("running", false)) and playback.get("source_id", "") == "MegaExplosionBlue",
				"胖子死亡只能播新版爆破，不得叠加任何旧瞬爆层")
			if library != null:
				_expect(library.global_position.is_equal_approx(fat.global_position) and library.scale.is_equal_approx(Vector3.ONE * (5.0 / 9.0)),
					"无预警爆炸从脚下按默认5m范围播放")

	# 小僵尸：走 FX01-19，尺寸 = 2.0（业主「放大 2 倍」）
	var zombie := _spawn_enemy("melee_chaser")
	if zombie == null:
		_failures.append("小僵尸实例化失败")
		return
	zombie.global_position = Vector3(-6.0, -1176.0, 3.0)
	goo_before = pool.active_count(VfxPool3D.FX01_ZOMBIE_GOO_DEATH)
	blast_before = pool.active_count(VfxPool3D.FX01_DEATH_BLAST)
	zombie.take_damage(999999)
	_samples += 1
	_zombie_enemy = zombie
	_expect(pool.active_count(VfxPool3D.FX01_ZOMBIE_GOO_DEATH) == goo_before + 1,
		"小僵尸死亡未借出 FX01-19（%d → %d）"
		% [goo_before, pool.active_count(VfxPool3D.FX01_ZOMBIE_GOO_DEATH)])
	_expect(pool.active_count(VfxPool3D.FX01_DEATH_BLAST) == blast_before,
		"小僵尸死亡误借了 FX01-17（胖子僵尸自爆件）")
	var goo_bucket: Array = pool._active.get(VfxPool3D.FX01_ZOMBIE_GOO_DEATH, [])
	if not goo_bucket.is_empty():
		var fx := goo_bucket.back() as VfxEffectBase3D
		if fx != null:
			var burst := fx.get_node("LibraryBurst") as Node3D
			var ground := fx.get_node("LibraryPool") as Node3D
			_expect(is_equal_approx(fx.effect_size, 1.0) and fx.get_child_count() == 3, "小僵尸须保留两段库场景和唯一战斗溅痕")
			var mark := fx.get_node("CombatSplash") as MeshInstance3D
			_expect(mark.visible and is_equal_approx(mark.global_position.y, -1175.975), "战斗溅痕须在首帧贴合真实深层地面")
			_expect(burst.visible and str(burst.get("source_id")) == "GreenBloodExplosionRound2", "致死同帧应启动新爆破")
			_expect(not ground.visible and str(ground.get("source_id")) == "GreenBloodPoolGrowing"
				and is_equal_approx(ground.global_position.y, -1175.975), "新地面池须错峰并锚定深层地面")


func _enemy_death_case_check() -> void:
	_expect(not is_instance_valid(_fat_enemy),
		"胖子僵尸未立即回收 —— 仍在原地播倒地动画 / 留尸体")
	_expect(not is_instance_valid(_zombie_enemy), "小僵尸未立即回收")
	_expect(get_tree().get_nodes_in_group("enemy_death_visual_3d").is_empty(),
		"死亡显影组残留：僵尸三兄弟不该有尸体进组")


func _report() -> void:
	if _samples < MIN_SAMPLES:
		_failures.append("防假绿哨兵：实际样本数 %d 少于预期 %d，验收未真正执行" % [_samples, MIN_SAMPLES])
	if _failures.is_empty():
		print("HIT_ROUTING_VFX_OK: fx01-21 metal / zombie spray + routing pass (samples=%d)" % _samples)
		get_tree().quit(0)
		return
	for failure in _failures:
		push_error(failure)
	get_tree().quit(1)
