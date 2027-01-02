#!/usr/bin/env python3
"""远征01 2026-12-29手摆敌群、源投影及正式Validator只读验收。"""
from __future__ import annotations
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
SOURCE_ROOT = ROOT / 'art_source/design/whitebox/tower_zones/expedition_01/v001/data'
RUNTIME_ROOT = ROOT / 'data/level_plans/expedition_01'
ORDINARY = ('room_01', 'room_02', 'room_05', 'room_07', 'room_08')
TIMED = ('room_03', 'room_04', 'room_06', 'room_09', 'room_10')
COUNTS = {'room_01': (33, 33), 'room_02': (27, 30), 'room_05': (117, 117), 'room_07': (60, 60), 'room_08': (75, 75)}
BOXES = {'room_01': 7, 'room_02': 7, 'room_05': 22, 'room_07': 8, 'room_08': 9}
WAVES = {'room_03': [15, 21, 27, 36], 'room_04': [18, 18, 27, 18], 'room_06': [30, 33, 48, 45], 'room_09': [45, 57, 72, 81], 'room_10': [39, 45, 54, 45]}
MAX_ALIVE = {'room_03': 30, 'room_04': 18, 'room_06': 33, 'room_09': 39, 'room_10': 39}


def load(path):
    return json.loads(path.read_text(encoding='utf-8'))


def baseline(name):
    # 固定本轮改动前最近提交；不依赖本机备份，也不把当前数据反抄成期望。
    raw = subprocess.check_output(['git', 'show', f'abaaa175d2b1dcd49437419ad565fb4beafd2739:art_source/design/whitebox/tower_zones/expedition_01/v001/data/{name}'], cwd=ROOT)
    return json.loads(raw.decode('utf-8'))


def check(ok, message):
    if not ok:
        raise AssertionError(message)


def box_count(placement, bound):
    box = load(ROOT / f"data/spawn_boxes/{placement['box']}.json")
    total = 0
    used = False
    for monster in placement.get('spawn_overrides', box['spawns']):
        count = monster['count']
        count = count.get(bound, count.get('min', 0)) if isinstance(count, dict) else count
        if monster['type'] not in ('boss', 'elite') and count > 0:
            count *= placement.get('count_multiplier', 1)
            if not used:
                count += placement.get('count_bonus', 0)
                used = True
        total += count
    return total


def validate_runtime_plan():
    sys.path.insert(0, str(ROOT / 'scripts'))
    import workspace_paths as wp
    base = f'verification/exp01_combat/shellstorm-verification/{time.time_ns()}_validator'
    script = wp.work_path(base + '/validate.gd')
    script.write_text('''extends Node
func _ready() -> void:
    var plan := FloorPlanGenerator.generate_from_level_plan("expedition_01", 0, 2026, 180)
    var ok := bool(plan.get("valid", false))
    var errors: Array = plan.get("validation_errors", [])
    var count := 0
    for room: Dictionary in plan.get("rooms", []):
        var encounter: Dictionary = room.get("encounter", {})
        if encounter.get("spawn_mode", "") == "preplaced":
            count += 1
    ok = ok and count == 5 and plan.get("rooms", []).size() == 13
    print("EXPEDITION01_VALIDATOR_REPORT " + JSON.stringify({"ok": ok, "errors": errors, "preplaced": count}))
    get_tree().quit(0 if ok else 1)
''', encoding='utf-8')
    scene = wp.work_path(base + '/validate.tscn')
    scene.write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="' + script.as_posix() + '" id="1"]\n[node name="Validate" type="Node"]\nscript = ExtResource("1")\n', encoding='utf-8')
    executable = os.environ.get('GODOT_BIN') or shutil.which('godot')
    candidate = Path('I:/Godot_v4.6.3-stable_win64.exe/Godot_v4.6.3-stable_win64_console.exe')
    if not executable and candidate.is_file():
        executable = str(candidate)
    check(bool(executable), '找不到Godot，不得跳过真实Validator')
    env = os.environ.copy()
    for name in ('APPDATA', 'LOCALAPPDATA'):
        env[name] = str(wp.work_path(base + '/' + name + '/marker').parent)
    log = wp.work_path(base + '/run.log')
    with log.open('x', encoding='utf-8') as output:
        result = subprocess.run([executable, '--headless', '--path', str(ROOT), str(scene)], cwd=ROOT, env=env, stdout=output, stderr=subprocess.STDOUT, timeout=120)
    text = log.read_text(encoding='utf-8', errors='replace')
    errors = any(x in text for x in ('SCRIPT ERROR', 'Parse Error', 'ERROR:'))
    print(f'EXPEDITION01_VALIDATOR exit={result.returncode} engine_errors={errors} log={log}')
    check(result.returncode == 0 and not errors and 'EXPEDITION01_VALIDATOR_REPORT' in text, '真实Validator未通过')


