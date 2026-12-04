extends RefCounted
## 房间宝箱点位服务（2026-12-02 改造；原「清房掉落」2026-11-06）。
##
## 只回答一个问题：**这一间房的三处点位里，刷不刷箱、刷在第几处**。
## 不建节点、不碰钱包、不碰奖励发放 —— 落地面（`RewardSink`）与宝箱实例都留在
## `Dungeon3D` / `DungeonRoom3D`。
##
## 2026-12-02 业主口径：普通宝箱**不再由清怪完成条件触发**，所有关卡一致；
## 每个房间布 3 处点位，掷一次只有两种结果 —— 三处之一刷 1 只箱（`spot_index` 0..2），
## 或三处都不刷。Boss 保底高级箱不受影响，仍挂在首领阵亡上（`room_kind == "boss"`）。
##
## 掷骰口径：`ratio = hash(run_seed|room_id|用途)` 的稳定哈希，**不用运行时 RNG**。
## 同 seed 同房间恒得同一个结果 ⇒ 读档、流送卸载重建、重进房间都不会让
## 「这间房刷不刷箱 / 刷在哪个点」发生改变。运行时 RNG 会让同一间房读档前后换结果，
## 那种不可复现的掉落无法验收，也无法解释给玩家。
##
## 已退役：清房物品补给（旧 `fallback_pool`）。清房不再产生任何地面掉落，
## 否则 67% 的房间会变成「清完送药送弹」，等于把宝箱换成了另一条固定收益。
##
## 本服务不认识任何关卡 ID：配置由关卡计划的 `clear_drops` 段下发，
## 未配置 ⇒ `is_configured() == false`；不生成关卡专用刷箱规则。

const SCHEMA := "shellstorm2.battle.clear_drops"
## 宝箱品质档（与 `TreasureChest3D.QUALITY_COLORS` 同序）。只用于「最低品质」过滤，
## 不认识的字串不会让掷骰崩掉，只会被当成「没有下限」。
const QUALITY_ORDER: Array[String] = ["common", "uncommon", "rare", "epic"]

var _configured := false
var _chest_chance := 0.0
## 每个房间布置的刷箱点位数。默认 3（业主 2026-12-02）；配置可改，
## 但 `DungeonRoom3D.get_chest_spot_offsets()` 必须至少有这么多处可用点位，
## 否则实际落点会退回房心。
var _spot_count := 3
var _boss_chest_count := 0
var _boss_min_quality := ""
## 清房后自动弹命运卡三选一购买页的开关（2026-12-02 恢复）。
## 1.0 = 每间战斗房清完必弹一次；0.0 = 不弹。仍走稳定哈希，
## 同 seed 同房结果恒定，读档不会「这间本来不弹，读档后弹了」。
var _clear_fate_offer_chance := 1.0
var _chest: Dictionary = {}
var _room_overrides: Dictionary = {}
## 关卡保底段 `room_guarantees`（2026-11-09）。
##
## 每条的语义：在 `candidate_rooms` 里**按本局种子稳定随机挑一间**，那一间的宝箱
## 额外必掉 `items`（可含一把从 `weapon_choices` 里随机挑的枪，品质写 `weapon_grade`）。
## 「随机一间」用稳定哈希而不是运行时 RNG：同一局读档/流送重建后，宝箱还落在那间房。
var _room_guarantees: Array = []


