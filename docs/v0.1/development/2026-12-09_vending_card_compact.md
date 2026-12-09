# 贩卖机商品卡缩为「图标 + 名称 + 价格」

日期：2026-12-09；功能ID：BASE-FACILITY / UI-HUD；工程版本：0.1.0；工作区基线：`534541ab`。交付：工作区修改，未提交、未打包。

来源：主人原话「贩卖机界面，帮我做成更小的图。不用解释文字，只要名字和购买价格和图标即可。」截图里每张卡有 6 行内容（图标 / 名称 / `枪械 · ∞ 无限库存` / `全新独立枪械 · 命运槽 0/8` / 购买按钮），一屏只能看 2 列 6 件。

设计主源：[07 技术施工_基地设施 §5.6 商店界面](../07_技术施工_基地设施.md#56-自动贩卖机)（本轮已同步改写卡面契约）。

## 1. 实现（只改 `src/ui/BaseVendingMenu.gd`）

- **卡面裁到三条**：3D 预览、名称、价格钮。删掉「类型 · 库存规则」行与短摘要行（`_item_summary()`、`_type_name()` 随之成为死代码，一并删除；全工程无外部引用）。
- **尺寸不是拍脑袋**（常量集中在 `BaseVendingMenu` 顶部）：
  - 面板内容宽 = `custom_minimum_size.x 428 − content_margin 12×2 = 404`；
  - 3 列单卡宽 `CARD_WIDTH = 129` ⇒ `129×3 + 8×2 = 403 ≤ 404`，不出横向滚动条；
  - 高 = `6(上边距) + 68(图标) + 4 + 17(名称) + 4 + 24(价格) + 4(下边距) ≈ 128`。
  - 实测渲染卡尺寸 `(129.0, 128.0)`；旧卡 `194×220`。**同宽度可视件数 6 → 15**（3×5 vs 2×3）。
- 图标 `96 → 68`，名称字号 `16 → 13`，字距 `2 → 1`；卡片自身 padding 从 `make_prism_surface` 的默认值压到 `左右 2 / 上 6 / 下 4`。
- **价格钮 = 卡上唯一主操作**：文本只有价格（`◈ 45`），不再写「购买 ◈ 45」，也**不再在买不起时把文字改写成「金币不足 · 需 70」** —— 那句改写会让同一行卡片出现两种高度，正是本轮要消掉的东西。买不起的表达式改为「禁用 + 价格字转 `PRISM_DANGER` 红 + tooltip 写差额」。买得起 = 琥珀 `PRISM_WARN`。
- 棱镜按钮样式自带 `content_margin 22/11`，会把 24px 高的价格条撑成两行高；`_make_price_button()` 在六个状态上覆盖成 `4/2`，不改工厂默认值（其它界面不受影响）。
- 顺带把 `_make_sell_row()` 的 `source_owner` 参数改为 `_source_owner`：该函数用的是旧卡面那套「来源」文案，裁面后不再需要，保留入参形态以便未来复用时不必改调用点。

## 2. 未动项

交易事务、货架来源（`基地商店上架 + 基地货架顺序`）、价格与库存规则、金币读写边界、枪械实例 ID、出售确认两次点击、`Esc` 关闭、手柄焦点、右侧背包/仓库棋盘、设施 3D 模型与交互盒。

## 3. 验证

Godot 4.6.3，真实渲染器，隔离 `APPDATA/LOCALAPPDATA`：

| 场景 | 结果 |
|---|---|
| `verify_expedition_interaction_ui` | `EXPEDITION_INTERACTION_UI_OK`，exit 0。含 720p/1080p、真实鼠标点击、手柄焦点购买、关闭解锁输入。 |
| `verify_base_shop_save_flow` | `BASE_SHOP_SAVE_OK`，exit 0。7 项货架、3D 图标复用、幂等买卖与回滚不变。 |
| `verify_base_vending_visual` | `BASE_VENDING_VISUAL_OK`，exit 0（**断言本轮修正，见下**）。 |
| `tools/_vending_compact_shot.tscn`（新） | 出图 `outputs/verification/vending_compact.png`，日志 `cards=7 columns=3 card=(129.0, 128.0)`。 |

**本轮修掉的两条陈旧断言**（都不是本次 UI 改动引入，但会挡住交付门禁）：

1. `verify_base_vending_visual.gd` 断言基地货架是 **10** 项。内容库 catalog 只有 7 条（棒球棍/豌豆手枪/散射喷壶/步枪/轻型腰包/治疗药水/小型电池），`verify_base_shop_save_flow` 一直断言 7 —— 两个专项互相矛盾，前者早就是假红。改为 7，并在失败文案里带实际值。
2. 同一脚本用 `find_children("*", "BaseStorageSlot")` 查保险柜格，而 `VaultMenu` 早已改用 `StorageBoardView` 棋盘（`_boards/cells`），该查询恒为 0。改为读 `vault_menu._boards["vault"].cells.size()`。

`check_documentation_contracts.py` 与 `check_asset_runtime_naming.py` 结果见第 5 节。

## 4. 影响面与遗留

- 类型（枪械/装备/消耗品）、无限库存、命运槽容量、背包 +N 格等说明**不再显示在卡面**。信息没有丢：名称本身已足够区分，差额与满包原因走 tooltip；若后续需要完整说明，应做「选中后侧栏详情」而不是重新往卡面加行。
- 一屏 15 件的前提是面板保持 428 宽；`BaseVendingMenu.tscn` 若改宽度，只需改 `CARD_COLUMNS`（列数）而不用手调像素，卡片会按 `404 − 8×(列−1)` 自动收放。
- 出图证据：`outputs/verification/vending_compact.png`（紧凑卡原型）、`base_vending_menu.png`、`expedition_vending.png`、`expedition_vending_1920.png`。
