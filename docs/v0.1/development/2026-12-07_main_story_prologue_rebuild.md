# 主线开场重制：99F 基地二楼 → 98F 门厅

日期 2026-12-07；分支 `0.3`；工程版本 `0.1.0`；工作区基线 `836197c3`。
功能归属 `NARRATIVE-TRIGGER / WORLD-ENTRY / WORLD-PLAN / ENEMY-AI`。
设计主源：[主线开场重制_99F至98F](../design/主线开场重制_99F至98F.md)。

## 1 变更与原因

业主 2026-12-07 要求换开场：主线起点从 98F 办公室挪到 99F 基地二楼，98F 的剧情从「玩家进门的第一间」开始，并重排 98F/97F 的布怪。

下列 §1–6 保留 12 月 7 日首轮基线与未验项。后续按主人复述完成 r2 接手，**当前工作区结论以 §7 为准**，勿用旧的 97F 生成器草案或历史通过数代替。

### 1.1 新增

| 文件 | 作用 |
|---|---|
| `docs/v0.1/design/主线开场重制_99F至98F.md` | 新开场的流程、节点表、布怪表、锚点、待制作项与验收 |
| `data/narrative/nar_main_000_mask_wake.json` | P1 面罩唤醒（含椅子转、起身） |
| `data/narrative/nar_main_001_green_call.json` | P2 窗前呼唤（三盏灯 + 绿苔画外音） |
| `data/narrative/nar_main_002_green_talk.json` | P3 楼下对话 + 豌豆手枪落地与自动装备 |
| `data/narrative/nar_main_003_east_gate.json` | P4 东门告别 |
| `data/narrative/nar_main_004_lobby_trap.json` | P5 98F 门厅三僵尸 + 伪装电视翻脸 |
| `src/narrative/MainStoryPrologue3D.gd` | 开场表现控制器（座位/椅子/面罩/灯光/绿苔/门厅电视） |
| `src/world3d/Floor97Encounter3D.gd` | 97F 按「房间角色」注入刷怪盒 |
| `data/spawn_boxes/box_prologue_*.json`（8 个） | 开场与 97F 的手作敌群盒 |

### 1.2 修改

| 文件 | 改了什么 |
|---|---|
| `src/narrative/NarrativeCatalog.gd` | 登记 5 个新 id；旧 6 段标注为已作废但保留登记（旧档 `narrative_history` 存着这些 id，删登记会让读档解析失败） |
| `data/narrative/nar_tower_opening_0{1,2,3}*.json`（5 份） | `trigger` 统一改成 `manual`，加 `deprecated_by`；没有任何调用方 arm ⇒ 永不自动播放 |
| `src/narrative/MainStoryChapter3D.gd` | 持有并转发 `story.prologue.*` 与开场锚点；首次 tick 尝试播 P1 |
| `src/world3d/TowerDescent3D.gd` | 新档出生点改 99F 二楼（按椅子实时位置）；新增 `is_new_game_opening_run` / `get_narrative_player` / `get_main_story_anchor`；97F 注入点；**新档不再装全屏开场影片**（`_should_play_opening_movie()` 恒 false，影片改在面罩里播） |
| `src/world3d/Block00MasterOfficeLayout3D.gd` | `PROLOGUE_ENCOUNTERS`：四房手摆刷怪盒 |
| `src/world3d/Dungeon3D.gd` | 和平区早退加一条例外：**本房摆了刷怪盒就不早退** |
| `src/enemy3d/Enemy3D.gd` | 新增 `request_crt_wake()`；剧情锁战斗期间允许 CRT 开机阶段推进 |
| `src/map/SpawnBoxCatalog.gd` | 登记 8 个 `box_prologue_*` |

## 2 契约变化（会影响别人的两条）

1. **`authored_layout_peaceful` 不再是「绝对不刷怪」**。
   现在它是「不刷随机编成、门全放行、不产清房奖励」；若房间显式声明了 `spawn_placements`，
   盒子优先。没摆盒子的和平区房（走廊、入口、商店、撤离房）行为逐字不变。
   这条放宽只为一件事：叙事固定关卡需要手摆的敌人，而随机编成不该被引进来。

