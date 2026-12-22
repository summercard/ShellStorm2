class_name WeaponInstance
extends RefCounted

## 持久枪械实例。运行时 WeaponAssemblyTree 只是该实例的可执行投影；
## 背包、地面、保险、交易与存档统一传递 to_item_dictionary() 的纯数据结果。

const SCHEMA_VERSION := 3
const DEFAULT_FATE_SLOT_CAPACITY := 8

static var _id_sequence: int = 0

var weapon_instance_id: String = ""
var weapon_content_id: String = ""
var assembly_id: String = ""
var rarity: String = "common"
## 掉落品质（蓝 / 紫 / 金）。与 `rarity` 是两个维度：`rarity` 是"哪把枪"，
## 这个是"这一把滚出了什么品质"。规则与倍率的唯一真源见 `WeaponDropGrade`。
## 非掉落来源（出厂枪、蓝图合成、商人）保持 `blue` = 无额外加成。
var drop_grade: String = WeaponDropGrade.GRADE_BLUE
## 弹药模块是否**绑定锁定**（掉落枪自带，不可拆卸/替换）。
##
## 与 `drop_grade` 同为实例属性、随存档走。判据由 `WeaponBulletDrop` 给，
## 锁定后所有换弹入口（装备面板 / 局内快捷装配 / 工作台）都必须拒绝，
## 不能只在 UI 上灰按钮 —— 那样任何一条调用链都能绕过去。
var bullet_module_locked: bool = false
var fate_slot_capacity: int = DEFAULT_FATE_SLOT_CAPACITY
var fate_upgrades: Array[Dictionary] = []
var fate_talent: Variant = null
var assembly_snapshot: Dictionary = {}
var current_ammo: int = -1
## 备弹（2026-12-03 新口径）：**跟枪绑定，不进背包**，单位与弹匣一致
## （单发枪 1 = 1 发；散射类 1 = 1 轮）。`-1` = 尚未水合 ⇒ 建树时按内容上限装满。
## 只在回到 99F 主基地时补满；局内没有通用弹药可捡。
var reserve_ammo: int = -1
var talent_standby_ammo := 0
var created_transaction_id: String = ""
var _base_item: Dictionary = {}


