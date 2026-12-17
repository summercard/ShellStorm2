"""Compose expedition_02 hospital 3F S2 albedo atlas (2048 source + 1024 runtime) from a 6x6 raw swatch sheet.
Usage: python compose_atlas.py <job_dir>
Reads  <job>/atlas.json and <job>/evidence/S2/nano-original/source.jpg
Writes <job>/source/albedo.png (2048 RGB) and <job>/runtime/albedo.png (1024 RGB)
"""
import json, sys
from pathlib import Path
from PIL import Image

job = Path(sys.argv[1]).resolve()
atlas = json.loads((job / 'atlas.json').read_text(encoding='utf-8'))
raw = Image.open(job / 'evidence/S2/nano-original/source.jpg').convert('RGB')
W, H = raw.size
COLS = ROWS = 6
cw, ch = W / COLS, H / ROWS
INSET = 0.06  # trim the seam margin of each rendered swatch

MAP = {
 # fixed
 'floor': 1, 'wall_U': 2, 'wall_M': 3, 'wall_L': 4, 'rib': 5, 'door': 6,
 'amber': 7, 'steel': 18, 'dark': 9, 'rubber': 10,
 # decor
 'reed': 11, 'cab_metal': 12, 'bench': 13, 'sign_board': 14, 'gurney': 15, 'cabinet': 16,
 'tile_blue': 17, 'door_face': 6, 'steel_brushed': 8, 'gunmetal': 9, 'tire_rubber': 10,
 'amber_lamp_ok': 7, 'stain': 19, 'frost': 20, 'glass_dirty': 21, 'mattress': 22, 'iv_stand': 23,
 'locker': 24, 'locker_side': 25, 'counter_top': 26, 'screen': 27, 'cart': 28, 'pill_bottles': 29,
 'curtain': 30, 'floor_wet': 31, 'wall_dirty': 32, 'ceiling_panel': 33, 'pipe_rust': 34,
 'warm_lamp': 35, 'red_lamp': 36, 'white_panel': 32, 'blue_panel': 3, 'black_panel': 9,
}

def swatch(n):
    n -= 1
    r, c = divmod(n, COLS)
    x0, y0 = c * cw, r * ch
    dx, dy = cw * INSET, ch * INSET
    box = (round(x0 + dx), round(y0 + dy), round(x0 + cw - dx), round(y0 + ch - dy))
    return raw.crop(box)

out = Image.new('RGB', (2048, 2048), (0, 0, 0))
for group in ('fixed', 'decor'):
    for name, info in atlas[group].items():
        if name not in MAP:
            raise SystemExit(f'missing map for {name}')
        cell = info['cell']; x, y, w, h = cell
        area = info['area']; ax, ay, aw, ah = area
        sw = swatch(MAP[name])
        if info.get('ccw_deg', 0) == 90:
            sw = sw.rotate(90, expand=True)
        # fill the cell (incl. protection band) with a stretched copy, then paste the exact area
        out.paste(sw.resize((w, h), Image.LANCZOS), (x, y))
        out.paste(sw.resize((aw, ah), Image.LANCZOS), (ax, ay))
out.save(job / 'source/albedo.png', format='PNG', optimize=True)
out.resize((1024, 1024), Image.LANCZOS).save(job / 'runtime/albedo.png', format='PNG', optimize=True)
print('written', job / 'source/albedo.png', out.size)
