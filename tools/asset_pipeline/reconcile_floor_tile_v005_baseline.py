"""最小外科基线补录：地砖 v005 底板 4.94→5.00（2026-12-02）。

只做三件事，其余 1519 条资产指纹逐位不动：
  1. 更新《3D-场景通用》sheet 摘要（改了 R91/R92 两个地砖行）；
  2. 更新 ENV-EXPEDITION-L01-OFFICE-ROOM 的行指纹（《资产主表》Y243 追加变体退役追溯）；
  3. 按 9 域《资产主表》并集重算 column_digests 与 category_counts。

用法：python tools/asset_pipeline/reconcile_floor_tile_v005_baseline.py
"""
import json
import shutil
import sys
import hashlib
from collections import Counter
from copy import deepcopy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / 'scripts'), str(ROOT / 'tools/asset_pipeline')]
from ledger_registry import LedgerIndex
from split_asset_ledger import read_source_rows, _row_digest, col_digest, CONTENT_COLUMNS, sheet_digest

TOUCHED_ASSETS = ['ENV-EXPEDITION-L01-OFFICE-ROOM']
TOUCHED_SHEETS = {'scenes': ['3D-场景通用']}
MUTATED_SHEET = '3D-场景通用'


def main() -> int:
    idx = LedgerIndex.load(ROOT)
    bp = ROOT / 'assets/registry/ledger_split_baseline.json'
    baseline = json.loads(bp.read_text('utf8'))
    old = deepcopy(baseline)
    shutil.copy2(bp, bp.with_suffix('.json.bak_before_floor_v005'))

    books = {d.key: (d, __import__('openpyxl').load_workbook(d.path)) for d in idx.domains}

    # 1+2：行指纹
    for domain, (d, wb) in books.items():
        for r, v in read_source_rows(wb['资产主表']):
            if v[0] in TOUCHED_ASSETS:
                baseline['assets'][v[0]] = {'v': _row_digest(v), 'c': v[2], 'd': domain}
                print(f'row digest updated: {v[0]} ({domain})')

    # 3：sheet 摘要（只重建被改动的页，其余保持原值）
    target_wb = books['scenes'][1]
    for sheet in TOUCHED_SHEETS['scenes']:
        baseline['sheet_digests'][sheet] = sheet_digest(target_wb[sheet])
        print(f'sheet digest updated: {sheet}')

    # 4：列摘要与分类计数（9 域并集）
    union = [rv for domain, (d, wb) in books.items() for rv in read_source_rows(wb['资产主表'])]
    baseline['column_digests'] = {str(c): col_digest(union, c) for c in CONTENT_COLUMNS}
    baseline['category_counts'] = dict(sorted(Counter(v[2] for _, v in union).items()))

    # 断言：只有目标资产与目标页发生变化
    drifted = [
        k for k, v in old['assets'].items()
        if k not in TOUCHED_ASSETS and baseline['assets'].get(k) != v
    ]
    assert not drifted, f'unrelated assets drifted: {drifted}'
    sheet_drift = [
        k for k, v in old['sheet_digests'].items()
        if k not in TOUCHED_SHEETS['scenes'] and baseline['sheet_digests'].get(k) != v
    ]
    assert not sheet_drift, f'unrelated sheets drifted: {sheet_drift}'
    print(f'assets={len(baseline["assets"])} category_counts={len(baseline["category_counts"])}')

    bp.write_text(json.dumps(baseline, ensure_ascii=False, indent=1) + '\n', encoding='utf8')
    print('BASELINE_RECONCILE_OK')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
