class_name ServiceStation3D
extends Area3D

signal activated(station: ServiceStation3D)

@export_enum("merchant", "upgrade", "event", "reset") var station_type := "event"
@export var display_name := "废土终端"
@export var accent_color := Color(0.40, 0.82, 0.92)
## Base facility wrapper used only as a source of visual, body and interaction geometry.
@export var visual_scene: PackedScene
## 首次成交后是否解锁本房的「交易撤离」条件。
## 默认 true（商人房的既有契约）；作者锚点可显式关掉 —— 摆在普通战斗房里的贩卖机
## 不该顺手开一个撤离点，否则会改掉该关「只有撤离房能结算」的规则。
@export var unlocks_trade_extraction := true

## 作者锚点服务点的交互区在实体两侧各外扩多少米（见 `center_interaction_on_body()`）。
const INTERACTION_REACH_M := 1.6

var _player_in_range := false
var _prompt: Label3D
var _objective_label: Label3D
var _physical_collision: CollisionShape3D


func configure(type_id: String, title: String, color: Color) -> void:
	station_type = type_id
	display_name = title
	accent_color = color


func _ready() -> void:
	add_to_group("service_station_3d")
	add_to_group(PlayerInteractionController3D.PROVIDER_GROUP)
	collision_layer = 0
	collision_mask = 1
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_build_visual()


func get_interaction_candidate(_player: Player3D) -> Dictionary:
	if not _player_in_range:
		return {}
	return {
		"available": true,
		"interaction_id": "service_station:%d" % get_instance_id(),
		"position": global_position,
		"priority": 90 if station_type == "event" else 60,
		"prompt": _prompt.text if _prompt != null else "[E] %s" % display_name,
	}


## 文字提示牌退役为纯文案载体；可见反馈由常驻圆点承担。
func set_interaction_focus(_candidate: Dictionary, _focused: bool) -> void:
	pass


func get_interaction_dot_anchor() -> Vector3:
	if _prompt != null and is_instance_valid(_prompt):
		return _prompt.global_position
	return global_position + Vector3.UP * 1.92



func perform_interaction(_player: Player3D, _candidate: Dictionary) -> bool:
	if not _player_in_range:
		return false
	activated.emit(self)
	return true


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player_3d"):
		_player_in_range = true


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player_3d"):
		_player_in_range = false
		_prompt.visible = false


func _build_visual() -> void:
	if visual_scene != null:
		_build_facility_visual()
		return
	var metal := _material(Color(0.08, 0.11, 0.12), 0.72, 0.44)
	var trim := _material(accent_color.darkened(0.18), 0.42, 0.38)
	var glow := _material(accent_color, 0.12, 0.22, true)
	_add_box("Base", Vector3(0, 0.55, 0), Vector3(1.45, 1.1, 0.85), metal)
	var screen := _add_box("Screen", Vector3(0, 1.05, -0.48), Vector3(1.04, 0.54, 0.06), glow)
	screen.rotation_degrees.x = -12.0
	_add_box("Trim", Vector3(0, 0.28, -0.47), Vector3(1.22, 0.10, 0.07), trim)

	# 事件终端是房间必做目标，不能因为镜头裁切或模型载入异常留下“透明阻挡”。
	# 商店/改造台保留实体体积；事件终端只用交互 Area，不阻断角色移动。
	if station_type != "event":
		var body := StaticBody3D.new()
		body.name = "StationBody"
		body.collision_layer = 1
		body.collision_mask = 0
		add_child(body)
		_physical_collision = CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.45, 1.1, 0.85)
		_physical_collision.position = Vector3(0, 0.55, 0)
		_physical_collision.shape = shape
		body.add_child(_physical_collision)
	var interaction := CollisionShape3D.new()
	var interaction_shape := BoxShape3D.new()
	interaction_shape.size = Vector3(2.8, 2.2, 2.2)
	interaction.position = Vector3(0, 0.8, 0)
	interaction.shape = interaction_shape
	add_child(interaction)

	_prompt = Label3D.new()
	_prompt.position = Vector3(0, 1.92, 0)
	_prompt.text = (
		"[E] 结算房间事件"
		if station_type == "event"
		else "[E] %s" % display_name
	)
	_prompt.font_size = 38
	_prompt.pixel_size = 0.012
	_prompt.modulate = accent_color.lightened(0.22)
	_prompt.outline_size = 8
	_prompt.visible = false
	add_child(_prompt)
	if station_type == "event":
		_build_event_objective_marker(glow)


