extends Node3D
## Launch with isolated APPDATA, LOCALAPPDATA and an empty HARE_OUT.
const Pixel = preload("res://src/pixel/enemies/monster.gd")
const Rules = preload("res://src/pixel/enemies/skin_rules.gd")
const Scene = preload("res://assets/art/enemies/enemy_3d/enm_ecosystem_kit_root_top3d.tscn")
var out := OS.get_environment("HARE_OUT")
var cam := Camera3D.new()
var key := DirectionalLight3D.new()
var total := 0
var facing_checks := 0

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
	cam.position = Vector3(0,18,10)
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

var level := "expedition_01"

func get_expedition_run_id() -> String:
	return level

func get_expedition_level_id() -> String:
	return level

# Exercise the normal presentation update after a simulated change of AI heading.
# Every view stays parallel to both camera axes. Direction changes atlas cells only.
func _check_facing(e: Enemy3D) -> void:
	var sprite: Pixel = e.avatar._pixel
	var original := e.transform
	var front := sprite.mesh
	var rect: Array = Pixel.catalog[sprite.sprite_id].rect
	var uvs: PackedVector2Array = front.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var expected := Vector2(rect[0],rect[1]+rect[3])/Vector2(Pixel.ink.get_size())
	var faces := {}
	if sprite.sprite_id == "melee_chaser":
		assert(sprite.rig != null and uvs.size()==24)
	elif sprite.rig:
		assert(sprite.rig.data.profile==sprite.rig.profile and uvs.size()>=4)
	else:
		assert(uvs[0].is_equal_approx(expected),sprite.sprite_id)
		var verts: PackedVector3Array = front.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert(verts.size()==4 and is_equal_approx(verts[0].distance_to(verts[1])/verts[0].distance_to(verts[2]),float(rect[2])/float(rect[3])))
		for v in verts:
			assert(is_zero_approx(v.z))
	for step in 16:
		e.rotation.y = step*TAU/16.0
		e.avatar._process(0.0)
		sprite._process(0.0)
		assert(sprite.shadow.mesh == sprite.mesh,sprite.sprite_id)
		assert(sprite.global_basis.y.dot(cam.global_basis.y)>.9999,sprite.sprite_id)
		if sprite.rig:
			var face := sprite.rig.face
			faces[face] = true
			if step%2==0:
				assert(face==posmod(4+int(step/2),8),str(face))
			var packed := sprite.mesh.surface_get_arrays(0)
			var joints: PackedInt32Array = packed[Mesh.ARRAY_BONES]
			var atlas: PackedVector2Array = packed[Mesh.ARRAY_TEX_UV]
			var parts: Array = sprite.rig.data.faces[face].parts
			assert(atlas.size()==parts.size()*4)
			for i in parts.size():
				var part: Dictionary = parts[i]
				var origin := Vector2(part.box[0],part.box[3])+Vector2(face,part.joint+sprite.rig.row_offset)*float(sprite.rig.data.cell)
				assert(joints[i*16]==part.joint and (atlas[i*4]*sprite.rig.ink.get_size()).distance_to(origin)<.1)
		else:
			assert(sprite.mesh == front,sprite.sprite_id)
			for j in 6:
				assert(sprite.bones.get_bone_pose_scale(j)==Vector3.ONE and sprite.bones.get_bone_pose_rotation(j)==Quaternion.IDENTITY)
		assert(sprite.global_basis.x.dot(cam.global_basis.x) > .9999, sprite.sprite_id)
		facing_checks += 1
	if sprite.rig:
		assert(faces.size()==8)
	e.transform = original
	e.avatar._process(0.0)
	sprite._process(0.0)

func _check_shadow_source(sprite: Pixel) -> void:
	var shadow := sprite.shadow
	assert(shadow._pick() == key)
	shadow._process(0.0)
	assert(shadow._shade.get_shader_parameter("opacity") > 0.0)
	key.sky_mode = DirectionalLight3D.SKY_MODE_SKY_ONLY
	assert(shadow._pick() == null)
	# The previously selected sun must stop projecting before the next scan.
	shadow._process(0.0)
	assert(shadow._shade.get_shader_parameter("opacity") == 0.0)
	assert(shadow._foot.is_visible_in_tree())
	key.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	shadow._process(0.0)
	assert(shadow._shade.get_shader_parameter("opacity") > 0.0)

