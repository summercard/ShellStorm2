# 备弹跟枪（2026-12-03 20:59）

口径：每把远程枪备弹 = 弹匣 × 6，跟 `weapon_instance_id` 走；回 99F 基地补满且只补备弹；
局内只保留月华装填补弹匣；散射按轮计；手枪保留 infinite；`item_ammo_pack` 整体退役。

落点：`BlueprintRegistry` 九枪 `reserve_ammo`；`WeaponAssemblyTree/WeaponModel3D` 自扣；
`WeaponInstance.reserve_ammo` schema 3；`Player3D.refill_weapon_reserves`；
`Dungeon3D.refill_all_weapon_reserves_at_base`（TowerDescent3D 非远征分支）；
`ItemRegistry.RETIRED_ITEM_IDS += item_ammo_pack`；删怪物/清房/救援/装备掉落与远征 00/01 共 20 条 grants。

门禁：新增 `verify_weapon_reserve_ammo_flow`（core，36 samples 通过）；改写 finite/shotgun/guaranteed 三条，均通过。
文档：04 §6.1.1、奖励设计弹药口径、09、远征01、01、怪物设计、关卡接入规范、MODULE_INDEX、CHANGELOG、
`development/2026-12-03_weapon_reserve_ammo_binding.md`。

坑：I: 盘 grep -r 极慢（2.5–20 分钟），单文件 grep / Read 正常；Godot `--check-only --script` 解析不了
class_name，必须 `--editor --quit` 或场景式跑。`weapon_loadout_changed` 只收 1 个 snapshot 参数。

补充：基地补给守卫 = 非远征且 `_runtime_restore_snapshot` 为空；塔楼续局不补。
