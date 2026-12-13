class_name MapFateTriggers
extends Node

# MapFateTriggers.gd — 地图环境命运触发器
# 监听游戏事件（击杀/开箱/进入房间），触发阈值后应用命运效果
# 接入 FateCardEngine 的效果执行能力，但不修改武器树

## 信号
signal trigger_activated(trigger_type: String, threshold: int, fate_card_id: String, effect_preview: String)
signal counter_updated(trigger_type: String, current: int, threshold: int)

## 触发器类型
enum TriggerType {
	KILL_COUNT,       # 累计击杀N个敌人
	OPEN_CHEST,       # 累计开启N个容器
	ENTER_ROOM,       # 累计进入N个房间
	CURRENCY_SUM,     # 累计拾取N次货币
	ELITE_KILL,       # 击杀精英怪
	TIME_SURVIVAL,    # 局内存活时间（秒）
}

## 一个触发器配置
class TriggerConfig:
	var trigger_type: TriggerType
	var threshold: int          # 触发阈值
	var fate_card_id: String    # 触发的命运卡片ID
	var cooldown: float = 30.0  # 冷却时间（秒）
	var once_per_run: bool = true  # 是否每局只触发一次
	var enabled: bool = true

## 状态
var _triggers: Array[TriggerConfig] = []
var _counters: Dictionary = {}     # trigger_type → current count
var _last_trigger_time: Dictionary = {}  # trigger_type → last trigger timestamp
var _triggered_this_run: Dictionary = {}  # trigger_type → bool (for once_per_run)
var _fate_card_bridge: Node = null
var _run_runtime: Node = null
var _connected: bool = false

## 默认触发器配置
##
## 会改战斗的命运 **不再由本环境自动层白送**（主人 2026-10-08 裁定，A 方案）。
## 塔罗三选一 / 占卜屋 / 工作台才是「敌增援 / 房间诅咒 / 亡者祝福」唯一真源：
## 玩家抽到对应牌（星币·王牌 fate_reinforce 等）后由 FateCardEngine 落地，
## 与「抽没抽到」严格一致。此前本表把这三条按环境事件自动点燃，
## 表现为「卡没抽却每局白送」，并让远征 room_01 恒多刷一波（设计 1 波 + 命运 1 波）。
## 已下线（保留此注释以追溯）：
##   · fate_reinforce  —— KILL_COUNT ≥3 / 冷却 15s / 可重复（房间恒多一波的直接来源）
##   · fate_curse_map  —— ENTER_ROOM ≥7 / 冷却 45s
##   · fate_bless_dead —— ELITE_KILL ≥1 / 冷却 30s
## 愚者也必须先抽到角色牌，击杀信号只转发角色规则。
## 普通容器只记录开启统计；命运卡专用掉落物的主动交互才可创建购卡 offer。
## 因此这里不配置任何 OPEN_CHEST 自动触发器，避免按 5/10 次白送世界卡。
const DEFAULT_TRIGGERS: Array[Dictionary] = []

func _ready() -> void:
	_initialize_triggers()
	_connect_signals()
	_reset_counters()

## 初始化触发器配置
func _initialize_triggers() -> void:
	for cfg_dict in DEFAULT_TRIGGERS:
		var cfg := TriggerConfig.new()
		cfg.trigger_type = cfg_dict["trigger_type"]
		cfg.threshold = cfg_dict["threshold"]
		cfg.fate_card_id = cfg_dict["fate_card_id"]
		cfg.cooldown = cfg_dict.get("cooldown", 30.0)
		cfg.once_per_run = cfg_dict.get("once_per_run", true)
		cfg.enabled = true
		_triggers.append(cfg)

## 连接到当前 3D 局内运行时信号。
func _connect_signals() -> void:
	# 延迟连接，等场景树完全加载；只接受祖先运行时，禁止跨场景全树串线。
	await get_tree().process_frame
	_bind_runtime(_resolve_ancestor_runtime())

