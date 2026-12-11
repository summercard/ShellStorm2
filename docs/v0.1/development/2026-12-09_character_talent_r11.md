# 2026-12-09 · 角色天赋 r11：三主题十五项主动技能与百级成长模型

日期：2026-12-09  
功能ID：`TALENT-PROGRESSION / SPECIAL-ITEMS`  
工程版本：`0.1.0`  
设计修订：`character-r11 / SPECIAL-ITEMS r13`  
工作区基线：`534541ab`（本机存在并行未提交改动）  
状态：14/15 项主动技能已接入正式运行并通过专项验收；回声分身待敌人目标代理；真实场景实玩与双分辨率截图未跑。

## 1. 设计来源与核心判断

阅读了以下主设计和施工契约：

- `docs/v0.1/README.md`：当前主循环为「99F基地准备 → 情报室选关 → 单层远征 → 战斗/搜刮/构筑 → 撤离或死亡 → 回基地」；核心支柱是直接操作、可见构筑和可判断风险。
- `docs/v0.1/design/战斗奖励与物品流转设计.md`：枪械是独立实例，弹药/配件/命运卡跟随枪；普通奖励和特殊能力不能复制第二套物品所有权。
- `docs/v0.1/design/枪械命运天赋树设计.md`：K 页负责枪械命运，三种形态、八层节点、枪械技能和真实枪实例不能被 Y 页吞并。
- `docs/v0.1/design/特殊道具系统设计.md`：当前只有一个特殊技能槽，I 页在99F基地装配，右键施放，控制器拥有行动额度和冷却。
- `docs/v0.1/03_技术施工_玩家与操作.md`：右键是技能意图，冲刺是独立意图；99F主楼为禁射区，远征和门外允许战斗；手电续航基础为540秒，电量不凭空补满。
- `docs/v0.1/design/关卡接入规范.md`：新增能力按能力字段接入，不能在通用机制中按远征ID写死分支。

因此 r11 采用「角色主动技能改变一次行动的决策方式，枪械命运负责持续输出构筑，资源/撤离仍由关卡和结算控制」的边界。没有增加第二个技能槽，没有把火箭筒、枪械弹药或奖励物品直接塞进玩家背包。

## 2. r11 数值模型

### 2.1 等级与经验

- 等级上限：`100`。
- 每级获得 `1` 点，满级预算 `99` 点。
- Lv.1→Lv.60 保留 r10 的 460 XP。
- Lv.61→Lv.100 每级门槛：`12 + floor((L - 61) / 10)`，得到四段 12/13/14/15，每段10级。
- 总经验：`460 + 10 × (12 + 13 + 14 + 15) = 1000 XP`。
- 现有单层静态编成示例约498 XP，仍只保证可以达到约Lv.60，不会一层直接毕业整个 r11 树。
- 成功撤离/死亡/主动退出仍为100%/50%/0%，经验来源和去重规则不变。

### 2.2 天赋预算

正式目录：`156` 节点、`171` 条真实有向前置。

| 节点分类 | 数量 | 当前状态 |
|---|---:|---|
| 入口 | 8 | 现行节点/路线入口 |
| 普通被动与协同 | 133 | 全部 active；含 30 个技能升级/进化节点 |
| 主动技能解锁 | 15 | 14 active、1 design_only（回声分身） |
| 理论全树成本 | 280 点 | 不可能全买 |
| 已激活节点成本 | 268 点 | 回声分身族 12 点未启用 |
| 互斥机制进化 | 每技能二选一 | 最大合法成本约250点 |
| 满级可得 | 99 点 | 必须专精，不能全收集 |

技能成长拆为：

1. 基础解锁：通常2点；
2. 储备扩充：通常2点；行动上限从1次提高到最多3次，但不会补回已消耗额度；
3. 效能调谐：通常1点×2阶；
4. 机制进化：两个2点节点二选一，使用`exclusive_group`表达。

## 3. 三条路线与十五项主动技能

### 生存路线（5项）

