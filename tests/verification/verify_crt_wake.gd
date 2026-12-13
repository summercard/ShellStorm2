extends Node3D

const ENEMY := preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d_v001.tscn")
const KINDS := ["crt_lasher", "crt_shooter", "crt_orb", "interferer_a", "interferer_b", "interferer_c"]
const SINGLE_SCREEN := ["crt_lasher", "crt_shooter"]
const FORMAL_BONES := {"crt_lasher": 32, "crt_shooter": 32, "crt_orb": 23, "interferer_a": 73, "interferer_b": 73, "interferer_c": 73}
# Production LOD0 geometry: count the actual imported surfaces rather than the source manifest.
const LIVE_TRIANGLE_LIMIT_EXCLUSIVE := 2000
const PAIR_TRIANGLE_LIMIT_EXCLUSIVE := 1000
const FORMAL_TRIANGLES := {"crt_lasher": 998, "crt_shooter": 998, "crt_orb": 1648, "interferer_a": 1832, "interferer_b": 1832, "interferer_c": 1832}
const CRT_ART := "res://assets/art/enemies/normal_enemy_3d/"
const PAIR_BREAK_GLTF := CRT_ART + "crt_lasher/components/enm_crt_lasher_death.glb"
const ORB_BREAK_GLTF := CRT_ART + "crt_orb/components/enm_crt_orb_death.glb"
const PAIR_BREAK_SCENE := "res://assets/art/vfx/combat_3d/vfx_crt_lasher_break_root_top3d.tscn"
const ORB_BREAK_SCENE := "res://assets/art/vfx/combat_3d/vfx_crt_orb_break_root_top3d.tscn"
const MULTI_SIGNAL := "res://assets/shaders/crt_multiscreen_signal.gdshader"
const MULTI_INDICATOR := "res://assets/shaders/crt_multiscreen_indicator.gdshader"
const CrtPresentation := preload("res://src/enemy3d/CrtSkeletalPresentation.gd")
const FORMAL_CLIPS := [&"crt_off", &"crt_boot", &"crt_idle", &"crt_move", &"crt_attack", &"crt_hurt", &"crt_death", &"crt_death_unpowered"]
var player: WakeTarget
var current_room := "crt_probe"
var failures: Array[String] = []
var checks := 0

class WakeTarget extends Node3D:
	var current_hp := 1000

	func take_damage(amount: int, _from_dash: bool, _direction: Vector3) -> void:
		current_hp -= amount

func _ready() -> void:
	call_deferred("_verify")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func is_crt_room_player(room_id: String, target: Node3D) -> bool:
	return room_id == current_room and target == player and player.current_hp > 0

func spawn(kind: String, id: String) -> Enemy3D:
	var cfg := MonsterInjector.new().generate_box_enemy(kind, 1, 1)
	check(str(cfg.get("enemy_type", "")) == kind, "%s explicit kind" % kind)
	cfg["persistent_id"] = id
	var unit := ENEMY.instantiate() as Enemy3D
	unit.room_id = "crt_probe"
	unit.stage_configure_after_ready()
	add_child(unit)
	unit.configure_from_enemy_data(cfg)
	unit.set_physics_process(false)
	return unit

func phase(unit: Enemy3D) -> String:
	return str(unit.get_state_snapshot().get("crt_power_phase", ""))

func _formal_skeleton(unit: Enemy3D) -> Skeleton3D:
	var model := unit.avatar.get("_crt_visual") as Node3D
	if model == null:
		return null
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	return skeletons[0] as Skeleton3D if not skeletons.is_empty() else null


func _verify_formal_asset(unit: Enemy3D, kind: String) -> void:
	var model := unit.avatar.get("_crt_visual") as Node3D
	var anim := unit.avatar.get("_crt_animation") as AnimationPlayer
	var folder := "interferer" if kind.begins_with("interferer_") else kind
	var path := CRT_ART + "%s/components/enm_%s_wake.glb" % [folder, kind]
	check(model != null and model.scene_file_path == path and anim != null, "%s configured Enemy3D consumes its stable wake GLB" % kind)
	if model == null or anim == null:
		return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	var skeleton := _formal_skeleton(unit)
	var root := skeleton.find_bone("Root") if skeleton != null else -1
	check(skeletons.size() == 1 and skeleton.get_bone_count() == FORMAL_BONES[kind] and root >= 0 and skeleton.get_bone_parent(root) == -1,
		"%s has one live %d-bone rig with a gameplay-independent Root" % [kind, FORMAL_BONES[kind]])
	if skeleton == null:
		return
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	check(not meshes.is_empty() and (kind in SINGLE_SCREEN or meshes.size() == 3), "%s keeps the formal live meshes" % kind)
	var triangles := 0
	var valid_topology := not meshes.is_empty()
	for mesh: MeshInstance3D in meshes:
		check(mesh.mesh != null and mesh.skin != null and mesh.skin.get_bind_count() > 0 and mesh.get_node_or_null(mesh.skeleton) == skeleton
			and mesh.mesh.get_blend_shape_count() == 0, "%s/%s has an actual bound Skin and no morphs" % [kind, mesh.name])
		var geometry := mesh.mesh as ArrayMesh
		if geometry == null:
			valid_topology = false
			continue
		for surface in geometry.get_surface_count():
			var format := geometry.surface_get_format(surface)
			check(bool(format & Mesh.ARRAY_FORMAT_BONES) and bool(format & Mesh.ARRAY_FORMAT_WEIGHTS), "%s/%s/%d contains weights and joint indices" % [kind, mesh.name, surface])
			var arrays := geometry.surface_get_arrays(surface)
			var vertex_count: int = arrays[Mesh.ARRAY_VERTEX].size()
			var index_count := 0 if arrays[Mesh.ARRAY_INDEX] == null else (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
			var corners := index_count if index_count > 0 else vertex_count
			valid_topology = valid_topology and geometry.surface_get_primitive_type(surface) == Mesh.PRIMITIVE_TRIANGLES and corners > 0 and corners % 3 == 0
			triangles += floori(corners / 3.0)
	var limit := PAIR_TRIANGLE_LIMIT_EXCLUSIVE if kind in SINGLE_SCREEN else LIVE_TRIANGLE_LIMIT_EXCLUSIVE
	check(valid_topology and triangles < limit and triangles == FORMAL_TRIANGLES[kind],
		"%s LOD0 triangle contract: actual=%d expected=%d (limit < %d)" % [kind, triangles, FORMAL_TRIANGLES[kind], limit])
	var authored := Array(anim.get_animation_list())
	authored.erase("RESET")
	check(authored.size() == FORMAL_CLIPS.size(), "%s has eight authored body clips excluding RESET: %s" % [kind, authored])
	var root_rest := skeleton.get_bone_rest(root) if root >= 0 else Transform3D.IDENTITY
	var off_sample := anim.current_animation_position
	for clip: StringName in FORMAL_CLIPS:
		check(anim.has_animation(clip), "%s has %s" % [kind, clip])
		if not anim.has_animation(clip):
			continue
		var animation := anim.get_animation(clip)
		check(_has_only_joint_motion(anim.get_node(anim.root_node), skeleton, animation), "%s %s uses bone tracks, not node or morph animation" % [kind, clip])
		var fixed_root := root >= 0
		anim.play(clip)
		anim.advance(0.0)
		for fraction: float in [0.0, 0.23, 0.51, 0.77, 1.0]:
			anim.seek(animation.length * fraction, true, true)
			fixed_root = fixed_root and root_rest.is_equal_approx(skeleton.get_bone_pose(root))
		check(fixed_root, "%s %s leaves Root at rest" % [kind, clip])
	anim.play(&"crt_off")
	anim.advance(0.0)
	anim.seek(off_sample, true, true)


func _has_only_joint_motion(animation_root: Node, skeleton: Skeleton3D, animation: Animation) -> bool:
	var bones_tracked := 0
	for tr in animation.get_track_count():
		var path := animation.track_get_path(tr)
		var animated := animation_root.get_node_or_null(NodePath(path.get_concatenated_names()))
		if animation.track_get_type(tr) not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D] \
				or animated != skeleton or path.get_subname_count() != 1 or skeleton.find_bone(path.get_subname(0)) < 0 \
				or animation.track_get_key_count(tr) == 0:
			return false
		if path.get_subname(0) != &"Root":
			bones_tracked += 1
	return bones_tracked > 0


