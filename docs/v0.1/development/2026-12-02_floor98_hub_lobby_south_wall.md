# 2026-12-02 98F 走廊↔门厅「开口以南」那面墙拆除

功能：`WORLD-PLAN` / `SCENE-BUILD`（区块00 四房壳体）。设计引用
`docs/v0.1/05.2_关卡版图白盒与生成规范.md` 与 `docs/v0.1/MODULE_INDEX.md` 的
98F 四房条目；摆位源权威仍是
`art_source/design/blender/master_office_layout/source/block_00_master_office_layout_v002.layout.json`。

## 报障

主人给 98F 实机截图（HUD：`98层 · 楼梯入口大厅 · 交通区` / `98F / 失落前哨`），
在门厅（第四间）里朝西北看，绿框圈住画面左下那片墙，要求「98F 第四个房间和第三个
房间中间的南边这堵墙帮我去掉」。

## 定位

第 3 间 = `corridor`（运行时 `floor_01_hub`，世界足迹 x[15,20] z[−5,15]），
第 4 间 = `lobby`（运行时 `floor_01_entry`，x[20,35] z[−5,10]）。两间共墙在 **x=20**。

这面共墙在 98F 由三部分组成（lane 归属模型，同一 lane 全球只出一件）：

| 平面 x=20 上的段 | 世界 z | 由谁提供 | 状态 |
|---|---|---|---|
| 北段 | −5 … 0 | 门厅西北 L 件 `CORNER_LOBBY_NW` 的南向臂 | 保留 |
| 中段 | 0 … 5 | 原 `DOORWALL_east_xp20_p2.5` | 2026-10-09 已拆（第三/四房拆门） |
| **南段** | **5 … 10** | **门厅西南 L 件 `CORNER_LOBBY_SW` 的北向臂** | **本次拆除** |

关键点：**它不是一件独立墙件，而是 L 角件的一条臂**。L 件原点=角点、两臂沿 +X/+Y
各 5m，`CORNER_LOBBY_SW` 挂在门厅西南角 (20,10)，两条臂分别压在 x=20 与 z=10 两个
平面上。所以不能只删一件墙：

- 只丢角件 ⇒ 门厅南墙 x∈[20,25] 那 5m 跟着消失，是一个真洞（玩家从西南角漏出去）；
- 只补墙 ⇒ 该拆的那条臂还在，等于白拆。

## 改动

### 1. 运行时翻译层（唯一代码改动点）

`src/world3d/Block00MasterOfficeLayout3D.gd`：

- 新增 `SOUTH_OPENING_ROOM_ID` / `SOUTH_OPENING_DROPPED_CORNER` /
  `SOUTH_OPENING_PATCH_WALL` 三条常量，写明拆除依据与「成对」约束；
- `room_shell_instances()` 末尾对门厅调用 `_apply_south_opening()`：
  丢掉 `CORNER_LOBBY_SW`，补一件普通实墙
  `WALL_south_ym5_p22.5`（组件 `ENV-BATTLE-COMMON-WALL-STANDARD-5M`，
  房间局部 `(-5.0, 0, 7.5)`、世界 `(22.5, −24, 10)`、朝向 0° = south）；
- 公开 `dropped_corner_ids(room_id)`，让验收脚本与实现读同一份口径，
  不各写一份字符串。

**为什么改运行时翻译层而不是摆位源**：摆位源是 Blender 白盒的 as-built 导出，
按 sha256 同步进 `data/layouts/`（`scripts/sync_runtime_design_data.py`）。上一次
「第三/四房拆门」也是这个口径——源不动，业主批准的拆除在
`is_removed_door_pair()` 里显式登记。这里沿用同一条约定，`data/layouts/` 与
Blender 源均未改动。

### 2. 结果几何

| 项 | 改前 | 改后 |
|---|---|---|
| x=20 平面开口 | z∈[0,5]（5m） | **z∈[0,10]（10m）** |
| 门厅 L 角件 | 4（NW/NE/SE/SW） | **3**（SW 拆除） |
| 门厅墙件 | solid 2 + door 1 | **solid 3** + door 1（补南墙） |
| 全场 L 件 / 墙 / 地砖 | 11 / 26 / 49 | **10 / 27 / 49** |
| 门厅南墙 z=10 | x∈[25,35] 一段 | **x∈[20,35] 连续两段** |

走廊（`corridor`）自身几何一件未动：它东墙 z∈[10,15] 的那一格（`WALL_east_xp20_m7.5`，
世界 (20,12.5)）仍在，因此「门厅以南的走廊尾巴」仍旧封闭，只是不再对着门厅开门洞。

## 验收

### 已跑

`tests/verification/verify_block00_floor98_assembly.tscn`（headless，隔离 APPDATA/TMPDIR）：

```
-- 断言数 = 271，失败数 = 1
-- FAIL: 和平区房间 floor_01_entry 刷怪登记=3 期望 0（改动前为敌意房数量）
```

新增 **M 段（南向开口）12 条断言**全绿，判据分三层：

1. 节点层：门厅 `AuthoredLayoutArtRoot` 下 `CORNER_LOBBY_SW` 不存在；
   `WALL_south_ym5_p22_5` 存在且世界位置/朝向 = (22.5, 10) / south；
   邻格南墙 `WALL_south_ym5_p27_5` 未被误拆。
   （Godot 节点名会把 `.` 清洗成 `_`，断言统一走 `_node_name_of()`，
   否则「名字差一个点」会被误判成「墙没建」。）
2. 墙件扫描：`floor_01_entry` + `floor_01_hub` 子树里，凡是带
   `tower_wall_direction` 且落在 x≈20 平面、z∈(0,10) 的节点必须为 0。
   按 meta 判，家具/设施不带它 ⇒ 不会被门厅倒伏书架 `bookcase_fallen_015` 误伤。
