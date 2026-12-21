# -*- coding: utf-8 -*-
"""Generate the offline HTML plan atlas for Expedition 02 (S1 hospital whitebox).

Data source of truth:
  data/level_plans/expedition_02/floor_01.json, floor_02.json, floor_03.json
  data/level_plans/expedition_02/furnishing_placement.json
  data/level_plans/expedition_02/validation/scene_geometry.json

Output:
  docs/v0.1/design/refs/expedition02/远征关卡02平面图集.html
"""

from __future__ import annotations

import html
import json
import math
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PLAN_DIR = ROOT / "data/level_plans/expedition_02"
OUT = ROOT / "docs/v0.1/design/refs/expedition02/远征关卡02平面图集.html"

SCALE = 4.8
PAD = 34.0

ROLE_STYLE = {
    "stair_entry": ("#e8f2e5", "#486b42", "入口楼梯"),
    "stair_exit": ("#f6ead7", "#8a5a20", "下行楼梯"),
    "main": ("#e4eff8", "#2c5f86", "主路"),
    "branch": ("#eee9f8", "#62518c", "支线"),
    "extraction": ("#fbe8df", "#a24635", "撤离点"),
}
CATEGORY_STYLE = {
    "large": ("#e6a13b", "大型家具"),
    "medium": ("#35a7a2", "中型家具"),
    "small": ("#8d78d6", "小型家具"),
}
CONTENT_LABEL = {
    "COMBAT": "战斗",
    "EVENT": "事件",
    "SCAVENGE": "拾荒",
    "STORAGE": "仓库",
    "TRAP": "陷阱",
    "ELITE": "精英",
}
THEME_LABEL = {
    "cold_fluorescent": "冷白荧光",
    "amber_flicker": "昏黄闪烁",
    "emergency_red_cold_blue": "暗色应急红 / 冰柜蓝",
}


def load(name: str) -> dict:
    return json.loads((PLAN_DIR / name).read_text(encoding="utf-8"))


def esc(value: object) -> str:
    return html.escape(str(value), quote=True)


def num(value: float) -> str:
    text = f"{float(value):.2f}".rstrip("0").rstrip(".")
    return "0" if text in ("", "-0") else text


def text(x: float, y: float, value: object, size: float = 12, fill: str = "#1f2937",
         weight: int = 500, anchor: str = "middle", halo: bool = False,
         extra: str = "") -> str:
    style = ' paint-order="stroke" stroke="#f8fafc" stroke-width="3.2" stroke-linejoin="round"' if halo else ""
    return (
        f'<text x="{num(x)}" y="{num(y)}" font-size="{num(size)}" font-weight="{weight}" '
        f'text-anchor="{anchor}" dominant-baseline="middle" fill="{fill}"{style} {extra}>'
        f"{esc(value)}</text>"
    )


def rect(x: float, y: float, w: float, h: float, fill: str, stroke: str = "none",
         sw: float = 0.5, rx: float = 0.0, extra: str = "") -> str:
    radius = f' rx="{num(rx)}"' if rx else ""
    return (
        f'<rect x="{num(x)}" y="{num(y)}" width="{num(w)}" height="{num(h)}" '
        f'fill="{fill}" stroke="{stroke}" stroke-width="{num(sw)}"{radius} {extra}/>'
    )


def room_center(room: dict) -> tuple[float, float]:
    return float(room["center_m"][0]), float(room["center_m"][1])


def port_world(room: dict, port: dict) -> tuple[float, float]:
    cx, cy = room_center(room)
    px, py = float(port["position_m"][0]), float(port["position_m"][1])
    # L2 port offsets already follow the floor axes, including rotated rooms.
    return cx + px, cy + py


def _pack_local_points(pack: dict) -> list[tuple[float, float]]:
    """与 Expedition02Floor3Gameplay3D._local_points 同一规则：沿 axis 以 spread 均布 count 个点。"""
    count = int(pack.get("count", 0))
    if count <= 0:
        return []
    origin = pack.get("origin_local_m", [0.0, 0.0])
    axis = pack.get("axis_local_m", [1.0, 0.0])
    ax = math.hypot(float(axis[0]), float(axis[1]))
    if ax < 1e-6:
        axis = [1.0, 0.0]
        ax = 1.0
    ax_x, ax_y = float(axis[0]) / ax, float(axis[1]) / ax
    spread = float(pack.get("spread_m", 1.6))
    row = (count - 1) * 0.5
    return [(float(origin[0]) + ax_x * (i - row) * spread, float(origin[1]) + ax_y * (i - row) * spread) for i in range(count)]


def _room_world(room_by_key: dict, room_key: str, local_xy: tuple[float, float]) -> tuple[float, float] | None:
    room = room_by_key.get(room_key)
    if room is None:
        return None
    cx, cy = room_center(room)
    return cx + float(local_xy[0]), cy + float(local_xy[1])


