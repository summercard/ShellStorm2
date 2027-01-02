"""Pack pre-separated Nano Banana 3 transparent layers, never segment a character.
Run with Pillow. Optional argv[1] writes a contact sheet outside the project.
"""
from pathlib import Path
from PIL import Image, ImageFilter
import json,math,sys

HERE=Path(__file__).resolve().parent
OUT=HERE.parents[3]/'assets/art/pixel/zombie8'
LABELS='S SE E NE N NW W SW'.split()
NAMES='Core Head FootL FootR ArmL ArmR'.split()
CELL=128

def flat(frame):
    a=frame.getchannel('A').point(lambda n:255 if n>=128 else 0)
    frame.putalpha(a)
    return frame

def tangent(frame):
    # Approximate rounded normals in the interior of each supplied alpha silhouette.
    mask=frame.getchannel('A')
    depth=mask.filter(ImageFilter.GaussianBlur(3.3))
    n=Image.new('RGBA',frame.size,(128,128,255,0))
    p=depth.load()
    for x in range(1,CELL-1):
        for y in range(1,CELL-1):
            if not mask.getpixel((x,y)):continue
            u=(p[x-1,y]-p[x+1,y])*.018
            v=(p[x,y+1]-p[x,y-1])*.018
            k=126/math.sqrt(1+u*u+v*v)
            n.putpixel((x,y),(round(128+k*u),round(128+k*v),round(128+k),255))
    return n

def main():
    sys.path.insert(0,str(HERE.parent))
    from contacts import bake
    bank=Image.new('RGBA',(CELL*8,CELL*6))
    relief=Image.new('RGBA',bank.size,(128,128,255,0))
    board=Image.new('RGB',(CELL*4,CELL*2),'#203049')
    desc=dict(cell=CELL,origin=[64,113],height=98,bones=NAMES,faces=[])
    for face,label in enumerate(LABELS):
        rows=[]
        for j in ORDER[face]:
            layer=place(face,j)
            rect=layer.getbbox()
            assert rect is not None and min(rect[:2])>0 and max(rect[2:])<CELL-1,(label,j,rect)
            l,t,r,b=rect
            pivot=[(l+r)//2, round(t+(b-t)*[.75,.80,.24,.24,.30,.30][j])]
            rows.append(dict(joint=j,box=list(rect),pivot=pivot))
            at=(face*CELL,j*CELL)
            bank.paste(layer,at)
            relief.paste(tangent(layer),at)
            board.paste(layer,((face%4)*CELL,(face//4)*CELL),layer)
        desc['faces'].append(dict(label=label,parts=rows))
    OUT.mkdir(parents=True,exist_ok=True)
    bake(desc,'melee_chaser',bank)
    bank.save(OUT/'color.png')
    relief.save(OUT/'normal.png')
    (OUT/'rig.json').write_text(json.dumps(desc,separators=(',',':'))+'\n',encoding='utf8',newline='\n')
    if len(sys.argv)>1: board.resize((1024,512),Image.Resampling.NEAREST).save(sys.argv[1])

ORDER=[[2,3,0,1,4,5],[3,2,5,0,1,4],[3,5,0,2,1,4],[3,5,0,2,4,1],[5,4,2,3,0,1],[2,4,0,3,5,1],[2,4,0,3,1,5],[2,3,4,0,1,5]]
layers=[Image.open(HERE/f'layers-{k}.png').convert('RGBA') for k in [2,1,5,6,3,4]]
def place(face,j):
    x,y=face%4*680,face//4*765
    layer=layers[j].crop((x,y,x+680,y+765))
    # Use equal cell stride across all six model outputs. Compensate for
    # coincident far hands and boots at the shared profile anchors.
    dx,dy={(3,5):(-17,-9),(5,4):(17,-9),(6,4):(-3,-12),
           (6,2):(-10,-6),(2,5):(-2,0),(1,5):(-3,0),(7,4):(4,0)}.get((face,j),(0,0))
    result=Image.new('RGBA',(CELL,CELL))
    result.paste(flat(layer.resize((96,108),Image.Resampling.LANCZOS)),(16+dx,9+dy))
    return result

if __name__=='__main__':main()
