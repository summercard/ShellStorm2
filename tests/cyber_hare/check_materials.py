"""Check crop continuity and runtime atlas packing with Pillow."""
import json, math
from pathlib import Path
from PIL import Image, ImageChops, ImageFilter

base=Path(__file__).resolve().parent
data=base/'data'
moc=base.parents[1]/'art_source/characters/cyber_hare/cubism'
rig=json.loads((data/'rig.json').read_text('utf8'))
assert len(rig)==16
parts={'Head','Suit','Ear1','Ear2','Eyes','Boot1','Boot2'}
color=Image.open(data/'color.png')
normal=Image.open(data/'normal.png')
assert normal.getchannel('A').tobytes()==color.getchannel('A').tobytes()
assert Image.open(data/'monsters.png').getchannel('A').tobytes()==Image.open(data/'monsters_normal.png').getchannel('A').tobytes()
# Keep coverage across the ear, helmet / suit and boot boundaries when the
# cropped layers move to the new 60-degree projection.
seams={52:[],65:[],92:[],101:[],109:[]}
visible=set()
errors=[]

for i,desc in enumerate(rig):
    with Image.open(moc/desc['label']/'normal.png') as page:
        merged=Image.new('RGBA',(160,160))
        owner=Image.new('L',merged.size)
        layers={}
        for j,(name,*bounds) in enumerate(desc['parts']):
            tile=normal.crop((160*i,160*j,160*i+160,160*j+160))
            layers[name]=tile.getchannel('A')
            assert list(tile.getbbox())==bounds
            tx,ty=(j%5)*164+2,(j//5)*164+2
            assert tile.tobytes()==page.crop((tx,ty,tx+160,ty+160)).tobytes()
            owner.paste(j+1,(0,0,160,160),tile.getchannel('A'))
            if name in parts:
                merged.alpha_composite(tile)
        assert desc['ground']==109
        assert not any(n.startswith(('Arm','Sleeve','Cuff')) for n in layers)
        socket=tuple(desc['grip'])
        assert socket==(desc['hand'][0],desc['hand'][1]-8)
        assert 'Handle' not in layers
        assert layers['PawGrip'].getpixel(socket)==layers['Pistol'].getpixel(socket)==255
        order=list(layers)
        assert order.index('PawGrip')<order.index('Pistol')
        assert order.index('Pistol') <= owner.getpixel(socket)-1
        # At the trigger, the hand now sits next to the torso. Its silhouette
        # can overlap the shoe in projection. Its centre must remain visible.
        if i==4:
            assert order[owner.getpixel(socket)-1]=='Pistol'
            assert order[owner.getpixel(tuple(desc['hand']))-1]=='PawGrip'
            l,t,r,b=layers['Pistol'].getbbox()
            assert .12 < (socket[0]-l)/(r-l) < .26
            assert b<=desc['hand'][1]
        if i==0:
            body=merged.getchannel('A').filter(ImageFilter.MaxFilter(5))
            assert not ImageChops.multiply(body,layers['PawSupport']).getbbox()
        tip=tuple(desc['muzzle'])
        shooter=owner.getpixel(tip)
        assert shooter and desc['parts'][shooter-1][0]=='Pistol', desc['label']
        # Undo foreshortening in the ground plane at each part's own height.
        # Local -X is the avatar's right. The barrel is parallel to the aim,
        # 25 pixels to that side of the torso centre.
        angle=i*math.tau/16
        co,si=math.cos(angle),math.sin(angle)
        def local(p,height):
            u=p[0]-79.5
            v=(p[1]-108.5+.5*height)/math.sin(math.radians(60))
            return u*co-v*si, u*si+v*co
        x,z=local(tip,59)
        assert math.dist((x,z),(-25,57))<.8
        assert math.dist(local(desc['hand'],34),(-27,14))<.8
        assert math.dist(local(desc['free_hand'],29),(38,6))<.8
        for name,key in [('PawGrip','hand'),('PawSupport','free_hand')]:
            j=next(k for k,row in enumerate(desc['parts']) if row[0]==name)
            tile=color.crop((160*i,160*j,160*i+160,160*j+160))
            left,top,right,bottom=tile.getbbox()
            assert abs((right-left)-(bottom-top))<=1
            assert tile.getpixel(tuple(desc[key]))[3]==255
        errors.append(abs(math.degrees(math.atan2(x+25,z))))
        assert errors[-1]<1, desc['label']
        visible.add(owner.tobytes())
        for y,angles in seams.items():
            for x in range(160):
                p,q=[merged.getpixel((x,v)) for v in (y-1,y)]
                if p[3]*q[3]==0:
                    continue
                dot=sum((p[k]-128)*(q[k]-128) for k in range(3))
                cos=dot/(math.dist(p[:3],(128,)*3)*math.dist(q[:3],(128,)*3))
                angles.append(math.degrees(math.acos(min(1,max(-1,cos)))))
assert len(visible)==16
print('Visible muzzle tips:',len(errors),'maximum angle error in degrees:',round(max(errors),3))
for y,angles in seams.items():
    print('Y',y,'pairs',len(angles),'mean',round(sum(angles)/len(angles),3),'max',round(max(angles),3))
    assert max(angles)<10
for f in ['hare.gd','monster.gd','special.gd']:
    s=(base/f).read_text('utf8')
    assert 'EMISSION' not in s and 'ambient_light_disabled' not in s
print('Verified all 16 material pairs and 16 normal atlas pages.')
