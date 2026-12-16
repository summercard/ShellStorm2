# 项目开发约定

美术制作源统一位于 `art_source/`；动手前另读 `docs/ART_SOURCE_LAYOUT.md`。源参与 Git/LFS，但由 `.gdignore` 与导出排除隔离；正式导入资源原路径保持稳定。当前独立组件源、模型/动画母版、优化母版及必要清单保留最新版本，临时导出与 QA 走工程外工作目录。

适用本仓库。用户的最新明确要求优先于历史文档。开发前必须阅读 `docs/README.md`、`docs/DOCUMENTATION_STANDARD.md`，并在 `docs/v0.1/MODULE_INDEX.md` 找到本次功能及其主设计；没有完整契约时先补设计，再实施改变规则的代码。

- 当前游戏版本由 `project.godot` 决定，不因整理文档自动升级版本。
- 当前设计与工程契约维护在版本的主题文件中；开发变更、运行结果与修复过程记录到 `docs/v0.1/development/`。不在设计正文追加整轮开发日志。
- 保留未实现的用户设计。代码反推只更新当前实现事实，不能把代码现状自动升级为用户设计；历史测试通过不等于当前工作区通过。
- 每项功能明确唯一状态所有者、命令/查询/事件、数据ID与schema、失败/回滚、正式接入和独立验收入口。不要用复制平行实现或仅拆文件代替解耦。
- 自动测试在Autoload启动前隔离用户数据目录。当前runner尚未自动完成隔离，不能仅依赖场景内`test_mode`保护正式存档。
- 验收分别记录退出码、预期故障、非预期脚本错误、未执行项；真实渲染用例使用真实渲染器。不要为了全绿删除目标设计或直接放宽旧阈值。
- 涉及内容/资产时同步相应表格与运行时映射；哈希漂移先核对变更来源，不批量接受当前文件掩盖差异。
- **NPC 与怪物（含精英、Boss）本体一律用骨骼动画与蒙皮，不得用节点动画。** 新制、重制、替换和转正按 `docs/v0.1/16.1_角色美术制作与动作导入流程.md` 的「NPC 与怪物骨骼蒙皮硬规则」验收；旧节点驱动仅记为待迁移，不作为新资产先例。
- 交付前运行 `python3 scripts/check_documentation_contracts.py` 和变更所需的相关验证，并更新独立开发记录及受影响功能状态。文档检查不代替语义审查和运行验收。
- **新增/修改远征关卡前读 `docs/v0.1/关卡接入规范.md`**：通用机制按「能力」分支，关卡专属内容按「ID」分支，两者不许混。交付前运行 `python3 scripts/check_level_decoupling.py`（扫描 `Dungeon3D` 等 7 个通用机制容器，发现 `"expedition_0N"` 出现在活代码即退出 1）。`TowerDescent3D.gd` 属关卡装配器，按 ID 分支合法，不在扫描范围。
- 新关卡场景美术使用 `shellstorm2-level-scene`，先读 `docs/v0.1/10.1_3D场景美术生产流程.md` 与 `docs/v0.1/10.3_新关卡场景验收标准.md`；地墙门 UV 固定，整关仅颜色、法线、金属度三张 Nano Banana 3 图。白盒与关卡接入仍走 `09-level-plan-authoring`；历史色盘、半图和旧制作链不是新关验收标准。
- **怪物刷新图是关卡设计正式附件。** 用户要求打开「怪物刷新图／刷怪图鉴／刷怪示意图」时，先查 `docs/v0.1/design/README.md` 与对应关卡主设计，直接打开已登记 HTML，不从 `outputs/` 重找或重画。远征00固定入口是 `docs/v0.1/design/refs/expedition00/远征关卡00怪物刷新图.html`，远征01是 `docs/v0.1/design/refs/expedition01/远征关卡01怪物刷新图.html`。共用生成器 `scripts/embed_exp01_atlas_images.py`，用 `--level expedition_00` 指定00（省略时默认01），各关编成与附件独立；制作、命名、数据同步及重拍规则见 `docs/v0.1/design/关卡设计与制作流程.md` §5.3。关卡刷怪配置或相关美术变化后，按规范同步正式附件；没有正式图的关卡明确标为待制作。
- Godot 运行资产（`components/`、`runtime/`）的路径不含版本号：替换一律覆盖同路径同名文件，版本号只写 `art_source/`、`asset_manifest.json`、台账版本列与 Prefab 根节点 `metadata/asset_version`。交付前运行 `python3 scripts/check_asset_runtime_naming.py`（`core`/`aggregate`/`full` 套件已内置该门禁）；新增带版本资产会被拒。存量去版本化按 `docs/v0.1/development/2026-09-17_godot_asset_deversioning_plan.md` 的套件原子批推进，每批完成后重跑 `--update-debt` 缩表。

当前风险见 `docs/v0.1/audits/2026-09-12_engineering_audit.md`。不因本约定额外要求重复审批；在已授权范围内持续完成工作。
