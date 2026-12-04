# Boss 房02 北面矩阵墙北移 9.9 m，外壳墙回退到 -70（2026-12-04 第三轮）

## 业主口径

> 「我发现问题了，墙可以回来了，是后方矩阵模块这批没有移动，帮我把这些对象，在北面的这批模组模型，往后挪，大概挪到 z 轴 -50 的位置就行了。不要移动两边的。」

前两轮（[25 m](2026-12-04_boss_room02_north_wall_25m.md)、[30 m](2026-12-04_boss_room02_north_wall_125m.md)）都把「二阶段屏组后撤穿模」当成外壳墙不够深，把 `外壳_后墙` 从 -70 一路退到 -125。业主看完过场视频后指出真正的原因：**屏组后面的那排矩阵墙没有跟着动**，屏组退进去就穿进它们了。外壳墙加深对这个症状无效，本轮全部回退。

## 诊断

屏组后撤是脚本行为，矩阵墙是静态美术，两者互不知道对方：

| 对象 | 归属 | 接管时是否移动 |
|---|---|---|
| 三块巨屏外壳、画面、反射灯（9 个节点） | `PlatformSentinelDeck3D.rear_screen_parts / rear_screen_chassis` | 是，沿 -Z 退 `rear_screen_travel = 6.0` |
| 北面矩阵墙（52 舱 + 26 桥架 + 13 基座） | `BossRoom02/Components/后方矩阵模块_043…_120` 等，纯静态 | **否** |
| 墙上的三条缆束 | `Components/侧翼下垂重缆束_0388` 等 | **否** |

改前矩阵墙停在外壳墙之前：屏组原位最北面 -36.42，后撤 6 m 到 **-42.42**；矩阵舱体在 **-39.60…-40.65**，桥架正面到 **-38.10**。也就是说屏组退过头，穿进矩阵墙约 2.3 m——这正是业主在视频 19 s 处看到的那块「没动的板」。

## 改了什么

| 文件 | 对象 | 改动 |
|---|---|---|
| `expedition_01/f00_boss_room_02_static_layout.tscn` | `后方矩阵模块`（`matrix_bay_5m`）52 件 | z −= 9.9（-39.60…-40.65 → **-49.50…-50.55**） |
| 同上 | `矩阵横向连接桥架`（`matrix_bus_5m`）26 件 | z −= 9.9（-38.60…-39.65 → -48.50…-49.55） |
| 同上 | `井底延伸_后方矩阵模块`（`matrix_foundation_5m`）13 件 | z −= 9.9，跟着基座走，保持承托关系 |
| 同上 | 三条缆束 `cables_swept / crown / mirrored` | z −= 9.9（-43.37/-43.01/-42.54 → -53.27/-52.91/-52.44），仍贴在矩阵墙背面 |
| `expedition_01/f00_boss_static_layout.tscn` | `外壳_后墙`、`NorthShellClosure`、`RoomRoof`、两关 `room_view_curtain_bounds`、测试北墙断言 | **全部回退**到 `d8ea7a983^`（外壳墙 -70、4 段封口、`RoofSection2` 删除、黑幕 -70/120） |

东西两侧的矩阵墙（`后方矩阵模块_121…_152`，x=±33.5）**没有动**，按业主要求原样保留；因此两侧墙的北端仍停在 z=-32.5，与新北面矩阵墙之间有 17.5 m 的空当，外围由 x=±40 的外壳侧墙和 -70 的外壳后墙封闭。

合计移动 94 个节点（91 模块 + 3 缆束），只改 `transform` 的第 12 个分量（origin.z），基向量、缩放、`unique_id`、`metadata` 全部保持原样。

## 实测（Godot 4.7.2 headless 读正式场景）

```
PROBE_SHELL_WALL           -70.0
PROBE_CLOSURE_SEGMENTS     184            # 4 段 × 46，回到外扩前的封口
PROBE_MATRIX parts=91      front_z = -48.10   back_z = -51.49
PROBE_REAR_RETRACTED       -42.42
PROBE_MATRIX_CLEARANCE     +5.68 m          # 改前 -2.3 m（穿模 2.3 m）
```

净空按矩阵墙**最靠南的实体面**（横向桥架正面 -48.10）算，不按舱体中心。屏组退到位后仍有 5.68 m，前两轮把外壳墙退到 -95 / -125 对这个数没有任何影响——它只取决于矩阵墙。

## 验收

`tests/verification/verify_expedition01_platform_sentinel.gd` 新增一条回归守卫：

```gdscript
var matrix_clearance := _rear_matrix_clearance()
print("PLATFORM_MATRIX_CLEARANCE ", matrix_clearance)
check(matrix_clearance > 1.0, "retracted screens keep real clearance to the rear matrix wall")
```

`_rear_matrix_clearance()` 只统计局部 z < -35 的 `matrix_*` 组件（北面那一排），两侧矩阵墙不参与判定；屏组一侧取 `rear_screen_parts + rear_screen_chassis` 全部网格的 8 个角点，两边都换算到战斗台局部系比较。

战斗台专项：`PLATFORM_RESULT 147 checks / 7 failures`，`PLATFORM_MATRIX_CLEARANCE 5.67697143554688`（与探针 5.68 一致）。147 条是外扩前测试的原口径（北墙 -47.5、4 条侧墙射线），加上本轮这一条矩阵净空断言。7 项 FAIL 与历史基线逐字相同（增援源绑定、二阶段环绕取景、Boss 宝箱 5 项），本轮新增的矩阵净空断言 PASS，回退后的北墙 / 4 条侧墙射线断言恢复为外扩前口径并 PASS。

文档门禁 `check_documentation_contracts.py` 仍为既有 11 处断链与 `openpyxl` 缺失，无新增；`check_level_decoupling.py` violations 0；`check_asset_runtime_naming.py` 通过。

## 未执行 / 既有红项

- 战斗台专项仍需在 Windows 真渲染机上复跑一次。本机官方套件被 `data/level_plans/99` 投影漂移和 `verification_workspace.py` 清理异常挡住（HEAD 即如此），本轮只能用 headless 单场景跑。
- `tests/tooling/test_expedition_boss_ceiling_contract.py` 改前即红（仍按 Boss 房01 契约找 10 条 `ceiling_deck`），与本轮无关，未改判据。
- 回退后 `RoofSection2` 一并删除，屋顶遮光回到「-70…-50 由 `RoofSection1` 覆盖」的原始状态；矩阵墙退到 -50 正好落在该遮挡段的北缘，未新增漏光面。

## 回滚

本轮场景改动集中在两个 tscn：

```bash
git checkout HEAD -- \
  assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/f00_boss_room_02_static_layout.tscn
```

外壳墙 / 封口 / 黑幕 / 测试北墙断言若需恢复到 -95 或 -125，见前两份记录的「改动表」，或 `git revert` 本轮提交。
