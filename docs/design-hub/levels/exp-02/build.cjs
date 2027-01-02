// EXP-02 design sandbox. Edit the deltas here, then run node build.cjs.
// No runtime output. Fail closed on drift, invalid geometry or route discontinuity.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const sha = bytes => require('node:crypto').createHash('sha256').update(bytes).digest('hex');
const read = name => fs.readFileSync(path.join(__dirname, name));
const archive = read('../../world-hologram/versions/W016/world-data.json');
const baseline = JSON.parse(archive);
const source = baseline.hospital_source;
const floors = baseline.hospital;
const src = '../../../../data/level_plans/expedition_02/';
const hashes = {W016: sha(archive), furniture: sha(read(src + 'furnishing_placement.json'))};
assert.equal(hashes.W016, '01c192f6568af95a4f849d3bbfcfebf96b315c0496f57ee8c273d08d18608d03');
assert.equal(hashes.furniture, source.furnishing_sha256);
const parsed = name => JSON.parse(read(src + name));
const layer = n => floors.find(f => f.floor_number === n);
const room = (n, k) => {
  const r = layer(n).rooms.find(r => r.key === k);
  assert(r, 'Unknown room ' + n + ':' + k);
  return r;
};
const sum = (a,b) => [a[0]+b[0],a[1]+b[1]];
const sub = (a,b) => [a[0]-b[0],a[1]-b[1]];
const scale = (v,n) => [v[0]*n,v[1]*n];
const distance = (a,b) => Math.hypot(...sub(a,b));
const inside = (r,x) => sub(x,r.center_m).every((v,i) => Math.abs(v)<=r.size_m[i]/2);
const round = n => Math.round(n*10000)/10000;
const doors = [], migrations = [], triggers = [];
for (const f of floors) {
  const n = f.floor_number;
  const plan = parsed('floors/floor_0'+n+'.json');
  const rules = read(src+'gameplay/floor_0'+n+'_gameplay.json');
  assert.equal(hashes['gameplay_'+n] = sha(rules), f.gameplay_sha256);
  const gameplay = JSON.parse(rules);
  f.wall_contract = plan.wall_contract;
  assert.equal(f.rooms.length, plan.rooms.length);
  for (const r of plan.rooms) {
    const b = room(n,r.key);
    for (const k of Object.keys(r)) assert.deepEqual(b[k],r[k],r.key+' '+k);
    // W016's single approach preview is not proof of the added passages.
    delete b.furniture_path_m;
    delete b.furniture_path_verified_grid;
  }
  const zones = n===3 ? gameplay.red_groups : gameplay.events.filter(e=>e.radius);
  for (const e of zones) triggers.push({
    floor:n, key:e.room_key, event:e.id, radius:e.radius_m||e.radius,
    at:sum(room(n,e.room_key).center_m,e.center_local_m||e.center),
    flashlight:n<3 && e.id!=='isolation'
  });
}

// Partitions in former voids. All coordinates are local to each floor, metres, +z south.
function infill(n,key,room_name_zh,x,z,w,d,parent_key) {
  const f = layer(n);
  assert(!f.rooms.some(r=>r.key===key));
  f.rooms.push({key,room_id:'f0'+n+'_'+key,room_name_zh,parent_key,room_type:'COMMON_ROOM',
    room_role:'branch',role:'branch',template_id:'sandbox_infill',template_rotation_deg:0,
    center_m:[x,z],size_m:[w,d],added:true,floor_order:f.rooms.length+1,connection_ports:[],
    wall_boxes:[],obstacles:[],furniture_instances:0,hospital_mobs:[],rewards:[],chests:[]});
}
infill(3,'dispense','配药间',105,32.5,10,15,'branch_a');
infill(3,'sterile','无菌转运带',50,102.5,40,5,'room_20_b4');
infill(2,'visits','探视厅',77.5,32.5,25,15,'branch_c');
infill(2,'issue','备药室',95,92.5,20,15,'branch_e');
infill(1,'wash','洗消间',85,72.5,20,15,'theatre');
infill(1,'chill','低温连廊',95,12.5,20,15,'branch_a');

