# 游戏卡顿优化报告：周期存档移出游戏帧

- 日期：2026-12-01
- 工程版本：0.1.0
- 功能：`PERFORMANCE-RUNTIME` / `SAVE-PROFILE`
- 状态：P0 已实施并通过专项；整体性能仍为 `partial`
- 关联诊断：[游戏卡顿诊断与同屏战斗扩容方案](2026-11-30_stutter_diagnosis_and_capacity_plan.md)
- 关联入口：`tests/verification/verify_runtime_autosave_flow.tscn`

## 1. 执行摘要

本轮确认了一个可以直接解释周期性卡顿的主线程阻塞：游戏时钟每 10 秒触发一次完整档案保存。旧路径在游戏主线程执行档案快照、序列化、原子写盘、文件摘要回读；大档案和 revision 冲突时，单次调用可能跨越多帧。

本轮没有降低保存频率，也没有绕过 revision 冲突保护，而是把**周期保存的后台部分移出游戏帧**：

```text
GameTimeManager
  → BaseManager.queue_world_time_save()
  → BaseManager 单写者 Thread
  → ProfileSaveService.write_queued_profile()
  → 序列化 / 原子写盘 / 回读校验
```

主线程仍负责冻结一次不可变 payload。显式保存、结算、暂停和退出仍走同步屏障，保证交互和退出时的持久化契约不被削弱。

## 2. 优化前问题

### 2.1 原调用链

```text
GameTimeManager._process()
  → 每 10 秒 flush_to_profile("world_time_interval")
  → BaseManager.save_base()
  → 等待已有房间写者
  → data._to_dict()
  → ProfileSaveService.write_profile()
  → 序列化
  → AtomicJsonStore 原子写入
  → SHA-256 回读校验
```

这条链位于游戏主线程。保存本身不是逻辑错误，但会把磁盘和校验耗时直接叠加到当前帧。

### 2.2 历史施工前基线

| 条件 | 首次调用 | 热 P50 | 热 P95 | 热最大 |
|---|---:|---:|---:|---:|
| 远征01档案，74,336 B，正常保存 | 35.7 ms | 7.9 ms | 9.6 ms | 9.7 ms |
| 远征03档案，407,915 B，正常保存 | 178.0 ms | 13.9 ms | 15.8 ms | 16.8 ms |
| 远征01，磁盘 revision 领先后拒写并重载 | 82.6 ms | 75.7 ms | 88.1 ms | 125.7 ms |
| 远征03，磁盘 revision 领先后拒写并重载 | 196.8 ms | 190.5 ms | 211.6 ms | 231.6 ms |

公式口径：

```text
60 FPS 单帧预算 = 1000 / 60 = 16.667 ms
```

因此，远征03正常保存的热 P50 `13.9 ms` 已经吃掉大部分单帧预算；revision 冲突路径的 `75.7–190.5 ms` 明确属于多帧尖峰。

这些数字是施工前的**完整同步调用墙钟基线**，不是优化后主线程耗时。

## 3. 本轮实施内容

### 3.1 周期保存后台化

修改：

- `src/core/GameTimeManager.gd`
- `src/base/BaseManager.gd`
- `src/base/ProfileSaveService.gd`

`GameTimeManager` 每 10 秒不再直接调用同步 `flush_to_profile()`，改为：

1. 同步更新基地能源的内存状态。
2. 调用 `BaseManager.queue_world_time_save()`。
3. `BaseManager` 冻结完整档案 payload。
4. 由单写者线程执行序列化、原子写盘和回读校验。

### 3.2 单写者与最新快照合并

后台写者只有一个。写者进行中时，新的周期更新或房间检查点不启动第二个线程，而是覆盖一个待写槽：

```text
writer A 在途
  ├─ 新时间更新 → pending B
  ├─ 新房间检查点 → pending C
  └─ writer A 完成后只提交 C
```

房间检查点 reason 优先于同一窗口的普通时间更新，避免新房间状态被较弱的周期 reason 覆盖。

### 3.3 失败处理

非 stale 写失败时：

- 保留已经冻结的失败 payload。
- 不重新依赖可能已经卸载的运行时 provider。
- 250ms 后自动重试。
- 显式保存或退出时立即把 pending payload 当作同步屏障处理。

stale 冲突时：

