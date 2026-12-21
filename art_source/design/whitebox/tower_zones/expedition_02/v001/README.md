# 远征02「破旧医院」S1 白盒

状态：S1 白盒已接入正式运行时（`runtime_enabled=true`），本目录保留为 S1 几何源、Blender 母版与审阅图；S2–S4 正式美术、2F/1F 玩法与 3F 持续存档未完成。本目录不是正式美术，不含贴图、正式预制件或存档逻辑。

## 交付文件

| 内容 | 路径 |
|---|---|
| L1/L2/L3 设计源 | `data/level_plan.json`、`data/floors/floor_03.json`、`room_templates/*.json` |
| 生成几何 | `data/validation/scene_geometry.json` |
| 家具摆位与校验 | `data/furnishing_placement.json`、`renders/s1_geometry_overview.txt` |
| Blender 白盒母版 | `blender/远征关卡02_破旧医院_S1_白盒_v001.blend` |
| 无字顶视与剖面 | `renders/floor1_top.png`、`floor2_top.png`、`floor3_top.png`、`section_wall_door.png` |
| 审阅标注图 | `renders/floor1_top_annotated.png`、`floor2_top_annotated.png`、`floor3_top_annotated.png` |
| 相机与哈希清单 | `renders/capture_manifest.json` |
| 真实窗口走查录像（历史版） | `renders/expedition02_s1_walkthrough_20261217.mp4`（1280×720，60 秒，无音轨；录制于 2026-12-17 的 25 房版本，不含 2026-12-18 扩层后的 3F 11 房布局） |
| Godot 独立走查入口 | `res://scenes/Expedition02S1Walkthrough.tscn` |
| 独立自动检查 | `res://tests/verification/verify_expedition02_s1_walkthrough.tscn` |

## 打开方式

Blender：

```powershell
D:\blender-5.2\blender.exe `
  "art_source/design/whitebox/tower_zones/expedition_02/v001/blender/远征关卡02_破旧医院_S1_白盒_v001.blend"
```

文件内四个场景：`01 · 3F 门诊层`、`01 · 2F 住院层`、`01 · 1F 地下层`、`04 · 剖面 12.0m 墙与 2.2×2.5m 门洞`。每个楼层场景包含完整墙、门框、门楣、地板和家具占位盒，可在 Outliner 中逐件编辑。2026-12-18 已按最新 28 房 / 168 件数据重建 `.blend`、四张无字渲染、三层标注图和 `capture_manifest.json`。

Godot：

```powershell
C:\Godot\Godot_v4.7.2-stable_win64.exe --path . `
  res://scenes/Expedition02S1Walkthrough.tscn
```

操作：`WASD` 移动，鼠标瞄准，左键左轮手枪射线，`R` 换弹（1.4 秒），`Shift` 冲刺，`1/2/3` 切到 3F/2F/1F，`[` / `]` 循环切层，`Esc` 退出。角色与相机基线为 1.2 m 胶囊、半径 0.272 m、相机偏移 `(0, 10.262659, 4.914455)`、FOV 65°。走查场景只读取白盒数据，不进入正式远征运行时、不写存档，也不创建 `ExpeditionLevel02_3D.tscn`。

## 三层与尺寸

| 层 | 房间 | 主路 | 备注 |
|---|---:|---|---|
| 3F 门诊层 | 11 | entry → room_01 → room_02 → room_03 → room_04 → exit_stair | 3 条支线：药房；`room_03` 为 45×10 m 诊疗长走廊，南北两侧为 4 间铁栏诊疗室 `cell_n1/n2/s1/s2` |
| 2F 住院层 | 9 | entry → room_01 → room_02 → room_03（塌陷连廊）→ room_04 → exit_stair | 3 条支线：手术区、隔离室、药品库 |
| 1F 地下层 | 8 | entry → room_01 → room_02 → room_03 → room_04 → extraction | 2 条支线：冷藏室、器械库 |

全关 28 房。白盒口径为逻辑/视觉墙高 12.0 m、顶盖净空 0.0 m、墙厚 0.30 m、层距 12.0 m（独立场景的垂直舞台间隔，不是墙高），普通门洞 2.2 m × 2.5 m、门楣下沿 2.8 m。资产族为 `expedition_02_hospital_h12`。3F 另在 `floor_03.json` 中声明 10 m 手电感应双扇推拉门、两扇 5 m 手动双扇推拉门和四扇 2.2 m 五杆铁栏门；几何/Blender 仍是 S1 白盒占位，不包含这些门的正式美术。

2F `room_03` 使用 `bridge_60x50`：30×60 m，中央 30×30 m 坑、坑深 12 m、跨桥宽 10 m、10 m 护栏，南北短边两门同轴；桥面与南北端台分块生成，桥坑周围不放家具。

## 家具占位与摆放

- 每房固定 2 小、2 中、2 大，共 168 件；3F 66、2F 54、1F 48（小/中/大各 56）。
- 大件 `L06_reception` / `L07_shelf` / `L08_medcab`、中件 `M09_chairs` / `M10_screen` / `M11_bed` 复用 S2 v005 尺寸作为 S1 代理；它们不是已导入的正式组件。
- 小件 `S12_trolley`（小推车）和 `S13_stool`（医用圆凳）是明确的 S1 占位，尚无正式三视图或 S2 组件。
- 约束：`base_z_m=0`；不进房间四角 1.8 m 角区；门洞净空深度 3.2 m、侧向余量 1.1 m；家具间净距 0.28 m；不落桥坑、桥面；不与墙相交；每层栅格连通性与 28 房门洞可达由生成器与 Godot 走查双重校验。
- 旋转：生成器允许 `0/90/±12/±25/±78°` 平面朝向，但本版优化结果实际全部为 `0°` 或 `90°`，`tilted=false` 共 168 件，没有非正交斜摆件。当前房型都是矩形或矩形并集，除 2F 桥坑外没有 L 形凹口；若要求每房必须出现斜摆或明确凹槽避让样例，需在人工确认 S1 时补充规则后重跑。

## 录像与验证

`renders/expedition02_s1_walkthrough_20261217.mp4` 是独立 Godot 窗口的真实桌面采集，未把无头测试当实机画面；但它录制的是 2026-12-17 的旧 25 房版本，不能作为 3F 扩层后新布局的实机证据。该版视频 60 秒内容依次覆盖 3F 移动/连续射击/换弹、2F 房间与桥房导航、1F 房间查看与家具射击命中；不含敌人、伤害结算、正式门交互、楼梯过场或撤离玩法。2026-12-18 扩层后的 3F 审阅图为重建后的 `renders/floor3_top.png` / `floor3_top_annotated.png`；新布局尚无重新采集的真窗口走查视频。

自动检查：

```powershell
python scripts/check_expedition_scene_height_contract.py
C:\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path . `
  res://tests/verification/verify_expedition02_s1_walkthrough.tscn
```

相关设计见 `docs/v0.1/design/远征关卡02设计.md` 与 `docs/v0.1/design/远征墙高与场景资产路由规范.md`；接入开发记录见 `docs/v0.1/development/2026-12-17_expedition02_whitebox_integration.md`，2026-12-18 的 3F 扩层与玩法见 `docs/v0.1/development/2026-12-18_expedition02_floor3_gameplay.md`。
