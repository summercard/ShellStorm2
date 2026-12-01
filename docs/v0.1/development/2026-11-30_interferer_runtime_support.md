# 干扰者 A／B／C · Godot AI 与状态机接入记录

- 日期：2026-11-30
- 范围：`interferer_a` / `interferer_b` / `interferer_c`，以及 B 的定向召唤 `crt_lasher` / `crt_shooter`
- 设计依据：[干扰者设计](../design/干扰者设计.md)
- 运行入口：`tests/verification/verify_interferer_support_flow.tscn`

## 已完成

1. `Enemy3D` 复用现有十二态状态机，不新增平行 FSM。
2. `CrtEnemyRules.gd` 集中保存 CRT 内容 ID、调校参数和防重复规则：
   - 辅助半径 10 m；
   - A 的体型、伤害、最大 HP、有效移速各 ×1.20，双 A 不叠加，离开覆盖恢复；
   - B 释放成功提交一只 `crt_lasher` 或 `crt_shooter`，尝试周期 8 s，单施法者最多 2 只；
   - C 致死后进入 `death_warning`，5 s 后同一实例以最大 HP 的 50%（向上取整）复活一次；
   - 电流环触发半径和命中半径均为 3 m，持续 3 s，每 1 s 一次判定，冷却 10 s，从释放成功起算。
3. `MonsterInjector` 支持显式生成 5 个 CRT 内容 ID；不进入旧随机池。
4. `Dungeon3D` 负责合法玩家判定、房间归属、召唤出生点、召唤者并发上限和复活落点交接。
5. `EnemyAvatar3D` 登记干扰者与两种召唤物的显式表现代理，不让未知 ID 静默回退为默认小僵尸；受益单位使用程序化红／绿／蓝状态标记。
6. 运行时快照保存 CRT 冷却、环形电流剩余时间、召唤序号、A 覆盖及复活标志。

## 验收

隔离 `APPDATA`、`LOCALAPPDATA`、`XDG_DATA_HOME`、`XDG_CONFIG_HOME` 后运行：

```text
Godot 4.7.2
res://tests/verification/verify_interferer_support_flow.tscn
INTERFERER_SUPPORT_FLOW_OK checks=55 recruits=1
退出码 0
```

覆盖：

- 5 个显式内容 ID 可由 `MonsterInjector` 生成并保持原 ID；
- 10 m 边界有效、越界失效、跨房隔离；
- A 双源不叠加，离开后恢复基础 HP 与伤害且不刷血；
- B 一次只提交一个请求，冷却与序号只增加一次；
- A/B/C 都能释放电流环，立即命中，3 个一秒脉冲后结束；
- C 在 5 s 前不复活，复活时不发最终 `killed`，原实例回到 `alert`。

日志中的 GLB invalid UID 是工程既有资源警告，本专项没有新增脚本／引擎错误。

## 尚未完成

- 干扰者正式 Godot Prefab 与正式资产导入；
- 正式受益 Buff VFX、电流环 VFX 与回拨 VFX；
- 正式刷怪池投放；
- 完整房间清算、房间卸载／恢复的长流程回归；
- 正式渲染验收。

资产清单 `asset_manifest.json` 已把 `gameplay_skill_implemented`、`receiver_vfx_implemented` 与 `proximity_electric_ring_implemented` 标为“逻辑接入完成”，并明确 Prefab／正式 VFX／刷怪池仍未完成；不得把该字段解释成完整资产接入。
