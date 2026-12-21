# 远征02 3F 门诊层玩法接入（2026-12-18）

## 1. 交付范围

- 功能 ID：`WORLD-PLAN`、`WORLD-ENTRY`、`ENEMY-AI`、`WORLD-GATE`、`WORLD-LOOT`（整体状态仍为 `partial`，不因本记录提升）。
- 设计正文：`docs/v0.1/design/远征关卡02设计.md` §4.1、§9、§10。本次把用户对 3F 的明确指示落成可玩流程，并把白盒房表由旧的 3F 8 房 / 全医院 25 房 150 家具更正为 3F 11 房 / 全医院 28 房 168 家具。
- 仅覆盖 3F 门诊层；2F、1F 仍是纯白盒，无怪、无玩法控制器。S2–S4、正式专属 Boss、持续存档恢复未做，不在本次宣称内。

## 2. 改动清单

### 2.1 3F 布局、门型与家具（先前已落盘，本轮核对并补文档）

- `data/level_plans/expedition_02/floors/floor_03.json`、`data/level_plans/expedition_02/furnishing_placement.json`、`data/level_plans/expedition_02/room_templates/corridor_45x10.json`：3F 为 11 房，主路 `entry → room_01 → room_02 → room_03（45×10 m 诊疗长走廊）→ room_04 → exit_stair`，`room_03` 南北各挂 2 间 15×15 m 铁栏诊疗室 `cell_n1/n2/s1/s2`，药房 `branch_a`；每房 6 件家具，3F 66 件，全关 168 件。
- 3F 门型（`connection_ports[].door_kind/door_open_mode/door_width_m`）：`room_01↔room_02` 10 m `double_slide`/`flashlight`；`room_02↔room_03`、`room_03↔room_04` 5 m `double_slide`/`manual`；四间 `cell_*` 2.2 m `barred_slide`/`manual`（5 根竖杆）；其余仍为 2.2 m `standard_lift`。
- 生成源与投影：`scripts/exp02_s1/build_s1.py` 的 `build_floor3_gameplay()` 生成 `data/level_plans/expedition_02/gameplay/floor_03_gameplay.json`。

### 2.2 3F 玩法控制器与医药 AI（先前已落盘，本轮验收并修正）

- `src/world3d/Expedition02Floor3Gameplay3D.gd`（`class_name Expedition02Floor3Gameplay3D`）：唯一持有本层玩法事件标志；敌人、伤害、正式开门事务、正式存活账、补给发放全部走 `Dungeon3D` 既有通用入口。`data/level_plans/expedition_02/gameplay/floor_03_gameplay.json` 为数值唯一事实源（schema `shellstorm2.expedition02.floor3_gameplay` v1）。
- `src/world3d/Expedition02MedicAI3D.gd`：药房非敌对程序化医药 AI（占位 NPC，非正式美术角色），提供 E 交互与一次性补给发放回调。
- `src/world3d/TowerDescent3D.gd`：`_ensure_expedition02_floor3_gameplay()` 在 `_ready()` 与 `release_loading_scene()` 调用；读取页装配锁内不安装，放行后仅对 `expedition_02` 显示层 3 安装。
- 本轮修正控制器与通用层：
  - `Enemy3D._perform_boss_skill()` 新增通用数据开关 `suppress_boss_skill_summon`（缺省 false），小 Boss 技能袋中的 summon 类技能不再发出额外召唤。
  - `Expedition02Floor3Gameplay3D._spawn_boss_encounter()`：去掉临时小 Boss 的 `narrative_stationary`（旧值会令 Boss 完全定身、不追不打玩家，只能当钩子锚点），改为正常唤醒的普通 Boss AI（追逐、受击、近战、普通 Boss 技能与三阶段成长）；同时配置 `suppress_boss_skill_summon = true` 与上一轮新增的 `suppress_boss_phase3_summon = true`，保证只会钩回并吞噬原有 10 只小怪、不产生计划外增援。

