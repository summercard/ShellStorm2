# ESC 场景测试子菜单

日期：2026-11-30。FeatureID：WORLD-ENTRY / UI-HUD / TRAINING-RANGE。工程版本：0.1.0。

## 交付事实

- `PauseMenu3D` 主暂停页新增「场景测试」按钮。
- 「靶场测试」与「远征99（测试）」从主暂停页移入「场景测试」子页面。
- 子页面支持 ESC / 返回按钮回到暂停主页面；打开子页面默认聚焦「靶场测试」。
- 靶场入口仍由 `is_training_range_available()` 判定，仍保持基地可用、靶场内防套娃、原路返回和存档隔离。
- 远征99入口仍由编辑器特性、99F 基地安全区、暂停占用、读取资源和出发事务共同判定；出发与失败回滚逻辑未改。
- 标题设置上下文继续隐藏场景测试入口；发布包仍不显示远征99测试入口。

## 修改文件

- `assets/art/ui/pause_3d/ui_pause_overlay_screen.tscn`
- `src/ui/PauseMenu3D.gd`
- `tests/verification/verify_pause_menu_training_range_entry.gd`
- `tests/verification/verify_pause_expedition99.gd`
- `docs/v0.1/design/UI与UX全局设计及全界面清单.md`
- `docs/v0.1/11.1_测试功能_独立训练场.md`
- `docs/v0.1/development/2026-11-19_esc_expedition99.md`

## 验收口径

- 结构：主页只有「场景测试」入口，两个测试入口只存在于子页面。
- 焦点：打开 ESC 主页默认聚焦「继续行动」；进入场景测试后默认聚焦「靶场测试」；方向键/手柄十字键可到达远征99。
- 兼容：既有靶场入口专项与远征99真实窗口专项继续作为验收入口。
- 本记录只记本轮改动事实，不提升训练场、远征99或 UI-HUD 的整体验收状态。
