class_name MeleeWeaponVisual3D
extends Node3D
## 旧近战场景入口转接像素图集，命中范围仍由战斗层决定。

@export_enum("baseball_bat", "greatblade", "waraxe") var weapon_style := "greatblade"

var _render_layers := 2


func _ready() -> void:
	_rebuild()


func configure(render_layers: int) -> void:
	_render_layers = render_layers
	if is_inside_tree():
		_rebuild()


func get_authored_bounds() -> Vector3:
	match weapon_style:
		"baseball_bat": return Vector3(0.28, 0.28, 1.48)
		"waraxe": return Vector3(1.18, 0.34, 2.62)
		_: return Vector3(0.82, 0.30, 2.42)


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	var visual := preload("res://src/pixel/pixel_weapon_sprite.gd").new()
	visual.item = "bp_" + weapon_style
	visual.layers = _render_layers
	visual.pixel_size = .0112
	add_child(visual)
