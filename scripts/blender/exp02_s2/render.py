"""Render review previews from the S2 .blend (Cycles CPU). Usage: blender -b file.blend --python render.py -- <outdir>"""
import sys, bpy
args = sys.argv[sys.argv.index('--') + 1:]
out = args[0]
for sc in bpy.data.scenes:
    bpy.context.window.scene = sc
    sc.render.filepath = f"{out}/{sc.name.split(' ')[0]}.png"
    sc.render.image_settings.file_format = 'PNG'
    bpy.ops.render.render(write_still=True)
    print('RENDERED', sc.name, sc.render.filepath)
