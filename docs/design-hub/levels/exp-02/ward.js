import * as T from 'three';
import {furnish,pawn} from './props.js';

const V=(...v)=>new T.Vector3(...v), cube=new T.BoxGeometry(), flat=new T.PlaneGeometry(1,1);
const mint=0x57f6c6, amber=0xffbf59, red=0xff504b, sleep=0x7fa4cf;
const unlit=(color,opts)=>new T.MeshBasicMaterial({color,...opts});
const solid=(color)=>new T.MeshStandardMaterial({color,roughness:.78});
const clamp=x=>Math.max(0,Math.min(1,x));
const add=(g,geo,mat,x,y,z)=>{const m=new T.Mesh(geo,mat);g.add(m);m.position.set(x,y,z);return m};
function plane(g,mat,x,y,z,w,d){
 const obj=add(g,flat,mat,x,y,z);obj.scale.set(w,d,1);obj.rotation.x=-Math.PI/2;return obj;
}
function paint(w,h,draw){
 const canvas=document.createElement('canvas');canvas.width=w;canvas.height=h;
 const ctx=canvas.getContext('2d');draw(ctx,w,h);
 const tex=new T.CanvasTexture(canvas);tex.colorSpace=T.SRGBColorSpace;tex.anisotropy=4;return tex;
}
const halo=paint(128,128,c=>{
 const grad=c.createRadialGradient(64,64,0,64,64,64);
 for(const [n,a] of [[0,1],[.23,.58],[.6,.15],[1,0]])grad.addColorStop(n,'rgba(255,255,255,'+a+')');
 c.fillStyle=grad;c.fillRect(0,0,128,128)
});
function lightpool(g,x,y,z,col,size,opacity=.58){
 return plane(g,unlit(col,{map:halo,transparent:true,opacity,blending:T.AdditiveBlending,depthWrite:false}),x,y,z,size,size);
}
function batch(g){
 const list=[];
 return {
  put(x,y,z,w,h,d,col,angle=0){if(w>0&&d>0&&h>0)list.push([new T.Matrix4().makeRotationY(angle).scale(V(w,h,d)).setPosition(x,y,z),new T.Color(col)])},
  end(mat=solid(0xffffff)){
   if(!list.length)return;
   const b=new T.InstancedMesh(cube,mat,list.length);
   list.forEach(([mx,c],i)=>{b.setMatrixAt(i,mx);b.setColorAt(i,c)});g.add(b);return b;
  }
 };
}
function floorMat(room,n,old){
 const [w,d]=room.size_m, res=Math.min(22,Math.floor(1000/Math.max(w,d)));
 const passage=Math.min(w,d)<=10, highlight=room.added, key=room.key;
 const tex=paint(w*res,d*res,c=>{
  c.scale(res,res);
  c.fillStyle=highlight?'#15585a':key==='room_20_b4'?'#385c64':key==='room_04'?'#56414b':passage?'#344a5a':n===2?'#43535a':'#415967';
  c.fillRect(0,0,w,d);
  // Individual ceramic tiles, expansion joints and the dark contact band at the wall.
  for(let i=0;i<w;i++)for(let j=0;j<d;j++){
   c.fillStyle='rgba(211,240,246,'+((i*7+j*13+i*j*3)%17/420)+')';c.fillRect(i,j,.957,.957);
   if(i%5===0 || j%5===0){c.fillStyle='#10283550';if(i%5===0)c.fillRect(i,j,.052,1);if(j%5===0)c.fillRect(i,j,1,.052)}
  }
  for(let k=0;k<10;k++){c.strokeStyle='#01142110';c.lineWidth=.15;c.strokeRect(.075+k*.14,.075+k*.14,w-.15-k*.28,d-.15-k*.28)}
  c.strokeStyle=highlight?'#53ffcfbb':'#afcfce59';c.lineWidth=.085;c.strokeRect(.64,.64,w-1.28,d-1.28);
  c.fillStyle=highlight?'#9affda9c':'#d3eeee4f';
  if(highlight){
   c.save();c.translate(w*.5,d*.5);
   if(w<d)c.rotate(-Math.PI/2);
   const label=({dispense:'RX   /   03',sterile:'17   /   TRANSFER',visits:'02   /   VISIT',issue:'RX   /   02',wash:'01   /   WASH',chill:'01   /   COLD'})[key];
   c.textAlign='center';c.font='bold 1.2px monospace';c.fillStyle='#adffedb3';c.fillText(label,0,passage?-.52:4.6);
   for(const side of [-1,1])for(let a=-2;a<=2;a++){
    c.save();c.translate(Math.max(w,d)/2-2+a*.4,side*(Math.min(w,d)/2-1.32));c.rotate(.46);c.fillStyle='#ffc677bc';c.fillRect(0,-.42,.17,.84);c.restore();
   }
   c.restore();
  }
  if(!passage){
   c.font='bold 1.18px monospace';c.textAlign='left';c.fillText(key==='room_20_b4'?'17  +':(n+'F / '+String(room.floor_order).padStart(2,'0')),1.3,2.35);
   c.fillRect(1.3,2.68,3.6,.085);
   if(key==='room_20_b4'||key==='room_01'||highlight){
    c.save();c.translate(w*.5,d*.5);c.globalAlpha=.52;
    c.fillRect(-.84,-2.6,1.68,5.2);c.fillRect(-2.6,-.84,5.2,1.68);
    c.beginPath();c.arc(0,0,3.65,0,Math.PI*2);c.lineWidth=.14;c.strokeStyle='#bfffe6aa';c.stroke();c.restore();
   }
  }else{
   c.save();if(w<d){c.translate(w,0);c.rotate(Math.PI/2)}
   c.fillStyle=highlight?'#89ffdd77':'#c3d1ab75';
   for(let x=1;x<Math.max(w,d)-1;x+=1.75)c.fillRect(x,Math.min(w,d)*.5-.05,.9,.1);c.restore();
  }
  for(const q of room.obstacles){
   c.save();c.translate(w/2+q.pos[0],d/2+q.pos[1]);c.rotate(-q.yaw*Math.PI/180);
   c.fillStyle='#00162922';for(let i=1;i<=5;i++){const e=i*.14;c.fillRect(-q.w/2-e,-q.d/2-e,q.w+e*1.74,q.d+e*2.26)}
   if(q.moved&&!old){c.strokeStyle='#58ffcb';c.lineWidth=.1;c.strokeRect(-q.w/2-.12,-q.d/2-.12,q.w+.24,q.d+.24)}
   c.restore();
  }
 });
 return new T.MeshLambertMaterial({map:tex});
}
function wallSegments(r,body,led){
 const [x,z]=r.center_m,[w,d]=r.size_m;
 for(const [dx,dz] of [[-1,0],[1,0],[0,-1],[0,1]]){
  const side=dx!==0, len=side?d:w, axis=side?1:0;
  const gaps=r.connection_ports.filter(p=>p.outward[0]===dx&&p.outward[1]===dz)
      .map(p=>[p.position_m[axis]-p.door_width_m/2,p.position_m[axis]+p.door_width_m/2]).sort((a,b)=>a[0]-b[0]);
  let start=-len/2;
  for(const [end,resume] of [...gaps,[len/2,len/2]]){
   const length=end-start,mid=(end+start)/2;start=resume;if(length<.001)continue;
   const slab=(y,h,t,col,offset=0,l=length,a=0,b=body)=>{
    b.put(x+dx*(w/2-offset)+(side?0:mid+a),y,z+dz*(d/2-offset)+(side?mid+a:0),side?t:l,h,side?l:t,col);
   };
   slab(1.42,2.84,.29,0x536f80);slab(.66,1.28,.055,0x286069,.17);
   slab(.14,.28,.08,0x182e40,.19);slab(2.05,1.52,.044,0x9db2b6,.158);
   slab(1.28,.11,.08,0xd7cfa8,.2);slab(2.92,.2,.38,r.added?0x398d89:0x243e50);
   slab(3.05,.06,.14,r.added?mint:0x89afbf,.099,length,0,led);
   const count=Math.ceil(length/5);
   for(let i=0;i<count;i++){
    const k=(i+.5)*length/count-length/2;
    if(length>2.75&&i%2===0){
     slab(2.51,.22,.12,0x1c3c4b,.22,1.53,k);
     slab(2.5,.096,.12,r.added?mint:0xc0ebe7,.27,1.29,k,led);
    }
    if(i>0)slab(1.48,2.94,.19,0x405869,.18,.17,i*length/count-length/2);
   }
  }
 }
}
function portal(g,d,body,led,original){
 const [x,z]=d.at,side=!!d.outward[0],w=d.width,h=d.height;
 const eventDoor=d.event;
 const col=original?0x8b99a4:d.added?mint:d.mode==='flashlight'?amber:0xc2d7db;
 const span=(a,y,len,height,deep,c,b=body)=>b.put(x+(side?0:a),y,z+(side?a:0),side?deep:len,height,side?len:deep,c);
 if(original){
  span(0,3.12,w,.12,.74,0xacb7c2,led);
  for(let a=-w/2+.16;a<w/2;a+=.45)span(a,3.2,.17,.09,.74,0x657284,led);
  return;
 }
 if(d.kind==='open_passage'&&!d.added)return;
 for(const k of [-1,1]){
  span((w/2+.15)*k,h/2,.3,h,.56,0x203444);
  span((w/2+.15)*k,h*.57,.17,h*.64,.59,col,led);
  span((w/2+.15)*k,h+.08,.32,.16,.57,col,led);
 }
 span(0,.028,w,.048,.48,d.added?0x0c8d78:0x9ba08a);
 for(let a=-w/2+.15;a<w/2;a+=.42)span(a,.056,.17,.026,.48,col,led);
 if(d.added)lightpool(g,x,.086,z,col,5,.36);
 if(d.kind==='open_passage'&&!eventDoor)return;
 span(0,(3.05+h)/2,w+.6,3.05-h,.48,0x273e4d);
 if(!d.gate&&d.mode!=='flashlight'&&!eventDoor){span(0,3.09,w,.08,.2,0x89b3bf,led);return}
 const shutter=new T.Group();g.add(shutter);shutter.position.set(x,0,z);if(side)shutter.rotation.y=-Math.PI/2;
 const lam=unlit(col),bar=add(shutter,cube,lam,0,3.12,0);bar.scale.set(w,.16,.46);
 const leaf=new T.Group();shutter.add(leaf);
 const leafBatch=batch(leaf);
 leafBatch.put(0,h/2,0,w,h,.24,0x19374a);
 for(let i=0;i<12;i++)leafBatch.put(0,.1+i*.2,0,w,.13,.26,0x4c6775);
 leafBatch.end();
 const strip=add(leaf,cube,lam,0,.22,0);strip.scale.set(w,.14,.3);
 const pool=lightpool(g,x,.1,z,col,8);
 return {d,eventDoor,update(open,warning,t){
  leaf.scale.y=Math.max(.001,1-open);leaf.position.y=h*open;leaf.visible=open<.999;
  lam.color.setHex(warning?amber:open>.98?mint:red);pool.material.color.copy(lam.color);
  pool.material.opacity=warning?.55+.28*Math.sin(8*t):.47;
 }};
}
function beacon(g){
 const frame=batch(g),lights=batch(g);
 // Suspended double-sided number board. Nothing on the floor obstructs the central return route.
 frame.put(40,4.32,83.5,6.1,2.36,.56,0x112f3b);
 for(const i of [-1,1]){
  frame.put(40+i*2.52,5.9,83.5,.1,1.3,.11,0x58717e);
  lights.put(40,4.32+i*1.1,83.5,6.12,.09,.6,0xffffff);
  lights.put(38.33,4.32,83.5+i*.31,.42,1.42,.07,0xffffff);
  lights.put(38.33,4.32,83.5+i*.31,1.42,.42,.07,0xffffff);
 }
 frame.end();const lamp=unlit(mint);lights.end(lamp);
 const digits=paint(256,128,c=>{c.fillStyle='white';c.font='bold 127px monospace';c.textAlign='center';c.fillText('17',128,107)});
 const mat=unlit(0xeaffee,{map:digits,transparent:true});
 for(const s of [-1,1]){const panel=add(g,flat,mat,41,4.32,83.5+s*.3);panel.scale.set(3.75,1.88,1);if(s<0)panel.rotation.y=Math.PI}
 const glow=lightpool(g,40,.05,86,mint,16,.34),lamp3d=new T.PointLight(mint,42,13);g.add(lamp3d);
 return (a,b,warn,t)=>{
  lamp.color.setHex(warn?amber:b>.97?0x63eaff:mint);
  glow.material.color.copy(lamp.color);lamp3d.color.copy(lamp.color);lamp3d.intensity=warn?62+40*Math.cos(t*8):47;
  lamp3d.position.set(44-9*b,4,87+8*b);
 };
}
function ring(g,c,w=.05,a=1){
 const geo=new T.RingGeometry(1-w,1,64);
 const o=add(g,geo,unlit(c,{transparent:true,opacity:a,side:T.DoubleSide,depthWrite:false}),0,.12,0);o.rotation.x=-Math.PI/2;return o;
}
function route(g,points){
 const b=batch(g),arr=[];
 let carry=1.45;
 for(let i=1;i<points.length;i++){
  let [x,z]=points[i-1],dx=points[i][0]-x,dz=points[i][1]-z,l=Math.hypot(dx,dz);
  if(!l)continue;
  const yaw=Math.atan2(dx,dz);
  b.put(x+dx/2,.117,z+dz/2,.124,.038,l+.04,0x84ffdf,yaw);
  while(carry<l){
   const px=x+dx*carry/l,pz=z+dz*carry/l;
   for(const s of [-1,1])b.put(px+.24*s*dz/l,.14,pz-.24*s*dx/l,.2,.045,.79,0xb9ffdd,yaw-s*.87);
   carry+=4.8;
  }
  carry-=l;
 }
 return b.end(unlit(0xffffff,{transparent:true,opacity:.91}));
}
export const gatesAt=s=>[1-clamp((s-4.25)/1.15),clamp((s-2.55)/1.1)];
export const switchDuration=6.2;
// Two validated approaches meet at a real opening. No straight shortcuts through props.
function corridors(g,rooms){
 const meshes=new Map();
 for(const r of rooms)for(const port of r.connection_ports){
  if(!meshes.has(port.id))meshes.set(port.id,{batch:batch(g),port});
  const b=meshes.get(port.id).batch,pts=port.access;
  for(let i=1;i<pts.length;i++){
   const [x,z]=pts[i-1],[u,v]=pts[i],length=Math.hypot(x-u,z-v);
   b.put((x+u)*.5,.175,(z+v)*.5,port.added?.53:.32,.035,length+.12,port.added?mint:0x99bdcf,Math.atan2(u-x,v-z));
  }
  b.put(pts[0][0],.24,pts[0][1],1.13,.12,1.13,0xc2e2f2,Math.PI/4);
  if(port.added)b.put(port.at[0],.26,port.at[1],1.35,.13,1.35,mint,Math.PI/4);
 }
 for(const {batch:b,port} of meshes.values()){
  const m=b.end(unlit(0xffffff,{transparent:true,opacity:port.added?.96:.78}));
  m.visible=false;meshes.get(port.id).mesh=m;
 }
 return meshes;
}
export function createWard(f,hospital,old){
 const g=new T.Group(),n=f.floor_number,body=batch(g),led=batch(g),agents=[],rewards=[],doors=[],zones=[],paths=[],tiles=[];
 const rooms=f.rooms, tags=[];
 for(const r of rooms){
  const [x,z]=r.center_m,[w,d]=r.size_m;
  body.put(x,-.59,z,w-.04,1.13,d-.04,0x193447);
  body.put(x,-1.28,z,w-.35,.27,d-.35,0x0d2232);
  const surface=plane(g,floorMat(r,n,old),x,0,z,w,d);tiles.push(surface);surface.userData.key=r.key;
  wallSegments(r,body,led);
  const c=r.key==='entry'?'mint':['exit_stair','extraction'].includes(r.key)?'gold':r.added?'mint':r.rewards.length?'blue':'';
  tags.push({key:r.key,x,z,y:3.28,c,name:r.room_name_zh});
  for(const q of r.rewards){
   const [u,v]=[x+q.point[0],z+q.point[1]],battery=q.item==='item_battery_s';
   const symbol=new T.Group();g.add(symbol);symbol.position.set(u,3.22,v);
   const badge=batch(symbol);
   badge.put(0,0,0,1.5,1.5,.21,0x236394);badge.put(0,0,0,.24,1.04,.24,0xffffff);
   if(battery){for(const k of [-1,1])badge.put(k*.31,0,0,.13,1,.24,0xb8fcff)}
   else badge.put(0,0,0,1.04,.24,.24,0xffffff);
   badge.end(unlit(0xffffff));rewards.push({symbol,pool:lightpool(g,u,.06,v,0x459cff,6),key:r.key});
  }
  for(const e of r.hospital_mobs){
   const actor=pawn(e.kind),x0=x+e.point[0],z0=z+e.point[1];
   actor.position.set(x0,0,z0);g.add(actor);
   const radar=ring(g,sleep,.04,.54);radar.position.set(x0,.15,z0);
   agents.push({actor,radar,e,x:x0,z:z0,key:r.key,rank:r.hospital_mobs.indexOf(e),obstacles:r.obstacles,center:r.center_m});
  }
  if(c==='gold'||r.key==='entry'){
   const ink=c==='gold'?amber:mint;
   for(const s of [-1,1])led.put(x+s*2,.06,z,.12,.07,5,ink);
   for(let i=-2;i<=2;i++)body.put(x,.045,z+i*.93,3.6,.08,.69,0x789599);
   lightpool(g,x,.13,z,ink,10,.47);
  }
 }
 for(const d of hospital.doors.filter(d=>d.floor===n)){
  const door=portal(g,d,body,led,old&&d.added);
  if(door)doors.push(door);
 }
 for(const z of hospital.triggers.filter(z=>z.floor===n)){
  const wave=ring(g,red,.032,.76);wave.position.set(z.at[0],.083,z.at[1]);wave.scale.setScalar(z.radius);
  zones.push({wave,z});
 }
 if(old)for(const r of hospital.floors.find(f=>f.floor_number===n).rooms.filter(r=>r.added)){
  const [x,z]=r.center_m,[w,d]=r.size_m;
  const stripe=paint(256,256,c=>{
   c.fillStyle='#253340';c.fillRect(0,0,256,256);
   c.strokeStyle='#677886';c.lineWidth=3;
   for(let i=-256;i<256;i+=24){c.beginPath();c.moveTo(i,0);c.lineTo(i+256,256);c.stroke()}
  });
  plane(g,unlit(0xb4bcc6,{map:stripe,transparent:true,opacity:.62}),x,-1.66,z,w,d);
 }
 const signal=n===3&&!old?beacon(g):null;
 body.end();led.end(unlit(0xffffff));g.add(furnish(rooms));
 if(!old)for(const ch of hospital.chapters.filter(c=>c.floor===n)){
  paths.push({ch,mesh:route(g,ch.path)});
 }
 const bounds=[0,1].map(i=>[Math.min(...rooms.map(r=>r.center_m[i]-r.size_m[i]/2)),Math.max(...rooms.map(r=>r.center_m[i]+r.size_m[i]/2))]);
 const net=old?new Map():corridors(g,rooms);
 return {g,n,rooms,tags,agents,paths,rewards,signal,doors,zones,bounds,tiles,net,old};
}

