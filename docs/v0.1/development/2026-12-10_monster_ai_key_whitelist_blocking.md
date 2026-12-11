# 新增的 `monster_ai` 键白名单把远征00 整关拒启

日期：2026-12-10；功能ID：LEVEL-PLAN / ENEMY-AI；工程版本：0.1.0；工作区基线：`62b88c52`（保留本机未提交改动）。
交付：工作区修改，未提交、未打包。

## 0. 现象（业主原话）

「为什么我开编辑器启动进不去游戏变成这样了」+ 截图：标题「弹壳风暴2 · 远征启动失败」、
状态行「远征启动失败：**远征规划无效，拒绝启动**。请通过暂停界面退出当前场景。」，
玩家锁在空场景里，HUD 只剩血条与 `GOT 0件`。时间 14:24，紧接 14:22 那次交付。

## 1. 定位

### 1.1 截图里那句话是**固定串**，不是真因

`TowerDescent3D.gd:1502` 发现 `_expedition_bootstrap_failed` 为真时，一律报
`_fail_expedition_bootstrap("远征规划无效，拒绝启动")`。真正的失败原因由
`_mark_expedition_bootstrap_failed(reason)` 只送进 `push_warning`（输出面板），
**用完即丢** —— 所以截图上看不出是缺资源、规划校验还是楼层提交。

### 1.2 探针跑一遍生成路径，真因一条就出来

`tests/verification/probe_monster_ai_valid.gd`（一次性，已删）直接调
`FloorPlanGenerator.generate_from_level_plan()` 与 `LevelPlanValidator.validate_level()`：

```
expedition_00 rot=180 valid=false errors=["encounter_monster_ai_unknown_key:room_01:crt_wake_link_radius_m"]
expedition_00 rot=0   valid=false errors=["encounter_monster_ai_unknown_key:room_01:crt_wake_link_radius_m"]
expedition_01 rot=180 valid=true  errors=[]
expedition_01 rot=0   valid=true  errors=[]
```

### 1.3 根因

`2026-12-10_monster_naming_alignment.md`（14:22）这一轮的 `LevelPlanValidator.gd` 新增了
`_validate_monster_ai()` + `MONSTER_AI_NUMERIC_KEYS` 白名单。白名单按设计稿写了 9 个键，
**但真实读点不止 9 个**：

| 键 | 真实读点 | 白名单（改前） |
|---|---|---|
| `vision_range_dark_m` / `_artificial_m` / `_sunlight_m` / `proximity_awareness_m` | `MonsterAIManager.gd:621,949,953,958` | 有 |
| `engage_distance_m` | `Enemy3D.gd:2785` | 有 |
| `pursuit_range_m` / `pursuit_memory_sec` | `MonsterAIManager.gd:755,757,778` | 有 |
| `ally_combat_radius_m` / `alert_share_radius_m` | `MonsterAIManager.gd:803,826,844,878` | 有 |
| **`preactivation_range_m`** | `Dungeon3D.gd:2659` | **缺** |
| **`lost_sight_sec`** | `Enemy3D.gd:2801` | **缺** |
| **`crt_wake_link_radius_m`** | `Enemy3D.gd:2475-2479` | **缺** |

远征00 `floors/floor_00.json` 的 `room_01.encounter.monster_ai` 正好写了
`crt_wake_link_radius_m: 12.0`（2026-12-09「四台电视怪 12 m 警告式联动」那轮加的，
`2026-12-09_exp00_spawn_roster_rework.md`）⇒ `encounter_monster_ai_unknown_key` ⇒
`plan.valid=false` ⇒ `_build_expedition_records()` 判「远征单层规划为空或校验失败」⇒ 拒启。

**这是「新门禁把合法数据判成非法」，不是数据写错。** 校验器要求的键集合必须等于真实读点集合，
照设计稿抄必然漏 —— 漏一个就把整关拦死。

## 2. 修复

| 文件 | 改动 |
|---|---|
| `src/map/LevelPlanValidator.gd` | `MONSTER_AI_NUMERIC_KEYS` 补 `preactivation_range_m` / `lost_sight_sec` / `crt_wake_link_radius_m`，按「视觉·追击·群体·预激活·CRT」分组并注明读点出处；段头写明「本表必须等于真实读点集合」及本次翻车经过 |
| `src/world3d/TowerDescent3D.gd` | 新增 `_expedition_bootstrap_failure_reason`，`_mark_expedition_bootstrap_failed()` 记录真因；`_ready` 失败分支改用真因（空才退回固定串）。标题文案不变 |

## 3. 验收

| 项 | 结果 |
|---|---|
| 探针（改后） | `expedition_00` 两种旋转 `valid=true errors=[]`；`expedition_01` 同 |
| `verify_expedition_level00_flow`（headless，隔离 `APPDATA`/`LOCALAPPDATA`） | **`EXPEDITION00_FLOW_OK checks=1629 failed=0`** 全关真实装配：10 房刷怪、秘密房灯光、boss、撤离 |
| `verify_level_plan_design_source` | `LEVEL_PLAN_VALIDATE_FAILED levels=3 failed=1`，红项 2 条 `room_overlap:room_10:boss` / `room_overlap:boss:extraction`（expedition_01）—— 改前同集合，既有债务 |
| `check_level_decoupling.py` | exit 0，`violations=0` |
| `check_asset_runtime_naming.py` | `ASSET_RUNTIME_NAMING_OK`，无新增带版本资产 |

## 4. 未做 / 遗留

1. **没在编辑器里真跑一次**：验收是 headless 全关流程，业主需自己在编辑器启动确认画面正常。
2. `room_overlap:room_10:boss` / `room_overlap:boss:extraction` 是 `validate_level()` 静态核对里的
   既有红项（两关都有），与运行时生成路径（`validate_normalized`）不同源，本轮不动、不放宽。
3. 白名单仍是「手抄读点」：真正的长期解是让读点自己登记键名（例如 `ai_param_for` 走同一个常量表），
   但那要改 `Enemy3D` / `MonsterAIManager` 的取参签名，本轮不做。
