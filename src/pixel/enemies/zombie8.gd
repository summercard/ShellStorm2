extends RefCounted
## The six layers share a draw call. Order changes with view, joint IDs never do.
const LABELS := ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]
const LIFETIME := 1.05
var data: Dictionary
var ink: Texture2D
var normal: Texture2D
var face := 0
var _sockets := PackedVector3Array()
var _travel: Array = []
var _contacts := PackedInt32Array()
var _reach := PackedFloat32Array()
var pivots := PackedVector3Array()
var centers := PackedVector3Array()
var unit: float
var elapsed := 0.0
var impulse := Vector3.ZERO
var starting: Array[Transform3D] = []

var mask := 0
var profile := "zombie"
var row_offset := 0
var shot := 0.

func _init(height: float, description: Dictionary, color_map: Texture2D, normal_map: Texture2D) -> void:
	data = description
	ink = color_map
	normal = normal_map
	profile = data.get("profile","zombie")
	row_offset = int(data.get("row",0))*6
	unit = height/float(data.height)
	pivots.resize(6)
	centers.resize(6)
	select(0)

func point(x: float, y: float) -> Vector3:
	return Vector3((x-data.origin[0])*unit, .012+(data.origin[1]-y)*unit, 0.)

func select(view: int) -> void:
	face = view
	mask = 0
	for part: Dictionary in data.faces[view].parts:
		var id := int(part.joint)
		mask |= 1<<id
		var r: Array = part.box
		pivots[id] = point(part.pivot[0],part.pivot[1])
		centers[id] = point((r[0]+r[2])*.5,(r[1]+r[3])*.5)

	_travel = data.faces[view].get("travel",[])
	_contacts.clear()
	_sockets.clear()
	_reach.clear()
	for contact: Array in data.faces[view].get("contacts",[]):
		_contacts.append(int(contact[0]))
		_contacts.append(int(contact[1]))
		_sockets.append(point(contact[2]+.5,contact[3]+.5))
		_sockets.append(point(contact[4]+.5,contact[5]+.5))
		_reach.append(float(contact[6])*unit)

# Constrain pairs of inscribed circles on opaque pixels after all animation
# offsets. Parent contacts are solved first. Leave rotation, scale and timing
# intact, and never constrain deliberately detached death pieces.
func _seat_joints(bones: Skeleton3D) -> void:
	if not _travel.is_empty():
		var origin := bones.get_bone_pose_position(0)
		bones.set_bone_pose_rotation(0,Quaternion.IDENTITY)
		for box: Array in _travel:
			var id := int(box[0])
			var pose := bones.get_bone_pose(id)
			var offset := (pose*pivots[id]-pivots[id]-origin)/unit
			offset.x = clampf(roundf(offset.x),box[1],box[3])
			offset.y = -clampf(roundf(-offset.y),box[2],box[4])
			bones.set_bone_pose_rotation(id,Quaternion.IDENTITY)
			bones.set_bone_pose_position(id,origin+offset*unit)
		return
	for i in _reach.size():
		var j := 2*i
		var child := _contacts[j+1]
		var parent_point := bones.get_bone_pose(_contacts[j])*_sockets[j]
		var pose := bones.get_bone_pose(child)
		var diff := parent_point - pose*_sockets[j+1]
		var radius := _reach[i]
		if diff.length_squared() > radius*radius:
			bones.set_bone_pose_position(child,pose.origin+diff-diff.limit_length(radius))

func quantize(heading: Vector3, camera: Basis) -> int:
	var right := camera.x.slide(Vector3.UP).normalized()
	if heading.is_zero_approx() or right.is_zero_approx():
		return face
	var angle := atan2(heading.dot(right),heading.dot(right.cross(Vector3.UP)))
	return posmod(roundi(angle*4./PI),8)

