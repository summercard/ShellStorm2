class_name InventoryUI
## 背包UI — 显示格子容量、保险格、物品拖放
## 支持独立 Panel（InventoryUI.tscn）或嵌入当前 3D HUD 的 Grid。

extends Control

signal item_clicked(slot_index: int, item: Dictionary)
signal item_to_insurance_requested(slot_index: int)
signal item_to_insurance_slot_requested(source_slot_index: int, insurance_slot_index: int, rotation: int)
signal item_extraction_requested(slot_index: int)
signal insurance_item_move_requested(slot_index: int, target_index: int, target_kind: String, rotation: int)
signal item_dropped_to_world(item: Dictionary, count: int)
signal inventory_changed()  ## 背包变化时发出（供 3D HUD 绑定）
signal inventory_open_changed(opened: bool)
signal weapon_slot_equip_requested(source_slot_index: int, weapon_slot_index: int)
signal equipped_weapon_to_inventory_requested(weapon_slot_index: int, target_slot_index: int)
signal equipped_weapon_drop_requested(weapon_slot_index: int)
signal attachment_slot_install_requested(source_slot_index: int, weapon_slot_index: int, attachment_slot_type: int)
signal attachment_slot_remove_requested(weapon_slot_index: int, attachment_slot_type: int, target_slot_index: int)
signal attachment_slot_drop_requested(weapon_slot_index: int, attachment_slot_type: int)
## 子弹模块装入某把武器的弹药槽（旧模块由玩法层放回背包）。
## 2026-10-19 起手动更换总闸关闭，本信号不再发出；保留接口给未来的工坊/测试流程。
signal bullet_module_install_requested(source_slot_index: int, weapon_slot_index: int)
signal quick_item_assignment_requested(quick_slot_index: int, item_id: String)
signal inventory_item_to_quick_requested(source_slot_index: int, quick_slot_index: int)
signal quick_item_move_requested(source_quick_index: int, target_index: int, target_kind: String)
signal quick_item_use_requested(quick_slot_index: int)
signal backpack_slot_equip_requested(source_slot_index: int)
signal equipped_backpack_to_inventory_requested(target_slot_index: int)
signal equipped_backpack_drop_requested()

@export var inventory_capacity: int = 40
@export var insurance_capacity: int = 16

## 独立模式：是否使用自己创建的Panel；false时依赖父节点已有Grid
@export var standalone_mode: bool = true
@export var accept_tab_shortcut := false
@export var shortcut_enabled := true

# 两个运行模块均为 RefCounted；保留 Variant 也允许测试替身 Node 注入。
var _inventory_module = null
var _insurance_module = null
var _quick_item_module = null
var _weapon_tree: WeaponAssemblyTree = null
var _weapon_owner: Node = null
var _backpack_owner: Node = null
var _slots: Array[Control] = []
var _insurance_slots: Array[Control] = []

## 独立模式的子节点（standalone_mode=true时由自己创建）
var inventory_panel: PanelContainer
var inventory_grid
var insurance_panel: PanelContainer
var insurance_grid: GridInventoryBoard
var inventory_shell: PanelContainer
var equipment_panel: PanelContainer
var equipment_weapon_slot: Control
var equipment_weapon_label: Label
var equipment_weapon_slots: Array[Control] = []
var equipment_weapon_labels: Array[Label] = []
var equipment_attachment_slots: Array = []
var equipment_fate_rows: Array[ScrollContainer] = []
var equipment_moon_fate_row: Control = null
var equipment_bullet_slots: Array[Control] = []
var _sun_fate_status: MenuButton
var special_equipment_slot: SpecialItemEquipmentSlot
var equipment_backpack_slot: Control
var equipment_backpack_label: Label
var quick_item_slots: Array[Control] = []
var quick_item_ids: Array[String] = ["", ""]
var equipment_hp_bar: ProgressBar
var equipment_hp_label: Label
var equipment_fate_label: Label
var drop_zone: Control
var sort_button: Button
var capacity_label: Label
var insurance_label: Label
var backdrop: ColorRect
var slot_staging: Control
var item_hover_card: PanelContainer
var item_hover_title: Label
var item_hover_body: Label
var drag_status_panel: PanelContainer
var drag_status_label: Label
var _world_drop_handler: Callable
var _standalone_ui_built := false
var _drag_feedback_active := false
var _drag_source_index := -1
var _drag_source_kind := ""
var _drag_item: Dictionary = {}
var _drag_rotation := 0
var _hovered_item_slot: Control = null
var character_preview: ItemModelIcon3D
var inventory_scroll: ScrollContainer
var close_button: Button
var _drag_cancelled := false

const SLOT_SIZE := 78
const FATE_SOCKET := preload("res://src/ui/weapon_build/WeaponBuildSocket.gd")
const FATE_TRACK := preload("res://src/ui/weapon_build/WeaponBuildTrack.gd")
# 月牌专用页脚：依实际正逆效果取简述，完整规则留在悬停和读屏说明。
const MOON_FATE_BRIEFS := {
	"fate_moon_vitality": ["生命上限增", "降上限回血"],
	"fate_moon_stride": ["移速提升", "慢行延无敌"],
	"fate_moon_dash": ["冲刺快冷却", "长冲刺慢冷"],
	"fate_moon_guard": ["受伤减免", "增伤并反弹"],
	"fate_moon_power": ["枪伤提升", "枪弱暴击多"],
	"fate_moon_room_heal": ["进房回血", "进扣清回"],
	"fate_moon_elite_heal": ["杀精英回血", "战精英得盾"],
	"fate_moon_first_hit": ["首伤减半", "首伤后减伤"],
	"fate_moon_last_stand": ["致命留命", "耗金续命"],
	"fate_moon_ammo": ["进房补弹", "进房快换弹"],
	"fate_mark_enemy": ["击杀抽牌", "十杀扣金抽"],
	"fate_bless_dead": ["低血熬增伤", "高血熬增伤"],
}
const BASE_INVENTORY_CAPACITY := 40
const SLOT_SCENE: PackedScene = preload("res://scenes/ItemSlot.tscn")
const ITEM_MODEL_ICON_SCENE: PackedScene = preload("res://assets/art/ui/inventory_3d/ui_item_model_icon_root.tscn")
const GRID_INVENTORY_BOARD_SCRIPT: Script = preload("res://src/ui/GridInventoryBoard.gd")

func _ready() -> void:
	print("[InventoryUI] ready module=%s grid=%s slots=%d standalone=%s" % [str(_inventory_module), str(inventory_grid), _slots.size(), standalone_mode])
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 350
	if not FateCardGameBridge.card_list_changed.is_connected(_refresh_run_fate_ui):
		FateCardGameBridge.card_list_changed.connect(_refresh_run_fate_ui)
	if standalone_mode:
		# 保留可交互物品格信号契约，完整战术背包则在首次打开时创建。
		_prepare_staged_inventory_slots()
		return
	_build_inventory_grid()
	_build_insurance_grid()
	_set_panel_positions()
	_set_inventory_panel_visibility(false)


func _ensure_standalone_ui() -> void:
	if not standalone_mode or _standalone_ui_built:
		return
	_setup_standalone_panels()
	_build_inventory_grid()
	_build_insurance_grid()
	_setup_interaction_feedback()
	set_meta("ui_style_exempt", true)
	_apply_inventory_style()
	# 仓储轨收编到棱镜线框：**只做外观层**——
	# prism_reskin_styleboxes 逐节点替换样式盒并原样沿用 content_margin（格子尺寸/行列/落位不变），
	# prism_normalize_label_colors 只把既有文字色映射到棱镜语义色。
	# 拖拽预检、占格判定、装备/拆分/丢弃逻辑一行未动。
	UIStyleFactory.prism_reskin_styleboxes(self)
	UIStyleFactory.prism_normalize_label_colors(self)
	_set_panel_positions()
	_standalone_ui_built = true
	_set_inventory_panel_visibility(false)


func _process(_delta: float) -> void:
	if item_hover_card != null and item_hover_card.visible:
		_position_item_hover_card()
	if _drag_feedback_active and not _drag_cancelled and inventory_grid != null and _inventory_module != null:
		var board := inventory_grid as Control
		var local_mouse := board.get_global_transform_with_canvas().affine_inverse() * get_viewport().get_mouse_position()
		var anchor := int(board.call("get_anchor_from_local_position", local_mouse))
		var valid := false
		if anchor >= 0 and _inventory_module.has_method("can_place_item_at"):
			valid = _validate_board_drop({"source_kind": _drag_source_kind, "source_index": _drag_source_index, "item": _drag_item}, anchor)
			board.call("set_grid_drag_preview", _drag_item, anchor, _drag_rotation, valid)
		else:
			board.call("clear_drag_preview")
	if _drag_feedback_active and not _drag_cancelled and insurance_grid != null:
		var local_mouse := insurance_grid.get_global_transform_with_canvas().affine_inverse() * get_viewport().get_mouse_position()
		var anchor := insurance_grid.get_anchor_from_local_position(local_mouse)
		if anchor >= 0:
			var payload := {"source_kind": _drag_source_kind, "source_index": _drag_source_index, "item": _drag_item}
			insurance_grid.set_grid_drag_preview(_drag_item, anchor, _drag_rotation, _validate_insurance_drop(payload, anchor))
		else:
			insurance_grid.clear_drag_preview()
	# 没有悬浮卡且没有棋盘拖拽时让 _process 进入睡眠。
	if (item_hover_card == null or not item_hover_card.visible) and not _drag_feedback_active:
		set_process(false)


func _prepare_staged_inventory_slots() -> void:
	if slot_staging != null:
		return
	slot_staging = Control.new()
	slot_staging.name = "InventorySlotStaging"
	slot_staging.visible = false
	slot_staging.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(slot_staging)
	for i in inventory_capacity:
		var slot := _create_slot()
		slot.name = "InvSlot_%d" % i
		slot.set_meta("slot_kind", "inventory")
		slot_staging.add_child(slot)
		_slots.append(slot)
		_connect_slot_signals(slot, i, true)

