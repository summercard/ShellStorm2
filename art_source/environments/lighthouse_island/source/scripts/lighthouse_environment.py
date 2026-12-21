"""Island terrain, ocean and supporting prop builders (not part of the eight core assets)."""

import math
import random

from mathutils import Vector

from lighthouse_build_lib import (
    MeshBuilder, square_ring, ellipse_ring, regular_ring,
    ROOF_CELLS, GRASS_CELLS, ROSE_CELLS, SAND_CELLS,
)


PLATEAU_TOP = 2.08


def make_island_terrain():
    rng = random.Random(500)
    b = MeshBuilder(500)
    outline = [
        (-4.55, -3.35), (-2.62, -4.05), (0.10, -4.32), (2.35, -4.02),
        (4.65, -3.58), (6.08, -2.45), (6.90, -0.78), (6.41, 0.65),
        (5.80, 1.83), (4.44, 2.62), (2.12, 3.06), (-0.2, 3.20),
        (-2.52, 2.96), (-4.56, 2.20), (-6.02, 0.65), (-6.28, -1.22),
        (-5.53, -2.49),
    ]
    def ring(scale, z, jitter=0.0, phase_shift=0.0):
        result = []
        for x, y in outline:
            dx, dy = x * scale, y * scale
            result.append(Vector((dx + rng.uniform(-jitter, jitter) + phase_shift, dy + rng.uniform(-jitter, jitter), z + rng.uniform(-.075, .075))))
        return result

    lower = ring(1.12, -.25, .14)
    shore = ring(1.105, .20, .15)
    lower_mid = ring(1.10, .66, .17)
    mid = ring(1.065, 1.18, .19)
    upper = ring(.94, 1.88, .12)
    top_edge = ring(1.01, 2.075, .015)
    inner = ring(.92, 2.082, .025)
    bands = [
        ["rose_light", "sand", "rose_pink", "sand", "rose_shadow"],
        ["rose_pink", "rose_pink", "rose_light", "rose_shadow", "sandstone"],
        ["rose_pink", "rose_shadow", "rose_light", "rose_pink", "rose_shadow"],
        ["rose_pink", "rose_shadow", "rose_pink", "rose_light", "rose_shadow"],
        ["rose_pink", "rose_shadow", "rose_light", "rose_pink", "rose_pink"],
    ]
    loops = [lower, shore, lower_mid, mid, upper, top_edge]
    for li in range(len(loops) - 1):
        a, c = loops[li], loops[li + 1]
        for i in range(len(a)):
            nxt = (i + 1) % len(a)
            # alternating diagonals create the hand-cut triangular cliff planes
            palette = bands[li]
            if (i + li) % 2:
                b.tri(a[i], a[nxt], c[nxt], cells=palette)
                b.tri(a[i], c[nxt], c[i], cells=palette)
            else:
                b.quad(a[i], a[nxt], c[nxt], c[i], cells=palette)
    # green top rim visible in the gaps around the interlocking slabs
    rim_green = ["grass", "grass", "moss", "grass", "olive_shadow", "grass"]
    for i in range(len(inner)):
        nxt = (i + 1) % len(inner)
        b.quad(inner[i], inner[nxt], top_edge[nxt], top_edge[i], GRASS_CELLS, "top")
        b.quad(top_edge[i], top_edge[nxt], loops[-2][nxt], loops[-2][i], rim_green, "side")
    b.face(top_edge, ["grass", "grass", "olive_shadow", "moss", "grass"], "top")
    b.face(inner, ["grass", "grass", "grass", "moss"], "top")

    # hand-cut pink buttresses at the rim, each made from two or three angular wedges
    crag_positions = [
        (-5.25, -1.70, 1.02, .70), (-4.10, -2.92, .94, .72), (-2.45, -3.58, 1.14, .78),
        (-.72, -3.94, .92, .74), (.45, -3.90, .98, .76), (2.20, -3.67, 1.06, .73),
        (3.57, -3.31, 1.05, .80), (4.75, -2.72, .98, .82), (5.52, -1.75, .85, .67),
        (5.57, -.84, .86, .73), (3.73, 2.32, .82, .64), (2.20, 2.72, .87, .68),
        (-.90, 2.90, .91, .72), (-2.75, 2.56, .92, .77), (-4.50, 1.78, .88, .68),
        (-5.68, .35, .91, .68), (-5.68, -.77, .94, .70),
    ]
    for index, (x, y, z, scale) in enumerate(crag_positions):
        local_rng = random.Random(520 + index)
        radial = Vector((x, y, 0)).normalized()
        tangent = Vector((-radial.y, radial.x, 0))
        # elongated angular pink rock pointing outward from the plateau and down the slope
        for sub in range(2):
            center = Vector((x + radial.x * sub * .22, y + radial.y * sub * .22, z - sub * .39))
            radius = Vector((.48 * scale * (1.0 - sub * .14), .62 * scale * (1.0 - sub * .21), .89 * scale * (1.0 - sub * .23)))
            angles = [radial, tangent]
            # ico is aligned radially by swapping x/y; rotation around Z approximates alignment
            rot = (local_rng.uniform(-.24, .24), local_rng.uniform(-.25, .25), math.atan2(radial.y, radial.x) + local_rng.uniform(-.38, .38))
            palette = ["rose_pink", "rose_pink", "rose_light", "rose_shadow", "rose_pink", "rose_shadow", "rose_light"]
            b.ico_rock(tuple(center), tuple(radius), 1, palette, local_rng, noise=.17,
                       top_cells=["moss", "grass", "olive_shadow", "grass", "rose_pink"], top_probability=.22, moss=True,
                       rotation=rot, flat_bottom=-.69)
    # large sandy beach cradling the front cliff, with asymmetric coves
    sand = MeshBuilder(590)
    sand_rng = random.Random(590)
    sand.ico_rock((.55, -4.25, -.015), (4.78, 1.62, .23), 3, SAND_CELLS, sand_rng, noise=.105,
                  top_cells=["sand", "sand", "cream", "ivory_light", "sand"], top_probability=.55, rotation=(0, 0, -.07), flat_bottom=-.8)
    sand.ico_rock((-2.92, -3.62, -.02), (2.42, 1.15, .175), 2, SAND_CELLS, sand_rng, noise=.12, rotation=(0, 0, .28), flat_bottom=-.8)
    sand.ico_rock((5.90, .25, -.02), (1.04, 1.62, .17), 2, ["sand", "rose_light", "rose_pink", "sand", "cream"], sand_rng, noise=.12,
                  top_cells=["grass_lime", "grass", "sand", "rose_pink"], top_probability=.24, rotation=(0, 0, -.55), flat_bottom=-.8)
    # dark grass moss drapes spilling over the rim
    drapes = [(-4.98, -1.95, 1.93, .61, .25, -.6), (-3.46, -3.02, 1.95, .62, .23, -.45), (-1.73, -3.61, 1.92, .44, .23, -.3),
              (.0, -4.01, 1.84, .34, .19, .1), (2.29, -3.66, 1.86, .51, .22, .35), (4.1, -3.12, 1.89, .56, .24, .55),
              (5.64, -1.86, 1.90, .60, .22, 1.09), (5.75, -.55, 1.88, .70, .23, 1.42),
              (-4.85, 1.68, 1.91, .52, .22, -.9), (-2.71, 2.58, 1.92, .40, .22, .4), (2.89, 2.43, 1.91, .36, .20, .55)]
    for dx, dy, dz, sx, sz, rz in drapes:
        local_rng = random.Random(int((abs(dx) + abs(dy)) * 991))
        b.ico_rock((dx, dy, dz), (sx, .49, sz), 1, ["moss", "grass", "olive_shadow", "grass", "forest", "moss"], local_rng, noise=.18,
                   rotation=(.37, -.17, rz), top_cells=["grass_lime", "grass", "moss", "grass_lime"], top_probability=.77, flat_bottom=-.68)
    # append the sand geometry, shifting its local vertex indices into the combined mesh
    sand_base = len(b.verts)
    b.verts.extend(sand.verts)
    b.faces.extend([tuple(v + sand_base for v in face) for face in sand.faces])
    b.cells.extend(sand.cells)

    # white/turquoise shallow-water foam ring built as flat painted patches
    foam = MeshBuilder(560)
    for index, (x, y, z, scale) in enumerate(crag_positions):
        if y > 1.0 and x > -4.9:
            continue
        radial = Vector((x, y, 0)).normalized()
        local_rng = random.Random(560 + index)
        for j in range(2):
            dist = local_rng.uniform(.40, 1.0) if j else local_rng.uniform(.10, .35)
            base = Vector((x + radial.x * (dist + .55), y + radial.y * (dist + .55), .012))
            width = local_rng.uniform(.22, .69)
            length = local_rng.uniform(.22, .68)
            tangent = Vector((-radial.y, radial.x, 0))
            corners = [base - tangent * width - radial * length * .25, base + tangent * width - radial * length * .10,
                       base + tangent * width * .56 + radial * length * .34, base - tangent * width * .58 + radial * length * .42]
            foam.face([tuple(c) for c in corners], ["cream", "ivory_light", "cream"], "top")
    return b, foam


