# 主线开场 r5：实机反馈七项修订

FeatureID：NARRATIVE-TRIGGER / PLAYER-CONTROL / WORLD-ENTRY
工程 `0.1.0`；工作区基线 `534541ab` + 2026-12-10 未提交改动。
设计依据见[主线开场重制 r5 落地边界](../design/主线开场重制_99F至98F.md#r5-落地边界2026-12-10-用户实机标注)。

## 1 起因

主人看过 2026-12-08 r4 实机后逐条指出七个问题（原话见下），全部是**表现与起播时机**，
没有一条要改编成、存档或四钥匙业务：

| # | 原话 | 性质 |
|---|---|---|
| 1 | 「logo 和 CG 中间会有一个场景突然出现再进入 CG」 | 启动页→主场景首帧之间露了一帧场景 |
| 2 | 「特写面罩的时候，椅子上的白点也会出现」 | 常驻交互圆点在特写里入镜 |
| 3 | 「角色从椅子上下来，是闪现下来的」 | 下椅是瞬移 |
| 4 | 「P2 的移动到绿苔的镜头，会有两次位移……把后面那次去掉」 | 多了一次楼梯平移 |
| 5 | 「说完这句话之后隔了很久镜头才开始移动」 | P3 起镜前有 1.2s 空等 |
| 6 | 「P4 阶段要加一句台词：外面黑，要打开手电」 | 缺手电提示 |
| 7 | 「P5 前面加一个 P4.1……点击开门，持续 1 秒，点亮再开门……给后面的怪物留出加载时间」 | 缺开门段与世界预加载 |

## 2 逐项实现

### 2.1 开场黑幕（第 1 条）

原因不是影片，而是**启动页释放得太早**：`StartupLoadingScreen._change_to_target_scene()`
之后旧场景立刻没了，而 `TowerDescent3D._ready()` 里还有 `await super._ready()` /
`await process_frame`，所以在剧情控制器 `setup()` 里建幕已经晚了一帧。

- `TowerDescent3D._raise_opening_veil()`：在 `_ready` 的**第一个 await 之前**建
  `CanvasLayer(layer=101)` + 全屏黑 `ColorRect("BlackVeil")`。只在
  `_should_open_new_game_in_master_office()` 为真时建 —— 旧档、远征、测试、死亡返城都不用。
- `_setup_main_story_host()` 里把这块幕交给 `MainStoryPrologue3D.adopt_opening_veil()`，
  所有权转到剧情侧，之后由 P1 的 `screen_dim` 淡出与 `_clear_screen_dim()` 释放。
- `nar_main_000_mask_wake.json`：0.0 追加 `screen_dim alpha=1 duration=0`（幂等），
  0.10 起用 0.45s 淡出 —— CG 开头带约 0.5s 黑幕渐隐，不会露场景。
- 兜底：`_on_veil_guard_timeout()` 在接管后 3 秒若 P1 还没起播就自动撤幕；
  落位失败（缺椅子/落脚点）时 `_place_player_at_new_game_opening()` 直接撤幕。

### 2.2 椅子白点（第 2 条）

那个白点是全场统一的 `InteractionDot3D`（控制器按 provider 建），不是椅子的私有装饰，
所以只能从全局入口关：

- `PlayerInteractionController3D.set_dots_suppressed(bool)` + `are_dots_suppressed()`；
  `_dot_should_show()` 在抑制期间一律返回 false。**按 E 交互本身不受影响**。
- P1 的 0.0 cue：`story.prologue.interaction_dots on=false`。
- **恢复点是 P1 收口**（`finish_stage(INTRO_ID)`），也就是玩家一进 P2 就有白点。
  2026-12-10 主人二次确认：「小圆点的取消显示进入 P2 就要回来了」——
  初版做成"到 P5 才恢复"是过度抑制，P2/P3 的拾枪、P4 的开门都失去了该有的交互提示。
- `_exit_tree()` 再兜一层，保证中止/卸载不会把全局白点永久关掉。

### 2.3 跳跃下椅（第 3 条）

- `Player3D.end_narrative_seat(exit_point, hop_duration := 0.0)`：`hop>0` 时不瞬移，
  记下起点/终点交给 `tick_seat_hop()`；抛物线与中点抬升 0.28m（`SEAT_HOP_LIFT_M`），
  落地才恢复碰撞层与掩码。`cancel_seat_hop()` 供中止路径就地落地。
- `Player3DLockedState.physics_update()` 先跑 `tick_seat_hop`，再 `tick_narrative_seat`。
- `nar_main_000_mask_wake.json`：`stand_up` 由 26.15s 提前到 25.95s 并传 `hop=0.38`，
  落地 26.33s，早于 26.70s 收口与探针的 26.48s 取样点。
- 没有新增动画、没有动椅子与 `99FLoftOpeningExit` 锚点。

### 2.4 P2 单段平移（第 4 条）

删除 `nar_main_001_green_call.json` 里 8.0s 的 `camera.slide → prologue_stair_look`；
8.0s 的 `story.prologue.light stair` 保留（楼梯靠灯与 64 处踏步自发光提示），
9.4s 直接 `camera.restore` 回玩家。

### 2.5 P3 起镜与转身（第 5 条）

- 第 7 句 20.85+3.0=23.85 说完。`scene.spawn_item` 提前到 23.95，
  `reveal_starter_pickup` + `camera.slide` 统一在 **24.15（+0.30s）** 起；
  回镜 26.55、步行 28.0、确认 30.2、`flow.end` 31.4（原 32.3）。
- `PlayerAvatar3D._update_orientation`：叙事步行期间朝向速率 16/s → 26/s
  （`NARRATIVE_ORIENTATION_RATE`），只在 `_narrative_walk_remaining > 0` 生效。

### 2.6 P4 手电句（第 6 条）

- 绿苔追加「外面黑，要打开手电（F打开手电）」，`presentation.guidance_highlight=true`。
- `DialogueUI.GUIDANCE_TERMS` 增加 `F打开手电`，与既有 `按F开启手电` 并列；
  高亮仍走原来那一套（只标关键词，不改整句样式）。
- P4 `duration` 6.4 → 9.0（多一句 + 转头后移）。

### 2.7 P4.1 开门（第 7 条）

- 新剧本 `nar_main_003_1_east_door`（manual，1.9s）：
  0.0 锁输入 + 门灯 `READY/waiting` → 0.45s 门以 1.0s 抬升 → 1.9s `flow.end`。
- `TowerDescent3D.perform_interaction` 在进入 `match mode` 之前先问
  `_try_stage_opening_east_door()`：只对 `facility` 的东门、且
  `MainStoryChapter3D.can_stage_east_door()` 成立（P4 已完成、P4.1/P5 未完成）时接管。
- `RoomDoor3D.set_narrative_open_duration()`：升降门（`OPENING_STYLE_LOWER`）原本被
  `LOWER_OPEN_DURATION_S=0.42` 钉死，且会按行程比例再缩短；这条覆盖让"开一秒"成立，
  只影响这一次开门，不改其它门节奏。
- 完成判据 `can_finish_stage(EAST_DOOR_ID)` = 门已开且不在运动；门没开完 `flow.end`
  会走 `abort:main_story_contract` 而不是写完成。
- **不进 `PROLOGUE_IDS` 顺序链**：那段数组以"上一段完成历史"为门槛，插进去会让
  已完成 P4、未完成 P5 的旧档永远播不出 P5。
- 预加载：
  - 开局 `TowerDescent3D._start_narrative_cast_prewarm()` → `EnemyWarmup.warm_avatars()`
    逐帧挂影子怪（y−1200，不可见），覆盖 `melee_chaser` / `crt_lasher`。
  - 门前 `prewarm_narrative_frontier()` → 对 `NARRATIVE_FRONTIER_KINDS` 做
    `load_threaded_request` 缓存确认。
  - 两处都只预热表现层，不预生成 `Enemy3D`、不改刷新时机与数量、不写存档。

## 3 验收

| 项 | 结果 |
|---|---|
| 编译 | `godot --headless --path .` 全量启动 0 个 `SCRIPT ERROR` |
| `verify_main_story_prologue`（headless，隔离 `APPDATA`/`LOCALAPPDATA` 于 `%TEMP%\probes\ss2`） | **`checks=181 failures=0`，exit 0** |

首轮（改完表现四项、未加 P4.1 断言）：`checks=174 failures=0`。P2 单段平移、
P3 新时间点、P4 延长与跳跃下椅全部通过。

P4.1 探针补充后首跑暴露一处**探针竞态**（不是实现缺陷）：`play()` 只是把段落设为
active，0.0 的 lock cue 要等导演下一次 tick 才派发，探针在派发前就查 `input_locked`，
于是误报。探针改为等两帧再断言后，P4.1 六项全部通过：

```
OK   P4.1 前置：东门关着且满足起播条件
OK   P4.1 门前按 E 起播开门段
OK   P4.1 起播后锁住玩家在门前等待
OK   P4.1 门动作时长按 1.0s 执行（实测 0.98s）
OK   P4.1 门开完才收口并归还输入
OK   P4.1 完整收口才写完成历史
OK   P4.1 结束时交互白点仍在抑制中（P5 再加回）
```

## 4 未做

- 真人整线走查与真渲染观感：黑幕渐隐、跳跃下椅、门前等门、白点消失/恢复都只有逻辑断言，
  画面要另开一轮真渲染确认。
- 目标帧率与"开门那一秒是否真的把首刷卡顿吃掉"未做帧级对比；本轮只保证预加载路径
  被执行，不宣称数值收益。
- 全量套件、历史账本门禁、P5 之后的既有战斗回归未跑。
