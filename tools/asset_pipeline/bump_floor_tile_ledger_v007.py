"""把两块 5m 地砖的台账行从 v006 升到 v007（PBR 面片版）。

只动两行的既有单元格，**不新增行** —— 因此不必重写总览公式、DataValidation
与无损基线（`verify_ledger_split.py` 的 `asset_not_in_baseline` 只拦新增 AssetID）。

改动列（《3D-场景通用》表头在第 4 行）：
  B 中文名     压边/拼缝/标识 → PBR 面片
  E Blender源  v006 双源 → v007 单一 PBR 源
  F 功能说明   几何细节 → 贴图细节
  K 标准尺寸   C02 的视觉厚度由 0.056 改到 0.081（全厚薄盒）
  O 版本       v006 → v007
  P 备注       追加本轮，保留历史

用法：python tools/asset_pipeline/bump_floor_tile_ledger_v007.py
"""

from __future__ import annotations

import shutil
import sys
from pathlib import Path

import openpyxl

PROJECT = Path(__file__).resolve().parents[2]
LEDGER = PROJECT / "assets" / "registry" / "ledgers" / "ShellStorm2_场景账本_v001.xlsx"
BACKUP = LEDGER.with_suffix(".xlsx.bak_bump_v007")

SHEET = "3D-场景通用"
HEADER_ROW = 4
COL_NAME = 2
COL_BLEND = 5
COL_DESC = 6
COL_SIZE = 11
COL_STATUS = 14
COL_VERSION = 15
COL_NOTE = 16

SRC_BLEND = (
    "art_source/environments/tower_zones/battle/source/common_components/"
    "floor_tile_5m/v007/floor_tile_r01_pbr_source_v007.blend"
)

COMMON_DESC = (
    "5m 网格地砖；细节全部由 PBR 贴图承担（baseColor / normal / metallicRoughness 三张，"
    "1024px）；几何为单块薄盒 12 三角。"
)

ROWS = {
    "ENV-BATTLE-COMMON-FLOOR-TILE-R01-C01": {
        "name": "战局通用地砖 C01 5.00×5.00m PBR 面片（厚度 0.056）",
        "size": "5.00×0.056×5.00m 碰撞与视觉同尺寸（薄盒）；12 三角 / 24 顶点",
        "old_note_sha": "ea7cd27d2c890d66ee01b903b995cdab3ef931c5b3fda6479cedd4cdc3fbf8fc",
        "new_sha": "794dc8e382b1efabe3b3818f111db06ef607dee108a6a5ea5a4cf7bfe4b103fd",
        "detail": "原 20 个输出网格（底板/压边/自发光拼缝/标识/磨损）退役。",
        "trim_note": "",
    },
    "ENV-BATTLE-COMMON-FLOOR-TILE-R01-C02": {
        "name": "战局通用地砖 C02 5.00×5.00m PBR 面片（厚度 0.081）",
        "size": "5.00×0.081×5.00m 碰撞与视觉同尺寸（薄盒）；12 三角 / 24 顶点",
        "old_note_sha": "9eefd45e4f0e12ccd1413fa942f035244065adc3296b679430144e31d6d64401",
        "new_sha": "e7a4a5dfa5f3a4303deabb9e59439dcab88b53e6315f19cf71677afbd86e4c8a",
        "detail": "原 20 个输出网格退役。",
        "trim_note": "可视高度由 0.056 补足到全厚 0.081（v006 的格栅被拆出后视觉比走面低 25mm），砖顶面正好落在行走面 Y=0。",
    },
}

NEW_NOTE = (
    "[2026-12-10 PBR 面片改版] 几何换成 5×5 单块薄盒（12 三角 / 24 顶点），"
    "厚度、碰撞盒、snap_to_walk_plane_offset_m 逐值不变（静态布局与安全房装配里硬摆了这两个 Y 值，"
    "改零厚度要连带改 55+ 处场景）。贴图外链到 "
    "components/common_components/floor_tile_5m/textures/（albedo / normal / metallic_roughness），"
    "GLB 仅 {glb_bytes} 字节、不内嵌贴图；.glb.import 的 import_script/path 已置空，"
    "不再走 scene_facility_shared_palette_post_import.gd（它会把 baseColor 覆写成共享色盘）。"
    "roughness 无图，取常量 0.45 烘进 metallic-roughness 图的 G 通道，B 通道是金属度。"
    "C01/C02 共用同一套贴图，A/B 花纹差消失，只剩 {thickness} 厚度差。"
    "GLB SHA-256={sha}。门禁 verify_floor_tile_pbr_material / verify_grid_floor_tile_seamless。"
)


def main() -> int:
    if not LEDGER.is_file():
        print("账本不存在:", LEDGER)
        return 2
    if not BACKUP.is_file():
        shutil.copy2(LEDGER, BACKUP)
        print("备份 ->", BACKUP.name)

    wb = openpyxl.load_workbook(LEDGER)
    ws = wb[SHEET]
    header = [ws.cell(HEADER_ROW, c).value for c in range(1, 17)]
    if header[0] != "AssetID":
        print("表头行不是第 %d 行，实际首列=%r" % (HEADER_ROW, header[0]))
        return 2

    touched = 0
    for row in range(HEADER_ROW + 1, ws.max_row + 1):
        asset_id = ws.cell(row, 1).value
        if asset_id not in ROWS:
            continue
        spec = ROWS[str(asset_id)]
        thickness = "0.056" if asset_id.endswith("C01") else "0.081"

        old_note = str(ws.cell(row, COL_NOTE).value or "")
        if spec["old_note_sha"] not in old_note:
            print("[跳过] %s 备注里没有预期的旧 GLB SHA，可能已升级过或被人改过" % asset_id)
            continue
        new_note = NEW_NOTE.format(
            glb_bytes=2720, thickness=thickness, sha=spec["new_sha"]
        )
        if spec["trim_note"]:
            new_note = new_note + spec["trim_note"]

        ws.cell(row, COL_NAME).value = spec["name"]
        ws.cell(row, COL_BLEND).value = SRC_BLEND
        ws.cell(row, COL_DESC).value = COMMON_DESC + spec["detail"]
        ws.cell(row, COL_SIZE).value = spec["size"]
        if ws.cell(row, COL_STATUS).value != "正式美术已接入":
            print("[注意] %s 制作状态原为 %r，保持不动" % (asset_id, ws.cell(row, COL_STATUS).value))
        ws.cell(row, COL_VERSION).value = "v007"
        ws.cell(row, COL_NOTE).value = old_note + "\n" + new_note
        touched += 1
        print("[更新] row %d  %s -> v007" % (row, asset_id))

    if touched != 2:
        print("只更新了 %d 行（应为 2 行），不保存" % touched)
        return 1

    wb.save(LEDGER)
    print("已保存", LEDGER.name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
