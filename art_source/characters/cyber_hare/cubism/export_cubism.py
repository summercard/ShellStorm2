"""Build the sixteen cyber hare Cubism 4 runtime files. See README for the external MIT writer."""
import argparse
import itertools
import json
import math
import sys
from pathlib import Path
from types import SimpleNamespace

from PIL import Image, ImageChops

OUT = Path(__file__).resolve().parent
DATA = OUT.parents[3] / 'tests' / 'cyber_hare' / 'data'
PARAMS = ['ParamBreath', 'ParamStep', 'ParamFire', 'ParamEyeLOpen',
          'ParamBob', 'ParamEarR', 'ParamEarL']
KEYS = [[0, 1], [-1, 0, 1], [0, 1], [0, 1], [-1, 0, 1], [-1, 0, 1], [-1, 0, 1]]
DEFAULTS = [0, 0, 0, 1, 0, 0, 0]
POSES = {'breath': [1,0,0,1,0,0,0], 'step_pos': [0,1,0,1,0,0,0],
         'step_neg': [0,-1,0,1,0,0,0], 'fire': [0,0,1,1,0,0,0],
         'blink': [0,0,0,0,0,0,0], 'lift': [0,0,0,1,1,0,0],
         'land': [0,0,0,1,-1,0,0], 'ear_r': [0,0,0,1,0,1,0],
         'ear_l': [0,0,0,1,0,0,1]}
ATLAS = 1024
CELL = 160
CENTER = CELL // 2
LABELS = 'S S_SE SE SE_E E E_NE NE NE_N N N_NW NW NW_W W W_SW SW SW_S'.split()
RECOIL = 8



def write(path, data):
    path.write_text(json.dumps(data, separators=(',', ':')) + '\n', encoding='utf-8')


def vertices(box):
    l, t, r, b = box
    return [(l,t), (r,t), (r,b), (l,b)]


def position(name, box, direction, params):
    breath, step, fire, eye, bob, ear_r, ear_l = params
    dx, dy, mount_x, mount_y = direction
    side_x = dy / math.sin(math.radians(60))
    l, t, r, b = box
    points = []
    for x,y in vertices(box):
        if name.startswith('Boot'):
            stride = step if name == 'Boot1' else -step
            x += stride * dx * 8
            y += stride * dy * 6 - max(0, stride) * 4 - 2*max(0,bob)
        else:
            # Independent signed lift and landing compression keep the stride
            # readable even when looking directly into the barrel.
            lift = 1.5*breath + 6*bob
            if name in ('PawGrip','Pistol'):
                # Lift about the socket at the top of the ball. The hand
                # travels with the grip but keeps its round silhouette.
                if name == 'Pistol':
                    tilt = -.285*dx
                    u,v = x-mount_x, y-mount_y
                    x += ((math.cos(tilt)-1)*u - math.sin(tilt)*v)*fire
                    y += (math.sin(tilt)*u + (math.cos(tilt)-1)*v)*fire
                x -= RECOIL*dx*fire
                y -= (RECOIL*dy + 1.25)*fire
            elif name == 'PawSupport':
                swing = step*6
                x += dx*(swing-fire)
                y += dy*(swing-fire)
            else:
                if name=='Eyes':
                    y -= (y-(t+b)*.5)*(1-eye)*.48
                elif name.startswith('Ear'):
                    # Anchor each ear at its own root. Splay and backwards
                    # flex are projected in camera space after the turn.
                    side = -1 if name=='Ear1' else 1
                    flex = ear_r if side<0 else ear_l
                    tip = (b-y)/(b-t)
                    x += (side*5.6*side_x - 8.2*dx)*tip*flex
                    y += max(-6,min(6,2.8 - 6.7*dy - 3.4*dx*side))*tip*flex
                x -= 1.9*dx*fire
                y -= 1.9*dy*fire
            y -= lift
        points.append((x - CENTER, CENTER - y))
    return points


def make_deformation(name, box, direction, bound, array):
    def deform(cell):
        state = DEFAULTS.copy()
        for param, key in zip(bound, cell):
            state[param] = KEYS[param][key]
        return array(position(name, box, direction, state))
    return deform


def read_vertices(s, index, params):
    binding = s['art_mesh_src.binding_idx'][index]
    start = s['binding_src.key_table_idx_off'][binding]
    n = s['binding_src.key_table_idx_len'][binding]
    form = s['art_mesh_src.keyform_off'][index]
    stride = 1
    for table in s['key_table_idx_src.idx'][start:start+n]:
        p = s['param_src.key_table_off'].index(table)
        first = s['key_table_src.keys_off'][table]
        size = s['key_table_src.keys_len'][table]
        values = s['keys_src.key'][first:first+size]
        form += values.index(params[p]) * stride
        stride *= size
    assert stride == s['art_mesh_src.key_len'][index]
    start = s['art_mesh_key_src.key_pos_off'][form]
    xy = s['key_pos_src.xy'][start:start+8]
    return [(CENTER+x, CENTER-y) for x,y in zip(xy[::2], xy[1::2])]


