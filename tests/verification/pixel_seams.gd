extends SceneTree
## --headless --script res://tests/verification/pixel_seams.gd
## Require HARE_OUT and isolated APPDATA/LOCALAPPDATA before engine startup.
## Each non-null frame[joint] can be passed to Canvas2D.setTransform unchanged.
const Zombie := preload("res://src/pixel/enemies/zombie8.gd")
const Ensemble := preload("res://src/pixel/enemies/ensemble.gd")
const Mechanism := preload("res://src/pixel/enemies/crt8.gd")
const Rules := preload("res://src/enemy3d/CrtEnemyRules.gd")
const CAMERA := Basis(Vector3.RIGHT,-PI/3.)
const STEP := 1./24.
const FRAMES := {"idle":55,"move":45,"alert":27,"attack":30,"hurt":22}
var total := 0

func _initialize() -> void:
	var out := OS.get_environment("HARE_OUT")
	var profile := OS.get_environment("APPDATA")
	if not out.is_absolute_path() or profile.is_empty() or profile!=OS.get_environment("LOCALAPPDATA"):
		quit(2)
		return
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/pixel/ensemble/index.json"))
	all["melee_chaser"] = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/pixel/zombie8/rig.json"))
	var heights := {}
	if FileAccess.file_exists(out.path_join("heights.json")):
		heights = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("heights.json")))
	var file := FileAccess.open(out.path_join("poses.json"),FileAccess.WRITE)
	assert(file)
	var rig_bones := Skeleton3D.new()
	for joint in 6:
		rig_bones.add_bone("joint_%d"%joint)
		rig_bones.set_bone_rest(joint,Transform3D.IDENTITY)
	var first := true
	file.store_string("{")
	for id: String in all:
		var spec: Dictionary = all[id]
		var height := float(heights.get(id,1.))
		var rig: Zombie
		if id=="melee_chaser":
			rig = Zombie.new(height,spec,null,null)
		elif spec.get("mechanism","")==id and id in Mechanism.IDS:
			rig = Mechanism.new(height,spec,null,null)
		else:
			rig = Ensemble.new(height,spec,null,null)
		var views := []
		for face in 8:
			rig.select(face)
			var view := {}
			for action: String in FRAMES:
				view[action] = _sample(rig_bones,rig,action,id)
			views.append(view)
		file.store_string(("" if first else ",")+JSON.stringify(id)+":"+JSON.stringify(views))
		first = false
	file.store_string("}")
	file.close()
	rig_bones.free()
	print("PIXEL_SEAMS_OK skins=",all.size()," views=",all.size()*8," frames=",total)
	quit()

func _sample(bones: Skeleton3D, rig: Zombie, action: String, id: String) -> Array:
	bones.reset_bone_poses()
	rig.shot = 0.
	var crt := rig as Mechanism
	var tell := .38
	var recovery := .34
	var steps: int = FRAMES[action]
	if crt:
		crt.roll = 0.
		crt.roll_weight = 0.
		crt.ring_clock = -1.
		tell = Rules.PROFILES[id].telegraph
		recovery = Rules.PROFILES[id].recovery
		if id=="crt_orb" and action=="move":
			steps = 96
		if id=="interferer_a" and action=="attack":
			steps = 88
	var frames := []
	for tick in steps:
		var t := float(tick)*STEP
		var delta := STEP if tick else 0.
		var age := t-.16
		var state := "idle"
		var time := age
		if action=="alert" and age>=0.:
			state = "alert"
		elif action=="attack" and age>=0.:
			state = "telegraph" if age<tell else "recovery"
			if age>=tell:
				time -= tell
				if time<STEP and (rig.profile=="gunner" or id=="crt_shooter"):
					rig.shot = 1.
				if id=="interferer_a":
					crt.ring_clock = time
		elif action=="hurt" and age>=0. and age<STEP:
			rig.impact(Vector3.RIGHT,CAMERA,.68)
		if id=="crt_orb" and action=="move":
			crt.travel(delta*TAU*1.25/4.,1.,delta)
		rig.sync_action(state,time,tell,recovery,.13,.56)
		rig.animate(bones,t,t*13.5,1. if action=="move" else 0.,delta)
		var origin := rig.point(0.,0.)
		var frame := []
		for j in 6:
			if not (rig.mask & (1<<j)):
				frame.append(null)
				continue
			var pose := bones.get_bone_pose(j)
			assert(pose.is_finite())
			var shift := (pose*origin-origin)/rig.unit
			var xs := pose.basis.x
			var ys := pose.basis.y
			frame.append([snappedf(xs.x,.000001),snappedf(-xs.y,.000001),snappedf(-ys.x,.000001),
					snappedf(ys.y,.000001),snappedf(shift.x,.00001),snappedf(-shift.y,.00001)])
		frames.append(frame)
		total+=1
	return frames
