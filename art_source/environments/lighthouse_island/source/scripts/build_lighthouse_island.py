"""Build the editable lighthouse island asset library, assembled scene, lighting and renders.

Run with:
  blender --background --factory-startup --python build_lighthouse_island.py -- --project-root <...> --quality draft
"""

import argparse
import datetime
import json
import math
import os
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector, Euler

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from lighthouse_build_lib import (
    MeshBuilder, make_atlas_material, make_flat_material, make_water_material, build_mesh_object, add_instance,
)
from lighthouse_components import (
    make_lighthouse, make_tile_grass, make_tile_rose_edge, make_tile_corner, make_flagstone,
    make_stone_steps, make_grass_tuft, make_moss_clump, make_rock_pink_large,
    make_rock_pink_small, make_rock_gray_boulder, make_rock_shard, make_stone_pillar,
    make_tree, make_wooden_stairs, make_wooden_dock,
)
from lighthouse_environment import (
    PLATEAU_TOP, make_island_terrain, make_sea_rock, make_sailboat,
    add_penguin, make_torch, make_simple_flower,
)


def args_after_marker():
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def parse_args():
    parser = argparse.ArgumentParser()
    parser.add_argument("--project-root", default=str(SCRIPT_DIR.parents[3]))
    parser.add_argument("--quality", choices=["draft", "final"], default="draft")
    parser.add_argument("--views", default="hero,components")
    parser.add_argument("--save", action="store_true")
    parser.add_argument("--no-load", action="store_true")
    return parser.parse_args(args_after_marker())


ARGS = parse_args()
ROOT = Path(ARGS.project_root).resolve()
ASSET_ROOT = ROOT / "art_source/environments/lighthouse_island"
ATLAS_PATH = ASSET_ROOT / "textures/lighthouse_atlas.png"
SOURCE_DIR = ASSET_ROOT / "source"
PREVIEW_DIR = ASSET_ROOT / "previews"
PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
MASTER = SOURCE_DIR / "lighthouse_island_master_v001.blend"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for datablocks in (bpy.data.objects, bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.cameras, bpy.data.lights, bpy.data.images):
        for block in list(datablocks):
            try:
                datablocks.remove(block)
            except Exception:
                pass
    for collection in list(bpy.data.collections):
        try:
            bpy.data.collections.remove(collection)
        except Exception:
            pass


def collection(name, parent=None):
    c = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(c)
    return c


def set_origin_to_ground(obj, x=0.0, y=0.0):
    """Keep mesh coordinates authored around z=0; shift internal origin if an omitted source needs it."""
    obj.location.x = x
    obj.location.y = y


def look_at(obj, target):
    direction = Vector(target) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def place_instance(name, source, coll, x, y, z, rz=0.0, scale=1.0, tilt=None):
    rot = tilt if tilt is not None else (0.0, 0.0, math.radians(rz))
    return add_instance(name, source, coll, location=(x, y, z), rotation=rot, scale=scale)


