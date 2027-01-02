// EXP02_BOSS_17 • absolute-time sandbox. No game state, random sources or timers.
import * as T from 'three'

const V = (x=0,y=0,z=0) => new T.Vector3(x,y,z)
const C = {mint:0x56f6cb,gold:0xffc36b,red:0xff5749,cyan:0x8ad9ff,white:0xeaffff,
  slate:0x294858,dark:0x10232f,edge:0x547585,steel:0x76929c,deep:0x071822,pink:0xff609d}
const PI=Math.PI, sin=Math.sin, cos=Math.cos, clamp=v=>Math.max(0,Math.min(1,v))
const mix=(a,b,u)=>a+(b-a)*u
const ease=(a,b,v)=>{const f=clamp((v-a)/(b-a));return f*f*(3-2*f)}
const between=(v,a,b)=>v>=a&&v<b
function sample(track,t){
  let i=1
  while(i<track.length-1&&track[i][0]<t)i++
  const a=track[i-1],b=track[i],u=clamp((t-a[0])/(b[0]-a[0]))
  return a.slice(1).map((v,j)=>mix(v,b[j+1],u))
}
function pose(plan,t){
  let k=0
  while(k<plan.stages.length-1&&t>=plan.stages[k].duration)t-=plan.stages[k++].duration
  const s=plan.stages[k],u=s.beats*clamp(t/s.duration)
  return {s,k,u,path:sample(s.path,u)}
}
function lift(g,t){
  let amount=0
  for(const [shut,open] of g.open){
    if(t<Math.min(shut,open))break
    amount=open===shut?1:ease(shut,open,t)
  }
  return amount
}
function closedLoop(points){
  const path=[[0,...points[0]]]
  let d=0
  for(let i=1;i<points.length;i++){
    d+=Math.hypot(points[i][0]-points[i-1][0],points[i][1]-points[i-1][1])
    path.push([d,...points[i]])
  }
  return v=>sample(path,(v%d+d)%d)
}

