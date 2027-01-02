"""Bake pixel-space attachment limits from the already separated native layers.

Offline only. Requires numpy, OpenCV and Pillow. No image or artist pivot is
modified. Runtime uses one short list of contact points for the selected view.
"""
from pathlib import Path
import json
import math

import cv2
import numpy as np
from PIL import Image

CELL = 128


def regions(mask):
    # Several paws or legs may share one rigid layer. Treat each substantial
    # island as a separate attachment rather than using the bounding-box centre.
    n, labels, stats, _ = cv2.connectedComponentsWithStats(mask, connectivity=8)
    out = []
    for i in range(1, n):
        if stats[i, 4] < 16:
            continue
        component = (labels == i).astype(np.uint8)
        inside = cv2.distanceTransform(component, cv2.DIST_L2, 5)
        outside = cv2.distanceTransform(1-component, cv2.DIST_L2, 5)
        out.append((int(stats[i, 4]), inside, inside-outside))
    return sorted(out, key=lambda x:-x[0])


def anchor(field, x, y):
    # Favour wide contacts, while staying near the shared boundary.
    dx, dy = max(0,x-10), max(0,y-10)
    patch = field[dy:y+11,dx:x+11]
    ys,xs = np.ogrid[dy:dy+patch.shape[0], dx:dx+patch.shape[1]]
    score = np.minimum(patch, 8) - np.hypot(xs-x,ys-y)*.66
    yy,xx = np.unravel_index(np.argmax(score),score.shape)
    return int(xx+dx),int(yy+dy),float(patch[yy,xx])


def attach(name, parts):
    groups = {j:regions(np.uint8(np.asarray(im)[:,:,3]>=128)) for j,im in parts.items()}
    groups = {j:g for j,g in groups.items() if g}
    if not groups:
        return []
    # Grow a spanning tree through the strongest opaque overlap. A hidden
    # forearm may seat on the head or shoulder rather than on the torso.
    fixed = [0 if 0 in groups else max(groups,key=lambda j:groups[j][0][0])]
    result = []
    best = {}
    while len(fixed)<len(groups):
        parent = fixed[-1]
        for j in groups:
            if j in fixed:
                continue
            for i,(_,_,child) in enumerate(groups[j]):
                for _,field,other in groups[parent]:
                    shared = np.minimum(child,other)
                    index = shared.argmax()
                    value = float(shared.flat[index])
                    if (j,i) not in best or value > best[j,i][0]:
                        best[j,i] = (value,parent,field,index)
        j = max((k for k in groups if k not in fixed),key=lambda k:best[k,0][0])
        fixed.append(j)
        for i,(_,field,_) in enumerate(groups[j]):
            value,par,outer,index = best[j,i]
            if value < -6:
                continue
            y,x = divmod(int(index),CELL)
            ax,ay,ar = anchor(outer,x,y)
            bx,by,br = anchor(field,x,y)
            if min(ar,br) < 1:
                continue
            # Reserve an overlapping band on both sides for subpixel sampling.
            # A little more underlap is needed below the red sweatshirt.
            inset = 4.5 if name=='melee_chaser' and j in (2,3) else 3.25
            limit = max(0.,(ar+br)*.97-inset)
            result.append([par,j,ax,ay,bx,by,round(limit,2)])
    return result


# Thin, shared layers (both arms on one layer, wheeled feet, lid or
# cables) can have mutually opposing contact normals. These views need
# simultaneous registration against the whole silhouette. Digits use S..SW.
BUNDLES = {
    'interferer_a': '7',
    'boss': '07',
    'boss_abyss_archivist_95': '147',
    'boss_hollow_choir_85': '03457',
    'boss_monitor002': '4',
    'egt_blobulin': '345',
    'egt_blobuloid': '26',
    'egt_bullet_kin': '4',
    'egt_chance_kin': '013457',
    'egt_chancebulon': '013457',
    'egt_grenat': '4',
    'egt_gun_fairy': '135',
    'egt_gun_nut': '7',
    'egt_gunsinger': '0123457',
    'egt_nitra': '345',
    'egt_spirat': '04',
    'egt_veteran_shotgun': '047',
    'elite_blackneedle': '0123567',
    'elite_iron_carapace': '013457',
    'elite_returning_king': '0267',
    'extra_75': '06',
    'extra_76': '2',
    'extra_78': '01357',
    'extra_80': '2356',
    'extra_84': '4',
    'manor_107': '246',
    'manor_108': '07',
    'manor_86': '0',
    'manor_95': '23456',
    'manor_96': '067',
    'serpent_rider': '4',
}


