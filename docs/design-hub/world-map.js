// ShellStorm2 main journey. Positions reference the original 733 × 1100 illustration.
const mapStages=[
{id:'P00',short:'开场 · 99层',label:[73,9.7],hot:[43,5,29,14],facts:['女性主人把枪扔给坠落的主角，留下“生存下去”。','主角直接落入远征00安全房；不再采用原来99→98→97的逐层开场。','新主角仍在概念探索期，原图中的机械兔为历史造型。'],main:['/latest.html#2-新开场邦迪零七','开场剧情设计','最新主线 · 已定框架'],other:[['#character','主角概念与候选','16 个设计方案']],pending:'主角最终造型、名字与开场镜头细化待定。'},
{id:'EXP-00',short:'CloseAI 数据库',label:[73,22.4],hot:[44,20,27,10],facts:["主线第一张正式远征：逐房从休眠设备到失控防线，最终夺权。","Boss 新版：显示器首战→主控接管→动态显示屏平台、击停悬臂枪塔→中心夺权→全枪塔齐射。","十三个空间已提出逐房过关流程，原房型与顺序不变；右侧破口接 OUT-00。"],main:["/levels/exp-00/index.html","远征00 · 3D 逐房流程演示","13空间 · 3D切角 · 可播放 · Boss四阶段"],other:[["/latest.html#exp00-rework","查看原文字设计稿","逐房玩法及确定方向"]],docs:["docs/v0.1/design/远征关卡00设计.md","docs/v0.1/design/Boss002显示器技能设计.md","docs/v0.1/design/Boss002显示器动画设计.md"],gallery:'远征00',pending:"新版地图与动态平台、枪塔接管、具体节拍和剧情待细化；未改正式关卡。"},
{id:'OUT-00',short:'断空之桥',label:[25,30.8],hot:[20,30,49,8],facts:['从数据中心的破碎办公室探索到外部平台，越过64米第一吊桥、三层错层塔楼、96米第二吊桥。','下坡无怪，战斗均在同高平面；敌人攀爬上桥、可被击落。','两座欧式尖顶屋翼之间安排屋顶战，后接无怪整备天台及阁楼入口。'],main:[DATA.bridge,'打开交互关卡图纸 · V0.6','最新图纸 · 平面 / 分层 / 高差 / 演示'],other:[['/latest.html#2026-12-22--断空之桥最新规划补充v06','阅读详细设计说明','最新主线补充']],pending:'图纸已定到 V0.6；尚非正式关卡实装。'},
{id:'EXP-03',short:'无限公馆',label:[4.5,44.7],hot:[20,37,39,13],facts:['从欧式屋顶进入西洋公馆，迷宫式探索，保持较强场景辨识度。','主线顺序在废弃医院之前，编号维持 03。','值夜管家、门锁变化及女主人转运线索只是讨论候选，不作定案。'],docs:['docs/v0.1/design/远征03房间动线重排.md','docs/v0.1/design/远征03复古公馆组件制作规范.md'],gallery:'远征03',pending:'核心剧情、新 Boss、迷宫玩法与出馆动机待定。'},
{id:'OUT-01',short:'坠楼 · 楼体滑坡',label:[61,47.5],hot:[40,46,28,12],facts:['战斗触发楼体倾斜，公馆残骸从户外斜向滑落，途中仍可战斗。','楼体逐步破碎，撞向医院并冲破数层；整段最多五分钟。','最后主角钻入钢制保险柜，随残骸砸进医院，由玩家推开柜门。'],main:['/latest.html#3-主线路线与关卡','楼体滑坡 · 主线设计','最新讨论记录'],pending:'具体落点、战斗分拍、演出和可行动平台待细化。'},
{id:'EXP-02',short:'废弃医院',label:[76,58.1],hot:[33,51,44,11],facts:['三层废弃医院，阴冷灰暗但必须看得清。','灯光重点在房间中间，墙面避免过曝，红光仅用于关键区域。','大蛇 Boss 与现有17号病区玩法已具工程设计基线。'],docs:['docs/v0.1/design/远征关卡02_最后一次叫号.md'],gallery:'远征02',other:[['#presentation','三层五套灯光实机对照','A–E 方案还未决定']],pending:'完整主线剧情、楼体滑坡落点和最终灯光待定。'},
{id:'EXP-04',short:'老百货大楼',label:[5.5,66.7],hot:[13,62,58,9],facts:['从高层进入老百货，通过挑空中庭、橱窗、扶梯及后场一路下降。','在中庭能看见下方街道，最终由百货大楼直接出到地面。','货运分拣区与移动货柜掩体玩法是备选，尚未定案。'],main:['/latest.html#3-主线路线与关卡','百货 · 主线设计','最新主线 · 主题已定'],pending:'楼层结构、剧情、完整玩法和 Boss 尚待制作。'},
{id:'OUT-03',short:'死寂街区',label:[77,73.2],hot:[15,72,66,6.3],facts:['从远征04百货大楼直接出门进入地面。','不是过场或短桥段，而是真正的户外战斗关卡。','承担室内外节奏变化，随后通往地下巨坑。'],main:['/latest.html#3-主线路线与关卡','地面街道 · 主线设计','最新主线 · 户外关卡'],pending:'街区平面、战斗、剧情目标、巨坑入口及正式名称待设计。'},
{id:'EXP-05',short:'地底深渊',label:[14,89.6],hot:[7,79,86,19],facts:['顶视角俯瞰巨坑，倒挂残楼与深层恐怖生物。','地下巨型生物向地面上涌，是末日灾变的核心；玩家一路向下。','终战以《战神3》泰坦般尺度为目标，巨兽的动作造成战场变化。'],main:['/latest.html#4-地下终章巨坑与巨型生物','地下终章 · 巨兽 Boss','最新框架 · 视觉与战斗方向'],pending:'巨兽形象、交互、多阶段关卡与结局待定。'},
{id:'OUT-02',short:'空中末班车',label:[4.1,19.3],hot:[3.8,19,19.5,8.3],facts:['废弃基地之后，进入空中电车站，登车并进行空中战斗。','作为独立户外玩法，具体插入主线的位置尚未确认。'],main:['/latest.html#5-备选与待定','空中电车 · 备选设计','独立关卡提案'],pending:'连接哪两栋楼、车厢路线、时长和具体战斗尚未确定。'}
]
// Spotlight retains the original rectangular click ranges; only the exterior is softly dimmed.
const spotShapes=Object.fromEntries(mapStages.map(s=>{const [x,y,w,h]=s.hot;return [s.id,[[x,y],[x+w,y],[x+w,y+h],[x,y+h]]] }));
function pointsFor(id){return (spotShapes[id]||[]).map(p=>p.join(',')).join(' ')}
function spotlightSvg(){
 return '<svg class="world-spotlight" aria-hidden="true" viewBox="0 0 100 100" preserveAspectRatio="none"><defs><filter id="spot-feather" x="-30%" y="-30%" width="160%" height="160%" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="0.18 0.12"/></filter><mask id="spot-mask" maskUnits="userSpaceOnUse" x="0" y="0" width="100" height="100"><rect x="0" y="0" width="100" height="100" fill="white"/><polygon id="spot-hole" points="" fill="black" filter="url(#spot-feather)"/></mask></defs><rect x="0" y="0" width="100" height="100" fill="#10151a" fill-opacity=".25" mask="url(#spot-mask)"/></svg>'
}
function mapHotButton(s){
 const pts=spotShapes[s.id],xs=pts.map(p=>p[0]),ys=pts.map(p=>p[1]),x=Math.min(...xs),y=Math.min(...ys),w=Math.max(...xs)-x,h=Math.max(...ys)-y;
 const poly=pts.map(p=>((p[0]-x)/w*100).toFixed(2)+'% '+((p[1]-y)/h*100).toFixed(2)+'%').join(',');
 return '<button tabindex="-1" class="world-hot '+(s.id===selectedMapStage?'active':'')+'" data-map-stage="'+s.id+'" aria-label="'+e(stageData(s).title)+'区域" style="left:'+x+'%;top:'+y+'%;width:'+w+'%;height:'+h+'%;clip-path:polygon('+poly+')"></button>'
}
function applySpotlight(id){
 const map=$('world-map'),hole=$('spot-hole');if(!map||!hole)return;
 if(id&&spotShapes[id]){hole.setAttribute('points',pointsFor(id));map.classList.add('spotlight-on');map.dataset.spotlight=id;map.querySelectorAll('.world-marker').forEach(b=>b.classList.toggle('spotlight-active',b.dataset.mapStage===id))}
 else{map.classList.remove('spotlight-on');delete map.dataset.spotlight;map.querySelectorAll('.world-marker').forEach(b=>b.classList.remove('spotlight-active'))}
}
const mapMarkerWidths=[17.2,24,12.5,19,15.8,19,21,15.5,17.8,16];
const mapStageById=new Map(mapStages.map((s,i)=>[s.id,{...s,index:i}]))
let selectedMapStage='P00',fitMap=false,mapMobileOpen=false;
const mainStages=mapStages.slice(0,9),mapArt='assets/world-map-hd.webp';
function stageData(s){return DATA.route.find(r=>r.id===s.id)||{id:s.id,title:s.short,desc:'空中电车的独立战斗关，插入位置待定。',status:'主题已定 / 接点待定'};}
function stageDocumentLink(doc,primary=false){
 const d=docMap.get(doc);return d?stageLink(d.href,d.title,'工程设计原文 · 旧基线',primary):''
}
function stageLink(h,t,sub,primary=false){
 const ext=/^https?:/.test(h), inside=h.startsWith('#');if(!ext&&!inside&&h.startsWith('/')){const [path,anchor]=h.split('#');h=path+'?from='+encodeURIComponent(selectedMapStage)+(anchor?'#'+anchor:'')}
 return '<a class="stage-link '+(primary?'main':'')+'" href="'+e(h)+'" '+(ext?'target="_blank" rel="noopener"':'')+(inside?' data-section="'+e(h.slice(1))+'"':'')+'><strong>'+e(t)+'</strong><small>'+e(sub)+'</small></a>'
}
function mapPanel(s){
 let r=stageData(s),i=s.index,optional=s.id==='OUT-02',out=s.id.startsWith('OUT'),next=mainStages[i+1],prev=i>0&&i<9?mainStages[i-1]:null;
 let galleries=s.gallery?DATA.galleries.filter(g=>g.available&&g.group===s.gallery&&g.status!=='历史版'):[];
 let main=s.main?stageLink(...s.main,true):stageDocumentLink(r.doc,true);
 let related=(s.docs||[]).map(p=>stageDocumentLink(p)).join('')+galleries.map(g=>stageLink(g.href,g.title,g.desc)).join('')+(s.other||[]).map(l=>stageLink(...l)).join('');
 if(!s.main)related+=stageLink('/latest.html#3-主线路线与关卡','最新主线与衔接','区别于工程原设计');
 return '<button class="map-mobile-close" data-close-map>关闭</button><header><span class="panel-step">'+e(s.id)+'</span><span class="panel-index">'+(optional?'主线接点待定':'主线 '+String(i+1).padStart(2,'0')+' / 09')+'</span></header><h2>'+e(r.title)+'</h2><span class="stage-type '+(out?'outside':'')+'">'+(optional?'室外 · 待插入':out?'室外 · 过渡 / 战斗':s.id==='P00'?'序章 · 开场表演':'远征 · 室内主关')+'</span><span class="stage-status">'+e(r.status)+'</span><p class="stage-copy">'+e(r.desc)+'</p><div class="stage-label">进入设计文档</div>'+main+'<div class="stage-label">关卡设计要点</div>'+s.facts.map(f=>'<p class="stage-fact">'+e(f)+'</p>').join('')+(related?'<div class="stage-label">相关图纸 / 文档</div>'+related:'')+'<div class="stage-label">尚待补齐</div><p class="stage-copy">'+e(s.pending)+'</p><div class="stage-nav"><button '+(!prev?'disabled':'data-map-jump="'+prev.id+'"')+'>上一段'+(prev?' · '+e(prev.short):'')+'</button><button '+(!next?'disabled':'data-map-jump="'+next.id+'"')+'>下一段'+(next?' · '+e(next.short):'')+'</button></div><div class="map-context"><span>主路线只按已确认顺序；空中电车单独保留。</span><a href="/latest.html">完整主线框架</a></div>'
}
function mapStageButton(s,i){
 const r=stageData(s), optional=s.id==='OUT-02',out=s.id.startsWith('OUT');
 return '<button class="world-marker '+(optional?'optional ':out?'outside ':'')+(s.id===selectedMapStage?'active':'')+'" style="left:'+s.label[0]+'%;top:'+s.label[1]+'%;width:'+mapMarkerWidths[i]+'%;max-width:'+Math.min(mapMarkerWidths[i]+2,98-s.label[0])+'%" data-map-stage="'+s.id+'" aria-label="'+e((optional?'待定接点：':'第'+(i+1)+'段：')+r.title)+'" aria-pressed="'+(s.id===selectedMapStage)+'"><span class="mark-num">'+(optional?'?':String(i+1).padStart(2,'0'))+'</span><span class="mark-text"><span class="mark-id">'+e(s.id)+'</span><span class="mark-title">'+e(s.short)+'</span></span></button>'
}
function journeyHome(){
 return '<div class="map-intro"><div><p>INTERACTIVE WORLD MAP · 主线旅程</p><h1>从九十九层，直到深渊。</h1><p class="subline">沿金色路线向下探索。悬停聚焦场景，点击建筑或标记可阅读对应设计。</p></div><div class="view-tools"><button class="map-control '+(!fitMap?'active':'')+'" data-map-fit="false">探索视图</button><button class="map-control '+(fitMap?'active':'')+'" data-map-fit="true">全图</button><a class="map-control" href="/latest.html">主线总纲</a></div></div><div class="map-layout"><div class="world-scroll '+(fitMap?'fit':'')+'"><div class="world-map" id="world-map"><img src="'+mapArt+'" alt="完整城市剖面：从九十九层经数据中心、高空废墟、公馆、医院、百货、街区到地下巨坑" width="2100" height="3150" fetchpriority="high">'+spotlightSvg()+mapStages.map(mapHotButton).join('')+mapStages.map(mapStageButton).join('')+'</div><div class="map-caption">世界观原图作为导航底图，角色造型是历史版本；实际关卡内容以右侧最新设计与工程原文为准。黄色：主线；青色编号：室外；虚线：待定接点。</div></div><aside class="map-panel '+(mapMobileOpen?'mobile-open':'')+'" id="map-panel" aria-label="当前关卡设计">'+mapPanel(mapStageById.get(selectedMapStage))+'</aside></div><div class="map-footer"><span>主线路线优先 · 约 10 小时首次通关 · 室外时长约为室内三成</span><button data-section="catalog">所有资料与文档索引（129 份）</button></div>'
}
function chooseMapStage(id,{jump=false,updateHash=true,openMobile=true}={}){
 const s=mapStageById.get(id);if(!s)return;selectedMapStage=id;mapMobileOpen=openMobile;
 document.querySelectorAll('[data-map-stage]').forEach(b=>{const active=b.dataset.mapStage===id;b.classList.toggle('active',active);if(b.classList.contains('world-marker'))b.setAttribute('aria-pressed',String(active))});
 let p=$('map-panel');if(p){p.innerHTML=mapPanel(s);p.classList.toggle('mobile-open',mapMobileOpen);p.scrollTop=0;bindMapPanel()}
 if(updateHash)history.replaceState(null,'','#stage-'+id);
 if(jump){const b=document.querySelector('.world-marker[data-map-stage="'+id+'"]');if(b)b.scrollIntoView({block:'center',behavior:'smooth'})}
}
function bindMapPanel(){
 document.querySelectorAll('[data-map-jump]').forEach(b=>b.onclick=()=>chooseMapStage(b.dataset.mapJump,{jump:true}));
 document.querySelectorAll('[data-close-map]').forEach(b=>b.onclick=()=>{mapMobileOpen=false;$('map-panel')?.classList.remove('mobile-open')});
 document.querySelectorAll('#map-panel [data-section]').forEach(b=>b.onclick=ev=>{ev.preventDefault();go(b.dataset.section)})
}
function bindMap(){
 const map=$('world-map'); document.querySelectorAll('[data-map-stage]').forEach(b=>{b.onclick=()=>chooseMapStage(b.dataset.mapStage);b.addEventListener('pointerenter',ev=>{if(ev.pointerType!=='touch')applySpotlight(b.dataset.mapStage)});b.addEventListener('pointerleave',ev=>{if(ev.pointerType!=='touch'&&!ev.relatedTarget?.closest?.('[data-map-stage]'))applySpotlight(null)});b.addEventListener('focus',()=>{if(b.matches(':focus-visible'))applySpotlight(b.dataset.mapStage)});b.addEventListener('blur',()=>applySpotlight(null))});if(map){map.addEventListener('pointerleave',()=>applySpotlight(null));map.addEventListener('pointermove',ev=>{if(ev.pointerType!=='touch'&&!ev.target.closest('[data-map-stage]')&&map.classList.contains('spotlight-on'))applySpotlight(null)})}
 document.querySelectorAll('[data-map-fit]').forEach(b=>b.onclick=()=>{fitMap=b.dataset.mapFit==='true';document.querySelector('.world-scroll')?.classList.toggle('fit',fitMap);document.querySelectorAll('[data-map-fit]').forEach(x=>x.classList.toggle('active',x===b));if(fitMap)window.scrollTo({top:0,behavior:'smooth'})});
 bindMapPanel();
}
