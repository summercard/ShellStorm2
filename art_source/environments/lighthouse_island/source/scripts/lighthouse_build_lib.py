"""Low-poly builders and AtlasUV helpers for the lighthouse island asset family."""

import math
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


ATLAS_COLUMNS = 5
ATLAS_ROWS = 5
UV_INSET = 0.14

SWATCH = {
    "ivory": (0, 0), "ivory_light": (1, 0), "ivory_rose": (2, 0), "sandstone": (3, 0), "cream": (4, 0),
    "roof_red": (0, 1), "roof_dark": (1, 1), "roof_orange": (2, 1), "stone_gray": (3, 1), "stone_dark": (4, 1),
    "rose_pink": (0, 2), "rose_shadow": (1, 2), "rose_light": (2, 2), "plum": (3, 2), "sand": (4, 2),
    "grass": (0, 3), "grass_lime": (1, 3), "olive_shadow": (2, 3), "moss": (3, 3), "forest": (4, 3),
    "wood_honey": (0, 4), "wood_gold": (1, 4), "wood_walnut": (2, 4), "rope": (3, 4), "water": (4, 4),
}

WALL_CELLS = ["ivory", "ivory", "ivory_light", "ivory_rose", "cream", "sandstone"]
WALL_TOP_CELLS = ["ivory_light", "cream", "ivory"]
WALL_SIDE_CELLS = ["ivory", "ivory_rose", "ivory_light", "ivory"]
ROOF_CELLS = ["roof_red", "roof_red", "roof_orange", "roof_red", "roof_dark"]
ROOF_DARK_CELLS = ["roof_dark", "roof_dark", "roof_red"]
STEP_TOP_CELLS = ["stone_gray", "stone_gray", "ivory", "stone_gray"]
STEP_FRONT_CELLS = ["stone_gray", "stone_dark", "ivory", "stone_gray"]
STEP_SIDE_CELLS = ["ivory", "stone_gray", "ivory", "stone_dark"]
GRASS_CELLS = ["grass", "grass", "grass_lime", "grass", "moss", "olive_shadow"]
GRASS_TOP_CELLS = ["grass", "grass", "grass_lime", "moss"]
GRASS_DARK_CELLS = ["forest", "olive_shadow", "forest", "moss"]
ROSE_CELLS = ["rose_pink", "rose_pink", "rose_shadow", "rose_light", "rose_pink", "rose_shadow"]
ROSE_MOSS_CELLS = ["moss", "grass", "olive_shadow", "moss"]
SAND_CELLS = ["sand", "sand", "cream", "sand", "ivory_light"]
WOOD_TOP_CELLS = ["wood_gold", "wood_honey", "wood_honey", "wood_gold", "wood_walnut"]
WOOD_SIDE_CELLS = ["wood_honey", "wood_walnut", "wood_walnut", "wood_gold"]
WOOD_POST_CELLS = ["wood_walnut", "wood_walnut", "wood_honey", "wood_walnut"]


def rotation_matrix(rotation):
    if rotation is None:
        return Matrix.Identity(4)
    if isinstance(rotation, (int, float)):
        return Matrix.Rotation(rotation, 4, "Z")
    return Euler(rotation, "XYZ").to_matrix().to_4x4()