static func from_item(item: Dictionary, runtime_tree: WeaponAssemblyTree = null) -> WeaponInstance:
	if item.is_empty():
		return null
	var instance := WeaponInstance.new()
	instance._base_item = item.duplicate(true)
	var nested := item.get("weapon_instance", {}) as Dictionary
	instance.weapon_instance_id = str(item.get(
		"weapon_instance_id", nested.get("weapon_instance_id", "")
	))
	if instance.weapon_instance_id.is_empty():
		instance.weapon_instance_id = generate_instance_id()
	instance.weapon_content_id = str(item.get(
		"weapon_content_id", nested.get("weapon_content_id", item.get("id", ""))
	))
	instance.assembly_id = str(item.get(
		"assembly_id", nested.get("assembly_id", item.get("id", ""))
	))
	# ItemRegistry/BlueprintRegistry 是稳定内容 ID 与装配 ID 的唯一映射来源。
	# 兼容只保存 weapon_content_id 的旧物品，避免再次用 `weapon_*` 猜成蓝图 ID。
	var canonical_item := ItemRegistry.get_instance().get_item(instance.weapon_content_id)
	var canonical_assembly_id := str(canonical_item.get("assembly_id", ""))
	if (
		instance.assembly_id.is_empty()
		or instance.assembly_id == instance.weapon_content_id
		or not canonical_assembly_id.is_empty() and instance.assembly_id != canonical_assembly_id
	):
		instance.assembly_id = canonical_assembly_id
	instance.rarity = str(item.get("rarity", nested.get("rarity", "common")))
	var stored_grade := str(item.get("drop_grade", nested.get("drop_grade", "")))
	instance.drop_grade = WeaponDropGrade.normalize(stored_grade)
	# 显式容量已含品质加成；仅缺字段时从内容基线补齐，不能把默认蓝色当作旧品质事实。
	var base_capacity := int(canonical_item.get("fate_slot_capacity", DEFAULT_FATE_SLOT_CAPACITY))
	var missing_capacity := base_capacity
	if WeaponDropGrade.is_valid(stored_grade):
		missing_capacity += WeaponDropGrade.fate_slot_bonus(stored_grade)
	instance.fate_slot_capacity = maxi(0, int(item.get(
		"fate_slot_capacity", nested.get("fate_slot_capacity", missing_capacity)
	)))
	## 弹药绑定锁定只读不算：它是掉落时定下的事实，不能因读档路径不同而变。
	## 兼容旧存档（没有这个键）⇒ 默认 false。身份锁只描述「是不是掉落身份锁」；
	## 2026-10-19 起手动更换渠道已整体关闭，老枪即使 false 也不能手动换弹。
	instance.bullet_module_locked = bool(item.get(
		"bullet_module_locked", nested.get("bullet_module_locked", false)
	))
	var talent: Variant = item.get("fate_talent", nested.get("fate_talent"))
	instance.fate_talent = talent.duplicate(true) if talent is Dictionary or talent is Array else talent
	if talent is Dictionary and WeaponTalentTree.supports(instance.weapon_content_id):
		var normalized := WeaponTalentTree.normalize_saved(talent)
		if not normalized.is_empty():
			instance.fate_talent = normalized
	var stored_upgrades: Variant = item.get("fate_upgrades", nested.get("fate_upgrades", []))
	if stored_upgrades is Array:
		for upgrade in stored_upgrades:
			if upgrade is Dictionary:
				instance.fate_upgrades.append((upgrade as Dictionary).duplicate(true))
	# 仅校正已知继承通用8槽的豌豆旧实例；越界刻印必须连同旧容量完整保留。
	if instance.weapon_content_id == "weapon_pistol" and (
		item.has("fate_slot_capacity") or nested.has("fate_slot_capacity")
	):
		var grade_bonus := WeaponDropGrade.fate_slot_bonus(instance.drop_grade)
		var target_capacity := 4 + grade_bonus
		var max_slot_index := 0
		for upgrade in instance.fate_upgrades:
			max_slot_index = maxi(max_slot_index, int(upgrade.get("slot_index", 0)))
		if (
			instance.fate_slot_capacity == DEFAULT_FATE_SLOT_CAPACITY + grade_bonus
			and instance.fate_upgrades.size() <= target_capacity
			and max_slot_index <= target_capacity
		):
			instance.fate_slot_capacity = target_capacity
	var stored_snapshot: Variant = item.get(
		"assembly_snapshot", nested.get("assembly_snapshot", {})
	)
	if stored_snapshot is Dictionary:
		instance.assembly_snapshot = _normalize_assembly_snapshot(stored_snapshot as Dictionary)
	instance.current_ammo = int(item.get("current_ammo", nested.get("current_ammo", -1)))
	instance.reserve_ammo = int(item.get("reserve_ammo", nested.get("reserve_ammo", -1)))
	instance.talent_standby_ammo = clampi(int(item.get("talent_standby_ammo", nested.get("talent_standby_ammo", 0))), 0, 120)
	instance.created_transaction_id = str(item.get(
		"created_transaction_id", nested.get("created_transaction_id", "")
	))
	if instance.created_transaction_id.is_empty():
		instance.created_transaction_id = "create:%s" % instance.weapon_instance_id
	if runtime_tree != null and runtime_tree.get_root() != null:
		instance.capture_runtime_tree(runtime_tree)
	elif instance.assembly_snapshot.is_empty():
		var root := BlueprintRegistry.create_assembly_node(instance.assembly_id)
		if root != null:
			# 远程成品枪拥有自己的弹药模块。**优先取物品字典里写死的 `bullet_module_id`**
			# —— 掉落时由 `WeaponBulletDrop` 掷定并落盘，读档必须还原同一个弹种，
			# 不能在这里再掷一次（否则每次读档换一种弹）。缺省才回落到标准弹。
			# 近战根不伪装成零弹量枪械。
			if "melee" not in root.tags:
				var bullet_id := WeaponBulletDrop.normalize(
					str(item.get("bullet_module_id", WeaponBulletDrop.FALLBACK_BULLET))
				)
				var bullet := BlueprintRegistry.create_assembly_node(bullet_id)
				if bullet != null and not root.mount(AssemblyNode.SlotType.BULLET, bullet):
					bullet.free()
			instance.assembly_snapshot = _serialize_node(root)
			_free_assembly_subtree(root)
	return instance


