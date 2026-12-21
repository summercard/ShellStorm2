"""Procedural low-poly components derived from the Nano Banana 3 turnaround sheets."""

import math
import random

from mathutils import Vector, Euler

from lighthouse_build_lib import (
    MeshBuilder, SWATCH, ROOF_CELLS, ROOF_DARK_CELLS, STEP_TOP_CELLS,
    STEP_FRONT_CELLS, STEP_SIDE_CELLS, GRASS_CELLS, GRASS_TOP_CELLS,
    GRASS_DARK_CELLS, ROSE_CELLS, ROSE_MOSS_CELLS, SAND_CELLS,
    WOOD_TOP_CELLS, WOOD_SIDE_CELLS, WOOD_POST_CELLS,
    square_ring, ellipse_ring, regular_ring, extruded_profile_x,
    arch_points,
)


# 01 LIGHTHOUSE -----------------------------------------------------------------

def make_lighthouse():
    rng = random.Random(101)
    b = MeshBuilder(101)
    plinth = {
        "side": ["stone_gray", "stone_gray", "stone_dark", "ivory_rose", "ivory"],
        "top": ["ivory_light", "ivory", "stone_gray", "sandstone"],
        "bottom": "stone_dark",
    }
    b.box((0.0, 0.0, 0.15), (4.9, 4.6, 0.30), plinth)
    b.box((0.0, 0.0, 0.43), (4.28, 4.04, 0.26), {
        "side": ["ivory", "stone_gray", "ivory_rose", "ivory_light"],
        "top": ["ivory_light", "ivory", "cream", "stone_gray"],
        "bottom": "stone_dark",
    })
    b.box((0.0, 0.34, 0.595), (3.98, 3.34, 0.07), {
        "side": ["stone_gray", "ivory_rose", "ivory"],
        "top": ["ivory", "sandstone", "ivory_light", "stone_gray"],
        "bottom": "stone_dark",
    })

    wall_a = ["ivory", "ivory", "ivory_light", "ivory_rose", "cream", "ivory"]
    wall_b = ["ivory_light", "ivory", "ivory", "sandstone", "ivory_rose"]
    wall_c = ["ivory", "ivory_rose", "ivory_light", "ivory", "ivory"]
    wall_d = ["ivory_light", "ivory", "ivory_rose", "ivory", "cream"]
    belt = ["ivory", "sandstone", "ivory_rose", "ivory_light"]
    bands = [wall_a, wall_b, wall_c, wall_d, wall_a, belt, belt, wall_c, wall_d, wall_a, belt, belt, wall_b]
    specs = [
        (0.55, 1.70, 0.14), (1.10, 1.67, 0.14), (2.46, 1.555, 0.13),
        (3.72, 1.485, 0.14), (3.84, 1.63, 0.15), (4.06, 1.63, 0.15),
        (4.18, 1.39, 0.12), (5.56, 1.265, 0.105), (6.69, 1.30, 0.11),
        (6.94, 1.46, 0.12),
    ]
    rings = [square_ring(half, 0.0, 0.30, z, chamfer) for z, half, chamfer in specs]
    b.loft(rings, bands, None, None)
    b.face(rings[-1], "ivory_rose")
    # top cornice is partly seen under the eaves
    b.box((0.0, 0.30, 6.975), (2.88, 2.88, 0.08), {
        "side": ["ivory", "ivory_light", "ivory_rose"], "top": "ivory_rose", "bottom": "ivory_rose",
    })

    # sand-colored corner pilasters on the lower storey
    for side in (-1, 1):
        for offset in (-.09, .09):
            b.box((side * 1.425, -1.54 + offset, 2.00), (.25, .20, 2.78), {
                "front": ["sandstone", "sandstone", "ivory"], "top": "ivory_light",
                "bottom": "ivory_rose", "side": "sandstone", "left": "ivory_rose", "right": "ivory_rose", "back": "ivory_rose",
            })
            b.box((side * 1.425, -1.56, 3.47), (.34, .26, .16), {
                "side": ["sandstone", "ivory", "ivory_light"], "top": "ivory_light", "bottom": "ivory_rose", "front": "ivory",
            })
    for side in (-1, 1):
        b.box((side * 1.53, -1.36, 1.26), (.19, .30, .30), {
            "side": ["ivory", "sandstone", "ivory_rose"], "top": "ivory_light", "bottom": "ivory_rose",
        })
        b.box((side * 1.50, -1.39, .80), (.24, .34, .24), {
            "side": ["ivory_light", "ivory", "sandstone"], "top": "ivory", "bottom": "ivory_rose",
        })

    # hand-cut mottled blocks on the front and side faces
    def wall_half(z):
        for index in range(len(specs) - 1):
            z0, h0, _ = specs[index]
            z1, h1, _ = specs[index + 1]
            if z0 <= z <= z1:
                return h0 + (h1 - h0) * (z - z0) / (z1 - z0)
        return specs[-1][1]

    accents = ["ivory_light", "ivory_rose", "sandstone", "ivory_light", "ivory", "sandstone"]
    for face in ("front", "right", "left"):
        for _ in range(24):
            z = rng.uniform(.82, 6.45)
            if 3.72 < z < 4.25:
                continue
            h = wall_half(z)
            usable = max(.15, h - .32)
            along = rng.uniform(-usable, usable)
            width = rng.uniform(.11, .30)
            height = rng.uniform(.065, .14)
            color = rng.choice(accents)
            if face == "front":
                b.box((along, -h - .006 + (.30 if False else 0.0), z), (width, .036, height), {
                    "top": color, "bottom": "ivory_rose", "front": color,
                    "side": color, "left": color, "right": color, "back": color,
                })
            elif face == "right":
                b.box((h + .006, along + .30, z), (.038, width, height), {
                    "top": color, "bottom": "ivory_rose", "front": color,
                    "side": color, "left": color, "right": color, "back": color,
                })
            else:
                b.box((-h - .006, -along + .30, z), (.038, width, height), {
                    "top": color, "bottom": "ivory_rose", "front": color,
                    "side": color, "left": color, "right": color, "back": color,
                })

    # entrance steps
    for index, (width, y, ztop, depth) in enumerate([(1.24, -2.51, .43, .39), (1.38, -2.82, .30, .28), (1.52, -3.08, .17, .28)]):
        b.box((0.0, y, ztop * .5), (width, depth, ztop), {
            "top": ["stone_gray", "ivory", "ivory_light"], "front": ["ivory", "stone_gray", "ivory_light"],
            "side": ["stone_gray", "ivory_rose", "ivory"], "bottom": "stone_dark", "back": "stone_dark",
        })

    # arched timber door and arch voussoirs
    door_bottom = .60
    door_width, spring, total = .86, 1.12, 1.62
    arch = arch_points(door_width, spring, total, 8)
    door_y = -1.672
    b.face([(x, door_y, door_bottom + z) for x, z in arch], ["wood_honey", "wood_gold"], cell="wood_honey")
    for index in range(9):
        angle0 = math.pi * index / 9 - .05
        angle1 = math.pi * (index + 1) / 9 + .02
        inner, outer = .46, .625 + rng.uniform(-.015, .025)
        zc = door_bottom + spring
        pts = []
        for angle, radius in ((angle0, outer), (angle1, outer), (angle1, inner), (angle0, inner)):
            pts.append(Vector((radius * math.cos(angle), -1.758 + rng.uniform(-.018, .022), zc + radius * math.sin(angle))))
        color = rng.choice(["ivory_light", "ivory", "sandstone", "cream", "ivory_rose"])
        b.quad(pts[0], pts[1], pts[2], pts[3], cell=color)
        b.quad(pts[0] + Vector((0, .075, 0)), pts[3] + Vector((0, .075, 0)), pts[2] + Vector((0, .075, 0)), pts[1] + Vector((0, .075, 0)), cell="ivory_rose")
        b.quad(pts[0], pts[0] + Vector((0, .075, 0)), pts[1] + Vector((0, .075, 0)), pts[1], cell="ivory")
        b.quad(pts[1], pts[1] + Vector((0, .075, 0)), pts[2] + Vector((0, .075, 0)), pts[2], cell="ivory_light")
    for side in (-1, 1):
        for block in range(4):
            z = door_bottom + .11 + block * .285
            b.box((side * (.43 + .095), -1.71, z), (.19 + rng.uniform(-.015, .02), .16, .275), {
                "front": ["ivory", "sandstone", "ivory_light", "cream"], "top": "ivory_light",
                "bottom": "ivory_rose", "side": "ivory_rose", "left": "ivory_rose", "right": "ivory_rose", "back": "ivory_rose",
            })
        # threshold blocks with a pale top edge
        b.box((side * .57, -2.10, .625), (.30, .24, .15), {
            "top": ["sandstone", "ivory_light"], "side": ["sandstone", "ivory_rose"], "front": "sandstone", "bottom": "stone_dark",
        })
    for split in (-.145, .145):
        b.box((split, door_y - .012, door_bottom + .79), (.032, .03, 1.48), {
            "top": "wood_walnut", "bottom": "wood_walnut", "front": "wood_walnut", "side": "wood_walnut",
            "left": "wood_walnut", "right": "wood_walnut", "back": "wood_walnut",
        })
    for line_x in (-.29, .29):
        b.box((line_x, door_y - .020, door_bottom + .79), (.018, .028, 1.39), {
            "top": "wood_walnut", "bottom": "wood_walnut", "front": "wood_walnut", "side": "wood_walnut",
            "left": "wood_walnut", "right": "wood_walnut", "back": "wood_walnut",
        })
    for z in (.86, 1.38, 1.91):
        b.box((0.0, door_y - .017, z), (.78, .025, .047), {
            "top": "wood_walnut", "bottom": "wood_walnut", "front": "wood_walnut", "side": "wood_walnut",
            "left": "wood_walnut", "right": "wood_walnut", "back": "wood_walnut",
        })
    for x in (-.105, .105):
        ring_center = Vector((x, door_y - .034, 1.44))
        for i in range(8):
            t0, t1 = 2 * math.pi * i / 8, 2 * math.pi * (i + 1) / 8
            p = [ring_center + Vector((math.cos(a) * .045, 0, math.sin(a) * .060)) for a in (t0, t1)]
            b.tube(p[0], p[1], .018, .018, 5, "wood_walnut")

    # slit windows on three faces
    def arched_window(center_x, y, zcenter, width, height, facing="front"):
        half = width * .5
        z0 = zcenter - height * .5
        spring_z = zcenter + height * .5 - width * .55
        shape = [(-half, z0), (half, z0), (half, spring_z), (half * .72, spring_z + width * .24),
                 (0, spring_z + width * .56), (-half * .72, spring_z + width * .24), (-half, spring_z)]
        if facing == "front":
            b.face([(center_x + x, y, z) for x, z in shape], cell="wood_walnut")
            b.box((center_x, y + .035, spring_z + width * .12), (width + .24, .13, .10), {
                "front": ["ivory_rose", "sandstone", "ivory"], "top": "ivory_light", "bottom": "sandstone",
                "side": "ivory_rose", "left": "ivory", "right": "ivory", "back": "ivory_rose",
            })
            b.box((center_x, y + .04, z0 - .075), (width + .23, .17, .11), {
                "front": "stone_gray", "top": ["stone_gray", "ivory_rose"], "bottom": "ivory_rose",
                "side": "ivory_rose", "left": "ivory", "right": "ivory", "back": "ivory_rose",
            })
        elif facing == "right":
            b.face([(x, center_x + y, z) for x, z in shape], cell="wood_walnut")
            b.box((y - .035, center_x + .03, spring_z + width * .12), (.13, width + .24, .10), {
                "right": "ivory_rose", "top": "ivory_light", "bottom": "sandstone", "front": "ivory", "back": "ivory", "left": "ivory_rose",
            })
            b.box((y - .04, center_x + .04, z0 - .075), (.17, width + .23, .11), {
                "right": "stone_gray", "top": ["stone_gray", "ivory_rose"], "bottom": "ivory_rose", "front": "ivory", "back": "ivory", "left": "ivory_rose",
            })
        else:
            b.face([(x, center_x + y, z) for x, z in shape], cell="wood_walnut")
    arched_window(.10, -1.279, 5.22, .285, .86, "front")
    arched_window(-.12, 1.282, 5.03, .235, .76, "right")
    arched_window(.32, -1.282, 5.04, .235, .76, "left")
    # narrow cracks drawn as small dark chips
    for _ in range(5):
        z = rng.uniform(1.15, 3.30)
        x = rng.uniform(-.95, .95)
        h = wall_half(z)
        b.box((x, -h - .015, z), (rng.uniform(.05, .12), .024, rng.uniform(.04, .11)), {
            "front": ["ivory_rose", "plum", "ivory_rose"], "side": "ivory_rose", "top": "ivory_rose",
            "left": "ivory_rose", "right": "ivory_rose", "bottom": "ivory_rose", "back": "ivory_rose",
        })

    # terracotta hip roof with faceted overhang and thick hip ridges
    eave = square_ring(1.83, 0.0, 0.30, 6.99, 0.0)
    shoulder = square_ring(1.22, 0.0, 0.30, 7.72, 0.0)
    upper = square_ring(.56, 0.0, 0.30, 8.36, 0.0)
    tip = square_ring(.065, 0.0, 0.30, 8.98, 0)
    roof_palettes = [ROOF_CELLS, ROOF_DARK_CELLS, ["roof_orange", "roof_red", "roof_orange", "roof_red"]]
    roof_sides = len(eave)
    for level, (lower, higher) in enumerate(((eave, shoulder), (shoulder, upper), (upper, tip))):
        for side in range(roof_sides):
            nxt = (side + 1) % roof_sides
            facet = roof_palettes[level]
            cell = rng.choice(facet)
            # diagonal split makes two slightly different painted clay planes
            if (side + level) % 2 == 0:
                b.tri(lower[side], lower[nxt], higher[nxt], cell=cell)
                b.tri(lower[side], higher[nxt], higher[side], cells=facet)
            else:
                b.quad(lower[side], lower[nxt], higher[nxt], higher[side], cells=facet)
    for side in range(roof_sides):
        nxt = (side + 1) % roof_sides
        b.tube(eave[side], shoulder[side], .066, .055, 5, "roof_dark")
        b.tube(shoulder[side], upper[side], .055, .043, 5, "roof_red")
        b.tube(upper[side], tip[side], .043, .025, 5, "roof_orange")
    # eave frieze and underside ring
    under_a = square_ring(1.48, 0.0, .30, 6.86, 0.0)
    b.loft([under_a, eave], ["roof_dark"])
    # rows of small clay shingle lips on all four roof faces
    for side in range(roof_sides):
        nxt = (side + 1) % roof_sides
        for row, zc in enumerate((7.19, 7.51, 7.84, 8.16, 8.48)):
            a = eave[side].lerp(eave[nxt], .09)
            c = eave[side].lerp(eave[nxt], .91)
            if row < 3:
                a2 = shoulder[side].lerp(shoulder[nxt], .04)
                c2 = shoulder[side].lerp(shoulder[nxt], .96)
                on_lower = True
            else:
                a2 = upper[side].lerp(upper[nxt], .0)
                c2 = upper[side].lerp(upper[nxt], 1.0)
                on_lower = False
            # project matching interpolation weights on adjacent roof generation
            if row == 0:
                p_a, p_c = a.lerp(shoulder[side], .22), c.lerp(shoulder[nxt], .22)
            elif row == 1:
                p_a, p_c = eave[side].lerp(shoulder[side], .50), eave[nxt].lerp(shoulder[nxt], .50)
            elif row == 2:
                p_a, p_c = eave[side].lerp(shoulder[side], .82), eave[nxt].lerp(shoulder[nxt], .82)
            elif row == 3:
                p_a, p_c = shoulder[side].lerp(upper[side], .63), shoulder[nxt].lerp(upper[nxt], .63)
            else:
                p_a, p_c = shoulder[side].lerp(upper[side], .80), shoulder[nxt].lerp(upper[nxt], .80)
            out = Vector((p_a.x + p_c.x, p_a.y + p_c.y - 1.2, 0.0))
            # push slightly along face normal; faces point away from center (0,.30)
            mid = (p_a + p_c) * .5
            normal = Vector((mid.x, mid.y - .30, .47)).normalized() * .032
            pa2, pc2 = p_a + normal, p_c + normal
            # narrow terracotta lip, open toward the eave
            b.quad(pa2, pc2, pc2 + Vector((0, 0, -.035)) + normal * .35, pa2 + Vector((0, 0, -.035)) + normal * .35, cell="roof_dark")
            b.quad(pa2, pa2 + Vector((0, 0, -.035)) + normal * .35, pc2 + Vector((0, 0, -.035)) + normal * .35, pc2, cell="roof_dark")

    return b


