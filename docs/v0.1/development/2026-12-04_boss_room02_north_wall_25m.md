# Boss 房02 北墙再退 25 m 与整套封口（远征01／99 共用，2026-12-04）

> **本记录已回退**（2026-12-04 15:30）。业主看过过场视频后指出穿模真因是屏组后方的**北面矩阵墙**没有跟着移动，外壳墙加深对该症状无效。`外壳_后墙`、`NorthShellClosure` 追加舱段、`RoofSection2`、两关黑幕边界与本轮测试改动均已恢复到 `d8ea7a983^`（墙 -70）。现行口径见 [Boss 房02 北面矩阵墙北移 9.9 m](2026-12-04_boss_room02_matrix_wall.md)。

## 业主口径

> 「看一下远征01的boss房间的布局，最北面的墙壁，就是战斗台那边的，往后再挪25米，其他地方要一起封起来，因为boss二阶段显示器往后挪到时候会穿到墙壁里去。你看不会穿模就可以了。」

四条硬要求：

1. 北墙（战斗台后方、三巨屏背后那面）从 z=-70 m 再向北 25 m；
2. **同时**把侧墙、底面、顶面一起续上，不留任何缺口；
3. 目的：二阶段屏组后撤时不穿模；
4. 验收口径就是「不穿模」，不看别的。

## 现场尺寸（改前实测）

| 项 | 数值 |
|---|---|
| 北墙（覆写后） | 世界 z=-70，内表面 -69.6 |
| 三巨屏 + 巨屏机箱最北面几何（原位） | z≈-36.42 |
| 屏组后撤量 `rear_screen_travel` | 6.0 m（`Vector3.FORWARD`，向 -Z） |
| 后撤后最北面几何 | z≈-42.42 |
| 到旧墙内表面净空 | **27.18 m** |

即按 6 m 后撤量，旧墙本来就够。业主仍要求再退 25 m（二阶段屏组的后撤量后续还要放大），本轮按 25 m 落地，并把净空写成可复跑的断言。

## 改了什么

只改**共享完整场景** `assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/f00_boss_static_layout.tscn`：

| 位置 | 改动 |
|---|---|
| `BossRoom02/Components/外壳_后墙` | 覆写 z 由 `-70` → `-95`（80×72 m 整面墙，厚度 0.8 m，内表面 -94.6） |
| `NorthShellClosure` | 原 4 个舱段（-52.5…-67.5）后追加 `Bay5…Bay9`（-72.5…-92.5），每段 46 件：东西 5m 通高墙 7+7、底面 `floor_base_5m` 16、顶面 16 |
| `RoomRoof` | 新增 `RoofSection2`（z=-82.5，遮光盒 80×0.4×25，视觉 `ceiling_deck_5m` z 向 ×5），把顶部遮光/遮挡从 -70 补到 -95 |
| 场景头 | `load_steps` 12 → 13（多一个 `BoxShape3D_room_roof_2`） |
| `scenes/ExpeditionLevel01_3D.tscn`、`scenes/ExpeditionLevel99_3D.tscn` | `room_view_curtain_bounds` 的 `boss` 项由 `AABB(-40,-36.4,-70,80,72.8,120)` 改为 `AABB(-40,-36.4,-95,80,72.8,145)`，让黑幕（FlowViewWalls）跟着新墙走；两关共用同一份场景，必须同改 |

合计 +230 个墙/板实例 + 3 个屋顶节点。围护连续性：9 个舱段覆盖 z=-50…-95，每 5 m 一段，段间无缝；末段 -92.5 的 5 m 与墙厚 0.8 m 在 -95 处交叠。

**没有动**：房间基础布局（boss_room_B v027、652 实例、46 组件）、一体走面 `boss_room_02_walk_surface.tscn`、`walkable_navigation_polygons`、关卡逻辑足迹 80×100 m、灯光、首领与屏组脚本、`rear_screen_travel = 6.0`、端口与门位。扩展部分是纯围护，不新增走面，玩家进不去。

99 的 `room_instances/99/f00_boss_static_layout.tscn` 是 5 行的薄引用壳，两关照旧共用同一份场景，改动同步生效——这与「01/99 必须解析到同一路径」的既有断言一致。

## 改后实测（Godot 4.7.2 headless 读正式场景）

```
PROBE_WALL            O=(0,-36,-95)
PROBE_WALL_FACE       -94.6
PROBE_REARMOST_RETRACTED  -42.42   # 屏组后撤 6m 后的最北面几何
PROBE_CLEARANCE       52.18       # 到北墙内表面
PROBE_CLOSURE         walls=126 floors=144 covers=144 z=[-52.5…-92.5]（9 段）
```

