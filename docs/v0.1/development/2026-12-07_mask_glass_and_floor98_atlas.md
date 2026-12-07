# 面罩玻璃反光层 + 98F/97F 刷怪示意页

- 日期：2026-12-07
- 范围：角色外观（面罩）· 设计工具（图集）· 剧情表现（大特写反光）
- 本页为前一批图集和反光层的时点记录。后续正式 97F 附楼、面罩片尾实际渲染与证据见[主线 r2 续作](2026-12-07_main_story_prologue_rebuild.md#7-r2-续作与最终证据)。本页图集仍不可用作现行布怪事实源。

## 1. 起因

两条诉求：

1. 面罩要有一层**反光材质**，与屏幕画面**叠加**（不是替换）。
2. 参照 `outputs/exp01_spawn_atlas.html`（远征01 用**正交俯视真美术截图**加标注）的做法，
   给 98F / 97F 也做一份能一眼看清「房间在哪、怪在哪」的页面。

## 2. 面罩反光层

### 2.1 为什么是独立一层，而不是改表情材质

`ElectronicMaskExpression3D` 每次切表情都会**整份替换** `ExpressionPixels.material_override`
（`_pixel_material = material.duplicate()`），开场影片还会再替换一次成 SubViewport 贴图。
把反光写进材质，换表情/播影片时反光就一起消失 —— 而开场那一段恰好是「先播影片、再切表情连拍」，
反光会闪掉两次。

所以反射做成**盖在屏幕前面的第二个网格**（`Visual/MaskGlassReflection`）：

- 同一份 mesh、同一份 `skin` / `skeleton`，所以表情换网格时它跟着换；
- `material_override` 自持一份 `ShaderMaterial`，底材质怎么换都与它无关；
- 挂在 `Visual` 的**最后一个子节点**，保证最后渲染。

### 2.2 shader：`assets/shaders/mask_glass_reflection.gdshader`

`render_mode unshaded, blend_add, depth_draw_never, cull_disabled`。

三个决定：

- **叠加混合**而不是 alpha：屏幕是自发光的，玻璃反光是**加**上去的亮，不是盖一层半透明灰。
- **不写深度**：它贴在屏幕前面 1.5 mm，写深度会把屏幕本身的深度搞乱。
- **全程序化**：不采屏幕纹理、不用反射探针。99F 基地是暗室内，真 PBR 反射算出来是一片黑，
  端到端看就是「没加」。

反光由四部分叠加：菲涅尔（正对几乎全透、侧看明显）+ 斜向窗光带（随视角滑动）+ 窄高光 +
细划痕噪点。全部参量可调，默认 `strength = 0.32`。

### 2.3 剧情通道

`MainStoryPrologue3D` 新增 `story.prologue.mask_glass`：

```json
{ "at": 0.0,   "do": "story.prologue.mask_glass", "strength": 0.55, "duration": 0.6 }
{ "at": 22.9,  "do": "story.prologue.mask_glass", "strength": 0.32, "duration": 1.2 }
```

面罩大特写期间把反光调到 0.55（看得出「隔着一层玻璃」），拉远后回落到 0.32 ——
远景里 0.32 已经够，再高整张脸会发灰。已写进 `nar_main_000_mask_wake.json`。

`strength < 0` 表示「只做过渡不改目标值」，方便以后接滑杆式调节。
面具没有这个通道时返回 `degraded`，不报错、不阻断剧情（按 `get_property_list()` 判能力，
不按节点名或版本号判）。

## 3. 98F / 97F 示意页

产物：`docs/v0.1/design/refs/tower98_97/塔楼98-97层平面与刷怪示意.html`（单文件自包含，256 KB）

### 3.1 98F：真美术正交俯拍

沿用 exp01 那次的口径 —— **底图是游戏里那间房的实际模型**，正交相机正上方拍下，
标注按米叠上去。抓图器：`tools/capture_floor98_topdown.tscn` +
`capture_floor98_topdown.gd`，输出 `outputs/floor98_topdown/*.png` 与 `manifest.json`。

四个坑（都是这次实测踩出来的，写进脚本注释）：

| 现象 | 原因 | 处理 |
|---|---|---|
| 全图均匀灰蓝、只有 224 种颜色 | 相机拉到 +60 m，穿过了 99F/100F 的楼板 | 相机高度改成「地面 + 8 m」，落在本层内部 |
| 房间只占画面中间一小块 | 邻房地板把画框填满 | 拍某间时把其余房间 `visible = false` |
| 几乎全黑 | 98F 是「未开灯的办公室」，原环境亮度近 0 | 自建 `WorldEnvironment` + 正上方平行光 |
| 画面里有 HUD / 玩家 | 塔楼场景默认带 HUD 与玩家 | 关 `CanvasLayer`、隐藏玩家 |

另外两个结构性事实：区块00 的顶板节点名是 `RoomRoof`（不是 `Ceiling`），
且 `enable_optional_room_roof` 只在**建房时**生效，建好之后只能事后 `visible = false`；
房间壳体按「当前房 + 邻房」流送，所以抓图前要先把玩家挪进目标房并等 14 帧。

`manifest.json` 记录每张图的 `span_m` / `center` / `size` / `px`，
网页生成器据此把世界米换成图内像素 —— 换房间或改边距之后网页端不用改代码。

### 3.2 97F：一度被我判错，现已更正

**先说错的那一版。** 上一版这里写「97F 打不到」，判据是
`TowerDescent3D.DEEPEST_PLANNED_FLOOR = 98` + 「98F 办公室西墙没有向下的门」。
结论是错的，因为**我只查了塔楼程序化房间（`_room_by_id` 4 间），漏了北向井道这条独立手作通道**。

**实际情况（实测，`verify_floor97_access` 25 项全绿）：**

爸爸办公室北墙裂口 → 西向 20 m 走廊 → 井道下落 11.9 m → 97F 附楼。
- 井道节点：`Blocks/Stairs/OfficeNorthPassage`（`OfficeNorthRoute3D`，`FLOOR_INDEX = 3`）
- 97F 附楼：`Blocks/Stairs/OfficeNorthPassage/Floor97`（`ENV-TOWER-F97-CABLE-ANNEX`）
- 落点世界 `(-52.5, -35.9, -8.5)`，97F 层高 `-36`，差 0.1 m
- 走廊地面有碰撞，探头射线能打到 `-35.902`

**关键区别**：`DEEPEST_PLANNED_FLOOR` 只决定**塔楼程序化房间**生不生成，
与这条手作井道无关。井道在 `_ready()` 里先关、等 98F 的 floor stage 建好并通过
位置校验（差 ≤1 cm）才 `set_route_active(true)` —— 所以**必须先跑 98F 装配再测**，
否则读到的永远是「关闭」，那正是我上一轮踩空的地方。

**97F 的真实布局**（手作，不是生成器）：四个区域写在场景 `Footprints/*` 的 `size_xz_m` 里。

| 区域 | 世界中心 | 尺寸 | 网格 / 碰撞体 |
|---|---|---|---|
| `Vestibule` 楼梯间 | (−47.5, −8.5) | 10 × 5 m | 8 / 11 |
| `Corridor` 走廊 | (−45.0, −31.0) | 5 × 40 m | 30 / 35 |
| `OfficeWest` 西办公室 | (−55.0, −23.5) | 15 × 15 m | 27 / 18 |
| `OfficeEast` 东办公室 | (−35.0, −38.5) | 15 × 15 m | 27 / 18 |

门位：`Landing`（井道进来，楼梯间西墙）、`Terminus`（走廊北端）。

上一轮按 `FloorPlanGenerator` 做过的那版（16 房 / 绕圈 / 4 条支路）**全部作废** ——
生成器跟这一层无关。快照里留作 `floor_97_generator_wrong`，只为对照，不参与出图。

**97F 现在缺的是「内容层」，不是「通路」。** 实测 `_room_floor_index` 里 97F 房间数 = 0、
`_floor_stages` 只有 `[0,1,2]`、97F 内怪物 = 0。所以没有房间进入检测、清房锁门、HUD 房名，
`spawn_placements` 这套房间驱动的刷怪也挂不上。图上那张是**布怪设计**，还没写进运行数据。

落地要先解决三条约束（已写进页面，未动手）：

1. `DEEPEST_PLANNED_FLOOR` 不能简单改回 97 —— 那会让 98F 长出「西墙向下」的常规楼梯门，
   与「走北破口」这条唯一通路冲突。
2. 97F 塔楼 stage 若建起来，楼板会在 y = −36 铺满；附楼地板在 −35.9，**会被盖住 0.2 m**。
   得照 98F 的做法用 `support_keep_out_rects` 把四个区域挖开。
3. 不能再建一套房间壳 —— 附楼已有 30/27/27 个网格、35/18/18 个碰撞体。
   房间只应登记逻辑边界。

## 4. 版式自检（脚本内）

图上「文字压在别的房间上」「标签被房间边框裁掉」「文字压住数字徽标」这三类问题，
在 1280 px 截图里肉眼看不出来，但打开就是错的。所以生成器里加了 `LayoutAudit`：
收集每个标签的**字形包围盒**（按上伸部 0.8 em、下伸部 0.25 em 算，不按基线算）、
每个房间矩形、每个徽标圆，逐对判相交，有问题就 `SystemExit(1)`。

它抓到过三个真实缺陷（都是我自己的写法错）：

- 文字包围盒按基线当上缘 ⇒ 标签在数学上「悬在房间外面」；
- 97F 入口/出口按 `key` 判（`"stair_entry"` 是 `role`，不是 `key`）⇒ 一路落到「主路 0」；
- 长廊那句标注没纳入审计 ⇒ 压住了 `main_02` 的底边和支路框顶。

## 5. 顺带修掉的一颗地雷：`_scratch` 里的重复 `class_name`

跑 `verify_main_story_prologue` 时它突然在 **解析阶段**就红了：

```
Parse Error: Cannot find member "PROLOGUE_ENCOUNTERS" in base "Block00MasterOfficeLayout3D"
```

常量明明就在 `src/world3d/Block00MasterOfficeLayout3D.gd` 里（第 190 行），
同一个类的其它常量（`PEACEFUL_ZONE` / `LAYOUT_MANIFEST_PATH` / `FLOOR_NUMBER`）却能正常读到。
查 `.godot/global_script_class_cache.cfg` 发现注册路径是：

```
"class": &"Block00MasterOfficeLayout3D",
"path": "res://_scratch/baseline_bak/HEAD_Block00.gd"   ← 一份 12-02 的备份
```

`_scratch/baseline_bak/` 里有 **两个** 备份脚本都写着 `class_name Block00MasterOfficeLayout3D`
（`Block00MasterOfficeLayout3D.gd` 与 `HEAD_Block00.gd`），Godot 的全局类缓存挑了 `HEAD_Block00.gd`。
于是 `Block00MasterOfficeLayout3D.XXX` 在别的脚本里解析到的是**旧备份**。

这不是测试的问题，是真实风险：任何引用该类的地方（包括 `TowerDescent3D` 的 98F 覆盖路径）
都可能静默拿到旧布局，而报错只表现为「常量找不到」。

处理：给 `_scratch/` 加 `.gdignore`（不动备份文件本身），再删掉
`.godot/global_script_class_cache.cfg` 让它按正确路径重建（旧缓存已备份到工程外）。
重建后缓存指向 `res://src/world3d/Block00MasterOfficeLayout3D.gd`，常量 `size = 4` 正常。

**连带影响**：修之前全项目冷启动还有两条解析错误 ——
`InventoryUI.gd:1483` 的 `face_rect` 类型推断失败、`FateCardGameBridge.gd` 因此编译失败。
这两条本轮一个字都没改，修完缓存后一起消失。全项目冷启动现在是 **0 条 `parse error` / `failed to load script`**。

## 6. 验证

| 项 | 结果 |
|---|---|
| `verify_mask_glass_reflection`（新建，已登记 core） | **23 项检查 0 失败，退出 0** |
| `verify_floor97_access`（新建） | **25 项检查 0 失败，退出 0**（井道激活 / 接口对齐 0.0000 m / 落点 −35.90 / 四区域尺寸与场景一致 / 走廊可站立） |
| `verify_main_story_prologue`（上一轮建的） | **87 项检查 0 失败**（修掉类缓存地雷后才恢复通过） |
| `python3 scripts/check_verification_registry.py` | `VERIFICATION_REGISTRY_OK scenes=341`（core 264 / visual 42 / manual 27 / retired 2） |
| `python3 scripts/check_level_decoupling.py` | 退出 0，**0 违例** |
| `python3 scripts/check_documentation_contracts.py` | 724 文档 / 4012 链接 / **11 条既有断链，本轮新增 0** |
| `python3 scripts/build_tower98_97_atlas.py` | 退出 0；三张图版式自检 0 问题（98F 俯拍 7 徽标 / 98F 总平面 4 标签 / 97F 16 房 17 标签） |
| Godot 全项目冷启动（`--quit`） | **0** 条 `parse error` / `failed to load script` |

`verify_mask_glass_reflection` 验的是能在 headless 判定的事实：罩层是否建在
`ExpressionPixels` 的最后一个兄弟位、是否与屏幕共用 mesh/skin/skeleton/层掩码、
换表情后是否跟着换、`strength` 是否写进 shader 参数并收敛到 0..1、
以及**整份替换底材质时罩层是否不受影响**（这是本设计的核心主张）。

## 6. 未做（不代签）

- **反光的实际观感未真机确认**：headless 用 dummy 渲染器，shader 不真编译。
  强度 0.32 / 0.55 是起始值，必须在实机上按 99F 那盏灯的亮度再调一次。
- **俯拍图上的徽标与真实怪物摆点的对位未真机核对**：徽标按 `spawn_placements` 的盒子中心画，
  盒子内部「三只具体站哪」由 `SpawnBoxCatalog` 散点决定，图上不体现。
- **97F 的布怪还只是设计值**：路是通的（`verify_floor97_access` 25 项绿），但这一层没有房间记录，
  怪物一只都没刷、宝箱没放。`Floor97Encounter3D` 那套按生成器写的注入规则**整段作废**，
  需要重写成「按附楼四个区域布点」。
- **`Floor97Encounter3D.gd` 现在是一份错代码**：它按 `main_path_keys`/`role` 找长廊和支路，
  而 97F 根本没有 plan。留着不删是为了不扩大改动面，但它不该再被调用 —— 下一轮要么重写要么下线。
- 98F 全流程贯通、面罩影片的实际映射、五段镜头 —— 仍然未实测（沿用上一轮结论）。

## 7. 变更清单

新增：

- `assets/shaders/mask_glass_reflection.gdshader`
- `src/player3d/customization/ElectronicMaskExpression3D.gd`（改：加罩层与 `glass_reflection_strength`）
- `src/narrative/MainStoryPrologue3D.gd`（改：加 `story.prologue.mask_glass`）
- `data/narrative/nar_main_000_mask_wake.json`（改：两条 `mask_glass` 指令）
- `tools/capture_floor98_topdown.gd` / `.tscn`（新：正交俯拍抓图器）
- `scripts/build_tower98_97_atlas.py`（新：图集生成器 + 版式自检）
- `tests/verification/probe_floor_98_97_layout.gd` / `.tscn`（新：98F/97F 布局实测导出）
- `tests/verification/probe_floor97_synthetic.gd` / `.tscn`（新：97F 拓扑单算）
- `tests/verification/verify_mask_glass_reflection.gd` / `.tscn`（新：面罩反光验收）
- `docs/v0.1/design/refs/tower98_97/塔楼98-97层平面与刷怪示意.html`（产物）
- `docs/v0.1/design/refs/tower98_97/layout_snapshot.json`（实测快照）
- `outputs/floor98_topdown/*.png` + `manifest.json`（俯拍原图）

改：

- `scripts/run_verification_suite.sh`（登记 `verify_mask_glass_reflection` 到 core）
