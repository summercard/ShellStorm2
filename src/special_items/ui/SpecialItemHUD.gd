class_name SpecialItemHUD
extends PanelContainer

const TOTEM := preload("res://src/special_items/ui/SpecialSkillTotem.gd")
const ICON_SIZE := 52.0

var controller: SpecialItemController3D
var _icon: TOTEM
var _info: Label
var _shown_id := ""
var _cooling := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UIStyleFactory.make_prism_bare_style())
	var root := Control.new()
	root.custom_minimum_size = Vector2(96, 62)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_icon = TOTEM.new()
	_icon.name = "SkillIcon"
	root.add_child(_icon)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_icon.offset_left = 0.0
	_icon.offset_top = -ICON_SIZE * 0.5
	_icon.offset_right = ICON_SIZE
	_icon.offset_bottom = ICON_SIZE * 0.5
	# Keep the existing readout projection inspectable without drawing any text.
	_info = Label.new()
	_info.name = "SkillReadout"
	_info.hide()
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_info)
	visibility_changed.connect(_refresh)
	_refresh()

func configure(value: SpecialItemController3D) -> void:
	if is_instance_valid(controller) and controller.changed.is_connected(_on_changed):
		controller.changed.disconnect(_on_changed)
	controller = value
	if is_instance_valid(controller):
		controller.changed.connect(_on_changed)
	_refresh()

func _on_changed(state: Dictionary) -> void:
	_apply_snapshot(state)

func _process(_delta: float) -> void:
	# Render the controller's actual physics clock; never start a HUD timer.
	_refresh()

func _refresh() -> void:
	_apply_snapshot(controller.get_snapshot() if is_instance_valid(controller) else {})

func _apply_snapshot(state: Dictionary) -> void:
	if _info == null:
		return
	var skill_id := str(state.get("skill_id", ""))
	if skill_id != _shown_id:
		_shown_id = skill_id
		_icon.set_skill(skill_id)
	var remaining := int(state.get("remaining", 0))
	var total := float(state.get("cooldown_total", 0.0))
	var cooldown := float(state.get("cooldown_remaining", 0.0))
	var spent := not skill_id.is_empty() and remaining <= 0
	_cooling = not skill_id.is_empty() and not spent and total > 0.0 and cooldown > 0.0
	if spent:
		_icon.set_action_state(TOTEM.ActionState.SPENT)
	elif _cooling:
		_icon.set_action_state(TOTEM.ActionState.COOLING, 1.0 - cooldown / total)
	else:
		_icon.set_action_state(TOTEM.ActionState.READY)
	var readout := "" if skill_id.is_empty() else "%d/%d" % [remaining, int(state.get("max_uses", 0))]
	if _info.text != readout:
		_info.text = readout
	set_process(_cooling and is_visible_in_tree())

func get_ui_snapshot() -> Dictionary:
	return {"name": "", "info": _info.text if _info != null else "", "cooling": _cooling, "skill_id": _shown_id}
