# 宝箱点位改成手摆 prefab（远征01 + 远征03，2026-12-03）

## 业主口径

> 「我的每个房间都有 tscn 的文件，我需要你把宝箱刷新的位置，也做成一个 prefab（tscn）保证逻辑，然后让我手动去摆放，你可以先摆放到我的房间里头。然后示意就是用宝箱的外观，包括面朝向都需要一样的。这样我摆放后就可以直接调整位置。」

随后追加：

> 「远征03 的房间也一样」

三句话拆成三条硬要求：

1. **点位是 prefab**，业主能拖进房间、单独选中、拖动、绕 Y 转；
2. **示意物就是宝箱本体**（normal 档正式视觉），编辑器里看到的朝向 = 实机出箱朝向，不做第二套换算；
3. **摆完立刻生效**，不需要改代码、不需要重启、不需要跑生成器。

## 为什么必须改（不只是"图方便"）

点位原来是代码按 `22% / 50% / 78%` 沿**房间 X 轴**算的。远征01 `room_05` 是 30×60 的窄深房，X 只有 30 m 宽 —— 三点算出来挤在房心 `±3.76 m` 内，玩家看到的是「同一个位置出了三次箱」。同类问题还有 `room_04`（40×45）、`room_08`（45×40），点位被家具挤成斜角。

本轮同时把**程序兜底**的排布方向改成「沿较长边」：宽房沿 X、深房沿 Z。这只是让没摆点位的房间（远征02、以后新加的房间）不至于退化；远征01/03 已完全由手摆点位接管。

## prefab 与读取链路

### 新增文件

| 文件 | 作用 |
|---|---|
| `scenes/world3d/ChestSpot3D.tscn` | 点位 prefab：根 `ChestSpot3D`（Node3D + `@tool` 脚本），子节点 `Preview` 实例化 `prp_reward_chest_normal_root_top3d.tscn` |
| `src/world3d/ChestSpot3D.gd` | 运行时负责「隐藏预览 + 清碰撞层 + 提供房间本地坐标/朝向」 |

prefab 根带 `metadata/editor_preview_only = true`（`DungeonRoom3D._build_shell()` 里有既有的同口径处理），`spot_front_axis = "+Z"` 与宝箱资产的 `front_axis` 对齐。

### 摆法

把 `ChestSpot3D.tscn` 拖进目标 layout TSCN，改名 `ChestSpot_01 / 02 / 03`（**名字即契约，顺序即 `spot_index`**），拖到想要的位置、绕 Y 转成想要的朝向。

- 远征01：拖进 `expedition_01/f00_<room>_static_layout.tscn`（一房一份）。
- 远征03：拖进 `expedition_03/runtime_rooms/<template>_<签名>_<style>.tscn`（**一份服务同房型的多间房**）。

### 读取链路

```
layout TSCN（ChestSpot_01..03）
  → DungeonRoom3D._authored_chest_spots()      读节点，每次现读，不缓存
  → get_chest_spots()                          手摆优先；一个都没摆才退回 _procedural_chest_spots()
  → Dungeon3D._spot_chest_spot(room, index)    取 offset + rotation_deg + authored
  → DungeonRoom3D.spawn_runtime_chest(..., trust_offset = authored)
  → _instantiate_chest_node()                  只做 Y 贴地（chest_ground_point）
```

四个必须写下来的不变量：

