# Windows 本地可玩包导出

日期：2026-12-07；记录ID：TOOLING-WINDOWS-EXPORT-20261207；功能ID：TOOLING；工程版本：0.1.0。
设计依据与修订：[测试与发布 §7 发布门槛](../11_测试与发布.md#7-发布门槛)、[工作区与目录规范](../../WORKSPACE_LAYOUT.md)、[美术制作源与运行资产目录](../../ART_SOURCE_LAYOUT.md)；代码基线：`836197c3cde85f522399ea578dfe51713d460920`；交付提交：待提交，本记录建立后工作区包含本记录及索引更新。

## 变更与原因

按业主要求，将当前工程导出为单文件 Windows Desktop 本地可玩包。使用现有 `export_presets.cfg` 的 `Windows Desktop` 预设和 `scripts/daily_release.py --skip-publish` 流程；未修改玩法代码、场景、资产、存档 schema 或 `project.godot`，未上传公开链接。

Godot Windows 预设启用 `binary_format/embed_pck=true`，因此交付包是一个自带 PCK 的 `ShellStorm2.exe`，不需要另带 `.pck`。导出输出位于工程外 `ShellStorm2-work/outputs/daily_release/`，制作源、测试、文档、脚本、资产台账和 QA/参考目录按预设排除。

最终包信息：

- 文件：`ShellStorm2.exe`
- 大小：`500,495,008` bytes（`477.3 MiB`）
- SHA-256：`ab3ba894c17aa31585bf940ff63c4cf9ef695918e5d282eca08c27c7ff16e84a`
- 运行入口：双击 `ShellStorm2.exe`
- 存档位置：Godot 默认 `user://`；验收时通过独立 `APPDATA` 隔离，未触碰真实存档

## 验证结果

| 命令/场景 | 环境及存档隔离 | 结果 | 日志/截图证据 |
|---|---|---|---|
| `python scripts/configure_export_boundaries.py --check` | 当前工程；只读检查 | 通过，退出码 0 | `EXPORT_BOUNDARIES_OK` |
| `python scripts/check_export_runtime_refs.py --check` | 当前工程；只读扫描 | 通过，退出码 0 | `EXPORT_RUNTIME_REFS_OK` |
| `python scripts/check_fixture_shadow_casting.py` | 当前工程；只读扫描 | 通过，退出码 0 | `FIXTURE_SHADOW_CASTING_OK`；另有 22 处非阻断提示 |
| `python scripts/check_asset_runtime_naming.py` | 当前工程；只读扫描 | 通过，退出码 0 | 剩余欠账：文件 289、目录 13、备份残留 0；带版本引用 `gd=23`、`tscn=93` |
| `python scripts/check_level_decoupling.py` | 当前工程；只读扫描 | 通过，退出码 0 | 7 个共享机制容器，0 违规 |
| `python scripts/daily_release.py --skip-publish` | Godot 4.6.3；导出阶段未使用真实存档 | 通过，退出码 0；导出耗时约 4 分 32 秒 | 输出 `ShellStorm2-work/outputs/daily_release/`；导出包 477.3 MiB |
| 流程内 `smoke_exported_pack.py` | 独立 `APPDATA`；不触碰真实存档 | 通过，`SMOKE_OK` | headless 退出码 0；`Can't open`、`启动失败`、`Failed loading resource`、`ERROR` 均为 0；首次档 `revision=4` |
| `python scripts/smoke_exported_pack.py <exe> --gui --keep` | 独立 `APPDATA`；保留隔离目录便于复核 | 通过，退出码 0 | headless 退出码 0；图形模式 `GUI_ALIVE`；隔离目录为 `ShellStorm2-work/outputs/_isolated_smoke/appdata/` |
| `python scripts/check_documentation_contracts.py` | 当前工程；只读扫描 | 未通过，退出码 1，既有问题 | 718 份文档、3989 个本地链接；发现 11 条既有断链，本轮未扩大范围 |
| `python scripts/check_workspace_hygiene.py` | 当前工程；只读扫描 | 未通过，退出码 1，既有问题 | 工程内既有开发产物目录及远征 00/01/03 四个运行数据投影漂移；本轮未清理、未改投影 |

## 遗留与状态更新

- 本次交付是“本地 Windows 可玩包”，不是正式公开发行签署。`11_测试与发布.md §7` 要求的完整 `smoke/core/full`、整关回归、目标设备性能和长时热浸泡未因本次打包自动获得通过；本轮只对导出包做了静态导出门禁、隔离 headless 冒烟和 25 秒图形进程存活检查。
- 文档合同门禁的 11 条断链、工作区卫生门禁中的既有目录和运行投影漂移均保留，不为打包强行修复，也不把本地包冒烟结果外推为全项目验收通过。
- 未执行公开发布、安装器制作、代码签名、杀毒/SmartScreen 信誉验证和目标设备 GPU 长测。Windows 首次运行若出现 SmartScreen，属于未签名桌面包的系统提示，不是本次包内错误。
- 产物目录同时保留 `index.html`、`更新日志_2026-12-07.md` 与 `run_headless.log` 作为本轮交付和复核证据；玩家只需拿 `ShellStorm2.exe` 即可运行。
- 回滚不涉及产品文件；如需撤销本次文档记账，按 `ShellStorm2-backup/2026-12-07_windows_local_package/before_edits/` 逐文件恢复 `CHANGELOG.md` 与 `development/README.md`，不要整树覆盖。
