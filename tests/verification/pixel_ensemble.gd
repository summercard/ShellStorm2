extends "res://tests/verification/pixel_enemies.gd"
## Exercise every authored row, including reserved skins without a spawn profile.
## Separate pixel_enemies covers the ordinary live alias, CRT, boss and pool routes.
const VIEW_NAMES := ["S","SE","E","NE","N","NW","W","SW"]
const PROFILES := ["biped","gunner","heavy","wing","crawler","machine","wheel","mimic"]
var observed := {}
var samples := 0
var kills := 0

func _run() -> void:
	var path := Pixel.DATA+"ensemble/index.json"
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(not index.is_empty())
	cam.size = 5.2
	key.light_energy = 5.
	var ids := index.keys()
	var textures := {}
	var total_parts := 0
	for first in range(0,ids.size(),15):
		var group: Array[Pixel] = []
		for n in range(first,mini(first+15,ids.size())):
			var id: String = ids[n]
			var desc: Dictionary = index[id]
			var sprite := Pixel.new()
			add_child(sprite)
			group.append(sprite)
			sprite.position = Vector3((float(n%5)-2.)*1.77,0.,(floorf(float(n-first)/5.)-1.)*1.88)
			sprite.bind_sprite(id,1.2)
			sprite.set_process(false)
			assert(sprite.rig and sprite.rig.profile==desc.profile,id)
			assert(PROFILES.has(desc.profile),id+" unknown profile")
			assert(sprite.rig.data==desc and sprite.rig.row_offset==int(desc.row)*6)
			assert(sprite.rig.ink.resource_path==Pixel.DATA+"ensemble/"+desc.page+".png")
			assert(sprite.rig.normal.resource_path==Pixel.DATA+"ensemble/"+desc.page+"_n.png")
			var tex_key := str(desc.page,"/",desc.row)
			assert(not textures.has(tex_key),tex_key+" reused by another skin")
			textures[tex_key] = true
			observed[desc.profile] = true
			for face in 8:
				total_parts += _sample_view(sprite,face,desc.faces[face])
			print("ENSEMBLE_BIND ",id," ",desc.profile," ",tex_key)
		for view in [0,1,2,4,5]:
			for sprite in group:
				sprite.heading = Vector3(sin(view*PI/4.),0.,cos(view*PI/4.))
				sprite.motion = .8 if view==5 else 0.
				sprite.rig.sync_action("telegraph" if view==1 else "idle",.26,.36,.3,0.,0.)
				sprite._process(.4)
			await _capture()
		for sprite in group:
			sprite.queue_free()
		await get_tree().process_frame
	assert(samples==ids.size()*8)
	if index.has("ranged_caster"):
		await _live_ranged()
	print("PIXEL_ENSEMBLE_OK skins=",ids.size()," views=",samples," pieces=",total_parts,
			" profiles=",observed.size()," captures=",total)
	get_tree().quit(0)

func _sample_view(sprite: Pixel, view: int, frame: Dictionary) -> int:
	var rig := sprite.rig
	assert(frame.label==VIEW_NAMES[view])
	sprite.heading = Vector3(sin(view*PI/4.),0.,cos(view*PI/4.))
	rig.sync_action("idle",0.,0.,0.,0.,0.)
	sprite._process(.31)
	assert(rig.face==view and sprite.shadow.mesh==sprite.mesh)
	assert(sprite.shadow.skin==sprite.skin and sprite.mesh.get_surface_count()==1)
	assert(sprite.paint.get_shader_parameter("ink")==rig.ink)
	assert(sprite.paint.get_shader_parameter("relief")==rig.normal)
	var arrays := sprite.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	assert(vertices.size()==frame.parts.size()*4)
	for i in frame.parts.size():
		var part: Dictionary = frame.parts[i]
		var uv := Vector2(part.box[0],part.box[3])+Vector2(view,rig.row_offset+part.joint)*float(rig.data.cell)
		assert((uvs[i*4]*rig.ink.get_size()).distance_to(uv)<.12)
		var width := vertices[4*i].distance_to(vertices[4*i+1])/rig.unit
		var height := vertices[4*i].distance_to(vertices[4*i+2])/rig.unit
		assert(absf(width-part.box[2]+part.box[0])<.05)
		assert(absf(height-part.box[3]+part.box[1])<.05)
		for corner in 4:
			var offset: int = (i*4+corner)*4
			assert(joints[offset]==part.joint and weights[offset]==1.)
	rig.sync_action("alert",.22,.38,.34,.12,.42)
	sprite._process(.016)
	assert(rig.notice>.8)
	rig.sync_action("telegraph",.26,.38,.34,0.,0.)
	sprite._process(.016)
	var poses := _positions(sprite)
	rig.sync_action("recovery",0.,.38,.34,0.,0.)
	sprite._process(.016)
	assert(poses!=_positions(sprite),sprite.sprite_id+" no strike")
	poses = _positions(sprite)
	rig.impact(Vector3.RIGHT,sprite.global_basis,.85)
	sprite._process(.07)
	assert(poses!=_positions(sprite),sprite.sprite_id+" no impact")
	assert(sprite.global_basis.is_equal_approx(cam.global_basis.orthonormalized()))
	samples += 1
	return frame.parts.size()

func _positions(sprite: Pixel) -> PackedVector3Array:
	var points := PackedVector3Array()
	for member: Dictionary in sprite.rig.data.faces[sprite.rig.face].parts:
		var i := int(member.joint)
		assert(sprite.bones.get_bone_pose_scale(i)==Vector3.ONE)
		points.append(sprite.bones.get_bone_pose(i)*sprite.rig.centers[i])
	return points

func _live_ranged() -> void:
	var actor := _spawn("ranged_caster")
	await get_tree().process_frame
	await get_tree().process_frame
	var sprite := actor.avatar._pixel
	assert(sprite.rig!=null)
	actor._fire_projectile_volley(Vector3.RIGHT,1,Color.WHITE,3,.07)
	assert(sprite.rig.shot==1.)
	sprite._process(.045)
	assert(sprite.rig.shot>0. and sprite.rig.shot<1.)
	var hp := actor.current_hp
	actor.take_damage(1,false,Vector3.LEFT,0.,false)
	assert(actor.current_hp==hp-1 and sprite.rig.hit_age==0.)
	actor.killed.connect(func(_victim: Enemy3D,_loot: Dictionary): kills+=1)
	actor.take_damage(actor.current_hp,false,Vector3.LEFT)
	var debris := get_node_or_null("PixelMonsterDebris") as Pixel
	assert(kills==1 and debris and debris.detached and debris.mesh==sprite.mesh)
	for i in 40:
		await get_tree().process_frame
	assert(kills==1 and not is_instance_valid(debris))
	print("ENSEMBLE_RANGED shot=true impact=true released=true")
