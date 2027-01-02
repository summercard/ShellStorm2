"""The hospital's lower floors are networks of 5 m lanes. Rooms are optional leaves."""
import json
from pathlib import Path
from math import ceil, dist


# Rectangles in floor coordinates (left, top, width, depth). Junction mouths
# occupy a complete 5 m module and stay clear of the first/last long-wall slots.
LANES = {
    2: [
        ("west","分流廊",45,60,35,5), ("nw","西北支廊",50,45,5,15),
        ("n1","北廊西段",45,40,20,5), ("n2","北廊中段",65,40,25,5),
        ("up","病床竖廊",70,45,5,15), ("n3","北廊东段",90,40,25,5),
        ("down","转运竖廊",95,45,5,15), ("ne","东北支廊",105,45,5,15),
        ("east","下行廊",90,60,25,5), ("sw","南下廊",65,65,5,15),
        ("s1","南廊西段",60,80,30,5), ("s2","南廊东段",90,80,20,5),
        ("se","折返廊",100,65,5,15), ("cross","中央联络廊",80,45,5,35),
    ],
    1: [
        ("e","急诊东廊",90,60,25,5), ("s","急诊中廊",75,60,15,5),
        ("w","急诊西廊",55,60,20,5), ("ve","东折廊",100,45,5,15),
        ("vm","中折廊",80,45,5,15), ("vw","西折廊",60,45,5,15),
        ("m3","手术东廊",90,40,20,5), ("m2","手术中廊",75,40,15,5),
        ("m1","撤离廊",55,40,20,5), ("rise","冷藏东廊",95,25,5,15),
        ("top","冷藏长廊",55,20,50,5), ("fall","冷藏西廊",60,25,5,15),
    ],
}
# keys, names, west/north corner, owning lane, encounter type
SIDES = {
    2: [("branch_c","术前室",50,25,"n1","ELITE"), ("branch_d","隔离室",90,25,"n3","TRAP"),
        ("branch_e","药品库",70,85,"s1","STORAGE")],
    1: [("branch_a","冷藏室",70,5,"top","TRAP"),("branch_b","器械库",60,65,"w","STORAGE"),
        ("theatre","手术室",95,65,"e","ELITE")],
}
# Ordered routes specify both the graph edges and the centreline for walking tests.
PATHS = {
    2: {
        "北线": ("entry west up n2 n3 down east exit_stair", [(37.5,62.5),(72.5,62.5),(72.5,42.5),(97.5,42.5),(97.5,62.5),(122.5,62.5)]),
        "南线": ("entry west sw s1 s2 se east exit_stair", [(37.5,62.5),(67.5,62.5),(67.5,82.5),(102.5,82.5),(102.5,62.5),(122.5,62.5)]),
        "换道": ("entry west nw n1 n2 cross s1 s2 se east exit_stair", [(37.5,62.5),(52.5,62.5),(52.5,42.5),(82.5,42.5),(82.5,82.5),(102.5,82.5),(102.5,62.5),(122.5,62.5)]),
    },
    1: {
        "中折": ("entry e s vm m2 m1 extraction", [(122.5,62.5),(82.5,62.5),(82.5,42.5),(47.5,42.5)]),
        "西折": ("entry e s w vw m1 extraction", [(122.5,62.5),(62.5,62.5),(62.5,42.5),(47.5,42.5)]),
        "北绕": ("entry e ve m3 rise top fall m1 extraction", [(122.5,62.5),(102.5,62.5),(102.5,42.5),(97.5,42.5),(97.5,22.5),(62.5,22.5),(62.5,42.5),(47.5,42.5)]),
    },
}