- **坐标用全局变换回算，不用 `position` 直读。** 布局根会被 `_align_static_layout_to_room()` 按本局门向整体旋转（远征01 整层固定转 180°，个别房还有 90° 差），烘焙坐标与本局房间坐标不是同一套。`ChestSpot3D.get_room_local_offset()` 用 `room.global⁻¹ × layout.global × spot.global` 得到房间本地 XZ，写进 TSCN 的坐标才会被正确解释。
- **手摆点位不再吸附、不再避让玩家。** `spawn_runtime_chest(..., trust_offset = true)` 跳过 `_choose_chest_offset()`。否则业主挪完被代码挪回去，编辑器里的工作全白做。Y 仍贴地 —— 摆到台阶上不会浮空。
- **顺序按节点名排序，不按树序。** `find_children()` 的顺序取决于编辑器里的父子登记次序，一次顺手拖动就会变；而 `spot_index` 已冻结在存档计划里，顺序一变读档的箱子会换位置。
- **朝向只绕 Y 且吸附到 90° 整数倍**（`yaw = round(atan2(dir.x, dir.z) / 90) × 90`）。纯 `atan2` 会被家具挤偏成 `-7.63°`、`-157.88°` 这种斜角，箱子斜着立在房里很怪；宝箱本来就该正面朝一个正交方向。

### 运行时表现

- 点位节点自己 `visible = false`，并把预览子树里所有 `CollisionObject3D` 的 `collision_layer/mask` 清零。只隐藏不清碰撞，将来若给宝箱视觉补了物理体会出现「撞到一只看不见的箱子」。
- 宝箱仍由 `TreasureChest3D` 新建，走完整的开箱/账本/存档链路；点位不参与交互、不进 `treasure_chests{}`、不在 `treasure_chest_3d` 组里。

## 远征01：十房逐份摆

数据由 `tools/_probe_chest_spot_layout.gd` 实测导出（跑真关卡、读 `get_chest_spots()`、把房间本地坐标换算成各房 layout 本地坐标）。朝向取「+Z 正面朝房心」并吸附 90°。

| 房 | 尺寸 | 三处点位（layout 本地 XZ） | 朝向 |
|---|---|---|---|
| room_01 | 40×45 | `(0,12.6)` `(0,0)` `(0,-12.6)` | 180 / 180 / 0 |
| room_02 | 40×30 | `(-11.2,0)` `(0,0)` `(11.2,0)` | 90 / 180 / -90 |
| room_03 | 30×40 | `(0,11.2)` `(0,0)` `(0,-11.2)` | 180 / 180 / 0 |
| room_04 | 40×45 | `(13.801,6.263)` `(3.689,-6.195)` `(-14.1,0)` | -90 / 0 / 90 |
| room_05 | 30×60 | `(0,16.8)` `(0,0)` `(0,-16.8)` | 180 / 180 / 0 |
| room_06 | 30×40 | `(0,-11.2)` `(0,0)` `(0,11.2)` | 0 / 180 / 180 |
| room_07 | 25×25 | `(-7,0)` `(0,0)` `(7,0)` | 90 / 180 / -90 |
| room_08 | 45×40 | `(-7.32,13.125)` `(-8.026,0.228)` `(1.5,-12.6)` | 180 / 90 / 0 |
| room_09 | 30×40 | `(0,-11.2)` `(0,0)` `(0,11.2)` | 0 / 180 / 180 |
| room_10 | 30×40 | `(0,-11.2)` `(0,0)` `(0,11.2)` | 0 / 180 / 180 |

`room_04 / room_08` 三点不整齐，是家具避让的结果（原位被工作台/货架占了）。这两间正是最该手调的房。

### 上一轮的朝向是错的（本轮修掉）

上一轮按「x 正负给 ±90、其余给 180」判朝向。那个判据算的是**房间坐标系**，而写进 TSCN 的是 **layout 坐标系** —— 远征01 整层转 180°，于是沿 Z 排布的房间与房心点全部反了。

实测 30 个点里 **11 个朝向错 180°**（箱面朝墙）：

```
room_01  #01 #02    room_03  #01 #02    room_05  #01 #02
room_06  #01        room_09  #01        room_10  #01
room_04  #01（差 90°）    room_08  #02（差 180°）
```

本轮改为「按 layout 本地坐标朝房心 → `atan2(dir.x, dir.z)` → 吸附 90°」，逐点重算并写回。坐标一个没动 —— 只改朝向。

## 远征03：五个美术文件覆盖全部战斗房

远征03 是**随机 flow 关卡**（房型/尺寸/数量按种子抽），但房间美术按**复用键**落盘到 `runtime_rooms/`：

