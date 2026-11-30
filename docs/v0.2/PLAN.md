# 0.2 版本计划 · 变更登记册

状态：**只记录，不定稿**。本册是主人提出修改时的登记入口 —— 不是设计主源、不是排期承诺、不是验收结论。

建立日期：2026-09-24。登记口径修订：r2。

工程版本：`project.godot` 仍为 `0.1.0`。**本册不提升工程版本号**，只登记目标落在 0.2 的修改意向；版本发布另按[文档驱动开发规范](../DOCUMENTATION_STANDARD.md) §4 执行。

归属基准：[v0.1 模块索引](../v0.1/MODULE_INDEX.md) 的 **19 个模块 ID** 与 **37 个 FeatureID**。本册不自建第二套编号，也不另立实现状态源。

---

## 0. 不可修改规则（本册的物理约束）

1. 已写入的**条目正文永久冻结**：不改写、不删除、不重排、不合并、不"顺手优化措辞"。
2. 只允许三种追加动作：
   - 在所属**模块槽**内追加新的条目块；
   - 在既有条目块**末尾**追加「追记」行（带日期，不得改动原句）；
   - 在 §3 追加式索引表**末尾**追加一行。
3. 需要推翻旧记录时：**新记一条**，并在新条目的「追记」里写「本条取代 `<旧ID>`」。旧条目一个字都不动。
4. 本册不承载设计细节。条目里出现的判断只作为**意图留档**；正式规则仍写进对应 Owner 的设计文档。

> 说明：本册的"不修改"针对**条目**。§1/§2/§5 是口径区，口径本身需要变更时，按 r2、r3 递增修订号，并在下面追加一条「口径修订记录」。

**口径修订记录**

| 修订 | 日期 | 改了什么 |
|---|---|---|
| r1 | 2026-09-24 | 建立本册：模块归属登记原则、条目格式、19 模块槽位、状态词表 |
| r2 | 2026-09-24 | 补齐两条原先隐含的规则：① 受影响的从属槽只写「对接条」（同 ID + 本模块要配合什么），不复制完整条目块；② §3 索引表**一行 = 一个条目**，不按槽位行数计。首次登记（`0.2-PLAYER-001`、`0.2-PRESENTATION-001`）时发现原口径没写清这两点 |

---

## 1. 记录原则

### R1 归属优先 —— 本册的核心

任何一条修改，**先回答"它归哪个模块"，再写字**。找不到归属的事项不登记为条目，先去 [MODULE_INDEX](../v0.1/MODULE_INDEX.md) 补归属。

- **主责模块（Owner）只能有一个**：谁拥有这项修改的最终写入权/规则定义权，就归谁。
- **受影响模块可以有多个**：它们是"要配合什么"的接收方，不是所有者。

### R2 一事多模块 = 同一 ID 多处登记

跨模块修改**不是一条流水账**，而是在**每一个受影响模块的槽位内各写一条同 ID 的记录**，互相链回同一 ID。

写法分两档（见 r2）：

- **主责槽 = 完整条目块**：§2 的 9 个字段全填。
- **受影响的从属槽 = 对接条**：只写 `条目ID · 标题` + 一行「本模块要配合：…」+ 主责槽指向。**不复制完整条目块**，避免同一条内容在 6 个槽里各长一份、日后改一处漏五处。

这样每个模块在自己的分区里就能看到"我这块要配合什么"，不需要翻别人的清单。**这是本册与普通 TODO 列表的全部区别** —— 按模块归属记录，而不是列单条。

### R3 原话留档

「原始诉求」一栏写**主人原话**（引用块），不转述、不润色、不合并同类项。需要解释时另起一行「登记人注」。

### R4 登记 ≠ 生效

登记不等于批准、不等于已排期、不等于已裁决。条目状态只反映**记录动作**本身，不反映工程信心，也不替代 `MODULE_INDEX` / `FEATURE_RELATIONSHIP_MATRIX` 的实现状态。

### R5 冲突时本册让位

设计冲突 → 以 Owner 设计文档为准；实现状态冲突 → 以 `MODULE_INDEX` 与 `feature_registry.json` 为准；交付事实冲突 → 以 `development/CHANGELOG.md` 为准。本册永远不是终审。

---

## 2. 条目格式（冻结）

**ID 规则**：`0.2-<模块ID>-<三位序号>`，例 `0.2-WORLD-003`。
序号在**模块内**自增，不复用、不复位、不因搁置而回收。

