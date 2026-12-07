#!/usr/bin/env python3
"""生成《塔楼 98F–97F 平面与刷怪示意》单页图集。

数据来源（不手抄坐标）：
  docs/v0.1/design/refs/tower98_97/layout_snapshot.json
    由 tests/verification/probe_floor_98_97_layout.tscn（98F 运行时真值）
    与 probe_floor97_synthetic.tscn（97F 生成器 + 注入结果）实测导出。
  outputs/floor98_topdown/manifest.json + *.png
    由 tools/capture_floor98_topdown.tscn 用正交相机**俯拍真美术**得到，
    每张图的像素 ↔ 米换算写在 manifest 里，本脚本据此把标注叠上去。
  data/spawn_boxes/*.json
    盒子的 size_m 与 spawns，用来算散布半径与每盒编成。

用法：
  python3 scripts/build_tower98_97_atlas.py
输出：
  docs/v0.1/design/refs/tower98_97/塔楼98-97层平面与刷怪示意.html
"""

from __future__ import annotations

import base64
import html
import io
import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = ROOT / "docs/v0.1/design/refs/tower98_97/layout_snapshot.json"
BOX_DIR = ROOT / "data/spawn_boxes"
PHOTO_DIR = ROOT / "outputs/floor98_topdown"
PHOTO_MANIFEST = PHOTO_DIR / "manifest.json"
OUT = ROOT / "docs/v0.1/design/refs/tower98_97/塔楼98-97层平面与刷怪示意.html"
## 俯拍图内嵌到页面里用多大边长。1400 px 原图按 1000 px 重采样再转 JPEG，
## 单张约 60 KB —— 页面因此可以单文件带走，不依赖 outputs/ 的相对路径。
PHOTO_VIEW_PX = 1000

# 怪种 → (简称, 主色, 说明)。颜色按「在浅底上一眼分得开」挑，不跟游戏内配色绑定。
MONS = {
    "melee_chaser": ("小僵尸", "#4A6C8C", "近战扑咬"),
    "melee_chaser_strong": ("强化小僵尸", "#C2410C", "强化版近战"),
    "fat_zombie03": ("胖子僵尸", "#9A3412", "高血近战"),
    "crt_lasher": ("电视触手", "#7C3AED", "伪装成电视机，近身抽打"),
    "crt_shooter": ("黄眼射手", "#B45309", "远程点射"),
    "exploder": ("炸弹果", "#4D7C0F", "靠近自爆"),
}

ROOM_LABEL = {
    "floor_01_entry": "门厅",
    "floor_01_hub": "走廊",
    "floor_01_main_02": "会议室",
    "floor_01_exit": "办公室",
}

# 单次构建共用的版式审计器。main() 每跑一轮先清空。
AUDIT = None