## 独立模式：创建自己的Panel和Grid层级
func _setup_standalone_panels() -> void:
	backdrop = ColorRect.new()
	backdrop.name = "InventoryBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 保留中央游戏画面：遮罩只压暗场景，不把它变成不可读的纯黑背景。
	backdrop.color = Color(0.008, 0.012, 0.020, 0.12)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	inventory_shell = PanelContainer.new()
	inventory_shell.name = "CharacterInventoryShell"
	# 角色装备是核心管理界面，使用接近全屏的响应式区域，避免固定 1000x620
	# 在窄窗口中裁切武器配件、背包装备和快捷栏。
	inventory_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inventory_shell.offset_left = 14.0
	inventory_shell.offset_top = 14.0
	inventory_shell.offset_right = -14.0
	inventory_shell.offset_bottom = -14.0
	inventory_shell.custom_minimum_size = Vector2.ZERO
	inventory_shell.add_theme_stylebox_override(
		"panel", StyleBoxEmpty.new()
	)
	inventory_shell.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(inventory_shell)

	var shell_margin := MarginContainer.new()
	shell_margin.add_theme_constant_override("margin_left", 0)
	shell_margin.add_theme_constant_override("margin_top", 0)
	shell_margin.add_theme_constant_override("margin_right", 0)
	shell_margin.add_theme_constant_override("margin_bottom", 0)
	inventory_shell.add_child(shell_margin)
	var columns := HBoxContainer.new()
	columns.name = "InventoryColumns"
	columns.add_theme_constant_override("separation", 0)
	shell_margin.add_child(columns)

	equipment_panel = PanelContainer.new()
	equipment_panel.name = "CharacterEquipmentPanel"
	equipment_panel.custom_minimum_size = Vector2(550, 0)
	equipment_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipment_panel.size_flags_stretch_ratio = 0.65
	columns.add_child(equipment_panel)
	var equipment_margin := MarginContainer.new()
	equipment_margin.add_theme_constant_override("margin_left", 12)
	equipment_margin.add_theme_constant_override("margin_top", 10)
	equipment_margin.add_theme_constant_override("margin_right", 12)
	equipment_margin.add_theme_constant_override("margin_bottom", 10)
	equipment_panel.add_child(equipment_margin)
	# 左侧装备栏内容用 ScrollContainer 兜底：fate 描述变长或字号变化时允许滚动而不是溢出 shell。
	var equipment_scroll := ScrollContainer.new()
	equipment_scroll.name = "EquipmentScroll"
	equipment_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	equipment_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	equipment_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	equipment_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var equipment_stack := VBoxContainer.new()
	equipment_stack.add_theme_constant_override("separation", 0)
	equipment_margin.add_child(equipment_stack)
	equipment_stack.add_child(equipment_scroll)
	# 丢弃位是内容区下方的独立兄弟节点，不是装备控件的父级或背衬。
	drop_zone = _create_slot()
	drop_zone.name = "EquipmentBottomDropZone"
	drop_zone.custom_minimum_size = Vector2(0, 46)
	drop_zone.set_meta("slot_kind", "drop")
	drop_zone.set_meta("invisible_drop_zone", true)
	drop_zone.accessibility_name = "丢弃物品"
	drop_zone.get_node("CountLabel").hide()
	_connect_slot_signals(drop_zone, -1, false)
	equipment_stack.add_child(drop_zone)
	var equipment_vbox := VBoxContainer.new()
	equipment_vbox.name = "EquipmentVBox"
	equipment_vbox.add_theme_constant_override("separation", 6)
	equipment_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipment_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	equipment_scroll.add_child(equipment_vbox)
	var equipment_title := Label.new()
	equipment_title.name = "CharacterEquipmentTitle"
	equipment_title.text = "装备"
	equipment_title.add_theme_font_size_override("font_size", 22)
	equipment_title.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0))
	var equipment_header := HBoxContainer.new()
	equipment_vbox.add_child(equipment_header)
	equipment_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipment_header.add_child(equipment_title)
	_sun_fate_status = MenuButton.new()
	_sun_fate_status.name = "SunFateStatus"
	_sun_fate_status.focus_mode = Control.FOCUS_ALL
	UIStyleFactory.apply_prism_button(_sun_fate_status, "ghost", 1, 12, 1, "none")
	equipment_header.add_child(_sun_fate_status)
	equipment_hp_label = Label.new()
	equipment_hp_label.name = "EquipmentHPLabel"
	equipment_hp_label.text = "生命 100 / 100"
	equipment_hp_label.visible = false
	equipment_vbox.add_child(equipment_hp_label)
	equipment_hp_bar = ProgressBar.new()
	equipment_hp_bar.name = "EquipmentHPBar"
	equipment_hp_bar.custom_minimum_size = Vector2(0, 8)
	equipment_hp_bar.max_value = 100
	equipment_hp_bar.value = 100
	equipment_hp_bar.show_percentage = false
	equipment_hp_bar.add_theme_stylebox_override("background", UIStyleFactory.make_progress_fill(Color(0.12, 0.04, 0.05)))
	equipment_hp_bar.add_theme_stylebox_override("fill", UIStyleFactory.make_progress_fill(Color(0.88, 0.22, 0.25)))
	equipment_vbox.add_child(equipment_hp_bar)
	var weapon_slots_row := HBoxContainer.new()
	weapon_slots_row.name = "EquipmentThreeColumns"
	weapon_slots_row.add_theme_constant_override("separation", 12)
	weapon_slots_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	equipment_vbox.add_child(weapon_slots_row)
	for weapon_slot_index in range(2):
		var slot_box := VBoxContainer.new()
		slot_box.name = "MainWeaponColumn" if weapon_slot_index == 0 else "SecondaryWeaponColumn"
		slot_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		weapon_slots_row.add_child(slot_box)
		_add_equipment_caption(slot_box, "[1] 主武器" if weapon_slot_index == 0 else "[2] 副武器")
		var weapon_slot := _create_slot()
		weapon_slot.name = "MainWeaponEquipmentSlot" if weapon_slot_index == 0 else "SecondaryWeaponEquipmentSlot"
		weapon_slot.custom_minimum_size = Vector2(158, 116)
		if weapon_slot.has_method("set_slot_index"):
			weapon_slot.call("set_slot_index", weapon_slot_index)
		weapon_slot.set_meta("slot_kind", "weapon_%d" % weapon_slot_index)
		weapon_slot.set_meta("weapon_slot_index", weapon_slot_index)
		_connect_slot_signals(weapon_slot, weapon_slot_index, false)
		slot_box.add_child(weapon_slot)
		equipment_weapon_slots.append(weapon_slot)
		var weapon_label := Label.new()
		weapon_label.name = "MainWeaponEquipmentLabel" if weapon_slot_index == 0 else "SecondaryWeaponEquipmentLabel"
		weapon_label.hide()
		slot_box.add_child(weapon_label)
		equipment_weapon_labels.append(weapon_label)

		var bullet_slot := _create_slot()
		bullet_slot.name = "Weapon%dBulletSlot" % weapon_slot_index
		bullet_slot.custom_minimum_size = Vector2(50, 50)
		bullet_slot.set_meta("slot_kind", "bullet_display_%d" % weapon_slot_index)
		bullet_slot.set_meta("drag_disabled", true)
		# PASS 保留弹药悬停详情，也可把合规的整枪拖放交回父级枪格。
		bullet_slot.ready.connect(func() -> void: bullet_slot.mouse_filter = Control.MOUSE_FILTER_PASS)
		bullet_slot.get_node("CountLabel").hide()
		_connect_slot_signals(bullet_slot, weapon_slot_index, false)
		weapon_slot.add_child(bullet_slot)
		bullet_slot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		bullet_slot.offset_left = -56
		bullet_slot.offset_right = -6
		bullet_slot.offset_top = 6
		bullet_slot.offset_bottom = 56
		equipment_bullet_slots.append(bullet_slot)

		var fate_row := _new_fate_scroll("Weapon%dFateCardRow" % weapon_slot_index, 118)
		slot_box.add_child(fate_row)
		equipment_fate_rows.append(fate_row)
		var attachment_title := Label.new()
		attachment_title.text = "配件"
		attachment_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		attachment_title.add_theme_font_size_override("font_size", 10)
		attachment_title.add_theme_color_override("font_color", UIPalette.TEXT_SECONDARY)
		slot_box.add_child(attachment_title)
		var attachment_grid := GridContainer.new()
		attachment_grid.name = "WeaponAttachmentGrid_%d" % weapon_slot_index
		attachment_grid.columns = 3
		attachment_grid.add_theme_constant_override("h_separation", 4)
		attachment_grid.add_theme_constant_override("v_separation", 4)
		attachment_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot_box.add_child(attachment_grid)
		var weapon_attachment_slots: Array[Control] = []
		for attachment_slot_type in AssemblyNode.PUBLIC_ATTACHMENT_SLOTS:
			var attachment_slot := _create_slot()
			attachment_slot.name = "Weapon%dAttachment_%s" % [
				weapon_slot_index,
				AssemblyNode.get_attachment_slot_key(attachment_slot_type).capitalize(),
			]
			attachment_slot.custom_minimum_size = Vector2(50, 50)
			attachment_slot.set_meta("slot_kind", "attachment_%d_%d" % [weapon_slot_index, attachment_slot_type])
			attachment_slot.set_meta("weapon_slot_index", weapon_slot_index)
			attachment_slot.set_meta("attachment_slot_type", attachment_slot_type)
			attachment_slot.set_meta("accepted_subtype", _attachment_item_subtype(attachment_slot_type))
			if attachment_slot.has_method("set_slot_index"):
				attachment_slot.call("set_slot_index", attachment_slot_type)
			_connect_slot_signals(attachment_slot, attachment_slot_type, false)
			if attachment_slot.has_signal("slot_clicked"):
				attachment_slot.slot_clicked.connect(
					_on_attachment_slot_clicked.bind(weapon_slot_index, attachment_slot_type)
				)
			var abbreviation := Label.new()
			abbreviation.name = "AttachmentSlotCaption"
			abbreviation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			abbreviation.mouse_filter = Control.MOUSE_FILTER_IGNORE
			abbreviation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			abbreviation.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			abbreviation.add_theme_font_size_override("font_size", 9)
			abbreviation.text = AssemblyNode.get_attachment_slot_display_name(attachment_slot_type)
			attachment_slot.add_child(abbreviation)
			attachment_grid.add_child(attachment_slot)
			weapon_attachment_slots.append(attachment_slot)
		equipment_attachment_slots.append(weapon_attachment_slots)
	equipment_weapon_slot = equipment_weapon_slots[0]
	equipment_weapon_label = equipment_weapon_labels[0]
	_build_character_equipment_column(weapon_slots_row)

	var moon_fate_title := _add_equipment_caption(equipment_vbox, "月亮命运")
	moon_fate_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var moon_scroll := _new_fate_scroll("MoonFateScroll", 116)
	equipment_vbox.add_child(moon_scroll)
	var moon_row := HBoxContainer.new()
	moon_row.name = "MoonFateCardRow"
	moon_row.add_theme_constant_override("separation", 8)
	moon_scroll.add_child(moon_row)
	equipment_moon_fate_row = moon_row
	equipment_fate_label = Label.new()
	equipment_fate_label.name = "RunFateStateLabel"
	equipment_fate_label.visible = false
	equipment_fate_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	equipment_fate_label.add_theme_font_size_override("font_size", 12)
	equipment_fate_label.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))
	equipment_vbox.add_child(equipment_fate_label)
	_refresh_run_fate_ui()

	inventory_panel = PanelContainer.new()
	inventory_panel.name = "InventoryPanel"
	inventory_panel.add_theme_stylebox_override(
		"panel",
		UIStyleFactory.make_panel_with_border(1, UIPalette.BORDER_NORMAL, 6, 1),
	)
	inventory_panel.custom_minimum_size = Vector2(432, 0)
	inventory_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inventory_panel.size_flags_stretch_ratio = 0.35
	inventory_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inventory_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	columns.add_child(inventory_panel)

	var inventory_margin := MarginContainer.new()
	inventory_margin.add_theme_constant_override("margin_left", 14)
	inventory_margin.add_theme_constant_override("margin_top", 12)
	inventory_margin.add_theme_constant_override("margin_right", 14)
	inventory_margin.add_theme_constant_override("margin_bottom", 12)
	inventory_panel.add_child(inventory_margin)
	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.add_theme_constant_override("separation", 10)
	inventory_margin.add_child(vbox)
	var header := HBoxContainer.new()
	vbox.add_child(header)
	capacity_label = Label.new()
	capacity_label.name = "CapacityLabel"
	capacity_label.text = "背包容量 0/12"
	capacity_label.add_theme_font_size_override("font_size", 17)
	capacity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(capacity_label)
	sort_button = Button.new()
	sort_button.name = "SortButton"
	sort_button.text = "整理"
	sort_button.custom_minimum_size = Vector2(70, 34)
	UIStyleFactory.apply_button_style(sort_button, UIStyleFactory.make_button_style())
	sort_button.pressed.connect(_on_sort_pressed)
	header.add_child(sort_button)
	var shortcut_hint := Label.new()
	shortcut_hint.name = "ShortcutHint"
	shortcut_hint.text = "拖动摆放  /  R 旋转  /  右键保险"
	shortcut_hint.add_theme_font_size_override("font_size", 12)
	shortcut_hint.add_theme_color_override("font_color", UIPalette.TEXT_SECONDARY)
	vbox.add_child(shortcut_hint)

	inventory_grid = GRID_INVENTORY_BOARD_SCRIPT.new()
	inventory_grid.name = "InventoryGrid"
	inventory_grid.set_meta("grid_inventory_board", true)
	inventory_scroll = ScrollContainer.new()
	inventory_scroll.name = "InventoryScroll"
	inventory_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inventory_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inventory_scroll.custom_minimum_size.y = 180
	vbox.add_child(inventory_scroll)
	inventory_scroll.add_child(inventory_grid)
	inventory_grid.drop_validator = _validate_board_drop
	inventory_grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	insurance_panel = PanelContainer.new()
	insurance_panel.name = "InsurancePanel"
	# 保险格使用金色调，区别于普通背包
	var ins_style := StyleBoxFlat.new()
	ins_style.bg_color = UIPalette.BG_DARK
	ins_style.set_border_width_all(1)
	ins_style.set_border_color(UIPalette.TEXT_GOLD)
	ins_style.set_corner_radius_all(6)
	insurance_panel.add_theme_stylebox_override("panel", ins_style)
	insurance_panel.custom_minimum_size = Vector2(0, 96)
	insurance_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	vbox.add_child(insurance_panel)
	
	var ins_vbox := VBoxContainer.new()
	ins_vbox.name = "VBox"
	insurance_panel.add_child(ins_vbox)
	
	insurance_label = Label.new()
	insurance_label.name = "InsuranceLabel"
	insurance_label.text = "保险柜"
	ins_vbox.add_child(insurance_label)
	
	insurance_grid = GRID_INVENTORY_BOARD_SCRIPT.new()
	insurance_grid.name = "InsuranceGrid"
	insurance_grid.slot_kind = "insurance"
	insurance_grid.drop_validator = _validate_insurance_drop
	ins_vbox.add_child(insurance_grid)

	close_button = Button.new()
	close_button.name = "CloseInventoryButton"
	close_button.text = "返回游戏    [I / Esc]"
	close_button.custom_minimum_size.y = 36
	close_button.pressed.connect(func() -> void: set_inventory_panel_open(false))
	vbox.add_child(close_button)