// Only the two banks covering the east shutter change position, within their source rooms.
function rehang(key,name,to) {
  const r = room(3,key);
  const o = r.obstacles.find(o=>o.name===name);
  assert.equal(r.obstacles.filter(i=>i.source_node===o.source_node).length,1);
  migrations.push({floor:3,key,source_node:o.source_node,from:o.pos,to,
    yaw:o.yaw,reason:'A 闸两侧留出 3 m 净宽，沿用原摆件及朝向，移至同房空墙'});
  o.pos=to;
  o.moved=true;
}
rehang('room_20_b4','L07_shelf',[-9.4,-0.2]);
rehang('room_20_b5','L15_bed_bank',[8.4,1]);

function cut(n,a,b,x,z,width=2.4,gate=null) {
  const at=[x,z];
  for(const [key,target] of [[a,b],[b,a]]) {
    const r=room(n,key), p=sub(at,r.center_m);
    const outward=p.map((v,i)=>Math.abs(v)===r.size_m[i]/2 ? Math.sign(v):0);
    assert(!r.connection_ports.some(o=>o.target===target));
    r.connection_ports.push({port_id:'NEW_'+target,target,position_m:p,outward,
      door_width_m:width,door_clear_height_m:2.5,door_kind:gate?'standard_lift':'open_passage',
      door_open_mode:gate?'call_number':'',open_passage:!gate,added:true,gate});
  }
}
// 3F. Pharmacy to upper wards. Cut second approaches to all old cul-de-sacs.
cut(3,'branch_a','dispense',110,26.75);
cut(3,'dispense','room_20_a4',100,27.5);
cut(3,'room_20_a1','t0',-25,25);
cut(3,'room_20_a2','t0',1.75,25);
cut(3,'room_20_b1','v6',-15,98.25);
cut(3,'room_20_b2','v6',-15,107.5);
cut(3,'room_20_b3','m0',2,80);
// Each shutter chamber keeps two independent escapes, even on loss of power.
cut(3,'room_20_b4','v3',30,85.5);
cut(3,'room_20_b5','v4',70,97);
cut(3,'room_20_b4','room_20_b5',50,89,3,'A');
cut(3,'room_20_b4','sterile',33,100,3,'B');
cut(3,'sterile','v3',30,102.5,3);
cut(3,'sterile','v4',70,102.5,3);
cut(3,'sterile','room_20_b6',31.75,105);
cut(3,'sterile','room_20_b7',54,105);
// 2F. The north and south bypasses both rejoin before the staircase.
cut(2,'visits','branch_c',65,28);
cut(2,'visits','branch_d',90,27.5);
cut(2,'visits','n2',82.5,40);
cut(2,'issue','branch_e',85,96.5);
cut(2,'issue','s2',99,85);
// 1F. Two supply loops, no shortcut across the extraction encounter.
cut(1,'wash','theatre',95,67.5);
// Both exits obey the original theatre encounter. The new west exit is a real shutter.
for(const key of ['wash','theatre']){
 const p=room(1,key).connection_ports.find(p=>p.target===(key==='wash'?'theatre':'wash'));
 Object.assign(p,{door_kind:'standard_lift',door_open_mode:'seal_group_or',open_passage:false});
}
cut(1,'wash','branch_b',75,77.75);
cut(1,'wash','s',82.5,65);
cut(1,'chill','branch_a',85,8);
cut(1,'chill','top',99,20);

