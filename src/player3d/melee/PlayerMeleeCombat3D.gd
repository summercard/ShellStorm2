class_name PlayerMeleeCombat3D
extends Node
## 与八态移动机并行的近战动作子状态机。连段编号是上下文，不复制状态类。

const EFFECT_SCENE: PackedScene = preload("res://assets/art/vfx/combat_3d/vfx_combat_kit_root_top3d.tscn")
const VfxPool3D = preload("res://src/vfx/VfxPool3D.gd")
const VfxEffectBase3D = preload("res://src/vfx/VfxEffectBase3D.gd")

signal action_changed(snapshot: Dictionary)
signal hit_resolved(result: Dictionary)

const VALID_LOCOMOTION_STATES := ["idle", "moving"]

## ── 近战命中件的尺寸 ──────────────────────────────────────────────────────
## 全怪种（含僵尸三兄弟）统一走 FX01-05 `VFX-MELEE-IMPACT-3D`，档位是
## `size = (0.88 + 0.18 × (连段−1)) × 暴击 1.18`，按 FX01-05 的内部基准定。
##
## ⚠ 2026-12-10 业主退役了 FX01-20 僵尸受击件（「这个特效先去掉……包含账本也删除。退役这个。」）
## ⇒ 原先的僵尸专属分支（0.42 × 1.5 基准 + 连段步进 0.18）一并删除。
## 那套数是按 FX01-21 火星造型的方块基准 0.16 反推的，喂给 FX01-05 会明显偏小，
## 所以退役后僵尸直接用本文件原有的近战档，不再有第二个尺寸口径要同步。

var player: Player3D = null
var _machine: StateMachine = null
var _phase := "ready"
var _phase_duration := 0.0
var _phase_elapsed := 0.0
var _combo_index := -1
var _queued_next := false
var _attack_sequence := 0
var _attack_instance_id := ""
var _step_snapshot: Dictionary = {}
var _hit_target_ids: Dictionary = {}
var _last_cancel_reason := ""
var _last_hit_count := 0
var _swing_feedback_count := 0
var _impact_feedback_count := 0
var _last_feedback: Dictionary = {}
var _active_resolved := false
var _hit_stop_requested := false
var _attack_mode := "normal"
var _trigger_held := false
var _charge_ratio := 0.0
var _spin_elapsed := 0.0
var _spin_hit_elapsed := 0.0
var _sustained_effect: VfxEffectBase3D = null
const AXE_CHARGE_SECONDS := 1.0
const SWORD_HOLD_SECONDS := 0.35
const SPIN_CYCLE_SECONDS := 0.55
const SPIN_HIT_SECONDS := 0.25


func configure(owner_player: Player3D) -> void:
	player = owner_player
	_machine = StateMachine.new()
	_machine.name = "MeleeActionStateMachine"
	_machine.owner_node = self
	add_child(_machine)
	_machine.register("charging", preload("res://src/player3d/melee/Player3DMeleeChargingState.gd").new())
	_machine.register("spinning", preload("res://src/player3d/melee/Player3DMeleeSpinningState.gd").new())
	_machine.register("ready", Player3DMeleeReadyState.new())
	_machine.register("windup", Player3DMeleeWindupState.new())
	_machine.register("active", Player3DMeleeActiveState.new())
	_machine.register("recovery", Player3DMeleeRecoveryState.new())
	_machine.configure_transition_map({
		"ready": ["windup", "charging"],
		"charging": ["windup", "spinning", "ready"],
		"spinning": ["recovery", "ready"],
		"windup": ["active", "ready"],
		"active": ["recovery", "ready"],
		"recovery": ["windup", "ready"],
	})
	_machine.start("ready")


func physics_update(delta: float) -> void:
	if _machine == null:
		return
	if _phase != "ready" and not _can_continue_attack():
		cancel("locomotion_or_weapon_invalid")
		return
	_phase_elapsed = minf(_phase_duration, _phase_elapsed + maxf(0.0, delta))
	_machine.physics_update(delta)


