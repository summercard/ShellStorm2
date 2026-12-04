# 2026-12-02 清房命运卡延后 1 秒 / 去掉怪物头顶血条 / 金币 15 米拾取

## 业主口径（原文，按到达顺序）

1. 「打完所有怪不要立刻弹出，间隔个1秒再弹出。」
2. 「去掉怪物血条。」
3. 「玩家拾取金币的距离是20米半径」→ 同轮追问后改为「改成15米」。

## 1. 清房命运卡：清完到弹窗停 1 秒

| 项 | 值 |
|---|---|
| 延迟 | `Dungeon3D.CLEAR_FATE_OFFER_DELAY_S = 1.0` |
| 入队点 | `_mark_room_cleared()` 的 `not was_cleared` 分支 → `_queue_clear_fate_offer(room_id, 1.0)` |
| 倒计时 | `_tick_pending_clear_fate_offer(delta)`，`_process` 每帧调，逐房减 |
| 阻塞重试 | 模态 / 暂停 / 弹窗正在关 → 0.5 s 后重试（`CLEAR_FATE_OFFER_RETRY_S`） |
| 出队 | 已弹过 / 报价失败 / 房间没了 / 玩家走开 |

**为什么不用 `create_timer().timeout` 的 await**：`_mark_room_cleared()` 被击杀链**同步**调用。改成协程后，`room_cleared.emit()` 之后的清房收尾（送钱、刷锁、存档）都会延后一帧；而这条链上游还在遍历敌人节点，跨帧持有容易变成"节点已被 free"的悬空问题。队列 + 倒计时是纯数据，时序完全可控。

**同一间房重复入队取较晚时刻**：`_clear_fate_offer_delays[room] = max(旧值, 新值)`。「清房 1 秒」与「被模态挡住 0.5 秒后重试」可能在同一帧先后发生，后一次不能把 1 秒的停顿缩掉。

**只处理当前房**：`room_id != _current_room_id` 直接出队。玩家已经走开的房间不弹全屏卡；走回去时 `_on_room_entered` 会补一次。

## 2. 去掉怪物头顶血条

`Enemy3D.OVERHEAD_HEALTH_BAR_VISIBLE = false`，单开关。

**关的是画面，不是数据**：

- `OverheadHealthBar` 根节点照旧创建：精英名 `EliteNameText` 与照明状态文字 `IlluminationStatusText` 挂着它，删根节点会一起消失。
- 只跳过 `HealthBarSprite` 与 200×24 的 `Image` / `ImageTexture` 分配。
- `_overhead_health_ratio` / `_overhead_delayed_health_ratio` 继续维护。⚠ 这里改了一处**顺序**：原实现先判 `_overhead_health_sprite == null` 就 return，去掉 sprite 后这会把比例永久冻在 1.0 —— 数值没坏，是记账被跳过。现在先记比例，再判要不要重绘。
- `_update_illumination_status_text()` 原先只在血条重绘里调，血条不画就断了；改到 `_on_self_health_changed()` 里单独调一次。

**Boss 屏幕顶端大血条不在本次范围内**（业主确认「只去头顶条」）：它是独立 HUD `Dungeon3D._boss_panel`，报阶段与血量，属 Boss 战读条。

## 3. 金币拾取半径 15 米

`GroundLootPickup3D.CURRENCY_PICKUP_DISTANCE_M = 15.0`；`configure()` 里 `is_currency_item_data()` 命中后写入，**先于** `_build_visual()`。

- 只认货币。弹药 / 血包 / 枪械仍是 `DEFAULT_PICKUP_DISTANCE_M = 2.0` —— 否则整层物资自己飞过来，「走过去捡」这个动作就没了。
- 15 m 是**半径**（圆心是金币）；判定用水平距离（`offset.y = 0`），上下层叠的房间不隔层吸。
- 物理拾取球与逻辑距离用同一个值（既有硬约束「距离判定和物理触发始终使用同一个运行时数值」），所以 `MAX_PICKUP_DISTANCE_M` 从 5.0 开到 15.0，`set_pickup_distance_m()` 的钳位上限跟着改；默认值与 Inspector 滑条范围不动。
- 结算链不变：`pickup_requested` → `Dungeon3D._on_ground_loot_requested()` 复核距离 → `_grant_run_currency()`。

## 验收

真实用例（Autoload 前隔离用户目录，Godot 4.6.3）：

| 用例 | 结果 |
|---|---|
| `verify_expedition03_clear_drop_rooms` | **39 项 / 0 失败 / 退出 0**（新增 1 秒延迟 4 条断言：当帧入队、0.5 s 未弹、0.9 s 未弹、时长 == 1.0） |
| `verify_3d_combat_progression_flow` | 退出 0（新增金币 15 m + 拾取球半径 + 非货币仍 2 m 三条） |
| `verify_3d_enemy_behavior_flow` | 退出 1，**两条既有红**：`No collision expectation recorded for new enemy kind: fat_zombie21 / crt_orb` —— 与本次改动无关（新怪种加进 profile 后该用例的碰撞期望表没跟上）。本次改写的血条断言无失败输出 |

`godot --headless --path . --import` 全量编译零 `SCRIPT ERROR` / `Parse Error`。

**未执行**：真实开箱/清房跑图、无血条后的画面观感、15 m 拾取的镜头表现与帧耗、完整验证套件。

## 已知风险

- **15 m 拾取会吸走隔壁未探索房间的金币**（只看水平距离，不查墙）。这是半径制本身的语义；要加墙检测就得分"看得见才吸"，属另一次设计。
- 清房卡 1 秒窗口内玩家跑出房间，队列会被丢弃；走回来立刻弹，不再等 1 秒。
