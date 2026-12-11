# 2026-12-10 98F 房间灯：第三间保留常亮 / 第四间的灯与开关整体去掉

功能：`WORLD-PLAN` / `SCENE-BUILD`（区块00 四房壳体 · 房间灯设备）。
设计引用 `docs/v0.1/05.2_关卡版图白盒与生成规范.md`、`docs/v0.1/MODULE_INDEX.md` 的
98F 四房条目；摆位源权威仍是
`art_source/design/blender/master_office_layout/source/block_00_master_office_layout_v002.layout.json`。

## 报障

主人给 98F 实机截图（HUD：`98层 · 楼梯入口大厅 · 交通区`；红框圈住门厅）
并给出原话：

> 「98层第三间和第四间的房间的灯光  第四间的灯去掉。包括灯光开关也去掉。
> 只保留第三间的灯。并且是持续打开的。」

## 编号口径（先钉死，避免又错一次）

98F 沿用**旧上行编号**，与 2026-12-02 那次拆墙同源：

| 口头叫法 | 摆位源 `room_id` | 运行时 id | 世界足迹 |
|---|---|---|---|
| 第三间 | `corridor`（走廊） | `floor_01_hub` | x[15,20] z[−5,15] |
| **第四间** | `lobby`（门厅） | `floor_01_entry` | x[20,35] z[−5,10] |

依据：`docs/v0.1/design/refs/tower98_97/塔楼98-97层平面与刷怪示意.html:71`
「所以『第四间房间』= 图上的 ① 门厅，不是 ④」；`主线开场重制_99F至98F.md:33`
「98F 的『第四间』按旧上行编号指门厅，亦即新下行入口 `floor_01_entry`」；
截图 HUD 本身就是门厅（`STAIR_LOBBY`）。

## 定位

### 第四间（门厅）：灯从哪来

门厅的静态布局（`AuthoredFacilities`，28 件）**只有家具与陈设，不含任何灯与开关**
（`lobby/lobby_facilities.tscn` 全文件无 `WastelandLight3D` / `RoomLightSwitch3D`）。
所以两者都是运行时建的，全部落在 `DungeonRoom3D._build_content()` 的通用分支：

| 物件 | 来源 | 改前行为 |
|---|---|---|
| 顶灯 `RoomCeilingLight` | `_create_room_light()`（`LIGHT_SCENE`） | `room_type == "STAIR_LOBBY"` ⇒ `starts_on = true`，进 98F 就是亮的 |
| 墙面开关 `RoomLightSwitch3D` | `LIGHT_SWITCH_SCENE` + `_place_light_switch()` | 认领 `_room_lights`，可开可关 |

### 第三间（走廊）：已经是「有灯、无开关、常亮」

2026-10-10（提交 `301f0d69`）已按业主批准拆掉走廊的墙面灯开关，并在
`_build_content()` 里给 `ENV-BATTLE-BLOCK00-ART-LAYOUT-3D` + `corridor` 加了一条
「逐盏 `set_light_enabled(true)`」的分支 —— 否则没开关的房间会永远黑着。
本轮**没有改这条**，只补了断言盯着它（见验收 N 段），确认「只保留第三间的灯、
并且持续打开」这句话的前半段本来就是事实。

## 改动

### 1. 声明源（数据，不是房号硬编码）

`src/world3d/Block00MasterOfficeLayout3D.gd`：

- 新增 `ROOM_LIGHT_REMOVED_IDS: Array[String] = ["lobby"]`，写明业主原话与编号依据；
- `build_plan_override()` 只在 `room_id in ROOM_LIGHT_REMOVED_IDS` 时落
  `spec["authored_room_light_removed"] = true` —— 其余三房的记录与改前逐字相同，
  符合本项目「没声明就不落字段」的既有口径。

### 2. 字段透传（两条对称的 configure 路径，缺一条就是「写了被静默丢弃」）

| 文件 | 改动 |
|---|---|
| `TowerDescent3D.gd` `_record_from_spec` 的授权壳体段 | `record["authored_room_light_removed"] = true`（仅声明时） |
| `TowerDescent3D.gd` `_instantiate_dynamic_room()` | `configure` 透传 |
| `Dungeon3D.gd` 房间创建 | `configure` 透传（入口房走这条） |

### 3. 消费点（`DungeonRoom3D`）

- 新增 `authored_room_light_removed := false` + `configure()` 读入；
- 新增 `_release_room_lights()`：把 `_room_lights` 逐盏 `queue_free()`、清登记、
  `_central_light = null`。**与 `_release_light_switches()` 同一口径** —— 只
  `set_light_enabled(false)` 的话灯具模型、自发光与影子仍挂在顶棚上，
  「灯去掉了」只是不发光；
- `_build_content()` 第一条链：`elif authored_room_light_removed:` →
  `_release_room_lights()`，**排在 `FACILITY` / `authored_devices` 之前**，
  这样以后美术层往门厅加灯也不会让声明失效；