func _verify_contract_rejects_legacy_assets() -> void:
	var scene := load(CRT_ART + "crt_orb/components/enm_crt_orb_wake.glb") as PackedScene
	var model := scene.instantiate() as Node3D if scene != null else null
	check(model != null, "negative controls use a copy of the formal Orb")
	if model == null:
		return
	var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var mesh := model.find_child("*_Eye", true, false) as MeshInstance3D
	if skeleton == null:
		var rigs := model.find_children("*", "Skeleton3D", true, false)
		if not rigs.is_empty():
			skeleton = rigs[0] as Skeleton3D
	if anim == null or skeleton == null or mesh == null or not anim.has_animation(&"crt_move"):
		check(false, "negative control's source has no functional Orb rig")
		model.free()
		return
	var animation_root := anim.get_node(anim.root_node)
	var injected := anim.get_animation(&"crt_move").duplicate() as Animation
	var track := injected.add_track(Animation.TYPE_POSITION_3D)
	injected.track_set_path(track, animation_root.get_path_to(mesh))
	injected.track_insert_key(track, 0.0, Vector3.ZERO)
	injected.track_insert_key(track, 0.5, Vector3.UP)
	check(not _has_only_joint_motion(animation_root, skeleton, injected), "asset verification rejects a moving mesh-node track")
	mesh.skin = null
	check(not CrtPresentation.new().setup(model, anim, "crt_orb"), "formal presentation refuses a mesh with no Skin")
	model.free()


func _verify_active_actions(unit: Enemy3D, kind: String) -> void:
	var visual := unit.avatar
	var anim := visual.get("_crt_animation") as AnimationPlayer
	if anim == null or not anim.has_animation(&"crt_move"):
		check(false, "%s has imported locomotion" % kind)
		return
	var old_transform := unit.transform
	var skeleton := _formal_skeleton(unit)
	if skeleton == null:
		check(false, "%s cannot sample poses without its formal rig" % kind)
		return
	if kind.begins_with("interferer_"):
		var panels: Array[int] = []
		for i in range(1, 7):
			var bone := skeleton.find_bone("CRT_%02d" % i)
			if bone >= 0:
				panels.append(bone)
		check(panels.size() == 6, "%s keeps six individually controlled screen bones" % kind)
		visual.sample_crt_visual("boot", 1.5)
		var standing := PackedVector3Array()
		for bone in panels:
			standing.append(skeleton.get_bone_global_pose(bone).origin)
		visual.sample_crt_visual("active", 0.0)
		var max_shift := 0.0
		for i in panels.size():
			max_shift = maxf(max_shift, skeleton.get_bone_global_pose(panels[i]).origin.distance_to(standing[i]))
		check(max_shift < 0.02, "%s idle keeps the boot-end screen positions (%.4f m)" % [kind, max_shift])
	visual.sync_presentation("idle", 0.1, 0.0, 0.5, 0.3, 2.0, 0.1)
	check(visual.get_crt_clip() == &"crt_idle", "%s plays imported idle" % kind)
	var body := skeleton.find_bone("Body")
	visual.sync_presentation("chase", 0.1, 1.75, 0.5, 0.3, 2.0, 0.1)
	var time := anim.current_animation_position
	var roll_start := skeleton.get_bone_pose_rotation(body) if body >= 0 else Quaternion.IDENTITY
	visual.sync_presentation("chase", 0.2, 1.75, 0.5, 0.3, 2.0, 0.2)
	check(visual.get_crt_clip() == &"crt_move" and anim.current_animation_position > time, "%s moves and advances authored gait" % kind)
	if kind == "crt_orb":
		var angle := roll_start.angle_to(skeleton.get_bone_pose_rotation(body)) if body >= 0 else 0.0
		var expected := 1.75 * 0.2 / (1.25 * visual.global_basis.x.length())
		check(absf(angle - expected) < 0.006, "Orb's actual Body roll tracks travelled distance over radius: %.4f vs %.4f rad" % [angle, expected])
	var move_clip := anim.get_animation(&"crt_move")
	anim.seek(0.0, true, true)
	var initial := _bone_pose(skeleton)
	anim.seek(move_clip.length * 0.39, true, true)
	check(_pose_delta(initial, _bone_pose(skeleton)) > 0.02, "%s imported gait moves actual pose bones" % kind)
	visual.sync_presentation("telegraph", 0.3, 0.0, 0.5, 0.3, 2.0, 0.1)
	check(visual.get_crt_clip() == &"crt_attack", "%s plays attack or cast on windup" % kind)
	var before_release := anim.current_animation_position
	visual.sync_presentation("attack", 0.0, 0.0, 0.5, 0.3, 2.0, 0.1)
	var on_release := anim.current_animation_position
	var release_frame := 12.0 if kind in SINGLE_SCREEN else 14.0 if kind == "crt_orb" else 10.0
	check(absf(on_release - release_frame / 24.0) < 0.014, "%s samples its authored release frame" % kind)
	if kind == "crt_orb":
		_verify_multiscreen_slots(unit, Vector4(5.0, 0.0, 0.0, 0.0), Vector4(0.0, 0.0, 0.0, -1.0), "grey-screen release only")
	elif kind.begins_with("interferer_"):
		_verify_multiscreen_slots(unit, Vector4(5.0, 2.0, 3.0, 4.0), Vector4(6.0, 7.0, -1.0, -1.0), "six distinct cast cards")
	visual.sync_presentation("recovery", 0.2, 0.0, 0.5, 0.3, 2.0, 0.1)
	check(before_release < on_release and on_release < anim.current_animation_position, "%s follows windup, release and recovery" % kind)
	visual.sync_presentation("stagger", 0.125, 0.0, 0.5, 0.3, 2.0, 0.0)
	check(visual.get_crt_clip() == &"crt_hurt" and anim.current_animation_position > 0.0, "%s samples the authored hurt clip" % kind)
	visual.sync_presentation("idle", 0.0, 0.0, 0.5, 0.3, 2.0, 0.0)
	check(unit.transform.is_equal_approx(old_transform), "%s animation never moves gameplay root" % kind)


