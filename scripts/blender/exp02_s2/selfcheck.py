"""Independent reopen self-check of the S2 blend (no project deps)."""
import sys, bpy, hashlib
args = sys.argv[sys.argv.index('--') + 1:]
out = args[0]
D = bpy.data
scenes = [s.name for s in D.scenes]
img = D.images.get('albedo.png')
packed = bool(img and img.packed_file)
size = tuple(img.size) if img else None
meshes = [o for o in D.objects if o.type == 'MESH']
tris = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in meshes)
bad_uv = 0; no_uv = 0; maxv = 0
for o in meshes:
    me = o.data
    if 'AtlasUV' not in [l.name for l in me.uv_layers]:
        no_uv += 1; continue
    uv = me.uv_layers['AtlasUV'].data
    for d in uv:
        for c in d.uv:
            if c < -1e-4 or c > 1.0001: bad_uv += 1
            maxv = max(maxv, c)
mats = sorted(m.name for m in D.materials)
missing_libs = [l.filepath for l in D.libraries]
empty = [o.name for o in meshes if len(o.data.polygons) == 0]
res = {
 'scenes': scenes, 'objects': len(D.objects), 'meshes': len(meshes), 'tris': tris,
 'albedo_packed': packed, 'albedo_size': size, 'uv_layer_missing': no_uv, 'uv_out_of_range': bad_uv, 'uv_max': round(maxv, 4),
 'materials': len(mats), 'missing_libraries': missing_libs, 'empty_meshes': empty,
 'collections': sorted(c.name for c in D.collections),
 'room_objects_by_collection': {c.name: len(c.objects) for c in D.collections},
}
print('SELFCHECK ' + repr(res))