def make_sea_rock(seed=701, radii=(1.3, 1.05, .72), moss=0.58):
    rng = random.Random(seed)
    b = MeshBuilder(seed)
    palette = ["stone_gray", "stone_gray", "ivory_rose", "sandstone", "stone_dark", "stone_gray"]
    b.ico_rock((0, 0, .28), radii, 2, palette, rng, noise=.15,
               top_cells=["moss", "moss", "grass", "olive_shadow", "moss", "sandstone"], top_probability=moss, moss=True,
               flat_bottom=-.77, rotation=(.06, .04, rng.uniform(-.6, .6)))
    b.ico_rock((-.13 * radii[0], -.08 * radii[1], -.10), (radii[0] * .87, radii[1] * .91, radii[2] * .34), 2, palette, rng, noise=.11,
               top_cells=["moss", "stone_gray", "moss", "olive_shadow"], top_probability=.25, moss=True, flat_bottom=-.82)
    return b


def make_sailboat():
    rng = random.Random(711)
    b = MeshBuilder(711)
    # wooden canoe hull made of lofted six-point cross sections, long along X
    sections = [
        (-1.27, .04, 0.25, .10), (-.93, .37, .42, -.16), (-.35, .51, .44, -.26),
        (.38, .49, .45, -.27), (.92, .31, .42, -.17), (1.23, .035, .29, -.04), (1.52, .025, .73, .035),
    ]
    rings = []
    for x, half, top, depth in sections:
        rings.append([
            Vector((x, -half, top)), Vector((x, half, top)), Vector((x, half * .58, depth)),
            Vector((x, -half * .58, depth)),
        ])
    for i in range(len(rings) - 1):
        a, c = rings[i], rings[i + 1]
        b.quad(a[0], a[1], c[1], c[0], ["wood_honey", "wood_gold", "wood_gold", "sandstone"], "top")
        b.quad(a[1], a[2], c[2], c[1], ["wood_honey", "wood_walnut", "wood_honey"], "side")
        b.quad(a[2], a[3], c[3], c[2], ["wood_walnut", "wood_honey", "wood_walnut"], "bottom")
        b.quad(a[3], a[0], c[0], c[3], ["wood_honey", "wood_gold", "wood_walnut"], "side")
    b.face(rings[0], "wood_honey")
    b.face(list(reversed(rings[-1])), "wood_gold")
    for x in (-.68, -.10, .50):
        b.box((x, 0.0, .43), (.095, .96, .065), "wood_walnut")
    # mast and cream sail
    b.tube((.03, 0.0, .38), (.03, 0.0, 2.35), .060, .036, 6, ["wood_walnut", "wood_honey", "wood_walnut"])
    sail = [(0.07, 2.25), (.79, .80), (.12, .68), (.10, 2.0)]
    b.face([(0.02, pt[0] - .04, pt[1]) for pt in sail], ["cream", "ivory_light", "ivory"], cell="cream")
    sail2 = [(.06, 2.15), (.09, .81), (-.40, 1.07), (-.97, 1.03)]
    b.face([(pt[0], -.02, pt[1]) for pt in sail2], ["ivory", "ivory_light", "cream"], cell="ivory")
    b.quad((-1.03, -.025, 1.04), (-.38, -.025, 1.05), (.05, -.025, .83), (.05, -.025, 1.08), cells=["ivory_light", "ivory", "cream"])
    b.tube((.03, -.07, 1.70), (-1.06, -.03, 1.08), .022, .016, 5, "wood_walnut")
    return b


