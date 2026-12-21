# 2026-12-17 · WORLD-PLAN / WORLD-ENTRY · 远征02 破旧医院 S1 正式白盒接入

项目版本：0.1.0。需求：将远征02三层白盒从独立走查推进为正式运行时接入，ESC 场景测试菜单可进入，三层走正式读取页切换，补齐正常室内光影和离线网页平面图；正式美术、怪物与 S2–S4 不在本轮完成范围。

## 变更与原因

- `scenes/ExpeditionLevel02_3D.tscn`：新增正式入口场景，`expedition_run_id/expedition_plan_id = expedition_02`，保留白盒阶段标记，不伪装正式美术或怪物布置。墙高元数据在同日重设计中由 12.9 m 改为 §「东西向重设计与12米墙高」的 12.0 m。
- `src/ui/PauseMenu3D.gd`、`tests/verification/verify_pause_expedition99.gd`：场景测试子页加入远征02（测试）入口；经正式读取页到达 `ExpeditionLevel02_3D`，验证主暂停页不暴露测试按钮、暂停占用阻止出发、到达后测试入口隐藏。
- `src/world3d/TowerDescent3D.gd`：修复切层卸载期 `_process` / `_physics_process` / 物理位置刷新在节点已离开树时访问旧房间和 `get_tree()` 的脚本错误；三层走正式 `ExpeditionLoadingScreen` 切层，旧层房间与门边清理，玩家 HP、背包、手电电量保留。
- `src/world3d/DungeonRoom3D.gd`、`scripts/exp02_s1/build_s1.py`：统一医院三层室内主题：3F 冷白荧光、2F 昏黄闪烁、1F 暗色应急红 + 冰柜蓝；提高环境光/主灯/应急灯可读性并保留暗色氛围，修复 1F 关手电全黑。灯光参数与环境主题同步写入投影 JSON。
- `scripts/exp02_s1/build_s1.py`：为运行时给入口房自动补充的 `retreat_*` 无目标门端口预留净空，家具摆位与几何 QA 检查纳入运行时端口，避免家具占用撤离门洞。
- `scripts/render_expedition02_plan_sheet.py`：从三层 JSON、家具投影与几何校验生成自包含离线 HTML 平面图集；内嵌 SVG，展示房间/端口/主支路/尺寸/门洞/家具类别/2F 30×30 m 坑、10 m 桥、12 m 深、墙高（初版 12.9 m，后随重设计改为 12.0 m）与 150 件家具。
- `tests/verification/verify_expedition02_whitebox.gd/.tscn`：正式运行时验证，覆盖三层 bootstrap、8/9/8 房、48/54/48 家具、每房六件家具碰撞与禁区、桥坑射线与掉坑恢复、共享门双面交互、无敌人、手电、1F 撤离房边界、正式切层与状态携带。已登记为 manual 验证。
- 合同与文档：`assets/registry/expedition_scene_height_contract.json`、`scripts/check_expedition_scene_height_contract.py` 将 S1 正式白盒接入状态更新为 `runtime_enabled=true`，同时保留正式美术/S2–S4 未完成的边界；更新 `docs/v0.1/design/远征关卡02设计.md`、`design/README.md`、`远征墙高与场景资产路由规范.md`、`docs/v0.1/feature_registry.json`。
- `scripts/exp02_s1/build_s1.py` 重新生成后同步投影；`python scripts/sync_runtime_design_data.py` 返回 `{"files": 75, "issues": []}`。

## 验证结果

