# 子弹灯性能收敛：关高光 / 收淡出 / 全局灯预算

- `VFX-POOL / WEAPON-COMBAT`，工程 `0.1.0`，工作区基线 `62b88c52`（保留本机未提交改动）。
- 业主口径（2026-12-10）：「按照你刚才说的优化方案先优化一个版本，同时记录在优化文档中。」
  前置讨论是「保留灯不换贴地面片」这条路还能怎么优化。
- 本轮**只关灯，不换实现**：弹体、面片、碰撞、伤害、生命周期、对象池语义一律不动。

## 1. 先钉死现状（改前事实）

每发子弹恒 1 盏 `OmniLight3D`，名为 `ProjectileLight`，由脚本在 `_build_visual()` 里新建
（子弹 Prefab 本身只有 8 行、只挂脚本）。电击弹是唯一写在 `.tscn` 里的特例（`ElectricLight`）。

| 项 | 改前 | 出处 |
|---|---|---|
| 阴影 | `shadow_enabled = false` | `VfxBulletVisual3D.gd`、`VfxBulletBody3D.gd` |
| 高光 | **未设置**，吃引擎默认 `0.5` | 同上（本轮补） |
| cull mask | `3`（世界 + 玩家） | `GameDesignConfig.LIGHT_MASK_WORLD_AND_PLAYER` |
| energy | 1.15 ~ 1.65（8 弹种） / 1.2（通用） | 各弹种 profile |
| omni range | 1.75 ~ 2.4 m | 同上 |
| 距离淡出 | **55 / 15**（70 m 才归零） | 两处：常量 + 硬编码 |
| 同屏并发 | 手枪 ≈7 / 机枪·花洒 ≈22 / Boss 弹幕 8~12 / 敌弹 ≈3.5 s 寿命 | 射速 × 寿命 |

相机与屏幕基线（决定"贵不贵"）：`scenes/Player3D.tscn` 距玩家 21.8 m、fov 43°、
720p ⇒ `ppm = 720 / (2 × 21.8 × tan(21.5°)) = 41.9 px/m`。

单盏灯的有效亮区与总代价：

```
单灯 ≈ π × (0.7 × 41.9)² × cos52°            ≈ 1,660 px²
35 发 ≈ 58,000 px² / 921,600 px²             ≈ 6.3% 全屏
⇒ Forward+ 无阴影点光该片元量级折算           ≈ 0.10 ~ 0.16 ms
```

**即这一整块开销的绝对上限只有约 0.15 ms**（16.6 ms 帧预算的 1%）。所以本轮的目标不是
"大幅提速"，而是**在不改观感的前提下把这份开销里的浪费挤掉**，并给它一个可调的上限。

## 2. 改了什么

### 2.1 关闭子弹灯高光（零观感代价）

`VfxBulletVisual3D._build_visual()` 与 `VfxBulletBody3D._build_light()` 各加一行：

```gdscript
_light.light_specular = GameDesignConfig.BULLET_LIGHT_SPECULAR   # = 0.0
```

子弹灯照的是地板与墙面，高光项在那上面几乎不可见，但每个被覆盖像素都要跑一遍 GGX。
同项目 `BaseFixtureGlow3D._add_light_spill()` 早已用 `0.15`，子弹链路此前漏设 ⇒ 吃的是
引擎默认 `0.5`。这是本轮唯一**无任何观感损失**的项。

### 2.2 距离淡出收到 24 / 10（原 55 / 15）

两处写死的值收敛进 `GameDesignConfig.BULLET_LIGHT_FADE_BEGIN / _LENGTH`（唯一真源）。
55 m 外的子弹在屏幕上只有几个像素，却仍按满功率照亮 —— 相当于给看不见的像素付钱。
收到 24 / 10（34 m 归零）后近场观感不变。

### 2.3 全局灯预算：唯一减少一个数量级的项

新增单一所有者：`ProjectilePool3D`（子弹本就从这里出，天然是唯一收口点）。

