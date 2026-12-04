# 宝箱去掉锥形光柱（2026-12-02）

## 业主口径

「宝箱上方这个锥形的光去掉，其它保留。」

截图里那根从箱盖向上收拢的亮柱，最亮的一段在箱盖上方约 `1.5 m`，顶端还带一颗过曝的光斑。

## 那根柱子是什么

不是灯，是**网格**：`TreasureChest3D._make_spotlight_beam()`

- `CylinderMesh`，`top_radius = 0.09`、`bottom_radius = 1.45`、`height = 5.2`
- `chest_spotlight_beam.gdshader`（`blend_add`、`unshaded`、`depth_draw_never`），
  `height_ratio = VERTEX.y / 5.2 + 0.5`，
  `fade = smoothstep(0, 0.78, hr) × (1 − smoothstep(0.82, 1, hr))`

代入 `hr = 0.8` ⇒ `VERTEX.y = (0.8 − 0.5) × 5.2 = 1.56 m`，`fade` 取满值 `1.0`。
这就是截图里那颗亮斑的高度 —— 光柱的「最亮点」由着色器曲线决定，不是灯位，也不是箱盖。

## 改了什么

1. `CHEST_SPOTLIGHT_BEAM_ENABLED := false`：`_make_spotlight_stage()` 不再
   `add_child(_make_spotlight_beam())`。两档、读条预热样本、运行时新箱走的是同一个构造函数，
   一处关掉即全关。
2. `ChestSpotlight.light_volumetric_fog_energy = 0.0`：只删网格还不够。
   这盏按 `7.0` 能量、`34°` 角、`5.2 m` 高布置的 `SpotLight3D`，在室内体积雾
   （`TowerAtmosphere3D.BASE_INTERIOR_VOLUMETRIC_FOG_DENSITY = 0.0035`）里会自己散出一根
   **真·体积锥**。同目录的 `chest_ground_light.tscn` 早就写了 `light_volumetric_fog_energy = 0.0`，
   本次让聚光也按同一口径断开。该属性只影响雾散射，**不影响地板与箱体的受光亮度**。

## 保留了什么

顶部聚光 `ChestSpotlight`、正面补光 `ChestSpotlightKeyLight`、箱下真实地面灯
`ChestGroundLight`、暖白近地灯 `ChestLootLight`、开启/收灯曲线（`0.84 s` 展开、
光落定后才显箱、`0.30 s` 收灯）全部不变。

## 为什么不删代码

沿用 `Enemy3D.OVERHEAD_HEALTH_BAR_VISIBLE` 的做法：留一个布尔。
`_apply_chest_spotlight_progress()` 取光柱用的是 `get_node_or_null`，节点不存在时该段自然跳过，
展开曲线不需要分叉；要回滚只改一个常量，不用重新拼网、重做着色器参数。

## 验收

| 项 | 结果 |
|---|---|
| `--import` 全量编译 | 零 `SCRIPT ERROR` / `Parse Error` |
| `verify_chest_appear_fx_prompt` | 退出 0 |
| 新增断言 | `ChestSpotlightBeam` 节点不存在（两档各一条）、`spot.light_volumetric_fog_energy == 0` |

断言断的是**节点不存在**而不是常量值：常量留 `true` 却忘了解引用时，断常量照样绿。

未做：真机/窗口目视确认光柱消失后宝箱在暗场里是否还够醒目。

## 相关文件

```
I:\工作项目\shellstrom2\ShellStorm2\src\world3d\TreasureChest3D.gd
I:\工作项目\shellstrom2\ShellStorm2\assets\shaders\chest_spotlight_beam.gdshader
I:\工作项目\shellstrom2\ShellStorm2\tests\verification\verify_chest_appear_fx_prompt.gd
```
