"""Build 16 separate layered pixel poses for the 60 degree expedition camera.

Centimetre-scale local coordinates: x across, y up, z forward. The same
geometry and weapon axis are projected into every 160 px tile. Requires
NumPy and Pillow. Use --preview PATH to inspect the sheet without exporting.
"""
import argparse
import json
import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter, ImageOps
from cubism.export_cubism import DATA, LABELS
from export_psd import write_psd

ROOT = Path(__file__).resolve().parent
SIZE = 160
PITCH = math.radians(60)
H, V = math.cos(PITCH), math.sin(PITCH)
GROUND = 109
RIGHT_HAND = (-27, 34, 14)
LEFT_HAND = (38, 29, 6)
GRIP = (RIGHT_HAND[0], RIGHT_HAND[1]+16, RIGHT_HAND[2])
GUN_X = GRIP[0]+2
GUN_Z = -2
GUN_Y = GRIP[1]+9
MUZZLE = (GUN_X, GUN_Y, 59+GUN_Z)
INK = (19, 22, 46)


def ramp(s):
    return np.array([list(bytes.fromhex(t)) for t in s.split()], dtype=np.uint8)


SNOW = ramp("596286 8491b3 acbcda dee7f8 f7faff ffffff")
SMOKE = ramp("242641 3a405b 626c91 8c9ac2 b4c1dc dce3fa")
RED = ramp("681939 a01e43 d62e4c f93e56 ff5965 ff95a0")
METAL = ramp("11152d 252945 364265 4c567a 6b7799 929bbc")
GLASS = ramp("060a1d 080e21 0b162b 0d1932 172541 304259")
CYAN = ramp("126399 0b96d2 19bcfc 44dfff 7df6ff bdfbff")
Y, X = np.indices((SIZE,SIZE), dtype=float)
EYE = np.eye(3)


def unit(a):
    return a / np.maximum(1.e-9,np.linalg.norm(a,axis=-1,keepdims=True))


def shaft(start,end):
    d = np.subtract(end,start)
    f = unit(d)
    right = unit(np.cross(f,(0.,0.,1.)))
    return np.array([right,f,np.cross(right,f)])


