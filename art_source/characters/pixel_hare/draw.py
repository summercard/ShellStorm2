"""Original pixel character. Run with Pillow. Each part has a custom ellipsoid + pixel bevel."""
from PIL import Image, ImageDraw, ImageColor
from pathlib import Path
from math import sin, cos, pi, sqrt
import json,sys
here=Path(__file__).resolve().parent
out=here.parents[2]/'tests/pixel_hare/data'
out.mkdir(parents=True,exist_ok=True)
S=96
pal=dict(zip('KDBIMPWFLROYAHTGQXU',('151829','25304a','405577','7898b5','abc6d6','dde9ec','fff9ee','ffa7a0','da5665','a23453','f25c31','ffb432','ffeb85','11727e','21cebf','96fff1','643d4a','9a6041','ea8856')))
dirs=['S','SE','E','NE','N','NW','W','SW']
def col(c):return '#'+pal[c]
def poly(c,*a): d.polygon(list(zip(a[::2],a[1::2])),col(c))
def box(c,x,y,w,h): d.rectangle((x,y,x+w-1,y+h-1),col(c))
def oval(c,x,y,w,h): d.ellipse((x,y,x+w-1,y+h-1),col(c))
def start(name,z,x,y,w,h,angle=0):
    global im,d,meta
    im=Image.new('RGBA',(S,S))
    d=ImageDraw.Draw(im)
    meta=(name,z,x,y,w,h,angle)
def end():
    name,z,x,y,w,h,a=meta
    n=Image.new('RGB',(S,S),(128,128,255))
    mask=im.getchannel('A').load()
    for j in range(S):
        for i in range(S):
            if not mask[i,j]:continue
            u=(i-x)*cos(a)+(j-y)*sin(a)
            v=(j-y)*cos(a)-(i-x)*sin(a)
            dx,dy=u/w,v/h
            nx=dx*cos(a)-dy*sin(a)
            ny=dy*cos(a)+dx*sin(a)
            nx+=.55*(mask[i-1,j]-mask[i+1,j])/255
            ny+=.55*(mask[i,j-1]-mask[i,j+1])/255
            k=127/sqrt(nx*nx+ny*ny+.68)
            n.putpixel((i,j),(round(128+k*nx),round(128-k*ny),round(128+k*sqrt(.68))))
    layers.append((z,name,im,n))
def boot(side):
    x=48+side*(7 if f!=2 else 7)
    y=77+side*(2 if f==1 else -2 if f==3 else 0)
    start('Boot'+str(side+2),3+side,x,y+2,7,6)
    box('K',x-5,y-7,11,12);box('B',x-3,y-6,7,9)
    x+=2 if sideview else 0
    oval('K',x-7,y-3,15,11);box('K',x-6,y+3,13,4)
    box('B',x-5,y+4,11,1);oval('I',x-5,y-2,11,6)
    box('P',x-3,y-1,8,3);box('W',x-2,y-1,4,1);box('D',x-5,y-2,3,5)
    box('Y',x-5,y,3,2)
    end()
def ear(s):
    x=48+s*[9,8,5,8,9][f]
    lean=s*6 if f!=2 else (-14 if s==-1 else -3)
    tip=x+lean
    y=6+(4 if s<0 else 0)+(2 if f==2 else 0)
    start('Ear'+str(s+2),8+s,(tip+x)/2,(y+36)/2,6,18,lean/30)
    poly('K',x-5,37,tip-6,y+10,tip-6,y+4,tip-3,y,tip+2,y,tip+5,y+4,tip+6,y+11,x+5,37)
    poly('P',x-3,36,tip-4,y+10,tip-4,y+4,tip-2,y+2,tip+2,y+2,tip+4,y+6,tip+4,y+11,x+3,36)
    poly('W',x-3,31,tip-4,y+8,tip-3,y+4,tip-2,y+2,tip+2,y+2,tip+3,y+6,x+2,31)
    if f<3:
        poly('L',x-1,32,tip-2,y+8,tip,y+5,tip+2,y+9,x+2,32)
        poly('F',x,32,tip-1,y+11,tip+1,y+10,x+2,32)
    else:
        poly('M',x,31,tip-2,y+10,tip,y+5,tip+2,y+8,x+3,31)
    if (s==1) != flip:
        t=round(tip-lean*.27)
        box('K',t-6,y+7,13,6);box('O',t-5,y+8,11,4);box('Y',t-5,y+8,8,3);box('A',t-4,y+8,3,1)
        box('K',t+2,y+7,2,5)
    end()