// Axis-aligned boxes are exact for these source yaws. Test clear opening width 1 m
// into both sides, including ports not visited by the main preview.
const boxes = new Map();
function overlap(a,b) {
  return [0,1].every(i=>Math.abs(a.p[i]-b.p[i]) < a.h[i]+b.h[i]-1e-7);
}
let pairChecks=0, portChecks=0, groundPoints=0;
for(const f of floors) {
  const n=f.floor_number;
  for(const [ix,r] of f.rooms.entries()) {
    for (const s of f.rooms.slice(ix+1)) {
      assert(!overlap({p:r.center_m,h:scale(r.size_m,.5)},{p:s.center_m,h:scale(s.size_m,.5)}),
        'Overlapping rooms '+r.key+' '+s.key);
    }
    const obstacles = r.obstacles.map(o=>{
      assert(o.yaw%90===0 && o.blocking);
      const h=scale(o.yaw%180 ? [o.d,o.w] : [o.w,o.d],.5);
      return {p:sum(r.center_m,o.pos),h,node:o.source_node};
    });
    boxes.set(r,obstacles);
    for (const [i,o] of obstacles.entries()) {
      assert(inside(r,sum(o.p,o.h)) && inside(r,sub(o.p,o.h)),o.node+' out of bounds');
      for(const b of obstacles.slice(i+1)) if(o.node!==b.node) {
        pairChecks++;
        assert(!overlap(o,b),o.node+' overlaps '+b.node);
      }
    }
    for(const m of [...r.hospital_mobs,...r.rewards]) {
      // Crawlers are projected from above the wardrobes and chairs.
      if(m.event==='护士爬行') continue;
      const p=sum(r.center_m,m.point);
      assert(inside(r,p)&&!obstacles.some(o=>overlap(o,{p,h:[.42,.42]})),r.key+' invalid spawn');
      groundPoints++;
    }
    for(const [i,p] of r.connection_ports.entries()) {
      const s=room(n,p.target);
      const q=s.connection_ports.find(q=>q.target===r.key);
      const at=sum(r.center_m,p.position_m);
      const w=p.door_width_m, h=p.door_clear_height_m;
      const id=[n,...[r.key,s.key].sort()].join('/');
      assert(q && Math.hypot(...p.outward)===1,id);
      assert.deepEqual(sum(q.outward,p.outward),[0,0],id);
      assert.deepEqual(sum(s.center_m,q.position_m),at,id);
      assert(w>=2.2 && h>=2.5 && q.door_width_m===w && q.door_clear_height_m===h,id);
      assert(q.gate===p.gate && q.added===p.added,id);
      const normal=p.outward[0] ? 0 : 1, tangent=1-normal;
      assert.equal(p.position_m[normal],r.size_m[normal]*p.outward[normal]/2,id);
      assert(Math.abs(p.position_m[tangent])+w/2 <= r.size_m[tangent]/2,id);
      for(const x of r.connection_ports.slice(i+1)) if(distance(p.outward,x.outward)===0) {
        assert(distance(p.position_m,x.position_m)>(w+x.door_width_m)/2,'Overlapping doors '+id);
      }
      const approach={p:at,h:p.outward.map(v=>v?1:w/2)};
      const block=obstacles.find(o=>overlap(o,approach));
      assert(!block,'Blocked door '+id+' '+block?.node);
      portChecks++;
      Object.assign(p,{id,at});
      if (!q.id) doors.push({id,floor:n,a:r.key,b:s.key,at,width:w,height:h,
        outward:p.outward,added:Boolean(p.added),gate:p.gate||null,kind:p.door_kind,mode:p.door_open_mode,
        event:[r.key,s.key].includes('theatre')?'seal':id==='3/exit_stair/room_04'?'hook':null});
    }
  }
}
assert.equal(portChecks,doors.length*2);


// Sweep a square envelope continuously against every box (slab intersection).
// A square conservatively contains the player's 0.50 m radius disk.
function hit(a,b,box,pad) {
  let lo=0, hi=1;
  for(let i=0;i<2;i++) {
    const half=box.h[i]+pad-1e-7;
    const x=a[i]-box.p[i],v=b[i]-a[i];
    if(Math.abs(v)<1e-8) {
      if(Math.abs(x)>half) return false;
    } else {
      const t0=(-half-x)/v,t1=(half-x)/v;
      lo=Math.max(lo,Math.min(t0,t1));
      hi=Math.min(hi,Math.max(t0,t1));
    }
  }
  return lo<=hi;
}

