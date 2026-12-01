"""Bake a CRT mother's visibility and rigid-body death tracks into a visual-only GLB.

blender -b <mother.blend> --python-exit-code 7 --python scripts/blender/export_crt_death.py -- <kind> <staging-dir>
The mother is read-only. Use an existing project-external staging directory.
"""
from pathlib import Path
import json
import struct
import sys

import bpy
from mathutils import Matrix, Vector

CLIPS = {
    'crt_lasher': (133, 138, 169, 39),
    'crt_shooter': (133, 138, 169, 39),
    'crt_orb': (201, 211, 244, 18),
}
HIDDEN = Vector((0.0001,) * 3)


def flat_material(name, color, roughness, metal=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    bsdf = material.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (*color, 1.0)
    bsdf.inputs['Roughness'].default_value = roughness
    bsdf.inputs['Metallic'].default_value = metal
    return material


def name_clip(path, name):
    raw = path.read_bytes()
    size = struct.unpack_from('<I', raw, 12)[0]
    gltf = json.loads(raw[20:20 + size])
    # Scene export emits one sampled animation per object; combine the nonoverlapping tracks.
    clip = {'name': name, 'samplers': [], 'channels': []}
    used = set()
    for animation in gltf['animations']:
        offset = len(clip['samplers'])
        clip['samplers'].extend(animation['samplers'])
        for channel in animation['channels']:
            target = channel['target']
            track = (target['node'], target['path'])
            assert track not in used, track
            used.add(track)
            clip['channels'].append({**channel, 'sampler': channel['sampler'] + offset})
    gltf['animations'] = [clip]
    accessors = gltf['accessors']
    assert any(accessors[k['input']]['max'][0] > 1.0 for k in clip['samplers'])
    text = json.dumps(gltf, ensure_ascii=False, separators=(',', ':')).encode()
    text += b' ' * (-len(text) % 4)
    bin_chunk = raw[20 + size:]
    path.write_bytes(struct.pack('<4sIII4s', b'glTF', 2, 20 + len(text) + len(bin_chunk), len(text), b'JSON') + text + bin_chunk)


def main(kind, out):
    start, cut, end, expected = CLIPS[kind]
    assert out.is_dir(), out
    source = next(s for s in bpy.data.scenes if not s.name.startswith('WAKE '))
    window = bpy.context.window
    window.scene = source
    source.frame_set(start)
    bpy.context.view_layer.update()
    actors = {}
    counts = {'Body': 0, 'Fragment': 0, 'Spark': 0}
    for obj in source.objects:
        if obj.type != 'MESH':
            continue
        if obj.name.startswith(('碎片_', '碎块_')):
            part = 'Fragment'
        elif obj.name.startswith('熄屏_碎火_'):
            part = 'Spark'
        elif obj.name.startswith(('CRT_', '线足_', '粗触手_', '球形底壳_')) and not obj.hide_render:
            part = 'Body'
        else:
            continue
        counts[part] += 1
        actors[obj.name] = (obj, part, counts[part])
    assert counts['Fragment'] == expected and counts['Body'] > 5, counts

    targets = {}
    samples = {name: [] for name in actors}
    stage = bpy.data.scenes.new('CRT_Death_Export')
    stage.render.fps = 24
    stage.frame_start = 0
    stage.frame_end = end - start
    black = flat_material('CRT_Disconnected_Glass', (0.019, 0.022, 0.025), 0.3, 0.18)
    led = flat_material('CRT_Unlit_Indicator', (0.039, 0.033, 0.028), 0.52)
    # Match the 180-degree source-to-runtime yaw used by the wake export.
    turn = Matrix.Diagonal((-1.0, -1.0, 1.0, 1.0))
    for frame in range(start, end + 1):
        source.frame_set(frame)
        bpy.context.view_layer.update()
        depsgraph = bpy.context.evaluated_depsgraph_get()
        for name, (obj, part, index) in actors.items():
            evaluated = obj.evaluated_get(depsgraph)
            visible = not evaluated.hide_render
            if part == 'Body':
                visible = visible and frame < cut
            else:
                visible = visible and frame >= cut
            position, rotation, scale = (turn @ evaluated.matrix_world).decompose()
            track = samples[name]
            if track and track[-1][1].dot(rotation) < 0.0:
                rotation.negate()
            track.append((position, rotation, scale if visible else HIDDEN.copy()))
            if name in targets or not visible:
                continue
            mesh = bpy.data.meshes.new_from_object(evaluated, preserve_all_data_layers=True, depsgraph=depsgraph)
            if part == 'Body' and ('弧屏' in name or '状态灯' in name):
                mesh.materials.clear()
                mesh.materials.append(black if '弧屏' in name else led)
            node_name = f'{part}_{index:02}'
            node = bpy.data.objects.new(node_name, mesh)
            stage.collection.objects.link(node)
            targets[name] = node

    assert sum(node.name.startswith('Fragment_') for node in targets.values()) == expected
    window.scene = stage
    for name, node in targets.items():
        node.rotation_mode = 'QUATERNION'
        for time, (location, rotation, scale) in enumerate(samples[name]):
            node.location, node.rotation_quaternion, node.scale = location, rotation, scale
            for prop in ('location', 'rotation_quaternion', 'scale'):
                node.keyframe_insert(data_path=prop, frame=time)
        for curve in node.animation_data.action.fcurves:
            for key in curve.keyframe_points:
                key.interpolation = 'LINEAR'
    stage.frame_set(0)
    path = out / f'enm_{kind}_death.glb'
    result = bpy.ops.export_scene.gltf(
        filepath=str(path), export_format='GLB', export_animation_mode='SCENE',
        export_frame_range=True, export_force_sampling=True, use_active_scene=True,
        export_cameras=False, export_lights=False,
    )
    assert result == {'FINISHED'}, result
    name_clip(path, 'crt_death')
    print(f'CRT_DEATH_EXPORT {kind} duration={(end-start)/24:.3f} counts={counts} bytes={path.stat().st_size}', flush=True)


if __name__ == '__main__':
    kind, out = sys.argv[sys.argv.index('--') + 1:]
    main(kind, Path(out))
