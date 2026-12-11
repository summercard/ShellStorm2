class_name NarrativeCatalog
extends RefCounted
## 剧本目录：稳定 `narrative_id` → 剧本文件路径的**唯一真源**。
##
## 与 MusicCatalog / EliteContentCatalog / BossContentCatalog / BarkCatalog 同规格，是本工程
## 既有的「内容目录」写法：代码只持有 id → 路径，剧本本体在 data/narrative/*.json。
## 逻辑侧只认 narrative_id，不出现任何剧本内容字面量。
##
## 为什么剧本不写进 .gd：时间轴是**嵌套有序**结构（每条 cue 的参数各异），写成 GDScript
## 字面量既难读也无法被校验器逐值比对。项目已有 JSON 内容先例（关卡布局清单、
## asset_manifest.json）。规则见 docs/v0.1/08_技术施工_剧情触发.md §3.2。

const ROOT := "res://data/narrative/"
const RETIRED := [
	"nar_tower_opening_01_wake", "nar_tower_opening_02_zombies",
	"nar_tower_opening_02_lobby", "nar_tower_opening_02_1_find_owner",
	"nar_tower_opening_02_5_stairwell_blackout", "nar_tower_opening_03_base_dark",
	"nar_main_031_green_briefing",
]
const TOWER_PROLOGUE := [
	"nar_main_000_mask_wake", "nar_main_001_green_call", "nar_main_002_green_talk",
	"nar_main_003_east_gate", "nar_main_004_lobby_trap",
	"nar_tower_opening_02_3_aftershock", "nar_tower_opening_02_2_outside_boom",
]

