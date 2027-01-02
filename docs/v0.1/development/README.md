- 2026-12-30 · WORLD-PLAN / ENCOUNTER-EVENT · [远征 00–03 普通敌群逐房重排](2026-12-30_expedition_populations.md)。按原编成三倍设计，限时房按波次计算。桥房性能未达标，状态 partial。

- 2026-12-22 · WEAPON-COMBAT / VFX-POOL · [玩家附魔子弹改用普通子弹样式](2026-12-22_player_enchant_normal_bullet.md)：玩家附魔子弹（含标准弹/八弹种）改用同弹种普通飞行外观，无属性混色/标记/飞行附件/独立灯；附魔功能与命中不变，敌弹与滚石不改。
- 2026-12-22 · WEAPON-COMBAT / VFX-POOL · [玩家圆形子弹放大 30% 并使用弹体颜色](2026-12-22_player_bullet_scale30_tint.md)：玩家圆形弹图标视觉 ×1.30、核心/光刃去除白热混色改用本次弹色；敌弹保持原尺寸与白热核心，碰撞和战斗数值不变。
- 2026-12-21 · WORLD-PLAN / EXPEDITION-02 · [远征02 办公桌白盒碰撞分段](2026-12-21_exp02_desk_collision_segmentation.md)：`L06_reception` / `L14_desk_bank` 改按 L/U 形分段碰撞盒，去掉拐角与 U 形空腔的误阻挡；白盒 867 项、S1 走查 382 项通过。
- 2026-12-21 · WEAPON-COMBAT / WEAPON-OWNERSHIP · [豌豆手枪射速与弹速再升 50%、弹匣 30 发](2026-12-21_pistol_150pct.md)：7.5 发/秒、22.5 m/s、30 发；本地表现时钟不变，旧默认快照迁移默认容量。
- 2026-12-21 · PLAYER-LIGHT / ENEMY-AI · [关闭目标被阻挡后不可见的视野显隐功能（可一键恢复）](2026-12-21_target_visibility_off.md)：`PlayerVision3D.TARGET_VISIBILITY_ENABLED=false`，遮挡射线与代码全保留，改回 true 即恢复。
- 2026-12-21 · WEAPON-COMBAT / VFX-POOL · [僵尸入弹闪与绿血](2026-12-21_zombie_entry.md)：正面短闪和五滴绿血，保留背侧喷溅。
- 2026-12-21 · WEAPON-COMBAT / VFX-POOL · [僵尸枪击背侧绿血](2026-12-21_zombie_spray.md)：FX01-21 v005，180 ms 喷溅替代正面火花。
- 2026-12-21 · WEAPON-COMBAT / VFX-POOL · [手枪原速实射与单粒烟迹](2026-12-21_pistol_ribbon.md)：按上版慢放节奏实装 5 发/秒、15 m/s、轻微水平偏移，替代下条初版参数。

- 2026-12-21 · WEAPON-COMBAT / VFX-POOL · [豌豆手枪连射、命中与弹道留烟](2026-12-21_pistol_burst.md)：20 发/秒、60 m/s，双渲染器实射通过；整关与手机未验。

- 2026-12-19 · VFX-POOL / WEAPON-COMBAT / ENEMY-AI · [战斗受力、危险预警与四场实渲对照](2026-12-19_combat_feedback.md)。各模块维持 partial。

- 2026-12-18 · WORLD-PLAN / WORLD-ENTRY / ENEMY-AI / WORLD-GATE / WORLD-LOOT · [远征02 3F 门诊层玩法接入](2026-12-18_expedition02_floor3_gameplay.md)：3F 由 8 房扩为 11 房（诊疗长走廊 + 4 铁栏诊疗室，全医院 28 房/168 件家具），首波、10 m 手电感应推拉门、红圈怪群、药房医药 AI 补给、四间铁栏房主动 E 分别唤醒、抢救室临时普通 Boss 钩回吞噬已实装；无头逻辑 90/13/153 项通过，未做渲染/手感、正式美术、2F/1F 玩法或持续存档。
- 2026-12-17 · ASSET-PIPELINE · [低模灯塔海岛 v001](2026-12-17_lighthouse_island_3d.md)：Nano Banana 3 拆件、8 类三视图与颜色母图，Blender 低模/UV、独立重开验收、20 个 GLB 与整岛实渲；独立资产不接正式关卡。
- 2026-12-17 · WORLD-PLAN / WORLD-ENTRY · [远征02 破旧医院 S1 正式白盒接入](2026-12-17_expedition02_whitebox_integration.md)：ESC 场景测试经正式读取页进入，3F→2F→1F 切层，25 房 150 件家具、正常光影、离线网页平面图；正式美术/怪物与 S2–S4 未完成。
- 2026-12-17 · WORLD-PLAN / ASSET-PIPELINE · 远征02 破旧医院 S1 白盒（前置独立交付）：三层 25 房、每房 2 小/2 中/2 大共 150 件占位、12.9 m 墙高、Blender 与独立 Godot 走查；后续正式接入见下一行记录。
- 2026-12-17 · WORLD-ENTRY / UI-HUD · [远征03迁入 ESC 场景测试](2026-12-17_expedition03_esc_test_entry.md)：正式情报室隐藏，基地地面 Esc → 场景测试可直通；正式权限、稀土钥匙与存档字段不变，测试不写权限。专项逻辑门禁通过，既有无关失败与未实渲项见记录。
- 2026-12-16 · WORLD-PLAN / ASSET-PIPELINE · 远征03 [无限公馆 S3 v024](2026-12-16_exp03_manor_s3_v024.md)：20 种房间重排、7 种走廊保留，正式场景已接入，整关待 S4。
- 2026-12-16 · WORLD-PLAN / ASSET-PIPELINE · 远征03 [无限公馆 S2 v024](2026-12-16_exp03_manor_s2_v024.md)：42 件与带色整房已交审，游戏内仍用存量资产。
- 2026-12-16 · ASSET-PIPELINE / WORLD-PLAN · [场景四步交付 r8](2026-12-16_scene_delivery_r8.md)：同版设计和白盒、单文件带色整房、游戏内全关与文档回填、实机验收；不再单做样房。
- 2026-12-16 · ASSET-PIPELINE / WORLD-PLAN · [场景分阶段交付 r7](2026-12-16_scene_delivery_r7.md)：八阶段、四次确认，分开交源件和引擎预制件。
- 2026-12-16 · ASSET-PIPELINE / WORLD-PLAN · [新关卡场景制作与验收切换](2026-12-16_scene_pipeline_r6.md)：`shellstorm2-level-scene`，一关三图、结构固定 UV、样房先行。工具只预检资料，不代表已制作关卡。
- 2026-12-16 · WORLD-PLAN / ASSET-PIPELINE · [远征 00、01 陈设分组与斜角收边](2026-12-16_exp00_rhythm.md)：箱架 150 → 44 件，相邻不超过两件。通路和重建专项通过；撤离入口同机位负担下降，仍有两处超线。
- 2026-12-15 · WORLD-PLAN / ASSET-PIPELINE · [远征 00、01 通道净空与 08 封舱](2026-12-15_exp00_clearance.md)：12 间共 381 个仓储实例；贴墙摆放，取消路中散件，修正共享门框和墙面重叠。场景专项通过，整关仍有差项。
- 2026-12-15 · WORLD-PLAN / ASSET-PIPELINE · [远征 00、01 非 Boss 仓储套件与通路](2026-12-15_exp00_route_kit.md)：12 间、448 个实例，保留手动封区；仅 00 商人房平移两组。完成装配专项，整关回归仍有既有差项。
- 2026-12-14 · ASSET-PIPELINE · [远征 00、01 非 Boss 房清场](2026-12-14_exp00_01_furniture_retire.md)：331 个陈设、碰撞和账本，含共享保留项与回归差异。
- 2026-12-14 · ASSET-PIPELINE · [远征 00、01 场景美术重制前基线](2026-12-14_exp00_01_scene_art.md)：共享布局、编成与手调、历史同屏和本地 Skill；两关刷新图底图依赖待更新。
- 2026-12-13 · PERFORMANCE-RUNTIME · [同屏资产参考](2026-12-13_screen_assets.md) · [单房间性能底表](2026-12-13_room_performance_baseline.md) · [全局 P0 实施与增量复测，含群体死亡与进房联合复测、全局联合回归](2026-12-13_global_p0.md)

