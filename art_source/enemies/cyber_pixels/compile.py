"""Build the test atlas from the original pages and the approved PNG cutouts.

catalog.txt provides the stable IDs and grid order of page0..4.jpg.
For a matching ID, skins.json overrides the original artwork and name.
The extra and manor entries use their own larger grid below the original.
Heights in the metadata are world-space design heights (meters).
overhead/ contains paired views painted at the 60-degree combat angle.
depth.json records the fraction of screen height contributed by ground depth.
"""
from pathlib import Path
import json
import math

from PIL import Image, ImageFilter, ImageOps

src = Path(__file__).resolve().parent
out = src.parents[2] / 'tests/cyber_hare/data'
PAGES = [(4, 4)] * 3 + [(5, 4), (3, 2)]
BASE_PITCH = 128
BASE_COLUMNS = 10
EXTRA_PITCH = 144  # 130 px for the largest horns plus transparent margins.
EXTRA_COLUMNS = 8
MARGIN = 4

def render(tile,detail):
    tile=tile.convert('RGB')
    tile.thumbnail((320,320),Image.Resampling.BOX)
    def key(r,g,b):
        return r>174 and g<79 and b>125 and min(r,b)-g>94 and r+b-2*g>249
    silhouette=Image.new('L',tile.size)
    silhouette.putdata([0 if key(*p) else 255 for p in tile.getdata()])
    silhouette=silhouette.filter(ImageFilter.MedianFilter(3))
    tile.putalpha(silhouette)
    tile=tile.crop(tile.getbbox())
    tile.thumbnail((detail,detail),Image.Resampling.BOX)
    # Remove key spill on JPEG edges and limit each creature to a coherent palette.
    shape=tile.getchannel('A').point(lambda x:255 if x>135 else 0)
    edge=shape.filter(ImageFilter.MinFilter(3))
    rgb=Image.new("RGB",tile.size)
    rgb.putdata([(23,21,45) if not inside else (r,g,b) for (r,g,b,a),inside in zip(tile.getdata(),edge.getdata())])
    rgb=rgb.quantize(colors=36,dither=Image.Dither.NONE).convert('RGB')
    rgb.putalpha(shape)
    return rgb.crop(rgb.getbbox())

def relief(im):
    alpha=im.getchannel('A')
    heights=Image.new('L',im.size)
    heights.putdata([int(a*(.60+(r*2+g*3+b)/3825)) for r,g,b,a in im.getdata()])
    maps=[ImageOps.expand(heights,12).filter(ImageFilter.GaussianBlur(w)).load() for w in (1.3,5.3)]
    pixels=[]
    for y in range(12,12+im.height):
        for x in range(12,12+im.width):
            dx=sum((h[x-1,y]-h[x+1,y])*q for h,q in zip(maps,(.008,.031)))
            dy=sum((h[x,y+1]-h[x,y-1])*q for h,q in zip(maps,(.008,.031)))
            inv=127/math.sqrt(dx*dx+dy*dy+1)
            pixels.append((round(128+dx*inv),round(128+dy*inv),round(128+inv)))
    nm=Image.new('RGB',im.size);nm.putdata(pixels);nm.putalpha(alpha)
    return nm

def cutout(key):
    with Image.open(src / 'skins' / (key + '.png')) as im:
        art = im.convert('RGBA')
    if art.getbbox() != (0, 0, *art.size):
        raise ValueError(f'{key} must be cropped to the visible bounds')
    return art


def overhead(key, side):
    with Image.open(src/'overhead'/f'{key}_{side}.png') as file:
        art = file.convert('RGBA')
    bounds = art.getbbox()
    # Keep each pre-existing atlas slot and the actual 2.1 silhouette's aspect.
    padded = key in ('fat_zombie03', 'fat_zombie03_strong', 'crt_lasher', 'crt_shooter',
                     'crt_orb', 'interferer_a')
    if not bounds or (not padded and bounds != (0, 0, *art.size)) or max(art.size) > BASE_PITCH-2*MARGIN:
        raise ValueError(f'Invalid overhead frame for {key}/{side}')
    return art