func _run() -> void:
	var ids := Enemy3D.PROFILES.keys()+Enemy3D.CRT.PROFILES.keys()+MonsterVariants.all_variant_ids()
	for row in EliteContentCatalog.get_all():
		if row.deployment_status==EliteContentCatalog.DEPLOYED:
			ids.append(row.elite_id)
	for row in BossContentCatalog.CONTENT.values():
		ids.append(row.boss_content_id)
	ids.append("boss_monitor002")
	var tested := 0
	var bound := {}
	var index: Dictionary = {}
	var path_ensemble := Pixel.DATA+"ensemble/index.json"
	if FileAccess.file_exists(path_ensemble):
		index = JSON.parse_string(FileAccess.get_file_as_string(path_ensemble))
	for stage in ["expedition_01","expedition_03","expedition_00"]:
		level = stage
		for id in ids:
			if stage=="expedition_03" and not Rules.MANOR.has(id): continue
			if stage=="expedition_00" and id!="boss_monitor002": continue
			var e := _spawn(id)
			var hull := e.collision_shape.shape
			var hp := e.current_hp
			await get_tree().process_frame
			await get_tree().process_frame
			var p: Pixel = e.avatar._pixel
			if stage=="expedition_00":
				assert(p==null and e.avatar.get_animated_boss_root() is MonitorBossPresentation)
			else:
				var expect := Rules.resolve(id,stage,false)
				assert(p and p.sprite_id==expect and p.skin.get_bind_count()==6 and p.mesh.get_surface_count()==1 and p.shadow.mesh==p.mesh,str(id))
				assert(e.current_hp==hp and e.collision_shape.shape==hull)
				if index.has(expect):
					assert(p.rig and p.rig.data==index[expect],expect)
					bound[expect] = true
				if tested == 0:
					_check_shadow_source(p)
				_check_facing(e)
				e.avatar.flash_hit(true,true)
				assert(p.hurt>0.)
				if id in ["elite_arms_taker","boss_monitor002"]:
					assert(e.get_animated_hit_volumes().size()==4)
					print("HIT_VOLUMES ",id," ",e.get_animated_hit_volumes().size())
				if id in ["elite_arms_taker","boss_monitor002","melee_chaser","egt_gripmaster","egt_bullet_kin","crt_orb"]:
					p.hurt = 0.
					await get_tree().process_frame
					await _capture()
			tested += 1
			e.queue_free()
			await get_tree().process_frame
	# Pixel sheets must still drive both dialogue speakers without a 3D actor.
	for id in ["player","boss_monitor002","npc_base99_green"]:
		var portrait := DialoguePortrait3D.new()
		add_child(portrait)
		assert(portrait.configure(DialoguePortraitCatalog.resolve({"speaker_id":id})))
		assert(portrait.texture is AtlasTexture)
		portrait.queue_free()
	var archive := preload("res://scenes/MonsterArchiveMenu.tscn").instantiate()
	add_child(archive)
	archive._show_preview(EliteRosterService.get_record("elite_arms_taker"))
	await get_tree().process_frame
	assert(archive._preview_model is Pixel)
	await _capture()
	archive.queue_free()
	const Warm := preload("res://src/enemy3d/EnemyWarmup.gd")
	var path := EnemyAvatar3D.formal_normal_scene_path_for("crt_orb")
	var hold: Array[Resource] = [load(path)]
	var verdict: Dictionary = await Warm.warm_normal_first_draw(self,Vector2i(360,240),{path:"melee_chaser"},hold)
	print("PREWARM ",verdict)
	assert(verdict.completed)
	const Queue := preload("res://src/world3d/WorldPresentationQueue3D.gd")
	var reserve := Queue.new()
	reserve.name = Queue.NODE_NAME
	add_child(reserve)
	assert(reserve.prepare_normal_model(path))
	assert(reserve.prepare_crt("crt_shooter"))
	var pooled := _spawn("melee_chaser")
	assert(pooled.avatar._pixel.sprite_id == "melee_chaser")
	pooled.configure_from_enemy_data({"enemy_type":"crt_shooter"},null,true)
	assert(pooled.avatar.has_crt_visual())
	_check_facing(pooled)
	assert(reserve._crt_borrowed==1)
	pooled.avatar.sample_crt_visual("off",0.)
	assert(pooled.avatar._pixel.power==0.)
	pooled.avatar.sample_crt_visual("active",0.)
	assert(pooled.avatar._pixel.power==1.)
	pooled.avatar.begin_crt_death(true)
	assert(not pooled.avatar.sample_crt_death(.49))
	assert(pooled.avatar.sample_crt_death(1.5))
	pooled.queue_free()
	reserve.queue_free()
	print("PIXEL_POOL_OK")
	var mimic := Scene.instantiate() as Enemy3D
	mimic.stage_configure_after_ready()
	add_child(mimic)
	mimic.configure_from_enemy_data({"enemy_type":"egt_mimic","chest_mimic":true},null,true)
	mimic.chest_mimic_combat.ensure_visual()
	assert(mimic.avatar.visible and mimic.avatar._pixel.sprite_id=="egt_mimic")
	mimic.queue_free()
	var snake := preload("res://src/world3d/Expedition02SerpentSkin3D.gd").new()
	add_child(snake)
	var segments := PackedVector3Array()
	for i in snake.SPINE:
		segments.append(Vector3(0.,0.,float(i)))
	snake.pose(segments,true,false,Vector3(1,1,0),true,0.,.2)
	assert(snake._nurse.visible and snake._serpent.visible and snake._serpent.skin != null)
	if index.has("serpent_rider"):
		assert(snake._rider!=null and snake._rider.rig!=null)
		for heading in 8:
			snake.ride_pose(Vector3(sin(heading*PI/4.),0.,cos(heading*PI/4.)),.23,.4,0.,.2)
			await get_tree().process_frame
			await _capture()
			assert(snake._rider.rig.face==heading)
			var loc := snake._rider.to_global(Vector3(0.,snake._rider.body_height*.5+.012,-2.1285))
			assert(loc.distance_to(snake._rig.to_global(snake._rig.get_bone_global_pose(snake.RIDER).origin))<.002)
		print("PIXEL_RIDER_OK views=8")
	await get_tree().process_frame
	await _capture()
	snake.queue_free()
	print("PIXEL_FIXED_FACING ",facing_checks)
	assert(facing_checks==93*16)
	print("PIXEL_BOUND ",bound.size())
	print("PIXEL_LIVE ",tested)
	get_tree().quit(0 if tested == 93 else 1)