def add_penguin(build_lib, materials, collection, name, location, rotation_z=0.0, scale=1.0, holding="none"):
    """A faceted navy-backed penguin with white bib, orange feet and optional pole or heart flag."""
    from mathutils import Euler
    parts = []
    # body: stacked faceted ellipsoids via manually lofted rings
    def build_parts(cast):
        navy = materials["navy"] if cast is None else None
        # body and head are one continuous tapered capsule
        rings = []
        for z, rx, ry, oy in [(-.37, .155, .15, .0), (-.31, .25, .235, -.005), (-.08, .31, .265, -.010),
                              (.18, .30, .265, -.035), (.43, .25, .235, -.055), (.65, .175, .175, -.075),
                              (.82, .145, .145, -.085), (.94, .075, .085, -.09), (.97, .025, .03, -.09)]:
            ring = []
            for i in range(8):
                a = 2 * math.pi * i / 8 + .2
                ring.append((math.cos(a) * rx, math.sin(a) * ry + oy, z))
            rings.append(ring)
        # material slots: 0 navy, 1 ivory, 2 orange, 3 blue accent
        for ri in range(len(rings) - 1):
            a, c = rings[ri], rings[ri + 1]
            for i in range(8):
                nxt = (i + 1) % 8
                # front faces local -Y: indices around 5-6 -> white belly from lower chin to lower torso
                mid_a = Vector(a[i]).lerp(Vector(a[nxt]), .5)
                mid_c = Vector(c[i]).lerp(Vector(c[nxt]), .5)
                angle_c = math.atan2(mid_c.y + .02, mid_c.x)
                is_front = -2.62 < angle_c < -.52
                mat = 1 if (is_front and -.40 < c[0][2] < .72 and ri < 7) else 0
                if ri >= 7:
                    mat = 0
                if ri == 0:
                    mat = 0
                cast.quad(a[i], a[nxt], c[nxt], c[i], cell=mat)
        # flippers as tapered flattened tetrahedral prisms
        for sign in (-1, 1):
            base = Vector((sign * .27, -.01, .33))
            mid = Vector((sign * (.39 + (.10 if sign > 0 and holding == "fish" else 0)), -.06, .08))
            tip = Vector((sign * (.37 + (.14 if sign > 0 and holding == "fish" else 0)), -.11 + (.10 if holding == "flag" else .0), -.20 + (.13 if holding == "flag" else 0)))
            w = .085
            for tri in [(base + Vector((0, w, 0)), base - Vector((0, w, 0)), mid + Vector((0, w * .4, 0))),
                        (base - Vector((0, w, 0)), mid - Vector((0, w * .4, 0)), mid + Vector((0, w * .4, 0))),
                        (mid + Vector((0, w * .4, 0)), mid - Vector((0, w * .4, 0)), tip)]:
                cast.tri(*tri, cell=0)
                cast.tri(*tri[::-1], cell=0)
        # feet
        for sign in (-1, 1):
            cast.ico_rock((sign * .16, -.20, -.365), (.12, .18, .048), 1, 2, random.Random(555), noise=.04)
        # eyes
        for sign in (-1, 1):
            cast.ico_rock((sign * .076, -.219, .79), (.027, .019, .027), 1, 0, random.Random(556), noise=.0)
        # small pointed beak
        cast.tube((0.0, -.223, .755), (0.0, -.372, .710), .065, .018, 5, 2, cap=True)
        if holding in ("fish", "flag"):
            hand = Vector((.39, -.08, .106))
            if holding == "fish":
                cast.tube((.34, -.04, .15), (.56, .22, .52), .026, .021, 5, 0)
                cast.tube((.56, .22, .52), (.96, .73, .89), .021, .012, 5, 0)
                cast.tube((.96, .73, .89), (1.42, 1.19, .99), .012, .006, 5, 0)
                # line and bobber
                cast.tube((1.42, 1.19, .99), (1.42, 1.19, -.50), .007, .007, 4, 1)
                cast.ico_rock((1.42, 1.19, -.50), (.05, .05, .038), 1, 2, random.Random(557), noise=.0)
                cast.ico_rock((1.42, 1.19, -.465), (.035, .035, .034), 1, 1, random.Random(558), noise=.0)
            else:
                # waving right flipper with a thin pole and heart flag
                cast.tube((.38, -.09, .12), (.48, -.11, .64), .028, .020, 5, 0)
                cast.tube((.48, -.11, .64), (.56, -.13, 1.23), .020, .014, 5, 1)
                # flag cloth: pale pink diamond polygon, facing camera
                cx, cz = .78, 1.24
                cloth = [(cx, -.14, cz), (cx + .27, -.15, cz + .20), (cx + .44, -.16, cz - .02),
                         (cx + .22, -.16, cz - .23), (cx - .24, -.14, cz - .04)]
                cast.face(cloth, cell=4)
                # tiny red heart: two lobes + tapered point made from coral triangles
                for sign in (-1, 1):
                    cast.ico_rock((cx + .18 + sign * .055, -.175, cz - .02), (.058, .016, .060), 1, 5, random.Random(559), noise=.0)
                cast.tri((cx + .14, -.19, cz - .035), (cx + .31, -.19, cz - .035), (cx + .185, -.19, cz - .14), cell=5)
                cast.tri((cx + .14, -.165, cz - .035), (cx + .31, -.165, cz - .035), (cx + .185, -.165, cz - .14), cell=5)

    class Cast:
        def __init__(self):
            self.faces = []
            self.verts = []
            self.cells = []
            self._tube_rings = []
        def _append(self, pts, cell):
            idx = len(self.verts)
            self.verts.extend([tuple(p) for p in pts])
            self.faces.append(tuple(range(idx, idx + len(pts))))
            self.cells.append(cell)
        def quad(self, a, c, d, e, cell): self._append([a, c, d, e], cell)
        def tri(self, a, c, d, cell): self._append([a, c, d], cell)
        def face(self, points, cell): self._append(points, cell)
        def tube(self, p0, p1, radius0, radius1, sides, cell, cap=True, twist=0.0):
            p0, p1 = Vector(p0), Vector(p1)
            axis = (p1 - p0)
            if axis.length < 1e-7:
                return
            axis.normalize()
            up = Vector((0, 0, 1)) if abs(axis.z) < .95 else Vector((1, 0, 0))
            side = axis.cross(up).normalized()
            other = axis.cross(side).normalized()
            lower, upper = [], []
            for i in range(sides):
                angle = 2 * math.pi * i / sides + twist
                direction = side * math.cos(angle) + other * math.sin(angle)
                lower.append(p0 + direction * radius0)
                upper.append(p1 + direction * radius1)
            for i in range(sides):
                j = (i + 1) % sides
                self.quad(lower[i], lower[j], upper[j], upper[i], cell)
            if cap:
                self.face(list(reversed(lower)), cell)
                self.face(upper, cell)
        def ico_rock(self, center, radii, subdivisions, mat_index, rng, noise=.0):
            # use an eight-sided capsule for compact low-poly eyes and feet
            base = Vector(center)
            if radii[2] < .06:
                n = 8
                for i in range(n):
                    a = 2 * math.pi * i / n
                    a2 = 2 * math.pi * (i + 1) / n
                    p = [base + Vector((math.cos(a) * radii[0], math.sin(a) * radii[1], .01)), base + Vector((math.cos(a2) * radii[0], math.sin(a2) * radii[1], .01)),
                         base + Vector((math.cos(a2) * radii[0] * .5, math.sin(a2) * radii[1] * .5, radii[2]*1.3))]
                    self.tri(*p, cell=mat_index)
                    self.quad(p[0], p[1], base + Vector((math.cos(a2) * radii[0] * .65, math.sin(a2) * radii[1] * .65, radii[2]*.5)), base + Vector((math.cos(a) * radii[0] * .65, math.sin(a) * radii[1] * .65, radii[2]*.5)), mat_index)
            else:
                n = 6
                bv = [base + Vector((0, -.05, 0))] + [base + Vector((math.cos(2*math.pi*i/n) * radii[0], math.sin(2*math.pi*i/n) * radii[1], .0)) for i in range(n)] + [base + Vector((0, 0, radii[2]))]
                for i in range(n):
                    j = (i + 1) % n
                    self.tri(bv[0], bv[1+j], bv[1+i], mat_index)
                    self.tri(bv[i+1], bv[j+1], bv[7], mat_index)

    cast = Cast()
    build_parts(cast)
    import bpy
    mats = [materials["navy"], materials["ivory_flat"], materials["orange"], materials["blue"], materials["pink_cloth"], materials["red_heart"]]
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(cast.verts, [], cast.faces)
    mesh.update(calc_edges=True)
    for mat in mats:
        mesh.materials.append(mat)
    for poly, cell in zip(mesh.polygons, cast.cells):
        poly.use_smooth = False
        poly.material_index = cell
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = (0, 0, rotation_z) if isinstance(rotation_z, (int, float)) else rotation_z
    obj.scale = (scale, scale, scale)
    obj["assembly_role"] = "background_character"
    return obj


