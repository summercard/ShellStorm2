# 怪物刷新图纳入关卡设计文档（2026-12-09）

归属：`WORLD-PLAN` / `ENCOUNTER-EVENT`；工程 `0.1.0`，工作区基线 `534541ab`。本轮是设计文档及只读出图链维护，不新增玩法机制，不提升整关验收状态。

## 1. 正式入口与维护约定

- [远征关卡01怪物刷新图](../design/refs/expedition01/远征关卡01怪物刷新图.html) 是唯一正式查阅网页，与原平面图集同级。
- [关卡设计与制作流程 §5.3](../design/关卡设计与制作流程.md#53-怪物刷新图制作与归档规范) 定义真实顶视底图、坐标投影、批注反算、图例、命名、资料归档、数据同步和更新门禁。[远征关卡01设计](../design/远征关卡01设计.md) 首页及 §4.5.0.1 提供总入口、逐房链接、附件与生成命令。设计区索引、功能索引、关卡接入规范、触发器刷怪设计及项目开发约定同步导航。
- 同级 [spawn_atlas/floor_00](../design/refs/expedition01/spawn_atlas/floor_00/) 保存 13 张无标注 PNG、13 张高清标注 JPG、`capture_manifest.json` 和 `spawn_summary.json`。文件名用稳定房号，网页图表及图片内嵌，可离线阅读。附件目录有 `.gdignore`，现有发行预设排除 `docs/*`。
- 原 `outputs/exp01_spawn_atlas.html` 与手绘入口只保留跳转；本关旧版网页及过程资料共 35 个文件移存或备份至 `ShellStorm2-backup/2026-12-09_exp01_spawn_atlas_documents/original_tree/outputs/`，逐文件 SHA-256 核对一致。其他输出目录未清理。

## 2. 已确认内容的源投影闭合

核对发现 12-04 的六房批注改动已经存在于运行投影，但权威楼层源仍为旧稿。本轮对照逐房差异，将已确认的 `room_01` 盒位/新增盒、`room_05` 盒位，以及 `room_03/04/06/09` 的触发区回填权威源，并仅更新该楼层的投影清单项。原运行 `floor_00.json` 字节未变，SHA-256 为 `a38ae46e336cc5c5d34bae0a57e36ac2e2759d63161eb01e6629369d73e202e1`，现与权威源一致。未修改关卡实际编成、房间场景、共享盒资产、其它关卡或奖励数据。

正式图鉴只读本关权威楼层、引用的刷怪盒与相关强化配置。图和表统一派生，有效数量包含原有倍率、增量及实例覆盖；随机区间、模板数量和存活上限分别呈现。对旧图部分房间的美术帧与端口帧不一致问题，按端口声明、场景标记或安全屋实际门墙槽位配准后重拍，保留实际配置。部分声明区域（如 06 房）与可见铺砖不完全重合，保留原值并在主设计记录后续实际走位核对要求；不能以顶视图证明安全落点或必经触发。

## 3. 可复现命令

工程根目录执行：

```bash
# 编成变化、底图未变化：刷新正式标注、数据摘要和网页。
python scripts/embed_exp01_atlas_images.py
# 场景或几何变化：重新捕获真实渲染底图。
python scripts/embed_exp01_atlas_images.py --capture --godot "C:/Godot/Godot_v4.7.2-stable_win64_console.exe"
# 只读一致性检查。
python scripts/embed_exp01_atlas_images.py --check
```

辅助模块为 `scripts/capture_exp01_room_topdown.gd`、`scripts/bake_exp01_spawn_overlay.py`；旧 `strip_inline_boxes.py` 退役。生成过程使用工程外 `workspace_paths` 暂存，隔离档案，成功候选才替换正式文件。修改前副本位于上述备份批次的 `before_edits/`，按文件比对回滚，不整体覆盖并行改动。

## 4. 本轮验证及遗留

| 项目 | 实际结果 |
|---|---|
| 真实顶视捕获 | Godot 4.7.2；首轮 12/13，09 房因端口容器混有灯节点而拒绝配准；按 Marker3D 筛选修正后 13/13，退出 0，最终日志非预期 ERROR 0 |
| 正式图鉴构建与只读检查 | `SPAWN_ATLAS_BUILD_OK` / `SPAWN_ATLAS_CHECK_OK`，均退出 0；复用底图重新构建后再检查通过 |
| 文件与链接 | 13 个房间锚点、14 个页内链接、31 个相对附件/文档链接，坏链 0；13 张底图及 13 张标注图均可读取，内嵌数据与摘要对照通过 |
| 负向校验 | 底图哈希不符被按预期拒绝；普通条目有效数量区间和身份条目不参与倍率增量核对通过 |
| 浏览器 | 正式 HTML 离线打开，01 房直达，底图及数据表正常显示；预览截图保存在工程外验证目录 |
| 关卡解耦 / 运行资产命名 / `git diff --check` | 退出 0；保留既有资产命名欠账 |
| 文档契约 | 退出 1，原有 7 条断链，本轮新增链接无坏链 |
| 全局投影 | 退出 1，剩余原有 00、01、03 三处 `level_plan.json` 漂移；本关 `floor_00.json` 漂移已消除 |
| `verify_exp01_room01_spawn` | 隔离运行返回 0 并输出 `plan: valid=true fallback=false rooms=13` 和 PASS，但并行修改中的 `Projectile3D.gd` 有未声明字段 `_enemy_graze_sphere`，共 7 条非预期编译/加载错误；不计作干净运行通过 |

捕获和构建日志：工程外 `ShellStorm2-work/outputs/expedition01_spawn_atlas/build_mimt14cu/` 及 `build_errwhvg7/`。离线预览和补充回归日志：`ShellStorm2-work/verification/2026-12-09_exp01_spawn_atlas/`。

本轮完成的是关卡设计附件、制作规范、可复现出图及对应源投影闭合。其它投影差异、并行代码编译、整关真人通行/触发/实到与全量回归仍另行核验，不由图鉴验收代签。