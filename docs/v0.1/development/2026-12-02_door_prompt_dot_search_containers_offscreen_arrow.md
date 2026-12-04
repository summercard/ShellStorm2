# 2026-12-02 门提示改纯圆点 / 关卡可搜索容器撤除 / 屏幕外怪物箭头隐藏 / 掉落物名牌撤销 / 门两侧双圆点 / 怪物照明文字停建

## 业主口径（原文，按到达顺序）

1. 「怪物血条我去掉了，然后帮我把前面的 亮暗 收到光纤影响的文字也去掉」
   —— 指门上方那块随房间明暗变化的按键文字（`(e) 开启…`），下一轮被明确成「改成圆点」。
2. 「所有门的交互，这个文字都去掉，改成门前一个圆点（宝箱交互的 ui 提示方式）直接使用即可。
   然后关卡种，可搜索的组件物体，全部去掉。」
3. 「怪物提示箭头也隐藏。」
4. 「这个文字还在啊 帮我移除掉。」（截图里用绿框圈了 4 处**地面掉落物上方**的位置）
5. 「对应的设计文档也需要更新。」

## 1. 门的交互提示：只剩圆点，不再画字

| 项 | 值 |
|---|---|
| 开关 | `InteractionDot3D.SHOW_KEY_HINT = false` |
| 影响面 | 所有走常驻圆点的交互：门、可搜索容器、撤离信标、灯开关、梯子…… |
| 不受影响 | 基地设施（`BaseFacility3D`）与 NPC 走各自的**黄字**提示牌，本来就不挂圆点 |
| 数据保留 | `get_snapshot().action_verb` 仍从 prompt 抽词；`key_hint_visible` 恒 false |

**为什么关这里就够**：门的交互根本不是 `RoomDoor3D` 自己实现的 —— 它不在
`interaction_provider_3d` 组里。`Dungeon3D.get_interaction_candidate()` 统一路由「最近的那扇门」，
圆点也挂在 `Dungeon3D` 这个 provider 上（`get_interaction_dot_anchor()` 取候选门的位置）。
所以门上方那句 `(e) 开启通道` 就是圆点的按键牌；关掉 `SHOW_KEY_HINT`，门上就只剩一个白点，
形态与宝箱完全一致。

**`RoomDoor3D._prompt` 不再需要显示**：它在上一轮已退役为纯文案载体
（`set_prompt_visible()` 是空实现，`_prompt.visible = false` 永不翻），本轮不改它 ——
`get_interaction_prompt_text()` 仍被多枚探针读取，删了会断验收。

**恢复**：把 `SHOW_KEY_HINT` 改回 `true`。整套按键牌代码（懒创建、聚焦淡入、读条时收起）一行未删。

## 2. 关卡可搜索容器：整类不再生成

`DungeonRoom3D.SEARCH_CONTAINERS_ENABLED = false`，叠在原有 `search_facilities_enabled`
（关卡级「能不能搜」）之上：

```gdscript
var is_search := SEARCH_CONTAINERS_ENABLED and search_facilities_enabled and _rng.randf() < 0.5
```

- 家具循环仍按 `prop_count` 摆件，但只用 `FURNITURE_SCENE`（普通陈设），不再实例化
  `SEARCH_SCENE`（`prp_search_container_root_top3d.tscn`）。
- 因此 `searchable_prop_3d` 组为空，可搜容器也不进 `interaction_provider_3d`，不会再有圆点。

**⚠ 玩法副作用（必须知道）**：搜索容器是局内物资来源之一，撤除后**搜索产出归零**。
宝箱（`TreasureChest3D`，走 `chest_placements`）、地面掉落、商人补给都还在，但「翻柜子找东西」
这条链路在本版本没有产出方。若后续发现经济过紧，先把 `SEARCH_CONTAINERS_ENABLED` 改回
`true`，再考虑按关卡用 `search_facilities_enabled` 收窄。

**与 `procedural_furniture_enabled` 的分工**：后者是「家具整批不生成（含可搜容器）」，
本轮没有动它，房间该有的柜子箱子照旧摆。

## 3. 屏幕外怪物箭头隐藏

`Dungeon3D.OFFSCREEN_ENEMY_INDICATOR_ENABLED = false`，在
`_install_offscreen_enemy_indicator()` 第一行直接 return —— **不建节点**，而不是建了再
`visible = false`。后者每帧仍在算投影、仍占 HUD 子节点，只是看不见。

- 取数口 `_get_offscreen_enemy_positions()` 与 `OFFSCREEN_INDICATOR_RANGE_M` 一行未改，
  仍是「谁算目标」的唯一真源（验收继续测它）。
- 恢复：常量改回 `true`。

