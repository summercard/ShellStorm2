# 僵尸入弹闪与绿血 · 2026-12-21

WEAPON-COMBAT / VFX-POOL，0.1.0。[受击设计](../design/战斗奖励与物品流转设计.md#僵尸枪击反馈) · [特效规范](../14.6_特效系统与制作规范.md)

## 变更

用户标注入弹点，要求短闪并飞溅少量绿血。Enemy3D.spray_anchors 共用一次模型截面采样求前后两点，Projectile3D 同次借用 FX01-21 v006，传 entry_position 与 spray_axis。前侧朝来弹方向，一张面片画 60 ms 白绿闪、130 ms 五滴绿血，不使用金属碎屑。后侧保留原 180 ms，不延长总寿命。不改结算和存档。特效账本 v0.1.78。回退时将锚点、调用、预制体及脚本、材质、登记和测试一起还原到 v005，避免影响并行修改。

## 验证

Godot 4.7.2，启动前隔离用户目录。verify_hit_routing_vfx（105 样本）、verify_pistol_burst（无窗口及 Forward+、Compatibility 各 20 发）、verify_weapon_fire_feedback（475）、verify_vfx_pool_lifecycle、verify_combat_vfx_toon_v002（20）均退出 0，无非预期引擎错误。外部隐藏入弹面片的负例退出 1，报「实射没有入弹反馈」。Forward+ 靶场原速 315 帧和特写见 ShellStorm2-work/outputs/20261221_zombie_entry。未跑完整远征及全套。原有 VFX-VISIBILITY-FIELD-3D 哈希问题单列，不覆盖。