### 2.3 通用层修正（本轮）

| 文件 | 改动 | 原因 |
|---|---|---|
| `src/world3d/DungeonRoom3D.gd` `get_nearest_door()` | 先遍历 `connection_ports` 按 `port_id` 精确取门并保留各自 `target_room_id`，再遍历未访问方向回退 | 诊疗长走廊同侧两门（`cell_n1`/`cell_n2`、`cell_s1`/`cell_s2`），旧逻辑用 `door_targets[方向]` 覆盖目标，站在 `cell_n1` 门前却返回 `cell_n2` 的候选 |
| `src/world3d/DungeonRoom3D.gd` `get_door_node_towards()` | 端口存在时先按端口精确取门，取不到再走原目标遍历/方向回退 | 未标 `owns_leaf` 的端口仍走方向索引，`room03.get_door_node_towards(cell_s2)` 会拿到同侧的 `cell_s1`，第二次铁栏交互错门 |
| `src/enemy3d/Enemy3D.gd` `_update_boss_phase()` | 三阶段固定召唤 3 只增援前检查 `suppress_boss_phase3_summon`（缺省 false） | 普通 Boss 资产降到 30% 血会无条件召唤 3 只，与 3F 小 Boss“只钩回原有小怪”冲突，Boss 击杀后正式存活账残留 3 |
| `src/enemy3d/Enemy3D.gd` `_perform_boss_skill()` | summon 类技能前检查 `suppress_boss_skill_summon`（缺省 false） | 小 Boss 使用普通 Boss 行动后仍会按默认技能袋召唤；需通用数据能力屏蔽，不写关卡 ID |

`RoomDoor3D` 双扇/铁栏语义、`Dungeon3D` 正式批次/存活账/封门与解封/手电感应门事务、`MonsterAIManager.set_gameplay_target()`、`PlayerVision3D.gameplay_occlusion_exclude_rids`、`Dungeon3D.narrative_grant_item()` 等为先前列已落盘或既有能力，本轮未改。

### 2.3.1 高度与白盒契约门禁同步（本轮）

- `scripts/check_expedition_scene_height_contract.py`、`assets/registry/expedition_scene_height_contract.json`：远征02 门禁按最终设计更新，不再把旧的 25 房 / 150 件 / 普通门 2.2 m 口径套在已扩层的 3F 上。现在从契约逐层校验房数 11/9/8（合计 28）与家具数 66/54/48（合计 168、小/中/大各 56），并校验 3F 10 条特殊有向端口（`room_01↔room_02` 10 m `double_slide`/`flashlight`；`room_02↔room_03`、`room_03↔room_04` 5 m `double_slide`/`manual`；`room_03↔cell_n1/n2/s1/s2` 2.2 m `barred_slide`/`manual`）与其余标准 2.2 m 门；2F/1F 仍要求全部为标准 2.2 m 门；墙高 12.0 m / 墙厚 0.3 m / 门净高 2.5 m / 门楣 2.8 m 校验不放宽。
- 同一门禁里远征03 及庄园资产的检查逻辑未改；修改前后失败项逐项对照，其余 6 条为工作区既有红项（5 个 `manor_wall_*` 预制件找不到 12.9 m 高度 Vector3、`ExpeditionLevel03_3D.tscn` 缺 `metadata/manor_finished_wall_height_m = 12.9`），与本轮无关，未修改其资产或场景来掩盖。

### 2.3.2 白盒母版、审阅图与独立走查同步（本轮）