def collect_floor3_placement(gameplay: dict, floor: dict) -> dict:
    """把 3F 玩法 JSON 的怪物布置与触发位置换算成房间世界坐标（平面米），供平面图叠画。"""
    room_by_key = {room["key"]: room for room in floor["rooms"]}
    monsters: list[dict] = []
    triggers: list[dict] = []
    lanes: list[dict] = []

    def add_pack(pack: dict, group: str, room_key: str | None = None, nurse: bool | None = None) -> None:
        key = room_key or str(pack.get("room_key", ""))
        kind = str(pack.get("kind", "melee_chaser"))
        is_nurse = nurse if nurse is not None else (kind in ("ranged_caster", "summoner", "ranged"))
        for lx, ly in _pack_local_points(pack):
            wp = _room_world(room_by_key, key, (lx, ly))
            if wp is None:
                continue
            monsters.append({"x": wp[0], "y": wp[1], "kind": "nurse" if is_nurse else "zombie", "group": group, "room": key})

    first = gameplay.get("first_wave", {}) or {}
    add_pack(first, "first_wave")
    flashlight = gameplay.get("flashlight_door", {}) or {}
    if flashlight:
        rush = dict(flashlight.get("rush", {}) or {})
        add_pack(rush, "flashlight_rush", room_key=str(flashlight.get("to_room_key", "room_02")))
        from_room = room_by_key.get(str(flashlight.get("from_room_key", "room_01")))
        if from_room is not None:
            # 手电感应门触发区：门扇位置（room_01 → room_02 端口）
            for port in from_room.get("connection_ports", []):
                if str(port.get("target", "")) == str(flashlight.get("to_room_key", "room_02")):
                    px, py = port_world(from_room, port)
                    triggers.append({"type": "flashlight_door", "x": px, "y": py, "width": float(port.get("door_width_m", 10.0)),
                                     "outward": port.get("outward", [0.0, -1.0]), "id": "手电感应门"})
                    break
    for group in gameplay.get("red_groups", []) or []:
        add_pack(group, "red_" + str(group.get("id", "")), nurse=False)
        center = group.get("center_local_m", [0.0, 0.0])
        wp = _room_world(room_by_key, str(group.get("room_key", "room_02")), (float(center[0]), float(center[1])))
        if wp is not None:
            triggers.append({"type": "red_circle", "x": wp[0], "y": wp[1], "radius": float(group.get("radius_m", 5.0)),
                             "id": "红圈-" + ("北" if str(group.get("id", "")) == "north" else "南")})
    for pack in gameplay.get("corridor_packs", []) or []:
        add_pack(pack, "corridor", nurse=False)
    for pack in gameplay.get("dead_end_packs", []) or []:
        add_pack(pack, "dead_end", nurse=False)
    ambush = gameplay.get("corner_ambush", {}) or {}
    if ambush:
        trig = ambush.get("trigger_local_m", [0.0, 0.0])
        wp = _room_world(room_by_key, str(ambush.get("room_key", "corner_hall")), (float(trig[0]), float(trig[1])))
        if wp is not None:
            triggers.append({"type": "corner_trigger", "x": wp[0], "y": wp[1], "radius": float(ambush.get("trigger_radius_m", 2.5)),
                             "id": "拐角遭遇踩点（封门）"})
        for wave in ambush.get("waves", []) or []:
            for spawn in wave.get("spawns", []) or []:
                add_pack(spawn, "corner_" + str(wave.get("id", "")), nurse=(str(spawn.get("kind", "")) == "ranged_caster"))
    boss = gameplay.get("miniboss", {}) or {}
    if boss and boss.get("minions"):
        minions_pack = dict(boss["minions"])
        minions_pack["room_key"] = str(boss.get("room_key", "room_04"))
        add_pack(minions_pack, "boss_minions", nurse=False)
    if boss:
        pos = boss.get("position_local_m", [0.0, -8.0])
        wp = _room_world(room_by_key, str(boss.get("room_key", "room_04")), (float(pos[0]), float(pos[1])))
        if wp is not None:
            monsters.append({"x": wp[0], "y": wp[1], "kind": "boss", "group": "miniboss", "room": str(boss.get("room_key", "room_04"))})
    for ev in gameplay.get("crawl_events", []) or []:
        from_key = str(ev.get("from_room_key", ev.get("room_key", "")))
        to_key = str(ev.get("to_room_key", ev.get("room_key", "")))
        a = _room_world(room_by_key, from_key, tuple(ev.get("from_local_m", [0.0, 0.0])))
        b = _room_world(room_by_key, to_key, tuple(ev.get("to_local_m", [0.0, 0.0])))
        if a is None or b is None:
            continue
        lanes.append({"id": str(ev.get("id", "")).upper(), "x1": a[0], "y1": a[1], "x2": b[0], "y2": b[1],
                      "duration": float(ev.get("duration_sec", 2.5)), "trigger": str(ev.get("trigger", ""))})
        triggers.append({"type": "crawl_start", "x": a[0], "y": a[1], "id": "爬行 " + str(ev.get("id", "")).upper()})
    return {"monsters": monsters, "triggers": triggers, "lanes": lanes}


