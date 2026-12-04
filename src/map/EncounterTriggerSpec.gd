class_name EncounterTriggerSpec
extends RefCounted
## `encounter.trigger` 的形状归一化：允许**单个对象**或**对象数组**。
##
## 为什么要支持数组（2026-12-04 业主 floor_00 批注）：
## room_03 与 room_04 都是双入口房间，两个方向需要一个**位置不同**的触发区。
## room_04 的两处相距 28 m（U 形两臂各一段），用一个盒盖住就等于「进房即触发」，
## 那是改设计而不是实现设计。单值 schema 表达不了，只能加数组。
##
## ⚠ 所有读 `trigger` 的代码**必须**先过 `normalize()`。
## 直接写 `encounter.get("trigger", {}) as Dictionary`，遇到数组会静默得到空字典
## ⇒ 触发区消失、房间永不接敌、且不报错（最坏那种失败）。
## `scripts/verify_encounter_trigger_multi.gd` 有一条断言盯着这个退化。

## 把 `encounter.trigger` 规范成 `Array[Dictionary]`（元素是**引用**，不复制）。
## 空值 / 空对象 / 非字典元素一律剔除，得到空数组。
static func normalize(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for item in value:
			if item is Dictionary and not (item as Dictionary).is_empty():
				out.append(item)
	elif value is Dictionary and not (value as Dictionary).is_empty():
		out.append(value)
	return out


static func is_empty(value: Variant) -> bool:
	return normalize(value).is_empty()


## 单个触发区可选的「入口门」覆盖。
##
## 多个触发区各自对应一个入口时（room_03/04 两个门），`opposite_entry`
## 的反半区必须按**命中的那个区**的入口算，而不是按 encounter 级的单一值。
## 留空则回退到 `encounter.spawn_origin_port_id`（door_entries 回退到命中的门）。
static func origin_port_id(entry: Dictionary) -> String:
	return str(entry.get("origin_port_id", ""))


## 声明了 `origin_port_id` 的触发区 id 列表（去重、保序）。校验器用它查端口是否存在。
static func declared_origin_port_ids(value: Variant) -> Array:
	var ids: Array = []
	for entry: Dictionary in normalize(value):
		var port_id := origin_port_id(entry)
		if not port_id.is_empty() and not ids.has(port_id):
			ids.append(port_id)
	return ids