- `scripts/exp02_s1/build_blender_whitebox.py`：剖面墙、左右门垛中心标高由旧 12.9 m 版本的 `6.45` 改为用 `geometry["wall_height_m"] * 0.5` 计算（当前 `6.0`），门楣底改用 `geometry["door_contract"]["lintel_bottom_m"]`（当前 2.8 m）；保存前移除 Blender 启动时的空默认 `Scene`。改前剖面几何世界 z 为 `-0.45..12.45`（门楣底 3.25），改后实测 `section_wall` `0.0..12.0`、`section_door_left/right` `0.0..12.0`、`section_lintel` `2.8..12.0`，门垛/门楣 y 厚度 `±0.15`，仅剩 4 个目标场景（1F/2F/3F/剖面）。
- 母版重建实跑：`scripts/exp02_s1/build_s1.py`（exit 0，`EXPEDITION02_S1_GENERATED {"floors": 3, "rooms": 28, "furniture": 168, "qa_ok": true}`，写入 `art_source/.../v001/data`）；`D:\blender-5.2\blender.exe --background --factory-startup --disable-autoexec --python-exit-code 25 --python scripts/exp02_s1/build_blender_whitebox.py`（exit 0，重建 `.blend`）；同一 Blender 执行 `scripts/exp02_s1/render_blender_whitebox.py`（exit 0，重建 `floor1_top.png`、`floor2_top.png`、`floor3_top.png`、`section_wall_door.png`）；`python -X utf8 scripts/exp02_s1/annotate_s1_renders.py`（exit 0，重建三张 `_top_annotated.png` 与 `capture_manifest.json`）；`scripts/render_expedition02_plan_sheet.py`（exit 0，`EXP02_PLAN_SHEET_WRITTEN ... bytes=144922 floors=3 rooms=28 furniture=168`）。
- 重建后独立 Blender 5.2 重开审计（工程外 `audit_blender_whitebox.py`，exit 0）：场景为 4 个；1F 95 网格/其中 48 家具（large/medium/small 各 16）、8 个家具房、25 墙件；2F 121 网格/54 家具（各 18）、9 房、29 墙件；3F 136 网格/66 家具（各 22）、11 房、39 墙件；三层 `wall_height_m=12.0`；剖面四件 z 包围盒符合上段。家具摆位源仍为 `tilted=0`、yaw 仅 `0/90`（168 件），未冒称已出现斜摆。
- 同步投影到工程外备份；`scripts/exp02_s1/build_s1.py` 的 `data/furnishing_placement.json`、`data/validation/scene_geometry.json`、`data/floors/floor_0{1,2,3}.json` 与 `data/level_plans/expedition_02/` 投影一致（后续契约/文档门禁复核）。
- `tests/verification/verify_expedition02_s1_walkthrough.gd`：更新旧断言（3F 48→66 件、墙 39 件、门框/门楣各 10；26 房→28 房；总家具 150→168），实跑 `verify_expedition02_s1_walkthrough.tscn`（隔离目录 `s1_walkthrough_02`，exit 0，`EXPEDITION02_S1_WALKTHROUGH_OK checks=157 door_crossings=25`）。
- 审阅说明：`art_source/design/whitebox/tower_zones/expedition_02/v001/README.md` 已更新为当前 28 房 / 168 件 / 12.0 m / `expedition_02_hospital_h12`；旧录像 `expedition02_s1_walkthrough_20261217.mp4` 与 2026-12-17 的 Forward+ 截图是扩层前历史材料，未重录扩层后新布局真窗口视频，不作为新布局实机验收。
- 文档同步：`docs/v0.1/design/远征墙高与场景资产路由规范.md` §6 第 8 条、`docs/v0.1/design/远征关卡02设计.md` §9、`docs/v0.1/design/README.md` 远征02 行已更新到 28 房 / 168 件 / 七个模板 / 3F 特殊门口径；2026-12-17 记录作为历史过程保留原文。

### 2.4 验收入口

- `tests/verification/verify_expedition02_floor3_gameplay.gd/.tscn`：本轮重写为真实运行时场景上的完整玩法逻辑探针（见 §3）；已登记 `scripts/run_verification_suite.sh` 的 `manual_scenes`。
- `tests/verification/verify_expedition02_floor3_loading.gd/.tscn`：本轮新增的真实读取页路径探针；已登记 `manual_scenes`。
- `docs/v0.1/design/远征关卡02设计.md` §10、`docs/v0.1/design/README.md`、`docs/v0.1/MODULE_INDEX.md` 顶部与 `WORLD-PLAN`/`WORLD-ENTRY` 行、`docs/v0.1/feature_registry.json` 已同步。

