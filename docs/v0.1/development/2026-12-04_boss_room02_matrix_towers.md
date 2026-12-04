# Boss 房02 后方凸出塔随墙北移 9.9 m（2026-12-04 第三轮）

> 承接 [Boss 房02 北面矩阵墙北移 9.9 m](2026-12-04_boss_room02_matrix_wall.md)。第一轮只搬了 `matrix_*` 三类，
> 漏掉同一面墙上的六座机柜塔，业主看场景时指出「还有 5 根柱子还在这里，会穿过去」。

## 业主口径

「还有 5 根柱子还在这里，回穿过去。」——截图里红框圈的是屏组后撤路径上的立柱。

## 真因

`f00_boss_room_02_static_layout.tscn`（v027 基础房）里北面这一排除了矩阵舱体，还有一组
**`后方矩阵凸出塔_*`**，共 6 座，slug 分别是 `compute_tower_tall`（4 座）与 `compute_tower_stepped`（2 座）：

| 节点 | slug | x | 塔身高度 | 局部 y 范围 | 改前 z |
|---|---|---|---|---|---|
| `后方矩阵凸出塔_-1_0` | `compute_tower_tall` | -5 | 60.14 | -49.50 … +10.64 | -41.10 |
| `后方矩阵凸出塔_-1_2` | `compute_tower_tall` | -25 | 60.14 | -49.50 … +10.64 | -41.10 |
| `后方矩阵凸出塔_1_0` | `compute_tower_tall` | +5 | 60.14 | -49.50 … +10.64 | -41.10 |
| `后方矩阵凸出塔_1_2` | `compute_tower_tall` | +25 | 60.14 | -49.50 … +10.64 | -41.10 |
| `后方矩阵凸出塔_-1_1` | `compute_tower_stepped` | -15 | 55.64 | -44.50 … +11.14 | -41.80 |
| `后方矩阵凸出塔_1_1` | `compute_tower_stepped` | +15 | 55.64 | -44.50 … +11.14 | -41.80 |

这 6 座塔从井底一直穿到甲板上方 10.6～11.1 m，屏组后撤的高度区间（y ≈ 2.1…9.1）正好在它们的塔身里。
它们的 slug 不是 `matrix_`，第一轮的批量筛选按 slug 匹配，整批漏掉了。

改前实测（Godot 4.7.2 headless 读正式场景，`BossRoom02` 局部系）：

```
塔身南面（最靠屏组的一面）  tall -38.48 / stepped -38.83
屏组后撤 6 m 后北面          -42.42
重叠深度                     tall 3.94 m / stepped 3.59 m   ← 就是穿模
```

## 改动

`f00_boss_room_02_static_layout.tscn` 里这 6 个节点，`transform` 的 origin.z 各 **-9.9**（与矩阵墙同一位移量），
基向量与 metadata 全不动，共 6 行：

| 节点 | 改前 z | 改后 z |
|---|---|---|
| `后方矩阵凸出塔_±1_0` / `±1_2` | -41.10 | **-51.00** |
| `后方矩阵凸出塔_±1_1` | -41.80 | **-51.70** |

用同一位移量而不是各自对齐，是为了保持原本的分层关系：凸出塔原本就贴在矩阵舱体前沿再往前 0.1～1 m，
跟着墙一起退，塔与墙、塔与桥架的相对位置和 v027 完全一致，不会陷进墙里也不会凸到通道里。

改后：

```
塔身南面                    tall -48.38 / stepped -48.73
矩阵横向桥架南面            -48.10          ← 全组最靠南
屏组后撤到位北面            -42.42
净空（对桥架）              5.68 m
净空（对塔）                5.96 m
```

## 验收

把守卫从「矩阵墙」扩展成「后方墙组」：

```gdscript
# tests/verification/verify_expedition01_platform_sentinel.gd :: _rear_matrix_clearance()
var is_rear_wall := slug.begins_with("matrix_") or str(part.name).begins_with("后方矩阵凸出塔")
```

只统计局部 z < -35 的件，东西两侧矩阵墙照旧不参与。同一份测试、只换塔位，判别力实测：

| 运行 | 断言数 | FAIL | 净空断言 |
|---|---|---|---|
| 塔回原位（z=-41.1） | 147 | **8** | FAIL |
| 塔北移后（z=-51.0） | 147 | **7** | PASS，`PLATFORM_MATRIX_CLEARANCE 5.67697143554688` |

多出来的那 1 项正是 `retracted screens keep real clearance to the rear wall assembly`；余下 7 项与历史基线逐字相同
（增援源、二阶段环绕取景、Boss 宝箱 5 项）。

## 未执行 / 既有红项

- 战斗台专项仍需 **Windows 真渲染机**复跑：本机 macOS 的官方套件被 `data/level_plans/99` 投影漂移与
  `verification_workspace.py` 清理异常挡着（HEAD 即如此），这里只能 headless 单场景跑。
- `check_asset_runtime_naming.py` 退出码 1：`bunny01` v022/v023/v024 下 3 个 2026-10-11 的孤儿
  `.glb.import` 不在债务快照里，与场景无关。
- 井底还有 `高层计算机塔_022`（z=-42.5）等件位于后撤通道内，但塔顶只到 y≈-7.9，在甲板以下，不参与判定。

## 回滚

```bash
cp /tmp/boss_towers_before.tscn \
  assets/art/environments/tower_zones/expedition/runtime/room_instances/expedition_01/f00_boss_room_02_static_layout.tscn
```

或 `git revert` 本提交（只动 6 行 transform 与测试里的一个筛选条件）。