# All timings except the short, additive impact come from Enemy3D.
var notice := 0.
var crouch := 0.
var windup := 0.
var strike := 0.
const HIT_SECONDS := .28
var hit_age := HIT_SECONDS
var _push := Vector2.ZERO
var _body_kick := Vector2.ZERO
var _head_kick := Vector2.ZERO
var _prior_body := Vector2.ZERO
var _prior_head := Vector2.ZERO

func sync_action(state: String, age: float, tell: float, recovery: float,
		turn_end: float, startup_end: float) -> void:
	notice = 0.
	crouch = 0.
	windup = 0.
	strike = 0.
	match state:
		"alert":
			if startup_end <= turn_end:
				return
			var roar := clampf((age-turn_end)/(startup_end-turn_end),0.,1.)
			crouch = smoothstep(0.,maxf(.04,turn_end),age)*(1.-smoothstep(0.,.24,roar))
			notice = smoothstep(0.,.28,roar)*(1.-smoothstep(.57,1.,roar))
		"telegraph":
			var progress := clampf(age/maxf(.001,tell),0.,1.)
			var release := smoothstep(.72,1.,progress)
			windup = smoothstep(0.,.66,progress)*(1.-release)
			strike = .82*release
		"attack":
			strike = .94
		"recovery":
			# The AI can enter recovery in the very tick it resolves a swing.
			strike = 1.-smoothstep(.16,.94,age/maxf(.001,recovery))

func impact(direction: Vector3, camera: Basis, force: float) -> void:
	# Blend from the current kick if a second shot lands during rebound.
	_prior_body = _body_kick
	_prior_head = _head_kick
	var right := camera.x.slide(Vector3.UP).normalized()
	var flat := direction.slide(Vector3.UP).normalized()
	_push = Vector2(flat.dot(right),-flat.dot(right.cross(Vector3.UP)))
	if _push.is_zero_approx():
		_push = Vector2(-sin(face*PI/4.),cos(face*PI/4.))
	_push *= 1. + .6*clampf(force/.8,0.,1.)
	hit_age = 0.

func _update_impact(delta: float) -> void:
	if hit_age >= HIT_SECONDS:
		return
	hit_age = minf(hit_age+delta,HIT_SECONDS)
	var body := smoothstep(0.,.048,hit_age)
	var head := smoothstep(.012,.082,hit_age)
	_body_kick = _prior_body.lerp(_push,body)*(1.-smoothstep(.055,.164,hit_age))
	_head_kick = _prior_head.lerp(_push,head)*(1.-smoothstep(.089,.201,hit_age))
	var rebound := smoothstep(.135,.19,hit_age)*(1.-smoothstep(.19,HIT_SECONDS,hit_age))
	_body_kick -= _push*.18*rebound
	_head_kick -= _push*.27*rebound

