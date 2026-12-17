# 远征02 · 破旧医院 3F 门诊层 · S2 带色整房 v004

按 2026-12-17 新增硬性规定重跑组件制作：先 Nano Banana 3 出正交三/四视图 → 核对组件在房间中的比例 → 按三视图建简模 → 整房摆放。

- 主文件 `远征02_破旧医院_3F门诊层_S2_v004.blend`（sha256 见 review.json `blend_sha256`；三场景：`01 整房` / `02 全部组件 01–11` / `03 门组试拼`）
- 三/四视图（Nano Banana 3，2K 21:9，正面/侧面/背面/俯视）：`evidence/S2/threeview/` 6 张 + `manifest.json`（含回执 ID）
  - 06_reception_desk、07_medicine_shelf、02_dispensary_counter、03_waiting_chair_row、04_folding_screen、05_hospital_bed
- 建模依据三视图做的修正（简模）：
  - 候诊椅：扶手改为细钢框 + 环路扶手 + 座椅支撑臂（原粗扶手块）
  - 配药台：开门改到右侧单门向外开 25°；吊柜下加 2 个墙面支架；台上收音机/纸箱/红盖罐/小盒按三视图左右排布
  - 药品架：顶部双瓶移到左上角，加瓶盖
  - 病床：蓝毯边缘加折起的白色床单带
- 比例核对（房间 25×25 m、墙高 12.9 m、门洞 2.2×2.5 m、地砖 5 m）：见 `evidence/S2/scale_check.md`
- 预览：`evidence/S2/renders/01.png`（整房俯瞰）、`02.png`（组件库）、`03.png`（门组）
- 自检：空目录独立重开通过（3 场景/无外链/albedo 打包/UV 无越界/无空网格），三角面 9,144。
- 未做：法线/金属度、GLB/Prefab/正式房间 TSCN、按 L2 房表拼 8 间房、S4 验收。
