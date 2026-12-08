// إطار الترجمة (src/ux/i18n.js) على اللعبة الأساسية: العربية لا تتأثر، الإنجليزية تطبّق LTR وتحفظ الأرقام، والعودة للعربية تعمل
import {createRequire} from 'module';import path from 'path';import fs from 'fs';import {fileURLToPath} from 'url';import {execFileSync} from 'child_process';
const {chromium}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
const here=path.dirname(fileURLToPath(import.meta.url)),root=path.resolve(here,'..'),url='file://'+path.resolve(root,'src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const I18N=fs.readFileSync(path.resolve(root,'src/ux/i18n.js'),'utf8'),DICT=fs.readFileSync(path.resolve(root,'src/i18n/en.js'),'utf8');
const segs=JSON.parse(execFileSync('python3',[path.resolve(root,'tools/i18n_extract.py')],{encoding:'utf8'}));ok(Array.isArray(segs)&&segs.length>500,'أداة الاستخراج تعمل على المصدر الحالي: '+segs.length+' مقطعًا');
const b=await chromium.launch();const ctx=await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
const boot=async()=>{await p.waitForFunction(()=>typeof S=='object'&&S&&S.res&&document.getElementById('nav'),null,{timeout:15000});await p.evaluate(()=>{S.tutDone=1;try{closeM()}catch(e){}S.tab='more';nav();view()});await p.addScriptTag({content:DICT});await p.addScriptTag({content:I18N});await p.waitForTimeout(400)};
await p.goto(url);await boot();
let r=await p.evaluate(()=>({dir:document.documentElement.dir,lang:document.documentElement.lang,nav:document.getElementById('nav').innerText}));
ok(r.dir==='rtl'&&r.lang==='ar'&&/الدولة/.test(r.nav),'العربية الافتراضية دون تغيير: '+JSON.stringify(r).slice(0,120));
await p.evaluate(()=>localStorage.setItem('ex_ui',JSON.stringify({lang:'en'})));await p.reload();await boot();
r=await p.evaluate(()=>{const t=EXI18N.t('الدولة'),n=EXI18N.t('المستوى 12');return {dir:document.documentElement.dir,lang:document.documentElement.lang,nav:document.getElementById('nav').innerText,t,n,cov:EXI18N.coverage().length}});
ok(r.dir==='ltr'&&r.lang==='en','الإنجليزية: LTR');ok(!/[؀-ۿ]/.test(r.t),'ترجمة مقطع معروف: '+r.t);ok(/12/.test(r.n),'الأرقام محفوظة: '+r.n);
console.log('  تغطية: مقاطع غير مترجمة ظاهرة الآن = '+r.cov+' (القاموس مرجعي فقط حتى التصميم الجديد)');
await p.evaluate(()=>localStorage.setItem('ex_ui',JSON.stringify({lang:'ar'})));await p.reload();await boot();
r=await p.evaluate(()=>({dir:document.documentElement.dir,nav:document.getElementById('nav').innerText}));ok(r.dir==='rtl'&&/الدولة/.test(r.nav),'العودة للعربية');
ok(!errs.length,'بلا أخطاء: '+errs.join('|'));console.log('I18N-FRAMEWORK: '+pass+' passed, '+fail+' failed');await b.close();process.exit(fail?1:0);
