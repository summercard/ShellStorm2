# ShellStorm2 项目长期记忆

> 跨会话硬结论；开发明细见 `.workbuddy/memory/<日期>.md` 与 `docs/v0.1/development/`。

## Git / 工作区
- 当前开发分支是 `0.3`（2026-12-07 从 `0.2` 的最前端 `836197c3c` 切出并推送，跟踪 `origin/0.3`）；`0.2` 转为上一条开发线，`0.1.2` 是旧发布分支，`main` 不用。先确认 `git branch --show-current`，再按 `git -c core.quotePath=false status --porcelain -uall` 看改动；完成以提交为准。
- 远端已有提交时通常按「提交 → fetch → rebase origin/<分支> → push」；但用户明确要求不合并时，不 fetch/rebase，直接从当前 HEAD 建分支并推送。
- `*.import` 是 Godot 重导入产物，不入库；提交用 `git add -A -- . ':(exclude)**/*.import'`，不要用 checkout 洗掉。
- **本机（macOS）没有安装 git-lfs**（无 `git lfs` 命令、无 `filter.lfs.*` 配置），而 `.gitattributes` 要求 `art_source/**/*.blend filter=lfs`。仓库里 `.blend` 存的是 132 字节 LFS 指针；本地工作区却是真实二进制，于是 status 长期显示 11 个 v001 `.blend`「已修改」且无法 checkout 恢复。**不要 `git add` 这些 `.blend`**：没有过滤器时 git 会把 2–5 MB 原始二进制直接写进历史，破坏 LFS 契约。要入库新 `.blend` 源必须在装了 git-lfs 的机器（Windows）上 `git lfs install` 后提交。
- 只 pull 时：先 `git fetch --prune` 比对 `git rev-list --left-right --count HEAD...origin/<分支>`；本地 0 ahead 且远端改动与脏文件无交集就直接 `git merge --ff-only`，`.import` 脏文件保持原样。若被「untracked file would be overwritten」挡住（如 `.gd.uid`），先比对内容：一致就把本地副本挪到 `/tmp` 再合并。
- `.workbuddy/` 除 `tmp/`、`backup/` 外入库；三处技能镜像需逐字一致。修改前备份到 `.workbuddy/backup/<日期>_<主题>/`，备份不入库。
- Windows 推送前动态扫描本机代理端口，用 curl 验证 GitHub 返回 200；不要使用失效的固定代理端口。

## 工具链 / 验收
- Windows Godot：`F:/Godot/4.7.2-stable/...win64_console.exe`；验证一般用 `--headless --path . ... --quit-after 900`，隔离 `APPDATA`/`LOCALAPPDATA`。
- macOS Godot：`/Applications/Godot.app/Contents/MacOS/Godot`（4.7.2），用 `HOME=/tmp/ssverify-home` 隔离 `user://`。官方套件本机**跑不起来**：preflight `sync_runtime_design_data.py --check` 报 projection manifest drift（`data/level_plans/99/level_plan.json` 字节漂移，HEAD 即如此），`verification_workspace.py` 清理时 `st_file_attributes` AttributeError；改为直接跑单个场景。跑完要检查 `project.godot` 是否被自动塞进 `[gui] theme/custom_font`。
- 脚本解析失败可能不退出，必须带 `--quit-after 600`；需要 Autoload 时用场景而非 `--script`。
- 交付前运行 `python3 scripts/check_documentation_contracts.py` 及相关门禁；新增/修改关卡还需读 `docs/v0.1/关卡接入规范.md`、运行 `python3 scripts/check_level_decoupling.py`。
- 怪物刷新图为关卡设计正式附件：查阅先看 `docs/v0.1/design/README.md`，00/01直接打开 `docs/v0.1/design/refs/expedition00/远征关卡00怪物刷新图.html` 或 `docs/v0.1/design/refs/expedition01/远征关卡01怪物刷新图.html`。统一生成器 `scripts/embed_exp01_atlas_images.py` 用 `--level expedition_00` 指定00，省略时默认01；两关共享美术但编成各自独立。制作和更新按《关卡设计与制作流程》§5.3，配置先改权威源，再派生图表；旧 `outputs/` 不是正式入口。
- 账本被表格软件（Excel/WPS）重存后会把《资产主表》查重结果列写成 CSE 数组公式，`verify_ledger_split` 用 `str()` 比对公式文本会整表假红（约 1054 条）；还原成普通公式即可，不要刷基线。
- 运行资产路径不含版本号；版本写在 `art_source/`、清单、台账和 Prefab metadata。交付前运行 `scripts/check_asset_runtime_naming.py`。
- headless 不能验证真实渲染管线；性能结论需真实渲染器。`VfxPool3D.create_unpooled()` 产物必须显式释放。

