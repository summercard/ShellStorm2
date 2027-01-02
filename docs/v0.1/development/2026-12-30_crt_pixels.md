# ENEMY-AI · 四款 CRT 八向机械分件

承接[怪物设计](../design/怪物设计.md)、[甩线怪](../design/甩线怪设计.md)、[滚屏球](../design/滚屏球怪设计.md)和[干扰者](../design/干扰者设计.md)。资产 ENM-ECOSYSTEM-KIT-PIXEL v006，基线 abaaa175 及同工作区的八向图集 v005。

## 原设与绑定

在独立 Godot 工程中复原 d66da055 的四份 wake 模型、色盘、屏幕着色和待机姿势，按 60° 俯角渲染八向参考。Nano Banana 3 生成每款 4 × 2 母版及原生分层，另出六根整线与 7 壳 7 玻璃。母版存入 art_source/enemies/cyber_pixels/ensemble 的 p09 和 p10，各自与原拼页分开。打包时用独立整线替代单屏原层中的线脚，按线口定位，保留插头关节在八个方向的可见性。镜头背面不补第二只眼睛。复建命令为 `python -B art_source/enemies/cyber_pixels/ensemble/build.py p09 p10`，再用同目录上一级的 compile.py 同步正背回退图。运行目录为 assets/art/pixel/ensemble。旧模型只作参考。

- 甩线怪使用蓝灰壳和琥珀眼，右侧线束带橙色插头，随预警末段甩出。黄眼射手使用黄壳和柠檬眼，实际发弹时触发后坐。两者有独立眼屏、机壳、线脚与双天线。
- 滚屏球以七屏组合为原设，按可见性绑定六组机件，按位移驱动翻滚和前顶。通电死亡在第 10 帧切到独立的 14 件。干扰者 A 的两层错位机组、底座和线足按施放和脉冲动作分组。各机体的组件按遮挡合组，并非每台小电视各占一个关节。
- 四款使用 crt8.gd 驱动断电、启动、待机、发现、移动、攻击、受击、死亡及断电死亡。显示高度统一增加 20%，保持碰撞、仇恨、攻击判定和结算。干扰者 B/C、炮塔、机械臂及关卡装配不在变更范围内。

## 实测范围

- Godot 4.7.2 隔离运行 pixel_crt、pixel_enemies、pixel_ensemble、pixel_enemy_light、verify_monster_startup_roar、verify_enemy_attack_stance。四款 32 个朝向、36 组动作、8608 帧，8 次死亡回收。104 款 832 视角共 2857 个有效分件，重复轮廓检查通过。对照 v005，其余 106 款的索引和贴图保持原样。
- 9 本账本共 1635 条记录回读。Windows Desktop、Android Debug、Android Release 三预设通过隔离贴图打包，未做整包发布、实体手机或完整远征通关测试。
- 离线 MonsterLab 图鉴可对照原 3D、播放分件和两类死亡。桌面与手机宽度模拟检查 110 项、845 个视角、5136 组姿态。竖版短片采样游戏骨骼并由图鉴绘制，未录制整局实战。
