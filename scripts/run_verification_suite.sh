#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project_root="$(cd "${script_dir}/.." && pwd)"
godot_bin="${GODOT_BIN:-godot}"
# Windows Store aliases may resolve to an unrelated embedded Python.
python_bin="${PYTHON_BIN:-}"
if [[ -z "$python_bin" ]]; then
  for candidate in python3 python; do
    if "$candidate" -c 'import sys, pathlib; sys.exit(sys.version_info < (3, 12))' >/dev/null 2>&1; then
      python_bin="$candidate"
      break
    fi
  done
fi
if [[ -z "$python_bin" ]]; then
  echo 'Set PYTHON_BIN to a working Python 3.12+ interpreter' >&2
  exit 2
fi
suite="${1:-smoke}"
aggregate_mode=false
# 临时工作区基址：默认落在工程外的 ShellStorm2-work/verification。
# 每轮套件会在这里整份复制主工程的 .godot/imported 缓存（seed_isolated_import_cache），
# 单轮约 5 GB。落在 %TEMP% 上时，被强杀留下的残留会把系统盘写满
# （2026-09-29 实测：%LOCALAPPDATA%\Temp 堆了 9 个残留 = 32.7 GB，C: 只剩 1.55 GB）。
# 可用 SHELLSTORM_VERIFY_TMP_BASE 覆盖；父目录不存在时 mktemp 会失败，故先 mkdir。
verification_tmp_base="${SHELLSTORM_VERIFY_TMP_BASE:-${project_root}/../ShellStorm2-work/verification}"
mkdir -p "${verification_tmp_base}"
export SHELLSTORM_VERIFICATION_OUTPUT="${SHELLSTORM_VERIFICATION_OUTPUT:-${project_root}/../ShellStorm2-work/verification/visual}"
verification_tmp_root="$(mktemp -d "${verification_tmp_base}/shellstorm-verification.XXXXXX")"

# Windows / Git Bash：Godot 是原生 exe，只认 Windows 路径。MSYS 的虚拟路径
# （/tmp/...、/i/...）传给它会被判成 "Invalid project path" 并直接中止，
# 而 python3 也会把 /i/... 解析成 I:\i\...。能拿到 cygpath 时统一转成
# drive-letter 形式（I:/...），MSYS 与原生 exe 都能接受。
# 在 macOS/Linux 上 cygpath 不存在，本段整体跳过，行为与原来完全一致。
if command -v cygpath >/dev/null 2>&1; then
  project_root="$(cygpath -m "${project_root}")"
  verification_tmp_root="$(cygpath -m "${verification_tmp_root}")"
  verification_tmp_base="$(cygpath -m "${verification_tmp_base}")"
fi

# Windows Godot reads APPDATA before Autoload startup. Keep both the native
# profile roots and the fate-pickup probe's expected user-data root outside the
# project so a verification run cannot touch the developer profile.
if [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* || "$(uname -s)" == CYGWIN* ]]; then
  verification_appdata_root="${verification_tmp_root}/appdata"
  verification_localappdata_root="${verification_tmp_root}/localappdata"
  mkdir -p "${verification_appdata_root}" "${verification_localappdata_root}"
  export APPDATA="${verification_appdata_root}"
  export LOCALAPPDATA="${verification_localappdata_root}"
fi

isolated_project_root="${verification_tmp_root}/project"
verification_log_dir="${verification_tmp_root}/logs"
verification_user_dir_name="ShellStorm2Verification_$$_$(date +%s)"
export FATE_PICKUP_APPDATA="${APPDATA:-${verification_tmp_root}/appdata}"
export FATE_PICKUP_PROBE_DIR="${verification_tmp_root}/fate_pickup"
verification_user_dir_names=("${verification_user_dir_name}")
verification_scene_sequence=0

# 启动自清：套件被 watchdog 强杀时 EXIT trap 不触发，整份工作区（每轮约 5 GB）会留在
# 盘上。这里在开工前先扫掉**陈旧**残留（默认 6 小时以上，避免误删并行实例的工作区），
# 让「跑一轮漏一个」不再累积。只清 shellstorm-verification.*，护栏详见同目录
# verification_workspace.py（清理时仅移除链接本身，不遍历链接目标）。
"$python_bin" "${script_dir}/verification_workspace.py" stale "${verification_tmp_base}"

mkdir -p "${isolated_project_root}" "${verification_log_dir}"

seed_isolated_import_cache() {
  local source_cache="${project_root}/.godot"
  local target_cache="${isolated_project_root}/.godot"
  local cache_entry
  [[ -d "${source_cache}/imported" ]] || return 0
  mkdir -p "${target_cache}"
  for cache_entry in .gdignore global_script_class_cache.cfg uid_cache.bin imported; do
    [[ -e "${source_cache}/${cache_entry}" ]] || continue
    if [[ "$(uname -s)" == "Darwin" ]]; then
      cp -cR "${source_cache}/${cache_entry}" "${target_cache}/"
    elif cp -a --reflink=auto "${source_cache}/${cache_entry}" "${target_cache}/" 2>/dev/null; then
      :
    else
      cp -a "${source_cache}/${cache_entry}" "${target_cache}/"
    fi
  done
}

# Early failures must also remove the workspace. Windows uses native junctions,
# never Git Bash's directory-copy fallback; cleanup removes links without traversal.
trap '"$python_bin" "${script_dir}/verification_workspace.py" cleanup "${verification_tmp_root}"' EXIT
"$python_bin" "${script_dir}/verification_workspace.py" create "${verification_tmp_root}"
seed_isolated_import_cache
if [[ "${SHELLSTORM_VERIFICATION_FORCE_COLD_CLASS_CACHE:-0}" == "1" ]]; then
  rm -f "${isolated_project_root}/.godot/global_script_class_cache.cfg"
