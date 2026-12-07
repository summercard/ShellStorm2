extends Node
## 单独用生成器算一张 97F 的计划，再跑一遍 `Floor97Encounter3D.apply`。
##
## 为什么要绕过塔楼：`DEEPEST_PLANNED_FLOOR = 98` 让塔楼根本不规划 97F，
## `generate_through_floor_for_test(97)` 会返回 false、快照为空。
## 但 97F 的拓扑规则、盒子散点规则都是现成的，直接调生成器就能拿到
## 「如果这层打开会长成什么样」，用来画设计示意页。
##
## 参数逐值抄自 `TowerDescent3D._regenerate_floor_plans_for_current_seed()`：
##   sequence_index = 99 - 97 = 2；physical_floor_index = 3；
##   stair_side = "east" if sequence_index % 2 == 1 else "west" ⇒ west。
##
## 输出：C:/tmp/ss2_floor97_synthetic.json

const OUTPUT_PATH := "C:/tmp/ss2_floor97_synthetic.json"
const RUN_SEED := 990199


func _ready() -> void:
	var report := {"seed": RUN_SEED, "variants": []}
	for value in [97, 96, 95]:
		var displayed_floor := int(value)
		var sequence_index := 99 - displayed_floor
		var physical_floor_index := sequence_index + 1
		var stair_side := "east" if sequence_index % 2 == 1 else "west"
		var plan: Dictionary = FloorPlanGenerator.generate({
			"run_seed": RUN_SEED,
			"floor_number": displayed_floor,
			"floor_index": physical_floor_index,
			"sequence_index": sequence_index,
			"entry_side": stair_side,
			"boss_floor": displayed_floor % 5 == 0,
		})
		var injected := Floor97Encounter3D.apply(plan, displayed_floor)
		report["variants"].append({
			"floor_number": displayed_floor,
			"sequence_index": sequence_index,
			"entry_side": stair_side,
			"valid": bool(plan.get("valid", false)),
			"layout_id": str(plan.get("layout_id", "")),
			"main_path_keys": plan.get("main_path_keys", []),
			"applied": injected.get("floor97_encounter_applied", []),
			"rooms": _dump_rooms(plan),
			"rooms_after": _dump_rooms(injected),
		})
	var file := FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  ", true))
		file.close()
		print("WROTE=%s" % OUTPUT_PATH)
	get_tree().quit(0)


func _dump_rooms(plan: Dictionary) -> Array:
	var out: Array = []
	for value in plan.get("rooms", []) as Array:
		var spec := value as Dictionary
		var record := {
			"key": str(spec.get("key", "")),
			"id": str(spec.get("id", "")),
			"role": str(spec.get("role", "")),
			"parent_key": str(spec.get("parent_key", "")),
			"position": _vec2(spec.get("position", Vector2.ZERO)),
			"dimensions": _vec2(spec.get("dimensions", Vector2.ZERO)),
		}
		if spec.has("spawn_placements"):
			record["spawn_placements"] = spec["spawn_placements"]
		out.append(record)
	return out


func _vec2(value: Variant) -> Array:
	if value is Vector2:
		var v := value as Vector2
		return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]
	return value
