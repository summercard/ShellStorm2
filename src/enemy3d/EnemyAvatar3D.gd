class_name EnemyAvatar3D
extends Node3D
## 逻辑身份和碰撞尺寸沿用原档案。正式表现通过图集和骨骼蒙皮驱动。

const COLORS := {
	"fat_zombie03": Color(0.38, 0.43, 0.26),
	"fat_zombie21": Color(0.46, 0.50, 0.30),
	"melee_chaser": Color(0.58, 0.19, 0.12),
	"ranged_caster": Color(0.18, 0.44, 0.50),
	"summoner": Color(0.42, 0.22, 0.52),
	"shielded": Color(0.28, 0.34, 0.30),
	"exploder": Color(0.72, 0.30, 0.08),
	"ambusher": Color(0.14, 0.20, 0.18),
	"boss": Color(0.37, 0.12, 0.09),
	# —— CRT 干扰者及其两种定向召唤：先走现有程序化/正式占位资产，
	# 但保留独立颜色键，避免运行时 ID 静默落回默认小僵尸色。——
	"interferer_a": Color(0.82, 0.10, 0.22),
	"interferer_b": Color(0.12, 0.70, 0.46),
	"interferer_c": Color(0.24, 0.52, 0.92),
	"crt_lasher": Color(0.62, 0.20, 0.14),
	"crt_shooter": Color(0.96, 0.76, 0.16),
	"crt_orb": Color(0.62, 0.34, 0.17),
	# —— 远征03 复刻怪：**这一表只管"与借用基类不同色"的那几只**（2026-10-29）——
	#
	# 规则：颜色 = 它能伤害你的方式。远程族 5 只的身体色**与自己的弹幕色完全一致**
	# （对比 `Enemy3D._egt_projectile_color()`），玩家看怪的颜色就知道要躲什么弹。
	#
	# ⚠ 未在此登记的复刻怪**刻意**沿用基类色，靠 `_rebuild()` 的 `COLORS.get(enemy_kind, …)` 回退：
	#   egt_blobulon / egt_blobuloid / egt_blobulin → melee_chaser 暗红
	#     （分裂体就该长得跟母体一样，变色反而破坏"这是同一只怪炸开的"这层信息）
	#   egt_pinhead → exploder 橙
	#     （它就是标准爆炸怪，橙是这一族的基准色；变异的 nitra/bullat 才换色）
	"egt_bullet_kin": Color(0.20, 0.82, 0.92),
	"egt_bandana_kin": Color(0.36, 0.62, 0.98),
	"egt_veteran_kin": Color(0.98, 0.60, 0.28),
	"egt_red_shotgun": Color(0.92, 0.26, 0.26),
	"egt_blue_shotgun": Color(0.32, 0.52, 0.96),
	"egt_nitra": Color(0.58, 0.68, 0.18),
	"egt_bullat": Color(0.94, 0.80, 0.20),
	# 保险销头**显式写成 exploder 的橙**，而不是靠回退。
	# 理由：回退在数值上等价，但注册一致性探针无法区分「刻意同色」和「忘了登记」——
	# 一旦有人后来改了 exploder 的橙色，pinhead 会静默跟着变，而它是这一族的**基准色**。
	"egt_pinhead": Color(0.72, 0.30, 0.08),
	"egt_gunsinger": Color(0.64, 0.30, 0.82),
	# —— 第二批 21 只（2026-10-29）：全族覆盖，颜色仍守「身体色 = 弹色 = 伤你的方式」——
	# 本表只对**程序化外壳**生效（exploder / summoner 借来的那批）。
	# 借 melee_chaser / ranged_caster / fat_zombie03 的走 FORMAL_MODEL_TINT，原因见 §T3.4。
	# —— 子弹族：青 → 蓝 → 橙 → 玫红 → 紫 ——
	"egt_cardinal": Color(0.86, 0.30, 0.42),
	"egt_hollowpoint": Color(0.66, 0.42, 0.92),
	# —— 霰弹枪族：红 → 金黄 → 深蓝（老兵的金黄＝"必喷"警告色）——
	"egt_veteran_shotgun": Color(0.94, 0.72, 0.10),
	# —— 爆炸族：橙 → 黄绿 → 亮黄 → 红橙 → 紫金（王）——
	"egt_king_bullat": Color(0.62, 0.42, 0.78),
	"egt_grenat": Color(0.90, 0.34, 0.12),
	# —— 冲撞族：青绿 / 青（它们不炸，所以不占用暖色）——
	"egt_shotgat": Color(0.42, 0.78, 0.62),
	"egt_spirat": Color(0.36, 0.86, 0.86),
	# —— 书怪族：米白 / 蓝 / 绿，同血只换色（与弹形一一对应）——
	"egt_bookllet": Color(0.90, 0.88, 0.80),
	"egt_blue_bookllet": Color(0.44, 0.66, 0.98),
	"egt_green_bookllet": Color(0.52, 0.88, 0.48),
	# —— 法术族：淡紫 / 米黄 ——
	"egt_gunjurer": Color(0.72, 0.52, 1.0),
	"egt_gigi": Color(0.96, 0.82, 0.42),
	# —— 触发 / 逃逸族：金（钥匙）→ 青（运气）→ 暗紫 → 棕金（拟态）→ 淡黄 → 蓝紫 ——
	"egt_keybullet_kin": Color(0.98, 0.84, 0.24),
	"egt_chance_kin": Color(0.40, 0.86, 0.90),
	"egt_confirmed": Color(0.56, 0.36, 0.72),
	"egt_mimic": Color(0.70, 0.52, 0.26),
	"egt_gun_fairy": Color(0.98, 0.90, 0.60),
	"egt_gripmaster": Color(0.54, 0.48, 0.92),
	# —— 重型族：灰蓝 / 棕 ——
	"egt_chain_gunner": Color(0.62, 0.68, 0.80),
	"egt_gun_nut": Color(0.66, 0.50, 0.28),
}