fi
write_isolated_project_settings() {
  local isolated_name="$1"
  awk -v isolated_name="${isolated_name}" '
  /^\[application\]$/ {
    print
    print "config/use_custom_user_dir=true"
    print "config/custom_user_dir_name=\"" isolated_name "\""
    next
  }
  { print }
  ' "${project_root}/project.godot" > "${isolated_project_root}/project.godot"
}
write_isolated_project_settings "${verification_user_dir_name}"
export SHELLSTORM_VERIFICATION_USER_DIR_NAME="${verification_user_dir_name}"
if ! "$python_bin" "${project_root}/scripts/export_monster_drop_table.py" --check; then
  printf 'MONSTER_DROP_TABLE_DRIFT_FAILED\n' >&2
  exit 2
fi
if ! "$python_bin" "${project_root}/scripts/sync_runtime_design_data.py" --check; then
  printf 'RUNTIME_DESIGN_DATA_PROJECTION_FAILED\n' >&2
  exit 2
fi
# 白盒房间契约：文本自洽 + EGT 房型谱齐全。纯标准库、秒级，放在 preflight 里
# 让「手改 TSCN 忘了重跑生成器」在套件第一分钟就红，而不是等场景跑到一半。
if ! "$python_bin" "${project_root}/scripts/check_expedition03_room_layouts.py" > /dev/null; then
  "$python_bin" "${project_root}/scripts/check_expedition03_room_layouts.py" >&2
  printf 'EXPEDITION03_ROOM_LAYOUTS_FAILED\n' >&2
  exit 2
fi
if ! "$python_bin" "${project_root}/scripts/check_egt_room_types.py" > /dev/null; then
  "$python_bin" "${project_root}/scripts/check_egt_room_types.py" >&2
  printf 'EGT_ROOM_TYPES_FAILED\n' >&2
  exit 2
fi
verification_import_log="${verification_log_dir}/project_import.log"
if ! "${godot_bin}" --headless --path "${isolated_project_root}" --fixed-fps 1000 --max-fps 0 --import \
  >"${verification_import_log}" 2>&1; then
  cat "${verification_import_log}"
  printf 'VERIFICATION_IMPORT_FAILED\n' >&2
  exit 2
fi
if ! "$python_bin" "${project_root}/scripts/check_verification_log.py" \
  "${verification_import_log}" /dev/null; then
  cat "${verification_import_log}"
  printf 'VERIFICATION_IMPORT_LOG_FAILED\n' >&2
  exit 3
fi
if [[ ! -d "${isolated_project_root}/.godot" || -L "${isolated_project_root}/.godot" ]]; then
  printf 'VERIFICATION_CACHE_ISOLATION_FAILED path=%s\n' \
    "${isolated_project_root}/.godot" >&2
  exit 2
fi
export SHELLSTORM_VERIFICATION_CACHE_ISOLATED="1"
test_timeout_seconds="${GODOT_TEST_TIMEOUT_SECONDS:-180}"
if [[ "${suite}" == "soak" && -z "${GODOT_TEST_TIMEOUT_SECONDS+x}" ]]; then
	test_timeout_seconds=3700
fi
active_godot_pid=""
active_watchdog_pid=""

cleanup_active_test() {
  if [[ -n "${active_watchdog_pid}" ]] && kill -0 "${active_watchdog_pid}" 2>/dev/null; then
    kill -TERM "${active_watchdog_pid}" 2>/dev/null || true
    wait "${active_watchdog_pid}" 2>/dev/null || true
  fi
  active_watchdog_pid=""
  if [[ -n "${active_godot_pid}" ]] && kill -0 "${active_godot_pid}" 2>/dev/null; then
    kill -TERM "${active_godot_pid}" 2>/dev/null || true
    wait "${active_godot_pid}" 2>/dev/null || true
  fi
  active_godot_pid=""
}

cleanup_verification_workspace() {
  cleanup_active_test
  # rm 失败不能中断清理流程（set -e 下裸 rm 会中止 trap）；失败由下面的断言兜住。
  "$python_bin" "${script_dir}/verification_workspace.py" cleanup "${verification_tmp_root}" || true
  local isolated_name
  for isolated_name in "${verification_user_dir_names[@]}"; do
    rm -rf "${HOME}/Library/Application Support/Godot/app_userdata/${isolated_name}"
    rm -rf "${HOME}/.local/share/godot/app_userdata/${isolated_name}"
    # Windows：Godot 把自定义用户目录落在 %APPDATA%\Godot\app_userdata 下。
    if [[ -n "${APPDATA:-}" ]]; then
      rm -rf "${APPDATA}/Godot/app_userdata/${isolated_name}"
    fi
  done
}

# 会失败的断言：EXIT trap 必须真的把本轮工作区删掉。删不掉通常意味着 Godot 还占着
# 文件 —— 那正是「每轮无声吃掉 5 GB」的前兆。宁可让套件红着退出，也不要让它静默堆积。
assert_workspace_removed() {
  if [[ -e "${verification_tmp_root}" ]]; then
    echo "[verify] FAIL: 临时工作区未被清理，仍在盘上：${verification_tmp_root}" >&2
    echo "[verify]       手动清理：python scripts/purge_stale_verification_workspaces.py --all" >&2
    exit 1
  fi
}