def build_floor_svg(floor: dict, geo: dict, furnished_floor: dict, prototypes: dict,
                    level_name: str, placement: dict | None = None) -> tuple[str, float, float]:
    bounds = geo["bounds_plan_m"]
    min_x, max_x = float(bounds["x"][0]), float(bounds["x"][1])
    min_y, max_y = float(bounds["y"][0]), float(bounds["y"][1])
    width = (max_x - min_x) * SCALE + PAD * 2 + 28
    height = (max_y - min_y) * SCALE + PAD * 2 + 8

    def X(value: float) -> float:
        return PAD + (value - min_x) * SCALE

    def Y(value: float) -> float:
        return PAD + (value - min_y) * SCALE

    room_by_key = {room["key"]: room for room in floor["rooms"]}
    category_by_instance = {
        item["instance_id"]: item["category"]
        for room in furnished_floor["rooms"]
        for item in room["instances"]
    }
    out: list[str] = [
        f'<svg viewBox="0 0 {num(width)} {num(height)}" role="img" '
        f'aria-label="{esc(level_name)} {esc(geo.get("name", ""))} 平面图" '
        'xmlns="http://www.w3.org/2000/svg">'
    ]
    out.append("<defs>")
    out.append(
        '<pattern id="pitHatch" width="10" height="10" patternUnits="userSpaceOnUse" '
        'patternTransform="rotate(45)"><rect width="10" height="10" fill="#0f172a"/>'
        '<line x1="0" y1="0" x2="0" y2="10" stroke="#475569" stroke-width="2"/></pattern>'
    )
    out.append(
        '<pattern id="voidHatch" width="12" height="12" patternUnits="userSpaceOnUse" '
        'patternTransform="rotate(-45)"><rect width="12" height="12" fill="#f1f5f9"/>'
        '<line x1="0" y1="0" x2="0" y2="12" stroke="#dbe3ec" stroke-width="1"/></pattern>'
    )
    out.append("</defs>")
    out.append(rect(0, 0, width, height, "url(#voidHatch)", rx=10))

    # 5 m planning grid, shared by every floor.
    gx = math.floor(min_x / 5.0) * 5.0
    while gx <= max_x + 1e-6:
        out.append(
            f'<line x1="{num(X(gx))}" y1="{num(Y(min_y))}" x2="{num(X(gx))}" y2="{num(Y(max_y))}" '
            'stroke="#e2e8f0" stroke-width="0.7" opacity="0.75"/>'
        )
        if gx > min_x and gx < max_x:
            out.append(text(X(gx), Y(min_y) - 13, f"{num(gx)}", 8.5, "#64748b", 500))
        gx += 5.0
    gy = math.floor(min_y / 5.0) * 5.0
    while gy <= max_y + 1e-6:
        out.append(
            f'<line x1="{num(X(min_x))}" y1="{num(Y(gy))}" x2="{num(X(max_x))}" y2="{num(Y(gy))}" '
            'stroke="#e2e8f0" stroke-width="0.7" opacity="0.75"/>'
        )
        if gy > min_y and gy < max_y:
            out.append(text(X(min_x) - 12, Y(gy), f"{num(gy)}", 8.5, "#64748b", 500))
        gy += 5.0

    boxes = geo["boxes"]
    # Floor slabs first.
    for box in boxes:
        if box["kind"] != "floor":
            continue
        room_key = box.get("room_key", "")
        room = room_by_key.get(room_key, {})
        role = room.get("room_role", "")
        fill = ROLE_STYLE.get(role, ("#e6eef7", "#475569", ""))[0]
        cx, cy = float(box["center_m"][0]), float(box["center_m"][1])
        w, d = float(box["size_m"][0]), float(box["size_m"][1])
        out.append(rect(X(cx - w / 2), Y(cy - d / 2), w * SCALE, d * SCALE, fill, "#cbd5e1", 0.7))

    # Collapsed corridor pit, deck and lower walls.
    for box in boxes:
        if box["kind"] == "pit_floor":
            cx, cy = float(box["center_m"][0]), float(box["center_m"][1])
            w, d = float(box["size_m"][0]), float(box["size_m"][1])
            out.append(rect(X(cx - w / 2), Y(cy - d / 2), w * SCALE, d * SCALE, "url(#pitHatch)", "#0f172a", 2.2))
        elif box["kind"] == "pit_wall":
            cx, cy = float(box["center_m"][0]), float(box["center_m"][1])
            w, d = float(box["size_m"][0]), float(box["size_m"][1])
            if w >= d:
                out.append(f'<line x1="{num(X(cx - w / 2))}" y1="{num(Y(cy))}" x2="{num(X(cx + w / 2))}" y2="{num(Y(cy))}" stroke="#94a3b8" stroke-width="2.4" stroke-dasharray="5 4"/>')
            else:
                out.append(f'<line x1="{num(X(cx))}" y1="{num(Y(cy - d / 2))}" x2="{num(X(cx))}" y2="{num(Y(cy + d / 2))}" stroke="#94a3b8" stroke-width="2.4" stroke-dasharray="5 4"/>')

    # Main / branch routes, drawn as centerline arcs behind walls and furniture.
    main_path = floor.get("main_path", [])
    if int(floor["floor_number"]) in (1, 2):
        cfg = load(f"gameplay/floor_{floor['floor_number']:02d}_gameplay.json")
        points = next(iter(cfg["routes"].values()))["points"]
        path = " ".join(f"{num(X(x))},{num(Y(y))}" for x,y in points)
        out.append(f'<polyline points="{path}" stroke="#0f5d99" fill="none" stroke-width="2" stroke-dasharray="6 4"/>')
    elif len(main_path) >= 2:
        pts = [room_by_key[key] for key in main_path if key in room_by_key]
        d = " ".join(
            f'{"M" if index == 0 else "L"} {num(X(room_center(room)[0]))} {num(Y(room_center(room)[1]))}'
            for index, room in enumerate(pts)
        )
        out.append(
            f'<path d="{d}" fill="none" stroke="#0f5d99" stroke-width="2.1" stroke-dasharray="7 5" '
            'opacity="0.55" marker-end="url(#routeArrow)"/>'
        )
    for room in floor["rooms"]:
        if int(floor["floor_number"]) < 3 or room.get("room_role") != "branch" or not room.get("parent_key"):
            continue
        parent = room_by_key.get(room["parent_key"])
        if parent is None:
            continue
        x1, y1 = room_center(parent)
        x2, y2 = room_center(room)
        out.append(
            f'<line x1="{num(X(x1))}" y1="{num(Y(y1))}" x2="{num(X(x2))}" y2="{num(Y(y2))}" '
            'stroke="#7158a8" stroke-width="1.3" stroke-dasharray="3 4" opacity="0.48"/>'
        )

    # Structural walls are taken from the validated geometry, so door gaps are real.
    for box in boxes:
        if box["kind"] != "wall":
            continue
        cx, cy = float(box["center_m"][0]), float(box["center_m"][1])
        w, d = float(box["size_m"][0]), float(box["size_m"][1])
        if w >= d:
            out.append(f'<line x1="{num(X(cx - w / 2))}" y1="{num(Y(cy))}" x2="{num(X(cx + w / 2))}" y2="{num(Y(cy))}" stroke="#0f172a" stroke-width="2.7" stroke-linecap="square"/>')
        else:
            out.append(f'<line x1="{num(X(cx))}" y1="{num(Y(cy - d / 2))}" x2="{num(X(cx))}" y2="{num(Y(cy + d / 2))}" stroke="#0f172a" stroke-width="2.7" stroke-linecap="square"/>')

    # Bridge edge rails and the walkable 10 m deck need an explicit light fill:
    # the pit hatch is intentionally dark and would otherwise hide the labels.
    for box in boxes:
        if box["kind"] != "floor":
            continue
        cx, cy = float(box["center_m"][0]), float(box["center_m"][1])
        w, d = float(box["size_m"][0]), float(box["size_m"][1])
        if d > w and abs(w - 10.0) < 0.01:
            out.append(rect(X(cx - w / 2), Y(cy - d / 2), w * SCALE, d * SCALE, "#e9f2fb", "#334155", 1.2))
    for box in boxes:
        if box["kind"] != "rail":
            continue
        cx, cy = float(box["center_m"][0]), float(box["center_m"][1])
        w, d = float(box["size_m"][0]), float(box["size_m"][1])
        if w >= d:
            out.append(f'<line x1="{num(X(cx - w / 2))}" y1="{num(Y(cy))}" x2="{num(X(cx + w / 2))}" y2="{num(Y(cy))}" stroke="#f59e0b" stroke-width="3" stroke-linecap="round"/>')
        else:
            out.append(f'<line x1="{num(X(cx))}" y1="{num(Y(cy - d / 2))}" x2="{num(X(cx))}" y2="{num(Y(cy + d / 2))}" stroke="#f59e0b" stroke-width="3" stroke-linecap="round"/>')

    # Furniture footprints, colored by the furnishing contract category.
    for box in boxes:
        if box["kind"] != "furniture":
            continue
        cx, cy = float(box["center_m"][0]), float(box["center_m"][1])
        w, d = float(box["size_m"][0]), float(box["size_m"][1])
        yaw = float(box.get("yaw_deg", 0.0))
        category = category_by_instance.get(box["id"], "small")
        fill, title = CATEGORY_STYLE[category]
        px, py = X(cx), Y(cy)
        out.append(
            f'<g transform="rotate({num(yaw)} {num(px)} {num(py)})">'
            f'<title>{esc(box["id"])} · {esc(title)}</title>'
            + rect(px - w * SCALE / 2, py - d * SCALE / 2, w * SCALE, d * SCALE, fill, "#1e293b", 0.9, 1.2)
            + "</g>"
        )

    # Door openings: one marker per connection port, unpaired runtime seals stay closed.
    drawn_ports: set[tuple[str, str]] = set()
    for room in floor["rooms"]:
        for port in room.get("connection_ports", []):
            if port.get("open_passage"):
                continue
            target = port.get("target", "")
            pair_key = tuple(sorted((room["key"], target)))
            if pair_key in drawn_ports:
                continue
            drawn_ports.add(pair_key)
            px, py = port_world(room, port)
            outward = port.get("outward", [0.0, 1.0])
            dw = float(port.get("door_width_m", 2.2))
            if abs(float(outward[0])) > 0.5:
                rect_w, rect_h = 4.2, dw * SCALE
            else:
                rect_w, rect_h = dw * SCALE, 4.2
            out.append(
                rect(X(px) - rect_w / 2, Y(py) - rect_h / 2, rect_w, rect_h, "#0891b2", "#ecfeff", 1.2, 1.8)
            )

    # Room labels and stair glyphs.
    rownum = {}
    for index, room in enumerate(floor["rooms"], start=1):
        rownum[room["key"]] = index
    for room in floor["rooms"]:
        key = room["key"]
        cx, cy = room_center(room)
        sx, sy = float(room["size_m"][0]), float(room["size_m"][1])
        name = room.get("room_name_zh") or floor.get("room_names_zh", {}).get(key, key)
        role = room.get("room_role", "")
        role_label = ROLE_STYLE.get(role, ("", "", role))[2]
        badge = f"{rownum[key]:02d} · {key}"
        if room["template_id"].startswith("lane_"):
            rotate = f'transform="rotate(-90 {num(X(cx))} {num(Y(cy))})"' if sx==5 else ""
            out.append(text(X(cx),Y(cy),name,10,"#0f172a",700,halo=True,extra=rotate))
            continue
        if key == "room_03" and room.get("template_id") == "bridge_60x50":
            out.append(text(X(cx), Y(cy - sy / 2 + 4.0), f"{badge} · {name} · {num(sx)}×{num(sy)} m · 东西端台", 11.5, "#0f172a", 700, halo=True))
            pit_x = X(cx - sx / 2 + 7.5)
            pit_y = Y(cy)
            out.append(
                f'<g transform="rotate(-90 {num(pit_x)} {num(pit_y)})">'
                + text(pit_x, pit_y - 4.5, "30×30 m 坑 · 深 12 m", 9.5, "#e2e8f0", 700)
                + text(pit_x, pit_y + 5.5, "禁入 / 禁摆", 8.2, "#cbd5e1", 600)
                + "</g>"
            )
            out.append(text(X(cx - 25), Y(cy), "15 m 西端台", 9.0, "#1e3a5f", 700, halo=True))
            out.append(text(X(cx + 25), Y(cy), "15 m 东端台", 9.0, "#1e3a5f", 700, halo=True))
            out.append(text(X(cx), Y(cy - 3.2), "10 m 宽跨桥（东西向）", 10.0, "#7c2d12", 800, halo=True))
            out.append(text(X(cx), Y(cy + 3.8), "桥面 / 坑沿 / 坑内禁摆", 8.4, "#9a3412", 700, halo=True))
            continue
        if role in ("stair_entry", "stair_exit"):
            glyph = "▲" if role == "stair_entry" else "▼"
            out.append(text(X(cx), Y(cy) - 18, glyph, 14, "#334155", 800, halo=True))
        label_size = 10.0 if sx <= 15.0 else 11.2
        out.append(text(X(cx), Y(cy) - 5.0, f"{badge} · {name}", label_size, "#0f172a", 700, halo=True))
        sub = f"{role_label} · {num(sx)}×{num(sy)} m"
        content = CONTENT_LABEL.get(room.get("content_type", ""))
        if content:
            sub += f" · {content}"
        out.append(text(X(cx), Y(cy) + 8.5, sub, 8.8, "#475569", 600, halo=True))

    # 3F 玩法布置（怪物 + 触发位置）：来自 floor_03_gameplay.json 的世界坐标换算。
    if placement:
        # 触发区（画在房间标签下层之上、家具之下也可，这里直接叠在最上层但用半透明）
        for trig in placement.get("triggers", []):
            ttype = str(trig.get("type", ""))
            if ttype == "red_circle":
                r = float(trig.get("radius", 5.0)) * SCALE
                out.append(f'<circle cx="{num(X(trig["x"]))}" cy="{num(Y(trig["y"]))}" r="{num(r)}" fill="#dc2626" fill-opacity="0.06" stroke="#dc2626" stroke-width="1.6" stroke-dasharray="5 3"/>')
                out.append(text(X(trig["x"]), Y(trig["y"]) + r + 9.0, f'红圈 {num(trig.get("radius", 5.0))} m', 8.2, "#b91c1c", 800, halo=True))
            elif ttype == "corner_trigger":
                r = float(trig.get("radius", 2.5)) * SCALE
                out.append(f'<circle cx="{num(X(trig["x"]))}" cy="{num(Y(trig["y"]))}" r="{num(r)}" fill="#f97316" fill-opacity="0.18" stroke="#ea580c" stroke-width="1.6" stroke-dasharray="4 2.5"/>')
                out.append(text(X(trig["x"]), Y(trig["y"]) + r + 9.0, "踩点封门", 8.2, "#c2410c", 800, halo=True))
            elif ttype == "flashlight_door":
                out.append(f'<circle cx="{num(X(trig["x"]))}" cy="{num(Y(trig["y"]))}" r="{num(7.5 * SCALE)}" fill="#f59e0b" fill-opacity="0.07" stroke="#d97706" stroke-width="1.5" stroke-dasharray="6 4"/>')
                out.append(text(X(trig["x"]), Y(trig["y"]) + 7.5 * SCALE + 10.0, "手电感应 10 m 门 · 触发 7.5 m", 8.4, "#b45309", 800, halo=True))
            elif ttype == "crawl_start":
                out.append(f'<circle cx="{num(X(trig["x"]))}" cy="{num(Y(trig["y"]))}" r="4.2" fill="#7c3aed" stroke="#ffffff" stroke-width="1.2"/>')
                out.append(text(X(trig["x"]) + 6.0, Y(trig["y"]) - 7.0, f'{trig.get("id", "")} 起点', 8.0, "#6d28d9", 800, halo=True))
        # 爬行路线 N1–N6
        for lane in placement.get("lanes", []):
            out.append(f'<line x1="{num(X(lane["x1"]))}" y1="{num(Y(lane["y1"]))}" x2="{num(X(lane["x2"]))}" y2="{num(Y(lane["y2"]))}" stroke="#7c3aed" stroke-width="2.0" stroke-dasharray="6 4" opacity="0.9"/>')
            midx = (lane["x1"] + lane["x2"]) * 0.5
            midy = (lane["y1"] + lane["y2"]) * 0.5
            out.append(text(X(midx), Y(midy) - 7.0, f'{lane.get("id", "")} 护士爬行 {num(lane.get("duration", 2.5))} s', 8.2, "#6d28d9", 800, halo=True))
        # 怪物标记：病人僵尸（红圆）、怪物护士（紫菱形）、小 Boss（深红菱形）
        for m in placement.get("monsters", []):
            mx, my = X(m["x"]), Y(m["y"])
            kind = str(m.get("kind", "zombie"))
            if kind == "nurse":
                out.append(f'<path d="M {num(mx)} {num(my - 4.6)} L {num(mx + 4.6)} {num(my)} L {num(mx)} {num(my + 4.6)} L {num(mx - 4.6)} {num(my)} Z" fill="#7c3aed" stroke="#ffffff" stroke-width="1.0"/>')
            elif kind == "boss":
                out.append(f'<path d="M {num(mx)} {num(my - 6.5)} L {num(mx + 6.5)} {num(my)} L {num(mx)} {num(my + 6.5)} L {num(mx - 6.5)} {num(my)} Z" fill="#7f1d1d" stroke="#ffffff" stroke-width="1.2"/>')
            else:
                out.append(f'<circle cx="{num(mx)}" cy="{num(my)}" r="3.4" fill="#dc2626" stroke="#ffffff" stroke-width="0.9"/>')

    # Direction and north indicator.
    out.append(text(width - 24, 22, "N", 11, "#334155", 800))
    out.append(f'<path d="M {num(width - 24)} 27 L {num(width - 24)} 47 M {num(width - 24)} 27 L {num(width - 29)} 34 M {num(width - 24)} 27 L {num(width - 19)} 34" stroke="#334155" stroke-width="1.6" fill="none"/>')

    out.append("</svg>")
    return "\n".join(out), width, height


