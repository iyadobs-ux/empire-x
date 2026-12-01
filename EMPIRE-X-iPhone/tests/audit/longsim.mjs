// Long-horizon coarse simulation (STEP_H game hours per step, default 4) for the balance review — evidence only, no formula changed.
// Usage: node tests/audit/longsim.mjs <eco|mil|dip|idle> [current|P1|P2|P3]
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');import fs from 'fs';
const SRC=new URL('../../src/game.html',import.meta.url).href;const [,,persona='eco',variant='current']=process.argv;
const POL={
 idle:`()=>0`,
 new:`()=>{let a=0;const g=UXO.goal();if(!g.st[0]){const k=['farm','hq','home'].find(k=>!S.q[k]&&can(ucost(k)));if(k){up(k);a++}}if(!g.st[1]&&(S.dec||[]).length){const sc=decOf(S.dec[0].id),oi=sc.opts.findIndex(o=>can(o.c));if(oi>=0){decide(0,oi);a++}}if(!g.st[2]){const x=MIS.find(q=>!S.m.cl[q.id]&&(S.st[q.k]-S.m.base[q.k])>=q.n);if(x){claim(x.id);a++}}return a}`,
 eco:`()=>{let a=0;const ks=Object.keys(B).filter(k=>B[k].rate||['hq','store','market','bank'].includes(k)).filter(k=>!S.q[k]&&Object.keys(S.q).length<2&&(k=='hq'||S.lv[k]<=S.lv.hq)).sort((x,y)=>{const cx=ucost(x),cy=ucost(y);return Object.values(cx).reduce((s,v)=>s+v,0)-Object.values(cy).reduce((s,v)=>s+v,0)});let did=false;for(const k of ks){if(can(ucost(k))){up(k);a++;did=true;break}}
  // fixed: when producers have caught up with the HQ, upgrade the HQ (it gates every other upgrade)
  if(!did&&!S.q.hq&&Object.keys(S.q).length<2&&can(ucost('hq'))&&Object.keys(B).filter(k=>B[k].rate).every(k=>S.lv[k]>=S.lv.hq)){up('hq');a++}
  for(const k of Object.keys(S.res)){if(['gold','rp','labor'].includes(k))continue;if(S.res[k]>capv()*0.8){try{sellX(k);a++}catch(e){}}}
  const f=FAC.filter(f=>kl()>=f.kl&&fL(f.id)<10&&!((S.fb[f.id]||0)>Date.now())).find(f=>can(facCost(f)));if(f){facBuild(f.id);a++}
  for(let i=(S.dec||[]).length-1;i>=0;i--){const sc=decOf(S.dec[i].id);if(!sc)continue;const oi=sc.opts.findIndex(o=>can(o.c)&&/ذهب|دخل|اقتصاد/.test(descFx(o.fx)));const j=oi>=0?oi:sc.opts.findIndex(o=>can(o.c));if(j>=0){decide(i,j);a++}}return a}`,
 mil:`()=>{let a=0;['bar','hq','wall','farm'].forEach(k=>{if(B[k]&&!S.q[k]&&Object.keys(S.q).length<2&&(k=='hq'||S.lv[k]<=S.lv.hq)&&can(ucost(k))){up(k);a++}});
  Object.keys(U).forEach(k=>{const el=document.getElementById('q'+k);if(el&&REQ[k]&&REQ[k].ok()){el.value=5;const g0=JSON.stringify(S.army);try{train(k)}catch(e){}if(JSON.stringify(S.army)!=g0)a++}});
  for(let i=(S.dec||[]).length-1;i>=0;i--){const sc=decOf(S.dec[i].id);if(!sc)continue;const j=sc.opts.findIndex(o=>can(o.c));if(j>=0){decide(i,j);a++}}return a}`,
 dip:`()=>{let a=0;ORG.forEach(o=>{if(!S.org[o.id]&&o.req()&&S.res.gold>=o.fee){orgJoin(o.id);if(S.org[o.id])a++}});
  ['hq','mkt','port'].forEach(k=>{if(B[k]&&!S.q[k]&&Object.keys(S.q).length<2&&(k=='hq'||S.lv[k]<=S.lv.hq)&&can(ucost(k))){up(k);a++}});
  for(let i=(S.dec||[]).length-1;i>=0;i--){const sc=decOf(S.dec[i].id);if(!sc)continue;const j=sc.opts.findIndex(o=>can(o.c));if(j>=0){decide(i,j);a++}}return a}`
};
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const ctx=await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.clock.install();await p.addInitScript(()=>{window.__cloud={country:'sa',name:'P',server:'x'}});await p.goto(SRC);await p.clock.runFor(3000);
process.env.PROPOSAL=variant==='current'?'':variant;
await p.evaluate(v=>{if(v==='P2'||v==='P12'){const c1=comps;window.comps=function(){const c=c1();c.hlth=Math.max(0,Math.min(1,(satV()+healthV()+eduV())/300));return c}}if(v==='P12'||v==='P1'||v==='P3'){const c0=comps;window.comps=function(){const c=c0(),r=rate();let g=0;for(const k in r){const p=Math.max(0,r[k]);g+=(k=='gold'?3:['food','wood','stone','iron'].includes(k)?.5:0)*p}const gdp=g*3600;c.eco=Math.max(0,Math.min(1,gdp/(v==='P3'?60000:150000)));return c}}},process.env.PROPOSAL||'');
await p.evaluate(()=>{try{UXO.skip()}catch(e){};S.tutDone=1;
 // simulation only: no rendering/persistence (economic functions untouched)
 const noop=function(){};['view','head','nav','save','toast','sfx','refreshNews'].forEach(k=>{try{window[k]=noop}catch(e){}});window.notify=function(){};
 const box=document.createElement('div');box.style.display='none';Object.keys(U).forEach(k=>{const i=document.createElement('input');i.id='q'+k;i.value='5';box.appendChild(i)});document.body.appendChild(box);
 document.getElementById('main').innerHTML='';});
