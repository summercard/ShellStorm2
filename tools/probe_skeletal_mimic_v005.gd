extends SceneTree

const CLIPS := {
	"land": 0.4, "open": 0.966667, "mimic_transform": 1.4, "mimic_idle": 1.8,
	"mimic_walk": 1.0, "mimic_shoot_lr": 1.2, "mimic_pounce": 0.55,
	"mimic_swallow": 0.3, "mimic_chew": 0.8, "mimic_spit": 0.516667,
	"mimic_recover": 0.35, "mimic_hit": 0.433333, "mimic_death": 1.25,
}

func _init() -> void:
	var path := "res://assets/art/items_weapons/props/reward_chests/components/prp_reward_chest_normal_visual_top3d.glb"
	var packed := load(path) as PackedScene
	if packed == null:
		printerr("SKELETAL_MIMIC_LOAD_FAIL")
		quit(1)
		return
	var root := packed.instantiate() as Node
	var players := root.find_children("*", "AnimationPlayer", true, false)
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	var failures: Array[String] = []
	if players.size() != 1:
		failures.append("AnimationPlayer count=%d" % players.size())
	if skeletons.size() != 1:
		failures.append("Skeleton3D count=%d" % skeletons.size())
	var player := players[0] as AnimationPlayer if players.size() == 1 else null
	var skeleton := skeletons[0] as Skeleton3D if skeletons.size() == 1 else null
	if skeleton != null:
		if skeleton.get_bone_count() != 23:
			failures.append("bone_count=%d" % skeleton.get_bone_count())
		for node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.skin == null or mesh.get_parent() != skeleton:
				failures.append("mesh_without_skin=%s" % mesh.name)
	if player != null:
		var names := Array(player.get_animation_list())
		for clip: String in CLIPS:
			if not player.has_animation(clip):
				failures.append("missing_clip=%s" % clip)
				continue
			var actual := player.get_animation(clip).length
			if absf(actual - float(CLIPS[clip])) > 0.035:
				failures.append("clip_length=%s actual=%.6f expected=%.6f" % [clip, actual, float(CLIPS[clip])])
			print("CLIP %s %.6f" % [clip, actual])
		print("ANIMATION_NAMES ", names)
	print("SKELETON count=%d skin_meshes=%d failures=%d" % [skeleton.get_bone_count() if skeleton != null else 0, root.find_children("*", "MeshInstance3D", true, false).size(), failures.size()])
	root.free()
	if failures.is_empty():
		print("SKELETAL_MIMIC_V005_GODOT_OK")
		quit(0)
	else:
		for failure in failures:
			printerr("  ", failure)
		print("SKELETAL_MIMIC_V005_GODOT_FAIL")
		quit(1)