// Instanced architecture, flat luminous inlays plus lit structural faces.
function kit(){
  const cube=new T.BoxGeometry(),ball=new T.SphereGeometry(1,14,9)
  const matte=new T.MeshStandardMaterial({roughness:.72,metalness:.18})
  const neon=new T.MeshBasicMaterial()
  const radiance=new Uint8Array(64*64*4)
  for(let j=0;j<64;j++)for(let i=0;i<64;i++){
    const r=Math.hypot(i-31.5,j-31.5)/31.5
    radiance.set([255,255,255,Math.round(255*clamp(1-r)**2)],(64*j+i)*4)
  }
  const glowMap=new T.DataTexture(radiance,64,64)
  glowMap.magFilter=T.LinearFilter;glowMap.needsUpdate=true
  const plane=new T.PlaneGeometry()
  function light(g,x,y,z,w,d,c,opacity=.45){
    const mat=new T.MeshBasicMaterial({map:glowMap,color:c,transparent:true,opacity,
      depthWrite:false,blending:T.AdditiveBlending})
    const m=place(g,new T.Mesh(plane,mat),x,y,z)
    m.scale.set(w,d,1);m.rotation.x=-PI/2
    return m
  }
  function place(parent,obj,x=0,y=0,z=0){parent.add(obj);obj.position.set(x,y,z);return obj}
  const group=(p,...v)=>place(p,new T.Group(),...v)
  function solid(g,x,y,z,w,h,d,c,glow=false,geo=cube){
    const m=place(g,new T.Mesh(geo,(glow?neon:matte).clone()),x,y,z)
    m.scale.set(w,h,d);m.material.color.setHex(c);return m
  }
  const orb=(g,x,y,z,w,h,d,c,glow=false)=>solid(g,x,y,z,w,h,d,c,glow,ball)
  function ring(g,r,c,line=.06){
    const m=place(g,new T.Mesh(new T.RingGeometry(r-line,r,64),new T.MeshBasicMaterial({color:c,side:T.DoubleSide})))
    m.rotation.x=-PI/2;return m
  }
  function batch(parent){
    const sets=[[],[]]
    function box(x,y,z,w,h,d,c,lit=false,yaw=0){
      const mat=new T.Matrix4().makeRotationY(yaw).scale(V(w,h,d)).setPosition(x,y,z)
      sets[lit?1:0].push([mat,c])
    }
    function flush(){
      sets.forEach((set,i)=>{
        if(!set.length)return
        const mesh=new T.InstancedMesh(cube,i?neon:matte,set.length)
        set.forEach(([matrix,col],j)=>{mesh.setMatrixAt(j,matrix);mesh.setColorAt(j,new T.Color(col))})
        parent.add(mesh)
      })
    }
    return {box,flush}
  }
  function label(g,text,x,y,z,w,d,color='#bfdae6',yaw=0){
    if(typeof document==='undefined')return
    const canvas=document.createElement('canvas')
    canvas.width=512;canvas.height=128
    const ctx=canvas.getContext('2d')
    ctx.font='bold 84px "Microsoft YaHei", sans-serif';ctx.fillStyle=color
    ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillText(text,256,65,498)
    const map=new T.CanvasTexture(canvas);map.colorSpace=T.SRGBColorSpace
    const m=place(g,new T.Mesh(new T.PlaneGeometry(w,d),new T.MeshBasicMaterial({map,transparent:true,depthWrite:false})),x,y,z)
    m.rotation.order='YXZ';m.rotation.set(-PI/2,yaw,0)
  }
  return {place,group,solid,orb,ring,batch,label,light}
}
function isolation(root,plan,K){
  const {group,solid,batch,label,ring}=K
  const room=group(root),{box,flush}=batch(room),a=plan.arena
  const west=[],beacons=[],washed=[]
  // Top-cut preview of the 12 m wards. Uncut footprint and clear lane widths.
  // Leave a real void under the seven breakaway plates.
  box(0,-.75,2.75,a.width+.5,.85,a.length-5,C.deep)
  for(const side of [-1,1])box(side*17.075,-.75,-34.5,17.35,.85,5.5,C.deep)
  for(let i=-10;i<=10;i++)for(let j=-14;j<=14;j++){
    const x=i*2.4,z=j*2.54
    if(Math.abs(x)<8&&z< -32)continue
    box(x,-.18,z,2.36,.36,2.50,(i+j)%2?0x203b49:0x1a3342)
  }
  for(const side of [-1,1]){
    box(side*25.75,.7,0,.5,1.6,74,C.edge)
    box(side*25.75,1.52,0,.5,.07,74,C.cyan,true)
    for(const x of [-14,14])box(x,.6,side*37.28,23,1.45,.56,C.edge)
    for(const z of [-34.5,-11.5,11.5,34.5]){
      box(side*11.5,.024,z,21,.045,.065,C.edge,true)
      for(const d of [-1,1])box(side*11.5,.018,z+2*d,18,.02,.11,C.edge,true)
    }
    for(const z of [-23,0,23]){
      box(side*23,.03,z,.07,.042,18,C.steel,true)
      for(let j=-8;j<9;j+=4)box(side*25.4,1,z+j,.22,2,.4,C.steel)
    }
  }
  for(const [id,x,z] of a.cells){
    const dim=x<0
    box(x,.38,z,18,.76,18,C.dark)
    box(x,.8,z,17.5,.12,17.5,0x152b38)
    for(let i=-2;i<=2;i++){
      box(x+i*3,.875,z,.035,.025,16,C.slate)
      box(x,.875,z+i*3,16,.025,.035,C.slate)
    }
    for(const d of [-1,1]){
      box(x+8.67*d,1.44,z,.66,2.85,18,C.slate)
      box(x,1.44,z+8.67*d,18,2.85,.66,C.slate)
      box(x+8.67*d,2.92,z,.66,.14,18,C.edge)
      box(x,2.92,z+8.67*d,18,.14,.66,C.edge)
      for(const f of [-1,1]){
        box(x+d*8.5,1.7,z+f*8.5,1,3.4,1,C.steel)
        box(x+d*6,3.08,z+8.67*f,1.6,.18,.36,C.cyan,true)
      }
      const lamp=solid(room,x+8.74*d,3.08,z,.44,.18,7,C.cyan,true)
      const pool=K.light(room,x+9.12*d,.035,z,6,20,C.cyan,.42)
      if(dim)west.push(lamp)
      if(dim)washed.push(pool)
      box(x+7*d,1,z,1.2,.25,12,C.slate)
      for(let j=-5;j<=5;j+=.9)box(x+7*d,1.14,z+j,1,.08,.18,C.edge)
    }
    // Ward glyphs and the repeated number distinguish both sides of the loop.
    box(x,.96,z-3,1.28,.12,3.8,dim?0x336071:0x347b89)
    box(x,.96,z-3,3.8,.12,1.28,dim?0x336071:0x347b89)
    label(room,'17  /  '+id,x,1.05,z+2.6,10,3.6)
  }
  for(const z of [-11.5,11.5]){
    const lights=group(room),L=batch(lights)
    for(let i=-20;i<=19;i+=2){
      for(const d of [-1,1]){
        L.box(i,.067,z+d*1.85,1.05,.035,.11,C.gold,true)
        if(i%6===0)L.box(i,.075,z+d*.34,1,.04,.15,C.gold,true,-d*.65)
      }
    }
    L.flush();beacons.push(lights)
    K.light(lights,0,.05,z,77,5,C.gold,.55)
  }
  const pads=[]
  for(let j=-3;j<=3;j++){
    const plate=group(room,j*2.4,0,-34.29),L=batch(plate)
    L.box(0,-.18,0,2.36,.36,5.05,C.slate)
    for(const d of [-1,1])L.box(0,.02,d*2.12,1.72,.04,.12,C.gold,true)
    L.flush();pads.push(plate)
  }
  const consoleLight=ring(room,1.62,C.mint,.17)
  consoleLight.position.set(0,.1,34.5)
  K.light(room,0,.075,34.5,7,5,C.mint,.52)
  label(room,'南门  IN',-6,.12,34.5,8,2.75,'#56f6cb')
  label(room,'17',0,.12,34.5,3,2.2,'#56f6cb')
  for(let i=3;i<=21;i+=3)for(const f of [-1,1])
    box(i,.066,34.5+f*.37,1.12,.05,.22,C.mint,true,f*.68)
  for(let i=-31;i<33;i+=3)for(const f of [-1,1])
    box(23+f*.37,.066,i,.22,.05,1.12,C.mint,true,f*-.68)
  const gates=a.gates.map(g=>{
    const shutter=group(room,g.x,0,g.z),L=batch(shutter)
    for(let j=0;j<8;j++)L.box(0,.22+j*.45,0,.5,.41,g.width-.08,C.edge)
    L.box(0,1.8,0,.6,1.1,g.width-.08,C.dark);L.flush()
    const bar=solid(room,g.x,.15,g.z,.47,.16,g.width,C.mint,true)
    for(const d of [-1,1])box(g.x,1.9,g.z+d*2.83,.88,3.8,.66,C.steel)
    label(room,g.id,g.x+3,.1,g.z,4.6,2.4)
    const halo=K.light(room,g.x,.07,g.z,9,5,C.mint)
    return {g,shutter,bar,halo}
  })
  flush()
  return {room,update(t,drop){
    const off=between(t,...a.blackout)
    for(const b of west)b.material.color.setHex(off?0x13232e:C.cyan)
    for(const b of washed)b.visible=!off
    beacons[0].visible=between(t,13.4,22.3)
    beacons[1].visible=between(t,7.9,13.8)
    for(const {g,shutter,bar,halo} of gates){
      const v=lift(g,t)
      // The leaf withdraws into the header. Only show its portion below the cut plane.
      shutter.position.y=v*g.height;shutter.scale.y=Math.max(.001,1-v);shutter.visible=v<.999
      bar.position.y=v>.999?.085:3.68
      const warning=g.open.some(([a,b])=>a!==b&&between(t,Math.min(a,b)-2,Math.max(a,b)))
      bar.material.color.setHex(warning?(sin(t*16)>0?C.gold:C.white):v>.99?C.mint:C.red)
      halo.material.color.copy(bar.material.color)
    }
    pads.forEach((p,i)=>{
      const k=Math.max(0,drop-.08*Math.abs(i-3))
      p.position.y=-6*k*k;p.rotation.x=k*(i%2?1.6:-1.3);p.rotation.z=k*(i-3)*.4
    })
    consoleLight.material.color.setHex(off?C.gold:C.mint)
  }}
}