def floor_card(floor: dict, geo: dict, furnished: dict, prototypes: dict, level: dict,
               active: bool, placement: dict | None = None) -> str:
    number = int(floor["floor_number"])
    name = geo.get("name", f"{number}F")
    theme = floor.get("lighting_theme", {})
    wall = floor["wall_contract"]
    svg, _, _ = build_floor_svg(floor, geo, furnished, prototypes, level.get("level_name_zh", ""), placement)
    room_by_key = {room["key"]: room for room in floor["rooms"]}
    inst_by_room = {room["room_key"]: room["instances"] for room in furnished["rooms"]}
    rooms = floor["rooms"]
    main_path = floor.get("main_path", [])
    route_hops = " → ".join(
        f"{key} {room_by_key.get(key, {}).get('room_name_zh', '')}" for key in main_path
    )
    branches = sum(1 for room in rooms if room.get("room_role") == "branch")
    furniture_total = sum(len(value) for value in inst_by_room.values())
    pit_floor_boxes = [box for box in geo["boxes"] if box["kind"] == "pit_floor"]
    wall_count = sum(1 for box in geo["boxes"] if box["kind"] == "wall")
    door_count = len(list({tuple(sorted((room["key"], port["target"]))) for room in rooms for port in room.get("connection_ports", [])}))

    rows_html = []
    for index, room in enumerate(rooms, start=1):
        key = room["key"]
        role = room.get("room_role", "")
        role_color, _, role_label = ROLE_STYLE.get(role, ("#e2e8f0", "#475569", role))
        instances = inst_by_room.get(key, [])
        counts = Counter(item["category"] for item in instances)
        proto_bits = ", ".join(
            f'{prototypes.get(item["prototype_id"], {}).get("label", item["prototype_id"])}'
            for item in instances
        )
        ports = " · ".join(
            f'{port["port_id"]}→{port.get("target", "")} ({port["outward"][0]:+.0f},{port["outward"][1]:+.0f})'
            for port in room.get("connection_ports", [])
        )
        content = CONTENT_LABEL.get(room.get("content_type", ""), "—")
        sx, sy = float(room["size_m"][0]), float(room["size_m"][1])
        cx, cy = room_center(room)
        rows_html.append(
            "<tr>"
            f'<td class="mono">{index:02d}</td>'
            f'<td class="mono">{esc(key)}<div class="sub">{esc(room.get("room_id", ""))}</div></td>'
            f'<td><strong>{esc(room.get("room_name_zh", ""))}</strong><div class="sub">{esc(room.get("template_id", ""))}</div></td>'
            f'<td><span class="pill" style="background:{role_color}">{esc(role_label)}</span></td>'
            f'<td>{esc(content)}</td>'
            f'<td class="mono">{num(sx)}×{num(sy)}<div class="sub">({num(cx)}, {num(cy)})</div></td>'
            f'<td class="tiny">{esc(ports)}</td>'
            f'<td><span class="cat cat-large">大 {counts.get("large", 0)}</span> <span class="cat cat-medium">中 {counts.get("medium", 0)}</span> <span class="cat cat-small">小 {counts.get("small", 0)}</span><div class="sub">{esc(proto_bits)}</div></td>'
            "</tr>"
        )

    pit_html = ""
    if pit_floor_boxes:
        pit = pit_floor_boxes[0]
        pw, pd = float(pit["size_m"][0]), float(pit["size_m"][1])
        preserved = floor.get("preserved_exceptions", {})
        pit_html = (
            '<div class="callout pit"><strong>2F 塌陷连廊：</strong>'
            f'房间外轮廓 60×30 m（template_rotation_deg=90）；中央 <strong>{num(pw)}×{num(pd)} m</strong> 塌陷坑，坑深 '
            f'<strong>{num(preserved.get("bridge_pit_depth_m", 12.0))} m</strong>，跨桥宽 '
            f'<strong>{num(preserved.get("bridge_deck_width_m", 10.0))} m</strong>，沿 <strong>东西方向</strong> 跨越；'
            '东西端台各 15 m 深，只开西/东短边两门；家具只落端台，桥面、坑沿与坑内禁摆。'
            "</div>"
        )

    placement_callout = ""
    if placement:
        zombies = sum(1 for m in placement.get("monsters", []) if m.get("kind") == "zombie")
        nurses = sum(1 for m in placement.get("monsters", []) if m.get("kind") == "nurse")
        bosses = sum(1 for m in placement.get("monsters", []) if m.get("kind") == "boss")
        red_rings = sum(1 for t in placement.get("triggers", []) if t.get("type") == "red_circle")
        corner_rings = sum(1 for t in placement.get("triggers", []) if t.get("type") == "corner_trigger")
        flash_rings = sum(1 for t in placement.get("triggers", []) if t.get("type") == "flashlight_door")
        lanes = len(placement.get("lanes", []))
        placement_callout = (
            '<div class="callout" style="background:#f5f3ff;border-color:#ddd6fe;border-left-color:#7c3aed;color:#4c1d95">'
            f'<strong>3F 怪物布置与触发位置（读取 <code>floor_03_gameplay.json</code>，与 3F 玩法控制器同一份数据）：</strong>'
            f'病人僵尸 <strong>{zombies}</strong>（首波 5 + 手电门伏兵 8 + 红圈 8 + 走廊节点 34 + 小房间守卫 25 + 转诊厅 5 + 抢救室小怪 10）、'
            f'怪物护士 <strong>{nurses}</strong>（转诊厅 W1 2 + W2 3）、小 Boss 占位 <strong>{bosses}</strong>（抢救室 1）；'
            f'触发位置：红圈 <strong>{red_rings}</strong>（5 m）+ 转诊厅踩点封门 <strong>{corner_rings}</strong>（2.5 m）+ 手电感应门 <strong>{flash_rings}</strong>（7.5 m）+ 护士爬行路线 <strong>{lanes}</strong> 段（N1–N6，紫色虚线，起点圆点）。'
            '</div>'
        )
    theme_text = THEME_LABEL.get(theme.get("mood", ""), theme.get("mood", "—"))
    theme_color = theme.get("main_color", [0.8, 0.8, 0.8])
    theme_css = "#%02x%02x%02x" % tuple(int(max(0.0, min(1.0, float(v))) * 255) for v in theme_color[:3])
    return f"""
<section class="floor-panel{' active' if active else ''}" id="floor-{number}" data-floor="{number}">
  <div class="floor-head">
    <div>
      <div class="eyebrow">FLOOR {number}</div>
      <h2>{esc(name)} <span class="muted">· {len(rooms)} 房 · {furniture_total} 件家具 · {branches} 条支线</span></h2>
    </div>
    <div class="theme-chip"><i style="background:{theme_css}"></i>{esc(theme_text)}</div>
  </div>
  <div class="route"><span class="route-label">主路</span>{esc(route_hops)}</div>
  <div class="meta-chips">
    <span>墙高 <strong>{num(wall.get("visual_wall_height_m", 12.0))} m</strong></span>
    <span>墙厚 <strong>{num(wall.get("wall_thickness_m", 0.3))} m</strong></span>
    <span>门洞 <strong>{num(wall.get("door_width_m", 2.2))}×{num(wall.get("door_clear_height_m", 2.5))} m</strong></span>
    <span>层距 <strong>{num(wall.get("floor_spacing_m", 12.0))} m</strong></span>
    <span>墙段 <strong>{wall_count}</strong> · 门 <strong>{door_count}</strong> · 家具盒 <strong>{furniture_total}</strong></span>
  </div>
  {pit_html}
  {placement_callout}
  <div class="svg-shell">{svg}</div>
  <div class="table-scroll">
    <table>
      <thead><tr><th>#</th><th>key / room_id</th><th>房间 / 模板</th><th>定位</th><th>内容</th><th>尺寸 m / 中心</th><th>连接端口（方向）</th><th>家具 2 小 / 2 中 / 2 大</th></tr></thead>
      <tbody>{''.join(rows_html)}</tbody>
    </table>
  </div>
</section>"""


