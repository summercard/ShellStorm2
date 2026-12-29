extends Node3D
## Launch with isolated APPDATA, LOCALAPPDATA and an empty HARE_OUT.
const Pixel = preload("res://tests/cyber_hare/monster.gd")
const Cast = preload("res://tests/cyber_hare/cast.gd")
const Scene = preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d.tscn")
var mode := OS.get_environment("HARE_MODE")
var out := OS.get_environment("HARE_OUT")
var cam := Camera3D.new()
var key := DirectionalLight3D.new()
var total := 0

func _ready() -> void:
	var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	if not OS.get_user_data_dir().replace("\\","/").simplify_path().begins_with(app+"/") or not app.contains("HareProof") or not out.is_absolute_path() or DisplayServer.get_name()=="headless":
		get_tree().quit(2)
		return
	Pixel.load_bank()
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().scaling_3d_scale = 1
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.20
	cam.position = Vector3(0,7.4,10)
	cam.look_at(Vector3(0,.7,0))
	cam.current = true
	add_child(key)
	key.light_color = Color("fff1dc")
	key.light_energy = 5.2
	key.rotation_degrees = Vector3(-47,-26,0)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(55,55)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode unshaded;
varying vec2 p;
void vertex(){p=VERTEX.xz;}
void fragment(){
	vec2 f=abs(fract(p*2.+.5)-.5);
	float g=1.-smoothstep(.001,.007,min(f.x,f.y));
	vec3 c=mix(vec3(.037,.068,.105),vec3(.005,.009,.022),smoothstep(.5,6.2,length(p)));
	ALBEDO=c+vec3(.009,.015,.021)*g;
}"""
	floor_mesh.material_override=m
	add_child(floor_mesh)
	call_deferred("_run")

func _capture() -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if im.save_jpg(out.path_join("%04d.jpg"%total),.98)!=OK:
		get_tree().quit(3)
	total += 1

func _run() -> void:
	var ids := Enemy3D.PROFILES.keys()+Enemy3D.CRT.PROFILES.keys()+MonsterVariants.all_variant_ids()
	for entry in EliteContentCatalog.get_all():
		if entry.deployment_status==EliteContentCatalog.DEPLOYED:
			ids.append(entry.elite_id)
	for entry in BossContentCatalog.CONTENT.values():
		ids.append(entry.boss_content_id)
	ids.append(BossContentCatalog.MONITOR_PROFILE.boss_content_id)
	for id in ids:
		if not Pixel.catalog.has(id):
			push_error("Not mapped: "+str(id))
			get_tree().quit(3)
			return
	print("INK_CATALOG ",ids.size()," sprites=",Pixel.catalog.size())
	if mode=="overhead":
		await _verify_overhead(ids)
		return
	if mode=="routes":
		await _verify_routes(ids)
		return
	if mode=="verify":
		await _verify(ids)
		return
	var order := Pixel.catalog.keys().slice(0,58)
	assert(ids.size()==58)
	for id in ids:
		assert(order.has(id),str(id))
	for page in 6:
		var actors: Array[Pixel] = []
		for slot in mini(10,order.size()-10*page):
			var id: String = order[page*10+slot]
			var rect: Array = Pixel.catalog[id].rect
			var sprite := Pixel.new()
			add_child(sprite)
			var shift := 1. if page==5 and slot<3 else 0.
			var col := (slot if slot<3 else slot-3) if page==5 else slot%5
			var row := int(slot>=3) if page==5 else int(slot/5)
			sprite.position = Vector3((col+shift-2)*1.77,0.,-1.67+row*3.70)
			sprite.bind_sprite(id,minf(1.39,1.44*float(rect[3])/rect[2]))
			sprite.shadow.forced_light=key
			sprite.t=slot*.27
			sprite.gait=slot*.6
			actors.append(sprite)
		for j in 3:
			await get_tree().process_frame
		for frame in (3 if mode=="smoke" else 102):
			var a := frame/101.
			key.rotation_degrees.y = -26.+34.*a
			for sprite in actors:
				sprite.motion = smoothstep(0.,.22,a)*(1.-smoothstep(.52,.68,a))
				sprite.attack = sin(PI*clampf((a-.67)/.24,0.,1.))
			await _capture()
		for p in actors:
			p.queue_free()
		await get_tree().process_frame
	print("INK_GALLERY ",total)
	get_tree().quit(0)

func _verify(ids: Array) -> void:
	var layer := Cast.new()
	add_child(layer)
	var tested := {}
	for id in ids:
		var e := _spawn(id)
		var hull := e.collision_shape.shape
		var hp := e.current_hp
		layer._process(0.)
		await get_tree().process_frame
		if not layer.linked.has(e):
			push_error("No sprite on "+str(id))
			get_tree().quit(4)
			return
		var p: Pixel = layer.linked[e]
		var ok: bool = p.sprite_id==id and p.skin.get_bind_count()==6 and p.mesh.get_surface_count()==1 and p.shadow.mesh==p.mesh and e.current_hp==hp and e.collision_shape.shape==hull
		for g in e.avatar.find_children("*","GeometryInstance3D",true,false):
			if g.name!="StateVFX" and g.layers!=0:
				print("UNMASKED ",g.get_path())
				ok=false
		if not ok:
			push_error("Mismatch for %s, got %s"%[id,p.sprite_id])
			get_tree().quit(4)
			return
		cam.size=maxf(2.,p.body_height*1.65)
		cam.position=Vector3(0,6.7+p.body_height*.55,10.)
		cam.look_at(Vector3(0,p.body_height*.55,0.))
		tested[id]=true
		await _capture()
		e.queue_free()
		await get_tree().process_frame
	print("INK_VERIFIED ",tested.size()," rendered=",total," retained=",layer.linked.size()," misses=",layer.misses)
	get_tree().quit(0 if tested.size()==58 and total==58 and layer.linked.is_empty() and layer.misses.is_empty() else 6)

func _spawn(id: String) -> Enemy3D:
	var data := {"enemy_type":id,"crt_start_powered":true,"body_presentation_required":true}
	if id.begins_with("elite_"):
		var row := EliteContentCatalog.get_by_id(id)
		data.merge(row)
		data["enemy_type"]=row.base_enemy_id
		data["is_elite"]=true
		data["elite_level"]=1
	elif id.begins_with("boss_"):
		data["enemy_type"]="boss"
		data["boss_content_id"]=id
	var e := Scene.instantiate() as Enemy3D
	e.stage_configure_after_ready()
	add_child(e)
	e.configure_from_enemy_data(data,null,true)
	e.set_physics_process(false)
	return e

func _verify_routes(ids: Array) -> void:
	var rules := preload("res://tests/cyber_hare/skin_rules.gd")
	var skins := {}
	var layer := Cast.new()
	add_child(layer)
	var expected_count := 0
	for id in ids:
		if not str(id).begins_with("egt_") and id != "elite_arms_taker":
			continue
		if not rules.MANOR.has(id):
			_fail("No manor rule: "+str(id))
			return
		var sprite: String = rules.MANOR[id]
		if not Pixel.catalog.has(sprite) or skins.has(sprite):
			_fail("Missing or duplicate sprite: "+sprite)
			return
		skins[sprite]=true
		expected_count+=1
		var e := _spawn(id)
		var hull := e.collision_shape.shape
		var hp := e.current_hp
		for level in ["expedition_03","expedition_01"]:
			layer.level_id=level
			layer._process(0.)
			await get_tree().process_frame
			var p: Pixel = layer.linked.get(e)
			var target: String = sprite if level=="expedition_03" else str(id)
			if not p or p.sprite_id!=target or e.collision_shape.shape!=hull or e.current_hp!=hp or p.skin.get_bind_count()!=6:
				_fail("Incorrect skin or gameplay: "+target)
				return
			if level=="expedition_03":
				cam.size=maxf(2.,p.body_height*1.8)
				cam.look_at(p.global_position+Vector3.UP*p.body_height*.47)
				await _capture()
			layer.sync_next=true
		e.queue_free()
		await get_tree().process_frame
	if expected_count != rules.MANOR.size() or not layer.misses.is_empty():
		_fail("Manor coverage mismatch")
		return
	# Exercise appearance changes on one living monitor, including restoration.
	layer.level_id = "expedition_00"
	var monitor := _spawn("boss_monitor002")
	monitor.rotation.y=PI
	var hp := monitor.current_hp
	var hull := monitor.collision_shape.shape
	var original := {}
	for g in monitor.avatar.find_children("*","GeometryInstance3D",true,false):
		if g.name != "StateVFX":
			original[g] = g.layers
	if original.is_empty():
		_fail("No monitor geometry")
		return
	cam.size = monitor.get_world_body_height()*1.8
	cam.look_at(monitor.global_position+Vector3.UP*monitor.get_world_body_height()*.5)
	for level in ["expedition_00","expedition_01","expedition_03","99","expedition_00"]:
		layer.level_id=level
		layer.sync_next=true
		layer._process(0.)
		await get_tree().process_frame
		var native: bool = level=="expedition_00"
		var p: Pixel = layer.linked.get(monitor)
		if (native and p) or (not native and (not p or p.sprite_id!="boss_monitor002")) or hp!=monitor.current_hp or hull!=monitor.collision_shape.shape:
			_fail("Monitor route: "+str(level))
			return
		for g in original:
			if g.layers!=(original[g] if native else 0):
				_fail("Monitor visibility: "+str(g))
				return
		print("INK_MONITOR ",level," native=",native," geometry=",original.size()," frame=",total)
		await _capture()
	monitor.queue_free()
	await get_tree().process_frame
	if not layer.misses.is_empty() or not layer.linked.is_empty() or not layer.masked.is_empty():
		_fail("Residual links or misses")
		return
	print("INK_ROUTES verified=",expected_count," unique=",skins.size()," monitor=5 misses=0")
	get_tree().quit(0)

func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(7)

func _verify_overhead(ids: Array) -> void:
	var required := ids.duplicate()
	required.append_array(Cast.Skins.MANOR.values())
	for id in required:
		if not Pixel.catalog.has(id) or not Pixel.catalog[id].has("rear"):
			_fail("Missing overhead pair: "+str(id))
			return
	var pairs := 0
	var cases := 0
	for id in Pixel.catalog:
		var row: Dictionary = Pixel.catalog[id]
		if not row.has("rear"):
			continue
		var p := Pixel.new()
		add_child(p)
		p.bind_sprite(id,1.23)
		var ref: PackedVector3Array
		for view in 4:
			p.rear = view >= 2
			p.flip = view % 2 == 1
			p._process(0.)
			p.shadow._process(0.)
			var arrays := p.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			if view == 0:
				ref = v
			var span := v[-1]-v[0]
			var projected := span.y*cos(PI/3.) - span.z*sin(PI/3.)
			var r: Array = row.rear if p.rear else row.rect
			var expected := Vector2(r[0]+(r[2] if p.flip else 0),r[1]+r[3])
			if not is_equal_approx(projected,p.body_height) or not is_zero_approx(v[0].z+v[-1].z) or v[0].z <= 0. or v[0].y<0.:
				_fail("Projection mismatch: "+str(id))
				return
			if v!=ref or p.shadow.mesh!=p.mesh or (uv[0]*Pixel.ink.get_size()).distance_to(expected)>.01:
				_fail("Footprint, shadow or UV mismatch: "+str(id))
				return
			cases+=1
		pairs+=1
		p.queue_free()
		if pairs%10==0:
			await get_tree().process_frame
	print("INK_OVERHEAD pairs=",pairs," views=",cases)
	get_tree().quit(0 if pairs==90 and cases==360 else 6)