trap 'cleanup_verification_workspace; assert_workspace_removed' EXIT
trap 'cleanup_verification_workspace; exit 130' INT
trap 'cleanup_verification_workspace; exit 143' TERM

smoke_scenes=(
  verify_3d_only_project_structure
  verify_player3d_avatar_bounds
  verify_tower_grid_component_alignment
  verify_tower_level_blocks
  verify_tower_lighting_wall_combat_regressions
  verify_full_3d_game_flow
)

core_scenes=(
  verify_base_generator_power
  verify_damage_number_style_flow
  verify_grid_inventory_layout
  verify_hologram_unlock
  verify_player3d_directional_motion
  verify_player3d_firing_motion
  verify_weapon_fire_feedback
  verify_pistol_burst
  verify_player3d_weapon_switch
  verify_player3d_aim_beam
  verify_player3d_reload_motion
  verify_base99_radio_sound
  verify_base99_swivel_chairs
  verify_environment_bird_flocks
  verify_expedition01_spawn_ramp
  # 2026-12-07 面罩玻璃反光层：叠层结构 / 与表情材质解耦 / 通道写入。
  verify_mask_glass_reflection
  # 2026-12-07 97F 可达性：98F 北破口 → 井道 → 97F 附楼。防「误判为打不到」重演。
  verify_floor97_access
  # 2026-12-09 归航入账（RUN-BANK）：滚动时长/取值逐点、回执读即消费、
  # 回执不落盘 + 盖章晚于写盘 + 滚动不被刷新覆盖的三条源码门禁。
  verify_coin_bank_roll
  verify_expedition_resume_entry
  verify_player3d_melee_motion
  verify_player3d_melee_styles
  verify_pushable_base_chairs
  verify_monitor_boss_flow
  "${smoke_scenes[@]}"
  verify_floor_plan_generator
  verify_level_plan_design_source
  verify_reward_service_flow
  verify_chest_reward_service
  verify_expedition01_room_guarantee
  verify_reward_ground_handoff
  verify_run_merchant_transaction
  verify_run_merchant_integration
  verify_room_graph_persistence_services
  verify_verification_runner_contract
  verify_hud_presenter_3d
  # 2026-11-10：玩家血条四件战斗反馈（底纹槽 / 回血补条 / 受击震动 / 翻滚冷却环）。
  # 判据是叠放次序、空槽真源唯一、震动衰减与精确复位、补条不改真值、冷却比例来自
  # `Player3D.dash_cooldown_changed`。像素观感（够不够暗、够不够显眼）不在此列。
  verify_player_hud_combat_feedback
  verify_special_items_system
  verify_special_items_integration
  verify_special_item_assets
  verify_progression_domain
  verify_progression_save_transactions
  verify_special_items_props
  verify_offscreen_enemy_indicator
  verify_postfx_overlay_runtime
  verify_speech_bubble_3d
  verify_dialogue_ui_flow
  verify_narrative_timeline
  # 主线规则/权限/首领门闩：不要求专用主线用户目录。
  verify_main_story_progress
  verify_main_story_navigation
  verify_main_story_boss_gate
  # 2026-12-07 主线开场重制：旧开场专项 `verify_narrative_opening_02_05` /
  # `verify_opening_script_runtime` 绑定的是「98F 躺着醒来 → 会议室怪群 → 摸黑开灯」
  # 那条已经作废的动线，继续挂在套件里只会稳定红。它们不作为设计先例，
  # 由 `verify_main_story_prologue`（剧本/登记/布怪数据契约）接替；
  # 镜头与面罩影片的真机验收仍需另建专项，本套件不代签。
  verify_main_story_prologue
  # 2026-12-10 叙事固定关卡常驻预装：常驻声明派生、预装幂等、非当前房 AI 休眠、
  # 可见性只归视野裁决。数据驱动（encounter.narrative_resident），不维护 id 清单。
  verify_narrative_prestage
  verify_new_save_handoff
  verify_opening_movie_entry_flow
  verify_fate_resume_completion
  verify_tower_journey_polish
  verify_arrival_gate_floor_bundle_flow
  verify_common_floor_tile_components_v004
  verify_grid_floor_tile_seamless
  verify_floor_tile_pbr_material
  verify_common_wall_door_components_v004
  verify_battle_wall_floor_facility_kit
  verify_central_expedition_hologram_facility
  verify_expedition_fixed_opening
  verify_expedition_level00_flow
  verify_expedition_level01_flow
  verify_secret_branch_flow
  verify_expedition_room_static_scenes
  verify_expedition03_room_whitebox
  verify_expedition03_scene_fog
  verify_vision_target_self_occlusion
  verify_egt_flow_assembler
  verify_egt_plan_bridge
  verify_flow_floor_generation
  probe_expedition03_runtime
  probe_expedition_unlock
  probe_expedition03_entry_chain
  probe_expedition03_playable
  verify_expedition01_room_curtain
  probe_authored_breakable_clutter
  probe_second_elite_motion
  probe_expedition99_pre_boss_elite
  verify_expedition_camera_door_proxies
  verify_expedition_room_type_component_replay
  verify_test_level_99_flow
  verify_unified_player_interaction_flow
  verify_interaction_dot_presentation
  verify_tower_floor_room_authority
  verify_base_rooftop_transit_door_motion
  verify_floor_visibility_shadow_patch
  verify_player3d_animation_flow
  verify_player3d_debug_scale_flow
  verify_player3d_vertical_physics_flow
  verify_player3d_weapon_pose_collision_flow
  verify_3d_enemy_behavior_flow
  verify_interferer_support_flow
  verify_crt_wake
  verify_enemy_illumination_states
  verify_enemy_light_motion_regression
  verify_enemy_spawn_boundary
  verify_monster_ai_light_effects
  verify_monster_ai_system_complete
  verify_vfx_pool_lifecycle
  verify_combat_vfx_toon_v002
  verify_bullet_vfx_profiles
  verify_bullet_aim_alignment
  verify_crosshair_billboard
  verify_cursor_crosshair_flow
  verify_monster_startup_roar
  verify_strong_variant_monsters
  verify_strong_variant_eye_glow
  verify_death_blast_vfx
  verify_zombie_goo_death_vfx
  verify_hit_routing_vfx
  verify_board_debris_vfx
  verify_unique_elite_roster_flow
  verify_unique_boss_content_flow
  verify_three_segment_tower_generation_flow
  verify_3d_melee_combat_flow
  verify_3d_melee_feedback_flow
  verify_audio_library_flow
  verify_world_environment_audio_flow
  verify_training_range_3d_flow
  verify_training_range_isolation
  verify_training_range_fate_loadout
  verify_training_range_equipment_ui
  verify_pause_menu_training_range_entry
  verify_3d_fate_weapon_flow
  verify_fate_weapon_completion
  verify_star_physical_mounts
  verify_fate_character_completion
  verify_fate_world_completion
  verify_fate_integration_completion
  verify_3d_inventory_weapon_flow
  verify_weapon_instance_contract_matrix
  verify_starting_weapon_contract
  verify_weapon_talent_tree
  verify_weapon_talent_terminals
  verify_equipment_transaction_service
  verify_weapon_attachment_inventory_flow
  verify_bullet_module_equipment_flow
  verify_weapon_instance_fate_ownership_flow
  verify_weapon_drop_grade
  verify_celestial_fate_scope_flow
  verify_fate_card_purchase_flow
  verify_fate_economy_service
  verify_fate_pickup_runtime
  verify_fate_level01_pool
  verify_expedition_fate_surplus
  verify_fate_element_vfx
  verify_finite_ammo_flow
  verify_weapon_reserve_ammo_flow
  verify_shotgun_shell_ammo_flow
  verify_guaranteed_loadout_ammo_flow
  verify_avatar_return_persistence_flow
  verify_tactical_inventory_minimap_flow
  verify_backpack_equipment_flow
  verify_scene_facility_shared_palette
  verify_base_fixture_glow
  verify_base_facility_framework
  verify_base_shop_save_flow
  verify_workshop_transaction_flow
  verify_extraction_points_spend_transaction
  verify_run_settlement_transaction
  verify_revival_policy_contract
  verify_tower_facility_inventory_binding
  verify_tower_base_facility_persistent_flow
  verify_tower_extraction_return_flow
  verify_expedition_extraction_carry_return
  verify_expedition_departure_carry
  verify_tower03_expedition_entry
  verify_death_during_extraction_flow
  verify_encounter_event_flow
  verify_encounter_trigger_room_flow
  verify_encounter_preparation_hud_integration
  verify_game_entry_flow
  verify_base_world_flow
  verify_dual_weapon_quick_map_fate_flow
  verify_tarot_fate_runtime
  verify_door_passability
  verify_tower_descent_flow
  verify_base99_floor_player_collision_flow
  verify_base99_structural_asset_integration
  verify_base99_telescopic_ladder
  verify_base99_wall_content_v021
  verify_base99_remaining_facilities_v021
  verify_3d_performance_budget
  verify_performance_runtime_complete
  verify_world_presentation_queue
  verify_graphics_settings_ui_flow
  verify_gamepad_input_flow
  verify_pause_game_save_reset_flow
  verify_3d_flashlight_charge_flow
  verify_3d_combat_progression_flow
  verify_dungeon_wave_intermission
  verify_expedition_wave_chain
  verify_expedition_monitor_boss_flow
  verify_expedition01_platform_sentinel
  verify_expedition99_shared_boss
  verify_expedition03_monitor_boss_flow
  verify_expedition03_special_room_relayout
  verify_expedition03_room_interactions
  verify_expedition03_formations
  verify_expedition03_clear_drop_rooms
  # 2026-12-02：清房判据只认实体事实（存活账虚高不再堵住清房、不再要求去开门）。
  verify_room_clear_counter_desync
  # 2026-12-03：宝箱点位是业主手摆的 prefab，改任何房间 TSCN 后必跑。
  verify_chest_spot_prefab
  verify_expedition03_workshop_layouts
  verify_3d_parity_core
  verify_3d_reload_state_flow
  verify_3d_vision_input_flow
  verify_base99_loft_guardrail_collision
  verify_base99_loft_layout_v021
  verify_base99_optimized_packages_v021
  verify_base99_rescue
  verify_base99_stair_walkable_v021
  verify_base99_wall_visual_replacement
  verify_base_facility_interaction_zones
  verify_base_npc_flow
  verify_base_npc_story_beat
  verify_base_optional_facilities_removed
  verify_base_overhaul_flow
  verify_block00_floor98_assembly
  # 2026-12-10 98F 叙事固定关卡「接战追击」：四房 monster_ai 与 97F 长廊同口径、
  # 参数真的落到怪身上、丢通视后走 pursuit_memory 而不是原地 unaware。
  verify_floor98_pursuit
  verify_character_authoring_bundle
  verify_debug_camera_fog_panel
  verify_door_function_check
  verify_enemy_stimulus_activation
  verify_first_elite_deployment_flow
  verify_first_elite_growth_flow
  verify_second_elite_arms_taker
  verify_second_elite_state_flow
  verify_arms_taker_equipment
  verify_elite_rent_transfer
  verify_arms_taker_roaming
  verify_expedition99_pre_boss_elite
  verify_formal_3d_asset_import
  verify_main_entry_cinematic_flow
  verify_main_entry_realtime_sun_flow
  verify_main_entry_stage_light
  verify_melee_zombie_presentation
  verify_exploder_presentation
  verify_fat_zombie03
  verify_fat_zombie03_death_visibility
  verify_melee_zombie_death_visibility
  verify_shielded_retirement
  verify_music_system
  verify_player3d_diy_flow
  verify_player3d_head_accessory_flow
  verify_player3d_idle_animation_flow
  verify_player3d_lower_body_socket_flow
  verify_player3d_state_gallery_flow
  verify_postfx_autopersist
  verify_requested_experience_upgrade_flow
  verify_rooftop_32x32_contract
  verify_rooftop_door
  verify_rooftop_floor_facade_components
  verify_rooftop_railing
  verify_runtime_autosave_flow
  verify_security_zombie_presentation
  verify_stair_entry_clearance
  verify_stair_unified_support
  verify_state_machine_safety
  verify_tower_camera_occlusion_flow
  verify_tower_runtime_restart_restore
  verify_wardrobe_preview_fill_flow
  verify_electronic_mask_flow
  verify_character_expression_flow
  verify_training_range_south_wall_boundary
  verify_weapon_forge
  verify_synthesis_catalog
  verify_synthesis_gate
  verify_workbench_menu_entry
  verify_battle_breakable_clutter
  # 2026-11-06 补登记（此前一直是「写了没登记」的孤儿用例）：
  # 收招状态机按当前 AI 节奏重写、折返平台护栏改按楼梯间局部坐标量、99F 台灯动态。
  verify_enemy_action_recovery
  verify_stairwell_turn_rail
  verify_base_lamp_dynamics
  # 2026-11-09：攻击姿态要站住（业主「一边攻击一边移动」）。判据是 `velocity`
  # 的刹车帧数、刹停后不再起速，以及"停下不许变成走不过来"。
  verify_enemy_attack_stance
  # 2026-11-09：宝箱出现反馈三件套（出现特效 / 自带地面光 / 头顶提示让位）。
  # 判据是特效 AssetID 必须是 TELEPORT-**IN**（OUT 的环向内收拢读作被吸走）、
  # 尺寸 2.0 与暖金、进房只播一次且已开箱不播、灯挂视觉根且不投影、
  # 聚焦时头顶提示收起、开箱后恒不恢复。
  verify_chest_appear_fx_prompt
  # 2026-12-04：楼梯落地双开门电梯（99F 主基地 / 98F 办公通道）。判据是单位缩放、
  # 闭门初态、双扇动画轨迹、独占静态碰撞与落点坐标，以及电梯件不被复制到相邻槽、
  # 楼板或深井副本；静止帧上的射线必须打在独占碰撞体上。
  verify_stair_landing_elevators
)

