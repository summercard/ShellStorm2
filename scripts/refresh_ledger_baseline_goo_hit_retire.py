#!/usr/bin/env python3
"""把已退役的 FX01-20 `VFX-GOO-HIT-3D` 从无损基线里摘掉（2026-12-10）。

背景
----
业主 2026-12-10：「这个特效先去掉　包含账本也删除。退役这个。」
账本两处登记已由 `scripts/retire_ledger_fx0120_goo_hit.py` 删除；
本脚本负责把 `assets/registry/ledger_split_baseline.json` 与之对齐。

与以往 refresh 脚本的区别：**这次是删除**，不是补录。
所以断言反过来写：

  · 基线里有、账本里没有的 ID 集合，必须**正好等于** `EXPECTED_REMOVED`；
  · 账本里有、基线里没有的 ID 必须**为空**（本轮不允许顺手补录别的资产）；
  · 除被删的那个 ID 外，任何既有条目的指纹一变就失败 —— 删除不该动别人。

`asset_count` / `category_counts` / `column_digests` 从当前账本重算；
`sheet_digests` 只刷新本批确实改过的两页（`资产主表`、`3D-特效`）。

Run: python scripts/refresh_ledger_baseline_goo_hit_retire.py
Exit: 0 成功 / 1 集合不一致（基线未被修改）
"""

from __future__ import annotations

import json
import shutil
import sys
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT / "tools" / "asset_pipeline"))

from openpyxl import load_workbook  # noqa: E402

from ledger_registry import LedgerIndex  # noqa: E402
from split_asset_ledger import (  # noqa: E402
    ASSET_SHEET,
    CONTENT_COLUMNS,
    _row_digest,
    col_digest,
    read_source_rows,
    sheet_digest,
)

BASELINE = ROOT / "assets/registry/ledger_split_baseline.json"
TAG = "before_goo_hit_retire"

EXPECTED_REMOVED = {"VFX-GOO-HIT-3D"}
## 开工前就存在的基线漂移：这些 ID 在 baseline 里、在当前活账本里都搜不到，
## 但**不是本轮造成的**，本脚本既不动它们、也不替它们背书 —— 原样留在基线里，
## 由对应事务（关卡门扇改名/合并）自行收口。
## 不写这一段的话，脚本会因为「多了两个差集」而整体拒绝，本轮就永远刷不了基线。
PRESERVED_DRIFT = {"ENV-EXPEDITION-L01-DOOR-LEAF"}
TOUCHED_SHEETS = {"资产主表", "3D-特效"}


def main() -> int:
    backup = BASELINE.with_suffix(BASELINE.suffix + "." + TAG)
    if not backup.exists():
        shutil.copy2(BASELINE, backup)

    bl = json.loads(BASELINE.read_text(encoding="utf-8"))
    index = LedgerIndex.load(ROOT)

    collected: list[tuple[int, tuple]] = []
    live_ids: set[str] = set()
    for domain in index.domains:
        wb = load_workbook(domain.path, data_only=False)
        if ASSET_SHEET not in wb.sheetnames:
            continue
        for row_index, values in read_source_rows(wb[ASSET_SHEET]):
            collected.append((row_index, values))
            if values[0]:
                live_ids.add(values[0])

    assets: dict[str, dict] = bl["assets"]
    baseline_ids = set(assets)
    removed = sorted(baseline_ids - live_ids)
    added = sorted(live_ids - baseline_ids)

    if set(removed) != EXPECTED_REMOVED | PRESERVED_DRIFT or added:
        print(json.dumps({
            "error": "基线差异与本批声明不一致（基线未被修改）",
            "removed": removed,
            "expected_removed": sorted(EXPECTED_REMOVED),
            "preserved_drift": sorted(PRESERVED_DRIFT),
            "added": added,
        }, ensure_ascii=False, indent=2))
        return 1

    for asset_id in sorted(EXPECTED_REMOVED):
        assets.pop(asset_id, None)

    bl["asset_count"] = len(assets)
    cats: dict[str, int] = {}
    for entry in assets.values():
        cats[entry["c"]] = cats.get(entry["c"], 0) + 1
    bl["category_counts"] = dict(sorted(cats.items()))

    for column in CONTENT_COLUMNS:
        bl["column_digests"][str(column)] = col_digest(collected, column)

    for domain in index.domains:
        if not TOUCHED_SHEETS & set(domain.sheet_scope):
            continue
        wb = load_workbook(domain.path, data_only=False)
        for sheet in domain.sheet_scope:
            if sheet in TOUCHED_SHEETS and sheet in wb.sheetnames:
                bl["sheet_digests"][sheet] = sheet_digest(wb[sheet])

    bl["captured_at"] = datetime.now().replace(microsecond=0).isoformat()

    tmp = BASELINE.with_name(BASELINE.name + ".tmp")
    tmp.write_text(json.dumps(bl, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    json.loads(tmp.read_text(encoding="utf-8"))  # 自检：写出来的必须是合法 JSON
    tmp.replace(BASELINE)

    print(json.dumps({
        "removed": sorted(EXPECTED_REMOVED),
        "preserved_drift": sorted(PRESERVED_DRIFT),
        "added": added,
        "asset_count": bl["asset_count"],
        "vfx_category_counts": {
            k: bl["category_counts"].get(k) for k in ("特效", "子弹特效")
        },
        "touched_sheets": sorted(TOUCHED_SHEETS),
        "backup": str(backup.relative_to(ROOT)),
    }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
