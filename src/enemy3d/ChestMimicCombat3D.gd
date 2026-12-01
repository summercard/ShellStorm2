extends RefCounted
## 只给已开箱生成的 egt_mimic 使用。旧编成里的伪装怪仍走通用复刻怪路径。

const NORMAL := preload("res://assets/art/items_weapons/props/reward_chests/runtime/prp_reward_chest_normal_root_top3d.tscn")
const ADVANCED := preload("res://assets/art/items_weapons/props/reward_chests/runtime/prp_reward_chest_advanced_root_top3d.tscn")
const POUNCE_MIN_RANGE := 7.0
const POUNCE_RANGE := 10.0
const POUNCE_MOVE_START := 0.23
const POUNCE_CONTACT_START := 0.32
const POUNCE_AUTHORED_LENGTH := 0.55
const POUNCE_AVERAGE_SPEED := 11.0
const POUNCE_COOLDOWN_MULTIPLIER := 2.0
const WALK_CYCLE_METERS := 1.24
const SHOT_TIMES := [0.25, 0.77]
const SPIT_RELEASE_TIME := 0.25
const MOUTH_REACH := 0.76
const MOUTH_RADIUS := 0.34

# 只在物理帧推进动画。枪口、嘴部判定和片段切换因此共用同一时钟。
var enemy: Enemy3D
var visual: RewardChestVisual3D
var player: AnimationPlayer
var mouth: Node3D
var muzzles: Array[Node3D] = []
var phase := "idle"
var elapsed := 0.0
var duration := 0.0
var point := Vector3.INF
var heading := Vector3.BACK
var _end := Vector3.ZERO
var _start := Vector3.ZERO
var _intended := Vector3.ZERO
var _blocked := false
var _pounce_cooldown := 0.0
var _shot_cooldown := 0.0
var _shot_index := 0
var _shot_directions: Array[Vector3] = []
var _pounce_clip_length := POUNCE_AUTHORED_LENGTH
var _release_fired := false
var _aimed_player: WeakRef
var _caught_player: WeakRef
var _excepted_player: WeakRef
var _mouth_shape := SphereShape3D.new()


func _init(host: Enemy3D) -> void:
	enemy = host
	_mouth_shape.radius = MOUTH_RADIUS


func ensure_visual(tier := "normal") -> void:
	if not is_instance_valid(visual):
		attach((ADVANCED if tier == "advanced" else NORMAL).instantiate() as RewardChestVisual3D)


func attach(model: RewardChestVisual3D) -> void:
	if not is_instance_valid(model):
		return
	if is_instance_valid(visual) and model != visual:
		visual.hide()
		visual.queue_free()
	visual = model
	if model.get_parent() == null:
		enemy.add_child(model)
	elif model.get_parent() != enemy:
		model.reparent(enemy, false)
	# 交接后仍是原箱的米制尺寸；不要乘一次怪物代理模型的缩放。
	model.transform = Transform3D.IDENTITY
	model.scale = Vector3.ONE / enemy.scale
	# 闭箱与现形复用同一个米制盒；抵消 Enemy3D 的代理体型倍率。
	if enemy.collision_shape != null:
		var body_size: Vector3 = model.get_meta("dimensions_m", TreasureChest3D.body_dimensions("normal"))
		var body_box := BoxShape3D.new()
		body_box.size = body_size / enemy.global_basis.get_scale().abs()
		enemy.collision_shape.shape = body_box
		enemy.collision_shape.position = Vector3.UP * body_box.size.y * 0.5
	model.show()
	model.set_visual_visible(true)
	if model.glow != null:
		model.glow.hide()
	var animators := model.find_children("*", "AnimationPlayer", true, false)
	player = animators[0] as AnimationPlayer if not animators.is_empty() else null
	if player != null:
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	mouth = model.find_child("MouthSocket", true, false) as Node3D
	muzzles = [model.find_child("Muzzle_L", true, false) as Node3D, model.find_child("Muzzle_R", true, false) as Node3D]
	if enemy.avatar != null:
		enemy.avatar.hide()
	duration = _play(&"mimic_idle", 1.8)


func activate(target: Player3D, opening_pounce: bool, initial_yaw: float) -> void:
	enemy.global_rotation.y = initial_yaw
	if opening_pounce and _live(target):
		_begin_pounce(target, true)
	else:
		# 慢变形分支从原箱朝向原地一次播完；不重播普通开箱或代理怪动作。
		_enter("transform", "alert", &"mimic_transform", 1.4)


