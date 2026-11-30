# 技术施工｜怪物、唯一精英与 Boss v0.1

独立怪物制作设计登记在[怪物设计](design/怪物设计.md)。03号[胖子僵尸动作设计](design/胖子僵尸03动作设计.md)规定2.2m身高、厚血慢速近战与13段动作时间轴；v011已完成13动画/12态绑定、厚血慢速属性、碰撞与刷怪ID，专项与真实渲染通过；见[运行配置](design/胖子僵尸03运行配置.md)。已接替壳甲卫兵的远征盒、默认随机池及主题池。

系统编号：4  
上级设计：[游戏设计文档 §9](README.md#9-核心系统四怪物唯一精英与-boss)  
内容表：[游戏内容数据库](data/ShellStorm2_游戏内容数据库_v010.xlsx) 的 `怪物与Boss`、`精英怪`

怪物 AI 的完整目标设计、运行时实现边界和验收结果见：[怪物 AI 系统完整设计与验收](06A_怪物AI系统完整设计_评审稿.md)。文件名保留“评审稿”仅为兼容历史链接；P0/P1 AI、12只唯一精英跨局名册，以及当前发布候选范围95/90/85层的逐五层独立Boss内容均已于2026-08-13实装。精英“系统能力完成”不等同于“12只内容生产完成”：截至2026-09-30只有首只“背枪的裂口爬虫”完成独立模型、命名血条、正式楼层投放和成长/逃脱/夺械/悬赏闭环，其余11只保留定义、档案与行为雏形但不进入随机池。**2026-11-03 起为 2/12**：第二只「夺械者“收租人”」（`elite_arms_taker`）已完成正式资产、18 剪辑真骨骼动画、状态机接线与 94—92F 投放（见 §5.7）。

## 1. 职责与边界

怪物系统拥有敌人内容模板、AI、技能、生命、阶段、精英档案绑定和战利品请求。关卡系统提供生成槽与房间边界；战斗系统传入伤害上下文；掉落系统根据结果生成物品；剧情和 UI 只订阅事件。

## 2. 当前正式怪物结构

- <span style="color:#2E7D32">**[已实装｜2026-08-13]** `Enemy3D` 是统一玩法根，状态包含 `dormant / idle / patrol / alert / chase / search / return / telegraph / attack / recovery / stagger / dead`，状态进入原因和动作结果可由诊断快照读取。</span>
- <span style="color:#2E7D32">**[已实装]** `EnemyAvatar3D` 只负责可替换外观、轮廓和表现。</span>
- <span style="color:#2E7D32">**[已实装]** 六种现行普通模板：小僵尸、保安僵尸、蜂巢怪、胖子僵尸03、炸弹果、地刺虫；壳甲卫兵已退役，旧存档兼容保留；另有统一 Boss 模板。</span>
- <span style="color:#2E7D32">**[已实装｜2026-08-06平衡；2026-10-09血量调整]** 3D Profile原始生命普通怪42–112、Boss 5200；最终运行时统一为普通怪×3（126–336）、Boss×10（基线52000），伤害不变。所有怪物最终移动速度为旧值70%。</span>
- <span style="color:#2E7D32">**[已实装｜2026-08-13体型基准更新]** 全部怪物先以旧资产尺寸的70%作为新基础，再保留物种层级：炸弹果×0.78；远程、追猎与伏击×1.0；护卫与召唤×1.2；Boss×1.5，精英与专属Boss变体继续在此基础上叠加。模型、角色碰撞和头顶锚点同步缩放；生命、速度、攻击距离、伤害、AI与其他玩法数值不变。所有敌人都有与角色 HUD 同系的简洁头顶血条：单张 Sprite3D 绘制深红黑底框与红色生命填充，低血转暖橙；血条脱离怪物旋转层级、固定在头顶世界坐标，并由原生 Billboard 永久朝向摄像机。怪物应用真实内容种类后会同步重建对应条宽，所有生命修饰器和伤害都立即按实际 `current_hp / max_hp` 重绘同一张血条纹理。Boss继续保留HUD总血条并使用更宽的头顶条。</span>
- <span style="color:#2E7D32">**[已实装｜2026-08-07战斗可读性；2026-10-16飘字样式重做]** 敌人每次实际扣血都会在头顶生成3D飘字：普通伤害为红 `#ff4444`、暴击为金 `#ffcc33`；字形为**漫画风超粗体**（系统字体链首选 `Impact`，字重 900，MSDF 高分辨率字形），**粗近黑勾边**（描边 ≈ 字高 22%），字号分三档（普通 / 重击 ≥40 / 暴击，世界字高 0.435 / 0.503 / 0.570 m）；文字**猛起步上浮 ＋ 弹出超调**（基线上升 0.90 m、ease-out cubic），并带五维随机（出生点抖动 / 上升倍率 / 水平漂移 / 弹出缩放 / 时长倍率）避免整齐划一，始终朝向镜头。字体与样式真源 `src/vfx/DamageNumberStyle.gd`，随机数只活在 `Enemy3D._damage_number_context()`。治疗改为绿色 `+N` 飘字（`VFX-HEAL-NUMBER-3D`；此前误借伤害飘字 AssetID ⇒ 回血会飘一个红字「0」）。格挡的零伤害不生成误导飘字。2026-10-16 另修一个 P0：飘字出生坐标在第一帧被 `_on_tick` 的赋值覆盖，实机所有飘字一直落在世界原点上方不到 1 米处。完整契约见 [14.6 §3.8](14.6_特效系统与制作规范.md)。</span>
- <span style="color:#2E7D32">**[已实装｜2026-08-11三态受光]** 所有 `Enemy3D`（六种普通怪、精英兼容实例与 Boss）统一拥有 `darkness / artificial_light / sunlight` 三态受光事实。主太阳、房间灯/路灯/信标、玩家手电主聚光与环境溢光显式登记；太阳与局部灯均通过真实范围、方向、衰减和静态世界物理射线确认投影。传感器为无场景节点的 `RefCounted` 组件，由敌人错峰驱动，避免增加每怪节点成本。地刺虫已移除“开手电扩大圆形半径”的旧逻辑，改由真实受光状态显形。</span>
- <span style="color:#2E7D32">**[已实装｜2026-08-12光照战斗与AI感知]** 黑暗保持基线；人工灯光下移动速度40%、攻击频率100%（2026-11-02用户试行修订）；只有玩家前向探照灯参与怪物受光，随身环境泛光和角色柔光不参与；太阳每秒扣最大生命2%。同层怪物在38米范围内预激活，休眠怪物仍低频监听真实受光，受到探照灯或攻击刺激会立即唤醒。临时三态标识复用头顶生命条纹理。全局 `MonsterAIManager` 与独立 `MonsterVisionSystem3D` 已接管目标授权、120°/13.5m视野、遮挡、记忆、探照灯来源追踪、大灯搜索和避光策略。</span>
- <span style="color:#2E7D32">**[已实装｜2026-10-14血条表现]** 头顶条新增**延迟扣血白段**：真实生命立即写入红条，落后一截的白色追赶层按 `L ← move_toward(L, H, Δt × 1.8)`（`HEALTH_BAR_DELAY_SPEED`）追到 `H = current_hp / max_hp`；**只有受伤时才留白** —— 初始化与治疗立即对齐，不留假白段。白段只存在于同一张条纹理的像素里，**不写入 `current_hp`、不参与伤害判定与存档**。**普通小怪头顶条整体 ×0.80**（`Enemy3D.NORMAL_HEALTH_BAR_SCALE`）；**Boss 与精英不缩** —— 精英条靠 2.05 m 宽表达"这只不一样"（`verify_first_elite_deployment_flow` 断言 `>= 2.0`），Boss 另有屏幕总血条契约。体型表 `HEALTH_BAR_SIZE_BY_KIND` 仍是唯一体型真源、未改动；实际生效倍率由快照字段 `overhead_health_bar_scale` 暴露，吼叫图标（`_fire_roar_icon` 读 `_overhead_health_size` 而非体型表）自动跟随缩放后的条宽。</span>

### 2.1 怪物体型参数版本记录（历史值不得覆盖）

历史内容已迁至[独立开发记录](development/history/06_怪物精英与Boss_历史记录.md#record-1)；其中数值与通过记录仅代表原记录时点。当前契约以本文件其他规范章节及[功能契约索引](MODULE_INDEX.md)为准。

当前设计基线`entity_size_baseline_v2`以原始资产为1.00：全局0.700、炸弹果0.546、远程/追猎/伏击0.700、护卫/召唤0.840、Boss基础1.050。精英Huge的额外×1.50、其他精英×1.16和专属Boss的boss_scale在此后叠加。HP/速度、攻击距离和AI规则不因视觉体型版本调整而重置。

## 3. 普通怪与 Boss 数据契约

```text
monster_content_id
display_name
archetype
base_profile (hp/speed/damage/range/cooldown)
ai_strategy_id
skill_ids[]
floor_pool / room_pool
loot_table_id
presentation_asset_id
acceptance_case
```

楼层、主题、精英和 Boss 阶段只能通过显式修饰器改变基线；最终实例保留修饰来源列表，便于解释实际数值。

### 3.1 怪物地面物理与同类分离（2026-09-29）

怪物与角色共用同一套地面口径：不再悬空，也不再互相叠在一起。两条规则互相独立。

**垂直方向只有重力和地面。** `Enemy3D` 与 `Player3D` 使用同一个重力 `24.0 m/s²`、同一个末端下落速度 `32.0 m/s`、同一个 `floor_max_angle = 44°` 与同一段 `floor_snap_length = 0.32 m`。脚下没有承重面时怪会掉下去；44° 以内算可走的坡（能走上走下），更陡的面算墙，所以怪不会顺着阻挡爬到顶面。转向、刹车、击退和分离推挤一律只写水平分量，垂直分量由重力独占。

**水平方向按距离权重分离。** 每只怪用 `GameplaySpatialRegistry3D.query_radius` 查同类邻居（16m 分桶，不遍历节点树），最小间距取双方世界碰撞半径之和的 `0.90` 倍，推力权重 `= 1 - 距离 / 最小间距` —— 贴得越近推得越狠，刚好挨着几乎不推，所以一队怪不会互相弹开。单帧邻居上限 8 只，推力上限为自己移动速度的 `0.62` 倍。**重算频率为每只怪 20 Hz、按实例 ID 错峰**（见 7.5）：邻居查询是这条逻辑里最贵的一步，不能每物理帧都做。

被多只怪围挤时，中间的怪水平推力互相抵消，只会被夹在原地：既不会被顶到同伴头顶，也不会被挤到地板以下。

**掉出可行走层直接判死。** 重力生效后，脚下真出现洞的怪会离开房间。掉落超过出生点下方 `15m`（`FALL_DEATH_DROP_M`）即判定已离开可行走层，直接走标准死亡流程（击杀结算、掉落、房间计数），否则房间会永远卡在「有怪但打不到」的未清状态。判死而不是拉回出生点：拉回会让一只已经掉下深渊的怪原地复活。**深度下界由塔楼层高锁定**——塔楼整层层高 `12m`，怪沿楼梯追玩家下一层是 12m 级落差，`15m` = 一层落差之上再留 3m 余量；真掉出世界是无限下坠，1.1s 即越过 15m。判死前先把怪落回出生点，避免击杀掉落生成在没有承重面的虚空里（`Dungeon3D` 的落点只做 `+3m/-4m` 支撑探测）。

**刻意不做的部分。** 怪与怪的 `collision_mask` 仍为 `1`（只碰关卡静态世界），不加硬物理互撞：硬互撞会在窄门和房间入口造成堵死，且寻路器不知道彼此的路径点，容易死锁。同理，本地避障射线以及视野/受光遮挡射线都只探关卡静态世界，不把相邻怪当障碍物 —— 受光判定必须保持「相邻怪经过不会让整群怪状态闪烁」的既有口径。

### 3.2 启动过程与头顶吼叫图标（2026-10-14）

<span style="color:#1565C0">**[用户设计]**</span> 怪物从 `idle / patrol` 进攻击前有 **0.30–0.60s 的随机启动过程**：
**转身朝玩家 → 大吼（暂不做动画）→ 头顶弹出卡通吼叫图标 → 才启动攻击**。目标设计、时长公式、
打断矩阵与图标尺寸表见 [AI 设计 §6.1.1–§6.1.4](06A_怪物AI系统完整设计_评审稿.md#611-启动过程2026-10-14-用户设计)；
本节只记施工口径。

**数值唯一真源**：`src/enemy3d/MonsterStartupProfile.gd`（纯计算、不持节点）。文档、验收与运行时都读它，禁止各自写死数字。

```text
T_startup = clamp( |normalize(Δyaw)| / 520 + 0.16 + jitter , 0.30 , 0.60 )   jitter ∈ [0, 0.18]
icon_edge_m  = clamp( health_bar_width × 0.42 , 0.45 , 1.20 )
icon_offset_y = health_bar_height × 0.5 + 0.30 × icon_edge_m + icon_edge_m × 0.5
```

**三件必须守住的事：**

1. **`Δyaw` 必须先归一化到 `[-180, 180]`。** 359° 在几何上是「朝左差 1°」，不是「转身 359°」。
   不归一化就会拿 359/520 = 0.69s 去转一个实际只要 0.002s 的角度，转身段直接顶穿启动窗口
   —— 这是实装时真实踩到的缺陷，`verify_monster_startup_roar` 留了断言钉住。
2. **图标尺寸不是常量，按体型算。** 体型输入直接复用现行的头顶血条宽度
   （`HEALTH_BAR_SIZE_BY_KIND`），不新建第二份体型表。钳制 `[0.45, 1.20]m`。
3. **图标必须能提前撤掉。** 死亡 / 硬直 / 房间停用 / 目标失效都要调 `dismiss()`，
   否则会出现「已死还在吼」的假信息。

**图标资产**：FX01-16 `VFX-MONSTER-ROAR-ICON-3D`（v002，2026-10-14 改版）→
`assets/art/vfx/combat_3d/vfx_monster_roar_icon_root_top3d.tscn`（独立 Prefab，纯视觉无碰撞体）。
图形为**红色感叹号**（整支统一纯红，粗黑描边）。贴图 `assets/art/vfx/textures/vfx_monster_roar_icon_atlas_v001.png`
（256²，RGBA 透明底，`gpt-image-2` 绘制；原图留 `art_source/vfx/combat_3d/vfx_monster_roar_icon/source/v002/`）。
摆放与朝向复用头顶血条同族口径：`BILLBOARD_ENABLED` + 关闭深度测试；**不进 `VfxPool3D`**
（每怪一个常驻 Sprite3D，与血条同量级，池化只抬峰值）。

**弹出节奏：四段，第三段是刻意的「停顿」**（业主 2026-10-14 指定「要有弹出停顿一下的动画」）：

| 段 | 区间 | 内容 |
|---|---|---|
| ① 弹出 | `[0, 0.10)` | `scale 0.70 → 1.15`（过冲） |
| ② 回稳 | `[0.10, 0.18)` | `1.15 → 1.00` |
| ③ **停顿** | `[0.18, hold]` | **严格静止**在 `1.00` / 满不透明 |
| ④ 淡出 | `(hold, lifetime)` | 尺寸不变，只降 alpha |

③ 必须是**真静止**（`scale` 与 `alpha` 逐位不变），由验收正面钉住；在停顿段里加缓动或脉动会立刻红。

**图标-血条间隙按比例，不是固定米数**：`gap = 0.30 × icon_edge`。换感叹号后固定 `0.12 m`
会直接贴住血条（感叹号圆点落在方框底部，实测 elite/Boss 档间隙 −1 px 即重叠），
改比例后六档间隙 `+4 → +10 px` 等比、真引擎实拍 `+12 px`。

**Boss 豁免**：显示器 Boss 有自己的完整激活流程（`MonitorBossCombat.activation_completed`），
不得叠加通用启动过程。`MonsterStartupProfile.plays_startup()` 就是这条门禁。

**运行时接线（2026-10-14 已实装）**：

| 位置 | 职责 |
|---|---|
| `Enemy3D._tick_alert_state(to_target, delta, alert_duration)` | `alert` 进 `chase` 的**唯一出口**；返回 true = 本帧被启动过程独占 |
| `Enemy3D._physics_process` | 调用它，返回 true 就 **直接 return**，不跑行动 match —— 这是「不抢跑」的实现点 |
| `Enemy3D._begin_monster_startup(to_target)` | 进入启动过程；Boss / 未重新武装 / 朝向退化三种情况返回 false，退回原 `alert_duration` 口径 |
| `Enemy3D._tick_monster_startup(to_target, delta)` | 段 A 恒定转速转身 → 段 B 起吼弹一次图标 → 到点转 `chase`；全程制动 |
| `Enemy3D._fire_roar_icon()` | 在 `_overhead_health_root` 下实例化 FX01-16，挂在血条槽根 + 偏移 |
| `Enemy3D.transition_to()` | **中断收口**：离开 `alert` 且不是转 `chase` ⇒ `_cancel_monster_startup()`（撤销图标） |

把门禁抽成具名函数（而不是内联在 `_physics_process`）是刻意的：
内联时验收只能自己复刻一遍分支逻辑，会出现「测试绿、游戏红」的假绿 ——
2026-10-14 那次「怪物还是直接冲过来」正是这个形态（公式与 Prefab 全对，状态机却把它跨过去）。

**验收**：`verify_monster_startup_roar` —— 文档数字 ↔ 代码常量逐条比对、窗口两端可达、
段时长可加和、转角归一化（含负向自测）、图标尺寸表逐项一致、偏移不遮血条、Prefab 的 billboard/无深度测试契约、
贴图真实带 alpha、弹出曲线、**体型缩放不被弹出动画覆盖**（回归）、纯视觉无碰撞、`dismiss` 幂等；
**接线**部分另有三组：白盒（驱动真门禁函数）、**端到端**（真 AI + 真 `_physics_process` + 真玩家，
断言「警觉→追击时长」与「警觉窗口内推进距离」）、源码回归钉。
实测端到端：警觉→追击 **0.60s**（窗口 [0.30, 0.60]）、警觉窗口内推进 **0.0000m**、图标实际出现。
负向对照（拆掉门禁）会红 **17 条**，含「短于 0.30s」与「图标从未出现」。
视觉证据：`outputs/monster_roar_icon_size_contact_sheet.png`（六档体型并排对照）、
`outputs/monster_startup_capture.png`（真引擎实拍三帧：背对 → 转身完成 → 吼叫中，逐帧带状态读数）。

### 3.3 普通怪变种（-强化怪）施工口径（2026-10-16）

设计见[怪物设计 §普通怪变种](design/怪物设计.md#普通怪变种-强化怪--2026-10-16-业主设计)。
本节只记施工口径。

**数值唯一真源**：`src/enemy3d/MonsterVariants.gd`（纯数据 + 静态函数、不持节点）。

```text
variant_id      = base_kind + "_strong"
display_name    = 原怪名 + "-强化怪"
倍率            = {hp_mult, damage_mult, scale_mult, attack_range_mult,
                   death_explosion_radius_mult?, projectile_speed_mult?, projectile_range_mult?}
```

**四条不许破的规矩：**

1. **变种不占 `PROFILES` 行。** 数值由 `Enemy3D.profile_for()` 从基类实时派生。
   单独抄一份 = 两份数值，调普通怪时必然漂移 —— 验收正面钉住
   `not Enemy3D.PROFILES.has(variant_id)`。
2. **新增怪种必须逐表登记，漏一处就静默退化。** 各处查表判据都是
   `kind if TABLE.has(kind) else "melee_chaser"` —— 写错名字不报错，只变回小僵尸。
   本次涉及：`MonsterInjector.BASE_ENEMY_TYPES` / `ENEMY_PRESENTATION` /
   `SpawnBoxCatalog.ALLOWED_BOX_TYPES`，以及 `EnemyAvatar3D` 的
   `COLORS` / `FOOTPRINT_PROFILES` / `FORMAL_NORMAL_SCENES`。
   `EnemyAvatar3D` 内部十几处 `match enemy_kind` 已统一改读 `_base_kind`，
   否则变种会掉进程序化外壳分支、拿不到正式模型。
3. **升级点必须在统一出口**（`MonsterInjector._generate_basic_enemy`），不能做在刷怪池里
   —— 远征01 由刷怪盒驱动（`spawn_placements` 优先级最高），做在池子里完全不生效。
   精英传 `allow_strong = false` 禁用升级（身份指派不该被随机改写）。
4. **随机流必须与 `_rng` 分开**（`_strong_rng`，由 `run_seed` 异或常量派生）。
   混进共用流会让既有固定种子的抽取结果整体位移。未配 `strong_variant` 的关卡
   **一次都不掷** ⇒ 未配置关卡行为逐字不变。
5. **按房间禁用（2026-11-10）**：`strong_variant.suppressed_rooms`（room_id 数组）命中当前房间时
   `MonsterInjector._strong_variant_chance()` 返回 0.0 ⇒ 该房不掷骰、不耗 `_strong_rng`。当前房间由
   `MonsterInjector.set_active_room_id()` 注入，`Dungeon3D._spawn_room_enemies()` 是包装函数
   （设置 → `_spawn_room_enemies_impl` → 还原为 `""`），`trigger_extra_wave` 的普通增援分支同样设置/清除。
   核心层不含任何关卡 ID，名单全部来自 `level_plan`；远征01 配置为 `["room_01","room_02"]`、
   `chance = 0.075`（原 0.15 减半）。未配 `suppressed_rooms` 的关卡行为逐字不变。

**弹道下发的两处新旋钮**（原先没有）：

| 常量 | 值 | 说明 |
|---|---|---|
| `Enemy3D.DEFAULT_ENEMY_PROJECTILE_SPEED` | `7.0` | 敌弹基准弹速。原先硬编码在 `_fire_projectile` 里，被所有远程怪与 Boss 技能共用；抽成常量后由 `PROFILES[kind].projectile_speed` 按种覆盖 |
| `Enemy3D.DEFAULT_ENEMY_PROJECTILE_RANGE_M` | `7.0` | 敌弹基准飞行距离（= 1 秒存活 × 7 m/s 的既有事实）。**普通怪与 Boss 不下发此键**，仍走存活时间兜底 ⇒ 行为逐字不变 |

只有声明了 `projectile_*_mult` 的变种会拿到这两个键，因此强化远程怪的子弹变快变远，
而普通远程怪与 Boss 的子弹一个字节都没动。

**顺手修掉的既有缺陷**：`MonsterInjector._death_explosion_for()` 原先在返回时
**丢弃了配置里的 `zone` 段**，而 `Enemy3D._spawn_ground_blast_zone()` 正是靠它才会生成
地面持续伤害场 ⇒ 关卡里写的 `zone`（3 秒烫伤圈）从来没有生效过。现已原样透传。

**验收**：`tests/verification/verify_strong_variant_monsters.gd` —— 定义表自洽、倍率逐条对业主口径、
**12 处登记逐表扫描**、真 `Enemy3D` 实例上的最终数值（生命/伤害/攻击距离/体型/移速不变）、
外观基类与正式模型确实取自原怪、头顶条宽不吃查表默认值、碰撞形状不被放大两遍、
弹道只影响强化远程怪、关卡覆盖派生、自爆半径派生、`zone` 透传回归、
15% 概率统计（n=4000，容差 [0.12, 0.18]）、同种子可复现、未配置关卡不掷骰、精英不被升级。
实测 `STRONG_VARIANT_OK`（samples=4259，0 engine ERROR）。
负向对照：变种 ID 改名 → 红 20 条；`hp_mult` 2.0→3.0 → 红 1 条。

### 3.4 强化怪的红色发光眼与骨骼绑点（2026-10-16）

设计见[怪物设计 §红色发光眼](design/怪物设计.md#视觉区分只放大-15-倍--红色发光眼)。

**表现唯一真源**：`src/enemy3d/StrongVariantEyeGlow3D.gd`（一对自发光眼球 + 一盏弱溢光）。
**眼位唯一真源**：`MonsterVariants.EYE_SOCKETS`（配方，不是绝对坐标）。

**三条不许破的规矩：**

1. **必须走骨骼绑点，不许固定坐标。** 眼挂在 `Head` 骨的 `BoneAttachment3D` 上
   （与保安僵尸背的枪同一套机制）。做成固定子节点则转头时眼睛留在原地，是明显穿帮。
   找不到骨架 / 找不到 `Head` 骨时**明确放弃并告警**，而不是退化成固定节点 ——
   后者会静默穿帮。
2. **眼位必须按模型几何算，不许写死坐标。** 三个模型**都没有 eye 骨**，且小僵尸 /
   保安僵尸的 `Head` 骨 pose 在**胸口**（y≈0.85）而网格的头在 y≈1.5
   —— 骨空间与网格**不同源**（bind pose 的 y 是 −0.890）。所以流程是：
   取**蒙皮后顶点** → 算「头部带最前 z」与总高 → 按配方算模型空间眼点 →
   换算成挂点局部坐标。
3. **眼位配方要另有一份绝对值钉子。** 只断言「配方 ↔ 生效值自洽」不够：
   把 `y_ratio` 从 0.535 改成 0.30，实现跟着用 0.30，两边仍自洽、**测试照样绿**，
   而眼睛已经掉到肚子上（这正是实测踩到的假绿）。
   故 `verify_strong_variant_eye_glow` 里硬编码一份 `DOC_EYE_SOCKETS` 逐值比对。

**四个实测坑（都留在代码注释里，别再踩）：**

| 坑 | 现象 | 正解 |
|---|---|---|
| `BoneAttachment3D` 的 global 含**骨旋转 basis** | 手写「骨位姿求逆」算偏移，眼睛飞到胸口 / 下巴 / 脚底各一次 | 让引擎给挂点世界矩阵、**对它求逆** |
| GLB 是**本帧刚实例化**的 | 同帧读数未解析，眼位算成 0.057（应在脸上） | 分两步：本帧建挂点，**下一帧**算偏移 |
| 保安僵尸身上有把**无蒙皮的枪** | 算进包围盒会把下界拉到 −0.41，眼位比例被算低 0.11 | 只取**有蒙皮**的角色本体顶点 |
| `BoneAttachment3D` 在**自己的通知里**更新 | 同帧 seek 后立刻读 →「骨动 0.27m、绑点动 0m」的假故障 | 读数前 **等一帧** |

**验收**：`tests/verification/verify_strong_variant_eye_glow.gd` —— 配方绝对值对文档、
三个变种各一对红眼、**普通怪一只都不长**（回归钉：曾因 `eye_socket_for` 对基类放行而全怪长眼）、
绑点是 `Head` 骨的 `BoneAttachment3D`、材质真发红光（emission 开 + 色相偏红 + unshaded）、
左右对称、眼位比例对配方、**动画播放下绑点与骨完全同步**、零碰撞体、`dismiss` 幂等。
实测 `EYE_GLOW_OK`（samples=35，0 engine ERROR）。
负向对照：`y_ratio` 改坏 → 红 1 条；绑点改挂 `Root` 骨 → 红 3 条；
让普通怪也放行 → 红 3 条；眼球半径减半 → 红 1 条。

视觉证据：`outputs/strong_variant_eye_glow_evidence.png`（三组「原怪 ｜ 强化怪」头部对照）、
`outputs/eye_confirm.png`（眼位标定图，含烧入刻度线）、
`outputs/ranged_eye_scan.png`（保安僵尸因戴帽需单独标定）。

**已知局限**：标定精度约 ±0.03 m（低模、单 surface、无眼骨，眼球在网格上只有几个面片）。
三个模型的动画以整体位移为主、**几乎不转头**（实测最大头位移仅 1.3~3.4 mm），
所以跟随测试断言的是「绑点与骨**完全同步**」而不是位移量级。

### 3.5 强化怪的枪械掉落（2026-10-18）

业主口径：**枪械只从 Boss 与强化怪出**。强化怪的出枪概率取区间中值 25%。

| 项 | 值 | 事实源 |
|---|---|---|
| 判定 | `MonsterVariants.is_variant(monster_id)`（ID 后缀 `_strong`） | `src/enemy3d/MonsterVariants.gd` |
| 概率 | `STRONG_VARIANT_WEAPON_CHANCE = 0.25` | `src/map/MonsterInjector.gd` |
| 池 | 浅层 `strong_weapon_floor_1` / 深层 `strong_weapon_floor_2` | `src/rewards/RewardPoolRegistry.gd` |
| 件数 | 命中抽 **1 把** | 同上 |

**为什么挂在 `drop_spec_for` 出口**：强化怪由 `_generate_basic_enemy` 的出口统一升级，编成来源有刷怪盒 / 设计源 / 房型公式三条。把追加条目做在出口，三条来源自动全部覆盖，不存在"盒子刷的强化怪不掉枪"这种漏口。

**精英不吃这条通道**：精英的 `is_elite` 是身份指派（`EliteRosterService` 名册 + 词缀），不是随机升级的 `_strong` 变种。精英仍走 `elite_floor_1/2`，但**实际不掉枪**：那唯一一件地面实物被「优先保留备弹」规则占用（见 [04 §22.12 精英遗留](04_技术施工_战斗与局内成长.md)）。`is_elite` 也不吃强化怪的 25% 通道。

**实测**（`tools/probe_weapon_drop_rates`，20000 次/类）：强化怪浅层 25.52%、深层 25.22%。

**远征01 的关卡表例外（2026-11-10）**：远征01 普通怪改为「只掉金币」——`monster_drop_table` 为空清单 + `legacy_fallback = false`，
未登记的普通怪不掉物品。强化怪**不变**：表级开关 `variant_legacy_fallback = true`（默认 false）让 `MonsterVariants.is_variant()`
的怪在 `RewardService._monster_spec_for` 的 full_coverage 早退处放行，继续回退本节的通用公式（含 25% 出枪与 `empty_chance`）。
远征03 不写该开关，行为逐字不变。数据流：`MonsterDropTable.compile` 报告 `variant_legacy` →
`RuntimeRewardCoordinator._monster_drop_variant_legacy` → 击杀请求 `monster_drop_variant_legacy`。

## 4. 遭遇生成接口

关卡提交 `EncounterRequest`：房间 ID、楼层深度、房间类型、主题、预算、生成槽、随机流。怪物系统返回不可变 `EncounterPlan`：敌人内容 ID、修饰器、槽位、出现时点和合法空计划原因。

<span style="color:#2E7D32">**[已实装｜关卡侧]** 已提交内容房不小于30×25m，并包含标准、宽、深、中、大与Boss竞技场；现有刷怪仍按房间类型/难度预算生成，不按面积无上限增怪。独立不可变 `EncounterPlan` 仍待进一步收敛。</span>

<span style="color:#EF6C00">**[Codex补充]** 房间不能在循环中自行随机敌人；否则重载、开门、进入房间可能得到不同列表并破坏清房条件。</span>

### 4.1 运行时遭遇事件（Encounter Event，2026-10-15）

除关卡作者写的刷怪盒之外，运行时还有一条**由调用方发起**的刷怪路径：
`Dungeon3D.start_encounter_event(config)`（契约见
[触发器刷怪设计 §10](design/触发器刷怪设计.md)）。本机制与怪物系统的边界如下：

| 事项 | 谁负责 |
|---|---|
| 怪种合法性 | 怪物系统：普通怪必须过 `MonsterInjector.is_authorable_enemy_type()`；未知怪种与 `boss` 一律拒绝（`enemy_type_not_authorable` / `boss_requires_dedicated_flow`） |
| 数值、AI、掉落 | 怪物系统：遭遇事件**不复制**数值，走 `_make_box_enemy()` → `generate_box_enemy()` |
| 实例化与存活账 | 关卡系统：统一走 `Dungeon3D._spawn_enemy_batch()` |
| 编成（刷几只、什么时候） | 遭遇事件自己的配置 |
| 精英投放 | 精英名册 `EliteRosterService`：遭遇事件只提交预约号，不决定精英是谁 |

**两个归属字段的分工（不许混用）：**

```gdscript
# 遭遇事件写的字段
enemy_data["encounter_event_instance_id"]  # 这一只属于哪个事件实例
# 精英名册写的字段（遭遇事件不得覆盖）
enemy_data["encounter_instance_id"]        # 精英的预约号，用于结算与"同一时刻最多一只同名精英"
```

取归属时**先读事件字段、再退回精英字段**（`_encounter_owner_id()`）。
这样事件完成判定只数自己派发的怪，不会把精英名册的预约号误当自己的。

**撤怪时的精英结算**：`encounter_event_despawn()` 对带 `elite_id` 的敌人调
`EliteRosterService.settle(elite_id, encounter_instance_id, "despawned", ...)`——
撤掉的精英要**正常归还名册**，否则那只精英会一直占着「已在场」的坑位。
撤怪**不伪造击杀、不发奖励**。

**Boss 明确不在这条路径上**：`boss` 类型在配置校验阶段就被拒
（`boss_requires_dedicated_flow`）。Boss 的阶段、激活流程、下行钥匙与隔离提交各有一套
专属链（见 §6），不走普通遭遇事件 —— 免得在这里长出第二套 Boss 流程。

## 5. 12 只唯一精英

2026-11-07 文档同步后，唯一精英仍独立于房间清怪与开门计数。普通敌群清空即可推进波次或完成房间，精英继续作为独立实体运行。收租人的目标规则、等级成长、独立库存、转移提交、武器实例保留、战败与回滚语义以[收租人契约 r15](design/精英02收租人状态与动作契约.md)为目标口径；本施工页只记录接入边界与当前证据，不宣称收租人整体完成。

### 5.1 已冻结规则

- <span style="color:#1565C0">**[用户设计]** 全游戏固定 12 只，每只有稳定 ID、独立名字、功能与档案。</span>
- <span style="color:#1565C0">**[用户设计]** 精英可随机出现、成长、逃脱、获取玩家枪械；同一时间最多存在一只同名精英。</span>
- <span style="color:#2E7D32">**[已实装｜代码核对至2026-08-27]** `EliteRosterService` 以当前 `BaseData 2.0` 的 `elite_archive_records` 为唯一持久化事实源，固定12个稳定ID；预约、确认、死亡/逃脱/反生成结算均原子保存，同一名册成员不能同时进入两个遭遇，加载时会释放不属于有效行动的陈旧预约。</span>
- <span style="color:#EF6C00">**[当前接入为 partial/development]** 12 只精英各有独立行为挂点；“背枪的裂口爬虫”与夺械者“收租人”已有正式投放入口。收租人的等级 XP、独立库存、完整 `WeaponInstance` 转移、下一关真实装备、转移完成门禁、kneel 战败与原子回滚已接入并有专项/真实渲染证据；但战败最终提交事务仍未由真实渲染专项覆盖，且漫游场景仍有 imported UID、材质为空和 physics space 为空警告，因此当前名册仍保持 partial/development。其余 10 只为设计保留或行为雏形。</span>
- <span style="color:#2E7D32">**[首只正式投放｜2026-08-27]** `elite_rift_boar_armed / 背枪的裂口爬虫` 是当前唯一 `deployed` 精英；每次行动以稳定 `run_seed` 从98F、97F、96F中确定一个目标层，再出现在该层随地图种子随机排布出的首个合法 `ELITE` 房。同一行动不会在三层各刷一只。95F及更深楼层不会从未完成名册生成通用外壳；无可投放精英的精英房降级为普通战斗，Boss房保持Boss单独生成。</span>

### 5.2 精英定义与档案分离

`EliteDefinition` 是数据库内容：名字、基础种类、核心机制、成长方向、夺械转译、投放状态、合法楼层和表现。代码事实源为 `EliteContentCatalog`。`EliteArchiveRecord` 是玩家存档：等级、状态、历史、最近出现、夺取模块、悬赏、成长残留和当前预约，事实源为 `EliteRosterService + BaseData 2.0.elite_archive_records`。

禁止把存档记录直接放在场景节点元数据里；场景节点只保存 `elite_id + encounter_instance_id`。

### 5.2.1 档案室首次遭遇登记

`get_encountered_elites()` 由 EliteRosterService 提供已遭遇档案投影：encounter_count/escape_count/death_count 任一为正即公开。reserve 只预约，不解锁；confirm_reservation 成功保存后才计入遭遇并发 roster_changed，失败保持原档案。既有 get_all_elites 保留完整12名册供系统使用。MonsterArchiveMenu 只读已遭遇投影，展示当前等级、状态、stolen_items 的名称/数量、stolen_currency 和 stolen_modules；界面打开时加载，档案变化后刷新。物品与成长的存档和回滚仍由精英档案服务负责。

**遭遇事实的下游用途（2026-11-04）**：`encounter_count > 0` 不只决定档案公开，也是 99F 基地 NPC 首遇提醒的触发条件 —— 首次确认遭遇收租人后回基地，绿苔会站到归航点边上说出用户原话并指向本节的档案终端，跨存档只播一次（判定只读本表，预约不算）。精英侧不拥有这句提醒，出口在[基地NPC §13](20_技术施工_基地NPC.md)，验收 `verify_base_npc_story_beat`。

### 5.3 唯一生成事务

```text
SelectEligibleElite(seed, floor, history)
→ reserve(elite_id, encounter_id)
→ build encounter plan
→ instantiate and bind archive
→ confirm reservation
→ on death/escape/despawn settle archive
→ release reservation
```

同名唯一性以稳定 `elite_id` 为准，不以显示名字符串扫描场景树。游戏崩溃或生成失败后，加载存档时清除没有有效行动事务的陈旧预约。

### 5.4 夺取枪械

1. 记录玩家本次遭遇使用过的枪型内容 ID，以及必要的永久命运槽、子弹和配件能力快照；不取得玩家原始 `weapon_instance_id` 的所有权。
2. 按精英自身转译规则选择可夺取模块。
3. 保存内容 ID、版本和必要数值快照，不保存玩家枪械实例 ID、Node 或 Resource 实例。
4. 下次生成时转换为敌方技能，例如远程弹幕、爆炸区、护盾吸收或召唤武装。
5. UI 和档案展示“夺取来源—转换结果—当前等级”。

<span style="color:#EF6C00">**[Codex补充]** 夺取不应直接复制玩家每秒伤害；以技能模板和强度预算转译，避免高阶玩家制造不可解精英。</span>

### 5.5 首只正式精英内容契约

“背枪的裂口爬虫”仍复用 `melee_chaser` 的生命、导航、碰撞、近战时序与 `armed_rush` 行为，不复制 Brain。`floor_selection_mode=one_per_run_seed` 保证98—96F三选一，楼层规划器继续负责该层精英房位置随机化。正式表现由 `ENM-ELITE-RIFT-BOAR-ARMED-3D` 独立提供：暗红裂口核心、橙色分片甲壳、四爪轮廓、高位双管夺取枪身和青色枪口/裂口能量。GLB只含表现网格与材质，包装场景无碰撞；`EnemyAvatar3D`按 `presentation_scene`加载后关闭通用外壳，`Enemy3D`继续持有原 `melee_chaser` 碰撞事实。

精英头顶条不从 `elite_id` 写死分支，而读取定义中的 `health_bar_profile`：2.05m宽橙框、青色满血/红色低血填充，并在血条上方显示“背枪的裂口爬虫”。普通怪血条与受光文字接口保持不变。后续精英只需扩展 `EliteContentCatalog` 的投放、表现和血条配置，不得复制 `Enemy3D`、`EliteRosterService` 或头顶UI实现。

### 5.6 首只精英成长闭环（2026-08-27）
- “背枪的裂口爬虫”生命降至20%及以下且没有受到致死伤害时进入4.2秒撤离窗；名字变为“背枪的裂口爬虫 · 撤离中”，停止攻击并远离玩家。撤离期间仍可受击和被击杀，不获得锁血或无敌。
- 成功撤离后不产生击杀掉落或精英击杀撤离点，但正常释放精英房清房计数和通路；如果它直接造成玩家死亡，也按成功撤离结算，并记录一次击杀玩家历史。
- 每次成功逃脱只成长一级，上限12级；每级累计生命+8%、接触/技能伤害+4.5%。状态按等级和逃脱次数推进为 `Escaped / Equipped / Growing / RevengeHunter / RegionalBoss / QuasiBoss`。
- `armed_rush` 的副枪追射由内容参数控制：1—4级每3次基础攻击触发，5—8级每2次，9—12级每次触发。该频率成长独立于通用攻击冷却和受光倍率。
- 逃脱时读取玩家当前枪械快照，只保存稳定枪身内容ID、1—3发弹数预算和白名单弹丸特征，最多保留最近3件；不保存玩家 `weapon_instance_id`、Node、Resource或原始DPS。下次遭遇转译为副枪追射弹数与爆炸特征。
- 悬赏按逃脱次数提升至1—5级，对应45/75/115/165/230金币。再次遭遇并击杀后，悬赏作为地面金币掉落，仍需玩家拾取，继续经过当前房间/世界金币倍率。
- 玩家最后伤害来源保存 `elite_id + encounter_instance_id`；只有造成死亡的有效精英来源才获得击杀玩家与逃脱成长，普通怪、环境伤害和过期来源不会误记。

### 5.7 第二只正式精英：夺械者“收租人”（2026-11-03）

`elite_arms_taker / 夺械者“收租人”` 是第二只从 `design_only` 转为 `deployed` 的精英，
每次行动以稳定 `run_seed` 从 94F、93F、92F 中确定一个目标层，再出现在该层首个合法 `ELITE` 房。
**与首只的窗口互不重叠**（首只占 98—96F，本只占 94—92F，95F 是 Boss 层、两只都不进），
由 `verify_second_elite_arms_taker` 与 `verify_first_elite_deployment_flow` 双向钉住。

**这是精英首次使用真骨骼动画。** 首只 `rift_boar_armed` 的表现 GLB 是**纯静态**（`skins=0`、`animations=0`），
完全靠 `EnemyAvatar3D` 的程序化外壳演；本只带 **41 骨 + 18 剪辑**，必须由表现层自己驱动
`AnimationPlayer`。现行接线按[精英02状态与动作契约](design/精英02收租人状态与动作契约.md)使用行动上下文：

```text
Enemy3D._physics_process → EliteArmsTakerCombat.tick() → 状态/命中/取消
Enemy3D._process → presentation_context() → EnemyAvatar3D.sync_elite_presentation()
  └─ 表现根.sync_context() → 唯一play+seek采样点
```

`EnemyAvatar3D` 按表现根是否暴露 `sync_context` 判断骨骼精英能力，并退役外壳bob；内容控制器由Enemy3D按ID组装。纯静态首只精英不挂该控制器。旧 `sync_state` 只保留给资产预览与兼容探针。

**18 条源动作 → 12 态现行映射**（事实源 `EliteArmsTakerCombat.presentation_context()` 与表现采样器）：

| 状态 | 剪辑 | 说明 |
|---|---|---|
| `dormant` | idle | 玩法暂停；可见邻房保持呼吸 |
| `idle` / `alert` | idle | 待机与锁定共用 |
| `patrol` | walk / run / idle | 真实速度与步幅驱动；停止时idle |
| `chase` / `search` / `return` | run | 按**实际速度**改判走/跑，带 0.62 进 / 0.50 出的迟滞 |
| `telegraph` / `attack` / `recovery` | attack_light | 同一行动时钟0–80/30秒；40/30秒判定一次，44/30秒起收招 |
| `stagger` | hit | 受击打断并完整播放2秒 |
| `dead` | death | 立即退出战斗，保留视觉4.6秒后回收 |

**动画母版由 18 条单状态 GLB 合并而成**，不是逐状态挂 18 个场景。
合并脚本 `art_source/.../source/animation/author_merge_animation_v001.py` 自带四条会失败的断言：
骨架一致性（18 条逐条比对 41 个 joints 名）、产物 clip 名齐备、**无多余 clip**、时长误差 ≤1 帧。

**两个实测踩到的坑**（都留在脚本注释里）：

| 坑 | 现象 | 正解 |
|---|---|---|
| `export_force_sampling=True` | 按**整数帧**重采样 ⇒ run 从 0.867s 变成 0.833s，逐条对不上源清单 | 关掉采样，直接导出关键帧，时间戳原样保留 |
| slam 源含**两条** clip | 只有一条挂到 `animation_data.action`，另一条留在 `bpy.data.actions` 被一并导出 ⇒ 产物多一个 `ArmatureAction` | 导出前按名单清理 `bpy.data.actions` |

**资产身份**：`ENM-ELITE-ARMS-TAKER-3D` / slug `enm_elite_arms_taker`，正式目录
`assets/art/enemies/elite_3d/enm_elite_arms_taker/{components,runtime}/<slug>/`，
路径不含版本号（版本号只记在清单、Prefab 根 `metadata/asset_version` 与账本版本列）。
表现场景无碰撞，`Enemy3D` 继续持有 `melee_chaser` 的碰撞、AI、生命、伤害与掉落。

**既有验收入口**：`tests/verification/verify_second_elite_arms_taker.gd` —— 目录布局（含"路径不得带版本号"）、
18 剪辑动画母版（**时长逐条硬编码对源清单**，不是与自己自洽）、41 骨、
**12 态逐态驱动且每态都落到一条真实存在的剪辑**、94—92F 窗口与 98—96F 不重叠、95F 不侵入、
每局三选一覆盖三层、表现场景零碰撞、玩法碰撞半径仍是 `melee_chaser` 基线。
另由 `verify_second_elite_state_flow` 验证真实行动时钟、命中、中断、朝向、循环连续性与回收；`verify_second_elite_state_visual` 使用真实渲染录制移动/攻击/受击/死亡。上述记录只代表相应时点证据，不替代本次新增目标契约。收租人独立库存、提交后转移实体、拖尾完成门禁、XP 四来源、阵营目标、完整 `WeaponInstance` 恢复、跨关真实装备、kneel 战败和整体回滚仍列为待补专项。实测记录见[状态接线r2](development/2026-11-04_arms_taker_state_binding.md)。

**2026-11-08 最终收口状态**：早期 43 项真实渲染与 tactics 257 / roaming 1927 项为当时证据。后续 `verify_arms_taker_revision_visual` 已使用正式远征03场景作为 `current_scene`，经真实生成、受伤和自然物理回调覆盖 `Dungeon3D.commit_arms_taker_defeat`，最终 `checks=472 failures=0`。四例覆盖正常、保存失败回滚重试、堆叠及单件；失败超过跪地时长仍留场，成员按原下标恢复，档案与含完整掉落的 checkpoint 原子提交，成功后自然消失且不走普通击杀。正常/堆叠/单件另验活体重复提交幂等；重试例成功后立即自然释放，不扩大该例的幂等覆盖。最终报告为 `F:/wxgame/ShellStorm2-work/qa/arms_taker_closeout/visual_final_20261108_143029/run/evidence/report.json`（Windows / RTX 3060 / Forward+ / 1280×720）。原双枪命中、双方实际治疗 `+7`、租物拖尾、门边 teleport-out 与跪姿表现同步回归。

最终 roaming `ARMS_TAKER_ROAMING_OK checks=1929`，与上述视觉专项的三类目标警告、脚本错误和泄漏摘要均为 0：共享色盘源 UID/契约统一并完成789消费者重导；入树前预置 `enemy_kind` 的初始化顺序优化已回退；漫游血瓶手调 tick 的 body-space fixture 局部设置 KEEP_ACTIVE 后恢复，不改生产 Enemy3D 的物理规则。观察机位仅冻结玩家并暂停其视野裁剪，敌人/掉落/保存仍自然执行。测试已登记 core/visual，`ELITE-ROSTER` 总体仍 partial；全仓文档历史断链及无关资产命名红项不在本轮完成范围。细节、证据与账本边界见[最终收口记录](development/2026-11-08_arms_taker_defeat_transaction_closeout.md)。

r9 的 `EliteArmsTakerCombat` 在追击中按距离与节奏选择轻扫、重击和屏幕放电，满 6 秒未启动攻击时尝试失联。该控制器管理碰撞暂时关闭、相机外安全落点和显形，并在显形完成帧检查是否衔接屏幕放电。`Projectile3D` 处理母弹落地后的八向电弹，`Player3D` 持有短时定身。实体房间快照保存 8 秒放电冷却的余量，未完成行动恢复到警戒。验收入口为 `verify_arms_taker_tactics`。时序与落点规则见[收租人状态与动作契约](design/精英02收租人状态与动作契约.md)。

#### 5.7.1 定点追加：远征关卡 99 boss 前置房（2026-11-03）

除名册窗口外，房间还能**点名**追加一只精英。远征 99（测试关卡）的 `room_01`
（`start → room_01 → boss`，`boss.parent_key = room_01`，即 boss 前那间）声明了
`"elite_id": "elite_arms_taker"`。

**为什么不用现成机制**：`ELITE` 房型、`spawn_placements` 刷怪盒、`encounter` 触发遭遇
三条路都会**替换**本房编成，而本需求是「保留普通战斗，另加一只」。

**楼层窗口**：远征是单层，`floor_number = 100 - floor_index = 100`，不在 94—92 窗口内。
所以 `MonsterInjector._generate_elite` 增加了**点名**路径 ——
请求带 `elite_id` 时走 `EliteRosterService.reserve()` 直接指派，不查窗口；
**仍受**「同 ID 全局单例 / 预约唯一性」约束。窗口本身没有被放宽。

**消费点**：`Dungeon3D._commit_room_waves`（唯一提交点）。
⚠ 不能放在 `_spawn_room_enemies` 的房型分支里 —— 那个函数有**四条早退**
（触发遭遇 / 和平区 / 只认盒子 / 无盒子不刷），实测 `room_01` 走盒子路径，
放在分支末尾会让追加代码一次都不执行且不报错。

**跨文件契约**（缺一环即静默失效）：设计源 → `LevelPlanLoader.normalize_floor` 白名单 →
`FloorPlanGenerator` 出口白名单 → 房间 `configure`（`Dungeon3D` / `TowerDescent3D`）→ `_commit_room_waves`。

**验收**：`verify_expedition99_pre_boss_elite`（契约，含"不点名时 100 层出不来"的反证）
+ `probe_expedition99_pre_boss_elite`（真实加载关卡，实测 `total=4 ordinary=3 elites=[收租人]`）。

## 6. Boss 与下行解锁

- <span style="color:#2E7D32">**[已实装]** 当前 Boss 具有独立 HUD、阶段变化、召唤/远程等行为和清房结果。</span>
- <span style="color:#2E7D32">**[已实装]** Boss同时保留屏幕顶部总血条和头顶3D红色血条；头顶血条随当前/最大生命更新并保持面向镜头。</span>
- <span style="color:#2E7D32">**[已实装｜2026-10-14血条表现]** 屏幕顶部总血条改为**两层叠放**：下层白色延迟条（`BossHealthBarDelayed`）追赶真实血量，上层红色真实条（`BossHealthBar`，`fill` 仍为醒目红 `0.96/0.13/0.17`）；两者同高同宽、不增加面板高度，追赶速度 `HUD_HEALTH_BAR_DELAY_SPEED = 1.8`（与头顶条同一口径；该常量 2026-10-15 由 `BOSS_HEALTH_BAR_DELAY_SPEED` 改名 —— 它现在同时喂 Boss 屏条与玩家主界面条，名字里不该再只有 Boss）。面板由设计 y `106..160` 上移到 `80..134`（canvas 84.8 → 64.0）以少挡 Boss 本体；新下界由关卡标题带（房间行 14..38、波次行 40..62）的实底 canvas ≈49.6 推导、保留约 14 px 净空，`verify_expedition_monitor_boss_flow` 的重叠阈值同步为 `>= 63.0`。</span>
- <span style="color:#2E7D32">**[已实装｜2026-08-13]** `floor_number % 5 == 0` 由纯数据规划器判定；当前发布候选范围95F、90F、85F分别使用“深渊档案官 / 熔炉狱监 / 空洞合唱团”稳定内容ID、正式GLB、独立三阶段技能袋和独立竞技场GLB。场地随机家具关闭，改用8/6/5组与造型对应的掩体碰撞。</span>
- <span style="color:#1565C0">**[用户设计]** Boss 死亡后必须产生专用下行钥匙，作为下一层路线的唯一权限来源。</span>
- <span style="color:#EF6C00">**[Codex补充]** Boss 系统只发出一次 `boss_defeated` 与奖励清单；关卡系统根据事件签发钥匙并解锁门资格，Boss 脚本不直接寻找门节点。</span>
- <span style="color:#1565C0">**[用户设计]** 95F Boss 的专用门通向95→94真实楼梯间；全游戏关卡内唯一电梯固定在该楼梯间。电梯不是Boss房、普通楼层或随机房间内容。</span>
- <span style="color:#1565C0">**[用户设计]** 玩家进入95→94楼梯后的隔离间前必须收到旧区段未拾取物永久丢失提示；Boss死亡本身不卸载98–95F。</span>
- <span style="color:#EF6C00">**[Codex补充]** 90→89、85→84等后续Boss边界也使用隔离间释放上一Boss区段，但只有95→94楼梯间带电梯。</span>
- <span style="color:#EF6C00">**[Codex补充]** Boss只提供死亡事实和一次性钥匙奖励，不拥有隔离门、区段提交或卸载权限。旧区段只能在玩家完整进入隔离间且后门锁定后由关卡生命周期服务释放。</span>
- <span style="color:#2E7D32">**[已实装｜2026-10-18 掉落契约]** Boss 固定掉 1-2 把远程枪 + 3 件其它 + 1 包弹药，物理总数恒为 5-6 件。枪走独立池 `boss_weapon_floor_N`（`boss_floor_N` 已剔除全部远程枪）；第 1 把 `p=1.0`、第 2 把 `p=0.5`，期望 1.5 把。两个枪条目与非枪条目都必须写 `merge_same_item=false` —— 否则同 id 会被覆盖，实测枪数掉到 1.40、总件数散到 3-7。</span>
<span style="color:#2E7D32">**[已实装]** `BossContentCatalog` 是逐五层Boss内容映射；Boss表现根保留程序模板作低成本回退，正式内容加载后关闭程序外观并启用对应高模。未来85层以下继续按同一接口扩表，不复用当前三只的内容ID和场地资产。</span>

## 7. 怪物与 Boss 三态受光玩法

### 7.1 设计目标与状态契约

所有 `Enemy3D` 实例，包括六种普通怪、唯一精英的 3D 实例和 Boss，都必须拥有独立于 AI 状态、生命阶段和材质表现的受光状态。稳定状态 ID 冻结为：

| 状态 ID | 中文名称 | 判定含义 |
|---|---|---|
| `darkness` | 黑暗中 | 未受到有效太阳直射，也未受到有效人工/随身灯光 |
| `artificial_light` | 受到灯光 | 受到至少一个有效局部灯光照射，且没有太阳直射 |
| `sunlight` | 受到太阳光 | 身体采样点受到主太阳方向光直射 |

状态优先级固定为 `sunlight > artificial_light > darkness`。同一只怪同时处于太阳与灯具照射范围时记为太阳光；太阳被遮挡但仍被灯具照亮时记为受到灯光；两者都无效时记为黑暗中。Boss 的受光状态与 `boss_phase` 正交，切换受光状态不得重置生命阶段、攻击计时或召唤计数。

第一阶段不为三态附加全怪通用伤害、移速或防御倍率，避免未经内容设计就改变全局平衡。受光组件负责给出可靠事实、信号和快照；具体怪物技能按内容表订阅。现有地刺虫显形必须迁移到真实受光事实：受到灯光或太阳直射会显形，完全黑暗时维持伏击；近距离触发和受伤强制显形仍保留。

### 7.2 光源分类

1. **太阳光**：只认关卡显式登记的主 `DirectionalLight3D`，不把 UI 预览灯、资产检查灯、环境色或其他方向补光误判为太阳。
2. **人工/随身灯光**：房间灯、壁灯、路灯、可参与玩法的特殊灯，以及玩家手电筒的环境主聚光与近身环境溢光。玩家手电归入 `artificial_light`，不建立第四种状态。
3. **不参与判定**：`WorldEnvironment` 环境光、背景色、雾光、自发光材质、只照角色层的正面柔光、UI/Viewport 预览灯。它们可以改变画面，但不能改变怪物玩法状态。
4. 每个可参与玩法的灯必须显式加入统一灯光注册组；仅凭节点名称或遍历所有 `Light3D` 猜测类别属于不合格实现。

### 7.3 拟真空间、范围与投影判定

受光判定不得读取屏幕像素、材质颜色或简单的“灯已开启”布尔值，必须使用真实世界空间参数与物理遮挡：

- 每只怪根据当前碰撞体高度建立脚部、躯干、头部三个身体采样点，Boss 和缩放变体随碰撞体同步改变采样高度。
- **太阳直射**：从身体采样点沿主太阳入射方向的反方向发射长距离物理射线。射线在世界静态遮挡层命中屋顶、墙、楼板或其他合格遮挡体时，该采样点处于投影中；没有命中才算太阳直射。不能因为怪物位于“户外房间”就直接判定为太阳光。
- **OmniLight3D**：先检查启用状态、可见性、实际能量、照明层、距离、范围和衰减，再从采样点向灯位发射遮挡射线。
- **SpotLight3D**：除上述条件外，还必须检查光束朝向、锥角、角度衰减和距离衰减。玩家位于怪物附近但手电朝向相反时，不能把怪物判定为受到灯光。
- 局部灯的近身溢光同样必须通过墙体遮挡检测；灯在墙的另一侧不能穿墙改变怪物状态。
- 状态使用身体覆盖率与最低有效照度阈值，不因阴影边缘的单个浮点误差反复跳变。候选状态需连续两次采样一致后提交，死亡或移出场景时停止采样。
- 自身碰撞体必须从射线查询中排除；玩法遮挡层只使用关卡静态世界，不让相邻怪物短暂经过造成整群怪物受光状态闪烁。

可投射视觉阴影但没有物理碰撞的纯装饰网格，无法成为可靠玩法遮挡物。进入正式关卡的屋顶、墙、楼板、遮阳棚和大型实体遮挡物必须同时具备与轮廓匹配的静态物理碰撞；资产验收需要同时检查视觉阴影与玩法射线遮挡。

#### 7.3.1 封顶件（顶盖遮光）硬契约 — 2026-10-12 定

**「画面上有阴影」与「玩法判为投影」是两件事。** 前者是渲染层（`cast_shadow`），
后者只认 `occlusion_mask = 1`（关卡静态世界层）上带 `CollisionShape3D` 的静态刚体。
**只有阴影、没有碰撞的顶盖＝僵尸照样晒太阳。** 远征 01 的 `room_02/06/10` 与
Boss 房就是这条病症的实例：天花板视觉齐全、遮出了阴影，实测仍有 81%~100% 的身体采样点
直达太阳并每秒掉 2% 最大生命。

因此「房间已封顶」的判定**只能**取以下三项全真（缺一即视为未封顶）：

1. **有顶盖件**：房型布局实例清单里存在覆盖整片屋顶的构件；
2. **该 prefab 带 `layer = 1` 碰撞盒**：`metadata/collision_policy = "structural_box_proxy"`、
   `metadata/collision_shape_count = 1`，盒尺寸=组件全包络、位置 `y = +高/2`；
3. **静态场景里真落成同名节点**，且 `authored_layout_room_type_component_count` 计入它。

配套口径（两条都别改）：

- **`slot_role` 必须是 `room_type_component`，不得是 `solid_wall`。** 水平顶盖不是墙：
  写成 `solid_wall` 会被门槽判据（`classify_door_lane`）当墙统计、并挂上语义为四向墙的
  `tower_wall_direction`，污染墙/门槽 lane 台账。
- **顶盖用全包络盒，不照几何切段。** 顶盖全在 `y ≈ 11.15~11.87`，远高于玩家与子弹常用
  高度，包络盒不造成空阻挡；而房型顶盖件（`wall_top_service` / `ceiling_ring_beam`）
  本身是中空周圈，包络盒恰好把周圈内侧封成整片顶盖。

规范落点与守卫：

| 环节 | 位置 | 守卫 |
| --- | --- | --- |
| 顶盖 slug 名单与分类 | `scripts/generate_expedition_room_type_prefabs.py` 的 `TOP_COVER_OCCLUDER_SLUGS` | 生成器内 `assert_top_cover_contract()` 三道门禁：登记了却查无此件 / 命中却没拿到碰撞 / 叫 `ceiling_*` 却没登记，**全部硬失败** |
| 组件 prefab 碰撞 | `assets/art/.../expedition/runtime/room_type_components/*/ceiling_*`、`*/wall_top_service` | `tests/tooling/test_generate_expedition_room_type_prefabs.py` |
| 房间静态场景实例 | `assets/art/.../room_instances/expedition_01/f00_*_static_layout.tscn` | `tests/tooling/test_expedition_boss_ceiling_contract.py` |
| 实测遮光结果 | — | `tests/verification/probe_expedition_room_sun_occlusion.tscn`（逐房沿太阳方向打射线，打印直接见太阳比例） |

⚠ **远征 01 现况（2026-10-12 实测）**：`room_02/03/06/09/10` 与 `boss` 已 0/75 全遮；
`start` 13%、`room_04` 40%、`room_01/05/07/08/extraction` 80% 仍见光 —— 这些房型本来
就不带顶盖件（走廊 / 桥房 / 标准房），仍按 7.3 由 12m 墙高承担部分遮挡，**尚未封顶**。
Boss 房封顶是复用 DB 房已验收的 `ENV-EXPEDITION-L01-DB-CEILING_DECK_40M`，属人工审计加入
（`component_instances.json` 的 `audited_additions`），重跑组件归并工具前必须先并进 Blender 源。


### 7.4 运行时接口

统一受光组件至少提供：

```text
illumination_state: darkness | artificial_light | sunlight
illumination_state_changed(enemy, previous, current, context)
sun_exposure_ratio
artificial_light_contribution
dominant_light_instance_id
dominant_light_kind: none | sun | omni | spot | flashlight
last_sample_world_position
```

`Enemy3D.get_state_snapshot()` 必须包含这些字段，供自动化、调试 HUD、Boss 行为和后续内容技能使用。存档不保存瞬时受光状态；读档、进房、开门或灯光开关后按当前世界重新计算，避免把旧场景的光照结果带到新场景。

### 7.5 性能与稳定性预算

- 受光采样频率基线为每只怪 8–10 Hz，按实例 ID 错峰，不能让所有怪物在同一帧集中射线。
- **同类分离的重算频率为每只怪 20 Hz（每 3 物理帧一次），按实例 ID 错峰，中间帧复用上一次的推力向量。** 不得退回「每物理帧每只怪一次」：分离用的 `GameplaySpatialRegistry3D.query_radius` 单次实测量级 10² 微秒，而 `Dungeon3D.ENEMY_PREACTIVATION_RANGE = 38m` 下同时激活的怪可达数十只，每帧每只一次会把 60FPS 的物理预算吃光（实测 120 只 ⇒ 物理帧 42ms，掉到 24FPS）。守卫断言在 `verify_3d_enemy_behavior_flow` 第 9 条，用查询计数而非耗时判定。
- **`GameplaySpatialRegistry3D` 的桶 key 必须保持无分配的整数打包，桶扫描范围必须按 `ceili(radius / BUCKET_SIZE_M)` 取，不得加余量系数。** 该函数是受光采样、枪声广播和同类分离三处的共同底座，任何一次调用都为它付出成本。
- 光源列表由注册组缓存；灯具增删时更新，禁止每只怪每次采样递归扫描场景树。
- 局部灯先做距离、锥角、能量和层掩码的廉价粗筛，再按理论贡献排序，只对最可能生效的少量候选发射物理射线。
- 太阳射线和局部灯射线使用固定上限；没有有效灯光候选时不得产生局部灯遮挡射线。
- 灯具关闭、能量归零、移出树、释放或房间卸载后必须安全失效，不保留悬空节点引用。
- 状态切换使用两次采样确认；强制刷新接口用于首次生成、灯光开关和专项测试，避免玩家看到超过一个采样周期的错误状态。

### 7.6 三态专项验收

- [x] 六种普通怪、唯一精英兼容实例与 Boss 均拥有相同三态接口和状态快照。
- [x] 无太阳、无灯时稳定为 `darkness`。
- [x] 室内房间灯开启且无遮挡时为 `artificial_light`；关灯后回到 `darkness`。
- [x] 玩家手电只有在开启、有电、目标位于真实光锥和范围内且无遮挡时才判为 `artificial_light`。
- [x] 手电朝后、超出距离、隔墙或电量耗尽时不能照亮怪物。
- [x] 户外太阳直射时为 `sunlight`；走入墙、屋顶、楼板或遮阳棚投影后降为 `artificial_light` 或 `darkness`。
- [x] 投影内有房间灯时为 `artificial_light`，离开投影重新直射时太阳状态覆盖灯光状态。
- [x] 阴影边缘移动不会逐帧抖动，灯具开关后在规定采样延迟内稳定切换。
- [x] 地刺虫不再使用“手电开启即扩大圆形半径”的旧判定，背对、隔墙手电不能显形它。
- [x] Boss 在三个受光状态间切换时，生命阶段、技能计时、召唤次数和掉落事务不被重置。
- [x] 30只敌人与正式房间灯数量下，错峰采样无集中尖峰、悬空引用或卸载报错。

### 7.7 三态战斗效果与临时头顶标识

三态不仅提供事实，还直接进入怪物战斗运行时。效果基线冻结为：

| 受光状态 | 移动速度 | 攻击频率 | 生命效果 | 测试标识 |
|---|---:|---:|---|---|
| `darkness` 黑暗中 | 现有值100% | 现有值100% | 无 | 冷紫色单段标记 |
| `artificial_light` 受到灯光 | 现有值40% | 现有值100% | 无 | 青蓝色双段标记 |
| `sunlight` 受到太阳光 | 现有值100% | 现有值100% | 每秒损失最大生命2% | 暖黄色三段标记 |

2026-11-02用户试行口径：人工光只降低自主移速，移动动画随实际位移减慢；攻击冷却按真实秒推进，攻击伤害、前后摇、射程、弹速和连发间隔不变。移动修饰只计算最终值，禁止反复乘写基础Profile或重置动作相位。攻击动作按权威进度采样；移动淡化被攻击打断时当帧取消。寻路与动画回归入口为 `verify_enemy_light_motion_regression`。太阳伤害为独立环境伤害通道，每1秒结算一次、最低1点，可击杀普通怪和 Boss，并正常触发生命条、伤害数字、死亡、掉落和清房事务；不复用武器 DOT，避免覆盖燃烧等持续伤害。

临时验收 UI 挂在现有 `OverheadHealthBar` 根下，并放在血条前方显示中文文字：黑暗为`暗`、人工灯光为`亮`、太阳直射为`太阳`。文字始终面向镜头并随状态立即更新；发布前可由统一调试开关关闭，但测试快照必须保留 `illumination_ui_state / color / text`。

### 7.8 独立怪物 AI 管理器与视野系统

小僵尸的原地近战由 `Enemy3D._tick_chase` 负责到位等待与发起前摇，由 `_perform_attack` 和胖子僵尸共用正面近战命中分支。`_last_attack_result` 记录 `hit` 或 `miss`，收招结束释放攻击令牌。普通与强化小僵尸走同一逻辑，独立精英「背枪的裂口爬虫」沿用 `armed_rush`。见[小僵尸近战行为](design/怪物设计.md#小僵尸近战行为)。

原先 `Enemy3D` 内嵌最近玩家搜索、视线、记忆、搜索和追击判定；**当前正式工程已接入** `MonsterAIManager` / `MonsterVisionSystem3D` 作为感知与调度层，`Enemy3D` 仍执行移动、攻击、生命和有限状态切换。下列结构是现行分工与继续收敛的目标，不再把“全无管理器”描述为当前事实：

```text
MonsterAIManager（全局登记、错峰调度、感知记录、策略选择）
└─ MonsterVisionSystem3D（距离、水平视野角、物理遮挡、目标身体采样）
   └─ Enemy3D（只执行移动、攻击、受击、动画与有限状态切换）
```

`MonsterAIManager` 只返回不可变决策快照，不直接写敌人 Transform、生命或攻击计时；`Enemy3D` 根据快照执行已有 `idle / patrol / alert / chase / search / telegraph / attack`。稳定感知字段至少包含：

```text
awareness: unaware | proximity_contact | sound_contact | visual_contact | flashlight_contact | room_light_search | seek_darkness | lost_contact
engagement: idle | alert | combat
target_instance_id
target_visible
target_position
last_known_target_position
stimulus_position
stimulus_kind
vision_range
vision_angle_degrees
line_of_sight
light_response_policy
decision_age
```

视野水平夹角为120°，动态视距按怪物自身所处环境采用黑暗8.5m、人工灯13.5m、太阳15.5m。4.8m内侧后方接近只产生 `proximity_contact + alert`，仍受墙体遮挡且不授权玩家目标；玩家进入真实视锥并无遮挡后才产生 `visual_contact + combat`。已警觉怪物保留1.15秒最后已知位置记忆；未看见玩家时禁止直接把最近玩家世界坐标写入搜索目标。视野射线排除怪物自身，目标使用躯干采样点，墙体、关闭的门、楼板等静态碰撞可遮挡。

动态进入战斗采用两层模型：房间灯光变化、近距存在、开门与开容器声音只进入 `alert`，怪物先停顿转向并调查事件位置；视觉确认、玩家前向探照灯真实命中或武器实际命中才进入 `combat`。门声半径6.5m、容器声半径8m，实墙后的有效范围缩减到45%；声音事件只传位置，不传玩家引用。未被灯光实际覆盖的怪物不因开灯响应。

玩家武器造成实际命中时，投射物和范围武器必须把攻击者实例传给 `MonsterAIManager`。受击仇恨无视普通视距和视锥，持续8秒并锁定攻击玩家；不能只有伤害数值而丢失攻击来源。房间未激活时继续遵守关卡隔离暂停AI，不允许相邻未进入房间的怪物跨墙追击。

光照刺激规则：

1. 玩家手电主光束或环境溢光真实照到怪物时，AI能追溯该灯光所属玩家。所有怪物先进入警觉；追光型向玩家最后已知位置逼近，避光型短暂朝向来源后优先寻找黑暗。
2. 房间大灯、路灯或信标从关闭变为有效照明时，范围内怪物进入 `room_light_search`，只搜索自身附近和灯具方向，不得因此获得玩家坐标；看见玩家后才转 `visual_contact`。
3. 避光型通过候选方向粗筛与真实受光查询选择可达的黑暗位置；找不到黑暗点时才远离主导灯光，不能直接穿墙或瞬移。
4. 太阳直射不会凭空暴露玩家。避光型会寻找投影，其他类型维持原战斗目标并承受太阳持续伤害。
5. 光源开关、玩家关闭手电、遮挡变化或灯具卸载后，刺激必须按记忆时限自然失效，不能持有悬空光源/玩家引用。

首批策略表：

| 怪物 | 光照反应策略 |
|---|---|
| 小菌猪、壳甲卫兵、炸弹果、Boss | `light_hunter`：手电命中后追向所属玩家；大灯开启后搜索 |
| 孢子射手、蜂巢怪、地刺虫 | `darkness_seeker`：手电命中先警觉来源，随后优先移动到黑暗候选点；大灯/太阳下寻找投影 |

管理器按实例错峰更新感知，普通更新频率8–10Hz；视觉接触、手电命中、灯具开关提供强制刷新。感知系统先做距离和视锥粗筛，只有候选目标才发射视线射线。AI管理记录不进入长期存档，读档后从当前场景重新感知。

### 7.9 AI、视野与光照效果专项验收

下列勾选是原专项的历史核签范围，不代表 2026-09-24 工作区重新执行真渲染或性能长测。

- [x] 黑暗状态保持当前速度、攻击频率与生命，不发生累计数值漂移。
- [x] 普通灯光状态的最终移动速度为黑暗基线40%、攻击频率为100%，反复切换后可准确恢复100%。
- [x] 太阳直射每秒扣最大生命2%，进入投影立刻停止，死亡仍完成掉落与清房事务。
- [x] 三态头顶标识位于血条前方，显示`暗 / 亮 / 太阳`并与状态快照一致。
- [x] `MonsterAIManager` 与 `MonsterVisionSystem3D` 独立存在，`Enemy3D` 不再自行扫描最近玩家作为未授权目标。
- [x] 玩家位于视野范围、视锥且无遮挡时产生 `visual_contact`；背后、超距或隔墙时不可见。
- [x] 玩家进入4.8m侧后方时只触发警惕与调查且不泄露目标；进入真实视锥才升级战斗；远距离命中怪物后8秒内锁定攻击者。
- [x] 黑暗/人工灯/太阳的动态视距分别为8.5m/13.5m/15.5m，切换光照后决策快照同步更新。
- [x] 开门与开启容器广播有遮挡衰减的位置声音，范围内怪物进入警惕而非直接获得玩家目标。
- [x] 手电真实命中后可追溯所属玩家；追光型朝玩家移动，背向、隔墙、关灯或耗尽不产生刺激。
- [x] 避光型在灯光/太阳下优先选择真实黑暗候选点，不穿墙、不瞬移。
- [x] 室内大灯开启只触发局部搜索，不泄露未看见玩家的位置；实际看见后才进入追击。
- [x] Boss 的AI感知、受光削弱和太阳伤害不重置Boss阶段、技能计时和奖励事务。
- [x] 30只怪物下感知与受光均错峰，视线/灯光射线有固定上限且无每怪新增管理节点。

### 7.10 死亡到奖励的现行交接（ENEMY-AI → REWARD-SERVICE）

`Enemy3D._die()` 在 `dead` 状态幂等守卫后停止碰撞，发 `killed(enemy,get_enemy_data())`；`Dungeon3D` 在房间装配时订阅该信号。场景 `_on_enemy_killed()` 先通过已登记实例成员资格幂等提交离场（移除引用、扣存活数），再递增本局击杀并发布事件；逃脱共用同一离场事务，避免同步订阅者重入修复时重复扣数。以 `enemy.room_id + persistent_id` 构造奖励事件 ID，并把房间 `reward_plan` 与敌人数据交给 `RuntimeRewardCoordinator.resolve_kill()`。返回权威 `grants[]` 后，场景只在 currency grant 上应用房间倍率，再延迟交给 `RewardSink.apply_ground()`；落地失败按报告拒绝，不得当成已发。清房/增援/撤离信标由 `_resolve_room_enemy_departure()` 按剩余敌人和波次继续编排。怪物只报告死亡事实，不直接修改玩家背包或 `BaseData`。

当前 `killed(enemy,loot:Dictionary)` 的第二参数实际承载 `get_enemy_data()`，不是已生成物品；信号名/参数旧命名不可被消费方误解成“掉落已成功”。**未实现的目标**：统一跨远程/近战/敌人攻击的命中上下文，以及一份独立于 `Dungeon3D` 的死亡→奖励命令/结果 schema；目前正式房间与清房流程仍由场景编排。验收应分别检查重复死亡不二次发信号、无效房间奖励被拒绝、真实生成数与UI提示一致；现有 `verify_reward_ground_handoff` 覆盖其中地面交接，不能替代整套 AI 流送与光照验收。

## 8. 施工阶段

1. 固定 `EncounterRequest / EncounterPlan`，让正式 3D 成为唯一刷怪入口。
2. 建立 12 行 `EliteDefinition` 并实现 `EliteRosterService`。
3. 以正式 3D 名册重新实现两只历史原型及存档迁移；旧 `RoomGameMode` 运行依赖已清除。
4. 实现唯一预约、成长结算和夺械转译。
5. <span style="color:#2E7D32">**[已完成首段]** Boss死亡签发一次性下行权限，并与95→94楼梯、唯一电梯、隔离提交和98–95F卸载完成专项联测；存档幂等恢复待补。</span>
6. <span style="color:#2E7D32">**[已完成]** 实现统一三态受光组件、太阳/局部灯注册、真实范围与遮挡判定，并迁移地刺虫显形逻辑。</span>
7. <span style="color:#2E7D32">**[已完成]** 实现血条前方的`暗 / 亮 / 太阳`文字标识、独立 `MonsterAIManager` 与 `MonsterVisionSystem3D`，并补齐近距离、手电筒和受击仇恨驱动。</span>
8. <span style="color:#2E7D32">**[进行中]** 首只正式精英已完成投放、成长、逃脱、夺械、悬赏与真实渲染验收；其余11只仍需逐只补独立资产、成长内容、投放表和场景验收。</span>

## 9. 验收标准

- [x] 六种普通怪与Boss统一应用普通HP×3/Boss HP×10、全体速度×0.70、全体旧资产尺寸×0.70，并在新基础上应用可读物种体型层级；专项检查最终生命、速度、世界碰撞半径、头顶血条和受击3D飘字。
- [x] 怪物与玩家共用同一套重力与地面口径：无承重面会下坠、44° 以内坡度可走上走下、不会爬到阻挡顶面，也不会被同类挤到地板以下；怪与怪按距离权重水平分离，不叠加穿模。掉出可行走层（低于出生点 15m）直接判死而不是拉回，且一层楼梯落差（12m）不会误杀。`verify_3d_enemy_behavior_flow` 覆盖。
- [ ] 开门创建的敌人实例与进房激活的是同一批对象。
- [ ] 敌人生成失败有诊断并能安全结束房间，不会卡死。
- [x] 12 个精英稳定 ID 唯一，任意时刻同一 ID 最多一个预约/实例。
- [x] 首只“背枪的裂口爬虫”残血逃脱、死亡、房间休眠恢复和陈旧预约清理均接入正式3D；其余11只随正式投放逐只验收。
- [x] 首只“背枪的裂口爬虫”成长与夺取枪械可跨局保存，并在正式3D再现生命、伤害、副枪频率、弹数/爆炸转译和悬赏。
- [ ] 旧精英档案能够迁移，失败时保留备份且不生成重复精英。
- [x] Boss死亡事件通过`was_cleared`门禁只在首次清房签发一次专用下行权限；95→94门消费后归零。
- [ ] 95F、90F、85F……必然生成不可绕过 Boss 遭遇，普通层不误生成 Boss。
- [ ] 普通钥匙不能开启 Boss 下行门，专用钥匙不能开启普通门。
- [x] 98–95F只在玩家确认隔离并跨过隔离前门时卸载；Boss死亡、下行门开启和楼梯阶段不会直接卸载。
- [x] 首段生成快照中关卡内电梯只在95→94出现一次；普通层为0。90F、85F后无电梯规则已由生成分支固定，连续区段实机巡检待补。
- [ ] 更换敌人 Mesh/动画不改变 AI、碰撞、生命、技能与掉落。
- [x] 首只“背枪的裂口爬虫”仅在98—96F投放，拥有独立GLB/PackedScene、可辨识背枪轮廓和带名字的专属血条；模型无玩法碰撞，正式实例仍使用基础小菌猪碰撞。
- [ ] 其余11只逐只完成独立美术、专属血条/提示、合法楼层与实机场景验收后再从 `design_only` 改为 `deployed`。
