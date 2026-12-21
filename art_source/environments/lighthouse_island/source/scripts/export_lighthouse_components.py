"""Export each reusable library mesh as a single-object baked-transform GLB, with no embedded image."""

import json
import sys
from pathlib import Path

import bpy


ROOT = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
OUT = ROOT / "exports/output"
OUT.mkdir(parents=True, exist_ok=True)
library = bpy.data.collections["02_ASSET_LIBRARY"]
library.hide_viewport = False
library.hide_render = False
objects = sorted([obj for obj in library.all_objects if obj.type == "MESH"], key=lambda o: o.name)
summary = []
for obj in objects:
    bpy.ops.object.select_all(action="DESELECT")
    obj.hide_set(False)
    obj.hide_viewport = False
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    target = OUT / f"{obj.name}.glb"
    bpy.ops.export_scene.gltf(filepath=str(target), export_format="GLB", use_selection=True, export_apply=True,
                              export_texcoords=True, export_normals=True, export_tangents=False,
                              export_materials="EXPORT", export_image_format="NONE", export_animations=False,
                              export_cameras=False, export_lights=False, export_extras=True, export_yup=True)
    if not target.exists() or target.stat().st_size < 3000:
        raise RuntimeError(f"GLB export failed: {obj.name}")
    summary.append({"object": obj.name, "file": target.name, "bytes": target.stat().st_size})
    print("[GLB]", obj.name, target.stat().st_size)
report = ROOT / "exports/export_manifest.json"
report.write_text(json.dumps({"asset_family": "lighthouse_island", "version": "v001", "format": "glTF 2.0 binary",
                              "embedded_images": 0, "external_atlas": "../textures/lighthouse_atlas.png",
                              "exports": summary}, indent=2), encoding="utf-8")
print("[GLB_DONE]", len(summary), report)
