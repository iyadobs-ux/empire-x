// زر المحادثة: سحب، حفظ الموضع، تصغير بالضغط المطوّل، إخفاؤه مع النوافذ — Chrome حقيقي
import {createRequire} from 'module';const require=createRequire(process.env.PW_ROOT||'/opt/node-tools/node_modules/');const {chromium}=require('playwright');
import path from 'path';import {fileURLToPath} from 'url';
const D=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
let pass=0,fail=0;const ok=(c,m)=>{if(c)pass++;else{fail++;console.log('FAIL',m)}};
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
const p=await (await b.newContext({viewport:{width:390,height:844},hasTouch:true,serviceWorkers:'block'})).newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
const boot=async()=>{await p.goto('file://'+D+'/src/game.html');await p.waitForTimeout(2600);await p.evaluate(()=>{try{UXO.skip()}catch(e){}});await p.addScriptTag({path:D+'/deploy/social.js'});await p.evaluate(()=>{const ch=()=>({on(){return this},subscribe(){return this}});window.__social.start({sb:{rpc:async()=>({data:[],error:null}),channel:ch,removeChannel(){}},server:'s',me:'u',flush:async()=>{},country:'de'})});await p.waitForTimeout(400)};
const R=()=>p.evaluate(()=>{const r=document.getElementById('sc-fab').getBoundingClientRect();return[Math.round(r.left),Math.round(r.top)]});
await boot();const r0=await R();
await p.mouse.move(r0[0]+25,r0[1]+25);await p.mouse.down();await p.mouse.move(r0[0]+125,r0[1]-200,{steps:6});await p.mouse.up();
const r1=await R();ok(r1[0]>r0[0]+80&&r1[1]<r0[1]-150,'السحب حرّك الزر '+r0+'→'+r1);
ok(await p.evaluate(()=>document.getElementById('sc-p').className.indexOf('on')<0),'السحب لا يفتح المحادثة');
await boot();const r2=await R();ok(Math.abs(r2[0]-r1[0])<3&&Math.abs(r2[1]-r1[1])<3,'الموضع محفوظ بعد إعادة التحميل '+r1+' '+r2);
await p.mouse.move(r2[0]+25,r2[1]+25);await p.mouse.down();await p.waitForTimeout(850);await p.mouse.up();
ok(await p.evaluate(()=>document.getElementById('sc-fab').classList.contains('mini')),'الضغط المطوّل يصغّر');
ok(await p.evaluate(()=>document.getElementById('sc-p').className.indexOf('on')<0),'الضغط المطوّل لا يفتح المحادثة');
await p.evaluate(()=>{window.dragged=false;tap2('fr')});await p.waitForTimeout(200);
ok(await p.evaluate(()=>getComputedStyle(document.getElementById('sc-fab')).display=='none'),'يختفي مع نافذة الدولة');
await p.evaluate(()=>closeM());await p.waitForTimeout(100);ok(await p.evaluate(()=>getComputedStyle(document.getElementById('sc-fab')).display!='none'),'يعود بعد الإغلاق');
const r3=await R();await p.mouse.click(r3[0]+10,r3[1]+10);await p.waitForTimeout(150);ok(await p.evaluate(()=>document.getElementById('sc-p').className.indexOf('on')>=0),'النقر العادي يفتح المحادثة');
ok(errs.length==0,'أخطاء '+errs.slice(0,2));await b.close();console.log('FAB:',pass,'passed,',fail,'failed');process.exit(fail?1:0)