function underground(root,plan,K){
  const {group,batch,solid,label}=K,a=plan.tunnel,hall=group(root),cross=group(root)
  const L=batch(cross)
  L.box(0,-.31,13,12,.6,100,C.slate)
  L.box(40,-.36,-12,100,.6,13,C.slate)
  for(const d of [-1,1]){
    for(let z=-35;z<63;z+=2.5){
      if(Math.abs(z+12)>6.4){
        L.box(6.1*d,1.25,z,.8,2.5,2.44,C.steel)
        L.box(6.1*d,2.52,z,.55,.12,1.7,z< -12?C.mint:C.cyan,true)
      }
      if(z< -18)L.box(.39*d,.04,z,.2,.08,1.18,C.mint,true,-d*.69)
      L.box(0,.01,z,11,.05,.06,C.edge)
    }
    L.box(47,1.12,-12+6.4*d,83,2.55,.52,C.edge)
    L.box(47,2.43,-12+6.4*d,83,.1,.28,C.gold,true)
    L.box(4.5*d,2.4,-36,1,4.8,1,C.steel)
  }
  L.box(0,4.9,-36,10,.4,.7,C.mint,true)
  L.box(0,.08,-36,9,.15,.35,C.mint,true)
  L.flush();label(cross,'北口  OUT',0,.16,-31,8,2.9,'#56f6cb')
  K.light(cross,0,.1,-34,13,12,C.mint)
  const bays=[]
  for(let i=0;i<11;i++){
    const bay=group(hall),B=batch(bay)
    B.box(0,-.4,0,16,.8,9.96,C.dark)
    for(let j=-4;j<=4;j+=2)B.box(0,.03,j,13,.05,.077,C.edge)
    for(const d of [-1,1]){
      B.box(7.6*d,11.9,0,.5,24,9.96,C.slate)
      for(let j=0;j<24;j+=4){
        B.box(7.29*d,j,0,.18,.18,10,C.edge)
        B.box(7.12*d,j+.6,0,.29,.22,6,d===1?0xe49a61:0x63bee4,true)
      }
      for(const y of a.pipes){
        B.box(6.67*d,y,0,.5,.5,10,C.steel)
        B.box(6.67*d,y,0,.53,.53,.56,C.gold,true)
      }
      B.box(4.82*d,.04,0,.22,.08,7,C.gold,true)
      for(let j=0;j<6;j++)B.box(7.28*d,2+j*1.8,0,.22,.25,7,C.edge)
      if(d===-1){
        B.box(-6.3,12,0,a.pier,24,a.pier,C.edge)
        B.box(-4.88,6,0,.12,12,.42,C.cyan,true)
      }
    }
    B.flush()
    const pier=group(bay,6.3,0,0),P=batch(pier)
    P.box(0,12,0,a.pier,24,a.pier,C.edge)
    for(let j=0;j<24;j+=3)P.box(0,j+.2,0,2.86,.32,2.86,C.steel)
    P.flush()
    const strip=solid(pier,-1.45,6,0,.12,12,.45,C.gold,true)
    bays.push({bay,pier,strip})
  }
  const beam=group(hall,6.2,10,0),D=batch(beam)
  D.box(-4,0,0,8,.81,1.1,C.steel)
  for(const d of [-1,1])D.box(-4,d*.47,0,8,.13,1.4,C.gold)
  D.flush()
  const dust=Array.from({length:30},(_,j)=>{
    const s=.16+.12*(j%4)
    return solid(hall,0,0,0,s,s*1.5,s,j%5?C.edge:C.gold,j%5===0)
  })
  const particles=new T.BufferGeometry(),spores=new Float32Array(3*370)
  particles.setAttribute('position',new T.BufferAttribute(spores,3))
  const ash=new T.Points(particles,new T.PointsMaterial({color:C.white,size:.078,transparent:true,opacity:.65}))
  ash.frustumCulled=false;hall.add(ash)
  return {hall,cross,update(t,impact){
    const d=t-impact
    const track=v=>a.speed[0]*v+(a.speed[1]-a.speed[0])*v*v/52
    // Integrate an acceleration into the east pier and a short recovery.
    const entry=a.speed[0]+(a.speed[1]-a.speed[0])*(impact-.65)/26
    const resume=a.speed[0]+(a.speed[1]-a.speed[0])*(impact+1.2)/26
    const shift=horizon(d)+a.headZ
    function horizon(d){
      if(d<-.65)return track(t)-track(impact-.65)-.325*(entry+a.impactSpeed)
      if(d<0)return d*(a.impactSpeed+.5*(a.impactSpeed-entry)*d/.65)
      if(d<1.2)return d*(9+.5*(resume-9)*d/1.2)
      return track(t)-track(impact+1.2)+.6*(9+resume)
    }
    for(let i=0;i<bays.length;i++){
      const {bay,pier,strip}=bays[i],z=((shift+10*i+1140)%110)-40
      bay.position.z=z
      const hit=i===0&&d>-.65&&d<4.8
      strip.material.color.setHex(hit&&sin(t*28)>0?C.red:C.gold)
      pier.rotation.z=hit?-1.3*ease(0,.64,d):0
      pier.visible=!hit||d<.65
    }
    // Attached to the damaged bay, outside the safe half of the ride.
    beam.visible=between(d,0,1.45)
    beam.position.z=shift;beam.rotation.z=1.14*ease(.12,.78,d)
    dust.forEach((m,i)=>{
      const q=d-.11*(i%4)
      m.visible=between(q,0,1.7)
      m.position.set(5-q*(1.8+sin(i*2.2)*4),6+i%9-7*q*q,shift+sin(i)*q*6)
      m.rotation.set(i+q*3,q*5,i)
    })
    for(let i=0;i<spores.length;i+=3){
      spores[i]=sin(i*2.72)*5.6;spores[i+1]=1+(i*7.63+100-2*t)%13
      spores[i+2]=(i*3.29+shift+600)%46-27
    }
    particles.attributes.position.needsUpdate=true
  }}
}

