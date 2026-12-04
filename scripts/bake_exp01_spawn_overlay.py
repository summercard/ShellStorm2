# -*- coding: utf-8 -*-
"""把刷怪标注烘焙到远征01 房间顶视截图上（一次性交付物）。

为什么烘焙而不是网页叠 SVG：
  浏览器里 SVG 覆盖层要靠 `width/height:100%` 与容器严格同比例，
  容器高度一旦与图片不同（section 用 flex 居中、图片加载前高度为 0），
  viewBox 就会被拉伸，标注整体偏移 —— 实测出现过 5 m 级错位。
  烘焙进 PNG 没有这层耦合：1 m = H/span 像素，房心在图像中心，钉死。

输入：outputs/exp01_topdown/<room>.png + _report.json（截图脚本自产，含 span/center）
输出：outputs/exp01_topdown/<room>_annot.jpg（网页直接内嵌）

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
sys.stdout.reconfigure(encoding="utf-8")

FONT_PATHS = [
    "C:/Windows/Fonts/msyhbd.ttc",
    "C:/Windows/Fonts/msyh.ttc",
    "C:/Windows/Fonts/simhei.ttf",
]

KIND = {
    "melee":   "#e53935",
    "meleeS":  "#ef7a72",
    "ranged":  "#1565c0",
    "rangedS": "#4a8fe0",
    "fat":     "#ef6c00",
    "fatS":    "#f9a825",
    "bomb":    "#b8952a",
    "elite":   "#8e24aa",
    "boss":    "#c62828",
}

# ---------------------------------------------------------------- 房间编成
# 与 floor_00.json 一致；span/size 由 _report.json 提供（同一份取景参数）
ROOMS = {
    "entry": {"size": (15, 15), "ports": [("A", -7.5, 0, -1, 0, ""), ("B", 0, 7.5, 0, 1, "room_01")], "boxes": [], "trigger": None, "reinforce": None},
    "room_01": {
        "size": (45, 40),
        "ports": [("A", -22.5, -12.5, -1, 0, "entry"), ("B", 15, 20, 0, 1, "room_02"),
                  ("C", -15, -20, 0, -1, ""), ("D", 15, -20, 0, -1, "")],
        "boxes": [
            (0, -10, -12.5, 3, 3, [("melee", 2)], False, None),
            (1, 0, -12.5, 3, 3, [("melee", 2)], False, None),
            (2, 15, -2.5, 3, 3, [("melee", 2)], False, None),
            (3, 15, 12.5, 4, 4, [("melee", 2)], True, None),
        ],
        "trigger": None, "reinforce": None,
    },
    "room_02": {
        "size": (40, 30),
        "ports": [("A", -20, -2.5, -1, 0, "room_01"), ("B", 20, -2.5, 1, 0, "room_03")],
        "boxes": [
            (0, -12.5, -2.5, 4, 4, [("melee", 2), ("bomb", 1)], False, None),
            (1, 12.5, -2.5, 4, 4, [("melee", 2), ("bomb", 1)], False, None),
            (2, 2.5, 2.5, 4, 2, [("ranged", 1)], False, (1, 2)),
            (3, -2.5, -2.5, 4, 4, [("melee", 2)], True, None),
        ],
        "trigger": None, "reinforce": None,
    },
    "room_03": {
        "size": (30, 40),
        "ports": [("A", -15, -2.5, -1, 0, "room_02"), ("B", 15, -2.5, 1, 0, "room_04")],
        "boxes": [], "trigger": (["A", "B"], 2, 3), "reinforce": None,
    },
    "room_04": {
        "size": (45, 40),
        "ports": [("A", -22.5, -12.5, -1, 0, "room_03"), ("B", 15, 20, 0, 1, "room_05"),
                  ("C", -15, -20, 0, -1, ""), ("D", 15, -20, 0, -1, "")],
        "boxes": [], "trigger": (["A", "B"], 2, 3), "reinforce": None,
    },
    "room_05": {
        "size": (30, 60),
        "ports": [("A", -2.5, -30, 0, -1, "room_04"), ("B", -2.5, 30, 0, 1, "room_06")],
        "boxes": [
            (0, -7.5, -22.5, 4, 4, [("melee", 3), ("bomb", 1)], False, None),
            (1, 7.5, -22.5, 3, 3, [("melee", 2)], False, None),
            (2, -7.5, 22.5, 4, 4, [("melee", 4)], True, None),
            (3, 7.5, 22.5, 4, 4, [("melee", 4), ("bomb", 1)], False, None),
            (4, 2.5, -17.5, 4, 4, [("melee", 2), ("fat", 1)], False, None),
            (5, 2.5, -12.5, 4, 4, [("melee", 2), ("ranged", 1)], False, None),
            (6, 2.5, -7.5, 4, 4, [("melee", 2), ("fat", 1)], False, None),
            (7, 2.5, -2.5, 4, 4, [("melee", 2), ("ranged", 1)], False, None),
            (8, 2.5, 2.5, 4, 4, [("melee", 2), ("fat", 1)], False, None),
            (9, 2.5, 7.5, 4, 4, [("melee", 2), ("ranged", 1)], False, None),
            (10, 2.5, 12.5, 4, 4, [("melee", 2), ("fat", 1)], False, None),
            (11, 2.5, 17.5, 4, 4, [("melee", 2), ("ranged", 1)], False, None),
        ],
        "trigger": None, "reinforce": None,
    },
    "room_06": {
        "size": (40, 30),
        "ports": [("A", -20, -2.5, -1, 0, "room_05"), ("B", 20, -2.5, 1, 0, "room_07")],
        "boxes": [], "trigger": (["A", "B"], 2, 3), "reinforce": None,
    },
    "room_07": {
        "size": (25, 25),
        "ports": [("A", -12.5, 0, -1, 0, "room_06"), ("B", 12.5, 0, 1, 0, "room_08")],
        "boxes": [
            (0, 0, 0, 4, 4, [("melee", 2)], False, None),
            (1, -5, -5, 4, 4, [("melee", 3)], False, None),
            (2, 5, 5, 4, 4, [("melee", 3)], False, None),
            (3, -5, 5, 4, 4, [("melee", 3)], False, None),
            (4, 5, -5, 4, 4, [("melee", 3)], False, None),
            (5, 0, -5, 4, 4, [("melee", 3)], False, None),
            (6, 0, 5, 4, 4, [("melee", 3)], False, None),
        ],
        "trigger": None, "reinforce": None,
    },
    "room_08": {
        "size": (45, 40),
        "ports": [("A", -22.5, -12.5, -1, 0, "room_07"), ("B", 15, 20, 0, 1, "room_09"),
                  ("C", -15, -20, 0, -1, ""), ("D", 15, -20, 0, -1, "")],
        "boxes": [
            (0, -5, -7.5, 24, 11, [("melee", 10), ("bomb", 2)], True, None),
            (1, 10, 7.5, 15, 15, [("melee", 10), ("ranged", 2), ("bomb", 1)], True, None),
        ],
        "trigger": None, "reinforce": None,
    },
    "room_09": {
        "size": (30, 40),
        "ports": [("A", -15, -2.5, -1, 0, "room_08"), ("B", 15, -2.5, 1, 0, "room_10")],
        "boxes": [], "trigger": (["A", "B"], 2, 3), "reinforce": None,
    },
    "room_10": {
        "size": (40, 30),
        "ports": [("A", -20, -2.5, -1, 0, "room_09"), ("B", 12.5, -15, 0, -1, "boss")],
        "boxes": [], "trigger": (["A", "B"], 2, 3), "reinforce": None,
    },
    "boss": {
        "size": (80, 100),
        "ports": [("P1", 0, 50, 0, 1, "room_10"), ("P2", 40, -22.5, 1, 0, "extraction"),
                  ("P3", -40, -22.5, -1, 0, "")],
        "boxes": [(0, 0, -22.5, 8, 8, [("boss", 1)], True, None)],
        "trigger": None,
        "reinforce": ([-10, 10], [-32.5, -27.5, -22.5, -17.5, -12.5]),
    },
    "extraction": {
        "size": (25, 25),
        "ports": [("P1", -12.5, 0, -1, 0, "boss")],
        "boxes": [], "trigger": None, "reinforce": None,
    },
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


def draw_room(room_id, spec, report):
    src = SRC / f"{room_id}.png"
    if not src.exists():
        print(f"  ! 缺图 {src}")
        return None
    im = Image.open(src).convert("RGB")
    W, H = im.size
    span = float(report["ortho_span_m"])
    ox, oz = (float(v) for v in report["world_center_m"])
    ppm = H / span
    d = ImageDraw.Draw(im, "RGBA")

    def PX(x):
        return W / 2 + (x - ox) * ppm

    def PY(z):
        return H / 2 + (z - oz) * ppm

    def rect(x0, z0, x1, z1, **kw):
        d.rectangle([PX(x0), PY(z0), PX(x1), PY(z1)], **kw)

    sw = max(2, round(ppm * 0.22))       # 主线宽
    dash_w = max(2, round(ppm * 0.20))

    # ── 触发带 ──
    if spec["trigger"]:
        pids, inset, depth = spec["trigger"]
        port_map = {p[0]: p for p in spec["ports"]}
        for pid in pids:
            p = port_map.get(pid)
            if not p:
                continue
            _, px, pz, pox, poz, _t = p
            ix, iz = -pox, -poz
            hw = 1.1
            if abs(ix) > 0.5:
                a, b = px + ix * inset, px + ix * (inset + depth)
                x0, x1 = min(a, b), max(a, b)
                z0, z1 = pz - hw, pz + hw
            else:
                a, b = pz + iz * inset, pz + iz * (inset + depth)
                z0, z1 = min(a, b), max(a, b)
                x0, x1 = px - hw, px + hw
            rect(x0, z0, x1, z1, fill=(255, 140, 0, 105), outline=(255, 138, 0, 255), width=sw)
        # 半区线（opposite_entry：只在与入门相反的一半刷）
        hh = spec["size"][1] / 2
        hw2 = spec["size"][0] / 2
        y0, y1 = PY(-hh), PY(hh)
        ystep = 14
        for yy in range(int(y0), int(y1), ystep * 2):
            d.line([PX(0), yy, PX(0), min(yy + ystep, y1)], fill=(10, 150, 200, 210), width=dash_w)
        d.text((PX(-hw2) + 14, PY(-hh) - 46), "西半区", font=font(24), fill=(8, 95, 125))
        tw = d.textlength("东半区", font=font(24))
        d.text((PX(hw2) - 14 - tw, PY(-hh) - 46), "东半区", font=font(24), fill=(8, 95, 125))

    # ── Boss 增援点 ──
    if spec["reinforce"]:
        xs, zs = spec["reinforce"]
        r = ppm * 1.3
        for x in xs:
            d.line([PX(x), PY(zs[0]), PX(x), PY(zs[-1])], fill=(229, 57, 53, 170), width=dash_w)
            for z in zs:
                d.ellipse([PX(x) - r, PY(z) - r, PX(x) + r, PY(z) + r],
                          fill=(255, 255, 255, 235), outline=(198, 40, 40, 255), width=sw)
        label = "↓ 增援弹射点 · 每排 5 个"
        f = font(24)
        tw = d.textlength(label, font=f)
        tx, ty = PX(0) - tw / 2, PY(zs[-1]) + 46
        d.rectangle([tx - 8, ty - 3, tx + tw + 8, ty + 30], fill=(255, 255, 255, 215), outline=(198, 40, 40, 200), width=2)
        d.text((tx, ty), label, font=f, fill=(160, 25, 25))

    # ── 刷怪盒 ──
    for bid, bx, bz, bw, bh, parts, over, rng in spec["boxes"]:
        col = KIND[parts[0][0]]
        total = sum(n for _, n in parts)
        hi = total + (rng[1] - rng[0] if rng else 0)
        label = f"#{bid} ×{total}–{hi}" if rng else f"#{bid} ×{total}"
        x0, z0 = bx - bw / 2, bz - bh / 2
        x1, z1 = bx + bw / 2, bz + bh / 2
        r, g, b = (int(col[i:i + 2], 16) for i in (1, 3, 5))
        if over:
            # 虚线框
            for (ax, az, bx2, bz2) in ((x0, z0, x1, z0), (x1, z0, x1, z1), (x1, z1, x0, z1), (x0, z1, x0, z0)):
                seg = 9
                length = max(1, int(((bx2 - ax) ** 2 + (bz2 - az) ** 2) ** 0.5 * ppm))
                for i in range(0, length, seg * 2):
                    t0, t1 = i / length, min((i + seg) / length, 1.0)
                    d.line([PX(ax + (bx2 - ax) * t0), PY(az + (bz2 - az) * t0),
                            PX(ax + (bx2 - ax) * t1), PY(az + (bz2 - az) * t1)], fill=(r, g, b, 255), width=sw + 1)
        else:
            rect(x0, z0, x1, z1, fill=(r, g, b, 46), outline=(r, g, b, 255), width=sw + 1)
        # 白底胶囊标签
        f = font(26)
        tw = d.textlength(label, font=f)
        cx, cy = PX(bx), PY(bz)
        d.rounded_rectangle([cx - tw / 2 - 10, cy - 19, cx + tw / 2 + 10, cy + 19],
                            radius=8, fill=(255, 255, 255, 242), outline=(r, g, b, 255), width=3)
        d.text((cx - tw / 2, cy - 15), label, font=f, fill=(r, g, b))

    # ── 门 ──
    for pid, px, pz, pox, poz, target in spec["ports"]:
        active = bool(target)
        col = (0, 164, 224) if active else (91, 109, 128)
        dw = 2.2
        if abs(pox) > 0.5:
            d.line([PX(px), PY(pz - dw / 2), PX(px), PY(pz + dw / 2)], fill=col, width=max(5, round(ppm * 0.5)))
        else:
            d.line([PX(px - dw / 2), PY(pz), PX(px + dw / 2), PY(pz)], fill=col, width=max(5, round(ppm * 0.5)))
        L = 4.6
        ax, az = px + pox * L, pz + poz * L
        d.line([PX(px), PY(pz), PX(ax), PY(az)], fill=col, width=sw)
        rr = max(4, round(ppm * 0.9))
        d.ellipse([PX(ax) - rr, PY(az) - rr, PX(ax) + rr, PY(az) + rr], fill=col)

        txt = pid + (" → " + short(target) if active else "")
        f = font(25)
        tw = d.textlength(txt, font=f)
        hw2, hh2 = spec["size"][0] / 2, spec["size"][1] / 2
        lx = PX(ax) + (pox * 24 if abs(pox) > 0.5 else 0)
        ly = PY(az) + (poz * 26 if abs(poz) > 0.5 else 0)
        anchor = "ls" if pox > 0.1 else "rs" if pox < -0.1 else "ms"
        # 越界翻到门内侧
        if anchor == "ls" and lx + tw > PX(hw2) + 30:
            lx, anchor = PX(px) - pox * 20, "rs"
            ly -= 26
        elif anchor == "rs" and lx - tw < PX(-hw2) - 30:
            lx, anchor = PX(px) - pox * 20, "ls"
            ly -= 26
        if anchor == "ms":
            ly = PY(az) - (26 if poz > 0 else -12)
        # 描边提升可读性
        for dx in (-2, 0, 2):
            for dy in (-2, 0, 2):
                d.text((lx + dx, ly + dy), txt, font=f, fill=(255, 255, 255, 200), anchor=anchor)
        d.text((lx, ly), txt, font=f, fill=(5, 83, 110) if active else (70, 84, 98), anchor=anchor)

    # 裁到「房间 + 7 m 外沿」：截图是正方形，竖长房（桥 30×60）不裁会两侧大片黑，
    # 网页里整图被压到列宽后房间只剩三分之一宽。7 m 保证门外标签与箭头不被切。
    m = 9.5
    w2, h2 = spec["size"][0] / 2 + m, spec["size"][1] / 2 + m
    crop = (max(0, PX(-w2)), max(0, PY(-h2)), min(W, PX(w2)), min(H, PY(h2)))
    im = im.crop(tuple(int(v) for v in crop))

    out = SRC / f"{room_id}_annot.jpg"
    im.save(out, quality=86, optimize=True)
    return out


def main():
    report = {r["room"]: r for r in json.load(io.open(SRC / "_report.json", encoding="utf-8"))
              if r.get("ok")}
    for rid in ORDER:
        if rid not in report:
            print(f"跳过 {rid}：无截图")
            continue
        p = draw_room(rid, ROOMS[rid], report[rid])
        if p:
            print(f"{rid:10s} -> {p.name}  {p.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