func animate(bones: Skeleton3D, clock: float, gait: float, move: float, delta: float) -> void:
	_update_impact(delta)
	var forward := Vector2(sin(face*PI/4.),-cos(face*PI/4.)*.48)
	var step := sin(gait)*move
	var follow := sin(gait-.64)*move
	var breath := sin(clock*3.8)
	var drive := 8.*strike-4.*windup
	var lift := absf(step)*4.2+3.*notice-3.*crouch-2.*windup
	var torso := forward*drive+Vector2(1.4*step,lift+breath*.72)
	var kick := _body_kick.length()
	var chest := torso+_body_kick*Vector2(5.,3.)+Vector2(0.,-2.*kick)
	var lean := forward.x*(.12*windup-.16*strike)-step*.035
	var stretch := clampf(-.015*move*cos(2.*gait)-.016*kick+.012*strike-.018*windup,-.02,.02)
	_pose(bones,0,chest,lean-.105*_body_kick.x,Vector3(1.,1.+stretch,1.))
	var nod := 1.2*breath+.9*absf(follow)+stretch*20.+3.*notice-2.*strike
	var head := torso+Vector2(follow*1.7,nod)+_head_kick*Vector2(8.,5.)
	head.y += 2.*_head_kick.length()-2.*kick
	_pose(bones,1,head,-.081*follow+.018*sin(clock*3.)+.09*notice+.64*lean-.19*_head_kick.x)
	for side in 2:
		var sign_side := -1. if side==0 else 1.
		var stride := sign_side*step
		var up := maxf(0.,sign_side*cos(gait))*move
		var foot := forward*stride*10.
		foot.y = maxf(0.,foot.y)+up*6.
		foot.x += sign_side*(notice+windup)
		_pose(bones,2+side,foot,-.22*up*forward.x)
		# On front and back views the hands open, then sweep inward. In profile
		# they sweep in depth order, with the near hand leading the strike.
		var arm := 4+side
		var outside := signf(centers[arm].x-centers[0].x)
		var swing := -sign_side*follow
		var reach := forward*(swing*7.+strike*(8.-side*2.)-windup*5.)
		var spread := outside*(4.*notice+3.*windup-4.*strike)*absf(cos(face*PI/4.))
		var raise := swing*2.5+9.*notice+(8.-3.*side)*windup-3.*strike+kick*3.
		var arc := .19*swing+.08*breath+outside*(.46*notice+.36*windup-.34*strike+.22*kick)
		_pose(bones,arm,chest+reach+Vector2(spread,raise)-_head_kick*2.,arc)
	_seat_joints(bones)

func _pose(bones: Skeleton3D, id: int, pixels: Vector2, tilt: float, scale := Vector3.ONE) -> void:
	var turn := Quaternion(Vector3.BACK,tilt)
	var offset := Vector3(roundf(pixels.x),roundf(pixels.y),0.)*unit
	bones.set_bone_pose_position(id,offset+pivots[id]-turn*(scale*pivots[id]))
	bones.set_bone_pose_rotation(id,turn)
	if id==0:
		bones.set_bone_pose_scale(0,scale)

func detach(source: Skeleton3D, hit: Vector3) -> void:
	impulse = hit.slide(Vector3.UP).normalized()
	for id in 6:
		starting.append(source.get_bone_pose(id))

# Horizontal momentum dies on contact. The head travels farther and rolls once.
const DRIFT := [Vector2(-.12,.15),Vector2(.54,-.25),Vector2(-.41,.39),
		Vector2(.23,.49),Vector2(-.67,-.19),Vector2(.75,.23)]
const TURN := [-.9,6.7,-3.1,2.7,-4.6,3.8]
const FLIGHT := [.41,.61,.36,.42,.49,.46]

func scatter(bones: Skeleton3D, camera: Basis, delta: float) -> void:
	elapsed += delta
	var right := camera.x.slide(Vector3.UP).normalized()
	var back := right.cross(Vector3.UP)
	for id in 6:
		var start := starting[id]
		var center := centers[id]
		var time := elapsed/float(FLIGHT[id])
		var progress := minf(time,1.)
		var drift: Vector2 = DRIFT[id]
		var ground := right*drift.x + back*drift.y + impulse*.22
		var radius := .29 if id==1 else (.135 if id==0 else .095)
		var destination := (camera.inverse()*ground+Vector3.UP*radius)*unit*float(data.height)
		var arc := 4.*progress*(1.-progress)*(.33 if id==1 else .23)
		var hop := clampf((time-1.)/.34,0.,1.)
		arc += .23*hop*(1.-hop)
		var position := (start*center).lerp(destination,progress)
		position.y += arc*unit*float(data.height)
		var spin := Quaternion(Vector3.BACK,float(TURN[id])*(progress+.095*hop))
		var rot := spin*start.basis.get_rotation_quaternion()
		var scale := start.basis.get_scale().lerp(Vector3.ONE,progress)
		bones.set_bone_pose_rotation(id,rot)
		bones.set_bone_pose_scale(id,scale)
		bones.set_bone_pose_position(id,position-rot*(center*scale))