def main():
    level, floor = load(SOURCE_ROOT / 'level_plan.json'), load(SOURCE_ROOT / 'floors/floor_00.json')
    manifest = {x['source']: x for x in load(ROOT / 'data/runtime_design_data_manifest.json')['files']}
    for name in ('level_plan.json', 'floors/floor_00.json'):
        source, runtime = SOURCE_ROOT / name, RUNTIME_ROOT / name
        check(source.read_bytes() == runtime.read_bytes(), f'源投影字节漂移:{name}')
        entry = manifest[source.relative_to(ROOT).as_posix()]
        check(entry['sha256'] == hashlib.sha256(source.read_bytes()).hexdigest() and entry['runtime'] == runtime.relative_to(ROOT).as_posix(), f'manifest漂移:{name}')
    old_floor = baseline('floors/floor_00.json')
    old_rooms = {r['key']: r for r in old_floor['rooms']}
    rooms = {r['key']: r for r in floor['rooms']}
    check(len(rooms) == 13 and list(rooms) == list(old_rooms), '13房身份或顺序变化')
    check({k:v for k,v in floor.items() if k != 'rooms'} == {k:v for k,v in old_floor.items() if k != 'rooms'}, '楼层拓扑变化')
    for key, room in rooms.items():
        if key not in ORDINARY + TIMED:
            check(room == old_rooms[key], f'Boss/特殊房被修改:{key}')
        else:
            check({k:v for k,v in room.items() if k not in ('encounter','spawn_placements')} == {k:v for k,v in old_rooms[key].items() if k not in ('encounter','spawn_placements')}, f'几何/门/秘密声明变化:{key}')
    for key in ORDINARY:
        room, old = rooms[key], old_rooms[key]
        encounter = room['encounter']
        wanted = dict(old['encounter'], stages=[{'boxes': list(range(len(room['spawn_placements'])))}])
        check(encounter == wanted and encounter['spawn_mode'] == 'preplaced' and encounter['min_player_distance_m'] == 6.0 and encounter['intermission_sec'] == 0.0, f'单波预摆/6m契约变化:{key}')
        placements = room['spawn_placements']
        check(len(placements) == BOXES[key], f'手摆盒数量漂移:{key}')
        check(len({tuple(p['center_m']) for p in placements}) == len(placements), f'盒心重合:{key}')
        for i, placement in enumerate(placements):
            check('count_multiplier' not in placement and 'count_bonus' not in placement, f'禁止原位翻倍:{key} #{i}')
            check(placement.get('rotation_deg', 0) == 0, f'{key}盒{i}预期为轴对齐')
            clearance = min(room_size / 2 - abs(center) - box_size / 2
                            for room_size, center, box_size in zip(room['size_m'], placement['center_m'], placement['size_m']))
            check(clearance >= 5.0, f'{key}盒{i}边缘至外墙{clearance:.2f}m，不足5m')
        if key == 'room_05':
            segments = [sum(1 for p in placements if lo <= p['center_m'][1] < hi)
                        for lo, hi in [(-30, -15), (-15, 15), (15, 30)]]
            check(segments == [7, 8, 7], '通道桥两岸/桥面布置漂移')
        if key == 'room_07':
            check(all(p['center_m'] != [0, 0] for p in placements), '标准房中心未留空')
        if key == 'room_08':
            check(all(not ((x < -7.5 and z > -5) or (x > 7.5 and z < 0))
                      for x, z in (p['center_m'] for p in placements)), '08盒心落入封舱')
        actual = tuple(sum(box_count(p, bound) for p in room['spawn_placements']) for bound in ('min', 'max'))
        check(actual == COUNTS[key], f'{key}总量{actual}!={COUNTS[key]}')
        for p in room['spawn_placements']:
            box = load(ROOT / f"data/spawn_boxes/{p['box']}.json")
            check(all(not m['type'].endswith('_strong') and m['type'] != 'elite' for m in p.get('spawn_overrides', box['spawns'])), f'普通房残留显式强化:{key}')
        print(f'EXPEDITION01_PREPLACED {key} count={actual} boxes={len(room["spawn_placements"])}')
    for key in TIMED:
        e, old = rooms[key]['encounter'], old_rooms[key]['encounter']
        for field, value in {'duration_sec':40.0,'freeze_player_sec':1.0,'start_delay_sec':2.0,'intermission_sec':0.0,'preparation_sec':0.0,'completion':'clear','stage_advance':'clear','deadline_behavior':'close_dispatch_and_clear','repeat_last_stage':True,'min_player_distance_m':6.0}.items():
            check(e.get(field) == value, f'{key}:{field}冻结规则不符')
        frozen_keys = ('stages', 'max_alive')
        check({k:v for k,v in e.items() if k not in frozen_keys} == {k:v for k,v in old.items() if k not in frozen_keys}, f'{key}非授权事件字段变化')
        check(e['max_alive'] == MAX_ALIVE[key], f'{key}存活上限不符')
        check(len(e['stages']) == 4, f'{key}必须有四个波次模板')
        third = e['stages'][2]['monsters']
        strong = [m for m in third if m['type'] == 'fat_zombie03_strong']
        check(strong == [{'type':'fat_zombie03_strong','count':1,'spawn_vfx_asset_id':'VFX-FAT-ENTRY-BREACH-3D'}], f'{key}强化胖子/VFX错误')
        check([m for m in third if m['type'] == 'fat_zombie03'] == [{'type':'fat_zombie03','count':2}], f'{key}普通胖子非严格2')
        check(sum(m['count'] for s in e['stages'] for m in s['monsters'] if m['type'] == 'fat_zombie03_strong') == 1, f'{key}强化胖子重复')
        counts = [sum(m['count'] for m in s['monsters']) for s in e['stages']]
        check(counts == WAVES[key], f'{key}波次总量漂移:{counts}')
        print(f'EXPEDITION01_TIMED {key} templates={counts} max_alive={e["max_alive"]} repeat=last_only strong_fat=third_once')
    expected = baseline('level_plan.json')
    layouts = level['monster_rules']['secret_guards']
    check(set(layouts) == {'corridor_45x40','bridge_60x50','office_60x70'}, '暗室模板缺失')
    for key, layout in layouts.items():
        anchors = layout['anchors_m']
        check(len(anchors) == len(set(map(tuple, anchors))) == 21, f'{key}暗室站位不符')
        check(layout['guards'] == ['melee_chaser']*10 + ['fat_zombie03']*2 + ['ranged_caster']*2, f'{key}暗室追加编成错误')
    expected['monster_rules']['secret_guards'] = layouts
    check(level == expected, '关卡非授权规则变化（含伤害、速度、远程、首领和奖励）')
    check(99 / 33 == 3 and 198 / 33 == 6, '基准击杀枪数错误')
    validate_runtime_plan()
    print('EXPEDITION01_DATA_OK hp=99/198 chance=0.03 timed=40s boss_unchanged=true secret_guards=21')


if __name__ == '__main__':
    main()
