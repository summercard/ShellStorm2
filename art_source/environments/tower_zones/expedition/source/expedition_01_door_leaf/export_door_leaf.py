"""Derive the Expedition 01 leaf from the finished tower leaf and export it.

Run in Blender background mode with the repository root as the working directory.
"""

import os
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path.cwd()
SOURCE = ROOT / "art_source/environments/tower_descent_3d/source/door_leaf_5m"
OUTPUT = Path(__file__).resolve().parent
GLB = ROOT / (
    "assets/art/environments/tower_zones/expedition/components/"
    "expedition_01_door_leaf/door_leaf_visual_top3d.glb"
)
PALETTE = next((ROOT / "assets/art/shared/palette").glob("设施*.png"))


def remap_face(mesh, uv, face, center):
    loops = list(face.loop_indices)
    coords = [uv[i].uv.copy() for i in loops]
    centroid = sum(coords, Vector((0, 0))) / len(loops)
    offsets = [p - centroid for p in coords]
    if abs((offsets[1] - offsets[0]).cross(offsets[2] - offsets[0])) < 1e-10:
        points = [mesh.vertices[mesh.loops[i].vertex_index].co for i in loops]
        tangent = (points[1] - points[0]).normalized()
        bitangent = face.normal.cross(tangent)
        offsets = [
            Vector(((p - face.center).dot(tangent), (p - face.center).dot(bitangent)))
            for p in points
        ]
    span = max(abs(component) for offset in offsets for component in offset)
    if span == 0:
        raise ValueError(f"Degenerate face {face.index}")
    for loop, offset in zip(loops, offsets):
        uv[loop].uv = center + offset * (0.023 / span)


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE / "env_tower_door_leaf_5m_source_v001.blend"))
    leaf = next(obj for obj in bpy.context.scene.objects if obj.type == "MESH")
    leaf.name = "Expedition01DoorLeaf"
    leaf.data.name = "Expedition01DoorLeafMesh"
    for key in tuple(leaf.keys()):
        del leaf[key]
    leaf["asset_id"] = "ENV-EXPEDITION-L01-DOOR-LEAF"
    leaf["asset_version"] = "v001"
    leaf["visual_only"] = True
    leaf["origin_contract"] = "bottom_center"
    mesh = leaf.data
    uv = mesh.uv_layers["PaletteUV"].data
    # Blender UVs start at the bottom. Panel = R8C10 and frame = R6C10.
    for face in mesh.polygons:
        panel = face.material_index == 1
        remap_face(mesh, uv, face, Vector((0.95, 0.25 if panel else 0.45)))
        face.material_index = 1 if panel else 0
    while len(mesh.materials) > 2:
        mesh.materials.pop(index=len(mesh.materials) - 1)
    palette = bpy.data.images.load(str(PALETTE), check_existing=True)
    palette.filepath = "//" + Path(os.path.relpath(PALETTE, OUTPUT)).as_posix()
    for material, metallic, roughness in zip(mesh.materials, (0.30, 0.12), (0.43, 0.62)):
        for node in material.node_tree.nodes:
            if node.type == "TEX_IMAGE":
                node.image = palette
                node.interpolation = "Closest"
            elif node.type == "BSDF_PRINCIPLED":
                node.inputs["Metallic"].default_value = metallic
                node.inputs["Roughness"].default_value = roughness
    mesh.uv_layers.active = mesh.uv_layers["PaletteUV"]
    mesh.uv_layers.active.active_render = True
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUTPUT / "door_leaf_source_v001.blend"), relative_remap=False)
    GLB.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(GLB), export_format="GLB", export_image_format="NONE",
        export_extras=True, export_yup=True, export_animations=False,
    )


if __name__ == "__main__":
    main()