def compile_atlas(output=out):
    items = [line.split(' ', 2) for line in (src / 'catalog.txt').read_text('utf8').splitlines()]
    skins = json.loads((src / 'skins.json').read_text('utf8'))
    ids = {key for key, _, _ in items}
    if len(items) != len(ids) or len(items) != sum(cols * rows for cols, rows in PAGES):
        raise ValueError('Expected one distinct catalog ID per original sprite')
    if set(skins) != {p.stem for p in (src / 'skins').glob('*.png')}:
        raise ValueError('Missing or unregistered PNG cutouts')
    additions = [key for key in skins if key not in ids]
    additions.sort(key=lambda key: skins[key]['design'])
    base_height = math.ceil(len(ids) / BASE_COLUMNS) * BASE_PITCH
    depth = json.loads((src/'overhead/depth.json').read_text('utf8'))
    if not depth.keys() <= ids.union(additions):
        raise ValueError('Unregistered overhead view')
    back_start = base_height + math.ceil(len(additions) / EXTRA_COLUMNS) * EXTRA_PITCH
    size = (BASE_PITCH * BASE_COLUMNS, back_start + math.ceil(len(depth)/BASE_COLUMNS)*BASE_PITCH)
    ink = Image.new('RGBA', size)
    norm = Image.new('RGBA', size, (128, 128, 255, 0))
    index = {}

    def place(key, name, art, pos, extra=False):
        if key in depth:
            art = overhead(key, 'front')
        pitch = EXTRA_PITCH if extra else BASE_PITCH
        columns = EXTRA_COLUMNS if extra else BASE_COLUMNS
        x = (pos % columns) * pitch + MARGIN
        y = (pos // columns) * pitch + MARGIN + (base_height if extra else 0)
        if min(art.size) <= 33 or max(art.size) > pitch - 2 * MARGIN or x + art.width > ink.width:
            raise ValueError(f'{key} does not fit in its cell: {art.size}')
        index[key] = dict(name=name, rect=[x, y, *art.size])
        if extra:
            metadata = skins[key]
            if metadata['height'] <= 0:
                raise ValueError(f'{key} has invalid height')
            for field in ('height', 'hover'):
                if field in metadata:
                    index[key][field] = metadata[field]
        ink.paste(art, (x, y))
        norm.paste(relief(art), (x, y))

    for page, (cols, rows) in enumerate(PAGES):
        with Image.open(src / f'page{page}.jpg') as atlas:
            for slot in range(rows * cols):
                pos = len(index)
                key, name, _ = items[pos]
                if key in skins:
                    art = cutout(key)
                    name = skins[key]['name']
                else:
                    c, r = slot % cols, slot // cols
                    box = (round(c*atlas.width/cols), round(r*atlas.height/rows),
                           round((c+1)*atlas.width/cols), round((r+1)*atlas.height/rows))
                    art = render(atlas.crop(box), 112 if key.startswith(('boss','elite_')) else 92)
                place(key, name, art, pos)
    for pos, key in enumerate(additions):
        entry = skins[key]
        if key != f"extra_{entry['design']}" and key != f"manor_{entry['design']}":
            raise ValueError(f'Unknown override ID: {key}')
        place(key, entry['name'], cutout(key), pos, extra=True)
    for i, (key, fraction) in enumerate(depth.items()):
        assert 0 < fraction < 1
        rear = overhead(key, 'back')
        x = (i % BASE_COLUMNS) * BASE_PITCH + MARGIN
        y = back_start + (i // BASE_COLUMNS) * BASE_PITCH + MARGIN
        ink.paste(rear, (x,y))
        norm.paste(relief(rear), (x,y))
        index[key].update(rear=[x, y, *rear.size], ground_share=fraction)
    assert len(index) == len(ids) + len(additions)
    assert ink.getchannel('A').tobytes() == norm.getchannel('A').tobytes()
    output.mkdir(parents=True, exist_ok=True)
    ink.save(output / 'monsters.png')
    norm.save(output / 'monsters_normal.png')
    (output / 'monsters.json').write_text(json.dumps(index, ensure_ascii=False, indent=2) + '\n',
                                           encoding='utf8', newline='\n')
    print('compiled', len(index), 'sprites', ink.size)


if __name__ == '__main__':
    compile_atlas()