1. 回流协议：6秒，主攻击有效伤害×8%转为修复，修复预算上限常态HP20%；
2. 储能机壳：8秒临时生命槽，初始为常态HP25%；
3. 应急护幕：4秒合格敌方游戏伤害×0.5，已实装；
4. 停机护体：3秒合格战斗无敌，不能攻击但可移动；
5. 相位迷雾：5秒改变普通敌人目标识别，主动攻击取消，实体碰撞保留。

升级方向：延长窗口、提高临时槽/修复预算、自然结束回收、自然结束护层。无敌不影响环境死亡、命运生命代价、剧情保护或虚空坠落。

### 输出路线（5项）

1. 脉冲手雷：范围电子脉冲，基础游戏结算值100；
2. 重装能量炮：火箭筒式虚构重击，基础结算值150；
3. 谐振力场：5秒区域，每秒24点，同源不叠加；
4. 电弧回路：最多3个目标，每个45点，同一目标每次只记一次；
5. 弹匣超频：8秒内6次主攻击获得20%游戏输出修正，仍消耗原枪弹药。

升级方向：提高结算值、改变反馈段数、提高目标名额、附带有限控制、延长窗口或把未消费预算转为一次换弹修正。不会免费发放真实子弹、替换K页枪械命运或复制枪实例。

### 机动探索路线（5项）

1. 推进加速：5秒地面速度×1.30；
2. 冷凝脉冲：当前房可见合格普通单位减速2.5秒，已实装；
3. 相位闪步：当前房合法可站点短距闪步，不穿墙、门、虚空或楼层；
4. 回声分身：5秒非实体分身，影响普通敌人目标选择，无伤害/掉落/清房计数；
5. 扫描信标：8秒视野+6米，保留遮挡，已实装。

升级方向：延长加速/分身/扫描窗口、闪步落点后的短暂保护、合法锚点回声、扫描读数和手电耗电修正。闪步不拥有关卡穿越权限；分身不代开门、不拾取、不结算击杀。

## 4. 当前接入状态

已写入：

- `data/progression/character_catalog.json`：r11 runtime目录，100级、99点、156节点、171边，含`previous` r10与`legacy` r7兼容来源；
- `docs/v0.1/design/talent_hex_mesh.json`：r11 design_only拓扑、技能族、升级节点和预算；
- `data/special_items/catalog.json`：3项正式角色技能保留在`items`，12项设计候选放入`design_only`，不生成物品资产；
- `src/progression/domain/ProgressionCatalog.gd`：增加previous兼容目录；
- `src/progression/domain/TalentRules.gd`：旧档迁移支持previous/r7两种来源；
- `src/special_items/SpecialItemCatalog.gd`：区分正式技能与设计候选；
- `src/special_items/ui/CharacterSkillGlyph.gd`：为设计候选提供Y页可辨识的纯矢量图标；
- 相关设计索引、模块索引、功能关系表与feature registry已同步。

## 5. 2026-12-10 运行化：十一项技能接入正式动作

### 5.1 新增代码