## 远征03 复刻怪的**占位资产别名**（2026-10-29）。
##
## 业主指令：先用现有怪物资产把 EGT 第一层的怪做出来，美术后期再换。
## 这张表就是「套入」的**唯一落点** —— 新 kind 在表现层解析成一只已有怪的资产，
## 同时 `enemy_kind` **保留原名**（名字、血条、掉落、诊断仍按新 kind 走）。
##
## ⚠ 不加这张表的后果（本文件里已写过的同类坑）：`configure()` 开头是
## `var known := COLORS.has(kind) ...`，未知 kind 会被**静默降级成 `melee_chaser`** ——
## 表现退化成一只默认怪，日志一个字都不说。新怪种必须在这里登记，否则等于没做。
##
## 键 = 新怪种 ID，值 = 借用哪只怪的表现资产（必须是 `COLORS` 里已有的基类）。
const PROXY_ASSET_KIND := {
	# —— CRT 干扰者与定向召唤：明确借用姿态，不允许未知 ID 静默降级。——
	"interferer_a": "summoner",
	"interferer_b": "summoner",
	"interferer_c": "summoner",
	"crt_lasher": "melee_chaser",
	"crt_shooter": "ranged_caster",
	# —— 远程五兄弟：借保安僵尸（有枪、有射击动作）——
	"egt_bullet_kin": "ranged_caster",
	"egt_bandana_kin": "ranged_caster",
	"egt_veteran_kin": "ranged_caster",
	"egt_red_shotgun": "ranged_caster",
	"egt_blue_shotgun": "ranged_caster",
	# —— 布洛布三阶：借小僵尸（近战扑击动作正好对应接触伤害）——
	"egt_blobulon": "melee_chaser",
	"egt_blobuloid": "melee_chaser",
	"egt_blobulin": "melee_chaser",
	# —— 爆炸/冲撞系：借炸弹果（自爆动作）——
	"egt_pinhead": "exploder",
	"egt_nitra": "exploder",
	"egt_bullat": "exploder",
	# —— 辅助系：借蜂巢怪（原地施法姿态）——
	"egt_gunsinger": "summoner",
	# —— 第二批 21 只（2026-10-29）——
	# 选资产的唯一标准是**姿态对得上**：有枪的借保安僵尸、贴身的借小僵尸、
	# 会炸的借炸弹果、悬浮施法的借蜂巢怪、笨重的借胖子僵尸。
	# ⚠ 这张表是"这套占位会不会静默失效"的开关：漏登记 = 该 kind 在
	# `configure()` 里被判未知、静默降级成小僵尸，日志一个字都不说。
	"egt_cardinal": "ranged_caster",
	"egt_hollowpoint": "ranged_caster",
	"egt_veteran_shotgun": "ranged_caster",
	"egt_confirmed": "ranged_caster",
	"egt_gun_fairy": "ranged_caster",
	"egt_chancebulon": "melee_chaser",
	"egt_keybullet_kin": "melee_chaser",
	"egt_chance_kin": "melee_chaser",
	"egt_king_bullat": "exploder",
	"egt_shotgat": "exploder",
	"egt_grenat": "exploder",
	"egt_spirat": "exploder",
	"egt_bookllet": "summoner",
	"egt_blue_bookllet": "summoner",
	"egt_green_bookllet": "summoner",
	"egt_gunjurer": "summoner",
	"egt_gigi": "summoner",
	"egt_gripmaster": "summoner",
	"egt_mimic": "fat_zombie03",
	"egt_gun_nut": "fat_zombie03",
	"egt_chain_gunner": "fat_zombie03",
}


