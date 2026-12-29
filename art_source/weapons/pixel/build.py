"""Procedural pixel cutouts. +X forward, +Y right, +Z above the trigger.
Run with Pillow on a checkout to rebuild the three files in assets/art/pixel/weapons.
"""
import math, json
from pathlib import Path
from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageChops

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'assets/art/pixel/weapons'
INK = '#181a35'
ICE, STEEL, SLATE, DARK = '#f3fcff', '#b4c9dc', '#657c9d', '#34425e'
RED, YELLOW, ORANGE = '#fc5967', '#ffe06d', '#f48536'
BLUE, CYAN, GREEN, MINT = '#357de3', '#75edf2', '#53b974', '#acfd89'
PINK, VIOLET, WOOD = '#ff87c2', '#9967dd', '#ae6243'
IDS = """bp_pistol bp_shotgun bp_rifle bp_starter_rifle bp_machinegun bp_sprinkler
bp_sniper bp_launcher bp_charge bp_baseball_bat bp_greatblade bp_waraxe
attach_triple_muzzle attach_rubber_stock attach_scope attach_big_mag attach_fan attach_copy_sticker
focus_rail focus_rotary focus_twin focus_sight standby_feed scatter_flare
cluster_pod wing_drone field_turret""".split()


def paint(key, face):
    angle = math.pi * face / 8
    c, s = math.cos(angle), math.sin(angle)
    center = 112
    im = Image.new('RGBA', (224, 224))
    draw = ImageDraw.Draw(im)

    def xy(x, y, z):
        return (center + round(s*x - c*y), center + round(.866*(c*x + s*y) - .5*z))

    def shape(points, color, z=10, depth=6, border=True):
        shade = tuple(int(x*.62) for x in ImageColor.getrgb(color))
        pts = [xy(x,y,z) for x,y in points]
        for shift in range(depth, -1, -1):
            draw.polygon([(x,y+shift) for x,y in pts], fill=shade if shift else color,
                         outline=INK if border and shift in (0,depth) else None)

    def box(a,b,w,color,z=10,y=0,d=6,bevel=2):
        k=min(bevel, (b-a)/2, w)
        shape([(a,y-w+k),(a+k,y-w),(b-k,y-w),(b,y-w+k),(b,y+w-k),
               (b-k,y+w),(a+k,y+w),(a,y+w-k)],color,z,d)

    def mark(a,b,w,color,z=11,y=0):
        shape([(a,y-w),(b,y-w),(b,y+w),(a,y+w)],color,z,0,False)

    def disc(x,y,w,color,z=12,d=4):
        shape([(x+w*math.cos(i*math.pi/8),y+w*math.sin(i*math.pi/8)) for i in range(16)],color,z,d)

    def band(x,w,col=YELLOW):
        box(x,x+5,w,col,12,d=6,bevel=1)

    length=32
    if key=='bp_pistol':
        length=42
        box(-8,40,7,STEEL,11)
        box(-7,32,8,ICE,13)
        box(36,42,6,SLATE,11)
        band(32,8,RED)
        mark(0,26,3,SLATE,13)
        mark(3,25,1,CYAN,13)
        for x in [-4,0,4]:mark(x,x+1,2,RED,14,-5)
    elif key=='bp_shotgun':
        length=57
        for y in (-6,6):
            box(12,57,5,DARK,10,y)
            mark(22,54,1,STEEL,11,y-2)
            box(47,54,6,RED,12,y)
        box(-10,22,11,RED,13)
        box(17,25,12,YELLOW,14)
        for x in (-5,1,7):mark(x,x+3,5,WOOD,14)
        mark(-4,15,1,ICE,14,-7)
    elif key in ['bp_rifle','bp_starter_rifle']:
        first=key=='bp_starter_rifle'
        length=58 if first else 67
        coat=GREEN if first else ORANGE
        box(7,length,4,DARK,9)
        box(-17,4,8,WOOD,10)
        band(-18,8,SLATE)
        box(-5,30,8,STEEL,12)
        box(21,length-11,7,coat,13)
        for x in range(24,length-14,6):mark(x,x+2,4,DARK,14)
        box(length-7,length,6,SLATE,10)
        mark(-2,16,3,DARK,14)
        mark(0,13,1,YELLOW,15)
        if not first:box(3,19,5,DARK,21);mark(7,16,1,CYAN,22)
    elif key in ['bp_machinegun','bp_sprinkler']:
        tank=key=='bp_sprinkler'
        length=59
        box(1,length,8,DARK,10)
        for y in (-6,0,6):mark(30,55,1,STEEL,11,y)
        box(48,59,12 if tank else 9,BLUE if tank else ORANGE,12)
        box(-11,29,11,BLUE if tank else YELLOW,14)
        box(24,34,12,SLATE,14)
        if tank:
            box(-6,20,9,CYAN,17)
            mark(-3,16,2,ICE,18,-4)
            for y in range(-8,9,4):mark(52,55,1,ICE,14,y)
        else:
            for x,y in [(0,-4),(0,4),(8,0),(16,-4),(16,4)]:disc(x,y,4,ORANGE,15,1)
            band(40,9)
    elif key=='bp_sniper':
        length=82
        box(-16,82,3,SLATE)
        box(-18,20,7,PINK,11)
        band(-18,8,ICE)
        for x in range(23,68,9):band(x,4,RED)
        box(64,82,5,ICE,11)
        band(73,6,PINK)
        box(0,29,5,DARK,21)
        box(17,29,7,VIOLET,21)
        mark(20,27,3,CYAN,22)
    elif key=='bp_launcher':
        length=53
        box(5,length,11,DARK)
        box(-12,35,14,RED,16)
        band(43,13,ORANGE)
        for y in [-6,6]:
            box(-7,27,4,DARK,17,y,2)
            mark(-4,24,2,YELLOW,17,y)
        disc(31,0,3,ICE,17,1)
    elif key=='bp_charge':
        length=58
        box(3,length,9,VIOLET,11)
        box(-10,29,11,DARK,11)
        for x in [28,35,42]:band(x,10,CYAN)
        box(51,58,11,STEEL,13)
        disc(8,0,15,PINK,19)
        for x,y,col in [(4,-6,ICE),(6,6,RED),(14,1,YELLOW),(0,0,CYAN)]:disc(x,y,4,col,21,1)
    elif key in ['bp_baseball_bat','bp_greatblade','bp_waraxe']:
        length=76
        box(-12,75,3,WOOD,5,d=3)
        box(-13,-8,5,ORANGE,7,d=4)
        for x in [-6,0,6,12]:mark(x,x+2,2,STEEL,7)
        if key=='bp_baseball_bat':
            shape([(17,-3),(36,-8),(72,-8),(76,-4),(76,4),(72,8),(36,8),(17,3)],ORANGE)
            mark(38,69,1,YELLOW,11,-5)
            for x in [39,48,60]:disc(x,2,3,STEEL)
            band(26,6,RED)
        elif key=='bp_greatblade':
            shape([(20,-10),(74,-10),(70,-4),(78,-2),(65,10),(20,10)],ICE)
            box(21,65,6,SLATE)
            mark(26,59,2,CYAN,12)
            box(13,22,15,DARK,11)
            disc(18,0,5,BLUE)
        else:
            shape([(43,-21),(70,-16),(75,-10),(75,8),(66,25),(44,22),(53,12),(53,-9)],STEEL)
            box(46,68,10,DARK,11)
            disc(57,0,8,RED,14)
            disc(57,0,4,YELLOW,16)
            mark(49,65,2,ICE,13,18)
    elif key in ('attach_fan','focus_rotary'):
        disc(0,0,15,SLATE)
        count=3 if key=='attach_fan' else 6
        for i in range(count):
            t=math.tau*i/count
            disc(9*math.cos(t),9*math.sin(t),5 if count==3 else 4,CYAN if count==3 else DARK,14,1)
        disc(0,0,4,YELLOW,16)
    elif key=='attach_copy_sticker':
        for x in (5,0):
            box(x-11,x+11,11,ICE,11,-x,2)
            mark(x-6,x+6,2,RED,12,-x)
            mark(x-2,x+2,6,RED,12,-x)
    elif key in ('attach_big_mag','standby_feed'):
        box(-9,14,13,RED if key=='attach_big_mag' else BLUE)
        for x in [-4,2,8]:mark(x,x+2,10,YELLOW)
    elif key in ('attach_scope','focus_sight'):
        box(-15,13,6,DARK)
        disc(8,0,10,CYAN if key=='attach_scope' else RED)
        mark(5,10,2,ICE,14,-3)
    elif key in ('attach_triple_muzzle','focus_twin','focus_rail'):
        for y in {'attach_triple_muzzle':[-9,0,9],'focus_twin':[-6,6],'focus_rail':[0]}[key]:
            box(-9,17,4,STEEL,10,y)
            box(7,17,5,RED if key=='attach_triple_muzzle' else BLUE,11,y)
        box(-14,-5,12,DARK,12)
    elif key in ('attach_rubber_stock','scatter_flare'):
        shape([(-14,-5),(10,-14),(15,-14),(15,14),(10,14),(-14,5)],GREEN if key=='attach_rubber_stock' else ORANGE)
        band(10,14,DARK)
    elif key=='wing_drone':
        box(-3,20,3,DARK)
        box(-9,5,23,STEEL)
        for y in [-17,17]:
            disc(0,y,9,DARK)
            disc(0,y,6,CYAN,14,2)
        box(-9,10,8,BLUE,14)
        mark(-5,6,3,ICE,15)
    elif key in ('cluster_pod','field_turret'):
        disc(0,0,17,SLATE)
        disc(0,0,13,ORANGE,17)
        if key=='cluster_pod':
            for x,y in [(-5,-5),(-5,5),(5,-5),(5,5)]:disc(x,y,4,DARK,19,1)
        else:
            box(1,25,4,DARK,20)
            band(18,6,RED)
            disc(-1,0,9,RED,21)
    else:raise ValueError(key)
    alpha=im.getchannel('A')
    border=alpha.filter(ImageFilter.MaxFilter(3))
    tinted=Image.new('RGBA',im.size,INK)
    tinted.paste(im,mask=alpha)
    tinted.putalpha(border)
    x,y,r,b=border.getbbox()
    assert min(x,y)>0 and max(r,b)<224
    im=tinted.crop((x,y,r,b))
    relief=im.getchannel('A').filter(ImageFilter.GaussianBlur(2))
    norm=Image.new('RGBA',im.size,(128,128,255,0))
    field=relief.load()
    for u in range(im.width):
        for v in range(im.height):
            if im.getpixel((u,v))[3]:
                nx=field[max(0,u-1),v]-field[min(u+1,im.width-1),v]
                ny=field[u,min(v+1,im.height-1)]-field[u,max(0,v-1)]
                scale=127/math.sqrt(nx*nx+ny*ny+96*96)
                norm.putpixel((u,v),(128+round(scale*nx),128+round(scale*ny),128+round(scale*96),255))
    muzzle=xy(length,0,6)
    return im,norm,[x-center,y-center,muzzle[0]-center,muzzle[1]-center]


def build():
    OUT.mkdir(exist_ok=True, parents=True)
    index={id:[None]*16 for id in IDS}
    boxes=[(key,face,*paint(key,face)) for key in IDS for face in range(16)]
    boxes.sort(key=lambda item:-item[2].height)
    sheet=Image.new('RGBA',(1024,2048))
    normal=Image.new('RGBA',sheet.size,(128,128,255,0))
    x=y=2
    h=0
    for key,face,im,norm,offsets in boxes:
        if x+im.width+2>sheet.width:
            y+=h+4
            x,h=2,0
        h=max(h,im.height)
        assert y+h+2<=sheet.height
        sheet.paste(im,(x,y))
        normal.paste(norm,(x,y))
        index[key][face]=[x,y,*im.size,*offsets]
        x+=im.width+4
    assert ImageChops.difference(sheet.getchannel('A'),normal.getchannel('A')).getbbox() is None
    sheet.save(OUT/'arsenal.png')
    normal.save(OUT/'arsenal_normal.png')
    (OUT/'arsenal.json').write_text(json.dumps(index,separators=(',',':'))+'\n', encoding='utf8')
    print(len(IDS),len(boxes), y+h)


if __name__ == '__main__':
    build()
