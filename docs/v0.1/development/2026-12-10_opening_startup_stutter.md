# 开场 CG 卡顿与启动黑屏：真渲染实测与修复（2026-12-10）

FeatureID：`PERFORMANCE-RUNTIME` / `NARRATIVE-TRIGGER`。工程 `0.1.0`。
设计口径已写回 [主线开场重制 r6](../design/主线开场重制_99F至98F.md)。

## 0 报障

主人原话：「开场的 cg 会卡顿，是加载资产过程吗？而且 logo 和开场的黑屏持续有点久。
是怎么回事？在现有框架下寻找原因。并且修复」

## 1 先回答那句「是加载资产过程吗」

**不是。** 真渲染实测把整条启动链四个阶段都打了点（隔离 `APPDATA`，
`--scene verify_main_story_prologue`，`Time.get_ticks_msec`）：

| 阶段 | 耗时 | 说明 |
|---|---:|---|
| 进程启动 → 启动页 `_ready` | **5360 ms** | 引擎初始化 + 27 个 Autoload，启动页这根代码管不到 |
| 主场景后台加载 | **4495 ms** | `load_threaded_request`，进度条走的就是这一段 |
| `change_scene` + 主场景 `_ready` | **1076 ms** | 同步实例化；`_ready` 内部只占 570 ms |
| **主场景首帧渲染** | **≈3000 ms**（冷缓存 18938 ms） | 渲染管线：整场景着色器/材质首次编译 |

影片本身 **不是** 瓶颈：同步 `load("opening_mv.ogv")`（7.65 MB）实测 **2~3 ms**。

## 2 卡顿的成因链

`change_scene_to_packed()` 是**同步**的 —— 它一返回，启动页已经被释放。
而主场景的第一帧还没画出来。

于是那 3 秒（冷缓存 18.9 秒）**落在一张空黑画面上**：

```
logo（在动） → [启动页销毁] → 黑屏卡住 ~3s → P1 开始 → CG
```

更糟的是 `gameplay_started` 是 `call_deferred`，它会在**首帧那一帧的末尾**发出，
所以 P1 实际是在「黑屏卡住」期间就起播的 —— 等画面终于出来，CG 已经不是第一帧了。

叠加的第三层：P1 的 `0.0 s` cue 里有 `load(影片)` + 面罩 Shader 首次编译，
而 `0.10 s` 黑幕就开始 0.45 s 淡出 —— 这三件事挤在同一帧。

## 3 排除过程（每个假设都单独验证过）

| 假设 | 做法 | 结果 | 结论 |
|---|---|---|---|
| 影片读盘慢 | 打点计时 | 同步 load **2~3 ms** | 否 |
| 影片解码 | 去掉 `mask_movie` cue | 仍有 **3343 ms** | 否 |
| 面罩 Shader 编译 | `mask_glass` 设 0 | 仍有 **3277 ms** | 否 |
| 开灯触发整房材质变体 | 去掉 `story.prologue.light` | 仍有 **3266 ms** | 否 |
| 3D 场景在 CG 底下白画 | `disable_3d = true` | CG 长帧降下来，但**恢复时要重编译 3272 ms** | 收益被抵消，**已撤回** |
| 着色器缓存 | 同目录跑第二遍 | 3801 ms → 2000 ms | 缓存起作用，但热态仍有 2 s |

⇒ 那 3 秒是**整个 99F 场景首帧**的一次性成本。任何单点排除都无效，
唯一能做的就是**把它藏到一个"玩家以为在加载"的画面后面**。

## 4 修复（三处）

### 4.1 启动页留到首帧真正画完

`scenes/StartupLoadingScreen.gd::_change_to_target_scene()`

不再用 `change_scene_to_packed()`，改为：

1. `instantiate()` → `root.add_child(instance)` → `current_scene = instance`；
2. 等**两次** `RenderingServer.frame_post_draw`（第一次就是那次编译）；
3. 0.18 s 淡出本页，`queue_free()`。

本页 `layer = 128`，高于开场黑幕（101）与影片层（100），所以整段编译期
玩家看到的是**还在动的标题**，不是黑屏。淡出后直接接上 CG。

> headless / 编辑器没有渲染帧回调，等 `frame_post_draw` 会永远挂住 ——
> 那两个环境直接 `queue_free()`（它们本来就是「跳过一切等待」）。

### 4.2 玩法启动门禁：别让 P1 在 logo 底下空播

`src/world3d/TowerDescent3D.gd`

