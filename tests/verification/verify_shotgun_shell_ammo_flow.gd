extends Node
## 散射喷壶「弹匣按轮 / 备弹按轮」专项验收（2026-12-03 改写）。
##
## 业主口径（2026-12-03）：备弹跟枪、固定 6 匣。散弹枪弹匣仍是 2 轮，
## 备弹也**按轮**记（1 轮 = 1 点），不再按一次扣扳机的弹丸数折算。
##
## 本用例钉三层：
##   ① **内容层**：`magazine_size == 2`、`bullet_count == 5`、`reserve_ammo == 12`；
##   ② **折算层**：`get_reserve_cost_per_round()` 对散弹枪和步枪都必须是 1；
##   ③ **交易层**：真起换弹 —— 满匣扣 2 点、余量 1 只能装 1 轮、0 点拒绝。
##
## 判据：`SHOTGUN_SHELL_AMMO_OK` 行 + 失败计数（不看裸退出码）。

const WEAPON_MODEL_SCENE: PackedScene = preload("res://assets/art/weapons/weapon_3d/wpn_gun_kit_root_top3d_v001.tscn")

const SHOTGUN_ASSEMBLY_ID := "bp_shotgun"
const EXPECTED_MAGAZINE := 2
const EXPECTED_PELLETS := 5
const EXPECTED_RESERVE := 12
const EXPECTED_COST_PER_ROUND := 1
const RIFLE_ASSEMBLY_ID := "bp_rifle"

var _failures: Array[String] = []
var _samples := 0
var _weapons: Array[WeaponModel3D] = []


func _ready() -> void:
	await get_tree().process_frame
	_check_content_stats()
	_check_cost_is_one_per_round()
	await _check_full_mag_drain()
	await _check_partial_reserve_loads_what_it_can()
	await _check_zero_reserve_is_refused()
	await _report()


func _expect(condition: bool, message: String) -> void:
	_samples += 1
	if not condition:
		_failures.append(message)


func _make_weapon(assembly_id: String) -> WeaponModel3D:
	var weapon := WEAPON_MODEL_SCENE.instantiate() as WeaponModel3D
	if weapon == null:
		_failures.append("%s：武器模型场景根节点不是 WeaponModel3D" % assembly_id)
		return null
	add_child(weapon)
	_weapons.append(weapon)
	var tree := BlueprintRegistry.build_weapon_tree(assembly_id, "mod_bullet_standard")
	if tree != null:
		weapon.add_child(tree)
	if tree == null or not weapon.configure_from_tree(tree):
		_failures.append("%s：装配树构建或配置失败" % assembly_id)
		return null
	weapon.display_only = false
	return weapon


## 备弹提供者的离体替身：只给精英夺枪者等外部持有者用。
func _provide_reload_ammo(requested: int, bank: Array) -> int:
	var reserve := int(bank[0])
	if requested <= 0:
		return reserve
	var consumed := mini(reserve, requested)
	bank[0] = reserve - consumed
	return consumed


func _check_content_stats() -> void:
	var node := BlueprintRegistry.create_assembly_node(SHOTGUN_ASSEMBLY_ID)
	if node == null:
		_failures.append("%s 造不出装配节点" % SHOTGUN_ASSEMBLY_ID)
		return
	var stats := node.get_base_stats()
	_expect(
		int(stats.get("magazine_size", -1)) == EXPECTED_MAGAZINE,
		"散射喷壶 magazine_size 是 %d，期望 %d" % [int(stats.get("magazine_size", -1)), EXPECTED_MAGAZINE]
	)
	_expect(
		int(stats.get("bullet_count", -1)) == EXPECTED_PELLETS,
		"散射喷壶 bullet_count 是 %d，期望 %d" % [int(stats.get("bullet_count", -1)), EXPECTED_PELLETS]
	)
	_expect(
		int(stats.get("reserve_ammo", -1)) == EXPECTED_RESERVE,
		"散射喷壶 reserve_ammo 是 %d，期望 %d（6 匣 × 2 轮）" % [int(stats.get("reserve_ammo", -1)), EXPECTED_RESERVE]
	)
	node.free()


