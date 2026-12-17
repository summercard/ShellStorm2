# UI 与 UX 全局设计及全界面盘点评估

- 关联既有 FeatureID（本次登记）：`UI-HUD`、`WEAPON-COMBAT`、`FATE-RULES`、`VFX-POOL`；沿用领域功能，不新增FeatureID。原文 `UI-SYSTEM` 等分类名称仅为历史界面分组，不作新的机器登记ID。
- 关联资产账本：`assets/registry/ledgers/ShellStorm2_UI账本_v001.xlsx`（单一真源）；本次UI主表r27 `UI-WEAPON-BUILD-BOARD`、r28 `UI-FATE-HOLOGRAM-PRESENTATION`已登记，旧“18项”统计只代表历史盘点。
- 关联专项设计：[对话与战斗信息呈现](对话与战斗信息呈现设计.md)、[装备与棋盘式包裹](装备与棋盘式包裹设计.md)、[基地经济与存档结算](基地经济与存档结算设计.md)、[武器构建链路文本本地化](武器构建链路文本本地化设计.md)
- **关联风格规范（现行生效）**：[UI风格规范_棱镜线框](UI风格规范_棱镜线框.md)（`PRISM-WIREFRAME`）；素材参考：[逃离鸭科夫UI风格对标参考与关键词库](逃离鸭科夫UI风格对标参考与关键词库.md)（第 6 章已废弃）
- 施工对照：[18_技术施工_UI与对话系统](../18_技术施工_UI与对话系统.md)、[16_技术施工_主页面与角色换装](../16_技术施工_主页面与角色换装.md)、[04_技术施工_战斗与局内成长](../04_技术施工_战斗与局内成长.md)、[07_技术施工_基地设施](../07_技术施工_基地设施.md)

---

## 1. 文档定位与架构铁律

本文档承担两项核心职责：
1. **UI/UX 四维深度评估**：从**表现（Presentation）**、**交互（Interaction & UX）**、**美术风格（Art Style）**、**动态效果（Motion & Dynamic Effects）**四个维度，对《弹壳风暴2》（`ShellStorm2`）当前全部 UI 与 UX 实现进行系统性诊断、亮点提炼与风险/缺口定级。
2. **全量 UI 界面主设计清单（Master Inventory）**：将项目中**每一个 UI 界面**（涵盖独立 `.tscn` 场景、脚本自建全屏模态、战局 HUD 组件、动态内嵌弹窗、3D 世界空间 UI、全局过场与调试工具）逐一建档，确立层级（`CanvasLayer` / `z_index`）、入口、尺寸锚点、核心交互与设计契约。原速查表的 48 个条目保留编号，角色天赋页另列，沿用既有功能 ID。

### 1.1 UI 架构三铁律
1. **只读投影与职责分离**：UI 层只读消费领域服务（`Inventory`、`BaseManager`、`GameManager`、`DialogueManager`、`HUDPresenter3D`），通过信号或意图命令回调驱动业务，**禁止在 UI 脚本内私自结算货币、修改掉落池或直接写盘存档**。
2. **3D 同源与程序化优先**：除命运塔罗牌面（`UI-ATLAS-FATE-CARD`）与开场视频（`opening_intro.ogv`）外，全游戏 UI 采用**纯代码 StyleBox + `_draw()` 矢量绘制 + 实时 3D `SubViewport` 模型投影（`ItemModelIcon3D`）**，杜绝 2D 物品贴图与 3D 实物模型货不对板。
3. **跨输入设备与模态锁闭环**：任何阻断型 UI 必须接入统一输入锁（`_sync_player_input_lock()`）与 `UiMenuFocus` 手柄安全焦点仲裁；`ESC` / 手柄 `B` 键严格遵循“取消拖拽 → 关闭最上层子弹窗 → 关闭当前主面板 → 唤起暂停菜单”的单向栈序。

---

## 2. UI/UX 四维全面评估（表现 · 交互 · 美术风格 · 动态效果）

| 评估维度 | 综合评级 | 核心优势（已落地亮点） | 核心短板与体验风险（待收敛项） |
|---|---|---|---|
| **2.1 表现（Presentation）** | **A-** | 3D 实物同源渲染（永不切边）、实景无背板 HUD、1920×1080 等比缩放自适应 | 字体单一、部分内嵌代码弹窗未走统一组件库、基地部分旧设施面板信息密度失衡 |
| **2.2 交互（Interaction & UX）** | **A** | 棋盘拖拽+旋转预检极顺滑、手柄安全焦点防误触、ESC 模态栈严密、键鼠/手柄/触屏三端兼容 | 跨容器一键转移快捷键（Shift/Ctrl+左键）缺失、多语言仅覆盖武器链路、部分弹窗缺手柄聚焦 |
| **2.3 美术风格（Art Style）** | **B+** | “冷峻霓虹战术”与“鸭科夫柔和深蓝仓储”双轨明确、纯代码矢量图标精度高 | **视觉存在“三代同堂”割裂感**（战术切角 vs 鸭科夫圆角 vs 早期原生 StyleBox 弹窗） |
| **2.4 动态效果（Motion & FX）** | **A-** | 塔罗牌 Shader 扫光+错相漂浮+翻牌、光圈噪声过场、双层延迟追赶血条、高帧率程序化剪影 | 部分基地二级菜单（保险库/占卜/恢复）开闭为硬切（无淡入/缩放过渡），缺少列表交错入场动效 |

---

### 2.1 表现维度评估（Presentation）

#### 核心亮点
1. **3D 模型同源实时图标（`ItemModelIcon3D`）—— 行业级工程解法**
   - 摒弃传统手工烘焙 PNG 图标管线，背包、商店、工坊、地面掉落预览全部使用独立 `SubViewport`（`own_world_3d = true`）+ 正交相机实时渲染真实 3D 资产。
   - 通过遍历 `MeshInstance3D` 真实顶点计算相机正交平面支撑区间（Support Interval），配合 `FIT_FILL_RATIO = 0.88` 与视口长宽比动态适配，**在数学上证明了无论枪械多细长、配件多微小，在 1×1、2×1、4×2 任意格子里永远居中、占满 88% 留白且绝不切边**。
   - 静态图标采用 `UPDATE_ONCE`（仅脏标记或尺寸变化时渲染 1 帧），旋转预览采用 `UPDATE_WHEN_VISIBLE`，兼顾高保真表现与极低 GPU 开销。
2. **极简“去背板化”实景 HUD（Bare HUD）**
   - 战局与基地 HUD 经历了多轮视觉减法（`_make_bare_hud_panel()`）：移除了早期厚重的深色半透明底板与四角霓虹括号，文字通过 `outline_size = 5` 的高对比黑色描边直接悬浮于 3D 实景画面之上，极大释放了 12m 挑高室内场景与室外云海的视野通透感。
3. **1920×1080 基准等比缩放架构**
   - `Dungeon3D` 与 `InventoryUI` 实现了基于视口尺寸的 `_hud_scale()`（`clampf(min(w/1920, h/1080), 0.72, 1.35)`），所有字号、边距、槽位尺寸均经过 `_hud_px()` / `_hud_int()` 换算，保证在 720p、1080p、2K/4K 及带鱼屏下布局不崩坏、热区不重叠。

#### 现存短板与优化建议
1. **字体层级与排版韵律单一**：目前全局依赖 Godot 默认回退字体，缺乏专属的数字等宽字体（Tabular Nums，用于倒计时、金币、弹药数跳动防抖）与具有废土机械感的标题字体。
2. **UI 资产账本登记的历史盘点**：下述“18项”与漏项清单是旧盘点，不作为当前总量；本次共享构建板与全息购卡已登记r27/r28，其他项须逐条核验，不能因补两项就宣称全清。原盘点所列的 `BaseVendingMenu`（自动售货机）、`WardrobeMenu3D`（角色衣柜）、`OpeningMovieScreen3D`（开场影片层）、`ExpeditionLoadingScreen`（远征剪影加载页）、`FateSourceSelectionPanel`（命运来源选择）及 `Dungeon3D` 内嵌的 8 个模态弹窗尚未补录进 UI 账本。

---

### 2.2 交互与 UX 维度评估（Interaction & UX）

#### 核心亮点
1. **高完成度的棋盘式空间包裹交互（`InventoryUI` + `GridInventoryBoard`）**
   - **视觉预检闭环**：拖拽物品悬停在 8×N 网格、保险柜（8×2）、快捷栏（4槽）或武器/配件槽时，实时计算碰撞与可装备性，绘制绿框（可放入/可装配）或红框（占格冲突/不可装入），并支持拖拽中按 `R` 键实时旋转物品朝向（横置/纵置）且同步重算阴影锚点。
   - **丢弃与拆分**：装备窗和仓储窗贴合。将物品拖到左装备窗底部独立空白区松手，沿原事务丢弃到地面；可堆叠物品的原拆分操作不变。
2. **手柄安全焦点仲裁（`UiMenuFocus`）**
   - 针对覆盖式菜单（选关、工坊、图鉴、售货机等），`UiMenuFocus.grab_default()` 会递归搜寻可用按钮，并**强制优先聚焦 `CloseButton` / `SkipButton` / `CancelButton`**，避免玩家在用手柄跑图交互时连按 `A` 键在菜单弹出的第一帧误触“购买”、“合成”或“传送出发”。
3. **严密的模态互斥与 ESC 栈序**
   - `Esc` 先取消棋盘拖拽或关闭当前最上层子弹窗；`PauseMenu3D.try_consume_pause_input()` 委托当前场景关闭主面板，无模态可消费时才打开暂停主菜单。塔楼专属弹窗与设施菜单仍由塔楼宿主先处理；角色页与 K 键武器页、大地图互斥，不因键位互换改变其他模态的顺序。
   - `Dungeon3D.try_close_modal_for_pause()` 在对话及命运确认／购买拦截之后，依次检查 `Y` 键角色页、`K` 键武器页、`M` 键全屏大地图。角色页打开或淡出期间，`Esc` 只消费一次关闭意图，不穿透到暂停主菜单；退场结束后才释放角色页自己的暂停占用。
4. **“幽灵穿透”防挡设计**
   - 3D 实景聊天气泡（`SpeechBubble3D`）显式设置 `mouse_filter = IGNORE`，绝不拦截玩家的鼠标瞄准射线与地面物品点击；屏幕外怪物箭头（`OffscreenEnemyIndicator3D`）严格遵循“未激活不报、隔层（|Δy|>4.5m）不报、伏击隐藏不报”的公平性原则。

#### 现存短板与优化建议
1. **缺少键鼠高频快捷操作（QoL 缺口）**：
   - 在 `InventoryUI`（背包 ↔ 保险柜）、`VaultMenu`（背包 ↔ 基地仓库）、`BaseVendingMenu`（售货机 ↔ 背包）中，目前主要依赖拖拽或点击底部按钮，**缺少 `Shift + 左键`（一键在背包与容器/保险柜间快速转移）与 `右键快捷上下文菜单`（装备/使用/拆分/丢弃）**。
2. **部分内嵌弹窗缺失手柄默认聚焦**：
   - `TowerDescent3D._open_elevator_panel()`（电梯选层面板）和 `_show_expedition_exit_warning()`（远征退出确认框）在动态生成按钮后未调用 `grab_focus()` 或 `UiMenuFocus.bind()`，纯手柄玩家打开电梯面板后无法直接用十字键选层。
3. **本地化覆盖率不均衡**：
   - `GameText` 本地化字典目前已完整覆盖 `WeaponAssemblyTreePanel`、`WorkbenchPanel`、`WorkshopMenu`，但 `InventoryUI`、`PauseMenu3D`、`Dungeon3D` 状态提示及基地大部分菜单仍为硬编码中文字符串。

---

### 2.3 美术风格维度评估（Art Style）

#### 视觉体系现状：三轨并行 + 局部遗留
当前项目在代码层面形成了三套明确的视觉语言，以及少量早期过渡样式：

1. **第一轨：废土霓虹战术风（Tactical Neon）—— 主页面、选关、战斗交互、枪械与命运卡**
   - **色彩规范（`UIPalette`）**：5 级深蓝黑底色（`BG_VOID #020509` → `BG_HIGHLIGHT #182C3E`），搭配高饱和度语义霓虹色：主色调霓虹青（`NEON_CYAN #2EE6F5`）、灵魂金（`SOUL_GOLD #FFC738`）、危险红（`DANGER_RED #FF3847`）、命运紫（`FATE_PURPLE #B85CFF`）。
   - **几何特征**：`NeonFrameControl` 提供的 45° 斜切角外框、四角加粗 L 型战术托架、顶部渐变高光带与横向扫描底纹；`EntryNeonButton` 的六角切角流光边框；`CodeHUDGlyph` 纯代码绘制的 9 种双层辉光矢量图标（心电脉冲、弹药、无线电、撤离信标、骷髅、准星等）。
2. **第二轨：柔和深蓝仓储风（Soft Navy Surface）—— ~~背包、装备、仓库与售货机~~ → 2026-10-17 已并入第三轨**
   - **历史色彩规范**：2026-10-15 确立的仓储专用色板：`INVENTORY_PANEL (#212E42, 94% Alpha)`、`INVENTORY_SURFACE (#182233)`、`INVENTORY_SLOT (#131C2B)`、`INVENTORY_OUTLINE (灰白细描边)`、`INVENTORY_ACTION (#388CE8 浅蓝按钮)`、`INVENTORY_SELECTED (#FA9E32 暖橙选中态)`。
   - **历史几何特征**：圆角矩形（`corner_radius = 8~10px`）、柔和阴影、高可读性浅色描边，通过 `set_meta("ui_style_exempt", true)` 显式豁免 `UIStyleFactory.apply_tactical_tree()` 的霓虹切角覆盖。
   - **⚠️ 边界（仍然有效）**：这条轨道承载**带格子尺寸与空间逻辑**的界面（棋盘包裹 / 装备 / 仓库 / 售货机），**功能逻辑不得改变**。
   - **现状（2026-10-17）**：这一轨的**外观层已全部并入第三轨棱镜线框** —— 但走的是"窄口径"路径（规范 §5.10 C）：
     `make_slot_style` / `make_slot_filled_style` / `make_inventory_surface` 三个格子工厂重定向到棱镜（**与旧版一样不设 `content_margin`**），
     再对已建控件补 `prism_reskin_styleboxes`（只换 `panel` 条目、原样继承 `content_margin`）+ `prism_normalize_label_colors`（只改字色与字体）。
     结论：**格子尺寸、行列数、落位一像素未动**，拖拽预检 / 占格判定 / 装备拆分丢弃逻辑一行未改。
     `ui_style_exempt` meta 保留（它挡住的是**旧战术树皮**，不是棱镜窄口径工具 —— 见规范 §5.10 C 的警告框）。
