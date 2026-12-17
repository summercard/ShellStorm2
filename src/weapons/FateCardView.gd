extends RefCounted
class_name FateCardView

## FateCardView — 命运卡的**图卡呈现层**（只负责表现，不碰任何玩法数据）
##
## 卡面取自 `assets/art/ui/fate_cards/ui_fate_card_<id>_v001.png`，
## 卡背统一取 `ui_fate_card_back_v001.png`。
##
## 缺图容错：`art_for()` 在找不到对应美术时返回 null，调用方据此回退到
## 程序绘制的卡面，保证补图完成前功能与画面都不崩。补图落地后无需改代码即自动生效。
##
## 逆位规则：**卡面图案绕中心旋转 180°，卡下功能文字保持正向**。
## 文字层不参与旋转，因此直接读 `card.short_description` 即为该方位的效果描述。

const ART_DIR := "res://assets/art/ui/fate_cards"
const ART_FMT := ART_DIR + "/ui_fate_card_%s_v001.png"
const BACK_PATH := ART_DIR + "/ui_fate_card_back_v001.png"
const SCOPE_GLYPH := preload("res://src/ui/weapon_build/FateScopeGlyph.gd")
const FACE_SCAN_SHADER_CODE := """
shader_type canvas_item;

// A restrained upward sheen for face art only (2026-10-15: bottom -> top, soft
// edges). The luminance gate keeps black card background from receiving any
// highlight.
uniform float scan_speed = 0.22;
uniform float scan_width = 0.10;
uniform float scan_strength = 0.16;

void fragment() {
    vec4 base = texture(TEXTURE, UV);
    float luminance = dot(base.rgb, vec3(0.2126, 0.7152, 0.0722));
    float visible_mask = smoothstep(0.045, 0.16, luminance) * step(0.02, base.a);
    float phase = fract(TIME * scan_speed);
    // Bottom -> top: the band centre travels from UV.y = 1.30 (below the card)
    // to -0.30 (above it). A slight x-slope keeps the sweep from looking mechanical.
    float center = mix(1.30, -0.30, phase);
    float scan_coord = UV.y + UV.x * 0.12;
    float distance_to_band = abs(scan_coord - center);
    // Soft edge: falloff starts at the band centre (smoothstep 0 -> 1.6 * width),
    // so there is no hard shoulder anywhere on the band.
    float band = 1.0 - smoothstep(0.0, scan_width * 1.6, distance_to_band);
    float sheen_mask = band * visible_mask * base.a;
    vec3 sheen = vec3(1.0, 0.98, 0.90) * (sheen_mask * scan_strength);
    COLOR = vec4(base.rgb + sheen, base.a);
}
"""

## 贴图缓存：stable_card_id -> Texture2D（null 表示确认无图，避免反复探测磁盘）
const FACE_CACHE_LIMIT := 24
static var _art_cache: Dictionary = {}
static var _back_texture: Texture2D = null
static var _back_probed := false
static var _scan_material: ShaderMaterial