def verify(path, rig, source, direction, reader):
    model = reader.from_file(path)
    assert path.read_bytes() == model.to_bytes()
    s = model.sections
    assert s['param_src.id'] == PARAMS
    assert s['param_src.default_value'] == DEFAULTS
    assert s['art_mesh_src.id'] == [part[0] for part in rig['parts']]
    assert s['draw_group_obj_src.idx'] == list(range(len(rig['parts'])))
    assert s['idx_src.idx'] == [0,2,1,0,3,2] * len(rig['parts'])
    atlas = Image.open(path.parent/'texture.png')
    rendered = Image.new('RGBA', (CELL,CELL))
    result = {}
    for index, (name, *box) in enumerate(rig['parts']):
        base = read_vertices(s,index,DEFAULTS)
        assert base == vertices(box)
        start = s['art_mesh_src.uv_off'][index]
        uv = s['uv_src.xy'][start:start+8]
        region = [(x*ATLAS, (1-y)*ATLAS) for x,y in zip(uv[::2], uv[1::2])]
        rendered.alpha_composite(atlas.crop((*region[0],*region[2])),box[:2])
        result[name] = {}
        for key,params in POSES.items():
            moved = read_vertices(s,index,params)
            result[name][key] = [[round(x-a,5),round(y-b,5)] for (a,b),(x,y) in zip(base,moved)]
        for state in itertools.product(*KEYS):
            expected = position(name,box,direction,state)
            actual = read_vertices(s,index,state)
            assert all(math.dist((x-CENTER,CENTER-y),p) < .0001 for (x,y),p in zip(actual,expected))
    assert ImageChops.difference(rendered,source).getbbox(alpha_only=False) is None
    return result


def motion(path, duration, loop, curves):
    data = []
    n = 0
    for name,points in curves.items():
        values = list(points[0])
        for time,value in points[1:]:
            values.extend([0,time,value])
            n += 1
        data.append(dict(Target='Parameter', Id=name, Segments=values))
    meta = dict(Duration=duration, Fps=30, Loop=loop, AreBeziersRestricted=True,
                CurveCount=len(data), TotalSegmentCount=n, TotalPointCount=n+len(data),
                UserDataCount=0, TotalUserDataSize=0)
    write(path, dict(Version=3, Meta=meta, Curves=data, UserData=[]))


