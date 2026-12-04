# -*- coding: utf-8 -*-
"""把刷怪标注烘焙到远征01 房间顶视截图上（一次性交付物）。

为什么烘焙而不是网页叠 SVG：
  浏览器里 SVG 覆盖层要靠容器与图片严格同比例，容器高度一旦与图片不同
  （section 用 flex 居中、图片加载前高度为 0），viewBox 就会被拉伸，
  标注整体偏移 —— 实测出现过 5 m 级错位。
  烘焙进 JPEG 没有这层耦合：1 m = H/span 像素，房心在图像中心，钉死。

**数据只读 floor_00.json**（房型尺寸 / 端口 / 盒位 / 触发带 / Boss 增援），
盒内清单读 data/spawn_boxes/*.json，`spawn_overrides` 与 `size_m` 覆盖优先。
本脚本不内置任何房间编成表 —— 图随真源走，不维护第二份（改数据后重跑即可）。

输入：outputs/exp01_topdown/<room>.png + _report.json（截图脚本自产，含 span/center）
输出：outputs/exp01_topdown/<room>_annot.jpg（供 embed 脚本内嵌进网页）

坐标：全部是 floor_00.json 的房间局部米，房心为原点，x 向右、z 向下（屏幕 +y）。
"""

import io
import json
import os
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "outputs/exp01_topdown"
FLOOR = ROOT / "data/level_plans/expedition_01/floors/floor_00.json"
BOXDIR = ROOT / "data/spawn_boxes"
sys.stdout.reconfigure(encoding="utf-8")

FONT_PATHS = [
    "C:/Windows/Fonts/msyhbd.ttc",
    "C:/Windows/Fonts/msyh.ttc",
    "C:/Windows/Fonts/simhei.ttf",
]

KIND = {
    "melee_chaser": "#e53935",
    "melee_chaser_strong": "#ef7a72",
    "ranged_caster": "#1565c0",
    "ranged_caster_strong": "#4a8fe0",
    "fat_zombie03": "#ef6c00",
    "fat_zombie03_strong": "#f9a825",
    "exploder": "#b8952a",
    "exploder_strong": "#c9a227",
    "ambusher": "#7b1fa2",
    "summoner": "#8e24aa",
    "elite": "#8e24aa",
    "boss": "#c62828",
}

ORDER = ["entry", "room_01", "room_02", "room_03", "room_04", "room_05",
         "room_06", "room_07", "room_08", "room_09", "room_10", "boss", "extraction"]


def font(px):
    for p in FONT_PATHS:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, px)
            except OSError:
                continue
    return ImageFont.load_default()


def short(target):
    if not target:
        return ""
    if target.startswith("room_"):
        return "r" + target[5:]
    return "exit" if target == "extraction" else target


# ---------------------------------------------------------------- 读真源

def load_boxes():
    cache = {}
    for path in BOXDIR.glob("*.json"):
        try:
            cache[path.stem] = json.load(io.open(path, encoding="utf-8"))
        except (OSError, ValueError):
            continue
    return cache


def box_parts(placement, boxes):
    """返回 [(type, count_min, count_max_or_None), ...]；spawn_overrides 优先。"""
    raw = placement.get("spawn_overrides")
    if not raw:
        raw = (boxes.get(str(placement.get("box", ""))) or {}).get("spawns", [])
    out = []
    for e in raw:
        t = str(e.get("type", ""))
        if not t:
            continue
        c = e.get("count", 0)
        if isinstance(c, dict):
            lo, hi = int(c.get("min", 0)), int(c.get("max", 0))
        else:
            lo, hi = int(c or 0), int(c or 0)
        if lo <= 0:
            continue
        out.append((t, lo, hi if hi > lo else None))
    return out


def box_size(placement, boxes):
    s = placement.get("size_m")
    if isinstance(s, list) and len(s) >= 2:
        return float(s[0]), float(s[1])
    raw = (boxes.get(str(placement.get("box", ""))) or {}).get("size_m") or [4, 3, 4]
    return float(raw[0]), float(raw[2])




