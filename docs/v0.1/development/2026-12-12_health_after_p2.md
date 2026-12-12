# P2 后全量健康复查

2026-12-12 · 工程 0.1.0 · da49ec22 加工作树 · TOOLING / WORLD-PLAN / ASSET-LEDGER

**发布验收未通过。** 288 个非渲染场景通过 210 个（72.9%），较[P1 基线](2026-12-12_p1_health.md)净增 11 个。12 项转绿，1 项由通过转为失败，77 项两轮均未通过。[P2 专项](2026-12-12_p2_stage.md)17/17 通过。冒烟 4/6 未改善。失败场景数不能直接换算为游戏缺陷数。

| 结果 | P1 | 本次 |
|---|---:|---:|
| 通过 |199|210|
| 预检失败 |3|1|
| 运行失败 |72|62|
| 日志失败 |7|6|
| 超时 |7|9|

## 处理顺序

1. **发布前优先复现两项冒烟失败。** 塔楼用例报告楼板遮光、楼层承重、楼梯相机及刷怪时序问题。完整流程报告起始拾取、玩家状态白名单及节点峰值 2,884，预算 2,780，超出 104。先从真实入口检查能否通行、拾取和完成流程，再对照手调布局与现行设计。保留性能预算。未据此认定全部为玩家可见故障。
2. **优先调查唯一新增失败。** verify_room_clear_counter_desync 全量及两个独立用户目录复测均为 8 项断言中失败 1 项。第 63 至 66 行按已有存活数加模拟虚高量，却以实体数量加模拟量作为预期。需记录注入前存活数、实体、在途预约和帧序。后续清房和归零断言通过，尚不能认定玩家会卡房，也不能直接归因于 P2。
3. **修复制作与验证链。** 共享色盘登记与源 UID 均为 cssshok2bl56n。827 个缓存均存在，但均早于色盘导入配置，专项退出 2。运行日志另有旧 UID dujor0htha6rn 回退文件路径的实证，未证明所有消费者均显示异常。建议隔离重导、实例化复验，并将色盘检查纳入统一入口。成长集成测试缺少 _verify_character_skill_loadout、_verify_scroll、_buy_route 三个函数。9 项超时中 5 项伴随脚本错误，先排脚本；另 4 项单独查等待与耗时。两项由运行失败转为超时，分别是 expedition03_special_room_relayout 和 expedition_room_type_component_replay。
4. **维护性。** src 下 445 个 GDScript 共 187,355 行，13 个超过 2,000 行。Dungeon3D 16,517 行、TowerDescent3D 11,055 行、DungeonRoom3D 9,644 行，共占 19.9%。模块边界检查和 10 个通用机制文件检查通过，仍建议按职责分拆。简易扫描忽略空行和注释，对至少 12 行的单行声明函数体检出两对重复候选，伤害与治疗数字的 _on_tick、网络空间与纯白空间的 refresh_targets。需核对变化频率后再决定是否合并。

## 制作与资产

统一交付十项均通过，另八项扩展检查通过七项。9 个分账本 1,608 条全量校验无登记问题，184 张贴图和 1,767 个模型通过贴图规则。命名历史欠账仍有 289 个文件、13 个目录。文档链接、功能追溯和运行设计数据投影通过，仅说明检查覆盖的结构、登记和投影一致，未人工核实所有设计语义。

|检查脚本|退出码|
|---|---:|
|check_room_contracts.py|0|
|check_domain_boundaries.py|0|
|check_level_decoupling.py|0|
|check_documentation_contracts.py|0|
|check_feature_traceability.py|0|
|check_verification_registry.py|0|
|check_classname_unique.py|0|
|sync_runtime_design_data.py|0|
|check_export_runtime_refs.py|0|
|check_asset_registry.py|0|
|check_asset_runtime_naming.py|0|
|check_label3d_fade.py|0|
|check_runtime_texture_policy.py|0|
|check_shared_palette_uid_binding.py|2|
|check_workspace_hygiene.py|0|
|check_special_item_delivery.py|0|
|check_expedition03_room_layouts.py|0|
|check_egt_room_types.py|0|

