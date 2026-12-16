# 关卡场景四步交付 r8

2026-12-16 · 工程 0.1.0 · ASSET-PIPELINE / WORLD-PLAN · 工作区基线 `9ed2adeb` 加改前未提交内容。取代 [r7 阶段划分](2026-12-16_scene_delivery_r7.md)，历史任务按原批次留档，不更改已有关卡状态。

- [制作流程](../10.1_3D场景美术生产流程.md#流程)与[基本流程图](../design/refs/level_scene/关卡场景基本流程图.png)：原 S0、S1 合为设计文档与白盒；原 S2、S3 的颜色图、S4 的源模型合为单文件带色整房。其余两图、模型导入、全关拼装与主设计回填写在同一步；取消独立游戏样房。最后保留原整关实测。
- [验收标准](../10.3_新关卡场景验收标准.md)、[开工单](../design/refs/level_scene/场景开工单.md)、[出图说明](../design/refs/level_scene/出图提示词.md)、[关卡流程](../design/关卡设计与制作流程.md)及场景启动入口同步。A07 改查正式房间、白盒和更新的主设计，原过门、接缝、灯态、遮挡和性能检查保留。整关预检仍需三图和实测样本。
- 新通用墙目标 **12.9 m**。对照[远征 00 结构投影](../../../data/level_plans/expedition_00/level_plan.json)与[共用直墙](../../../assets/art/environments/tower_zones/battle/runtime/common_components/wall_standard_5m/wall_standard_5m_root_top3d.tscn)：旧视觉 11.9 m、逻辑 12.0 m，GLB 位置范围 Y≈0–11.9 m。现有 12 m 层距的兼容性须在具体关卡制作时核实。本次未迁移存量机器契约、白盒或场景，未付费出图、执行 Blender/Godot 制作或实机验收。
- 验证与恢复：工作记录在工程外 `ShellStorm2-work/sessions/2026-12-16_scene_delivery_r8/`。回退前对照 `ShellStorm2-backup/2026-12-16_scene_delivery_r8/` 的 `before.json`、`after.json` 和 `before_edits/`，只复原与交付签名一致的目标，保护并行手调，不做全仓回滚。

## 验证结果

- 文档契约、场景预检 14 项合成测试、旧墙高契约、关卡解耦、运行命名增量检查和本次涉及路径的 `git diff --check` 均退出 0。隔离初始化复制四步及十二项验收；空包按预期阻断（退出 1），固定 UV r1 摘要未变。未把旧墙高通过写成 12.9 m 已在游戏落地。
- 场景入口格式检查退出 0，七处现有入口的正文和界面描述逐文件哈希相同。全局镜像总检仍报 33 项、工作区总检仍缺无关的 `shellstorm2-vfx-library-import` 来源（各退出 1，输出与改前逐字节一致）；本次没有修补其他入口。
- 网页离屏加载受阻，改用本地字体离线排版；PDF 检查五页 A4 均有文字、无空白，网页内嵌图与项目流程图一致。只核对网页内容与结构，未对网页作浏览器截图验收。