# These scenes read the viewport texture and therefore require a real renderer.
# Keep them out of headless logic suites so CI does not report dummy-renderer
# texture failures as gameplay regressions.
visual_scenes=(
  verify_monster_archive_facility
	verify_expedition_interaction_ui
  verify_rooftop_guidance_clutter
  verify_player3d_melee_special_visual
  verify_inventory_experience_visual
  verify_monitor_boss_visual
  verify_second_elite_state_visual
  verify_arms_taker_revision_visual
  verify_arms_taker_tactics
  verify_base99_radio
  verify_base99_radio_music_notes
  verify_expedition_hologram_city
  verify_base99_modular_room_visual
  verify_base99_floor_visuals_v021
  verify_graphics_settings_visual
  verify_facility_light_retoggle_visual
  verify_3d_melee_combat_visual
  verify_base_vending_visual
  verify_base_world_3d_visual
  verify_full_3d_visual
  verify_player3d_state_gallery_visual
  verify_player3d_weapon_grip_visual
  verify_tower_descent_visual
  verify_test_level_99_visual
  verify_tower_stair_fall_visual
  verify_training_range_3d_visual
  verify_tactical_inventory_minimap_visual
  verify_reference_hud_fate_visual
  verify_offscreen_enemy_indicator_visual
  verify_wall_alignment_overlay
  verify_wall_alignment_pure
  verify_wall_alignment_visual
  verify_ai_performance_soak
  verify_base99_door_visuals_v021
  verify_first_elite_visual
  verify_player3d_head_accessory_visual
  verify_wardrobe_layout_visual
  verify_item_model_icon_framing_visual
  verify_formal_3d_asset_gallery_visual
  verify_outdoor_clouds
  verify_formal_asset_placement_visual
  # 2026-11-06 补登记：真渲染量化「灯具动起来看得见 / 关灯是纯黑」。
  verify_base_lamp_visual
)