def translation_box(parts):
    # Find an envelope of integer displacements whose Cartesian product
    # preserves all visible connections. This is done only during packing.
    from itertools import product
    import functools
    masks = {j:np.uint8(np.asarray(pic)[:,:,3]>=128) for j,pic in parts.items()}
    ids = sorted(masks)
    root = ids[0]
    @functools.lru_cache(maxsize=384)
    def shifted(j,x,y):
        return cv2.warpAffine(masks[j],np.float32([[1,0,x],[0,1,y]]),(CELL,CELL),flags=cv2.INTER_NEAREST)
    @functools.lru_cache(maxsize=8192)
    def cost(offsets):
        union = np.zeros((CELL,CELL),np.uint8)
        for j,(x,y) in zip(ids,offsets):
            union |= shifted(j,x,y)
        _,_,stats,_ = cv2.connectedComponentsWithStats(union,connectivity=8)
        sizes = [int(v) for v in stats[1:,4] if v>=16]
        return sum(sizes) - max(sizes, default=0)
    rest = [(0,0)]*len(ids)
    # Correct an already detached boot or fitting before assigning travel.
    for _ in range(3):
        start = cost(tuple(rest))
        if start==0:
            break
        trial = list(rest)
        best = (start,0)
        for i in range(1,len(ids)):
            for dx,dy in product(range(-7,8),repeat=2):
                cur = list(rest)
                cur[i] = dx,dy
                score = cost(tuple(cur)),dx*dx+dy*dy
                if score < best:
                    trial,best = cur,score
        if rest==trial:
            break
        rest = trial
    choices = [[v] for v in rest]
    limit = cost(tuple(rest))
    bounds = [[x,y,x,y] for x,y in rest]
    for _ in range(4):
        for i in range(1,len(ids)):
            for axis in (1,0,3,2):
                probe = list(bounds[i])
                probe[axis] += -1 if axis<2 else 1
                x,y,r,b = probe
                options = list(product(range(x,r+1),range(y,b+1)))
                new = [v for v in options if v not in choices[i]]
                trial = list(choices)
                trial[i] = new
                if math.prod(map(len,trial))>500:
                    continue
                if all(cost(offsets)<=limit for offsets in product(*trial)):
                    bounds[i],choices[i] = probe,options
    return [[ids[i],*bounds[i]] for i in range(1,len(ids))]


def bake(info, name, sheet):
    row = int(info.get('row',0))*6
    for view,face in enumerate(info['faces']):
        parts = {}
        for part in face['parts']:
            j = part['joint']
            x,y = view*CELL,(row+j)*CELL
            parts[j] = sheet.crop((x,y,x+CELL,y+CELL))
        face.pop('travel',None)
        face.pop('contacts',None)
        if str(view) in BUNDLES.get(name,'') and 0 in parts:
            face['travel'] = translation_box(parts)
        # Floating paper charms, spray and foam are intentional.
        elif name not in ('elite_seven_signs','egt_green_bookllet','egt_blobulon'):
            face['contacts'] = attach(name,parts)


def main():
    folder = Path(__file__).resolve().parents[3]/'assets/art/pixel'
    for path in [folder/'zombie8/rig.json',folder/'ensemble/index.json']:
        single = path.name=='rig.json'
        data = json.loads(path.read_text(encoding='utf8'))
        bank = {'melee_chaser':data} if single else data
        for name,info in bank.items():
            with Image.open(path.parent/('color.png' if single else info['page']+'.png')) as sheet:
                bake(info,name,sheet)
        path.write_text(json.dumps(data,sort_keys=not single,separators=(',',':'))+'\n',
                        encoding='utf8',newline='\n')


if __name__=='__main__':
    main()
