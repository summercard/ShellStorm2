# 2026-12-17 · WORLD-ENTRY / UI-HUD · 远征03迁入 ESC 场景测试

项目版本：0.1.0。需求：把远征03的入口放到 99F 基地地面 Esc → 场景测试菜单下。

## 目标与边界

- `expedition_03` 在正式情报室隐藏（`nav_visibility = "hidden"`），不占正式导航目标；稳定关卡 ID、场景路径、`unlock_policy = "main_story"`、`main_story_required_key = "mq_key_rare_earth"` 均不改。
- 99F 基地地面 Esc → 场景测试子页新增「远征03（测试）」按钮，排在远征00（测试）之后。
- ESC 测试入口是编辑器开发直通：不检查主线稀土钥匙/正式权限，也不写入调试解锁覆盖、存档或永久权限。`BaseManager` 的正式权限判断、主线解锁策略、稀土钥匙安装与 1/4 计数保留。
- 测试入口仅出现在暂停菜单的场景测试子页；主暂停页与进入远征场景后均不暴露测试按钮。

## 修改

- `src/framework/GameDesignConfig.gd`：`expedition_03.nav_visibility` 由 `always` 改为 `hidden`，同步入口注释。文件内既有远征02「破旧医院」改名改动保持不动。
- `src/ui/PauseMenu3D.gd`：场景测试子页新增 `Expedition03Button`（「远征03（测试）」）；`_request_expedition_test()` 移除正式权限检查，保留目标/读取页资源存在性、暂停占用、演出与切换守卫、`ExpeditionDepartureService.prepare()` 及失败回滚。
- `tests/verification/verify_pause_expedition99.gd`：新增 `--expedition-03` 模式；强制空主线进度/显式权限，确认正式权限仍锁定，但可从基地地面 ESC 场景测试出发并到达 `ExpeditionLevel03_3D`；校验主暂停页不暴露测试入口、到达远征后测试按钮隐藏；覆盖键盘与手柄。
- `tests/verification/verify_pause_menu_training_range_entry.gd`：检查动态创建的远征00/03测试按钮存在。
- `tests/verification/verify_main_story_navigation.gd`、`verify_hologram_unlock.gd`、`verify_expedition_hologram_city.gd`、`verify_test_level_99_flow.gd`、`verify_expedition_level01_flow.gd`：正式情报室可见目标同步为 `expedition_01`、`expedition_02`、`expedition_04`，03/00/99 隐藏；锁头及前后排断言随三入口调整；03 的正式稀土钥匙锁定/解锁规则继续断言。
- `tests/verification/capture_main_story_chapter.gd`：地图截图契约改为三正式入口，标签改为 `0of4_two_locks` / `1of4_mansion_hidden`。
- 设计文档同步：`docs/v0.1/design/UI与UX全局设计及全界面清单.md`、`远征全息城市交互设计.md`、`远征关卡03设计.md`、`主线剧情3.1至3.3与四钥匙设计.md`、`design/README.md`、`主线剧情剧本.md`、`主线剧情节点表.md`、`新关卡设计表_测试关卡99.md`；`docs/v0.1/MODULE_INDEX.md` 的 WORLD-PLAN/WORLD-ENTRY 行同步；`docs/v0.1/07_技术施工_基地设施.md`、`docs/v0.1/05_技术施工_关卡生成与爬楼.md`、`docs/v0.1/12_全游戏完成度清单.md` 中与现行配置冲突的情报室入口描述已按当前三正式入口与 ESC 测试入口校正。
- `docs/v0.1/feature_registry.json`：`verify_pause_expedition99.requires` 增加 `--expedition-03`；本记录挂入 `WORLD-ENTRY.development_records`。

## 验证

Godot 版本：`Godot_v4.7.2-stable_win64.exe`。所有运行在启动前把 `APPDATA`、`LOCALAPPDATA`、`XDG_DATA_HOME`、`XDG_CONFIG_HOME` 指向独立临时目录；专项均为无头逻辑验证。

| 检查 | 退出码 | 结果 |
| --- | --- | --- |
| `python scripts/check_documentation_contracts.py` | 0 | `issues: []`（修改后复跑） |
| `python scripts/check_level_decoupling.py` | 0 | `violations: 0` |
| `python scripts/check_asset_runtime_naming.py` | 0 | `ASSET_RUNTIME_NAMING_OK`，新增 0 |
| `verify_main_story_navigation.tscn` | 0 | `MAIN_STORY_NAVIGATION_OK` |
| `verify_hologram_unlock.tscn` | 0 | `HOLOGRAM_UNLOCK_OK` |
| `verify_pause_menu_training_range_entry.tscn` | 0 | `PAUSE_MENU_TRAINING_ENTRY_OK` |
| `verify_expedition_hologram_city.tscn` | 0 | `EXPEDITION_HOLOGRAM_CITY_OK anchored=true controls=0 input=passed restore=passed`；鼠标命中顺序 01/02/04 |
| `verify_pause_expedition99.tscn -- --allow-headless --expedition-03` | 0 | `ESC_TEST_RESULT expedition_03 keyboard failures=0`，21 项通过 |
| `verify_pause_expedition99.tscn -- --allow-headless --expedition-03 --pad` | 0 | `ESC_TEST_RESULT expedition_03 pad failures=0` |

预期故障：无。专项输出未报告非预期脚本错误。

## 已知无关失败与未执行项

- `verify_test_level_99_flow.tscn` 退出 1：失败项为测试关卡99 的 01→Boss 门策略断言仍要求旧字段 `requires_key: true`；当前正式门策略已按设计退役普通钥匙门槛。菜单三正式入口断言已通过。该失败与本次入口改动无关，未修改。
- `verify_expedition_level01_flow.tscn` 退出 1：既有读取界面标题/`display_name`、room_06/08/10 部分墙碰撞、boss 南侧 lane、room_01 宝箱生成等场景/资产差项；三入口菜单断言已通过。与本次入口改动无关，未修改。
- 未执行：真实窗口/真实渲染验收、`capture_main_story_chapter` 截图重拍、完整验证套件、真实正式存档从基地到远征03的人工贯通。当前通过仅代表隔离无头逻辑与菜单/权限契约，不代表视觉或整关验收完成。
