# 出厂枪留在豌豆手枪：射速 ×2、弹匣 20

- 日期：2026-12-03
- 功能ID：`WEAPON-COMBAT`（主）/ `WORLD-LOOT`（开场剧情刷物）、`PLAYER-MOVE`（换族连带移速，本轮复原）
- 工程版本：`0.1.0`（`project.godot` 未改）
- 触发：业主两轮原话
  1. 「玩家默认的初始枪械从豌豆手枪换成初始步枪吧。把设计文档读一遍先，然后进行更换。简单更换即可，之前换过。」
  2. 「那还是帮我改回来吧 使用原来的豌豆手枪， 射速提高一倍，弹夹增加到 20 发。」

## 1. 结论（现行状态）

| 项 | 值 |
|---|---|
| 出厂枪（`DEFAULT_STARTING_GUN_ID`） | **`bp_pistol`**「豌豆手枪」（换步枪后又改回） |
| 新档首局地面枪（剧本 `scene.spawn_item.item_id`） | **`weapon_pistol`** |
| `fire_rate` | 2.3 → **4.6 发/秒**（业主「射速提高一倍」，两发间隔 0.435 → **0.217 s**） |
| `magazine_size` | 10 → **20 发**（业主「弹夹增加到 20 发」） |
| 其余（伤害 25 / 换弹 1.4 s / 扩散 0.03 / 射程 15 m / 弹速 15 m/s / 备弹无限 / 价格 70 / 命运槽 4·6·8） | **未动** |

业主第一轮要换初始步枪，第二轮明确改回豌豆手枪并追加两项数值。最终代码里**没有**「初始步枪当出厂枪」的残留：常量、剧本、7 个验收、4 份文档全部回到手枪口径。

## 2. 改动本体的两处真源

| 真源 | 文件 | 现值 |
|---|---|---|
| 白送枪常量 | `src/base/BlueprintRegistry.gd` `DEFAULT_STARTING_GUN_ID` | `"bp_pistol"` |
| 新档首局地面枪 | `data/narrative/nar_tower_opening_01_wake.json` `scene.spawn_item.item_id` | `"weapon_pistol"` |

只改常量时，新档拿到的仍是旧枪且**不会报错** —— 开场落位先 `_clear_new_game_opening_loadout()` 收回白送的枪，再按剧本刷地面枪。这条隐形契约本来就写在常量注释里，2026-10-14 / 10-30 / 本轮三次换枪都是两处同改。

数值改动只有一处：`_create_gunbody_pistol()` 的 `fire_rate` 与 `magazine_size`。枪身注释里的「单匣节奏」推导同步改写（见 §3）。

## 3. 为什么这两个数要一起看

射速与弹匣**同倍率放大**（×2 / ×2）⇒ 三个观测量逐值不变，只有火力密度翻倍：

| 派生量 | 改前（2.3 发/秒 × 10 发） | 改后（4.6 发/秒 × 20 发） |
|---|---:|---:|
| 两发间隔 | 0.435 s | **0.217 s** |
| 一匣打空 | 4.35 s | **4.35 s**（不变） |
| 单匣周期（+1.4 s 换弹） | 5.75 s | **5.75 s**（不变） |
| 换弹占比（长期 DPS 上限） | 24.3% | **24.3%**（不变） |
| 裸 DPS（25 伤） | 57.5 | **115** |
| 带标准弹 DPS（33/发） | 75.9 | **151.8** |

也就是说：**手感从「中速连打」变成「高速连打」，但换弹节奏、单匣寿命、长期 DPS 的换弹税一点没变**。这是这对数值最干净的地方 —— 只翻倍火力密度，不动节奏骨架。以后要单独调其中一个，先回这张表算三个派生量。

## 4. 连带与复原

