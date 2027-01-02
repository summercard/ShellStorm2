# 远征00 陈设破坏与爆裂特效登记

2026-12-28，工程 0.1.0，工作区起点 `d66da055`。关联 WORLD-PLAN、WORLD-INTERACTIVE-CLUTTER、ASSET-PIPELINE、VFX-POOL 与 AUDIO-MUSIC。按[主设计](../design/远征关卡00设计.md)和[特效契约](../14.6_特效系统与制作规范.md)登记 V002 的正式调用。本页只登记资产与引用的验证结果。运行时物理、操作、听感、性能及整关验收另记。

## 分账与资产来源

路径由 [ledger_index.json](../../../assets/registry/ledger_index.json) 解析。下表行号对应本批完成后的工作簿。

| 账本 | 变更 | 核对 |
|---|---|---|
| 场景 v0.1.129 | 主表 1124–1127 的复用范围和日期 | 机械臂 11、数据库 31、矩阵 2、储物柜 55、货架 22，共 121 个主路实例。四个 `ENV-EXPEDITION-VAULT-*` 组件沿用 v001。原始和优化 Blend、GLB、Prefab 共 16 项 SHA-256 与组件清单一致。 |
| 特效 v0.1.79 | 主表 39、50、55 与 3D-特效 40、51、250 补充调用，新增主表 94、3D-特效 282 | FX01-21 金属火星、FX01-32 电弧与 FX01-36 落尘沿用原 Prefab。故障烟由脚本选项 `rising_smoke` 启用。落尘源编号按现有分页从误填的 FX01-29 更正为 FX01-36，FX01-29 归命运火焰。 |
| 音效 v0.2.5 | 主表 106–108、112–114、129–131 补充调用和日期 | `combat.projectile.impact`、`combat.melee.heavy_impact`、`enemy.explosion` 各三条 v002。沿用 AudioManager 的事件、原录音、许可和 OGG，九条母版可定位，九个 OGG 哈希一致。 |
| 总目录 | 仅改四个统计值 | 分账本索引 G11 为 89，总览 D16 为 78，3D Prefab 总控 C12 和 E12 各 74。旧总览其余大类的历史快照保持原样。 |

场景组件的 `art_source/environments/tower_zones/expedition/source/vault/v001/component_packages/{robot_arm,data_core,locker_bank,cargo_rack}/asset_manifest.json` 新增 `runtime_interaction`。按 `data/level_plans/expedition_00/level_plan.json` 的 `furnishing.reactive_vault` 统计 01–10 房实例。04 房 `room_04_Vault_01_data_core` 和 `room_04_Vault_02_data_core` 使用同壳矩阵配置，保留碰撞且不爆炸。原清单的全布局计数包含其他房间，单列运行时计数。未改 01 的共用房间、布局、原始碰撞代理、装甲件和管线的登记。

新增 [FX01-59 源清单](../../../art_source/vfx/vault_burst/v001/asset_manifest.json) 记录 `VFX-VAULT-BURST-3D` v001 的 Prefab、脚本、着色器和 SHA-256。柜顶与数据库爆点寿命 0.86 秒，货物爆点 0.59 秒。火星最多 26 粒，货物用量比例 0.46。每个爆点至多一盏无阴影灯，0.18 秒熄灭，调用方按活动实例数限制最多三盏。以上为配置值。伤害归陈设的实际接触处理。程序着色器无外部模型和贴图，未新增 Blend 或音频母版。

## 复核与遗留

改前副本保留在 `ShellStorm2-backup/2026-12-28_exp00_reactive_registry/before_edits/`。逐格比对，只变更以上登记、关联公式和三条域日志。特效主表 R/S 由工程函数生成，查重、筛选、条件格式及 C/K/L 验证覆盖至 94 行，3D 分页统计至 282 行，修正关联汇总 B17–E17 原有双等号。回读 XLSX 内部 XML 并在内存中重算，新增键为唯一，复制上一行键后两行均显示重复。3D 分页汇总 74 项，引用 GLB 1 项，脚本 74 项，碰撞开启 1 项。无损基线仅重签受影响的 17 个 AssetID、汇总列和 3D-特效专页，资产并集从 1629 增至 1630。

| 检查 | 改前退出码 | 改后退出码 | 结果 |
|---|---|---|---|
| `scripts/check_asset_registry.py --scope structure` | 0 | 0 | 九域。中途总目录快照差一条，已补齐后重跑。 |
| `tools/asset_pipeline/verify_ledger_split.py` | 0 | 0 | 无缺失、额外资产、列漂移或分页差异。 |
| `scripts/check_media_asset_domains.py`、`scripts/check_asset_runtime_naming.py` | 0 | 0 | 媒体三域和运行命名通过，未刷新历史命名债务。 |
| `scripts/check_asset_registry.py --scope full --ledger audio` | 0 | 0 | 185 条。 |
| 同上，`--ledger scenes` | 1 | 1 | 原有 114 处路径缺失，另有 979–981、1020、1130 行远征03墙体 SHA 不符。 |
| 同上，`--ledger vfx` | 1 | 1 | 原有第 19 行 `VFX-VISIBILITY-FIELD-3D` 的 PlayerVision3D 脚本 SHA 不符。 |
| `scripts/verify_reactive_vault_registry.py --evidence` | 新增 | 0 | 17 条关联资产、121 个运行实例，证据位于工作出口 `verification/2026-12-28_exp00_reactive/registry/bindings.json`。 |
| `scripts/check_documentation_contracts.py` | 本专项未取 | 1 | 24 个指向旧 `ShellStorm2-backup` 归档的链接失效，本页无断链。 |
| `scripts/check_art_source_layout.py` | 本专项未取 | 1 | 灯塔岛源目录下四个 `__pycache__/*.pyc` 被 Git 忽略。未动这些缓存，本次五份清单均不在问题列表。 |

完整检查按三域调用 `scan_workbook`，取未截断的 120 项问题集合，按键排序、UTF-8、两空格缩进序列化。改前与改后 SHA-256 同为 `b2af80f893e2f451ca2eedc3ebf778d35c3dd9939e9aeda1a968339e15ef4674`。未接受这些旧哈希或修改路径。最终登记检查没有额外故障注入或非预期脚本错误。未使用桌面 Excel 另存或实测其原生重算。
