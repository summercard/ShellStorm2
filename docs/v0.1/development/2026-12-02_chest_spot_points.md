# 2026-12-02 普通箱改点位制、宝箱去命运卡、清房自动开购买页

## 业主口径（原文）

1. 「帮我修改宝箱刷新逻辑，普通宝箱，不会在完成房间的清怪条件后掉落。所有关卡都是一样。给每个房间，放置 3 个刷宝箱的点位，每次只会 2 种情况，1. 3 个点位随机一个点位刷新出宝箱。 2. 3 个点位都不刷新。」
2. 「然后调整宝箱掉落。 不会掉落命运卡片。 原先清理怪物完成条件完成后，命运卡片的购买页面自动弹出。」
3. 追问后确认：出箱概率 **33%**；点位只布在**战斗房**；**Boss 保底高级箱保留**；命运卡来源选「恢复清房自动弹购买页」。

## 改动前的事实（不是猜测）

- 清房必出箱：三关 `clear_drops.content_room.chest_chance = 1.0`，一层 7~8 间战斗房 ⇒ 7~8 只箱/层。
- `_show_door_fate_choices()` 只接受 `source == "pickup"`，即**必须拾取 `item_fate_card_drop`** 才开购买页；"清房自动弹"的旧门后机制在 2026-11-07 已退役。所以删掉宝箱掉落会直接切断普通房命运卡供源。
- 远征01 的首枪保底 `exp01_opening_weapon_or_ammo` 挂在 `room_02` 的**清房箱**上，箱子没了保底就没有载体。

## 实现

### 1. 滚动逻辑：清房 → 进房三处点位

| 项 | 值 | 所有者 |
|---|---|---|
| 结算时机 | 进房（`_on_room_entered` → `_ensure_room_spot_chest`） | `Dungeon3D` |
| 点位数 | `content_room.spot_count = 3` | `ClearDropService` |
| 出箱概率 | `content_room.chest_chance = 0.33` | `ClearDropService` |
| 点位坐标 | `DungeonRoom3D.get_chest_spot_offsets()` | `DungeonRoom3D` |
| 落点避让 | `spawn_runtime_chest()` 内再走 `_choose_chest_offset(keep_player_distance=true)` | `DungeonRoom3D` |

三个独立盐，互不牵连（改概率不会改变「左/中/右」分布）：

```
出箱   hash(run_seed|room_id|spot_chest)  < 0.33
点位   floor(hash(run_seed|room_id|spot_pick) × 3)   → 0 / 1 / 2
清房卡 hash(run_seed|room_id|clear_fate_offer) < fate_offer_chance
```

期望：`E = N × 0.33`，远征 7~8 间战斗房 ⇒ **2.3~2.6 只/层**。

点位算法：沿房间长边按 `22% / 50% / 78%` 取三处基准点 → 逐个 `_choose_chest_offset()` 吸附可行走地板、避让家具 → 与已选点间距 `< CHEST_SPOT_MIN_SPACING_M = 1.9 m` 时沿 X 让开 0.9 m 重试（最多 6 次）→ 全失败退回基准点。点位按房间缓存（`_chest_spot_offsets_cache`），流送重建/读档不漂移。

### 2. 清房不再产出

- `_mark_room_cleared()` 删除 `_ensure_room_clear_drop(room)`。
- `_ensure_room_clear_drop()` 整个删除，由 `_ensure_room_spot_chest()` 取代。
- `fallback_pool` 与 `_roll_fallback_item()` 删除：清房不再产生任何地面物资（否则 67% 的房间变成「清完送药送弹」，等于把箱子换成另一条固定收益）。
- `_tick_pending_clear_chest()` 的重试路径改判 `spot_chest` 并调 `_ensure_room_spot_chest()`。

### 3. Boss 保底保留

`_ensure_boss_chest_drop()` 未动。`roll_room_drop(room_id, "boss")` 仍返回 `kind = "chest"` + advanced 档，`min_quality = rare` ⇒ rare 83.3% / epic 16.7%。

### 4. 宝箱不再掉命运卡

- `ChestRewardService.FATE_CHANCE: 0.30 → 0.0`。
- `_resolve_fate()` 在 `chance <= 0` 时直接返回空 grants（不建 spec、不掷骰）。
- `ClearDropService._build_chest()` 的 `fate_card_chance` 默认值从「普通 30% / 高级 100%」改为 **0**。
- 三关 `room_overrides` 删除 `fate_card_chance` / `fate_common_offer`。
- 旧存档里**已冻结**的非零概率仍按原值恢复（不重掷、不改小），玩家读档前看到的凭据不会凭空消失。

