# 清房命运卡改为「怪物清理完」才弹（2026-12-02）

## 业主口径

「我测了一下，命运卡出现的时机跟着房间的逻辑走，每间房间的机制不一样。有部分房间是在开门的那一下判定过关，很奇怪。修复一下，统一成怪物清理后弹出命运卡购买界面。」

## 问题在哪

命运卡的排队条件写的是 `room.cleared`，而 `cleared` 在**每种房型上成立的理由都不一样**：

| 房型 / 机制 | `cleared` 是什么时候成立的 |
|---|---|
| 触发盒房（`spawn_placements`） | 最后一波的第 N 只怪死亡 → `_on_enemy_killed()` → `_mark_room_cleared()`（正确时机） |
| 踩点遭遇房（`encounter.trigger = door_entries`，远征01 的 5 间） | Director 报 `completed` → `_try_settle_encounter_room_clear()`（正确时机，且与倒计时无关） |
| 无编排战斗的内容房（远征03 多数房） | **进房就放行**：`_commit_room_waves()` 收到空波次 → `_mark_room_cleared()` |
| 波次账已建立、场上已无怪、但击杀链被拦住（撤离拦截 / 遭遇进行中标记） | **开门那一下**：`_try_open_room_door()` → `_repair_room_progress()` → `_repair_hostile_room_progress()` → `_mark_room_cleared()` |
| 和平区 / 空 Boss 房 / 刷怪失败兜底 | 进房即放行 |

于是玩家看到的是「命运卡跟着每间房的机制走」：有的房一推门就弹一张（根本没打怪，或者刚打完走出去又推回来），有的房要开门才补上。

另有一个独立的观感问题：`_on_room_entered()` 在已清房上 `call_deferred("_open_room_clear_fate_offer", room)` —— **直接开窗、不等待**。玩家清完最后一波后 1 秒内推门离开，排队在 `_tick_pending_clear_fate_offer()` 里被 `_forget_clear_fate_offer()` 丢掉，凭据又没认领；下次推回这间房时立刻弹，看上去就是「开门那一下判定过关」。

## 改法

1. **新账 `_room_combat_engaged`（房 id → true）**：只在 `_spawn_enemy_batch()` 真正**实到**至少一只 `_counts_for_room_clear()` 的怪时写。延迟出怪在到点重入本函数时同样记账；只出精英、只出不计入清房的实体都不写。
2. **`_room_had_combat()` 只读这本账**，不再拿 `cleared`、`spawn_placements` 反推。清房卡的三处入口全部改用它：
   - `_mark_room_cleared()` 的入队分支；
   - `_open_room_clear_fate_offer()` 的开窗判断（原判据 `spawn_placements.is_empty()` 会误伤踩点遭遇房：它们没有盒位却满房是怪，被判成空房一辈子不弹）；
   - 新增 `_resume_room_clear_fate_offer()`（进房补投）。
3. **进房补投改排队 1 秒**：`_on_room_entered()` 不再直接开窗，改为排队走 `_tick_pending_clear_fate_offer()`，与清怪当场同一条倒计时。
4. **排队不再因为走出房间而丢弃**：滴答只推进「当前房那一条」，其它房间冻结等待；房间已被释放才出队。玩家清完立刻出门 → 卡留在队里 → 回来接着走完剩下的时间，弹窗仍只发生在清怪的那间房。
5. **队列滴答不再只看队首**：原实现 `_pending_clear_fate_offers[0]` 一旦不满足条件就会把后面所有房间的卡堵死；现在扫描全部条目，只处理当前房。
6. **存档兼容**：房间快照新增 `combat_engaged`；旧档缺该键时在 `_restore_room_runtime_state()` 按「已清 + 盒位/建过波次/踩点触发区」反推一次写进账，之后只认账。

## 行为矩阵（改后）

| 情形 | 排队？ | 说明 |
|---|---|---|
| 战斗房最后一只怪倒下 | ✅ | 1 秒后弹 |
| 踩点遭遇房「到点 + 场上清零」 | ✅ | Director `completed` 后 1 秒 |
| Boss 阵亡且增援清完 | ✅ | 首领本体的实到记账覆盖 |
| 无编排战斗 / 空波次 / 和平区 | ❌ | 从没出过算清房的怪，不弹 |
| 刷怪失败兜底放行 | ❌ | 同上 |
| 事件终端单独结算（未附带战斗） | ❌ | 事件房不给清房卡；带战斗的事件房等战斗清完 |
| 清完 1 秒内走出房间 | ✅（冻结） | 回到该房后走完剩余时间再弹 |
| 读档时该房已清且凭据未认领 | ✅ | 进房排队 1 秒补投 |

## 顺带修掉的两处旧口径

1. **旧档迁移把「首枪保底」整段抹掉了**。`_migrate_legacy_clear_drop_plans()` 原本 `config.erase("room_overrides")`，
   而远征01 `room_02` 的 `chest_chance = 1.0` 正是首枪保底的载体 —— 抹掉后旧档在 room_02 掷到 `none`，
   保底永久丢失。现在只剥退役/会凭空加奖励的键（`fate_card_chance`、`fate_common_offer`、`grants`、`additional_weapon`），
   保留 `chest_chance` / `mimic_chance`。
2. **陈旧调用**：`verify_expedition01_flow_integration` 里的 `_ensure_room_clear_drop()` 已随「清房不再掉普通箱」退役，
   改为 `_ensure_room_spot_chest()`（旧档冻结的 `kind == "chest"` 计划仍由它走同一条 `_apply_clear_drop()`）。
   同一条用例里「清房必落箱」「旧箱必给 30% 命运凭据」「清房小包双发」等旧断言一并按新口径改写。

## 验收

| 项 | 结果 |
|---|---|
| `--import` 全量编译 | 零 `SCRIPT ERROR` / `Parse Error` |
| `verify_expedition03_clear_drop_rooms` | **41 项 / 0 失败 / 退出 0**（新增「没出过算清房的怪的房清房后不得入队」反向断言） |
| `verify_expedition01_flow_integration` | **531 项 / 0 失败 / 退出 0**（原 16 条旧口径断言全部改写：清房不再落箱、旧箱不再给命运凭据、首枪保底不再被迁移抹掉） |
| `verify_chest_reward_service` | 退出 0 |
| `verify_chest_appear_fx_prompt` | 退出 0（上一轮光柱改动，未受影响） |
| 解耦门禁 / 文档契约 | violations 0；文档仍 11 条既有断链、无新增 |

**一处既有红（与本改动无关）**：`verify_encounter_trigger_room_flow` 仍失败 3 条。
它把 `room_03` 当作「有限波、无总截止」的样板房断言（`duration_sec == 0`、`dropped == 0`），
而 `room_03` 在 2026-11-17 之后是 `40 秒限时 + close_dispatch_and_clear + repeat_last_stage`。
数据文件与本用例均未在本次改动中修改，属该房语义升级遗留的用例漂移。

未做：真实跑图逐房确认弹窗节奏；远征01 五间倒计时房的实机手感；「清完立刻出门再回来」的实机复现。

## 相关文件

```
I:\工作项目\shellstrom2\ShellStorm2\src\world3d\Dungeon3D.gd
I:\工作项目\shellstrom2\ShellStorm2\tests\verification\verify_expedition03_clear_drop_rooms.gd
I:\工作项目\shellstrom2\ShellStorm2\docs\v0.1\design\战斗奖励与物品流转设计.md
I:\工作项目\shellstrom2\ShellStorm2\docs\v0.1\09_技术施工_存档结算与复活.md
```
