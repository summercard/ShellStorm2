"""制作战局通用地砖 R01 C01/C02 的 v007 PBR 面片版。

用途
----
把两块 5m 地砖从「20 个输出网格的压边/拼缝/标识/自发光堆叠」简化为
**单块 5×5 薄盒 + 一张 PBR 贴图组**（albedo / normal / metallic）。

为什么保留 5.056 / 5.081 的厚度而不是零厚度纯面片
--------------------------------------------------
`snap_to_walk_plane_offset_m`（c01 −0.056 / c02 −0.081）是「实例下移自身厚度，
让砖顶面落在行走面 Y=0」的契约。这批砖已经硬摆进 `expedition_*`、
`f00_*_static_layout.tscn` 等 55+ 处静态布局与安全房装配代码里。
改成零厚度就必须逐个改这些场景的 Y 与 metadata，收益只有 10 个三角面。
所以：**厚度原样保留，只把几何换成无细节薄盒**，碰撞与摆位一处不动。

运行
----
    blender --background --factory-startup --python scripts/blender/build_floor_tile_r01_pbr_v007.py
"""

from __future__ import annotations

import json
import os
from pathlib import Path
import sys

import bmesh
import bpy

PROJECT = str(Path(__file__).resolve().parents[2])
TEX_DIR = os.path.join(
    PROJECT,
    "assets", "art", "environments", "tower_zones", "battle",
    "components", "common_components", "floor_tile_5m", "textures",
)
GLB_DIR = os.path.join(
    PROJECT,
    "assets", "art", "environments", "tower_zones", "battle",
    "components", "common_components", "floor_tile_5m",
)
SRC_DIR = os.path.join(
    PROJECT,
    "art_source", "environments", "tower_zones", "battle",
    "source", "common_components", "floor_tile_5m", "v007",
)

ALBEDO = os.path.join(TEX_DIR, "tex_env_battle_floor_tile_5m_r01_albedo.png")
NORMAL = os.path.join(TEX_DIR, "tex_env_battle_floor_tile_5m_r01_normal.png")
# 引擎实际引用的是打包后的 metallic-roughness 图（R=AO@1 / G=roughness / B=metallic）。
# 美术交付的纯灰度金属度图仍留在 textures/ 里作为原件，不参与渲染。
METALLIC_ROUGHNESS = os.path.join(
    TEX_DIR, "tex_env_battle_floor_tile_5m_r01_orm.png"
)

ROUGHNESS_CONSTANT = 0.45

# (slug, asset_id, 厚度 m, 输出网格名)
TILES = [
    ("floor_tile_r01_c01", "ENV-BATTLE-COMMON-FLOOR-TILE-R01-C01", 0.056, "floor_tile_r01_c01_视觉"),
    ("floor_tile_r01_c02", "ENV-BATTLE-COMMON-FLOOR-TILE-R01-C02", 0.081, "floor_tile_r01_c02_视觉"),
]
SIZE_M = 5.0
# 侧面取贴图最外一圈像素的坐标（那圈是深灰边框），避免把整张板面图压成一条边。
SIDE_UV = (0.5, 0.0015)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_upbr_material(name: str) -> bpy.types.Material:
    """一个 Principled BSDF 的 PBR 材质：albedo / normal / metallic。"""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    def image_node(path: str, colorspace: str, loc: tuple[float, float]) -> bpy.types.Node:
        node = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(path, check_existing=True)
        img.name = os.path.basename(path)
        img.colorspace_settings.name = colorspace
        node.image = img
        node.location = loc
        node.label = os.path.basename(path)
        return node

    albedo = image_node(ALBEDO, "sRGB", (-900, 380))
    normal = image_node(NORMAL, "Non-Color", (-900, 60))
    metallic_roughness = image_node(METALLIC_ROUGHNESS, "Non-Color", (-900, -260))

    normal_map = nt.nodes.new("ShaderNodeNormalMap")
    normal_map.location = (-520, 60)
    normal_map.inputs["Strength"].default_value = 1.0
    nt.links.new(normal.outputs["Color"], normal_map.inputs["Color"])
    nt.links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])

    nt.links.new(albedo.outputs["Color"], bsdf.inputs["Base Color"])

    # glTF 的 metallicRoughness 是一张图：G=roughness / B=metallic。
    # 接法必须是「同一张图 → Separate Color → G/B」，导出器才会原样复用这张图
    # 且把 roughnessFactor / metallicFactor 留成 1.0；否则它会把 roughness 常量
    # 和 metallic 图重新烘焙成第三张图，文件名与像素都会变。
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    sep.location = (-520, -260)
    sep.mode = "RGB"
    nt.links.new(metallic_roughness.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])

    # 地板是封闭薄盒，正面朝外即可；关掉双面渲染，否则 glTF 写 doubleSided=true，
    # Godot 侧 cull_mode 变 DISABLED，背面多跑一遍光照。
    mat.use_backface_culling = True
    return mat