## 配置整段 `clear_drops`。返回 `{ok, errors}`，与其余关卡段配置同形 ——
## 配置失败**不清空旧配置**以外的任何状态，调用方只需看 `ok` 决定是否报错。
func configure(config: Dictionary) -> Dictionary:
	_configured = false
	_chest_chance = 0.0
	_spot_count = 3
	_clear_fate_offer_chance = 1.0
	_boss_chest_count = 0
	_boss_min_quality = ""
	_chest = {}
	_room_overrides = {}
	_room_guarantees = []
	if config.is_empty():
		return {"ok": true, "errors": []}
	var errors: Array[String] = []
	if str(config.get("schema", "")) != SCHEMA:
		errors.append("clear_drops.schema 不符：%s" % str(config.get("schema", "")))
	var content := config.get("content_room", {}) as Dictionary
	_chest_chance = clampf(float(content.get("chest_chance", 0.0)), 0.0, 1.0)
	_spot_count = clampi(int(content.get("spot_count", 3)), 1, 8)
	_clear_fate_offer_chance = clampf(float(content.get("fate_offer_chance", 1.0)), 0.0, 1.0)
	var boss := config.get("boss", {}) as Dictionary
	_boss_chest_count = maxi(0, int(boss.get("chest_count", 0)))
	_boss_min_quality = str(boss.get("min_quality", ""))
	_chest = (config.get("chest", {}) as Dictionary).duplicate(true)
	if _chest.is_empty():
		errors.append("clear_drops.chest 段缺失：宝箱无处取参数")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	_room_overrides = _parse_room_overrides(config.get("room_overrides", {}), errors)
	_room_guarantees = _parse_room_guarantees(config.get("room_guarantees", []), errors)
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	_configured = true
	return {"ok": true, "errors": []}


func _parse_room_overrides(raw: Variant, errors: Array[String]) -> Dictionary:
	if raw == null:
		return {}
	if not raw is Dictionary:
		errors.append("clear_drops.room_overrides 必须是对象")
		return {}
	var out: Dictionary = {}
	for room_key in (raw as Dictionary).keys():
		var room_id := str(room_key)
		if room_id.is_empty():
			errors.append("clear_drops.room_overrides 含空房间 ID")
			continue
		var override := (raw as Dictionary)[room_key] as Dictionary
		if override.is_empty():
			continue
		var parsed := override.duplicate(true)
		if parsed.has("grants"):
			parsed["grants"] = ItemRegistry.without_retired_items(parsed["grants"])
		var additional := parsed.get("additional_weapon", {}) as Dictionary
		if ItemRegistry.is_retired_item_id(str(additional.get("weapon_id", ""))):
			parsed.erase("additional_weapon")
		if parsed.has("mimic_chance"):
			parsed["mimic_chance"] = clampf(float(parsed["mimic_chance"]), 0.0, 1.0)
		if parsed.has("fate_card_chance"):
			parsed["fate_card_chance"] = clampf(float(parsed["fate_card_chance"]), 0.0, 1.0)
		# 单房点位概率覆盖：用于保底房（如远征01 首枪必须落地的那间）。
		# 不写就跟随 `content_room.chest_chance`。
		if parsed.has("chest_chance"):
			parsed["chest_chance"] = clampf(float(parsed["chest_chance"]), 0.0, 1.0)
		if parsed.has("fate_offer_chance"):
			parsed["fate_offer_chance"] = clampf(float(parsed["fate_offer_chance"]), 0.0, 1.0)
		out[room_id] = parsed
	return out


## 保底段校验。**只挡结构性错误**（没房号 / 没条目），不挡「条目写了不存在的房号」——
## 那属于关卡数据与房间表的漂移，由关卡专项门禁去抓，这里静默不命中即可。
func _parse_room_guarantees(raw: Variant, errors: Array[String]) -> Array:
	if raw == null:
		return []
	if not raw is Array:
		errors.append("clear_drops.room_guarantees 必须是数组")
		return []
	var out: Array = []
	for index in range((raw as Array).size()):
		var entry := (raw as Array)[index] as Dictionary
		if entry.is_empty():
			continue
		var rooms := entry.get("candidate_rooms", []) as Array
		if rooms.is_empty():
			errors.append("clear_drops.room_guarantees[%d].candidate_rooms 为空" % index)
			continue
		var items := entry.get("items", []) as Array
		var choices := entry.get("weapon_choices", []) as Array
		if items.is_empty() and choices.is_empty():
			errors.append("clear_drops.room_guarantees[%d] 既没有 items 也没有 weapon_choices" % index)
			continue
		var parsed := entry.duplicate(true)
		parsed["items"] = ItemRegistry.without_retired_items(parsed.get("items", []))
		parsed["weapon_choices"] = choices.filter(func(value): return not ItemRegistry.is_retired_item_id(str(value)))
		if parsed["items"].is_empty() and parsed["weapon_choices"].is_empty():
			continue
		parsed["id"] = str(entry.get("id", "guarantee_%d" % index))
		out.append(parsed)
	return out


