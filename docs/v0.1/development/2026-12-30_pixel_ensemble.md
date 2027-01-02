# ENEMY-AI · 八向怪物与动作图鉴

对应[怪物设计](../design/怪物设计.md)和[小僵尸原型](2026-12-30_zombie_actions.md)。工作树基线 abaaa175。沿用 ENM-ECOSYSTEM-KIT-PIXEL，版本 v004。

## 接入范围

- Nano Banana 3 按既有角色参考出 26 组八向转面及原生分层。每组四种造型，每组 3 至 6 张透明层。母版在 art_source/enemies/cyber_pixels/ensemble，cast.json 登记造型与动作类型，build.py 读取已分层母版生成色图、法线和遮挡顺序。背罐工两张斜前图将头锚回肩膀。资产索引为 assets/art/pixel/ensemble/index.json。
- src/pixel/enemies/rig_bank.gd 按皮肤获取素材，ensemble.gd 通过骨骼分别驱动行走、发现、攻击、受击及散落。隐藏部件按视角省略，书本少数侧背视角仅可见封皮。贴图面始终平行相机。远征 00 保护原首领、炮塔及巨爪，远征 02 只给骑手绑定新图，蛇头、鳞节和尾沿用原脊线。
- 新增 104 套，87 套走普通、精英和首领皮肤映射，蜘蛛护士单独接入，16 套候选不改投放。原小僵尸仍使用独立的六件八向图。网页按动作参数模拟播放，正式战斗以 Godot 为准。工程外 ShellStorm2-work/monsterlab/MonsterLab.html 为单文件离线图鉴，web/build.py 可再生成，web/test.mjs 可复测。

## 结果与边界

- Godot 4.7.2 Forward+ 使用独立存档目录。tests/verification 下 pixel_ensemble 验证 104 套、832 个视图、3037 个可见分件和 8 类动作，保安射击、受击和散件回收通过。pixel_enemies 验证 93 个绑定和 1488 次朝向。pixel_enemy_light 覆盖 4 个角色各 4 侧手电。pixel_zombie8、pixel_zombie_combat、verify_enemy_attack_stance、verify_monster_startup_roar 回归通过。以上场景退出 0，未报脚本错误。另验收 verify_expedition02_serpent 完整战斗及骑手挂点。
- 离线网页测桌面和 390、320 宽布局，110 条、845 视图、5040 组方向动作无空图或脚本错误。88 条用实测高度对照玩家。未做实体手机、全关卡逐个通关或整游戏发行包测试。9 个账本 1635 行基线一致，Windows Desktop、Android Debug 和 Android Release 预设均用隔离素材镜像核包。
