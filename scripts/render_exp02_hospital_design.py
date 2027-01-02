"""Rebuild the design overlay from the room register, graph and 3F authored packs."""
import json
import re
from pathlib import Path
from collections import Counter
from html import escape

from render_expedition02_plan_sheet import collect_floor3_placement, load

DESIGN = Path(__file__).resolve().parents[1] / "docs/v0.1/design"
SOURCE = (DESIGN / "远征关卡02_最后一次叫号.md").read_text(encoding="utf8")
OUTPUT = DESIGN / "refs/expedition02/最后一次叫号.html"


def paragraphs(section):
    blocks = []
    for p in section.strip().split("\n\n"):
        blocks.append("<p>" + re.sub(r"\*\*(.*?)\*\*", r"<b>\1</b>", escape(p)) + "</p>")
    return "".join(blocks)


def records(part):
    for line in part.splitlines():
        if line.startswith("| ") and not line.startswith(("| 层 ", "| 房间键 ")):
            yield [col.strip() for col in line.strip("|").split("|")]


def floor_data(n):
    src = load(f"floors/floor_0{n}.json")
    plan = SOURCE.split(f"### {n}F 房间")[1].split("\n##")[0]
    rows = list(records(plan))
    rooms = {key: dict(name=name, rank=int(rank), purpose=purpose, fight=fight, cue=cue,
                       points=[], notes=[], exits={}) for key, name, rank, purpose, fight, cue in rows}
    assert len(rooms) == len(rows) == len(src["rooms"])
    for row in src["rooms"]:
        key = row["key"]
        room = rooms[key]
        assert room["name"] == row["room_name_zh"], key
        x, y = row["center_m"]
        w, h = row["size_m"]
        lane = n == 3 and re.fullmatch("[tmbv][0-9]", key) is not None
        room.update(x=x, y=y, w=w, h=h, lane=lane or row["template_id"].startswith("lane_"), origin=row["center_m"])
        for port in row["connection_ports"]:
            dx, dy = port["position_m"]
            room["exits"][port["target"]] = [row["center_m"][0]+dx, row["center_m"][1]+dy,
                                               port["door_width_m"], bool(port["outward"][0])]
    furnished = next(f for f in load("furnishing_placement.json")["floors"] if f["floor_number"] == n)
    for row in furnished["rooms"]:
        cover = rooms[row["room_key"]]["banks"] = []
        for piece in row["instances"]:
            if piece.get("structural_cover"):
                w, depth, height = piece["size_m"]
                if piece["yaw_deg_plan"] == 90:
                    w, depth = depth, w
                cover.append([*piece["world_origin_m"], w, depth, height, piece["prototype_label"]])
    for k, r in rooms.items():
        for other, port in r["exits"].items():
            assert rooms[other]["exits"][k] == port, (n, k, other)
    paths = {"推荐": ["entry", *src["main_path"], "extraction" if n == 1 else "exit_stair"]}
    if n == 3:
        paths = {"北线 · 转诊": paths["推荐"]}
        for title, keys in (("中线 · 速通", "m2 v3 b1"), ("南线 · 追击", "v4 b2 b1"),
                            ("西外环", "m2 m0 v6")):
            paths[title] = ["entry", "room_01", "room_02", "m1", *keys.split(), "b0", "room_04", "exit_stair"]
        assert sum(r["lane"] and rooms[b]["lane"] for r in rooms.values() for b in r["exits"]) == 36
        g = load("gameplay/floor_03_gameplay.json")
        markers = collect_floor3_placement(g, src)
        for m in markers["monsters"]:
            room = rooms[m["room"]]
            room["points"].append([m["x"]-room["origin"][0], m["y"]-room["origin"][1], m["kind"]])
        for t in markers["triggers"]:
            if t["type"] == "crawl_start":
                continue
            key = {"corner_trigger": "corner_hall", "red_circle": "room_02", "flashlight_door": "room_01"}[t["type"]]
            room = rooms[key]
            room["points"].append([t["x"]-room["x"], t["y"]-room["y"], "switch", t.get("radius", 7.5)])
        for c in g["crawl_events"]:
            k = c.get("room_key", c.get("from_room_key"))
            r = rooms[k]
            endpoints = []
            for side in ("from", "to"):
                a, b = c[side+"_local_m"]
                base = rooms[c.get(side+"_room_key", k)]
                endpoints.extend([base["x"]+a, base["y"]+b])
            r["crawl"] = endpoints
    else:
        cfg = load(f"gameplay/floor_0{n}_gameplay.json")
        paths = {name: route["keys"] for name, route in cfg["routes"].items()}
        for path in paths.values():
            assert all(rooms[k]["lane"] for k in path[1:-1])
        for event in cfg["events"]:
            room = rooms[event["room_key"]]
            reason = "前队全清" if event.get("requires") else "进房"
            if "center" in event:
                tx,ty = event["center"]
                room["points"].append([tx,ty,"switch",event["radius"]])
                reason = f"踩圈 ({tx}, {ty}) 半径 {event['radius']} m"
                if room["lane"] and event["packs"] and not event.get("seal_group") and not event.get("reward_item_id"):
                    room["notes"].append("手电可避战 · 7.5 m 内照稳 1 秒，先踩圈则迎战")
            for pack in event["packs"]:
                room["notes"].append(reason + " · " + ("病人" if pack["kind"]=="zombie" else "护士") + "　" +
                                     " ".join(f"({x}, {y})" for x,y in pack["points"]))
                for x,y in pack["points"]:
                    room["points"].append([x,y,pack["kind"]])
    for path in paths.values():
        for a, b in zip(path, path[1:]):
            assert b in rooms[a]["exits"], (a, b)
    for k, room in rooms.items():
        for x, y, kind, *_ in room["points"]:
            assert abs(x) <= room["w"]/2 and abs(y) <= room["h"]/2, (k, x, y)
            if room.get("core"):
                assert max(abs(x),abs(y)) > room["core"]/2
    counts = Counter(m[2] for r in rooms.values() for m in r["points"] if m[2] != "switch")
    assert (counts["zombie"], counts["nurse"], counts["boss"]) == {3:(285,15,1), 2:(60,6,0), 1:(72,15,0)}[n]
    print(n, len(rooms), counts)
    story = SOURCE.split(f"### {n}F · ")[1].split("\n##")[0].split("\n", 1)[1]
    return dict(rooms=rooms, paths=paths, routes=cfg["routes"] if n<3 else {}, total=sum(counts.values()), story=paragraphs(story),
                art=next(OUTPUT.parent.glob(f"concept_{n}F_*.jpg")).name)