func _resolve_ancestor_runtime() -> Node:
	var node := get_parent()
	while node != null:
		if node.has_signal("kill_recorded") and node.has_signal("room_entered") and node.has_method("spawn_character_fate_pickups"):
			return node
		node = node.get_parent()
	return null

func _bind_runtime(runtime: Node) -> void:
	if _run_runtime == runtime and _connected:
		return
	_unbind_runtime()
	_run_runtime = runtime
	if _run_runtime == null:
		print("[MapFateTriggers] 警告：未找到祖先 3D 局内运行时，触发器仅被动计数")
		return
	if not _run_runtime.kill_recorded.is_connected(_on_kill_recorded):
		_run_runtime.kill_recorded.connect(_on_kill_recorded)
	if _run_runtime.has_signal("room_cleared") and not _run_runtime.room_cleared.is_connected(_on_room_cleared):
		_run_runtime.room_cleared.connect(_on_room_cleared)
	if not _run_runtime.room_entered.is_connected(_on_room_entered):
		_run_runtime.room_entered.connect(_on_room_entered)
	_connected = true
	if OS.is_stdout_verbose():
		print("[MapFateTriggers] 已连接到祖先 3D 局内运行时")

func _unbind_runtime() -> void:
	if is_instance_valid(_run_runtime):
		if _run_runtime.has_signal("kill_recorded") and _run_runtime.kill_recorded.is_connected(_on_kill_recorded):
			_run_runtime.kill_recorded.disconnect(_on_kill_recorded)
		if _run_runtime.has_signal("room_cleared") and _run_runtime.room_cleared.is_connected(_on_room_cleared):
			_run_runtime.room_cleared.disconnect(_on_room_cleared)
		if _run_runtime.has_signal("room_entered") and _run_runtime.room_entered.is_connected(_on_room_entered):
			_run_runtime.room_entered.disconnect(_on_room_entered)
	_run_runtime = null
	_connected = false

func _exit_tree() -> void:
	_unbind_runtime()

## 重置计数器
func _reset_counters() -> void:
	_counters.clear()
	_last_trigger_time.clear()
	_triggered_this_run.clear()
	for t in TriggerType:
		var key: int = int(t)
		_counters[key] = 0
		_last_trigger_time[key] = -999.0
		_triggered_this_run[key] = false

## ========== 事件处理 ==========

func _on_kill_recorded() -> void:
	var player: Node = null
	if is_instance_valid(_run_runtime):
		var candidate: Variant = _run_runtime.get("player")
		if candidate is Node and is_instance_valid(candidate):
			player = candidate as Node
	if player != null and player.has_method("on_fate_kill_recorded"):
		var rewards: Array = player.call("on_fate_kill_recorded")
		if is_instance_valid(_run_runtime) and _run_runtime.has_method("spawn_character_fate_pickups"):
			for reward: Dictionary in rewards:
				# 每条请求单独确认，宿主以 request_id 做幂等；失败不从角色账抹掉。
				_run_runtime.call("spawn_character_fate_pickups", [reward])
	_increment_counter(TriggerType.KILL_COUNT)
	var enemy_data = null
	if _run_runtime != null and _run_runtime.has_method("get_last_killed_enemy"):
		enemy_data = _run_runtime.get("last_killed_enemy_data")
	if enemy_data != null and enemy_data.get("is_elite", false):
		_increment_counter(TriggerType.ELITE_KILL)

func _on_room_cleared(room_data) -> void:
	pass  # 房间清理不触发，当前只计数进入

func _on_room_entered(room_data) -> void:
	_increment_counter(TriggerType.ENTER_ROOM)

## 外部调用：3D 容器开启时调用。
func on_container_opened(container_type: String = "crate") -> void:
	_increment_counter(TriggerType.OPEN_CHEST)

## 外部调用：货币拾取时调用
func on_currency_collected(amount: int) -> void:
	_increment_counter(TriggerType.CURRENCY_SUM)

## 外部调用：重置（每局开始）
func reset_for_new_run() -> void:
	_reset_counters()
	_connect_signals()

