extends Node3D
## 显示器战斗时间轴的只读投影。地面危险范围用世界米，骨骼碎光用模型空间。
const BLUE := Color(0.08,0.68,0.96,0.94)
const ICE := Color(0.62,0.88,0.96,0.92)
const PINK := Color(0.66,0.22,0.44,0.78)
const GOLD := Color(1.0,0.86,0.23,1.0)
var surfaces: Array[ImmediateMesh] = []
var materials: Array[StandardMaterial3D] = []
var effect_snapshot: Dictionary = {}

func _ready() -> void:
	for color in [BLUE,ICE,PINK,GOLD]:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = color
		material.emission_enabled = true;material.emission = color;material.emission_energy_multiplier = 0.35
		var mesh := ImmediateMesh.new();surfaces.append(mesh);materials.append(material)
		var instance := MeshInstance3D.new();instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.extra_cull_margin = 20.0;add_child(instance)

func sync_effects(context: Dictionary, presenter: MonitorBossPresentation) -> void:
	if surfaces.is_empty():return
	var clip := str(context.get("action_id","idle"))
	var time := float(context.get("time",0.0))
	var active := bool(context.get("electric_active",false))
	var pulse := active and clip == "special_channel"
	var skill := str(context.get("skill_id",""))
	var spec: Dictionary = MonitorBossCombat.SKILLS.get(skill, {})
	var impact := 64.0/30.0 if clip == "heavy_spin_slam" else 32.0/30.0
	var center := Vector3(0,0.035,-1.4) if clip == "heavy_spin_slam" else Vector3(0,0.035,-3.2)
	if context.has("contact_point") and (not skill.is_empty() or active):
		center = to_local(context.contact_point)
		center.y = 0.045
	var hit := clip in ["heavy_spin_slam","melee_keyboard"] and time >= impact and time < impact+0.45
	var flash := (hit and time-impact < 1.0/30.0) or (clip == "stun_enter" and time >= 3.0/30.0 and time < 4.0/30.0)
	var spin := clip == "heavy_spin_slam" and time >= 0.6 and time < 1.65
	var whip := clip == "melee_cable" and time >= 0.79 and time <= 1.15
	var world_unit := 1.0 / maxf(0.001, global_basis.get_scale().x)
	var warning := float(context.get("telegraph_radius",0.0)) * world_unit
	# 插线段使用剪辑局部时间。接续准备段，避免预警在第 36 帧回零。
	var elapsed := time + 1.2 if clip == "special_insert" else time
	var charge := clampf(elapsed / float(spec.get("windup",1.0)), 0.0, 1.0)
	# dead 剪辑 monitor_tilt 高度在第 21 / 39 帧两次触底。
	var rebound := time >= 39.0/30.0
	var landing_age := time - (39.0/30.0 if rebound else 21.0/30.0)
	var landing := clip == "dead" and landing_age >= 0.0 and landing_age < 0.30
	var stunned := clip.begins_with("stun")
	effect_snapshot = {"electric_active":active,"yellow_flash":flash,"spin":spin,"impact":hit}
	for color in range(4):
		var mesh := surfaces[color]
		if mesh.get_surface_count() > 0:
			mesh.clear_surfaces()
		var draw_attack := (color < 3 and (spin or whip or hit or warning > 0.0)) or (active and color == 1) or (pulse and color == 0)
		if not (draw_attack or (landing and color < 2) or (stunned and color >= 2) or (flash and color == 3)):
			continue
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,materials[color])
		if warning > 0.0 and color < 3:
			_draw_warning(mesh, color, center, warning, world_unit, skill == "monitor_cable", charge, int(context.get("phase",1)))
		if spin and color < 3:
			var axle := presenter.bone_point("monitor_tilt")
			for sector in range(3):
				var angle := time*19.0 + sector*TAU/3.0 + color*0.17
				arc(mesh,axle,1.75+color*0.10,1.91+color*0.10,angle,angle+1.28,true)
		if whip and color < 3:
			arc(mesh,Vector3(0,0.32,0),4.6+color*0.16,4.93+color*0.16,-2.95+(time-0.8)*3.0,-0.20+(time-0.8)*3.0,false)
		if hit and color < 3:
			var age := time-impact
			var reach := float(spec.get("radius",5.2 if clip == "heavy_spin_slam" else 1.65)) * world_unit
			var radius := reach * (0.33 + 0.67 * ease(age / 0.45, 0.55) - color * 0.08)
			for sector in range(9):
				var angle := sector*TAU/9.0+color*0.2
				arc(mesh,center,radius,radius+0.16*(1.0-age/0.45),angle,angle+0.52,false)
			for shard in range(6):
				var a := shard*2.39996+color*0.3
				var point := center+Vector3(cos(a)*radius,0.14+sin(age*PI/0.45)*0.60,sin(a)*radius)
				var fade := 1.0-age/0.45
				quad(mesh,point,Vector3(0.10,0.0,0.05)*fade,Vector3.UP*0.21*fade)
		if flash and color == 3:
			var point := center if hit else Vector3(0,0.08,0)
			var radius := (3.6 if clip == "heavy_spin_slam" else 1.6) * world_unit
			# 同一帧黄闪留出透空的中心和径向间隔，让玩家与弹道仍然可读。
			for sector in range(12):
				var a := sector*TAU/12.0
				var ray := Vector3(cos(a),0,sin(a))*radius
				var half_width := ray.cross(Vector3.UP)*0.052
				var base := point+ray*0.23
				triangle(mesh,base-half_width,base+half_width,point+ray*(1.0 if sector%2 == 0 else 0.65))
		if landing and color < 2:
			_draw_landing(mesh, color, presenter.bone_point("monitor_tilt"), landing_age/0.30, rebound)
		if active and color == 1:
			# 一条连续电弧，避免三种颜色重绘同一路径和逐段分配数组。
			var a := presenter.bone_point("cable_01")
			var prior := a
			for segment in range(2,17):
				var b := presenter.bone_point("cable_%02d"%segment)
				for step in range(1,7):
					var u := step/6.0
					var angle := (segment + u)*TAU*1.5+time*22
					var p := a.lerp(b,u)+Vector3(cos(angle),sin(angle),0)*0.065
					ribbon(mesh,prior,p,0.032)
					prior = p
				a = b
		if pulse and color < 2:
			# 插头在 1.667 秒先接通，地面波只在 1.8 秒进入通电段后按 0.8 秒一次释放。
			var progress := fmod(time,0.8)/0.8
			var reach := float(spec.get("radius",7.0))
			var edge := lerpf(0.55,reach,ease(progress,0.55))
			var radius := (edge - color*0.19)*world_unit
			var width := lerpf(0.15,0.035,progress)*world_unit
			for sector in range(9):
				var angle := sector*TAU/9.0
				arc(mesh,center,radius-width,radius,angle,angle+0.54,false)
		if stunned and color >= 2:
			var head := presenter.bone_point("monitor_tilt")+Vector3(0,0.72,0)
			for star in range(5):
				if star%2 != color%2:continue
				var a := time*2.0+star*TAU/5.0
				var point := head+Vector3(cos(a)*0.95,sin(a*2.0)*0.1,sin(a)*0.55)
				for tip in range(10):
					var r1 := 0.17 if tip%2 == 0 else 0.075;var r2 := 0.17 if (tip+1)%2 == 0 else 0.075
					triangle(mesh,point,point+Vector3(cos(tip*TAU/10)*r1,sin(tip*TAU/10)*r1,0),point+Vector3(cos((tip+1)*TAU/10)*r2,sin((tip+1)*TAU/10)*r2,0))
		mesh.surface_end()