static func from_runtime_tree(tree: WeaponAssemblyTree, base_item: Dictionary = {}) -> WeaponInstance:
	var item := base_item.duplicate(true)
	if item.is_empty() and tree != null and tree.get_root() != null:
		var content_id := content_id_for_root(tree.get_root())
		item = ItemRegistry.get_instance().get_item(content_id)
	return from_item(item, tree)


static func ensure_weapon_item(item: Dictionary, runtime_tree: WeaponAssemblyTree = null) -> Dictionary:
	if str(item.get("type", "")) != "weapon":
		return item.duplicate(true)
	var instance := from_item(item, runtime_tree)
	return instance.to_item_dictionary() if instance != null else item.duplicate(true)


static func generate_instance_id() -> String:
	_id_sequence += 1
	var unix_us := int(Time.get_unix_time_from_system() * 1000000.0)
	var ticks := Time.get_ticks_usec()
	return "wpn_%016x_%08x_%04x" % [unix_us, ticks & 0xFFFFFFFF, _id_sequence & 0xFFFF]


func capture_runtime_tree(tree: WeaponAssemblyTree) -> void:
	if tree == null or tree.get_root() == null:
		return
	assembly_snapshot = _serialize_node(tree.get_root())
	current_ammo = tree.current_ammo
	reserve_ammo = tree.reserve_ammo
	if weapon_content_id.is_empty():
		weapon_content_id = content_id_for_root(tree.get_root())
	if assembly_id.is_empty():
		assembly_id = assembly_id_for_root(tree.get_root())


func build_runtime_tree() -> WeaponAssemblyTree:
	var root: AssemblyNode = null
	if not assembly_snapshot.is_empty():
		root = _deserialize_node(assembly_snapshot)
	if root == null:
		root = BlueprintRegistry.create_assembly_node(assembly_id)
	if root == null:
		return null
	_hydrate_and_migrate_root(root)
	var tree := WeaponAssemblyTree.new(root)
	# 品质倍率由运行时现场乘一次（不写进快照 ⇒ 反复读档不复利）。
	tree.drop_grade = drop_grade
	tree.bullet_module_locked = bullet_module_locked
	tree.refresh_stats()
	if current_ammo >= 0:
		tree.current_ammo = clampi(current_ammo, 0, tree.magazine_size)
	# 备弹：`-1` = 旧实例/新掉落尚未水合 ⇒ 用建树时按内容装好的满额。
	# 显式值则原样恢复（局内打剩多少就剩多少，读档不得白送）。
	if reserve_ammo >= 0:
		tree.reserve_ammo = clampi(reserve_ammo, 0, tree.reserve_ammo_max)
	return tree


func load_into_runtime_tree(tree: WeaponAssemblyTree) -> bool:
	if tree == null:
		return false
	var root: AssemblyNode = null
	if not assembly_snapshot.is_empty():
		root = _deserialize_node(assembly_snapshot)
	if root == null:
		root = BlueprintRegistry.create_assembly_node(assembly_id)
	if root != null:
		_hydrate_and_migrate_root(root)
	if root == null or not tree.set_root(root):
		if root != null:
			_free_assembly_subtree(root)
		return false
	tree.drop_grade = drop_grade
	tree.bullet_module_locked = bullet_module_locked
	tree.refresh_stats()
	if current_ammo >= 0:
		tree.current_ammo = clampi(current_ammo, 0, tree.magazine_size)
	if reserve_ammo >= 0:
		tree.reserve_ammo = clampi(reserve_ammo, 0, tree.reserve_ammo_max)
		tree.ammo_changed.emit(tree.current_ammo, tree.magazine_size)
	return true