func is_configured() -> bool:
	return _configured


## 本关点位的单房出箱概率（HUD / 探针的可读真源，避免它们各写一套概率判断）。
func chest_chance() -> float:
	return _chest_chance


## 本关每个房间布置的刷箱点位数。
func spot_count() -> int:
	return _spot_count


## 本关单房清完后自动弹命运卡购买页的概率（1.0 = 必弹）。
func clear_fate_offer_chance() -> float:
	return _clear_fate_offer_chance


## 掷一次房间宝箱点位。`room_kind`：`content`（普通房点位）/ `boss`（首领阵亡保底）。
##
## 新计划生成时调用并冻结完整结果；恢复旧计划不调用它补发覆盖奖励。
## 返回 `{kind, chest?, spot_index?, clear_fate_offer?, grants, additional_weapon, room_override?, roll, chance, room_id}`：
##   · `kind == "spot_chest"` —— `chest` 可直接喂 `TreasureChest3D.configure()`，
##     `spot_index` 指向房间三处点位之一（0..spot_count-1）；
##   · `kind == "chest"`     —— 旧计划/首领保底箱，落点由调用方给（Boss 无点位）；
##   · `kind == "none"`      —— 三处都不刷；grants 与 additional_weapon 仍独立消费。
##
## `clear_fate_offer` 与出箱**互相独立**：它只决定清完这间是否自动弹命运卡购买页。
## 配置未生效 / 房号为空的返回值是**空字典**，调用方必须据此直接返回。
func roll_room_drop(room_id: String, room_kind: String, run_seed: int) -> Dictionary:
	if not _configured or room_id.is_empty():
		return {}
	if room_kind == "boss":
		return _roll_boss_drop(room_id, run_seed)
	var override := room_override_for_room(room_id)
	var chest_chance := clampf(float(override.get("chest_chance", _chest_chance)), 0.0, 1.0)
	var spot_count := clampi(int(override.get("spot_count", _spot_count)), 1, 8)
	var fate_chance := clampf(float(override.get("fate_offer_chance", _clear_fate_offer_chance)), 0.0, 1.0)
	var roll := _stable_ratio("%d|%s|spot_chest" % [run_seed, room_id])
	var clear_fate_offer := _stable_ratio("%d|%s|clear_fate_offer" % [run_seed, room_id]) < fate_chance
	var base := {
		"grants": (override.get("grants", []) as Array).duplicate(true),
		"additional_weapon": (override.get("additional_weapon", {}) as Dictionary).duplicate(true),
		"room_override": override.duplicate(true),
		"roll": roll,
		"chance": chest_chance,
		"spot_count": spot_count,
		"clear_fate_offer": clear_fate_offer,
		"room_id": room_id,
	}
	if roll >= chest_chance:
		base["kind"] = "none"
		return base
	# 点位用**独立盐**掷：换掉出箱概率不会连带改变「刷在左/中/右哪一处」，
	# 两个变量的调参因此互不牵连。
	var spot_index := clampi(
		int(_stable_ratio("%d|%s|spot_pick" % [run_seed, room_id]) * float(spot_count)),
		0,
		spot_count - 1
	)
	base["kind"] = "spot_chest"
	base["chest"] = _build_chest(room_id, run_seed, "", override)
	base["spot_index"] = spot_index
	return base