# 02 FLOOR TILES ----------------------------------------------------------------

def _faceted_tile(seed, width, depth, stone_height, cap_height, palette, top_threshold=0.48, chipped_corner=False):
    rng = random.Random(seed)
    b = MeshBuilder(seed)
    hw, hd = width * .5, depth * .5
    def rect(halfw, halfd, ratio, z, jitter=0.0):
        hx, hy = halfw * ratio, halfd * ratio
        raw = [(-hx + .14, -hy), (hx - .14, -hy), (hx, -hy + .14), (hx, hy - .14),
               (hx - .14, hy), (-hx + .14, hy), (-hx, hy - .14), (-hx, -hy + .14)]
        return [Vector((x + rng.uniform(-jitter, jitter), y + rng.uniform(-jitter, jitter), z + rng.uniform(-.018, .02))) for x, y in raw]
    lower = rect(hw, hd, .94, 0.0, .018)
    mid = rect(hw, hd, 1.0, stone_height * .54, .022)
    shoulder = rect(hw, hd, .985, stone_height, .028)
    lower_band = [["rose_pink", "rose_shadow", "rose_light"], ["rose_shadow", "rose_pink"], ["sandstone", "rose_light", "rose_pink"], ["rose_shadow", "plum"]]
    if palette == "rose":
        sides = [
            ["rose_pink", "rose_shadow", "rose_light", "sandstone"],
            ["rose_shadow", "rose_pink", "rose_pink", "rose_light"],
            ["plum", "rose_shadow", "rose_shadow", "rose_pink"],
        ]
    elif palette == "stone":
        sides = [
            ["stone_gray", "ivory_rose", "sandstone"],
            ["stone_dark", "stone_gray", "ivory_rose"],
            ["stone_dark", "stone_gray", "stone_gray"],
        ]
    else:
        sides = [
            ["rose_pink", "rose_shadow", "rose_pink", "sandstone"],
            ["rose_shadow", "rose_pink", "rose_light", "rose_pink"],
            ["moss", "olive_shadow", "grass", "rose_shadow"],
        ]
    b.loft([lower, mid], [sides[0]], None, None)
    b.loft([mid, shoulder], [sides[1]], None, None)
    lip = rect(hw, hd, 1.008, stone_height + cap_height * .30, .024)
    cap = rect(hw, hd, .955, stone_height + cap_height, .026)
    if chipped_corner:
        for ring in (shoulder, lip, cap):
            ring[2].x -= rng.uniform(.06, .14)
            ring[2].y += rng.uniform(.02, .11)
            ring[2].z -= .06
    b.loft([shoulder, lip], [sides[2]], None, None)
    b.loft([lip, cap], [["grass", "grass_lime", "grass", "moss", "olive_shadow"]], None, None)
    # raised faceted crown gives the slab a hand-cut mossy top
    inner = []
    crown_z = stone_height + cap_height + .075
    for index, point in enumerate(cap):
        inner.append(Vector((point.x * .53 + rng.uniform(-.05, .05), point.y * .53 + rng.uniform(-.05, .05), crown_z + rng.uniform(-.035, .04))))
    center = Vector((rng.uniform(-.05, .05), rng.uniform(-.05, .05), crown_z + .015))
    top_palette = ["grass", "grass_lime", "grass", "moss", "olive_shadow"]
    for i in range(len(cap)):
        nxt = (i + 1) % len(cap)
        # outer lip gets patchy mossy grass; the center is warmer sunlit grass
        b.tri(cap[i], cap[nxt], inner[nxt], cells=["grass", "moss", "grass", "grass_lime"])
        b.tri(cap[i], inner[nxt], inner[i], cells=["grass", "grass", "moss", "olive_shadow"])
        b.tri(inner[i], inner[nxt], center, cells=["grass", "grass_lime", "grass", "grass"])
    return b


