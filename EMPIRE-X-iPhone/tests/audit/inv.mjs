import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import fs from 'fs';
const SRC=new URL('../../src/game.html',import.meta.url).pathname;const src=fs.readFileSync(SRC,'utf8');
// static: every "function vXxx(" definition (incl. redefinitions) and assignments "vXxx=function"
const defs=[...src.matchAll(/function (v[A-Z][A-Za-z0-9]*)\s*\(/g)].map(m=>m[1]);
const asg=[...src.matchAll(/[;\s{(](v[A-Z][A-Za-z0-9]*)\s*=\s*function/g)].map(m=>m[1]);
const uniq=[...new Set(defs)];const redef=uniq.filter(n=>defs.filter(x=>x==n).length>1).map(n=>[n,defs.filter(x=>x==n).length]);
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const p=await (await b.newContext({viewport:{width:1440,height:900},serviceWorkers:'block'})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'sa',name:'T',server:'x'}});await p.goto('file://'+SRC);await p.waitForTimeout(2500);
const r=await p.evaluate(names=>{try{UXO.skip()}catch(e){}
 const hit={};const live=names.filter(n=>{try{return typeof eval(n)==='function'}catch(e){return false}});
 // wrap each global v* (function declarations are window props)
 live.forEach(n=>{const f=window[n];if(typeof f!=='function')return;window[n]=function(){(hit[n]=hit[n]||new Set()).add(window.__cur);return f.apply(this,arguments)}});
 const tabs=UX.secs.flatMap(s=>s.t).concat(['more']);
 tabs.forEach(t=>{window.__cur=t;S.tab=t;nav();view();try{closeM()}catch(e){}});
 // modal-producing functions: anything writing into #mod reachable from onclick attributes
 const per={};tabs.forEach(t=>per[t]=[]);Object.keys(hit).forEach(n=>hit[n].forEach(t=>per[t].push(n)));
 // onclick handlers inventory across all screens
 const oc=new Set(),btn={};tabs.forEach(t=>{S.tab=t;nav();view();const m=document.getElementById('main');btn[t]=m.querySelectorAll('button,[onclick]').length;m.querySelectorAll('[onclick]').forEach(e=>{(e.getAttribute('onclick').match(/[A-Za-z_$][\w$]*(?=\()/g)||[]).forEach(f=>oc.add(f))})});
 const cat=k=>{try{const v=eval(k);return Array.isArray(v)?v.length:(v&&typeof v==='object'?Object.keys(v).length:null)}catch(e){return null}};
 const C={};['B','U','DEC','WEV','MIS','ORG','LM','FAC','MIN','POL','TIERS','MORE','NAT','RN','THEMES','TER','IND','INFRA','MEGA','RSCH','RS','SEC','FRC','MKB','POS','SVL','WGT'].forEach(k=>{const n=cat(k);if(n!=null)C[k]=n});
 return {live:live.length,called:Object.keys(hit).length,per,uncalled:live.filter(n=>!hit[n]),oc:[...oc].sort(),btn,C}},uniq);
const out={static:{defs:defs.length,unique:uniq.length,redefined:redef,assignedWrappers:[...new Set(asg)]},...r,errs};
fs.writeFileSync(''+new URL('../../docs/audit/evidence/inventory.json',import.meta.url).pathname+'',JSON.stringify(out,null,1));
console.log('defs',defs.length,'unique',uniq.length,'redefined',redef.length,'live',r.live,'called-by-screens',r.called,'uncalled',r.uncalled.length,'onclick fns',r.oc.length,'buttons',Object.values(r.btn).reduce((a,b)=>a+b,0));
console.log('catalogs',JSON.stringify(r.C));console.log('uncalled:',r.uncalled.join(' '));console.log('errs',errs.length);
await b.close();
