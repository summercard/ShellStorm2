import * as T from 'three';
import {OrbitControls} from '../exp-00/OrbitControls.js';
import {createWard,createActors,compose,pose,switchDuration} from './ward.js';
import {createBoss} from './boss.js';

const $=id=>document.getElementById(id), $$=s=>Array.from(document.querySelectorAll(s));
const V=(...p)=>new T.Vector3(...p),clamp=(v,l,h)=>Math.max(l,Math.min(h,v));
const fmt=t=>[Math.floor(t/60),Math.floor(t%60)].map(k=>String(k).padStart(2,'0')).join(':');
const two=x=>String(x).padStart(2,'0');
const icons={
 back:'M20 12H4m7-7-7 7 7 7',snake:'M5 19h12a3 3 0 0 0 0-6H7a4 4 0 1 1 0-8h5m1 0 3-2 5 2-5 3-3-3',compare:'M10 4H3v16h7m4 0h7V4h-7m-2-2v20m3-15 3 3m-3 1 3 3m-3 1 3 3',help:'M12 2a10 10 0 1 0 0 20 10 10 0 1 0 0-20M9 9a3 3 0 1 1 4 3c-1 .5-1 1-1 2m0 3v.1',
 cube:'M12 2 2 7v10l10 5 10-5V7L12 2M2 7l10 5 10-5M12 12v10',top:'M3 3h18v18H3ZM3 12h18M12 3v18',focus:'M3 8V3h5m8 0h5v5m0 8v5h-5m-8 0H3v-5M12 8a4 4 0 1 0 0 8 4 4 0 1 0 0-8',tag:'M3 3h10l9 9-10 10-9-9Zm5 4a1 1 0 1 0 0 2 1 1 0 1 0 0-2',route:'M4 20h12a4 4 0 0 0 0-8H8a4 4 0 0 1 0-8h12m-3-3 3 3-3 3M4 18v4',
 switch:'M3 7h18l-4-4M21 17H3l4 4',all:'M4 4v16l10-8ZM14 5l8 7-8 7',prev:'M5 5v14M19 5 8 12l11 7Z',next:'M19 5v14M5 5l11 7-11 7Z',replay:'M4 10a8 8 0 1 1 2 8M4 4v6h6',play:'M6 3v18l14-9Z',pause:'M6 4h4v16H6Zm8 0h4v16h-4Z'
};
function icon(i){return '<svg class="icon" viewBox="0 0 24 24" fill="'+(['play','pause'].includes(i)?'currentColor':'none')+'" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="'+icons[i]+'"/></svg>'}
for(const b of $$('[data-icon]'))b.insertAdjacentHTML('afterbegin',icon(b.dataset.icon));
async function load(url){const r=await fetch(url,{cache:'no-store'});if(!r.ok)throw Error(url+' '+r.status);return r.json()}
const [h,plan,w016]=await Promise.all(['./hospital.json','./boss-plan.json','../../world-hologram/versions/W016/world-data.json'].map(load));
for(const c of h.branches)c.branch=true;
for(const c of [...h.chapters,...h.branches])compose(c,h);
const chapters=[...h.chapters,...plan.stages.map(stage=>({...stage,floor:0}))];
let total=0;
for(const [i,c] of chapters.entries()){c.start=total;c.index=i;total+=c.duration}
for(const [i,c] of h.branches.entries()){c.start=0;c.index=-1-i}
const bossStart=chapters[h.chapters.length].start, turn=chapters.find(c=>c.switch);
const names=['独立试战','1F 急诊','2F 住院','3F 门诊'];
const stage=$('stage'),scene=new T.Scene(),cam=new T.PerspectiveCamera(45,1,.08,1600);
const ortho=new T.OrthographicCamera(-1,1,1,-1,.08,1600);
const renderer=new T.WebGLRenderer({antialias:true,alpha:true,powerPreference:'high-performance'});
renderer.setPixelRatio(Math.min(devicePixelRatio,1.65));stage.prepend(renderer.domElement);
const controls=new OrbitControls(cam,renderer.domElement);
controls.enableDamping=false;controls.maxPolarAngle=1.565;controls.minDistance=7;controls.maxDistance=620;controls.screenSpacePanning=true;
const sun=new T.DirectionalLight(0xfff2da,1.97);sun.position.set(-32,55,28);
const fill=new T.DirectionalLight(0x8ed0ff,.84);fill.position.set(7,21,-35);
scene.add(new T.HemisphereLight(0xc4e4ff,0x49647d,1.65),sun,fill);
const grid=new T.GridHelper(900,180,0x25485b,0x203c4e);
grid.material.transparent=true;grid.material.opacity=.45;grid.position.y=-2.5;scene.add(grid);
const wards=new Map(),actors=createActors(scene);
let boss;
function ward(n,old=false){
 const id=n+':'+old;if(wards.has(id))return wards.get(id);
 const f=(old?w016.hospital:h.floors).find(f=>f.floor_number===n);
 const w=createWard(f,h,old);scene.add(w.g);w.g.visible=false;wards.set(id,w);
 for(const a of w.agents){
  const first=h.chapters.find(c=>c.floor===n&&c.keys.includes(a.key));
  a.encounter=a.cleared=Infinity;
  if(first){
   const k=first.keys.indexOf(a.key),d=k?first.transits[k-1].distance_m:0;
   a.encounter=first.start+d/first.speed+first.holds.filter(v=>v.at<d).reduce((sum,v)=>sum+v.len,0);
   if(a.e.event!=='红区预警'&&!h.triggers.some(z=>z.floor===n&&z.event===a.e.event))a.cleared=first.start+first.duration;
  }
 }
 return w;
}
let old=false,playing=false,view='follow',t=0,ch=chapters[2],scope='one',inspect=null,tab='chapters',showLabels=true,showPath=true,network=false;
let w,player=[0,0,0],hp=1,gates=[1,0],bossFrame,activeCam=cam,draws=0,dirty=true,last=0,focusKey='',width=0,height=0;
let listKey='',miniTransform;
const first=n=>chapters.find(c=>c.floor===n);
const fmtInfo=c=>names[c.floor]+'　/　'+c.name;
const isCut=()=>view==='section'||view==='front';
function resize(){
 width=stage.clientWidth;height=stage.clientHeight;if(!width||!height)return;
 renderer.setSize(width,height,false);cam.aspect=width/height;cam.updateProjectionMatrix();
 dirty=true;
 if(w&&['iso','top'].includes(view))frameView();
}
new ResizeObserver(resize).observe(stage);resize();
function camera(target,distance,yaw,pitch){
 controls.target.set(...target);
 cam.position.copy(controls.target).addScaledVector(V(Math.sin(yaw)*Math.cos(pitch),Math.sin(pitch),Math.cos(yaw)*Math.cos(pitch)),distance);
 cam.lookAt(controls.target);controls.update();
}
function whole(){
 const [[x1,x2],[z1,z2]]=w.bounds;
 return {at:[(x1+x2)/2,0,(z1+z2)/2],width:x2-x1,depth:z2-z1};
}
function frameView(){
 const top=view==='top';
 if(!ch.floor){
  const phase=ch.index-h.chapters.length;
  const at=phase<=2?[0,0,0]:phase===5?[27,0,8]:[0,4,15];
  camera(at,(phase<=2?115:phase===5?150:141)*Math.max(1,.93/cam.aspect),top?0:-.18,top?1.5707:1.12);
 }else{
  const q=whole(),a=top?0:-.21;
  const dx=q.width*Math.cos(a)-q.depth*Math.sin(a),dz=q.depth*Math.cos(a)-q.width*Math.sin(a);
  const dist=Math.max(dx/cam.aspect,dz)*(top?1.42:1.58);
  camera(q.at,dist,a,top?1.5707:1.01);
 }
}
function setView(next){
 view=next;dirty=true;
 if(next==='top'||next==='iso')frameView();
 if(next==='follow'){inspect=null;network=false}
 for(const b of $$('[data-view]'))b.classList.toggle('on',b.dataset.view===view);
}
function unlock(){
 if(isCut()){
  const aim=ortho.position.clone();aim.z=ch.floor?player[2]:0;aim.y=0;
  camera(aim.toArray(),Math.max(24,ortho.top*2.6),0,.34);
 }
 setView('free');
}
controls.addEventListener('start',unlock);
controls.addEventListener('change',()=>{dirty=true});
function look(frame,p){
 activeCam=cam;renderer.clippingPlanes=[];
 if(isCut()){
  activeCam=ortho;
  const section=view==='section',multi=ch.floor&&section;
  const anchor=inspect?[...inspect.center_m]:[player[0],player[2]];
  const x=multi?40:section?0:anchor[0],z=multi?80:anchor[1];
  const span=multi?274:section?72:ch.floor?34:35;
  const half=Math.max(multi?103:section?18:10,span*.5/cam.aspect);
  ortho.left=-half*cam.aspect;ortho.right=-ortho.left;ortho.top=half;ortho.bottom=-half;
  ortho.position.set(x,multi?155:Math.max(player[1],0)+3,z+340);
  ortho.lookAt(x,multi?1:Math.max(player[1],0)+2.35,z);ortho.updateProjectionMatrix();
  if(!multi)renderer.clippingPlanes=[new T.Plane(V(0,0,-1),anchor[1]+(ch.floor?3:5))];
 }else if(view==='follow'){
  if(!ch.floor){
   camera(frame.target,frame.distance*Math.max(1,1.2/cam.aspect),frame.yaw,frame.pitch);
  }else{
   const weight=ch.switch?clamp((switchDuration+1-t)/1.6,0,1):0,wide=ch===chapters[2];
   const target=[player[0]+weight,.24,player[2]+2*weight];
   const d=(wide?49:ch.speed>5?45:36+weight*6)*Math.max(1,1/cam.aspect);
   camera(target,d,wide?-.32:-.24-weight*.13,wide?1.05:.97+weight*.02);
  }
 }
 activeCam.updateMatrixWorld();
}
function goto(c,autoplay=false,at=0,mode='one',angle='follow'){
 ch=c;t=clamp(at,0,c.duration);network=false;playing=autoplay;scope=mode;inspect=null;old=false;tab='chapters';
 if(ch.floor)w=ward(ch.floor);
 setView(angle);sync(true);draw();
}
function seek(seconds){
 if(scope==='one'){t=clamp(seconds,0,ch.duration)}
 else{
  const abs=clamp(seconds,0,total);
  const c=chapters.find(c=>abs<c.start+c.duration)||chapters.at(-1);
  if(c!==ch){
   const change=c.floor!==ch.floor;ch=c;
   if(ch.floor)w=ward(ch.floor);
   if((change||!ch.floor)&&['iso','top'].includes(view))frameView();
   if(change&&view==='free')setView('follow');
   inspect=null;sync(true);
  }
  t=abs-ch.start;
 }
 dirty=true;
}
function play(flag){
 if(flag){
  if(old)compare();
  if(inspect){inspect=null;setView('follow')}
  if(t>=ch.duration-.001)seek(0);
 }
 playing=flag;sync();dirty=true;
}
function compare(){
 if(!ch.floor){location.href='../../world-hologram/versions/W016/index.html';return}
 playing=false;old=!old;w=ward(ch.floor,old);
 if(inspect)inspect=w.rooms.find(r=>r.key===inspect.key)||null;
 sync(true);draw();
}
function chooseRoom(key){
 const r=w.rooms.find(r=>r.key===key);if(!r)return;
 inspect=r;playing=false;tab='rooms';setView('free');
 camera([r.center_m[0],.35,r.center_m[1]],Math.max(24,Math.max(...r.size_m)*1.55)*Math.max(1,1/cam.aspect),-.22,1.11);
 sync(true);draw();
}
function text(id,value){if($(id).textContent!==value)$(id).textContent=value}
function list(force){
 const k=tab+'-'+ch.floor+'-'+old;
 if(k!==listKey){
  listKey=k;const list=$('list');list.replaceChildren();list.scrollTop=0;
  const title=value=>{let el=document.createElement('h4');el.textContent=value;list.append(el)};
  function entry(num,name,right,key,click){
   const btn=document.createElement('button');btn.innerHTML='<i>'+num+'</i><span></span><small>'+right+'</small>';
   btn.children[1].textContent=name;btn.onclick=click;
   if(tab==='rooms')btn.dataset.key=key;else btn.dataset.index=key;
   list.append(btn);
  }
  if(tab==='rooms'){
   for(const r of w.rooms)entry(two(r.floor_order||0),r.room_name_zh,r.added?'新增':r.connection_ports.length+' 口',r.key,()=>chooseRoom(r.key));
  }else{
   const stages=chapters.filter(c=>c.floor===ch.floor),side=h.branches.filter(c=>c.floor===ch.floor);
   stages.forEach((c,i)=>entry(two(i+1),c.name,fmt(c.duration),c.index,()=>goto(c)));
   if(side.length)title('支线回放　/　不计入全程');
   side.forEach((c,i)=>entry('S'+(i+1),c.name,fmt(c.duration),c.index,()=>goto(c)));
  }
  text('count',list.querySelectorAll('button').length+(tab==='rooms'?' 区':' 段'));
 }
 for(const b of $$('#list button'))b.classList.toggle('on',tab==='rooms'?b.dataset.key===inspect?.key:+b.dataset.index===ch.index);
 if(force)$('list').querySelector('.on')?.scrollIntoView({block:'nearest'});
}
function sync(force=false){
 for(const b of $$('[data-floor]'))b.classList.toggle('on',+b.dataset.floor===ch.floor);
 $('rooms').disabled=!ch.floor;
 $('network').hidden=!ch.floor||old;
 $('network').classList.toggle('on',network);
 $('path').hidden=!ch.floor||old;
 $('path').classList.toggle('on',showPath&&!network);
 for(const id of ['chapters','rooms','compare'])$(id).classList.toggle('on',id===tab||id==='compare'&&old);
 $('compare').innerHTML=icon('compare')+(old?'返回提案':ch.floor?'原版对照':'W016 存档');
 $('compare').title=ch.floor?'同机位查看 W016 原版':'打开 W016 世界存档的独立试战';
 $('mapbox').hidden=hideMap();$('legend').hidden=!ch.floor;
 $('gates').hidden=ch.floor!==3||old;
 $('bossbar').hidden=!!ch.floor;$('scope').disabled=!!ch.branch;
 $('time').disabled=old;$('play').innerHTML=icon(playing?'pause':'play');
 text('scope',scope==='all'?'全程':'单段');
 text('edition',old?'W016 原版':'H001 提案');
 const info=inspect||ch;
 text('kicker',names[ch.floor]+'　／　'+(inspect?inspect.key:old?'原布局':ch.branch?'支线':ch.floor?'主线':'BOSS'));
 text('title',inspect?inspect.room_name_zh:old?'改造前的病区':ch.name);
 text('detail',inspect?inspect.size_m.join(' × ')+' m　·　'+inspect.connection_ports.length+' 个通口　·　'+inspect.hospital_mobs.length+' 个敌人声明　·　'+inspect.rewards.length+' 处补给或奖励。'+(inspect.added?'新设联络空间，原图为封闭区。':'') :old?'灰色封条显示原墙。保持当前镜头切回 H001，可查看蓝绿新门、转运带与陈设调整。':ch.detail);
 $('links').replaceChildren();
 if(inspect){
  for(const p of inspect.connection_ports){
   const r=w.rooms.find(r=>r.key===p.target);if(!r)continue;
   const b=document.createElement('button'),closed=p.gate&&gates[p.gate==='A'?0:1]<.99;
   b.textContent=(p.gate?p.gate+(closed?' 闭 · ':' 开 · '):'')+r.room_name_zh+'　'+p.door_width_m+' m';
   b.disabled=!!closed;b.title='净高 '+p.door_clear_height_m+' m · '+(p.added?'新增':'原门');b.onclick=()=>chooseRoom(r.key);$('links').append(b);
  }
 }else if(ch.index===h.chapters.length-1||ch===chapters.at(-1)){
  $('links').innerHTML='<a href="../../world-hologram/index.html#OUT-02">后院　→　空中末班车 ↗</a>';
 }
 $('ticks').innerHTML=scope==='all'?chapters.slice(1).map(c=>'<i style="left:'+100*c.start/total+'%"></i>').join(''):'';
 list(force);
 dirty=true;
}