## 把怪种 ID 解析成**用于查表现资产**的基类。
## 未登记别名的 kind 原样返回 —— 这样旧怪种的行为逐字不变。
static func resolve_asset_kind(kind: String) -> String:
	return str(PROXY_ASSET_KIND.get(kind, kind))


static func _base_kind_for_asset(asset_kind: String) -> String:
	var base_kind := MonsterVariants.base_of(asset_kind)
	if base_kind.is_empty():
		base_kind = asset_kind
	return base_kind if COLORS.has(base_kind) else "melee_chaser"


const FOOTPRINT_PROFILES := {
	"fat_zombie03": {"radius": 0.88, "height": 3.142857},
	"fat_zombie21": {"radius": 0.88, "height": 3.142857},
	"melee_chaser": {"radius": 0.816, "height": 1.30},
	"ranged_caster": {"radius": 0.88, "height": 1.62},
	"summoner": {"radius": 1.22, "height": 1.82},
	"shielded": {"radius": 0.98, "height": 1.42},
	"exploder": {"radius": 0.88, "height": 1.28},
	"ambusher": {"radius": 1.22, "height": 0.86},
	"boss": {"radius": 1.92, "height": 2.30},
	"crt_orb": {"radius": 1.20, "height": 1.85},
}

const FORMAL_NORMAL_HEIGHTS := {"fat_zombie03": 3.142857, "fat_zombie21": 3.142857, "melee_chaser": 1.857143, "ranged_caster": 1.857143, "exploder": 1.15}

const PipelineKeeper := preload("res://src/enemy3d/MaterialPipelineKeeper.gd")
const Pixel := preload("res://src/pixel/enemies/monster.gd")
# Keep the shared mesh scene resident for the loading screen's first draw.
const PIXEL_SCENE := preload("res://src/pixel/enemies/monster.tscn")
const Skins := preload("res://src/pixel/enemies/skin_rules.gd")
const CrtRules := preload("res://src/enemy3d/CrtEnemyRules.gd")
const BLAST_EDGE := preload("res://src/enemy3d/blast_warning_edge.gdshader")
static var _blast_edge_material: ShaderMaterial
static var _state_ring_meshes: Dictionary = {}
var enemy_kind := "melee_chaser"
var _base_kind := "melee_chaser"
var ai_state := "idle"
var _ambush_revealed := true
var use_world_model_reserve := true
var _root: Node3D
var _tell_ring: MeshInstance3D
var _boss_content_id := ""
var _elite_content_id := ""
var _elite_presentation_asset_id := ""
var _formal_boss_root: Node3D
var _formal_elite_root: Node3D
var _pixel: Pixel
var _prefer_crt := false
var _crt_clip: StringName
var _crt_retire_seconds := .95
var _level_id := ""
var _source_id := ""
var _original_height := 0.0