# 必须由人工操控/观察才能得出可靠结论；登记但不进入自动套件。
manual_scenes=(
  verify_pixel_release
  # scripts/verify_reactive_vault.py isolates APPDATA and writes the 3-seed gallery.
  verify_reactive_vault_props
  verify_expedition00_reactive_entry
  # Isolate APPDATA/LOCALAPPDATA before Autoload and set SHELLSTORM_WEAPON_TALENT_ISOLATED=1.
  verify_weapon_talent_return
  verify_weapon_talent_encounters
  verify_progression_gameplay_integration
  # Only via run_expedition_layout_qa.py; isolates user:// before Autoload.
  verify_exp01_99_safe_room_clutter
  verify_enemy_narrative_hold
  # Editor window and isolated save directory required; run with keyboard and -- --pad.
  verify_pause_expedition99
  # 新容量guard仅经 run_fate_tutorial_qa.py --scene tests/verification/verify_pistol_fate_capacity.tscn --logic；Autoload前隔离。
  verify_pistol_fate_capacity
  # 仅经 scripts/run_fate_tutorial_qa.py 复用已导入的工程外副本，Autoload前隔离。
  # 要求 SHELLSTORM_FATE_TUTORIAL_ISOLATED=1；登记不代表通过，不作零参数通用CI。
  verify_fate_tutorial_dialogue
  # 贩卖机剧情教学仅经 run_narrative_presentation_qa.py 隔离运行，full/aggregate full 排除。
  verify_run_vending_tutorial
  # safe仅wrapper/GLB/真实0.6秒落下/主动8秒/普通能力单元，不代签主线播放与返航。
  # 仅受控runner --scene tests/verification/verify_story_safe_beacon.tscn；
  # Autoload前隔离APPDATA/custom_user_dir，NARRATIVE_PRESENTATION_QA_ISOLATED=1。
  # runner已解析safe REPORT；单元通过不代表正式Tower集成链通过。
  verify_story_safe_beacon
  # 仅经 run_weapon_hologram_qa.py 在Autoload前隔离；分别要求
  # WEAPON_HOLOGRAM_VERIFY_ISOLATED=1 / PROJECTILE_ENCHANT_VERIFY_ISOLATED=1。
  verify_weapon_hologram_ui
  verify_projectile_enchant_visuals
  # 2026-11-16：只能经各自持久外部Runner在Autoload前隔离，登记不等于验收。
  verify_fat_death_warning
  verify_fat_entry_breach_vfx
  # v007历史对照仅在带原版本及对照资源的隔离项目中运行。
  verify_fat_zombie21_gait
  # Autoload前隔离APPDATA；专用runner包含真实renderer双套截图与回滚专项。
  verify_expedition_entry_hologram_ceremonies
  # 2026-11-11：须由 run_expedition01_flow_integration.py 在 Autoload 前隔离；登记不代表通过。
  verify_expedition01_reward_flow
  verify_expedition01_flow_integration
  verify_scene_color_grading
  verify_boss_reinforcement_airdrop
  # 必须由隔离外部 runner 在 Autoload 前设置 SHELLSTORM_MAIN_STORY_ISOLATED=1。
  # integration 的 user:// 含 main_story_integration；其余三项含 main_story_performance。
  # narrative 最新版已含真实场景，不再是纯规则；捕捉还须真渲染和工程外输出目录。
  verify_main_story_narrative
  verify_main_story_integration
  verify_main_story_performance
  capture_main_story_chapter
  # Requires LAMP_QA_DIR and isolated APPDATA before Autoload; includes a 5s burn.
  verify_lamp_furniture_chain
  # Requires REACTIVE_PROP_QA_DIR and an isolated APPDATA before Autoload.
  verify_reactive_manor_props
  verify_player_camera_defeat_feedback
  verify_expedition03_indoor_lighting
  verify_block00_facilities
  verify_debug_camera_hotkeys
  # S1 白盒几何走查；须在 Autoload 前隔离 APPDATA/LOCALAPPDATA 后运行，不写正式存档。
  verify_expedition02_s1_walkthrough
  # S1 正式运行时三层白盒与 3F→2F→1F 正式读取切层；须在 Autoload 前隔离用户目录。
  verify_expedition02_whitebox
  # 3F 门诊层玩法逻辑探针（--headless，Autoload 前隔离用户目录）；不等于渲染或手感验收。
  verify_expedition02_floor3_gameplay
  # 正式 ExpeditionLoadingScreen 放行后安装 3F 控制器的逻辑探针（--headless，Autoload 前隔离用户目录）。
  verify_expedition02_floor3_loading
  # 住院与急诊回廊，实测踏圈、分组封门和击杀解封，须在进程启动前隔离用户数据。
  verify_expedition02_lower_gameplay
  verify_expedition02_serpent
)

