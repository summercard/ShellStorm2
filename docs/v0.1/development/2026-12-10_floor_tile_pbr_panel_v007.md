# 战局通用地砖 R01 C01/C02：PBR 面片版 v007

日期：2026-12-10
范围：`ENV-BATTLE-COMMON-FLOOR-TILE-R01-C01` / `-C02`
状态：正式美术已接入（v006 → v007）

## 做了什么

业主给的活是「做一个新的 BRP 材质球，把两个模型改成 5×5 方形面片（不动阻挡），
三张贴图按 albedo / normal / metallic 贴进去，重新导入替换现在的地板」。

| 项 | v006 | v007 |
|---|---|---|
| 几何 | 20 个输出网格（底板 / 压边 / 自发光拼缝 / 标识 / 磨损 / 格栅） | 单块薄盒，6 面 |
| 三角面 | C01 2188 / C02 2248 | 各 12 |
| 顶点 | C01 4496 / C02 4506 | 各 24 |
| 材质 | 3 个色盘角色（紫骨架 / 青绿大面 / 自发光 UI） | 1 个 PBR 材质（baseColor + normal + metallicRoughness） |
| GLB | 176 KB（无贴图） | 2.7 KB（贴图外链） |
| 贴图 | 共享色盘 512px | 三张 1024px 独立贴图 |
| 碰撞 | Box 5×0.056×5 / 5×0.081×5 | **逐值不变** |
| snap 偏移 | −0.056 / −0.081 | **逐值不变** |

两块合计 4436 → 24 三角面（−99.46%）。

## 三个不显然的决定

### 1. 保留厚度，没有做真正的零厚度面片

业主说「改成 5X5 的方形面片」。若按字面做成零厚度单面，`snap_to_walk_plane_offset_m`
（−0.056 / −0.081）就失去意义，而这批砖已经被**硬摆**进 `expedition_*`、
`f00_*_static_layout.tscn` 等 55+ 处静态布局与 `DungeonRoom3D._build_safe_room_floor_tiles`、
`TrainingRangeEnvironment3D` 的代码里，每一处都写着具体的 Y 值。

改成零厚度需要同步改这些坐标，收益只有 10 个三角面，风险是把整层地板错位 ——
而这层地板承重归 `TowerFloorStage3D._build_support()`，视觉错位不会报错，只会穿地。
因此采用「单块薄盒」：视觉上就是一块 5×5 面片（细节全在贴图里），
厚度、包围盒、碰撞、偏移四项逐值不动。

### 2. 金属度图重新打包成 glTF 标准的 metallic-roughness

业主只给了三张图，缺粗糙度图。glTF 的 `metallicRoughnessTexture` 是一张图，
**G = roughness、B = metallic**。直接把灰度金属度图当 MR 图接上去，粗糙度会变成
「金属度的灰度」—— 金属区反而更粗糙，画面会很脏。

所以新增 `metallic_roughness.png`：`R=255`（无 AO 图，置满不压暗）、
`G = round(0.45×255) = 115`（常量粗糙度）、`B = 金属度原图`。
美术交付的纯灰度原件 `metallic.png` 留在同目录不参与渲染，作为换图时的重打包依据。

Blender 侧接法必须是「同一张 MR 图 → Separate Color → G/B 分别进 Principled 的
Roughness/Metallic」，导出器才会原样复用这张图并让 `roughnessFactor` 留空。
只接 B、把 roughness 当常量填，导出器会另烘一张图，文件名和像素都变、贴图数从 3 变 4。

### 3. 贴图外链，撕掉共享色盘后处理

`.glb.import` 里挂着 `import_script/path=res://tools/asset_pipeline/scene_facility_shared_palette_post_import.gd`。
这个后处理会**无条件**把每个 surface 的 `albedo_texture` / `emission_texture` 改写成
`设施低亮多巴胺色盘_10x10_512.png`，并把 filter 设为 NEAREST。