def make_tile_grass():
    return _faceted_tile(211, 2.2, 2.2, .39, .16, "grass")


def make_tile_rose_edge():
    return _faceted_tile(212, 2.2, 2.05, .63, .17, "rose", chipped_corner=False)


def make_tile_corner():
    return _faceted_tile(213, 2.2, 2.2, .56, .17, "rose", chipped_corner=True)


def make_flagstone():
    rng = random.Random(218)
    b = MeshBuilder(218)
    rings = [square_ring(.50, 0.0, 0.0, .0, .13), square_ring(.55, 0.0, 0.0, .12, .14),
             square_ring(.48, 0.0, 0.0, .145, .13)]
    for ring in rings:
        for point in ring:
            point.z += rng.uniform(-.012, .012)
            point.x += rng.uniform(-.02, .02)
            point.y += rng.uniform(-.02, .02)
    b.loft(rings, [["stone_gray", "ivory", "sandstone", "stone_gray"], ["ivory", "stone_gray", "ivory_light"]], None, None)
    b.face(rings[-1], ["sandstone", "stone_gray", "ivory", "ivory_rose"], cell="sandstone")
    return b


# 03 STONE STEPS ----------------------------------------------------------------

def make_stone_steps(steps=17, width=1.84, rise=0.119, run=0.286):
    rng = random.Random(33)
    b = MeshBuilder(33)
    depth = steps * run + .12
    height = steps * rise
    left = -depth * .5
    back = depth * .5
    inner_half = width * .5
    for index in range(steps):
        y0 = left + index * run
        slab_depth = back - y0
        z0, z1 = index * rise, (index + 1) * rise
        cells = {
            "top": STEP_TOP_CELLS,
            "front": STEP_FRONT_CELLS,
            "side": STEP_SIDE_CELLS,
            "bottom": "stone_dark", "back": "stone_dark",
            "left": "ivory_rose", "right": "ivory_rose",
        }
        b.box((rng.uniform(-.012, .012), y0 + slab_depth * .5, (z0 + z1) * .5),
              (width + rng.uniform(-.025, .025), slab_depth + .014, z1 - z0 + .008), cells)
    side_thick = .235
    profile = [(-depth * .5 - .06, .0), (back + .04, .0), (back + .04, height + .13),
               (-depth * .5 + .03, rise + .11)]
    for sign in (-1, 1):
        if sign < 0:
            x0, x1 = -inner_half - side_thick, -inner_half + .004
        else:
            x0, x1 = inner_half - .004, inner_half + side_thick
        extruded_profile_x(b, profile, x0, x1, ["ivory", "ivory_rose", "stone_gray", "ivory_light", "stone_gray"], ["ivory", "stone_gray", "ivory_light"])
        slope_angle = math.atan2(height + .02, depth)
        for block in range(6):
            t = (block + .5) / 6
            y = left + t * depth
            z = .11 + t * height + rise * .62
            b.box((sign * (inner_half + side_thick * .5), y + .015, z), (side_thick + .055, depth / 6 - .02, .105),
                  {"top": ["ivory_light", "ivory", "stone_gray", "cream"], "front": "stone_gray", "back": "stone_gray",
                   "side": ["ivory_rose", "stone_gray", "ivory"], "left": ["ivory", "stone_gray"], "right": ["ivory_rose", "ivory"], "bottom": "ivory_rose"},
                  rotation=(slope_angle, 0.0, 0.0))
    # a few thick stone blocks on the outer cheeks
    for sign in (-1, 1):
        for index, t in enumerate((.16, .43, .73)):
            y = left + t * depth
            z = .025 + (.20 + t * height) * .50
            b.box((sign * (inner_half + side_thick + .006), y, z), (.055, depth * rng.uniform(.16, .22), height * rng.uniform(.22, .31)), {
                "side": ["ivory", "sandstone", "ivory_light", "ivory_rose", "stone_gray"],
                "top": "ivory_light", "bottom": "ivory_rose", "front": "ivory_rose", "back": "ivory_rose",
                "left": ["ivory", "stone_gray"], "right": ["ivory", "ivory_rose"],
            }, rotation=(math.atan2(height, depth) * .45, 0.0, 0.0))
    return b