| 项 | 换步枪期间（已撤销） | 现在（换回手枪） |
|---|---|---|
| 持枪移速惩罚 | `longgun` 0.8 m/s ⇒ 4.045 m/s | `sidearm` **0.5 m/s** ⇒ **4.345 m/s**（`Player3D.SPEED = 4.845`） |
| 备弹性质 | 有限（30 发打完哑火） | **无限备弹**（换弹不扣备弹）⇒ 开场 0 备弹仍然「打得出去」，2026-11-09 取消保底备弹的前提重新成立 |
| 命运槽 | 4（初始步枪显式 4） | 4 / 6 / 8（手枪 4 基线，紫 6、金 8） |

**换步枪期间暴露的那个问题已被这一轮自然消解**：初始步枪有限备弹 + 开场 0 备弹 ⇒ 30 发打空且未拾取弹药即哑火。换回手枪后不成立，因此**没有**恢复 `GUARANTEED_LOADOUT_AMMO_ROUNDS`，也没有给任何枪加 `infinite_reserve_ammo`。这个因果已写进 `04 §6.6` 的警示块：以后若再把出厂枪换成有限备弹的枪，必须同时裁决补备弹。

## 5. 同步的验收断言

| 文件 | 改法 |
|---|---|
| `verify_starting_weapon_contract` | 期望值回到手枪：70 价 / 25 伤 / **4.6 发每秒** / **20 发匣** / 命运槽 **4**；配件槽校验回到「手枪 4 槽 + 槽名合法 + 步枪 6 槽不被改坏」；前任哨兵换成**初始步枪**（50 伤 / 30 发）；`PISTOL_MAGAZINE / PISTOL_FIRE_RATE` 重新复用 `EXPECTED_*`（出厂枪就是手枪，不立第二份真源） |
| `verify_new_save_handoff` | `ITEM_ID` → `weapon_pistol` |
| `verify_opening_script_runtime` | 地面枪 / 拾取后装备 / 剩余掉落计数三处 ID → `weapon_pistol` |
| `verify_fate_character_completion` | 默认枪 → `bp_pistol`，移速惩罚 → `sidearm` |
| `verify_guaranteed_loadout_ammo_flow` | B 组回到「出厂手枪」口径（不再显式装备），弹匣期望 10 → **20**；出厂枪身份改为按 `DEFAULT_STARTING_GUN_ID` 动态比 `assembly_id`，下次换枪不必再改这条 |
| `verify_finite_ammo_flow` | 恢复「出厂枪应为无限备弹」前置（换步枪时曾按不成立删掉）；有限备弹规则样本仍是 `weapon_rifle` |
| `verify_fate_tutorial_dialogue` | 保留拆分的两条断言（出厂枪当前实例 4 巢 + `weapon_pistol` 内容基线 4 巢），比原先单条写死枪名更耐换枪 |

另有两处**顺手修掉的既有假红**（都不是本轮引入，但不修则门禁读数不可信）：

1. `verify_opening_script_runtime` 的门策略源码守卫只扫 `_try_open_room_door` 前 900 字符找 `_door_policy_towards(`；该函数后来把「要不要清房」抽成 `_room_door_needs_clear()`（策略调用下移一层），锚点漂移 ⇒ 假红。改为两跳判定（直接调，或经助手间接调且助手体内真调），意图与阈值都没放宽。
2. `verify_starting_weapon_contract` 的 `EXPECTED_FATE_SLOTS` 从 2026-11-17 起写死 **8**，而内容侧手枪基线是 **4** ⇒ 长期挂着 2 条红（2026-12-01 记录里出现过「只剩既存 4/8 两条失败」）。本轮按现行事实收口为 **4**。

## 6. 运行结果

Godot 4.6.3 headless，`APPDATA / LOCALAPPDATA` 指向 `ShellStorm2-work/probes/` 下的隔离目录。