func _add_equipment_caption(parent: Control, text: String) -> Label:
	var caption := Label.new()
	caption.text = text
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 12)
	caption.add_theme_color_override("font_color", UIPalette.TEXT_SECONDARY)
	parent.add_child(caption)
	return caption


func _build_character_equipment_column(columns: HBoxContainer) -> void:
	var center := VBoxContainer.new()
	center.name = "CharacterEquipmentColumn"
	center.add_theme_constant_override("separation", 6)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(center)
	columns.move_child(center, 1)
	character_preview = ITEM_MODEL_ICON_SCENE.instantiate() as ItemModelIcon3D
	character_preview.name = "CharacterPreview"
	character_preview.custom_minimum_size = Vector2(158, 204)
	character_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	character_preview.icon_resolution = 384
	character_preview.configure_custom_model(_create_character_preview, "avatar_full")
	center.add_child(character_preview)

	var support := HBoxContainer.new()
	support.name = "EquipmentSupportRow"
	support.add_theme_constant_override("separation", 12)
	center.add_child(support)
	var backpack := VBoxContainer.new()
	backpack.name = "BackpackEquipmentSection"
	backpack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	support.add_child(backpack)
	_add_equipment_caption(backpack, "背包装备")
	equipment_backpack_slot = _create_slot()
	equipment_backpack_slot.name = "BackpackEquipmentSlot"
	equipment_backpack_slot.custom_minimum_size = Vector2(50, 50)
	equipment_backpack_slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	equipment_backpack_slot.set_meta("slot_kind", "backpack")
	equipment_backpack_slot.call("set_slot_index", 0)
	_connect_slot_signals(equipment_backpack_slot, 0, false)
	backpack.add_child(equipment_backpack_slot)
	equipment_backpack_label = Label.new()
	equipment_backpack_label.name = "BackpackEquipmentLabel"
	equipment_backpack_label.hide()
	backpack.add_child(equipment_backpack_label)
	special_equipment_slot = preload("res://assets/art/ui/special_items/ui_special_item_equipment_slot_root.tscn").instantiate() as SpecialItemEquipmentSlot
	special_equipment_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	support.add_child(special_equipment_slot)
	_bind_special_equipment()

	_add_equipment_caption(center, "快捷物品")
	var quick_row := HBoxContainer.new()
	quick_row.name = "QuickItemEquipmentSection"
	quick_row.alignment = BoxContainer.ALIGNMENT_CENTER
	quick_row.add_theme_constant_override("separation", 12)
	center.add_child(quick_row)
	for quick_index in range(2):
		var quick_slot := _create_slot()
		quick_slot.name = "QuickItemSlot_%d" % quick_index
		quick_slot.custom_minimum_size = Vector2(50, 50)
		quick_slot.set_meta("slot_kind", "quick_%d" % quick_index)
		quick_slot.set_meta("drag_disabled", true)
		quick_slot.call("set_slot_index", quick_index)
		_connect_slot_signals(quick_slot, quick_index, false)
		quick_row.add_child(quick_slot)
		quick_item_slots.append(quick_slot)


func _new_fate_scroll(scroll_name: String, height: float) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = scroll_name
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	return scroll


func _setup_interaction_feedback() -> void:
	item_hover_card = PanelContainer.new()
	item_hover_card.name = "ItemHoverCard"
	item_hover_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	item_hover_card.custom_minimum_size = Vector2(350, 0)
	item_hover_card.size = Vector2(350, 180)
	item_hover_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_hover_card.z_index = 900
	item_hover_card.visible = false
	var hover_style := UIStyleFactory.make_panel_with_border(0, Color(0.28, 0.86, 1.0), 7, 2)
	hover_style.set_content_margin_all(12)
	item_hover_card.add_theme_stylebox_override("panel", hover_style)
	var hover_box := VBoxContainer.new()
	hover_box.add_theme_constant_override("separation", 6)
	item_hover_card.add_child(hover_box)
	item_hover_title = Label.new()
	item_hover_title.add_theme_font_size_override("font_size", 18)
	item_hover_title.add_theme_color_override("font_color", UIPalette.TEXT_GOLD)
	hover_box.add_child(item_hover_title)
	item_hover_body = Label.new()
	item_hover_body.custom_minimum_size = Vector2(326, 0)
	item_hover_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item_hover_body.add_theme_font_size_override("font_size", 13)
	item_hover_body.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0))
	hover_box.add_child(item_hover_body)
	add_child(item_hover_card)

	drag_status_panel = PanelContainer.new()
	drag_status_panel.name = "DragStatusPanel"
	drag_status_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	drag_status_panel.position = Vector2(-230, 78)
	drag_status_panel.custom_minimum_size = Vector2(460, 54)
	drag_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_status_panel.z_index = 950
	drag_status_panel.visible = false
	var drag_style := UIStyleFactory.make_panel_with_border(0, Color(0.30, 0.88, 1.0), 6, 2)
	drag_style.set_content_margin_all(9)
	drag_status_panel.add_theme_stylebox_override("panel", drag_style)
	drag_status_label = Label.new()
	drag_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drag_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	drag_status_label.add_theme_color_override("font_color", Color(0.70, 0.96, 1.0))
	drag_status_panel.add_child(drag_status_label)
	add_child(drag_status_panel)

## 绑定 inventory module
func set_inventory_module(module) -> void:
	_inventory_module = module
	print("[InventoryUI] set module=%s inventory_changed=%s capacity_changed=%s" % [str(module), module != null and module.has_signal("inventory_changed"), module != null and module.has_signal("capacity_changed")])
	if _inventory_module.has_signal("inventory_changed"):
		_inventory_module.inventory_changed.connect(_on_inventory_changed)
	if _inventory_module.has_signal("capacity_changed"):
		_inventory_module.capacity_changed.connect(_on_capacity_changed)
	_refresh_inventory_ui()

func set_insurance_module(module) -> void:
	_insurance_module = module
	if _insurance_module != null and _insurance_module.has_method("get_max_slots"):
		var module_capacity := maxi(0, int(_insurance_module.call("get_max_slots")))
		if insurance_capacity != module_capacity:
			insurance_capacity = module_capacity
			_build_insurance_grid()
	if _insurance_module.has_signal("insurance_changed"):
		_insurance_module.insurance_changed.connect(_on_insurance_changed)
	_refresh_insurance_ui()


func set_quick_item_module(module) -> void:
	if _quick_item_module != null and _quick_item_module.has_signal("inventory_changed"):
		if _quick_item_module.inventory_changed.is_connected(_on_quick_item_module_changed):
			_quick_item_module.inventory_changed.disconnect(_on_quick_item_module_changed)
	_quick_item_module = module
	if _quick_item_module != null and _quick_item_module.has_signal("inventory_changed"):
		_quick_item_module.inventory_changed.connect(_on_quick_item_module_changed)
	_refresh_quick_item_ui()


func set_weapon_tree(tree: WeaponAssemblyTree) -> void:
	if _weapon_tree != null and _weapon_tree.tree_changed.is_connected(_on_weapon_tree_changed):
		_weapon_tree.tree_changed.disconnect(_on_weapon_tree_changed)
	_weapon_tree = tree
	if _weapon_tree != null and not _weapon_tree.tree_changed.is_connected(_on_weapon_tree_changed):
		_weapon_tree.tree_changed.connect(_on_weapon_tree_changed)
	_refresh_inventory_ui()


func set_weapon_owner(owner: Node) -> void:
	if _weapon_owner != null and is_instance_valid(_weapon_owner) and _weapon_owner.has_signal(
		"weapon_instance_changed"
	):
		if _weapon_owner.weapon_instance_changed.is_connected(_on_equipped_weapon_instance_changed):
			_weapon_owner.weapon_instance_changed.disconnect(_on_equipped_weapon_instance_changed)
	if _weapon_owner != null and is_instance_valid(_weapon_owner) and _weapon_owner.has_signal("hp_changed"):
		if _weapon_owner.hp_changed.is_connected(_on_owner_hp_changed):
			_weapon_owner.hp_changed.disconnect(_on_owner_hp_changed)
	_weapon_owner = owner
	_bind_special_equipment()
	if _weapon_owner != null and _weapon_owner.has_signal("weapon_instance_changed"):
		if not _weapon_owner.weapon_instance_changed.is_connected(_on_equipped_weapon_instance_changed):
			_weapon_owner.weapon_instance_changed.connect(_on_equipped_weapon_instance_changed)
	if _weapon_owner != null and _weapon_owner.has_signal("hp_changed"):
		if not _weapon_owner.hp_changed.is_connected(_on_owner_hp_changed):
			_weapon_owner.hp_changed.connect(_on_owner_hp_changed)
		_on_owner_hp_changed(
			int(_weapon_owner.get("current_hp")), int(_weapon_owner.get("max_hp"))
		)
	_refresh_equipment_ui()
	_refresh_inventory_ui()


func _bind_special_equipment() -> void:
	if special_equipment_slot == null:
		return
	var controller: SpecialItemController3D
	if is_instance_valid(_weapon_owner) and _weapon_owner.has_method("get_special_item_controller"):
		controller = _weapon_owner.call("get_special_item_controller") as SpecialItemController3D
	special_equipment_slot.configure(controller, self)


func try_close_special_skill_picker() -> bool:
	return is_instance_valid(special_equipment_slot) and special_equipment_slot.close_picker()


func set_backpack_owner(owner: Node) -> void:
	if _backpack_owner != null and is_instance_valid(_backpack_owner) and _backpack_owner.has_signal(
		"backpack_equipment_changed"
	):
		if _backpack_owner.backpack_equipment_changed.is_connected(_on_backpack_equipment_changed):
			_backpack_owner.backpack_equipment_changed.disconnect(_on_backpack_equipment_changed)
	_backpack_owner = owner
	if _backpack_owner != null and _backpack_owner.has_signal("backpack_equipment_changed"):
		if not _backpack_owner.backpack_equipment_changed.is_connected(_on_backpack_equipment_changed):
			_backpack_owner.backpack_equipment_changed.connect(_on_backpack_equipment_changed)
	_refresh_backpack_equipment_ui()


func set_world_drop_handler(handler: Callable) -> void:
	_world_drop_handler = handler


func set_quick_item_assignments(item_ids: Array[String]) -> void:
	for index in range(2):
		quick_item_ids[index] = item_ids[index] if index < item_ids.size() else ""
	_refresh_quick_item_ui()

