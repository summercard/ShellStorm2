# 踩点触发新增矩形盒 `shape: "box"`（2026-12-04）

## 业主口径

「这个踩门触发没有触发盒子吗？无法让我控制到哪触发？」

要的是**能把触发区框在房间任意位置**，而不是被门绑死。

## 原来为什么做不到

`encounter.trigger` 只有三种形状，各有硬缺陷：

| 形状 | 位置可控 | 不可绕过 | 缺什么 |
|---|---|---|---|
| `door_entries` | 只能沿门法线调 `inset_m` / `depth_m` | 是 | 带宽锁死为门净宽 2.2 m，位置必须横在门后 |
| `circle` | `offset_m` + `radius_m` 任意 | **否**，贴墙就能绕 | 位置自由但触发不住 |
| `band` | `offset_m` + `thickness_m` | 是 | 只能是横贯整房的一条，框不住「房间中部那一块」 |

业主想要的是「位置任意 × 不可绕过」，三种都做不到。

## 做法

`trigger.shape = "box"`，两个键：

```json
"trigger": { "shape": "box", "center_m": [-5.0, 8.0], "size_m": [12.0, 9.0] }
```

- `center_m` **房间局部米**（房心为原点，x 东、z 南），与 `spawn_placements[].center_m` 同一写法。
- `size_m` = `[宽 x, 深 z]`，各自 1—60 m。
- 判定在局部坐标做（`room.to_local()`），房间旋转 / 平移后仍正确。

### 为什么中心只认 `center_m`、不收 `offset_m`

两套中心并存时「到底哪个生效」说不清 —— 正是本项目最忌讳的「配了没生效」。
所以 `offset_m` 在 box 上是**报错键**，不是兼容键；反过来 `center_m` / `size_m`
写到 circle / band / door_entries 上也报错（否则写了不生效、还以为是生效的）。

### `opposite_entry` 的连带改动

半区刷怪要靠「入口门」算反半区。`door_entries` 由命中的门自动提供，
**box 不含门信息**，必须显式写 `spawn_origin_port_id`：

- 校验器：`box + opposite_entry` 缺 origin ⇒ `encounter_box_opposite_entry_requires_origin`。
- 运行时：`Dungeon3D._encounter_entry_port_id()` 在未命中门时回落到 `spawn_origin_port_id`。

⚠ 这条回落是必须的，但**不能靠它兜底**：不写 origin 时远端候选域为空、一只怪都不出，
而且**不报错** —— 表现是「踩了触发、封了门、计时在走、就是不打」。所以静态层要拦。

放宽的范围只到 box：circle / band 仍不准用 `opposite_entry`
（没有任何门的声明，配了必然刷在玩家脚下），错误码
`encounter_opposite_entry_requires_door_or_box` 覆盖两者。

## 改了哪几处

| 文件 | 改动 |
|---|---|
| `src/map/LevelPlanValidator.gd` | `TRIGGER_SHAPES` 加 `box`；`TRIGGER_KEYS` 加 `center_m`/`size_m`；新增 `_validate_box_trigger()`；`offset_m`/`center_m`/`size_m` 在形状间互相报错；`opposite_entry` 判据放宽到 box 并要求 origin |
| `src/world3d/Dungeon3D.gd` | `_room_encounter_trigger_contains()` 加 box 分支；新增 `_encounter_entry_port_id()`；`_room_encounter_trigger_center()` 按形状取中心 |
| `scripts/bake_exp01_spawn_overlay.py` | 触发区按 `shape` 分三种画法，box 画矩形 + 尺寸标签 |
| `docs/v0.1/design/触发器刷怪设计.md` | 新增 §3.3.8 契约与选型口径 |
| `scripts/verify_encounter_trigger_box.tscn/.gd` | 专项验证入口 |

## 验证

```
godot --headless --path . res://scripts/verify_encounter_trigger_box.tscn
→ ENCOUNTER_TRIGGER_BOX_PASS
```

覆盖 4 组共 20 条断言：

- **正面**：合法 box 放行；`box + opposite_entry + origin` 放行；盒刚好压到墙内沿放行。
- **反面**：box 上写 `offset_m`/`radius_m`/`axis`/`thickness_m` 全报错；边长 0.5 / 61 报错；
  `size_m` 元数不是 2 报错；缺 `center_m` 报错；盒出界报错；`box + opposite_entry` 缺 origin 报错；
  circle 上写 `center_m`、band 上写 `size_m`、door_entries 上写 `center_m` 全报错。
- **运行时判定真身**：直接调 `Dungeon3D._room_encounter_trigger_contains()`，盒心 / 差 0.1 m 到边（内）/
  越界 0.1 m / 房心另一侧共 6 个取点；再把房间平移 120 m 并旋转 90° 复测 —— 验证走的是局部坐标。
- **入口口径真身**：`_encounter_entry_port_id()` 三条 —— 已命中门优先、未命中回落 origin、都没有时为空串。

⚠ 探针里房间必须 `add_child()` 进树：`to_local()` 依赖 `global_transform`，不在树里会 push_error
并退化成 identity —— 那样「平移/旋转后仍正确」会**假通过**。第一次跑就是这么假绿的，已修。

## 现状与未做

- 远征01 五个限时房（03/04/06/09/10）**仍是 `door_entries`**，本次没改。
  换成 box 会连带改「远端刷怪半区」的判据（原来靠命中的门），属于设计取舍，留给业主逐房指定。
- 编辑器里没有可视化摆放触发盒的工具；目前只能手写 `center_m` / `size_m` 后重跑烘焙看图。
