extends Node
## 一次性探针（2026-12-03）：导出关卡的宝箱点位现状。
##
## 用法：`SS_PROBE_LEVEL=expedition_03 godot --headless --path . tools/_probe_chest_spot_layout.tscn`
## 输出一行 `CHEST_SPOT_REPORT {json}`。只读，不改任何数据。
##
## 为什么需要它：点位要摆进「房间实际加载的那份 TSCN」，而远征03 的美术是按
## 复用键落在 `runtime_rooms/` 下的（文件名 = 模板_签名_空间原型指纹），
## 同一房型可能有多个文件、也可能多间房共用一个文件。手算这些名字必然出错。

const SCENES := {
	"expedition_00": preload("res://scenes/ExpeditionLevel00_3D.tscn"),
	"expedition_01": preload("res://scenes/ExpeditionLevel01_3D.tscn"),
	"expedition_03": preload("res://scenes/ExpeditionLevel03_3D.tscn"),
}


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var level_id := OS.get_environment("SS_PROBE_LEVEL")
	if level_id.is_empty():
		level_id = "expedition_01"
	var scene: PackedScene = SCENES.get(level_id)
	if scene == null:
		print("CHEST_SPOT_REPORT " + JSON.stringify({"error": "unknown level %s" % level_id}))
		get_tree().quit(2)
		return
	var tower := scene.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.force_main_story_for_test = true
	# 远征03 是随机 flow 关卡：不锁种子的话两次跑出来的房型/尺寸都不一样，
	# 拿它导出的点位会摆到另一局的文件上（已经踩过一次，白跑一轮）。
	var seed_env := OS.get_environment("SS_PROBE_SEED")
	if not seed_env.is_empty():
		tower.run_seed_override = int(seed_env)
	add_child(tower)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ids: Array = tower._room_by_id.keys()
	ids.sort()
	var rooms: Array = []
	# 按实际加载的 layout 路径分组：这份 TSCN 被哪些房间共用。
	var by_layout := {}
	for room_id in ids:
		var room := tower._room_by_id[room_id] as DungeonRoom3D
		if room == null:
			continue
		var layout := room.get_node_or_null("AuthoredLayoutArtRoot") as Node3D
		if layout == null:
			layout = room.get_node_or_null("SafeRoomArtRoot") as Node3D
		var layout_path := str(room.get_meta("static_layout_scene_path", ""))
		if layout_path.is_empty():
			layout_path = room.static_layout_scene_path
		var dims := room.get_dimensions()
		var spots: Array = []
		for spot: Dictionary in room.get_chest_spots():
			var offset: Vector2 = spot.get("offset", Vector2.ZERO)
			var point_room := Vector3(offset.x, 0.0, offset.y)
			# 朝向取「正面朝房心」。宝箱正面是 +Z，绕 Y 转 yaw 后 +Z 指向
			# `(sin yaw, 0, cos yaw)` ⇒ 要朝 `dir`，yaw = atan2(dir.x, dir.z)。
			#
			# ⛔ 别按「x 正负给 ±90」的旧写法：沿 Z 轴排布的点位（深房间）会被判成
			# 侧向朝向 —— 箱面朝墙、背对玩家。2026-12-03 在远征01 `room_03/05/09/10`
			# 已经踩过一次，重算后才发现三点里有一点差 180°。
			var dir := -Vector2(offset.x, offset.y)
			if dir.length() < 0.35:
				# 房心/近房心：没有"朝房心"方向，统一朝 -Z（朝门那侧）。
				dir = Vector2(0.0, -1.0)
			# **吸附到 90° 整数倍**：点位常被家具挤偏，纯 atan2 会给出 -7.63°、
			# -157.88° 这种斜角，箱子斜着立在房里很怪。宝箱本来就该正面朝一个正交方向。
			var yaw_room := rad_to_deg(atan2(dir.x, dir.y))
			yaw_room = roundf(yaw_room / 90.0) * 90.0
			var point_layout := point_room
			var yaw_layout := yaw_room
			if layout != null:
				var room_to_layout := layout.global_transform.affine_inverse() * room.global_transform
				point_layout = room_to_layout * point_room
				yaw_layout += rad_to_deg(room_to_layout.basis.get_euler().y)
			spots.append({
				"room_xz": [snappedf(point_room.x, 0.001), snappedf(point_room.z, 0.001)],
				"layout_xyz": [
					snappedf(point_layout.x, 0.001),
					snappedf(point_layout.y, 0.001),
					snappedf(point_layout.z, 0.001),
				],
				"yaw": snappedf(yaw_layout, 0.01),
				"authored": bool(spot.get("authored", false)),
			})
		if not layout_path.is_empty():
			by_layout[layout_path] = int(by_layout.get(layout_path, 0)) + 1
		rooms.append({
			"id": room_id,
			"type": room.room_type,
			"template": str(room.get("template_id")),
			"dims": [dims.x, dims.y],
			"peaceful": room.authored_layout_peaceful,
			"fixed_chests": room.chest_placements.size(),
			"layout": layout_path,
			"has_layout_root": layout != null,
			"spots": spots,
		})
	print("CHEST_SPOT_REPORT " + JSON.stringify({"level": level_id, "rooms": rooms, "layout_share": by_layout}))
	get_tree().quit(0)
