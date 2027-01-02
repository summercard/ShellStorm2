extends Node

const SEED_VALUE := 100990
const SCENE: PackedScene = preload("res://scenes/ExpeditionLevel03_3D.tscn")

func _ready() -> void:
	call_deferred("_run")

func v3(v: Vector3) -> Array:
	return [snappedf(v.x,0.001),snappedf(v.y,0.001),snappedf(v.z,0.001)]

func _run() -> void:
	var source: Dictionary = FloorPlanGenerator.generate_from_level_plan("expedition_03",0,SEED_VALUE)
	print("HOLO_SOURCE "+JSON.stringify(source))
	var tower := SCENE.instantiate() as TowerDescent3D
	tower.test_mode = true
	tower.force_main_story_for_test = true
	tower.run_seed_override = SEED_VALUE
	add_child(tower)
	for i in 12:
		await get_tree().process_frame
	var rooms: Array = tower.get("_rooms") as Array
	for value in rooms:
		var room := value as DungeonRoom3D
		if room == null: continue
		room.set_stream_state(DungeonRoom3D.STREAM_ACTIVE)
		room.ensure_detail_built()
	for i in 4:
		await get_tree().process_frame
		await get_tree().physics_frame
	var result: Array = []
	for value in rooms:
		var room := value as DungeonRoom3D
		if room == null: continue
		var dims: Vector2 = room.get_dimensions()
		var rr: Dictionary = {"id":room.room_id,"type":room.room_type,"size":[dims.x,dims.y],"center":v3(room.global_position),"yaw":room.global_rotation.y,"template":str(room.get("template_id")),"ports":room.get("connection_ports"),"layout":str(room.get_meta("static_layout_scene_path",room.static_layout_scene_path)),"chests":[],"objects":[]}
		for spot: Dictionary in room.get_chest_spots():
			var pt: Vector2 = spot.get("offset",Vector2.ZERO)
			rr.chests.append({"pos":[pt.x,pt.y],"authored":spot.get("authored",false)})
		for node in room.find_children("*","CollisionShape3D",true,false):
			var cs := node as CollisionShape3D
			if cs == null or cs.disabled or cs.shape == null: continue
			var par := cs.get_parent() as CollisionObject3D
			if par == null or not (par is StaticBody3D or par is RigidBody3D or par is AnimatableBody3D) or (par.collision_layer & 1)==0: continue
			var path_str := str(room.get_path_to(cs))
			var path_l := path_str.to_lower()
			# Keep actual solid obstacles, not geometry shell, floor or door proxy.
			if "floor" in path_l or "ceiling" in path_l or "wall" in path_l or "door" in path_l or "stairs" in path_l or "parapet" in path_l or "boundary" in path_l: continue
			var tr: Transform3D = room.global_transform.affine_inverse() * cs.global_transform
			var shape_size := Vector3.ZERO
			if cs.shape is BoxShape3D: shape_size = (cs.shape as BoxShape3D).size
			elif cs.shape is CylinderShape3D:
				var cyl := cs.shape as CylinderShape3D
				shape_size=Vector3(cyl.radius*2,cyl.height,cyl.radius*2)
			elif cs.shape is CapsuleShape3D:
				var cap := cs.shape as CapsuleShape3D
				shape_size=Vector3(cap.radius*2,cap.height,cap.radius*2)
			elif cs.shape is SphereShape3D:
				var sphere := cs.shape as SphereShape3D
				shape_size=Vector3.ONE*sphere.radius*2
			else: continue
			shape_size *= tr.basis.get_scale().abs()
			if absf(tr.origin.x)>dims.x/2+1.0 or absf(tr.origin.z)>dims.y/2+1.0 or shape_size.y<0.16 or tr.origin.y-shape_size.y/2>2.0: continue
			if shape_size.x>dims.x-0.5 or shape_size.z>dims.y-0.5: continue
			rr.objects.append({"name":path_str,"pos":[tr.origin.x,tr.origin.z],"y":tr.origin.y,"w":shape_size.x,"h":shape_size.y,"d":shape_size.z,"yaw":rad_to_deg(tr.basis.get_euler().y),"blocking":true})
		# actual visual furniture that has no collision shape attached (keep separate)
		var root := room.get_node_or_null("AuthoredLayoutArtRoot")
		if root == null: root=room.get_node_or_null("SafeRoomArtRoot")
		if root != null:
			for x in root.get_children():
				if not x is Node3D: continue
				var ob := x as Node3D
				var nm: String=String(ob.name).to_lower()
				if "floor" in nm or "wall" in nm or "door" in nm or "ceiling" in nm or "chest" in nm or "light" in nm or "pillar" in nm: continue
				var aabb := AABB()
				var found := false
				for vv in ob.find_children("*","MeshInstance3D",true,false):
					var mi := vv as MeshInstance3D
					if not mi.visible or mi.mesh==null:continue
					var rel: Transform3D=room.global_transform.affine_inverse()*mi.global_transform
					var aa: AABB=rel*mi.mesh.get_aabb()
					aabb=aa if not found else aabb.merge(aa)
					found=true
				if not found: continue
				var c:=aabb.get_center()
				var sz:=aabb.size
				if absf(c.x)>dims.x/2+0.5 or absf(c.z)>dims.y/2+0.5 or sz.y<.15 or sz.x>dims.x-0.5 or sz.z>dims.y-0.5:continue
				rr.objects.append({"name":str(ob.name),"pos":[c.x,c.z],"y":c.y,"w":sz.x,"h":sz.y,"d":sz.z,"yaw":0,"blocking":false})
		print("HOLO_ROOM "+JSON.stringify({"id":rr.id,"center":rr.center,"size":rr.size,"count":rr.objects.size(),"chests":rr.chests.size(),"layout":rr.layout}))
		result.append(rr)
	var out := FileAccess.open(OS.get_environment("HOLO_EXPORT"),FileAccess.WRITE)
	if out==null:
		print("HOLO_FAIL open export")
		get_tree().quit(2)
		return
	out.store_string(JSON.stringify({"seed":SEED_VALUE,"source":source,"rooms":result}))
	out.close()
	print("HOLO_COMPLETE "+str(result.size()))
	get_tree().quit(0)
