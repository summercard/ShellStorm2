# 目标被阻挡后不可见的视野显隐功能关闭（可一键恢复）

日期：2026-12-21；记录 ID：2026-12-21_target_visibility_off；功能 ID：PLAYER-LIGHT / ENEMY-AI；工程 0.1.0。

## 业主口径

「帮我关掉这个功能，但是不要删除。未来如果我还要使用可以加回来。」

对象：`PlayerVision3D` 的目标显隐机制——每 25Hz 对敌人、掉落、设施、尸体等做 360° 水平射线遮挡/21m 距离裁决，被挡或超距即 `target.visible = false`。

## 关法（代码保留，仅加总闸）

| 位置 | 开关 / 改动 |
|---|---|
| `src/player3d/PlayerVision3D.gd:13` | 新增 `const TARGET_VISIBILITY_ENABLED := false`（总闸） |
| `PlayerVision3D.gd:92` | `_ready` 初始化敌人 `visible = false` 仅在总闸开启时执行 |
| `PlayerVision3D.gd:104` | `_on_spatial_node_registered` 新注册敌人默认隐藏仅在总闸开启时执行 |
| `PlayerVision3D.gd:131` | `_process` 跳过 25Hz `_refresh_target_visibility()` |
| `PlayerVision3D.gd:164` | `force_refresh()` 不再刷新目标显隐 |
| `PlayerVision3D.gd:545` | `_refresh_target_visibility()` 首行在总闸关闭时直接 return |
| `PlayerVision3D.gd:192` | `release_narrative_pickup_reveal()` 归还展示后不按遮挡隐藏（避免总闸关闭后反而藏起地面物） |
| `PlayerVision3D.gd:230` | `get_snapshot()` 新增 `target_visibility_enabled`；`visibility_mode` 仍保留原语义字段，仅多一个总闸报告 |
| `Enemy3D.gd:2210` | `set_runtime_active()`：总闸关闭时 `visible = active or presentation_ready_when_inactive`，已流送房间（当前房与开放邻房）保持可见；原逻辑在总闸开启时逐字不变 |

**刻意保留不动的部分**：
- `is_position_visible()` / `is_enemy_currently_visible()` 的遮挡射线几何判定原样保留，供特殊技能（冷凝脉冲、脉冲球、电弧、力场）与验收继续使用；它们不再影响任何 `visible`。
- `VISION_TARGET_GROUPS`、`_is_occluded()`、`_target_collision_rids()`、`_get_target_sample_position()`、视野扇形/手电表现采样等全部保留。
- 未删除任何战斗代码；隐藏状态只由各自系统（未流送房间 `process_mode/visible`、Boss 阶段 `phased_out`、死亡表现、尸体回收等）决定。

## 恢复方法

把 `PlayerVision3D.gd:13` 的 `TARGET_VISIBILITY_ENABLED` 改回 `true`，其余代码一行不动。`Enemy3D.set_runtime_active()` 会自动回到原 `visible = active` 分支。

## 验收

Windows / Godot 4.6.3 headless，启动前隔离 APPDATA、LOCALAPPDATA。

| 项 | 结果 |
|---|---|
| `verify_3d_vision_input_flow` | exit 0，`3D_VISION_INPUT_FLOW_OK`（总闸关闭后墙后目标保持可见；遮挡查询几何仍判被挡） |
| `verify_3d_parity_core` | exit 0，`3D_PARITY_CORE_OK` |
| `verify_vision_target_self_occlusion` | exit 0，`VISION_TARGET_SELF_OCCLUSION_OK`（双模式断言） |
| `verify_floor97_access` | exit 0，`verify_floor97_access_OK checks=312` |
| `verify_narrative_prestage` | exit 0，`checks=24 failures=0` |
| `verify_monster_ai_system_complete` | exit 0，`MONSTER_AI_SYSTEM_COMPLETE_OK` |
| `verify_melee_zombie_death_visibility` | exit 0，`MELEE_ZOMBIE_DEATH_VISIBILITY_OK` |
| `verify_fat_zombie03_death_visibility` | exit 0，`FAT_ZOMBIE03_DEATH_VISIBILITY_OK` |
| `verify_special_items_integration` | exit 0，`SPECIAL_SKILLS_INTEGRATION_OK` |
| `verify_tower_lighting_wall_combat_regressions` | exit 0，`TOWER_LIGHTING_WALL_COMBAT_REGRESSIONS_OK`（退出时 1 resources still in use 为既有提示） |
| `verify_expedition02_floor3_gameplay` | exit 0，`EXP02_F3_GAMEPLAY PASS` |
| `verify_exploder_presentation` | exit 0，`EXPLODER_PRESENTATION_OK` |

测试契约同步：
- `verify_3d_vision_input_flow.gd`：目标显隐两条断言按 `TARGET_VISIBILITY_ENABLED` 分支——关闭时断言遮挡后目标仍可见（不是放宽原断言）。
- `verify_vision_target_self_occlusion.gd`：同上，双模式断言；遮挡查询本身不变。
- `verify_floor97_access.gd`、`verify_narrative_prestage.gd`、`verify_monster_ai_system_complete.gd`、两个僵尸死亡可见性专项：按总闸切换期望，开启时逐字沿用旧断言。

未跑：整关全量套件、真实渲染目视、Android。

## 影响提示

- 关闭后敌人/掉落/设施不再因墙遮挡或 21m 视距之外而自动隐藏；未流送房间仍不会提前显示实体（`presentation_ready_when_inactive` 为 false 时按原 inactive 隐藏）。
- `special_scan_beacon` 的 6m 临时视野增益仍会更新 `range`，但不再改变任何 `visible`；`special_cryo_pulse` 等技能的「可见目标」过滤仍按原遮挡查询筛选，行为未改。
