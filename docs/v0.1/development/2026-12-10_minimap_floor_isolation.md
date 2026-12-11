# 99F 基地小地图画出 98F 地形：楼层隔离修正

**日期**：2026-12-10
**域**：UI-HUD / WORLD-PLAN
**状态**：`development`（逻辑与自检通过；真机整线待业主确认）

## 1. 症状

业主截图：站在 99F 归航基地，右上角小地图显示的是 **98F 的整层地形** ——
多个房间块、走廊、红锁门全都在，玩家三角却落在基地原本的位置上。
实测同时可见地图被压缩（每米像素数明显低于常态），因为包围盒被邻层撑大。

## 2. 根因（数值，不是观感）

`src/ui/DungeonMinimap3D.gd` 旧的楼层过滤是「先比 y，再按**高度**放行垂直通道」：

```gdscript
func _is_current_floor_y(value: float) -> bool:
    if absf(value - _current_floor_y) <= FLOOR_EPSILON_M:   # 0.45
        return true
    return _is_vertical_channel_y(value)                   # 12.0m 容差

func _is_vertical_channel_y(value: float) -> bool:
    if absf(value - _current_floor_y) > VERTICAL_CHANNEL_EPSILON_M:  # 12.0
        return false
    for record in _records:                     # ← 粒度是「某个高度」，不是「某一间房」
        if record.position.y != value: continue
        if record.type in ["STAIRS_UP", "STAIRS_DOWN", "STAIR_LOBBY", ...]: return true
        if record.vertical_level != 0: return true
    return false
```

三个数值正好咬在一起：

| 量 | 值 | 来源 |
| --- | --- | --- |
| 塔楼层高 `FLOOR_HEIGHT_M` | **12.0 m** | `TowerGeometry3D` |
| 垂直通道容差 `VERTICAL_CHANNEL_EPSILON_M` | **12.0 m** | `DungeonMinimap3D` |
| 99F `facility` | `y=-12`，`floor_index=1`，`vertical_level=-1` | `_append_tower_record` |
| 98F `floor_01_entry` | `y=-24`，`floor_index=2`，`vertical_level=-2`，type `STAIR_LOBBY` | `Block00MasterOfficeLayout3D` L124 |

于是 99F 时对 98F 的任意房：

1. `abs(-24 − (−12)) = 12.0`，`> 12.0` 为 **false** ⇒ 不早退，进入通道判定；
2. 遍历到同一高度的 `floor_01_entry`：它是 `STAIR_LOBBY`（白名单命中），
   且 `vertical_level = -2 ≠ 0`（两条判据**同时**成立）；
3. 结论"这个高度属于垂直通道" ⇒ **98F 整层每一个房间**都通过过滤。

判据粒度是「高度」而不是「房间」，所以一间楼梯厅把整层都带进来了。
100F 天台没跟着出事，只是因为 `start` 的 `vertical_level` 恰好是 0，
且 `START` 不在通道白名单 —— 那属于运气，不是规则。

## 3. 修法

`_is_current_floor(record)` 取代所有绘制点里的 `_is_current_floor_y(record.position.y)`：

- y 在 0.45m 内 ⇒ 本层；
- 数据集带 `floor_index`（主塔/远征）⇒ **y 不符就不是本层，不再跨层**；
- 只有不带 `floor_index` 的旧数据集（普通地牢 / 合成用例）才继续放行跨层，
  且粒度降为**这一间房自身**是 `STAIRS_*` / `BASEMENT` / `ELEVATOR`。

配套：

- `_is_vertical_channel_y()` 删除（按高度的整层判据就是 bug 本体）；保留的
  `_is_current_floor_y()` 只给敌人红点这类没有房间记录的对象用，严格 0.45m。
- `get_current_floor_room_ids()`：探针与渲染**共用同一判据**，不再各写一套过滤。
- `get_snapshot()` 新增 `floor_isolation`（`floor_index` / `world_y`）与
  `current_floor_room_count`，把"本层到底有几间房"变成可断言的值。
- `copy_state_from()` 同步 `_has_floor_index`（M 键大地图靠它复制状态）。

## 4. 验收