2. **新档出生点从 98F 改到 99F**。
   `_place_player_at_new_game_opening()` 不再提交 98F 的 FloorBundle（玩家是从基地走下去的）。
   失败回退顺序：椅子找不到 → 99F 地面出生点（`FACILITY_LOGOUT_SPAWN`），不再回天台。

## 3 布怪编成（对齐设计 §9）

| 房间 | 盒子 | 只数 |
|---|---|---|
| 98F 门厅 `floor_01_entry` | `box_prologue_zombie_trio` + `box_prologue_crt_single` | 3 小僵尸 + 1 伪装电视 |
| 98F 走廊 `floor_01_hub` | `box_prologue_zombie_line` | 5 小僵尸 |
| 98F 会议室 `floor_01_main_02` | `crt_pair` + `crt_single` + `zombie_quad` | 3 电视 + 4 小僵尸 |
| 98F 办公室 `floor_01_exit` | `box_prologue_zombie_trio` | 3 小僵尸（裂缝前） |
| 97F 长廊（主路第 2 间） | `zombie_trio` ×6 + `shooter_pair` ×1 | 18 小僵尸 + 2 黄眼射手 |
| 97F 左支路 | `box_prologue_heavy_pair` | 2 胖子 + 1 强化小僵尸 |
| 97F 右支路 | `box_prologue_bomber_quad` ×3 | 12 炸弹果 |

电视机全部 `crt_start_powered=false`：出生即关机形态，玩家靠近 5 m 由 CRT 自身 `off→boot` 开机；98F 门厅那台由剧情 `story.prologue.crt_wake` 显式开机。

## 4 已验证

| 检查 | 结果 |
|---|---|
| 脚本语法（Godot 4.6.3 `--check-only`，逐个文件） | 5 个改动文件与 2 个新文件通过；其余报错均为单文件模式缺 Autoload，非本批问题 |
| 项目冷启动加载（Godot 4.6.3 `--headless --quit`） | 无 `Parse Error` / `Failed to load script` |
| 剧情与盒子数据校验（自写脚本） | 5 份 JSON + 8 个盒子：id 一致、`duration ≥ max(at)`、cue 字段齐全、point 半径 ≥1.0、盒子 schema 与 spawn 字段白名单全部通过 |
| `python3 scripts/check_level_decoupling.py` | 退出 0，7 个共享机制文件、0 违例 |
| `python3 scripts/check_documentation_contracts.py` | 退出 1，11 条既有断链，**本轮新增 0 条**；内嵌的 `check_verification_registry` 与功能追溯均通过 |
| `python3 scripts/check_verification_registry.py` | 退出 0：338 个场景，`retired` 2 个（两段旧开场专项） |
| 新专项 `verify_main_story_prologue`（Godot 4.6.3 headless，隔离 `APPDATA`/`LOCALAPPDATA`） | **退出 0，87 项检查 0 失败**：5 段剧本可加载且校验通过、旧 5 段 trigger 确实为 `manual` 且登记仍在、98F 四房编成 3+1 / 5 / 3+4 / 3、97F 长廊 18+2 与左右支路 2+1 / 12 逐项对齐、非 97F 楼层不被注入影响 |

新专项跑通过程中修掉两个真实缺陷（都不是测试写错）：

1. `Floor97Encounter3D.apply` 原实现把结果**写回入参** `plan`；`Dictionary` 是引用类型，
   于是「再拿同一份 plan 验别的楼层」时会带着上一层的标记，表现为 98F 也显示被 97F 注入过。
   已改为只返回新字典。
2. 左右支路原先按 `position.x` 判，而两条并列支路在 x 上同侧 ⇒ **两条都进左房**，
   右房永远空着。已改为按平面 z 判（入口在东、前进 −x，左手边 = +z = 南），并写清依据。