## 本次转绿

- verify_base99_loft_layout_v021
- verify_base99_remaining_facilities_v021
- verify_coin_bank_roll
- verify_expedition01_room_curtain
- verify_expedition01_spawn_ramp
- verify_expedition_fate_surplus
- verify_expedition_wave_chain
- verify_fate_weapon_completion
- verify_player3d_state_gallery_flow
- verify_progression_save_transactions
- verify_requested_experience_upgrade_flow
- verify_tower_extraction_return_flow

## 全部未通过场景

先列新增与冒烟，之后按类别列出。首条日志仅供定位，未必是根因。退出码按预检进程、预检日志、场景进程、场景日志排列。124 表示超时。

| 场景 | 上次 | 本次 | 退出码 | 首条线索 |
|---|---|---|---|---|
|verify_room_clear_counter_desync|通过|运行失败|0,0,1,0|ROOM_CLEAR_DESYNC_FAIL 前置条件不成立：虚高计数没写进去|
|verify_full_3d_game_flow|运行失败|运行失败|0,0,1,3|ERROR: Starter shotgun cannot enter the real 12-slot inventory|
|verify_tower_lighting_wall_combat_regressions|运行失败|运行失败|0,0,1,3|ERROR: Enemy below a streamed-out upper-floor slab is falsely classified as sunlight: { "illumination_state": "sunlight", "valid_illumination_sta|
|verify_combat_vfx_toon_v002|日志失败|日志失败|0,0,0,3|SCRIPT ERROR: Invalid call to function '_spawn_muzzle_effect (via call)' in base 'Node3D (WeaponModel3D)'. Expected 3 argument(s).|
|verify_main_story_progress|日志失败|日志失败|0,0,0,3|ERROR: [BaseManager] Refusing stale save: memory revision 0 ＜ disk revision 3 (stale_should_not_overwrite)|
|verify_runtime_autosave_flow|日志失败|日志失败|0,0,0,3|ERROR: [BaseManager] Refusing stale save: memory revision 10 ＜ disk revision 11 (world_time_interval)|
|verify_shotgun_shell_ammo_flow|日志失败|日志失败|0,0,0,4|ERROR: 2 resources still in use at exit (run with --verbose for details).|
|verify_weapon_fire_feedback|日志失败|日志失败|0,0,0,4|ERROR: 2 resources still in use at exit (run with --verbose for details).|
|verify_weapon_talent_return|日志失败|日志失败|0,0,0,3|ERROR: [Dungeon3D] Run settlement failed: { "success": false, "reason": "存档失败，行动结算已整体回滚", "transaction_id": "shop:run_settlement:itm_0006626d0560|
|verify_base_fixture_glow|超时|超时|0,0,124,3|SCRIPT ERROR: Assertion failed.|
|verify_electronic_mask_flow|超时|超时|0,0,124,3|SCRIPT ERROR: Invalid access to property or key 'emission_enabled' on a base object of type 'Nil'.|
|verify_expedition01_platform_sentinel|超时|超时|0,0,124,0|PLATFORM_CHECK FAIL running encounter shares the 01 reinforcement source|
|verify_expedition03_indoor_lighting|超时|超时|0,0,124,3|SCRIPT ERROR: Invalid access to property or key 'light_energy' on a base object of type 'previously freed'.|
|verify_expedition03_special_room_relayout|运行失败|超时|0,0,124,0|SPECIAL_ROOM_FAIL seed=77003244 open gate clears x=0.00 m (collider=/root/VerifyExpedition03SpecialRoomRelayout/ExpeditionLevel03_3D/Blocks/Exped|
|verify_expedition_room_type_component_replay|运行失败|超时|0,0,124,0|ROOM_TYPE_COMPONENT_REPLAY_FAIL checks=14749 failures=511|
|verify_fat_zombie03|超时|超时|0,0,124,3|SCRIPT ERROR: Invalid access to property or key '_meshes' on a base object of type 'Node3D (fat_zombie21_formal_visual.gd)'.|
|verify_fate_economy_service|超时|超时|0,0,124,0|180 秒内未退出，核对等待条件|
|verify_fate_integration_completion|超时|超时|0,0,124,3|SCRIPT ERROR: Cannot call method 'find_children' on a null value.|
|verify_3d_enemy_behavior_flow|运行失败|运行失败|0,0,1,3|ERROR: No collision expectation recorded for new enemy kind: fat_zombie21|
|verify_3d_parity_core|运行失败|运行失败|0,0,1,3|ERROR: 12-slot inventory / 2-slot insurance contract missing|
|verify_3d_performance_budget|运行失败|运行失败|0,0,1,3|ERROR: Worst-theme initial generation exceeded 500ms: 10107.5ms|
|verify_arrival_gate_floor_bundle_flow|运行失败|运行失败|0,0,1,3|ERROR: 基地west侧门开启后没有播放开门状态|
|verify_backpack_equipment_flow|运行失败|运行失败|0,0,1,3|ERROR: 2格背包材质名不合规|
|verify_base99_optimized_packages_v021|运行失败|运行失败|0,0,1,3|ERROR: BASE99_OPTIMIZED_PACKAGES_V021_FAIL: 缺少GLB: res://assets/art/environments/base_facility_3d/components/env_base99_remaining_facilities_v021|
|verify_base99_telescopic_ladder|运行失败|运行失败|0,0,1,3|ERROR: 直梯模型材质未绑定项目共用色盘|
|verify_base_facility_framework|运行失败|运行失败|0,0,1,3|ERROR: 基础设施在新档中不可用：mission_operations|
|verify_base_overhaul_flow|运行失败|运行失败|0,0,1,3|ERROR: BASE_OVERHAUL_FLOW_FAIL: 太阳峰值亮度不是1|
|verify_base_world_flow|运行失败|运行失败|0,0,1,3|ERROR: Project entry is not the v0.1 tower-descent scene|
|verify_boss_reinforcement_airdrop|运行失败|运行失败|0,0,1,3|BOSS_AIRDROP_FAIL 静态随从/动态身份错误|
|verify_celestial_fate_scope_flow|运行失败|运行失败|0,0,1,3|ERROR: scoped card failed: 教皇 (房间钥匙命运已退役；卡片未应用)|
|verify_character_authoring_bundle|运行失败|运行失败|0,0,1,3|ERROR: Imported moving bones do not animate alternate feet|
|verify_common_wall_door_components_v004|运行失败|运行失败|0,0,1,3|ERROR: wall_standard_5m 朝房内凸出 0.1675，超过上限 0.120，疑似并进了不该并的东西|
|verify_egt_plan_bridge|运行失败|运行失败|0,0,1,0|BRIDGE FAIL: 桥接成功率 91.7% 低于 95%|
|verify_encounter_preparation_hud_integration|运行失败|运行失败|0,0,1,3|ALL_TIMED_COMPILATION room=room_03 result=FAIL templates=4 cap=12 failures=5|
|verify_encounter_trigger_room_flow|运行失败|运行失败|0,0,1,3|ERROR: 有限波必须没有总截止|
|verify_enemy_action_recovery|运行失败|运行失败|0,0,1,3|ERROR: fat_zombie21收招时长 1.300s，登记值 -1.000s|
|verify_equipment_transaction_service|运行失败|运行失败|0,0,1,3|ERROR: Cannot seed incoming weapon|
|verify_expedition01_room_guarantee|运行失败|运行失败|0,0,1,3|ERROR: 2026-12-03 起首枪保底不得再附带通用弹药：[{ "item_id": "item_ammo_pack", "count": 100.0 }]|
|verify_expedition99_shared_boss|运行失败|运行失败|0,0,1,0|PLATFORM_CHECK FAIL first victory holds the gameplay camera for about one second before cutting|
|verify_expedition_camera_door_proxies|运行失败|运行失败|0,0,1,0|FAIL boss 旧烘焙空代理必须清理|
|verify_expedition_level00_flow|运行失败|运行失败|0,0,1,0|EXPEDITION00_FAIL entrance loads v008 PBR at the shared path: SafeRoomPackage_north_server_00|
|verify_expedition_level01_flow|运行失败|运行失败|0,0,1,3|ERROR: 读取界面标题不是远征关卡01：CloseAI数据库|
|verify_expedition_monitor_boss_flow|运行失败|运行失败|0,0,1,0|EXPEDITION_MONITOR_FAIL Boss出生在已登记的战场锚点（实际 (222.5, -12.0, 252.5)，预期 XZ (222.5, 207.5)）|
|verify_expedition_room_static_scenes|运行失败|运行失败|0,0,1,0|FAIL room_01 房型件 metadata 必须等于实际实体数 36|
|verify_fate_character_completion|运行失败|运行失败|0,0,1,0|FAIL: 失败不消耗命运槽|
|verify_formal_3d_asset_import|运行失败|运行失败|0,0,1,3|ERROR: hair_dryer 可见握把/扳机未围绕根 GripSocket 完成下移校正|
|verify_lamp_furniture_chain|运行失败|运行失败|0,0,1,3|ERROR: LAMP_CHECK isolate APPDATA before Autoload|
|verify_level_plan_design_source|运行失败|运行失败|0,0,1,0|LEVEL_PLAN_LEVEL_FAILED expedition_01 errors=2|
|verify_main_entry_cinematic_flow|运行失败|运行失败|0,0,1,3|ERROR: facility logout spawn value|
|verify_main_entry_realtime_sun_flow|运行失败|运行失败|0,0,1,3|ERROR: MAIN_ENTRY_REALTIME_SUN_FAIL: 12:00太阳峰值不是1|
|verify_monitor_boss_flow|运行失败|运行失败|0,0,1,3|ERROR: Aimed shots land on the model (median 0.429 m)|
|verify_monster_ai_system_complete|运行失败|运行失败|0,0,1,3|ERROR: Attack token budget is not exactly 2 melee + 2 ranged: 1/0|
|verify_narrative_opening_02_05|运行失败|运行失败|0,0,1,3|SCRIPT ERROR: Cannot call method 'to_global' on a null value.|
|verify_narrative_timeline|运行失败|运行失败|0,0,1,3|ERROR: NARRATIVE_TIMELINE_FAIL: Boss032 九组camera.shot分界准确（实际 [5.4, 9.9, 14.4, 18.951, 23.5, 28.0, 32.2, 42.032]）|
|verify_offscreen_enemy_indicator|运行失败|运行失败|0,0,1,3|ERROR: 视口尺寸不是基准 1280×720（实测 (1280.0, 1280.0)）；下面的贴边坐标断言不再成立|
|verify_opening_script_runtime|运行失败|运行失败|0,0,1,3|ERROR: OPENING_SCRIPT_RUNTIME_FAIL: 冷启动落点是 floor_01_exit（实际 start）|
|verify_pause_expedition99|运行失败|运行失败|0,0,1,0|ESC_TEST FAIL requires editor engine; use a real window for visual checks|
|verify_performance_runtime_complete|运行失败|运行失败|0,0,1,3|ERROR: JSON checkpoint restore did not preserve exact ground loot|
|verify_pushable_base_chairs|运行失败|运行失败|0,0,1,3|ERROR: 维修圆凳上座后相机高度抬升|
|verify_reactive_manor_props|运行失败|运行失败|0,0,1,3|ERROR: REACTIVE isolation must precede Autoload|
|verify_second_elite_state_flow|运行失败|运行失败|0,0,1,3|ERROR: A projectile outside the boot outline was stopped by the torso column|
|verify_secret_branch_flow|运行失败|运行失败|0,0,1,0|[FAIL] A28 子图房壳没摆正：secret_0_0 美术 42.4x52.8 vs 房间 30.0x40.0, secret_1_1 美术 42.4x52.8 vs 房间 30.0x40.0 —— 墙/门会错位|
|verify_star_physical_mounts|运行失败|运行失败|0,0,1,0|FAIL: rock rolls on nonzero floor|
|verify_strong_variant_eye_glow|运行失败|运行失败|0,0,1,3|ERROR: fat basecolor import channel drift: (0.26307, 0.183973, 0.146469)|
|verify_strong_variant_monsters|运行失败|运行失败|0,0,1,3|ERROR: ranged_caster wrong actual bullet speed|
|verify_tactical_inventory_minimap_flow|运行失败|运行失败|0,0,1,3|ERROR: Right backpack grid is not orderly 6-column layout|
|verify_tarot_fate_runtime|运行失败|运行失败|0,0,1,3|ERROR: expected 48 executable tarot cards, got 47|
|verify_test_level_99_flow|运行失败|运行失败|0,0,1,3|ERROR: 测试关卡99 的 01→Boss 门策略应保留默认：{ "requires_clear": true, "requires_key": false, "triggers_fate": true }|
|verify_tower03_expedition_entry|运行失败|运行失败|0,0,1,3|ERROR: 确认文字错误|
|verify_tower_camera_occlusion_flow|运行失败|运行失败|0,0,1,3|ERROR: v0.1_REAL_CAMERA_FLOW_FAIL: 99层基地南墙没有保持固定视角抬升收拢契约|
|verify_tower_facility_inventory_binding|运行失败|运行失败|0,0,1,3|ERROR: 99层保险柜没有显示I键背包的两件物品|
|verify_tower_journey_polish|运行失败|运行失败|0,0,1,3|ERROR: 跳时至夜晚太阳仍保持白昼|
|verify_training_range_fate_loadout|运行失败|运行失败|0,0,1,3|ERROR: WORLD fate cards rejected in training range: fate_sun_key(房间钥匙命运已退役；卡片未应用)|
|verify_unified_player_interaction_flow|运行失败|运行失败|0,0,1,3|ERROR: UNIFIED_PLAYER_INTERACTION_FAIL: 99F下端普通门没有打开|
|verify_unique_elite_roster_flow|运行失败|运行失败|0,0,1,3|ERROR: Elite elite_arms_taker did not execute its unique live behavior|
|verify_verification_runner_contract|运行失败|运行失败|0,0,1,3|ERROR: 统一验收runner没有使用独立.godot导入缓存|
|verify_workbench_menu_entry|运行失败|运行失败|0,0,1,3|ERROR: 99F 不应再实例化 monster_archive —— 那个位点的功能已经被换掉|
|verify_progression_gameplay_integration|预检失败|预检失败|2,3|SCRIPT ERROR: Parse Error: Function "_verify_character_skill_loadout()" not found in base self.|

## 证据与边界

Godot 4.7.2 Windows，同 P1 的 Python 隔离运行器，双路执行，Autoload 前隔离用户目录，每个阶段限时 180 秒。名单与 P1 完全一致。工程外 ShellStorm2-work/audits/20261212_health_after_p2 保存 run.py、summary.jsonl、各场景加载与运行日志、static.jsonl、code.json 和 solo1、solo2 复测。全量结束后复核已记录的 445 个源码文件哈希无变化。复用导入缓存，未重导资源，未做真实渲染、长时压力、导出包与人工通关验收。未修改游戏逻辑、资产、场景或测试预期。
