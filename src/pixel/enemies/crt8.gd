extends "res://src/pixel/enemies/zombie8.gd"
## Camera-aligned rigid CRT modules. Animation consumes Enemy3D's timings only.
const Rules := preload("res://src/enemy3d/CrtEnemyRules.gd")
const PAIR := ["crt_lasher","crt_shooter"]
const IDS := ["crt_lasher","crt_shooter","crt_orb","interferer_a"]
const FPS := 24.
const ORB_BREAK := 10./FPS
const Debris := preload("res://src/pixel/enemies/crt_fragments.gd")
var fragments: Debris
var _break_attempted := false
const PANEL_ON := [9,12,16,17,21,24]
var signal_strength := PackedFloat32Array([1.,1.,1.,1.,1.,1.])
var ring_clock := -1.
var roll := 0.
var roll_weight := 0.
var _phase := "active"
var _boot := 0.
var _powered_death := false
var _death_time := -1.
var _death_length := .95
var _initial_signal := PackedFloat32Array()
var _half_extent := PackedVector2Array()

func power_state(phase: String, age: float) -> void:
	_phase = phase
	_boot = clampf(age/Rules.BOOT_SECONDS,0.,1.)
	if phase != "active":
		roll = 0.
		roll_weight = 0.
		shot = 0.

func travel(distance: float, body_scale: float, delta: float) -> void:
	if data.mechanism != "crt_orb" or _death_time>=0. or _phase!="active":
		return
	var moving := distance > .00001
	if moving:
		# Roll about the common ball center in the camera plane. Camera-relative
		# side changes affect the next increment, never flip the travelled angle.
		var direction := 1. if face>=5 else -1.
		roll = wrapf(roll+direction*distance/(1.25*maxf(.01,body_scale)),-PI,PI)
	else:
		roll = move_toward(roll,0.,delta*9.)
	roll_weight = move_toward(roll_weight,1. if moving else 0.,delta*6.)

func sync_action(state: String, age: float, tell: float, recovery: float,
		turn_end: float, startup_end: float) -> void:
	super(state,age,tell,recovery,turn_end,startup_end)
	if data.mechanism != "crt_lasher":
		return
	# Coil until the final two source frames, snap at contact, rewind promptly.
	if state=="telegraph":
		strike = smoothstep(maxf(0.,tell-2./FPS),tell,age)
		windup = smoothstep(0.,tell*.68,age)*(1.-strike)
	elif state=="recovery":
		strike = 1.-smoothstep(.012,minf(.22,maxf(.05,recovery)),age)

func animate(bones: Skeleton3D, clock: float, gait: float, move: float, delta: float) -> void:
	if _death_time>=0.:
		_retire(bones)
		return
	_update_impact(delta)
	signal_strength.fill(1.)
	if _phase != "active":
		_wake(bones)
		_seat_joints(bones)
		return
	var front := Vector2(sin(face*PI/4.),-cos(face*PI/4.)*.63)
	var kick := _body_kick*Vector2(5.,3.) + Vector2.DOWN*1.6*_body_kick.length()
	var jolt := _head_kick - _body_kick
	if data.mechanism in PAIR:
		_pair(bones,front,kick,jolt,clock,gait,move)
	elif data.mechanism=="crt_orb":
		_ball(bones,front,kick,jolt,clock)
	else:
		_support(bones,front,kick,jolt,clock,gait,move)
	_seat_joints(bones)
	shot = move_toward(shot,0.,delta*7.5)

# Dark screens are material attenuation. Nothing on the rig contributes light.
func _wake(bones: Skeleton3D) -> void:
	var frame := 0. if _phase=="off" else _boot*36.
	var seat := smoothstep(7.,28.,frame)
	var spring := sin(PI*smoothstep(20.,35.,frame))
	var pair: bool = data.mechanism in PAIR
	for id in 6:
		if not mask & (1<<id):
			continue
		var side := signf(centers[id].x)
		var unfold := smoothstep(6.+id*2.,24.+id*1.6,frame)
		var shut := 1.-unfold
		var shift := Vector2(0.,-8.*(1.-seat)+spring*2.)
		var twist := 0.
		if pair:
			if id==1:
				signal_strength[id] = smoothstep(15.,21.,frame)
				if (frame>=6. and frame<8.) or (frame>=12. and frame<14.):
					signal_strength[id] = .43
			elif id in [2,3,4]:
				shift = Vector2(-side*4.*shut,2.*spring)
				twist = side*.21*shut
			elif id==5:
				twist = -.19*shut+.08*spring
		else:
			if id==4 and data.mechanism=="interferer_a":
				_pose(bones,id,Vector2(0.,2.*spring),0.)
				continue
			var on := float(PANEL_ON[id])
			signal_strength[id] = lerpf(.08,1.,smoothstep(on,on+4.,frame))
			var latch := (1.-smoothstep(on-4.,on+5.,frame))
			if data.mechanism=="crt_orb":
				shift = Vector2(-side*latch*2.,spring*2.)
			else:
				shift = Vector2(-side*latch*3.,-latch*minf(10.,maxf(0.,centers[id].y/unit*.16))+spring*2.)
			twist = -.058*side*latch
		_pose(bones,id,shift,twist)