// A single continuous swept skin. Each vertex is rebuilt from the distance along
// the spine, so dragging the timeline backwards works across every bend.
function serpent(root,plan,K){
  const {group,orb,solid,ring}=K,N=132,M=20,settings=plan.serpent
  const geometry=new T.BufferGeometry(),positions=new Float32Array((N+1)*M*3)
  const colors=new Float32Array(positions.length),index=[]
  for(let i=0;i<N;i++)for(let j=0;j<M;j++){
    const a=i*M+j,b=i*M+(j+1)%M
    index.push(a,b,a+M,b,b+M,a+M)
  }
  geometry.setIndex(index)
  geometry.setAttribute('position',new T.BufferAttribute(positions,3))
  geometry.setAttribute('color',new T.BufferAttribute(colors,3))
  const skin=new T.Mesh(geometry,new T.MeshStandardMaterial({side:T.DoubleSide,vertexColors:true,roughness:.48,metalness:.19}))
  // A staggered scale pattern follows the spine through the fall and the two bends.
  // Use a material-space seam inside the belly, independent of the world camera.
  const scales=new Float32Array((N+1)*M*2)
  for(let i=0;i<=N;i++)for(let j=0;j<M;j++){
    const k=(i*M+j)*2
    scales[k]=Math.abs(j-M/2);scales[k+1]=i*.64
  }
  geometry.setAttribute('uv',new T.BufferAttribute(scales,2))
  if(typeof document!=='undefined'){
    const plate=document.createElement('canvas');plate.width=plate.height=256
    const ctx=plate.getContext('2d');ctx.fillStyle='#889998';ctx.fillRect(0,0,256,256)
    for(let row=-2;row<5;row++)for(let col=-1;col<3;col++){
      const x=col*128+(row%2)*64,y=row*64
      const tint=ctx.createLinearGradient(x,y,x,y+90)
      tint.addColorStop(0,'#a9babc');tint.addColorStop(.74,'#e7f4ed');tint.addColorStop(1,'#ffffff')
      ctx.fillStyle=tint;ctx.beginPath();ctx.moveTo(x-62,y);ctx.lineTo(x+62,y)
      ctx.bezierCurveTo(x+62,y+42,x+39,y+77,x,y+91)
      ctx.bezierCurveTo(x-39,y+77,x-62,y+42,x-62,y);ctx.fill()
      ctx.strokeStyle='#849b9f';ctx.lineWidth=3;ctx.stroke()
      ctx.fillStyle='#fbfffe';ctx.beginPath();ctx.moveTo(x,y+6);ctx.lineTo(x+7,y+40);ctx.lineTo(x,y+80);ctx.fill()
    }
    const map=new T.CanvasTexture(plate);map.wrapS=map.wrapT=T.RepeatWrapping;map.anisotropy=4
    skin.material.map=map;skin.material.bumpMap=map;skin.material.bumpScale=.13
  }
  skin.frustumCulled=false;root.add(skin)
  const head=group(root),jaw=group(head,0,-.28,-.6)
  const skull=orb(head,0,.08,.05,1.98,.97,2.03,0x216169)
  orb(head,0,.32,-.72,1.58,.76,1.52,0x427e7c)
  orb(head,0,-.20,.87,1.73,.62,1.76,0x173942)
  orb(jaw,0,-.14,1.86,1.52,.28,1.42,0xb24135)
  for(const d of [-1,1]){
    orb(head,1.32*d,.59,.97,.51,.34,.62,C.red,true)
    orb(head,1.32*d,.86,.99,.13,.15,.36,C.deep,true)
    solid(head,1.38*d,.84,.31,.45,.28,1.6,0x80b997).rotation.y=-d*.36
    orb(head,.82*d,.26,2,.19,.19,.2,C.deep)
    solid(head,d,-.5,1.84,.19,.82,.26,C.white).rotation.x=.28
  }
  const halo=ring(root,2.1,C.gold,.13),patch=ring(root,2.15,C.gold,.16)
  const paint=[0x113541,0x1c5158,0x3e8684,0x68b49c,0x713e24,0xdb6e32,0xffbb55,0xffeb9e].map(c=>new T.Color(c))
  function update(spine,scale,weak,spark,bite){
    const a=spine(0),b=spine(1)
    head.position.set(...a);head.rotation.y=Math.atan2(a[0]-b[0],a[2]-b[2])
    head.scale.setScalar(scale);jaw.rotation.x=bite
    halo.position.copy(head.position);halo.position.y+=1.4*scale
    halo.scale.setScalar(scale);halo.visible=!weak
    skull.material.color.setHex(spark&&!weak?C.white:0x216169)
    for(let i=0;i<=N;i++){
      const s=i*settings.spine/N,[x,y,z]=spine(s),p=spine(s-.7),q=spine(s+.7)
      const theta=Math.atan2(p[0]-q[0],p[2]-q[2]),warm=weak&&s>=settings.weak
      const r=settings.diameter/2*scale*(.69+.31*ease(0,6,s))*(1-.94*ease(49,68,s))
      for(let j=0;j<M;j++){
        const angle=j*2*PI/M,lateral=r*sin(angle),ridge=j===0?.13:0,k=(i*M+j)*3
        positions[k]=x+lateral*cos(theta)
        positions[k+1]=y+(.78*r+ridge)*cos(angle)
        positions[k+2]=z-lateral*sin(theta)
        const stripe=(i+Math.abs(j-M/2))%6
        const shade=(j===0||j===4||j===16)?3:stripe===0?2:stripe===1?0:1
        paint[(warm?4:0)+shade].toArray(colors,k)
      }
    }
    geometry.attributes.position.needsUpdate=true;geometry.attributes.color.needsUpdate=true
    geometry.computeVertexNormals()
    patch.visible=false
  }
  return {update,patch,halo}
}