class MeshBuilder:
    def __init__(self, seed=1):
        self.verts = []
        self.faces = []
        self.cells = []
        self.rng = random.Random(seed)

    def cell(self, spec, key=None):
        if isinstance(spec, str):
            if spec not in SWATCH:
                raise KeyError(f"Unknown paint swatch {spec!r}")
            return SWATCH[spec]
        if isinstance(spec, tuple) and len(spec) == 2 and isinstance(spec[0], int):
            return spec
        if isinstance(spec, dict):
            selected = spec.get(key, spec.get("side", spec.get("default")))
            if selected is None and key in ("bottom", "back", "left", "right"):
                selected = spec.get("top", spec.get("front"))
            if selected is None:
                raise KeyError(f"No atlas cell for face key {key!r} in {list(spec)}")
            return self.cell(selected, key)
        if isinstance(spec, (list, tuple)) and len(spec) > 0:
            return self.cell(self.rng.choice(list(spec)), key)
        raise TypeError(f"Unsupported atlas cell spec {spec!r} (key={key!r})")

    def face(self, points, cells=None, key=None, cell=None):
        if len(points) < 3:
            return
        start = len(self.verts)
        self.verts.extend([tuple(point) for point in points])
        self.faces.append(tuple(range(start, start + len(points))))
        self.cells.append(self.cell(cell if cell is not None else cells, key))

    def tri(self, a, b, c, cells=None, key=None, cell=None):
        self.face([a, b, c], cells, key, cell)

    def quad(self, a, b, c, d, cells=None, key=None, cell=None):
        self.face([a, b, c, d], cells, key, cell)

    def merge(self, other, location=(0.0, 0.0, 0.0), rotation=None, scale=(1.0, 1.0, 1.0)):
        if isinstance(scale, (int, float)):
            scale = (scale, scale, scale)
        matrix = Matrix.Translation(Vector(location)) @ rotation_matrix(rotation) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        start = len(self.verts)
        self.verts.extend([tuple(matrix @ Vector(vertex)) for vertex in other.verts])
        self.faces.extend([tuple(index + start for index in face) for face in other.faces])
        self.cells.extend(other.cells)
        return self

    def box(self, center, size, cells, rotation=None):
        cx, cy, cz = center
        hx, hy, hz = (dimension * 0.5 for dimension in size)
        local = [
            Vector((-hx, -hy, -hz)), Vector((hx, -hy, -hz)), Vector((hx, hy, -hz)), Vector((-hx, hy, -hz)),
            Vector((-hx, -hy, hz)), Vector((hx, -hy, hz)), Vector((hx, hy, hz)), Vector((-hx, hy, hz)),
        ]
        matrix = rotation_matrix(rotation)
        p = [matrix @ point + Vector((cx, cy, cz)) for point in local]
        for indices, key in [
            ((0, 3, 2, 1), "bottom"), ((4, 5, 6, 7), "top"), ((0, 1, 5, 4), "front"),
            ((1, 2, 6, 5), "right"), ((2, 3, 7, 6), "back"), ((3, 0, 4, 7), "left"),
        ]:
            self.quad(*(p[index] for index in indices), cells, key)
        return self

    def loft(self, rings, side_cells, top_cells=None, bottom_cells=None, loop=False):
        count = len(rings[0])
        for ring_index in range(len(rings) - 1):
            lower, upper = rings[ring_index], rings[ring_index + 1]
            for index in range(count):
                nxt = (index + 1) % count
                spec = side_cells[ring_index] if isinstance(side_cells, list) and len(side_cells) == len(rings) - 1 else side_cells
                self.quad(lower[index], lower[nxt], upper[nxt], upper[index], spec, "side")
        if top_cells is not None:
            self.face(list(rings[-1]), top_cells, "top")
        if bottom_cells is not None:
            self.face(list(reversed(rings[0])), bottom_cells, "bottom")

    def loft_closed(self, rings, side_cells):
        count = len(rings[0])
        for ring_index in range(len(rings)):
            lower, upper = rings[ring_index], rings[(ring_index + 1) % len(rings)]
            for index in range(count):
                nxt = (index + 1) % count
                self.quad(lower[index], lower[nxt], upper[nxt], upper[index], side_cells)

    def tube(self, p0, p1, radius0, radius1, sides, cells, cap=True, twist=0.0):
        p0, p1 = Vector(p0), Vector(p1)
        axis = p1 - p0
        if axis.length < 1e-6:
            return self
        quat = axis.normalized().to_track_quat("Z", "Y")
        rings = []
        for point, radius in ((p0, radius0), (p1, radius1)):
            ring = []
            for index in range(sides):
                angle = 2.0 * math.pi * index / sides + twist
                ring.append(point + quat @ Vector((math.cos(angle) * radius, math.sin(angle) * radius, 0.0)))
            rings.append(ring)
        self.loft(rings, cells, cells if cap else None, cells if cap else None)
        return self

    def rope(self, p0, p1, sag, radius, segments=8, sides=5, cells="rope"):
        p0, p1 = Vector(p0), Vector(p1)
        points = []
        for index in range(segments + 1):
            t = index / segments
            point = p0.lerp(p1, t)
            point.z -= sag * math.sin(math.pi * t)
            points.append(point)
        for index in range(segments):
            r0 = radius * (1.0 - 0.15 * index / segments)
            r1 = radius * (1.0 - 0.15 * (index + 1) / segments)
            self.tube(points[index], points[index + 1], r0, r1, sides, cells, cap=index in (0, segments - 1))
        return self

    def ico_rock(self, center, radii, subdivisions, palette, rng, noise=0.16, top_cells=None, top_probability=0.0, moss=False, rotation=None, flat_bottom=None):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
        bm.verts.ensure_lookup_table()
        for vert in bm.verts:
            base = vert.co.normalized()
            lump = 1.0 + rng.uniform(-noise, noise)
            radial = base * lump
            radial.x *= radii[0]
            radial.y *= radii[1]
            radial.z *= radii[2]
            vert.co = radial
        if flat_bottom is not None:
            for vert in bm.verts:
                vert.co.z = max(vert.co.z, flat_bottom)
        matrix = rotation_matrix(rotation)
        base_index = len(self.verts)
        for vert in bm.verts:
            self.verts.append(tuple(matrix @ vert.co + Vector(center)))
        for face in bm.faces:
            normal = (matrix @ face.normal).normalized()
            key = "top" if normal.z > 0.38 else ("bottom" if normal.z < -0.25 else "side")
            if moss and top_cells is not None and normal.z > 0.48 and rng.random() < top_probability:
                cell = self.cell(top_cells, key)
            elif key == "top" and top_cells is not None and normal.z > 0.56:
                cell = self.cell(top_cells, key)
            elif key == "bottom":
                cell = self.cell(palette[-1], key)
            else:
                cell = self.cell(palette, key)
            self.faces.append(tuple(base_index + vert.index for vert in face.verts))
            self.cells.append(cell)
        bm.free()
        return self

    def grass_tuft(self, height=0.55, spread=0.26, blades=8, rng=None, cells=None, root_bias=0.32):
        rng = rng or random.Random(7)
        bases = cells or GRASS_CELLS
        upper = ["grass_lime", "grass", "grass_lime", "moss", "grass"]
        for index in range(blades):
            angle = 2.0 * math.pi * index / blades + rng.uniform(-0.24, 0.24)
            direction = Vector((math.cos(angle), math.sin(angle), 0.0))
            tangent = Vector((-math.sin(angle), math.cos(angle), 0.0))
            reach = spread * rng.uniform(0.58, 1.08)
            tall = height * rng.uniform(0.62, 1.12)
            base = direction * rng.uniform(0.015, 0.075) + Vector((0.0, 0.0, 0.0))
            middle = direction * (reach * 0.5) + Vector((0.0, 0.0, tall * 0.55))
            tip = direction * reach + Vector((0.0, 0.0, tall))
            width0 = spread * 0.14 * rng.uniform(0.8, 1.15)
            width1 = spread * 0.36 * rng.uniform(0.8, 1.22)
            bl, br = base - tangent * width0, base + tangent * width0
            ml, mr = middle - tangent * width1, middle + tangent * width1
            dark = self.cell(bases, "bottom")
            mid = self.cell(["grass", "grass", "moss"], "side")
            light = self.cell(upper, "top")
            self.tri(base, br, mr, cell=dark)
            self.tri(base, mr, ml, cell=dark)
            self.tri(base, ml, bl, cell=dark)
            self.tri(ml, mr, tip, cell=mid)
            self.tri(base, ml, tip, cell=light)
            self.tri(base, tip, mr, cell=mid)
        return self