def _dashed_arrow(d, PX, PY, x0, z0, x1, z1, fill, width, dash=9):
    """米制虚线箭头：从 (x0,z0) 到 (x1,z1)，末端带一个三角头。

    单独写而不复用 ImageDraw.line，是因为触发区出怪侧要「虚线 + 箭头」两个特征
    同时表达方向，实线会和刷怪盒的实线框混在一起分不清。
    """
    import math
    ax, ay = PX(x0), PY(z0)
    bx, by = PX(x1), PY(z1)
    total = math.hypot(bx - ax, by - ay)
    if total < 1:
        return
    ux, uy = (bx - ax) / total, (by - ay) / total
    # 留 12 px 给箭头尖，箭头本体不画虚线
    head = min(14.0, total * 0.35)
    body = total - head
    pos = 0.0
    while pos < body:
        seg = min(dash, body - pos)
        d.line([ax + ux * pos, ay + uy * pos, ax + ux * (pos + seg), ay + uy * (pos + seg)],
               fill=fill, width=width)
        pos += dash * 2
    half = head * 0.38
    d.polygon([
        (bx, by),
        (bx - ux * head - uy * half, by - uy * head + ux * half),
        (bx - ux * head + uy * half, by - uy * head - ux * half),
    ], fill=fill)



def _pick_label_y(cx, cy, tw, ppm, placed, box_h):
    """给刷怪盒标签挑一个不撞车的纵坐标。

    返回候选优先序：盒心 → 上移半格 → 下移半格 → 上移一格 → 下移一格。
    `placed` 是已占用的像素矩形列表（就地追加由调用方做）。
    """
    half_w = tw / 2 + 12
    step = max(26.0, box_h * ppm * 0.55)
    for k in (0, -1, 1, -2, 2):
        y = cy + k * step
        rect = [cx - half_w, y - 21, cx + half_w, y + 21]
        if not any(_rects_overlap(rect, other) for other in placed):
            return y
    return cy


def _rects_overlap(a, b):
    return not (a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1])


# ---------------------------------------------------------------- 绘制