# 04 GRASS ----------------------------------------------------------------------

def make_grass_tuft(seed=41, height=.58, spread=.275, blades=9):
    rng = random.Random(seed)
    b = MeshBuilder(seed)
    b.grass_tuft(height=height, spread=spread, blades=blades, rng=rng)
    return b


def make_moss_clump(seed=42):
    rng = random.Random(seed)
    b = MeshBuilder(seed)
    b.ico_rock((0.0, 0.0, .12), (.33, .28, .19), 1, ["moss", "grass", "grass", "olive_shadow", "forest"], rng,
               noise=.14, top_cells=["grass_lime", "grass", "moss"], top_probability=.85, flat_bottom=-.10)
    return b


# 05 ROCKS ----------------------------------------------------------------------

def make_rock_pink_large():
    b = MeshBuilder(51)
    rng = random.Random(51)
    b.ico_rock((0.0, 0.0, .76), (.86, .78, .96), 2, ["rose_pink", "rose_pink", "rose_shadow", "rose_light", "rose_pink", "plum"], rng,
               noise=.19, top_cells=["moss", "grass", "moss", "olive_shadow"], top_probability=.32, moss=True,
               flat_bottom=-.82, rotation=(0.04, .09, .25))
    return b


def make_rock_pink_small():
    b = MeshBuilder(52)
    rng = random.Random(52)
    b.ico_rock((0.0, 0.0, .32), (.49, .44, .50), 1, ["rose_pink", "rose_shadow", "rose_light", "rose_pink", "plum"], rng,
               noise=.16, top_cells=["moss", "rose_light"], top_probability=.22, moss=True, flat_bottom=-.64)
    return b


