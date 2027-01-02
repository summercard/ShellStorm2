# ENEMY-AI · 胖子僵尸还原与分件重影修复

沿用[怪物设计](../design/怪物设计.md)和[胖子运行配置](../design/胖子僵尸03运行配置.md)，资产 ENM-ECOSYSTEM-KIT-PIXEL v005。

- d66da055 的 EnemyAvatar3D 将普通和强化胖子映射到 fat_zombie21 v006。按旧包装旋转、缩放和 idle 取样，用 Godot 在 60° 俯角渲染八向参考，再用 Nano Banana 3 生成八向稿和六张独立透明层。两款共用 p00/fat21 母版，维持 2.2 米与 3.3 米原比例。旧 3D 保留在历史中。重建两款的前后回退贴图，其余切片保持原值。
- 初版分件中同一只手有时同时存在于躯干和前后手。打包阶段按遮挡顺序对相邻及跨层的同位置近色重复覆盖去重，零碎残片并入相邻层。逐向比对拼装前后像素，保持静止画面，适当收紧重型等肩部动作。曾以同位置 RGB 差值之和不超过 24、至少 20 像素且超过较小件一半筛查，重叠候选由 494 对降至 0。候选按同视角的部件对计，真实活动关节仍有正常遮挡。
- tests/verification/check_pixel_ensemble_overlap.py 用于后续回归。隔离 Godot 4.7.2 的 pixel_ensemble、pixel_enemies、pixel_enemy_light、pixel_zombie_combat、verify_enemy_attack_stance 退出 0，覆盖 832 方向、2780 个有效分件、1488 次方向与受光回归等。9 本账本回读，三个导出预设隔离素材验证通过。图鉴首屏可选原 3D 同向待机对照，桌面及手机宽度模拟共 5040 组方向与动作通过。未逐帧人工检查全部怪物，未实测实体手机及完整游戏发行包。