3. 物理射线（y = 1.4m，高于地面家具、低于 2.8m 墙顶）：从门厅 (25, z) 射向
   走廊 (18.5, z)，z ∈ {1.0, 5.0, 7.0} 必须无命中；反向哨兵 z = −2.5
   （西北 L 件臂）必须命中；南墙 z=10 在 x∈[20,25] 必须挡得住。

E 段 lane 守恒同步显示 `wall=27 corner=10 tile=49`，与上表一致。

最终复跑（当前工作区文件状态）：`断言数 = 271，失败数 = 1`，唯一失败仍是上面那条既有红。

### 改前/改后对照图

`outputs/_diag_98f_wall/COMPARE_south_wall.png`（上：墙体平面图；下：门厅内同机位朝西看）。
出图脚本 `tools/_diag_98f_shell.tscn`，`SS2_SHELL_VARIANT=legacy` 出「改前」，
不设则出「改后」。数值抽查（平面图像素采样）：

| 采样点 | 改前 | 改后 |
|---|---|---|
| 共墙平面 x=20, z=7.5 | L 角件臂（有墙） | **无墙** |
| 共墙平面 x=20, z=−2.5 | L 角件臂（有墙） | L 角件臂（保留） |
| 门厅南墙 z=10, x=22.5 | L 角件臂（有墙） | **普通实墙**（补件生效） |
| 门厅南墙 z=10, x=27.5 | 普通实墙 | 普通实墙（未误拆） |

出图踩到的两个坑（已写进脚本注释，后续直接抄）：
1. 俯视正交**不能** `look_at(..., Vector3.UP)` —— 视线与 UP 平行是退化姿态，
   Godot 会挑任意 up 方向，整张图旋转 90°，容易把门的朝向认错。改用
   `rotation_degrees = (-90, 0, 0)`（屏幕「上」= 北 −Z、「右」= 东 +X）。
2. 第三人称机位必须留在房内：朝西拍时相机在站位以东，`dist` 一大就钻进东墙，
   整帧纯黑（实测 7m ⇒ cam.x=35.6，门厅只到 35）。

### 既有红（与本次无关，未掩盖）

`floor_01_entry 刷怪登记=3 期望 0`：断言读的是塔楼敌人登记表
（`_spawn_enemy_batch` 写入），本次改动只碰门厅壳体实例，不触刷怪/门策略/房型。

这条红**不是本次引入**：`docs/v0.1/MODULE_INDEX.md` 2026-12-01 的
「98F 办公室北侧支路」条目已写明「完整装配仍有原和平区刷怪断言」。
本轮三次运行逐版相同（242 / 270 / 271 条断言时都是同一句失败），M 段绿/红与它无关。

⚠️ 本轮**没有**做 `git stash` 基线对照：工作区存在大量他人未提交改动，
按路径 stash 会波及并发会话，故改用「上一条既有记录 + 三次运行稳定复现」作为
归因证据。需要绝对基线时，应在工作区干净后单独复跑 HEAD 版本。

### 未执行

- `verify_block00_facilities`（manual 套件，需真实渲染）：`passage_ray` 已从
  5m 槽（z 0.5–4.5）扩到 10m（z 0.5–9.5），并加了「角件已拆 / 补墙存在 / 邻墙保留」
  三条断言，但**本轮未运行**。
- 整关真机玩家视角截图：脚本已跑到出图（`tools/_shot_98f_wall.tscn`，
  `generate_through_floor_for_test(98)` + 三间房开灯 + 开手电，`S1..S5` 落在
  `outputs/_diag_98f_wall/` 但**画面亮度不足**，看不出墙段边界；本次几何结论
  以 `G_wall_plan_*` / `H*` 诊断出图为准。未做「走位穿过新开口」的连续操作验收。
- 未跑 `check_documentation_contracts.py`（本轮只加文档，未改既有文档链接）。

## 回归风险

- **存档**：`layout_id`（`floor_98_*`）、房间 id、`room_progress` 全部不变；
  区块00 仍是 `authored_layout_peaceful`。旧存档里该门槽的关门状态此前已由
  `is_removed_door_pair()` 兜住，本次不新增门事务。
- **碰撞**：拆掉的是 L 件整体（含其碰撞），补的是同一位置的普通墙件；
  lane 守恒断言（E 段）确认没有出现两件墙落在同一世界位置。
- **镜头**：门厅与走廊之间由「一堵墙 + 一个 5m 洞」变成「10m 洞」。两间都是
  相机下压墙规则覆盖的南北向，东西向开口不影响 `camera_lower_wall` 判定。

## 文件

| 文件 | 改动 |
|---|---|
| `src/world3d/Block00MasterOfficeLayout3D.gd` | 新增拆除口径常量、`_apply_south_opening()`、`dropped_corner_ids()` |
| `tests/verification/verify_block00_floor98_assembly.gd` | 期望计数 11→10 / 26→27、`_expected_roles_by_room` 认拆除、新增 M 段 |
| `tests/verification/verify_block00_facilities.gd` | 节点名清洗修正、开口 5m→10m、新增三条拆除断言 |
| `tools/_probe_block00_instances.tscn/.gd` | 新增：一秒级翻译层清单探针（不建整关） |
| `tools/_diag_98f_shell.tscn/.gd` | 新增：区块00 壳体诊断出图（`SS2_SHELL_VARIANT=legacy` 出改前） |
| `tools/_shot_98f_wall.tscn/.gd` | 新增：整关真机取景（`generate_through_floor_for_test(98)` + 开灯） |