```gdscript
# ProjectilePool3D._process：30 Hz 重算，`_live` 为空时早退
budget = GameDesignConfig.bullet_light_budget()      # high 8 / balanced 5 / low 3
camera = get_viewport().get_camera_3d()
_live.sort_custom(按到相机距离升序)                     # 原地排序，不建新数组
for i in _live.size():
    _live[i].set_light_budget(i < budget)            # 只改灯，不动弹体
```

- **判据用相机距离而不是玩家距离**：灯照亮的是屏幕像素，离相机越远的那一发，光斑在屏幕上
  越小、越该先被裁。顶视角下被裁的多是几十像素外的远弹，肉眼难辨。
- **节点不销毁、不归还**：`Projectile3D` 仍各持自己的 `ProjectileLight`，只是把
  `light_energy` 归零、`visible = false`。回收 / 复借 / 快照语义全部不变。
- 节流 30 Hz：灯的位置在 33 ms 内变化不可辨，同时把排序成本摊薄到可忽略。

预算按性能档位取值，档位读 `RuntimePerformanceManager.quality_profile`
（`GameDesignConfig.bullet_light_budget()` 经 `SceneTree.root` 取名，不硬依赖 autoload 顺序）。
**回退开关**：`BULLET_LIGHT_BUDGET_ENABLED = false` ⇒ 预算退化为无上限，其余两项仍生效。

### 2.4 声明层与渲染层分开（这是本轮最容易被漏掉的一步）

预算会改写"真实写入引擎的能量"，但**不得改写"这一发声明该发多少光"** ——
否则单发验收会因全局预算误判成「灯没亮」，而池复借、附魔接管这些语义也会一起糊掉。

三处快照因此拆成两层：

| 字段 | 含义 | 回收后 | 被裁后 |
|---|---|---|---|
| `light_energy` | 声明层（profile 值，含附魔抑制） | `0` | **不变（仍为正）** |
| `light_visible` | 声明层是否该亮 | `false` | 不变 |
| `light_energy_rendered` | 真实写入引擎的值 | `0` | `0` |
| `light_rendered_visible` | 真实 `_light.visible` | `false` | `false` |
| `light_budget_active` | 是否持有名额 | `true`（复位） | `false` |

优先级固定为：**附魔接管（`suppress_body_light`）> 预算名额 > 默认点亮**。
带附魔的子弹体灯原本就被熄掉、由 `EnchantmentLight` 接管，本轮不动附魔灯
（它仍是一弹一灯，不叠加），所以预算只收敛主体灯那一路。

### 2.5 电击弹灯闪烁降到 20 Hz

`VfxBulletElectric3D._on_tick()` 原本**每帧**写 `light_energy`（`sin(elapsed × 28.0)`），
Forward+ 下会把光源 instance 每帧标脏重传 —— 全项目唯一违反"灯属性不每帧写"的地方。
改为 20 Hz 采样（28 rad/s 的抖动周期约 0.22 s，20 Hz 采样约 4.5 点/周期，肉眼看不出）。
复借时用 `elapsed < stamp` 判定重置，不会沿用上一发的时间轴。

## 2.6 补修：附魔灯此前完全不受预算管（业主当场发现的漏洞）

业主 12-10 追问：「我怎么感觉好像子弹的灯不止八个」—— **观察准确，是个真 bug**。

第一版预算只下发给 `_visual`（主体灯 `ProjectileLight`），漏了**附魔灯**那一路。
而附魔弹的灯恰恰不在主体灯上：

| 弹种 | 亮的是哪盏 | 灯能量 |
|---|---|---|
| 无附魔 | `ProjectileLight`（`_visual` 内） | 1.15~1.65 |
| 有附魔 | **`EnchantmentLight`**（`ProjectileEnchantLight3D`，挂在首个附魔属性的附件下） | 1.15 |
| 电击弹 | `ElectricLight`（`.tscn` 里） | 0.85 |

`Projectile3D._bullet_visual_context()` 对带附魔的子弹下发 `suppress_body_light = true`，
主体灯被熄到 0。于是第一版预算产生**两个方向的错误**：

1. **附魔灯整批漏网** —— `ProjectileEnchantLight3D.set_enabled()` 只认附魔属性，
   不认全局名额 ⇒ 同屏附魔弹越多，实际亮着的光斑就能越多，完全不受 8 盏上限约束。