## ========== 核心逻辑 ==========

func _increment_counter(trigger_type: TriggerType) -> void:
	var key: int = int(trigger_type)
	_counters[key] = _counters.get(key, 0) + 1
	var current: int = _counters[key]
	counter_updated.emit(TriggerType.keys()[trigger_type], current, 0)
	_check_triggers(trigger_type, current)

func _check_triggers(trigger_type: TriggerType, current: int) -> void:
	# 普通容器只记统计；不得因阈值创建 offer、扣钱或应用任何命运卡。
	if trigger_type == TriggerType.OPEN_CHEST:
		return
	for cfg: TriggerConfig in _triggers:
		if cfg.trigger_type != trigger_type:
			continue
		if not cfg.enabled:
			continue
		if current < cfg.threshold:
			counter_updated.emit(TriggerType.keys()[trigger_type], current, cfg.threshold)
			_counters[int(cfg.trigger_type)] = current  # 记录进度，供下次累加
			continue
		
		# 检查 once_per_run
		var key: int = int(cfg.trigger_type)
		if cfg.once_per_run and _triggered_this_run.get(key, false):
			continue
		
		# 检查冷却
		var now: float = Time.get_ticks_msec() / 1000.0
		var last_time: float = _last_trigger_time.get(key, -999.0)
		if now - last_time < cfg.cooldown:
			continue
		
		# 触发！
		_triggered_this_run[key] = true
		_last_trigger_time[key] = now
		_fire_trigger(cfg, current)

func _fire_trigger(cfg: TriggerConfig, current: int) -> void:
	var preview: String = _get_effect_preview(cfg.fate_card_id)
	trigger_activated.emit(
		TriggerType.keys()[cfg.trigger_type],
		cfg.threshold,
		cfg.fate_card_id,
		preview
	)
	# 通过 FateCardGameBridge 执行实际命运卡片效果（修改武器树 / 触发房间逻辑）
	var bridge: Node = _get_fate_card_bridge()
	if bridge != null and bridge.has_method("apply_fate_card_from_trigger"):
		var result: Dictionary = bridge.apply_fate_card_from_trigger(cfg.fate_card_id)
		if result.get("success", false):
			print("[MapFateTriggers] 命运效果已应用 → %s: %s" % [cfg.fate_card_id, result.get("message", "")])
		else:
			print("[MapFateTriggers] 命运效果应用失败 → %s: %s" % [cfg.fate_card_id, result.get("message", "")])
	print("[MapFateTriggers] 触发 %s ×%d → %s (%s)" % [
		TriggerType.keys()[cfg.trigger_type],
		cfg.threshold,
		cfg.fate_card_id,
		preview
	])

## 根据 fate_card_id 返回效果预览文字
func _get_effect_preview(fate_card_id: String) -> String:
	var previews: Dictionary = {
		"fate_reinforce": "敌增援触发！波次外额外刷怪",
		"fate_mark_enemy": "命运标记！击杀第10敌获得随机卡片",
		"fate_lucky_chest": "幸运发现！下一个箱子品质提升",
		"fate_extra_loot": "额外抽取！开箱仍落一件并优先保留更优结果",
		"fate_curse_map": "诅咒降临！本房间怪物伤害+15%",
		"fate_bless_dead": "亡者祝福！HP<30%后获得30秒伤害加成",
	}
	return previews.get(fate_card_id, "命运效果: %s" % fate_card_id)

func _get_fate_card_bridge() -> Node:
	# 延迟获取（首次调用时场景树已就绪）
	if _fate_card_bridge == null:
		_fate_card_bridge = get_tree().get_first_node_in_group("fate_cards")
		if _fate_card_bridge == null:
			_fate_card_bridge = get_node_or_null("/root/Main/FateCardGameBridge")
		if _fate_card_bridge == null:
			_fate_card_bridge = get_node_or_null("/root/FateCardGameBridge")
	return _fate_card_bridge
