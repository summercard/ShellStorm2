extends Node

const TOWER_GEOMETRY := preload("res://src/world3d/TowerGeometry3D.gd")
## 全局怪物 AI 调度器：统一感知、记忆、目标合法性、群体令牌和可诊断快照。

signal decision_changed(enemy_instance_id: int, decision: Dictionary)

const VISION_SCRIPT := preload("res://src/enemy3d/MonsterVisionSystem3D.gd")
const UPDATE_INTERVAL_MSEC := 110
const MEMORY_DURATION_MSEC := 1150
const DAMAGE_AGGRO_DURATION_MSEC := 8000
const SOUND_MEMORY_DURATION_MSEC := 3200
const ALLY_ALERT_DURATION_MSEC := 1500
const STIMULUS_LIMIT := 12
const TARGET_SWITCH_MARGIN := 1.15
const ALERT_SHARE_RADIUS := 10.0
const MAX_MELEE_TOKENS_PER_TARGET := 2
const MAX_RANGED_TOKENS_PER_TARGET := 2

## —— 房间级攻击节拍器（2026-10-30）——
##
## ## 为什么需要这一层
## 上面两个令牌是**按目标 × 通道**限流的（最多 2 近战 + 2 远程）。它解决的是
## 「同一瞬间几只怪一起贴脸」，但**不解决「全房永远有人在开火」**：
## 每条怪各有一个自己的 `attack_cooldown`，10 只怪错峰冷却完，屏幕上就永远有子弹。
##
## 实测（`tools/_egt_cadence_probe.gd`，远征03 `hub_02`，10 只怪、20 秒）：
##   单只间隔 1.42~3.83 s（这条没问题）
##   全房出手 1.25 次/秒
##   **屏幕敌弹最小值 = 1 发 ⇒ 全程零空窗**
## 业主的原话是「怪物会连续攻击玩家、没有间隔，很奇怪」—— 数字与体感完全对上。
##
## ## 原作依据（这是本条唯一的依据，不是自拟）
## Dodge Roll 的 Dave Crooks 谈遭遇战设计，原文（GameRes / 篝火译稿，2026-10-30 采）：
##   「游戏中的敌人也会**错开他们的攻击时机（stagger their attack timing）**，
##     来防止……『那种他妈的可以完美干翻你的时刻』，即玩家刚刚翻滚了第一下、
##     刚从无敌时间出来，马上又被背刺的时刻。**这也算有个喘息时间**。」
##   「如果某个攻击 A 让你感到不公平或者绝对错误，不应该去削弱它，
##     而是**调整攻击 A 之后的攻击 B，不让它直接就上来，给玩家一个喘息时间**。」
##
## ⇒ 原作**明确有**「错开攻击时机 + 留喘息窗口」这一层。我们没有。这就是缺口。
##
## ## 为什么不直接砍每只怪的 cooldown
## 因为单只间隔实测是合理的（1.42 s 最短），砍它会把「单只怪的威胁」也削弱，
## 而原作要保住的恰恰是「单只照打，但别叠加」。节拍器只压**并发总量**，不动个体手感。
##
## ## 口径
## 470 ms 是**按玩家机动能力反推**的，不是拍脑袋：
##   本作玩家翻滚后恢复攻击/移动的余量约 0.35 s，加 0.12 s 反应 ≈ 0.47 s。
##   原作没有公开这个数值（`§T2.5` 已记录：速度/射速类字段公开渠道全无），
##   所以这里只保证**语义对齐**（存在喘息窗口），不宣称数值对齐。
## ⚠ 这与 `§T2.5` 里「移动速度/冷却绝对值没有原作依据」是同一条口径，
##   不要把它写成「照抄原作 0.47 s」。
const ROOM_ATTACK_GAP_MSEC := 470

## `room_id` 为空的怪（塔楼早期内容、单元测试里的裸实例）**不参与节拍器** ——
## 那些场景没有房间概念，硬塞一个全局节拍会让旧关卡的节奏一起变，属越界改动。
var _room_next_slot_msec: Dictionary = {}
## 房间上一个拿到窗口的怪，以及它被连挡的次数（见 `_acquire_room_slot` 的轮转说明）。
var _room_last_holder: Dictionary = {}
var _room_holder_skip: Dictionary = {}
var _room_attack_gap_msec := ROOM_ATTACK_GAP_MSEC
## 被节拍器挡下的次数（诊断用：能区分「怪没进入射程」与「被节流」）
var _room_gate_blocks := 0


const SOUND_DEDUPE_MSEC := 500
const MAX_EVALUATIONS_PER_TICK := 8
const LIGHT_HUNTER_KINDS := ["melee_chaser", "fat_zombie03", "shielded", "exploder", "boss"]
const DARKNESS_SEEKER_KINDS := ["ranged_caster", "summoner", "ambusher"]
const RANGED_KINDS := ["ranged_caster", "summoner", "boss"]

## 事件猎杀（`set_hunt_target`）的默认有效期与刷新节奏（毫秒）。
##
## 它不是「猎杀持续多久」，而是**刷新间隔的上限**：事件机制每帧都会下发一次，
## 而本管理器只在「剩余有效期不足一半」时才真正改写记录 ⇒ 每只怪大约每
## `HUNT_REFRESH_MSEC / 2` 才被写一次字典。30 只怪的房间里，这条指令
## 不会变成「每帧 30 次写」。
##
## 它同时是**自动熄火**时间：事件一旦终结、不再刷新，猎杀在 1.2 s 内自然过期，
## 不需要事件机制反过来逐个解绑 —— 少一条「忘了关」的失败路径。
const HUNT_REFRESH_MSEC := 1200

var _vision: MonsterVisionSystem3D = VISION_SCRIPT.new()
var _records: Dictionary = {}
var _attack_tokens: Dictionary = {}
var _stimulus_sequence := 0
var _evaluation_count := 0
var _cache_hit_count := 0
var _maximum_updates_in_tick := 0
var _updates_this_tick := 0
var _update_tick_msec := -1


func register_enemy(enemy: Node3D) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var instance_id := enemy.get_instance_id()
	_records[instance_id] = _new_record(enemy)
	if GameplaySpatialRegistry3D != null:
		GameplaySpatialRegistry3D.register_node(
			enemy,
			GameplaySpatialRegistry3D.KIND_ENEMY,
			str(enemy.get("room_id"))
		)


func unregister_enemy(enemy: Node3D) -> void:
	if enemy == null:
		return
	release_attack_token(enemy)
	_records.erase(enemy.get_instance_id())
	if GameplaySpatialRegistry3D != null:
		GameplaySpatialRegistry3D.unregister_node(enemy)


func update_enemy_spatial(enemy: Node3D) -> void:
	if enemy != null and GameplaySpatialRegistry3D != null:
		GameplaySpatialRegistry3D.update_node(enemy, str(enemy.get("room_id")))


func evaluate_enemy(enemy: CharacterBody3D, force := false) -> Dictionary:
	return evaluate_enemy_read_only(enemy, force).duplicate(true)


## Physics consumers read the manager-owned, flat decision without copying it.
## Public snapshots and decision_changed still return isolated copies.
func evaluate_enemy_read_only(enemy: CharacterBody3D, force := false) -> Dictionary:
	return _evaluate_read_only(enemy, force, false)


