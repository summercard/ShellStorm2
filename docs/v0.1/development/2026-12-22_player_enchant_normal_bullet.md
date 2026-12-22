# 玩家附魔子弹改用普通子弹样式

日期：2026-12-22；功能 ID：WEAPON-COMBAT / VFX-POOL；工程版本 0.1.0。依据：[战斗设计 r19](../design/战斗奖励与物品流转设计.md#玩家附魔子弹普通外观)、[特效规范 §3.5a/§3.8](../14.6_特效系统与制作规范.md#玩家附魔子弹普通外观2026-12-22)、[战斗实现 §6.1/§13.0](../04_技术施工_战斗与局内成长.md)。接在 2026-12-22 玩家圆形子弹放大 30% 的工作区之上，不覆盖并行未提交改动；未提交、未推送。

## 用户原话与范围

「我说的是被命运卡附魔的子弹 不要用这些圆形的，也改成普通子弹的样式，功能不同而已。」上一轮「把其它圆形的子弹特效也改成这种」被理解成所有玩家圆弹（含附魔）；本轮纠正：玩家附魔子弹改用同弹种无附魔时的普通子弹飞行外观，只保留附魔功能差异；怪物子弹不改。

## 改动

- `src/framework/GameDesignConfig.gd`：新增 `PLAYER_ENCHANT_BULLET_PLAIN_STYLE := true`，置 `false` 恢复旧附魔混色/图标标记/独立附魔灯。
- `src/combat3d/Projectile3D.gd`：`configure()` 计算 `_plain_enchant_visual = not hostile and 开关 and 有附魔属性 and not rock_projectile`；`_uses_pistol_plain_visual()` 让玩家附魔标准手枪沿用普通手枪梭形/0.25 短径/单粒留烟；`_has_enchantment_body_tint()` 在普通外观下为 `false`；`_bullet_visual_context()` 关闭 `icon_mark`、`tint_core`、`suppress_body_light`，启用标准手枪普通样式与标准弹 `speed_glint`；`_configure_enchantment_visuals()` 在普通外观下只 `reset()` 附魔视觉层，不创建/启动飞行附件、粒子或独立附魔灯；快照增 `plain_bullet_visual`、保留 `attributes/selected/attribute_count` 且 `total_amount=0`；`get_body_presentation_color()` 保留附魔混色供枪口闪光取色（`verify_combat_vfx_toon_v002` 枪口色期望保持通过）；`_spawn_effect()` 的 `context["pistol"]` 改用 `_uses_pistol_plain_visual()`；`get_orientation_snapshot()` 增转 `icon_mark`/`icon_pistol_spindle`。
- `src/vfx/VfxBulletBody3D.gd`、`src/vfx/VfxBulletVisual3D.gd`：快照补 `icon_pistol_spindle` / `icon_mark` 字段，供验收读图标样式；逐发 `configure`/`deactivate` 复位路径沿用既有 `icon_mark`/`pistol_spindle`/`flat_color`。
- `tests/verification/verify_crosshair_billboard.gd`：玩家附魔标准弹改为期望普通手枪梭形、`0.13138125`、标准弹色 `(0.76,0.86,0.92)`、无 `icon_mark`、飞行附件为空、独立灯为 0、主体灯可见、不染芯；新增附魔标准手枪与附魔步枪实枪开火（属性保留、射程/弹速/碰撞不变）、敌弹同附魔对照（保留属性混色/无图标标记/附件与独立灯）及池化复借（附魔→无附魔→敌弹）断言；真实渲染新增附魔手枪中心像素核对（与普通弹色一致）。
- `tests/verification/verify_projectile_enchant_visuals.gd`：默认配置切到 `hostile=true` 监控分支，保留原 16k+ 项附魔附件/灯/染色回归；新增 `_check_player_plain_style()` 覆盖八弹种 × 七属性玩家普通外观（复用无附魔宿主/弹种 Prefab、保留功能属性、无附件/粒子/独立灯、主体灯恢复、壳芯无染色且与无附魔一致、碰撞/伤害/弹速/方向不变、无附魔复借清空）、玩家→敌弹复借与滚石例外；修复既有 `homing` 贴图缺失导致 `get_pixel` 空引用和 `_authored` 缺键级联错误（贴图缺失仍报红，不再掩盖其他检查），并把 2026-11-18 的「标准弹可见主体来自首属性」旧断言更新为现行「保留原主体且附件弹体隐藏」。
- 文档：`docs/v0.1/design/战斗奖励与物品流转设计.md`（r19 玩家附魔子弹普通外观）、`docs/v0.1/14.6_特效系统与制作规范.md`（顶部摘要、§3.5a、§3.8）、`docs/v0.1/04_技术施工_战斗与局内成长.md`（§6.1 与 §13.0 所有者/弹体附魔口径）。

## 验证

Windows，Godot 4.7.2；启动前仅子进程 `APPDATA/LOCALAPPDATA` 指向工程外独立目录，未改个人存档。证据在 `ShellStorm2-work/sessions/20261222_player_enchant_normal_bullet/`（本轮继续写入）。

| 入口 | 结果 |
|---|---|
| `verify_crosshair_billboard`（无头 60 FPS） | 退出 0，`CROSSHAIR_BILLBOARD_OK`，samples=337；无脚本/解析错误 |
| 同场景真实渲染 Forward+ / GL Compatibility，1280×720 | 均退出 0，`CROSSHAIR_BILLBOARD_OK` samples=341，`BULLET_ELLIPSE_CAPTURE status=0 size=(1920, 1080)`；截图 `render_forward_plus.png`、`render_gl_compatibility.png` 中手枪/步枪/霰弹/附魔手枪均为普通弹色 `(0.76,0.86,0.92)`，前两颗为无标记梭形、前两颗普通弹球、末颗附魔手枪梭形；无脚本或着色器错误 |
| `verify_bullet_vfx_profiles` | 退出 0，`BULLET_VFX_PROFILES_OK`，samples=84 |
| `verify_pistol_burst` | 退出 0，`PISTOL_BURST_OK`，shots=30 |
| `verify_combat_vfx_toon_v002` | 退出 0，`COMBAT_VFX_TOON_V002_OK`，samples=20；附魔标准弹枪口混色期望保持通过 |
| `verify_hit_routing_vfx` | 退出 0，`HIT_ROUTING_VFX_OK`，samples=105；附魔命中图集/目标筛选未受影响 |
| `verify_crt_wake` | 退出 0，`CRT_WAKE_OK kinds=6 checks=844`；怪物子弹倍率/颜色不变 |
| `verify_bullet_aim_alignment` | 退出 0，`BULLET_AIM_ALIGNMENT_OK`，samples=55 |
| `verify_projectile_enchant_visuals`（隔离运行） | 退出 1；checks 25699（较改前 16833 增加 8866 项），仅剩 3 条失败：`纹理稳定路径：homing`、`真实256平方RGBA PNG：homing`、`七属性使用四张新库图：火/烟/电/机制`（仓库缺少 `assets/art/vfx/textures/projectile_enchant_homing.png`，homing Prefab 实际引用 `projectile_enchant_bounce.png`，属既有资产缺陷，本轮未改贴图）；玩家普通外观、功能属性、宿主/Prefab 复用、敌弹/滚石回退与全部附件/灯/染色检查通过，无 SCRIPT ERROR |

## 说明与回退

- 玩家附魔子弹飞行视觉现在与同枪无附魔弹一致；附魔差异仅在行为（元素/连锁/追踪/返航/反弹等）与命中反馈。`get_enchantment_snapshot()` 的 `attributes` 是功能只读投影，不代表飞行附件仍存在（`attachments=[]`、`total_amount=0`、`active_light_count=0`、`plain_bullet_visual=true`）。
- 附魔标准弹枪口闪光仍取附魔混色（`get_body_presentation_color()`），与 `verify_combat_vfx_toon_v002._check_muzzle_shot_color` 的既有期望一致；若后续要求枪口也用普通弹色，仅需改该函数一处。
- 附魔标准手枪继承普通手枪的视觉留烟；射速/散布/射程/伤害/碰撞（`0.2808 m` 半径、`0.24 m` 厚度）未改。
- 如要回退旧附魔外观，将 `GameDesignConfig.PLAYER_ENCHANT_BULLET_PLAIN_STYLE` 置 `false`。
- 行尾：产品源码 `.gd`、测试 `verify_crosshair_billboard.gd` 与所有改动文档保持 CRLF；`verify_projectile_enchant_visuals.gd` 沿用仓库原有 LF（改前即 LF、无 CRLF），未强行转换避免整文件行尾噪声。
- 门禁：`check_documentation_contracts.py` 退出 0（817 文档 / 5032 链接 / issues []）；`check_asset_registry.py --scope structure` 退出 0（assets=1629, ledgers=9）；`check_asset_runtime_naming.py` 退出 0（既有欠账 文件 289 / 目录 13 / 备份 0，未新增）。
- 未执行：完整套件、整关人工试玩、手机实机、性能采样；WEAPON-COMBAT / VFX-POOL 保持 partial。