func _bone_pose(skeleton: Skeleton3D) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		result.append(skeleton.get_bone_pose(bone))
	return result


func _pose_delta(a: Array[Transform3D], b: Array[Transform3D]) -> float:
	var delta := 0.0
	for i in a.size():
		delta = maxf(delta, a[i].origin.distance_to(b[i].origin))
		delta = maxf(delta, a[i].basis.get_rotation_quaternion().angle_to(b[i].basis.get_rotation_quaternion()))
	return delta


func _formal_screen(unit: Enemy3D) -> ShaderMaterial:
	var model := unit.avatar.get("_crt_visual") as Node3D
	if model != null:
		for eye: MeshInstance3D in model.find_children("*_Eye*", "MeshInstance3D", true, false):
			for surface in eye.mesh.get_surface_count():
				var material := eye.get_surface_override_material(surface) as ShaderMaterial
				if material != null:
					return material
	return null


func _verify_screen(unit: Enemy3D, kind: String, powered: bool) -> void:
	var model := unit.avatar.get("_crt_visual") as Node3D
	if model == null:
		check(false, "%s has no configured screen model" % kind)
		return
	if kind in SINGLE_SCREEN:
		var rig := unit.avatar.get("_crt_skeletal") as RefCounted
		var lamps: Array = rig.get("_leds") if rig != null else []
		var expected := 1.55 if powered else 0.0
		var stable := not lamps.is_empty()
		for lamp: BaseMaterial3D in lamps:
			stable = stable and lamp.emission_enabled and is_equal_approx(lamp.emission_energy_multiplier, expected)
		check(stable, "%s keeps the LED shader variant at energy %.2f" % [kind, expected])
		var screen := _formal_screen(unit)
		var atlas := screen.get_shader_parameter(&"screen_atlas") as Texture2D if screen != null else null
		var atlas_name := "crt_lasher_amber" if kind == "crt_lasher" else "crt_shooter_yellow"
		var atlas_path := CRT_ART + "%s/components/enm_%s_wake_%s.png" % [kind, kind, atlas_name]
		check(atlas != null and atlas.get_size() == Vector2(256, 256) and atlas.resource_path == atlas_path,
			"%s signal shader uses its stable imported 256x256 screen atlas" % kind)
		if screen != null:
			check(screen.get_shader_parameter(&"screen_slot") == (0 if powered else 3), "%s switches the real atlas between lit and off" % kind)
		return
	var off := Vector4(-1.0, -1.0, -1.0, -1.0)
	var active_high := Vector4(0.0, 0.0, 0.0 if kind == "crt_orb" else -1.0, -1.0)
	_verify_multiscreen_slots(unit, Vector4.ZERO if powered else off, active_high if powered else off, "power phase")
	if powered:
		return
	var expected_panel_count := 7 if kind == "crt_orb" else 6
	var all_panels := range(expected_panel_count)
	var expected_atlas_panels := {"CRT_Eye_Atlas_gray": [0, 5], "CRT_Eye_Atlas_orange": [1, 4], "CRT_Eye_Atlas_yellow": [2, 3, 6]} if kind == "crt_orb" else {
		"CRT_Eye_Atlas_" + kind.right(1): all_panels,
	}
	var signal_meshes := model.find_children("*_Eye", "MeshInstance3D", true, false)
	var led_meshes := model.find_children("*_LED", "MeshInstance3D", true, false)
	check(signal_meshes.size() == 1 and led_meshes.size() == 1, "%s keeps separately controllable grouped signal and LEDs" % kind)
	if signal_meshes.size() != 1 or led_meshes.size() != 1:
		return
	var eye := signal_meshes[0] as MeshInstance3D
	var led := led_meshes[0] as MeshInstance3D
	check(eye.mesh.get_surface_count() == expected_atlas_panels.size() and led.mesh.get_surface_count() == 1, "%s keeps its distinct atlases and one LED surface" % kind)
	for surface in eye.mesh.get_surface_count():
		var material := eye.get_surface_override_material(surface) as ShaderMaterial
		var source := eye.mesh.surface_get_material(surface) as BaseMaterial3D
		if material == null or source == null:
			check(false, "%s eye retains both source and override materials" % kind)
			continue
		check(material.get_shader_parameter(&"screen_atlas") == source.albedo_texture and source.albedo_texture != null,
			"%s samples its imported source atlas" % kind)
		check(_panel_indices(eye.mesh.surface_get_arrays(surface)) == expected_atlas_panels.get(source.resource_name, []),
			"%s keeps the screen grouping for %s" % [kind, source.resource_name])
		var background: Color = material.get_shader_parameter(&"screen_background")
		match kind:
			"interferer_a":
				check(background.a == 1.0 and background.r > 3.0 * maxf(background.g, background.b), "A has a red field")
			"interferer_b":
				check(background.a == 1.0 and background.g > 3.0 * maxf(background.r, background.b), "B has a green field")
			"interferer_c":
				check(background.a == 1.0 and background.b > 2.0 * maxf(background.r, background.g), "C has a blue field")
			_:
				check(background.a == 0.0, "Orb keeps native atlas backgrounds")
	var led_arrays := led.mesh.surface_get_arrays(0)
	var colors: PackedColorArray = led_arrays[Mesh.ARRAY_COLOR]
	check(_panel_indices(led_arrays) == all_panels and not colors.is_empty(), "%s LEDs retain per-panel IDs and authored vertex colors" % kind)


