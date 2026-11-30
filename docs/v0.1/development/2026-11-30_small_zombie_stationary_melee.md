# 小僵尸原地近战

2026-11-30 · `ENEMY-AI` · 工程 `0.1.0` · 基线 `1f0973b4` 加开工前工作区改动。本批交付于工作区。[小僵尸近战行为](../design/怪物设计.md#小僵尸近战行为)

## 变更

- 原 `melee_chaser` 在命中当帧写入 7.2 米/秒的前冲，持续 0.16 秒，随后收招制动。动作库的 `attack` 是原地挥击，旧位移在收招才会被物理帧采用。
- 普通与强化小僵尸改走共用的原地近战判定，挥击检查正面 120°、配置攻击距离和视线。命中或挥空都过 0.34 秒收招。站在射程内等待令牌或冷却时播放待机，重新追击时播放跑步。原短突进方案保留在 AI 评审稿中，供有配套动作后评议。
- 独立精英「背枪的裂口爬虫」保留 `armed_rush`。内容数据库《怪物与Boss》I8 同步原地近战描述，验证工作簿内仅此单元格对应的共享字符串改变。

## 验证

Godot 4.7.2，Autoload 前为每个进程隔离用户数据。原始日志位于工程外 `ShellStorm2-work/verification/2026-11-30_small_zombie/`。

| 场景 | 退出码 | 结果 |
|---|---:|---|
| `verify_enemy_attack_stance` 改前反向对照 | 1 | 预期故障 6 项。两档小僵尸均达到 7.2 米/秒，后撤、侧闪和挡墙仍命中，侧闪时收招跟转。 |
| `verify_enemy_attack_stance` 改后 | 0 | 无头与 Forward+ 各通过 56 项。两档命中一次，收招及射程内等待测得 0.0000 米水平位移，离开范围重新追击。后撤、侧闪和遮挡均通过。 |
| `verify_melee_zombie_presentation` | 0 | Forward+ 下通过六段剪辑、14 态、命中采样 48% 、根骨静止和死亡表现检查。 |
| `verify_enemy_light_motion_regression`、`verify_first_elite_growth_flow` | 0 | 受光移动动画、首精英的撤离、成长和副枪节奏通过。 |
| `verify_3d_enemy_behavior_flow`、`verify_enemy_action_recovery` | 1 | 改前与改后分别复现 `fat_zombie21` 缺碰撞预期和收招期望值。 |
| `verify_strong_variant_monsters` | 1 | 改前与改后均报告普通和强化保安的子弹速度断言。 |

五份通过的场景日志均通过日志门禁，所有场景无 GDScript 错误。运行日志有既有外部材质 UID 回退警告。

文档契约检查退出 1，开工前与交付时均报同样的 11 条旧断链。验收注册、运行资产命名与 `git diff --check` 均通过。`ENEMY-AI` 的整体验收状态为部分完成。整关人工手感、全量 core/full 与移动端未执行。