// Shortest visible polyline via inflated obstacle corners. No straight-line fallback.
function route(r,start,end) {
  const obs=boxes.get(r);
  for(const pad of [1.25,1,.85,.7]) {
    const valid=a=>sub(a,r.center_m).every((x,i)=>Math.abs(x)<=r.size_m[i]/2-pad-.15+1e-7);
    const clear=(a,b)=>!obs.some(o=>hit(a,b,o,pad));
    if(![start,end].every(p=>valid(p)&&clear(p,p))) continue;
    if(clear(start,end)) return [start,end];
    const pts=[start,end];
    for(const o of obs) for(const sx of [-1,1]) for(const sz of [-1,1]) {
      const p=sum(o.p,[(o.h[0]+pad+.02)*sx,(o.h[1]+pad+.02)*sz]).map(round);
      if(valid(p)&&clear(p,p))pts.push(p);
    }
    const costs=pts.map(()=>Infinity), paths=[[start]], visited=new Set();
    costs[0]=0;
    while(visited.size<pts.length) {
      let i=-1;
      for(let j=0;j<pts.length;j++) if(!visited.has(j)&&costs[j]<(costs[i]??Infinity)) i=j;
      if(i<0)break;
      if(i===1)return paths[i];
      visited.add(i);
      for(let j=0;j<pts.length;j++) {
        const cand=costs[i]+distance(pts[i],pts[j]);
        if(!visited.has(j)&&cand<costs[j]&&clear(pts[i],pts[j])) {
          costs[j]=cand;
          paths[j]=[...paths[i],pts[j]];
        }
      }
    }
  }
  throw Error('No path in '+r.key+' '+start+' to '+end);
}
const lane = p=>sub(p.at,scale(p.outward,1.75));
// Validate centre-to-door access for every arm of every junction. An approach
// may touch the room boundary at the door centre only, normal to the opening.
let swept=0;
function verify(r,points) {
  for(let i=1;i<points.length;i++) {
    const a=points[i-1], b=points[i];
    assert(inside(r,a)&&inside(r,b));
    for (const o of boxes.get(r)) assert(!hit(a,b,o,.65),'Furniture '+o.node+' '+a+' to '+b);
    for(const p of [a,b]) {
      const port=r.connection_ports.find(d=>distance(d.at,p)<1e-7);
      if(port) {
        const inward=sub(p===a?b:a,p);
        assert(distance(inward,scale(port.outward,-1.75))<1e-7);
      } else assert(sub(p,r.center_m).every((v,i)=>Math.abs(v)<=r.size_m[i]/2-.85+1e-7));
    }
    swept++;
  }
}
for(const f of floors) for(const r of f.rooms) for(const p of r.connection_ports) {
  p.access=[...route(r,r.center_m,lane(p)),p.at];
  verify(r,p.access);
}

const chapters=[],branches=[];
function segment(list,floor,state,name,detail,sequence,waypoints={},change=false) {
  const keys=sequence.split(' ');
  const points=[],transits=[];
  let length=0;
  const append=p=>{
    if(points.length) {
      const d=distance(points.at(-1),p);
      if(d<1e-7)return;
      length+=d;
    }
    points.push(p);
  };
  for(const [i,key] of keys.entries()) {
    const r=room(floor,key);
    const port=k=>{
      if(!k)return;
      const d=r.connection_ports.find(p=>p.target===k);
      assert(d && (!d.gate||d.gate===state),name+' invalid door '+key+' '+k);
      return d;
    };
    const prev=port(keys[i-1]),next=port(keys[i+1]);
    const stops=[prev?lane(prev):r.center_m,...(waypoints[key]||[]),next?lane(next):r.center_m];
    const local=prev?[prev.at]:[];
    for(let j=1;j<stops.length;j++) {
      const part=route(r,stops[j-1],stops[j]);
      local.push(...(j>1?part.slice(1):part));
    }
    if(next)local.push(next.at);
    verify(r,local);
    local.forEach(append);
    if(next)transits.push({id:next.id,at:next.at,distance_m:round(length)});
  }
  const last=list.at(-1);
  if(list===chapters&&last?.floor===floor)assert.deepEqual(last.path.at(-1),points[0]);
  list.push({floor,state,name,detail,keys,path:points,length_m:round(length),transits,switch:change});
}
const main=(...a)=>segment(chapters,...a);
const side=(...a)=>segment(branches,...a);
main(3,'A','门诊 · 北门的影子','从东梯往西，五名病人逼近。北门先映出护士，照亮门楣后转入候诊长廊。',
  'entry room_01 room_02',{room_01:[[130,100]],room_02:[[132.5,76],[138,74],[138,63]]});