function actors(root,K){
  const {group,batch,ring,solid,orb,place}=K
  const hero=group(root),H=batch(hero),foe=group(root),F=batch(foe)
  H.box(0,1,0,.78,.94,.58,C.mint,true)
  H.box(0,1,-.39,.66,.68,.25,C.deep)
  H.box(0,1.82,0,.84,.72,.83,C.white,true)
  H.box(0,1.78,.45,.81,.29,.09,C.deep)
  H.box(.36,1.28,.95,.24,.24,1.49,C.white)
  for(const d of [-1,1]){
    H.box(d*.24,.34,0,.31,.68,.44,C.slate)
    H.box(d*.5,1.21,.21,.24,.32,.79,C.white,true)
    F.box(d*.29,.44,0,.3,.86,.44,0x793029)
    F.box(d*.76,1.08,.42,.28,.34,1.81,C.red,true,-.37*d)
    F.box(d*.41,1.05,1.41,.22,.2,.99,C.steel)
    F.box(d*.29,1.94,.56,.21,.16,.13,C.red,true)
  }
  F.box(0,1.1,0,1.22,1.1,.88,0xad3737)
  F.box(0,1.93,0,1.06,.83,.95,C.deep)
  F.box(0,2.38,0,1.4,.21,1.1,C.white,true)
  F.box(0,2.51,0,.86,.06,.21,C.red,true)
  F.box(0,2.52,0,.22,.06,.8,C.red,true)
  H.flush();F.flush()
  ring(hero,1.35,C.mint,.15).position.y=.09
  const arrow=place(hero,new T.Mesh(new T.ConeGeometry(.42,.91,3),new T.MeshBasicMaterial({color:C.mint})),0,.08,1.79)
  arrow.rotation.x=PI/2
  const charge=Array.from({length:5},(_,i)=>solid(foe,(i-2)*.46,3.3,0,.39,.47,.26,C.cyan,true))
  const ping=ring(root,1,C.red,.083),aim=ring(root,1.25,C.gold,.14)
  const shot=solid(root,0,0,0,.095,.095,1,C.gold,true)
  const sparks=Array.from({length:10},(_,j)=>solid(root,0,0,0,.092,.41,.12,j%3?C.gold:C.white,true))
  const bullets=Array.from({length:7},()=>orb(root,0,0,0,.2,.2,.2,C.mint,true))
  const rock=solid(root,0,0,0,.95,1.35,1.12,C.steel)
  const glow=place(root,new T.PointLight(C.mint,7,7))
  function reset(){
    for(const m of [ping,aim,shot,rock,...charge,...sparks,...bullets])m.visible=false
    foe.visible=true;foe.rotation.set(0,0,0);hero.scale.setScalar(1);hero.rotation.set(0,0,0)
    foe.scale.setScalar(1)
  }
  function player(p,facing){
    hero.position.copy(p);hero.rotation.y=facing
    glow.position.copy(p).add(V(0,2,0))
  }
  function fire(target,phase){
    const from=hero.position.clone().add(V(0,1.48*hero.scale.y,0))
    hero.rotation.y=Math.atan2(target.x-from.x,target.z-from.z)
    const u=phase%1
    shot.visible=u<.55;shot.position.lerpVectors(from,target,.5)
    shot.scale.z=from.distanceTo(target);shot.lookAt(target)
    sparks.forEach((m,i)=>{
      m.visible=true;m.rotation.z=i*2.39
      m.position.copy(target).add(V(cos(i*2.39)*u*1.95,.4+sin(u*PI),sin(i*2.39)*u*1.95))
    })
  }
  return {hero,foe,charge,ping,aim,shot,bullets,rock,reset,player,fire}
}