static func common_warmup_kinds() -> Array[String]:
	# Every enemy shares one skinning pipeline and one atlas.
	return ["melee_chaser"]

static func formal_normal_scene_path_for(_kind: String) -> String:
	return "res://src/pixel/enemies/monster.tscn"

static func box_presentation_scene_paths_for(kind: String) -> Array[String]:
	return [formal_normal_scene_path_for(kind)]

static func can_attach_without_loading(_kind: String) -> bool:
	return Pixel.ink != null

static func instantiate_elite_visual(scene_path: String) -> Node3D:
	if not scene_path.begins_with("res://src/pixel/enemies/"):
		return null
	var packed := load(scene_path) as PackedScene
	return packed.instantiate() as Node3D if packed else null

func _level() -> String:
	var ancestor := get_parent()
	while ancestor:
		if ancestor.has_method("get_expedition_run_id") and ancestor.has_method("get_expedition_level_id"):
			var run := str(ancestor.call("get_expedition_run_id"))
			return run if not run.is_empty() else str(ancestor.call("get_expedition_level_id"))
		ancestor = ancestor.get_parent()
	return ""

func configure(kind: String, build_now := true, prefer_crt := false) -> void:
	if is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
	_root = null
	_pixel = null
	_tell_ring = null
	_formal_boss_root = null
	_formal_elite_root = null
	_elite_content_id = ""
	_elite_presentation_asset_id = ""
	_boss_content_id = ""
	_prefer_crt = prefer_crt
	_crt_clip = &"idle" if prefer_crt else &""
	_level_id = _level()
	_original_height = 0.
	enemy_kind = kind
	_base_kind = _base_kind_for_asset(resolve_asset_kind(kind))
	if build_now:
		attach_body()

func is_body_attached() -> bool:
	return is_instance_valid(_root)

func attach_body() -> void:
	if is_body_attached():
		return
	_root = Node3D.new()
	_root.name = "VisualRoot"
	add_child(_root)
	_tell_ring = MeshInstance3D.new()
	_tell_ring.name = "StateVFX"
	_tell_ring.position.y = .055
	_tell_ring.mesh = _state_ring_mesh(_procedural_size().x)
	_tell_ring.visible = ai_state == "telegraph"
	_root.add_child(_tell_ring)
	_use_skin(enemy_kind)

func _clear_skin() -> void:
	if is_instance_valid(_pixel):
		_root.remove_child(_pixel)
		_pixel.queue_free()
	_pixel = null
	_original_height = 0.0

func _use_skin(key: String, visual: Pixel = null) -> void:
	Pixel.load_bank()
	_source_id = key if Pixel.catalog.has(key) else _base_kind
	if not Pixel.catalog.has(_source_id):
		push_warning("Unknown enemy presentation: "+key)
		_source_id = "melee_chaser"
	if visual:
		_clear_skin()
		_pixel = visual
		if _pixel.get_parent():
			_pixel.reparent(_root, false)
		else:
			_root.add_child(_pixel)
		_pixel.visible = true
		_pixel.process_mode = Node.PROCESS_MODE_INHERIT
	elif not is_instance_valid(_pixel):
		var queue := preload("res://src/world3d/WorldPresentationQueue3D.gd").find_for(self) if use_world_model_reserve else null
		if queue != null:
			if _prefer_crt:
				_pixel = queue.take_crt(enemy_kind).get("visual") as Pixel
			else:
				_pixel = queue.take_normal_model(formal_normal_scene_path_for(key)) as Pixel
		if not _pixel:
			_pixel = PIXEL_SCENE.instantiate() as Pixel
		_pixel.name = "PixelBody"
		_root.add_child(_pixel)
	_refresh_sprite()