def layouts(room):
    def wing(n):
        start,finish = ((37.5,62.5),(122.5,62.5)) if n==2 else ((122.5,62.5),(47.5,42.5))
        end = "exit_stair" if n==2 else "extraction"
        rooms = [room("entry","楼梯厅","stair_entry","SAFE_ROOM","safe_15x15",(15,15),start,"","","start")]
        for k,label,x,y,w,h in LANES[n]:
            rooms.append(room(k,label,"main","COMMON_ROOM",f"lane_{w}x{h}",(w,h),(x+w/2,y+h/2),"","COMBAT"))
        for k,label,x,y,owner,content in SIDES[n]:
            rooms.append(room(k,label,"branch","COMMON_ROOM","room_15x15",(15,15),(x+7.5,y+7.5),owner,content))
        rooms.append(room(end,"下行楼梯间" if n==2 else "后院出口","stair_exit" if n==2 else "extraction",
                          "SAFE_ROOM" if n==2 else "EXTRACTION_ROOM","safe_15x15" if n==2 else "extraction_15x15",
                          (15,15),finish,"","", "f02_exit_stair" if n==2 else "extraction"))
        # Touching lane rectangles form edges. A clinic has only its authored door.
        links = []
        for i,a in enumerate(rooms):
            for b in rooms[i+1:]:
                dx,dy = [b["center"][k]-a["center"][k] for k in (0,1)]
                gap = [abs(t)-(a["size"][k]+b["size"][k])/2 for k,t in enumerate((dx,dy))]
                assert max(gap)>=0,(a["key"],b["key"])
                if max(gap)!=0 or min(gap)==0:
                    continue
                if any(u["role"]=="branch" and u["parent_key"]!=v["key"] for u,v in ((a,b),(b,a))):
                    continue
                axis = gap.index(0)
                normal = [0,0]
                normal[axis] = 1 if (dx,dy)[axis]>0 else -1
                anchor = [0,0]
                anchor[axis] = a["center"][axis]+normal[axis]*a["size"][axis]/2
                other = 1-axis
                anchor[other] = min((a,b),key=lambda u:u["size"][other])["center"][other]
                def off(r):
                    point = [anchor[j]-r["center"][j] for j in (0,1)]
                    assert abs(point[other])<=max(0,r["size"][other]/2-7.5), (r["key"],point)
                    return point
                links.append((a["key"],b["key"],off(a),normal,off(b),[-t for t in normal]))
        graph = {r["key"]:[] for r in rooms}
        for a,b,*_ in links:
            graph[a].append(b)
            graph[b].append(a)
        order = ["entry"]
        index = {r["key"]:r for r in rooms}
        for k in order:
            for v in graph[k]:
                if v not in order:
                    index[v]["parent_key"] = k
                    order.append(v)
        assert len(order)==len(rooms), (n,set(index)-set(order))
        for k,*_ in SIDES[n]:
            assert len(graph[k])==1
        for path,_ in PATHS[n].values():
            keys = path.split()
            assert all(v in graph[u] for u,v in zip(keys,keys[1:]))
        return dict(floor_number=n,floor_index=3-n,name="2F 住院层" if n==2 else "1F 地下层",tag=f"{n}F",
                    entry_side="west" if n==2 else "east",exit_side="east" if n==2 else "west",
                    rooms=[index[k] for k in order],links=links,main_path=next(iter(PATHS[n].values()))[0].split()[1:-1])
    return [wing(2),wing(1)]


def gameplay(n):
    """保留逐房编成，场景生成器只更新自动求出的路线。"""
    folder = Path(__file__).resolve().parents[2] / "art_source/design/whitebox/tower_zones/expedition_02/v001/data/gameplay"
    return json.loads((folder / f"floor_{n:02d}_gameplay.json").read_text(encoding="utf-8"))


def routes(n, free, step):
    results = {}
    for label,(keys,line) in PATHS[n].items():
        length = 0
        for a,b in zip(line,line[1:]):
            length += dist(a,b)
            count = ceil(dist(a,b)/(step/2))
            for i in range(count+1):
                cell = tuple(round((u+(v-u)*i/count)/step) for u,v in zip(a,b))
                assert cell in free, (n,label,a,b,cell)
        results[label] = dict(length_m=round(length,1),points=line,keys=keys.split())
    return results