func tick(delta: float, target: Player3D) -> void:
	if not is_instance_valid(visual):
		ensure_visual()
	var cooldown_step := delta * enemy.get_attack_frequency_multiplier()
	_pounce_cooldown = maxf(0.0, _pounce_cooldown - cooldown_step)
	_shot_cooldown = maxf(0.0, _shot_cooldown - cooldown_step)
	var previous_mouth := _mouth_position()
	if phase != "walk":
		elapsed += delta
		_sample(_pounce_animation_time() if phase == "pounce" else elapsed)
	match phase:
		"direct":
			_stand(delta)
			if elapsed >= duration:
				_start_pounce_clip()
		"transform":
			_stand(delta)
			if elapsed >= duration:
				_idle()
		"pounce":
			_tick_pounce(delta, previous_mouth)
		"swallow", "chew", "spit":
			_stand(delta)
			_tick_caught()
		"shoot":
			_stand(delta)
			_tick_shots()
		"recover", "hit":
			_stand(delta)
			if elapsed >= duration:
				_idle()
		"idle", "walk":
			_tick_locomotion(delta, target)


func _tick_locomotion(delta: float, target: Player3D) -> void:
	if not _live(target):
		if phase == "walk":
			_idle()
		_stand(delta)
		return
	var offset := _planar(target.global_position - enemy.global_position)
	var distance := offset.length()
	var shoot_range := maxf(enemy.attack_range, POUNCE_RANGE)
	var visible_target := distance <= shoot_range and enemy._has_line_of_sight(target)
	_face(offset)
	if visible_target:
		if _pounce_cooldown <= 0.0 and distance >= POUNCE_MIN_RANGE and distance <= POUNCE_RANGE and target.can_be_caught_by_mimic():
			_begin_pounce(target, false)
			return
		if _shot_cooldown <= 0.0:
			_begin_shots(target, offset)
			return
		# 不在冷却中继续压进、走出可以发起下一次扑击的距离带。
		if phase == "walk":
			_idle()
		_stand(delta)
		return
	var before := enemy.global_position
	var direction := enemy._navigation_direction(target.global_position, offset)
	_face(direction)
	enemy._steer_planar(direction * enemy.get_effective_move_speed(), 1.0)
	enemy._commit_motion(delta)
	var traveled := _planar(enemy.global_position - before).length()
	if traveled > 0.001:
		if phase != "walk":
			_enter("walk", "chase", &"mimic_walk", 1.0)
		elapsed = fposmod(elapsed + duration * traveled / WALK_CYCLE_METERS, duration)
		_sample(elapsed)
	elif phase == "walk":
		_idle()


func _begin_pounce(target: Player3D, immediate_open: bool) -> void:
	# 在前摇第一帧唯一一次读目标位置。后续只用这条固定直线；接触检测才读实时物理世界。
	point = target.global_position
	_start = enemy.global_position
	var offset := _planar(point - _start)
	heading = offset.normalized() if offset.length_squared() > 0.001 else enemy.global_basis.z.normalized()
	_face(heading)
	_end = _start + heading * clampf(offset.length() - MOUTH_REACH, 0.0, POUNCE_RANGE - MOUTH_REACH)
	if enemy._has_room_bounds:
		# 边界只截短，不夹成第二个折点。
		var local_start := enemy._room_bounds_transform.affine_inverse() * _start
		var local_end := enemy._room_bounds_transform.affine_inverse() * _end
		var local_delta := local_end - local_start
		var half := enemy._room_bounds_half
		var ratio := 1.0
		if absf(local_end.x) > half.x and absf(local_delta.x) > 0.001:
			ratio = minf(ratio, (signf(local_end.x) * half.x - local_start.x) / local_delta.x)
		if absf(local_end.z) > half.y and absf(local_delta.z) > 0.001:
			ratio = minf(ratio, (signf(local_end.z) * half.y - local_start.z) / local_delta.z)
		_end = _start.lerp(_end, clampf(ratio, 0.0, 1.0))
	_intended = _start
	_blocked = false
	_aimed_player = weakref(target)
	if immediate_open:
		_enter("direct", "telegraph", &"mimic_transform", 1.4)
	else:
		_start_pounce_clip()


func _start_pounce_clip() -> void:
	_pounce_cooldown = enemy.attack_cooldown * POUNCE_COOLDOWN_MULTIPLIER
	_enter("pounce", "telegraph", &"mimic_pounce", POUNCE_AUTHORED_LENGTH)
	_pounce_clip_length = duration
	duration = maxf(duration, POUNCE_MOVE_START + _start.distance_to(_end) / POUNCE_AVERAGE_SPEED)