main(3,'A','取药 · 另一扇门','避开红圈，在药房取补给。配药间通消毒间，经值班室回中廊，跟着 17 号灯找到护士站。',
  'room_02 branch_a dispense room_20_a4 v2 room_20_a5 m1 m2 room_20_b4',
  {room_02:[[119,52]],branch_a:[[117.5,23.5]],room_20_a5:[[90,60]]});
main(3,'A','东闸 · 观察室','穿 A 闸进观察室，绕开床排，从北门折回中廊。沿熟悉的椅背再进护士站。',
  'room_20_b4 room_20_b5 m1 m2 room_20_b4',{room_20_b5:[[60,90]]});
main(3,'B','换号 · 南闸抬起','黄灯预警，B 先开、A 后关。原北门常通。穿无菌转运带和药库，在南线向西。',
  'room_20_b4 sterile room_20_b6 b1',{room_20_b6:[[40,115]]},true);
main(3,'B','抢救室 · 截断拖链','向西进抢救室，截断吞噬者的钩线。击败它后从西门下行，无需清掉全部随从。',
  'b1 b0 room_04 exit_stair',{room_04:[[-44,132],[-50,128],[-54,124]]});
main(2,'B','住院 · 床区换线','从西梯入分流廊，北折取药。由探视厅跨过病床伏击点，折回联络廊。',
  'entry west nw n1 branch_c visits n2 cross',{branch_c:[[57.5,32.5]],visits:[[77.5,32.5]]});
main(2,'B','补电 · 南廊折返','灯照圈心留一秒。向南取电池，穿备药室回到折返廊，留意东梯前的护士。',
  'cross s1 branch_e issue s2 se east exit_stair',{branch_e:[[77.5,92.5]]});
main(1,'B','急诊 · 开门代价','东梯外即遇追兵。进入手术室后清场取药，洗消间的侧门直通器械库。',
  'entry e theatre wash branch_b w',{theatre:[[102.5,72.5]],wash:[[85,72.5]],branch_b:[[67.5,72.5]]});
main(1,'B','后院 · 最后一折','放弃北侧冷藏室的物资，沿西折廊甩开追兵。穿过撤离廊，后院不再追加敌人。',
  'w vw m1 extraction');

side(3,'A','北线 · 外环','绕开转诊厅封锁，经过处置室、输液室和留观室回到抢救室前。',
  'm1 v2 t1 t2 v1 room_20_a2 t0 room_20_a1 v5 m0 room_20_b1 v6 room_20_b2 b0');
side(3,'B','南线 · 换药回环','A 闸关闭后可从西门借道转运带进观察室，再从废物间折回换药室。',
  'room_20_b4 v3 sterile v4 room_20_b5 m1 v4 room_20_b8 b2 room_20_b7 sterile room_20_b6 b1 v3 room_20_b3 m0 m2 room_20_b4');
side(3,'A','转诊厅 · 绕圈','穿过检查室，在转诊厅避开房心，沿北线回中廊。',
  'm2 room_20_a3 corner_hall t2 v1 m2',{corner_hall:[[47.5,41],[47.5,31]]});