def square_ring(half, cx, cy, z, chamfer=0.0):
    if chamfer <= 0.0:
        return [Vector((cx + half, cy - half, z)), Vector((cx + half, cy + half, z)),
                Vector((cx - half, cy + half, z)), Vector((cx - half, cy - half, z))]
    h, c = half, min(chamfer, half * 0.8)
    return [Vector((cx + x, cy + y, z)) for x, y in [
        (h - c, -h), (h, -h + c), (h, h - c), (h - c, h),
        (-h + c, h), (-h, h - c), (-h, -h + c), (-h + c, -h),
    ]]


def regular_ring(radius, sides, cx, cy, z, phase=0.0, squash_y=1.0):
    return [Vector((cx + math.cos(phase + 2.0 * math.pi * i / sides) * radius,
                    cy + math.sin(phase + 2.0 * math.pi * i / sides) * radius * squash_y, z)) for i in range(sides)]


def ellipse_ring(cx, cy, rx, ry, z, sides, phase=0.0):
    return [Vector((cx + math.cos(phase + 2.0 * math.pi * i / sides) * rx,
                    cy + math.sin(phase + 2.0 * math.pi * i / sides) * ry, z)) for i in range(sides)]


def extruded_profile_x(builder, profile_yz, x0, x1, cells_side, cells_cap=None, rotation_yz=None):
    """Extrude a CCW (seen from +X) yz polygon along X from x0 to x1."""
    points = [Vector((0.0, y, z)) for y, z in profile_yz]
    if rotation_yz is not None:
        points = [Vector((0.0, *rotation_yz @ Vector((y, z)))) for y, z in profile_yz]
    left = [Vector((x0, p.y, p.z)) for p in points]
    right = [Vector((x1, p.y, p.z)) for p in points]
    count = len(points)
    for i in range(count):
        nxt = (i + 1) % count
        builder.quad(left[i], left[nxt], right[nxt], right[i], cells_side)
    cap_cells = cells_cap or cells_side
    builder.face(left, cap_cells)
    builder.face(list(reversed(right)), cap_cells)


