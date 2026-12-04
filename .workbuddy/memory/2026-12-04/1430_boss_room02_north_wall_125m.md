# Boss 房02 北墙二轮加深到 -125 与二阶段过场录制（2026-12-04 14:30）

口径：业主看过 -95 的实际场景后仍嫌不够，再退 30 m 到 **-125**，围护整套跟进；并要一段二阶段过场视频。

落点：仍是 `expedition_01/f00_boss_static_layout.tscn` —— `外壳_后墙` -95→-125；
依 `Bay9` 复制 `Bay10…Bay15`（-97.5…-122.5），封口 9 段 414 件 → **15 段 690 件**；
`RoofSection2` 移到 z=-97.5、遮光盒 (80,0.4,55)、视觉 z 向 ×11；两关 curtain bounds → -125/175。节点 452→728。
净空 52.18 → **82.18 m**（屏组后撤后最北面 -42.42，墙内表面 -124.6）。

验收：专项北墙局部 -72.5→-102.5、侧墙射线 9→15 条 → `159 checks / 7 failures`，
7 项与上一轮基线逐字相同（增援源、环绕取景、宝箱 5 项）。

录制：新增 `tools/_boss_phase2_takeover_record.gd/.tscn`，走正式 `nar_main_032_platform_takeover`
（`monitor_defeated()` 触发）。`--write-movie ×.png --fixed-fps 30` 出 890 张、起播帧 10、
878 帧 → ffmpeg 合成 29.3 s / 720p / 带 `takeover.wav` 音轨。

坑：
- **录制上限不能按墙钟**：PNG 写盘让真实帧率掉到个位数，60 s 墙钟只录到 11.8 s 逻辑；改成按逻辑帧（`MAX_SECONDS × 30`）。
- **不经 `active_id()` 收尾会录到下一段**：TAKEOVER 收口后 Boss 房消费链会续播别的剧情，`is_playing()` 仍为 true。
- `Engine.get_frames_drawn()` 就是 Movie Maker 的帧序号，起播帧可直接用来裁黑屏。
- 中文字幕在成片里是方块：项目没有 CJK 字体（`assets/ui/fonts/` 只有 DSEG7），`DialogueUI` 用默认字体，正式游戏同现状，未顺手改。
- 环境里 `rm -rf outputs/...` 会被安全策略拦（>50 文件需确认），录制产物换新目录名，不删旧目录。
- 本机 bash `grep` 对仓库内文件常返回空，用 Grep 工具或 python。
- `git push` 偶发 `CONNECT tunnel failed, response 502`，原样重试一次即成功。
