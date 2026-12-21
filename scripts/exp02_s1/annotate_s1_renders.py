"""Write labelled S1 review images and the capture manifest for Expedition 02."""
from __future__ import annotations

import hashlib
import json
import math
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art_source/design/whitebox/tower_zones/expedition_02/v001"
GEOMETRY = SRC / "data/validation/scene_geometry.json"
FURNISHING = SRC / "data/furnishing_placement.json"
RENDERS = SRC / "renders"

WIDTH, HEIGHT = 2000, 2000
LEGEND_H = 180
FONT_CN = Path("C:/Windows/Fonts/msyh.ttc")
FONT_BOLD = Path("C:/Windows/Fonts/msyhbd.ttc")

COLORS = {
    "background": (24, 28, 34),
    "panel": (18, 21, 26),
    "text": (240, 244, 248),
    "muted": (175, 185, 198),
    "grid": (105, 115, 128),
    "main": (66, 203, 245),
    "branch": (255, 194, 71),
    "door": (255, 84, 84),
    "entry": (77, 216, 146),
    "exit": (255, 128, 82),
    "large": (57, 100, 166),
    "medium": (72, 154, 111),
    "small": (211, 151, 46),
    "pit": (17, 21, 27),
}


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT_BOLD if bold else FONT_CN), size)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def plan_to_pixel(floor: dict, x: float, y: float) -> tuple[float, float]:
    bounds = floor["bounds_plan_m"]
    x0, x1 = bounds["x"]
    y0, y1 = bounds["y"]
    side = max(x1 - x0, y1 - y0) * 1.06
    cx = (x0 + x1) * 0.5
    cy = (y0 + y1) * 0.5
    px = (x - cx) / side * WIDTH + WIDTH / 2
    py = (y - cy) / side * HEIGHT + HEIGHT / 2
    return px, py


def pixel_box(floor: dict, rect: tuple[float, float, float, float]) -> tuple[float, float, float, float]:
    a = plan_to_pixel(floor, rect[0], rect[1])
    b = plan_to_pixel(floor, rect[2], rect[3])
    return min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1])


def dashed_line(draw: ImageDraw.ImageDraw, start: tuple[float, float], end: tuple[float, float], fill, width=4, dash=18, gap=11):
    dx, dy = end[0] - start[0], end[1] - start[1]
    length = math.hypot(dx, dy)
    if length <= 0:
        return
    ux, uy = dx / length, dy / length
    offset = 0.0
    while offset < length:
        end_offset = min(offset + dash, length)
        draw.line(
            (start[0] + ux * offset, start[1] + uy * offset, start[0] + ux * end_offset, start[1] + uy * end_offset),
            fill=fill,
            width=width,
        )
        offset += dash + gap


def label(draw: ImageDraw.ImageDraw, xy: tuple[float, float], text: str, fill, size=22, bold=False, anchor="mm", stroke=4, stroke_fill=(15, 18, 23)):
    draw.text(xy, text, font=font(size, bold), fill=fill, anchor=anchor, stroke_width=stroke, stroke_fill=stroke_fill)


def draw_problem_panel(draw: ImageDraw.ImageDraw, subtitle: str, floor: dict, furniture_room: dict) -> None:
    # Compact review sheet in the upper-left corner, away from the occupied footprint when possible.
    x, y, w, h = 34, 30, 585, 230
    draw.rounded_rectangle((x, y, x + w, y + h), radius=18, fill=COLORS["panel"], outline=(67, 78, 92), width=2)
    draw.text((x + 24, y + 18), "远征02 · 破旧医院  /  S1 白盒审阅", font=font(29, True), fill=COLORS["text"])
    draw.text((x + 24, y + 62), subtitle, font=font(22), fill=COLORS["muted"])
    draw.text((x + 24, y + 100), f"房间 {len(furniture_room['rooms'])} · 家具 {len([i for r in furniture_room['rooms'] for i in r['instances']])} · 12.0 m 墙高", font=font(20), fill=COLORS["muted"])
    legend = [
        ("small", "小件 ×2"),
        ("medium", "中件 ×2"),
        ("large", "大件 ×2"),
    ]
    cx = x + 24
    for key, text in legend:
        draw.rounded_rectangle((cx, y + 146, cx + 28, y + 174), radius=5, fill=COLORS[key])
        draw.text((cx + 39, y + 143), text, font=font(19), fill=COLORS["text"])
        cx += 176
    draw.text((x + 24, y + 194), "实心块 = 家具占位  · 空心框 = 1.8 m 角区禁摆", font=font(18), fill=COLORS["muted"])