| 场景 | 结果 |
|---|---|
| `verify_starting_weapon_contract` | **exit 0** —— `STARTING_WEAPON_CONTRACT_OK: 出厂枪 豌豆手枪（weapon_pistol / bp_pistol）身份三方一致，20 发弹匣 / 25 伤害 / 命运槽 4，出厂装配树根节点为 GunBody_Pistol；逐枪射程与发射接线 5 项核过` |
| `verify_opening_script_runtime` | **exit 0**，`checks=128`，`failures=0`；地上枪 `(-27.2, -24.0, 4.3)`、离东门 2.84 m、保底备弹 0 |
| `verify_new_save_handoff` | **exit 0** —— `NEW_SAVE_HANDOFF_OK` |
| `verify_guaranteed_loadout_ammo_flow` | **exit 0** —— `GUARANTEED_LOADOUT_AMMO_OK`（出厂手枪 20 发匣照常打空、无备弹可无限换弹、HUD `∞`） |
| `verify_finite_ammo_flow` | **exit 0** —— `FINITE_AMMO_FLOW_OK` |
| `verify_fate_character_completion` | **exit 1**，仅 1 条 `失败不消耗命运槽`。既有红：换枪前后同文（换步枪那轮把常量改回手枪复跑，同一条照红；本轮换回后再跑，仍同一条）。移速 4 条断言随出厂枪口径正确切换，未再报红 |
| `verify_3d_reload_state_flow` | **exit 0** —— `3D_RELOAD_STATE_FLOW_OK`（弹匣 20 发下的装填/取消/覆写时序未受影响） |
| `verify_bullet_vfx_profiles` | **exit 0** —— `BULLET_VFX_PROFILES_OK`（samples=71；弹体尺寸档与枪身族路由与射速无关） |

反向验证：换步枪时「默认持出厂步枪」与两条移速断言立刻报红；换回手枪后全绿 —— 门禁确实咬住了常量与剧本两处真源，也咬住了枪族移速。

## 7. 未执行 / 遗留

- **内容库已同步**：内容数据库 `docs/v0.1/data/ShellStorm2_游戏内容数据库_v010.xlsx` 的《武器》表**没有独立的射速/弹匣列** —— 两项写在 G22 的「核心数值」键值串里（`fire_rate=2.3；magazine_size=10`），已改为 `fire_rate=4.6；magazine_size=20`，同格其余 7 个键逐字未动；N22 备注末尾追加了本轮变更说明（原文 1,499 字符逐字保留，追加后 1,653）。武器账本《域变更日志》新增 **v0.1.115**（A23:G23 一行；DPS、节奏推导与兼容性已登记），未改表头、未动《资产主表》《3D-武器》等页。
- **未跑** `verify_fate_tutorial_dialogue`（manual，需专用 runner + 真实渲染）、`verify_3d_inventory_weapon_flow`（headless 下 SubViewport 预算既有红），以及任何真渲染 / 实机手感验收。**4.6 发/秒的手感、以及「每秒要点 4.6 次」这个实操负担（`semi_auto` 标签仍在，代码没有按 tag 自动连发）都未在真机验证**。
- **未改** `Player3D.default_gun_id`（该 export 无消费者，改它只会制造第二个假真源）。
- 存档兼容：旧档里已存在的枪实例不会因换常量或改数值而变形；新档 / 死亡返城 / 撤离返航才按新常量与新数值给枪。
- 平衡影响：裸 DPS 57.5 → 115（带标准弹 75.9 → 151.8），怪物血量未动 ⇒ 前中期击杀发数减半。手枪备弹无限，不吃弹药经济，所以这次提数值**不会**增加弹药消耗压力，纯粹是火力上浮。以旧 DPS 为前提的怪物血量/击杀发数推演需重新取样本，已在 `04 §6.1` 与参考页 §4.7 标注。
- 回滚：改动前副本在 `ShellStorm2-backup/2026-12-03_starting_rifle_default/before_edits/`（当日第一轮换步枪之前的 14 个文件，含本次全部目标文件的原版）；回滚按文件逐个比对还原，不要整树覆盖。数值回滚只需把 `fire_rate` 改回 2.3、`magazine_size` 改回 10，并把 `verify_starting_weapon_contract` 的两个 `EXPECTED_*` 同步（其余文件与本次的枪种选择无关）。
