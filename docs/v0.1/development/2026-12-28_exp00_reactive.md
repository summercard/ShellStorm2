# 远征00 · 设施受击、爆裂与物理残骸

2026-12-28 至 29，工程 0.1.0，起点 `d66da055`。WORLD-INTERACTIVE-CLUTTER r10，关联 WORLD-PLAN、WORLD-ENTRY、SAVE-RUN、VFX-POOL、AUDIO-MUSIC。状态为 partial，专项结果与全工程门禁分开记录。

[关卡设计](../design/远征关卡00设计.md#设施破坏world-interactive-clutter--v002) · [房间契约与调参表](../05_技术施工_关卡生成与爬楼.md#设施受击与残骸) · [特效](../14.6_特效系统与制作规范.md#远征设施爆裂) · [账本与清单](2026-12-28_exp00_reactive_registry.md) · [V036 三组实拍](../../design-hub/levels/exp-00/versions/V036/index.html)

## 接入和范围

- 逐件以 V002 为准。复查远征03手摆小件、台灯、家具震动、受击代理、书架落地和房间账。沿用 `ReactiveProp3D`、`RoomDetailState.reactive_props`、`DungeonRoom3D` 采集与分段快照。公馆的预定倾倒、抛物线碎片、火焰和 `BreakableClutter3D` 掉币都不适用于这些设备。
- `TowerDescent3D` 读取 `furnishing.reactive_vault`，两处组房路径保留字段。只对获准房间及对应的无脚本手摆实例绑定。校验组件 ID、路径与碰撞代理，用 `Projectile3D` 的实际表面碰撞点接入普通弹和滚石二次碰撞，保留原有表面行为。未更改武器、角色基础数值或经济。没有另外扩展近战选靶或范围技能。
- 正式主路沿用 01 共用的静态布局，独立配置仅写入 00。01–10 房 55 组储物柜、22 架、11 臂、31 个数据库、2 个矩阵。原正式关没有矩阵独立件，暂定将 `room_04_Vault_01_data_core`、`room_04_Vault_02_data_core` 配成灯阵机柜，受损熄灯保留故障灯，不爆炸。13 个装甲储物箱、6 个装甲货箱和 100 段管线沿用静态表面。
- 正式关仍是 13 房。沙盘 V035 的十九空间、04A 单独的电线和陷阱、08A 灯与侧机房、完整桥面、06B 留言、06 装备关联以及终局主控台和巨型抓手不写入正式布局。正式 06 房没有沙盘的装备进度条件。首领是独立的武装平台脚本、显示器及四臂，未挂通用反应。V035 档不改，V036 只增加实拍时间线，未宣称沙盘专属演出已在正式游戏中验收。
- 复核时发现旧顶视图依赖中的安全屋布局和法线导入摘要已变化。捕获脚本在 Autoload 后先载房间脚本避免灯具循环加载，再按正式计划装配实例。初次捕获有编译错误，第二次有灯具加载错误，均未发布。第三次 `build_ci9_27dd` 真渲染 13/13 后成套更新 [00 刷新图](../design/refs/expedition00/远征关卡00怪物刷新图.html)，并增加计划和分件依赖检查。保留程序报告的旧桥件 UID 文本路径回退和独立拍摄首领脱离房间控制器的警告。没有改共享静态场景、01 图鉴或刷怪数据。

## 物理和表现

`ReactiveVaultProp3D` 持有设施状态，`ReactivePropParts3D` 按原 GLB 的几何岛、切面、关节拆分，保留原 UV、切线、材质。通用分件在加载时按原网格缓存，实际凹痕独立构建，受击方向参与变形。关节用肩部点约束与肘腕铰链，箱和碎片由独立刚体发射。只随机初始条件，碰撞、翻滚、反弹和落地交给物理引擎。`ReactivePropDebris3D` 在物理解算中收集接触点和速度，伤害交回设施。箱子首次接触消耗，机械臂按目标防重。没有区域倒计时伤害、连爆消息或奖励。

公馆书架耐久和压伤量级分别为 300 和 50，普通敌人攻击取 17 作箱体调校参考。柜单发阈值 100、连续命中耐久 300、货架 200、臂 150、数据库 300 是初始配置。入口手枪在本次样本中实扣 33。爆裂用 FX01-59 v001，柜顶、数据库和箱子分别使用 1.2、2.15、0.81 倍。上升烟复用落尘，电弧及金属火花复用已有特效。借用现有三组空间音效。未新增音频文件，未做人工听感签收。

低速着地后按静止窗口冻结，架臂保留第 4 层玩家弹道碰撞，不新增角色行走阻挡。柜下段、臂底和数据库固定残座仍是世界碰撞。掉出井底的物件直接回收。第一次 06 房密集测试有一台臂因关节微振未在 10.5 秒内落稳，触发五处失败。后续按真实静态支撑和 0.48 秒内实测位姿变化联合判断，未以固定时刻摆放或强制吸地。

## 复现

在根目录用 Godot 4.7.2 console 和带 openpyxl、Pillow 的 Python。每次运行生成独立用户目录，进程启动前设置 APPDATA、LOCALAPPDATA 和 XDG_DATA_HOME。真实入口在 97F 手作附楼长廊末门按 E。自动入口使用正式切场和玩家武器，跳过逐米行走，指定 06 房摆位并临时保护玩家，密集测试通过同一受击命令触发。首领阶段通过原测试的战斗事件推进。未做手动无辅助全程通关。

```powershell
$gd = 'C:/Godot/Godot_v4.7.2-stable_win64_console.exe'
python -X utf8 scripts/verify_reactive_vault.py --godot $gd --visual --recheck
python -X utf8 scripts/verify_reactive_vault.py --godot $gd --entry --recheck
python -X utf8 scripts/verify_reactive_vault.py --godot $gd --regression --recheck
python -X utf8 scripts/verify_reactive_vault.py --godot $gd --levels
python -X utf8 scripts/verify_reactive_vault_registry.py --evidence
python -X utf8 scripts/embed_exp01_atlas_images.py --level expedition_00 --check
```

## 验收证据

工作出口为工程同级 `ShellStorm2-work/verification/2026-12-28_exp00_reactive/`。下列日志相对 `components/`，单次命令由 runner 同时检查退出码和引擎错误。

| 用例 | 实际结果 |
|---|---|
| 组件 | V036 存档保留首次拍摄 `reactive_vault_props_a35621e59763.log` 的 264 项及 3 项失败。当时测试另建特效池，未观测到正式池中的残烟。改查 Autoload 实例后 `recheck/reactive_vault_props_ae2dd4f407fc.log` 实渲 269/269、退出 0。每类固定机位、同一点同方向，11 / 29 / 53 三个种子各 6 张 PNG，另存 `vault_Windows.json` 每 15 物理帧的位姿。 |
| 状态与危险 | 60 Hz 采样，电弧第 1 帧、烟第 16 帧，数据库与臂第 59 帧释放，矩阵第 115 帧停发，第 132 帧仍有残烟，第 300 帧已消退。三组柜体最高点 5.97 / 6.47 / 6.83 m，数据库 7.40 / 7.74 / 7.35 m，均为分件中心采样。各架 9 箱各爆一次。外部目标无伤，同一臂对同一目标仅一次。 |
| 读档与玩家 | `recheck/reactive_vault_props_55f6a3b14043.log` 无头 188/188、退出 0。正式 Player3D 固定在接触区，货物实扣 17，机械臂实扣 50。无免疫测试靶本次被 7 箱碰到共扣 119。验证分件在飞、部分箱已消耗、邻房首次受击立刻捕获、仅建壳回灌、停用与恢复、旧命中不重放。邻房测试直接调用受击命令，未从另一间房实际射击。 |
| 正式末门 | `shellstorm-f97-be31af9f41af.log` 真渲染退出 0，470/470。出发与首次胜利保存失败为预期注入，无非预期脚本错误。退出时有一条 ObjectDB 泄漏警告。06 房 12 件同时破坏，59 个活动分件峰值，97 帧中位 66.485 ms，P95 76.507 ms，最差 301.13 ms。全停稳、保留战斗门锁与宝箱、磁盘快照含柜体、首领接管到停机及撤离解锁均检查。该轮在提前缓存原网格分件之前。 |
| 既有专项 | `--regression --recheck` 退出 0，公馆 559 个实例、1412 项通过，特效池、近战音效去重与体验升级用例通过。后加玩家测例单列。 |
| 全关历史用例 | `--levels` 总退出 1。00 的 1757 项中 9 项失败，8 项安全屋 v008 材质、1 项 04 房清敌时序。01 的标题、边墙、首领通道和宝箱等共 15 项失败。命运经济 363 项通过。未降低阈值。原始工程对照 src/data 1305 个文件，00 同类 10 项、01 同样 15 项，见 `../baseline/baseline-comparison.json`。对照环境另有证书库读取错误。 |

## 回退和限制

本次备份在 `ShellStorm2-backup/2026-12-28_exp00_reactive/` 及同名带 `_registry` 后缀目录。禁用能力须同步 00 计划、运行投影和对应清单。工作区已有并行角色及敌人资产登记，回退账本须逐项合并，不能整本覆盖。未提交或推送。
