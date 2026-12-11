# 99F 归航入账：局内金币转入基地金币与数字滚动

日期：2026-12-09；记录ID：`2026-12-09_coin_bank_roll`；功能ID：`RUN-BANK`（归属 `RUN-SETTLE` / `SAVE-PROFILE` 家族）；工程版本：0.1.0。
设计依据与修订：[基地经济与存档结算设计](../design/基地经济与存档结算设计.md) r2「归航入账与数字滚动」、[UI 清单](../design/UI与UX全局设计及全界面清单.md) UI-07；代码基线：工作区（提交后补）。

> **本文记录的入账条件已被 r3 取代（2026-12-10）**：入账不再挂在"结算成功"上，
> 改为"惩罚先判、进基地即转"。滚动规格、内存回执、`＋N` 浮字三条未变。
> 现行规则见 [r3 记录](2026-12-10_coin_bank_sweep.md) 与设计正文 r3 章节。

## 变更与原因

**问题。** 两个账户本来就存在（局内 `GameManager.currency` → 右下 `RunLootReadout`；基地 `BaseData.extraction_points` → 左上 `TowerBaseCurrencyHUD`），金额也早就在结算事务里对上了。缺的是**归航那一刻的可见性**：玩家落到 99F 时左上读数直接就是终值，看不出这一局的金币是否真的进了账，也看不出进了多少。死亡（本局金币归零）与成功撤离（全额入账）在画面上长得一样。

**最终行为。** 成功撤离后落到 99F，左上金币从「入账前总额」滚到「入账后总额」，数值右侧浮出 `＋N` 并上升淡出。

| 项 | 值 | 位置 |
|---|---|---|
| 触发门槛 | `delta ≥ 1`（死亡/放弃不播，也不演掉钱） | `CoinBankRoll.should_roll` |
| 时长 | `clamp(0.75 + 0.0006×delta, 0.75, 1.80)` s | `CoinBankRoll.duration_seconds` |
| 曲线 / 取值 | ease-out cubic，`before + round(delta×e)`，末帧定格权威值 | `CoinBankRoll.display_value` |
| 浮字 | `＋N`，琥珀 `warn`，`0.18s` 后起、`1.10s` 上升 `22` px，再 `0.18s` 淡出 | `TowerDescent3D._spawn_coin_bank_tag` |
| 不播的场景 | 远征关卡（不是基地）：**只跳过、不消费回执** | `TowerDescent3D._try_play_pending_coin_bank` |

**为什么写盘时刻不动。** 入账仍在 `BaseManager.commit_run_settlement` 里与战利品、保险、统计同一次提交（这是既有硬契约）。表现只能错位到归航之后，所以 `BaseManager` 在**写盘成功后**盖一份内存回执（`before` / `delta`），由 99F HUD 取走播放。

**为什么回执不能落盘。** 一旦进 `BaseData`/存档，读档会重播一次入账动画，且回执会被后来的人当成第二份余额。回执是纯内存字段，`peek` 不消费、`take` 读即消费，同一笔只播一次。

**顺手修的读数滞后。** `_on_active_facility_menu_closed()` 补一次 `_refresh_tower_hud()`：基地商店/改造台/工坊都在菜单里扣基地金币，原本关菜单后左上读数停在下潜前的旧值 —— 刚看完入账滚动、买完东西数字却不动，这一条会立刻被看成"入账没生效"。

**兼容性。** 不改存档 schema、不改 `extraction_points` 字段、不改任何结算规则与拒绝码；`abandon`（98F 入口区「撤退」、远征「退出战局」）继续全丢，本轮不动 —— 注意这条常被误解成"只有死亡才丢"，见遗留项。

## 验证结果

| 命令/场景 | 环境及存档隔离 | 结果 | 日志/截图证据 |
|---|---|---|---|
| `godot --headless --path . res://tests/verification/verify_coin_bank_roll.tscn` | 无头；`APPDATA`/`LOCALAPPDATA` 指向工程外临时目录 | **通过**（退出码 0，0 条脚本错误） | `COIN_BANK_ROLL_OK: duration/value/one-shot receipt pinned; receipt stays out of save, staged only after save, roll not overwritten` |
| `godot --headless --path . res://tests/verification/verify_workbench_menu_entry.tscn`（回归：确认 `_refresh_tower_hud` 新增分支没打断装配链） | 同上 | **失败**（退出码 1），0 条脚本错误 | 两条既有内容断言红：`99F 不应再实例化 monster_archive`、`改造台必须在南侧/下方（实际 z=-4.72）`。均为设施位点/内容，与本次改动无关 |
| `python3 scripts/check_verification_registry.py` | — | **通过** | `VERIFICATION_REGISTRY_OK scenes=346` |
| `python3 scripts/check_documentation_contracts.py` | — | **失败**（退出码 1） | 7 条断链与基线逐条一致（新增 0）：`CREATION_PIPELINE_OUTLINE.md`、`PRODUCTION_FRAMEWORK.md` 的两张 PNG，`CHANGELOG.md` 与 `development/README.md` 各两条历史记录，`audits/2026-11-17_parallel_task_collision_audit.md` 一条 |
| `scripts/run_verification_suite.sh scene verify_coin_bank_roll` | 套件隔离 `user://` | **未执行成功** | preflight 的 `check_expedition03_room_layouts.py` 子进程以 GBK 打印 `limit` 文案（含 `↔`）崩溃；换成**未改动**的老场景 `verify_revival_policy_contract` 同样失败，且本会话嵌套 shell 会剥离 `PYTHONIOENCODING`/`PYTHONUTF8`，无法从外部补救。属套件在本机控制台的编码问题，与本次改动无关 |
| 真渲染（滚动观感、浮字是否压字、缩放下的位置） | 需真实渲染器 | 未执行 | — |

## 遗留与状态更新

- **真渲染未验**：本轮只钉数值与源码门禁。滚动是否"够顺"、`＋N` 在 1280×720 与更高分辨率下是否贴住数字，需要实机看一遍；`_align_coin_bank_tag()` 按文本最小宽度右移，属经验值。
- **回执只有一份**：连续两次结算而中间没回 99F（当前流程不可达）会覆盖前一份，历史差额不补播。
- **旧基地场景未接**：`BaseWorld3D`（旧 `points_label`）不在现役入口（`GameDesignConfig.MAIN_SCENE = TowerDescent3D.tscn`），本轮未接滚动。
- **`abandon` 仍全丢**：98F 入口区「撤退」与远征「退出战局」都走 `abandon`，本局金币一律归零。这是现行规则、不是本轮引入。**2026-12-10 已按业主要求改为"惩罚先判、进基地即转"，并补上 `abandon` 入口原本漏掉的局内金币作废**，见 [归航入账改为惩罚先判](2026-12-10_coin_bank_sweep.md)。
- 索引：[功能索引](../MODULE_INDEX.md) 已追加本条；`RUN-BANK` 未提升任何整关验收状态。
