extends Node3D
const Hare = preload("res://tests/cyber_hare/hare.gd")

func _ready() -> void:
	if not OS.get_user_data_dir().contains("HareProof"):
		get_tree().quit(2)
		return
	var hero := Hare.new()
	add_child(hero)
	hero.sample = true
	hero.hold = true
	hero.set_process(false)
	if hero.get_node_or_null("RightBallHand/GripSocket/WeaponGrip/GunBody/Muzzle") != hero.muzzle:
		get_tree().quit(3)
		return
	var original := hero.grip_socket.position
	var delta_px := Vector3(5,3,0)*Hare.SCALE
	var expected := hero.right_hand.basis * delta_px
	var cases := 0
	for i in 16:
		hero.face=i
		for fire in [0.,.033,.11]:
			for reload_amount in [0.,1.]:
				hero.fire_time = fire
				hero.reload_pose = reload_amount
				hero.grip_socket.position = original
				hero._process(0)
				var first: PackedVector3Array = hero.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var mark := hero.muzzle.global_position
				var flash := hero.flash_socket.global_position
				hero.grip_socket.position = original+delta_px
				hero._process(0)
				var second: PackedVector3Array = hero.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for j in hero.rig[i].parts.size():
					var name0: String = hero.rig[i].parts[j][0]
					var shift := expected if name0 == "Pistol" else Vector3.ZERO
					for k in 4:
						if (first[j*4+k]+shift).distance_to(second[j*4+k])>.00005:
							push_error("socket mismatch: "+name0)
							get_tree().quit(4)
							return
				if (mark+expected).distance_to(hero.muzzle.global_position)>.00005 or (flash+expected).distance_to(hero.flash_socket.global_position)>.00005:
					get_tree().quit(5)
					return
				cases += 1
	print("GRIP_OK checks=",cases)
	get_tree().quit(0)