def head():
    start('Head',12,48,44,20,16)
    poly('K',28,43,30,36,34,31,40,28,55,28,62,31,66,36,68,43,68,47,70,50,68,55,61,59,55,61,40,61,31,58,26,53,26,49,28,47)
    poly('I',30,42,32,36,36,32,41,30,55,30,61,33,65,39,66,48,68,51,65,55,55,59,40,59,32,56,28,52,30,48)
    poly('M',30,42,32,36,36,32,41,30,55,30,61,33,65,39,66,48,67,51,64,54,54,57,40,57,33,54,29,51,31,47)
    poly('W',32,43,33,37,37,33,42,30,54,30,60,33,64,38,65,46,62,50,54,54,45,54,37,51,34,47,32,48)
    if f<3:
        x=[48,55,62][f]
        oval('W',x-8,46,16,10)
        for cx in ([34,62],[46,64],[55])[f]:
            box('F',cx-3,49,6,2)
        box('Q',x-2,49,5,2);box('Q',x-1,51,3,1);box('L',x-1,49,3,1)
        box('D',x,52,1,2);box('D',x-2,54,2,1);box('D',x+1,54,2,1)
    else:
        poly('P',31,41,36,46,38,43,45,47,49,45,58,48,65,43,66,51,60,55,49,55,34,52)
        box('D',29,43,38,5);box('B',30,44,36,2)
        box('K',40,42,14,7);box('I',42,43,10,4);box('D',43,44,8,3);box('T',45,44,4,1)
    end()
    if f<3:
        start('Eyes',13,48,44,48,26)
        for x in ([40,56],[49,62],[59])[f]:
            box('K',x-2,42,5,6);box('K',x-1,41,3,8);box('H',x-1,46,3,2);box('T',x,47,2,1);box('W',x-1,42,2,2)
            box('B',x-2,38,4,1)
        end()
    for s in [-1,1]:
        if sideview and s==1:continue
        x=48+s*[19,16,9,15,18][f]
        start('Comms'+str(s+2),14,x,45,6,9)
        if s<0 and sideview:
            box('K',x-4,31,3,10);box('Y',x-4,31,3,3)
        oval('K',x-6,36,13,19);oval('B',x-4,38,9,15);box('I',x-2,38,5,2)
        box('D',x-3,41,7,9);box('K',x-2,42,5,7);box('T',x-1,43,3,5);box('G',x-1,43,2,2)
        end()
def body():
    start('Suit',5,48,67,13,11)
    oval('K',34,52,29,26);oval('D',36,53,25,23)
    box('B',38,59,21,10);box('I',41,63,15,2);box('K',36,69,24,4)
    for x in [39,51]:
        box('Q',x,68,6,6);box('X',x,68,6,3);box('Y',x+2,69,2,2)
    end()
    if f>0:
        x=[0,36,34,42,48][f]
        start('Pack',6 if f>=2 else 1,x,65,10,10)
        box('K',x-9,55,19,20);box('D',x-7,57,15,16);box('B',x-6,58,13,7)
        box('I',x-5,58,10,2);box('K',x-6,65,13,5);box('Y',x-3,65,7,3);box('A',x-2,65,3,1)
        end()
        start('Tail',7,x,73,6,6)
        oval('K',x-6,67,13,13);oval('P',x-4,69,9,9);oval('W',x-4,69,8,6)
        end()
    start('Knot',10,48,59,15,5)
    oval('K',32,52,33,13);oval('R',34,54,29,10);oval('O',35,54,27,9);box('Y',39,60,17,2)
    end()
    x=36 if sideview else (44 if f==4 else 38)
    start('Scarf',11 if back else 0,x-6,61,12,6)
    poly('K',x+5,55,x-7,55,x-17,61,x-12,62,x-17,68,x-4,66,x+5,60)
    poly('R',x+3,56,x-6,57,x-13,60,x-9,61,x-13,66,x-5,64,x+3,60)
    poly('O',x+2,56,x-6,57,x-13,60,x-9,61,x-3,59,x,59)
    box('Y',x-7,58,3,6)
    end()
