# 2026-12-08 · 角色天赋全息界面 r8 与键位互换

日期：2026-12-08；功能ID：`TALENT-PROGRESSION / UI-HUD`；工程版本：`0.1.0`。
设计依据：[角色经验与天赋 r8](../design/经验与天赋系统设计.md)、[UI 总设计](../design/UI与UX全局设计及全界面清单.md)；工作区基线 `c73d1aa9`，交付状态：工作区。

## 变更与边界

- 按用户参考图重做原 M 键角色长期天赋页。`toggle_character_talents` 默认物理键改为 Y（含关闭提示），`toggle_floor_map` 改为 M；两个 action ID、手柄左摇杆地图动作、角落小地图及探索状态源均保留。过滤长按 echo，两个独占模态不能互相覆盖。K 键枪械成长页不属于本轮修改。
- `src/ui/CharacterTalentPanel.gd` 保留正式 HUD 挂载、节点名和加点信号，改为半透明深蓝三栏：复用现有独立角色模型预览和真实等级/经验，主题进度（金生存、紫机动、青照明续航），中央六边形网，右侧所选节点效果示意、前置和确认区。
- `src/ui/character_talents/CharacterTalentArt.gd`、`CharacterTalentHex.gd`、`CharacterTalentGraph.gd`、`CharacterTalentPreview.gd` 分别负责共用矢量图形、稳定热区/节点表现、真实边和布局、纯显示效果示意。只读既有运行目录与投影，无新增美术运行资源或重复领域规则。
- 39 个节点、67 条前置边不变；最长前置深度分层，沿原轴坐标横向展开。只在拓扑或可用尺寸改变时重新排图；快照刷新保留按钮身份、六边形命中和坐标，避免每次点亮重复写入浮点布局造成漂移。
- 动效：开、关 0.24/0.16 秒淡入淡出；节点悬停、选择、按下与主题高亮缓动；确认提交成功并且阶数实际增加后，节点冲击环/火花、已连接边流光、点数及主题进度反馈；预览切换和循环效果使用真实时间。存档失败只更新权威快照、显示失败原因，不播放成功表现。低帧率、暂停、命中停顿不再拖长节点动效；支持减弱动效即时切换。
- `Dungeon3D` 继续独占模态和暂停仲裁，关闭完成只释放 `character_talents`；UI 不直接改档、点数或战斗字段。原目录 `data/progression/character_catalog.json`、角色成长 schema、效果公式、经验/结算和基地限定不变。正式存档未写入；验收中取得的等级和天赋属于隔离测试档。

## 验证结果

引擎 Godot 4.6.3，真实渲染使用 Vulkan / Forward+（RTX 4060 Ti）。启动前为每个场景设置独立 APPDATA、LOCALAPPDATA 及自定义 `user://`；工程外隔离工程复用现有导入缓存，代码/数据快照与正常游戏运行入口分开。未以 `test_mode` 单独保护正式存档。

| 专项 | 最终退出码 | 实测结果与证据目录（均位于 `ShellStorm2-work/probes/2026-12-08_character_talent_ui/`） |
|---|---:|---|
| `verify_progression_gameplay_integration` · 1280×720 | 0 | 367 项，0 失败、0 非预期脚本/引擎错误。`growth_1280x720_a976cd/`，7 张实渲 PNG。 |
| `verify_progression_gameplay_integration` · 1920×1080 | 0 | 367 项，0 失败、0 非预期脚本/引擎错误。`growth_1920x1080_e5894d/`，7 张实渲 PNG。 |
| `verify_progression_domain` | 0 | 87 项，`verify_progression_domain_67af79/`。 |
| `verify_progression_save_transactions` | 0 | 43 项，`verify_progression_save_transactions_b109df/`。 |
| `verify_dual_weapon_quick_map_fate_flow` | 0 | 物理 M 打开/关闭全图、echo 不误关、探索状态和既有快捷操作通过；`verify_dual_weapon_quick_map_fate_flow_1fb0f8/`。 |
| `verify_gamepad_input_flow` | 0 | 原 13 项手柄运行时绑定与焦点通路通过；`verify_gamepad_input_flow_6beb3a/`。 |
| `verify_cursor_crosshair_flow` | 0 | 40 个检查点，无头（`native_mouse=false`）；`verify_cursor_crosshair_flow_62c320/`。 |

真渲染综合用例通过实际输入事件、真实鼠标控件命中和原成长提交端口，覆盖 Y/M 互斥、长按、方向键焦点、主题切换、全部格/边边界、角色模型、拒绝与重试、成功后一次动效、阶段回收、重复确认、读档重开、39 节点效果示意、行动只读和减弱动效。代表性截图的 21/39 已学状态是测试档经原 XP/结算与加点命令取得，不是绘制的假状态；生产树仍可依玩家正常进度点满。

过程中的单脚本 `--check-only` 因没有 Autoload 上下文而报告 `BlueprintRegistry` 编译错误（引擎退出 0，但验收脚本判失败）；首轮场景冷启动超时（124）和两次实渲失败（1）也保留原日志：慢帧导致基于场景 delta 的结束时机滞后；相同快照重排导致热区微小浮点漂移。分别改用真实时间和独立拓扑缓存后，以上双分辨率最终专项通过。测试主动注入写盘失败，验证失败不扣点/不改阶数，复试成功；最终日志无非预期 SCRIPT ERROR。历史资源 UID 使用路径回退的警告仍存在。

## 门禁与遗留

- 分层门禁及负例、7 个共享机制容器关卡解耦、运行资产稳定命名检查通过；不变更资源台账，也不顺手接收历史哈希漂移。
- 最终功能追溯检查退出 0（48 项注册功能，0 问题）；文档契约退出 1，仍为修改前相同的 11 条历史断链，新增记录及引用未引入断链。
- 工作区卫生检查退出 1：工程内存量 `outputs`、`_scratch`、`_scratch_logs`、`Godot` 目录和 4 条远征运行投影差异。本轮新增产物全部落工程外，不清理其他会话文件、不改关卡投影。
- 交付截图在 `ShellStorm2-work/outputs/2026-12-08_character_talent_ui/`，1280×720、1920×1080 各 7 张，含初次打开、成长网络、点亮、写盘失败、两类效果预览和行动只读。
- 本轮不签收完整远征全流程、全量 suite、物理手柄硬件长测或导出包。真实渲染及领域专项只覆盖本次 UI/输入边界，`TALENT-PROGRESSION`、`UI-HUD` 整体状态不提高。
- 工作区还有独立并行施工内容，不能把本轮验收当作对其余模块的签收。回滚按 `ShellStorm2-backup/2026-12-08_character_talent_ui/before_edits/` 逐文件（共享宿主仅核对本轮接缝）恢复，禁止整树覆盖。