## 4. 地面掉落物名牌撤销（第二张截图那批"还留着的文字"）

业主第二轮把 4 处圈在**地面掉落物上方**。那 4 个位置没有任何 UI 元素，只有一小团
糊住的白/蓝像素 —— 那是 `GroundLootPickup3D` 的 `LootLabel`（`LABEL_PIXEL_SIZE = 0.010`，
俯视远距离下每字只有几像素高，缩略后就是一个色斑）。

| 项 | 值 |
|---|---|
| 开关 | `GroundLootPickup3D.LABEL_DISPLAY_POLICY = "none"` |
| 生效点 | `_build_visual()` 里 `_should_show_name_label()` 为 false 时 `return`，`_label` 保持 null |
| 只关名字 | 模型、品质着色底光、货币分档缩放、拾取/飞行/旋转/距离判定全部照旧 |
| 空判 | 所有 `_label.xxx` 调用点（258 / 290 / 341 / 356 行）原本就判空，未新增分支 |
| 真源 | `should_show_name_label_for()` 未改；`verify_reward_ground_handoff`、`verify_3d_combat_progression_flow` 都按它现算期望值 |

**这是第三次反转**（10-10 `no_currency` → 10-10 `none` → 10-15 `all` → **12-02 `none`**）。
五处注释里的沿革已全部重写，新增第 ④ 条，避免下次又当成新需求重做一遍。

**与 2026-10-18 品质口径的关系**：「掉落地面物必须能看出品质」没有撤销，撤的只是
「名牌写字」这一种表达方式；品质仍由模型材质与底光体现。`WeaponDropGrade.label_for()` /
`label_tint_for()` 一行未删。

## 5. 设计文档同步

| 文档 | 改了什么 |
|---|---|
| `design/UI与UX全局设计及全界面清单.md` · UI-44 | 增加 2026-12-02 口径：圆点下的 `(e) 功能词` 按键牌全场不显示，只剩白点 |
| `design/UI与UX全局设计及全界面清单.md` · UI-45 | 增加 2026-12-02 口径：地面掉落物名牌整块不再创建 |
| `design/对话与战斗信息呈现设计.md` · 屏幕外怪物指示箭头 | 章节开头加「当前状态：隐藏」，整节契约保留；验收两条改成新口径 |
| `design/战斗奖励与物品流转设计.md` · 表现层口径 | 宝箱交互行补全场统一「只剩圆点」 |
| `design/战斗奖励与物品流转设计.md` · 新增小节 | 另立「地面掉落物名牌撤销（2026-12-02）」，写清覆盖关系与沿革 |
| `05_技术施工_关卡生成与爬楼.md` · §3.0 / 交互协议 / 构件表 / 清单 | 可搜索容器整类停止生成；世界提示只剩圆点；传送口去掉「(e) 进入暗门」字样 |

## 6. 门两侧双圆点（第三轮：文字没了，但白点也看不见）

业主原话：「门去掉文字，但是没有这个交互可用的白点，如果是陷进门里头的话，就在门的两边一边放一个。」

**根因**：`RoomDoor3D.get_interaction_dot_anchor()` 一直沿用已退役 `DoorPrompt` 的位置 ——
`(0, 门高 2.5 + 0.62, 0)`，即**离地 3.12 m、正落在门楣上方那段墙里**。圆盘开深度测试，
于是整块被墙体吃掉：节点在、`visible=true`、`get_snapshot()` 数值全对，画面上什么都没有。
（`SecretDoor3D` 早就改成了 `(0, 1.5, -0.35)` 的单侧锚点，`RoomDoor3D` 漏了这一步。）

| 项 | 值 |
|---|---|
| 高度 | `RoomDoor3D.DOT_SIDE_HEIGHT_M = 1.5`（与 `SecretDoor3D.DOT_ANCHOR_LOCAL` 同档） |
| 偏距 | `RoomDoor3D.DOT_SIDE_OFFSET_M = 0.55`（> 墙半厚 0.14 + 门板半厚 0.09） |
| 轴向 | 节点局部 ±Z = 门法线（north/south 门 `rotation.y = 0`；east/west 门整体转 90°） |
| 数量 | 两侧各一个；门板关着时正好挡在两点之间，只看得见自己这侧那个 |
| 控制器 | 新增可选接口 `get_interaction_dot_anchors() -> Array[Vector3]`；键 = `provider_id:anchor_index` |
| 兼容 | 未实现多锚点的 provider 退回 `get_interaction_dot_anchor()`，行为逐字不变 |
| 路由 | 门不是独立 provider，两侧锚点经 `Dungeon3D.get_interaction_dot_anchors()` 透传（同一处单帧缓存） |

