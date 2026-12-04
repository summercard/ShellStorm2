"""Cut the actual v004 tower wall mesh to author the 97F 5 m damage-state family.

Run in Blender 5.2: --background --python-exit-code 2 --python this_file -- <staging-dir>.
Sources and reloadable optimized Blends are written beside this script; GLBs and
manifests are staged for inspection, not installed into the running Godot project.
"""
from __future__ import annotations

import hashlib
import json
import math
import os
import sys
from collections import Counter
from pathlib import Path

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

SRC = Path(__file__).resolve().parent
ROOT = SRC.parents[4]
TOWER = ROOT / "assets/art/environments/tower_descent_3d"
PALETTE = ROOT / "assets/art/shared/palette/设施低亮多巴胺色盘_10x10_512.png"
BASE_ID = "ENV-TOWER-WALL-SOLID-5M"
ROLES = ("01_精工金属_紫色骨架", "02_细腻哑光_青绿大面", "03_清漆反光_紫粉点缀")
EPS = 1e-7
AREA = 2e-9
# Centers and radii are X/Z in the real parent mesh, at actor and wall-panel height.
# Radial teeth preserve a visible peeled edge without creating a room-sized opening.
STATES = {
    "peeled": ("浅剥落", (1.13, 1.61), (0.92, 0.76), -0.24, -0.073, 0.91, 0.027,
               (0.90, 1.00, 0.72, 1.08, 1.00, 0.72, 1.01, 0.81, 1.00, 0.87, 0.72, 1.00, 0.78, 1.04, 0.98, 0.85)),
    "breached": ("局部破口", (0.22, 2.16), (1.55, 1.38), 0.13, 0.021, 0.84, 0.035,
                 (0.96, 0.74, 1.06, 0.85, 1.08, 0.79, 0.96, 1.00, 0.88, 0.71, 1.02, 0.91, 0.76, 1.03, 0.82, 1.00)),
    "ruptured": ("深断裂", (-0.20, 2.66), (1.36, 2.12), 0.47, 0.088, 0.81, 0.054,
                 (0.88, 1.11, 0.76, 1.02, 1.00, 0.69, 1.04, 0.90, 1.00, 0.76, 1.05, 0.89, 1.07, 0.74, 1.11, 0.85)),
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def signature(vertices):
    return tuple(tuple(round(v, 5) for v in co) for co in vertices)


def triangle_area(vs):
    return (vs[1] - vs[0]).cross(vs[2] - vs[0]).length * 0.5


def polygon_area(poly):
    return sum(triangle_area([poly[0][0], a[0], b[0]]) for a, b in zip(poly[1:], poly[2:]))


def output_objects():
    return tuple(o for c in bpy.context.scene.collection.children if c.name.startswith("02_游戏输出")
                 for o in c.objects if o.type == "MESH")


def corners(poly):
    for i in range(1, len(poly) - 1):
        tri = (poly[0], poly[i], poly[i + 1])
        if triangle_area([v[0] for v in tri]) > AREA:
            yield tri


def make_outline(center, radii, shear, teeth):
    outline = []
    for i, r in enumerate(teeth):
        t = (i + 0.38) * math.tau / len(teeth)
        up = radii[1] * r * math.sin(t)
        outline.append(Vector((center[0] + radii[0] * r * math.cos(t) + shear * up, center[1] + up)))
    assert max(abs(p.x) for p in outline) < 2.25 and min(p.y for p in outline) > 0.31
    return outline


def polytri_2d(points):
    ring = [Vector((p.x, p.y, 0.0)) for p in points]
    triangles = [tuple(points[i] for i in tri) for tri in tessellate_polygon([ring])]
    assert len(triangles) == len(points) - 2, "fracture outline failed to tessellate"
    return triangles


def tri_planes(points):
    a, b, c = points
    if (b - a).cross(c - a) < 0.0:
        points = (a, c, b)
    planes = []
    for a, b in zip(points, (*points[1:], points[0])):
        d = (b-a).normalized()
        normal = Vector((-d.y, 0.0, d.x))
        planes.append((normal, normal.dot(Vector((a.x, 0.0, a.y)))))
    return planes


def split(poly, axis, offset):
    distances = [axis.dot(v[0]) - offset for v in poly]
    if min(distances) >= -EPS:
        return poly, []
    if max(distances) <= EPS:
        return [], poly
    inside, outside = [], []
    for a, b, da, db in zip(poly, (*poly[1:], poly[0]), distances, (*distances[1:], distances[0])):
        if da >= -EPS:
            inside.append(a)
        if da <= EPS:
            outside.append(a)
        if (da > EPS and db < -EPS) or (da < -EPS and db > EPS):
            t = da / (da - db)
            v = (a[0].lerp(b[0], t), a[1].lerp(b[1], t).normalized())
            inside.append(v)
            outside.append(v)
    return inside, outside


def subtract(poly, planes):
    inside, remainder = list(poly), []
    for direction, cutoff in planes:
        inside, tail = split(inside, direction, cutoff)
        if len(inside) < 3 or polygon_area(inside) <= AREA:
            return [poly], False
        if len(tail) >= 3 and polygon_area(tail) > AREA:
            remainder.append(tail)
    return remainder, True


def vertex_bits(vertices):
    return tuple(tuple(round(v, 6) for v in co) for co in vertices)


def retile_uv(cell):
    u, v = [(c + 0.5) * 0.10 for c in cell]
    return ((u - 0.025, v - 0.023), (u + 0.027, v - 0.022), (u - 0.001, v + 0.027))


def source_uv(uvs):
    cell = tuple(min(9, max(0, math.floor(10 * sum(v[i] for v in uvs) / len(uvs)))) for i in range(2))
    # Only the retired amber lamp housing/paint is neutralized; other parent
    # surfaces keep their original swatch. Preserve valid islands verbatim.
    if cell == (7, 6):
        return (9, 7), False
    area = abs((uvs[1] - uvs[0]).cross(uvs[2] - uvs[0])) * 0.5
    safe = all(0.010001 <= uv[i] - cell[i] * 0.1 <= 0.089999 for uv in uvs for i in range(2))
    return cell, safe and area >= 1.0e-7


def attach_face(records, coords, role, swatch):
    norm = (coords[1]-coords[0]).cross(coords[2]-coords[0])
    if norm.length > 2*AREA:
        records.append((tuple(coords), (norm.normalized(),)*3, role, retile_uv(swatch)))


def source_records(mesh, outline, depth):
    assert mesh.uv_layers.active.name == "PaletteUV"
    uv = mesh.uv_layers["PaletteUV"].data
    verts = [v.co.copy() for v in mesh.vertices]
    projected = polytri_2d(outline)
    prisms = [tri_planes(t) + [(Vector((0, -1, 0)), -depth)] for t in projected]
    xmin, xmax = min(p.x for p in outline), max(p.x for p in outline)
    zmin, zmax = min(p.y for p in outline), max(p.y for p in outline)
    records, protected, counters = [], [], Counter()
    solid_faces = []
    for face in mesh.polygons:
        role = face.material_index
        coords = tuple(verts[j] for j in face.vertices)
        assert len(coords) == 3
        if mesh.materials[role].name not in ROLES:
            assert mesh.materials[role].name.startswith("04_")
            counters["amber_lens_triangles_removed"] += 1
            continue
        solid_faces.append(tuple(face.vertices))
        swatch, safe = source_uv(tuple(uv[j].uv.copy() for j in face.loop_indices))
        role = ROLES.index(mesh.materials[role].name)
        original_uv = tuple(tuple(uv[j].uv) for j in face.loop_indices) if safe else retile_uv(swatch)
        normals = tuple(mesh.corner_normals[i].vector.copy() for i in face.loop_indices)
        if triangle_area(coords) <= AREA:
            counters["degenerate_parent_triangles_removed"] += 1
            continue
        rec = (coords, normals, role, original_uv)
        if (min(p.x for p in coords) > xmax or max(p.x for p in coords) < xmin or
            min(p.z for p in coords) > zmax or max(p.z for p in coords) < zmin or
            min(p.y for p in coords) > depth + EPS):
            records.append(rec)
            protected.append(signature(coords))
            counters["protected_parent_triangles"] += 1
            continue
        poly = tuple(zip(coords, normals))
        pieces = [poly]
        opened = False
        for prism in prisms:
            fragments = []
            for piece in pieces:
                keep, removed = subtract(piece, prism)
                opened |= removed
                fragments.extend(keep)
            pieces = fragments
            if not pieces:
                break
        if opened:
            counters["parent_triangles_cut"] += 1
            for piece in pieces:
                for tri in corners(piece):
                    co, ns = zip(*tri)
                    records.append((co, ns, role, retile_uv(swatch)))
                    counters["retained_fragments"] += 1
        else:
            records.append(rec)
            counters["unchanged_near_cut_triangles"] += 1
    # Broad damage is allowed to consume more front panels, but must still be a
    # local cut into the parent, not a replacement shell. check_geometry() then
    # verifies each distinct protected face plus the full join and rear envelope.
    assert counters["parent_triangles_cut"] >= 6, counters
    assert len(protected) > len(solid_faces) * 0.5, counters
    return records, counters, protected, BVHTree.FromPolygons(verts, solid_faces, all_triangles=True)


def cross2(a, b):
    return a.x*b.y - a.y*b.x


def outer_samples(mesh, outline):
    # Split the cut edge at any source plate seam it actually crosses. The bevel
    # starts at the measured parent surface, not at a floating offset.
    pairs = []
    for e in mesh.edges:
        v0, v1 = (mesh.vertices[n].co for n in e.vertices)
        if min(v0.y, v1.y) >= -0.1501:
            continue
        pairs.append((Vector((v0.x, v0.z)), Vector((v1.x, v1.z))))
    for a, b in zip(outline, (*outline[1:], outline[0])):
        d = b-a
        t_values = {0.0, 1.0}
        for c, f in pairs:
            if any(max(a[i], b[i]) < min(c[i], f[i]) or min(a[i], b[i]) > max(c[i], f[i]) for i in range(2)):
                continue
            e = f-c
            denom = cross2(d, e)
            if abs(denom) < 1e-8:
                continue
            t, s = cross2(c-a, e)/denom, cross2(c-a, d)/denom
            if 0.003 < t < 0.997 and -EPS <= s <= 1.0 + EPS:
                t_values.add(round(t, 4))
        cuts = sorted(t_values)
        for t, u in zip(cuts, cuts[1:]):
            if u-t >= 0.001:
                yield a + d*t, a + d*u, Vector((-d.y, d.x)).normalized()


def make_fracture(records, mesh, surface, outline, center, depth, inset, shear, relief, state):
    inset_poly = [center + (p-center)*inset for p in outline]
    q_origin = center.x - shear*0.48*center.y
    ribs = {"peeled": (-0.39, 0.25), "breached": (-0.74, -0.02, 0.71), "ruptured": (-0.88, -0.25, 0.39, 0.95)}[state]
    q_axis = Vector((1.0, 0.0, -shear*0.48))
    width = {"peeled": 0.050, "breached": 0.077, "ruptured": 0.090}[state]
    def height(p):
        q = q_axis.dot(Vector((p.x, 0.0, p.y))) - q_origin
        d = min(abs(q-r) for r in ribs)
        ridge = max(0.0, min(1.0, (width-d)/(width*0.62)))
        return depth - relief*ridge
    def sample(xz, toward):
        p = xz + toward*0.00015
        hit, _, _, _ = surface.ray_cast(Vector((p.x, -1.0, p.y)), Vector((0.0, 1.0, 0.0)))
        assert hit is not None
        return hit.y
    def xyz(p, y):
        return Vector((p.x, y, p.y))
    breaks = sorted({q_origin + r + k*width for r in ribs for k in (-1, -0.38, 0.38, 1)})
    for a, b, toward in outer_samples(mesh, outline):
        ua, ub = (center+(p-center)*inset for p in (a, b))
        wa, wb = [q_axis.dot(xyz(p, 0.0)) for p in (ua, ub)]
        ts = [0.0, 1.0]
        if abs(wa-wb) > EPS:
            ts.extend((v-wa)/(wb-wa) for v in breaks if min(wa, wb)+EPS < v < max(wa, wb)-EPS)
        for t, u in zip(sorted(ts), sorted(ts)[1:]):
            edge_a, edge_b = a.lerp(b,t), a.lerp(b,u)
            pa = edge_a.lerp(edge_b, 0.002)
            pb = edge_a.lerp(edge_b, 0.998)
            ea, eb = xyz(edge_a, sample(pa, toward)), xyz(edge_b, sample(pb, toward))
            fa, fb = (ua.lerp(ub,v) for v in (t,u))
            ia, ib = xyz(fa, height(fa)), xyz(fb, height(fb))
            ma, mb = ea.lerp(ia, 0.34), eb.lerp(ib, 0.34)
            role = 2 if len(records) % 13 < (1 if state == "peeled" else 2) else 0
            cell = (6, 1) if role == 2 else (9, 5)
            attach_face(records, (ea, eb, mb), role, cell)
            attach_face(records, (ea, mb, ma), role, cell)
            attach_face(records, (ma, mb, ib), 0, (5, 2))
            attach_face(records, (ma, ib, ia), 0, (9, 7))
    interior = []
    border = [-100.0, *breaks, 100.0]
    for tri in polytri_2d(inset_poly):
        a, b, c = tri
        if cross2(b-a, c-a) < 0:
            tri = (a,c,b)
        verts = [(xyz(p, 0.0), Vector((0,-1,0))) for p in tri]
        for low, high in zip(border, border[1:]):
            slab, _ = split(verts, q_axis, low)
            if len(slab) < 3:
                continue
            slab, _ = split(slab, -q_axis, -high)
            if len(slab) < 3:
                continue
            for slice_tri in corners(slab):
                points = [Vector((v[0].x, v[0].z)) for v in slice_tri]
                coords = [xyz(p, height(p)) for p in points]
                q = sum(q_axis.dot(xyz(p, 0.0)) for p in points)/3 - q_origin
                is_rib = min(abs(q-r) for r in ribs) < width
                role, cell = (0, (6, 2)) if is_rib else (1, (9, 8))
                attach_face(interior, coords, role, cell)
    assert interior
    records.extend(interior)


def build_mesh(name, records, materials, weld=False):
    vertices, faces, accepted, unique = [], [], [], {}
    faces_seen = set()
    summary = Counter()
    for coords, normals, role, uvs in records:
        if triangle_area(coords) <= AREA:
            summary["degenerate_triangles"] += 1
            continue
        keys = vertex_bits(coords)
        if weld and len(set(keys)) < 3:
            # Nearly coincident corners at prism boundaries are slivers, not plate faces.
            summary["triangles_collapsed_at_weld"] += 1
            continue
        sig = min(keys, keys[1:]+keys[:1], keys[2:]+keys[:2])
        if weld and (sig, role, uvs) in faces_seen:
            summary["exact_duplicate_triangles"] += 1
            continue
        faces_seen.add((sig, role, uvs))
        face = []
        for p, k in zip(coords, keys):
            if weld and k in unique:
                face.append(unique[k])
                summary["merged_vertex_corners"] += 1
            else:
                unique[k] = len(vertices)
                face.append(len(vertices))
                vertices.append(tuple(p))
        assert len(set(face)) == 3, (name, coords)
        faces.append(face)
        accepted.append((normals, role, uvs))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    assert not mesh.validate(clean_customdata=False), name
    for m in materials:
        mesh.materials.append(m)
    layer = mesh.uv_layers.new(name="PaletteUV")
    layer.active_render = True
    mesh.uv_layers.active = layer
    all_normals = []
    for p, (normals, role, uvs) in zip(mesh.polygons, accepted):
        p.material_index = role
        p.use_smooth = True
        for i, normal, u in zip(p.loop_indices, normals, uvs):
            layer.data[i].uv = u
            all_normals.append(tuple(normal))
    mesh.normals_split_custom_set(all_normals)
    mesh.update()
    return mesh, dict(summary)


def role_materials(source_path):
    image = bpy.data.images.get(PALETTE.name)
    assert image is not None and not image.packed_file
    assert Path(bpy.path.abspath(image.filepath)).resolve() == PALETTE
    image.filepath = "//" + os.path.relpath(PALETTE, source_path.parent).replace("\\", "/")
    materials = []
    for i, role in enumerate(ROLES):
        material = bpy.data.materials.get(role) or bpy.data.materials.new(role)
        material.use_nodes = True
        material.diffuse_color = (1, 1, 1, 1)
        material.use_backface_culling = False
        tree = material.node_tree
        tree.nodes.clear()
        output = tree.nodes.new("ShaderNodeOutputMaterial")
        shader = tree.nodes.new("ShaderNodeBsdfPrincipled")
        # With embedded images disabled, the exporter's fallback must stay neutral;
        # Godot supplies the shared palette without a second color multiplier.
        shader.inputs["Base Color"].default_value = (1, 1, 1, 1)
        values = ((0.88, 0.27, 0.16, 0.25), (0.03, 0.70, 0.00, 0.16), (0.18, 0.15, 0.65, 0.16))[i]
        for name, value in zip(("Metallic", "Roughness", "Coat Weight", "Coat Roughness"), values):
            shader.inputs[name].default_value = value
        uv_node = tree.nodes.new("ShaderNodeUVMap")
        uv_node.uv_map = "PaletteUV"
        image_node = tree.nodes.new("ShaderNodeTexImage")
        image_node.image = image
        image_node.interpolation = "Closest"
        image_node.extension = "CLIP"
        tree.links.new(uv_node.outputs["UV"], image_node.inputs["Vector"])
        tree.links.new(image_node.outputs["Color"], shader.inputs["Base Color"])
        tree.links.new(shader.outputs["BSDF"], output.inputs["Surface"])
        materials.append(material)
    return materials


def bounds(mesh):
    return [[round(fn(v.co[i] for v in mesh.vertices), 5) for i in range(3)] for fn in (min, max)]


def check_geometry(mesh, source_bvh, protected, center, target_depth):
    # V004 contains exact stacked face copies. Keep every distinct protected face,
    # not the redundant copies the optimized export intentionally removes.
    canonical = {signature([mesh.vertices[i].co for i in t.vertices]) for t in mesh.polygons}
    assert set(protected) <= canonical, "a rear/join/out-of-cut parent face changed"
    assert bounds(mesh) == [[-2.5, -0.3175, 0.0], [2.5, 0.15, 11.9]], bounds(mesh)
    bvh = BVHTree.FromPolygons([v.co for v in mesh.vertices], [tuple(f.vertices) for f in mesh.polygons], all_triangles=True)
    before, _, _, _ = source_bvh.ray_cast(Vector((center[0], -1, center[1])), Vector((0,1,0)))
    after, _, _, _ = bvh.ray_cast(Vector((center[0], -1, center[1])), Vector((0,1,0)))
    assert before and after and after.y - before.y >= 0.07 and abs(after.y-target_depth) <= 0.06
    for x in (-2.35, -1.5, -0.75, 0.0, 0.75, 1.5, 2.35):
        for z in (0.16, 0.7, 1.4, 2.3, 3.2, 4.4, 5.3, 9.0, 11.7):
            front, _, _, _ = bvh.ray_cast(Vector((x, -1, z)), Vector((0,1,0)))
            back, _, _, _ = bvh.ray_cast(Vector((x, 1, z)), Vector((0,-1,0)))
            assert front and back and abs(back.y-0.15) < 0.0001 and front.y < back.y-0.05, (x,z)
    return [round(before.y,4),round(after.y,4)]


def configure_obj(obj, state, aid):
    obj["asset_id"] = aid
    obj["asset_version"] = "v001"
    obj["derived_from_asset"] = BASE_ID
    obj["variant_axis"] = "damage_state"
    obj["variant_value"] = state
    obj["front_axis_godot"] = "+Z"
    obj["origin_contract"] = "bottom_center"
    obj["visual_only"] = True


def save(path):
    assert not path.exists(), path
    bpy.context.preferences.filepaths.save_version = 0
    assert bpy.ops.wm.save_as_mainfile(filepath=str(path), relative_remap=False, compress=True) == {"FINISHED"}


def read_mesh(mesh):
    layer = mesh.uv_layers["PaletteUV"]
    return [(tuple(mesh.vertices[v].co.copy() for v in p.vertices),
             tuple(mesh.corner_normals[i].vector.copy() for i in p.loop_indices),
             p.material_index, tuple(tuple(layer.data[i].uv) for i in p.loop_indices)) for p in mesh.polygons]


def build_variant(state, contract, original, output, planned):
    title, center, radii, shear, depth, inset, relief, teeth = STATES[state]
    slug = f"env_tower_wall_damage_{state}_5m"
    aid = planned["component_id"]
    source = SRC / f"{slug}_source_v001.blend"
    optimized = SRC / f"{slug}_optimized_v001.blend"
    glb = output / f"{slug}_root_top3d.glb"
    prefab = TOWER / "runtime/f97_cable_route" / f"{slug}_root_top3d.tscn"
    assert not any(p.exists() for p in (source, optimized, glb))
    bpy.ops.wm.open_mainfile(filepath=str(original), load_ui=False, use_scripts=False)
    parent = bpy.data.objects.get("ENV_TOWER_WALL_SOLID_5M")
    assert parent and parent.matrix_world == Matrix.Identity(4) and not parent.modifiers
    parent_count = len(parent.data.polygons)
    outline = make_outline(center, radii, shear, teeth)
    records, counts, protected, reference = source_records(parent.data, outline, depth + 0.005)
    room_face_count = len(records)
    make_fracture(records, parent.data, reference, outline, Vector(center), depth, inset, shear, relief, state)
    materials = role_materials(source)
    original_mesh = parent.data
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(original_mesh)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for m in list(bpy.data.materials):
        if m.name not in ROLES:
            bpy.data.materials.remove(m)
    coll_source = bpy.data.collections.new("01_制作组件_已统一材质")
    coll_output = bpy.data.collections.new("02_游戏输出_独立资产包_v001")
    bpy.context.scene.collection.children.link(coll_source)
    bpy.context.scene.collection.children.link(coll_output)
    coll_source.hide_viewport = coll_source.hide_render = True
    new_mesh_name = aid.replace("-", "_")
    mesh, pre_cleanup = build_mesh(new_mesh_name, records, materials)
    retained = bpy.data.objects.new("通用墙_保留部分", build_mesh(new_mesh_name+"_原墙", records[:room_face_count], materials)[0])
    fracture = bpy.data.objects.new("墙体_切口断面与内层", build_mesh(new_mesh_name+"_断面", records[room_face_count:], materials)[0])
    for part in (retained, fracture):
        # Only faces in use contribute roles. Eliminate extra material slots from these editable parts.
        used = {p.material_index for p in part.data.polygons}
        for index in reversed(range(len(part.data.materials))):
            if index not in used:
                part.data.materials.pop(index=index)
        coll_source.objects.link(part)
    obj = bpy.data.objects.new(new_mesh_name, mesh)
    coll_output.objects.link(obj)
    configure_obj(obj, state, aid)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.context.scene.render.engine = "CYCLES"
    bpy.context.scene["derived_from_asset"] = BASE_ID
    bpy.context.scene["base_sha256"] = contract["base_blend_sha256"]
    depth_sample = check_geometry(mesh, reference, protected, center, depth)
    save(source)
    original_sha = sha(source)
    bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False, use_scripts=False)
    (obj,) = output_objects()
    assert obj.matrix_world == Matrix.Identity(4)
    before = len(obj.data.polygons)
    before_vertices = len(obj.data.vertices)
    raw = obj.data
    src_records = read_mesh(raw)
    obj.data, cleanup = build_mesh(new_mesh_name, src_records, list(raw.materials), weld=True)
    bpy.data.meshes.remove(raw)
    for part in list(bpy.data.collections["01_制作组件_已统一材质"].objects):
        bpy.data.objects.remove(part, do_unlink=True)
    bpy.data.collections.remove(bpy.data.collections["01_制作组件_已统一材质"])
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    after = len(obj.data.polygons)
    after_vertices = len(obj.data.vertices)
    assert after_vertices < before_vertices and parent_count > 4500
    assert check_geometry(obj.data, reference, protected, center, depth) == depth_sample
    b = bounds(obj.data)
    save(optimized)
    bpy.ops.wm.open_mainfile(filepath=str(optimized), load_ui=False, use_scripts=False)
    (obj,) = output_objects()
    assert not obj.modifiers and len(obj.data.polygons) == after
    check_geometry(obj.data, reference, protected, center, depth)
    for item in bpy.context.view_layer.objects:
        item.select_set(item == obj)
    bpy.context.view_layer.objects.active = obj
    assert bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True,
        export_image_format="NONE", export_materials="EXPORT", export_animations=False,
        export_yup=True, export_normals=True, export_tangents=True, export_apply=False) == {"FINISHED"}
    content = glb.read_bytes()
    doc = json.loads(content[20:20 + int.from_bytes(content[12:16], "little")])
    assert len(doc["meshes"]) == 1 and len(doc["nodes"]) == 1 and not doc.get("animations")
    assert not any(doc.get(k) for k in ("images", "textures", "samplers"))
    assert {m["name"] for m in doc["materials"]} == set(ROLES)
    assert all(not m.get("emissiveFactor") and m["pbrMetallicRoughness"].get("baseColorFactor", [1]*4) == [1]*4 for m in doc["materials"])
    glb_triangles = sum(doc["accessors"][p["indices"]]["count"] // 3 for p in doc["meshes"][0]["primitives"])
    assert glb_triangles == after and sha(source) == original_sha and sha(original) == contract["base_blend_sha256"]
    path_rel = lambda p: p.relative_to(ROOT).as_posix()
    manifest = {
        "schema": "shellstorm2.component_manifest", "asset_id": aid, "name": f"塔楼通用实墙·{title}", "slug": slug,
        "version": "v001", "block_id": "stairs", "component_family": "wall_damage", "variant_axis": "damage_state",
        "variant_value": state, "variant_reason": planned["variant_reason"], "scope": "room_type_local",
        "serves_room_types": ["97F north maintenance corridor"], "source_parent_asset_id": BASE_ID,
        "source_parent_blend": path_rel(original), "source_parent_sha256": sha(original),
        "collection": "02_游戏输出_独立资产包_v001", "root_object": new_mesh_name,
        "source_blend": path_rel(source), "optimized_blend": path_rel(optimized),
        "glb": path_rel(TOWER/"components/f97_cable_route"/glb.name), "prefab": path_rel(prefab),
        "source_sha256": original_sha, "optimized_sha256": sha(optimized), "glb_sha256": sha(glb),
        "bounds_size_m": [5.0, 11.9, 0.4675], "bbox_min_blender_xyz_m": b[0], "bbox_max_blender_xyz_m": b[1],
        "dimensions_blender_xyz_m": [5.0, 0.4675, 11.9], "front_axis": "+Z", "local_origin": [0,0,0],
        "allowed_rotations_y_deg": [0,90,180,270], "logical_height_m": 12.0, "wall_proxy_thickness_m": 0.30,
        "collision_owner": "host wall proxy", "collision_method": "none in visual prefab; reuse existing 5 x 12 x 0.30 m body",
        "material_roles": list(ROLES), "palette": path_rel(PALETTE), "palette_uv_layer": "PaletteUV", "emissive": False,
        "source_geometry": {"base_triangles": parent_count, **counts, "new_fracture_triangles": len(records)-room_face_count,
                            "sample_xz_m": list(center), "sample_front_y_before_after_m": depth_sample,
                            "unbroken_rear_skin": True, "unaffected_parent_triangles_checked": len(protected)},
        "optimization": {"source_version": "v001", "optimized_version": "v001", "source_sha256_before": original_sha,
                         "source_sha256_after": sha(source), "triangles_before": before, "triangles_after": after,
                         "triangles_exported": glb_triangles, "triangle_budget": None, "reduction_ratio": (before-after)/before,
                         "vertices_before": before_vertices, "vertices_after": after_vertices, "cleanup": cleanup,
                         "operations": ["weld coincident vertices at one micrometer; preserve per-corner normals and palette UV",
                                        "reject degenerate and duplicate triangles; retain shadow and intact join/rear faces"],
                         "uv_policy": "original valid swatch islands survive; new or clipped triangles use safe in-cell islands"},
    }
    (output / f"{slug}_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf8")
    print("WALL_DAMAGE_GEOMETRY_OK", state, dict(counts), depth_sample, before, after, before_vertices, after_vertices, pre_cleanup, flush=True)


def main():
    [out] = sys.argv[sys.argv.index("--")+1:]
    output = Path(out).resolve()
    assert output.is_dir() and PALETTE.is_file() and not output.is_relative_to(ROOT)
    plan = json.loads((SRC/"component_plan.json").read_bytes())
    contract = plan["wall_damage_contract"]
    original = ROOT/contract["base_blend"]
    assert contract["base_asset"] == BASE_ID and sha(original) == contract["base_blend_sha256"]
    entries = {p["variant_value"]:p for p in plan["new_components"] if p["component_family"]=="wall_damage"}
    assert set(STATES)==set(entries) and plan["component_budget"]["planned"] <= 50
    for state in STATES:
        build_variant(state, contract, original, output, entries[state])
    assert sha(original) == contract["base_blend_sha256"]


if __name__ == "__main__":
    main()