## 即使命中感知缓存也要同步移动。实际执行决策时无需再写一次空间桶。
func evaluate_physics_decision(enemy: CharacterBody3D) -> Dictionary:
	return _evaluate_read_only(enemy, false, true)


func _evaluate_read_only(enemy: CharacterBody3D, force: bool, physics_step: bool) -> Dictionary:
	if enemy == null or not is_instance_valid(enemy):
		return _empty_read_only_decision()
	var instance_id := enemy.get_instance_id()
	if not _records.has(instance_id):
		register_enemy(enemy)
	elif physics_step:
		update_enemy_spatial(enemy)
	var record := _records[instance_id] as Dictionary
	var now := Time.get_ticks_msec()
	# A cached extended contact must not survive expiry or a hard legality change.
	var pursuit_id := int(record.get("pursuit_target_instance_id", 0))
	if pursuit_id > 0 and not _pursuit_is_live(enemy, record, now):
		_clear_pursuit_record(record)
		force = true
	if not force and now < int(record.get("next_update_msec", 0)):
		_cache_hit_count += 1
		return record["decision"] as Dictionary
	# 统一限制每个16ms窗口的重感知数量；超额对象顺延到下一帧，
	# 受击/灯光等 force 刷新仍保持即时，不牺牲玩法响应。
	if not force and _current_tick_update_count(now) >= MAX_EVALUATIONS_PER_TICK:
		record["next_update_msec"] = now + 1
		_records[instance_id] = record
		_cache_hit_count += 1
		return record["decision"] as Dictionary
	_track_update_budget(now)
	_evaluation_count += 1
	record["next_update_msec"] = now + UPDATE_INTERVAL_MSEC
	_update_spatial_record(enemy, record)
	if not physics_step:
		update_enemy_spatial(enemy)
	_prune_stimuli(record, now)
	var decision := _build_decision(enemy, record, now)
	if int(record.get("pursuit_target_instance_id", 0)) > 0:
		decision["pursuit_active"] = true
	var previous := record.get("decision", {}) as Dictionary
	decision["decision_sequence"] = int(record.get("decision_sequence", 0)) + 1
	decision["decision_age"] = 0.0
	record["decision_sequence"] = int(decision["decision_sequence"])
	decision.make_read_only()
	record["decision"] = decision
	_records[instance_id] = record
	if str(previous.get("awareness", "")) != str(decision.get("awareness", "")):
		decision_changed.emit(instance_id, decision.duplicate(true))
	return decision


func force_refresh_enemy(enemy: CharacterBody3D) -> Dictionary:
	return evaluate_enemy(enemy, true)


func invalidate_enemy(enemy: CharacterBody3D) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if not _records.has(enemy.get_instance_id()):
		register_enemy(enemy)
	var record := _records[enemy.get_instance_id()] as Dictionary
	record["next_update_msec"] = 0
	_records[enemy.get_instance_id()] = record


func notify_enemy_attacked(enemy: CharacterBody3D, attacker: Node3D) -> void:
	if enemy == null or attacker == null or not is_instance_valid(enemy) or not is_instance_valid(attacker):
		return
	if not attacker.is_in_group("player_3d"):
		if _is_arms_taker(attacker) and enemy.is_in_group("enemy_3d"):
			var enemy_id := enemy.get_instance_id()
			if not _records.has(enemy_id):
				register_enemy(enemy)
			var enemy_record := _records[enemy_id] as Dictionary
			_append_stimulus(
				enemy_record, "enemy_damage_contact", attacker.global_position,
				attacker.get_instance_id(), 1.0, DAMAGE_AGGRO_DURATION_MSEC, true,
				"arms_taker_actual_damage"
			)
			_records[enemy_id] = enemy_record
		return
	var instance_id := enemy.get_instance_id()
	if not _records.has(instance_id):
		register_enemy(enemy)
	var now := Time.get_ticks_msec()
	var record := _records[instance_id] as Dictionary
	record["forced_target_instance_id"] = attacker.get_instance_id()
	record["forced_target_until_msec"] = now + DAMAGE_AGGRO_DURATION_MSEC
	record["last_known_target_position"] = attacker.global_position
	record["last_contact_msec"] = now
	record["next_update_msec"] = 0
	_append_stimulus(
		record, "damage_contact", attacker.global_position, attacker.get_instance_id(),
		1.0, DAMAGE_AGGRO_DURATION_MSEC, true, "actual_damage"
	)
	_records[instance_id] = record
	_confirm_combat_contact(enemy, record, attacker, now, true)


func broadcast_sound_stimulus(
	world_position: Vector3,
	radius: float,
	stimulus_kind := "interaction",
	_source: Node3D = null
) -> int:
	var alerted := 0
	var now := Time.get_ticks_msec()
	var candidates: Array[Node3D] = []
	if GameplaySpatialRegistry3D != null:
		candidates = GameplaySpatialRegistry3D.query_radius(
			world_position, radius, [GameplaySpatialRegistry3D.KIND_ENEMY]
		)
	else:
		for instance_id_value in _records.keys():
			var fallback := instance_from_id(int(instance_id_value)) as Node3D
			if fallback != null:
				candidates.append(fallback)
	for candidate in candidates:
		var enemy := candidate as CharacterBody3D
		if enemy == null or not is_instance_valid(enemy) or float(enemy.get("current_hp")) <= 0.0:
			continue
		var offset := world_position - enemy.global_position
		var distance := Vector2(offset.x, offset.z).length()
		if absf(offset.y) > 4.5 or distance > radius:
			continue
		if not _sound_reaches_enemy(enemy, world_position, radius, distance):
			continue
		var instance_id := enemy.get_instance_id()
		if not _records.has(instance_id):
			register_enemy(enemy)
		var record := _records[instance_id] as Dictionary
		var signature := "%s:%d:%d" % [stimulus_kind, roundi(world_position.x * 2.0), roundi(world_position.z * 2.0)]
		if (
			signature == str(record.get("last_sound_signature", ""))
			and now - int(record.get("last_sound_msec", -100000)) < SOUND_DEDUPE_MSEC
		):
			continue
		record["last_sound_signature"] = signature
		record["last_sound_msec"] = now
		record["sound_stimulus_position"] = world_position
		record["sound_stimulus_kind"] = stimulus_kind
		record["sound_until_msec"] = now + SOUND_MEMORY_DURATION_MSEC
		record["next_update_msec"] = 0
		_append_stimulus(
			record, "sound_contact", world_position, 0,
			clampf(1.0 - distance / maxf(radius, 0.01), 0.1, 1.0),
			SOUND_MEMORY_DURATION_MSEC, true, stimulus_kind
		)
		_records[instance_id] = record
		if enemy.has_method("activate_from_stimulus"):
			enemy.call("activate_from_stimulus", world_position, stimulus_kind)
		alerted += 1
	return alerted