func _refresh_sprite() -> void:
	if not is_instance_valid(_pixel):
		return
	var enemy := get_parent()
	var height := get_footprint_height(enemy_kind)
	if enemy and enemy.has_method("get_world_body_height"):
		height = float(enemy.call("get_world_body_height"))
	var key := Skins.resolve(_source_id, _level_id, false)
	if is_equal_approx(_original_height,height) and key == _pixel.sprite_id:
		return
	_original_height = height
	var entry: Dictionary = Pixel.catalog[key]
	_pixel.bind_sprite(key,Skins.height(key,height,entry))
	_pixel.flying = Pixel.flies(enemy_kind) or float(entry.get("hover",0.))>0.

func configure_boss_content(content_id: String) -> bool:
	_boss_content_id = content_id
	if enemy_kind != "boss" or _root == null:
		return false
	var key := content_id if not content_id.is_empty() else "boss"
	if Skins.resolve(key,_level_id,true).is_empty() and content_id=="boss_monitor002":
		var packed := load(BossContentCatalog.PROTECTED_MONITOR_PROFILE.presentation_scene) as PackedScene
		if packed == null:
			return false
		_clear_skin()
		_formal_boss_root = packed.instantiate() as Node3D
		_root.add_child(_formal_boss_root)
		return true
	_use_skin(key)
	_formal_boss_root = _pixel
	return true

func configure_elite_content(content_id: String, asset_id: String, _scene_path: String, prepared: Node3D = null) -> bool:
	_elite_content_id = content_id
	_elite_presentation_asset_id = asset_id
	if _root == null or not Pixel.catalog.has(content_id):
		return false
	var path := "res://src/pixel/enemies/"+content_id+".tscn"
	var visual := prepared as Pixel
	if visual == null or visual.scene_file_path != path:
		visual = instantiate_elite_visual(path) as Pixel if ResourceLoader.exists(path) else null
	_use_skin(content_id,visual)
	_formal_elite_root = _pixel
	return true

func set_ai_state(state_id: String) -> void:
	ai_state = state_id
	if is_instance_valid(_tell_ring):
		if ai_state!="death_warning" and _tell_ring.material_override != null:
			_tell_ring.material_override = null
			_tell_ring.scale = Vector3.ONE
		_tell_ring.visible = ai_state == "telegraph" and not has_animated_boss()

func set_ambush_revealed(revealed: bool) -> void:
	_ambush_revealed = revealed

func _process(delta: float) -> void:
	if not is_instance_valid(_pixel) or not is_visible_in_tree():
		return
	_refresh_sprite()
	var e := get_parent() as Enemy3D
	if not e:
		return
	var pixel := _pixel
	var elevation := clampf(e.global_position.y - e._home_position.y, 0., 3.) if e._home_initialized else 0.
	var hover := maxf(0., float(Pixel.catalog[pixel.sprite_id].get("hover", 0.)) - elevation)
	if pixel.rig:
		pixel.heading = -e.global_basis.z
	if pixel.mechanism:
		pixel.mechanism.ring_clock = e._crt_ring_elapsed
	pixel.global_position = e.global_position + Vector3.UP * hover
	pixel.shadow.ground_drop = hover + (elevation if e.enemy_kind.begins_with("egt_") else 0.)
	pixel.motion = clampf(Vector2(e.velocity.x,e.velocity.z).length()*.46,0.,1.)
	if not pixel.rig:
		pixel.attack = move_toward(pixel.attack,1. if ai_state=="attack" else (.52 if ai_state=="telegraph" else 0.),delta*8.)
	pixel.warning = (.47+.37*sin(pixel.t*15.)) if ai_state in ["telegraph","death_warning"] else 0.
	if not _prefer_crt:
		var target := 1. if ai_state in ["dead","defeated"] else (.78 if not _ambush_revealed else 0.)
		pixel.fall = move_toward(pixel.fall,target,delta*3.)

