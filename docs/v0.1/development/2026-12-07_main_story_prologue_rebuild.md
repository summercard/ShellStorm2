# 主线开场重制：99F 基地二楼 → 98F 门厅

日期 2026-12-07；分支 `0.3`；工程版本 `0.1.0`；工作区基线 `836197c3`。
功能归属 `NARRATIVE-TRIGGER / WORLD-ENTRY / WORLD-PLAN / ENEMY-AI`。
设计主源：[主线开场重制_99F至98F](../design/主线开场重制_99F至98F.md)。

## 1 变更与原因

业主 2026-12-07 要求换开场：主线起点从 98F 办公室挪到 99F 基地二楼，98F 的剧情从「玩家进门的第一间」开始，并重排 98F/97F 的布怪。

下列 §1–6 保留 12 月 7 日首轮基线与未验项，§7 保留 r2 接手结果。**当前开场规则与本轮证据以 §8 的 r3 返修为准**，勿用旧的北窗触发、97F 生成器草案或历史通过数代替。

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

本节保留 2026-12-07 首轮记录之后的 r2 接手结果；上面的 §1–6 保留首轮当时的判断，不回写历史证据。以下为 r2 当时的证据，现行返修见 §8。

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

## 8 r3 床前主路与面罩渐亮返修

日期：2026-12-08；工作区基线 `c73d1aa9`；工程版本 `0.1.0`。以主人两张实机标注和随后复验为依据；[主设计](../design/主线开场重制_99F至98F.md)为现行规则。旧段 ID、存档字段、主线任务接纳事务与后续首领章节不改。

### 8.1 修改范围与原因

- **P1**：`nar_main_000_mask_wake.json`、`MainStoryPrologue3D.gd`、`NarrativeAdapter3D.gd`、`TowerDescent3D.gd`。17.55s 起渐黑 0.45s；18.05s 全黑切同一个 VideoTexture 到 MaskShell，18.16s 起渐亮 0.48s。原近景避障把真实面罩焦点又抬高 0.9m，导致刚亮时视线朝错方向；旧机位反证 140 项中 4 项失败，18.436s 实测焦点点积 -0.5769。改用 `precise_focus=true`，从精确视觉焦点以 0.14m 球做原场景避障，起点距面罩约 0.48m，保留原 2s 拉远、片尾、黑玻璃上电和真实转椅下椅。普通取景依旧使用脚点上方 0.9m 与 0.32m 球，不另建相机。P1 基准时长 26.7s。
- **P2**：`zone_base.tscn`、`nar_main_001_green_call.json`、`NarrativeScript3D.gd`、`NarrativeDirector3D.gd`。原北窗圆点实际能触发，但不在自然动线上。改为 `99FPrologueBedFront` 局部 `(3.15,6.02,-8.15)`、矩形 5.3×5.5m、高差容差 0.35m；旧北窗只保留视觉和连续碰撞。可选 `point_size_xz` 沿原 0.1s 轮询，宽深有限且各至少 2m，与 radius 互斥，不建 Area3D。
- **灯光及 NPC**：`BaseFixtureGlow3D.gd`、`MainStoryChapter3D.gd`、`MainStoryPrologue3D.gd` 控制正式场景树中的五个原生灯，而非新加补光。P1 只亮 `二楼电脑`；P2 0s 同时亮 `二楼床头灯`、`二楼台灯`，5.4s 亮 `西北紫色轮廓灯`，7.4s 亮无后缀的 `东南暖色轮廓灯`，9.6s 收口。原作者颜色、能量、范围、阴影和常规开关意图保持；`99FPrologueGreenStand` 局部 `(-9.35,0.05,-8.3)` 为 P2/P3 共用站位，不改日常迎宾点。
- **P3/P4**：`nar_main_002_green_talk.json`、`nar_main_003_east_gate.json` 使用真实西北梯脚矩形与实际东门。P3 先确认落地及双方到位，再通过原拾取框架生成、实走、装备同一实例。终版展示镜头从枪位西南侧上方取景：原玩法 PlayerVision3D 仍按玩家位置隐藏该物，导致有模型、无可见网格。新增单实例临时表现占用 `story.prologue.reveal_starter_pickup`，由 `PlayerVision3D` 持有并按实例身份归还；不改其它目标、真实遮挡查询、拾取资格或装备逻辑。`camera.shot.sharp_near` 借原景深属性副本，`camera.restore.release_on_finish` 回镜后释放相机而仍锁输入。24.1s 落物，25.05s 展示，26.35s 回镜，27.3s 起自动实走，30.7s 基准时长另加步行屏障。镜头、景深和单件展示在正常结束或中止时归还。P4 实际门内退 2.4m，矩形 4.8×5.0m。P3 固定标准弹/蓝品质参数与同工作区枪械改动共存，未改变普通奖励或成长规则。
- 旧 `verify_narrative_timeline.gd` 不再要求退役 01/02 正式播放；新增七个退役 ID 的负控，把通用事件、位置、姿态、镜头、手电等待、once/history/复位和抢占归还检查改为独立内存 fixture，保留原构图阈值与故障诊断。C2 以正常速率采样指定驻留窗口。Dungeon 输入锁守卫核对完整调用链，不用固定字符截断。未改 3.2 的正式剧本，也未豁免节点路径架构检查。

