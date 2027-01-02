"""Pack only native Nano Banana 3 layer outputs into Godot skin atlases.

Run Python 3 + Pillow in this directory. Optional --proof DIR saves QA boards outside
the project. The turn sheets are registration and ordering references only.
"""
from pathlib import Path
import argparse
import math
from functools import lru_cache
import json
from PIL import Image, ImageChops, ImageStat, ImageFilter
import sys

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[3] / 'assets/art/pixel/ensemble'
sys.path.insert(0, str(HERE.parent / 'zombie8'))
from build import tangent
sys.path.insert(0, str(HERE.parent))
from contacts import bake

CAST = json.loads((HERE/'cast.json').read_text(encoding='utf8'))
VIEWS = 'S SE E NE N NW W SW'.split()
BONES = 'Core Head FootL FootR ArmL ArmR'.split()
CELL = 128
MAPS = {6:[1,0,4,5,2,3],4:[0,4,5,1],3:[0,1,4]}
ORDER = [[2,3,0,1,4,5],[3,2,5,0,1,4],[3,5,0,2,1,4],[3,5,0,2,4,1],
         [5,4,2,3,0,1],[2,4,0,3,5,1],[2,4,0,3,1,5],[2,3,4,0,1,5]]


def separators(image, n):
    # Select intercell gutters, allowing for slight drift in the model's grid.
    w = image.width
    pitch = w/n
    ink = list(image.resize((w,1),Image.Resampling.BOX).getdata())
    result = [0]
    for k in range(1,n):
        x = round(k*pitch)
        radius = round(pitch*.17)
        result.append(min(range(x-radius,x+radius),key=lambda i:
            sum(ink[i-1:i+2])+abs(i-x)*.1))
    return result+[w]


def layout(sheet, columns=8, rows=4):
    mask = sheet.getchannel('A')
    mask = mask.point(lambda a:255 if a>=128 else 0)
    ys = separators(mask.transpose(Image.Transpose.TRANSPOSE),rows)
    for t,b in zip(ys,ys[1:]):
        xs = separators(mask.crop((0,t,mask.width,b)),columns)
        yield [(l,t,r,b) for l,r in zip(xs,xs[1:])]


def snap(pic):
    pic.putalpha(pic.getchannel('A').point(lambda v:255 if v>=128 else 0))
    return pic