留着它，PBR 贴图会被整体覆写成一张色盘图 —— 画面全白/全色块，**import 过程零报错**。
已把两个 `.glb.import` 的 `import_script/path` 置空。这是本组最容易复发的一处，
所以专门写了断言盯着。

Blender 只在 `GLTF_SEPARATE` 模式才写外链贴图，`GLB` 一律内嵌。新增
`tools/asset_pipeline/link_glb_textures_to_files.py` 做后处理：改写 `images[].uri`，
丢掉这些 image 专用的 bufferView 与 BIN 字节，重算 `byteOffset` 并同步 `accessors` 索引。
GLB 由此从 2.5 MB 降到 2.7 KB，贴图走 Godot 自己的 VRAM 压缩 + mipmap 管线
（内嵌贴图在 GLB 里是裸 PNG，512px 上限、开不启 mipmap 都不受控）。

## 副作用（业主需要知道）

**C01 与 C02 现在看起来一样。** 两块共用同一套贴图，原来 A/B 棋盘的花纹差消失了，
只剩 25 mm 厚度差（0.056 vs 0.081）。

若要保持棋盘观感，两条路：
- 给 C02 单独一套贴图（比如把图整体调暗一档，或换一种面板纹样）；
- 或者接受统一观感，把 A/B 机制降级成「纯承重差异」。

本轮按业主「三张贴图贴进去」的字面执行，没有自作主张造第二套图。

另外 C02 有一个**顺带修正**：v006 的格栅被拆成独立件后，视觉只到 0.056，
而 snap 是 −0.081 ⇒ 砖顶面比行走面低 25 mm（踩在上面像踩进凹槽）。
v007 薄盒补足到全厚 0.081，顶面正好落在 Y=0。

---

## 追加：albedo 调色（同日第二轮）

业主：**「这张图的黄色部分太扎眼了，帮我削弱整个图案的色彩对比。深灰色体谅一些，
臂外面的灰色稍微亮一点旧可以了，然后黄色饱和度降低。」**

脚本 `tools/asset_pipeline/retone_floor_tile_albedo.py`，只改 albedo，
结构 / UV / 尺寸**逐像素不动**。原件另存 `env_battle_floor_tile_r01_albedo_source.png`。

| 指标 | 调前 | 调后 |
|---|---|---|
| 黄色 饱和度 s | 0.640 | **0.454** |
| 黄色 明度 v | 0.623 | 0.603 |
| 深灰 平均 v | 0.347 | **0.354** |
| 浅灰（臂外面）平均 v | 0.642 | **0.667** |
| 整体对比 p95−p5 | 0.573 | **0.507** |

做法：HSV 分三步 —— 全局饱和度 ×0.62；黄色带 ×0.70（按色相距离余弦过渡，
不产生硬边）；明度走 13 点控制曲线，暗部 `0.16→0.25`、`0.30→0.395`，亮部 `0.62→0.66`
（「稍微亮一点」）。铜条单独给 ×0.78，两档之间留区分。

### 一个踩过的坑（记下来）

**降饱和会把黄条变成米色。** 第一版把黄色 s 压到 0.29，画面里黄条和主体浅灰的
明度几乎一样，黄色只剩一点点色相，肉眼看就是「奶油色」。根因是 s 一降，
蓝通道被抬起来（`#9b8244` 的 B 从 51 涨到 80），而黄条的明度又被明度曲线抬亮了。

修法两条一起上：
1. **黄色带不吃明度提亮**（`YELLOW_TONE_HOLD=0.85`，按原 v 保留 85%）；
2. **黄区再压一档 v**（`YELLOW_VALUE_MUL=0.95`）。