def build_tile(slug: str, asset_id: str, thickness: float, mesh_name: str,
               material: bpy.types.Material) -> bpy.types.Object:
    half = SIZE_M * 0.5
    mesh = bpy.data.meshes.new(mesh_name)
    bm = bmesh.new()
    coords = [
        (-half, -half, 0.0), (half, -half, 0.0), (half, half, 0.0), (-half, half, 0.0),
        (-half, -half, thickness), (half, -half, thickness),
        (half, half, thickness), (-half, half, thickness),
    ]
    verts = [bm.verts.new(c) for c in coords]
    bm.verts.ensure_lookup_table()
    quads = [
        (4, 5, 6, 7),  # top
        (0, 3, 2, 1),  # bottom
        (0, 1, 5, 4),  # -Y
        (1, 2, 6, 5),  # +X
        (2, 3, 7, 6),  # +Y
        (3, 0, 4, 7),  # -X
    ]
    faces = [bm.faces.new([verts[i] for i in q]) for q in quads]
    bmesh.ops.recalc_face_normals(bm, faces=faces)

    uv_layer = bm.loops.layers.uv.new("UVMap")
    for face_index, face in enumerate(faces):
        flat = face_index in (0, 1)  # 顶面 / 底面按整张图铺满
        for loop in face.loops:
            if flat:
                x, y, _z = loop.vert.co
                loop[uv_layer].uv = ((x + half) / SIZE_M, (y + half) / SIZE_M)
            else:
                loop[uv_layer].uv = SIDE_UV

    bm.to_mesh(mesh)
    bm.free()
    mesh.shade_flat()
    mesh.uv_layers[0].name = "UVMap"
    mesh.materials.append(material)

    obj = bpy.data.objects.new(mesh_name, mesh)
    obj["component_slug"] = slug
    obj["asset_id"] = asset_id
    obj["origin_contract"] = "bottom_center"
    obj["dimensions_m"] = [SIZE_M, SIZE_M, thickness]
    obj["pbr_texture_set"] = "env_battle_floor_tile_r01"
    bpy.context.scene.collection.objects.link(obj)
    return obj


def export_glb(obj: bpy.types.Object, filepath: str) -> None:
    for other in bpy.context.scene.collection.objects:
        other.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_tangents=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_extras=True,
        export_unused_images=False,
        export_unused_textures=False,
    )
    obj.select_set(False)


def main() -> None:
    sys.path.insert(0, str(Path(PROJECT) / "tools" / "asset_pipeline"))
    from link_glb_textures_to_files import externalize

    os.makedirs(SRC_DIR, exist_ok=True)
    clear_scene()
    material = make_upbr_material("floor_tile_r01_pbr")

    report = []
    for slug, asset_id, thickness, mesh_name in TILES:
        obj = build_tile(slug, asset_id, thickness, mesh_name, material)
        glb = os.path.join(GLB_DIR, f"{slug}_visual_top3d.glb")
        export_glb(obj, glb)
        externalize(Path(glb), "textures")
        report.append({
            "asset_id": asset_id,
            "slug": slug,
            "thickness_m": thickness,
            "glb": glb,
            "glb_bytes": os.path.getsize(glb),
            "triangles": 12,
            "vertices": 12,
        })

    bpy.ops.file.pack_all()
    blend = os.path.join(SRC_DIR, "floor_tile_r01_pbr_source_v007_packed.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    report_blob = {"blend": blend, "items": report, "roughness": ROUGHNESS_CONSTANT}
    print("BUILD_REPORT " + json.dumps(report_blob, ensure_ascii=False))


if __name__ == "__main__":
    main()