def draw_room(room, report, boxes):
    room_id = str(room["key"])
    src = SRC / f"{room_id}.png"
    if not src.exists():
        print(f"  ! 缺图 {src.name}")
        return None

    im = Image.open(src).convert("RGB")
    W, H = im.size
    span = float(report["ortho_span_m"])
    ox, oz = (float(v) for v in report["world_center_m"])
    ppm = H / span
    d = ImageDraw.Draw(im, "RGBA")

    rw, rh = float(room["size_m"][0]), float(room["size_m"][1])
    hw, hh = rw / 2, rh / 2

    def PX(x):
        return W / 2 + (x - ox) * ppm

    def PY(z):
        return H / 2 + (z - oz) * ppm

    def rect(x0, z0, x1, z1, **kw):
        d.rectangle([PX(x0), PY(z0), PX(x1), PY(z1)], **kw)

    # 内容外接框（米）：裁剪不能只按房间尺寸，否则贴门外的标签会被切掉
    ext = [-1e9, 1e9, -1e9, 1e9]

    def mark(x0, z0, x1, z1):
        ext[0] = max(ext[0], x0, x1)
        ext[1] = min(ext[1], x0, x1)
        ext[2] = max(ext[2], z0, z1)
        ext[3] = min(ext[3], z0, z1)

    sw = max(2, round(ppm * 0.22))
    dash_w = max(2, round(ppm * 0.20))

    ports = {p.get("port_id"): p for p in room.get("connection_ports", [])}
    enc = room.get("encounter") or {}

    # ── 触发区 ──
    # `encounter.trigger` 可以是单对象，也可以是**数组**（双入口房各一处）。
    # 画法从数据现读 —— 数据一改重跑即同步，脚本里不另存坐标。
    trig_raw = enc.get("trigger")
    trig_entries = trig_raw if isinstance(trig_raw, list) else (
        [trig_raw] if isinstance(trig_raw, dict) else [])
    # 逐区记下「出怪侧」：反入口方向的单位向量 + 该区的名字。
    # 多区房间各区的入口可能不同轴（room_04 的 A 门是 x 轴、B 门是 z 轴），
    # 所以不能用一条全局中线加两个半区标签来表达 —— 那样必然有两区标错。
    spawn_sides = []
    for ti, trig in enumerate(trig_entries):
        if not isinstance(trig, dict) or not trig:
            continue
        shape = str(trig.get("shape", "circle"))
        tag = str(trig.get("origin_port_id") or enc.get("spawn_origin_port_id") or "")
        multi = len(trig_entries) > 1
        if shape == "box":
            # 矩形盒：center_m + size_m（房间局部米），见设计 §3.3.8 / §3.3.9
            cx, cz = (float(v) for v in trig.get("center_m", [0.0, 0.0]))
            bw, bd = (float(v) for v in trig.get("size_m", [1.0, 1.0]))
            x0, z0 = cx - bw / 2, cz - bd / 2
            x1, z1 = cx + bw / 2, cz + bd / 2
            mark(x0, z0, x1, z1)
            rect(x0, z0, x1, z1, fill=(255, 140, 0, 92),
                 outline=(255, 138, 0, 255), width=sw + 1)
            label = "触发%d · %.0f×%.0f m" % (ti + 1, bw, bd) if multi \
                else "触发 · %.0f×%.0f m" % (bw, bd)
            if tag:
                label += " · 入口%s" % tag
            f = font(22)
            tw = d.textlength(label, font=f)
            ly = PY(z0) - 34
            d.rectangle([PX(cx) - tw / 2 - 8, ly - 3, PX(cx) + tw / 2 + 8, ly + 25],
                        fill=(255, 255, 255, 236), outline=(255, 138, 0, 230), width=2)
            d.text((PX(cx) - tw / 2, ly), label, font=f, fill=(160, 90, 0))
            mark(cx - tw / ppm / 2 - 0.6, z0 - 2.4, cx + tw / ppm / 2 + 0.6, z0)
            if str(enc.get("remote_spawn_policy", "")) == "opposite_entry":
                origin = ports.get(tag)
                if origin:
                    sx = -float(origin["outward"][0])
                    sz = -float(origin["outward"][1])
                    spawn_sides.append({
                        "idx": ti + 1, "kind": "box",
                        "from": (cx, cz), "to": (cx + sx * (bw * 0.34), cz + sz * (bd * 0.34)),
                        "dir": (sx, sz), "box": (x0, z0, x1, z1),
                        "center": (cx, cz),
                    })
        else:
            inset = float(trig.get("inset_m", 0.0))
            depth = float(trig.get("depth_m", 1.0))
            for pid in trig.get("port_ids", []):
                p = ports.get(pid)
                if not p:
                    continue
                px, pz = (float(v) for v in p["position_m"])
                pox, poz = (float(v) for v in p["outward"])
                ix, iz = -pox, -poz
                half = 1.1                     # 门净宽 2.2 / 2
                if abs(ix) > 0.5:
                    a, b = px + ix * inset, px + ix * (inset + depth)
                    x0, x1 = min(a, b), max(a, b)
                    z0, z1 = pz - half, pz + half
                else:
                    a, b = pz + iz * inset, pz + iz * (inset + depth)
                    z0, z1 = min(a, b), max(a, b)
                    x0, x1 = px - half, px + half
                mark(x0, z0, x1, z1)
                rect(x0, z0, x1, z1, fill=(255, 140, 0, 100),
                     outline=(255, 138, 0, 255), width=sw)
                if str(enc.get("remote_spawn_policy", "")) == "opposite_entry":
                    spawn_sides.append({
                        "idx": ti + 1, "kind": "door",
                        "from": (px, pz), "to": (px + ix * 9.0, pz + iz * 9.0),
                        "dir": (ix, iz), "box": (x0, z0, x1, z1),
                    })

    # 出怪侧：从触发区往外画一支虚线箭头，落在**真正出怪的那一半**。
    # 多区房间（room_03/04）两个方向反半区不同轴，箭头比「中线+半区名」可靠得多：
    # 图上直接读到「这个区踩下去，怪在这边出」。
    # 出怪侧：在盒**内部**画一支短箭头 + 一行「→ 某半区出怪」。
    # 不画长箭头跨到半区中心的原因：双触发区房间的两个反半区方向相反，
    # 长箭头会在房心交汇、标签互相压住（实测过一次）。盒内标注不越界也不可能重叠。
    if spawn_sides:
        f = font(19)
        for side in spawn_sides:
            fx, fz = side["from"]
            tx, tz = side["to"]
            _dashed_arrow(d, PX, PY, fx, fz, tx, tz,
                          fill=(198, 96, 0, 235), width=max(2, sw - 1), dash=8)
            dx, dz = tx - fx, tz - fz
            if abs(dx) >= abs(dz):
                zone = "东半区" if dx > 0 else "西半区"
            else:
                zone = "南半区" if dz > 0 else "北半区"
            txt = ("触发%d → %s出怪" % (side["idx"], zone)) if len(spawn_sides) > 1 \
                else ("→ %s出怪" % zone)
            tw = d.textlength(txt, font=f)
            lx = PX(fx) - tw / 2
            ly = PY(fz) + 22
            d.rectangle([lx - 6, ly - 2, lx + tw + 6, ly + 21],
                        fill=(255, 250, 240, 240), outline=(214, 120, 0, 235), width=2)
            d.text((lx, ly), txt, font=f, fill=(150, 82, 0))

    # ── Boss 增援点 ──
    plan = room.get("boss_reinforcement_plan") or {}
    if plan.get("enabled"):
        r = ppm * 1.3
        xs_all, zs_all = [], []
        for row in plan.get("spawn_rows", []):
            x = float(row.get("x_m", 0))
            zs = [float(v) for v in row.get("z_m", [])]
            if not zs:
                continue
            xs_all.append(x)
            zs_all += zs
            d.line([PX(x), PY(min(zs)), PX(x), PY(max(zs))],
                   fill=(229, 57, 53, 175), width=dash_w)
            for z in zs:
                d.ellipse([PX(x) - r, PY(z) - r, PX(x) + r, PY(z) + r],
                          fill=(255, 255, 255, 235), outline=(198, 40, 40, 255), width=sw)
        if zs_all:
            per_row = len(zs_all) // max(1, len(xs_all))
            label = "↑ 增援弹射点 · 每排 %d 个" % per_row
            f = font(23)
            tw = d.textlength(label, font=f)
            tx = PX(sum(xs_all) / len(xs_all)) - tw / 2
            ty = PY(max(zs_all)) + 46
            d.rectangle([tx - 8, ty - 3, tx + tw + 8, ty + 29],
                        fill=(255, 255, 255, 218), outline=(198, 40, 40, 200), width=2)
            d.text((tx, ty), label, font=f, fill=(160, 25, 25))

    # ── 刷怪盒 ──
    placed_labels = []
    for i, pl in enumerate(room.get("spawn_placements", [])):
        parts = box_parts(pl, boxes)
        if not parts:
            continue
        bw, bh = box_size(pl, boxes)
        bx, bz = (float(v) for v in pl.get("center_m", [0, 0]))
        x0, z0, x1, z1 = bx - bw / 2, bz - bh / 2, bx + bw / 2, bz + bh / 2
        mark(x0, z0, x1, z1)

        col = KIND.get(parts[0][0], "#e53935")
        r, g, b = (int(col[k:k + 2], 16) for k in (1, 3, 5))
        total = sum(p[1] for p in parts)
        hi = total + sum((p[2] - p[1]) if p[2] else 0 for p in parts)
        label = f"#{i} ×{total}–{hi}" if hi > total else f"#{i} ×{total}"

        custom = bool(pl.get("spawn_overrides")) or ("size_m" in pl)
        if custom:
            for (ax, az, bx2, bz2) in ((x0, z0, x1, z0), (x1, z0, x1, z1),
                                       (x1, z1, x0, z1), (x0, z1, x0, z0)):
                length = max(1, int(((bx2 - ax) ** 2 + (bz2 - az) ** 2) ** 0.5 * ppm))
                seg = 10
                for k in range(0, length, seg * 2):
                    t0, t1 = k / length, min((k + seg) / length, 1.0)
                    d.line([PX(ax + (bx2 - ax) * t0), PY(az + (bz2 - az) * t0),
                            PX(ax + (bx2 - ax) * t1), PY(az + (bz2 - az) * t1)],
                           fill=(r, g, b, 255), width=sw + 1)
        else:
            rect(x0, z0, x1, z1, fill=(r, g, b, 44), outline=(r, g, b, 255), width=sw + 1)

        f = font(26)
        tw = d.textlength(label, font=f)
        # 标签放盒心。若与已放下的标签相撞（相邻两行盒只隔 5 m 时会撞），
        # 依次上移半格、下移半格、上移一格 —— 宁可挪标签也不挪盒子：
        # 盒子位置是设计数据，标签只是读图辅助。
        cy = _pick_label_y(PX(bx), PY(bz), tw, ppm, placed_labels, bh)
        cx = PX(bx)
        box_rect = [cx - tw / 2 - 10, cy - 19, cx + tw / 2 + 10, cy + 19]
        placed_labels.append(box_rect)
        d.rounded_rectangle(box_rect, radius=8, fill=(255, 255, 255, 242),
                            outline=(r, g, b, 255), width=3)
        d.text((cx - tw / 2, cy - 15), label, font=f, fill=(r, g, b))

    # ── 门 ──
    for pid, p in ports.items():
        px, pz = (float(v) for v in p["position_m"])
        pox, poz = (float(v) for v in p["outward"])
        target = str(p.get("target", ""))
        active = bool(target)
        col = (0, 164, 224) if active else (91, 109, 128)
        dw = 2.2
        thick = max(5, round(ppm * 0.5))
        if abs(pox) > 0.5:
            d.line([PX(px), PY(pz - dw / 2), PX(px), PY(pz + dw / 2)], fill=col, width=thick)
        else:
            d.line([PX(px - dw / 2), PY(pz), PX(px + dw / 2), PY(pz)], fill=col, width=thick)
        L = 4.6
        ax, az = px + pox * L, pz + poz * L
        d.line([PX(px), PY(pz), PX(ax), PY(az)], fill=col, width=sw)
        rr = max(4, round(ppm * 0.9))
        rim = rr / ppm + 1.2
        mark(ax - rim, az - rim, ax + rim, az + rim)
        d.ellipse([PX(ax) - rr, PY(az) - rr, PX(ax) + rr, PY(az) + rr], fill=col)

        txt = pid + (" → " + short(target) if active else "")
        f = font(25)
        tw = d.textlength(txt, font=f)
        # 标签一律挂到门外（沿外法线退 1.7 m）。反复「放不下就翻房内」会把标签
        # 压到触发带上，而触发带正是这张图要说明的东西。
        if abs(pox) > 0.5:
            lx, ly = PX(px + pox * 1.7), PY(pz - 2.4)
            anchor = "ls" if pox > 0 else "rs"
        else:
            lx = PX(px)
            ly = PY(pz + poz * 1.7) - (10 if poz > 0 else 40)
            anchor = "ms"
        x_m = ox + (lx - PX(0)) / ppm
        z_m = oz + (ly - PY(0)) / ppm
        w_m = tw / ppm
        if anchor == "ls":
            mark(x_m, z_m - 2.0, x_m + w_m, z_m + 0.6)
        elif anchor == "rs":
            mark(x_m - w_m, z_m - 2.0, x_m, z_m + 0.6)
        else:
            mark(x_m - w_m / 2, z_m - 2.0, x_m + w_m / 2, z_m + 0.6)
        for dx in (-2, 0, 2):
            for dy in (-2, 0, 2):
                d.text((lx + dx, ly + dy), txt, font=f, fill=(255, 255, 255, 210), anchor=anchor)
        d.text((lx, ly), txt, font=f,
               fill=(5, 83, 110) if active else (70, 84, 98), anchor=anchor)

    # 裁到「房间 + 自适应留白」与「内容外接框」的并集
    m = min(7.5, max(3.2, max(rw, rh) * 0.13))
    x0m = min(-hw - m, ext[1] - 1.0)
    x1m = max(hw + m, ext[0] + 1.0)
    z0m = min(-hh - m, ext[3] - 1.0)
    z1m = max(hh + m, ext[2] + 1.0)
    crop = (max(0, PX(x0m)), max(0, PY(z0m)), min(W, PX(x1m)), min(H, PY(z1m)))
    im = im.crop(tuple(int(v) for v in crop))
    if min(im.size) > 1100:
        k = 1100 / min(im.size)
        im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)

    out = SRC / f"{room_id}_annot.jpg"
    im.save(out, quality=86, optimize=True)
    return out


