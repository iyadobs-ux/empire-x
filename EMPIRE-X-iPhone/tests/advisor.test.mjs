// Phase 2.2 / B — advisor, unified decision card, decision result, dashboard folding (real Chrome)
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import {fileURLToPath} from 'url';
const url='file://'+path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
for(const w of [390,1440]){
const p=await (await b.newContext({viewport:{width:w,height:w<1000?844:900},serviceWorkers:'block',hasTouch:w<1000})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'sa',name:'T',server:'x'}});await p.goto(url);await p.waitForTimeout(2300);
await p.evaluate(()=>{UXO.skip();S.onb={done:1,cel:1};S.tab='state';nav();view()});

// advisor renders, max 1 primary + 2 secondary, and does not change state by itself
const snap=()=>p.evaluate(()=>JSON.stringify([S.lv,S.q,S.dec,S.decH,S.army,S.res.gold>0]));
const s0=await snap();await p.evaluate(()=>{for(let i=0;i<5;i++)view()});ok(await snap()===s0,`@${w} advisor never acts on its own`);
const a=await p.evaluate(()=>({p:document.querySelectorAll('.ux-adv .ux-adv-p').length,s:document.querySelectorAll('.ux-adv .ux-adv-r').length,n:UXA.list().length}));
ok(a.p===1&&a.s<=2,`@${w} one priority + at most two suggestions `+JSON.stringify(a));
// a resource running out becomes the critical priority, with numbers from the game
const r=await p.evaluate(()=>{S.army.inf=(S.army.inf||0)+4000;S.res.food=200;const x=UXA.list()[0];const buy=Math.ceil(mpr('food')*(1+spr())*1000);return{id:x.id,lv:x.lv,chip:JSON.stringify(x.chips),buy,rate:rate().food}});
ok(r.rate<0&&r.id==='run_food'&&r.lv==='crit','running-out food is the top priority '+JSON.stringify(r));ok(r.chip.includes(r.buy.toLocaleString('en-US')),'buy cost equals the market formula');
const g0=await p.evaluate(()=>{S.res.gold=1e6;const g=S.res.gold;buyX('food');return g-S.res.gold});ok(g0===r.buy,'shown cost = actual cost '+g0+' vs '+r.buy);
await p.evaluate(()=>{S.army.inf-=4000;S.res.food=5000;view()});
ok(await p.evaluate(()=>{S.res.food=400;const x=UXA.list().find(x=>x.id=='food_sat');S.res.food=5000;return x&&/25/.test(x.t+x.why)}),'food below 500 → satisfaction warning (25 points, from satV)');
// links go to the right screen
await p.evaluate(()=>{S.tab='state';nav();view()});const pid=await p.evaluate(()=>document.querySelector('.ux-adv .ux-adv-p').dataset.id);await p.click('.ux-adv .ux-adv-go');
const exp={dec:'dec',mis:'mis',build:'city',unrest:'pres'};const tab=await p.evaluate(()=>S.tab);ok(!exp[pid]||exp[pid]===tab,`primary link ${pid} → ${tab}`);
// expired-first decision and the 5-decision cap message
await p.evaluate(()=>{S.dec=[];for(let i=0;i<5;i++)S.dec.push({id:DEC[i].id,ts:Date.now()-(i==3?11*3600e3:0)});view()});
const d=await p.evaluate(()=>UXA.list().find(x=>x.id=='dec'));ok(d&&d.lv==='crit'&&/5 قرارات/.test(d.t)&&/الحد الأقصى 5/.test(d.why),'decision item: soonest expiry + cap note');

// unified decision card
await p.evaluate(()=>{S.tab='dec';nav();view()});
const dc=await p.evaluate(()=>{const cards=[...document.querySelectorAll('.ux-dc')];const q=S.dec[0],sc=decOf(q.id);return{n:cards.length,first:sc.opts.length,labels:['التكلفة','المدة','الأثر على'].every(l=>cards[0].innerText.includes(l)),cond:cards.every(c=>/الشروط متوفرة|ينقصك/.test(c.innerText))}});
ok(dc.n>=dc.first&&dc.labels&&dc.cond,'every option shows cost, duration, area, conditions '+JSON.stringify(dc));
// benefit/risk text comes from the effect definition (no invented effects)
const fx=await p.evaluate(()=>{let bad=[];S.dec.forEach((q,i)=>{const sc=decOf(q.id);sc.opts.forEach((o,oi)=>{const el=document.querySelectorAll('.ux-dec')[i].querySelectorAll('.ux-dc')[oi];const t=el.innerText;if(o.fx.sat&&!t.includes(Math.abs(o.fx.sat)+'%'))bad.push(q.id+':'+oi+' sat');if(o.fx.res)Object.keys(o.fx.res).forEach(k=>{if(!t.includes(nf(Math.abs(o.fx.res[k]))))bad.push(q.id+':'+oi+' res '+k)})})});return bad});
ok(!fx.length,'card values match the effect data '+fx.slice(0,5));
// insufficient resources: no change, clear message
const no=await p.evaluate(()=>{S.res.gold=0;S.res.food=0;S.res.wood=0;S.res.stone=0;S.res.iron=0;S.res.oil=0;S.res.meds=0;S.res.fuel=0;view();const i=S.dec.findIndex(q=>decOf(q.id).opts.some(o=>!can(o.c)));if(i<0)return null;const oi=decOf(S.dec[i].id).opts.findIndex(o=>!can(o.c)),n=S.dec.length,h=(S.decH||[]).length;decide(i,oi);return{same:S.dec.length==n&&(S.decH||[]).length==h,t:document.getElementById('toast').textContent}});
ok(no===null||(no.same&&/ينقصك/.test(no.t)),'unaffordable option does nothing and says what is missing '+JSON.stringify(no));
// result after deciding
const res=await p.evaluate(()=>{S.res.gold=1e6;['food','wood','stone','iron','oil','meds','fuel'].forEach(k=>S.res[k]=40000);view();const sc=decOf(S.dec[0].id),oi=sc.opts.findIndex(o=>can(o.c));const h=(S.decH||[]).length;decide(0,oi);return{h:(S.decH||[]).length-h,t:sc.opts[oi].t}});
await p.waitForTimeout(80);ok(res.h===1,'decision applied once');ok(await p.evaluate(t=>{const m=document.getElementById('mod').innerText;return /ما تغيّر فعلًا الآن/.test(m)&&m.includes(t)},res.t),'result shown with the chosen option');
await p.evaluate(()=>closeM());

