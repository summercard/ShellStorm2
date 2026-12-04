# Boss房02 穿模真因：矩阵墙没跟着屏组走（2026-12-04 15:45）

## 结论
二阶段「屏组后撤穿模」不是外壳墙深度问题。屏组沿 -Z 退 6 m 到 z=-42.42，但**屏组后方的北面矩阵墙**是纯静态美术，停在 -39.60…-40.65（横向桥架正面 -38.10），屏组直接穿进去约 2.3 m。前两轮把 `外壳_后墙` 从 -70 加深到 -95 / -125 对症状完全无效，已全部回退到 `d8ea7a983^`（墙 -70、4 段封口 184 件、无 `RoofSection2`、黑幕 -70/120）。

## 现在的落点
- 北面矩阵整排北移 9.9 m（只改 `transform` 的 origin.z）：`matrix_bay_5m` 52 件 → -49.5…-50.55、`matrix_bus_5m` 26 件 → -48.5…-49.55、`matrix_foundation_5m` 13 件跟随，三条缆束 `cables_*` → ≈-53 继续贴墙背。
- 东西两侧矩阵墙 `后方矩阵模块_121…_152`（x=±33.5）**不动**，是业主明确口径。
- 净空 **+5.68 m**（改前 -2.3 m），按矩阵墙最靠南实体面（桥架 -48.10）算，不按舱体中心。
- 节点命名：北面那批是 `后方矩阵模块_043…_120`、`矩阵横向连接桥架_057…_120`、`井底延伸_后方矩阵模块_043…_055`，都在 `f00_boss_room_02_static_layout.tscn` 的 `Components` 下。按 `metadata/slug`（`matrix_*`）+ 局部 z<-35 筛最稳，别按名字数字范围筛。

## 回归守卫
`tests/verification/verify_expedition01_platform_sentinel.gd` 的 `_rear_matrix_clearance()`：只统计局部 z<-35 的 `matrix_*`（两侧不参与），屏组侧取 `rear_screen_parts + rear_screen_chassis` 全部网格 8 个角点，换算到战斗台局部系后要求 >1 m。打印 `PLATFORM_MATRIX_CLEARANCE`。

## 本机读数
`PROBE_SHELL_WALL -70` / `PROBE_CLOSURE_SEGMENTS 184` / `PROBE_MATRIX front_z=-48.10 back_z=-51.49` / `PROBE_REAR_RETRACTED -42.42` / `PLATFORM_MATRIX_CLEARANCE 5.67697143554688` / `PLATFORM_RESULT 147 checks / 7 failures`（7 项与历史基线逐字相同）。

## 坑
- 在 Godot 编辑器里看这个场景时，矩阵模块在**被实例化的基础房** `f00_boss_room_02_static_layout.tscn` 里；改了它要 File > Reload Scene 才会刷出来。
- `ps`/`pgrep` 在沙箱里不可用，别指望用它找编辑器进程；用 `open -n -a /Applications/Godot.app --args --editor --path . res://<scene>` 直接开。
- `check_asset_runtime_naming.py` 退出 1：`bunny01` v022/v023/v024 下 3 个 `.glb.import`（2026-10-11 的孤儿文件）不在债务快照里，与本次场景改动无关。
