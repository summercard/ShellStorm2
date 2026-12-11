class_name CharacterAbilityState3D
extends RefCounted
## Runtime state for the character's active skills whose effect is local to the
## player (timers, multipliers, temporary HP). World-facing actions such as
## area damage stay with their own owner; this object never queries the tree.
##
## Every timer is owned here, ticked by Player3D. Nothing here writes saves.

const NANITE_RETURN := "special_nanite_return"
const RESERVE_SHELL := "special_reserve_shell"
const STASIS_SHELL := "special_stasis_shell"
const PHASE_MIST := "special_phase_mist"
const DRIVE_BOOST := "special_drive_boost"

## 回流协议：有效主攻击伤害转为修复，受单次预算限制。
var return_remaining := 0.0
var return_fraction := 0.0
var return_budget := 0.0
## 储能机壳：独立临时生命槽，到期只移除剩余，不被普通治疗补充。
var temp_hp := 0.0
var shell_remaining := 0.0
var shell_recycle_ratio := 0.0
## 停机护体：免疫合格战斗伤害，期间禁止新的攻击。
var stasis_remaining := 0.0
var stasis_heal_ratio := 0.0
var stasis_exit_move_bonus := 0.0
## 推进加速：地面移速倍率。
var move_multiplier := 1.0
var move_remaining := 0.0
## 相位迷雾：普通敌人无法选取玩家为目标。
var mist_remaining := 0.0
var mist_drain_ratio := 1.0
var mist_exit_guard := 0.0
var guard_remaining := 0.0
var guard_multiplier := 1.0
var boost_drain_ratio := 1.0
var boost_load_relief := 0.0

func apply_local(skill_id: String, definition: Dictionary, tuning: Dictionary, player: Node) -> Dictionary:
	var duration := float(definition.get("duration", 0.0)) + float(tuning.get("duration", 0.0))
	var evolution := str(tuning.get("evolution", ""))
	match skill_id:
		NANITE_RETURN:
			return_remaining = maxf(return_remaining, duration)
			return_fraction = float(definition.get("heal_fraction", 0.08))
			var ratio := float(definition.get("heal_budget_ratio", 0.2))
			if evolution == "a":
				ratio = 0.30
			return_budget = float(player.get("max_hp")) * ratio
			return {"success": true, "reason": ""}
		RESERVE_SHELL:
			var cap := float(player.get("max_hp")) * float(definition.get("temporary_hp_ratio", 0.25))
			if evolution == "a":
				cap *= 1.4
			temp_hp = maxf(temp_hp, cap)
			shell_remaining = maxf(shell_remaining, duration)
			shell_recycle_ratio = 0.10 if evolution == "b" else 0.0
			return {"success": true, "reason": ""}
		STASIS_SHELL:
			stasis_remaining = maxf(stasis_remaining, duration)
			stasis_heal_ratio = 0.08 if evolution == "a" else 0.0
			stasis_exit_move_bonus = 0.20 if evolution == "b" else 0.0
			# 停机护体不允许产生新的玩家攻击；用既有沉默门禁表达，不新增输入锁。
			if player.has_method("apply_silence"):
				player.call("apply_silence", duration + 0.05)
			return {"success": true, "reason": ""}
		PHASE_MIST:
			mist_remaining = maxf(mist_remaining, duration)
			mist_drain_ratio = 0.5 if evolution == "a" else 1.0
			mist_exit_guard = 0.30 if evolution == "b" else 0.0
			return {"success": true, "reason": ""}
		DRIVE_BOOST:
			move_multiplier = float(definition.get("move_multiplier", 1.3))
			move_remaining = maxf(move_remaining, duration)
			boost_drain_ratio = 0.5 if evolution == "b" else 1.0
			boost_load_relief = 0.4 if evolution == "a" else 0.0
			return {"success": true, "reason": ""}
	return {"success": false, "reason": "unsupported_local_ability"}