def make_torch(build_lib_materials, collection, location):
    """Faceted stone torch with emissive flame; returns created objects."""
    import bpy
    from lighthouse_build_lib import make_flat_material
    b = MeshBuilder(601)
    rng = random.Random(601)
    b.ico_rock((0, 0, .045), (.23, .23, .085), 2, ["stone_gray", "ivory", "stone_dark", "ivory_rose"], rng, noise=.11, flat_bottom=-.72)
    b.tube((0, 0, .03), (-.02, .01, .48), .095, .083, 6, ["stone_gray", "sandstone", "ivory_rose", "ivory"])
    b.box((0, 0, .50), (.23, .23, .075), "ivory")
    b.box((0, 0, .185), (.16, .16, .065), "ivory_light")
    stone_mat = bpy.data.materials.new("E_torch_stone")
    stone_mat.use_nodes = True
    bsdf = stone_mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (.30, .26, .25, 1)
    bsdf.inputs["Roughness"].default_value = .76
    mesh = bpy.data.meshes.new("E_torch_stone_mesh")
    mesh.from_pydata(b.verts, [], b.faces)
    mesh.update(calc_edges=True)
    mesh.materials.append(stone_mat)
    for p in mesh.polygons:
        p.use_smooth = False
    obj = bpy.data.objects.new("E_torch_stone", mesh)
    collection.objects.link(obj)
    obj.location = location
    # faceted flame: double cone, orange outside with yellow core
    flame_outer = bpy.data.meshes.new("E_flame_outer_mesh")
    flame_outer.from_pydata(
        [(0, 0, .47), (-.10, .02, .565), (.09, .04, .59), (.06, -.07, .55), (-.065, -.06, .575), (-.03, .06, .64), (.035, .02, .61), (.025, -.015, .86)],
        [], [(0, 2, 1), (0, 3, 2), (0, 1, 3), (1, 4, 3), (1, 2, 4), (2, 5, 4), (2, 6, 5), (5, 6, 7), (6, 3, 7), (3, 4, 7), (4, 5, 7)])
    flame_outer.update(calc_edges=True)
    mat_o = make_flat_material("E_flame_outer", (.95, .24, .018), roughness=.4, emission=(1.0, .15, .02), emission_strength=2.1)
    flame_outer.materials.append(mat_o)
    outer = bpy.data.objects.new("E_flame_outer", flame_outer)
    collection.objects.link(outer)
    outer.location = location
    flame_inner = bpy.data.meshes.new("E_flame_inner_mesh")
    flame_inner.from_pydata([(0, 0, .53), (-.06, .015, .61), (.055, .025, .625), (.035, -.045, .605), (0, -.01, .77)], [],
                           [(0, 2, 1), (0, 3, 2), (0, 1, 3), (1, 2, 4), (2, 3, 4), (3, 1, 4)])
    flame_inner.update(calc_edges=True)
    mat_i = make_flat_material("E_flame_inner", (1.0, .73, .21), roughness=.35, emission=(1.0, .56, .10), emission_strength=3.4)
    flame_inner.materials.append(mat_i)
    inner = bpy.data.objects.new("E_flame_inner", flame_inner)
    collection.objects.link(inner)
    inner.location = location
    return obj, outer, inner


