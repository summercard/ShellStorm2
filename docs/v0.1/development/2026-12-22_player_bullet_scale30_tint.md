# 玩家圆形子弹放大 30% 并使用弹体颜色

日期：2026-12-22；功能 ID：WEAPON-COMBAT / VFX-POOL；工程版本 0.1.0。依据：[战斗设计 r18](../design/战斗奖励与物品流转设计.md#玩家圆形子弹颜色与尺寸)、[特效规范 §3.8](../14.6_特效系统与制作规范.md#38-3d-子弹飞行面片billboard)、[战斗实现 §6.1](../04_技术施工_战斗与局内成长.md)。本次接在 2026-12-21 豌豆手枪 7.5 发/秒、22.5 m/s、30 发匣工作区之上，不覆盖并行改动。

## 变更与边界

- 玩家圆形子弹（`hostile == false` 且走 `Projectile3D` 公告板：标准弹、八弹种、玩家电弧、附魔标准弹及分裂/落地子子弹）的公告板图标在既有基础倍率上再乘 `GameDesignConfig.PLAYER_BULLET_ICON_VISUAL_SCALE = 1.30`；标准手枪仍保留 `0.25` 的梭形短径倍率，故最终 `icon_size_scale` 为 `0.40425 × 0.25 × 1.30 = 0.13138125`。默认玩家圆弹为 `0.47775`，步枪族为 `0.6006`。
- 新增 shader 默认关闭的 `flat_color` 模式与 `BulletBillboardIcon3D.set_flat_color()`。玩家圆弹逐发设置 `flat_color = true`，核心和速度光刃直接取该发 `bullet_color.rgb`，不再向 `core_color` 混白，也不叠加 `core_boost` 的核心增亮。标准弹使用其弹色 `Color(0.76, 0.86, 0.92)`；其它弹种使用各自颜色；附魔标准弹使用本次属性混色。
- 敌弹完全保持默认路径：`flat_color = false`、原 `0.3675` / Boss 圆弹 `0.91875` 倍率、原白热核心、拉伸、光刃开关和颜色不变。碰撞半径、固定 `0.24 m` 垂直厚度、擦边容差、伤害、弹速、射程、存档 schema 和其它枪身参数均未改。
- `VfxBulletBody3D` 与通用 `VfxBulletVisual3D` 每次 `configure` 重取 `flat_color` 并在 `deactivate()` 复位；池化复借在玩家与敌弹之间切换不残留尺寸/颜色模式。`Projectile3D.get_orientation_snapshot()` 增补 `icon_flat_color` / `icon_bullet_color` 供验收读取。

## 修改文件

- `assets/art/vfx/combat_3d/enemy_bullet_icon.gdshader`：新增默认 false 的 `flat_color`；仅该模式直出弹色、关闭核心增亮。
- `src/framework/GameDesignConfig.gd`：新增 `PLAYER_BULLET_ICON_VISUAL_SCALE := 1.30`。
- `src/vfx/BulletBillboardIcon3D.gd`：新增 `set_flat_color()`、弹色/形状缓存，快照补充 `icon_flat_color` / `icon_bullet_color` / `icon_pistol_spindle`。
- `src/vfx/VfxBulletBody3D.gd`、`src/vfx/VfxBulletVisual3D.gd`：保存/应用/复位 `flat_color` 与图标标识。
- `src/combat3d/Projectile3D.gd`：玩家圆弹统一下发 ×1.30 图标倍率与 `flat_color = true`；敌弹不启用；转出快照配色字段。
- `tests/verification/verify_crosshair_billboard.gd`：硬编码玩家圆弹新倍率、九类玩家圆弹逐色核对、标准附魔混色、同弹种/同色敌弹对照、池化双向复借；真实渲染采样时核对中心像素等于弹色。
- `docs/v0.1/design/战斗奖励与物品流转设计.md`：新增 r18「玩家圆形子弹颜色与尺寸」。
- `docs/v0.1/14.6_特效系统与制作规范.md`、`docs/v0.1/04_技术施工_战斗与局内成长.md`：同步图标倍率、平涂弹色与池化复位口径。
- `docs/v0.1/development/README.md`、`CHANGELOG.md`、`MODULE_INDEX.md`、`feature_registry.json`：登记本记录与入口。

## 验证

Windows，Godot 4.7.2；启动前把 `APPDATA` / `LOCALAPPDATA` 指向工程外独立目录。证据在 `ShellStorm2-work/sessions/20261222_player_bullet_scale30_tint/`。

| 入口 | 结果与证据 |
|---|---|
| `verify_crosshair_billboard`（无头 60 FPS） | 退出 0，`CROSSHAIR_BILLBOARD_OK`，samples=321；无脚本/解析错误 |
| 同场景真实渲染 Forward+ / GL Compatibility，1280×720 | 均退出 0，`CROSSHAIR_BILLBOARD_OK` samples=324，`BULLET_ELLIPSE_CAPTURE status=0 size=(1920, 1080)`；中心像素实测为弹色 `(0.76, 0.86, 0.92)`（渲染 PNG 像素约 `(194, 219, 235)`），无脚本或着色器错误；见 `after_forward/`、`after_gl/` |
| `verify_bullet_vfx_profiles` | 退出 0，`BULLET_VFX_PROFILES_OK`，samples=84 |
| `verify_bullet_aim_alignment` | 退出 0，`BULLET_AIM_ALIGNMENT_OK`，samples=55；实际水平碰撞半径与厚度未变 |
| `verify_pistol_burst` | 无头退出 0；Forward+ 实渲退出 0，`peak_trails=7`、`hits=true`，截图见 `game_forward/` |
| `verify_crt_wake` | 退出 0，`CRT_WAKE_OK kinds=6 checks=844`；敌弹/CRT 圆弹倍率与颜色断言保持通过 |
| `verify_starting_weapon_contract`、`verify_weapon_fire_feedback`、`verify_combat_vfx_toon_v002`、`verify_vfx_pool_lifecycle`、`verify_guaranteed_loadout_ammo_flow`、`verify_weapon_reserve_ammo_flow`、`verify_player3d_reload_motion`、`verify_weapon_instance_contract_matrix`、`verify_hit_routing_vfx` | 均退出 0、无新增错误，见各会话目录日志 |
| 旧断言对照 | 改后首轮旧版 `verify_crosshair_billboard` 按旧倍率报红 22 条；更新硬编码期望后复绿。未改回产品代码跑反向注入 |
| 文档与资产门禁 | 见交付报告与本次日志 |

## 说明与遗留

- 这是纯视觉放大；玩家圆弹实际判定仍为 `0.12 × 弹体档位` 的水平圆柱半径（豌豆手枪标准弹 `0.2808 m`），与 2026-12-06 已生效的手枪判定档位一致。用户若需要判定也放大 30%，应单独决定，不应混入本次视觉改动。
- 标准弹的“弹体颜色”沿用现行 `WeaponModel3D.BULLET_COLORS["mod_bullet_standard"] = Color(0.76, 0.86, 0.92)`（即此前发射颜色），未改弹种色表。
- `verify_projectile_enchant_visuals` 未通过：其仓库缺少 `assets/art/vfx/textures/projectile_enchant_homing.png` 并出现既有 `_check_clean` 键错误，与本次 `flat_color` / 圆弹尺寸改动无直接关系；未改该测试或贴图。未跑完整套件、整关、移动设备与主观手感验收；WEAPON-COMBAT / VFX-POOL 保持 `partial`。
