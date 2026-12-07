# 2026-12-07 · 枪械返航与豌豆手枪命运天赋树

工程 0.1.0，分支 0.3。范围覆盖 FATE-RULES、WEAPON-COMBAT、WEAPON-OWNERSHIP、RUN-SETTLE、UI-HUD、TALENT-PROGRESSION、SPECIAL-ITEMS。[枪械设计 r2](../design/枪械命运天赋树设计.md) · [角色设计 r6](../design/经验与天赋系统设计.md)

## 实施

- 采用玩家 GDD 的三种形态、原 69 节点及九个终极 ID。每层按玩家确认三选一，首层各补一个中路节点，总计 72。普通武器卡按固定数值映射，形态、已购卡数、分歧选择和炮塔配装随 WeaponInstance 读写。分歧写盘失败时撤回候选，保留已购买的卡。
- WeaponTalentCombat3D 投影形态与节点行为。主枪继续使用原开火、弹匣、备弹、池化弹体、伤害和场景生命周期接口，派生攻击最多两层，单个根攻击最多 32 次额外生成。僚机、炮塔和弹核采用程序化几何标记。双弹夹在原备弹账中结算，枪身外观复用既有资源。
- 根据玩家界面草图，K 页沿实际路线排布红色小卡片。每组第五张点亮后展开三个灰色分支，确认的节点变绿，并从该节点接出下一排卡。灰色保留给未点亮状态。其他装备轨也复用 I 键的六边形图腾绘制。可装配技能沿原 I 键控制器及存档路径接入。
- 死亡写入装备枪和保险的原子返航交接，主动退出保存后再处理未保险的物资，成功撤离提交同一批携带物。救援抽签排除直接保留的装备枪与其陈旧副本。角色成长目录移出两片枪械网和三处跨网节点，保留角色 39 格，预算按 39 格重算。

## 验收记录

测试在启动 Godot Autoload 前使用独立的 APPDATA 和 LOCALAPPDATA。Godot 4.7.2.stable，窗口渲染器为 Vulkan Forward+，设备 RTX 4060 Ti。日志与截图在工程外 ShellStorm2-work/probes/2026-12-07_weapon_fate/。

| 项目 | 实测结果 |
|---|---|
| verify_weapon_talent_tree | 两种分辨率各 174 项窗口断言通过，1280×720 与 1920×1080 退出 0。覆盖 72 个目录节点、三选一、存档往返、购卡应用桥、失败回滚、横向红卡绿枝、五格完整续接、散弹／聚焦三连发／僚机和技能装配。 |
| verify_weapon_hologram_ui | 独立档无头回归 565 项通过。核对旧枪分页、六边形轨、购卡退款、模态及训练卡目录。训练卡校验改为逐项对照正式卡身份与顺序，排除已退役的太阳钥印。 |
| verify_weapon_talent_return | 退出 0、0 失败。真实 99F 读回原主副枪、已选分支和保险。一次注入结算写盘失败后重试成功。 |
| verify_expedition_extraction_carry_return / verify_run_settlement_transaction | 退出 0。成功带物返航、死亡事务、写盘回滚和幂等通过。 |
| verify_progression_domain / verify_progression_save_transactions | 退出 0，分别 87 项和 43 项。角色目录拒绝枪族、枪械效果。原档可选字段与结算路径通过。 |
| verify_special_items_system / verify_special_item_assets | 退出 0。108 项技能专项通过。三个节点技能可复用原投掷实体、预览模型和图腾。 |
| verify_expedition_level01_flow | 退出 1。房名、碰撞轮廓、搜索物与宝箱断言失败，装备枪保留断言通过。 |
| verify_base99_rescue | 出现 BASE99_RESCUE_OK，进程退出 1。主线开场 green_face_player cue 报控制器不可用，整条用例未签通过。 |
| 关卡解耦、运行资产命名、成长域依赖、媒体资产域、功能追溯 | 退出 0。 |
| 文档契约 | 退出 1。同开工时的 11 条断链，新增文档与功能追溯通过。 |
| UI 账本 | 依据旧 SHA 定位到源代码历史提交 17c5ce64，确认 UI-SCREEN-INVENTORY-3D 改前已有漂移。回填该行 v004 与本次源码 SHA，逐格核对仅该行 5 格变化。UI 资产门禁余 5 条其他素材哈希差异。分账本全量检查退出 1，目标行未报告差异。 |

九个终极形态的整关通关、首领与密集场景数值、专属模型与动画、物理手柄和长时性能待验。角色正式 XP、点亮写入及效果仍处于原先的开发阶段。