def arch_points(width, spring_height, total_height, segments=7):
    half = width * 0.5
    radius = half
    spring = min(spring_height, total_height - radius)
    points = [(-half, 0.0), (half, 0.0), (half, spring)]
    for i in range(1, segments):
        angle = math.pi * i / segments
        points.append((half * math.cos(angle), spring + radius * math.sin(angle)))
    points.append((-half, spring))
    return points


def make_atlas_material(name, image_path, roughness=0.78, specular=0.26):
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = False
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (460, 0)
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.location = (150, 0)
    shader.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in shader.inputs:
        shader.inputs["Specular IOR Level"].default_value = specular
    image = bpy.data.images.load(image_path, check_existing=True)
    image.colorspace_settings.name = "sRGB"
    texture = nodes.new("ShaderNodeTexImage")
    texture.location = (-170, 0)
    texture.image = image
    texture.interpolation = "Linear"
    links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])
    material["texture_source"] = "Nano Banana 3 / gemini-nano-banana-3"
    material["uv_contract"] = "5x5 painted swatch atlas; per-face cell inset"
    return material


def make_flat_material(name, color, roughness=0.65, emission=None, emission_strength=0.0, alpha=1.0, metallic=0.0):
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = False
    nodes = material.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        try:
            material.surface_render_method = "DITHERED"
        except Exception:
            pass
    return material


