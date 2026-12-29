"""Check the exported motion clips against the runtime geometry for every view."""
import json
import math
from pathlib import Path

base = Path(__file__).resolve().parent
data = base/'data'
moc = base.parents[1]/'art_source/characters/cyber_hare/cubism'
rig = json.loads((data/'rig.json').read_text('utf8'))
poses = json.loads((data/'poses.json').read_text('utf8'))


def clip(name):
    path = name+'.motion3.json'
    payload = (data/path).read_bytes()
    for view in rig:
        assert (moc/view['label']/path).read_bytes()==payload
    curves = {}
    for curve in json.loads(payload)['Curves']:
        seg = curve['Segments']
        assert all(v==0 for v in seg[2::3])
        curves[curve['Id']] = list(zip(seg[::3],seg[1::3]))
    return curves


def peak(points):
    return max(points, key=lambda pair:pair[1])[0]


assert len(rig)==16
run = clip('run')
idle = clip('idle')
fire = clip('fire')
for key in ['ParamEarR','ParamEarL']:
    assert max(v for _,v in idle[key])>.25
    assert max(v for _,v in run[key])>.4 and min(v for _,v in run[key])<-.3
    assert min(v for _,v in fire[key])<-.35 and fire[key][-1][1]==0
assert peak(fire['ParamFire']) < peak(fire['ParamEarR']) < peak(fire['ParamEarL'])
assert fire['ParamFire'][-1][1]==0
assert sum(v==1 for _,v in run['ParamBob'])==2
for key,points in run.items():
    assert points[0][1]==points[-1][1],key

for i,view in enumerate(rig):
    pose = poses[view['label']]
    angle = i*math.tau/16
    unit = math.sin(angle),math.cos(angle)*math.sin(math.pi/3)
    grip = pose['PawGrip']['fire']
    assert all(p==grip[0] for p in grip)
    assert math.dist(grip[0],(-8*unit[0],-8*unit[1]-1.25))<.001
    assert pose['PawSupport']['fire']!=grip
    for part in ['Head','Suit','Ear1','Ear2','PawGrip','PawSupport','Pistol']:
        assert all(p==[0,-6] for p in pose[part]['lift'])
        assert all(p==[0,6] for p in pose[part]['land'])
    for part,key in [('Ear1','ear_r'),('Ear2','ear_l')]:
        flex=pose[part][key]
        assert math.hypot(*flex[0])>1
        assert flex[2]==flex[3]==[0,0]
    # The upper socket remains fixed relative to the rotated pistol.
    _,l,t,r,b=next(row for row in view['parts'] if row[0]=='Pistol')
    delta=pose['Pistol']['fire']
    def offset(xy):
        u=(xy[0]+.5-l)/(r-l)
        v=(xy[1]+.5-t)/(b-t)
        return [sum(delta[j][k]*w for j,w in enumerate([1-u-v,u,0,v])) for k in range(2)]
    assert math.dist(offset(view['grip']),grip[0])<.001
    assert 'Handle' not in pose
    assert view['hand'][0]==view['grip'][0] and view['hand'][1]-view['grip'][1]==8
    if i in (4,12):
        assert offset(view['muzzle'])[1] < grip[0][1]-7
print('16 views, right ball grip, muzzle lift, two steps and delayed ear motion verified.')
