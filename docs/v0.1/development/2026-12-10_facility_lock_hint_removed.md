# 去掉设施头顶的锁定原因文案

**日期**：2026-12-10
**域**：BASE-FACILITY / UI-HUD
**状态**：`development`（探针通过；真机目视待业主确认）

## 1. 业主诉求

业主在 99F 归航基地截图圈出一行字：

> 远征情报室已锁定 · 击败首个Boss后开启

要求「这个提示去掉。不用这个字。」

## 2. 真身定位（不是 HUD，是世界空间 Label3D）

这段文字的唯一数据源是 `BaseFacilityService.get_snapshot()` 的
`availability_reason`（`src/base/BaseFacilityService.gd:60`）。全项目只有 4 处读它：

| 位置 | 载体 | 是否上屏 |
| --- | --- | --- |
| `BaseFacility3D.apply_snapshot()` | `PromptLabel`（Label3D，字号 50） | **是** ← 截图那条 |
| `BaseWorld3D._on_facility_activated()` | `status_label` | 旧兼容基地，不在 99F |
| `TowerDescent3D._open_facility_menu()` | `status_label` | 否：`info_panel.visible = false`（2026-09-28 起） |
| `TowerDescent3D` 另一处 | `status_label` | 同上 |

用一次性探针加载 `scenes/TowerDescent3D.tscn` 遍历全部 `Label` / `Label3D`，
命中路径唯一：

```
.../Blocks/Base/facility/Art/场景装饰_可自由增删/
  BlenderV021剩余非门非墙设施/51_圆形全息设备平台_资产包/PromptLabel
  type=Label3D global=(5.0, -9.15, 3.27)  text=远征情报室已锁定 · 击败首个Boss后开启
```

`global` 就在平台正上方，正对镜头 —— 与截图位置一致。**注意它不是 HUD**，
所以调 HUD 面板可见性、改 `status_label` 都无效。

## 3. 修法

新增快照字段 `prompt_suppressed`（结构化开关，不按字符串匹配文案）：

| 生产者 | 场景 | 值 |
| --- | --- | --- |
| `BaseFacilityService.get_snapshot()` 缺省 | 全部设施 | `false` |
| `mission_operations` 未解锁 | 进度未达成（长期） | `true` |
| 总电源关闭 | 断电（玩家当场可处理） | 强制 `false` |

`BaseFacility3D.apply_snapshot()` 三段：

```
可用        → "[E] 打开 XXX"
不可用 + suppressed → ""（不写锁定原因）
其余不可用  → availability_reason（断电等运行态原因照旧上屏）
```

配套两处必须一起改，否则会留下空牌子或断掉交互提示：

- 抽出 `_apply_prompt_visibility()`，可见性判据统一为
  **「聚焦 + 玩家在范围内 + 有字」**。原实现只在 `set_interaction_focus()`
  里判前两项，文字被清空后不会立刻隐藏。
- `set_interaction_focus()` / `_on_body_exited()` 都改走它，新增 `_prompt_focused`
  状态（原来只有局部入参）。

**原因数据不删**：`_snapshot["availability_reason"]` 照旧维护，
`get_snapshot()` 可读；只禁止世界空间 Label3D 显示。`get_interaction_candidate()`
的 `prompt` 字段在屏蔽态下返回空串（原来回落 `"[E] 使用 %s"`，那是错的）。

**为什么不用字符串判断**：条件写 `reason.contains("已锁定")` 看起来省事，但文案一改
（这里已经改过三轮）屏蔽就静默失效，而且断电原因也带"锁定"字样时会被误伤。
开关放在数据侧，渲染侧只认布尔 —— 两端各自能单独验收。

## 4. 验收

| 用例 | 结果 |
| --- | --- |
| `probe_base_facility_label_presentation`（8 设施） | exit 0，`OK: 8 facilities` |
| `verify_central_expedition_hologram_facility` | exit 0，`lock_and_power=verified` |
| `verify_hologram_unlock` | exit 0，`HOLOGRAM_UNLOCK_OK` |
| `verify_base_facility_interaction_zones` | exit 0，交互区不变 |
| `scripts/check_documentation_contracts.py` | exit 0，新增断链 0 |

两条**旧断言被业主指令推翻**，已按新契约改写（不是放宽）：

`probe_base_facility_label_presentation`
- 原：「聚焦后提示牌必须出现」（对所有设施无条件）。
- 新：按快照 `prompt_suppressed` 分两路 —— 屏蔽态断言
  **不可见 / 空文本 / `availability_reason` 非空**（三条，比原来更严）。

`verify_central_expedition_hologram_facility`
- 原：「候选 prompt 含『远征情报室已锁定』且含『击败首个Boss』」+
  「聚焦时提示牌可见且文字等于 prompt」。
- 新：候选 prompt 为空、提示牌不可见且空文本、**快照里 `availability_reason`
  仍含「击败首个Boss」**（防"只删显示顺便把数据删了"）。

一次性定位探针（已删除，不进工程）：加载 `scenes/TowerDescent3D.tscn` 遍历全部
`Label` / `Label3D`，修复前唯一命中
`…/51_圆形全息设备平台_资产包/PromptLabel`，修复后不再出现在命中列表。

## 5. 影响面与遗留

- 其他 7 个设施行为逐字不变：可用时仍显示 `[E] 打开/进入/查看 XXX`。
- **断电提示保留**：`基地断电，请启动100层天台发电机` 仍上屏（业主只否掉了锁定那句，
  且断电是玩家当场能处理的问题）。
- **缺口（待裁定）**：按 E 于未解锁设施现在完全静默（`status_label` 在
  `info_panel` 里，2026-09-28 起隐藏）。若要给反馈，正确位置是 HUD 通知层，
  不是设施头顶。
- `docs/v0.1/07_技术施工_基地设施.md` §2.2 与
  `docs/v0.1/design/远征全息城市交互设计.md` 已同步为新口径。
- **存量红项（非本次改动）**：`verify_base_facility_framework` 报
  `基础设施在新档中不可用：mission_operations` —— 该断言没跟着 2026-12-08
  的首战门槛同步；只回退 `BaseFacility3D.gd` 跑同一用例仍报同一条，已确认与本改动无关。
- 未执行：真机游戏内目视（业主截图那条路径）；`verify_expedition_hologram_city`
  真实窗口用例未重跑（本次不改城市镜头与选择逻辑）。
