# Boss 房02 北墙再退 30 m（-95 → -125）与 15 段整套封口（2026-12-04 第二轮）

> **本记录已回退**（2026-12-04 15:30）。业主看过过场视频后指出穿模真因是屏组后方的**北面矩阵墙**没有跟着移动，外壳墙加深对该症状无效。`外壳_后墙`、`NorthShellClosure` 追加舱段、`RoofSection2`、两关黑幕边界与本轮测试改动均已恢复到 `d8ea7a983^`（墙 -70）。现行口径见 [Boss 房02 北面矩阵墙北移 9.9 m](2026-12-04_boss_room02_matrix_wall.md)。

## 业主口径

> 「我看了墙壁，还是不够，再往后挪 30 米。然后录制个视频给我看看」

第一轮（见 [北墙再退 25 m](2026-12-04_boss_room02_north_wall_25m.md)）把北墙从 z=-70 退到 -95、净空 52.18 m。业主看过实际场景后判定仍不够，本轮在 -95 基础上**再退 30 m 到 -125**，围护继续整套跟进，并把二阶段过场录成视频。

## 改前 / 改后

| 项 | 第一轮后 | 本轮后 |
|---|---|---|
| `外壳_后墙` 覆写 z | -95（内表面 -94.6） | **-125（内表面 -124.6）** |
| `NorthShellClosure` 舱段 | 9 段（-52.5…-92.5） | **15 段（-52.5…-122.5）** |
| 封口实例 | 414（126 墙 / 144 底 / 144 顶） | **690（210 墙 / 240 底 / 240 顶）** |
| `RoomRoof/RoofSection2` | z=-82.5，80×0.4×25 | **z=-97.5，80×0.4×55**（覆盖 -70…-125） |
| 两关 `room_view_curtain_bounds` boss 项 | `AABB(-40,-36.4,-95,80,72.8,145)` | **`AABB(-40,-36.4,-125,80,72.8,175)`** |
| 屏组后撤 6 m 后净空 | 52.18 m | **82.18 m** |

## 改了什么

仍只改共享完整场景 `expedition_01/f00_boss_static_layout.tscn`：

| 位置 | 改动 |
|---|---|
| `BossRoom02/Components/外壳_后墙` | 覆写 z 由 `-95` → `-125` |
| `NorthShellClosure` | 依 `Bay9` 整段复制出 `Bay10…Bay15`（z=-97.5 / -102.5 / -107.5 / -112.5 / -117.5 / -122.5），每段 46 件：东西 5m 通高墙 7+7、底面 `floor_base_5m` 16、顶面 16 |
| `RoomRoof` | `RoofSection2` 的 z 由 -82.5 → -97.5，视觉 `Deck` z 向缩放 5 → 11，遮光盒 `BoxShape3D_room_roof_2` 由 `(80,0.4,25)` → `(80,0.4,55)`，把顶部遮挡一直补到新墙 |
| `scenes/ExpeditionLevel01_3D.tscn`、`scenes/ExpeditionLevel99_3D.tscn` | `room_view_curtain_bounds` 的 `boss` 项同步到 -125 / 175 |

合计 +276 个墙/板实例（6 段 × 46），节点 452 → 728，行 1570 → 2483。围护连续性：15 段每 5 m 一段覆盖 z=-50…-125，末段 -122.5 的 5 m 与墙厚 0.8 m 在 -125 处交叠。

**没有动**：v027 基础房（46 组件 / 652 实例）、一体走面、导航多边形、80×100 逻辑足迹、灯光、首领与屏组脚本、`rear_screen_travel = 6.0`、端口与门位。扩展段是纯围护，无走面，玩家进不去。

## 实测（Godot 4.7.2 headless 读正式场景）

```
PROBE_WALL            O=(0,-36,-125)
PROBE_WALL_FACE       -124.6
PROBE_REARMOST_RETRACTED  -42.42
PROBE_CLEARANCE       82.18
PROBE_CLOSURE         walls=210 floors=240 covers=240
                      z=[-52.5,-57.5,-62.5,-67.5,-72.5,-77.5,-82.5,-87.5,
                         -92.5,-97.5,-102.5,-107.5,-112.5,-117.5,-122.5]
```

穿模结论：屏组后撤到位的最北面 -42.42，墙内表面 -124.6，**净空 82.18 m**；后撤量放大到 88 m 仍碰不到墙。

## 验收

战斗台专项 `tests/verification/verify_expedition01_platform_sentinel.gd` 同步判据：