## 事件级猎杀：把「玩家就在那里」这条敌情直接押进该怪的记录，**不需要它先被打到**。
##
## 与 `notify_enemy_attacked` 的分工（两者不许互相顶替）：
##   · 那个是**反馈**：谁打了我 ⇒ 我记住谁。有效期 8 s，走 `damage_contact`，
##     由真实受击驱动。
##   · 这个是**指令**：事件机制要求这一批怪围上去。走 `hunt_contact`，有效期短、
##     必须持续刷新，因此天然是「事件在跑才有效」。
##
## 因此本方法不写 `forced_target_*`（那组字段的语义是「被打过」）：已受伤的怪
## 再被猎杀时，`damage_contact` 仍按原有优先级压过 `hunt_contact`，两条刺激不串账。
##
## 返回 true 表示**这次真的写了记录**；被刷新窗口挡下时返回 false —— 调用方
## 不得把 false 当成失败（它只表示"没必要重复写"）。
func set_hunt_target(enemy: Node3D, target: Node3D, duration_msec := HUNT_REFRESH_MSEC) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if target == null or not is_instance_valid(target):
		return false
	# 已阵亡的不收指令：猎杀不是复活术，也不该给尸体继续记账。
	if str(enemy.get("ai_state")) == "dead":
		return false
	var instance_id := enemy.get_instance_id()
	if not _records.has(instance_id):
		register_enemy(enemy)
	var now := Time.get_ticks_msec()
	var record := _records[instance_id] as Dictionary
	var target_id := target.get_instance_id()
	# 同一目标、且剩余有效期仍充足 ⇒ 不重写（见 `HUNT_REFRESH_MSEC`）。
	if (
		int(record.get("hunt_target_instance_id", 0)) == target_id
		and now + duration_msec / 2 <= int(record.get("hunt_until_msec", 0))
	):
		return false
	record["hunt_target_instance_id"] = target_id
	record["hunt_until_msec"] = now + maxi(1, duration_msec)
	record["hunt_target_position"] = target.global_position
	record["next_update_msec"] = 0
	_records[instance_id] = record
	return true


## 关卡玩法锁定追猎：允许明确指定的敌人跨已开放的房门追向玩家。
## 与普通感知的“本房合法目标”并列，不会放宽其它敌人的目标合法性。
func set_gameplay_target(enemy: Node3D, target: Node3D, duration_msec := 5000) -> bool:
	if enemy == null or not is_instance_valid(enemy) or target == null or not is_instance_valid(target):
		return false
	if str(enemy.get("ai_state")) == "dead":
		return false
	var instance_id := enemy.get_instance_id()
	if not _records.has(instance_id):
		register_enemy(enemy)
	var record := _records[instance_id] as Dictionary
	var now := Time.get_ticks_msec()
	var until := now + maxi(1, duration_msec)
	var changed := (
		int(record.get("gameplay_target_instance_id", 0)) != target.get_instance_id()
		or int(record.get("gameplay_target_until_msec", 0)) < now + duration_msec / 2
	)
	record["gameplay_target_instance_id"] = target.get_instance_id()
	record["gameplay_target_until_msec"] = until
	record["gameplay_target_position"] = target.global_position
	if changed:
		record["next_update_msec"] = 0
	_records[instance_id] = record
	return changed


func request_attack_token(enemy: Node3D, target: Node3D, channel := "melee") -> bool:
	if enemy == null or target == null or not is_instance_valid(enemy) or not is_instance_valid(target):
		return false
	var enemy_id := enemy.get_instance_id()
	var target_id := target.get_instance_id()
	var normalized_channel := "ranged" if channel == "ranged" else "melee"
	var existing := _records.get(enemy_id, {}) as Dictionary
	if (
		int(existing.get("attack_token_target_id", 0)) == target_id
		and str(existing.get("attack_token_channel", "")) == normalized_channel
	):
		return true
	# —— 房间节拍器（见 `ROOM_ATTACK_GAP_MSEC` 的完整依据）——
	# 位置必须在「已持有令牌 ⇒ 直接放行」之后：那条早退回的是「我已经被准入过」，
	# 若也受节拍器约束，同一只怪在 telegraph 期间重入会把自己再挡一次。
	# ⚠ 也必须放在「通道上限」判定**之后**：先占槽再被上限拒掉 =
	#   白白吃掉一个喘息窗口（全房因此少一次出手），是那种「数字小幅偏移、没人会查」的错。
	var target_tokens := _attack_tokens.get(target_id, {"melee": {}, "ranged": {}}) as Dictionary
	var holders := target_tokens.get(normalized_channel, {}) as Dictionary
	var limit := MAX_RANGED_TOKENS_PER_TARGET if normalized_channel == "ranged" else MAX_MELEE_TOKENS_PER_TARGET
	_prune_token_holders(holders)
	if holders.size() >= limit:
		return false
	if not _acquire_room_slot(enemy):
		return false
	release_attack_token(enemy)
	holders[enemy_id] = weakref(enemy)
	target_tokens[normalized_channel] = holders
	_attack_tokens[target_id] = target_tokens
	existing["attack_token_target_id"] = target_id
	existing["attack_token_channel"] = normalized_channel
	_records[enemy_id] = existing
	return true


## 房间节拍器的一次「取号」。成功 = 这只怪获得本房间下一个攻击窗口。
##
## 语义是**节拍器**而不是限流器：
## `_room_next_slot_msec[room]` 存的是「下一个可用窗口的时刻」，每次放行就往后推
## `_room_attack_gap_msec`。所以哪怕 10 只怪在同一帧全部请求，也只有 1 只拿到，
## 其余按 470 ms 的间隔依次放行 —— 这正是原作「错开攻击时机」的形态。
##
## `room_id` 为空的怪直接放行（不节流），见 `ROOM_ATTACK_GAP_MSEC` 的说明。
func _acquire_room_slot(enemy: Node3D) -> bool:
	var room := str(enemy.get("room_id"))
	if room.is_empty():
		return true
	var now := Time.get_ticks_msec()
	var next_slot := int(_room_next_slot_msec.get(room, 0))
	if now < next_slot:
		_room_gate_blocks += 1
		return false
	# —— 轮转：同一只怪不得连续吃两个窗口（2026-10-31）——
	#
	# ## 为什么要这一条
	# 节拍器原本是「先到先得」：窗口一开放，谁先调到这里谁拿。而 `_tick_chase` 里
	# 这段检查**每帧都会重试**，于是同一帧内谁先被 `_physics_process` 处理就成了排序规则
	# —— 也就是**节点树的顺序**。表现是某几只（树里靠前的）反复拿到窗口，
	# 另几只整场开不了一次火；房间越挤越明显，业主读到的正是「有的怪一直打、
	# 有的一直不打」，而不是「总量太多」。
	#
	# ## 为什么只挡一次
	# 挡两次以上会让"房里只剩下这只怪"时它自己也被饿住。所以：
	# ① 只在房里还有别的活怪时生效；② 同一只最多连挡 1 次。
	# 挡下**不推进** `_room_next_slot_msec`，所以别的怪下一帧立刻能拿，总密度不变。
	var my_id := enemy.get_instance_id()
	if my_id == int(_room_last_holder.get(room, 0)) \
			and _living_enemies_in_room(room) > 1 \
			and int(_room_holder_skip.get(room, 0)) < 1:
		_room_holder_skip[room] = int(_room_holder_skip.get(room, 0)) + 1
		_room_gate_blocks += 1
		return false
	_room_holder_skip[room] = 0
	_room_last_holder[room] = my_id
	_room_next_slot_msec[room] = now + _room_attack_gap_msec
	return true


