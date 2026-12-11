# `ranged_caster` 正式名与账本对齐：孢子射手 → 保安僵尸

日期：2026-12-10；功能ID：ENEMY-AI / ASSET-PIPELINE；工程版本：0.1.0；工作区基线：`62b88c52`（保留本机未提交改动）。
交付：工作区修改，未提交、未打包。

## 0. 来源与口径

业主原话：「账本和游戏内的命名不匹配」。

### 0.1 先做全表对照，而不是直接改

四处名字来源一次对齐（脚本 `_scratch/naming_diff.py`，一次性用途，不入库）：

| 来源 | 条目数 | 取名字段 |
|---|---:|---|
| `assets/registry/ledgers/ShellStorm2_敌人账本_v001.xlsx`《资产主表》 | 68 行 | `B` 中文名 / `E` 逻辑ID |
| `src/map/MonsterInjector.gd::BASE_ENEMY_TYPES` | 50 键（含 3 个强化怪） | `name` |
| `src/enemy3d/CrtEnemyRules.gd::PROFILES` | 6 键 | `name` |
| `src/enemy3d/BossContentCatalog.gd` | 4 条 + 武装平台硬编码 | `display_name` |
| `docs/v0.1/data/怪物掉落表_地图x怪物.csv` | 仅表头 | `怪物` 列（无数据行，见 §3.4） |

结论：**玩家可见的错位只有一条** —— `ranged_caster`。其余差异都是「资产名 vs 显示名」的合法区别
（账本 `ENM-BOSS-ARCHIVIST-95` 的「深渊档案官」与名册同名，而 `ENM-BOSS-MONITOR002-3D` 的
「Boss002 显示器 MONITOR.EXE」带资产编号前缀），或未投放条目。

### 0.2 `ranged_caster` 的证据链

| 层 | 值 | 判定 |
|---|---|---|
| 账本 r7 `ENM-RANGED-SPORESHOOTER01` | **保安僵尸**（v004，状态「已完成」） | 正式名 |
| 账本 r7 别名列 | 「保安僵尸; **孢子射手（旧程序名）**」 | 明确标注旧名 |
| `MonsterVariants.gd:123` | `"display_name": "保安僵尸" + DISPLAY_SUFFIX` | 强化怪已用新名 |
| `Enemy3D.gd:1492-1494` | 兜底 `enemy_data["name"] = "保安僵尸"` | 兜底已用新名 |
| `MonsterInjector.gd:17` | **孢子射手** | ← 唯一没跟上的 |

