# Expedition runtime

远征 00、01 共用 `room_instances/expedition_01/f00_<room_id>_static_layout.tscn`。`DungeonRoom3D` 优先加载正式场景，再对齐房间并接入运行时门和交互；不把 00 复制成另一套房间。
`art_source/environments/tower_zones/expedition/source/` 下的房型与具体布局 JSON 及 `data/layouts/expedition/` 运行投影用于初始化与追溯，不得用整屋重生成覆盖手调摆放。

2026-12-14 起，两关非 Boss 房移除家具、非建筑陈设和附属碰撞，4 个隐藏模板复用清场后的壳体。地墙、顶盖、桥体、灯光、门和真实交互保留。安全屋套件仅借用 `floor_base`，主塔仍使用 15 包。Boss 深井不变。共享组件目录 `tower_zones/shared/runtime/shell_component_catalog.json` 共 197 条；房型 `room_type_components/runtime_manifest.json` 与导出清单各 94 条。

`远征关卡01` 是稳定编号；将来若要新增整区运行资产，沿用 `zone_expedition_vNNN.tscn`
这类稳定文件名，不把可变设定名写进路径。

## `common_components/` —— 远征自有通用组件库 v001

库 ID `ENV-EXPEDITION-L01-COMMON-COMPONENT-LIBRARY`，库根
`res://assets/art/environments/tower_zones/expedition`。
本轮 6 件，均为 **Boss 房专属**、无法用壳体通用件表达的件。范式 B（自包含可替换组件）：
视觉 GLB ＋ 稳定根 ＋ 契约写在 `metadata/`。

| slug | AssetID | Godot 包围盒 (x,y,z) m | 碰撞归属 |
| --- | --- | --- | --- |
| `base_floor_base` | `ENV-EXPEDITION-BOSSROOM-BASE-FLOOR-BASE` | 50 × 0.26 × 40 | 无 —— 承重归 `TowerFloorStage3D._build_support()` |
| `main_fault_screen` | `ENV-EXPEDITION-BOSSROOM-MAIN-FAULT-SCREEN` | 21.52 × 7.09 × 1.575 | 无 —— 底面离走行面 3.805 m，够不着 |
| `heavy_conduits` | `ENV-EXPEDITION-BOSSROOM-HEAVY-CONDUITS` | 47.31 × 3.672 × 32.304 | 无 —— 轴向包络盒会封死房间，不按包络持有 |
| `north_wall_typography` | `ENV-EXPEDITION-BOSSROOM-NORTH-WALL-TYPOGRAPHY` | 35.90 × 2.32 × 0.042 | 无 —— 底面离走行面 7.446 m，够不着 |
| `south_floor_marking` | `ENV-EXPEDITION-BOSSROOM-SOUTH-FLOOR-MARKING` | 3.697 × 0.012 × 2.727 | 无 —— 12 mm 地面贴花 |
| `debris_00` | `ENV-EXPEDITION-BOSSROOM-DEBRIS-00` | 2.425 × 0.22 × 1.988 | 无 —— 220 mm 地面固定碎屑 |

「无碰撞」是**按设计**，不是漏做；逐件理由写在 `metadata/collision_exclusion_reason`。
判定沿用入口安全房 v007 已确立的同类件判例（`entry_safe_room/floor_base` 归
`TowerFloorStage3D`；`north_nexus_sign` / `overhead_services` / `debris_papers` 一律
`no_blocking_by_design`）。

⚠ `heavy_conduits` 是 6 件里唯一「底部落在走行面附近」的实体。它按轴向包络盒
（47.31 × 32.30）给内嵌盒会把整个房间封死，故不持有阻挡；若后续美术确认它确实占据
玩家通路，须**由房间层另行下发分段碰撞盒**，不能改回包络盒。

## `room_instances/` —— 逐具体房间的运行时装配清单

02、03、04、05、06、09、10 的非空清单记录当前引用。01、08 原清单为 `null`，07 无该清单，均以正式静态场景为准。下列为历史归档结构，`acceptance/` 中原日志只代表当时的装配：

```text
room_instances/<room_id>/
├─ room_runtime_manifest.json     # 装配清单（含 assembly_route）
└─ acceptance/
   ├─ replay_verification_log.txt # 房型重放验收日志
   ├─ runtime_material_probe.txt  # 运行时逐表面材质探针日志
   └─ runtime_doors.txt           # 运行时门位探针日志（当时种子）
```

