# 1405→1440 指针可见性与世界准星互斥（PLAYER-STATE / UI-HUD）

- 业主：「游戏光标和准星同时存在，游戏内感知很糟糕……游戏过程中鼠标光标要隐藏，只有功能 UI 出现时才出来」。
- 根因：`AimCursor` 是摆在鼠标射线上的世界面片、按屏幕像素恒定缩放，投影回屏幕**与系统指针像素级重合**。两者同显一定是「双影」。同日早前的 9×9 圆点光标（`MouseCursorStyle`）只是把双影缩成两点，已拆除（备份 `.workbuddy/backup/2026-11-22_pointer_cursor_policy/`）。
- 定案：新增 autoload `src/core/PointerPolicy.gd` 唯一裁决。玩法档 **`MOUSE_MODE_CONFINED_HIDDEN`**；⛔ `HIDDEN`/`CAPTURED` 都会让 `get_mouse_position()` 停更 ⇒ 瞄准死。翻转时发 `pointer_visibility_changed`，`Player3D` 据此撤/还 `AimCursor`（只撤自己那次隐藏，不覆盖截图脚本 `hide()`）。
- 提供者用**每帧查询**而不是 hold/release：`Dungeon3D`（含塔楼覆盖的设施菜单/电梯/退守/撤离确认）、`BaseWorld3D`（`_active_menu`）、`TrainingRange3D`（组装台/装备树/背包）加入 `PROVIDER_GROUP` + `wants_pointer_cursor()`。旧版 push/pop 漏一次配对指针就永久不回。

## 🔴 返工结论（最值钱的一条，别再踩）

**光写 `Input.mouse_mode = CONFINED_HIDDEN` 不够，必须再把光标图案换成全透明。**
第一轮只做了 mouse_mode，业主回「没有解决问题，进去后系统光标还在」。逐层排查结果：
- `DisplayServer.has_feature(FEATURE_MOUSE)` 在 macOS 为 **true**、`Input.mouse_mode` 读回 **4**、策略判定 `pointer_visible=false` —— 全都对，**箭头照样看得见**。
- 编辑器内嵌游戏面板里 OS 光标归**编辑器窗口**所有，改本进程 mouse_mode 对它无效。
- 决定性实验（`screencapture -x -C` + 真实窗口）：
  - 图案换 32×32 红块 + `mouse_mode=VISIBLE` → 截图里箭头变**红块** ⇒ 换图案生效。
  - 图案换全透明 + `mouse_mode=VISIBLE` → 同位置**彻底无光标** ⇒ 图案路单独足够。
  - 策略正常运行 → 截图**无光标 + 准星仍在**，日志 `pointer_visible=false blank=true mouse_mode=4 crosshair=true`。
- 实现：`Input.set_custom_mouse_cursor(16×16 全透明, 全部 17 个 CursorShape)`，UI 出现时传 `null` 还原。
  - **必须覆盖 0…16 全部形状**：只设 ARROW 时，鼠标停在按钮上会变 POINTING_HAND 并冒系统图案。
  - **贴图用 16×16 不要 1×1**：个别 `NSCursor` 实现拒绝过小位图并静默回落系统箭头。
  - ARROW 指针尖在宿主(0,0)，全透明贴图 hotspot 因此无影响。

## 其它必记细节

- `wants_pointer_cursor()` 是**纯策略**（无头可断言），运行时生效值另由 `has_feature(FEATURE_MOUSE)` 门控，否则无头截图用例会被撤掉准星。
- 准星认领标志必须写 `_aim_cursor_hidden_by_pointer = aim_cursor.visible`（写成 `not visible` 会永远不复原）。
- 焦点处理**单向**：失焦标记只由失焦通知置位，`has_focus()` 只用于清回。若用 `has_focus()==false` 判失焦，内嵌面板/无边框全屏可能恒 false ⇒ 光标永久可见。
- `NOTIFICATION_VISIBILITY_CHANGED` 属于 `CanvasItem`，写在裸 `Node` 上会整脚本 Parse Error、autoload 静默失效 —— 只能用 `NOTIFICATION_WM_WINDOW_FOCUS_IN`。
- 窗口重建会丢自定义图案：`WM_WINDOW_FOCUS_IN` 里要先把 `_cursor_image_blank` 打回 false 再 refresh，否则幂等早退补不回来。
- 排查开关 `SS_POINTER_DEBUG=1`：翻转时打印 `pointer_visible / mouse_mode / providers / focus_lost`。

## 门禁 & 环境

