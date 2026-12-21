# 远征02 3F 怪物简模、布置与触发位置落盘 + 平面图更新（2026-12-19）

## 1. 范围
- 仅 3F 门诊层（迷宫版 35 房）与配套审阅场景/平面图/设计正文；2F、1F 不动。
- 不新增 AssetID、不改账本、不改 `Enemy3D`/`Dungeon3D` 玩法规则与数值。

## 2. 怪物简模（`src/world3d/Expedition02SimpleMonster3D.gd`）
- **病人僵尸**（普通怪，占位 kind `melee_chaser`）：19 个方块/球体件（双腿双脚、前伸双臂、病号服+下摆+血迹、头/头发、发光红眼、腕带），约 1.78 m 高，世界缩放 1.36。
- **怪物护士**（特殊怪，占位 kind `ranged_caster`）：23 个件（沿 −Z 爬行躯干+围裙、头/发/护士帽红十字、发粉光双眼、四条两段式爬行肢体），约 1.35 m 高、2.0 m 长；`set_ceiling_hang(true)` 绕 Z 轴翻 180° 作天花板倒挂；站立缩放 1.5，爬行 1.3。
- 接入：`Expedition02Floor3Gameplay3D._spawn_group()` 每只生成敌人调用 `attach_to_enemy(enemy, kind, scale)`——隐藏 `EnemyAvatar3D`（`visible=false`、`set_process(false)`），在 `Enemy3D` 根下挂 `SimplePatientZombie` / `SimpleMonsterNurse`；碰撞、AI、血量、伤害、掉落、存活账、计数仍归原 `Enemy3D` 与 `Dungeon3D`。
- 爬行过场 N1–N6：`_ensure_crawl_node()` 改为在 `CrawlVisuals/Crawl_<id>` 下挂倒挂护士简模；`_update_crawl_visual()` 只设路径位置与 yaw。

## 3. 布置与触发位置
- 怪物/触发数值唯一源仍为 `data/level_plans/expedition_02/gameplay/floor_03_gameplay.json`（schema v2，未改数值）：病人僵尸 95（首波 5 / 手电门伏兵 8 / 红圈 8 / 走廊节点 34 / 死胡同 25 / 转角厅 W1 4+W2 1 / 抢救室小怪 10）、怪物护士 5 战斗（W1 2 + W2 3）+ 6 爬行过场、小 Boss 占位 1；战斗单位 101。
- 运行时触发区可视：控制器 `setup()` → `_ensure_trigger_visuals()` 生成 `TriggerVisuals`（top-level 环，不参与判定）：红圈 north/south（半径 5 m，红环，激活后隐藏）、转诊厅踩点（半径 2.5 m，橙环，触发后隐藏）；`_exit_tree` 释放。
- 审阅场景 `src/world3d/Expedition02S1Whitebox.gd`：3F 加载 `floor_03_gameplay.json` 与 `floor_03.json`，按世界坐标静态摆放 `MonsterPlacement`（病人僵尸 95 简模、怪物护士 11 = 5 站立 + 6 爬行倒挂、小 Boss 占位标记 1）与 `TriggerPlacement`（红圈 2、转诊厅踩点 1、手电门 7.5 m 触发区+门框提示 2、爬行路线 6 条 + 起点标记 6，共 11 个节点）。
- 平面图与设计稿：
  - `scripts/render_expedition02_plan_sheet.py` 新增 `collect_floor3_placement()` / `_pack_local_points()`，3F 页叠加：病人僵尸红圆、怪物护士紫菱形、小 Boss 深红菱形、红圈/踩点/手电门触发区、护士爬行路线 N1–N6 及起点；图例与 3F 布置说明条；修正 3F 路线虚线跨手电门的说明。
  - `docs/v0.1/design/refs/expedition02/远征关卡02平面图集.html` 重生成（52 房 / 312 家具，238→240 KB）。
  - `docs/v0.1/design/refs/expedition02/远征关卡02_3F门诊层设计稿_v3.html` 由同源数据重绘（含怪物/触发/爬行说明与 35 房表）。
  - `docs/v0.1/design/远征关卡02设计.md`：头部状态、§1 模板、§2 房数、§3 3F 动线、§8 表第 5 行、§9 迷宫版事实同步；§10 按迷宫版重写（怪物与简模口径、布置与触发表、状态所有者、失败/恢复边界、验收）。
  - 同步 `docs/v0.1/design/README.md` 远征02 行、`docs/v0.1/MODULE_INDEX.md`、`docs/v0.1/development/CHANGELOG.md`。

## 4. 验证（Windows，Godot 4.7.2 headless，隔离 APPDATA/LOCALAPPDATA/XDG，工程外 `ShellStorm2-work/probes/exp02_maze_v3/`）
| 入口 | 退出码 | 结果 |
|---|---|---|
| `verify_expedition02_floor3_gameplay.tscn` | 0 | `EXP02_F3_GAMEPLAY_DONE checks=153 failures=0`（含首波简模、转角厅 W1 简模、N1 倒挂护士简模、红圈/转角触发环显隐 8 项新断言） |
| `verify_expedition02_whitebox.tscn` | 0 | `EXP02_WHITEBOX_DONE checks=201 failures=0` |
| `verify_expedition02_floor3_loading.tscn` | 0 | `EXP02_F3_LOADING_DONE checks=13 failures=0` |
| `verify_expedition02_s1_walkthrough.tscn` | 0 | `EXPEDITION02_S1_WALKTHROUGH_OK checks=241 door_crossings=57`（新增 4 项 3F 怪物/触发标记断言；总家具断言 168→312） |
| 简模脚本独立构建冒烟 | 0 | 病人僵尸 19 网格 / 怪物护士 23 网格、天花板倒挂 rotation.z=π，无脚本错误
| 走查场景 Forward+ 真窗口截图（`ShellStorm2-work/probes/exp02_maze_v3/logs/render_corner.png`） | 0 | 转诊厅：4 只站立病人僵尸、2 只站立怪物护士（紫裙白帽红十字粉眼四足）与橙色踩点环可见；目视确认简模外观，非正式美术验收 |
- 未执行：真窗口 Forward+ 渲染/手感/人工实机（简模外观与触发环仅经无头逻辑与离线 SVG 检查）；正式美术与 S2–S4。