def make_rock_gray_boulder():
    b = MeshBuilder(53)
    rng = random.Random(53)
    b.ico_rock((0.0, 0.0, .46), (.72, .58, .57), 2, ["stone_gray", "stone_gray", "ivory_rose", "sandstone", "stone_dark"], rng,
               noise=.16, top_cells=["moss", "olive_shadow", "moss", "grass"], top_probability=.50, moss=True,
               flat_bottom=-.80, rotation=(.04, -.06, .33))
    # chipped angular pedestal under the boulder
    b.ico_rock((-.14, .09, .22), (.76, .59, .31), 1, ["sandstone", "stone_gray", "ivory_rose", "sandstone"], rng, noise=.12, flat_bottom=-.70)
    return b


def make_rock_shard():
    b = MeshBuilder(54)
    rng = random.Random(54)
    b.ico_rock((0.0, 0.0, .21), (.56, .42, .30), 1, ["stone_gray", "ivory_light", "sandstone", "stone_gray", "ivory_rose"], rng,
               noise=.18, top_cells=["ivory_light", "sand", "stone_gray"], top_probability=.45, flat_bottom=-.70, rotation=(.02, 0, -.26))
    return b


# 06 STONE PILLAR ---------------------------------------------------------------

def make_stone_pillar():
    rng = random.Random(61)
    b = MeshBuilder(61)
    b.box((0.0, 0.0, .15), (1.49, 1.47, .30), {
        "side": ["stone_gray", "ivory_rose", "sandstone", "stone_gray"], "top": ["ivory_light", "stone_gray", "ivory"],
        "bottom": "stone_dark", "front": ["stone_gray", "ivory_rose"], "right": ["stone_gray", "ivory_rose"],
    })
    blocks = [
        (.30, .93, .44, .438, .03), (.95, 1.68, .415, .405, -.02), (1.69, 2.43, .402, .394, .015), (2.44, 3.13, .396, .426, -.025),
    ]
    for index, (z0, z1, h0, h1, shift) in enumerate(blocks):
        base = []
        top = []
        for point in square_ring(1.0, 0.0, 0.0, 0.0, .14):
            nx, ny = point.x, point.y
            scale = rng.uniform(-.025, .025)
            base.append(Vector((nx * h0 + shift + nx * scale, ny * h0 + .02 * index + ny * scale, z0 + rng.uniform(-.012, .015))))
            ztop = z1 + rng.uniform(-.045, .04)
            if index == 3 and ny < -.8:
                ztop -= .095
            if index == 3 and nx > .8:
                ztop += .035
            top.append(Vector((nx * h1 + shift + nx * scale * .5, ny * h1 + .02 * index + ny * scale * .5, ztop)))
        wall = [["ivory", "ivory_light", "ivory", "sandstone", "cream", "ivory_rose"], ["ivory_light", "ivory", "ivory_rose", "ivory", "sandstone"], ["ivory", "ivory_light", "ivory_rose", "ivory"], ["ivory", "ivory_light", "ivory_rose", "cream"]]
        b.loft([base, top], [wall[index]], wall[index] if index == 3 else None, None)
        # small chipped inset seams / dark crack lines
        if index in (0, 1, 2):
            x = rng.choice([-.2, .04, .22])
            b.box((x, -h1 + .00, z1 - .03), (rng.uniform(.06, .15), .027, .035), {
                "front": ["plum", "rose_shadow", "ivory_rose"], "top": "ivory_rose", "bottom": "ivory_rose", "side": "ivory_rose",
                "left": "ivory_rose", "right": "ivory_rose", "back": "ivory_rose",
            })
    # accent blocks / cracks
    for z, x, w in [(1.09, -.19, .18), (2.12, .07, .25), (2.79, .16, .16), (1.48, .18, .19)]:
        b.box((x, -.425, z), (w, .033, .085), {
            "front": ["ivory_rose", "sandstone", "ivory_light"], "top": "ivory_rose", "bottom": "ivory_rose", "side": "ivory_rose",
            "left": "ivory_rose", "right": "ivory_rose", "back": "ivory_rose",
        }, rotation=(0.0, .06, 0.0))
    # moss drapes and grass at the foot
    for loc, radii, seed in [((-.42, -.38, .705), (.25, .22, .10), 611), ((.36, .40, 1.03), (.23, .17, .085), 612),
                             ((-.41, .41, 1.82), (.15, .16, .075), 613), ((.20, -.39, 2.56), (.16, .13, .07), 614),
                             ((.49, -.24, .30), (.27, .22, .075), 615)]:
        rngm = random.Random(seed)
        b.ico_rock(loc, radii, 1, ["moss", "grass", "olive_shadow", "grass", "forest"], rngm, noise=.17,
                   top_cells=["grass_lime", "grass", "moss"], top_probability=.80, flat_bottom=-.78)
    rng_grass = random.Random(616)
    for x, y, scale in [(-.58, -.24, .34), (.50, -.32, .28), (.10, -.540, .22), (-.42, .48, .24)]:
        temp = MeshBuilder(618).grass_tuft(height=scale * 1.6, spread=scale * .72, blades=5, rng=rng_grass)
        b.merge(temp, location=(x, y + .04, .27 if abs(y) > .46 else .01))
    return b


