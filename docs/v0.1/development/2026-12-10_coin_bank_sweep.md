# 归航入账改为「惩罚先判、进基地即转」

日期：2026-12-10；记录ID：`2026-12-10_coin_bank_sweep`；功能ID：`RUN-BANK`；工程版本：0.1.0。
设计依据与修订：[基地经济与存档结算设计](../design/基地经济与存档结算设计.md) r3「归航入账与数字滚动」；前序记录 [2026-12-09 归航入账与滚动](2026-12-09_coin_bank_roll.md)。代码基线：工作区（提交后补）。

## 变更与原因

**业主口径（2026-12-10）。** 原实现把入账条件挂在"结算成功"上；业主要求改成两段判断：

1. **惩罚先判**：死亡、中途退出仍在战局内按原规则清空局内金币，惩罚机制不变。
2. **入账后判**：玩家**但凡任何情况下进入 99F 基地**，身上还有局内金币就整笔转进全局账户 —— **没有其它条件**。

**实现差异（三处）。**

| 位置 | 改动 |
|---|---|
| `Dungeon3D._forfeit_run_coins(reason)` | 新增。把 `GameManager.currency` 清 0、`_run_value` 归零、发 `currency_changed(0)`、刷右下读数。被死亡与两条 `abandon` 入口调用 |
| `Dungeon3D._finish_run` | `not success` 时在 `run_completed.emit` **之前**调用 `_forfeit_run_coins("death")`；summary 的 `value` 改用清空前的快照 `collected_value`，仍报"这一局捡了多少" |
| `TowerDescent3D._confirm_initial_loop_retreat` / `_confirm_expedition_exit` | 在传送到 99F **之前**作废局内金币。在此之前 `abandon` 并不清局内账户 —— 玩家撤退后金币仍在身上，会被新规则原样带进基地 |
| `TowerDescent3D._maybe_sweep_run_coins_into_base()` | 新增，唯一判定：非远征 + `is_player_inside_facility()` + `currency > 0` → `BaseManager.sweep_run_coins_into_bank()` |
| `BaseManager.sweep_run_coins_into_bank(amount)` | 新增。**先写盘成功，再**盖回执返回；写失败回滚余额并返回 `save_failed`（调用方不清账户） |
| `TowerDescent3D._refresh_tower_hud` | 调用顺序：`_maybe_sweep_run_coins_into_base()` → `_try_play_pending_coin_bank()` → 写权威值 |

**为什么清 0 后要立刻 flush。** 行动快照里存着 `run_currency`（读档时写回 `GameManager.currency`）。
只走 `currency_changed` 的 0.45s 防抖，玩家在窗口内强杀进程，旧快照会带着原金额活下来；
下次读档→爬回基地→再入账一次，是一条**可反复触发**的重复入账路径。
所以清 0 后同步 `flush_runtime_checkpoint("run_coin_sweep")`。

**为什么成功撤离不会被转两次。** 成功路径的金币仍在结算事务里原子入库（保住"枪进包、钱也进账"），随后 `_return_successful_extraction_to_facility()` 把局内账户清 0，横扫拿到 0 直接 no-op。两条路互斥。

**已知后果（已写入设计正文）。** 从 98F 爬回 99F 也算归航 ⇒ 撤离信标不再是金币入账的必要条件，"下去打几只再爬上来"成为零成本刷钱回路（普通怪 4–12、精英 50+）。物资仍必须撤离，这条没变。这是规则的直接推论，不是实现偏差；要收只能加条件，与"没有其它条件"相冲，取舍待业主定。

**兼容性。** 不改存档 schema、不改 `extraction_points` 字段、不改结算拒绝码、不改物品/保险规则。表现为新增一条写盘路径（`run_coin_sweep`），写入量级与一次普通余额变动相同。

## 验证结果

