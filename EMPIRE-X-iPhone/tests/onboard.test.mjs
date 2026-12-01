// Phase 2.2 / A — first 5 minutes: country picker, guided tour, first goal, offline banner (real Chrome)
process.argv[3]='lib';
const {port,b}=await import('./browser.test.mjs');
import path from 'path';import {fileURLToPath} from 'url';
const here=path.dirname(fileURLToPath(import.meta.url));const file='file://'+path.resolve(here,'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const C='#cloudov ',base=`http://localhost:${port}`,CFG=`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"anon",GOOGLE:false};`;

// ---------- country picker (cloud build, mock backend) ----------
for(const w of [360,1440]){
 const ctx=await b.newContext({viewport:{width:w,height:w<1000?780:900},serviceWorkers:'block'});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:CFG}));const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
 await p.goto(base+'/');await p.waitForSelector(C+'#sw');await p.click(C+'#sw');await p.fill(C+'#em',`ob${w}_${Date.now()}@x.com`);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','بداية');await p.click(C+'#go');
 await p.waitForSelector(C+'.pick',{timeout:20000});ok(await p.$(C+'.xp-rec')!==null,`@${w} recommended server badge`);
 await p.click(C+'.pick');await p.waitForSelector(C+'#cg .xp-pk');
 const n=await p.$$eval(C+'#cg .xp-pk',e=>e.length);ok(n===175,`@${w} 175 country cards (${n})`);
 ok(await p.evaluate(()=>document.querySelector('#cloudov').scrollWidth<=innerWidth),`@${w} no horizontal scroll`);
 await p.click(C+'.xp-chip[data-r="gulf"]');const gulf=(await p.$$eval(C+'#cg .xp-pk',e=>e.map(x=>x.dataset.c))).sort().join();const gx=await p.evaluate(()=>{const R='sa ae kw qa bh om ye'.split(' ');return [...document.querySelectorAll('#cloudov #cs option')].map(o=>o.value).filter(c=>R.includes(c)).sort().join()});ok(gulf===gx&&gulf.length>10,'gulf filter '+gulf);
 await p.click(C+'.xp-chip[data-r=""]');await p.fill(C+'#cq','طوكيو');ok((await p.$$eval(C+'#cg .xp-pk',e=>e.map(x=>x.dataset.c))).join()==='jp','search by capital');
 await p.fill(C+'#cq','مصر');ok((await p.$$eval(C+'#cg .xp-pk',e=>e.map(x=>x.dataset.c))).join()==='eg','search by name');
 await p.click(C+'#cg .xp-pk[data-c="eg"]');ok(await p.$eval(C+'#cs',e=>e.value)==='eg','card click sets the submitted value');
 ok(/القاهرة/.test(await p.$eval(C+'#csel',e=>e.innerText)),'selection summary shows capital');
 await p.fill(C+'#cq','');await p.click(C+'#cg .xp-cm[data-m="sa"]');await p.click(C+'#cg .xp-cm[data-m="de"]');
 const cmp=await p.$eval(C+'#cmpb',e=>e.innerText);ok(/مقارنة الدول/.test(cmp)&&/الرياض/.test(cmp)&&/برلين/.test(cmp)&&/التخصص التجاري/.test(cmp),'comparison table');
 ok(/وصفية/.test(cmp),'comparison states it is descriptive');
 const pickC=await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].filter(o=>!o.disabled&&o.value!='eg').slice(-1)[0].value);await p.selectOption(C+'#cs',pickC);ok(await p.$eval(C+'#cg .xp-c.on .xp-pk',e=>e.dataset.c)===pickC,'select ↔ cards in sync');
 await p.click(C+'#jn');await p.waitForFunction(()=>typeof S=='object'&&S&&S.res&&document.getElementById('nm'),null,{timeout:30000});
 ok(await p.evaluate(()=>window.__cloud&&__cloud.country)===pickC,'joined with the chosen country');
 // shell must be live in the cloud build (game script starts after join)
 await p.waitForTimeout(1600);ok(await p.evaluate(()=>!!document.querySelector('#main .mv')&&document.querySelectorAll('#nav button,#side .ux-sec').length>=5),'shell active after join');
 ok(await p.evaluate(()=>!!document.getElementById('coach')),'new player sees the guided tour');
 ok(!errs.length,`@${w} no page errors: `+errs.join('|'));await ctx.close()}