## 本房还活着几只怪。只用 `_records`（全部已注册的怪都在里面），
## 不遍历场景树 —— 每次窗口开放（约 2 次/秒）算一次，几十条记录的线性扫描可以忽略。
func _living_enemies_in_room(room: String) -> int:
	var alive := 0
	for key in _records.keys():
		var data := _records[key] as Dictionary
		if str(data.get("room_id", "")) != room:
			continue
		# 记录本身不含节点引用 ⇒ 用 instance_id 反查。**必须查真实 `ai_state`**：
		# 死掉的怪不会被 `unregister_enemy` 立刻摘掉（`_die()` 只停 AI、不 free），
		# 只数记录会把尸体算进"房里还有别人"，于是唯一那只活怪被自己饿住。
		var node := instance_from_id(int(key))
		if node == null or not is_instance_valid(node):
			continue
		if str(node.get("ai_state")) == "dead":
			continue
		alive += 1
	return alive


## 关卡级覆盖节拍间隔（秒）。由 `Dungeon3D` 装配时从 `monster_rules.ai` 下发。
##
## 为什么做成可覆盖而不是写死常量：不同关卡的空间尺度差很多 ——
## 25×25 的小房与 45×40 的枢纽，同样的 470 ms 读起来完全不是一个密度。
## 未配置的关卡沿用 `ROOM_ATTACK_GAP_MSEC`，行为不变。
func set_room_attack_gap_sec(seconds: float) -> void:
	if seconds <= 0.0:
		_room_attack_gap_msec = ROOM_ATTACK_GAP_MSEC
		_room_next_slot_msec.clear()
		return
	_room_attack_gap_msec = maxi(1, int(round(seconds * 1000.0)))
	_room_next_slot_msec.clear()


func _clear_room_gate_state() -> void:
	_room_next_slot_msec.clear()
	_room_last_holder.clear()
	_room_holder_skip.clear()


## 诊断读数。被节流挡下的次数是定位「怪站着不动」的关键：
## 它与「没进射程」在表现上一样，只有这个计数能把两者分开。
func get_room_gate_stats() -> Dictionary:
	return {
		"gap_msec": _room_attack_gap_msec,
		"blocked": _room_gate_blocks,
		"rooms_tracked": _room_next_slot_msec.size(),
	}


func release_attack_token(enemy: Node) -> void:
	if enemy == null:
		return
	var enemy_id := enemy.get_instance_id()
	var record := _records.get(enemy_id, {}) as Dictionary
	var target_id := int(record.get("attack_token_target_id", 0))
	var channel := str(record.get("attack_token_channel", ""))
	if target_id > 0 and _attack_tokens.has(target_id):
		var target_tokens := _attack_tokens[target_id] as Dictionary
		var holders := target_tokens.get(channel, {}) as Dictionary
		holders.erase(enemy_id)
		target_tokens[channel] = holders
		if (target_tokens.get("melee", {}) as Dictionary).is_empty() and (target_tokens.get("ranged", {}) as Dictionary).is_empty():
			_attack_tokens.erase(target_id)
		else:
			_attack_tokens[target_id] = target_tokens
	record["attack_token_target_id"] = 0
	record["attack_token_channel"] = ""
	if _records.has(enemy_id):
		_records[enemy_id] = record


func get_enemy_snapshot(enemy: Node3D) -> Dictionary:
	if enemy == null or not _records.has(enemy.get_instance_id()):
		return _empty_decision()
	var record := _records[enemy.get_instance_id()] as Dictionary
	var snapshot := (record.get("decision", _empty_decision()) as Dictionary).duplicate(true)
	snapshot["memory"] = (record.get("stimuli", []) as Array).duplicate(true)
	snapshot["attack_token_channel"] = str(record.get("attack_token_channel", ""))
	snapshot["attack_token_target_id"] = int(record.get("attack_token_target_id", 0))
	snapshot["hunt_target_instance_id"] = int(record.get("hunt_target_instance_id", 0))
	snapshot["hunt_until_msec"] = int(record.get("hunt_until_msec", 0))
	snapshot["pursuit_target_instance_id"] = int(record.get("pursuit_target_instance_id", 0))
	snapshot["pursuit_contact_msec"] = int(record.get("pursuit_contact_msec", -1))
	snapshot["pursuit_until_msec"] = int(record.get("pursuit_until_msec", 0))
	snapshot["pursuit_source_instance_id"] = int(record.get("pursuit_source_instance_id", 0))
	snapshot["pursuit_position"] = record.get("pursuit_position", Vector3.ZERO)
	snapshot["room_id"] = str(record.get("room_id", ""))
	snapshot["floor_index"] = int(record.get("floor_index", 0))
	return snapshot


func get_manager_snapshot() -> Dictionary:
	_prune_records()
	var token_counts := {"melee": 0, "ranged": 0}
	for target_tokens_value in _attack_tokens.values():
		var target_tokens := target_tokens_value as Dictionary
		for channel in ["melee", "ranged"]:
			var holders := target_tokens.get(channel, {}) as Dictionary
			_prune_token_holders(holders)
			token_counts[channel] = int(token_counts[channel]) + holders.size()
	return {
		"registered_enemy_count": _records.size(),
		"evaluation_count": _evaluation_count,
		"cache_hit_count": _cache_hit_count,
		"update_interval_msec": UPDATE_INTERVAL_MSEC,
		"maximum_updates_in_tick": _maximum_updates_in_tick,
		"max_evaluations_per_tick": MAX_EVALUATIONS_PER_TICK,
		"attack_tokens": token_counts,
		"target_token_buckets": _attack_tokens.size(),
		"spatial_registry": GameplaySpatialRegistry3D.get_snapshot() if GameplaySpatialRegistry3D != null else {},
	}