### 8.2 验收结果与证据边界

Godot 4.6.3，所有运行验证在 Autoload 前隔离用户目录。最终三项使用工程外冻结代码/数据副本 `ShellStorm2-work/probes/prologue_r3_frozen_qa_iqtmmxs7/`；期间并行角色天赋 UI 改动曾产生编译错误，故只在 QA 副本用此前独立验收通过的 r8 `CharacterTalentPanel.gd`。未覆盖正式 UI 文件。`snapshot_manifest_vision.json` 记录主线文件 SHA 和该唯一 UI 替换，`vision_fix_results.json` 记录实际退出码。下列通过不代签并行 UI 施工完成或全库干净编译。

| 专项 | 结果 |
|---|---|
| `verify_main_story_prologue` 终版全逻辑 | exit 0，155 项、0 失败，0 脚本/引擎错误；`vision_pickup_logic_bj8ykmpo/run.log`。P1–P5 完成链和两声轰鸣顺序正确。P2 从正常工位路线实际进入局部 `(5.767484,6.03067,-7.74351)`；P3 实际下楼入框 `(-13.7836,0.028228,-6.537728)`；P4 持枪实走命中东门；P5 返回 `stepped`。轰鸣和 P5 入口仍含测试摆位/装配接缝。 |
| 同专项 Forward+ / Vulkan 1080×608 `--base-only` | exit 0，161 项、0 失败，0 脚本/引擎错误；`vision_pickup_visual_ikdipdru/`。实拍 14 张，五处面罩机位中心投影接近画面中心、视线点积约 1、无碰撞遮挡；渐亮首段、完整面罩、只有电脑灯、床前阶段、紫灯下 P2/P3 同站位均目检。`10_ground_pickup.png` 真实道具落稳、2/2 可见网格、中心 UV `(0.5,0.501973)`、射线 clear；`10a_walk_follow.png` 已回玩法跟随相机。原景深、视野表现、NPC、灯和输入各自归还。 |
| `verify_vision_target_self_occlusion` | exit 0、0 错误；`vision_reveal_control_bb0ekcze/run.log`。另验墙后两件普通物，单件临时展示、拒绝普通设施、迟到旧回调、其它目标和遮挡查询不变、归还后恢复。 |
| 相邻专项（r3 面罩修正后、P3 展示深化前） | `prologue_r3_regression_11qq57pp/` 中入口、P3 磁盘交接、99F 窗墙、L 梯、面罩反光、98F 装配、97F 附楼 7 项均 exit 0、0 脚本/引擎错误；反光 23/0、98F 装配 276、97F 固定编成 180。 |
| 通用 `verify_narrative_timeline` | 原回归 131 项/39 失败；迁移后 218 项/4 失败、exit 1（`prologue_r3_timeline_final_187ej1bs/run.log`）。退役负控、独立机制接管、构图、等待、抢占、收口、历史与复位通过；剩余为基线已存在的 3 条 Boss032 九镜旧断言和 1 条节点路径字面量架构守卫。保留一次预期 `player.teleport` 参数错误，不加入其它预期错误名单。 |

### 8.3 资产登记与保护范围