func _pair(bones: Skeleton3D, front: Vector2, kick: Vector2, jolt: Vector2,
		clock: float, gait: float, move: float) -> void:
	var shooter: bool = data.mechanism=="crt_shooter"
	var cycle := TAU*clock/2.5
	var stride := sin(gait)*move
	var lunge := (2.*windup-7.*shot) if shooter else (8.*strike-4.*windup)
	var lift := 4.*notice-2.*crouch+absf(stride)*2.-2.*windup
	var body := front*lunge+Vector2(1.4*stride,lift+sin(cycle))+kick
	_pose(bones,0,body,0.)
	if mask&2:
		# Keep the glass seated in the rim while the pupil sights and recoils.
		var sight := front*(notice+1.5*windup-2.*shot)+Vector2(sin(cycle*2.),0.)+jolt
		_pose(bones,1,body+sight.limit_length(2.),0.)
		if fmod(clock,2.5)*FPS>=31. and fmod(clock,2.5)*FPS<34. and windup+strike<=0.:
			signal_strength[1] = .30
		if hit_age>.01 and hit_age<.075:
			signal_strength[1] = .18
		elif shot>.45:
			signal_strength[1] = .55
	for id in [2,3,4]:
		if not mask & (1<<id):
			continue
		var side := signf(centers[id].x)
		if side==0.: side = -1. if id==2 else 1.
		var phase := gait + (PI if id==3 else (.5*PI if id==4 else 0.))
		var step := move*sin(phase)
		var up := maxf(0.,cos(phase))*move
		var shift := body*.50+front*(step*3.)+Vector2(side*notice*2.,up*3.)
		var angle := side*(.10*step+.095*notice-.07*windup)
		if not shooter and id==4:
			# Whip swings around its cable socket, without stretching the ink.
			var coil := windup*.54-strike*.72
			angle += side*coil
			shift = body+front*(strike*3.-windup*2.)+Vector2(0.,up*2.)
		_pose(bones,id,shift,angle)
	if mask&32:
		var bounce := sin(cycle*2.)*.036+stride*.064
		_pose(bones,5,body+2.*jolt,bounce+front.x*(.16*shot+.10*windup-.11*strike)-.085*notice)

func _ball(bones: Skeleton3D, front: Vector2, kick: Vector2, jolt: Vector2, clock: float) -> void:
	var body := kick+front*(12.*strike-5.*windup)
	body.y += 3.*notice-2.*crouch+.72*sin(clock*3.)+2.*roll_weight*absf(sin(roll*3.))
	var center := Vector3(0.,.012+float(data.height)*unit*.5,0.)
	var turn := roll*(1.-windup)*(1.-strike)-.11*_body_kick.x
	var rotation := Quaternion(Vector3.BACK,turn)
	for id in 6:
		if not mask & (1<<id):
			continue
		var radial := Vector2(centers[id].x,centers[id].y-center.y).normalized()
		var surge := 1.5*notice+2.*windup+sin(clock*2.7+id)*.62
		var shift := body+radial*surge+1.5*jolt
		if id==1:
			shift += front*(3.*strike)
			signal_strength[id] = 1.-.36*windup
		var anchor := pivots[id]-center
		var offset := rotation*anchor-anchor
		_pose(bones,id,shift+Vector2(offset.x,offset.y)/unit,turn)