func _build_decision(enemy: CharacterBody3D, record: Dictionary, now: int) -> Dictionary:
	var enemy_kind := str(enemy.get("enemy_kind"))
	var policy := "darkness_seeker" if enemy_kind in DARKNESS_SEEKER_KINDS else "light_hunter"
	var illumination := enemy.call("get_illumination_snapshot") as Dictionary if enemy.has_method("get_illumination_snapshot") else {}
	var light_state := str(illumination.get("illumination_state", "darkness"))
	var vision_range := _vision_range_for_light_state(light_state, enemy)
	if enemy.has_method("get_minimum_vision_range"):
		vision_range = maxf(vision_range, float(enemy.call("get_minimum_vision_range")))
	var forced_target_id := int(record.get("forced_target_instance_id", 0))
	if forced_target_id > 0 and now <= int(record.get("forced_target_until_msec", 0)):
		var forced_target := instance_from_id(forced_target_id) as Node3D
		if _target_is_legal(enemy, forced_target):
			record["last_known_target_position"] = forced_target.global_position
			if _pursuit_memory_msec(enemy) > 0 and _pursuit_actor_ready(enemy) and _pursuit_has_sight(enemy, forced_target):
				_confirm_combat_contact(enemy, record, forced_target, now, false)
			return _decision(
				"damage_contact", forced_target_id, false, forced_target.global_position,
				forced_target.global_position, "damage", policy, true, "combat", vision_range,
				"damage_target_locked", 1000.0
			)
		record["forced_target_instance_id"] = 0
		record["forced_target_until_msec"] = 0

	# 事件猎杀：与「被打过」同级地压过视觉与光照策略 —— 封锁房里关着灯，
	# 若还让黑暗追光者先去找暗处，玩家会看到"一半怪围上来、一半怪躲开"。
	# `target_visible = false` / `line_of_sight = false` 是**如实**报告：它们没看见你，
	# 只是知道你在哪。Enemy3D 靠 `hunt_contact` 走 stimulus_tracking 这一档来行动。
	var hunt_id := int(record.get("hunt_target_instance_id", 0))
	var gameplay_target_id := int(record.get("gameplay_target_instance_id", 0))
	if gameplay_target_id > 0 and now <= int(record.get("gameplay_target_until_msec", 0)):
		var gameplay_target := instance_from_id(gameplay_target_id) as Node3D
		if _target_is_legal(enemy, gameplay_target):
			var gameplay_position := gameplay_target.global_position
			record["gameplay_target_position"] = gameplay_position
			record["last_known_target_position"] = gameplay_position
			record["last_contact_msec"] = now
			record["selected_target_instance_id"] = gameplay_target_id
			return _decision(
				"hunt_contact", gameplay_target_id, false, gameplay_position,
				gameplay_position, "hunt", policy, false, "combat", vision_range,
				"gameplay_target_locked", 995.0
			)
	if hunt_id > 0 and now <= int(record.get("hunt_until_msec", 0)):
		var hunted := instance_from_id(hunt_id) as Node3D
		if _target_is_legal(enemy, hunted):
			var hunted_position := hunted.global_position
			record["hunt_target_position"] = hunted_position
			record["last_known_target_position"] = hunted_position
			record["last_contact_msec"] = now
			record["selected_target_instance_id"] = hunt_id
			return _decision(
				"hunt_contact", hunt_id, false, hunted_position,
				hunted_position, "hunt", policy, false, "combat", vision_range,
				"event_hunt_target_locked", 990.0
			)
		record["hunt_target_instance_id"] = 0
		record["hunt_until_msec"] = 0

	var selected := _select_visible_target(enemy, record, vision_range)
	if not selected.is_empty():
		var visible_target := selected.get("target") as Node3D
		var visible_position := visible_target.global_position
		record["last_known_target_position"] = visible_position
		record["last_contact_msec"] = now
		record["selected_target_instance_id"] = visible_target.get_instance_id()
		record["selected_target_score"] = float(selected.get("score", 0.0))
		_append_stimulus(record, "visual_contact", visible_position, visible_target.get_instance_id(), 1.0, MEMORY_DURATION_MSEC, true, "vision")
		_confirm_combat_contact(enemy, record, visible_target, now, true)
		return _decision(
			"visual_contact", visible_target.get_instance_id(), true, visible_position,
			visible_position, "vision", policy, true, "combat", vision_range,
			str(selected.get("reason_code", "nearest_visible_target")), float(selected.get("score", 0.0))
		)

	var light_kind := str(illumination.get("dominant_light_kind", "none"))
	var light_instance_id := int(illumination.get("dominant_light_instance_id", 0))
	var light := instance_from_id(light_instance_id) as Light3D if light_instance_id > 0 else null
	var light_position := light.global_position if is_instance_valid(light) else enemy.global_position
	var previous_light_state := str(record.get("last_illumination_state", "darkness"))
	var previous_light_id := int(record.get("last_light_instance_id", 0))
	record["last_illumination_state"] = light_state
	record["last_light_instance_id"] = light_instance_id
	if light_state == "artificial_light" and light_kind == "flashlight":
		var owner_player := _resolve_light_owner(light)
		if _target_is_legal(enemy, owner_player):
			record["last_known_target_position"] = owner_player.global_position
			record["last_contact_msec"] = now
			if policy == "light_hunter":
				_confirm_combat_contact(enemy, record, owner_player, now, false)
				return _decision(
					"flashlight_contact", owner_player.get_instance_id(), false,
					owner_player.global_position, owner_player.global_position,
					"flashlight", policy, true, "combat", vision_range,
					"flashlight_owner_confirmed", 850.0
				)
			return _decision(
				"seek_darkness", 0, false, Vector3.ZERO,
				_find_dark_position(enemy, light_position), "flashlight", policy, false,
				"combat", vision_range, "light_survival_priority", 900.0
			)

	if light_state == "sunlight" and policy == "darkness_seeker":
		return _decision(
			"seek_darkness", 0, false, Vector3.ZERO,
			_find_dark_position(enemy, light_position), "sun", policy, false,
			"combat", vision_range, "sun_survival_priority", 950.0
		)
	if light_state == "artificial_light" and light_kind != "flashlight" and policy == "darkness_seeker":
		return _decision(
			"seek_darkness", 0, false, Vector3.ZERO,
			_find_dark_position(enemy, light_position), light_kind, policy, false,
			"alert", vision_range, "room_light_survival", 700.0
		)

	# The longer range is only available after a real or shared combat contact.
	# Once fully occluded, keep the confirmed point rather than reading through walls.
	if _pursuit_is_live(enemy, record, now):
		var target := instance_from_id(int(record["pursuit_target_instance_id"])) as Node3D
		if _pursuit_has_sight(enemy, target):
			_confirm_combat_contact(enemy, record, target, now, false)
			return _decision(
				"pursuit_contact", target.get_instance_id(), true, target.global_position,
				target.global_position, "pursuit", policy, true, "combat", vision_range,
				"extended_combat_contact", 480.0
			)
		_relay_pursuit_contact(enemy, record, now)
		return _decision(
			"pursuit_memory", 0, false, Vector3.ZERO,
			record["pursuit_position"] as Vector3, "pursuit", policy, false, "alert", vision_range,
			"extended_last_confirmed_position", 360.0
		)

	var players := enemy.get_tree().get_nodes_in_group("player_3d")
	var proximity := _vision.find_proximity_player(enemy, players, float(ai_param_for(
		enemy, "proximity_awareness_m", MonsterVisionSystem3D.PROXIMITY_AWARENESS_RANGE
	)))
	if bool(proximity.get("detected", false)):
		return _decision(
			"proximity_contact", 0, false, Vector3.ZERO,
			proximity.get("stimulus_position", enemy.global_position) as Vector3,
			"proximity", policy, false, "alert", vision_range,
			"occlusion_checked_proximity", 400.0
		)
	if now <= int(record.get("sound_until_msec", 0)):
		return _decision(
			"sound_contact", 0, false, Vector3.ZERO,
			record.get("sound_stimulus_position", enemy.global_position) as Vector3,
			str(record.get("sound_stimulus_kind", "interaction")), policy, false,
			"alert", vision_range, "sound_position_only", 320.0
		)
	if now <= int(record.get("ally_alert_until_msec", 0)):
		return _decision(
			"ally_alert", 0, false, Vector3.ZERO,
			record.get("ally_alert_position", enemy.global_position) as Vector3,
			"ally", policy, false, "alert", vision_range,
			"limited_ally_share", 280.0
		)
	if light_state == "artificial_light" and light_kind != "flashlight":
		if previous_light_state != "artificial_light" or previous_light_id != light_instance_id:
			record["room_light_search_until_msec"] = now + 4000
		if now < int(record.get("room_light_search_until_msec", 0)):
			return _decision(
				"room_light_search", 0, false, Vector3.ZERO,
				_room_light_search_position(enemy, light_position), light_kind, policy,
				false, "alert", vision_range, "room_light_has_no_player_target", 240.0
			)

	var last_contact := int(record.get("last_contact_msec", -100000))
	if now - last_contact <= MEMORY_DURATION_MSEC:
		return _decision(
			"lost_contact", 0, false, Vector3.ZERO,
			record.get("last_known_target_position", enemy.global_position) as Vector3,
			"memory", policy, false, "alert", vision_range,
			"last_known_position_only", 200.0
		)
	return _decision(
		"unaware", 0, false, Vector3.ZERO, Vector3.ZERO, "none", policy,
		false, "idle", vision_range, "no_valid_stimulus", 0.0
	)