// non-tradable resources: no NaN gold, no misleading sell tip
ok(await p.evaluate(()=>{const g=S.res.gold;['power','water','rp','labor','gold'].forEach(k=>{S.res[k]=Math.max(S.res[k],5000);sellX(k);buyX(k)});return Number.isFinite(S.res.gold)&&S.res.gold===g}),'sell/buy of non-tradable resources refused, gold stays valid');
ok(await p.evaluate(()=>{S.res.power=capv();S.res.water=capv();const L=UXA.list().filter(x=>/^full_(power|water)/.test(x.id));return L.every(x=>!JSON.stringify(x.chips).includes('NaN')&&x.go==='city')}),'full non-tradable storage: no sell figure, links to the city');
// confirm / back before executing
const cf=await p.evaluate(()=>{S.res.gold=1e6;['food','wood','stone','iron','oil','meds','fuel'].forEach(k=>S.res[k]=40000);if(!(S.dec||[]).length)S.dec=[{id:DEC[1].id,ts:Date.now()}];S.tab='dec';nav();view();const h=(S.decH||[]).length;const b=[...document.querySelectorAll('.ux-dc button')].find(x=>!x.hasAttribute('aria-disabled'));b.click();const m=document.getElementById('mod').innerText;const back=[...document.querySelectorAll('#mod button')].find(x=>x.textContent.includes('تراجع'));back.click();const afterBack=(S.decH||[]).length==h&&!document.getElementById('mod').innerHTML;
 [...document.querySelectorAll('.ux-dc button')].find(x=>!x.hasAttribute('aria-disabled')).click();[...document.querySelectorAll('#mod button')].find(x=>x.textContent.includes('تأكيد')).click();return{sheet:/تأكيد القرار/.test(m)&&/التكلفة/.test(m),afterBack,applied:(S.decH||[]).length==h+1}});
ok(cf.sheet&&cf.afterBack&&cf.applied,'confirm sheet: back does nothing, confirm applies '+JSON.stringify(cf));await p.waitForTimeout(60);await p.evaluate(()=>closeM());
// state status: indicators needing attention, projects in progress, threats
const st=await p.evaluate(()=>{S.res.gold=1e6;up('farm');S.tab='state';nav();view();const c=document.querySelector('.ux-status');return c&&{t:c.innerText,proj:/المزرعة/.test(c.innerText),labels:['مؤشرات تحتاج تدخلك','مشاريع قيد التنفيذ','التهديدات'].every(l=>c.innerText.includes(l))}});
ok(st&&st.labels&&st.proj,'state status card with projects/threats/indicators');
// dashboard folding (essentials visible, details folded) — rank screen unaffected
await p.evaluate(()=>{S.tab='state';nav();view()});
const f=await p.evaluate(()=>({folds:[...document.querySelectorAll('#main details.ux-fold summary')].map(s=>s.textContent),open:[...document.querySelectorAll('#main details.ux-fold')].some(d=>d.open)}));
ok(f.folds.some(t=>/مسارات الفوز/.test(t))&&f.folds.some(t=>/الأخبار/.test(t))&&!f.open,'secondary cards folded '+JSON.stringify(f));
ok(await p.evaluate(()=>{S.tab='rank';nav();view();return !!document.querySelector('#main .card h3')&&/مسارات الفوز/.test(document.getElementById('main').innerText)&&!document.querySelector('#main details.ux-fold')}),'rank screen keeps the full view');
ok(await p.evaluate(()=>{S.tab='state';nav();view();const a=document.querySelector('.ux-adv'),h=document.querySelector('.ux-hero');return a&&h&&(h.compareDocumentPosition(a)&Node.DOCUMENT_POSITION_FOLLOWING)}),'advisor right after the national banner');
ok(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),`@${w} no horizontal scroll`);
ok(!errs.length,`@${w} no page errors: `+errs.join('|'));await p.context().close()}
await b.close();console.log(`ADVISOR: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
