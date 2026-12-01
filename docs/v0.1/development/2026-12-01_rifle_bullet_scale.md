# 2026-12-01 步枪子弹放大与有效范围扩大

- 日期：2026-12-01；工程版本：0.1.0。
- 功能：`WEAPON-COMBAT / VFX-POOL`。
- 来源：主人要求「步枪的子弹太小了，放大一倍，有效范围也是」。
- 设计与实现边界：不改伤害、射速、弹速、弹匣、散布和其它枪族；`godzilla-pet/tv/` 不涉及。

## 落地值

| 项目 | 改前 | 改后 | 公式／真源 |
|---|---:|---:|---|
| 步枪族弹体视觉倍率 | 1.00 | **2.00** | `BULLET_GEOMETRY_BY_GUN_TAG["rifle"].scale = 2.0` |
| 步枪族判定球半径 | 0.12 m | **0.24 m** | `0.12 × _collision_scale_factor()`；碰撞出口复用视觉倍率 |
| `bp_rifle` 有效范围 | 20 m | **40 m** | `range = 20 × 2 = 40` |
| `bp_starter_rifle` 有效范围 | 20 m | **40 m** | `range = 20 × 2 = 40` |

`bp_rifle` 和 `bp_starter_rifle` 都带 `rifle` tag，因此同一族档位自动覆盖两把枪。有效范围仍由 `Projectile3D` 按实际飞行路径累计；弹速不变，只会改变飞到 40m 所需时间。

## 修改文件

- `src/combat3d/WeaponModel3D.gd`：新增 `rifle` 枪族弹体档位，视觉与判定半径同步 ×2。
- `src/base/BlueprintRegistry.gd`：两把步枪的 `range` 由 20 改为 40。
- `tests/verification/verify_bullet_vfx_profiles.gd`：步枪和初始步枪期望倍率改为 2.00，并新增步枪判定半径 0.24m 断言。
- `tests/verification/verify_starting_weapon_contract.gd`：两把步枪射程期望改为 40m。专项运行时只剩既存的 `weapon_pistol` 命运槽 4/8 两条失败，与本轮步枪改动无关；步枪射程检查未报错。
- `docs/v0.1/04_技术施工_战斗与局内成长.md`：同步逐枪射程表。
- `docs/v0.1/14.6_特效系统与制作规范.md`：同步枪族弹体档位表与版本说明。
- `docs/v0.1/development/CHANGELOG.md`：追加本轮事实记录。

## 备份

改动前副本：

`I:\工作项目\shellstrom2\ShellStorm2-backup\2026-12-01_rifle_bullet_scale\before_edits\`

## 验收

- `verify_bullet_vfx_profiles`：通过，`BULLET_VFX_PROFILES_OK`，samples=71，退出码 0；步枪 scale=2.00、碰撞半径 0.24m 已由真实开火链核对。
- `verify_starting_weapon_contract`：退出码 1，但失败仅为既存 `weapon_pistol` 命运槽 4/8 两条断言；本轮新增的两把步枪射程与接线未报错，不能把该专项整体记为通过。
- `scripts/run_verification_suite.sh core`：退出码 1，套件在 `verify_weapon_fire_feedback` 之后因既有资源泄漏告警及后续既存专项失败终止；未发现本轮步枪断言失败。专项入口已实际单独运行。
- `python3 scripts/check_documentation_contracts.py`：退出码 1，报告 11 条既有断链；本轮没有新增断链。
- `python3 scripts/check_asset_runtime_naming.py`：通过，`ASSET_RUNTIME_NAMING_OK`，既有欠账未增加。
- `python3 scripts/check_level_decoupling.py`：通过，violations=0。
- 非预期错误：专项运行反复出现既有 GLB palette UID fallback 警告；`verify_weapon_fire_feedback` 有既有 ObjectDB/resource leak 告警。本轮步枪专项无脚本错误。
- 未执行：真实窗口/人工手感验收；未因本次数值改动新增渲染文件。

## 结论

本轮只改变步枪子弹的可见尺寸、对应判定体积和最远飞行距离。没有改存档 schema，不涉及失败状态、死亡状态或玩家操作规则。