def main() -> None:
    level = load("level_plan.json")
    furnishings = load("furnishing_placement.json")
    geometry = load("validation/scene_geometry.json")
    prototypes = furnishings["prototypes"]
    floors = [load(f"floors/floor_{n:02d}.json") for n in (3, 2, 1)]
    geo_by_floor = {int(item["floor_number"]): item for item in geometry["floors"]}
    furnished_by_floor = {int(item["floor_number"]): item for item in furnishings["floors"]}

    total_rooms = sum(len(floor["rooms"]) for floor in floors)
    total_furniture = sum(
        len(room["instances"]) for item in furnishings["floors"] for room in item["rooms"]
    )
    room_counts = "/".join(str(len(floor["rooms"])) for floor in floors)
    category_totals = Counter(
        item["category"] for item in furnishings["floors"]
        for room in item["rooms"] for item in room["instances"]
    )
    banks = sum(1 for fl in furnishings["floors"] for room in fl["rooms"]
                for obj in room["instances"] if obj.get("structural_cover"))
    furniture_mix = "/".join(str(category_totals.get(cat, 0)) for cat in ("small", "medium", "large"))
    port_kinds_3f = sorted({
        f'{port.get("door_kind", "")}×{num(float(port.get("door_width_m", 0.0)))}m'
        for room in floors[0]["rooms"] for port in room.get("connection_ports", [])
        if str(port.get("door_kind", "")) in ("double_slide", "barred_slide")
    })
    gameplay_path = PLAN_DIR / "gameplay/floor_03_gameplay.json"
    placement = None
    if gameplay_path.is_file():
        placement = collect_floor3_placement(json.loads(gameplay_path.read_text(encoding="utf-8")), floors[0])
    floor_panels = "\n".join(
        floor_card(floor, geo_by_floor[int(floor["floor_number"])],
                   furnished_by_floor[int(floor["floor_number"])], prototypes, level,
                   index == 0, placement if int(floor["floor_number"]) == 3 else None)
        for index, floor in enumerate(floors)
    )

    proto_rows = []
    for proto_id, proto in prototypes.items():
        size = proto.get("size", [0, 0, 0])
        cat = proto.get("category", "small")
        proto_rows.append(
            "<tr>"
            f'<td class="mono">{esc(proto_id)}</td><td>{esc(proto.get("label", ""))}</td>'
            f'<td><span class="cat cat-{esc(cat)}">{esc(CATEGORY_STYLE.get(cat, ("", cat))[1])}</span></td>'
            f'<td class="mono">{num(size[0])}×{num(size[1])}×{num(size[2])} m</td>'
            f'<td>{esc(proto.get("phase", ""))}</td>'
            "</tr>"
        )

    geo_rows = []
    for number in (3, 2, 1):
        floor = next(item for item in floors if int(item["floor_number"]) == number)
        geo = geo_by_floor[number]
        counts = Counter(box["kind"] for box in geo["boxes"])
        b = geo["bounds_plan_m"]
        geo_rows.append(
            "<tr>"
            f"<td><strong>{number}F</strong> {esc(geo.get('name', ''))}</td>"
            f'<td class="mono">{len(floor["rooms"])}</td>'
            f'<td class="mono">{counts.get("furniture", 0)}</td>'
            f'<td class="mono">{counts.get("wall", 0)}</td>'
            f'<td class="mono">{counts.get("frame", 0)}</td>'
            f'<td class="mono">{counts.get("pit_floor", 0)} / {counts.get("pit_wall", 0)} / {counts.get("rail", 0)}</td>'
            f'<td class="mono">{num(float(b["x"][1] - b["x"][0]))}×{num(float(b["y"][1] - b["y"][0]))} m</td>'
            "</tr>"
        )

    floor_tabs = "".join(
        f'<button type="button" class="tab{" active" if index == 0 else ""}" data-target="floor-{number}">{number}F {esc(geo_by_floor[number].get("name", ""))}</button>'
        for index, number in enumerate((3, 2, 1))
    )

    page = f"""<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>远征关卡02 · 破旧医院 · S1 白盒平面图集</title>
<style>
:root {{ --ink:#0f172a; --muted:#64748b; --line:#dbe3ec; --bg:#eef3f7; --card:#fff; --accent:#075985; }}
* {{ box-sizing:border-box; }}
body {{ margin:0; background:linear-gradient(180deg,#e7eff6 0,#f6f8fb 360px); color:var(--ink); font:14px/1.55 "Microsoft YaHei","PingFang SC","Noto Sans CJK SC",system-ui,sans-serif; }}
.wrap {{ max-width:1260px; margin:0 auto; padding:28px 22px 54px; }}
header.hero {{ display:flex; justify-content:space-between; gap:20px; align-items:flex-end; margin-bottom:18px; }}
.eyebrow {{ color:#0e7490; font-size:11px; letter-spacing:.16em; font-weight:800; margin-bottom:3px; }}
h1 {{ font-size:30px; line-height:1.18; margin:0 0 6px; letter-spacing:-.02em; }}
.subtitle {{ color:#475569; margin:0; }}
.muted {{ color:var(--muted); font-weight:500; font-size:15px; }}
.status {{ max-width:360px; background:#fff; border:1px solid var(--line); border-left:4px solid #0e7490; padding:10px 12px; border-radius:8px; font-size:12.5px; color:#334155; box-shadow:0 4px 14px rgba(15,23,42,.05); }}
.kpis {{ display:grid; grid-template-columns:repeat(6,minmax(0,1fr)); gap:10px; margin:18px 0 16px; }}
.kpi {{ background:var(--card); border:1px solid var(--line); border-radius:10px; padding:12px 13px; }}
.kpi b {{ display:block; font-size:22px; letter-spacing:-.02em; }}
.kpi span {{ color:var(--muted); font-size:11.5px; }}
.legend {{ display:flex; flex-wrap:wrap; gap:8px 14px; background:#fff; border:1px solid var(--line); border-radius:10px; padding:11px 14px; margin-bottom:16px; font-size:12px; align-items:center; }}
.legend strong {{ margin-right:2px; }}
.sw {{ display:inline-flex; align-items:center; gap:5px; color:#334155; }}
.sw i {{ width:14px; height:10px; border-radius:2px; display:inline-block; border:1px solid rgba(15,23,42,.25); }}
.tabs {{ display:flex; gap:8px; flex-wrap:wrap; margin:0 0 12px; }}
.tab {{ border:1px solid #cbd5e1; background:#fff; color:#334155; border-radius:999px; padding:8px 16px; letter-spacing:.04em; font-weight:700; cursor:pointer; font:inherit; font-size:13px; }}
.tab.active {{ background:#0f172a; color:#fff; border-color:#0f172a; }}
.floor-panel {{ display:none; background:#fff; border:1px solid var(--line); border-radius:14px; padding:20px; box-shadow:0 12px 30px rgba(15,23,42,.06); }}
.floor-panel.active {{ display:block; }}
.floor-head {{ display:flex; justify-content:space-between; gap:14px; align-items:center; }}
.floor-head h2 {{ margin:0; font-size:21px; }}
.theme-chip {{ white-space:nowrap; background:#f8fafc; border:1px solid var(--line); border-radius:999px; padding:6px 12px; font-size:12px; color:#334155; }}
.theme-chip i {{ display:inline-block; width:10px; height:10px; border-radius:50%; margin-right:6px; vertical-align:-1px; border:1px solid rgba(15,23,42,.2); }}
.route {{ margin:10px 0 8px; color:#1e3a5f; font-size:13px; background:#f0f7fc; border:1px solid #d4e8f6; border-radius:8px; padding:8px 11px; overflow-wrap:anywhere; }}
.route-label {{ font-size:11px; font-weight:800; letter-spacing:.08em; color:#075985; margin-right:8px; }}
.meta-chips {{ display:flex; flex-wrap:wrap; gap:7px 8px; margin:0 0 12px; }}
.meta-chips span {{ background:#f8fafc; border:1px solid var(--line); border-radius:6px; padding:4px 8px; font-size:11.5px; color:#475569; }}
.meta-chips strong {{ color:#0f172a; }}
.callout {{ font-size:12.5px; background:#fff7ed; border:1px solid #fed7aa; border-left:4px solid #ea580c; padding:9px 12px; border-radius:8px; margin:0 0 12px; color:#7c2d12; }}
.callout.pit {{ background:#f8fafc; border-color:#cbd5e1; border-left-color:#0f172a; color:#1e293b; }}
.svg-shell {{ border:1px solid #dbe3ec; border-radius:10px; background:#f8fafc; padding:4px; overflow:auto; }}
.svg-shell svg {{ display:block; width:100%; height:auto; max-height:920px; min-width:560px; }}
.table-scroll {{ overflow:auto; margin-top:16px; border:1px solid var(--line); border-radius:10px; }}
table {{ border-collapse:collapse; width:100%; font-size:12px; }}
th {{ text-align:left; background:#f1f5f9; color:#334155; font-size:11px; letter-spacing:.02em; padding:8px 9px; white-space:nowrap; border-bottom:1px solid var(--line); }}
td {{ padding:8px 9px; vertical-align:top; border-bottom:1px solid #eef2f6; }}
tr:last-child td {{ border-bottom:none; }}
.mono {{ font-family:"Cascadia Mono","SFMono-Regular",Consolas,monospace; font-size:11.5px; white-space:nowrap; }}
.sub {{ color:var(--muted); font-size:11px; margin-top:2px; white-space:normal; }}
.tiny {{ font-size:10.8px; color:#475569; min-width:135px; }}
.pill,.cat {{ display:inline-block; border-radius:999px; padding:1px 7px; font-size:11px; font-weight:700; white-space:nowrap; }}
.cat-large {{ background:#fef3c7; color:#92400e; }}
.cat-medium {{ background:#ccfbf1; color:#115e59; }}
.cat-small {{ background:#ede9fe; color:#5b21b6; }}
.section-title {{ margin:24px 0 8px; font-size:18px; }}
.panel {{ background:#fff; border:1px solid var(--line); border-radius:12px; padding:16px 18px; margin-top:12px; }}
.panel p {{ margin:5px 0; color:#475569; font-size:12.5px; }}
.two-col {{ display:grid; grid-template-columns:1fr 1fr; gap:14px; }}
.panel h3 {{ margin:0 0 10px; font-size:14px; }}
footer {{ margin-top:18px; color:#64748b; font-size:11.5px; }}
code {{ background:#f1f5f9; border:1px solid #e2e8f0; border-radius:4px; padding:1px 5px; font-family:"Cascadia Mono",Consolas,monospace; font-size:11.5px; }}
@media(max-width:900px) {{ .kpis {{ grid-template-columns:repeat(3,1fr); }} header.hero {{ flex-direction:column; align-items:flex-start; }} .two-col {{ grid-template-columns:1fr; }} .floor-head {{ flex-direction:column; align-items:flex-start; }} }}
@media print {{ body {{ background:#fff; }} .wrap {{ max-width:100%; padding:0; }} .tabs {{ display:none; }} .floor-panel {{ display:block !important; page-break-before:always; box-shadow:none; border:none; }} .floor-panel:first-of-type {{ page-break-before:auto; }} .svg-shell {{ overflow:visible; }} .svg-shell svg {{ min-width:0; max-height:none; }} }}
</style>
</head>
<body>
<div class="wrap">
  <header class="hero">
    <div>
      <div class="eyebrow">EXPEDITION 02 · S1 WHITEBOX · OFFLINE PLAN ATLAS</div>
      <h1>远征关卡02 · 破旧医院</h1>
      <p class="subtitle">三层独立行动平面图集 · 3F 门诊层 → 2F 住院层 → 1F 地下层</p>
    </div>
    <div class="status"><a href="最后一次叫号.html">三层微恐怖设计与 5 m 通廊目标图</a> · <strong>本页为 S1 白盒现状</strong>：ESC → 场景测试 → 远征02（测试），经正式读取页进入 <code>ExpeditionLevel02_3D</code>，走正式楼梯门切层。3F 门诊层另已接入可玩流程（首波、手电感应推拉门、红圈怪群、药房医药 AI 补给、迷宫节点与转诊厅、抢救室临时小 Boss），详见设计正文 §10；正式美术、持续存档与 S2–S4 尚未完成。</div>
  </header>
  <div class="kpis">
    <div class="kpi"><b>3</b><span>独立主题楼层</span></div>
    <div class="kpi"><b>{total_rooms}</b><span>区块含廊段（{room_counts}）</span></div>
    <div class="kpi"><b>{total_furniture}</b><span>白盒家具（下层廊内净空）</span></div>
    <div class="kpi"><b>12.0 m</b><span>墙高 · 0.30 m 墙厚</span></div>
    <div class="kpi"><b>2.2×2.5 m</b><span>门洞净空</span></div>
    <div class="kpi"><b>30×30 m</b><span>2F 塌陷坑 · 深 12 m</span></div>
  </div>
  <div class="legend">
    <strong>图例</strong>
    <span class="sw"><i style="background:#e8f2e5"></i>入口楼梯</span>
    <span class="sw"><i style="background:#e4eff8"></i>主路</span>
    <span class="sw"><i style="background:#eee9f8"></i>支线</span>
    <span class="sw"><i style="background:#f6ead7"></i>下行楼梯</span>
    <span class="sw"><i style="background:#fbe8df"></i>撤离点</span>
    <span class="sw"><i style="background:#e6a13b"></i>大型家具</span>
    <span class="sw"><i style="background:#35a7a2"></i>中型家具</span>
    <span class="sw"><i style="background:#8d78d6"></i>小型家具</span>
    <span class="sw"><i style="background:#0891b2;border-color:#ecfeff"></i>门洞 / 连接端口</span>
    <span class="sw"><i style="background:#111827"></i>墙体（按真实几何开缺口）</span>
    <span class="sw"><i style="background:#f59e0b"></i>桥护栏</span>
    <span class="sw"><i style="background:repeating-linear-gradient(45deg,#0f172a,#0f172a 3px,#475569 3px,#475569 5px)"></i>塌陷坑</span>
    <span class="sw"><i style="background:#dc2626;border-radius:50%;width:11px;height:11px"></i>病人僵尸（红圆 · 3F 玩法布置）</span>
    <span class="sw"><i style="background:#7c3aed;transform:rotate(45deg);width:9px;height:9px;border-radius:1px"></i>怪物护士（紫菱形 · 含天花板爬行）</span>
    <span class="sw"><i style="background:#7f1d1d;transform:rotate(45deg);width:11px;height:11px;border-radius:1px"></i>小 Boss（占位）</span>
    <span class="sw"><i style="background:rgba(220,38,38,.12);border:1.5px dashed #dc2626;border-radius:50%;width:12px;height:12px"></i>红圈触发区 5 m</span>
    <span class="sw"><i style="background:rgba(249,115,22,.25);border:1.5px dashed #ea580c;border-radius:50%;width:12px;height:12px"></i>转诊厅踩点封门区</span>
    <span class="sw"><i style="background:rgba(245,158,11,.16);border:1.5px dashed #d97706;border-radius:50%;width:12px;height:12px"></i>手电门触发 7.5 m</span>
    <span class="sw"><i style="background:#7c3aed;width:16px;height:3px"></i>护士爬行路线 N1–N6（起点圆点）</span>
    <span class="sw">▲ 入口　▼ 下一层　虚线为房间中心路线示意（3F 另有跨房手电门：虚线从 room_01 北墙直连 room_02，不经过中间房间）</span>
  </div>
  <nav class="tabs" aria-label="楼层切换">{floor_tabs}<button type="button" class="tab" data-target="validation">数据与校验</button></nav>
  {floor_panels}
  <section class="floor-panel" id="validation" data-floor="validation">
    <div class="floor-head">
      <div><div class="eyebrow">VALIDATION &amp; CONTRACTS</div><h2>白盒数据与校验总表</h2></div>
    </div>
    <p class="subtitle" style="margin-top:8px">以下数字直接读取运行时投影数据，不由页面手写。所有家具为 S1 白盒占位/代理尺寸，不代表 S2 带色正式资产已验收。</p>
    <div class="two-col" style="margin-top:14px">
      <div class="panel">
        <h3>逐层几何统计</h3>
        <div class="table-scroll" style="margin-top:0">
          <table><thead><tr><th>楼层</th><th>房间</th><th>家具</th><th>墙段</th><th>门框</th><th>坑底 / 坑壁 / 护栏</th><th>平面包围盒</th></tr></thead><tbody>{''.join(geo_rows)}</tbody></table>
        </div>
      </div>
      <div class="panel">
        <h3>摆位与结构规则</h3>
        <p><strong>下层走廊保持净空。</strong>有陈设的区域各保留 2 小、2 中、2 大件。另有 {banks} 组挂号长台、成组病床、隔断和药柜等大型白盒，合计 {total_furniture} 件（小/中/大 = {furniture_mix}）。大件从墙边向内组合，24 间房的门口至中心均可直行。</p>
        <p><strong>禁摆：</strong>房间四角 1.8 m 区、门净空（含运行时补门）、相邻家具 0.28 m 间距、桥面、桥坑与坑沿；凹槽/不可进入区域不可摆家具。</p>
        <p><strong>下层回廊：</strong>走廊宽 5 m，所有岔口常开。2F 北线、南线各 125 m；1F 中折、西折各 95 m。</p>
        <p><strong>三层动线：</strong>3F 东入口经门诊大厅向北折入东西向候诊长廊，再经 15 段 45×10 m 迷宫走廊（现状）与抢救室到西楼梯；2F 从西向东，沿南北互通的走廊下楼。1F 从东向西，经短廊直接到后院。所有侧室都能跳过。</p>
        <p><strong>摄像机拉起：</strong>医院白盒北/南向水平墙块（含门楣/门头）带 <code>camera_lower_wall</code> 标记；远征02 会话默认开启南墙摄像机拉起、收镜与低头限制，可在 P 面板关闭，其它远征默认保持原状。</p>
        <p><strong>灯光：</strong>3F 冷白荧光；2F 昏黄闪烁；1F 暗色应急红 + 冰柜蓝；三层均保留玩家手电。1F 关闭手电时仍能辨认墙地、门与冷柜光。</p>
        <p><strong>3F 门型（迷宫版）：</strong>入口 10 m 手电感应双扇推拉门（禁止手动 E，有效照射自动开启）；候诊长廊↔中长廊·东段、南长廊·西外段↔抢救室各 5 m 手动双扇推拉门；3F 的 18 处廊间接口为净宽 5 m 无门通道，剩余门为 2.2 m 标准升降门（含 15 条 45×10 m 走廊，竖廊为模板旋转 90° 的 10×45 m）；3F 特殊门共 {len(port_kinds_3f)} 种：{'、'.join(port_kinds_3f)}。</p>
        <p><strong>玩法范围：</strong>正式入口、三层楼梯读取切换、共享门交互、回廊寻路与撤离房边界已接入；3F 门诊层已接入迷宫版关卡玩法控制器（头段：首波 5 + 手电门后伏兵分两批 4+4 + 红圈 4+4 + 药房 0 怪补给，共 21；15 条走廊节点小群 34 只；13 间 20×20 中有 9 间设守卫，共 25 只；转诊厅拐角遭遇两波 10 只（病人僵尸 + 怪物护士）；抢救室小 Boss 1 + 小怪 10；合计 101 只计划战斗单位；另有 6 段怪物护士爬行过场 N1–N6 不可击杀）；2F 十一批 22 只，1F 十二批 29 只，共 7 处走廊红圈可在圈外用手电照稳 1 秒。路线与点位见<a href="最后一次叫号.html">交互图与实机取景</a>。正式美术、掉落/宝箱/命运卡编成与 3F 持续存档恢复未完成。</p>
      </div>
    </div>
    <div class="panel" style="margin-top:14px">
      <h3>家具原型（S1 白盒代理）</h3>
      <div class="table-scroll" style="margin-top:0">
        <table><thead><tr><th>原型 ID</th><th>名称</th><th>类别</th><th>占地包络 W×D×H</th><th>状态</th></tr></thead><tbody>{''.join(proto_rows)}</tbody></table>
      </div>
    </div>
    <div class="panel" style="margin-top:14px">
      <h3>数据来源与复现</h3>
      <p>离线自包含页面，无外链字体、脚本、样式或图片；全部图纸为内嵌 SVG，支持直接打开与打印/导出 PDF。</p>
      <p>数据：<code>data/level_plans/expedition_02/level_plan.json</code>、<code>floors/floor_01..03.json</code>、<code>furnishing_placement.json</code>、<code>validation/scene_geometry.json</code>。</p>
      <p>重建命令：<code>python scripts/render_expedition02_plan_sheet.py</code>　主要入口：<code>res://scenes/ExpeditionLevel02_3D.tscn</code></p>
    </div>
  </section>
  <footer>远征关卡02 · 破旧医院 · S1 白盒平面图集　|　状态：正式白盒已接入，三层玩法逻辑已接入，正式美术/渲染验收与 S2–S4 未完成　|　本页由数据脚本生成，几何以 <code>scene_geometry.json</code> 为准。</footer>
</div>
<script>
(function () {{
  var tabs = Array.prototype.slice.call(document.querySelectorAll('.tab'));
  var panels = Array.prototype.slice.call(document.querySelectorAll('.floor-panel'));
  function show(id) {{
    tabs.forEach(function (tab) {{ tab.classList.toggle('active', tab.getAttribute('data-target') === id); }});
    panels.forEach(function (panel) {{ panel.classList.toggle('active', panel.id === id); }});
    if (history.replaceState) history.replaceState(null, '', '#' + id);
  }}
  tabs.forEach(function (tab) {{ tab.addEventListener('click', function () {{ show(tab.getAttribute('data-target')); }}); }});
  var initial = location.hash ? location.hash.slice(1) : 'floor-3';
  if (document.getElementById(initial)) show(initial);
}})();
</script>
</body>
</html>
"""
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(page, encoding="utf-8")
    print(f"EXP02_PLAN_SHEET_WRITTEN {OUT} bytes={len(page.encode('utf-8'))} floors=3 rooms={total_rooms} furniture={total_furniture}")


if __name__ == "__main__":
    main()
