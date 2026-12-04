extends Node
## 快速探针：只跑 `Block00MasterOfficeLayout3D` 的翻译层（不建整关、不碰节点树）。
##
## 用途：业主每次改区块00 的一件墙，都要能在一秒内看见「四房实例清单变成什么样」，
## 不用等整关 10 分钟冷启动。整关装配仍由 `verify_block00_floor98_assembly` 负责。
##
## 跑法：godot --headless --path . --scene res://tools/_probe_block00_instances.tscn

const CENTERS := {
	"lobby": Vector2(27.5, 2.5),
	"corridor": Vector2(17.5, 5.0),
	"meeting_room": Vector2(-5.0, 2.5),
	"master_office": Vector2(-32.5, 5.0),
}
const ROLE_LABEL := {
	"corner_l": "L",
	"solid_wall": "W",
	"door_wall": "D",
	"floor_tile": ".",
}


func _ready() -> void:
	var manifest := Block00MasterOfficeLayout3D.load_manifest()
	var errors := Block00MasterOfficeLayout3D.validate_manifest(manifest)
	print("MANIFEST_ERRORS=%s" % str(errors))
	var totals: Dictionary = {}
	for room_id_value in CENTERS.keys():
		var room_id := str(room_id_value)
		var center := CENTERS[room_id] as Vector2
		var instances := Block00MasterOfficeLayout3D.room_shell_instances(manifest, room_id, center)
		var counts: Dictionary = {}
		print("\n=== %s  total=%d" % [room_id, instances.size()])
		for value in instances:
			var instance := value as Dictionary
			var role := str(instance["slot_role"])
			counts[role] = int(counts.get(role, 0)) + 1
			if role == "floor_tile":
				continue
			var local := instance["position"] as Vector3
			print("   %-4s %-30s local=(%6.1f,%6.1f) world=(%6.1f,%6.1f) rot=%6.1f" % [
				str(ROLE_LABEL.get(role, "?")), str(instance["name"]),
				local.x, local.z, center.x + local.x, center.y + local.z,
				float(instance["rotation_y_deg"]),
			])
		print("   counts=%s" % str(counts))
		for role in counts.keys():
			totals[role] = int(totals.get(role, 0)) + int(counts[role])
	print("\nTOTALS=%s" % str(totals))
	print("DROPPED_LOBBY=%s" % str(Block00MasterOfficeLayout3D.dropped_corner_ids("lobby")))
	print("PROBE_DONE")
	get_tree().quit(0)
