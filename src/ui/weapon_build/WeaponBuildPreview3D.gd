extends "res://src/ui/ItemModelIcon3D.gd"
## Dragging tilts the same 2D weapon card used by the equipment grid.

var _tilt := 0.0

func present_item(item: Dictionary) -> void:
	_tilt = 0.0
	if _preview_rect != null:
		_preview_rect.rotation = 0.0
	if item.is_empty():
		clear_model()
		return
	configure(item)

func rotate_preview(delta_x: float) -> void:
	_tilt = clampf(_tilt + delta_x * 0.18, -13.0, 13.0)
	if _preview_rect != null:
		_preview_rect.rotation_degrees = _tilt