func _draw_warning(mesh: ImmediateMesh, color: int, center: Vector3, radius: float, unit: float, cone: bool, charge: float, phase: int) -> void:
	# 固定外缘指示真实范围；内侧冰蓝条随前摇填充；短玫红刻度每组 1/2/3 枚对应阶段。
	var span := deg_to_rad(160.0) if cone else TAU
	var start := -PI/2.0-span*0.5
	var step := span/12.0
	if color == 2:
		var marks := clampi(phase,1,3)
		for group in range(4):
			for mark in range(marks):
				var angle := start + (group*3 + 1.5)*step + (mark-(marks-1)*0.5)*step*0.16
				var facing := Vector3(cos(angle),0,sin(angle))
				var tick := facing.cross(Vector3.UP)*minf(0.065*unit, radius*step*0.052)
				quad(mesh, center+facing*(radius-0.39*unit), tick, facing*0.11*unit)
		return
	var outer := radius if color == 0 else radius-0.15*unit
	var width := (0.115 if color == 0 else 0.055+charge*0.055)*unit
	var fill := 0.94 if color == 0 else 0.05+0.87*charge
	for sector in range(12):
		var middle := start+(sector+0.5)*step
		arc(mesh,center,outer-width,outer,middle-step*fill*0.5,middle+step*fill*0.5,false)
	if cone and color == 0:
		for side in [start,start+span]:
			var direction := Vector3(cos(side),0,sin(side))
			quad(mesh,center+direction*radius*0.55,direction.cross(Vector3.UP)*0.045*unit,direction*radius*0.45)

func _draw_landing(mesh: ImmediateMesh, color: int, head: Vector3, progress: float, rebound: bool) -> void:
	var strength := 0.55 if rebound else 1.0
	for index in range(4):
		var angle := (index*2+color)*TAU/8.0
		var direction := Vector3(cos(angle),0,sin(angle))
		var point := Vector3(head.x,0.08,head.z) + direction*(0.78+strength*progress*1.25)
		point.y += sin(progress*PI)*strength*(0.18+0.1*color)
		var size := strength*(1.0-progress)
		quad(mesh,point,direction*size*0.18,Vector3.UP*size*0.065)

func arc(mesh: ImmediateMesh,center: Vector3,inner: float,outer: float,start: float,end: float,vertical: bool) -> void:
	# 按弧长分配段数，短刻度无需和整条挥鞭一样密。
	var steps := maxi(1,ceili(absf(end-start)*16.0))
	for i in range(steps):
		var a := lerpf(start,end,float(i)/steps);var b := lerpf(start,end,float(i+1)/steps)
		var av := Vector3(cos(a),sin(a) if vertical else 0.0,0.0 if vertical else sin(a))
		var bv := Vector3(cos(b),sin(b) if vertical else 0.0,0.0 if vertical else sin(b))
		triangle(mesh,center+av*inner,center+av*outer,center+bv*outer)
		triangle(mesh,center+av*inner,center+bv*outer,center+bv*inner)

func ribbon(mesh: ImmediateMesh,a: Vector3,b: Vector3,width: float) -> void:
	var normal := (b-a).cross(Vector3.FORWARD).normalized()*width
	triangle(mesh,a-normal,a+normal,b+normal);triangle(mesh,a-normal,b+normal,b-normal)

func quad(mesh: ImmediateMesh,p: Vector3,x: Vector3,y: Vector3) -> void:
	triangle(mesh,p-x-y,p+x-y,p+x+y);triangle(mesh,p-x-y,p+x+y,p-x+y)

func triangle(mesh: ImmediateMesh,a: Vector3,b: Vector3,c: Vector3) -> void:
	mesh.surface_add_vertex(a);mesh.surface_add_vertex(b);mesh.surface_add_vertex(c)
