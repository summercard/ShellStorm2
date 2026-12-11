# 僵尸受击件 FX01-20 `VFX-GOO-HIT-3D` 退役

日期：2026-12-10；功能ID：VFX-POOL / WEAPON-COMBAT；工程版本：0.1.0；工作区基线：`62b88c52`（保留本机未提交改动）。
交付：工作区修改，未提交、未打包。

## 0. 来源与口径

业主原话（第一轮）：「小僵尸的受击特效好像变成旧的了，我之前有一个新的」
（第二轮，限定查找范围）：「先帮我找出来，不用改」
（第三轮，看到 Epic Toon FX 素材后）：「Epic Toon FX 你说的这个应该是我要的，帮我把这个截图给我看看」
（第四轮，本轮）：「这个特效先去掉　包含账本也删除。退役这个。」

### 0.1 调查结论（决定了本轮做的是什么）

- 受击件 `VFX-GOO-HIT-3D` 实际版本 **v003**，造型自 2026-10-14 v002 起**从未变过**
  （5 颗绿方块 + 2 根绿长条火星，0.32 s）；11-18 那次提交只给它加了附魔命中图集面片，
  `VfxGooHit3D.gd` 全文只改过 1 行版本号。全仓、6 个备份目录、全部分支均无第二份副本。
- 业主记忆里的「新的」是**僵尸死亡件** FX01-19 `VFX-ZOMBIE-GOO-DEATH-3D` v005 ——
  11-23~11-24 换成了 Epic Toon FX 原版的 `GreenBloodExplosionRound2`（1 主爆点 + 12 飞溅）
  + `GreenBloodPoolGrowing`（地面绿色液池），真实渲染证据在
  `ShellStorm2-work/small_zombie_vfx_20261123/tuned_forward_plus/burst.png` 等。
- 也就是说：**受击件从来没换成血爆**，业主看到的是另一件资产（死亡件）的观感。
  本轮按业主第四轮口径处理受击件 —— 直接退役，不迁移血爆造型。

## 1. 实现（逐文件）

| 文件 | 改动 |
|---|---|
| `src/vfx/VfxGooHit3D.gd`（含 `.uid`） | **删除**（整件，子类只覆盖色板，删掉后父类身份不变） |
| `assets/art/vfx/combat_3d/vfx_goo_hit_root_top3d.tscn` | **删除**（uid://fx0120） |
| `src/vfx/VfxPool3D.gd` | 删 `FX01_GOO_HIT` 常量、`_REGISTRY` 条目、`COMBAT_PREWARM` 条目；`FX01_METAL_SPARK_HIT` 注释改为「所有目标」 |
| `src/combat3d/Projectile3D.gd` | 删 `ZOMBIE_HIT_SIZE_RATIO` / `GOO_HIT_SIZE_TARGET` / `GOO_HIT_SIZE_ABSORB`；`_spawn_hit_effect(collider, goo_size, metal_size, …)` → `(collider, size, …)`；4 处调用点同步收参；`_spawn_effect()` 的属性注入条件只判 FX01-21 |
| `src/player3d/melee/PlayerMeleeCombat3D.gd` | 删 `ZOMBIE_HIT_BASE_SIZE` / `ZOMBIE_HIT_COMBO_STEP`；删僵尸分流分支；`_last_feedback.kind` 恒为 `melee_impact`；删只服务该分支的 `_hit_surface_normal()` |
| `src/enemy3d/Enemy3D.gd` | 删 `uses_goo_hit_burst()`；`ZOMBIE_KINDS` 注释由「三条口径」改为「两条口径（死亡侧）」并注明受击已不受它管辖 |
| `src/world3d/Dungeon3D.gd` | 渲染预热去掉这一件的 `acquire()` |
| `src/vfx/VfxMetalSparkHit3D.gd` / `ToonVfxBurst.gd` | 注释清理：不再是「共享父类 / 三个消费者」，改记退役事实；色板钩子保留为可覆盖点 |

### 1.1 路由收敛后的实际行为

| 场景 | 退役前 | 退役后 |
|---|---|---|
| 枪打僵尸三兄弟 | FX01-20（绿），尺寸 0.561 × 2.0 = 1.122 | FX01-21（白方块+金火星），0.51 × 2.0 = **1.02** |
| 枪打其它怪 / 墙 / 地面 / 反弹 / 链电 | FX01-21 | FX01-21（不变） |
| 近战砍僵尸 | FX01-20，0.63 × 2.0 = 1.26 | FX01-05，0.88 × 2.0 = **1.76** |
| 近战砍其它怪 | FX01-05，0.88 × 2.0 | FX01-05（不变） |

⚠ 近战数字变大是**基准不同**，不是「放大」：0.63 是按 FX01-21 的方块基准 0.16 反推的，
0.88 是按 FX01-05 的内部基准定的。观感需要真实渲染确认（见 §4 未执行）。
僵尸的「粒子比别的怪大一档」由 `Enemy3D.hit_effect_size_scale()` 的 ×2.0 继续给出，与选哪件资产无关。

