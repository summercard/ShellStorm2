# 远征02 · 破旧医院 3F 门诊层 · S2 带色整房 v001

S2 审阅稿：仅交 Blender 整房源件与颜色图，未导入 Godot、未改任何正式场景/数据。

- 主文件：`远征02_破旧医院_3F门诊层_S2_v001.blend`（一个文件三个场景）
  - `01 · 3F 门诊 · 整房`：25×25 m 通用房（5×5 地砖 25 块、直墙/门墙 12.9 m 高 0.30 m 厚、L 角柱、2.2×2.5 门洞 + 活动门扇，导诊台/候诊长椅/推床/输液架/药柜/更衣柜/推车/隔帘/垃圾桶/灯管/配电箱）。
  - `02 · 全部组件 | 01–18`：18 个编号组件逐件可编辑（全顶点共享同一张 `albedo.png`，`AtlasUV` 层）。
  - `03 · 门组试拼`：门墙 + 关闭/开启 70° 两扇门扇对照。
- 颜色图：`source/albedo.png`（2048² sRGB 母图，6×6 36 格原料裁排到 `atlas.json` UV r1 固定格 + 装饰格）、`source/albedo_runtime.png`（1024² 运行图）；原图 `evidence/S2/nano-original/source.jpg`，提示词 `source/prompt.txt`。
- 组成规则：新制通用墙 12.9 m（直墙/门墙/L 角齐顶）、地砖 5×5×0.30、门洞 2.2×2.5 m；组件定义 18 个（含结构 5 + 陈设 13），≤50；同族常规 ≤3。
- 重建：`blender --background --factory-startup --disable-autoexec --python scripts/blender/exp02_s2/build.py -- <job> <新路径.blend>`；渲染 `blender -b file.blend --python scripts/blender/exp02_s2/render.py -- <outdir>`；图集合成 `python scripts/blender/exp02_s2/compose_atlas.py <job>`。
- 预览：`evidence/S2/renders/01.png`（整房剖视）、`02.png`（组件库）、`03.png`（门组）。
- 未做：法线/金属度（S3 补齐）、优化导出 GLB、Godot 预制件/正式房间、S4 验收；房间只是通用样板房，不是 3F 门诊层 8 间具体房间的正式拼装。
