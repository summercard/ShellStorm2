extends ReactiveProp3D
## Solid authored equipment. Keep the original segmented body, room ledger and
## hit receiver. The only dynamic colliders are the actual released components.
const PARTS := preload("res://src/world3d/ReactivePropParts3D.gd")
const PHYSICS := preload("res://src/world3d/ReactivePropDebris3D.gd")
const VAULT := "res://assets/art/environments/tower_zones/expedition/runtime/vault/"
const DURABILITY := {"locker_bank": 300, "data_core": 300, "cargo_rack": 200,
	"robot_arm": 150, "server_matrix_rack": 1}
const HEAVY_HIT := 100
const SPARK_SECONDS := 0.24
const SMOKE_SECONDS := 1.65
const FAILURE_DELAY := 0.96
const CARGO_DAMAGE := 17
const ARM_DAMAGE := 50
const MAX_DENTS := 8

var rng := RandomNumberGenerator.new()
var dents: Array[Dictionary] = []
var wreck: PHYSICS
var _point := Vector3.ZERO
var _incoming := Vector3.ZERO
var _elapsed := 0.0
var _next_puff := 0.0
var _last_sound := -100
var _armed := false
var _arm_hits := {}
var _landed := false
var _sparks := 0
var _puffs := 0
var _bursts := 0


static func bind_layout(root: Node3D, config: Dictionary) -> void:
	for child in root.get_children():
		if child.get_script() != null or child.get_meta("authored_slot_role", "") != "room_type_component":
			continue
		var id := str(child.get_meta("authored_instance_id", ""))
		if id.is_empty() or not child.has_node("ImportedModel") or not child.has_node("CollisionBody/Proxy00"):
			continue
		var slug := child.scene_file_path.get_base_dir().get_file()
		if slug not in DURABILITY or child.scene_file_path != VAULT + slug + "/env_vault_" + slug + "_root_top3d.tscn":
			continue
		var asset := "ENV-EXPEDITION-VAULT-" + slug.to_upper().replace("_", "-")
		if child.get_meta("asset_id", "") != asset or child.get_meta("authored_component_id", "") != asset:
			continue
		if slug == "data_core" and id in config.get("matrix_instances", []):
			slug = "server_matrix_rack"
		child.set_script(load("res://src/world3d/ReactiveVaultProp3D.gd"))
		child.prop_kind = slug


func _ready() -> void:
	# Do not run the bookcase setup: replacing these proxies with one bounding
	# box would make the empty space under the gripper bulletproof.
	max_hp = DURABILITY[prop_kind]
	current_hp = max_hp
	_visual = $ImportedModel
	_pivot = _visual
	_body = $CollisionBody
	_receiver = _body
	_body.set_script(RECEIVER)
	_body.set_meta("surface_hit_owner", self)
	_box = _visual_bounds(_visual, _visual.transform)
	if prop_kind == "server_matrix_rack":
		PARTS.matrix(self)
	else:
		# Pay the one-time surface partition cost while loading the room.
		# The shared mesh owns the cache. No physics bodies are created here.
		PARTS.split(self, prop_kind)
	set_meta("vault_reaction", true)
	add_to_group("reactive_prop_3d")
	set_physics_process(false)


func take_damage(amount: int, _critical := false, direction := Vector3.ZERO, _knockback := 0.0) -> void:
	take_hit_at(amount, direction, to_global(_box.get_center() + Vector3.BACK * _box.size.z * 0.5))


func take_hit_at(amount: int, direction: Vector3, point: Vector3) -> void:
	if amount <= 0 or _armed or wreck != null or not is_inside_tree() or not point.is_finite() or not direction.is_finite():
		return
	_incoming = direction.normalized() if not direction.is_zero_approx() else -global_basis.z.normalized()
	_point = to_local(point)
	current_hp = maxi(0, current_hp - amount)
	hit_count += 1
	match prop_kind:
		"locker_bank":
			# Single high-energy impact or sustained fire through the bookcase budget.
			if amount >= HEAVY_HIT or current_hp == 0:
				_arm("upper_burst")
			else:
				if dents.size() == MAX_DENTS:
					dents.pop_front()
				dents.append({"point": _point, "direction": (global_basis.inverse() * _incoming).normalized()})
				PARTS.dent(self, dents)
				state = "hit"
				_sound("combat.projectile.impact", point, -7.0)
		"cargo_rack":
			if state == "destabilized":
				state = "intact"
			shake_from_support(_incoming, amount)
			if current_hp == 0:
				_arm("destabilized")
		_:
			var arc := Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(0.48, 0.96), rng.randf_range(-0.37, 0.37))
			var contact := point - _incoming * 0.08
			_fx(VfxPool3D.FX01_FATE_LIGHTNING, contact, 0.86, {"end_position": contact + arc})
			_fx(VfxPool3D.FX01_METAL_SPARK_HIT, contact, 1.25, {"normal": -_incoming})
			_sound("combat.projectile.impact", contact, -6.0)
			_sparks += 1
			if state not in ["sparks", "smoke"]:
				_arm("sparks")
			_armed = current_hp == 0 and prop_kind != "server_matrix_rack"
	state_changed.emit(self)


