"""Build the first Blender-only source batch for Expedition 03's new manor art.

This script is deliberately source-only: it creates a new v023 editable batch,
with no GLB export, no Godot scene changes, and no runtime texture generation.
The old manor v017-v022 sources remain untouched.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
from pathlib import Path
from typing import Iterable

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_BATCH = ROOT / "art_source/environments/tower_zones/expedition/source/common_components/v023"
ATLAS = ROOT / "docs/v0.1/design/refs/level_scene/atlas_contract.json"

# Existing IDs are deliberately retained for replacements; new IDs are marked pending
# ledger registration. Runtime paths are not touched in this Blender-only stage.
COMPONENTS = [
    ("manor_floor_wood", "ENV-EXP03-MANOR-FLOOR-WOOD", "floor", "floor_wood", "v017"),
    ("manor_floor_stone", "ENV-EXP03-MANOR-FLOOR-STONE", "floor", "floor_stone", "v017"),
    ("manor_floor_bath", "ENV-EXP03-MANOR-FLOOR-BATH", "floor", "floor_bath", "v017"),
    ("manor_wall_standard", "ENV-EXP03-MANOR-WALL-STANDARD", "wall", "wall_standard", "v017"),
    ("manor_wall_door", "ENV-EXP03-MANOR-WALL-DOOR", "wall", "wall_door", "v017"),
    ("manor_wall_window", "ENV-EXP03-MANOR-WALL-WINDOW", "wall", "wall_window", "v017"),
    ("manor_wall_corner_l", "ENV-EXP03-MANOR-WALL-CORNER-L", "wall", "wall_corner_l", None),
    ("manor_wall_door_boss", "ENV-EXP03-MANOR-WALL-DOOR-BOSS", "wall", "wall_door_boss", "v020"),
    ("manor_door_double", "ENV-EXP03-MANOR-DOOR-DOUBLE", "door", "door_double", "v019"),
    ("boss_door_ritual", "ENV-EXP03-BOSS-DOOR-RITUAL", "door", "boss_door_ritual", "v020"),
    ("manor_fireplace", "ENV-EXP03-MANOR-FIREPLACE", "setpiece", "fireplace", None),
    ("manor_curtain_window", "ENV-EXP03-MANOR-CURTAIN-WINDOW", "setpiece", "curtain_window", None),
    ("manor_sofa", "ENV-EXP03-MANOR-SOFA", "seating", "sofa", "v017"),
    ("manor_bed", "ENV-EXP03-MANOR-BED", "seating", "bed", "v017"),
    ("manor_coffee_table", "ENV-EXP03-MANOR-COFFEE-TABLE", "table", "coffee_table", "v017"),
    ("manor_bookcase", "ENV-EXP03-MANOR-BOOKCASE", "cabinet", "bookcase", "v017"),
    ("manor_wardrobe", "ENV-EXP03-MANOR-WARDROBE", "cabinet", "wardrobe", "v017"),
    ("manor_bathtub", "ENV-EXP03-MANOR-BATHTUB", "bath", "bathtub", "v017"),
    ("manor_vanity", "ENV-EXP03-MANOR-VANITY", "bath", "vanity", "v017"),
    ("manor_wall_lamp", "ENV-EXP03-MANOR-WALL-LAMP", "lamp", "wall_lamp", "v017"),
    ("manor_table_lamp", "ENV-EXP03-MANOR-TABLE-LAMP", "lamp", "table_lamp", "v017"),
    ("manor_plant_large", "ENV-EXP03-MANOR-PLANT-LARGE", "plant", "plant_large", "v017"),
    ("manor_rug_lounge", "ENV-EXP03-MANOR-RUG-LOUNGE", "rug", "rug_lounge", "v021"),
    ("manor_rug_runner", "ENV-EXP03-MANOR-RUG-RUNNER", "rug", "rug_runner", "v021"),
]

PREVIEW_COLORS = {
    "wood": (0.18, 0.055, 0.035, 1.0),
    "wood_dark": (0.065, 0.025, 0.022, 1.0),
    "red": (0.29, 0.025, 0.045, 1.0),
    "red_dark": (0.12, 0.012, 0.025, 1.0),
    "stone": (0.23, 0.22, 0.25, 1.0),
    "stone_light": (0.38, 0.35, 0.38, 1.0),
    "gold": (0.55, 0.25, 0.055, 1.0),
    "gold_light": (0.86, 0.52, 0.12, 1.0),
    "ivory": (0.72, 0.65, 0.56, 1.0),
    "black": (0.025, 0.018, 0.022, 1.0),
    "green": (0.06, 0.18, 0.07, 1.0),
    "paper": (0.54, 0.46, 0.32, 1.0),
}


def parse_args():
    parser = argparse.ArgumentParser()
    parser.add_argument("--batch", type=Path, default=DEFAULT_BATCH)
    parser.add_argument("--concept", type=Path, required=True)
    parser.add_argument("--clean", action="store_true")
    return parser.parse_args()


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)
    for scene in list(bpy.data.scenes):
        if scene != bpy.context.scene:
            bpy.data.scenes.remove(scene)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    for material in list(bpy.data.materials):
        if material.users == 0:
            bpy.data.materials.remove(material)


def collection(name: str, parent=None):
    col = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(col)
    return col


def make_materials():
    materials = {}
    for name, color in PREVIEW_COLORS.items():
        material = bpy.data.materials.new(f"Preview_AtlasPending_{name}")
        material.diffuse_color = color
        material.use_nodes = True
        bsdf = next(node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Roughness"].default_value = 0.42 if name in {"gold", "gold_light"} else 0.72
        bsdf.inputs["Metallic"].default_value = 0.8 if name in {"gold", "gold_light"} else 0.0
        material["texture_stage"] = "awaiting_nanobanana3_three_maps"
        material["runtime_texture_contract"] = "albedo.png / normal_gl.png / metallic.png"
        material["atlas_uv_layer"] = "AtlasUV"
        materials[name] = material
    return materials


class Builder:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.materials = []
        self.atlas_keys = []

    def box(self, center, size, material="wood", atlas="wall_M", angle=0.0):
        cx, cy, cz = center
        sx, sy, sz = (v / 2.0 for v in size)
        ca, sa = math.cos(angle), math.sin(angle)
        local = [
            (-sx, -sy, 0), (sx, -sy, 0), (sx, sy, 0), (-sx, sy, 0),
            (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz),
        ]
        points = []
        for x, y, z in local:
            points.append((cx + ca * x - sa * y, cy + sa * x + ca * y, cz + z))
        base = len(self.vertices)
        self.vertices.extend(points)
        faces = [
            (0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
            (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
        ]
        for face in faces:
            self.faces.append(tuple(base + index for index in face))
            self.materials.append(material)
            self.atlas_keys.append(atlas)

    def cylinder(self, center, radius, height, material="gold", atlas="rib", segments=16):
        cx, cy, cz = center
        bottom = len(self.vertices)
        self.vertices.extend([(cx + radius * math.cos(i * 2 * math.pi / segments),
                               cy + radius * math.sin(i * 2 * math.pi / segments), cz)
                              for i in range(segments)])
        self.vertices.extend([(cx + radius * math.cos(i * 2 * math.pi / segments),
                               cy + radius * math.sin(i * 2 * math.pi / segments), cz + height)
                              for i in range(segments)])
        for i in range(segments):
            self.faces.append((bottom + i, bottom + (i + 1) % segments,
                               bottom + segments + (i + 1) % segments, bottom + segments + i))
            self.materials.append(material)
            self.atlas_keys.append(atlas)
        self.faces.append(tuple(bottom + i for i in range(segments - 1, -1, -1)))
        self.materials.append(material)
        self.atlas_keys.append(atlas)
        self.faces.append(tuple(bottom + segments + i for i in range(segments)))
        self.materials.append(material)
        self.atlas_keys.append(atlas)

    def plane(self, center, size, material="red", atlas="door"):
        self.box(center, (size[0], size[1], 0.018), material, atlas)

    def mesh(self, vertices, faces, material="wood", atlas="wall_M"):
        base = len(self.vertices)
        self.vertices.extend(vertices)
        for face in faces:
            self.faces.append(tuple(base + i for i in face))
            self.materials.append(material)
            self.atlas_keys.append(atlas)


def add_wall_skin(g: Builder, width=5.0, window=False):
    # Structural core. Both faces are authored; the runtime collision remains a Godot concern.
    g.box((0, 0, 0), (width, 0.30, 2.8), "stone", "wall_M")
    for side in (-1, 1):
        y = side * 0.19
        g.box((0, y, 0.05), (width, 0.055, 1.18), "wood_dark", "wall_L")
        g.box((0, y, 1.23), (width, 0.055, 1.40), "red_dark", "wall_M")
        g.box((0, y, 2.51), (width, 0.075, 0.18), "wood", "wall_U")
        g.box((0, y, 2.75), (width, 0.11, 0.08), "stone_light", "rib")
        for x in (-width / 2 + 0.12, width / 2 - 0.12):
            g.box((x, y, 1.4), (0.18, 0.10, 2.8), "wood", "rib")
            g.box((x, y - side * 0.045, 1.43), (0.22, 0.02, 0.06), "gold", "rib")
    if window:
        for side in (-1, 1):
            y = side * 0.25
            g.box((0, y, 1.95), (2.8, 0.025, 1.25), "black", "wall_M")
            g.box((0, y + side * 0.03, 1.37), (3.05, 0.10, 0.07), "stone_light", "rib")
            g.box((0, y + side * 0.03, 2.56), (3.05, 0.10, 0.07), "stone_light", "rib")
            for x in (-1.4, 0, 1.4):
                g.box((x, y + side * 0.04, 1.96), (0.055, 0.08, 1.25), "gold", "rib")
            for z in (1.55, 1.96, 2.37):
                g.box((0, y + side * 0.04, z), (2.85, 0.08, 0.045), "gold", "rib")


def add_door_wall(g: Builder, width=5.0, boss=False):
    opening = 3.0 if boss else 2.2
    pier = (width - opening) / 2.0
    g.box((-width / 2 + pier / 2, 0, 0), (pier, 0.30, 2.8), "stone", "wall_M")
    g.box((width / 2 - pier / 2, 0, 0), (pier, 0.30, 2.8), "stone", "wall_M")
    g.box((0, 0, 2.5), (opening, 0.30, 0.30), "stone", "rib")
    for side in (-1, 1):
        y = side * 0.19
        for x in (-width / 2 + pier / 2, width / 2 - pier / 2):
            g.box((x, y, 0.05), (pier - 0.08, 0.055, 1.18), "wood_dark", "wall_L")
            g.box((x, y, 1.22), (pier - 0.08, 0.055, 1.38), "red_dark", "wall_M")
            g.box((x, y, 2.50), (pier - 0.08, 0.075, 0.18), "wood", "wall_U")
        g.box((0, y, 2.66), (opening + 0.18, 0.08, 0.18), "wood", "rib")
        g.box((0, y, 2.79), (width, 0.11, 0.06), "stone_light", "rib")
        for x in (-width / 2 + 0.12, width / 2 - 0.12):
            g.box((x, y, 1.4), (0.18, 0.10, 2.8), "wood", "rib")
    if boss:
        g.box((0, -0.23, 2.95), (opening + 0.45, 0.15, 0.38), "gold", "rib")
        g.box((0, -0.27, 3.30), (opening + 0.18, 0.12, 0.16), "gold_light", "rib")
        g.cylinder((0, -0.35, 3.38), 0.22, 0.10, "gold_light", "rib", 20)


def add_corner(g: Builder):
    # Arms +X and +Y; inner room quadrant is (-X,-Y), matching the project corner contract.
    add_wall_skin(g, 5.0, False)
    # Rebuild as two arms instead of retaining the first full wall.
    g.vertices.clear(); g.faces.clear(); g.materials.clear(); g.atlas_keys.clear()
    for axis in ("x", "y"):
        if axis == "x":
            # Wall occupies x=[0,5], y=[0,.3].
            add_wall_skin(g, 5.0, False)
            # Rotate every newly added wall section around origin into +X arm.
        else:
            start = len(g.vertices)
            before = len(g.vertices)
            add_wall_skin(g, 5.0, False)
            for i in range(before, len(g.vertices)):
                x, y, z = g.vertices[i]
                g.vertices[i] = (-y, x, z)
    # The helper creates centered arms. Shift each arm so their outside corner is the origin.
    # This is intentionally visual geometry; the future Godot prefab will own segmented collision.
    for i, (x, y, z) in enumerate(g.vertices):
        g.vertices[i] = (x + 2.5, y + 2.5, z)


def add_floor(g: Builder, kind: str):
    g.box((0, 0, 0), (5.0, 5.0, 0.10), "wood_dark" if kind == "wood" else "stone", "floor")
    if kind == "wood":
        # Low relief seams only; final grain and herringbone detail will be in the three maps.
        for i in range(-5, 6):
            g.box((i * 0.48, 0, 0.052), (0.018, 4.72, 0.006), "wood", "floor", math.radians(45))
    elif kind == "stone":
        for x in (-1.25, 1.25):
            g.box((x, 0, 0.052), (0.018, 4.8, 0.006), "stone_light", "floor")
        for y in (-1.25, 1.25):
            g.box((0, y, 0.052), (4.8, 0.018, 0.006), "stone_light", "floor")
    else:
        for x in (-1.25, 1.25):
            for y in (-1.25, 1.25):
                g.box((x, y, 0.055), (2.42, 2.42, 0.008), "ivory", "floor")


def add_door(g: Builder, boss=False):
    width = 3.0 if boss else 2.2
    height = 2.5 if boss else 2.8
    for sign in (-1, 1):
        x = sign * width / 4
        g.box((x, 0, 0), (width / 2 - 0.018, 0.18, height), "wood_dark", "door")
        g.box((x, -0.105, 0.22), (width / 2 - 0.15, 0.025, 0.40), "red", "door")
        g.box((x, -0.105, 1.25), (width / 2 - 0.15, 0.025, 1.45), "red_dark", "door")
        g.box((x, -0.13, 1.25), (width / 2 - 0.08, 0.025, 0.04), "gold", "rib")
        g.cylinder((sign * (width / 2 - 0.16), -0.18, 1.28), 0.038, 0.04, "gold_light", "amber", 12)
    if boss:
        g.box((0, -0.13, 2.58), (width + 0.20, 0.10, 0.10), "gold", "rib")


def add_props(g: Builder, kind: str):
    if kind == "fireplace":
        g.box((0, 0, 0), (3.4, 0.7, 0.22), "stone", "rib")
        g.box((0, 0.05, 1.05), (2.8, 0.55, 1.9), "stone", "wall_M")
        g.box((0, -0.33, 0.75), (1.45, 0.10, 1.15), "black", "dark")
        g.box((0, -0.38, 1.72), (3.15, 0.76, 0.20), "stone_light", "rib")
        for x in (-1.18, 1.18):
            g.box((x, -0.02, 1.05), (0.35, 0.62, 1.85), "wood", "wall_M")
            g.box((x, -0.34, 1.12), (0.42, 0.08, 1.35), "gold", "rib")
        g.cylinder((0, -0.43, 0.82), 0.13, 0.18, "gold", "amber", 16)
    elif kind == "curtain_window":
        g.box((0, 0, 1.65), (2.9, 0.08, 1.35), "black", "wall_M")
        g.box((0, -0.07, 2.36), (3.15, 0.08, 0.12), "gold", "rib")
        for side in (-1, 1):
            g.box((side * 1.35, -0.02, 1.75), (0.42, 0.20, 1.70), "red", "wall_M")
            g.box((side * 1.14, -0.14, 1.72), (0.10, 0.06, 1.72), "gold", "rib")
    elif kind == "sofa":
        g.box((0, 0, 0.25), (3.1, 0.95, 0.24), "wood_dark", "dark")
        g.box((0, 0.10, 0.58), (3.0, 0.75, 0.40), "red", "locker")
        g.box((0, 0.40, 1.00), (3.0, 0.20, 0.88), "red_dark", "locker")
        for x in (-1.45, 1.45):
            g.box((x, 0, 0.63), (0.22, 1.05, 0.90), "red_dark", "locker")
    elif kind == "bed":
        g.box((0, 0, 0.22), (1.95, 2.05, 0.28), "wood_dark", "locker")
        g.box((0, -0.08, 0.46), (1.78, 1.80, 0.22), "ivory", "locker")
        g.box((0, -0.65, 0.60), (1.82, 0.34, 0.10), "red", "locker")
        g.box((0, 0.94, 1.25), (2.0, 0.16, 1.55), "wood", "rib")
        for x in (-0.80, 0.80):
            g.box((x, 0.88, 1.33), (0.12, 0.16, 1.72), "gold", "rib")
    elif kind == "coffee_table":
        g.cylinder((0, 0, 0.72), 0.72, 0.10, "wood", "rib", 32)
        for x, y in ((-.48,-.30),(.48,-.30),(-.48,.30),(.48,.30)):
            g.box((x, y, 0.36), (0.10, 0.10, 0.70), "wood_dark", "dark")
    elif kind in {"bookcase", "wardrobe"}:
        width, height = (1.45, 2.25) if kind == "bookcase" else (1.8, 2.5)
        g.box((0, 0, height / 2), (width, 0.42, height), "wood_dark", "wall_M")
        g.box((0, -0.25, height + 0.03), (width + 0.08, 0.52, 0.10), "wood", "rib")
        if kind == "bookcase":
            for z in (0.35, 0.82, 1.29, 1.76):
                g.box((0, -0.27, z), (width - 0.12, 0.06, 0.05), "wood", "rib")
                for i in range(8):
                    g.box((-0.56 + i * 0.15, -0.31, z + 0.16), (0.09, 0.08, 0.27), "red" if i % 2 else "green", "locker")
        else:
            for x in (-0.42, 0.42):
                g.box((x, -0.25, height * .52), (0.76, 0.04, height * .78), "wood", "wall_M")
                g.cylinder((x + (0.28 if x < 0 else -0.28), -0.30, height * .54), 0.035, 0.05, "gold", "amber", 10)
    elif kind == "bathtub":
        g.box((0, 0, 0.30), (1.75, 0.78, 0.42), "ivory", "wall_M")
        g.box((0, 0, 0.53), (1.40, 0.56, 0.10), "black", "dark")
        for x in (-0.68, 0.68):
            for y in (-0.28, 0.28):
                g.cylinder((x, y, 0), 0.10, 0.12, "gold", "rib", 12)
    elif kind == "vanity":
        g.box((0, 0, 0.55), (2.0, 0.62, 0.28), "wood", "wall_M")
        g.box((0, -0.33, 1.12), (2.0, 0.08, 1.05), "gold", "rib")
        for x in (-0.52, 0.52):
            g.cylinder((x, 0, 0.77), 0.24, 0.08, "ivory", "wall_M", 24)
            g.cylinder((x, 0.18, 0.92), 0.035, 0.34, "gold", "rib", 10)
    elif kind == "wall_lamp":
        g.box((0, 0, 0.40), (0.18, 0.12, 0.65), "wood", "rib")
        g.cylinder((0, -0.05, 0.48), 0.16, 0.20, "gold", "amber", 16)
        g.cylinder((0, -0.05, 0.70), 0.08, 0.08, "ivory", "amber", 16)
    elif kind == "table_lamp":
        g.cylinder((0, 0, 0.02), 0.17, 0.05, "gold", "rib", 16)
        g.cylinder((0, 0, 0.34), 0.035, 0.62, "gold", "rib", 12)
        g.cylinder((0, 0, 0.68), 0.20, 0.22, "ivory", "amber", 18)
    elif kind == "plant_large":
        g.cylinder((0, 0, 0), 0.28, 0.48, "wood_dark", "dark", 18)
        for i in range(12):
            a=i * 2.39996
            x, y = 0.18 * math.cos(a), 0.18 * math.sin(a)
            g.box((x, y, 0.78 + (i % 3) * 0.08), (0.10, 0.42, 0.04), "green", "locker", a)
    elif kind == "rug_lounge":
        g.box((0, 0, 0), (6.0, 8.0, 0.04), "red_dark", "locker")
        g.box((0, 0, 0.025), (5.75, 7.75, 0.018), "red", "locker")
        for x in (-2.75, 2.75):
            g.box((x, 0, 0.045), (0.055, 7.5, 0.02), "gold", "rib")
        for y in (-3.75, 3.75):
            g.box((0, y, 0.045), (5.5, 0.055, 0.02), "gold", "rib")
    elif kind == "rug_runner":
        g.box((0, 0, 0), (2.4, 5.0, 0.04), "red_dark", "locker")
        g.box((0, 0, 0.025), (2.2, 4.8, 0.018), "red", "locker")
        for x in (-1.05, 1.05): g.box((x, 0, 0.045), (0.04, 4.7, 0.02), "gold", "rib")
    else:
        raise ValueError(f"unimplemented component kind: {kind}")


def atlas_rects():
    contract = json.loads(ATLAS.read_text(encoding="utf-8"))
    rects = {}
    for group in ("fixed", "decor"):
        rects.update({name: tuple(info["area"]) for name, info in contract[group].items()})
    return rects


def make_component(slug, asset_id, family, kind, replacement, materials, root_collection, rects):
    builder = Builder()
    if kind.startswith("floor_"):
        add_floor(builder, kind.removeprefix("floor_"))
    elif kind == "wall_standard":
        add_wall_skin(builder)
    elif kind == "wall_window":
        add_wall_skin(builder, window=True)
    elif kind == "wall_door":
        add_door_wall(builder)
    elif kind == "wall_door_boss":
        add_door_wall(builder, boss=True)
    elif kind == "wall_corner_l":
        add_corner(builder)
    elif kind == "door_double":
        add_door(builder)
    elif kind == "boss_door_ritual":
        add_door(builder, boss=True)
    else:
        add_props(builder, kind)

    if not builder.vertices:
        raise ValueError(f"no geometry for {slug}")
    min_v = Vector((min(p[0] for p in builder.vertices), min(p[1] for p in builder.vertices), min(p[2] for p in builder.vertices)))
    max_v = Vector((max(p[0] for p in builder.vertices), max(p[1] for p in builder.vertices), max(p[2] for p in builder.vertices)))
    shift = Vector(((min_v.x + max_v.x) * 0.5, (min_v.y + max_v.y) * 0.5, min_v.z))
    shifted = [tuple(Vector(p) - shift) for p in builder.vertices]

    mesh = bpy.data.meshes.new(f"{slug}_mesh_v023")
    mesh.from_pydata(shifted, [], builder.faces)
    mesh.update(calc_edges=True)
    uv = mesh.uv_layers.new(name="AtlasUV")
    material_by_name = {name: idx for idx, name in enumerate(materials)}
    for name, material in materials.items():
        mesh.materials.append(material)
    for poly, atlas_key, mat_name in zip(mesh.polygons, builder.atlas_keys, builder.materials):
        poly.material_index = material_by_name[mat_name]
        coords = [Vector(mesh.vertices[mesh.loops[li].vertex_index].co) for li in poly.loop_indices]
        # Pick the two axes with the greatest face span and map them into the assigned atlas area.
        spans = [max(v[i] for v in coords) - min(v[i] for v in coords) for i in range(3)]
        axes = sorted(range(3), key=lambda axis: spans[axis], reverse=True)[:2]
        if spans[axes[0]] < 1e-7 or spans[axes[1]] < 1e-7:
            axes = (0, 2)
        rect = rects.get(atlas_key, rects["rib"])
        x, y, w, h = rect
        for loop_index in poly.loop_indices:
            vertex = Vector(mesh.vertices[mesh.loops[loop_index].vertex_index].co)
            values = []
            for axis in axes:
                lo = min(v[axis] for v in coords)
                hi = max(v[axis] for v in coords)
                values.append(0.5 if abs(hi - lo) < 1e-7 else (vertex[axis] - lo) / (hi - lo))
            u_px = x + 0.5 + values[0] * max(1, w - 1)
            v_img_px = y + 0.5 + values[1] * max(1, h - 1)
            uv.data[loop_index].uv = (u_px / 2048.0, 1.0 - v_img_px / 2048.0)
    mesh["uv_contract"] = "shellstorm2.level_atlas.r1"
    mesh["uv_layer"] = "AtlasUV"
    mesh["texture_stage"] = "awaiting_nanobanana3_three_maps"

    col = bpy.data.collections.new(f"Component_{slug}")
    root_collection.children.link(col)
    root = bpy.data.objects.new(f"ROOT_{slug}", None)
    col.objects.link(root)
    body = bpy.data.objects.new(f"{slug}_BODY", mesh)
    col.objects.link(body)
    body.parent = root
    root["asset_id"] = asset_id
    root["asset_version"] = "v023"
    root["block_id"] = "expedition"
    root["level_id"] = "expedition_03"
    root["asset_family"] = "manor_h28"
    root["stage"] = "blender_source_generated"
    root["runtime_integrated"] = False
    root["source_contract"] = "Blender Z-up / front -Y / origin bottom-center"
    root["godot_mapping"] = "(bx,by,bz)->(bx,bz,-by)"
    root["replacement_of"] = replacement or "new_asset_pending_ledger"
    root["texture_contract"] = "three_maps_nanobanana3_only"
    root["uv_contract"] = "shellstorm2.level_atlas.r1"
    root["collision_owner"] = "godot_wrapper"

    bounds = [round(v, 5) for v in (max_v - min_v)]
    return col, root, bounds, len(mesh.polygons)


def write_package(path: Path, scene):
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.data.libraries.write(str(path), {scene}, fake_user=True, path_remap="RELATIVE")


def main():
    args = parse_args()
    batch = args.batch.resolve()
    concept = args.concept.resolve()
    batch.mkdir(parents=True, exist_ok=True)
    (batch / "reference").mkdir(exist_ok=True)
    (batch / "component_packages").mkdir(exist_ok=True)
    (batch / "export").mkdir(exist_ok=True)
    concept_dest = batch / "reference/concept_topview.png"
    shutil.copy2(concept, concept_dest)
    if args.clean:
        clear_scene()

    scene = bpy.context.scene
    scene.name = "Expedition03_Manor_v023_Source"
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene["batch"] = "expedition_03_manor_v023"
    scene["stage"] = "blender_source_generated"
    scene["formal_scene_assembly"] = False
    scene["runtime_integrated"] = False
    scene["three_map_generation"] = "not_started"
    root_collection = collection("01_COMPONENTS_V023")
    reference_collection = collection("90_REFERENCE_ONLY")
    gallery_collection = collection("02_GALLERY_PREVIEW")
    materials = make_materials()
    rects = atlas_rects()

    # Reference image is source-only and hidden from renders.
    image = bpy.data.images.load(str(concept_dest), check_existing=True)
    ref = bpy.data.objects.new("REFERENCE_concept_topview", None)
    ref.empty_display_type = "IMAGE"
    ref.data = image
    ref.empty_display_size = 25.0
    ref.hide_render = True
    reference_collection.objects.link(ref)
    ref["source_only"] = True
    ref["visual_truth"] = "user_concept_image"

    catalog = []
    component_collections = {}
    for slug, asset_id, family, kind, replacement in COMPONENTS:
        col, root, bounds, polygons = make_component(slug, asset_id, family, kind, replacement, materials, root_collection, rects)
        component_collections[slug] = col
        catalog.append({
            "asset_id": asset_id,
            "slug": slug,
            "component_family": family,
            "kind": kind,
            "asset_version": "v023",
            "replacement_of": replacement,
            "level_id": "expedition_03",
            "asset_family": "manor_h28",
            "bounds_size_m": bounds,
            "source_path": f"art_source/environments/tower_zones/expedition/source/common_components/v023/component_packages/{slug}/{slug}_source_v023.blend",
            "optimized_path": None,
            "visual_glb": None,
            "prefab_path": None,
            "runtime_integrated": False,
            "texture_stage": "awaiting_nanobanana3_three_maps",
            "uv_layer": "AtlasUV",
            "polygons_source": polygons,
        })

    # A restrained concept assembly is source review only; it does not correspond to a room TSCN.
    preview_items = [
        ("manor_floor_wood", 0, 0, 0), ("manor_floor_wood", 5, 0, 0),
        ("manor_wall_standard", 0, 2.65, 0), ("manor_wall_door", 5, 2.65, 0),
        ("manor_fireplace", 0, 1.75, 0), ("manor_sofa", 0, -0.35, 0),
        ("manor_coffee_table", 0, -1.35, 0), ("manor_bookcase", -2.1, 0.6, 0),
        ("manor_bed", 2.1, -0.4, 0), ("manor_bathtub", 2.1, 1.25, 0),
    ]
    for index, (slug, x, y, z) in enumerate(preview_items):
        src = component_collections[slug]
        inst = bpy.data.objects.new(f"PREVIEW_{index:02d}_{slug}", None)
        inst.instance_type = "COLLECTION"
        inst.instance_collection = src
        inst.location = (x, y, z)
        gallery_collection.objects.link(inst)
        inst["source_only_preview"] = True

    plan = {
        "schema": "shellstorm2.expedition03.manor_asset_plan",
        "schema_version": 1,
        "batch": "v023",
        "stage": "blender_source_generated",
        "formal_scene_assembly": False,
        "runtime_integrated": False,
        "visual_truth": "user_concept_image",
        "concept_image": "reference/concept_topview.png",
        "concept_sha256": sha256(concept_dest),
        "level_id": "expedition_03",
        "block_id": "expedition",
        "asset_family": "manor_h28",
        "fixed_geometry_contract": {
            "grid_unit_m": 5.0,
            "room_lower_wall_height_m": 2.8,
            "wall_thickness_m": 0.3,
            "floor_tile_m": [5.0, 5.0, 0.1],
            "ordinary_door_opening_m": [2.2, 2.5],
            "boss_door_opening_m": [3.0, 2.5],
            "origin": "bottom_center",
            "blender_up": "+Z",
            "front_axis": "-Y",
            "godot_mapping": "(bx,by,bz)->(bx,bz,-by)",
        },
        "material_contract": {
            "runtime_maps": ["albedo.png", "normal_gl.png", "metallic.png"],
            "uv_contract": "res://docs/v0.1/design/refs/level_scene/atlas_contract.json",
            "uv_layer": "AtlasUV",
            "source_preview_only": True,
            "old_palette_allowed": False,
        },
        "replacement_scope": {
            "replace_existing_floor": True,
            "replace_existing_walls": True,
            "replace_existing_door_walls": True,
            "preserve_whitebox": True,
            "preserve_door_state_owner": True,
            "preserve_godot_formal_scenes": True,
        },
        "components": catalog,
    }
    (batch / "component_plan.json").write_text(json.dumps(plan, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (batch / "component_catalog.json").write_text(json.dumps({"components": catalog}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    readme = f"""# 远征03无限公馆 v023 Blender源资产批次\n\n- 视觉真源：`reference/concept_topview.png`（用户提供概念图）\n- 当前阶段：`blender_source_generated`\n- 本批只制作Blender可编辑源；未导出GLB、未导入Godot、未生成三张正式运行贴图。\n- 原有地板、直墙、L转角、普通门墙、Boss门墙和门扇全部按本批替换目标重新建模。\n- 保留远征03白盒尺寸、5m模数、2.8m公馆下段、普通门2.2m净宽、Boss门3.0m净宽、Godot门状态Owner。\n- 所有模型使用`AtlasUV`，固定UV来自工程的`docs/v0.1/design/refs/level_scene/atlas_contract.json`。材质为待三图生成的源预览材质，不能作为运行材质。\n- 旧v017-v022源、正式运行Prefab、正式房间TSCN和账本均未改。\n\n## 下一步\n\n1. 在Blender中打开`复古公馆_组件母版_v023.blend`逐件检查概念图比例、反面、接口和UV。\n2. 另存优化母版，关闭后重开，执行面数/包络/法线/四向保真检查。\n3. 冻结颜色版后，使用Nano Banana 3制作整关三张图。\n4. 通过样房后再导出GLB并进入Godot接入。\n"""
    (batch / "README.md").write_text(readme, encoding="utf-8")

    master_path = batch / "复古公馆_组件母版_v023.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(master_path))
    # Package source libraries are written in a separate process after the master is saved.
    # Blender 5.2 can crash when bpy.data.libraries.write copies a live scene in-process.
    for item in catalog:
        package_dir = batch / "component_packages" / item["slug"]
        package_dir.mkdir(parents=True, exist_ok=True)
        source_path = (package_dir / f"{item['slug']}_source_v023.blend").relative_to(ROOT).as_posix()
        item["source_path"] = source_path
        item["source_sha256"] = None
        manifest = dict(item)
        manifest.update({
            "schema": "shellstorm2.scene.component_manifest",
            "schema_version": 1,
            "source_path": source_path,
            "source_sha256": None,
            "optimized_path": None,
            "visual_glb": None,
            "prefab_path": None,
            "runtime_integrated": False,
            "source_only": True,
            "ledger_status": "pending_blender_review",
        })
        (package_dir / "asset_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Package paths and hashes will be filled by the external package writer.
    for item in catalog:
        package_dir = batch / "component_packages" / item["slug"]
        item["source_path"] = (package_dir / f"{item['slug']}_source_v023.blend").relative_to(ROOT).as_posix()
    (batch / "component_catalog.json").write_text(json.dumps({"components": catalog}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    plan["components"] = catalog
    (batch / "component_plan.json").write_text(json.dumps(plan, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(json.dumps({
        "batch": str(batch),
        "master": str(master_path),
        "concept_sha256": plan["concept_sha256"],
        "components": len(catalog),
        "source_packages": len(list((batch / "component_packages").glob("*/ *_source_v023.blend"))),
        "formal_scene_assembly": False,
        "runtime_integrated": False,
        "three_maps": False,
    }, ensure_ascii=False))


if __name__ == "__main__":
    main()