def draw_footer(draw: ImageDraw.ImageDraw, floor: dict) -> None:
    y = HEIGHT + 18
    draw.rectangle((0, HEIGHT, WIDTH, HEIGHT + LEGEND_H), fill=COLORS["panel"])
    draw.line((0, HEIGHT, WIDTH, HEIGHT), fill=(68, 78, 92), width=2)
    draw.text((44, y), f"{floor['tag']} · {floor['name']}", font=font(32, True), fill=COLORS["text"])
    draw.text((44, y + 54), "主路：实线 / 四角禁摆：空心 \n门洞：红框\n入口/楼梯：绿框 · 撤离：橙框", font=font(20), fill=COLORS["muted"], spacing=7)
    draw.text((WIDTH - 42, y + 22), "S1 WHITEBOX REVIEW", font=font(24, True), fill=COLORS["text"], anchor="ra")
    draw.text((WIDTH - 42, y + 68), "顶视正交 · +x 东 / +y 南 · 单位 m", font=font(20), fill=COLORS["muted"], anchor="ra")


def draw_floor(floor: dict, furniture_floor: dict) -> Path:
    source = RENDERS / f"floor{floor['floor_number']}_top.png"
    image = Image.open(source).convert("RGB")
    if image.size != (WIDTH, HEIGHT):
        raise ValueError(f"unexpected source render size: {source} {image.size}")
    canvas = Image.new("RGB", (WIDTH, HEIGHT + LEGEND_H), COLORS["background"])
    canvas.paste(image, (0, 0))
    draw = ImageDraw.Draw(canvas)

    furniture_by_room = {room["room_key"]: room for room in furniture_floor["rooms"]}
    rooms_by_key = {}
    for room in furniture_floor["rooms"]:
        # Geometry is keyed by floor index in the source data; room centres come from the
        # plan floor JSON through the matching geometry floor box.
        rooms_by_key[room["room_key"]] = room

    geometry_boxes = floor["boxes"]
    floors_by_room = {}
    for box in geometry_boxes:
        if box["kind"] == "floor":
            floors_by_room[box["room_key"]] = box

    # Floor plates and room name plates.
    for key, box in floors_by_room.items():
        cx, cy, _ = box["center_m"]
        sx, sy, _ = box["size_m"]
        rect = (cx - sx / 2, cy - sy / 2, cx + sx / 2, cy + sy / 2)
        x0, y0, x1, y1 = pixel_box(floor, rect)
        draw.rectangle((x0, y0, x1, y1), outline=(210, 220, 230), width=3)
        room = rooms_by_key.get(key, {})
        label_text = room.get("name_zh") or key
        title = f"{key}  {label_text}" if key not in ("entry", "exit_stair", "extraction") else f"{key}  {label_text}"
        label(draw, ((x0 + x1) / 2, (y0 + y1) / 2), title, (240, 246, 251), size=23 if key in ("entry", "exit_stair", "extraction") else 28, bold=True)

    # Bridge pit and deck labels are drawn before furniture so their dark void reads clearly.
    if floor["floor_number"] == 2:
        for box in geometry_boxes:
            if box["kind"] == "pit_floor":
                cx, cy, _ = box["center_m"]
                sx, sy, _ = box["size_m"]
                x0, y0, x1, y1 = pixel_box(floor, (cx - sx / 2, cy - sy / 2, cx + sx / 2, cy + sy / 2))
                draw.rectangle((x0, y0, x1, y1), outline=(255, 113, 92), width=8)
                label(draw, ((x0 + x1) / 2, (y0 + y1) / 2), "塌陷坑 30×30 m", (255, 166, 142), size=30, bold=True)
            if box["kind"] == "bridge_deck":
                cx, cy, _ = box["center_m"]
                sx, sy, _ = box["size_m"]
                x0, y0, x1, y1 = pixel_box(floor, (cx - sx / 2, cy - sy / 2, cx + sx / 2, cy + sy / 2))
                draw.rectangle((x0, y0, x1, y1), outline=(116, 198, 255), width=7)
                label(draw, ((x0 + x1) / 2, y0 + 26), "跨桥 10 m · 净空", (191, 226, 255), size=24, bold=True)

    # Corner exclusion zones: outlined rather than filled so the underlying geometry remains readable.
    for box in floors_by_room.values():
        cx, cy, _ = box["center_m"]
        sx, sy, _ = box["size_m"]
        x0, y0, x1, y1 = pixel_box(floor, (cx - sx / 2, cy - sy / 2, cx + sx / 2, cy + sy / 2))
        for rx0, ry0, rx1, ry1 in ((x0, y0, x0 + 78, y0 + 78), (x1 - 78, y0, x1, y0 + 78), (x0, y1 - 78, x0 + 78, y1), (x1 - 78, y1 - 78, x1, y1)):
            draw.rectangle((rx0, ry0, rx1, ry1), outline=(134, 143, 155), width=2)

    # Ports.
    for box in geometry_boxes:
        if box["kind"] not in ("frame", "lintel"):
            continue
        cx, cy, _ = box["center_m"]
        sx, sy, _ = box["size_m"]
        x0, y0, x1, y1 = pixel_box(floor, (cx - sx / 2, cy - sy / 2, cx + sx / 2, cy + sy / 2))
        draw.rectangle((x0 - 4, y0 - 4, x1 + 4, y1 + 4), outline=COLORS["door"], width=4)
        if box["kind"] == "frame":
            label(draw, ((x0 + x1) / 2, (y0 + y1) / 2), "门", (255, 170, 170), size=18, bold=True, stroke=3)

    # Furniture instances: colour by category and label a short prototype id.
    for key, room in furniture_by_room.items():
        for instance in room["instances"]:
            x, y = instance["world_origin_m"]
            w, d, _ = instance["size_m"]
            yaw = math.radians(instance["yaw_deg_plan"])
            corners = []
            for dx, dy in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)):
                px = x + dx * math.cos(yaw) - dy * math.sin(yaw)
                py = y + dx * math.sin(yaw) + dy * math.cos(yaw)
                corners.append(plan_to_pixel(floor, px, py))
            color = COLORS[instance["category"]]
            draw.polygon(corners, fill=color, outline=(238, 244, 248))
            # Draw a dot + number near the centroid; full labels are in the room tables.
            cx = sum(p[0] for p in corners) / 4
            cy = sum(p[1] for p in corners) / 4
            marker = instance["prototype_id"].split("_", 1)[0]
            if (min(p[0] for p in corners) - max(p[0] for p in corners)) ** 2 + (min(p[1] for p in corners) - max(p[1] for p in corners)) ** 2 < 600:
                label(draw, (cx, cy), marker, (255, 255, 255), size=13, bold=True, stroke=2)

    # Main path / branch path overlays from the furniture room order and template metadata.
    # Use centre-to-centre lines clipped visually to room centres; room IDs are kept in the JSON tables.
    floor_number = int(floor["floor_number"])
    route_keys = {
        3: ["entry", "room_01", "branch_a", "room_02",
            "t0", "t2", "t1", "m0", "m2", "m1", "b0", "b1", "b2",
            "v1", "v2", "v3", "v4", "v5", "v6", "corner_hall",
            "room_20_a1", "room_20_a2", "room_20_a3", "room_20_a4", "room_20_a5",
            "room_20_b1", "room_20_b2", "room_20_b3", "room_20_b4", "room_20_b5",
            "room_20_b6", "room_20_b7", "room_20_b8", "room_04", "exit_stair"],
        2: ["entry", "room_01", "branch_c", "room_02", "branch_d", "room_03", "room_04", "branch_e", "exit_stair"],
        1: ["entry", "room_01", "room_02", "branch_a", "branch_b", "room_03", "room_04", "extraction"],
    }
    main_order = {
        3: ["entry", "room_01", "room_02", "m1", "v2", "t1", "t2", "corner_hall", "v1", "m2", "v3", "b1", "b0", "room_04", "exit_stair"],
        2: ["entry", "room_01", "room_02", "room_03", "room_04", "exit_stair"],
        1: ["entry", "room_01", "room_02", "room_03", "room_04", "extraction"],
    }
    branch_parent = {
        3: {"branch_a": "room_02", "branch_b": "room_04"},
        2: {"branch_c": "room_01", "branch_d": "room_02", "branch_e": "room_04"},
        1: {"branch_a": "room_02", "branch_b": "room_03"},
    }
    centre_by_key = {}
    for key, box in floors_by_room.items():
        cx, cy, _ = box["center_m"]
        centre_by_key[key] = plan_to_pixel(floor, cx, cy)
    for a, b in zip(main_order[floor_number], main_order[floor_number][1:]):
        if a in centre_by_key and b in centre_by_key:
            dashed_line(draw, centre_by_key[a], centre_by_key[b], COLORS["main"], width=7, dash=28, gap=14)
    for key, parent in branch_parent[floor_number].items():
        if parent in centre_by_key and key in centre_by_key:
            dashed_line(draw, centre_by_key[parent], centre_by_key[key], COLORS["branch"], width=6, dash=18, gap=11)

    # Entry / exit role badges.
    for key, box in floors_by_room.items():
        if key not in ("entry", "exit_stair", "extraction"):
            continue
        cx, cy, _ = box["center_m"]
        x, y = plan_to_pixel(floor, cx, cy)
        badge = {"entry": ("入口", COLORS["entry"]), "exit_stair": ("下行楼梯", COLORS["exit"]), "extraction": ("撤离", COLORS["exit"])}[key]
        draw.rounded_rectangle((x - 76, y + 28, x + 76, y + 68), radius=12, fill=badge[1])
        draw.text((x, y + 38), badge[0], font=font(22, True), fill=(13, 18, 23), anchor="ma")

    draw_problem_panel(draw, floor["name"], floor, furniture_floor)
    draw_footer(draw, floor)
    out = RENDERS / f"floor{floor['floor_number']}_top_annotated.png"
    canvas.save(out)
    return out