func _pounce_animation_time() -> float:
	if elapsed <= POUNCE_MOVE_START:
		return elapsed
	var motion := inverse_lerp(POUNCE_MOVE_START, duration, minf(elapsed, duration))
	return lerpf(POUNCE_MOVE_START, _pounce_clip_length, motion)


func _tick_pounce(delta: float, previous_mouth: Vector3) -> void:
	var target := _from_ref(_aimed_player)
	if elapsed >= POUNCE_MOVE_START and not _blocked:
		if enemy.ai_state != "attack":
			enemy.transition_to("attack", "mimic_pounce_launch")
		if is_instance_valid(target) and _excepted_player == null:
			# 玩家身体不是墙；它的胶囊只由独立的嘴部扫掠决定能否吞下。
			enemy.add_collision_exception_with(target)
			_excepted_player = weakref(target)
		var desired := _start.lerp(_end, smoothstep(POUNCE_MOVE_START, duration, elapsed))
		var travel := _planar(desired - _intended)
		_intended = desired
		if travel.length_squared() > 0.000001:
			var hit := enemy.move_and_collide(travel, false, 0.006)
			_blocked = hit != null
	_stand(delta)
	if _pounce_animation_time() >= POUNCE_CONTACT_START and _live(target) and target.can_be_caught_by_mimic():
		var mouth_now := _mouth_position()
		if _mouth_contacts(target, previous_mouth, mouth_now):
			_clear_exception()
			if target.begin_mimic_capture(enemy, enemy.effective_contact_damage(), heading):
				_caught_player = weakref(target)
				_enter("swallow", "attack", &"mimic_swallow", 0.30)
				return
			# 伤害反馈可能同步反杀，本帧不能再覆盖死亡片段。
			if enemy.current_hp <= 0:
				return
	if elapsed >= duration:
		_recover()


func _mouth_contacts(target: Player3D, from: Vector3, to: Vector3) -> bool:
	var world := enemy.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _mouth_shape
	query.collision_mask = enemy.collision_mask
	query.collide_with_areas = false
	query.exclude = [enemy.get_rid()]
	# 以小于半径一半的间距采样实际嘴部轨迹，覆盖起点重叠与单帧跨过胶囊。
	# 另向胶囊中心验遮挡，避免嘴部球跨薄墙时隔墙吞人。
	var sections := maxi(1, ceili(from.distance_to(to) / (MOUTH_RADIUS * 0.45)))
	for step in range(sections + 1):
		var center := from.lerp(to, float(step) / sections)
		query.transform = Transform3D(Basis.IDENTITY, center)
		for overlap in world.intersect_shape(query, 12):
			if overlap.get("collider") != target:
				continue
			var chest_height := Vector3.UP * 0.68
			var ray := PhysicsRayQueryParameters3D.create(enemy.global_position + chest_height, target.global_position + chest_height, enemy.collision_mask, [enemy.get_rid(), target.get_rid()])
			if world.intersect_ray(ray).is_empty():
				return true
	return false


func _tick_caught() -> void:
	var target := _from_ref(_caught_player)
	if not _live(target) or (not _release_fired and not target.is_captured_by_mimic(enemy)):
		_recover()
		return
	match phase:
		"swallow":
			target.pose_mimic_capture(enemy, _mouth_position(), smoothstep(0.0, duration, elapsed))
			if elapsed >= duration:
				_enter("chew", "attack", &"mimic_chew", 0.80)
		"chew":
			target.pose_mimic_capture(enemy, _mouth_position(), 1.0)
			if elapsed >= duration:
				_release_fired = false
				_enter("spit", "attack", &"mimic_spit", 0.52)
		"spit":
			if not _release_fired:
				target.pose_mimic_capture(enemy, _mouth_position(), 1.0)
				if elapsed >= SPIT_RELEASE_TIME:
					_release_fired = true
					target.begin_mimic_spit(enemy, heading)
			if elapsed >= duration:
				_recover()


func _begin_shots(target: Player3D, offset: Vector3) -> void:
	_aimed_player = weakref(target)
	_shot_index = 0
	_shot_cooldown = enemy.attack_cooldown
	enemy._egt_attack_count += 1
	var forward := offset.normalized() if offset.length_squared() > 0.001 else enemy.global_basis.z.normalized()
	_shot_directions = enemy._pattern_directions(enemy._egt_active_volley_spec(), forward, 0)
	_enter("shoot", "attack", &"mimic_shoot_lr", 1.2)


