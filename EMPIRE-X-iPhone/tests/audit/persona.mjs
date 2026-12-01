// Simulated play sessions (fake clock) per persona; local mode; game functions as a player would trigger them.
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');import fs from 'fs';
const SRC=new URL('../../src/game.html',import.meta.url).href;
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});const R={};
const POL={
 new:`()=>{let a=0;const g=UXO.goal();if(!g.st[0]){const k=['farm','hq','home'].find(k=>!S.q[k]&&can(ucost(k)));if(k){up(k);a++}}if(!g.st[1]&&(S.dec||[]).length){const sc=decOf(S.dec[0].id),oi=sc.opts.findIndex(o=>can(o.c));if(oi>=0){decide(0,oi);a++}}if(!g.st[2]){const x=MIS.find(q=>!S.m.cl[q.id]&&(S.st[q.k]-S.m.base[q.k])>=q.n);if(x){claim(x.id);a++}}return a}`,
 eco:`()=>{let a=0;const ks=Object.keys(B).filter(k=>B[k].rate||['hq','store','market','bank'].includes(k)).filter(k=>!S.q[k]&&Object.keys(S.q).length<2&&(k=='hq'||S.lv[k]<=S.lv.hq)).sort((x,y)=>{const cx=ucost(x),cy=ucost(y);return Object.values(cx).reduce((s,v)=>s+v,0)-Object.values(cy).reduce((s,v)=>s+v,0)});let did=false;for(const k of ks){if(can(ucost(k))){up(k);a++;did=true;break}}
  // fixed: when producers have caught up with the HQ, upgrade the HQ (it gates every other upgrade)
  if(!did&&!S.q.hq&&Object.keys(S.q).length<2&&can(ucost('hq'))&&Object.keys(B).filter(k=>B[k].rate).every(k=>S.lv[k]>=S.lv.hq)){up('hq');a++}
  for(const k of Object.keys(S.res)){if(['gold','rp','labor'].includes(k))continue;if(S.res[k]>capv()*0.8){try{sellX(k);a++}catch(e){}}}
  const f=FAC.filter(f=>kl()>=f.kl&&fL(f.id)<10&&!((S.fb[f.id]||0)>Date.now())).find(f=>can(facCost(f)));if(f){facBuild(f.id);a++}
  for(let i=(S.dec||[]).length-1;i>=0;i--){const sc=decOf(S.dec[i].id);if(!sc)continue;const oi=sc.opts.findIndex(o=>can(o.c)&&/ذهب|دخل|اقتصاد/.test(descFx(o.fx)));const j=oi>=0?oi:sc.opts.findIndex(o=>can(o.c));if(j>=0){decide(i,j);a++}}return a}`,
 mil:`()=>{let a=0;['bar','hq','wall','farm'].forEach(k=>{if(B[k]&&!S.q[k]&&Object.keys(S.q).length<2&&(k=='hq'||S.lv[k]<=S.lv.hq)&&can(ucost(k))){up(k);a++}});
  S.tab='army';view();Object.keys(U).forEach(k=>{const el=document.getElementById('q'+k);if(el&&REQ[k]&&REQ[k].ok()){el.value=5;const g0=JSON.stringify(S.army);try{train(k)}catch(e){}if(JSON.stringify(S.army)!=g0)a++}});
  for(let i=(S.dec||[]).length-1;i>=0;i--){const sc=decOf(S.dec[i].id);if(!sc)continue;const j=sc.opts.findIndex(o=>can(o.c));if(j>=0){decide(i,j);a++}}return a}`,
 dip:`()=>{let a=0;ORG.forEach(o=>{if(!S.org[o.id]&&o.req()&&S.res.gold>=o.fee){orgJoin(o.id);if(S.org[o.id])a++}});
  ['hq','mkt','port'].forEach(k=>{if(B[k]&&!S.q[k]&&Object.keys(S.q).length<2&&(k=='hq'||S.lv[k]<=S.lv.hq)&&can(ucost(k))){up(k);a++}});
  for(let i=(S.dec||[]).length-1;i>=0;i--){const sc=decOf(S.dec[i].id);if(!sc)continue;const j=sc.opts.findIndex(o=>can(o.c));if(j>=0){decide(i,j);a++}}return a}`
};
for(const [name,pol] of Object.entries(POL).filter(([n])=>!process.argv[2]||process.argv[2].split(',').includes(n))){
 const ctx=await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
 await p.clock.install();await p.addInitScript(()=>{window.__cloud={country:'sa',name:'P',server:'x'}});await p.goto(SRC);await p.clock.runFor(3000);
 await p.evaluate(v=>{if(v==='P2'||v==='P12'){const c1=comps;window.comps=function(){const c=c1();c.hlth=Math.max(0,Math.min(1,(satV()+healthV()+eduV())/300));return c}}if(v==='P12'||v==='P1'||v==='P3'){const c0=comps;window.comps=function(){const c=c0(),r=rate();let g=0;for(const k in r){const p=Math.max(0,r[k]);g+=(k=='gold'?3:['food','wood','stone','iron'].includes(k)?.5:0)*p}const gdp=g*3600;c.eco=Math.max(0,Math.min(1,gdp/(v==='P3'?60000:150000)));return c}}},process.env.PROPOSAL||'');
 await p.evaluate(()=>{try{UXO.skip()}catch(e){}window.__T=[];const t0=window.toast;window.toast=function(m){__T.push(String(m));return t0.apply(this,arguments)}});
 const snaps=[];let actions=0,idle=0,steps=0;
 const snap=async(min)=>snaps.push(await p.evaluate(min=>{const blocked=__T.filter(t=>/ينقص|تحتاج|غير كاف|يتطلب|ممتلئ|🔒|الشرط/.test(t)).length;return{min,lv:kl(),rank:myRank(),score:myScore(),gold:Math.round(S.res.gold),prov:Object.keys(S.own).length,decPending:(S.dec||[]).length,decDone:(S.decH||[]).length,queue:Object.keys(S.q).length,mil:power(S.army),toasts:__T.length,blocked,goal:UXO.goal().n}},min));
 await snap(0);
 for(let m=2;m<=60;m+=2){await p.clock.runFor(120000);steps++;const a=await p.evaluate(`(${pol})()`).catch(e=>{errs.push('policy:'+e.message);return 0});actions+=a;if(!a)idle++;if([6,16,30,60].includes(m))await snap(m>=6&&m<16?5:m>=16&&m<30?15:m)}
 const guard=await p.evaluate(()=>(window.__guard&&__guard.errs)||[]);
 R[name]={actions,idleSteps:idle,steps,snaps,errs,guard:guard.slice(-3),sampleToasts:await p.evaluate(()=>[...new Set(__T)].slice(0,12))};await ctx.close()}