def make_simple_flower(collection, name, location, petal_material, stem_material, scale=1.0, seed=901):
    import bpy
    rng = random.Random(seed)
    b = MeshBuilder(seed)
    b.tube((0, 0, 0), (.025, .015, .23), .024, .012, 5, "moss")
    for i in range(6):
        a = i * 2 * math.pi / 6 + rng.uniform(-.15, .15)
        b_pt = Vector((0, 0, .0))
        c = Vector((math.cos(a) * .08, math.sin(a) * .08, .075 + (i % 2) * .02))
        d = Vector((math.cos(a) * .15, math.sin(a) * .15, .035))
        e = Vector((math.cos(a + .7) * .08, math.sin(a + .7) * .08, .02))
        b.quad(b_pt, c, d, e, ["forest", "olive_shadow", "moss"], "side")
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(b.verts, [], b.faces)
    mesh.update(calc_edges=True)
    mesh.materials.append(stem_material)
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.location = location
    obj.scale = (scale, scale, scale)
    # petals as little faceted rosettes
    petals = []
    for i in range(5):
        a = 2 * math.pi * i / 5
        petals.append((math.cos(a) * .075, math.sin(a) * .075, .285))
    verts = [(0, 0, .25)] + petals + [(0, 0, .335), (.0, .0, .30)]
    faces = []
    for i in range(5):
        j = (i + 1) % 5
        faces.extend([(6, i + 1, j), (7, j, i + 1)])
    pm = bpy.data.meshes.new(name + "_petal_mesh")
    pm.from_pydata(verts, [], faces)
    pm.materials.append(petal_material)
    po = bpy.data.objects.new(name + "_petals", pm)
    po.location = location
    po.scale = (scale, scale, scale)
    collection.objects.link(po)
    return obj, po