| 文件 | 变化 |
|---|---|
| `src/special_items/CharacterAbilityState3D.gd` | 新增。玩家本体技能的唯一状态所有者：回流窗口/预算、临时生命槽、停机免疫与攻击封锁、迷雾不可选、加速倍率、迷雾结束护层、临时护层与保护窗口。所有计时器在此推进，不写存档。 |
| `src/player3d/Player3D.gd` | 接入 `_ability`：每帧推进；`take_damage` 先判停机免疫、临时槽吸收、迷雾护层；`get_move_speed` 乘技能倍率与临时载荷减免；`apply_character_ability` 增加 `tuning` 参数与超频分支；新增 `notify_character_damage_dealt`（回流）、`is_untargetable_for_enemies`（迷雾）、`grant_character_temp_hp/guard`；`clear_character_ability_states` 一并清超频与本体状态。 |
| `src/special_items/SpecialItemController3D.gd` | 接入 `read_skill_tuning`：`max_uses = 定义值 + 储备扩充`，施放时把 `duration = 定义值 + 效能` 传给动作 Owner；快照返回有效上限。 |
| `src/world3d/Dungeon3D.gd` | 新增房间目标结算：脉冲手雷、重装能量炮、电弧回路、谐振力场（每 `interval` 一跳）、相位闪步（射线 + 落点地面校验）。只取本房间、视野内、未死亡目标，失败不扣次；新增 `_tick_character_abilities` 与清场清理。 |
| `src/enemy3d/Enemy3D.gd` | `take_projectile_damage` 回报真实生命损失给玩家（护盾/无敌/故事保护不产生回流治疗）。 |
| `src/enemy3d/MonsterAIManager.gd` | `_target_is_legal` 拒绝 `is_untargetable_for_enemies` 的玩家，实现相位迷雾的“失去目标”。 |
| `src/combat3d/WeaponModel3D.gd` | 新增 `reload_speed_multiplier`，只缩短换弹动作。 |
| `src/player3d/PlayerFlashlight3D.gd` | 新增 `set_ability_drain_multiplier`，承载迷雾/加速的灯耗修正。 |
| `src/progression/integration/CharacterProgressionCatalog.gd` | 注册 `reload_rate` 与四类技能效果（额度、时长、效能、进化选择）；技能 ID 列表改为从目录派生。 |
| `src/progression/application/ProgressionService.gd` | 新增 `get_skill_tuning`；新增 `exclusive_conflict`，同一 `exclusive_group` 只能买一次。 |

### 5.2 数据变化

- 11 项设计技能移入 `items` 并标 `active`；`special_echo_clone` 留在 `design_only`。
- 输出路线六格信息型节点（备匣读数/模块检视/换装复位/补给回执/主攻共鸣/命运接口）改为真实整备被动：3 格 `reload_rate`、3 格 `load_relief`。信息展示不能成为技能解锁门槛。
- 节点状态：151 active / 5 design_only；激活成本 268 点；15 个技能解锁节点中 14 个可购买。

### 5.3 未做

- 回声分身：需要普通敌人可攻击的非玩家目标代理；当前 AI 只接受 `player_3d` 组，强加会污染房间/拾取判定，故保持 `design_only`。
- `special_skills_v2` 未扩展临时状态字段；按现有策略，技能临时效果不跨检查点恢复。
- `verify_progression_gameplay_integration` 是人工场景（需在 Autoload 前隔离用户目录），本轮只改了 r11 数量口径，未在真实渲染下运行。
- 720p/1080p 角色页与 I 页截图未重拍。

## 6. 验证结果（本轮）

- `scripts/run_progression_domain_qa.py`：`PROGRESSION_DOMAIN_OK: 296 checks`；
- `scripts/verify_special_items.py verify_special_items_system`：`SPECIAL_ITEMS_SYSTEM_OK: 189 checks`（含新增的本体状态数学与额度/时长调谐契约）；
- `scripts/verify_special_items.py verify_special_items_integration`：`SPECIAL_SKILLS_INTEGRATION_OK: 87 checks`（真实战斗 HUD、鼠标施放、行动快照、99F 装配与补满）；
- `scripts/check_domain_boundaries.py`：0 violations；`--self-test` 通过；
- `scripts/check_level_decoupling.py`：7 files / 0 violations；
- `scripts/check_documentation_contracts.py`：45 features / 148 test refs；7 条断链为既有文档问题，与本轮无关。

## 7. 下一步

1. 为敌人增加“可攻击的非玩家目标代理”，再接回声分身；
2. 跑一次 `verify_progression_gameplay_integration` 人工场景（隔离用户目录），补真实施放与失败不扣次断言；
3. 重拍 720p/1080p 角色页与 I 页，确认 15 个技能图标和四层节点可读；
4. 单层实玩校验技能点获取节奏：498 XP 只到 Lv.60，需要多层行动才能拿满 99 点。