r2 已核对五个相关分账本 15 个主线备注。本轮正式新增三处 Y 列备注：场景 `ENV-BASE99-ART-LAYOUT-3D`（Y68）、`ENV-BASE99-WALL-WINDOW-5X12`（Y103），角色 `CHR-PLY-BUNNY01-NPC-GREEN`（Y31）。原有历史全部保留。隔离副本完成内容编辑后，经包级比较仅移交已确认的三个独占共享文本，不移交编辑器重写的样式/公式/分页封装；其它 ZIP 成员原字节不变，读回仅上述三格不同。`ledger_split_baseline.json` 仅更新三个对应行指纹，其中两行 r2 备注漂移已反向证明确为授权备注。没有重算无关集合、列或分页基线，没有新增资产行或改变制作状态。布局运行文件哈希已有历史差异，本次不批量接受新的资产哈希。

证据：`ShellStorm2-work/probes/prologue_r3_ledger_audit_5o6ol4de/` 的 `promotion_evidence_v2.json`、`split_before.json`、`split_after.json` 与各域门禁。结构检查 1195→1195，拆账失败 1222→1220、missing=1、extra=0，均 exit 1；场景 full 1070 问题、角色 full 26 条 S 列数组公式问题。历史封装、缺失 `ENV-EXPEDITION-L01-DOOR-LEAF` 与其余基线漂移不在本轮修复范围。总目录与其余分账本未修改。改前备份位于 `ShellStorm2-backup/2026-12-08_main_story_r3/before_edits/`，本次正式账本移交前副本另在该批次 `management/ledger_before_promotion/`。

### 8.4 最终工程门禁与保留的待验事项

门禁复跑证据位于 `ShellStorm2-work/probes/prologue_r3_gates_4s4l0k1b/`：

| 检查 | 退出码与结果 |
|---|---|
| 验收入口登记 / 功能追溯 | 0；345 个场景、48 项 FeatureID，追溯无问题 |
| 领域边界 / 关卡解耦 | 0；无越界，七个共享机制容器无违例 |
| 运行资产命名 / 分账本引用 | 0；存量命名欠账保留，账本引用 pending=0、dangling=0 |
| 文档契约 | 1；仍为 11 条历史断链，未发现本轮新增断链 |
| 运行设计投影 / 工作区卫生 | 1；四条已有远征 JSON 投影漂移，工作区存量问题继续保留 |
| 远征房间资产状态 | 1；报告远征资产登记与设计表的覆盖差异，不扩大到本轮基地返修 |

- 真人从新档到 P5 战斗的整线、P5 无法迈步时的真实渲染退化路径、完整 `smoke/core/full`、目标设备长测及打包未签收。全量历史门禁不得由局部专项替代；功能状态保持 `development`。
- 当前工作区包含独立武器成长、角色天赋 UI 等并行事务；最终主线专项采用上述明确隔离基线。最后冷启动复查 `ShellStorm2-work/probes/prologue_r3_live_boot_983y3xjt/boot.log` 虽退出 0，仍含并行 `CharacterTalentPanel.gd` 参数签名等相关脚本/引擎错误（35 条），不能签为整工程启动通过；核对 16 个主线验收输入 SHA 与冻结副本全部一致。正式存档未写、未提交 Git、未打包。不要使用整树回滚覆盖这些并行修改。

## 9 r4 固定高度运镜与97F首战入口

日期：2026-12-08；工程 `0.1.0`，工作区基线 `c73d1aa9`。用户实机反馈要求 P2 机位不下压、对白后点亮楼梯原自发光、P3 不给地面枪特写且正面行走、P4 走到实际东门才触发；另要求首领胜利前锁情报室、97F 长廊末门进入远征00。目标契约见[开场 r4](../design/主线开场重制_99F至98F.md)、[远征00](../design/远征关卡00设计.md)、[情报室](../design/远征全息城市交互设计.md)。

### 9.1 正式实现范围