func request_attack() -> bool:
	if not _can_start_attack():
		return false
	if _phase in ["charging", "spinning"]:
		return false
	if _phase == "ready":
		_attack_mode = "normal"
		_combo_index = 0
		_begin_combo_step()
		return true
	var combo_count := int(_current_melee_profile().get("combo_count", 0))
	if _combo_index < combo_count - 1:
		_queued_next = true
		action_changed.emit(get_snapshot())
		return true
	return false


func cancel(reason := "cancelled") -> void:
	if _machine == null or _phase == "ready":
		return
	player.clear_melee_hit_stop()
	_stop_sustained_effect()
	_trigger_held = false
	_last_cancel_reason = reason
	_queued_next = false
	_combo_index = -1
	_attack_instance_id = ""
	_step_snapshot.clear()
	_hit_target_ids.clear()
	_machine.transition_to("ready", true)


func transition_to(next_state: String) -> void:
	if _machine != null:
		_machine.transition_to(next_state)


func enter_ready() -> void:
	_stop_sustained_effect()
	_attack_mode = "normal"
	_charge_ratio = 0.0
	_phase = "ready"
	_phase_duration = 0.0
	_phase_elapsed = 0.0
	_queued_next = false
	_combo_index = -1
	_attack_instance_id = ""
	_step_snapshot.clear()
	_hit_target_ids.clear()
	action_changed.emit(get_snapshot())


func enter_phase(next_phase: String) -> void:
	_active_resolved = false
	_phase = next_phase
	_phase_elapsed = 0.0
	_phase_duration = maxf(0.01, float(_step_snapshot.get("%s_s" % next_phase, 0.1)))
	action_changed.emit(get_snapshot())
	if next_phase == "active":
		_spawn_swing_feedback()


func finish_recovery() -> void:
	var combo_count := int(_current_melee_profile().get("combo_count", 0))
	if _attack_mode != "normal":
		_machine.transition_to("ready")
		return
	if _queued_next and _combo_index + 1 < combo_count and _can_continue_attack():
		_combo_index += 1
		_begin_combo_step()
	else:
		_machine.transition_to("ready")


func resolve_active_hit() -> void:
	if player == null or _step_snapshot.is_empty() or _phase not in ["active", "spinning"] or _active_resolved:
		return
	_active_resolved = true
	if player.weapon.gun_id == "bp_waraxe" and _phase == "active":
		_acquire_effect(VfxPool3D.FX01_AXE_IMPACT, Color("ffb740"), 1.5 if _attack_mode == "charged" else 0.85, player.global_position + player.aim_direction * 1.3 + Vector3.UP * .04, {"forward":player.aim_direction})
	_last_hit_count = 0
	var origin := player.global_position + Vector3.UP * 0.72
	var forward := player.aim_direction
	forward.y = 0.0
	if forward.length_squared() <= 0.001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var reach := float(_step_snapshot.get("reach", 2.5))
	var half_arc_cos := cos(deg_to_rad(float(_step_snapshot.get("arc_degrees", 100.0)) * 0.5))
	for value in get_tree().get_nodes_in_group("damageable_3d"):
		var target := value as Node3D
		if target == null or target == player or not target.has_method("take_damage"):
			continue
		if str(target.get("ai_state")) == "dead":
			continue
		var target_id := target.get_instance_id()
		if _hit_target_ids.has(target_id):
			continue
		var points: Array[Vector3] = [target.global_position]
		var has_hit_points := target.has_method("get_melee_hit_points")
		if has_hit_points:
			points = target.call("get_melee_hit_points")
		var contact := _find_melee_contact(points, origin, forward, reach, half_arc_cos)
		if not contact.is_finite():
			continue
		var offset := (contact - origin).slide(Vector3.UP)
		var direction := offset / offset.length()
		_hit_target_ids[target_id] = true
		var result := _apply_hit(target, direction)
		if not bool(result.get("damage_applied", false)):
			continue
		if not _hit_stop_requested:
			_hit_stop_requested = true
			player.request_melee_hit_stop(4 if _attack_mode == "charged" else (2 if player.weapon.gun_id == "bp_waraxe" else 1))
			_request_contact_impulse()
		# 多段弱点直接取通过扇区和遮挡检查的那一节。普通怪沿实际入射方向贴近模型。
		if has_hit_points:
			result["hit_position"] = contact
		elif target is Enemy3D and target.is_visible_in_tree():
			var enemy := target as Enemy3D
			var height := minf(0.72, enemy.get_world_body_height() * 0.65)
			var entry := contact + Vector3.UP * height - direction * enemy.get_world_body_radius()
			result["hit_position"] = enemy.hit_effect_anchor(entry, -direction)
		_spawn_hit_feedback(target, result)
		_last_hit_count += 1
		hit_resolved.emit(result)
	if _last_hit_count > 0 and AudioManager != null:
		AudioManager.play_melee_impact_sfx(
			str(_current_melee_profile().get("content_id", "")),
			_combo_index + 1
		)
	action_changed.emit(get_snapshot())


