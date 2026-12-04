# -*- coding: utf-8 -*-
"""把烘焙好的房间顶视图内嵌进刷怪图鉴网页（自包含单文件）。

为什么内嵌 base64：主人要的是「一个能双击打开、随手发出的网页」。
外链图片在目录搬动后会白图，预览面板里也常因相对路径解析失败而不显示。

体积控制（踩过的坑）：13 张 1100 px 原图直接内嵌 = 1.9 MB 单文件，
双击打开与预览面板都会明显卡顿。这里按**显示宽度**重采样：
网页里图最高显示约 700 px，取 760 px 上限 + q80，肉眼几乎无差，
单文件落到 700 KB 上下，秒开。

用法：python scripts/embed_exp01_atlas_images.py [--full]
  --full  用原尺寸图（导出印刷 / 需要放大看细节时）
"""

import base64
import io
import re
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PAGE = ROOT / "outputs/exp01_spawn_atlas.html"
SRC = ROOT / "outputs/exp01_topdown"
sys.stdout.reconfigure(encoding="utf-8")

KEYS = ["entry", "room_01", "room_02", "room_03", "room_04", "room_05", "room_06",
        "room_07", "room_08", "room_09", "room_10", "boss", "extraction"]

## 盒位摘要（bake 脚本从 floor_00.json 导出）。网页侧栏表与图上标注同源。
BOXES = SRC / "_boxes.json"
## 触发区摘要。侧栏「触发区」一栏读它 —— 图上画了什么、侧栏就写什么。
TRIGGERS = SRC / "_triggers.json"

## 网页里长边显示上限（px）。760 ≈ 实际显示宽 700 的 1.09 倍，放大也不糊。
MAX_SIDE = 760
QUALITY = 80


def shrink(path: Path) -> bytes:
    im = Image.open(path).convert("RGB")
    if max(im.size) > MAX_SIDE:
        k = MAX_SIDE / max(im.size)
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))),
                       Image.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, format="JPEG", quality=QUALITY, optimize=True, progressive=True)
    return buf.getvalue()


def main() -> None:
    full = "--full" in sys.argv
    html = io.open(PAGE, encoding="utf-8").read()
    lines = ["const IMG = {"]
    total = 0
    for key in KEYS:
        path = SRC / f"{key}_annot.jpg"
        if not path.exists():
            print(f"  ! 缺图 {path.name}")
            continue
        data = path.read_bytes() if full else shrink(path)
        total += len(data)
        lines.append('  %s: "data:image/jpeg;base64,%s",'
                     % (key, base64.b64encode(data).decode()))
    lines += ["};", "window.IMG = IMG;"]
    new_block = "\n".join(lines)

    if not re.search(r"const IMG = \{[\s\S]*?window\.IMG = IMG;", html):
        print("  ! 页面里找不到 IMG 占位块（应为 /*__IMAGES__*/ 或既有 const IMG → window.IMG）")
        return
    html = re.sub(r"const IMG = \{[\s\S]*?window\.IMG = IMG;", new_block, html, count=1)

    if BOXES.exists():
        box_json = BOXES.read_text(encoding="utf-8")
        box_block = "window.BOXES = " + box_json + ";"
        if re.search(r"window\.BOXES = \{[\s\S]*?\};", html):
            html = re.sub(r"window\.BOXES = \{[\s\S]*?\};", box_block, html, count=1)
        else:
            html = html.replace("window.IMG = IMG;", "window.IMG = IMG;\n" + box_block, 1)
    else:
        print("  ! 缺 _boxes.json（先跑 bake_exp01_spawn_overlay.py）")

    if TRIGGERS.exists():
        trig_block = "window.TRIGGERS = " + TRIGGERS.read_text(encoding="utf-8") + ";"
        if re.search(r"window\.TRIGGERS = \{[\s\S]*?\n\};", html):
            html = re.sub(r"window\.TRIGGERS = \{[\s\S]*?\n\};", trig_block, html, count=1)
        else:
            html = html.replace("window.IMG = IMG;", "window.IMG = IMG;\n" + trig_block, 1)
    else:
        print("  ! 缺 _triggers.json（先跑 bake_exp01_spawn_overlay.py）")

    io.open(PAGE, "w", encoding="utf-8").write(html)
    print(f"内嵌 {len(KEYS)} 张 / 图 {total // 1024} KB → 页面 {PAGE.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