static func _free_assembly_subtree(node: AssemblyNode) -> void:
	if node == null:
		return
	for slot_type in node.slots.keys():
		var child := node.slots.get(slot_type) as AssemblyNode
		if child != null:
			node.slots[slot_type] = null
			child.parent_node = null
			_free_assembly_subtree(child)
	node.free()


func uses_fate_talents() -> bool:
	return fate_talent != null and WeaponTalentTree.supports(weapon_content_id)


func get_fate_talent() -> Dictionary:
	return fate_talent.duplicate(true) if fate_talent is Dictionary else {}


func has_free_fate_slot() -> bool:
	if uses_fate_talents():
		return WeaponTalentTree.can_add_card(get_fate_talent())
	return fate_upgrades.size() < fate_slot_capacity


func get_fate_talent_block_message() -> String:
	var state := get_fate_talent()
	if not WeaponTalentTree.is_valid(state):
		return "该枪械的成长记录需要兼容版本"
	if not WeaponTalentTree.choices(state).is_empty():
		return "请先确认当前天赋分歧"
	return "命运卡累计已达上限"


## 这把枪的备弹上限（单位与弹匣一致）。从内容枪身现算，不落盘 ——
## 和弹匣容量一样，内容改了上限就该跟着改，旧实例不得把旧上限焊死。
func get_reserve_ammo_max() -> int:
	var temp := build_runtime_tree()
	if temp == null:
		return maxi(0, reserve_ammo)
	var maximum := maxi(0, temp.reserve_ammo_max)
	temp.free()
	return maximum


## 回基地补给：备弹补满。只动备弹，不动弹匣（弹匣仍按换弹动作装填）。
func refill_reserve() -> int:
	var maximum := get_reserve_ammo_max()
	reserve_ammo = maximum
	return maximum


## 背包/快捷栏条目补给用：解析 → 补满备弹 → 写回纯数据字典。
static func refill_item_reserve(item: Dictionary) -> Dictionary:
	var result := item.duplicate(true)
	if str(item.get("type", "")) != "weapon":
		return result
	var instance := from_item(item)
	if instance == null:
		return result
	instance.refill_reserve()
	return instance.to_item_dictionary()


func next_fate_slot_index() -> int:
	return fate_upgrades.size() + 1


func append_fate_upgrade(card: FateCard, transaction_id: String = "") -> Dictionary:
	if card == null:
		return {"success": false, "reason": "命运卡无效"}
	var has_talent := uses_fate_talents()
	var next_talent := WeaponTalentTree.add_card(get_fate_talent()) if has_talent else {}
	if (has_talent and next_talent.is_empty()) or (not has_talent and not has_free_fate_slot()):
		return {"success": false, "reason": get_fate_talent_block_message() if has_talent else "枪械命运槽已满"}
	var stable_id := card.get_stable_card_id()
	if stable_id.is_empty():
		return {"success": false, "reason": "命运卡缺少稳定ID"}
	var record: Dictionary = {
		"slot_index": next_fate_slot_index(),
		"stable_card_id": stable_id,
		"tarot_name": card.card_name,
		"orientation": "REVERSED" if card.is_reversed() else "UPRIGHT",
		"orientation_roll": card.orientation_roll,
		"effect_version": 3 if stable_id in ["fate_gun_on_gun", "fate_bullet_carry_gun", "fate_armor_pierce"] else 2,
		"effect_params_snapshot": card.effect.duplicate(true),
		"applied_transaction_id": transaction_id if not transaction_id.is_empty()
			else "fate:%s:%02d" % [weapon_instance_id, next_fate_slot_index()],
	}
	if has_talent:
		fate_talent = next_talent
	fate_upgrades.append(record)
	return {"success": true, "record": record.duplicate(true)}


