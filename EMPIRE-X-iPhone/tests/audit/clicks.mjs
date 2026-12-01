import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');import fs from 'fs';
const SRC=process.argv[2]||new URL('../../src/game.html',import.meta.url).pathname;
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});const out={};
for(const w of [390,1440]){const ctx=await b.newContext({viewport:{width:w,height:w<1000?844:900},serviceWorkers:'block',hasTouch:w<1000});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
 await p.addInitScript(()=>{window.__cloud={country:'sa',name:'P',server:'x'}});await p.goto('file://'+SRC);await p.waitForTimeout(2300);
 await p.evaluate(()=>{try{UXO.skip()}catch(e){};S.tutDone=1;try{closeM()}catch(e){};S.res.gold=1e6;['food','wood','stone','iron'].forEach(k=>S.res[k]=40000);S.st.on=999;S.onb={done:1,hide:1};S.tab='state';nav();view()});
 const home=()=>p.evaluate(()=>{try{closeM()}catch(e){};S.tab='state';nav();view()});
 const clickText=async(sel,txt)=>{const h=await p.evaluateHandle(([s,t])=>[...document.querySelectorAll(s)].find(e=>e.offsetParent!==null&&e.textContent.includes(t)),[sel,txt]);const e=h.asElement();if(!e)throw new Error('not found '+sel+' '+txt);await e.click();await p.waitForTimeout(120)};
 const nav=w<1024?'#nav button':'#side .ux-sec';const sub=w<1024?'.ux-chip':'#side .ux-subs button';
 const flows={
  'ترقية مبنى':[async()=>clickText(sub,'المدينة والمباني'),async()=>{await p.click('#main [onclick^="bmod(\'farm\')"]');await p.waitForTimeout(120)},async()=>clickText('#mod button.b','ترقية'),()=>p.evaluate(()=>!!S.q.farm)],
  'اعتماد قرار':[async()=>clickText(sub,'القرارات الرئاسية'),async()=>clickText('#main button.b','تنفيذ'),()=>p.evaluate(()=>(S.decH||[]).length>0)],
  'استلام مهمة':[async()=>clickText(sub,'المهام'),async()=>{await p.click('#main button.b[onclick^="claim(\'e\')"]');await p.waitForTimeout(120)},()=>p.evaluate(()=>!!S.m.cl.e)],
  'بيع مورد في السوق':[async()=>clickText(nav,'الاقتصاد'),async()=>w<1024?clickText('.ux-tile','سوق الموارد'):clickText(sub,'سوق الموارد'),async()=>{await p.click('#main button[onclick^="sellX(\'food\')"]');await p.waitForTimeout(120)},()=>p.evaluate(()=>S.res.food<40000)],
  'تدريب وحدات':[async()=>clickText(nav,'الدفاع'),async()=>w<1024?clickText('.ux-tile','الجيش'):null,async()=>{await p.click('#main button[onclick^="train("]');await p.waitForTimeout(120)},()=>p.evaluate(()=>Object.values(S.army).reduce((a,b)=>a+b,0)>0)]
 };
 out[w]={};for(const [k,steps] of Object.entries(flows)){await home();let n=0,okk=false,err='';try{for(const s of steps.slice(0,-1)){const r=await s();if(r!==null)n++}okk=await steps[steps.length-1]()}catch(e){err=e.message.slice(0,120)}out[w][k]={clicks:n,ok:okk,err}}
 out[w].errs=errs;await ctx.close()}
console.log(JSON.stringify(out,null,1));fs.writeFileSync(''+new URL('../../docs/audit/evidence/',import.meta.url).pathname+'clicks.json',JSON.stringify(out,null,1));await b.close();