# A vertical world offset projects too low on the pitched camera.
func pixel_head_offset() -> Vector3:
	if is_instance_valid(_pixel) and _pixel.rig:
		var camera := get_viewport().get_camera_3d()
		if camera:
			return camera.global_basis.y.normalized()*_pixel.body_height*1.22
	return Vector3.ZERO

func pixel_shot() -> void:
	if is_instance_valid(_pixel) and _pixel.rig:
		_pixel.rig.shot = 1.

func scatter_pixel_parts(hit: Vector3) -> void:
	if is_instance_valid(_pixel):
		_pixel.scatter_death(hit)

func flash_hit(play_hit_pose := true, damage_confirmed := false) -> void:
	if is_instance_valid(_pixel):
		if _pixel.rig and damage_confirmed:
			_refresh_sprite()
		_pixel.flash_hit()
		if _pixel.rig and play_hit_pose and damage_confirmed:
			var actor := get_parent() as Enemy3D
			if actor and actor.current_hp > 0:
				_pixel.rig.impact(actor._last_hit_direction,_pixel.global_basis,actor._hit_knockback)
	elif has_animated_boss():
		_formal_boss_root.call("flash_hit")

func show_impact(_direction: Vector3, _weight: int) -> void:
	if is_instance_valid(_pixel):
		_pixel.hurt = maxf(.62,_pixel.hurt)

func get_formal_death_duration() -> float:
	return 2. if has_animated_boss() and not _pixel else .38

func has_formal_normal() -> bool:
	return is_instance_valid(_pixel) and not has_animated_boss() and not has_animated_elite()

func get_component_snapshot() -> Dictionary:
	var id := _pixel.sprite_id if is_instance_valid(_pixel) else ""
	return {"enemy_kind":enemy_kind,"base_kind":_base_kind,"ai_state":ai_state,
		"body_attached":is_body_attached(),"components":["skeletal_model","state_vfx"] if _root else [],
		"component_count":2 if _root else 0,"pixel_skin":id,"level":_level_id,
		"presentation":{"clip":_pixel.action_id,"motion":_pixel.motion} if _pixel else {},
		"elite_content_id":_elite_content_id,"boss_content_id":_boss_content_id,
		"crt_clip":str(_crt_clip),"ambush_revealed":_ambush_revealed}

func has_crt_visual() -> bool:
	return _prefer_crt and is_instance_valid(_pixel)

func sample_crt_visual(phase: String, elapsed: float) -> void:
	if has_crt_visual():
		_crt_clip = StringName(phase)
		_pixel.power = 0. if phase=="off" else (clampf(elapsed/CrtRules.BOOT_SECONDS,.08,1.) if phase=="boot" else 1.)
		_pixel.fall = 0.
		if _pixel.mechanism:
			_pixel.mechanism.power_state(phase,elapsed)

func get_crt_clip() -> StringName:
	return _crt_clip

func begin_crt_death(active: bool) -> void:
	_crt_clip = &"death" if active else &"death_unpowered"
	# Keep the former playback windows so room settlement and revival stay synchronized.
	_crt_retire_seconds = .95 if not active or enemy_kind.begins_with("interferer_") else (43./24. if enemy_kind=="crt_orb" else 1.5)
	if has_crt_visual() and _pixel.mechanism:
		if not active:
			_pixel.hurt = 0.
		_pixel.mechanism.begin_death(_pixel.bones,active,_crt_retire_seconds)

