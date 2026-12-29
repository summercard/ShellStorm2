"""Exercise a local, separately-built PurismCore with the generated sixteen-direction models."""
import ctypes as c
import json
import math
import sys
import itertools
from pathlib import Path
from export_cubism import DATA, OUT, PARAMS, KEYS, DEFAULTS, CENTER, LABELS, vertices

def alloc(size):
    owner = c.create_string_buffer(size+63)
    return owner, (c.addressof(owner)+63) & ~63

def run(dll, poses_path):
    lib = c.CDLL(str(Path(dll).resolve()))
    ptr = c.c_void_p
    def bind(name, result, args=(ptr,)):
        fn = getattr(lib,'csm'+name)
        fn.restype = result
        fn.argtypes = list(args)
        return fn
    valid = bind('HasMocConsistency', c.c_int, (ptr,c.c_uint))
    revive = bind('ReviveMocInPlace', ptr, (ptr,c.c_uint))
    sizeof = bind('GetSizeofModel',c.c_uint)
    init = bind('InitializeModelInPlace',ptr,(ptr,ptr,c.c_uint))
    nv = bind('GetDrawableCount',c.c_int)
    np = bind('GetParameterCount',c.c_int)
    names = bind('GetDrawableIds',c.POINTER(c.c_char_p))
    ids = bind('GetParameterIds',c.POINTER(c.c_char_p))
    xy = bind('GetDrawableVertexPositions',c.POINTER(c.POINTER(c.c_float)))
    order = bind('GetRenderOrders' if hasattr(lib, 'csmGetRenderOrders') else 'GetDrawableRenderOrders',c.POINTER(c.c_int))
    opa = bind('GetDrawableOpacities',c.POINTER(c.c_float))
    params = bind('GetParameterValues',c.POINTER(c.c_float))
    update = bind('UpdateModel',None)
    poses = json.loads(Path(poses_path).read_text(encoding='utf-8'))
    assert set(poses) == set(LABELS)
    count = 0
    for rig in json.loads((DATA/'rig.json').read_text(encoding='utf-8')):
        label = rig['label']
        path = OUT/label/f'CyberHare_{label}.moc3'
        data = path.read_bytes()
        tmp, addr = alloc(len(data))
        c.memmove(addr,data,len(data))
        assert valid(addr,len(data)) == 1, (label, 'consistency')
        moc = revive(addr,len(data))
        assert moc
        size = sizeof(moc)
        assert 0 < size < 1024*1024
        tmp2, addr2 = alloc(size)
        m = init(moc,addr2,size)
        assert m and nv(m) == len(rig['parts']) and np(m) == len(PARAMS)
        assert [v.decode() for v in ids(m)[:len(PARAMS)]] == PARAMS
        assert params(m)[:len(PARAMS)] == DEFAULTS
        assert [v.decode() for v in names(m)[:nv(m)]] == [r[0] for r in rig['parts']]
        max_diff = 0
        states = list(itertools.product(*KEYS)) + [(.32, -.65, .9, .2, -.63, .85, -.1),(.07, .71, .35, .98, .33, -.74, .34)]
        for state in states:
            for index,value in enumerate(state):
                params(m)[index] = value
            update(m)
            assert order(m)[:nv(m)] == list(range(nv(m)))
            assert all(abs(v-1.0) < .000001 for v in opa(m)[:nv(m)]), (state,opa(m)[:nv(m)])
            for i, (name,*box) in enumerate(rig['parts']):
                coords = xy(m)[i][:8]
                breath,step,fire,eye,bob,ear_r,ear_l = state
                weights = dict(breath=breath, step_neg=max(0,-step), step_pos=max(0,step),
                               fire=fire,blink=1-eye,lift=max(0,bob),land=max(0,-bob),
                               ear_r=ear_r,ear_l=ear_l)
                for j,base in enumerate(vertices(box)):
                    calc = [base[k] + sum(poses[label][name][key][j][k]*w for key,w in weights.items()) for k in range(2)]
                    output = [CENTER+coords[2*j],CENTER-coords[2*j+1]]
                    delta = math.dist(calc, output)
                    assert delta < .0001, (label,name,state,calc,output)
                    max_diff = max(max_diff,delta)
                    count += 1
        print(label, 'poses',len(states),'max_error_px',round(max_diff,7))
    print('Verified vertices:', count)

if __name__ == '__main__':
    run(sys.argv[1],sys.argv[2])