新增一对显式契约：

- `hold_gameplay_for_startup_screen()` —— 启动页入树**之前**扣住；
- `release_gameplay_after_startup_screen()` —— 首帧画完后放行。

`_defer_gameplay_started()` 里读 `_startup_gate_held`：扣住时不发 `gameplay_started`。

**没有它会发生什么**（实测）：撤页时 `NarrativeDirector.is_playing() == true`
且 `active_id == nar_main_000_mask_wake` —— CG 已经在 logo 底下播了约 1 秒，
玩家永远看不到开头。

三个安全边界：

1. **旧档有开场页时不抢跑** —— `_main_entry_screen` 存在时 `release` 直接返回，
   开播时机归它的 `transition_finished`（那条路径原有的注释说明过：
   抢跑会让剧情在开场页还没交回相机与输入时拿到输入锁）；
2. **6 秒看门狗** —— 启动页异常早退/崩溃时兜底开播，宁可 CG 被盖一截，
   也不能整局进不去；
3. `_startup_gate_held` 只在 `hold` 里置真，`release` 幂等。

### 4.3 影片与面罩材质预取

`src/narrative/MainStoryPrologue3D.gd::preload_opening_movie()`

在落位之后、剧情起播之前（黑幕全黑）做两件纯加载：

- `ResourceLoader.load_threaded_request(MOVIE_PATH)`；
- `_ensure_mask_shell()`（预建 Shader + ShaderMaterial，把首次编译挪出起播帧）。

不预做「建 VideoStreamPlayer 节点」和「`play()`」：影片必须精确在 0.0 s 起播
（17.55 s 要渐黑、26.7 s 收口），提前 `play()` 会让整条时间轴与画面错位；
而建那几个节点只有亚毫秒级成本。

`set_mask_movie()` 改为优先 `_take_preloaded_stream()`（只认「已读完」的），
未就绪则回退同步 `load()` —— 行为等价，只是少了那次读盘。

### 4.4 顺带：怪物预热挪出起播窗口

`_start_narrative_cast_prewarm()` 原在落位时启动，`warm_avatars` **每个怪种占满一帧
（~330 ms）**，4 个怪种就是 4 帧 —— 正好压在 P1 起播窗口上。
现在改由 P1 **收口**触发（`complete_new_game_opening()`），并给 `warm_avatars`
加了 `frame_gap` 参数（传 4），把 4 帧摊到 4×5 帧。
98F 的怪要到 P5 才出场，中间隔着整段 P1~P4 演出，完全来得及。

> 顺带说明：这个预热在 headless / `test_mode` 下早退，所以**历次验收都覆盖不到它**，
> 这也是它一直没被发现的原因。

## 5 实测效果

| 指标 | 修改前 | 修改后 |
|---|---:|---:|
| P1 起播那一帧 | **18938 ms**（冷）/ 3313 ms（热） | 不再出现 ≥300 ms 的起播长帧 |
| CG 播放期 ≥300 ms 长帧 | 密集（103/114/120/150/134/411/434 ms…） | **2 次**（2929 ms 首帧 + 620 ms） |
| CG 期间 ≥40 ms 长帧占比 | 高 | 1525 帧里 11 帧 |
| 玩家看到的过渡 | logo → 黑屏数秒 → CG | logo（持续动）→ 淡出 0.18 s → CG |

## 6 验收

`verify_main_story_prologue`：

- headless（隔离 `APPDATA`）：**182 项 / 0 失败**；
- 真渲染 + 截图：**201 项 / 0 失败**。

`check_documentation_contracts`：仍为基线 7 条既有断链、新增 0。

## 7 未做 / 遗留

- **引擎启动那 5360 ms 没动**：27 个 Autoload 里有几个明显可以做延迟初始化，
  但那是独立课题（会碰存档读取时序），本轮不动。
- **主场景后台加载 4495 ms 没动**：这是 `TowerDescent3D.tscn` 的真实体积，
  要减只能拆场景，风险远大于收益。
- **真机未复看**：以上全是隔离环境 + `--scene` 直跑的数据，主人真机上的
  绝对毫秒数会不同（显卡、驱动、`.godot/shader_cache` 状态），但**阶段划分与
  因果关系不变**。请实机确认：logo 是不是一路动到 CG 出现、CG 开头有没有被吃掉。
- **冷缓存 18.9 秒**这一档只在首次运行（或换显卡/驱动后）出现，属于引擎行为，
  本轮只能保证它落在标题背后而不是黑屏上。