const snaps=[];const MARK=process.env.SHORT?{168:7}:{168:7,720:30,2160:90,8760:365};let acts=0,idle=0;
const pol=POL[persona];
const STEP=+(process.env.STEP_H||4);
for(let h=STEP;h<=(process.env.SHORT?168:8760);h+=STEP){await p.clock.fastForward(STEP*3600000);
 const a=await p.evaluate(`(()=>{const r=rate(),cp=capv();for(const k in S.res){if(typeof r[k]!=='number')continue;S.res[k]=Math.max(0,Math.min(cp,S.res[k]+r[k]*(${STEP}*3600-1)))}let a=0;try{a=(${pol})()}catch(e){window.__perr=(window.__perr||0)+1}try{closeM()}catch(e){}return a})()`).catch(e=>{errs.push(e.message.slice(0,120));return 0});
 acts+=a||0;if(!a)idle++;
 if(MARK[h])snaps.push(await p.evaluate(d=>{const c=comps(),bad=[];for(const k in S.res){if(!isFinite(S.res[k])||S.res[k]<0)bad.push(k)}return{day:d,lv:kl(),score:myScore(),rank:myRank(),gold:Math.round(S.res.gold),food:Math.round(S.res.food),mil:power(S.army),prov:Object.keys(S.own).length,comp:Object.fromEntries(Object.entries(c).map(([k,v])=>[k,+v.toFixed(3)])),sat:satV(),bad}},MARK[h]));
}
const out={persona,variant,stepHours:STEP,acts,idleSteps:idle,snaps,errs:errs.slice(0,5),perr:await p.evaluate(()=>window.__perr||0)};
fs.writeFileSync(new URL('../../docs/audit/evidence/longsim-'+persona+'-'+variant+'-step'+STEP+'h.json',import.meta.url).pathname,JSON.stringify(out,null,1));
console.log(persona,variant,JSON.stringify(snaps.map(s=>[s.day,s.lv,s.rank,s.score])));await b.close();