# 退役入口保留显式清单，避免“未注册”与“已退役”混为一谈。
retired_scenes=(
  # 2026-12-07 主线开场重制：两段旧开场专项绑定的是「98F 躺着醒来 → 会议室怪群 →
  # 摸黑找开关 → 手电等待」这条已经作废的动线。文件保留作历史证据，但**不进任何套件**：
  # 它们的断言对象（剧本 01 的台词与枪位、会议室触发点、开灯/手电时序）已不存在，
  # 继续跑只会稳定红。接替者是 `verify_main_story_prologue`（剧本/登记/布怪数据契约），
  # 镜头与面罩影片的真机验收另建专项，不由本套件代签。
  verify_narrative_opening_02_05
  verify_opening_script_runtime
)

renderer_scenes=(
  # Exclude the separately isolated probe from full's bare directory scan.
  verify_exp01_99_safe_room_clutter
  verify_enemy_narrative_hold
  # 新容量guard排除full/aggregate full目录裸扫；只由专用隔离runner调用。
  verify_pistol_fate_capacity
  # 命运教程专用隔离runner：排除full及aggregate full目录裸扫。
  verify_fate_tutorial_dialogue
  # 贩卖机教学有真实模型渲染要求，专用runner负责逻辑/Forward+隔离，禁止full裸扫。
  verify_run_vending_tutorial
  # safe需要真实renderer与专用启动隔离；full/aggregate full目录扫描均排除，归属仅manual。
  verify_story_safe_beacon
  # 专用全息/附魔runner负责真实渲染与隔离，禁止full/aggregate full裸扫。
  verify_weapon_hologram_ui
  verify_projectile_enchant_visuals
  # 专用外部Runner场景：full及aggregate full目录裸扫均排除。
  verify_fat_death_warning
  verify_fat_entry_breach_vfx
  verify_fat_zombie21_gait
  verify_expedition_entry_hologram_ceremonies
  "${visual_scenes[@]}"
  # 专用隔离Runner专项仅登记，禁止full目录扫描误收进普通无头批跑。
  verify_expedition01_reward_flow
  verify_expedition01_flow_integration
  verify_scene_color_grading
  verify_world_environment_audio_flow
  # full/aggregate full 通过此排除表选场景；以下归属仍唯一为 manual，
  # 不能让目录扫描把缺专用隔离环境的主线验收混进无头自动套件。
  verify_main_story_narrative
  verify_main_story_integration
  verify_main_story_performance
  capture_main_story_chapter
)

