# 新关卡场景美术流程与验收切换

2026-12-16 · 0.1.0 · `ASSET-PIPELINE / WORLD-PLAN` · 原工作区基线 `9ed2adeb` 加既有未提交改动。依据本轮业主要求把白盒交接、按效果图拆件、统一 PBR 图集、独立预制件、样房与实机复验固化为可复用流程。适用新关卡，不要求既有关卡当场重做。

- [10.1 制作流程](../10.1_3D场景美术生产流程.md)替换 r5；[10.3 验收标准](../10.3_新关卡场景验收标准.md)作为新关场景放行主文；[关卡流程](../design/关卡设计与制作流程.md)保留结构和刷新图职责。[开工单](../design/refs/level_scene/场景开工单.md)、[出图说明](../design/refs/level_scene/出图提示词.md)、[分区图](../design/refs/level_scene/UV固定分区.png)、[坐标](../design/refs/level_scene/atlas_contract.json)随工程维护。原设计表只澄清显式端口和旧式 lane 的适用范围，不改生成规则。
- `shellstorm2-level-scene` 为场景制作入口，替换旧 `scene-full-pipeline` 和 `00-battle-room-layout-assembler`、`01-battle-room-type-art-authoring`、`02-battle-room-component-decomposer`、`03-battle-room-instance-layout-authoring`、`04-battle-room-runtime-assembler`。旧目录移出发现路径，保留原文件。`09-level-plan-authoring` 负责白盒及接入；原 `02b` 导入与公共色盘设施工具因仍有存量和跨域调用，只保留兼容用途，不能作为新关放行入口。远征 03 专用工坊规则继续有效。场景责任索引、主账本索引/技能页和场景账本说明同步，不改资产主表和无损基线。
- [预检工具](../../../scripts/level_scene.py)离线生成工作包和无字格位指导图，校验版面、三种模型回执字段、提交文件及 SHA、绑定清单、采样覆盖和峰值、箱架连排。以仓储母图原始 `rects.json` 仓库记录核对全部 43 格；固定 10 格，装饰示例 33 格。旧样房只作坐标/布置来源，禁止把本地派生法线、ORM 与半幅裁剪当新规通过。
- 候选验收：Cindy 格式检查 0；[合成测试](../../../scripts/test_level_scene.py) 14 项通过。独立空包试用发现房表缺失提示顺序及改名保护带问题，已修复并补回归。重复初始化拒绝覆盖、未填房表拒绝通过，均为预期退出 1。工作区级镜像检查原有无关来源缺失，四副本总检原有 33 项，不借此覆盖无关技能；本批另按完整文件哈希检查。证据在工程外 `ShellStorm2-work/sessions/2026-12-16_scene_pipeline_r6/logs/`。
- 未执行收费出图、模型重导、场景改造、游戏实机和设备帧时测试；未将流程交付当成新关已验收。正式项目运行规则、资产与图鉴保留原样。

回退：工程外 `ShellStorm2-backup/2026-12-16_scene_pipeline_r6/` 的 `before.json`、`targets.json` 记录源路径、归档和哈希；先核对当前目标仍匹配交付指纹，再按 `before_edits/` 与 `skills/` 恢复对应文件，旧入口按 `park` 对照恢复。只撤销本批新文件，不覆盖后续手调。恢复后复查文档、资产索引、镜像和入口发现。