3. 盒子计数读的是 `count`，而 `SpawnBoxCatalog._normalize_spawns` 已把它拆成
   `count_min/count_max` ⇒ 读到恒 0，正是「盒子在、一只不出」的静默失效形态。改为读 `count_max`。

## 5 未做 / 待验收（不代签）

| # | 项 | 状态 |
|---|---|---|
| 1 | P1 面罩影片的 SubViewport 真实映射 | 代码已落，**未真机确认面罩平面 UV 是否满铺**；headless 下按设计跳过解码 |
| 2 | 五段剧情的真机镜头（拉远、三盏灯、枪落地、四怪转向） | 未执行 |
| 3 | 新档全流程人工贯通（P1→P5→战斗） | 未执行 |
| 4 | 旧档兼容（不重播开场、不卡 manual 段） | 未执行 |
| 5 | 97F 房间角色定位是否命中业主说的「电梯间进去那条长廊」 | 未在真机点位图上核对 |
| 6 | 98F 四房手摆盒的实际站位（是否压门洞、是否与家具重叠） | 未实拍 |
| 7 | 完整 `smoke/core/full` 套件 | 未跑；本轮只做静态与加载级检查 |
| 8 | 文档全库门禁的 11 条既有断链 | 保留，不在本轮扩大范围 |

**因此本功能状态记 `development`，不记 `verified`。**

### 5.1 旧开场专项的处置

`verify_narrative_opening_02_05` 与 `verify_opening_script_runtime` 已从
`scripts/run_verification_suite.sh` 的套件清单里移除（文件保留、不删，作为历史证据）。
理由说清楚：它们断言的是「98F 躺着醒来 → 会议室怪群 → 摸黑找开关 → 手电等待」这条
**已经作废**的动线（包括剧本 01 的台词、枪位常量、会议室触发点），留在套件里只会稳定红，
而按项目规矩**不能为了全绿去放宽旧阈值**。接替者是 `verify_main_story_prologue`，
它只签数据契约（剧本、登记、布怪），**不签镜头**。
`verify_opening_movie_entry_flow` 仍保留：它验的是「影片播完 → 交还玩法」这条入口时序，
与新开场不冲突，但**新落位下的交接画面未复核**（列入 §5 第 2 项）。

## 6 回滚

- 剧情：删除 5 份 `nar_main_00*.json` 与 `NarrativeCatalog` 中对应 5 行；把 5 份旧 JSON 的 `trigger` 从 `manual` 还原为原值（原值见 git `836197c3`）。
- 布怪：删除 `Block00MasterOfficeLayout3D.PROLOGUE_ENCOUNTERS` 的使用行与 `Floor97Encounter3D` 的注入调用；`Dungeon3D` 那条例外改回 `if room.authored_layout_peaceful:`。
- 出生点：还原 `_place_player_at_new_game_opening()` 到 `836197c3` 版本。
- 盒子与控制器：删除 `box_prologue_*` 8 个文件与 `MainStoryPrologue3D.gd`，并清掉 `SpawnBoxCatalog` / `MainStoryChapter3D` 中的引用。

逐文件回滚不整树覆盖 —— 同工作区可能有并行改动。

## 7 r2 续作与最终证据

本节覆盖 2026-12-07 首轮记录之后的 r2 接手结果；上面的 §1–6 保留首轮当时的判断，不回写历史证据。当前工作区以本节为准。

### 7.1 已完成的生产接缝

