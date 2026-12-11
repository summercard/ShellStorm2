# 14:25 远征启动失败：新加的 monster_ai 白名单漏读点

- **现象**：14:24 业主截图「弹壳风暴2 · 远征启动失败 / 远征规划无效，拒绝启动」。紧接 14:22 那轮交付。
- **真因**：14:22 的 `LevelPlanValidator._validate_monster_ai()` 白名单按设计稿写 9 键，漏 3 个真实读点
  （`preactivation_range_m` Dungeon3D:2659 / `lost_sight_sec` Enemy3D:2801 / `crt_wake_link_radius_m` Enemy3D:2479）。
  远征00 `room_01.encounter.monster_ai` 正在用 `crt_wake_link_radius_m` ⇒ `unknown_key` ⇒ `plan.valid=false` ⇒ 拒启。
- **修**：白名单补 3 键 + 段头钉死「白名单 = 真实读点集合」；`TowerDescent3D` 加
  `_expedition_bootstrap_failure_reason`，失败状态行显示真因（原来只报固定串，真因只进 push_warning）。
- **验收**：探针 `expedition_00` 由 `valid=false` → `true`；`verify_expedition_level00_flow`
  `checks=1629 failures=0`；`verify_level_plan_design_source` 仅剩既有 2 条 `room_overlap`；解耦/命名/文档门禁 exit 0。
- **教训**：新加「键名白名单」类门禁，必须用 grep 反查读点，不能照设计文档抄；
  漏一个键 = 合法关卡整关拒启。且失败态 UI 若只显示固定串，排查成本会翻倍。
- 记录：`docs/v0.1/development/2026-12-10_monster_ai_key_whitelist_blocking.md`
