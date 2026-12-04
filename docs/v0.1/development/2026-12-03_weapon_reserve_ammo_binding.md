# 备弹跟枪（2026-12-03）

功能：`WEAPON-COMBAT` / `INVENTORY-SLOTS` / `REWARD-SERVICE` / `SAVE-RUN`。
适用版本：`0.1.0`。业主口径一次给全，本文记录落地细节与验收结果。

## 1. 业主口径

> 「每把枪的备弹数量和弹夹数量是固定的，备弹跟枪绑定，不要做到包裹里面去；回到主基地的时候备弹会全部补满；其他时间备弹消耗完了就不能补；掉落的地面通用弹药全部去掉。」

补充裁决（同一轮确认）：

1. 备弹基数 = **弹匣 × 6**（不是 4 匣）。
2. 豌豆手枪**保留** `infinite_reserve_ammo`。
3. 局内只保留「月华装填」补弹匣，不补备弹。
4. 散射类备弹**按轮**计（1 轮 = 1 点），不再按弹丸数折算。

## 2. 公式与逐枪值

`reserve_ammo = magazine_size × 6`（枪身 `base_stats`，近战无此字段）

| 枪身 | 弹匣 | 备弹 | 备注 |
|---|---:|---:|---|
| `bp_pistol` | 20 | 120 | 唯一 `infinite_reserve_ammo=true`，永不扣 |
| `bp_shotgun` | 2（轮） | 12 | 备弹按轮 |
| `bp_rifle` | 30 | 180 | |
| `bp_machinegun` | 60 | 360 | |
| `bp_sprinkler` | 100 | 600 | |
| `bp_starter_rifle` | 30 | 180 | |
| `bp_sniper` | 5 | 30 | |
| `bp_launcher` | 3 | 18 | |
| `bp_charge` | 4 | 24 | |

换弹消耗 = `min(缺口, 备弹)`；`get_reserve_cost_per_round()` 恒为 1。

## 3. 代码落点

| 层 | 改动 |
|---|---|
| 内容 | `BlueprintRegistry` 九个枪身补 `reserve_ammo`；手枪保留 `infinite_reserve_ammo` |
| 装配树 | `WeaponAssemblyTree.reserve_ammo / reserve_ammo_max`；`refresh_stats()` 保留余量、不顺手补满 |
| 武器模型 | `WeaponModel3D` 直接扣自身备弹；`reserve_ammo_changed` 信号；`set_reserve_ammo()` / `refill_reserve()` |
| 实例存档 | `WeaponInstance.reserve_ammo`（`-1` = 未水合 ⇒ 满额），schema 2 → **3**，物品字典内外层都写 |
| 玩家 | `Player3D` 切枪/存读同步备弹；新增 `refill_weapon_reserves()` |
| HUD | `HUDPresenter3D` 下发 `ammo_reserve / ammo_reserve_max`；`Dungeon3D` 改读枪装备弹 |
| 基地补给 | `Dungeon3D.refill_all_weapon_reserves_at_base()`；`TowerDescent3D._activate_runtime_persistence()` 里只在「非远征且不是续局（`_runtime_restore_snapshot` 为空）」时调用，塔楼 98F 以下续局不补 |
| 退役 | `ItemRegistry.RETIRED_ITEM_IDS += item_ammo_pack`；删除物品定义、占格、模型映射 |
| 掉落链 | `MonsterInjector` 删备弹常量与 entry；`FloorPlanGenerator` 删 ammo 判定；`RuntimeRewardCoordinator` 删「优先保留备弹」；`RESCUE_SUPPLY_COUNTS` 删弹药 |
| 数据 | 远征 00/01 `level_plan.json` 删 20 条 `item_ammo_pack`；内容库《武器》补 `reserve_ammo`、《掉落物品》删该行（备份 `.bak_before_ammo_binding_20261203`） |

## 4. 验收

直跑（`godot --headless --path .`，Godot 4.6.3）：

| 用例 | 结果 |
|---|---|
| `verify_weapon_reserve_ammo_flow`（新增，已注册 core） | `WEAPON_RESERVE_AMMO_OK`，samples=36 |
| `verify_finite_ammo_flow`（改写） | `FINITE_AMMO_FLOW_OK` |
| `verify_shotgun_shell_ammo_flow`（改写为按轮） | `SHOTGUN_SHELL_AMMO_OK`，samples=14 |
| `verify_guaranteed_loadout_ammo_flow`（旧档过滤段改写） | `GUARANTEED_LOADOUT_AMMO_OK` |

另外同步改写了以 `item_ammo_pack` 作测试夹具的用例（arms_taker / base99_rescue / expedition01 / reward / monster_archive / hud / ground_handoff / second_elite），改用治疗药水或电池；未逐条重跑全部套件。

## 5. 未验 / 风险

- 未跑完整 `core_scenes` 套件（磁盘 I/O 极慢，单项约 2–10 分钟）；其它受影响的用例如有隐式依赖备弹数量的断言，需在套件实跑时复核。
- 未做真机跑图：基地补给、撤离返城、死亡返城三条入口只验证了服务层 `refill_weapon_reserves()`，场景入口走的是同一条调用。
- 旧存档里已消耗的备弹无法追溯：旧实例没有 `reserve_ammo` 字段 ⇒ 首次读档按满额水合。
- 精英「夺枪者」仍走外部 provider，备弹单位随之变为轮；其初始量取物品 `reserve_ammo`，行为变化未单独验收。
