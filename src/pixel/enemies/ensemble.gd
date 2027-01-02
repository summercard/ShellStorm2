extends "res://src/pixel/enemies/zombie8.gd"
## New skins share the zombie's event envelopes and fragment physics, but all
## their pieces are rigid. Each view can omit limbs hidden by the silhouette.

func animate(bones: Skeleton3D, clock: float, gait: float, move: float, delta: float) -> void:
	_update_impact(delta)
	var front := Vector2(sin(face*PI/4.),-cos(face*PI/4.)*.51)
	var side_view := absf(front.x)
	var walk := gait
	var breath := sin(clock*3.6)
	var lift := notice*3.-crouch*2.-windup*2.
	var reach := strike*6.-windup*3.
	var opening := notice+windup*.55
	var is_heavy := profile=="heavy"
	var is_gun := profile=="gunner"
	if is_heavy:
		walk *= .71
		lift -= 1.5*windup
		reach *= 1.32
	elif is_gun:
		reach = 2.*windup+strike
	elif profile=="crawler":
		walk *= 1.5
		reach *= 1.26
	elif profile=="wing":
		lift += 3.+3.*sin(clock*6.9)
	elif profile=="wheel":
		lift += move*absf(sin(walk*2.))
	var step := move*sin(walk)
	var follow := move*sin(walk-.52)
	var stride := absf(step)
	if profile in ["biped","heavy","gunner"]:
		lift += (3.4 if not is_heavy else 2.4)*stride
	elif profile=="crawler":
		lift += stride*2.
	var recoil := shot*(5. if is_gun else 3.)
	var body := front*(reach-recoil)+Vector2(0.,lift+breath*.77)
	var kick := _body_kick*Vector2(5.,3.)
	var chest := body+kick
	var inertial := _head_kick*Vector2(7.,5.)
	# A rigid single-piece fallback moves as a whole, with zero rotation.
	_pose(bones,0,chest,0.)
	var cap := body+inertial+Vector2(0.,notice*2.+breath*.8)
	var tilt := -.11*_head_kick.x
	if profile=="mimic":
		cap.y += 7.*opening-2.*strike
		tilt += front.x*(.22*opening-.05*strike)
	elif profile=="machine":
		cap += front*(2.*strike-2.*shot)
		cap.y += 2.*windup
	elif profile=="crawler":
		cap += front*(1.8*strike)
		tilt += follow*.05
	elif profile=="heavy":
		cap.y -= 1.8*strike
		tilt -= .07*front.x*strike
	else:
		tilt += .035*follow+.065*notice
	# A display, windscreen or lens is physically seated in the casing.
	if profile in ["machine","wheel","crawler"]:
		cap = chest.lerp(cap,.23)
		tilt *= .24
	if mask&2:
		if is_heavy:
			cap = chest.lerp(cap,.62)
			tilt *= .58
		_pose(bones,1,cap,tilt)
	for side in 2:
		var sign_side := -1. if side==0 else 1.
		var foot := 2+side
		if mask & (1<<foot):
			var shift := Vector2.ZERO
			var angle := 0.
			if profile=="wing":
				shift = chest+Vector2(0.,1.8*sin(clock*7.5+sign_side))
			elif profile=="wheel":
				shift = Vector2(chest.x,0.)
				angle = -.18*step*front.x if side_view>.65 else 0.
			elif profile in ["machine","mimic"]:
				shift = Vector2(chest.x*.6,absf(step)*1.5)
			else:
				var plant := sign_side*step
				var high := maxf(0.,sign_side*cos(walk))*move
				var length := 4. if is_heavy or profile=="crawler" else 7.
				shift = front*length*plant + Vector2(chest.x*.3,0.)
				shift.y = maxf(0.,shift.y)+high*4.
				angle = -.17*high*front.x
			_pose(bones,foot,shift,angle)
		var arm := 4+side
		if not (mask & (1<<arm)):
			continue
		var outside := signf(centers[arm].x-centers[0].x)
		if outside==0.: outside = sign_side
		var swing := -sign_side*follow
		var shift := chest
		var arc := 0.
		match profile:
			"wing":
				var flap := sin(clock*16.+.5*move)
				arc = outside*(flap*.31+opening*.24-strike*.15)
				shift.y += flap*2.
			"machine","wheel":
				shift += front*(strike*3.-shot*2.)
				shift.y += 2.*opening+swing
				arc = outside*(.09*opening-.06*strike)
			"mimic":
				shift += Vector2(outside*(opening*2.-strike),3.*opening)
				arc = outside*(.28*opening-.12*strike)
			"gunner":
				shift += front*(windup*3.-shot*4.+swing*1.8)
				shift.y += 2.*opening+shot*2.
				arc = front.x*(.15*shot+.04*windup)+outside*.1*notice
			"crawler":
				shift += front*(swing*3.+strike*5.)
				shift.y += 2.*opening
				arc = outside*(.14*swing+.2*opening-.15*strike)
			_:
				shift += front*(swing*4.+strike*(8. if is_heavy else 6.)-3.*windup)
				shift += Vector2(outside*(3.*opening-3.*strike)*(1.-side_view),6.*opening-3.*strike)
				arc = outside*(.33*opening-.27*strike)+.13*swing
		shift -= _head_kick*1.5
		arc += outside*.12*kick.length()/5.
		# One layer sometimes contains both treads or all peripheral cables.
		# Keep these registered with their housing throughout recoil.
		if (mask & 48) != 48:
			var freedom := .48 if profile=="wing" else .21
			shift = chest.lerp(shift,freedom)
			arc *= freedom*.5
		# Short anchors cannot travel as far as a free wing. Keep the
		# shoulder inside the sleeve even on the leading attack frame.
		if profile in ["heavy","gunner","biped"]:
			var limit := 3. if is_heavy else 4.
			shift = chest+(shift-chest).limit_length(limit)
			arc = clampf(arc,-.16,.16)
		_pose(bones,arm,shift,arc)
	_seat_joints(bones)
	shot = move_toward(shot,0.,delta*7.5)
