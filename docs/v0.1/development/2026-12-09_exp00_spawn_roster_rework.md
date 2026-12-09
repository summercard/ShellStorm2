### 2026-12-09 · 远征00 十房刷怪编成按批注重排

- `WORLD-PLAN / ENCOUNTER-EVENT / ENEMY-AI`，工程 `0.1.0`，工作区基线 `534541ab`（保留本机未提交改动）。主人按[怪物刷新图](../design/refs/expedition00/远征关卡00怪物刷新图.html)逐房批注重排 room_01–room_10，权威源仍是[楼层设计源](../../../art_source/design/whitebox/tower_zones/expedition_00/v001/data/floors/floor_00.json)，运行投影由 `sync_runtime_design_data.py` 字节同步，图鉴为派生物。

**本轮编成（盒数 / 声明只数，已含 `count_bonus`）**

| 房 | 盒 | 只 | 编成要点 |
|---|---|---|---|
| room_01 | 7 | 13 | 4 台电视怪各 1 只且 `crt_start_powered=false`（靠近 5 m 或等待联动开机）；三个红框各 3 只小僵尸 |
| room_02 | 7 | 14–15 | #0/#1 甩线怪→小僵尸×2（炸弹果各 1 只不变）；#2 黄眼 1–2；#3 只留 1 只；三个红框各 2 只小僵尸 |
| room_03 | 3 | 9 | 只留三盒：北 3 小僵尸 / 正中 1 滚屏球 / 南 5 小僵尸，其余原盒删除 |
| room_04 | 8 | 15 | 三个红框各 1 只未通电黄眼；三个绿框各 2 小僵尸 + 1 警察；中部 2 炸弹果；黄位 1 胖子 |
| room_05 | 12 | 39 | 与远征01 room_05 同盒位、同尺寸、同数量与 `count_bonus`（+1/+2/+2），怪种换本关 CRT 体系 |
| room_06 | 3 | 12 | 全部甩线怪→小僵尸，滚屏球/黄眼/干扰者编成不变 |
| room_07 | 3 | 11–14 | 全改小僵尸（2–3 / 2–3 / 3–4）+ 警察（各 1）且为区间随机；正中追加 1 只干扰者池 |
| room_08 | 6 | 24 | 四个红框各 3 小僵尸 + 2 警察；两个绿框各 2 炸弹果；原三盒删除 |
| room_09 | 3 | 9 | 只留三个红区，各 3 只小僵尸 |
| room_10 | 7 | 10 | 三个红区各 2 小僵尸；两个绿区各 1 只强化胖子；两个黄区各 1 只干扰者池 |

全关普通房合计 **156–160 只 / 58 盒**（原 117–118 只 / 34 盒）。room_05 从 4 盒 16 只变 12 盒 39 只，是本轮增量最大的房间；room_03/09/10 反而减员。

- **新增能力（数据驱动，缺省关闭）**：`Enemy3D._propagate_crt_wake()` 读 `monster_ai.crt_wake_link_radius_m`，一台 CRT 开机时联动唤醒同房半径内仍 `off` 的 CRT。本轮只在 room_01 写 12 m（同时把该房 `alert_share_radius_m` 提到 12 m）；未写该键的房间与其它关卡行为逐字不变，先置 `boot` 再传播，链式唤醒不会绕回自身。
- **强化胖子数值来自派生，不在关卡表里另写一行**：`MonsterInjector._stat_override()` 对 `_strong` 怪按原怪实时派生（`STRONG_HP_MULTIPLIER = 4.0`、`damage_mult = 2.0`），所以 room_10 的强化胖子实为 `198×4 = 792 HP / 35×2 = 70 伤害`。图鉴原先直接读 `stats.per_kind[kind]` 会因缺行报错，改为 `scripts/bake_exp01_spawn_overlay.py` 的 `resolve_stats()`：缺 `_strong` 行时按 `MonsterVariants.gd` 现场解析倍率派生，并在摘要里记 `monster_stats_derived_from`。解析失败直接报错，不静默退回 1.0。
- **顺带修掉两处砖心相位错误**：首轮 room_03/room_09 把盒心写成房间正中 `(0, 0)`，而这两间 30×40 房的砖心相位是 ±2.5 的奇数倍，`LevelPlanValidator` 报 `spawn_placement_not_tile_center` 四条。改为 `x = 2.5` 一列后计划 `valid = true`。

**验证**

- `python scripts/sync_runtime_design_data.py` 与 `--check` 均 `{"files": 63, "issues": []}`，源与投影字节一致。
- `FloorPlanGenerator.generate_from_level_plan("expedition_00", 0, 77032875, 180)` 返回 `valid = true`，`validation_errors` 为空（临时探针已删除）。
- `verify_expedition_level00_flow.tscn`（Godot 4.7.2，headless）`EXPEDITION00_PLAN seed_samples=6 checks=305 failed=0` + `EXPEDITION00_FLOW_OK checks=1629 failed=0`，exit 0。10 间房逐房实到数：13 / 14 / 9 / 15 / 39 / 12 / 14 / 24 / 9 / 10，炸弹果 0/2/0/2/2/0/0/4/0/0，全部与声明一致。
- `verify_crt_wake.tscn`（同版本）`CRT_WAKE_OK kinds=6 checks=840`，exit 0；其内「CRT resource routes are tested on the real expedition 00 plan」断言同时证明本关计划可装配。
- 图鉴重建 `SPAWN_ATLAS_BUILD_OK rooms=13`，00 与 01 的 `--check` 均 `SPAWN_ATLAS_CHECK_OK`；01 正式网页未被本项改动波及。
- `check_level_decoupling.py` 违规 0；`check_documentation_contracts.py` 仍为基线 7 条既有断链，无新增。

**同时改掉的三处过期断言（`verify_expedition_level00_flow.gd`）**

专项原来把旧编成写死在代码里，本轮数据一变就假红。已改为从本房作者数据派生，判据反而更严：

| 原断言 | 新断言 |
|---|---|
| 非炸弹果的 CRT 一律 `active/idle` | 逐只比对「本房声明未通电的 CRT 数」与实到 `off` 数；`off` 只在声明过的怪种上出现 |
| 「04 起每组都有一只干扰者」 | 只在实际声明了干扰者池的盒位上要求恰好 1 只，多一只少一只都红 |
| 炸弹果 `room_02/05/08 = 2/2/3` | 与本房声明的炸弹果数逐房比对（现值 2/2/4） |
| `_uses_formal_crt_body` 要求 `crt_idle` | 未通电的按 `crt_off` 判，骨骼/蒙皮/可见性要求不变（未通电不是省掉正式本体的理由） |
| —— | `_authored_count` 补上 `count_bonus` / `count_multiplier`，room_05 的 +1/+2/+2 不再被判成超量 |


**遗留 / 未确认**

- room_04 的 U 形中庭（黑色区域）不可走，盒位只能落在北带、右列与南带；「中部 2 只炸弹果」「黄色位置 1 只胖子」按批注色块估位后取最近的合法砖心，与批注方框可能差一格。
- room_06 的箭头方向未在批注里标明，「每盒沿箭头挪 5 m」本轮**未执行**，只改了怪种。
- room_07 的随机区间取 `小僵尸 1–3、警察 1–2`（中盒 2–4）；具体范围未经主人确认。
- room_02/05/07 的干扰者池仍是「每条目抽一种」，与 00 原口径一致。
- 未执行整局真人通关、逐房真实落点探针与全量运行套件；整关验收状态不提升。
