# ENEMY-AI · 小僵尸发现、攻击与受击

对应[怪物设计](../design/怪物设计.md)及[八向六件母版](2026-12-30_pixel_enemy_zombie8.md)。基于 abaaa175 工作树，复用 ENM-ECOSYSTEM-KIT-PIXEL v003，不改母版、账本资源版本和手调关卡。

- 普通小僵尸随确认目标的转身、起吼、追击抬头张手。攻击跟随前摇与收招时间，命中和挥空都挥手，首个收招帧保留伸展峰值。方向性受击以存活扣血为准，0.28 秒内回弹，连续命中从当前偏移接续，死亡直接复制当帧骨姿态。头顶感叹号和飘字按相机上向与像素实际高度避让。
- 入口为 src/enemy3d/EnemyAvatar3D.gd、Enemy3D.gd 和 src/pixel/enemies 下 monster.gd、zombie8.gd。沿用原有 AI、扣血、掉落与回收，未给其他皮肤套用该骨架。新增项目技能 shellstorm2-pixel-monster，含模型分层模板、只读检查器和隔离验收流程。
- Godot 4.7.2 Forward+ 隔离用户目录下，tests/verification 中 pixel_zombie_combat 45 项、verify_enemy_attack_stance 56 项、verify_monster_startup_roar 229 个样本通过。pixel_zombie8 检查 8 向 6 骨与死亡回收，pixel_enemies 覆盖 93 项共 1488 次面片检查，pixel_enemy_light 四侧手电通过。六个场景退出 0，日志无错误。分件检查通过，10 组故障副本均被拒绝。
- 动作录像由固定状态分镜实渲，源 565 帧，发现、攻击、受击与死亡按半速输出。战斗状态由独立夹具推进真实 AI，未做逐关通关、移动端或发行包复测。
