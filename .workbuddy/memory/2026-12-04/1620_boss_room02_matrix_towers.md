# Boss房02 六座凸出塔也漏搬了（第三轮）

日期：2026-12-04 16:20
分支：`0.2`　提交：`80d73da16`

## 结论

上一轮「矩阵墙北移 9.9 m」只按 slug 前缀 `matrix_` 筛选，漏了同一面墙上的
六座 `后方矩阵凸出塔_*`（slug 是 `compute_tower_tall` ×4 / `compute_tower_stepped` ×2）。
它们从井底升到甲板上方 10.6~11.1 m，塔身南面 -38.48 / -38.83，屏组后撤到位 -42.42，
实际穿入 **3.94 m**。本轮 origin.z 各 -9.9（与墙同位移），-41.1 → -51.0、-41.8 → -51.7。

净空仍是 5.677（最靠南的是横向桥架 -48.10，不是塔），但塔回到墙里去了。

## 踩到的坑

1. **探针在 `_init` 里量 `global_transform` 全是局部值**：`_init` 阶段节点还没进树，
   transform 不累积，导致我第一次扫「后撤通道」只看到地面和天花板两块整板，
   差点得出「通道是空的」的错误结论。正确写法：`add_child` 之后
   `_boot.call_deferred()` → `await process_frame` 再量。
2. **守卫按 slug 白名单写会漏人**：`matrix_*` 只覆盖舱体/桥架/井底延伸，
   机柜塔用的是 `compute_tower_*`。改成 `slug.begins_with("matrix_") or
   name.begins_with("后方矩阵凸出塔")`。判断「哪批东西属于同一面墙」不能只看 slug。
3. 判断判别力要真的把对象放回去跑一遍：塔回原位 147 checks / **8** failures
   （净空断言 FAIL），塔北移 147 / **7**。7 项历史红项逐字不变。
4. 过场视频的机位会随房间外壳深度变化：`v4`（墙 -125）与 `v5`（墙 -70）同一帧号
   画面差很大，不能直接对比构图，只能各自看内容。

## 交付物

- 视频：`outputs/2026-12-04_boss_phase2_movie_v5/boss_phase2_takeover_v5.mp4`
  （1280×720 / 30 fps / 29.27 s / 3.5 MB，含音效）
- 记录：`docs/v0.1/development/2026-12-04_boss_room02_matrix_towers.md`