| 命令/场景 | 环境及存档隔离 | 结果 | 日志/截图证据 |
|---|---|---|---|
| `python scripts/exp02_s1/build_s1.py` | 工程自检 | exit 0；`EXPEDITION02_S1_GENERATED {"floors": 3, "rooms": 25, "furniture": 150, "qa_ok": true}` | 当前工作区脚本输出 |
| `python scripts/sync_runtime_design_data.py` | 工程自检 | exit 0；`{"files": 75, "issues": []}` | 当前工作区脚本输出 |
| `verify_expedition02_whitebox.tscn` 无头 | `APPDATA`/`LOCALAPPDATA`/`XDG_DATA_HOME`/`XDG_CONFIG_HOME` 隔离到工程外 | exit 0；`EXP02_WHITEBOX_DONE checks=117 failures=0 []` | `ShellStorm2-work/probes/exp02_v*` 隔离目录与运行日志 |
| `verify_pause_expedition99.tscn -- --allow-headless --expedition-02` | 隔离用户目录；默认 99 外部场景保留 | exit 0；`ESC_TEST_RESULT expedition_02 keyboard failures=0` | `ShellStorm2-work/probes/exp02_esc.log` |
| `verify_pause_expedition99.tscn -- --expedition-02` 真实窗口 | 隔离用户目录；Forward+ Vulkan 4.7.2 | exit 0；键盘路径通过 | `ShellStorm2-work/probes/exp02_gui/esc_02.png` |
| `exp02_render_probe.tscn` 真实 Forward+ 窗口 | 隔离到工程外独立 APPDATA/LOCALAPPDATA/XDG | exit 0；`RENDER_PROBE_DONE failures=0 []`；8 张截图 | `ShellStorm2-work/probes/exp02_render/`、`exp02_render.log` |
| 网页平面图离线 Chrome 渲染检查 | 无外链资源，本地 file URL | 生成成功；三层/桥坑/家具显示可读 | `docs/v0.1/design/refs/expedition02/远征关卡02平面图集.html`；`exp02_plan_atlas*.png` |
| 演示片 `expedition02_s1_formal_whitebox_20261217.mp4` | 工程外 `ShellStorm2-work/probes/exp02_release/`；由真实 Forward+ 窗口截图按镜头编排、非连续原始录像 | 1280×820、30 fps、77 s、H.264；13 段：ESC 入口、正式进场、3F/2F/1F 光影、桥坑、网页平面图；抽帧复查无字幕遮挡 | 同目录 MP4、`slides/`、`clips/`、`review2/` |

真实光影探针截图与亮度（Forward+，1280×720）：

- 3F `3f_entry_cold_fluorescent.png` luma 59.2；`3f_lobby_cold_fluorescent.png` luma 62.1（冷白荧光）。
- 2F `2f_ward_amber_flicker.png` luma 38.5；`2f_bridge_pit_amber.png` luma 43.8；`2f_bridge_center_deck.png` luma 21.4（昏黄闪烁，桥/坑可辨）。
- 1F `1f_emergency_red_blue_flashlight_off.png` luma 27.4（关手电仍可读墙地、门与冷柜光）；`1f_emergency_red_blue_flashlight_on.png` luma 45.6；`1f_extraction_exit.png` luma 39.8。

预期故障：无。无头/真实窗口关键专项均未报告非预期脚本或引擎错误。

## 遗留与状态更新

- S1 正式白盒已接入，`WORLD-PLAN` / `WORLD-ENTRY` 整体仍为 `partial`，不提升到整关完成。
- 未完成：S2 带色整房/组件按新三视图与比例复跑、S3 正式美术导入与全关拼装、S4 整关性能/视频/人工签收；怪物布置、掉落、宝箱、命运卡与 Boss 均未接入。
- 未执行：完整自动验证套件全量、目标设备长时间帧时采样、正式人工整关签收；不能把本次专项通过写成全部项目通过。
- 回滚路径：仅回退本记录列出的远征02运行时场景/脚本/测试/合同/文档与数据投影，不回退工作区中无关的远征03或其他未提交改动；旧版远征02独立几何走查场景保留。

## 东西向重设计与 12 米墙高（2026-12-17 后续）

用户随后撤回了该版坐标与 12.9 m 墙高，要求：三层改为东西向长走动线，3F 东→西、2F 西→东、1F 继续蛇形，尽量不向南折返；2F 桥房沿东西向跨桥；全部墙高按 12.0 m；白盒启用南墙摄像机碰撞拉起。本轮仍限定在 S1 白盒，不进入 S2–S4。