def weapon():
    # Local harpoon-shaped machine pistol. Grip and muzzle share a directional frame.
    x,y=[(42,65),(51,64),(55,64),(61,64),(71,62)][f]
    ax,ay=[(0,.52),(.80,.53),(1,0),(.85,-.5),(0,-.94)][f]
    a=__import__('math').atan2(ay,ax)
    def pt(i,j):return round(x+ax*i-sin(a)*j),round(y+ay*i+cos(a)*j)
    def plate(c,u,v,w,h):d.polygon([pt(u,v),pt(u+w,v),pt(u+w,v+h),pt(u,v+h)],col(c))
    z=16 if f<3 else -3
    start('Pistol',z,*pt(11,0),19,7,a)
    plate('K',-6,-6,29,12);plate('K',21,-4,8,8);plate('K',0,1,6,9)
    plate('K',3,-8,8,4);plate('T',5,-7,3,2)
    plate('B',-4,-4,24,8);plate('D',-4,0,25,4);plate('P',-4,-4,19,2);plate('I',-2,-3,18,3)
    plate('K',-2,-1,12,3);plate('T',0,0,6,1)
    plate('O',14,-5,7,8);plate('Y',14,-5,7,5);plate('A',15,-5,4,1)
    plate('B',23,-2,4,4);plate('K',25,-3,1,6)
    for i in [11,13]:plate('D',i,-4,0,4)
    if f==0:
        box('K',36,75,13,9);box('I',37,76,11,6);box('B',38,77,9,5);box('K',39,77,7,4)
    end()
    for k,(px,py) in enumerate([pt(-3,3),pt(10,5) if sideview else (57,65)]):
        if back and k==1: px,py=(35,63) if f==4 else (61,63)
        if f==4 and k==0:px,py=(68,65)
        start('Paw'+str(k),(15 if f==4 else z+1) if k==0 else (z-1 if sideview else 17),px,py,6,6)
        oval('K',px-6,py-6,13,13);oval('B',px-4,py-4,9,9);box('Y',px-4,py-2,8,3)
        oval('P',px-2,py-4,7,8);oval('W',px-2,py-4,6,5)
        end()
    return pt(29,0)
atlas=Image.new('RGBA',(8*S,18*S))
normals=Image.new('RGB',atlas.size,(128,128,255))
sheet=Image.new('RGBA',(4*S,2*S),'#21334b')
data=[]
for idx,label in enumerate(dirs):
    layers=[]
    flip=idx>4
    f=min(idx,8-idx)
    back=f>=3
    sideview=f in (1,2,3)
    boot(-1);boot(1);ear(-1);ear(1);body();head();muzzle=weapon()
    parts=[]
    params=[]
    for row,(_,name,im,n) in enumerate(sorted(layers)):
        if flip:
            im=im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            r,g,b=n.transpose(Image.Transpose.FLIP_LEFT_RIGHT).split()
            n=Image.merge('RGB',(r.point(lambda t:255-t),g,b))
        pos=idx*S,row*S
        atlas.paste(im,pos);normals.paste(n,pos)
        parts.append((name,im))
        bounds=im.getbbox()
        assert bounds and min(bounds)>0 and max(bounds)<S
        params.append([name,*bounds])
        sheet.alpha_composite(im,((idx%4)*S,(idx//4)*S))
    data.append(dict(label=label,parts=params,muzzle=[95-muzzle[0] if flip else muzzle[0],muzzle[1]]))
    if '--psd' in sys.argv:
        from export_psd import write_psd
        write_psd(here/(label+'.psd'),parts)
atlas.save(out/'color.png');normals.save(out/'normal.png')
(out/'rig.json').write_text(json.dumps(data,indent=1))
if '--preview' in sys.argv:sheet.resize((1536,768),0).save(here.parents[3]/'ShellStorm2-work/pixel_hare/board.png')