## 3. 验证记录（2026-12-18，工作区 `0.1.0`）

环境：Windows PowerShell；`C:\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path .`；所有探针在 Autoload 前把 `APPDATA/LOCALAPPDATA/XDG_DATA_HOME/XDG_CONFIG_HOME` 指向工程外 `ShellStorm2-work\probes\exp02_floor3\...` 独立目录；日志写入工程外。

| 入口 | 退出码 | 结果 | 说明 |
|---|---|---|---|
| `res://tests/verification/verify_expedition02_floor3_gameplay.tscn`（`flow_17.log`） | 0 | `EXP02_F3_GAMEPLAY_DONE checks=90 failures=0` | 0 `SCRIPT ERROR` / 0 `ERROR:`；无头逻辑验收，非渲染 |
| `res://tests/verification/verify_expedition02_floor3_loading.tscn`（`loading_02` 与改名前 `probe_expedition02_floor3_loading.tscn` 同一脚本，改名为登记需要） | 0 | `checks=13 failures=0` | 用全新隔离用户目录；仅一条 `[NarrativeDirector] 剧情被『abort:host_unloaded』收口` 警告，非脚本错误 |
| `res://tests/verification/verify_expedition02_whitebox.tscn`（`wb_01`） | 0 | `EXP02_WHITEBOX_DONE checks=153 failures=0` | 0 `ERROR:`；确认三层 11/9/8 房、66/54/48 件家具、12.0 m 墙、桥坑、切层未被破坏 |
| `res://tests/verification/verify_expedition02_s1_walkthrough.tscn`（`s1_walkthrough_01` / `s1_walkthrough_02`） | 0 | `EXPEDITION02_S1_WALKTHROUGH_OK checks=157 door_crossings=25` | 独立白盒走查的 28 房 / 168 件 / 12.0 m / 桥房 / 25 门穿越全部通过；无头逻辑，不是新视频 |
| 数据重建后复跑 `verify_expedition02_whitebox.tscn`（`wb_02`） | 0 | `EXP02_WHITEBOX_DONE checks=153 failures=0` | 在 2026-12-18 重建后的三层数据/白盒投影上复跑，0 `ERROR:` |
| 数据重建后复跑 `verify_expedition02_floor3_gameplay.tscn`（`final_gameplay_02`） | 0 | `EXP02_F3_GAMEPLAY_DONE checks=90 failures=0` | 0 `SCRIPT ERROR` / 0 `ERROR:`；无头逻辑验收 |
| 数据重建后复跑 `verify_expedition02_floor3_loading.tscn`（`final_loading_02`） | 0 | `EXP02_F3_LOADING_DONE checks=13 failures=0` | 仅同一条 `NarrativeDirector abort:host_unloaded` 收口警告；不是脚本错误 |

玩法探针覆盖（均驱动生产控制器 `Expedition02Floor3Gameplay3D`，未复制规则）：