- P2/P3 采用 `NarrativeAdapter3D.camera.slide`：以原玩法相机的位置、Basis、FOV 和景深为基线，目标投影沿原视轴计算，仅改变 XZ；由 `TowerDescent3D.constrain_narrative_camera_slide()` 沿机位自身的移动段限位，避免从低处目标扫向相机时撞到阁楼楼板。回镜沿原高度完成，P3 在自动步行前单独归还相机。旧 `focus/shot` 及 P1 的面罩近景保持。P2 基准 10.9s；P3 基准 32.3s，另有真实步行屏障。
- `BaseFixtureGlow3D` 将正式 `base99_stair_l_z5` 范围内两跑既有导光/橙色踏步自发光面挂入 `stair` 阶段，共64面。P2 绿苔应答结束时恢复材质保存的 HDR 能量与指定东南暖色轮廓灯，不增加 `Light3D`、不改贴图或碰撞；其它饰件不随该阶段开启。P3 仍沿同一枪位与单件临时展示协议。`actor.face` 将持续朝向写入权交给 `player.walk_to`；`Player3D` 等真实模型前轴和目标方向对齐后再向前移动，沿用原走行与碰撞。P4 的矩形收紧为2.0×2.5m，中心读实际东门局部位置向内退1.35m，高差容差0.6m。P2床前、P3梯脚、真实枪位与任务接纳事务不迁移。
- `OfficeNorthRoute3D` 保留原末门实体、红灯、门墙和其它交通门。塔楼只在97F真实廊道门前提供 `office_97_expedition` 候选，经 `GameDesignConfig.FIRST_EXPEDITION_LEVEL_ID` 解析00。`ExpeditionDepartureService` 统一出发落盘、提供者身份、标记与回滚；`ExpeditionEntryContext.FLOOR97` 为 `tower97_annex`。黑幕等待期间由 `Player3D.set_departure_invulnerability()` 持有可逆保护，普通倒计时不会解除；出发失败归还原保护和输入。读取页保持唯一正式路径，新来源不播放基地全息入场仪式，面包屑识别97F。目的地图只交接原携带物与玩家状态，不套用旧世界或行动身份。带出发标记的 combat 快照不能误走同塔楼战斗续档；失败返航落99F。原未标记97F续档继续走98F安全房，基地 scope=base 的世界恢复保持。
- `BaseFacilityService` 和 `BaseManager` 复用原 `boss_defeated`。关卡目录授权00及原数据库01，兼容合法旧首胜快照或已有首把稀土钥匙；最终首领房已败且已肃清才确认，测试99和普通结算不授予。第一次永久事实与胜利检查点同次同步提交，失败保持锁定并重试；不得用旧返航快照覆盖尚未提交的胜利。`BaseFacility3D`、塔楼设施打开入口、`RogueMapSelectMenu` 的打开/确认/提交共用权限快照；断电仍优先拒绝。00不列入四目标导航，不补发01稀土钥匙。未改敌群、场景结构、首领设计、经验结算比例或存档 schema。

### 9.2 运行证据

使用 Godot 4.6.3，全部验证在 Autoload 前设置隔离用户目录。并行施工先前产生的角色成长、敌人签名等编译错误已在工作区修复后，重新冻结实际代码和数据到工程外 `ShellStorm2-work/probes/prologue_r4_isolated_4uf3msbr/project`；运行资源与已导入缓存只读复用，不执行编辑器共享资源导入。首轮冷启动 smoke 退出0、0脚本/引擎错误。本轮不将该启动样本解释为完整游戏验证。最终关键返修文件和副本 SHA-256 核对一致。