## 每个地牢只保留四份面板资源，不持有上次报价、玩家、按钮或视口。
## 与卡图一样，正式 load 会领取同一份 Godot 缓存。每次轮询最多发起或收回一项。
class OfferResources:
	const PRESENTATION := "res://src/ui/weapon_build/FateHologramPresentation.gd"
	const CONFIRM := "res://src/ui/weapon_build/FateIrreversibleConfirm.gd"
	const BOARD := "res://assets/art/ui/weapon_build/weapon_build_board.tscn"
	const IMPACT := "res://assets/art/ui/weapon_build/vfx_card_socket_impact.tscn"
	const PATHS := [BOARD, PRESENTATION, CONFIRM, IMPACT]
	# 高画质仅按当前配置持有一个受限卡池。低配仍走候选预取。
	const MAX_POOL_FACES := 21
	var _optional: Array[String] = []
	var _next := 0
	var _reading := ""
	var _held: Dictionary = {}

	func plan_level(level_id: String) -> void:
		_optional.clear()
		var policy := preload("res://src/weapons/FateOfferPolicy.gd").policy(level_id)
		var ids: Array = policy.get("card_ids", [])
		if ids.is_empty():
			return
		_optional.append(BACK_PATH)
		for id in ids:
			if _optional.size() >= MAX_POOL_FACES + 1:
				break
			var path := ART_FMT % str(id).trim_prefix("fate_")
			if not _optional.has(path) and ResourceLoader.exists(path):
				_optional.append(path)


	func tick(requested: bool) -> void:
		if not _reading.is_empty():
			if ResourceLoader.load_threaded_get_status(_reading) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_collect()
			return
		var path: String
		if _next < PATHS.size() and (requested or not _optional.is_empty()):
			path = PATHS[_next]
			_next += 1
		elif not requested and not _optional.is_empty():
			path = _optional.pop_front()
		else:
			return
		if _held.has(path):
			return
		# 已由其他界面、上次候选或同场景预热读入时直接接管，避免重新排队。
		var cached := ResourceLoader.get_cached_ref(path)
		if cached != null:
			_held[path] = cached
		elif ResourceLoader.load_threaded_request(path) == OK:
			_reading = path

	func _collect() -> void:
		var asset := ResourceLoader.load_threaded_get(_reading)
		if asset != null:
			_held[_reading] = asset
		_reading = ""

	func require(path: String) -> Resource:
		# 仅到正式消费点才允许等当前资源。其它后台项目不会阻塞这里。
		if _reading == path:
			_collect()
		if not _held.has(path):
			var cached := ResourceLoader.get_cached_ref(path)
			_held[path] = cached if cached != null else load(path)
		return _held[path] as Resource

	func release() -> void:
		if not _reading.is_empty():
			_collect()
		_optional.clear()
		_held.clear()
		_next = 0


## 所有正逆位卡面使用相同的扫描参数，方位及贴图仍由各 TextureRect 管理。
static func scan_material() -> ShaderMaterial:
	if _scan_material == null:
		var shader := Shader.new()
		shader.code = FACE_SCAN_SHADER_CODE
		_scan_material = ShaderMaterial.new()
		_scan_material.shader = shader
	return _scan_material


## 只返回尚未持有的资源路径，预取不登记报价，也不建立 UI 实例。
static func preview_paths(cards: Array[FateCard]) -> PackedStringArray:
	var paths := PackedStringArray()
	if not _back_probed:
		paths.append(BACK_PATH)
	for card in cards:
		if card == null:
			continue
		var key := card.get_stable_card_id()
		if not key.is_empty() and not _art_cache.has(key):
			paths.append(ART_FMT % key.trim_prefix("fate_"))
	return paths


## 卡面贴图；没有对应美术时返回 null
static func art_for(card: FateCard) -> Texture2D:
	if card == null:
		return null
	var key := card.get_stable_card_id()
	if _art_cache.has(key):
		var hit := _art_cache[key] as Texture2D
		_art_cache.erase(key)
		_art_cache[key] = hit
		return hit
	var tex: Texture2D = null
	if not key.is_empty():
		var path := ART_FMT % key.trim_prefix("fate_")
		tex = _ready_or_load_texture(path)
	if _art_cache.size() >= FACE_CACHE_LIMIT:
		_art_cache.erase(_art_cache.keys()[0])
	_art_cache[key] = tex
	return tex


## 所有命运卡共用的卡背贴图
static func back_texture() -> Texture2D:
	if not _back_probed:
		_back_probed = true
		_back_texture = _ready_or_load_texture(BACK_PATH)
	return _back_texture


static func _ready_or_load_texture(path: String) -> Texture2D:
	var cached := ResourceLoader.get_cached_ref(path) as Texture2D
	if cached != null:
		return cached
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


static func has_art(card: FateCard) -> bool:
	return art_for(card) != null


## 卡下文字：作用域图标 + 功能短说明；武器卡可追加当前枪械命运槽信息。
static func caption_text(card: FateCard, target_detail := "", include_scope := true) -> String:
	if card == null:
		return ""
	var effect_text := card.short_description
	if effect_text.is_empty():
		effect_text = card.description
	var lines := ["%s  %s" % [FateCard.scope_symbol(card.scope), effect_text] if include_scope else effect_text]
	if not target_detail.is_empty():
		lines.append(target_detail)
	return "\n".join(lines)