## 显示/隐藏背包面板
func _set_inventory_panel_visibility(visible: bool) -> void:
	var was_visible := is_inventory_open()
	if is_instance_valid(special_equipment_slot):
		if visible:
			special_equipment_slot.refresh_context()
		else:
			special_equipment_slot.close_picker(false)
	if backdrop:
		backdrop.visible = visible
	if inventory_shell:
		inventory_shell.visible = visible
	elif inventory_panel:
		inventory_panel.visible = visible
	# 物品悬浮卡位置更新只在背包打开且悬浮卡可见时才有意义。
	# 关闭背包后立即关掉 _process，避免全屏常驻每帧跑空函数。
	set_process(visible and item_hover_card != null and item_hover_card.visible)
	if visible and inventory_shell:
		# 战斗 HUD 会在背包之后动态创建。GUI 命中同样受同级节点顺序影响，
		# 因此打开时提升整个背包根节点，避免底部丢弃区被 HUD 抢走拖拽事件。
		move_to_front()
		inventory_shell.move_to_front()
	if was_visible != visible:
		inventory_open_changed.emit(visible)


func set_inventory_panel_open(opened: bool) -> void:
	if opened:
		_drag_cancelled = false
		_ensure_standalone_ui()
	_set_inventory_panel_visibility(opened)
	if opened:
		_refresh_inventory_ui()
		_refresh_insurance_ui()
		_refresh_equipment_ui()
		if character_preview != null:
			character_preview.configure_custom_model(_create_character_preview, "avatar_full")
	else:
		_hide_item_hover_card()
		_drag_cancelled = true
		if drag_status_panel != null:
			drag_status_panel.hide()
		if inventory_grid != null:
			inventory_grid.call("clear_drag_preview")


func toggle_inventory_panel() -> void:
	set_inventory_panel_open(not is_inventory_open())


func is_inventory_open() -> bool:
	return (
		inventory_shell != null and inventory_shell.visible
		or inventory_shell == null and inventory_panel != null and inventory_panel.visible
	)

## 构建背包格子
func _build_inventory_grid() -> void:
	print("[InventoryUI] build grid standalone=%s grid=%s slots=%d module_cap=%s" % [standalone_mode, str(inventory_grid), _slots.size(), str(_inventory_module.get_capacity() if _inventory_module != null and _inventory_module.has_method("get_capacity") else inventory_capacity)])
	var target_capacity := (
		int(_inventory_module.get_capacity())
		if _inventory_module != null and _inventory_module.has_method("get_capacity")
		else inventory_capacity
	)
	inventory_capacity = target_capacity
	if inventory_grid != null and inventory_grid.has_method("configure") and inventory_grid.has_method("get_cells"):
		var board: Control = inventory_grid
		board.call("configure", target_capacity, _inventory_module.get_grid_columns() if _inventory_module != null and _inventory_module.has_method("get_grid_columns") else 8)
		# `get_cells()` 返回的是带元素类型的 Array[Control]。不要把 call() 的返回值
		# 直接写成 `as Array` 再迭代：在容量变化信号的同步回调里，某些 Godot 版本
		# 会把这个 Variant 视为未成功转换，结果是棋盘已经生成20个 cell，兼容用
		# `_slots` 却被清成空数组，旧验收访问 `_slots[12]` 便越界。
		_slots.clear()
		var raw_cells: Variant = board.call("get_cells")
		if raw_cells is Array:
			for cell_variant in raw_cells:
				var cell := cell_variant as Control
				if cell == null:
					continue
				_slots.append(cell)
				var cell_index := int(cell.get_meta("slot_index", _slots.size() - 1))
				cell.set_meta("backpack_bonus_slot", cell_index >= BASE_INVENTORY_CAPACITY)
				_connect_slot_signals(cell, cell_index, true)
				_apply_inventory_slot_frame(cell, false)
		if _slots.size() != target_capacity:
			push_error("[InventoryUI] GridInventoryBoard cell sync failed: expected %d, got %d" % [target_capacity, _slots.size()])
		return
	if _slots.size() == target_capacity:
		for slot in _slots:
			if slot.get_parent() != inventory_grid:
				slot.reparent(inventory_grid)
			_apply_inventory_slot_frame(slot, bool(slot.has_meta("slot_item")))
		return
	for slot in _slots:
		if slot != null and is_instance_valid(slot):
			slot.queue_free()
	_slots.clear()
	
	for i in target_capacity:
		var slot := _create_slot()
		slot.name = "InvSlot_%d" % i
		slot.set_meta("slot_kind", "inventory")
		slot.set_meta("backpack_bonus_slot", i >= BASE_INVENTORY_CAPACITY)
		inventory_grid.add_child(slot)
		_slots.append(slot)
		_connect_slot_signals(slot, i, true)
		_apply_inventory_slot_frame(slot, false)

## 构建保险格
func _build_insurance_grid() -> void:
	insurance_grid.configure(insurance_capacity, 8)
	_insurance_slots.clear()
	for slot in insurance_grid.get_cells():
		_insurance_slots.append(slot)
		_connect_slot_signals(slot, _insurance_slots.size() - 1, false)

## 连接格子的点击信号
func _connect_slot_signals(slot: Control, idx: int, is_inventory: bool) -> void:
	if slot.has_method("set_slot_index"):
		slot.call("set_slot_index", idx)
	var kind := str(slot.get_meta("slot_kind", "inventory" if is_inventory else "insurance"))
	if kind in ["inventory", "insurance"] and slot.has_signal("slot_clicked"):
		slot.slot_clicked.connect(_on_slot_clicked.bind(is_inventory))
	if kind in ["inventory", "insurance"] and slot.has_signal("slot_right_clicked"):
		slot.slot_right_clicked.connect(_on_slot_right_clicked.bind(is_inventory))
	if kind.begins_with("quick_") and slot.has_signal("slot_clicked"):
		slot.slot_clicked.connect(_on_quick_slot_clicked)
	if slot.has_signal("slot_drop_received"):
		slot.slot_drop_received.connect(_on_slot_drop_received)
	if slot.has_signal("slot_drag_ended_outside"):
		slot.slot_drag_ended_outside.connect(_on_slot_drag_ended_outside)
	if slot.has_signal("slot_drag_started"):
		slot.slot_drag_started.connect(_on_slot_drag_started)
	if slot.has_signal("slot_drag_finished"):
		slot.slot_drag_finished.connect(_on_slot_drag_finished)
	if not slot.has_meta("inventory_hover_connected"):
		slot.mouse_entered.connect(_on_slot_mouse_entered.bind(slot))
		slot.mouse_exited.connect(_on_slot_mouse_exited.bind(slot))
		slot.set_meta("inventory_hover_connected", true)

func _create_slot() -> Control:
	var slot: Control
	if SLOT_SCENE != null:
		slot = SLOT_SCENE.instantiate() as Control
	else:
		slot = TextureRect.new()
		slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	# 背景色：空格子深色，有物品稍亮
	slot.add_theme_stylebox_override("normal", UIStyleFactory.make_slot_style(false))

	# 悬停高亮
	slot.add_theme_stylebox_override("hover", UIStyleFactory.make_slot_style(true))

	return slot

## 设置面板位置（右上角）
func _set_panel_positions() -> void:
	if inventory_shell != null:
		return
	inventory_panel.anchor_left = 1.0
	inventory_panel.anchor_right = 1.0
	inventory_panel.offset_left = -306
	inventory_panel.offset_right = -18
	inventory_panel.offset_top = 282
	inventory_panel.offset_bottom = 500
	
	insurance_panel.anchor_left = 1.0
	insurance_panel.anchor_right = 1.0
	insurance_panel.offset_left = -306
	insurance_panel.offset_right = -18
	insurance_panel.offset_top = 510
	insurance_panel.offset_bottom = 616

## 刷新背包UI
func _refresh_inventory_ui() -> void:
	if _inventory_module == null:
		return
	if inventory_grid == null:
		if standalone_mode:
			_ensure_standalone_ui()
		if inventory_grid == null:
			return
	var cap: int = _inventory_module.get_capacity()
	if _slots.size() != cap or (inventory_grid.has_method("get_cells") and (inventory_grid.call("get_cells") as Array).size() != cap):
		_build_inventory_grid()
	
	var occupied: Array[Dictionary] = _inventory_module.get_occupied_slots()
	var slot_data: Dictionary = {}
	for slot_info in occupied:
		var slot_index := int(slot_info.get("slot", slot_info.get("insurance_slot", -1)))
		if slot_index >= 0:
			slot_data[slot_index] = slot_info
	
	# 更新每个格子
	for i in _slots.size():
		var slot: TextureRect = _slots[i]
		if slot_data.has(i):
			_update_slot_with_item(slot, slot_data[i])
		else:
			_clear_slot(slot)
	
	if inventory_grid != null and bool(inventory_grid.get_meta("grid_inventory_board", false)):
		inventory_grid.call("render_items", occupied)

	# 容量按实际占用面积表达；物品数量单独显示，避免把 4×2 步枪误认为只占 1 格。
	var used_area := int(_inventory_module.get_used_area()) if _inventory_module.has_method("get_used_area") else int(_inventory_module.get_used_slots())
	var item_count := occupied.size()
	capacity_label.add_theme_color_override("font_color", UIPalette.TEXT_PRIMARY)
	var bonus := maxi(0, cap - BASE_INVENTORY_CAPACITY)
	capacity_label.text = "背包  %d/%d 格 · %d 件" % [used_area, cap, item_count]
	capacity_label.tooltip_text = "基础 %d 格 + 背包装备 %d 格" % [BASE_INVENTORY_CAPACITY, bonus]

## 刷新保险格UI
func _refresh_insurance_ui() -> void:
	if _insurance_module == null or insurance_grid == null:
		return
	
	if insurance_capacity != _insurance_module.get_max_slots():
		insurance_capacity = _insurance_module.get_max_slots()
		_build_insurance_grid()
	var occupied: Array[Dictionary] = []
	if _insurance_module.has_method("get_occupied_slots"):
		occupied = _insurance_module.get_occupied_slots()
	
	var slot_data: Dictionary = {}
	for slot_info in occupied:
		var slot_index := int(slot_info.get("slot", slot_info.get("insurance_slot", -1)))
		if slot_index >= 0:
			slot_data[slot_index] = slot_info
	
	for i in _insurance_slots.size():
		var slot: Control = _insurance_slots[i]
		if slot_data.has(i):
			_update_slot_with_item(slot, slot_data[i])
		else:
			_clear_slot(slot)
	
	var used: int = occupied.size()
	insurance_label.text = "保险柜"
	insurance_grid.render_items(occupied)

func _input(event: InputEvent) -> void:
	if not shortcut_enabled:
		return
	if get_tree().paused:
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	if is_inventory_open() and (event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE)):
		if try_close_special_skill_picker():
			get_viewport().set_input_as_handled()
			return
		if _drag_feedback_active:
			_drag_cancelled = true
			if inventory_grid != null:
				inventory_grid.call("clear_drag_preview")
			if drag_status_label != null:
				drag_status_label.text = "已取消移动 · 松开鼠标保留原位"
		else:
			set_inventory_panel_open(false)
		get_viewport().set_input_as_handled()
		return
	# 拖拽棋盘物品时用 R 旋转 90°；不占用未拖拽状态下的换弹逻辑。
	if key_event != null and key_event.pressed and not key_event.echo and _drag_feedback_active and _drag_source_kind in ["inventory", "insurance"] and (key_event.keycode == KEY_R or key_event.physical_keycode == KEY_R):
		_drag_rotation = (_drag_rotation + 1) % 4
		if inventory_grid != null:
			inventory_grid.call("set_grid_drag_preview", _drag_item, _drag_source_index, _drag_rotation, false)
		get_viewport().set_input_as_handled()
		return
	var inventory_pressed := event.is_action_pressed("ui_inventory")
	# In the nested skill picker Tab must reach native focus navigation, not toggle the backpack.
	var tab_toggles_inventory := accept_tab_shortcut and (not is_instance_valid(special_equipment_slot) or not special_equipment_slot.is_picker_open())
	if key_event != null and key_event.pressed and not key_event.echo:
		inventory_pressed = inventory_pressed or key_event.keycode == KEY_I or key_event.physical_keycode == KEY_I
		if tab_toggles_inventory:
			inventory_pressed = inventory_pressed or key_event.keycode == KEY_TAB
	if tab_toggles_inventory:
		inventory_pressed = inventory_pressed or event.is_action_pressed("ui_tab")
	if inventory_pressed:
		# 整段演出（基地战败救援等）期间按 I 不理会：那时玩家该看戏，
		# 一按就弹出一张满屏面板会被读成"这段剧情坏了"。
		# 判据用 `is_control_fully_locked()`（移动锁 + 鼠标锁同时成立），
		# 只锁移动的流程（主页面/衣柜/工坊）照旧能开背包。
		if _player_control_fully_locked():
			return
		toggle_inventory_panel()
		get_viewport().set_input_as_handled()


