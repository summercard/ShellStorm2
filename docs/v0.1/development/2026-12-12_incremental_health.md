# 增量健康清单 · 2026-12-12

[原始全量基线](2026-12-12_health_after_p2.md)有 78 个未通过场景。合并[第一轮修复](2026-12-12_p0_p1_repair.md)与[P1 收尾](2026-12-12_p1_close.md)后，25 项已有通过记录，53 项待关闭。本轮只重跑 5 项，均仍未通过。另 48 项保留历史证据。此表不推算当前全量通过率。

## 背包增量复测

bag4 批次两项背包专项及五项关联检查通过。原 78 项中累计 27 项有通过记录，余 51 项包括已确认按设计锁闭的西门测试。以下首次复现记录保留作对照。

保险格转装备按完整物品占地搜索合法位置。换包先在临时棋盘放回旧包，再按顺序安排其他物品，无法落地时拒绝操作。基础容量 40 格、8 列。满包换装从 48 格减为 42 格时验证 18 件落地，另测卸包退至 40 格时 2 件落地。测试按现有高可见度道具色盘和预制体面数 322、334、424 对照三款模型，未改美术资产。

## 首次复现及处理顺序

1. 99F 基地西侧通往 100F 天台的楼梯门由设计者暂时关闭。统一交互与楼层交接测试均引用 facility 的 west 门。开门断言按测试预期过期处理，移出 P1 功能缺陷，保留其他断言独立核查。
2. 优先核查物品转移。战术背包 23 条报错涉及保险格、快捷栏和装备，先独立验证第一笔拖放的源格、目标格和总数量，区分连锁失败与六列布局、颜色预期。已有独立背包测试通过记录。
3. 性能专项测得最慢主题生成 649.5 毫秒，上限 500。固定界面 226/171，含预览 241/190。与此前通过的 3D 增援用例范围不同。复核固定节点构成与冷加载耗时。
4. 静态房间 4 条断言。07 房门墙对齐及结构差异按手调来源复核。08 房在 verify_expedition_room_static_scenes.gd 第 113 行仍要求刷怪格等于地砖数，第 360 行已允许 42 格与 72 块地砖分别统计。先统一验证口径。首领房门数量单列。
5. 装备背包 186 条重复报错涉及材质名称、公共色盘和面数登记。按款式对照实物、清单和导入配置，面数单列，不按日志条数统计缺陷。

## 追踪表

Godot 4.7.2 无渲染隔离运行。基线日志目录为 ShellStorm2-work/audits/20261212_health_after_p2。其余批次位于 ShellStorm2-work/audits/20261212_fix01 下。场景名添加 verify_ 前缀对应日志。后续只更新受影响行，保留批次证据。首领房专项独立排期。