// ---------- tour + first goal + offline (standalone build) ----------
const ctx=await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block',hasTouch:true});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'sa',name:'T',server:'x'}});await p.goto(file);await p.waitForTimeout(2400);
ok(await p.evaluate(()=>!!document.getElementById('coach')&&/مركز القيادة/.test(document.querySelector('#coach h3').textContent)),'tour opens for a new player');
const res0=await p.evaluate(()=>JSON.stringify(S.res));
await p.click('#coach .cx-pri');await p.click('#coach .cx-pri');
ok(await p.evaluate(()=>S.tutStep===2&&getComputedStyle(document.querySelector('#coach .cx-ring')).display=='block'),'tour step 3 spotlights a real element');
await p.waitForTimeout(300);const ring=await p.evaluate(()=>{const r=document.querySelector('#coach .cx-ring').getBoundingClientRect(),g=document.querySelector('.ux-goal').getBoundingClientRect();return [Math.round(r.top-g.top),Math.round(r.height-g.height)]});ok(Math.abs(ring[0]+6)<=8&&Math.abs(ring[1]-12)<=8,'ring matches the goal card '+ring);
// resume after reload mid-tour
await p.evaluate(()=>save());await p.reload();await p.waitForTimeout(2600);
ok(await p.evaluate(()=>!!document.getElementById('coach')&&S.tutStep===2),'tour resumes where it stopped');
await p.click('#coach .cx-skip');ok(await p.evaluate(()=>!document.getElementById('coach')&&S.tutDone===1),'skip closes and marks done');
await p.reload();await p.waitForTimeout(2400);ok(await p.evaluate(()=>!document.getElementById('coach')),'no tour after skip');
await p.evaluate(()=>{S.tab='set';nav();view()});await p.click('text=إعادة الجولة التعريفية');ok(await p.evaluate(()=>!!document.getElementById('coach')&&S.tutStep===0),'restart from settings');
for(let i=0;i<5;i++)await p.click('#coach .cx-pri');ok(await p.evaluate(()=>!document.getElementById('coach')&&S.tutDone===1),'finishing the tour');
// first goal
await p.evaluate(()=>{S.tab='state';nav();view()});ok(await p.evaluate(()=>/هدفك الأول/.test(document.getElementById('main').innerText)&&!!document.querySelector('.ux-hero')),'goal card + national banner on dashboard');
ok(await p.evaluate(()=>/المملكة العربية السعودية/.test(document.querySelector('.ux-hero').innerText)&&/الترتيب العالمي/.test(document.querySelector('.ux-hero').innerText)),'banner shows country and world rank');
await p.click('.ux-goal .ux-step.cur button');ok(await p.evaluate(()=>S.tab==='city'),'step 1 opens the city');
const before=await p.evaluate(()=>JSON.stringify({g:S.res.gold}));
await p.evaluate(()=>{S.res.gold=1e6;S.res.wood=1e6;S.res.stone=1e6;S.res.iron=1e6;S.res.food=1e6;up('farm')});await p.waitForTimeout(1700);
ok(await p.evaluate(()=>UXO.goal().st[0]===true),'build detected');ok(/أنجزت/.test(await p.evaluate(()=>document.getElementById('toast').textContent)),'clear result feedback after a step');
await p.evaluate(()=>{if(!(S.dec||[]).length)decTick&&decTick();S.dec=S.dec&&S.dec.length?S.dec:[{id:DEC[0].id,ts:Date.now()}];const sc=decOf(S.dec[0].id);const oi=sc.opts.findIndex(o=>can(o.c));decide(0,oi<0?0:oi)});await p.waitForTimeout(1700);
ok(await p.evaluate(()=>UXO.goal().st[1]===true),'decision detected');
ok(await p.evaluate(()=>/ما تغيّر فعلًا الآن/.test(document.getElementById('mod').innerText)),'decision result shown');await p.evaluate(()=>closeM());
await p.evaluate(()=>{S.st.on=(S.m.base.on||0)+200;claim('e')});await p.waitForTimeout(1700);
ok(await p.evaluate(()=>UXO.goal().n===3&&!!S.onb.done),'goal completes');ok(await p.evaluate(()=>!document.getElementById('mod').innerHTML),'completion does not interrupt with a modal');
await p.evaluate(()=>{S.tab='state';nav();view()});ok(await p.evaluate(()=>/أحسنت/.test(document.getElementById('main').innerText)&&/هدفك التالي/.test(document.getElementById('main').innerText)),'completion card names the next goal');await p.click('.ux-done .ux-link');
ok(await p.evaluate(()=>/الهدف الحالي: النمو الأول/.test(document.getElementById('main').innerText)&&!document.querySelector('.ux-done')),'after acknowledgement the next goal is shown');
// goal chain 15 → 30 → 60 min, driven only by real state
await p.evaluate(()=>{if(!window.__TT){window.__TT=[];const t0=window.toast;window.toast=function(m){__TT.push(String(m));return t0.apply(this,arguments)}}});
const stg=async(fn,ms=1700)=>{await p.evaluate(()=>{__TT.length=0});await p.evaluate(fn);await p.waitForTimeout(ms);return p.evaluate(()=>({stg:S.onb.stg,toast:__TT.join(' | ')}))};
let g=await stg(()=>{S.res.gold=1e6;['food','wood','stone','iron'].forEach(k=>S.res[k]=40000);S.lv.hq=2;S.lv.farm=Math.max(S.lv.farm,4);S.lv.home=Math.max(S.lv.home||0,2)});
ok(g.stg===1&&/أنجزت/.test(g.toast),'stage 1 steps advance with toasts '+JSON.stringify(g));
g=await stg(()=>{for(let k=0;k<3;k++){if(!(S.dec||[]).length)S.dec=[{id:DEC[k].id,ts:Date.now()}];const sc=decOf(S.dec[0].id),oi=sc.opts.findIndex(o=>can(o.c));decide(0,oi<0?0:oi);closeM()}});
ok(g.stg===2&&/توسيع الدولة/.test(g.toast),'stage 1 → 2 after level 3, HQ 2, three decisions '+JSON.stringify(g));
g=await stg(()=>{S.lv.lab=Math.max(S.lv.lab||0,1);S.res.rp=5000;const x=RSCH[0];doRsc(x.k);S.res.food=40000;sellX('food');Object.keys(S.lv).forEach(k=>{if(k!='hq')S.lv[k]=Math.max(S.lv[k],3)})});
ok(g.stg===3&&/اختر مسارك/.test(g.toast),'stage 2 → 3 after level 5, research, market trade '+JSON.stringify(g));
g=await stg(()=>{Object.keys(S.lv).forEach(k=>{S.lv[k]=Math.max(S.lv[k],5)});S.army.inf=(S.army.inf||0)+40});
ok(g.stg===4,'stage 3 complete via the military path '+JSON.stringify(g));
await p.evaluate(()=>{S.tab='state';nav();view()});ok(await p.evaluate(()=>/أهدافك اليومية والأسبوعية/.test(document.getElementById('main').innerText)),'after the chain: daily/weekly goals card');
// offline banner
await ctx.setOffline(true);await p.waitForTimeout(150);ok(await p.evaluate(()=>/غير متصل/.test((document.getElementById('netb')||{}).textContent||'')),'offline banner');
await ctx.setOffline(false);await p.waitForTimeout(150);ok(await p.evaluate(()=>/عاد الاتصال/.test((document.getElementById('netb')||{}).textContent||'')),'reconnect message');
await p.waitForTimeout(2700);ok(await p.evaluate(()=>!document.getElementById('netb')),'banner clears');
ok(!errs.length,'no page errors: '+errs.join('|'));
await ctx.close();await b.close();console.log(`ONBOARD: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