| 命令/场景 | 环境及存档隔离 | 结果 | 日志/截图证据 |
|---|---|---|---|
| `godot --headless --path . res://tests/verification/verify_coin_bank_roll.tscn` | 无头；`APPDATA`/`LOCALAPPDATA` 指向工程外临时目录 | **通过**（退出码 0，0 条脚本错误） | `COIN_BANK_ROLL_OK: ... sweep writes before clearing run coins; forfeit judged before banking; ...` |
| 同上，新增判据 | — | 通过 | 横扫：0/负数不写盘不盖回执；37 精确入账、回执 `before/delta/after` 正确、用完还原余额。源码门禁：基地门、写盘先于清账户、`_refresh_tower_hud` 先结账后播滚动、死亡作废早于 `run_completed`、两条 `abandon` 入口都作废 |
| `python3 scripts/check_verification_registry.py` | — | **通过** | `VERIFICATION_REGISTRY_OK scenes=346` |
| `python3 scripts/check_documentation_contracts.py` | — | **失败**（退出码 1） | 7 条断链与基线逐条一致（新增 0）：`CREATION_PIPELINE_OUTLINE.md`、`PRODUCTION_FRAMEWORK.md` 的两张 PNG，`CHANGELOG.md` 两条历史记录，`development/README.md` 两条历史记录，`audits/2026-11-17_parallel_task_collision_audit.md` 一条 |
| `godot --headless --path . res://tests/verification/verify_workbench_menu_entry.tscn`（装配链回归） | 同上 | **失败**（退出码 1），0 条脚本错误 | 仍是那两条既有内容断言红：`monster_archive` 不应实例化、改造台 z=-4.72。改动前后逐字相同，未引入新错误 |
| `godot --headless --path . res://tests/verification/verify_arms_taker_roaming.tscn`（金币浮动回归） | 同上 | **失败**（退出码 1） | 既有夹具问题：`verify_live_encounter` 读 `world_state` 键不存在。与金币无关 |
| `godot --headless --path . res://tests/verification/verify_run_settlement_transaction.tscn`（结算事务回归） | 同上 | **通过**（退出码 0） | 结算路径未被本轮改动破坏 |
| 真实战局三条动线（死亡丢钱 / 98F 撤退丢钱 / 爬回 99F 入账并滚动） | 需真实运行与操作 | **未执行** | — |
| `scripts/run_verification_suite.sh scene ...` | 套件隔离 | 未执行成功 | 与 12-09 同因：preflight `check_expedition03_room_layouts.py` 以 GBK 打印含 `↔` 的文案崩溃；本会话嵌套 shell 剥离子进程的 `PYTHONIOENCODING`/`PYTHONUTF8`，无法绕过 |

## 遗留与状态更新

- **刷钱回路**：见上文「已知后果」。当前按业主口径无条件执行，未加抑制。
- **真机三条动线未验**：死亡丢钱、98F 撤退丢钱、爬回 99F 入账并滚动。无头单测钉的是规则与写入顺序，动线要在真实场景里走一遍。
- **99F 改造台的付款账户与这条规则冲突（未修，需业主裁决）**：`WorkbenchPanel._coins()` 读的是
  `GameManager.currency`（局内金币），而新规则保证"人站在基地里时局内金币恒为 0"。
  后果：**99F 基地的武器改造台永远显示买不起**。这不是本轮引入的孤立现象 ——
  成功撤离与死亡两条主路径本来也会把局内金币清零，基地改造台只有在"撤退没清钱"这种
  旧漏法下才付得起；本轮把那个漏口封了，于是它彻底不可用。
  建议（未实施，改动规则需先补设计）：基地入口的改造台改付 `extraction_points`，
  即 `WorkbenchPanel` 加一个"钱包模式"，由宿主（`WorkbenchMenu` / `Dungeon3D`）指定，
  局内仍付局内金币，基地付基地金币。涉及 07.2 §1「付一笔局内金币」的契约，不擅改。
- **回执覆盖**：同一帧内若同时存在未消费的结算回执与横扫回执，后者覆盖前者（当前流程不可达）。
- 索引：[功能索引](../MODULE_INDEX.md) `RUN-BANK` 条目已更新为 r3 口径；不提升整关验收状态。
