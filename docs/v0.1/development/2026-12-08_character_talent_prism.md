# 2026-12-08 · 角色天赋 r9：外围 GUI 回归棱镜线框

日期：2026-12-08；功能ID：`TALENT-PROGRESSION / UI-HUD`；工程版本：`0.1.0`；工作区基线：`c73d1aa9`。
设计依据：[角色经验与天赋 r9](../design/经验与天赋系统设计.md)、[棱镜线框 §6.2](../design/UI风格规范_棱镜线框.md#62-角色天赋页中央成长网络的局部例外2026-12-08)。交付状态：工作区。

## 变更与边界

- 按用户截图红框保留中央成长网络。`CharacterTalentArt.gd`、`CharacterTalentGraph.gd`、`CharacterTalentHex.gd` 三份文件与本轮改动前备份逐字节一致。中央两条标题、画布定位、39 个节点、67 条有向前置、节点热区、主题色、光效、淡入／淡出与成功点亮表现保留；原全屏压暗色不变。
- `CharacterTalentPanel.gd` 的顶栏、角色档案、详情、底栏使用共用 `UIPalette.PRISM_*` 和 `UIStyleFactory`。撤掉外围切角厚边、彩色发光板、重复英文装饰、角色预览的装饰扫描和多层边框；改为方角半透明底衬、1px 分隔线、2px 焦点角括号。底衬 alpha 0.42，顶底读数区 0.50；主行动为近白底深墨字，禁用态为弱底衬及钢蓝字。分区颜色只用于内容图标和进度；拒绝与成功使用原棱镜语义色，避免整栏闪光。
- 字体沿用项目棱镜的内置基础字体，1280×720 设计坐标中主标题 26、等级及关键读数 22–24、分区标题 18、按钮 14–18、正文 15、辅助标签 12–14；以 1–4 的明确字距档位排印。数字统一为 `当前 / 总量`，使用真实目录文案；`Y`、`M`、`ESC`、`TAB` 采用共用白方键帽，返回与确认按钮文案不混入装饰符号。
- `UIStyleFactory.gd` 新增按字距缓存的 `make_prism_tracking_font()`，兼容保留旧 `make_prism_font()` 的共享缓存行为。`apply_prism_button()` 增加可选 `animate_scale` 与 `exact_tracking` 参数，默认行为不改；角色页选择固定输入热区并复用标准按钮状态、音效与字体。其余页面无需改用新参数。
- `CharacterTalentPreview.gd` 保留真实效果参数映射与各类示意动画，改用共用字体、细线和中性底衬。完整说明只在详情正文显示，避免预览区重复缩字；效果数值和单位保持正确来源。
- `verify_progression_gameplay_integration.gd` 扩验字体档位、共用样式、无光晕边框、四个键帽、固定按钮尺寸、中央原位置以及全部 39 个天赋的文案完整与分区不重叠。底层经验、加点、目录、存档、输入绑定、场景宿主和其他正式页面不修改。

## 验证结果

Godot 4.6.3；真实渲染：Vulkan / Forward+，RTX 4060 Ti。使用工程外独立运行快照，在 Autoload 启动前隔离 APPDATA／LOCALAPPDATA 及自定义 `user://`。最终验收的三份显示代码及测试脚本与工程现行文件一致。所有画面均为本地游戏实际渲染。

| 验收 | 退出码 | 结果／证据（`ShellStorm2-work/probes/2026-12-08_character_talent_prism/`） |
|---|---:|---|
| `verify_progression_gameplay_integration` · 1280×720 | 0 | 716 项，0 失败，0 非预期错误；`prism_1280x720_14028d/`，7 张实拍 |
| 同专项 · 1920×1080 | 0 | 716 项，0 失败，0 非预期错误；`prism_1920x1080_a2d315/`，7 张实拍 |
| `verify_graphics_settings_ui_flow` | 0 | `verify_graphics_settings_ui_flow_5fc34c/`，画质设置与暂停页正常 |
| `verify_dual_weapon_quick_map_fate_flow` | 0 | `verify_dual_weapon_quick_map_fate_flow_6ab44c/`，地图、原快捷键及焦点交接正常 |
| `verify_gamepad_input_flow` | 0 | `verify_gamepad_input_flow_7a5700/`，13 组映射及设施菜单焦点通过 |
| `verify_cursor_crosshair_flow` | 0 | `verify_cursor_crosshair_flow_cc8bce/`，40 项，无头（`native_mouse=false`） |
| `verify_main_entry_cinematic_flow` | 1 | `verify_main_entry_cinematic_flow_ed1196/`，17 条既有入口相机／场景契约失败；同一隔离快照只换回改造前三份显示代码，`entry_baseline_76867a/` 同为退出 1，17 条错误逐字一致。未修改旧阈值或入口代码。 |

- 正常和写盘失败后重试均由正式成长命令执行；失败不扣点、不增加阶数、不播放成功反馈。已学状态来自隔离测试档。正式玩家存档未写入。
- 分层门禁及自测（18 拒绝例／8 允许例）、运行资产命名检查均退出 0；四份变更脚本语法检查和文本 diff 检查通过。资产 UID 路径回退警告仍存在。
- 最终功能追溯检查退出 0（48 项，0 问题）。文档契约退出 1，仍为 r8 记载的 11 条历史断链，无本次新增断链。工作区卫生检查退出 1，同为 4 个存量工程内产物目录和 4 条关卡运行投影差异；本次输出全部遵循工程外目录规范，不清理其他会话文件、不重生成关卡。

## 遗留与交付

- 截图位于 `ShellStorm2-work/outputs/2026-12-08_character_talent_prism/`；1280×720、1920×1080 各 7 张，包含完整网络、可点亮、真实点亮、存档拒绝、两种效果预览和行动中只读。上一轮 r8 产物保留供对照。
- 不签收旧入口相机契约的修复、完整游戏全流程、全量套件、目标硬件长测或导出包；本轮不提高两个功能的整体实现状态。项目内其他并行修改不属于本次 GUI 交付。
- 回滚依据：`ShellStorm2-backup/2026-12-08_character_talent_prism/before_edits/`；按本轮改动逐文件比较后恢复，不覆盖其他会话的更新。