## 铺一层等比居中的贴图到 host，返回该层。
## reversed = true 时图案绕中心旋转 180°（文字层不在此层内，故不受影响）。
static func build_art_layer(
	host: Control, tex: Texture2D, reversed: bool, layer_name: String
) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = layer_name
	rect.texture = tex
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if layer_name == "TarotArtFace":
		rect.material = scan_material()
	host.add_child(rect)
	# 枢轴同步用 lambda 而不是静态 Callable：静态方法的 Callable 在 bind 到不同
	# 控件时会被引擎判为「同一连接」而拒绝重复连接，导致只有首帧设对了枢轴，
	# 之后布局变化仍绕旧轴心旋转（表现为逆位卡面飞出容器）。
	var sync := func() -> void:
		if is_instance_valid(rect):
			rect.pivot_offset = rect.size * 0.5
	sync.call()
	rect.resized.connect(sync)
	host.resized.connect(sync)
	if reversed:
		rect.rotation = PI
	return rect


## 卡背层（同一张背图，逆位与否都相同）
static func build_back_layer(host: Control, layer_name := "TarotCardBack") -> TextureRect:
	var tex := back_texture()
	if tex == null:
		return null
	var rect := build_art_layer(host, tex, false, layer_name)
	return rect


## 翻面揭示：显示卡面层、隐藏卡背层；逆位时把**卡面图案**绕中心倒置。
## 只对贴图层做倒置——卡下功能文字不在这一层里，因此天然保持正向可读。
static func reveal(face: Control, back: Control, is_reversed: bool) -> void:
	if face != null and is_instance_valid(face):
		if face is TextureRect:
			face.pivot_offset = face.size * 0.5
			face.rotation = PI if is_reversed else 0.0
		face.visible = true
	if back != null and is_instance_valid(back):
		back.visible = false


## 返回居中等比贴图的实际绘制矩形，坐标相对于未旋转的宿主。
static func contained_texture_rect(box: Vector2, texture: Texture2D) -> Rect2:
	if texture == null:
		return Rect2(Vector2.ZERO, box)
	var texture_size := texture.get_size()
	if texture_size.x <= 0 or texture_size.y <= 0:
		return Rect2(Vector2.ZERO, box)
	var contained := texture_size * minf(box.x / texture_size.x, box.y / texture_size.y)
	return Rect2((box - contained) * 0.5, contained)


## 图标是牌面层的兄弟节点；显隐跟随牌面，但不继承逆位旋转。
static func build_scope_badge(host: Control, scope: int, face: Control) -> Control:
	var badge: Control = SCOPE_GLYPH.new()
	badge.name = "FateScopeBadge"
	badge.call("configure", scope)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.z_index = 1
	host.add_child(badge)
	var sync := func() -> void:
		if not is_instance_valid(badge) or not is_instance_valid(host):
			return
		var texture: Texture2D = face.texture if is_instance_valid(face) and face is TextureRect else null
		var actual := contained_texture_rect(host.size, texture)
		var edge := clampf(actual.size.x * 0.30, 20.0, 30.0)
		badge.size = Vector2.ONE * edge
		badge.position = actual.position + Vector2(2, 2)
		badge.visible = is_instance_valid(face) and face.visible
	sync.call()
	host.resized.connect(sync)
	if is_instance_valid(face):
		face.resized.connect(sync)
		face.visibility_changed.connect(sync)
	return badge


## 卡下功能文字（统一排版：居中、可换行、不参与卡面旋转）
static func build_caption(card: FateCard, font_size: int, min_width: float, target_detail := "", include_scope := true) -> Label:
	var label := Label.new()
	label.name = "FateFunctionCaption"
	label.text = caption_text(card, target_detail, include_scope)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(min_width, 0)
	label.add_theme_color_override("font_color", Color(0.87, 0.91, 0.95))
	label.add_theme_font_size_override("font_size", font_size)
	return label
