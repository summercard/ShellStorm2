# 2026-12-02 5m 网格地砖拼接缝收口（远征00 / 01）

功能：`WORLD-PLAN` / `ASSET-PIPELINE`（地砖资产与房间装配接线），设计修订引用[远征01设计 §1.4](../design/远征关卡01设计.md)。
代码基线：`ccb8c661`（接入滚屏球碾压与墙夹）之上的工作区。

## 报障

主人在局内截图指出「远征01和00的地板的通用资产，拼起来会有缝」（截图绿框：房间地面网格线上出现成对的暗色直带）。

## 病根

地砖底板只有 **4.94m**（四周各留 3cm），而运行时按 **5m 网格整格**铺装。差口：

```
5.00 − 4.94 = 0.06 m   ← 每两块砖之间净缝 6cm
```

每块砖各自只画**一条**蓝色自发光拼缝线，于是缝口呈现「亮线 — 暗带 — 亮线」的成对双线，暗带下面是下层空洞。这就是截图里的缝。

4.94 这个尺寸的来源是「5m 格内留 3cm 边」的旧美术口径（v004 之前），曾被注释解释为「房间壳体 FLOORSLOT 拼装留缝」。本次核实：`FLOORSLOT_*` 在整个活代码里**没有任何消费者**（`src/` `scripts/` 全库搜索只命中注释），该解释不成立，6cm 缝没有任何实际用途。

## 改动

按业主裁定「直接把资产那个 0.06 的大小补上」——**改资产本身**，不再保留两套几何。

### 1. 几何：底板 4.94 → 5.00

`assets/art/environments/tower_zones/battle/components/common_components/floor_tile_5m/`

| 文件 | 改动 |
|---|---|
| `floor_tile_r01_c01_visual_top3d.glb` | 只把底板网格 `FLOOR_TILE_R01_C0x_网格` 四边顶点从 ±2.47 推到 ±2.5 |
| `floor_tile_r01_c02_visual_top3d.glb` | 同上 |

砖面装饰、压边、蓝色自发光拼缝、UV、Z 坐标、三角面数（c01 2608 / c02 3028）与 v004 **逐值不变**。GLB 的 `materials[].extras`（色盘行列索引）从母版补齐——变体当初丢了这两项，虽然运行时靠 UV 采样、无代码读它，但资产记录应完整。

### 2. Prefab：v004 → v005

`floor_tile_r01_c01_root_top3d.tscn` / `..._c02_...`：

| 字段 | 旧值 | 新值 |
|---|---|---|
| `asset_version` | v004 | **v005** |
| `supersedes` | v003 | v004 |
| `bounds_size_m` | (4.94, 0.056/0.081, 4.94) | **(5, 0.056/0.081, 5)** |
| `visual_bounds_size_m` | (4.94, 0.083/0.0852, 4.94) | **(5, 0.083/0.0852, 5)** |
| `footprint_m` | 4.94 | **5.0** |
| `tile_gap_m` | 0.06 | **0.0** |
| 碰撞盒 `BoxShape3D.size` | (4.94, …, 4.94) | **(5, …, 5)** |
| `display_name_zh` | 「4.94×4.94m」 | 「5.00×5.00m 底板（砖面 4.94m）」 |

新增 `metadata/geometry_fix_note` 记录改动范围与 4.94 的历史来源。

### 3. 接线：取消双路径

- `shell_component_catalog.json` 两条地砖条目 → 指回母版，`bounds_size_m_godot` 改 5.0（C02 的 y 由 0.0852 修正为结构厚 0.081，与其他条目口径一致）
- `DungeonRoom3D.SAFE_ROOM_FLOOR_TILE_C0x_PREFAB`（入口安全房 3×3）→ 母版
- `TrainingRangeEnvironment3D.FLOOR_TILE_C0x_SCENE`（靶场 10×10）→ 母版
- 12 份远征01 静态布局 TSCN 的 24 处 ext_resource → 母版
- 这 12 份布局里地砖实例上烘焙的 **2501 行 prefab 元数据快照**全部删除，只保留实例自有属性（`transform`、`walk_plane_snap_y`、`authored_component_id`、`authored_source_component_id`）。这批快照正是此前"改资产不生效"的原因——它把 v004/4.94 写在父场景里，压过了 prefab。

### 4. 退役变体

`expedition/.../floor_tile_flush/` 两份 prefab 保留（2026-11-22 交付追溯），但加 `metadata/deprecated = true` / `deprecated_note` / `superseded_by`，且**零活引用**。

### 5. 门禁

`tests/verification/verify_grid_floor_tile_seamless.gd`（已登记 core 套件）：