def collect_boxes(room, boxes):
    """导出网页侧栏用的盒位摘要：位置/尺寸/内容，单一来源 = floor_00.json。"""
    out = []
    for i, pl in enumerate(room.get("spawn_placements", [])):
        parts = box_parts(pl, boxes)
        if not parts:
            continue
        bw, bh = box_size(pl, boxes)
        cx, cz = (float(v) for v in pl.get("center_m", [0, 0]))
        out.append({
            "i": i,
            "c": [round(cx, 2), round(cz, 2)],
            "s": [round(bw, 2), round(bh, 2)],
            "parts": [{"t": t, "n": lo, "hi": hi} for (t, lo, hi) in parts],
            "over": bool(pl.get("spawn_overrides")) or ("size_m" in pl),
        })
    return out


def collect_trigger(room):
    """导出网页侧栏用的触发区摘要：形状 + 可调参数 + 出怪侧。

    单一来源 = `encounter.trigger`，允许单对象或数组。返回 `{"zones": [...], ...}`；
    数组形态下每区**各自**带 `origin_port`，侧栏要按区逐条列 —— 只写一条
    「入口 A」会让另一区看起来没有入口，而实际上它按 B 算反半区。
    """
    enc = room.get("encounter") or {}
    raw = enc.get("trigger")
    entries = raw if isinstance(raw, list) else ([raw] if isinstance(raw, dict) else [])
    entries = [e for e in entries if isinstance(e, dict) and e]
    if not entries:
        return None
    opposite = str(enc.get("remote_spawn_policy", "")) == "opposite_entry"
    zones = []
    for i, trig in enumerate(entries):
        shape = str(trig.get("shape", "circle"))
        zone = {"i": i + 1, "shape": shape}
        if shape == "box":
            zone["center"] = [round(float(v), 2) for v in trig.get("center_m", [0, 0])]
            zone["size"] = [round(float(v), 2) for v in trig.get("size_m", [1, 1])]
        elif shape == "door_entries":
            zone["port_ids"] = [str(v) for v in trig.get("port_ids", [])]
            zone["inset"] = round(float(trig.get("inset_m", 0.0)), 2)
            zone["depth"] = round(float(trig.get("depth_m", 1.0)), 2)
        elif shape == "band":
            zone["axis"] = str(trig.get("axis", "z"))
            zone["thickness"] = round(float(trig.get("thickness_m", 6.0)), 2)
            zone["offset"] = [round(float(v), 2) for v in trig.get("offset_m", [0, 0])]
        else:
            zone["radius"] = round(float(trig.get("radius_m", 6.0)), 2)
            zone["offset"] = [round(float(v), 2) for v in trig.get("offset_m", [0, 0])]
        zone["origin_port"] = str(trig.get("origin_port_id") or enc.get("spawn_origin_port_id") or "")
        zone["spawn_side"] = _spawn_side_label(room, trig) if opposite else ""
        zones.append(zone)
    return {
        "zones": zones,
        "multi": len(zones) > 1,
        "opposite_entry": opposite,
        "duration": round(float(enc.get("duration_sec", 0.0)), 1),
    }