## 场上是否有玩家处于"完全不能操作"的演出状态。
## 只在 `_input` 的开关背包路径上使用，不参与任何玩法判定。
func _player_control_fully_locked() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for value in tree.get_nodes_in_group("player_3d"):
		var player := value as Node
		if player == null or not player.has_method("is_control_fully_locked"):
			continue
		if bool(player.call("is_control_fully_locked")):
			return true
	return false

## 用物品数据更新格子
func _update_slot_with_item(slot: Control, slot_info: Dictionary) -> void:
	var item: Dictionary = slot_info.get("item", {})
	var item_id: String = item.get("id", "")
	var count: int = slot_info.get("count", 1)
	slot.set_meta("drag_payload", {"item": item.duplicate(true), "count": count})
	slot.set_meta("slot_item", item.duplicate(true))
	slot.set_meta("slot_count", count)
	
	if slot is TextureRect:
		(slot as TextureRect).texture = null
	var model_icon := _ensure_model_icon(slot)
	if model_icon != null:
		model_icon.configure(item)
	
	# 显示叠加数量标签（如果有 ItemSlot 子节点）
	if slot.has_method("set_slot_index"):
		# 普通背包/快捷/装备使用 slot，保险格使用
		# insurance_slot。不能在刷新物品外观时把第二保险格
		# 默认改成0，否则真实点击/拖拽会去操作空的第一格。
		if slot_info.has("slot"):
			slot.set_slot_index(int(slot_info.get("slot", 0)))
		elif slot_info.has("insurance_slot"):
			slot.set_slot_index(int(slot_info.get("insurance_slot", 0)))
	if slot.has_node("CountLabel"):
		var cl: Label = slot.get_node("CountLabel") as Label
		if count > 1:
			cl.text = "x%d" % count
			cl.visible = true
		else:
			cl.visible = false
	
	# 高亮边框表示有物品；装备背包提供的扩展格始终保留青绿色识别框。
	_apply_inventory_slot_frame(slot, true)
	var glyph := slot.get_node_or_null("ItemGlyph") as Label
	if glyph == null:
		glyph = Label.new()
		glyph.name = "ItemGlyph"
		glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.add_theme_font_size_override("font_size", 13)
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(glyph)
	glyph.visible = model_icon == null
	if glyph.visible:
		glyph.text = _item_glyph(item)
	var equipped_label := _ensure_equipped_label(slot)
	equipped_label.visible = not bool(slot.get_meta("grid_board_cell", false)) and _is_equipped_weapon(item)
	var build_label := _ensure_build_label(slot)
	build_label.visible = not bool(slot.get_meta("grid_board_cell", false)) and str(item.get("type", "")) == "weapon"
	if build_label.visible:
		var instance_id := str(item.get("weapon_instance_id", ""))
		var upgrades: Variant = item.get("fate_upgrades", [])
		var used: int = upgrades.size() if upgrades is Array else 0
		var capacity := int(item.get("fate_slot_capacity", 8))
		build_label.text = "命运 %d/%d" % [used, capacity]
	else:
		pass
	# 正式界面只使用自定义详情卡，避免引擎默认 Tooltip 延迟出现后叠成两层。
	slot.tooltip_text = ""

## 清空格子
func _clear_slot(slot: Control) -> void:
	if slot is TextureRect:
		(slot as TextureRect).texture = null
	if slot.has_node("CountLabel"):
		var cl: Label = slot.get_node("CountLabel") as Label
		cl.visible = false
	if slot.has_meta("drag_payload"):
		slot.remove_meta("drag_payload")
	if slot.has_meta("slot_item"):
		slot.remove_meta("slot_item")
	if slot.has_meta("slot_count"):
		slot.remove_meta("slot_count")
	var glyph := slot.get_node_or_null("ItemGlyph") as Label
	if glyph != null:
		glyph.visible = false
	var model_icon := slot.get_node_or_null("ItemModelIcon3D") as ItemModelIcon3D
	if model_icon != null:
		model_icon.clear_model()
	var equipped_label := slot.get_node_or_null("EquippedLabel") as Label
	if equipped_label != null:
		equipped_label.visible = false
	var build_label := slot.get_node_or_null("WeaponBuildLabel") as Label
	if build_label != null:
		build_label.visible = false
	slot.tooltip_text = ""
	_apply_inventory_slot_frame(slot, false)


func _apply_inventory_slot_frame(slot: Control, filled: bool) -> void:
	if slot == null:
		return
	if not bool(slot.get_meta("backpack_bonus_slot", false)):
		slot.add_theme_stylebox_override(
			"normal",
			UIStyleFactory.make_slot_filled_style() if filled else UIStyleFactory.make_slot_style(false)
		)
		return
	var style := UIStyleFactory.make_panel_with_border(
		1 if filled else 0,
		Color(0.26, 0.92, 0.72) if filled else Color(0.18, 0.68, 0.58),
		4,
		2
	)
	style.bg_color = Color(0.035, 0.12, 0.12, 0.96) if filled else Color(0.018, 0.075, 0.078, 0.92)
	slot.add_theme_stylebox_override("normal", style)


func _item_glyph(item: Dictionary) -> String:
	if item.get("type", "") == "equipment" and item.get("subtype", "") == "backpack":
		return "BAG"
	if item.get("type", "") == "weapon" or item.get("subtype", "") == "gun_body":
		return "GUN"
	if item.get("subtype", "") == "bullet":
		return "BUL"
	if item.get("type", "") == "attachment":
		return "ATT"
	if item.get("use_action", "") == "heal":
		return "HP"
	if item.get("use_action", "") == "refill_ammo":
		return "AM"
	if item.get("id", "") == "item_beacon":
		return "EXT"
	return "ITM"


## 子弹模块的悬浮说明。
##
## ⚠️ 这里必须写清楚「怎么装」。旧版落到通用 else 分支只写「拖拽：换位或丢弃到地面」，
## 而拖到武器格当时根本不接收 ⇒ 玩家按提示试一次失败就再也不会尝试，
## 「弹种挂件没有入口」的印象就是这么来的。
func _bullet_module_hover_text(item: Dictionary) -> String:
	var lines: Array[String] = ["子弹模块"]
	var stats := BlueprintRegistry.get_bullet_base_stats(str(item.get("id", "")))
	if not stats.is_empty():
		lines.append("命中伤害 +%d · 弹速 ×%.2f" % [
			int(stats.get("bullet_damage", 0)), float(stats.get("bullet_speed", 1.0)),
		])
	var description := str(item.get("description", ""))
	if not description.is_empty():
		lines.append(description)
	lines.append("")
	# 2026-10-19：手动更换总闸关闭。这里不能再写「左键装配 / 拖到武器格」——
	# 玩家照着做只会失败，而且会以为 UI 卡住。
	if WeaponBulletDrop.is_manual_swap_enabled():
		lines.append("左键：装到当前主武器（旧模块回背包）")
		lines.append("拖到主/副武器格：装到那把枪；拖回背包：归还")
	else:
		lines.append("当前版本不能从背包直接装到枪上")
		lines.append("需在枪械工坊通过特殊流程更换（待开放）")
	return "\n".join(lines)


## 品质行。加成数字**从 WeaponDropGrade 折算**，不在这里写死 10 / 15 / 2 / 4 ——
## 文档一改、这里就跟着变，避免"面板写 +10%、实际 +15%"。
func _weapon_grade_line(grade: String) -> String:
	var resolved := WeaponDropGrade.normalize(grade)
	var percent := int(round((WeaponDropGrade.damage_multiplier(resolved) - 1.0) * 100.0))
	var slots := WeaponDropGrade.fate_slot_bonus(resolved)
	if percent <= 0 and slots <= 0:
		return "品质：%s（基础数值）" % WeaponDropGrade.display_name(resolved)
	var parts: Array[String] = []
	if percent > 0:
		parts.append("伤害 +%d%%" % percent)
	if slots > 0:
		parts.append("命运槽 +%d" % slots)
	return "品质：%s（%s）" % [WeaponDropGrade.display_name(resolved), " · ".join(parts)]


func _weapon_hover_text(item: Dictionary) -> String:
	var instance_id := str(item.get("weapon_instance_id", ""))
	var upgrades: Variant = item.get("fate_upgrades", [])
	var upgrade_list: Array = upgrades if upgrades is Array else []
	var capacity := int(item.get("fate_slot_capacity", 8))
	var grade := WeaponDropGrade.normalize(str(item.get("drop_grade", "")))
	var lines: Array[String] = [
		"%s　#%s" % [item.get("name", item.get("id", "武器")), instance_id.right(6).to_upper()],
		_weapon_grade_line(grade),
		"★ 星星命运 %d/%d（永久）" % [upgrade_list.size(), capacity],
	]
	if upgrade_list.is_empty():
		lines.append("命运卡：尚未刻印")
	else:
		lines.append("已装星星命运：")
		for raw_upgrade in upgrade_list:
			if not raw_upgrade is Dictionary:
				continue
			var upgrade := raw_upgrade as Dictionary
			var stable_id := str(upgrade.get("stable_card_id", ""))
			var card := FateCardPresets.get_by_card_id(stable_id)
			if card != null and str(upgrade.get("orientation", "UPRIGHT")) == "REVERSED":
				card.set_orientation(FateCard.Orientation.REVERSED, float(upgrade.get("orientation_roll", 0.75)))
			var card_name := card.card_name if card != null else stable_id
			var summary := _fate_summary(card.short_description if card != null else "效果已刻印")
			var orientation_text := card.orientation_name() if card != null else str(upgrade.get("orientation", "UPRIGHT"))
			lines.append("%02d　★ %s·%s｜%s" % [
				int(upgrade.get("slot_index", lines.size() - 2)), card_name, orientation_text, summary,
			])
	lines.append("装配可更换，不占命运槽")
	var instance := WeaponInstance.from_item(item)
	if instance != null:
		var presentation := instance.get_presentation_snapshot()
		var bullet_module := presentation.get("bullet_module", {}) as Dictionary
		if not bullet_module.is_empty():
			# 手动更换总闸关闭后，所有枪的弹药槽都是只读的。掉落枪额外说明它
			# 的弹种是掉落时定下的身份；非掉落枪只提示去枪械工坊。
			var bullet_suffix := "（需枪械工坊更换）"
			if instance.bullet_module_locked:
				bullet_suffix = "（已绑定 · 需枪械工坊更换）"
			lines.append("弹药模块：%s%s" % [
				bullet_module.get("display_name", "未知"), bullet_suffix,
			])
		var installed: Array[String] = []
		for raw_entry in presentation.get("attachment_layout", []):
			if raw_entry is Dictionary and not str((raw_entry as Dictionary).get("installed_item_id", "")).is_empty():
				var attachment_item := ItemRegistry.get_instance().get_item(str((raw_entry as Dictionary).get("installed_item_id", "")))
				installed.append("%s:%s" % [(raw_entry as Dictionary).get("display_name", "配件"), attachment_item.get("name", "未知")])
		lines.append("枪械配件：%s" % ("无" if installed.is_empty() else " / ".join(installed)))
	lines.append("拖到左侧装备 · 拖到红区或面板外丢弃")
	return "\n".join(lines)


func _fate_summary(text: String) -> String:
	var compact := text.replace(" ", "").replace("，", "").replace(",", "")
	return compact.left(10)