|场景|状态|批次|最近证据摘要|
|---|---|---|---|
|3d_performance_budget|本轮复现|incremental01|ERROR: Worst-theme initial generation exceeded 500ms: 649.5ms|
|backpack_equipment_flow|已通过|bag4|三款正式模型、满包换装、卸包指定位置与落地数量通过|
|expedition_room_static_scenes|本轮复现|incremental01|FAIL room_07 DOORWALL_south_yp12p5_xp0_5 门墙必须对齐真实 owner 端口及 room 轴：transform=[X: (-1.0, 0.0, 0.0), Y: (0.0, |
|tactical_inventory_minimap_flow|已通过|bag4|多格占位、保险格、装备、快捷栏与丢弃交互通过|
|unified_player_interaction_flow|测试预期待更新|incremental01|基地西侧楼梯门按设计暂时关闭，旧断言仍要求打开|
|arrival_gate_floor_bundle_flow|历史待核|基线|ERROR: 基地west侧门开启后没有播放开门状态|
|base99_optimized_packages_v021|历史待核|基线|ERROR: BASE99_OPTIMIZED_PACKAGES_V021_FAIL: 缺少GLB: res://assets/art/environments/base_facility_3d/components|
|base99_telescopic_ladder|历史待核|基线|ERROR: 直梯模型材质未绑定项目共用色盘|
|base_facility_framework|历史待核|基线|ERROR: 基础设施在新档中不可用：mission_operations|
|base_overhaul_flow|历史待核|基线|ERROR: BASE_OVERHAUL_FLOW_FAIL: 太阳峰值亮度不是1|
|base_world_flow|历史待核|基线|ERROR: Project entry is not the v0.1 tower-descent scene|
|boss_reinforcement_airdrop|历史待核|基线|ERROR: 静态随从/动态身份错误|
|celestial_fate_scope_flow|历史待核|基线|ERROR: scoped card failed: 教皇 (房间钥匙命运已退役；卡片未应用)|
|character_authoring_bundle|历史待核|基线|ERROR: Imported moving bones do not animate alternate feet|
|common_wall_door_components_v004|历史待核|基线|ERROR: wall_standard_5m 朝房内凸出 0.1675，超过上限 0.120，疑似并进了不该并的东西|
|egt_plan_bridge|历史待核|基线|BRIDGE FAIL: 桥接成功率 91.7% 低于 95%|
|encounter_preparation_hud_integration|历史待核|基线|ERROR: Node not found: "Player3D" (relative to "/root/VerifyEncounterPreparationHudIntegration/@Node3D@8").|
|encounter_trigger_room_flow|历史待核|基线|ERROR: 有限波必须没有总截止|
|expedition01_platform_sentinel|历史待核|slow|PLATFORM_CHECK FAIL running encounter shares the 01 reinforcement source|
|expedition01_room_guarantee|历史待核|基线|ERROR: 2026-12-03 起首枪保底不得再附带通用弹药：[{ "item_id": "item_ammo_pack", "count": 100.0 }]|
|expedition99_shared_boss|历史待核|基线|PLATFORM_CHECK FAIL first victory holds the gameplay camera for about one second before cutting|
|expedition_camera_door_proxies|历史待核|基线|FAIL boss 旧烘焙空代理必须清理|
|expedition_level00_flow|历史待核|基线|EXPEDITION00_FLOW_FAILED checks=1728 failed=10|
|expedition_level01_flow|历史待核|基线|ERROR: 读取界面标题不是远征关卡01：CloseAI数据库|
|expedition_monitor_boss_flow|历史待核|基线|EXPEDITION_MONITOR_REPORT {"checks":52,"failures":["Boss出生在已登记的战场锚点（实际 (222.5, -12.0, 252.5)，预期 XZ (222.5, 2|
|expedition_room_type_component_replay|历史待核|close13|FAIL  room_10 的 south 门位门洞被 2 个碰撞盒封住（空阻挡）|
|fate_character_completion|历史待核|基线|FATE_CHARACTER_COMPLETION_FAILED checks=130 failures=["失败不消耗命运槽"]|
|formal_3d_asset_import|历史待核|基线|ERROR: hair_dryer 可见握把/扳机未围绕根 GripSocket 完成下移校正|
|level_plan_design_source|历史待核|基线|LEVEL_PLAN_VALIDATE_FAILED levels=3 failed=1 checks=252|
|main_entry_cinematic_flow|历史待核|基线|ERROR: facility logout spawn value|
|main_entry_realtime_sun_flow|历史待核|基线|ERROR: MAIN_ENTRY_REALTIME_SUN_FAIL: 12:00太阳峰值不是1|
|monitor_boss_flow|历史待核|基线|ERROR: Aimed shots land on the model (median 0.429 m)|
|monster_ai_system_complete|历史待核|基线|ERROR: Attack token budget is not exactly 2 melee + 2 ranged: 1/0|
|narrative_opening_02_05|历史待核|基线|SCRIPT ERROR: Cannot call method 'to_global' on a null value.|
|narrative_timeline|历史待核|基线|ERROR: NARRATIVE_TIMELINE_FAIL: Boss032 九组camera.shot分界准确（实际 [5.4, 9.9, 14.4, 18.951, 23.5, 28.0, 32.2, 42.0|
|offscreen_enemy_indicator|历史待核|基线|ERROR: 视口尺寸不是基准 1280×720（实测 (1280.0, 1280.0)）；下面的贴边坐标断言不再成立|
|opening_script_runtime|历史待核|基线|ERROR: OPENING_SCRIPT_RUNTIME_FAIL: 冷启动落点是 floor_01_exit（实际 start）|
|pause_expedition99|历史待核|基线|ESC_TEST FAIL requires editor engine; use a real window for visual checks|
|performance_runtime_complete|历史待核|基线|ERROR: JSON checkpoint restore did not preserve exact ground loot|
|pushable_base_chairs|历史待核|基线|ERROR: 维修圆凳上座后相机高度抬升|
|second_elite_state_flow|历史待核|基线|ERROR: A projectile outside the boot outline was stopped by the torso column|
|secret_branch_flow|历史待核|基线|[FAIL] A28 子图房壳没摆正：secret_0_0 美术 42.4x52.8 vs 房间 30.0x40.0, secret_1_1 美术 42.4x52.8 vs 房间 30.0x40.0 —— 墙/门会错|
|star_physical_mounts|历史待核|基线|STAR_PHYSICAL_FAILED ["rock rolls on nonzero floor"]|
|strong_variant_eye_glow|历史待核|基线|ERROR: fat basecolor import channel drift: (0.26307, 0.183973, 0.146469)|
|strong_variant_monsters|历史待核|基线|ERROR: ranged_caster wrong actual bullet speed|
|tarot_fate_runtime|历史待核|基线|ERROR: expected 48 executable tarot cards, got 47|
|test_level_99_flow|历史待核|基线|ERROR: 测试关卡99 的 01→Boss 门策略应保留默认：{ "requires_clear": true, "requires_key": false, "triggers_fate": true }|
|tower03_expedition_entry|历史待核|基线|ERROR: 确认文字错误|
|tower_camera_occlusion_flow|历史待核|基线|ERROR: v0.1_REAL_CAMERA_FLOW_FAIL: 99层基地南墙没有保持固定视角抬升收拢契约|
|training_range_fate_loadout|历史待核|基线|ERROR: WORLD fate cards rejected in training range: fate_sun_key(房间钥匙命运已退役；卡片未应用)|
|unique_elite_roster_flow|历史待核|基线|ERROR: Elite elite_arms_taker did not execute its unique live behavior|
|verification_runner_contract|历史待核|基线|ERROR: 统一验收runner没有使用独立.godot导入缓存|
|workbench_menu_entry|历史待核|基线|ERROR: 99F 不应再实例化 monster_archive —— 那个位点的功能已经被换掉|
|3d_enemy_behavior_flow|已通过|first|加载、运行与日志通过|
|3d_parity_core|已通过|close12|加载、运行与日志通过|
|base_fixture_glow|已通过|lighting6|加载、运行与日志通过|
|combat_vfx_toon_v002|已通过|first|加载、运行与日志通过|
|electronic_mask_flow|已通过|smoke2|加载、运行与日志通过|
|enemy_action_recovery|已通过|first|加载、运行与日志通过|
|equipment_transaction_service|已通过|first|加载、运行与日志通过|
|expedition03_indoor_lighting|已通过|indoor7|加载、运行与日志通过|
|expedition03_special_room_relayout|已通过|close7|加载、运行与日志通过|
|fat_zombie03|已通过|repair3|加载、运行与日志通过|
|fate_economy_service|已通过|smoke9|加载、运行与日志通过|
|fate_integration_completion|已通过|fates|加载、运行与日志通过|
|full_3d_game_flow|已通过|close13|加载、运行与日志通过|
|lamp_furniture_chain|已通过|close13|加载、运行与日志通过|
|main_story_progress|已通过|first|加载、运行与日志通过|
|progression_gameplay_integration|已通过|verify5|加载、运行与日志通过|
|reactive_manor_props|已通过|reload14|加载、运行与日志通过|
|room_clear_counter_desync|已通过|first|加载、运行与日志通过|
|runtime_autosave_flow|已通过|first|加载、运行与日志通过|
|shotgun_shell_ammo_flow|已通过|release8|加载、运行与日志通过|
|tower_facility_inventory_binding|已通过|close13|加载、运行与日志通过|
|tower_journey_polish|已通过|first|加载、运行与日志通过|
|tower_lighting_wall_combat_regressions|已通过|close13|加载、运行与日志通过|
|weapon_fire_feedback|已通过|release8|加载、运行与日志通过|
|weapon_talent_return|已通过|first|加载、运行与日志通过|