side(2,'B','北线 · 隔离室','取道探视厅，到隔离室观察另一边的埋伏。走转运竖廊，照稳中央红圈再回分流廊。',
  'west up n2 n1 branch_c visits branch_d n3 ne east down n3 n2 cross s1 sw west');
side(1,'B','冷藏 · 低温连廊','以药水为目标，换到北侧绕行线，折回撤离廊。',
  'e ve m3 rise top chill branch_a top fall m1');
side(1,'B','中折 · 两次照圈','跳过手术室封门战，从洗消间反取电池，折回中廊直穿两道伏击线。',
  'e s wash branch_b w s vm m2 m1');

const reels=[...chapters,...branches];
for(const f of floors) for(const r of f.rooms) {
  assert(reels.some(c=>c.floor===f.floor_number&&c.keys.includes(r.key)),'Unvisited '+r.key);
}
const shown=new Set(reels.flatMap(c=>c.transits.map(t=>t.id)));
for(const d of doors.filter(d=>d.added))assert(shown.has(d.id),'Unplayed '+d.id);

// Independent floor-wide sweep. Generate actual wall strips with holes in
// each state, then check the entire polyline across room boundaries.
function walls(f,state) {
  const result=[];
  for(const r of f.rooms) for(const axis of [0,1]) for(const sign of [-1,1]) {
    const t=1-axis, half=r.size_m[t]/2;
    const open=r.connection_ports.filter(p=>p.outward[axis]===sign&&(!p.gate||state.includes(p.gate)))
      .map(p=>[p.position_m[t]-p.door_width_m/2,p.position_m[t]+p.door_width_m/2])
      .sort((a,b)=>a[0]-b[0]);
    let cursor=-half;
    for(const [left,right] of [...open,[half,half]]) {
      if(left>cursor) {
        const p=[...r.center_m],h=[0,0];
        p[axis]+=sign*r.size_m[axis]/2;
        p[t]+=(cursor+left)/2;
        h[axis]=f.wall_contract.wall_thickness_m/2;
        h[t]=(left-cursor)/2;
        result.push({p,h,node:r.key+' wall'});
      }
      cursor=right;
    }
  }
  return result;
}
let runs=0,transits=0;
for(const f of floors) for(const state of ['A','AB','B','none']) {
  const blocks=[...walls(f,state),...f.rooms.flatMap(r=>boxes.get(r))];
  function sweep(points,label) {
    for (let i=1;i<points.length;i++) {
      const obstacle=blocks.find(o=>hit(points[i-1],points[i],o,.65));
      assert(!obstacle,label+' '+state+' blocked by '+obstacle?.node);
    }
  }
  for (const c of reels.filter(c=>c.floor===f.floor_number)) {
    const active=c.transits.every(t=>{
      const gate=doors.find(d=>d.id===t.id).gate;
      return !gate||state.includes(gate);
    });
    if(active){sweep(c.path,c.name);runs++;}
    if(c.switch) {
      assert.equal(c.state,'B');
      assert.deepEqual(c.path[0],room(3,'room_20_b4').center_m);
      sweep([c.path[0],c.path[0]],'changeover');
    }
  }
  for(const d of doors.filter(d=>d.floor===f.floor_number&&(!d.gate||state.includes(d.gate)))) {
    const accesses=[d.a,d.b].map(k=>room(d.floor,k).connection_ports.find(p=>p.id===d.id).access);
    sweep([...accesses[0],...accesses[1].slice(0,-1).reverse()],d.id);
    transits++;
  }
}


