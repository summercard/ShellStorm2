# 远征 02 · 新医院组件导入记录

正式路径 `res://assets/art/environments/tower_zones/expedition/runtime/expedition_02/ward/`。components 的同名场景引用 models 的 ArrayMesh 资源。直接子节点 Visual 共享网格，使用 materials 的外部 StandardMaterial3D。三种材质均绑定同一套 1024 × 1024 颜色、法线和金属度，灯泡复用颜色图发光。

## 源文件和几何

以 ward.blend 原件另存独立优化版 ward_optimized.blend。在新进程中重开，导出 glb 下的单件文件。材质按主体和发光面合并。移除完全封闭的内面和受地面遮挡的底面。23 件基础模型各取一个，合计从 27,228 变为 26,254 三角面。Godot 新建隔离工程实读 26 份模型，共 29,232 三角面，包含下述三个裁剪变体。自动 LOD 沿用 Godot 4.7.2 网格导入设置，保留近景原面数，统计取最高精度。详见 [四向轮廓](comparison.html)、[逐面 UV 与签名](exported.json)、[Godot 数据](components.json)。

- 模型单位米。地面标高为 0，直墙和门墙正面朝 +Z。03 以两墙轴交点为原点，双臂分别朝 +X 和 +Z。02_inner 和 04_inner 在墙中线裁去背半部，用于两间共享墙。02_trim 为独立蛇关的 2.84 米矮墙变体。
- 白盒原位分段碰撞、门状态、开关、灯光和行为挂点沿用游戏所有者，组件只提供视觉。门扇按原点对正，2.2 × 2.5 米。高墙按本关确认值 12 米。病历纸、灯管等不生成新阻挡。
- 原件 SHA-256 `f61512bd8cae6ea2691bbee4b82101b1cf22c537e3eafcef7d4b2ec6ff74e207`
- 优化版 SHA-256 `241388dda60dde589925ebd7b1e85bf60b9e6f1e1c82fffa4d20098924dccc5a`

## 单件清单

|编号|三角面|表面数|图集区域|资产标识|
|---|---:|---:|---|---|
| 01 | 12 → 12 | 1 | floor | expedition_02_ward_01 |
| 02 | 1589 → 1535 | 1 | brass, dark, rib, rubber, steel, teal, wall_L, wall_M, wall_U | expedition_02_ward_02 |
| 02_inner | 1581 → 1527 | 1 | brass, dark, rib, rubber, steel, teal, wall_L, wall_M, wall_U | expedition_02_ward_02_inner |
| 02_trim | 562 → 514 | 1 | brass, dark, drape, enamel, linen, rib, steel, teal, wall_L, wall_M, wall_U, wood | expedition_02_ward_02_trim |
| 03 | 3178 → 3148 | 1 | brass, dark, rib, rubber, steel, teal, wall_L, wall_M, wall_U | expedition_02_ward_03 |
| 04 | 1113 → 967 | 1 | amber, dark, linen, rib, steel, teal, wall_L, wall_M, wall_U | expedition_02_ward_04 |
| 04_inner | 1087 → 937 | 1 | amber, dark, linen, rib, steel, teal, wall_L, wall_M, wall_U | expedition_02_ward_04_inner |
| 05 | 868 → 832 | 1 | dark, door, glass, rubber, steel | expedition_02_ward_05 |
| 06 | 508 → 458 | 1 | cabinet, dark, drape, enamel, glass, linen, steel, teal, wood | expedition_02_ward_06 |
| 07 | 252 → 228 | 1 | cabinet, dark, enamel, pills, steel, wood | expedition_02_ward_07 |
| 08 | 680 → 624 | 2 | cabinet, dark, drape, enamel, glass, lamp, pills, steel, teal | expedition_02_ward_08 |
| 09 | 612 → 612 | 1 | dark, navy, rubber, steel | expedition_02_ward_09 |
| 10 | 1100 → 1092 | 1 | dark, drape, rubber, steel, teal | expedition_02_ward_10 |
| 11 | 776 → 774 | 1 | dark, drape, enamel, linen, rubber, steel, teal | expedition_02_ward_11 |
| 12 | 628 → 612 | 1 | dark, enamel, pills, rubber, steel | expedition_02_ward_12 |
| 13 | 492 → 484 | 1 | dark, enamel, linen, rubber, steel | expedition_02_ward_13 |
| 14 | 1052 → 896 | 1 | cabinet, dark, drape, enamel, glass, linen, steel, teal, wood | expedition_02_ward_14 |
| 15 | 2328 → 2326 | 1 | dark, drape, enamel, linen, rubber, steel, teal | expedition_02_ward_15 |
| 16 | 2060 → 1738 | 1 | cabinet, dark, enamel, rib, steel | expedition_02_ward_16 |
| 17 | 3092 → 3072 | 1 | dark, drape, rubber, steel, teal | expedition_02_ward_17 |
| 18 | 1544 → 1514 | 2 | cabinet, dark, drape, enamel, lamp, linen, navy, pills, rubber, steel | expedition_02_ward_18 |
| 19 | 3256 → 3248 | 1 | dark, navy, rubber, steel | expedition_02_ward_19 |
| 20 | 372 → 372 | 1 | concrete, drape, enamel, linen | expedition_02_ward_20 |
| 21 | 140 → 140 | 2 | dark, lamp, steel | expedition_02_ward_21 |
| 22 | 1168 → 1168 | 2 | amber, dark, enamel, glass, lamp, red, rib, rubber, steel, teal | expedition_02_ward_22 |
| 23 | 408 → 402 | 2 | concrete, dark, lamp, rust, steel, stripe | expedition_02_ward_23 |