def load_boxes() -> dict[str, dict]:
    boxes: dict[str, dict] = {}
    for path in sorted(BOX_DIR.glob("box_prologue_*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        boxes[data["box_id"]] = data
    return boxes


def box_counts(box: dict) -> list[tuple[str, int]]:
    out: list[tuple[str, int]] = []
    for spawn in box.get("spawns", []):
        raw = spawn.get("count", 0)
        amount = int(raw.get("max", 0)) if isinstance(raw, dict) else int(raw)
        out.append((str(spawn.get("type", "")), amount))
    return out


def box_radius(box: dict) -> float:
    size = box.get("size_m", [2.0, 3.0, 2.0])
    return max(0.6, min(float(size[0]), float(size[2])) * 0.5)


class Frame:
    """世界平面 (x, z) → SVG 像素。"""

    def __init__(self, xs: list[float], zs: list[float], scale: float, pad: float,
                 offset_x: float = 0.0, offset_y: float = 0.0):
        self.min_x = min(xs)
        self.max_x = max(xs)
        self.min_z = min(zs)
        self.max_z = max(zs)
        self.scale = scale
        self.pad = pad
        self.ox = offset_x
        self.oy = offset_y

    def px(self, x: float) -> float:
        return self.pad + (x - self.min_x) * self.scale

    def py(self, z: float) -> float:
        return self.pad + (z - self.min_z) * self.scale

    @property
    def width(self) -> float:
        return (self.max_x - self.min_x) * self.scale + self.pad * 2

    @property
    def height(self) -> float:
        return (self.max_z - self.min_z) * self.scale + self.pad * 2


def rect(frame: Frame, cx: float, cz: float, w: float, d: float, **attrs) -> str:
    x = frame.px(cx - w / 2)
    y = frame.py(cz - d / 2)
    extra = " ".join(f'{k.replace("_", "-")}="{v}"' for k, v in attrs.items())
    return f'<rect x="{x:.1f}" y="{y:.1f}" width="{w * frame.scale:.1f}" height="{d * frame.scale:.1f}" rx="2" {extra}/>'


def text(frame: Frame, x: float, z: float, value: str, size: float = 10,
         fill: str = "#0f172a", weight: int = 500, anchor: str = "middle") -> str:
    return (f'<text x="{frame.px(x):.1f}" y="{frame.py(z):.1f}" font-size="{size}" '
            f'font-weight="{weight}" text-anchor="{anchor}" dominant-baseline="middle" '
            f'fill="{fill}">{html.escape(value)}</text>')


def door_mark(frame: Frame, axis: str, line: float, at: float, width: float = 2.4) -> str:
    """在墙上开一个门洞：白底压掉墙线，再叠一条虚线表示门位。"""
    half = width / 2
    if axis == "x":
        x = frame.px(line)
        y0 = frame.py(at - half)
        y1 = frame.py(at + half)
        return (f'<line x1="{x:.1f}" y1="{y0:.1f}" x2="{x:.1f}" y2="{y1:.1f}" stroke="#ffffff" stroke-width="4"/>'
                f'<line x1="{x:.1f}" y1="{y0:.1f}" x2="{x:.1f}" y2="{y1:.1f}" stroke="#475569" stroke-width="1" stroke-dasharray="3 2"/>')
    y = frame.py(line)
    x0 = frame.px(at - half)
    x1 = frame.px(at + half)
    return (f'<line x1="{x0:.1f}" y1="{y:.1f}" x2="{x1:.1f}" y2="{y:.1f}" stroke="#ffffff" stroke-width="4"/>'
            f'<line x1="{x0:.1f}" y1="{y:.1f}" x2="{x1:.1f}" y2="{y:.1f}" stroke="#475569" stroke-width="1" stroke-dasharray="3 2"/>')


def text_width_est(value: str, size_px: float) -> float:
    """按字符类别粗估文字像素宽度：中文/全角 1.1 em，ASCII 0.6 em。"""
    return sum(1.1 if ord(ch) > 127 else 0.6 for ch in value) * size_px


class LayoutAudit:
    """收集本次绘制的文字包围盒与房间矩形，出图后自检版式。

    为什么要在脚本里自检：这类图的问题全是「文字压到别的房间 / 被房间边框裁掉」，
    肉眼在 1280 px 截图里看不出来，但打开就是错的。用矩形相交直接判定。
    """

    def __init__(self) -> None:
        self.rooms: list[tuple[str, tuple[float, float, float, float]]] = []
        self.labels: list[tuple[str, tuple[float, float, float, float]]] = []
        self.badges: list[tuple[str, tuple[float, float, float, float]]] = []

    def add_room(self, name: str, x: float, y: float, w: float, h: float) -> None:
        self.rooms.append((name, (x, y, x + w, y + h)))

    def add_label(self, text_value: str, x: float, y: float, w: float, h: float) -> None:
        self.labels.append((text_value, (x, y, x + w, y + h)))

    def add_badge(self, name: str, cx: float, cy: float, r: float) -> None:
        self.badges.append((name, (cx - r, cy - r, cx + r, cy + r)))

    @staticmethod
    def _overlap(a: tuple[float, float, float, float],
                 b: tuple[float, float, float, float]) -> tuple[float, float]:
        dx = min(a[2], b[2]) - max(a[0], b[0])
        dy = min(a[3], b[3]) - max(a[1], b[1])
        return dx, dy

    def problems(self) -> list[str]:
        issues: list[str] = []
        # 1. 标签之间不许相交（同一块画布里，文字压文字就是错的）。
        for i in range(len(self.labels)):
            for j in range(i + 1, len(self.labels)):
                dx, dy = self._overlap(self.labels[i][1], self.labels[j][1])
                if dx > 0.5 and dy > 0.5:
                    issues.append(f"标签重叠：{self.labels[i][0]!r} × {self.labels[j][0]!r}"
                                  f"（{dx:.1f} × {dy:.1f} px）")
        # 2. 标签必须整体落在**某一个**房间内，或完全在所有房间之外（外置引线）。
        for value, box in self.labels:
            inside_any = False
            for _, room in self.rooms:
                dx, dy = self._overlap(box, room)
                if dx >= (box[2] - box[0]) - 0.5 and dy >= (box[3] - box[1]) - 0.5:
                    inside_any = True
                    break
            if inside_any:
                continue
            for name, room in self.rooms:
                dx, dy = self._overlap(box, room)
                if dx > 0.5 and dy > 0.5:
                    issues.append(f"标签跨出房间：{value!r} 与 {name} 相交 {dx:.1f} × {dy:.1f} px")
                    break
        # 3. 文字不许压住怪物徽标（徽标是图上的读数，被压住就白画了）。
        for value, box in self.labels:
            for name, badge in self.badges:
                dx, dy = self._overlap(box, badge)
                if dx > 0.5 and dy > 0.5:
                    issues.append(f"标签压徽标：{value!r} × {name}（{dx:.1f} × {dy:.1f} px）")
        return issues


def room_text_block(frame: Frame, cx: float, cz: float, w: float, d: float,
                    lines: list[tuple[str, float, str, int]],
                    audit: LayoutAudit | None = None,
                    audit_name: str = "") -> str:
    """房间名放在**左上角内侧**，逐行向下排。

    为什么不居中：怪物徽标就摆在房间中心附近，居中的房间名会被徽标压住
    （98F 门厅实测重叠 2.7 px）。左上角是房间内唯一长期空着的区域。
    """
    parts: list[str] = []
    x = frame.px(cx - w / 2) + 4.0
    # 首行基线要让出「上伸部高度」（0.8 em）+ 2 px 内边距，
    # 否则字形上缘会顶到房间边框外。
    y = frame.py(cz - d / 2) + 2.0 + lines[0][1] * 0.8
    first_y = y
    for value, size, fill, weight in lines:
        parts.append(f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" font-weight="{weight}" '
                     f'text-anchor="start" fill="{fill}">{html.escape(value)}</text>')
        y += size * 0.92 + 1.2
    if audit is not None:
        widest = max(text_width_est(value, size) for value, size, _, _ in lines)
        # 包围盒按**字形**算，不按基线：上缘 = 首行基线 - 0.8 em，
        # 下缘 = 末行基线 + 0.25 em 下伸部。之前用基线当上缘，
        # 于是标签在数学上「悬在房间外面」，自检直接报出来。
        top = first_y - lines[0][1] * 0.8
        bottom = (y - lines[-1][1] * 0.92 - 1.2) + lines[-1][1] * 0.25
        audit.add_label(audit_name, x, top, widest, bottom - top)
    return "".join(parts)



def callout(frame: Frame, cx: float, cz: float, w: float, d: float,
            lines: list[tuple[str, float, str, int]], place: str = "above",
            audit: LayoutAudit | None = None, audit_name: str = "") -> str:
    """房间太窄、内部放不下文字时，把标签挪到房间外侧，再用一条引线指回房间。

    判定依据是像素宽度：5 m 走廊在 13 px/m 下只有 65 px，而「② 走廊」四个字
    就要 44 px —— 加上尺寸行必然溢出房间边框（实测会压到隔壁门厅的墙线）。
    """
    parts: list[str] = []
    if place == "left":
        # 贴着房间左墙外侧写：门就开在这面墙上，标签放到房里必然压住房间名。
        tx = frame.px(cx - w / 2) - 8.0
        ty = frame.py(cz)
        anchor = "end"
        parts.append(
            f'<line x1="{frame.px(cx - w / 2) - 2:.1f}" y1="{frame.py(cz):.1f}" '
            f'x2="{tx + 3:.1f}" y2="{ty:.1f}" stroke="#94a3b8" stroke-width="0.8" '
            f'stroke-dasharray="2 2"/>'
        )
    elif place == "below":
        # 放到房间下方外侧：窄长房间（走廊）上方往往紧邻别的房间标签，
        # 下方通常是空的，且引线垂直向下不会穿过房间内部。
        tx = frame.px(cx)
        ty = frame.py(cz + d / 2) + 14.0
        anchor = "middle"
        parts.append(
            f'<line x1="{frame.px(cx):.1f}" y1="{frame.py(cz + d / 2) + 2:.1f}" '
            f'x2="{frame.px(cx):.1f}" y2="{ty - 9:.1f}" stroke="#94a3b8" stroke-width="0.8" '
            f'stroke-dasharray="2 2"/>'
        )
    elif place == "above":
        tx = frame.px(cx)
        ty = frame.py(cz - d / 2) - 8.0 - (len(lines) - 1) * 12.0
        anchor = "middle"
        parts.append(
            f'<line x1="{frame.px(cx):.1f}" y1="{frame.py(cz - d / 2) - 2:.1f}" '
            f'x2="{frame.px(cx):.1f}" y2="{ty + 4:.1f}" stroke="#94a3b8" stroke-width="0.8" '
            f'stroke-dasharray="2 2"/>'
        )
    else:
        tx = frame.px(cx + w / 2) + 8.0
        ty = frame.py(cz) - (len(lines) - 1) * 6.0
        anchor = "start"
        parts.append(
            f'<line x1="{frame.px(cx + w / 2) + 2:.1f}" y1="{frame.py(cz):.1f}" '
            f'x2="{tx - 3:.1f}" y2="{frame.py(cz):.1f}" stroke="#94a3b8" stroke-width="0.8" '
            f'stroke-dasharray="2 2"/>'
        )
    for value, size, fill, weight in lines:
        parts.append(f'<text x="{tx:.1f}" y="{ty:.1f}" font-size="{size}" font-weight="{weight}" '
                     f'text-anchor="{anchor}" fill="{fill}">{html.escape(value)}</text>')
        ty += size * 0.95 + 1.4
    if audit is not None:
        widest = max(text_width_est(value, size) for value, size, _, _ in lines)
        first_baseline = {
            "below": frame.py(cz + d / 2) + 14.0,
            "above": frame.py(cz - d / 2) - 8.0 - (len(lines) - 1) * 12.0,
        }.get(place, frame.py(cz) - (len(lines) - 1) * 6.0)
        top = first_baseline - lines[0][1] * 0.8
        adv = sum(size * 0.95 + 1.4 for _, size, _, _ in lines)
        bottom = first_baseline + (adv - lines[-1][1] * 0.95 - 1.4) + lines[-1][1] * 0.25
        left = (
            tx - widest if anchor == "end"
            else (tx - widest / 2 if anchor == "middle" else tx)
        )
        audit.add_label(audit_name, left, top, widest, bottom - top)
    return "".join(parts)


def spawn_badge(frame: Frame, cx: float, cz: float, counts: list[tuple[str, int]],
                radius_m: float, audit: LayoutAudit | None = None,
                audit_name: str = "") -> str:
    """一个盒子画成一枚徽标：主色取第一个怪种，数字 = 本盒总只数。"""
    total = sum(n for _, n in counts)
    primary = counts[0][0] if counts else "melee_chaser"
    _, color, _ = MONS.get(primary, ("?", "#64748b", ""))
    r = max(8.0, radius_m * frame.scale)
    x = frame.px(cx)
    y = frame.py(cz)
    if audit is not None:
        audit.add_badge(f"{audit_name}({total})", x, y, r)
    parts = [f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="{color}" fill-opacity="0.16" '
             f'stroke="{color}" stroke-width="1.2"/>']
    parts.append(f'<text x="{x:.1f}" y="{y:.1f}" font-size="{max(9.0, min(15.0, r * 1.05)):.1f}" '
                 f'font-weight="700" text-anchor="middle" dominant-baseline="middle" '
                 f'fill="{color}">{total}</text>')
    return "".join(parts)


def room_badge(frame: Frame, cx: float, cz: float, counts: list[tuple[str, int]],
               radius: float = 15.0, audit: LayoutAudit | None = None,
               audit_name: str = "") -> str:
    """房级徽标：一个房间一枚，数字 = 这间房手摆的总只数。"""
    total = sum(n for _, n in counts)
    primary = counts[0][0] if counts else "melee_chaser"
    _, color, _ = MONS.get(primary, ("?", "#64748b", ""))
    x = frame.px(cx)
    y = frame.py(cz)
    if audit is not None:
        audit.add_badge(f"{audit_name}({total})", x, y, radius)
    return (f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{radius:.1f}" fill="{color}" fill-opacity="0.18" '
            f'stroke="{color}" stroke-width="1.4"/>'
            f'<text x="{x:.1f}" y="{y:.1f}" font-size="12" font-weight="700" text-anchor="middle" '
            f'dominant-baseline="middle" fill="{color}">{total}</text>')



# ---------------------------------------------------------------------------
# 98F
# ---------------------------------------------------------------------------

def load_photo_manifest() -> dict[str, dict]:
    """读俯拍清单。缺失时返回空字典，页面自动退回纯示意（不静默用旧图）。"""
    if not PHOTO_MANIFEST.exists():
        return {}
    try:
        data = json.loads(PHOTO_MANIFEST.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    return {str(item.get("room_id", "")): item for item in data if isinstance(item, dict)}


def photo_data_uri(path: Path) -> str:
    """把俯拍大图压成内嵌 JPEG。单文件自包含，页面不依赖 outputs/ 路径。"""
    with Image.open(path) as image:
        resized = image.convert("RGB").resize((PHOTO_VIEW_PX, PHOTO_VIEW_PX), Image.LANCZOS)
        buffer = io.BytesIO()
        resized.save(buffer, format="JPEG", quality=82, optimize=True)
    return "data:image/jpeg;base64," + base64.b64encode(buffer.getvalue()).decode("ascii")


def photo_badge(frame: Frame, cx: float, cz: float, counts: list[tuple[str, int]],
                radius: float = 21.0, audit: LayoutAudit | None = None,
                audit_name: str = "") -> str:
    """俯拍图上的盒子徽标：白底 + 怪种色环 + 只数。

    用白底而不是半透明填充：俯拍背景是灰度美术，半透明色块会被吃掉。
    半径固定像素（不随房间缩放），否则会议室 45 m 跨度的图上徽标会大得离谱。
    """
    total = sum(n for _, n in counts)
    primary = counts[0][0] if counts else "melee_chaser"
    _, color, _ = MONS.get(primary, ("?", "#64748b", ""))
    x = frame.px(cx)
    y = frame.py(cz)
    if audit is not None:
        audit.add_badge(f"{audit_name}({total})", x, y, radius)
    return (
        f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{radius:.1f}" fill="#ffffff" fill-opacity="0.92" '
        f'stroke="{color}" stroke-width="3"/>'
        f'<text x="{x:.1f}" y="{y:.1f}" font-size="17" font-weight="700" text-anchor="middle" '
        f'dominant-baseline="central" fill="{color}">{total}</text>'
    )


def photo_frame(photo: dict) -> Frame:
    """按清单里的中心与跨度建坐标系：世界米 → 图内像素。"""
    cx, cz = float(photo["center"][0]), float(photo["center"][1])
    span = float(photo["span_m"])
    half = span * 0.5
    return Frame(
        [cx - half, cx + half],
        [cz - half, cz + half],
        scale=PHOTO_VIEW_PX / span,
        pad=0.0,
    )


## 每张俯拍图的看点。只写「图上该注意什么」，不重复编成数字（表里有）。
PHOTO_NOTES = {
    "floor_01_entry": (
        "门厅",
        "画面上方那幅斜挂的红色构成主义壁画就是 <code>constructivist_mural_014</code>；"
        "壁画正下方（图上 z≈−2.5）是伪装成电视机的触手怪，西侧 z≈2.5 是三只背对门的小僵尸。"
        "东墙（画面右侧）是 99F 楼梯口，只留门洞。",
    ),
    "floor_01_hub": (
        "走廊",
        "5 × 20 m 的窄通道，5 只小僵尸沿长度零散铺开 —— 不是堵门，是让人一路清过去。"
        "图上左侧是会议室，右侧是门厅；门厅那侧的共墙在 z∈[5,10] 段已按你 12-02 的要求拆掉。",
    ),
    "floor_01_main_02": (
        "会议室",
        "最长的一间（40 × 15 m）。雕塑列在房间中部，3 台伪装电视 + 4 只小僵尸交错沿雕塑排成一线；"
        "进门先看到的是一排「关着的电视」，走近才睁眼。",
    ),
    "floor_01_exit": (
        "办公室",
        "北墙那道裂缝 <code>wall_fractured_000</code>（世界 −30, −5）是 3 只小僵尸的出处："
        "玩家推东门进来，它们从裂缝里走出来且已经锁定玩家。"
        "<b>97F 走的是北墙裂口</b>：裂口在办公室北墙（图上侧），穿出去是西向 20 m 走廊，尽头那道井道下落 11.9 m 到 97F。"
        "西墙那道常规门不通下层。",
    ),
}


def build_floor_98_photos(snapshot: dict, boxes: dict[str, dict],
                          photos: dict[str, dict]) -> tuple[list[str], int]:
    """98F 四间房的真实俯拍 + 标注。返回 (HTML 卡片列表, 总只数)。"""
    floor = snapshot["floor_98"]
    plan_by_id = {str(r["id"]): r for r in floor["plan_rooms"]}
    cards: list[str] = []
    grand_total = 0

    for room in floor["runtime_rooms"]:
        room_id = str(room["room_id"])
        photo = photos.get(room_id)
        title, note = PHOTO_NOTES.get(room_id, (ROOM_LABEL.get(room_id, room_id), ""))
        plan = plan_by_id.get(room_id, {})
        placements = plan.get("spawn_placements") or []
        if not photo:
            cards.append(
                f'<div class="card"><h3>{html.escape(title)}</h3>'
                f'<p class="cap">缺少俯拍图（<code>outputs/floor98_topdown/</code> 里没有 '
                f'<code>{room_id}</code>）。先跑 '
                f'<code>godot --path . --resolution 1400x1400 res://tools/capture_floor98_topdown.tscn</code>。</p></div>'
            )
            continue

        png = PHOTO_DIR / str(photo["png"])
        if not png.exists():
            continue
        frame = photo_frame(photo)
        svg: list[str] = [
            f'<svg viewBox="0 0 {PHOTO_VIEW_PX} {PHOTO_VIEW_PX}" width="100%" '
            f'xmlns="http://www.w3.org/2000/svg" role="img" '
            f'font-family="system-ui, -apple-system, Segoe UI, PingFang SC, Microsoft YaHei, sans-serif">',
            f"<title>{html.escape(title)} 俯拍</title>",
            f'<image href="{photo_data_uri(png)}" x="0" y="0" '
            f'width="{PHOTO_VIEW_PX}" height="{PHOTO_VIEW_PX}"/>',
        ]
        # 房间外框：让「哪一块是这间房」一眼可见。
        w, d = float(photo["size"][0]), float(photo["size"][1])
        svg.append(rect(frame, float(photo["center"][0]), float(photo["center"][1]), w, d,
                        fill="none", stroke="#0ea5e9", stroke_width="2.5"))
        # 盒子徽标。
        room_total = 0
        for placement in placements:
            box = boxes.get(placement["box"])
            if box is None:
                continue
            counts = box_counts(box)
            room_total += sum(n for _, n in counts)
            svg.append(photo_badge(
                frame,
                plan["position"][0] + placement["center_m"][0],
                plan["position"][1] + placement["center_m"][1],
                counts, 21.0, AUDIT, f"{title}/{placement['box']}",
            ))
        # 方位与尺寸：俯拍本身没有方向感和比例尺，必须写死。
        # 加不透明底片 —— 直接叠在浅色地板上会糊得看不清（实测会议室那张就是这样）。
        svg.append(
            f'<rect x="8" y="10" width="176" height="34" rx="6" fill="#0f172a" fill-opacity="0.82"/>'
        )
        svg.append(
            f'<text x="22" y="33" font-size="16" font-weight="700" fill="#ffffff">'
            f'↑ 北（世界 −z）</text>'
        )
        svg.append(
            f'<rect x="{PHOTO_VIEW_PX - 214}" y="{PHOTO_VIEW_PX - 46}" width="206" height="34" '
            f'rx="6" fill="#0f172a" fill-opacity="0.82"/>'
        )
        svg.append(
            f'<text x="{PHOTO_VIEW_PX - 22}" y="{PHOTO_VIEW_PX - 23}" font-size="15" '
            f'text-anchor="end" fill="#ffffff">{w:g} × {d:g} m</text>'
        )
        svg.append("</svg>")
        grand_total += room_total
        chips = ""
        for placement in placements:
            box = boxes.get(placement["box"], {})
            desc = " + ".join(f"{MONS.get(t, (t, '', ''))[0]} × {n}"
                              for t, n in box_counts(box))
            chips += f'<span class="pill"><code>{placement["box"]}</code> {desc}</span>'
        cards.append(
            f'<div class="room card">'
            f'<div class="rhead"><h3>{html.escape(title)}</h3>'
            f'<span class="rtag">{room_total} 只 · {len(placements)} 盒</span></div>'
            f'<div class="shot">{"".join(svg)}</div>'
            f'<div class="chips">{chips or "<span class=dim>本间无手摆怪</span>"}</div>'
            f'<p class="cap">{note}</p>'
            f'</div>'
        )
    return cards, grand_total


def build_floor_98(snapshot: dict, boxes: dict[str, dict]) -> tuple[str, str, str]:
    floor = snapshot["floor_98"]
    rooms = floor["runtime_rooms"]
    xs, zs = [], []
    for room in rooms:
        cx, cz = room["world_center"]
        w, d = room["size"]
        xs += [cx - w / 2, cx + w / 2]
        zs += [cz - d / 2, cz + d / 2]
    # 13 px/m：门厅 15 m 宽 = 195 px，够放两行中文；走廊 5 m = 65 px 仍然不够，
    # 走 callout 引线出去（见 callout 的注释）。
    frame = Frame(xs, zs, scale=13.0, pad=40)

    svg: list[str] = []
    svg.append(f'<svg viewBox="0 0 {frame.width:.0f} {frame.height + 40:.0f}" width="100%" '
               f'xmlns="http://www.w3.org/2000/svg" role="img" '
               f'font-family="system-ui, -apple-system, Segoe UI, PingFang SC, Microsoft YaHei, sans-serif">')
    svg.append("<title>98F 主人的办公室 平面与刷怪</title>")
    svg.append("<desc>区块00 四房墙贴墙平面，含主路门位、手摆刷怪盒、剧情触发点与 99F 楼梯口。</desc>")

    # 房间
    for room in rooms:
        cx, cz = room["world_center"]
        w, d = room["size"]
        is_safe = room["room_type"] in ("STAIR_LOBBY", "SAFE_ROOM")
        fill = "#EAF3DE" if is_safe else "#E6F1FB"
        stroke = "#639922" if is_safe else "#378ADD"
        svg.append(rect(frame, cx, cz, w, d, fill=fill, stroke=stroke, stroke_width="1.6"))
        AUDIT.add_room(ROOM_LABEL.get(room["room_id"], room["room_id"]),
                       frame.px(cx - w / 2), frame.py(cz - d / 2),
                       w * frame.scale, d * frame.scale)

    # 主路门位（共享墙）
    svg.append(door_mark(frame, "x", 20.0, 2.5))
    svg.append(door_mark(frame, "x", 15.0, 2.5))
    svg.append(door_mark(frame, "x", -25.0, 2.5))
    # 门厅东墙 = 99F 楼梯下端，只留门洞不挂门扇
    svg.append(door_mark(frame, "x", 35.0, 2.5))

    # 业主 2026-12-02 指定拆掉的墙：x=20 上 z∈[5,10]
    svg.append(f'<line x1="{frame.px(20):.1f}" y1="{frame.py(5):.1f}" '
               f'x2="{frame.px(20):.1f}" y2="{frame.py(10):.1f}" stroke="#ffffff" stroke-width="6"/>')
    svg.append(f'<line x1="{frame.px(20):.1f}" y1="{frame.py(5):.1f}" '
               f'x2="{frame.px(20):.1f}" y2="{frame.py(10):.1f}" stroke="#94a3b8" stroke-width="1" stroke-dasharray="2 4"/>')

    # 房间标签：编号 + 名 + 尺寸进房内，剧情细节不塞（放图例表）。
    labels = {
        "floor_01_entry": ("① 门厅", "15 × 15 m"),
        "floor_01_hub": ("② 走廊", "5 × 20 m"),
        "floor_01_main_02": ("③ 会议室", "40 × 15 m"),
        "floor_01_exit": ("④ 办公室", "15 × 20 m"),
    }
    for room in rooms:
        cx, cz = room["world_center"]
        w, d = room["size"]
        name, size = labels.get(room["room_id"], (room["room_id"], f"{w:g} × {d:g} m"))
        is_safe = room["room_type"] in ("STAIR_LOBBY", "SAFE_ROOM")
        color = "#27500A" if is_safe else "#0C447C"
        lines = [(name, 12.0, color, 700), (size, 9.0, "#64748b", 400)]
        # 判定用「房间净宽 - 8 px 边距」对比最宽一行文字的估算宽度；
        # 窄于 8 m 的房间一律外置 —— 走廊实测 5 m 时虽然勉强塞得下，
        # 但文字会贴到左右边框，读起来像溢出。
        widest = max(sum(1.1 if ord(ch) > 127 else 0.6 for ch in value) * size_px
                     for value, size_px, _, _ in lines)
        if w >= 8.0 and w * frame.scale - 14.0 >= widest:
            svg.append(room_text_block(frame, cx, cz, w, d, lines, AUDIT, name))
        else:
            svg.append(callout(frame, cx, cz, w, d, lines, "below", AUDIT, name))

    # 刷怪盒
    for room in floor["plan_rooms"]:
        for placement in room.get("spawn_placements", []) or []:
            box = boxes.get(placement["box"])
            if box is None:
                continue
            cx = room["position"][0] + placement["center_m"][0]
            cz = room["position"][1] + placement["center_m"][1]
            svg.append(spawn_badge(frame, cx, cz, box_counts(box), box_radius(box),
                                   AUDIT, placement["box"]))

    # 方位
    svg.append(f'<text x="{frame.px(frame.min_x):.1f}" y="{frame.height + 22:.0f}" '
               f'font-size="10" fill="#94a3b8">← 西（往 97F，当前不通）</text>')
    svg.append(f'<text x="{frame.px(frame.max_x):.1f}" y="{frame.height + 22:.0f}" text-anchor="end" '
               f'font-size="10" fill="#94a3b8">东（99F 基地来向）→</text>')
    svg.append(f'<text x="{frame.width / 2:.0f}" y="{frame.height + 22:.0f}" text-anchor="middle" '
               f'font-size="10" fill="#94a3b8">图上向下 = 南（世界 +z）</text>')
    svg.append("</svg>")
    svg_markup = "".join(svg)

    # 编成表
    rows: list[str] = []
    total_all = 0
    for room in floor["plan_rooms"]:
        placements = room.get("spawn_placements", []) or []
        if not placements:
            continue
        room_total = 0
        cells: list[str] = []
        for placement in placements:
            box = boxes.get(placement["box"], {})
            counts = box_counts(box)
            room_total += sum(n for _, n in counts)
            desc = " + ".join(
                f"{MONS.get(t, (t, '', ''))[0]} × {n}" for t, n in counts
            )
            cx = room["position"][0] + placement["center_m"][0]
            cz = room["position"][1] + placement["center_m"][1]
            cells.append(
                f'<span class="pill"><code>{placement["box"]}</code> {desc} '
                f'<span class="dim">@ ({cx:g}, {cz:g})</span></span>'
            )
        total_all += room_total
        rows.append(
            f'<tr><td>{ROOM_LABEL.get(room["id"], room["key"])}</td>'
            f'<td><code>{room["key"]}</code></td>'
            f'<td class="num">{room_total}</td>'
            f'<td>{"".join(cells)}</td></tr>'
        )
    table = (
        "<table><thead><tr><th>房间</th><th>运行时 key</th><th class='num'>合计</th>"
        "<th>盒子与编成（世界坐标 x, z）</th></tr></thead><tbody>"
        + "".join(rows)
        + f"</tbody></table><p class='cap'>98F 合计 <b>{total_all}</b> 只："
          "三只背对门的僵尸 + 壁画下 1 台伪装电视是剧情编成（盒子上带 "
          "<code>crt_start_powered: false</code>，出生即关机形态），其余为房间清怪编成。</p>"
    )
    return svg_markup, table, str(total_all)


# ---------------------------------------------------------------------------
# 97F
# ---------------------------------------------------------------------------

def build_floor_97(snapshot: dict, boxes: dict[str, dict]) -> tuple[str, str, str]:
    """97F：手作附楼的四区域平面 + 布怪设计。

    ⚠️ 这里**不用** `FloorPlanGenerator`。97F 是手作 annex
    （`env_tower_f97_cable_annex_root_top3d.tscn`），四个区域写在场景的
    `Footprints/*` 上；生成器那套随机拓扑（16 房 / 绕圈 / 4 条支路）跟这层无关。
    2026-12-07 上一轮按生成器做过一版，全是错的，已作废（快照里留作对照）。
    """
    floor = snapshot["floor_97"]
    zones = {z["name"]: z for z in floor["zones"]}

    xs, zs = [], []
    for zone in floor["zones"]:
        cx, cz = zone["world_center"]
        w, d = zone["size"]
        xs += [cx - w / 2, cx + w / 2]
        zs += [cz - d / 2, cz + d / 2]
    frame = Frame(xs, zs, scale=11.0, pad=52)

    svg: list[str] = []
    svg.append(f'<svg viewBox="0 0 {frame.width:.0f} {frame.height + 46:.0f}" width="100%" '
               f'xmlns="http://www.w3.org/2000/svg" role="img" '
               f'font-family="system-ui, -apple-system, Segoe UI, PingFang SC, Microsoft YaHei, sans-serif">')
    svg.append("<title>97F 手作附楼：四区域与布怪设计</title>")
    svg.append("<desc>楼梯间、走廊、西办公室、东办公室的实测位置与尺寸，叠加按只数布置的怪物。</desc>")

    zone_style = {
        "Vestibule": ("#EAF3DE", "#639922", "楼梯间"),
        "Corridor": ("#E6F1FB", "#378ADD", "走廊"),
        "OfficeWest": ("#F3EEFB", "#7F77DD", "西办公室（左）"),
        "OfficeEast": ("#FDF2E9", "#C2410C", "东办公室（右）"),
    }
    links = [
        (zones["Vestibule"], zones["Corridor"], "north"),
        (zones["Corridor"], zones["OfficeWest"], "west"),
        (zones["Corridor"], zones["OfficeEast"], "east"),
    ]
    for zone in floor["zones"]:
        name = zone["name"]
        cx, cz = zone["world_center"]
        w, d = zone["size"]
        fill, stroke, label = zone_style.get(name, ("#F1F5F9", "#64748b", name))
        svg.append(rect(frame, cx, cz, w, d, fill=fill, stroke=stroke, stroke_width="1.6"))
        AUDIT.add_room(name, frame.px(cx - w / 2), frame.py(cz - d / 2),
                       w * frame.scale, d * frame.scale)
        lines = [
            (label, 12.0, stroke, 700),
            (f"{w:g} × {d:g} m", 9.0, "#64748b", 400),
        ]
        widest = max(text_width_est(v, s) for v, s, _, _ in lines)
        if w * frame.scale - 16.0 >= widest and d * frame.scale > 40:
            svg.append(room_text_block(frame, cx, cz, w, d, lines, AUDIT, label))
        else:
            # 窄房间（走廊 5 m = 55 px）先试着只留名字；仍放不下再挪到外侧。
            narrow = [lines[0]]
            narrow_w = text_width_est(lines[0][0], lines[0][1])
            if w * frame.scale - 16.0 >= narrow_w:
                svg.append(room_text_block(frame, cx, cz, w, d, narrow, AUDIT, label))
            else:
                svg.append(callout(frame, cx, cz, w, d, lines, "above", AUDIT, label))

    # 连通关系：楼梯间 ↔ 走廊 ↔ 两侧办公室。
    # 只在**共墙**上开一道口（短竖线），不画横穿房间的引线 ——
    # 早先版本画的是 9 px 白线压黑虚线，压在浅色房间上读起来像两个小图标。
    for a, b, side in links:
        ax, az = a["world_center"]
        bx, bz = b["world_center"]
        if side == "north":
            x = ax
            z = (az - a["size"][1] / 2 + bz + b["size"][1] / 2) / 2
        else:
            # 门必须落在**共墙**上：从走廊中心朝 b 那边推半间宽度。
            # 早先写成 (a右缘 + b左缘)/2 —— 两侧房间本来就是墙贴墙（边重合），
            # 那个平均式在西侧会算成「走廊中心再往西 7.5 m」，门画到了房间里。
            sign = -1.0 if bx < ax else 1.0
            x = ax + sign * a["size"][0] / 2
            z = (max(az - a["size"][1] / 2, bz - b["size"][1] / 2)
                 + min(az + a["size"][1] / 2, bz + b["size"][1] / 2)) / 2
        px, py = frame.px(x), frame.py(z)
        # 门洞：把墙擦掉 10 px，再叠一段很短的深色说明「这里能过」。
        if side == "north":
            svg.append(f'<rect x="{px - 5:.1f}" y="{py - 5:.1f}" width="10" height="10" '
                       f'rx="1.5" fill="#ffffff" stroke="#334155" stroke-width="1.2"/>')
        else:
            svg.append(f'<rect x="{px - 5:.1f}" y="{py - 5:.1f}" width="10" height="10" '
                       f'rx="1.5" fill="#ffffff" stroke="#334155" stroke-width="1.2"/>')

    # 布怪（设计值）。坐标是**世界平面**，落点按区域形状排开。
    for monster in F97_SPAWNS:
        _, color, _ = MONS.get(monster["type"], ("?", "#64748b", ""))
        px, py = frame.px(monster["x"]), frame.py(monster["z"])
        radius = 5.0 if monster["type"] == "crt_shooter" else 4.2
        svg.append(
            f'<circle cx="{px:.1f}" cy="{py:.1f}" r="{radius:.1f}" fill="{color}" '
            f'fill-opacity="0.85" stroke="#ffffff" stroke-width="0.9"/>'
        )

    # 宝箱：只画图标不写字 —— 它是 10×8 px 的小方块，任何文字标签
    # 都会压住房间名（实测「东办公室（右）」被压掉一角）。图例里说明。
    for chest in F97_CHESTS:
        px, py = frame.px(chest[0]), frame.py(chest[1])
        svg.append(
            f'<rect x="{px - 5:.1f}" y="{py - 4:.1f}" width="10" height="8" rx="1.5" '
            f'fill="#A16207" stroke="#ffffff" stroke-width="0.9"/>'
        )

    # 门位：Landing 开在楼梯间西墙、Terminus 开在走廊北端。
    # 两个门的标签都必须放到房间**外面**：门就压在墙上，标签放房里必然压住房间名。
    door_targets = {
        "Landing": zones.get("Vestibule"),
        "Terminus": zones.get("Corridor"),
    }
    for door in floor.get("doors", []):
        px, py = frame.px(door["world"][0]), frame.py(door["world"][1])
        svg.append(
            f'<rect x="{px - 5:.1f}" y="{py - 5:.1f}" width="10" height="10" rx="2" '
            f'fill="#ffffff" stroke="#0f172a" stroke-width="2"/>'
        )
        label = "井道来向" if door["name"] == "Landing" else "尽头门"
        target = door_targets.get(door["name"])
        if target is None:
            continue
        tcx, tcz = target["world_center"]
        tw, td = target["size"]
        place = "left" if door["name"] == "Landing" else "above"
        svg.append(callout(frame, tcx, tcz, tw, td,
                           [(label, 10.0, "#0f172a", 700)], place, AUDIT, label))

    svg.append(f'<text x="{frame.px(frame.min_x):.1f}" y="{frame.height + 24:.0f}" '
               f'font-size="10" fill="#94a3b8">← 西</text>')
    svg.append(f'<text x="{frame.px(frame.max_x):.1f}" y="{frame.height + 24:.0f}" text-anchor="end" '
               f'font-size="10" fill="#94a3b8">东 →</text>')
    svg.append(f'<text x="{frame.width / 2:.0f}" y="{frame.height + 24:.0f}" text-anchor="middle" '
               f'font-size="10" fill="#94a3b8">图上向下 = 南（世界 +z）；玩家从下方井道上来，往上方推进</text>')
    svg.append("</svg>")
    svg_markup = "".join(svg)

    # 编成表
    groups: dict[str, list[dict]] = {}
    for monster in F97_SPAWNS:
        groups.setdefault(monster["zone"], []).append(monster)
    rows: list[str] = []
    total = 0
    for zone in floor["zones"]:
        name = zone["name"]
        items = groups.get(name, [])
        w, d = zone["size"]
        tally: dict[str, int] = {}
        for item in items:
            tally[item["type"]] = tally.get(item["type"], 0) + 1
        count = sum(tally.values())
        total += count
        desc = " + ".join(f"{MONS.get(t, (t, '', ''))[0]} × {n}" for t, n in tally.items()) or "—"
        chest = " + 普通宝箱" if any(
            zone["world_center"][0] - w / 2 <= c[0] <= zone["world_center"][0] + w / 2
            and zone["world_center"][1] - d / 2 <= c[1] <= zone["world_center"][1] + d / 2
            for c in F97_CHESTS
        ) else ""
        rows.append(
            f'<tr><td>{zone_style.get(name, ("", "", name))[2]}</td>'
            f'<td><code>{name}</code></td>'
            f'<td class="num">{w:g} × {d:g}</td>'
            f'<td class="num">{count}</td>'
            f'<td>{html.escape(desc)}{chest}</td></tr>'
        )
    table = (
        "<table><thead><tr><th>区域</th><th>场景节点</th><th class='num'>尺寸 (m)</th>"
        "<th class='num'>只数</th><th>编成</th></tr></thead><tbody>"
        + "".join(rows)
        + f"</tbody></table><p class='cap'>合计 <b>{total}</b> 只 + 1 个普通宝箱。"
          "坐标是设计值（按区域形状排开），尚未写进运行数据 —— 97F 现在没有塔楼房间记录。</p>"
    )
    return svg_markup, table, str(total)


def build_hall_detail(snapshot: dict, boxes: dict[str, dict]) -> str:
    """走廊局部放大（5 × 40 m）：看清 18 只小僵尸是怎么塞进去的。"""
    floor = snapshot["floor_97"]
    corridor = None
    for zone in floor["zones"]:
        if zone["name"] == "Corridor":
            corridor = zone
            break
    if corridor is None:
        return ""
    cx, cz = corridor["world_center"]
    w, d = corridor["size"]
    frame = Frame([cx - w / 2, cx + w / 2], [cz - d / 2, cz + d / 2], scale=16.0, pad=54)

    svg: list[str] = []
    svg.append(f'<svg viewBox="0 0 {frame.width:.0f} {frame.height + 40:.0f}" width="100%" '
               f'xmlns="http://www.w3.org/2000/svg" role="img" '
               f'font-family="system-ui, -apple-system, Segoe UI, PingFang SC, Microsoft YaHei, sans-serif">')
    svg.append("<title>97F 走廊局部：18 小僵尸 + 2 黄眼射手</title>")
    svg.append("<desc>5 × 40 米走廊内按只数铺开的怪物分布。</desc>")
    svg.append(rect(frame, cx, cz, w, d, fill="#E6F1FB", stroke="#378ADD", stroke_width="1.6"))

    # 每 5 m 一条横向参考线，读间距用
    span = d
    step = 5.0
    tick = cz - d / 2
    while tick <= cz + d / 2 + 0.01:
        svg.append(
            f'<line x1="{frame.px(cx - w / 2):.1f}" y1="{frame.py(tick):.1f}" '
            f'x2="{frame.px(cx + w / 2):.1f}" y2="{frame.py(tick):.1f}" '
            f'stroke="#cfe0f5" stroke-width="0.7"/>'
        )
        tick += step

    for monster in F97_SPAWNS:
        if monster["zone"] != "Corridor":
            continue
        _, color, _ = MONS.get(monster["type"], ("?", "#64748b", ""))
        px, py = frame.px(monster["x"]), frame.py(monster["z"])
        radius = 9.0 if monster["type"] == "crt_shooter" else 7.5
        svg.append(
            f'<circle cx="{px:.1f}" cy="{py:.1f}" r="{radius:.1f}" fill="{color}" '
            f'fill-opacity="0.88" stroke="#ffffff" stroke-width="1.1"/>'
        )
        if monster["type"] == "crt_shooter":
            svg.append(
                f'<text x="{px:.1f}" y="{py:.1f}" font-size="8" font-weight="700" '
                f'text-anchor="middle" dominant-baseline="central" fill="#ffffff">黄</text>'
            )

    svg.append(f'<text x="{frame.px(cx):.1f}" y="{frame.py(cz + d / 2) + 16:.1f}" '
               f'font-size="10" font-weight="600" text-anchor="middle" fill="#0c447c">'
               f'↑ 从楼梯间进来（z = {cz + d / 2:g}）</text>')
    svg.append(f'<text x="{frame.px(cx):.1f}" y="{frame.py(cz - d / 2) - 8:.1f}" '
               f'font-size="10" font-weight="600" text-anchor="middle" fill="#0c447c">'
               f'尽头门（z = {cz - d / 2:g}）</text>')
    svg.append(f'<text x="{frame.width / 2:.0f}" y="{frame.height + 14:.0f}" text-anchor="middle" '
               f'font-size="9" fill="#64748b">{w:g} × {d:g} m · 每 5 m 一条参考线 · '
               f'前段 18 只小僵尸两列错开，中段 2 只黄眼射手在后压枪</text>')
    svg.append("</svg>")
    return "".join(svg)


# ---------------------------------------------------------------------------
# 97F 布怪设计（业主 2026-12-07 口述）
#   「长廊里头前面布置 18 只小僵尸、2 只小黄，看起来很拥堵；左右两边的门内的房间，
#     左侧 2 只胖子 + 1 只强化小僵尸；右侧 12 只炸弹果；右侧房间内部一个普通宝箱。」
#
# 走廊实为 5 × 40 m（南北向），玩家从南端（楼梯间）进来、往北推。
# 「前面」= 入口侧，所以 18 只压在南段，黄眼射手在中段靠后远程压制。
# 左右按玩家推进方向的左右手：朝北走时左手 = 西 = OfficeWest（胖子），右手 = 东 = OfficeEast（炸弹果）。
# ---------------------------------------------------------------------------
def _f97_spawns() -> list[dict]:
    out: list[dict] = []
    corridor = None
    west = None
    east = None
    snap = json.loads((ROOT / "docs/v0.1/design/refs/tower98_97/layout_snapshot.json")
                      .read_text(encoding="utf-8"))
    for zone in snap["floor_97"]["zones"]:
        if zone["name"] == "Corridor":
            corridor = zone
        elif zone["name"] == "OfficeWest":
            west = zone
        elif zone["name"] == "OfficeEast":
            east = zone

    if corridor:
        cx, cz = corridor["world_center"]
        w, d = corridor["size"]
        south = cz + d / 2          # 楼梯间侧
        # 18 只 = 9 排 × 2 列，前段（南段）排距 2.1 m，读作一堵肉墙
        rows, cols = 9, 2
        spacing = 2.1
        for row in range(rows):
            z = south - 2.2 - row * spacing
            for col in range(cols):
                x = cx + (-1.25 if col == 0 else 1.25)
                out.append({"zone": "Corridor", "type": "melee_chaser", "x": x, "z": z})
        # 2 只黄眼射手：中段偏后，靠东墙，站在肉墙后面打
        for z in (cz - 6.0, cz - 10.0):
            out.append({"zone": "Corridor", "type": "crt_shooter", "x": cx + 1.35, "z": z})

    if west:
        cx, cz = west["world_center"]
        out.append({"zone": "OfficeWest", "type": "fat_zombie03", "x": cx - 2.0, "z": cz + 1.5})
        out.append({"zone": "OfficeWest", "type": "fat_zombie03", "x": cx + 1.5, "z": cz - 2.0})
        out.append({"zone": "OfficeWest", "type": "melee_chaser_strong", "x": cx - 0.5, "z": cz + 4.0})

    if east:
        cx, cz = east["world_center"]
        # 12 只炸弹果围一圈，中心留空 —— 玩家进去被围，不是被推着走
        radius = 4.6
        for index in range(12):
            angle = 6.283185307 * index / 12.0
            out.append({
                "zone": "OfficeEast", "type": "exploder",
                "x": cx + radius * math.cos(angle),
                "z": cz + radius * math.sin(angle),
            })
    return out


def _f97_chests() -> list[tuple[float, float]]:
    snap = json.loads((ROOT / "docs/v0.1/design/refs/tower98_97/layout_snapshot.json")
                      .read_text(encoding="utf-8"))
    for zone in snap["floor_97"]["zones"]:
        if zone["name"] == "OfficeEast":
            cx, cz = zone["world_center"]
            # 房间深处（北端），炸弹果圈外
            return [(cx, cz - 5.5)]
    return []


F97_SPAWNS = _f97_spawns()
F97_CHESTS = _f97_chests()


CSS = """
:root{--ink:#0f172a;--dim:#475569;--muted:#64748b;--line:#e2e8f0;--bg:#f7f9fc;--card:#ffffff}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);
 font-family:system-ui,-apple-system,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif;
 font-size:14px;line-height:1.7}
.wrap{max-width:1180px;margin:0 auto;padding:32px 24px 80px}
h1{font-size:22px;font-weight:600;margin:0 0 6px}
h2{font-size:17px;font-weight:600;margin:40px 0 12px;padding-bottom:8px;border-bottom:1px solid var(--line)}
p{margin:0 0 10px}
.lede{color:var(--dim);margin:0 0 18px}
.meta{display:flex;flex-wrap:wrap;gap:8px 20px;color:var(--muted);font-size:12px;
 padding:12px 16px;background:var(--card);border:1px solid var(--line);border-radius:10px;margin-bottom:8px}
.meta b{color:var(--dim);font-weight:500}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px;margin:0 0 16px}
.cap{font-size:12px;color:var(--muted);margin:8px 0 0}
table{border-collapse:collapse;width:100%;font-size:13px;background:var(--card);
 border:1px solid var(--line);border-radius:10px;overflow:hidden}
th,td{padding:8px 10px;text-align:left;border-bottom:1px solid var(--line);vertical-align:top}
th{background:#f1f5f9;font-weight:600;font-size:12px;color:var(--dim)}
tr:last-child td{border-bottom:0}
td.num,th.num{text-align:right;font-variant-numeric:tabular-nums}
code{font-family:ui-monospace,Consolas,monospace;font-size:12px;background:#f1f5f9;
 padding:1px 5px;border-radius:4px}
.pill{display:inline-block;margin:1px 4px 1px 0;font-size:12px}
.dim{color:var(--muted);font-size:11px}
.warn{background:#FEF2F2;border:1px solid #F09595;border-radius:10px;padding:12px 16px;font-size:13px;margin:0 0 16px}
.warn b{color:#991B1B}
.note{background:#FAEEDA;border:1px solid #EF9F27;border-radius:10px;padding:12px 16px;font-size:13px;margin:0 0 16px}
.note b{color:#633806}
.legend{display:flex;flex-wrap:wrap;gap:6px 18px;font-size:12px;color:var(--dim);margin:10px 0 0}
.legend i{display:inline-block;width:10px;height:10px;border-radius:50%;margin-right:5px;vertical-align:-1px}
.foot{margin-top:48px;padding-top:16px;border-top:1px solid var(--line);color:var(--muted);font-size:12px}
.room{margin:0 0 26px}
.rhead{display:flex;align-items:baseline;gap:12px;margin:0 0 10px}
.rhead h3{font-size:16px;font-weight:600;margin:0}
.rtag{font-size:11.5px;color:var(--muted);border:1px solid var(--line);border-radius:99px;padding:2px 9px}
.shot{line-height:0;border:1px solid var(--line);border-radius:8px;overflow:hidden;background:#eef2f7}
.chips{margin:10px 0 0;display:flex;flex-wrap:wrap;gap:4px 8px}
.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(420px,1fr));gap:22px}
"""


def main() -> None:
    global AUDIT
    snapshot = json.loads(SNAPSHOT.read_text(encoding="utf-8"))
    boxes = load_boxes()
    photos = load_photo_manifest()

    # 98F 俯拍标注：徽标之间互相压住也要报，所以单独一轮审计。
    AUDIT = LayoutAudit()
    photo_cards, photo_total = build_floor_98_photos(snapshot, boxes, photos)
    photo_badges = len(AUDIT.badges)
    photo_issues = AUDIT.problems()

    AUDIT = LayoutAudit()
    svg98, table98, total98 = build_floor_98(snapshot, boxes)
    audit98_issues = AUDIT.problems()

    AUDIT = LayoutAudit()
    svg97, table97, total97 = build_floor_97(snapshot, boxes)
    svg_hall = build_hall_detail(snapshot, boxes)
    audit97_issues = AUDIT.problems()

    legend = "".join(
        f'<span><i style="background:{color}"></i>{name}（{note}）</span>'
        for name, color, note in MONS.values()
    )
    cards_html = "".join(photo_cards) if photo_cards else (
        '<div class="note"><b>还没有俯拍图。</b>先跑一次 '
        '<code>godot --path . --resolution 1400x1400 res://tools/capture_floor98_topdown.tscn</code>，'
        '再重跑本脚本。这一节不会退化成手绘方块 —— 示意图和真截图混在一起会让人误判。</div>'
    )

    page = f"""<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>塔楼 98F–97F 平面与刷怪示意</title>
<style>{CSS}</style></head><body><div class="wrap">

<h1>塔楼 98F–97F 平面与刷怪示意</h1>
<p class="lede">98F 用<b>游戏内真实美术的正交俯拍图</b>打底，标注按米叠上去 —— 和远征01 那份刷怪图鉴同一种做法。
97F 目前打不开，只给拓扑示意。图上<b>圆圈里的数字是该盒子一次出怪的总只数</b>。</p>

<div class="meta">
<span><b>种子</b> {snapshot['seed']} <span class="dim">（换种子 97F 拓扑会变，98F 不变）</span></span>
<span><b>98F</b> 区块00 主人的办公室 · 4 房墙贴墙 · 手摆 {total98} 只</span>
<span><b>97F</b> 生成器 16 房 · 主路 12 段 · 手摆 {total97} 只 <span class="dim">（当前不开放）</span></span>
<span><b>层高</b> 12 m</span>
<span><b>平面约定</b> 图上向下 = 南 = 世界 +z</span>
</div>
<div class="legend">{legend}</div>

<h2>1. 98F 逐房俯拍（真实美术）</h2>
<p class="lede">每张底图都是游戏里那间房的实际模型，正交相机从正上方拍下。蓝框是房间边界，
圆圈是刷怪盒（一次出几只写在圈里）。顶板在拍摄时被隐藏，否则俯视只看得到天花板。</p>
{cards_html}

<h2>2. 98F 总平面</h2>
<p class="lede">玩家从东侧 99F 楼梯下到<b>门厅</b>，一路向西。四间房墙贴墙共墙，
门开在共墙上的 <code>z = 2.5</code>。门厅与走廊之间 z∈[5,10] 那段墙已按你 12-02 的要求拆掉，
图上画成虚线。</p>
<div class="card">{svg98}
<p class="cap">编号 ①—④ 是<b>玩家行进顺序</b>。房表与摆位源用的是建筑口径（西→东第 4 间 = 门厅），
所以「第四间房间」= 图上的 ① 门厅，不是 ④。</p>
</div>

<h2>3. 98F 编成明细</h2>
{table98}

<div class="note"><b>98F 的三个剧情点：</b>东门（99F 楼梯口，只留门洞不挂门扇）、
门厅壁画 <code>constructivist_mural_014</code> 正下方的伪装电视、门厅西侧背对门的三只小僵尸。
办公室北墙有裂缝 <code>wall_fractured_000</code>（世界 −30, −5），三只僵尸从裂缝走出来的那一段在办公室。</div>

<h2>4. 97F 怎么下去（实测：这条路是通的）</h2>
<div class="note" style="background:#F0FDF4;border-color:#4ADE80">
<p><b>先纠正上一轮的错误结论。</b> 上一版这里写「97F 打不到」—— 那是错的。
判据只看了<code>_room_by_id</code> 里的 4 个塔楼房间，发现办公室西墙没有门就下了结论，
<b>漏掉了北向井道这条独立手作通道</b>。</p>
<p style="margin-bottom:0">实测（<code>verify_floor97_access</code>，25 项全绿）：
爸爸办公室北墙裂口 → 西向 20 m 走廊 → 井道下落 11.9 m → <b>97F 附楼</b>，
落点世界 <code>(−52.5, −35.9, −8.5)</code>，与 97F 层高 <code>−36</code> 只差 0.1 m；
走廊地面有碰撞、可以站人。</p>
</div>
<div class="meta">
<span><b>井道节点</b> <code>Blocks/Stairs/OfficeNorthPassage</code></span>
<span><b>97F 附楼</b> <code>.../Floor97</code> · <code>ENV-TOWER-F97-CABLE-ANNEX</code></span>
<span><b>与 <code>DEEPEST_PLANNED_FLOOR</code> 无关</b> <span class="dim">那个常量只管塔楼程序化房间生不生成</span></span>
</div>

<h2>5. 97F 真实布局：四个手作区域</h2>
<p class="lede">97F <b>不是</b>生成器随机的塔楼层 —— 它是手作 annex，四个区域写在场景
<code>Footprints/*</code> 上。玩家从楼梯间（下方）进来，沿走廊往北推，
走廊<b>左右各一间</b>：左手西办公室、右手东办公室。方向和你说的完全一致。</p>
<div class="card">{svg97}
<p class="cap">尺寸全部读自场景元数据 <code>size_xz_m</code>，不是估的。
走廊 5 × 40 m 是这一层的主战场；两侧 15 × 15 m 的房间各开一门通走廊。</p>
</div>
<div class="legend">{legend}</div>

<h3 style="font-size:14px;font-weight:600;margin:22px 0 8px">5.1 走廊局部放大（5 × 40 m）</h3>
<p class="lede">18 只小僵尸压在<b>入口侧前段</b>，两列错开、排距 2.1 m —— 走进门就是一面肉墙。
2 只黄眼射手放在中段靠东墙，站在肉墙后面点射；你得先顶住肉墙才能摸到它们。</p>
<div class="card">{svg_hall}</div>

<h2>6. 97F 编成明细（设计值）</h2>
{table97}

<h2>7. 还差什么：97F 没有房间记录</h2>
<div class="warn">
<p><b>路能走，但这一层现在没有内容层。</b> 实测：<code>_room_floor_index</code> 里 97F 房间数 = <b>0</b>，
<code>_floor_stages</code> 只有 <code>[0, 1, 2]</code>（100F / 99F / 98F），97F 内怪物数 = <b>0</b>。</p>
<p style="margin-bottom:0">后果：没有房间进入检测、没有清房锁门、没有 HUD 房名，
刷怪盒（<code>spawn_placements</code>）这套也挂不上 —— 它是房间驱动的。
所以上面那张图是<b>布怪设计</b>，还没有写进运行数据。</p>
</div>
<div class="note">
<p><b>要落地，必须先把 97F 变成「有房间的楼层」。</b> 我核过三条约束：</p>
<ul style="margin:6px 0 0;padding-left:20px">
<li><code>DEEPEST_PLANNED_FLOOR = 98</code> 不能简单改回 97 —— 那会让 98F 长出「西墙向下」的常规楼梯门，
跟你说的「走北破口」这条唯一通路冲突。</li>
<li>97F 的塔楼 stage 若建起来，会在 y = −36 铺楼板；而附楼地板在 −35.9，
<b>塔楼楼板会盖住附楼地板 0.2 m</b>。得照 98F 的做法用 <code>support_keep_out_rects</code> 把四个区域挖开。</li>
<li>房间壳不能再建一套 —— 附楼已经有 30 / 27 / 27 个网格和 35 / 18 / 18 个碰撞体。
房间应该只登记「逻辑边界」，不建壳。</li>
</ul>
<p style="margin:8px 0 0">按项目约定（<code>AGENTS.md</code>：没有完整契约时先补设计），
这一步我先出设计、不盲改核心常量。你点头我就按上面三条动手。</p>
</div>

<div class="foot">
来源：<code>docs/v0.1/design/refs/tower98_97/layout_snapshot.json</code>（实测快照）·
<code>src/world3d/Block00MasterOfficeLayout3D.gd</code>（98F 摆位源翻译 + 北向井道布局）·
<code>src/world3d/OfficeNorthRoute3D.gd</code>（98–97 井道）·
<code>assets/.../f97_cable_route/env_tower_f97_cable_annex_root_top3d.tscn</code>（97F 手作附楼）·
<code>data/spawn_boxes/box_prologue_*.json</code>（98F 盒子编成）。<br>
由图集脚本 <code>scripts/build_tower98_97_atlas.py</code> 生成。不是可施工的几何源：
几何真源是 <code>block_00_master_office_layout.json</code> 与生成器。改数据后重跑一次即可更新。
</div>

</div></body></html>
"""

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(page, encoding="utf-8", newline="\n")
    print(f"WROTE={OUT}")
    print(f"98F total={total98} (俯拍卡合计 {photo_total}) 97F total={total97}")
    print(f"AUDIT 98F 俯拍: {photo_badges} 徽标 / {len(photo_issues)} 问题")
    for issue in photo_issues:
        print(f"  - 98F 俯拍 {issue}")
    print(f"AUDIT 98F 总平面: {len(audit98_issues)} 问题")
    for issue in audit98_issues:
        print(f"  - 98F {issue}")
    print(f"AUDIT 97F: {len(audit97_issues)} 问题")
    for issue in audit97_issues:
        print(f"  - 97F {issue}")
    issues_total = len(photo_issues) + len(audit98_issues) + len(audit97_issues)
    if issues_total:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