- 2026-12-13 · PERFORMANCE-RUNTIME / WORLD-ENTRY · [本轮性能改善计划](2026-12-12_performance_improvement_plan.md)，第 0 批见[生成、HUD 和卡图复测](2026-12-13_performance_batch0.md)、命运卡贴图对照、12 项全局任务及各批增量复测。Boss 房、房间装配及资产面数独立排期。后续制作见[性能优化统一规范](../13.2_性能优化统一规范.md)。专项依据见[家具阻挡](2026-12-12_spawn_furniture_audit.md)和[命运卡弹窗](2026-12-12_fate_popup_performance.md)。
- 2026-12-12 · TOOLING · [P2 后全量健康复查](2026-12-12_health_after_p2.md)
- 2026-12-12 · WORLD-PLAN / TOOLING · [P2 房间生命周期与制作流程](2026-12-12_p2_stage.md)
- 2026-12-12 · RUN-BANK / WORLD-PLAN · [P2 首批模块拆分](2026-12-12_p2_modules.md)
- 2026-12-12 · RUN-BANK / RUN-SETTLE · [归航、命运效果与手调装配回归](2026-12-12_playfix.md)
- 2026-12-12 · TOOLING / ASSET-PIPELINE · [P1 工程健康复验及未通过场景](2026-12-12_p1_health.md)
- 2026-12-12 · PERFORMANCE-RUNTIME / WORLD-PLAN / ENCOUNTER-EVENT · [主塔、主线及远征 00/01/03 性能实测](2026-12-12_performance_audit.md)。含逐帧结果、预热开关对照、重资产清单及分级优化方案。
- 2026-12-10 · WORLD-PLAN / ASSET-PIPELINE / GRAPHICS-POSTFX · [战局通用地砖 C01/C02 换 PBR 面片 v007 + 98F 改铺走廊砖](2026-12-10_floor_tile_pbr_panel_v007.md)。四轮：① 几何 20 网格压到单块薄盒（4436→24 三角面），细节交三张外链贴图，撕掉 `.glb.import` 上的共享色盘后处理（它会静默覆写 baseColor）；② albedo 调色压低对比、黄条降饱和（s 0.640→0.454，深灰 v 0.347→0.354，整体对比 0.573→0.507）；③ 三张贴图统一 256（运行时纹理 2.67 MB→171 KB，省 93.7%，1024 母版归档在 art_source）；④ 98F 区块00 改铺远征走廊三变体地砖（49 块：A18/B18/C13），判据用布局 ID 而非楼层号，parity 用 %3 让第三变体真出现。踩坑：先改「深色砖」分支一块没换（98F 清单里的砖是 builder 直出的通用 ID，不在名单里），靠新增探针才发现；走廊三件原本缺 `snap_to_walk_plane_offset_m`，补 −0.397 后顶面才落在走面。`verify_block00_floor98_assembly` 新增 5 条套件归属断言（原来换错套件不报错、其余 280 项全绿）；五项地砖门禁 exit 0，远征01/相机两项 16 条失败经回退对照确认是既有债务。真机观感未验。
- 2026-12-10 · LEVEL-PLAN / ENEMY-AI · [新加的 `monster_ai` 键白名单把远征00 整关拒启](2026-12-10_monster_ai_key_whitelist_blocking.md)。业主「开编辑器启动进不去游戏」：截图那句「远征规划无效，拒绝启动」是固定串，真因只进输出面板。探针跑生成路径拿到真因 —— 上一轮新增的 `_validate_monster_ai()` 白名单照设计稿写了 9 个键，漏了 3 个真实读点（`preactivation_range_m` / `lost_sight_sec` / `crt_wake_link_radius_m`），而远征00 room_01 正在用 `crt_wake_link_radius_m` ⇒ `unknown_key` ⇒ `valid=false` ⇒ 拒启。补 3 键并钉死「白名单 = 读点集合」；失败状态行改为显示真因。`verify_expedition_level00_flow` 1629 项 0 失败；`room_overlap` 2 条为既有债务。编辑器内真跑待业主确认。
- 2026-12-10 · ENEMY-AI / ASSET-PIPELINE · [`ranged_caster` 正式名与账本对齐：孢子射手 → 保安僵尸](2026-12-10_monster_naming_alignment.md)。业主「账本和游戏内的命名不匹配」。四处名字来源全表对照后确认只有这一条是真错位：账本 r7（v004 已完成）、变种名「保安僵尸-强化怪」、`Enemy3D` 兜底名三处都已用「保安僵尸」，只有注入器那行还是旧程序名「孢子射手」。改 1 个字符串；并给 `verify_strong_variant_monsters` 补「变种名必须由原怪名派生」的守卫（原来两组断言各查一边，谁都不查派生关系，所以漂了两个版本没人报红）。反向对照 6→6 同集合，samples 44270→44274（+4 全过）；弹速 6 条红项为既有债务。账本侧未动（AssetID 是稳定字段）；`boss`「准首领」是死值、`吞弹者·孢子射手` 专名、`fat_zombie21` 缺注入器行三项留待裁决。
- 2026-12-10 · VFX-POOL / WEAPON-COMBAT · [僵尸受击件 FX01-20 退役](2026-12-10_goo_hit_retire.md)。业主「这个特效先去掉　包含账本也删除。退役这个。」先查清了一件事：受击件观感自 10-14 起从未变过，业主记忆里的「新的」其实是僵尸死亡件 FX01-19 v005 的 Epic Toon FX 血爆。本轮按口径整件退役：脚本、Prefab、池注册、`uses_goo_hit_burst()`、两条调用方的僵尸分支与派生尺寸全部删除；枪击收敛 FX01-21、近战收敛 FX01-05，僵尸的 ×2.0 粒子倍率保留。账本删两行（asset_count 1531→1530），基线与域变更日志同步；openpyxl 曾把 xlsx 写坏一次、已从备份恢复并改为原子替换。受击专项 samples=103 exit 0（新增三条反向门禁），近战反馈 exit 0；打僵尸新观感的真实渲染未做。
- 2026-12-10 · VFX-POOL / WEAPON-COMBAT · [子弹灯性能收敛](2026-12-10_bullet_light_budget.md)。保留灯不换面片这条路的三项优化：关高光（此前吃引擎默认 0.5）、淡出 `55/15 → 24/10`、`ProjectilePool3D` 全局灯预算按相机距离只留最近 8 盏（其余只灭灯、不销毁节点）。快照拆成"声明层 / 渲染层"，避免单发验收被全局预算误判。**同日补修附魔灯漏网**（业主追问「感觉子弹的灯不止八个」）：名额原先只下发主体灯，而附魔弹亮的是 `EnchantmentLight` ⇒ 附魔灯不受预算约束、且空转占用名额；修后语义为「预算 N = N 发真正亮灯」。8 盏之外的约 2 盏 `MuzzleLight`（energy 5.0）是刻意不收敛项。专项 `samples=71 → 84` 通过，反向对照三组分别精确红 16 / 8 / 2 条；附魔回归 18189 项 7 条失败与既有记录一致、未新增。真实渲染、帧时间实测与预算滞回未做。
- 2026-12-10 · BASE-FACILITY / UI-HUD · [去掉设施头顶的锁定原因文案](2026-12-10_facility_lock_hint_removed.md)。业主圈掉「远征情报室已锁定 · 击败首个Boss后开启」。真身不是 HUD 而是 `BaseFacility3D` 的 `PromptLabel`（Label3D，字号 50，锚在 51 号全息平台正上方 global=(5,-9.15,3.27)）；改为不可用时清空文本，可见性抽出 `_apply_prompt_visibility()` 统一判「聚焦 + 在范围 + 有字」，`availability_reason` 仍留在快照里。8 设施探针新增三条不可用断言（不显示/空文本/快照非空）后全绿；按 E 静默属遗留缺口。
- 2026-12-10 · UI-HUD / WORLD-PLAN · [99F 基地小地图画出 98F 地形：楼层隔离修正](2026-12-10_minimap_floor_isolation.md)。层高 12m、垂直通道容差 12m、98F 入口是 `STAIR_LOBBY` 且 `vertical_level=-2` 三条叠在一起，旧判据按「高度」放行 ⇒ 一间楼梯厅把 98F 整层带进 99F 基地小地图（连带把包围盒撑大、地图被压缩）。改为按 `floor_index` 严格分层、跨层放行粒度收到单间房；自检与 `verify_base_overhaul_flow` 各加一条会红的断言，负向已验证。
- 2026-12-10 · RUN-BANK / SAVE-PROFILE / BASE-SHOP · [归航金币入账：惩罚先判、进基地即转](2026-12-10_coin_bank_sweep.md)。死亡与中途退出仍在战局内清空局内金币（两条 abandon 入口本轮才补上，此前撤退会把钱留在身上），此后任何方式进入 99F 基地即整笔转入 `extraction_points`（先写盘再清账户，清后立即 flush 快照防重复入账）。真机三条动线未执行；两处后果待裁决：爬楼梯也算归航、99F 改造台付款账户为空。
- 2026-12-09 · RUN-BANK / UI-HUD · [归航入账数字滚动与内存回执](2026-12-09_coin_bank_roll.md)。左上金币从入账前滚到入账后并浮 `＋N`，时长 `clamp(0.75+0.0006×N,0.75,1.80)`s；回执只在内存、读即消费、不落档。滚动期间禁止读数刷新覆盖；真渲染未验。
- 2026-12-09 · WORLD-PLAN / ENCOUNTER-EVENT / ENEMY-AI · [远征00 十房刷怪编成按批注重排](2026-12-09_exp00_spawn_roster_rework.md)。room_01–room_10 逐房重排盒位、怪种、数量与通电状态；room_05 对齐远征01 同盒位同数量，room_01 四台电视怪改未通电并新增 12 m 警告式联动（缺省关闭的数据驱动能力）。整关流程专项 1629 项、CRT 专项 840 项均 0 失败，写死旧编成的五处断言改为从作者数据派生；room_06 箭头位移与部分估位待确认。
- 2026-12-09 · BASE-FACILITY / UI-HUD · [贩卖机商品卡缩为「图标 + 名称 + 价格」](2026-12-09_vending_card_compact.md)。卡面从 6 行裁到 3 行，2 列 194×220 → 3 列 129×128，一屏 6 件 → 15 件；买不起不再改写按钮文字，改「禁用它 + 价格转红 + tooltip」。顺带修正 `verify_base_vending_visual` 两条陈旧断言（货架 10→7、保险柜格查错节点类型）。
- 2026-12-09 · VFX-POOL / WEAPON-COMBAT · [关闭子弹飞行附魔粒子](2026-12-09_bullet_enchant_particles_off.md)。主人反馈太卡，改用 `BULLET_ENCHANT_PARTICLES_VISIBLE` 总开关；附件根与灯保留，粒子 0 模拟 0 draw pass，回 `true` 即恢复。逻辑专项 7 条失败为既有主体路由旧断言，未新增。
- 2026-12-09 · WORLD-PLAN / ENCOUNTER-EVENT · [远征00怪物刷新图正式归档](CHANGELOG.md#2026-12-09--远征00怪物刷新图正式归档)。13房正式图鉴沿用00/01共享美术、独立编成和统一生成入口；真实底图、附件、网页与数据一致性通过，原01入口保留。未改实际游戏配置，整关验收状态不提升。
- 2026-12-09 · WORLD-PLAN / ENCOUNTER-EVENT · [怪物刷新图纳入关卡设计文档](2026-12-09_exp01_spawn_atlas_documents.md)。远征01正式图鉴、13房底图/标注图与来源清单同目录归档，统一制作和查阅入口；既有六房调整回填权威楼层源，运行投影保持不变。附件专项通过，整关状态不提升。
- 2026-12-08 · NARRATIVE-TRIGGER / WORLD-ENTRY / BASE-FACILITY / SAVE-RUN · [主线开场 r4：固定高度运镜与97F首战入口](2026-12-07_main_story_prologue_rebuild.md#9-r4-固定高度运镜与97f首战入口)。P2/P3 保持原机位景别，两跑原踏步亮起、正面走向真实拾取、P4 贴近门洞。97F末门直达00，最终首胜后情报室永久开放。隔离逻辑、真实画面、中止、携带交接及返航专项通过；整关真人验收保留。
- 2026-12-08 · WORLD-PLAN / WORLD-GATE / ENEMY-AI / WORLD-LOOT / SAVE-PROFILE / PERFORMANCE-RUNTIME · [98F 裂口与 97F 附楼跨房间显示修复](2026-12-08_route_streaming.md)。开放邻房实体提前就绪并保持原视野判定，侧门、折返、导航、掉落及内存续档通过；最终真实渲染 322 项、0 失败，不改变灯光和整体状态。
- 2026-12-08 · TALENT-PROGRESSION / UI-HUD · [角色天赋 r9：外围 GUI 回归棱镜线框](2026-12-08_character_talent_prism.md)。中央网络原样保留；外围统一字体、线框、按钮及白方键帽，双分辨率各 716 项通过。
- 2026-12-08 · TALENT-PROGRESSION / UI-HUD · [角色天赋全息界面 r8 与键位互换](2026-12-08_character_talent_ui.md)。Y 角色天赋、M 大地图；39 格和 67 边保留，新增三栏、点亮和流光反馈，双分辨率真实渲染及输入/存档回归通过。
- 2026-12-07 · FATE-RULES / WEAPON-OWNERSHIP / TALENT-PROGRESSION / UI-HUD · [枪械返航与豌豆手枪命运天赋树](2026-12-07_weapon_fate_talent_tree.md)。八层卡牌路径、三选一、枪械保留与角色目录拆分。
- 2026-12-07 · PRESENTATION-CHARACTER / TOOLING / NARRATIVE-TRIGGER · [面罩玻璃反光层 + 98F/97F 刷怪示意页](2026-12-07_mask_glass_and_floor98_atlas.md)。面罩加独立叠加反光罩（换表情与播影片都不会把它冲掉）；98F 换成真美术正交俯拍加标注的图集；97F 可达性一度被我判错（漏了北向井道），现已实测更正为「路通、缺内容层」，25 项断言盯着。反光观感未真机确认，状态 `development`。
- 2026-12-08 · NARRATIVE-TRIGGER / WORLD-ENTRY / WORLD-PLAN / ENEMY-AI / SAVE-PROFILE · [主线开场 r3：床前主路与面罩渐亮返修](2026-12-07_main_story_prologue_rebuild.md#8-r3-床前主路与面罩渐亮返修)。正式床前矩形、五个原生灯、P2/P3 同一紫灯站位、地面道具展示及跟随回镜已复验；固定编成保留。终版隔离专项逻辑155项、实渲161项均0失败，资产备注已同步。人工整线、全量套件和历史门禁遗留详见记录。
- 2026-12-07 · WORLD-ENTRY / PERFORMANCE-RUNTIME · [远征邻房准备与门禁解耦](2026-12-07_room_nearby_preparation.md)。共享逻辑按端口准备邻房，从远征 03 验证关门预备、原刷怪节奏和帧预算。
- 2026-12-07 · TOOLING · [Windows 本地可玩包导出](CHANGELOG.md#2026-12-07--windows-本地可玩包导出)。`ShellStorm2.exe` 477.3 MiB，导出边界与运行时引用门禁通过；隔离 headless/GUI 启动通过；未公开发布、签名、全量套件和目标设备长测。
- 2026-12-05 · TALENT-PROGRESSION · [角色等级与天赋首期施工](CHANGELOG.md#2026-12-05--角色等级与天赋首期施工)。独立规则、行动账和档案只读边界已验；未开放正式经验、加点写入或键位。
- 2026-12-05 · ENEMY-AI / ASSET-PIPELINE · [甩线怪与黄眼射手千面以下](CHANGELOG.md#2026-12-05--甩线怪与黄眼射手千面以下)。同一活体网格，各 998 三角、32 骨，屏幕图集各 256×256；各自出手与碰撞不变，正式接入并完成 03 房固定满编实拍。
- 2026-12-05 · ENEMY-AI / ASSET-PIPELINE · [滚屏球去触手与范围放大](CHANGELOG.md#2026-12-05--滚屏球去触手与范围放大)。活体 v007 去六根粗触手，保留七屏；体型、碰撞与近战距离乘 1.20，伤害值不变。
- 2026-12-05 · ENEMY-AI / ASSET-PIPELINE · [远征 00 六只电视怪低于 2000 三角](CHANGELOG.md#2026-12-05--远征-00-六只电视怪低于-2000-三角)。甩线怪、小黄各 1,966，滚屏球 1,960，干扰者各 1,832；六份活体模型原位替换，骨骼、图集、玩法及碎裂交接不变。
- 2026-12-05 · ENEMY-AI / ASSET-PIPELINE · [远征 00 电视怪本体局部减面](CHANGELOG.md#2026-12-05--远征-00-电视怪本体局部减面)（上一轮基线）。干扰者各 7,645、滚屏球 7,935 三角；正式关卡回归及当轮 05 室固定满编实渲见记录。
- 2026-12-05 · GRAPHICS-POSTFX / UI-HUD / DIALOGUE-UI · [世界空间 UI 移动残影](CHANGELOG.md#2026-12-05--世界空间-ui-移动残影)。保留设施提示、头顶气泡与准星的正式节点和材质；桌面默认改为 MSAA 2×，兼容旧画质配置，逐帧真渲染有对照。
- 2026-12-04 · ENEMY-AI / WORLD-LOOT / ASSET-PIPELINE · [宝箱怪 v005 与骨骼开箱](CHANGELOG.md#2026-12-04--机械拟态-v005骨骼蒙皮与骨骼开箱)。两档原位导入 23 骨、13 剪辑；远征 03 双档开箱、拟态战斗、切房与读档通过。双档 Forward+ 六阶段及台账遗留见记录。
- 2026-12-04 · BOSS-STAGES · [武装平台锁定两秒下砸与抬臂退警](CHANGELOG.md#2026-12-04--武装平台锁定两秒下砸与抬臂退警)。锁定地格即闪红，2 秒后下砸，抬臂收回后恢复；01 真渲染和 99 无头专项通过。
- 2026-12-04 · BOSS-STAGES · [武装平台落掌地板警告](CHANGELOG.md#2026-12-04--武装平台落掌地板警告)（初版）。复用原红色屏幕图集，按锁定落点分格告警。
- 2026-12-04 · LEVEL-PLAN / ENEMY-AI · [远征01 room_03/04/05 触发区与场景按批注调整](2026-12-04_exp01_room030405_trigger_and_void.md)。`encounter.trigger` 支持数组，双入口房各一处；room_03/04/06/09 改双区并各带入口，room_04 内墙压到 3 m 加零碰撞封盖；顺带修掉「触发区不跟房旋转」——room_03 转 180° 时尺寸不变、越界校验拦不住，触发区会静默落在相反半边。
- 2026-12-04 · LEVEL-PLAN / ENEMY-AI · [踩点触发新增矩形盒 `shape:"box"`](2026-12-04_encounter_trigger_box_shape.md)。原三种形状凑不出「位置任意 × 不可绕过」：door_entries 被门绑死、circle 贴墙可绕、band 只能横贯整房。中心只认 `center_m`，`offset_m` 改判报错键；`opposite_entry` 放宽到 box 但强制写入口。
- 2026-12-04 · WORLD-PLAN / ASSET-PIPELINE · [Boss 房02 后方六座凸出塔随墙北移 9.9 m](2026-12-04_boss_room02_matrix_towers.md)。第一轮漏掉同一面墙上的六座机柜塔（slug 是 compute_tower_*，不叫 matrix_*），它们从井底升到甲板上方 11 m，屏组后撤会穿进去 3.9 m；本轮随墙同位移北移，守卫扩为「后方墙组」。
- 2026-12-04 · WORLD-PLAN / ASSET-PIPELINE · [Boss 房02 北面矩阵墙北移 9.9 m，外壳墙回退到 -70](2026-12-04_boss_room02_matrix_wall.md)。穿模真因是屏组后方的矩阵墙没跟着动（-40 vs -42.4），该排 91 个模块 + 3 条缆束北移到 -50，净空 5.68 m；前两轮的外壳墙加深全部回退。
- 2026-12-04 · WORLD-PLAN / ASSET-PIPELINE · [Boss 房02 北墙再退 30 m 与 15 段封口](2026-12-04_boss_room02_north_wall_125m.md)（已回退）。第二轮把北墙从 -95 再退到 -125，围护按 6 个新舱段续成 15 段、屋顶遮光盒扩到 55 m 段；屏组后撤 6 m 后净空 82.18 m。同批新增二阶段过场录制探针（正式 TAKEOVER 剧本，`--write-movie` 逐帧出片）。
- 2026-12-04 · WORLD-PLAN / ASSET-PIPELINE · [Boss 房02 北墙再退 25 m 与整套封口](2026-12-04_boss_room02_north_wall_25m.md)。共享完整场景把北墙从 z=-70 覆写到 -95，侧墙／底／顶按 5 个 5m 舱段续满、屋顶遮光盒补 25 m 段；屏组后撤 6 m 后到墙内表面实测净空 52.18 m，战斗台专项新增真实网格净空断言。
- 2026-12-03 · ENEMY-AI / ASSET-PIPELINE · [干扰者与滚屏球骨骼蒙皮重制](CHANGELOG.md#2026-12-03--干扰者与滚屏球骨骼蒙皮重制)。干扰者三色共享骨架和动作，滚屏球以球心骨前滚整圈，原 18 件碎裂单列；已通过 Blender 和 Godot 隔离验收，未替换正式资源。
- 2026-12-03 · ENEMY-AI / ASSET-PIPELINE · [甩线怪与小黄正式接入远征 00](CHANGELOG.md#2026-12-03--甩线怪与小黄正式接入远征-00)。既有内容 ID 与运行路径原位升级，复用同一套六块碎裂，小黄从瞳孔射出原圆弹；分开记录正式关卡、真实渲染与导出包核验。
- 2026-12-03 · ENEMY-AI / ASSET-PIPELINE · [小黄 v003 换皮与瞳孔射击](CHANGELOG.md#2026-12-03--小黄-v003-换皮与瞳孔射击)。仅换现有黄色贴图，沿用共享骨架、七段动作和六块碎裂，只新增一段瞳孔射击；正式包不变。
- 2026-12-03 · ENEMY-AI / ASSET-PIPELINE · [甩线怪 v007 状态动作与六块碎裂](CHANGELOG.md#2026-12-03--甩线怪-v007-状态动作与六块碎裂)。补全断电、唤醒、受击和亮／暗态死亡，独立制作四大两小的落地特效；未切换正式运行资源。
- 2026-12-03 · ENEMY-AI / ASSET-PIPELINE · [甩线怪 v006 走路与甩线攻击](CHANGELOG.md#2026-12-03--甩线怪-v006-走路与甩线攻击)。参考旧版步相及第 105 帧，沿用 v005 模型、骨架与待机，新增 `move / attack` 骨骼动作；未替换正式表现。

- 2026-12-07 [枪械 GDD 逐项继续开发](2026-12-07_weapon_gdd_followup.md)。归档 Word 原稿，推进炮塔保底、混搭、攻击预览、武器轮廓及压力专项。
- 2026-12-07 [枪械命运天赋界面 r5](2026-12-07_weapon_talent_interface.md)。调整横向布局、锁定状态、鼠标预览和分歧焦点。

- 2026-12-07 [豌豆手枪终极与角色经验天赋落地](2026-12-07_progression_completion.md)。角色经验结算、M／Y 键、六件武器部件与九个终极验收。

- 2026-12-03 · WEAPON-COMBAT / WORLD-LOOT · [出厂枪维持豌豆手枪 + 射速 ×2 / 弹匣 20](2026-12-03_starting_weapon_pistol_rate_mag.md)。当日先换初始步枪、随即按业主要求换回；`fire_rate` 2.3 → 4.6、`magazine_size` 10 → 20（打空时长与单匣周期逐值不变，DPS 翻倍）；顺手修掉门策略源码守卫的假红与「命运槽 8 vs 4」的长期假红；内容库 G22/N22 与武器账本域变更日志 v0.1.115 已同步。

- 2026-12-03 · ENEMY-AI / ASSET-PIPELINE · [甩线怪 v005 骨骼蒙皮与待机](CHANGELOG.md#2026-12-03--甩线怪-v005-骨骼蒙皮与待机)。模型／动作双母版，六线足的蒙皮与接座以及 `idle` 已过 Blender 源验收；未替换正式表现。

- 2026-12-02 · WORLD-PLAN · [98F 走廊↔门厅南向墙拆除](2026-12-02_floor98_hub_lobby_south_wall.md)。业主截图圈的那面墙不是独立墙件，而是门厅西南 L 件 `CORNER_LOBBY_SW` 的北向臂；只丢角件会在门厅南墙 x∈[20,25] 留洞，所以「丢角件 + 补南墙」成对做。开口 5m→10m，L 件 11→10、墙 26→27、地砖 49 不变。摆位源与 `data/layouts/` 未动。

- 2026-12-02 · UI-HUD · [主界面四项调整：快捷槽去空、右上地点/时间去掉、左上时钟与种子、血条与电芯重做](2026-12-02_main_hud_four_adjustments.md)。空快捷槽只剩 `[3]`/`[4]`；`_hud_floor_label` 与 `seed_label` 只隐藏不删（探针契约不动）；世界时钟从右上挪到左上并与血条同左缘；血条新增纯绘制结构层 `HudHealthBarTrim`（外框/25%刻度/端帽/代价态），电芯改「中性白壳 + 实心芯 + 正极头」连成一节电池，全部不加背板。

- 2026-12-02 · UI-HUD / WORLD-PLAN · [门提示改纯圆点、可搜索容器撤除、屏幕外怪物箭头隐藏、掉落物名牌撤销、门两侧双圆点、怪物照明文字停建](2026-12-02_door_prompt_dot_search_containers_offscreen_arrow.md)。门与宝箱统一只剩白点（门在两侧各一个）；`searchable_prop_3d` 组清零、搜索产出归零；箭头不建节点，取数口保留；`LABEL_DISPLAY_POLICY` 第三次回到 none；怪物头顶「亮/暗/太阳」停建但照明领域态照旧。六份设计与施工文档同步。

- 2026-12-01 · PERFORMANCE-RUNTIME / SAVE-PROFILE · [周期存档与远征帧耗独立复验](2026-12-01_stutter_optimization_acceptance.md)。原专项通过，两个写者交错时可回退已提交进度。

- 2026-12-01 · PERFORMANCE-RUNTIME / SAVE-PROFILE · [游戏卡顿优化报告](2026-12-01_stutter_optimization_report.md)。周期存档移出游戏帧、失败重试与 stale 收口已实施并通过专项；三关 Forward+ 基线仍待执行。

- 2026-11-30 · PERFORMANCE-RUNTIME / SAVE-PROFILE · [游戏卡顿诊断与同屏战斗扩容方案](2026-11-30_stutter_diagnosis_and_capacity_plan.md)。

- 2026-11-30 · PLAYER-LIGHT · [远征手电默认开启与九分钟续航](2026-11-30_expedition_flashlight.md)。远征通用开灯，基础档每格 180 秒，保留旧档电量。

- 2026-11-30 · WORLD-PLAN / SAVE-RUN · [远征00/01固定1号房进出口](2026-11-30_expedition_fixed_opening.md)。新局 A 进 B 出，已开行动按原图续局。

- 2026-11-30 · WORLD-PLAN / WORLD-ENTRY · [远征00空图复刻](2026-11-30_expedition00.md)。保留两阶段首领及奖励，关闭普通刷怪与撤离拦截。

- 2026-11-30 · ENEMY-AI / ASSET-PIPELINE · [甩线怪 Blender 首版](2026-11-30_crt_lasher_blender.md)。独立单屏近战怪及五段动作。

- 2026-11-30 · ENEMY-AI / ASSET-PIPELINE · [干扰者 Blender 首版](2026-11-30_interferer_blender.md)。三变种共用母版和动作，Blender 专项通过，未接入游戏。

- 2026-11-30 · WORLD-PLAN / ASSET-PIPELINE · [远征03馆藏陈列室展柜靠墙](CHANGELOG.md#2026-11-30--远征03馆藏陈列室展柜靠墙)。20组柜体连台面物移至墙边，全部合法门槽专项净空通过。

- 2026-11-30 · PLAYER-STATE / WORLD-PLAN · [远征门墙镜头偏转修复](2026-11-30_expedition_doorway_camera.md)。远征 01 和 03 共用房间边界逻辑。

- 2026-11-30 · ENEMY-AI · [小僵尸原地近战](2026-11-30_small_zombie_stationary_melee.md)。普通与强化小僵尸按原地挥击动画完成命中和收招。

- 2026-11-29 至 11-30 · PLAYER-STATE · [南墙自动抬镜调试开关](2026-11-29_south_wall_camera_toggle.md)。P 键「镜头雾气」页可原地切换，99F 基地默认开，远征默认关。

- 2026-11-29 · GRAPHICS-POSTFX · [场景与关卡色调配方](2026-11-29_scene_color_grading.md)。99F 基地及远征 01 接入图 1 配方，远征 03 使用工程默认。P 键调色按场景保存。

- TOOLING / WORLD-PLAN / ASSET-PIPELINE · [调试区报错修复：场景 UID 与项目配置](2026-11-27_debug_area_uid_and_project_config_repair.md)。修复4组重复场景UID，恢复完整项目配置；Godot编辑器诊断、场景UID、远征墙高与关卡解耦检查通过，文档既有11条断链和技能镜像空白未处理。

- ASSET-PIPELINE / WORLD-PLAN · [远征01低墙与黑色幕墙](2026-11-26_expedition_wall_height_contract.md)。12 间非 Boss 房外围墙改为 2.8m，保留工业风与特殊高墙；桌面 Forward+ 专项及截图见记录。

- NARRATIVE-TRIGGER / BASE-NPC / WORLD-ENTRY · [主线3.1 99F灯光双分支](2026-11-24_main_story_031_light_branches.md)。主动开灯与摸黑深入两路均由绿苔主动会合并汇入同一主线；同步真实墙灯启动、演出手电、分支cue过滤和验收遗留。
- WORLD-SECRET · [支线回退隐藏门与常开入口](2026-11-23_secret_branch_return_doors.md)。主线入口改无板常开门，首间新增回退门，末端返程门按真实地砖墙位选点。
- PERFORMANCE-RUNTIME / WORLD-ENTRY · [刷怪盒合批与表现资源预加载](2026-11-25_performance_phase2_phase3.md)。三关 Forward+ 基线及联合复测；普通盒批内复用、已确认的旧胖子资源冷载补齐；帧预算和退出清理分开判定，整体未放行。
- PERFORMANCE-RUNTIME · [性能阶段 0：基线前置与工具自检](2026-11-25_performance_baseline_preflight.md)。记录开工时的环境阻塞与验收工具修正；后续实测见上条。

- PERF · [性能优化重做计划：合批与预加载](2026-11-24_performance_optimization_replan.md)。冻结阶段 0—6 的施工顺序、批次分类、预加载分层、验收门槛和停止条件；本事务未改生产代码、未新增性能采样。

- PERF · [近期间歇性卡顿调查结论](../13_技术施工_性能优化与热管理.md)。进房调用链分段与候选贡献项，未改生产代码。
- ASSET-PIPELINE / WORLD-PLAN · [远征01棋盘地砖补缝](2026-11-22_exp01_floor_flush.md)。C01/C02 底板覆盖 5m 网格，正式房间引用及场景账本已同步。

- WORLD-PLAN · [远征01复用房间黑幕](2026-11-22_expedition01_room_curtain.md)。共享竖直幕墙、真实门洞与深井包络，覆盖正式十三房。

- PLAYER-STATE / UI-HUD / WORLD-ENTRY · [游戏指针与战斗准星交接](2026-11-22_cursor_crosshair_handoff.md)。功能界面使用游戏箭头、玩法使用现有准星，专项与真实窗口验收见记录。

- VFX-POOL · [赛博空间三色预设与交界](2026-11-21_cyber_space.md)。独立 Shader、三色 Prefab 与同模型混用验收。

- VFX-POOL / PLAYER-STATE · [赛博虚空可选物理开口](2026-11-25_cyber_void_collision.md)。现有碰撞基线、局部裁切、玩家实际下落与恢复验收。

- VFX-POOL / PLAYER-STATE / RUN-SETTLE · [赛博虚空坠亡设计](2026-11-26_cyber_void_fatal_design.md)。记录致死判定、固定机位及原结算交接的目标。

- VFX-POOL · [赛博虚空场景组件覆盖](2026-11-21_cyber_void_component_scope.md)。同一范围覆盖栏杆等场景组件。

- VFX-POOL · [赛博虚空墙面连贯性修复](2026-11-21_cyber_void_wall.md)。限制断面范围，通过同机位墙板对照验收。

- VFX-POOL · [赛博虚空正式登记与景深改版](2026-11-21_cyber_void.md)。缩小方块，加入体素缺口、常驻漂移和多景深星屑。

- VFX-POOL · [虚空体素断面与动态绕拍](2026-11-21_scene_void_erosion_depth.md)。加深洞口层次与冷暖光，录制方块沉落和镜头视差。

- VFX-POOL · [场景虚空侵蚀](2026-11-21_scene_void_erosion.md)。独立 Shader、编辑组件和墙地预览。

- FATE-RULES / UI-HUD · [正式远征购卡上半区接管与验收](2026-11-20_expedition_purchase_layout.md)。保留主树布局，新增可复跑的真实窗口几何与交易验证。
- WORLD-INTERACTIVE-CLUTTER / WORLD-PLAN · [远征 01／99 安全屋固定五件移除](2026-11-20_exp01_99_safe_room_clutter.md)。两入口复用固定陈设能力开关，场景布局不改。
- WORLD-ENTRY / VFX-POOL · [99F 返航火球修复](2026-11-20_return_vfx_cleanup.md)。记录开圈时的破门特效复现、回收时序及回归结果。

- ENEMY-AI / NARRATIVE-TRIGGER / VFX-POOL：[僵尸表现、炸弹果与剧情停战](2026-11-20_enemy_narrative_hold.md)。胖子移除外挂红点，小僵尸抬头，绿滩受光；炸弹果速度与步频翻倍，强化生命 ×4。验证结果与边界见开发记录。

- [武装平台枪架屈伸与掌拍冲击](2026-11-20_platform_sentinel_live_motion.md)。修复逐帧播放覆盖待机姿态，实测外排屈伸、紧凑掌拍和触地震动。
- [武装平台错峰待机与分区掌拍](2026-11-20_platform_sentinel_quadrants.md)。分区锁定攻击、全台索敌和低位臂段受击。
- [武装平台独立武装与回程装配](2026-11-20_platform_sentinel_units.md)。完整桥段、机械搜索、落掌夺权、角色高度弹道和独立装配。

- [命运卡正式入口改按稀有度固定售价](2026-11-20_fate_card_fixed_price.md)。五档 30/60/110/180/270 同稀有度同价；下线参考收益定价、种子浮动、星币七封顶与余额保底降价；展示=实扣。

- [远征01/99地面屏恢复原图](2026-11-20_shared_boss_floor_original.md)：保留原图样和 UV，只做短撕裂与换色。

- [远征01/99武装平台地面屏轮换](2026-11-20_shared_boss_floor_display.md)：按独立时钟先撕裂再换图，真实告警和断地时停播。

- [远征01/99共用后壁大屏](2026-11-20_shared_boss_displays.md)：原三块屏加入分时轮换和短暂干扰，固定击破镜头与普通玩法镜头的对照见独立记录。

- [远征01/99共享 Boss 表演优化](2026-11-19_shared_boss_stage_direction.md)：固定镜头、机械升台、外圈坍塌、中央开箱及两套结算的验收记录。

- BOSS-STAGES / WORLD-PLAN / NARRATIVE-TRIGGER：[远征01武装平台二阶段返修](2026-11-19_platform_sentinel_refit.md)。显示器北侧定点退场、后墙及巨屏后移、二阶段撤栏、四臂实体受击。

- [胖子僵尸2.1恢复v006](2026-11-19_fat_zombie21_v006_rollback.md)。恢复上次步态协调前的动作、模型导出和播放逻辑。

- [远征01顶棚遮挡与08房刷怪区域](2026-11-19_exp01_ceiling_room08.md)。02/03/09房的遮挡盒分别与天花承板对齐，04/05/06/10核对现有墙体和顶棚；08房25只移至两段可达主路。

- [远征01武装平台战斗修订](2026-11-19_platform_sentinel_combat_tuning.md)。掌击反打、枪线与短停、断地和中央停机，记录玩法与验收。
- [远征01武装平台首领接入](2026-11-19_platform_sentinel_integration.md)。首次接管、二阶段战斗、重刷、断地与主线钥匙，初次接入专项 35 项通过。

- [远征01武装平台首领独立登记](2026-11-19_platform_sentinel_independent.md)。掌拍、每边四座枪架、双母版及独立专账。

- [Boss02-B v024 三节枪臂、砸台与四路断件](2026-11-19_boss02b_v024_mechanical_refinement.md)。枪体留在台外，增加两类扭头和制动剪辑，24 个下坠区块各有四组下部断件。

- [Boss02-B v023 骨骼、战斗动作与台面坍塌](2026-11-19_boss02b_platform_motion.md)。放大两类机械臂，制作 10 段动画及三阶段屏幕，外 16 内 8 的坍塌由区块骨骼持有。

- [Boss02-B 机械臂显示屏平台](2026-11-19_boss02b_mechanical_platform.md)。25×25 米平台、9 个 Blender 组件源、125 个实例、65 样本机构扫掠。场景账本已登记，待运行导入。

- [装备双窗与全息界面返修](2026-11-19_ui_layout_followup.md)：补齐装备参考图布局；修复连续开关/翻页后界面漂移；完成双分辨率实拍及玩法交互回归。

- [界面排版与模态收放](2026-11-18_ui_layout_revision.md)：K页/购卡根连线、主副手只读预览滑动、装备页排版、四角HUD模态收放；Godot无头解析exit0，专项真实渲染待执行。

- [七种子弹附魔与 21 种双附魔的命中反馈](2026-11-18_enchant_hit_feedback.md) · WEAPON-COMBAT / FATE-RULES / VFX-POOL。记录轮廓、双属性共存、池化与双分辨率打靶。

- [击败Boss后钥匙返航段落连续录制与安全信标落点修复](2026-11-18_boss_key_return_recording.md)：按业主指正录的是**稀土钥匙返航段落**（击败首领→首领箱→领钥匙→方式B返航通讯→安全信标落地→主动8秒同步），不是3.3。capture 新增 `032K` 章节码复用正式链；同时修掉真实缺陷：首领箱落在入口高台时，`resolve_narrative_floor_positions` 对玩家开箱点整批拒绝，信标永久重试，现改为依次退回首领战场锚点/房间中心。Forward+ 30 checks／`failures=[]`，1280×720、30FPS、714帧、23.8秒 H.264 视频与9组关键帧已落工程外录制目录。

- [远征01 3.2怒吼震屏与台词同帧](2026-11-18_boss032_shake_sync.md)：业主指出震屏迟了。`camera.shake` 由 68.283 移到 65.684，与「啊啊啊啊！」`ui.subtitle` 同一时刻起震，数组顺序保证字幕先派发；参数 0.65s／0.12 与怒吼特写 63.683、激活 68.936、`duration` 69.183 均不变。Forward+ 70 checks／`failures=[]`，新增 `t=65.75` 采样帧确认震屏与出字同帧。

- [远征01 3.2末句后还镜回角色视角并停1.5秒](2026-11-18_boss032_camera_return_pause.md)：按业主指令把原 57.497 的 `central_screen_pressure` 中央屏镜头删掉，改为 56.68 `camera.restore`（1秒）还回角色视角，还镜完成后再停 1.5 秒，59.18 主角才说「你一句我也没听懂…」；后续 cue 整体后移 1.683 秒，`duration` 67.5→69.183、激活 67.253→68.936。`camera.shot` 由 9 组降为 8 组，台词/激活/方式A 均未改。

- [远征01 Boss房去掉所有随从，只留Boss本体](2026-11-18_expedition01_boss_room_wave_trim.md)：按业主两次指令，先删原第二波（`box_room_spread`＋`box_corner_ambush`）与第三波（`box_wall_arc`），再删首波盒子 `box_boss_arena` 的 `spawn_overrides` 里 SM／SR／召唤者三条 ⇒ 进房只有 1 只显示器 Boss，`spawn_placements` 4→1、`encounter.stages` 3→1、`spawn_overrides` 4→1。`boss_reinforcement_plan`（激活后双侧增援）与共享盒定义保持不变。设计源与运行时投影逐字节同步、manifest 重算，`verify_expedition_monitor_boss_flow` 断言改为「Boss 阵亡后场上无 Boss 以外活物 + Boss 阵亡即清房」。未跑 Godot；实到数量、清房延迟与开门时机未验，整关 partial 不提升。

- [塔楼左侧引导卡撤除、只留基地金币并挪到电芯下方](2026-11-18_tower_guide_card_removal.md)：`TowerCurrentInfoHUD` 四行（楼层/目标/按键/金币）整块撤除，只留 `TowerBaseCurrencyHUD` 单行基地金币，挂 `PlayerStatusBlock/PlayerStatColumn`，由容器排在电芯正下方；`Dungeon3D` 仅命名并暴露 `stat_vbox`，不改锚框。`_journey_objective()` 保留为规则真源但不再渲染，`_expedition_objective()` 删除；楼层读数仍由右上 `_hud_floor_label` 承担。headless 结构探针全真（撤除/存在/在电芯下方/无 ProgressBar），解耦与资产命名 exit0，文档新增断链 0；完整真渲染用例与手动目视未执行，partial 不提升。

- [2026-11-18叙事A/B、安全信标与局内商人教学文档收口](2026-11-18_narrative_ab_safe_extraction.md)：仅更新授权设计/施工/索引/开发记录文档；新增 `nar_tutorial_run_vending_01`、`nar_main_032_key_return_call`，3.2九镜/`room-frame`与安全信标主动返航规则。旧8秒自动返航、旧17份/旧A+B事实已按当前代码核对更新；vending最终通过与安全完整链最终结果未执行/待回填，旧前19项文档债单列，不提升整体状态。

- [仅远征01默认镜头逐步拉远（累计13次/2.60m）](2026-11-17_expedition01_camera_distance.md)：11-17按旧默认单引号五次+1.00m，11-18业主再追加8次+1.60m，局部约(0,12.514413,6.214302)，其它关不变；设计与场景账本H2/v0.1.96/单一专表摘要同步。真实Owner矩阵及门禁结果见记录，整关partial不提升。

- [剧情方式A/B定义与旧主线混用核查](2026-11-17_narrative_presentation_ab_audit.md)：A现场演绎、B双侧立绘，底栏共用不等于B；原主线14份中11份共39条文字cue直接请求立绘。只更新设计/技术说明与核查记录，不改代码、JSON、资产、存档，不决定回退范围；真实渲染未验，整体partial不提升。

- [08房封闭设备区与中央贩卖机](2026-11-17_room08_equipment_enclosures.md)：15段装甲墙＋48设施，216实例；取代旧通透规则，216版验收待主线程填。

- [远征01 07/08 号房房间布局修正（空路封闭 + 中间直穿）](2026-11-17_room07_08_layout_fix.md)：只动两个房间实例的结构件，房型源/GLB/Prefab/AssetID/刷怪/门策略未改。07 南墙 22.8m 全空 + 北墙缺 5m ⇒ 补 5 段实墙 + 1 幢门墙，实墙 9→14、实例 37→46，可走 583/625 m²、连通域 1、四面无漏出。08 的「中间过不来」根因是 2026-11-16 那两扇房内 PassagePortal 在父墙删除后成孤儿、落在房间中心把中部切断；同轮地砖 42→72 满铺、四面 32 段实墙、C/D 空通路封实、删 9 块 y=+0.08 叠层中庭砖，实墙 30→32、门墙 3→2、实例 121→153，可走 1653/1800 m²（含贩卖机实体）、连通域 1（改前 2 块）、**中心到四门 1.08/1.05/1.05/1.04 = 中部直穿**。战斗几何专项 exit0 failures=0（门洞判据改按真实主路门墙并按门扇排除）；解耦与命名门禁 exit0。未收口：房型源仍 l_turn、足迹口径 42 vs 72 未统一、局内贩卖机已挪到东墙中段并确认带实体阻挡（背面离墙 0.26m、正面 0.6–3.0m 可站、两门可达）、真实渲染未验；room08 站位容量专项已跑通（224/224），整关仍 partial 不提升。

- [胖子僵尸2.1 v007滑步修复与登记收口](2026-11-17_fat_zombie21_gait_fix.md)：新源与正式GLB匹配handoff，真实60fps帧段纠正旧时长，distance phase＋世界支撑锚（程序pose=true）；既有运行专项282/282与Forward+视频证据分列，整关/全资产仍待验收。敌人r19/r57仅10个业务实变格＋日志v0.1.57七格，公式/DV不变；v006归档SHA正确，终检已不在工程；安全工具虽报路径阻断，未绕过，执行归属待核对。限定门禁及风险见记录。

- [倒计时房全量复核与三号房末批加量](2026-11-17_countdown_rooms_review.md)：五房同一套40秒窗口逐房跑通；room_03末模板8→12、cap8→12（=最大模板），批次变5/7/9/12/12、循环29→33；04/06/09/10的cap节流余量按11-16冻结保留。room_09六结果用例54红→0（按新契约重写），旧档Boss用例补预刷复位。完整套件532项0失败、预期故障1非预期0、退出码0；真实渲染未验，partial不提升。

- [三号房倒计时收尾补判](2026-11-17_room03_encounter_settle.md)：业主「打完倒计时怪不出箱、门打不开」；完成回调去掉`_room_encounter_active`易失门禁，清房判定改按真实节点＋休眠快照＋在途预约重算并写回存活账，口径与Host一致。专项同步40秒/冻结1秒并新增幽灵计数回归：三号房段122项0失败、反向对照6红；完整套件662项54失败全为room_09既有红项（本轮新增0、消除6）。不自动推门、真实渲染与实机未验，整体partial不提升。

- [枪身横线、护枪K引导与豌豆容量校正](2026-11-17_weapon_link_aftercare.md)：原枪横接首巢、首次星卡刻印且主动退出收拢后护枪/K引导；豌豆4/6/8与安全旧兼容，账本补3项portrait。恢复后最终logic教程330/UI474/pistol6097；双分辨率真渲染教程600/598、UI各488，旧三项回归passed，均0error；34图、249帧/35.909秒过程回放。限定门禁added=0，旧债保留，整体partial不提升。

- [胖子僵尸03正式入口替换为2.1](2026-11-17_fat_zombie21_replacement.md)：旧ID映射到新视觉，普通/强化胖子正式入口已替换；本轮仅将砸地火焰/烟尘替换为资产库贴图并压到256×256 RGBA，保留波纹公式与Enemy3D伤害所有权；玩法/碰撞/伤害/存档和三种借皮怪不变。账本r19/r57及源索引/无损基线同步；定点headless加载命令退出0但全场景运行日志保留既有NarrativeDirector缺失剧本错误，真实Forward+渲染待确认，状态为replaced_pending_acceptance，不标accepted。

- [小僵尸v007抬头与双红眼](2026-11-17_small_zombie_v007_eyes_head.md)：模型v006/动作v007，六段Neck/Head抬头、正式包装新瞳位；普通红眼54姿态跟骨、三类普通/强化39样本、120Hz与真三视图/死亡专项通过。账本41格/v0.1.55；既有门禁红项与动作限制保留，整体partial不提升。

- [命运卡首次教程、双侧立绘与卡牌可读性](2026-11-16_fate_tutorial_galgame.md)：首掉/首开绿苔holo教程、同源双侧立绘整段留场、44条作用摘要与星/月/日图标；本次专项passed。账本PermissionError待解除占用，救援与时间轴回归通过；不代签人工全主线及设备。

- [炸弹果移速与步频提高30%](2026-11-16_exploder_speed30.md)：两入口分别1.3倍，实际位移与动画相位同增30%不叠69%；351项通过，蓄爆0.9与原美术/碰撞/伤害不变。

- [炸弹果四足机甲两段动画与正式导入](2026-11-16_exploder_mech_animation_import.md)：v002/14骨/546三角，快频move0.5s及原地蓄爆explode0.9s/60fps；世界高0.6279m，玩法碰撞不变；正式152项、真实炸弹/碎片/落地及Forward+86帧通过，active。旧账本文档门禁红项与未验全关/设备明确保留。

- [警察僵尸2.5正式替换与256贴图](2026-11-16_police_zombie25_import.md)：沿用ranged_caster与原AssetID，v004/65骨/4动作/融合枪；正式12态、Forward+258图/12类、移动连续、攻击站定恢复与双瞳目标契约通过；账本34格及v0.1.49/50已同步，全库红眼超时与旧门禁债保留，不代签全关/设备。

- [远征01战斗手感、room08沿路域与出场净空](2026-11-16_expedition01_combat_feel.md)：29普通盒＋Boss4；预爆额外发光0.35*p²；safe_fan运动版10/10逻辑/Forward+70图与395项旧集成分列，最新初始化超时124/Forward+0xCFFFFFFF未形成最后完整通过，整关partial不提升。

- [枪械全息卡巢与弹体附魔表现](2026-11-16_weapon_hologram_ui.md)：共享K/购卡板，星星确认后成功才飞卡；7贴图粒子24/N、10项账本；新专项运行结果见记录，整体partial。

- [小僵尸v006正式接入与256贴图](2026-11-16_small_zombie_v006_integration.md)：16骨/800三角/双母版packed256；14态、CPU skin与真实OpenGL专项最终通过，两负测预期失败；敌人账本41格/v0.1.47已同步，既有红项及动作幅度/待机离地限制保留，整体partial不提升。

- [石甲巨人骨架修正与重型走路增量](2026-11-16_stone_giant01_rig_walk.md)：ENM-MELEE-STONE-GIANT01，双母版与 walking 已制作，2m绑定基准；正式规则最小Godot raw复验通过，玩法/刷怪/碰撞未接，其他动作未做，非 active，最终补记由主agent。

- [胖子僵尸2.1 v006攻击动作与正式运行包装](2026-11-16_fat_zombie21_rig_and_locomotion.md#0a-v006攻击动作候选正式包装已落地仍待运行验收)：沿用v006抬身下扑，攻击视觉F78触发贴图烟尘与明显外扩波纹；稳定GLB/包装路径无版本号，Enemy3D仍拥有伤害；候选待Godot真实播放与视觉验收，保留F78 vs旧设计F36时序风险，旧胖子僵尸03不替换。

- [远征01九组件v029导入与账本文档同步](2026-11-14_expedition01_nine_component_import.md)：四独立行及3D分页升v029、五旧ID组件仅房型总行备注；不扩登记、不改ID，主文件hash与优化源可追溯。九件主代理OpenGL加载专项通过，177份房间TSCN哈希一致；工位v031只候选未导入，既有门禁红项与整关partial保留。

- [读取页灯色逐关化（01 灰蓝 / 02 淡黄 / 03 玫红）](2026-11-13_loading_lamp_level_colors.md)：业主「loading 的这个灯的颜色，根据不同的关卡使用不同的颜色」。灯是 `blend_add` 纯色片，`light_color` 是**加色量**，故先定单灯成品色再反解 `light_color = 成品 − INK`：01 `(0.400,0.443,0.502)` / 02 `(0.738,0.670,0.345)` / 03 `(0.749,0.306,0.392)`，基地往返与 99 沿用金 `(0.435,0.349,0.031)`。取色走静态纯函数 `light_color_for_level()`，实例侧先判基地场景再按 `_level_id` 取色（避免 `_destination_level_id()` 把空 id 收敛成 01 而给「回基地」染上 01 的灰蓝）。无头 `PROBE_OK`、反向对照 `PROBE_FAILED 2` 精准红、真渲染四张截图逐张目视通过；真实关卡进出流程未重跑。

- [远征卡顿11月13日续作与未完成验收](2026-11-12_expedition_event_optimization.md)：吼叫/遮挡轮廓加载页原样实绘、空间查询与恢复/精英事务优化；最后完整三关01/03/02为exit7/7/0，01入房低于50ms但首门仍卡、03 n05约107ms，02受测路线通过。随后入房去重和Concave CPU缓存尚缺合并实机复验，塔楼超时及版本差异待核验；最后执行被拒后停止，整体partial不提升。

- [倒计时七段数码字形与上移](2026-11-11_expedition01_flow.md#6-ui-hud-独立事务倒计时七段数码风格2026-11-12)：橙黄切角数码字形、中心高度0.20，计时/刷怪不变；六状态真实控件渲染通过，完整关卡人工体验未验。

- [远征与地牢事件帧优化](2026-11-12_expedition_event_optimization.md)。22时接手补齐三关同种子实测与宝箱/命中/空投回归，三关首箱管线增量0；刷怪配置剔除私有候选后再深拷贝，局部成本下降但整关无可归因帧收益，性能均未放行。01两房容量拒绝由改前副本复现，整体partial不提升。

- [99F远征全息入场仪式最终收口](2026-11-11_expedition_entry_hologram_ceremonies.md)：A3.15秒/B3.60秒，真实avatar可见几何统一世界Y、原材质/表情与精确相机/景深归还，pending/active取消及同request重试。Forward+六截图与正式host/test_mode=false正向/来源拒绝/真实续档不播已验，“已准备出发请求→真实读取页→正式Level01”双seed E2E亦通过（20261111_222806）；113项旧叙事回归含预期ERROR。人工在99F菜单点击出发与移动端未跑，整体partial不提升；账本6格定点同步，旧红项保留。

- [远征01与02事件帧实测](2026-11-11_expedition_event_performance.md)。覆盖开门、进房、命中、首箱与存档。已优化预热和同步重复计算，保留光影，长帧尚未通过放行目标。

- [宝箱聚光灯出现动画收口](2026-11-11_chest_spotlight_appear.md)：冻结主线程实现口径为0.42秒 SINE EASE_OUT，水平缩放0.04到1，并同步淡入光柱、地面光斑、真实聚光灯与补光；关闭中断开启并从当前进度收灯，已开箱读档不闪亮。只同步普通/advanced两条既有道具账本备注与域日志；不改src或tests，运行时实现与专项验收留给主线程。文档检查本次新增断链0条，仓库既有断链保留。

- [远征01十三房节奏、奖励与框架登记](2026-11-11_expedition01_flow.md)：批准方案沿既有FeatureID接入；服务/接线已实现待验收，真实整关联调pending。奖励与集成专项、Python数据、安全刷点/容量检查已登记；记录§4留主线程补运行结果位置；文档总门禁仅11条旧断链、新增0，Feature追溯/专项登记/解耦静态检查通过，不代签整关。首通提示按主线钥匙未取得判断、失败重试仍提示；Boss8秒返航不改，视听未验。不提交推送。

- [远征01隐藏房间外围封闭与空门洞修订](2026-11-10_secret_branch_wall_closure.md)：`SecretBranch3D` 已在 `ensure_shell_built` 后递归收口正式房壳，按真实地砖边界封外围、保留真实门槽，并移除碰撞净空内 `safe_box_proxy` 半隔断/陈设；新增 A31/A32 与 `probe_secret_branch_wall_gaps`。默认 12 样本、full-flow 无头验收通过，撤离房不开普通门，其余房间覆盖东单/西单/双门；最终版 `final_full_level.log` 输出 `SECRET_BRANCH_WALL_GAPS_OK rooms=7`，exit 0，1900 条 UID 警告，0 `SCRIPT ERROR`/`ERROR`。负向删除撤离房补墙故障，按预期只使 A31 变红、A32 正常；文档门禁 exit 1 的 11 条断链均为既有问题，本事务新增链接 0 条断链。外围与门净空无头验收通过，表现待真机；A12/A13 未实现，不宣称 WORLD-SECRET 完结。

- [对话文字统一底栏 + 头顶说话示意框](2026-11-10_dialogue_bottom_bar.md)：业主「头顶对话框太挡角色了……只做成说话示意的样子，有点点点的动画。真实文字统一到下方系统对话的地方」，追加「开灯这类自言自语要保留」。**对话**改为：头顶固定 0.86×0.46 m 小框 + 三点跳动（无文字），文字进底栏并带说话人署名；**自言自语**（开灯等 bark）不变，仍走原文字气泡。底栏宽度改为视口 70%、贴底 24 px，**字号一个不改**；快进沿用底栏既有两段语义。根因是 `actor.say` 一律写头顶气泡，20 字台词在 1.215 m 高的绿苔头上排两行 ⇒ 气泡 4.7 m 宽压住角色。验收：气泡 98（含 17 条示意断言）、底栏 34（含布局与对话句）、空格 44、鼠标 51、恢复 79、旧时间轴 113、基地救援、基地NPC主流程/节拍全部 exit 0；UI 账本新增 `UI-SCREEN-DIALOGUE-BAR`（主表 26、日志 v0.2.7），登记前做排除性核对防漂移。未做真机两人同框观感确认；UID/ObjectDB 告警与全局旧红项保留。

- [散射喷壶：弹匣 2 轮、装填按弹丸数扣备弹](2026-11-10_shotgun_two_shell_mag.md)：业主「弹夹改成 2 发，一次打出去几发子弹，一次装弹就消耗几发备弹」。`magazine_size 6 → 2`、`bullet_count` 保持 5（弹匣单位 = 一轮扣扳机）；新增 `get_reserve_cost_per_round() = max(1, 运行时 projectile_count)` ⇒ 满匣 `2 × 5 = 10` 发，读运行时值以便命运加弹丸时同步涨价；交易从「缺多少要多少」改为**按整轮下单**（余量 7 ⇒ 扣 5 填 1 轮余 2、余量 4 ⇒ 拒绝且不扣），精英侧余量查询从布尔回 `1` 改为回真实发数（否则散弹枪永不换弹）。单发枪族成本恒 1、行为逐位不变。弹药经济：单匣周期 `8.0 → 4.67 s`、每周期吃弹 `6 → 10` 发（100 发箱 133 s → 47 s）。新增 `verify_shotgun_shell_ammo_flow`（core），反向对照三组。未验真机手感、未做真实渲染。

- [敌方子弹回退 3D 弹体，公告板保留并缩到 70%](2026-11-10_enemy_bullet_presentation_rollback.md)：业主澄清 11-09 只要求「判定体积=放大后模型体积」，未要求公告板 ⇒ 默认回 3D 弹体；公告板实现一行不删，由 `ENEMY_BULLET_BILLBOARD=false` 与单发 `projectile_config["billboard"]` 切换；图标核心由「= 判定球直径」改为 ×0.70（语义降级为「所见小于所中」，判定球不动）。新增三条缺省哨兵（缺省必须 3D / 弹体可见 / 图标不可见），`verify_crosshair_billboard` 31→37 samples 通过，真机对照 `outputs/bullet_presentation_20261110/compare_3d_vs_billboard70.png`。遗留：公告板「看着大」主因是外晕 1.67 倍核心与不足 1px 的描边，不是尺寸倍率。

- [南墙收镜与鼠标前瞻交接稳定性修复](2026-11-10_camera_wall_stability.md)：退出20cm滞回、恢复期保持南向约束；轻量Owner37项/Forward+窗口鼠标50项与热键通过；完整关卡原位人工手感未验，整体partial。

- [远征关卡牌居中红锁、后排放大与主线资产补记](2026-11-10_centered_expedition_locks.md)：红锁居中1.30倍，后排两牌0.78→0.95且前排1.00不变；锁定文字让位、解锁恢复。稀土key/台座完整登记，补UI/台座内嵌表现和高级箱复用说明；三项隔离导航/Forward+双状态/真实输入回归exit0，资产门禁新增问题0，旧红项保留。

- [死亡归航的绿苔台词支持点击/空格快速过](2026-11-10_rescue_dialogue_advance.md)：业主「死亡回到基地后，绿苔的对话也要能点击快速过」。这段台词由 `Base99Rescue3D` 协程铺开、不走时间轴，改前导演无载体 ⇒ 左键不推进还漏给开火、Space 被 `_active.is_empty()` 挡掉。接法：救援节点入 `rescue_cutscene_3d` 组并公开 `can_advance_rescue_line()/advance_rescue_line()`；`NpcCharacter3D` 加 `is_scripted_line_progressable()/advance_scripted_line()` 窄接口；导演按组发现并让 Space/左键共用同一入口、同帧去重。语义仍是先全显再收句，不跳句、不跳过整段、不提前起身。`verify_base99_rescue` 新增 R17（真实鼠标与键盘事件、点击须被底栏认领、推进只前进一句、姿态与输入锁不变、结束态反向对照）；正向 `BASE99_RESCUE_OK` exit 0 且零错误，反向对照 exit 1 精准红 4 条，对照开关已删除。

- [四孔钥匙嵌件与对白两段推进](2026-11-10_key_inset_and_dialogue_advance.md)：业主两条改造。①撤掉独立立式台座，改做 `PRP-BASE99-MAIN-STORY-KEY-INSERT` 四孔斜插嵌件，嵌在主门下方低柜台面 (5,1.38,-3.77)，2.28×0.58×0.24 m、孔距0.46 m、孔轴20°、`SocketGlow_0..3` 四槽灯，原台柜 GLB/TSCN/碰撞零改动；②空格与鼠标左键两段推进（第一下全显、第二下下一句），实体屏障/事务/Boss真实6.4秒激活不可跳过、不改JSON时长。表演专项52项、3.3原生Forward+ 27项、空格44/鼠标51/恢复79/底栏21/气泡81/旧时间轴113均exit 0；账本新增1行（主表1024、3D-设施65、日志v0.1.84/85），其他资产与分页摘要逐项断言不变。未做纯新档人工全关贯通；旧Boss三红、文档14断链、资产全局漂移与UID/ObjectDB告警保留。

- [主线3.1—3.3制作与最终证据汇总](2026-11-10_main_story_031_033.md)：03→绿苔四钥匙说明→数据库Boss坡道步行/对白/真实激活→高级箱永久稀土key→8秒自动撤离→基地实体交接安装→1/4及公馆解锁。progress/navigation、boss_gate 20、narrative基地328/Boss320、performance43、integration98、031视觉34/032视觉43、沿用033最新polished27及timeline复跑113均exit0；capture已支持031/032/033。章节真渲染fixture与headless业务集成不等于纯新档人工全关贯通；expected注入与非预期错误分列。旧Boss综合三红、文档14断链、资产漂移与UID/ObjectDB告警未闭环，不署整体全通过；后三Boss与主塔最终战未实现。

- [宝箱出现反馈·自带地面光·头顶提示让位](2026-11-09_chest_appear_fx_light_prompt.md)：业主三条（宝箱出来不突兀 / 头顶 E 提示与靠近白字重复 / 暗处看不见箱子）。出现特效复用 FX01-35 **IN**（不是 OUT —— 环向内收拢读作被吸走）、暖金尺寸 2.0；触发点从装配期改到 `Dungeon3D._on_room_entered()`（装配期会在加载页预热时白播且旗标补不回）；提示牌聚焦让位；`OmniLight3D` 挂视觉根、不投影、平涂箱灯色跟身板。新增 `verify_chest_appear_fx_prompt`（8 组反向对照，其中"房间不过滤已开箱"由箱子守卫兜住故另加箱子侧用例）。

- [远征03通道房清房宝箱修复](2026-11-09_expedition03_corridor_clear_drop_chest.md)：业主报通道房里仍刷宝箱。根因不是作者标记，而是 `_ensure_room_clear_drop()` 只按房型排除、把 `authored_layout_peaceful` 的无怪房（走廊空 `room_type` / `MERCHANT` / `UPGRADE`）当成内容房，`chest_chance=1.0` 下每间白送一只。判据改按和平区标志早退；新增 `verify_expedition03_clear_drop_rooms`（31 检查，反向对照 18 条精准变红）。

- [怪物攻击姿态站住：进前摇即刹停，打完再走](2026-11-09_enemy_attack_stance_hold.md)：业主报「一边攻击一边移动」。删掉复刻怪 35% 前摇踱步与老怪 18 m/s² 慢刹，统一 `ATTACK_STANCE_BRAKE_MPS2 = 55`；连发未清空不退出收招；外力不被吞。新增 `verify_enemy_attack_stance`（35 检查），反向重跑 11 条精准变红。

- [收租人最终战败事务与警告收口](2026-11-08_arms_taker_defeat_transaction_closeout.md)：正式远征03自然回调覆盖四类战败事务，真实渲染472项、漫游1929项通过，三类目标警告清零；局部fixture与整体partial边界分列。

- [远征03工坊布局返修与交互恢复](2026-11-06_expedition03_workshop_layouts.md)：按正式房型完成C环形、D田字、B通道和双围挡；保留原陈设，命令行与离屏验证。

- [公共色盘无Mipmap修复](2026-11-06_shared_palette_no_mipmap.md)：恢复无损、无Mipmap；实际像素一致、118 GLB/915材质与4项反向测试通过，历史全量红项单列。

- [远征03穿越房四边封闭](2026-11-06_expedition03_passage_perimeter.md)：只按真实门口留接入段，贴墙陈列装修与柜背封堵，区分田字房动线。

- [远征02 开门免钥匙 + 钥匙经济退役](2026-11-06_expedition02_no_key_doors.md)：与远征01 同一套能力段（`door_policy` + `economy`），零代码改动；生成器同步两段，否则重跑即静默回退。真场景探针扫 35 条边并验清房/开门/不掉钥匙。**刻意不加宝箱**：本关无金币来源，宝箱保底会变 0 元白送卡（设计页 L02-14）。

- [远征01 开门不弹命运卡 + 钥匙经济退役 + 清房/Boss 宝箱](2026-11-06_expedition01_no_key_chest_drops.md)：全门免钥匙、不弹卡（只留清房），命运卡改由宝箱购买界面发放；清房钥匙换成 45% 掉宝箱、否则一件补给，Boss 保底一只。宝箱与远征03 同口径，掷骰按 `(seed, room)` 稳定哈希，运行期宝箱写进房间账可重建。三段能力段（`door_policy`/`economy`/`clear_drops`），解耦 0 违规；专项新增两条此前漏检门边与逐房掉落比对，既有红项单列。

- [远征03警戒房门前灯柜清理](2026-11-06_expedition03_cabinet_doors.md)：移除南北门前成排灯柜，四种正式布局及跨种子通行验收。

- [远征03房间重排与特殊房验收（2026-11-06）](2026-11-06_expedition03_room_relayout.md)：宝库复用安全房装修、小店补齐陈设，穿越房沿用公馆家具组合并限制通行宽度；门口、导航与跨种子专项通过。

- [贴下墙鼠标前视冲突修复](2026-11-06_camera_lower_wall_mouse_look.md)：屏蔽向墙分量，保留其他方向及原贴墙抬镜/收镜，补持续下拉与离墙恢复回归。

- [精英02收租人状态接线r2与专项验收](2026-11-04_arms_taker_state_binding.md)：独立行动时钟、原地步态与朝向修正，802逻辑检查及590真实渲染帧通过。

- [远征03 安全屋出生点归中与中央五件撤除](2026-11-03_expedition03_safe_room_center.md)：出生点落房心（`expedition_03` 加入 ID 名单）；中央五件经新能力段 `furnishing.fixed_lobby_clutter_enabled=false` 整批不摆。改前 4 红 / 改后全绿，随机撒点 713 件与作者件 24 件均未误伤，`layout_id` 逐字不变。**同时记下一处文档与实现的漂移：11-02 记录声称已加该键，全仓与全历史均无此键 —— 记录写了、实现没落地。**

- [默认灯态回归修复](2026-11-03_default_lights_regression.md)：修正退出红字补丁引入的默认开灯回归，灯态只有明确字段才回灌；主线关灯控制保持。

- [远征贩卖机共用99F页面与真实交互验证](2026-11-03_expedition_interaction_ui.md)：复用双侧页面、真实商品图标与购买反馈；原生点击、焦点确认、720p/1080p及相关模态关闭。

- [场景退出存档红字修复](2026-11-03_checkpoint_teardown.md)：退出前采集完整快照，房间离树/流送保留陈设账；退出保存与相关回归证据分列。

- 2026-12-03 · SPECIAL-ITEMS · [特殊技能槽、基地装配与行动额度](2026-12-03_special_skill_loadout.md)：r8 默认手雷一发、基地补满、`I` 角色页选技能；三份表格和运行镜像同步。
- [特殊道具系统与三件资产（r1–r7 历史）](2026-11-03_special_items.md)：旧货架、右键使用、装备槽及 HUD 的开发和验收记录。

- [书柜落地反馈与桌面盆栽减半](2026-11-03_bookcase_dust_tabletop_scale.md)：3团烟尘、轻震屏；76个桌面盆栽减半，地面保持。

- [台灯插花拆分及受击联动晃动](2026-11-03_lamp_flower_layout_shake.md)：94处台灯/插花重叠：29处并排、33处仅花、32处仅台灯；8份正式布局修订。家具每次受击令实际桌面物弹性晃动，不扣小物耐久/引爆，达到3连击再震落。

- [双人床1.5倍与周边布局](2026-11-03_bed_resize.md)：两床/四柜四灯及地毯床尾凳共18节点，原生验收通过。

- [台灯燃烧与家具震落联动](2026-11-03_lamp_furniture_chain.md)：直接命中/震落摔爆共用5秒伤害火焰；218正式台灯、472项专项及r8的876项回归通过；13场景资产与2特效复用关系同步。

- [公馆书架与盆栽受击状态](2026-11-03_reactive_manor_props.md)：四件稳定Prefab增加弹性抖动、掉书/倒塌压伤挤出或伤害碎裂；876项原生渲染、309正式实例与房间状态回灌专项通过，门禁与未执行项分列。

- [角色随身三盏灯配色与能量定稿](2026-11-02_flashlight_three_light_tuning.md)：主灯 `#f1c254`/13.60、环境泛光 `#fab134`/1.25、角色补光 `#ecb855`/8.40；三色只抬 G（R/B 逐位不变），归属由旧默认值唯一对位；落点不在 `graphics_settings.cfg`。

- [远征03敌弹弹速与弹体视觉](2026-11-02_egt_bullet_speed_and_visual_scale.md)：敌弹速全域−1、弹体视觉按体型/射速/伤害逐只取1.30~1.80倍；玩家手枪弹体×2→×1.8，判定半径不动。

- [远征03逐只怪物清单（只读核对）](2026-11-02_egt_enemy_per_kind_audit.md)：33只怪按弹速/体型/碰撞/视觉四控制点实测+代码解析对照，本轮未修改任何参数。

- [远征入口轮换与正式名称](2026-11-02_expedition_names_and_positions.md)：01=CloseAI数据库、03=无限公馆，代号与ID保留，场景账本新增名称对照；真实窗口双解锁状态专项通过。

- [镜头反馈第二轮调整](2026-11-02_feedback_revision.md)：前视2.25m、震屏约1.7倍；先倒地2秒，再播放2秒蓝白干扰，约4秒开放结算。

- [光标前视、受伤震屏与战败滤镜](2026-11-02_camera_damage_defeat_feedback.md)：平滑有界方向前视、0.24s受伤冲击、2秒蓝白干扰后开放结算；真实渲染72项与最终像素检查通过，回归和既有门禁问题分列。

- [远征03分裂/召唤怪刷到墙外](2026-11-02_enemy_spawn_boundary.md)：真实复现子代越界，统一显式落点与旧快照边界修复；初始点、旋转/凹口、真实分裂/召唤和存档专项。

# v0.1 开发记录

- [远征03受光抽搐、寻路与攻击修正](2026-11-02_enemy_ai_light_motion.md)：仅移动减速，修慢走误恢复/绕障/隔墙接触/三模型动画，移除33只附加标识件；专项及既有红项分列。

- [远征03顶部遮光与房间灯开关修复](2026-11-02_expedition03_indoor_lighting.md)：分块投影/layer1静态遮光；作者灯、通道及基础光接原开关和状态恢复；1197检查与原生渲染通过，25行账本同步，远征01及全工程既有红项单列。

- [远征03其余房间、通道主题与室内遮光](2026-11-01_remaining_themed_rooms.md)：15房+7连接原型差异化陈设，25×25卧室、大房陈设动线、1.25倍小摆件、03独立遮光。原3房保留；535件真实子弹、17房玩家破碎、22资源内部通路与24种子专项通过，整关门态失败另列。

- [远征03：正式房间固定陈设与结构兼容](2026-11-01_fixed_room_furnishing.md)：r8按用户确认划分门墙/连接与作者陈设所有权，149行家具/附属物原点定点调整，241物件和150碰撞保留；58份正式TSCN格式统一、旧分组兼容。24种子、编辑器保存负测与4房画面专项已登记；可玩回归失败/超时及限制分列，状态partial。

- [场景工坊：唯一正式房间文件列表](2026-11-01_scene_workshop_unique_rooms.md)：r7默认打开按当前游戏绑定只读列出正式TSCN，同路径唯一，取消种子/Python前置和双视角；新建/关联参考保留专用入口。仅修改工具，运行时结构重建及模板身份缺口另列边界；功能状态保持partial。

- [远征03 房间白模顶视角图集](2026-10-30_expedition03_whitebox_topview_capture.md)：业主「所有房间白模的顶视角截图」+「45度顶视角」。先分清两个口径——白盒壳 `rt_*_static_layout.tscn` 共 **12 份**（模板 × 轮廓变体），本关房间位 `rooms` 共 **16 间**，由 9 份壳去重承载（8 间标准房共用一份）。并当场把界说清：**`rt_*` 不是运行时加载的节点**，flow 关卡走 `procedural_shell` 程序化壳体（5m 模块壳一墙只能一门，会让 26 条门洞里的 15 条被封死），本图集只答「白盒壳形状对不对」。两套视角互补：正俯视无遮挡但读不出墙高，45° 有高度但近墙会遮住 `11.9/tan45 = 11.9m` 地面、故裁南/东墙（U 形内岛 `inner` 不裁）。取景按包围盒八角实测投影，正交尺寸落在 23.9~68.6m 满幅不裁。四个当场修掉的坑：① 正俯视缺角与画布同色 → 加参考底板分出「无地面/出画」；② 底板受光被阴影压成纯黑 → 改 unshaded；③ 环境光 1.0 把 albedo 0.76 的地面推成纯白 → 压到 0.34 + 开阴影；④ 拍完才 append 导致 `_records.back()` 整体错位一格（`rt_safe_15x15` 的包围盒写着 25.6m）→ 先登记再拍。新增两条会失败的断言：实测 pitch 偏差 ≤0.5°，以及**平面表每间房都必须找到对应壳**（否则少拍几间没人发现）。本次 `shells=12 images=24 failures=0` 退出码 0。

- [远征03 房间中间的空阻挡：设施被自己判成被遮挡](2026-10-30_vision_target_self_occlusion.md)：业主附截图「这个房间中间有个空阻挡」，画面中央一片干净空地却撞死。**先否掉两个方向**：房间组件的 `safe_box_proxy` 代孕盒（本房是程序化壳体，扫描候选全在别的房型）；再把整间房按 0.5m 铺玩家胶囊做 `intersect_shape` ⇒ `blocked_points=0` —— **这条绿是假绿**，判据只问"有没有被挡"、没问"挡我的东西看不看得见"。换判据后一条就抓到：全场唯一的 `visible_in_tree=false` 挡路体是 `ServiceStation3D/StationBody`（占 15 格 ≈3.75㎡）。成因是 `StationBody` 挂 **layer 1 与墙同层**，而遮挡射线射向**目标中心**、第一根打中的就是**目标自己** ⇒ 恒判被遮挡 ⇒ 整台 `visible=false`，但 `visible` 不影响物理、碰撞照挡 ⇒ **注释救的是反面**（事件终端确实没变透明阻挡，商店/改造台却变成了隐形实体阻挡）。修法放在通用层：`is_position_visible()`/`_is_occluded()` 新增排除表，`_refresh_one_target_visibility()` 排除目标自身及子孙 RID（缓存 2s 让首帧早建的空表能重扫）。**两条明确不做的改法**：改设施碰撞层（会被穿过去）、改 `occlusion_mask`（墙也一起放过）。新增 `verify_vision_target_self_occlusion` 四条断言并做**反向验证**（HEAD 报错退出 1、修复版 OK 退出 0）。影响面不是远征03 专属，塔楼交易站同样中招。

- [远征03 双向打不中：浮空怪整只飘在玩家头顶 0.4m](2026-10-30_expedition03_combat_plane.md)：业主**第二次**报同一症状并补了「特别是瞬移后」——**上一轮只对了一半**（瞬移出房是真 bug，但"永远打不中"是另一回事）。先证明本作**射击没有俯仰**（玩家 `flat_direction.y=0`、敌方 `direction.y=0`、子弹无重力 ⇒ 子弹是一条固定高度的水平线），再量真实高度：玩家胶囊 **[0.00, 1.20]**、枪口 **0.44m** ⇒ 子弹带 **[0.26, 0.62]**；而 `hover` 怪被抬到 **1.60m**、碰撞柱落在 **[1.60, 3.04]** ⇒ **双向零重叠，数学上永远打不中**（7 只全员中招）。上一轮的判据本身是错的：它在**怪自己的高度**上打射线，"在它所在的高度打它当然打得中"。修法：浮空压到 **0.22m** 并夹紧、**同时关掉贴地吸附**（0.32 > 0.22，不关会被每帧按回地面）、敌方弹道起点从**脚底**改到**躯干并夹进玩家胶囊**、读档路径补房间注入。瞬移加 `cooldown 2.5s` + `telegraph 0.35s` + 落点几何查询，并把**从上线起就是死键**的 `blink.on_attack` 真正实现（枪法师只会站着连射）。顺带修掉拟态怪永不现形导致的**房间永远不开门**。空尖弹按业主点名缩到 70%（1.44→1.01m）。

- [远征03 宝箱拟态](2026-10-30_expedition03_chest_mimic.md)：业主「继续做宝箱房」→ 拟态接回。新版是**宝箱本体在按下 E 那一帧变成怪**（旧版是刷怪盒里靠自己蹲着装箱子的怪），钥匙照扣、物资在怪肚子里。四个静默错点：清房语义（会让宝箱房被记成"已清内容房"、提前满足撤离门解锁）、贴脸刷怪、箱子不消失（看不见的挡路石头）、伪装态没解除（静止不吃伤害）。顺带修掉一段死配置：品质原本按箱序号轮转而 `chest_per_room = 1` ⇒ **全层每只箱子都是 common**，rare/epic 永远抽不到；改为确定性哈希掷骰后实测分布全部落容差内。

- [小僵尸800面/16骨](2026-10-30_melee_zombie_800.md)：v005移除手/脚骨，双母版与GLB同步，六段动作贴地、运行及渲染验收。

- [远征03 怪物体型重定标](2026-10-30_expedition03_enemy_body_size.md)：业主「有只怪物太小了（好像用了小僵尸的模型做分裂怪），怪物不用这么小」。先量再改——**不是一只小、是 13 只小**，最小 `blobulin` 0.36m（玩家 0.20×，到膝盖）。根因是**两层倍率相乘**（资产基准高 × 0.70 × 族内倍率），而表里写的是族内相对阶梯，0.40 相对母体合理、落到世界就成小地精。不换模型（全仓普通怪只有 3 个模型，32 只挤在上面，换只会更撞脸），改体型：新增 `retune_egt_body_sizes.py` 以**目标世界高**为唯一真源反算缩放，血条宽同步回算。同时修正探针判据——比**世界高**而不是 `scale`（跨资产倍率不可比，否则出现"屏幕上明显更大、判据说它更小"的假报错），并当场抓出 `keybullet_kin`/`gun_fairy` 同为 1.02m 的真实撞车。

- [远征03普通感染者 T Pose 与 NPC 共享色板](2026-10-30_expedition03_infected_source.md)：1.600米、475三角、4材质，独立双母版和100格分层公共色板；v002按红框缩短双臂，臂展1.130米，591项源检查通过，敌人账本登记为 `authored`。

- [远征03 瞬移怪穿墙：落点算法把怪送出房间](2026-10-30_expedition03_blink_out_of_room.md)：业主报「瞬移后打不中它、它的子弹也打不中玩家」——**双向失能说明两者不在同一空间**。根因是 `_is_point_inside_room_hint()` 用圆形判矩形房、且半径随当前位置自增 ⇒ 永远不判出界、一路外飘（实测 84%/70% 出房，最远 99.84m）。同一模式的第二个受害者是 `wander`（枪精灵 58% 目标点出房 → 贴墙抽搐）。修法：`Dungeon3D` 注入房间矩形 + `_clamp_into_room()` 矩形 clamp（召唤/分裂自动继承）。新增三层门禁并**定下「反向验证」规矩**：新门禁必须故意撤掉约束、确认报错、再恢复；同法抓出两处探针自身假绿（射线从浮空怪脚底穿过 / 玩家与怪重叠）和 motion 探针 32/33 位移为 0 的假绿。

- [远征03 商店房落地 + 金币统一 + 宝箱拟态暂缓](2026-10-30_expedition03_shop_and_currency.md)：业主问「商人房间是否建立了」——答案是**配置层建了、运行时从来没有**。根因不在 `_flow_room_type()`（改它没用）：flow 房间的运行时 `room_type` 取自 `content_type`，而 `FLOW_KIND_CONTENT` 没有 `SHOP` 项 ⇒ 被洗成 `COMBAT`，服务点一次都没建过且零报错。修法一行 `FLOW_KIND_CONTENT["SHOP"]="MERCHANT"`（不用 `EVENT`：那条分支打开的是随机事件）。金币从「按血量 2/3/8」统一为 **1~2 枚**（均值 1.5）：六张 flow 真实怪数均值 53、自爆怪占 25% 且按原作为 0 枚，写死 1 枚一层 40.8（−31%）、2 枚 81.6（+38%）、1~2 枚 61.3（+3.8%）。踩坑：只写 `default` 不写 `per_tier` 会让 Boss 从 220 掉到 1~2 枚；`resolve_kill()` 判档位读 `is_boss`/`is_elite` 布尔而非 `monster_tier` 字符串。宝箱拟态只从编成摘除、资产全留，前置是宝箱正式设计。

- [远征03 宝箱房：宝箱 + 开箱掉落 + 命运卡](2026-10-29_expedition03_treasure_chest.md)：补上一轮砍掉普通怪装备后断掉的经济链。五段链路（配置 → 生成期 → 字段白名单 → 房间实例化 → 开箱结算）；新增 `TreasureChest3D`（程序化视觉、复用既有交互协议）；开箱顺序**扣钥匙 → 收口形态 → 掉落 → 命运卡**不可换。踩坑：`room_from_source()` 是出口白名单，不登记字段就静默丢弃（生成期有、运行时 0）；flow 房间细节进房才建，探针必须先 `_enter_room()`；不能用 `room_type=="REWARD"` 找宝箱房。

- [远征03怪物掉落对齐 EGT 第一层](2026-10-29_egt_monster_drops.md)：先实测再改——33 只逐只都是「16% 掉装备 + 35% 掉弹药 + 100% 掉 3 铸币」，一层白送约 11 件装备，是原作的 4 倍。按原作三条硬规则改：普通怪**不掉装备**（新增 `legacy_fallback=false` 让表变成全量清单，未列出的怪不再回退通用公式）、**自爆族连铸币都不掉**（`currency.base=0`）、**弹药改清房 6%（拾取物 20%）**（新增 `clear_rewards` → `room.reward_plan.clear`，不给 Dungeon3D 加分支）。钥匙小子必掉钥匙、运气小子必掉随机拾取物。踩坑：内联 spec 带 `spec_id` 会被当成命名规格去查表 ⇒ `UNKNOWN_SPEC` ⇒ 清房静默不掉。**缺口**：REWARD 房运行时无处理，停掉怪物装备后这一层没有第二个装备来源，下一步要做宝箱房。

- [远征03重点对齐弹速/伤害/攻击方式](2026-10-29_egt_bullet_damage_and_behavior_alignment.md)：弹速 16→**8 m/s**（第二轮那个「玩家移速 3.5 倍」的锚点是编的；原作子弹与玩家几乎同档速，靠走位躲而非无敌帧穿），按 `可横移 = 4.5×(距离/弹速−0.25) > 距离×tan(扩散角)` 反推；伤害统一 17 **爆炸不开特例**（撤回 26）；死亡弹幕恢复 17；攻击方式逐条对 wiki 改 5 处（老兵霰弹 100% 预判、保险销头扑击、抓握大师可躲+清场自动死+抓空 3 次消失、链枪手弹球脱手、枪坚果撞墙炸散大弹）。新增可躲性门禁。

- [远征03怪物数值重定标与子弹可见性修复](2026-10-29_egt_monster_tuning_and_bullet_visibility.md)：血量改 EGT×10（由「保持击杀发数」反推：15 血 ÷ 手枪 6 伤 ≈ 3 发 ↔ 150 血 ÷ 步枪 50），伤害统一 17（玩家 1/6 血 = 原作半颗心）；查证速度/冷却/弹速**原作无公开绝对值**，按定性分档；修掉老兵 4 连发、子弹榴弹王与枪歌者应原地不动、枪歌者缺中断；定位「子弹飞不出来」真因是 `projectile_range=0` 导致 1 秒寿命、飞 7 米自毁，而非视觉。

- [远征03怪物层补齐：EGT 第一层 33 种全实装](2026-10-29_egt_full_monster_roster.md)：复刻怪 12→33 只，攻击分派由 kind 长名单改为 9 种 `attack_style` 骨架，新增 12 种弹道图案、双段 `followup`、`volley_alt` 换招、子弹追踪/反弹与 9 个非弹道行为键；敌群盒 8→22 个；顺手修正「血量 ×3」的文档错误（`per_kind` 是绝对进场值，实测 bullet_kin 进场 42），并补录 33 个 AssetID 进无损基线。四类探针（registry / variant visual / roster / runtime）与两项既有回归全绿。

- [远征03逐房编成取代公式刷怪](2026-10-29_expedition03_roster_spawn.md)：`level_plan.json` 顶层 `spawn_roster`（10 个 node + NORMAL/HUB 兜底），生成器按 `node_id` 查表并在可用区格心放盒；旧路径四道闸门关死（`spawn_boxes_only`、删 `enemy_pool`、surplus 归零、只按 roster 注入）。留档三个坑：可用区重复扣半宽、盒小静默少出、并发 headless 抢 user dir。

- [EGT 变种视觉区分体系](2026-10-29_egt_variant_visual_differentiation.md)：每族选一个主区分维度（远程族染色=弹色、分裂族纯体型且刻意同色、爆炸族色温、辅助族放大高亮）；正式 GLB 不吃 `COLORS`，改走 `FORMAL_MODEL_TINT` 并 `duplicate()` 材质。

- [EGT 式小地图完整复刻](2026-10-28_egt_minimap_replication.md)：右上角小地图由圆形雷达改为矩形拼图（固定缩放、地图不动、门洞断开、房型图标、洋红问号），并留三档显示模式接口。

- [右上角小地图撤掉点击热区，只保留键 M](2026-10-31_minimap_click_hotzone_removed.md)：业主指出鼠标点右上角会开小地图（应与 M 键等效），要求只留快捷键。删掉 `DungeonMinimap3D` 上的 `MOUSE_FILTER_STOP` + tooltip + `gui_input` 连接（及已无引用的 `_on_radar_gui_input`），小地图回到类默认 `IGNORE` 纯展示、鼠标事件穿透回战斗；键 M 走 `_unhandled_input` 的 `toggle_floor_map`，未受影响。

- [场景工坊r6：实际关卡房间与回接](2026-10-29_scene_builder_runtime_source.md)：修正静态参考与运行白盒不一致，从真实生成房间编辑并保存回接。

- [场景工坊r5：布局与完整打开流程](2026-10-29_scene_builder_workbench.md)：场景优先、顶部模式按钮、大预览、后台读取反馈/取消/重试、旧UI自动重建，完整流程在原生编辑器验收。

- [远征03入口安全屋补退出门EXIT灯牌](2026-10-29_expedition03_exit_sign.md)：业主红框圈出入口安全屋退出门报「没有退出关卡的功能」。实测门扇与 `[E] 退出战局` 交互一直在（`retreat_interact mode=configured_expedition_retreat`），真缺的是门内侧地面的 `ENV-BATTLE-EXIT-NEON-SIGN` 灯牌 —— `_build_safe_room_exit_sign()` 第三条建壳路径（程序化壳体，远征03 专用）从来没被调用。按 `room_type == "STAIR_LOBBY"` 补摆（不认关卡 ID），落位切向偏差 0.00m、牌底 y=−0.000 贴走行面；`probe_expedition03_playable` 新增五条 `exit_sign` 断言防回归。

- [右上角小地图去半透明底并缩到业主红框大小](2026-10-29_minimap_no_backdrop_and_resize.md)：角落态不再画 `FRAME_BG` 背板（M 键全屏大地图的背板与边框保留），设计盒由 458×346 收到 **382×265**（canvas 305.6×212），锚点挪到业主截图红框处，实测矩形 x 961.6..1267.2 / y 40..252。小地图流程探针的 23 项拖拽失败与走廊端口预检红均为存量，基线对比无新增。

- [五件场景可交互易碎小物件](2026-10-29_interactive_clutter.md)：罐子/书本堆/花瓶/椅子/木箱各一件独立组件，≤100三角、<1m、方向破碎≤5块并落地留存，完整与破碎均不阻挡；投放入口安全房并按 `clutter_id` 随流送恢复。挖出并修掉「房间 DISABLED 时受击体不进物理空间」「碎片成刀片带且配色与本体无关」「房间截图全黑」三个真故障。

- [Godot组件场景编辑器](2026-10-29_component_scene_editor.md)：套件/类型两级组件索引、缩略图与旋转3D预览、自由放置/可选吸附、完整白盒来源检索/引用状态、笔刷、灯光、原生撤销与分组房名场景列表，正式TSCN保留Prefab引用；已纳入[总设计工具类章节](../README.md)与[工具类总索引](../TOOL_INDEX.md)。

- [弹药模块手动更换关闭](2026-10-19_bullet_module_manual_swap_lock.md)：所有枪不能再从背包/装备界面/局内快捷装配换弹；掉落枪随机弹种保留，后续仅枪械工坊特殊流程可换。

- [大世界 · 地下街区 Blender 源制作](2026-10-18_openworld_underground_street_source.md)：45 组件 / 187 实例 / 52×52×30m 地下街区；逐面 PaletteUV 与源审计全通过，仅 Blender 源阶段。

- [怪物启动过程与头顶吼叫图标](2026-10-14_monster_startup_roar.md)

- [特效域新增「子弹特效」大类与 8 弹种专属弹体特效](2026-10-13_bullet_vfx_category.md)

- [Boss房02组件导入、99高位入口与双雾参数](2026-10-13_boss_room02_godot_import.md)

工程版本：0.1.0。设计、规范与目标见 [设计目录](../design/README.md)；本目录仅保存交付事实。

- [过图读取动画与布局](2026-10-12_loading_animation_budget.md)：状态移左、剪影减半、后台分批预读与分帧装配；首次返基地顿帧保留。
- [工程瘦身与制作源归档](2026-10-11_workspace_slimming.md)：当前源、运行资源、工程外备份与工作目录；实测打包及保真门禁。
- [正式楼角云消失修复](2026-09-30_outdoor_cloud_placement_fix.md)：最新布局重烘焙；建筑改变只作局部避让，30209项与原截图楼角渲染通过。
- [室外云海v002品质重制](2026-09-30_outdoor_cloud_sea_v002.md)：image-2密度、3D圆团、自遮光、楼边薄雾与24块漂浮小云；24044项及实际玩家渲染通过，原账本行升级。
- [室外连续云海与空中薄雾](2026-09-30_outdoor_cloud_sea.md)：16块大型体积云、24块薄雾、室内建筑遮罩、三档画质；真实渲染14985项检查通过，特效账本登记。
- [版本开发日志](CHANGELOG.md)：按交付记变更，新增记录使用 [模板](../../templates/development_record.md)。
- [SKYLINE 8层大楼美术源](2026-09-30_skyline08_building_source.md)：参考图精细天台与8层重复窗墙，独立Blend v004、252包、4共享材质；源验收通过，未接入运行时。
- [主塔100F跨塔天桥](2026-09-30_rooftop_cross_tower_route.md)：北侧开一段5m桥口，两段桥使用原塔吊起重臂，经过低塔2上方到达等高塔3天台，308项真实渲染与物理检查通过；零新增材质。
- [99F 基地设施头顶文字精简](2026-09-29_base_facility_overhead_label_simplification.md)：常驻设施牌退役（节点与快照契约保留），只留靠近时的黄色交互提示，字号 26→34、锚点抬高 0.6 m；8 设施探针实跑通过。
- [99F 基地室内外环境雾平滑过渡](2026-09-29_base_indoor_outdoor_fog_transition.md)：三扇基地门共用建筑壳体判定，室内降低距离雾/体积雾并平滑恢复室外原值。
- [战斗与经济交接第4项](2026-09-24_combat_economy_handoff.md)：奖励旧字典边界、武器实例过期命令、商人会话事务与独立失败验收。
- [第五项设计源纠正](2026-09-24_design_source_correction.md)：四份玩法设计页与施工分层，14项先读设计，23项继续迁移/审查。
- [第五项技术契约填补](2026-09-24_design_contract_backfill.md)：以正式游戏对齐背包、命中、敌人奖励、基地商店、存档、对话、HUD、时间和后处理的当前接口与差距。
- [功能关系与文档对齐计划](2026-09-23_feature_relationship_documentation_plan.md)：37项功能的交接、解耦、文档缺口与统一格式的本次交付事实。
- [新拉取后的关系复核与冲突处理](2026-09-23_feature_relationship_pull_alignment.md)：合并开发日志冲突，并按剧情刷物、跨局历史、开场落点及410项账本更新关系计划。
- [P0 运行入口、奖励桥、基地交互与玩家手枪验收修复](2026-09-23_p0_runtime_entry_player_repair.md)：关闭入口编译/挂死、延迟掉落数组类型和全息终端碰撞识别问题；玩家手枪5个逻辑入口与1个真实渲染入口通过，未实现的入口展示设计仍保留红项。
- [连续爬塔与遗留合同优先级裁决](2026-09-23_hidden_tower_priority_adjudication.md)：确认当前正式版本为远征主线+98F区块00；P0-4/P0-7中的隐藏连续爬塔与旧合同降为低优先级，未来重开时再修。
- [P2 媒体资产与功能追溯链修复](2026-09-23_p2_media_and_traceability_repair.md)：UI/音效/音乐独立账本和 Skill，37 个功能的机器可追溯注册表与门禁。
- [远征关卡01 Boss竞技场白模 v001（50×40m）](2026-09-22_远征01竞技场白盒.md)：由局内关卡01 竞技场 190×90m 白模在 5m 网格上程序化重建（非缩放；1/3 撞模数，业主裁决取 50×40m），121 网格校验通过，并登记场景账本第 241/147 行。
- [WORLD-BLOCKS 四区块场景树与资产目录整理](2026-09-13_world_level_blocks.md)：统一天台、基地、首关战斗与楼梯区块，简化运行名并同步 Blender 对照和资产台账。
- [Battle 与 Stairs 白盒目录归一](2026-09-14_battle_stairs_whitebox_relocation.md)：将98–95F战斗区和楼梯区重新定性为白盒阶段，统一数据、Blender输出和效果图目录。
- [楼梯间 Godot 反推与正式 Blender 源](2026-09-14_stairs_formal_blender_from_godot.md)：按当前12米楼梯GLB反推白盒合同，生成只含两个楼梯间资产包的正式源且不重导入Godot。
- [楼梯间参考图美术深化 v016](2026-09-14_stairs_reference_art_v016.md)：严格保留 v015 楼梯空间与接口，在原位增加工业墙板、管线、标识、灯带、灯光和固定验收镜头；Blender 材质/UV专项通过，未导入Godot。
- [楼梯间通用组件重整与栏杆修复 v017](2026-09-14_stairs_component_reclassification_v017.md)：墙、地板、楼梯收口为三个通用组件，装饰按七类内容组件整理；不改变 v016 组合与坐标，并按踏步真实边界重建栏杆。
- [楼梯间主墙、删墙、栏杆贴边与二楼墙高修复 v018](2026-09-14_stairs_wall_railing_height_v018.md)：主装饰迁到指定墙面，移除标注位置的一二楼墙段，将楼板栏杆落到边缘并统一二楼墙高；保留 v017 组件边界。
- [楼梯间对面留空墙位纠正 v019](2026-09-14_stairs_opposite_wall_opening_v019.md)：恢复 v018 误删的右侧双层墙段，将开口改到用户补充截图指定的左侧首跨；其它已确认修改保持锁定。
- [楼梯间 Blender 美术源目录规范化 v019](2026-09-14_stairs_art_source_storage_v019.md)：将 v019 建立为项目资产目录中的唯一美术源单元，源文件、组件清单、验收图与 QA 按职责对应存放。
- [楼梯间墙地与墙面配件深化 v020](2026-09-14_stairs_wall_floor_detail_v020.md)：保持原组合与十类组件，重做参考墙面附件、墙板和地板表面；117个对象锁定与严格UV验收通过，未导入Godot。
- [楼梯间复制、反向装配与99→98层对应摆放 v021](2026-09-15_stairs_dual_assembly_v021.md)：将完整楼梯间复制为两个独立装配体，按区块合同相反朝向放置到100→99与99→98层，并保持十类组件归档不变。
- [楼梯间 v021 正式导入 Godot](2026-09-15_stairwell_art_v002_godot_import.md)：导出两份GLB v002，以PackedScene替换临时楼梯资产，同步碰撞、共享色盘、台账与真实渲染验收。
- [局内关卡01-顶部数据库命名规范](2026-09-14_level01_top_database_naming.md)：将稳定的两位数字编号与可变设定名拆分，保持Battle节点、AssetID和文件路径不变。
- [白模JSON对齐3Dgame-design](2026-09-14_whitebox_3dgame_design_schema.md)：Battle与Stairs白模数据升级为工具可直接读取的v3场景文档，项目合同集中到`projectMetadata`。
- [Blender 原生关卡搭建插件](2026-09-14_blender_level_builder_addon.md)：以 `.blend` 为编辑事实所有者，提供组件库、参数化可编辑白盒、规范Collection和磁盘资产包镜像；r2 改为单网格并锚点对齐游戏资产、修复吸附、增强预览。
- [本次工程与文档审计记录](2026-09-12_documentation_audit.md)。
- [工程、文档与开发状态表交付记录](2026-09-12_discrepancy_table.md)：44项跟踪按已一致、开发中·部分完成、工程/文档不匹配、待设计／核验和文档缺失分类，另含214条资产展开明细。
- [E05/E06行动结算单次事务](2026-09-12_e05_e06_run_settlement_transaction.md)：成功撤离与死亡统一为一次原子、可重试、跨重载幂等的长期结算。
- [E07/E11/E13/E14工程对齐](2026-09-12_e07_e11_e13_e14_engineering_alignment.md)：修复VFX回收、行动身份、验收存档隔离及错误日志门禁；E15/E20降级暂缓。
- [E18–E24与D02–D11设计对齐](2026-09-12_e18_e24_d02_d11_design_alignment.md)：建立开发中的独立电力系统设计，暂缓E19/E21，按当前资产账本关闭E22–E24，并补齐弹药、价格与物品子类契约。
- [G02–G04独立功能文档](2026-09-12_g02_g04_independent_feature_docs.md)：训练场测试功能1.0标为完成；枪械工坊与局内商人建立开发中的独立玩法契约。
- [E03资源扣款失败回滚](2026-09-12_e03_extraction_points_transaction.md)：普通资源扣款在写盘失败和revision冲突时拒绝并保持权威余额。
- [E01/E02运行态先行文档对齐](2026-09-12_e01_e02_document_alignment.md)：按用户决定将开门与区段卸载改为运行态先行、快照最终一致。
- [D01、D03–D07、D13内容文档对齐](2026-09-12_d01_d03_d07_d13_document_alignment.md)：内容名称、正式ID、实现状态与商店去向按运行工程同步。
- `history/`：由原规范拆出的施工、验收、尺寸版本和缺陷修复历史；原日期与原结论保留，不补造遗漏的提交或证据。
- [2026-08-27 推送摘要](history/14.5_推送更新摘要_2026-08-27.md)和[天台至98层成品化记录](history/17_天台至98层成品化验收.md)已归入历史。

历史目录不作为开发的规则入口。尺寸、玩法和失败语义读取对应现行设计；某次历史测试通过只证明当时记录的状态。

- 2026-11-01：[设计与远征03房间账本同步](2026-11-01_room_ledger_sync.md)：18份正式布局路径/SHA登记，既有组件资产行不变。

- 2026-11-01：[远征03大中小三房美化与运行验收](2026-11-01_expedition03_three_room_styling.md)：正式TSCN定点布局、固定陈设/暖灯/地毯，复用已有组件；专项结果及整关限制分列。

- 2026-11-01：[远征03三房易碎设施](2026-11-01_expedition03_destructible_facilities.md)：24/48/96件，墙边与角落约92%，复用套件受击与房间状态账；验收及用户数据隔离事故分列。

- 2026-11-01：[11号远征03布局Skill与流程安装](2026-11-01_expedition03_layout_skill.md)：编号Skill安装到Codex/WorkBuddy用户级及项目目录，限定03；范围拒绝、真实隔离路径及镜像负向验证完成，不改远征01。

- 2026-11-01：[三房完成登记与默认保留](2026-11-01_three_room_completion_freeze.md)：三份已制资源默认跳过，仅明确返修时修改；原验收与当前快照SHA分开。

- [远征03公馆门正式接入](2026-11-01_expedition03_manor_doors.md)：以03独立表现资源引用已有黄铜实木门；6种子173门、01对照14门、实机感应/穿门/关门及快速回归通过，房间文件不重存。

- [远征03顶灯外壳与室内投影](2026-11-01_exp03_light_shell_shadow.md)：去除中央方形灯壳、保留照明控制，修正室内基础光未启用阴影。

- [2026-11-02 远征03商人复用99F贩卖机](2026-11-02_merchant_vending_visual.md)：模型/碰撞/交互专项通过，原生画面及房内净空待验。

- [2026-11-02 远征03接入显示器Boss](2026-11-02_expedition03_monitor_boss.md)：复用01三阶段、三波与递增增援；按角色定位正式撤离。专项结果见记录，整关仍partial。