## 远征03 / 美术
- 墙地砖按本局门位运行时生成；正式 TSCN 负责陈设和作者灯光，禁止运行时删重摆。覆盖测试用 `tools/_exp03_art_coverage_probe`，不要用单个固定 SEED 代替覆盖。
- `SPAWN_GROUND_TOP_MAX_M=0.15` 是公馆地砖覆盖的当前阈值；修改美术后必须连跑 `probe_expedition03_playable`。
- 非 ACTIVE 房间的补充灯不能保留无意义阴影；相关门禁是 `tools/_exp03_shadow_budget_probe.tscn`。

## 运行时经验
- 受击体积应为独立被动 `StaticBody3D`，逐帧跟骨并转发命中，不能挂在敌人 `CharacterBody3D` 上；老碰撞体移出子弹层。层：世界/玩家=1，敌人=3，投射物=4。
- 速度由外推决定的状态直接赋 `velocity.x/z`，不要把当前速度当 steer 目标；朝向用 `move_and_slide()` 后的位置差。
- 动画切段要保留归一化相位并使用 blend；`MANUAL` 下 `play()+seek()` 成对使用，不能每帧重播。
- 材质变体开关只在建材质时设置；灭/淡出优先用能量、颜色、实例透明度。材质缓存需长命持有。
- 往左上状态块加读数走 `Dungeon3D._hud_stat_column`（`PlayerStatColumn`，血条→电芯→…），由容器落位；别在 `$HUD` 下另起绝对锚框的引导卡（2026-11-18 已按业主要求撤除 `TowerCurrentInfoHUD`）。`TowerDescent3D._journey_objective()` 是目标规则真源但不再渲染，两个门禁仍直接调用。
- 系统箭头可见性只有 `PointerPolicy`（autoload）一处裁决，玩法档必须 `CONFINED_HIDDEN`（`HIDDEN`/`CAPTURED` 会让鼠标绝对坐标停更，瞄准死）。**只写 mouse_mode 隐不掉光标**（macOS 内嵌游戏面板下 OS 光标归编辑器窗口，实测读回 4 但箭头仍在）：必须同时 `set_custom_mouse_cursor(16×16 全透明, 全部 17 个 CursorShape)` 并在 UI 出现时还原。世界准星与箭头互斥。新增玩法场景要加入 `PointerPolicy.PROVIDER_GROUP`（`"pointer_cursor_provider"`）并实现 `wants_pointer_cursor()`。

## 已确认结论
- 武装平台静态组件减面优先处理常用俯视机位不易看到的侧底与重复细节；保护顶面拼屏、灯标和轮廓，以坍塌低机位复核外露底架，不整面挖空。
- 近屏挂接以主角为中心，范围比当前地面屏占大一圈；实际镜头做当帧兜底。新普通怪沿用正式表现路由，不另添调度/预热表；门禁、碰撞、导航、灯光、清房不依赖视觉队列。
- 收租人战败事务（2026-11-08）正式专项已通过；旧性能日志中的 UID 警告不代表当前专项失败。
- 远征03真实渲染修复后稳态约 13 ms GPU，剩余长帧主要来自进房 detail/首波刷怪时的同步构建，不是开火。