func _build_facility_visual() -> void:
	# Do not add the BaseFacility root to the tree: its base menu and signals must not run.
	var source := visual_scene.instantiate()
	for child_name in ["Visual", "StaticBody3D", "InteractionShape"]:
		var child := source.get_node(NodePath(child_name))
		# 运行节点不随包装保存。转移前清掉即将销毁的场景所有者。
		child.owner = null
		source.remove_child(child)
		add_child(child)
	_physical_collision = get_node("StaticBody3D/CollisionShape3D") as CollisionShape3D
	_prompt = source.get_node("PromptLabel").duplicate() as Label3D
	_prompt.text = "[E] %s" % display_name
	_prompt.visible = false
	add_child(_prompt)
	source.free()


## 把交互区从「来源包装的偏置」改成「绕实体居中、两面都能进」。
##
## 99F 设施包装里的 `InteractionShape` 是**偏一侧**的（`z=-0.74`，深度 3.35 ⇒ 只到
## `z=+0.93`，而实体正面在 `z=+0.77`）。那是给「机器背靠基地墙面」那个摆法算的。
## 局内按锚点摆时机器可能**不靠墙**，且正面（货窗 +Z）朝向房间，照抄偏置就会
## 「站在货窗前点不到、绕到背面才触发」—— 而 `visible` 由视野剔除控制，
## 玩家根本看不到背面有东西。
##
## 居中后交互区覆盖实体两侧各 `INTERACTION_REACH_M`，与朝向无关，摆哪都点得到。
func center_interaction_on_body() -> void:
	var interaction := get_node_or_null("InteractionShape") as CollisionShape3D
	var body := get_node_or_null("StaticBody3D/CollisionShape3D") as CollisionShape3D
	if interaction == null or body == null:
		return
	var box := interaction.shape as BoxShape3D
	if box == null:
		return
	var body_box := body.shape as BoxShape3D
	var depth := body_box.size.z if body_box != null else 0.0
	# 深度 = 实体厚度 + 两侧各留一段可站区；宽度取来源包装（它已覆盖机身全长）。
	box.size = Vector3(box.size.x, box.size.y, maxf(box.size.z, depth + INTERACTION_REACH_M * 2.0))
	interaction.position = Vector3(interaction.position.x, body.position.y, body.position.z)


func get_snapshot() -> Dictionary:
	return {
		"station_type": station_type,
		"display_name": display_name,
		"player_in_range": _player_in_range,
		"prompt_visible": _prompt != null and _prompt.visible,
		"objective_marker_visible": _objective_label != null and _objective_label.visible,
		"blocks_player": _physical_collision != null and not _physical_collision.disabled,
		"required_room_objective": bool(get_meta("required_room_objective", false)),
	}


func set_objective_resolved() -> void:
	if station_type != "event":
		return
	_player_in_range = false
	if _prompt != null:
		_prompt.visible = false
	for node_name in ["EventObjectiveFloorMarker", "EventObjectiveBeacon", "EventObjectiveLabel"]:
		var marker := get_node_or_null(node_name) as Node3D
		if marker != null:
			marker.visible = false
	set_deferred("monitoring", false)


func _build_event_objective_marker(glow: StandardMaterial3D) -> void:
	var marker_mesh := CylinderMesh.new()
	marker_mesh.top_radius = 1.75
	marker_mesh.bottom_radius = 1.75
	marker_mesh.height = 0.035
	marker_mesh.radial_segments = 32
	marker_mesh.material = glow
	var marker := MeshInstance3D.new()
	marker.name = "EventObjectiveFloorMarker"
	marker.position = Vector3(0, 0.025, 0)
	marker.mesh = marker_mesh
	add_child(marker)

	var beacon_mesh := BoxMesh.new()
	beacon_mesh.size = Vector3(0.08, 2.4, 0.08)
	beacon_mesh.material = glow
	var beacon := MeshInstance3D.new()
	beacon.name = "EventObjectiveBeacon"
	beacon.position = Vector3(0, 1.55, 0)
	beacon.mesh = beacon_mesh
	add_child(beacon)

	_objective_label = Label3D.new()
	_objective_label.name = "EventObjectiveLabel"
	_objective_label.position = Vector3(0, 2.85, 0)
	_objective_label.text = "事件目标 · 异常信号终端"
	_objective_label.font_size = 34
	_objective_label.pixel_size = 0.012
	_objective_label.modulate = accent_color.lightened(0.30)
	_objective_label.outline_size = 8
	_objective_label.no_depth_test = true
	add_child(_objective_label)


func _add_box(node_name: String, position: Vector3, size: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.position = position
	instance.mesh = mesh
	add_child(instance)
	return instance


func _material(color: Color, metallic: float, roughness: float, emission := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emission:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.8
	return material