func sample_crt_death(seconds: float) -> bool:
	if has_crt_visual():
		if _pixel.mechanism:
			_pixel.fall = _pixel.mechanism.sample_death(seconds)
			if _pixel.shadow:
				_pixel.shadow.visible = _pixel.fall<.45
		else:
			_pixel.fall = smoothstep(0.,_crt_retire_seconds,seconds)
	return seconds >= _crt_retire_seconds

func get_crt_shooter_muzzle_world() -> Variant:
	if has_crt_visual() and enemy_kind == "crt_shooter":
		return _pixel.get_screen_emitter_position()
	return null

func sync_presentation(state: String, state_time: float, speed: float,
		telegraph_duration: float, recovery_duration: float, _base_speed := 0., _delta := 0.) -> void:
	if _pixel:
		_pixel.motion = clampf(speed*.46,0.,1.)
		_pixel.action_id = ("running" if speed > .05 else "idle") if state in ["idle","chase"] else state
		if _pixel.rig:
			var actor := get_parent() as Enemy3D
			if _pixel.mechanism and actor and enemy_kind=="crt_orb":
				var distance := speed*_delta if state in CrtRules.ORB_ROLL_STATES else 0.
				_pixel.mechanism.travel(distance,actor.global_basis.x.length(),_delta)
			var discovering := state == "alert" and actor != null and actor._startup_active
			_pixel.rig.sync_action(state,state_time,telegraph_duration,recovery_duration,
					actor._startup_turn_sec if discovering else 0.,
					actor._startup_total if discovering else 0.)
		if _prefer_crt and _pixel.power >= 1.:
			_crt_clip = StringName(state)

static func get_footprint_profile(kind: String) -> Dictionary:
	return _footprint_profile(kind).duplicate()


## 头顶标记每步只读高度，避免为每只怪复制整份形体参数。
static func get_footprint_height(kind: String) -> float:
	return float(_footprint_profile(kind).get("height", 1.3))


static func _footprint_profile(kind: String) -> Dictionary:
	# 强化怪回退基类：变种的碰撞体形状照抄原怪，**不在这里放大**。
	# 世界尺寸由 `Enemy3D` 根节点的 `scale`（含变种体型倍率）统一放大，
	# 碰撞柱是它的子节点 ⇒ 自动跟随。在表里再乘一次 1.5 会放大两遍。
	#
	# 远征03 的复刻怪先过一层别名（`egt_*` → 借用的那只怪）：它们借的是**表现资产**，
	# 碰撞柱也就该跟被借的那只一致 —— 否则「模型是保安僵尸、碰撞柱是默认小僵尸」。
	var proxied := resolve_asset_kind(kind)
	var base_kind := MonsterVariants.base_of(proxied)
	var lookup := base_kind if not base_kind.is_empty() else proxied
	return FOOTPRINT_PROFILES.get(lookup, FOOTPRINT_PROFILES["melee_chaser"]) as Dictionary

func _procedural_size() -> Vector3:
	var body_size := Vector3(1.25, 1.15, 1.25)
	if _base_kind == "boss":
		body_size = Vector3(2.3, 2.1, 2.3)
	elif _base_kind in ["ranged_caster", "summoner"]:
		body_size = Vector3(1.05, 1.5, 1.05)
	elif _base_kind == "ambusher":
		body_size = Vector3(1.45, 0.72, 1.45)
	return body_size


func _state_ring_mesh(width: float) -> TorusMesh:
	var key := -width if _base_kind in ["fat_zombie03", "fat_zombie21"] else width
	if _state_ring_meshes.has(key):
		return _state_ring_meshes[key] as TorusMesh
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = width * 0.62
	ring_mesh.outer_radius = width * 0.72
	# The fat zombie also projects this mesh to its full 5 m blast radius.
	ring_mesh.rings = 64 if _base_kind in ["fat_zombie03", "fat_zombie21"] else 16
	ring_mesh.ring_segments = 5
	ring_mesh.material = _material(Color(1.0, 0.20, 0.08, 0.76), 0.0, 0.55, true, true)
	_state_ring_meshes[key] = ring_mesh
	return ring_mesh