func _panel_indices(arrays: Array) -> Array:
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var local_uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var found := {}
	if uvs.size() != local_uvs.size():
		return []
	for uv in uvs:
		var index := int(floor(uv.x * 8.0))
		if index < 0 or index > 7 or absf(uv.x - (index + 0.5) / 8.0) > 0.0001:
			return []
		found[index] = true
	var indices := found.keys()
	indices.sort()
	return indices


func _verify_multiscreen_slots(unit: Enemy3D, low: Vector4, high: Vector4, stage: String) -> void:
	var model := unit.avatar.get("_crt_visual") as Node3D
	var expected := 4 if unit.enemy_kind == "crt_orb" else 2
	var found := 0
	if model != null:
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.get_surface_override_material(surface) as ShaderMaterial
				if material == null or material.shader.resource_path not in [MULTI_SIGNAL, MULTI_INDICATOR]:
					continue
				found += 1
				check(material.get_shader_parameter(&"panel_slots_low") == low and material.get_shader_parameter(&"panel_slots_high") == high,
					"%s %s uses matching per-panel signal/LED slots on %s/%d" % [unit.enemy_kind, stage, mesh.name, surface])
	check(found == expected, "%s %s uses the live multichannel shaders" % [unit.enemy_kind, stage])


func _break_player(unit: Enemy3D) -> AnimationPlayer:
	for player_node: AnimationPlayer in unit.avatar.find_children("*", "AnimationPlayer", true, false):
		if player_node.has_animation(&"break"):
			return player_node
	return null


func _verify_break_death(unit: Enemy3D, kind: String) -> void:
	var orb := kind == "crt_orb"
	var cue := (10.0 if orb else 5.0) / 24.0
	var duration := (33.0 if orb else 31.0) / 24.0
	var count := 14 if orb else 6
	var model := unit.avatar.get("_crt_visual") as Node3D
	var screen := _formal_screen(unit)
	check(model != null and model.is_visible_in_tree() and _break_player(unit) == null, "%s begins death on the intact body without debris" % kind)
	unit._process(0.025)
	if not orb:
		check(screen != null and screen.get_shader_parameter(&"screen_slot") == 2, "%s shows signal loss before breaking" % kind)
	unit._process(cue - 0.026)
	check(model != null and model.is_visible_in_tree() and _break_player(unit) == null, "%s retains intact body until the handoff frame" % kind)
	_verify_dark_death_screen(unit, kind)
	unit._process(0.002)
	var animation := _break_player(unit)
	check(animation != null and model != null and not model.is_visible_in_tree(), "%s switches exclusively to debris just after %.4f s" % [kind, cue])
	if animation != null and model != null:
		var fx := animation.get_parent() as Node3D
		while fx.get_parent() != model.get_parent() and fx.get_parent() is Node3D:
			fx = fx.get_parent() as Node3D
		var fragments := fx.find_children("Fragment_*", "MeshInstance3D", true, false)
		check(fx.scene_file_path == (ORB_BREAK_SCENE if orb else PAIR_BREAK_SCENE), "%s instantiates the dedicated VFX Prefab" % kind)
		check(fragments.size() == count and fx.find_children("*", "MeshInstance3D", true, false).size() == count
			and fx.find_children("*", "CollisionObject3D", true, false).is_empty()
			and fx.find_children("*", "Skeleton3D", true, false).is_empty(), "%s renders only its %d collision-free pieces" % [kind, count])
		check(fx.is_visible_in_tree() and model.global_transform.is_equal_approx(fx.global_transform), "%s FX inherits the intact presentation transform, including yaw" % kind)
		check(absf(animation.get_animation(&"break").length - duration) < 0.02 and animation.current_animation_position < 0.01, "%s uses local fragment time from the handoff" % kind)
		var start := PackedVector3Array()
		for fragment: MeshInstance3D in fragments:
			start.append(fragment.position)
		unit._process(0.72)
		var moved := 0
		for i in fragments.size():
			if (fragments[i] as Node3D).position.distance_to(start[i]) > 0.01:
				moved += 1
		check(moved == count, "%s all %d mesh pieces independently move (%d moved)" % [kind, count, moved])
		check(_break_player(unit) == animation and unit.avatar.find_children("Fragment_*", "MeshInstance3D", true, false).size() == count, "%s does not attach another break instance" % kind)
	else:
		unit._process(0.72)
	unit.set_runtime_active(false)
	unit._process(duration - 0.726)
	check(not unit.is_queued_for_deletion(), "%s remains until its break clip completes" % kind)
	unit._process(0.055)
	check(unit.is_queued_for_deletion(), "%s retires after the clip even when room AI is asleep" % kind)


func _verify_dark_death_screen(unit: Enemy3D, kind: String) -> void:
	if kind in SINGLE_SCREEN:
		var screen := _formal_screen(unit)
		check(screen != null and screen.get_shader_parameter(&"screen_slot") == 3, "%s death switches off the screen" % kind)
	else:
		var off := Vector4(-1.0, -1.0, -1.0, -1.0)
		_verify_multiscreen_slots(unit, off, off, "death with no signal")