- 磁盘档案视为权威版本。
- 加载磁盘档案并刷新已验证 revision / digest。
- 丢弃旧 revision 下的 pending payload。
- 不用旧 payload 覆盖外部写者。

## 4. 存档安全边界

本轮没有改变：

- 存档 schema。
- `save_revision` 递增规则。
- `ProfileSaveService` 的校验封套。
- 原子替换与 `.bak` 回退路径。
- 外部 revision 领先时的拒写语义。
- 显式保存、结算、暂停、退出的同步等待契约。

本轮明确没有采用：

- 降低 revision 检查。
- 覆盖外部档案。
- 删除冲突档案。
- 用 `call_deferred()` 假装后台线程。
- 把运行时 Node 或 SceneTree 访问放入写入线程。

## 5. 验收结果

### 5.1 自动存档专项

入口：

```text
res://tests/verification/verify_runtime_autosave_flow.tscn
```

Godot 4.6.3 与 Godot 4.7.2 console 均输出：

```text
RUNTIME_AUTOSAVE_OK: coalesced changes, forced room checkpoint, restart and insurance restore pass
```

退出码：`0`

### 5.2 新增覆盖项

- 周期时间保存冻结提交时的档案状态。
- 时间保存与房间检查点交错时，房间快照和世界时间都保留。
- 旧写者失败时，较新的检查点不会被覆盖或丢失。
- 非 stale 写失败后自动重试。
- 外部 writer 造成 stale 时，不覆盖权威档案。
- 显式保存能够等待后台写者完成。
- 重启后能够读回最后一次成功提交。

### 5.3 预期错误与非预期错误

| 类别 | 结果 |
|---|---|
| 主动 stale 拒绝 | 1 条，预期分支 |
| 非预期脚本错误 | 0 |
| 非预期引擎错误 | 0 |
| 工程既有 GLB invalid UID 回退警告 | 存在，非本轮新增故障 |

原始日志：

```text
I:\工作项目\shellstrom2\ShellStorm2-work\probes\20261201_stutter_continuation\autosave_47_console\run.log
```

## 6. 结果解释

本轮可以确认：

- 周期保存的磁盘写入、序列化和回读校验已经不再直接占用触发它的游戏帧。
- 在途写者和新快照之间的丢失窗口已被覆盖。
- 失败 payload 不再因为 provider 卸载而天然丢失。
- 外部 revision 冲突仍然安全收口。

本轮不能宣称：

- 游戏整体已经稳定 60 FPS。
- 所有进房卡顿已经修复。
- 怪物容量已经达到 30 / 45 / 60 只。
- VFX 容量已经完成 1.5 倍 / 2 倍压测。
- 远征01和03已经通过正式 Forward+ 事件帧预算。

原因：周期保存只是一个独立卡顿源。远征01和03仍存在进房、折返、RuntimeDetail、首波实例化、导航和首次绘制的未闭环尖峰。

## 7. 未完成与下一步

当前仍未执行：

1. 单实例、无编辑器抢占下的远征01 / 02 / 03 P0 后 Forward+ 基线。
2. P1 进房分段：状态捕获、快照、挂树、Detail、首波、阻挡扫描、导航、碰撞提交、首绘及后续两个物理帧。
3. P2 30 / 45 / 60 只可见战斗敌人的 CPU / GPU 容量矩阵。
4. P3 高密度射击、同帧多杀和 Boss 爆发的 VFX 池压测。
5. 30 分钟混合战斗、10 轮往返和 60 分钟发布长测。

下一步顺序固定为：

```text
清理/隔离现有 Godot 进程
  → 重跑 01 / 02 / 03 当前 Forward+ 基线
  → 读取现有 HITCH_STREAM / HITCH_REBUILD / 导航字段
  → 补齐流送内部 span
  → 仅按首要贡献项实施 P1
  → 再做 P2 / P3 容量矩阵
```

## 8. 当前状态

`PERFORMANCE-RUNTIME` / `SAVE-PROFILE`：**partial**。

P0 周期存档后台化：**已实施，专项通过**。

P1 进房与折返：**诊断基础已具备，当前性能结论未闭环**。

P2 怪物容量：**未执行**。

P3 特效容量：**未执行**。

文档契约门禁当前仍有既有 11 条断链；本报告没有掩盖这些问题，也没有把历史远征报告冒充为本轮 P0 后基线。
