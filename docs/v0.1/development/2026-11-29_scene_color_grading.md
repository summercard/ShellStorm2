# 场景与关卡色调配方｜2026-11-29

涉及 `GRAPHICS-POSTFX r3`，工程版本为 `0.1.0`。规则见[画质主设计](../design/时间日夜与画质设计.md#场景与关卡色调graphics-postfx-r3)及[框架施工契约](../13.1_技术施工_画质设置与后处理.md#场景色调)。

## 落地

- 99F 基地及远征 01 引用同一个 `data/color_grading/base_99f.tres`。基地进入和离开复用原有建筑体积判定，远征 01 全关使用该配方。
- 远征 03 和未声明配方的场景使用现有工程默认。新关卡通过场景资源选填配方，画质管理器保留全局开关。
- P 键读取实际场景参数，色彩调整写入 `postfx_tuning.json` 的 `color_grading_by_scene`。按范围隔离旧全局调色和新覆盖。清除后恢复场景配方。

## 验证

- `verify_scene_color_grading` 无头复跑退出 0，24 项断言通过，无非预期错误。覆盖 99F 返航落位和走出再进入、远征 01 切换远征 03、P 键面板值与 Shader、画质开关、旧全局调参隔离和按场景恢复。首次运行在完整重载远征 01 时超时，复跑用新 Environment 重放已验证的 01 范围。
- `verify_postfx_overlay_runtime`、`verify_postfx_autopersist`、`verify_graphics_settings_ui_flow` 均退出 0，未报错。持久化旧格式断言 10 项。
- Godot 4.7.2、RTX 4060 Ti、Vulkan Forward+、1280×720。已目视复核 99F 基地、远征 01、远征 03 的入口画面。远征 01 同机位两档对照，固定区域平均灰度由默认配方的 117.83 降至图 1 配方的 95.94（8 位）。三关在同一次真渲染运行中未跑完，取得基地和 01 对照图后超时。远征 03 单场补跑退出 0，断言 4 项，无非预期错误。场景加载仍报告既有色盘 UID 回退警告。
- `check_level_decoupling.py`、`check_asset_runtime_naming.py`、`check_verification_registry.py` 退出 0。文档门禁退出 1，仍为开工基线的 11 条断链。工作区卫生检查退出 1，四个输出目录均早于本次修改。
- 未执行目标设备性能、全关通关、战败滤镜和 HUD 像素隔离专项。

在 Godot 启动前设置独享的 `APPDATA` 与 `LOCALAPPDATA`，用户目录路径包含独立目录段 `scene_color_grading`。从工程根启动 `res://tests/verification/verify_scene_color_grading.tscn`。无头运行验证场景加载、调参写入和跨场景恢复。真渲染时将 `SHELLSTORM_COLOR_CAPTURE_DIR` 指向工程外已创建的截图目录，可追加 `-- --expedition-03-only` 只跑 03。

原始截图位于 `ShellStorm2-work/probes/scene_color_grading/`，基地和远征 01 在 `forward_plus_1795959412233330900/screenshots/`，远征 03 在 `forward_plus_03_1795959645969645200/screenshots/`。