def _spawn_side_label(room, trig):
    """反半区落在哪个方位（中文），供侧栏直接写成「从 A 踩下 → 东半区出怪」。"""
    ports = {p.get("port_id"): p for p in room.get("connection_ports", [])}
    tag = str(trig.get("origin_port_id") or (room.get("encounter") or {}).get("spawn_origin_port_id") or "")
    port = ports.get(tag)
    if not port:
        return ""
    ox = -float(port["outward"][0])
    oz = -float(port["outward"][1])
    if abs(ox) >= abs(oz):
        return "东半区" if ox > 0 else "西半区"
    return "南半区" if oz > 0 else "北半区"


def main():
    report = {r["room"]: r for r in
              json.load(io.open(SRC / "_report.json", encoding="utf-8")) if r.get("ok")}
    floor = json.load(io.open(FLOOR, encoding="utf-8"))
    by_key = {r["key"]: r for r in floor["rooms"]}
    boxes = load_boxes()
    payload = {}
    trig_payload = {}
    for rid in ORDER:
        room = by_key.get(rid)
        if room is None or rid not in report:
            print(f"跳过 {rid}：无房表条目或无截图")
            continue
        p = draw_room(room, report[rid], boxes)
        if p:
            payload[rid] = collect_boxes(room, boxes)
            trig_payload[rid] = collect_trigger(room)
            print(f"{rid:10s} -> {p.name}  {p.stat().st_size // 1024} KB  ({len(payload[rid])} 盒)")

    out = SRC / "_boxes.json"
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"盒位摘要 -> {out.name}")

    trig_out = SRC / "_triggers.json"
    trig_out.write_text(
        json.dumps({k: v for k, v in trig_payload.items() if v}, ensure_ascii=False, indent=1),
        encoding="utf-8")
    print(f"触发区摘要 -> {trig_out.name}")


if __name__ == "__main__":
    main()
