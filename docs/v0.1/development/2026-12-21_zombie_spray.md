# 僵尸枪击背侧绿血 · 2026-12-21

功能：WEAPON-COMBAT / VFX-POOL。版本 0.1.0。见[受击设计](../design/战斗奖励与物品流转设计.md#僵尸枪击反馈)和[特效规范](../14.6_特效系统与制作规范.md)。

## 变更与边界

用户要求用快速绿色背侧喷溅取代正面火花。Enemy3D 用现有族表和命中高度截面反向求交，再收进半段避免喷溅与身体露缝。Projectile3D 按实际直伤档位和受击体主人传 `spray_axis`；炮台落点不重复喷火花。FX01-21 v005 在同一池实例中互斥切换，三股液流、十二滴、180 ms；附魔动画独立计时。Nano Banana 模型无权限，使用自制程序材质。保留吸收、环境、近战、受击变色和死亡。未改存档、伤害和弹道。特效账本 v0.1.77 仅升级原件。回退时成组恢复本次命中脚本、预制体、材质、验收与对应登记，勿覆盖并行修改。

## 验证

Godot 4.7.2，启动前隔离用户目录，60 Hz。verify_hit_routing_vfx 105 样本、verify_pistol_burst 无窗口及 Forward+ / Compatibility 各 20 发、verify_weapon_fire_feedback 475、verify_combat_vfx_toon_v002 20、verify_weapon_talent_terminals 90、verify_vfx_pool_lifecycle 均退出 0，无非预期脚本错误。外部反向轴并强显白块的负例退出 1，分别报背侧错误和正面残留。小僵尸靶场实拍 315 帧，输出位于 ShellStorm2-work/outputs/20261221_zombie_spray。四种僵尸测非零楼层及多角度锚点，未逐种进远征实拍，未跑全套。台账改前已有 VFX-VISIBILITY-FIELD-3D 哈希不符，不补签无关更改。
