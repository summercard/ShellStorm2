// Capture the served WebGL scene at authored beats. No writes outside EXP-02.
const {chromium}=require('playwright');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const base=process.env.HUB_URL||'http://127.0.0.1:8765';
const dir=path.join(__dirname,'proof');
fs.mkdirSync(dir,{recursive:true});
async function run(browser){
 const page=await browser.newPage({viewport:{width:1680,height:1000},deviceScaleFactor:1.25});
 const click=s=>page.click(s);
 const errors=[],images=[];
 page.on('pageerror',e=>errors.push(e.message));
 page.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
 page.setDefaultTimeout(25000);
 await page.goto(new URL('/world-hologram/index.html',base).href);
 await click('[data-stage="EXP-02"]');
 await click('#panel .hospitalLink');
 await page.waitForFunction(()=>window.ward17?.ready);
 const timeline=await page.evaluate(()=>{
  const compact=c=>({id:c.index,name:c.name,floor:c.floor,start:c.branch?null:c.start,duration:c.duration,holds:c.holds,keys:c.keys,transits:c.transits});
  return {schema:'exp02.replay.1',version:'H001',time:'seconds',source:['hospital.json','boss-plan.json','ward.js'],
    chapters:window.ward17.chapters.map(compact),branches:window.ward17.branches.map(compact)};
 });
 timeline.gateEvents=[{sec:0,action:'amber'},{sec:2.55,action:'lift_B'},{sec:3.65,action:'B_clear'},{sec:4.25,action:'lower_A'},{sec:5.4,action:'A_shut'},{sec:6.2,action:'walk'}];
 const wait=async()=>page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve()))));
 async function shot(name,title){
  await wait();
  const s=await page.evaluate(()=>window.ward17.status());
  assert(!s.playing && s.draws>0);
  const file=name+'.png';
  await page.screenshot({path:path.join(dir,file),timeout:30000});
  images.push({file,title,...s});console.log(name,title);
 }
 async function chapter(i,t=0){
  const c=timeline.chapters[i];
  await click('[data-floor="'+c.floor+'"]');
  await click('#list button[data-index="'+i+'"]');
  if(t)await page.locator('#time').fill(String(Math.round(t/c.duration*10000)));
  await wait();assert.equal(await page.evaluate(()=>window.ward17.status().index),i);
 }
 await shot('01-station','17 号护士站 · 东闸首访');
 await click('#compare');await shot('02-before','W016 · 原封墙与原陈设');
 await click('#compare');await click('#network');await shot('03-network','3F · 连通路网');
 await click('[data-view="section"]');await shot('04-section','三层剖面 · 楼梯交接');
 await chapter(3,2.1);await shot('05-call','第二次叫号 · 换向预警');
 await chapter(3,6.05);await shot('06-south','东闸关闭 · 南闸放行');
 await chapter(0,11.4);await shot('07-flash','照门 · 护士回望');
 await chapter(2,4.5);await shot('08-return','穿越观察室 · 近身预警');
 await chapter(2);await click('[data-view="front"]');await shot('09-front','南侧正视 · 护士站');
 await click('[data-floor="2"]');await shot('10-inpatient','2F · 住院双线与换道');
 await chapter(7,6.8);await shot('11-theatre','1F · 手术室封锁');
 await chapter(10,5.39);await shot('12-crossfire','断灯回廊 · 横向射击');
 await click('[data-view="top"]');await shot('13-arena','独立试战 · 六隔间全貌');
 await chapter(12,6.45);await shot('14-ride','蛇背 · 打断抽取');
 await chapter(13,3.1);await shot('15-beam','撞断东柱 · 躲开落梁');
 await chapter(14,1.84);await shot('16-exit','地下十字廊 · 反噬');
 assert.deepEqual(errors,[]);
 const write=(name,data)=>fs.writeFileSync(path.join(dir,name),JSON.stringify(data,null,2)+'\n');
 write('frames.json',images);write('timeline.json',timeline);
}
(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-unsafe-swiftshader']});
 try{await run(browser)}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
