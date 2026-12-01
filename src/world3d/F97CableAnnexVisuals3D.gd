@tool
extends Node3D
## Instance-only treatment for the shared tower wall and door lenses in 97F.
## The shared scenes and their original materials are never modified.

const STATUS_ROLE := &"04_柔和自发光_UI灯光"
const WALL_AND_LEAF_IDS := [
	&"ENV-TOWER-WALL-SOLID-5M",
	&"ENV-TOWER-WALL-DOOR-5M",
	&"ENV-TOWER-DOOR-LEAF-5M",
]

@export var status_lens_material: ShaderMaterial


func _ready() -> void:
	for path in ["Vestibule/Structure", "Corridor/Structure", "OfficeWest/Structure", "OfficeEast/Structure", "DoorSockets"]:
		var group := get_node_or_null(path)
		if group != null:
			apply_status_lens(group)


func apply_status_lens(root: Node) -> void:
	if status_lens_material == null:
		return
	for part in root.find_children("*", "Node3D", true, false):
		if not WALL_AND_LEAF_IDS.has(StringName(part.get_meta("asset_id", ""))):
			continue
		for child in part.find_children("*", "MeshInstance3D", true, false):
			var visual := child as MeshInstance3D
			if visual.mesh == null:
				continue
			for surface in visual.mesh.get_surface_count():
				var material := visual.get_active_material(surface) as BaseMaterial3D
				if material != null and material.resource_name == STATUS_ROLE and material.emission_enabled:
					visual.set_surface_override_material(surface, status_lens_material)