def generate(work, source):
    sys.path.insert(0, str(source.resolve()))
    from moc3.io import Moc3
    if (source/'autorig/list_build.py').is_file():
        from autorig.list_build import ArtMeshSpec, RigBuilder
        array = list
    else:
        from autorig.build import ArtMeshSpec, RigBuilder
        from numpy import asarray as array
    data = json.loads((DATA/'rig.json').read_text(encoding='utf-8'))
    image = Image.open(DATA/'color.png').convert('RGBA')
    normal = Image.open(DATA/'normal.png').convert('RGBA')
    assert normal.size == image.size
    assert [d['label'] for d in data] == LABELS
    assert image.width == len(LABELS) * CELL
    assert image.height % CELL == 0
    for rig in data:
        names = [layer[0] for layer in rig['parts']]
        assert len(names) == len(set(names))
        assert 0 < len(names) <= 20 and len(names)*CELL <= image.height
    work.mkdir(exist_ok=True, parents=True)
    poses = {}
    for idx,rig in enumerate(data):
        label = rig['label']
        folder = OUT / label
        folder.mkdir(exist_ok=True)
        angle = math.tau * idx / len(LABELS)
        direction = (round(math.sin(angle),9), round(math.cos(angle)*math.sin(math.radians(60)),9),
                     rig['grip'][0]+.5, rig['grip'][1]+.5)
        builder = RigBuilder(CELL,CELL,1.0)
        atlas = Image.new('RGBA',(ATLAS,ATLAS))
        normal_atlas = Image.new('RGBA',(ATLAS,ATLAS),(128,128,255,0))
        source_pose = Image.new('RGBA',(CELL,CELL))
        for pid,keys,default in zip(PARAMS,KEYS,DEFAULTS):
            builder.add_param(pid,min(keys),max(keys),default,keys)
        for index,(name,*box) in enumerate(rig['parts']):
            layer = image.crop((idx*CELL,index*CELL,idx*CELL+CELL,index*CELL+CELL))
            assert list(layer.getbbox()) == box
            source_pose.alpha_composite(layer)
            tx,ty = (index%5)*(CELL+4)+2, (index//5)*(CELL+4)+2
            atlas.paste(layer,(tx,ty))
            normal_atlas.paste(normal.crop((idx*CELL,index*CELL,idx*CELL+CELL,index*CELL+CELL)),(tx,ty))
            uvs = [((x+tx)/ATLAS, 1-(y+ty)/ATLAS) for x,y in vertices(box)]
            rest = position(name,box,direction,DEFAULTS)
            mesh = SimpleNamespace(uvs=array(uvs), verts=array(rest),
                                   indices=[0,2,1,0,3,2], vertex_count=4)
            bound = [4] if name.startswith('Boot') else [0,2,4]
            if name.startswith('Boot') or name == 'PawSupport':
                bound.append(1)
            if name == 'Eyes':
                bound.append(3)
            if name in ('Ear1','Ear2'):
                bound.append(5 if name=='Ear1' else 6)
            bound.sort()
            builder.add_mesh(ArtMeshSpec(name, mesh, builder.add_part('Part'+name),
                             draw_order=100+index, bound_params=bound,
                             deform=make_deformation(name,box,direction,bound,array)))
        name = 'CyberHare_' + label
        moc = folder/(name+'.moc3')
        builder.build().to_file(moc)
        atlas.save(folder/'texture.png')
        normal_atlas.save(folder/'normal.png')
        # Both channels must sample the same local tile, including the gutter.
        with Image.open(folder/'normal.png') as packed:
            for row in range(len(rig['parts'])):
                x, y = (row % 5) * (CELL+4) + 2, (row // 5) * (CELL+4) + 2
                expected = normal.crop((idx*CELL,row*CELL,(idx+1)*CELL,(row+1)*CELL))
                assert packed.crop((x,y,x+CELL,y+CELL)).tobytes() == expected.tobytes()
        motion(folder/'idle.motion3.json', 2.4, True, {
            'ParamBreath': [(0,0),(1.2,1),(2.4,0)],
            'ParamEyeLOpen': [(0,1),(1.8,1),(1.87,0),(1.94,1),(2.4,1)],
            'ParamEarR': [(0,0),(.51,-.17),(.96,.13),(1.24,-.04),(1.54,0),
                          (1.63,.52),(1.72,-.24),(1.82,.13),(1.95,0),(2.4,0)],
            'ParamEarL': [(0,0),(.42,.09),(.70,-.16),(1.28,.13),(1.7,0),
                          (1.81,.38),(1.9,-.19),(2.01,.07),(2.11,0),(2.4,0)]})
        motion(folder/'run.motion3.json', .48, True, {
            'ParamStep': [(0,1),(.05,.76),(.12,0),(.19,-.76),(.24,-1),
                          (.29,-.76),(.36,0),(.43,.76),(.48,1)],
            'ParamBob': [(0,-.35),(.03,-.14),(.07,.58),(.105,.95),(.125,1),
                         (.16,.84),(.2,.15),(.24,-.35),(.27,-.14),(.31,.58),
                         (.345,.95),(.365,1),(.4,.84),(.44,.15),(.48,-.35)],
            'ParamEarR': [(0,.26),(.04,.72),(.08,.54),(.15,-.52),(.18,-.59),
                          (.24,.21),(.28,.52),(.32,.38),(.39,-.4),(.42,-.45),(.48,.26)],
            'ParamEarL': [(0,.01),(.058,.49),(.097,.39),(.168,-.44),(.198,-.47),
                          (.24,.08),(.298,.78),(.337,.45),(.408,-.61),(.438,-.54),(.48,.01)]})
        motion(folder/'fire.motion3.json', .36, False, {
            'ParamFire': [(0,0),(.016,.72),(.033,1),(.059,.9),(.1,.54),(.155,.12),(.2,0),(.36,0)],
            'ParamEarR': [(0,0),(.025,0),(.067,.94),(.087,1),(.124,.48),(.167,-.48),
                          (.19,-.53),(.25,.23),(.29,-.08),(.335,0),(.36,0)],
            'ParamEarL': [(0,0),(.04,0),(.09,.84),(.11,.89),(.145,.45),(.19,-.5),
                          (.21,-.46),(.273,.21),(.31,-.07),(.36,0)]})
        motions = {k:[dict(File=k.lower()+'.motion3.json', FadeInTime=0, FadeOutTime=0)]
                   for k in ('Idle','Run','Fire')}
        refs = dict(Moc=moc.name, Textures=['texture.png'], Motions=motions)
        groups = [dict(Target='Parameter',Name='EyeBlink',Ids=['ParamEyeLOpen'])] if 'Eyes' in [p[0] for p in rig['parts']] else []
        write(folder/(name+'.model3.json'),dict(Version=3,FileReferences=refs,Groups=groups,HitAreas=[]))
        poses[label] = verify(moc,rig,source_pose,direction,Moc3)
        print(label, len(poses[label]), 'art meshes verified')
    write(work/'poses.json',poses)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('work',type=Path)
    parser.add_argument('source',type=Path)
    args = parser.parse_args()
    generate(args.work,args.source)