function renderMap(p){
 const canvas=$('map'),ctx=canvas.getContext('2d'),q=whole(),k=Math.min(472/q.width,247/q.depth);
 ctx.setTransform(1,0,0,1,0,0);ctx.clearRect(0,0,500,274);
 ctx.translate(250,137);ctx.scale(k,k);ctx.translate(-q.at[0],-q.at[2]);miniTransform=ctx.getTransform().inverse();
 for(const r of w.rooms){
  const [x,z]=r.center_m,[dx,dz]=r.size_m;
  ctx.fillStyle=inspect===r?'#b39d68':r.added?'#167366':'#385364';
  ctx.fillRect(x-dx/2+.44,z-dz/2+.44,dx-.88,dz-.88);
 }
 for(const d of h.doors.filter(d=>d.floor===ch.floor)){
  if(old&&d.added)continue;
  ctx.fillStyle=d.gate&&gates[d.gate==='A'?0:1]<.99?'#ff7056':d.added?'#6afad2':'#849eaa';
  const [x,z]=d.at;ctx.fillRect(x-1,z-1,2,2);
 }
 if(!old&&showPath&&!inspect&&!network){
  ctx.lineWidth=3/k;ctx.strokeStyle='#7cfccf';ctx.beginPath();ch.path.forEach(v=>ctx.lineTo(...v));ctx.stroke();
 }
 for(const [k,c] of [['entry','#89ffbb'],[ch.floor===1?'extraction':'exit_stair','#ffd26d']]){
  const [x,z]=w.rooms.find(r=>r.key===k).center_m;ctx.fillStyle=c;ctx.fillRect(x-4,z-4,8,8);
 }
 if(!old&&!inspect){ctx.beginPath();ctx.arc(...p.pos,9/k,0,2*Math.PI);ctx.fillStyle='#f7ffff';ctx.fill();ctx.strokeStyle='#079e86';ctx.lineWidth=4/k;ctx.stroke()}
 const d=controls.target.distanceTo(cam.position)*.36;ctx.strokeStyle='#dfeeffa1';ctx.lineWidth=2/k;ctx.strokeRect(controls.target.x-d*cam.aspect,controls.target.z-d,2*d*cam.aspect,2*d);
 text('miniName',names[ch.floor]);text('grid',Math.round(controls.target.x)+' / '+Math.round(controls.target.z)+' m');
}
const landmarks=['entry','exit_stair','extraction','room_20_b4','room_04','room_01','room_02','corner_hall','branch_a','branch_c','branch_e','theatre','branch_b','cross','west','east','e','m1','top'];
function tags(p){
 $('labels').hidden=!showLabels;if(!showLabels)return;
 const labels=[],multi=ch.floor&&view==='section';
 if(multi){
  for(const n of [3,2,1]){
   const y=sectionY(n),floor=ward(n,old);
   labels.push({x:n===3?-56:-27,y:y+5,z:n===3?97:58,name:names[n]+'　'+(n-1)*12+' m',c:n===ch.floor?'mint':''});
   for(const [key,name] of [['entry',n===3?'滑坡落点':'楼梯入口'],[n===1?'extraction':'exit_stair',n===1?'后院撤离':'下行至 '+(n-1)+'F']]){
    const r=floor.rooms.find(r=>r.key===key);
    labels.push({x:r.center_m[0],y:y+4,z:r.center_m[1],name,c:key==='entry'?'mint':'gold'});
   }
  }
 }else if(ch.floor){
  const far=cam.position.distanceTo(controls.target)>115;
  for(const q of w.tags){
   const priority=['entry','exit_stair','extraction','room_20_b4'].includes(q.key)?10:q.c?8:landmarks.includes(q.key)?6:ch.keys.includes(q.key)?3:1;
   if(far&&priority<6||isCut()&&Math.abs(q.z-(inspect?.center_m[1]??player[2]))>12)continue;
   let name=q.name;
   if(q.key==='entry')name='入  ·  '+(ch.floor===2?'西梯 →':'← 东梯');
   if(q.key==='exit_stair')name=ch.floor===3?'← 2F 住院':'1F 急诊 →';
   if(q.key==='extraction')name='← 后院出口';
   if(q.key==='room_20_b4'&&!old)name='17  /  护士站';
   labels.push({...q,priority,name,y:q.key==='room_20_b4'?5.9:3.45,z:q.key==='room_20_b4'?83.5:q.z});
  }
  if(!old&&!far&&!isCut())for(const d of w.doors.filter(d=>d.d.gate)){
   const gate=d.d.gate;
   labels.push({x:d.d.at[0],y:3.6,z:d.d.at[1],priority:12,c:p.warning?'gold':gates[gate==='A'?0:1]>.99?'mint':'gray',name:gate+(gate==='A'?' 东闸':' 南闸')});
  }
 }else if(ch.index<h.chapters.length+3){
  labels.push({x:0,y:3,z:36,name:'南口  ·  入场',c:'mint'},{x:0,y:3,z:-34,name:'破板点  /  55%',c:'gold'});
 }else if(ch===chapters.at(-1))labels.push({x:0,y:3,z:-36,name:'北口  ·  离场',c:'mint'});
 const rejected=[{x:0,y:0,r:$('views').offsetWidth+28,b:69},{x:width-86,y:0,r:width,b:113},{x:width-75,y:height-245,r:width,b:height}];
 if(!$('mapbox').hidden)rejected.push({x:0,y:height-$('mapbox').offsetHeight-68,r:$('mapbox').offsetWidth+33,b:height});
 if(!inspect&&!old&&!multi&&view!=='top'&&view!=='iso'){
  const a=V(...player).project(activeCam),x=(a.x+1)*width/2,y=(1-a.y)*height/2;
  rejected.push({x:x-27,r:x+27,y:y-70,b:y+22});
 }
 const parent=$('labels');let count=0;
 for(const q of labels.sort((a,b)=>b.priority-a.priority)){
  const point=V(q.x,q.y,q.z).project(activeCam);if(Math.abs(point.z)>1)continue;
  const x=(point.x+1)*width/2,y=(1-point.y)*height/2-9;
  const size=12+Array.from(q.name).reduce((n,v)=>n+(v.charCodeAt(0)>255?6.6:3.6),0);
  if(x<size+5||x>width-size-5||y<35||y>height-37||rejected.some(a=>x-size<a.r&&x+size>a.x&&y+6>a.y&&y-32<a.b))continue;
  rejected.push({x:x-size-4,r:x+size+4,y:y-32,b:y+8});
  let btn=parent.children[count++];
  if(!btn){btn=document.createElement('button');btn.className='tag';parent.append(btn);btn.onclick=()=>{if(btn.dataset.key)chooseRoom(btn.dataset.key)}}
  btn.hidden=false;btn.dataset.key=q.key||'';btn.dataset.c=q.c||'';btn.textContent=q.name;
  btn.style.left=Math.round(x)+'px';btn.style.top=Math.round(y)+'px';
  if(count>=16)break;
 }
 for(let i=count;i<parent.children.length;i++)parent.children[i].hidden=true;
}
function hideMap(){return !ch.floor||isCut()||view==='iso'||view==='top'||cam.position.distanceTo(controls.target)>whole().width*.87}
function readout(p,hit){
 let cue='',notice='',warning=false;
 $('mapbox').hidden=hideMap();$('ruler').hidden=isCut();
 if(!ch.floor){
  hp=bossFrame.hp;cue=bossFrame.cue;
  text('detail',bossFrame.detail||ch.detail);
  text('percent',Math.round(hp*100)+'%');document.querySelector('.hp div').style.width=hp*100+'%';
  text('stats','独立试战　/　南门进入 · 地下十字廊北口离开');
 }else{
  const r=w.rooms.find(r=>r.key===p.key),[a,b]=gates;
  const on=id=>gates[id]>.99;const phase=id=>on(id)?'开':gates[id]<.01?'闭':id?'升':'降';
  for(const [i,id] of ['gateA','gateB'].entries()){
   text(id,(i?'B 南':'A 东')+' · '+phase(i));$(id).classList.toggle('on',on(i));
  }
  const level=h.audit.graphs.find(g=>g.state===(old?'W016':a>.99&&b>.99?'AB':b>.99?'B':'A')).levels.find(s=>s.floor===ch.floor);
  text('stats',level.rooms+' 区　·　'+level.doors+' 条通路　·　'+level.cycles+' 个独立环');
  cue=r.room_name_zh+'　·　'+(hit?'交战':'前进');
  if(p.d>=ch.length_m-.01)cue=ch.index===8?'后院已抵达 · 主线撤离':r.room_name_zh+'　·　抵达';
  if(p.d<4&&ch===first(ch.floor))cue=['','东梯下行　·　向西折入后院','西梯抵达　·　向东看病床区','滑坡落点　·　入口向西'][ch.floor];
  if(network)notice='连通路网　·　蓝绿为新增，灰蓝为原有';
  if(ch===chapters[1]&&p.key==='branch_a')notice='值班员　“那些护士，她们不从地面来。”';
  if(ch===chapters[1]&&p.key==='room_20_b4')notice='灯牌上的号码和手腕上的一样。';
  if(ch===chapters[2]&&p.d>ch.length_m-6)notice='又是 17 号。刚才走过的观察室就在东边。';
  if(p.d>=ch.length_m-.01&&r.key==='exit_stair')notice=ch.floor===3?'西梯下行　→　2F 住院':'东梯下行　→　1F 急诊';
  if(p.d>=ch.length_m-.01&&r.key==='extraction')notice='后院已撤离　·　接下来单独放映巨蛇试战';
  if(ch===chapters[2]&&t<2)cue='东闸放行　·　绕观察室回到 17 号';
  if(ch.switch){
   cue=t<2.55?'17 号再次亮起　·　南闸即将开启':t<3.65?'南闸抬升　·　东闸保持通行':t<4.25?'两闸同时放行　·　准备换向':t<5.4?'东闸落下　·　北口始终畅通':t<7.3?'南闸放行　·　沿灯带进入转运带':cue;
   if(t<switchDuration){notice=cue;warning=p.warning}
  }
  const hold=p.hold?.id;
  if(hold==='flash')notice=cue=p.age<1.95?'护士回望　·　手电对准北门':'感应门抬起　·　后排病人正在苏醒';
  if(hold==='beam')notice=cue=p.age<1?'照稳红圈　'+Math.floor(p.age*100)+'%':'保持休眠　·　从圈内穿过';
  if(hold==='hook')notice=cue=p.age<2.3?'吞噬者出钩　·　优先射击拖拽目标':'钩线已断　·　转火吞噬者';
  if(hold==='seal')notice=cue='手术室封锁　·　清场取药后再开门';
  if(inspect){cue='中心 ('+inspect.center_m.join(', ')+') m　·　'+inspect.obstacles.length+' 个家具碰撞段';notice='点门名查看相邻房间，按 F 回到玩家'}
  if(old){notice='W016 原版　/　灰色标记为改造前封墙';if(!inspect)cue='71 个原始区域　·　16 个独立环'}
  if(view==='section')notice='分层剖面　·　层距 12 m，展示间距已拉开';
  if(view==='front')notice='南侧正视　·　剖开前景墙体';
  if(!$('mapbox').hidden)renderMap(p);
 }
 if(t>=ch.duration-.001&&ch===chapters.at(-1))notice='试战结束　·　北口撤离';
 text('cue',cue);$('signal').style.color=warning?'var(--amber)':'var(--mint)';
 $('notice').hidden=!notice;text('notice',notice);
 const yaw=isCut()?0:controls.getAzimuthalAngle();
 $('needle').style.transform='rotate('+(yaw*180/Math.PI)+'deg)';
 $('north').style.transform='translate('+25*Math.sin(yaw)+'px,'+(-25*Math.cos(yaw))+'px)';
 const unit=height/(.82843*cam.position.distanceTo(controls.target)),m=[1,2,5,10,20,50,100].find(v=>v*unit>=38)||100;
 text('ruler',m+' m');$('ruler').style.width=Math.round(unit*m)+'px';
 const elapsed=scope==='one'?t:ch.start+t,lim=scope==='one'?ch.duration:total;
 text('now',fmtInfo(ch));text('clock',fmt(elapsed)+' / '+fmt(lim));
 $('time').value=Math.round(10000*elapsed/lim);$('time').style.setProperty('--t',(100*elapsed/lim)+'%');
}
// An exploded oblique section keeps the three independent scene-load origins legible.
function sectionY(n){return [0,-69,-14,52][n]}
function draw(){
 dirty=false;
 for(const w of wards.values())w.g.visible=false;
 if(boss)boss.group.visible=false;
 grid.visible=!!ch.floor&&!isCut();
 let p,hit;
 if(ch.floor){
  hp=1;p=pose(ch,t);gates=p.gates;player=[p.pos[0],0,p.pos[1]];
  const multi=view==='section';
  if(multi)for(const n of [3,2,1]){
   const floor=ward(n,old);floor.g.visible=true;floor.g.position.y=sectionY(n);
   floor.paths.forEach(q=>q.mesh.visible=false);floor.net.forEach(q=>q.mesh.visible=false);
  }
  w.g.visible=true;if(!multi)w.g.position.y=0;
  hit=actors.update(w,ch,t,p,showPath,inspect,network);actors.g.position.y=w.g.position.y;
 }else{
  actors.g.visible=false;
  if(!boss){boss=createBoss(plan);scene.add(boss.group)}
  boss.group.visible=true;bossFrame=boss.update(ch.start-bossStart+t);player=bossFrame.player;gates=[1,0];
 }
 look(bossFrame,p);renderer.render(scene,activeCam);draws=renderer.info.render.calls;
 readout(p,hit);tags(p);
}
for(const b of $$('[data-floor]'))b.onclick=()=>goto(first(+b.dataset.floor),false,0,'one',+b.dataset.floor?'iso':'follow');
for(const b of $$('[data-view]'))b.onclick=()=>{setView(b.dataset.view);sync()};
$('compare').onclick=compare;
$('help').onclick=()=>{play(false);$('info').showModal()};$('close').onclick=()=>$('info').close();
$('switch').onclick=()=>goto(turn,true);
$('gateA').onclick=()=>goto(chapters[2]);
$('gateB').onclick=()=>goto(turn,false,switchDuration-.1);
$('all').onclick=()=>goto(chapters[0],true,0,'all');
$('play').onclick=()=>play(!playing);
$('restart').onclick=()=>goto(ch,true);
$('scope').onclick=()=>{scope=scope==='all'?'one':'all';sync()};
for(const [id,step] of [['prev',-1],['next',1]])$(id).onclick=()=>{
 const series=ch.branch?h.branches:chapters;goto(series[(series.indexOf(ch)+step+series.length)%series.length]);
};
for(const id of ['rooms','chapters'])$(id).onclick=()=>{tab=id;if(id==='chapters'&&inspect){inspect=null;setView('follow')}sync(true)};
$('time').oninput=()=>{playing=false;if(inspect){inspect=null;setView('follow')}seek(+$('time').value/10000*(scope==='all'?total:ch.duration));sync();draw()};
for(const [id,step] of [['zoomIn',.77],['zoomOut',1.3]])$(id).onclick=()=>{
 unlock();const dv=cam.position.clone().sub(controls.target);dv.setLength(clamp(dv.length()*step,7,620));
 cam.position.copy(controls.target).add(dv);controls.update();dirty=true;
};
$('label').onclick=()=>{showLabels=!showLabels;$('label').classList.toggle('on',showLabels);dirty=true};
$('network').onclick=()=>{
 network=!network;
 if(network){play(false);setView('top')}
 sync();
};
$('path').onclick=()=>{showPath=network||!showPath;network=false;sync()};
$('map').onclick=e=>{
 const r=$('map').getBoundingClientRect(),v=new DOMPoint((e.clientX-r.x)*500/r.width,(e.clientY-r.y)*274/r.height).matrixTransform(miniTransform);
 unlock();camera([v.x,0,v.y],54,-.18,1.13);
};
let down;
renderer.domElement.addEventListener('pointerdown',e=>{down=[e.clientX,e.clientY]});
renderer.domElement.addEventListener('pointerup',e=>{
 if(!ch.floor||e.button!==0||!down||Math.hypot(e.clientX-down[0],e.clientY-down[1])>4||isCut())return;
 const ray=new T.Raycaster(),r=stage.getBoundingClientRect();ray.setFromCamera(new T.Vector2(2*(e.clientX-r.x)/width-1,1-2*(e.clientY-r.y)/height),activeCam);
 const tile=ray.intersectObjects(w.tiles,false)[0];if(tile)chooseRoom(tile.object.userData.key);
});
window.addEventListener('keydown',e=>{
 if($('info').open||e.target.tagName==='SELECT'||e.ctrlKey||e.altKey)return;
 if(e.code==='Space'){e.preventDefault();play(!playing)}
 if(e.key.toLowerCase()==='f'){setView('follow');sync()}
 if(e.key==='ArrowLeft'||e.key==='ArrowRight'){
  e.preventDefault();if(old)return;play(false);seek((scope==='one'?0:ch.start)+t+(e.key==='ArrowLeft'?-3:3));
 }
});
function tick(now){
 const dt=Math.min(.25,Math.max(0,(now-last)/1000));last=now;
 if(playing){
  const target=(scope==='one'?0:ch.start)+t+dt*Number($('speed').value);
  seek(target);
  if(target>=(scope==='one'?ch.duration:total))play(false);
 }
 if(playing||dirty)draw();
 requestAnimationFrame(tick);
}
const query=new URLSearchParams(location.search),start=query.get('start');
goto(start==='boss'?first(0):start==='entry'?first(3):start==='switch'?turn:chapters[2]);
$('loading').hidden=true;
window.ward17={ready:true,chapters,branches:h.branches,
 status:()=>({index:ch.index,floor:ch.floor,playing,time:t,duration:ch.duration,old,view,player,gates,hp,scope,draws}),
 audit:()=>({hospital:h.audit,boss:boss?.audit()})};
requestAnimationFrame(tick);