定档是靠 1:1 放大对比图看的（不是缩略图 —— 缩略图会把黄条糊成一片米色，
误判成「失败」）。对比图留在
`I:\工作项目\shellstrom2\ShellStorm2-work\probes\floor_tile_pbr\`：
`albedo_before_after.png`（前后并排）、`yellow_mult.png`（四档横向）。

### 参数语义提醒

`GLOBAL_SAT` / `YELLOW_SAT` / `COPPER_SAT` 都是**乘数**不是目标值。
原图黄色实测 s≈0.63，乘 0.70 ⇒ ≈0.44。第一版把 0.46 当目标值填进乘数位，
实际得到 s≈0.29 —— 压过头了。要改档位先看 `_stats()` 打出来的实测值。

---

## 贴图体积

三张 1024×1024，源 PNG 合计 **2.40 MB**：

| 贴图 | 源 PNG | 导入后（s3tc_bptc，运行时 VRAM） |
|---|---|---|
| albedo | 1,112,846 B（1.06 MB） | 699,116 B（0.67 MB） |
| normal | 851,186 B（0.81 MB） | 1,398,180 B（1.33 MB） |
| metallic_roughness | 550,268 B（0.52 MB） | 699,116 B（0.67 MB） |
| **合计** | **2,514,300 B（2.40 MB）** | **2,796,412 B（2.67 MB）** |

几点值得记：

- **法线图是最大的一块（1.33 MB），比 albedo 还大。** 因为它按
  `compress/normal_map=1` 走 RG 两通道高清压缩，压缩率比 albedo 低得多。
  它是三张里最该考虑降到 512 的一张 —— 但 5×5m 地砖在贴地视角下法线细节最显眼，
  先不动，等真机看观感再定。
- **GLB 只有 2.72 KB。** 贴图外链，不内嵌；v006 时是 176 KB（纯几何）。
- **一张 5×5m 地砖 = 一块薄盒 + 2.67 MB 纹理。** 远征01 一房 72 块砖共用同一套素材
  （同一 AssetID 的实例共享纹理），所以整关地板只付一份 VRAM，不是 ×72。

### 顺手修掉的一个浪费

`assets/art/` 下的一切都会被 Godot 自动导入成运行时纹理 —— 包括留档件。
第一轮我把 `albedo_source.png`（1.04 MB）和 `metallic.png`（0.89 MB）留在
`textures/` 里当备份，结果白生成了 4 个 `.ctex`，多占约 **1.9 MB 包体**。

已把这两张移到 `art_source/.../v007/source_textures/`（`.gdignore` 隔离），
并删掉孤儿 `.import` 与缓存。`assets/.../textures/` 现在只剩参与渲染的三张。

---

## 追加二：贴图降到 256（同日第三轮）

业主：**「全部改成256的」**。

| 贴图 | 1024 源 PNG | 256 源 PNG | 1024 运行时 | 256 运行时 |
|---|---|---|---|---|
| albedo | 1,112,846 B | 106,944 B | 699,116 B | 43,756 B |
| normal | 851,186 B | 86,807 B | 1,398,180 B | 87,460 B |
| metallic_roughness | 550,268 B | 53,258 B | 699,116 B | 43,756 B |
| **合计** | **2,514,300 B（2.40 MB）** | **247,009 B（241 KB）** | **2,796,412 B（2.67 MB）** | **174,972 B（171 KB）** |

运行时纹理省 **93.7%**。1024 母版归档在
`art_source/.../v007/source_textures_1024/`，换档脚本
`tools/asset_pipeline/downscale_texture_set.py --size <N>`（脚本优先读母版，
反复换档不会累积缩水）。

**观感检查**：并排渲染（`capture_floor_tile_sets.tscn`）确认 256 下
螺栓、格栅孔、磨损划痕仍可辨；近看略软，但 5×5m 砖在正常游戏视距里看不出差异。

顺带清掉了 1024 时代残留的 3 个 `.ctex`（无平台后缀那套，约 1.8 MB 编辑器缓存）。

---

## 追加三：98F 换走廊套件（同日第四轮）

业主：**「98层地板不要用这套，改成走廊的那一套地板。」**

### 改动

`DungeonRoom3D._runtime_floor_tile_component_id()` 增加
`authored_layout_asset_id == "ENV-BATTLE-BLOCK00-ART-LAYOUT-3D"` 分支：
98F 区块00 的四间房不再铺战局通用棋盘砖 C01/C02，改铺
**远征走廊房三变体** `ENV-EXPEDITION-L01-CORRIDOR-FLOOR_TILE_5M_A/B/C`
（与塔楼水平接驳走廊同一美术方向：抛光深灰板 + 缝线）。

| | 换前 | 换后 |
|---|---|---|
| C01 | 25 块 | 0 |
| C02 | 24 块 | 0 |
| 走廊 A | 0 | 18 块 |
| 走廊 B | 0 | 18 块 |
| 走廊 C | 0 | 13 块 |
| 合计 | 49 | 49 |

### 三个不显然的处理

**① 判据用布局 ID，不用楼层号。** `DungeonRoom3D` 拿不到 `floor_index`，
而区块00 的布局 ID 是本房唯一可靠来源；本文件已有 5 处同款先例。其余层
（99F 基地等）不受影响，继续用 C01/C02。

**② 变体按 `(i + j) % 3` 轮换，不是 `% 2` 棋盘。** 走廊砖只有三种花纹，
用 `% 2` 会让第三件永不出现，且大房里出现明显的 2×2 重复纹理。

**③ 先截通用棋盘砖，再判深色砖名单。** 第一版只改了「深色砖」分支就跑了，
结果一块也没换 —— 因为 98F 清单里的砖是 builder 直接产出的
`ENV-SHARED-GENERIC-FLOOR-TILE-R01-C01/C02`，它们**本来不在**深色砖名单里。
探针实测 0 块走廊砖才暴露出来。

### 补的两处契约

1. **走廊三件原本没有 `snap_to_walk_plane_offset_m`。** 远征静态布局是硬写坐标，
   不需要这个键；但程序化房间复用时要靠它落位。已给三件补
   `thickness_m = 0.397` / `snap_to_walk_plane_offset_m = -0.397`。
   实测 98F 地砖实例 y 从 −24.056/−24.081 变成统一的 −24.397，
   砖顶面正好落在走面 −24.000（房间基准）。
2. **`verify_block00_floor98_assembly.gd` 新增 `_check_floor_tile_set()`。**
   原来 F 段的碰撞断言对两套砖同样成立，换错套件**不报错、不崩**，
   其余 280 项照样全绿。新断言钉死「98F 必须全部是走廊套件」+「三变体都要出现」，
   并把 C01/C02 也留在样本白名单里 —— 万一映射被改回去，哨兵照样抓得到样本，
   不会空跑。

### 验证

| 门禁 | 结果 |
|---|---|
| `verify_block00_floor98_assembly` | **exit 0**，`BLOCK00_ASSEMBLY_OK checks=287`（原 282，新增 5 条） |
| `verify_floor_tile_pbr_material` | **exit 0** |
| `verify_grid_floor_tile_seamless` | **exit 0** |
| `verify_common_floor_tile_components_v004` | **exit 0** |
| `verify_expedition_level01_flow` | exit 1，**16 条既有失败**，与回退我的改动后逐字相同（已对照） |
| `verify_tower_camera_occlusion_flow` | exit 1，16 条既有失败，差异仅浮点末位（3.643↔3.655、10.272↔10.271） |

探针 `probe_floor98_floor_tiles.tscn`（本轮新增）会 dump 98F 每间房的
AssetID / prefab / Y / 世界 AABB，输出到
`I:\工作项目\shellstrom2\ShellStorm2-work\probes\floor98_floor_tiles.json`，
换砖前后可直接对表。

渲染对照：`capture_floor_tile_sets.tscn` 把两套砖并排放在同一场景
（中性天空 + 一主一补光），四张图在
`I:\工作项目\shellstrom2\ShellStorm2-work\probes\floor_tile_pbr\`
（`set_compare_overview.png` 等）。98F 的整层俯视图另有工坊
`capture_floor98_rooms_45.tscn`，但那套工坊带雾效与白化后处理，判颜色不可靠，
只看构图与铺装。

### 未做

- **98F 真机进房观感未验。** 只跑了装配门禁与隔离渲染。
- **走廊砖的旧变体 C 是否真用得上** 取决于房间格数奇偶；三件都进了 98F，
  但 A/B/C 各有几张花纹是否够用没画面确认。
- 战局通用 C01/C02 的 PBR 改动仍对所有其它关卡生效（远征01 十间房、训练场），
  那边本轮没重新渲染核对。

## 验证

| 项 | 命令 | 结果 |
|---|---|---|
| 新契约门禁 | `godot --headless --path . res://tests/verification/verify_floor_tile_pbr_material.tscn` | **exit 0**，`FLOOR_TILE_PBR_OK` |
| 原铺装门禁 | `... verify_grid_floor_tile_seamless.tscn` | **exit 0**，相邻净缝 0.0000 m |
| 资产命名 | `python scripts/check_asset_runtime_naming.py` | `ASSET_RUNTIME_NAMING_OK`，备份残留 0 |
| 验证登记 | `python scripts/check_verification_registry.py` | `VERIFICATION_REGISTRY_OK scenes=349` |
| 文档契约 | `python scripts/check_documentation_contracts.py` | 仅 7 条历史断链（预存，与本次无关） |