func _arm(stage: String) -> void:
	_armed = true
	state = stage
	_elapsed = 0
	_next_puff = SPARK_SECONDS
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if wreck != null:
		if wreck.settle(delta):
			if prop_kind in ["robot_arm", "cargo_rack"]:
				state = "fallen"
			set_physics_process(false)
			state_changed.emit(self)
		return
	if state == "shaking":
		super._physics_process(delta)
		if state == "intact":
			state = "destabilized"
		return
	_elapsed += delta
	match state:
		"upper_burst":
			_release()
		"destabilized":
			# A brief spring response before the joints/support give way.
			_spring_speed += (-_spring * 120.0 - _spring_speed * 6.0) * delta
			_spring = (_spring + _spring_speed * delta).limit_length(0.13)
			_visual.rotation = _spring
			if _elapsed >= 0.31:
				_visual.rotation = Vector3.ZERO
				_release()
		"sparks", "smoke":
			if _elapsed < SPARK_SECONDS:
				return
			if state == "sparks":
				state = "smoke"
				PARTS.scorch(self)
				state_changed.emit(self)
			if _elapsed >= _next_puff and _elapsed < SPARK_SECONDS + SMOKE_SECONDS:
				_emit_smoke()
				_next_puff = _elapsed + 0.19
			if _armed and _elapsed >= FAILURE_DELAY:
				_release()
			elif _elapsed >= SPARK_SECONDS + SMOKE_SECONDS:
				state = "damaged"
				set_physics_process(false)
				state_changed.emit(self)


func _emit_smoke() -> void:
	var vent := Vector3(_point.x * 0.45, _box.end.y - 0.08, -0.1)
	if prop_kind == "robot_arm":
		vent = PARTS.AXLES[2] + Vector3.UP * 0.34
	var offsets: Array[Vector3] = []
	for i in 3:
		offsets.append(Vector3(rng.randf_range(-0.18, 0.18), i * 0.14, rng.randf_range(-0.2, 0.2)))
	_fx(VfxPool3D.FX01_BOOKCASE_LANDING_DUST, to_global(vent), rng.randf_range(1.1, 1.55),
		{"rising_smoke": true, "puff_offsets": offsets}, Color("465161"))
	_puffs += 1


func _release(saved: Dictionary = {}) -> void:
	var parts := PARTS.split(self, prop_kind, dents)
	if parts.is_empty():
		state = "damaged"
		set_physics_process(false)
		return
	_visual.visible = false
	# Remove the obsolete shapes, not just their disabled bit. Streaming
	# explicitly enables every surviving room shape when re-entering.
	match prop_kind:
		"locker_bank":
			var lower := _body.get_node("Proxy00") as CollisionShape3D
			var shape := lower.shape.duplicate() as BoxShape3D
			shape.size.y = PARTS.LOCKER_CUT
			lower.shape = shape
			lower.position.y = shape.size.y * 0.5
		"cargo_rack":
			_body.collision_layer = 0
		_:
			var keep := 3 if prop_kind == "robot_arm" else 1
			for i in range(keep, _body.get_child_count()):
				_body.get_child(i).queue_free()
	state = "falling" if prop_kind in ["cargo_rack", "robot_arm"] else "broken"
	wreck = PHYSICS.new()
	wreck.name = "ReleasedParts"
	wreck.set_meta("streamed_debris", true)
	add_child(wreck)
	wreck.contact.connect(_on_contact)
	wreck.release(parts, _body, _point, _incoming, rng, saved)
	set_physics_process(not wreck.settled)
	if wreck.settled and state == "falling":
		state = "fallen"
	if not saved.is_empty():
		return
	if prop_kind in ["data_core", "locker_bank"]:
		_burst(to_global(_box.get_center() + Vector3.UP * 0.5), 2.15 if prop_kind == "data_core" else 1.2)
	state_changed.emit(self)


