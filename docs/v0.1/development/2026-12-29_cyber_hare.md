# PLAYER-MOVE / WEAPON-COMBAT · 十六向赛博兔试验

独立验证，不变更正式角色、关卡或玩法。基于 bunny01 的 electronic_mask_reference.png，经 Nano Banana 3 出半圈九视图，另外七面镜像，枪与枪口单独计算。每格128px，按 S 至 E 至 N 至 W 顺序，每步22.5度。胸标和持枪侧也随镜像翻转，不作为正式换装资产。

art_source/characters/cyber_hare 下 build16.py 生成分层 PSD、色图、近似法线和 rig；cubism 沿用八向实验的外部写入器和 PurismCore，16套模型共130个分件，每套26个姿势校验通过。Godot 读 poses.json，不依赖官方 Core，未验官方编辑器。

沿用八向试验的隔离启动方法，入口改为 tests/cyber_hare/show.tscn 与 combat.tscn。Godot 4.7.2 Forward+，studio、ab、base12、base21、00、02、03、99、combat 均录完，日志无 ERROR，无预期故障。01实战过门成功，60发、10次扣血、330伤害、3击杀。其余为场景采样，非全关通关。未测性能和全套换装。回退直接退出测试场景。