func _find_melee_contact(points: Array[Vector3], origin: Vector3, forward: Vector3, reach: float, half_arc_cos: float) -> Vector3:
	for point in points:
		var offset := (point - origin).slide(Vector3.UP)
		var distance := offset.length()
		if distance <= 0.001 or distance > reach:
			continue
		var direction := offset / distance
		if forward.dot(direction) >= half_arc_cos and not _is_wall_occluded(origin, point + Vector3.UP * 0.65):
			return point
	return Vector3.INF


func _request_contact_impulse() -> void:
	# 每击只在首次扣血时触发。普通横扫和连续旋风只保留局部停顿。
	if _attack_mode == "charged":
		player.camera_feedback.request_environment_impact(1.0, 0.16, lerpf(0.043, 0.078, _charge_ratio))
	elif player.weapon.gun_id == "bp_waraxe":
		player.camera_feedback.request_environment_impact(1.0, 0.11, 0.038)
	elif _attack_mode == "normal" and _combo_index == 2:
		player.camera_feedback.request_environment_impact(1.0, 0.09, 0.025)


func get_phase_progress() -> float:
	if _phase == "ready" or _phase_duration <= 0.0:
		return 0.0
	return clampf(_phase_elapsed / _phase_duration, 0.0, 1.0)


func get_snapshot() -> Dictionary:
	var machine_snapshot := _machine.get_snapshot() if _machine != null else {}
	return {
		"active": _phase != "ready",
		"attack_mode": _attack_mode,
		"charge_ratio": _charge_ratio,
		"spin_progress": fposmod(_spin_elapsed / SPIN_CYCLE_SECONDS, 1.0),
		"phase": _phase,
		"phase_progress": get_phase_progress(),
		"phase_duration_s": _phase_duration,
		"combo_index": _combo_index,
		"combo_step": _combo_index + 1 if _combo_index >= 0 else 0,
		"combo_count": int(_current_melee_profile().get("combo_count", 0)),
		"queued_next": _queued_next,
		"attack_instance_id": _attack_instance_id,
		"weapon_content_id": str(_current_melee_profile().get("content_id", "")),
		"last_cancel_reason": _last_cancel_reason,
		"last_hit_count": _last_hit_count,
		"feedback": {
			"swing_count": _swing_feedback_count,
			"impact_target_count": _impact_feedback_count,
			"last": _last_feedback.duplicate(true),
		},
		"state_machine": machine_snapshot,
	}


func _begin_combo_step() -> void:
	var profile := _current_melee_profile()
	var steps := profile.get("combo_steps", []) as Array
	if _combo_index < 0 or _combo_index >= steps.size():
		cancel("missing_combo_step")
		return
	_hit_stop_requested = false
	_step_snapshot = (steps[_combo_index] as Dictionary).duplicate(true)
	_step_snapshot["reach"] = float(profile.get("reach", 2.5))
	_step_snapshot["arc_degrees"] = float(profile.get("arc_degrees", 100.0))
	_queued_next = false
	_hit_target_ids.clear()
	_attack_sequence += 1
	_attack_instance_id = "melee:%s:%06d" % [str(profile.get("content_id", "unknown")), _attack_sequence]
	_machine.transition_to("windup")


