// Government decision cycle (monitoring P1): identity, single charge, preview = result, persistence, limits (real Chrome)
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import {fileURLToPath} from 'url';
const url='file://'+path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const p=await (await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'sa',name:'T',server:'x'}});await p.goto(url);await p.waitForTimeout(2300);
const fill=()=>p.evaluate(()=>{UXO.skip();S.res.gold=1e6;['food','wood','stone','iron','oil','meds','fuel','power','water'].forEach(k=>S.res[k]=4e4);S.deleg=false});
await fill();

// 1) the decision on screen is the one executed, even if the list is re-sorted/changed meanwhile
const r1=await p.evaluate(()=>{const nonU=DEC.filter(d=>!d.urgent&&!d.crisis).slice(0,2),urg=DEC.find(d=>d.urgent&&!d.crisis)||DEC.find(d=>d.urgent);S.dec=[{id:nonU[0].id,ts:Date.now()},{id:nonU[1].id,ts:Date.now()}];S.tab='dec';nav();view();
 UXA.confirm(1,0,nonU[1].id);pushDec(urg.id);try{closeM()}catch(e){};decide(1,0,nonU[1].id);closeM();return{applied:S.decH[0].t,exp:nonU[1].t,left:S.dec.map(x=>x.id)}});
ok(r1.applied===r1.exp&&!r1.left.includes(DEC=>0),'re-sorted list: the confirmed decision is applied '+JSON.stringify(r1));
// 2) a decision that expired or was already decided is not executed again (no double charge)
const r2=await p.evaluate(()=>{const d=DEC.filter(x=>!x.urgent)[3];S.dec=[{id:d.id,ts:Date.now()}];S.decH=[];const g0=S.res.gold,h0=S.decH.length;decide(0,0,d.id);closeM();const g1=S.res.gold,h1=S.decH.length;decide(0,0,d.id);closeM();return{once:h1===h0+1,twice:S.decH.length===h1&&S.res.gold===g1,toast:document.getElementById('toast').textContent}});
ok(r2.once&&r2.twice&&/انتهت صلاحية|نُفّذ/.test(r2.toast),'second execution is refused, no second charge '+JSON.stringify(r2));
const r2b=await p.evaluate(()=>{const d=DEC.filter(x=>!x.urgent)[4];S.dec=[{id:d.id,ts:Date.now()-13*3600e3}];decTick();const n=S.dec.length;decide(0,0,d.id);return{expiredRemoved:n===0||!S.dec.some(x=>x.id===d.id),applied:S.decH[0].t===d.t}});
ok(r2b.expiredRemoved&&!r2b.applied,'expired (12 h) decisions are removed and cannot be executed');
// 3) invalid option / unaffordable → nothing changes
const r3=await p.evaluate(()=>{const d=DEC.filter(x=>!x.urgent)[5];S.dec=[{id:d.id,ts:Date.now()}];const h=S.decH.length;decide(0,99,d.id);const a=S.decH.length===h&&S.dec.length===1;const keep=JSON.stringify(S.res);const c=d.opts.findIndex(o=>Object.keys(o.c).length);if(c<0)return{a,b:true};Object.keys(S.res).forEach(k=>S.res[k]=0);decide(0,c,d.id);const bb=S.decH.length===h&&S.dec.length===1;S.res=JSON.parse(keep);return{a,b:bb}});
ok(r3.a,'invalid option refused');ok(r3.b,'unaffordable option refused without charge');
// 4) preview = actual: resources move exactly by −cost + effect (immediate part), sat/stab effects become active entries
const r4=await p.evaluate(()=>{const bad=[];DEC.filter(d=>!d.urgent).slice(0,40).forEach(d=>{d.opts.forEach((o,oi)=>{if(o.fx.gamble)return;S.res.gold=2e4;['food','wood','stone','iron','oil','meds','fuel','power','water'].forEach(k=>S.res[k]=2e4);S.dec=[{id:d.id,ts:Date.now()}];const r0={...S.res},fx0=(S.fx||[]).length;
 decide(0,oi,d.id);try{closeM()}catch(e){}
 const exp={};Object.keys(o.c||{}).forEach(k=>exp[k]=(exp[k]||0)-o.c[k]);Object.keys((o.fx&&o.fx.res)||{}).forEach(k=>exp[k]=(exp[k]||0)+o.fx.res[k]);
 Object.keys(exp).forEach(k=>{const got=Math.round(S.res[k]-r0[k]),want=Math.round(exp[k]);if(Math.abs(got-want)>Math.max(2,Math.abs(want)*0.001))bad.push(d.id+':'+oi+':'+k+' got '+got+' want '+want)});
 if((o.fx.sat||o.fx.stab||o.fx.mod)&&(S.fx||[]).length!==fx0+1)bad.push(d.id+':'+oi+' timed effect not registered')})});return bad});
ok(!r4.length,'preview matches applied cost and immediate effects for 40 decisions × all options '+r4.slice(0,4).join(' ; '));
// 5) the result sheet shows measured changes
const r5=await p.evaluate(()=>{const d=DEC.find(x=>!x.urgent&&x.opts.some(o=>o.fx.sat&&!o.fx.gamble));const oi=d.opts.findIndex(o=>o.fx.sat&&!o.fx.gamble);S.dec=[{id:d.id,ts:Date.now()}];decide(0,oi,d.id);return new Promise(r=>setTimeout(()=>r(document.getElementById('mod').innerText),30))});
ok(/ما تغيّر فعلًا الآن\n[^\n]+\n[+-]\d/.test(r5)&&/التكلفة الفعلية/.test(r5)&&/التالي/.test(r5),'result sheet: actual cost, measured indicator change, next step');await p.evaluate(()=>closeM());
// 6) pending decisions, active effects and chains survive a reload
await p.evaluate(()=>{const d=DEC.filter(x=>!x.urgent).slice(6,8);S.dec=d.map(x=>({id:x.id,ts:Date.now()}));save()});
const before=await p.evaluate(()=>JSON.stringify({dec:S.dec.map(x=>x.id),fx:(S.fx||[]).length,h:S.decH.length}));
await p.reload();await p.waitForTimeout(2300);const after=await p.evaluate(()=>JSON.stringify({dec:S.dec.map(x=>x.id),fx:(S.fx||[]).length,h:S.decH.length}));
ok(before===after,'state after reload '+before+' vs '+after);
// 7) limits: at most 5 pending, at most 2 urgent
await fill();const r7=await p.evaluate(()=>{S.dec=[];for(let i=0;i<20;i++)decGen(0);return{n:S.dec.length,u:S.dec.filter(x=>(decOf(x.id)||{}).urgent).length}});ok(r7.n<=5&&r7.u<=2,'generation caps '+JSON.stringify(r7));
// 8) delegation executes each decision once
const r8=await p.evaluate(()=>{const ds=DEC.filter(x=>!x.urgent&&x.min&&x.best!=null).slice(0,3);S.dec=ds.map(x=>({id:x.id,ts:Date.now()-30*60000}));S.deleg=true;S.decH=[];const h=0;autoDec();autoDec();S.deleg=false;return{applied:S.decH.length-h,left:S.dec.length,n:ds.length}});
ok(r8.applied+r8.left===r8.n,'delegation: each decision applied at most once '+JSON.stringify(r8));
ok(!errs.length,'no page errors '+errs.join('|'));await b.close();console.log(`DECISIONS: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
