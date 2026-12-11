#!/usr/bin/env python3
"""从特效账本删除已退役的 FX01-20 `VFX-GOO-HIT-3D`（2026-12-10）。

背景
----
业主 2026-12-10：「这个特效先去掉　包含账本也删除。退役这个。」
⇒ 运行侧：`VfxGooHit3D.gd` / `vfx_goo_hit_root_top3d.tscn` 已删、
`VfxPool3D` 注册与常量已删、枪击与近战的分流已塌成单件。

账本侧要删两处登记（同一件资产在两个分页各一行）：
  · `资产主表`  r39   —— 唯一登记源
  · `3D-特效`   r40   —— 3D Prefab 分页

本脚本只做「删」这一件事，且**先校验目标行确实是这件资产**，命中不到就整体放弃，
免得行号漂移时删错人。

删行会破三样东西，脚本一并修：
  ① `资产主表` 的 R/S 查重公式（逐行自引用 + `COUNTIF($R$6:$R$91,…)` 固定区）；
  ② 两页的自动筛选 / 数据校验范围；
  ③ 条件格式范围（原本就比数据少一行，这里按删除后的真实跨度重定）。

基线 `assets/registry/ledger_split_baseline.json` **不由本脚本改** ——
删完账本后跑 `scripts/refresh_ledger_baseline_goo_hit_retire.py`，
它会断言「基线里少的正好只有这一个 AssetID」，多删/少删都会红。

Run: python scripts/retire_ledger_fx0120_goo_hit.py
Exit: 0 成功 / 1 校验失败（账本未被修改）
"""

from __future__ import annotations

import json
import os
import shutil
import sys
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from openpyxl import load_workbook  # noqa: E402
from openpyxl.formatting.formatting import ConditionalFormattingList  # noqa: E402
from openpyxl.utils import get_column_letter, range_boundaries  # noqa: E402

from ledger_registry import LedgerIndex  # noqa: E402

ASSET_ID = "VFX-GOO-HIT-3D"
ASSET_SHEET = "资产主表"
PREFAB_SHEET = "3D-特效"
DATA_FIRST_ROW = 6          # 资产主表首条数据行（1-5 是标题/图例）
TAG = "before_fx0120_retire"


def _find_rows(ws) -> list[int]:
    hits: list[int] = []
    for row in ws.iter_rows(min_row=1, max_row=ws.max_row):
        for cell in row:
            if isinstance(cell.value, str) and cell.value.strip() == ASSET_ID:
                hits.append(cell.row)
                break
    return hits


def _shift_sqref(sqref: str, deleted_row: int) -> str:
    """删一行后把 sqref 里跨越该行的区间整体上移 1。"""
    parts: list[str] = []
    for chunk in str(sqref).split():
        min_col, min_row, max_col, max_row = range_boundaries(chunk)
        if min_row > deleted_row:
            min_row -= 1
            max_row -= 1
        elif max_row >= deleted_row:
            max_row -= 1
        if max_row < min_row:
            continue
        parts.append(
            f"{get_column_letter(min_col)}{min_row}:{get_column_letter(max_col)}{max_row}"
            if (min_col, min_row) != (max_col, max_row)
            else f"{get_column_letter(min_col)}{min_row}"
        )
    return " ".join(parts)


def _rebuild_dedupe_formulas(ws, first_row: int, last_row: int) -> None:
    """重写 R（查重键）与 S（查重结果）两列，范围跟着数据行数走。"""
    for row in range(first_row, last_row + 1):
        ws.cell(row=row, column=18).value = (
            f'=LOWER(TRIM(C{row})&"|"&TRIM(D{row})&"|"&TRIM(E{row})&"|"&TRIM(F{row})'
            f'&"|"&TRIM(H{row})&"|"&TRIM(I{row}))'
        )
        ws.cell(row=row, column=19).value = (
            f'=IF(COUNTIF($R${first_row}:$R${last_row},R{row})>1,"重复","唯一")'
        )