func _verify_unpowered_death() -> void:
	for kind: String in KINDS:
		for power: String in ["off", "boot"]:
			var unit := spawn(kind, "%s_death_%s" % [kind, power])
			if power == "boot":
				player.position = Vector3(3.0, 0.0, 0.0)
				unit._physics_process(0.016)
				unit._physics_process(0.76)
			check(phase(unit) == power, "%s enters death from %s" % [kind, power])
			var skeleton := _formal_skeleton(unit)
			if skeleton == null:
				check(false, "%s unpowered death has no skeleton" % kind)
				unit.free()
				continue
			var before := _bone_pose(skeleton)
			var model := unit.avatar.get("_crt_visual") as Node3D
			unit.take_damage(100000)
			check(unit.ai_state == "dead" and unit.avatar.get_crt_clip() == &"crt_death_unpowered", "%s %s dies via unpowered clip" % [kind, power])
			check(_pose_delta(before, _bone_pose(skeleton)) < 0.005, "%s %s collapse starts from current bone pose" % [kind, power])
			_verify_dark_death_screen(unit, kind)
			unit._process(0.45)
			check(model.is_visible_in_tree() and _break_player(unit) == null and not unit.is_queued_for_deletion(), "%s %s retains the collapsing shell without FX" % [kind, power])
			check(_pose_delta(before, _bone_pose(skeleton)) > 0.02, "%s %s collapse moves actual pose bones" % [kind, power])
			unit._process(0.55)
			check(_break_player(unit) == null and unit.is_queued_for_deletion(), "%s %s retires without creating FX" % [kind, power])
			unit.free()


func _verify_death(pool: VfxPool3D) -> void:
	for kind: String in KINDS:
		var unit := spawn(kind, kind + "_death")
		player.position = Vector3(3, 0, 0)
		unit._physics_process(0.016)
		unit._physics_process(1.5)
		var events: Array[Dictionary] = []
		unit.killed.connect(func(_enemy: Enemy3D, data: Dictionary) -> void: events.append(data))
		unit.transition_to("telegraph")
		unit.rotation.y = PI / 4.0
		var before := unit.transform
		var skeleton := _formal_skeleton(unit)
		var pose := _bone_pose(skeleton) if skeleton != null else []
		unit.take_damage(100000)
		unit.take_damage(100000)
		check(unit.ai_state == "dead" and events.size() == 1 and not unit.is_queued_for_deletion(), "%s settles exactly once before freeing" % kind)
		check(unit.avatar.get_crt_clip() == &"crt_death" and unit.collision_layer == 0 and not unit.is_in_group("damageable_3d"), "%s switches to noncombat death" % kind)
		check(not unit.uses_goo_death_burst() and not unit.uses_no_corpse_death(), "%s does not use zombie death" % kind)
		if kind.begins_with("interferer_"):
			var model := unit.avatar.get("_crt_visual") as Node3D
			check(skeleton != null and _pose_delta(pose, _bone_pose(skeleton)) < 0.005, "%s powered collapse begins from the current pose" % kind)
			unit._process(0.50)
			check(skeleton != null and _pose_delta(pose, _bone_pose(skeleton)) > 0.02 and model.is_visible_in_tree()
				and _break_player(unit) == null, "%s collapses its skinned body without another enemy's debris" % kind)
			_verify_dark_death_screen(unit, kind)
			unit.set_runtime_active(false)
			unit._process(0.44)
			check(not unit.is_queued_for_deletion(), "%s keeps the 0.95-second collapse window" % kind)
			unit._process(0.02)
			check(unit.is_queued_for_deletion() and _break_player(unit) == null, "%s retires while room AI is asleep without spawning pieces" % kind)
		else:
			_verify_break_death(unit, kind)
		check(unit.transform.is_equal_approx(before), "%s death animation does not move gameplay root" % kind)
		unit.free()
	var zombie_bucket: Array = (pool.get("_active") as Dictionary).get(VfxPool3D.FX01_ZOMBIE_GOO_DEATH, [])
	check(zombie_bucket.is_empty(), "no CRT spawns the zombie death effect")
	var control := spawn("melee_chaser", "zombie_control")
	control.take_damage(100000)
	check(control.uses_goo_death_burst(), "ordinary zombie keeps its goo death policy")
	check(control.is_queued_for_deletion(), "ordinary zombie retires immediately")
	zombie_bucket = (pool.get("_active") as Dictionary).get(VfxPool3D.FX01_ZOMBIE_GOO_DEATH, [])
	check(zombie_bucket.size() == 1, "ordinary zombie spawns its goo effect (count=%d)" % zombie_bucket.size())


func _verify_orb_size_and_melee() -> void:
	var orb := spawn("crt_orb", "orb_size_and_melee")
	var model := orb.avatar.get("_crt_visual") as Node3D
	var rig := _formal_skeleton(orb)
	check(model != null and model.global_basis.get_scale().is_equal_approx(Vector3.ONE * 0.924),
		"Orb's imported visual inherits the 20% enlargement once")
	if rig != null:
		var cable_bones := 0
		for index in rig.get_bone_count():
			cable_bones += int(String(rig.get_bone_name(index)).begins_with("Cable_"))
		check(cable_bones == 0, "Orb has no residual tentacle bones or skin support")
	check(is_equal_approx(orb.get_world_body_radius(), 1.1088)
		and is_equal_approx(orb.get_world_body_height(), 1.7094), "Orb's actual world cylinder dimensions increase by 20%")
	await get_tree().physics_frame
	var space := orb.get_world_3d().direct_space_state
	var center := orb.global_position
	var side_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(center + Vector3(2.0, 0.8, 0.0), center + Vector3.UP * 0.8, orb.collision_layer))
	var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(center + Vector3.UP * 2.2, center, orb.collision_layer))
	check(side_hit.get("collider") == orb and absf((side_hit.get("position", center) as Vector3).x - center.x - 1.1088) < 0.003,
		"physics ray hits the enlarged Orb at its new horizontal edge")
	check(top_hit.get("collider") == orb and absf((top_hit.get("position", center) as Vector3).y - center.y - 1.7094) < 0.003,
		"physics ray hits the taller Orb at its new top edge")
	orb.set("_crt_power_phase", "active")
	orb.contact_damage = 46
	orb.set("_target", player)
	check(is_equal_approx(orb.attack_range, 3.12), "Orb uses the enlarged 3.12 m melee range")
	var original_hp := player.current_hp
	player.global_position = center + Vector3.FORWARD * 3.11
	orb._perform_attack(player.global_position - center, 3.11)
	check(player.current_hp == original_hp - 46, "Orb hits at 3.11 m, past the old 2.60 m edge, for unchanged damage")
	player.global_position = center + Vector3.FORWARD * 3.13
	orb._perform_attack(player.global_position - center, 3.13)
	check(player.current_hp == original_hp - 46, "Orb misses just beyond the new 3.12 m edge")
	player.global_position = center + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(25.0)) * 3.11
	orb._perform_attack(player.global_position - center, 3.11)
	check(player.current_hp == original_hp - 46, "The larger body does not widen the melee cone")
	player.global_position = center + Vector3.FORWARD * 3.11
	var partition := _roll_static(center + Vector3(0.0, 1.0, -2.0), Vector3(2.0, 2.0, 0.10))
	await get_tree().physics_frame
	orb._perform_attack(player.global_position - center, 3.11)
	check(player.current_hp == original_hp - 46, "A wall still blocks the enlarged melee strike")
	partition.free()
	player.current_hp = original_hp
	orb.free()