- `verify_pointer_cursor_flow`（`core_scenes`）→ `POINTER_CURSOR_FLOW_OK samples=25` exit 0（含「透明图案兜底存在且覆盖 17 形状」结构哨兵）。`verify_crosshair_billboard` / `verify_bullet_aim_alignment` / `verify_3d_vision_input_flow` / `verify_pause_menu_training_range_entry` / `verify_main_story_navigation` 全绿。
- 既有红（stash 对照证明与本轮无关）：`verify_base_world_flow` 5 项、`verify_unified_player_interaction_flow`（99F 下端门）；`verify_pause_expedition99` 需窗口化引擎。
- **官方套件本机起不来**：preflight `sync_runtime_design_data.py --check` 报 `projection manifest drift`（HEAD 即如此），`verification_workspace.py` 清理时 `st_file_attributes` AttributeError（macOS）。绕行：`HOME=/tmp/ssverify-home Godot --headless --path . res://tests/...`。
- 真窗口截图取证可用：`screencapture -x -C -R x,y,w,h out.png`（含光标）；游戏窗口坐标取 `DisplayServer.window_get_position()/window_get_size()`，并先 `DisplayServer.window_move_to_foreground()`，否则截到编辑器。
- 跑 Godot 会顺手把 `[gui] theme/custom_font` 写进 `project.godot`，提交前必须撤掉该 hunk。
- 改了 autoload ⇒ 必须重启 Godot 编辑器；未重启时 `Dungeon3D.gd` 会因 `PointerPolicy` 未声明直接解析失败。

## 🔴 第三轮重做（15:15 后）：源头简化

旧 `PointerPolicy` 的问题是把系统光标当作「玩法状态机」管理：mouse_mode、焦点标记、暂停兜底、场景 provider、启动页特殊标记和多处手工同步，任何一个生命周期不同步都会再冒箭头或让按钮点不到。

改为 `GameCursor` 单一原则：
- 启动时一次性将 17 种系统光标图案替换为 16×16 全透明贴图，之后**永远不改 `Input.mouse_mode`**；绝对鼠标坐标始终可用。
- 每帧从场景树自动探测可见交互控件（Button、输入框、滑块、列表、连接了 `gui_input` 的自定义控件）；探测到才还原系统图案，消失即重新透明。
- 只保留两个组：`game_cursor_ignore`（玩法 HUD 整体忽略）和 `game_cursor_force`（未来特殊 UI 逃生口）。删除 PointerPolicy、场景 provider 和启动页特殊标记。
- `Player3D` 只订阅 `GameCursor.ui_cursor_active_changed`，保证 UI 光标和世界准星严格互斥。
- 新门禁 `verify_pointer_cursor_flow`：`POINTER_CURSOR_FLOW_OK`，samples=21；核心回归 `verify_crosshair_billboard`、`verify_bullet_aim_alignment`、`verify_3d_vision_input_flow`、`verify_pause_menu_training_range_entry` 全绿。

## 🔴 第二轮返工 2（14:37 后）：完整启动链路实测抓到的真遗漏

业主：「为什么不能测试？我引擎都开着」—— 对，`run/window_placement/game_embed_mode = 0`（独立窗口），完全可以自测。
做法：`screencapture -x -C -R x,y,w,h` 连系统光标一起截，这是唯一可靠的判据（读 `Input.mouse_mode` 会给出误导性的"正确答案"）。

- 真实启动（`run/main_scene`）连跑三轮，抓到 **开场影片页挂着一个系统箭头**：
  日志 `opening=true` 但 `pointer_visible=true`。根因是 `is_main_entry_input_locked()`
  把「主页面」和「开场影片」混成一个判断，而影片只认键盘（`SKIP_HINT_TEXT="按任意键跳过"`）。
- 修法：`Dungeon3D` 抽出 `_main_entry_has_clickable_ui()`；`TowerDescent3D` 覆写为
  「入口锁成立 **且不是** `is_opening_movie_active()`」；`PointerPolicy._is_pointerless_shell()`
  认 `pointer_less_shell` 标记 + `opening_movie_overlay` 组；`StartupLoadingScreen` 打标记、
  `OpeningMovieScreen3D` 入组。
- 🔴 **测启动链路时不要用 `--path . 某场景.tscn`**：那样探针自己就是 `current_scene`，
  游戏根本没走启动流程（我第一次的"完整启动"其实测的是探针）。必须 `--path .` 不带场景。
- 删存档强制新档：`rm -rf "/tmp/ssverify-home/Library/Application Support/Godot/app_userdata/弹壳风暴2"`。
- WorkBuddy 窗口常挡在最前 ⇒ 每次截图前先 `DisplayServer.window_move_to_foreground()`；
  AppleScript 置前在本机是权限违例（-10004），别依赖它。
- 最终对照（同一位置裁剪）：玩法态 = 只有准星、无箭头；暂停态 = 有黑色箭头、无准星。
