// Phase 2.2 / D — full-screen English coverage: every screen reachable from the nav, rendered in English; residual Arabic is counted (real Chrome)
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import {fileURLToPath} from 'url';
const here=path.dirname(fileURLToPath(import.meta.url)),url='file://'+path.resolve(here,'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const p=await (await b.newContext({viewport:{width:1280,height:800},serviceWorkers:'block'})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'sa',name:'T',server:'x'}});await p.goto(url);await p.waitForTimeout(2300);
await p.evaluate(()=>{try{UXO.skip()}catch(e){}});
const tabs=await p.evaluate(()=>[...new Set(UX.secs.flatMap(s=>s.t))]);
await p.evaluate(()=>EXI18N.set('en'));await p.waitForTimeout(300);

if(process.env.DEEP){const MISSALL=new Set();const grab=async()=>{try{(await p.evaluate(()=>EXI18N.coverage())).forEach(k=>MISSALL.add(k))}catch(e){}};
 for(const t of tabs){try{await p.evaluate(async tb=>{try{S.tab=tb;nav();view()}catch(e){return}await new Promise(r=>setTimeout(r,60));
  const els=[...document.querySelectorAll('#main button, #main [onclick]')].filter(e=>!/S\.tab=|location|reload|signOut|logout|reset|wipe/i.test(e.getAttribute('onclick')||'')).slice(0,30);
  for(const e of els){try{e.click()}catch(x){}await new Promise(r=>setTimeout(r,25));try{closeM()}catch(x){}}},t);await grab()}
  catch(e){await grab();await p.goto(url);await p.waitForTimeout(2300);await p.evaluate(()=>{try{UXO.skip()}catch(e){}EXI18N.set('en')}).catch(()=>{});await p.waitForTimeout(300)}}
 await p.waitForTimeout(500);await grab();if(process.env.MISS_OUT)(await import('fs')).writeFileSync(process.env.MISS_OUT,JSON.stringify([...MISSALL]));console.log('deep misses: '+MISSALL.size);}
const AR=/[؀-ۿ]+/g;let total=0,withAr=0;const rows=[];
for(const t of tabs){const r=await p.evaluate(async tb=>{try{S.tab=tb;nav();view();try{closeM()}catch(e){}}catch(e){return{tb,err:e.message}}await new Promise(r=>requestAnimationFrame(()=>setTimeout(r,80)));const m=document.getElementById('main'),s=document.getElementById('side');return{tb,txt:(m?m.innerText:'')+' '+(s?s.innerText:''),dir:document.documentElement.dir}},t);
 if(r.err){rows.push(t+': ERR '+r.err);continue}total++;const hits=(r.txt.match(AR)||[]).filter(h=>h!=='العربية');if(hits.length)withAr++;rows.push(t+': '+hits.length+(hits.length?' → '+[...new Set(hits)].slice(0,6).join(' | '):''))}
const miss=await p.evaluate(()=>EXI18N.coverage());if(process.env.MISS_OUT&&!process.env.DEEP)(await import('fs')).writeFileSync(process.env.MISS_OUT,JSON.stringify(miss));
console.log(rows.join('\n'));console.log('runtime dictionary misses: '+miss.length);
console.log(`screens ${total}, with residual Arabic ${withAr}`);
ok(total>=30,'at least 30 screens exercised: '+total);ok(await p.evaluate(()=>document.documentElement.dir==='ltr'),'LTR in English');
ok(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'no horizontal scroll');
ok(!errs.length,'no page errors '+errs.slice(0,3).join('|'));
ok(withAr<=Math.ceil(total*0.1),'≤10% of screens have residual Arabic: '+withAr+'/'+total);
await b.close();console.log(`I18N-FULL: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
