// Phase 2.2 / C — missions tabs, cosmetic achievements, governor level, notification priority, return report (real Chrome)
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import {fileURLToPath} from 'url';
const url='file://'+path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const ctx=await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'sa',name:'T',server:'x'}});await p.goto(url);await p.waitForTimeout(2300);
await p.evaluate(()=>{UXO.skip();S.onb={done:1,cel:1,t0:1,lv0:0,d0:0,m0:0,hide:1,hide2:1};window.__TT=[];const t0=window.toast;window.toast=function(m){__TT.push(String(m));return t0.apply(this,arguments)}});

// missions: one screen, 5 tabs, claim works and only once (also after reload)
const m=await p.evaluate(()=>{S.st.on=(S.m.base.on||0)+200;S.tab='mis';S.misTab='d';nav();view();const tabs=[...document.querySelectorAll('#main .ux-tabs .ux-chip')].map(x=>x.textContent);const badge=document.querySelector('#main .ux-tabs .ux-chip i');const g0=S.res.gold;claim('e');const g1=S.res.gold;claim('e');return{tabs,badge:badge&&badge.textContent,gain:g1-g0,second:S.res.gold-g1}});
ok(m.tabs.length===5&&/يومية/.test(m.tabs[0])&&/الإنجازات/.test(m.tabs[3])&&/مستوى الحاكم/.test(m.tabs[4]),'five tabs '+m.tabs);ok(+m.badge>=1,'claimable count badge');ok(m.gain===200&&m.second===0,'reward once '+JSON.stringify(m));
for(const t of['w','m'])ok(await p.evaluate(t=>{S.misTab=t;view();return document.querySelectorAll('#main .card .bar').length>0},t),'tab '+t+' lists its missions');
await p.evaluate(()=>save());await p.reload();await p.waitForTimeout(2300);ok(await p.evaluate(()=>{const g=S.res.gold;claim('e');return S.res.gold===g&&!!S.m.cl.e}),'claimed state survives reload — no second reward');
await p.evaluate(()=>{window.__TT=[];const t0=window.toast;window.toast=function(m){__TT.push(String(m));return t0.apply(this,arguments)}});

// achievements: cosmetic, unlock once, persist, no resource change
const a=await p.evaluate(()=>new Promise(r=>{const res=JSON.stringify(S.res);S.st.up=(S.st.up||0)+60;setTimeout(()=>{const t1=__TT.filter(x=>/إنجاز جديد/.test(x)).length;const rs=JSON.stringify(S.res);S.st.rs=(S.st.rs||0)+5;UXP.check();UXP.check();const t2=__TT.filter(x=>/إنجاز جديد/.test(x)).length;r({tier:S.ach.build,t1,t2:t2-1,res:JSON.stringify(S.res)===rs})},5600)}));
ok(a.tier===1&&a.t1>=1&&a.t2===a.t1,'achievement tier unlocks once with a toast '+JSON.stringify(a));ok(a.res,'achievements change no resource');
ok(await p.evaluate(()=>{S.misTab='a';S.tab='mis';view();return /حصلت على/.test(document.getElementById('main').innerText)&&document.querySelectorAll('.ux-ach-c').length===UXP.ach.length}),'achievements tab lists all');
// governor level explanation = kl() formula
const l=await p.evaluate(()=>{S.misTab='l';view();const t=document.getElementById('main').innerText,sum=Object.values(S.lv).reduce((a,b)=>a+b,0),prov=Object.keys(S.own).length;return{t,ok:t.includes('('+sum+')')&&t.includes('('+prov+')')&&t.includes(String(kl()))}});
ok(l.ok,'level tab shows the real formula inputs');
// level prediction: performing the suggested number of upgrades reaches the next level
const lp=await p.evaluate(()=>{const lv=kl(),n=+((document.getElementById('main').innerText.match(/نحو (\d+) ترقية/)||[])[1]||0);const k=Object.keys(S.lv);for(let i=0;i<n;i++)S.lv[k[i%k.length]]++;return{lv,n,after:kl()}});
ok(lp.n>0&&lp.after===lp.lv+1,'suggested upgrades reach the next level exactly '+JSON.stringify(lp));

// notifications: priorities, filter, de-duplication of near-identical repeats
const n=await p.evaluate(()=>{S.notes=[];notify('⚠️ مخزون 🌾 سينفد خلال 00:10:00',0,'eco','eco');notify('⚠️ مخزون 🌾 سينفد خلال 00:09:12',0,'eco','eco');notify('🏗️ اكتمل بناء المزرعة',0,'build','city');notify('📰 خبر عابر',0,'event','');S.tab='notes';S.np='all';nav();view();const t=document.getElementById('main').innerText;S.np='crit';view();const c=document.querySelectorAll('.ux-note').length;return{len:S.notes.length,crit:/يحتاج انتباهك/.test(t),c,p:S.notes.map(x=>UXP.prio(x))}});
ok(n.len===3,'near-identical repeat merged within an hour '+n.len);ok(n.crit&&n.c===1,'critical first and filter works '+JSON.stringify(n));ok(n.p.join()==='info,imp,crit','classification '+n.p);

// return report: "start here" with advisor items that navigate
await p.evaluate(()=>{S.last=Date.now()-3*3600e3;S.tutDone=1;localStorage.setItem('wk2',JSON.stringify(S))});await p.reload();await p.waitForTimeout(3600);
const r=await p.evaluate(()=>{const m=document.getElementById('mod');return{has:/مرحبًا بعودتك/.test(m.innerText),start:!!m.querySelector('.ux-start'),items:m.querySelectorAll('.ux-start .ux-adv-r').length}});
ok(r.has&&r.start&&r.items>=1&&r.items<=3,'return report has "start here" (1–3 actions) '+JSON.stringify(r));
if(r.items){const go=await p.evaluate(()=>UXA.list()[0].go);await p.click('#mod .ux-start .ux-adv-r');ok(await p.evaluate(g=>!document.getElementById('mod').innerHTML&&S.tab===g,go),'start-here item closes the report and opens '+go)}
ok(!errs.length,'no page errors '+errs.join('|'));await b.close();console.log(`PROGRESS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