func has_animated_boss() -> bool:
	return is_instance_valid(_formal_boss_root) and _formal_boss_root.has_method("sync_context")


func has_animated_elite() -> bool:
	return is_instance_valid(_formal_elite_root) and _formal_elite_root.has_method("sync_context")


func sync_death_warning(elapsed: float, duration: float, radius := 0.0) -> void:
	if is_instance_valid(_pixel) and _pixel.rig:
		_pixel.rig.sync_action("telegraph",elapsed,duration,0.,0.,0.)
	if radius > 0.0 and is_instance_valid(_tell_ring) and _base_kind in ["fat_zombie03", "fat_zombie21"]:
		if _blast_edge_material == null:
			_blast_edge_material = ShaderMaterial.new()
			_blast_edge_material.shader = BLAST_EDGE
			_blast_edge_material.render_priority = 4
		var size := (_tell_ring.mesh as TorusMesh).outer_radius
		var factor := radius / (size * _root.global_basis.x.length())
		_tell_ring.scale = Vector3(factor, 0.12, factor)
		_tell_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tell_ring.material_override = _blast_edge_material
		_tell_ring.set_instance_shader_parameter(&"outer_size", size)
		_tell_ring.set_instance_shader_parameter(&"charge_progress", clampf(elapsed / maxf(0.001, duration), 0.0, 1.0))

		_tell_ring.show()

func sync_elite_presentation(context: Dictionary) -> void:
	if has_animated_elite():
		_formal_elite_root.call("sync_context", context)
		if _pixel and _pixel.rig:
			var hit := float(context.get("hit_time",0.))
			var end := float(context.get("action_duration",0.))
			var elapsed := float(context.get("action_elapsed",0.)) if context.get("action_active",false) else -1.
			_sync_skill_window(elapsed,hit,end)


func get_animated_elite_root() -> Node3D:
	return _formal_elite_root if has_animated_elite() else null

## 已挂载的正式 Boss 表现根；没有则返回 null。
## 给 `Enemy3D` 读骨姿态用（受击体积要跟着骨骼走），不交出物理所有权。
func get_animated_boss_root() -> Node3D:
	return _formal_boss_root if has_animated_boss() else null

func sync_boss_presentation(context: Dictionary) -> void:
	if has_animated_boss():
		_formal_boss_root.sync_context(context)
		if _pixel and _pixel.rig:
			var actor := get_parent() as Enemy3D
			var spec: Dictionary = MonitorBossCombat.SKILLS.get(context.get("skill_id",""),{})
			if actor and actor.monitor_combat and not spec.is_empty():
				_sync_skill_window(actor.monitor_combat.elapsed,spec.windup,spec.end)
			else:
				_sync_skill_window(-1.,0.,0.)

func _sync_skill_window(elapsed: float, hit: float, end: float) -> void:
	var actor := get_parent() as Enemy3D
	if actor and actor.ai_state=="alert" and actor._startup_active:
		_pixel.rig.sync_action("alert",actor._state_time,0.,0.,actor._startup_turn_sec,actor._startup_total)
	elif elapsed<0. or hit<=0.:
		_pixel.rig.sync_action("idle",0.,0.,0.,0.,0.)
	elif elapsed<hit:
		_pixel.rig.sync_action("telegraph",elapsed,hit,0.,0.,0.)
	else:
		_pixel.rig.sync_action("recovery",elapsed-hit,0.,maxf(.35,end-hit),0.,0.)


func _material(color: Color, metallic: float, roughness: float, emission := false, alpha := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emission:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.7
	if alpha:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 留一份长命引用，别让管线缓存随这只怪一起消失（否则**每只怪**都要重编译，
	# 实测每次生成 200~320 ms）。见 `MaterialPipelineKeeper` 头注的实测表。
	PipelineKeeper.pin(material)
	return material