- 安装与数据：控制器在真实 `ExpeditionLevel02_3D` 上安装、数据 schema/关卡/层号匹配；11 个 3F 房映射齐全。
- 门型：入口门 10 m `double_slide` 且 `is_manual_interaction_enabled()==false`；四扇铁栏门 2.2 m `barred_slide`、可手动、5 根竖杆；两张 5 m 手动双扇门。
- 首波：进 `room_01` 即生成 5 只普通 `melee_chaser` 且 `is_runtime_ai_active()`；重复 tick 不重复生成。
- 手电门：关闭/耗尽/背向/超距四种拒绝均不置位；超距外 `get_interaction_candidate` 不给该门手动候选；有效照射后走正式地图边事务开放，门后 8 只伏兵生成且全部活跃、不重复，手电未由测试代扣电量或代开。
- 红圈：两群均先生成但 held（`is_runtime_ai_active()==false`、`gameplay_awake=="held"`）；靠近北只醒北 4 只、南仍 held；再靠近南才醒南 4 只；不重复生成。
- 药房：`branch_a` 0 怪、只有 1 个非敌对 `exp02_f03_medic`；注入第二项失败后首项成功保留、`medic_claimed==false`；恢复后重试只补缺的电池，不重复发药剂；第二次对话仍可发生但不重复发；`pharmacy_enemy_count` 始终 0。
- 铁栏房：进 `room_03` 时四间各 2 只 held、门全关；站 `cell_n1` 门旁 tick 不自动开门/不唤醒；E 候选目标为 `cell_n1`；按 E 走正式门事务并等待真实 0.18 s 计时后开放边，恰好唤醒该间 2 只，其余三间仍关且 held；移动到同侧 `cell_s2` 再取候选目标正确（按端口取门修复），再次 E 后只唤醒 `cell_s2`；总数无重复。
- 临时小 Boss：`room_04` 生成 `boss_abyss_archivist_95`（显示名「抢救室吞噬者」，520 HP），是 `is_runtime_ai_active()` 且非 `narrative_stationary` 的实时敌人；数秒真实 AI 评估后已锁定玩家、进入战斗状态并提交攻击；进房封门；10 只小怪 + Boss = 正式存活账 11；5 s 内至少 1 次 `hook_cast`、至少 1 次 `minion_eaten`，每次吞噬经正式伤害使存活账同步减少；损失小怪或清完小怪时 `_reserved_spawn_count(room_04)==0` 且 Boss 存活时仍封锁；击倒 Boss 后 `boss_defeated==true`、解封、无三阶段额外召唤（`minions_spawned==10`、仍无预约）；随后核对待解封/残余活体与正式存活账一致并最终归零（本次运行 1 只被吃、0 只残余）。
- 控制器在场景 `queue_free` 后被释放。

### 3.1 静态门禁与台账验收（2026-12-18，最终版）