func _tick_shots() -> void:
	var target := _from_ref(_aimed_player)
	while _shot_index < SHOT_TIMES.size() and elapsed >= SHOT_TIMES[_shot_index]:
		if _live(target):
			var socket := muzzles[_shot_index]
			var origin := socket.global_position if is_instance_valid(socket) else enemy.global_position + Vector3.UP + enemy.global_basis.z.normalized() * 0.8
			# 交错分给两只炮，整轮合起来仍是原图案，不把 8/12 发翻倍。
			for index in range(_shot_index, _shot_directions.size(), SHOT_TIMES.size()):
				enemy._fire_projectile(_shot_directions[index], enemy.effective_contact_damage(), enemy._egt_projectile_color(), false, {}, 0.0, origin)
		_shot_index += 1
	if elapsed >= duration:
		_shot_cooldown = enemy.attack_cooldown
		_recover()


func on_hit(interrupt: bool) -> void:
	if phase in ["direct", "transform", "swallow", "chew", "spit"] or enemy.current_hp <= 0:
		return
	if interrupt or phase in ["idle", "recover"]:
		_clear_exception()
		_shot_cooldown = maxf(_shot_cooldown, 0.55)
		_enter("hit", "stagger", &"mimic_hit", 0.44)


func cancel() -> void:
	_clear_exception()
	var target := _from_ref(_caught_player)
	if is_instance_valid(target):
		target.release_mimic_capture(enemy)
	_caught_player = null
	_aimed_player = null
	_release_fired = false
	if phase != "dead":
		phase = "idle"
		elapsed = 0.0
		if is_instance_valid(visual):
			_play(&"mimic_idle", 1.8)


func play_death() -> float:
	cancel()
	ensure_visual()
	phase = "dead"
	_anchor_debris_to_floor()
	return _play(&"mimic_death", 1.25, false)


func _anchor_debris_to_floor() -> void:
	if not is_instance_valid(visual) or not enemy.is_inside_tree():
		return
	# Blender's settled debris rests at local Y = 0. Align that plane to the actual
	# floor. The CharacterBody origin can still be above it at the instant of death.
	var origin := visual.global_position
	var excluded: Array[RID] = [enemy.get_rid()]
	var space := enemy.get_world_3d().direct_space_state
	for _pass in range(8):
		var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.10, origin - Vector3.UP * 2.0, 1, excluded)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return
		var floor_normal: Vector3 = hit["normal"]
		if hit["collider"] is StaticBody3D and floor_normal.dot(Vector3.UP) >= cos(enemy.floor_max_angle):
			var support: Vector3 = hit["position"]
			visual.global_position = Vector3(origin.x, support.y, origin.z)
			return
		excluded.append(hit["rid"])


func _recover() -> void:
	_clear_exception()
	_enter("recover", "recovery", &"mimic_recover", 0.36)


func _idle() -> void:
	_enter("idle", "idle", &"mimic_idle", 1.8)


func _enter(next: String, state: String, clip: StringName, fallback_length: float) -> void:
	phase = next
	elapsed = 0.0
	duration = _play(clip, fallback_length)
	enemy.transition_to(state, "mimic_" + phase)


func _play(clip: StringName, fallback_length: float, manual := true) -> float:
	if not is_instance_valid(player) or not player.has_animation(clip):
		return fallback_length
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if manual else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	player.stop(true)
	player.play(clip)
	player.advance(0.0)
	return player.get_animation(clip).length


func _sample(time: float) -> void:
	if is_instance_valid(player) and player.is_playing() and duration > 0.0:
		player.seek(fposmod(time, duration) if phase == "idle" else minf(time, duration), true)


func _stand(delta: float) -> void:
	# 不调用通用分离推挤，避免改变前摇原点或扑击直线。
	enemy._stop_planar()
	enemy._apply_gravity(delta)
	enemy.move_and_slide()


func _clear_exception() -> void:
	var target := _from_ref(_excepted_player)
	if is_instance_valid(target):
		enemy.remove_collision_exception_with(target)
	_excepted_player = null


func _mouth_position() -> Vector3:
	return mouth.global_position if is_instance_valid(mouth) else enemy.global_position + Vector3.UP + enemy.global_basis.z.normalized() * MOUTH_REACH


func _face(direction: Vector3) -> void:
	if direction.length_squared() > 0.001:
		enemy.global_rotation.y = atan2(direction.x, direction.z)


func _from_ref(reference: WeakRef) -> Player3D:
	return reference.get_ref() as Player3D if reference != null else null


func _live(target: Player3D) -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not target.is_queued_for_deletion() and target.current_hp > 0


func _planar(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)
