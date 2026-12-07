"""Build the editable pea fate kit and export separated Godot visuals in metres."""
import math
import sys
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[4]
SOURCE = Path(__file__).resolve().parent
OUTPUT = ROOT / "assets/art/weapons/weapon_3d/components/pea_fate"
OUTPUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, metallic=0.0, emission=0.0):
    value = bpy.data.materials.new(name)
    value.diffuse_color = (*color, 1.0)
    value.use_nodes = True
    shader = value.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = 0.37
    shader.inputs["Emission Color"].default_value = (*color, 1.0)
    shader.inputs["Emission Strength"].default_value = emission
    return value


shell = material("Pearlescent blue-grey alloy", (0.12, 0.22, 0.28), 0.6)
dark = material("Graphite couplings", (0.032, 0.043, 0.05), 0.3)
rim = material("Light mint enamel", (0.25, 0.57, 0.46), 0.25)
mint = material("Wing mint emitter", (0.12, 0.65, 0.39), emission=2.4)
amber = material("Scatter amber emitter", (0.95, 0.24, 0.035), emission=2.8)
ice = material("Focus ice emitter", (0.07, 0.44, 0.9), emission=2.2)
parts = []


def model(name):
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)
    parts.append(collection)
    return collection


def place(collection, name, point, size, paint, shape="box", axial=False):
    # Author in Godot X/Y/Z with Y up and -Z forward.
    x, y, z = point
    at = (x, -z, y)
    if shape == "box":
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=at)
    elif shape == "disc":
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.5, depth=1.0, location=at)
    else:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.5, location=at)
    obj = bpy.context.object
    obj.name = name
    if axial:
        obj.rotation_euler.x = math.pi * 0.5
    a, b, c = size
    obj.scale = (a, b, c) if axial else (a, c, b)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(paint)
    if shape == "box":
        bevel = obj.modifiers.new("Edge break", "BEVEL")
        bevel.width = min(size) * 0.19
        bevel.segments = 2
    for original in list(obj.users_collection):
        original.objects.unlink(obj)
    collection.objects.link(obj)
    return obj


pod = model("cluster_pod")
place(pod, "Clamshell", (0, 0.035, 0), (.235, .11, .23), shell, "disc")
place(pod, "Primer", (0, .102, 0), (.10, .035, .10), amber, "disc")
for x in (-.10, .10):
    place(pod, "Foot", (x, .012, 0), (.060, .034, .15), dark)

wing = model("wing_drone")
place(wing, "Center body", (0, 0, 0), (.25, .14, .30), shell, "gem")
place(wing, "Crest", (0, .06, 0), (.17, .05, .18), rim, "gem")
for x in (-.13, .13):
    place(wing, "Wing", (x, -.006, .047), (.22, .036, .145), rim)
    place(wing, "Thruster", (x * 1.48, -.02, .05), (.11, .063, .166), dark)
    place(wing, "Wingtip", (x * 1.66, .015, .045), (.043, .021, .115), mint)
    place(wing, "Emitter", (x * .62, -.01, -.135), (.052, .052, .16), mint, "disc", axial=True)

turret = model("field_turret")
place(turret, "Base", (0, .065, 0), (.44, .13, .44), dark, "disc")
place(turret, "Servo", (0, .16, 0), (.23, .13, .23), rim, "disc")
place(turret, "Receiver", (0, .26, -.02), (.29, .18, .31), shell)
for x in (-.085, .085):
    place(turret, "Traverse rail", (x, .25, -.18), (.06, .078, .23), dark)
place(turret, "Breech", (0, .271, -.265), (.10, .1, .18), ice, "disc", axial=True)

twin = model("focus_twin")
place(twin, "Twin saddle", (0, 0, .013), (.31, .12, .17), shell)
for x in (-.126, .126):
    place(twin, "Focusing sleeve", (x, 0, -.065), (.081, .08, .20), dark, "disc", axial=True)
    place(twin, "Emitter edge", (x, 0, -.17), (.080, .08, .028), ice, "disc", axial=True)

rotary = model("focus_rotary")
place(rotary, "Rotor collar", (0, 0, .05), (.30, .30, .10), shell, "disc", axial=True)
for index in range(6):
    angle = math.tau * index / 6
    x, y = .119 * math.cos(angle), .119 * math.sin(angle)
    place(rotary, "Rotary emitter", (x, y, -.069), (.060, .060, .24), dark, "disc", axial=True)
    place(rotary, "Tip light", (x, y, -.194), (.067, .067, .030), mint, "disc", axial=True)

rail = model("focus_rail")
place(rail, "Rail housing", (0, 0, .02), (.136, .105, .32), shell)
for x in (-.066, .066):
    place(rail, "Electrode", (x, 0, -.11), (.035, .068, .30), dark)
    place(rail, "Rail light", (x, .044, -.11), (.018, .020, .28), ice)
place(rail, "Capacitor", (0, .068, .068), (.065, .04, .125), ice)

flare = model("scatter_flare")
place(flare, "Coupling", (0, 0, .026), (.24, .18, .105), dark, "disc", axial=True)
for side in (-1, 1):
    petal = place(flare, "Flared petal", (.126 * side, 0, -.066), (.093, .135, .182), shell)
    petal.rotation_euler.z = -.22 * side
    place(flare, "Amber tip", (.149 * side, 0, -.155), (.055, .083, .025), amber)
place(flare, "Top bridge", (0, .070, -.015), (.19, .045, .105), rim)
place(flare, "Outlet", (0, 0, -.087), (.112, .098, .030), dark, "disc", axial=True)

sight = model("focus_sight")
place(sight, "Dovetail", (0, 0, 0), (.145, .048, .17), dark)
for x in (-.052, .052):
    place(sight, "Sight guard", (x, .047, -.049), (.047, .101, .14), shell)
place(sight, "Focal lens", (0, .052, -.091), (.058, .057, .041), ice, "disc", axial=True)

feed = model("standby_feed")
for x in (-.091, .091):
    place(feed, "Cassette", (x, -.092, .014), (.113, .197, .153), shell)
    place(feed, "Magazine shoe", (x, -.188, .015), (.131, .041, .172), dark)
    for y in (-.050, -.094, -.138):
        place(feed, "Status window", (x, y, -.065), (.052, .021, .016), mint)
place(feed, "Link bridge", (0, -.025, .020), (.245, .081, .17), rim)

# Selected exports preserve the bytes and import cache of earlier modules.
selected = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else set()
if selected - {collection.name for collection in parts}:
    raise ValueError(f"Unknown pea-fate modules: {sorted(selected)}")
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "pea_fate_modules.blend"))
for collection in parts:
    if selected and collection.name not in selected:
        continue
    bpy.ops.object.select_all(action="DESELECT")
    for obj in collection.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUTPUT / f"{collection.name}.glb"), use_selection=True,
        export_format="GLB", export_apply=True,
    )