新门禁 `verify_floor_tile_pbr_material` 钉住 4 组共 20 余条断言：

1. 三张贴图存在、同分辨率、法线图按 `compress/normal_map` 导入且生成 mipmap；
2. 两个 `.glb.import` 都不许挂色盘后处理、贴图不许回退成内嵌；
3. prefab：`asset_version=v007`、几何 12 面、包围盒 5.00×厚度×5.00、
   底面中心原点、厚度与 snap 互为相反数；
4. 材质：baseColor/normal/metallic/roughness 四个槽都指向外链文件（有 `resource_path`），
   metallic 走 BLUE 通道、roughness 走 GREEN 通道；
5. 碰撞：仍为 BoxShape3D 且尺寸/中心逐值不变。

真实渲染：`godot --path . res://tests/verification/capture_floor_tile_pbr.tscn --resolution 1600x900`，
出四张 PNG 到 `I:\工作项目\shellstrom2\ShellStorm2-work\probes\floor_tile_pbr\`。
人工核对结论：贴图方向正确、3×3 铺装无缝、金属反射可见、低角度无台阶。

## 未做 / 待裁决

- **真机战局内观感未验。** 只跑了隔离渲染场景（中性天空 + 一盏主光 + 一盏补光）。
  实际战局的紫青调环境光、后处理与雾效下金属度可能偏亮或偏暗，需要进远征01 看一眼。
- **C01/C02 观感统一**（见上节副作用）——等业主决定要不要第二套贴图。
- **侧面 UV 是一色。** 四个侧面取贴图最外圈像素（`0.5, 0.0015`，那圈是深灰边框），
  平铺时看不见；但站在台阶下方仰视 25 mm 台阶侧面时是一条纯色带。
- **贴图未做流式/降级。** 三张 1024px 图常驻，`runtime_texture_policy.json` 的
  `global_max` 是 1024，未超；但没进 LOD 或按距离降采样。

## 产物路径

- 制作源 `art_source/environments/tower_zones/battle/source/common_components/floor_tile_5m/v007/floor_tile_r01_pbr_source_v007.blend`
- manifest 同目录 `asset_manifest.json`
- 构建 `scripts/blender/build_floor_tile_r01_pbr_v007.py`
- 外链后处理 `tools/asset_pipeline/link_glb_textures_to_files.py`
- 台账升级 `tools/asset_pipeline/bump_floor_tile_ledger_v007.py`
- 运行 GLB `assets/art/environments/tower_zones/battle/components/common_components/floor_tile_5m/`
- 贴图 `.../floor_tile_5m/textures/`
- Prefab `assets/art/environments/tower_zones/battle/runtime/common_components/floor_tile_5m/`
- 门禁 `tests/verification/verify_floor_tile_pbr_material.{gd,tscn}`
- 截图 `tests/verification/capture_floor_tile_pbr.{gd,tscn}`
