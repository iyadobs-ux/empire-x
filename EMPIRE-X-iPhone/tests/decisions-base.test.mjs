// قرار اللاعب يُنفَّذ بالمعرّف لا بالموضع (حتى لو تغيّرت القائمة بعد العرض) + لا NaN في الذهب من موارد غير متداولة
import {createRequire} from 'module';import path from 'path';import {fileURLToPath} from 'url';
const {chromium}=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/')('playwright');
const url='file://'+path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../src/game.html');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const b=await chromium.launch();const p=await (await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
await p.goto(url);await p.waitForFunction(()=>typeof S=='object'&&S&&S.res&&typeof decide=='function',null,{timeout:15000});
const r=await p.evaluate(()=>{S.tutDone=1;try{closeM()}catch(e){}S.res.gold=1e6;for(const k in S.res)if(k!='gold')S.res[k]=4e4;
 const ids=DEC.map(d=>d.id).filter(id=>{const d=decOf(id);return d&&d.opts&&d.opts.length&&can(d.opts[0].c)}).slice(0,3);
 S.dec=[{id:ids[0],ts:Date.now()},{id:ids[1],ts:Date.now()}];S.decH=[];S.tab='dec';nav();view();
 const btn=[...document.querySelectorAll('#main button')].find(x=>/decide\(0,0,/.test(x.getAttribute('onclick')||''));
 const shown=btn&&btn.getAttribute('onclick').match(/'([^']+)'\)/)[1];
 S.dec.unshift({id:ids[2],ts:Date.now()});              // القائمة تتغير بعد العرض وقبل الضغط
 btn.click();const exec=S.decH[0]&&S.decH[0].t, want=decOf(shown).t;
 const left=S.dec.map(x=>x.id);
 decide(0,0,'__gone__');const gone=S.decH.length;           // قرار منتهٍ: لا تنفيذ
 S.res.gold=Math.floor(capv()*.5);S.res.food=Math.floor(capv()*.5);const g0=S.res.gold;S.res.power=5000;try{sellX('power')}catch(e){}try{buyX('power')}catch(e){}
 const g1=S.res.gold;sellX('food');const g2=S.res.gold;
 return {shown,exec,want,left,ids,gone,g0,g1,g2,meds:S.res.power}});
ok(r.exec===r.want,'القرار المنفذ هو المعروض: '+r.exec+' / '+r.want);
ok(r.left.includes(r.ids[2])&&!r.left.includes(r.shown),'القرار الجديد لم يُنفذ بالخطأ');
ok(r.gone===1,'معرّف منتهٍ لا يُنفذ شيئًا');
ok(Number.isFinite(r.g1)&&r.g1===r.g0&&r.meds===5000,'مورد غير متداول: لا تغيير ولا NaN ('+r.g1+')');
ok(Number.isFinite(r.g2)&&r.g2>r.g1,'بيع مورد متداول ما زال يعمل');
ok(!errs.length,'بلا أخطاء: '+errs.join('|'));
console.log('DECISIONS-BASE: '+pass+' passed, '+fail+' failed');await b.close();process.exit(fail?1:0);