func _roll_boss_drop(room_id: String, run_seed: int) -> Dictionary:
	if _boss_chest_count <= 0:
		return {"kind": "none", "grants": [], "additional_weapon": {}, "roll": 1.0, "chance": 1.0, "room_id": room_id}
	return {
		"kind": "chest",
		"chest": _build_chest(room_id, run_seed, _boss_min_quality, {}, "advanced"),
		"grants": [],
		"additional_weapon": {},
		"room_override": {},
		"roll": 1.0,
		"chance": 1.0,
		"room_id": room_id,
	}


## 供新计划生成阶段读取房间覆盖；调用方须冻结返回结果，旧局恢复不得补查最新配置。
func room_override_for_room(room_id: String) -> Dictionary:
	return (_room_overrides.get(room_id, {}) as Dictionary).duplicate(true)


## 宝箱配置。`chest_id` 与房号绑定 ⇒ 同一间房无论重建多少次都是同一只箱子，
## 房间账（`treasure_chests`）才不会因为 id 漂移而认不出「这只开过了」。
func _build_chest(room_id: String, run_seed: int, min_quality: String, override: Dictionary = {}, tier_override: String = "") -> Dictionary:
	var weights := (_chest.get("quality_weights", {}) as Dictionary)
	var quality := _roll_quality(weights, "%d|%s|chest_quality" % [run_seed, room_id], min_quality)
	# Boss 显式指定高级奖励档，不受普通箱配置或品质下限影响。
	var chest_tier := tier_override if not tier_override.is_empty() else str(_chest.get("chest_tier", "normal"))
	if chest_tier != "advanced":
		chest_tier = "normal"
	var mimic_cfg := (_chest.get("mimic", {}) as Dictionary).duplicate(true)
	if override.has("mimic_chance"):
		mimic_cfg["chance"] = float(override.get("mimic_chance", 0.0))
	var mimic_chance := clampf(float(mimic_cfg.get("chance", 0.0)), 0.0, 1.0)
	var mimic_salt := "%d|%s|chest_mimic" % [run_seed, room_id]
	var out := {
		"id": "drop_%s" % room_id,
		"quality": quality,
		"chest_tier": chest_tier,
		"reward_pool_id": str(_chest.get("reward_pool_id", "loot_floor_1_2")),
		"drop_count": maxi(1, int(_chest.get("drop_count", 1))),
		"mimic": _stable_ratio(mimic_salt) < mimic_chance,
		"mimic_monster_kind": str(mimic_cfg.get("monster_kind", "egt_mimic")),
		"source_room_id": room_id,
		# 2026-12-02 起宝箱**不掉命运卡**（业主口径）。保留字段是为了留一条可配置的恢复口：
		# 关卡若显式写 `room_overrides.<room>.fate_card_chance` 仍会生效，
		# 但默认必须是 0 —— 默认掉卡会让「清房自动弹购买页」与箱内凭据重复开两次窗口。
		"fate_card_chance": clampf(float(override.get("fate_card_chance", 0.0)), 0.0, 1.0),
		"fate_common_offer": bool(override.get("fate_common_offer", false)),
	}
	# 关卡保底条目：只有「本局被抽中的那间房」才拿到，其余房间为空数组。
	var guaranteed := guaranteed_items_for_room(room_id, run_seed)
	if not guaranteed.is_empty():
		out["guaranteed_items"] = guaranteed
	return out