日志位于工程外 `ShellStorm2-work\probes\exp02_floor3\gate_post\` 与最终复查 `gate_final\`；每项独立执行并读取退出码，不使用管道覆盖 `$LASTEXITCODE`。

| 入口 | 退出码 | 结果 |
|---|---|---|
| `python -X utf8 scripts/check_level_decoupling.py` | 0 | 0 违规，7 个通用机制容器未出现关卡专属 ID |
| `python -X utf8 scripts/check_documentation_contracts.py` | 0 | 795 文档 / 4758 本地链接 / 45 功能 / 153 测试引用，`issues=[]`（2026-12-18 最终文档改动后复跑；后续以最终日志为准） |
| `python -X utf8 scripts/check_asset_runtime_naming.py` | 0 | `ASSET_RUNTIME_NAMING_OK`，未新增带版本运行资产或欠账 |
| `python -X utf8 scripts/check_verification_registry.py` | 0 | `VERIFICATION_REGISTRY_OK scenes=352`（manual=33） |
| `python -X utf8 tools/asset_pipeline/verify_ledger_split.py --project-root .` | 0 | `LEDGER_SPLIT_VERIFY_OK assets=1628 ledgers=9 baseline=2026-12-18T13:18:40`，`failure_count=0`，无列指纹漂移 |
| `python -X utf8 scripts/check_asset_registry.py --scope structure` | 0 | `ASSET_REGISTRY_CHECK_OK scope=structure assets=1628 ledgers=9` |
| `python -X utf8 scripts/check_asset_registry.py --scope full --ledger enemies` | 0 | `ASSET_REGISTRY_CHECK_OK scope=full assets=68` |
| `python -X utf8 scripts/check_asset_registry.py --scope full --ledger props` | 0 | `ASSET_REGISTRY_CHECK_OK scope=full assets=45` |
| `python -X utf8 scripts/check_asset_registry.py --scope full --ledger scenes` | 1 | 改前改后同为 5 条 `sha_mismatch`（`ENV-EXP03-MANOR-WALL-STANDARD/DOOR/WINDOW/DOOR-BOSS/CORNER-L`，行的 recorded/actual 哈希对照与改前一致）；属工作区庄园任务已有问题，非本轮引起，未批量接受当前文件掩盖差异；本轮触及的 6 个远征02资产行均在 `verify_ledger_split` 与结构门禁通过 |
| `python -X utf8 scripts/check_expedition_scene_height_contract.py` | 1 | 改前 15 条错误（含远征02 的 9 条旧口径/特殊门错误）→ 改后 6 条，远征02 的 12.0 m 墙高、28 房 168 家具、3F 特殊门全部通过；剩余 6 条为上述庄园既有 `manor_wall_*` 12.9 m 高度与 `ExpeditionLevel03_3D.tscn` 的 scene 设置缺失，删除远征02旧口径问题后即剩这些，未修改其资产 |

最终复查（`gate_final\`，在母版/走查/文档更新后重跑同一命令）：`check_documentation_contracts.py` exit 0（795 文档 / 4758 链接 / `issues=[]`）；`check_level_decoupling.py` exit 0（`violations=0`）；`check_verification_registry.py` exit 0（`scenes=352`，`manual=33`）；`check_asset_runtime_naming.py` exit 0；`verify_ledger_split.py --project-root .` exit 0（`assets=1628`，`baseline=2026-12-18T13:18:40`）；`check_expedition_scene_height_contract.py` exit 1，错误数仍为 6，且全部是上述庄园/远征03 既有项，远征02 检查统计为 `templates=7 / rooms=28 / floors=3`，本轮远征02项全部通过。`python -X utf8 scripts/sync_runtime_design_data.py` exit 0（`{"files": 77, "issues": []}`）；`scripts/render_expedition02_plan_sheet.py` exit 0（`bytes=144922 floors=3 rooms=28 furniture=168`）。

## 4. 未完成与未执行（明确边界）

- **未做真实渲染/手感验收**：本轮全部为 `--headless` 逻辑探针；未在 Forward+ 真窗口实机走一遍 3F，未验证钩子细杆占位视觉、铁栏门开合观感、小 Boss 普通 Boss 技能在新布局里的实际压迫感/难度平衡、音效与镜头。不得把本次记为渲染或人工实机通过。
- **临时资产**：小 Boss 复用普通 Boss `boss_abyss_archivist_95`（`ENM-BOSS-ARCHIVIST-95`），只是关卡内显示名改为「抢救室吞噬者」；医药 AI 是程序化占位 NPC；钩子是程序化细杆；3F 仍是白盒墙体/家具占位。专属小 Boss 模型、骨骼动画、正式 AI/数值与正式场景美术（S2–S4）均未做。
- **持续存档恢复未做**：3F 玩法标志只在本次场景实例内；中途退出/重载 3F 会从本层初始状态重新开始，未接正式存档。
- **2F/1F 未做玩法**：无怪物、无医药 AI、无 Boss 或红圈；3F 的下行切层仍按既有流程进入无怪的 2F。
- **全关系统未做**：正式 Boss 房、掉落/宝箱/命运卡/钥匙与全关门策略仍未定。
- **未运行**：全量 `core/full` 套件、其它关卡的专项回归（通用层改动 `DungeonRoom3D`/`Enemy3D` 缺省路径不变，但本轮只跑了 3F 相关与远征02 白盒）；静态门禁的结果见 §3.1，其中场景全量/高度门禁仍有既有庄园红项，不宣称全绿。
- **扩层后真窗口重录未做**：当前审阅顶视/标注/剖面由 Blender 重建，属于离线审阅图；2026-12-17 的独立走查录像与 Forward+ 截图是旧版 25 房材料，不能证明扩层后的新布局已在真窗口验收。

## 5. 资产台账与说明

本轮不新增 AssetID、不制作正式美术资产；仅在三本分账本的《资产主表》既有行追加 Y 列（第 25 列）备注，并在备份到工程外 `ShellStorm2-work\backups\2026-12-18_exp02_f3_ledger\` 后刷新无损基线。改动由 openpyxl 完成，改前改后逐格对照确认：三本账本各只差 2 个 Y 列，其它 sheet、AssetID、名称、路径、状态、SHA、公式列均未动；`assets/registry/ledger_split_baseline.json` 亦只改这 6 个 AssetID 的 `assets[id].v` 与整体第 25 列 `column_digests`、`captured_at`，`sheet_digests`、`category_counts`、`asset_count=1628` 不变。

| 账本 | 行 / AssetID | 追加备注要点 |
|---|---|---|
| `assets/registry/ledgers/ShellStorm2_敌人账本_v001.xlsx` | 6 / `ENM-MELEE-FUNGBOAR01`（小僵尸） | 3F 39 个普通感染体运行类型 `melee_chaser`，经 `EnemyAvatar3D.FORMAL_NORMAL_SCENES["melee_chaser"]` 映射到本资产的 `enm_melee_fungboar01_root_top3d.tscn` 表现；未改模型/动作 |
| `assets/registry/ledgers/ShellStorm2_敌人账本_v001.xlsx` | 14 / `ENM-BOSS-ARCHIVIST-95`（深渊档案官） | 3F 抢救室临时复用为小 Boss，本层显示名「抢救室吞噬者」，普通 Boss 移动/攻击 AI + 控制器钩回吞噬；`suppress_boss_phase3_summon` / `suppress_boss_skill_summon` 关闭额外召唤；非远征02专属正式 Boss，专属模型/骨骼动画/正式 AI 与 S2–S4 待做 |
| `assets/registry/ledgers/ShellStorm2_场景账本_v001.xlsx` | 31 / `PRP-DOOR`（房门，程序占位） | 3F 的 10 m/5 m 双扇推拉门与 2.2 m 5 杆铁栏门走既有 `RoomDoor3D` 通用门逻辑，按端口语义程序化呈现，不新增或替换资产 |
| `assets/registry/ledgers/ShellStorm2_场景账本_v001.xlsx` | 239 / `ENV-TOWER-DOOR-LEAF-5M`（塔楼5米门扇模块） | 3F `double_slide`（宽 10 m/5 m）与 `barred_slide`（宽 2.2 m、5 根竖杆）门扇表现复用该 5 m 门板视觉作程序化压宽/双扇/竖杆叠加；未改模型、GLB、Prefab 或哈希 |
| `assets/registry/ledgers/ShellStorm2_道具账本_v001.xlsx` | 32 / `ITM-CONSUMABLE-ITEM-BATTERY-S`（小型电池） | 3F 药房医药 AI 一次性补给来源，1 个，走 `Dungeon3D.narrative_grant_item()` 与现有背包，不复制道具资产 |
| `assets/registry/ledgers/ShellStorm2_道具账本_v001.xlsx` | 33 / `ITM-CONSUMABLE-ITEM-HEALTH-POTION`（治疗药水） | 同上，药房一次性补给 1 个 |

运行映射依据：`src/enemy3d/EnemyAvatar3D.gd` 的 `FORMAL_NORMAL_SCENES["melee_chaser"]` 指向 `enm_melee_fungboar01_root_top3d.tscn`；`src/world3d/DungeonRoom3D.gd` 的 `DOOR_SCENE` 为通用 `prp_room_door_3d.tscn`、`TOWER_DOOR_LEAF_PREFAB` 为 `prp_tower_door_leaf_5m.tscn`，`_build_door_for_port()` 对 `double_slide/barred_slide` 下发 `RoomDoor3D` 滑升语义并选该门板视觉；`src/world3d/Expedition02Floor3Gameplay3D.gd` `_grant_medic_supplies()` 逐项调 `_tower.narrative_grant_item()`。
