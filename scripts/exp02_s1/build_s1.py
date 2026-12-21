#!/usr/bin/env python3
"""Build Expedition 02 hospital S1: L1/L2/L3, furniture placement and shared geometry."""
from __future__ import annotations

import json
import math
import shutil
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art_source/design/whitebox/tower_zones/expedition_02/v001"
DATA = SRC / "data"
RENDERS = SRC / "renders"
VALIDATION = SRC / "validation"
EXP01_TEMPLATES = ROOT / "art_source/design/whitebox/tower_zones/expedition_01/v001/data/room_templates"

H = 12.0
T = 0.30
HALF_T = T * 0.5
DOOR_W = 2.2
DOOR_H = 2.5
LINTEL_Z = 2.8
GRID = 5.0
WALL_INSET = 0.35
CORNER_EXCLUDE = 1.8
DOOR_CLEARANCE_DEPTH = 3.2
DOOR_SIDE_BUFFER = 1.1
FURNITURE_GAP = 0.28
ASSET_FAMILY = "expedition_02_hospital_h12"


def write_json(path: Path, value: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(value, ensure_ascii=False, indent=2) + "\n"
    path.write_bytes(text.replace("\n", "\r\n").encode("utf-8"))


def room(key, name, role, room_type, template, size, center, parent, content, room_id=None):
    return {
        "key": key, "name": name, "role": role, "room_type": room_type,
        "template_id": template, "size": list(size), "center": list(center),
        "parent_key": parent, "content_type": content,
        "room_id": room_id or (f"f{int(0)}_{key}"),
    }


FLOORS = [
    {
        "floor_number": 3, "floor_index": 0, "name": "3F 门诊层", "tag": "3F",
        "entry_side": "east", "exit_side": "west",
        "rooms": [
            room('entry', '入口楼梯间', 'stair_entry', 'SAFE_ROOM', 'safe_15x15', (15.0, 15.0), (152.5, 102.5), '', '', room_id='start'),
            room('room_01', '门诊大厅', 'main', 'COMMON_ROOM', 'office_60x70', (30.0, 40.0), (130.0, 100.0), 'entry', 'COMBAT', room_id='f03_room_01'),
            room('room_02', '候诊长廊', 'main', 'COMMON_ROOM', 'corridor_45x40', (45.0, 40.0), (122.5, 60.0), 'room_01', 'EVENT'),
            room('branch_a', '药房', 'branch', 'COMMON_ROOM', 'std_25x25', (25.0, 25.0), (122.5, 27.5), 'room_02', 'SCAVENGE'),
            room('t0', '北长廊·西外段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (-12.5, 20.0), 'v5', 'EVENT'),
            room('t2', '北长廊·西段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (32.5, 20.0), 't0', 'COMBAT'),
            room('t1', '北长廊·东段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (77.5, 20.0), 't2', 'EVENT'),
            room('m0', '中长廊·西外段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (-12.5, 75.0), 'v5', 'TRAP'),
            room('m2', '中长廊·西段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (32.5, 75.0), 'v1', 'TRAP'),
            room('m1', '中长廊·东段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (77.5, 75.0), 'room_02', 'COMBAT'),
            room('b0', '南长廊·西外段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (-12.5, 130.0), 'v6', 'EVENT'),
            room('b1', '南长廊·西段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (32.5, 130.0), 'v3', 'EVENT'),
            room('b2', '南长廊·东段', 'main', 'COMMON_ROOM', 'corridor_45x10', (45.0, 10.0), (77.5, 130.0), 'b1', 'COMBAT'),
            room('v5', '西外上竖廊', 'main', 'COMMON_ROOM', 'corridor_45x10', (10.0, 45.0), (-10.0, 47.5), 't0', 'TRAP'),
            room('v1', '西上竖廊', 'main', 'COMMON_ROOM', 'corridor_45x10', (10.0, 45.0), (25.0, 47.5), 't2', 'TRAP'),
            room('v2', '东上竖廊', 'main', 'COMMON_ROOM', 'corridor_45x10', (10.0, 45.0), (75.0, 47.5), 'm1', 'EVENT'),
            room('v6', '西外下竖廊', 'main', 'COMMON_ROOM', 'corridor_45x10', (10.0, 45.0), (-10.0, 102.5), 'm0', 'COMBAT'),
            room('v3', '西下竖廊', 'main', 'COMMON_ROOM', 'corridor_45x10', (10.0, 45.0), (25.0, 102.5), 'm2', 'TRAP'),
            room('v4', '东下竖廊', 'main', 'COMMON_ROOM', 'corridor_45x10', (10.0, 45.0), (75.0, 102.5), 'm1', 'ELITE'),
            room('corner_hall', '转诊厅', 'main', 'COMMON_ROOM', 'std_25x25', (25.0, 25.0), (42.5, 37.5), 't2', 'ELITE'),
            room('room_20_a1', '处置室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (-25.0, 35.0), 'v5', 'COMBAT'),
            room('room_20_a2', '注射室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (10.0, 35.0), 'v1', 'TRAP'),
            room('room_20_a3', '检查室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (50.0, 60.0), 'corner_hall', 'EVENT'),
            room('room_20_a4', '消毒间', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (90.0, 35.0), 'v2', 'SCAVENGE'),
            room('room_20_a5', '值班室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (90.0, 60.0), 'v2', 'STORAGE'),
            room('room_20_b1', '输液室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (-25.0, 90.0), 'm0', 'COMBAT'),
            room('room_20_b2', '留观室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (-25.0, 115.0), 'b0', 'EVENT'),
            room('room_20_b3', '治疗室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (10.0, 90.0), 'v3', 'TRAP'),
            room('room_20_b4', '护士站', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (40.0, 90.0), 'm2', 'SCAVENGE'),
            room('room_20_b5', '观察室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (60.0, 90.0), 'm1', 'EVENT'),
            room('room_20_b6', '药库', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (40.0, 115.0), 'b1', 'STORAGE'),
            room('room_20_b7', '换药室', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (60.0, 115.0), 'b2', 'COMBAT'),
            room('room_20_b8', '医疗废物间', 'branch', 'COMMON_ROOM', 'room_20x20', (20.0, 20.0), (90.0, 115.0), 'v4', 'TRAP'),
            room('room_04', '抢救室', 'main', 'COMMON_ROOM', 'office_60x70', (30.0, 40.0), (-50.0, 130.0), 'b0', 'ELITE'),
            room('exit_stair', '下行楼梯间', 'stair_exit', 'SAFE_ROOM', 'safe_15x15', (15.0, 15.0), (-72.5, 127.5), 'room_04', '', room_id='f03_exit_stair'),
        ],
        "links": [
            ('entry', 'room_01', [-7.5, 0.0], [-1.0, 0.0], [15.0, 2.5], [1.0, 0.0]),
            ('room_01', 'room_02', [2.5, -20.0], [0.0, -1.0], [10.0, 20.0], [0.0, 1.0]),
            ('room_02', 'branch_a', [0.0, -20.0], [0.0, -1.0], [0.0, 12.5], [0.0, 1.0]),
            ('room_02', 'm1', [-22.5, 12.5], [-1.0, 0.0], [22.5, -2.5], [1.0, 0.0]),
            ('t0', 't2', [22.5, -2.5], [1.0, 0.0], [-22.5, -2.5], [-1.0, 0.0]),
            ('t2', 't1', [22.5, -2.5], [1.0, 0.0], [-22.5, -2.5], [-1.0, 0.0]),
            ('m0', 'm2', [22.5, -2.5], [1.0, 0.0], [-22.5, -2.5], [-1.0, 0.0]),
            ('m2', 'm1', [22.5, -2.5], [1.0, 0.0], [-22.5, -2.5], [-1.0, 0.0]),
            ('b0', 'b1', [22.5, -2.5], [1.0, 0.0], [-22.5, -2.5], [-1.0, 0.0]),
            ('b1', 'b2', [22.5, -2.5], [1.0, 0.0], [-22.5, -2.5], [-1.0, 0.0]),
            ('v5', 't0', [-2.5, -22.5], [0.0, -1.0], [0.0, 5.0], [0.0, 1.0]),
            ('v5', 'm0', [-2.5, 22.5], [0.0, 1.0], [0.0, -5.0], [0.0, -1.0]),
            ('m0', 'v6', [0.0, 5.0], [0.0, 1.0], [-2.5, -22.5], [0.0, -1.0]),
            ('v6', 'b0', [-2.5, 22.5], [0.0, 1.0], [0.0, -5.0], [0.0, -1.0]),
            ('t2', 'v1', [-10.0, 5.0], [0.0, 1.0], [-2.5, -22.5], [0.0, -1.0]),
            ('v1', 'm2', [-2.5, 22.5], [0.0, 1.0], [-10.0, -5.0], [0.0, -1.0]),
            ('m2', 'v3', [-10.0, 5.0], [0.0, 1.0], [-2.5, -22.5], [0.0, -1.0]),
            ('v3', 'b1', [-2.5, 22.5], [0.0, 1.0], [-10.0, -5.0], [0.0, -1.0]),
            ('m1', 'v2', [-5.0, -5.0], [0.0, -1.0], [-2.5, 22.5], [0.0, 1.0]),
            ('v2', 't1', [-2.5, -22.5], [0.0, -1.0], [-5.0, 5.0], [0.0, 1.0]),
            ('m1', 'v4', [-5.0, 5.0], [0.0, 1.0], [-2.5, -22.5], [0.0, -1.0]),
            ('v4', 'b2', [-2.5, 22.5], [0.0, 1.0], [-5.0, -5.0], [0.0, -1.0]),
            ('t2', 'corner_hall', [10.0, 5.0], [0.0, 1.0], [0.0, -12.5], [0.0, -1.0]),
            ('v1', 'corner_hall', [5.0, -10.0], [1.0, 0.0], [-12.5, 0.0], [-1.0, 0.0]),
            ('corner_hall', 'room_20_a3', [5.0, 12.5], [0.0, 1.0], [-2.5, -10.0], [0.0, -1.0]),
            ('room_20_a3', 'm2', [-2.5, 10.0], [0.0, 1.0], [15.0, -5.0], [0.0, -1.0]),
            ('v5', 'room_20_a1', [-5.0, -15.0], [-1.0, 0.0], [10.0, -2.5], [1.0, 0.0]),
            ('v1', 'room_20_a2', [-5.0, -15.0], [-1.0, 0.0], [10.0, -2.5], [1.0, 0.0]),
            ('v2', 'room_20_a4', [5.0, -15.0], [1.0, 0.0], [-10.0, -2.5], [-1.0, 0.0]),
            ('v2', 'room_20_a5', [5.0, 10.0], [1.0, 0.0], [-10.0, -2.5], [-1.0, 0.0]),
            ('room_20_a5', 'm1', [-2.5, 10.0], [0.0, 1.0], [10.0, -5.0], [0.0, -1.0]),
            ('m0', 'room_20_b1', [-15.0, 5.0], [0.0, 1.0], [-2.5, -10.0], [0.0, -1.0]),
            ('room_20_b2', 'b0', [-2.5, 10.0], [0.0, 1.0], [-15.0, -5.0], [0.0, -1.0]),
            ('v3', 'room_20_b3', [-5.0, -15.0], [-1.0, 0.0], [10.0, -2.5], [1.0, 0.0]),
            ('m2', 'room_20_b4', [5.0, 5.0], [0.0, 1.0], [-2.5, -10.0], [0.0, -1.0]),
            ('m1', 'room_20_b5', [-15.0, 5.0], [0.0, 1.0], [2.5, -10.0], [0.0, -1.0]),
            ('b1', 'room_20_b6', [5.0, -5.0], [0.0, -1.0], [-2.5, 10.0], [0.0, 1.0]),
            ('b2', 'room_20_b7', [-15.0, -5.0], [0.0, -1.0], [2.5, 10.0], [0.0, 1.0]),
            ('v4', 'room_20_b8', [5.0, 10.0], [1.0, 0.0], [-10.0, -2.5], [-1.0, 0.0]),
            ('room_20_b8', 'b2', [-2.5, 10.0], [0.0, 1.0], [10.0, -5.0], [0.0, -1.0]),
            ('b0', 'room_04', [-22.5, -2.5], [-1.0, 0.0], [15.0, -2.5], [1.0, 0.0]),
            ('room_04', 'exit_stair', [-15.0, -2.5], [-1.0, 0.0], [7.5, 0.0], [1.0, 0.0]),
        ],
        "main_path": ['room_01', 'room_02', 'm1', 'v2', 't1', 't2', 'corner_hall', 'v1', 'm2', 'v3', 'b1', 'b0', 'room_04'],
    },
]

import lower_floors
import ward_furniture
FLOORS.extend(lower_floors.layouts(room))

PROTOTYPES = {
    **ward_furniture.PROTOTYPES,
    "L06_reception": {"label": "06 直角玻璃前台", "category": "large", "size": [2.62, 1.85, 2.30], "phase": "S2 v005"},
    "L07_shelf": {"label": "07 药品架", "category": "large", "size": [1.905, 0.438, 2.10], "phase": "S2 v005"},
    "L08_medcab": {"label": "08 配药台+吊柜", "category": "large", "size": [2.64, 0.965, 2.21], "phase": "S2 v005"},
    "M09_chairs": {"label": "09 连排候诊椅", "category": "medium", "size": [2.32, 0.635, 0.966], "phase": "S2 v005"},
    "M10_screen": {"label": "10 三折屏风", "category": "medium", "size": [1.828, 0.663, 1.84], "phase": "S2 v005"},
    "M11_bed": {"label": "11 病床", "category": "medium", "size": [2.147, 1.06, 1.038], "phase": "S2 v005"},
    "S12_trolley": {"label": "S1 小型推车（白盒占位）", "category": "small", "size": [0.90, 0.55, 0.95], "phase": "S1 placeholder"},
    "S13_stool": {"label": "S1 医用圆凳（白盒占位）", "category": "small", "size": [0.50, 0.50, 0.75], "phase": "S1 placeholder"},
}
BASE_PROTOS = {"large": ["L06_reception", "L07_shelf", "L08_medcab"], "medium": ["M09_chairs", "M10_screen", "M11_bed"], "small": ["S12_trolley", "S13_stool"]}
POSITION_ANGLES = [0.0, 90.0, 12.0, -12.0, 78.0, -78.0, 25.0, -25.0]

# 3F 玩法门是显式的端口能力，不改变其它楼层 ≤3m 才建门扇的旧语义。
DOOR_SPECS = {
    (3, "room_01", "room_02"): {"width_m": 10.0, "kind": "double_slide", "open_mode": "flashlight"},
    (3, "room_02", "m1"): {"width_m": 5.0, "kind": "double_slide", "open_mode": "manual"},
    (3, "b0", "room_04"): {"width_m": 5.0, "kind": "double_slide", "open_mode": "manual"},
}


def derive_ports(fl):
    by_key = {r["key"]: r for r in fl["rooms"]}
    ports = {r["key"]: [] for r in fl["rooms"]}
    for parent, child, ppos, pout, cpos, cout in fl["links"]:
        spec = DOOR_SPECS.get((fl["floor_number"], parent, child), {})
        passage = (
            all(by_key[k]["template_id"] == "corridor_45x10" for k in (parent, child))
            if fl["floor_number"] == 3
            else all(by_key[k]["role"] != "branch" for k in (parent, child))
        )
        if passage:
            spec = dict(width_m=5.0, kind="open_passage", open_passage=True)
        width = float(spec.get("width_m", DOOR_W))
        ports[parent].append({"target": child, "position_m": list(ppos), "outward": list(pout), **spec})
        # 宽度与门型属于边；两端看到的是同一扇门。
        ports[child].append({"target": parent, "position_m": list(cpos), "outward": list(cout), **spec})
        p, c = by_key[parent], by_key[child]
        anchor_p = [p["center"][0] + ppos[0], p["center"][1] + ppos[1]]
        anchor_c = [c["center"][0] + cpos[0], c["center"][1] + cpos[1]]
        assert math.dist(anchor_p, anchor_c) < 1e-6, (parent, child, anchor_p, anchor_c)
        assert pout[0] * cout[0] + pout[1] * cout[1] < -0.999
    for r in fl["rooms"]:
        r["_ports"] = []
        for i, p in enumerate(ports[r["key"]]):
            p["port_id"] = chr(ord("A") + i)
            r["_ports"].append(p)
    return ports


def room_local_rect(r):
    return (-r["size"][0] * 0.5, -r["size"][1] * 0.5, r["size"][0] * 0.5, r["size"][1] * 0.5)


def classify_port(r, p):
    lx, ly = p["position_m"]
    hx, hy = r["size"][0] * 0.5, r["size"][1] * 0.5
    if abs(abs(ly) - hy) < 0.01:
        return "north" if ly < 0 else "south"
    if abs(abs(lx) - hx) < 0.01:
        return "west" if lx < 0 else "east"
    raise AssertionError(("port not on boundary", r["key"], p))


def runtime_arrival_side(fl):
    """Match TowerDescent3D's closed arrival/retreat.port on the stair entry.

    The runtime adds it to `connection_ports` after loading the floor plan, so
    furniture clearance must reserve the same wall slot even though it is not
    authored into the L2 JSON.
    """
    entry = next(r for r in fl["rooms"] if r["key"] == "entry")
    first_main = next(r for r in fl["rooms"] if r["key"] == fl["main_path"][0])
    dx = first_main["center"][0] - entry["center"][0]
    dz = first_main["center"][1] - entry["center"][1]
    if abs(dx) >= abs(dz):
        front = "east" if dx >= 0 else "west"
    else:
        front = "south" if dz >= 0 else "north"
    return {"north": "east", "east": "south", "south": "west", "west": "north"}[front]


def derive_runtime_ports(fl, r):
    """Ports added by the runtime host, not persisted in the L2 floor plan."""
    if r["key"] != "entry":
        return []
    side = runtime_arrival_side(fl)
    hx, hy = r["size"][0] * 0.5, r["size"][1] * 0.5
    position = {"north": [0.0, -hy], "south": [0.0, hy], "west": [-hx, 0.0], "east": [hx, 0.0]}[side]
    outward = {"north": [0.0, -1.0], "south": [0.0, 1.0], "west": [-1.0, 0.0], "east": [1.0, 0.0]}[side]
    return [{
        "port_id": f"retreat_{side}", "target": "",
        "target_room_id": "", "side": side,
        "position_m": position, "outward": outward,
        "door_width_m": DOOR_W, "door_clear_height_m": DOOR_H,
        "open_passage": False,
    }]


def door_clear_rect(r, p):
    side = classify_port(r, p)
    lx, ly = p["position_m"]
    width = float(p.get("width_m", DOOR_W))
    if side in ("north", "south"):
        inward = 1.0 if side == "north" else -1.0
        cx = lx
        cy = ly + inward * DOOR_CLEARANCE_DEPTH * 0.5
        return (cx - width * 0.5 - DOOR_SIDE_BUFFER, cy - DOOR_CLEARANCE_DEPTH * 0.5, cx + width * 0.5 + DOOR_SIDE_BUFFER, cy + DOOR_CLEARANCE_DEPTH * 0.5)
    inward = 1.0 if side == "west" else -1.0
    cx = lx + inward * DOOR_CLEARANCE_DEPTH * 0.5
    cy = ly
    return (cx - DOOR_CLEARANCE_DEPTH * 0.5, cy - width * 0.5 - DOOR_SIDE_BUFFER, cx + DOOR_CLEARANCE_DEPTH * 0.5, cy + width * 0.5 + DOOR_SIDE_BUFFER)


def obb_corners(cx, cy, w, d, deg):
    a = math.radians(deg)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + lx * ca - ly * sa, cy + lx * sa + ly * ca) for lx, ly in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2))]


def point_in_rect(p, rect, eps=1e-6):
    return rect[0] - eps <= p[0] <= rect[2] + eps and rect[1] - eps <= p[1] <= rect[3] + eps


def obb_in_rect(corners, rect, eps=0.002):
    if not all(point_in_rect(c, rect, eps) for c in corners):
        return False
    for i in range(4):
        a, b = corners[i], corners[(i + 1) % 4]
        if not point_in_rect(((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5), rect, eps):
            return False
    return True


def rects_overlap(a, b, eps=1e-7):
    return not (a[2] <= b[0] + eps or b[2] <= a[0] + eps or a[3] <= b[1] + eps or b[3] <= a[1] + eps)


def obb_aabb_overlap(corners, rect):
    xs, ys = [c[0] for c in corners], [c[1] for c in corners]
    return rects_overlap((min(xs), min(ys), max(xs), max(ys)), rect)


def obb_overlap(c1, c2, clearance=0.0):
    for corners in (c1, c2):
        for i in range(2):
            a, b = corners[i], corners[i + 1]
            ex, ey = b[0] - a[0], b[1] - a[1]
            nx, ny = -ey, ex
            leng = math.hypot(nx, ny)
            if leng < 1e-9:
                continue
            nx, ny = nx / leng, ny / leng
            p1 = [p[0] * nx + p[1] * ny for p in c1]
            p2 = [p[0] * nx + p[1] * ny for p in c2]
            if max(p1) + clearance <= min(p2) + 1e-7 or max(p2) + clearance <= min(p1) + 1e-7:
                return False
    return True


def zones_for_room(r):
    sx, sy = r["size"]
    if r["template_id"] == "bridge_60x50":
        # Keep the east-west bridge and both pit rims clear; furnishing only on the two end platforms.
        return [
            (-sx / 2 + WALL_INSET, -sy / 2 + WALL_INSET, -sx / 2 + 15.0 - 1.0, sy / 2 - WALL_INSET),
            (sx / 2 - 15.0 + 1.0, -sy / 2 + WALL_INSET, sx / 2 - WALL_INSET, sy / 2 - WALL_INSET),
        ]
    stair_inset = 0.9 if r["role"] in ("stair_entry", "stair_exit") else 0.0
    return [(-sx / 2 + WALL_INSET + stair_inset, -sy / 2 + WALL_INSET + stair_inset, sx / 2 - WALL_INSET - stair_inset, sy / 2 - WALL_INSET - stair_inset)]


def corner_rects(r):
    x0, y0, x1, y1 = room_local_rect(r)
    x0 += HALF_T
    y0 += HALF_T
    x1 -= HALF_T
    y1 -= HALF_T
    c = CORNER_EXCLUDE
    return [(x0, y0, x0 + c, y0 + c), (x1 - c, y0, x1, y0 + c), (x0, y1 - c, x0 + c, y1), (x1 - c, y1 - c, x1, y1)]


def wall_gap_to_room(r, corners, zone):
    sx, sy = r["size"]
    xs, ys = [c[0] for c in corners], [c[1] for c in corners]
    gaps = [min(xs) + sx * 0.5, sx * 0.5 - max(xs), min(ys) + sy * 0.5, sy * 0.5 - max(ys)]
    if r["template_id"] == "bridge_60x50":
        edge_gaps = [min(xs) - zone[0], zone[2] - max(xs), min(ys) - zone[1], zone[3] - max(ys)]
        return min(edge_gaps) + 0.06
    return min(gaps)


def prototype_for(floor_index, room_index, category, slot):
    options = BASE_PROTOS[category]
    if category in ("large", "medium"):
        return options[(floor_index + room_index + slot * 2) % len(options)]
    return options[slot]


def furniture_record(fl, r, proto_id, slot, cx, cy, deg):
    proto = PROTOTYPES[proto_id]
    category = proto["category"]
    w, d, h = proto["size"]
    rec = {
        "instance_id": f"{fl['tag'].lower()}_{r['key']}_{proto_id.lower()}_{slot + 1}",
        "prototype_id": proto_id, "prototype_label": proto["label"], "category": category,
        "asset_state": proto["phase"], "local_origin_m": [round(cx, 3), round(cy, 3)],
        "world_origin_m": [round(r["center"][0] + cx, 3), round(r["center"][1] + cy, 3)],
        "size_m": [w, d, h], "base_z_m": 0.0, "yaw_deg_plan": round(deg, 3),
        "rotation_y_deg_godot": round(-deg, 3), "rotation_z_deg_blender": round(-deg, 3),
        "tilted": abs(deg - round(deg / 90.0) * 90.0) > 1e-6,
        "_local": [cx, cy],
    }
    return rec


def _pts(origin, axis, spread, count):
    ov = math.hypot(axis[0], axis[1]) or 1.0
    ax = [axis[0] / ov, axis[1] / ov]
    row = (count - 1) * 0.5
    return [[origin[0] + ax[0] * (i - row) * spread, origin[1] + ax[1] * (i - row) * spread] for i in range(count)]


def cover_clearances(n, room_key):
    """Reserve the room pivot, wave spawn points, and the entire trigger disc."""
    yield (0, 0), 0.9
    if n < 3:
        for event in lower_floors.gameplay(n)["events"]:
            if event["room_key"] != room_key:
                continue
            if "center" in event:
                yield event["center"], event["radius"]
            for pack in event["packs"]:
                for point in pack["points"]:
                    yield point, 1.0
        return
    data = build_floor3_gameplay()
    door, fight, boss = data["flashlight_door"], data["corner_ambush"], data["miniboss"]
    packs = [data["first_wave"], *data["dead_end_packs"]]
    if room_key == door["to_room_key"]:
        packs.append(door["rush"])
    if room_key == fight["room_key"]:
        yield fight["trigger_local_m"], fight["trigger_radius_m"]
        for wave in fight["waves"]:
            packs.extend(wave["spawns"])
    if room_key == boss["room_key"]:
        yield boss["position_local_m"], 2.5
        packs.append(boss["minions"])
    if room_key == data["medic"]["room_key"]:
        yield data["medic"]["position_local_m"], 1.8
    for group in data["red_groups"]:
        if group["room_key"] == room_key:
            yield group["center_local_m"], group["radius_m"]
    for pack in packs:
        if pack.get("room_key", room_key) == room_key:
            for point in _pts(pack["origin_local_m"], pack["axis_local_m"], pack["spread_m"], pack["count"]):
                yield point, 1.0


def place_room_furniture(fl, r, floor_index, room_index):
    placed = []
    n = fl["floor_number"]
    if r["template_id"].startswith("lane_"):
        return []
    banks = list(ward_furniture.wall_banks(n, r, WALL_INSET))
    clearances = list(cover_clearances(n, r["key"])) if banks else []
    for slot, (proto_id, cx, cy, deg) in enumerate(banks):
        rec = furniture_record(fl, r, proto_id, slot, cx, cy, deg)
        w, d, _ = rec["size_m"]
        if deg == 90:
            w, d = d, w
        for (px, py), minimum in clearances:
            distance = math.hypot(max(0, abs(px - cx) - w / 2), max(0, abs(py - cy) - d / 2))
            if distance < minimum:
                raise ValueError(f"{rec['instance_id']} too close to gameplay anchor at {px}, {py}")
        for previous in placed:
            pw, pd, _ = previous["size_m"]
            if obb_overlap(obb_corners(cx, cy, w, d, 0), obb_corners(
                    *previous["_local"], pw, pd, previous["yaw_deg_plan"]), 1.4):
                raise ValueError(f"{rec['instance_id']} aisle below 1.4 m")
        rec["structural_cover"] = True
        placed.append(rec)
    keep = []
    if n < 3:
        for event in lower_floors.gameplay(n)["events"]:
            if event["room_key"] != r["key"]:
                continue
            if "center" in event:
                keep.append(event["center"])
            for pack in event["packs"]:
                keep.extend(pack["points"])
    doors = [door_clear_rect(r, p) for p in r["_ports"] + r["_runtime_ports"]]
    corners = corner_rects(r)
    zones = zones_for_room(r)
    for category, count in (("large", 2), ("medium", 2), ("small", 2)):
        for slot in range(count):
            proto_id = prototype_for(floor_index, room_index, category, slot)
            proto = PROTOTYPES[proto_id]
            w, d, h = proto["size"]
            best = None
            for zi, zone in enumerate(zones):
                for deg in ([0, 90] if banks else POSITION_ANGLES):
                    rad = math.radians(deg)
                    ex = abs(math.cos(rad)) * w / 2 + abs(math.sin(rad)) * d / 2
                    ey = abs(math.sin(rad)) * w / 2 + abs(math.cos(rad)) * d / 2
                    candidates = []
                    for y in (zone[1] + ey, zone[3] - ey):
                        cx = zone[0] + ex
                        while cx <= zone[2] - ex + 1e-6:
                            candidates.append((cx, y))
                            cx += 0.5
                    for x in (zone[0] + ex, zone[2] - ex):
                        cy = zone[1] + ey
                        while cy <= zone[3] - ey + 1e-6:
                            candidates.append((x, cy))
                            cy += 0.5
                    for cx, cy in candidates:
                            obb = obb_corners(cx, cy, w, d, deg)
                            if not obb_in_rect(obb, zone):
                                continue
                            if any(obb_aabb_overlap(obb, c) for c in corners):
                                continue
                            if any(obb_aabb_overlap(obb, dr) for dr in doors):
                                continue
                            if any(obb_overlap(obb, obb_corners(*o["_local"], o["size_m"][0], o["size_m"][1], o["yaw_deg_plan"]), 1.2 if banks else FURNITURE_GAP) for o in placed):
                                continue
                            if any(obb_aabb_overlap(obb,(u-.8,v-.8,u+.8,v+.8)) for u,v in keep):
                                continue
                            if banks and any(math.hypot(max(0, abs(px-cx)-ex), max(0, abs(py-cy)-ey)) < margin
                                             for (px, py), margin in clearances):
                                continue
                            gap = wall_gap_to_room(r, obb, zone)
                            tilt_penalty = 0.012 * min(abs(deg % 90), abs(90 - deg % 90))
                            noise = (zlib.crc32(f"{floor_index}/{r['key']}/{proto_id}/{slot}/{cx}/{cy}/{deg}".encode()) & 0xFFFF) / 65535.0 * 0.06
                            score = gap + tilt_penalty + noise
                            if banks:
                                # Long faces track the wall; accessories sit beside their bank.
                                horizontal = min(cy-ey-zone[1], zone[3]-cy-ey) < 0.01
                                score += 0.2 if (ex < ey) == horizontal else 0
                                score += 0.015 * min(math.dist((cx, cy), o["_local"]) for o in placed)
                            if best is None or score < best[0]:
                                best = (score, cx, cy, deg)
            if best is None:
                raise RuntimeError(f"no safe placement for {fl['tag']} {r['key']} {proto_id}")
            _, cx, cy, deg = best
            placed.append(furniture_record(fl, r, proto_id, slot, cx, cy, deg))
    if banks:
        for item in placed:
            width, depth, _ = item["size_m"]
            corners = obb_corners(*item["_local"], width, depth, item["yaw_deg_plan"])
            if obb_aabb_overlap(corners, (-2, -2, 2, 2)):
                raise ValueError(f"{item['instance_id']} intrudes into centre")
            for l, t, right, bottom in doors:
                x, y = (l + right) / 2, (t + bottom) / 2
                # Clip the centre-to-door segment against the furniture footprint
                # expanded by 0.5 m on all sides (axis-aligned in these rooms).
                enter, leave = 0.0, 1.0
                for axis, distance in enumerate((x, y)):
                    lo = min(p[axis] for p in corners) - 0.5
                    hi = max(p[axis] for p in corners) + 0.5
                    if abs(distance) < 1e-6:
                        if not lo < 0 < hi:
                            leave = -1
                        continue
                    first, last = sorted((lo / distance, hi / distance))
                    enter, leave = max(enter, first), min(leave, last)
                if enter < leave:
                    raise ValueError(f"{item['instance_id']} blocks approach from {x}, {y}")
    return sorted(placed, key=lambda item: item.get("structural_cover", False))


def build_layout():
    all_floor_furnish = []
    for fi, fl in enumerate(FLOORS):
        derive_ports(fl)
        for r in fl["rooms"]:
            r["_runtime_ports"] = derive_runtime_ports(fl, r)
        by_key = {r["key"]: r for r in fl["rooms"]}
        for ri, r in enumerate(fl["rooms"]):
            r["_furniture"] = place_room_furniture(fl, r, fi, ri)
            for j, item in enumerate(r["_furniture"]):
                item["slot"] = j + 1
        all_floor_furnish.append(fl)
    return all_floor_furnish


def room_l2(fl, r, floor_number):
    sx, sy = r["size"]
    ports = []
    for p in r["_ports"]:
        ports.append({
            "port_id": p["port_id"], "target": p["target"],
            "position_m": [float(p["position_m"][0]), float(p["position_m"][1])],
            "outward": [float(p["outward"][0]), float(p["outward"][1])],
            "door_width_m": float(p.get("width_m", DOOR_W)), "door_clear_height_m": DOOR_H,
            **({"open_passage": True} if p.get("open_passage") else {}),
            "door_kind": str(p.get("kind", "standard_lift")),
            "door_open_mode": str(p.get("open_mode", "")),
        })
    rid = r["room_id"] if r["room_id"] != "f0_entry" else "start"
    if r["key"] == "entry":
        rid = "start"
    elif r["key"] == "exit_stair":
        rid = f"f{floor_number:02d}_exit_stair"
    elif r["role"] == "extraction":
        rid = "extraction"
    elif r["role"] == "branch":
        rid = f"f{floor_number:02d}_{r['key']}"
    else:
        rid = f"f{floor_number:02d}_{r['key']}"
    out = {
        "key": r["key"], "room_id": rid, "legacy_room_id": "",
        "room_type": r["room_type"], "role": r["role"], "parent_key": r["parent_key"],
        "template_id": r["template_id"], "template_variant": "rect" if r["template_id"] == "corridor_45x40" else "",
        "center_m": [float(r["center"][0]), float(r["center"][1])], "size_m": [float(sx), float(sy)],
        "template_rotation_deg": 90 if (r["template_id"] == "bridge_60x50" or (r["template_id"] == "corridor_45x10" and r["size"][0] < r["size"][1])) else 0, "content_type": r["content_type"],
        "connection_ports": ports,
        "procedural_shell": True,
        "authored_layout_peaceful": True,
        "room_role": r["role"],
        "room_name_zh": r["name"],
    }
    if r["template_id"] == "bridge_60x50":
        out["floor_geometry"] = {
            "schema": "shellstorm2.floor_opening.bridge_pit.v1",
            "opening_size_m": [30.0, 30.0],
            "deck_width_m": 10.0,
            "deck_length_m": 30.0,
            "deck_axis": "x",
            "pit_depth_m": 12.0,
            "guard_height_m": 1.10,
        }
    if r["parent_key"]:
        out["lock_entry_port"] = False
    return out


def write_design_sources():
    DATA.mkdir(parents=True, exist_ok=True)
    for fl in FLOORS:
        write_json(DATA / "floors" / f"floor_{fl['floor_number']:02d}.json", {
            "schema": "shellstorm2.battle.floor_plan_whitebox", "schema_version": 1,
            "level_id": "expedition_02", "mode": "authored", "floor_number": fl["floor_number"],
            "floor_index": fl["floor_index"], "sequence_index": fl["floor_index"],
            "entry_side": fl["entry_side"], "exit_side": fl["exit_side"], "reservations": [],
            "spawn_boxes_only": False, "asset_family": ASSET_FAMILY,
            "room_generation": "procedural_shell_data_driven",
            "room_names_zh": {r["key"]: r["name"] for r in fl["rooms"]},
            "wall_contract": {
                "logical_wall_height_m": H, "visual_wall_height_m": H, "floor_spacing_m": 12.0,
                "wall_thickness_m": T, "top_clearance_m": 0.0,
                "collision_policy": "new_hospital_full_height_walls", "door_width_m": DOOR_W,
                "door_clear_height_m": DOOR_H, "door_lintel_bottom_m": LINTEL_Z,
                "finished_floor_z_m": 0.0,
            },
            "lighting_theme": {
                "main_color": [0.74, 0.89, 1.0] if fl["floor_number"] == 3 else ([1.0, 0.68, 0.35] if fl["floor_number"] == 2 else [0.45, 0.60, 0.76]),
                "ambient_color": [0.20, 0.27, 0.32] if fl["floor_number"] == 3 else ([0.17, 0.12, 0.085] if fl["floor_number"] == 2 else [0.19, 0.24, 0.31]),
                "ambient_energy": 0.14 if fl["floor_number"] == 3 else (0.14 if fl["floor_number"] == 2 else 0.21),
                "sun_energy": 0.32 if fl["floor_number"] == 3 else (0.20 if fl["floor_number"] == 2 else 0.24),
                "sun_color": [0.78, 0.88, 1.0] if fl["floor_number"] == 3 else ([1.0, 0.72, 0.45] if fl["floor_number"] == 2 else [0.55, 0.65, 0.80]),
                "fog_color": [0.13, 0.17, 0.20] if fl["floor_number"] == 3 else ([0.17, 0.13, 0.10] if fl["floor_number"] == 2 else [0.11, 0.14, 0.18]),
                "fog_density": 0.012 if fl["floor_number"] == 3 else (0.018 if fl["floor_number"] == 2 else 0.018),
                "mood": "cold_fluorescent" if fl["floor_number"] == 3 else ("amber_flicker" if fl["floor_number"] == 2 else "emergency_red_cold_blue"),
            },
            "preserved_exceptions": {
                "bridge_pit_template": "",
                "bridge_pit_depth_m": 12.0,
                "bridge_deck_width_m": 10.0,
                "bridge_deck_axis": "x",
                "bridge_span_x_m": [15.0, 45.0],
            },
            "rooms": [room_l2(fl, r, fl["floor_number"]) for r in fl["rooms"]],
            "main_path": fl["main_path"], "edge_policy": [],
        })
    templates = ["safe_15x15", "std_25x25", "office_60x70", "corridor_45x40", "corridor_45x10", "room_20x20", "bridge_60x50", "extraction_25x25"]
    templates.extend(["room_15x15","extraction_15x15"])
    templates.extend(sorted({r["template_id"] for fl in FLOORS for r in fl["rooms"] if r["template_id"].startswith("lane_")}))
    for tid in templates:
        base_tid = "corridor_45x40" if tid == "corridor_45x10" else ("std_25x25" if tid == "room_20x20" else tid)
        if tid in ("room_15x15","extraction_15x15"):
            base_tid = "extraction_25x25" if tid=="extraction_15x15" else "std_25x25"
        if tid.startswith("lane_"):
            base_tid = "std_25x25"
        t = json.loads((EXP01_TEMPLATES / f"{base_tid}.json").read_text(encoding="utf-8"))
        if tid in ("room_15x15","extraction_15x15"):
            t.update(template_id=tid,size_m=[15,15],variants=[],wall_lane_table={side:[0.0] for side in ("north","south","east","west")})
            t.pop("variant_footprints",None)
        if tid.startswith("lane_"):
            w,h = map(int,tid[5:].split("x"))
            def slots(length):
                return [0.] if length == 5 else [i*5+2.5-length/2 for i in range(1,length//5-1)]
            t.update(template_id=tid,size_m=[w,h],variants=[],
                     wall_lane_table=dict(north=slots(w),south=slots(w),east=slots(h),west=slots(h)))
            t.pop("variant_footprints",None)
        if tid == "room_20x20":
            t["template_id"] = tid
            t["size_m"] = [20.0, 20.0]
            t["wall_lane_table"] = {
                "north": [-2.5, 2.5], "south": [-2.5, 2.5], "east": [-2.5, 2.5], "west": [-2.5, 2.5],
            }
            t["variants"] = []
            t.pop("variant_footprints", None)
            t["note"] = "远征02破旧医院S1白盒 20×20 m 小房间模板（迷宫层内部小房间：处置/注射/检查/消毒/值班/输液/留观/治疗/护士站/观察/药库/换药/医疗废物）。"
        if tid == "corridor_45x10":
            t["template_id"] = tid
            t["size_m"] = [45.0, 10.0]
            t["wall_lane_table"] = {
                "north": [-15.0, -10.0, -5.0, 0.0, 5.0, 10.0, 15.0],
                "south": [-15.0, -10.0, -5.0, 0.0, 5.0, 10.0, 15.0],
                "east": [-2.5, 2.5],
                "west": [-2.5, 2.5],
            }
            t["variants"] = []
            t.pop("variant_footprints", None)
        t["asset_family"] = ASSET_FAMILY
        t["wall_height_m"] = H
        t["logical_wall_height_m"] = H
        t["visual_wall_height_m"] = H
        if isinstance(t.get("door_contract"), dict):
            t["door_contract"]["bottom_z_m"] = 0.0
            t["door_contract"]["lintel_bottom_z_m"] = LINTEL_Z
        t["asset_ids"] = {"room": f"ENV-EXP02-HOSP-S1-{tid.upper()}", "components": []}
        t["note"] = f"远征02破旧医院S1白盒锁定模板副本（几何沿用 {tid}；墙高采用12.0m新制口径，桥坑/轮廓参数不变）。"
        write_json(DATA / "room_templates" / f"{tid}.json", t)
    write_json(DATA / "level_plan.json", {
        "schema": "shellstorm2.battle.level_plan", "schema_version": 1,
        "level_id": "expedition_02", "level_name_zh": "远征关卡02 · 破旧医院",
        "block_id": "expedition", "floor_rule_version": 3, "grid_unit_m": GRID,
        "wall_thickness_m": T, "floor_height_m": H, "floor_spacing_m": 12.0,
        "logical_wall_height_m": H, "visible_wall_height_m": H, "asset_family": ASSET_FAMILY,
        "site": {"size_m": [250.0, 250.0], "center_m": [2.5, 2.5]},
        "core": {"size_m": [65.0, 65.0], "center_m": [2.5, 2.5]},
        "floors": [
            {"floor_number": f["floor_number"], "floor_index": f["floor_index"], "sequence_index": f["floor_index"], "rule": "normal", "plan": f"floors/floor_{f['floor_number']:02d}.json"}
            for f in FLOORS
        ],
        "room_templates": templates,
        "interactive_clutter": {"enabled": False},
        "furnishing": {"enabled": False, "fixed_lobby_clutter_enabled": False},
        "generation_policy": {
            "min_main_content_rooms": 3, "branch_count_range": [2, 20], "max_attempts": 1,
            "target_occupancy_ratio": 0.42, "reference_room_cost_m2": 1450.0,
            "enforce_core_exclusion": False, "enforce_area_budget": False,
            "content_type_pool": ["COMBAT", "EVENT", "SCAVENGE", "STORAGE", "TRAP", "ELITE"],
            "content_template_pool": ["corridor_45x40", "office_60x70", "std_25x25"],
            "authored_layout_shell": False, "pin_content_templates": True, "runtime_enabled": True,
            "procedural_shell": True, "peaceful_whitebox": True,
        },
        "provenance": {
            "mode": "authored", "extracted_from": "scripts/exp02_s1/build_s1.py",
            "note": "S1 三层独立场景设计源。正式运行时按显示层号 3→2→1 逐层加载；ESC 场景测试直通，正式情报室权限不因本文件改写。三层玩法由 gameplay 各层编成驱动。",
        },
    })


def build_floor3_gameplay():
    """3F 门诊层玩法数据（v2 迷宫版）。坐标均为房间局部平面 (x, z) 米。"""
    def _pack(room_key, count, origin, axis, spread, kind="melee_chaser"):
        return {"room_key": room_key, "kind": kind, "count": count,
                "origin_local_m": origin, "axis_local_m": axis, "spread_m": spread}
    # 走廊节点小群：局部坐标沿走廊长轴排开（横廊沿 x，竖廊沿 y）
    corridor_packs = [
        _pack("m1", 2, [2.0, 0.0], [1.0, 0.0], 1.6),
        _pack("m2", 3, [0.0, 0.0], [1.0, 0.0], 1.6),
        _pack("t0", 2, [4.0, 0.0], [1.0, 0.0], 1.6),
        _pack("t1", 2, [12.0, 0.0], [1.0, 0.0], 1.6),
        _pack("t2", 2, [-2.0, 0.0], [1.0, 0.0], 1.6),
        _pack("b0", 2, [-4.0, 0.0], [1.0, 0.0], 1.6),
        _pack("b1", 2, [0.0, 0.0], [1.0, 0.0], 1.6),
        _pack("b2", 3, [2.0, 0.0], [1.0, 0.0], 1.6),
        _pack("m0", 2, [-2.0, 0.0], [1.0, 0.0], 1.6),
        _pack("v5", 2, [0.0, -8.0], [0.0, 1.0], 1.6),
        _pack("v1", 2, [0.0, -10.0], [0.0, 1.0], 1.6),
        _pack("v2", 2, [0.0, -8.0], [0.0, 1.0], 1.6),
        _pack("v6", 3, [0.0, 2.0], [0.0, 1.0], 1.6),
        _pack("v3", 3, [0.0, 0.0], [0.0, 1.0], 1.6),
        _pack("v4", 2, [0.0, 8.0], [0.0, 1.0], 1.6),
    ]
    # 20×20 房间守卫（死胡同/支线）
    dead_end_packs = [
        {"room_key": "room_20_a1", "count": 3, "kind": "melee_chaser", "origin_local_m": [-3.0, 0.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.8},
        {"room_key": "room_20_b1", "count": 3, "kind": "melee_chaser", "origin_local_m": [0.0, -2.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.8},
        {"room_key": "room_20_b3", "count": 3, "kind": "melee_chaser", "origin_local_m": [0.0, 2.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.8},
        {"room_key": "room_20_b7", "count": 3, "kind": "melee_chaser", "origin_local_m": [0.0, -2.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.8},
        {"room_key": "room_20_b8", "count": 4, "kind": "melee_chaser", "origin_local_m": [0.0, 3.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.8},
        {"room_key": "room_20_a2", "count": 2, "kind": "melee_chaser", "origin_local_m": [-4.0, 0.0], "axis_local_m": [0.0, 1.0], "spread_m": 2.0},
        {"room_key": "room_20_b4", "count": 2, "kind": "melee_chaser", "origin_local_m": [0.0, -3.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.8},
        {"room_key": "room_20_b6", "count": 2, "kind": "melee_chaser", "origin_local_m": [0.0, 3.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.8},
        {"room_key": "room_20_b5", "count": 3, "kind": "melee_chaser", "origin_local_m": [0.0, 2.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.8},
    ]
    # 转角厅（corner_hall 25×25）踩点封门两波：W1 病人僵尸×4 + 怪物护士(ranged_caster)×2；W2 重型胖僵尸占位×1 + 怪物护士×3
    corner_ambush = {
        "room_key": "corner_hall",
        "trigger_local_m": [0.0, 0.0], "trigger_radius_m": 2.5,
        "seal_on_trigger": True,
        "zombie_kind": "melee_chaser", "zombie_name": "病人僵尸",
        "nurse_kind": "ranged_caster", "nurse_name": "怪物护士",
        "waves": [
            {"id": "w1", "spawns": [
                _pack("corner_hall", 4, [8.0, -8.0], [1.0, 1.0], 1.5),
                dict(_pack("corner_hall", 2, [-5.0, 9.0], [1.0, 0.0], 1.6), kind="ranged_caster"),
            ]},
            {"id": "w2", "spawns": [
                _pack("corner_hall", 1, [-5.0, 4.0], [1.0, 0.0], 1.0),
                dict(_pack("corner_hall", 3, [6.0, 4.0], [0.0, 1.0], 1.6), kind="ranged_caster"),
            ]},
        ],
    }
    # 怪物护士天花板爬行演出（不可击杀、不进存活账）
    # N1：首波清完后 2–3 s 从 room_01 的 10 m 手电门（世界 132.5,80）爬向 room_02（候诊长廊）
    crawl_events = [
        {"id": "n1", "trigger": "first_wave_cleared", "delay_sec": 2.2, "duration_sec": 3.0,
         "kind": "ranged_caster", "display_name": "怪物护士",
         "from_room_key": "room_01", "from_local_m": [2.5, -20.0], "to_room_key": "room_02", "to_local_m": [10.0, 17.0]},
        {"id": "n2", "trigger": "corridor_enter", "room_key": "m1", "delay_sec": 0.8, "duration_sec": 2.5,
         "kind": "ranged_caster", "display_name": "怪物护士", "from_local_m": [12.0, -3.0], "to_local_m": [-12.0, -3.0]},
        {"id": "n3", "trigger": "corridor_enter", "room_key": "t1", "delay_sec": 0.8, "duration_sec": 2.5,
         "kind": "ranged_caster", "display_name": "怪物护士", "from_local_m": [-12.0, -3.0], "to_local_m": [12.0, -3.0]},
        {"id": "n4", "trigger": "corridor_enter", "room_key": "v1", "delay_sec": 0.8, "duration_sec": 4.0,
         "kind": "ranged_caster", "display_name": "怪物护士", "from_local_m": [-3.0, -18.0], "to_local_m": [-3.0, 18.0]},
        {"id": "n5", "trigger": "corridor_enter", "room_key": "b1", "delay_sec": 0.8, "duration_sec": 2.5,
         "kind": "ranged_caster", "display_name": "怪物护士", "from_local_m": [-12.0, -3.0], "to_local_m": [12.0, -3.0]},
        {"id": "n6", "trigger": "corridor_enter", "room_key": "b2", "delay_sec": 0.8, "duration_sec": 2.5,
         "kind": "ranged_caster", "display_name": "怪物护士", "from_local_m": [12.0, -3.0], "to_local_m": [-12.0, -3.0]},
    ]
    return {
        "schema": "shellstorm2.expedition02.floor3_gameplay", "schema_version": 2,
        "level_id": "expedition_02", "floor_number": 3,
        "labels": {"zombie": "病人僵尸", "nurse": "怪物护士"},
        "first_wave": {
            "room_key": "room_01", "kind": "melee_chaser", "count": 5,
            # 东门看见近端病人，余下四只沿大厅对角线错峰抵达。
            "origin_local_m": [1.0, 8.0], "axis_local_m": [-2.0, 1.0], "spread_m": 3.02,
        },
        "flashlight_door": {
            "from_room_key": "room_01", "to_room_key": "room_02",
            "trigger_distance_m": 7.5, "aim_dot_min": 0.68,
            "rush": {
                "kind": "melee_chaser", "count": 8,
                "origin_local_m": [10.0, 13.0], "axis_local_m": [1.0, 0.0], "spread_m": 1.2,
            },
        },
        "red_groups": [
            {"id": "north", "room_key": "room_02", "kind": "melee_chaser", "count": 4,
             "center_local_m": [6.0, -10.0], "radius_m": 5.0, "spread_m": 1.25, "axis_local_m": [1.0, 0.0]},
            {"id": "south", "room_key": "room_02", "kind": "melee_chaser", "count": 4,
             "center_local_m": [5.0, 10.0], "radius_m": 5.0, "spread_m": 1.25, "axis_local_m": [1.0, 0.0]},
        ],
        "medic": {
            "room_key": "branch_a", "id": "exp02_f03_medic", "name": "药房值班员",
            "role": "医药 AI · 守在第3层药房", "accent": [0.58, 0.86, 0.78],
            "text": "迷宫里的病人都在爬……那些护士，她们不从地面来。药我留了一份，拿上就走吧，抢救室不是病房。",
            "position_local_m": [-5.0, -4.0],
            "supplies": [
                {"item_id": "item_health_potion", "count": 1},
                {"item_id": "item_battery_s", "count": 1},
            ],
        },
        "corridor_packs": corridor_packs,
        "dead_end_packs": dead_end_packs,
        "corner_ambush": corner_ambush,
        "crawl_events": crawl_events,
        "miniboss": {
            "room_key": "room_04", "boss_content_id": "boss_abyss_archivist_95",
            "display_name": "抢救室吞噬者", "temporary_asset": True,
            "max_hp": 520, "damage": 18, "speed": 2.2, "boss_scale": 0.92,
            "position_local_m": [0.0, -8.0],
            "minions": {
                "kind": "melee_chaser", "count": 10,
                "origin_local_m": [3.0, -3.0], "axis_local_m": [0.0, 1.0], "spread_m": 1.35,
            },
            "hook": {
                "interval_sec": 3.2, "range_m": 16.0, "pull_speed_mps": 9.0, "eat_distance_m": 1.7,
            },
        },
    }

def main():
    furnish = build_layout()
    write_design_sources()
    write_json(DATA / "gameplay/floor_03_gameplay.json", build_floor3_gameplay())



def merge_intervals(items):
    if not items:
        return []
    items = sorted(items)
    out = [list(items[0])]
    for a, b in items[1:]:
        if a <= out[-1][1] + 1e-6:
            out[-1][1] = max(out[-1][1], b)
        else:
            out.append([a, b])
    return [tuple(x) for x in out]


def subtract_openings(intervals, openings):
    out = []
    for a, b in intervals:
        pieces = [(a, b)]
        for oa, ob in openings:
            nxt = []
            for x, y in pieces:
                if ob <= x + 1e-6 or oa >= y - 1e-6:
                    nxt.append((x, y))
                else:
                    if oa > x + 1e-6:
                        nxt.append((x, oa))
                    if ob < y - 1e-6:
                        nxt.append((ob, y))
            pieces = nxt
        out.extend(pieces)
    return out


def append_box(boxes, **kw):
    boxes.append(kw)


def build_floor_geometry(fl):
    boxes = []
    hlines: dict[float, list[tuple[float, float]]] = {}
    vlines: dict[float, list[tuple[float, float]]] = {}
    hopen: dict[float, set[tuple[float, float]]] = {}
    vopen: dict[float, set[tuple[float, float]]] = {}
    def rnd(v):
        return round(v, 4)
    full_height_openings = set()
    for r in fl["rooms"]:
        cx, cy = r["center"]
        sx, sy = r["size"]
        x0, x1, y0, y1 = cx - sx / 2, cx + sx / 2, cy - sy / 2, cy + sy / 2
        hlines.setdefault(rnd(y0), []).append((rnd(x0), rnd(x1)))
        hlines.setdefault(rnd(y1), []).append((rnd(x0), rnd(x1)))
        vlines.setdefault(rnd(x0), []).append((rnd(y0), rnd(y1)))
        vlines.setdefault(rnd(x1), []).append((rnd(y0), rnd(y1)))
        if r["template_id"] == "bridge_60x50":
            # Two 15x30 end platforms + 30x10 east-west deck; central 30x30 opening stays empty to z=-12.
            for cx2, cy2, sx2, sy2 in ((cx - 22.5, cy, 15, 30), (cx + 22.5, cy, 15, 30), (cx, cy, 30, 10)):
                append_box(boxes, id=f"floor_{r['key']}_{len(boxes)}", kind="floor", room_key=r["key"], center_m=[cx2, cy2, -0.10], size_m=[sx2, sy2, 0.20], yaw_deg=0.0)
            append_box(boxes, id=f"pit_bottom_{r['key']}", kind="pit_floor", room_key=r["key"], center_m=[cx, cy, -12.1], size_m=[30, 30, 0.2], yaw_deg=0.0)
            # East/west pit walls are interrupted by the 10 m deck; north/south pit walls are continuous.
            for wx in (cx - 15, cx + 15):
                for seg_cy, seg_len in ((cy - 10, 10.0), (cy + 10, 10.0)):
                    append_box(boxes, id=f"pit_wall_x_{r['key']}_{wx}_{seg_cy}", kind="pit_wall", room_key=r["key"], center_m=[wx, seg_cy, -6.0], size_m=[T, seg_len, 12.0], yaw_deg=0.0)
            for wy in (cy - 15, cy + 15):
                append_box(boxes, id=f"pit_wall_y_{r['key']}_{wy}", kind="pit_wall", room_key=r["key"], center_m=[cx, wy, -6.0], size_m=[30, T, 12.0], yaw_deg=0.0)
            # Bridge side drop walls and S1 guard rails (1.1 m) run east-west on the deck's long sides.
            for by in (cy - 5.0, cy + 5.0):
                append_box(boxes, id=f"bridge_drop_{r['key']}_{by}", kind="pit_wall", room_key=r["key"], center_m=[cx, by, -6.0], size_m=[30, T, 12.0], yaw_deg=0.0)
                append_box(boxes, id=f"bridge_rail_{r['key']}_{by}", kind="rail", room_key=r["key"], center_m=[cx, by, 0.55], size_m=[30, 0.14, 1.10], yaw_deg=0.0)
        else:
            append_box(boxes, id=f"floor_{r['key']}", kind="floor", room_key=r["key"], center_m=[cx, cy, -0.10], size_m=[sx, sy, 0.20], yaw_deg=0.0)
        for p in r["_ports"]:
            door_width = float(p.get("width_m", DOOR_W))
            side = classify_port(r, p)
            wx, wy = cx + p["position_m"][0], cy + p["position_m"][1]
            if side in ("north", "south"):
                line = rnd(wy)
                hopen.setdefault(line, set()).add((rnd(wx - door_width / 2), rnd(wx + door_width / 2)))
            else:
                line = rnd(wx)
                vopen.setdefault(line, set()).add((rnd(wy - door_width / 2), rnd(wy + door_width / 2)))
            if p.get("open_passage"):
                full_height_openings.add((rnd(wx), rnd(wy)))
    def emit_wall_boxes(horiz, line, intervals, openings):
        merged = merge_intervals(intervals)
        solid = subtract_openings(merged, sorted(openings))
        for a, b in solid:
            if b - a < 0.01:
                continue
            if horiz:
                append_box(boxes, id=f"wall_h_{line}_{a:.2f}_{b:.2f}", kind="wall", center_m=[(a + b) / 2, line, H / 2], size_m=[b - a, T, H], yaw_deg=0.0)
            else:
                append_box(boxes, id=f"wall_v_{line}_{a:.2f}_{b:.2f}", kind="wall", center_m=[line, (a + b) / 2, H / 2], size_m=[T, b - a, H], yaw_deg=0.0)
        for a, b in sorted(openings):
            mid = (a + b) / 2
            if ((mid, line) if horiz else (line, mid)) in full_height_openings:
                continue
            if horiz:
                append_box(boxes, id=f"frame_h_{line}_{a:.2f}", kind="frame", center_m=[mid, line, (DOOR_H + LINTEL_Z) / 2], size_m=[b - a, T, LINTEL_Z - DOOR_H], yaw_deg=0.0)
                append_box(boxes, id=f"lintel_h_{line}_{a:.2f}", kind="lintel", center_m=[mid, line, (LINTEL_Z + H) / 2], size_m=[b - a, T, H - LINTEL_Z], yaw_deg=0.0)
            else:
                append_box(boxes, id=f"frame_v_{line}_{a:.2f}", kind="frame", center_m=[line, mid, (DOOR_H + LINTEL_Z) / 2], size_m=[T, b - a, LINTEL_Z - DOOR_H], yaw_deg=0.0)
                append_box(boxes, id=f"lintel_v_{line}_{a:.2f}", kind="lintel", center_m=[line, mid, (LINTEL_Z + H) / 2], size_m=[T, b - a, H - LINTEL_Z], yaw_deg=0.0)
    for line, intervals in hlines.items():
        emit_wall_boxes(True, line, intervals, hopen.get(line, set()))
    for line, intervals in vlines.items():
        emit_wall_boxes(False, line, intervals, vopen.get(line, set()))
    for r in fl["rooms"]:
        for item in r["_furniture"]:
            w, d, h = item["size_m"]
            wx, wy = item["world_origin_m"]
            append_box(boxes, id=item["instance_id"], kind="furniture", room_key=r["key"], prototype_id=item["prototype_id"], category=item["category"], asset_state=item["asset_state"], center_m=[wx, wy, h / 2], size_m=[w, d, h], yaw_deg=item["yaw_deg_plan"], rotation_y_deg_godot=item["rotation_y_deg_godot"], rotation_z_deg_blender=item["rotation_z_deg_blender"])
    return boxes


def build_geometry(furnished_floors):
    floors = []
    for fi, fl in enumerate(furnished_floors):
        boxes = build_floor_geometry(fl)
        xs, ys = [], []
        for r in fl["rooms"]:
            xs.extend([r["center"][0] - r["size"][0] / 2, r["center"][0] + r["size"][0] / 2])
            ys.extend([r["center"][1] - r["size"][1] / 2, r["center"][1] + r["size"][1] / 2])
        floors.append({"floor_index": fi, "floor_number": fl["floor_number"], "tag": fl["tag"], "name": fl["name"], "bounds_plan_m": {"x": [min(xs), max(xs)], "y": [min(ys), max(ys)]}, "boxes": boxes})
    return {"schema": "shellstorm2.expedition02.s1_geometry", "schema_version": 1, "level_id": "expedition_02", "coordinate_system": {"plan": "x east, y south; z up", "godot": "x east, y up, z south", "blender": "x east, y north(-plan_y), z up"}, "wall_height_m": H, "wall_thickness_m": T, "door_contract": {"width_m": DOOR_W, "clear_height_m": DOOR_H, "lintel_bottom_m": LINTEL_Z}, "floors": floors}


def build_furnishing_doc(furnished_floors):
    floors = []
    for fi, fl in enumerate(furnished_floors):
        rooms = []
        for r in fl["rooms"]:
            items = [{k: v for k, v in item.items() if not k.startswith("_")} for item in r["_furniture"]]
            counts = {c: sum(1 for x in items if x["category"] == c) for c in ("small", "medium", "large")}
            rooms.append({"room_key": r["key"], "name_zh": r["name"], "template_id": r["template_id"], "counts": counts, "instances": items})
        floors.append({"floor_index": fi, "floor_number": fl["floor_number"], "tag": fl["tag"], "rooms": rooms})
    return {"schema": "shellstorm2.expedition02.s1_furnishing_placement", "schema_version": 1, "level_id": "expedition_02", "status": "S1 whitebox placement; small prototypes are explicit placeholders", "rule": {"corridor_furniture": 0, "base_per_room": {"small": 2, "medium": 2, "large": 2}, "structural_cover": "additional room-specific banks", "grounded": True, "tilt_allowed": True, "forbidden": ["room_corners", "door_clearance", "accessible_concave_notches", "bridge_pit_or_bridge_deck"]}, "prototypes": PROTOTYPES, "floors": floors}


def raster_check(furnished_floors):
    STEP = 0.2
    PLAYER_R = 0.34
    reports = []
    for fi, fl in enumerate(furnished_floors):
        boxes = build_floor_geometry(fl)
        floor_boxes = [b for b in boxes if b["kind"] == "floor"]
        blockers = [b for b in boxes if b["kind"] in ("wall", "frame", "lintel", "furniture", "rail", "pit_wall")]
        cell_kind: dict[tuple[int, int], bool] = {}
        for fb in floor_boxes:
            cx, cy, _ = fb["center_m"]
            sx, sy, _ = fb["size_m"]
            ix0, ix1 = round((cx - sx / 2 + 0.05) / STEP), round((cx + sx / 2 - 0.05) / STEP)
            iy0, iy1 = round((cy - sy / 2 + 0.05) / STEP), round((cy + sy / 2 - 0.05) / STEP)
            for ix in range(ix0, ix1 + 1):
                for iy in range(iy0, iy1 + 1):
                    cell_kind[(ix, iy)] = True
        blocked = set()
        for b in blockers:
            cx, cy, _ = b["center_m"]
            sx, sy, sz = b["size_m"]
            zmin = b["center_m"][2] - sz / 2
            zmax = b["center_m"][2] + sz / 2
            if zmax < 0.4 or zmin > 1.2:
                continue
            deg = b.get("yaw_deg", 0.0)
            a = math.radians(-deg)
            ca, sa = math.cos(a), math.sin(a)
            rad = math.hypot(sx / 2, sy / 2) + PLAYER_R
            ix0, ix1 = math.floor((cx - rad) / STEP), math.ceil((cx + rad) / STEP)
            iy0, iy1 = math.floor((cy - rad) / STEP), math.ceil((cy + rad) / STEP)
            for ix in range(ix0, ix1 + 1):
                if (ix, iy0) not in cell_kind and not any((ix, iy) in cell_kind for iy in range(iy0, iy1 + 1)):
                    continue
                for iy in range(iy0, iy1 + 1):
                    if (ix, iy) not in cell_kind or (ix, iy) in blocked:
                        continue
                    dx, dy = ix * STEP - cx, iy * STEP - cy
                    lx = dx * ca - dy * sa
                    ly = dx * sa + dy * ca
                    if abs(lx) <= sx / 2 + PLAYER_R and abs(ly) <= sy / 2 + PLAYER_R:
                        blocked.add((ix, iy))
        free = set(cell_kind) - blocked
        entry = next(r for r in fl["rooms"] if r["role"] == "stair_entry")
        start_candidates = [c for c in free if abs(c[0] * STEP - entry["center"][0]) <= 1.2 and abs(c[1] * STEP - entry["center"][1]) <= 1.2]
        if not start_candidates:
            raise RuntimeError(f"no free entry cell {fl['tag']}")
        start = start_candidates[0]
        seen = {start}
        stack = [start]
        while stack:
            ix, iy = stack.pop()
            for nx, ny in ((ix + 1, iy), (ix - 1, iy), (ix, iy + 1), (ix, iy - 1)):
                n = (nx, ny)
                if n in free and n not in seen:
                    seen.add(n)
                    stack.append(n)
        unreachable = free - seen
        door_checks = []
        for r in fl["rooms"]:
            cx, cy = r["center"]
            for p in r["_ports"]:
                side = classify_port(r, p)
                wx, wy = cx + p["position_m"][0], cy + p["position_m"][1]
                inv = p["outward"]
                px = wx - inv[0] * 0.9
                py = wy - inv[1] * 0.9
                ix, iy = int(round(px / STEP)), int(round(py / STEP))
                ok = (ix, iy) in seen
                door_checks.append({"room": r["key"], "target": p["target"], "reachable": ok})
        room_checks = []
        for r in fl["rooms"]:
            rc = []
            for item in r["_furniture"]:
                cx, cy = item["world_origin_m"]
                w, d, h = item["size_m"]
                yaw = item["yaw_deg_plan"]
                # Validate all forbidden-zone relations against the actual placed OBB.
                o = obb_corners(*item["local_origin_m"], w, d, yaw)
                c_rects = corner_rects(r)
                d_rects = [door_clear_rect(r, p) for p in r["_ports"] + r["_runtime_ports"]]
                zones = zones_for_room(r)
                inside_zone = any(obb_in_rect(o, z) for z in zones)
                if any(obb_aabb_overlap(o, c) for c in c_rects):
                    raise RuntimeError(f"corner violation {r['key']} {item['prototype_id']}")
                if any(obb_aabb_overlap(o, dr) for dr in d_rects):
                    raise RuntimeError(f"door clearance violation {r['key']} {item['prototype_id']}")
                if not inside_zone:
                    raise RuntimeError(f"outside accessible zone {r['key']} {item['prototype_id']} local={o} zones={zones}")
                if item["base_z_m"] != 0.0:
                    raise RuntimeError(f"not grounded {r['key']} {item['prototype_id']}")
                rc.append(True)
            room_checks.append({"room": r["key"], "furniture_ok": all(rc), "instances": len(rc)})
        report = {"floor_index": fi, "floor": fl["tag"], "grid_step_m": STEP, "player_radius_m": PLAYER_R, "free_cells": len(free), "reachable_cells": len(seen), "blocked_cells": len(blocked), "unreachable_cells": len(unreachable), "unreachable_cells_sample": [[round(ix * STEP, 2), round(iy * STEP, 2)] for ix, iy in sorted(unreachable)[:16]], "all_doors_reachable": all(x["reachable"] for x in door_checks), "door_checks": door_checks, "rooms": room_checks, "furniture_count": sum(len(r["_furniture"]) for r in fl["rooms"]), "ok": len(unreachable) == 0 and all(x["reachable"] for x in door_checks) and all(x["furniture_ok"] for x in room_checks)}
        if not report["ok"]:
            raise RuntimeError(f"raster connectivity failed {report}")
        if fi:
            report["routes"] = lower_floors.routes(fl["floor_number"], free, STEP)
            n = fl["floor_number"]
            write_json(DATA / "gameplay" / f"floor_{n:02d}_gameplay.json", {**lower_floors.gameplay(n), "routes": report["routes"]})
        reports.append(report)
    return reports


def main():
    furnish = build_layout()
    write_design_sources()
    write_json(DATA / "gameplay/floor_03_gameplay.json", build_floor3_gameplay())

    write_json(DATA / "furnishing_placement.json", build_furnishing_doc(furnish))
    geometry = build_geometry(furnish)
    write_json(DATA / "validation/scene_geometry.json", geometry)
    report = raster_check(furnish)
    summary = {
        "schema": "shellstorm2.expedition02.s1_validation", "schema_version": 1, "level_id": "expedition_02",
        "wall_height_m": H, "wall_thickness_m": T, "door_contract": geometry["door_contract"],
        "floor_count": len(FLOORS), "room_count": sum(len(f["rooms"]) for f in FLOORS),
        "furniture_count": sum(len(r["_furniture"]) for f in furnish for r in f["rooms"]),
        "base_per_room_category_rule": {"small": 2, "medium": 2, "large": 2},
        "furniture_geometry_rules": ["not_in_room_corners", "not_in_door_clearance", "not_in_bridge_pit", "not_on_bridge_deck", "grounded_z0", "no_overlap_clearance_0.28m", "all_room_footprints_rect_or_rect_union_after_explicit_rect_variant"],
        "raster_connectivity": report,
        "all_ok": all(x["ok"] for x in report),
    }
    write_json(VALIDATION / "s1_geometry_and_furnishing_qa.json", summary)
    RENDERS.mkdir(parents=True, exist_ok=True)
    (RENDERS / "s1_geometry_overview.txt").write_bytes((
        "Expedition 02 S1 whitebox source values\r\n"
        f"walls={H} m thickness={T} m; door={DOOR_W}x{DOOR_H} m lintel_bottom={LINTEL_Z} m\r\n"
        f"floors={summary['floor_count']} rooms={summary['room_count']} furniture={summary['furniture_count']}\r\n"
        "lower corridors empty; furnished rooms: 2 small + 2 medium + 2 large plus authored cover; corners/door clearance/bridge pit excluded\r\n"
    ).encode("utf-8"))
    print("EXPEDITION02_S1_GENERATED", json.dumps({"floors": len(FLOORS), "rooms": summary["room_count"], "furniture": summary["furniture_count"], "qa_ok": summary["all_ok"]}, ensure_ascii=False))


if __name__ == "__main__":
    main()