### 5. 恢复清房自动弹购买页

- `_show_door_fate_choices()` 来源白名单从 `pickup` 扩为 `pickup | room_clear`。
- 新增 `_open_room_clear_fate_offer(room)`：`pickup_id = room_clear:<room_id>`，走同一本 `_fate_pickup_claimed`，每房只开一次；读档由 `_on_room_entered` 补一次，已认领不重开。
- 暂时性阻塞（其它模态 / 暂停 / 弹窗正在关）进 `_pending_clear_fate_offers`，由 `_tick_pending_clear_fate_offer()` 0.5 s 一次重试，且只处理当前房；报价索引缺失视为配置问题，只 `push_warning` 不重试（避免死循环刷日志）。
- 存档恢复两处同步：`_fate_offer_source == "room_clear"` 时同样写 `claimed_pickups`，卡列也走远征购买版式。
- **2026-12-02 同日追加**：清完最后一只怪不再立刻弹，改为**停 1 秒**（队列倒计时）。本节描述的 0.5 s 重试仍在，但只在「被模态挡住」时走。见 [清房命运卡延后 1 秒](2026-12-02_clear_fate_delay_no_hp_bar_coin_pickup.md)。

### 6. 首枪保底载体

`room_overrides.room_02.chest_chance = 1.0`，让 `exp01_opening_weapon_or_ammo` 的 `weapon_choices` 二选一 + 100 发弹药照旧落在该房点位箱里。保底本身未改数据。

## 存档兼容

| 情形 | 处理 |
|---|---|
| 新计划 | `kind = spot_chest`、`spot_index`、`clear_fate_offer` 随 `clear_drop_plan` 冻结 |
| 旧计划 `kind = "chest"` | 原样保留，`_apply_clear_drop()` 仍认，落点走 `_clear_drop_offset()` 房心 |
| `clear_drop_plans` 缺失的历史档 | `_migrate_legacy_clear_drop_plans()` 改用**当前关卡配置**（旧档冻结的 `chest_chance=1.0` 是清房语义，拿它迁移会让每间房都必刷） |
| 已开箱 | 房间账 `treasure_chests` 不变，`restore_opened_state()` 照旧 |

## 验收

- `godot --headless --path . --editor --quit`：见下方「运行结果」。
- 静态校验：三关 `level_plan.json` 均可 `json.loads`；`_ensure_room_clear_drop` 全仓零引用；源文件行尾保持原样（Dungeon3D/01/03 为 CRLF，expedition_00 为 LF）。
- 未执行：真实远征跑图开箱、32 间房的点位实拍、清房弹窗节奏手感、完整验证套件。

## 运行结果

- Godot 4.6.3 无头 `--script` 探针 `tools/_probe_chest_spots.gd` **退出 0**（`CHEST_SPOT_PROBE_OK`）：三关各 8 房 × 4000 seed，逐房出箱率 0.3297~0.33（远征01 `room_02` = 1.0000，首枪保底不断），三处点位命中 3492 / 3535 / 3524（≈1:1:1），`clear_fate_offer` 恒真，`kind` 只出现 `spot_chest` / `none`，Boss 分支恒为 advanced 箱，同 seed 同房结果恒定。`check_level_decoupling.py` violations 0；`check_asset_runtime_naming.py` 通过（欠账 289/13/0 未变）；`check_documentation_contracts.py` 报 11 条**既有**断链、无新增。`godot --headless --path . --import` **1 分 06 秒完成，全量脚本零 `SCRIPT ERROR` / `Parse Error` / `Compile Error`**（含 autoload 语境，覆盖 Dungeon3D / DungeonRoom3D / ClearDropService / ChestRewardService）。`--check-only` 报 autoload 标识符缺失是该项不加载 autoload 的已知限制，不计为缺陷。

- 真实用例（Autoload 前隔离用户目录）：

- `verify_chest_reward_service.tscn` 退出 0 —— 默认箱内零命运卡、显式 `fate_card_chance` 覆盖仍可产卡，两档数量与退役过滤不变。
- `verify_expedition01_room_guarantee.tscn` 退出 0 —— `room_02` 为 `spot_chest` 且 `chance = 1.0`，箱内 `fate_card_chance = 0`，保底枪与 100 发仍只发一次。
- `verify_expedition03_clear_drop_rooms.tscn` **34 项 / failures 0 / 退出 0** —— 真实关卡：无怪房零箱、战斗房严格跟随掷骰、固定宝箱房只建声明数量、同房修复不二次交付。

**未执行**：真实远征跑图开箱、房间点位实拍、清房弹窗节奏手感、完整验证套件、真渲染。整关状态不提升。
