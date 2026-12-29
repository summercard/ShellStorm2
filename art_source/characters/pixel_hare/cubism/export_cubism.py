"""Build the eight pixel hare Cubism 4 runtime files. See README for the external MIT writer."""
import argparse
import itertools
import json
import math
import sys
from pathlib import Path
from types import SimpleNamespace

from PIL import Image, ImageChops

OUT = Path(__file__).resolve().parent
DATA = OUT.parents[3] / 'tests' / 'pixel_hare' / 'data'
PARAMS = ['ParamBreath', 'ParamStep', 'ParamFire', 'ParamEyeLOpen']
KEYS = [[0, 1], [-1, 0, 1], [0, 1], [0, 1]]
DEFAULTS = [0, 0, 0, 1]
POSES = {'breath': [1,0,0,1], 'step_pos': [0,1,0,1], 'step_neg': [0,-1,0,1],
         'fire': [0,0,1,1], 'blink': [0,0,0,0]}
ATLAS = 512
CELL = 96


def write(path, data):
    path.write_text(json.dumps(data, separators=(',', ':')) + '\n', encoding='utf-8')


def vertices(box):
    l, t, r, b = box
    return [(l,t), (r,t), (r,b), (l,b)]


def position(name, box, direction, params):
    breath, step, fire, eye = params
    dx, dy = direction
    points = []
    l, t, r, b = box
    for x,y in vertices(box):
        if name.startswith('Boot'):
            side = 1 if name == 'Boot1' else -1
            stride = step * side
            x += stride * dx * 5
            y += stride * dy * 2 - max(0, stride) * 3
        else:
            y -= breath
            if name.startswith(('Paw', 'Pistol')):
                x -= 3 * dx * fire
                y -= 3 * dy * fire
            elif name == 'Eyes':
                y -= (y + breath - (b - 3)) * (1 - eye) * (1 - 1.5/(b-t))
            elif name.startswith('Ear'):
                tip = (b - (y + breath)) / (b-t)
                x -= (3 if name == 'Ear1' else 2) * tip * step
                y += (1 if name == 'Ear1' else -1) * step * tip
            elif name == 'Scarf':
                free = (r-x if (r+l)/2 < 48 else x-l)/(r-l)
                y -= free * step * 4
                x -= free * abs(step) * (2 if (r+l)/2 < 48 else -2)
            elif name == 'Tail':
                y += 2 * step
        points.append((x - 48, 48 - y))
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
    return [(48+x, 48-y) for x,y in zip(xy[::2], xy[1::2])]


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
    rendered = Image.new('RGBA', (96,96))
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
            assert all(math.dist((x-48,48-y),p) < .0001 for (x,y),p in zip(actual,expected))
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
    assert [d['label'] for d in data] == ['S','SE','E','NE','N','NW','W','SW']
    poses = {}
    for idx,rig in enumerate(data):
        label = rig['label']
        folder = OUT / label
        folder.mkdir(exist_ok=True)
        angle = math.pi * idx / 4
        direction = (round(math.sin(angle),9), round(math.cos(angle),9))
        builder = RigBuilder(96,96,1.0)
        atlas = Image.new('RGBA',(ATLAS,ATLAS))
        normal_atlas = Image.new('RGBA',(ATLAS,ATLAS),(128,128,255,0))
        source_pose = Image.new('RGBA',(96,96))
        for pid,keys,default in zip(PARAMS,KEYS,DEFAULTS):
            builder.add_param(pid,min(keys),max(keys),default,keys)
        for index,(name,*box) in enumerate(rig['parts']):
            layer = image.crop((idx*96,index*96,idx*96+96,index*96+96))
            assert list(layer.getbbox()) == box
            source_pose.alpha_composite(layer)
            tx,ty = (index%5)*100+2, (index//5)*100+2
            atlas.paste(layer,(tx,ty))
            normal_atlas.paste(normal.crop((idx*96,index*96,idx*96+96,index*96+96)),(tx,ty))
            uvs = [((x+tx)/ATLAS, 1-(y+ty)/ATLAS) for x,y in vertices(box)]
            rest = position(name,box,direction,DEFAULTS)
            mesh = SimpleNamespace(uvs=array(uvs), verts=array(rest),
                                   indices=[0,2,1,0,3,2], vertex_count=4)
            bound = [] if name.startswith('Boot') else [0]
            if name.startswith(('Boot','Ear','Tail','Scarf')):
                bound.append(1)
            if name.startswith(('Pistol','Paw')):
                bound.append(2)
            if name == 'Eyes':
                bound.append(3)
            builder.add_mesh(ArtMeshSpec(name, mesh, builder.add_part('Part'+name),
                             draw_order=100+index, bound_params=bound,
                             deform=make_deformation(name,box,direction,bound,array)))
        name = 'Hare_' + label
        moc = folder/(name+'.moc3')
        builder.build().to_file(moc)
        atlas.save(folder/'texture.png')
        normal_atlas.save(folder/'normal.png')
        motion(folder/'idle.motion3.json', 2.4, True, {
            'ParamBreath': [(0,0),(1.2,1),(2.4,0)],
            'ParamEyeLOpen': [(0,1),(1.8,1),(1.87,0),(1.94,1),(2.4,1)]})
        motion(folder/'run.motion3.json', 0.48, True, {
            'ParamStep': [(0,0),(.12,1),(.24,0),(.36,-1),(.48,0)],
            'ParamBreath': [(0,0),(.12,1),(.24,0),(.36,1),(.48,0)]})
        motion(folder/'fire.motion3.json', .2, False, {
            'ParamFire': [(0,0),(.033,1),(.066,.8),(.12,.2),(.2,0)]})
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

