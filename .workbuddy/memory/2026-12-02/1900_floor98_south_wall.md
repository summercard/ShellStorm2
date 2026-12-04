# 2026-12-02 98F 走廊↔门厅南向墙拆除

## 需求
主人截图（98F 门厅，朝西北，绿框在左下）：「第四间和第三间中间的南边这堵墙去掉」。

## 结论：那面墙不是墙件
98F 四房共墙在 **x=20**（第 3 间 `corridor`/`floor_01_hub` ↔ 第 4 间 `lobby`/`floor_01_entry`）。
该平面上分三段，**每一段都由不同件提供**：

| z 区间 | 提供者 |
|---|---|
| −5…0 | 门厅西北 L 件 `CORNER_LOBBY_NW` 南向臂 |
| 0…5 | 原门墙（2026-10-09 已拆） |
| **5…10** | **门厅西南 L 件 `CORNER_LOBBY_SW` 北向臂 ← 本次** |

⇒ 业主圈的是一根 **L 角件的手臂**，世界上没有对应的独立墙件。

## 改法（成对，缺一不可）
- 丢 `CORNER_LOBBY_SW`（否则臂还在）；
- 补 `WALL_south_ym5_p22.5`（`ENV-BATTLE-COMMON-WALL-STANDARD-5M`，局部 (-5,0,7.5)、
  世界 (22.5,−24,10)、rot 0=south），否则门厅南墙 x∈[20,25] 留洞。

落点：`src/world3d/Block00MasterOfficeLayout3D.gd`
`room_shell_instances()` 末尾 `_apply_south_opening()`；常量 `SOUTH_OPENING_*`；
公开 `dropped_corner_ids()` 给验收共用一份口径。

**摆位源与 `data/layouts/` 不动** —— 与 2026-10-09 拆门同口径（源是 Blender as-built，
按 sha256 同步；业主批准的拆除登记在代码里）。

## 计数
L 件 11→10、墙 26→27、地砖 49 不变；开口 z∈[0,5] → z∈[0,10]。

## 坑（下次直接抄）
1. **Godot 节点名把 `.` 清洗成 `_`**：`WALL_south_ym5_p22.5` 装载后是 `..._p22_5`。
   按原名 `get_node_or_null` 恒返回 null ⇒ 断言假红（曾误判「补墙没建」）。
   写断言统一 `name.replace(".","_")`。
2. **射线终点不能落在墙平面上**：从门厅 (25,z) 射到 (15,z) 会命中走廊西墙 x=15，
   伪装成「开口没打通」。终点取 18.5（走廊内部）。
3. **门厅地面有倒伏书架**（`bookcase_fallen_015`，世界 (24,8.45)），会把 z≈9.5 的
   低空射线挡下。墙的结论改用「墙件扫描」（按 meta `tower_wall_direction` 判，
   家具不带）而不是射线。
4. `_expected_roles_by_room()` 的期望是「摆位源 − 批准拆除 + 批准补墙」，
   别再写死分房数字。

## 验收
`verify_block00_floor98_assembly` 271 断言、新增 M 段 12 条全绿；
唯一红 = `floor_01_entry 刷怪登记=3`，**既有**（MODULE_INDEX 2026-12-01 「98F 办公室
北侧支路」条目已写「完整装配仍有原和平区刷怪断言」）。
未跑：`verify_block00_facilities`（manual/需渲染）、走位穿口验收。

## 出图坑（诊断/取景必踩）
5. **俯视正交不能 `look_at(..., Vector3.UP)`**：视线与 UP 平行是退化姿态，Godot 挑任意
   up 方向 ⇒ 整图转 90°，会把门的朝向认错。用 `rotation_degrees=(-90,0,0)`：
   屏幕「上」= 北(−Z)、「右」= 东(+X)。
6. **第三人称机位必须留在房内**：朝西拍时相机在站位以**东**，dist 大了直接钻进东墙
   ⇒ 整帧纯黑（门厅 x 只到 35，dist 7 ⇒ cam.x=35.6）。
7. **98F 四房默认关灯**（只有办公室 `authored_room_light_on=true`）⇒ 真机截图纯黑。
   出图前遍历 `RoomLightSwitch3D.set_light_on(true)`，走玩家真实交互同一入口。
8. **诊断图必须与运行时同口径**：翻译层仍列出被 `is_removed_door_pair` 跳过的
   `DOORWALL_east_xp20_p2.5`，诊断脚本要自己跳过，否则多画一面实际不存在的墙。
9. 平面图想「一眼数墙段」：按 MeshInstance 父链名字染色（WALL_/DOORWALL→黄、
   CORNER_→青、FLOOR_→深灰）+ `SHADING_MODE_UNSHADED`，再正交俯视。

## 环境坑
- 交付期间**主的 Godot 编辑器正在跑（3 个进程）**，会锁 `.gd`：`Edit` 报 UNKNOWN、
  `open(...,'w')` 报 PermissionError / Invalid argument；用 `r+` 有时能挤进去。
  遇到就等一会儿重试，别杀进程。
- `git stash push -- <paths>` 在这台机器上直接 SIGTERM（index 太大），且工作区有大量
  他人未提交改动 ⇒ **不要用 stash 做基线对照**。