补充证据：`docs/v0.1/development/2026-10-16_strong_variant_monsters.md` 明写
「『警察僵尸』就是项目里的**保安僵尸**（`ranged_caster`，旧名孢子射手）」；账本 r7 备注写
「警察僵尸2.5替换旧ranged_caster表现…保留AssetID/逻辑ID/**中文名保安僵尸**」。
⇒ 是代码侧漏改，不是账本写错。

### 0.3 为什么验收没抓住（这轮一并补上）

`verify_strong_variant_monsters.gd::_check_names()` 原来只比两组：
① `MonsterVariants.display_name_of(variant)` == `DOC_NAMES[variant]`
② 编成表 `data["name"]` == `DOC_NAMES[variant]`

**两组都不看「变种名是不是从原怪名派生的」** —— 于是「原怪叫孢子射手、变种叫保安僵尸-强化怪」
这种自相矛盾可以长期两边都绿。变种表的 `display_name` 又是手写的字面量（不是从注入器推导），
两份名字各写各的，漂了也没人报。

## 1. 实现（逐文件）

| 文件 | 改动 |
|---|---|
| `src/map/MonsterInjector.gd` | `BASE_ENEMY_TYPES.ranged_caster.name`：`孢子射手` → **`保安僵尸`**；加 4 行注释记沿革与「AssetID 是稳定字段，只有中文名跟着改」 |
| `tests/verification/verify_strong_variant_monsters.gd` | `_check_names()` 新增**派生守卫**：`display_name_of(variant)` 必须字面等于 `BASE_ENEMY_TYPES[base].name + DISPLAY_SUFFIX`，逐个变种断言 |

只改 1 个字符串 + 1 条断言。**AssetID / 逻辑ID / 文件路径 / 变种倍率 / 血量 / 弹道一律未动。**

## 2. 验收

隔离 `APPDATA` / `LOCALAPPDATA` / `XDG_DATA_HOME` 到 `I:/ss2_probe_appdata/naming_*`（Autoload 启动前），
`godot --headless --path . --scene res://tests/verification/verify_strong_variant_monsters.tscn`。

| 轮次 | 退出码 | 结果 |
|---|---|---|
| 改后 | **1** | `STRONG_VARIANT_FAIL: 6 failures (samples=44274)` |
| 改前（`git stash` 两文件，同工程其余改动保留） | **1** | `STRONG_VARIANT_FAIL: 6 failures (samples=44270)` |

**反向对照（逐条相同 ⇒ 非本次引入）**：

```
3 ERROR: ranged_caster wrong actual bullet speed
3 ERROR: ranged_caster_strong wrong actual bullet speed
```

改前改后 `grep -c "^ERROR"` 均为 6，`sort | uniq -c` 输出逐字一致。
`samples` 44270 → 44274 的 **+4** 正是新增的 4 条派生守卫，全部通过。

> 弹速红项（断言 `bullet.speed == 9.1 / 7.0`）是既有债务，成因与本轮无关：
> 命中弹速走 `_fire_projectile` 的 profile 派生，而 `ranged_caster` 这一族在远征关卡里
> 还会被 `monster_rules.projectile.visual_scale` 等关卡段影响。**未在本轮修改**，
> 记在 §3.5 待办。

文档门禁：`python3 scripts/check_documentation_contracts.py` → exit 1，**7 条既有断链**
（`docs/CREATION_PIPELINE_OUTLINE.md`、`docs/PRODUCTION_FRAMEWORK.md`、
`2026-11-17_small_zombie_v007_eyes_head.md`、`2026-11-18_enchant_hit_feedback.md` 共 7 处引用）。
全部是历史记录文件缺失，本轮未删任何文件（`git status docs/` 中无这些路径），
非本次引入。

## 3. 未做项与待裁决

1. **`boss` = 「准首领」 vs 账本 r12「深渊 Boss」** —— 未改。`BASE_ENEMY_TYPES.boss.name`
   实际是**死值**：Boss 走 `_generate_boss()` 生成「Boss 第%d层」或名册 `display_name`，
   `_generate_basic_enemy("boss")` 无调用点（怪物池不含 boss）。改了没有可见效果，故不动。
2. **`boss_monitor002`**：名册「MONITOR.EXE 显示器」 vs 账本 r20「Boss002 显示器 MONITOR.EXE」。
   属「资产名带编号」的合理差异，未改。
3. **`elite_spore_devourer` = 「吞弹者·孢子射手」**（`EliteContentCatalog.gd:38`，`DESIGN_ONLY`）。
   基础怪改名后，这个精英专名里的物种名还是旧的。**是否改「吞弹者·保安僵尸」属产品命名决定**，
   本轮不动，等业主拍板。
4. **`fat_zombie21`**：账本 r57「胖子僵尸2.1」有行，`BASE_ENEMY_TYPES` 无行（2026-12-10
   HP 核查已记为隐患：若经注入器刷出会落回 `melee_chaser` 的 25 血/「小僵尸」名）。本轮不动。
5. **弹速红项**（§2）独立议题，不在命名范围内。

## 4. 影响面

- **存档**：全仓无敌人数据落盘（`grep -rn "enemies" src/core src/game src/progression` 为空），
  改名不触碰旧档。`Enemy3D.gd:1487` 的「小菌猪 → 小僵尸」兼容层与本条无关，保留。
- **显示链**：`enemy_data["name"]` 供头顶条/击杀提示/掉落记录（`TowerDescent3D.gd:941` 等）读取，
  玩家侧从「孢子射手」变为「保安僵尸」，与账本/强化怪/兜底三处统一。
- **未做真实渲染复核**：只验到编成表字段；名字是否在 HUD/击杀提示上正确刷新走
  `enemy_data.get("name")` 原路径，本轮未改动显示代码，也未实拍。