func to_item_dictionary() -> Dictionary:
	var item := _base_item.duplicate(true)
	var stored_assembly_snapshot := _normalize_assembly_snapshot(assembly_snapshot)
	item["type"] = "weapon"
	item["stack_max"] = 1
	item["weapon_instance_id"] = weapon_instance_id
	item["weapon_content_id"] = weapon_content_id
	item["assembly_id"] = assembly_id
	item["rarity"] = rarity
	item["drop_grade"] = drop_grade
	item["bullet_module_locked"] = bullet_module_locked
	item["fate_slot_capacity"] = fate_slot_capacity
	item["fate_upgrades"] = fate_upgrades.duplicate(true)
	item["assembly_snapshot"] = stored_assembly_snapshot.duplicate(true)
	item["current_ammo"] = current_ammo
	item["reserve_ammo"] = reserve_ammo
	item["created_transaction_id"] = created_transaction_id
	item["weapon_instance"] = {
		"schema_version": SCHEMA_VERSION,
		"weapon_instance_id": weapon_instance_id,
		"weapon_content_id": weapon_content_id,
		"assembly_id": assembly_id,
		"rarity": rarity,
		"drop_grade": drop_grade,
		"bullet_module_locked": bullet_module_locked,
		"fate_slot_capacity": fate_slot_capacity,
		"fate_upgrades": fate_upgrades.duplicate(true),
		"assembly_snapshot": stored_assembly_snapshot.duplicate(true),
		"current_ammo": current_ammo,
		"reserve_ammo": reserve_ammo,
		"created_transaction_id": created_transaction_id,
	}
	if fate_talent != null:
		var payload: Variant = fate_talent.duplicate(true) if fate_talent is Dictionary or fate_talent is Array else fate_talent
		item["fate_talent"] = payload
		if talent_standby_ammo > 0:
			item["talent_standby_ammo"] = talent_standby_ammo
			item["weapon_instance"]["talent_standby_ammo"] = talent_standby_ammo
		else:
			item.erase("talent_standby_ammo")
		item["weapon_instance"]["fate_talent"] = payload
	return item


func get_presentation_snapshot(tree: WeaponAssemblyTree = null, owner_location: String = "") -> Dictionary:
	var stats := {}
	var attachment_layout: Array[Dictionary] = []
	# 弹药槽不在 `PUBLIC_ATTACHMENT_SLOTS` 里（它不是「配件」），所以单独出一条
	# `bullet_module`。装备面板靠它显示当前装的子弹模块 —— 少这一条，玩家换了弹
	# 在界面上完全看不出来。
	var bullet_module: Dictionary = {}
	if tree != null and tree.get_root() != null:
		stats = tree.get_computed_stats()
		attachment_layout = _build_attachment_layout(tree.get_root())
		bullet_module = _bullet_module_entry(tree.get_root())
	else:
		var temp_tree := build_runtime_tree()
		if temp_tree != null:
			stats = temp_tree.get_computed_stats()
			attachment_layout = _build_attachment_layout(temp_tree.get_root())
			bullet_module = _bullet_module_entry(temp_tree.get_root())
			temp_tree.free()
	return {
		"weapon_instance_id": weapon_instance_id,
		"instance_suffix": weapon_instance_id.right(6).to_upper(),
		"weapon_content_id": weapon_content_id,
		"assembly_id": assembly_id,
		"display_name": str(_base_item.get("name", weapon_content_id)),
		"rarity": rarity,
		"drop_grade": drop_grade,
		"drop_grade_display": WeaponDropGrade.display_name(drop_grade),
		"drop_grade_color": WeaponDropGrade.color(drop_grade),
		"grade_damage_multiplier": WeaponDropGrade.damage_multiplier(drop_grade),
		"bullet_module_locked": bullet_module_locked,
		"owner_location": owner_location,
		"fate_slot_capacity": fate_slot_capacity,
		"fate_slot_used": fate_upgrades.size(),
		"fate_upgrades": fate_upgrades.duplicate(true),
		"attachment_slots": _attachment_layout_to_dictionary(attachment_layout),
		"attachment_layout": attachment_layout,
		"bullet_module": bullet_module,
		"fate_talent_enabled": uses_fate_talents(),
		"fate_talent_block_message": get_fate_talent_block_message() if uses_fate_talents() and not has_free_fate_slot() else "",
		"fate_talent": get_fate_talent(),
		"computed_stats": stats.duplicate(true),
		"current_ammo": current_ammo,
		"reserve_ammo": reserve_ammo,
	}


