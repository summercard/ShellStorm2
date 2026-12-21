"""Render review images from the saved S1 whitebox using its own cameras."""
from pathlib import Path

import bpy

SRC = Path(__file__).resolve().parents[2] / "art_source/design/whitebox/tower_zones/expedition_02/v001"
BLEND = SRC / "blender" / "远征关卡02_破旧医院_S1_白盒_v001.blend"
bpy.ops.wm.open_mainfile(filepath=str(BLEND))
for scene in bpy.data.scenes:
    if scene.get("stage", "") == "S1_whitebox":
        floor_no = int(scene.get("floor_number", 0))
        if floor_no not in (1, 2, 3):
            continue
        tag = f"floor{floor_no}"
    elif "剖面" in scene.name:
        tag = "section"
    else:
        continue
    bpy.context.window.scene = scene
    if scene.get("stage", "") == "S1_whitebox":
        scene.camera = next(obj for obj in scene.objects if obj.type == "CAMERA" and "Cam_Top" in obj.name)
        scene.render.resolution_x = 2000
        scene.render.resolution_y = 2000
        for obj in scene.objects:
            if obj.type == "LIGHT":
                obj.data.use_shadow = False
                obj.data.energy = 3.0
        scene.render.filepath = str(SRC / "renders" / f"{tag}_top.png")
    else:
        scene.camera = next(obj for obj in scene.objects if obj.type == "CAMERA")
        scene.render.filepath = str(SRC / "renders" / "section_wall_door.png")
    bpy.ops.render.render(write_still=True)
    print("EXPEDITION02_S1_RENDERED", scene.name, scene.render.filepath)
