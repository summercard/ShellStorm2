# 清房只认实体事实：存活账虚高不得堵住清房（2026-12-02）

## 业主报告

「远征00的 5 号房间，怪清理完成后，还需要去开门才会跳出命运卡。检查一下。」

## 定位结论

命运卡本身没问题 —— 它是清房（`_mark_room_cleared()`）的副作用，清房一旦成立，1 秒后必弹。
问题在**清房没成立**：玩家把怪打光，房间仍判「残余敌对信号」，直到去按一次门才忽然清房。

差异来自两条互不一致的判据：

| 入口 | 判「是否肃清」的方式 |
|---|---|
| 击杀链 `_resolve_room_enemy_departure()` | **只信** `_alive_by_room` 计数器（`> 0` 就 `return`） |
| 开门 / 重进房 `_repair_hostile_room_progress()` | **按节点重算**（`_enemy_nodes_by_room` + 在途预约），并覆盖写回计数器 |

计数器有七八个写者：刷怪、预约（召唤 / 分裂 / 招募 / 延迟出怪）、精英结算、读档回灌、波次清理……
任何一处少减一次，计数就永远回不到 0，而实体早就清空。于是：
击杀链永远判「还有残余」→ 房间不清 → 不弹卡；
去按门 → `_try_open_room_door()` → `_repair_room_progress()` → 按节点重算得 0 → 清房 → 弹卡。

这正好是业主描述的观感，也解释了为什么只有「怪特别多的房」（远征00 room_05 是 4 盒位 16 只、
含 CRT 复活/招募与自爆分裂）才稳定踩到：写者越多、越容易漏一次。

## 改法

1. **击杀链也按实体事实复核**（`Dungeon3D._resolve_room_enemy_departure()`）：
   计数器说「还有残余」时，不再直接 `return`，而是先调
   `_synchronize_room_clear_live_count()`（在途预约 + 未死节点）重算一次；
   重算仍 > 0 才真的拦住。这个函数本来就是**踩点遭遇房**清房时用的同一把尺子，
   现在两条清房入口共用一个判据，不会再出现「计数器说没清 / 节点说清了」的分裂。
2. **尸体不再算残余**（`_repair_hostile_room_progress()`）：CRT 怪死后节点会留着播碎屏演出
   （`Enemy3D._commit_death()` 的 `crt_death` 分支在 `killed.emit` 之后直接 `return`，不 `queue_free`），
   那时存活账早已减过。修复路径若还按节点计一次，房间会永远差一只、永远不清房 —— 对称的另一个坑。
   现在两条判据都跳过 `ai_state == "dead"`。

## 验收

新增 `tests/verification/verify_room_clear_counter_desync.tscn`：进远征00 `room_05`，
把 `_alive_by_room` 人为打高 3（模拟任意来源的漏减），走真实击杀链（`take_damage` →
死亡预警 / CRT 复活 → `killed.emit`），断言：

- 实体清空后房间必须清房（不看计数器）；
- 清房后计数器被重算回 0；
- 清房后命运卡必须入队或已开过。

**先证伪再修**：把修复临时退回旧写法，用例输出 **8 项 / 3 失败**：

```
ROOM_CLEAR_DESYNC_FAIL 实体已清空但房间没清房（计数虚高把清房堵住了 —— 业主报的 bug）
ROOM_CLEAR_DESYNC_FAIL 清房后存活账没有被重算回 0，仍是 3
ROOM_CLEAR_DESYNC_FAIL 清房后命运卡既没入队也没开过（怪物清理完必须弹购买页）
```

恢复修复后 **8 项 / 0 失败 / 退出 0**。

同时把 `verify_expedition_level00_flow` 里两条 2026-12-02 箱子改造遗留的旧断言改掉
（「清房前不许有箱」「清房后必出现箱」→「进房最多 1 只」「清房前后数量不得变化」）。

| 用例 | 结果 |
|---|---|
| `verify_room_clear_counter_desync`（新增） | 8 项 / 0 失败 / 退出 0 |
| `verify_expedition03_clear_drop_rooms` | 41 项 / 0 失败 |
| `verify_expedition01_flow_integration` | 531 项 / 0 失败 |
| `verify_expedition_level00_flow` | **10 间房全绿 / 退出 0**（同时把两条箱子旧断言改成点位制口径） |
| `--import` 全量编译 | 零 SCRIPT ERROR / Parse Error |

未做：真实跑图复现（业主那次的漏减来源仍未知，本改动让**任何**来源的漏减都不再堵住清房）；
CRT 自爆/招募的高频组合下的长时间压力跑。

## 相关文件

```
I:\工作项目\shellstrom2\ShellStorm2\src\world3d\Dungeon3D.gd
I:\工作项目\shellstrom2\ShellStorm2\tests\verification\verify_room_clear_counter_desync.gd
I:\工作项目\shellstrom2\ShellStorm2\tests\verification\verify_expedition_level00_flow.gd
```
