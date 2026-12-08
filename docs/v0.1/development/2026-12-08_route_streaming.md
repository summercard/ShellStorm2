# 98F 裂口与 97F 附楼跨房间显示修复

日期：2026-12-08；功能ID：WORLD-PLAN / WORLD-GATE / ENEMY-AI / WORLD-LOOT / SAVE-PROFILE / PERFORMANCE-RUNTIME；工程版本：0.1.0；分支：0.3；工作区基线：`c73d1aa9`。交付：工作区修改，未提交、未打包。

设计依据：[97F 北向电缆支路布怪 r3](../design/97F北向电缆支路手摆布怪设计.md#3-owner接入和状态)、[98F 固定编成](../design/主线开场重制_99F至98F.md#91-98f区块00四房)、[统一流送契约](../05_技术施工_关卡生成与爬楼.md#9-门楼层流送区段卸载与刷怪)。用户明确只修跨房间问题，不调整亮度、灯具、手电筒或电量规则。

## 1. 问题与实施

- 修复前正式场景隔离探针确认，98F 裂口、97F 接驳厅与主廊的中心双向视线均无遮挡，旁边实体墙正常阻挡；两个接口未进入房间流送图。98F 跨出裂口时办公室 3 只活怪从运行树卸载，退回才恢复；97F 在接驳厅时长廊 0 只，跨线后突然生成 20 只，退回又归零。修复前日志为工程外 `probes/2026-12-08_route_visibility_1533/route_visibility.log`。
- `RoomGraphRuntime.gd`：在原图合并装配器提供的同层、双向流送连接，仅接受有效端点，不覆盖普通门边。没有新增存档门状态或地图揭示事实。
- `OfficeNorthRoute3D.gd`、`Floor97Encounter3D.gd`、`TowerDescent3D.gd`：登记办公室↔北接驳通道、97F 南前室↔主廊两条永久连接，主廊↔两间办公室由各自现有交通门决定。`RoomDoor3D.gd` 只发布开启至完全关合的流送状态变化，门动画、权限、碰撞和自动关闭不变。没有增加跨楼层边或修改北端传送事务。
- `Dungeon3D.gd`、`Enemy3D.gd`、`LevelPlanValidator.gd`：把预置实体准备与 `activate_on_entry` 自然唤醒门槛分开，统一提交敌人运行状态并更新最终落点的原空间索引。开放邻房保持 `SHELL_READY`；跨界降级不抹去上一次视野裁决，当前房仍按原 AI 运行。办公室三只保留首次入房触发与实体跨裂口引导；原有编成、数量、布局、直接受击唤醒与 21m 物理视野不变。
- 恢复原活怪、HP、稳定 ID、固定箱以及已落地物品，未访问的邻房不冒充访问历史；进房仍走既有待交付宝箱奖励与首次角色战斗入场窗口。保持原存档 schema 和 97F 续档回到 98F 门厅的定位。墙、雾、灯光、手电筒、相机及资源文件没有调整；壳体尚无灯开关时仅避免把原有开关存档误写为关闭。
- 折返验收中另识别出同一房间延迟导航刷新不在 `RuntimeDetail` 内挂树，造成重复 Region 无法随休眠释放。`DungeonRoom3D.gd` 复用每房唯一 Region 并保持在原细节根之下，保留原网格算法和尺寸，不新建导航或碰撞几何。重复加载后对存活 Region 数与父级做断言。

## 2. 验证

Godot 4.7.2；每次启动前均设置独立 APPDATA、LOCALAPPDATA、XDG_DATA_HOME 和 XDG_CONFIG_HOME，并用无 Autoload 的预检项目确认实际用户数据目录。所有验收使用正式场景及原房间位置权威；自动样本只移动隔离角色并经原入房链提交，交通门经正式交互候选开启，不手造连接状态。真实渲染为 Windows Vulkan Forward+、RTX 4060 Ti、1280×720。

| 验收入口 | 结果与限制 | 日志（相对本轮探针目录） |
|---|---|---|
| 原故障探针对照 | exit 0，无脚本/引擎错误；98F 站在外侧时原办公室 3 只仍在，97F 转角前已存在 20 只、视野放行 15 只 | `old_probe_retest.log` |
| `verify_floor97_access` 第一轮扩展 | exit 0，309 项、0 失败，无脚本/引擎错误；另有 4 次导航同步重叠告警 | `floor97_core.log` |
| `verify_floor97_access` 补齐导航所有权及灯态保留 | 场景 exit 0，312 项、0 失败，0 脚本/引擎错误及导航同步告警；共享 `Dungeon3D.gd` 在运行期间由并行任务改动，外层完整哈希守卫按规定返回失败，不作为固定版全量签收 | `final_logic/run.log`、`result.json` |
| 同专项最终 Forward+ 实渲 | **exit 0，322 项、0 失败，0 脚本/引擎错误、0 导航同步告警**；11 个本批代码/验收输入哈希在运行前后一致。原模型挂接、两处截图、活怪/箱/掉落、侧门及内存续档均通过 | `final_render/run.log`、`result.json`、隔离 user 中的 `route_visibility_shots/` |
| `verify_room_graph_persistence_services` | exit 0，原存档兼容及流送规则通过，含闭门覆盖禁止、无效端点及跨层拒绝、解除连接 | `final_graph/run.log`、`result.json` |
| `verify_enemy_stimulus_activation` | exit 0，既有普通敌人的近距离/受击唤醒与楼层隔离通过 | `final_stimulus/run.log`、`result.json` |

原始故障及实渲对照：98F 裂口内/外办公室怪均 `present=3, visible=3`；97F 转角前/折返均 `present=20, visible=15`，移至旁边实体墙遮挡机位为 `present=20, visible=0`。这些是玩法显隐查询结果，不等同于同一画幅中实际投影的怪物数；最终两处相机视锥内各 3 只原模型均已实际挂接。开着门折返不换实例，门完全关闭后才休眠；重开恢复同一持久 ID 和 HP。远离路线仍能卸载，已开箱、原地面掉落、首次预置与访问历史分别验收通过。

第一次 Forward+ 试跑碰到并行远征入口正在修改 `TowerDescent3D.gd` 时的缺失方法编译错误，并因场景无法启动到达 330 秒超时；该次不计通过。最终采用上述正常工作区复跑，已经实际进入两处场景、截图并完成所有 322 条断言，不使用替代脚本或放宽断言。最终实渲仍有 493 条资源 UID 文本路径回落警告，原故障探针已有 492 条同类告警；不把已有资源警告称为零警告。

## 3. 工程门禁、保护与遗留

- `check_level_decoupling.py`：exit 0，7 个共享机制容器 0 违规；`git diff --check`：exit 0；`check_asset_runtime_naming.py`：exit 0，原命名欠账保留。
- `check_documentation_contracts.py`：改前、改后均 exit 1，11 条历史断链逐项相同（仅索引所在行号随本次记录插入变化）；本批新增断链 0 条。
- 本批没有修改项目版本、场景/美术、碰撞、怪物资产、刷怪数、游戏亮度、手电筒消耗或存档格式，不需要新增资产台账行。游戏中的原档没有由测试写入。程序代码、设计与专项入口已更新；各功能整体仍保持原有 `partial` 等状态，不以专项通过代签整关。
- 未执行从新档到附楼全过程的真人按键实走、全库 smoke/core/full、整关帧预算、移动设备长测、导出和发布。其他并行任务的远征入口等修改不属于本次交付，保留原文件上的并行修改，不整树回滚。
- 工程外证据：`ShellStorm2-work/probes/2026-12-08_1634_route_streaming/`；逐项改前备份：`ShellStorm2-backup/2026-12-08_1634_route_streaming/before_edits/`。