func get_slot_model_snapshot(slot_index: int) -> Dictionary:
	if slot_index < 0 or slot_index >= _slots.size():
		return {}
	var icon := _slots[slot_index].get_node_or_null("ItemModelIcon3D") as ItemModelIcon3D
	return icon.get_snapshot() if icon != null else {}


func _ensure_model_icon(slot: Control) -> ItemModelIcon3D:
	var existing := slot.get_node_or_null("ItemModelIcon3D") as ItemModelIcon3D
	if existing != null:
		return existing
	if ITEM_MODEL_ICON_SCENE == null:
		return null
	var icon := ITEM_MODEL_ICON_SCENE.instantiate() as ItemModelIcon3D
	icon.name = "ItemModelIcon3D"
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 4.0
	icon.offset_top = 4.0
	icon.offset_right = -4.0
	icon.offset_bottom = -4.0
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(icon)
	slot.move_child(icon, 0)
	return icon


func _ensure_equipped_label(slot: Control) -> Label:
	var existing := slot.get_node_or_null("EquippedLabel") as Label
	if existing != null:
		return existing
	var label := Label.new()
	label.name = "EquippedLabel"
	label.text = "已装备"
	label.position = Vector2(3, 2)
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(label)
	return label


func _ensure_build_label(slot: Control) -> Label:
	var existing := slot.get_node_or_null("WeaponBuildLabel") as Label
	if existing != null:
		return existing
	var label := Label.new()
	label.name = "WeaponBuildLabel"
	label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_top = -17.0
	label.offset_bottom = -1.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", Color(0.40, 0.92, 1.0))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(label)
	return label


func _is_equipped_weapon(item: Dictionary) -> bool:
	if _weapon_owner != null and is_instance_valid(_weapon_owner) and _weapon_owner.has_method(
		"get_equipped_weapon_instance_id"
	):
		var equipped_id := str(_weapon_owner.call("get_equipped_weapon_instance_id"))
		var item_instance_id := str(item.get("weapon_instance_id", ""))
		if not equipped_id.is_empty() and not item_instance_id.is_empty():
			return equipped_id == item_instance_id
	if _weapon_tree == null or _weapon_tree.get_root() == null:
		return false
	if str(item.get("type", "")) != "weapon":
		return false
	var root_name := _weapon_tree.get_root().node_name
	var assembly_id := str(item.get("assembly_id", ""))
	return assembly_id == str({
		"GunBody_Pistol": "bp_pistol", "GunBody_Shotgun": "bp_shotgun",
		"GunBody_Rifle": "bp_rifle", "GunBody_Machinegun": "bp_machinegun",
		"GunBody_Sprinkler": "bp_sprinkler",
		"GunBody_StarterRifle": "bp_starter_rifle",
		"GunBody_Sniper": "bp_sniper", "GunBody_Launcher": "bp_launcher",
		"GunBody_Charge": "bp_charge",
	}.get(root_name, ""))

## 信号回调
func _on_inventory_changed() -> void:
	print("[InventoryUI] inventory_changed cap=%s slots=%d" % [str(_inventory_module.get_capacity() if _inventory_module != null and _inventory_module.has_method("get_capacity") else "?"), _slots.size()])
	_refresh_inventory_ui()
	_refresh_quick_item_ui()
	inventory_changed.emit()

func _on_capacity_changed(current: int, maximum: int) -> void:
	_refresh_inventory_ui()

func _on_insurance_changed() -> void:
	_refresh_insurance_ui()
	inventory_changed.emit()  ## 保险格变化也触发刷新通知


func _on_quick_item_module_changed() -> void:
	_refresh_quick_item_ui()
	inventory_changed.emit()


func _on_weapon_tree_changed() -> void:
	_refresh_inventory_ui()
	_refresh_equipment_ui()


func _on_equipped_weapon_instance_changed(_snapshot: Dictionary) -> void:
	_refresh_inventory_ui()
	_refresh_equipment_ui()


func _on_backpack_equipment_changed(_snapshot: Dictionary) -> void:
	_refresh_inventory_ui()
	_refresh_backpack_equipment_ui()


func _on_owner_hp_changed(current: int, maximum: int) -> void:
	if equipment_hp_bar != null:
		equipment_hp_bar.max_value = maxi(1, maximum)
		equipment_hp_bar.value = clampi(current, 0, maximum)
	if equipment_hp_label != null:
		equipment_hp_label.text = "生命 %d / %d" % [current, maximum]
	if equipment_hp_label != null:
		equipment_hp_label.visible = false
	if equipment_hp_bar != null:
		equipment_hp_bar.visible = false


func _refresh_equipment_ui() -> void:
	_refresh_run_fate_ui()
	_refresh_backpack_equipment_ui()
	if equipment_weapon_slots.is_empty() or _weapon_owner == null or not is_instance_valid(_weapon_owner):
		return
	var active_slot := int(_weapon_owner.call("get_active_weapon_slot")) if _weapon_owner.has_method("get_active_weapon_slot") else 0
	for weapon_slot_index in range(equipment_weapon_slots.size()):
		var slot := equipment_weapon_slots[weapon_slot_index]
		var item: Dictionary = {}
		if _weapon_owner.has_method("get_equipped_weapon_item_for_slot"):
			item = _weapon_owner.call("get_equipped_weapon_item_for_slot", weapon_slot_index) as Dictionary
		elif weapon_slot_index == 0 and _weapon_owner.has_method("get_equipped_weapon_item"):
			item = _weapon_owner.call("get_equipped_weapon_item") as Dictionary
		if item.is_empty():
			_clear_slot(slot)
			equipment_weapon_labels[weapon_slot_index].text = "未装备"
			_refresh_weapon_fate_cards(weapon_slot_index, 0, [])
			_refresh_weapon_attachment_slots(weapon_slot_index, [])
			_refresh_weapon_bullet_display(weapon_slot_index, {})
			continue
		_update_slot_with_item(slot, {"item": item, "count": 1, "slot": weapon_slot_index})
		var upgrades := item.get("fate_upgrades", []) as Array
		var talent: Variant = item.get("fate_talent")
		var progress: String
		if talent is Dictionary:
			_refresh_weapon_fate_cards(weapon_slot_index, upgrades.size(), upgrades, true)
			progress = "天赋 %d/8 · %d 张卡" % [talent.get("nodes", []).size(), int(talent.get("card_count", 0))]
		else:
			var capacity := maxi(0, int(item.get("fate_slot_capacity", 0)))
			_refresh_weapon_fate_cards(weapon_slot_index, capacity, upgrades)
			progress = "命运 %d/%d" % [upgrades.size(), capacity]
		equipment_weapon_labels[weapon_slot_index].text = "%s%s\n%s" % [
			"▶ " if weapon_slot_index == active_slot else "",
			item.get("name", "武器"), progress,
		]
		var layout: Array[Dictionary] = []
		if _weapon_owner.has_method("get_weapon_attachment_layout_for_slot"):
			layout = _weapon_owner.call("get_weapon_attachment_layout_for_slot", weapon_slot_index) as Array[Dictionary]
		_refresh_weapon_attachment_slots(weapon_slot_index, layout)
		var bullet_item: Dictionary = {}
		if _weapon_owner.has_method("get_equipped_bullet_item_for_slot"):
			bullet_item = _weapon_owner.call("get_equipped_bullet_item_for_slot", weapon_slot_index) as Dictionary
		_refresh_weapon_bullet_display(weapon_slot_index, bullet_item)
	_refresh_quick_item_ui()


func _refresh_weapon_fate_cards(weapon_slot_index: int, capacity: int, upgrades: Array, learned_only := false) -> void:
	var scroll := equipment_fate_rows[weapon_slot_index]
	var track_state := [capacity, upgrades, learned_only]
	if scroll.get_meta("track_state", []) == track_state:
		return
	scroll.set_meta("track_state", track_state.duplicate(true))
	_clear_fate_children(scroll)
	var records := {}
	for entry: Dictionary in upgrades:
		records[int(entry.get("slot_index", 0))] = entry

	var canvas := Control.new()
	canvas.name = "FateTrackCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pitch := 62 if learned_only else 88
	canvas.custom_minimum_size = Vector2(12 + capacity * pitch, 118)
	scroll.add_child(canvas)
	var track := FATE_TRACK.new()
	track.name = "WeaponFateTrack"
	canvas.add_child(track)
	var segments: Array[Dictionary] = []
	var previous_end := Vector2(2, 0)
	var active := true
	for index in range(1, capacity + 1):
		var entry := records.get(index, {}) as Dictionary
		var card := _read_weapon_fate_card(entry)
		var socket := _add_compact_fate_socket(canvas, index, entry, card, not learned_only and index == records.size() + 1)
		socket.position = Vector2(10 + (index - 1) * pitch, 2 + (index - 1) % 2 * 12)
		socket.size = Vector2(56, 81) if learned_only else Vector2(66, 103)
		var face_rect := socket.call("get_art_global_rect") as Rect2
		face_rect.position -= canvas.global_position
		var end := Vector2(face_rect.position.x, face_rect.get_center().y)
		if index == 1:
			previous_end.y = end.y
		var turn := (previous_end.x + end.x) * 0.5
		active = active and not entry.is_empty()
		segments.append({"to_slot": index, "active": active, "points": PackedVector2Array([
			previous_end, Vector2(turn, previous_end.y), Vector2(turn, end.y), end,
		])})
		previous_end = Vector2(face_rect.end.x, end.y)
	track.set_segments(segments)


func _read_weapon_fate_card(entry: Dictionary) -> FateCard:
	if entry.is_empty():
		return null
	var card := FateCardPresets.get_by_card_id(str(entry.get("stable_card_id", "")))
	if card == null:
		card = FateCard.new(str(entry.get("display_name", "未识别刻印")))
		card.description = "当前牌库无此刻印；永久槽已占用。"
	card.set_orientation(FateCard.Orientation.REVERSED if str(entry.get("orientation", "")) == "REVERSED" else FateCard.Orientation.UPRIGHT)
	if (entry.get("effect_params_snapshot", {}) as Dictionary).has("weapon_talent_stat"):
		return WeaponTalentTree.project_card(card)
	return card


func _add_compact_fate_socket(host: Control, index: int, entry: Dictionary, card: FateCard, is_next := false, brief := "") -> Control:
	var socket := FATE_SOCKET.new()
	socket.name = "FateSocket%02d" % index
	socket.compact_display = true
	host.add_child(socket)
	socket.configure(index, entry, card, false, is_next, [], brief)
	return socket


func _clear_fate_children(host: Control) -> void:
	for child in host.get_children():
		host.remove_child(child)
		child.queue_free()

func _refresh_weapon_attachment_slots(weapon_slot_index: int, layout: Array[Dictionary]) -> void:
	if weapon_slot_index < 0 or weapon_slot_index >= equipment_attachment_slots.size():
		return
	var by_type: Dictionary = {}
	for entry in layout:
		by_type[int(entry.get("slot_type", -1))] = entry
	var slots := equipment_attachment_slots[weapon_slot_index] as Array
	for slot in slots:
		var slot_type := int(slot.get_meta("attachment_slot_type", -1))
		var entry := by_type.get(slot_type, {}) as Dictionary
		var supported := bool(entry.get("supported", false))
		var item_id := str(entry.get("installed_item_id", ""))
		slot.set_meta("slot_disabled", not supported)
		slot.set_meta("drag_disabled", item_id.is_empty())
		var caption := slot.get_node_or_null("AttachmentSlotCaption") as Label
		if not supported:
			_clear_slot(slot)
			slot.set_meta("slot_disabled", true)
			slot.set_meta("drag_disabled", true)
			if caption != null:
				caption.visible = true
				caption.text = "×%s" % AssemblyNode.get_attachment_slot_display_name(slot_type)
				caption.add_theme_color_override("font_color", UIPalette.TEXT_DISABLED)
			_apply_attachment_slot_frame(slot, false, true)
			continue
		if item_id.is_empty():
			_clear_slot(slot)
			slot.set_meta("slot_disabled", false)
			slot.set_meta("drag_disabled", true)
			if caption != null:
				caption.visible = true
				caption.text = AssemblyNode.get_attachment_slot_display_name(slot_type)
				caption.add_theme_color_override("font_color", UIPalette.TEXT_SECONDARY)
			_apply_attachment_slot_frame(slot, false, false)
			continue
		var item := ItemRegistry.get_instance().get_item(item_id)
		_update_slot_with_item(slot, {"item": item, "count": 1, "slot": slot_type})
		slot.set_meta("slot_disabled", false)
		slot.set_meta("drag_disabled", false)
		if caption != null:
			caption.visible = false
		_apply_attachment_slot_frame(slot, true, false)


