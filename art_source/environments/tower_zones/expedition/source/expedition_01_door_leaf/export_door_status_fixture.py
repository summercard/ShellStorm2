"""Build the double-sided Expedition 01 interlock signal housing and lenses."""

import math
import os
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path.cwd()
SOURCE = Path(__file__).resolve().parent
GLB = ROOT / (
    "assets/art/environments/tower_zones/expedition/components/"
    "expedition_01_door_leaf/door_status_fixture_visual_top3d.glb"
)
PALETTE = next((ROOT / "assets/art/shared/palette").glob("设施*.png"))
LENS_ANGLE = math.radians(30)


def material(name, metal, roughness, row, col=10, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = roughness
    uv = mat.node_tree.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "PaletteUV"
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(PALETTE), check_existing=True)
    tex.interpolation = "Closest"
    mat.node_tree.links.new(uv.outputs["UV"], tex.inputs["Vector"])
    mat.node_tree.links.new(tex.outputs["Color"], shader.inputs["Base Color"])
    if emission:
        mat.node_tree.links.new(tex.outputs["Color"], shader.inputs["Emission Color"])
        shader.inputs["Emission Strength"].default_value = emission
    mat["palette_center"] = ((col - 0.5) / 10, 1 - (row - 0.5) / 10)
    return mat


def finalize(obj, name, mat, bevel):
    obj.name = name
    obj.data.materials.append(mat)
    if bevel:
        mod = obj.modifiers.new("Machined edges", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    uv = obj.data.uv_layers.active
    uv.name = "PaletteUV"
    uv.active_render = True
    center = Vector(mat["palette_center"])
    for face in obj.data.polygons:
        # Planar UV islands stay inside the same palette cell on every face.
        normal_axis = max(range(3), key=lambda i: abs(face.normal[i]))
        axes = [i for i in range(3) if i != normal_axis]
        values = [
            Vector(tuple(obj.data.vertices[obj.data.loops[i].vertex_index].co[a] for a in axes))
            for i in face.loop_indices
        ]
        mean = sum(values, Vector((0, 0))) / len(values)
        radius = max((v - mean).length for v in values)
        for loop, v in zip(face.loop_indices, values):
            uv.data[loop].uv = center + (v - mean) * (0.022 / radius)
    return obj


def block(name, size, local, mat, bevel, tilt=0.0):
    x, y, z = local
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, -z, y))
    obj = bpy.context.object
    obj.dimensions = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.rotation_euler.x = tilt
    return finalize(obj, name, mat, bevel)


def fastener(name, x, y, z, mat, sides, radius, depth):
    direction = 1 if z > 0 else -1
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=sides, radius=radius, depth=depth, location=(x, -z, y),
        rotation=(direction * (math.pi / 2 - LENS_ANGLE), 0, 0),
    )
    return finalize(bpy.context.object, name, mat, 0.0025)


def join_at_origin(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    bpy.context.scene.cursor.location = (0, 0, 0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    obj.name = name
    obj.data.name = name + "Mesh"
    return obj


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cast = material("01_精工金属_灯壳", 0.38, 0.43, 5)
    edge = material("02_细腻哑光_倒角边框", 0.22, 0.43, 7)
    recess = material("03_清漆反光_灯槽", 0.05, 0.60, 2)
    hardware = material("紧固件_冷灰", 0.35, 0.35, 8)
    lens = material("04_柔和自发光_扩散灯罩", 0.0, 0.26, 4, 9, 3.4)
    shell = [
        block("Cast alloy housing", (1.66, 0.252, 0.38), (0, 0, 0), cast, 0.025),
        block("Upper guard", (1.43, 0.046, 0.33), (0, 0.108, 0), edge, 0.011),
    ]
    lit = []
    for side in (-1, 1):
        prefix = "Front" if side > 0 else "Rear"
        tilt = -side * LENS_ANGLE
        shell.extend([
            block(prefix + " bezel", (1.46, 0.208, 0.061), (0, 0, side * 0.197), edge, 0.022, tilt),
            block(prefix + " inset gasket", (1.29, 0.164, 0.046), (0, 0, side * 0.224), recess, 0.014, tilt),
        ])
        for x, width in [(-0.464, 0.324), (0.0, 0.519), (0.464, 0.324)]:
            # Raised protective rim around each frosted optical insert.
            shell.append(block(prefix + " lens retaining rim", (width + 0.021, 0.151, 0.039),
                               (x, -0.001, side * 0.242), cast, 0.010, tilt))
            lit.append(block(prefix + " chamfered diffuser", (width - 0.019, 0.116, 0.042),
                             (x, 0.003, side * 0.259), lens, 0.012, tilt))
        for x in (-0.733, 0.733):
            shell.append(block(prefix + " end cap", (0.151, 0.195, 0.073),
                               (x, -0.003, side * 0.194), cast, 0.018, tilt))
            shell.append(fastener(prefix + " pilot collar", x, 0.038, side * 0.244,
                                  recess, 12, 0.039, 0.027))
            lit.append(fastener(prefix + " pilot lens", x, 0.038, side * 0.261,
                               lens, 12, 0.025, 0.021))
            shell.append(fastener(prefix + " hex bolt", x, -0.052, side * 0.235,
                                  hardware, 6, 0.027, 0.018))
    join_at_origin(shell, "Housing")
    join_at_origin(lit, "Lenses")
    palette = bpy.data.images.load(str(PALETTE), check_existing=True)
    palette.filepath = "//" + Path(os.path.relpath(PALETTE, SOURCE)).as_posix()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "door_status_fixture_source_v001.blend"), relative_remap=False)
    bpy.ops.export_scene.gltf(
        filepath=str(GLB), export_format="GLB", export_image_format="NONE",
        export_yup=True, export_animations=False,
    )


if __name__ == "__main__":
    main()