1. 注册表 C01/C02 → 母版，路径不含 `floor_tile_flush`
2. `DungeonRoom3D.gd` / `TrainingRangeEnvironment3D.gd` 无 `floor_tile_flush` 活引用
3. 可视包围盒 XZ 恰好 5.00m、底面 Y=0
4. 两块并排（步进 5.00m、各按 snap 落位）净缝 = 0
5. 落位偏移 = 结构厚度（改砖不许带偏移位）
6. **静态布局里不许烘焙 prefab 元数据快照**（扫 141 份布局，地砖实例上出现 `metadata/footprint_m` / `asset_version` / `bounds_size_m` 即失败）

负向自测：在 `f00_room_03_static_layout.tscn` 的一个地砖实例上注入 `metadata/footprint_m = 4.94`，门禁 exit 1 并打印文件路径与该行内容；撤销后复绿。

`verify_common_floor_tile_components_v004.gd` 同步到 v005 口径（`footprint 5.0`、`EXPECTED_TILE_GAP 0.0`、`VERSION v005`）。

## 验收

| 项 | 命令 | 结果 |
|---|---|---|
| 无缝门禁 | `godot --headless --path . res://tests/verification/verify_grid_floor_tile_seamless.tscn` | exit 0，`GRID_FLOOR_TILE_SEAMLESS_OK`；净缝 0.0000m |
| 组件契约 | `... verify_common_floor_tile_components_v004.tscn` | exit 0，`COMMON_FLOOR_TILE_COMPONENTS_V004_OK`（原点/结构/碰撞/自报尺寸全过） |
| 安全房集成 | `... probe_safe_room_v007_integration.tscn` | exit 0，`bounds=(5.000, 0.056, 5.000)`、snap −0.056 |
| 局内版本普查 | `godot --headless --path . res://tools/_probe_exp_floor_variant.tscn` | 远征01 **669 块全 v005 / footprint 5.0**；远征00 **862 块全 v005 / 5.0**；块数与修复前逐值相同 |
| 局内真渲染 | `SS2_SHOT_TAG=after godot --path . res://tools/_shot_floor_seam_closeup.tscn` | 同机位贴地视角：改前贯穿暗带，改后每条网格线只剩一条蓝色装饰拼缝，地面连续 |
| 资产命名 | `python3 scripts/check_asset_runtime_naming.py` | exit 0，`ASSET_RUNTIME_NAMING_OK` |
| 关卡解耦 | `python3 scripts/check_level_decoupling.py` | exit 0 |
| 文档契约 | `python3 scripts/check_documentation_contracts.py` | exit 1，11 条既有 broken link，与改前逐条相同 |
| 账本结构 | `check_asset_registry.py --scope structure` | exit 1，`issues=17`，构成与改前**逐项相同**（远征03 公馆 r987–r1010 前缀/分类问题） |
| 账本无损基线 | `verify_ledger_split.py` | exit 1，`failures=27`，与改前**同数**（既有 12 行内容漂移 + 4 页摘要 + 1 资产缺失）；本次补录后未新增 |
| 布局解析 | `godot --headless --path . --script tools/_probe_room_layout_tiles.gd` | exit 0，30 份布局全部可解析；每条地砖仍继承 `asset_id` 与 `footprint_m=5.0` |

非预期脚本错误 0。工作区存在**另一会话未完成的 `Enemy3D.gd`**（`_crt_mark()` 签名 2 参 vs 3 处 5 参调用），会报 `Failed to compile depended scripts`；与本次无关，未触碰。

## 账本

- 《3D-场景通用》R91/R92：中文名、规格、碰撞方式、版本（v006→v005）、备注全部按 v005 改写。
- 《资产主表》Y243：追加「2026-12-02 底板尺寸已并入母版，变体标 deprecated」。该行行指纹按最小外科补录更新。
- 《域变更日志》v0.1.110。
- 基线 `ledger_split_baseline.json`：只更新 `ENV-EXPEDITION-L01-OFFICE-ROOM` 行指纹 + `3D-场景通用` 页摘要 + 按 9 域并集重算列摘要/分类计数，其余 1520 条资产指纹逐位不动（脚本 `tools/asset_pipeline/reconcile_floor_tile_v005_baseline.py` 内含断言）。

## 遗留

- 底板宽 5.00m 意味着相邻两砖边缘**精确贴合**（无重叠、无缝隙）。若将来出现 ±1 单位浮点抖动或墙件压边，需考虑 1–2mm 的重叠余量；当前实测 0.0000m 无问题。
- 远征03 公馆地板（`manor_floor_*`）是另一套资产，`tools/_exp03_floor_seam_probe.gd` 记录的石头地板 5.0655×5.2845 重叠问题不在本次范围。
- 只验远征00/01 与靶场，未跑全关通关流程。
- 逐房布局（`room_instances/f00_*/room_static_layout.tscn`，密室复用主路房壳用）同样删掉了快照，实测每条地砖仍继承 prefab 元数据；密室支线本身未单独跑验收。
- 工作区存在另一会话未完成的 `Enemy3D.gd`（`_crt_mark()` 签名 2 参 vs 3 处 5 参调用），会报 `Failed to compile depended scripts`；与本次无关，未触碰。