## id → 相对 res:// 的剧本路径。新增剧本必须同时登记在本表，
## 否则 `has_id()` 为假、加载器直接拒绝（不静默兜底）。
const ENTRIES := {
	"nar_tutorial_fate_drop_01": ROOT + "nar_tutorial_fate_drop_01.json",
	"nar_tutorial_fate_open_01": ROOT + "nar_tutorial_fate_open_01.json",
	"nar_tutorial_fate_assembled_01": ROOT + "nar_tutorial_fate_assembled_01.json",
	"nar_tutorial_run_vending_01": ROOT + "nar_tutorial_run_vending_01.json",
	# —— 主线开场（2026-12-07 重制）：从 99F 基地二楼醒来 → 98F 门厅 ——
	# P1 面罩唤醒。manual：由 `MainStoryPrologue3D` 在「全新档第一次进场」时 play，
	# 不挂在 `gameplay_started` 上 —— 旧档也会发那个事件，挂了就会给老玩家重播开场。
	"nar_main_000_mask_wake": ROOT + "nar_main_000_mask_wake.json",
	# P2 二楼床前必经通道：床头灯、台灯亮 + 一楼绿苔呼唤（P1 完成后的矩形位置触发）。
	"nar_main_001_green_call": ROOT + "nar_main_001_green_call.json",
	# P3 一楼对话 + 主人留下的豌豆手枪落地与拾取。
	"nar_main_002_green_talk": ROOT + "nar_main_002_green_talk.json",
	# P4 东门告别：绿苔把「找主人」这件事正式交出去。
	"nar_main_003_east_gate": ROOT + "nar_main_003_east_gate.json",
	# P4.1 东门开门：玩家按 E，门灯亮 → 门以 1.0s 抬升 → 归还输入。
	# manual：由门交互经 `MainStoryChapter3D.begin_east_door_open()` 起播，
	# 不挂顺序链 —— 见 `MainStoryChapter3D.should_end_narrative` 的兼容说明。
	"nar_main_003_1_east_door": ROOT + "nar_main_003_1_east_door.json",
	# P5 98F 门厅：三只背对门的小僵尸 + 壁画下伪装成电视的甩线怪，说完「你好」四只一起翻脸。
	"nar_main_004_lobby_trap": ROOT + "nar_main_004_lobby_trap.json",
	# —— 以下六段为**已作废**的旧开场（2026-12-07 由 P1—P5 取代）——
	# 文件与登记都保留：旧档 `narrative_history` 里存着这些 id，删登记会让读档解析失败。
	# 它们的 trigger 已统一改成 manual 且没有任何调用方 arm ⇒ 永不自动播放。
	# 开场第一段：新游戏在 98F 主人的办公室（区块00 最深房间）醒来。
	"nar_tower_opening_01_wake": ROOT + "nar_tower_opening_01_wake.json",
	# 开场第二段：走进会议室（区块00 的下一间）时触发。
	"nar_tower_opening_02_zombies": ROOT + "nar_tower_opening_02_zombies.json",
	# 开场 2.5 段：经过 99F 基地东门外、靠近东门时触发。
	# 只做一件事：把基地的灯**提前关掉**。99F 基地默认是点亮的，若不提前关，
	# 玩家会在剧本03 起播那一刻看到「基地先亮 → 突然变暗」的割裂感。
	"nar_tower_opening_02_5_stairwell_blackout": ROOT + "nar_tower_opening_02_5_stairwell_blackout.json",
	# 开场第三段：从 98F 门厅东门上行、走进 99F 归航基地（facility）东门内侧时触发。
	# 基地起始为关灯状态，演出把镜头转向东墙灯开关并提示玩家开灯。
	"nar_tower_opening_03_base_dark": ROOT + "nar_tower_opening_03_base_dark.json",
	"nar_tower_opening_02_lobby": ROOT + "nar_tower_opening_02_lobby.json",
	"nar_tower_opening_02_1_find_owner": ROOT + "nar_tower_opening_02_1_find_owner.json",
	"nar_tower_opening_02_2_outside_boom": ROOT + "nar_tower_opening_02_2_outside_boom.json",
	# 开场 2.3 段：从 98F 楼梯上到 99F、由楼梯平台跨进基地东门外走廊时触发。
	# 与 2.2 同款「再一次轰声 + 震屏」，随后角色惊呼「啊！」。**同刻互斥的关键一条**：
	# 2.3 是纯氛围段（priority=-10），必须让位给 2.5 的关灯（priority=0）——否则玩家
	# 连跑时 2.3 还在播、2.5 被丢弃，基地灯不灭，「先亮后暗」的老缺陷会复现。
	"nar_tower_opening_02_3_aftershock": ROOT + "nar_tower_opening_02_3_aftershock.json",
	"nar_tower_opening_04_stair_zombies": ROOT + "nar_tower_opening_04_stair_zombies.json",
	"nar_tower_opening_05_rooftop_crowd": ROOT + "nar_tower_opening_05_rooftop_crowd.json",
	"nar_tower_opening_05_bridge_fat": ROOT + "nar_tower_opening_05_bridge_fat.json",
	# 主线 3.1：99F 绿苔 briefing 与情报室指向。
	"nar_main_031_green_briefing": ROOT + "nar_main_031_green_briefing.json",
	# 主线 3.2：数据库显示器首领 audience / activation。
	"nar_main_032_monitor_audience": ROOT + "nar_main_032_monitor_audience.json",
	"nar_main_032_platform_takeover": ROOT + "nar_main_032_platform_takeover.json",
	# 主线 3.2 返航通讯：稀土钥匙领取后主动安全信标待办。
	"nar_main_032_key_return_call": ROOT + "nar_main_032_key_return_call.json",
	# 主线 3.3：稀土钥匙交接与安装。
	"nar_main_033_key_install": ROOT + "nar_main_033_key_install.json",
	# 远征入场仪式 A：由脚底扫描带逐层写入角色轮廓。
	"nar_expedition_entry_hologram_scan": ROOT + "nar_expedition_entry_hologram_scan.json",
	# 远征入场仪式 B：环场碎片向内收束，最后一拍凝实角色。
	"nar_expedition_entry_hologram_materialize": ROOT + "nar_expedition_entry_hologram_materialize.json",
}


static func is_retired(narrative_id: String) -> bool:
	return narrative_id in RETIRED


static func is_tower_prologue(narrative_id: String) -> bool:
	return narrative_id in TOWER_PROLOGUE


static func has_id(narrative_id: String) -> bool:
	return ENTRIES.has(narrative_id)


static func path_for(narrative_id: String) -> String:
	return str(ENTRIES.get(narrative_id, ""))


## 供导演在启动时把**所有**数据驱动触发源登记进注册表。
static func all_ids() -> Array:
	var ids: Array = ENTRIES.keys()
	ids.sort()
	return ids


## 自检：登记的每条路径都必须真实存在。校验器与验收用，运行时不用。
static func missing_files() -> Array:
	var missing: Array = []
	for narrative_id: String in ENTRIES:
		var path := str(ENTRIES[narrative_id])
		if not FileAccess.file_exists(path):
			missing.append("%s -> %s" % [narrative_id, path])
	return missing
