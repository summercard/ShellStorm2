extends Node
## Install inside a test scene only. Keep real enemies, original sockets,
## telegraphs, health bars and hit proxies. Never suppress an unmapped body.
const Pixel = preload("res://tests/cyber_hare/monster.gd")
const Special = preload("res://tests/cyber_hare/special.gd")
const Skins = preload("res://tests/cyber_hare/skin_rules.gd")
# Explicit fallback for a detached verification scene.
var level_id := ""
var linked := {}
var masked := {}
var kinds := {}
var misses := {}
var sync_next := true

func _ready() -> void:
	process_priority = 90
	Pixel.load_bank()
	get_tree().node_added.connect(_added)
	get_tree().node_removed.connect(_removed)
	var special := Special.new()
	special.scope = get_tree().root
	add_child(special)
	_process(0.)

func _exit_tree() -> void:
	for geo in masked:
		if is_instance_valid(geo):
			geo.layers = masked[geo]
	for e in linked:
		if is_instance_valid(e) and is_instance_valid(linked[e]):
			linked[e].queue_free()
			if e.health_changed.is_connected(_hit):
				e.health_changed.disconnect(_hit)

static func visual_height(id: String, height: float) -> float:
	return Skins.height(id, height, Pixel.catalog.get(id, {}))

static func lookup(e: Enemy3D) -> String:
	if e.elite_id!="" and Pixel.catalog.has(e.elite_id):
		return e.elite_id
	if e.enemy_kind=="boss":
		var id := str(e.enemy_data.get("boss_content_id",""))
		if not id.is_empty():
			return id
	return e.enemy_kind

func _level_for(e: Enemy3D) -> String:
	var owner_node := e.get_parent()
	while owner_node:
		if owner_node is TowerDescent3D:
			var tower := owner_node as TowerDescent3D
			var run := tower.get_expedition_run_id()
			return run if not run.is_empty() else tower.get_expedition_level_id()
		owner_node = owner_node.get_parent()
	return level_id

func _restore(e: Enemy3D) -> void:
	if not linked.has(e):
		return
	for g in e.find_children("*", "GeometryInstance3D", true, false):
		if masked.has(g):
			g.layers = masked[g]
			masked.erase(g)
	var pixel: Pixel = linked[e]
	linked.erase(e)
	if is_instance_valid(pixel):
		pixel.hide()
		pixel.queue_free()
	if e.health_changed.is_connected(_hit):
		e.health_changed.disconnect(_hit)

func _added(node: Node) -> void:
	if node is Enemy3D:
		sync_next = true
	elif node is GeometryInstance3D:
		var parent := node.get_parent()
		while parent and not (parent is Enemy3D or parent is Pixel):
			parent = parent.get_parent()
		if parent is Enemy3D and linked.has(parent):
			_mask(node,parent)

func _removed(node: Node) -> void:
	if node is Enemy3D and linked.has(node):
		if is_instance_valid(linked[node]):
			linked[node].queue_free()
		linked.erase(node)
		if node.health_changed.is_connected(_hit):
			node.health_changed.disconnect(_hit)
	elif masked.has(node):
		node.layers = masked[node]
		masked.erase(node)

func _mask(geo: GeometryInstance3D, e: Enemy3D) -> void:
	if geo.name == "StateVFX" or not is_instance_valid(e.avatar):
		return
	var body := e.avatar.is_ancestor_of(geo)
	if not body and e.chest_mimic_combat:
		var mimic: Node = e.chest_mimic_combat.visual
		body = is_instance_valid(mimic) and (mimic==geo or mimic.is_ancestor_of(geo))
	if body:
		if not masked.has(geo):
			masked[geo] = geo.layers
		geo.layers = 0

func _hit(e: Enemy3D, hp: int, _max_hp: int) -> void:
	if linked.has(e):
		var pixel: Pixel = linked[e]
		if hp < int(pixel.get_meta("hp",hp)):
			pixel.hurt = .93
		pixel.set_meta("hp",hp)