export function createBoss(plan){
  const root=new T.Group(),K=kit(),a=plan.arena,h=plan.tunnel,settings=plan.serpent
  const ward=isolation(root,plan,K),deep=underground(root,plan,K),snake=serpent(root,plan,K),actor=actors(root,K)
  const path=closedLoop(a.snakeRoute),[call,loop,fall,ride,impact]=plan.stages
  const Y=2.07,R=settings.rideDiameter/settings.diameter
  const damage=[[0,1],...a.shots.flatMap(([lo,hi,x,z,hp],i)=>[[lo,i?a.shots[i-1][4]:1],[hi,hp]])]
  const cracks=K.group(root,0,.14,-34.5),B=K.batch(cracks)
  for(let i=0;i<19;i++)B.box(i*.85-7.8,0,sin(i*.71),1.16,.07,.16,C.white,true,cos(i*.71)*-.75)
  B.flush()
  const pulse=K.ring(root,1,C.gold,.075)
  function update(t){
    const {s,k,u,path:[x,z]}=pose(plan,Math.max(0,t))
    const drop=k===2?u:0,inWard=k<2||(k===2&&u<1.8),cross=k===5
    actor.reset()
    ward.room.visible=inWard;deep.hall.visible=!inWard&&!cross;deep.cross.visible=cross
    cracks.visible=false;pulse.visible=false
    let cue=s.name,detail=s.detail,target,distance,yaw,pitch,hp,spine
    const {hero,foe,ping,aim,shot,bullets,charge,rock}=actor
    if(inWard){
      const v=k===0?u:call.beats+(k===1?u:loop.beats)
      const head=sample(a.snakeHead,v)[0]+drop*2
      const shake=sin(drop*29)*.45
      const hit=a.shots.find(([l,r])=>between(v,l,r))
      const dive=a.dives.find(([l,r])=>between(v,l-1,r+.68))
      hp=sample(damage,v)[0]
      ward.update(v,drop)
      spine=d=>{const [px,pz]=path(head-d);return [px,Y+sin(d*.49-v*2)*.08,pz]}
      snake.update(spine,1,true,!!hit,0)
      cracks.visible=v>31&&drop<.45
      cracks.scale.x=.1+.9*ease(31,33,v)
      hero.scale.setScalar(1.46)
      actor.player(V(x,.11-drop*drop*3.85,z),v<.65?PI:v<6?PI/2:v<25?PI:-PI/2)
      foe.visible=!!dive
      if(dive){
        const [l,r,lane]=dive,q=clamp((v-l)/(r-l))
        const px=mix(-23,23,q)
        foe.position.set(px,mix(3.28,0,q)+sin(q*PI)*5,lane-1.55*(1-q))
        foe.rotation.y=PI/2;foe.scale.setScalar(1.36)
        ping.visible=true;ping.position.set(23,.1,lane);ping.scale.setScalar(1.9+1.3*(1-q))
      }
      if(hit){
        const [l,r,tx,tz]=hit
        snake.patch.visible=true;snake.patch.position.set(tx,4.01,tz)
        snake.patch.scale.setScalar(1+.22*sin(v*10))
        actor.fire(V(tx,3.39,tz),(v-l)*5.8)
        cue='弱点 ×6  ·  '+(r-v).toFixed(1)+' 秒'
        detail=tx===0?'北端再次截住同一段蛇身。最后一枪打穿背甲，留意脚下裂纹。':'横灯贯通，瞄准远处的金圈。红圈锁定旧位置后，向北跑开。'
      }else if(k<2){
        if(v<2)cue='南门  /  17 号呼叫'
        else if(v<10.5)cue='西灯熄灭  ·  向东绕行'
        else if(v<14.6)cue='北闸已开  ·  避开扑击'
        else if(v<18.5)cue='17B  /  北廊就位'
        else if(v<26)cue='离开红圈  ·  折向北端'
        else cue='照明恢复  ·  截住蛇尾'
        if(between(v,2,26))detail='断电还剩 '+(26-v).toFixed(1)+' 秒。'+s.detail
      }
      if(drop>0){
        pulse.visible=true;pulse.position.set(0,.24,-34.5);pulse.scale.setScalar(1+6*drop)
      }
      const wide=ease(0,6,v),north=ease(12.5,20,v),focus=ease(23,30,v)
      const arrival=ease(6,10,v)
      target=[mix(mix(8,0,arrival),3,focus)+shake,0,mix(mix(12,-10,north),-32,focus)]
      distance=mix(mix(82,67,arrival),45,focus)-drop*9
      pitch=1.14+wide*.11-.19*focus;yaw=-.18+.26*north-.28*focus
      if(drop){
        const diveView=ease(0,.97,drop)
        target=[mix(target[0],x,diveView),-3.85*drop*drop,mix(target[2],z,diveView)]
        pitch=mix(pitch,1.51,diveView)
      }
    }else{
      const v=k===3?u:k===4?ride.beats+u:0
      const crash=v-(ride.beats+impact.impact)
      const ram=ease(-.65,0,crash)-ease(0,.85,crash)
      const exitTravel=cross?sample([[0,0],[1.45,1.1],[2.1,5],[2.8,6.2],[7.1,72],[12,86]],u)[0]:0
      const drift=d=>.83*sin(v*2.7-d*.33)+.22*sin(v*4-d*.2)
      spine=d=>{
        const p=exitTravel-d
        const bend=4.8,theta=clamp((p+bend)/(2*bend))*PI/2
        const px=cross?(p>bend?p:bend*(1-cos(theta))):drift(d)+1.54*ram*Math.exp(-d*d/23)
        const pz=cross&&p>-bend?bend*(1-sin(theta)):-Math.min(0,p)
        return [px,3.25+.15*sin(v*3-d*.48),h.headZ+pz]
      }
      const shotHead=k===3&&between(u,...ride.headWindow)||k===4&&u>=impact.finisher[0]
      snake.update(spine,R,false,shotHead&&sin(v*30)>0,cross?1.1*(ease(.9,1.8,u)-ease(1.8,2.2,u)):0)
      if(cross){
        snake.halo.visible=false
        hp=0;target=[1,1,Math.min(-7,z)];distance=41;yaw=-.18;pitch=1.02
        const land=1-ease(.3,1.65,u)
        actor.player(V(x,.1+5.72*land+1.35*sin(land*PI),z),u<1.6?-PI/2:u>7.45&&u<8.5?2.53:PI)
        const arc=ease(0,1.5,u)
        foe.visible=u<2.15
        foe.position.set(5*arc,5.8*(1-arc)+sin(PI*arc)*6,-5-7*arc)
        foe.rotation.z=arc*PI*2;foe.scale.setScalar(1-ease(1.75,2.15,u))
        if(u<2.15)cue='反噬  /  退到西侧'
        else if(u<7.45)cue='等待尾尖扫过十字口'
        else cue='北门已开  /  独立试战结束'
      }else{
        deep.update(v,ride.beats+impact.impact)
        const dx=k===2?0:x,dz=k===2?12:z
        const deck=(dx,dz)=>{
          const [px,py,pz]=spine(dz)
          return V(px+dx,py+.78*Math.sqrt(3.535**2-dx*dx)+.09,pz)
        }
        const p=deck(dx,dz)
        if(k===2)p.y+=13*(1-ease(1.8,3.65,u))
        actor.player(p,PI)
        const rumble=sin(v*71)*(.66*(1-ease(0,.9,Math.abs(crash)))+.24*(1-ease(0,.37,Math.abs(crash-.56))))
        target=[rumble,4.5+(k===2?Math.max(0,p.y-6):0),-4]
        yaw=.035+.025*sin(v*.88);pitch=.56+.016*sin(v*5)
        distance=21.4+rumble+(k===2?(4-u)*1.4:0)
        hp=k===2?.55:k===3?mix(.55,.27,clamp((u-ride.headWindow[0])/3.5)):mix(.27,.25,ease(2.6,2.7,u))-.25*clamp((u-impact.finisher[0])/2.8)
        const f=k===3?u:0,q=ease(ride.headWindow[0],ride.headWindow[0]+.85,f)
        const feeding=k>=3&&between(u,...s.feed)
        const nurseD=6.45-.61*cos(v*1.73)
        const recoil=k===4?ease(8.55,9.18,u):0
        foe.position.copy(deck(.21*sin(v)-1.56*recoil,nurseD))
        foe.rotation.z=.37*recoil
        foe.visible=k!==2&&!between(f,ride.headWindow[0]+.85,ride.headWindow[1])
        if(feeding){foe.rotation.x=.92;foe.position.y-=.31}
        if(k===3&&between(f,ride.headWindow[0],ride.headWindow[0]+.85)){
          foe.position.x+=4.5*q;foe.position.y+=sin(q*PI)*2-q*5;foe.rotation.z=q*PI*2
        }
        if(k>=3){
          const count=k===3?s.hits.filter(hit=>u>=hit).length:0
          charge.forEach((m,i)=>{m.visible=feeding&&i>=count})
          if(feeding){
            cue='抽取  ·  '+(s.feed[1]-u).toFixed(1)+' 秒  /  '+count+' 发'
            ping.visible=true;ping.position.copy(foe.position);ping.scale.setScalar(1.62)
            if(count>0)actor.fire(foe.position.clone().add(V(0,1,0)),(u-s.hits[count-1])/.32)
          }
          for(const item of s.volleys){
            const [start,gap]=k===3?[item,0]:item
            const q=clamp((u-start)/1.12)
            if(!between(u,start-.56,start+1.12))continue
            const lock=sample(s.path,start)[0]
            const dest=deck(gap?0:lock,12)
            aim.visible=!gap;aim.position.copy(dest);aim.position.y+=.21
            if(u<start)continue
            bullets.forEach((b,i)=>{
              const spread=(i-3)*(gap?.63:.28)
              b.visible=gap?Math.abs(spread-gap*1.5)>.81:true
              b.material.color.setHex(gap?C.pink:C.mint)
              b.position.lerpVectors(foe.position,dest,q).add(V(spread*q,1+sin(PI*q),q*1.3))
            })
          }
          if(k===4){
            if(between(u,2,s.impact))cue='东柱将断  ·  '+(s.impact-u).toFixed(2)+' 秒'
            for(const [lo,hi,rx,rz] of s.rocks){
              if(!between(u,lo,hi+.25))continue
              const q=clamp((u-lo)/(hi-lo))
              aim.visible=true;aim.position.copy(deck(rx,rz));aim.position.y+=.16
              rock.visible=q>.38;rock.position.copy(aim.position);rock.position.y+=10*(1-q*q)
              rock.rotation.set(q*4,q*2,q)
            }
          }
          if(shotHead){
            cue=k===3?'打断成功  /  蛇头 ×2':'最后一枪  /  逼退巨蛇'
            const [hx,hy,hz]=spine(0)
            actor.fire(V(hx,hy+1.5,hz),v*5.6)
          }
        }
      }
    }
    return {player:hero.position.toArray(),target,distance,yaw,pitch,hp:clamp(hp),cue,detail}
  }
  update(0)
  return {group:root,update,audit:()=>auditPlan(plan)}
}