func _select_visible_target(enemy: CharacterBody3D, record: Dictionary, vision_range: float) -> Dictionary:
	var candidates: Array[Dictionary] = []
	var current_id := int(record.get("selected_target_instance_id", 0))
	var values: Array[Node] = []
	values.append_array(enemy.get_tree().get_nodes_in_group("player_3d"))
	if _is_arms_taker(enemy):
		values.append_array(enemy.get_tree().get_nodes_in_group("enemy_3d"))
	for value in values:
		var target := value as Node3D
		if not _target_is_legal(enemy, target):
			continue
		var vision := _vision.evaluate_target(enemy, target, vision_range)
		if not bool(vision.get("visible", false)):
			continue
		var distance := float(vision.get("distance", vision_range))
		var score := 500.0 + maxf(0.0, vision_range - distance) * 8.0
		if target.is_in_group("enemy_3d"):
			score -= 1.0
		candidates.append({"target": target, "score": score, "distance": distance})
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if is_equal_approx(float(a["score"]), float(b["score"])):
			return int((a["target"] as Node3D).get_instance_id()) < int((b["target"] as Node3D).get_instance_id())
		return float(a["score"]) > float(b["score"])
	)
	var best := candidates[0] as Dictionary
	# 对当前候选使用与此帧相同的未加成评分；只有新目标高出15%才切换。
	# 不使用旧帧分数，也不额外给当前目标加常量，避免迟滞被距离变化永久锁死。
	for candidate in candidates:
		var target := candidate.get("target") as Node3D
		if target.get_instance_id() != current_id:
			continue
		if (
			(best.get("target") as Node3D).get_instance_id() != current_id
			and float(best.get("score", 0.0)) < float(candidate.get("score", 0.0)) * TARGET_SWITCH_MARGIN
		):
			candidate["reason_code"] = "target_lock_hysteresis"
			return candidate
	best["reason_code"] = "highest_threat_visible"
	return best


func _is_arms_taker(node: Node3D) -> bool:
	return node != null and is_instance_valid(node) and str(node.get("elite_id")) == "elite_arms_taker"


func _target_is_legal(enemy: CharacterBody3D, target: Node3D, require_room := false) -> bool:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	var player_target := target.is_in_group("player_3d")
	var enemy_target := target.is_in_group("enemy_3d")
	if not player_target and not enemy_target:
		return false
	# 相位迷雾期间普通敌人无法把玩家选作目标；物理碰撞和伤害结算不受影响。
	if player_target and target.has_method("is_untargetable_for_enemies") and bool(target.call("is_untargetable_for_enemies")):
		return false
	if enemy_target and not _is_arms_taker(enemy):
		return false
	if enemy_target and target == enemy:
		return false
	if float(target.get("current_hp")) <= 0.0:
		return false
	if absf(target.global_position.y - enemy.global_position.y) > 4.5:
		return false
	if player_target:
		var gameplay_record: Dictionary = _records.get(enemy.get_instance_id(), {}) as Dictionary
		if (
			int(gameplay_record.get("gameplay_target_instance_id", 0)) == target.get_instance_id()
			and Time.get_ticks_msec() <= int(gameplay_record.get("gameplay_target_until_msec", 0))
		):
			return true
	var enemy_room := str(enemy.get("room_id"))
	if enemy_room.is_empty():
		return not require_room
	var cursor: Node = enemy
	while cursor != null:
		if cursor.has_method("ai_current_room_id"):
			var current_room := str(cursor.call("ai_current_room_id"))
			return current_room == enemy_room or (not require_room and current_room.is_empty())
		cursor = cursor.get_parent()
	return true


## Optional extended perception. Absent/invalid ranges and durations do not enable it.
static func _positive_ai_param(enemy: Node, key: String) -> float:
	var value: Variant = ai_param_for(enemy, key, 0.0)
	if not (value is float or value is int):
		return 0.0
	var number := float(value)
	return number if is_finite(number) and number > 0.0 else 0.0


func _pursuit_memory_msec(enemy: Node) -> int:
	if _positive_ai_param(enemy, "pursuit_range_m") <= 0.0:
		return 0
	return roundi(_positive_ai_param(enemy, "pursuit_memory_sec") * 1000.0)


func _pursuit_actor_ready(enemy: CharacterBody3D) -> bool:
	return (is_instance_valid(enemy) and enemy.is_inside_tree() and not enemy.is_queued_for_deletion()
		and not str(enemy.get("room_id")).is_empty()
		and enemy.has_method("can_use_extended_pursuit") and bool(enemy.call("can_use_extended_pursuit")))


func _pursuit_is_live(enemy: CharacterBody3D, record: Dictionary, now: int) -> bool:
	var id := int(record.get("pursuit_target_instance_id", 0))
	if id <= 0 or now >= int(record.get("pursuit_until_msec", 0)):
		return false
	if _pursuit_memory_msec(enemy) <= 0 or not _pursuit_actor_ready(enemy):
		return false
	var target := instance_from_id(id) as Node3D
	return _target_is_legal(enemy, target, true) and target.is_in_group("player_3d")


func _pursuit_has_sight(enemy: CharacterBody3D, target: Node3D) -> bool:
	var offset := target.global_position - enemy.global_position
	return (Vector2(offset.x, offset.z).length() <= _positive_ai_param(enemy, "pursuit_range_m")
		and _vision.has_line_of_sight(enemy, target))


func _clear_pursuit_record(record: Dictionary) -> void:
	for key in ["pursuit_target_instance_id", "pursuit_contact_msec", "pursuit_until_msec",
		"pursuit_source_instance_id", "pursuit_position", "pursuit_last_relay_msec"]:
		record.erase(key)
	record["next_update_msec"] = 0


