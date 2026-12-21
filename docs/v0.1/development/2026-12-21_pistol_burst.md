# 豌豆手枪连射、命中与弹道留烟

日期：2026-12-21；记录 ID：2026-12-21_pistol_burst；功能 ID：WEAPON-COMBAT / VFX-POOL；版本 0.1.0。基线 `217d91ce` 上的既有工作区，未提交。依据：[战斗设计 r13](../design/战斗奖励与物品流转设计.md#豌豆手枪子弹尺寸)、[战斗实现 §6.1、§11.4](../04_技术施工_战斗与局内成长.md)、[特效规范](../14.6_特效系统与制作规范.md)。

## 变化与边界

- `BlueprintRegistry`：相对上次调试版，出厂手枪由 10 提到 20 发/秒，标准弹 30 → 60 m/s。32 发、0.8 s 换弹、无限备弹、枪身伤害 25、射程 15 m 不变。`WeaponModel3D` 在玩家输入前按物理帧推进手枪冷却，避免渲染帧波动或浮点余差多等一帧。局部 +Z 后退 0.19 m 后直接复位，不压扁、不侧倾。
- `Projectile3D`：玩家手枪无附魔标准弹的梭形图标短径从原图标 20% 增至 25%，判定半径 0.2808 m、厚 0.24 m 不变。60 Hz 下每步约 1 m，末段先裁到剩余距离，再扫掠和回收。按移动后的实际线段每 0.36 m 留烟，不预画命中点之后的路径。
- `VfxPool3D`：FX01-58 独立持有世界坐标烟团，单批 256 槽、每团 0.16 s，复借清空。FX01-01/21 v003 复用暖白喷闪着色器，枪口随真实挂点，灯峰值 11 → 8.8，43 ms 熄灭；命中白芯 46 ms 内熄灭，余星和碎屑分别至 98、110 ms。弹种与附魔命中仍走各自表现。
- 内容库《武器》仅更新 G22/N22/S22。特效账本 v0.1.75：更新枪口、命中并补记标准弹表现，新增 FX01-58，主表 87 → 88；总目录仅改四处计数。无损基线仅更新相关四条资产及派生摘要。无存档迁移；回退时需成组还原代码、场景、测试、内容与登记的本次差异，不能覆盖其他工作区改动。

## 验证

Windows、Godot 4.7.2，启动前将 APPDATA、LOCALAPPDATA 指向工程外独立目录。证据根 `ShellStorm2-work/sessions/20261221_pistol_burst/`；`before/` 为修改前副本，`final_qa.json` 为无头退出码、错误计数与成功标记。新场景 `res://tests/verification/verify_pistol_burst.tscn` 加入 core；角色固定瞄准，逐物理帧通过正式武器接口发射，目标使用真实敌人节点，非通关实录。

| 入口 | 实测与退出码 | 证据 |
|---|---|---|
| `verify_pistol_burst` 无头，自然帧率及 `--fixed-fps 30/60/120` | 4 次均 0；60 Hz 下第 0、3、…、57 帧开火，1 秒 20 发，余 12 发。非零楼层实测 15 m 共 42 团，子弹复借、烟尘过期和清场通过 | `final_pistol_burst_*.log` |
| 同场景 `--resolution 1280x720 --fixed-fps 60`，RTX 4060 Ti，Forward+ / GL Compatibility | 均 0；实测实例位置、命中、峰值 46 团。GL 提示不支持景深；无脚本、引擎或着色器错误 | `final_forward_plus.log`、`final_gl_compatibility.log`；设置 `SHELLSTORM_PISTOL_FRAMES` 指向已有目录可留帧 |
| 其余 12 个无头场景 | 均 0，无非预期错误：`verify_starting_weapon_contract`、`verify_weapon_fire_feedback`（472）、`verify_crosshair_billboard`（115）、`verify_combat_vfx_toon_v002`（20）、`verify_hit_routing_vfx`（103）、`verify_bullet_vfx_profiles`（84）、`verify_vfx_pool_lifecycle`、`verify_weapon_talent_terminals`（90）、`verify_guaranteed_loadout_ammo_flow`、`verify_weapon_reserve_ammo_flow`（36）、`verify_bullet_aim_alignment`（55）、`verify_player3d_reload_motion`（223） | `final_*_60.log` |
| 外部场景副本负向对照 | 注入 10 发/秒及烟尘平移 1 m，按预期退出 1，报 10 发和烟尘偏移；原样副本退出 0 | `control/incorrect.log`、`control/original.log` |
| 资产门禁 | 运行路径命名、全域结构、无损核对均 0，9 域 1,629 项，无缺失或列漂移。VFX 全量退出 1：既有 `VFX-VISIBILITY-FIELD-3D` 的 `PlayerVision3D.gd` SHA 不一致，前后错误对象完全相同，未换签 | `before_registry.log`、`final_registry.log`、`final_structure.log`、`final_ledger.log`、`final_naming.log` |

初测把已占用槽位当成活烟团，改为在真实渲染器读取出生时间和当前时钟；无头后端只验批次、计数、过期和复借。局部 MultiMesh 实例数改在场景复制后分配，排除无头缓冲错误。固定瞄准放到角色延迟读取鼠标之后。同步了旧通用枪口倍率及旧版弹匣、备弹断言，保留其他枪型对照。

## 遗留

WEAPON-COMBAT / VFX-POOL 保持 partial。未跑完整套件、整关、移动设备、压力或玩家主观手感验收。原速及四分之一速度对照在 `ShellStorm2-work/outputs/20261221_pistol_burst/pistol_burst.mp4`，四帧对照为同目录 `pistol_sequence.png`。