## 本房在这一局应当额外必掉什么（空数组 = 没有保底）。
##
## 「从候选房里随机挑一间」和「从 `weapon_choices` 里随机挑一把」都用**稳定哈希**，
## 与 `roll_room_drop` 同一套口径 ⇒ 同 seed 同房恒得同一结果，读档不换内容。
func guaranteed_items_for_room(room_id: String, run_seed: int) -> Array:
	if room_id.is_empty() or _room_guarantees.is_empty():
		return []
	var out: Array = []
	for entry_value in _room_guarantees:
		var entry := entry_value as Dictionary
		var rooms := entry.get("candidate_rooms", []) as Array
		if rooms.is_empty():
			continue
		var picked_room := _pick_from(rooms, "%d|%s|guarantee_room" % [run_seed, str(entry.get("id", ""))])
		if picked_room != room_id:
			continue
		var choices := entry.get("weapon_choices", []) as Array
		if not choices.is_empty():
			var gun_id := _pick_from(choices, "%d|%s|guarantee_weapon" % [run_seed, str(entry.get("id", ""))])
			var grade := str(entry.get("weapon_grade", ""))
			var weapon_entry := {
				"item_id": gun_id,
				"count": maxi(1, int(entry.get("weapon_count", 1))),
				"grade": grade,
				"guarantee_id": str(entry.get("id", "")),
			}
			if entry.has("bullet_module_id"):
				weapon_entry["bullet_module_id"] = str(entry.get("bullet_module_id", ""))
			out.append(weapon_entry)
		for item_value in entry.get("items", []):
			var item := item_value as Dictionary
			var item_id := str(item.get("item_id", ""))
			if item_id.is_empty():
				continue
			out.append({
				"item_id": item_id,
				"count": maxi(1, int(item.get("count", 1))),
				"guarantee_id": str(entry.get("id", "")),
			})
	return out


## 从数组里按稳定哈希挑一个（返回元素本身的字符串化值）。
func _pick_from(options: Array, salt: String) -> String:
	var index := int(_stable_ratio(salt) * float(options.size()))
	index = clampi(index, 0, maxi(0, options.size() - 1))
	return str(options[index])


## 按权重掷品质。`min_quality` 非空时先按 `QUALITY_ORDER` 把低于下限的档整段剔除，
## 再在剩余档里归一 —— 这样 Boss 箱不会掷出一只「比清房箱还差」的宝箱。
## 剔除后为空则退回全表（宁可给出东西，也不让 Boss 掉一只不存在品质的箱子）。
func _roll_quality(weights: Dictionary, salt: String, min_quality: String) -> String:
	if weights.is_empty():
		return "common"
	var floor_index := QUALITY_ORDER.find(min_quality) if not min_quality.is_empty() else -1
	var entries: Array = []
	var total := 0.0
	for quality_value in weights.keys():
		var quality := str(quality_value)
		var weight := maxf(0.0, float(weights[quality_value]))
		if weight <= 0.0:
			continue
		var index := QUALITY_ORDER.find(quality)
		if floor_index >= 0 and index >= 0 and index < floor_index:
			continue
		entries.append({"quality": quality, "weight": weight})
		total += weight
	if entries.is_empty() or total <= 0.0:
		if floor_index < 0:
			return "common"
		return _roll_quality(weights, salt, "")
	# 稳定排序：权重降序、同权重按名字 —— 与 `FloorPlanGenerator._chest_quality_for_salt`
	# 同一个口径，两处掷同一份权重时必须给出同一个答案。
	entries.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if is_equal_approx(float(a["weight"]), float(b["weight"])):
				return str(a["quality"]) < str(b["quality"])
			return float(a["weight"]) > float(b["weight"])
	)
	var roll := _stable_ratio(salt) * total
	var accumulated := 0.0
	for entry_value in entries:
		var entry := entry_value as Dictionary
		accumulated += float(entry["weight"])
		if roll < accumulated:
			return str(entry["quality"])
	return str((entries.back() as Dictionary)["quality"])


## 稳定哈希 → [0,1)。用 `absi(hash())` 而不是 `randf()`：Godot 的 `hash()` 对同一字符串
## 在同一构建里恒定，足以支撑「同 seed 同房同结果」，且不消耗主随机流。
static func _stable_ratio(salt: String) -> float:
	return float(absi(hash(salt)) % 1000003) / 1000003.0
