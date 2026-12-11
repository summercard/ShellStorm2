extends Node

const PLAYER_SCENE: PackedScene = preload("res://scenes/Player3D.tscn")
const ENEMY_SCENE: PackedScene = preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")

var _hits: Array[Dictionary] = []


func _ready() -> void:
	var failures: Array[String] = []
	AudioManager.reset_feedback_debug()
	var pool := get_tree().get_first_node_in_group("vfx_pool_3d") as VfxPool3D
	if pool == null:
		_finish(["Global VfxPool3D is unavailable"])
		return
	pool.clear_all()
	var player := PLAYER_SCENE.instantiate() as Player3D
	add_child(player)
	await get_tree().process_frame
	player.set_physics_process(false)
	var locomotion_machine := player.get("_state_machine") as StateMachine
	locomotion_machine.stop()
	locomotion_machine.start("idle")
	player.aim_direction = Vector3.FORWARD
	player.combat_enabled = true
	player.melee_hit_resolved.connect(func(result: Dictionary): _hits.append(result.duplicate(true)))
	var item := ItemRegistry.get_instance().get_item("weapon_greatblade")
	if not bool(player.equip_weapon_item_to_slot(item, 0).get("success", false)):
		failures.append("Cannot equip greatblade for melee feedback verification")
	var enemy_left := _make_enemy(Vector3(-0.55, 0.0, -1.95))
	var enemy_right := _make_enemy(Vector3(0.55, 0.0, -1.95))
	await get_tree().physics_frame

	player.request_melee_attack()
	_tick_until_ready(player)
	var melee_snapshot := player.melee_combat.get_snapshot()
	var feedback := melee_snapshot.get("feedback", {}) as Dictionary
	var audio := AudioManager.get_feedback_debug_snapshot().get("request_counts", {}) as Dictionary
	if _hits.size() != 2:
		failures.append("One wide melee attack did not resolve exactly two target hits")
	if int(feedback.get("swing_count", 0)) != 1 or int(feedback.get("impact_target_count", 0)) != 2:
		failures.append("Melee feedback snapshot does not separate one swing from two target impacts")
	if pool.active_count(VfxPool3D.FX01_BLADE_SWEEP) != 1 or pool.active_count(VfxPool3D.FX01_MELEE_IMPACT) != 2:
		failures.append("Parameterized combat VFX kit did not emit one slash and two melee impacts")
	if int(audio.get("melee_swing", 0)) != 1 or int(audio.get("melee_impact", 0)) != 1:
		failures.append("Multi-target melee audio is not layered as one swing plus one contact event")
	for event_name in ["melee_swing", "melee_impact"]:
		var path := str(AudioManager.SFX.get(event_name, ""))
		if path.is_empty() or not path.ends_with("_v003.ogg") or not FileAccess.file_exists(path):
			failures.append("Melee runtime audio event is missing its versioned OGG: %s" % event_name)
		elif not load(path) is AudioStreamOggVorbis:
			failures.append("Natural melee recording cannot decode as OGG: %s" % event_name)
	if pool.find_children("*", "CollisionObject3D", true, false).size() != 0:
		failures.append("Melee feedback VFX introduced gameplay collision")
	# 「几何能读出来」的判据按当前资产形态给：近战两件都是库包装（FX01-04 挥砍 / FX01-05 命中），
	# 几何由 LibraryVfxAdapter3D 在运行时生成成 GPUParticles3D 与该适配器自建的 MultiMeshInstance3D，
	# **不含**手写 MeshInstance3D —— 原来的「MeshInstance3D ≥ 10」是按已退役的程序几何件算的，
	# 对库件恒为 2，属判据失效而非资产退化。这里改数「真正的绘制节点」。
	# `GeometryInstance3D` 在 Godot 4 里同时覆盖 MeshInstance3D / MultiMeshInstance3D / GPUParticles3D，
	# 所以数它一个就等于「所有能画东西的节点」，不会重复计数。
	var draw_nodes := pool.find_children("*", "GeometryInstance3D", true, false).size()
	print("MELEE_FEEDBACK_DRAW_NODES %d" % draw_nodes)
	# 实测 14（挥砍 1 件 + 命中 2 件，各含多枚粒子/网格绘制节点）。取 9：任一件丢失会跌破。
	if draw_nodes < 9:
		failures.append("Melee feedback VFX does not build readable slash/impact geometry (draw=%d)" % draw_nodes)

	enemy_left.queue_free()
	enemy_right.queue_free()
	await get_tree().process_frame
	player.request_melee_attack()
	_tick_until_ready(player)
	var miss_audio := AudioManager.get_feedback_debug_snapshot().get("request_counts", {}) as Dictionary
	if int(miss_audio.get("melee_swing", 0)) != 2 or int(miss_audio.get("melee_impact", 0)) != 1:
		failures.append("A missed swing does not keep air audio while suppressing contact audio")

	if failures.is_empty():
		print("3D_MELEE_FEEDBACK_FLOW_OK: pooled slash/impact VFX, multi-target audio dedupe, miss feedback, versioned OGG and collision isolation pass")
		get_tree().quit(0)
		return
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


func _finish(failures: Array[String]) -> void:
	for failure in failures:
		push_error(failure)
	get_tree().quit(1)


func _make_enemy(spawn_position: Vector3) -> Enemy3D:
	var enemy := ENEMY_SCENE.instantiate() as Enemy3D
	enemy.enemy_kind = "melee_chaser"
	enemy.position = spawn_position
	add_child(enemy)
	enemy.set_runtime_active(false, true)
	return enemy


func _tick_until_ready(player: Player3D) -> void:
	for _frame in range(180):
		player.melee_combat.physics_update(0.02)
		if str(player.melee_combat.get_snapshot().get("phase", "")) == "ready":
			return