def main() -> None:
    geometry = json.loads(GEOMETRY.read_text(encoding="utf-8"))
    furnishing = json.loads(FURNISHING.read_text(encoding="utf-8"))
    by_number = {int(floor["floor_number"]): floor for floor in furnishing["floors"]}
    captures = []
    for floor in geometry["floors"]:
        number = int(floor["floor_number"])
        annotated = draw_floor(floor, by_number[number])
        source = RENDERS / f"floor{number}_top.png"
        bounds = floor["bounds_plan_m"]
        x0, x1 = bounds["x"]
        y0, y1 = bounds["y"]
        captures.append({
            "floor_number": number,
            "tag": floor["tag"],
            "name": floor["name"],
            "source_render": f"renders/{source.name}",
            "annotated_render": f"renders/{annotated.name}",
            "source_render_sha256": sha256(source),
            "annotated_render_sha256": sha256(annotated),
            "camera": {
                "type": "ORTHOGRAPHIC_TOP_DOWN",
                "center_m": [(x0 + x1) * 0.5, (y0 + y1) * 0.5],
                "ortho_scale_m": max(x1 - x0, y1 - y0) * 1.06,
                "up_axis_in_image": "+y_plan_is_down",
            },
            "image_px": [WIDTH, HEIGHT],
        })
    section = RENDERS / "section_wall_door.png"
    manifest = {
        "schema": "shellstorm2.expedition02.s1_capture_manifest",
        "schema_version": 1,
        "level_id": "expedition_02",
        "stage": "S1_whitebox",
        "captured_at": datetime.now(timezone.utc).isoformat(),
        "renderer": "Blender 5.2 LTS / EEVEE Next",
        "coordinate_frame": {"plan": "x east, y south; z up", "image": "plan +y points down", "unit": "m"},
        "wall_height_m": geometry["wall_height_m"],
        "door_contract": geometry["door_contract"],
        "floors": captures,
        "section": {
            "source_render": f"renders/{section.name}",
            "source_render_sha256": sha256(section),
            "camera": {"type": "ORTHOGRAPHIC", "location_m": [6.0, -26.0, 7.6], "target_m": [0.0, 0.0, 6.0], "ortho_scale_m": 18.0},
            "shows": "12.0 m wall, 2.2 m wide × 2.5 m clear door, lintel lower edge at 2.8 m",
        },
        "note": "对白盒顶视审阅图的采集清单；标注图仅叠加房名、主支线、门洞、角区禁摆框和家具占位色块，不改变底图。S1 已接入正式运行时白盒入口，正式美术与怪物尚未接入。",
    }
    (RENDERS / "capture_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("EXPEDITION02_S1_ANNOTATED", len(captures), "floors", "manifest", RENDERS / "capture_manifest.json")


if __name__ == "__main__":
    main()