## Lifecycle cancellation affects only the optional contact lock; never the event hunt
## or damage-aggro ledger. Called by the existing Enemy3D activation/state owner.
func clear_extended_pursuit(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	var record := _records.get(enemy.get_instance_id(), {}) as Dictionary
	if int(record.get("pursuit_target_instance_id", 0)) <= 0:
		return
	_clear_pursuit_record(record)
	record["decision"] = _empty_read_only_decision()


func _confirm_combat_contact(source: CharacterBody3D, record: Dictionary, target: Node3D, now: int, legacy_alert: bool) -> void:
	var duration := _pursuit_memory_msec(source)
	var strong_share := duration > 0 and _positive_ai_param(source, "ally_combat_radius_m") > 0.0
	if legacy_alert and not strong_share:
		_share_ally_alert(source, target.global_position, now, source.get_instance_id())
	if duration <= 0 or not _pursuit_actor_ready(source) or not _target_is_legal(source, target, true) or not target.is_in_group("player_3d"):
		return
	var target_id := target.get_instance_id()
	if int(record.get("pursuit_target_instance_id", 0)) != target_id:
		record.erase("pursuit_last_relay_msec")
	record["pursuit_target_instance_id"] = target_id
	record["pursuit_contact_msec"] = now
	record["pursuit_until_msec"] = now + duration
	record["pursuit_source_instance_id"] = source.get_instance_id()
	record["pursuit_position"] = target.global_position
	record["last_known_target_position"] = target.global_position
	record["last_contact_msec"] = now
	record["selected_target_instance_id"] = target_id
	if strong_share:
		_relay_pursuit_contact(source, record, now)


## Share from the source's body, not from the player's position. A relay carries
## the original evidence timestamp/deadline; it cannot create fresh evidence.
func _relay_pursuit_contact(source: CharacterBody3D, source_record: Dictionary, now: int) -> void:
	var radius := _positive_ai_param(source, "ally_combat_radius_m")
	if radius <= 0.0 or GameplaySpatialRegistry3D == null or not _pursuit_is_live(source, source_record, now):
		return
	if now - int(source_record.get("pursuit_last_relay_msec", -100000)) < SOUND_DEDUPE_MSEC:
		return
	source_record["pursuit_last_relay_msec"] = now
	var room := str(source.get("room_id"))
	var target_id := int(source_record["pursuit_target_instance_id"])
	var target := instance_from_id(target_id) as Node3D
	var contact := int(source_record["pursuit_contact_msec"])
	var position := source_record["pursuit_position"] as Vector3
	for candidate in GameplaySpatialRegistry3D.query_radius(source.global_position, radius, [GameplaySpatialRegistry3D.KIND_ENEMY], [room]):
		var ally := candidate as CharacterBody3D
		if ally == source or not _pursuit_actor_ready(ally):
			continue
		if str(ally.get("room_id")) != room or absf(ally.global_position.y - source.global_position.y) > 4.5:
			continue
		var duration := _pursuit_memory_msec(ally)
		if duration <= 0 or _positive_ai_param(ally, "ally_combat_radius_m") <= 0.0 or not _target_is_legal(ally, target, true):
			continue
		var deadline := mini(int(source_record["pursuit_until_msec"]), contact + duration)
		if deadline <= now:
			continue
		var ally_id := ally.get_instance_id()
		if not _records.has(ally_id):
			register_enemy(ally)
		var record := _records[ally_id] as Dictionary
		if int(record.get("pursuit_contact_msec", -1)) >= contact:
			continue
		if not _vision.has_line_of_sight(source, ally):
			continue
		if int(record.get("pursuit_target_instance_id", 0)) != target_id:
			record.erase("pursuit_last_relay_msec")
		record["pursuit_target_instance_id"] = target_id
		record["pursuit_contact_msec"] = contact
		record["pursuit_until_msec"] = deadline
		record["pursuit_source_instance_id"] = int(source_record["pursuit_source_instance_id"])
		record["pursuit_position"] = position
		record["last_known_target_position"] = position
		record["next_update_msec"] = 0
		_append_stimulus(record, "ally_pursuit", position, source.get_instance_id(), 0.8, deadline - now, false, "nearby_combat_contact")


func _share_ally_alert(source: CharacterBody3D, position: Vector3, now: int, source_id: int) -> void:
	if GameplaySpatialRegistry3D == null:
		return
	var source_room := str(source.get("room_id"))
	var room_filter: Array[String] = []
	if not source_room.is_empty():
		room_filter.append(source_room)
	# 警报传播半径可按关卡（或房间）配置：远征01 房间级配大半径 ⇒
	# 「一群进入战斗，全房同伴一起围上来」。缺省 10 m = 现有全局常量。
	var share_radius := float(ai_param_for(source, "alert_share_radius_m", ALERT_SHARE_RADIUS))
	for candidate in GameplaySpatialRegistry3D.query_radius(
		position, share_radius, [GameplaySpatialRegistry3D.KIND_ENEMY], room_filter
	):
		var ally := candidate as CharacterBody3D
		if ally == null or ally == source or float(ally.get("current_hp")) <= 0.0:
			continue
		var ally_id := ally.get_instance_id()
		if not _records.has(ally_id):
			register_enemy(ally)
		var record := _records[ally_id] as Dictionary
		if int(record.get("last_ally_source_id", 0)) == source_id and now - int(record.get("last_ally_alert_msec", -100000)) < SOUND_DEDUPE_MSEC:
			continue
		record["last_ally_source_id"] = source_id
		record["last_ally_alert_msec"] = now
		record["ally_alert_position"] = position
		record["ally_alert_until_msec"] = now + ALLY_ALERT_DURATION_MSEC
		record["next_update_msec"] = 0
		_append_stimulus(record, "ally_alert", position, 0, 0.55, ALLY_ALERT_DURATION_MSEC, false, "limited_share")
		_records[ally_id] = record


func _append_stimulus(
	record: Dictionary,
	type_id: String,
	position: Vector3,
	source_instance_id: int,
	confidence: float,
	duration_msec: int,
	line_of_sight: bool,
	reason_code: String
) -> void:
	var now := Time.get_ticks_msec()
	var stimuli := record.get("stimuli", []) as Array
	_stimulus_sequence += 1
	stimuli.append({
		"stimulus_id": _stimulus_sequence,
		"type": type_id,
		"source_instance_id": source_instance_id,
		"world_position": position,
		"created_at_msec": now,
		"expires_at_msec": now + duration_msec,
		"line_of_sight": line_of_sight,
		"confidence": clampf(confidence, 0.0, 1.0),
		"reason_code": reason_code,
	})
	while stimuli.size() > STIMULUS_LIMIT:
		stimuli.pop_front()
	record["stimuli"] = stimuli


func _prune_stimuli(record: Dictionary, now: int) -> void:
	var live: Array = []
	for value in record.get("stimuli", []):
		var stimulus := value as Dictionary
		if now <= int(stimulus.get("expires_at_msec", 0)):
			live.append(stimulus)
	record["stimuli"] = live


func _update_spatial_record(enemy: CharacterBody3D, record: Dictionary) -> void:
	record["room_id"] = str(enemy.get("room_id"))
	record["floor_index"] = int(round(-enemy.global_position.y / TOWER_GEOMETRY.FLOOR_HEIGHT_M))


func _vision_range_for_light_state(light_state: String, enemy: Node = null) -> float:
	# 三档视野都可被关卡级规则覆盖（远征01 `monster_rules.ai`）：键缺失即回退全局常量。
	match light_state:
		"sunlight":
			return float(ai_param_for(
				enemy, "vision_range_sunlight_m", MonsterVisionSystem3D.SUNLIGHT_VISION_RANGE
			))
		"artificial_light":
			return float(ai_param_for(
				enemy, "vision_range_artificial_m",
				MonsterVisionSystem3D.ARTIFICIAL_LIGHT_VISION_RANGE
			))
		_:
			return float(ai_param_for(
				enemy, "vision_range_dark_m", MonsterVisionSystem3D.DARKNESS_VISION_RANGE
			))


## 取某只怪的关卡级 AI 参数（`monster_ai`，由 `MonsterInjector` 随怪物配置下发、
## `Enemy3D.configure_from_enemy_data` 记进 `enemy_data`）。
## 缺省或未配置本段 ⇒ 回退传入的全局常量，塔楼等未配置关卡逐字不变。
static func ai_param_for(enemy: Node, key: String, fallback: Variant) -> Variant:
	if enemy == null or not is_instance_valid(enemy):
		return fallback
	var data: Variant = enemy.get("enemy_data")
	if not (data is Dictionary):
		return fallback
	var ai: Variant = (data as Dictionary).get("monster_ai", null)
	if not (ai is Dictionary):
		return fallback
	return (ai as Dictionary).get(key, fallback)


func _sound_reaches_enemy(enemy: CharacterBody3D, position: Vector3, radius: float, distance: float) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		enemy.global_position + Vector3.UP * 0.55,
		position + Vector3.UP * 0.55,
		1,
		[enemy.get_rid()]
	)
	query.collide_with_areas = false
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var hit_position := hit.get("position", enemy.global_position) as Vector3
	if hit_position.distance_to(position + Vector3.UP * 0.55) <= 0.9:
		return true
	return distance <= radius * 0.45