func _check_cost_is_one_per_round() -> void:
	for assembly_id in [SHOTGUN_ASSEMBLY_ID, RIFLE_ASSEMBLY_ID]:
		var weapon := _make_weapon(assembly_id)
		if weapon == null:
			continue
		_expect(
			weapon.get_reserve_cost_per_round() == EXPECTED_COST_PER_ROUND,
			"%s 每轮备弹成本是 %d，期望 1（备弹按轮记）" % [assembly_id, weapon.get_reserve_cost_per_round()]
		)
		var snapshot := weapon.get_snapshot()
		_expect(
			int(snapshot.get("reserve_ammo_per_round", -1)) == EXPECTED_COST_PER_ROUND,
			"%s snapshot 的 reserve_ammo_per_round 不是 1" % assembly_id
		)


## 空匣 + 12 点备弹 ⇒ 装 2 轮，扣 2 点，余 10 点。
func _check_full_mag_drain() -> void:
	var weapon := _make_weapon(SHOTGUN_ASSEMBLY_ID)
	if weapon == null:
		return
	var bank := [EXPECTED_RESERVE]
	weapon.set_reload_ammo_provider(Callable(self, "_provide_reload_ammo").bind(bank))
	weapon.current_ammo = 0
	_expect(weapon.request_reload(), "散射喷壶空匣时换弹被拒（备弹 12 轮足够装两轮）")
	weapon.call("_process", weapon.reload_time + 0.01)
	await get_tree().process_frame
	_expect(
		weapon.current_ammo == EXPECTED_MAGAZINE,
		"满装填后弹匣是 %d 轮，期望 %d" % [weapon.current_ammo, EXPECTED_MAGAZINE]
	)
	_expect(
		int(bank[0]) == EXPECTED_RESERVE - EXPECTED_MAGAZINE,
		"两轮装填扣了 %d 点备弹，期望 %d 点（1 轮 = 1 点）"
		% [EXPECTED_RESERVE - int(bank[0]), EXPECTED_MAGAZINE]
	)


## 余量 1 点 < 两轮缺口 ⇒ 只装 1 轮、扣 1 点、余 0；零头不产生负值。
func _check_partial_reserve_loads_what_it_can() -> void:
	var weapon := _make_weapon(SHOTGUN_ASSEMBLY_ID)
	if weapon == null:
		return
	var bank := [1]
	weapon.set_reload_ammo_provider(Callable(self, "_provide_reload_ammo").bind(bank))
	weapon.current_ammo = 0
	_expect(weapon.request_reload(), "备弹 1 轮时换弹被拒：够装一轮就不该拒绝")
	weapon.call("_process", weapon.reload_time + 0.01)
	await get_tree().process_frame
	_expect(
		weapon.current_ammo == 1,
		"备弹 1 轮装了 %d 轮，期望 1 轮" % weapon.current_ammo
	)
	_expect(int(bank[0]) == 0, "备弹 1 轮装 1 轮后余 %d，期望 0" % int(bank[0]))


## 余量 0 ⇒ 换弹直接拒绝，且不扣。
func _check_zero_reserve_is_refused() -> void:
	var weapon := _make_weapon(SHOTGUN_ASSEMBLY_ID)
	if weapon == null:
		return
	weapon.set_reload_ammo_provider(Callable(self, "_provide_reload_ammo").bind([0]))
	weapon.current_ammo = 0
	_expect(not weapon.request_reload(), "备弹 0 时换弹没有被拒绝")


func _report() -> void:
	if _samples < 12:
		_failures.append("判据采样数只有 %d，低于防假绿下限 12" % _samples)
	for weapon in _weapons:
		if is_instance_valid(weapon):
			weapon.free()
	_weapons.clear()
	await get_tree().process_frame
	await get_tree().process_frame
	if _failures.is_empty():
		print("SHOTGUN_SHELL_AMMO_OK: 散射喷壶弹匣 2 轮 / 备弹 12 轮 / 每轮装填扣 1 点；零头不凑格、0 点拒绝（samples=%d）" % _samples)
		get_tree().quit(0)
		return
	for failure in _failures:
		push_error(failure)
	print("SHOTGUN_SHELL_AMMO_FAILED: %d 项失败 / samples=%d" % [_failures.size(), _samples])
	get_tree().quit(1)