```
文件名 = <template_id>_<signature 前 12 位>_<style_fingerprint>
signature        = size + type + safe_corner
style_fingerprint = ManorShellPlan.style_for(room, dim) 的指纹
                    （由 room_id 是否 HUB + room_type + 短边尺寸纯函数算出）
```

复用键**不含门位**，所以跨种子稳定。已用 seed `77003244` 与 seed `2026` 两轮实测：同族文件一致，只是「哪一局里出现几间」不同。

| 文件 | 承载 | 三处点位（layout 本地 XZ） | 朝向 |
|---|---|---|---|
| `combat_25x25_..._897612` | 25×25 战斗房 | `(-7,0)` `(0,0)` `(7,0)` | 90 / 180 / -90 |
| `combat_30x40_..._e86e98` | 30×40 战斗房 | `(1.5,-11.2)` `(0.786,1.933)` `(1.5,11.2)` | 0 / -180 / -180 |
| `combat_40x30_..._e86e98` | 40×30 战斗房 | `(-9.7,0)` `(1.997,-0.435)` `(11.2,1.5)` | 90 / -90 / -90 |
| `combat_45x40_..._007418` | 45×40 普通战斗房 | `(-11.1,0)` `(0,0)` `(14.1,0)` | 90 / 180 / -90 |
| `combat_45x40_..._68065f` | 45×40 枢纽「大堂」 | `(-15.6,0)` `(0,0)` `(15.515,-0.514)` | 90 / 180 / -90 |

### 三个必须说清的点

**1. 一份文件 = 一组点位 = 多间房共用。** 同文件意味着同一套家具、同一批地砖，所以一组 layout 坐标对每间宿主房都成立。取值方式为「逐点取组内中位数，再选与中位数偏差和最小的那间房整组」—— 不取第一间：房间顺序取决于 flow 展开次序，一次布局微调就会换代表，点位跟着跳。

**2. 同族里还有 4 个文件是历史残留，不摆。**

```
combat_25x25_38083aa33b1a_6110d3.tscn
combat_25x25_38083aa33b1a_645a21.tscn
combat_45x40_6351962d84c2_684203.tscn
combat_45x40_6351962d84c2_926694.tscn
```

它们是旧版 style 算法留下的，当前代码**任何种子都不会加载**（两轮实测均未命中）。往它们身上摆点位不会生效，只会让下一个人误以为「摆了没用」。

**3. 远端03 的 `static_layout_scene_path` 只是锚点。** 变量的值是 `f00_<room>_static_layout.tscn`（文件可能根本不存在），真正加载的路径写在房间 meta 里（`_build_art_layer_only()` 写入）。读变量去实例化对账必然失败 —— 验收用例第一版就踩了，9 条假红。

## 覆盖范围与留白

- **已摆**：远征01 `room_01..room_10`（10 份 TSCN）；远征03 5 份战斗房美术（覆盖全部 COMBAT 房）。
- **不摆**：`start / boss / extraction / shop / reward / 走廊` 一律不摆 —— 它们不参与点位刷箱（`_is_content_room` 早退 / `room_type == "BOSS"` / `authored_layout_peaceful` / 已有 `chest_placements`）。
- **未摆**：远征02（20 间）仍走程序化兜底，玩法不变；要手摆就往对应 `static_layout.tscn` 里拖 prefab，代码不用改。
- 远征03 若要做「同房型每间房点位不同」，需要另立 per-room 覆盖机制（当前一份文件只能有一组），不在本次范围。

## 验收

