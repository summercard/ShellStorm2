# -*- coding: utf-8 -*-
"""删除页面里内联的 `boxes:[...]` 字段（盒位真源改为 window.BOXES）。

为什么要删：盒位原来在页面里手抄一份、在烘焙脚本里又有一份，
改数据只改一边就会出现「图上画了 5 个、侧栏表说 4 个」。
现在唯一来源是 floor_00.json → bake 导出 _boxes.json → embed 内联为 window.BOXES。

用法：python scripts/strip_inline_boxes.py
"""

import io
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PAGE = ROOT / "outputs/exp01_spawn_atlas.html"
sys.stdout.reconfigure(encoding="utf-8")


def strip_field(text: str, key: str) -> tuple[str, int]:
    """按括号深度删除 `key:[ ... ]` 字段（含尾随逗号），返回 (新文本, 删除数)。"""
    needle = key + ":["
    out, i, removed = [], 0, 0
    while True:
        j = text.find(needle, i)
        if j < 0:
            out.append(text[i:])
            break
        out.append(text[i:j])
        # 从 '[' 开始按深度找配对的 ']'
        depth, k = 0, j + len(needle) - 1
        in_str = None
        while k < len(text):
            ch = text[k]
            if in_str:
                if ch == "\\":
                    k += 2
                    continue
                if ch == in_str:
                    in_str = None
            elif ch in "'\"":
                in_str = ch
            elif ch == "[":
                depth += 1
            elif ch == "]":
                depth -= 1
                if depth == 0:
                    break
            k += 1
        k += 1
        # 吃掉后面的逗号与同一行的空白
        while k < len(text) and text[k] in " \t":
            k += 1
        if k < len(text) and text[k] == ",":
            k += 1
            if k < len(text) and text[k] == "\n":
                # 保留缩进后的换行
                k += 1
                while k < len(text) and text[k] in " \t":
                    k += 1
        i = k
        removed += 1
    return "".join(out), removed


def main() -> None:
    html = io.open(PAGE, encoding="utf-8").read()
    html, n = strip_field(html, "boxes")
    io.open(PAGE, "w", encoding="utf-8").write(html)
    print(f"删除内联 boxes 字段 {n} 处")


if __name__ == "__main__":
    main()
