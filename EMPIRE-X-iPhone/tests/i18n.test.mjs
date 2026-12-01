// Phase 2.2 / D — i18n infrastructure: dictionary coverage of the UX layer, LTR, persistence, Arabic untouched (real Chrome)
import {createRequire} from 'module';const require=createRequire('/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import fs from 'fs';import {fileURLToPath} from 'url';import {execFileSync} from 'child_process';
const here=path.dirname(fileURLToPath(import.meta.url)),root=path.resolve(here,'..'),url='file://'+path.resolve(root,'src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const segs=JSON.parse(execFileSync('python3',[path.resolve(root,'tools/i18n_extract.py')],{encoding:'utf8'}));
globalThis.window={};new Function(fs.readFileSync(path.resolve(root,'src/i18n/en.js'),'utf8'))();const D=globalThis.window.EX_I18N_EN;
// segments that are matching patterns (regex alternatives) rather than display text
const IGNORE=new Set(['سين','فد','احتجاج','تمرد','تمرّد','هجوم','حرب','أزمة','استقال','فضيحة','نقص','اكتمل','قرار','جاهز','ينفد','حرج']);
const miss=segs.filter(k=>!(k in D)&&!IGNORE.has(k));ok(!miss.length,'UX-layer dictionary covers every segment ('+segs.length+'): missing '+miss.slice(0,10).join(' | '));
ok(Object.entries(D).every(([k,v])=>!/[\u0600-\u06FF]/.test(v)||k===v),'no Arabic inside English values (except the Arabic language name)');
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const p=await (await b.newContext({viewport:{width:1280,height:800},serviceWorkers:'block'})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.addInitScript(()=>{window.__cloud={country:'sa',name:'T',server:'x'}});await p.goto(url);await p.waitForTimeout(2300);
ok(await p.evaluate(()=>{UXO.skip();S.tab='state';nav();view();return document.documentElement.dir==='rtl'&&EXI18N.lang()==='ar'&&/لوحة الدولة/.test(document.getElementById('side').innerText)}),'Arabic is the default and untouched');
await p.evaluate(()=>{EXI18N.set('en')});await p.waitForTimeout(400);
const en=await p.evaluate(()=>({dir:document.documentElement.dir,lang:document.documentElement.lang,side:document.getElementById('side').innerText,saved:JSON.parse(localStorage.ex_ui).lang}));
ok(en.dir==='ltr'&&en.lang==='en'&&en.saved==='en','English: LTR and saved preference '+JSON.stringify(en).slice(0,80));
ok(/State dashboard/.test(en.side)&&/Economy/.test(en.side)&&!/لوحة الدولة/.test(en.side),'navigation fully English');
ok(await p.evaluate(()=>{S.tab='state';nav();view();return new Promise(r=>requestAnimationFrame(()=>setTimeout(()=>r(/Advisor|State status/.test(document.getElementById('main').innerText)),50)))}),'re-rendered screens are translated');
await p.reload();await p.waitForTimeout(2300);ok(await p.evaluate(()=>document.documentElement.dir==='ltr'),'language persists after reload');
ok(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'no horizontal scroll in LTR');
ok(await p.evaluate(()=>{const t=document.getElementById('side').innerText;return (t.match(/\u202b/g)||[]).length===0}),'no runaway re-translation');
ok(!errs.length,'no page errors '+errs.join('|'));await b.close();console.log(`I18N: ${pass} passed, ${fail} failed`);process.exit(fail?1:0);