# 07 TREE -----------------------------------------------------------------------

def make_tree(seed=71):
    rng = random.Random(seed)
    b = MeshBuilder(seed)
    trunk_cells = ["wood_honey", "wood_walnut", "wood_honey", "sandstone", "wood_honey"]
    # trunk, twisting upward from a root flare
    points = [(0, 0, -.02), (.04, .02, .24), (-.07, .04, .75), (-.17, .11, 1.35), (-.10, .10, 1.95), (.03, .08, 2.52), (-.10, .05, 3.02)]
    radii = [.29, .255, .205, .175, .16, .145, .125]
    for i in range(len(points) - 1):
        b.tube(points[i], points[i + 1], radii[i], radii[i + 1], 6, trunk_cells, cap=True, twist=.32 * i)
    # visible root feet
    for angle in (-2.45, -.9, .15, 1.28, 2.6, 3.65):
        dx, dy = math.cos(angle), math.sin(angle)
        b.tube((dx * .07, dy * .06, .25), (dx * .60, dy * .48, -.005), .13, .045, 5, ["wood_honey", "wood_walnut"])
    branches = [
        ((.00, .08, 1.72), (-1.13, .02, 3.04), .135, .085),
        ((-.14, .10, 1.90), (-.36, .00, 3.32), .12, .08),
        ((.00, .08, 1.99), (1.17, .16, 3.08), .115, .075),
        ((.03, .06, 2.22), (.56, -.56, 3.36), .085, .05),
        ((-.02, .08, 2.17), (.50, .74, 3.34), .085, .05),
    ]
    for start, end, r0, r1 in branches:
        b.tube(start, end, r0, r1, 6, ["wood_honey", "wood_honey", "wood_walnut", "sandstone"], cap=True, twist=.25)
    lobes = [
        ((-.18, .08, 4.08), (1.08, .97, .91), 2, 100),
        ((-1.18, .01, 3.20), (.95, .86, .80), 2, 100),
        ((1.20, .12, 3.22), (.93, .84, .81), 2, 100),
        ((.55, -.62, 3.50), (.78, .67, .69), 2, 100),
        ((.58, .70, 3.49), (.78, .68, .66), 2, 100),
        ((.03, .16, 2.90), (.67, .67, .57), 1, 100),
    ]
    leaf_upper = ["grass_lime", "grass", "grass", "moss", "grass_lime", "grass"]
    leaf_all = ["moss", "grass", "olive_shadow", "grass", "grass", "forest", "moss"]
    for (cx, cy, cz), radii, sub, _ in lobes:
        local_rng = random.Random(seed + int((cx + cy + cz) * 100))
        before = len(b.faces)
        b.ico_rock((cx, cy, cz), radii, sub, leaf_all, local_rng, noise=.095, top_cells=leaf_upper, top_probability=1.0,
                   flat_bottom=-.85, rotation=(local_rng.uniform(-.18, .18), local_rng.uniform(-.18, .18), local_rng.uniform(-.3, .3)))
        for index in range(before, len(b.faces)):
            face_verts = [Vector(b.verts[v]) for v in b.faces[index]]
            n = (face_verts[1] - face_verts[0]).cross(face_verts[2] - face_verts[0])
            if n.length < 1e-9:
                continue
            n.normalize()
            if n.z < -.12:
                b.cells[index] = b.cell(["olive_shadow", "forest", "moss", "forest"], "bottom")
            elif n.z > .46:
                b.cells[index] = b.cell(["grass_lime", "grass_lime", "grass", "moss", "grass", "grass_lime"], "top")
            else:
                b.cells[index] = b.cell(["moss", "grass", "olive_shadow", "moss", "grass"], "side")
    return b