def build():
    data = {n: floor_data(n) for n in (3, 2, 1)}
    text = TEMPLATE.replace("@DATA@", json.dumps(data, ensure_ascii=False, separators=(",", ":")))
    text = text.replace("@INTRO@", paragraphs(SOURCE.split("## 同一条规则，三种打法")[1].split("\n##")[0]))
    text = text.replace("@RULES@", paragraphs(SOURCE.split("## 读得懂的微恐怖")[1].split("\n##")[0]))
    text = text.replace("@NOTES@", paragraphs("**战斗预算**"+SOURCE.split("**战斗预算**")[1]))
    OUTPUT.write_text(text, encoding="utf8", newline="\n")


TEMPLATE = r"""<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>17 号病区 · 远征 02 破旧医院</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#10191d;color:#e2e9e6;font:15px/1.68 "Microsoft YaHei",sans-serif;--a:#8ee5ca;--dim:#acbcbe;--stroke:#34464d}
main{max-width:1440px;margin:auto;padding:22px 3vw 52px}
header{background:linear-gradient(95deg,#0b171bf7 16%,#0d191ed9 38%,#0e161946 80%),var(--art,none) 60% 52%/cover;border:1px solid var(--stroke);padding:25px 32px;border-radius:12px;position:relative}
small,.eyebrow{font:600 12px/1.6 Consolas,monospace;color:var(--a);letter-spacing:1.4px}
h1,h2,h3,p{margin:0}h1{font:700 43px/1.5 "Songti SC","SimSun",serif;letter-spacing:5px;margin:4px 0}
header p{color:#e3e0ce;letter-spacing:1px}header span{font-size:11px;position:absolute;right:14px;bottom:8px;text-shadow:1px 1px 4px black}
nav,.bar,.wrap,.legend{display:flex;align-items:center;gap:7px;flex-wrap:wrap}
nav{margin:18px 0 14px}button,select,summary{cursor:pointer;color:inherit;font:inherit}
button,select{background:#19282e;border:1px solid #394d55;border-radius:6px;padding:5px 12px;font-size:13px}
button:hover,button:focus-visible,summary:hover{color:var(--a);border-color:var(--a)}
nav button{font-weight:600;padding:8px 19px;font-size:15px}
button.on{background:var(--a);border-color:var(--a);color:#0f2527}
#meta{margin-left:auto;color:var(--dim);font-size:13px}
.layout{display:grid;grid-template-columns:minmax(0,2.5fr) minmax(305px,1fr);gap:15px;align-items:start}
.box,details{background:#152329;border:1px solid var(--stroke);border-radius:10px;overflow:hidden}
.bar{padding:12px 14px;border-bottom:1px solid var(--stroke)}.bar button{font-size:12px;padding:4px 9px}
#plot{overflow:auto;background-color:#101c21;background-image:radial-gradient(#2a3b42 1px,transparent 1px);background-size:18px 18px}
svg{display:block;width:100%;min-width:685px}svg text{text-anchor:middle;dominant-baseline:central;fill:#eef2ed;paint-order:stroke;stroke:#18252b;stroke-width:.65;stroke-linejoin:round}
svg .room{cursor:pointer}svg .room:hover,svg .room:focus{stroke:white;stroke-width:.75;outline:none}
svg path,svg text,svg circle,svg .ink{pointer-events:none}
.legend{font-size:12px;gap:6px 15px;color:#c2d1d1;padding:10px 15px;border-top:1px solid var(--stroke)}
aside{padding:18px 20px}h2{font-size:23px;margin:7px 0}h3{font-size:13px;color:var(--a);margin:14px 0 4px}
aside p{font-size:14px}aside button{padding:3px 8px}#brief{font-size:15px;color:#ffe3ac}
.caption{color:var(--dim);font-size:12px;line-height:1.65}.flow{margin-top:15px;padding:13px 16px}
.flow .wrap{margin-top:9px}.flow button{padding:3px 7px;border:0;border-bottom:3px solid var(--risk);border-radius:3px}
details{margin-top:12px}summary{padding:13px 18px;font-weight:600}article{padding:0 18px 14px}article p{max-width:78em;margin:10px 0;color:#cedbda}b{color:var(--a)}
.item{padding:15px 0;border-top:1px solid var(--stroke);break-inside:avoid}
.item p{margin:4px 0}#log{display:grid;gap:5px;margin-top:9px}.point{color:var(--dim);font-size:12px}
@media(max-width:950px){.layout{grid-template-columns:1fr}#meta{width:100%}nav button{padding:7px 10px;font-size:13px}header{padding:18px}h1{font-size:29px}header p{font-size:12px;padding-bottom:14px}main{padding:10px}}
@media print{body{print-color-adjust:exact;-webkit-print-color-adjust:exact}.layout{display:block}svg{min-width:0}details,article{display:block!important}header{break-inside:avoid}nav button:not(.on){display:none}}
</style></head><body><main>
<header><div class="eyebrow">SHELLSTORM 2　/　远征 02　　破旧医院　　·　　三层玩法设计</div>
<h1>17 号病区</h1><p>3F 开门时机　/　2F 照圈或换路　/　1F 取药或突围</p><span>运行白盒　/　路线与交战选择</span></header>
<nav id="floors"></nav><div class="layout"><section class="box">
<div class="bar" id="tools"></div><div id="plot"></div>
<div class="legend"><span style="color:#96ecd6">━ 选中路线</span><span style="color:#f8d698">━ 房门</span><span style="color:#90bbef">▰ 高柜与隔断</span><span style="color:#7ac3b7">▰ 床椅低台</span><span style="color:#ff8b73">● 病人</span><span style="color:#e8acff">◆ 护士</span><span>✦ 小 Boss</span><span style="color:#ffcd65">⊕ 触发 / 交互</span><span style="color:#ff7366">◌ 唤醒范围</span><span style="color:#dbadee">┄ 高墙爬行</span></div></section>
<aside class="box" id="card"></aside></div>
<section class="box flow"><div class="caption" id="status"></div><div class="wrap" id="steps"></div></section>
<details><summary>余光里的护士　/　手电转角与近墙掠影</summary><article><video controls muted playsinline preload="none" style="width:100%;max-width:960px" src="ward17_glimpse.mp4"></video><p>2F 实机定点节选，录制时隔离战斗和红圈。关灯或偏离时不出现，照到才逃入暗廊。近墙掠影在另一段走廊独立触发。</p></article></details>
<details><summary>无声演绎实机片段　/　门前回望、试探、收影</summary><article><video controls muted playsinline preload="none" style="width:100%;max-width:960px" src="ward17_silent.mp4"></video><p>定点实机录制，分段展示。<a style="color:#9bdcca" href="独立Boss关_隔离区.html">单独查看 Boss 关设计 · 断灯回廊</a></p></article></details>
<details open><summary id="chapter"></summary><article id="story"></article></details>
<details><summary>三层共同玩法　/　踩圈、拉开、反击</summary><article>@INTRO@</article></details>
<details><summary>地圈、落影和退路　/　预警、资源和反制</summary><article>@RULES@</article></details>
<details><summary>本层逐房清单　/　触发、队列和奖励</summary><article id="roomlist"></article></details>
<details><summary>战斗预算、接入边界与验收走法</summary><article>@NOTES@</article></details>
</main><script>
const data=@DATA@, el=id=>document.getElementById(id), names={3:"门诊迷宫",2:"住院病区",1:"急诊与后院"},
themes={3:"选路，绕开休眠群",2:"选时机，分开前后队",1:"抢转角，连续突围"}, minutes={3:"10–13",2:"6–9",1:"6–8"},
colors=["#80c9b3","#74b9be","#8caabd","#e6c07f","#e89772","#f47c78"];
let floor=3, rooms, key, route, overlay=false, zoom=false, showBanks=true;
function button(label,fn,active=false){return '<button class="'+(active?'on':'')+'" onclick="'+fn+'">'+label+'</button>'}
function change(n){
 floor=n;rooms=data[n].rooms;route=Object.keys(data[n].paths)[0];key=({3:"room_02",2:"n2",1:"vm"})[n];
 document.body.style.setProperty("--a",({3:"#8ee5ca",2:"#f4ce91",1:"#a8cdfc"})[n]);
 document.querySelector("header").style.setProperty("--art","url('"+data[n].art+"')");
 el("floors").innerHTML=[3,2,1].map(i=>button(i+"F　"+names[i],"change("+i+")",n==i)).join("")+
 '<span id="meta">'+(n==3?"35 个区块":(Object.keys(rooms).length-5)+" 段走廊 + 3 间侧室")+'　/　全触发 '+data[n].total+' 敌　/　'+(n==3?'探索':n==2?'分流与夹击':'连续接战')+'</span>';
 el("chapter").textContent=n+"F　"+themes[n]+"　/　楼层导演笔记";
 const shots={3:["3f_spawn","安全入口的唯一西行标线"],2:["2f_fork","分流廊的远袭与近战选择"],1:["1f_e","可绕行的手术室封锁战"]};
 el("story").innerHTML=data[n].story+'<figure style="margin:18px 0"><img loading="lazy" style="display:block;width:100%;max-width:1000px" alt="'+shots[n][1]+'" src="flow_'+shots[n][0]+'.png"><figcaption>Godot 实机定点取景　·　'+shots[n][1]+'</figcaption></figure>';
 el("roomlist").innerHTML=Object.entries(rooms).map(([k,r])=>'<div class="item">'+pick(k)+'　<b>'+r.purpose+'</b><p>'+r.fight+'</p><p>'+r.cue+'</p>'+notes(r)+'</div>').join('');
 render();el("plot").scrollLeft=0;
}
function pick(k){return button(rooms[k].name,"selectRoom('"+k+"')")}
function selectRoom(k){key=k;render()}
function notes(r){
 let info=r.notes.slice();
 if(floor==3){
  for(const [x,y,t,rad] of r.points)if(t=="switch")info.push("触发 ("+x+", "+y+")　半径 "+rad+" m");
  if(r.crawl)info.push("爬行路径（全层坐标） "+r.crawl.slice(0,2).join(", ")+" → "+r.crawl.slice(2).join(", "));
  for(const [t,label] of Object.entries({zombie:"病人",nurse:"护士",boss:"小 Boss"})){
   const pts=r.points.filter(p=>p[2]==t);
   if(pts.length)info.push(label+" ×"+pts.length+"　"+pts.map(([x,y])=>"("+Number(x.toFixed(2))+", "+Number(y.toFixed(2))+")").join(" "));
  }
 }
 return info.map(x=>'<div class="point">'+x+'</div>').join("");
}

function render(){
 const d=data[floor], path=d.paths[route], r=rooms[key], count=r.points.filter(p=>p[2]!="switch").length;
 el("tools").innerHTML=Object.keys(d.paths).map(t=>button(t+(floor<3?" · "+d.routes[t].length_m+" m":""),"route='"+t+"';render()",route==t)).join("")+
 button(overlay?"隐藏点位":"怪物与触发","overlay=!overlay;render()",overlay)+button(showBanks?"隐藏大件":"显示大件","showBanks=!showBanks;render()",showBanks)+button(zoom?"还原":"放大","zoom=!zoom;render()",zoom);
 el("card").innerHTML='<small>'+floor+'F　/　'+key.toUpperCase()+'</small><h2>'+r.name+'</h2><div id="brief">'+r.purpose+'</div>'+
 '<div class="caption">'+r.w+' × '+r.h+' m　·　紧张度 '+r.rank+'/5　·　最多 '+count+' 敌</div><h3>触发与编成</h3><p>'+r.fight+
 '</p><h3>视觉与应对</h3><p>'+r.cue+'</p>'+(r.banks.length?'<h3>结构白盒 · '+r.banks.length+' 组</h3><p>沿墙布置，局部向内伸出。门口到中央直通。</p><p>'+r.banks.map(([x,y,w,h,z,name])=>name+'　'+w+' × '+h+' m　高 '+z+' m').join('<br>')+'</p>':'')+'<h3>相邻房间</h3><div class="wrap">'+Object.keys(r.exits).map(pick).join('')+
 '</div>'+(overlay?'<h3>局部坐标（米）</h3>'+notes(r):'')+'<h3>查看其他房间</h3><select aria-label="房间" onchange="selectRoom(this.value)">'+Object.keys(rooms).map(k=>'<option value="'+k+'" '+(key==k?'selected':'')+'>'+rooms[k].name+' · '+k+'</option>').join('')+'</select>';
 el("status").textContent="按路线查看房间　·　"+(floor==3?"15 段走廊宽 10 m，18 处接缝为 5 m 无门通道。":"5 米走廊全程互通。黄线标侧门，廊内红圈可在圈外照稳 1 秒。")+" 点击房间看详情，色条从浅绿到红表示紧张度。";
 el("steps").innerHTML=path.map(k=>'<span style="--risk:'+colors[rooms[k].rank]+'">'+pick(k)+'</span>').join(" → ");
 const view=({3:"-87 6 254 151",2:"24 17 112 89",1:"33 0 103 88"})[floor];
 let shapes="",doors="",labels="",marks="",lines="",size=floor==3?3.55:floor==2?1.66:1.56;
 const line=(a,b,col,w,dash="")=>'<path d="M'+a+' L'+b+'" stroke="'+col+'" stroke-width="'+w+'" stroke-dasharray="'+dash+'" fill="none"/>';
 const label=(x,y,t,s,rot=0)=>'<text transform="translate('+x+' '+y+') rotate('+rot+')" font-size="'+s+'">'+t+'</text>';
 const box=(x,y,w,h,c)=>'<rect class="ink" x="'+(x-w/2)+'" y="'+(y-h/2)+'" width="'+w+'" height="'+h+'" fill="'+c+'"/>';
 for(const [k,a] of Object.entries(rooms)){
  const {x,y,w,h}=a;
  shapes+='<rect role="button" tabindex="0" aria-label="'+a.name+'" class="room" x="'+(x-w/2)+'" y="'+(y-h/2)+'" width="'+w+'" height="'+h+'" stroke="'+(k==key?'#ffdc8a':'#63808b')+'" stroke-width="'+(k==key?.8:.32)+'" fill="'+(k==key?'#62482f':path.includes(k)?'#23534f':a.rank==0?'#25454a':'#253641')+'" onclick="selectRoom(\''+k+'\')" onkeydown="if(event.key===\'Enter\')selectRoom(\''+k+'\')"><title>'+a.name+' · '+a.purpose+'</title></rect>';
  if(showBanks)for(const [bx,by,bw,bd,bh] of a.banks)shapes+=box(bx,by,bw,bd,bh>=1.3?"#90bbef":"#7ac3b7");
  if(a.core)shapes+=box(x,y,a.core,a.core,"#070e12");
  const vert=a.lane&&w<h, title=k=='entry'?'入口':k=='exit_stair'?'下楼':a.name;
  if(!overlay||!a.lane||floor<3&&!a.points.length)labels+=label(x,y+(overlay&&a.points.length?h*.29:0),title,Math.min(size,(a.core?a.core+1:(vert?h:w))*.93/title.length),vert?-90:0);
  for(const [b,[px,py,span,side]] of Object.entries(a.exits)){
   if(k>b)continue;
   const other=rooms[b], open=floor<3?span===5:other.lane&&a.lane;
   if(a.lane||other.lane){
    const u=a.lane?a:other,v=a.lane?other:a;
    const end=[Math.max(u.x-u.w/2,Math.min(u.x+u.w/2,px)),Math.max(u.y-u.h/2,Math.min(u.y+u.h/2,py))];
    const end2=[Math.max(v.x-v.w/2,Math.min(v.x+v.w/2,px)),Math.max(v.y-v.h/2,Math.min(v.y+v.h/2,py))];
    doors+=line(end,end2,open?'#305450':'#3d525a',open?5:span);
    if(open)doors+=box(px,py,side?1:5,side?5:1,"#305450");
   }
   if(!open)doors+=box(px,py,side?.85:span,side?span:.85,"#f8d698");
  }
  if(overlay){
   if(a.crawl)marks+=line(a.crawl.slice(0,2),a.crawl.slice(2),"#ebbbfc",.55,"1.4 0.8");
   for(const [dx,dy,t,rad] of a.points){
    const X=x+dx,Y=y+dy;
    if(t=="switch"){
     const wake=floor<3||k=="room_02";
     if(rad)marks+='<circle cx="'+X+'" cy="'+Y+'" r="'+rad+'" fill="'+(wake?'#ff433330':'#ffcb6014')+'" stroke="'+(wake?'#ff7366':'#ffce67')+'" stroke-width=".42" stroke-dasharray="1.2 .6"/>';
     marks+=label(X,Y,"⊕",3).replace('font-size','style="fill:#ffcd65" font-size');
    }else if(t=="zombie") marks+='<circle cx="'+X+'" cy="'+Y+'" r=".76" fill="#ff8b73" stroke="#3b221c" stroke-width=".2"/>';
    else marks+=label(X,Y,t=="boss"?"✦":"◆",t=="boss"?4:2.55).replace('font-size','style="fill:'+(t=="boss"?"white":"#e8acff")+'" font-size');
   }
  }
 }
 for(let i=0;i<path.length;i++){
  let r=rooms[path[i]], prev=r.exits[path[i-1]], next=r.exits[path[i+1]];
  for(let port of [prev,next])if(port){
   let [x,y]=port;
   if(r.lane){
    if(r.w<r.h)x=r.x;else y=r.y;
    lines+=line(port.slice(0,2),[x,y],"#93e3ca",.65);
   }
   lines+=line([r.x,r.y],[x,y],"#93e3ca",.65);
  }
 }
 if(floor<3){
  lines="";
  const pts=d.routes[route].points;
  pts.slice(1).forEach((pt,i)=>lines+=line(pts[i],pt,"#93e3ca",.32));
 }
 const [vx,vy,vw,vh]=view.split(" ").map(Number);
 labels+=label(vx+9,vy+7,"↑ 北",size)+line([vx+5,vy+vh-5],[vx+15,vy+vh-5],"#cfdfde",.5)+label(vx+10,vy+vh-7,"10 m",2.3);
 el("plot").innerHTML='<svg viewBox="'+view+'" style="width:'+(zoom?'165':'100')+'%">'+shapes+doors+(overlay&&floor==3?'':lines)+labels+marks+'</svg>';
}
const params=new URLSearchParams(location.search);
overlay=!params.has("route");change([1,2,3].includes(Number(params.get("floor")))?Number(params.get("floor")):3);
</script></body></html>"""


if __name__ == "__main__":
    build()