func _bind(e: Enemy3D, id: String) -> void:
	var size := visual_height(id,e.get_world_body_height())
	var pixel: Pixel = linked.get(e)
	if not pixel:
		pixel = Pixel.new()
		pixel.name = "InkSkin"
		e.add_child(pixel)
		pixel.top_level = true
		pixel.global_position = e.global_position
		linked[e] = pixel
		e.health_changed.connect(_hit)
	pixel.set_meta("hp",e.current_hp)
	var original_shape := e.collision_shape.shape
	var hp := e.current_hp
	pixel.bind_sprite(id,size)
	pixel.flying = Pixel.flies(e.enemy_kind) or float(Pixel.catalog[id].get("hover", 0.)) > 0.
	assert(original_shape==e.collision_shape.shape and hp==e.current_hp)
	for g in e.find_children("*","GeometryInstance3D",true,false):
		_mask(g,e)
	kinds[id] = int(kinds.get(id,0))+1
	print("INK_BIND ",id," height=",size," room=",e.room_id," profile=",lookup(e)," level=",_level_for(e))

func _process(dt: float) -> void:
	if sync_next or Engine.get_process_frames()%12==0:
		sync_next = false
		for e in get_tree().get_nodes_in_group("enemy_3d"):
			if e is Enemy3D and is_instance_valid(e.avatar) and not e.is_queued_for_deletion():
				var id := Skins.resolve(lookup(e), _level_for(e), e.enemy_kind == "boss")
				if id.is_empty():
					_restore(e)
					continue
				if not Pixel.catalog.has(id):
					_restore(e)
					if not misses.has(id):
						misses[id]=true
						push_error("Missing enemy pixel entry "+id)
					continue
				if not linked.has(e) or linked[e].sprite_id!=id or absf(linked[e].body_height-visual_height(id,e.get_world_body_height()))>.005:
					_bind(e,id)
	var cam := get_viewport().get_camera_3d()
	for body in linked:
		var e := body as Enemy3D
		var pixel: Pixel = linked[e]
		pixel.visible = e.is_visible_in_tree() and (e.avatar.visible or e.chest_mimic_combat!=null)
		if not pixel.visible:
			continue
		var elevation := clampf(e.global_position.y - e._home_position.y, 0., 3.) if e._home_initialized else 0.
		var hover := maxf(0., float(Pixel.catalog[pixel.sprite_id].get("hover", 0.)) - elevation)
		pixel.global_position = e.global_position + Vector3.UP * hover
		pixel.shadow.ground_drop = hover + (elevation if e.enemy_kind.begins_with("egt_") else 0.)
		if cam:
			var direction := -e.global_basis.z.normalized()
			var side := direction.dot(cam.global_basis.x)
			var away := direction.dot(cam.global_basis.x.cross(Vector3.UP))
			# Use separate enter/exit thresholds to avoid flicker while strafing.
			if absf(away)>.16:
				pixel.rear = away < 0.
			if absf(side)>.09:
				pixel.flip = side<0.
		pixel.motion = clampf(Vector2(e.velocity.x,e.velocity.z).length()*.46,0.,1.)
		pixel.attack = move_toward(pixel.attack,1. if e.ai_state=="attack" else (.52 if e.ai_state=="telegraph" else 0.),dt*8.)
		pixel.warning = (.47+.37*sin(pixel.t*15.)) if e.ai_state in ["telegraph","death_warning"] else 0.
		pixel.fall = move_toward(pixel.fall,1. if e.ai_state in ["dead","defeated"] else 0.,dt*3.)
		pixel.power = 1.
		if e._crt_power_phase=="off":
			pixel.power=.0
		elif e._crt_power_phase=="boot":
			pixel.power=clampf(e._crt_boot_elapsed/1.5,.08,1.)
