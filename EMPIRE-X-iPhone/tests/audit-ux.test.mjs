// تجربة اللعبة على أحجام أجهزة (محاكاة): كل شاشة — أخطاء، تمرير أفقي، أزرار مغطاة؛ + زمن التحميل والذاكرة
process.argv[3]='lib';
const {ok,port,b,srv}=await import('./browser.test.mjs');
import {createRequire} from 'module';const {devices}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
const C='#cloudov ',base=`http://localhost:${port}`,CFG=`window.GAME_CONFIG={SUPABASE_URL:"http://localhost:${port}",SUPABASE_ANON_KEY:"anon",GOOGLE:false};`;
const DEV={'Pixel 7':devices['Pixel 7'],'iPhone 14':devices['iPhone 14'],'iPad (gen 7)':devices['iPad (gen 7)'],'Laptop 1366':{viewport:{width:1366,height:768}},'Desktop 1920':{viewport:{width:1920,height:1080}}};
const perf={};let n=0;
for(const [name,dev] of Object.entries(DEV)){
 const ctx=await b.newContext({...dev,serviceWorkers:'block'});await ctx.route('**/config.js',r=>r.fulfill({contentType:'text/javascript',body:CFG}));const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
 const t0=Date.now();await p.goto(base+'/');await p.waitForSelector(C+'#sw');const tLogin=Date.now()-t0;
 await p.click(C+'#sw');await p.fill(C+'#em',`ux${n++}@x.com`);await p.fill(C+'#pw','secret1');await p.fill(C+'#dn','واجهة');await p.click(C+'#go');await p.waitForSelector(C+'.pick',{timeout:20000});await p.click(C+'.pick');await p.waitForSelector(C+'#cs');
 await p.selectOption(C+'#cs',await p.evaluate(()=>[...document.querySelectorAll('#cloudov #cs option')].find(o=>!o.disabled&&o.value).value));const t1=Date.now();await p.click(C+'#jn');
 await p.waitForFunction(()=>typeof S=='object'&&S&&S.res&&document.getElementById('nm'),null,{timeout:30000});const tGame=Date.now()-t1;await p.evaluate(()=>{try{S.tutDone=1;closeM()}catch(e){}});
 const tabs=await p.evaluate(()=>{const ids=new Set((typeof TABS!=='undefined'?TABS:[]).map(t=>t[0]));S.tab='more';nav();view();document.querySelectorAll('#main [onclick*="S.tab="]').forEach(e=>{const m=e.getAttribute('onclick').match(/S\.tab='([a-z0-9_]+)'/);if(m)ids.add(m[1])});ids.delete('more');return [...ids]});
 const res=[];
 for(const t of tabs){const r=await p.evaluate(tb=>{let err=null;try{S.tab=tb;nav();view();closeM()}catch(e){err=e.message}const main=document.getElementById('main');const ov=document.documentElement.scrollWidth-innerWidth;
   let covered=0,total=0;main.querySelectorAll('button').forEach(bt=>{if(bt.closest('details:not([open])'))return;const rc=bt.getBoundingClientRect();if(rc.width<2||rc.height<2||rc.top<0||rc.bottom>innerHeight||rc.left<0||rc.right>innerWidth)return;total++;let el=document.elementFromPoint(rc.left+rc.width/2,rc.top+rc.height/2);const hit=e=>e&&e!==bt&&!bt.contains(e)&&!e.contains(bt);if(hit(el)){bt.scrollIntoView({block:'center'});const r2=bt.getBoundingClientRect();el=document.elementFromPoint(r2.left+r2.width/2,r2.top+r2.height/2)}if(hit(el)){covered++;(window.__cov=window.__cov||[]).push(tb+' btn="'+bt.textContent.trim().slice(0,18)+'" by '+el.tagName+'#'+el.id+'.'+String(el.className).slice(0,30)+' fixed='+(getComputedStyle(el).position))}});
   const raw=main.textContent;const junk=(raw.match(/\bundefined\b|\bNaN\b|\[object Object\]|Infinity/g)||[]);const txt=main.innerText.length,guard=(window.__guard&&__guard.errs.slice(-1)[0])||'';return {tb,err,ov,covered,total,txt,junk:junk.length,junkCtx:junk.length?raw.slice(Math.max(0,raw.search(/\bundefined\b|\bNaN\b|Infinity|\[object/)-60),raw.search(/\bundefined\b|\bNaN\b|Infinity|\[object/)+20):'',viewErr:/view\(/.test(guard)?guard:''}},t);res.push(r)}
 const heap0=await p.evaluate(()=>performance.memory?performance.memory.usedJSHeapSize:0);
 for(let i=0;i<40;i++)await p.evaluate(t=>{S.tab=t;nav();view()},tabs[i%tabs.length]);await p.evaluate(()=>{if(window.gc)gc()});const heap1=await p.evaluate(()=>performance.memory?performance.memory.usedJSHeapSize:0);
 const badErr=res.filter(r=>r.err||r.viewErr),badOv=res.filter(r=>r.ov>2),badCov=res.filter(r=>r.covered>0),empty=res.filter(r=>r.txt<30);
 ok(!badErr.length&&!errs.length,`${name}: ${tabs.length} شاشة بلا أخطاء `+JSON.stringify(badErr.map(r=>r.tb+':'+(r.err||r.viewErr))).slice(0,300)+errs.join('|').slice(0,200));
 ok(!badOv.length,`${name}: بلا تمرير أفقي `+JSON.stringify(badOv.map(r=>r.tb+':'+r.ov)));
 ok(!badCov.length,`${name}: لا أزرار مغطاة بعناصر أخرى `+JSON.stringify(badCov.map(r=>r.tb+':'+r.covered+'/'+r.total)));
 const junk=res.filter(r=>r.junk);ok(!junk.length,`${name}: لا undefined/NaN/[object Object] في النصوص `+JSON.stringify(junk.map(r=>r.tb+': …'+r.junkCtx)).slice(0,600));
 ok(!empty.length,`${name}: لا شاشات فارغة `+JSON.stringify(empty.map(r=>r.tb)));
 perf[name]={cov:(await p.evaluate(()=>[...new Set(window.__cov||[])].slice(0,6))),screens:tabs.length,loginScreenMs:tLogin,joinToGameMs:tGame,heapMB0:+(heap0/1048576).toFixed(1),heapMB_after40views:+(heap1/1048576).toFixed(1)};
 await p.screenshot({path:`/tmp/ux_${name.replace(/\W+/g,'_')}.png`});await ctx.close()}
console.log('UXPERF '+JSON.stringify(perf));console.log('AUDIT-UX: '+globalThis.__sum());await b.close();srv.close();process.exit(0)
