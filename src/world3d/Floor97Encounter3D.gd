class_name Floor97Encounter3D
extends RefCounted
## 97F 手作附楼的固定敌群与普通宝箱。
const CORRIDOR_ID := "floor_97_annex_corridor"
const WEST_ID := "floor_97_annex_office_west"
const EAST_ID := "floor_97_annex_office_east"
const VESTIBULE_ID := "floor_97_annex_vestibule"
const CHEST_ID := "floor_97_annex_office_east_chest"

# 5 × 40 m 的手作主廊：只覆盖这里的感知与接战记忆，不改其它房间。
const CORRIDOR_AI := {
	"vision_range_dark_m": 16.0,
	"vision_range_artificial_m": 20.0,
	"vision_range_sunlight_m": 21.0,
	"proximity_awareness_m": 6.0,
	"engage_distance_m": 22.0,
	"pursuit_range_m": 42.0,
	"pursuit_memory_sec": 20.0,
	"ally_combat_radius_m": 5.0,
}

const ZONES := {
	"Vestibule": {"id": VESTIBULE_ID, "type": "STAIR_LOBBY", "role": "stair_entry"},
	"Corridor": {"id": CORRIDOR_ID},
	"OfficeWest": {"id": WEST_ID},
	"OfficeEast": {"id": EAST_ID},
}


static func room_specs(floor: Node3D, floor_index: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for zone: String in ZONES:
		var mark := floor.get_node_or_null("Footprints/" + zone) as Marker3D
		if mark == null:
			push_error("[Floor97Encounter3D] 缺少附楼足迹：" + zone)
			return []
		var dimensions: Vector2 = mark.get_meta("size_xz_m", Vector2.ZERO)
		var spec: Dictionary = ZONES[zone].duplicate()
		spec.merge({"transform": mark.global_transform, "dimensions": dimensions, "floor_index": floor_index})
		match zone:
			"Corridor":
				spec["spawn_placements"] = _hall_placements(dimensions)
			"OfficeWest":
				spec["spawn_placements"] = [{"box": "box_prologue_heavy_pair", "center_m": [0.0, 0.0]}]
			"OfficeEast":
				spec["spawn_placements"] = _east_placements(dimensions)
				spec["chest_placements"] = [{"id": CHEST_ID, "offset": [0.0, 0.0],
					"quality": "common", "chest_tier": "normal", "reward_pool_id": "loot_floor_1_2",
					"drop_count": 2, "mimic": false}]
		if spec.has("spawn_placements"):
			spec["encounter"] = {"spawn_mode": "preplaced", "exact_roster": true, "activate_on_entry": true}
			if zone == "Corridor":
				spec["encounter"]["monster_ai"] = CORRIDOR_AI.duplicate(true)
		result.append(spec)
	return result


## 走廊从南向北进场；留开南端前室的门洞和西办公室门槛，三列分六排。
static func _hall_placements(dimensions: Vector2) -> Array:
	var placements: Array = []
	var lateral := dimensions.x * 0.23
	var row_spacing := dimensions.y * 0.085
	for row in 6:
		var z := dimensions.y * 0.38 - row * row_spacing
		for x: float in [-lateral, 0.0, lateral]:
			# 西办公室门框旁的西列点单独往内错开，避开门框与同排中列。
			var point := Vector2(x, z + (1.35 if x == 0.0 else 0.0))
			if row == 2 and x < 0.0:
				point += Vector2(0.4, -0.3)
			placements.append({"box": "box_prologue_zombie_trio", "center_m": [point.x, point.y],
				"size_m": [0.4, 0.4], "spawn_overrides": [{"type": "melee_chaser", "count": 1}]})
	placements.append({"box": "box_prologue_shooter_pair", "center_m": [0.0, -6.0], "size_m": [3.7, 4.2]})
	return placements


## 东办公室四边各三只，门口与中心留空；普通箱仍走房间的原有放置和奖励链。
static func _east_placements(dimensions: Vector2) -> Array:
	var placements: Array = []
	var radius := dimensions * 0.33
	for point: Vector2 in [Vector2(radius.x, 0.0), Vector2(-radius.x, 2.0),
		Vector2(0.0, radius.y), Vector2(0.0, -radius.y)]:
		placements.append({"box": "box_prologue_bomber_quad", "center_m": [point.x, point.y],
			"size_m": [2.0, 6.0] if point.x != 0.0 else [6.0, 2.0],
			"spawn_overrides": [{"type": "exploder", "count": 3}]})
	return placements
