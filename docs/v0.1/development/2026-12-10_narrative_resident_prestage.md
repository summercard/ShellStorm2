# 98F 叙事固定关卡「可见即装好」

FeatureID：WORLD-PLAN / ENEMY-AI / PERFORMANCE-RUNTIME
工程 `0.1.0`；设计见[叙事固定关卡可见即装好设计](../design/叙事固定关卡可见即装好设计.md)。

## 1 主人要什么

> 「这套新手关卡的怪物是一次性刷新的。被打完后就不会刷新。可以在游戏开头就直接加载缓存进来
> 并且使用视觉范围加载可见性。以提升性能和流畅度。」

> 「还有你修改的时候尽量在框架里进行开关的变动，不要用补丁的方式进行修改。容易出现bug，在现有框架内修改。」

第二条是在我交了第一版之后补的。第一版确实走偏了，记录在 §4。

## 2 现状盘点（先查再改）

| 房 | 房型 | 改动前何时生成 | 结论 |
|---|---|---|---|
| `floor_01_entry` 门厅 | `STAIR_LOBBY` | 进房那一帧 | **要改**（房型不在 `HOSTILE_ROOM_TYPES`） |
| `floor_01_main_02` 会议室 | `COMBAT` | 门开、`SHELL_READY` | 已经对 |
| `floor_01_exit` 办公室 | `COMBAT` | 进房那一帧 | **要改**（`spawn_on_entry`） |
| 97F 附楼三房 | 固定遭遇 | 门开、`SHELL_READY` | 已经对 |

视野裁剪（`PlayerVision3D` 21m + 遮挡）、一次性（`_spawned_rooms` / `room.cleared`）、
非当前房 AI 休眠（`Enemy3D.set_runtime_active`）——四件事**框架里本来就有**，不用重做。

所以真正的改动只有：让上面两间房别再等进房。

## 3 最终实现（一个布尔 + 一次放行）

- `encounter.narrative_resident: true` 写在 `Block00MasterOfficeLayout3D` 的手摆编成表里。
  声明点跟着编成，运行时代码没有任何房号清单。
- `Dungeon3D._prepare_revealed_hostile_room()` 是唯一消费点：对该声明的房取消两条排除
  （"房型必须是战斗房"、"`spawn_on_entry` 不许提前"），其余判据一条不动。
- `LevelPlanValidator` 增加布尔校验，防止写成字符串后静默按 false 处理。
- 状态栏收口：`_set_spawn_status(room_id, text)`，非当前房不写。

新增/修改的查询接口：`get_narrative_resident_room_ids()`（纯查询）、`is_narrative_resident_room()`。

## 4 撤回的那一版（值得记下来）

首版做成「开局把实体全建好并常驻」，加了：流送状态提级到 `SHELL_READY`、
`_hibernate_room_entities` 早退、逐帧预装队列（54 只摊 7 帧）、会话开关。
结果被两条既有断言当场否掉：

| 被打红 | 根因 |
|---|---|
| 97F「关闭的门不预刷房内敌人」「休眠后不遗留导航实例」 | 常驻必须拦休眠，而休眠同时释放导航实例与不可见邻房实体 |
| 98F「地砖内嵌碰撞形状必须禁用」 | 远房被钉在 `SHELL_READY`，房间底板走了另一套装配时序 |

这两条不是"旧阈值该放宽"，而是这个框架的真实契约。**常驻不是框架给的开关，硬加就是补丁**——
正是主人指出的那种做法。改回"开门即装好"后五条全部转绿。

顺带修掉一处我自己引入的隐患：`get_narrative_resident_room_ids()` 原先是"查询顺便写待装标记"，
`test_mode` 下也会挡掉既有的开门刷怪。现在查询归查询、标记归标记。

## 5 验收（headless，隔离 `APPDATA`/`LOCALAPPDATA`）

| 专项 | 结果 |
|---|---|
| `verify_narrative_prestage`（新增，`core`） | **checks=24 failures=0** |
| `verify_main_story_prologue` | **checks=182 failures=0** |
| `verify_floor97_access` | **checks=312 failures=0** |
| `verify_block00_floor98_assembly` | **checks=276 failures=0** |
| `check_verification_registry` | 347 场景通过 |
| `check_documentation_contracts` | 基线 7 条断链、新增 0 |
| 全量启动编译 | 0 个 `SCRIPT ERROR` |

`verify_narrative_prestage` 覆盖：声明派生（无盒房不进）、门未开无实体、置为可见后编成装好
且玩家未进房、预生成不激活 AI、可见实体全部由视野放行、重复调用幂等、清房不补刷、
办公室 `spawn_on_entry` 同钩子生效、97F 三房关门仍无实体。

## 6 未做

- 真渲染帧级对比：进门那一帧的实例化尖峰是否真的消失，只有逻辑断言。
- 提前生成的峰值耗时（51 只集中在开门那一拍）没有实测；如果实机仍有顿挫，
  下一步是把 `_spawn_room_enemies` 按波次分帧，而不是再去做常驻。
- 全量套件、目标帧率未跑。