func _current_melee_profile() -> Dictionary:
	if player == null or player.weapon == null or not is_instance_valid(player.weapon):
		return {}
	return player.weapon.get_melee_profile()


func _can_start_attack() -> bool:
	return _can_continue_attack() and player.combat_enabled and player._silence_remaining <= 0.0


func _can_continue_attack() -> bool:
	if player == null or player.current_hp <= 0 or player.input_locked:
		return false
	if player.weapon == null or not is_instance_valid(player.weapon) or not player.weapon.is_melee_weapon():
		return false
	return not player.weapon_holstered and player._weapon_transition_phase.is_empty() and player._silence_remaining <= 0.0 and player.get_state_machine_state() in VALID_LOCOMOTION_STATES


func _apply_hit(target: Node3D, direction: Vector3) -> Dictionary:
	var weapon := player.weapon
	var damage_scale := float(_step_snapshot.get("damage_scale", 1.0))
	var critical := weapon.roll_melee_critical()
	var applied_damage := maxi(1, int(round(float(weapon.damage) * damage_scale)))
	var hp_before: Variant = target.get("current_hp")
	target.call("take_damage", applied_damage, critical, direction)
	var hp_after: Variant = target.get("current_hp")
	var damage_applied := hp_before != null and hp_after != null and int(hp_after) < int(hp_before)
	if damage_applied and target.has_method("apply_melee_stagger"):
		target.call("apply_melee_stagger", 0.30 if _combo_index == 2 or _attack_mode == "charged" else 0.20)
	var knockback := float(_current_melee_profile().get("knockback", 4.0)) * float(_step_snapshot.get("knockback_scale", 1.0))
	if damage_applied and target.has_method("apply_melee_knockback"):
		if target is Enemy3D and _attack_mode == "charged":
			target.call("apply_melee_knockback", direction, knockback, 0.35, 20.0)
		else:
			target.call("apply_melee_knockback", direction, knockback, 0.20)
	return {
		"attack_instance_id": _attack_instance_id,
		"weapon_instance_id": player.get_equipped_weapon_instance_id(),
		"weapon_content_id": str(_current_melee_profile().get("content_id", "")),
		"combo_step": _combo_index + 1,
		"target_instance_id": target.get_instance_id(),
		"damage": applied_damage,
		"damage_applied": damage_applied,
		"critical": critical,
		"knockback": knockback,
		"attack_mode": _attack_mode,
		"charge_ratio": _charge_ratio,
		"hit_position": target.global_position + Vector3.UP * 0.65,
	}


func _spawn_swing_feedback() -> void:
	if player == null or player.weapon == null:
		return
	var profile := _current_melee_profile()
	var forward := player.aim_direction
	forward.y = 0.0
	if forward.length_squared() <= 0.001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var combo_step := _combo_index + 1
	var reach := float(profile.get("reach", 2.5))
	var color := player.weapon.bullet_color
	var size := (0.92 + float(combo_step - 1) * 0.13) * reach / 2.65
	var position := player.global_position + Vector3.UP * 0.72 + forward * reach * 0.40
	var context := {
		"forward": forward,
		"combo_step": combo_step,
		"weapon_content_id": str(profile.get("content_id", "")),
		"attack_instance_id": _attack_instance_id,
	}
	context["follow"] = player.avatar.visual_root
	context["follow_local_offset"] = Vector3(0,0.6,0)
	context["combo_step"] = combo_step
	context["duration"] = _phase_duration
	var effect_id := VfxPool3D.FX01_MELEE_SLASH
	if player.weapon.gun_id == "bp_waraxe":
		effect_id = VfxPool3D.FX01_AXE_CLEAVE
	elif player.weapon.gun_id == "bp_greatblade":
		effect_id = VfxPool3D.FX01_BLADE_SWEEP
	_acquire_effect(effect_id, color, size, position, context)
	_swing_feedback_count += 1
	_last_feedback = {"kind": "slash", "combo_step": combo_step, "position": position}
	if AudioManager != null:
		AudioManager.play_melee_swing_sfx(str(profile.get("content_id", "")), combo_step)


