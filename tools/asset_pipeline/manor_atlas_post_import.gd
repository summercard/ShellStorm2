@tool
extends EditorScenePostImport
## Only for the manor's authored AtlasUV assets. Material roles share three images.
const ATLAS := "res://assets/art/environments/tower_zones/expedition/components/expedition_03/atlas/"
const ROLES := {"Manor_Base": "base", "Manor_Warm": "warm", "Manor_Cold": "cold", "Manor_Ember": "ember"}


func _post_import(scene: Node) -> Object:
	var targets := scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		targets.append(scene)
	for value in targets:
		var mesh := (value as MeshInstance3D).mesh
		for slot in mesh.get_surface_count():
			var original := mesh.surface_get_material(slot)
			var role := str(ROLES.get(original.resource_name, "")) if original != null else ""
			if role.is_empty():
				push_error("Unknown manor surface: %s slot %d" % [value.name, slot])
				return null
			var material := load(ATLAS + role + ".tres") as StandardMaterial3D
			if material == null or not material.albedo_texture or not material.normal_texture or not material.metallic_texture:
				push_error("Incomplete manor material: " + role)
				return null
			mesh.surface_set_material(slot, material)
	return scene