当前初始化：办公室 v009 默认 93，03 继承默认；桥房 v010 默认 174；连廊 v012 默认 76，04 用独立 106 实例；数据库 v014 默认 58，规划加角墙和实墙共 80。初始化数量不是当前静态摆放数。

### 历史导入样例（2026-09-27，非现行装配）

| room_id | 房型 | 组件库 | 装配分支 | 实例数 | 主层地砖 | 门扇节点 |
| --- | --- | --- | --- | --- | --- | --- |
| `f00_room_03` | `office_60x70` | `v009` | `room_type_layout_replay` | 106 | 48（通用 C01/C02） | 2 |
| `f00_room_05` | `bridge_60x50` | `v010` | `room_type_layout_replay` | 242 | 48（通用 C01/C02） | 2 |
| `f00_room_09` | `office_60x70` | `v009` | `room_type_layout_replay` | 106 | 48（通用 C01/C02） | 2 |
| `f00_boss` | `boss_50x40` | `v011` | `room_type_layout_replay` | 210 | 80（通用 C01/C02） | 2 |

> 组件库版本为 2026-09-27 同轮升版后的当时源版本：`office_room` `v006 → v009`、`bridge_room` `v007 → v010`、
> `boss_room` `v008 → v011`（旧目录保留为提亮前历史源，见设计页 §3.1.1）。运行时路径**不带版本号**，
> 版本只写在 `source/`、`asset_manifest.json`、PackedScene `metadata/asset_version`、本目录清单与场景账本。

当时的 `assembly_route` 按以下三分支记录初始化：`room_type_layout_replay`（分支 A0，直接重放房型
`component_instances.json`）、`blender_layout_replay`（分支 A，具体房间有差异布局）、
`whitebox_direct_assembly`（分支 B，白盒直装）。表中四房当时全部走 A0 —— 具体房间白模与
房型默认尺寸、门槽与必需设施一致，无 `instance_overrides`。

清单记录：房间编号/种类/白模源/组件源、逐组件稳定 PackedScene 引用与碰撞责任、
实例数量、房间局部包络、门洞契约与门位、版本哈希（`component_library_source_blend_sha256`）、
验收日志与关卡调用登记。**门位以运行时探针实测为准**（`probe_runtime_doors.gd`，
`RUN_SEED=77001199`）：房型源按规范不冻结门位，实跑门位由 `FloorPlanGenerator` 按种子现算
（设计页 §4.4），静态兜底样例推导的相邻面只作对照（`door_apertures_static_reference`）。
门位方向口径沿用跨语言红线：`+y` → 南、`−y` → 北。

⚠ 当前 `room_instances/` 包含正式静态场景、旧编辑器布局、清单与验收证据，不放过程源、白盒源或整屋 GLB。具体房间制作源路径为
`art_source/environments/tower_zones/expedition/source/room_instances/<room_id>/v###/`。

## 顶盖遮光件（TOP COVER）—— 封顶必须带碰撞

**有阴影 ≠ 能挡太阳。** 玩法侧的太阳判定（`EnemyIllumination3D._evaluate_sunlight`）
不读画面、不读材质，只从怪物身体采样点沿主太阳方向打一条
`occlusion_mask = 1`（关卡静态世界层）的物理射线：命中 ⇒ 采样点在投影里，
未命中 ⇒ 判 `sunlight`（每秒掉 2% 最大生命）。所以「封顶天花板画面上有影、
僵尸照样受阳光」的根因**永远是这件顶盖的 prefab 里没有碰撞体**。

本目录冻结的顶盖规范（`slot_role = room_type_component`、`collision_owner = self`、
`collision_policy = structural_box_proxy`、1 个全包络 `BoxShape3D` @ `y = +高/2`）：

| 房型 | 顶盖件 |
| --- | --- |
| `office_room` | `wall_top_service`、`ceiling_deck_5m`、`ceiling_ring_beam`、`ceiling_lighting`、`ceiling_service_cable_tray`、`ceiling_service_duct`、`ceiling_service_pipe_run` |
| `db_room` | `wall_top_service`、`ceiling_deck_40m`、`ceiling_deck_10m`、`ceiling_ring_beam`、`ceiling_lighting`、`ceiling_service_a`、`ceiling_service_b`、`ceiling_service_c` |

约定与守卫见设计文档 `docs/v0.1/06_技术施工_怪物精英与Boss.md` §7.3.1；
名单真源是 `scripts/generate_expedition_room_type_prefabs.py` 的 `TOP_COVER_OCCLUDER_SLUGS`，
生成器内有会硬失败的门禁，测试在 `tests/tooling/`。

