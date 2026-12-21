"""Build the Expedition 02 S1 Blender whitebox from the shared generated geometry.

Run:
  blender --background --factory-startup --disable-autoexec --python-exit-code 25 -- \
    --python scripts/exp02_s1/build_blender_whitebox.py
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art_source/design/whitebox/tower_zones/expedition_02/v001"
DATA = SRC / "data"
OUT = SRC / "blender"
OUT.mkdir(parents=True, exist_ok=True)
BLEND = OUT / "远征关卡02_破旧医院_S1_白盒_v001.blend"

geometry = json.loads((DATA / "validation/scene_geometry.json").read_text(encoding="utf-8"))

COLORS = {
    "floor": (0.46, 0.50, 0.54, 1),
    "pit_floor": (0.10, 0.12, 0.15, 1),
    "wall": (0.72, 0.76, 0.79, 1),
    "frame": (0.60, 0.27, 0.12, 1),
    "lintel": (0.68, 0.71, 0.75, 1),
    "pit_wall": (0.22, 0.25, 0.30, 1),
    "rail": (0.95, 0.45, 0.12, 1),
    "furniture_large": (0.22, 0.39, 0.64, 1),
    "furniture_medium": (0.28, 0.60, 0.43, 1),
    "furniture_small": (0.82, 0.59, 0.18, 1),
}


def material(name, color, roughness=0.65, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    if emission > 0:
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = emission
    mat.diffuse_color = color
    return mat


def build_mesh(name, center, size, yaw_plan_deg, collection, mat, meta):
    cx, cy, cz = center
    sx, sy, sz = size
    # Plan +y is south; Blender +y is north. So flip plan y -> Blender y.
    verts = [
        (-sx / 2, -sy / 2, -sz / 2), (sx / 2, -sy / 2, -sz / 2),
        (sx / 2, sy / 2, -sz / 2), (-sx / 2, sy / 2, -sz / 2),
        (-sx / 2, -sy / 2, sz / 2), (sx / 2, -sy / 2, sz / 2),
        (sx / 2, sy / 2, sz / 2), (-sx / 2, sy / 2, sz / 2),
    ]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj.location = (cx, -cy, cz)
    obj.rotation_euler = (0.0, 0.0, math.radians(-yaw_plan_deg))
    for k, v in meta.items():
        obj[k] = v
    return obj


def add_camera(scene, name, loc, target, ortho_scale):
    cam_data = bpy.data.cameras.new(name)
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam = bpy.data.objects.new(name, cam_data)
    scene.collection.objects.link(cam)
    cam.location = loc
    direction = Vector(target) - Vector(loc)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam


def add_sun(scene):
    data = bpy.data.lights.new("S1_Key", type="SUN")
    data.energy = 3.0
    data.angle = math.radians(0.5)
    data.use_shadow = False
    obj = bpy.data.objects.new("S1_Key", data)
    scene.collection.objects.link(obj)
    # Straight-down review light keeps orthographic plans readable at 12.0 m wall height.
    obj.rotation_euler = (0.0, 0.0, 0.0)


def setup_render(scene, path):
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in scene.render.bl_rna.properties["engine"].enum_items.keys() else "BLENDER_EEVEE"
    scene.render.resolution_x = 2000
    scene.render.resolution_y = 2000
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(path)
    scene.render.film_transparent = False
    world = bpy.data.worlds.get("S1_World")
    if world is None:
        world = bpy.data.worlds.new("S1_World")
        world.use_nodes = True
        bg = world.node_tree.nodes.get("Background")
        if bg is not None:
            bg.inputs["Color"].default_value = (0.055, 0.065, 0.08, 1.0)
            bg.inputs["Strength"].default_value = 0.75
    scene.world = world


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    mats = {k: material("S1_" + k, v) for k, v in COLORS.items()}
    for cat in ("large", "medium", "small"):
        mats["furniture_" + cat] = material("S1_furniture_" + cat, COLORS["furniture_" + cat])

    for floor in geometry["floors"]:
        tag = floor["tag"].lower().replace("f", "f")
        name = f"01 · {floor['tag']} {floor['name'].split(' ', 1)[1]}"
        scene = bpy.data.scenes.new(name)
        scene.unit_settings.system = "METRIC"
        scene.unit_settings.scale_length = 1.0
        scene["level_id"] = "expedition_02"
        scene["floor_number"] = floor["floor_number"]
        scene["stage"] = "S1_whitebox"
        scene["wall_height_m"] = geometry["wall_height_m"]
        scene["door_width_m"] = geometry["door_contract"]["width_m"]
        scene["door_clear_height_m"] = geometry["door_contract"]["clear_height_m"]
        root = bpy.data.collections.new("S1_GEOMETRY")
        scene.collection.children.link(root)
        wall_col = bpy.data.collections.new("Walls_and_doors"); root.children.link(wall_col)
        floor_col = bpy.data.collections.new("Floors_and_bridge"); root.children.link(floor_col)
        furniture_cols = {c: bpy.data.collections.new("Furniture_" + c) for c in ("large", "medium", "small")}
        for c in furniture_cols.values():
            root.children.link(c)
        for b in floor["boxes"]:
            kind = b["kind"]
            if kind.startswith("furniture"):
                continue
            col = floor_col if kind in ("floor", "pit_floor", "rail") else wall_col
            build_mesh(b["id"], b["center_m"], b["size_m"], b.get("yaw_deg", 0.0), col, mats[kind], {
                "component_kind": kind, "source_id": b["id"], "room_key": b.get("room_key", ""),
                "height_m": geometry["wall_height_m"] if kind in ("wall", "lintel") else b["size_m"][2],
            })
        for b in floor["boxes"]:
            if b["kind"] != "furniture":
                continue
            cat = b["category"]
            build_mesh(b["id"], b["center_m"], b["size_m"], b.get("yaw_deg", 0.0), furniture_cols[cat], mats["furniture_" + cat], {
                "component_kind": "furniture_proxy", "prototype_id": b["prototype_id"], "category": cat,
                "asset_state": b["asset_state"], "room_key": b.get("room_key", ""),
                "yaw_plan_deg": b.get("yaw_deg", 0.0), "source_id": b["id"],
            })
        add_sun(scene)
        bounds = floor["bounds_plan_m"]
        cx = (bounds["x"][0] + bounds["x"][1]) * 0.5
        cy = (bounds["y"][0] + bounds["y"][1]) * 0.5
        scale = max(bounds["x"][1] - bounds["x"][0], bounds["y"][1] - bounds["y"][0]) * 1.06
        # Top-down orthographic review view (plan x right, plan south down).
        add_camera(scene, "Cam_Top", (cx, -cy, 95.0), (cx, -cy, 0.0), scale)
        scene.camera.rotation_euler = (0.0, 0.0, 0.0)
        setup_render(scene, SRC / "renders" / f"{tag}_top.png")
        # Elevated view for checking wall height and depth.
        add_camera(scene, "Cam_Review", (cx + scale * 0.38, -cy - scale * 0.55, 58.0), (cx, -cy, 2.0), scale * 1.05)

    # Add a cutaway section scene in the same file for the 12.0m wall / 2.2x2.5m door.
    wall_height = float(geometry["wall_height_m"])
    wall_center_z = wall_height * 0.5
    section = bpy.data.scenes.new("04 · 剖面 12.0m 墙与 2.2×2.5m 门洞")
    sc = section
    sc.unit_settings.system = "METRIC"
    col = bpy.data.collections.new("SECTION_GEOMETRY"); sc.collection.children.link(col)
    build_mesh("section_wall", (0, 0, wall_center_z), (5.0, 0.3, wall_height), 0, col, mats["wall"], {"component_kind": "section_wall"})
    build_mesh("section_door_left", (-1.8, 0, wall_center_z), (1.4, 0.3, wall_height), 0, col, mats["frame"], {"component_kind": "section_pier"})
    build_mesh("section_door_right", (1.8, 0, wall_center_z), (1.4, 0.3, wall_height), 0, col, mats["frame"], {"component_kind": "section_pier"})
    lintel_bottom = float(geometry["door_contract"].get("lintel_bottom_z_m", geometry["door_contract"]["lintel_bottom_m"]))
    build_mesh("section_lintel", (0, 0, (lintel_bottom + wall_height) / 2), (2.2, 0.3, wall_height - lintel_bottom), 0, col, mats["lintel"], {"component_kind": "section_lintel"})
    add_sun(sc)
    next(obj for obj in sc.objects if obj.type == "LIGHT").data.use_shadow = True
    add_camera(sc, "SectionCam", (6.0, -26.0, 7.6), (0, 0, 6.0), 18.0)
    setup_render(sc, SRC / "renders" / "section_wall_door.png")
    sc.render.resolution_x = 1700
    sc.render.resolution_y = 1400

    # Open the review file on the first playable layer instead of the cutaway.
    bpy.context.window.scene = bpy.data.scenes["01 · 3F 门诊层"]
    for scene in list(bpy.data.scenes):
        if scene.name == "Scene" and not scene.objects:
            bpy.data.scenes.remove(scene)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND))
    print("EXPEDITION02_S1_BLEND_SAVED", str(BLEND))


if __name__ == "__main__":
    main()