func _spawn_hit_feedback(target: Node3D, result: Dictionary) -> void:
	if player == null or player.weapon == null:
		return
	var combo_step := _combo_index + 1
	var critical := bool(result.get("critical", false))
	var color := Color("ffd166") if critical else player.weapon.bullet_color
	var size := (0.88 + float(combo_step - 1) * 0.18) * (1.18 if critical else 1.0)
	var position: Vector3 = result.get("hit_position", target.global_position + Vector3.UP * 0.65)
	var context := {
		"forward": player.aim_direction,
		"combo_step": combo_step,
		"critical": critical,
		"target_instance_id": target.get_instance_id(),
		"attack_instance_id": _attack_instance_id,
	}
	# 近战命中件：**全怪种**统一 FX01-05 `VFX-MELEE-IMPACT-3D`（近战专属命中件）。
	#
	# ⚠ 2026-12-10 业主退役 FX01-20 僵尸受击件后，原先「僵尸走绿件 FX01-20、其余走 FX01-05」
	# 的分流整段删除。刻意**不**把僵尸改接到 FX01-21 金属火星：那件是「打墙 / 打金属」的读法，
	# 用在肉身上不对；枪击那条本来就走 FX01-21，两条路径各管一种攻击方式，不互相借。
	var asset_id: StringName = VfxPool3D.FX01_MELEE_IMPACT
	var effect_size := size
	if target is Enemy3D:
		effect_size *= (target as Enemy3D).hit_effect_size_scale()
	_acquire_effect(asset_id, color, effect_size, position, context)
	_impact_feedback_count += 1
	_last_feedback = {
		"kind": "melee_impact",
		"combo_step": combo_step,
		"position": position,
		"critical": critical,
	}


## 近战命中点的表面外法线在 FX01-20 服役期间由 `_hit_surface_normal()` 提供（火星切平面用）；
## 2026-12-10 该件退役、近战改走 FX01-05（不消费 `context.normal`），函数一并删除。


func _acquire_effect(
	asset_id: StringName,
	color: Color,
	size: float,
	world_position: Vector3,
	context: Dictionary
) -> void:
	# FX01-* 战斗反馈特效：走 VfxPool3D 新体系（按 AssetID 路由）
	var vfx_pools: Array = get_tree().get_nodes_in_group("vfx_pool_3d")
	if not vfx_pools.is_empty() and vfx_pools[0] is VfxPool3D:
		(vfx_pools[0] as VfxPool3D).acquire(asset_id, world_position, color, size, context)
		return
	# 兼容旧 CombatEffectPool3D（待 14.6 §6 迁移完成后删除）
	var pools := get_tree().get_nodes_in_group("combat_effect_pool_3d")
	if not pools.is_empty() and pools[0] is CombatEffectPool3D:
		(pools[0] as CombatEffectPool3D).acquire(str(asset_id).to_lower(), color, size, world_position, "", context)
		return
	if get_tree().current_scene == null:
		return
	# 直接独立实例化作为后备
	var effect := VfxPool3D.create_unpooled(asset_id)
	if effect != null:
		get_tree().current_scene.add_child(effect)
		effect.activate(world_position, color, size, context)


func _is_wall_occluded(from: Vector3, to: Vector3) -> bool:
	var world := player.get_world_3d()
	if world == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = [player.get_rid()]
	return not world.direct_space_state.intersect_ray(query).is_empty()