| 验收入口 | 实际结果 | 隔离证据目录（相对于本轮副本父目录） |
|---|---|---|
| `verify_main_story_prologue` | exit 0，174项/0失败；P1—P5 正常收口、两声轰鸣及实体拾取验证 | `prologue_logic_pz2jxihu/` |
| 同专项 Forward+ Vulkan 1080×608，`--base-only` | exit 0，183项/0失败，17张真实截图，已检查绿苔、两跑发光、原景别枪位与门前画面 | `prologue_visual__533t6bs/` |
| 同专项 `--abort-at-p2` / `--abort-at-p3` | 两次均 exit 0，116/0、138/0；相机、景深、输入、朝向及步行占用归还，中止不写完成历史，P3 原地面实例保留且临时展示释放 | `abort-at-p2_ftjc0jcr/`、`abort-at-p3_mnyo6jx3/` |
| `verify_expedition_level00_flow -- --floor97-entry-flow` | exit 0，122项/0失败；实际端门→读取页→00→最终首胜→成功撤离→99F；保存失败与重试、早期阶段不开放、同一装备和携带物、销毁旧场景后的标记、重读永久首胜和实际情报室打开 | `shellstorm-f97-entry_recheck_dtgi0nqh/` |
| 同入口加 `--floor97-abort-after-victory` | exit 0，125项/0失败；主动退出确认故障可重试，保留原枪、照旧丢弃普通携带物，首胜重载仍保留；包含追加的出发保护倒计时判据 | `shellstorm-f97-exit_after_victory_gjx1vd1o/` |
| 同入口加 `--floor97-loading-failure` | exit 0，35项/0失败；注入目标装配失败，正式读取页返回99F，携带物与原实例保留，不消费旧战局结算或提前解锁 | `shellstorm-f97-failed_loading_return_xy0zpb_h/` |
| `verify_hologram_unlock`、`verify_central_expedition_hologram_facility`、`verify_tower_base_facility_persistent_flow` | 均 exit 0；供电新档锁定、直接菜单请求拒绝、首胜后激活、断电及恢复、四钥匙和旧档对照通过 | `verify_hologram_unlock_sn_btpi7/`、`verify_central_expedition_hologram_facility_lfb06_9w/`、`verify_tower_base_facility_persistent_flow_bl_91wzl/` |
| `verify_expedition_departure_carry` | 完整复跑 exit 0；标记跨卸载保存、格位及玩家状态交接、无标记反向对照、塔楼基地世界恢复四段通过 | `carry_regression_7wd4yq8f/` |
| `verify_block00_floor98_assembly -- --f97-cable-route-only` | exit 0，413项/0失败；仅几何通行样本使用 test_mode 已清场房账，实际走完两跑和南前室、左右普通门与末门候选、原路回98F，不假造位置或门扇通行 | `cleared_traffic_osjlj1bf/` |

表内通过项均无非预期脚本/引擎错误。正式00专项每次使用新的 `shellstorm-f97-*` 隔离用户数据根，Windows 的 APPDATA 与 LOCALAPPDATA 相同，`SS_EXP00_EXPECT_USER_DIR` 对应实际 `user://`；无头运行仍走实际资源读取、场景交接，不代签真人逐房战斗或进入期真实渲染。成功撤离专项先通过，后续增加可逆保护与读取来源文案，主动退出和故障返航在追加保护后复验。保留此前并行施工期间的编译错误证据。第一次97F出发故障样本在切换测试位置后还有迟到的过房保存；等真实位置回调稳定再提交基准后，同一严格磁盘断言通过。普通通行初跑377项中1失败，复诊确认玩家HP=0、state=dead、input_locked=true；原探针在未清场情况下直走固定路线被敌群击败，不是实体楼板横向阻挡。只调整几何测试的战斗前置，保留原运行编成和独立固定敌群专项。旧携带物测试初轮300秒退出124，前三段完成；延长独立进程预算后四段通过。

### 9.3 量化与保护边界

- P2 实拍326个平移采样：世界高度/Basis/FOV最大偏差均为0（输出精度内），水平最远平移19.238m，回原位误差0m。P2前及绿苔应答中原发光面64/0亮，说完后64/64亮。P2实际起播局部 `(5.606017,6.028503,-7.740775)`。
- P3 实拍227个平移采样：高度/Basis/FOV偏差均为0，最远13.174m，回镜余差0.006m。地面实体2/2可见网格、距相机11.356m、屏幕中心 UV `(0.5,0.502382)`、射线 clear。316个实走样本中模型前轴方向最小点积0.9735，实际瞄准方向最小点积1.0000。P4 实际起播局部 `(12.7703,0.027755,-1.897127)`，满足新门前矩形；中央通道、楼上同轴及矩形外负控通过。
- 本轮只复用已登记的楼梯、灯、末门、读取页和关卡资产，不新建美术物、碰撞或账本行，不将运行灯态写进资产GLB。原r3账本授权修改与历史问题独立。保护原工作区内角色成长、武器天赋、敌人与97F流送等并行修改，不整树回滚。改前及续修备份位于 `ShellStorm2-backup/2026-12-08_main_story_r4/`；本轮未操作正式存档、未提交Git、未导出包。
- 仍未签纯新档真人从开场打完00的整线、97F实战通行难度、全量烟测/核心/完整套件、00新入口的真实窗口整链及目标设备长测。原角色经验归属规则不在本次改造范围；跨独立行动时待结算经验不自动累加到新行动。01原入口及塔3入口保留，四钥匙、历史资产与全库门禁遗留不因本批专项通过而提升整体状态。