def anchor(j,box):
    l,t,r,b = box
    return [(l+r)//2,round(t+(b-t)*[.74,.78,.25,.25,.31,.31][j])]


def order(parts, ref, view):
    # Prefer the draw order which best reproduces this specific view where
    # model layers overlap (e.g. an arm crossing a shield or a wing behind a head).
    preferred = [j for j in ORDER[view] if j in parts]
    tiny = {j:img.resize((40,40),Image.Resampling.NEAREST) for j,img in parts.items()}
    target = ref.resize((40,40),Image.Resampling.NEAREST)
    def score(seq):
        canvas = Image.new('RGB',(40,40))
        for j in seq:
            canvas.paste(tiny[j],mask=tiny[j])
        diff = ImageChops.difference(canvas,target.convert('RGB'))
        err = sum(ImageStat.Stat(diff,target.getchannel('A')).sum)
        return err
    seq = preferred
    # Insertion passes avoid a factorial search across six joints.
    for j in preferred:
        tail = [k for k in seq if k != j]
        seq = min([seq]+[tail[:i]+[j]+tail[i:] for i in range(len(tail)+1)],key=score)
    return seq

def unique_bindings(tiles, stack):
    """Preserve the assembled pixels. Reject copies on separately moving bones.

    Layers come from the model. Shared coverage is allowed for occlusion fills.
    A second copy of the same painted feature is never useful as a fill.
    """
    initial = sum(tiles[j].getchannel("A").histogram()[255] for j in stack)
    before = composite(tiles, stack)
    for i in reversed(range(len(stack))):
        lower = stack[i]
        under = tiles[lower]
        for upper in stack[i+1:]:
            over = tiles[upper]
            a, b = under.getchannel('A'), over.getchannel('A')
            common = ImageChops.darker(a, b)
            n = min(a.histogram()[255], b.histogram()[255])
            if n == 0 or common.histogram()[255] < max(8, n*.12):
                continue
            r, g, blue, _ = ImageChops.difference(under, over).split()
            error = ImageChops.add(ImageChops.add(r, g), blue)
            match = ImageChops.darker(common, error.point(lambda x:255 if x <= 24 else 0))
            same = match.histogram()[255]
            if same < max(6, .12*n):
                continue
            # Preserve the exact visible copy and a hidden, differently coloured
            # underpainting. Avoid leaving a thin duplicate border at the joint.
            if same >= n*.53:
                cover = common
            else:
                cover = ImageChops.darker(common, match.filter(ImageFilter.MaxFilter(5)))
            under.putalpha(ImageChops.subtract(a,cover))
    # Small remnants of an occluded layer must not orbit as loose pixels.
    # Bind each such remnant to the nearest depth neighbour as one unit.
    keep = [j for j in stack if tiles[j].getbbox()]
    for j in keep.copy():
        if j == 0 or tiles[j].getchannel('A').histogram()[255] >= 32:
            continue
        i = keep.index(j)
        k = keep[i+1] if i+1<len(keep) else keep[i-1]
        tiles[k] = composite(tiles,[j,k] if i+1<len(keep) else [k,j])
        keep.remove(j)
    assert composite(tiles,keep).tobytes() == before.tobytes()
    # A partly hidden far arm may itself uncover a copy of a nearer limb.
    # Iterate until the masks are stable. Each pass removes coverage or a joint.
    if sum(tiles[j].getchannel('A').histogram()[255] for j in keep) < initial:
        return unique_bindings(tiles, keep)
    return keep


def composite(tiles, seq):
    result = Image.new('RGBA',(CELL,CELL))
    for j in seq:
        result.paste(tiles[j],mask=tiles[j])
    return result


CRT = {
    'crt_lasher': ['Cabinet','Eye','Left','Right','Lash','Aerials'],
    'crt_shooter': ['Cabinet','Eye','Left','Right','Front','Aerials'],
    'crt_orb': ['Hub','Front','Left','Right','Bottom','Top'],
    'interferer_a': ['Hub','Front','Left','Right','Cables','Top'],
}


@lru_cache(maxsize=6)
def lead(index):
    # Whole native layers. Socket and tip are expressed in local part UVs.
    file = HERE/'p09'/'crt_lasher'/f'legs-{index}.png'
    with Image.open(file) as layer:
        return layer.crop(layer.getchannel('A').point(lambda a:255 if a>=128 else 0).getbbox())


def cable_rig(tiles, name, view):
    # The two mono CRTs share a six-socket undercarriage. Two alternating
    # walking groups plus an independent striking lead / forefoot.
    l,t,r,b = tiles[0].getbbox()
    cx = (l+r)//2
    pivots = {}
    for j in (2,3,4):
        tiles[j] = Image.new('RGBA',(CELL,CELL))
    # Roots stay behind the cabinet. Keep all tips inside the same 128px cell.
    wide = (r-l)//2
    reach = min(51,wide+18,cx-13,115-cx)
    sockets = [
        (cx-wide+18,48,cx-reach,62,1), (cx+wide-18,48,cx+reach,62,3),
        (cx-wide+20,60,cx-reach+2,89,1), (cx+wide-20,60,cx+reach-2,89,3),
        (cx-9,b-28,cx-21,109,2), (cx+7,b-28,cx+29,109,5)]
    # The articulated plug changes mounting side with the camera octant.
    active = (5,3,3,1,0,0,2,4)[view] if name=='crt_lasher' else 5
    ends = ((.79,.18,.13,.91),(.79,.09,.15,.91),(.21,.18,.87,.91),
            (.13,.12,.95,.88),(.12,.11,.88,.91),(.90,.12,.06,.89))
    for num,(x,y,ex,ey,piece) in enumerate(sockets):
        j = 4 if num==active else 2+num%2
        if j==4:
            pivots[4] = [x,y]
            if name=='crt_lasher':
                piece = 4 if ex>x else 6
                if num<2:
                    ey = 31
                elif num>=4:
                    ex = cx + (35 if ex>x else -35)
        pic = lead(piece)
        ax,ay,tx,ty = ends[piece-1]
        vx,vy = (tx-ax)*pic.width,(ty-ay)*pic.height
        angle = math.atan2(vy,vx)-math.atan2(ey-y,ex-x)
        k = math.hypot(ex-x,ey-y)/math.hypot(vx,vy)
        # Register the entire part by its socket, with uniform scale.
        u,v = math.cos(angle)/k,math.sin(angle)/k
        matrix = (u,-v,ax*pic.width-u*x+v*y, v,u,ay*pic.height-v*x-u*y)
        mip = pic.resize((round(pic.width*k),round(pic.height*k)),Image.Resampling.LANCZOS)
        sx,sy = mip.width/pic.width,mip.height/pic.height
        m = [n*(sx if i<3 else sy) for i,n in enumerate(matrix)]
        placed = mip.transform((CELL,CELL),Image.Transform.AFFINE,m,Image.Resampling.BICUBIC)
        tiles[j].alpha_composite(snap(placed))
    return pivots


def pack_shards(folder):
    # These are individual pieces supplied in a native 7x2 sheet. Never cut
    # a fragment from the live skin. Store cases first, then detached glass.
    sheet = Image.open(folder/'shards.png')
    atlas = Image.new('RGBA',(7*64,2*64))
    normal = Image.new('RGBA',atlas.size,(128,128,255,0))
    for row,boxes in enumerate(layout(sheet,7,2)):
        for col,box in enumerate(boxes):
            part = sheet.crop(box)
            bounds = part.getchannel('A').point(lambda v:255 if v>=128 else 0).getbbox()
            part = part.crop(bounds)
            edge = (40,28)[row]
            part.thumbnail((edge,edge),Image.Resampling.LANCZOS)
            tile = Image.new('RGBA',(CELL,CELL))
            tile.paste(snap(part),(64-part.width//2,64-part.height//2))
            loc = col*64,row*64
            rect = 32,32,96,96
            atlas.paste(tile.crop(rect),loc)
            normal.paste(tangent(tile).crop(rect),loc)
    atlas.save(OUT/'crt_break.png')
    normal.save(OUT/'crt_break_n.png')


def dedicated_sheet(folder):

    # The new reference is four by two, from a 60-degree game camera.
    turn = Image.open(folder/'turn.png')
    layers = [Image.open(folder/f'layers-{i}.png') for i in range(1,7)]
    assert all(im.size==turn.size and im.mode=='RGBA' for im in layers)
    return turn,layers,[rect for row in layout(turn,4,2) for rect in row]


def page(key, proof):
    group = HERE/key
    layers = [Image.open(p) for p in sorted(group.glob('layers-*.png'))]
    turn = Image.open(group/'turn.png')
    assert all(im.size==turn.size and im.mode=='RGBA' for im in layers)
    atlas = Image.new('RGBA',(8*CELL,24*CELL))
    normal = Image.new('RGBA',atlas.size,(128,128,255,0))
    board = Image.new('RGB',(8*CELL,4*CELL),'#203248')
    bank = {}
    for row,boxes in enumerate(layout(turn)):
        desc = CAST[key][row]
        active_turn, active_layers = turn, layers
        name = desc['id']
        joints = MAPS[len(layers)]
        if name in ('fat_zombie03','fat_zombie03_strong'):
            active_turn,active_layers,boxes = dedicated_sheet(HERE/'p00/fat21')
        if name in CRT:
            active_turn,active_layers,boxes = dedicated_sheet(group/name)
            joints = list(range(6))
            if name == 'crt_orb':
                pack_shards(group/name)
        faces = []
        bank[desc['id']] = dict(cell=CELL,origin=[64,113],height=98,bones=BONES,
                              profile=desc['profile'],page=key,row=row,faces=faces)
        if name in CRT:
            bank[name].update(mechanism=name, roles=CRT[name])
        for view,rect in enumerate(boxes):
            ref = active_turn.crop(rect)
            parts = [im.crop(rect) for im in active_layers]
            mask = parts[0].getchannel('A')
            for part in parts[1:]:
                mask = ImageChops.lighter(mask,part.getchannel('A'))
            l,t,r,b = mask.point(lambda a:255 if a>=128 else 0).getbbox()
            scale = min(98/(b-t),120/(r-l))
            size = round((r-l)*scale),round((b-t)*scale)
            pos = (64-size[0]//2,113-size[1])
            def pack(im):
                layer = Image.new('RGBA',(CELL,CELL))
                cell = im.crop((l,t,r,b)).resize(size,Image.Resampling.LANCZOS)
                layer.paste(snap(cell),pos)
                return layer
            tiles = {}
            for j,part in zip(joints,parts):
                piece = pack(part)
                # The tank carrier leans all the way to its knees in the two
                # diagonal references. Seat the head back over the shoulders.
                if desc['id']=='exploder' and view in (1,7) and j==1:
                    piece = ImageChops.offset(piece,-5 if view==1 else 5,-21)
                if piece.getchannel('A').histogram()[255] >= 5:
                    tiles[j] = piece
            assert tiles,(key,row,view)
            entries = []
            stack = order(tiles,pack(ref),view)
            mounts = {}
            if name in ('crt_lasher','crt_shooter'):
                mounts = cable_rig(tiles,name,view)
                stack = [j for j in (2,3,4,0,1,5) if j in tiles]
            if desc['id']=='exploder' and view in (1,7):
                stack.remove(1)
                stack.append(1)
            stack = unique_bindings(tiles,stack)
            for j in stack:
                tile = tiles[j]
                box = tile.getbbox()
                entries.append(dict(joint=j,box=box,pivot=mounts.get(j,anchor(j,box))))
                loc = (view*CELL,(row*6+j)*CELL)
                atlas.paste(tile,loc)
                if name in CRT:
                    assert min(box[:2])>0 and max(box[2:])<128,(name,view,j,box)
                normal.paste(tangent(tile),loc)
                board.paste(tile,(view*CELL,row*CELL),tile)
            faces.append(dict(label=VIEWS[view],parts=entries))
            if (name in CRT or name in ('fat_zombie03','fat_zombie03_strong')) and view in (0,4):
                fallback = HERE.parent/'overhead'/(desc['id']+('_front.png' if view==0 else '_back.png'))
                with Image.open(fallback) as legacy:
                    thumb = Image.new('RGBA',legacy.size)
                art = composite(tiles,stack)
                art = art.crop(art.getbbox())
                art.thumbnail(thumb.size,Image.Resampling.NEAREST)
                thumb.paste(art,((thumb.width-art.width)//2,thumb.height-art.height))
                thumb.save(fallback)
    for name,info in bank.items():
        bake(info,name,atlas)
    assert atlas.getchannel('A').tobytes()==normal.getchannel('A').tobytes()
    atlas.save(OUT/(key+'.png'))
    normal.save(OUT/(key+'_n.png'))
    if proof:
        proof.mkdir(exist_ok=True,parents=True)
        board.save(proof/(key+'.png'))
    return bank


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument('--proof',type=Path)
    cli.add_argument('pages',nargs='*')
    args = cli.parse_args()
    OUT.mkdir(exist_ok=True,parents=True)
    path = OUT/'index.json'
    bank = json.loads(path.read_text(encoding='utf8')) if args.pages and path.exists() else {}
    for key in args.pages or CAST:
        assert key in CAST
        bank.update(page(key,args.proof))
        print(key,'packed',flush=True)
    path.write_text(json.dumps(bank,sort_keys=True,separators=(',',':'))+'\n',encoding='utf8',newline='\n')


if __name__=='__main__':
    main()
