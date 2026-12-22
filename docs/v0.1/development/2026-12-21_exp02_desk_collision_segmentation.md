# 远征02 办公桌白盒碰撞分段 · 2026-12-21

WORLD-PLAN / EXPEDITION-02，运行时 `DungeonRoom3D` 与 S1 走查。对象：`expedition_02` 病区家具原型 `L06_reception`（06 直角玻璃前台，31 实例）与 `L14_desk_bank`（14 挂号长台，2 实例，3F `room_01` / `room_02`）。

## 原因

`DungeonRoom3D._build_whitebox_placement_furniture()` 对每件白盒家具只按 `size_m` 生成一个 `BoxShape3D`，把整块 AABB 当碰撞。两件都是 L/U 形：06 模型实际足印 3.25 m² vs AABB 4.85 m²（L 拐角空腔 0.81 m² 被挡成实心）；14 足印约 12 m² vs AABB 27 m²（U 形中间约 11.4 m² 空腔被填实）。S1 走查场景 `Expedition02S1Whitebox.gd` 同源。

## 改动

- 数据 `data/level_plans/expedition_02/furnishing_placement.json`（同步源 `art_source/design/whitebox/tower_zones/expedition_02/v001/data/furnishing_placement.json`）：为两原型及 33 个实例增加 `collision_boxes`（平面局部坐标，与 `local_origin_m` 同系，`[x, y_plan, up]` / `[w, d, h]`）。`validation/scene_geometry.json` 及源副本同步。
  - 06：`SideBlock` 心 `[-0.8548, 0.0, 1.15]` 尺寸 `[0.9104, 1.85, 2.3]`；`FrontCounter` 心 `[0.4552, 0.4676, 1.15]` 尺寸 `[1.7096, 0.9148, 2.3]`。
  - 14：`LeftArm` 心 `[-4.0475, 0.0, 0.825]` 尺寸 `[0.905, 3.0, 1.65]`；`RightArm` 心 `[4.0475, 0.0, 0.825]` 同尺寸；`FrontCounter` 心 `[0.0, 1.0424, 0.825]` 尺寸 `[7.19, 0.9152, 1.65]`。
- `src/world3d/DungeonRoom3D.gd`：`_build_whitebox_placement_furniture()` 在存在 `collision_boxes` 时以原 `Collider` 位置为基准生成多个 `CollisionShape3D`，移除占位单盒；无该字段时行为不变。仍是一个 `StaticBody3D`/实例，`whitebox_furnishing` 等元数据与导航/出生阻挡收集不变。
- `src/world3d/Expedition02S1Whitebox.gd`：`_add_box()` 透传家具 `collision_boxes`，按分段盒建 `Collider`/`ColliderSegment_N`；无该字段仍为单 `Collider`。
- 几何复核（GLB 三角面，玩家高度带 2.2 m）：两件均 0 穿模、0 空阻挡（>0.30 m）、0 重叠、0 漏覆盖；06 碰撞足印 4.85 → 3.25 m²，14 27.00 → 12.01 m²。

## 验证

Godot 4.7.2，启动前隔离 APPDATA/LOCALAPPDATA/XDG。证据目录 `ShellStorm2-work/sessions/level_scene/expedition_02/ward_rebuild_20261220/evidence/desk_collision_20261221/`。

| 用例 | 退出码 | 结果 | 备注 |
|---|---|---|---|
| `verify_expedition02_whitebox.tscn` | 0 | `EXP02_WHITEBOX_DONE checks=867 failures=0` | 首轮在 `queue_free` 占位单盒时期运行，最终版复跑同结果；日志 0 非预期错误 |
| `verify_expedition02_s1_walkthrough.tscn` | 0 | `EXPEDITION02_S1_WALKTHROUGH_OK checks=382 door_crossings=84` | 首轮暴露分段盒偏移错误（误用 `center_m[0]` 而非分段 `x`），改为分段盒自身平面坐标后通过 |
| 临时运行探针（已删除） | 0 | 33 实例：06 为 2 盒、14 为 3 盒，世界中心与数据回算一致 | 逐层验证真实 `ExpeditionLevel02_3D` 运行时节点 |
| `scripts/check_level_decoupling.py` | 0 | violations=0 | — |
| `scripts/check_documentation_contracts.py` | 0 | issues=0 | — |

未执行 / 继承差异：`scripts/check_expedition_scene_height_contract.py` 仍报 `floor_03.json` 源/运行投影漂移、远征03 墙高 12.9 m 等既有错误，与本轮改动无关（本轮改动的 `furnishing_placement.json` 与 `scene_geometry.json` 在检查中通过计数 338 / 3 层）；未做真实渲染复核。

## 注意

`scripts/exp02_s1/build_s1.py` 重新生成会覆盖 `furnishing_placement.json` / `scene_geometry.json` 中的 `collision_boxes`（分段盒目前只写进数据与运行时）。若需重建，请把分段盒规则回写到 `build_s1.py` 或 `ward_furniture.py`。
