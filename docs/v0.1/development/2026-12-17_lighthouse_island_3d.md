# 低模灯塔海岛 · 拆件 / 三视图 / Blender 拼装 v001

日期：2026-12-17；记录ID：`lighthouse-island-3d-v001`；功能ID：`ASSET-PIPELINE`（独立场景资产批次，不接入现有远征关卡）；工程版本：0.1.0；代码基线：工作区（未提交）；交付提交：工作区。

## 变更与原因

按用户参考图，围绕灯塔、地砖、石阶、草丛、岩石、石柱、树、木楼梯八类组件建立可编辑的低模海岛资产。起点为手工可编辑的低模与可重开的 `.blend`，终点为单文件整岛拼装和 8 类 20 个拆件；本次不接 Godot 场景，不修改正式运行资产。

- **Nano Banana 3 图像输入**：通过本机 Magpie 的 `gemini-nano-banana-3:generateContent` 生成并保留 10 张原图和回执：1 张组件拆件图、8 张逐件正交三视图、1 张颜色母图。原始回执见 `art_source/environments/lighthouse_island/generated/nano_banana_3/*.meta.json`。
- **建模与 UV**：`source/scripts/build_lighthouse_island.py` 构建 20 个低模组件网格（8 类、含尺寸变体与附加木构）、海岛地形、水面和背景小物。所有组件网格共用 `AtlasUV` 与单一 `ATLAS_Lighthouse_Painted` 材质；每个面落在 5×5 栅格的一个内缩色格内，颜色来自 Nano Banana 3 颜色母图。
- **拼装**：主集合 `01_ASSEMBLY_LighthouseIsland` 含 98 个链接组件实例和 2 个背景角色，合计 100 个角色/实例，17,958 个三角面。组件库集合 `02_ASSET_LIBRARY` 默认隐藏但可逐件编辑。
- **导出**：`exports/output/` 有 20 个纯几何 GLB，带 `POSITION / NORMAL / TEXCOORD_0`，无内嵌图片；外部颜色母图为 `textures/lighthouse_atlas.png`（2048²，由原始 JPEG 无损换容器为 PNG）。

## 验证结果

| 检查 | 环境 | 结果 | 证据 |
|---|---|---|---|
| 图像来源 | Magpie Nano Banana 3；原始 HTTP 200，返回模型 `gemini-nano-banana-3` | 10/10 回执哈希一致、有 responseId | `generated/nano_banana_3/`；`evidence/validation_report.json` |
| 最终构建与渲染 | Blender 5.2.2 LTS `--background --factory-startup`；Cycles CPU；无工程存档依赖 | 退出码 0；1600×900 主视、俯视；24 张 560² 正交组件图 | `_scratch/lighthouse_island_3d/build/final_build.log`；`previews/` |
| 重开验收 | Blender 独立进程重开 `source/lighthouse_island_master_v001.blend`，不依赖工程存档 | 退出码 0；0 失败、0 警告 | `_scratch/lighthouse_island_3d/build/validate.log`；`evidence/validation_report.json` |
| UV/材质 | 独立重开读取实际网格 | 20/20 库网格存在 `AtlasUV`；UV 越出色格 0、退化多边形 0；只有 1 张打包位图 | `evidence/validation_report.json` |
| GLB 导出 | Blender 独立重开主文件、逐件导出 | 退出码 0；20 个 GLB，均为单 mesh、0 内嵌图片、带 UV/法线 | `exports/output/`；`exports/export_manifest.json` |

**预期与排除**：最终 Blender 日志含 Blender 启动时扩展缓存目录已存在的 `WinError 183` 警告，非资产脚本错误；未计为失败。`_scratch/` 内过程草稿 `draft_hero_island_v001.png` 是迭代证据，不代表最终产物。Nano Banana 3 输出是建模/贴图参考与颜色母图，不是自动三维重建；模型由 Blender 脚本按三视图重建。

## 对照与已知差异

- 并排对照：`previews/reference_vs_result.png`；组件三视图总览：`previews/components_orthographic_sheet.png`；终稿：`previews/hero_island_v001.png`、`previews/top_island_v001.png`。
- 还原了参考图的主要轮廓与部件关系：粉红崖壁海岛、黄绿草地、红瓦暖灰灯塔、拱门、右下沿海长石阶、两侧有绳木栈桥/码头、石柱、树、礁石、火炬和两位企鹅。
- 仍为简模近似：石阶/礁石数量与形状、灯塔开窗数量、木桥栏杆细节、地形轮廓未逐像素复刻；海面为程序化水色，非额外 Nano Banana 贴图；后景企鹅和旗标为辅助背景，不属于八类可复用组件。未产出法线/金属度 PBR 通道，未导入 Godot。

## 复现与索引

- 生成主文件：`blender --background --factory-startup --python-exit-code 25 --python art_source/environments/lighthouse_island/source/scripts/build_lighthouse_island.py -- --project-root <repo> --quality final --save --views hero,top,components`
- 重开验收：`blender --background <master.blend> --python-exit-code 25 --python art_source/environments/lighthouse_island/source/scripts/validate_lighthouse_island.py -- <asset_root>`
- 组件 GLB：`blender --background <master.blend> --python-exit-code 25 --python art_source/environments/lighthouse_island/source/scripts/export_lighthouse_components.py -- <asset_root>`
- 资产清单：`art_source/environments/lighthouse_island/lighthouse_island_manifest.json`。
- 本记录为独立艺术资产批次；状态 `source_delivered`（S2 可编辑带色 Blender 源与拆件已交，S3/S4 未执行）。未更新正式远征关卡、运行路径、Prefab、存档或 C# 配置。
