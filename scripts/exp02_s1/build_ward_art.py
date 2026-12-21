"""Regenerate the Expedition 02 hospital visual layer from approved room-local data.

Run with --out pointing to an empty folder to compare before adopting any hand edits.
Wall +Z points inwards. Authored port positions already include template rotation.
"""
import argparse
import json
import math
import random
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PLAN = ROOT / 'data/level_plans/expedition_02'
KIT = 'res://assets/art/environments/tower_zones/expedition/runtime/expedition_02/ward'


def read(file):
    return json.loads((PLAN / file).read_text('utf-8'))


def write_room(room, floor, props, out):
    code = f"f{floor:02}_{room['key']}"
    w, d = room['size_m']
    rng = random.Random(code)
    used = set()
    nodes = [f'[node name="WardArt" type="Node3D"]\nmetadata/plan = "{code}"\nmetadata/size_m = Vector2({w}, {d})']
    count = 0

    def part(id_, x, y, z, yaw=0, name='', scale=None):
        nonlocal count
        count += 1
        used.add(id_)
        name = name or f'Kit_{id_}_{count}'
        line = f'[node name="{name}" parent="." instance=ExtResource("c{id_}")]\nposition = Vector3({x:g}, {y:g}, {z:g})'
        if yaw:
            line += f'\nrotation = Vector3(0, {math.radians(yaw):.9g}, 0)'
        if scale:
            line += '\nscale = Vector3(%g, %g, %g)' % scale
        nodes.append(line)

    def tile_centers(side):
        return [i * 5 + 2.5 - side / 2 for i in range(int(side / 5))]

    for x in tile_centers(w):
        for z in tile_centers(d):
            part('01_worn', x, 0, z, rng.choice((0, 90, 180, -90)))

    # Emit separate half-shells. This keeps both finishes while avoiding a second
    # door, collision proxy or a cover strip at an open passage.
    if room['key'] == 'entry':
        # Match the perpendicular sealed return airlock added during bootstrap.
        sx, sz = room['connection_ports'][0]['outward']
        room['connection_ports'].append(dict(outward=[-sz, sx], position_m=[-sz*w/2, sx*d/2],
                                             door_kind='standard_lift', door_width_m=2.2))
    for dx, dz, yaw in [(0, -1, 0), (1, 0, -90), (0, 1, 180), (-1, 0, 90)]:
        length = w if dz else d
        side = [p for p in room['connection_ports'] if p['outward'] == [dx, dz]]
        holes = []
        for p in side:
            center = p['position_m'][0 if dz else 1]
            width = p['door_width_m']
            span = max(width, 5)
            holes.append((center - span / 2, center + span / 2))
            if p['door_kind'] == 'open_passage':
                continue
            x, z = p['position_m']
            if width == 2.2:
                part('04_inner', x, 0, z, yaw)
            else:
                # Transom over a sliding pair. No geometry below clear height.
                for offset in tile_centers(width):
                    part('02_inner', x + offset * abs(dz), 2.5, z + offset * abs(dx), yaw,
                         scale=(1, 9.5 / 12, 1))
        cursor = -length / 2
        for left, right in sorted(holes) + [(length / 2, length / 2)]:
            assert left >= cursor and right <= length / 2, (code, side)
            while left - cursor > .001:
                width = min(5, left - cursor)
                pos = cursor + width / 2
                x, z = (pos, dz * d / 2) if dz else (dx * w / 2, pos)
                part('02_inner', x, 0, z, yaw, scale=(width / 5, 1, 1) if width != 5 else None)
                if width >= 3 and (round((cursor + length / 2) / 5) + (dz + dx < 0)) % 2:
                    part('21', x - dx * .26, 2.74, z - dz * .26, yaw)
                    warm = floor == 2
                    red = floor == 1 and (dx + dz > 0 or count % 5 == 0)
                    color = '1, 0.19, 0.12' if red else ('1, 0.82, 0.55' if warm else '0.62, 0.93, 1')
                    nodes.append(f'[node name="Pool_{count}" type="OmniLight3D" parent="."]\nposition = Vector3({x-dx*.8:g}, 2.71, {z-dz*.8:g})\nlight_color = Color({color}, 1)\nlight_energy = 1.8\nomni_range = 6.3\nomni_attenuation = 1.1\nlight_specular = 0.48\ndistance_fade_enabled = true\ndistance_fade_begin = 17.0\ndistance_fade_length = 5.0')
                cursor += width
            cursor = right
    for item in props:
        x, z = item['local_origin_m']
        part(item['prototype_id'][1:3], x, item['base_z_m'], z, item['rotation_y_deg_godot'], item['instance_id'])
    for i in range(min(12, max(1, int(w * d / 80)))):
        x, z = rng.uniform(1.3-w/2, w/2-1.3), rng.uniform(1.3-d/2, d/2-1.3)
        if all(math.dist((x,z), p['local_origin_m']) > 1.3 for p in props):
            part('20', x, .005, z, rng.randrange(360))
    refs = [f'[ext_resource type="PackedScene" path="{KIT}/components/{n}.tscn" id="c{n}"]' for n in sorted(used)]
    doc = '\n\n'.join(['[gd_scene format=3]', '\n'.join(refs)] + nodes) + '\n'
    (out / f'{code}.tscn').write_text(doc, encoding='utf-8', newline='\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--out', type=Path, required=True)
    out = parser.parse_args().out
    out.mkdir(parents=True, exist_ok=True)
    for level in read('furnishing_placement.json')['floors']:
        floor = level['floor_number']
        furniture = {row['room_key']:row['instances'] for row in level['rooms']}
        for room in read(f'floors/floor_{floor:02}.json')['rooms']:
            write_room(room, floor, furniture[room['key']], out)