const dist=(a,b)=>Math.hypot(a[0]-b[0],a[1]-b[1]);
export function sample(ch,d){
 const p=ch.path;
 for(let i=1;i<p.length;i++){
  const l=dist(p[i-1],p[i]);
  if(l>0&&d<=l){const s=clamp(d/l);return p[i].map((v,k)=>v*s+p[i-1][k]*(1-s))}
  d-=l;
 }
 return p.at(-1);
}
// Pauses belong to the path, so scrubbing never changes which side of a door the actor occupies.
export function compose(ch,h){
 const holds=[],speed=ch.switch?4:ch.branch?6:4.85;
 if(ch.switch)holds.push({at:0,len:switchDuration,id:'turnstile'});
 if(ch.keys.includes('room_01')){
  const at=ch.transits.find(t=>t.id.includes('room_02')).distance_m;
  holds.push({at:21,len:3,id:'intake'},{at:at-5.4,len:3.5,id:'flash'},{at:at+3,len:2.5,id:'rush'});
 }
 if(ch.keys.includes('room_04'))holds.push({at:ch.length_m-24,len:4.6,id:'hook'});
 if(ch.keys.includes('theatre'))holds.push({at:ch.transits.find(t=>t.id.includes('theatre')).distance_m+6,len:2.8,id:'seal'});
 if(ch.floor===2||ch.floor===1){
  for(const zone of h.triggers.filter(z=>z.floor===ch.floor&&z.flashlight)){
   if(!ch.keys.includes(zone.key))continue;
   for(let at=0;at<ch.length_m;at+=.2){
    if(dist(sample(ch,at),zone.at)<zone.radius+.15){
     const stop=Math.max(0,at-3);
     if(dist(sample(ch,stop),zone.at)>zone.radius)holds.push({at:stop,len:1.42,id:'beam',zone});
     break;
    }
   }
  }
 }
 holds.sort((a,b)=>a.at-b.at);
 let rest=0;
 for(const h of holds){h.start=h.at/speed+rest;rest+=h.len}
 Object.assign(ch,{holds,speed,duration:ch.length_m/speed+rest+1.1});
}
export function pose(ch,t){
 let v=t,hold;
 for(const h of ch.holds){
  if(t<h.start)break;
  v-=Math.min(h.len,t-h.start);if(t<h.start+h.len)hold=h;
 }
 const d=Math.min(ch.length_m,Math.max(0,v*ch.speed)),pos=sample(ch,d),ahead=sample(ch,d+1.25);
 const key=ch.keys[ch.transits.filter(tr=>tr.distance_m<=d).length];
 const gates=ch.switch?gatesAt(t):ch.state==='A'?[1,0]:[0,1];
 return {d,pos,ahead,key,hold,gates,warning:ch.switch&&t<5.4,age:hold?t-hold.start:0};
}
// Keep tracers out of cupboard walls and screens. The source yaw rotates about +Y.
function clearShot(a,b,m){
 return !m.obstacles.some(o=>{
  if(!o.blocking||o.h<1.3)return false;
  const angle=o.yaw*Math.PI/180, c=Math.cos(angle),s=Math.sin(angle);
  function local(v){
   const x=v[0]-o.pos[0]-m.center[0],z=v[1]-o.pos[1]-m.center[1];
   return [x*c-z*s,x*s+z*c];
  }
  const start=local(a),end=local(b);
  let enter=0,exit=1;
  for(let i=0;i<2;i++){
   const d=end[i]-start[i],radius=(i?o.d:o.w)/2;
   if(Math.abs(d)<1e-6){if(Math.abs(start[i])>radius)return false;continue}
   const lo=(-radius-start[i])/d,hi=(radius-start[i])/d;
   enter=Math.max(enter,Math.min(lo,hi));exit=Math.min(exit,Math.max(lo,hi));
  }
  return exit>=enter;
 });
}
export function createActors(scene){
 const g=new T.Group();scene.add(g);
 const hero=pawn('player');hero.scale.setScalar(1.22);g.add(hero);
 const aim=ring(g,mint,.073),ping=ring(g,mint,.04),pool=lightpool(g,0,.078,0,mint,6,.65);
 const flag=add(g,new T.ConeGeometry(.42,1,4),unlit(mint),0,0,0);flag.rotation.z=Math.PI;
 const spot=new T.PointLight(0xaffff3,43,10);g.add(spot);
 const flash=new T.PointLight(0xffbd67,35,7);g.add(flash);
 const shot=add(g,cube,unlit(0xffe6ac),0,0,0),hook=add(g,cube,unlit(red),0,0,0);
 const hit=add(g,new T.IcosahedronGeometry(.47,1),unlit(0xfff2ce),0,0,0);
 const ray=add(g,new T.ConeGeometry(1,1,32,1,true).rotateX(-Math.PI/2),unlit(0xfff8cf,{transparent:true,opacity:.27,depthWrite:false,side:T.DoubleSide,blending:T.AdditiveBlending}),0,0,0);
 const beam=(mesh,a,b,width)=>{
  mesh.position.copy(a).lerp(b,.5);mesh.scale.set(width,width,a.distanceTo(b));mesh.lookAt(b);
 };
 function update(w,ch,t,p,showPath,inspect,network){
  const [x,z]=p.pos, [a,b]=p.gates,old=w.old;
  const time=ch.start+t,staticMode=inspect||old;
  g.visible=!staticMode;
  for(const {mesh,port} of w.net.values())mesh.visible=network&&(!port.gate||p.gates[port.gate==='A'?0:1]>.999);
  for(const q of w.paths)q.mesh.visible=!network&&showPath&&!inspect&&q.ch===ch&&(!ch.switch||t>=3.65);
  if(w.signal)w.signal(a,b,p.warning,t);
  let light=ch.holds.find(h=>h.id==='flash');
  for(const d of w.doors){
   const isGate=!!d.d.gate;
   const hold=ch.holds.find(h=>h.id===d.eventDoor);
   let open=isGate?(d.d.gate==='A'?a:b):light?clamp((t-light.start-1.95)/1.3):1;
   if(d.eventDoor){
    open=1;
    if(hold){
     const dt=t-hold.start;
     open=dt>hold.len-.76?clamp((dt-hold.len+.76)/.7):hold.id==='hook'?0:1-clamp((dt+.65)/.8);
    }
   }
   d.update(open,isGate?p.warning:d.eventDoor?open>0&&open<1:p.hold?.id==='flash',time);
   if(open<.999&&w.net.has(d.d.id))w.net.get(d.d.id).mesh.visible=false;
  }
  for(const {symbol,pool,key} of w.rewards){
   const k=ch.keys.indexOf(key),left=k>=0&&k<ch.transits.length&&p.d>ch.transits[k].distance_m;
   pool.visible=staticMode||!left;
   symbol.visible=staticMode||(!left&&Math.hypot(symbol.position.x-x,symbol.position.z-z)>2.65);
   symbol.rotation.y=.48*Math.sin(time*1.6);symbol.position.y=3.4+.16*Math.sin(time*2.4);
  }
  let guarded=new Set();
  for(const {wave,z:zone} of w.zones){
   const h=ch.holds.find(h=>h.zone===zone);
   const safe=h&&t>=h.start+1&&!staticMode;
   if(safe)guarded.add(zone.event);
   wave.material.color.setHex(safe?mint:red);wave.material.opacity=safe?.4:.64+.21*Math.sin(3*time);
  }
  const moving=!p.hold&&p.d<ch.length_m;
  hero.position.set(x,moving?.06*Math.abs(Math.sin(t*13)):0,z);
  for(const m of [aim,ping,pool]){m.position.x=x;m.position.z=z}
  aim.scale.setScalar(1.38);ping.scale.setScalar(1.38+(time%1.35)*1.55);ping.material.opacity=.74*(1-time%1.35/1.35);
  flag.position.set(x,3.74+Math.sin(time*3)*.22,z);spot.position.set(x,3.8,z);
  const source=V(x,1.5,z);
  let enemy,nearest=Infinity,boss,minion;
  hook.visible=ray.visible=flash.visible=shot.visible=hit.visible=false;
  for(const m of w.agents){
   const {actor,radar,e}=m;
   const index=ch.keys.indexOf(m.key);
   const branchTime=index<0?Infinity:index===0?0:ch.transits[index-1].distance_m/ch.speed;
   const age=time-(ch.branch?branchTime:m.encounter),far=Math.hypot(x-m.x,z-m.z);
   const previous=!ch.branch&&m.cleared<ch.start+.00001;
   const triggered=!staticMode&&(ch.branch?ch.keys.includes(m.key):!previous)&&m.key===p.key&&!guarded.has(e.event)&&e.event!=='红区预警';
   const crawl=e.crawl;
   actor.visible=staticMode||ch.branch||!previous;
   if(crawl&&!staticMode){
    const span=crawl.duration_sec,dt=(crawl.id==='n1'&&light?t-light.start:age-crawl.delay_sec);
    actor.visible=dt>=0&&dt<span;
    if(actor.visible){
     const to=w.rooms.find(r=>r.key===(crawl.to_room_key||m.key)),from=w.rooms.find(r=>r.key===(crawl.from_room_key||m.key));
     const origin=V(from.center_m[0]+crawl.from_local_m[0],2.15,from.center_m[1]+crawl.from_local_m[1]);
     const target=V(to.center_m[0]+crawl.to_local_m[0],2.25,to.center_m[1]+crawl.to_local_m[1]);
     actor.position.copy(origin).lerp(target,clamp((dt-.6)/(span-.6)));actor.rotation.y=Math.atan2(target.x-origin.x,target.z-origin.z);
    }
    radar.visible=false;actor.children[0].material.color.setHex(amber);continue;
   }
   // A telegraph always precedes the attack, even on the short side entries.
   const rush=e.event==='手电开门冲出',wave=e.event==='首波';
   const watch=triggered&&far<18;
   const alert=age;
   const delay=rush ? .32+Math.max(0,m.rank-3)*.33 : .48+.08*(m.rank%4);
   const active=watch&&far<13&&alert>delay;
   if((e.event==='抢救室吞噬者'||e.event==='吞噬者随从'&&m.rank===1)&&!staticMode){
    const lock=ch.holds.find(h=>h.id==='hook');
    if(lock&&t>lock.start+(e.kind==='miniboss'?3.85:2.3)){actor.visible=radar.visible=false;continue}
   }
   let defeat=Infinity;
   if(wave)defeat=3.2+m.rank*.65;
   if(rush)defeat=1.5+m.rank*.39;
   if(m.key==='theatre')defeat=1.8+m.rank*.5;
   if((wave||rush||m.key==='theatre')&&age>=defeat&&!staticMode&&!ch.branch){actor.visible=radar.visible=false;continue}
   const engaged=watch&&clearShot(p.pos,[m.x,m.z],m);
   const advance=engaged&&active?Math.min(1.1,Math.max(0,far-1.75),Math.max(0,alert-delay)*1.4):0;
   const mx=m.x+(x-m.x)*advance/Math.max(.01,far),mz=m.z+(z-m.z)*advance/Math.max(.01,far);
   const isBoss=e.kind==='miniboss';
   if(isBoss)boss=m;else if(e.event==='吞噬者随从'&&!minion)minion=m;
   const tone=active?red:watch?amber:sleep;
   const color=actor.children[0].material;
   color.color.setHex(tone);color.emissive.setHex(tone).multiplyScalar(watch?.33:.11);
   actor.position.set(mx,0,mz);radar.position.set(mx,.15,mz);actor.rotation.y=Math.atan2(x-m.x,z-m.z);
   if(watch)actor.position.y=.085*Math.abs(Math.sin(time*7+m.x));
   radar.visible=actor.visible&&(!staticMode||far<54);radar.material.color.setHex(tone);
   const phase=(time*.8+Math.abs(m.z)*.48)%1;
   radar.scale.setScalar((isBoss?1.7:.72)+phase*(watch?3.2:1.1));radar.material.opacity=watch?.99-phase*.75:.38-phase*.23;
   if(engaged&&active&&!p.hold?.zone&&far<nearest){enemy=m;nearest=far}
  }
  let look=V(p.ahead[0],1.4,p.ahead[1]);
  if(p.hold?.id==='hook'&&boss&&p.age<3.85){
   hook.visible=p.age<2.3&&!!minion;
   if(hook.visible)beam(hook,boss.actor.position.clone().add(V(0,1.5,0)),minion.actor.position.clone().add(V(0,1.2,0)),.145);
   enemy=hook.visible?minion:boss;
  }
  if(p.hold?.id==='beam'||p.hold?.id==='flash'){
   const target=p.hold.zone?.at||[132.5,80];look=V(target[0],p.hold.zone ? .2 : 1.6,target[1]);
   ray.visible=true;beam(ray,source,look,1.72);flash.visible=true;flash.position.copy(look);flash.color.setHex(p.age>1?mint:0xffdcac);
  }else if(enemy){
   look=enemy.actor.position.clone().add(V(0,1.25,0));const impact=(time*3.9)%1;
   shot.visible=impact<.47;hit.visible=impact<.32;
   beam(shot,source,look,.068);flash.visible=impact<.3;flash.position.copy(look);flash.color.setHex(amber);
   hit.position.copy(look);hit.scale.setScalar(impact*2+.6);
   if(hit.visible)enemy.actor.children[0].material.emissive.setHex(0xff8463);
  }
  hero.rotation.y=Math.atan2(look.x-x,look.z-z);
  return enemy?.e.kind;
 }
 return {g,update};
}