def build_master_scene():
    clear_scene()
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = 30
    scene["asset_family"] = "lighthouse_island"
    scene["source_version"] = "v001"
    scene["scale_reference"] = "1 unit = 1 m; tower total height 9.1 m designed from orthographic sheet proportions"
    scene["visual_target"] = "reference.png; stylized low-poly turquoise coastal lighthouse island"

    library_root = collection("02_ASSET_LIBRARY")
    core_collections = {key: collection(name, library_root) for key, name in [
        ("lighthouse", "01_Lighthouse"), ("floors", "02_FloorTiles"),
        ("stone_steps", "03_StoneSteps"), ("grass", "04_Grass"),
        ("rocks", "05_Rocks"), ("pillar", "06_StonePillar"),
        ("tree", "07_Tree"), ("wood", "08_WoodenStairs"),
    ]}
    for key in core_collections:
        core_collections[key].color_tag = {"lighthouse": "COLOR_04", "floors": "COLOR_03", "stone_steps": "COLOR_02",
                                           "grass": "COLOR_05", "rocks": "COLOR_06", "pillar": "COLOR_02",
                                           "tree": "COLOR_05", "wood": "COLOR_01"}[key]

    atlas = make_atlas_material("ATLAS_Lighthouse_Painted", str(ATLAS_PATH), roughness=.85, specular=.16)
    core_materials = {"ATLAS": atlas}
    sources = {}
    meta = {}

    def register(key, name, builder, group, description):
        obj = build_mesh_object(builder, name, atlas, core_collections[group], asset_id=name)
        mesh = obj.data
        mesh.calc_loop_triangles()
        coords = [Vector(v) for v in builder.verts]
        min_v = Vector((min(v.x for v in coords), min(v.y for v in coords), min(v.z for v in coords)))
        max_v = Vector((max(v.x for v in coords), max(v.y for v in coords), max(v.z for v in coords)))
        size = max_v - min_v
        obj["source_turnaround"] = {"lighthouse": "02_lighthouse", "floors": "03_floor_tiles", "stone_steps": "04_stone_steps",
                                    "grass": "05_grass", "rocks": "06_rocks", "pillar": "07_stone_pillar",
                                    "tree": "08_tree", "wood": "09_wooden_stairs"}[group]
        obj["component_role"] = description
        obj["local_bounds_min"] = tuple(round(n, 4) for n in min_v)
        obj["local_bounds_max"] = tuple(round(n, 4) for n in max_v)
        obj["dimensions_m"] = tuple(round(n, 4) for n in size)
        sources[key] = obj
        meta[key] = {
            "object": name, "collection": core_collections[group].name, "asset_id": name,
            "triangles": len(mesh.loop_triangles), "vertices": len(mesh.vertices),
            "dimensions_m": [round(n, 4) for n in size],
            "bounds_min_m": [round(n, 4) for n in min_v], "bounds_max_m": [round(n, 4) for n in max_v],
            "uv_layer": "AtlasUV", "uv_swatch_cells": sorted(set(builder.cells)),
            "face_count": len(mesh.polygons), "description": description,
        }
        print(f"[ASSET] {name}: {len(mesh.loop_triangles)} tris, dims={tuple(round(n, 3) for n in size)}")
        return obj

    register("lighthouse", "01_Lighthouse", make_lighthouse(), "lighthouse", "faceted ivory stone tower on stepped plinth, terracotta hip roof, arched timber door")
    register("tile_grass", "02_FloorTile_Grass", make_tile_grass(), "floors", "2.2 m grass-capped modular ground slab")
    register("tile_rose_edge", "02_FloorTile_RoseEdge", make_tile_rose_edge(), "floors", "2.2 m pink cliff-edge edge slab")
    register("tile_corner", "02_FloorTile_Corner", make_tile_corner(), "floors", "2.2 m chipped pink corner slab")
    register("flagstone_plain", "02_FloorTile_LimestoneSlab", make_flagstone(), "floors", "small warm-gray limestone paving slab")
    register("stone_steps", "03_StoneSteps", make_stone_steps(), "stone_steps", "long straight flight of 17 chunky stone steps with low cheek walls")
    register("door_steps", "03_StoneSteps_Short", make_stone_steps(steps=5, width=1.64, rise=.186, run=.0125), "stone_steps", "short blocks appended into the lighthouse plinth")
    register("grass_tuft", "04_Grass_Tuft", make_grass_tuft(), "grass", "nine-blade low-poly grass tuft")
    register("moss_clump", "04_Grass_MossClump", make_moss_clump(), "grass", "faceted mossy groundcover clump")
    register("rock_pink_large", "05_Rock_PinkCliff", make_rock_pink_large(), "rocks", "faceted rose-pink cliff chunk with moss")
    register("rock_pink_small", "05_Rock_RoseChunk", make_rock_pink_small(), "rocks", "small rose-pink faceted rock")
    register("rock_gray_boulder", "05_Rock_GrayBoulder", make_rock_gray_boulder(), "rocks", "pale warm-gray coastal boulder with mossy cap")
    register("rock_shard", "05_Rock_LimestoneShard", make_rock_shard(), "rocks", "low pale limestone shard")
    register("stone_pillar", "06_StonePillar", make_stone_pillar(), "pillar", "freestanding broken four-block stone pillar with moss")
    register("tree", "07_CoastalTree", make_tree(), "tree", "low-poly coastal tree with twisting trunk, five crown lobes")
    register("wooden_stairs", "08_WoodenStairs", make_wooden_stairs(), "wood", "honey timber plank stair with rope rail posts")
    register("wooden_stairs_shore", "08_WoodenStairs_Shore", make_wooden_stairs(posts_to_water=True), "wood", "wooden stair with posts extended down into the shoreline")
    register("wooden_dock", "08_WoodenLanding", make_wooden_dock(), "wood", "honey timber landing platform with rope rail posts")

    # Hide the library from default view layer; the library objects stay editable in Outliner.
    library_root.hide_render = True
    library_root.hide_viewport = True
    for obj in sources.values():
        obj.hide_render = True
        obj.hide_set(True)

    assembly = collection("01_ASSEMBLY_LighthouseIsland")
    terrain_coll = collection("E1_Terrain_and_Ocean", assembly)
    structures = collection("E2_Lighthouse_and_Stairs", assembly)
    vegetation = collection("E3_Vegetation", assembly)
    rocks_coll = collection("E4_Rocks", assembly)
    characters = collection("E5_Characters_and_Flags", assembly)
    wood_coll = collection("E6_Timber_Docks", assembly)
    ocean_coll = collection("E7_Ocean_and_Far_Rocks", assembly)

    # Ground terrain and foam built directly, not part of the reusable core library.
    terrain_builder, foam_builder = make_island_terrain()
    terrain = build_mesh_object(terrain_builder, "E_island_terrain", atlas, terrain_coll)
    foam = build_mesh_object(foam_builder, "E_shore_foam", atlas, terrain_coll)
    for obj in (terrain, foam):
        obj["assembly_role"] = "environment_geometry_derived_from_reference"
    # face normals may be mixed after generated icosphere merges; recalc outside so lighting stays outward.
    for obj in list(assembly.all_objects):
        if obj.type == "MESH":
            import bmesh
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            if obj.name == "E_island_terrain":
                bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
                bm.to_mesh(obj.data)
            bm.free()

    # Surface tiles: top at ~2.08 m. Each tile is placed by hand and shares the library mesh.
    tile_grid = [
        (-4.40, 1.40, 0), (-2.20, 1.60, 0), (0.0, 1.50, 0), (2.20, 1.45, 0), (4.40, 1.25, 0),
        (-4.60, -.80, 18), (-2.34, -.75, -7), (-.05, -.76, 8), (2.15, -.72, 14), (4.37, -.83, -15),
        (-4.28, -3.02, 24), (-2.14, -3.17, -9), (.06, -3.17, 7), (2.34, -3.07, 19), (4.43, -2.94, 38),
    ]
    for index, (x, y, rz) in enumerate(tile_grid):
        place_instance(f"E_tile_grass_{index:02d}", sources["tile_grass"], terrain_coll, x, y, PLATEAU_TOP - .678 * .46 + .016, rz=rz, scale=(1.0, 1.0, .46))
    for index, (x, y, rz) in enumerate([(-5.25, -2.20, 25), (-3.52, -3.45, -5), (-5.92, -.41, 80), (5.83, -2.47, -19), (5.92, 1.46, 64)]):
        place_instance(f"E_tile_rose_edge_{index:02d}", sources["tile_rose_edge"], terrain_coll, x, y, PLATEAU_TOP - .927 * .50 + .002, rz=rz, scale=(1.0, 1.0, .50))
    for index, (x, y, rz) in enumerate([(5.65, -3.42, 48), (-5.63, -2.65, 42)]):
        place_instance(f"E_tile_corner_{index:02d}", sources["tile_corner"], terrain_coll, x, y, PLATEAU_TOP - .857 * .48 + .004, rz=rz, scale=(1.0, 1.0, .48))

    # Left terrace has four flat limestone boards stepping toward the dock.
    for index, (x, y, rz) in enumerate([(-5.28, 1.12, -22), (-4.35, 1.66, -28), (-3.39, 2.11, -33), (-4.29, .09, 5), (-2.51, -1.16, 24)]):
        place_instance(f"E_flagstone_{index:02d}", sources["flagstone_plain"], structures, x, y, 2.125, rz=rz, scale=1.10 if index != 3 else .92)

    # Lighthouse
    place_instance("E_lighthouse_main", sources["lighthouse"], structures, -1.33, .17, PLATEAU_TOP + .025, rz=-8)
    for index, (x, y, rz) in enumerate([(-2.70, -2.09, -30), (-2.05, -3.03, -11)]):
        place_instance(f"E_steps_at_lighthouse_{index:02d}", sources["door_steps"], structures, x, y, PLATEAU_TOP + .005, rz=rz, scale=.93)
    # Tall front-right coastal staircase, recessed between slabs and coast cliff.
    step_meta = meta["stone_steps"]
    place_instance("E_stone_steps_main", sources["stone_steps"], structures, 4.38, -1.80, PLATEAU_TOP + .005, rz=25.5, scale=1.0)

    # Stone pillar at right coast, mossy boulder on left.
    place_instance("E_stone_pillar_main", sources["stone_pillar"], structures, 2.72, 1.83, PLATEAU_TOP - .015, rz=7, scale=1.30)
    place_instance("E_boulder_left_cluster", sources["rock_gray_boulder"], rocks_coll, -4.91, .56, PLATEAU_TOP + .05, rz=-38, scale=.98)
    place_instance("E_boulder_left_shard", sources["rock_shard"], rocks_coll, -4.22, -.15, PLATEAU_TOP, rz=24, scale=.55)
    place_instance("E_torch_shard_a", sources["rock_shard"], rocks_coll, -.12, -2.12, PLATEAU_TOP, rz=32, scale=.82)
    place_instance("E_torch_shard_b", sources["rock_shard"], rocks_coll, .67, -1.96, PLATEAU_TOP, rz=-72, scale=.66)

    # Tree behind the lighthouse, facing like the reference silhouette.
    place_instance("E_coastal_tree_main", sources["tree"], vegetation, -3.88, 2.68, PLATEAU_TOP + .02, rz=45, scale=.86)
    # Scattered grass and moss, mostly at edges and around the lighthouse.
    rng = random.Random(991)
    tuft_spots = [
        (-3.66, -1.71, .77), (-3.0, -2.24, .55), (-1.94, -2.47, .63), (-.53, -2.47, .51),
        (.88, -1.76, .62), (1.48, .48, .68), (2.03, .67, .62), (2.54, .43, .54),
        (3.00, .04, .51), (1.10, 1.72, .58), (.56, 2.15, .64), (-.42, 2.18, .65),
        (-1.02, 1.86, .56), (-2.56, 2.33, .72), (-3.32, 2.03, .67), (-5.12, .21, .59),
        (2.27, 1.81, .51), (2.95, 1.72, .50), (4.72, 1.63, .49), (5.18, 1.67, .51),
        (5.42, -.55, .61), (5.88, -.81, .64), (5.31, -1.62, .58), (5.0, -2.44, .59),
        (3.04, -3.35, .51), (1.20, -3.61, .52), (-2.84, -3.33, .57), (-4.62, -2.32, .53),
        (-5.64, .72, .49), (-2.1, .94, .38), (-.42, .92, .39), (-2.39, -.24, .42),
        (-4.6, 2.18, .60), (-2.63, 1.30, .37), (3.31, 2.33, .47), (4.12, 1.98, .47),
    ]
    for index, (x, y, scale) in enumerate(tuft_spots):
        place_instance(f"E_grass_tuft_{index:02d}", sources["grass_tuft"], vegetation, x, y, PLATEAU_TOP - .012, rz=rng.uniform(0, 360), scale=scale)
    moss_spots = [(-3.62, 2.43, 1.02), (-3.03, -2.31, .68), (-4.49, -.23, .90), (-.63, -2.11, .75),
                  (1.13, .12, .59), (2.70, 1.19, .71), (5.45, 1.42, 1.0), (5.92, -.47, .86),
                  (4.67, -1.15, .67), (.72, 2.06, .72), (-1.26, 1.81, .70), (3.85, -3.45, .73),
                  (-4.72, 2.11, .66), (1.49, -.19, .48), (-2.80, 2.50, .91)]
    for index, (x, y, scale) in enumerate(moss_spots):
        place_instance(f"E_moss_clump_{index:02d}", sources["moss_clump"], vegetation, x, y, PLATEAU_TOP - .018, rz=rng.uniform(0, 360), scale=scale)
    # Small pink stones clustered in a few locations, not evenly sprinkled.
    for index, (x, y, z, s, rz) in enumerate([(-5.09, -.20, 2.09, .54, 32), (-4.86, -.02, 2.07, .38, -35), (4.91, -1.83, 2.03, .43, 110),
                                             (-2.92, 1.78, 2.08, .42, 57), (1.74, 2.22, 2.06, .37, -17), (5.12, 1.84, 1.84, .50, 65)]):
        place_instance(f"E_rose_chunk_{index:02d}", sources["rock_pink_small"], rocks_coll, x, y, z, rz=rz, scale=s)

    # Foreground and mid-water boulders like the ring of sea stacks.
    seaboulders = [
        (-9.45, -2.0, .125, 1.18, 71, 1.32), (-10.86, -1.08, .065, .86, -20, 1.65),
        (6.48, 2.26, .12, .22, -20, .55), (8.78, 3.42, .115, .62, 12, 1.07),
        (10.70, 4.00, .115, .67, -30, 1.19), (10.12, 1.42, .11, .48, 50, .89),
        (8.10, 4.17, .115, .47, 35, .65), (9.98, -1.24, .12, .68, -12, 1.27),
        (11.4, -2.61, .14, 1.16, 18, 1.86), (8.93, -3.19, .115, .58, -31, .80),
        (-7.84, -4.55, .12, .52, 17, .67), (7.14, -4.91, .11, .69, 54, .85),
    ]
    for index, (x, y, z, s, rz, sx) in enumerate(seaboulders):
        temp = make_sea_rock(seed=710 + index, radii=(1.20 if index not in (0, 8) else 1.15, .96, .66 if index not in (0, 8) else .82), moss=.57)
        key = f"far_rock_{index:02d}"
        obj = build_mesh_object(temp, "E_" + key, atlas, ocean_coll)
        obj.location = (x, y, z)
        obj.rotation_euler = (.0, .0, math.radians(rz))
        obj.scale = (sx * s, s, s * (1.0 if index not in (0, 8) else 1.10))
        obj["assembly_role"] = "environment_rock"
        if index in (0, 8, 10):
            # a sweeping dark transparent-ish ground shadow at the water line
            shadow = bpy.data.materials.get("E_Water_Shadow") or make_flat_material("E_Water_Shadow", (.005, .13, .24), roughness=.7)
        if index == 0:
            # second smaller fractured piece beneath the large foreground stack
            extra = build_mesh_object(make_sea_rock(seed=799, radii=(1.10, .90, .70), moss=.32), "E_far_rock_00_base", atlas, ocean_coll)
            extra.location = (x + .20, y - .18, z - .04)
            extra.rotation_euler = (0.0, 0.0, -.28)
            extra.scale = (s * 1.19, s * 1.19, s * 1.2)

    # Minimal painted water plane; ocean material is environment only, not part of component atlas.
    water_mesh = bpy.data.meshes.new("E_ocean_water_mesh")
    water_mesh.from_pydata([(-95, -75, -.035), (95, -75, -.035), (95, 75, -.035), (-95, 75, -.035)], [], [(0, 1, 2, 3)])
    water_mesh.materials.append(make_water_material("E_Ocean_Turquoise"))
    ocean = bpy.data.objects.new("E_ocean_water", water_mesh)
    ocean_coll.objects.link(ocean)
    ocean["assembly_role"] = "environment_water"
    # painted stylized large-scale wave ribbons, low contrast to match the reference's luminous turquoise sea.
    float_b = MeshBuilder(888)
    wr = random.Random(888)
    for index in range(52):
        x, y = wr.uniform(-25, 25), wr.uniform(-17, 17)
        if abs(x) < 8.2 and -6.2 < y < 5.0:
            continue
        length = wr.uniform(.7, 2.7)
        width = wr.uniform(.025, .07)
        angle = wr.uniform(-.50, .25)
        dx, dy = math.cos(angle) * length, math.sin(angle) * length
        px, py = -math.sin(angle) * width, math.cos(angle) * width
        z = .018
        float_b.face([(x, y, z), (x + dx * .45 + px, y + dy * .45 + py, z), (x + dx, y + dy, z), (x + dx * .45 - px, y + dy * .45 - py, z + .002)], ["water", "moss", "forest"], cell="water")
    ribbons = build_mesh_object(float_b, "E_ocean_wave_ribbons", atlas, ocean_coll)
    ribbons["assembly_role"] = "environment_painted_wave_ribbons"

    # Sailboat in upper left distance (background supportive prop).
    boat_b = make_sailboat()
    boat = build_mesh_object(boat_b, "E_sailboat", atlas, ocean_coll)
    boat.location = (-9.25, 6.45, -.025)
    boat.rotation_euler = (0.0, .03, math.radians(-16))
    boat.scale = (1.08, 1.04, 1.08)
    # soft dark shadow under the boat
    shadow_mesh = bpy.data.meshes.new("E_boat_water_shadow_mesh")
    shadow_mesh.from_pydata([(-1.35, -.70, .014), (1.68, -.80, .014), (1.85, .50, .014), (-.5, .70, .014)], [], [(0, 1, 2, 3)])
    shadow_mesh.materials.append(make_flat_material("E_boat_water_shadow", (.012, .15, .26), roughness=.55))
    boat_shadow = bpy.data.objects.new("E_boat_water_shadow", shadow_mesh)
    ocean_coll.objects.link(boat_shadow)
    boat_shadow.location = boat.location
    boat_shadow.rotation_euler = boat.rotation_euler

    # Torch with emissive flame at the front edge of the grass.
    make_torch({}, characters, (.30, -2.47, PLATEAU_TOP + .025))
    # tiny foreground flowers.
    flower_pink = make_flat_material("E_flower_pink", (.89, .34, .39), roughness=.66)
    flower_red = make_flat_material("E_flower_red", (.88, .16, .11), roughness=.62)
    stem_green = make_flat_material("E_flower_stem", (.12, .35, .12), roughness=.78)
    make_simple_flower(characters, "E_flower_left", (-2.57, -1.75, PLATEAU_TOP + .028), flower_red, stem_green, scale=.82, seed=902)
    make_simple_flower(characters, "E_flower_right1", (5.47, -.83, PLATEAU_TOP - .01), flower_pink, stem_green, scale=.74, seed=903)
    make_simple_flower(characters, "E_flower_right2", (5.51, -1.37, PLATEAU_TOP + .005), flower_red, stem_green, scale=.65, seed=904)
    make_simple_flower(characters, "E_flower_right3", (5.80, .08, PLATEAU_TOP - .01), flower_pink, stem_green, scale=.70, seed=905)

    # Characters: one fishing at top of the stone stair, one waving a heart flag by the dock.
    character_mats = {
        "navy": make_flat_material("E_penguin_navy", (.022, .046, .135), roughness=.67),
        "ivory_flat": make_flat_material("E_penguin_ivory", (.88, .88, .83), roughness=.63),
        "orange": make_flat_material("E_penguin_orange", (.95, .43, .09), roughness=.56),
        "blue": make_flat_material("E_penguin_blue", (.07, .24, .50), roughness=.56),
        "pink_cloth": make_flat_material("E_flag_pink", (.96, .70, .72), roughness=.72),
        "red_heart": make_flat_material("E_heart_red", (.90, .12, .15), roughness=.52, emission=(.9, .10, .12), emission_strength=.22),
    }
    add_penguin(None, character_mats, characters, "E_penguin_fisher", (3.69, -1.12, PLATEAU_TOP + .09), rotation_z=-.95, scale=1.11, holding="fish")
    add_penguin(None, character_mats, characters, "E_penguin_flagbearer", (5.46, -5.00, PLATEAU_TOP + .26), rotation_z=-1.07, scale=1.21, holding="flag")

    # Left jetty: wider landing + narrow connecting bridge + short boarding stair.
    left_landing = place_instance("E_wood_landing_left", sources["wooden_dock"], wood_coll, -8.43, 2.64, .42, rz=-33)
    left_bridge_source = register("wooden_bridge", "08_WoodenBridge_Narrow", make_wooden_dock(seed=86, length=3.45, width=1.55), "wood", "narrow plank bridge with three rope posts per side")
    left_bridge_source.hide_render = True
    left_bridge_source.hide_set(True)
    left_bridge = place_instance("E_wood_bridge_left", left_bridge_source, wood_coll, -6.03, 1.92, .63, rz=29)
    left_stair = place_instance("E_wood_stairs_left", sources["wooden_stairs_shore"], wood_coll, -4.92, 1.66, .51, rz=33, scale=(.93, .82, .93))
    right_source = register("wooden_short_dock", "08_WoodenDock_Short", make_wooden_dock(seed=87, length=1.78, width=1.76), "wood", "short plank landing with rope posts")
    right_source.hide_render = True
    right_source.hide_set(True)
    right_dock = place_instance("E_wood_dock_right", right_source, wood_coll, 5.46, -5.06, PLATEAU_TOP - .035, rz=79, scale=(1.06, 1.0, 1.0))

    # Lighting and camera ---------------------------------------------------------------------
    studio = collection("90_RENDER_SCENE")
    camera_data = bpy.data.cameras.new("Camera_Hero")
    camera = bpy.data.objects.new("Camera_Hero", camera_data)
    studio.objects.link(camera)
    camera.location = (0.16, -29.50, 24.50)
    look_at(camera, (0.10, -0.10, 3.25))
    camera_data.lens = 47.25
    camera_data.sensor_width = 36
    camera_data.clip_start = .1
    camera_data.clip_end = 400
    scene.camera = camera

    def sun(name, rotation_deg, color, energy, angle_deg, shadow=True):
        data = bpy.data.lights.new(name, "SUN")
        data.energy = energy
        data.color = color
        data.angle = math.radians(angle_deg)
        data.use_shadow = shadow
        obj = bpy.data.objects.new(name, data)
        obj.rotation_euler = tuple(math.radians(v) for v in rotation_deg)
        studio.objects.link(obj)
        return obj

    sun("Key_Sun_Warm", (46.0, -14.0, -42.0), (1.0, .925, .80), 3.62, 4.0)
    sun("Fill_Area_Sky", (30.0, 22.0, 122.0), (.50, .76, 1.0), .28, 22.0, shadow=False)
    sun("Rim_Area_Aqua", (62.0, 0.0, 175.0), (.68, .91, 1.0), .24, 28.0, shadow=False)
    fill_data = bpy.data.lights.new("Fill_Large_Soft", "AREA")
    fill_data.energy = 460
    fill_data.shape = "DISK"
    fill_data.size = 12.0
    fill_data.color = (.62, .83, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Large_Soft", fill_data)
    fill_obj.location = (2.5, -9.5, 11.5)
    look_at(fill_obj, (.0, .0, 2.0))
    studio.objects.link(fill_obj)
    # Warm localized flame point for the foreground torch.
    flame_data = bpy.data.lights.new("Torch_Warm_Point", "POINT")
    flame_data.energy = 115
    flame_data.color = (1.0, .37, .10)
    flame_data.shadow_soft_size = .31
    flame_obj = bpy.data.objects.new("Torch_Warm_Point", flame_data)
    flame_obj.location = (.31, -2.49, PLATEAU_TOP + .78)
    studio.objects.link(flame_obj)
    world = bpy.data.worlds.new("World_Aqua_Daylight")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (.24, .48, .58, 1.0)
    bg.inputs["Strength"].default_value = .32
    scene.world = world

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24 if ARGS.quality == "draft" else 56
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 5
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.transparent_max_bounces = 3
    scene.render.resolution_x = 960 if ARGS.quality == "draft" else 1600
    scene.render.resolution_y = 540 if ARGS.quality == "draft" else 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = -.03
    scene.render.use_file_extension = True
    scene.render.filepath = "//previews/hero_island_v001.png"
    try:
        scene.render.image_settings.color_depth = "8"
        scene.render.threads_mode = "AUTO"
    except Exception:
        pass

    # Store a machine-readable inventory in the scene and filesystem.
    manifest = {
        "asset_family": "lighthouse_island", "source_version": "v001",
        "reference": "reference/reference.png",
        "nano_banana_3_generated": "generated/nano_banana_3/",
        "atlas": "textures/lighthouse_atlas.png",
        "atlas_grid": [5, 5], "core_component_types": 8,
        "core_mesh_count": len(sources), "core_mesh_objects": meta,
        "assembly_collection": assembly.name,
        "instance_count": len([o for o in assembly.all_objects if o.get("assembly_role") in ("linked_component_instance", "background_character")]),
        "total_assembly_triangles": 0,
        "camera": {"location": list(camera.location), "target": [0.10, -0.10, 3.25], "lens_mm": camera_data.lens, "sensor_width_mm": camera_data.sensor_width},
        "built_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    }
    # evaluated triangle count in assembly
    deps = bpy.context.evaluated_depsgraph_get()
    total_tris = 0
    for obj in assembly.all_objects:
        if obj.type == "MESH":
            ob_eval = obj.evaluated_get(deps)
            mesh = ob_eval.to_mesh()
            mesh.calc_loop_triangles()
            total_tris += len(mesh.loop_triangles)
            ob_eval.to_mesh_clear()
    manifest["total_assembly_triangles"] = total_tris
    manifest_path = ASSET_ROOT / "lighthouse_island_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print("[MANIFEST]", manifest_path, "tris_in_assembly", total_tris, "core_meshes", len(sources))
    return scene, camera, sources, assembly, meta


def render_view(scene, name):
    target = PREVIEW_DIR / name
    scene.render.filepath = str(target)
    bpy.ops.render.render(write_still=True)
    print("[RENDER]", target, target.exists())


def render_component_sheet(root_dir, sources):
    """Create isolated front/side/top orthographic renders for each core component in a dedicated temporary scene."""
    sheet_dir = PREVIEW_DIR / "components_orthographic"
    sheet_dir.mkdir(parents=True, exist_ok=True)
    old_scene = bpy.context.scene
    old_coll = list(bpy.data.objects)
    bpy.ops.scene.new(type="NEW")
    sheet = bpy.context.scene
    sheet.render.engine = "CYCLES"
    sheet.cycles.device = "CPU"
    sheet.cycles.samples = 12
    sheet.cycles.use_denoising = True
    sheet.cycles.max_bounces = 2
    sheet.cycles.diffuse_bounces = 1
    sheet.cycles.glossy_bounces = 1
    sheet.render.resolution_x = 560
    sheet.render.resolution_y = 560
    sheet.render.resolution_percentage = 100
    sheet.render.image_settings.file_format = "PNG"
    sheet.render.film_transparent = False
    sheet.view_settings.view_transform = "Standard"
    sheet.view_settings.look = "None"
    sheet.view_settings.exposure = .0
    slate_world = bpy.data.worlds.new("World_Ortho_Neutral")
    slate_world.use_nodes = True
    slate_bg = slate_world.node_tree.nodes.get("Background")
    slate_bg.inputs["Color"].default_value = (.72, .74, .77, 1.0)
    slate_bg.inputs["Strength"].default_value = .86
    slate_world.color = (.15, .16, .18)
    sheet.world = slate_world
    # simple three-light setup
    for name, rotation, energy in [("SheetKey", (48, -15, -38), 2.2), ("SheetFill", (40, 25, 130), .80), ("SheetRim", (58, 0, 180), .45)]:
        data = bpy.data.lights.new(name + "_data", "SUN")
        data.energy = energy
        data.angle = math.radians(12)
        obj = bpy.data.objects.new(name, data)
        obj.rotation_euler = tuple(math.radians(v) for v in rotation)
        sheet.collection.objects.link(obj)
    copy_coll = bpy.data.collections.new("TMP_sheet_objects")
    sheet.collection.children.link(copy_coll)
    cam_data = bpy.data.cameras.new("TMP_orthocam")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("TMP_orthocam", cam_data)
    copy_coll.objects.link(cam)
    sheet.camera = cam
    # render only representative root assets, skip assembly-specific variants
    representative = ["lighthouse", "tile_grass", "stone_steps", "grass_tuft", "rock_pink_large", "stone_pillar", "tree", "wooden_stairs"]
    for key in representative:
        src = sources[key]
        temp = src.copy()
        temp.data = src.data
        copy_coll.objects.link(temp)
        temp.hide_render = False
        bounds_min = Vector(src["local_bounds_min"])
        bounds_max = Vector(src["local_bounds_max"])
        center = (bounds_min + bounds_max) * .5
        dims = bounds_max - bounds_min
        radius = max(dims) * .68
        temp.location = -center
        cam_data.ortho_scale = max(dims) * 1.26
        views = {
            "front": ((0, -10, 0), (0, 0, 0)),
            "side": ((10, 0, 0), (math.radians(90), 0, 0)),
            "top": ((0, 0, 10), (0, 0, 0)),
        }
        for view_name, (offset, rot) in views.items():
            cam.location = Vector(center) + Vector(offset)
            cam.rotation_euler = (0, 0, 0)
            look_at(cam, center)
            sheet.render.filepath = str(sheet_dir / f"{src.name}_{view_name}.png")
            bpy.ops.render.render(write_still=True)
        print("[ORTHO]", src.name)
        bpy.data.objects.remove(temp, do_unlink=True)
    bpy.context.window.scene = old_scene


def main():
    if not ATLAS_PATH.exists():
        raise FileNotFoundError(ATLAS_PATH)
    scene, camera, sources, assembly, meta = build_master_scene()
    if ARGS.save:
        bpy.ops.file.pack_all()
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(MASTER))
        print("[SAVED]", MASTER)
    views = [v.strip() for v in ARGS.views.split(",") if v.strip()]
    if "hero" in views:
        render_view(scene, "hero_island_v001.png" if ARGS.quality == "final" else "draft_hero_island_v001.png")
    if "top" in views:
        opt = bpy.data.objects.new("TMP_render_camera_top", camera.data.copy())
        scene.collection.objects.link(opt)
        opt.location = (0.0, 0.0, 28.0)
        opt.rotation_euler = (0, 0, 0)
        opt.data.type = "ORTHO"
        opt.data.ortho_scale = 23.0
        old = scene.camera
        scene.camera = opt
        render_view(scene, "top_island_v001.png")
        scene.camera = old
        bpy.data.objects.remove(opt, do_unlink=True)
    if "components" in views:
        render_component_sheet(ASSET_ROOT, sources)
    print("[DONE]")


if __name__ == "__main__":
    main()