is_renderer_scene() {
  local scene_name="$1"
  local renderer_name
  for renderer_name in "${renderer_scenes[@]}"; do
    if [[ "${scene_name}" == "${renderer_name}" ]]; then
      return 0
    fi
  done
  return 1
}

run_scene() {
  local scene_name="$1"
  local scene_path="res://tests/verification/${scene_name}.tscn"
  local scene_result=0
  local log_result=0
  local preflight_log="${verification_log_dir}/${scene_name}.preflight.log"
  local scene_log="${verification_log_dir}/${scene_name}.scene.log"
  local expected_errors="${project_root}/tests/verification/expected_errors/${scene_name}.txt"
  # 每个场景共用导入缓存，但必须拥有独立 user://；预检与正片共用同一目录。
  # 这样前一场景写下的长期档案不会改变后一场景的开局条件。
  verification_scene_sequence=$((verification_scene_sequence + 1))
  verification_user_dir_name="${verification_user_dir_names[0]}_${verification_scene_sequence}"
  verification_user_dir_names+=("${verification_user_dir_name}")
  write_isolated_project_settings "${verification_user_dir_name}"
  export SHELLSTORM_VERIFICATION_USER_DIR_NAME="${verification_user_dir_name}"
  printf '\n[%s] %s\n' "${suite}" "${scene_name}"
  if ! "${godot_bin}" --headless --path "${isolated_project_root}" \
    --script res://scripts/verify_scene_preflight.gd -- "${scene_path}" >"${preflight_log}" 2>&1; then
    cat "${preflight_log}"
    printf 'LOAD_FAILURE %s\n' "${scene_name}" >&2
    return 2
  fi
  cat "${preflight_log}"
  if ! "$python_bin" "${project_root}/scripts/check_verification_log.py" "${preflight_log}" "${expected_errors}"; then
    printf 'PREFLIGHT_LOG_FAILURE %s\n' "${scene_name}" >&2
    return 3
  fi
  if [[ "${scene_name}" == "verify_arms_taker_revision_visual" ]]; then
    # 本专项拒绝工程内输出；自动套件同样提供独立的工程外代表帧目录。
    ELITE_QA_DIR="${verification_tmp_root}/evidence/${scene_name}" \
      "${godot_bin}" --path "${isolated_project_root}" --scene "${scene_path}" >"${scene_log}" 2>&1 &
  elif is_renderer_scene "${scene_name}"; then
    "${godot_bin}" --path "${isolated_project_root}" --scene "${scene_path}" >"${scene_log}" 2>&1 &
  else
    "${godot_bin}" --headless --path "${isolated_project_root}" --scene "${scene_path}" >"${scene_log}" 2>&1 &
  fi
  active_godot_pid="$!"
  (
    watchdog_sleep_pid=""
    cleanup_watchdog_sleep() {
      if [[ -n "${watchdog_sleep_pid}" ]] && kill -0 "${watchdog_sleep_pid}" 2>/dev/null; then
        kill -TERM "${watchdog_sleep_pid}" 2>/dev/null || true
        wait "${watchdog_sleep_pid}" 2>/dev/null || true
      fi
    }
    trap 'cleanup_watchdog_sleep; exit 0' TERM INT EXIT
    sleep "${test_timeout_seconds}" &
    watchdog_sleep_pid="$!"
    wait "${watchdog_sleep_pid}" || exit 0
    watchdog_sleep_pid=""
    if kill -0 "${active_godot_pid}" 2>/dev/null; then
      printf '\nTIMEOUT %s after %ss; terminating PID %s\n' \
        "${scene_name}" "${test_timeout_seconds}" "${active_godot_pid}" >&2
      kill -TERM "${active_godot_pid}" 2>/dev/null || true
      sleep 2
      kill -KILL "${active_godot_pid}" 2>/dev/null || true
    fi
  ) &
  active_watchdog_pid="$!"
  if wait "${active_godot_pid}"; then
    scene_result=0
  else
    scene_result=$?
  fi
  active_godot_pid=""
  if kill -0 "${active_watchdog_pid}" 2>/dev/null; then
    kill -TERM "${active_watchdog_pid}" 2>/dev/null || true
  fi
  wait "${active_watchdog_pid}" 2>/dev/null || true
  active_watchdog_pid=""
  cat "${scene_log}"
  if "$python_bin" "${project_root}/scripts/check_verification_log.py" "${scene_log}" "${expected_errors}"; then
    log_result=0
  else
    log_result=$?
  fi
  if (( scene_result == 0 && log_result != 0 )); then
    return "${log_result}"
  fi
  return "${scene_result}"
}