func _find_dark_position(enemy: CharacterBody3D, light_position: Vector3) -> Vector3:
	if enemy.has_method("find_nearby_dark_position"):
		var candidate := enemy.call("find_nearby_dark_position", 4.8, 8) as Vector3
		if candidate != Vector3.ZERO and _movement_path_clear(enemy, candidate):
			return candidate
	return _fallback_away_position(enemy, light_position)


func _fallback_away_position(enemy: CharacterBody3D, light_position: Vector3) -> Vector3:
	var away := enemy.global_position - light_position
	away.y = 0.0
	if away.length_squared() <= 0.001:
		var angle := float(enemy.get_instance_id() % 17) / 17.0 * TAU
		away = Vector3(cos(angle), 0.0, sin(angle))
	return enemy.global_position + away.normalized() * 3.2


func _room_light_search_position(enemy: CharacterBody3D, light_position: Vector3) -> Vector3:
	var toward_light := light_position - enemy.global_position
	toward_light.y = 0.0
	if toward_light.length_squared() <= 0.001:
		var angle := float(enemy.get_instance_id() % 23) / 23.0 * TAU
		toward_light = Vector3(cos(angle), 0.0, sin(angle))
	return enemy.global_position + toward_light.normalized() * minf(3.0, toward_light.length())


func _movement_path_clear(enemy: CharacterBody3D, target: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		enemy.global_position + Vector3.UP * 0.45,
		target + Vector3.UP * 0.45,
		1,
		[enemy.get_rid()]
	)
	query.collide_with_areas = false
	return enemy.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _resolve_light_owner(light: Light3D) -> Node3D:
	if not is_instance_valid(light):
		return null
	var owner_id := int(light.get_meta("gameplay_light_owner_instance_id", 0))
	var owner_node := instance_from_id(owner_id) as Node3D if owner_id > 0 else null
	if is_instance_valid(owner_node) and owner_node.is_in_group("player_3d"):
		return owner_node
	var ancestor := light.get_parent()
	while ancestor != null:
		if ancestor is Node3D and ancestor.is_in_group("player_3d"):
			return ancestor as Node3D
		ancestor = ancestor.get_parent()
	return null


func _new_record(enemy: Node3D) -> Dictionary:
	return {
		"next_update_msec": Time.get_ticks_msec() + int(enemy.get_instance_id() % UPDATE_INTERVAL_MSEC),
		"last_contact_msec": -100000,
		"last_known_target_position": enemy.global_position,
		"last_illumination_state": "darkness",
		"last_light_instance_id": 0,
		"room_light_search_until_msec": 0,
		"sound_until_msec": 0,
		"sound_stimulus_position": Vector3.ZERO,
		"sound_stimulus_kind": "none",
		"last_sound_signature": "",
		"last_sound_msec": -100000,
		"ally_alert_until_msec": 0,
		"ally_alert_position": Vector3.ZERO,
		"forced_target_instance_id": 0,
		"forced_target_until_msec": 0,
		"hunt_target_instance_id": 0,
		"hunt_until_msec": 0,
		"hunt_target_position": Vector3.ZERO,
		"selected_target_instance_id": 0,
		"selected_target_score": 0.0,
		"attack_token_target_id": 0,
		"attack_token_channel": "",
		"room_id": str(enemy.get("room_id")),
		"floor_index": int(round(-enemy.global_position.y / TOWER_GEOMETRY.FLOOR_HEIGHT_M)),
		"stimuli": [],
		"decision_sequence": 0,
		"decision": _empty_read_only_decision(),
	}


func _decision(
	awareness: String,
	target_instance_id: int,
	target_visible: bool,
	target_position: Vector3,
	stimulus_position: Vector3,
	stimulus_kind: String,
	policy: String,
	line_of_sight: bool,
	engagement := "idle",
	vision_range := MonsterVisionSystem3D.DEFAULT_VISION_RANGE,
	reason_code := "unspecified",
	threat_score := 0.0
) -> Dictionary:
	return {
		"awareness": awareness,
		"target_instance_id": target_instance_id,
		"target_visible": target_visible,
		"target_position": target_position,
		"last_known_target_position": target_position,
		"stimulus_position": stimulus_position,
		"stimulus_kind": stimulus_kind,
		"vision_range": vision_range,
		"vision_angle_degrees": MonsterVisionSystem3D.DEFAULT_VISION_ANGLE_DEGREES,
		"line_of_sight": line_of_sight,
		"light_response_policy": policy,
		"engagement": engagement,
		"reason_code": reason_code,
		"threat_score": threat_score,
		"decision_age": 0.0,
	}


func _empty_read_only_decision() -> Dictionary:
	var decision := _empty_decision()
	decision.make_read_only()
	return decision


func _empty_decision() -> Dictionary:
	return _decision(
		"unaware", 0, false, Vector3.ZERO, Vector3.ZERO, "none",
		"light_hunter", false, "idle", MonsterVisionSystem3D.DEFAULT_VISION_RANGE,
		"no_valid_stimulus", 0.0
	)


func _prune_records() -> void:
	for instance_id_value in _records.keys().duplicate():
		var enemy := instance_from_id(int(instance_id_value)) as Node
		if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			_records.erase(instance_id_value)


func _prune_token_holders(holders: Dictionary) -> void:
	for enemy_id_value in holders.keys().duplicate():
		var reference := holders[enemy_id_value] as WeakRef
		var enemy := reference.get_ref() as Node if reference != null else null
		if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			holders.erase(enemy_id_value)


func _track_update_budget(now: int) -> void:
	var tick := now / 16
	if tick != _update_tick_msec:
		_maximum_updates_in_tick = maxi(_maximum_updates_in_tick, _updates_this_tick)
		_update_tick_msec = tick
		_updates_this_tick = 0
	_updates_this_tick += 1


func _current_tick_update_count(now: int) -> int:
	return _updates_this_tick if now / 16 == _update_tick_msec else 0