def main() -> int:
    index = LedgerIndex.load(ROOT)
    domee = index.domains_by_key.get("vfx") if hasattr(index, "domains_by_key") else None
    if domee is None:
        for d in index.domains:
            if d.key == "vfx":
                domee = d
                break
    if domee is None:
        print(json.dumps({"error": "找不到 vfx 域账本"}, ensure_ascii=False))
        return 1

    path = Path(domee.path)
    backup = path.with_suffix(path.suffix + "." + TAG)
    if not backup.exists():
        shutil.copy2(path, backup)

    wb = load_workbook(path)
    for sheet in (ASSET_SHEET, PREFAB_SHEET):
        if sheet not in wb.sheetnames:
            print(json.dumps({"error": f"缺分页 {sheet}"}, ensure_ascii=False))
            return 1

    main_ws = wb[ASSET_SHEET]
    prefab_ws = wb[PREFAB_SHEET]

    main_hits = _find_rows(main_ws)
    prefab_hits = _find_rows(prefab_ws)
    if len(main_hits) != 1 or len(prefab_hits) != 1:
        print(json.dumps({
            "error": "目标行定位失败（预期各恰好 1 行）",
            "asset_sheet_rows": main_hits,
            "prefab_sheet_rows": prefab_hits,
        }, ensure_ascii=False))
        return 1

    main_row = main_hits[0]
    prefab_row = prefab_hits[0]

    # ---- 3D-特效：无公式，删行 + 平移 DV/合并 ----
    prefab_dv_before = [str(dv.sqref) for dv in prefab_ws.data_validations.dataValidation]
    prefab_ws.delete_rows(prefab_row, 1)
    for dv in prefab_ws.data_validations.dataValidation:
        shifted = _shift_sqref(str(dv.sqref), prefab_row)
        if shifted:
            dv.sqref = shifted

    # ---- 资产主表：删行 + 重写查重公式 + 平移 DV/筛选 ----
    last_data_row = main_ws.max_row
    main_ws.delete_rows(main_row, 1)
    new_last = last_data_row - 1
    _rebuild_dedupe_formulas(main_ws, DATA_FIRST_ROW, new_last)
    for dv in main_ws.data_validations.dataValidation:
        shifted = _shift_sqref(str(dv.sqref), main_row)
        if shifted:
            dv.sqref = shifted
    if main_ws.auto_filter.ref:
        _min_col, _min_row, _max_col, _max_row = range_boundaries(main_ws.auto_filter.ref)
        main_ws.auto_filter.ref = f"A{_min_row}:{get_column_letter(_max_col)}{_max_row - 1}"
    # ⚠ 条件格式不能原地改 sqref：`ConditionalFormatting` 的哈希基于 sqref，
    # 改完 dict key 就失配（openpyxl 保存时抛 KeyError）。必须整组重建。
    rebuilt_cf = ConditionalFormattingList()
    for cf_range in list(main_ws.conditional_formatting):
        new_ref = _shift_sqref(str(cf_range.sqref), main_row) or str(cf_range.sqref)
        for rule in cf_range.rules:
            rebuilt_cf.add(new_ref, rule)
    main_ws.conditional_formatting = rebuilt_cf

    # ---- 域变更日志：追加一行（保持账本自述） ----
    log_ws = wb["域变更日志"] if "域变更日志" in wb.sheetnames else None
    if log_ws is not None:
        version_cell = None
        last_used = 0
        for row in range(2, log_ws.max_row + 1):
            if log_ws.cell(row=row, column=1).value not in (None, ""):
                last_used = row
        if last_used:
            raw = str(log_ws.cell(row=last_used, column=1).value or "")
            try:
                major, minor = raw.lstrip("v").split(".")
                version_cell = f"v{major}.{int(minor) + 1}"
            except Exception:
                version_cell = ""
            log_ws.cell(row=last_used + 1, column=1).value = version_cell
            log_ws.cell(row=last_used + 1, column=2).value = datetime.now().strftime("%Y-%m-%d")
            log_ws.cell(row=last_used + 1, column=3).value = (
                f"FX01-20 {ASSET_ID} 退役：删除《资产主表》与《3D-特效》两处登记；"
                "枪击与近战统一走 FX01-21 / FX01-05，脚本、Prefab、池注册同步移除。"
            )

    # ⚠ 先写临时文件再替换：openpyxl 一旦在写盘途中抛错（如条件格式 key 失配），
    # 原 xlsx 会被截断成半成品（2026-12-10 实测：132 KB → 7.6 KB、缺 [Content_Types].xml）。
    tmp_path = path.with_name(path.stem + ".tmp.xlsx")
    if tmp_path.exists():
        tmp_path.unlink()
    wb.save(tmp_path)

    verify_wb = load_workbook(tmp_path)
    if ASSET_SHEET not in verify_wb.sheetnames or PREFAB_SHEET not in verify_wb.sheetnames:
        tmp_path.unlink(missing_ok=True)
        print(json.dumps({"error": "保存后缺分页，原文件未动"}, ensure_ascii=False))
        return 1
    if _find_rows(verify_wb[ASSET_SHEET]) or _find_rows(verify_wb[PREFAB_SHEET]):
        tmp_path.unlink(missing_ok=True)
        print(json.dumps({"error": "保存后仍能搜到该 AssetID，原文件未动"}, ensure_ascii=False))
        return 1
    verify_wb.close()
    os.replace(tmp_path, path)

    print(json.dumps({
        "removed": ASSET_ID,
        "asset_sheet_row": main_row,
        "prefab_sheet_row": prefab_row,
        "asset_sheet_rows_now": [DATA_FIRST_ROW, new_last],
        "prefab_rows_now": prefab_ws.max_row,
        "prefab_dv_before": prefab_dv_before,
        "prefab_dv_after": [str(dv.sqref) for dv in prefab_ws.data_validations.dataValidation],
        "backup": str(backup.relative_to(ROOT)),
    }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
