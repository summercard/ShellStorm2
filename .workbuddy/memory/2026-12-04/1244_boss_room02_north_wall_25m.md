# Boss 房02 北墙再退 25m 与整套封口（2026-12-04 12:44）

口径：业主只要「不穿模」。北墙 `外壳_后墙` z=-70 → -95，同时把侧墙/底面/顶面续上；
屏组 `rear_screen_travel=6.0` 后撤后最北面 -42.42，新墙内表面 -94.6，净空 52.18m（改前 27.18m）。

落点：只改共享完整场景 `expedition_01/f00_boss_static_layout.tscn`（99 是薄引用壳）：
`NorthShellClosure` 补 Bay5…Bay9（9 段共 414 件，首段无前缀即原第一段）、
`RoomRoof/RoofSection2`（z=-82.5，遮光盒 80×0.4×25）、`load_steps` 12→13；
两关 `room_view_curtain_bounds` 的 boss 项 → `AABB(-40,-36.4,-95,80,72.8,145)`。

门禁：战斗台专项在同一份测试下 改前 153 项/14 FAIL → 改后 153 项/7 FAIL，
差的 7 条正好是本轮墙体+封口断言（判别力成立）；余 7 条（增援源、二阶段环绕取景、
宝箱 5 项）改前改后逐字相同。`PLATFORM_REAR_CLEARANCE 27.177 → 52.177`。

坑：
- `_rear_screen_clearance()` 取房间节点要用 `fight.get_parent().get_node("BossRoom02")`，
  与 `deck.get_node("../../BossRoom02")` 同一条父链；多一层 `get_parent()` 会得 0。
- 底/顶封口射线不能放 z=-90（末段北端只有转角臂+顶板，中缝无几何），要放 z=-67.5 才命中。
- 本机 bash `grep` 对仓库内文件返回空（exit 1），改用 Grep 工具 / python 读，别当成文件没内容。
- 改场景后跑 headless 会重写 1371 个 `.import`；按约定不 checkout 洗掉，提交时排除。