// Sampled radius checks for the proposed route, plus geometry checks for each
// authored firing line. This intentionally covers the staged path, not free play.
function auditPlan(plan){
  const a=plan.arena,loop=closedLoop(a.snakeRoute),ride=plan.tunnel
  const errors=new Set(),radius=.52
  let samples=0,minWall=Infinity,minSnake=Infinity,unsafeGates=0,maxRideOffset=0
  const total=plan.stages.reduce((d,s)=>d+s.duration,0)
  function clearance(x,z){
    let c=Math.min(a.width/2-Math.abs(x),a.length/2-Math.abs(z))
    for(const [,cx,cz] of a.cells)
      c=Math.min(c,Math.hypot(Math.max(0,Math.abs(x-cx)-a.cell/2),Math.max(0,Math.abs(z-cz)-a.cell/2)))
    return c
  }
  // Check reachability even with both shutters down, including every optional
  // junction. A cycling door must never be the only way back to the entry.
  const rows=Object.entries(a.grid.rows),cols=Object.entries(a.grid.columns)
  const anchors=new Map(),edges=[]
  for(const [i,[r,z]] of rows.entries())for(const [j,[c,x]] of cols.entries()){
    const id=r+'_'+c
    anchors.set(id,[x,z])
    if(i)edges.push([id,rows[i-1][0]+'_'+c])
    if(j)edges.push([id,r+'_'+cols[j-1][0]])
  }
  for(const [f,t] of edges){
    const [x,z]=anchors.get(f),[x2,z2]=anchors.get(t)
    for(let i=0;i<=64;i++)
      if(clearance(mix(x,x2,i/64),mix(z,z2,i/64))<a.corridor/2)errors.add('narrow_edge')
  }
  for(const g of a.gates){
    if(g.width<a.corridor||g.height<2.5||!edges.some(e=>e.includes(g.from)&&e.includes(g.to)))errors.add('bad_port')
  }
  const topology=[0,1,2,3].map(mask=>{
    const enabled=a.gates.filter((g,i)=>mask&(1<<i)),seen=new Set(['END_S_MID'])
    const open=edges.filter(e=>!a.gates.some(g=>e.includes(g.from)&&e.includes(g.to)&&!enabled.includes(g)))
    for(const id of seen)for(const [u,v] of open){
      if(u===id)seen.add(v)
      if(v===id)seen.add(u)
    }
    if(seen.size!==anchors.size)errors.add('disconnected')
    return {gates:enabled.map(g=>g.id),reached:seen.size,edges:open.length,cycles:open.length-anchors.size+1}
  })
  for(let j=0;j<=total*30;j++){
    const {s,k,u,path:[x,z]}=pose(plan,j/30)
    samples++
    if(k<2){
      const v=u+(k?plan.stages[0].beats:0),head=sample(a.snakeHead,v)[0]
      minWall=Math.min(minWall,clearance(x,z))
      if(!a.gates.some(g=>lift(g,v)*g.height>=2.5))unsafeGates++
      for(const g of a.gates){
        if(Math.abs(x-g.x)<radius+.3&&Math.abs(z-g.z)<radius+g.width/2&&lift(g,v)*g.height<2.5)errors.add('player_gate')
      }
      for(let d=0;d<=plan.serpent.spine;d+=.5){
        const [sx,sz]=loop(head-d)
        minSnake=Math.min(minSnake,Math.hypot(x-sx,z-sz)-plan.serpent.diameter/2)
        if(clearance(sx,sz)<plan.serpent.diameter/2)errors.add('snake_wall')
      }
      for(const [lo,hi,tx,tz] of a.shots)if(between(v,lo,hi)){
        const contact=Array.from({length:67},(_,d)=>d).find(d=>{
          const [px,pz]=loop(head-d)
          return Math.hypot(px-tx,pz-tz)<.55
        })
        if(contact===undefined||contact<plan.serpent.weak)errors.add('missed_weak_point')
        if(Math.abs(z-tz)>.03)errors.add('lane_alignment')
        if(a.gates.some(g=>g.z===tz&&g.x<x&&g.x>tx&&lift(g,v)<.99))errors.add('closed_firing_lane')
      }
    }else if(k===3||k===4){
      maxRideOffset=Math.max(maxRideOffset,Math.abs(x))
      if(Math.abs(x)>ride.supportX||z<ride.supportZ[0]||z>ride.supportZ[1])errors.add('outside_spine')
      for(const [,hit,rx,rz] of s.rocks||[])if(Math.abs(u-hit)<.017&&Math.hypot(x-rx,z-rz)<1.35)errors.add('rock')
    }else if(k===5&&Math.abs(x)+radius>5.7)errors.add('exit_wall')
  }
  if(minWall<radius||minSnake<radius||unsafeGates)errors.add('clearance')
  return {ok:errors.size===0,errors:[...errors],duration:total,samples,topology,unsafeGates,minWall,minSnake,maxRideOffset,
    scope:'30 Hz 预演路径，B1 玩家与蛇身、墙、门、射线，B2 脊背支撑范围、落石时点和北口净宽。'}
}