3. **第三轨（2026-10-16 冻结 · 2026-10-17 全站推广）：棱镜线框（`PRISM-WIREFRAME`）—— 全站统一**
   - **规范文档**：[UI风格规范_棱镜线框](UI风格规范_棱镜线框.md)
   - **色彩规范（`UIPalette.PRISM_*`）**：冷蓝压暗 `PRISM_DIM`；极淡底衬 `PRISM_SURFACE`（alpha `0.42`）/ `PRISM_SURFACE_SOLID`；三级白线 `PRISM_LINE / _SOFT / _FAINT`；近白正文 `PRISM_TEXT` + 钢蓝弱标签 `PRISM_LABEL`；语义色 `PRISM_ACCENT`（天蓝）/ `PRISM_EPIC`（史诗紫，**稀有度专用**）/ `PRISM_DANGER`（平红）/ `PRISM_WARN`（琥珀）/ `PRISM_OK`（青绿，仅瞬时态）；`PRISM_HP_RED / _HP_BG`；`PRISM_KEYCAP_BG / _TEXT`；`PRISM_PRIMARY_BG / _HOVER / _PRESS`。
   - **几何特征**：**不画实心卡片** —— 用 `1px` 白线 + **四角括号选框**（L 形折角、边线中段断开）+ 极淡底衬界定区域；**全方角（radius 0~2）、零辉光、零渐变、零投影堆叠**；贯穿细线承担"列表"结构；白方键帽承担快捷键提示；方角勾选框（选中=实心白块+深墨对勾）与细白线滑条（白方把手）。
   - **排印特征**：`ThemeDB.fallback_font` + `FontVariation.spacing_glyph` 宽字距（**零外部字体依赖**）；两级排印 —— 钢蓝小号弱标签（大写 + 宽字距）+ 近白大字号强数值。
   - **动效特征**：`UIFX.pop_in_modal` 刻意**去掉回弹**（`0.14s / TRANS_CUBIC`），因为线框语言是"切"出来的硬边几何；`UIFX.prism_stagger_in` 行错峰入场仅 tween `scale` + `alpha`（不碰 `position`，放进任何 `Container` 都安全），并支持 `accessibility/reduce_motion` 降级。
   - **推广器械（第二批新增，规范 §5.10）**：旧名工厂重定向（`make_panel_bg` / `make_panel_with_border` / `make_button_style` / `make_progress_*` / `make_tactical_panel` / `make_outline_label` 全部产出棱镜外观，**签名与返回结构不变**）；整棵树皮 `apply_prism_tree`；两个窄口径工具 `prism_reskin_styleboxes` / `prism_normalize_label_colors`；色相归一化 `prism_normalize_color`；内容边距继承 `_prism_adopt_content_margins`。
   - **已接管**：**除业主明确划出的 4 项外全站界面**（包裹 / 装备 / 仓库只改样式；远征情报室 3D 全息城不动）。清单见 §4.0。

#### 风格统一性诊断（“三代同堂”问题）
- **已收敛**：上一轮曾短暂存在的"深蓝圆角胶囊风"（`DUCKOV_*` Token、45° 斜纹标题条、`TRANS_BACK` 回弹）已被**整体否决并全部回退**；第二轨"柔和深蓝仓储风"的外观层也已并入棱镜线框（见上文第 2 条）。
- **割裂点已消除（2026-10-17）**：在同一趟 99F 体验流程中，此前会依次看到"深蓝仓储风 → 霓虹青切角战术风 → 早期原生方框"三种语言；现在全部收敛到同一套**白线 + 白字 + 两级排印**。
- **运维要求**：后续新增界面一律按规范 §10.3 的七条标准动作改造；**禁止新增 `apply_tactical_tree` 调用**，也禁止再引入圆角卡片 / 辉光 / 投影 / 回弹（规范 §11 反面清单）。2026-11-16 枪械构建页的局部全息、已占槽流光与短成功反馈按规范 §6.1 用户授权执行；2026-12-08 角色页的切角霓虹与点亮反馈仅按角色成长 r8 用于该页。两者都不外推全站。

---

### 2.4 动态效果维度评估（Motion & Dynamic Effects）

#### 核心亮点
1. **命运塔罗全息构建动效（2026-11-16现行口径）**
   - 枪身全息展开→board下移→三卡翻面；星星经默认否确认和原事务成功后才飞入永久slot；已用连线局部流光、落巢一次短整板脉冲/方块，详见UI-20/UI-23。
   - 逆位卡图案180°，效果文字正向；减少动效仍保留准确的最终槽位和安全焦点。旧大卡独占全屏、70%灰背及 `TRANS_BACK` / 双层辉光横幅描述是历史观察，不作现行目标；不借本页局部许可恢复全站光晕。
2. **电影感场景转场体系（`IrisTransition` + `ExpeditionLoadingScreen`）**
   - **光圈噪声遮罩**：全屏 Shader 驱动圆形光圈收缩/展开（`0.42s`），边缘带有双频正弦噪声扰动（`edge_wobble`），彻底消除了生硬黑屏切场。
   - **程序化剪影读取页**：远征加载页无需外部序列帧贴图，通过 `_draw()` 实时驱动兔子剪影骨骼奔跑、耳朵随步伐滞后摆动、地面碎石视差掠过与呼吸省略号，视觉风格独特且零资源加载阻塞。
3. **高响应战斗微反馈**
   - **双层延迟血条**：玩家生命条（平滑速率 `2.6/s`）与 Boss 血条（平滑速率 `1.9/s`）均配备橙红色残影延迟追赶层，单次扣血超过 5% 触发 `UIFX.shake()` 水平衰减震动。
   - **濒死氛围压迫**：HP < 30% 时，`LowHealthVignette` 驱动边缘暗红脉冲遮罩，同时血条高频闪烁。
   - **换弹与倒计时环**：角色身侧的 `HudReloadRing`（黄弧顺时针充能 + 完成绿闪）与右上角 `EncounterCountdownRing`（最后 10 秒变红 + 每秒脉冲缩放 `1.08x`）。

#### 现存短板与优化建议
1. **基地二级菜单开闭缺乏过渡动效**：`VaultMenu`、`BaseRecoveryMenu`、`MonsterArchiveMenu`、`DivinationMenu` 等在 `open_menu()` 时直接 `visible = true`，缺乏 `UIFX.fade_in()` + 轻微缩放（`0.96 → 1.0`）的 0.15s 弹出动效，显得较为生硬。
2. **数字跳动缺少滚动插值（Number Ticker）**：当玩家在售货机大额买卖、死亡结算扣除物资或拾取大量金币时，货币读数直接瞬变，若加入 0.25s 的数值滚动插值与颜色闪烁，爽感反馈将显著提升。

---

### 2.1 远征室内阅读：高墙、黑幕与南墙镜头

**基准：远征01，2026-11-30 业主确认。** 冻结01的现有场景、机位和资产。贴南墙、贴南门、开门、过门是同一套体验：当前房间可读，隔壁不从墙顶或门楣上方漏出；镜头不因夹取转向、改俯角或跳高。迁移到远征00、03、99，不迁移门的动画、门位、家具、关卡拓扑或战斗逻辑。

| 层 | 规则 | 所有者 |
|---|---|---|
| 实体墙 | 普通墙顶取 `12.0 − 0.1 = 11.9m`；原门、窗、深井与各关美术保留。03保留公馆 `0–2.8m` 门窗护墙，上方以独立实墙补 `11.9 − 2.8 = 9.1m`，不能拉伸门墙或混用01塔楼资产。00继承01房间，99沿用自己的塔楼高墙和深井。 | 房间布局/结构装配器 |
| 黑幕 | 四面黑色竖幕贴当前房间外缘，`外扩 = 墙厚/2 + 0.02m`。原门槽/共享门位置挖口，`开口顶 = 真实门槛 + 2.8m`、每侧留 `0.60m` 视差余量；不能开到高墙顶。幕墙不碰撞、不投影、不吃雾，换房立即切换；Boss用含后墙的深井包络。 | `TowerDescent3D` |
| 南墙镜头 | 正常机位沿既有俯视轴拉远 `2.60m`，换算 Y/Z 后才做避障；最终 X/Z 夹到当前足迹内缩 `0.55m`，只平移不重瞄，门扇开关不改变这个规则。有实体顶棚时保留既有 `顶盖底 − 0.28m` 的独立限高。南墙自动抬镜随远征设定默认关闭；P 面板临时调试和剧情机位不改归属。 | `TowerDescent3D` / 会话画质设置 |

