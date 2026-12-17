import sys, bpy, json
from mathutils import Vector
args = []
D = bpy.data
out = {}
room = [s for s in D.scenes if s.name.startswith('01')][0]
objs = [o for o in room.objects if o.type == 'MESH']
slugs = {}
for o in objs:
    s = o.get('slug', o.name)
    slugs[s] = slugs.get(s, 0) + 1
out['room_mesh_count'] = len(objs)
out['room_by_slug'] = slugs
# door leaf geometry: world bbox
for o in objs:
    if o.get('no') == '05':
        xs = [(o.matrix_world @ Vector(c)).x for c in o.bound_box]
        ys = [(o.matrix_world @ Vector(c)).y for c in o.bound_box]
        zs = [(o.matrix_world @ Vector(c)).z for c in o.bound_box]
        out['door_leaf_world_bbox'] = [[round(min(xs),2),round(max(xs),2)],[round(min(ys),2),round(max(ys),2)],[round(min(zs),2),round(max(zs),2)]]
        out['door_leaf_loc'] = [round(v,2) for v in o.location]
# wall extents
zs = []
for o in objs:
    if o.get('no') in ('02','03','04'):
        zs += [(o.matrix_world @ Vector(c)).z for c in o.bound_box]
out['wall_height_m'] = round(max(zs)-min(zs), 2) if zs else None
# floor bbox
fx=[]; fy=[]
for o in objs:
    if o.get('no')=='01':
        fx += [(o.matrix_world @ Vector(c)).x for c in o.bound_box]
        fy += [(o.matrix_world @ Vector(c)).y for c in o.bound_box]
out['floor_extent'] = [round(min(fx),2),round(max(fx),2),round(min(fy),2),round(max(fy),2)]
print('AUDIT ' + json.dumps(out, ensure_ascii=False))
