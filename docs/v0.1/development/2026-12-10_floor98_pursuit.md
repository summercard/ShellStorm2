# 98F 叙事固定关卡「接战追击」修复记录（2026-12-10）

FeatureID：`ENEMY-AI` / `WORLD-PLAN`。工程 `0.1.0`。
设计口径已写回 [主线开场重制 §9.1](../design/主线开场重制_99F至98F.md)。

## 1 报障与复述

业主附 98F 门厅截图（红框圈出两只小僵尸）：「98层这里的两个小僵尸会过不来」。

追问后确定形态是**「会走一段然后停住」**——不是一步不动，也不是走到了但打不到。
这一句把方向从「几何/寻路」直接分到了「状态」。

## 2 先排除的三条（都不是原因）

| 猜测 | 实测 | 结论 |
|---|---|---|
| 导航面没覆盖它们脚下 | 门厅导航面 472 个多边形，AABB X∈[-7.0,6.5] Z∈[-6.5,6.5]；三只到面最近点偏差 **0.08 m** | 否 |
| 路径不通（门洞/墙挡住） | 三只到「东门内侧 / 房心 / 西门内侧」`map_get_path` 全部连通（3~30 点，终点误差 0.03 m） | 否 |
| 有隐形挡体 / 台阶 | 0.10→1.00 m 逐高度射线只命中玩家本体；房内 0.5 m 网格地面高度整片 **0.00**（0.91 那些读数是僵尸自身碰撞盒） | 否 |
| `narrative_stationary` 没释放 | P5 收口后三只全 `false`，`runtime_ai=true`，`ai_state=chase` | 否 |

真实开档流程（P1→P5）跑完再取样 6 s，三只位移 **9.6~10.1 m**，全部贴到玩家身上。
也就是说：**在 headless 里它们是会追的**。差异只能来自感知参数对光照/距离的依赖，
而 headless 无渲染光态 —— 这正是漏掉它的原因。

## 3 根因

98F 四房的 `encounter` 从未声明 `monster_ai`，于是全部走 `MonsterAIManager` 的全局常量：

- 暗视野 `MonsterVisionSystem3D.DARKNESS_VISION_RANGE = 8.5 m`；
- 失目标记忆 `MEMORY_DURATION_MSEC = 1.15 s`；
- `pursuit_range_m` 缺省 `0` ⇒ `_pursuit_memory_msec()` 返回 0 ⇒ **扩展追击整条关闭**
  （`_confirm_combat_contact` 直接 return，连记录都不写）。

门厅 15×15，玩家从东门进、怪在西侧墙边 → 直线 11~12 m，**已在暗视野之外**。
P5 释放时 `set_hunt_target(..., 5000)` 给的 5 s 事件猎杀能把它们推动几米，
但 `hunt_contact` 在决策里早于视觉、且**不建立追击记录**；5 s 一到，
既看不见（>8.5 m）、又没记忆（>1.15 s），决策落回 `unaware` —— 站着不动。

这正是业主说的「走一段然后停住」。

## 4 改法

`Block00MasterOfficeLayout3D.NARRATIVE_ROOM_AI`，四间叙事房统一挂到
`encounter.monster_ai`，数值与 `Floor97Encounter3D.CORRIDOR_AI` **逐值相同**：

| 键 | 值 | 作用 |
|---|---|---|
| `vision_range_dark_m` | 16.0 | 暗处初见距离（覆盖 15 m 房间） |
| `vision_range_artificial_m` | 20.0 | 灯下初见 |
| `vision_range_sunlight_m` | 21.0 | 日光下初见 |
| `proximity_awareness_m` | 6.0 | 背后贴脸的近感 |
| `engage_distance_m` | 22.0 | 可起战距离 |
| `pursuit_range_m` | 42.0 | 接战后可持续跟踪的最大距离 |
| `pursuit_memory_sec` | 20.0 | 失去通视后记忆多久 |
| `ally_combat_radius_m` | 5.0 | 同伴接战通报半径 |

消费点仍是框架既有的 `Dungeon3D._apply_room_monster_ai()`（生成 / 恢复两路都过），
**没有新增运行时代码路径**，也没有第二份房间名单。

`LevelPlanValidator._validate_monster_ai()` 补两条牙：键名必须在被真正读取的 9 个之内
（拼错不会报错、只会静默回退常量 —— 就是这次的形态），值必须是有限正数。

## 5 口径边界（没放松的东西）

- 玩家**真的跑出房间**仍会清追击锁：`_target_is_legal(..., require_room=true)` 要求
  `_current_room_id == enemy.room_id`，这条没动。
- 42 m / 20 s 之外仍放弃，不做无限追击。
- 只改了 98F 这一层的四间叙事房；97F 长廊本来就是这组参数，其它关卡逐字不变。

## 6 验收

新增 `tests/verification/verify_floor98_pursuit.gd`（已注册 `core`）：

```
verify_floor98_pursuit_OK checks=48 failures=0
```

覆盖：四房 `monster_ai` 逐值、参数真的落到生成出来的怪身上
（`enemy_data.monster_ai` 存在，不是只写在编成表里）、
`_pursuit_memory_msec = 20000`、确认目标后追击锁指向玩家、
3 s 内不丢锁且剩余有效期始终 ≈20 s、追击期间持续逼近（3.14 m → 1.90 m）。

### 探针踩过的两个坑（写给以后）

1. **P5 的 `hunt_contact` 窗口内不会有追击记录**。它优先于视觉，且如实报告
   "没看见你，只是知道你在哪"。探针若在 5 s 内查 `pursuit_target_instance_id`，
   必然读到 0 —— 会误判成实现没生效。
2. **"传到墙后验 `pursuit_memory`" 这个夹具做不干净**。headless 里把玩家挪出房间，
   `_target_is_legal(require_room)` 会同时失效，测到的就变成"跨房该不该放弃"
   （另一条既有契约）。最终改成盯"追击锁持续刷新 + 距离持续缩小"，
   这才是业主报障的那件事。

## 7 未做

- 真机复看（需要业主再走一次 98F 门厅，确认两只小僵尸会一直贴上来）。
- `verify_block00_facilities`（manual，需真实渲染）未跑。
- 未做帧级性能对比：本次只加感知参数，不涉及生成/绘制路径。