// returning player: 8h away
{const ctx=await b.newContext({viewport:{width:1440,height:900},serviceWorkers:'block'});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
 await p.addInitScript(()=>{window.__cloud={country:'sa',name:'P',server:'x'}});await p.goto(SRC);await p.waitForTimeout(2200);await p.evaluate(()=>{try{UXO.skip()}catch(e){};S.last=Date.now()-8*3600e3;S.tutDone=1;localStorage.setItem('wk2',JSON.stringify(S))});
 await p.reload();await p.waitForTimeout(3500);R.returning={modal:await p.evaluate(()=>(document.getElementById('mod').innerText||'').slice(0,400)),errs};await ctx.close()}
fs.writeFileSync(''+new URL('../../docs/audit/evidence/',import.meta.url).pathname+'personas'+(process.argv[2]?'-'+process.argv[2]:'')+(process.env.PROPOSAL?'-'+process.env.PROPOSAL:'')+'.json',JSON.stringify(R,null,1));
for(const [k,v] of Object.entries(R)){if(!v.snaps){console.log(k,JSON.stringify(v).slice(0,500));continue}console.log(k,'actions',v.actions,'idle',v.idleSteps+'/'+v.steps,'errs',v.errs.length,v.errs.slice(0,2).join('|').slice(0,200));v.snaps.forEach(s=>console.log('  ',JSON.stringify(s)))}
await b.close();