// Undirected graph rank E - V + 1, computed only after connectivity is proven.
function topology(n,state,skip=[]) {
  const base=state==='W016';
  const rooms=layer(n).rooms.filter(r=>!(base&&r.added)&&!skip.includes(r.key));
  const edges=doors.filter(d=>d.floor===n&&!(base&&d.added)&&(!d.gate||state.includes(d.gate))&&
    !skip.includes(d.a)&&!skip.includes(d.b));
  const adj=new Map(rooms.map(r=>[r.key,[]]));
  for(const e of edges){adj.get(e.a).push(e.b);adj.get(e.b).push(e.a);}
  const parent=new Map([['entry',null]]);
  for (const k of parent.keys()) for(const j of adj.get(k)) if(!parent.has(j))parent.set(j,k);
  const dest=n===1?'extraction':'exit_stair';
  assert(parent.has(dest)&&parent.size===rooms.length,n+'F '+state+' disconnected');
  const route=[];
  for(let k=dest;k;k=parent.get(k))route.unshift(k);
  const leaves=rooms.filter(r=>adj.get(r.key).length===1&&r.key!==dest&&r.key!=='entry').map(r=>r.key);
  return {floor:n,state,rooms:rooms.length,doors:edges.length,reachable:parent.size,
    cycles:edges.length-rooms.length+1,leaves,route};
}
const states=['W016','A','AB','B','none'];
const graphs=states.map(state=>{
  const levels=[3,2,1].map(n=>topology(n,state));
  const total=k=>levels.reduce((s,x)=>s+x[k],0);
  return {state,levels,rooms:total('rooms'),doors:total('doors'),reachable:total('reachable'),
    cycles:total('cycles'),deadEnds:levels.flatMap(g=>g.leaves.map(k=>g.floor+'/'+k))};
});
for (const g of graphs.slice(1)) assert.equal(g.deadEnds.length,0);
const sealedBypasses=['A','B','none'].flatMap(state=>[
  topology(3,state,['corner_hall']),topology(1,state,['theatre'])]);
const links=[3,2].map(n=>({
  from:{floor:n,key:'exit_stair',at:room(n,'exit_stair').center_m},
  to:{floor:n-1,key:'entry',at:room(n-1,'entry').center_m},type:'scene_load',rise_m:-12
}));
for (const link of links) {
  const a=chapters.filter(c=>c.floor===link.from.floor).at(-1);
  const b=chapters.find(c=>c.floor===link.to.floor);
  assert.deepEqual(a.path.at(-1),link.from.at);
  assert.deepEqual(b.path[0],link.to.at);
}
const all=floors.flatMap(f=>f.rooms);
const count=k=>all.reduce((s,r)=>s+r[k].length,0);
const audit={
  graphs,sealedBypasses,rooms:all.length,doors:doors.length,ports:portChecks,
  addedRooms:all.filter(r=>r.added).length,addedDoors:doors.filter(d=>d.added).length,
  furniture:all.reduce((s,r)=>s+r.furniture_instances,0),collision:count('obstacles'),
  monsters:count('hospital_mobs'),rewards:count('rewards'),chests:count('chests'),
  groundPoints,pairChecks,swept,doorApproachDepth_m:1,minFurnitureMargin_m:.65,
  floorSweeps:{routes:runs,connections:transits,clearance_m:.65},
  minDoorWidth_m:Math.min(...doors.map(d=>d.width)),minDoorHeight_m:Math.min(...doors.map(d=>d.height)),
  length_m:round(chapters.reduce((s,c)=>s+c.length_m,0)),chapters:chapters.length,branches:branches.length
};
for(const k of ['furniture','collision','monsters','rewards'])assert.equal(audit[k],source[k]);
assert.equal(groundPoints+6,audit.monsters+audit.rewards);
assert.equal(audit.chests,0);
const data={schema:'exp02.hospital.proposal.v1',source:'W016',hashes,floors,doors,links,migrations,triggers,
  chapters,branches,audit};
const out=path.join(__dirname,'hospital.json');
const payload=JSON.stringify(data,null,2)+'\n';
if(process.argv.includes('--check'))assert.equal(fs.readFileSync(out,'utf8'),payload,'Regenerate hospital.json');
else fs.writeFileSync(out,payload);
console.table(graphs.map(({levels,...g})=>g));
console.table(chapters.map(c=>[c.name,c.state,c.length_m]));
const {graphs:_,sealedBypasses:__,...summary}=audit;
console.log(summary);