## 弹药槽只读：图标留在枪格里，名字与说明在悬停时显示。
func _refresh_weapon_bullet_display(weapon_slot_index: int, bullet_item: Dictionary) -> void:
	var slot := equipment_bullet_slots[weapon_slot_index]
	if bullet_item.is_empty():
		_clear_slot(slot)
	else:
		_update_slot_with_item(slot, {"item": bullet_item, "count": 1, "slot": weapon_slot_index})
	slot.visible = not bullet_item.is_empty()
	slot.accessibility_name = str(bullet_item.get("name", "未装填"))


func _apply_attachment_slot_frame(slot: Control, filled: bool, disabled: bool) -> void:
	var border := UIPalette.TEXT_DISABLED if disabled else Color(0.22, 0.82, 0.72) if filled else Color(0.30, 0.48, 0.58)
	var style := UIStyleFactory.make_panel_with_border(0, border, 4, 1)
	style.bg_color = Color(0.018, 0.024, 0.030, 0.72) if disabled else Color(0.025, 0.075, 0.080, 0.94)
	slot.add_theme_stylebox_override("normal", style)


func _attachment_item_subtype(slot_type: int) -> String:
	return str({
		AssemblyNode.SlotType.SCOPE: "scope",
		AssemblyNode.SlotType.MUZZLE: "muzzle",
		AssemblyNode.SlotType.MAGAZINE: "magazine",
		AssemblyNode.SlotType.STOCK: "stock",
		AssemblyNode.SlotType.TACTICAL: "external",
		AssemblyNode.SlotType.MUTATOR: "mutator",
	}.get(slot_type, ""))


func _on_attachment_slot_clicked(_slot_index: int, weapon_slot_index: int, attachment_slot_type: int) -> void:
	if weapon_slot_index >= equipment_attachment_slots.size():
		return
	var slots := equipment_attachment_slots[weapon_slot_index] as Array
	for slot in slots:
		if int(slot.get_meta("attachment_slot_type", -1)) == attachment_slot_type and slot.has_meta("slot_item"):
			attachment_slot_remove_requested.emit(weapon_slot_index, attachment_slot_type, -1)
			return


func _refresh_backpack_equipment_ui() -> void:
	if equipment_backpack_slot == null or equipment_backpack_label == null:
		return
	var item: Dictionary = {}
	if _backpack_owner != null and is_instance_valid(_backpack_owner) and _backpack_owner.has_method(
		"get_equipped_backpack_item"
	):
		item = _backpack_owner.call("get_equipped_backpack_item") as Dictionary
	if item.is_empty():
		_clear_slot(equipment_backpack_slot)
		equipment_backpack_label.text = "未装备\n基础容量 %d格" % BASE_INVENTORY_CAPACITY
		return
	_update_slot_with_item(equipment_backpack_slot, {"item": item, "count": 1, "slot": 0})
	equipment_backpack_label.text = "%s\n额外 +%d格" % [
		item.get("name", "背包"), int(item.get("extra_slots", 0)),
	]


func _refresh_quick_item_ui() -> void:
	if quick_item_slots.is_empty():
		return
	if _quick_item_module != null:
		for quick_index in range(quick_item_slots.size()):
			var slot_data := _quick_item_module.get_slot(quick_index) as Dictionary
			if slot_data.is_empty():
				quick_item_ids[quick_index] = ""
				_clear_slot(quick_item_slots[quick_index])
				quick_item_slots[quick_index].set_meta("drag_disabled", true)
				continue
			var item := slot_data.get("item", {}) as Dictionary
			quick_item_ids[quick_index] = str(item.get("id", ""))
			_update_slot_with_item(quick_item_slots[quick_index], {
				"item": item,
				"count": int(slot_data.get("count", 1)),
				"slot": quick_index,
			})
			quick_item_slots[quick_index].set_meta("drag_disabled", false)
		return
	var registry := ItemRegistry.get_instance()
	for quick_index in range(quick_item_slots.size()):
		var item_id := quick_item_ids[quick_index]
		if item_id.is_empty():
			_clear_slot(quick_item_slots[quick_index])
			continue
		var item := registry.get_item(item_id)
		if item.is_empty() or str(item.get("use_action", "")).is_empty():
			quick_item_ids[quick_index] = ""
			_clear_slot(quick_item_slots[quick_index])
			continue
		var count: int = int(_inventory_module.get_item_count(item_id)) if _inventory_module != null else 0
		_update_slot_with_item(quick_item_slots[quick_index], {
			"item": item, "count": count, "slot": quick_index,
		})
		quick_item_slots[quick_index].set_meta("drag_disabled", true)


func _on_quick_slot_clicked(slot_index: int) -> void:
	quick_item_use_requested.emit(slot_index)


func _refresh_run_fate_ui() -> void:
	if equipment_fate_label == null:
		return
	var snapshot := FateCardGameBridge.get_scope_state_snapshot()
	var moon_cards := snapshot.get("character", []) as Array
	var sun_cards := snapshot.get("world", []) as Array
	var sun_lines: Array[String] = []
	for entry: Dictionary in sun_cards:
		sun_lines.append("%s · %s｜%s" % [entry.name, entry.orientation, entry.short_description])
	if sun_lines.is_empty():
		sun_lines.append("尚未获得")
	_sun_fate_status.text = "太阳命运 %d" % sun_cards.size()
	_sun_fate_status.accessibility_name = _sun_fate_status.text
	_sun_fate_status.accessibility_description = "\n".join(sun_lines)
	_sun_fate_status.tooltip_text = _sun_fate_status.accessibility_description
	var sun_menu := _sun_fate_status.get_popup()
	sun_menu.clear()
	for line in sun_lines:
		sun_menu.add_item(line)
	equipment_fate_label.text = "月亮命运 %d张 · 角色本局\n%s · 世界规则\n%s" % [moon_cards.size(), _sun_fate_status.text, _sun_fate_status.accessibility_description]

	if equipment_moon_fate_row.has_meta("moon_state") and equipment_moon_fate_row.get_meta("moon_state") == moon_cards:
		return
	equipment_moon_fate_row.set_meta("moon_state", moon_cards.duplicate(true))
	_clear_fate_children(equipment_moon_fate_row)
	if moon_cards.is_empty():
		var empty := _add_equipment_caption(equipment_moon_fate_row, "尚未获得")
		empty.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return
	# 月牌直接读取本局应用实例，保留同名牌的各自正逆位和实际说明。
	var applied := FateCardGameBridge.get_scope_cards(FateCard.Scope.CHARACTER)
	for i in applied.size():
		var card := applied[i]
		var briefs: Array = MOON_FATE_BRIEFS.get(card.get_stable_card_id(), ["效果待查", "效果待查"])
		var socket := _add_compact_fate_socket(equipment_moon_fate_row, i + 1, moon_cards[i], card, false, briefs[int(card.is_reversed())])
		socket.custom_minimum_size = Vector2(66, 103)


func _on_sort_pressed() -> void:
	if _inventory_module == null or not _inventory_module.has_method("sort_items"):
		return
	_inventory_module.sort_items()
	_refresh_inventory_ui()


func _on_slot_mouse_entered(slot: Control) -> void:
	if _drag_feedback_active or slot == null or not slot.has_meta("slot_item"):
		return
	var item := slot.get_meta("slot_item") as Dictionary
	if item.is_empty():
		return
	_hovered_item_slot = slot
	_show_item_hover_card(item, int(slot.get_meta("slot_count", 1)))


func _on_slot_mouse_exited(slot: Control) -> void:
	if _hovered_item_slot != slot:
		return
	_hovered_item_slot = null
	call_deferred("_hide_item_hover_card_if_idle")


func _hide_item_hover_card_if_idle() -> void:
	if _hovered_item_slot == null and not _drag_feedback_active:
		_hide_item_hover_card()


func _show_item_hover_card(item: Dictionary, count: int = 1) -> void:
	if item_hover_card == null or item_hover_title == null or item_hover_body == null:
		return
	var item_name := str(item.get("name", item.get("id", "物品")))
	item_hover_title.text = "%s%s" % [item_name, " ×%d" % count if count > 1 else ""]
	if str(item.get("type", "")) == "weapon":
		item_hover_body.text = _weapon_hover_text(item)
	elif str(item.get("type", "")) == "module" and str(item.get("subtype", "")) == "bullet":
		item_hover_body.text = _bullet_module_hover_text(item)
	elif str(item.get("type", "")) == "equipment" and str(item.get("subtype", "")) == "backpack":
		item_hover_body.text = "背包装备 / %s\n装备后增加 %d 个物品格\n%s\n\n左键或拖入背包槽装备" % [
			item.get("rarity", "common"), int(item.get("extra_slots", 0)), item.get("description", ""),
		]
	elif str(item.get("type", "")) == "special_item" and SpecialItemCatalog.contains(str(item.get("id", ""))):
		item_hover_body.text = "旧物资 · 可回收\n不提供特殊技能次数。请在99F基地点击特殊技能槽装配。"
	else:
		item_hover_body.text = "%s / %s\n%s\n\n拖拽：换位或丢弃到地面" % [
			item.get("type", "物品"), item.get("rarity", "common"), item.get("description", ""),
		]
	var detail_lines := item_hover_body.text.count("\n") + 1
	var card_height := clampf(58.0 + detail_lines * 19.0, 132.0, 360.0)
	item_hover_card.custom_minimum_size = Vector2(350, card_height)
	item_hover_card.reset_size()
	item_hover_card.size = Vector2(350, card_height)
	item_hover_card.visible = true
	item_hover_card.move_to_front()
	# 悬浮卡可见后需要每帧跟随鼠标，恢复 _process。
	set_process(true)
	_position_item_hover_card()


func _hide_item_hover_card() -> void:
	if item_hover_card != null:
		item_hover_card.visible = false


func _position_item_hover_card() -> void:
	if item_hover_card == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var card_size := item_hover_card.size
	if card_size == Vector2.ZERO:
		card_size = item_hover_card.get_combined_minimum_size()
	var position := get_viewport().get_mouse_position() + Vector2(20, 18)
	if _hovered_item_slot != null and is_instance_valid(_hovered_item_slot):
		var hovered_rect := _hovered_item_slot.get_global_rect()
		position = Vector2(hovered_rect.end.x + 12.0, hovered_rect.position.y)
		if position.x + card_size.x > viewport_size.x - 8.0:
			position.x = hovered_rect.position.x - card_size.x - 12.0
	position.x = clampf(position.x, 8.0, maxf(8.0, viewport_size.x - card_size.x - 8.0))
	position.y = clampf(position.y, 8.0, maxf(8.0, viewport_size.y - card_size.y - 8.0))
	item_hover_card.global_position = position