2. **名额空转** —— 附魔弹虽然主体灯是熄的，却仍然按距离占掉一个名额
   （`_assign_light_budget()` 只比距离，不看这一发有没有灯真的亮着）。
   结果「8 盏名额」里有几盏是"熄着的灯"占位，**真正亮着的主体灯反而少于 8**。

修法：把名额下发到附魔视觉层，`EnchantmentLight` 拆成两个维度 ——

```gdscript
# ProjectileEnchantLight3D
var _enabled := true        # 附魔属性层：首属性才亮（语义不变）
var _budget_active := true  # 性能层：是否拿到全局名额
func _apply_state() -> void:
    var lit := _enabled and _budget_active
    visible = _enabled          # 附件本身不因裁剪消失
    _light.visible = lit
    _light.light_energy = LIGHT_ENERGY if lit else 0.0
```

- `ProjectileEnchantmentVisuals3D.set_light_budget()` 新增转发入口，逐盏灯下发。
- `Projectile3D._apply_light_budget()` 同时转发给 `_visual` 与 `_enchantment_visuals`。
- 新灯实例在创建时立刻 `set_budget_active(_light_budget_active)`，
  否则换属性/换弹种会漏出一盏。
- 快照同样拆层：`energy` 报声明值（附魔选中即 1.15），`energy_rendered` 报真实写入值，
  `budget_active` 报名额。既有附魔验收硬编码 `energy == 1.15`，据此不被误伤。

修完后的语义终于干净：**预算 N = N 发子弹真正亮灯**，无论亮的是主体灯、附魔灯还是电击灯。

### 现在同屏到底有几盏"子弹的灯"

| 来源 | 改前 | 改后 | 备注 |
|---|---|---|---|
| 主体 `ProjectileLight` | 发数 | 预算内发数 | 无附魔的子弹 |
| 附魔 `EnchantmentLight` | **发数（无上限）** | 预算内发数 | 有附魔的子弹 |
| 电击 `ElectricLight` | 发数 | 预算内发数 | 同名额 |
| **子弹灯合计** | **发数**（20~35） | **≤ 8** | 一发一个名额 |
| `MuzzleLight` 枪口灯 | ~2 盏常驻 | ~2 盏常驻 | energy **5.0**、range 3.5、0.16 s；**刻意不进预算**（不是子弹上的灯，是枪口的） |
| 爆炸 / 自爆残留灯 | 事件型 | 事件型 | 不进预算 |

所以业主看到的"不止八个"里，8 盏之外还有 ~2 盏枪口灯（而且它是全场最亮的，
energy 是子弹灯的 4 倍），以及场景灯。**枪口灯列为刻意不收敛项**，若要压得单独议。

## 3. 显式不做的事

- 不换贴地面片：会多出 35 个透明 draw call + 排序，且需要求地面高度（35 次 raycast/frame
  比那 35 盏灯还贵），还会丢掉"子弹照亮地面"这道动态光斑。
- 不缩 `omni_range`：视觉损失最直接，省下的钱不如减数量。
- 不碰场景灯、`gameplay_local_light_3d` 组、`EnemyIllumination3D`。
  子弹灯**不得**加入该组，也不得在创建/回收时调 `notify_light_changed()`
  —— 那是 `call_group` 广播全场敌人，机枪 12 发/秒会引发严重回归。
- 不动 `VfxMuzzleFlash3D`（energy 5.0、0.16 s）与附魔灯。

## 4. 验证

隔离 `APPDATA` 后 headless 实跑（不碰正式存档）：

| 入口 | 结果 |
|---|---|
| `verify_bullet_vfx_profiles` | **`BULLET_VFX_PROFILES_OK`**，`samples=84`（改前 71） |
| `verify_bullet_aim_alignment` | **`BULLET_AIM_ALIGNMENT_OK`**，`samples=55` |
| `verify_projectile_enchant_visuals`（附魔回归） | **18189 项 / 7 条失败**，与 2026-12-09 记录的既有状态**同数量、同文案**（「标准弹可见主体来自首属性」×7，属既有主体路由旧断言），**未新增** |