## 2. 账本

| 位置 | 动作 |
|---|---|
| 《资产主表》r39 | 删行；重写 R/S 查重公式至 `$R$6:$R$90`、自动筛选 `A5:Y90`、数据校验范围 `C6:C90` / `K6:K90` / `L6:L90`、条件格式 `S6:S89` / `K6:K89` |
| 《3D-特效》FX01-20（r40） | 删行；15 条数据校验范围逐条上移 1 行 |
| 《域变更日志》 | 追加 `v0.1.70 / 2026-12-10` 一行 |
| `assets/registry/ledger_split_baseline.json` | 摘除 `VFX-GOO-HIT-3D`；`asset_count` 1531 → 1530，特效 75 → 74，子弹特效 11 不变 |

工具（留在仓里可重放）：
- `scripts/retire_ledger_fx0120_goo_hit.py` —— 删两处登记并修公式/范围
- `scripts/refresh_ledger_baseline_goo_hit_retire.py` —— 对齐基线，断言「差的正好只有这一个 ID」

⚠ 域变更日志 E28 / E30 里仍有 `VFX-GOO-HIT-3D` 字样 —— 那是 **2026-10-14 的历史变更记录**，
不是登记行，按「账本要留变更史」保留。

### 2.1 坑：openpyxl 把账本写坏过一次

第一次保存时抛 `KeyError: <ConditionalFormatting S6:S89>` —— 原因是对
`ConditionalFormatting.sqref` **原地赋值**，而 `ConditionalFormattingList` 的 dict key 是
`ConditionalFormatting` 对象本身、哈希基于 sqref，改完全表失配。后果更严重：
openpyxl 的写盘不是原子的，异常发生在写 tail 阶段，**原 xlsx 被截断成 7.6 KB**（132 KB → 7.6 KB，
缺 `[Content_Types].xml`）。已从脚本自己留的 `.before_fx0120_retire` 备份恢复。
现脚本改为「写临时文件 → 回读校验（分页齐全 + 搜不到该 AssetID）→ 原子替换」。

## 3. 验收

headless，Godot 4.7.2，`APPDATA` / `LOCALAPPDATA` 指向工程外隔离目录：

| 用例 | 退出码 | 结果 | 备注 |
|---|---|---|---|
| `verify_hit_routing_vfx` | **0** | `HIT_ROUTING_VFX_OK` `samples=103` | 新增三条反向门禁：池里不许再借出 `VFX-GOO-HIT-3D`、`VfxPool3D` 常量表不许再有 `FX01_GOO_HIT`、`Projectile3D`/`PlayerMeleeCombat3D` 源码不许再出现该标识符与 `uses_goo_hit_burst` |
| `verify_3d_melee_feedback_flow` | **0** | `3D_MELEE_FEEDBACK_FLOW_OK`，`MELEE_FEEDBACK_DRAW_NODES 14` | 几何判据由「MeshInstance3D ≥ 10」改为按库件绘制节点数（`GeometryInstance3D`），下限 9 |
| `verify_ledger_split.py` | 1 | 40 条既有失败 | 全在 characters(26)/enemies(68) 两个域：36 × `dedupe_result_formula_wrong`（S 列被读成 ArrayFormula）+ 4 × `row_content_mutated`；`missing_assets` 仅 `ENV-EXPEDITION-L01-DOOR-LEAF`（开工前既有漂移）。本轮 `extra_assets` 空、`column_digest_drift` 空 |

非预期脚本错误：无。预期故障：`verify_ledger_split` 的 40 条既有红项，属历史问题不属本轮。

## 4. 未执行

- **打僵尸新观感的真实渲染**：绿火星 → 白方块 + 金火星是肉眼可辨的变化，必须亲眼看一次再定要不要加色。
- 近战尺寸 1.26 → 1.76 的实机比例（FX01-05 基准与火星件不同，数字不可直接横比）。
- 整局、重新打包、目标设备性能；其余账本的既有门禁问题不属本轮。
- 未重新执行 `check_documentation_contracts.py`（本轮只改文档正文与链接，未新增图/表结构）。

## 5. 回滚

改前文件全部在：
`I:\工作项目\shellstrom2\ShellStorm2\ShellStorm2-backup\2026-12-10_goo_hit_retire\before_edits`

账本另有自带备份：
- `assets/registry/ledgers/ShellStorm2_特效账本_v001.xlsx.before_fx0120_retire`
- `assets/registry/ledger_split_baseline.json.before_goo_hit_retire`

`src/vfx/VfxGooHit3D.gd` 与 `vfx_goo_hit_root_top3d.tscn` 在 git 历史中仍可取回
（`git show 534541ab:src/vfx/VfxGooHit3D.gd`）。