| 字段 | 必填 | 说明 |
|---|---|---|
| 提出日期 | 是 | `YYYY-MM-DD` |
| 原始诉求 | 是 | 主人原话，引用块 |
| 主责模块 | 是 | 19 个模块 ID 之一，唯一 |
| 受影响模块 | 视情况 | 无则填 `—` |
| 关联 FeatureID | 是 | 取 [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §2；不明确填 `待定` |
| 变更类型 | 是 | 新增玩法 / 规则修改 / 数值 / 接口契约 / 资产 / 表现 / 文档 |
| 影响面 | 视情况 | 数据链、存档 schema、验收场景、禁令冲突（性能预算、无失败状态、跨局档案） |
| 状态 | 是 | 见 §5 状态词表 |
| 追记 | 追加 | `YYYY-MM-DD · 内容`，只增不改 |

**格式样例（非登记条目，仅供排版参考，不属于任何模块槽）**

```text
### 0.2-XXX-001 · <一句话标题>
- 提出日期：YYYY-MM-DD
- 原始诉求：
  > <主人原话，逐字>
- 主责模块：XXX ｜ 受影响：YYY、ZZZ
- 关联 FeatureID：XXX-YYY ｜ 变更类型：规则修改
- 影响面：<数据链 / 存档 schema / 受影响验收场景 / 禁令冲突>
- 状态：待裁决
- 追记：
  - YYYY-MM-DD · <只增不改>
```

---

## 3. 追加式索引

只追加行、不重排、不回填、不按字母或模块排序。**排列顺序 = 登记顺序**，本身就是时间证据。**一行 = 一个条目**：跨多个模块槽登记的条目仍只占一行。

| 条目ID | 主责模块 | 标题 | 提出日期 | 状态 |
|---|---|---|---|---|
| 0.2-PLAYER-001 | PLAYER | 换弹进度条由头顶横向线形改为半圆形 | 2026-09-24 | 待验收 |
| 0.2-PRESENTATION-001 | PRESENTATION | 过门与可交互物体统一为一套「白点 + 圆环进度」交互 UI | 2026-09-24 | 待裁决 |
| 0.2-PRESENTATION-002 | PRESENTATION | 物品与武器 3D 图标取景改为按模型投影自适应 | 2026-09-30 | 已验收 |
| 0.2-ENTRY-001 | ENTRY | 全新存档：loading 后播开场影片并无缝进游戏，不进主页菜单 | 2026-10-14 | 已验收 |

---

## 4. 模块分区登记

分区基准 = [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §1 的 19 个模块 ID。条目在所属槽内按 ID 序号排列；跨模块条目在多个槽内出现，**ID 相同**。

### PLAYER —— 玩家状态、移动、受击、交互仲裁、手电

#### 0.2-PLAYER-001 · 换弹进度条由头顶横向线形改为半圆形

- 提出日期：2026-09-24
- 原始诉求：
  > 换弹的表现，在头顶看不清楚，需要调整成半圆形的。
- 主责模块：PLAYER ｜ 受影响：PRESENTATION、ASSET
- 关联 FeatureID：`PLAYER-STATE`（换弹表现的当前载体）｜ 变更类型：表现
- 影响面：
  - **进度表达要重写，不是换贴图**。现在 `_update_reload_progress_bar()`（`src/player3d/PlayerAvatar3D.gd` L1337）用两行实现：`reload_progress_fill.scale.x = _reload_progress` + `position.x = -RELOAD_FILL_WIDTH * 0.5 * (1.0 - _reload_progress)`（缩放围绕中心，靠平移锁左边缘）。半圆形的填充必须换成**按角度裁切/扇形遮罩**，`scale.x` 这条路走不通。同一个函数里 `reload_progress_root.visible` 也管显隐，一并改。
  - **几何寄居在资产 prefab（⇒ ASSET）**：`ReloadProgress3D/Track` 与 `/Fill` 的 mesh 定义在 `assets/art/characters/player/chr_player_capsule01_3d/chr_player_capsule01_root_top3d_v001.tscn` L351–363 —— `MeshReloadTrack` = QuadMesh `Vector2(1.20, 0.18)`、`MeshReloadFill` = QuadMesh `Vector2(1.06, 0.09)`（青绿 `Color(0.22,0.92,0.76,0.98)` + emission），两个材质都开了 `billboard_keep_scale = true`；运行态版本在 `.../bunny01/production/v021/runtime/chr_bunny01_root_v021.tscn` L108 只 override 了 `position = (0, 1.6727, 0.0364)`。**改半圆 = 改资产** ⇒ 版本升版 + 台账同步。
  - **"看不清楚"有据**：1.20 × 0.18 m 的公告板横条挂在角色原点上方 1.67 m，默认第三人称距离下确实小。**但真实主因是尺寸还是对比度/被自身模型遮挡，未验**——裁决前不要先改数值。
  - **数据源只读，WEAPON 不需要配合**：`WeaponModel3D.reload_progress_changed` → `Player3D._on_weapon_reload_progress_changed`（L1659）→ `PlayerAvatar3D`；半圆的填充速率由该枪 `reload_time` 决定，只读不写，故 WEAPON 不计入受影响模块。
  - **⚠️ 待裁决**：弧角（180° / 240°）、半径、线宽、是否继续 billboard、与精英/Boss 头顶血条及对话气泡的层级避让。**没拍板前不动资产。**
- 登记人注：以上载体、行号、尺寸均为 2026-09-24 实测值，来源是本仓库工作区，不是设计文档口径。
- 状态：待验收
- 追记：
  - 2026-09-24 · 与 `0.2-PRESENTATION-001` **强耦合**：诉求里那句「所有圈的进度条要统一」同时管到本条。两条的视觉语言必须一起定，**建议同批裁决**，否则会做出"半圆换弹 + 另一种圆环交互"两套皮。
  - 2026-10-04 · 主人裁决（原话）：「把搜索的时间条用一个圈的动画来做……帮我把这个 ui 动画替换掉换子弹的那个横着的进度条的 ui 动画，位置往下挪，在角色的下面的位置。」
    ⇒ **推翻了本文原来的「半圆形」口径**，改成**与搜索读条同一个整圈圆环**（弧角 360°，扫描方向 12 点起顺时针，视觉语言与 `InteractionDot3D` 的读条环完全同源）。
  - 2026-10-04 · 载体选了 ASSET 对接条里的 **(b) 代码生成 mesh**：新增 `src/ui/RingProgressGeometry.gd` 作为**绘圆几何的唯一真源**（绕序、分段、起点、首尾淡出），`InteractionDot3D` 的读条环也改为调它 —— 两处各画一份圆正是 PRESENTATION 对接条警告过的分裂。prefab 里那两个 `QuadMesh` 因此不再是几何载体，只留作**颜色真源**（代码读 `get_active_material(0)` 后挂 `material_override`），未删、未升版、未动台账。
  - 2026-10-04 · 位置与朝向：锚点从 `(0, 1.6727, 0.0364)`（头顶）改为 `(0, 0.08, 0)`，并绕 X 转 −90° **平铺地面**。**不能挂 billboard**：本作相机近俯视（高 10.719 m / 后拉 4.038 m ⇒ 视轴离竖直 20.6°），`BILLBOARD_ENABLED` 只绕 Y 轴转会把环压成 0.36 高的椭圆；改绕相机基向量自摆又会把 r=0.42 的环斜插进地板（最低点 −0.03 m），下半圈被地板吃掉。平铺只被透视压扁到 0.936。
  - 2026-10-04 · 数值（设计半径口径 = **角色母版尺寸**，1.5 m 高的角色）：外半径 0.42 m、线宽比 0.2226（照抄读条环的 0.059/0.265）、64 段。父锚点带 BUNNY_LINEAR_SCALE ⇒ mesh 半径按 `世界半径 / 该倍率` 反算；`Player3D` 再给 avatar 乘一档体型倍率（实测 0.8），故**实机世界外半径 = 0.336 m（直径 0.672 m）**，随角色体型一起缩放。
  - 2026-10-04 · 进度不再走 `fill.scale.x`：改为按角度裁切网格（`RingProgressGeometry.build_arc`），与原登记的判断一致。快照键 `reload_fill_scale_x` 退役，换成 `reload_ring_progress` / `reload_ring_segments` / `reload_ring_outer_radius_m` / `reload_ring_anchor_local` / `reload_bar_below_character` / `reload_ring_ground_flat`。
  - 2026-10-04 · 验收：`verify_3d_reload_state_flow` 加了三类几何断言（进度 0 = 零三角面、半程 ≈ 64 面、近满 ≈ 128 面、内外半径与世界半径随角色缩放）后跑绿 `3D_RELOAD_STATE_FLOW_OK`。**顺手修了这条脚本里一处既有陈旧红项**：顶层状态数写死 8，而 `seated`/`climbing` 加入后实际是 10，改成从 `Player3D` 源码数 `register()` 调用数。视觉（尺寸/位置是否好看）仍待主人过目。
  - 2026-10-05 · 主人**否掉「平铺地面」**（原话）：「这个变成脚底了，不是这个意思，是要在角色的下方的、面对镜头的，层级还是在角色上方。」上一版把环绕 X 转 −90° 铺在地上，读起来是「地上画的圈 / 踩在脚底」。改口径为三条：
    - ① **正对镜头**：`PlayerAvatar3D._face_reload_ring_to_camera()` 每帧把环的局部基写成**相机基**（相机基 +Z 指向观察者，环网格正面法线也是 +Z，正好同向）。**不走 `billboard_mode`** —— 着色器 billboard 会归一化模型基向量，把锚点的 `BUNNY_LINEAR_SCALE` 连同 `node.scale` 一起吃掉，环的世界尺寸就错，而 visible / 快照 / AABB 全绿；`InteractionDot3D._apply_placement` 已踩过同一个坑。
    - ② **画在角色之上**：两个材质 `no_depth_test = true`，照 HUD 口径处理。环心在角色下半身，正对镜头时上半圈必然压在腿上，不画在上面就会被腿切掉半圈。代价是环也会盖住后方的一切（含墙）；换弹提示是短时 HUD 信息，此取舍经主人指定。
    - ③ **离地**：锚点 `(0, 0.08, 0)` → `(0, 0.25, 0)`。不是手感值 —— 相机倾角 **25.0°**（位置 = 玩家 +(0, 10.719, 4.038)，注视点 = 玩家 +(0, 0.45, −0.75) ⇒ atan(4.788 / 10.269)），正对镜头的环面在竖直方向铺开 ±r·sin(25°) = ±0.42 × 0.4226 = ±0.1775；环心低于 0.18 时下半圈就插进地板（锚点 0.08 实测最低点 **−0.078 m**），一眼又读回「地上画的圈」。取 0.25 ⇒ 最低点 **+0.073 m**，整个环悬在角色小腿高度。
  - 2026-10-05 · **修正一条上一版的口径错误**：10-04 追记里「视轴离竖直 20.6°」是拿相机高度/后拉直接算的，漏了注视点偏移（抬 0.45、前送 0.75）。实算倾角是 **25.0°**，`sin` 从 0.352 变成 0.423。判决不变，数值口径以此条为准。
  - 2026-10-05 · 快照键：`reload_ring_ground_flat` 退役，换成 `reload_ring_camera_alignment`（环面法线与相机视轴的点积；无相机时 −1）与 `reload_ring_draws_over_character`。
  - 2026-10-05 · 验收：`verify_3d_reload_state_flow` 自己摆一台按 `TowerDescent3D` CAMERA_* 的 `Camera3D`（否则「无相机 ⇒ 保留 prefab 朝向」那条分支压根走不到），新增三条断言 —— 朝向点积 ≥ 0.999、快照值与实测一致、环最低点 > 0（离地）。反证跑过三次：转回平铺 + 开深度测试 ⇒ 朝向与层级两条同时红；锚点退回 0.08 ⇒ 离地一条红。
  - 2026-10-05 · ⚠️ **朝向判据的量级要说清楚**：相机离竖直只有 25°，所以「平铺地面」的对齐度是 cos(25°) ≈ **0.906 而不是 0** —— 两条口径在世界空间里只差 25°。屏幕上的差别主要来自「正圆 vs 竖直压扁 0.906」＋「画在角色之上 vs 被腿遮挡」，不是一次肉眼可辨的大角度翻转。
  - 2026-10-05 · 顺带：`_reset_ring_instance()` 改为先 `duplicate()` 材质再改属性 —— prefab 里 `MatReloadTrack` / `MatReloadFill` 是场景内**共享**的 sub_resource，直接改会漏到同场景的其它实例。

  - 2026-10-08 · 主人第二轮返工（原话）：「现在的位置会直接挡住角色，缩小一点放在红色圈圈的位置。」环被居中摆在角色身上，正对镜头时**把角色整个盖住**。改两条：
    - ① **半径缩小** `RELOAD_RING_OUTER_RADIUS_M` 0.42 → **0.30**（外径 0.84 → 0.60 设计米；实机世界直径 **0.672 → 0.48 m**）。理由是它本来和角色等大（角色连耳宽约 0.90 m），怎么挪都压人。
    - ② **横向让位**：新增 `RELOAD_RING_LATERAL_OFFSET_M := 0.979`，沿**屏幕右**平移。方向 = 相机基 +X —— 相机是玩家的子节点、只在 Y/Z 上偏移，所以这个方向恒等于「玩家的右手边」，与角色当前朝哪无关（转身时环不会绕着角色转）。
  - 2026-10-08 · **让位量是量出来的，不是调的**：主人标注图（980×561）实测 —— 环心 (510.9, 298.8)、环**外半径 16.5 px**；手绘红圈中心 (549.4, 299.9) ⇒ Δx = 38.5 px = **2.33 × 环外半径**，Δy ≈ 0。比值 2.33 与相机远近无关（环半径与横向位移**都落在像平面内**，同一个投影尺度）。**乘标注时那一版的半径 0.42**：0.42 × 2.33 = 0.979。
    - ⚠️ 踩过的坑：**不要**用新半径重乘这个比值。0.30 × 2.33 = 0.699 会把环心拉近角色 0.28 设计米，环反而压回右肩/耳上 —— 实机重渲一次就看到了。主人标的是**环心的落点**，不是「环的左边贴着角色」。
  - 2026-10-08 · **第二次修正相机倾角**：10-04 记 20.6° 是漏了注视点偏移；10-05 改成 25.0° —— **仍然错**，那次拿的是「相机位置相对玩家原点」的距离，不是「相机→注视点」向量。真值：相机在玩家系 (0, 10.269009, 4.787671)、注视点 (0, 0.45, −0.75) ⇒ 相机→焦点 = (0, −9.819009, −5.537671)，**atan(5.537671 / 9.819009) = 29.42°**（sin = 0.4912）。判决不变，离地判据反而更宽裕：半径缩到 0.30 后竖直铺开 ±0.30 × 0.4912 = ±0.1474，锚点 0.25 ⇒ 最低点 +0.103 设计米 ≈ **+8 cm 实机**。
  - 2026-10-08 · 快照键：`reload_ring_anchor_local` 改报**基准锚点常量**（只管高度），新增 `reload_ring_lateral_offset_m`（设计值）与 `reload_ring_lateral_offset_world`（实测 Vector3）。`reload_bar_below_character` 语义收窄为**只看高度带** —— 旧版还要求「水平居中在角色上」，那是 10-05 口径，留着会把这次让位误判成「环跑掉了」。
  - 2026-10-08 · 验收：`verify_3d_reload_state_flow` 新增让位量的**大小**（对不上标定值就红）与**方向**（与相机基 +X 点积 < 0.999 就红）两条，另加一条「环没压在角色身上」的可测代理。反证两次：让位归零 ⇒「压在角色身上（相交 0.24 m）」红；方向翻转 ⇒「没让到屏幕右侧（点积 −1.0000）」红。
  - 2026-10-08 · ⚠️ 「不压角色」这条判据本身返工过一次，值得记：第一版把角色 AABB 投到**单轴**（相机基 +X）取最大值，**误报** —— 换弹那把枪横在角色右上，横向投影天然越线、纵向却离环很远，屏幕上压根没重叠。改成**相机平面 2D**（投到 right / up 两个基向量，算环心到盒子最近距离）并**滤掉 `is_visible_in_tree() == false` 的网格**：bunny01 是叠在旧胶囊化身之上的，旧那套 `Body / Head / Scarf / StateVFX` 网格仍在树里却全被藏起来（实测一次列出 24 个）—— 不滤的话量到的是隐藏装饰环（`LockRing` / `LowHealthRing` / `Scarf` 领圈都是半径 0.5~0.67 m 的对称环），任何贴边的进度环都会被判成「压人」。手持武器（`WeaponSocket` 子树）同样排除：它随换弹动画大幅摆动，算进去这条就变成了「枪的动画有没有跑偏」。
  - 2026-10-08 · 新增**渲染预览探针** `tests/verification/preview_reload_ring.{gd,tscn}`（**不注册进套件**，按 `preview_*` 惯例）：按 `TowerDescent3D` 的真实相机姿态渲染玩家 + 换弹环存 PNG，出两档视角（1.0 = 游戏实机 / 0.30 = 放大细看）。**这台探针是用来终结「看不见画面就盲改」的回路的** —— 前两轮返工都因为改完只能描述、没法验证「看起来对不对」。
  - 2026-10-08 · 主人第三轮返工（原话）：「缩小一点，是现在的 70%」。半径 `RELOAD_RING_OUTER_RADIUS_M` 0.30 → **0.21**（＝ 0.30 × 0.70；设计外径 0.60 → 0.42 米；实机世界直径 0.48 → **0.336 m**）。
    - ⚠️ **只缩小、不挪位**：主人这次只说"缩小"，没说改位置，所以 `RELOAD_RING_LATERAL_OFFSET_M` **保持 0.979**，环心仍落在上一轮标定的红圈落点上。（若改成"按新半径重乘 2.33"，环会被拉回角色身上，违反上一轮的「别挡住角色」。）
    - **线宽是比例不是绝对宽度**：描边宽度 = 半径 × `RELOAD_RING_THICKNESS_RATIO`(0.2226)，所以缩半径时线宽等比变细，环不会变成"粗甜甜圈"—— **改大小只需改半径这一个数**。
    - **离地判据随之自动变宽松**：正对镜头的环在竖直方向铺开 ±r·sin(29.42°)，由 ±0.1474 降到 **±0.1031**；锚点 0.25 不动 ⇒ 最低点由 +0.103 升到 **+0.147 设计米（≈ +12 cm 实机）**。**缩半径不需要动锚点。**
  - 2026-10-08 · **实机像素复核**（`preview_reload_ring` 三档同机位重渲，逐图连通域量环外径与环心，不靠 ROI 猜测）：
    - 细看图（相机拉近 0.30，px/m ≈ 162）：半径 0.42 ⇒ **110.5 px**、0.30 ⇒ **78.5 px**、0.21 ⇒ **54.5 px**；
    - 实机视角（px/m ≈ 49）：半径 0.42 ⇒ **33.0 px**、0.30 ⇒ **23.5 px**、0.21 ⇒ **16.5 px**。
    - 两条结论：① **54.5 ÷ 78.5 = 0.694 ≈ 0.70**，与主人的「70%」逐像素吻合（实机档 16.5 ÷ 23.5 = 0.702）；
      ② 0.30 与 0.21 两档的**环心完全重合**（细看 x = 767.5、实机 x = 678.5；y 一律 405.0 / 403.0）——这是"只缩小、不挪位"的机器证据。
  - 2026-10-08 · 缩小的**副作用**（预期、已跟主人说明）：环心不动而半径变小 ⇒ 近侧边缘离角色更远，间隙由 **11 px 涨到 23 px**（细看档；实机档 3 → 7 px）。若嫌"飘"，把 `RELOAD_RING_LATERAL_OFFSET_M` 从 0.979 减到约 **0.886** 就能把间隙压回上一轮的水平 —— 单点改动，不用重算比值。
  - 2026-10-08 · 验收：`verify_3d_reload_state_flow` 的半径相关断言**全部从快照读数**（`reload_ring_outer_radius_m × runtime_scale_multiplier`），没有硬编码 0.30 —— 所以缩半径**不需要改验收脚本**，跑完我这边全绿，只剩并行会话那条 `single_hand_reload` 契约红项（非本轮改动）。
  - 2026-10-08 · **第五轮：环离开世界空间，搬到 HUD 的武器图标上**（主人原话：「就是我换子弹的那个提示圈，帮我换到图片中的枪械图标的位置来，然后大小跟我红圈一样大。完成后，枪械的图标要放大缩小的弹一下。」）
    - **不是"把 3D 环挪到图标的屏幕位置上"**：`CanvasLayer` 恒在 3D 之上 —— 图标本体是不透明网格，会把摆在它屏幕坐标上的 3D 环**压住**，只有漏在图标外的部分看得见。要"套在图标上"只能画在 HUD 层 ⇒ 新增 `src/ui/HudReloadRing.gd`（`Control` + `_draw()`），由 `Dungeon3D` 建在 `ReferenceCombatHUD` 下。
    - **尺寸取标注图实测，不取手感值**：标注图 1280×720，而 `window/stretch/mode = canvas_items` + `aspect = expand` 在 1280×720 窗口下缩放因子恰为 **1.0** ⇒ 该图里 **canvas px == 屏幕 px**。程序化量主人红笔像素：外径 **75 px**、圈心 **(1066.0, 675.5)**；再由「内容右对齐」（`weapon_row.alignment = ALIGNMENT_END`）反算武器图标控件矩形 = 屏幕 x `1041.6..1092.8`，矩形中心 **(1067.2, 676.4)** —— 与红圈圈心差 **1.2 px**。
    - **位置取结构量而非手绘像素**：环心 = `CurrentWeaponModelIcon3D.get_global_rect().get_center()`，由 `_place_hud_reload_ring()` 每帧现算。若写死 (1066, 675.5)，换分辨率、挪面板、切到更短的弹药文案（内容右对齐 ⇒ 图标会横向漂）都会脱钩。外径走既有 `_hud_size()` × `HUD_UI_SCALE` 口径（常量写 `93.75` 设计 px），与旁边那排 `_hud_size(...)` 同一把尺子 —— 改 `HUD_UI_SCALE` 时不会只剩环不跟着缩。
    - **视觉语言与世界环同源**：线宽比 `THICKNESS_RATIO = 0.2226`（= 交互读条环的 `0.059/0.265` = 世界环的 `RELOAD_RING_THICKNESS_RATIO`）；起点 12 点顺时针（`RingProgressGeometry.START_ANGLE` 是 mesh 空间 +π/2 且角度递减，2D 画布 y 向下 ⇒ 等价取 −π/2 且递增）；首尾**不**淡出（这是"填充量"，淡出会读成"没走完"）。颜色真源仍是 prefab 里 `MatReloadFill` 的 `albedo_color` / `emission`，逐字抄进常量并注明出处，不另调一版绿。
    - **图标弹跳**（主人：「枪械的图标要放大缩小的弹一下」）：做成**纯函数** `Dungeon3D.hud_weapon_icon_pop_scale(t)` —— 三段曲线（起跳 22% 三次缓出 / 回落 40% smoothstep / 收尾 38%），`t=0` 与 `t=1` **精确归 1**、峰值 `1 + 0.30 = 1.30`、回落最低 `1 − 0.30×0.35 = 0.895`（回弹感）。总时长 **0.42 s**，比一次换弹（约 2 s）短一档 —— 它标的是"扣下换弹键"那一下，不是整个装填过程。只在**本轮换弹的第一次** `reload_progress_changed` 触发（不是每帧）。缩放**绕控件中心**（设 `pivot_offset = size × 0.5`）：`Control.scale` 的原点是左上角，不设 pivot 会朝右下角"长"出去、看着像整块 HUD 在抖。做成纯函数而不是内联动画曲线，是为了这条动画能被**逐点断言** —— 否则"弹得对不对"又只能靠人眼，正是前几轮吃过亏的地方。
    - **世界环退役**：`PlayerAvatar3D` 新增 `RELOAD_RING_IN_WORLD := false`；`_setup_reload_ring()` 不再建 mesh、`_update_reload_progress_bar()` 把它按住不许亮。prefab 里的 `ReloadProgress3D/Track|Fill` 节点**不删**（资产层不动、不升版、不动台账），`RELOAD_RING_*` 一族常量（半径 0.21 / 横向让位 0.979 / 锚点 0.25 / 朝向与深度测试）**全部保留** —— 它们是这个开关的另一半，改回 `true` 即恢复。换弹进度本身照旧供 `CharacterMotionLibrary3D` 驱动角色换弹动作，与本环显隐无关。
    - **验收改造**：`verify_3d_reload_state_flow`（core）里世界环的四条几何判据（弧带内外半径 / 环面正对镜头 / 世界半径随角色缩放 / 相机平面里判压人）连同四个助手函数一起下线，**换成反向钉子**：`reload_ring_in_world` 必须为 false、`reload_bar_visible` 在换弹中必须为 false、`Fill` 网格三角面数在**换弹开始**与**半程**两个采样点都必须为 0。理由写在断言旁边：HUD 环一切正常**完全挡不住**"世界环又被打开"（两圈会同时出现在画面上），只有这里能挡。`verify_reference_hud_fate_visual`（visual）新增 HUD 环契约（外径 75.0 ± 0.5 px / 未换弹不显示 / 环心与图标矩形中心偏差 ≤ 1.0 px / 弹跳曲线逐点 / 真跑一次换弹验进度跟随与收尾回正）与截图 `outputs/verification/hud_reload_ring.png`。
    - ⚠️ 自造的坑一：退役后 `Fill.mesh` 是 prefab 里的 `QuadMesh`（**非空**、但 cast 不成 `ArrayMesh`）—— 旧写法 `fill.mesh == null or (fill.mesh as ArrayMesh).get_surface_count() == 0` 会在 null 上调方法，把引擎错误写进日志（`check_verification_log.py` 因此判红）。改成先 `as ArrayMesh` 再判空。
    - ⚠️ 自造的坑二：新增的截图断言与既有 `reference_combat_hud.png` 截出来**逐字节相同、差异 bbox 为空** —— `_capture()` 直接读视口纹理，中间不 `await` 拿到的还是"换弹开始前"那一帧。补 `await RenderingServer.frame_post_draw` 后两张才真正不同。一张看不出环的"证据"比没有证据更糟。
    - ⚠️ 回弹下沿别当缺陷：曲线回落最低是设计好的 **0.895**，断言下界取 **0.85** 而不是 0.9 —— 0.9 会把设计好的回弹直接判红（第一次跑就踩了）。
    - 实测复核（`outputs/verification/hud_reload_ring.png` 半程 50%）：环心 y = 676.0 与图标中心一致；填充弧外径 ≈ **77 px**（含抗锯齿与外发光，目标 75）、线宽约 8 px；并排对照图 `outputs/hud_reload_ring_before_after_20261008.png`（左 = 主人标注图同一区域，右 = 成品）—— 环正好落在红圈的位置与大小上。
  - 2026-10-09 · **主人返工「太粗了 细一点」** —— 线宽比由 **0.2226 下调 0.13**，发光同批收紧。
    - **0.13 是把主人的红笔当标尺量出来的**，不是手感值。对标注图里那一圈红像素按「到圈心的半径」分桶（该图 canvas px == 屏幕 px），得到
      `r = 34 35 36 37 38 39 40` / `56 120 204 220 164 112 27`（该半径上的红像素数）
      ⇒ **核心亮带 = r 35..39 = 5 px**，按像素加权的平均半径 36.84（红笔圈的中径）。外半径按水平 span 取 37.5 ⇒ **笔宽 ÷ 外半径 = 5 / 37.5 = 0.1333**。取 0.13 ⇒ 本环主干 = 37.5 × 0.13 = **4.875 px**，与红笔亮带逐像素吻合。（改之前 0.2226 ⇒ 8.35 px，`8.35 / 4.875 ≈ 1.71` —— 就是"太粗"。）
    - **"看着粗"有一半出在发光上**，所以同批把 `GLOW_WIDTH_RATIO` 由 `2.6 → 1.8`、`GLOW_COLOR.a` 由 `0.50 → 0.38`：旧参数下发光 = 主干 8.35 × 2.6 = **21.7 px 宽**的半透明绿，主干缩细也救不回来。现在 = 4.875 × 1.8 = **8.8 px**。⭐ 这条**必须由断言钉住**：只钉主干会放过"主干细了、发光还铺 20 px"这种"看着仍然粗"的形态，而那正是这次返工的原始症状 —— 故 `verify_reference_hud_fate_visual` 同时断 `thickness_px ∈ 4.0..5.8`、`glow_width_px ≤ 10.5`、`glow_color.a ≤ 0.45`。
    - ⚠️ 此处**主动放弃**"与世界环线宽同值"这条旧口径：世界环已退役（画面上只剩本环），没有再对齐它的必要；主人新给的"和红笔一样细"优先级更高。世界环那边 `RELOAD_RING_THICKNESS_RATIO` 保持 0.2226 不动（它是开关 `RELOAD_RING_IN_WORLD` 的另一半），两处不再同值是**有意**的，已在两处注释里写明原因，免得日后有人"顺手对齐"。
    - **反向验证 + 渲染复核**：把比例临时改回 0.2226 重建一版截图 ⇒ 该枚验收立即判红（`EXIT=1`），改回 0.13 ⇒ 绿。同一判据量两张截图：**外径 粗 77 → 细 77 px（不变）**、径向视觉厚度 **粗 10 → 细 7 px（70%）**；环心一律 (1092, 676) —— 机器证据表明这次**只变细、没动尺寸与位置**。对照图 `outputs/hud_reload_ring_thickness_20261009.png`（粗 / 细并排）与 `outputs/hud_reload_ring_vs_master_20261009.png`（主人红笔 / 成品并排）。

  - 2026-10-15 · **最新位置/尺寸裁决**（主人原话：「把换弹的UI动画 从右下角武器图标的位置 挪到角色身边的这个位置和大小。」）：绿色标注约 24×25 px，改为角色右下侧的 HUD 投影环。保留 `HudReloadRing` 与真实武器事件，不恢复退役世界环，也不删除原武器图标弹跳。1280×720 基准外径 25 canvas px，环心 = 当前相机的角色脚底投影 + 右 34/下 10 px；统一按 HUD/stretch 缩放，每帧跟随角色/当前相机。旧 75 px/武器图标中心仅保留为历史。`verify_reference_hud_fate_visual` 同步改为新几何、开始立即定位、角色与相机移动/切换、身后隐藏/恢复、真实完成与取消收尾断言；当前运行结果见[开发日志](../v0.1/development/CHANGELOG.md)。

#### 0.2-PRESENTATION-001 · 过门与可交互物体统一为一套「白点 + 圆环进度」交互 UI（对接条）

- 本模块要配合：`PlayerInteractionController3D` 是全 3D 世界**唯一的 `interact` 输入入口**与焦点事实源（`get_focus_snapshot()` L43、candidate 协议 L65）。统一 UI 要能回答"这里有没有东西可交互""交互进行到几成"，前提是本模块在 **candidate / 焦点快照里补字段**——现在只回 `provider / interaction_id / prompt / priority / distance_m`，**没有位置、没有时长、没有进度**，UI 拿不到这些东西。
- 主责槽：§4 PRESENTATION 分区

### WEAPON —— 武器内容、实例、装配树、命中与反馈

_暂无登记。_

### INVENTORY —— 背包、保险、快捷物品、扩容、换装事务

_暂无登记。_

> 上方「暂无登记」是本槽登记时点的原状态，按 R1 第 1 条原样保留；以下为**后追加**的对接条。

#### 0.2-PRESENTATION-002 · 物品与武器 3D 图标取景改为按模型投影自适应（对接条）

- 本模块要配合：**背包 / 装备 / 保险 / 配件格是 `ItemModelIcon3D` 的主要挂载点，格子几何直接决定取景结果**。
  - 取景改自适应后，图标的视口分辨率**跟随格子长宽比**。`verify_3d_inventory_weapon_flow` 里有两条与本模块强耦合的判据：背包格 `viewport_size == (96, 96)`、`camera_size ≤ 1.9`（可读性下限）。前者成立的前提是**背包格保持正方形**（`InventoryUI.SLOT_SIZE 78` − 上下左右各 4px inset = 70×70）；`BaseVendingMenu` 的 96×96、`BaseStorageSlot` 的 76×72、`WardrobeMenu3D` 的 118×124 同理。
  - 因此：**若要给这些格子改宽高比，必须同时复跑 `verify_3d_inventory_weapon_flow` 与 `verify_item_model_icon_framing_visual`**，不能只看外观。正方形的格子不需要任何改动。
  - 本模块**不需要**改代码：挂载点只删掉了写死的取景倍率（`Dungeon3D` 的 `0.34` / `0.68` 属 PRESENTATION 侧），背包侧原本就没有传倍率。
- 主责槽：§4 PRESENTATION 分区

### FATE —— 命运塔罗、牌组、三作用域

_暂无登记。_

### WORLD —— 楼层计划、房间图、区块归属、关卡入口、门与区段

#### 0.2-PRESENTATION-001 · 过门与可交互物体统一为一套「白点 + 圆环进度」交互 UI（对接条）

- 本模块要配合：**「过门」这一半归本模块**。`RoomDoor3D._refresh_prompt()` 目前用一块 `Label3D` 表达 4 种态（覆盖 / `通道开启中…` / `通道关闭中…` / `[E] 关闭通道` / `通道已开启`），统一 UI 上线时必须**逐态给出等价表达**，不能退化成"能开/不能开"两态；门的 `_transitioning → motion_finished`（L140）本身就是**有时长的过程**，是"圆环进度"最自然的第一个落点（对应 `0.2-PRESENTATION-001` 的方案甲）。另需处理 `DungeonEntrance3D`（`[E] 进入 %s`）、`RoomFurniture3D`（`[E] 搜索`）、`RoomLightSwitch3D`、`ExtractionBeacon3D`、`ServiceStation3D` 的 `Label3D` 退役与 candidate 字段补齐。
- 主责槽：§4 PRESENTATION 分区

### ENEMY —— 普通怪 AI、感知、导航、光照

_暂无登记。_

### ELITE —— 唯一精英名册、预约、跨局成长

_暂无登记。_

### BOSS —— Boss 阶段、下行权限

_暂无登记。_

### BASE —— 基地设施、商店、工坊、能源设施侧

#### 0.2-PRESENTATION-001 · 过门与可交互物体统一为一套「白点 + 圆环进度」交互 UI（对接条）

- 本模块要配合：`BaseFacility3D` 自带 `$PromptLabel`（L40）且文案分三档（`[E] 使用 %s` / `[E] %s %s` 动词态 / 不可用时显示 `availability_reason`），统一 UI **必须保留"设施不可用 + 原因"这一态**，否则玩家在设施前看不到为什么不能用。另注意 `BaseFacility3D.get_interaction_candidate()`（L201）与 `DungeonEntrance3D`（L52）都在候选里回填 `prompt_label.text`——退役 Label3D 时**不能只删节点**，要同步这条回填链，否则 candidate 里 `prompt` 变空串、统一 UI 拿到空文案。
- 主责槽：§4 PRESENTATION 分区

### SAVE —— 总档封套、行动快照、结算、复活、迁移

_暂无登记。_

### NARRATIVE —— 剧情触发、时间轴、跨局历史

_暂无登记。_

### TIME —— 权威时间、日夜、能源恢复输入

_暂无登记。_

### POWER —— 基地电力、手电电力、未来基地负载

_暂无登记。_

### ENTRY —— 启动分流、外观、衣柜、脱困

#### 0.2-ENTRY-001 · 全新存档：loading 后播开场影片并无缝进游戏，不进主页菜单

- 提出日期：2026-10-14
- 原始诉求：
  > C:\Users\zhuangmenghong\Downloads 下有个mv的文件，帮我做成游戏开场动画，如果是新存档，游戏loading后，将会播放这个动画，然后无缝衔接开场，就是进入游戏，不用进入主页菜单。 如果有存档的就照旧。更新到设计文档中。
- 主责模块：ENTRY ｜ 受影响：PRESENTATION、ASSET
- 关联 FeatureID：`ENTRY-AVATAR` ｜ 变更类型：新增玩法 + 表现 + 资产
- 影响面：
  - **入口覆盖层从单选变二选一**。`TowerDescent3D._install_main_entry_screen()` 原先把 `MainEntryScreen3D` 写死在 `_main_entry_screen` 槽位上；现在该槽位承载**互斥二者之一** —— 已有存档 → `MainEntryScreen3D`（主页菜单，照旧）、全新存档 → 新增 `OpeningMovieScreen3D`（开场影片）。塔楼只按 `prepare_gameplay_hud() / is_camera_override_active() / transition_finished` 三个契约调用，不按具体类型分支。`_main_entry_screen` 变量名与声明类型（`CanvasLayer`）**刻意不动** —— `tests/verification/verify_expedition_resume_entry.gd` 与 `verify_opening_script_runtime.gd` 直接 `get("_main_entry_screen")` 并 cast 成 `MainEntryScreen3D`，改名或改类型会连带弄红两个既有用例。
  - **判据复用而非新立**：`_should_play_opening_movie()` 直接复用 `_should_open_new_game_in_master_office()`。「播影片」与「98F 办公室开局」必须是同一判据 —— 若另立一套，就会出现「播了影片却落 99F 基地」这种只在真机复现的错位。复用同时白送三道否决：`is_expedition()`（远征无 98F 办公室）、`spawn_target == base_99f`（死亡返城／撤离返航）、`_returning_to_tower03`；再加「已有 runtime 快照」必然否决 ⇒ 与 `REASON_RUNTIME_RESTORE` 入口天然互斥，**续档重进永不重播**（这条是主人「有存档的就照旧」的底线）。
  - **「无缝」的验收口径要写清**：影片层不切场景、不复制角色、不读写存档，与主页同一套写法；播完按 `FADE_IN_BLACK(0.45s) → 交还 → FADE_OUT_BLACK(0.70s)` 两段渐黑收口，全黑时才归还输入与 HUD，结束后 `queue_free()` 自己并发一次 `transition_finished`，塔楼据此才发 `gameplay_started`（开场剧情 `nar_tower_opening_01_wake` 挂那一发）。跳过接受任意键／鼠标点击／手柄键。
  - **ASSET：影片资产入包约 +10.9 MB**。源 `mv.mp4`（854×480 60fps 20.06s，H.264+AAC）→ 运行 `assets/movie/opening_mv.ogv`（Theora+Vorbis，30fps）。`assets/` 不在 `export_presets.cfg` 的 `exclude_filter` 内，会进包；源文件归档 `art_source/movie/opening/`（不入包）。
  - **⚠️ Windows 转码陷阱（已踩，留档）**：Godot 4.x 的 `VideoStreamPlayer` 只吃 `.ogv`。**gyan.dev 构建的 FFmpeg Theora 编码器是坏的**，产出的视频是垃圾 —— ffmpeg 自己解码都报 `error in unpack_block_qpis`，Godot 里表现为整屏彩虹噪点（画面结构尚在、颜色全错）。该症状与 `-q:v` 质量、分辨率是否 16 倍数**均无关**，别往这两个方向排查；换 BtbN 构建即可。
  - **⚠️ headless 铁律**：headless 下 `load()` 一个 `.ogv` 会让**整个 Godot 进程挂死**（不报错、不返回，只能超时杀掉；`ResourceLoader.exists()` 正常）。故影片层在 `test_mode / headless` 下**连 `VideoStreamPlayer` 节点都不创建**，直接自我交接。自动验收只允许验「资源存在／分流判定／headless 自我交接」，**真实播放必须走真实渲染**。
  - **PRESENTATION：loading 页改为真实进度**。`StartupLoadingScreen` 由同步 `change_scene_to_file()` 改为后台 `load_threaded_request(..., true)` 预加载，进度条读真实进度、阶段文案由按时间分段改按进度分段。理由：主场景真实档启动实测 8～12 秒，同步切换会让进度条停在 100% 冻住十几秒再硬跳，而影片正接在这段之后 —— 玩家会误判成「卡死了、动画没了」。预加载失败则退回同步切换，不新增失败态。
  - **存档隔离**：本条目不改任何存档字段。判据读 `tutorial_completed` 与「有无 runtime 快照」，均只读。
- 登记人注：以上判据、行号、时序、体积均为 2026-10-14 实测值，来源是本仓库工作区，不是设计文档口径。正式规则已写入 [主页面与角色换装 §1.2](../v0.1/16_技术施工_主页面与角色换装.md)。
- 状态：已验收
- 追记：
  - 2026-10-14 · 真机渲染实测交接时序：影片 20.06 s，`movie_ended` 起 +0.35 s 保留 → 渐黑 0.45 s 压黑 → 交还 → 淡出 0.70 s ⇒ 全程 **21.81 s** 完成 `transition_finished`，与设计值逐段吻合。
  - 2026-10-14 · 遗留：影片实际观感（节奏、是否需要音量单独可调、跳过提示文案）待主人过目。`StartupLoadingScreen` 的后台预加载在**真实存档**下的收益（原先 8～12 秒冻结是否消除）待真机确认。

### PRESENTATION —— HUD、VFX、音频、音乐、对话 UI

#### 0.2-PRESENTATION-001 · 过门与可交互物体统一为一套「白点 + 圆环进度」交互 UI

- 提出日期：2026-09-24
- 原始诉求：
  > 过门的时候和可交互物体的时候，需要一个统一的ui，可以使用一个白点。然后交互的时候是一个圈的进度条，所有圈的进度条要统一。
- 主责模块：PRESENTATION ｜ 受影响：PLAYER、WORLD、BASE、TRAINING、ASSET
- 关联 FeatureID：`UI-HUD`（统一 UI 本体）、`PLAYER-INTERACT`（焦点事实源）、`WORLD-GATE`（过门）、`WORLD-ENTRY`（进入关卡）、`WORLD-LOOT`（搜索容器）、`BASE-FACILITY`、`TRAINING-RANGE` ｜ 变更类型：表现 + 接口契约
- 影响面：
  - **现状是"各物体各挂一个 Label3D"，文案/位置/字号/颜色全不统一**（实测 2026-09-24）：
    - `DungeonEntrance3D` L18 `$PromptLabel`，`[E] 进入 %s`（L29）｜`BaseFacility3D` L40 `$PromptLabel`，`[E] 使用 %s`（L127）
    - `RoomDoor3D._refresh_prompt()`：**同一块 `Label3D` 有 4 种文案态**（覆盖提示 / `通道开启中…` / `通道关闭中…` / `[E] 关闭通道` / `通道已开启`），且各态 `modulate` 不同（覆盖 `Color(1.0,0.42,0.28)`、运动中 `Color(0.52,0.88,1.0)`）——统一 UI **必须能表达这 4 态**，不能只做一个静态白点
    - `RoomFurniture3D` `[E] 搜索`｜`RoomLightSwitch3D` `[E] 切换中央灯`｜`ExtractionBeacon3D` `[E] 启动撤离`｜`ServiceStation3D` `[E] %s`｜`TrainingRack3D` / `TrainingExit3D` 同构
    - `ThemedNPC3D` 是**代码建**的：`_make_label("PromptLabel", Vector3(0, 2.00, 0), 27, Color(1.0,0.82,0.32))`（L119）⇒ 三套建法并存（场景挂 / 代码建 / 资产 prefab 内）
  - **焦点事实源缺字段（⇒ PLAYER）**：UI 要"贴在物体上的白点"就需要 candidates 的**世界坐标**，要"圆环进度"就需要**时长与当前进度**。`PlayerInteractionController3D` 目前一个都没给。**这是本条的真正技术门槛，不是画图问题。**
  - 🔴 **交互根本没有"时长"概念，必须先裁决**：`request_interaction()` 只认 `is_action_pressed("interact")` 瞬时触发（L22–L40），全仓没有交互读条时长（`charge_time` 是武器蓄力、`hold_seconds` 是气泡停留，都不是交互）。于是"圈的进度条"有两种解释，**代价差很远**：
    - **(甲) 只给本来就耗时的交互用**：如门板运动 `RoomDoor3D._transitioning`→`motion_finished`、撤离、进关卡加载。改动小，不动输入手感。
    - **(乙) 全面改成按住读条**：所有交互统一"按住 E 走圈"。观感和诉求最贴，但**改的是玩法手感 + 输入契约**，且要处理"松开取消/打断"的失败语义。
    - 我倾向 **(甲) 起步**（不动手感、可增量），但这是主人的裁决项，不替他定。
  - 🔴 **性能预算硬约束**：`verify_3d_performance_budget`（world ≤2480，**total 余量仅 11**，见 [08 §8.2](../v0.1/08_技术施工_剧情触发.md)）。统一 UI 必须做成**单例 + 按需显示**，**绝不能给每个 provider 常驻挂 UI 节点**，否则直接挤爆门禁。
  - **退役各物体自带 Label3D（⇒ ASSET）**：`PromptLabel` 大量挂在**资产 prefab**里，退役它们要动 prefab / 升版本 / 同步台账；`ThemedNPC3D` 那种代码建的则只删代码。
  - **皮肤统一走既有工厂**：自绘 UI 必须带 `ui_style_exempt` meta 才豁免 `UIStyleFactory.apply_tactical_tree`（父 `_ready` 晚于子 `_ready`，子自设 StyleBox 会被父级打回）；白点与圆环若走 Control 层，要按这条来。
  - **纯表现，不进存档**：任何情况下不得写入 `BaseData` / 行动快照。
- 登记人注：文案清单、行号、4 态语义、建法差异均为 2026-09-24 本仓实测。
- 状态：待裁决
- 追记：
  - 2026-09-24 · 与 `0.2-PLAYER-001`（换弹半圆）**强耦合**：那条的「所有圈的进度条要统一」落在本条。**建议同批裁决视觉语言**（圆环几何、线宽、颜色、白点尺寸），否则会分裂成两套。
  - 2026-09-24 · 登记人提醒：本条**跨 6 个模块槽**（PRESENTATION 主责 + PLAYER/WORLD/BASE/TRAINING/ASSET 各一条对接条）。裁决后施工时，**接口那半（candidate 补 `world_position` / `duration` / `progress`）应先落 PLAYER，再让各 provider 填字段，最后才表现层换皮**——顺序反了会出现"UI 等字段、provider 等 UI"的对耗。

#### 0.2-PLAYER-001 · 换弹进度条由头顶横向线形改为半圆形（对接条）

- 本模块要配合：诉求末句「**所有圈的进度条要统一**」把本条也纳进本模块的管辖 —— 换弹半圆与交互圆环必须共用同一套视觉规格（线宽、颜色、底轨透明度、完成瞬间的表现）。本模块是这套规格的所有者，**先出规格再让两端各自实现**；`0.2-PRESENTATION-001` 若最终做成圆环组件，优先考虑把半圆也做成同一个组件的参数（弧角 180° vs 360°），而不是写两份绘圆代码。
- 主责槽：§4 PLAYER 分区

#### 0.2-PRESENTATION-002 · 物品与武器 3D 图标取景改为按模型投影自适应

- 提出日期：2026-09-30
- 原始诉求：
  > 图标栏中，物品如果大于图标尺寸，会被切，而且居中位置不对。修改一下。
- 主责模块：PRESENTATION ｜ 受影响：INVENTORY
- 关联 FeatureID：`UI-HUD`（图标本体）、`INVENTORY-SLOTS`（背包/装备/配件格的挂载点）｜ 变更类型：表现
- 影响面：
  - **改的是取景口径，不是调参**。改前 `ItemModelIcon3D` 按模型种类**写死相机米数**（手枪一档、avatar 各部位各一档），调用点再各传一个**取景倍率**（`Dungeon3D` HUD 武器栏 `0.34`、快捷物品栏 `0.68`），模型位移也写死 ⇒ 换更大的枪出框被切、换宽高比不同的图标格看着不居中。这就是业主截图里的两条。
  - 改后：相机尺寸与位移**全部由模型投影算出**（`camera.size = max(span.y, span.x / viewport_aspect) / FIT_FILL_RATIO`；`model.position -= right × center.x + up × center.y`），调用点只删参数、不参与计算；视口分辨率改为**跟随图标格长宽比**（HUD 武器格 51.2×36.8 ⇒ 96×69，此前恒为 96×96，宽格子里左右各空一条，看着像"没居中"）。
  - **`set_camera_size_multiplier()` 的定义域由 `[0.45, 1.5]` 改为 `[1.0, 2.0]`**，语义从"展示距离"变成"只追加余量"。小于 1.0 一律封口 —— 那是"把模型放大到出框"的路径，与「永不切边」冲突。**要整体缩放请改 `FIT_FILL_RATIO`。**
  - **投影量取的坑（本次实测）**：局部外接盒的 8 个角点是凸包顶点，但斜视方向上常常没有几何落在角上 ⇒ 投影包围盒偏胖且**不对称**（霰弹枪偏心 4.53px / 96px，机枪 3.54、发射器 2.92、钥匙 2.24）。改为**真实顶点沿相机轴的支撑区间**后同时修正尺寸与居中。另：投影原点必须是相机的（`point - camera_origin`），漏掉这个常量在 `span` 里会抵消、**在 `center` 里不抵消** ⇒ 整幅偏心而尺寸正常，只看 `fit_ratio` 永远发现不了。
  - 影响验收场景：**新增** `verify_item_model_icon_framing_visual`（注册 `visual`：4 种真实图标格几何 × 12 种物品 = 48 格，几何层查 `fit_ratio ≤ 1.0` 与中心偏差、**渲染层**查已绘像素不贴边/居中/填充）。**可能影响** `verify_3d_inventory_weapon_flow` 的 `viewport_size == (96,96)` 与 `camera_size ≤ 1.9` 两条契约（已复验通过）。
  - 不影响数据链与存档 schema；无禁令冲突（3D 预览分账实测 11 / 20 节点）。
- 状态：已验收
- 追记：
  - 2026-09-30 · 基线 `ITEM_MODEL_ICON_FRAMING_VISUAL_OK`（48 格全绿，`EXIT=0`，修复前偏心最大 4.53px ⇒ 修复后全部 ≤ 2.0px）；回归 `verify_3d_inventory_weapon_flow` / `verify_hud_presenter_3d` / `verify_wardrobe_layout_visual` / `verify_reference_hud_fate_visual` / `verify_base_vending_visual` / `verify_tactical_inventory_minimap_visual` 全绿。见[开发记录](../v0.1/development/CHANGELOG.md)。
  - 2026-09-30 · `verify_3d_performance_budget` 的 HUD 壳两条 + 总节点一条仍红（289/171、300/190、2571/2560）。**已做对照实验**：把 `ItemModelIcon3D.gd` / `Dungeon3D.gd` 临时还原到 HEAD 后数字完全相同 ⇒ 既有欠账，非本条引入。
  - 2026-09-30 · **登记人注（待裁决，不在本条范围内）**：近战三件（巨剑 / 战斧 / 球棒）在图标视角下几乎是一条细线 —— 长边顶满、短边极薄（实测填充 0.854–0.875，按"较长边"口径合格）。这是**模型展示朝向**与侧视取景叠加的结果，不是取景缺陷；要改善需 ASSET 侧给近战件定一个"图标展示姿态"，属另一条。本条只保证「不切边、居中、填满」。

### PERFORMANCE —— 帧预算、流送、长测、画质与后处理

- 2026-11-29 · GRAPHICS-POSTFX · 99F 基地及远征 01 共用图 1 色调，远征 03 使用工程默认。场景可独立声明配方，P 键调色按场景保存。见[主设计](../v0.1/design/时间日夜与画质设计.md#场景与关卡色调graphics-postfx-r3)和[开发记录](../v0.1/development/2026-11-29_scene_color_grading.md)。

### TRAINING —— 独立靶场与武器预览

#### 0.2-PRESENTATION-001 · 过门与可交互物体统一为一套「白点 + 圆环进度」交互 UI（对接条）

- 本模块要配合：`TrainingRack3D`（`[E] %s`）与 `TrainingExit3D`（`[E] 返回3D基地`）是同一套交互候选协议的第二个使用场。靶场是**可以脱离战局独立启动与验收**的功能（模块索引判为可独立），因此它也是**统一 UI 的独立验收入口** —— 在这里验不需要进关卡、不受性能门禁的战局预算干扰，建议作为首选落地与回归场地。
- 主责槽：§4 PRESENTATION 分区

### ASSET —— 模型、组件、导入、台账与放置

#### 0.2-PLAYER-001 · 换弹进度条由头顶横向线形改为半圆形（对接条）

- 本模块要配合：半圆几何的**承载方式要先定**——(a) 改 prefab 里的 `MeshReloadTrack` / `MeshReloadFill`，或 (b) 由 `PlayerAvatar3D` 代码生成 mesh。选 (a) 则动的是 `chr_player_capsule01_root_top3d_v001.tscn` 与运行态 `chr_bunny01_root_v021.tscn`，要走**资产版本升版 + 分账本登记**（角色属 `characters` 域，不是场景域）；选 (b) 则 prefab 里那两个 SubResource 与节点成为死代码，要一并清掉。**两条路的资产作业量差一档，建议随视觉裁决一起定。**
- 主责槽：§4 PLAYER 分区

#### 0.2-PRESENTATION-001 · 过门与可交互物体统一为一套「白点 + 圆环进度」交互 UI（对接条）

- 本模块要配合：统一 UI 落地必然**退役各物体自带的 `PromptLabel`**，而它们大量挂在**资产 prefab**（`BaseFacility3D` 的 `$PromptLabel`、`DungeonEntrance3D` 的 `$PromptLabel`、`RoomDoor3D` 的 `_prompt` 等），不是代码建的 ⇒ 属**资产改版**：逐件确认 Label3D 是 `index` 化在 prefab 内还是运行时生成的、升版、同步台账。`ThemedNPC3D` 那种 `_make_label()` 代码建的只需删代码，**别当成同一种活**。
- 主责槽：§4 PRESENTATION 分区

### TOOLING —— 验证套件、脚本、文档门禁

_暂无登记。_

---

## 5. 状态词表

本册状态只记录**主人对这条登记的处置口径**，不替代实现状态。

| 状态 | 含义 |
|---|---|
| 待裁决 | 已登记，规则本身还没定，需要主人决定 |
| 待设计 | 归属明确、意图明确，但 Owner 设计文档还没写 |
| 待施工 | 设计已定，代码 / 内容 / 资产还没动 |
| 施工中 | 正在做 |
| 待验收 | 实现完成，验收未过或未跑 |
| 已验收 | 有基线、日期、结果 |
| 已搁置 | 本期不做，保留记录 |
| 已取代 | 被另一条新条目顶掉，见追记 |

---

## 6. 边界：本册不是什么

- 不是设计主源 → [v0.1/design/](../v0.1/design/README.md) 与各 Owner 主题页。
- 不是实现状态索引 → [MODULE_INDEX](../v0.1/MODULE_INDEX.md)、`feature_registry.json`、[37 项跟踪表](../v0.1/FEATURE_RELATIONSHIP_MATRIX.md)。
- 不是交付日志 → [development/CHANGELOG.md](../v0.1/development/CHANGELOG.md)。
- 不是排期表、不是里程碑、不是发布说明。

---

## 附录 A：v0.1 中已挂「v0.2 / 待裁决 / 待施工」标签的既存项

**这是引用区，不是本册条目。** 列出来只是为了主人登记时能直接挑编号（"登记 A3、A7"），避免每次重新考古。

| 编号 | 事项 | 建议主责模块 | 关联 FeatureID | 来源 | 现状口径 |
|---|---|---|---|---|---|
| A1 | 剧情演出改为时间轴模型（按时刻派发、不等信号） | NARRATIVE | NARRATIVE-TRIGGER | [08](../v0.1/08_技术施工_剧情触发.md) §1、§12 | **v0.2 设计已冻结，实现未建立** |
| A2 | 触发条件必填 + 跨局历史落盘（把 v0.2 明确推迟的两件事做掉） | NARRATIVE（受影响：SAVE） | NARRATIVE-TRIGGER | [方案](../v0.1/design/2026-09-23_剧情触发语义规范与跨局历史_方案.md) §0.2 | 待裁决 |
| A3 | `retry/never` 新语义 + 通用条件引擎 | NARRATIVE | NARRATIVE-TRIGGER | [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §2、[12](../v0.1/12_全游戏完成度清单.md) §8 | 待裁决 |
| A4 | `NarrativeCatalog` 剧本索引与稳定剧本 ID | NARRATIVE | NARRATIVE-TRIGGER | [12](../v0.1/12_全游戏完成度清单.md) §8 | 待建 |
| A5 | 对话 UI 契约 6 处差异收敛（队列、`skippable`、BBCode、带参命令） | PRESENTATION | DIALOGUE-UI | [12](../v0.1/12_全游戏完成度清单.md) §8 | 待收敛 |
| A6 | `Dungeon3D` 身份化击杀事件与精英遭遇上行事件 | WORLD（受影响：ENEMY、ELITE） | WORLD-LOOT、ELITE-ROSTER | [08](../v0.1/08_技术施工_剧情触发.md) §4.4 | 独立任务，是 A1 切片的前置 |
| A7 | 新增 30 张塔罗的独立玩法执行器（48 → 78） | FATE | FATE-RULES | [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §2、[12](../v0.1/12_全游戏完成度清单.md) §4 | 待施工 |
| A8 | 多域存档清单与原子事务（基地/精英/剧情不半套成功） | SAVE | SAVE-PROFILE | [12](../v0.1/12_全游戏完成度清单.md) §9 | P0 未闭环 |
| A9 | 卡/精英/剧情/电梯/区段提交的统一版本迁移 | SAVE | SAVE-RUN | [12](../v0.1/12_全游戏完成度清单.md) §9 | P0 未闭环 |
| A10 | `RevivalPolicy` 复活玩法本体 | SAVE | RUN-REVIVE | [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §2 | 契约已建，玩法未实现 |
| A11 | 工坊成本数据外置 + 工坊详情表现 | BASE | BASE-WORKSHOP | [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §2 | 待做 |
| A12 | 局内商人正式表现 | BASE（受影响：INVENTORY） | RUN-MERCHANT | [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §2 | 逻辑已验，表现未验 |
| A13 | 剩余 11 只唯一精英内容投放 | ELITE | ELITE-ROSTER | [12](../v0.1/12_全游戏完成度清单.md) §6 | 当前 1/12 |
| A14 | 基地灯光与设施负载接统一电网（含真实表现） | POWER | POWER-SYSTEM | [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §2 | 开发中 |
| A15 | PostFX 调参转正范围裁决、保存失败结果与真渲染 | PERFORMANCE | GRAPHICS-POSTFX | [MODULE_INDEX](../v0.1/MODULE_INDEX.md) §2 | 待裁决 |
| A16 | 远征 01 走廊白模与 BOSS 房席位 | WORLD | WORLD-PLAN | [远征 01 设计](../v0.1/design/远征关卡01设计.md) | 设计源只有 7 房、无 Boss 房席位 |

挑中哪条，说一句编号即可。我会按 R1/R2 判定主责与受影响模块、生成 `0.2-<模块>-NNN` 正式条目并写入对应槽位，同时在 §3 追加索引行。
