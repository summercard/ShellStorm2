#!/usr/bin/env python3
"""自测：check_expedition_room_asset_status.py 必须真的会对「文档 × 账本」不一致报红。

覆盖设计页 §3.1.1 的 A / B / B2 / C 四类判据 + 一个对照组。
文档用真实设计页的临时副本改坏；账本只读、不动。
"""
import json
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CHECKER = ROOT / "scripts/check_expedition_room_asset_status.py"
DESIGN_MD = ROOT / "docs/v0.1/design/远征关卡01设计.md"


def run(mutated: str, manor: str) -> list[str]:
    with tempfile.TemporaryDirectory() as temp_dir:
        doc = Path(temp_dir) / "expedition01.md"
        doc.write_text(mutated, encoding="utf-8")
        manor_doc = Path(temp_dir) / "manor.md"
        manor_doc.write_text(manor, encoding="utf-8")
        result = subprocess.run(
            [sys.executable, str(CHECKER), "--doc", str(doc), "--manor-doc", str(manor_doc), "--json"],
            capture_output=True,
        )
        errors = json.loads(result.stdout)["failures"]
        assert result.returncode == int(bool(errors)), result.stderr
        return errors


orig = DESIGN_MD.read_text(encoding="utf-8")

manor = (DESIGN_MD.parent / "远征03复古公馆组件制作规范.md").read_text(encoding="utf-8")
assert not run(orig, manor), "原样设计页被误判为不一致"


def expect_error(code, doc, manor_doc=manor):
    assert doc != orig or manor_doc != manor, "测试未改到真实表格"
    errors = run(doc, manor_doc)
    assert any(error.startswith(code + "｜") for error in errors), (code, errors)


# 按稳定 ID 定位，排版和房号调整后仍能验证两列的职责。
door = next(line for line in orig.splitlines() if line.startswith("|") and "`ENV-EXPEDITION-L01-DOOR-LEAF`" in line)
expect_error("A", orig.replace(door, door.replace("L01-DOOR-LEAF", "L01-NOT-EXIST")))
expect_error("C", orig.replace(door, ""))
for column, code in [(5, "B"), (6, "B2")]:
    cells = door.split("|")
    cells[column] = " 🟦 已登记·未导出 "
    expect_error(code, orig.replace(door, "|".join(cells)))

rug = next(line for line in manor.splitlines() if line.startswith("| ENV-EXP03-MANOR-RUG-LOUNGE |"))
expect_error("C03", orig, manor.replace(rug, ""))
expect_error("B03", orig, manor.replace(rug, rug.replace("v021", "v999")))
expect_error("B03", orig, manor.replace(rug, rug.replace("正式美术已接入", "待制作")))
print("EXPEDITION_ASSET_STATUS_CHECKER_OK: 原表通过，A/B/B2/C、远征03漏行、版本和状态错误均被捕获")
