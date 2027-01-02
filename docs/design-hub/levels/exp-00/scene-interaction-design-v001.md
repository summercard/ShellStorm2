# 远征00｜场景组件交互与分级破坏设计 V001

基于沙盘 V035。仅设计提案，不改正式游戏、不覆盖V035。按预制体种类算：**7种现有正式家具 + 1种新增沙盘矩阵机柜，共8种**。独立设施另登记，不按摆放数量计数。

## 远征03已有能力
- 易碎小件：陶瓷碎片、长条木板、纸页；至多5块、方向飞散与落地保留、接触/命中触发。小件原定10%掉1–10金币；EXP00的装甲大件不自动继承。
- 书柜受击弹性抖动、掉书、耐久或连击导致倒塌；盆栽单次耐久耗尽碎裂。
- 台灯爆裂燃烧5秒；桌面物品随家具受击晃动，连击震落，灯光随损坏关闭。
- 来源：docs/v0.1/design/场景可交互低模物件设计.md；后续实现沿用既有状态账，禁止复制一套正式玩法。

## 8 类预制体

### 墙边能源管线（conduit）
- 原型：assets/art/environments/tower_zones/expedition/runtime/vault/conduit/env_vault_conduit_root_top3d.tscn
- 三级：完整通电 → 外壳凹陷、短促电弧 → 局部断裂、熄灭
- 功能：破坏后切断本段供能；漏电短时区域警示，随后失效。墙体及后续主路保持完整。
- 复用机制：r9 台灯：一次触发、定时危险区、恢复不重复触发
- 边界：仅可损管段，关键供能线不可断；不产生金币

### 矩阵服务器机柜（NEW_server_matrix_rack）
- 原型：V035新增沙盘示意，正式预制体待评审
- 三级：连续机柜、状态灯亮 → 面板脱落、故障闪烁、虚拟电线弹出 → 单柜烧毁，框架与相邻机柜保留
- 功能：局部电弧陷阱先预警后短时触发；故障柜可被玩家提前关闭；避免多柜无边界连锁。
- 复用机制：r9 灯具危险区、r8 分段状态
- 边界：04A现有电线与服务器演出保留；只表现局部, 不堵5米主通道

### 储物柜（locker_bank）
- 原型：assets/art/environments/tower_zones/expedition/runtime/vault/locker_bank/env_vault_locker_bank_root_top3d.tscn
- 三级：柜门关闭 → 柜门弯折、局部打开 → 柜门脱落，柜体残留
- 功能：打开/击开柜门可查看内部；残余柜体继续作掩体；非任务柜可选少量补给，默认无奖励。
- 复用机制：r8 家具逐次晃动/耐久，r9 震落内容物
- 边界：禁止铲除所有掩体；非任务柜才可启用补给

### 数据库核心（data_core）
- 原型：assets/art/environments/tower_zones/expedition/runtime/vault/data_core/env_vault_data_core_root_top3d.tscn
- 三级：正常运行 → 外部护板受损、屏幕闪烁 → 护板破裂、非关键显示与局部能量停止
- 功能：关闭局部监控/联动的设计提案；主线数据库保留核心机能；仅装饰模块可完全损坏。
- 复用机制：r8 耐久、r9 切断附属灯光
- 边界：主线数据/主人留言不可破坏或跳过

### 货架（cargo_rack）
- 原型：assets/art/environments/tower_zones/expedition/runtime/vault/cargo_rack/env_vault_cargo_rack_root_top3d.tscn
- 三级：货架竖立 → 承载物震落、框架摇晃 → 货架翻倒形成低矮残骸
- 功能：参考公馆书架，连续受击震落物件；倒地留下低掩体，谨慎允许一次范围碰撞反馈；残骸不能挡门。
- 复用机制：r8 书架两次掉物、10次连击/耐久耗尽倒塌、0.85秒翻倒（参考非定案数值）
- 边界：先核实支撑物与安全倒向；不穿墙、不封主路

### 装甲储物箱（armored_bin）
- 原型：assets/art/environments/tower_zones/expedition/runtime/vault/armored_bin/env_vault_armored_bin_root_top3d.tscn
- 三级：闭合 → 外壳凹陷、盖板松脱 → 开盖或局部破裂，箱身保留
- 功能：可掩护，破坏后减少遮挡高度；只开放非关键容器内的小型补给；单次奖励。
- 复用机制：r8 分级耐久、r9 内容物掉落
- 边界：与30个正式宝箱分别记账，不重复出货

### 机械臂（robot_arm）
- 原型：assets/art/environments/tower_zones/expedition/runtime/vault/robot_arm/env_vault_robot_arm_root_top3d.tscn
- 三级：运行 → 关节故障、局部抖动 → 垂落锁止，端头零件散落
- 功能：局部环境互动：可暂时阻断危险扫动（若该臂原有危险）；本体残留，安全臂无伤害。
- 复用机制：r8 受击摇晃、r9 支撑物掉落
- 边界：虚拟游戏机关，不影响现有通门与剧情

### 装甲货箱（armored_crate）
- 原型：assets/art/environments/tower_zones/expedition/runtime/vault/armored_crate/env_vault_armored_crate_root_top3d.tscn
- 三级：完整货箱 → 外板凹陷、有裂纹 → 面板脱开，金属碎片和底座留存
- 功能：失去部分掩体功能；普通货箱可作为一次性可破坏搜刮点；掉落概率和经济另做审批。
- 复用机制：小件材质碎片差异、r8 耐久
- 边界：掉落默认禁用，防止与主线宝箱奖励叠加

## 独立功能设施（非家具原型）
- treasure chest：原有30个宝箱点原机制；不因破坏重复发奖
- message screen：06B叙事屏仅在演出后允许非关键面板表现损坏，主人留言不受影响
- white lights：08A按V034只灭灯不毁桥；侧机房爆炸保持独立
- bridge virtual tower：05已有虚拟演出，不改
- doors / stairs / walls / main bridge：核心结构不可被此机制破坏

## 状态与验收
- 结构化数据：scene-interaction-design-v001.json。
- 所有摆件复用各自类型定义，实例ID单独持有状态。
- 阈值、经济、伤害仍是待校准设计，不改正式数据。
- 各类型完整/受损/破坏视觉不同
- 可选择单件并重复观察各阶段
- 残骸状态与功能一致；断电、掩体、内容物、危险区明确
- 预演回放幂等；不重复奖励；无剧情锁死
- 将来正式游戏专项验证，当前只做沙盘设计

图鉴为实际原型与设计态对照（非正式破损资产）。