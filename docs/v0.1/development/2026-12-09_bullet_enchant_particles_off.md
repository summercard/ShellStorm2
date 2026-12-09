# 关闭子弹飞行附魔粒子

日期：2026-12-09；功能ID：VFX-POOL / WEAPON-COMBAT；工程版本：0.1.0；工作区基线：`534541ab`。交付：工作区修改，未提交、未打包。

来源：主人原话「子弹上附着的粒子特效都帮我关掉 太卡了」。按既有 `BULLET_TRAIL_VISIBLE` 的先例改为**总开关关闭**，不删实现、不改美术资产。

设计主源：[14.6 特效系统与制作规范 §3.5a](../14.6_特效系统与制作规范.md#35a-弹体附魔持续粒子附件2026-11-18修订)。

## 1. 实现

- `src/framework/GameDesignConfig.gd` 新增 `BULLET_ENCHANT_PARTICLES_VISIBLE := false`，与尾迹总开关并列，注明回 `true` 即完整恢复。
- `src/vfx/projectile_enchant/ProjectileEnchantParticleBase3D.gd`：`set_emitting()` 消费开关。关闭时不 `restart()`，`emitting=false`、`particles.visible=false`、`speed_scale=0`；新增静态查询 `particles_enabled()`。
- **关键约束：附件根仍随本发可见。** 七盏附魔灯是 `Enchant_{key}` 的直接子节点，若按旧写法把附件根 `visible` 一起关掉，灯会跟着熄掉，等于顺手改了上一轮的灯光验收。因此把「粒子可见」与「附件根可见」解耦：`visible = _active`，粒子侧单独关。
- 快照加 `particles_enabled` 与 `attachment_visible` 两个字段；原有 `visible` 语义保持「粒子可见」（关时 false），不偷改字段含义。
- 未动项：七份 v004 Prefab、amount 分摊 `max(1, floor(B_i/N))`、寿命/曲线/随机/贴图、附魔灯（能量 1.15 / 范围 1.75 / 唯一启用 / 混色平均）、标准弹壳芯染色、命中特效、特殊弹模块、力量滚石、存档。

## 2. 性能口径

每发弹每个命中属性挂 1 个 `GPUParticles3D`，`ProjectilePool3D.max_pool_size = 128`。关闭后这部分为 0 次粒子模拟、0 个粒子 draw pass。**未改**：每发弹仍会实例化属性附件节点（灯宿主），节点与粒子 buffer 的内存占用不变；若后续实测仍卡，再评估「不实例化粒子附件、只留灯宿主」的改造。

## 3. 验证

`run_weapon_hologram_qa.py --scene projectile_enchant_visuals --logic`，Godot 4.7.2，独立工程副本与隔离 `APPDATA/LOCALAPPDATA/XDG_*`：

- **18189 项检查、7 条失败、exit 1**。7 条全部是「标准弹可见主体来自首属性：fire/ice/poison/lightning/bounce/homing/return」，与同日 [CHANGELOG](CHANGELOG.md) 记录的改前/改后状态**同数量、同文案**（旧表现断言，与现行 `_uses_enchantment_body_visual()` 返回 false 的主体路由不符），不是本次引入，也未因本次改动增加。
- 关粒子后的运行态断言全部通过：飞行中 `particles.emitting=false`、`visible=false`、`speed_scale=0`，容量仍为 `authored/N`；附件根 `attachment_visible=true`，附魔灯照常点亮（`_check_enchantment_light` 未失败）。
- 检查数仍为 18189：本次断言为等量替换（单条换单条 / 单条换两态一条），未删判据。
- 日志：`ShellStorm2-work/verification/weapon_hologram/20261209_175859_ea9fe1/`（`result.json`、`verify_projectile_enchant_visuals_logic/scene_console.log`）。
- 未执行：真实渲染截图（`--logic` 档不含截图）、满屏弹幕帧预算实测、Android、整局人工验收。本次是开关改动，不接受"逻辑通过"代替实战流畅度确认。

`check_documentation_contracts.py`：改后 exit 1，7 条既有断链与改前逐条相同（`CREATION_PIPELINE_OUTLINE`、`PRODUCTION_FRAMEWORK` 两张图及 5 条 11-17/11-18 历史记录），本次新增 0 条。

## 4. 影响面与遗留

- 关粒子后子弹可见物剩：原弹体/特殊弹模块本体 + 弹芯弹壳染色 + 附魔灯。命中特效不在本次范围。
- 既有专项断言同步为「两态都成立」：开关开时断言持续发射（原判据不变），开关关时断言确实停止且容量仍为 authored/N，不删除、不放宽。
- 工程外证据与改前备份：`ShellStorm2-work/sessions/2026-12-09_bullet_enchant_particles_off/`、`ShellStorm2-backup/2026-12-09_bullet_enchant_particles_off/before_edits/`。
