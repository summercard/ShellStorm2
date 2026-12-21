# 远征02 3F 门诊层改造为迷宫（v3，2026-12-18）

## 1. 范围
- 仅 3F 门诊层：前厅（entry / room_01 / room_02 / branch_a）沿用 2026-12-18 上午版的位置、尺寸、手电门、伏兵、红圈与药房。
- 3F 后半改迷宫：15 条 45×10 m 走廊（模板 `corridor_45x10`；竖廊为模板旋转 90° 的 10×45 m，共 6 条竖廊、9 条横廊）、13 间 20×20 m 小房间（新自定义模板 `room_20x20`，单门死胡同支线）、转诊厅 `corner_hall`（25×25，踩点封门拐角遭遇）、抢救室 `room_04`、`exit_stair` 西移。
- 全关 3F 35 房 / 2F 9 房 / 1F 8 房 = 52 房，家具 312 件（3F 210 / 2F 54 / 1F 48）。

## 2. 怪物与机制
- 普通怪 = **病人僵尸**（`melee_chaser` 占位，名称仅显示「病人僵尸」）。
- 特殊怪 = **怪物护士**（`ranged_caster` 占位，天花板爬行）。
- 走廊节点小群：15 条走廊每条 2–3 只病人僵尸（共 34），进段即生成并唤醒、清完不刷新。
- 死胡同支线守卫：9 间有 2–4 只病人僵尸（共 25）；消毒间/护士站等 0 怪补给房保留。
- 拐角遭遇（`corner_hall`）：踩中心（半径 2.5 m）→ 双向封门 → W1 4×病人僵尸 + 2×怪物护士 → 清完出 W2 1×重型病人僵尸 + 3×怪物护士 → 清完解封（门仍由玩家按 E）。
- 爬行演出（不可击杀、不进存活账）：N1 = room_01 首波清完后延迟 2.2 s 沿手电门上方爬向候诊长廊 3 s；N2–N6 = 进 m1 / t1 / v1（4 s 全程）/ b1 / b2 走廊段触发 2.5–4 s；视觉为程序化占位。
- 抢救室小 Boss 与 10 只小怪沿用上一版（占位）。
- 计划战斗单位合计 101（头段 21 + 走廊 34 + 死胡同 25 + 拐角 10 + 抢救室 11）；另有 6 段不可杀爬行过场。

## 3. 改动文件
- `scripts/exp02_s1/build_s1.py`：3F room 表/门表、`DOOR_SPECS`、`room_20x20` 模板生成、竖廊 `template_rotation_deg=90`、`build_floor3_gameplay()` 升 schema v2（`corridor_packs`、`dead_end_packs`、`corner_ambush`、`crawl_events`、`miniboss`）。
- `src/world3d/Expedition02Floor3Gameplay3D.gd`：新 schema 的走廊节点、死胡同守卫、拐角遭遇两波封门/解封、N1–N6 爬行计时与占位视觉；保留首波、手电门+伏兵、红圈、药房、小 Boss。
- `tests/verification/verify_expedition02_floor3_gameplay.gd`：重写为迷宫版 145 项探针。
- `tests/verification/verify_expedition02_whitebox.gd`、`verify_expedition02_s1_walkthrough.gd`：3F 计数改 35 房 / 210 件 / 104 墙段 / 42 门框。
- `scripts/check_expedition_scene_height_contract.py` 与 `assets/registry/expedition_scene_height_contract.json`：52 房 / 312 件 / 3F 6 个特殊端口（3 条特殊边×2 端）。
- `scripts/exp02_s1/annotate_s1_renders.py`、`scripts/render_expedition02_plan_sheet.py`、Blender 白盒与三层渲染/标注重建。
- 文档：`docs/v0.1/design/远征关卡02设计.md`（§4.1 房表、§9 迷宫版事实）、`design/README.md`、`MODULE_INDEX.md`、`CHANGELOG.md`。

## 4. 验证
- `verify_expedition02_floor3_gameplay.tscn`（隔离 APPDATA/LOCALAPPDATA，headless）：`EXP02_F3_GAMEPLAY_DONE checks=145 failures=0`。
- `verify_expedition02_whitebox.tscn`：`EXP02_WHITEBOX_DONE checks=201 failures=0`。
- `verify_expedition02_floor3_loading.tscn`：`EXP02_F3_LOADING_DONE checks=13 failures=0`。
- `build_s1.py`：`EXPEDITION02_S1_GENERATED {"floors": 3, "rooms": 52, "furniture": 312, "qa_ok": true}`；`sync_runtime_design_data.py`：78 文件无问题。
- `check_expedition_scene_height_contract.py`：远征02 项全部通过；余 6 条为既有庄园/远征03项（与本轮无关）。
- `check_documentation_contracts.py` / `check_level_decoupling.py` / `check_asset_runtime_naming.py` / `check_verification_registry.py`：exit 0。
- 未执行：真窗口 Forward+ 渲染/手感/人工实机、正式怪物护士模型动画、专属 Boss、2F/1F 玩法、持续存档。