- `scripts/exp02_s1/build_s1.py`：`H` 改为 12.0，资产族改为 `expedition_02_hospital_h12`；三层坐标与主/支路坐标按东西向重排，25 房和每房 6 件家具（小/中/大各 2）不变，共 150 件家具。桥房保持模板名 `bridge_60x50`，落地旋转 90°、尺寸 60×30 m，`deck_axis="x"`，东西端台各 15 m，中央 30×30 m 坑，东西向桥面 30×10 m；楼梯房家具可用区内缩 0.9 m 修复旋转后 48 个不可达栅格。重新生成三套 L1/L2/L3、家具摆位、几何与 QA JSON 并同步 75 个运行投影文件，`qa_ok=true`。
- `src/world3d/DungeonRoom3D.gd`、`src/world3d/TowerDescent3D.gd`：医院北/南向水平墙及其门楣、门头碰撞标记 `camera_lower_wall`；`_build_bridge_pit_floor()` 支持 `deck_axis == "x"` 生成东西端台、东西向桥面、坑壁与护桥栏；掉坑恢复按东西桥轴回东西平台。
- `src/core/GraphicsSettingsManager.gd`：远征02有独立会话覆盖字典，默认 `true`；其它远征仍使用原共享开关（默认 `false`），塔楼默认 `true`。P 键「镜头雾气」页的切换不影响其它关卡。
- `src/player3d/FlashlightColorTweaker.gd`：`_select_tab()` 在界面尚未构建时惰性 `_build_ui()`，避免无头测试或非可见路径访问空按钮；真实 P 键打开路径保持原行为。
- `scenes/ExpeditionLevel02_3D.tscn`、`assets/registry/expedition_scene_height_contract.json`、`scripts/check_expedition_scene_height_contract.py`：远征02合约改为 `expedition_02_hospital_h12` / 12.0 m、东西向桥字段；远征03的 `manor_h129` / 12.9 m 不改。历史 `expedition_02_hospital_h129_study` 仍为旧 S2 样板命名，不视为正式资产族。
- `tests/verification/verify_expedition02_whitebox.gd`：覆盖白盒墙 `camera_lower_wall` 标记、远征02默认拉起、南北探针、镜头抬升收近与会话开关；保留桥面射线、掉坑恢复与桥房家具禁区专项。
- `tests/verification/verify_player_camera_defeat_feedback.gd`：补回测试内主动开启的通用远征开关至默认值，防止用例间状态污染；完整流程新增 `_select_tab()` 空界面问题的真实回归。
- Blender 母版 `art_source/design/whitebox/tower_zones/expedition_02/v001/blender/远征关卡02_破旧医院_S1_白盒_v001.blend`、三层顶视/标注 PNG、12.0 m 墙剖面、`capture_manifest.json` 与离线网页平面图集均重新生成。
- 文档：同步更新 `docs/v0.1/design/远征关卡02设计.md`、`远征墙高与场景资产路由规范.md`、`design/README.md`、`docs/v0.1/MODULE_INDEX.md` 与 `feature_registry.json`。S2–S4、正式美术、怪物、掉落、宝箱、命运卡和 Boss 均仍未完成。

重设计后验收（Godot 4.7.2，用户目录全程隔离到工程外）：

| 命令/场景 | 结果 |
|---|---|
| `python -X utf8 scripts/exp02_s1/build_s1.py` | exit 0；3 层、25 房、150 家具、`qa_ok=true` |
| `python -X utf8 scripts/sync_runtime_design_data.py` | exit 0；75 文件、无问题 |
| `verify_expedition02_whitebox.tscn` 无头 | exit 0；`checks=147 failures=0` |
| `verify_expedition02_s1_walkthrough.tscn` 无头 | exit 0；`checks=148 door_crossings=22` |
| `verify_player_camera_defeat_feedback.tscn` 无头 | exit 0；`checks=116 failures=0`；塔楼命中抬镜、远征03默认不抬镜均通过 |
| Blender 后台重建白盒母版与渲染图 | 四张图与 `.blend` 重建成功；已目视检查 3F/2F 顶视标注 |
| `scripts/render_expedition02_plan_sheet.py`、`annotate_s1_renders.py` | 平面图集、三层标注与 manifest 重新生成成功 |

本轮已知边界：2F 标注在桥房/配药室附近存在文字重叠，属于审阅图可读性待美化，不改变几何或白盒验签；未重跑全量自动验证套件和真实窗口整关演示，不把专项通过写成整套通过。