| 项 | 结果 |
|---|---|
| `--import` 全量编译 | 零 `SCRIPT ERROR` / `Parse Error` |
| `verify_chest_spot_prefab`（扩到两关） | **541 项 / 0 失败 / 退出 0** |
| 远征01 段**先证伪**（临时让 `get_chest_spots()` 忽略手摆） | 退出 1，逐房报「运行时点位不是手摆来源 / 手摆坐标往返不一致 / 挪动点位后读到的坐标没变」 |
| `verify_expedition03_clear_drop_rooms` | **41 项 / 0 失败 / 退出 0** |
| `verify_expedition01_flow_integration` | **531 项 / 0 失败 / 退出 0**（`_force_spot_chest_for` 强制的点位箱落在手摆点位 0 上） |
| `verify_expedition_room_static_scenes` | **仍红，但基线本就红**：暗门缺失（S1–S4）、房型件 metadata 计数、`room_08` 地砖 footprint、boss 运行时门。逐条与「撤掉点位后」的基线一致，**无新增红**；只让 `room_07` 的「未解释差项」把 3 个 `ChestSpot` 拆出来单独计数断言（先前它会把点位当成结构差项，掩盖真正的差异） |
| 解耦门禁 / 文档契约 | violations 0；文档 11 条既有断链 + 1 条既有未登记用例，**无新增** |
| `verify_expedition03_room_whitebox` | **1325 项 / 0 失败 / 退出 0**（只扫顶层 `rt_*` / `cr_*` / `egt_*`，不递归 `runtime_rooms/`，点位不影响组件计数） |
| **未跑** | `verify_reactive_manor_props`、`verify_expedition03_workshop_layouts` —— 两者要求「Autoload 启动前隔离用户目录」，本次没搭套件的 isolated_project_root。已静态核对断言：`verify_reactive_manor_props` 只遍历 `ReactiveProp3D`；`verify_expedition03_workshop_layouts` 只数带 `authored_interior_structure` meta 的节点与 `get_treasure_chests()`（`ChestSpot3D` 两者都不占） |

`verify_chest_spot_prefab` 守五段：

- **A TSCN 侧**：远征01 十房 + 远征03 五份美术各有 `ChestSpot_01..03`、名字连续、带 `editor_preview_only`、`Preview` 是 `RewardChestVisual3D`、只绕 Y 转；
- **B 闭环**：运行时房间本地坐标 ↔ TSCN layout 本地坐标往返差 ≤ 1 cm；
- **C 端到端**：计划为 `spot_chest` 的房真出箱，箱子水平位置与点位差 ≤ 0.16 m（贴地容差）、朝向差 ≤ 1°；
- **D 即时性 + 兜底**：临时把点位挪 2 m，下一次读取立刻跟着变（证明读节点不是读缓存）；无怪房返回 `authored = false` 的程序化点位；
- **E 共享一致性**：远征03 同一 layout 被多房共用时，各房读到的点位必须逐点相同 —— 点位若跟着房间漂，说明坐标没按 layout 本地算。

## 已知风险

- **这些 TSCN 是生成器/工坊产物，不是纯手写场景。** 现有生成器都是「读旧文件 + 局部插入」而不是整份重写，手摆节点会保留；但若有人写「按 JSON 整份重建」并重跑，点位会一起被冲掉。**重跑任何房间生成器之后先跑 `verify_chest_spot_prefab`。**
- 远征03 的 `runtime_rooms/*.tscn` 由「场景工坊」烘焙；README 第 4 条明确「重跑生成器会覆盖同路径文件，重跑前先把手改合并回去」。这条现在适用于点位。
- 点位坐标是**烘焙姿态**下的坐标。若某房的门向改变，布局根会转、点位跟着转 —— 位置仍然对；但「朝房心」这个初始朝向会变成朝别的方向，需要重新看一遍。
- 手摆点位**不做可达性校验**：摆进实心墙或家具里，箱子会卡在里面。运行时不纠正（这正是「听人的」的代价），用例保证「摆的和出的」一致，不保证「摆得合理」。
- 远征03 的复用键由 `style_for` 的纯函数决定，**跨种子稳定**；但如果将来改了 `ManorShellPlan.ARCHETYPES` 的分档阈值，`style_fingerprint` 会漂，全部点位会跟着失效（静默退回程序化）。改分档时必须同时重摆并用两轮不同种子复验。