### 9.4 最终工程门禁

| 检查 | 退出码与结果 |
|---|---|
| 验收入口登记 / 功能追溯 | 均为0；345个场景，48个FeatureID，246条场景引用、56条命令引用，无追溯问题 |
| 领域边界 / 关卡解耦 / 媒体资产域 | 均为0；七个共享机制容器无违规，未引入独立关卡专用的通用机制分支 |
| 运行资产命名 / `git diff --check` | 均为0；保留已登记的运行资产版本命名欠账，没有批量更新欠账表 |
| 文档契约 | 1；11条历史断链与r3记录一致，本轮没有新增断链。聚合脚本的子检查使用实际可用的Python解释器，未修改检查脚本 |
| 工作区卫生 | 1；原有四处工程内过程产物目录和四处远征设计投影不一致仍保留，不因本轮入口改造擅自覆盖并行数据 |

### 9.5 资产分账本复核（2026-12-08）

- 本轮只读逐格对照确认：场景账本《资产主表》只改 `Y68`、`Y103`，角色账本《资产主表》只改 `Y31`；两本账本的工作表集合未变化，未改 `3D-*`、角色组件、动画与状态等摘要锁定专表，也没有新增或删除资产行。无损基线只对应更新了这三行的行指纹：`CHR-PLY-BUNNY01-NPC-GREEN`、`ENV-BASE99-ART-LAYOUT-3D`、`ENV-BASE99-WALL-WINDOW-5X12`。
- 当前只读门禁结果：`check_asset_registry.py --scope structure` 退出 1，`issues=1195`，构成为 `dedupe_result_formula_wrong=1178`、`asset_id_prefix_mismatch=5`、`category_outside_ledger=5`、`invalid_category=5`、`invalid_status=2`；`verify_ledger_split.py` 退出 1，`failures=1220`，`missing=1`（历史资产 `ENV-EXPEDITION-L01-DOOR-LEAF`）、`extra=0`，列摘要漂移为 `13/14/16/20/25`；`check_asset_runtime_naming.py --quiet` 退出 0，存量欠账仍为文件289、目录13、带版本引用 `gd=23`、`tscn=93`。
- 红项归因仍是历史账本封装/并行内容漂移，不是本轮主线入口改动：大多数 S 列被 Excel 编辑链路保存成 `ArrayFormula` 对象；5 行远征03陈设行的分类/前缀与登记规则不一致；2 行状态仍是目标契约文字；缺失门扇只在旧设计、旧基线和历史记录中出现，本轮没有新建、删除或移动它。未运行 `--baseline-only`，未批量接受当前哈希，也未为追求全绿覆盖并行会话的内容。

### 9.6 收口复跑边界（2026-12-08）

- 尝试用当前工作区的隔离套件复跑 `verify_main_story_prologue`、`verify_hologram_unlock`、`verify_central_expedition_hologram_facility`、`verify_expedition_departure_carry` 与 `verify_block00_floor98_assembly -- --f97-cable-route-only`。套件在正式场景启动前退出 2：`sync_runtime_design_data.py --check` 报告 `expedition_00/level_plan.json`、`expedition_01/floors/floor_00.json`、`expedition_01/level_plan.json`、`expedition_03/level_plan.json` 四条既有投影漂移；没有进入任何一个验证场景。
- 另建工程外隔离副本绕过该只读前置，仅运行 `verify_scene_preflight.gd`。`verify_main_story_prologue` 预检在 120 秒内未返回，日志停在既有 GLB 无效 UID 改用文本路径的资源加载警告和回溯，未出现 `SCENE_PREFLIGHT_FAIL`、专项 `*_OK` 或专项失败计数；其余四个场景因此未执行。该次运行结论是“环境预检超时/未执行”，不作为玩法回归失败，也不覆盖前述已完成专项的有效证据。

分账本结构与封装遗留继续单独跟踪；本轮没有新增或替换美术资产，也没有重新接受无关资产指纹。主线r4专项、首次胜利权限及97F入口功能已完成上述验证，带存量债务的整工程验收状态保持原登记。