**自检（开发期）**：`tools/_minimap_selfcheck.gd` 新增 `_check_floor_isolation()`，
用 99F facility + 98F entry/hub + 100F start 的合成层断言：

- `floor_isolation == "floor_index"`；
- 当前层房间 ID **不含** `floor_01_entry` / `floor_01_hub`；
- `get_room_screen_rect("floor_01_entry")` 为空矩形；
- `get_floor_label() == "99F"`。

合成记录的 `vertical_level` 必须写成 `-floor_index`（与 `Dungeon3D._record` 真实写法一致），
否则负向用例会**假通过** —— 第一版就踩了这个坑。

**负向**：把判据临时改回旧逻辑（同高度任一房 `vertical_level != 0` 即整层放行），
自检如期报红：

```
FAIL: 99F 基地的当前层混入了 98F 房间：["facility", "floor_01_entry", "floor_01_hub"]
FAIL: 98F 房间仍能取到屏幕矩形
```

恢复后 `MINIMAP SELFCHECK OK`。

**正式验收**：`verify_base_overhaul_flow` 在基地地面把玩家放回 99F 之后新增断言
`get_current_floor_room_ids()` 不含 `floor_01_entry`。这条在修复前必红
（98F 入口随基地初始化就进了 `_records`），修复后必绿。

真机链路证据（只回退 `src/ui/DungeonMinimap3D.gd` 跑同场景，探针直接读 `_record_by_id`）：

```
NEGCHECK 98F入口在records=true y=-24.00 old_judge=true
```

即：98F 入口确实在塔楼 records 里、y=-24，旧判据在 99F 下把它判成**本层**。
恢复修复后 `verify_base_overhaul_flow` 的同两条断言
（本条 + `get_floor_label() == "99F"`）均不报错。

**运行记录（如实）**：

| 项 | 结果 |
| --- | --- |
| `tools/_minimap_selfcheck.gd`（headless） | exit 0，`MINIMAP SELFCHECK OK`；负向 exit 0 + 2 条 `FAIL`（期望） |
| `verify_base_overhaul_flow`（headless，`--scene`） | exit 1，19 条失败均为**存量**：太阳峰值亮度、`ENV-BASE99-STAIR-L-Z5` 结构与行走面 5 条、`weapon_workshop`/五件设施 1 倍尺寸 2 条、主页面展示摄像机与灯光 7 条、99F 房间标签、基地脱困按钮 |
| 存量判定依据 | 只回退小地图文件再跑同场景：失败集是同一批去掉 9 条 —— 那 9 条是旧代码里 `get_current_floor_room_ids()` 不存在、`_verify_tower_location_and_ui` 在断言处抛错中断而**未执行**；两版都出现的 10 条与本改动无关 |
| `scripts/check_documentation_contracts.py` | exit 0，新增断链 0（7 条为 11-17/11-18 存量） |
| 套件的 `scene` 单例入口 | 未跑通：门禁阶段 `check_expedition03_room_layouts.py` 因 GBK stdout 抛 `UnicodeEncodeError` 提前 exit 1（既有环境问题，未进入 Godot 阶段）；改用等价隔离方式直跑场景：`APPDATA`/`LOCALAPPDATA` 指向临时目录 + `--headless --path . --scene …` |
| 未执行项 | 真机游戏内目视（业主截图那条路径）；M 键全层大地图的同场景观感 |

## 5. 边界与遗留

- 主塔内置层现在**完全不显示邻层的楼梯厅**。楼梯口仍然能从 3D 门洞看到；
  小地图不再替它占位。如果业主要"楼梯口在图上有个点"，应该走房型图标
  （`STAIRS_*` → stairs 图标只在**本层**启用），不是恢复跨层过滤。
- 远征关卡同样带 `floor_index`（恒为 0），行为不变。
- 历史兼容基地（`BaseWorld3D`）与普通地牢不带 `floor_index`，仍走 y 判据，
  只是跨层粒度从整层收到单间 —— 这类场景本来就极少出现多层。
- `tools/_minimap_selfcheck.gd` 不进验收套件，规则由 `verify_base_overhaul_flow`
  与 `verify_tactical_inventory_minimap_flow` 兜底。