func _on_slot_drag_started(source_index: int, source_kind: String, item: Dictionary) -> void:
	if source_kind != "inventory" and source_kind != "insurance" and not source_kind.begins_with("quick_") and not source_kind.begins_with("weapon_") and not source_kind.begins_with("attachment_") and source_kind != "backpack":
		return
	_drag_cancelled = false
	_drag_feedback_active = true
	_drag_source_index = source_index
	_drag_source_kind = source_kind
	_drag_item = item.duplicate(true)
	_drag_rotation = int(item.get("grid_rotation", 0)) % 4
	_hovered_item_slot = null
	_hide_item_hover_card()
	set_process(true)
	for index in _slots.size():
		if _slots[index].has_method("set_drag_feedback"):
			_slots[index].call("set_drag_feedback", true, source_kind == "inventory" and index == source_index, item, source_kind)
	for index in _insurance_slots.size():
		if _insurance_slots[index].has_method("set_drag_feedback"):
			_insurance_slots[index].call("set_drag_feedback", true, source_kind == "insurance" and index == source_index, item, source_kind)
	for index in quick_item_slots.size():
		if quick_item_slots[index].has_method("set_drag_feedback"):
			quick_item_slots[index].call("set_drag_feedback", true, source_kind == "quick_%d" % index, item, source_kind)
	for target in _equipment_drop_targets():
		if target != null and target.has_method("set_drag_feedback"):
			target.call("set_drag_feedback", true, (source_kind.begins_with("weapon_") or source_kind.begins_with("attachment_") or source_kind == "backpack") and str(target.get_meta("slot_kind", "")) == source_kind, item, source_kind)
	if source_kind == "inventory" and inventory_grid != null:
		inventory_grid.call("set_grid_drag_preview", _drag_item, _drag_source_index, _drag_rotation, true)
	if drag_status_panel != null and drag_status_label != null:
		drag_status_label.text = "正在移动「%s」　拖到装备页底部丢弃 · Esc 取消" % item.get("name", "快捷物品") if source_kind.begins_with("quick_") else "正在移动「%s」　拖到装备页底部丢弃 · Esc 取消" % item.get("name", "保险物品") if source_kind == "insurance" else (
			"正在卸下「%s」　拖到装备页底部丢弃 · Esc 取消" % item.get("name", "武器")
			if source_kind.begins_with("weapon_") or source_kind.begins_with("attachment_") or source_kind == "backpack"
			else "正在拖拽「%s」　R 旋转 · 拖到装备页底部丢弃 · Esc 取消" % item.get("name", "物品")
		)
		drag_status_panel.visible = true
		drag_status_panel.move_to_front()


func _on_slot_drag_finished(_source_index: int, _source_kind: String, _successful: bool) -> void:
	_drag_feedback_active = false
	if insurance_grid != null:
		insurance_grid.clear_drag_preview()
	_drag_source_index = -1
	_drag_source_kind = ""
	_drag_item.clear()
	if inventory_grid != null and inventory_grid.has_method("clear_drag_preview"):
		inventory_grid.call("clear_drag_preview")
	for slot in _slots:
		if slot.has_method("set_drag_feedback"):
			slot.call("set_drag_feedback", false, false, {}, "inventory")
	for slot in _insurance_slots:
		if slot.has_method("set_drag_feedback"):
			slot.call("set_drag_feedback", false, false, {}, "inventory")
	for slot in quick_item_slots:
		if slot.has_method("set_drag_feedback"):
			slot.call("set_drag_feedback", false, false, {}, "inventory")
	for target in _equipment_drop_targets():
		if target != null and target.has_method("set_drag_feedback"):
			target.call("set_drag_feedback", false, false, {}, "inventory")
	if drag_status_panel != null:
		drag_status_panel.visible = false


func _on_slot_drop_received(
	source_index: int,
	target_index: int,
	source_kind: String,
	target_kind: String
) -> void:
	if _drag_cancelled:
		return
	if (source_kind != "inventory" and source_kind != "insurance" and not source_kind.begins_with("quick_") and not source_kind.begins_with("weapon_") and not source_kind.begins_with("attachment_") and source_kind != "backpack") or _inventory_module == null:
		return
	if source_kind.begins_with("quick_"):
		quick_item_move_requested.emit(int(source_kind.trim_prefix("quick_")), target_index, target_kind)
		_refresh_inventory_ui()
		_refresh_insurance_ui()
		_refresh_quick_item_ui()
		return
	if source_kind == "insurance" and target_kind == "insurance":
		_insurance_module.move_or_swap_slots(source_index, target_index, _drag_rotation if _drag_feedback_active else -1)
		return
	if source_kind == "insurance":
		# 保险槽索引属于独立集合，交给玩法层完成带快照的所有权事务，
		# 不能直接当成普通背包索引处理。
		insurance_item_move_requested.emit(source_index, target_index, target_kind, _drag_rotation if _drag_feedback_active else -1)
		_refresh_inventory_ui()
		_refresh_insurance_ui()
		return
	if source_kind.begins_with("attachment_"):
		if target_kind == "inventory":
			var parts := source_kind.split("_")
			if parts.size() >= 3:
				attachment_slot_remove_requested.emit(int(parts[1]), int(parts[2]), target_index)
		elif target_kind == "drop":
			var parts := source_kind.split("_")
			if parts.size() >= 3:
				attachment_slot_drop_requested.emit(int(parts[1]), int(parts[2]))
		_refresh_inventory_ui()
		_refresh_equipment_ui()
		return
	if source_kind == "backpack":
		match target_kind:
			"inventory":
				equipped_backpack_to_inventory_requested.emit(target_index)
			"drop":
				equipped_backpack_drop_requested.emit()
		_refresh_inventory_ui()
		_refresh_backpack_equipment_ui()
		return
	if source_kind.begins_with("weapon_"):
		var weapon_slot_index := int(source_kind.trim_prefix("weapon_"))
		match target_kind:
			"inventory":
				equipped_weapon_to_inventory_requested.emit(weapon_slot_index, target_index)
			"drop":
				equipped_weapon_drop_requested.emit(weapon_slot_index)
		_refresh_inventory_ui()
		_refresh_equipment_ui()
		return
	match target_kind:
		"inventory":
			var requested_rotation := _drag_rotation if source_kind == "inventory" and _drag_feedback_active else -1
			_inventory_module.move_or_swap_slots(source_index, target_index, requested_rotation)
		"weapon_0", "weapon_1":
			var source: Dictionary = _inventory_module.get_slot(source_index)
			var dragged := source.get("item", {}) as Dictionary
			if not source.is_empty() and str(dragged.get("type", "")) == "weapon":
				weapon_slot_equip_requested.emit(source_index, int(target_kind.trim_prefix("weapon_")))
			elif (
				str(dragged.get("type", "")) == "module"
				and str(dragged.get("subtype", "")) == "bullet"
				and WeaponBulletDrop.is_manual_swap_enabled()
			):
				# 子弹模块拖到武器格 = 装进那把枪的弹药槽（旧模块由玩法层放回背包）。
				# 2026-10-19 起总闸关闭，本分支不再触发；留判据是防未来把拖放规则改宽。
				bullet_module_install_requested.emit(source_index, int(target_kind.trim_prefix("weapon_")))
		_ when target_kind.begins_with("attachment_"):
			var source: Dictionary = _inventory_module.get_slot(source_index)
			var item := source.get("item", {}) as Dictionary
			var parts := target_kind.split("_")
			if str(item.get("type", "")) == "attachment" and parts.size() >= 3:
				attachment_slot_install_requested.emit(source_index, int(parts[1]), int(parts[2]))
		"backpack":
			var source: Dictionary = _inventory_module.get_slot(source_index)
			var item := source.get("item", {}) as Dictionary
			if str(item.get("type", "")) == "equipment" and str(item.get("subtype", "")) == "backpack":
				backpack_slot_equip_requested.emit(source_index)
		"quick_0", "quick_1":
			var source: Dictionary = _inventory_module.get_slot(source_index)
			var item := source.get("item", {}) as Dictionary
			if not item.is_empty() and not str(item.get("use_action", "")).is_empty():
				inventory_item_to_quick_requested.emit(source_index, int(target_kind.trim_prefix("quick_")))
		"insurance":
			item_to_insurance_slot_requested.emit(source_index, target_index, _drag_rotation if _drag_feedback_active else -1)
		"drop":
			_drop_inventory_slot_to_world(source_index)
	_refresh_inventory_ui()
	_refresh_equipment_ui()


func _on_slot_drag_ended_outside(_source_index: int, _source_kind: String) -> void:
	# Rejected or outside drops cancel. Only the explicit drop zone discards.
	pass


func _equipment_drop_targets() -> Array[Control]:
	var targets: Array[Control] = []
	targets.append_array(equipment_weapon_slots)
	for weapon_slots in equipment_attachment_slots:
		for slot in weapon_slots:
			targets.append(slot as Control)
	if equipment_backpack_slot != null:
		targets.append(equipment_backpack_slot)
	if drop_zone != null:
		targets.append(drop_zone)
	return targets


func _drop_inventory_slot_to_world(slot_index: int) -> bool:
	if _inventory_module == null or not _world_drop_handler.is_valid():
		return false
	var slot_data: Dictionary = _inventory_module.get_slot(slot_index)
	if slot_data.is_empty():
		return false
	var item := (slot_data.get("item", {}) as Dictionary).duplicate(true)
	var count := int(slot_data.get("count", 1))
	if not _inventory_module.remove_from_slot(slot_index, count):
		return false
	item["count"] = count
	var dropped := bool(_world_drop_handler.call(item, count))
	if not dropped:
		_inventory_module.add_item(item, count)
		return false
	item_dropped_to_world.emit(item, count)
	_refresh_inventory_ui()
	return true

## 格子左键点击（显示物品操作菜单/存入保险）
func _on_slot_clicked(slot_index: int, is_inventory: bool) -> void:
	if is_inventory:
		item_clicked.emit(slot_index, {})
	else:
		# 保险格右键取出
		item_clicked.emit(slot_index + 1000, {})  # 1000+ 表示保险格
		item_extraction_requested.emit(slot_index)

## 格子右键点击（存入保险格 / 取出保险物品）
func _on_slot_right_clicked(slot_index: int, is_inventory: bool) -> void:
	if is_inventory:
		# 背包物品右键 → 存入保险格
		if _insurance_module != null and _inventory_module != null:
			var slot_data: Dictionary = _inventory_module.get_slot(slot_index)
			if not slot_data.is_empty():
				item_to_insurance_requested.emit(slot_index)
	else:
		# 保险格右键 → 取出物品
		item_extraction_requested.emit(slot_index)

func _validate_board_drop(data: Dictionary, anchor: int) -> bool:
	if _drag_cancelled or anchor < 0 or _inventory_module == null:
		return false
	var source := str(data.get("source_kind", ""))
	if source == "inventory":
		return _inventory_module.can_move_or_swap_slots(int(data.get("source_index", -1)), anchor, _drag_rotation if _drag_feedback_active else -1)
	var item: Dictionary = data.get("item", {})
	return _inventory_module.can_place_item_at(item, anchor, _drag_rotation if _drag_feedback_active else int(item.get("grid_rotation", 0)))

func _create_character_preview() -> Node3D:
	var scene := preload("res://src/ui/wardrobe/WardrobeMenu3D.gd").AVATAR_PREVIEW_SCENE
	var avatar := scene.instantiate() as PlayerAvatar3D
	var owner_avatar = _weapon_owner.get("avatar") if is_instance_valid(_weapon_owner) else null
	if owner_avatar != null and owner_avatar.has_method("get_customization"):
		avatar.set_customization(owner_avatar.get_customization())
	avatar.set_process(false)
	avatar.set_physics_process(false)
	return avatar

func _apply_inventory_style() -> void:
	for panel in [equipment_panel, inventory_panel, insurance_panel, item_hover_card, drag_status_panel]:
		if panel != null:
			panel.add_theme_stylebox_override("panel", UIStyleFactory.make_inventory_surface())
	for button in [sort_button, close_button]:
		# 棱镜主行动：实心近白底 + 深墨字（安全侧默认焦点）。
		UIStyleFactory.apply_prism_button(button, "primary", 2, 16, 2, "none")

func _validate_insurance_drop(data: Dictionary, anchor: int) -> bool:
	if _drag_cancelled or anchor < 0 or _insurance_module == null:
		return false
	var source := str(data.get("source_kind", ""))
	if source == "insurance":
		return _insurance_module.can_move_or_swap_slots(int(data.get("source_index", -1)), anchor, _drag_rotation if _drag_feedback_active else -1)
	if source != "inventory" and not source.begins_with("quick_"):
		return false
	var item: Dictionary = data.get("item", {})
	return _insurance_module.can_place_item_at(item, anchor, _drag_rotation if _drag_feedback_active else int(item.get("grid_rotation", 0)))