func tick(delta: float, player: Node) -> void:
	if return_remaining > 0.0:
		return_remaining = maxf(0.0, return_remaining - delta)
		if return_remaining <= 0.0:
			return_fraction = 0.0
			return_budget = 0.0
	if shell_remaining > 0.0:
		shell_remaining = maxf(0.0, shell_remaining - delta)
		if shell_remaining <= 0.0:
			_end_shell(player)
	if stasis_remaining > 0.0:
		stasis_remaining = maxf(0.0, stasis_remaining - delta)
		if stasis_remaining <= 0.0:
			_end_stasis(player)
	if move_remaining > 0.0:
		move_remaining = maxf(0.0, move_remaining - delta)
		if move_remaining <= 0.0:
			move_multiplier = 1.0
			boost_drain_ratio = 1.0
			boost_load_relief = 0.0
	if mist_remaining > 0.0:
		mist_remaining = maxf(0.0, mist_remaining - delta)
		if mist_remaining <= 0.0:
			_end_mist()
	if guard_remaining > 0.0:
		guard_remaining = maxf(0.0, guard_remaining - delta)
		if guard_remaining <= 0.0:
			guard_multiplier = 1.0

func _end_shell(player: Node) -> void:
	var leftover := temp_hp
	temp_hp = 0.0
	if leftover > 0.0 and shell_recycle_ratio > 0.0 and player.has_method("heal"):
		var cap := float(player.get("max_hp")) * shell_recycle_ratio
		player.call("heal", int(round(minf(leftover, cap))))

func _end_stasis(player: Node) -> void:
	if stasis_heal_ratio > 0.0 and player.has_method("heal"):
		player.call("heal", int(round(float(player.get("max_hp")) * stasis_heal_ratio)))
	if stasis_exit_move_bonus > 0.0:
		move_multiplier = 1.0 + stasis_exit_move_bonus
		move_remaining = 2.0
	stasis_heal_ratio = 0.0
	stasis_exit_move_bonus = 0.0

func _end_mist() -> void:
	mist_drain_ratio = 1.0
	if mist_exit_guard > 0.0:
		guard_multiplier = 1.0 - mist_exit_guard
		guard_remaining = 2.0

## Damage that a hostile source would deal passes through the temporary shell first.
func absorb(amount: int) -> int:
	if amount <= 0 or temp_hp <= 0.0:
		return 0
	var taken := mini(amount, int(ceil(temp_hp)))
	temp_hp = maxf(0.0, temp_hp - float(taken))
	return taken

## Returns the actual repair granted so the caller can emit its own feedback.
func note_damage_dealt(amount: int) -> int:
	if amount <= 0 or return_remaining <= 0.0 or return_fraction <= 0.0 or return_budget <= 0.0:
		return 0
	var granted := minf(float(amount) * return_fraction, return_budget)
	return_budget = maxf(0.0, return_budget - granted)
	return int(round(granted))

func is_stasis_active() -> bool:
	return stasis_remaining > 0.0


## 一次性临时护层（如脉冲手雷的回流芯片）；不叠加同一技能的预算。
func grant_temp_hp(amount: float, duration: float) -> void:
	if amount <= 0.0:
		return
	temp_hp += amount
	shell_remaining = maxf(shell_remaining, duration)


## 合格战斗伤害的临时减免窗口；1.0 表示完整保护。
func grant_guard(multiplier: float, duration: float) -> void:
	guard_multiplier = clampf(multiplier, 0.0, 1.0)
	guard_remaining = maxf(guard_remaining, duration)

func is_untargetable() -> bool:
	return mist_remaining > 0.0

func move_speed_multiplier() -> float:
	return move_multiplier

func hostile_multiplier() -> float:
	return guard_multiplier if guard_remaining > 0.0 else 1.0

func drain_ratio() -> float:
	return minf(1.0, mist_drain_ratio * boost_drain_ratio)

func load_relief_bonus() -> float:
	return boost_load_relief

func clear() -> void:
	return_remaining = 0.0
	return_fraction = 0.0
	return_budget = 0.0
	temp_hp = 0.0
	shell_remaining = 0.0
	shell_recycle_ratio = 0.0
	stasis_remaining = 0.0
	stasis_heal_ratio = 0.0
	stasis_exit_move_bonus = 0.0
	move_multiplier = 1.0
	move_remaining = 0.0
	mist_remaining = 0.0
	mist_drain_ratio = 1.0
	mist_exit_guard = 0.0
	guard_remaining = 0.0
	guard_multiplier = 1.0
	boost_drain_ratio = 1.0
	boost_load_relief = 0.0

func snapshot() -> Dictionary:
	return {
		"return_remaining": return_remaining, "return_budget": return_budget,
		"temp_hp": temp_hp, "shell_remaining": shell_remaining,
		"stasis_remaining": stasis_remaining, "move_multiplier": move_multiplier,
		"move_remaining": move_remaining, "mist_remaining": mist_remaining,
		"guard_remaining": guard_remaining, "guard_multiplier": guard_multiplier,
	}
