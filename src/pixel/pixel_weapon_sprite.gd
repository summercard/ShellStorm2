extends Sprite3D
## Companion guns, holstered weapons, enemy weapons, and talent modules.
## The primary player's weapon is included directly in the avatar mesh.
const Weapons := preload("res://src/pixel/pixel_weapons.gd")

@export var item := ""
@export var mount_fraction := -1.0
var _previous_face := -1
var _avatar: Node3D


func _ready() -> void:
	texture = Weapons.color()
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	region_enabled = true
	shaded = true
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	process_priority = 10
	if mount_fraction > -1.0:
		var owner_node := get_parent()
		while owner_node:
			if owner_node is WeaponModel3D:
				var player: Player3D = owner_node._find_owner_player()
				if player and player.weapon == owner_node:
					_avatar = player.avatar
				break
			owner_node = owner_node.get_parent()
	_process(0)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var parent := get_parent_node_3d()
	var camera := get_viewport().get_camera_3d()
	var face := 4
	if camera:
		var aim := -parent.global_basis.z
		var right := camera.global_basis.x.slide(Vector3.UP).normalized()
		face = posmod(roundi(atan2(aim.dot(right), aim.dot(right.cross(Vector3.UP))) * 8.0 / PI), 16)
		global_basis = camera.global_basis.orthonormalized().scaled(Vector3.ONE * parent.global_basis.get_scale().length() / sqrt(3.0))
		if is_instance_valid(_avatar):
			var actor: MeshInstance3D = _avatar.pixel
			var trigger: Marker3D = actor.grip_socket
			var tip: Marker3D = actor.flash_socket
			global_position = trigger.global_position.lerp(tip.global_position, mount_fraction) + camera.global_basis.z * .025
			face = actor.face
	elif region_rect.has_area():
		return
	if face != _previous_face:
		_previous_face = face
		var frame := Weapons.frame(item, face)
		if not frame.is_empty():
			region_rect = frame.rect
			offset = (frame.origin + frame.rect.size * .5) * Vector2(1, -1) if item.begins_with("bp_") else Vector2.ZERO