- 新档入口已收口为 **99F 基地二楼电脑工位前的正式独立椅**。P1 由 `MainStoryPrologue3D` 接管真实座位、面罩影片、玻璃反射、表情、转椅和下椅；P1 期间隐藏玩法 HUD，正常结束或异常中止都会恢复 HUD、输入和地面站立。
- P2 使用 99F 北窗正式锚点 `prologue_loft_window`，局部 `(3.2, 6.02, -13.8)`；P3 使用西北 L 梯脚 `prologue_stair_landing`，枪位使用 `99FPrologueStarterPickup` 的局部 `(2.45, 0.05, -1.735)`。地面枪、实例 ID、自动装备标记和基地下线快照已统一走既有拾取/存档链。
- P4 已调用既有 `BaseManager.accept_main_story()`；旧 3.1 不补播、不写伪历史。两声轰鸣只保留 `2.3 → 2.2`，均不锁玩家输入。
- P5 门厅四演员由实体房间编成提供：3 只背对门的小僵尸 + 1 台 CRT；`horde_advance` 后等待真实水平位移 `Δxz > 0.15m`，才由导演收口。武器强制择才在 P4→P5 交接期间让位，不阻塞剧情。
- 98F 会议室、办公室、北向裂口通道和 97F 手作附楼均已接入现有房间/刷怪/存档框架。办公室三只伏兵保留办公室编成和存档归属，但先在授权裂口外生成，再由 `Enemy3D` 的入口引导真实跨入房内。

### 7.2 自动化与真实渲染证据

| 专项 | 当前结果 |
|---|---|
| `verify_main_story_prologue` | `verify_main_story_prologue_OK checks=64 failures=0`；真实走到北窗、沿西北 L 梯线路到 P3，验收 P4、两声轰鸣、P5 实体迈步屏障，并确认 P1 HUD 隐藏/恢复 |
| `verify_floor97_access` | `verify_floor97_access_OK checks=180`；含办公室三只伏兵实际跨过裂口、97F 固定编成、普通箱与续档入口 |
| `verify_new_save_handoff` | `NEW_SAVE_HANDOFF_OK`；99F P3 豌豆手枪下线、磁盘恢复、拾取、重播与满背包交接通过 |
| `verify_opening_movie_entry_flow` | `OPENING_MOVIE_ENTRY_OK`；P1 99F 新档路由、旧档主页分流和 headless 影片护栏通过 |
| `verify_mask_glass_reflection` | `MASK_GLASS_CHECKS=23 FAILURES=0` |
| P1 Forward+ 实拍 | `P1_CAPTURE_FAILURES=0`；最新实拍确认影片落在黑色面罩曲面，面罩近景和转椅阶段不显示玩法 HUD，二楼工位、椅子和角色可见 |
| `verify_block00_floor98_assembly` | `BLOCK00_ASSEMBLY_OK checks=276`；新契约验证 98F 四房固定编成、普通门、98F 承重、99F P1 起点和天台反向对照 |

### 7.3 仍未签收或属于既有问题的范围

- 未签新档 P1→P5 的真人按键/移动/镜头整线，也未签完整 `smoke/core/full` 套件；上述专项通过不能替代人工整线。
- 99F 北窗专项已迁移到“13 段普通墙 + 1 段窗墙 + 原连续北墙碰撞”的现行口径；完整窗口/结构验收需以最新专项结果为准，不把旧的 100F `18×16 / 234` 断言当成当前契约。
- 原 `verify_base99_stair_walkable_v021` 的旧目标点贴在 `45_MEDICAL模块收纳箱_资产包` 西面，历史失败命中该柜碰撞；这不是 P3 正式 L 梯脚路线。现行测试保留该碰撞作为诊断哨兵，实际行走改验有净空的阁楼出口和 `prologue_stair_landing`。
- `sync_runtime_design_data --check` 仍报告 4 个既有远征投影漂移；不是本轮主线新增。
- 分账本拆分门禁仍受历史 Excel 编辑器重写的 `ArrayFormula`、并行宝箱 v005 行漂移、旧基线差异及缺失历史资产 `ENV-EXPEDITION-L01-DOOR-LEAF` 影响。已批准的主线 Y 列备注已写入对应域账本，但未以整本回滚方式掩盖这些并行差异；无损封装恢复尚未签收。
- 文档全库仍保留 11 条历史断链；`check_verification_registry`、`check_level_decoupling`、`check_asset_runtime_naming`、`check_ledger_refs` 当前专项通过。功能状态继续记 `development`，不提升为全局 `verified`。