class Canvas:
    def __init__(self,i):
        angle = math.tau*i/16
        s,c = math.sin(angle), math.cos(angle)
        self.cam = np.array([[c,0,s],[s*V,H,-c*V],[-s*H,V,c*H]])
        self.ray = self.cam[2]
        self.grid = (X-79.5)[...,None]*self.cam[0]+(GROUND-.5-Y)[...,None]*self.cam[1]
        self.parts = {}
        self.i = i

    def project(self,p):
        x,y,_ = self.cam@p
        return [round(79.5+x), round(GROUND-.5-y)]

    def start(self,name):
        self.name = name
        self.z = np.full(X.shape, -1.e6)
        self.art = np.zeros(X.shape+(4,),dtype=np.uint8)
        self.parts[name] = self.art

    def solid(self,center,radii,colors=SNOW,axes=EYE,box=False):
        # Intersect parallel eye rays with the local ellipsoid or oriented box.
        q = ((self.grid-center)@axes.T)/radii
        d = (self.ray@axes.T)/radii
        if box:
            lo = (-1.-q)/np.where(abs(d)<1e-9,1e-9,d)
            hi = (1.-q)/np.where(abs(d)<1e-9,1e-9,d)
            depth = np.minimum(np.maximum(lo,hi),1.e4).min(axis=2)
            good = depth>=np.minimum(lo,hi).max(axis=2)
        else:
            k = q@d
            disc = k*k - (d@d)*((q*q).sum(axis=2)-1.)
            depth = (-k+np.sqrt(disc.clip(min=0)))/(d@d)
            good = disc>=0
        good &= depth>self.z
        self.z[good] = depth[good]
        p = q+depth[...,None]*d
        if box:
            n = EYE[np.argmax(abs(p),axis=-1)]*np.sign(p)
        else:
            n = unit(p/radii)
        n = n@(axes@self.cam.T)
        l = n@np.array([-.41,.58,.70])
        level = np.digitize(l, [-.35,-.12,.14,.43,.81])
        self.art[good,:3] = colors[level[good]]
        self.art[good,3] = 255
        return good, np.moveaxis(p,-1,0),level

    def tint(self,mask,color):
        self.art[mask,:3] = color[mask] if np.ndim(color)==3 else color

    def finish(self):
        tile = Image.fromarray(self.art)
        if not tile.getbbox():
            del self.parts[self.name]
            return
        mask = tile.getchannel('A')
        border = mask.filter(ImageFilter.MaxFilter(3))
        out = Image.new('RGBA',mask.size,INK)
        out.putalpha(border)
        out.alpha_composite(tile)
        self.parts[self.name]=out

    def head(self):
        self.start("Head")
        # The helmet is tipped slightly up so the visor still reads at play size.
        t = math.radians(22)
        a,b = math.cos(t),math.sin(t)
        axes = np.array([[1,0,0],[0,a,-b],[0,b,a]])
        good,(x,y,z),level=self.solid((0,67,0),(26,24.5,24),SNOW,axes)
        self.tint(good & (abs(x)<.018),SMOKE[np.minimum(5,level+2)])
        self.tint(good & (abs(x)>.018) & (abs(x)<.064),SNOW[np.maximum(1,level-1)])
        # The oval glass wraps around the shell; the red gasket follows it.
        panel = z - .06*y - .15*y*y
        self.tint(good & (panel>.456),SMOKE[level])
        self.tint(good & (panel>.511),METAL[level])
        self.tint(good & (panel>.556),RED[np.maximum(0,level-2)])
        glass = good & (panel>.59)
        self.tint(glass,GLASS[np.minimum(level,4)])
        self.tint(glass & (y>.36) & (y+x*.13<.49), (43,62,94))
        self.tint(glass & (y>.395) & (x<-.24) & (x>-.53), (126,153,188))
        self.tint(glass & (y<-.50),(29,38,63))
        self.head_depth=self.z.copy()
        self.finish()
        eye = np.maximum(abs(abs(x)-.295)-.083, abs(y+.05)-.22)
        if np.count_nonzero(glass & (eye<=0))>4:
            self.start("Eyes")
            for cut,col in [(.080,(13,58,119)),(.044,(0,126,241)),(.00,(23,211,255)),(-.028,(127,250,255))]:
                self.art[glass & (eye<cut)]=(*col,255)
            self.parts["Eyes"]=Image.fromarray(self.art)

    def ear(self,side,n):
        self.start("Ear"+n)
        a=(side*12,83,-6)
        b=(side*20,120,-9)
        g,(x,y,z),level=self.solid(np.add(a,b)/2,(8.1,23.3,6.7),SNOW,shaft(a,b))
        # The local forward axis on both ears points out of the inner cup.
        oval=(x/.60)**2+((y-.11)/.72)**2
        cup=g & (z>0) & (oval<1)
        self.tint(cup,SMOKE[np.minimum(level,4)])
        self.tint(cup & (oval<.71),SNOW[np.clip(3-level//3,1,3)])
        self.tint(cup & (abs(x)<.29) & (y>.0) & (y<.47), (182,194,224))
        self.art[self.z < self.head_depth] = 0
        self.finish()

    def body(self):
        self.start('Suit')
        g,(x,y,z),lvl=self.solid((0,31,-2),(18,21,16))
        self.tint(g & (abs(x)<.06) & (z>0),SMOKE[lvl])
        self.tint(g & (abs(x)>.38) & (abs(x)<.53) & (abs(y)<.4) & (z>0),RED[lvl])
        self.solid((0,44,-4),(18.3,7,16),SMOKE)
        self.solid((0,46,-5),(19,7,16))
        self.finish()
        for s,n in [(-1,'1'),(1,'2')]:
            self.start('Boot'+n)
            self.solid((s*12,5,4),(10,6,14),RED)
            self.solid((s*12,10,4),(9,7.8,12.6))
            self.solid((s*12,15,0),(7.6,6,8.3),SMOKE)
            self.finish()

    def hands(self):
        # Separate floating spheres. The right sphere owns the top socket.
        for role,hand in [('Grip',RIGHT_HAND),('Support',LEFT_HAND)]:
            self.start('Paw'+role)
            g,_,level = self.solid(hand,(9.4,9.4,9.4),SNOW)
            self.tint(g & (level==4), (221,230,249))
            self.tint(g & (level==5), (255,255,255))
            self.finish()

    def gun(self):
        # The bottom of the receiver rests directly on the top socket.
        # The concealed trigger point rotates with the hand, without a grip mesh.
        self.start('Pistol')
        def box(x,y,z,rx,ry,rz,p):
            self.solid((x+GUN_X,y+GUN_Y-46,z+GUN_Z),(rx,ry,rz),p,box=True)
        box(0,44,32,5.7,6,24,METAL)
        box(0,47,30,7.1,4.1,20,SNOW)
        box(0,51.3,31,4,.5,19,METAL)
        box(0,51.9,32,1.35,.6,16,CYAN)
        for z in [17,20,23]:
            box(0,51.2,z,6.3,.2,.6,METAL)
        box(0,51.9,14,5.4,1.2,2.6,METAL)
        box(0,52.7,14,2.6,1.1,1.4,RED)
        box(0,46,53,7.4,6,2.6,RED)
        box(0,46,56.4,6.5,5.5,2,METAL)
        box(0,46,58.8,4.7,3.6,.32,SMOKE)
        box(0,46,59.2,3.7,2.7,.31,GLASS)
        for side in [-1,1]:
            for z in [17,20,23]:
                box(7.1*side,47,z,.3,2,.8,METAL)
        self.finish()

    def pose(self):
        self.body()
        self.head()
        self.ear(-1,'1')
        self.ear(1,'2')
        self.hands()
        self.gun()
        seq=['Boot1','Boot2','Suit','PawSupport','PawGrip','Pistol']
        ears=['Ear1','Ear2'] if self.ray[0]>0 else ['Ear2','Ear1']
        head=['Head','Eyes']
        seq+=head+ears
        return [(n,self.parts[n]) for n in seq if n in self.parts],self.project(MUZZLE)


def preview(builds):
    sheet=Image.new('RGBA',(4*SIZE,4*SIZE))
    for i,(parts,tip) in enumerate(builds):
        for _,im in parts:
            sheet.alpha_composite(im,(i%4*SIZE,i//4*SIZE))
    return sheet


def board(sheet):
    bg=Image.new('RGB',sheet.size,'#20304a')
    bg.paste(sheet,mask=sheet)
    return bg.resize((8*SIZE,8*SIZE),Image.Resampling.NEAREST)


def blank():
    return Image.new('RGBA', (SIZE, SIZE))


def relief(img):
    alpha = img.getchannel('A')
    blur = alpha.filter(ImageFilter.GaussianBlur(3))
    result = blank()
    l, t, r, b = alpha.getbbox()
    for y in range(t, b):
        for x in range(l, r):
            if not alpha.getpixel((x,y)):
                continue
            u = (x*2-l-r)/(r-l)*.52 + (blur.getpixel((x-1,y))-blur.getpixel((x+1,y)))/130
            v = (t+b-y*2)/(b-t)*.55 + (blur.getpixel((x,y+1))-blur.getpixel((x,y-1)))/130
            z = 126/math.sqrt(1+u*u+v*v)
            result.putpixel((x,y), (round(128+u*z),round(128+v*z),round(128+z),255))
    return result


# Fit one continuous surface before cutting into animation layers. A cropped
# alpha edge is a rig seam, never a physical rim on the suit.
FABRIC = {'Head','Eyes','Suit','Ear1','Ear2','Boot1','Boot2'}

def continuous_fabric(items):
    union = blank()
    for name, layer in items:
        if name in FABRIC:
            union.alpha_composite(layer)
    mask = ImageOps.expand(union.getchannel('A'), 22, fill=0)
    fields = [mask.filter(ImageFilter.GaussianBlur(r)) for r in (2.8,7.2,14.0)]
    channels = [f.load() for f in fields]
    result = blank()
    dst = result.load()
    for y in range(SIZE):
        for x in range(SIZE):
            px,py = x+22,y+22
            if not mask.getpixel((px,py)):
                continue
            u = sum((m[px-1,py]-m[px+1,py])*a for m,a in zip(channels,(.0045,.016,.033)))
            v = sum((m[px,py+1]-m[px,py-1])*a for m,a in zip(channels,(.0045,.016,.033)))
            z=127/math.sqrt(1+u*u+v*v)
            dst[x,y]=(round(128+u*z),round(128+v*z),round(128+z),255)
    return result

def layer_normal(name, img, field):
    if name not in FABRIC:
        return relief(img)
    result = field.copy()
    result.putalpha(img.getchannel("A"))
    return result


def generate(builds,sheet):
    color = Image.new('RGBA',(len(LABELS)*SIZE,10*SIZE))
    normal = Image.new('RGBA',color.size,(128,128,255,0))
    rig = []
    for i,(label,(items,muzzle)) in enumerate(zip(LABELS,builds)):
        assert len(items)<=10 and len(dict(items))==len(items)
        assert all(0<l<r<SIZE and 0<t<b<SIZE for l,t,r,b in [im.getbbox() for _,im in items]), label
        assert dict(items)['Pistol'].getpixel(tuple(muzzle))[3], label
        write_psd(ROOT/(label+'.psd'),items)
        surface = continuous_fabric(items)
        parts = []
        for k,(name,img) in enumerate(items):
            pos = (i*SIZE,k*SIZE)
            color.paste(img,pos)
            normal.paste(layer_normal(name,img,surface),pos)
            parts.append([name,*img.getbbox()])
        camera = Canvas(i)
        rig.append(dict(label=label,parts=parts,muzzle=muzzle,ground=GROUND,
                        hand=camera.project(RIGHT_HAND),grip=camera.project(GRIP),
                        receiver=camera.project((GUN_X,GUN_Y,GRIP[2])),
                        free_hand=camera.project(LEFT_HAND)))
    color.save(DATA/'color.png')
    normal.save(DATA/'normal.png')
    (DATA/'rig.json').write_text(json.dumps(rig),encoding='utf8')
    sheet.save(ROOT/'sheet.png')
    board(sheet).save(ROOT/'board.png')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--preview',type=Path)
    args=parser.parse_args()
    builds=[Canvas(i).pose() for i in range(16)]
    sheet=preview(builds)
    if args.preview:
        board(sheet).save(args.preview)
    else:
        generate(builds,sheet)