- `_build_content()` 第二条链：`if authored_room_light_removed:`
  → `_release_light_switches()`。没有受控灯的开关会退化成「永远点不亮」的假交互，
  业主说的也是「包括灯光开关也去掉」，所以节点整体不留。

## 连带结果

| 项 | 改前 | 改后 |
|---|---|---|
| 门厅 `WastelandLight3D` 节点 | 1（亮） | **0** |
| 门厅 `RoomLightSwitch3D` 节点 | 1 | **0** |
| 门厅安全区属性 | `combat_enabled = false` | **不变** |
| 门厅亮度 | 顶灯照亮 15×15 | **只剩环境光 + 玩家手电** |
| 走廊（第三间） | 灯亮、无开关 | **不变**（断言盯住） |
| 存档 / 门策略 / 刷怪 / 布局 id | — | **未改** |

⚠️ 门厅是 99F→98F 的下行落点：改了以后**从楼梯下来就是黑的**，只能靠手电。
这是业主明确要求（「第四间的灯去掉」），不是漏建。若后续开场演出需要在门厅补一段
临时亮场，应走 `apply_narrative_light_state()` 那类剧情覆盖，不要把这盏灯加回来。

## 验收

### 已跑（headless，隔离 `APPDATA` / `LOCALAPPDATA`）

`tests/verification/verify_block00_floor98_assembly.tscn`：

```
-- 断言数 = 282，失败数 = 0
BLOCK00_ASSEMBLY_OK checks=282
```

新增 **N 段（房间灯）6 条断言**，全部是读运行时节点树：

1. 走廊与门厅两个 `DungeonRoom3D` 都在（前置哨兵）；
2. 走廊 `WastelandLight3D` 数 > 0；
3. 走廊每盏 `is_light_enabled()` 都为真（**持续打开**；`set_runtime_active` 只管
   流送可见性，不影响这个意图位，所以断言是稳定的）；
4. 走廊 `RoomLightSwitch3D` 数为 0（2026-10-10 的拆除没被回退）；
5. 门厅 `WastelandLight3D` 数为 **0**（是「连灯都没有」，不是「有灯不亮」）；
6. 门厅 `RoomLightSwitch3D` 数为 0。

### 反向对照（证断言有判别力）

把 `ROOM_LIGHT_REMOVED_IDS` 临时清空 → 同一套跑出：

```
[FAIL] 第四间（门厅）仍挂着房间灯 —— 业主要求「灯去掉」，不是关灯
[FAIL] 第四间（门厅）仍挂着墙面灯开关 —— 业主要求「包括灯光开关也去掉」
-- 断言数 = 282，失败数 = 2
```

恢复名单后复跑 282/0。说明这两条红是真的由本字段驱动，不是恒绿。

### 测试夹具同步

- `tests/verification/verify_tower_descent_flow.gd`：原断言「98F 楼梯入口大厅自动点亮
  顶灯」按新契约反过来 —— 现在要求**安全区属性仍在 + 顶灯与开关都不存在**。
  该场景在到达门迁到 `verify_arrival_gate_floor_bundle_flow` 之后，会在任何断言前
  打印 `TOWER_DESCENT_FLOW_MIGRATED` 并退出（本轮实跑确认，exit 0），所以这段
  **当前不执行**；保留并改对是为了将来重新启用旧链路时不再出现反口径。
- `tests/verification/verify_block00_facilities.gd`（manual 套件）：configure 时传
  `authored_room_light_removed`（读同一个 `ROOM_LIGHT_REMOVED_IDS`），并新增
  `third_room_light_always_on` / `fourth_room_light_removed` /
  `fourth_room_switch_removed` 三条。

### 未执行

- `verify_block00_facilities`（manual，需真实渲染）本轮未跑：新增三条断言已写进去，
  下次跑该套件时生效。
- 真机取景截图（门厅全黑的实际观感、走廊灯是否够亮）：未出图。
- 全量套件未跑。`verify_tower_descent_flow` 实跑 exit 0，但如上所述已被到达门迁移
  接管、不执行任何断言，因此它对本轮改动**不构成验收**。

## 文件

| 文件 | 改动 |
|---|---|
| `src/world3d/Block00MasterOfficeLayout3D.gd` | 新增 `ROOM_LIGHT_REMOVED_IDS` 与 `authored_room_light_removed` 落字段 |
| `src/world3d/TowerDescent3D.gd` | 记录透传 + `_instantiate_dynamic_room` configure 透传 |
| `src/world3d/Dungeon3D.gd` | 房间创建 configure 透传 |
| `src/world3d/DungeonRoom3D.gd` | 新增字段、`_release_room_lights()`、两条 `_build_content` 分支 |
| `tests/verification/verify_block00_floor98_assembly.gd` | 新增 N 段 6 条断言 + 头注释 |
| `tests/verification/verify_tower_descent_flow.gd` | 门厅灯断言按新契约反向 |
| `tests/verification/verify_block00_facilities.gd` | configure 传新字段 + 三条灯断言 |