def make_water_material(name):
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (620, 0)
    principled = nodes.new("ShaderNodeBsdfPrincipled")
    principled.location = (280, 0)
    principled.inputs["Roughness"].default_value = 0.21
    if "Specular IOR Level" in principled.inputs:
        principled.inputs["Specular IOR Level"].default_value = 0.70
    if "Coat Weight" in principled.inputs:
        principled.inputs["Coat Weight"].default_value = 0.22
        principled.inputs["Coat Roughness"].default_value = 0.18
    geometry = nodes.new("ShaderNodeNewGeometry")
    geometry.location = (-900, 40)
    mapping = nodes.new("ShaderNodeMapping")
    mapping.location = (-710, 40)
    mapping.inputs["Scale"].default_value = (0.20, 0.30, 1.0)
    noise = nodes.new("ShaderNodeTexNoise")
    noise.location = (-480, 40)
    noise.inputs["Scale"].default_value = 0.56
    noise.inputs["Detail"].default_value = 2.0
    noise.inputs["Roughness"].default_value = 0.42
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.location = (-210, 80)
    ramp.color_ramp.elements[0].position = 0.28
    ramp.color_ramp.elements[0].color = (0.018, 0.40, 0.52, 1.0)
    ramp.color_ramp.elements[1].position = 0.75
    ramp.color_ramp.elements[1].color = (0.13, 0.73, 0.76, 1.0)
    middle = ramp.color_ramp.elements.new(0.51)
    middle.color = (0.055, 0.61, 0.69, 1.0)
    bump = nodes.new("ShaderNodeBump")
    bump.location = (30, -170)
    bump.inputs["Strength"].default_value = 0.032
    bump.inputs["Distance"].default_value = 0.11
    links.new(geometry.outputs["Position"], mapping.inputs["Vector"])
    links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], principled.inputs["Base Color"])
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], principled.inputs["Normal"])
    links.new(principled.outputs["BSDF"], output.inputs["Surface"])
    material["texture_source"] = "procedural ocean environment; not an asset texture"
    return material


def build_mesh_object(builder, name, material, collection, asset_id=None):
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(builder.verts, [], builder.faces)
    mesh.update(calc_edges=True)
    uv = mesh.uv_layers.new(name="AtlasUV")
    corner_uv = {
        3: [(0, 0), (1, 0), (0.5, 0.92)],
        4: [(0, 0), (1, 0), (1, 1), (0, 1)],
    }
    for polygon_index, (polygon, cell) in enumerate(zip(mesh.polygons, builder.cells)):
        polygon.use_smooth = False
        try:
            column, row = cell
        except (TypeError, ValueError) as error:
            raise ValueError(f"{name}: invalid UV swatch at face {polygon_index}: {cell!r}") from error
        inset = UV_INSET
        u0, u1 = (column + inset) / ATLAS_COLUMNS, (column + 1.0 - inset) / ATLAS_COLUMNS
        v0, v1 = 1.0 - (row + 1.0 - inset) / ATLAS_ROWS, 1.0 - (row + inset) / ATLAS_ROWS
        pattern = corner_uv.get(len(polygon.vertices))
        for local_index, loop_index in enumerate(polygon.loop_indices):
            if pattern is not None:
                sx, sy = pattern[local_index]
            else:
                angle = 2.0 * math.pi * local_index / len(polygon.vertices)
                sx, sy = 0.5 + 0.48 * math.cos(angle), 0.5 + 0.48 * math.sin(angle)
            uv.data[loop_index].uv = (u0 + (u1 - u0) * sx, v0 + (v1 - v0) * sy)
    mesh.materials.append(material)
    for polygon in mesh.polygons:
        polygon.material_index = 0
    if hasattr(mesh, "calc_loop_triangles"):
        mesh.calc_loop_triangles()
    mesh["atlas_columns"] = ATLAS_COLUMNS
    mesh["atlas_rows"] = ATLAS_ROWS
    mesh["atlas_uv_name"] = "AtlasUV"
    mesh["uv_inset_fraction"] = UV_INSET
    mesh["uv_alignment"] = "per_face_swatch_cell"
    mesh["texture_source"] = "Nano Banana 3 material swatch atlas"
    if asset_id:
        mesh["asset_id"] = asset_id
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    if asset_id:
        obj["asset_id"] = asset_id
    return obj


def add_instance(name, source, collection, location=(0.0, 0.0, 0.0), rotation_z=0.0, scale=(1.0, 1.0, 1.0), rotation=None):
    obj = bpy.data.objects.new(name, source.data)
    collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = rotation if rotation is not None else (0.0, 0.0, rotation_z)
    obj.scale = scale if not isinstance(scale, (int, float)) else (scale, scale, scale)
    obj["assembly_role"] = "linked_component_instance"
    return obj