case "${suite}" in
  smoke)
    scenes=("${smoke_scenes[@]}")
    ;;
  core)
    scenes=("${core_scenes[@]}")
    ;;
  aggregate)
    aggregate_mode=true
    aggregate_target="${2:-core}"
    case "${aggregate_target}" in
      smoke)
        scenes=("${smoke_scenes[@]}")
        ;;
      core)
        scenes=("${core_scenes[@]}")
        ;;
      full)
        scenes=()
        while IFS= read -r scene_file; do
          scene_name="$(basename "${scene_file}" .tscn)"
          if ! is_renderer_scene "${scene_name}"; then
            scenes+=("${scene_name}")
          fi
        done < <(find "${project_root}/tests/verification" -maxdepth 1 -name 'verify_*.tscn' -print | sort)
        ;;
      *)
        echo "unknown aggregate target: ${aggregate_target}; expected smoke, core, or full" >&2
        exit 2
        ;;
    esac
    ;;
  full)
    scenes=()
    while IFS= read -r scene_file; do
      scene_name="$(basename "${scene_file}" .tscn)"
      if ! is_renderer_scene "${scene_name}"; then
        scenes+=("${scene_name}")
      fi
    done < <(find "${project_root}/tests/verification" -maxdepth 1 -name 'verify_*.tscn' -print | sort)
    ;;
  visual)
    scenes=()
    for visual_name in "${visual_scenes[@]}"; do
      if [[ "${visual_name}" != "verify_ai_performance_soak" ]]; then
        scenes+=("${visual_name}")
      fi
    done
    ;;
  soak)
	printf 'NOTICE: soak is a deferred release/CI job. Do not run it during interactive development acceptance.\n'
    scenes=(verify_ai_performance_soak)
    ;;
  scene)
    if [[ $# -lt 2 ]]; then
      echo "usage: $0 scene verify_scene_name" >&2
      exit 2
    fi
    scenes=("${2%.tscn}")
    ;;
  batch)
    if [[ $# -lt 2 ]]; then
      echo "usage: $0 batch verify_scene_name [verify_scene_name ...]" >&2
      exit 2
    fi
    aggregate_mode=true
    scenes=()
    for requested_scene in "${@:2}"; do
      scenes+=("${requested_scene%.tscn}")
    done
    ;;
  *)
    echo "unknown suite: ${suite}; expected smoke, core, aggregate, full, visual, soak, scene, or batch" >&2
    exit 2
    ;;
esac

# Run the same production checks for local delivery and the integrated suites.
case "${suite}" in
  core|aggregate|full)
    "$python_bin" "${project_root}/scripts/check_production.py" || exit 1
    ;;
esac

failed_scenes=()
for scene_name in "${scenes[@]}"; do
  if run_scene "${scene_name}"; then
    continue
  else
    scene_result=$?
  fi
  if [[ "${aggregate_mode}" != "true" ]]; then
    exit "${scene_result}"
  fi
  failed_scenes+=("${scene_name}:${scene_result}")
done

if (( ${#failed_scenes[@]} > 0 )); then
  printf '\nVERIFICATION_SUITE_FAILED suite=%s count=%d failed=%d\n' \
    "${suite}" "${#scenes[@]}" "${#failed_scenes[@]}" >&2
  printf 'FAILED_SCENE %s\n' "${failed_scenes[@]}" >&2
  exit 1
fi

# 静态门禁：Godot 运行资产命名（去版本化执行计划 P4）。
# 存量欠账未清零前只拦「新增」带版本资产；快照陈旧（欠账已还却没缩表）返回 2。
# 退出码 1 = 新增违规，2 = 欠账快照陈旧。
case "${suite}" in
  core|aggregate|full)
    naming_status=0
    "$python_bin" "${project_root}/scripts/check_asset_runtime_naming.py" --quiet || naming_status=$?
    if (( naming_status != 0 )); then
      if (( naming_status == 2 )); then
        printf '\nVERIFICATION_SUITE_FAILED suite=%s reason=asset_runtime_naming_debt_stale\n' \
          "${suite}" >&2
      else
        printf '\nVERIFICATION_SUITE_FAILED suite=%s reason=asset_runtime_naming\n' \
          "${suite}" >&2
      fi
      exit 1
    fi
    ;;
esac

# 静态门禁：Label3D 的淡出必须走 transparency（业主 2026-10-10「物品拾取后残留黑字」）。
# Godot 的 Label3D 把描边与正文当两条独立着色路径，`modulate.a` 只作用于正文，
# 只淡正文会让描边原地留下。退出码 1 = 存在违规。
case "${suite}" in
  core|aggregate|full)
    fade_status=0
    "$python_bin" "${project_root}/scripts/check_label3d_fade.py" --quiet || fade_status=$?
    if (( fade_status != 0 )); then
      printf '\nVERIFICATION_SUITE_FAILED suite=%s reason=label3d_fade_modulate_alpha\n' \
        "${suite}" >&2
      exit 1
    fi
    ;;
esac

# Runtime texture budgets and external shared image references are export contracts.
case "${suite}" in
  core|aggregate|full)
    "$python_bin" "${project_root}/scripts/check_runtime_texture_policy.py" || exit 1
    ;;
esac

printf '\nVERIFICATION_SUITE_OK suite=%s count=%d\n' "${suite}" "${#scenes[@]}"