static func content_id_for_root(root: AssemblyNode) -> String:
	return BlueprintRegistry.get_item_id_for_assembly_node(root)


static func assembly_id_for_root(root: AssemblyNode) -> String:
	var content_id := content_id_for_root(root)
	if content_id.is_empty():
		return ""
	return str(ItemRegistry.get_instance().get_item(content_id).get("assembly_id", ""))


static func _serialize_node(node: AssemblyNode) -> Dictionary:
	if node == null:
		return {}
	var slot_data: Dictionary = {}
	for slot_type in node.slots.keys():
		var child := node.slots.get(slot_type) as AssemblyNode
		if child != null:
			slot_data[str(int(slot_type))] = _serialize_node(child)
	return {
		"node_type": int(node.node_type),
		"node_name": node.node_name,
		"tags": node.tags.duplicate(),
		"base_stats": node.base_stats.duplicate(true),
		"slots": slot_data,
	}


static func _normalize_assembly_snapshot(snapshot: Dictionary) -> Dictionary:
	# 空快照表示“尚未生成运行时装配”，必须保持为空。旧实现会把 `{}`
	# 扩成 `{"slots": {}}`，使 from_item() 误以为已有有效快照并跳过
	# BlueprintRegistry 构建，最终反序列化出 GunBody_Unknown。
	if snapshot.is_empty():
		return {}
	var normalized := snapshot.duplicate(true)
	var stored_slots: Variant = snapshot.get("slots", {})
	if not stored_slots is Dictionary:
		return normalized
	var normalized_slots: Dictionary = {}
	for raw_slot_key in (stored_slots as Dictionary).keys():
		var child: Variant = (stored_slots as Dictionary).get(raw_slot_key)
		normalized_slots[str(raw_slot_key)] = (
			_normalize_assembly_snapshot(child as Dictionary)
			if child is Dictionary
			else child
		)
	normalized["slots"] = normalized_slots
	return normalized


static func _deserialize_node(data: Dictionary) -> AssemblyNode:
	if data.is_empty():
		return null
	var node_type := int(data.get("node_type", AssemblyNode.NodeType.GUN_BODY))
	var node := AssemblyNode.new(node_type, str(data.get("node_name", "")))
	for tag in data.get("tags", []):
		node.tags.append(str(tag))
	var stats: Variant = data.get("base_stats", {})
	if stats is Dictionary:
		node.set_base_stats((stats as Dictionary).duplicate(true))
	var slots: Variant = data.get("slots", {})
	if slots is Dictionary:
		for raw_slot in (slots as Dictionary).keys():
			var child_data: Variant = (slots as Dictionary).get(raw_slot, {})
			if not child_data is Dictionary:
				continue
			var child := _deserialize_node(child_data as Dictionary)
			if child != null and not node.mount(int(str(raw_slot)), child):
				child.free()
	return node