⚠ **历史坑（已修）**：`office_room` 的顶盖件曾因 `slug.startswith("wall_t")` **前缀撞上墙族**
而恰好拿到碰撞 —— 靠命名巧合生效的契约已改为显式名单，`wall_top_service` 不再被当成实墙。

⚠ **`boss_room` 自身组件库里没有顶盖件。** 2026-10-12 over全封顶时复用本目录外的
`ENV-EXPEDITION-L01-DB-CEILING_DECK_40M`（DB 房天花承板，同族、同一条顶盖规范），
10 条 5m 宽板转 90° 铺满 50×40，由人工审计加入
`art_source/.../common_components/v011/component_instances.json` 的 `audited_additions`。
**重跑 `scripts/blender/regroup_room_type_components.py` 前必须先把封顶件并进 Blender 源**，
否则会被整段覆盖；守卫在 `tests/tooling/test_expedition_boss_ceiling_contract.py`。

## 壳体 5 类：复用，不在本目录复制

房间壳体的墙 / 门墙 / 门扇 / 地砖 / L 转角**复用既有组件**，本目录不另建副本，
避免同一件资产出现两份真源。**ID → PackedScene 的对齐表不在代码里**，统一由
跨区注册表解析：

`assets/art/environments/tower_zones/shared/runtime/shell_component_catalog.json`
（schema `shellstorm2.runtime_shell_component_catalog.v001`）

| 类 | 注册表 `component_id` | 运行时 prefab |
| --- | --- | --- |
| 实墙 5 m | `ENV-SHARED-GENERIC-WALL-STANDARD-5M` | `battle/runtime/common_components/wall_standard_5m` |
| 门墙 5 m | `ENV-SHARED-GENERIC-WALL-DOOR-5M` | `battle/runtime/common_components/wall_door_5m` |
| 门扇 5 m | `ENV-SHARED-GENERIC-DOOR-5M` | `assets/art/props/dungeon_3d/prp_tower_door_leaf_5m.tscn`（塔楼 A 套） |
| 地砖 5 m | `ENV-SHARED-GENERIC-FLOOR-TILE-R01-C01` / `-C02` | `battle/runtime/common_components/floor_tile_5m` |
| L 转角 5 m | `ENV-SHARED-GENERIC-CORNER-L-5M` | `assets/art/props/dungeon_3d/prp_corner_l_5m.tscn` |

每件登记 `aliases`（具体批次号，如 `ENV-BATTLE-COMMON-*` / `ENV-TOWER-CORNER-L-5M`）——
摆位源两侧任写其一都命中同一 prefab。L 转角角色实际由
`DungeonRoom3D._spawn_room_corner()` 装配（`FACILITY` 房取 base99 角件），注册表只为
「ID 可解析 + 台账可追溯」兜底。

解析链（`DungeonRoom3D._authored_component_prefab()`）四条口径：
注册表缺失 / 空 / schema 不符 → 报错 + 空表；条目缺 `prefab_path` 或 ID 重复登记 →
报错 + 跳过该条；未登记 ID → 返回 `null`，**绝不回退成别的组件**；登记了路径但文件不在
或加载不出 → 报错 + 返回 `null`。

## 复现与验收

```text
# 1) 导出 6 件 GLB（Blender 4.5，无头）
"D:\Program Files\Blender Foundation\Blender 4.5\blender.exe" \
    --background --factory-startup --python \
    source/common_components/v001/qa/export_boss_shell_components.py

# 2) Godot 首次导入，生成 .glb.import
Godot_v4.6.3-stable_win64_console.exe --headless --path <项目根> --import

# 3) 给 .import 打公共色盘契约（字节级保 LF；幂等）
python source/common_components/v001/qa/bind_boss_component_palette_imports.py

# 4) 生成 6 件 PackedScene 到本目录（范式 B，CRLF）
python source/common_components/v001/qa/build_boss_component_prefabs.py

# 5) 契约探针（96 项断言：可加载 / 元数据 / 尺寸 / 原点 / 无阻挡 / 色盘）
Godot_v4.6.3-stable_win64_console.exe --headless --path <项目根> --script \
    res://art_source/environments/tower_zones/expedition/source/common_components/v001/qa/probe_boss_component_prefabs.gd
```

`.import` 必须保持 LF（`.gitattributes` 已声明 `*.import text eol=lf`），且
`import_script/path` 指向 `tools/asset_pipeline/scene_facility_shared_palette_post_import.gd`；
本目录下 6 个 Run 时 `tscn` 保持 CRLF。