新增第 ⑩ 组「子弹灯预算」断言（`_check_light_budget()`），覆盖：

1. 配置层：`specular == 0`、淡出起点 < 30 m、三档预算单调递增。
2. 逐弹种（8 专属 + 通用 = 9 个 Prefab）往返：默认点亮 → `set_light_budget(false)` 后
   `light_energy_rendered == 0` 且不可见且 `light_budget_active == false`，**同时
   `light_energy` 仍等于声明值**（这两条必须同时成立，否则改动方向就是错的）→ 恢复后重新点亮。
3. **盯真身**：逐弹种断言快照里的 `light_specular == 0` 与 `light_fade_begin == 24`。
   只断言常量会假绿 —— 常量写对了但没设到灯上，是该类最典型的漏改。
4. 池层：造 12 发（> 高档预算 8）→ `_assign_light_budget()` → 点亮数钳到 `min(12, budget)`，
   且被裁发数 == `12 - budget`（不是只少记了一个计数）。
5. **附魔灯**（`_check_enchantment_light_budget()`）：默认 `energy_rendered == 1.15` →
   `set_budget_active(false)` 后渲染能量归零、灯不可见、`energy` 仍 1.15、**节点不离树** →
   恢复后重新点亮；另断言附魔视觉层存在 `set_light_budget` 转发入口（缺它名额就下不到附魔灯）。

**反向对照（三组，均精确变红后复绿）**：

| 破坏点 | 结果 |
|---|---|
| `VfxBulletBody3D._apply_light_state()` 去掉 `_light_budget_active` | 红 **16 条**（8 弹种 × 2：「裁掉名额后渲染能量必须为 0」），`FAIL: 16 failures` |
| `_build_light()` 的 `light_specular` 临时写回 `0.5` | 红 **8 条**（逐弹种「light_specular 必须真的为 0，实测 0.5」），`FAIL: 8 failures` |
| `ProjectileEnchantLight3D._apply_state()` 去掉 `_budget_active` | 红 **2 条**（附魔灯「裁掉名额后渲染能量必须为 0，实测 1.15」+「必须不可见」），`FAIL: 2 failures` —— 精确复现业主发现的漏洞 |

三处恢复后均复跑 `samples=84` 全绿。断言不是恒绿。

## 5. 未执行 / 遗留

- **真实渲染与真机手感未验**。本轮是 headless 逻辑验收，不改观感是设计前提，但
  「35 发同屏时裁到 8 盏、地上光斑变少」到底看不看得出来，必须真机看一次。
  `verify_bullet_vfx_profiles` 不读 viewport 纹理，不能代替。
- **帧时间收益未实测**。文中 0.10~0.16 ms 是像素量级折算，不是实测值。要数字得跑
  `tools/_bullet_first_shot_probe.gd` 那类真渲染探针。
- **预算抖动的滞回未做**。30 Hz 重分配 + 纯距离排序，在"两发距离几乎相同且正好卡在第 8/9 位"
  时理论上会出现灯在最边缘来回切换。本轮未加滞回，也没观测到，记录在此备查。
- **性能档位目前无人切换**：`RuntimePerformanceManager.set_quality_profile()` 正式路径无调用者
  （只有测试调），所以实际生效的永远是 `high` = 8 盏。将来接上 UI 即自动生效。
- **枪口灯不在预算内（刻意）**。`MuzzleLight` 是 energy **5.0**、range 3.5、0.16 s 的
  枪口闪光，同时约 2 盏，是全场最亮的临时灯。它不是"子弹上的灯"，与本次收敛目标不同，
  未纳入。若业主仍觉得亮，应单独议（降 energy 或让预算也管它）。
- 工作区存在**其他会话正在进行的 `FX01-20` 退役改动**（`Dungeon3D.gd:4471` 仍引用已删常量
  `VfxPool3D.FX01_GOO_HIT`），全局编译会因此报错。本轮的专项验收不加载 `Dungeon3D`，
  不受影响；但**全量套件跑不通，非本轮引入**。