static func _hydrate_and_migrate_root(root: AssemblyNode) -> void:
	if root == null:
		return
	BlueprintRegistry.apply_runtime_contract(root)
	# 旧枪实例会持久化整份枪身数值。只识别已发布过的默认射速/弹速组合，
	# 不重建整枪，也不覆盖手调配装、命运倍率、挂载和剩余弹药。
	if root.node_type == AssemblyNode.NodeType.GUN_BODY and root.node_name == "GunBody_Pistol":
		var stats := root.get_base_stats()
		var old_pair := Vector2(
			float(stats.get("fire_rate", 0.0)),
			float(stats.get("bullet_speed", 0.0)) * BlueprintRegistry.BULLET_SPEED_BASE_MPS
		)
		# 2026-12-21：当前已发布的 (5,15) 加入已知默认组合；命中这些组合时，
		# 连同默认弹匣 32→30 与对应备弹 192→180 一起迁。手调射速/弹速、
		# 非默认弹匣/备弹及挂件、命运倍率、剩余弹量不动。
		for previous in [Vector2(20, 60), Vector2(10, 30), Vector2(4.6, 15), Vector2(5, 15)]:
			if old_pair.is_equal_approx(previous):
				stats["fire_rate"] = BlueprintRegistry.PISTOL_FIRE_RATE
				stats["bullet_speed"] = BlueprintRegistry.PISTOL_BULLET_SPEED_MPS / BlueprintRegistry.BULLET_SPEED_BASE_MPS
				if int(stats.get("magazine_size", 0)) == 32:
					stats["magazine_size"] = BlueprintRegistry.PISTOL_MAGAZINE_SIZE
				if int(stats.get("reserve_ammo", 0)) == 192:
					stats["reserve_ammo"] = BlueprintRegistry.PISTOL_RESERVE_AMMO
				root.set_base_stats(stats)
				break
	# v1 把枪托/瞄具/战术/特性配件都塞在 MOUNT。v2 按声明槽位搬迁，
	# 只动普通 Attachment，绝不碰命运系统的递归枪身挂载。
	var legacy := root.slots.get(AssemblyNode.SlotType.MOUNT) as AssemblyNode
	if legacy == null or legacy.node_type != AssemblyNode.NodeType.ATTACHMENT:
		return
	var declared_slot := legacy.get_attachment_slot_type()
	if declared_slot < 0 or root.slots.get(declared_slot) != null:
		return
	root.unmount(AssemblyNode.SlotType.MOUNT)
	if not root.mount(declared_slot, legacy):
		root.mount(AssemblyNode.SlotType.MOUNT, legacy)


static func _build_attachment_layout(root: AssemblyNode) -> Array[Dictionary]:
	var layout: Array[Dictionary] = []
	if root == null:
		return layout
	for slot_type in AssemblyNode.PUBLIC_ATTACHMENT_SLOTS:
		var child := root.slots.get(slot_type) as AssemblyNode
		layout.append({
			"slot_type": slot_type,
			"slot_key": AssemblyNode.get_attachment_slot_key(slot_type),
			"display_name": AssemblyNode.get_attachment_slot_display_name(slot_type),
			"supported": root.supports_attachment_slot(slot_type),
			"installed_item_id": BlueprintRegistry.get_item_id_for_assembly_node(child),
			"installed_node_name": child.node_name if child != null else "",
		})
	return layout


## 弹药槽内容（不是配件，单独一条给装备面板 / HUD 用）。
static func _bullet_module_entry(root: AssemblyNode) -> Dictionary:
	if root == null:
		return {}
	var child := root.slots.get(AssemblyNode.SlotType.BULLET) as AssemblyNode
	if child == null:
		return {}
	var item := BlueprintRegistry.get_item_for_assembly_node(child)
	return {
		"item_id": BlueprintRegistry.get_item_id_for_assembly_node(child),
		"node_name": child.node_name,
		"display_name": str(item.get("name", "")),
	}


static func _attachment_layout_to_dictionary(layout: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {}
	for entry in layout:
		result[str(entry.get("slot_key", ""))] = str(entry.get("installed_item_id", ""))
	return result


static func _extract_attachment_slots(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var slots: Variant = snapshot.get("slots", {})
	if not slots is Dictionary:
		return result
	for raw_slot in (slots as Dictionary).keys():
		var child: Variant = (slots as Dictionary).get(raw_slot, {})
		if child is Dictionary:
			result[AssemblyNode.SlotType.keys()[int(str(raw_slot))]] = str(
				(child as Dictionary).get("node_name", "")
			)
	return result