- 北墙局部判定 `-72.5` → `-102.5`（世界 -125 − 战斗台 22.5），穿墙射线 `-100 → -106`；
- 侧墙射线 9 条 → 15 条（新增 -75 / -80 / -85 / -90 / -95 / -100）；
- 底 / 顶封口射线仍取 z=-67.5（该段有可见封板），屏组净空断言不变（阈值 > 1 m）。

结果：`PLATFORM_RESULT 159 checks / 7 failures`、`PLATFORM_REAR_CLEARANCE 82.1769653320312`。

7 项 FAIL 与第一轮基线逐字相同，都是既有红项，与北墙无关：

```
running encounter shares the 01 reinforcement source
wide orbit crosses the platform axis and keeps all four deck corners in frame
reward chest is fixed at the supported platform center
player uses normal chest interaction
reward chest actually opens
01 chest grants the actual rare-earth key
01 call unlocks the real safe-return beacon
```

本轮新增/改判的 7 条墙体与封口断言全部 PASS（含 `z=-75…-100` 六条新射线），说明加深后的围护真的接上了。

## 二阶段过场录制

业主需要「看效果」，本轮新增录制探针 `tools/_boss_phase2_takeover_record.gd` + `.tscn`：

- **不伪造演出**：只把玩家送进正式 Boss 房、生成正式 Monitor002，再调 `PlatformSentinelEncounter3D.monitor_defeated()`（玩家打空 Boss 血后引擎回调的同一步）。此后 `_tick_takeover` 自己按 0.25 s 延迟 `NarrativeDirector.play("nar_main_032_platform_takeover", {priority: 32})`，镜头切换、屏组后撤、后臂抬升与砸击、大屏点火全部走正式 cue 链。
- **只录这一条**：起播前 `disarm` 全部自动触发；录制循环以 `active_id() != TAKEOVER` 收尾（TAKEOVER 收口后 Boss 房消费链会续播别的剧情，第一次录制就是这么把后半段录进来的）。
- **逐帧确定性**：用 `--write-movie` + `--fixed-fps 30` 出 PNG 序列，逻辑 delta 恒为 1/30，抓到的帧与剧本时间一一对应。**不按墙钟封顶**——PNG 写盘让真实帧率掉到个位数，按秒封顶会在 11.8 s 处截断，改成按逻辑帧（`MAX_SECONDS × 30`）封顶。
- 成片从 `PHASE2_START_FRAME` 之后裁掉场景生成期的黑屏，再由 ffmpeg 合成 mp4。

产物在工程外 `outputs/2026-12-04_boss_phase2_*/`，脚本与 `report.json` 记录起播帧号、逻辑帧数、屏组终态。

本轮实测：`PHASE2_START_FRAME 10`、`PHASE2_END_FRAME 888`、`frames=878`（29.27 s）、`rear=retracted`（屏组确认撤到位），PNG 序列 890 张，成片 `boss_phase2_takeover.mp4` 1280×720 / 30 fps / 29.30 s / 3.5 MB，音频取自 Movie Maker 同步录下的 `takeover.wav`。

**已知显示问题（非本轮引入）**：对白字幕在画面里是方块。项目没有内置中文字体（`assets/ui/fonts/` 只有 DSEG7 数码字体），`DialogueUI` 用的是 Godot 默认字体，没有 CJK 字形，正式游戏里同样如此。本轮没有顺手改产品字体，如需修另开一批。

## 未执行 / 既有红项

- 战斗台专项仍只在 macOS 上以 headless 单场景跑；官方套件被 `data/level_plans/99` 投影漂移（HEAD 即如此）与 `verification_workspace.py` 清理异常挡住，**需在 Windows 真渲染机复跑**。
- 录制用的是 macOS 真实渲染器，非 Windows 端；分辨率 1280×720，未做 1080p。
- `tests/tooling/test_expedition_boss_ceiling_contract.py` 改前即红（仍按 Boss 房01 契约找 10 条 `ceiling_deck`），未借机改判据。
- 文档门禁仍为既有 11 处断链 + `openpyxl` 缺失，本轮无新增；`check_level_decoupling.py` violations 0。

## 回滚

场景单文件：`git checkout -- assets/.../expedition_01/f00_boss_static_layout.tscn`（另加两关 TSCN、专项测试与两处设计句子）。回滚到第一轮状态可用 `.workbuddy` 外的 `/tmp/boss_25m/` 备份逐件覆盖。没有生成器会重写这份覆写文件。