# 08 WOODEN STAIRS + LANDING VARIANT -------------------------------------------

def _wood_post(b, x, y, z_base, z_top, width=.135, rng=None):
    rng = rng or random.Random(88)
    segments = 3
    for i in range(segments):
        za = z_base + (z_top - z_base) * i / segments
        zb = z_base + (z_top - z_base) * (i + 0.82) / segments
        cx = x + rng.uniform(-.012, .012)
        cy = y + rng.uniform(-.012, .012)
        b.box((cx, cy, (za + zb) * .5), (width * rng.uniform(.9, 1.08), width * rng.uniform(.9, 1.08), zb - za + .025), {
            "top": ["wood_gold", "wood_walnut", "wood_honey"], "bottom": "wood_walnut",
            "front": WOOD_POST_CELLS, "back": WOOD_POST_CELLS, "left": WOOD_POST_CELLS, "right": ["wood_walnut", "wood_honey", "wood_walnut"],
        }, rotation=(rng.uniform(-.04, .04), rng.uniform(-.04, .04), rng.uniform(-.16, .16)))
    b.box((x, y, z_top + width * .24), (width * 1.12, width * 1.12, width * .52), {
        "top": ["wood_gold", "wood_honey", "wood_gold"], "bottom": "wood_walnut", "front": "wood_walnut",
        "back": "wood_walnut", "left": "wood_honey", "right": "wood_walnut",
    }, rotation=(.08, .16, .05))
    b.box((x, y, z_top + width * .56), (width * .58, width * .58, .05), {
        "top": ["wood_gold", "rope", "sandstone"], "bottom": "wood_walnut", "front": "wood_gold",
        "back": "wood_walnut", "left": "wood_walnut", "right": "wood_honey",
    }, rotation=(.12, .12, .0))


def make_wooden_stairs(posts_to_water=False):
    rng = random.Random(81)
    b = MeshBuilder(81)
    width, treads, run, rise = 1.82, 7, .335, .190
    depth = treads * run + .16
    left = -depth * .5
    back = depth * .5
    # chunky side stringers
    for sign in (-1, 1):
        x0, x1 = (sign * .84 - .075, sign * .84 + .075)
        upper_profile = [(-depth * .5, .16), (back, .16 + treads * rise), (back, .16 + treads * rise - .23), (-depth * .5, -.055)]
        extruded_profile_x(b, upper_profile, x0, x1, WOOD_SIDE_CELLS, WOOD_TOP_CELLS)
    # planks become solid risers underneath, slightly uneven in width/height
    for i in range(treads):
        y0 = left + i * run
        top_z = .205 + i * rise
        slab_depth = back - y0 + rng.uniform(-.018, .022)
        plank_depth = slab_depth if i == 0 else run * 1.03
        if i:
            y0 = left + i * run + rng.uniform(-.012, .015)
        thickness = .135 + rng.uniform(-.018, .018)
        center_y = (y0 + back + .035) * .5 if i == 0 else y0 + plank_depth * .5
        cells = {
            "top": ["wood_gold", "wood_honey", "wood_honey", "wood_gold", "wood_honey", "wood_gold"],
            "front": ["wood_honey", "wood_gold", "wood_walnut", "wood_honey"],
            "back": "wood_walnut", "side": ["wood_walnut", "wood_honey"], "bottom": "wood_walnut",
            "left": ["wood_walnut", "wood_honey", "wood_gold"], "right": ["wood_walnut", "wood_honey"],
        }
        b.box((rng.uniform(-.025, .025), center_y, top_z - thickness * .5), (width - .055 + rng.uniform(-.025, .02), slab_depth if i == 0 else run * 1.10, thickness), cells,
              rotation=(rng.uniform(-.018, .018), rng.uniform(-.015, .015), rng.uniform(-.028, .028)))
        # a dark gap underside to put each board visually in front of the next
        b.box((0.0, y0 + .01, top_z - thickness - .035), (width - .09, .036, .075), {
            "top": "wood_walnut", "front": "wood_walnut", "back": "wood_walnut", "bottom": "wood_walnut",
            "side": "wood_walnut", "left": "wood_walnut", "right": "wood_walnut",
        })
    # cross brace and stone-free foot
    b.box((0.0, .69, .62), (1.65, .105, .105), {
        "top": "wood_honey", "front": "wood_walnut", "back": "wood_walnut", "bottom": "wood_walnut",
        "left": "wood_gold", "right": "wood_walnut",
    })
    # three upright posts on each side
    for sign in (-1, 1):
        x = sign * .946
        if posts_to_water:
            specs = [(-depth * .5 + .01, -1.30, 1.23), (.035, -1.30, 1.72), (back - .03, -1.30, 2.23)]
        else:
            specs = [(-depth * .5 + .01, .06, 1.23), (.035, .55, 1.72), (back - .03, 1.09, 2.23)]
        for y, zb, zt in specs:
            _wood_post(b, x, y, zb, zt, width=.135, rng=rng)
        # rope swags connect post tops with a sag
        for a, c in ((specs[0], specs[1]), (specs[1], specs[2])):
            p0 = (x + sign * .012, a[0], a[2] - .07)
            p1 = (x + sign * .012, c[0], c[2] - .07)
            b.rope(p0, p1, sag=.205 + rng.uniform(-.015, .02), radius=.032, segments=8, sides=5, cells=["rope", "rope", "sandstone", "cream"])
        # rope knots around each post
        for y, zb, zt in specs:
            kc = Vector((x, y, zt - .08))
            b.box(kc, (.175, .168, .055), {
                "top": "rope", "bottom": "sandstone", "front": "rope", "back": "sandstone",
                "left": "rope", "right": "rope",
            }, rotation=(rng.uniform(-.03, .03), rng.uniform(-.08, .08), rng.uniform(-.09, .09)))
            b.box((x, y, zt - .145), (.168, .160, .045), {
                "top": "rope", "bottom": "rope", "front": "rope", "back": "sandstone", "left": "rope", "right": "rope",
            }, rotation=(rng.uniform(-.04, .04), rng.uniform(-.10, .10), rng.uniform(-.08, .08)))
    return b