func _roll_static(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body


func _roll_step(orb: Enemy3D, speed := 1.75) -> void:
	orb.velocity = Vector3(speed, -0.8, 0.0)
	orb._commit_motion(1.0 / 60.0)


func _verify_roll() -> void:
	var floor_body := _roll_static(Vector3(0, -0.25, 0), Vector3(22, 0.5, 16))
	var orb := spawn("crt_orb", "roll_source")
	orb.set_runtime_active(true)
	orb.set_physics_process(false)
	orb.set("_crt_power_phase", "active")
	orb.transition_to("chase")
	orb.contact_damage = 46
	orb.position = Vector3.ZERO
	var small := spawn("crt_lasher", "roll_small")
	var equal := spawn("crt_orb", "roll_equal")
	var large := spawn("summoner", "roll_large")
	var above := spawn("crt_lasher", "roll_upper_floor")
	var behind := spawn("crt_lasher", "roll_behind")
	var other_room := spawn("crt_lasher", "roll_other_room")
	var actors: Array[Enemy3D] = [small, equal, large, above, behind, other_room]
	for actor in actors:
		actor.current_hp = 1000
		actor.max_hp = 1000
	other_room.room_id = "roll_other_room"
	# At this distance the old 0.924 m orb cannot reach the target in one step.
	var new_only_contact := 1.1088 + small.get_world_body_radius() - 0.012
	small.position = Vector3(new_only_contact + 0.20, 0, 0)
	equal.position = Vector3(0.85, 0, 0.85)
	# The stock summoner is now smaller than the enlarged Orb. Use a larger fixture.
	large.scale = Vector3.ONE
	large.position = Vector3(0.85, 0, -0.85)
	above.position = Vector3(1.0, 1.9, 0)
	behind.position = Vector3(-0.85, 0, 0)
	other_room.position = Vector3(1.1, 0, 0)
	await get_tree().physics_frame
	_roll_step(orb)
	check(orb.is_on_floor() and small.current_hp == 1000, "rolling cannot hit outside the enlarged sweep")
	orb.position = Vector3.ZERO
	small.position = Vector3(new_only_contact, 0, 0)
	_roll_step(orb)
	check(orb.is_on_floor() and small.current_hp == 977, "enlarged grounded roll hits beyond the old sweep for unchanged half damage")
	check(small.position.x > new_only_contact + 0.50, "open-floor impacts push forward with collision-safe motion")
	check(equal.current_hp == 1000 and large.get_world_body_radius() > orb.get_world_body_radius()
		and large.current_hp == 1000, "equal-size orb and larger enemy are immune")
	check(above.current_hp == 1000 and behind.current_hp == 1000 and other_room.current_hp == 1000, "roll ignores higher floor, trailing and adjacent-room enemies")
	# Keep the target in contact to prove this is a latch, not a per-frame hit.
	small.position = Vector3(new_only_contact, 0, 0)
	_roll_step(orb)
	check(small.current_hp == 977, "continuous contact is debounced")
	small.position = Vector3(4, 0, 0)
	_roll_step(orb)
	small.position = orb.position + Vector3(new_only_contact, 0, 0)
	_roll_step(orb)
	check(small.current_hp == 954, "separation rearms the target")
	var small_radius := small.get_world_body_radius()
	for actor in actors:
		actor.free()
	orb.position = Vector3(0, 0, 4)
	var wall := _roll_static(Vector3(new_only_contact + small_radius + 0.12, 1, 4), Vector3(0.10, 2, 2))
	var crushed := spawn("crt_lasher", "roll_crushed")
	crushed.position = Vector3(new_only_contact, 0, 4)
	crushed.current_hp = 1000
	crushed.max_hp = 1000
	var kills: Array[int] = []
	crushed.killed.connect(func(_enemy: Enemy3D, _data: Dictionary) -> void: kills.append(1))
	await get_tree().physics_frame
	_roll_step(orb)
	check(crushed.ai_state == "dead" and kills.size() == 1, "real wall pinch immediately settles a high-HP monster once")
	crushed.free()
	wall.free()
	orb.position = Vector3(0, 0, -4)
	var screened := spawn("crt_lasher", "roll_behind_wall")
	screened.position = Vector3(new_only_contact + 0.04, 0, -4)
	var partition := _roll_static(Vector3(orb.get_world_body_radius() + 0.045, 1, -4), Vector3(0.08, 2, 2))
	var screened_hp := screened.current_hp
	await get_tree().physics_frame
	_roll_step(orb)
	check(screened.current_hp == screened_hp, "an intervening solid partition blocks roll damage")
	screened.free()
	partition.free()
	orb.position = Vector3.ZERO
	var hero := (load("res://scenes/Player3D.tscn") as PackedScene).instantiate() as Player3D
	hero.position = Vector3(1.23, 0, 0)
	add_child(hero)
	hero.set_physics_process(false)
	hero.current_hp = 1000
	hero.max_hp = 1000
	var hero_radius := (hero.virtual_collision_capsule.shape as CapsuleShape3D).radius
	hero.position.x = orb.get_world_body_radius() + hero_radius - 0.005
	var player_wall := _roll_static(Vector3(hero.position.x + hero_radius + 0.12, 1, 0), Vector3(0.10, 2, 2))
	await get_tree().physics_frame
	hero.is_dashing = true
	_roll_step(orb)
	check(hero.current_hp == 1000, "player dash still escapes a wall pinch")
	hero.is_dashing = false
	hero.is_invincible = true
	_roll_step(orb)
	check(hero.current_hp == 0 and hero.get_state_machine_state() == "dead", "pinched player uses normal death flow: hp=%d state=%s orb=%s player=%s floor=%s collisions=%d" % [hero.current_hp, hero.get_state_machine_state(), orb.position, hero.position, orb.is_on_floor(), orb.get_slide_collision_count()])
	hero.free()
	player_wall.free()
	orb.free()
	floor_body.free()


func _verify_shooter_rounds() -> void:
	var pool := ProjectilePool3D.new()
	add_child(pool)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(1.0, 12.0, 8.0)
	camera.look_at(Vector3(0.0, 0.0, -4.0))
	camera.make_current()
	var unit := spawn("crt_shooter", "shooter_rounds")
	player.position = Vector3(0.0, 0.0, -10.75)
	unit.set("_target", player)
	check(is_equal_approx(unit.attack_range, 11.0), "shooter uses the 11 m engagement range")
	unit._perform_attack(Vector3.FORWARD * 10.75, 10.75)
	check(int(pool.get_snapshot()["active"]) == 0, "unpowered shooter does not shoot or consume a round")
	unit.set("_crt_power_phase", "active")
	unit.avatar.sample_crt_visual("active", 0.0)
	var screen := _formal_screen(unit)
	var model := unit.avatar.get("_crt_visual") as Node3D
	var pupil := model.find_child("CRT_Shooter_Pupil", true, false) as Node3D if model != null else null
	var socket := pupil.get_parent() as BoneAttachment3D if pupil != null else null
	var skeleton := _formal_skeleton(unit)
	check(socket != null and skeleton != null and socket.get_parent() == skeleton and socket.bone_idx == skeleton.find_bone("Body"), "shooter release socket belongs to the imported Body bone")
	for count: int in [1, 1, 1, 3, 1]:
		if count == 3:
			var wall := _roll_static(Vector3(0.0, 1.0, -4.0), Vector3(3.0, 2.0, 0.2))
			await get_tree().physics_frame
			await get_tree().physics_frame
			unit._perform_attack(Vector3.FORWARD * 10.75, 10.75)
			check(int(pool.get_snapshot()["active"]) == 0, "wall blocks fourth attack without consuming the spread round")
			wall.free()
			await get_tree().physics_frame
			unit._perform_attack(Vector3.FORWARD * 11.01, 11.01)
			check(int(pool.get_snapshot()["active"]) == 0, "target beyond 11 m does not consume the spread round")
		unit.avatar.sync_presentation("telegraph", 0.75 * unit._telegraph_duration(), 0.0, unit._telegraph_duration(), unit._recovery_duration())
		check(screen != null and screen.get_shader_parameter(&"screen_slot") == 4, "shooter charges in the pupil atlas before release")
		unit.transition_to("telegraph")
		unit.transition_to("attack")
		unit._perform_attack(Vector3.FORWARD * 10.75, 10.75)
		check(screen != null and screen.get_shader_parameter(&"screen_slot") == 5, "shooter samples the release atlas on the same frame as the volley")
		var expected_origin := Vector3.INF
		if socket != null and skeleton != null and socket.bone_idx >= 0:
			expected_origin = skeleton.global_transform * skeleton.get_bone_global_pose(socket.bone_idx) * pupil.position
		check(int(pool.get_snapshot()["active"]) == count, "shooter fires %d simultaneous rounds at 10.75 m" % count)
		var angles: Array[float] = []
		for child in pool.get_children():
			var bullet := child as Projectile3D
			if bullet == null or not bullet.visible:
				continue
			var visual := bullet.get_orientation_snapshot()
			var icon := bullet.find_child("BillboardIcon", true, false) as BulletBillboardIcon3D
			if icon != null:
				icon.pose()
			var quad := icon.get_node_or_null("Icon") as MeshInstance3D if icon != null else null
			check(bool(visual["icon_visible"]) and not bool(visual["body_visible"]) and not bool(visual["trail_visible"]) and quad != null and is_equal_approx(quad.scale.x, quad.scale.y), "shooter uses an unstretched round icon with no cone or trail")
			check(bullet.hostile and bullet.shooter == unit and bullet.damage == unit.effective_contact_damage() and is_equal_approx(float(visual["collision_radius"]), 0.12), "round icon does not change damage or collision")
			check(is_equal_approx(bullet.range_m, 14.0) and is_equal_approx(bullet.speed, Enemy3D.DEFAULT_ENEMY_PROJECTILE_SPEED * GameDesignConfig.PACE_SCALE), "shooter uses explicit 14 m flight range and original speed")
			check(bullet.global_position.is_equal_approx(expected_origin), "rounds in a volley share one release point")
			check(is_equal_approx(float(visual["icon_size_scale"]), 0.91875), "shooter retains its approved round core size independently of ordinary bullets")
			angles.append(rad_to_deg(Vector3.FORWARD.signed_angle_to(bullet.direction, Vector3.UP)))
			bullet._retire()
		angles.sort()
		if count == 3:
			check(angles.size() == 3 and is_equal_approx(angles[0], -12.0) and is_zero_approx(angles[1]) and is_equal_approx(angles[2], 12.0), "fourth round spreads horizontally at symmetric 12 degree offsets")
		else:
			check(angles.size() == 1 and is_zero_approx(angles[0]), "single round points directly at the target")
	var ordinary := pool.acquire({"direction": Vector3.FORWARD, "hostile": true}, Vector3.ZERO)
	var ordinary_visual := ordinary.get_orientation_snapshot()
	check(ordinary.range_m == 0.0 and is_equal_approx(float(ordinary_visual["collision_radius"]), 0.12) and is_equal_approx(float(ordinary_visual["icon_size_scale"]), GameDesignConfig.ENEMY_BULLET_ICON_SCALE), "pool checkout restores ordinary enemy bullet range, collision and default icon scale")
	ordinary._retire()
	unit.free()
	pool.free()


func _verify_expedition_resource_plan() -> void:
	var dungeon := Dungeon3D.new()
	var plan := FloorPlanGenerator.generate_from_level_plan("expedition_00", 0, 77032875, 180)
	check(bool(plan.get("valid", false)), "CRT resource routes are tested on the real expedition 00 plan")
	var rooms: Array[DungeonRoom3D] = []
	for row: Dictionary in plan.get("rooms", []):
		var room := DungeonRoom3D.new()
		room.room_type = str(row.get("type", ""))
		room.spawn_placements = row.get("spawn_placements", [])
		room.encounter = row.get("encounter", {})
		rooms.append(room)
	var paths := dungeon._box_enemy_resource_plan(rooms)
	check(paths.size() == 8, "expedition warms six bodies, orb debris and one common break scene")
	for kind: String in KINDS:
		var folder := "interferer" if kind.begins_with("interferer_") else kind
		var path := CRT_ART + "%s/components/enm_%s_wake.glb" % [folder, kind]
		check(paths.get(path, []) == [kind], "expedition warmup routes stable body for " + kind)
	var break_kinds: Array = paths.get(PAIR_BREAK_SCENE, [])
	check(break_kinds.size() == 2 and "crt_lasher" in break_kinds and "crt_shooter" in break_kinds, "expedition deduplicates the common break scene across both kinds")
	check(paths.get(ORB_BREAK_SCENE, []) == ["crt_orb"] and not paths.has(ORB_BREAK_GLTF), "expedition warms the Orb break Prefab once, not its geometry separately")
	check(not paths.has(CRT_ART + "crt_shooter/components/enm_crt_shooter_death.glb"), "expedition no longer warms obsolete shooter debris")
	for scene_path: String in [PAIR_BREAK_SCENE, ORB_BREAK_SCENE]:
		var component := ORB_BREAK_GLTF if scene_path == ORB_BREAK_SCENE else PAIR_BREAK_GLTF
		var stable_dependency := false
		for dependency: String in ResourceLoader.get_dependencies(scene_path):
			stable_dependency = stable_dependency or dependency.ends_with(component)
		check(stable_dependency, "%s references its stable break GLB path" % scene_path)
	for room in rooms:
		room.free()
	dungeon.free()


func _verify() -> void:
	var pool := get_tree().get_first_node_in_group("vfx_pool_3d") as VfxPool3D
	player = WakeTarget.new()
	player.add_to_group("player_3d")
	add_child(player)
	for kind: String in KINDS:
		var unit := spawn(kind, kind + "_stable")
		var size_factor := 1.2 * 0.8 if kind.begins_with("interferer_") else 1.32 if kind == "crt_orb" else 1.0
		check(unit.scale.is_equal_approx(Vector3.ONE * Enemy3D.DEFAULT_BASE_SIZE_MULTIPLIER * size_factor), "%s uses the intended whole-body scale" % kind)
		check(phase(unit) == "off" and unit.avatar.get_crt_clip() == &"crt_off", "%s loads real off clip" % kind)
		_verify_formal_asset(unit, kind)
		_verify_screen(unit, kind, false)
		check(not unit.get_node("OverheadHealthBar").visible and unit.crt_support_role().is_empty(), "%s hides hostile tells and disables support" % kind)
		player.position = Vector3(5.01, 0, 0)
		unit._physics_process(0.016)
		check(phase(unit) == "off", "%s does not wake outside 5m" % kind)
		player.position.x = 3.0
		current_room = "another_room"
		unit._physics_process(0.016)
		check(phase(unit) == "off", "%s does not wake across rooms" % kind)
		current_room = "crt_probe"
		unit._physics_process(0.016)
		check(phase(unit) == "boot" and unit.avatar.get_crt_clip() == &"crt_boot", "%s starts boot on proximity" % kind)
		unit._physics_process(0.60)
		var saved := unit.export_runtime_state()
		check(phase(unit) == "boot" and is_equal_approx(float(saved.get("crt_power", {}).get("elapsed_sec", -1.0)), 0.60), "%s real boot time" % kind)
		if kind not in SINGLE_SCREEN:
			var low := Vector4(0.0, -2.0, -1.0 if kind == "crt_orb" else -2.0, -1.0)
			_verify_multiscreen_slots(unit, low, Vector4(-1.0, -1.0, -1.0, -1.0), "staggered boot")
		unit.set_runtime_active(false, true)
		unit._physics_process(0.60)
		check(is_equal_approx(float(unit.export_runtime_state().get("crt_power", {}).get("elapsed_sec", -1.0)), 0.60), "%s inactive room freezes boot" % kind)
		unit.free()
		unit = spawn(kind, kind + "_stable")
		check(unit.import_runtime_state(saved) and phase(unit) == "boot", "%s restores boot phase" % kind)
		unit._physics_process(0.89)
		check(phase(unit) == "boot", "%s cannot act at t=1.49" % kind)
		unit._physics_process(0.02)
		check(phase(unit) == "active" and unit.get_node("OverheadHealthBar").visible, "%s activates after 1.5s and shows HP" % kind)
		unit.set_runtime_active(false, true)
		unit.set_runtime_active(true)
		unit.set_physics_process(false)
		check(phase(unit) == "active", "%s does not replay on room resume" % kind)
		_verify_active_actions(unit, kind)
		_verify_screen(unit, kind, true)
		unit.free()
	_verify_death(pool)
	_verify_unpowered_death()
	_verify_contract_rejects_legacy_assets()
	_verify_expedition_resource_plan()
	var shot := spawn("crt_lasher", "nonlethal")
	var hp := shot.current_hp
	shot.take_damage(1)
	check(phase(shot) == "boot" and shot.current_hp == hp - 1, "surviving direct hit starts boot without cancelling damage")
	shot.take_damage(100000)
	check(shot.ai_state == "dead", "lethal damage kills during boot")
	await _verify_orb_size_and_melee()
	await _verify_roll()
	await _verify_shooter_rounds()
	if failures.is_empty():
		print("CRT_WAKE_OK kinds=6 checks=%d" % checks)
	else:
		for failure in failures:
			push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)
