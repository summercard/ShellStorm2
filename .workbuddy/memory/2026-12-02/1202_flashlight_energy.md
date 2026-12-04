# 2026-12-02 12:01 手电两盏灯的强度调参

## 改动
`src/player3d/PlayerFlashlight3D.gd`
- `beam_energy` 13.60 → **3.80**（ForwardBeam，前向探照灯，唯一投影主灯）
- `front_fill_energy` 8.40 → **5.25**（AvatarFrontFill，角色正面补光，只照 PLAYER 层、不投影）

`spill_energy`（EnvironmentSpill 环境溢光）**未动，仍 1.25** —— 主人只点了"探照灯"和"角色补光"两盏。

## 契约
- 这三个值全部只在脚本 export 默认值里定义；`scenes/Player3D.tscn` 的实例节点**没有任何属性覆盖**，改脚本即全局生效。
- `FlashlightColorTweaker.gd` 只做运行时调参（读初值 + setter 回写），无硬编码期望值，不需要同步。
- 测试（`verify_3d_vision_input_flow` / `verify_tower_lighting_wall_combat_regressions`）都是
  `is_equal_approx(light.light_energy, export 值 × energy_multiplier)`，读实际值比对，不受本次改动影响。
- 有模块倍率：advanced ×1.10 / basic ×1.00 / efficient ×0.90，所以实际灯光能量 = 新值 × 倍率。

## 验收
- `python scripts/check_documentation_contracts.py` 退出码 0；输出里 11 条 broken link 均为既有问题
  （缺 png、缺 2026-11-18_enchant_hit_feedback.md 等），与本次无关。
- 未跑 Godot 实机渲染验收（纯数值调参，未重建节点/未改灯光层与阴影参数）。