func _on_contact(part: String, other: Node, point: Vector3, motion: Vector3) -> void:
	if part == "cargo":
		_burst(point + Vector3.UP * 0.30, 0.81)
	var actor := other as CharacterBody3D
	if other is EnemyHitVolume3D:
		actor = (other as EnemyHitVolume3D).owner_enemy as CharacterBody3D
	if actor != null and actor.has_method("take_damage") and (actor.is_in_group("player_3d") or actor.is_in_group("enemy_3d")):
		if part == "cargo":
			actor.call("take_damage", CARGO_DAMAGE, false, motion.normalized())
		elif prop_kind == "robot_arm" and not _landed and motion.y < -0.45:
			var key := "player" if actor.is_in_group("player_3d") else str(actor.call("get_persistent_id") if actor.has_method("get_persistent_id") else actor.get_path())
			if not _arm_hits.has(key):
				_arm_hits[key] = true
				actor.call("take_damage", ARM_DAMAGE, false, motion.normalized())
		return
	if part == "cargo" or _landed or motion.y > -0.6:
		return
	if prop_kind == "robot_arm" and (part == "upper_arm" or point.y > global_position.y + 1.1):
		return
	_landed = true
	_fx(VfxPool3D.FX01_BOOKCASE_LANDING_DUST, point, 1.15)
	_sound("combat.melee.heavy_impact", point, -4.0)


func _burst(point: Vector3, scale_factor: float) -> void:
	_bursts += 1
	_fx(VfxPool3D.FX01_VAULT_BURST, point, scale_factor, {"variation": rng.randf_range(0.0, 100.0)})
	_sound("enemy.explosion", point, -5.0 if scale_factor > 1.0 else -12.0)


func _sound(event: String, point: Vector3, volume: float) -> void:
	var now := Engine.get_physics_frames()
	if now - _last_sound < 4:
		return
	_last_sound = now
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.emit_event(event, {"source_position": point, "spatial_mode": "world_3d", "unit_size": 6.0, "volume_db": volume})


func _fx(id: StringName, point: Vector3, size: float, context := {}, color := Color.WHITE) -> void:
	var pool := get_tree().get_first_node_in_group("vfx_pool_3d") as VfxPool3D
	if pool != null:
		if id == VfxPool3D.FX01_BOOKCASE_LANDING_DUST and pool.active_count(id) >= 20:
			return
		if id == VfxPool3D.FX01_VAULT_BURST:
			context["skip_light"] = pool.active_count(id) >= 3
		pool.acquire(id, point, color, size, context)


func export_prop_state() -> Dictionary:
	var result := super.export_prop_state()
	var marks := []
	for dent in dents:
		marks.append([_vec(dent.point), _vec(dent.direction)])
	result.merge({"vault_schema": 1, "kind": prop_kind, "dents": marks, "point": _vec(_point),
		"incoming": _vec(_incoming), "armed": _armed, "elapsed": _elapsed, "landed": _landed,
		"arm_targets": _arm_hits.keys(), "parts": wreck.snapshot() if wreck != null else {}})
	return result


func restore_prop_state(data: Dictionary) -> void:
	if hit_count > 0 or data.get("kind") != prop_kind or data.get("vault_schema") != 1 or int(data.get("hits", 0)) <= 0:
		return
	hit_count = int(data.hits)
	current_hp = clampi(int(data.hp), 0, max_hp)
	_incoming = _array_vector(data.incoming)
	_point = _array_vector(data.point)
	_elapsed = float(data.elapsed)
	_next_puff = maxf(SPARK_SECONDS, _elapsed + 0.19)
	_landed = data.landed
	_armed = data.armed
	state = str(data.state)
	for key in data.arm_targets:
		_arm_hits[key] = true
	for pair in data.dents:
		dents.append({"point": _array_vector(pair[0]), "direction": _array_vector(pair[1])})
	if state in ["smoke", "damaged"]:
		PARTS.scorch(self)
	if not data.parts.is_empty():
		_release(data.parts)
	elif not dents.is_empty():
		PARTS.dent(self, dents)
	if wreck == null:
		if state == "shaking":
			state = "destabilized"
		set_physics_process(_armed or state in ["smoke", "sparks"])


static func _vec(v: Vector3) -> Array:
	return [v.x, v.y, v.z]