运行时按场景能力启用，未声明关卡走原分支。资产缺位仍沿原房间回退，不让黑幕代替实体碰撞；房间或足迹未就绪不夹镜。验收必须覆盖普通实南墙、南门开关、换房幕墙、真实碰撞/开口、镜头角度及角色留在画面，另复跑01基准。技术入口见[玩家与操作 §6.3](../03_技术施工_玩家与操作.md#63-远征门墙的镜头边界2026-11-30)与[墙体路由](远征墙高与场景资产路由规范.md)。

## 3. 全局 UI 层级架构（CanvasLayer & Z-Index 总表）

为杜绝全屏遮罩互相穿插、弹窗被 HUD 压住或焦点穿透，全项目 UI 严格运行在以下 **9 级 `CanvasLayer` + `Dungeon3D/$HUD` 内部 12 级 `z_index`** 坐标系中：

### 3.1 全局 `CanvasLayer` 栈序（由底向上）

| CanvasLayer (`layer`) | 挂载位置 / 作用域 | 界面 / 节点名称 | 职责说明 |
|---|---|---|---|
| **Layer 1** (默认) | `Dungeon3D/$HUD` | 战局/塔楼/基地主 HUD 容器 | 承载所有常驻战斗 HUD、背包、工作台、局内弹窗（内部通过 `z_index` 细分，见 3.2） |
| **Layer 60** | `TrainingGround3D` | `TrainingFateBenchPanel` | 独立训练场右侧常驻命运卡与武器构建台 |
| **Layer 90** | `Dungeon3D` / 全局后处理 | `PostfxOverlay` | 全屏胶片颗粒（Grain）与暗部紫青偏移 Shader（`mouse_filter = IGNORE`） |
| **Layer 100** | Autoload (`DialogueUI`) | `DialogueUI` | 底栏叙事对话系统（立绘 + 名字牌 + 打字机正文 + 跳过按钮） |
| **Layer 100** | `TowerDescent3D` (99F 基地) | `RogueMapSelectMenu` / `VaultMenu` / `BaseVendingMenu` / `WorkshopMenu` / `BaseRecoveryMenu` / `MonsterArchiveMenu` / `FateCardCollectionMenu` / `DivinationMenu` / `BaseMenu` | 99F 基地交互设施打开的独立 CanvasLayer 模态菜单 |
| **Layer 110** | `TowerDescent3D` | `MainEntryScreen3D` / `OpeningMovieScreen3D` | 游戏主页面覆盖层 / 新档开场 OGV 视频层（二者互斥，压住底层 HUD 与基地菜单） |
| **Layer 120** | `TowerDescent3D` (99F 基地) | `WardrobeMenu3D` | 角色衣柜换装界面（3D 实景镜头推近 + 右侧部位抽屉卡片） |
| **Layer 128** | Autoload (`MobileInput`) | `MobileInput` | 移动端虚拟双摇杆与动作按钮层 |
| **Layer 128** | `Main.tscn` / 启动期 | `StartupLoadingScreen` | 游戏冷启动分阶段进度条加载页 |
| **Layer 220** | `IrisTransition` 动态挂载 | `ExpeditionLoadingScreen` | 远征/跨场景黑白剪影奔跑读取页 |
| **Layer 240** | Autoload (`IrisTransition`) | `IrisTransition` | 全局最高优先级光圈开合过场遮罩（压住包括 Loading 页在内的所有 UI） |

### 3.2 `Dungeon3D/$HUD` 内部 `z_index` 栈序（由底向上）

| `z_index` | 节点名称 | 界面类型 | 备注 |
|---|---|---|---|
| **0** (默认) | `HudReloadRing` / `InteractionPromptPanel` / `ExtractionProgressPanel` / `RunOutcomePanel` / `TowerElevatorOverlay` | 常驻反馈与基础面板 | 随状态显隐 |
| **100** | `ReferenceCombatHUD` (`HUDPresenter3D`) | 主战斗 HUD | 生命、弹药、武器卡、快捷栏、状态条、世界时间、基地金币读数（`TowerBaseCurrencyHUD`） |
| **105** | `DungeonMinimap3D` | 局部小地图（右上常驻，无背板，382×265 设计 px） | 逻辑常驻，供 M 键大地图复制已探索房间状态 |
| **110** | `OffscreenEnemyIndicator3D` | 屏外怪物红箭头环 | 仅在激活态同层 50m 内敌人在屏幕外时绘制 |
| **120** | `EncounterCountdownRing` | 遭遇事件倒计时圆环 | 右上角，平时隐藏，触发限时事件时显隐 |
| **210** | `BossHUD3D` | 首领顶栏双层血条 | Boss 激活出场完成后显隐 |
| **220** | `LowHealthVignette` | 濒死全屏红边脉冲遮罩 | HP < 30% 时激活（`mouse_filter = IGNORE`） |
| **350** | `InventoryUI` | 棋盘式包裹与装备主界面 | 按 `I` / `Tab` / `B` 切换 |
| **420** | `WeaponPresentationPage3D` / `CharacterTalentPanel` | K 键武器表现与构建树页／Y 键角色天赋页 | 同层、互斥；角色页沿用 `Dungeon3D/$HUD` 挂载，不新增 `CanvasLayer` |
| **850** | `ExploredFloorMapOverlay` | M 键全屏已探索战术大地图 | 含 84% 暗化遮罩与 `940×600` 矢量房间拓扑图 |
| **900** | `DoorFateOverlay3D`（历史节点名保留） | 命运pickup主动交互的三候选购卡全息层 | 不由开门/开箱自动弹出；三卡上、共享board下，星星确认默认否 |
| **930** | `InitialLoopRetreatWarning` / `ExpeditionExitWarning` | 98F 撤退确认 / 远征退出确认框 | 破坏性结算操作的二次确认模态框 |
| **950** | `DeathConfirmationDialog` | 玩家阵亡结算确认弹窗 | 死亡动画播完后弹出，确认后返回 99F 基地 |
| **960** | `SegmentAirlockWarning` | 跨区段隔离间锁定确认框 | 向下进入新五层区段前的不可逆警告 |
| **2100** | `PerformanceOverlay` / `FlashlightColorTweaker` | 性能监控面板（`0`键）/ 灯光后处理调参台（`P`键） | 开发者工具最高层，不被任何游戏内遮罩挡住 |

---

## 4. 全项目 UI 界面完整设计清单

以下按**八大功能域**将《弹壳风暴2》中所有已实现的 UI 界面与世界空间 UI 组件全部列入本设计文档。

### 4.0 风格批次状态（2026-10-17 更新）

第三轨「棱镜线框」已**全站推广**；规范见 [UI风格规范_棱镜线框](UI风格规范_棱镜线框.md)。

| 批次 | 界面条目 | 状态 |
|---|---|---|
| **棱镜线框 · 第一批（定标样板）** | `UI-06` 主战斗 HUD、`UI-07` 塔楼/远征引导 HUD、`UI-08` 权威世界时间 HUD、`UI-28` 98F 新手环路撤退确认、`UI-29` 跨区段隔离间确认、`UI-30` 远征中途退出确认、`UI-31` 玩家阵亡结算确认、`UI-32` 暂停与系统设置主菜单（含画面设置子页 / 操作设置子页 / 复位存档二次确认） | ✅ 已完成并实机截图归档 |
| **棱镜线框 · 第二批（全站推广）** | `UI-01` 启动加载页、`UI-02` 远征读取页、`UI-04` 3D 实景主页面菜单（含两个按钮）、`UI-05` 开场影片层、`UI-12` Boss 血条、`UI-15` 交互提示、`UI-16` 撤离读条、`UI-17` 战局结算板、`UI-18` 棋盘式包裹与装备主界面、`UI-19` 3D 物品缩略图控件、`UI-20` 武器表现与构建树、`UI-21` 局内武器工作台、`UI-22` 局内流浪拾荒商、`UI-23` 门后命运塔罗三选一、`UI-24` 命运卡赋能目标选择框、`UI-25` 命运卡生效横幅、`UI-26` 战术大地图、`UI-27` 电梯选层面板、`UI-34` 基地衣柜、`UI-35` 保险库、`UI-36` 售货机、`UI-37` 枪械工坊、`UI-38` 状态恢复终端、`UI-39` 怪物图鉴、`UI-40` 命运牌组图鉴、`UI-41` 塔罗占卜屋、`UI-42` 叙事对话框、`DEV-02` 性能监控器 | ✅ 已完成（做法规格 §5.10：口径收口到工厂 + 三档窄口径工具） |
| **业主明确划出 · 不改动** | `UI-33` 出发选关与 3D 全息沙盘（`RogueMapSelectMenu` / `HologramCity3D`，远征情报室）。**实测该脚本除 `env.background_color` 外无任何 2D UI 样式，天然满足**。包裹 / 装备 / 仓库（`UI-18` / `UI-35` / `UI-36`）保留棋盘列数、拖放、保险、交易和输入契约；本轮只调整装备页排版、显示层级与模态收放，不改领域逻辑 | ⛔ 见规范 §10.1 |
| **无需改造** | `UI-03` 全局光圈过场（纯遮罩，无 UI 元素） | — |

> **下文各条目中的"布局与视觉"描述记录了改造前的原始实现**，作为界面职责与节点契约的权威说明；
> 凡上表标记为"已改版"的条目，其**视觉层**以 [UI风格规范_棱镜线框](UI风格规范_棱镜线框.md) 为准，
> 节点路径、`signal`、`z_index` 与交互契约**均未变更**。

---

### 4.1 域一：启动流、主页面与全局过场（5 项）

#### UI-01 启动加载页（`StartupLoadingScreen`）
- **场景与脚本**：`scenes/StartupLoadingScreen.tscn` + `scenes/StartupLoadingScreen.gd`
- **账本 ID**：*待补录（建议 `UI-SCREEN-STARTUP-LOADING`）*
- **层级**：`CanvasLayer (layer = 128)`
- **触发与生命周期**：`Main.gd` 冷启动进入游戏时率先挂载，按 `STAGE_WEIGHTS` 分阶段预热着色器与主场景，100% 后自动卸载。
- **布局与视觉**（2026-10-17 主人改版：**色块构成背景 + 名字撑满画幅 + 斜进度条**）：
  - 底色 `#06080B` 只作最底一层，上面压**色块构成背景**（见下条）。画面上没有任何线框、卡片或图形装饰 —— 除背景色块、名字、进度条外无其他内容。
  - 基调沿用主面板棱镜线框语言：近白字、深墨底、方角、零渐变、零卡片；在此之上叠**赛博色散**与**朋克律动**（仅本屏，不进 HUD 体系）。
  - **色块构成背景（黑底 + 多方向碎切 + 逐帧变比例）**：主色四件套 **玫红 `#FF2D7E` / 绿 `#02E676` / 蓝 `#1D6AFF` / 黑 `#06080B`**，**黑是主角**。
    - 十块鲜艳形状 + 两块撞色形状组成形状池（`PIECE_POOL`），角度全部离开名字的 -13°：72° 陡竖切 / -32° 缓横 / -62° 陡对角 / +38° 反斜 / -48° 三角 / -20° 小块 / +15° 扁条 / -55° 尖条 / +80° 小方 / -38° 斜块；撞色是 -17° 长条 + 72° 陡块。**方向互相打断构成紊乱** —— 上一版切线随名字角度会被读成「速度线」（冲刺感），不是要的东西。
    - **八帧，每帧比例不同**（`FRAME_SPECS`，单帧 `FLASH_SECONDS = 0.15 s`，落在业主指定的 0.1–0.2 s 区间，八帧一轮 1.2 s）。实测鲜艳占比与黑占比：
      `f0 25.05/70.00` · `f1 8.33/87.85` · `f2 15.37/83.49` · `f3 6.66/88.38` · `f4 19.44/76.74` · `f5 12.58/83.61` · `f6 11.79/87.07` · `f7 0.00/98.86`。
      **f1 与 f3 低于 10%，f7 是黑场** —— 业主明确要求"部分画面的比例可以鲜艳色彩降到 10% 以下"。**黑每帧都在 70% 以上**，这是"主要颜色还是黑色"的可核对定义。
    - 八帧靠 `FRAME_FLIPS` 镜像换落点，不手写八套顶点：镜像不改变任何碎片面积，配额逐帧恒定；但落点全变，观感是"每次切法都不同"。
    - 面积由 `measure_area_share()` 用鞋带公式逐帧自检，探针每次运行打印 `AREA f0..f7`；改任一顶点或索引都必须重跑核对。
    - **闪切与律动已解耦**：字仍按 138 BPM（每拍 0.435 s）抖动，背景按 0.15 s 换帧。两者是两套节奏叠加 —— 138 BPM 一拍就是 0.435 s，物理上不可能既锁拍又做到 0.1–0.2 s。
  - **名字**「弹壳风暴2」：设计基准 **260 px**、字距 8、weight 800，整串绕自身中心旋转 `-13°`（右端抬高），用 `draw_set_transform` 做绘制级旋转 —— **不是节点 `rotation`**，节点旋转会把子控件排版盒一起带走、破坏与进度条的对齐。
  - **撑满画幅**：260 px 时旋转后的视觉包围盒约 `1302×608`，横向超出 1280 画幅约 22 px —— 左右各切掉约 11 px 笔画边角，**刻意允许出画**。再往上（≈290 px）会真切掉字形、开始牺牲可读性，故 260 是"压满但认得出来"的分寸。
  - **近黑描边（背景多色后的可读性刚需）**：白主体下方先刷 8 方向的 5 px 近黑描边（`#030406`）。没有这层，白字压在亮绿 `#02E676` 上会直接糊掉 —— 这不是装饰，是背景改多色带来的硬约束。
  - **赛博色散**：名字按粉（`#FF3D9D`）左上 / 青（`#22E6FF`）右下三遍叠绘，白主体压中间；偏移 3.6 px（设计基准），色层 alpha 0.88。进度条填充用同法但偏移减半 —— 细长条用满偏移会缝成三条平行线、读不出进度。
  - **朋克律动（字抖，条不抖）**：名字叠三层互不约频率的抖动 —— ① 常驻微颤（0.5 px / 0.10°，73/113/97/149 Hz 正弦）；② 节拍冲击（2.4 px / 0.45°，拍内按 `pow(1-phase, 2.8)` 衰减）；③ 强拍重音（每小节第一拍，额外横向 4.2 px / 0.75°）。入场另有 0.30 s 的 1.09 → 1.0 缩放冲击。色散随节拍由 3.6 px 扩到最高 8.1 px，强拍时左右方向翻转。**抖动方向必须每拍重掷、拍内保持不变**（用确定性哈希而非每帧随机，否则字会变成噪点闪烁而不是"在震"）；**进度条走干净坐标系，不吃抖动** —— 功能件跟着鼓点跳会让读数发飘。
  - **进度条**：**跟名字同角度斜置**（同一旋转坐标系内绘制），宽度取**字块宽度的 34%**、锚字块下中，高 8 px、距字块底沿 36 px。空槽为**不透明近黑衬底（88%）+ 2 px 白描边（72%）** —— 原来是"10% 半透明白底"，那是给纯黑背景设计的，在亮色块上会直接消失。填充为白实心 + 进度头亮块。**无百分比读数**。
  - 原「SHELLSTORM 2 · OPERATION SYSTEM」眉标、「正在准备你的行动」副标题、阶段文案（`STEP_TEXTS`）与「请稍候」提示已全部移除；仅"启动失败"文案保留，且 `visible = false` 兜底，正常路径不占版面。
  - 全部几何按 `DESIGN_SIZE = 1280×720` 用**统一缩放系数**等比缩放（取各轴比值较小者）—— 旋转图形若按 x/y 分轴缩放会把角度拉歪，等比是保住 -13° 的唯一办法。
- **引擎级前置画面（`boot_splash`）**：`project.godot` 的 `boot_splash/image` 指向 `scenes/StartupLoadingSplash.png`，**在 UI-01 之前**由引擎绘制，早于任何脚本。2026-10-17 同步改为**只有一条空进度槽**（1920×1080，近黑底 `#06080B`，槽宽 34%、内底 12% 白 + 42% 白描边）；原眉标/标题/副标题/阶段文案/请稍候全部删除。`boot_splash/bg_color` 同步改为与图同一底色，避免窗口边缘露出色差带；`.png.import` 的 `process/size_limit` 由 1024 改为 0，否则 1920 宽贴图会被压成 1024（旧图正是 1024×576）。
- **核心交互**：纯展示阻断层，无玩家输入。

#### UI-02 远征/场景切换黑白剪影读取页（`ExpeditionLoadingScreen`）
- **场景与脚本**：`scenes/ExpeditionLoadingScreen.tscn` + `scenes/ExpeditionLoadingScreen.gd`
- **账本 ID**：*待补录（建议 `UI-SCREEN-EXPEDITION-LOADING`）*
- **层级**：`CanvasLayer (layer = 220)`（由 `IrisTransition` 托管）
- **触发与生命周期**：从 99F 基地进入远征关卡或跨大场景异步构建期间显示；遵循 `MIN_HOLD_SEC = 0.65s` 最短展示时间，防止闪屏。
- **布局与视觉**：全屏纯黑背景（`#000000`），右下角锚定 `360×132` 绘制区：左侧为纯代码 `_draw()` 驱动的白色剪影兔子奔跑动画（含双耳相位滞后摆动与地面视差碎石），右侧为 `LOADING...` 呼吸字样与當前装配阶段副标题（如“正在装配地图…”）。
- **逐关灯色（2026-11-13）**：兔子身后两枚纯色交错圆按目的地取色 —— 远征01 灰蓝、02 淡黄、03 玫红；基地/塔楼往返与测试99 沿用以金色为兜底。色值由 `ExpeditionLoadingScreen.light_color_for_level()` 单点持有，推导式见该文件 `CIRCLE_COLOR_LEVEL_*` 注释（先定单灯成品色再反解加色量）。

#### UI-03 全局光圈过场遮罩（`IrisTransition`）
- **场景与脚本**：Autoload 单例 `src/ui/IrisTransition.gd`
- **账本 ID**：*待补录（建议 `UI-OVERLAY-IRIS-TRANSITION`）*
- **层级**：`CanvasLayer (layer = 240)`（全游戏最高层）
- **视觉与动效**：全屏 `ColorRect` 挂载圆孔噪声 Shader。转场时以屏幕中心（或指定 UV）做半径 `1.25 → 0.0` 收缩闭幕（`0.42s`）与 `0.0 → 1.25` 展开开幕（`0.46s`），孔洞边缘带双频正弦波浪扰动（`edge_wobble = 0.018`）。

#### UI-04 3D 实景主页面覆盖层（`MainEntryScreen3D`）
- **场景与脚本**：`scenes/MainEntryScreen3D.tscn` + `src/ui/main_entry/MainEntryScreen3D.gd`（子组件：`EntryBrand.gd`、`EntryNeonButton.gd`）
- **账本 ID**：`UI-SCREEN-MAIN-MENU`
- **层级**：`CanvasLayer (layer = 110)`
- **触发与生命周期**：进程首次启动且非新档开场影片时挂载于 `TowerDescent3D` 之上；复用 100F 天台真实 3D 场景与角色，将相机拉至专用展示机位（`FOV 38°`）。
- **布局与视觉**：
  - **左侧渐变暗化带**：左浓右透 Shader 遮罩，保证左侧菜单可读且右侧 3D 角色与天台云海完全通透。
  - **左上品牌区（`EntryBrand`）**：纯代码绘制斜切几何字“弹壳风暴” + 霓虹粉发光字“2” + 副标题 `SHELL STORM // PROTOCOL REBORN`。
  - **左中主菜单列**：4 枚 `EntryNeonButton`（`继续游戏`、`新游戏`、`设置`、`退出`），带六角切角、悬停流光扫描、右侧角标（`RESUME` / `RESET` / `CONFIG` / `QUIT`）。
  - **新档二次确认卡（`ConfirmCard`）**：点击“新游戏”时在菜单右侧滑出红色警告面板（提示清空长期档与基地进度），含“确认覆盖”与“取消”。
- **核心交互**：支持鼠标悬停流光与手柄上下导航；点击“继续游戏”平滑归还镜头与 HUD 控制权；点击“设置”原地唤起 `PauseMenu3D` 设置视图。

#### UI-05 新游戏开场影片层（`OpeningMovieScreen3D`）
- **场景与脚本**：`scenes/OpeningMovieScreen3D.tscn` + `src/ui/main_entry/OpeningMovieScreen3D.gd`
- **账本 ID**：*待补录（建议 `UI-SCREEN-OPENING-MOVIE`）*
- **层级**：`CanvasLayer (layer = 110)`（与 `MainEntryScreen3D` 互斥）
- **触发与生命周期**：全新存档（或重置存档后）首次进入时自动播放 `res://assets/video/opening_intro.ogv`；播完或跳过后直接将玩家落位在 **98F 主人办公室** 并触发唤醒剧情。
- **布局与视觉**：全屏黑底 + 16:9 等比居中 `VideoStreamPlayer` + 右下角半透明跳过提示（`任意键 / 点击跳过`）。
- **核心交互**：前 `0.25s` 防误触保护期后，任意键盘按键、手柄按钮或鼠标点击立即跳过视频并交还 98F 游戏控制权。

---

### 4.2 域二：战局与塔楼常驻 HUD（12 项）

#### UI-06 主战斗 HUD（`ReferenceCombatHUD` / `HUDPresenter3D`）
- **场景与脚本**：`src/world3d/Dungeon3D.gd` (`_build_reference_main_hud`) + `src/ui/HUDPresenter3D.gd`
- **账本 ID**：`UI-SCREEN-HUD`
- **层级**：`Dungeon3D/$HUD (z_index = 100)`
- **布局与视觉**：常规 HUD 不加背板；快捷消耗品槽例外，使用独立的暗色半透明底。文字以描边保持实景可读性。
  - **左上角 · 生存状态区（`TopLeftStatusPanel`，`18,16` → `468,164`）**：
    - 玩家等级徽章（`Lv.X`）+ 经验细条（`PlayerExpBar`）。
    - 主生命条（`PlayerHealthBar`，高 22px）+ 底层橙红延迟追赶条（`PlayerHealthDelayBar`）+ 右侧精确数值（`HP 100/100`）。
    - 体力条（`PlayerStaminaBar`，高 10px，琥珀黄/青色）+ 耗尽红闪提示。
    - **2026-12-02 业主变更（血条与电芯重做，不加底）**：血条叠层改为
      `空槽底纹(HudHealthBarTrack) < 白段 < 红条 < 结构层(HudHealthBarTrim) < 回血补条 < 居中读数`。
      结构层纯 `_draw`，画 1px 方角外框 + 上沿受光 + 下沿投影 + 25%/75% 刻度（50% 只留边缘缺口避开
      居中读数）+ 左端端帽；血量 ≤30% 时外框转红，与读数变红同一条阈值。电芯改为「一节电池分三舱」：
      中性白细线外壳恒在（首末舱外倒角）+ 内缩 2px 实心电芯（按格点亮，吃手电 tier 色）+ 末舱右缘
      正极凸头；三舱 0 间距共边。整块仍无背板。
    - **2026-12-02 业主变更**：左上最上一行品牌白字（「弹壳风暴 2 | 向下，寻找世界的答案」）
      整块不再实例化；`PlayerStatusBlock` 上提 24 设计 px 补位（尺寸 340×130 不变）。
  - **右上角 · 楼层与状态播报区**：
    - **2026-12-02 业主变更**：楼层/关卡标题（`FloorInfoLabel`，`_hud_floor_label`）与**塔楼种子**
      均已隐藏 —— 楼层与顶部中央房间标签重复（「99F · 旧航基地 · 安全区」），种子属于调试信息。
      右上只剩小地图。两者**只隐藏不删**：`_hud_floor_label_text()` 与 `seed_label.text`
      仍被探针逐字读取，写入路径保留。
    - 实时战况/交互反馈单行状态条（`StatusReadoutLabel`，如拾取提示、门禁状态、波次剩余）。
  - **左下角 · 消耗品快捷槽**（`QuickItemHUD_0`、`QuickItemHUD_1`）：翻滚兔图标右侧并排，`[3]` 在左、`[4]` 在右。两格等宽、底缘与翻滚环对齐。
    **2026-12-02 业主变更**：空槽不再显示「空」字、也不再有方块背板，只留键位 `[3]` / `[4]`
    （靠 3px 文字描边压在实景上）；只有槽里真有物品时才给 46% 墨底 + 1px 弱线托住 3D 图标，
    显示键位与数量。完整物品名仍在悬停提示。两格随左下 HUD 一起收展，键位、点击和物品结算沿原路径。
  - **右下角 · 双武器卡与弹药读数区（`WeaponDeckPanel`，`-430, -168`）**：
    - 主武器（槽位 1）与副武器（槽位 2）切换卡，当前激活武器高亮放大，含 3D 枪械侧视缩略图、枪名、当前弹夹/备弹超大号读数（`AmmoReadoutLabel`）及命运词条数角标。
    - 本局战利品/金币唯一读数行（`RunLootReadout`，灵魂金配色）。

#### UI-07 基地金币读数（`TowerBaseCurrencyHUD`）
- **场景与脚本**：`src/world3d/TowerDescent3D.gd` (`_install_tower_hud`)
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：不单独占 `$HUD` 层 —— 挂在 `HUD/ReferenceCombatHUD/PlayerStatusBlock` 内的
  `PlayerStatColumn`（z_index 100 体系内），排在血条 → 电芯之后的第三行
- **布局与视觉**：单行 5px 黑描边文字 `金币：◈ N`（`prism` 语义色 `warn` 琥珀金、13px、字距 2），
  左对齐，无背板、无竖线、无图标。落位由容器决定，不写绝对锚点。
- **语义**：`◈` 后是**基地持久金币**（`BaseManager.get_extraction_points()`，进入 99F 基地即入库、跨局存在），
  与右下角 `RunLootReadout` 的**本局局内金币**是两个账户，不可混读。
- **归航数字滚动（2026-12-09 用户设定，2026-12-10 改口径，`RUN-BANK`）**：
  **玩家任何方式进入 99F 基地**、身上还有局内金币时，本行从「入账前总额」滚到「入账后总额」，
  并在数值右侧浮出 `＋N`（琥珀、上升 22px 淡出）。
  时长 `clamp(0.75+0.0006×N, 0.75, 1.80)` s、ease-out cubic、逐帧取整，
  规格唯一真源 `src/base/CoinBankRoll.gd`。滚动期间 `_refresh_tower_hud()` 不得写本行
  （否则每帧被拽回终值 = 没有动画）；死亡与中途退出先按惩罚清空局内金币，故 `N=0` 不播；
  远征场景不播（不是基地）。
  规则见[基地经济与存档结算设计](基地经济与存档结算设计.md)「归航入账与数字滚动」。
- **2026-11-18 业主变更**：原 `TowerCurrentInfoHUD` 引导卡（楼层名 / 阶段目标 / 电梯与按键提示）
  整块撤除，只保留金币读数并挪到电芯正下方。当时楼层读数由右上 `FloorInfoLabel`
  （`高塔外层 · 99F`）承担；**2026-12-02 起该标签也隐藏**，楼层信息改由顶部中央房间标签
  （`99F · <区> · <房间类型>`）唯一承担。逐层目标文案的规则真源
  `TowerDescent3D._journey_objective()` 保留（仍被门禁调用），但不再渲染。

#### UI-08 权威世界时间 HUD（`WorldDateTimeHUD`）
- **场景与脚本**：`src/world3d/TowerDescent3D.gd` (`_install_world_time_hud`)
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：`Dungeon3D/$HUD (z_index = 100)`，**左上角**（`30, 154` → `330, 180`，与血条块同一条左缘；2026-12-02 从右上挪来）
- **布局与视觉**：无背板 5px 描边冰青色文字（`2075-01-01  09:00`），左对齐、字号 15、字距 2，绑定 `GameTimeManager.minute_changed` 信号，悬停 Tooltip 提示“20个现实分钟推进一个游戏日”。文案直接取 `WorldTimeDomain.get_time_snapshot()["display_text"]`（`YYYY-MM-DD  HH:MM`，含年月日），显示层不二次拼装。
- **2026-12-02 业主变更**：原在右上角楼层名正下方（`-292, 48` → `-18, 98`），被小地图矩形压住半行，且与顶部中央房间标签构成「地点 + 时间」重复。现挪到左上原「塔楼种子」位置；模态退场方向同步改为继续往左上出画（`-540, -300`）。

#### UI-09 角色身侧换弹进度环（`HudReloadRing`）
- **场景与脚本**：`src/ui/HudReloadRing.gd`
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：`Dungeon3D/$HUD (z_index = 0)`
- **布局与动效**：通过相机 `unproject_position()` 实时跟随玩家 3D 胸口偏右屏幕坐标（尺寸 `56×56`）。换弹期间绘制暗底圆环 + 琥珀黄顺时针充能弧线 + 中心剩余秒数；换弹完成瞬间触发 `0.18s` 翠绿高亮扩散闪烁后淡出。

#### UI-10 限时遭遇事件倒计时环（`EncounterCountdownRing`）
- **场景与脚本**：`src/ui/EncounterCountdownRing.gd`
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：`Dungeon3D/$HUD (z_index = 120)`。战斗态仍在左下，位于两格快捷槽右侧（`220, -148`，尺寸 `108×108` 设计 px）；预备态保留原居中提示。
- **布局与动效**：平时隐藏；触发限时防守/猎杀事件时显现。外圈为 60 刻度战术表盘 + 逆时针衰减进度弧，中心显示剩余秒数与事件名。剩余 `≤ 10s` 时切换为危险红（`#FF3847`）并每秒触发一次 `1.08x` 心脏跳动缩放。

#### UI-11 屏幕外激活敌人指示箭头（`OffscreenEnemyIndicator3D`）
- **场景与脚本**：`src/ui/OffscreenEnemyIndicator3D.gd`
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：`Dungeon3D/$HUD (z_index = 110)`，全屏透传容器
- **布局与规则**：围绕屏幕中心椭圆轨迹（留出四周 HUD 安全边距），为屏幕外、已唤醒、同层（`|Δy| ≤ 4.5m`）、50m 内的活怪绘制最多 `12` 枚带黑描边的红色指向三角箭头；距离越近箭头越大、越不透明（`alpha 0.42 ~ 0.92`）。

#### UI-12 首领战顶栏双层血条（`BossHUD3D`）
- **场景与脚本**：`src/world3d/Dungeon3D.gd` (`_show_boss_hud` / `_hide_boss_hud`)
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：`Dungeon3D/$HUD (z_index = 210)`，屏幕正上方居中（`-330, 52` → `330, 108`）
- **布局与动效**：仅在 Boss 完成出场激活后显示。顶部为居中首领名与阶段号（如 `监控暴君 · 阶段 2`），下方为 `660×16` 双层血条：底层琥珀橙延迟追赶条（`BOSS_BAR_DELAY_SPEED = 1.9`）+ 顶层鲜红实时血条。

#### UI-13 濒死全屏暗红脉冲遮罩（`LowHealthVignette`）
- **场景与脚本**：`src/world3d/Dungeon3D.gd` (`_update_low_health_vignette`)
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：`Dungeon3D/$HUD (z_index = 220)`，全屏 `mouse_filter = IGNORE`
- **视觉与动效**：当玩家 HP 比例低于 `30%` 时激活，按正弦波（频率随伤势加剧提升）驱动四周暗红色脉冲压暗，提供无需看左上角即可感知的生存危机感。

#### UI-14 局部雷达小地图组件（`DungeonMinimap3D` — 局部态）
- **场景与脚本**：`src/ui/DungeonMinimap3D.gd`
- **账本 ID**：`UI-WIDGET-MINIMAP`
- **层级**：`Dungeon3D/$HUD (z_index = 105)`
- **当前状态与职责**：右上角常驻渲染**挺进地牢式矩形拼图小地图**（固定缩放、右上贴边、房间为"填充+描边+门洞"矩形块，房型靠图标区分），节点作为**房间探索状态与迷雾记录器**常驻运行，实时记录已揭晓房间、门锁状态、撤离点、商人/工作台图标，为 M 键全屏战术地图提供数据源。
- **视觉形态（2026-10-29 业主裁定）**：
  - **无背板**。局部态**不画**任何半透明底板，房间块与图标直接浮在场景上；房间填充本身带不透明度、描边为浅灰白，实景上仍可读。全屏态（现为 M 键大地图）**保留**背板与双层边框 —— 两者是不同形态，不可混为一谈。
  - **尺寸 382×265 设计 px**（经 `HUD_UI_SCALE = 0.80` 落到 canvas ⇒ 305.6×212）。该尺寸由业主在实机截图上标注红框后确定，控件 canvas 矩形实测 x 961.6..1267.2、y 40..252。
- **交互（2026-10-31 业主裁定）**：局部态**纯展示，不接管鼠标**。`mouse_filter = IGNORE`、无 tooltip、无点击回调，鼠标事件穿透回战斗；当时取消小地图的点击入口，键盘保留 M 键。此前挂在控件上的点击热区会吃掉右上角鼠标输入，贴边瞄准时误触即弹出全图。现行全图输入见 UI-26。

#### UI-15 战局上下文交互提示条（`InteractionPromptPanel`）
- **场景与脚本**：`src/world3d/Dungeon3D.gd` (`_build_hud`)
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：`Dungeon3D/$HUD (z_index = 0)`，屏幕中下方
- **职责**：当玩家靠近门禁、搜刮容器、基地设施、地面高价值武器时，显示无背板描边按键引导（如 `[E] 搜索储物柜`、`[F] 开启大门`）。

#### UI-16 撤离信标读条面板（`ExtractionProgressPanel`）
- **场景与脚本**：`src/world3d/Dungeon3D.gd`
- **账本 ID**：归属 `UI-SCREEN-HUD` 子组件
- **层级**：`Dungeon3D/$HUD (z_index = 0)`，屏幕中上方
- **职责**：玩家激活撤离信标并在圈内驻留时显示撤离倒计时进度条与“离开信标区域将中断撤离”警示。

#### UI-17 战局结算总览面板（`RunOutcomePanel`）
- **场景与脚本**：`src/world3d/Dungeon3D.gd`
- **账本 ID**：`UI-MODAL-EXTRACTION-RESULT` / `UI-MODAL-DEATH-SETTLEMENT`
- **层级**：`Dungeon3D/$HUD (z_index = 0)`，居中模态
- **职责**：在纯地牢模式或结算阶段汇总展示本次行动结果（撤离成功 / 行动失败）、击杀数、带出战利品估值、保险柜保留物品与损毁物资明细。

---

### 4.3 域三：背包、装备与武器构建系统（5 项）

#### UI-18 棋盘式包裹与角色装备主界面（`InventoryUI`）
- **场景与脚本**：`scenes/InventoryUI.tscn` + `src/ui/InventoryUI.gd` + `src/ui/GridInventoryBoard.gd` + `src/ui/StorageBoardView.gd` + `src/ui/ItemSlot.gd`
- **账本 ID**：`UI-SCREEN-INVENTORY-3D`（关联组件：`UI-COMP-ITEM-SLOT`、`UI-COMP-STORAGE-SLOT`）
- **层级**：`Dungeon3D/$HUD (z_index = 350)`
- **快捷键**：`I` / `Tab` / `B` 打开或关闭；`R` 键旋转拖拽中物品；`ESC` 优先取消拖拽、其次关闭背包。
- **美术风格**：沿用现有半透明棱镜线框，不换色盘与字体。
- **贴合双窗**：左装备窗约 65%，右仓储窗约 35%，中缝 0；右窗保留原棋盘最小宽度。左窗内分主枪／角色／副枪三列，枪下使用 K 页缩略命运轨与 3×2 配件格，弹种图标嵌入枪格。角色下方是背包、[特殊技能槽](特殊道具系统设计.md)与两格快捷物品，底部预留月卡和独立丢弃热区。特殊技能槽仅在 99F 基地可打开装配列表；战局显示剩余次数、不参与拖拽。详见[装备设计 §8](装备与棋盘式包裹设计.md#8-双侧装备界面体验契约r3)。
  - **右窗 · 8列连续棋盘背包 + 8×2 保险柜**：
    - 上部为 `GridInventoryBoard`（固定 8 列 × 50px 基准格，支持滚轮浏览多行），不同尺寸物品（1×1 消耗品、2×2 护甲、3×2/4×2 步枪）按真实占格渲染 3D 图标与品质色底边。
    - 下部为 `8×2` 橙金描边**安全保险柜（Insurance Box）**，放入其中的非武器物资在战局阵亡时 100% 保留带回基地。

#### UI-19 实时 3D 物品同源缩略图控件（`ItemModelIcon3D`）
- **场景与脚本**：`src/ui/ItemModelIcon3D.gd`
- **账本 ID**：*待补录（建议 `UI-COMP-ITEM-MODEL-ICON-3D`）*
- **核心契约**：全项目所有物品格（背包、保险库、售货机、工坊、商人、命运来源）共用的底层 3D 渲染组件。支持 `DISPLAY_MODE_STATIC_ICON`（正交斜俯视定格快照，占满格子 88%）与 `DISPLAY_MODE_ROTATING_PREVIEW`（详情区持续自转展示），内置全局网格缓存 `_mesh_ metrics_cache` 避免重复解析 GLB。

#### UI-20 K 键枪械全息构建页（`WeaponPresentationPage3D` / `WeaponAssemblyTreePanel`）
- **FeatureID / 状态**：沿用 `UI-HUD / WEAPON-COMBAT / FATE-RULES`，工程0.1.0，用户2026-11-16冻结。专项已实现，运行结果见[独立记录](../development/2026-11-16_weapon_hologram_ui.md)；不等于全模块已验收。
- **场景与脚本**：`src/ui/WeaponAssemblyTreePanel.gd`管理显示生命周期；`src/ui/weapon_build/WeaponBuild{Board,Socket,Track,Preview3D}.gd`及`WeaponHologramTransition.gd`分管只读构建板、卡巢、连线、3D预览和全息开闭；宿主仍管K/Esc、输入锁与当前枪。
- **账本 ID**：`UI-WEAPON-BUILD-BOARD`（UI主表r27），Prefab `assets/art/ui/weapon_build/weapon_build_board.tscn`。
- **层级与输入**：保留宿主 `Dungeon3D/$HUD (z_index = 420)`；K切换、Esc安全关闭；拖枪身旋转、滚轮缩放预览，轨道横拖/滚轮/方向键聚焦。打开默认焦点为安全收起按钮，不把旧语言/Tab工具栏当成本版必须存在的组件。
- **现行布局**：左侧真实装配枪械3D、名字/实例身份、弹种及支持的配件，右侧依真实永久容量交错排列塔罗卡巢；超8槽可横拖，不截断、不擅加容量上限。空巢卡背、已占巢真实卡面；逆位图案180°、文字正向。已用连线才有局部流光。
- **命运天赋页**：已接入天赋数据的枪使用 `UI-SCREEN-WEAPON-TREE`，左侧固定真实枪械模型，右侧每五格接一组三岔。豌豆首组第 5 张解锁形态，原八层顺延至第 10～45 张；已装配为小六边形，下一格为空巢，未解锁显示灰锁。鼠标或方向键查看实牌及技能，浮层缓动收放。见[枪械命运天赋树 r6](枪械命运天赋树设计.md)。
- **翻页与 HUD**：左右箭头驱动旧页整页出屏、新页从另一端进入；锚点始终用当前视口布局，连点反向、关闭、重开不累计位移。开着模态时四角 HUD 外滑，最后一个模态关闭后回原锚点，受击震动独立叠加；购卡保留唯一金币读数。首根连线由枪和卡巢之间的竖分隔线接入首槽。
- **只读与来源**：读取 `assembly_snapshot / fate_upgrades / slot_index`，不写盘、不改schema。挂枪显示同类来源区域，旧记录无逐槽关联，统一保守标 `shared_unmapped`，不把某个来源编配给某张卡。
- **替代说明**：旧“中央3D+六配件放射环+右六维属性面”及旧树行仅为历史，被本版左枪/右卡巢替代，不作为并存目标。棱镜白线冷色方角基础保留，局部全息/流光/成功发光按[风格规范§6.1](UI风格规范_棱镜线框.md#61-枪械构建页全息表现的局部授权2026-11-16)，不改其他HUD。

#### UI-21 武器改造台 · 5×5 炼金盘（`WorkbenchPanel`）
- **场景与脚本**：`src/ui/WorkbenchPanel.gd`（功能本体）+ `src/ui/WorkbenchMenu.gd` + `scenes/WorkbenchMenu.tscn`（设施入口包装）+ `src/weapons/WeaponForge.gd` + `src/weapons/SynthesisCatalog.gd` + `src/ui/SynthesisGateVeil.gd`（合成表现）
- **账本 ID**：*待补录（建议 `UI-MODAL-WORKBENCH`）*
- **层级**：`TowerDescent3D` 下由 `_open_facility_menu()` 实例化的 `CanvasLayer`（`WorkbenchMenu`），面板本体是铺满视口的 `Control`
- **触发方式**：**99F 基地左下角（西侧门下方）那台「武器改造台」按 `E`**。该位点在 2026-10-19 之前是「怪物档案室」，按业主要求"同样的设置换一个功能"——位点、`49_武器工作台与弹药附件` 模型、E 键交互全部不动，只把打开的界面换成改造台。`facility_id = "weapon_forge"`，`action_path = res://scenes/WorkbenchMenu.tscn`；怪物档案入口位于99F二楼的42号双屏电脑，见 UI-39。
- **打开期间必须让位**：基地 HUD 是另一个 `CanvasLayer`、层号与菜单相同，不会被 0.58 的遮罩盖住。`WorkbenchMenu._ready()` 必须 `HUD.visible = false`、关闭（含 `_exit_tree` 兜底）恢复 —— 否则血条/金币/小地图会与炼炉叠成一团。与 `WardrobeMenu3D` 同一套做法。
- **两个页签**：`熔炼`（默认）/ `合成目录`。合成目录是"钥匙 → 武器"的九条配方清单，见[合成目录与兴趣曲线](../07.3_玩法系统_合成目录与兴趣曲线.md)；页签用棱镜 1px 下划线标记当前页，不用按钮底色。
- **合成表现（两段串行，2026-11-10 补前半段）**：点熔炼后先播**投料** —— 盘面投入物向盘心汇聚、缩到 0.18 并淡出，炉心同步充能到满（1.45s：投料 0.75 + 充能 0.45 + 淡出 0.25），配方分色（重铸蓝 / 融合紫 / 合成金 / 定向翠），盘内底边有铭牌「合成 · 6 材料」；随后才落**兔子闸门**：一块带兔子封印的闸门**只在炼炉那一栏的矩形内**落下 → 0.12s 后兔子双眼转红并脉动 → 3.00s 处开始上升 → 3.60s 升到底 → 停留 1.40s 展示产物。**三处都不得剧透**：不刷新背包（另加不透明封条）、状态栏只写「内容置换中」、**台面在闸门开到底之前保持全透明**；刷新与结果文案在闸门收起后一次性换掉。详见[记录](../development/2026-11-10_forge_melt_button_and_intake.md)、[记录](../development/2026-10-19_synthesis_gate_veil.md)。
- **美术风格**：**棱镜线框（`PRISM-WIREFRAME`）**，与全站一致。不画实心卡片，区域由 1px 白线 + 四角括号界定。
- **核心功能**：**炼金抽卡**。中栏 5×5（25 格，正方形）炼炉按 `grid_size` 占格，**所有物品都能当材料**（武器是蓝本，其余按 `rarity` 折算），并支付金币后熔炼，产出**蓝本、品质（蓝/紫/金）、弹种**全部重新掷骰的新枪实例。三条配方见[玩法系统｜武器改造台](../07.2_玩法系统_武器改造台.md)：单武器 + 材料 ≥3 熔炼值 = 重铸；≥2 把武器 = 融合（蓝本随机 + 弹种从各枪自带弹种随机 + 随机附带配件）；纯材料 ≥6 熔炼值 = 合成。**材料的稀有度直接提升品质**（稀有度分 common 0 / uncommon 1 / rare 2 / epic 4 / legendary 7）。费用 `max(min, ceil(投入估值×rate))`，R1/R2/R3 费率 0.30/0.40/0.50。
- **布局**：
  - 页头：`WEAPON FORGE` 弱标签 + 「武器改造台」强标题；右侧 `COINS` 读数 + `ESC 关闭`。
  - **主体**：中栏炼炉 `ALCHEMY GRID 5 × 5`（格边长 70，正方形，外挂 ghost 括号）；右栏 `INVENTORY`（与 I 键同源 `InventoryModule`，格边长 46、8 列，与 `InventoryModule.GRID_COLUMNS` 一致）。格边长 70 是**可用高度**算出来的：1280×720 下 Pages 区 444px，扣掉标签/说明/括号内边距后 364px，5 行 ⇒ 每格 ≤ 72.8。
  - **页脚两行**：第一行 7 栏读数（`PAYLOAD` / `MELT` / `RARITY` / `RECIPE` / `BLUEPRINT` / `GRADE ODDS` / `FEE`）等分铺满；第二行左侧状态文案、右侧 `ESC 关闭` + 「熔 炼」。**按钮与信息全在底部，主体区不夹任何信息行。**
  - **版式实现**：炼炉水平居中、背包贴右，靠 `_layout_body()` 在 `resized` 时手算矩形；用 `HBoxContainer` 只能让整组居中，炼炉会必然偏左。
  - 读数行**一行 7 栏**两级排印（位于页脚第一行）：`PAYLOAD`（N 枪 · M 材料）/ `MELT` / `RARITY`（稀有度分，材料提品质的唯一可见抓手）/ `RECIPE` / `BLUEPRINT`（R2 显示「随机（N 把之一）」）/ `GRADE ODDS` / `FEE`（买不起转危险红）。
  - 底部：状态行 + `primary` 白底实心「熔 炼」+ 一行窄注。
- **视觉硬约束**：
  - 格子只画 1px 白线、不填底色（棋盘 `prism_mode = true`）；I 键背包是棱镜豁免项，保持原样式。
  - 确认层必须**全屏 0.90 压暗 + 近不透明深墨卡片**且 `z_index = 64` —— 棋盘把物品画布提到 `z_index = 4`，确认层留在默认层会被枪械图标盖住；0.42 的棱镜底衬在这层会透出下层文字。
  - 视口基准 1280×720：5 行盘面（格 80）+ 两行页脚必须全部落在 720 内；状态栏空白文案必须压在一行内。
- **交互硬约束**：
  - **任何非空物品都可入场**：武器当蓝本，其余（弹药模块 / 配件 / 消耗品 / 装备 / 蓝图）一律当材料。"不是材料"的唯一判据是空格。
  - 材料块必须 `clip_contents = true`，否则 1×1 格的标题会压到相邻格上。
  - 盘内含武器时点击熔炼必须先二次确认（写明销毁几把枪、付多少金币）。
  - 金币不足时拒绝，盘面与余额逐字节不变。
  - 关面板时盘内物品原样退回背包，放不下则留在盘内，不允许直接销毁。
  - 旧「免费换枪身 / 免费换弹种 / 命运卡三选一」三项能力已随本改造移除。

#### UI-22 局内流浪拾荒商界面（`MerchantUI`）
- **场景与脚本**：`scenes/MerchantUI.tscn` + `src/ui/MerchantUI.gd`
- **账本 ID**：`UI-MODAL-MERCHANT`
- **层级**：`Dungeon3D/$HUD` 动态实例化模态框
- **触发方式**：在战局内与 `merchant` 型 NPC/服务台交互打开。
- **布局与功能**：展示本层随机刷新的战局补给品（医疗包、弹药、随机武器、配件）与命运契约服务，支持消耗本局拾取的金币即时购买并直接入包或落地。

---

### 4.4 域四：命运塔罗牌组与局内战术弹窗（10 项）

#### UI-23 命运pickup三候选全息购卡层（`DoorFateOverlay3D`，历史节点名保留）
- **FeatureID / 状态**：`FATE-RULES / UI-HUD`；专项已实现，运行结果见[独立记录](../development/2026-11-16_weapon_hologram_ui.md)，不在设计页填写最终通过数。
- **场景与脚本**：`Dungeon3D`保留候选/冻结报价/Bridge购买事务；`src/ui/weapon_build/FateHologramPresentation.gd`只管布局时序，共用UI-20的board，`FateIrreversibleConfirm.gd`管理星星不可逆确认。
- **账本 ID**：既有 `UI-MODAL-FATE-DRAW / UI-ATLAS-FATE-CARD`保留；新增 `UI-FATE-HOLOGRAM-PRESENTATION`（UI主表r28）、共享 `UI-WEAPON-BUILD-BOARD`（r27）。
- **入口与层级**：`Dungeon3D/$HUD (z_index = 900)`；只有命运卡专用掉落物主动点击/按键后进入正式购卡。门、开箱和普通奖励不直接弹此层。
- **现行布局与时序**：从枪身位置全息展开board→board下移→上方三候选翻牌；稳定态“三卡上、board下”，在1280×720和1920×1080下均须可读且不重叠。旧每列346×694、卡面346×546的独占全屏大卡规格已被替代，不保留为并列约束。逆位只倒图案、效果文字正向；冻结价格及本局金币仍可读，退出不触发购买。左右箭头只让下方完整武器板退场并滑入另一把枪的预览，上方候选与报价保持；星卡确认与飞卡前回到真实购买目标，途中禁用翻页。
- **正式远征购卡上半区**：三列等距居中，卡片随蓝色说明向下微调，说明最多三行且不压按钮。基于 1280×720 逻辑画布，卡面 143×222、说明字号 20，白色购卡按钮收为 184×34、价签字号 21 且不加伪粗或描边。下方枪板、报价、焦点链与其它来源的布局保持原样。
- **星星购买**：先提示原文“购买后该枪械命运卡不可更换！”，是/否两钮且默认“否”；否/Esc/关闭不扣款不装配。是后重验目标实例、容量、已购状态及报价，保持原费用与 `FateCardGameBridge`事务；来源取消/应用失败原额退款。只有成功才飞入返回的永久slot并播短整板脉冲/方块。月亮太阳只播作用域反馈，不占枪槽；已购候选不可重复提交。
- **视觉/生命周期**：`VFX-WEAPON-CARD-SOCKET-IMPACT-2D`（特效主表r66）是 `Control` 2D例外，不进VfxPool；只在成功瞬间反馈，减少动效取消长位移/散射，关闭/切枪清理在途投影。旧70%灰背已购态已被“成功落巢卡面”口径替代，全站无光晕总则与别的HUD不动。
- **独立入口**：`verify_weapon_hologram_ui`归manual，必须由 `python scripts/run_weapon_hologram_qa.py --scene weapon_hologram_ui --resolution 1280x720 1920x1080`在Autoload前隔离并设置 `WEAPON_HOLOGRAM_VERIFY_ISOLATED=1`；排除full裸扫。逻辑、真实渲染、冷import超时分别留证据。

#### UI-24 命运卡赋能目标选择弹窗（`FateSourceSelectionPanel`）
- **场景与脚本**：`src/ui/FateSourceSelectionPanel.gd`
- **账本 ID**：*待补录（建议 `UI-MODAL-FATE-SOURCE-SELECT`）*
- **层级**：挂载于 `DoorFateOverlay3D` 之上
- **触发与交互**：当玩家购买一张作用于“指定武器或配件”的命运卡时弹出。以横向大卡展示当前可选目标（主武器、副武器或已装配件），每张卡内嵌 `132×132` 的 `ItemModelIcon3D` 实时 3D 预览，点击或按数字键 `1~3` 即可将塔罗牌意注入目标装备。

#### UI-25 命运卡生效顶栏横幅反馈（`FateCardFeedback`）
- **场景与脚本**：`src/ui/FateCardFeedback.gd`
- **账本 ID**：归属 `UI-MODAL-FATE-DRAW` 反馈组件
- **层级**：`Dungeon3D/$HUD` 顶层非阻断浮层（`mouse_filter = IGNORE`）
- **动效表现**：沿棱镜单线短反馈显示【卡名 · 正/逆位】与摘要；旧霓虹紫/金双层发光横幅为历史口径。正式全息购卡成功落巢及整板脉冲/方块由UI-23独立组件负责，不把该局部许可扩展给此通用横幅或其他HUD。

#### UI-26 M 键全屏已探索战术大地图（`ExploredFloorMapOverlay`）
- **场景与脚本**：`src/world3d/Dungeon3D.gd` (`_toggle_full_map`) + `src/ui/DungeonMinimap3D.gd` (`set_full_map_mode(true)`)
- **账本 ID**：*待补录（建议 `UI-MODAL-FULL-MAP`）*
- **层级**：`Dungeon3D/$HUD (z_index = 850)`
- **快捷键**：`M` 键或既有手柄左摇杆按下切换（`toggle_floor_map`）；页脚提示 `M / ESC`，右上角保留 `关闭 · ESC` 按钮。2026-12-08 与角色页交换键盘键位，不改变地图显示和状态源。
- **布局与视觉**：84% 深蓝黑暗化背景 + 居中 `940×600` 矢量战术海图。清晰绘制本层**所有已探索房间**的真实几何外轮廓、门连接走廊、房型色彩编码（安全屋绿、战斗房青、精英房橙、Boss 房红、撤离房金）、服务设施图标以及玩家当前精确朝向箭头；未探索房间保持战争迷雾隐藏。

#### Y 键角色天赋面板（`CharacterTalentPanel`）

- **功能与层级**：沿用 `TALENT-PROGRESSION` 和 `Dungeon3D/$HUD (z_index = 420)`，保留 `src/ui/CharacterTalentPanel.gd` 展示宿主，四角 HUD 由原场景宿主收放。`Y`（`toggle_character_talents`）开启并暂停；仅在 99F 基地且无进行中的行动时可确认点亮，行动中只读。K 键枪械命运天赋独立，规则和存档不变。
- **r10 三栏**：中央成长网络是唯一保留的全息视觉例外。60 级、59 点、72 个节点（含 3 个大型八角主动技能格）、75 条真实依赖，分为三个互相独立的主题，每主题两条起步路线。中央纵向滚动、使用共用细线滚动条；鼠标滚轮、键盘及手柄焦点可达全部节点。外围（顶栏余点／已学／待结算经验、左角色档案、右效果预览／前置／确认、底栏图例）仍固定并统一用[主界面的棱镜字体与线框](UI风格规范_棱镜线框.md#62-角色天赋页中央成长网络的局部例外2026-12-08)。技能的资格随已提交角色加点开启，在 I 页装备、右键使用；左侧仍复用真实角色 3D 头像及三类进度，金／紫／青只用于内容语义。
- **交互与动效**：打开默认聚焦关闭钮，锁定节点仍可检视；主题切换仅高亮。只有成功回执且节点实际升阶才播放点亮反馈。再按 `Y`、`Esc` 或点击关闭只关闭本页；短淡出期间保留模态占用并禁用重复确认，完成后由场景宿主只释放 `character_talents` 暂停占用。开启 `accessibility/reduce_motion` 时即时切换。
- **设计与验收入口**：见[角色经验与天赋 r9 §1.1](经验与天赋系统设计.md#11-y-页表现与交互)，沿用 `verify_progression_gameplay_integration`，追加外围字体、按钮和几何不变的验收。

#### UI-27 塔楼电梯选层面板（`TowerElevatorOverlay`）
- **场景与脚本**：`src/world3d/TowerDescent3D.gd` (`_open_elevator_panel`)
- **账本 ID**：*待补录（建议 `UI-MODAL-TOWER-ELEVATOR`）*
- **层级**：`Dungeon3D/$HUD (z_index = 0)`，居中模态（`460×470`）
- **功能与交互**：在塔楼电梯房交互打开，列出 `99F` 基地与所有玩家已亲自点亮的楼层按钮（当前所在层置灰标“当前层”），点击目标楼层立即传送。

#### UI-28 98F 新手环路撤退确认弹窗（`InitialLoopRetreatWarning`）
- **场景与脚本**：`src/world3d/TowerDescent3D.gd` (`_show_initial_loop_retreat_warning`)
- **账本 ID**：*待补录（建议 `UI-MODAL-RETREAT-WARNING`）*
- **层级**：`Dungeon3D/$HUD (z_index = 930)`，居中模态（`540×250`）
- **职责**：玩家在 98F 尝试通过撤离点返回 99F 时弹出琥珀金边框确认框，告知战利品将带回基地，提供【留在当前层】与【确认撤退回 99F】双按钮。

#### UI-29 跨区段隔离间不可逆确认弹窗（`SegmentAirlockWarning`）
- **场景与脚本**：`src/world3d/TowerDescent3D.gd` (`_show_airlock_warning`)
- **账本 ID**：*待补录（建议 `UI-MODAL-AIRLOCK-WARNING`）*
- **层级**：`Dungeon3D/$HUD (z_index = 960)`，居中模态（`560×290`）
- **职责**：玩家进入跨 5 层区段的隔离间下行门前弹出霓虹青/金警示框，明确告知“进入下一区段后本区段房间将封存”，防止误触下潜。

#### UI-30 远征关卡中途退出确认弹窗（`ExpeditionExitWarning`）
- **场景与脚本**：`src/world3d/TowerDescent3D.gd` (`_show_expedition_exit_warning`)
- **账本 ID**：*待补录（建议 `UI-MODAL-EXPEDITION-EXIT`）*
- **层级**：`Dungeon3D/$HUD (z_index = 930)`，居中模态（`540×250`）
- **职责**：在远征关卡中点击暂停菜单“放弃远征”或入口撤离门时弹出危险红边框警告，提示“中途退出按失败结算，未保险物资将遗失”。

#### UI-31 玩家阵亡结算确认弹窗（`DeathConfirmationDialog`）
- **场景与脚本**：`src/world3d/Dungeon3D.gd` (`_show_death_confirmation_dialog`)
- **账本 ID**：归属 `UI-MODAL-DEATH-SETTLEMENT`
- **层级**：`Dungeon3D/$HUD (z_index = 950)`，居中模态（`520×260`）
- **职责**：玩家 HP 归零且倒地死亡动画播放完毕后弹出。红框黑底展示“行动人员已倒下 · 未保险物资将按死亡规则结算”，自动抓取【确认结算并返回基地】焦点，点击后执行死亡结算并经光圈过场送回 99F 基地。

#### UI-32 暂停与系统设置主菜单（`PauseMenu3D`）
- **场景与脚本**：`assets/art/ui/pause_3d/ui_pause_overlay_screen.tscn` + `src/ui/PauseMenu3D.gd`
- **账本 ID**：`UI-SCREEN-PAUSE-3D`
- **层级**：挂载于当前主场景（天台/基地/塔楼/远征/训练场全地图通用）
- **快捷键**：`ESC` / 手柄 `Start`
- **双视图架构**：
  - **主暂停视图（Main View）**：展示【继续行动】、【画面与操作设置】、【场景测试】、【返回 99F 基地 / 放弃本局】、【返回主菜单】、【退出游戏】（根据当前处于基地、战局还是主页面动态裁剪可用项）。
  - **场景测试子视图（Scene Testing View）**：点击【场景测试】后进入独立子页面，默认聚焦【靶场测试】。靶场沿用“仅基地可用”的判定和原路返回；【远征99（测试）】、【远征00（测试）】和【远征03（测试）】仅编辑器运行、99F 正式基地地面安全区、角色存活时显示，正式情报室及发布包不列出三个远征测试入口。三个远征按钮共用出发事务、读取页和失败回滚，出发前拒绝其他暂停占用并只释放当前菜单的暂停；测试直通不要求主线解锁或写入调试解锁覆盖。测试项不在主暂停页平铺，标题设置隐藏整个子页面入口。
  - **设置子视图（Settings View）**：
    - 画质预设档位切换（低 / 中 / 高 / 极致，联动 `GraphicsSettingsManager`）。
    - 分辨率与全屏/窗口模式切换。
    - 主音量 / BGM / SFX 音量滑块。
    - 手柄灵敏度、震动开关与键位一览。

---

### 4.5 域五：99F 基地设施与养成界面（9 项）

#### UI-33 出发选关与 3D 全息城市沙盘（`RogueMapSelectMenu` + `HologramCity3D`）
- **场景与脚本**：`scenes/RogueMapSelectMenu.tscn` + `scenes/RogueMapSelectMenu.gd` + `src/ui/HologramCity3D.gd`
- **账本 ID**：`UI-SCREEN-LEVEL-SELECT`
- **层级**：`CanvasLayer (layer = 100)`
- **触发方式**：在 99F 基地与出发台/导航终端交互打开。
- **布局与视觉亮点**：
  - **中央 3D 全息城市沙盘（`HologramCity3D`）**：内置独立 3D 视口，以青色全息线框与发光体块实时渲染主塔与周边远征建筑群（塔1~塔4、破败旅馆等），选中不同关卡时全息镜头平滑推向对应建筑并高亮信标。
  - **右侧关卡情报与出发卡**：展示关卡名称（如 `远征关卡01 · 跨塔天桥`、`远征关卡02 · 破败旅馆`）、威胁等级、推荐战力、主要掉落倾向与【立即出发】按钮。

#### UI-34 基地 3D 角色衣柜换装界面（`WardrobeMenu3D`）
- **场景与脚本**：`scenes/WardrobeMenu3D.tscn` + `src/ui/wardrobe/WardrobeMenu3D.gd`
- **账本 ID**：*待补录（建议 `UI-SCREEN-WARDROBE-3D`）*
- **层级**：`CanvasLayer (layer = 120)`
- **触发方式**：在 99F 基地与衣柜设施交互打开；打开时将 3D 场景相机平滑推至角色全身特写机位，支持按住鼠标左右拖拽旋转角色。
- **布局与交互**：左侧通透展示 3D 角色实时换装效果；右侧为霓虹战术风分类标签页（头部/帽子、面部/眼镜、上装、下装、鞋靴、背包外观），网格卡片展示已解锁款式，点击即时替换角色身上对应骨骼挂点的 Mesh 并持久化写入长期档。

#### UI-35 基地个人保险库界面（`VaultMenu`）
- **场景与脚本**：`scenes/VaultMenu.tscn` + `src/ui/VaultMenu.gd`
- **账本 ID**：`UI-SCREEN-BASE-VAULT`
- **层级**：`CanvasLayer (layer = 100)`
- **美术风格**：**鸭科夫柔和深蓝仓储风（Soft Navy Surface）**。
- **布局与功能**：左右双栏对称式大棋盘布局 —— 左侧为玩家随身背包与装备槽，右侧为基地大容量持久化仓库网格（`StorageBoardView`）。支持在随身背包与基地仓库之间自由拖拽存取枪械、配件与战利品，并提供【一键整理】与分类筛选。

#### UI-36 基地自动售货机商店（`BaseVendingMenu`）
- **场景与脚本**：`scenes/BaseVendingMenu.tscn` + `src/ui/BaseVendingMenu.gd`
- **账本 ID**：*待补录（建议 `UI-SCREEN-BASE-VENDING`）*
- **层级**：`CanvasLayer (layer = 100)`
- **美术风格**：**鸭科夫柔和深蓝仓储风（Soft Navy Surface）**。
- **布局与功能**：
  - 左侧为售货机商品货架（按全部 / 武器 / 配件 / 消耗品分类筛选），每格渲染 3D 物品图标、库存角标与售价；
  - 中间为选中商品 3D 旋转检视、详细属性与【买入 / 卖出】数量调节操作区；
  - 右侧直通玩家随身棋盘背包，支持直接点选背包内战利品一键出售换取基地金币。

#### UI-37 基地枪械工坊界面（`WorkshopMenu`）
- **场景与脚本**：`scenes/WorkshopMenu.tscn` + `src/ui/WorkshopMenu.gd`
- **账本 ID**：`UI-SCREEN-BASE-WORKSHOP`
- **层级**：`CanvasLayer (layer = 100)`
- **布局与功能**：基地永久武器养成中心，接入 `GameText` 本地化。支持蓝图解锁、消耗材料制造新武器/高阶配件、以及对已有武器实例进行永久词条校准与部件改装。

#### UI-38 基地生命与状态恢复终端（`BaseRecoveryMenu`）
- **场景与脚本**：`scenes/BaseRecoveryMenu.tscn` + `src/ui/BaseRecoveryMenu.gd`
- **账本 ID**：`UI-MODAL-BASE-RECOVERY`
- **层级**：`CanvasLayer (layer = 100)`
- **功能**：展示玩家当前生命值、体力上限与负面状态，支持免费或消耗微量基地能源/金币一键回满状态。

#### UI-39 怪物生态图鉴界面（`MonsterArchiveMenu`）
- **场景与脚本**：`scenes/MonsterArchiveMenu.tscn` + `src/ui/MonsterArchiveMenu.gd`
- **账本 ID**：`UI-SCREEN-MONSTER-ARCHIVE`
- **层级**：`CanvasLayer (layer = 100)`
- **布局与功能**：按普通怪、精英怪、首领 Boss 分类展示已遭遇敌人的档案卡、击杀统计、弱点抗性说明、行为特征与掉落物清单。

- **精英档案交付范围（2026-11-04）**：首次确认遭遇后公开卡片，未遭遇的精英不提前列出详情；当前等级、状态、全部持有物品及数量、夺取货币、转译装备由 EliteRosterService 提供，提交成功后刷新。普通怪/Boss分类、弱点与掉落说明仍保留上面的目标设计，本次不将其标记已完成。

- **正式入口与表现**：99F基地二楼42号双屏电脑工位按 E 或手柄交互打开怪物档案。热区仅覆盖电脑正前方二楼可站立区，提示锚定电脑，首次遭遇和持有资产以档案服务为准。沿用主界面棱镜字形、冷色背衬、分割线与选中按钮，键鼠和手柄都能选条目、滚动详情和返回。右栏展示所选精英的正式 3D 模型，有待机动作时持续采样。状态区使用档案服务的成长阶段、最近结局与有记录时的上次遭遇生命；无档案时保留空态。模型视口独立、只读，随条目切换。

#### UI-40 命运塔罗牌组全图鉴（`FateCardCollectionMenu`）
- **场景与脚本**：`scenes/FateCardCollectionMenu.tscn` + `src/ui/FateCardCollectionMenu.gd`
- **账本 ID**：`UI-SCREEN-FATE-COLLECTION`
- **层级**：`CanvasLayer (layer = 100)`
- **布局与功能**：网格陈列全套大阿卡纳命运塔罗牌（`UI-ATLAS-FATE-CARD`），支持点击放大检视高清卡面美术、切换预览**正位（Upright）**与**逆位（Reversed）**的完整规则文案及历史抽取次数。

#### UI-41 基地塔罗占卜屋界面（`DivinationMenu`）
- **场景与脚本**：`scenes/DivinationMenu.tscn` + `src/ui/DivinationMenu.gd`
- **账本 ID**：`UI-MODAL-DIVINATION`
- **层级**：`CanvasLayer (layer = 100)`
- **现行功能**：局前候选预选，不付款、不装配、不占当前枪槽；不得因为复用候选表现就接入正式购卡支付或落槽事务。旧“下潜前消耗金币占卜”的描述为历史口径，已被2026-11-16规则明确替代。

*(注：另保留 `scenes/BaseMenu.tscn` + `src/ui/BaseMenu.gd` 作为基地早期汇总菜单兼容入口，账本 ID `UI-SCREEN-BASE-HUB`)*

---

### 4.6 域六：叙事对话与 3D 世界空间 UI（5 项）

#### UI-42 底栏叙事对话系统（`DialogueUI`）
- **场景与脚本**：Autoload `scenes/DialogueUI.tscn` + `src/ui/dialogue/DialogueUI.gd`
- **账本 ID**：`UI-OVERLAY-DIALOGUE`
- **层级**：`CanvasLayer (layer = 100)`
- **设计契约**：
  - 仅在 `mode == "dialogue"`（正式剧情演出）时激活。
  - 底部锚定半透明战术底栏，含左侧说话人头像框、左上霓虹青名字牌、打字机逐字输出正文（支持点击瞬间补全当前句）、右下脉冲继续三角标与右上【跳过剧情】按钮（`UiMenuFocus` 默认安全焦点）。

#### UI-43 3D 角色头顶实景漫画气泡（`SpeechBubble3D` + `CharacterBark3D`）
- **场景与脚本**：`src/ui/bubble/SpeechBubble3D.gd` + `src/ui/bubble/CharacterBark3D.gd`
- **账本 ID**：`UI-WORLD-SPEECH-BUBBLE`
- **层级**：3D 世界空间（`SubViewport` + `Sprite3D` Billboard）
- **设计契约**：
  - 用于开关灯自言自语（Bark）、NPC 闲聊、战斗喊话。
  - **纯白圆角底板 + 2px 纯黑描边 + 底部指向说话人头顶的三角尖嘴**（经典漫画气泡风格），与冷色 3D 场景形成极高对比度。
  - **强制非阻断**：`mouse_filter = IGNORE`，不抢焦点、不锁移动、不挡射击射线，按字数自适应停留时长后平滑淡出。

#### UI-44 3D 交互白点与长按读条环（`InteractionDot3D`）
- **场景与脚本**：`src/ui/InteractionDot3D.gd`
- **账本 ID**：`UI-WORLD-INTERACTION-DOT`
- **层级**：屏幕空间投影控件（跟随 3D 交互物锚点）
- **设计契约**：玩家走近可交互容器、开关、门禁时，在目标 3D 坐标处浮现呼吸白点；靠近至可触发半径内展开按键提示圆环，长按交互时圆环顺时针充能。
- **2026-12-02 业主口径修订**：「所有门的交互，这个文字都去掉，改成门前一个圆点（宝箱交互的 UI 提示方式）直接使用即可。」
  ⇒ 圆点下的 `(e) 功能词` 按键牌**全场不再显示**（`InteractionDot3D.SHOW_KEY_HINT = false`）。
  门、可搜索容器、撤离信标、灯开关、传送口一律只剩白点；`prompt` 文案仍照常供给候选协议与探针，
  只是不画到画面上。按键牌的代码与懒创建逻辑整块保留，改回 `true` 即恢复。
- **2026-12-02 同日二轮：门要两侧各一个圆点**。业主：「门去掉文字，但是没有这个交互可用的白点，
  如果是陷进门里头的话，就在门的两边一边放一个。」
  - 旧锚点沿用退役的 `DoorPrompt` 位置（离地 3.12 m），正好埋进门楣上方那段墙 —— 节点在、
    `visible=true`、快照全对，画面什么都没有。**这是「看不到白点」的真正成因。**
  - 现在 `RoomDoor3D` 沿门法线在两侧各给一个锚点：高度 `1.5 m`、偏距 `0.55 m`
    （`DOT_SIDE_HEIGHT_M` / `DOT_SIDE_OFFSET_M`）。门板关着时恰好挡在两点之间，
    玩家从哪一侧过来就只看得见自己这侧那个。
  - 一个 provider 可以有多份锚点：实现可选接口 `get_interaction_dot_anchors() -> Array[Vector3]`
    即可，控制器按表逐个建点；没实现就退回单锚点 `get_interaction_dot_anchor()`，行为逐字不变。

#### UI-45 地面掉落物 3D 悬浮标签与检视卡（`GroundLootPickup3D` UI）
- **场景与脚本**：`src/world3d/GroundLootPickup3D.gd`
- **账本 ID**：`UI-WORLD-LOOT-LABEL`
- **层级**：3D 世界空间 `Label3D` / 屏幕投影
- **设计契约**：地面物资上方悬浮品质色光柱与物品名称标签；当玩家准星指向或走近地面武器时，可对比显示该武器的品质与核心词条。
- **2026-12-02 业主口径修订**：「这个文字还在啊 帮我移除掉。」
  ⇒ 地面掉落物头顶的物品名标签**整块不再创建**（`LABEL_DISPLAY_POLICY = "none"`）。
  只关名字，物品模型、品质着色底光、货币分档缩放、拾取/飞行/距离判定全部照旧。
  `should_show_name_label_for()` 仍是唯一真源，验收按它现算期望值，改回 `"all"` 即恢复。

#### UI-46 敌人头顶 3D 血条与 AI 警戒感叹号（`Enemy3D` World UI）
- **场景与脚本**：`src/world3d/Enemy3D.gd` + `src/world3d/BaseFacility3D.gd`
- **账本 ID**：`UI-WORLD-ENEMY-STATUS`
- **设计契约**：
  - 普通怪/精英怪受伤后在头顶显示精简 3D 血条；
  - 当怪物从休眠/巡逻态感知到玩家声音或手电光照进入惊觉态时，头顶弹出高对比红色 `!` / 黄色 `?` 警戒标识；
  - 99F 基地设施（`BaseFacility3D`）头顶常驻悬浮设施功能名称牌（如 `【枪械工坊】`、`【个人仓库】`、`【出发终端】`）。

---

### 4.7 域七：跨平台输入与后处理覆盖层（2 项）

#### UI-47 移动端虚拟双摇杆与触控层（`MobileInput`）
- **场景与脚本**：Autoload `scenes/MobileInput.tscn` + `src/ui/MobileInput.gd`
- **账本 ID**：`UI-OVERLAY-MOBILE-INPUT`
- **层级**：`CanvasLayer (layer = 128)`
- **功能**：在触屏设备或开启触控模拟时自动显现：左下角虚拟移动摇杆，右下角瞄准/射击双摇杆及换弹、翻滚、交互、技能快捷触控圆钮；在打开任何全屏菜单时自动隐藏让出触控区。

#### UI-48 全屏胶片颗粒与暗部色调后处理层（`PostfxOverlay`）
- **场景与脚本**：`src/postfx/PostfxOverlay.gd`
- **账本 ID**：*归属后处理系统（参见 `13.1_技术施工_画质设置与后处理.md`）*
- **层级**：`CanvasLayer (layer = 90)`，`mouse_filter = IGNORE`
- **功能**：在 3D 画面之上、主 HUD（若挂载于更高 CanvasLayer）之下叠加动态胶片噪点（Grain）与暗部冷紫/青色偏移，强化废土阴冷质感。

---

### 4.8 域八：训练场与开发者调试 UI（3 项补充建档）

| 编号 | 界面名称 | 脚本路径 | 层级 / 快捷键 | 职责说明 |
|---|---|---|---|---|
| **DEV-01** | 独立训练场命运卡组装台 (`TrainingFateBenchPanel`) | `src/training3d/TrainingFateBenchPanel.gd` | `CanvasLayer (60)` / 训练场常驻 | 全量免费点选、正逆位切换与沙盒装配；复用构建板只读投影，不收正式金币，不把训练能力移入正式购买池 |
| **DEV-02** | 实时性能与热管理监控器 (`PerformanceOverlay`) | `src/ui/PerformanceOverlay.gd` | `$HUD (z=2100)` / 按键 `0` | 实时显示 FPS、Frame Time、Draw Calls、VRAM、活动敌人数与房间流送状态 |
| **DEV-03** | 手电/雾气/后处理实时调参台 (`FlashlightColorTweaker`) | `src/player3d/FlashlightColorTweaker.gd` | `$HUD (z=2100)` / 按键 `P` | 实时拖动滑块调节手电色温、环境光、雾浓度、胶片颗粒并支持一键写盘保存预设 |

---

## 5. 全界面总览速查表（Master Matrix）

| 序号 | 界面代号 | 界面中文名 | 脚本 / 场景入口 | 层级 (`Layer` / `z`) | 美术风格轨 | 手柄焦点 | 账本状态 |
|---|---|---|---|---|---|---|---|
| 01 | `StartupLoadingScreen` | 冷启动分阶段加载页 | `scenes/StartupLoadingScreen.gd` | `L:128` | 棱镜线框 | 无交互 | 待补录 |
| 02 | `ExpeditionLoadingScreen` | 远征黑白剪影读取页 | `scenes/ExpeditionLoadingScreen.gd` | `L:220` | 棱镜线框(深墨底+白线) | 无交互 | 待补录 |
| 03 | `IrisTransition` | 全局光圈开合过场遮罩 | `src/ui/IrisTransition.gd` | `L:240` | 噪声光圈 Shader | 无交互 | 待补录 |
| 04 | `MainEntryScreen3D` | 3D 实景主页面菜单 | `src/ui/main_entry/MainEntryScreen3D.gd` | `L:110` | 棱镜线框 | 已接入 | `UI-SCREEN-MAIN-MENU` |
| 05 | `OpeningMovieScreen3D` | 新档开场影片播放层 | `src/ui/main_entry/OpeningMovieScreen3D.gd` | `L:110` | 棱镜线框(影院黑底保留) | 任意键跳过 | 待补录 |
| 06 | `ReferenceCombatHUD` | 战局主战斗 HUD | `src/world3d/Dungeon3D.gd` + `HUDPresenter3D.gd` | `L:1 / z:100` | 棱镜线框(无背板) | 键位直达 | `UI-SCREEN-HUD` |
| 07 | `TowerBaseCurrencyHUD` | 基地金币读数（电芯下一行） | `src/world3d/TowerDescent3D.gd` | `L:100 体系内` | 棱镜线框(无背板) | 纯展示 | 归属 HUD |
| 08 | `WorldDateTimeHUD` | 权威世界时间读数栏 | `src/world3d/TowerDescent3D.gd` | `L:1 / z:100` | 棱镜线框(无背板) | 纯展示 | 归属 HUD |
| 09 | `HudReloadRing` | 角色身侧换弹进度环 | `src/ui/HudReloadRing.gd` | `L:1 / z:0` | 战术矢量圆环 | 纯展示 | 归属 HUD |
| 10 | `EncounterCountdownRing` | 遭遇事件倒计时圆环 | `src/ui/EncounterCountdownRing.gd` | `L:1 / z:120` | 战术刻度圆环 | 纯展示 | 归属 HUD |
| 11 | `OffscreenEnemyIndicator3D` | 屏外激活怪物红箭头 | `src/ui/OffscreenEnemyIndicator3D.gd` | `L:1 / z:110` | 战术警示矢量 | 纯展示 | 归属 HUD |
| 12 | `BossHUD3D` | 首领战顶栏双层血条 | `src/world3d/Dungeon3D.gd` | `L:1 / z:210` | 棱镜线框(危险红线) | 纯展示 | 归属 HUD |
| 13 | `LowHealthVignette` | 濒死全屏暗红脉冲遮罩 | `src/world3d/Dungeon3D.gd` | `L:1 / z:220` | 氛围暗角遮罩 | 纯展示 | 归属 HUD |
| 14 | `DungeonMinimap3D` | 局部雷达小地图(后台态) | `src/ui/DungeonMinimap3D.gd` | `L:1 / z:105` | 矢量拓扑 | 纯展示 | `UI-WIDGET-MINIMAP` |
| 15 | `InteractionPromptPanel` | 交互按键上下文提示 | `src/world3d/Dungeon3D.gd` | `L:1 / z:0` | 棱镜线框(无背板) | 纯展示 | 归属 HUD |
| 16 | `ExtractionProgressPanel` | 撤离信标驻留读条栏 | `src/world3d/Dungeon3D.gd` | `L:1 / z:0` | 棱镜线框(无背板) | 纯展示 | 归属 HUD |
| 17 | `RunOutcomePanel` | 战局撤离/失败结算板 | `src/world3d/Dungeon3D.gd` | `L:1 / z:0` | 棱镜线框 | 已接入 | `UI-MODAL-EXTRACTION-RESULT` |
| 18 | `InventoryUI` | 棋盘式包裹与装备主界面 | `src/ui/InventoryUI.gd` | `L:1 / z:350` | 棱镜线框(**仅样式**) | 已接入 | `UI-SCREEN-INVENTORY-3D` |
| 19 | `ItemModelIcon3D` | 3D 物品实时正交图标组件 | `src/ui/ItemModelIcon3D.gd` | 子视口组件 | 3D 实物同源 | 组件级 | 待补录 |
| 20 | `WeaponPresentationPage3D` | K 键枪械全息构建页 | `src/ui/WeaponAssemblyTreePanel.gd` | `L:1 / z:420` | 棱镜基础+局部全息许可 | 安全收起/卡巢焦点 | `UI-WEAPON-BUILD-BOARD` r27 |
| 21 | `WorkbenchPanel` | 局内武器改造台（5×5 炼金盘） | `src/ui/WorkbenchPanel.gd` | `L:1 / 模态` | 棱镜线框(双语) | 已接入 | 待补录 |
| 22 | `MerchantUI` | 局内流浪拾荒商界面 | `src/ui/MerchantUI.gd` | `L:1 / 模态` | 棱镜线框 | 已接入 | `UI-MODAL-MERCHANT` |
| 23 | `DoorFateOverlay3D` | 命运pickup全息购卡（三卡上/board下） | `Dungeon3D.gd` + `FateHologramPresentation.gd` | `L:1 / z:900` | 棱镜基础+局部全息许可 | 星星默认否/安全退出 | `UI-FATE-HOLOGRAM-PRESENTATION` r28；既有FATE-DRAW保留 |
| 24 | `FateSourceSelectionPanel` | 命运卡赋能目标选择框 | `src/ui/FateSourceSelectionPanel.gd` | `L:1 / z:910` | 棱镜线框+3D图标 | 数字键/焦点 | 待补录 |
| 25 | `FateCardFeedback` | 命运卡生效顶栏横幅 | `src/ui/FateCardFeedback.gd` | `L:1 / 浮层` | 棱镜线框(单线闪) | 纯展示 | 归属命运卡 |
| 26 | `ExploredFloorMapOverlay` | M 键全屏战术大地图 | `src/world3d/Dungeon3D.gd` | `L:1 / z:850` | 棱镜线框(矢量) | ESC/关闭钮 | 待补录 |
| — | `CharacterTalentPanel` | Y 键角色天赋页 | `src/ui/CharacterTalentPanel.gd` | `L:1 / z:420` | 棱镜线框；仅中央成长网保留全息 | 默认聚焦关闭钮 | 沿用 `TALENT-PROGRESSION`，不新增账本登记 |
| 27 | `TowerElevatorOverlay` | 塔楼电梯选层面板 | `src/world3d/TowerDescent3D.gd` | `L:1 / z:0` | 棱镜线框 | `UiMenuFocus` | 待补录 |
| 28 | `InitialLoopRetreatWarning` | 98F 撤退回城确认框 | `src/world3d/TowerDescent3D.gd` | `L:1 / z:930` | 棱镜线框(警告琥珀) | 已接入 | 待补录 |
| 29 | `SegmentAirlockWarning` | 跨区段隔离间确认框 | `src/world3d/TowerDescent3D.gd` | `L:1 / z:960` | 棱镜线框 | 已接入 | 待补录 |
| 30 | `ExpeditionExitWarning` | 远征中途退出警告框 | `src/world3d/TowerDescent3D.gd` | `L:1 / z:930` | 棱镜线框(危险红) | 已接入 | 待补录 |
| 31 | `DeathConfirmationDialog` | 阵亡结算返回基地确认框 | `src/world3d/Dungeon3D.gd` | `L:1 / z:950` | 棱镜线框(危险红) | 自动抓焦点 | `UI-MODAL-DEATH-SETTLEMENT` |
| 32 | `PauseMenu3D` | ESC 暂停与画质/操作设置 | `src/ui/PauseMenu3D.gd` | 动态顶层 | 棱镜线框 | 完整支持 | `UI-SCREEN-PAUSE-3D` |
| 33 | `RogueMapSelectMenu` | 出发选关与 3D 全息沙盘 | `scenes/RogueMapSelectMenu.gd` | `L:100` | 棱镜线框+3D全息(**3D段不动**) | `UiMenuFocus` | `UI-SCREEN-LEVEL-SELECT` |
| 34 | `WardrobeMenu3D` | 基地 3D 角色衣柜换装 | `src/ui/wardrobe/WardrobeMenu3D.gd` | `L:120` | 棱镜线框+3D实景 | 已接入 | 待补录 |
| 35 | `VaultMenu` | 基地个人保险库(大仓库) | `src/ui/VaultMenu.gd` | `L:100` | 棱镜线框(**仅样式**) | `UiMenuFocus` | `UI-SCREEN-BASE-VAULT` |
| 36 | `BaseVendingMenu` | 基地自动售货机商店 | `src/ui/BaseVendingMenu.gd` | `L:100` | 棱镜线框(**仅样式**) | `UiMenuFocus` | 待补录 |
| 37 | `WorkshopMenu` | 基地枪械工坊界面 | `src/ui/WorkshopMenu.gd` | `L:100` | 棱镜线框(双语) | `UiMenuFocus` | `UI-SCREEN-BASE-WORKSHOP` |
| 38 | `BaseRecoveryMenu` | 基地状态恢复终端 | `src/ui/BaseRecoveryMenu.gd` | `L:100` | 棱镜线框 | `UiMenuFocus` | `UI-MODAL-BASE-RECOVERY` |
| 39 | `MonsterArchiveMenu` | 怪物生态图鉴界面 | `src/ui/MonsterArchiveMenu.gd` | `L:100` | 棱镜线框 | `UiMenuFocus` | `UI-SCREEN-MONSTER-ARCHIVE` |
| 40 | `FateCardCollectionMenu` | 命运塔罗牌组全图鉴 | `src/ui/FateCardCollectionMenu.gd` | `L:100` | 棱镜线框+塔罗图集 | `UiMenuFocus` | `UI-SCREEN-FATE-COLLECTION` |
| 41 | `DivinationMenu` | 基地塔罗占卜屋界面 | `src/ui/DivinationMenu.gd` | `L:100` | 棱镜线框 | `UiMenuFocus` | `UI-MODAL-DIVINATION` |
| 42 | `DialogueUI` | 底栏叙事打字机对话系统 | `src/ui/dialogue/DialogueUI.gd` | `L:100` | 棱镜线框底栏 | `UiMenuFocus` | `UI-OVERLAY-DIALOGUE` |
| 43 | `SpeechBubble3D` | 3D 角色头顶实景漫画气泡 | `src/ui/bubble/SpeechBubble3D.gd` | `3D Billboard` | 白底黑边漫画风 | 穿透不抢焦 | `UI-WORLD-SPEECH-BUBBLE` |
| 44 | `InteractionDot3D` | 3D 交互白点与读条环 | `src/ui/InteractionDot3D.gd` | `屏幕投影` | 极简呼吸白点 | 纯展示 | `UI-WORLD-INTERACTION-DOT` |
| 45 | `GroundLootPickup3D` | 地面掉落物悬浮名牌 | `src/world3d/GroundLootPickup3D.gd` | `3D Label3D` | 品质色高对比 | 纯展示 | `UI-WORLD-LOOT-LABEL` |
| 46 | `Enemy3D World UI` | 敌人头顶血条与警戒感叹号 | `src/world3d/Enemy3D.gd` | `3D Billboard` | 战术红/黄高对比 | 纯展示 | `UI-WORLD-ENEMY-STATUS` |
| 47 | `MobileInput` | 移动端虚拟双摇杆触控层 | `src/ui/MobileInput.gd` | `L:128` | 半透明矢量摇杆 | 触控专属 | `UI-OVERLAY-MOBILE-INPUT` |
| 48 | `TrainingFateBenchPanel` | 训练场命运卡与武器测试台 | `src/training3d/TrainingFateBenchPanel.gd` | `L:60` | 霓虹战术侧边栏 | 键鼠点选 | 测试专用 |

---

## 6. 后续 UI/UX 迭代路线图（Actionable Roadmap）

基于本次四维评估与全界面盘点，后续 UI/UX 工程按优先级推进以下 4 项收敛工作（**2026-10-17 状态已更新**）：

1. **P0 · 手柄焦点与快捷交互补齐**：
   - ~~为 `TowerElevatorOverlay`（电梯选层）与 `ExpeditionExitWarning`（远征退出确认）补齐 `UiMenuFocus.bind()`~~ → **前一项已修**：`TowerDescent3D._open_elevator_panel()` 现已补 `UiMenuFocus.ensure_focus(_elevator_overlay)`；`ExpeditionExitWarning` 与另两处确认框本就各自 `grab_focus()` 到取消钮（复核后速查表已更正）。
   - 在 `InventoryUI`、`VaultMenu`、`BaseVendingMenu` 中增加 `Shift + 左键` 快速跨容器转移物品与 `右键上下文菜单`。**（待做）**
2. **P1 · 视觉风格收编（消除“三代同堂”）** → **✅ 已完成（2026-10-17）**：
   - ~~MerchantUI 统一到柔和深蓝仓储风~~ → 实际做法改为**全部并入第三轨棱镜线框**（规范 §5.10）。柔和深蓝仓储风作为独立轨道**已取消**，其承载的包裹 / 装备 / 仓库改走窄口径工具并入棱镜（只改外观，布局与功能零改动）。
   - ~~`BaseRecoveryMenu` / `DivinationMenu` / `TowerElevatorOverlay` 接入 `apply_tactical_tree()` + `NeonFrameControl`~~ → `apply_tactical_tree` 已**无任何调用者**，禁止新增；这些界面已改走棱镜 `apply_prism_tree` + 模态外框四角括号。
   - **验收与取证（2026-10-17 完成）**：19 场景批次 12 通过 / 7 失败；把 34 个改动文件整体收起后对同一批 7 个失败场景重跑，得到**逐字一致的失败清单**；最终代码（含基地 HUD 修补）再跑一次，三项结果完全一致 ⇒ 0 回归（明细见规范 §8.1）。实机截图 20 张（编号 11–30）落在 `outputs/prism_ui_redesign_20261016/`，索引见规范 §9.3。
   - **本批实机揪出的一处静默漏改**：基地常驻 HUD 的收口因 `get_node_or_null("HUD") as Control`（`HUD` 实为 `CanvasLayer`）静默变空操作，代码看着改过、截图里还是旧卡片 —— 已修，并记入规范 §11。
3. **P1 · 基地二级菜单开闭动效与数字滚动**：
   - 在 `UIStyleFactory` 或 `UIFX` 中封装统一的 `open_modal_animated(panel)`（`0.14s` 缩放 `0.96 → 1.0` + Alpha 淡入），接入全部基地 `layer = 100` 菜单。
     现状：`UIFX.pop_in_modal` 已是统一口径（**刻意去回弹**，见规范 §6），各基地菜单已在接入。
   - 为金币与结算读数增加 `0.25s` 数字插值滚动反馈。**（待做）**
4. **P2 · UI 资产账本（`ShellStorm2_UI账本_v001.xlsx`）同步扩编**：
   - 按 `06-character-ledger` / `shellstorm2-asset-ledger-row-authoring` 规范，将上表中标注“待补录”的正式玩家可见界面（如 `BaseVendingMenu`、`WardrobeMenu3D`、`ExpeditionLoadingScreen` 等）分批登记入库。**（其他条目待做；2026-11-16共享构建板与购卡全息表现已分别登记r27/r28，不再沿用K页待补录建议ID）**
5. **P2 · 待清理死代码（本批遗留）**：
   - `src/ui/NeonFrameControl.gd` 已无调用者（`Dungeon3D` 侧 `_add_neon_frame` 与其常量均已删除）；
   - `UIStyleFactory.apply_tactical_tree()` 已无调用者，保留作历史对照。
     两者在下一轮清理窗口一并移除（见规范 §10.2 / §11）。