穿模结论：后撤到位的屏组最北面 -42.42，墙内表面 -94.6，**净空 52.18 m**；即便后撤量从 6 m 放大到 58 m 也不会碰墙。

## 验收改动

`tests/verification/verify_expedition01_platform_sentinel.gd`（战斗台专项）：

- 北墙判定从局部 `-47.5` 改为 `-72.5`（= 世界 -95 - 战斗台 -22.5），穿墙射线改为局部 `-70 → -76`；
- 侧墙射线从 4 条扩到 9 条（局部 -30/-35/-40/-45/-50/-55/-60/-65/-70，覆盖全部舱段）；
- 新增底面 / 顶面封口射线（局部 x=0, z=-67.5 上下各一条）。**不放在 z=-90**：末段舱段最北是转角臂 + 顶板，中缝处没有几何，从 y=±37 打进去会空过——放在 z=-67.5 才命中 `返回` 可见段；
- 新增 `_rear_screen_clearance()`：屏组三块屏 + 三台机箱的真实网格 AABB 八个角换算到战斗台局部系取最北 z，与北墙内表面比较，要求 > 1 m。**不用世界 z 直比**——布局根会按本局门向整体旋转，`fight.to_local()` 才是地板坐标系。实测打印 `PLATFORM_REAR_CLEARANCE 52.18`。

## 改前 / 改后对照（同一份测试，只换场景）

为确认「不穿模」不是靠改判据改出来的，把 3 个场景文件临时还原到 HEAD（备份在 `/tmp/boss_baseline/`），在全新 `HOME=/tmp/ssverify-base2` 下用**同一份**（已改过的）测试跑基线，跑完再恢复：

| 运行 | 断言数 | FAIL | `PLATFORM_REAR_CLEARANCE` |
|---|---|---|---|
| 改前基线（北墙 z=-70） | 153 | **14** | 27.177 m |
| 改后（北墙 z=-95） | 153 | **7** | 52.177 m |

两组 FAIL 求差，**恰好**是本轮新增 / 改判的 7 条，全部由红转绿：

```
moved north wall retains its own actual collision
both wall returns at z=-50.0 / -55.0 / -60.0 / -65.0 / -70.0
deep extension floor and ceiling stay sealed
```

说明判据有判别力：旧场景上这 7 条确实报红（旧墙在 -70，-95 的墙不存在、-50…-70 的侧墙返回段也不存在），新场景上全部转 PASS。

剩下的 7 条 FAIL 改前改后**逐字相同**，与北墙无关，不是本轮引入：

| FAIL | 性质 |
|---|---|
| `running encounter shares the 01 reinforcement source` | 敌人增援源绑定，既有红项 |
| `wide orbit crosses the platform axis and keeps all four deck corners in frame` | 二阶段环绕相机取景，既有红项 |
| `reward chest is fixed at the supported platform center` 等 5 条 | Boss 宝箱落位 / 交互 / 开箱 / 稀土钥匙 / 安全返回信标，既有红项 |

另注：`retracted screens keep real clearance to the north wall` 在改前基线里就已经是 PASS（27.18 m），它的作用是**锁住**这个净空不再退化（谁把 `rear_screen_travel` 放大到 >58 m、或把屏组往后摆，就会红），不是本轮才被修好的项。

## 未执行 / 既有红项

- 本机（macOS）跑不了官方套件：preflight 报 `data/level_plans/99/level_plan.json` 投影漂移（HEAD 即如此）、`verification_workspace.py` 清理时报 `st_file_attributes`。本轮用 headless 单场景探针量几何；**战斗台专项需在 Windows 真渲染机上复跑**。
- 改房间 TSCN 后按规范应跑 `verify_chest_spot_prefab`；Boss 房没有手摆 `ChestSpot3D`（Boss 箱由清房结算在平台中心生成），本轮未跑该用例，留给整房回归。
- `tests/tooling/test_expedition_boss_ceiling_contract.py` 在改前即红：它仍按 Boss 房01（50×40）契约找 10 个 `ceiling_deck_NN`，而该路径早已被 Boss 房02 接管。与本轮无关，未借机改判据。
- 文档契约门禁改前改后同为既有 11 处断链 + `openpyxl` 缺失，本轮无新增断链。

## 回滚

单文件：`git checkout -- assets/.../expedition_01/f00_boss_static_layout.tscn`（另加本记录的测试与两处设计文档句子）。没有生成器会重写这份 TSCN，v027 归并脚本只重写基础房，不碰覆写文件。
