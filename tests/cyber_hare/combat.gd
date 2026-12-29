extends "res://tests/verification/record_exp01_low_wall_gameplay.gd"
## Reuse the production loading screen, doorway interaction and combat input replay.
## Launch with isolated APPDATA + LOCALAPPDATA, --fixed-fps 30 and an empty HARE_OUT.

const HARE := "res://tests/cyber_hare/hare.gd"
var out := ""
var frames := 0
var hits := 0
var kills := 0
var damage := 0
var watched := {}
var recording := false
var rigged := false
var cast_layer: Node
var visual: MeshInstance3D
var reload_active := false

func _ready() -> void:
	out = OS.get_environment("HARE_OUT")
	var app := OS.get_environment("APPDATA").replace("\\", "/").simplify_path()
	var local := OS.get_environment("LOCALAPPDATA").replace("\\", "/").simplify_path()
	if app.is_empty() or app != local or not out.is_absolute_path() or FileAccess.file_exists(out.path_join("0000.jpg")):
		_finish(2, "isolate user data and give a fresh absolute HARE_OUT")
		return
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		_finish(2, "cannot create capture directory")
		return
	process_priority = 1000
	OS.set_environment("SS2_GAMEPLAY_VIDEO_ISOLATION", app)
	super._ready()

func _process(_delta: float) -> void:
	if not recording:
		return
	# Override the presentation FOV after the game's camera feedback pass.
	var walk := smoothstep(48.0, 97.0, float(frames))
	var close := smoothstep(204.0, 248.0, float(frames))
	player.camera.fov = 17.5 + 21.0 * walk + 6.5 * close
	if frames>=187:
		var sight := player.camera.global_rotation
		sight.x = lerpf(sight.x,deg_to_rad(-53.5),smoothstep(187.,215.,float(frames)))
		player.camera.global_rotation = sight

func _pause(seconds: float, target: Vector3) -> void:
	if not recording:
		# Finish the arrival effect and let the follow camera take over.
		player._mobile_input_available = true
		target = player.global_position + Vector3(2.1, 0.0, 3.0)
		await super._pause(4.0, target)
		var camera := player.camera
		print("HARE_CAMERA fov=", camera.fov, " projection=", camera.projection, " size=", camera.size,
			" offset=", camera.global_position - player.global_position)
		await super._pause(0.15, target)
		recording = true
		RenderingServer.frame_post_draw.connect(_capture)
		print("HARE_BEGIN weapon=", player.get_weapon_snapshot().get("gun_id"), " hp=", player.current_hp)
		await super._pause(1.0, target)
		if ResourceLoader.exists(HARE) and OS.get_environment("HARE_BASELINE") != "1":
			var rig: Node = load(HARE).new()
			var capsule := player.get_node("VirtualCollisionCapsule") as CollisionShape3D
			var shape := capsule.shape
			visual = rig
			player.add_child(rig)
			cast_layer = preload("res://tests/cyber_hare/cast.gd").new()
			add_child(cast_layer)
			assert(not player.avatar.visible and shape==capsule.shape and not capsule.disabled)
			print("HARE_CAPSULE height=",shape.height," radius=",shape.radius)
			player.weapon.shot_fired.connect(_on_shot)
			rigged = true
			print("HARE_SWITCH frame=", frames)
	await super._pause(seconds, target)

func _set_move(direction: Vector3) -> void:
	# Close in by walking on the real left stick so both sides stay on camera.
	if crossed and frames>=269 and frames<480:
		var nearest := super._nearest_enemy("room_01")
		if nearest:
			var delta := nearest.global_position-player.global_position
			delta.y = 0.
			if delta.length()>3.4:
				super._set_move(delta)
				return
			super._set_move(Vector3(-delta.z,0.,delta.x))
			return
	super._set_move(direction)

func _aim(target: Vector3) -> void:
	# Feed the game's virtual right stick so the OS mouse is left alone.
	var z := player.camera.global_basis.z
	var back := Vector2(z.x, z.z).normalized()
	var right := Vector2(back.y, -back.x)
	var offset := target - player.global_position
	var aim := Vector2(offset.x, offset.z).normalized()
	player._on_mobile_face_direction(Vector2(aim.dot(right), aim.dot(back)))
	# Mirror the same replay trigger onto the virtual stick. Window focus
	# can suppress the desktop mouse path while the stick is in use.
	if Input.is_action_pressed("shoot") and crossed:
		player._on_mobile_shoot_pressed()
	else:
		player._on_mobile_shoot_released()

func _on_shot(_n: int) -> void:
	print("HARE_SHOT frame=",frames," face=",visual.get("face")," muzzle=",player.weapon.muzzle_global_position())

func _capture() -> void:
	if not recording:
		return
	if reload_active!=player.is_reloading():
		reload_active=player.is_reloading()
		print("HARE_RELOAD frame=",frames," active=",reload_active)
	var img := get_viewport().get_texture().get_image()
	if img == null or img.save_jpg(out.path_join("%04d.jpg" % frames), 0.96) != OK:
		_finish(2, "frame readback or write failed")
		return
	if frames % 60 == 0:
		print("HARE_FRAME ", frames, " size=", img.get_size(), " pos=", player.global_position, " fov=", player.camera.fov,
			" ammo=", player.weapon.current_ammo if player.weapon != null else -1, " hits=", hits, " kills=", kills)
	frames += 1

func _nearest_enemy(room_id: String) -> Enemy3D:
	for node in get_tree().get_nodes_in_group("enemy_3d"):
		var enemy := node as Enemy3D
		if enemy == null or enemy.room_id != room_id or watched.has(enemy.get_instance_id()):
			continue
		watched[enemy.get_instance_id()] = enemy.current_hp
		enemy.health_changed.connect(_health)
		enemy.killed.connect(_killed)
	return super._nearest_enemy(room_id)

func _health(enemy: Enemy3D, current: int, _maximum: int) -> void:
	var id := enemy.get_instance_id()
	var loss := int(watched[id]) - maxi(current, 0)
	if loss > 0:
		hits += 1
		damage += loss
		print("HARE_DAMAGE frame=", frames, " hp_lost=", loss, " hp=", current)
	watched[id] = current

func _killed(_enemy: Enemy3D, _loot: Dictionary) -> void:
	kills += 1
	print("HARE_KILL frame=", frames)

func _finish(code: int, result: String) -> void:
	recording = false
	if cast_layer:
		print("INK_RESULT ",cast_layer.kinds," misses=",cast_layer.misses)
		if cast_layer.misses.size()>0 or cast_layer.kinds.is_empty():
			code = 3
	print("HARE_RESULT frames=", frames, " rigged=", rigged, " enemies=", watched.size(),
		" damage_events=", hits, " damage=", damage, " kills=", kills, " shots=", shots)
	if code == 0 and (not crossed or shots == 0 or hits == 0 or (not rigged and OS.get_environment("HARE_BASELINE")!="1")):
		super._finish(3, "missing door crossing, ammo spent or enemy damage")
		return
	super._finish(code, result)
