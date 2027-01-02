"""Check live combat silhouettes from pixel_seams.gd with OpenCV and NumPy.

Usage: python -B tests/verification/check_pixel_seams.py <HARE_OUT>/poses.json
Each data point comes from the game rig. Death is intentionally excluded.
"""
import json
from pathlib import Path
import sys

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[2]/'assets/art/pixel'


def matrix(transform):
    a,b,c,d,x,y = transform
    # The game uses canvas edge coordinates. OpenCV samples pixel centres.
    return np.float32([[a,c,x+(a+c-1)*.5+24],[b,d,y+(b+d-1)*.5+24]])


def masks(key, source, face, row, view):
    result = {}
    for part in face['parts']:
        j = part['joint']
        if key in ('elite_seven_signs','egt_green_bookllet') and j==4:
            continue  # Floating charms or spray only.
        x,y = view*128,(row*6+j)*128
        alpha = np.uint8(source[y:y+128,x:x+128,3]>=128)
        if key=='egt_blobulon':
            # Ignore the tiny foam flecks present on the source tile itself.
            n,labels,stats,_ = cv2.connectedComponentsWithStats(alpha)
            for k in range(1,n):
                if stats[k,4]<=40:
                    alpha[labels==k]=0
        result[j]=alpha
    return result


def check(path):
    data = json.loads(path.read_text('utf8'))
    roster = json.loads((ROOT/'ensemble/index.json').read_text('utf8'))
    roster['melee_chaser'] = json.loads((ROOT/'zombie8/rig.json').read_text('utf8'))
    assert set(data)==set(roster)
    frames = 0
    failures = []
    for key,info in roster.items():
        name = 'ensemble/'+info['page']+'.png' if 'page' in info else 'zombie8/color.png'
        image = cv2.imdecode(np.frombuffer((ROOT/name).read_bytes(),np.uint8),-1)
        assert len(data[key])==len(info['faces'])==8
        for i,face in enumerate(info['faces']):
            pieces = masks(key,image,face,info.get('row',0),i)
            clips = data[key][i]
            assert set(clips)=={'idle','move','alert','attack','hurt'}
            seen = {}
            for state,clip in clips.items():
                assert clip
                for tick,poses in enumerate(clip):
                    frames += 1
                    signature = tuple(tuple(poses[j]) for j in pieces)
                    if signature not in seen:
                        mask = np.zeros((176,176),np.uint8)
                        for j,part in pieces.items():
                            tile = cv2.warpAffine(part,matrix(poses[j]),(176,176),flags=cv2.INTER_NEAREST)
                            cv2.bitwise_or(tile,mask,mask)
                        _,_,stats,_ = cv2.connectedComponentsWithStats(mask,connectivity=8)
                        seen[signature] = int(np.count_nonzero(stats[1:,4]>=20))
                    if seen[signature]!=1:
                        failures.append((key,i,state,tick))
    print('skins',len(data),'frames',frames,'seam failures',len(failures),failures[:8])
    return 1 if failures else 0


if __name__=='__main__':
    sys.exit(check(Path(sys.argv[1])))
