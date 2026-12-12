# 资产账本对齐验收（2026-12-12）

9 个分账本的主表从 1,529 条增至 1,608 条。恢复远征 01 门扇旧记录 1 条，沿用 Prefab 分页已有 ID 补登场景 75 条、角色 1 条、特效 2 条。记录数包含共享文件、退役资产和制作源，不能当作游戏内独立模型数。

## 修正依据

- 初检发现 219 项告警，涉及公式、统计、状态、列错位及文件摘要。按文件内容、历史记录和引用核准 51 条 SHA-256 差异，包含修复状态后新检出的 1 条。分账基线按已复核条目更新，补登前的 1,530 条内容摘要在补登时保持不变。
- 塔楼 02 正式目录的 92 个模型与 v003 恢复清单一致，共 406,088 个三角面。同步运行时清单、源目录和路线设计，保留 v004 优化副本。本次未替换模型。
- 远征 01 更新退役组件、隐藏支线和通用地砖记录。通用墙体运行时根版本为 v004，组件库源为 v006。安全房入口与出口共用布局源。远征 03 对齐 44 条公馆组件，分开记录制作完成和场景装配。
- 16 条白模采用主表标准状态“Blender源已完成”，分页保留 QA 信息。归档组件库以仓内目录清单为主表校验对象，另记仓外源文件位置和摘要。

## 回归检查

在项目根目录运行下列命令。本轮均通过，分账校验无缺失、多余或列摘要差异。全域检查会跨账本查找分页 ID 的主表归属，单域检查跳过此项。

```text
python scripts/check_asset_registry.py --scope structure
python scripts/check_asset_registry.py --scope full
python tools/asset_pipeline/verify_ledger_split.py
python scripts/check_expedition_room_asset_status.py --json
python tests/tooling/test_check_expedition_room_asset_status.py
python scripts/check_media_asset_domains.py
python scripts/sync_inventory_item_ledger.py
python scripts/check_ledger_refs.py
```

本轮覆盖账本、可解析路径、文件摘要、部分设计状态和静态引用。尚未在 Godot 中逐场景复验动态装配及视觉效果。历史归档来源不保证在其他工作机可用。