func begin_trigger() -> bool:
	if not _can_start_attack(): return false
	if player.weapon.gun_id == "bp_baseball_bat" or _phase != "ready":
		return request_attack()
	_trigger_held = true
	_charge_ratio = 0.0
	_combo_index = 0
	_attack_mode = "charging"
	_machine.transition_to("charging")
	return true

func release_trigger() -> void:
	_trigger_held = false
	if not _can_continue_attack():
		cancel("release_invalid")
		return
	if _phase == "spinning":
		_stop_sustained_effect()
		_step_snapshot["recovery_s"] = 0.30
		_machine.transition_to("recovery")
	elif _phase == "charging":
		_stop_sustained_effect()
		_attack_mode = "charged" if player.weapon.gun_id == "bp_waraxe" and _charge_ratio >= 0.30 else "normal"
		_begin_combo_step()
		if _attack_mode == "charged":
			_step_snapshot["damage_scale"] = lerpf(1.2,2.0,_charge_ratio)
			_step_snapshot["knockback_scale"] = lerpf(1.4,2.6,_charge_ratio)
			_step_snapshot["windup_s"] = 0.08
			_step_snapshot["active_s"] = 0.18
			_step_snapshot["recovery_s"] = 0.70
			_phase_duration = 0.08

func enter_charging() -> void:
	_phase = "charging"
	_phase_elapsed = 0.0
	_phase_duration = AXE_CHARGE_SECONDS if player.weapon.gun_id == "bp_waraxe" else SWORD_HOLD_SECONDS
	if player.weapon.gun_id == "bp_waraxe":
		_start_sustained_effect(VfxPool3D.FX01_AXE_CHARGE,Color("ffc14a"),0.8)
	action_changed.emit(get_snapshot())

func tick_charging() -> void:
	_charge_ratio = get_phase_progress()
	if player.weapon.gun_id == "bp_greatblade" and _trigger_held and _charge_ratio >= 1.0:
		_machine.transition_to("spinning")

func enter_spinning() -> void:
	_phase = "spinning"
	_attack_mode = "spin"
	_spin_elapsed = 0.0
	_spin_hit_elapsed = 0.0
	_phase_duration = SPIN_CYCLE_SECONDS
	_phase_elapsed = 0.0
	_step_snapshot = {"damage_scale":0.55,"knockback_scale":0.35,"reach":float(_current_melee_profile().get("reach",2.65)),"arc_degrees":360.0,"recovery_s":0.30}
	_start_sustained_effect(VfxPool3D.FX01_BLADE_WHIRLWIND,Color("93eaff"),float(_step_snapshot.reach))
	action_changed.emit(get_snapshot())

func tick_spinning(delta: float) -> void:
	_spin_elapsed += delta
	_spin_hit_elapsed += delta
	_phase_elapsed = fposmod(_spin_elapsed, SPIN_CYCLE_SECONDS)
	if _spin_hit_elapsed >= SPIN_HIT_SECONDS:
		_spin_hit_elapsed = fposmod(_spin_hit_elapsed, SPIN_HIT_SECONDS)
		_attack_sequence += 1
		_attack_instance_id = "spin:%d" % _attack_sequence
		_hit_target_ids.clear()
		_active_resolved = false
		_hit_stop_requested = false
		resolve_active_hit()

func movement_multiplier() -> float:
	if _phase == "spinning": return 0.45
	if _phase == "charging": return 0.55
	return 1.0

func _start_sustained_effect(asset_id: StringName, color: Color, size: float) -> void:
	_stop_sustained_effect()
	var pool := get_tree().get_first_node_in_group("vfx_pool_3d") as VfxPool3D
	if pool != null:
		_sustained_effect = pool.acquire(asset_id,player.global_position,color,size,{"follow":player,"follow_local_offset":Vector3(0,.65,0),"duration":86400.0})

func _stop_sustained_effect() -> void:
	if is_instance_valid(_sustained_effect): _sustained_effect.finish()
	_sustained_effect = null

func _exit_tree() -> void:
	_stop_sustained_effect()