func _support(bones: Skeleton3D, front: Vector2, kick: Vector2, jolt: Vector2,
		clock: float, gait: float, move: float) -> void:
	var pulse := 0.
	if ring_clock>=0. and ring_clock<Rules.RING_DURATION:
		pulse = 1.-smoothstep(.025,.32,fmod(ring_clock,Rules.RING_PERIOD))
	var cast := maxf(strike,pulse)
	var body := kick+front*(cast*2.-windup)
	body.y += 2.*notice-2.*crouch+.9*sin(clock*2.5)+2.*absf(sin(gait))*move
	for id in 6:
		if not mask & (1<<id):
			continue
		if id==4:
			var lift := 2.*absf(sin(gait))*move
			_pose(bones,id,Vector2(body.x*.52,lift),.035*move*sin(gait))
			continue
		var upper := centers[id].y/unit>float(data.height)*.51
		var tier := 1. if upper else -1.
		var side := signf(centers[id].x)
		var wave := sin(clock*2.7+id*PI/3.)
		var shift := body+Vector2(tier*(1.2*wave+move*sin(gait)*1.8)+side*(3.*cast-2.*windup),0.)
		shift.y += tier*(1.+wave*.8+2.*notice+3.*windup-1.7*cast)
		shift += jolt*(2. if upper else 1.)
		var swivel := tier*(.025*wave+.09*windup-.1*cast)-.045*_head_kick.x
		signal_strength[id] = 1.-.52*windup*(.6+.4*wave)-.28*cast*(1.-wave)
		_pose(bones,id,shift,swivel)

func begin_death(bones: Skeleton3D, powered: bool, duration: float) -> void:
	if _death_time>=0.:
		return
	_powered_death = powered
	_death_time = 0.
	_death_length = duration
	_initial_signal = signal_strength.duplicate()
	_half_extent.resize(6)
	for part: Dictionary in data.faces[face].parts:
		var rect: Array = part.box
		_half_extent[int(part.joint)] = Vector2(rect[2]-rect[0],rect[3]-rect[1])*(.5*unit)
	detach(bones,Vector3.ZERO)

func sample_death(seconds: float) -> float:
	_death_time = seconds
	return smoothstep(_death_length-.26,_death_length,seconds)

func breaking_up(target: MeshInstance3D, bones: Skeleton3D, paint: ShaderMaterial) -> bool:
	if data.mechanism!="crt_orb" or not _powered_death or _death_time < ORB_BREAK:
		return false
	if not _break_attempted:
		_break_attempted = true
		var parts := Debris.new()
		if parts.attach(target,bones,paint,unit,Vector3(0.,.012+unit*float(data.height)*.5,0.)):
			fragments = parts
			signal_strength.fill(1.)
	if not fragments:
		return false
	fragments.sample(bones,_death_time-ORB_BREAK)
	return true

func _retire(bones: Skeleton3D) -> void:
	var split: bool = _powered_death and data.mechanism!="interferer_a"
	var cue := ORB_BREAK if data.mechanism=="crt_orb" else 5./FPS
	var age := _death_time
	var drop := smoothstep(0.,cue if split else .46,age)
	var shake := sin(age*83.)*(1.-drop)*2.8 if _powered_death else 0.
	for id in 6:
		if not mask & (1<<id):
			continue
		var start := starting[id]
		var center := centers[id]
		var origin := start*center
		var side := signf(center.x)
		var shift := Vector3(shake,0.,0.)
		shift.y = -drop*minf(10.,maxf(0.,origin.y/unit*.23))
		var spin := .13*side*drop
		var blackout := smoothstep(0.,.1+id*.025,age)
		var black := .08
		if data.mechanism in PAIR:
			black = 0. if id==1 else .45
		elif data.mechanism=="interferer_a" and id==4:
			black = .45
		signal_strength[id] = lerpf(_initial_signal[id],black,blackout)
		if split and age>=cue:
			var time := (age-cue)/float(FLIGHT[id])
			var progress := minf(1.,time)
			var drift: Vector2 = DRIFT[id]
			var destination := Vector3(drift.x*76.,13.+drift.y*23.,0.)
			var hop := clampf((time-1.)/.42,0.,1.)
			origin = (origin+shift*unit).lerp(destination*unit,progress)
			origin.y += (104.*progress*(1.-progress)+19.*hop*(1.-hop))*unit
			spin += float(TURN[id])*(progress+hop*.07)
		else:
			origin += shift*unit
			if not split:
				var settle := smoothstep(.06+id*.025,.7,age)
				origin.y = lerpf(origin.y,unit*(13.+id*1.5),settle)
				origin.x += unit*side*settle*6.
				spin += settle*side*.35
		var rot := Quaternion(Vector3.BACK,spin)*start.basis.get_rotation_quaternion()
		var half := _half_extent[id]
		var support := absf((rot*Vector3.RIGHT).y)*half.x + absf((rot*Vector3.UP).y)*half.y
		origin.y = maxf(origin.y,support*.92)
		bones.set_bone_pose_rotation(id,rot)
		bones.set_bone_pose_position(id,origin-rot*center)