def make_wooden_dock(seed=84, length=3.0, width=2.05):
    rng = random.Random(seed)
    b = MeshBuilder(seed)
    half_len = length * .5
    half_w = width * .5
    # transverse planks over a deck
    count = 8
    pitch = length / count
    for i in range(count):
        y = -half_len + (i + .5) * pitch
        b.box((rng.uniform(-.025, .025), y + rng.uniform(-.02, .02), .19 + rng.uniform(-.035, .04)),
              (width + rng.uniform(-.05, .05), pitch * .88, .125), {
                  "top": ["wood_gold", "wood_honey", "wood_honey", "wood_gold", "wood_honey", "wood_gold"],
                  "front": ["wood_honey", "wood_gold", "wood_walnut", "wood_honey"], "back": "wood_walnut",
                  "side": ["wood_walnut", "wood_honey"], "bottom": "wood_walnut",
                  "left": ["wood_walnut", "wood_honey", "wood_gold"], "right": ["wood_walnut", "wood_honey"],
              }, rotation=(rng.uniform(-.02, .025), rng.uniform(-.02, .02), rng.uniform(-.04, .04)))
    for sign in (-1, 1):
        x = sign * .935
        b.box((x, 0.0, .075), (.16, length + .03, .17), {
            "top": WOOD_SIDE_CELLS, "bottom": "wood_walnut", "front": WOOD_POST_CELLS, "back": WOOD_POST_CELLS,
            "left": WOOD_SIDE_CELLS, "right": WOOD_SIDE_CELLS,
        })
        for y in (-half_len * .50, half_len * .50):
            b.box((0, y, .13), (width - .1, .09, .10), {
                "top": "wood_honey", "bottom": "wood_walnut", "front": "wood_walnut", "back": "wood_walnut",
                "left": "wood_walnut", "right": "wood_walnut",
            })
        for idx, t in enumerate((-.47, 0.0, .47)):
            y = t * length
            _wood_post(b, sign * .94, y, -.73, 1.02 + (.06 if idx == 1 else 0.0), width=.135, rng=rng)
        for a, c in (((-.47, 1.02), (0.0, 1.08)), ((0.0, 1.08), (.47, 1.02))):
            b.rope((sign * .955, a[0] * length, a[1] - .07), (sign * .955, c[0] * length, c[1] - .07), sag=.22, radius=.033, segments=8, sides=5, cells=["rope", "rope", "sandstone", "cream"])
            for y, z in (a, c):
                b.box((sign * .94, y * length, z - .07), (.175, .168, .055), {
                    "top": "rope", "bottom": "sandstone", "front": "rope", "back": "sandstone", "left": "rope", "right": "rope",
                })
    return b


CORE_COMPONENTS = [
    ("lighthouse", "01_Lighthouse", make_lighthouse),
    ("tile_grass", "02_FloorTile_Grass", make_tile_grass),
    ("tile_rose_edge", "02_FloorTile_RoseEdge", make_tile_rose_edge),
    ("tile_corner", "02_FloorTile_Corner", make_tile_corner),
    ("flagstone_plain", "02_FloorTile_LimestoneSlab", make_flagstone),
    ("stone_steps", "03_StoneSteps", make_stone_steps),
    ("grass_tuft", "04_Grass_Tuft", make_grass_tuft),
    ("moss_clump", "04_Grass_MossClump", make_moss_clump),
    ("rock_pink_large", "05_Rock_PinkCliff", make_rock_pink_large),
    ("rock_pink_small", "05_Rock_RoseChunk", make_rock_pink_small),
    ("rock_gray_boulder", "05_Rock_GrayBoulder", make_rock_gray_boulder),
    ("rock_shard", "05_Rock_LimestoneShard", make_rock_shard),
    ("stone_pillar", "06_StonePillar", make_stone_pillar),
    ("tree", "07_CoastalTree", make_tree),
    ("wooden_stairs", "08_WoodenStairs", make_wooden_stairs),
    ("wooden_dock", "08_WoodenLanding", make_wooden_dock),
]
