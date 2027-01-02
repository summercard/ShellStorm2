"""Check independently moving layers against duplicate opaque artwork, not box overlap."""
from itertools import combinations
from pathlib import Path
import json
from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[2] / 'assets/art/pixel/ensemble'


def check():
    bank = json.loads((ROOT/'index.json').read_text(encoding='utf8'))
    assert bank['fat_zombie03']['faces'] == bank['fat_zombie03_strong']['faces']
    count = 0
    for page in sorted({v['page'] for v in bank.values()}):
        with Image.open(ROOT/(page+'.png')) as atlas:
            for name, skin in bank.items():
                if skin['page'] != page:
                    continue
                size = skin['cell']
                for col, face in enumerate(skin['faces']):
                    layers = {}
                    for p in face['parts']:
                        j = p['joint']
                        x, y = size*col, size*(6*skin['row']+j)
                        tile = atlas.crop((x, y, x+size, y+size))
                        assert list(tile.getbbox()) == p['box']
                        layers[j] = tile
                    count += 1
                    for i, j in combinations(layers, 2):
                        a, b = layers[i], layers[j]
                        aa, bb = a.getchannel('A'), b.getchannel('A')
                        n = min(aa.histogram()[255], bb.histogram()[255])
                        overlap = ImageChops.darker(aa, bb)
                        if overlap.histogram()[255] < max(20, .25*n):
                            continue
                        r, g, blue, _ = ImageChops.difference(a,b).split()
                        error = ImageChops.add(ImageChops.add(r,g),blue)
                        same = sum(error.histogram(mask=overlap)[:25])
                        assert same < max(20, .25*n), (name, face['label'], i, j, same, n)
    assert count == len(bank)*8
    print('ENSEMBLE_OVERLAP_OK', count)


if __name__ == '__main__':
    check()