**为什么不用「一个锚点贴近门口」**：门是静态碰撞体 + 门板，单点在任一时刻必然有一半被门板或
门楣挡掉。两个点各贴一侧，才是「从哪边来都看得见」。

**为什么不复用 `_status_indicator` 的位置**：那是门顶状态灯，仍在门框上沿，同样是墙里。

## 7. 怪物头顶「亮 / 暗 / 太阳」文字停建（第四轮）

业主原话：「灯光找（照）过去的那个『亮』还在。」

**这才是第一轮那句「亮暗受光线影响的文字」的本体**，当轮只改了门上的提示牌，漏了这块。

| 项 | 值 |
|---|---|
| 开关 | `Enemy3D.OVERHEAD_ILLUMINATION_TEXT_VISIBLE = false` |
| 节点 | `OverheadHealthBar/IlluminationStatusText`（手电照到「亮」/ 没照到「暗」/ 日照「太阳」） |
| 做法 | 整块不创建，不是 `visible = false` —— 每只怪少一个 Label3D，怪多时是实打实开销 |
| 安全 | `_update_illumination_status_text()` 首行判空返回；两条调用点（`_on_self_health_changed` / `_redraw_overhead_health_bar`）都不报错 |
| 不动的 | 照明态判定、移动 ×0.40 / 攻击 ×1.00、日照 2% max-HP 持续伤害、仇恨与潜行规则 |
| 领域态保留 | `get_state_snapshot().illumination_ui_text` 仍由 `_illumination_ui_text()` 现算 |
| 新增查询 | `illumination_status_text_visible`（当前恒 false），与领域态分离 |

**为什么要区分两个字段**：`illumination_ui_text` 是「这只怪此刻算亮还是暗」，是玩法输入；
`illumination_status_text_visible` 是「那颗文字有没有画出来」。把前者也关掉等于毁掉光照玩法，
所以只关后者。旧字段 `illumination_ui_before_health_bar` 保留语义不变（同后者的值）。

## 验收

| 项 | 结果 |
|---|---|
| `python3 scripts/check_level_decoupling.py` | exit 0，0 violation |
| `python3 scripts/check_documentation_contracts.py` | exit 1，11 条**既有**断链（`2026-11-18_enchant_hit_feedback.md` 等），本轮未新增 |
| `verify_interaction_dot_presentation` | exit 0，`INTERACTION_DOT_PRESENTATION_OK`（含新增 ⑪ 门两侧锚点 / ⑫ 多锚点建点 / 门碰撞盒排除断言） |
| `verify_tower_descent_flow` | exit 0（可搜容器新断言「必须为 0」通过） |
| `probe_expedition03_furnishing` | exit 0，全部房间 `searchable=0` |
| `verify_reward_ground_handoff` | exit 0，`REWARD_GROUND_HANDOFF_OK`（名牌策略按真源现算，未受影响） |
| `verify_3d_combat_progression_flow` | exit 0，`3D_COMBAT_PROGRESSION_FLOW_OK` |
| `verify_monster_ai_light_effects` | exit 0，`MONSTER_AI_LIGHT_EFFECTS_OK`（改的是断言口径：从「文字挂着且写着暗」改为「文字必须不存在，领域态仍为暗」） |
| `verify_offscreen_enemy_indicator` | exit 1，但红项与本节无关：「视口尺寸不是 1280×720（实测 1280×1280）」「右侧目标没贴右边缘」「没有找到任何已进入房间的活怪」——前两条是 headless 窗口尺寸导致的坐标断言失效，第三条是刷怪环境没起来。**「战局仍安装了箭头层」这条没有报错**，即隐藏口径成立 |
| 全量套件 / 真实渲染目视 | 未跑 |

**随改动同步的验收契约**（旧断言的目标设计已被业主推翻，改成新口径，不是放宽）：

- `verify_interaction_dot_presentation`：聚焦点不再要求 `(e) 搜索` 文案，改为断言按键牌**不出现**；
  新增 ⑪ 门两侧锚点（两个、落在门洞 0.6~2.4 m、对称、单锚点接口与 `[0]` 同值）与
  ⑫ 多锚点 provider 真的建出两个圆点且各在自己的锚点上。
- `probe_interaction_dot_visual`：`EXPECTED_FOCUS_KEY_HINT` 改为空串。
- `verify_tower_descent_flow` / `verify_full_3d_game_flow`：可搜容器从「每层至少 1 个」
  改为「必须为 0」。
- `verify_offscreen_enemy_indicator*`：先断言战局**没有**装箭头层；视觉探针自己往 HUD 挂一个
  实例继续验绘制代码（绘制能力不能因为隐藏就悄悄坏掉）。
