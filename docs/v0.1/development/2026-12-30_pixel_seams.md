# ENEMY-AI · 像素怪物接合与纯色验收

沿用[怪物设计](../design/怪物设计.md)。工作区基线 08cc0924，资产 ENM-ECOSYSTEM-KIT-PIXEL v007。

红衣小僵尸抬身时脚仍按原步幅落地，身体下缘和腿的像素重叠不足。网页过去还独立估算部分动作。现在图鉴使用实际骨架采样，默认以纯色无遮挡预览红衣小僵尸，也可切回场景。

- 复用 105 套八向原生分层与法线。contacts.py 在离线打包时从现有分件计算接点，游戏在姿态完成后校正相对位移。95 个方位的同层多件或薄接缝采用整像素行程限制，对应局部旋转收紧。死亡散落、碰撞与命中不受约束。两份构建脚本需 Pillow、NumPy 和 OpenCV。仅更新接点可直接执行 `python -B art_source/enemies/cyber_pixels/contacts.py`。
- 隔离运行 tests/verification/pixel_seams.gd 记录八向待机、移动、发现、攻击和受击。运行 tests/verification/check_pixel_seams.py 读取同口径的前后 poses.json。按图集原像素八邻接检测，排除原有符纸、喷水、泡沫装饰，面积至少 20 像素的独立主体区域计入。151232 帧中异常从 6975 降至 0。此检查不能排除微小裂隙和任意状态叠加的瞬时问题。
- Chrome 桌面、390 与 320 像素宽模拟手机验证了 110 个图鉴条目。网页红衣僵尸 1432 帧中明显分离由 135 降至 0。Godot 的 pixel_zombie_combat 验证真实命中、受击和死亡回收。pixel_zombie8、pixel_enemies、pixel_ensemble、pixel_enemy_light、pixel_crt 回归通过。未做整局通关或实体手机验证。
