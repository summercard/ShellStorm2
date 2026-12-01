"""Double the radius of the published CRT cable rings, including every morph basis.

Run with the matching Blender mother open:
blender -b <mother> --python-exit-code 7 --python scripts/blender/thicken_crt_cables.py -- <kind> <unmodified-asset-root> <staging-dir>
"""
import json
from pathlib import Path
import struct
import sys

import bpy
from mathutils import Vector, kdtree
import numpy as np


def enlarge_rings(points, sides):
    """Linear transform: leave each ring's center fixed and scale its offsets by two."""
    assert points.ndim == 2 and points.shape[1] == 3 and len(points) % sides == 0
    rings = points.reshape(-1, sides, 3)
    centers = rings.mean(axis=1, keepdims=True)
    grown = centers + (rings - centers) * 2.0
    np.testing.assert_allclose(grown.mean(axis=1), centers[:, 0], atol=2.e-6)
    np.testing.assert_allclose(grown - centers, (rings - centers) * 2.0, atol=2.e-6)
    return grown.reshape(-1, 3)


class Glb:
    def __init__(self, path):
        data = path.read_bytes()
        assert data[:4] == b'glTF'
        size, = struct.unpack_from('<I', data, 12)
        self.doc = json.loads(data[20:20 + size])
        self.buffer = bytearray(data[28 + size:])

    def positions(self, index):
        accessor = self.doc['accessors'][index]
        view = self.doc['bufferViews'][accessor['bufferView']]
        assert accessor['componentType'] == 5126 and accessor['type'] == 'VEC3'
        assert 'sparse' not in accessor and view['buffer'] == 0
        offset = view.get('byteOffset', 0) + accessor.get('byteOffset', 0)
        return np.ndarray((accessor['count'], 3), '<f4', self.buffer, offset, (view.get('byteStride', 12), 4))

    def update(self, index, points):
        self.positions(index)[:] = points
        accessor = self.doc['accessors'][index]
        accessor['min'] = points.min(axis=0).tolist()
        accessor['max'] = points.max(axis=0).tolist()

    def write(self, path):
        text = json.dumps(self.doc, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
        text += b' ' * (-len(text) % 4)
        path.write_bytes(struct.pack('<4sIII4s', b'glTF', 2, 28 + len(text) + len(self.buffer), len(text), b'JSON') + text + struct.pack('<I4s', len(self.buffer), b'BIN\0') + self.buffer)


def build(kind, input_root, out):
    family = 'interferer' if kind.startswith('interferer_') else kind
    path = input_root / family / 'components' / f'enm_{kind}_wake.glb'
    glb = Glb(path)
    assert 'cable_cross_section_scale' not in glb.doc['asset'].get('extras', {}), 'Use the untouched GLB as input'
    scene = bpy.data.scenes[f'WAKE {kind}']
    cable_meshes = {obj.name.split('.')[0]: obj.data for obj in scene.objects if obj.type == 'MESH' and obj.name.startswith('Cable_')}
    count = 0
    for node in glb.doc['nodes']:
        name = node.get('name', '').split('.')[0]
        source = cable_meshes.get(name)
        if source is None or (kind == 'crt_orb' and name == 'Cable_00'):
            continue  # Cable_00 on the orb is its rigid base, not a cable.
        sides = 9 if family == 'interferer' else 10 if kind == 'crt_orb' else 8
        assert len(source.polygons[0].vertices) == sides, name
        base = np.asarray([(v.co.x, v.co.z, -v.co.y) for v in source.vertices], dtype=np.float32)
        tree = kdtree.KDTree(len(base))
        for i, v in enumerate(base):
            tree.insert(Vector(v), i)
        tree.balance()
        mesh = glb.doc['meshes'][node['mesh']]
        prims = mesh['primitives']
        lookup = []
        for prim in prims:
            positions = glb.positions(prim['attributes']['POSITION'])
            nearest = [tree.find(Vector(value)) for value in positions]
            assert max(row[2] for row in nearest) < 1.e-4, (kind, name)
            lookup.append(np.array([row[1] for row in nearest]))
        assert len(set(np.concatenate(lookup))) == len(base), (kind, name, 'incomplete source-to-GLB map')
        grown = enlarge_rings(base, sides)
        for prim, indices in zip(prims, lookup):
            glb.update(prim['attributes']['POSITION'], grown[indices])
        # Morph tracks are linear combinations of these deltas; enlarging every basis
        # with the same linear map preserves changes in radius and all centerline motion.
        n_targets = len(prims[0].get('targets', []))
        assert all(len(prim.get('targets', [])) == n_targets for prim in prims)
        for target in range(n_targets):
            source_delta = np.zeros_like(base)
            for prim, indices in zip(prims, lookup):
                source_delta[indices] = glb.positions(prim['targets'][target]['POSITION'])
            grown_delta = enlarge_rings(source_delta, sides)
            for prim, indices in zip(prims, lookup):
                glb.update(prim['targets'][target]['POSITION'], grown_delta[indices])
        count += 1
    assert count == (2 if family == 'interferer' else 6), (kind, count)
    glb.doc['asset'].setdefault('extras', {})['cable_cross_section_scale'] = 2.0
    glb.write(out / path.name)
    print('CRT_CABLE_OK', kind, 'meshes=', count, 'radius_scale=2.0', flush=True)


if __name__ == '__main__':
    family, original, output = sys.argv[sys.argv.index('--') + 1:]
    for kind in ([f'interferer_{variant}' for variant in 'abc'] if family == 'interferer' else [family]):
        build(kind, Path(original), Path(output))
